extends Node2D
## Sparse terrain, shared seasonal atlas, and cached decoration clearings.
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const Art := preload("res://scripts/landscape_art.gd")
const Railside := preload("res://scripts/railside.gd")
const RailsideBuilder := preload("res://scripts/railside_builder.gd")
const CELL := 48.0
const BRUSH_RADIUS := 82.0
const MAX_CELLS := 100000
const KINDS := ["forest", "field", "meadow"]
const BUCKET := 128.0
const INDEX_MARGIN := 80.0
const CHUNK_CELLS := 8
const PREPARE_USEC := 1500
var world
var model := preload("res://scripts/world_state.gd").new()
var generated: bool:
	get: return model.generated_ground
	set(value): model.generated_ground = value
var _decor_cache: Dictionary = {}
var _chunks: Dictionary = {}
var _pending: Dictionary = {}
var _wanted := Rect2i()
var _visible := Rect2i()
# CPU preparation telemetry, read only by the synthetic benchmark.
var prepare_usec_max := 0
var prepared_cells := 0
var cells: Dictionary:
	get: return model.landscape_cells
	set(value):
		model.landscape_cells = value
		_decor_cache.clear()
		_redraw_chunks()
		queue_redraw()
var _palette: Array[Color] = []
var _atlas: SubViewport
var _art: Node2D
var _texture: Texture2D
var _sources: Array[Rect2] = []
var _index_dirty := true
var _rail_buckets: Dictionary = {}
var _segments := PackedVector2Array()
var _areas: Array = []
var _clearance_shapes: Dictionary = {}
## Set once a full capture exists; the quick road-preview update compares against it.
var _clearance_captured := false
## Pebbles, grass and flowers along the tracks (see Railside), by 256-unit cell.
var _railside_items: Dictionary = {}
var _railside_dirty := true
var _railside_key := ""
## The list being made in slices after an edit (the old one stays on screen until it is done).
var _railside_builder = null
const RAILSIDE_USEC := 2000


func _ready() -> void:
	# In the world the state is shared; a detached node in a unit test keeps its own.
	if world != null: assert(model == world.world_state)
	var atlas_material := CanvasItemMaterial.new()
	atlas_material.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = atlas_material
	_atlas = SubViewport.new()
	_atlas.size = Vector2i(1280, 960)
	_atlas.world_2d = World2D.new()
	_atlas.transparent_bg = true
	_atlas.disable_3d = true
	_atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_atlas)
	_art = Art.new()
	_art.scale = Vector2.ONE * Art.RASTER_SCALE
	_atlas.add_child(_art)
	_texture = _atlas.get_texture()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	for slot in 46: _sources.append(Art.source(slot))
	# Decoration work runs between renders, including when simulation is paused.
	RenderingServer.frame_post_draw.connect(_prepare_pending)


func invalidate_clearance() -> void:
	var shapes := _capture_clearance_shapes()
	var changed: Array[Rect2] = []
	for key in shapes:
		if not _clearance_shapes.has(key) or shapes[key] != _clearance_shapes[key]:
			changed.append(shapes[key].bounds.grow(INDEX_MARGIN))
			if _clearance_shapes.has(key): changed.append(_clearance_shapes[key].bounds.grow(INDEX_MARGIN))
	for key in _clearance_shapes:
		if not shapes.has(key): changed.append(_clearance_shapes[key].bounds.grow(INDEX_MARGIN))
	_clearance_shapes = shapes
	_clearance_captured = true
	if changed.is_empty(): return
	_index_dirty = true
	_railside_dirty = true
	_forget_decor(changed)


## A road stroke being drawn changes only the preview itself, and the crossings whose flags
## the road rebuild sets. Rails, stations and features keep their index and railside, so only
## the decorations near those shapes are dropped. Anything else that changed (committed roads
## included) takes the full capture.
func invalidate_road_preview() -> void:
	if not _clearance_captured or not _committed_roads_match():
		invalidate_clearance()
		return
	var shapes := _capture_volatile_shapes()
	var previous: Dictionary = {}
	for key in _clearance_shapes.keys():
		if _is_volatile_key(key):
			previous[key] = _clearance_shapes[key]
			_clearance_shapes.erase(key)
	var changed: Array[Rect2] = []
	for key in previous:
		if not shapes.has(key) or shapes[key] != previous[key]: changed.append(previous[key].bounds.grow(INDEX_MARGIN))
	for key in shapes:
		if not previous.has(key) or shapes[key] != previous[key]: changed.append(shapes[key].bounds.grow(INDEX_MARGIN))
	_clearance_shapes.merge(shapes)
	_forget_decor(changed)


