extends SceneTree
## Actual renderer, fixed cameras and one unsaved regular fixture.
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")

var output := ""

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if output.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Pass --out=<temp> and use a graphical renderer.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	AudioServer.set_bus_mute(0, true)
	var experiment := Experiment.new()
	experiment.fixture_name = "regular"
	experiment.render_profile = ""
	root.add_child(experiment)
	for i in 120:
		await process_frame
		if experiment.ready_for_play: break
	if not experiment.ready_for_play:
		quit(1)
		return
	var world = experiment.world
	var view = experiment.view
	world.set_simulation_paused(true)
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	var pond := Vector2(790, 695)
	var lake := Vector2(1510, 695)
	world.world_state.lakes[0] = _outline(pond, [Vector2(-62, -15), Vector2(-25, -47), Vector2(37, -42), Vector2(63, -1), Vector2(39, 32), Vector2(-20, 47), Vector2(-66, 24)])
	world.world_state.lakes[1] = _outline(lake, [Vector2(-226, -27), Vector2(-144, -90), Vector2(37, -92), Vector2(71, -54), Vector2(169, -85), Vector2(227, -26), Vector2(200, 58), Vector2(86, 103), Vector2(-127, 97), Vector2(-216, 52)])
	world._streams.refresh()
	var original: Array = world.world_state.lakes.duplicate(true)
	var metrics: Array = []
	# Stop the front engine on the track beside the small pond and look towards it.
	var train = world._trains[0]
	var near_pond: float = train.track.curve.get_closest_offset(Vector2(900, 545))
	train.restore_parked(near_pond, train.facing, train._dir, train._car_spacing)
	experiment.select_train(0)
	world.set_chase_camera(false)
	experiment._ui.hide()
	experiment.set_process(false)
	experiment.controller.set_process(true)
	experiment.controller.frame_guard_enabled = false
	for season in ["summer", "winter"]:
		experiment.set_mode(0)
		world._set_season(season)
		world._set_view_anchor(Vector2(1240, 680), Vector2(640, 300), 0.52)
		await _shot(season + "_map")
		for style in [0, 1, 2]:
			view.options.lake_style = style
			experiment.set_mode(1)
			await view.rebuild(world.world_state)
			for framing in [["pond", pond, 5.0], ["lake", lake, 8.5], ["overview", Vector2(1170, 683), 19.0]]:
				experiment.controller._focus = view.point(framing[1])
				experiment.controller._distance = framing[2]
				experiment.controller._yaw = 0.15
				experiment.controller._update_camera(0)
				await _shot("%s_%d_%s" % [season, style, framing[0]])
			experiment.set_mode(2)
			experiment.controller._update_camera(0)
			var aim: Vector3 = (view.point(pond) - view.camera.global_position).normalized()
			experiment.controller._look_yaw = angle_difference(experiment.controller._cab_angle, atan2(aim.z, aim.x))
			experiment.controller._look_pitch = asin(aim.y) - experiment.controller._cab_pitch
			await _shot("%s_%d_cab" % [season, style])
			experiment.set_mode(1)
			if season == "summer":
				for i in 2:
					var source: PackedVector2Array = original[i]
					var profile := Scenery.lake_profile(source, style)
					var triangles := Geometry2D.triangulate_polygon(profile.water).size() / 3
					for outline in profile.bank + profile.deep: triangles += Geometry2D.triangulate_polygon(outline).size() / 3
					metrics.append({"style": style, "lake": i, "vertices": profile.water.size(), "triangles": triangles,
						"area_change_percent": 100 * (Scenery.lake_area(profile.water) / Scenery.lake_area(source) - 1)})
	assert(world.world_state.lakes == original)
	var report := FileAccess.open(output.path_join("geometry.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify(metrics, "\t"))
	print("SHORE_CAPTURE_DONE")
	quit()

func _shot(name: String) -> void:
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	assert(picture.save_png(output.path_join(name + ".png")) == OK)

func _outline(center: Vector2, corners: Array) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for corner in corners: outline.append(center + corner)
	return outline
