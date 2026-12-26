extends RefCounted
## Derived places where a footpath meets a road, a railway or a stream. Nothing
## here is saved: every crossing and plank deck is found again from the footpaths,
## roads, rails and water, and the 3D view and the traffic only read the result.
const Network := preload("res://scripts/road_network.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const Track := preload("res://scripts/track.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
## A crossing must be reasonably square: the sine of the angle between the two
## courses. A path running along a road or a rail is not a crossing.
const MIN_SINE := 0.5
## A raised road support reaches full height over ROAD_RAMP; a zebra in that
## band would be drawn in 2D but hidden by the 3D road height. Keep it clear.
const ROAD_JUNCTION_CLEAR := 74.0
const ROAD_CROSSING_GAP := 46.0
## The road rises to a bridge over this ramp; a zebra there would float on a slope.

## A zebra must not sit on the rails of a level crossing or a rail bridge.
const ROAD_TRACK_CLEAR := 30.0
const RAIL_CROSSING_GAP := 78.0
const RAIL_LEVEL_CLEAR := 82.0
const RAIL_BRIDGE_CLEAR := 2.0
## A raised railway bridge ramps over this distance; a board crossing must not
## sit on the slope even when it is far from the bridge deck.
const RAIL_RAMP_CLEAR := 260.0
## A board deck reaches this far past the rail bed on both sides.
const RAIL_DECK_PAST_BED := 5.0
## A footbridge rises this high above the ground in the 3D view, over the water
## layer at 0.019; the banks rise to it over this many map units.
const FOOTBRIDGE_TOP := BridgeProfile.STREAM_WALK_HEIGHT
const FOOTBRIDGE_RAMP := BridgeProfile.STREAM_WALK_RAMP
const STREAM_APPROACH := 20.0
const FOOTBRIDGE_SAMPLE := 6.0
const FOOTBRIDGE_MIN_RAMP := 12.0
const FOOTBRIDGE_EXTRA_WIDTH := 6.0
## A stream crossing is a short deck. A walkway running along a stream must not
## become a kilometre of planks, and all decks together have a fixed budget.
const MAX_FOOTBRIDGE_LENGTH := 220.0
const MAX_FOOTBRIDGE_TOTAL_LENGTH := 1600.0
const MAX_DRAW_PLANKS := 640
const MAX_DRAW_POSTS := 256
## Hard budgets: a pathological saved stroke must never scan or emit without end.
const MAX_ROAD_CROSSINGS := 64
const MAX_RAIL_CROSSINGS := 64
const MAX_FOOTBRIDGES := 32
const MAX_QUERY_CELLS := 4096
## Bounded work for the shared bridge profile on a walkway rebuild.
const MAX_PROFILE_WORK := 120000
const MAX_PROFILE_BASE := 4.5
const MAX_SUPPORT_LINKS := 4096
## 3D heights of the derived decks (the road and rail layers live in the view):
## planks just under the rail head at 0.145; the zebra sits on the centre-line
## layer because the line is skipped across its whole footprint.
const RAIL_PLANK_HEIGHT := 0.138
const ZEBRA_HEIGHT := 0.012
## Above this road height the 3D view paints no stripes.
const ZEBRA_MAX_LIFT := 0.02
## White zebra bars along the road: repeated across the roadway and stepped
## along the driving direction when the footpath meets the road obliquely.
const ZEBRA_STRIPE := 4.8
const ZEBRA_GAP := 4.8
const ZEBRA_COUNT := 5
const ZEBRA_SPAN := (ZEBRA_COUNT - 1) * (ZEBRA_STRIPE + ZEBRA_GAP)
const ZEBRA_HALF_ACROSS := 22.0


## Search work of the last build(), for focused tests: cells walked along the
## footpaths on roads and rails, and footpath length scanned for water.
static var searched_cells := 0
static var searched_water := 0.0


## Every derived crossing of `paths`: `roads` (zebra), `rails` (board crossing) and
## `bridges` (wooden footbridge over a stream).
static func build(world, paths: Array, width: float) -> Dictionary:
	searched_cells = 0
	searched_water = 0.0
	var roads := _road_crossings(world, paths, width)
	var rails := _rail_crossings(world, paths, width, roads)
	var bridges := _footbridges(world, paths, width)
	return {"roads": roads, "rails": rails, "bridges": bridges}




## Segment candidates from a cell index. The cells are walked along the segment
## (DDA) with a one-cell margin, not over the whole AABB rectangle, so a long
## diagonal reaches a crossing at its far end without exhausting the budget.
static func _query_bucket(index: Dictionary, cell: float, a: Vector2, b: Vector2, content: Rect2) -> Dictionary:
	var result: Dictionary = {}
	if content.size.x <= 0.0 and content.size.y <= 0.0: return result
	var seen_cells: Dictionary = {}
	var count := 0
	var walked := _dda_cells(a, b, cell)
	searched_cells += walked.size()
	for base in walked:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var key := Vector2i(base.x + dx, base.y + dy)
				if seen_cells.has(key): continue
				seen_cells[key] = true
				for id in index.get(key, []): result[id] = true
				count += 1
				if count >= MAX_QUERY_CELLS: return result
	return result


static func _dda_cells(a: Vector2, b: Vector2, cell: float) -> Array:
	var cells: Array = []
	## Every cell in `cells`, for O(1) corner checks (same order, same duplicates).
	var seen: Dictionary = {}
	var delta := b - a
	var at := Vector2i((a / cell).floor())
	var end := Vector2i((b / cell).floor())
	cells.append(at)
	seen[at] = true
	if delta.length_squared() <= 0.00000001:
		if end != at: cells.append(end)
		return cells
	var step := Vector2i(1 if delta.x > 0.0 else -1, 1 if delta.y > 0.0 else -1)
	var t_delta_x := INF
	var t_delta_y := INF
	var t_max_x := INF
	var t_max_y := INF
	if absf(delta.x) > 0.000001:
		t_delta_x = absf(cell / delta.x)
		t_max_x = ((at.x + (1 if step.x > 0 else 0)) * cell - a.x) / delta.x
	if absf(delta.y) > 0.000001:
		t_delta_y = absf(cell / delta.y)
		t_max_y = ((at.y + (1 if step.y > 0 else 0)) * cell - a.y) / delta.y
	var guard := 0
	while guard < MAX_QUERY_CELLS:
		if at == end: break
		if t_max_x < t_max_y - 0.000001:
			at.x += step.x
			t_max_x += t_delta_x
			cells.append(at)
			seen[at] = true
		elif t_max_y < t_max_x - 0.000001:
			at.y += step.y
			t_max_y += t_delta_y
			cells.append(at)
			seen[at] = true
		else:
			var side_x := Vector2i(at.x + step.x, at.y)
			var side_y := Vector2i(at.x, at.y + step.y)
			if not seen.has(side_x):
				cells.append(side_x)
				seen[side_x] = true
			if not seen.has(side_y):
				cells.append(side_y)
				seen[side_y] = true
			at.x += step.x
			at.y += step.y
			t_max_x += t_delta_x
			t_max_y += t_delta_y
			cells.append(at)
			seen[at] = true
		guard += 1
	if cells.is_empty() or cells[-1] != end: cells.append(end)
	return cells


## Parts of a polyline inside a box around the layer content. Extreme saved
## strokes are cut to a short piece before any exact intersection test.
static func _clip_to(points: PackedVector2Array, content: Rect2, margin: float) -> Array:
	if points.size() < 2: return []
	var box := content.grow(margin)
	if box.size.x <= 0.0 and box.size.y <= 0.0: return []
	var clip := PackedVector2Array([
		box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
	return Geometry2D.intersect_polyline_with_polygon(points, clip)


static func _path_bounds(path: PackedVector2Array) -> Rect2:
	if path.is_empty(): return Rect2()
	var bounds := Rect2(path[0], Vector2.ZERO)
	for point in path: bounds = bounds.expand(point)
	return bounds


static func _path_bounds_list(paths: Array) -> Array:
	var result: Array = []
	for path in paths:
		var bounds := _path_bounds(path)
		if bounds.size.x > 0.0 or bounds.size.y > 0.0: result.append(bounds)
	return result


## Bounds that can contain the path; distant short roads are never scanned cell
## by empty cell when two of them stand far apart.
static func _near_bounds(bounds_list: Array, path_bounds: Rect2, margin: float) -> Array:
	var result: Array = []
	for bounds in bounds_list:
		if bounds.grow(margin).intersects(path_bounds): result.append(bounds)
	return result


static func _road_crossings(world, paths: Array, width: float) -> Array:
	var result: Array = []
	if world == null or world._roads == null or world._roads.paths.is_empty(): return result
	var network = world._roads.network
	var bounds_list := _path_bounds_list(world._roads.paths)
	if bounds_list.is_empty(): return result
	var road_ramps := _road_bridge_profiles(world, paths)
	var supports := _road_supports(world, road_ramps)
	for path_index in paths.size():
		if result.size() >= MAX_ROAD_CROSSINGS: break
		var points: PackedVector2Array = paths[path_index]
		var path_bounds := _path_bounds(points)
		for bounds in _near_bounds(bounds_list, path_bounds, Network.CELL * 2.0):
			if result.size() >= MAX_ROAD_CROSSINGS: break
			for piece in _clip_to(points, bounds, Network.CELL * 2.0):
				if result.size() >= MAX_ROAD_CROSSINGS: break
				for i in piece.size() - 1:
					if result.size() >= MAX_ROAD_CROSSINGS: break
					var a: Vector2 = piece[i]
					var b: Vector2 = piece[i + 1]
					var course := b - a
					if course.length_squared() < 0.0001: continue
					for id in _query_bucket(network.buckets, Network.CELL, a, b, bounds):
						var segment: Dictionary = network.segments[id]
						if segment.road >= world._roads.paths.size(): continue
						var hit = Geometry2D.segment_intersects_segment(a, b, segment.a, segment.b)
						if hit == null: continue
						var road_axis: Vector2 = (segment.b - segment.a).normalized()
						var walk_axis: Vector2 = course.normalized()
						var across_walk := walk_axis.dot(road_axis.orthogonal())
						var sine := absf(across_walk)
						if sine < MIN_SINE: continue
						var shift: float = walk_axis.dot(road_axis) / across_walk if absf(across_walk) > 0.001 else 0.0
						var offset: float = segment.start + segment.a.distance_to(hit)
						if not _zebra_ok(world, segment.road, offset, hit, result, road_ramps, supports): continue
						var length: float = network.curves[segment.road].get_baked_length()
						var closed: bool = network.curves[segment.road].get_point_position(0).is_equal_approx(network.curves[segment.road].get_point_position(network.curves[segment.road].point_count - 1))
						var half: float = width * 0.5 / maxf(sine, MIN_SINE)
						var stop_half: float = half + absf(shift) * (ZEBRA_SPAN * 0.5)
						result.append({"point": hit, "road": segment.road, "offset": offset, "length": length,
							"closed": closed, "axis": road_axis, "direction": walk_axis, "half": half,
							"shift": shift, "stop_half": stop_half, "angle": sine})
	return result


static func _zebra_ok(world, road: int, offset: float, at: Vector2, found: Array,
		road_ramps: Dictionary, supports = null) -> bool:
	var roads = world._roads
	# A forest track has no asphalt to paint; the same goes for a road raised
	# onto a bridge over water.
	if roads.rough_at(at): return false
	var curve: Curve2D = roads.network.curves[road]
	var length := curve.get_baked_length()
	var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
	for side in [-18.0, 0.0, 18.0]:
		var sample: Vector2 = curve.sample_baked(clampf(offset + side, 0.0, length))
		if roads.rough_at(sample): return false
	# The 3D road deck only reaches ground after its real ramp, not after the
	# old fixed 70 units. A zebra on that slope would be hidden in 3D.
	for bridge in road_ramps.get(road, []):
		var gap := absf(offset - float(bridge.center))
		if closed: gap = minf(gap, absf(length - gap))
		if gap <= float(bridge.half) + float(bridge.ramp): return false
	# Nor on a road lifted by a raised junction: 3D hides stripes above 0.02.
	if supports == null: supports = _road_supports(world, road_ramps)
	if _road_lift(world, road, offset, road_ramps, supports) > ZEBRA_MAX_LIFT: return false
	# Junctions have their own paving and the child needs the crossing set back.
	for junction in roads.network.junctions:
		if junction.distance_to(at) < ROAD_JUNCTION_CLEAR: return false
		# A junction on a stream deck or its ramp is raised; the road leaving it
		# eases down over the longer stream ramp.
		if junction.distance_to(at) < ROAD_JUNCTION_CLEAR + BridgeProfile.STREAM_ROAD_RAMP - BridgeProfile.ROAD_RAMP and _raised_junction(world, junction, road_ramps, supports):
			return false
	# A level crossing with gates is a road crossing already; a zebra there would
	# paint over the gates and the rails. The 3D road stays raised for the
	# angle-corrected footprint plus its own ramp.
	for crossing in roads.rail_crossings:
		for port in crossing.get("roads", []):
			if int(port.road) != road: continue
			var level_half := _level_half(world, road, float(port.offset), crossing)
			var level_gap := absf(offset - float(port.offset))
			if closed: level_gap = minf(level_gap, absf(length - level_gap))
			if level_gap <= level_half + BridgeProfile.ROAD_RAMP: return false
	for track in world._tracks:
		if _track_distance(track, at) < ROAD_TRACK_CLEAR: return false
	for other in found:
		if other.point.distance_to(at) < ROAD_CROSSING_GAP: return false
	return true


static func _rail_crossings(world, paths: Array, width: float, roads: Array) -> Array:
	var result: Array = []
	if world == null or world._roads == null or world._tracks.is_empty(): return result
	# A board deck is kept off the real ramp of a bridge on this track. A low
	# bridge over a stream ends its ramp much sooner than the old fixed 260.
	var ramp_limits := bridge_limits(world, paths)
	var segments: Array = world._roads.rail_segments()
	var buckets: Dictionary = world._roads.rail_buckets()
	var bounds_list := _track_bounds_list(segments)
	if bounds_list.is_empty(): return result
	for path_index in paths.size():
		if result.size() >= MAX_RAIL_CROSSINGS: break
		var points: PackedVector2Array = paths[path_index]
		var path_bounds := _path_bounds(points)
		for bounds in _near_bounds(bounds_list, path_bounds, Network.CELL * 2.0):
			if result.size() >= MAX_RAIL_CROSSINGS: break
			for piece in _clip_to(points, bounds, Network.CELL * 2.0):
				if result.size() >= MAX_RAIL_CROSSINGS: break
				for i in piece.size() - 1:
					if result.size() >= MAX_RAIL_CROSSINGS: break
					var a: Vector2 = piece[i]
					var b: Vector2 = piece[i + 1]
					var course := b - a
					if course.length_squared() < 0.0001: continue
					for id in _query_bucket(buckets, Network.CELL, a, b, bounds):
						var rail: Dictionary = segments[id]
						var hit = Geometry2D.segment_intersects_segment(a, b, rail.a, rail.b)
						if hit == null: continue
						var rail_axis: Vector2 = (rail.b - rail.a).normalized()
						var walk_axis: Vector2 = course.normalized()
						var across_walk := walk_axis.dot(rail_axis.orthogonal())
						var sine := absf(across_walk)
						if sine < MIN_SINE: continue
						var shift: float = walk_axis.dot(rail_axis) / across_walk if absf(across_walk) > 0.001 else 0.0
						var offset: float = rail.offset + rail.a.distance_to(hit)
						if not _rail_crossing_ok(world, rail.track, offset, hit, roads, result, ramp_limits): continue
						var length: float = rail.track.curve.get_baked_length()
						result.append({"point": hit, "track": rail.track, "track_offset": offset,
							"length": length, "closed": rail.track.closed, "axis": rail_axis,
							"direction": walk_axis, "half": width * 0.5 / maxf(sine, 0.5),
							"shift": shift,
							"deck_half": Track.BED_HALF + RAIL_DECK_PAST_BED,
							"angle": sine})
	return result


## How far each real bridge ramp reaches along its own rail. The 3D view uses
## the same profile, so a board crossing stays off the slope even on a low deck.
static func bridge_limits(world, paths: Array) -> Array:
	var surfaces := BridgeProfile.surfaces()
	for path in paths: BridgeProfile.add_path(surfaces, "walkways", path)
	for path in world._roads.paths: BridgeProfile.add_path(surfaces, "roads", path)
	for lake in world._streams.lakes: BridgeProfile.add_path(surfaces, "lakes", lake)
	for path in world._streams.paths: BridgeProfile.add_path(surfaces, "streams", path)
	world._roads.configure_bridge_rails(surfaces)
	return _bridge_limits(world, surfaces, paths)


static func _bridge_limits(world, surfaces: Dictionary, walkways: Array) -> Array:
	var crossings: Array = []
	for crossing in world._roads.rail_crossings:
		if crossing.track == null or not is_instance_valid(crossing.track): continue
		crossings.append({"track_id": crossing.track.get_instance_id(), "offset": crossing.track_offset})
	var road_profiles := _road_bridge_profiles(world, walkways)
	var features: Array = []
	var fallback_limits: Array = []
	for feature in world._features + world._streams.bridges:
		if feature.kind != "bridge" or feature.attached_track == null: continue
		var track = feature.attached_track
		var center: float = feature.dock_offset
		var half: float = feature.half_length
		if features.size() >= BridgeProfile.MAX_PROFILE_BRIDGES:
			# A pathological bridge count keeps the conservative old ramp rather
			# than silently allowing a board crossing on an unknown slope.
			fallback_limits.append({"track": track, "center": center, "half": half,
				"ramp": RAIL_RAMP_CLEAR, "height": BridgeProfile.RAIL_HEIGHT})
			continue
		var length: float = track.length()
		var closed: bool = track.closed
		var sampler := func(offset: float) -> Vector2: return track.to_global(track.curve.sample_baked(offset))
		features.append({"track": track, "center": center, "half": half, "length": length,
			"closed": closed, "points": BridgeProfile.sample_span(sampler, length, closed, center, half)})
	var profiles: Array = []
	for feature in features:
		profiles.append(_feature_profile(surfaces, feature, crossings))
	var work := [0]
	var supports: Dictionary = {}
	for iteration in 3:
		var next: Array = []
		for index in features.size():
			var feature: Dictionary = features[index]
			var survey := _feature_survey(surfaces, feature)
			var target := BridgeProfile.meadow_rail_target(survey.stream)
			var minimum := BridgeProfile.meadow_rail_minimum(survey.stream)
			var under := BridgeProfile.Under.MEADOW
			var base_seen := 0.0
			if survey.road:
				var base := _road_height_under(world, feature.points, road_profiles, work)
				base_seen = maxf(base_seen, base)
				var need := base + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.ROAD]
				if need > target:
					target = need
					under = BridgeProfile.Under.ROAD
				minimum = maxf(minimum, base + BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.ROAD])
			if survey.rail:
				var base := _rail_base_under(profiles, index, feature.points, work, supports)
				base_seen = maxf(base_seen, base)
				var need := base + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL]
				if need > target:
					target = need
					under = BridgeProfile.Under.RAIL
				minimum = maxf(minimum, base + BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.RAIL])
			if survey.lake:
				var need := float(BridgeProfile.RAIL_TARGET[BridgeProfile.Under.LAKE])
				if need > target:
					target = need
					under = BridgeProfile.Under.LAKE
				minimum = maxf(minimum, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.LAKE])
			if survey.walkway:
				var need := float(BridgeProfile.RAIL_TARGET[BridgeProfile.Under.WALKWAY])
				if need > target:
					target = need
					under = BridgeProfile.Under.WALKWAY
				minimum = maxf(minimum, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.WALKWAY])
			if not survey.complete:
				base_seen = maxf(base_seen, _max_known_base(profiles, road_profiles, supports, feature.track, index))
				target = maxf(target, base_seen + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL])
				minimum = maxf(minimum, base_seen + BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.RAIL])
				under = BridgeProfile.Under.RAIL
			var profile := BridgeProfile.rail_profile_for(target, minimum,
				BridgeProfile.rail_available(feature.length, feature.closed, feature.center, feature.half, crossings,
					feature.track.get_instance_id()), under, base_seen, BridgeProfile.stream_rail_ramp(survey, under))
			next.append({"track": feature.track, "center": feature.center, "half": feature.half,
				"points": feature.points, "under": under, "height": profile.height, "ramp": profile.ramp,
				"stream": profile.stream})
		profiles = next
		supports = _rail_supports(world, profiles)
	var limits: Array = []
	for profile in profiles:
		limits.append({"track": profile.track, "center": profile.center, "half": profile.half,
			"ramp": profile.ramp, "height": profile.height})
	for track in supports:
		for support in supports[track]:
			if float(support.height) < 0.001: continue
			limits.append({"track": track, "center": support.offset, "half": 0.0,
				"ramp": RAIL_RAMP_CLEAR, "height": support.height})
	limits.append_array(fallback_limits)
	return limits


