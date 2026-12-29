extends RefCounted
## Crops of the 3D fields (`view3d/field_crops.gd`): what grows where, the budget of a
## cell, and pressing, holding and rising. The headless renderer keeps no MultiMesh
## poses, so the checks read `FieldCrops.clumps_at` and the build buffers.
const View := preload("res://scripts/view3d/world_view.gd")
const FieldCrops := preload("res://scripts/view3d/field_crops.gd")
const FROM := Vector2i(60, 40)
const SIDE := 6


static func run(world, check: Callable) -> void:
	var cells: Dictionary = world.world_state.landscape_cells
	var saved: Dictionary = cells.duplicate()
	var season: String = world.world_state.season
	for x in SIDE:
		for y in SIDE: cells[FROM + Vector2i(x, y)] = "field"
	var tree := world.get_tree() as SceneTree
	var view := View.new()
	view.model_lod_enabled = true
	view.distance_details = true
	tree.root.add_child(view)
	_mesh_checks(view, check)
	for name in ["spring", "autumn", "winter", "summer"]:
		world.world_state.season = name
		await view.rebuild(world.world_state)
		_season_checks(view, name, check)
	_clearance_checks(view, check)
	_lod_checks(view, check)
	await _press_checks(world, view, check)
	await _place_checks(world, view, check)
	await _pass_checks(view, check)
	view.free()
	world.world_state.season = season
	cells.clear()
	cells.merge(saved)


static func _nodes(view) -> Array:
	return view.static_root.get_children().filter(func(node): return node.get_meta("scenery_kind", "") == "crop")


static func _mesh_checks(view, check: Callable) -> void:
	var up := true
	var front := true
	var low := true
	for season in FieldCrops.LOOKS:
		var look: Dictionary = FieldCrops.LOOKS[season]
		for near in [true, false]:
			var mesh := FieldCrops.build_clump(season, near)
			var arrays := mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for normal in arrays[Mesh.ARRAY_NORMAL]: up = up and normal.y > 0.9999
			var stride := 5 if near else 4
			for t in range(0, order.size(), 3):
				# Five points of a near spindle stalk (foot, ring, tip) or four of a far pyramid.
				var base := order[t] / stride * stride
				var middle := (points[base + 1] + points[base + 2] + points[base + 3]) / 3.0 if near else (points[base] + points[base + 1] + points[base + 2]) / 3.0
				var a := points[order[t]]
				var b := points[order[t + 1]]
				var c := points[order[t + 2]]
				front = front and (b - a).cross(c - a).dot((a + b + c) / 3.0 - middle) < 0.0
			low = low and mesh.get_aabb().position.y >= 0.0 and mesh.get_aabb().end.y <= look.height * 1.05
	check.call(up and front and low, "Crop stalks face outward, are lit from above and keep to their season's height")
	var heights: Dictionary = FieldCrops.LOOKS
	check.call(heights.winter.height < heights.spring.height and heights.autumn.height < heights.spring.height and heights.spring.height < heights.summer.height * 0.5,
		"Only summer grain is tall; shoots, stubble and winter tips are low")


