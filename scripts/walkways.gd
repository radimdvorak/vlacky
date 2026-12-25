extends Node2D
## Footpaths drawn between buildings. They are only ground to look at and to walk on:
## figures with a wish follow them to a playground, a garden or a door. No traffic, no
## junction rules; a drawn stroke can simply be laid across another.
const Stroke := preload("res://scripts/stream_art.gd")
const Crossings := preload("res://scripts/walkway_crossings.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const WIDTH := 20.0
## Derived crossing layers: a zebra sits just above the road centre line but
## below painted shadows, lamp pools and wheels; a board deck just under the
## rail head. Nothing here is saved.
const ZEBRA_HEIGHT := Crossings.ZEBRA_HEIGHT
const RAIL_PLANK_HEIGHT := Crossings.RAIL_PLANK_HEIGHT
const ROAD_WALKER_REACH := 22.0
const CROSSING_BUCKET := 64.0
const MAX_PATHS := 128
const MAX_POINTS := 2048
const MAX_TOTAL_POINTS := 16384
const MAX_TOTAL_LENGTH := 262144.0
const MAX_GRAPH_NODES := 32768
const MAX_INDEX_CELLS := 131072
const MAX_SEGMENT_CELLS := 8192
const MAX_INTERSECTION_CHECKS := 50000
const MAX_INTERSECTION_PAIRS := 4096
const MIN_LENGTH := 24.0
## Spacing of the points a figure walks between, and how close an end must be to
## another stroke to count as a join. Tolerances below are in world units.
const STEP := 16.0
const LINK := 15.0
## Ends this close to another stroke touch it visually (the ribbon is WIDTH
## wide, its outline a little wider), so they join whatever their angle.
const TOUCH_LINK := WIDTH * 0.5 + 2.0
const NODE_MERGE_DISTANCE := 0.05
const COLLINEAR_DISTANCE := 0.05
const END_JOIN_BEND := 0.2
## A spatial hash of the drawn segments, so vegetation and the finger snap do not
## walk every footpath in the world.
const BUCKET := 64.0
const ROUTE_NODE_CELL := 128.0
const EPSILON := 0.00001
var world
var model := preload("res://scripts/world_state.gd").new()
var paths: Array:
	get: return model.walkway_paths
	set(value):
		model.walkway_paths = value
		_index_built = false
var preview := PackedVector2Array()
## Several separate preview footpaths (footpaths beside a road being drawn). Set alone, `preview` or this list is used, never both.
var preview_paths: Array = []
var preview_valid := true
## The zebra shown with the footpath of a tapped crossing while the finger is down.
var preview_crossing: Dictionary = {}
## While a footpath is being drawn: the places where it may begin, end or join (ends of
## other footpaths, platforms, doors, gates), and the one under the finger.
var anchors: Array = []
var hover := Vector2.INF
## The rings of the anchors lie above the buildings, so that none is hidden under one.
var _overlay: Node2D
## Zebra stripes, board decks and footbridges, drawn above roads and below cars.
var _crossing_overlay: Node2D
## Where footpaths cross roads (zebras), rails (board decks) and water or roads
## from above (footbridges). Derived from the same footpaths; roads, rails and
## water only supply obstacles. Not the road level crossings (`Roads.rail_crossings`).
var pedestrian_crossings := {"roads": [], "rails": [], "bridges": []}
## Old name of `pedestrian_crossings`, kept for tests and tools; the same dictionary, not a copy.
var crossings: Dictionary:
	get: return pedestrian_crossings
	set(value): pedestrian_crossings = value
## Cell hash of zebra points for the traffic and counters for focused tests.
var _zebra_buckets: Dictionary = {}
var crossing_rebuilds := 0
var crossing_redraws := 0
## Work of the last graph build; the index keeps its own in `_segment_cells_list`.
var graph_cuts := 0
var graph_intersection_checks := 0
var _nodes := PackedVector2Array()
var _node_grid: Dictionary = {}
var _route_node_buckets: Dictionary = {}
var _links: Array = []
var _components := PackedInt32Array()
## Segment geometry and its spatial hash, shared by the graph, the T snap and the
## clearance queries of the landscape.
var _segment_points := PackedVector2Array()
var _segment_paths := PackedInt32Array()
var _segment_index := PackedInt32Array()
var _segment_starts := PackedFloat32Array()
var _segment_spans := PackedFloat32Array()
var _path_segments: Array = []
var _path_lengths := PackedFloat32Array()
var _segment_cells_list: Array = []
var _segment_lake_spans: Array = []
var _buckets: Dictionary = {}
var _index_cells := 0
var _index_built := false
## Bumped at every graph rebuild, so walk planning can tell whether the
## footpath graph changed since a failed search (see FigureWalks backoff).
var graph_version := 0


func _ready() -> void:
	# In the world the state is shared; a detached node in a unit test keeps its own.
	if world != null: assert(model == world.world_state)
	_overlay = Node2D.new()
	_overlay.z_index = 60
	_overlay.draw.connect(_draw_anchors)
	add_child(_overlay)
	_crossing_overlay = Node2D.new()
	# In the global layer order: above roads (-1) and rails (0), below cars (1).
	_crossing_overlay.z_as_relative = false
	_crossing_overlay.z_index = 0
	_crossing_overlay.draw.connect(_draw_crossings)
	add_child(_crossing_overlay)


func replace(value: Array) -> void:
	paths = value
	refresh()


func refresh() -> void:
	_build_index()
	_build_graph()
	refresh_crossings()
	queue_redraw()
	# Terrain decorations and the railside list keep away from footpaths too.
	if world != null and world._landscape != null: world._landscape.invalidate_clearance()


## Roads, rails and water changed under the paths: only the derived crossings
## and their picture need rebuilding.
func refresh_crossings() -> void:
	pedestrian_crossings = Crossings.build(world, paths, WIDTH)
	crossing_rebuilds += 1
	_zebra_buckets.clear()
	for index in pedestrian_crossings.roads.size():
		var crossing: Dictionary = pedestrian_crossings.roads[index]
		crossing["index"] = index
		var cell := Vector2i((crossing.point / CROSSING_BUCKET).floor())
		if not _zebra_buckets.has(cell): _zebra_buckets[cell] = []
		_zebra_buckets[cell].append(index)
	if model != null:
		model.walkway_road_crossings = pedestrian_crossings.roads
		model.walkway_rail_crossings = pedestrian_crossings.rails
		model.walkway_footbridges = pedestrian_crossings.bridges
	if _crossing_overlay != null: _crossing_overlay.queue_redraw()
	# The zebra set changed: the pedestrian signals of the signalized
	# junctions follow it (and never back into this rebuild). During a
	# road preview stroke the roads pass their non-commit flag along, so
	# the live controllers stay untouched until the stroke resolves.
	if world != null and world._roads != null: world._roads.refresh_pedestrian_signals(world._roads.signal_commit())


## A deep lake is not a stream: a footpath may not be drawn across it. An older
## saved world with one stays loadable; the 3D view and the walk graph skip it.
## Lake polygons are tested directly, so an extreme saved stroke cannot make the
## check sample millions of points.
func crosses_lake(points: PackedVector2Array) -> bool:
	if world == null or world._streams == null or world._streams.lakes.is_empty(): return false
	var streams = world._streams
	streams.ensure_index()
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var box := Rect2(a, b - a).abs()
		for id in streams.lakes.size():
			var lake: PackedVector2Array = streams.lakes[id]
			if not streams._lake_bounds[id].grow(0.5).intersects(box): continue
			if Geometry2D.is_point_in_polygon(a, lake) or Geometry2D.is_point_in_polygon(b, lake): return true
			if not Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), lake).is_empty(): return true
	return false


