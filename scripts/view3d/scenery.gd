extends RefCounted
const FuelStation := preload("res://scripts/fuel_station.gd")
const PondArt := preload("res://scripts/pond_art.gd")
const StreamNetwork := preload("res://scripts/stream_network.gd")
const StationFlags := preload("res://scripts/station_flags.gd")
const RockArt := preload("res://scripts/rock_art.gd")
const TerminalArt := preload("res://scripts/bus_terminal_art.gd")
const PlaygroundModel := preload("res://scripts/view3d/playground.gd")
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const Christmas := preload("res://scripts/christmas.gd")
const GardenModel := preload("res://scripts/view3d/garden.gd")
const SnowmanModels := preload("res://scripts/view3d/snowman_models.gd")
const Railside := preload("res://scripts/railside.gd")
const RailsideBuilder := preload("res://scripts/railside_builder.gd")
## Procedural scenery from detached WorldState data; no simulation access.
const CELL := 48.0
const BUCKET := 128.0
## Footpaths keep grass, trees and flowers at least this far from their centre in 3D.
const WALKWAY_CLEARANCE := 26.0
const MAX_INDEX_CELLS := 131072
const MAX_SEGMENT_CELLS := 8192
## Meadow decoration cell of the 2D map, in world units.
const MEADOW_CELL := 256.0
## Share of meadow cells that carry a large painted wash of colour.
const WASH_CHANCE := 0.45
## Trunk look: 0 = the plain box, 1 = a low-poly trunk with a wider foot and a slight
## taper (28 triangles), 2 = the same with soft vertex-colour bark. See work/tree-trunk-study.md.
static var trunk_style := 2
## Width of one grove batch (crowns, cones, trunks, bushes) in map cells; a measurement knob.
static var grove_chunk_cells := 16
## Share of the trees inside a dense forest (all eight neighbouring cells forest too) that are
## left out while the forest is far from the camera (ModelLOD.far_thin_distance). The trees
## at the edge of a forest stay, every tree is back when the camera comes near, and which trees
## go is fixed by their cell. 0 = all trees always.
static var far_thin := 0.7
static var inner_neighbors := 6
## Share of the inner trees the far canopy leaves out (it keeps the rest as small low-poly
## trees). The same per-tree roll as far_thin, so with the default both give the same trees.
static var hlod_drop := 0.7
## A tree counts as inner for the far canopy when this many of the eight cells around its
## cell are forest; the rest, the outline of the grove, keep their own trees.
static var hlod_neighbors := 4
## Heights of the sandy bank, the shallows and the deep water, in world units above the
## ground plate. They only order the layers (nothing is stored in the world); the gaps must
## stay larger than what the depth buffer can tell apart at the far end of the 3D overview,
## or the lake flickers while zooming. With the landscape near plane (ViewMode) the 24-bit
## buffer resolves 2.7 mm at 150 units, so 10 mm gaps keep a safe margin.
static var water_layer_heights: Array = [-0.001, 0.009, 0.019]
var _thin_now := false
var _inner_now := false
var _rep_now := false
## Meadow patches and washes: 0 = the regular twelve-sided discs, 1 = one irregular
## outline (A), 2 = a lobed, asymmetric outline (B), 3 = B with calmer colour and fewer
## washes (C). Only the meadow uses the new outline; the contact discs under trees and the
## shadow blobs keep the old disc. See work/painted-meadow-organic.md.
static var meadow_style := 2
## Fields: 0 = a plain tile with ruler-straight rows, 1 = a tile painted with soil furrows
## and rows that differ in shade, 2 = the same with slightly uneven rows (shifted plants, rows
## that stop short, a few taller or shorter). See work/painted-fields-roadsides.md.
static var field_style := 2
var probe_crop_batches := false
## 0 original, 1 one corner-cutting pass, 2 two passes.
static var lake_style := 1
var view
var geometry
var tree_count := 0
var conifer_count := 0
var bush_count := 0
## Stretched ground patches that stand in for the sun shadow.
var shadow_blob_count := 0
## Field edges with a fence or hedge.
var border_count := 0
## Tufts and flowers on the open meadow.
var meadow_count := 0
var railside_count := 0
var house_count := 0
var house_shadows: Array[PackedVector3Array] = []
var water_count := 0
var chunk_count := 0
## Results of the terrain chunks and meadow blocks by a key of everything their
## output depends on (their landscape cells, the obstacles around them, season and
## the view flags). A rebuild after an edit regenerates only the regions whose key
## changed; the rest is taken from here.
var _chunk_cache: Dictionary = {}
var _used_keys: Dictionary = {}
## The generated railside batches and the exact inputs they came from. A rebuild after
## an edit reuses them while the tracks, obstacles, season and switches stay the same.
var _railside_cache: Dictionary = {}
var railside_cache_hits := 0
var railside_cache_misses := 0
var railside_cache_clears := 0
var _sink: Dictionary = {}
var _capturing := false
var _capture_counts: Array = []
## Regions of the last build that were taken from / had to be built for the cache.
var cache_hits := 0
var cache_misses := 0
## CPU of the far-canopy tree lists built next to the tree batches (only with HLOD).
var hlod_far_parts_ms := 0.0
const COUNTERS := ["tree_count", "conifer_count", "bush_count", "border_count", "shadow_blob_count", "meadow_count"]
var _segments: Dictionary = {}
var _index_cells := 0
var _areas: Array = []
var _batches: Dictionary = {}
var _meshes: Dictionary = {}
var _lake_bounds: Array[Rect2] = []
var _lake_profiles: Array[Dictionary] = []
var _depot_doors: Dictionary = {}  # feature id -> [left leaf, right leaf]
var _playground_swings: Dictionary = {}
var _playground_carousels: Dictionary = {}
var _area_bounds: Array[Rect2] = []
var _grove_anchors := {}
## Gardens: the grove of their bed plants, the mesh of the ripe carrots and
## the root of the plot, which never hides its own carrots.
var _garden_groves: Dictionary = {}
var _garden_carrots: Dictionary = {}
var _garden_roots: Dictionary = {}

func extend_bounds(area: Rect2, data) -> Rect2:
	for cell in data.landscape:
		area = area.expand(Vector2(cell) * CELL)
		area = area.expand((Vector2(cell) + Vector2.ONE) * CELL)
	for path in data.streams + data.lakes + data.walkways:
		for p in path: area = area.expand(p)
	for feature in data.features:
		area = area.expand(feature.transform.origin)
		if feature.kind == "bus_terminal":
			for corner in [TerminalArt.BOUNDS.position, TerminalArt.BOUNDS.end, Vector2(TerminalArt.BOUNDS.end.x, TerminalArt.BOUNDS.position.y), Vector2(TerminalArt.BOUNDS.position.x, TerminalArt.BOUNDS.end.y)]: area = area.expand(feature.transform * corner)
		if feature.kind == "playground": area = area.merge(feature.transform * PlaygroundModel.Art.FOOTPRINT)
		if feature.kind == "garden": area = area.merge(feature.transform * GardenModel.Art.FOOTPRINT)
	return area

func build(renderer, data) -> void:
	view = renderer
	geometry = data
	tree_count = 0
	cache_hits = 0
	cache_misses = 0
	railside_cache_hits = 0
	railside_cache_misses = 0
	# A cleared region cache means a genuinely cold build: the derived caches must not
	# carry meshes or batches from the previous warm one.
	if _chunk_cache.is_empty():
		_railside_cache.clear()
		railside_cache_clears += 1
		if view.model_lod != null: view.model_lod.clear_hlod_cache()
	if view.model_lod != null: view.model_lod.reset_hlod_metrics()
	_used_keys.clear()
	_capturing = false
	conifer_count = 0
	bush_count = 0
	shadow_blob_count = 0
	border_count = 0
	meadow_count = 0
	house_count = 0
	house_shadows.clear()
	water_count = 0
	hlod_far_parts_ms = 0.0
	_segments.clear()
	_index_cells = 0
	_areas.clear()
	_batches.clear()
	_meshes.clear()
	_lake_bounds.clear()
	_lake_profiles.clear()
	_depot_doors.clear()
	_grove_anchors.clear()
	_playground_swings.clear()
	_playground_carousels.clear()
	_garden_groves.clear()
	_garden_carrots.clear()
	_garden_roots.clear()
	for lake in data.lakes:
		var profile := lake_profile(lake, lake_style)
		_lake_profiles.append(profile)
		var box := Rect2(lake[0], Vector2.ZERO) if not lake.is_empty() else Rect2()
		for p in lake: box = box.expand(p)
		for p in profile.water: box = box.expand(p)
		profile["rounded"] = profile.water != lake
		_lake_bounds.append(box)
		await view.yield_if_due()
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
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": PlaygroundModel.Art.FOOTPRINT})
		elif feature.kind == "lamp" or feature.kind == "snowman":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": Rect2(-12, -12, 24, 24)})
		elif feature.kind == "garden":
			_areas.append({"transform": feature.transform.affine_inverse(), "rect": GardenModel.Art.FOOTPRINT})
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
	await view._phase("scenery_index")
	_water()
	await view._phase("scenery_water")
	await _terrain()
	await view._phase("scenery_terrain")
	await _meadow()
	await view._phase("scenery_meadow")
	await _railside(data)
	for feature in data.features:
		if feature.kind in ["cottage", "townhouse", "farm"]: _house(feature)
		elif feature.kind == "bus_stop": _bus_stop(feature)
		elif feature.kind == "pier": view.add_pier(feature, data.season == "winter")
		elif feature.kind == "bus_terminal": _bus_terminal(feature)
		elif feature.kind == "playground": _playground(feature)
		elif feature.kind == "garden": _garden(feature)
		elif feature.kind == "snowman": _snowman(feature)
		elif feature.kind == "depot": _depot(feature)
		elif feature.kind == "parking": _parking(feature)
		elif feature.kind == "fuel": _fuel(feature)
		elif feature.kind == "rocks": _rocks(feature)
		await view.yield_if_due()
	await view._phase("scenery_houses")
	if view.model_lod_enabled:
		for lod in 3:
			view.model_lod.mesh("tree", Color.WHITE, lod)
			await view.yield_if_due()
	await _flush()
	if view.painted_shadows or view.hybrid_shadows:
		# Under the "preparing" notice the masks follow once the 3D picture is shown.
		if view.incremental_build: view.ground_shadows_deferred = true
		else:
			await view.ground_shadows.build(view)
			await view._phase("ground_shadows")
	_prune_cache()

func _index_path(path: PackedVector2Array, radius: float) -> void:
	for i in range(1, path.size()): _index(path[i - 1], path[i], radius)

func _index(a: Vector2, b: Vector2, radius: float) -> void:
	var cells := _segment_cells(a, b)
	var leeway := ceili(radius / BUCKET)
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
	for segment in _segments.get(Vector2i((p / BUCKET).floor()), []):
		if Geometry2D.get_closest_point_to_segment(p, segment[0], segment[1]).distance_squared_to(p) < segment[2] * segment[2]: return false
	for area in _areas:
		if area.rect.has_point(area.transform * p): return false
	for i in geometry.lakes.size():
		if not _lake_bounds[i].has_point(p): continue
		if Geometry2D.is_point_in_polygon(p, geometry.lakes[i]): return false
		if _lake_profiles[i].rounded and Geometry2D.is_point_in_polygon(p, _lake_profiles[i].water): return false
	return true

