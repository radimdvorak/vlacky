extends SceneTree
## Picture A/B of the tree crown silhouette: the same camera, light and instant of
## the level change for crowns as baked (0), half-way widened (0.5) and fully widened
## (1). Zoom 4 to 30 units over a forest, the cab of a train passing trees, the car
## driver's view, a dense forest, in summer, winter and at dusk. Also prints the
## outline of each level after the change. Needs a window (not --headless).
##   godot --path . --script res://tools/lod_silhouette_capture.gd -- --fixture=regular --out=C:/temp/sil
const Experiment := preload("res://experiments/view3d/experiment.gd")
const ModelLOD := preload("res://scripts/view3d/model_lod.gd")

var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await create_timer(0.5).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


func _hull(points: PackedVector2Array) -> float:
	var hull := Geometry2D.convex_hull(points)
	var area := 0.0
	for i in hull.size():
		var a := hull[i]
		var b := hull[(i + 1) % hull.size()]
		area += a.x * b.y - b.x * a.y
	return absf(area) * 0.5


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	var experiment := Experiment.new()
	root.add_child(experiment)
	for i in 80:
		await process_frame
		if experiment.ready_for_play: break
	var world = experiment.world
	var view = experiment.view
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	world.set_simulation_paused(true)
	view.painted_shadows = true
	view.model_lod_enabled = true
	var geometry = view.scenery.geometry
	var focus := Vector2.ZERO
	var count := 0
	for cell in geometry.landscape:
		if geometry.landscape[cell] == "forest":
			focus += (Vector2(cell) + Vector2(0.5, 0.5)) * 48.0
			count += 1
	focus /= maxf(1.0, count)
	var height := root.get_visible_rect().size.y
	var car_index := -1
	for i in experiment._catalog.size():
		if experiment._catalog[i].kind == "car" and car_index < 0: car_index = i
	for blend in [0.0, 0.5, 1.0]:
		view.options.silhouette = blend
		view.model_lod.templates.clear()
		view.rebuild(world.world_state)
		await create_timer(1.5).timeout
		var tag := "s%03d" % int(blend * 100)
		var areas := []
		for lod in 3:
			var box: AABB = view.model_lod.mesh("tree", Color.WHITE, lod).mesh.get_aabb()
			areas.append("lod%d %.3f x %.3f" % [lod, box.size.x, box.size.z])
		print("OUTLINE blend=%.1f %s" % [blend, areas])
		for state in [["summer", "summer", false], ["winter", "winter", false], ["dusk", "summer", true]]:
			world._set_season(state[1])
			world._set_evening(state[2])
			view.sync()
			await create_timer(1.0).timeout
			experiment.set_mode(1)
			var distances: Array = [4.0, 6.0, 8.0, 10.0, 12.0, 14.0, 17.0, 20.0, 24.0, 30.0] if state[0] == "summer" else [6.0, 10.0, 17.0]
			for d in distances:
				experiment.controller._focus = Experiment.View.point(focus)
				experiment.controller._distance = d
				experiment.controller._yaw = 0.35
				experiment.controller._update_camera(0)
				view.model_lod.update(height, true)
				await _shot("%s_%s_zoom_%02d" % [tag, state[0], int(d)])
			if state[0] != "summer": continue
			# A train passing: the cab at several places along the first track.
			experiment.select_train(0)
			experiment.set_mode(2)
			var train = world._trains[0]
			var length: float = train.track.curve.get_baked_length()
			for k in 6:
				train.park_at(length * (0.08 + 0.15 * k))
				await process_frame
				experiment._process(0.0)
				view.model_lod.update(height, true)
				await _shot("%s_cab_%d" % [tag, k])
			if car_index >= 0:
				experiment.select_train(car_index)
				experiment.set_mode(2)
				for k in 3:
					for i in 90: world._traffic.step(1.0 / 60)
					experiment._process(0.0)
					view.model_lod.update(height, true)
					await _shot("%s_car_%d" % [tag, k])
			experiment.set_mode(1)
			# A dense forest from low and from higher up.
			for d in [7.0, 11.0]:
				experiment.controller._focus = Experiment.View.point(focus + Vector2(120, 0))
				experiment.controller._distance = d
				experiment.controller._yaw = 1.2
				experiment.controller._update_camera(0)
				view.model_lod.update(height, true)
				await _shot("%s_dense_%02d" % [tag, int(d)])
	quit()
