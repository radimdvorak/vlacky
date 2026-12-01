extends SceneTree
## Compares the weather fog at full resolution ("engine") and at 70 % of the pixels ("overlay") in the same scene
## (driver's view and two overview heights; the simulation is paused so every pair
## shows the same picture). Writes PNGs and prints the mean and the largest
## difference per pair. Needs a window (not --headless).
##   godot --path . --script res://tools/fog_capture.gd -- --out=C:/temp/fog
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Comparison := preload("res://experiments/view3d/comparison.gd")


func _initialize() -> void:
	_run.call_deferred()


func _shot(path: String) -> Image:
	await create_timer(1.2).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(path)
	return image


func _run() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	var experiment := Experiment.new()
	root.add_child(experiment)
	for i in 60:
		await process_frame
		if experiment.ready_for_play: break
	var world = experiment.world
	var view = experiment.view
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	world.set_simulation_paused(true)
	view.painted_shadows = true
	view.rebuild(world.world_state)
	var car_index := -1
	for i in experiment._catalog.size():
		if experiment._catalog[i].kind == "car": car_index = i
	var views := ["driver", "near", "wide"]
	for name in views:
		if name == "driver":
			experiment.select_train(car_index)
			experiment.set_mode(2)
		else:
			experiment.set_mode(1)
			Comparison.camera_pose(experiment.controller, "near" if name == "near" else "static", 0.0)
		var images := {}
		for state in ["clear", "engine", "overlay"]:
			world._set_weather("clear" if state == "clear" else "fog")
			world._weather_effects._process(1)
			experiment.controller.render_factor = {"clear": 1.0, "engine": 1.0, "overlay": 0.7}[state]
			experiment.controller._refresh_factor()
			view._environment_key = []
			view.sync()
			experiment.controller._update_camera(0)
			images[state] = await _shot(out.path_join("%s_%s.png" % [name, state]))
		var a: Image = images["engine"]
		var b: Image = images["overlay"]
		var sum := 0.0
		var worst := 0
		var count := 0
		var signed := Vector3.ZERO
		for y in range(140, 550):
			for x in a.get_width():
				var p := a.get_pixel(x, y)
				var q := b.get_pixel(x, y)
				var d := maxi(maxi(absi(roundi((p.r - q.r) * 255)), absi(roundi((p.g - q.g) * 255))), absi(roundi((p.b - q.b) * 255)))
				sum += d
				worst = maxi(worst, d)
				signed += Vector3(q.r - p.r, q.g - p.g, q.b - p.b) * 255.0
				count += 1
		print("FOG_DIFF %s mean %.2f max %d signed %s" % [name, sum / count, worst, signed / count])
	quit()