## Zebra crossings with a figure on or right before them. Empty unless a figure
## is walking, so the traffic pays nothing while everybody stands.
func occupied_road_crossings() -> Array:
	if pedestrian_crossings.roads.is_empty() or world == null or world._walks == null: return []
	var source: Array = world._walks.moving_figures()
	if source.is_empty(): return []
	var walkers: Array = []
	for item in source:
		if not is_instance_valid(item) or item.walk_goal.is_empty() or not item.is_moving() or not item.visible or item.inside(): continue
		walkers.append(item.global_position)
	if walkers.is_empty(): return []
	var result: Array = []
	var seen: Dictionary = {}
	var across_reach := WIDTH * 0.5 + ROAD_WALKER_REACH
	for at in walkers:
		var cell := Vector2i((at / CROSSING_BUCKET).floor())
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				for index in _zebra_buckets.get(Vector2i(cell.x + dx, cell.y + dy), []):
					if seen.has(index): continue
					var crossing: Dictionary = pedestrian_crossings.roads[index]
					var local := _deck_local(at, crossing)
					if absf(local.x) > crossing.half + 12.0 or absf(local.y) > across_reach: continue
					# On a signalized zebra showing red, a figure waiting
					# legally at the curb is no obstacle to the cars; only
					# a figure physically on the roadway holds them. On
					# green (and on every unsignalized zebra) the full
					# reach counts, so turning vehicles yield cleanly.
					if world._roads != null and world._roads.ped_signal_by_crossing.has(index) and world._traffic != null and not world._traffic.pedestrian_signal_green(index) and absf(local.y) > TrafficLights.PED_ROAD_HALF: continue
					seen[index] = true
					result.append(crossing)
	return result


## Whether a figure at `from` should wait before its next step to `to`: the whole
## step is checked against the oriented board footprint. A figure already on the
## boards always finishes its crossing.
func rail_wait(from: Vector2, to: Vector2) -> bool:
	if pedestrian_crossings.rails.is_empty() or world == null: return false
	for crossing in pedestrian_crossings.rails:
		var from_local := _deck_local(from, crossing)
		if _inside_deck(from_local, crossing, 0.0): continue
		var to_local := _deck_local(to, crossing)
		if not _segment_rect(from_local, to_local, crossing.half, crossing.deck_half): continue
		if _rail_busy(crossing): return true
	return false


## Whether a figure at `from` should wait before its next step to `to`
## because a linked zebra shows it red: the whole step is checked against
## the roadway of each signalized crossing. A figure already inside the
## roadway always finishes its crossing, and every wait registers demand
## for a phase where this crossing is green (see RoadTraffic).
func pedestrian_signal_wait(from: Vector2, to: Vector2) -> bool:
	if world == null or world._roads == null or world._roads.ped_signal_by_crossing.is_empty(): return false
	var indices: Array = world._roads.ped_signal_by_crossing.keys()
	indices.sort()
	for crossing_index in indices:
		if crossing_index < 0 or crossing_index >= pedestrian_crossings.roads.size(): continue
		var link: Dictionary = world._roads.ped_signal_by_crossing[crossing_index]
		var crossing: Dictionary = pedestrian_crossings.roads[crossing_index]
		var from_local := _deck_local(from, crossing)
		var to_local := _deck_local(to, crossing)
		if absf(from_local.x) <= crossing.half + 4.0 and absf(from_local.y) <= TrafficLights.PED_ROAD_HALF: continue
		if _segment_rect(from_local, to_local, crossing.half + 2.0, TrafficLights.PED_ROAD_HALF):
			if world._traffic != null and not world._traffic.pedestrian_signal_green(crossing_index):
				world._traffic.request_pedestrian_signal(int(link.node), int(link.group))
				return true
			# On green a vehicle that has already committed to turning out
			# over this zebra (above all a long bus) still goes first: wait
			# at the curb until it has passed. The caller re-checks after a
			# short wait, so this never blocks for long.
			if world._traffic != null and world._traffic.crossing_vehicle_committed(crossing): return true
	return false


## Where a long approach step must stop first so the pedestrian permission
## is checked at the curb, never authorized far away: when `from` is still
## farther than PED_ROAD_HALF + 16 from a linked zebra's centre line and
## the step `from -> to` enters that zebra, returns the point on the step
## just before the roadway (Vector2.INF normally).
func pedestrian_curb_stop(from: Vector2, to: Vector2) -> Vector2:
	if world == null or world._roads == null or world._roads.ped_signal_by_crossing.is_empty(): return Vector2.INF
	var indices: Array = world._roads.ped_signal_by_crossing.keys()
	indices.sort()
	var best := Vector2.INF
	var best_t := 2.0
	for crossing_index in indices:
		if crossing_index < 0 or crossing_index >= pedestrian_crossings.roads.size(): continue
		var crossing: Dictionary = pedestrian_crossings.roads[crossing_index]
		var from_local := _deck_local(from, crossing)
		var to_local := _deck_local(to, crossing)
		if absf(from_local.y) <= TrafficLights.PED_ROAD_HALF + 16.0: continue
		if not _segment_rect(from_local, to_local, crossing.half + 2.0, TrafficLights.PED_ROAD_HALF): continue
		var boundary := (TrafficLights.PED_ROAD_HALF + 2.0) * signf(from_local.y)
		var span: float = to_local.y - from_local.y
		if absf(span) < 0.000001: continue
		var t: float = (boundary - from_local.y) / span
		if t <= 0.0 or t >= 1.0 or t >= best_t: continue
		best_t = t
		best = from.lerp(to, t)
	return best


## The board footprint in a sheared frame: x is along the rail, y across it.
func _deck_local(point: Vector2, crossing: Dictionary) -> Vector2:
	var local: Vector2 = point - crossing.point
	var t: float = local.dot(crossing.axis)
	var across: float = local.dot(crossing.axis.orthogonal())
	return Vector2(t - across * crossing.shift, across)


func _inside_deck(local: Vector2, crossing: Dictionary, margin: float) -> bool:
	return absf(local.x) <= crossing.half + margin and absf(local.y) <= crossing.deck_half + margin


## Segment against the axis-aligned rectangle |x| <= half_x, |y| <= half_y.
static func _segment_rect(a: Vector2, b: Vector2, half_x: float, half_y: float) -> bool:
	var low := 0.0
	var high := 1.0
	var delta := b - a
	var p := [-delta.x, delta.x, -delta.y, delta.y]
	var q := [a.x + half_x, half_x - a.x, a.y + half_y, half_y - a.y]
	for i in 4:
		if absf(p[i]) < 0.000001:
			if q[i] < 0.0: return false
			continue
		var r: float = q[i] / p[i]
		if p[i] < 0.0: low = maxf(low, r)
		else: high = minf(high, r)
		if low > high: return false
	return true


func _rail_busy(crossing: Dictionary) -> bool:
	var track = crossing.track
	for train in world._trains:
		# A stopped train still physically occupies the boards with its cars.
		for at in train.car_locations():
			if at.track != track: continue
			var gap := absf(at.offset - crossing.track_offset)
			if track.closed: gap = minf(gap, track.length() - gap)
			if gap < 72.0: return true
		if train.is_stopped(): continue
		if train.distance_ahead_to(world._network, track, crossing.track_offset, 220.0) >= 0: return true
	return false


