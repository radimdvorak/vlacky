extends RefCounted
## Static silhouettes projected onto flat ground. No per-frame baking or screen texture.
const REGION := 8.0
const PIXELS := 128
const SIDE := PIXELS + 2  # Matching one-texel gutters keep region edges continuous.
## Stable spatial page size in tiles (8 x 8 = 64 m x 64 m, max 1040 x 1040 L8).
## Keeps edits local (only the affected page re-uploads) and frustum culling tight.
const PAGE_CELLS := 8
const SHADER := preload("res://scripts/view3d/ground_shadows.gdshader")
const Weather := preload("res://scripts/weather.gd")
const KINDS := ["crown", "cone", "trunk", "shrub", "ball"]
var cache := {}
var hits := 0
var misses := 0
## Spatial atlas page cache: [dusk, page_coord] -> {signature, texture, mesh, material, packed_tiles}.
var _page_cache := {}
var page_hits := 0
var page_misses := 0
## Projected scenery batches reused by the last build.
var batch_hits := 0
var batch_misses := 0
var nodes: Array[MeshInstance3D] = []
## Only the number of silhouettes is exposed; the masks come from the batch cache.
var shapes: Array[PackedVector3Array] = []
## [kind, chunk] -> projection for the day and evening, valid while the mesh and poses match.
var _batch_cache := {}
## The same projection for the houses, valid while their world-space shapes match.
var _house_cache := {}
## Mesh instance -> its local vertices with the duplicated box and seam corners removed.
var _vertex_cache := {}
var _next_rev := 0
## A cache clear during an awaited build makes that build stop before filling it again.
var _generation := 0
## Every build start supersedes the previous one; a superseded background build stops
## without touching the tiles of the newer build.
var _serial := 0
## Both mask sets (high by day, low at dawn/dusk/night) are built once
## and kept; switching only restyles visibility (review P2). II-C: the
## set follows DayLight `shadow_low`
## (hysteresis in DayLight.sample), falling back to `source.evening`
## for sources without a sample. `built_dusk` keeps its historic name
## and now means "the low set was built".
var built_dusk := false
## Background rebuilds triggered by mask-set switches (never by smooth
## light movement; benchmarks/tests read this).
var shadow_set_switches := 0
## Review counters (tests read these): tile nodes created, tile
## rasterizations, texture uploads and shader-parameter writes.
var tiles_created := 0
var rasterizations := 0
var texture_uploads := 0
var material_writes := 0
## Both mask sets are built once and kept; a switch only restyles
## visibility (review P2). Flags track which sets exist.
var _built_high := false
var _built_low := false
var _built := false
## True while a background build attaches its tiles over several frames.
var pending := false
## Work per frame of a background build, so the picture keeps its frame rate.
const SLICE_USEC := 10000
const RASTER_THREADS := 3
var _sliced := false
var _slice_started := 0
## Weak, so a view that owns this object is not kept alive by it.
var _view_ref: WeakRef = null
## Work of the last background build, without the frames it waited for (benchmarks):
## all of it, the texture uploads with their tile nodes, and the frames it took.
var work_ms := 0.0
var upload_ms := 0.0
var _work_usec := 0
var _upload_usec := 0
var _plane_mesh := PlaneMesh.new()

func _init() -> void:
	_plane_mesh.size = Vector2.ONE * REGION

func clear_cache() -> void:
	_generation += 1
	pending = false
	cache.clear()
	_page_cache.clear()
	_batch_cache.clear()
	_house_cache.clear()
	_vertex_cache.clear()

## Builds the masks over several frames without blocking the caller: after the first
## build of the 3D view (shown first, masks fill in) and when the evening is switched.
func build_later(view) -> void:
	for node in nodes:
		if not is_instance_valid(node): continue
		var parent := node.get_parent()
		if parent != null: parent.remove_child(node)
		node.queue_free()
	nodes.clear()
	await build(view, true)

