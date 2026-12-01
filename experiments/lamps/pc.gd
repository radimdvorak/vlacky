extends SceneTree
const Study := preload("res://experiments/lamps/study.gd")

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	AudioServer.set_bus_mute(0, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var study := Study.new()
	var play := false
	var play_smoke := false
	var hybrid_checks := false
	study.fixture = "stress"
	study.measure_seconds = 4.0
	study.warmup_seconds = 1.5
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): study.destination = arg.trim_prefix("--output=")
		if arg.begins_with("--fixture="): study.fixture = arg.trim_prefix("--fixture=")
		if arg.begins_with("--seconds="): study.measure_seconds = float(arg.trim_prefix("--seconds="))
		if arg.begins_with("--warmup="): study.warmup_seconds = float(arg.trim_prefix("--warmup="))
		if arg == "--smoke": study.repeats = 1
		if arg == "--hybrid": study.hybrid_cases = true
		if arg == "--hybrid-checks": hybrid_checks = true
		if arg == "--capture": study.capture_only = true
		if arg == "--play": play = true
		if arg == "--play-smoke": play = true; play_smoke = true
	if study.destination.is_empty(): push_error("Pass --output=<temp directory>"); quit(1); return
	root.add_child(study)
	if hybrid_checks:
		await preload("res://experiments/lamps/hybrid_checks.gd").run(study)
		quit()
		return
	if play:
		var lab := preload("res://experiments/lamps/play.gd").new()
		root.add_child(lab)
		await lab.start(study)
		if play_smoke:
			lab.experiment.world.set_simulation_paused(true)
			lab._replace([])
			var saved := JSON.stringify(Study.Store.capture(lab.experiment.world))
			var camera: Camera3D = lab.experiment.view.camera
			var a := camera.unproject_position(lab.experiment.View.point(Vector2(500, 402)))
			var b := camera.unproject_position(lab.experiment.View.point(Vector2(800, 402)))
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = true
			press.position = a
			root.push_input(press, true)
			await process_frame
			var motion := InputEventMouseMotion.new()
			motion.position = b
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(motion, true)
			await process_frame
			press.pressed = false
			press.position = b
			root.push_input(press, true)
			await process_frame
			assert(lab.poses.size() >= 2, "Real mouse drag should commit a lamp row")
			await create_timer(0.7).timeout
			assert(lab.lamps.active_lights() > 0, "Nearby lamps should light the evening scene")
			var builds: int = lab.experiment.view.geometry_builds
			lab.experiment.world._set_evening(false)
			await create_timer(0.7).timeout
			assert(not lab.lamps._halos.visible and lab.lamps.active_lights() == 0, "Daylight should turn off both pools and real lights")
			assert(lab.experiment.view.geometry_builds == builds, "Lamp switching must not rebuild the world")
			lab.experiment.world._set_evening(true)
			await create_timer(0.7).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(study.destination.path_join("lamp-row.png"))
			lab._undo()
			assert(lab.poses.is_empty(), "One undo removes the entire row")
			assert(saved == JSON.stringify(Study.Store.capture(lab.experiment.world)), "Prototype lamp dragging must not edit the saved game world")
			print("Lamp drag and daylight smoke passed")
			quit()
		return
	var report := await study.run()
	if report.is_empty(): quit(1); return
	var file := FileAccess.open(study.destination.path_join("results.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	study.queue_free()
	await process_frame
	print("Lamp PC experiment complete")
	quit()
