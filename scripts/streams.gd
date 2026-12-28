extends Node2D
## Persistent waterways; their rail bridges and spatial index are derived.
const Art := preload("res://scripts/stream_art.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const Track := preload("res://scripts/track.gd")
const StreamNetwork := preload("res://scripts/stream_network.gd")
const PondArt := preload("res://scripts/pond_art.gd")
const Feature := preload("res://scripts/rail_feature.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const MAX_PATHS := 256
const MAX_POINTS := 4096
const MAX_TOTAL_POINTS := 32768
const LEGACY_JOIN_REACH := 40.0
const MIN_LENGTH := 40.0
const MAX_LAKES := 32
const MAX_LAKE_POINTS := 256
const MAX_TOTAL_LAKE_POINTS := 4096
const MAX_LAKE_SPAN := 8192.0
const MAX_LAKE_BOUNDS_AREA := 64000000.0
const SHORE_JOIN_STEPS := 10
const LAKE_BANK := 9.0
const BUCKET := 128.0
const INDEX_MARGIN := 100.0
const MAX_INTERVAL_STEPS := 2048
const WATER_WIDTH := Art.WATER_WIDTH
var _canvas  # BatchCanvas while _draw() records.
var world
var model := preload("res://scripts/world_state.gd").new()
var paths: Array:
	get: return model.stream_paths
	set(value):
		model.stream_paths = value
		_index_built = false
var lakes: Array:
	get: return model.lakes
	set(value):
		model.lakes = value  # Simple shore polygons; whole lakes are removable with water eraser.
		_index_built = false
var pools: Array:
	get: return model.pools
	set(value):
		model.pools = value
		_index_built = false
var preview := PackedVector2Array()
var preview_valid := true
## Bumped whenever the water changes, so boats and previews can drop stale caches
## without looking at every lake.
var revision := 0
## Bumped whenever `_build_index()` rebuilds the spatial water index, including stream preview, lazy `ensure_index()` and legacy bridge water.
var index_serial := 0
var lake_stroke := PackedVector2Array()
var lake_preview := PackedVector2Array()
var lake_blocker := PackedVector2Array()
var lake_marker_radius := 8.0
var lake_at_limit := false
var _segments := PackedVector2Array()
var _buckets: Dictionary = {}
var _lake_buckets: Dictionary = {}
var _lake_bounds: Array[Rect2] = []
var _index_built := false
var _pond_banks: Array = []
var _pond_banks_dirty := true
var bridges: Array[Node2D]:
	get: return model.rail_bridges
	set(value): model.rail_bridges = value


func _ready() -> void:
	# In the world the state is shared; a detached node in a unit test keeps its own.
	if world != null: assert(model == world.world_state)


## Bridges saved before separate waterways drew a private river patch that only
## came near the real streams. Turn that patch into an ordinary stream whose ends
## share the exact point of the stream they meet, so water has one geometry.
func absorb_legacy_water() -> void:
	_build_index()
	var changed := false
	for feature in world._features:
		if feature.kind != "bridge" or not feature.creates_water or not feature.draw_legacy_water: continue
		if paths.size() >= MAX_PATHS: break
		var river := PackedVector2Array()
		for point in feature.bridge_water_points(): river.append(feature.to_global(point))
		river[0] = _join_point(river[0])
		river[river.size() - 1] = _join_point(river[river.size() - 1])
		paths.append(river)
		feature.creates_water = false
		feature.draw_legacy_water = false
		changed = true
	if changed: _build_index()


## The shared anchor for a stream end: an existing end, or a new vertex on the
## nearest stream when it is within reach; otherwise the point itself.
func _join_point(point: Vector2) -> Vector2:
	var best := LEGACY_JOIN_REACH
	var result := point
	var target := -1
	var segment := -1
	for p in paths.size():
		var path: PackedVector2Array = paths[p]
		for i in path.size() - 1:
			var candidate := Geometry2D.get_closest_point_to_segment(point, path[i], path[i + 1])
			var distance := point.distance_to(candidate)
			if distance < best:
				best = distance
				result = candidate
				target = p
				segment = i
	if target < 0: return point
	var path: PackedVector2Array = paths[target]
	for end in [path[segment], path[segment + 1]]:
		if end.distance_to(result) < 1.0: return end
	path.insert(segment + 1, result)
	paths[target] = path
	return result


func replace(value: Array) -> void:
	paths = value.duplicate()
	refresh()


func refresh(preview := false) -> void:
	# Pools that no longer fit a stream (cut, edited, joined) go with it; previews keep them.
	if not preview:
		pools = pools.filter(func(centre): return StreamNetwork.pool_fits(centre, paths) and not near_lake(centre, StreamNetwork.POOL_PASSAGE_CLEARANCE))
	if not preview: revision += 1
	_build_index()
	rebuild_bridges()
	if world._roads != null: world._roads.refresh(false, not preview)
	if world._landscape != null: world._landscape.invalidate_clearance()
	queue_redraw()


func set_preview(value: PackedVector2Array, valid := true) -> void:
	preview = value
	preview_valid = valid
	refresh(true)


func set_lake_preview(stroke: PackedVector2Array, gap_limit: float, marker_radius: float) -> void:
	lake_stroke = stroke
	lake_marker_radius = marker_radius
	lake_preview = close_shore(stroke, gap_limit)
	lake_blocker = PackedVector2Array()
	lake_at_limit = false
	if not lake_preview.is_empty():
		lake_at_limit = not _lake_has_room(lake_preview)
		if not lake_at_limit: lake_blocker = _lake_obstacle(lake_preview)
		if lake_at_limit or not lake_blocker.is_empty():
			lake_preview = PackedVector2Array()
	queue_redraw()


func clear_lake_preview() -> void:
	lake_stroke = PackedVector2Array()
	lake_preview = PackedVector2Array()
	lake_blocker = PackedVector2Array()
	lake_at_limit = false
	queue_redraw()


static func close_shore(stroke: PackedVector2Array, gap_limit: float) -> PackedVector2Array:
	if stroke.size() < 4: return PackedVector2Array()
	var perimeter := length(stroke)
	var gap := stroke[0].distance_to(stroke[-1])
	if gap > minf(gap_limit, perimeter * 0.22): return PackedVector2Array()
	var step := maxf(6.0, perimeter / (MAX_LAKE_POINTS - SHORE_JOIN_STEPS - 3))
	var shore := Track._smooth(Track._resample(stroke, step), 2, false)
	if shore.size() < 4: return PackedVector2Array()
	var start := shore[0]
	var end := shore[-1]
	if gap < 0.5:
		shore.remove_at(shore.size() - 1)
		return shore if _usable_shore(shore) else PackedVector2Array()
	var outgoing := (end - shore[-3]).normalized()
	var incoming := (shore[2] - start).normalized()
	# A shorter handle keeps the tangent and reins in a hook at an awkward join.
	for scale_factor in [0.55, 0.35, 0.18]:
		var handle: float = gap * scale_factor
		var polygon := shore.duplicate()
		var steps := clampi(ceili(gap / 2.0), 2, SHORE_JOIN_STEPS)
		for i in range(1, steps):
			polygon.append(end.bezier_interpolate(end + outgoing * handle, start - incoming * handle, start, float(i) / steps))
		if _usable_shore(polygon): return polygon
	return PackedVector2Array()


static func _usable_shore(polygon: PackedVector2Array) -> bool:
	var twice_area := 0.0
	for i in polygon.size():
		twice_area += (polygon[i] - polygon[0]).cross(polygon[(i + 1) % polygon.size()] - polygon[0])
	return absf(twice_area) >= 1000.0 and valid_shore(polygon)


static func valid_shore(polygon: PackedVector2Array) -> bool:
	if Geometry2D.triangulate_polygon(polygon).size() != (polygon.size() - 2) * 3: return false
	for i in polygon.size():
		var end := polygon[(i + 1) % polygon.size()]
		if polygon[i].distance_squared_to(end) < 0.01: return false
		for j in range(i + 2, polygon.size()):
			if i == 0 and j == polygon.size() - 1: continue
			if Geometry2D.segment_intersects_segment(polygon[i], end, polygon[j], polygon[(j + 1) % polygon.size()]) != null: return false
	return true


static func shore_bounds(polygon: PackedVector2Array) -> Rect2:
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon: bounds = bounds.expand(point)
	return bounds


func _lake_has_room(polygon: PackedVector2Array) -> bool:
	if lakes.size() >= MAX_LAKES or polygon.size() > MAX_LAKE_POINTS: return false
	var bounds := shore_bounds(polygon)
	if maxf(bounds.size.x, bounds.size.y) > MAX_LAKE_SPAN: return false
	for point in polygon:
		if not point.is_finite() or maxf(absf(point.x), absf(point.y)) > 100000000.0: return false
	var points := polygon.size()
	var area := bounds.get_area()
	for lake in lakes:
		points += lake.size()
		area += shore_bounds(lake).get_area()
	return points <= MAX_TOTAL_LAKE_POINTS and area <= MAX_LAKE_BOUNDS_AREA


func _lake_obstacle(polygon: PackedVector2Array) -> PackedVector2Array:
	for station in world._all_stations():
		var footprint := _lake_rect(station, station.bounds_rect())
		if not Geometry2D.intersect_polygons(polygon, footprint).is_empty(): return footprint
	for feature in world._features:
		var footprint := PackedVector2Array()
		if feature.is_house() or feature.kind == "lamp" or feature.kind == "snowman":
			footprint = _lake_rect(feature, feature.placement_footprint())
		elif feature.kind in FeatureKinds.LANDSCAPE_BUILDINGS:
			footprint = _lake_rect(feature, feature.BLOCK)
		elif feature.kind == "tunnel":
			var spine: PackedVector2Array = feature.spine()
			for i in spine.size(): spine[i] = feature.to_global(spine[i])
			for hill in Geometry2D.offset_polyline(spine, Feature.HILL_HALF_WIDTH + LAKE_BANK, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
				if not Geometry2D.intersect_polygons(polygon, hill).is_empty(): return hill
		if not footprint.is_empty() and not Geometry2D.intersect_polygons(polygon, footprint).is_empty(): return footprint
	return PackedVector2Array()


static func _lake_rect(node: Node2D, bounds: Rect2) -> PackedVector2Array:
	var bank := bounds.grow(LAKE_BANK)
	return PackedVector2Array([node.to_global(bank.position), node.to_global(Vector2(bank.end.x, bank.position.y)), node.to_global(bank.end), node.to_global(Vector2(bank.position.x, bank.end.y))])


## Builds the water index lazily for a caller that only reads it (the derived
## footpath crossings), without refreshing bridges or redrawing the water.
func ensure_index() -> void:
	if not _index_built or _lake_bounds.size() != lakes.size(): _build_index()


func has_streams() -> bool:
	return not _segments.is_empty()


func has_lakes() -> bool:
	return not lakes.is_empty()


## Bounds of each committed stream, so a footpath is clipped to one water course
## at a time even when two streams stand far apart.
func stream_bounds_list() -> Array:
	ensure_index()
	var result: Array = []
	for path in paths:
		if path.size() < 2: continue
		var bounds := Rect2(path[0], Vector2.ZERO)
		for point in path: bounds = bounds.expand(point)
		if bounds.size.x > 0.0 or bounds.size.y > 0.0: result.append(bounds)
	# A manual bridge can still own a legacy water patch outside `paths`.
	for feature in world._features:
		if feature.kind != "bridge" or not feature.draw_legacy_water: continue
		var points: PackedVector2Array = feature.bridge_water_points()
		if points.size() < 2: continue
		var bounds := Rect2(feature.to_global(points[0]), Vector2.ZERO)
		for point in points: bounds = bounds.expand(feature.to_global(point))
		if bounds.size.x > 0.0 or bounds.size.y > 0.0: result.append(bounds)
	return result


func pond_banks() -> Array:
	if pools.is_empty(): return []
	ensure_index()
	if _pond_banks_dirty:
		_pond_banks_dirty = false
		_pond_banks.clear()
		for centre in pools:
			var bank := PondArt.outline(StreamNetwork.pool_course(centre, paths), PondArt.BANK_GROW)
			if not bank.is_empty(): _pond_banks.append({"centre": centre, "bank": bank, "bounds": shore_bounds(bank)})
	return _pond_banks


func _build_index() -> void:
	index_serial += 1
	_pond_banks_dirty = true
	_segments.clear()
	_buckets.clear()
	_lake_buckets.clear()
	_lake_bounds.clear()
	_index_built = true
	for lake in lakes:
		var bounds := shore_bounds(lake)
		var id := _lake_bounds.size()
		_lake_bounds.append(bounds)
		var low := Vector2i((bounds.grow(INDEX_MARGIN).position / BUCKET).floor())
		var high := Vector2i((bounds.grow(INDEX_MARGIN).end / BUCKET).floor())
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var cell := Vector2i(x, y)
				if not _lake_buckets.has(cell): _lake_buckets[cell] = []
				_lake_buckets[cell].append(id)
	var all := paths.duplicate()
	if preview_valid and preview.size() >= 2: all.append(preview)
	for points in all:
		_index_path(points)
	# First decide against real streams only, then index independent legacy water.
	var legacy: Array = []
	for feature in world._features:
		if feature.kind != "bridge": continue
		feature.draw_legacy_water = feature.creates_water
		if not feature.creates_water: continue
		for i in 17:
			var offset: float = feature.dock_offset + lerpf(-feature.half_length, feature.half_length, i / 16.0)
			if near_water(feature.to_global(feature._bridge_sample(offset).origin), Track.BED_HALF):
				feature.draw_legacy_water = false
				break
		if feature.draw_legacy_water:
			var points := PackedVector2Array()
			for point in feature.bridge_water_points(): points.append(feature.to_global(point))
			legacy.append(points)
	for points in legacy: _index_path(points)


func _index_path(points: PackedVector2Array) -> void:
	for i in points.size() - 1:
		var id := _segments.size()
		_segments.append(points[i])
		_segments.append(points[i + 1])
		var area := Rect2(points[i], points[i + 1] - points[i]).abs().grow(INDEX_MARGIN)
		var low := Vector2i((area.position / BUCKET).floor())
		var high := Vector2i((area.end / BUCKET).floor())
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var key := Vector2i(x, y)
				if not _buckets.has(key): _buckets[key] = []
				_buckets[key].append(id)


## Conservative broad phase for `near_water` over a rectangle: false means no
## sample point inside `rect` can be near water at `margin` (lake bounds and
## stream segments are registered in every bucket their grown bounds touch,
## and a point's own bucket is among the rectangle's cells), so per-point
## queries there would all answer false. True is only a maybe.
func water_near_rect(rect: Rect2, margin := 0.0) -> bool:
	ensure_index()
	var low := Vector2i((rect.position / BUCKET).floor())
	var high := Vector2i((rect.end / BUCKET).floor())
	if margin + 6.0 > INDEX_MARGIN:
		for id in lakes.size():
			if _lake_bounds[id].grow(margin + 6.0).intersects(rect): return true
	else:
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				if _lake_buckets.has(Vector2i(x, y)): return true
	var bank_reach := Art.BANK_WIDTH * 0.5 + margin
	if bank_reach > INDEX_MARGIN:
		for i in range(0, _segments.size(), 2):
			if Rect2(_segments[i], _segments[i + 1] - _segments[i]).abs().grow(bank_reach).intersects(rect): return true
		return false
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			if _buckets.has(Vector2i(x, y)): return true
	return false


func near_water(point: Vector2, margin := 0.0) -> bool:
	return near_lake(point, margin) or near_stream_bank(point, Art.BANK_WIDTH * 0.5 + margin)


## The bank of a lake, including a margin around the shore.
func near_lake(point: Vector2, margin := 0.0) -> bool:
	ensure_index()
	var lake_ids: Array = _lake_buckets.get(Vector2i((point / BUCKET).floor()), [])
	if margin + 6 > INDEX_MARGIN: lake_ids = range(lakes.size())
	for id in lake_ids:
		if not _lake_bounds[id].grow(margin + 6).has_point(point): continue
		var lake: PackedVector2Array = lakes[id]
		if Geometry2D.is_point_in_polygon(point, lake): return true
		for i in lake.size():
			if Geometry2D.get_closest_point_to_segment(point, lake[i], lake[(i + 1) % lake.size()]).distance_squared_to(point) <= pow(margin + 6, 2): return true
	return false


## Strictly inside a lake: the deep water a footpath may not be drawn across.
func lake_at(point: Vector2) -> bool:
	ensure_index()
	for id in _lake_buckets.get(Vector2i((point / BUCKET).floor()), []):
		if not _lake_bounds[id].has_point(point): continue
		if Geometry2D.is_point_in_polygon(point, lakes[id]): return true
	return false


## The water of a stream, without a lake; a footpath may cross it on planks.
func near_stream(point: Vector2, margin := 0.0) -> bool:
	return near_stream_bank(point, WATER_WIDTH * 0.5 + margin)


func near_stream_bank(point: Vector2, reach: float) -> bool:
	ensure_index()
	var ids: Array = _buckets.get(Vector2i((point / BUCKET).floor()), [])
	if reach > INDEX_MARGIN: ids = range(0, _segments.size(), 2)
	for id in ids:
		if Geometry2D.get_closest_point_to_segment(point, _segments[id], _segments[id + 1]).distance_squared_to(point) <= reach * reach: return true
	return false


## Distance to the centre of the nearest stream, or INF far away. Used for the
## gentle rise of a footbridge deck from the banks.
func stream_distance(point: Vector2) -> float:
	ensure_index()
	var best := INF
	for id in _buckets.get(Vector2i((point / BUCKET).floor()), []):
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, _segments[id], _segments[id + 1]).distance_to(point))
	return best


func snap(point: Vector2, radius: float) -> Vector2:
	var best := radius
	var result := point
	for points in paths:
		for i in points.size() - 1:
			var candidate := Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1])
			var distance := point.distance_to(candidate)
			if distance < best:
				best = distance
				result = candidate
	return result