func build(view, sliced := false) -> void:
	_serial += 1
	var serial := _serial
	var generation := _generation
	_sliced = sliced
	_view_ref = weakref(view)
	_slice_started = Time.get_ticks_usec()
	pending = sliced
	_work_usec = 0
	_upload_usec = 0
	var dusk_now: bool = _shadow_low_now(view)
	built_dusk = dusk_now
	_built = true
	nodes.clear()
	shapes.clear()
	hits = 0
	misses = 0
	page_hits = 0
	page_misses = 0
	batch_hits = 0
	batch_misses = 0
	var used := {}
	var used_batches := {}
	var used_meshes := {}
	var sources: Array = []
	var total_shapes := 0
	var rays := [_shadow_ray(false), _shadow_ray(true)]
	# A background build projects its changed sources on worker threads: [source index,
	# cache key or "houses", copied poses or house shapes, vertices, mesh id].
	var jobs: Array = []
	for kind in KINDS:
		if not view.scenery._batches.has(kind): continue
		var batches: Dictionary = view.scenery._batches[kind]
		if batches.is_empty(): continue
		var vertices := _mesh_vertices(view, kind)
		used_meshes[view.scenery._mesh(kind).get_instance_id()] = true
		# Scenery rebuilds its meshes, so their instance ids change. The deduplicated
		# vertices are the stable identity of the shape that was projected.
		var mesh_id := vertices
		var chunks: Array = batches.keys()
		chunks.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
		for chunk in chunks:
			var batch: Dictionary = batches[chunk]
			var source_key := [kind, chunk]
			used_batches[source_key] = true
			var entry: Dictionary = _batch_cache.get(source_key, {})
			if entry.get("mesh_id") == mesh_id and entry.get("poses") == batch.poses:
				batch_hits += 1
			else:
				batch_misses += 1
				if sliced:
					# The poses are copied here: a rebuild may replace the batch meanwhile.
					jobs.append([sources.size(), source_key, batch.poses.duplicate(), vertices, mesh_id])
					sources.append(null)
					total_shapes += batch.poses.size()
					continue
				entry = await _project_batch(view, batch, vertices, mesh_id, rays, generation, serial)
				if _stopped(generation, serial): return
				_batch_cache[source_key] = entry
			sources.append({"key": source_key, "by_cell": entry.by_cell, "hashes": entry.hashes})
			total_shapes += entry.shape_count
	if not view.hybrid_shadows:
		var house_entry: Dictionary = _house_cache
		if house_entry.get("shapes") != view.scenery.house_shadows and sliced:
			var house_shapes: Array[PackedVector3Array] = view.scenery.house_shadows.duplicate(true)
			jobs.append([sources.size(), "houses", house_shapes, null, null])
			sources.append(null)
			total_shapes += house_shapes.size()
		else:
			if house_entry.get("shapes") != view.scenery.house_shadows:
				house_entry = await _project_houses(view, rays, generation, serial)
				if _stopped(generation, serial): return
				_house_cache = house_entry
			sources.append({"key": "houses", "by_cell": house_entry.by_cell, "hashes": house_entry.hashes})
			total_shapes += house_entry.shape_count
	else:
		_house_cache.clear()
	if not jobs.is_empty():
		var projected: Array = []
		projected.resize(jobs.size())
		var task := WorkerThreadPool.add_group_task(func(i: int): projected[i] = _project_job(jobs[i], rays), jobs.size(), RASTER_THREADS)
		await _wait_for(task)
		if _stopped(generation, serial): return
		for i in jobs.size():
			var job: Array = jobs[i]
			var by_cell: Array = projected[i][0]
			_next_rev += 1
			var entry := {"rev": _next_rev, "shape_count": job[2].size(), "by_cell": by_cell, "hashes": projected[i][1]}
			if job[1] is String:
				entry.shapes = job[2]
				_house_cache = entry
			else:
				entry.mesh_id = job[4]
				entry.poses = job[2]
				_batch_cache[job[1]] = entry
			sources[job[0]] = {"key": job[1], "by_cell": by_cell, "hashes": projected[i][1]}
	shapes.resize(total_shapes)
	var tiles: Array = []
	_built_high = false
	_built_low = false
	for dusk in [false, true]:
		var index := 1 if dusk else 0
		# Collect the contributing sources first. A cached tile never builds the polygon
		# list; only a miss joins the stored per-cell polygons for the rasterizer.
		var cells := {}
		for source in sources:
			var by_cell: Dictionary = source.by_cell[index]
			var hashes: Dictionary = source.hashes[index]
			for cell in by_cell:
				if not cells.has(cell): cells[cell] = []
				cells[cell].append([source.key, hashes[cell], by_cell[cell]])
			if not await _yield(view, generation, serial): return
		for cell in cells:
			var contributors: Array = cells[cell]
			var contributor_hashes: Array = []
			for contributor in contributors:
				contributor_hashes.append([contributor[0], contributor[1]])
			# A 32-bit content hash may collide; for a visual mask cache that is acceptable.
			var key := [dusk, cell, contributor_hashes]
			used[key] = true
			tiles.append({"dusk": dusk, "cell": cell, "contributors": contributors, "key": key})
	# Release masks from whole scenery rebuilds that no tile uses
	# anymore; both sets of the current build stay cached.
	for key in cache.keys():
		if not used.has(key): cache.erase(key)
	# A background build rasterizes its missing tiles on worker threads, so the frames
	# keep their pace; the main thread only uploads the textures and adds the tiles.
	var images := {}
	if sliced:
		var cells: Array[Vector2i] = []
		var lists: Array = []
		var keys: Array = []
		for tile in tiles:
			if cache.has(tile.key): continue
			var polygons: Array = []
			for contributor in tile.contributors:
				polygons.append_array(contributor[2])
			cells.append(tile.cell)
			lists.append(polygons)
			keys.append(tile.key)
		if not cells.is_empty():
			var results: Array = []
			results.resize(cells.size())
			# A few threads only: the rest of the cores stay free for the renderer and the driver.
			var task := WorkerThreadPool.add_group_task(func(i: int): results[i] = rasterize(cells[i], lists[i]), cells.size(), RASTER_THREADS)
			await _wait_for(task)
			rasterizations += cells.size()
			if _stopped(generation, serial): return
			for i in keys.size(): images[keys[i]] = results[i]
	var used_pages := {}
	for dusk in [false, true]:
		var pages := {}
		for tile in tiles:
			if bool(tile.dusk) != dusk: continue
			var cell: Vector2i = tile.cell
			var page_coord := Vector2i(floori(float(cell.x) / float(PAGE_CELLS)), floori(float(cell.y) / float(PAGE_CELLS)))
			if not pages.has(page_coord): pages[page_coord] = []
			pages[page_coord].append(tile)
		if pages.is_empty(): continue
		var page_coords: Array = pages.keys()
		page_coords.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		for page_coord: Vector2i in page_coords:
			if _stopped(generation, serial): return
			var page_tiles: Array = pages[page_coord]
			page_tiles.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var ca: Vector2i = a.cell
				var cb: Vector2i = b.cell
				return ca.y < cb.y or (ca.y == cb.y and ca.x < cb.x))
			var page_sig: Array = []
			for tile in page_tiles:
				var key: Array = tile.key
				page_sig.append([tile.cell, key[2]])
			var page_key := [dusk, page_coord]
			used_pages[page_key] = true
			var cached_page: Dictionary = _page_cache.get(page_key, {})
			var entry: Dictionary
			if not cached_page.is_empty() and cached_page.signature == page_sig:
				entry = cached_page
				page_hits += 1
				hits += page_tiles.size()
			else:
				var tile_images: Array[Image] = []
				for tile in page_tiles:
					if _stopped(generation, serial): return
					var key: Array = tile.key
					var image: Image
					if cache.has(key):
						image = cache[key]
						hits += 1
					else:
						image = images.get(key)
						if image == null:
							var polygons: Array = []
							for contributor in tile.contributors:
								polygons.append_array(contributor[2])
							image = rasterize(tile.cell, polygons)
							rasterizations += 1
						cache[key] = image
						misses += 1
					tile_images.append(image)
				var packed := pack_page(page_tiles, tile_images)
				var upload_started := Time.get_ticks_usec()
				var texture := ImageTexture.create_from_image(packed.image)
				texture_uploads += 1
				_upload_usec += Time.get_ticks_usec() - upload_started
				var material := ShaderMaterial.new()
				material.shader = SHADER
				material.set_shader_parameter("mask", texture)
				material.set_shader_parameter("pixels", float(PIXELS))
				material.set_shader_parameter("raw_uv", true)
				material_writes += 3
				entry = {
					"signature": page_sig,
					"texture": texture,
					"mesh": packed.mesh,
					"material": material,
					"packed_tiles": packed.packed_tiles,
				}
				_page_cache[page_key] = entry
				page_misses += 1
			var node := MeshInstance3D.new()
			node.mesh = entry.mesh
			node.material_override = entry.material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.set_meta("unmerged", true)
			node.set_meta("ignore_pick", true)
			node.set_meta("shadow_dusk", dusk)
			node.set_meta("shadow_page", page_coord)
			node.set_meta("shadow_tiles", entry.packed_tiles)
			_style(view, node)
			view.static_root.add_child(node)
			nodes.append(node)
			tiles_created += 1
			if not await _yield(view, generation, serial): return
	for key in _page_cache.keys():
		if not used_pages.has(key): _page_cache.erase(key)
	for key in _batch_cache.keys():
		if not used_batches.has(key): _batch_cache.erase(key)
	for id in _vertex_cache.keys():
		if not used_meshes.has(id): _vertex_cache.erase(id)
	if _sliced: _work_usec += Time.get_ticks_usec() - _slice_started
	work_ms = _work_usec / 1000.0
	upload_ms = _upload_usec / 1000.0
	_built_high = true
	_built_low = true
	pending = false
	_sliced = false
	refresh(view)

