extends SceneTree
## Reproducible surface captures, no user saves or independent traffic model.
const Main := preload("res://scripts/main.gd")
const View := preload("res://scripts/view3d/world_view.gd")
var destination := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): destination = arg.trim_prefix("--capture=")
	if destination.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Road captures need a renderer and --capture=<temp directory>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1280, 800)
	var world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	world.automatic_updates_enabled = false
	world.graphics_settings_path = destination.path_join("graphics.cfg")
	root.add_child(world)
	await process_frame
	await process_frame
	var bend := PackedVector2Array()
	for i in 81:
		bend.append(Vector2(100 + i * 12, 400 + 130 * sin(TAU * i / 80.0)))
	var hairpin := PackedVector2Array([Vector2(1250, 300), Vector2(1450, 300)])
	for i in range(1, 17): hairpin.append(Vector2(1450, 335) + Vector2.from_angle(-PI * 0.5 + PI * i / 16) * 35)
	hairpin.append(Vector2(1250, 370))
	world._roads.replace([bend, PackedVector2Array([bend[28], bend[28] + Vector2(0, 200)]), PackedVector2Array([bend[56] - Vector2(0, 140), bend[56] + Vector2(0, 140)]), hairpin])
	world._streams.replace([PackedVector2Array([Vector2(850, 180), Vector2(850, 700)])])
	var rail := Main.Track.new()
	rail.add_point(Vector2(240, 130))
	rail.add_point(Vector2(240, 720))
	rail.finalize()
	world._track_layer.add_child(rail)
	world._tracks.append(rail)
	world._network.refresh()
	world._roads.refresh()
	world.set_simulation_paused(true)
	world._set_season("summer")
	world._set_evening(false)
	world._set_weather("clear")
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var saved := JSON.stringify(Main.WorldStore.capture(world))
	var container := SubViewportContainer.new()
	container.stretch = true
	root.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = root.size
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	var view := View.new()
	view.shadows_enabled = false
	viewport.add_child(view)
	await view.rebuild(world.world_state)
	var records: Array = []
	for scene in ["cab_bend", "cab_reverse", "junction", "bridge", "tight", "overview"]:
		view.camera.fov = 65
		if scene in ["junction", "overview"]:
			var focus := View.point(bend[28], 0.05) if scene == "junction" else View.point(Vector2(760, 430))
			view.camera.position = focus + (Vector3(2.5, 1.5, 3.5) if scene == "junction" else Vector3(8, 15, 11))
			view.camera.look_at(focus)
		else:
			var id := 3 if scene == "tight" else 0
			var curve: Curve2D = view.infrastructure.road_curves[id]
			var fraction: float = {"cab_bend": 0.13, "cab_reverse": 0.6, "bridge": 0.70, "tight": 0.30}[scene]
			var offset := curve.get_baked_length() * fraction
			var at := curve.sample_baked_with_rotation(offset)
			var sign := -1.0 if scene == "cab_reverse" else 1.0
			var forward: Vector2 = at.x * sign
			view.camera.position = View.point(at.origin + Vector2(-forward.y, forward.x) * 13, view.infrastructure.road_height(id, offset) + 0.38)
			view.camera.look_at(view.camera.position + Vector3(forward.x * 3, -0.14, forward.y * 3))
		for frame in 8:
			await process_frame
			await RenderingServer.frame_post_draw
		if saved != JSON.stringify(Main.WorldStore.capture(world)):
			push_error("Road capture changed the world")
			quit(1)
			return
		viewport.get_texture().get_image().save_png(destination.path_join(scene + ".png"))
		records.append({"scene": scene, "camera": var_to_str(view.camera.global_transform), "fov": view.camera.fov, "size": var_to_str(viewport.size)})
	var report := FileAccess.open(destination.path_join("roads.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"world_sha256": saved.sha256_text(), "records": records, "bridges": view.infrastructure.bridge_count}, "\t"))
	report.close()
	print("Road surface captures: ", records.size())
	world.queue_free()
	container.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	quit()