## Whether nothing indexed, no building area and no lake can touch this
## world rectangle, so clear_at() would accept every point inside it.
func _open(area: Rect2) -> bool:
	var low := Vector2i((area.position / BUCKET).floor())
	var high := Vector2i((area.end / BUCKET).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			if _segments.has(Vector2i(x, y)): return false
	for bounds in _area_bounds:
		if bounds.intersects(area, true): return false
	for bounds in _lake_bounds:
		if bounds.intersects(area, true): return false
	return true

func _terrain() -> void:
	_area_bounds.clear()
	for area in _areas: _area_bounds.append(area.transform.affine_inverse() * area.rect)
	var winter: bool = geometry.season == "winter"
	var forest: Color = view.Palette.forest(geometry.season)
	var field: Color = view.Palette.field(geometry.season)
	var shade := forest.darkened(0.2)
	var crop_color := Color("f0f2e8") if winter else Color("e0ca82")
	# Every tree, crop and tile is one append to its chunk's pose list; colour
	# is per instance, so each kind of mesh is one draw call per chunk.
	var tile := Basis.IDENTITY.scaled(Vector3(CELL * view.SCALE, 0.008, CELL * view.SCALE))
	var crop := Basis.IDENTITY.scaled(Vector3(0.026, 0.02 if winter else 0.08, 0.21))
	# Cells grouped by their 16-cell chunk (few draw calls, still culled outside the
	# cab view); each chunk is generated once and then reused while its key holds.
	var groups: Dictionary = {}
	for cell in geometry.landscape:
		var cell_chunk := Vector2i(floori(cell.x / 16.0), floori(cell.y / 16.0))
		if not groups.has(cell_chunk): groups[cell_chunk] = []
		groups[cell_chunk].append(cell)
	for chunk in groups:
		var key := _region_key("terrain", Rect2(Vector2(chunk) * CELL * 16.0, Vector2.ONE * CELL * 16.0), _cell_signature(chunk))
		if _use_cached(key):
			await view.yield_if_due()
			continue
		_begin_capture()
		var visited := 0
		for cell in groups[chunk]:
			visited += 1
			if visited % 12 == 0: await view.yield_if_due()
			var kind: String = geometry.landscape[cell]
			if kind != "forest" and kind != "field": continue
			var center := (Vector2(cell) + Vector2.ONE * 0.5) * CELL
			# A separate stream keeps tree positions and heights as they were.
			var look := RandomNumberGenerator.new()
			look.seed = absi(cell.x * 19349663 ^ cell.y * 83492791) + 9001
			var tile_color := _vary(forest if kind == "forest" else field, look, 0.012, 0.04, 0.05)
			if kind == "field" and field_style > 0:
				# The furrow shades only darken the tile; this brings the average back.
				_add("fieldtile", chunk, Transform3D(tile, view.point(center, -0.014)), Color(minf(tile_color.r * 1.05, 1.0), minf(tile_color.g * 1.05, 1.0), minf(tile_color.b * 1.05, 1.0)))
			else:
				var at: Vector3 = view.point(center, -0.014)
				_add("groundtile", chunk, Transform3D(tile, at), tile_color)
				_ground_skirt(chunk, cell, tile, at, tile_color)
			var open := _open(Rect2(center - Vector2.ONE * CELL * 0.5, Vector2.ONE * CELL))
			if kind == "forest":
				var rng := RandomNumberGenerator.new()
				rng.seed = absi(cell.x * 73856093 ^ cell.y * 19349663) + 731
				# Slow waves across the map make groves of conifers among broadleaves.
				var conifer_chance := clampf(0.3 + sin(cell.x * 0.31) * cos(cell.y * 0.27) * 0.55, 0.05, 0.85)
				var trees_far := _hlod_trees()
				var inner := far_thin > 0.0 and _forest_inside(cell)
				var inside_far := trees_far and (inner or _forest_inside(cell, hlod_neighbors))
				for i in 2:
					var at := center + Vector2(rng.randf_range(-17, 17), rng.randf_range(-17, 17))
					if not open and not clear_at(at): continue
					var height := rng.randf_range(0.9, 1.5)
					var roll := look.randf()
					# Only the instance flags change: which trees go is fixed by the cell and the tree.
					var tree_roll := float(posmod(hash(Vector3i(cell.x, cell.y, i + 4099)), 1000)) / 1000.0
					_thin_now = inner and tree_roll < far_thin
					_inner_now = inside_far
					_rep_now = _inner_now and tree_roll >= hlod_drop
					if roll < conifer_chance: _conifer(chunk, at, height, look, shade)
					elif roll > 0.9: _bush(chunk, at, height, look, shade)
					else: _broadleaf(chunk, at, height, look, shade)
					_thin_now = false
					_inner_now = false
					_rep_now = false
					tree_count += 1
			else:
				_field_border(chunk, cell, look)
				for row in 6:
					var row_color := _vary(crop_color, look, 0.01, 0.05, 0.06)
					for part in 3:
						var at := center + Vector2(-18 + row * 7, -16 + part * 16)
						if not (open or clear_at(at)): continue
						if field_style == 0:
							_add("slab", chunk, Transform3D(crop, view.point(at, 0.025)), row_color)
						else:
							_crop_part(chunk, cell, row, part, at, row_color, crop, winter)
		_store_capture(key)
	chunk_count = groups.size()

## Skirts only the open outer sides of a ground tile. A neighbouring forest or field
## cell already has a top face at the same height, so only meadow, water and the map
## edge see the 8 mm side the box used to draw on all four sides.
func _ground_skirt(chunk: Vector2i, cell: Vector2i, tile: Basis, at: Vector3, color: Color) -> void:
	var sides := [
		[Vector2i(0, 1), 0.0],
		[Vector2i(1, 0), PI * 0.5],
		[Vector2i(0, -1), PI],
		[Vector2i(-1, 0), -PI * 0.5]]
	for side in sides:
		var neighbour: String = geometry.landscape.get(cell + side[0], "")
		if neighbour == "forest" or neighbour == "field": continue
		# The same unit quad as the top, turned upright: the X rotation makes it face
		# +z, the Y rotation picks the side, and the tile scale gives it the 8 mm height.
		var upright := Basis(Vector3.UP, side[1]) * Basis(Vector3.RIGHT, PI * 0.5)
		_add("groundtile", chunk, Transform3D(tile * upright, at), color)

## One piece of a crop row for the painted field styles. The differences come from the
## cell, row and part alone, never from the random stream that places the crowns: each
## row and each piece has its own shade; style 2 also shifts a piece, lets some rows stop
## short and makes a few taller or shorter.
func _crop_part(chunk: Vector2i, cell: Vector2i, row: int, part: int, at: Vector2, row_color: Color, crop: Basis, winter: bool) -> void:
	var key := hash(Vector4i(cell.x, cell.y, row * 3 + part, 77))
	var a := float(posmod(key, 997)) / 997.0
	var b := float(posmod(key / 997, 991)) / 991.0
	var c := float(posmod(key / 991, 983)) / 983.0
	var shade := 1.0 + (a - 0.5) * (0.05 if winter else 0.14)
	var color := Color(clampf(row_color.r * shade, 0, 1), clampf(row_color.g * shade * (1.0 + (c - 0.5) * 0.05), 0, 1), clampf(row_color.b * shade, 0, 1))
	var scale := Vector3(0.026, 0.02 if winter else 0.08, 0.21)
	var shift := Vector2.ZERO
	if field_style == 2:
		if part == 2 and b < 0.18: return  # This row stops short.
		scale.y *= 1.0 + (c - 0.5) * 0.5
		scale.z *= 0.85 + b * 0.3
		shift = Vector2((a - 0.5) * 3.0, (b - 0.5) * 4.0)
	_add("crop" if probe_crop_batches else "slab", chunk, Transform3D(Basis.IDENTITY.scaled(scale), view.point(at + shift, 0.025)), color)


## Unit top quad for a ground tile: two triangles instead of the box's twelve. The tile is a
## flat cover whose sides (8 mm) and base lie hidden, so only the top face is built. It stays
## at y = 0.5, the same local height as the top of the box it replaces.
static func _ground_tile_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array([
		Vector3(-0.5, 0.5, -0.5),
		Vector3(-0.5, 0.5, 0.5),
		Vector3(0.5, 0.5, -0.5),
		Vector3(0.5, 0.5, 0.5)])
	var normals := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	# Godot front faces run clockwise seen from above, where this cross product points down.
	var indices := PackedInt32Array([0, 2, 1, 1, 2, 3])
	return _flat_mesh(vertices, normals, indices)


## Unit slab for a field tile (height -0.5..0.5, width and depth -0.5..0.5, like the box it
## replaces): the top is cut into six furrow stripes that follow the crop rows, lighter in the
## middle of a row and darker between rows, with colours that multiply the tile's own colour.
## Soil stripes from vertex colours; no texture and no extra pass.
static func _field_tile_mesh() -> ArrayMesh:
	var xs: Array = [-0.5]
	for k in 6:
		var centre := (-18.0 + 7.0 * k) / 48.0
		xs.append(centre - 3.5 / 48.0)
		xs.append(centre)
	xs.append(0.5)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in xs.size():
		var furrow := i % 2 == 1 and i < xs.size() - 1
		var shade := 0.93 if furrow else 1.0
		if i == 0 or i == xs.size() - 1: shade = 0.96
		for z in [-0.5, 0.5]:
			vertices.append(Vector3(xs[i], 0.5, z))
			normals.append(Vector3.UP)
			colors.append(Color(shade, shade, shade))
	for i in xs.size() - 1:
		var b := i * 2
		# Godot front faces run clockwise seen from above, where this cross product points down.
		indices.append_array([b, b + 2, b + 1, b + 1, b + 2, b + 3])
	# Sides, in one colour.
	var corners := [Vector3(-0.5, 0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(0.5, 0.5, 0.5), Vector3(-0.5, 0.5, 0.5)]
	for k in 4:
		var top0: Vector3 = corners[k]
		var top1: Vector3 = corners[(k + 1) % 4]
		var bottom0 := top0 + Vector3(0, -1, 0)
		var bottom1 := top1 + Vector3(0, -1, 0)
		var normal := Vector3.UP.cross(top1 - top0).normalized()
		var base := vertices.size()
		vertices.append_array([top0, top1, bottom0, bottom1])
		for j in 4:
			normals.append(normal)
			colors.append(Color(0.9, 0.9, 0.9))
		indices.append_array([base, base + 2, base + 1, base + 1, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Fence or hedge along the edges of a field cell that border something else.
## The style repeats over blocks of 4 x 4 cells (open, fence, hedge), so runs of
## the same kind follow a field; edges crossing rails, roads or water stay open.
func _field_border(chunk: Vector2i, cell: Vector2i, look: RandomNumberGenerator) -> void:
	var style := posmod(hash(Vector3i(floori(cell.x / 4.0), floori(cell.y / 4.0), 4417)), 3)
	if style == 0: return
	var corner := Vector2(cell) * CELL
	var steps := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var corners := [Vector2(0, 0), Vector2(CELL, 0), Vector2(CELL, CELL), Vector2(0, CELL)]
	for edge in 4:
		if geometry.landscape.get(cell + steps[edge]) == "field": continue
		var a: Vector2 = corner + corners[edge]
		var b: Vector2 = corner + corners[(edge + 1) % 4]
		if not (clear_at(a) and clear_at(b) and clear_at((a + b) * 0.5)): continue
		border_count += 1
		if style == 1: _fence(chunk, a, b, look)
		else: _hedge(chunk, a, b, look)

func _fence(chunk: Vector2i, a: Vector2, b: Vector2, look: RandomNumberGenerator) -> void:
	var direction := (b - a).normalized()
	var turn := Basis(Vector3.UP, -atan2(direction.y, direction.x))
	var length: float = (b - a).length() * view.SCALE
	var wood := _vary(Color("a17f5a"), look, 0.01, 0.05, 0.08)
	for height in [0.06, 0.12]:
		_add("slab", chunk, Transform3D(turn.scaled_local(Vector3(length, 0.02, 0.016)), view.point((a + b) * 0.5, height)), wood)
	for point in [a, (a + b) * 0.5, b]:
		_add("slab", chunk, Transform3D(Basis.IDENTITY.scaled(Vector3(0.035, 0.16, 0.035)), view.point(point, 0.08)), wood.darkened(0.12))

func _hedge(chunk: Vector2i, a: Vector2, b: Vector2, look: RandomNumberGenerator) -> void:
	var count: int = maxi(1, roundi((b - a).length() * view.SCALE / 0.3))
	for i in count:
		var at := a.lerp(b, (i + 0.5) / count)
		var width := look.randf_range(0.3, 0.4)
		var height := look.randf_range(0.2, 0.3)
		_add("shrub", chunk, Transform3D(Basis.IDENTITY.scaled(Vector3(width, height, width)), view.point(at, height * 0.4)), _foliage(look, true).darkened(0.1))

## Colour with a small random shift of hue, saturation and value (all relative).
static func _vary(color: Color, rng: RandomNumberGenerator, hue := 0.02, saturation := 0.06, value := 0.08) -> Color:
	return Color.from_hsv(wrapf(color.h + rng.randf_range(-hue, hue), 0.0, 1.0), clampf(color.s * (1.0 + rng.randf_range(-saturation, saturation)), 0.0, 1.0), clampf(color.v * (1.0 + rng.randf_range(-value, value)), 0.0, 1.0))

## Foliage colour of a broadleaf tree or bush for the season.
func _foliage(rng: RandomNumberGenerator, bush := false, palette := Color.TRANSPARENT) -> Color:
	if palette.a > 0: return palette  # A planted landmark matches its fixed 2D palette.
	var season: String = geometry.season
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
	return _vary(base, rng, 0.015, 0.06, 0.07)

func _broadleaf(chunk: Vector2i, at: Vector2, height: float, rng: RandomNumberGenerator, shade: Color, palette := Color.TRANSPARENT, crown_width := 0.0) -> void:
	at = _grove_position(at)
	var origin: Vector3 = view.point(at)
	var width := crown_width if crown_width > 0 else (1.12 if palette.a > 0 else rng.randf_range(0.55, 0.78))
	var crown := height * rng.randf_range(0.72, 0.9)
	var crown_y := height * 0.75
	_contact(chunk, at, width * 1.08, height * 1.15, shade)
	_trunk(chunk, at, origin, 0.08, height * 0.6, _vary(Color("85694e"), rng, 0.01, 0.05, 0.1), false)
	_add("crown", chunk, Transform3D(Basis.IDENTITY.scaled(Vector3(width, crown, width)), origin + Vector3(0, crown_y, 0)), _foliage(rng, false, palette))
	if geometry.season == "winter":
		_add("ball", chunk, Transform3D(Basis.IDENTITY.scaled(Vector3(width * 0.9, 0.25, width * 0.9)), origin + Vector3(0, crown_y + crown * 0.5 - crown * 0.14, 0)), Color("edf1e8"))

## True when at least `inner_neighbors` of the eight cells around a forest cell are forest as well:
## its trees are inside the forest, not at its edge, so a far view can do with fewer of them.
func _forest_inside(cell: Vector2i, needed := -1) -> bool:
	var forest := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dy != 0) and geometry.landscape.get(cell + Vector2i(dx, dy)) == "forest": forest += 1
	return forest >= (inner_neighbors if needed < 0 else needed)


## One trunk standing on `origin`. Style 0 is the plain box. The painted styles turn
## each trunk and vary its girth and shade from where it stands (never from the
## random stream that places and colours the crowns), and give a conifer a darker,
## redder bark. All trunks share one mesh and the batch of their chunk.
func _trunk(chunk: Vector2i, at: Vector2, origin: Vector3, width: float, trunk_height: float, color: Color, conifer: bool) -> void:
	var centre := origin + Vector3(0, trunk_height * 0.5, 0)
	if trunk_style == 0:
		_add("trunk", chunk, Transform3D(Basis.IDENTITY.scaled(Vector3(width, trunk_height, width)), centre), color)
		return
	var key := hash(Vector2i(roundi(at.x), roundi(at.y)))
	var a := float(posmod(key, 1009)) / 1009.0
	var b := float(posmod(key / 1009, 1013)) / 1013.0
	var girth := width * (1.0 + (b - 0.5) * 0.24)
	var basis := Basis(Vector3.UP, a * TAU) * Basis.IDENTITY.scaled(Vector3(girth, trunk_height, girth))
	var shade := 1.0 + (a - 0.5) * 0.14
	color = Color(clampf(color.r * shade * (1.0 + (b - 0.5) * 0.06), 0, 1), clampf(color.g * shade, 0, 1), clampf(color.b * shade * (1.0 - (b - 0.5) * 0.06), 0, 1))
	if conifer: color = Color(color.r * 0.92, color.g * 0.86, color.b * 0.82)
	_add("trunk", chunk, Transform3D(basis, centre), color)


## Unit trunk for the painted styles, centred on the origin like the box it replaces
## (height -0.5..0.5, width about 1): three rings of six corners, a wide foot, then a
## slow taper, flat shaded faces, a small top cap. With `bark`, every corner carries a
## grey multiplier for the instance colour: a darker foot and different shades per side.
static func _trunk_mesh(bark: bool) -> ArrayMesh:
	var rings := [[-0.5, 0.64], [-0.34, 0.50], [0.5, 0.42]]
	var wobble := [[1.0, 0.94, 1.06, 0.97, 1.05, 0.95], [0.97, 1.05, 0.95, 1.04, 0.96, 1.03], [1.03, 0.96, 1.04, 0.95, 1.05, 0.97]]
	var turn := [0.0, deg_to_rad(7.0), deg_to_rad(-5.0)]
	var sides := 6
	var corners: Array = []
	for r in rings.size():
		var ring := PackedVector3Array()
		for k in sides:
			var angle: float = TAU * float(k) / sides + turn[r]
			var radius: float = rings[r][1] * wobble[r][k]
			ring.append(Vector3(cos(angle) * radius, rings[r][0], sin(angle) * radius))
		corners.append(ring)
	var side_shade := [0.96, 1.0, 0.88, 0.94, 0.84, 1.0]
	var ring_shade := [0.72, 0.92, 1.0]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for r in rings.size() - 1:
		for k in sides:
			var n := (k + 1) % sides
			var b0: Vector3 = corners[r][k]
			var b1: Vector3 = corners[r][n]
			var t0: Vector3 = corners[r + 1][k]
			var t1: Vector3 = corners[r + 1][n]
			var normal := -(b1 - b0).cross(t0 - b0).normalized()
			var base := vertices.size()
			vertices.append_array([b0, b1, t0, t1])
			for i in 4: normals.append(normal)
			var low: float = ring_shade[r] * side_shade[k]
			var high: float = ring_shade[r + 1] * side_shade[k]
			colors.append_array([Color(low, low, low), Color(low, low, low), Color(high, high, high), Color(high, high, high)] if bark else [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
			indices.append_array([base, base + 1, base + 2, base + 1, base + 3, base + 2])
	var top: int = rings.size() - 1
	var centre := Vector3(0, 0.5, 0)
	var cap := vertices.size()
	vertices.append(centre)
	normals.append(Vector3.UP)
	colors.append(Color.WHITE)
	for k in sides:
		vertices.append(corners[top][k])
		normals.append(Vector3.UP)
		colors.append(Color.WHITE)
	for k in sides: indices.append_array([cap, cap + 1 + k, cap + 1 + (k + 1) % sides])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Three stacked cones on a short trunk; taller and darker than a broadleaf.
func _conifer(chunk: Vector2i, at: Vector2, height: float, rng: RandomNumberGenerator, shade: Color) -> void:
	at = _grove_position(at)
	conifer_count += 1
	var origin: Vector3 = view.point(at)
	var tall := height * rng.randf_range(1.15, 1.4)
	var width := rng.randf_range(0.55, 0.72)
	var winter: bool = geometry.season == "winter"
	var color := _vary(Color("9fb8ab") if winter else Color("3f6d5a"), rng, 0.015, 0.06, 0.08)
	_contact(chunk, at, width, tall, shade)
	_trunk(chunk, at, origin, 0.07, tall * 0.3, _vary(Color("85694e"), rng, 0.01, 0.05, 0.1), true)
	# [start, end, width] in units of height and of the full width.
	for layer in [[0.15, 0.55, 1.0], [0.38, 0.78, 0.74], [0.62, 1.0, 0.5]]:
		var span: float = (layer[1] - layer[0]) * tall
		var middle: float = (layer[0] + layer[1]) * 0.5 * tall
		_add("cone", chunk, Transform3D(Basis.IDENTITY.scaled(Vector3(width * layer[2], span, width * layer[2])), origin + Vector3(0, middle, 0)), color.lightened(0.05 * (layer[0] / 0.62)))

func _bush(chunk: Vector2i, at: Vector2, height: float, rng: RandomNumberGenerator, shade: Color) -> void:
	at = _grove_position(at)
	bush_count += 1
	var size := height * rng.randf_range(0.3, 0.45)
	var width := size * rng.randf_range(1.5, 1.9)
	_contact(chunk, at, width * 1.1, 0.0, shade)
	_add("shrub", chunk, Transform3D(Basis.IDENTITY.scaled(Vector3(width, size, width)), view.point(at, size * 0.4)), _foliage(rng, true))

## Grass tufts, flowers and soft colour patches on the open meadow. Layout of
## tufts and flowers repeats the 2D map (same cells, same seed); blocks of 8 x 8
## meadow cells keep the draw calls few, and none of it casts a shadow.
func _meadow() -> void:
	if not view.meadow_enabled: return
	var plate: Rect2 = view._ground_plate
	if not plate.has_area(): return
	var season: String = geometry.season
	var ground: Color = view.Palette.ground(season)
	var tuft_color := ground.darkened(0.16)
	# Patches would look like dirt on pale autumn grass and on snow.
	var patch_strength := (0.35 if season == "winter" else (0.6 if season == "autumn" else 1.0)) * (0.6 if meadow_style == 3 else 1.0)
	var low := Vector2i((plate.position / MEADOW_CELL).floor())
	var high := Vector2i((plate.end / MEADOW_CELL).floor())
	var landscape_blocks := _landscape_by_block()
	# Blocks of 8 x 8 meadow cells; each is generated once and reused while its key holds.
	for by in range(floori(low.y / 8.0), floori(high.y / 8.0) + 1):
		await view.yield_if_due()
		for bx in range(floori(low.x / 8.0), floori(high.x / 8.0) + 1):
			var block := Vector2i(bx, by)
			var rect := Rect2(Vector2(block) * MEADOW_CELL * 8.0, Vector2.ONE * MEADOW_CELL * 8.0)
			# The plate edge only matters to blocks near it (patches reach 110 units).
			var near_edge := not plate.grow(-130.0).encloses(rect)
			var key := _region_key("meadow", rect, [landscape_blocks.get(block, []), plate if near_edge else Rect2()])
			if _use_cached(key): continue
			_begin_capture()
			for y in range(maxi(low.y, by * 8), mini(high.y, by * 8 + 7) + 1):
				for x in range(maxi(low.x, bx * 8), mini(high.x, bx * 8 + 7) + 1):
					var cell := Vector2i(x, y)
					var origin := Vector2(cell) * MEADOW_CELL
					var rng := RandomNumberGenerator.new()
					rng.seed = hash(Vector3i(x, y, 20261106))
					for i in 7:
						var at := origin + Vector2(rng.randf(), rng.randf()) * MEADOW_CELL
						if _meadow_free(at, plate): _tuft(block, at, tuft_color, rng)
					var flower := origin + Vector2(rng.randf(), rng.randf()) * MEADOW_CELL
					var white := rng.randf() < 0.6
					# Own stream for everything the 2D map does not show.
					var extra := RandomNumberGenerator.new()
					extra.seed = hash(Vector3i(x, y, 20261107))
					for i in 5:
						var more := origin + Vector2(extra.randf(), extra.randf()) * MEADOW_CELL
						if _meadow_free(more, plate): _tuft(block, more, tuft_color, extra)
					if season != "winter":
						if _meadow_free(flower, plate): _bloom(block, flower, Color.WHITE if white else Color("ffa3c4"), extra)
						for i in 2:
							var more := origin + Vector2(extra.randf(), extra.randf()) * MEADOW_CELL
							if _meadow_free(more, plate): _bloom(block, more, [Color.WHITE, Color("ffa3c4"), Color("ffd23f")][extra.randi() % 3], extra)
					elif _meadow_free(flower, plate):
						_add("bloom", block, Transform3D(Basis.IDENTITY.scaled(Vector3(0.14, 0.05, 0.14)), view.point(flower, -0.02)), Color("f1f4ed"))
					# A large flat patch a little lighter or darker than the meadow.
					var patch := origin + Vector2(extra.randf(), extra.randf()) * MEADOW_CELL
					var radius := extra.randf_range(0.8, 2.0)
					if plate.grow(-radius * 55.0).has_point(patch):
						var size := Vector3(radius * extra.randf_range(1.6, 2.4), 0.002, radius * extra.randf_range(1.6, 2.4))
						var spin := Basis(Vector3.UP, extra.randf() * (TAU if meadow_style > 0 else PI)).scaled(size)
						_add(_meadow_kind(), block, Transform3D(spin, view.point(patch, -0.0185)), _vary(ground, extra, 0.01 * patch_strength, 0.08 * patch_strength, 0.07 * patch_strength))
					_wash(block, origin, cell, ground, patch_strength)
			_store_capture(key)

## Large soft-coloured areas of the meadow, like washes of a painting: warmer on the open
## meadow, cooler and darker toward a forest. They follow slow waves over the map, so
## neighbouring washes agree; each is one flat disc (no extra draw call, only an instance).
## The discs have no rim, so their edge does not shimmer, and they lie on four levels, so
## where they overlap they do not fight for depth.
func _wash(block: Vector2i, origin: Vector2, cell: Vector2i, ground: Color, strength: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(cell.x, cell.y, 20261120))
	if rng.randf() > (0.3 if meadow_style == 3 else WASH_CHANCE): return
	var at := origin + Vector2(rng.randf(), rng.randf()) * MEADOW_CELL
	var plate: Rect2 = view._ground_plate
	var size: float = rng.randf_range(0.9, 1.5) * MEADOW_CELL * view.SCALE
	if not plate.grow(-size * 0.5 / view.SCALE).has_point(at): return
	# -1 (cool) to 1 (warm), slowly changing over the map.
	var wave := sin(at.x * 0.0011 + 1.3) * cos(at.y * 0.0009) * 0.7 + sin((at.x + at.y) * 0.0017) * 0.3
	# A forest within about three cells cools and darkens the wash.
	var forest := 0.0
	var centre := Vector2i((at / CELL).floor())
	for dy in range(-6, 7, 2):
		for dx in range(-6, 7, 2):
			if geometry.landscape.get(centre + Vector2i(dx, dy)) == "forest": forest += 1.0 / 49.0
	forest = minf(1.0, forest * 3.0)
	var tint := ground
	var hue := wrapf(ground.h - wave * 0.013 * strength + forest * 0.01 * strength, 0.0, 1.0)
	var value := clampf(ground.v * (1.0 + wave * 0.045 * strength - forest * 0.065 * strength), 0.0, 1.0)
	tint = Color.from_hsv(hue, clampf(ground.s * (1.0 + wave * 0.035 * strength + forest * 0.04 * strength), 0.0, 1.0), value)
	var squash := rng.randf_range(0.7, 1.0)
	var spin := Basis(Vector3.UP, rng.randf() * (TAU if meadow_style > 0 else PI)).scaled(Vector3(size, 0.002, size * squash))
	# Four levels, far enough apart that overlapping washes do not fight for depth.
	_add(_meadow_kind(), block, Transform3D(spin, view.point(at, -0.015 + 0.003 * posmod(cell.x + 3 * cell.y, 4))), tint)

## The kind of instance of a meadow patch or wash: its own, with the irregular outline, or
## the shared round disc.
static func _meadow_kind() -> String:
	return "wash" if meadow_style > 0 else "flatdisc"


## The outline of a patch: sixteen to twenty corners at a smooth, uneven distance from the
## centre (low harmonics only, so no spikes), scaled so that the farthest corner is at
## 0.5 like the round disc, which keeps the patch inside the area the old one used.
static func _wash_mesh(style: int) -> ArrayMesh:
	var harmonics: Array = [[2, 0.07, 0.7], [3, 0.05, 2.1], [5, 0.03, 0.3]]
	var segments := 16
	if style >= 2:
		harmonics = [[1, 0.12, 0.4], [2, 0.14, 1.1], [3, 0.10, 2.4], [4, 0.05, 0.8]]
		segments = 20
	var radii: Array = []
	var farthest := 0.0
	for i in segments:
		var angle := TAU * float(i) / segments
		var radius := 1.0
		for h in harmonics: radius += h[1] * cos(h[0] * angle + h[2])
		radii.append(radius)
		farthest = maxf(farthest, radius)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.append(Vector3.ZERO)
	normals.append(Vector3.UP)
	for i in segments:
		var angle := TAU * float(i) / segments
		var reach: float = 0.5 * radii[i] / farthest
		vertices.append(Vector3(cos(angle) * reach, 0.0, sin(angle) * reach))
		normals.append(Vector3.UP)
	for i in segments: indices.append_array([0, i + 1, (i + 1) % segments + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Meadow only: not in forest or field cells (their tiles hide it), not near
## rails, roads, water or buildings, and inside the ground plate.
func _meadow_free(at: Vector2, plate: Rect2) -> bool:
	if not plate.grow(-20.0).has_point(at): return false
	if geometry.landscape.has(Vector2i((at / CELL).floor())): return false
	return clear_at(at)

## Pebbles, grass and flowers along the tracks (Railside.style): the same list the 2D map
## draws (Railside.build_for), as shared instances in the usual meadow blocks. The rail
## decorations are left out where the 3D rail is raised (a ramp or a bridge). Nothing here
## touches the random streams of the meadow, the trees or the buildings.
func _railside(data) -> void:
	railside_count = 0
	if not Railside.enabled() or not view.meadow_enabled: return
	var signature := _railside_signature()
	var cached: Dictionary = _railside_cache.get("current", {})
	if not cached.is_empty() and cached.signature == signature:
		railside_cache_hits += 1
		railside_count = cached.railside_count
		for i in COUNTERS.size(): set(COUNTERS[i], get(COUNTERS[i]) + cached.counts[i])
		_merge_entry(cached, false)
		return
	railside_cache_misses += 1
	var season: String = geometry.season
	var ground: Color = view.Palette.ground(season)
	var plate: Rect2 = view._ground_plate
	var items := RailsideBuilder.build_for(data, season)
	await view.yield_if_due()
	var winter := season == "winter"
	var dry_grass := Color("b9a15a")
	var count := 0
	var rng := RandomNumberGenerator.new()
	_begin_capture()
	for item in items:
		var at: Vector2 = item[Railside.AT]
		if not plate.grow(-20.0).has_point(at): continue
		# Raised rail (the ramp to a bridge, or a support) lifts the verge off the ground.
		if view.infrastructure.rail_height(item[Railside.TRACK], item[Railside.OFFSET]) > 0.03: continue
		var block := Vector2i((at / (MEADOW_CELL * 8.0)).floor())
		rng.seed = hash(Vector3i(roundi(at.x * 4.0), roundi(at.y * 4.0), 20261122))
		match item[Railside.KIND]:
			Railside.PEBBLE:
				var size: float = item[Railside.SIZE] * view.SCALE
				var scaled := Basis(Vector3.UP, item[Railside.ANGLE]).scaled_local(Vector3(size * 2.6, size * 1.1, size * 1.9))
				_add("pebble", block, Transform3D(scaled, view.point(at, -0.02 + size * 0.45)), item[Railside.COLOUR])
			Railside.TUFT:
				var tint := ground.darkened(0.12) if winter else ground.darkened(0.16).lerp(dry_grass, item[Railside.EXTRA])
				_tuft(block, at, tint, rng, item[Railside.SIZE], Railside.STYLES[Railside.style].blades)
			Railside.FLOWER:
				if item[Railside.EXTRA] == 3.0:
					var leaf: float = item[Railside.SIZE] * view.SCALE
					var flat := Basis(Vector3.UP, item[Railside.ANGLE]).scaled_local(Vector3(leaf * 2.6, 1.0, leaf * 1.6))
					_add("leaf", block, Transform3D(flat, view.point(at, -0.0185)), item[Railside.COLOUR])
				else:
					_blossom(block, at, item[Railside.COLOUR], rng)
		count += 1
		if count % 400 == 0: await view.yield_if_due()
	railside_count = count
	_finish_railside_capture(signature)

## Every input of RailsideBuilder.build_for() and of the 3D loop above. The landscape
## dictionary matters only by which cells exist (the blockers test `has`, not the kind),
## so changing a forest to a field does not invalidate the verge.
func _railside_signature() -> Array:
	var track_data: Array = []
	for track in geometry.tracks:
		var points := PackedVector2Array()
		for point in track.curve.get_baked_points(): points.append(track.transform * point)
		track_data.append([track.id, track.closed, points])
	var stations: Array = []
	for station in geometry.stations: stations.append(station.transform)
	var features: Array = []
	for feature in geometry.features:
		features.append([feature.kind, feature.transform, feature.track_id, feature.offset, feature.half_length])
	var switches: Array = []
	for switch in geometry.switches: switches.append(switch.position)
	return [Railside.style, geometry.season, view.meadow_enabled, view.distance_details, view._ground_plate,
		geometry.landscape.keys(), track_data, geometry.roads, geometry.streams, geometry.walkways,
		geometry.lakes, geometry.pools, stations, features, switches, view.infrastructure.rail_signature()]

func _finish_railside_capture(signature: Array) -> void:
	_capturing = false
	var after := _counts()
	var delta: Array = []
	for i in after.size(): delta.append(after[i] - _capture_counts[i])
	var entry := {"signature": signature, "batches": _sink, "counts": delta, "railside_count": railside_count}
	_railside_cache["current"] = entry
	_sink = {}
	_merge_entry(entry, false)

## A small flower for the railside: a short stem (the usual blade) and a flat star of petals,
## tilted a little so that it also shows from a low view. The star is one shared mesh of 20
## triangles (the round bloom of the meadow has about 64).
func _blossom(block: Vector2i, at: Vector2, color: Color, rng: RandomNumberGenerator) -> void:
	var size := rng.randf_range(0.11, 0.15)
	var stem := rng.randf_range(0.07, 0.12)
	var base: Vector3 = view.point(at, -0.02)
	_add("tuft", block, Transform3D(Basis.IDENTITY.scaled(Vector3(0.025, stem, 0.025)), base + Vector3(0, stem * 0.5, 0)), Color("5f9a55"))
	var tilt := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(0.25, 0.6))
	_add("blossom", block, Transform3D(tilt.scaled_local(Vector3(size, 1.0, size)), base + Vector3(0, stem, 0)), color)

## Three leaning blades around a point.
func _tuft(block: Vector2i, at: Vector2, color: Color, rng: RandomNumberGenerator, size := 1.0, blades := 3) -> void:
	meadow_count += 1
	var base: Vector3 = view.point(at, -0.02)
	var spread := rng.randf() * TAU
	for k in blades:
		var yaw := spread + k * TAU / float(blades) + rng.randf_range(-0.4, 0.4)
		var height := rng.randf_range(0.12, 0.24) * size
		var rotation := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rng.randf_range(0.2, 0.5))
		var offset := rotation * Vector3(0, height * 0.5, 0.0)
		_add("tuft", block, Transform3D(rotation.scaled_local(Vector3(0.05, height, 0.05)), base + offset), _vary(color, rng, 0.015, 0.06, 0.08))

## A flower: a green stem and a small flattened blossom on top of it.
func _bloom(block: Vector2i, at: Vector2, color: Color, rng: RandomNumberGenerator) -> void:
	meadow_count += 1
	var size := rng.randf_range(0.1, 0.15)
	var stem := rng.randf_range(0.08, 0.14)
	var base: Vector3 = view.point(at, -0.02)
	_add("tuft", block, Transform3D(Basis.IDENTITY.scaled(Vector3(0.025, stem, 0.025)), base + Vector3(0, stem * 0.5, 0)), Color("5f9a55"))
	_add("bloom", block, Transform3D(Basis.IDENTITY.scaled(Vector3(size, size * 0.6, size)), base + Vector3(0, stem, 0)), color)

## Key of everything a region's output depends on: season and view flags, the
## given extra data (its landscape cells), and every obstacle (rail, road, stream,
## station or house area, lake) within reach of it.
func _region_key(tag: String, rect: Rect2, extra) -> int:
	var reach := rect.grow(CELL)
	var low := Vector2i((reach.position / BUCKET).floor())
	var high := Vector2i((reach.end / BUCKET).floor())
	var parts: Array = [tag, geometry.season, view.fake_shadows, view.painted_shadows, view.distance_details, trunk_style, meadow_style, field_style, grove_chunk_cells, far_thin, inner_neighbors, _hlod_trees(), hlod_drop, hlod_neighbors, extra]
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1): parts.append(_segments.get(Vector2i(x, y), []))
	for i in _area_bounds.size():
		if _area_bounds[i].intersects(reach, true): parts.append([_areas[i].transform, _areas[i].rect])
	for i in _lake_bounds.size():
		if _lake_bounds[i].intersects(reach, true): parts.append([geometry.lakes[i], _lake_profiles[i].water])
	return hash(parts)

## The neighbouring four-cell grove blocks can supply a forest anchor.
func _cell_signature(chunk: Vector2i) -> Array:
	var kinds: Array = []
	for y in range(chunk.y * 16 - 4, chunk.y * 16 + 20):
		for x in range(chunk.x * 16 - 4, chunk.x * 16 + 20): kinds.append(geometry.landscape.get(Vector2i(x, y), ""))
	return kinds

## Landscape cells grouped by the meadow block they lie in.
func _landscape_by_block() -> Dictionary:
	var blocks: Dictionary = {}
	for cell in geometry.landscape:
		var block := Vector2i(floori(cell.x * CELL / (MEADOW_CELL * 8.0)), floori(cell.y * CELL / (MEADOW_CELL * 8.0)))
		if not blocks.has(block): blocks[block] = []
		blocks[block].append([cell, geometry.landscape[cell]])
	return blocks

func _counts() -> Array:
	var counts: Array = []
	for name in COUNTERS: counts.append(get(name))
	return counts

## Uses the cached result of a region if its key is unchanged.
func _use_cached(key: int) -> bool:
	_used_keys[key] = true
	if not _chunk_cache.has(key):
		cache_misses += 1
		return false
	cache_hits += 1
	_merge_entry(_chunk_cache[key], true)
	return true

func _begin_capture() -> void:
	_sink = {}
	_capture_counts = _counts()
	_capturing = true

## Ends a capture: keeps the region's result in the cache and adds it to the build.
func _store_capture(key: int) -> void:
	_capturing = false
	var after := _counts()
	var delta: Array = []
	for i in after.size(): delta.append(after[i] - _capture_counts[i])
	var entry := {"batches": _sink, "counts": delta}
	_chunk_cache[key] = entry
	_sink = {}
	_merge_entry(entry, false)

func _merge_entry(entry: Dictionary, add_counts: bool) -> void:
	for kind in entry.batches:
		if not _batches.has(kind): _batches[kind] = {}
		for chunk in entry.batches[kind]:
			var source: Dictionary = entry.batches[kind][chunk]
			var chunks: Dictionary = _batches[kind]
			if not chunks.has(chunk): chunks[chunk] = {"poses": [], "colors": PackedColorArray(), "thin": PackedByteArray()}
			chunks[chunk].poses.append_array(source.poses)
			chunks[chunk].colors.append_array(source.colors)
			chunks[chunk].thin.append_array(source.thin)
	if add_counts:
		for i in COUNTERS.size(): set(COUNTERS[i], get(COUNTERS[i]) + entry.counts[i])

## Forgets regions that this build did not use (edited or gone).
func _prune_cache() -> void:
	for key in _chunk_cache.keys():
		if not _used_keys.has(key): _chunk_cache.erase(key)

## A nearby forest anchor gathers trees loosely without changing their count.
func _grove_position(at: Vector2) -> Vector2:
	# Independent jittered anchors preserve the simulation's random sequence.
	var span := CELL * 4.0
	var block := Vector2i((at / span).floor())
	var closest := at
	var best := INF
	for y in range(block.y - 1, block.y + 2):
		for x in range(block.x - 1, block.x + 2):
			var key := Vector2i(x, y)
			if not _grove_anchors.has(key):
				var rng := RandomNumberGenerator.new()
				rng.seed = absi(x * 73856093 ^ y * 19349663) + 104729
				_grove_anchors[key] = (Vector2(key) + Vector2(rng.randf_range(0.12, 0.88), rng.randf_range(0.12, 0.88))) * span
			var anchor: Vector2 = _grove_anchors[key]
			if geometry.landscape.get(Vector2i((anchor / CELL).floor()), "") != "forest": continue
			var distance := at.distance_squared_to(anchor)
			if distance < best:
				best = distance
				closest = anchor
	var strength := 0.15 + 0.17 * (0.5 + 0.5 * sin(at.x * 0.017 + cos(at.y * 0.013)))
	var candidate := at + (closest - at).limit_length(CELL * 2.0) * strength
	if candidate.distance_squared_to(at) < 0.01: return at
	if geometry.landscape.get(Vector2i((candidate / CELL).floor()), "") != "forest" or not clear_at(candidate): return at
	return candidate


func _vegetation_chunk(kind: String, chunk: Vector2i, pose: Transform3D) -> Vector2i:
	if kind not in ["crown", "cone", "trunk", "shrub", "blob"]: return chunk
	var width: float = grove_chunk_cells * CELL * view.SCALE
	return Vector2i(floori(pose.origin.x / width), floori(pose.origin.z / width))


func _foliage_tint(kind: String, pose: Transform3D, color: Color) -> Color:
	if kind not in ["crown", "cone", "shrub"] or geometry.season == "winter": return color
	var tone := sin(pose.origin.x * 0.31 + cos(pose.origin.z * 0.23))
	return color.lightened(tone * 0.07) if tone > 0 else color.darkened(-tone * 0.035)


## One instance with its own colour, in the given spatial chunk.
func _add(kind: String, chunk: Vector2i, pose: Transform3D, color: Color) -> void:
	chunk = _vegetation_chunk(kind, chunk, pose)
	color = _foliage_tint(kind, pose, color)
	if view.distance_details and kind in ["tuft", "bloom", "pebble", "blossom", "leaf", "lily"]:
		# About 10 units wide instead of 41; range checks use the batch AABB.
		chunk = Vector2i(floori(pose.origin.x / 10.0), floori(pose.origin.z / 10.0))
	var target: Dictionary = _sink if _capturing else _batches
	if not target.has(kind): target[kind] = {}
	var chunks: Dictionary = target[kind]
	if not chunks.has(chunk): chunks[chunk] = {"poses": [], "colors": PackedColorArray(), "thin": PackedByteArray()}
	chunks[chunk].poses.append(pose)
	chunks[chunk].colors.append(color)
	# Bit 0: left out by the far thinning. Bit 1: inner tree (the far canopy replaces it).
	# Bit 2: inner tree the far canopy redraws as a small low-poly tree.
	chunks[chunk].thin.append((1 if _thin_now else 0) | (2 if _inner_now else 0) | (4 if _rep_now else 0))

func _flush() -> void:
	# Tree crowns keep their own LOD grove; conifer cones, trunks and snow caps stay in
	# separate batches. With the far canopy on, those batches are hidden together with the
	# crowns and the canopy mesh is built once per grove from all of their tree tops.
	var far_parts := {}
	var far_nodes := {}
	var crown_groves := {}
	var far_canopy: bool = view.model_lod_enabled and view.model_lod.hlod_distance > 0.0
	for kind in _batches:
		for chunk in _batches[kind]:
			_batches[kind][chunk]["chunk"] = chunk
			var made = _flush_batch(kind, _batches[kind][chunk])
			if far_canopy and kind == "crown" and made is Dictionary:
				crown_groves[chunk] = made
			elif far_canopy and kind in ["cone", "ball"]:
				if made is Node:
					if not far_nodes.has(chunk): far_nodes[chunk] = []
					far_nodes[chunk].append(made)
				if not far_parts.has(chunk): far_parts[chunk] = []
				var parts_started := Time.get_ticks_usec()
				far_parts[chunk].append_array(_far_parts(_batches[kind][chunk], kind))
				hlod_far_parts_ms += (Time.get_ticks_usec() - parts_started) / 1000.0
			elif far_canopy and kind == "trunk" and made is Node:
				if not far_nodes.has(chunk): far_nodes[chunk] = []
				far_nodes[chunk].append(made)
			await view.yield_if_due()
	if far_canopy:
		for chunk in crown_groves:
			await view.model_lod.attach_hlod(chunk, far_parts.get(chunk, []), far_nodes.get(chunk, []))
			await view.yield_if_due()
	# Drop meshes of chunks this build did not attach (a deleted or changed grove).
	view.model_lod.prune_hlod_cache()

## Tree tops and colours of a non-crown batch, in the form the far canopy builder uses.
func _far_parts(batch: Dictionary, kind: String) -> Array:
	var parts: Array = []
	var flags: PackedByteArray = batch.get("thin", PackedByteArray())
	var trees := _hlod_trees()
	for i in batch.poses.size():
		# The small-tree canopy redraws only the cones marked as staying.
		if trees and (kind != "cone" or i >= flags.size() or flags[i] & 4 == 0): continue
		var pose: Transform3D = batch.poses[i]
		var scale := pose.basis.get_scale()
		parts.append({"pos": Vector2(pose.origin.x, pose.origin.z), "top": pose.origin.y + scale.y * 0.5,
			"radius": maxf(scale.x, scale.z) * 0.5, "color": batch.colors[i], "kind": kind, "rep": i < flags.size() and flags[i] & 4 != 0})
	return parts

## True while the far canopy draws small trees and leaves the outer trees of a grove alone.
func _hlod_trees() -> bool:
	return view.model_lod_enabled and view.model_lod.hlod_distance > 0.0 and view.model_lod.hlod_style == 1

## Mesh shape of a kind; small meadow kinds reuse the shapes of the bigger ones.
var _bush_lods: Array = []
const SHAPES := {"tuft": "blade", "bloom": "ball", "slab": "box", "trunk": "box", "shrub": "ball", "blob": "flatdisc", "lily": "flatdisc"}
## Kinds that cast no shadow: flat or tiny things on the ground.
const NO_SHADOW := ["slab", "groundtile", "crop", "fieldtile", "disc", "flatdisc", "wash", "tuft", "bloom", "blob", "pebble", "blossom", "leaf", "lily"]
const LITE_NO_SHADOW := ["trunk", "shrub"]

func _mesh(kind: String) -> Mesh:
	if kind == "crop": return _mesh("slab")
	if kind == "rock": return RockArt.mesh(1, geometry.season == "winter")
	if kind == "wash":
		var wash_key := "wash%d" % meadow_style
		if not _meshes.has(wash_key):
			var outline := _wash_mesh(meadow_style)
			outline.surface_set_material(0, view.material(Color.WHITE, true, true))
			_meshes[wash_key] = outline
		return _meshes[wash_key]
	if kind == "groundtile":
		if not _meshes.has("groundtile"):
			var ground_mesh := _ground_tile_mesh()
			ground_mesh.surface_set_material(0, view.material(Color.WHITE, true, true))
			_meshes["groundtile"] = ground_mesh
		return _meshes["groundtile"]
	if kind == "fieldtile":
		if not _meshes.has("fieldtile"):
			var field_mesh := _field_tile_mesh()
			field_mesh.surface_set_material(0, view.material(Color.WHITE, true, true))
			_meshes["fieldtile"] = field_mesh
		return _meshes["fieldtile"]
	if kind == "trunk" and trunk_style > 0:
		var key := "trunk%d" % trunk_style
		if not _meshes.has(key):
			var painted := _trunk_mesh(trunk_style == 2)
			painted.surface_set_material(0, view.material(Color.WHITE, true, true))
			_meshes[key] = painted
		return _meshes[key]
	kind = SHAPES.get(kind, kind)
	if _meshes.has(kind): return _meshes[kind]
	var mesh: Mesh
	if kind == "ball":
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1
		sphere.radial_segments = 8
		sphere.rings = 4
		mesh = sphere
	elif kind == "disc":
		var disc := CylinderMesh.new()
		disc.top_radius = 0.5
		disc.bottom_radius = 0.5
		disc.height = 1
		disc.radial_segments = 10
		mesh = disc
	elif kind == "flatdisc":
		# A flat disc of triangles: no rim, so its edge does not shimmer.
		var flat := ArrayMesh.new()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var indices := PackedInt32Array()
		var segments := 12
		vertices.append(Vector3.ZERO)
		normals.append(Vector3.UP)
		for i in segments:
			var a := TAU * float(i) / segments
			vertices.append(Vector3(cos(a) * 0.5, 0.0, sin(a) * 0.5))
			normals.append(Vector3.UP)
		for i in segments: indices.append_array([0, i + 1, (i + 1) % segments + 1])
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		flat.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh = flat
	elif kind == "blossom":
		mesh = _blossom_mesh()
	elif kind == "leaf":
		mesh = _leaf_mesh()
	elif kind == "pebble":
		# A low five-sided stone: sloping sides and a flat top, 15 triangles, no base.
		var stone := CylinderMesh.new()
		stone.top_radius = 0.34
		stone.bottom_radius = 0.5
		stone.height = 1
		stone.radial_segments = 5
		stone.rings = 1
		stone.cap_bottom = false
		mesh = stone
	elif kind == "blade":
		# Four-sided spike without a base: a grass blade for 4 triangles.
		var blade := CylinderMesh.new()
		blade.top_radius = 0.0
		blade.bottom_radius = 0.5
		blade.height = 1
		blade.radial_segments = 4
		blade.rings = 1
		blade.cap_bottom = false
		mesh = blade
	elif kind == "crown":
		var crown := SphereMesh.new()
		crown.radius = 0.5
		crown.height = 1
		crown.radial_segments = 8
		crown.rings = 4
		mesh = _two_tone(crown, 0.86, 1.0)
	elif kind == "cone":
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.5
		cone.height = 1
		cone.radial_segments = 8
		cone.rings = 1
		mesh = _two_tone(cone, 0.84, 1.0)
	else:
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE
		mesh = cube
	# All instanced primitives are closed boxes, spheres or cones. Their backs
	# cannot be seen from outside and need no colour or shadow rasterization.
	# The white tinted material takes its colour from each instance.
	var material: Material = view.material(Color.WHITE, true, true)
	if mesh is ArrayMesh: mesh.surface_set_material(0, material)
	else: mesh.material = material
	_meshes[kind] = mesh
	return mesh

## A flat star of five petals, lying in the xz plane, with a face up and a face down (20
## triangles in all), radius 0.5. Normals point up and down.
static func _blossom_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.append(Vector3.ZERO)
	normals.append(Vector3.UP)
	for i in 10:
		var angle := TAU * float(i) / 10.0
		var reach := 0.5 if i % 2 == 0 else 0.22
		vertices.append(Vector3(cos(angle) * reach, 0.0, sin(angle) * reach))
		normals.append(Vector3.UP)
	for i in 10: indices.append_array([0, i + 1, (i + 1) % 10 + 1])
	# The underside: the same corners with the opposite winding and normals.
	var below := vertices.size()
	for i in below:
		vertices.append(vertices[i])
		normals.append(Vector3.DOWN)
	for i in 10: indices.append_array([below, below + (i + 1) % 10 + 1, below + i + 1])
	return _flat_mesh(vertices, normals, indices)


## A fallen leaf: a flat diamond with a face up and a face down (4 triangles), radius 0.5 along x.
static func _leaf_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0, 0, -0.32), Vector3(0.5, 0, 0), Vector3(0, 0, 0.32)])
	var normals := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var indices := PackedInt32Array([0, 1, 2, 0, 2, 3])
	vertices.append_array(PackedVector3Array([vertices[0], vertices[1], vertices[2], vertices[3]]))
	normals.append_array(PackedVector3Array([Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN]))
	indices.append_array(PackedInt32Array([4, 6, 5, 4, 7, 6]))
	return _flat_mesh(vertices, normals, indices)


static func _flat_mesh(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## The primitive with a grey vertex-colour gradient from `low` at the bottom to
## `high` at the top. The tinted material multiplies it with each instance's
## colour, so one mesh gives every crown a darker underside and a lit top.
func _two_tone(source: PrimitiveMesh, low: float, high: float) -> ArrayMesh:
	var arrays: Array = source.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bottom := INF
	var top := -INF
	for vertex in vertices:
		bottom = minf(bottom, vertex.y)
		top = maxf(top, vertex.y)
	var colors := PackedColorArray()
	for vertex in vertices:
		var shade := lerpf(low, high, (vertex.y - bottom) / maxf(top - bottom, 0.0001))
		colors.append(Color(shade, shade, shade))
	arrays[Mesh.ARRAY_COLOR] = colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

## Bush spheres: rounder close up, the ordinary one at medium range, a few faces far away.
func _bush_meshes() -> Array:
	if _bush_lods.is_empty():
		for segments in [[16, 8], null, [6, 3]]:
			if segments == null:
				_bush_lods.append(_mesh("shrub"))
				continue
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1
			sphere.radial_segments = segments[0]
			sphere.rings = segments[1]
			_bush_lods.append(sphere)
	return _bush_lods

## Outer, inner-that-stays and thinned instances, each in its original order. One linear
## pass replaces the comparison sort and yields exactly the stable order it produced.
static func rank_order(ranks: PackedInt32Array) -> Array:
	var buckets := [[], [], []]
	for i in ranks.size(): buckets[ranks[i]].append(i)
	return buckets[0] + buckets[1] + buckets[2]

func _flush_batch(kind: String, batch: Dictionary) -> Variant:
	if view.model_lod_enabled and kind == "rock":
		var meshes: Array = []
		for lod in 3: meshes.append(RockArt.mesh(lod, geometry.season == "winter"))
		batch["bounds"] = AABB(Vector3(-1, 0, -1), Vector3(2, 1.1, 2))
		return view.model_lod.add_grove(batch, meshes, view.material(Color.WHITE, true, true))
	if view.model_lod_enabled and kind == "crown":
		var grove: Dictionary = view.model_lod.add_grove(batch)
		for node in grove.batches:
			node.set_meta("scenery_kind", kind)
		return grove
	if view.model_lod_enabled and kind == "shrub":
		var shrubs: Dictionary = view.model_lod.add_grove(batch, _bush_meshes(), view.material(Color.WHITE, true, true))
		for node in shrubs.batches:
			node.set_meta("scenery_kind", kind)
		return shrubs
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = _mesh(kind)
	multi.instance_count = batch.poses.size()
	# Ground batches keep their real local bounds: rotated and scaled washes reach
	# outside the cell block, and a lamp just beyond the block can still light them.
	var ground := kind in ["groundtile", "fieldtile", "wash", "flatdisc"]
	var ground_bounds := AABB()
	var ground_started := false
	var mesh_bounds: AABB = multi.mesh.get_aabb()
	# The instances that a far view can do without go last, so showing fewer is one number.
	var order: Array = range(batch.poses.size())
	var kept: int = batch.poses.size()
	var perimeter: int = kept
	var flags: PackedByteArray = batch.get("thin", PackedByteArray())
	var ranks := PackedInt32Array()
	var any_inner := false
	if flags.size() == batch.poses.size() and (far_thin > 0.0 or _hlod_trees()):
		for flag in flags:
			var rank := 2 if flag & 1 == 1 else (1 if flag & 2 == 2 else 0)
			ranks.append(rank)
			any_inner = any_inner or rank > 0
	if any_inner:
		# Outer trees first, then the inner ones that stay, then the thinned ones.
		order = rank_order(ranks)
		kept = ranks.size() - ranks.count(2)
		perimeter = ranks.count(0)
	for i in order.size():
		var pose: Transform3D = batch.poses[order[i]]
		multi.set_instance_transform(i, pose)
		multi.set_instance_color(i, batch.colors[order[i]])
		if ground:
			var instance_bounds: AABB = pose * mesh_bounds
			ground_bounds = instance_bounds if not ground_started else ground_bounds.merge(instance_bounds)
			ground_started = true
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.set_meta("scenery_kind", kind)
	if ground and ground_started:
		# The exact world-space bounds are what the lamp light tests; the engine's own
		# MultiMesh AABB is not exposed in Godot 4.7, so keep it on the batch as well.
		node.set_meta("ground_aabb", ground_bounds)
		multi.custom_aabb = ground_bounds
	if kept < order.size() or perimeter < order.size(): view.model_lod.add_thin_batch(node, kept, order.size(), batch.chunk, perimeter)
	if kind == "rock": node.material_override = view.material(Color.WHITE, true, true)
	if view.distance_details and kind in ["tuft", "bloom", "pebble", "blossom", "leaf", "lily"]:
		node.visibility_range_end = view.detail_range
		node.visibility_range_end_margin = 3.0
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		node.set_meta("distance_detail", true)
	# Flat ground tiles, low crops and contact patches cast no visible shadow.
	# Weak GPUs: crowns shade the ground, so trunks and bushes need no shadow pass.
	if view.painted_shadows and kind in ["crown", "cone", "trunk", "shrub", "ball"]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind == "blob":
		# Shown only while the sun shadow is off (see View.set_fake_shadows_visible).
		node.set_meta("fake_blob", true)
		node.visible = view.fake_shadows_visible
	if kind in NO_SHADOW or (view.lite_casters and kind in LITE_NO_SHADOW): node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.static_root.add_child(node)
	return node

func _water() -> void:
	var streams: Array = geometry.streams.duplicate()
	for feature in geometry.features:
		if feature.kind != "bridge" or not feature.creates_water or feature.automatic: continue
		var path := PackedVector2Array()
		for y in range(-155, 156, 10): path.append(feature.transform * Vector2(sin(y * 0.018) * 8, y))
		streams.append(path)
		_index_path(path, 36)
	var bank_color := Color("bfb88c")
	var shallow_color := Color("8fc4c4")
	var deep_color := Color("5f9fb2")
	if geometry.season == "winter":
		# Frozen: snowy banks, pale ice with a slightly bluer, glossy middle.
		bank_color = Color("d1ded5")
		shallow_color = Color("e2f0f5")
		deep_color = Color("c3dfeb")
	for path in streams:
		# Sandy bank, light shallows, darker and glossy deep water in the middle.
		var bank := SurfaceTool.new()
		bank.begin(Mesh.PRIMITIVE_TRIANGLES)
		view._strip(bank, path, 26 * view.SCALE, water_layer_heights[0])
		view._surface(bank, bank_color)
		var shallow := SurfaceTool.new()
		shallow.begin(Mesh.PRIMITIVE_TRIANGLES)
		view._strip(shallow, path, 21 * view.SCALE, water_layer_heights[1])
		view._surface(shallow, shallow_color)
		var deep := SurfaceTool.new()
		deep.begin(Mesh.PRIMITIVE_TRIANGLES)
		view._strip(deep, path, 13 * view.SCALE, water_layer_heights[2])
		view._surface_water(deep, deep_color)
		water_count += 1
	_pools_water(bank_color, shallow_color, deep_color)
	for profile in _lake_profiles:
		for shore in profile.bank: _polygon(shore, bank_color, water_layer_heights[0])
		_polygon(profile.water, shallow_color, water_layer_heights[1])
		for middle in profile.deep: _polygon(middle, deep_color, water_layer_heights[2], true)
		water_count += 1

## Passing pools: banks, shallows and deep water in the stream colours. Lily pads float on
## the water and reeds stand at the bank; in autumn fallen leaves float instead, and in
## winter the pool is ice like the stream. Pads and reeds are distance detail.
func _pools_water(bank_color: Color, shallow_color: Color, deep_color: Color) -> void:
	var autumn: bool = geometry.season == "autumn"
	for centre in geometry.pools:
		var course := StreamNetwork.pool_course(centre, geometry.streams)
		if course.is_empty(): continue
		_polygon(PondArt.outline(course, PondArt.BANK_GROW), bank_color, water_layer_heights[0])
		_polygon(PondArt.outline(course), shallow_color, water_layer_heights[1])
		_polygon(PondArt.deep_outline(course), deep_color, water_layer_heights[2], true)
		water_count += 1
		if geometry.season == "winter": continue
		var chunk := Vector2i(floori(centre.x / CELL / 16.0), floori(centre.y / CELL / 16.0))
		var decor: Array = PondArt.decorations(centre)
		for pad in decor[0]:
			var at := PondArt.point_at(course, pad.s, pad.w)
			var pose := Transform3D(Basis.IDENTITY.scaled(Vector3(0.14, 1.0, 0.14)), view.point(at, water_layer_heights[2] + 0.006))
			if autumn: _add("leaf", chunk, pose, PondArt.LEAF)
			else: _add("lily", chunk, pose, PondArt.FLOWER if pad.flower else PondArt.LILY)
		for reed in decor[1]:
			var at := PondArt.point_at(course, reed.s, reed.w)
			var reed_pose := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (reed.height / 50.0)), view.point(at, water_layer_heights[1]))
			_add("tuft", chunk, reed_pose, PondArt.REED_TIP if autumn else PondArt.REED)