static func _feature_survey(surfaces: Dictionary, feature: Dictionary) -> Dictionary:
	surfaces["work"] = 0
	surfaces["complete"] = true
	return BridgeProfile.rail_survey(surfaces, feature.points, feature.track.get_instance_id(),
		feature.center, feature.half, feature.length, feature.closed)


static func _feature_profile(surfaces: Dictionary, feature: Dictionary, crossings: Array) -> Dictionary:
	var survey := _feature_survey(surfaces, feature)
	var target := BridgeProfile.meadow_rail_target(survey.stream)
	var minimum := BridgeProfile.meadow_rail_minimum(survey.stream)
	var under := BridgeProfile.Under.MEADOW
	if survey.road:
		target = maxf(target, BridgeProfile.RAIL_TARGET[BridgeProfile.Under.ROAD])
		minimum = maxf(minimum, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.ROAD])
		under = BridgeProfile.Under.ROAD
	if survey.rail:
		target = maxf(target, BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL])
		minimum = maxf(minimum, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.RAIL])
		under = BridgeProfile.Under.RAIL
	if survey.lake:
		target = maxf(target, BridgeProfile.RAIL_TARGET[BridgeProfile.Under.LAKE])
		minimum = maxf(minimum, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.LAKE])
	if survey.walkway:
		target = maxf(target, BridgeProfile.RAIL_TARGET[BridgeProfile.Under.WALKWAY])
		minimum = maxf(minimum, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.WALKWAY])
	if not survey.complete:
		target = maxf(target, BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL])
		minimum = maxf(minimum, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.RAIL])
		under = BridgeProfile.Under.RAIL
	var profile := BridgeProfile.rail_profile_for(target, minimum,
		BridgeProfile.rail_available(feature.length, feature.closed, feature.center, feature.half, crossings,
			feature.track.get_instance_id()), under, 0.0,
		0.0 if survey.lake or survey.walkway else BridgeProfile.stream_rail_ramp(survey, under))
	return {"track": feature.track, "center": feature.center, "half": feature.half,
		"points": feature.points, "under": under, "height": profile.height, "ramp": profile.ramp,
		"stream": profile.stream}