static func length(points: PackedVector2Array) -> float:
	var result := 0.0
	for i in points.size() - 1: result += points[i].distance_to(points[i + 1])
	return result


func can_add(points: PackedVector2Array) -> bool:
	var total := points.size()
	var total_length := length(points)
	for path in paths:
		total += path.size()
		total_length += length(path)
	if paths.size() >= MAX_PATHS or points.size() > MAX_POINTS or total > MAX_TOTAL_POINTS: return false
	if total_length > 262144: return false
	for i in points.size() - 1:
		var steps := maxi(1, ceili(points[i].distance_to(points[i + 1]) / 8.0))
		for step in steps + 1:
			var point: Vector2 = points[i].lerp(points[i + 1], float(step) / steps)
			for station in world._all_stations():
				if station.bounds_rect().grow(Art.BANK_WIDTH * 0.5).has_point(station.to_local(point)): return false
			for feature in world._features:
				if feature.kind in FeatureKinds.LANDSCAPE_BUILDINGS and feature.BLOCK.grow(Art.BANK_WIDTH * 0.5).has_point(feature.to_local(point)): return false
				if feature.is_house() and feature.HouseArt.footprint(feature.kind).grow(Art.BANK_WIDTH * 0.5).has_point(feature.to_local(point)): return false
				if feature.kind == "tunnel" and feature._spine_distance(feature.to_local(point)) < Feature.HILL_HALF_WIDTH + Art.BANK_WIDTH * 0.5: return false
	return true