## The renderer's slicing for a build inside a 3D build, or this build's own frames
## for a background build.
func yield_if_due() -> void:
	if not _sliced:
		var view = _view_ref.get_ref() if _view_ref != null else null
		if view != null: await view.yield_if_due()
		return
	var worked := Time.get_ticks_usec() - _slice_started
	if worked < SLICE_USEC: return
	_work_usec += worked
	await (Engine.get_main_loop() as SceneTree).process_frame
	_slice_started = Time.get_ticks_usec()

func _yield(_unused, generation: int, serial: int) -> bool:
	await yield_if_due()
	return not _stopped(generation, serial)

## A newer build took over: stop quietly, its tiles are not ours to remove.
func _stopped(generation: int, serial: int) -> bool:
	if serial != _serial: return true
	# The view was freed while a background build waited for frames.
	if _view_ref != null and _view_ref.get_ref() == null:
		pending = false
		return true
	return _cancelled(generation)

## Stops a build whose cache was cleared while it was waiting; its already attached
## tiles must not stay on the map without the final refresh.
func _cancelled(generation: int) -> bool:
	if generation == _generation: return false
	for node in nodes:
		if not is_instance_valid(node): continue
		var parent := node.get_parent()
		if parent != null: parent.remove_child(node)
		node.queue_free()
	nodes.clear()
	return true