## A junction raised by a road deck over a stream or a lake, directly or
## through a chain of raised junctions.
static func _raised_junction(world, junction: Vector2, road_ramps: Dictionary, supports: Dictionary) -> bool:
	for road in world._roads.network.curves.size():
		var curve: Curve2D = world._roads.network.curves[road]
		var offset := curve.get_closest_offset(junction)
		if curve.sample_baked(offset).distance_to(junction) > 2.0: continue
		if _road_lift(world, road, offset, road_ramps, supports) > ZEBRA_MAX_LIFT: return true
	return false


## The road height of the 3D profile: its own decks and the raised junctions.
## Level crossings only lower it, and a zebra keeps off them anyway.
static func _road_lift(world, road: int, offset: float, road_ramps: Dictionary, supports: Dictionary) -> float:
	var spans: Array = road_ramps.get(road, [])
	var raised: Array = supports.get(road, [])
	if spans.is_empty() and raised.is_empty(): return 0.0
	var curve: Curve2D = world._roads.network.curves[road]
	var length := curve.get_baked_length()
	var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
	var height := BridgeProfile.span_height(spans, offset, length, closed)
	for support in raised:
		var gap := BridgeProfile._arc_distance(offset, support.offset, length, closed)
		height = maxf(height, support.height * (1.0 - smoothstep(0, support.ramp, gap)))
	return height