## Cut corners by the same distance on both sides, bounded by the shorter edge.
static func lake_profile(lake: PackedVector2Array, passes: int) -> Dictionary:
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


func _polygon(points: PackedVector2Array, color: Color, y: float, glossy := false) -> void:
	var indices := Geometry2D.triangulate_polygon(points)
	if indices.is_empty(): return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in indices:
		surface.set_normal(Vector3.UP)
		surface.add_vertex(view.point(points[index], y))
	if glossy: view._surface_water(surface, color)
	else: view._surface(surface, color)

## Dark patch under a tree or bush. Without a real landscape shadow (weak GPUs)
## it is stretched away from the sun as a cheap fake shadow, so the same
## instance also tells the direction of the light.
func _contact(chunk: Vector2i, at: Vector2, width: float, height: float, color: Color) -> void:
	if view.painted_shadows: return
	if not view.fake_shadows or height <= 0.0:
		_add("flatdisc", chunk, Transform3D(Basis.IDENTITY.scaled(Vector3(width, 1.0, width)), view.point(at, -0.003)), color)
		return
	_blob(chunk, at, width, height, -0.003, color.darkened(0.12))

## Ellipse on the ground that starts at `at` and runs away from the sun for the
## shadow length of an object `height` high (a sun 55 degrees up, the daytime
## elevation; it is not rebuilt for the evening).
func _blob(chunk: Vector2i, at: Vector2, width: float, height: float, y: float, color: Color) -> void:
	shadow_blob_count += 1
	var light: Vector3 = view.sun.basis * Vector3.FORWARD
	var away := Vector2(light.x, light.z).normalized()
	var length: float = height * 0.7
	var turn := Basis(Vector3.UP, atan2(away.x, away.y))
	var centre: Vector3 = view.point(at, y) + Vector3(away.x, 0.0, away.y) * length * 0.5
	_add("blob", chunk, Transform3D(turn.scaled_local(Vector3(width, 0.004, width + length)), centre), color)