func _shadow_ray(dusk: bool) -> Vector3:
	var rotation := Basis.from_euler(Vector3(deg_to_rad(-22 if dusk else -55), deg_to_rad(-35), 0))
	return rotation * Vector3.FORWARD

## Local vertices without the duplicated corners of boxes and the seam copies of spheres.
func _mesh_vertices(view, kind: String) -> PackedVector3Array:
	var mesh: Mesh = view.scenery._mesh(kind)
	var id := mesh.get_instance_id()
	if not _vertex_cache.has(id):
		var source: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_vertex_cache[id] = _dedupe(source)
	return _vertex_cache[id]

static func _dedupe(points: PackedVector3Array) -> PackedVector3Array:
	var seen := {}
	var unique := PackedVector3Array()
	for vertex in points:
		var key := Vector3i(roundi(vertex.x * 10000.0), roundi(vertex.y * 10000.0), roundi(vertex.z * 10000.0))
		if seen.has(key): continue
		seen[key] = true
		unique.append(vertex)
	return unique

## Lets the frames run until a worker group finishes; it must always be waited for.
func _wait_for(task: int) -> void:
	while not WorkerThreadPool.is_group_task_completed(task):
		_work_usec += Time.get_ticks_usec() - _slice_started
		await (Engine.get_main_loop() as SceneTree).process_frame
		_slice_started = Time.get_ticks_usec()
	WorkerThreadPool.wait_for_group_task_completion(task)

