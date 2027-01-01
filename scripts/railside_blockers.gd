extends RefCounted
## What railside decorations keep away from, read from the world geometry once: the beds of the
## tracks (their own bed is the edge they start from), roads, water, buildings and other
## structures, switches and level crossings; the forest and field cells (their tiles hide the
## verge); and, per track, the stretches of bridge, ramp, tunnel and crossing. Shared by the 2D
## map and the 3D scenery through RailsideBuilder.

const BUCKET := 48.0
const INDEX_MARGIN := 26.0
const MAX_INDEX_CELLS := 131072
const MAX_SEGMENT_CELLS := 8192
var _segments: Dictionary = {}
var _index_cells := 0
var _areas: Array = []
var _lakes: Array = []
var _points: Array = []
var _skips: Dictionary = {}
var _landscape: Dictionary = {}

func _init(geometry) -> void:
	var infrastructure := preload("res://scripts/view3d/infrastructure.gd")
	_index_cells = 0
	_landscape = geometry.landscape
	for track in geometry.tracks:
		var baked: PackedVector2Array = track.curve.get_baked_points()
		if baked.size() < 2: continue
		var previous: Vector2 = track.transform * baked[0]
		var i := 3
		while true:
			var last := i >= baked.size() - 1
			var p: Vector2 = track.transform * baked[mini(i, baked.size() - 1)]
			_index(previous, p, "rail")
			previous = p
			if last: break
			i += 3
	for path in geometry.roads: _index_path(path, "road")
	for path in geometry.streams: _index_path(path, "stream")
	for path in geometry.walkways: _index_path(path, "walkway")
	for lake in geometry.lakes:
		var polygon: PackedVector2Array = lake if lake is PackedVector2Array else PackedVector2Array(lake)
		if polygon.size() < 3: continue
		var bounds := Rect2(polygon[0], Vector2.ZERO)
		for point in polygon: bounds = bounds.expand(point)
		_lakes.append({"polygon": polygon, "bounds": bounds.grow(10.0)})
	for station in geometry.stations: _area(station.transform, Rect2(-145, -170, 290, 150))
	for feature in geometry.features:
		match feature.kind:
			"cottage", "townhouse", "farm": _area(feature.transform, Rect2(-55, -65, 110, 100))
			"depot": _area(feature.transform, Rect2(-136, -46, 186, 92))
			"parking": _area(feature.transform, Rect2(-86, -38, 172, 62))
			"fuel": _area(feature.transform, Rect2(-96, -24, 232, 78))
			"bus_terminal": _area(feature.transform, preload("res://scripts/bus_terminal_art.gd").BOUNDS)
			"playground": _area(feature.transform, preload("res://scripts/view3d/playground.gd").Art.FOOTPRINT)
			"lamp", "snowman": _area(feature.transform, Rect2(-12, -12, 24, 24))
			"garden": _area(feature.transform, preload("res://scripts/view3d/garden.gd").Art.FOOTPRINT)
			"observatory": _area(feature.transform, preload("res://scripts/observatory_art.gd").FOOTPRINT.grow(8.0))
			"rocks": _area(feature.transform, preload("res://scripts/rock_art.gd").FOOTPRINT)
			"crossing":
				_points.append([feature.transform.origin, 55.0])
				_skip(feature.track_id, feature.offset - 45.0, feature.offset + 45.0)
			"bridge":
				# The rail climbs a long ramp to the bridge: nothing along it stands on the ground.
				var reach: float = feature.half_length + infrastructure.RAIL_RAMP
				_skip(feature.track_id, feature.offset - reach, feature.offset + reach)
			"tunnel": _skip(feature.track_id, feature.offset - feature.half_length - 40.0, feature.offset + feature.half_length + 40.0)
	for switch in geometry.switches: _points.append([switch.position, 60.0])

func skips(track_id: int) -> Array:
	return _skips.get(track_id, [])

