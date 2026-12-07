extends SceneTree
## Real game pictures of the meadow styles (Scenery.meadow_style 0 round discs, 1 irregular,
## 2 lobed, 3 lobed and calmer): the same cameras and light in spring, summer, autumn,
## winter, at dusk and in fog. High and near overview of open meadow, the meadow beside a
## forest, a field and water, the cab of a train and the view of a car. Needs a window.
##   godot --path . --script res://tools/meadow_capture.gd -- --fixture=regular --out=C:/temp/meadow
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")

var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await create_timer(0.4).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


func _edge_of(geometry, kind: String) -> Vector2:
	# A cell of the kind that touches open meadow.
	for cell in geometry.landscape:
		if geometry.landscape[cell] != kind: continue
		for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not geometry.landscape.has(cell + step): return (Vector2(cell) + Vector2(0.5, 0.5) + Vector2(step) * 0.5) * 48.0
	return Vector2.ZERO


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
	var open: Vector2 = view._ground_plate.get_center() + Vector2(view._ground_plate.size.x * 0.28, view._ground_plate.size.y * 0.3)
	var water := Vector2.ZERO
	if not geometry.lakes.is_empty():
		var lake = geometry.lakes[0]
		water = lake.points[0] if lake is Dictionary else (lake[0] if lake is PackedVector2Array else Vector2.ZERO)
	var views := [["high", open, 34.0, 0.35], ["near", open, 9.0, 0.35], ["forest", _edge_of(geometry, "forest"), 12.0, 0.9], ["field", _edge_of(geometry, "field"), 12.0, 0.9], ["water", water, 12.0, 0.6]]
	var car_index := -1
	for i in experiment._catalog.size():
		if experiment._catalog[i].kind == "car" and car_index < 0: car_index = i
	for style in [0, 1, 2, 3]:
		view.options.meadow_style = style
		for key in ["wash1", "wash2", "wash3"]: view.scenery._meshes.erase(key)
		view.rebuild(world.world_state)
		await create_timer(1.5).timeout
		var tag := "m%d" % style
		var discs := 0
		for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
			if node.multimesh != null and node.multimesh.mesh == view.scenery._mesh("wash" if style > 0 else "flatdisc"): discs += node.multimesh.instance_count
		print("MEADOW style=%d meadow_instances=%d" % [style, discs])
		for state in [["spring", "spring", false, "clear"], ["summer", "summer", false, "clear"], ["autumn", "autumn", false, "clear"], ["winter", "winter", false, "clear"], ["dusk", "summer", true, "clear"], ["fog", "summer", false, "fog"]]:
			world._set_season(state[1])
			world._set_evening(state[2])
			world._set_weather(state[3])
			world._weather_effects._process(1)
			view.sync()
			await create_timer(1.2).timeout
			experiment.set_mode(1)
			var chosen: Array = views if state[0] in ["summer", "autumn", "winter"] else [views[0], views[1]]
			for v in chosen:
				experiment.controller._focus = Experiment.View.point(v[1])
				experiment.controller._distance = v[2]
				experiment.controller._yaw = v[3]
				experiment.controller._update_camera(0)
				view.model_lod.update(root.get_visible_rect().size.y, true)
				await _shot("%s_%s_%s" % [tag, state[0], v[0]])
			if state[0] == "summer":
				experiment.select_train(0)
				experiment.set_mode(2)
				var train = world._trains[0]
				var length: float = train.track.curve.get_baked_length()
				for k in 2:
					train.park_at(length * (0.2 + 0.4 * k))
					await process_frame
					experiment._process(0.0)
					await _shot("%s_summer_cab%d" % [tag, k])
				if car_index >= 0:
					experiment.select_train(car_index)
					experiment.set_mode(2)
					for i in 150: world._traffic.step(1.0 / 60)
					experiment._process(0.0)
					await _shot("%s_summer_car" % tag)
				experiment.set_mode(1)
	quit()