func footprint_wet(node: Node2D, bounds: Rect2) -> bool:
	var footprint := PackedVector2Array()
	for corner in [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]: footprint.append(node.to_global(corner))
	for lake in lakes:
		if not Geometry2D.intersect_polygons(footprint, lake).is_empty(): return true
	var area := bounds.grow(Art.BANK_WIDTH * 0.5)
	var corners := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y), area.position])
	for i in range(0, _segments.size(), 2):
		var a := node.to_local(_segments[i])
		var b := node.to_local(_segments[i + 1])
		if area.has_point(a) or area.has_point(b): return true
		for side in 4:
			if Geometry2D.segment_intersects_segment(a, b, corners[side], corners[side + 1]) != null: return true
	return false


func erase(from: Vector2, to: Vector2, radius: float) -> void:
	var cut := PackedVector2Array()
	if from.distance_to(to) < 0.01:
		for i in 32: cut.append(from + Vector2.from_angle(TAU * i / 32.0) * radius)
	else:
		cut = Geometry2D.offset_polyline(PackedVector2Array([from, to]), radius, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)[0]
	# A lake is one terrain object. A tap/drag removes it as a whole, undoably.
	var lake_count := lakes.size()
	lakes = lakes.filter(func(lake): return Geometry2D.intersect_polygons(lake, cut).is_empty())
	var lake_changed := lakes.size() != lake_count
	var result: Array = []
	var total := 0
	for points in paths:
		for piece in Geometry2D.clip_polyline_with_polygon(points, cut):
			if piece.size() >= 2 and length(piece) >= 8:
				if piece.size() > MAX_POINTS: return
				total += piece.size()
				result.append(piece)
	if result.size() <= MAX_PATHS and total <= MAX_TOTAL_POINTS: replace(result)
	if lake_changed and world._walkways != null:
		world._walkways.refresh()
		if world._walks != null: world._walks.reroute_all()