func _house(feature) -> void:
	house_count += 1
	var house := Node3D.new()
	view.static_root.add_child(house)
	house.position = view.point(feature.transform.origin)
	house.rotation.y = -feature.transform.get_rotation()
	var width := 1.75 if feature.kind == "farm" else 1.3
	var height := 2.05 if feature.kind == "townhouse" else 1.2
	var tones: Dictionary = view.HouseArt.shift(feature.kind, view.HouseArt.variant(feature.transform.origin))
	var wall: Color = (Color("e5c59d") if feature.kind != "farm" else Color("dfdbc0")) * tones.wall
	var roof_tone: Color = Color("a6664c") * tones.roof
	# Darker footprint under the walls: a cheap contact shadow without transparency.
	view.box(house, Vector3(width + 0.16, 0.03, 0.74), Vector3(0, 0.0, 0.26), view.Palette.ground(geometry.season).darkened(0.25))
	if view.fake_shadows and not view.painted_shadows:
		var origin: Vector2 = feature.transform.origin
		_blob(Vector2i(floori(origin.x / CELL / 16.0), floori(origin.y / CELL / 16.0)), origin, width * 1.1, height, -0.0065, view.Palette.ground(geometry.season).darkened(0.32))
	view.paint_walls(view.box(house, Vector3(width, height, 0.6), Vector3(0, height * 0.5, 0.26), wall))
	var door: MeshInstance3D = view.box(house, Vector3(0.25, 0.55, 0.04), Vector3(0, 0.275, 0.58), Color("80644f"))
	door.set_meta("detail_style", "wood")
	for x in [-width * 0.3, width * 0.3]:
		for row in (2 if feature.kind == "townhouse" else 1):
			view.box(house, Vector3(0.22, 0.25, 0.04), Vector3(x, 0.65 + row * 0.75, 0.58), Color("86b8c1"))
	_roof(house, width + 0.18, 0.8, height, Color("edf0e8") if geometry.season == "winter" else roof_tone)
	view.box(house, Vector3(0.18, 0.5, 0.2), Vector3(width * 0.28, height + 0.42, 0.12), Color("8a7662"))
	# The smoke starts at the top of this chimney, in the same frame as the box above.
	view.chimney_tops[feature.id] = house.transform * Vector3(width * 0.28, height + 0.67, 0.12)
	view.pack_meshes(house, view.textured_details)
	if geometry.christmas:
		# A warm string along the front eave and a small wreath above the door.
		var cord := ChristmasModels.garland(Vector3(-width * 0.5 - 0.05, height - 0.03, 0.67), Vector3(width * 0.5 + 0.05, height - 0.03, 0.67), 0.04, 7)
		view.add_christmas_decor(ChristmasModels.wreath(Vector3(0, 0.7, 0.63), 0.1, cord), house.transform)
		# A snowman beside a cottage, off its door and walls (the same spot as in 2D).
		var snowman := Christmas.snowman_spot(feature.kind)
		if snowman != Vector2.INF: view.add_snowman(Transform3D(Basis.IDENTITY, view.point(feature.transform * snowman)))
	if view.painted_shadows:
		var points := PackedVector3Array()
		for part in house.get_children():
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var vertices: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for vertex in vertices: points.append(house.transform * part.transform * vertex)
		house_shadows.append(points)