## The shapes that a road rebuild can change: the preview strokes and the manual crossings.
func _capture_volatile_shapes() -> Dictionary:
	var shapes: Dictionary = {}
	if world._roads.preview_valid:
		for i in world._roads.preview.size(): _remember_shape(shapes, "road_preview" + str(i), world._roads.preview[i])
	for feature in world._features:
		if feature.kind == "crossing" and (not feature.road_connected or feature.preview) and not feature.crossing_suppressed and feature.attached_track != null:
			_remember_shape(shapes, "crossing" + str(feature.get_instance_id()), feature.crossing_road_points())
	return shapes


static func _is_volatile_key(key: String) -> bool:
	return key.begins_with("road_preview") or key.begins_with("crossing")


## Whether the committed roads are still the ones in the last full capture.
func _committed_roads_match() -> bool:
	var roads: Array = world._roads.paths
	for i in roads.size():
		var captured = _clearance_shapes.get("road" + str(i))
		if captured == null or captured.points != roads[i]: return false
	return not _clearance_shapes.has("road" + str(roads.size()))


## Drops the cached decorations that the changed areas touch and redraws the chunks they cross.
func _forget_decor(changed: Array[Rect2]) -> void:
	if changed.is_empty(): return
	# Wholesale world replacement remains cheap; small edits preserve distant cells.
	if changed.size() > 16: _decor_cache.clear()
	else:
		for cell in _decor_cache.keys():
			var center := (Vector2(cell) + Vector2.ONE * 0.5) * CELL
			if changed.any(func(area): return area.has_point(center)): _decor_cache.erase(cell)
	for coord in _chunks:
		var bounds := Rect2(Vector2(coord) * CELL * CHUNK_CELLS, Vector2.ONE * CELL * CHUNK_CELLS)
		if changed.size() > 16 or changed.any(func(area): return area.intersects(bounds)):
			_pending[coord] = 0
			_chunks[coord][1].queue_redraw()
	queue_redraw()


func _capture_clearance_shapes() -> Dictionary:
	var shapes: Dictionary = {}
	for track in world._tracks:
		if track.curve != null: _remember_shape(shapes, "track" + str(track.get_instance_id()), track.curve.get_baked_points(), track.global_transform)
	for i in world._roads.paths.size(): _remember_shape(shapes, "road" + str(i), world._roads.paths[i])
	if world._roads.preview_valid:
		for i in world._roads.preview.size(): _remember_shape(shapes, "road_preview" + str(i), world._roads.preview[i])
	if world._walkways != null:
		for i in world._walkways.paths.size(): _remember_shape(shapes, "walkway" + str(i), world._walkways.paths[i])
	for i in world._streams.paths.size(): _remember_shape(shapes, "stream" + str(i), world._streams.paths[i])
	for i in world._streams.lakes.size(): _remember_shape(shapes, "lake" + str(i), world._streams.lakes[i])
	if world._streams.preview_valid: _remember_shape(shapes, "water_preview", world._streams.preview)
	for station in world._all_stations(): _remember_area(shapes, "station" + str(station.get_instance_id()), station, station.bounds_rect())
	for feature in world._features:
		if feature.kind in FeatureKinds.LANDSCAPE_BUILDINGS: _remember_area(shapes, "bus_stop" + str(feature.get_instance_id()), feature, feature.BOUNDS)
		if feature.kind == "rocks": _remember_area(shapes, "rocks" + str(feature.get_instance_id()), feature, feature.placement_footprint())
		if feature.is_house(): _remember_area(shapes, "house" + str(feature.get_instance_id()), feature, feature.HouseArt.bounds(feature.kind))
		elif feature.kind == "bridge" and feature.draw_legacy_water: _remember_shape(shapes, "bridge" + str(feature.get_instance_id()), feature.bridge_water_points(), feature.global_transform)
		elif feature.kind == "crossing" and (not feature.road_connected or feature.preview) and not feature.crossing_suppressed and feature.attached_track != null:
			_remember_shape(shapes, "crossing" + str(feature.get_instance_id()), feature.crossing_road_points())
	return shapes