## Heights a junction hands to every road through it, like the 3D build's
## road supports: road -> [{"offset", "height", "ramp"}].
static func _road_supports(world, road_ramps: Dictionary) -> Dictionary:
	var supports: Dictionary = {}
	if road_ramps.is_empty(): return supports
	var network = world._roads.network
	var links: Array = []
	for node in network.nodes:
		var first: Array = []
		for port in node.ports:
			var edge: Dictionary = network.edges[port.edge]
			var here := [edge.road, edge.start if port.direction > 0 else edge.end]
			if first.is_empty(): first = here
			elif here[0] != first[0]: links.append([first, here])
		if links.size() >= MAX_SUPPORT_LINKS: break
	for iteration in 16:
		var changed := false
		for link in links:
			var height := 0.0
			var ramp := BridgeProfile.ROAD_RAMP
			for end in link:
				height = maxf(height, _road_lift(world, end[0], end[1], road_ramps, supports))
				ramp = maxf(ramp, _support_ramp(world, end[0], end[1], road_ramps, supports))
			if height < 0.001: continue
			for end in link:
				if not supports.has(end[0]): supports[end[0]] = []
				var found := false
				for support in supports[end[0]]:
					if absf(support.offset - end[1]) > 0.1: continue
					if height > support.height + 0.0001:
						support.height = height
						changed = true
					if ramp > support.ramp + 0.01:
						support.ramp = ramp
						changed = true
					found = true
					break
				if not found:
					supports[end[0]].append({"offset": end[1], "height": height, "ramp": ramp})
					changed = true
		if not changed: break
	return supports


## A junction raised by a stream deck eases down at that deck's gentle slope.
static func _support_ramp(world, road: int, offset: float, road_ramps: Dictionary, supports: Dictionary) -> float:
	var curve: Curve2D = world._roads.network.curves[road]
	var length := curve.get_baked_length()
	var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
	for span in road_ramps.get(road, []):
		if not bool(span.get("stream", false)): continue
		var delta: float = offset - float(span.center)
		if closed: delta = wrapf(delta, -length * 0.5, length * 0.5)
		var before := delta < 0.0
		if absf(delta) <= float(span.half) + BridgeProfile.side_ramp(span, before) or BridgeProfile.flat_end(span, before, length, closed):
			return BridgeProfile.STREAM_ROAD_RAMP
	for support in supports.get(road, []):
		if support.ramp > BridgeProfile.ROAD_RAMP and BridgeProfile._arc_distance(offset, support.offset, length, closed) < support.ramp:
			return support.ramp
	return BridgeProfile.ROAD_RAMP


## The zebra and rail ramp decisions use the same water profiles as the 3D road.
static func _road_bridge_profiles(world, paths: Array) -> Dictionary:
	var surfaces := BridgeProfile.surfaces()
	for path in paths: BridgeProfile.add_path(surfaces, "walkways", path)
	for path in world._roads.paths: BridgeProfile.add_path(surfaces, "roads", path)
	for lake in world._streams.lakes: BridgeProfile.add_path(surfaces, "lakes", lake)
	for path in world._streams.paths: BridgeProfile.add_path(surfaces, "streams", path)
	var profiles: Dictionary = {}
	var used := 0
	for bridge in world._roads.bridges:
		var road := int(bridge.road)
		if road < 0 or road >= world._roads.network.curves.size(): continue
		var curve: Curve2D = world._roads.network.curves[road]
		var length := curve.get_baked_length()
		var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
		var center: float = (bridge.interval.x + bridge.interval.y) * 0.5
		var half: float = (bridge.interval.y - bridge.interval.x) * 0.5
		if used >= BridgeProfile.MAX_PROFILE_BRIDGES:
			# Beyond the profile budget keep a conservative raised road; a
			# zebra on an unknown ramp would be worse than an extra climb.
			if not profiles.has(road): profiles[road] = []
			profiles[road].append({"center": center, "half": half,
				"height": BridgeProfile.ROAD_LAKE_HEIGHT,
				"ramp": BridgeProfile.ROAD_LAKE_HEIGHT * BridgeProfile.RAMP_PER_HEIGHT,
				"lake": true, "stream": false, "points": PackedVector2Array(), "length": length, "closed": closed})
			continue
		used += 1
		var sampler := func(offset: float) -> Vector2: return curve.sample_baked(offset)
		var points := BridgeProfile.sample_span(sampler, length, closed, center, half)
		surfaces["work"] = 0
		surfaces["complete"] = true
		var over_lake := BridgeProfile.in_lake(surfaces, points, BridgeProfile.ROAD_HALF)
		var over_stream := not over_lake and BridgeProfile.path_under(surfaces, "streams", points, BridgeProfile.ROAD_STREAM_REACH)
		if not bool(surfaces["complete"]): over_lake = true
		var profile := BridgeProfile.road_profile(over_lake,
			BridgeProfile.road_available(length, closed, center, half, _road_levels(world, road)), over_stream)
		if not profiles.has(road): profiles[road] = []
		profiles[road].append({"center": center, "half": half, "height": profile.height,
			"ramp": profile.ramp, "lake": over_lake, "stream": profile.stream, "points": points, "length": length, "closed": closed})
	return profiles


static func _road_levels(world, road: int) -> Array:
	var levels: Array = []
	for crossing in world._roads.rail_crossings:
		for port in crossing.get("roads", []):
			if int(port.road) != road: continue
			levels.append({"offset": float(port.offset), "half": _level_half(world, road, float(port.offset), crossing)})
	return levels


## The same angle-corrected footprint as `_index_road_levels()` in the 3D view:
## an oblique crossing clears more of the road.
static func _level_half(world, road: int, offset: float, crossing: Dictionary) -> float:
	var curve: Curve2D = world._roads.network.curves[road]
	var road_axis: Vector2 = curve.sample_baked_with_rotation(offset).x.normalized()
	var feature = crossing.get("feature")
	var rail_axis := Vector2.UP
	if feature != null and is_instance_valid(feature):
		rail_axis = feature.global_transform.x.normalized()
	var angle := maxf(0.15, absf(road_axis.cross(rail_axis)))
	return 34.0 / angle


## The road under a rail deck, including a raised lake bridge ramp. A flat road
## stays at 0 and raises nothing.
static func _road_height_under(world, points: PackedVector2Array, road_profiles: Dictionary,
		work: Array) -> float:
	var network = world._roads.network
	var best := 0.0
	for point in points:
		for id in network.candidates(point, point):
			work[0] = int(work[0]) + 1
			if int(work[0]) > MAX_PROFILE_WORK: return MAX_PROFILE_BASE
			var segment: Dictionary = network.segments[id]
			var closest := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
			if closest.distance_to(point) > BridgeProfile.ROAD_REACH: continue
			var spans: Array = road_profiles.get(segment.road, [])
			if spans.is_empty(): continue
			var length: float = spans[0].length
			var closed: bool = spans[0].closed
			var offset: float = clampf(float(segment.start) + segment.a.distance_to(closest), 0.0, length)
			best = maxf(best, BridgeProfile.span_height(spans, offset, length, closed))
	return best