func _roof(parent: Node3D, width: float, depth: float, height: float, color: Color) -> void:
	var a := Vector3(-width * 0.5, height, 0.26 - depth * 0.5)
	var b := Vector3(width * 0.5, height, a.z)
	var c := Vector3(-width * 0.5, height, 0.26 + depth * 0.5)
	var d := Vector3(width * 0.5, height, c.z)
	var e := Vector3(0, height + 0.5, a.z)
	var f := Vector3(0, height + 0.5, c.z)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex in [a, c, f, a, f, e, e, f, d, e, d, b, a, e, b, c, d, f]: surface.add_vertex(vertex)
	surface.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = view.material(color)
	# Snow keeps a plain surface; wood and roof tiles retain the toy palette.
	if geometry.season != "winter": node.set_meta("detail_style", "roof")
	parent.add_child(node)

func _depot(feature) -> void:
	var shed := Node3D.new()
	view.static_root.add_child(shed)
	shed.position = view.point(feature.transform.origin)
	shed.rotation.y = -feature.transform.get_rotation()
	var winter: bool = geometry.season == "winter"
	var k: float = view.SCALE
	var length := 70.0
	var pad := 20.0
	var half := 38.0
	var wall := Color("e8f0ec") if winter else Color("d8c6a3")
	var roof := Color("eef2ec") if winter else Color("b8664d")
	var ridge := Color("fafcf8") if winter else Color("d28a66")
	var span := (length + pad) * k
	var middle := (pad - length) * 0.5 * k
	view.box(shed, Vector3((length + pad + 28) * k, 0.04, (half * 2 + 10) * k), Vector3(middle - 3 * k, 0.02, 0), Color("d7ded4") if winter else Color("c6bea4"))
	view.box(shed, Vector3(span, 0.02, half * 2 * k), Vector3(middle, 0.045, 0), Color("4b4943"))
	for side in [-1, 1]: view.box(shed, Vector3(span, 1.05, 3 * k), Vector3(middle, 0.525, side * (half - 1.5) * k), wall)
	view.box(shed, Vector3(3 * k, 1.05, half * 2 * k), Vector3(pad * k - 1.5 * k, 0.525, 0), wall)
	for side in [-1, 1]: view.box(shed, Vector3(14 * k, 1.05, (half - 26) * k), Vector3(-length * k + 3 * k, 0.525, side * (26 + (half - 26) * 0.5) * k), wall)
	view.box(shed, Vector3(14 * k, 0.18, 52 * k), Vector3(-length * k + 3 * k, 0.96, 0), wall)
	# Two gently sloped roof halves with a ridge along the track.
	for side in [-1, 1]:
		var half_roof: MeshInstance3D = view.box(shed, Vector3(span - 16 * k, 0.05, (half + 4) * k), Vector3(middle + 8 * k, 1.16, side * (half + 4) * 0.5 * k), roof if side < 0 else roof.darkened(0.12))
		half_roof.rotation.x = side * 0.14
	view.box(shed, Vector3(span - 12 * k, 0.07, 5 * k), Vector3(middle + 8 * k, 1.24, 0), ridge)
	view.pack_meshes(shed)
	if geometry.christmas:
		view.add_christmas_decor(ChristmasModels.garland(Vector3(middle - span * 0.4, 1.12, 0.86), Vector3(middle + span * 0.4, 1.12, 0.86), 0.05, 12), shed.transform)
	var leaves: Array = []
	for side in [-1, 1]:
		var leaf: MeshInstance3D = view.box(shed, Vector3(2 * k, 0.87, 26 * k), Vector3((-length - 2.5) * k, 0.435, side * 13 * k), Color("6d8791"))
		leaf.set_meta("home", leaf.position)
		leaf.set_meta("animated", true)
		leaf.set_meta("side", side)
		leaves.append(leaf)
	_depot_doors[feature.id] = leaves


