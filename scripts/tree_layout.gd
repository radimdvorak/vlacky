extends RefCounted
## Deterministic forest layout and decoration clearance over detached value data.
const WorldScale := preload("res://scripts/world_scale.gd")
const TerminalArt := preload("res://scripts/bus_terminal_art.gd")
const PlaygroundArt := preload("res://scripts/playground_art.gd")
const GardenArt := preload("res://scripts/garden_art.gd")
const ObservatoryArt := preload("res://scripts/observatory_art.gd")
const RockArt := preload("res://scripts/rock_art.gd")
const CELL := 48.0
const BUCKET := 128.0
const WALKWAY_CLEARANCE := 26.0
const MAX_INDEX_CELLS := 131072
const MAX_SEGMENT_CELLS := 8192
const DEFAULT_LAKE_STYLE := 1
const BROADLEAF_TRUNK := 0.08
const CONIFER_TRUNK := 0.07

enum { CONIFER, BROADLEAF, BUSH }

var geometry
var lake_profiles: Array[Dictionary] = []
var bridge_streams: Array[PackedVector2Array] = []
var _lake_bounds: Array[Rect2] = []
var _segments: Dictionary = {}
var _index_cells := 0
var _areas: Array = []
var _area_bounds: Array[Rect2] = []
## BUCKET cell -> the areas whose box, grown by one unit, touches it. Valid only while
## `_areas` holds exactly the `_indexed_areas` records it was built from.
var _area_buckets: Dictionary = {}
var _indexed_areas := 0
var _grove_anchors: Dictionary = {}
## Grove block -> the forest anchors of its nine neighbours, in the lookup order.
var _block_anchors: Dictionary = {}
const NOTHING := []

func begin(data) -> void:
	geometry = data
	lake_profiles.clear()
	bridge_streams.clear()
	_lake_bounds.clear()
	_segments.clear()
	_index_cells = 0
	_areas.clear()
	_area_bounds.clear()
	_area_buckets.clear()
	_indexed_areas = 0
	_grove_anchors.clear()
	_block_anchors.clear()


func prepare(data, lake_style := DEFAULT_LAKE_STYLE) -> void:
	begin(data)
	for lake in data.lakes: add_lake(lake, lake_style)
	index_geometry()


func add_lake(lake: PackedVector2Array, style: int) -> void:
	var profile := lake_profile(lake, style)
	lake_profiles.append(profile)
	var box := Rect2(lake[0], Vector2.ZERO) if not lake.is_empty() else Rect2()
	for p in lake: box = box.expand(p)
	for p in profile.water: box = box.expand(p)
	profile["rounded"] = profile.water != lake
	_lake_bounds.append(box)


func index_geometry() -> void:
	var data = geometry
	for track in data.tracks:
		var previous: Vector2 = track.sample(0).origin
		for i in range(1, ceili(track.length() / 16.0) + 1):
			var p: Vector2 = track.sample(minf(track.length(), i * 16.0)).origin
			_index(previous, p, 33)
			previous = p
	for path in data.roads: _index_path(path, 42)
	for path in data.streams: _index_path(path, 36)
	for path in data.walkways: _index_path(path, WALKWAY_CLEARANCE)
	for station in data.stations:
		_areas.append({"transform": station.transform.affine_inverse(), "rect": Rect2(-145, -170, 290, 150)})
	for feature in data.features:
		if feature.kind in ["cottage", "townhouse", "farm"]:
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": Rect2(-55, -65, 110, 100)})
		elif feature.kind == "depot":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": Rect2(-136, -46, 186, 92)})
		elif feature.kind == "parking":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": Rect2(-86, -38, 172, 62)})
		elif feature.kind == "fuel":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": Rect2(-96, -24, 232, 78)})
		elif feature.kind == "bus_terminal":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": TerminalArt.BOUNDS})
		elif feature.kind == "playground":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": PlaygroundArt.FOOTPRINT})
		elif feature.kind == "lamp" or feature.kind == "snowman":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": Rect2(-12, -12, 24, 24)})
		elif feature.kind == "garden":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": GardenArt.FOOTPRINT})
		elif feature.kind == "observatory":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": ObservatoryArt.FOOTPRINT.grow(8.0)})
		elif feature.kind == "rocks":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": RockArt.FOOTPRINT})
		elif feature.kind == "tunnel":
			for track in data.tracks:
				if track.id != feature.track_id: continue
				var previous: Vector2 = track.sample(feature.offset - feature.half_length).origin
				for i in range(1, ceili(feature.half_length * 2 / 12) + 1):
					var p: Vector2 = track.sample(minf(track.length(), feature.offset - feature.half_length + i * 12)).origin
					_index(previous, p, 90)
					previous = p

	for area in _areas: _area_bounds.append(area.transform.affine_inverse() * area.rect)
	_index_areas()
	for feature in data.features:
		if feature.kind != "bridge" or not feature.creates_water or feature.automatic: continue
		var path := PackedVector2Array()
		for y in range(-155, 156, 10): path.append(feature.transform * Vector2(sin(y * 0.018) * 8, y))
		bridge_streams.append(path)
		_index_path(path, 36)