func _intervals(track) -> Array:
	return water_intervals(track.curve, track.global_transform, track.closed, Track.BED_HALF, 20)


func water_intervals(curve: Curve2D, transform: Transform2D, closed: bool, half_width: float, approach := 18.0) -> Array:
	var span: float = curve.get_baked_length()
	if span < 1 or (_segments.is_empty() and lakes.is_empty()): return []
	return _scan_intervals(span, closed, approach, func(offset: float) -> bool:
		return near_water(transform * curve.sample_baked(offset), half_width), 0)


## Offsets where a full-width footbridge cross section intersects the hull strip.
func footbridge_intervals(curve: Curve2D, span: float, deck_half: float) -> Array:
	return _scan_intervals(span, false, 0.0, func(offset: float) -> bool:
		var pose := curve.sample_baked_with_rotation(offset)
		var a := pose.origin - pose.y * deck_half
		var b := pose.origin + pose.y * deck_half
		for id in _buckets.get(Vector2i((pose.origin / BUCKET).floor()), []):
			var c := _segments[id]
			var d := _segments[id + 1]
			if not c.is_equal_approx(d) and StreamNetwork.deck_strip_range(a, b, 0.0, c, d, StreamNetwork.BoatArt.HALF_WIDTH + 0.75) != Vector2.INF:
				return true
		return false, MAX_INTERVAL_STEPS)