## Slides the door leaves of every shed to the live door position.
func sync_depots(depots: Array = []) -> void:
	if _depot_doors.is_empty(): return
	for depot in (depots if not depots.is_empty() else view.source.read_depots()):
		for leaf in _depot_doors.get(depot.id, []):
			if not is_instance_valid(leaf): continue
			var wanted: Vector3 = leaf.get_meta("home") + Vector3(0, 0, leaf.get_meta("side") * 24.0 * view.SCALE * depot.barrier)
			if leaf.position != wanted: leaf.position = wanted


func _rocks(feature) -> void:
	for stone in feature.stones:
		var position: Vector2 = feature.transform * stone.center
		var chunk := Vector2i(floori(position.x / CELL / 16.0), floori(position.y / CELL / 16.0))
		var size: Vector3 = Vector3(stone.radius.x, stone.height, stone.radius.y) * view.SCALE
		var basis := Basis(Vector3.UP, -feature.transform.get_rotation()).scaled_local(size)
		_add("rock", chunk, Transform3D(basis, view.point(position, 0.01)), Color.WHITE)


## A snowman the child built: it stands in winter, melts into a puddle in spring and autumn, and leaves only
## its hat and carrot in summer. It is one shared mesh per season, placed on the ground where it was built.
func _snowman(feature) -> void:
	var season: String = geometry.season
	var standing := season == "winter"
	var mesh: Mesh = SnowmanModels.standing() if standing else (SnowmanModels.remains() if season == "summer" else SnowmanModels.melt())
	view.add_built_snowman(mesh, Transform3D(Basis.IDENTITY, view.point(feature.transform * Vector2.ZERO)), standing)