static func _max_known_base(profiles: Array, road_profiles: Dictionary, supports: Dictionary,
		exclude_track, exclude_index: int) -> float:
	var best := 0.0
	for road in road_profiles:
		for span in road_profiles[road]:
			best = maxf(best, float(span.height))
	for index in profiles.size():
		if index == exclude_index: continue
		best = maxf(best, float(profiles[index].height))
	for track in supports:
		if track == exclude_track: continue
		for support in supports[track]:
			best = maxf(best, float(support.height))
	return minf(best, MAX_PROFILE_BASE)


static func _rail_base_under(profiles: Array, current: int, points: PackedVector2Array,
		work: Array, supports: Dictionary) -> float:
	var me: Dictionary = profiles[current]
	var best := 0.0
	for index in profiles.size():
		if index == current: continue
		var other: Dictionary = profiles[index]
		if other.height > me.height - 0.01:
			if absf(other.height - me.height) > 0.01: continue
			# Equal decks crossing: one deterministic one is treated as the lower.
			if not _lower_priority(other, me): continue
		if _profile_near(points, other.points, BridgeProfile.TRACK_REACH, work):
			best = maxf(best, maxf(other.height, _support_base(supports, other.track)))
	# A track without its own bridge can still be raised only by a transferred
	# support. The 3D rail_height() sees it; include it here as well.
	for track in supports:
		if track == me.track: continue
		for support in supports[track]:
			if float(support.height) < 0.001: continue
			var at: Vector2 = track.to_global(track.curve.sample_baked(float(support.offset)))
			if _point_near(points, at, BridgeProfile.TRACK_REACH, work):
				best = maxf(best, float(support.height))
	return best


static func _point_near(points: PackedVector2Array, at: Vector2, reach: float, work: Array) -> bool:
	var squared := reach * reach
	for point in points:
		work[0] = int(work[0]) + 1
		if int(work[0]) > MAX_PROFILE_WORK: return true
		if point.distance_squared_to(at) <= squared: return true
	return false


static func _lower_priority(a: Dictionary, b: Dictionary) -> bool:
	if a.track == b.track: return float(a.center) < float(b.center)
	return int(a.track.get_instance_id()) < int(b.track.get_instance_id())


## Heights transferred through joined track ends. The 3D infrastructure builds
## the same supports; the iteration makes A -> B -> C chains transitive.
static func _rail_supports(world, profiles: Array) -> Dictionary:
	var spans_by_track: Dictionary = {}
	for profile in profiles:
		if not spans_by_track.has(profile.track): spans_by_track[profile.track] = []
		spans_by_track[profile.track].append(profile)
	var rails: Dictionary = world._roads.rail_index()
	var segments: Array = rails.segments
	var links: Array = []
	var seen: Dictionary = {}
	for track in world._tracks:
		if track.closed: continue
		for end in [0.0, track.length()]:
			var at: Vector2 = track.to_global(track.curve.sample_baked(end))
			for id in world._roads.rail_ids_at_index(rails, at):
				var segment: Dictionary = segments[id]
				if segment.track == track: continue
				if Geometry2D.get_closest_point_to_segment(at, segment.a, segment.b).distance_to(at) > 2.0: continue
				var other = segment.track
				var offset: float = other.curve.get_closest_offset(other.to_local(at))
				var key := "%d:%d:%d:%.2f" % [track.get_instance_id(), int(end), other.get_instance_id(), offset]
				if seen.has(key): continue
				seen[key] = true
				links.append([track, end, other, offset])
				if links.size() >= MAX_SUPPORT_LINKS: break
			if links.size() >= MAX_SUPPORT_LINKS: break
		if links.size() >= MAX_SUPPORT_LINKS: break
	var supports: Dictionary = {}
	for iteration in 16:
		var changed := false
		for link in links:
			var y := maxf(_support_height_at(link[0], link[1], spans_by_track, supports),
				_support_height_at(link[2], link[3], spans_by_track, supports))
			if y < 0.001: continue
			for pair in [[link[0], link[1]], [link[2], link[3]]]:
				if not supports.has(pair[0]): supports[pair[0]] = []
				var found := false
				for support in supports[pair[0]]:
					if absf(float(support.offset) - pair[1]) > 0.1: continue
					if y > support.height + 0.0001:
						support.height = y
						changed = true
					found = true
					break
				if not found:
					supports[pair[0]].append({"offset": pair[1], "height": y})
					changed = true
		if not changed: break
	return supports


static func _support_height_at(track, offset: float, spans_by_track: Dictionary, supports: Dictionary) -> float:
	var length: float = track.length()
	var height := BridgeProfile.span_height(spans_by_track.get(track, []), offset, length, track.closed)
	for support in supports.get(track, []):
		var d := BridgeProfile._arc_distance(offset, float(support.offset), length, track.closed)
		height = maxf(height, float(support.height) * (1 - smoothstep(0, RAIL_RAMP_CLEAR, d)))
	return height


static func _support_base(supports: Dictionary, track) -> float:
	var best := 0.0
	for support in supports.get(track, []):
		best = maxf(best, float(support.height))
	return minf(best, MAX_PROFILE_BASE)


static func _profile_near(a: PackedVector2Array, b: PackedVector2Array, reach: float,
		work: Array) -> bool:
	if a.is_empty() or b.is_empty(): return false
	if not BridgeProfile.bounds(a).grow(reach).intersects(BridgeProfile.bounds(b)): return false
	var squared := reach * reach
	for point in a:
		for i in b.size() - 1:
			work[0] = int(work[0]) + 1
			if int(work[0]) > MAX_PROFILE_WORK: return true
			if Geometry2D.get_closest_point_to_segment(point, b[i], b[i + 1]).distance_squared_to(point) <= squared:
				return true
	return false


static func _track_bounds_list(segments: Array) -> Array:
	var by_track: Dictionary = {}
	for segment in segments:
		var bounds: Rect2 = by_track.get(segment.track, Rect2(segment.a, Vector2.ZERO).expand(segment.b))
		by_track[segment.track] = bounds.expand(segment.a).expand(segment.b)
	return by_track.values()


static func _rail_crossing_ok(world, track, offset: float, at: Vector2, roads: Array, found: Array,
		ramp_limits: Array) -> bool:
	# A footbridge crosses water, a tunnel crosses a hill and a level crossing has
	# gates: none of them gets a second board crossing.
	for limit in ramp_limits:
		if limit.track != track: continue
		var gap := absf(limit.center - offset)
		if track.closed: gap = minf(gap, track.length() - gap)
		if gap <= limit.half + limit.ramp: return false
	for feature in world._features + world._streams.bridges:
		if feature.kind == "tunnel" and feature.covers(at): return false
	for crossing in world._roads.rail_crossings:
		if crossing.track != track: continue
		var gap := absf(crossing.track_offset - offset)
		if track.closed: gap = minf(gap, track.length() - gap)
		if gap < RAIL_LEVEL_CLEAR: return false
	# A raised bridge transfers its height to a joined track end; a board near
	# that junction would sit on the 3D support ramp.
	if not track.closed:
		for end in [0.0, track.length()]:
			if absf(offset - end) > RAIL_RAMP_CLEAR: continue
			var end_at: Vector2 = track.to_global(track.curve.sample_baked(end))
			for other in world._tracks:
				if other == track: continue
				if _track_distance(other, end_at) > 2.0: continue
				var other_at: float = other.curve.get_closest_offset(other.to_local(end_at))
				for limit in ramp_limits:
					if limit.track != other: continue
					var support_gap := absf(other_at - float(limit.center))
					if other.closed: support_gap = minf(support_gap, other.length() - support_gap)
					if support_gap <= float(limit.half) + float(limit.ramp): return false
	for crossing in roads:
		if crossing.point.distance_to(at) < ROAD_CROSSING_GAP: return false
	for other in found:
		if other.point.distance_to(at) < RAIL_CROSSING_GAP: return false
	return true