## The 3D height of a person on a derived deck, or -1 on the plain ground.
func crossing_height_at(at: Vector2) -> float:
	var bridge := Crossings.footbridge_height(pedestrian_crossings.bridges, at)
	if bridge >= 0.0: return bridge
	for crossing in pedestrian_crossings.rails:
		var local: Vector2 = at - crossing.point
		var t: float = local.dot(crossing.axis)
		var a: float = local.dot(crossing.axis.orthogonal())
		if absf(a) <= crossing.deck_half and absf(t - a * crossing.shift) <= crossing.half + 1.0:
			return RAIL_PLANK_HEIGHT
	return -1.0


## Shows (or hides) the places a footpath can be tied to.
func set_anchors(points: Array, hovered := Vector2.INF) -> void:
	if points == anchors and hovered == hover: return
	anchors = points
	hover = hovered
	if _overlay != null: _overlay.queue_redraw()


## The anchor nearest to `point` within `reach`, or INF.
func anchor_near(point: Vector2, reach: float) -> Vector2:
	var best := Vector2.INF
	var nearest := reach
	for anchor in anchors:
		var distance: float = anchor.distance_to(point)
		if distance <= nearest:
			nearest = distance
			best = anchor
	return best


## The closest point on the course of an existing footpath within `reach`, or INF.
## Used while drawing to end a stroke on another one (a T join).
func nearest_point_on_paths(point: Vector2, reach: float) -> Vector2:
	_ensure_index()
	var best := reach
	var result := Vector2.INF
	var radius := maxf(reach, 0.01)
	var low := Vector2i(((point - Vector2.ONE * radius) / BUCKET).floor())
	var high := Vector2i(((point + Vector2.ONE * radius) / BUCKET).floor())
	var seen: Dictionary = {}
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for id in _buckets.get(Vector2i(x, y), PackedInt32Array()):
				if seen.has(id): continue
				seen[id] = true
				var closest := Geometry2D.get_closest_point_to_segment(point, _segment_points[id * 2], _segment_points[id * 2 + 1])
				var distance := closest.distance_to(point)
				if distance <= best:
					best = distance
					result = closest
	return result


## Segment ids stored in spatial buckets intersecting `[low, high]`.
func candidates(low: Vector2, high: Vector2) -> PackedInt32Array:
	_ensure_index()
	var result := PackedInt32Array()
	if _buckets.is_empty(): return result
	var cell_low := Vector2i((low.min(high) / BUCKET).floor())
	var cell_high := Vector2i((low.max(high) / BUCKET).floor())
	var seen: Dictionary = {}
	for y in range(cell_low.y, cell_high.y + 1):
		for x in range(cell_low.x, cell_high.x + 1):
			for id in _buckets.get(Vector2i(x, y), PackedInt32Array()):
				if seen.has(id): continue
				seen[id] = true
				result.append(id)
	return result


## Whether `bounds` (in `node` local coordinates) overlaps any footpath ribbon. Paths keyed in `skip_paths` are ignored.
func footprint_blocked(node: Node2D, bounds: Rect2, skip_paths := {}) -> bool:
	_ensure_index()
	if _buckets.is_empty(): return false
	var area := bounds.grow(WIDTH * 0.5 + 2.0)
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for corner in [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]:
		var world_corner := node.to_global(corner)
		low = low.min(world_corner)
		high = high.max(world_corner)
	var center := area.get_center()
	var half_x := area.size.x * 0.5
	var half_y := area.size.y * 0.5
	var cell_low := Vector2i((low / BUCKET).floor())
	var cell_high := Vector2i((high / BUCKET).floor())
	var seen: Dictionary = {}
	for y in range(cell_low.y, cell_high.y + 1):
		for x in range(cell_low.x, cell_high.x + 1):
			for id in _buckets.get(Vector2i(x, y), PackedInt32Array()):
				if seen.has(id): continue
				seen[id] = true
				if skip_paths.has(_segment_paths[id]): continue
				var a := node.to_local(_segment_points[id * 2]) - center
				var b := node.to_local(_segment_points[id * 2 + 1]) - center
				if _segment_rect(a, b, half_x, half_y): return true
	return false


## Whether the centre of a drawn footpath is within `margin` plus half its width. Paths keyed in `skip_paths` are ignored.
func near_walkway(point: Vector2, margin := 0.0, skip_paths := {}) -> bool:
	_ensure_index()
	var reach := WIDTH * 0.5 + margin
	var low := Vector2i(((point - Vector2.ONE * reach) / BUCKET).floor())
	var high := Vector2i(((point + Vector2.ONE * reach) / BUCKET).floor())
	var seen: Dictionary = {}
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for id in _buckets.get(Vector2i(x, y), PackedInt32Array()):
				if seen.has(id): continue
				seen[id] = true
				if skip_paths.has(_segment_paths[id]): continue
				if Geometry2D.get_closest_point_to_segment(point, _segment_points[id * 2], _segment_points[id * 2 + 1]).distance_squared_to(point) <= reach * reach: return true
	return false


func set_preview(value: PackedVector2Array, valid := true) -> void:
	preview = value
	preview_paths = []
	preview_valid = valid
	_clear_preview_crossing()
	queue_redraw()


## A tapped crossing: the short footpath and the zebra it will get.
func set_preview_crossing(path: PackedVector2Array, crossing: Dictionary) -> void:
	preview = path
	preview_paths = []
	preview_valid = true
	preview_crossing = crossing
	if _crossing_overlay != null: _crossing_overlay.queue_redraw()
	queue_redraw()


func _clear_preview_crossing() -> void:
	if preview_crossing.is_empty(): return
	preview_crossing = {}
	if _crossing_overlay != null: _crossing_overlay.queue_redraw()


## Several preview footpaths at once; they replace a single `preview`.
func set_preview_paths(value: Array, valid := true) -> void:
	preview_paths = value
	preview = PackedVector2Array()
	preview_valid = valid
	_clear_preview_crossing()
	queue_redraw()


## Repaints every footpath layer after a season or appearance change; the
## crossing bars have their own winter palette.
func redraw_all() -> void:
	crossing_redraws += 1
	queue_redraw()
	if _overlay != null: _overlay.queue_redraw()
	if _crossing_overlay != null: _crossing_overlay.queue_redraw()


static func length(points: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, points.size()): total += points[i - 1].distance_to(points[i])
	return total


func can_add(points: PackedVector2Array) -> bool:
	if points.size() < 2 or points.size() > MAX_POINTS or paths.size() >= MAX_PATHS: return false
	var total := points.size()
	var total_length := length(points)
	for path in paths:
		total += path.size()
		total_length += length(path)
	return total <= MAX_TOTAL_POINTS and total_length <= MAX_TOTAL_LENGTH


## Removes what lies under the eraser, splitting strokes where it passes. A drag
## may skip the graph rebuild: the paths and the picture change at once, and
## `refresh()` runs once when the finger is lifted.
func erase(from: Vector2, to: Vector2, radius: float, rebuild := true) -> bool:
	var cut := PackedVector2Array()
	if from.distance_to(to) < 0.01:
		for i in 32: cut.append(from + Vector2.from_angle(TAU * i / 32.0) * radius)
	else:
		cut = Geometry2D.offset_polyline(PackedVector2Array([from, to]), radius, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)[0]
	var result: Array = []
	var total := 0
	var changed := false
	for points in paths:
		var pieces: Array = Geometry2D.clip_polyline_with_polygon(points, cut)
		if pieces.size() == 1 and _same_polyline(pieces[0], points):
			result.append(points)
			total += points.size()
			continue
		changed = true
		for piece in pieces:
			if piece.size() >= 2 and length(piece) >= 8:
				total += piece.size()
				result.append(piece)
	if not changed: return false
	if result.size() > MAX_PATHS or total > MAX_TOTAL_POINTS: return false
	paths = result
	queue_redraw()
	if rebuild: refresh()
	return true