## Points and cells far from every building look at no area at all. The margin of one unit
## covers the rounding of the boxes; the exact tests below still decide.
func _index_areas() -> void:
	_area_buckets.clear()
	for i in _areas.size():
		var box := _area_bounds[i].grow(1.0)
		var low := Vector2i((box.position / BUCKET).floor())
		var high := Vector2i((box.end / BUCKET).floor())
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var key := Vector2i(x, y)
				if not _area_buckets.has(key): _area_buckets[key] = []
				_area_buckets[key].append(i)
	_indexed_areas = _areas.size()


func append_clearance_signature(parts: Array, reach: Rect2) -> void:
	var low := Vector2i((reach.position / BUCKET).floor())
	var high := Vector2i((reach.end / BUCKET).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1): parts.append(_segments.get(Vector2i(x, y), []))
	for i in _area_bounds.size():
		if _area_bounds[i].intersects(reach, true): parts.append([_areas[i].transform, _areas[i].rect])
	for i in _lake_bounds.size():
		if _lake_bounds[i].intersects(reach, true): parts.append([geometry.lakes[i], lake_profiles[i].water])


func _index_path(path: PackedVector2Array, radius: float) -> void:
	for i in range(1, path.size()): _index(path[i - 1], path[i], radius)

func _index(a: Vector2, b: Vector2, radius: float) -> void:
	var cells := _segment_cells(a, b)
	var leeway := ceili(radius / BUCKET)
	# Most segments are shorter than a cell; one cell never meets the same neighbour twice.
	if cells.size() == 1:
		var only: Vector2i = cells[0]
		for y in range(only.y - leeway, only.y + leeway + 1):
			for x in range(only.x - leeway, only.x + leeway + 1):
				if _index_cells >= MAX_INDEX_CELLS: return
				var key := Vector2i(x, y)
				if not _segments.has(key): _segments[key] = []
				_segments[key].append([a, b, radius])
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
				_segments[key].append([a, b, radius])
				_index_cells += 1


## The cells a segment really crosses (DDA), including the end cell on a boundary.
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

func clear_at(p: Vector2) -> bool:
	var bucket := Vector2i((p / BUCKET).floor())
	for segment in _segments.get(bucket, NOTHING):
		if Geometry2D.get_closest_point_to_segment(p, segment[0], segment[1]).distance_squared_to(p) < segment[2] * segment[2]: return false
	if _indexed_areas == _areas.size():
		for i in _area_buckets.get(bucket, NOTHING):
			var area: Dictionary = _areas[i]
			if area.rect.has_point(area.transform * p): return false
	else:
		for area in _areas:
			if area.rect.has_point(area.transform * p): return false
	for i in geometry.lakes.size():
		if not _lake_bounds[i].has_point(p): continue
		if Geometry2D.is_point_in_polygon(p, geometry.lakes[i]): return false
		if lake_profiles[i].rounded and Geometry2D.is_point_in_polygon(p, lake_profiles[i].water): return false
	return true