## Pure projection of one changed source for a worker thread: [by_cell, hashes].
## A batch job transforms the mesh vertices by every pose; a house job dedupes shapes.
static func _project_job(job: Array, rays: Array) -> Array:
	var by_cell := [{}, {}]
	var vertices = job[3]
	for item in job[2]:
		var points: PackedVector3Array
		if vertices == null:
			points = _dedupe(item)
		else:
			points.resize(vertices.size())
			for i in vertices.size():
				points[i] = item * vertices[i]
		_append_projection(points, by_cell[0], rays[0])
		_append_projection(points, by_cell[1], rays[1])
	return [by_cell, _cell_hashes(by_cell)]

func _project_batch(view, batch: Dictionary, vertices: PackedVector3Array, mesh_id: PackedVector3Array, rays: Array, generation: int, serial: int) -> Dictionary:
	_next_rev += 1
	var by_cell := [{}, {}]
	for pose in batch.poses:
		var points := PackedVector3Array()
		points.resize(vertices.size())
		for i in vertices.size():
			points[i] = pose * vertices[i]
		_append_projection(points, by_cell[0], rays[0])
		_append_projection(points, by_cell[1], rays[1])
		if not await _yield(view, generation, serial): return {}
	# The poses are duplicated so a later mutation of the batch cannot poison the cache.
	return {"mesh_id": mesh_id, "poses": batch.poses.duplicate(), "rev": _next_rev, "shape_count": batch.poses.size(), "by_cell": by_cell, "hashes": _cell_hashes(by_cell)}

func _project_houses(view, rays: Array, generation: int, serial: int) -> Dictionary:
	_next_rev += 1
	var source: Array[PackedVector3Array] = view.scenery.house_shadows
	var by_cell := [{}, {}]
	for points in source:
		var unique := _dedupe(points)
		_append_projection(unique, by_cell[0], rays[0])
		_append_projection(unique, by_cell[1], rays[1])
		if not await _yield(view, generation, serial): return {}
	return {"shapes": source.duplicate(true), "rev": _next_rev, "shape_count": source.size(), "by_cell": by_cell, "hashes": _cell_hashes(by_cell)}

## A hash of the polygons that really fall into each cell. A moved object changes only
## the cells whose content changed, not every tile of its whole batch.
static func _cell_hashes(by_cell: Array) -> Array:
	var hashes := [{}, {}]
	for index in 2:
		for cell in by_cell[index]:
			hashes[index][cell] = hash(by_cell[index][cell])
	return hashes

static func _append_projection(points: PackedVector3Array, cells: Dictionary, ray: Vector3) -> void:
	var projected := PackedVector2Array()
	projected.resize(points.size())
	for i in points.size():
		var vertex := points[i]
		var at := vertex - ray * (vertex.y / ray.y)
		projected[i] = Vector2(at.x, at.z)
	var polygon := Geometry2D.convex_hull(projected)
	if polygon.size() < 3: return
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon: bounds = bounds.expand(point)
	bounds = bounds.grow(REGION / PIXELS)
	var low := Vector2i((bounds.position / REGION).floor())
	var high := Vector2i((bounds.end / REGION).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, y)
			if not cells.has(cell): cells[cell] = []
			cells[cell].append(polygon)