static func _footbridges(world, paths: Array, width: float) -> Array:
	var result: Array = []
	if world == null or world._streams == null: return result
	var streams = world._streams
	streams.ensure_index()
	if not streams.has_streams() and not streams.has_lakes(): return result
	var bounds_list: Array = streams.stream_bounds_list()
	if bounds_list.is_empty(): return result
	var reach: float = width * 0.5 + streams.WATER_WIDTH * 0.5 + FOOTBRIDGE_RAMP + 4.0
	var total_length := 0.0
	var used_planks := 0
	var used_posts := 0
	for path_index in paths.size():
		if result.size() >= MAX_FOOTBRIDGES: break
		var points: PackedVector2Array = paths[path_index]
		if points.size() < 2: continue
		var path_bounds := _path_bounds(points)
		for bounds in _near_bounds(bounds_list, path_bounds, reach):
			if result.size() >= MAX_FOOTBRIDGES: break
			var box: Rect2 = bounds.grow(reach)
			var clip := PackedVector2Array([
				box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
			for piece in Geometry2D.intersect_polyline_with_polygon(points, clip):
				if result.size() >= MAX_FOOTBRIDGES: break
				if piece.size() < 2: continue
				var curve := Curve2D.new()
				for point in piece: curve.add_point(point)
				var span: float = curve.get_baked_length()
				if span < 1.0: continue
				searched_water += span
				var intervals: Array = []
				for wet in streams.footbridge_intervals(curve, span, (width + FOOTBRIDGE_EXTRA_WIDTH) * 0.5):
					# A wet interval cut by the scan window cannot consume a full crossing.
					if not intervals.is_empty() and intervals[-1].x > 0.0 and wet.y < span - 0.01 and wet.x - intervals[-1].y <= 2.0 * FOOTBRIDGE_RAMP and wet.y - intervals[-1].x + 2.0 * FOOTBRIDGE_RAMP <= MAX_FOOTBRIDGE_LENGTH:
						intervals[-1].y = wet.y
					else:
						intervals.append(wet)
				for i in intervals.size():
					var interval: Vector2 = intervals[i]
					var low := maxf(interval.x - FOOTBRIDGE_RAMP, 0.0)
					var high := minf(interval.y + FOOTBRIDGE_RAMP, span)
					if i > 0: low = maxf(low, (intervals[i - 1].y + interval.x) * 0.5)
					if i + 1 < intervals.size(): high = minf(high, (interval.y + intervals[i + 1].x) * 0.5)
					var bridge := _bridge_from_interval(world, curve, interval, width, low, high)
					if bridge.is_empty(): continue
					bridge["path"] = path_index
					if (bridge.high - bridge.low) + total_length > MAX_FOOTBRIDGE_TOTAL_LENGTH: break
					var planks := bridge_planks(bridge)
					var posts := bridge_posts(bridge)
					if used_planks + planks > MAX_DRAW_PLANKS or used_posts + posts > MAX_DRAW_POSTS: continue
					if result.any(func(other): return other.points[0].distance_to(bridge.points[0]) < 1.0 and other.points[-1].distance_to(bridge.points[-1]) < 1.0): continue
					result.append(bridge)
					total_length += bridge.high - bridge.low
					used_planks += planks
					used_posts += posts
					if result.size() >= MAX_FOOTBRIDGES: break
	return result


static func _bridge_from_interval(world, curve: Curve2D, interval: Vector2, width: float, low: float, high: float) -> Dictionary:
	if high - low < STREAM_APPROACH * 1.5 or high - low > MAX_FOOTBRIDGE_LENGTH: return {}
	if interval.x - low < FOOTBRIDGE_MIN_RAMP or high - interval.y < FOOTBRIDGE_MIN_RAMP: return {}
	var offsets := PackedFloat32Array([low])
	var start := low
	for end in [interval.x, interval.y, high]:
		var steps := maxi(1, ceili((end - start) / FOOTBRIDGE_SAMPLE))
		for i in range(1, steps + 1): offsets.append(lerpf(start, end, float(i) / steps))
		start = end
	var points := PackedVector2Array()
	var heights := PackedFloat32Array()
	var crosses_lake := false
	for offset in offsets:
		var point: Vector2 = curve.sample_baked(offset)
		if world._streams.lake_at(point):
			crosses_lake = true
			break
		if world._streams.near_lake(point):
			crosses_lake = true
			break
		var distance: float = world._streams.stream_distance(point)
		var water_reach: float = world._streams.WATER_WIDTH * 0.5
		if distance <= water_reach + STREAM_APPROACH and _under_existing_bridge(world, point):
			crosses_lake = true
			break
		points.append(point)
		var rise := smoothstep(low, interval.x, offset)
		var fall := 1.0 - smoothstep(interval.y, high, offset)
		var factor := minf(rise, fall)
		heights.append(0.002 + (FOOTBRIDGE_TOP - 0.002) * factor)
	if crosses_lake or points.size() < 2: return {}
	return {"points": points, "heights": heights, "width": width + FOOTBRIDGE_EXTRA_WIDTH,
		"low": low, "high": high, "span": curve.get_baked_length(),
		"bounds": BridgeProfile.bounds(points).grow((width + FOOTBRIDGE_EXTRA_WIDTH) * 0.5)}


## A road or rail bridge already carries this part of the map: a second wooden
## deck below it would only clutter the water.
static func _under_existing_bridge(world, at: Vector2) -> bool:
	var roads = world._roads
	if roads != null:
		for bridge in roads.bridges:
			if bridge.road < 0 or bridge.road >= roads.network.curves.size(): continue
			var curve: Curve2D = roads.network.curves[bridge.road]
			var offset: float = curve.get_closest_offset(at)
			if absf(offset - (bridge.interval.x + bridge.interval.y) * 0.5) > (bridge.interval.y - bridge.interval.x) * 0.5 + 8.0: continue
			if curve.sample_baked(offset).distance_to(at) <= 34.0: return true
	for feature in world._features + world._streams.bridges:
		if feature.kind != "bridge" or feature.attached_track == null: continue
		var track = feature.attached_track
		var offset: float = track.curve.get_closest_offset(track.to_local(at))
		var gap := absf(offset - feature.dock_offset)
		if track.closed: gap = minf(gap, track.length() - gap)
		if gap > feature.half_length + 6.0: continue
		if track.to_global(track.curve.sample_baked(offset)).distance_to(at) <= 36.0: return true
	return false


## Planks the 3D deck builder makes for one bridge. Kept here so a whole bridge
## is accepted only when its complete deck fits the budget.
static func bridge_planks(bridge: Dictionary) -> int:
	var count := 0
	var points: PackedVector2Array = bridge.points
	for i in points.size() - 1:
		var span := points[i].distance_to(points[i + 1])
		var walked := 0.0
		while walked < span - 0.05:
			count += 1
			walked += 5.0
	return count


static func bridge_posts(bridge: Dictionary) -> int:
	var total := 0.0
	var points: PackedVector2Array = bridge.points
	for i in points.size() - 1: total += points[i].distance_to(points[i + 1])
	return 2 * (int(floor(maxf(0.0, total - 0.0001) / 22.0)) + 1)


static func _track_distance(track, at: Vector2) -> float:
	var local: Vector2 = track.to_local(at)
	var offset: float = track.curve.get_closest_offset(local)
	return track.to_global(track.curve.sample_baked(offset)).distance_to(at)


## Whether `point` lies on a footbridge deck; used by the 3D figures for their
## walking height. Returns -1 when the figure walks on the ground instead.
static func footbridge_height(bridges: Array, point: Vector2) -> float:
	if bridges.is_empty(): return -1.0
	for bridge in bridges:
		# Every figure asks every frame: skip decks whose box is elsewhere.
		var box: Rect2 = bridge.get("bounds", Rect2())
		if box.has_area() and not box.has_point(point): continue
		var points: PackedVector2Array = bridge.points
		var heights: PackedFloat32Array = bridge.heights
		var best := INF
		var height := -1.0
		for i in points.size() - 1:
			var closest := Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1])
			var distance := closest.distance_to(point)
			if distance >= best: continue
			best = distance
			var span: float = points[i].distance_to(points[i + 1])
			var t := 0.0 if span < 0.001 else points[i].distance_to(closest) / span
			height = lerpf(heights[i], heights[i + 1], t)
		if best <= bridge.width * 0.5: return height
	return -1.0