func _remember_area(shapes: Dictionary, key: String, node: Node2D, bounds: Rect2) -> void:
	_remember_shape(shapes, key, PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]), node.global_transform)


func _remember_shape(shapes: Dictionary, key: String, points: PackedVector2Array, pose := Transform2D.IDENTITY) -> void:
	if points.is_empty(): return
	if _clearance_shapes.has(key) and _clearance_shapes[key].points == points and _clearance_shapes[key].pose == pose:
		shapes[key] = _clearance_shapes[key]
		return
	var bounds := Rect2(pose * points[0], Vector2.ZERO)
	for point in points: bounds = bounds.expand(pose * point)
	shapes[key] = {"points": points, "pose": pose, "bounds": bounds}


func paint_segment(start: Vector2, end: Vector2, kind: String) -> void:
	var dirty: Dictionary = {}
	var steps := maxi(1, ceili(start.distance_to(end) / (CELL * 0.4)))
	for i in steps + 1:
		var point := start.lerp(end, float(i) / steps)
		var low := Vector2i(((point - Vector2.ONE * BRUSH_RADIUS) / CELL).floor())
		var high := Vector2i(((point + Vector2.ONE * BRUSH_RADIUS) / CELL).floor())
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var cell := Vector2i(x, y)
				if (Vector2(cell) * CELL + Vector2.ONE * CELL * 0.5).distance_to(point) > BRUSH_RADIUS: continue
				if kind == "meadow": cells.erase(cell)
				elif cells.has(cell) or cells.size() < MAX_CELLS: cells[cell] = kind
				_decor_cache.erase(cell)
				for neighbor in [cell, cell + Vector2i.LEFT, cell + Vector2i.RIGHT, cell + Vector2i.UP, cell + Vector2i.DOWN]:
					dirty[Vector2i(floori(neighbor.x / float(CHUNK_CELLS)), floori(neighbor.y / float(CHUNK_CELLS)))] = true
	for chunk in dirty:
		if _chunks.has(chunk):
			for node in _chunks[chunk]: node.queue_redraw()
			_pending[chunk] = 0
	queue_redraw()


func _build_clearance_index() -> void:
	_index_dirty = false
	_rail_buckets.clear()
	_segments.clear()
	_areas.clear()
	for track in world._tracks:
		if track.curve == null: continue
		var points: PackedVector2Array = track.curve.get_baked_points()
		for i in range(1, points.size()):
			var a: Vector2 = track.to_global(points[i - 1])
			var b: Vector2 = track.to_global(points[i])
			var id := _segments.size()
			_segments.append(a)
			_segments.append(b)
			var area := Rect2(a, b - a).abs().grow(INDEX_MARGIN)
			var low := Vector2i((area.position / BUCKET).floor())
			var high := Vector2i((area.end / BUCKET).floor())
			for y in range(low.y, high.y + 1):
				for x in range(low.x, high.x + 1):
					var key := Vector2i(x, y)
					if not _rail_buckets.has(key): _rail_buckets[key] = PackedInt32Array()
					_rail_buckets[key].append(id)
	for station in world._all_stations():
		_areas.append({"inverse": station.global_transform.affine_inverse(), "bounds": station.bounds_rect()})
	for feature in world._features:
		if feature.kind == "lamp" or feature.kind == "snowman": _areas.append({"inverse": feature.global_transform.affine_inverse(), "bounds": feature.FOOT.grow(6)})
		if feature.kind in FeatureKinds.LANDSCAPE_BUILDINGS: _areas.append({"inverse": feature.global_transform.affine_inverse(), "bounds": feature.BOUNDS})
		if feature.kind == "rocks": _areas.append({"inverse": feature.global_transform.affine_inverse(), "bounds": feature.placement_footprint()})
		if feature.is_house(): _areas.append({"inverse": feature.global_transform.affine_inverse(), "bounds": feature.HouseArt.bounds(feature.kind)})


