extends SceneTree
## Audit the production animal templates or render their 2D reference portraits.

const View := preload("res://scripts/view3d/world_view.gd")
const AnimalModel := preload("res://scripts/view3d/animal_model.gd")
const Portraits := preload("res://tools/character_art_iv_2d.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := ""
	for arg in args:
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if out.is_empty() or DirAccess.make_dir_recursive_absolute(out) != OK:
		push_error("A writable --out=<directory> is required.")
		quit(1)
		return
	var ok: bool
	if "--measure" in args:
		ok = await _measure(out)
	else:
		ok = await _portraits(out)
	quit(0 if ok else 1)


func _measure(out: String) -> bool:
	var view := View.new()
	view.model_lod_enabled = true
	root.add_child(view)
	await process_frame
	view.model_lod.configure(view)
	var rows: Array = []
	var ok := true
	for kind in View.ANIMAL_KINDS:
		var started := Time.get_ticks_usec()
		var levels: Array = []
		for lod in 3:
			levels.append(view.model_lod.mesh(kind, Color.WHITE, lod))
		print("BUILD kind=%s ms=%.3f" % [kind, (Time.get_ticks_usec() - started) / 1000.0])
		var eye := AnimalModel.eye_positions(kind)
		for lod in levels.size():
			var template: Dictionary = levels[lod]
			var mesh: ArrayMesh = template.mesh
			var arrays := mesh.surface_get_arrays(0)
			var bounds := mesh.get_aabb()
			var triangles: int = arrays[Mesh.ARRAY_INDEX].size() / 3
			var budget: int = AnimalModel.BUDGETS[lod]
			var surfaces := mesh.get_surface_count()
			var shared_material: bool = template.material == view.vertex_material()
			rows.append({
				"kind": kind, "lod": lod, "triangles": triangles, "budget": budget,
				"surfaces": surfaces, "shared_material": shared_material,
				"aabb_position": [bounds.position.x, bounds.position.y, bounds.position.z],
				"aabb_size": [bounds.size.x, bounds.size.y, bounds.size.z],
				"eye": [eye.x, eye.y, AnimalModel.eye_z()],
			})
			print("MEASURE kind=%s lod=%d tris=%d budget=%d" % [kind, lod, triangles, budget])
			if triangles > budget or surfaces != 1 or not shared_material:
				push_error("%s LOD %d violates the mesh budget or material contract" % [kind, lod])
				ok = false
	var path := out.path_join("geometry.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write " + path)
		ok = false
	else:
		file.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "rows": rows}, "\t"))
		file.close()
	view.queue_free()
	await process_frame
	return ok


func _portraits(out: String) -> bool:
	if DisplayServer.get_name() == "headless":
		push_error("A real renderer is required for 2D portraits.")
		return false
	var viewport := SubViewport.new()
	viewport.size = Portraits.SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(Portraits.new())
	await process_frame
	await RenderingServer.frame_post_draw
	var path := out.path_join("2d-portraits.jpg")
	var saved := viewport.get_texture().get_image().save_jpg(path, 0.88)
	viewport.queue_free()
	await process_frame
	if saved != OK: push_error("Could not save " + path)
	return saved == OK
