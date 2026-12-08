extends SceneTree
## Actual passengers on a station and wagon; fixed cameras and frozen simulation.
const Main := preload("res://scripts/main.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Support := preload("res://tests/test_support.gd")
var world
var view
var viewport: SubViewport
var container: SubViewportContainer
var destination := ""
var actors: Array = []
var records: Array = []
var legacy := {}


func _initialize() -> void:
	_run.call_deferred()


func _frames() -> void:
	for frame in 8:
		await process_frame
		await RenderingServer.frame_post_draw


func _add(kind: String, parent: Node2D, at: Vector2, color := Color("648fc0")):
	var item := Main.Cargo.new()
	item.character_kind = kind
	item.person_color = color
	parent.add_child(item)
	item.place(parent, at, false)
	if "load_item" in parent: parent.load_item = item
	world._cargo.append(item)
	actors.append(item)
	return item


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): destination = arg.trim_prefix("--capture=")
	if destination.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Character captures require a real renderer and --capture=<temp directory>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1280, 800)
	world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	world.automatic_updates_enabled = false
	world.graphics_settings_path = destination.path_join("graphics.cfg")
	root.add_child(world)
	await process_frame
	await process_frame
	world._set_appearance("light")
	world._set_evening(false)
	world._set_weather("clear")
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(120, 490))
	curve.add_point(Vector2(1180, 490))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._select_tool(Main.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(440, 490))
	world._finish_station_placement()
	world._place_train(Vector2(1000, 490))
	Support.settle_animations(self)
	world._trains[0].set_stopped(true)
	for item in world._cargo: item.queue_free()
	world._cargo.clear()
	await process_frame
	_add("person", world._station, Vector2(-24, -45))
	_add("rabbit", world._station, Vector2(12, -45))
	_add("person", world._station, Vector2(49, -45), Color("cf825b"))
	_add("rabbit", world._station, Vector2(85, -45))
	_add("person", world._trains[0].cars[1], Vector2.ZERO)
	_add("rabbit", world._trains[0].cars[2], Vector2.ZERO)
	world.set_simulation_paused(true)
	await _frames()
	world.process_mode = Node.PROCESS_MODE_DISABLED
	container = SubViewportContainer.new()
	container.stretch = true
	root.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = root.size
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	view = View.new()
	view.model_lod_enabled = true
	viewport.add_child(view)
	for season in ["spring", "summer", "autumn", "winter"]:
		world._set_season(season)
		await view.rebuild(world.world_state)
		var saved := JSON.stringify(Main.WorldStore.capture(world))
		for scene in ["platform", "wagon"]:
			if scene == "platform":
				var center: Vector3 = View.point(world._station.to_global(Vector2(30, -45)), 0.40)
				view.camera.position = center + Vector3(1.1, 1.05, 2.65)
				view.camera.look_at(center)
			else:
				var a: Vector3 = view.payloads[actors[4].get_instance_id()].position
				var b: Vector3 = view.payloads[actors[5].get_instance_id()].position
				var center := (a + b) * 0.5 + Vector3(0, 0.3, 0)
				view.camera.position = center + Vector3(0.9, 1.05, 2.9)
				view.camera.look_at(center)
			view.camera.fov = 50
			var key := var_to_str([view.camera.global_transform, view.camera.fov, viewport.size])
			var layout := {}
			for item in actors: layout[item.get_instance_id()] = view.payloads[item.get_instance_id()].transform
			for lod in [-1, 0, 1, 2]:
				var triangles := {}
				for item in actors:
					var model: Node3D = view.payloads[item.get_instance_id()]
					var part: MeshInstance3D = model.get_child(0)
					if lod < 0 and item.character_kind == "person":
						# The original person O exists only in history (experiment/character-art-ii, 1b6056f);
						# its "legacy" frame shows the LOD 0 model as a reference.
						view.model_lod._set_mesh(part, "person", item.person_color, 0)
					elif lod < 0:
						var style: String = item.character_kind + item.person_color.to_html()
						if not legacy.has(style):
							var pose := Main.WorldState.PayloadPose.new()
							pose.kind = item.character_kind
							pose.color = item.person_color
							var old: Node3D = view.actors.payload(view, pose)
							view.pack_meshes(old)
							legacy[style] = {"mesh": old.get_child(0).mesh, "material": old.get_child(0).material_override}
							view.payload_root.remove_child(old)
							old.queue_free()
						part.mesh = legacy[style].mesh
						part.material_override = legacy[style].material
					else: view.model_lod._set_mesh(part, item.character_kind, item.person_color, lod)
					triangles[item.character_kind] = _triangles(part.mesh)
				await _frames()
				if key != var_to_str([view.camera.global_transform, view.camera.fov, viewport.size]): push_error("Capture camera moved"); quit(1); return
				for item in actors:
					if view.payloads[item.get_instance_id()].transform != layout[item.get_instance_id()]: push_error("Character LOD changed its anchor"); quit(1); return
				if JSON.stringify(Main.WorldStore.capture(world)) != saved: push_error("Capture changed the shared world"); quit(1); return
				var name := "%s-%s-%s.png" % [season, scene, "legacy" if lod < 0 else "lod%d" % lod]
				viewport.get_texture().get_image().save_png(destination.path_join(name))
				records.append({"file": name, "season": season, "scene": scene, "lod": lod, "triangles": triangles, "camera": key, "world_sha256": saved.sha256_text()})
		container.hide()
		world._toolbar.hide()
		for frame in 40: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(destination.path_join(season + "-map.png"))
		container.show()
	var report := FileAccess.open(destination.path_join("characters.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"records": records, "method": "One frozen world; same cameras for old model and three fixed LODs; original game passengers and cargo owners; no textures or extra passes", "legacy_person": "LOD 0 reference; the original person O exists only in history (1b6056f)"}, "\t"))
	report.close()
	print("Character captures passed: ", records.size(), " images plus four seasonal maps")
	view.queue_free()
	world.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	quit()


func _triangles(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var indices = arrays[Mesh.ARRAY_INDEX]
		count += (indices.size() if indices != null and not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return count
