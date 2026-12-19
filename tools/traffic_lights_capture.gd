extends SceneTree
## Real pictures of the automatic traffic lights (Stage C/D): a signalized
## four-way X and three-way T junction with a car and a bus stopped at the
## signals, houses and trees of the regular fixture around them. The X's
## west arm carries an existing footpath zebra (x=550, 100 px from the
## junction), so its two pedestrian signals appear in every picture.
## Overviews in all four seasons, summer night, fog and winter snowfall,
## car and bus cab views at a red light, and the 2D map in four seasons.
## Needs a window (not --headless) and model LOD on, like the game.
##   godot --path . --script res://tools/traffic_lights_capture.gd -- --fixture=regular --output=C:/temp/vlacky-tl-stage-d
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Main := preload("res://scripts/main.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")

var _out := ""
var _experiment
var _world
var _view
var _x_node := -1
var _t_node := -1


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await create_timer(0.5).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	print("SHOT ", name)


func _settle() -> void:
	for i in 300:
		await process_frame
		if not _view.build_running: break
	_view.sync()
	await create_timer(0.6).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw


func _atmosphere(season: String, evening: bool, weather: String) -> void:
	_world._set_season(season)
	_world._set_evening(evening)
	_world._set_weather(weather)
	_view.sync()
	await _settle()


func _overview(focus: Vector2, distance: float, yaw := 0.55) -> void:
	_experiment.set_mode(1)
	_experiment.controller._focus = Experiment.View.point(focus)
	_experiment.controller._distance = distance
	_experiment.controller._yaw = yaw
	_experiment.controller._update_camera(0)
	_view.model_lod.update(root.get_visible_rect().size.y, true)


func _publish_all_red(node: int) -> void:
	var info: Dictionary = _world._roads.signal_nodes[node]
	var arms := PackedInt32Array()
	arms.resize(info.arm_group.size())
	for i in arms.size(): arms[i] = TrafficLights.ASPECT_RED
	_world.world_state.traffic_light_aspects[node] = {"state": TrafficLights.STATE_ALL_RED, "phase": 0, "aspects": arms, "ped_green": {}}
	_world.world_state.traffic_light_revision += 1
	_view.sync()


func _publish_ped_green(green: bool) -> void:
	var entry: Dictionary = _world.world_state.traffic_light_aspects.get(_x_node, {})
	if entry.is_empty(): return
	entry["ped_green"] = {0: green}
	_world.world_state.traffic_light_aspects[_x_node] = entry
	_world.world_state.traffic_light_revision += 1
	_world._roads.refresh_signal_visuals()
	_view.sync()