func _scan_intervals(span: float, closed: bool, approach: float, inside_at: Callable, max_steps: int) -> Array:
	var result: Array = []
	var steps := maxi(1, ceili(span / 8.0))
	if max_steps > 0: steps = mini(steps, max_steps)
	var inside: bool = inside_at.call(0.0)
	var start := 0.0
	var previous := 0.0
	for i in range(1, steps + 1):
		var offset := span * i / steps
		var next: bool = inside_at.call(offset)
		if next != inside:
			var low := previous
			var high := offset
			for _iteration in 7:
				var middle := (low + high) * 0.5
				if inside_at.call(middle) == inside: low = middle
				else: high = middle
			var boundary := (low + high) * 0.5
			if next: start = boundary
			else: result.append(Vector2(start, boundary))
			inside = next
		previous = offset
	if inside: result.append(Vector2(start, span))
	# Include dry approaches, merging touching crossings into a single deck.
	for i in result.size(): result[i] = Vector2(maxf(0, result[i].x - approach), minf(span, result[i].y + approach))
	var merged: Array = []
	for interval in result:
		if not merged.is_empty() and interval.x <= merged[-1].y:
			merged[-1].y = maxf(merged[-1].y, interval.y)
		else: merged.append(interval)
	if closed and merged.size() > 1 and merged[0].x <= 0 and merged[-1].y >= span:
		merged[0] = Vector2(merged[-1].x, merged[0].y + span)
		merged.pop_back()
	return merged