static func _season_checks(view, season: String, check: Callable) -> void:
	var look: Dictionary = FieldCrops.LOOKS[season]
	var budget: int = FieldCrops.ROWS * look.per_row
	var most := 0
	var total := 0
	for x in SIDE:
		for y in SIDE:
			var count: int = view.field_crops.clumps_at(FROM + Vector2i(x, y)).size()
			most = maxi(most, count)
			total += count
	var triangles: int = budget * look.near * 6
	var nodes := _nodes(view)
	var placed := 0
	for node in nodes: placed += node.multimesh.instance_count
	check.call(most == budget and total > 0 and placed >= total and triangles <= 1800,
		"A %s field cell has at most %d clumps and %d triangles" % [season, budget, triangles])
	var last := FieldCrops.WINTER_RANGE if season == "winter" else FieldCrops.RANGE
	check.call(not nodes.is_empty() and nodes.all(func(node): return node.get_meta("crop_detail", false) and is_equal_approx(node.visibility_range_end, last) and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"The %s crops end at their own distance and cast no shadow" % season)


static func _clearance_checks(view, check: Callable) -> void:
	var clear := true
	var inside := true
	var count := 0
	for cell in view.scenery.geometry.landscape:
		if view.scenery.geometry.landscape[cell] != "field": continue
		for clump in view.field_crops.clumps_at(cell):
			count += 1
			clear = clear and view.scenery.clear_at(clump[0])
			inside = inside and Rect2(Vector2(cell) * 48.0, Vector2.ONE * 48.0).grow(1.0).has_point(clump[0])
	check.call(count > 0 and clear and inside, "Crops keep to their field and off roads, rails, water and buildings (%d clumps)" % count)
	# The same cell under a road: nothing grows within its clearance.
	var row := func(at: Vector2) -> bool: return absf(at.y - 24.0) > 20.0
	var open := FieldCrops.layout([[Vector2i.ZERO, true]], "summer", row)
	var cut := FieldCrops.layout([[Vector2i.ZERO, false]], "summer", row)
	var outside := true
	for i in range(0, cut.buffer.size(), FieldCrops.STRIDE): outside = outside and row.call(Vector2(cut.buffer[i + 3], cut.buffer[i + 11]) / FieldCrops.SCALE)
	check.call(outside and cut.buffer.size() > 0 and cut.buffer.size() < open.buffer.size() / 2, "A cell crossed by an obstacle keeps only its clear clumps")


static func _lod_checks(view, check: Callable) -> void:
	var nodes := _nodes(view)
	var middle: Vector3 = view.point((Vector2(FROM) + Vector2.ONE * SIDE * 0.5) * 48.0)
	view.field_crops.update_lod(middle + Vector3.UP * 2.0, true)
	var near_mesh = nodes[0].multimesh.mesh
	var full := nodes.all(func(node): return node.multimesh.visible_instance_count == -1)
	view.field_crops.update_lod(middle + Vector3(30.0, 12.0, 0.0), true)
	var far_mesh = nodes[0].multimesh.mesh
	var share := 0.0
	for node in nodes: share = maxf(share, float(node.multimesh.visible_instance_count) / node.multimesh.instance_count)
	check.call(full and near_mesh != far_mesh and near_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() > far_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()
		and share >= 0.4 and share < 0.9, "Far crops use a lighter clump and thin out (%.2f of them stay)" % share)


static func _press_checks(world, view, check: Callable) -> void:
	var crops = view.field_crops
	var cell := FROM + Vector2i(2, 2)
	var from := Vector2(cell) * 48.0 + Vector2(0, 24)
	var to := from + Vector2(48, 0)
	var signature: Array = View.signature(world.world_state.read_geometry(), world.world_state.read_crossings(), view.options)
	var builds: int = view.geometry_builds
	crops.step(1.0)
	check.call(crops.pressed_count() == 0 and crops.step_writes == 0, "Standing crops cost no work in a step")
	crops.press(from, to, 9.0)
	var first_writes: int = crops.press_writes
	var right := true
	var pressed := 0
	for clump in crops.clumps_at(cell):
		var inside: bool = absf(clump[0].y - from.y) <= 9.0
		right = right and is_equal_approx(clump[1], FieldCrops.FLAT_HEIGHT if inside else 1.0) and is_zero_approx(clump[2])
		if inside: pressed += 1
	check.call(right and pressed > 0 and first_writes >= pressed and first_writes <= pressed + 12, "Crops within the width of the track lie down along it and no other (%d)" % pressed)
	crops.press(from, to, 9.0)
	check.call(crops.press_writes == 0, "The same wheels over lying crops write nothing")
	crops.step(FieldCrops.HOLD_SECONDS - 2.0)
	var held: int = crops.step_writes
	crops.step(0.0)
	check.call(held == 0 and _lowest(crops, cell) == FieldCrops.FLAT_HEIGHT, "Pressed crops stay flat through their hold and through a pause")
	for i in 88: crops.step(0.25)
	var half := _lowest(crops, cell)
	for i in 8: crops.step(0.0)
	var paused := _lowest(crops, cell)
	for i in 100: crops.step(0.25)
	check.call(half > FieldCrops.FLAT_HEIGHT + 0.1 and half < 0.9 and paused == half, "Crops rise slowly and stop with the pause (%.2f)" % half)
	check.call(crops.pressed_count() == 0 and crops.rising_count() == 0 and _lowest(crops, cell) == 1.0, "Risen crops stand as before and leave no work behind")
	# Old tracks applied again: by age still flat, rising, or long gone; the newer one wins.
	crops.press(from, to, 9.0, FieldCrops.HOLD_SECONDS + FieldCrops.RISE_SECONDS * 0.5)
	crops.step(0.25)
	var rising := _lowest(crops, cell)
	crops.press(to, from, 9.0, 10.0)
	var newer := _lowest(crops, cell)
	crops.press(from, to, 9.0, 100.0)
	var angle := 0.0
	for clump in crops.clumps_at(cell): angle = maxf(angle, absf(clump[2]))
	check.call(rising > 0.4 and rising < 0.8 and newer == FieldCrops.FLAT_HEIGHT and is_equal_approx(angle, PI), "A track applied with its age continues where it was and never covers a newer one (%.2f)" % rising)
	crops.step(FieldCrops.HOLD_SECONDS - 12.0)
	var still := _lowest(crops, cell)
	for i in 180: crops.step(0.25)
	check.call(still == FieldCrops.FLAT_HEIGHT and crops.pressed_count() == 0, "Pressing rising crops starts their hold again")
	crops.press(from, to, 9.0, FieldCrops.HOLD_SECONDS + FieldCrops.RISE_SECONDS)
	crops.press(Vector2(-5000, -5000), Vector2(-4900, -5000), 9.0)
	check.call(crops.pressed_count() == 0, "A track from long ago or outside the fields presses nothing")
	crops.press(from, to, 9.0)
	check.call(view.geometry_builds == builds and View.signature(world.world_state.read_geometry(), world.world_state.read_crossings(), view.options) == signature and not view.needs_build(world.world_state),
		"Pressed crops neither change the 3D signature nor rebuild the world")
	var made: int = crops.builds
	await view.rebuild(world.world_state)
	check.call(view.scenery.cache_misses == 0 and crops.builds == made + 1 and crops.pressed_count() == 0 and _lowest(crops, cell) == 1.0, "After a rebuild from the cache all crops stand")
	crops.press(from, to, 9.0)
	crops.clear()
	check.call(crops.pressed_count() == 0 and _lowest(crops, cell) == 1.0, "Clearing the tracks raises the crops at once")


## Two single field cells at the same place of two otherwise empty 16-cell chunks look
## alike to the region cache, yet each must keep crops, tile and meadow of its own.
static func _place_checks(world, view, check: Callable) -> void:
	var cells: Dictionary = world.world_state.landscape_cells
	var kept: Dictionary = cells.duplicate()
	cells.clear()
	var pair := [Vector2i(72, 72), Vector2i(88, 72)]
	for cell in pair: cells[cell] = "field"
	view.scenery._chunk_cache.clear()
	for warm in [false, true]:
		await view.rebuild(world.world_state)
		var own := true
		for cell in pair:
			var at := (Vector2(cell) + Vector2.ONE * 0.5) * 48.0
			view.field_crops.press(at - Vector2(20, 0), at + Vector2(20, 0), 9.0)
			own = own and _lowest(view.field_crops, cell) == FieldCrops.FLAT_HEIGHT
			own = own and view.scenery._batches.get("fieldtile", {}).get(Vector2i(cell.x / 16, cell.y / 16), {}).get("poses", []).size() == 1
		var hits: int = view.scenery.cache_hits
		check.call(own and (view.scenery.cache_misses == 0 if warm else hits == 0), "Alike single fields of two chunks keep their own crops in a %s build (%d regions reused)" % ["warm" if warm else "cold", hits])
	cells.clear()
	cells.merge(kept)
	await view.rebuild(world.world_state)


## The crops change their detail with the throttled LOD pass, not in every frame.
static func _pass_checks(view, check: Callable) -> void:
	var lod = view.model_lod
	var middle: Vector3 = view.point((Vector2(FROM) + Vector2.ONE * SIDE * 0.5) * 48.0)
	view.camera.global_position = middle + Vector3.UP * 2.0
	while lod._cursor != 0: lod.update(720.0)
	lod.update(720.0, true)
	while lod._cursor != 0: lod.update(720.0)
	var near_at: Vector3 = view.field_crops._lod_at
	view.camera.global_position = middle + Vector3(30.0, 12.0, 0.0)
	lod.next_update = Time.get_ticks_msec() + 60000
	lod.update(720.0)
	var waited: bool = view.field_crops._lod_at == near_at
	lod.next_update = 0
	lod.update(720.0)
	check.call(waited and view.field_crops._lod_at == view.camera.global_position, "Crops change their detail only when a LOD pass is due")


static func _lowest(crops, cell: Vector2i) -> float:
	var low := INF
	for clump in crops.clumps_at(cell): low = minf(low, clump[1])
	return low