func _spawn(kind: String, points: Array, color: Color) -> Node2D:
	_world._select_tool(Main.Toolbar.Action.BUS if kind == "bus" else Main.Toolbar.Action.CAR)
	var before: int = _world._cars.size()
	for at in points:
		_world._place_car(at)
		if _world._cars.size() > before: break
	if _world._cars.size() <= before:
		push_error("TL spawn failed for " + kind)
		return null
	var car: Node2D = _world._cars[_world._cars.size() - 1]
	car.color = color
	car.queue_redraw()
	car.stopped = true
	return car


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): _out = arg.trim_prefix("--output=")
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
	if _out.is_empty(): _out = OS.get_environment("TEMP").path_join("vlacky-tl-stage-d")
	DirAccess.make_dir_recursive_absolute(_out)
	_experiment = Experiment.new()
	root.add_child(_experiment)
	for i in 120:
		await process_frame
		if _experiment.ready_for_play: break
	_world = _experiment.world
	_view = _experiment.view
	_world._traffic.set_process(false)
	for train in _world._trains: train.set_process(false)
	_world.set_simulation_paused(true)
	_view.model_lod_enabled = true
	_world._select_tool(Main.Toolbar.Action.HAND)
	# A small picturesque scene on the fixture ground: an X junction among the
	# fixture houses, a T junction south of it on the same vertical road.
	_world._roads.replace([
		PackedVector2Array([Vector2(150, 390), Vector2(1150, 390)]),
		PackedVector2Array([Vector2(650, 140), Vector2(650, 1170)]),
		PackedVector2Array([Vector2(650, 900), Vector2(1250, 900)]),
	])
	_x_node = TrafficLights.junction_at(_world._roads.network, Vector2(650, 390), 24.0)
	_t_node = TrafficLights.junction_at(_world._roads.network, Vector2(650, 900), 24.0)
	print("TL nodes x=%d t=%d" % [_x_node, _t_node])
	print("TL place x=", _world._roads.apply_traffic_light(_x_node))
	print("TL place t=", _world._roads.apply_traffic_light(_t_node))
	# An existing footpath zebra on the X's west arm: the game links it to
	# the signalized junction and adds its two pedestrian signals.
	_world._walkways.replace([PackedVector2Array([Vector2(550, 290), Vector2(550, 490)])])
	_world._traffic.adopt_network()
	_world._traffic.sync_signals()
	var ped_marks := 0
	for mark in _world.world_state.traffic_light_marks:
		if String(mark.get("kind", "vehicle")) == "pedestrian": ped_marks += 1
	print("TL marks=", _world.world_state.traffic_light_marks.size(), " ped_marks=", ped_marks, " aspects=", _world.world_state.traffic_light_aspects.keys())
	for car in _world._cars:
		for seat in car.seats:
			if seat.load_item != null: _world._cargo.erase(seat.load_item)
		car.queue_free()
	_world._cars.clear()
	_world._traffic.adopt_network()
	var car := _spawn("car", [Vector2(470, 403)], Color("c8553d"))
	var bus := _spawn("bus", [Vector2(663, 560), Vector2(663, 640), Vector2(663, 720), Vector2(663, 250)], Color("2e86ab"))
	_spawn("car", [Vector2(900, 887), Vector2(980, 887)], Color("d9a441"))
	for i in 3: _world._traffic.step(0.016)
	car.stopped = true
	bus.stopped = true
	print("TL car at ", car.position, " bus at ", bus.position)
	_view.rebuild(_world.world_state)
	await _settle()
	# Four-seasons day overviews (the controller starts calmly mixed green/red).
	for season in ["summer", "spring", "autumn", "winter"]:
		await _atmosphere(season, false, "clear")
		_overview(Vector2(650, 450), 8.5)
		await _shot("3d_%s_day" % season)
	await _atmosphere("summer", false, "clear")
	_world._set_day_phase("night")
	_view.sync()
	await _settle()
	_overview(Vector2(650, 450), 8.5)
	await _shot("3d_summer_night")
	_world._set_day_phase("day")
	await _atmosphere("summer", false, "fog")
	_overview(Vector2(650, 450), 8.5)
	await _shot("3d_summer_fog")
	await _atmosphere("winter", false, "snow")
	_overview(Vector2(650, 450), 8.5)
	await _shot("3d_winter_snow")
	# Close-ups of the pedestrian signals at the west zebra (564, 390):
	# the fair figure lenses and posts are meant to read at this range.
	await _atmosphere("summer", false, "clear")
	_publish_ped_green(true)
	_overview(Vector2(564, 375), 2.0, 0.0)
	await _shot("3d_ped_closeup")
	await _atmosphere("winter", false, "clear")
	_publish_ped_green(false)
	_overview(Vector2(564, 375), 2.0, 0.0)
	await _shot("3d_ped_closeup_winter")
	await _atmosphere("summer", false, "clear")
	# Cabs stopped at a red light facing the signal post on their arm.
	await _atmosphere("summer", false, "clear")
	_publish_all_red(_x_node)
	_experiment.selected_road_id = car.get_instance_id()
	_experiment.controller.set_mode(1)
	_experiment.controller.set_mode(2, car.get_instance_id())
	_view.sync()
	_experiment.controller._update_camera(0)
	await _shot("3d_car_cab")
	_experiment.selected_road_id = bus.get_instance_id()
	_experiment.controller.set_mode(1)
	_experiment.controller.set_mode(2, bus.get_instance_id())
	_view.sync()
	_experiment.controller._update_camera(0)
	await _shot("3d_bus_cab")
	# The 2D map in four seasons.
	_experiment.controller.set_mode(1)
	_experiment.set_mode(0)
	await create_timer(1.0).timeout
	_world._set_season("summer")
	_world._camera.zoom = Vector2.ONE * 1.6
	_world._camera.position = Vector2(564, 390) - root.get_visible_rect().size * 0.5 / 1.6
	_world._camera.force_update_scroll()
	_publish_ped_green(true)
	await create_timer(1.0).timeout
	await _shot("2d_ped_closeup")
	for season in ["spring", "summer", "autumn", "winter"]:
		_world._set_season(season)
		# The map camera anchors at its top-left corner: offset back by half
		# the visible world size so (700, 640) ends up screen-centred.
		_world._camera.zoom = Vector2.ONE * 0.6
		_world._camera.position = Vector2(700, 640) - root.get_visible_rect().size * 0.5 / 0.6
		_world._camera.force_update_scroll()
		await create_timer(1.0).timeout
		for i in 3: await process_frame
		await RenderingServer.frame_post_draw
		print("TL 2d camera=", _world._camera.get_screen_center_position(), " zoom=", _world._camera.zoom)
		await _shot("2d_%s" % season)
	print("TL capture done -> ", _out)
	quit()