func rebuild_bridges() -> void:
	for feature in world._features:
		if feature.kind == "bridge":
			feature.stream_managed = false
			feature.refresh()
	var used := 0
	for track in world._tracks:
		var intervals := _intervals(track)
		# Existing manual bridges remain editable; one derived deck covers their union.
		var changed := true
		while changed:
			changed = false
			for feature in world._features:
				if feature.kind != "bridge" or feature.attached_track != track: continue
				for i in intervals.size():
					var center: float = feature.dock_offset
					if track.closed and center < intervals[i].x: center += track.length()
					if center + feature.half_length >= intervals[i].x and center - feature.half_length <= intervals[i].y:
						var expanded := Vector2(minf(intervals[i].x, center - feature.half_length), maxf(intervals[i].y, center + feature.half_length))
						changed = changed or expanded != intervals[i]
						intervals[i] = expanded
						feature.stream_managed = true
		var combined: Array = []
		intervals.sort_custom(func(a, b): return a.x < b.x)
		for interval in intervals:
			if not combined.is_empty() and interval.x <= combined[-1].y: combined[-1].y = maxf(combined[-1].y, interval.y)
			else: combined.append(interval)
		for interval in combined:
			if _covered_by_legacy(track, interval):
				for feature in world._features:
					if feature.kind != "bridge" or feature.attached_track != track or not feature.draw_legacy_water: continue
					var center: float = feature.dock_offset
					if track.closed and center + feature.half_length < interval.x: center += track.length()
					if center + feature.half_length >= interval.x and center - feature.half_length <= interval.y: feature.stream_managed = false
				continue
			if used == bridges.size():
				var bridge := Feature.new()
				bridge.kind = "bridge"
				bridge.world = world
				bridge.automatic_bridge = true
				world.add_child(bridge)
				bridges.append(bridge)
			var bridge = bridges[used]
			bridge.attached_track = track
			bridge.dock_offset = fposmod((interval.x + interval.y) * 0.5, track.length()) if track.closed else (interval.x + interval.y) * 0.5
			bridge.half_length = (interval.y - interval.x) * 0.5
			bridge.transform = track.global_transform * track.curve.sample_baked_with_rotation(bridge.dock_offset)
			bridge.preview = not preview.is_empty()
			bridge.modulate.a = 0.6 if bridge.preview else 1.0
			bridge.show()
			bridge.set_process(not bridge.preview)
			bridge.refresh()
			used += 1
	while bridges.size() > used: bridges.pop_back().queue_free()