## Height of a board crossing deck under `point`, or -1 off the boards.
static func rail_deck_height(crossings: Array, point: Vector2) -> float:
	for crossing in crossings:
		var local: Vector2 = point - crossing.point
		var t: float = local.dot(crossing.axis)
		var a: float = local.dot(crossing.axis.orthogonal())
		if absf(a) <= crossing.deck_half and absf(t - a * crossing.shift) <= crossing.half + 1.0:
			return RAIL_PLANK_HEIGHT
	return -1.0


## --- A tapped crossing (Chodník tool) ---------------------------------------
## The child taps the road between two footpaths: this plans one short plain
## footpath straight across it. The zebra, the walking graph and the braking
## cars are derived from it like from any other footpath; nothing is saved.
const AUTO_TAP_REACH := 34.0
const AUTO_SIDE_NEAR := 26.0
const AUTO_SIDE_FAR := 88.0
const AUTO_CORRIDOR := 24.0
## Overshoot beyond the axis of the target footpath, so the graph builds a T.
const AUTO_OVERSHOOT := 3.0
const AUTO_MAX_LENGTH := 190.0
const AUTO_END_CLEAR := 24.0
const AUTO_GAP := 64.0
const AUTO_TURN_STEP := 28.0
const AUTO_MIN_STRAIGHT := 0.85
const AUTO_MIN_SQUARE := 0.85
const AUTO_STOP_CLEAR := 52.0
const AUTO_ROAD_CLEAR := 36.0
const AUTO_SAME_ROAD_SKIP := 60.0
const AUTO_SAMPLE := 6.0
const AUTO_WALK_WIDTH := 20.0
const AUTO_MIN_LENGTH := 24.0


## `{}` when there is no good place, else `{"path": [a, b], "crossing": zebra}`.
static func plan_auto_crossing(world, at: Vector2, tap_reach := AUTO_TAP_REACH) -> Dictionary:
	if world == null or world._roads == null or world._walkways == null or world._streams == null: return {}
	var walks = world._walkways
	var tapped := _tapped_road(world._roads, at, tap_reach)
	if tapped.is_empty(): return {}
	var center: Vector2 = tapped.center
	var axis: Vector2 = tapped.axis
	var normal := axis.orthogonal()
	var anchors: Array = world._walk_anchors()
	var positive := _side_target(walks, center, axis, normal, anchors)
	var negative := _side_target(walks, center, axis, -normal, anchors)
	if positive.is_empty() or negative.is_empty(): return {}
	var from: Vector2 = positive.point
	var to: Vector2 = negative.point
	if from.distance_to(to) < 0.01: return {}
	var walk_dir := (to - from).normalized()
	# Square enough to a footpath that is crossed; the T join needs a real crossing.
	for end in [positive, negative]:
		if end.has("dir") and absf(walk_dir.dot((end.dir as Vector2).orthogonal())) < MIN_SINE: return {}
	if not positive.anchored: from -= walk_dir * AUTO_OVERSHOOT
	if not negative.anchored: to += walk_dir * AUTO_OVERSHOOT
	var path := PackedVector2Array([from, to])
	var line_length := from.distance_to(to)
	if line_length < AUTO_MIN_LENGTH or line_length > AUTO_MAX_LENGTH: return {}
	var network = world._roads.network
	var hit_info := _road_hit_on(network, int(tapped.road), from, to, center)
	if hit_info.is_empty(): return {}
	var hit: Vector2 = hit_info.point
	var offset: float = hit_info.offset
	var road: int = tapped.road
	if absf(walk_dir.dot((hit_info.axis as Vector2).orthogonal())) < AUTO_MIN_SQUARE: return {}
	var curve: Curve2D = network.curves[road]
	var length := curve.get_baked_length()
	if length < 1.0: return {}
	var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
	if not closed and (offset < AUTO_END_CLEAR or offset > length - AUTO_END_CLEAR): return {}
	if _road_tangent(curve, length, closed, offset - AUTO_TURN_STEP).dot(_road_tangent(curve, length, closed, offset + AUTO_TURN_STEP)) < AUTO_MIN_STRAIGHT: return {}
	if walks.pedestrian_crossings.roads.size() >= MAX_ROAD_CROSSINGS or not walks.can_add(path): return {}
	for other in walks.pedestrian_crossings.roads:
		if other.point.distance_to(hit) < AUTO_GAP: return {}
	if walks.near_walkway(hit, 6.0): return {}
	var road_ramps := _road_bridge_profiles(world, walks.paths)
	if not _zebra_ok(world, road, offset, hit, walks.pedestrian_crossings.roads, road_ramps): return {}
	if _other_road_near(network, world._roads.paths.size(), road, offset, length, closed, from, to): return {}
	var anchored_ends: Array = []
	# Only a door, gate, platform or pier may touch its own building; a free end of a footpath may not.
	if positive.get("building", false): anchored_ends.append(positive.point)
	if negative.get("building", false): anchored_ends.append(negative.point)
	if not _free_of_buildings(world, from, to, anchored_ends): return {}
	if _wet_or_railed(world, path): return {}
	# The zebra the world will derive for this footpath (same formula as _road_crossings); the water and rail
	# checks above already keep the line from becoming a footbridge or a board crossing.
	var sine := absf(walk_dir.dot((hit_info.axis as Vector2).orthogonal()))
	var shift: float = walk_dir.dot(hit_info.axis) / walk_dir.dot((hit_info.axis as Vector2).orthogonal())
	var half: float = walks.WIDTH * 0.5 / maxf(sine, MIN_SINE)
	var best := {"point": hit, "road": road, "offset": offset, "length": length, "closed": closed,
		"axis": hit_info.axis, "direction": walk_dir, "half": half, "shift": shift,
		"stop_half": half + absf(shift) * (ZEBRA_SPAN * 0.5), "angle": sine}
	return {"path": path, "crossing": best}


static func _tapped_road(roads, at: Vector2, reach: float) -> Dictionary:
	var network = roads.network
	var best := {}
	var best_gap := reach
	var ids: Dictionary = network.candidates(at - Vector2.ONE * reach, at + Vector2.ONE * reach)
	for id in ids:
		var segment: Dictionary = network.segments[id]
		if int(segment.road) >= roads.paths.size(): continue
		var closest := Geometry2D.get_closest_point_to_segment(at, segment.a, segment.b)
		var gap := closest.distance_to(at)
		if gap > best_gap: continue
		best_gap = gap
		best = {"road": int(segment.road), "center": closest, "axis": (segment.b - segment.a).normalized(),
			"offset": float(segment.start) + (segment.a as Vector2).distance_to(closest)}
	return best


## The footpath or the anchor the crossing walks to on one side of the road:
## `{point, anchored, dir?}`, or `{}` when nothing is there.
static func _side_target(walks, center: Vector2, axis: Vector2, direction: Vector2, anchors: Array) -> Dictionary:
	var anchor := _nearest_anchor(walks, center, axis, direction, anchors)
	var near_point := center + direction * AUTO_SIDE_NEAR
	var far_point := center + direction * AUTO_SIDE_FAR
	var margin := Vector2.ONE * 2.0
	var best := {}
	var best_t := INF
	for id in walks.candidates(near_point.min(far_point) - margin, near_point.max(far_point) + margin):
		var a: Vector2 = walks._segment_points[id * 2]
		var b: Vector2 = walks._segment_points[id * 2 + 1]
		var hit = Geometry2D.segment_intersects_segment(near_point, far_point, a, b)
		if hit == null: continue
		var t := center.distance_to(hit)
		if t < best_t:
			best_t = t
			best = {"point": hit, "anchored": false, "dir": (b - a).normalized()}
	# A door or gate nearer than the footpath behind it is the better end.
	if not anchor.is_empty() and (best.is_empty() or float(anchor.across) < best_t):
		return {"point": anchor.point, "anchored": true, "building": anchor.building}
	if not best.is_empty(): return best
	# No footpath on the straight ray: the nearest one in a narrow corridor.
	var low := center - Vector2.ONE * (AUTO_SIDE_FAR + AUTO_CORRIDOR)
	var high := center + Vector2.ONE * (AUTO_SIDE_FAR + AUTO_CORRIDOR)
	var best_gap := INF
	for id in walks.candidates(low, high):
		var a: Vector2 = walks._segment_points[id * 2]
		var b: Vector2 = walks._segment_points[id * 2 + 1]
		var clipped := _clip_corridor(a - center, b - center, axis, direction)
		if clipped.is_empty(): continue
		var p: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2.ZERO, clipped[0], clipped[1])
		if p.length() < best_gap:
			best_gap = p.length()
			best = {"point": center + p, "anchored": false, "dir": (b - a).normalized()}
	if not anchor.is_empty() and Vector2(anchor.point - center).length() <= best_gap:
		best = {"point": anchor.point, "anchored": true, "building": anchor.building}
	return best