func _garden(feature) -> void:
	var art = GardenModel.Art
	var growth: Array = geometry.gardens.get(feature.id, [1.0, 1.0])
	var built: Dictionary = GardenModel.build(view,feature,geometry.season,growth)
	_garden_roots[feature.id] = built.root
	_garden_carrots[feature.id] = built.carrots
	for local in art.TREE_SITES:
		var site: Vector2 = feature.transform * local
		var chunk := Vector2i(floori(site.x/CELL/16),floori(site.y/CELL/16))
		var rng := RandomNumberGenerator.new()
		rng.seed = 731
		tree_count += 1
		_broadleaf(chunk,site,art.TREE_HEIGHT,rng,view.Palette.ground(geometry.season).darkened(0.32),art.FOLIAGE[geometry.season],art.TREE_WIDTH)
	# The bed plants get a grove of their own: a growing bed resizes them
	# without a rebuild of the whole 3D world.
	var batch := {"poses": [], "colors": PackedColorArray()}
	var beds: Array = []
	for plant in art.plants(geometry.season, growth):
		var site: Vector2 = feature.transform * Vector2(plant.at.x,plant.at.y)
		var size: Vector3 = Vector3(plant.size.x,plant.size.y,plant.size.z)*view.SCALE
		var rng := RandomNumberGenerator.new()
		rng.seed = 731
		var color := _foliage(rng,true,art.FOLIAGE[geometry.season])
		if geometry.season == "winter": color = art.SNOW
		var pose := Transform3D(Basis.IDENTITY.scaled(size),view.point(site,plant.at.z*view.SCALE))
		batch.poses.append(pose)
		batch.colors.append(_foliage_tint("shrub",pose,color))
		beds.append(plant.bed)
	var grove: Dictionary = view.model_lod.add_grove(batch,_bush_meshes(),view.material(Color.WHITE,true,true))
	_garden_groves[feature.id] = {"grove": grove, "beds": beds, "growth": growth.duplicate()}


## A growing bed changes the size of its plants and shows the ripe carrots.
func sync_gardens(gardens: Array = []) -> void:
	if _garden_groves.is_empty(): return
	for live in (gardens if not gardens.is_empty() else view.source.read_gardens()):
		var entry = _garden_groves.get(live.id)
		if entry == null: continue
		var growth: Array = live.growth
		if entry.growth == growth: continue
		_resize_bed(entry,growth)
		entry.growth = growth.duplicate()
		var carrots = _garden_carrots.get(live.id)
		if carrots == null: continue
		for bed in carrots.keys():
			carrots[bed].visible = GardenModel.Art.ripe(GardenModel.Art.bed_growth(growth,bed)) and geometry.season != "winter"


## The plants of one garden keep their place and change their size.
func _resize_bed(entry: Dictionary, growth: Array) -> void:
	var grove: Dictionary = entry.grove
	var beds: Array = entry.beds
	var changed := false
	for i in grove.entries.size():
		var bed: int = beds[i]
		var ratio: float = GardenModel.Art.growth_scale(GardenModel.Art.bed_growth(growth,bed)) / GardenModel.Art.growth_scale(GardenModel.Art.bed_growth(entry.growth,bed))
		# Growth rises every frame, but the plants change only between stages.
		if is_zero_approx(ratio) or is_equal_approx(ratio, 1.0): continue
		var pose: Transform3D = grove.entries[i].pose
		var size := pose.basis.get_scale() * ratio
		var soil := pose.origin.y - pose.basis.get_scale().y * 0.5
		grove.entries[i].pose = Transform3D(Basis.IDENTITY.scaled(size),Vector3(pose.origin.x,soil + size.y * 0.5,pose.origin.z))
		grove.entries[i].height = size.y
		changed = true
	# Rewrite only this grove, and only when its size really changed.
	if changed: view.model_lod.invalidate_grove(grove)


func _playground(feature) -> void:
	var pivots: Dictionary = PlaygroundModel.build(view, feature, geometry.season)
	if geometry.christmas:
		# A snowman beside the playground, past its fence (the same spot as in 2D).
		view.add_snowman(Transform3D(Basis.IDENTITY, view.point(feature.transform * Christmas.snowman_spot(feature.kind))))
	_playground_swings[feature.id] = pivots.swing
	_playground_carousels[feature.id] = pivots.carousel
	# The live angles are not part of the static build; the first sync applies
	# them and then skips frames whose input did not change.
	pivots.swing.set_meta("sync_swing", NAN)
	pivots.carousel.set_meta("sync_carousel", NAN)
	for local in PlaygroundModel.Art.TREE_SITES:
		var site: Vector2 = feature.transform * local
		var chunk := Vector2i(floori(site.x / CELL / 16), floori(site.y / CELL / 16))
		var rng := RandomNumberGenerator.new()
		rng.seed = 731
		tree_count += 1
		if geometry.christmas:
			# At Christmas the yard's trees are decorated spruces.
			view.add_christmas_decor(ChristmasModels.spruce(1.3, 40 + int(local.x)), Transform3D(Basis.IDENTITY, view.point(site)))
		else:
			_broadleaf(chunk, site, PlaygroundModel.Art.TREE_HEIGHT, rng, view.Palette.ground(geometry.season).darkened(0.32), PlaygroundModel.Art.FOLIAGE[geometry.season], PlaygroundModel.Art.TREE_WIDTH)


func sync_playgrounds(playgrounds: Array = []) -> void:
	if _playground_swings.is_empty(): return
	for live in (playgrounds if not playgrounds.is_empty() else view.source.read_playgrounds()):
		var pivot: Node3D = _playground_swings.get(live.id)
		if is_instance_valid(pivot) and pivot.get_meta("sync_swing", NAN) != live.angle:
			pivot.set_meta("sync_swing", live.angle)
			pivot.rotation.x = -live.angle
		var carousel: Node3D = _playground_carousels.get(live.id)
		if is_instance_valid(carousel) and carousel.get_meta("sync_carousel", NAN) != live.carousel:
			carousel.set_meta("sync_carousel", live.carousel)
			carousel.rotation.y = -live.carousel