## Conservative broad phase for `near_rail` over a rectangle: false means no
## sample point inside `rect` can be near a rail at `clearance` (segments are
## registered in every bucket their grown bounds touch, and a point's own
## bucket is among the rectangle's cells), so per-point queries there would
## all answer false. True is only a maybe; `near_rail` still decides.
func rail_near_rect(rect: Rect2, clearance: float) -> bool:
	if clearance > INDEX_MARGIN: return true
	if _index_dirty: _build_clearance_index()
	var low := Vector2i((rect.position / BUCKET).floor())
	var high := Vector2i((rect.end / BUCKET).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			if _rail_buckets.has(Vector2i(x, y)): return true
	return false


## Whether a rail comes within `clearance` of the segment `a`-`b` (with a little to
## spare): false means `near_rail` answers false at every point of it.
func rail_near_segment(a: Vector2, b: Vector2, clearance: float) -> bool:
	if clearance > INDEX_MARGIN: return true
	if _index_dirty: _build_clearance_index()
	var low := Vector2i((a.min(b) / BUCKET).floor())
	var high := Vector2i((a.max(b) / BUCKET).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for id in _rail_buckets.get(Vector2i(x, y), PackedInt32Array()):
				var ends := Geometry2D.get_closest_points_between_segments(a, b, _segments[id], _segments[id + 1])
				if ends[0].distance_to(ends[1]) <= clearance + 0.5: return true
	return false


func near_rail(point: Vector2, clearance: float) -> bool:
	if _index_dirty: _build_clearance_index()
	var segments: PackedInt32Array = _rail_buckets.get(Vector2i((point / BUCKET).floor()), PackedInt32Array())
	if clearance > INDEX_MARGIN: segments = PackedInt32Array(range(0, _segments.size(), 2))
	var clearance_sq := clearance * clearance
	for id in segments:
		if Geometry2D.get_closest_point_to_segment(point, _segments[id], _segments[id + 1]).distance_squared_to(point) < clearance_sq: return true
	return false


func decoration_clear(point: Vector2, radius: float) -> bool:
	if _index_dirty: _build_clearance_index()
	if world._streams.near_water(point, radius + 8): return false
	if world._roads.near_road(point, radius + 8): return false
	if world._walkways != null and world._walkways.near_walkway(point, radius + 8): return false
	if near_rail(point, world.Track.BED_HALF + radius + 8): return false
	for area in _areas:
		if area.bounds.grow(radius + 8).has_point(area.inverse * point): return false
	return true


func _decorations(cell: Vector2i, kind: String) -> Array:
	if _decor_cache.has(cell) and _decor_cache[cell].kind == kind: return _decor_cache[cell].items
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(cell.x, cell.y, 731))
	var origin := Vector2(cell) * CELL
	var items: Array = []
	if kind == "forest":
		var point := origin + Vector2(rng.randf_range(14, 34), rng.randf_range(20, 37))
		if decoration_clear(point, 27):
			# The same slow waves as 3D make conifer groves, rather than a checkerboard.
			var conifer_chance := clampf(0.3 + sin(cell.x * 0.31) * cos(cell.y * 0.27) * 0.55, 0.05, 0.85)
			var roll := rng.randf()
			var slot := 36 + rng.randi_range(0, 2) if roll < conifer_chance else (39 if roll > 0.9 else 32 + rng.randi_range(0, 3))
			items.append([slot, point - Vector2(24, 40)])
	else:
		# Every ear is within 22 units of this centre; a clear enlarged probe
		# avoids nine exact obstacle queries in an entirely open field cell.
		var whole_cell_clear := decoration_clear(origin + Vector2.ONE * CELL * 0.5, 34)
		for row in 3:
			for column in 3:
				var point := origin + Vector2(9 + column * 15, 11 + row * 14)
				if whole_cell_clear or decoration_clear(point, 12): items.append([40, point - Vector2(5, 13)])
	_decor_cache[cell] = {"kind": kind, "items": items}
	return items


## The railside decorations of the cells in view. They lie on the meadow below the tracks, so
## a track's bed covers whatever reaches under it. Far out only the grass and flowers show.
func _draw_railside(first: Vector2i, last: Vector2i, view: Rect2) -> void:
	var key := "%d:%s" % [Railside.style, world._season]
	if _railside_dirty or key != _railside_key:
		_start_railside()
	var near := view.size.x < 2600.0
	var pebbles := BatchCanvas.new(self)
	var dots := BatchCanvas.new(self)
	var sprites: Array = []
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for item in _railside_items.get(Vector2i(x, y), []):
				var at: Vector2 = item[Railside.AT]
				match item[Railside.KIND]:
					Railside.PEBBLE:
						if not near: continue
						var radius: float = item[Railside.SIZE]
						pebbles.draw_set_transform(at, item[Railside.ANGLE], Vector2(1.0, 0.72))
						pebbles.draw_circle(Vector2.ZERO, radius, item[Railside.COLOUR])
						pebbles.draw_circle(Vector2(-radius * 0.25, -radius * 0.25), radius * 0.45, item[Railside.COLOUR].lightened(0.12))
					Railside.TUFT:
						sprites.append(item)
					Railside.FLOWER:
						var pick: int = int(item[Railside.EXTRA])
						if pick == 2 or pick == 3:
							dots.draw_circle(at, item[Railside.SIZE] * 1.7, item[Railside.COLOUR])
						else:
							sprites.append(item)
	pebbles.finish()
	for item in sprites:
		var at: Vector2 = item[Railside.AT]
		if item[Railside.KIND] == Railside.TUFT:
			var scale: float = item[Railside.SIZE]
			var source: Rect2 = _sources[41]
			var size := source.size / Art.RASTER_SCALE * scale
			var dry: float = item[Railside.EXTRA]
			draw_texture_rect_region(_texture, Rect2(at - Vector2(size.x * 0.5, size.y), size), source, Color(1.0 + 0.1 * dry, 1.0 - 0.02 * dry, 1.0 - 0.28 * dry))
		else:
			var pick: int = int(item[Railside.EXTRA])
			_sprite(44 if world._season == "winter" else (42 if pick == 0 else 43), at - Vector2(8, 8))
	dots.finish()


## Starts a new list of railside decorations from the current geometry. The list is installed
## by _finish_railside only after the slices finish, so the map never shows a partial list.
func _start_railside() -> void:
	_railside_dirty = false
	_railside_key = "%d:%s" % [Railside.style, world._season]
	_railside_builder = RailsideBuilder.for_geometry(model.read_geometry(), world._season)


## The whole list at once (tests and tools); in play the builder runs in slices.
func _build_railside() -> void:
	_railside_builder = RailsideBuilder.for_geometry(model.read_geometry(), world._season)
	_railside_builder.run()
	_finish_railside()


func _finish_railside() -> void:
	_railside_items.clear()
	for item in _railside_builder.items:
		var cell := Vector2i((item[Railside.AT] / 256.0).floor())
		if not _railside_items.has(cell): _railside_items[cell] = []
		_railside_items[cell].append(item)
	_railside_builder = null
	queue_redraw()


func _sprite(slot: int, position: Vector2, canvas: CanvasItem = self) -> void:
	var source: Rect2 = _sources[slot]
	canvas.draw_texture_rect_region(_texture, Rect2(position, source.size / Art.RASTER_SCALE), source)


func _draw() -> void:
	if _atlas == null: return
	var view: Rect2 = world._visible_world_rect().grow(64)
	_palette = world.Appearance.palette(world._season)
	if _art.season != world._season:
		_art.season = world._season
		_art._palette = _palette
		_art.queue_redraw()
		_atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
	draw_rect(view, _palette[0])
	var first := Vector2i((view.position / 256.0).floor())
	var last := Vector2i((view.end / 256.0).floor())
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1): _draw_meadow_cell(Vector2i(x, y))
	if Railside.enabled(): _draw_railside(first, last, view)
	_sync_chunks(view)
	if _decor_cache.size() > 8192:
		for cell in _decor_cache.keys():
			if not view.grow(CELL * CHUNK_CELLS).has_point(Vector2(cell) * CELL): _decor_cache.erase(cell)