## The nearest anchor in the corridor on one side: `{point, across, building}`; `building` is false for a free
## end of a footpath.
static func _nearest_anchor(walks, center: Vector2, axis: Vector2, direction: Vector2, anchors: Array) -> Dictionary:
	var best := {}
	var best_gap := INF
	for anchor in anchors:
		var local: Vector2 = anchor - center
		var across := local.dot(direction)
		if absf(local.dot(axis)) > AUTO_CORRIDOR or across < AUTO_SIDE_NEAR or across > AUTO_SIDE_FAR: continue
		if local.length() >= best_gap: continue
		best_gap = local.length()
		best = {"point": anchor, "across": across, "building": not _is_path_end(walks, anchor)}
	return best


static func _is_path_end(walks, point: Vector2) -> bool:
	for path in walks.paths:
		if path.size() >= 2 and (path[0].is_equal_approx(point) or path[path.size() - 1].is_equal_approx(point)): return true
	return false


## The part of the segment `a`-`b` (relative to the tap) inside the corridor
## `|along| <= AUTO_CORRIDOR`, `across` in the side band; `[]` when it misses.
static func _clip_corridor(a: Vector2, b: Vector2, axis: Vector2, direction: Vector2) -> Array:
	var p := Vector2(a.dot(axis), a.dot(direction))
	var q := Vector2(b.dot(axis), b.dot(direction))
	var t0 := 0.0
	var t1 := 1.0
	var delta := q - p
	var limits := [[-1.0, 0.0, AUTO_CORRIDOR], [1.0, 0.0, AUTO_CORRIDOR], [0.0, -1.0, -AUTO_SIDE_NEAR], [0.0, 1.0, AUTO_SIDE_FAR]]
	for limit in limits:
		var slope: float = limit[0] * delta.x + limit[1] * delta.y
		var room: float = limit[2] - (limit[0] * p.x + limit[1] * p.y)
		if absf(slope) < 0.000001:
			if room < 0.0: return []
			continue
		var t: float = room / slope
		if slope < 0.0: t0 = maxf(t0, t)
		else: t1 = minf(t1, t)
		if t0 > t1: return []
	var start := p + delta * t0
	var end := p + delta * t1
	return [axis * start.x + direction * start.y, axis * end.x + direction * end.y]


## Where the crossing line meets this road: the point, its offset along the road
## and the road direction there; the intersection nearest to `center`.
static func _road_hit_on(network, road: int, from: Vector2, to: Vector2, center: Vector2) -> Dictionary:
	var best := {}
	var best_gap := INF
	for id in network.candidates(from, to):
		var segment: Dictionary = network.segments[id]
		if int(segment.road) != road: continue
		var hit = Geometry2D.segment_intersects_segment(from, to, segment.a, segment.b)
		if hit == null: continue
		var gap: float = (hit as Vector2).distance_to(center)
		if gap >= best_gap: continue
		best_gap = gap
		best = {"point": hit, "offset": float(segment.start) + (segment.a as Vector2).distance_to(hit),
			"axis": (segment.b - segment.a).normalized()}
	return best


static func _road_tangent(curve: Curve2D, length: float, closed: bool, offset: float) -> Vector2:
	var low := offset - 4.0
	var high := offset + 4.0
	if length < 1.0: return Vector2.RIGHT
	if closed:
		low = fposmod(low, length)
		high = fposmod(high, length)
	else:
		low = clampf(low, 0.0, length)
		high = clampf(high, 0.0, length)
	return (curve.sample_baked(high) - curve.sample_baked(low)).normalized()


## Another road, or a far arm of the same road, within reach of the line.
static func _other_road_near(network, roads_count: int, road: int, offset: float, length: float, closed: bool, from: Vector2, to: Vector2) -> bool:
	var margin := Vector2.ONE * AUTO_ROAD_CLEAR
	for id in network.candidates(from.min(to) - margin, from.max(to) + margin):
		var segment: Dictionary = network.segments[id]
		if int(segment.road) >= roads_count: continue
		if int(segment.road) == road:
			var first: float = segment.start
			var last: float = first + segment.span
			var near_hit := false
			for shift in ([-length, 0.0, length] if closed else [0.0]):
				if first - offset + shift <= AUTO_SAME_ROAD_SKIP and last - offset + shift >= -AUTO_SAME_ROAD_SKIP: near_hit = true
			if near_hit: continue
		if _segment_gap(from, to, segment.a, segment.b) < AUTO_ROAD_CLEAR: return true
	return false


static func _segment_gap(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(a, b, c, d) != null: return 0.0
	return minf(minf(Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c), Geometry2D.get_closest_point_to_segment(d, a, b).distance_to(d)),
		minf(Geometry2D.get_closest_point_to_segment(a, c, d).distance_to(a), Geometry2D.get_closest_point_to_segment(b, c, d).distance_to(b)))


## No stop, terminal, yard, tunnel, house, garden, playground or station in the way.
## The ends that stand at a door or a platform may touch their own building.
static func _free_of_buildings(world, from: Vector2, to: Vector2, anchored_ends: Array) -> bool:
	var samples: Array[Vector2] = []
	var count := maxi(2, ceili(from.distance_to(to) / AUTO_SAMPLE))
	for i in count + 1: samples.append(from.lerp(to, float(i) / count))
	for feature in world._features:
		if not is_instance_valid(feature) or feature.preview: continue
		var kind: String = feature.kind
		if kind == "bus_stop" and _segment_gap(from, to, feature.position, feature.position) < AUTO_STOP_CLEAR: return false
		var rect := Rect2()
		if kind == "tunnel":
			for point in samples:
				if feature.covers(point): return false
			continue
		elif feature.is_house() or kind in ["garden", "playground"]: rect = feature.placement_footprint()
		elif kind in FeatureKinds.ROAD_BUILDINGS: rect = feature.BOUNDS
		else: continue
		if _hits_box(feature, rect.grow(4.0), samples, anchored_ends, 14.0): return false
	for station in world._all_stations():
		if _hits_box(station, station.bounds_rect().grow(4.0), samples, anchored_ends, 44.0): return false
	return true


static func _hits_box(node: Node2D, rect: Rect2, samples: Array, anchored_ends: Array, skip: float) -> bool:
	for point in samples:
		var skipped := false
		for end in anchored_ends:
			if (end as Vector2).distance_to(point) < skip: skipped = true
		if skipped: continue
		if rect.has_point(node.to_local(point)): return true
	return false


## No lake, pond, stream bank or rail bed along the line: a tap never makes a
## footbridge or a level crossing.
static func _wet_or_railed(world, path: PackedVector2Array) -> bool:
	var walks = world._walkways
	if walks.crosses_lake(path) or world._deck_crosses_pond(path, "walk"): return true
	var a := path[0]
	var b := path[1]
	var count := maxi(2, ceili(a.distance_to(b) / AUTO_SAMPLE))
	for i in count + 1:
		var point := a.lerp(b, float(i) / count)
		if world._streams.near_water(point, AUTO_WALK_WIDTH * 0.5): return true
		for track in world._tracks:
			if _track_distance(track, point) < Track.BED_HALF + AUTO_WALK_WIDTH * 0.5 + 4.0: return true
	return false