func _same_polyline(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	if a.size() != b.size(): return false
	for i in a.size():
		if a[i].distance_squared_to(b[i]) > 0.000001: return false
	return true


func path_length(id: int) -> float:
	_ensure_index()
	return _path_lengths[id] if id >= 0 and id < _path_lengths.size() else 0.0


func _ensure_index() -> void:
	if not _index_built: _build_index()


func _build_index() -> void:
	_segment_points = PackedVector2Array()
	_segment_paths = PackedInt32Array()
	_segment_index = PackedInt32Array()
	_segment_starts = PackedFloat32Array()
	_segment_spans = PackedFloat32Array()
	_path_segments = []
	_path_lengths = PackedFloat32Array()
	_segment_cells_list = []
	_segment_lake_spans = []
	_buckets.clear()
	_index_cells = 0
	for path_index in paths.size():
		var points: PackedVector2Array = paths[path_index]
		var ids := PackedInt32Array()
		var offset := 0.0
		for i in range(1, points.size()):
			var a := points[i - 1]
			var b := points[i]
			var span := a.distance_to(b)
			if span <= EPSILON: continue
			var id := _segment_paths.size()
			_segment_points.append(a)
			_segment_points.append(b)
			_segment_paths.append(path_index)
			_segment_index.append(i - 1)
			_segment_starts.append(offset)
			_segment_spans.append(span)
			offset += span
			ids.append(id)
			var cells := _segment_cells(a, b)
			_segment_cells_list.append(cells)
			_segment_lake_spans.append(_lake_spans(a, b))
			for cell in cells:
				if not _bucket_add(cell, id): break
		_path_segments.append(ids)
		_path_lengths.append(offset)
	_index_built = true


## The cells a segment really crosses (DDA). A saved point far outside the map
## must not make the whole AABB of the segment enumerate cells.
## Parameter intervals of one segment that lie inside a lake. The waterline
## becomes a graph cut, so the dry parts on both shores stay walkable.
func _lake_spans(a: Vector2, b: Vector2) -> Array:
	var result: Array = []
	if world == null or world._streams == null or world._streams.lakes.is_empty(): return result
	var streams = world._streams
	streams.ensure_index()
	var length := a.distance_to(b)
	if length < 0.001: return result
	var eps := 0.5 / maxf(length, 1.0)
	var box := Rect2(a, b - a).abs()
	for id in streams.lakes.size():
		var lake: PackedVector2Array = streams.lakes[id]
		if not streams._lake_bounds[id].grow(0.5).intersects(box): continue
		for piece in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), lake):
			if piece.size() < 2: continue
			var t0 := clampf(a.distance_to(piece[0]) / length, 0.0, 1.0)
			var t1 := clampf(a.distance_to(piece[piece.size() - 1]) / length, 0.0, 1.0)
			if t1 < t0:
				var swap := t0
				t0 = t1
				t1 = swap
			if t1 - t0 > eps: result.append(Vector2(t0, t1))
	if result.size() > 1:
		result.sort_custom(func(x, y): return x.x < y.x)
		var merged: Array = []
		for interval in result:
			if not merged.is_empty() and interval.x <= merged[-1].y + eps:
				merged[-1].y = maxf(merged[-1].y, interval.y)
			else:
				merged.append(interval)
		result = merged
	return result


func _segment_dry(id: int, from_t: float, to_t: float) -> bool:
	var length := _segment_points[id * 2].distance_to(_segment_points[id * 2 + 1])
	var eps := 0.5 / maxf(length, 1.0)
	for span in _segment_lake_spans[id]:
		if to_t > span.x + eps and from_t < span.y - eps: return false
	return true


func _segment_cells(a: Vector2, b: Vector2) -> Array:
	var cells: Array = []
	## Every cell in `cells`, for O(1) corner checks (same order, same duplicates).
	var seen: Dictionary = {}
	var delta := b - a
	var cell := Vector2i((a / BUCKET).floor())
	var end := Vector2i((b / BUCKET).floor())
	cells.append(cell)
	seen[cell] = true
	if delta.length_squared() <= EPSILON * EPSILON:
		if end != cell: cells.append(end)
		return cells
	var step := Vector2i(1 if delta.x > 0.0 else -1, 1 if delta.y > 0.0 else -1)
	var t_delta_x := INF
	var t_delta_y := INF
	var t_max_x := INF
	var t_max_y := INF
	if absf(delta.x) > EPSILON:
		t_delta_x = absf(BUCKET / delta.x)
		t_max_x = ((cell.x + (1 if step.x > 0 else 0)) * BUCKET - a.x) / delta.x
	if absf(delta.y) > EPSILON:
		t_delta_y = absf(BUCKET / delta.y)
		t_max_y = ((cell.y + (1 if step.y > 0 else 0)) * BUCKET - a.y) / delta.y
	var guard := 0
	while guard < MAX_SEGMENT_CELLS:
		if cell == end: break
		var next_t := minf(t_max_x, t_max_y)
		if next_t >= 1.0 - EPSILON: break
		if t_max_x < t_max_y - EPSILON:
			cell.x += step.x
			t_max_x += t_delta_x
			cells.append(cell)
			seen[cell] = true
		elif t_max_y < t_max_x - EPSILON:
			cell.y += step.y
			t_max_y += t_delta_y
			cells.append(cell)
			seen[cell] = true
		else:
			# A corner touches both neighbouring cells before leaving diagonally.
			var side_x := Vector2i(cell.x + step.x, cell.y)
			var side_y := Vector2i(cell.x, cell.y + step.y)
			if not seen.has(side_x):
				cells.append(side_x)
				seen[side_x] = true
			if not seen.has(side_y):
				cells.append(side_y)
				seen[side_y] = true
			cell.x += step.x
			cell.y += step.y
			t_max_x += t_delta_x
			t_max_y += t_delta_y
			cells.append(cell)
			seen[cell] = true
		guard += 1
	if cells.is_empty() or cells[-1] != end: cells.append(end)
	return cells


func _bucket_add(cell: Vector2i, id: int) -> bool:
	if _index_cells >= MAX_INDEX_CELLS: return false
	if not _buckets.has(cell): _buckets[cell] = PackedInt32Array()
	_buckets[cell].append(id)
	_index_cells += 1
	return true