func _redraw_chunks() -> void:
	for coord in _chunks:
		for node in _chunks[coord]: node.queue_redraw()
		_pending[coord] = 0


func _sync_chunks(view: Rect2) -> void:
	var span := CELL * CHUNK_CELLS
	var first := Vector2i((view.position / span).floor())
	var last := Vector2i((view.end / span).floor())
	_visible = Rect2i(first, last - first + Vector2i.ONE)
	_wanted = _visible.grow(1)
	for coord in _chunks.keys():
		for node in _chunks[coord]: node.visible = _visible.has_point(coord)
		if _chunks.size() > 96 and not _wanted.has_point(coord):
			for node in _chunks[coord]: node.queue_free()
			_chunks.erase(coord)
			_pending.erase(coord)
	for y in range(_wanted.position.y, _wanted.end.y):
		for x in range(_wanted.position.x, _wanted.end.x):
			var coord := Vector2i(x, y)
			if _chunks.has(coord): continue
			var pair: Array[Node2D] = []
			for details in [false, true]:
				var chunk := TerrainChunk.new()
				chunk.landscape = self
				chunk.coord = coord
				chunk.details = details
				chunk.z_index = 1 if details else 0
				chunk.use_parent_material = true
				chunk.visible = _visible.has_point(coord)
				add_child(chunk)
				pair.append(chunk)
			_chunks[coord] = pair
			_pending[coord] = 0