func _covered_by_legacy(track, interval: Vector2) -> bool:
	var spans: Array = []
	for feature in world._features:
		if feature.kind != "bridge" or feature.attached_track != track or not feature.draw_legacy_water: continue
		var center: float = feature.dock_offset
		if track.closed and center + feature.half_length < interval.x: center += track.length()
		spans.append(Vector2(center - feature.half_length, center + feature.half_length))
	spans.sort_custom(func(a, b): return a.x < b.x)
	var covered := interval.x
	for span in spans:
		if span.x <= covered + 0.1: covered = maxf(covered, span.y)
	return covered >= interval.y - 0.1


func _draw() -> void:
	# Banks, water and lakes in one draw call.
	_canvas = BatchCanvas.new(self)
	_draw_into()
	_canvas.finish()
	_canvas = null


func _draw_into() -> void:
	var winter: bool = world._season == "winter"
	# Draw all banks first so tributaries do not leave a bank across each other.
	for lake in lakes:
		_canvas.draw_colored_polygon(lake, Color("d1ded5") if winter else Color("b5bd96"))
		var shore: PackedVector2Array = lake.duplicate()
		shore.append(shore[0])
		_canvas.draw_polyline(shore, Color("d1ded5") if winter else Color("b5bd96"), 12, true)
	for points in paths: Art.bank(_canvas, points, winter)
	if preview.size() >= 2 and preview_valid: Art.bank(_canvas, preview, winter, 0.65)
	for lake in lakes:
		_canvas.draw_colored_polygon(lake, Art.ICE if winter else Color("8fbcc5"))
		# Static sparse reflections share the stream palette, without animation.
		var center := Vector2.ZERO
		for point in lake: center += point
		center /= lake.size()
		for offset in [Vector2(-70, -35), Vector2(55, 25), Vector2(-20, 70)]:
			if not Geometry2D.is_point_in_polygon(center + offset, lake): continue
			if winter: Art.ice_marks(_canvas, center + offset, Vector2.RIGHT)
			else: _canvas.draw_line(center + offset - Vector2(10, 0), center + offset + Vector2(16, 0), Color("bbd5d7"), 2, true)
	for points in paths: Art.water(_canvas, points, winter)
	# Passing pools widen the stream where two sailboats pass; they follow its centre line.
	for centre in pools:
		var course := StreamNetwork.pool_course(centre, paths)
		if not course.is_empty(): PondArt.draw(_canvas, course, centre, world._season)
	if preview.size() >= 2:
		if preview_valid: Art.water(_canvas, preview, winter, 0.65)
		else: Art.ribbon(_canvas, preview, Art.WATER_WIDTH, Color(0.85, 0.35, 0.25, 0.65))
	if lake_stroke.is_empty(): return
	var ink := Color("397a8b") if lake_blocker.is_empty() and not lake_at_limit else Color("c65949")
	var outline := lake_stroke
	if not lake_preview.is_empty():
		_canvas.draw_colored_polygon(lake_preview, Color(Art.ICE if winter else Color("8fbcc5"), 0.75))
		outline = lake_preview.duplicate()
		outline.append(outline[0])
	if outline.size() >= 2: _canvas.draw_polyline(outline, ink, lake_marker_radius * 0.35, true)
	var start := lake_stroke[0]
	draw_arc(start, lake_marker_radius, 0, TAU, 24, ink, lake_marker_radius * 0.25, true)
	if not lake_blocker.is_empty():
		var boundary := lake_blocker.duplicate()
		boundary.append(boundary[0])
		_canvas.draw_polyline(boundary, ink, lake_marker_radius * 0.5, true)