## Convex silhouette scanlines; overlapping shapes take the maximum coverage.
## The same world-aligned sample centres are used in adjacent gutters. Fully covered
## runs are filled natively; only the two partly covered end texels of a row are
## computed here. Pure: a background build runs it on worker threads.
static func rasterize(cell: Vector2i, polygons: Array) -> Image:
	var image := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_L8)
	var origin := Vector2(cell) * REGION - Vector2.ONE * REGION / PIXELS
	var lefts := PackedFloat64Array()
	var rights := PackedFloat64Array()
	lefts.resize(SIDE)
	rights.resize(SIDE)
	for polygon in polygons:
		var points := PackedVector2Array()
		var low := SIDE
		var high := 0
		for p in polygon:
			var at: Vector2 = (p - origin) * PIXELS / REGION
			points.append(at)
			low = mini(low, floori(at.y))
			high = maxi(high, ceili(at.y))
		low = maxi(0, low)
		high = mini(SIDE, high)
		if high <= low: continue
		for y in range(low, high):
			lefts[y] = INF
			rights[y] = -INF
		# Each edge updates only the rows whose centre it crosses.
		for i in points.size() - 1:
			var a := points[i]
			var b := points[i + 1]
			if a.y == b.y: continue
			var top := minf(a.y, b.y)
			var bottom := maxf(a.y, b.y)
			# Rows with top <= y + 0.5 < bottom.
			for y in range(maxi(low, ceili(top - 0.5)), mini(high, ceili(bottom - 0.5))):
				var x := lerpf(a.x, b.x, (y + 0.5 - a.y) / (b.y - a.y))
				if x < lefts[y]: lefts[y] = x
				if x > rights[y]: rights[y] = x
		for y in range(low, high):
			var left := lefts[y]
			var right := rights[y]
			if left == INF: continue
			var first := maxi(0, floori(left))
			var last := mini(SIDE, ceili(right))
			# Texels [inner_from, inner_to) are fully covered.
			var inner_from := clampi(ceili(left), first, last)
			var inner_to := clampi(floori(right), inner_from, last)
			if inner_to > inner_from: image.fill_rect(Rect2i(inner_from, y, inner_to - inner_from, 1), Color.WHITE)
			for x in range(first, inner_from): _cover(image, x, y, left, right)
			for x in range(inner_to, last): _cover(image, x, y, left, right)
	return image

## Packs one spatial page's tile images into a mipmap-free L8 atlas texture image
## and matching quad mesh. Without mipmaps, hardware bilinear filtering (`filter_linear`)
## stays strictly within each tile's own 1-texel gutter, preventing cross-tile bleed.
static func pack_page(page_tiles: Array, tile_images: Array) -> Dictionary:
	var count := page_tiles.size()
	var cols := ceili(sqrt(float(count)))
	var rows := ceili(float(count) / float(cols))
	var atlas_w := cols * SIDE
	var atlas_h := rows * SIDE
	var atlas_img := Image.create_empty(atlas_w, atlas_h, false, Image.FORMAT_L8)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	verts.resize(count * 4)
	normals.resize(count * 4)
	normals.fill(Vector3.UP)
	uvs.resize(count * 4)
	indices.resize(count * 6)
	var packed_tiles: Array = []
	for i in count:
		var col := i % cols
		var row := i / cols
		var img: Image = tile_images[i]
		atlas_img.blit_rect(img, Rect2i(0, 0, SIDE, SIDE), Vector2i(col * SIDE, row * SIDE))
		var cell: Vector2i = page_tiles[i].cell
		packed_tiles.append([cell, col, row])
		var x0 := cell.x * REGION
		var z0 := cell.y * REGION
		var x1 := x0 + REGION
		var z1 := z0 + REGION
		var u0 := (col * SIDE + 1.0) / float(atlas_w)
		var v0 := (row * SIDE + 1.0) / float(atlas_h)
		var u1 := (col * SIDE + 1.0 + PIXELS) / float(atlas_w)
		var v1 := (row * SIDE + 1.0 + PIXELS) / float(atlas_h)
		var vb := i * 4
		verts[vb] = Vector3(x0, 0.024, z0)
		verts[vb + 1] = Vector3(x1, 0.024, z0)
		verts[vb + 2] = Vector3(x1, 0.024, z1)
		verts[vb + 3] = Vector3(x0, 0.024, z1)
		uvs[vb] = Vector2(u0, v0)
		uvs[vb + 1] = Vector2(u1, v0)
		uvs[vb + 2] = Vector2(u1, v1)
		uvs[vb + 3] = Vector2(u0, v1)
		var ib := i * 6
		indices[ib] = vb
		indices[ib + 1] = vb + 1
		indices[ib + 2] = vb + 2
		indices[ib + 3] = vb
		indices[ib + 4] = vb + 2
		indices[ib + 5] = vb + 3
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {"image": atlas_img, "mesh": mesh, "packed_tiles": packed_tiles}

