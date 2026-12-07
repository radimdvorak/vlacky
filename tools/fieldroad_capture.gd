extends SceneTree
## Real game pictures of fields and road edges for the original look (field 0, road 0), the
## painted fields and shoulders (1, 1) and the uneven ones (2, 2): same cameras and light in
## spring, summer, autumn, winter, at dusk and in fog. A field from close by, from the cab and
## in the overview; a road between meadow and forest, a junction, a road beside the railway, a
## level crossing and the car driver's view. Needs a window (not --headless).
##   godot --path . --script res://tools/fieldroad_capture.gd -- --fixture=regular --out=C:/temp/fr
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const View := preload("res://scripts/view3d/world_view.gd")

var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await create_timer(0.4).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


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
	var field := Vector2.ZERO
	var forest_cell := Vector2i.ZERO
	var field_cells: Array = []
	for cell in geometry.landscape:
		if geometry.landscape[cell] == "field": field_cells.append(cell)
	field_cells.sort_custom(func(a, b): return a.x + a.y * 1000 < b.x + b.y * 1000)
	if not field_cells.is_empty(): field = (Vector2(field_cells[field_cells.size() / 2]) + Vector2(0.5, 0.5)) * 48.0
	var crossing := Vector2.ZERO
	for feature in geometry.features:
		if feature.kind == "crossing": crossing = feature.transform.origin; break
	var network = world._roads.network
	var junction := Vector2.ZERO
	for node in network.nodes:
		if node.ports.size() >= 3: junction = node.position; break
	# A road point near a forest cell, and a camera spot on a road for the driver's eye.
	var forest_road := Vector2.ZERO
	var best := INF
	var road_spot: Array = []
	for id in view.infrastructure.road_curves.size():
		var curve: Curve2D = view.infrastructure.road_curves[id]
		for at in range(40, int(curve.get_baked_length()) - 40, 30):
			var p := curve.sample_baked(float(at))
			var near := INF
			for cell in geometry.landscape:
				if geometry.landscape[cell] == "forest": near = minf(near, p.distance_to((Vector2(cell) + Vector2(0.5, 0.5)) * 48.0))
			if near < best:
				best = near
				forest_road = p
				road_spot = [view.point(p), view.point(curve.sample_baked(float(at + 30))) - view.point(p)]
	var free := Camera3D.new()
	free.fov = 62.0
	free.far = 250.0
	free.near = 0.05
	view.add_child(free)
	var views := [["field_near", field, 6.0, 0.5], ["field_mid", field, 12.0, 0.5], ["road_forest", forest_road, 9.0, 0.7], ["junction", junction, 9.0, 0.4], ["crossing", crossing, 9.0, 0.4], ["overview", field, 26.0, 0.35]]
	var configs := [["orig", 0, 0], ["A", 1, 1], ["B", 2, 2]]
	for config in configs:
		view.options.field_style = config[1]
		view.options.road_style = config[2]
		for key in ["fieldtile"]: view.scenery._meshes.erase(key)
		view.rebuild(world.world_state)
		await create_timer(1.5).timeout
		var tag: String = config[0]
		for state in [["spring", "spring", false, "clear"], ["summer", "summer", false, "clear"], ["autumn", "autumn", false, "clear"], ["winter", "winter", false, "clear"], ["dusk", "summer", true, "clear"], ["fog", "summer", false, "fog"]]:
			world._set_season(state[1])
			world._set_evening(state[2])
			world._set_weather(state[3])
			world._weather_effects._process(1)
			view.sync()
			await create_timer(1.2).timeout
			experiment.set_mode(1)
			free.current = false
			view.camera.make_current()
			var chosen: Array = views if state[0] in ["summer", "winter"] else [views[0], views[2], views[5]]
			for v in chosen:
				experiment.controller._focus = Experiment.View.point(v[1])
				experiment.controller._distance = v[2]
				experiment.controller._yaw = v[3]
				experiment.controller._update_camera(0)
				view.model_lod.update(root.get_visible_rect().size.y, true)
				await _shot("%s_%s_%s" % [tag, state[0], v[0]])
			if state[0] in ["summer", "winter"] and not road_spot.is_empty():
				var ahead: Vector3 = road_spot[1].normalized()
				free.global_position = road_spot[0] + Vector3(0, 0.42, 0) - ahead * 3.0
				free.look_at(road_spot[0] + Vector3(0, 0.3, 0) + ahead * 3.0, Vector3.UP)
				free.make_current()
				await _shot("%s_%s_driver" % [tag, state[0]])
				view.camera.make_current()
	quit()
