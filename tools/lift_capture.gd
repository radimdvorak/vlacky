extends "res://tools/driving_assist_capture.gd"
## Real-window capture of a lift in Free Drive in the complete game: the invitation with
## its amber circle, the arrow on the road, before a junction, in the meadow and by the
## green circle, the passenger's portrait, the cab, and both circles on the map.
##   godot --path . --script res://tools/lift_capture.gd -- --out=%TEMP%/vlacky-lift-renders
## `--seasons=winter,summer`, `--phases=day,evening,night`, `--screen=narrow` and
## `--shots=invite,ahead` choose the pictures (runs may go side by side). `--goal=observatory`
## puts an observatory in place of the playground (with `--phases=evening` or `night`).
const Playground := preload("res://scripts/playground.gd")
const Observatory := preload("res://scripts/observatory.gd")
const RailFeature := preload("res://scripts/rail_feature.gd")
const Cargo := preload("res://scripts/cargo.gd")
const SHOTS := "invite,ahead,turn,back,meadow,goal,cab_ahead,cab_turn,cab_goal,map_invite,map_goal"
## Where the car stands and how it is turned.
const PLACES := {"ahead": [Vector2(780, 413), 0.0], "turn": [Vector2(1010, 413), 0.0], "back": [Vector2(1400, 413), 0.0], "meadow": [Vector2(1500, 720), 2.0], "goal": [Vector2(1087, 1035), PI * 0.5]}

var _car: Node2D
var _figure: Node2D


func _run() -> void:
	_out = _argument("--out", OS.get_environment("TEMP").path_join("vlacky-lift-renders"))
	if DisplayServer.get_name() == "headless":
		push_error("lift_capture.gd requires a real window (no --headless).")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	AudioServer.set_bus_mute(0, true)
	_world = await Support.fresh_world(self, null)
	var screen := _argument("--screen", "tablet")
	root.size = SCREENS[screen]
	_world.automatic_updates_enabled = false
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._soundscape.set_enabled(false)
	_world._set_appearance(_argument("--theme", "light"))
	_world._set_weather("clear")
	_world._set_christmas(false)
	_build()
	_world.set_view_mode(ViewMode.LANDSCAPE)
	var view = _world.view_mode
	await _settled(view)
	view.view.model_lod_enabled = true
	for season in _argument("--seasons", "summer").split(","):
		for phase in _argument("--phases", "day").split(","):
			_world._set_season(season)
			_world._set_day_phase(phase)
			await _shoot_all(view, "%s_%s_%s_" % [season, phase, screen])
	await Support.dispose_world(self, _world)
	print("LIFT_CAPTURE_DONE ", _out)
	quit(0)


func _build() -> void:
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(2100, 400)]), PackedVector2Array([Vector2(1100, 400), Vector2(1100, 1500)])])
	_world._roads.prepare_network()
	if _argument("--goal", "playground") == "observatory": _add(Observatory.new(), Vector2(1250, 1040))
	else:
		_add(Playground.new(), Vector2(1300, 1000))
		var house := RailFeature.new()
		house.kind = "cottage"
		_add(house, Vector2(880, 250))
	for x in range(5, 45):
		for y in [5, 6]: _world._landscape.cells[Vector2i(x, y)] = "forest" if x % 7 < 4 else "field"
	_figure = Cargo.new()
	_figure.character_kind = "person"
	_figure.look = 3
	_world._cargo_layer.add_child(_figure)
	_figure.place(_world._cargo_layer, Vector2(700, 462), false)
	_world._cargo.append(_figure)
	_car = RoadCar.new()
	_car.kind = "car"
	_car.color = Color("2e86ab")
	_car.world = _world
	_car.road = 0
	_car.offset = 200.0
	_world.add_child(_car)
	_world._cars.append(_car)
	_world._traffic.adopt_network()


func _add(feature: Node2D, at: Vector2) -> void:
	feature.world = _world
	feature.position = at
	_world.add_child(feature)
	_world._features.append(feature)


func _shoot_all(view, label: String) -> void:
	_world.request_free_drive_stop(false)
	# From the map the view is built again for the new season.
	_world.set_view_mode(ViewMode.MAP)
	await _frames(2)
	_world.set_view_mode(ViewMode.LANDSCAPE)
	await _settled(view)
	if _figure.get_parent() != _world._cargo_layer:
		_figure.get_parent().load_item = null
		_figure.place(_world._cargo_layer, Vector2(700, 462), false)
	view.set_mode(ViewMode.CAB, _car.get_instance_id())
	await _settled(view)
	if not _world.is_free_drive_active(): _world.request_free_drive_start(_car.get_instance_id())
	view._resize()
	_world.request_free_drive_assist(false)
	_stand(Vector2(300, 413), 0.0)
	_world._lifts.step(0.001)
	_world._lifts._quiet = 0.0
	await _wait_for(func(): return _world._lifts.waiting != null)
	var shots := _argument("--shots", SHOTS).split(",")
	if "invite" in shots: await _shot(view, label + "invite", Vector2(590, 413), 0.0)
	if "map_invite" in shots: await _map(view, label + "map_invite", Vector2(700, 430))
	_stand(_world.world_state.lift_circle.position + Vector2(0, 13), 0.0)
	await _wait_for(func(): return _world._lifts.passenger != null)
	for shot in PLACES:
		var place: Array = PLACES[shot]
		if shot in shots: await _shot(view, label + shot, place[0], place[1])
		if "cab_" + shot in shots:
			_world.set_chase_camera(false)
			await _shot(view, label + "cab_" + shot, place[0], place[1])
			_world.set_chase_camera(true)
	if "map_goal" in shots: await _map(view, label + "map_goal", Vector2(1180, 1080))


func _stand(at: Vector2, angle: float) -> void:
	var drive = _world._free_drive
	_car.position = at
	_car.rotation = angle
	_car.support_road = -1
	drive.support = null
	drive.drive_speed = 0.0
	drive.gas_held = false


func _shot(view, name: String, at: Vector2, angle: float) -> void:
	_stand(at, angle)
	view._snap = true
	for i in 70: await process_frame
	view._snap = true
	await _frames(3)
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


## The map as it is drawn below the 3D view, without ending the drive.
func _map(view, name: String, center: Vector2) -> void:
	var mask := root.canvas_cull_mask
	view._layer.hide()
	view._controls.hide()
	root.canvas_cull_mask = 0xffffffff
	get_nodes_in_group(Cargo.CULLED_FIGURES).map(func(item): item.redraw_after_cull())
	get_nodes_in_group("road_car_culled_draws").map(func(item): item.redraw_after_cull())
	var camera: Camera2D = _world._camera
	camera.zoom = Vector2.ONE * 2.0
	camera.position = center - Vector2(root.size) * 0.5 / camera.zoom
	camera.force_update_scroll()
	_world._landscape.queue_redraw()
	await _frames(8)
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	root.canvas_cull_mask = mask
	view._layer.show()
	view._controls.show()


func _wait_for(ready: Callable) -> void:
	for i in 900:
		await process_frame
		if ready.call(): return
	push_error("The lift did not get this far.")