## The graph a figure walks on: points along every stroke, linked to the next one,
## plus exact nodes at real crossings, collinear overlaps and ends resting on
## another stroke. Ends are the only place where a near miss may join; two
## parallel courses never short-cut the grass between them.
func _build_graph() -> void:
	_ensure_index()
	_nodes = PackedVector2Array()
	_node_grid.clear()
	_route_node_buckets.clear()
	_links = []
	var segment_count := _segment_paths.size()
	var cuts: Array = []
	cuts.resize(segment_count)
	for id in segment_count:
		cuts[id] = []
		var a := _segment_points[id * 2]
		var b := _segment_points[id * 2 + 1]
		_add_cut(cuts[id], 0.0, -1, a, b)
		_add_cut(cuts[id], 1.0, -1, a, b)
		for span in _segment_lake_spans[id]:
			_add_cut(cuts[id], span.x, -1, a, b)
			_add_cut(cuts[id], span.y, -1, a, b)
	# Walking samples every STEP along every stroke, with a hard budget so an
	# extreme saved stroke cannot make millions of nodes. They are appended in
	# order, so no merge scan is needed here.
	var sample_budget := MAX_GRAPH_NODES / 2
	for path_index in paths.size():
		var total := 0.0
		var next_at := STEP
		for id in _path_segments[path_index]:
			var a := _segment_points[id * 2]
			var b := _segment_points[id * 2 + 1]
			var segment := a.distance_to(b)
			while next_at <= total + segment and sample_budget > 0:
				var t := (next_at - total) / segment
				if t > EPSILON and t < 1.0 - EPSILON:
					cuts[id].append({"t": t, "pairs": []})
					sample_budget -= 1
				next_at += STEP
			total += segment
	# Exact intersections between segments, including parts of one stroke that meet
	# far from each other (a loop drawn back over itself), and collinear overlaps.
	# The work budget keeps a pathological pile of segments in one cell bounded.
	var pair_count := 0
	var intersection_checks := 0
	var budget_hit := false
	for a in segment_count:
		if budget_hit: break
		var a0 := _segment_points[a * 2]
		var a1 := _segment_points[a * 2 + 1]
		var seen: Dictionary = {}
		for cell in _segment_cells_list[a]:
			if budget_hit: break
			for dx in range(-1, 2):
				if budget_hit: break
				for dy in range(-1, 2):
					if budget_hit: break
					for b in _buckets.get(Vector2i(cell.x + dx, cell.y + dy), PackedInt32Array()):
						if budget_hit: break
						if b <= a or seen.has(b): continue
						seen[b] = true
						intersection_checks += 1
						if intersection_checks > MAX_INTERSECTION_CHECKS:
							budget_hit = true
							break
						if _segment_paths[a] == _segment_paths[b] and absi(_segment_index[a] - _segment_index[b]) <= 1: continue
						var b0 := _segment_points[b * 2]
						var b1 := _segment_points[b * 2 + 1]
						var overlap := _collinear_overlap(a0, a1, b0, b1)
						if not overlap.is_empty():
							for at in overlap:
								if pair_count >= MAX_INTERSECTION_PAIRS:
									budget_hit = true
									break
								var pair := pair_count
								pair_count += 1
								_add_cut(cuts[a], _parameter(at, a0, a1), pair, a0, a1)
								_add_cut(cuts[b], _parameter(at, b0, b1), pair, b0, b1)
							continue
						var hit = Geometry2D.segment_intersects_segment(a0, a1, b0, b1)
						if hit == null: continue
						if pair_count >= MAX_INTERSECTION_PAIRS:
							budget_hit = true
							break
						var at: Vector2 = hit
						var pair := pair_count
						pair_count += 1
						_add_cut(cuts[a], _parameter(at, a0, a1), pair, a0, a1)
						_add_cut(cuts[b], _parameter(at, b0, b1), pair, b0, b1)
	# Ends that stop a ribbon's width short of another stroke: the finger meant
	# a T join, but the stroke ends before touching. Project the end onto the
	# nearest eligible segment of a different stroke within TOUCH_LINK and
	# pair the cut with the end's own node. Eligibility (the stroke runs
	# towards the segment, the short link stays out of a lake) is judged
	# before ranking by distance, so a closer parallel neighbour the end
	# merely passes cannot suppress the real T join beyond it. Only ends join
	# this way, so parallel mid-course segments stay apart. The scan counts
	# against the same intersection budget as the exact phase above.
	for path_index in paths.size():
		if budget_hit or pair_count >= MAX_INTERSECTION_PAIRS: break
		var end_points: PackedVector2Array = paths[path_index]
		if end_points.size() < 2: continue
		for vertex in [0, end_points.size() - 1]:
			if budget_hit or pair_count >= MAX_INTERSECTION_PAIRS: break
			var end_point: Vector2 = end_points[vertex]
			var neighbour: Vector2 = end_points[1] if vertex == 0 else end_points[end_points.size() - 2]
			var outward := end_point - neighbour
			if outward.length_squared() < 0.000001: continue
			var best_id := -1
			var best_point := Vector2.INF
			var best_distance := TOUCH_LINK
			for id in candidates(end_point - Vector2.ONE * TOUCH_LINK, end_point + Vector2.ONE * TOUCH_LINK):
				if intersection_checks >= MAX_INTERSECTION_CHECKS:
					budget_hit = true
					break
				intersection_checks += 1
				if _segment_paths[id] == path_index: continue
				var seg_a := _segment_points[id * 2]
				var seg_b := _segment_points[id * 2 + 1]
				var closest := Geometry2D.get_closest_point_to_segment(end_point, seg_a, seg_b)
				var distance := closest.distance_to(end_point)
				if distance > best_distance or distance <= NODE_MERGE_DISTANCE: continue
				if (closest - end_point).dot(outward) <= 0.0: continue
				if crosses_lake(PackedVector2Array([end_point, closest])): continue
				if world != null and world._streams != null and (world._streams.lake_at(closest) or world._streams.lake_at(end_point)): continue
				best_distance = distance
				best_id = id
				best_point = closest
			if best_id < 0: continue
			var touch_pair := pair_count
			pair_count += 1
			var target_a := _segment_points[best_id * 2]
			var target_b := _segment_points[best_id * 2 + 1]
			_add_cut(cuts[best_id], _parameter(best_point, target_a, target_b), touch_pair, target_a, target_b)
			var own_ids: Array = _path_segments[path_index]
			var own_id: int = own_ids[0] if vertex == 0 else own_ids[own_ids.size() - 1]
			_add_cut(cuts[own_id], 0.0 if vertex == 0 else 1.0, touch_pair, _segment_points[own_id * 2], _segment_points[own_id * 2 + 1])
	graph_intersection_checks = intersection_checks
	graph_cuts = 0
	for rows in cuts: graph_cuts += rows.size()
	# Ends that nearly touch another end: ends within TOUCH_LINK touch
	# visually, so they join at any angle; a wider gap joins only when both
	# strokes run on towards each other. An end near the middle of a parallel
	# stroke never short-cuts the grass (the T joins above are ends only).
	var pending: Array = []
	for first in paths.size():
		var first_points: PackedVector2Array = paths[first]
		if first_points.size() < 2: continue
		for second in range(first + 1, paths.size()):
			var second_points: PackedVector2Array = paths[second]
			if second_points.size() < 2: continue
			for first_vertex in [0, first_points.size() - 1]:
				for second_vertex in [0, second_points.size() - 1]:
					var gap := first_points[first_vertex].distance_to(second_points[second_vertex])
					if gap > LINK or gap < NODE_MERGE_DISTANCE: continue
					if gap <= TOUCH_LINK:
						pending.append({"path": first, "vertex": first_vertex, "other": second, "other_vertex": second_vertex})
						continue
					var first_dir: Vector2 = first_points[1] - first_points[0] if first_vertex == 0 else first_points[-1] - first_points[-2]
					var second_dir: Vector2 = second_points[1] - second_points[0] if second_vertex == 0 else second_points[-1] - second_points[-2]
					var toward_second := (second_points[second_vertex] - first_points[first_vertex]).normalized()
					var toward_first := -toward_second
					if absf(first_dir.normalized().cross(toward_second)) > END_JOIN_BEND: continue
					if absf(second_dir.normalized().cross(toward_first)) > END_JOIN_BEND: continue
					pending.append({"path": first, "vertex": first_vertex, "other": second, "other_vertex": second_vertex})
	# One chain per stroke, split at every cut. A shared vertex of two neighbouring
	# segments keeps one node, so a bend is never cut by a duplicate.
	var pair_nodes: Dictionary = {}
	var path_vertices: Array = []
	for path_index in paths.size():
		var points: PackedVector2Array = paths[path_index]
		var vertices := PackedInt32Array()
		vertices.resize(points.size())
		vertices.fill(-1)
		path_vertices.append(vertices)
		var previous := -1
		var previous_t := 0.0
		for id in _path_segments[path_index]:
			var rows: Array = cuts[id]
			rows.sort_custom(func(x, y): return float(x["t"]) < float(y["t"]))
			var a := _segment_points[id * 2]
			var b := _segment_points[id * 2 + 1]
			var segment := _segment_index[id]
			for row in rows:
				var t: float = row["t"]
				var node := -1
				if t <= EPSILON:
					if previous >= 0: node = previous
					else: node = _add_node(a)
					vertices[segment] = node
				elif t >= 1.0 - EPSILON:
					node = _add_node(b)
					vertices[segment + 1] = node
				else:
					node = _add_node(a.lerp(b, t))
				row["node"] = node
				if node < 0: continue
				for pair in row["pairs"]:
					if not pair_nodes.has(pair): pair_nodes[pair] = []
					pair_nodes[pair].append(node)
				if previous >= 0 and node != previous and _segment_dry(id, previous_t, t): _connect(previous, node)
				previous = node
				previous_t = t
	for pair in pair_nodes:
		var nodes: Array = pair_nodes[pair]
		if world != null and world._streams != null and world._streams.lake_at(_nodes[nodes[0]]): continue
		for i in range(1, nodes.size()): _connect(nodes[0], nodes[i])
	for item in pending:
		var source: int = path_vertices[item["path"]][item["vertex"]]
		var target: int = path_vertices[item["other"]][item["other_vertex"]]
		if target < 0 or source < 0: continue
		if crosses_lake(PackedVector2Array([_nodes[source], _nodes[target]])): continue
		_connect(source, target)
	_components.resize(_nodes.size())
	_components.fill(-1)
	var component := 0
	for i in _nodes.size():
		if _components[i] >= 0: continue
		var pending_nodes := [i]
		_components[i] = component
		while not pending_nodes.is_empty():
			var node: int = pending_nodes.pop_back()
			for neighbour in _links[node]:
				if _components[neighbour] >= 0: continue
				_components[neighbour] = component
				pending_nodes.append(neighbour)
		component += 1
	for i in _nodes.size():
		var at := _nodes[i]
		var cell := Vector2i(floori(at.x / ROUTE_NODE_CELL), floori(at.y / ROUTE_NODE_CELL))
		if not _route_node_buckets.has(cell): _route_node_buckets[cell] = PackedInt32Array()
		_route_node_buckets[cell].append(i)
	graph_version += 1