## Whether nothing indexed, no building area and no lake can touch this
## world rectangle, so clear_at() would accept every point inside it.
func is_open(area: Rect2) -> bool:
	var low := Vector2i((area.position / BUCKET).floor())
	var high := Vector2i((area.end / BUCKET).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var key := Vector2i(x, y)
			if _segments.has(key): return false
			for i in _area_buckets.get(key, NOTHING):
				if _area_bounds[i].intersects(area, true): return false
	for bounds in _lake_bounds:
		if bounds.intersects(area, true): return false
	return true

## A nearby forest anchor gathers trees loosely without changing their count.
func grove_position(at: Vector2) -> Vector2:
	# Independent jittered anchors preserve the simulation's random sequence.
	var span := CELL * 4.0
	var block := Vector2i((at / span).floor())
	var closest := at
	var best := INF
	if not _block_anchors.has(block): _block_anchors[block] = _forest_anchors(block, span)
	for anchor: Vector2 in _block_anchors[block]:
		var distance := at.distance_squared_to(anchor)
		if distance < best:
			best = distance
			closest = anchor
	var strength := 0.15 + 0.17 * (0.5 + 0.5 * sin(at.x * 0.017 + cos(at.y * 0.013)))
	var candidate := at + (closest - at).limit_length(CELL * 2.0) * strength
	if candidate.distance_squared_to(at) < 0.01: return at
	if geometry.landscape.get(Vector2i((candidate / CELL).floor()), "") != "forest" or not clear_at(candidate): return at
	return candidate

## The landscape of a layout is detached data that does not change until begin().
func _forest_anchors(block: Vector2i, span: float) -> PackedVector2Array:
	var found := PackedVector2Array()
	for y in range(block.y - 1, block.y + 2):
		for x in range(block.x - 1, block.x + 2):
			var key := Vector2i(x, y)
			if not _grove_anchors.has(key):
				var rng := RandomNumberGenerator.new()
				rng.seed = absi(x * 73856093 ^ y * 19349663) + 104729
				_grove_anchors[key] = (Vector2(key) + Vector2(rng.randf_range(0.12, 0.88), rng.randf_range(0.12, 0.88))) * span
			var anchor: Vector2 = _grove_anchors[key]
			if geometry.landscape.get(Vector2i((anchor / CELL).floor()), "") == "forest": found.append(anchor)
	return found


## Cut corners by the same distance on both sides, bounded by the shorter edge.
static func lake_profile(lake: PackedVector2Array, passes: int = DEFAULT_LAKE_STYLE) -> Dictionary:
	var profile := _lake_layers(lake)
	if passes <= 0 or lake.size() < 3: return profile
	var original_area := lake_area(lake)
	if original_area <= 0.01: return profile
	for pass_index in mini(passes, 2):
		var source: PackedVector2Array = profile.water
		var candidate := PackedVector2Array()
		for i in source.size():
			var corner := source[i]
			var before := source[posmod(i - 1, source.size())] - corner
			var after := source[(i + 1) % source.size()] - corner
			var reach := minf(48.0, 0.19 * minf(before.length(), after.length()))
			if reach < 1.0 or absf(before.normalized().cross(after.normalized())) < 0.025:
				candidate.append(corner)
				continue
			candidate.append(corner + before.normalized() * reach)
			candidate.append(corner + after.normalized() * reach)
		if absf(lake_area(candidate) - original_area) > original_area * 0.06: break
		if not _simple_lake(candidate): break
		var next := _lake_layers(candidate)
		# Keep narrow inlets and the same number of deep pools. All layers
		# use this outline and retain their distinct original heights.
		if next.bank.size() != 1 or next.deep.size() != profile.deep.size(): break
		var valid := not Geometry2D.triangulate_polygon(next.bank[0]).is_empty()
		for middle in next.deep:
			valid = valid and not Geometry2D.triangulate_polygon(middle).is_empty()
		if not valid: break
		profile = next
	return profile


static func _lake_layers(outline: PackedVector2Array) -> Dictionary:
	return {"water": outline, "bank": Geometry2D.offset_polygon(outline, 9), "deep": Geometry2D.offset_polygon(outline, -7)}


static func lake_area(outline: PackedVector2Array) -> float:
	var twice_area := 0.0
	for i in range(1, outline.size() - 1):
		twice_area += (outline[i] - outline[0]).cross(outline[i + 1] - outline[0])
	return absf(twice_area) * 0.5


static func _simple_lake(outline: PackedVector2Array) -> bool:
	if Geometry2D.triangulate_polygon(outline).is_empty(): return false
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		if a.is_equal_approx(b): return false
		var bounds := Rect2(a, b - a).abs()
		for j in range(i + 2, outline.size() - (1 if i == 0 else 0)):
			var c := outline[j]
			var d := outline[(j + 1) % outline.size()]
			if not bounds.intersects(Rect2(c, d - c).abs(), true): continue
			if Geometry2D.segment_intersects_segment(a, b, c, d) != null: return false
			# Collinear overlaps and non-adjacent endpoint touches.
			for p in [a, b]:
				if Geometry2D.get_closest_point_to_segment(p, c, d).distance_squared_to(p) < 0.000001: return false
			for p in [c, d]:
				if Geometry2D.get_closest_point_to_segment(p, a, b).distance_squared_to(p) < 0.000001: return false
	return true


## Colour with a small random shift of hue, saturation and value (all relative).
static func vary(color: Color, rng: RandomNumberGenerator, hue := 0.02, saturation := 0.06, value := 0.08) -> Color:
	return Color.from_hsv(wrapf(color.h + rng.randf_range(-hue, hue), 0.0, 1.0), clampf(color.s * (1.0 + rng.randf_range(-saturation, saturation)), 0.0, 1.0), clampf(color.v * (1.0 + rng.randf_range(-value, value)), 0.0, 1.0))

## Foliage colour of a broadleaf tree or bush for the season.
static func foliage(season: String, rng: RandomNumberGenerator, bush := false, palette := Color.TRANSPARENT) -> Color:
	if palette.a > 0: return palette  # A planted landmark matches its fixed 2D palette.
	var roll := rng.randf()
	var base: Color
	if season == "spring":
		if roll < 0.14: base = Color("e8b4c8")
		elif roll < 0.2: base = Color("f1dde5")
		else: base = Color("80ae65") if roll < 0.6 else Color("93bc6c")
	elif season == "autumn":
		if roll < 0.35: base = Color("c58d4d")
		elif roll < 0.6: base = Color("b8563b")
		elif roll < 0.85: base = Color("d4a843")
		else: base = Color("8c8b45")
	elif season == "winter": base = Color("aabcb0")
	else:
		if roll < 0.45: base = Color("57835c")
		elif roll < 0.75: base = Color("6a9560")
		else: base = Color("466f4f")
	if bush and season == "summer": base = base.lightened(0.08)
	return vary(base, rng, 0.015, 0.06, 0.07)

static func cell_look(cell: Vector2i) -> RandomNumberGenerator:
	var look := RandomNumberGenerator.new()
	look.seed = absi(cell.x * 19349663 ^ cell.y * 83492791) + 9001
	return look


## The tile always draws the first three appearance values, even when hidden.
## Each accepted plant consumes its complete appearance sequence before the
## next type roll. The independent position stream skips the height draw when
## clearance rejects a candidate.
func forest_cell(cell: Vector2i, center: Vector2, open: bool, look: RandomNumberGenerator) -> Array[Dictionary]:
	var plants: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(cell.x * 73856093 ^ cell.y * 19349663) + 731
	var chance := clampf(0.3 + sin(cell.x * 0.31) * cos(cell.y * 0.27) * 0.55, 0.05, 0.85)
	var season: String = geometry.season
	for i in 2:
		var candidate := center + Vector2(rng.randf_range(-17, 17), rng.randf_range(-17, 17))
		if not open and not clear_at(candidate): continue
		var height := rng.randf_range(0.9, 1.5)
		var roll := look.randf()
		var kind := CONIFER if roll < chance else (BUSH if roll > 0.9 else BROADLEAF)
		var plant: Dictionary
		match kind:
			CONIFER: plant = conifer_look(season, height, look)
			BUSH: plant = bush_look(season, height, look)
			_: plant = broadleaf_look(season, height, look)
		plant.at = grove_position(candidate)
		plant.kind = kind
		plant.index = i
		plants.append(plant)
	return plants


static func broadleaf_look(season: String, height: float, rng: RandomNumberGenerator, palette := Color.TRANSPARENT, crown_width := 0.0) -> Dictionary:
	var width := crown_width if crown_width > 0 else (1.12 if palette.a > 0 else rng.randf_range(0.55, 0.78))
	var crown := height * rng.randf_range(0.72, 0.9)
	var bark := vary(Color("85694e"), rng, 0.01, 0.05, 0.1)
	return {"height": height, "width": width, "crown": crown, "trunk": height * 0.6,
		"bark": bark, "color": foliage(season, rng, false, palette)}


static func conifer_look(season: String, height: float, rng: RandomNumberGenerator) -> Dictionary:
	var tall := height * rng.randf_range(1.15, 1.4)
	var width := rng.randf_range(0.55, 0.72)
	var color := vary(Color("9fb8ab") if season == "winter" else Color("3f6d5a"), rng, 0.015, 0.06, 0.08)
	return {"height": tall, "width": width, "trunk": tall * 0.3, "color": color,
		"bark": vary(Color("85694e"), rng, 0.01, 0.05, 0.1)}


static func bush_look(season: String, height: float, rng: RandomNumberGenerator) -> Dictionary:
	var size := height * rng.randf_range(0.3, 0.45)
	var width := size * rng.randf_range(1.5, 1.9)
	return {"height": size, "width": width, "color": foliage(season, rng, true)}


## Radius includes the farthest corner of the original square trunk or the
## foot of the painted trunk, whichever is wider. The car supplies its own clearance.
static func trunk_radius(at: Vector2, width: float, style: int) -> float:
	if style == 0: return width * sqrt(0.5) / WorldScale.SCALE
	return trunk_girth(at, width) * (0.64 * 1.06) / WorldScale.SCALE


static func trunk_girth(at: Vector2, width: float) -> float:
	var key := hash(Vector2i(roundi(at.x), roundi(at.y)))
	var b := float(posmod(key / 1009, 1013)) / 1013.0
	return width * (1.0 + (b - 0.5) * 0.24)