## Kind 0 is a pebble: it may start right at the edge of the bed.
func free_at(p: Vector2, kind: int) -> bool:
	if _landscape.has(Vector2i((p / 48.0).floor())): return false
	for segment in _segments.get(Vector2i((p / BUCKET).floor()), []):
		var reach: float
		match segment[2]:
			"rail": reach = 18.4 if kind == 0 else 21.0
			"road": reach = 17.0
			"walkway": reach = 17.0
			_: reach = 24.0
		if Geometry2D.get_closest_point_to_segment(p, segment[0], segment[1]).distance_squared_to(p) < reach * reach: return false
	for area in _areas:
		if area.rect.has_point(area.inverse * p): return false
	for lake in _lakes:
		if not lake.bounds.has_point(p): continue
		if Geometry2D.is_point_in_polygon(p, lake.polygon): return false
		var polygon: PackedVector2Array = lake.polygon
		for i in polygon.size():
			if Geometry2D.get_closest_point_to_segment(p, polygon[i], polygon[(i + 1) % polygon.size()]).distance_squared_to(p) < 64.0: return false
	for spot in _points:
		if spot[0].distance_squared_to(p) < spot[1] * spot[1]: return false
	return true

func _skip(track_id: int, from: float, to: float) -> void:
	if not _skips.has(track_id): _skips[track_id] = []
	_skips[track_id].append([from, to])

func _area(transform: Transform2D, rect: Rect2) -> void:
	_areas.append({"inverse": transform.affine_inverse(), "rect": rect})

func _index_path(path: PackedVector2Array, tag: String) -> void:
	for i in range(1, path.size()): _index(path[i - 1], path[i], tag)

func _index(a: Vector2, b: Vector2, tag: String) -> void:
	var cells := _segment_cells(a, b)
	var leeway := ceili(INDEX_MARGIN / BUCKET)
	# Most segments are shorter than a cell; one cell never meets the same neighbour twice.
	if cells.size() == 1:
		var only: Vector2i = cells[0]
		for y in range(only.y - leeway, only.y + leeway + 1):
			for x in range(only.x - leeway, only.x + leeway + 1):
				if _index_cells >= MAX_INDEX_CELLS: return
				var key := Vector2i(x, y)
				if not _segments.has(key): _segments[key] = []
				_segments[key].append([a, b, tag])
				_index_cells += 1
		return
	var seen: Dictionary = {}
	for cell in cells:
		for dy in range(-leeway, leeway + 1):
			for dx in range(-leeway, leeway + 1):
				var key := Vector2i(cell.x + dx, cell.y + dy)
				if seen.has(key): continue
				seen[key] = true
				if _index_cells >= MAX_INDEX_CELLS: return
				if not _segments.has(key): _segments[key] = []
				_segments[key].append([a, b, tag])
				_index_cells += 1


## DDA cells of one segment, with the end cell always included at a boundary.
func _segment_cells(a: Vector2, b: Vector2) -> Array:
	var cells: Array = []
	var delta := b - a
	var cell := Vector2i((a / BUCKET).floor())
	var end := Vector2i((b / BUCKET).floor())
	cells.append(cell)
	if delta.length_squared() <= 0.0000001:
		if end != cell: cells.append(end)
		return cells
	var step := Vector2i(1 if delta.x > 0.0 else -1, 1 if delta.y > 0.0 else -1)
	var t_delta_x := INF
	var t_delta_y := INF
	var t_max_x := INF
	var t_max_y := INF
	if absf(delta.x) > 0.0000001:
		t_delta_x = absf(BUCKET / delta.x)
		t_max_x = ((cell.x + (1 if step.x > 0 else 0)) * BUCKET - a.x) / delta.x
	if absf(delta.y) > 0.0000001:
		t_delta_y = absf(BUCKET / delta.y)
		t_max_y = ((cell.y + (1 if step.y > 0 else 0)) * BUCKET - a.y) / delta.y
	var guard := 0
	while guard < MAX_SEGMENT_CELLS:
		if cell == end: break
		var next_t := minf(t_max_x, t_max_y)
		if next_t >= 1.0 - 0.000001: break
		if t_max_x < t_max_y - 0.000001:
			cell.x += step.x
			t_max_x += t_delta_x
			cells.append(cell)
		elif t_max_y < t_max_x - 0.000001:
			cell.y += step.y
			t_max_y += t_delta_y
			cells.append(cell)
		else:
			cell.x += step.x
			cell.y += step.y
			t_max_x += t_delta_x
			t_max_y += t_delta_y
			cells.append(cell)
		guard += 1
	if cells.is_empty() or cells[-1] != end: cells.append(end)
	return cells
