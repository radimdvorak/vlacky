extends SceneTree
## Real pictures of the train switch routes: the 2D map gold route, the
## 3D gold rails overhead set straight and to the branch, in all four
## seasons, at night, and the cab view before the switch with the
## "Kam pojedeme?" arrows. Needs a window (not --headless).
##   godot --path . --script res://tools/train_ways_capture.gd -- --out=C:/temp/vlacky-train-ways
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
var _world
var _view
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count: await process_frame


func _shot(name: String) -> void:
	await create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	print("SHOT ", name)


func _screen(point: Vector2) -> Vector2:
	return _world.get_canvas_transform() * point


func _mouse(pressed: bool, pos: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = pos
	root.push_input(event, true)


func _stroke(points: Array) -> void:
	_mouse(true, _screen(points[0]))
	for point in points.slice(1):
		var motion := InputEventMouseMotion.new()
		motion.position = _screen(point)
		root.push_input(motion, true)
	_mouse(false, _screen(points[-1]))
	await _frames(3)


func _settled_view() -> void:
	for i in 1200:
		await process_frame
		if not _view.preparing and i > 5:
			await _frames(6)
			return
	push_warning("view never settled")


func _set_season(season: String) -> void:
	_world._set_season(season)
	_world.world_state.notify_edited()
	for i in 3600:
		await process_frame
		if i > 5 and not _view.preparing and _view.view.season == season and not _view.view.needs_build(_world.world_state):
			await _frames(6)
			return
	push_warning("season never settled: " + season)


func _set_route(junction, route: int) -> void:
	junction.selected = route
	junction._process(1.0)
	await _frames(6)
	var routes: Dictionary = _view.view._switch_routes.get(junction.get_instance_id(), {})
	if not routes.is_empty():
		print("ROUTE ", route, " straight_visible=", routes.straight.visible, " branch_visible=", routes.branch.visible)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
	if _out == "":
		_out = OS.get_environment("TEMP").path_join("vlacky-train-ways")
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(1280, 720)
	_world = await Support.fresh_world(self, null)
	_world._traffic.set_process(false)
	await _stroke([Vector2(200, 430), Vector2(1150, 430)])
	await _stroke([Vector2(800, 430), Vector2(950, 300), Vector2(1150, 200)])
	Support.settle_animations(self)
	var stem = _world._tracks[0]
	var junction = _world._switches[0]
	junction.selected = 1
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(stem, Color("c73e2e"), 2)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	train.park_at(192.0)
	print("WORLD junction=", junction.position, " offset=", junction.ports[0].offset, " trains=", _world._trains.size())
	# The 2D map for comparison, anchored on the switch.
	_world._set_view_anchor(junction.position, Vector2(640, 360), 1.4)
	await _frames(6)
	await _shot("01_map_summer_straight")
	# Into 3D overhead over the switch, with model LOD on.
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	_view = _world.view_mode
	_view.view.model_lod_enabled = true
	_view.view.painted_shadows = true
	await _settled_view()
	await _view.view.rebuild(_world.world_state)
	await _settled_view()
	_view._focus = _view.view.point(junction.position)
	_view._distance = 8.0
	_view._yaw = 0.0
	_view._snap = true
	await _frames(8)
	_world._set_season("summer")
	_world.world_state.notify_edited()
	await _set_season("summer")
	await _set_route(junction, 1)
	await _shot("02_overhead_summer_straight")
	await _set_route(junction, 2)
	await _shot("03_overhead_summer_branch")
	await _set_season("winter")
	await _set_route(junction, 1)
	await _shot("04_overhead_winter_straight")
	await _set_season("spring")
	await _set_route(junction, 2)
	await _shot("05_overhead_spring_branch")
	await _set_season("autumn")
	await _set_route(junction, 1)
	await _shot("06_overhead_autumn_straight")
	_world._set_appearance("dark")
	_world._set_day_phase("night")
	await _frames(10)
	await _set_route(junction, 2)
	await _shot("07_overhead_night_branch")
	_world._set_appearance("light")
	_world._set_day_phase("day")
	await _set_season("summer")
	await _set_route(junction, 1)
	# Cab view before the switch: the arrows offer both routes.
	_view.set_mode(ViewMode.CAB, train.cars[0].get_instance_id())
	for i in 120:
		await process_frame
		if _view._way_arrows != null and _view._way_arrows.visible:
			break
	print("CAB arrows_visible=", _view._way_arrows.visible if _view._way_arrows != null else "none", " offer=", str(_world.vehicle_way(train.cars[0].get_instance_id())))
	await _frames(10)
	await _shot("08_cab_summer_arrows")
	await Support.dispose_world(self, _world)
	print("TRAIN_WAYS_CAPTURE_DONE ", _out)
	quit(0)