static func _cover(image: Image, x: int, y: int, left: float, right: float) -> void:
	var coverage := clampf(minf(right, x + 1.0) - maxf(left, x), 0.0, 1.0)
	var value := roundi(255 * coverage)
	if value > roundi(image.get_pixel(x, y).r * 255.0):
		image.set_pixel(x, y, Color.from_rgba8(value, value, value))

## Low mask set (-22 degrees) or high set (-55): DayLight decides when
## Main sampled it; `source.evening` (the live lamp state) is the legacy
## fallback for bare test sources.
static func _shadow_low_now(view) -> bool:
	if view == null or view.get("source") == null:
		return false
	var source = view.source
	if "day_light_sample" in source:
		var sample = source.get("day_light_sample")
		if sample is Dictionary and sample.has("shadow_low"):
			return bool(sample["shadow_low"])
	return bool(source.evening)


func refresh(view) -> void:
	var dusk: bool = _shadow_low_now(view)
	# The mask set switched. Both sets are built once and kept, so a
	# switch now only restyles visibility; the background rebuild only
	# fires if the wanted set was never built (legacy single-set state).
	# Smooth light movement never reaches this branch (DayLight
	# hysteresis bounds switches to ~2 per day).
	if _built and dusk != built_dusk and not view.get("build_running"):
		shadow_set_switches += 1
		built_dusk = dusk
		if not (_built_low if dusk else _built_high):
			build_later(view)
			return
	for node in nodes:
		_style(view, node)


## Writes one shadow uniform only when its value actually moved for
## this node (meta cache); restyles in steady light write nothing.
func _set_param(_node: MeshInstance3D, material: ShaderMaterial, key: String, value: Variant) -> void:
	var meta_key := "w_" + key
	if material.has_meta(meta_key) and material.get_meta(meta_key) == value:
		return
	material.set_meta(meta_key, value)
	material.set_shader_parameter(key, value)
	material_writes += 1

func _style(view, node) -> void:
	if not is_instance_valid(node): return
	var dusk: bool = _shadow_low_now(view)
	var cloudy: bool = view.source != null and Weather.is_cloudy(view.source.weather)
	node.visible = view.shadows_enabled and node.get_meta("shadow_dusk") == dusk and (not view.hybrid_shadows or view.landscape_shadows_active)
	if view.hybrid_shadows:
		var reach: float = view.sun.directional_shadow_max_distance
		_set_param(node, node.material_override, "depth_fade", Vector2(reach * view.sun.directional_shadow_fade_start, reach))
	else:
		_set_param(node, node.material_override, "depth_fade", Vector2.ZERO)
	var strength := 0.13 if cloudy else (0.25 if dusk else 0.3)
	if view.get("source") != null and "day_light_sample" in view.source:
		var sample = view.source.get("day_light_sample")
		if sample is Dictionary and sample.has("shadow_strength"):
			strength = float(sample["shadow_strength"])
	node.visible = node.visible and strength > 0.001
	_set_param(node, node.material_override, "strength", strength)
	_set_param(node, node.material_override, "fog_density", 0.025 if view.source != null and view.source.weather == "fog" else 0.0)