func _add_node(at: Vector2) -> int:
	var cell := Vector2i(floori(at.x), floori(at.y))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for i in _node_grid.get(Vector2i(cell.x + dx, cell.y + dy), []):
				if _nodes[i].distance_squared_to(at) <= NODE_MERGE_DISTANCE * NODE_MERGE_DISTANCE: return i
	if _nodes.size() >= MAX_GRAPH_NODES: return -1
	var index := _nodes.size()
	_nodes.append(at)
	_links.append([])
	var key := Vector2i(floori(at.x), floori(at.y))
	_node_grid[key] = _node_grid.get(key, []) + [index]
	return index


func _add_cut(rows: Array, t: float, pair: int, a: Vector2, b: Vector2) -> Dictionary:
	var at := clampf(t, 0.0, 1.0)
	var point := a.lerp(b, at)
	for row in rows:
		if point.distance_squared_to(a.lerp(b, float(row["t"]))) <= NODE_MERGE_DISTANCE * NODE_MERGE_DISTANCE:
			if pair >= 0:
				var pairs: Array = row["pairs"]
				if pair not in pairs: pairs.append(pair)
			return row
	var row := {"t": at, "pairs": []}
	if pair >= 0: row["pairs"].append(pair)
	rows.append(row)
	return row


## Overlap of two collinear segments, as the two world-space ends of the shared
## part. Empty when the segments are not collinear or only touch at a point.
func _collinear_overlap(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> Array:
	var da := a1 - a0
	var db := b1 - b0
	var length_a := da.length()
	var length_b := db.length()
	if length_a <= EPSILON or length_b <= EPSILON: return []
	var direction := da / length_a
	if absf(direction.cross(db / length_b)) > 0.0001: return []
	if absf(direction.cross(b0 - a0)) > COLLINEAR_DISTANCE: return []
	if absf(direction.cross(b1 - a0)) > COLLINEAR_DISTANCE: return []
	if absf((db / length_b).cross(a0 - b0)) > COLLINEAR_DISTANCE: return []
	if absf((db / length_b).cross(a1 - b0)) > COLLINEAR_DISTANCE: return []
	var span := length_a * length_a
	var t0 := (b0 - a0).dot(da) / span
	var t1 := (b1 - a0).dot(da) / span
	var low := maxf(0.0, minf(t0, t1))
	var high := minf(1.0, maxf(t0, t1))
	if (high - low) * length_a <= NODE_MERGE_DISTANCE: return []
	return [a0 + da * low, a0 + da * high]


static func _parameter(at: Vector2, a: Vector2, b: Vector2) -> float:
	var span := a.distance_squared_to(b)
	if span <= 0.0000001: return 0.0
	return clampf((at - a).dot(b - a) / span, 0.0, 1.0)


func _connect(a: int, b: int) -> void:
	if b not in _links[a]: _links[a].append(b)
	if a not in _links[b]: _links[b].append(a)


## All graph node indices whose bucket can overlap the circle `(point, reach)`.
func _nodes_near_buckets(point: Vector2, reach: float) -> PackedInt32Array:
	if reach < 0.0 or _nodes.is_empty(): return PackedInt32Array()
	var low := Vector2i(floori((point.x - reach) / ROUTE_NODE_CELL), floori((point.y - reach) / ROUTE_NODE_CELL))
	var high := Vector2i(floori((point.x + reach) / ROUTE_NODE_CELL), floori((point.y + reach) / ROUTE_NODE_CELL))
	if (high.x - low.x + 1) * (high.y - low.y + 1) > 64:
		var all := PackedInt32Array()
		all.resize(_nodes.size())
		for i in _nodes.size(): all[i] = i
		return all
	var result := PackedInt32Array()
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var bucket = _route_node_buckets.get(Vector2i(x, y))
			if bucket != null: result.append_array(bucket)
	return result


## The graph node closest to `point` within `reach`, or -1.
func nearest_node(point: Vector2, reach: float) -> int:
	if reach < 0.0: return -1
	var best := -1
	var nearest := reach * reach
	for i in _nodes_near_buckets(point, reach):
		var distance_sq := _nodes[i].distance_squared_to(point)
		if distance_sq <= nearest:
			nearest = distance_sq
			best = i
	return best


## The way along the footpaths from near `from` to near `to` (the points to walk
## through, in order), or an empty array when they do not meet. The optional
## predicates filter the start link (`approach`), the graph edges (`edge_ok`,
## called with both node points) and the goal nodes (`goal_ok`, called with the
## node point): the search runs towards every admissible goal node of a start's
## component and, when none is reachable there, on to the next start. A caller
## planning several routes with the same `edge_ok` may pass a shared
## `edge_memo_in` dictionary to reuse its edge verdicts across the calls.
## With `any_goal` the search stops at the first admissible goal reached
## (existence only; the usual nearest-first pick is unchanged otherwise).
func route(from: Vector2, to: Vector2, reach_from: float, reach_to: float, approach := Callable(), edge_ok := Callable(), goal_ok := Callable(), edge_memo_in = null, any_goal := false) -> PackedVector2Array:
	if reach_to < 0.0: return PackedVector2Array()
	var goals := {}
	var reach_to_sq := reach_to * reach_to
	for i in _nodes_near_buckets(to, reach_to):
		var gap_sq := to.distance_squared_to(_nodes[i])
		var component: int = _components[i]
		if gap_sq > reach_to_sq: continue
		if not goals.has(component): goals[component] = []
		goals[component].append({"node": i, "distance": gap_sq})
	if goals.is_empty(): return PackedVector2Array()
	for component in goals:
		goals[component].sort_custom(func(a, b): return a.distance < b.distance)
	var candidates: Array = []
	var reach_from_sq := reach_from * reach_from
	for i in _nodes_near_buckets(from, reach_from):
		var component: int = _components[i]
		if not goals.has(component): continue
		var gap := from.distance_squared_to(_nodes[i])
		if gap > reach_from_sq: continue
		candidates.append({"node": i, "distance": gap})
	candidates.sort_custom(func(a, b): return a.distance < b.distance)
	# Each start is searched towards the whole set of goal nodes of its
	# component (nearest first): filtering edges can strand the nearest
	# goal, and another start may still reach a farther one. Goal verdicts
	# are evaluated only once a goal is actually reached (plus nearer
	# un-done neighbours when an admissible goal is found, to allow early
	# exit without changing the nearest-first pick). Unreachable goals are
	# never evaluated when no reached goal is admissible. Edge verdicts use
	# packed integer node-pair keys scoped to the current graph_version.
	var goal_memo: Dictionary = {}
	var edge_memo: Dictionary = edge_memo_in if edge_memo_in is Dictionary else {}
	if int(edge_memo.get(-1, -1)) != graph_version:
		edge_memo.clear()
		edge_memo[-1] = graph_version
	var exhausted_set: Dictionary = {}
	var heur: Dictionary = {}
	var comp_ranks: Dictionary = {}
	for candidate in candidates:
		var start: int = candidate.node
		if exhausted_set.has(start): continue
		if approach.is_valid() and not approach.call(from, _nodes[start]): continue
		var comp_key: int = _components[start]
		var comp_goals: Array = goals[comp_key]
		if comp_goals.is_empty(): continue
		if not comp_ranks.has(comp_key):
			var ranks: Dictionary = {}
			for k in comp_goals.size(): ranks[int(comp_goals[k].node)] = k
			comp_ranks[comp_key] = ranks
		var goal_rank: Dictionary = comp_ranks[comp_key]
		var best_goal := -1
		var best_rank := comp_goals.size()
		var cost: Dictionary = {start: 0.0}
		var came: Dictionary = {}
		var open: Array = [start]
		var in_open: Dictionary = {start: true}
		var done: Dictionary = {}
		var goal := -1
		while not open.is_empty():
			var best := 0
			for i in open.size():
				var node_at: int = open[i]
				if not heur.has(node_at): heur[node_at] = _nodes[node_at].distance_to(to)
				var best_node: int = open[best]
				if not heur.has(best_node): heur[best_node] = _nodes[best_node].distance_to(to)
				if cost[node_at] + heur[node_at] < cost[best_node] + heur[best_node]: best = i
			var current: int = open.pop_at(best)
			in_open.erase(current)
			done[current] = true
			var rank: int = goal_rank.get(current, -1)
			if rank >= 0 and any_goal:
				if not goal_memo.has(current):
					goal_memo[current] = goal_ok.call(_nodes[current]) if goal_ok.is_valid() else true
				if goal_memo[current]: goal = current; break
			elif rank >= 0 and rank < best_rank:
				if not goal_memo.has(current):
					goal_memo[current] = goal_ok.call(_nodes[current]) if goal_ok.is_valid() else true
				if goal_memo[current]:
					best_goal = current
					best_rank = rank
					# Once every strictly nearer goal is either already done
					# (hence inadmissible) or known inadmissible, this reached
					# goal is guaranteed to be the nearest admissible pick.
					var closer_possible := false
					for k in best_rank:
						var lower_node: int = int(comp_goals[k].node)
						if done.has(lower_node): continue
						if not goal_memo.has(lower_node):
							goal_memo[lower_node] = goal_ok.call(_nodes[lower_node]) if goal_ok.is_valid() else true
						if goal_memo[lower_node]:
							closer_possible = true
							break
					if not closer_possible:
						goal = best_goal
						break
			for next in _links[current]:
				if done.has(next): continue
				if edge_ok.is_valid():
					var edge_key: int = (mini(current, next) << 20) | maxi(current, next)
					if not edge_memo.has(edge_key):
						edge_memo[edge_key] = edge_ok.call(_nodes[current], _nodes[next])
					if not edge_memo[edge_key]: continue
				var through: float = cost[current] + _nodes[current].distance_to(_nodes[next])
				if not cost.has(next) or through < cost[next]:
					cost[next] = through
					came[next] = current
					if not in_open.has(next):
						in_open[next] = true
						open.append(next)
		if goal < 0 and best_goal >= 0:
			goal = best_goal
		if goal < 0:
			for done_node in done: exhausted_set[done_node] = true
			continue
		var result := PackedVector2Array()
		var step := goal
		while true:
			result.append(_nodes[step])
			if step == start: break
			step = came[step]
		result.reverse()
		return result
	return PackedVector2Array()


## Whether there is a walkway point within `reach` of `point`.
func near(point: Vector2, reach: float) -> bool:
	return nearest_node(point, reach) >= 0


## Unique connected-component ids of walkway nodes within `reach` of `point`.
func components_near(point: Vector2, reach: float) -> Array[int]:
	var result: Array[int] = []
	var limit := reach * reach
	for i in _nodes_near_buckets(point, reach):
		if point.distance_squared_to(_nodes[i]) > limit: continue
		var component: int = _components[i]
		if component not in result: result.append(component)
	return result


func _draw() -> void:
	var winter: bool = world != null and world._season == "winter"
	var edge := Color("dfe6e0") if winter else Color("c7b48f")
	var body := Color("f3f6f1") if winter else Color("e2d4b3")
	var canvas := BatchCanvas.new(self)
	# Two passes: every outline first, then every body. A later stroke then joins
	# the earlier one without cutting it with its dark edge.
	for points in paths:
		if points.size() < 2: continue
		Stroke.ribbon(canvas, points, WIDTH + 4.0, edge)
	for points in paths:
		if points.size() < 2: continue
		Stroke.ribbon(canvas, points, WIDTH, body)
	var tint := Color(0.55, 0.45, 0.3, 0.45) if preview_valid else Color(0.85, 0.3, 0.25, 0.5)
	if preview.size() >= 2:
		Stroke.ribbon(canvas, preview, WIDTH + 4.0, Color(tint.r, tint.g, tint.b, tint.a * 0.55))
		Stroke.ribbon(canvas, preview, WIDTH, tint)
	for points in preview_paths:
		if points.size() >= 2: Stroke.ribbon(canvas, points, WIDTH + 4.0, Color(tint.r, tint.g, tint.b, tint.a * 0.55))
	for points in preview_paths:
		if points.size() >= 2: Stroke.ribbon(canvas, points, WIDTH, tint)
	canvas.finish()


func _draw_crossings() -> void:
	var winter: bool = world != null and world._season == "winter"
	var canvas := BatchCanvas.new(_crossing_overlay)
	# The footbridge first, then the board deck, then the zebra; they do not share
	# a place, but the water layer must stay under every deck.
	for bridge in pedestrian_crossings.bridges: _draw_footbridge(bridge, winter, canvas)
	for crossing in pedestrian_crossings.rails: _draw_rail_deck(crossing, winter, canvas)
	for crossing in pedestrian_crossings.roads: _draw_zebra(crossing, winter, false, canvas)
	if not preview_crossing.is_empty(): _draw_zebra(preview_crossing, winter, true, canvas)
	canvas.finish()


## White bars along the driving direction, repeated across the roadway within the
## footpath. A matching asphalt patch hides the centre line in the gaps.
func _draw_zebra(crossing: Dictionary, winter: bool, preview_only := false, canvas = null) -> void:
	var c = canvas if canvas != null else _crossing_overlay
	var axis: Vector2 = crossing.axis
	var normal := axis.orthogonal()
	var shift: float = crossing.get("shift", 0.0)
	var stripe := Crossings.ZEBRA_STRIPE
	var gap := Crossings.ZEBRA_GAP
	var count := Crossings.ZEBRA_COUNT
	var span := Crossings.ZEBRA_SPAN
	var half_along: float = crossing.half
	var half_across := Crossings.ZEBRA_HALF_ACROSS
	var asphalt := Color("aaaeb0") if winter else Color("a8a397")
	var ink := Color("e9eff0") if winter else Color("f7f4e7")
	var patch := PackedVector2Array([
		crossing.point + axis * (half_across * shift + half_along) + normal * half_across,
		crossing.point + axis * (half_across * shift - half_along) + normal * half_across,
		crossing.point + axis * (-half_across * shift - half_along) - normal * half_across,
		crossing.point + axis * (-half_across * shift + half_along) - normal * half_across])
	if preview_only:
		# A live preview: lighter bars with a warm outline, readable on any season.
		asphalt.a = 0.8
		ink = Color("fff3c9") if not winter else Color("fff7dc")
		ink.a = 0.9
	c.draw_colored_polygon(patch, asphalt)
	if preview_only:
		patch.append(patch[0])
		c.draw_polyline(patch, Color(0.78, 0.55, 0.22, 0.85), 2.0, true)
	for i in count:
		var across: float = i * (stripe + gap) - span * 0.5
		var center: Vector2 = crossing.point + normal * across + axis * (across * shift)
		var a: Vector2 = center - axis * half_along
		var b: Vector2 = center + axis * half_along
		c.draw_line(a, b, ink, stripe, true)


## Timber boards between the rails and just beside them, across the footpath.
func _draw_rail_deck(crossing: Dictionary, winter: bool, canvas = null) -> void:
	var c = canvas if canvas != null else _crossing_overlay
	var axis: Vector2 = crossing.axis
	var across := axis.orthogonal()
	var deck: float = crossing.deck_half
	var half: float = crossing.half
	var shift: float = crossing.shift
	var base := Color("dbe4e4") if winter else Color("b58a5d")
	var edge := Color("b3bfc0") if winter else Color("86613f")
	var seam := Color("a8b6b7") if winter else Color("8e6a46")
	var corners := PackedVector2Array([
		crossing.point + axis * (deck * shift + half) + across * deck,
		crossing.point + axis * (deck * shift - half) + across * deck,
		crossing.point + axis * (-deck * shift - half) - across * deck,
		crossing.point + axis * (-deck * shift + half) - across * deck])
	c.draw_colored_polygon(corners, base)
	corners.append(corners[0])
	c.draw_polyline(corners, edge, 2.4, true)
	var at := -deck + 4.0
	while at < deck - 1.0:
		var center: Vector2 = crossing.point + axis * (at * shift) + across * at
		c.draw_line(center - axis * half, center + axis * half, seam, 1.2, true)
		at += 4.6


## A low wooden walkway over a stream: planks, a slim rail and posts on both sides.
func _draw_footbridge(bridge: Dictionary, winter: bool, canvas = null) -> void:
	var c = canvas if canvas != null else _crossing_overlay
	var points: PackedVector2Array = bridge.points
	if points.size() < 2: return
	var half: float = bridge.width * 0.5
	var deck := Color("e7ece9") if winter else Color("c49a67")
	var edge := Color("b4c0bf") if winter else Color("8f6a44")
	var rail := Color("d8e2df") if winter else Color("a37b50")
	Stroke.ribbon(c, points, bridge.width + 5.0, Color(0.18, 0.16, 0.12, 0.16))
	Stroke.ribbon(c, points, bridge.width, edge)
	Stroke.ribbon(c, points, bridge.width - 3.0, deck)
	# Plank seams follow the width of the deck.
	var walked := 0.0
	var next := 4.0
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var span := a.distance_to(b)
		if span < 0.01: continue
		var direction := (b - a) / span
		var side := direction.orthogonal()
		while next <= walked + span:
			var center := a.lerp(b, (next - walked) / span)
			c.draw_line(center - side * (half - 2.0), center + side * (half - 2.0), edge, 1.4, true)
			next += 5.0
		walked += span
	# Side rails and posts, visibly above the planks.
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in points.size():
		var direction: Vector2 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := direction.orthogonal() * (half - 1.5)
		left.append(points[i] + side)
		right.append(points[i] - side)
	c.draw_polyline(left, rail, 2.2, true)
	c.draw_polyline(right, rail, 2.2, true)
	var at := 0.0
	var next_post := 8.0
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var span := a.distance_to(b)
		if span < 0.01: continue
		var direction := (b - a) / span
		var side := direction.orthogonal() * (half - 1.0)
		while next_post <= at + span:
			var center := a.lerp(b, (next_post - at) / span)
			for end in [center + side, center - side]:
				c.draw_circle(end, 3.4 if not winter else 3.8, edge)
				c.draw_circle(end, 2.3 if not winter else 2.7, rail if not winter else Color("eef4f2"))
			next_post += 22.0
		at += span


func _draw_anchors() -> void:
	for anchor in anchors:
		_draw_anchor(anchor, anchor == hover)
	# A T join has no fixed anchor: show the exact point under the finger too.
	if hover.is_finite() and not anchors.has(hover): _draw_anchor(hover, true)


func _draw_anchor(at: Vector2, chosen: bool) -> void:
	_overlay.draw_circle(at, 15.0 if chosen else 11.0, Color(1.0, 0.95, 0.75, 0.55 if chosen else 0.35))
	_overlay.draw_arc(at, 15.0 if chosen else 11.0, 0.0, TAU, 24, Color("e8b64a") if chosen else Color("b89a52"), 3.0, true)
	_overlay.draw_circle(at, 3.5, Color("e8b64a") if chosen else Color("b89a52"))