func _parking(feature) -> void:
	var lot := Node3D.new()
	view.static_root.add_child(lot)
	lot.position = view.point(feature.transform.origin)
	lot.rotation.y = -feature.transform.get_rotation()
	var winter: bool = geometry.season == "winter"
	var k: float = view.SCALE
	# Local lot coordinates match the 2D drawing: x along the road, y (here z) toward it.
	view.box(lot, Vector3(128, 0.5, 50) * Vector3(k, 0.1, k), Vector3(0, 0.025, -1 * k), Color("d7ded4") if winter else Color("c6bea4"))
	view.box(lot, Vector3(116, 0.5, 45) * Vector3(k, 0.1, k), Vector3(0, 0.05, -1 * k), Color("aaaeb0") if winter else Color("a8a397"))
	view.box(lot, Vector3(18 * k, 0.08, 34 * k), Vector3(75 * k, 0.04, -8 * k), Color("eef2ec") if winter else Color("86ab6b"))
	view.pack_meshes(lot)
	# Stall lines and flowers are tiny from afar: they live in their own mesh and
	# vanish with the other distance details.
	var fine := Node3D.new()
	view.static_root.add_child(fine)
	for x in [-57, -19, 19, 57]: view.box(fine, Vector3(2 * k, 0.004, 40 * k), Vector3(x * k, 0.075, 0), Color("eee7d5"))
	view.box(fine, Vector3(114 * k, 0.004, 2 * k), Vector3(0, 0.075, -20 * k), Color("eee7d5"))
	var colors := [Color("e7708a"), Color("f2c14e"), Color("fff6df"), Color("b58bd6")]
	for i in 6: view.box(fine, Vector3.ONE * 0.06, Vector3((71 + (i % 2) * 8) * k, 0.11, (-18 + (i / 2) * 10) * k), colors[i % colors.size()])
	view.pack_meshes(fine)
	for packed in fine.get_children():
		fine.remove_child(packed)
		view.static_root.add_child(packed)
		packed.position = lot.position
		packed.rotation = lot.rotation
		if view.distance_details and packed is GeometryInstance3D:
			packed.visibility_range_end = view.detail_range
			packed.visibility_range_end_margin = 3.0
			packed.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			packed.set_meta("distance_detail", true)
	fine.queue_free()
	# The hedge is a row of ordinary shrubs, so it shares the three bush LODs.
	var hedge_rng := RandomNumberGenerator.new()
	hedge_rng.seed = absi(int(feature.transform.origin.x) * 19349663 ^ int(feature.transform.origin.y) * 83492791) + 17
	var hedge_chunk := Vector2i(floori(feature.transform.origin.x / CELL / 16.0), floori(feature.transform.origin.y / CELL / 16.0))
	for x in range(-62, 70, 14):
		var spot: Vector2 = feature.transform * Vector2(x, -31)
		var width := hedge_rng.randf_range(0.34, 0.4)
		var height := hedge_rng.randf_range(0.28, 0.34)
		var tint := _vary(Color("e7efe3"), hedge_rng, 0.01, 0.05, 0.06) if winter else _foliage(hedge_rng, true).darkened(0.1)
		_add("shrub", hedge_chunk, Transform3D(Basis.IDENTITY.scaled(Vector3(width, height, width)), view.point(spot, height * 0.4)), tint)
	# The corner tree is an ordinary broadleaf, so it shares the three tree LODs.
	var origin: Vector2 = feature.transform * Vector2(-77, -10)
	var chunk := Vector2i(floori(origin.x / CELL / 16.0), floori(origin.y / CELL / 16.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(int(origin.x) * 73856093 ^ int(origin.y) * 19349663) + 731
	_broadleaf(chunk, origin, 0.9, rng, view.Palette.ground(geometry.season).darkened(0.32))


func _fuel(feature) -> void:
	var winter: bool = geometry.season == "winter"
	var k: float = view.SCALE
	var Station = FuelStation
	var station := Node3D.new()
	view.static_root.add_child(station)
	station.position = view.point(feature.transform.origin)
	station.rotation.y = -feature.transform.get_rotation()
	# Local coordinates match the 2D drawing: x along the lane, y (here z) away from the road.
	view.box(station, Vector3(224 * k, 0.05, 50 * k), Vector3(20 * k, 0.025, 5 * k), Color("d7ded4") if winter else Color("c6bea4"))
	view.box(station, Vector3(176 * k, 0.05, 44 * k), Vector3(-2 * k, 0.05, 5 * k), Color("aaaeb0") if winter else Color("a8a397"))
	view.pack_meshes(station)
	# The solid parts: booth, canopy, posts and pumps in one merged mesh.
	var shell := Node3D.new()
	view.static_root.add_child(shell)
	shell.position = station.position
	shell.rotation = station.rotation
	var booth: Rect2 = Station.BOOTH
	var booth_centre := Vector3((booth.position.x + booth.size.x * 0.5) * k, 0.0, (booth.position.y + booth.size.y * 0.5) * k)
	var wall_height: float = Station.BOOTH_HEIGHT * k * 1.25
	view.paint_walls(view.box(shell, Vector3(booth.size.x * k, wall_height, booth.size.y * k), booth_centre + Vector3(0, wall_height * 0.5, 0), Color("e9dcc0")))
	_gable(shell, booth_centre + Vector3(0, wall_height, 0), Vector3((booth.size.x + 10) * k, 0.2, (booth.size.y + 10) * k), Color("edf0e8") if winter else Color("b8654f"))
	var front: float = booth.position.y * k - 0.02
	var door: MeshInstance3D = view.box(shell, Vector3(9 * k, 14 * k, 0.04), Vector3((booth.position.x + 10.5) * k, 7 * k, front), Color("80644f"))
	door.set_meta("detail_style", "wood")
	view.box(shell, Vector3(18 * k, 9 * k, 0.04), Vector3((booth.position.x + 30) * k, 11.5 * k, front), Color("86b8c1"))
	var canopy: Rect2 = Station.CANOPY
	var canopy_centre := Vector3((canopy.position.x + canopy.size.x * 0.5) * k, 0.0, (canopy.position.y + canopy.size.y * 0.5) * k)
	var canopy_height: float = Station.CANOPY_HEIGHT * k * 1.2
	view.box(shell, Vector3(canopy.size.x * k, 0.08, canopy.size.y * k), canopy_centre + Vector3(0, canopy_height, 0), Color("c0624f"))
	view.box(shell, Vector3(canopy.size.x * k, 0.03, canopy.size.y * k), canopy_centre + Vector3(0, canopy_height + 0.055, 0), Color("f0f3eb") if winter else Color("d6cdb4"))
	for corner in [Vector2(canopy.position.x + 4, canopy.position.y + 4), Vector2(canopy.end.x - 4, canopy.position.y + 4), Vector2(canopy.position.x + 4, canopy.end.y - 4), Vector2(canopy.end.x - 4, canopy.end.y - 4)]:
		view.box(shell, Vector3(0.05, canopy_height, 0.05), Vector3(corner.x * k, canopy_height * 0.5, corner.y * k), Color("b29870"))
	for slot in Station.STALL_COUNT:
		var x: float = Station.STALL_X[slot] * k
		view.box(shell, Vector3(0.17, 0.34, 0.13), Vector3(x, 0.17, 15 * k), Color("f0f3eb") if winter else Color("dfe4dc"))
	view.pack_meshes(shell, view.textured_details)
	# Small details vanish with the other distance details.
	var fine := Node3D.new()
	view.static_root.add_child(fine)
	for slot in Station.STALL_COUNT:
		var x: float = Station.STALL_X[slot] * k
		view.box(fine, Vector3(0.1, 0.1, 0.02), Vector3(x, 0.25, 15 * k - 0.075), Color("48676d"))
		view.box(fine, Vector3(0.1, 0.04, 0.02), Vector3(x, 0.15, 15 * k - 0.075), Color("c0624f") if slot == 0 else Color("7fa06a"))
	# The shop assistant behind the glass.
	view.box(fine, Vector3(0.07, 0.07, 0.03), Vector3((booth.position.x + 30) * k, 0.27, front + 0.04), Color("c0624f"))
	view.box(fine, Vector3(0.05, 0.05, 0.03), Vector3((booth.position.x + 30) * k, 0.33, front + 0.04), Color("e8b996"))
	view.pack_meshes(fine)
	for packed in fine.get_children():
		fine.remove_child(packed)
		view.static_root.add_child(packed)
		packed.position = station.position
		packed.rotation = station.rotation
		if view.distance_details and packed is GeometryInstance3D:
			packed.visibility_range_end = view.detail_range
			packed.visibility_range_end_margin = 3.0
			packed.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			packed.set_meta("distance_detail", true)
	fine.queue_free()
	var origin: Vector2 = feature.transform.origin
	var own_chunk := Vector2i(floori(origin.x / CELL / 16.0), floori(origin.y / CELL / 16.0))
	if view.fake_shadows and not view.painted_shadows:
		var dark: Color = view.Palette.ground(geometry.season).darkened(0.32)
		_blob(own_chunk, feature.transform * (booth.position + booth.size * 0.5), booth.size.x * k * 1.1, 0.5, -0.0065, dark)
		_blob(own_chunk, feature.transform * (canopy.position + canopy.size * 0.5), canopy.size.x * k, 0.55, -0.0065, dark)
	if view.painted_shadows:
		var points := PackedVector3Array()
		for part in shell.get_children():
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var vertices: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for vertex in vertices: points.append(shell.transform * part.transform * vertex)
		house_shadows.append(points)
	# The hedge behind the pumps is a row of ordinary shrubs, so it shares the three bush LODs.
	var hedge_rng := RandomNumberGenerator.new()
	hedge_rng.seed = absi(int(origin.x) * 19349663 ^ int(origin.y) * 83492791) + 29
	var hedge_color: Color = Station.HEDGE[geometry.season][0]
	for x in range(-82, 76, 14):
		var spot: Vector2 = feature.transform * Vector2(x, 42)
		var width := hedge_rng.randf_range(0.34, 0.4)
		var height := hedge_rng.randf_range(0.28, 0.34)
		var tint := _foliage(hedge_rng, true, hedge_color)
		_add("shrub", own_chunk, Transform3D(Basis.IDENTITY.scaled(Vector3(width, height, width)), view.point(spot, height * 0.4)), tint)
	var tree_at: Vector2 = feature.transform * Vector2(-96, 40)
	var tree_chunk := Vector2i(floori(tree_at.x / CELL / 16.0), floori(tree_at.y / CELL / 16.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(int(tree_at.x) * 73856093 ^ int(tree_at.y) * 19349663) + 733
	_broadleaf(tree_chunk, tree_at, 0.9, rng, view.Palette.ground(geometry.season).darkened(0.32), Station.CROWN[geometry.season][0])


## A low gable roof over a booth: the ridge runs along x.
func _gable(parent: Node3D, centre: Vector3, size: Vector3, color: Color) -> void:
	var half := size * 0.5
	var a := centre + Vector3(-half.x, 0, -half.z)
	var b := centre + Vector3(half.x, 0, -half.z)
	var c := centre + Vector3(-half.x, 0, half.z)
	var d := centre + Vector3(half.x, 0, half.z)
	var e := centre + Vector3(-half.x, size.y, 0)
	var f := centre + Vector3(half.x, size.y, 0)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex in [a, c, e, b, f, d, a, f, b, a, e, f, c, d, f, c, f, e]: surface.add_vertex(vertex)
	surface.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = view.material(color)
	if geometry.season != "winter": node.set_meta("detail_style", "roof")
	parent.add_child(node)


func _bus_terminal(feature) -> void:
	var winter: bool = geometry.season == "winter"
	var rim := Color("dce3d8") if winter else Color("c6bea4")
	var asphalt := Color("858c88")  # Same continuous pavement as the incoming 3D road.
	var grass := Color("e3eadf") if winter else (Color("c4d99c") if geometry.season == "spring" else (Color("c9ce90") if geometry.season == "autumn" else Color("b1ca8c")))
	_terminal_ground(feature.transform, TerminalArt.outer(), asphalt, 0.02)
	_terminal_ground(feature.transform, TerminalArt.island(), grass, 0.027)
	var island_edge := TerminalArt.island()
	island_edge.append(island_edge[0])
	for path in [TerminalArt.outer(), island_edge]:
		var line := PackedVector2Array()
		for p in path: line.append(feature.transform * p)
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		view._strip(surface, line, 2.5 * view.SCALE, 0.035)
		view._surface(surface, rim)
	_bus_stop({"transform": feature.transform * TerminalArt.STOP, "flag": feature.flag})
	var site: Vector2 = feature.transform * TerminalArt.CENTER
	tree_count += 1
	var chunk := Vector2i(floori(site.x / CELL / 16), floori(site.y / CELL / 16))
	var rng := RandomNumberGenerator.new()
	rng.seed = 731
	if geometry.christmas:
		# The island's tree is a decorated spruce at Christmas.
		view.add_christmas_decor(ChristmasModels.spruce(1.5, 31), Transform3D(Basis.IDENTITY, view.point(site)))
	else:
		_broadleaf(chunk, site, 1.35, rng, view.Palette.ground(geometry.season).darkened(0.32), TerminalArt.FOLIAGE[geometry.season])
	# Lane dashes disappear with the existing small scenery details.
	var fine := Node3D.new()
	view.static_root.add_child(fine)
	fine.position = view.point(feature.transform.origin)
	fine.rotation.y = -feature.transform.get_rotation()
	for x in [-30, -5, 20]: view.box(fine, Vector3(12 * view.SCALE, 0.004, 2 * view.SCALE), Vector3((x + 6) * view.SCALE, 0.04, 0), Color("eee7d5"))
	view.pack_meshes(fine)
	for node in fine.get_children():
		if node is GeometryInstance3D:
			node.visibility_range_end = view.detail_range
			node.visibility_range_end_margin = 3
			node.set_meta("distance_detail", true)


func _terminal_ground(frame: Transform2D, polygon: PackedVector2Array, color: Color, height: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices := Geometry2D.triangulate_polygon(polygon)
	for i in range(0, indices.size(), 3):
		for j in [0, 1, 2]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(view.point(frame * polygon[indices[i + j]], height))
	view._surface(surface, color)


func _bus_stop(feature) -> void:
	var stop := Node3D.new()
	view.static_root.add_child(stop)
	stop.position = view.point(feature.transform.origin)
	stop.rotation.y = -feature.transform.get_rotation()
	view.box(stop, Vector3(1.35, 0.08, 0.75), Vector3(0, 0.04, 0), Color("e0e7dc") if geometry.season == "winter" else Color("d6c8a5"))
	for x in [-0.55, 0.55]: view.box(stop, Vector3(0.06, 1.25, 0.06), Vector3(x, 0.65, -0.22), Color("768e87"))
	view.box(stop, Vector3(1.4, 0.08, 0.8), Vector3(0, 1.3, 0), Color("edf0e8") if geometry.season == "winter" else Color("779eaa"))
	view.box(stop, Vector3(0.86, 0.08, 0.16), Vector3(-0.08, 0.4, 0.25), Color("edf0e8") if geometry.season == "winter" else Color("ab8056"))
	for x in [-0.46, 0.18]: view.box(stop, Vector3(0.05, 0.32, 0.06), Vector3(x, 0.23, 0.25), Color("796b52"))
	view.box(stop, Vector3(0.045, 1.05, 0.045), Vector3(0.74, 0.55, 0), Color("7b7667"))
	view.box(stop, Vector3(0.3, 0.27, 0.045), Vector3(0.74, 1.08, 0), Color("447d9d"))
	if feature.get("flag") != null and feature.flag >= 0:
		view.box(stop, Vector3(0.04, 0.5, 0.04), Vector3(-0.62, 1.59, -0.3), Color("66594b"))
		view.box(stop, Vector3(0.3, 0.18, 0.03), Vector3(-0.47, 1.76, -0.3), StationFlags.color(feature.flag))
	view.pack_meshes(stop)