func _prepare_pending() -> void:
	if _railside_builder != null and is_visible_in_tree() and _railside_builder.run(RAILSIDE_USEC): _finish_railside()
	if _pending.is_empty() or not is_visible_in_tree(): return
	var start := Time.get_ticks_usec()
	var deadline := start + PREPARE_USEC
	var center := Vector2(_visible.get_center())
	while Time.get_ticks_usec() < deadline:
		var chosen := Vector2i.ZERO
		var best := INF
		for coord in _pending:
			if not _wanted.has_point(coord): continue
			var distance := Vector2(coord).distance_squared_to(center) + (0.0 if _visible.has_point(coord) else 1000000.0)
			if distance < best:
				best = distance
				chosen = coord
		if best == INF: break
		var cursor: int = _pending[chosen]
		while cursor < CHUNK_CELLS * CHUNK_CELLS and Time.get_ticks_usec() < deadline:
			var cell := chosen * CHUNK_CELLS + Vector2i(cursor % CHUNK_CELLS, cursor / CHUNK_CELLS)
			if cells.has(cell) and not _decor_cache.has(cell):
				_decorations(cell, cells[cell])
				prepared_cells += 1
			cursor += 1
		_chunks[chosen][1].queue_redraw()
		if cursor == CHUNK_CELLS * CHUNK_CELLS: _pending.erase(chosen)
		else: _pending[chosen] = cursor
	prepare_usec_max = maxi(prepare_usec_max, Time.get_ticks_usec() - start)


func preparation_pending(visible_only := false) -> bool:
	for coord in _pending:
		if (_visible if visible_only else _wanted).has_point(coord): return true
	return false


## Christmas: about one conifer in five of the forest wears decorations; the cell decides which,
## so the grove keeps its look when it is drawn again.
func _decor_slot(slot: int, cell: Vector2i) -> int:
	if slot < 36 or slot > 38 or not world.christmas_active(): return slot
	return 45 if posmod(hash(Vector3i(cell.x, cell.y, 1225)), 100) < 22 else slot


func _draw_chunk(canvas: CanvasItem, coord: Vector2i, details: bool) -> void:
	var first := coord * CHUNK_CELLS
	for y in range(first.y, first.y + CHUNK_CELLS):
		for x in range(first.x, first.x + CHUNK_CELLS):
			var cell := Vector2i(x, y)
			if not cells.has(cell): continue
			if details:
				if _decor_cache.has(cell):
					for item in _decor_cache[cell].items: _sprite(_decor_slot(item[0], cell), item[1], canvas)
				continue
			var corner_mask := 0
			for corner in 4:
				var dx := -1 if corner in [0, 3] else 1
				var dy := -1 if corner in [0, 1] else 1
				if cells.get(cell + Vector2i(dx, 0)) != cells[cell] and cells.get(cell + Vector2i(0, dy)) != cells[cell]: corner_mask |= 1 << corner
			_sprite(corner_mask + (0 if cells[cell] == "forest" else 16), Vector2(cell) * CELL, canvas)


func _draw_meadow_cell(cell: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(cell.x, cell.y, 20261106))
	var origin := Vector2(cell) * 256.0
	for i in 7:
		var point := origin + Vector2(rng.randf(), rng.randf()) * 256.0
		_sprite(41, point - Vector2(6, 13))
	var flower := origin + Vector2(rng.randf(), rng.randf()) * 256.0
	var slot := 42 if rng.randf() < 0.6 else 43
	_sprite(44 if world._season == "winter" else slot, flower - Vector2(8, 8))


class TerrainChunk extends Node2D:
	var landscape: Node2D
	var coord := Vector2i.ZERO
	var details := false

	func _draw() -> void:
		landscape._draw_chunk(self, coord, details)
