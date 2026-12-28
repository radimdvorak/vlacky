extends "res://tools/driving_assist_capture.gd"
## Real-window capture of muddy vehicles and of the wash at the filling station in the
## complete game: a car, a bus and a truck with little and with full mud, their far levels
## of detail, the station from two sides, a wash from outside, from the cab and on the map.
##   godot --path . --script res://tools/wash_capture.gd -- --out=%TEMP%/vlacky-wash-renders
## `--seasons=winter,summer`, `--phases=day,evening,night`, `--screen=narrow`, `--turn=2.4`
## (the station and its road turned),
## `--shadows=painted` or `fake` and `--shots=low,full` choose the pictures.
const Fuel := preload("res://scripts/fuel_station.gd")
const RailFeature := preload("res://scripts/rail_feature.gd")
const SHOTS := "low,full,lod1,lod2,station,behind,wash,wash_long,shine,cab,glint_cab,glint,chase,map"
const COLORS := {"car": Color("d66b4e"), "bus": Color("4f86c6"), "truck": Color("6f9e5b")}

var _cars := {}
var _station: Node2D
var _view


func _run() -> void:
	_out = _argument("--out", OS.get_environment("TEMP").path_join("vlacky-wash-renders"))
	if DisplayServer.get_name() == "headless":
		push_error("wash_capture.gd requires a real window (no --headless).")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	AudioServer.set_bus_mute(0, true)
	_world = await Support.fresh_world(self, null)
	var screen := _argument("--screen", "tablet")
	root.size = SCREENS[screen]
	_world.automatic_updates_enabled = false
	for part in [_world._traffic, _world._helpers, _world._parking]: part.set_process(false)
	_world._soundscape.set_enabled(false)
	_world._set_appearance(_argument("--theme", "light"))
	_world._set_weather("clear")
	_world._set_christmas(false)
	var turn := float(_argument("--turn", "0"))
	var along := Vector2.from_angle(turn)
	_world._roads.replace([PackedVector2Array([Vector2(1000, 800) - along * 700.0, Vector2(1000, 800) + along * 700.0])])
	_world._roads.prepare_network()
	var house := RailFeature.new()
	house.kind = "cottage"
	house.world = _world
	house.position = Vector2(1000, 800) + along * 330.0 + along.orthogonal() * -110.0
	_world.add_child(house)
	_world._features.append(house)
	_station = Fuel.new()
	_station.world = _world
	_world.add_child(_station)
	if not _station.place_near(Vector2(1000, 800) + along.orthogonal() * 40.0): push_error("No place for the station.")
	_world._features.append(_station)
	for kind in COLORS:
		var car := RoadCar.new()
		car.kind = kind
		car.color = COLORS[kind]
		car.world = _world
		car.road = 0
		car.offset = 100.0 + 90.0 * _cars.size()
		_world.add_child(car)
		_world._cars.append(car)
		_cars[kind] = car
	_world._traffic.adopt_network()
	_world.set_view_mode(ViewMode.LANDSCAPE)
	_view = _world.view_mode
	await _settled(_view)
	_view.view.model_lod_enabled = true
	match _argument("--shadows"):
		"painted":
			_view.view.use_painted_shadows()
		"fake": _world.set_shadows_3d(false)
	for season in _argument("--seasons", "summer").split(","):
		for phase in _argument("--phases", "day").split(","):
			_world._set_season(season)
			_world._set_day_phase(phase)
			await _shoot_all("%s_%s_%s_" % [season, phase, screen] + ("turned_" if turn != 0.0 else "") + _argument("--shadows"), _argument("--shots", SHOTS).split(","))
	await Support.dispose_world(self, _world)
	print("WASH_CAPTURE_DONE ", _out)
	quit(0)


func _shoot_all(label: String, shots: PackedStringArray) -> void:
	_world.request_free_drive_stop(false)
	# From the map the view is built again for the new season.
	_world.set_view_mode(ViewMode.MAP)
	await _frames(2)
	_world.set_view_mode(ViewMode.LANDSCAPE)
	await _settled(_view)
	await _frames(6)
	if _view.view.painted_shadows:
		await _view.view.rebuild(_world.world_state)
		_view.apply_shadows()
		await create_timer(2.0).timeout
		print("painted shadow tiles: ", _view.view.ground_shadows.nodes.size())
	var meadow: Vector2 = _station.to_global(Vector2(-40, -230))
	var shown := {"low": 0.3, "full": 1.0, "lod1": 1.0, "lod2": 1.0}
	_view.set_process(false)
	for shot in shown:
		if shot not in shots: continue
		var i := 0
		for kind in _cars:
			_put(kind, meadow + Vector2(48, -28) * (i - 1), -0.15, shown[shot])
			i += 1
		# Farther away the middle of the picture is cut out.
		var back: float = {"lod1": 3.2, "lod2": 9.0}.get(shot, 1.0)
		await _outside(label + shot, meadow, Vector3(1.5, 1.2, 2.6) * back, 0.3, 48.0, back)
	var stall := func(slot: int) -> Vector2: return _station.to_global(Fuel.stall_center(slot))
	for shot in ["station", "behind", "wash", "wash_long", "shine"]:
		if shot not in shots: continue
		_world._car_wash.clear()
		var long: bool = shot in ["wash_long", "station"]
		_put("truck" if long else "car", stall.call(0) + (Vector2(0, -2) if long else Vector2.ZERO).rotated(_station.rotation), _station.rotation, 0.9)
		_put("bus", (stall.call(1) if long else _station.to_global(Vector2(-300, -35))) + (Vector2(0, -2) if long else Vector2.ZERO).rotated(_station.rotation), _station.rotation, 0.9)
		_put("car" if long else "truck", _station.to_global(Vector2(330, -35)), _station.rotation, 0.0)
		if shot not in ["station", "behind"]:
			var wanted := 2.6
			for i in int((9.5 if shot == "shine" else wanted) / 0.05):
				_world._car_wash.step(0.05, null)
				if shot == "shine" and _cars.car.shine > 0.0 and _cars.car.shine < 0.72: break
		var away := {"behind": Vector3(1.6, 1.3, 2.9), "station": Vector3(-1.7, 1.5, -3.6)}
		await _outside(label + shot, _station.to_global(Vector2(-8 if long or shot in away else 22, 0)), Basis(Vector3.UP, -_station.rotation) * away.get(shot, Vector3(-1.5, 0.75, -2.5) if long else Vector3(-1.0, 0.55, -1.5)), 0.5 if long or shot in away else 0.25, 50.0)
	_view.set_process(true)
	for car in _cars.values(): car.mud = 0.0
	_world._car_wash.clear()
	var driven := _argument("--drive", "car")
	_view.set_mode(ViewMode.CAB, _cars[driven].get_instance_id())
	await _settled(_view)
	_world.request_free_drive_start(_cars[driven].get_instance_id())
	_view._resize()
	for shot in ["chase", "cab"]:
		if shot not in shots: continue
		_world.set_chase_camera(shot == "chase")
		_put(driven, _station.to_global(Vector2(22, -35) + (Vector2(-170, 0) if shot == "chase" else Vector2(0, 33))), _station.rotation, 0.9)
		_world._free_drive.drive_speed = 0.0
		if shot == "cab":
			for i in 50: _world._car_wash.step(0.05, _cars[driven])
		_view._snap = true
		for i in 60: await process_frame
		_view._snap = true
		await _frames(3)
		_save(label + shot + "_" + driven)
	# The end of a wash: the glint on the windscreen, and behind the vehicle once it has left.
	for shot in ["glint_cab", "glint"]:
		if shot not in shots: continue
		_world.set_chase_camera(shot == "glint")
		_put(driven, _station.to_global(Vector2(22, -2) if shot == "glint_cab" else Vector2(150, -35)), _station.rotation, 0.0)
		_world._free_drive.drive_speed = 0.0
		_view._snap = true
		await _frames(20)
		_view._snap = true
		_cars[driven].shine = 0.62
		await _frames(3)
		_save(label + shot + "_" + driven)
	_world.request_free_drive_stop(false)
	if "map" in shots:
		_put("truck", stall.call(0), _station.rotation, 0.9)
		for i in 50: _world._car_wash.step(0.05, null)
		_put("bus", _station.to_global(Vector2(60, 100)), 0.2, 0.3)
		_put("car", _station.to_global(Vector2(-30, 100)), -0.3, 1.0)
		_world.set_view_mode(ViewMode.MAP)
		var camera: Camera2D = _world._camera
		camera.zoom = Vector2.ONE * 3.2
		camera.position = _station.to_global(Vector2(0, 30)) - Vector2(root.size) * 0.5 / camera.zoom
		camera.force_update_scroll()
		_world._car_wash_2d.sync()
		await _frames(8)
		_save(label + "map")


func _put(kind: String, at: Vector2, angle: float, mud: float) -> void:
	var car = _cars[kind]
	car.position = at
	car.rotation = angle
	car.road = -1
	car.support_road = -1
	car.stopped = true
	car.mud = mud
	car.foam = 0.0
	car.shine = 0.0
	car.refresh_visual()


## A picture from `away` metres of a point on the ground, `up` above it.
func _outside(name: String, at: Vector2, away: Vector3, up: float, fov: float, cut := 1.0) -> void:
	_view.view.sync(0.001)
	var camera: Camera3D = _view.view.camera
	var before := camera.fov
	camera.fov = fov
	var target: Vector3 = _view.view.point(at, up)
	camera.global_position = target + away
	camera.look_at(target)
	_view._snap = true  # The level of detail of this picture at once.
	_view._finish_camera(0.016)
	_view.view.sync(0.001)
	_view._controls.hide()
	await _frames(3)
	_save(name, cut)
	print(name, " lod ", _cars.values().map(func(car): return _view.view.models[car.get_instance_id()].get_meta("lod_level", -1)))
	_view._controls.show()
	camera.fov = before


func _save(name: String, cut := 1.0) -> void:
	var image := root.get_texture().get_image()
	if cut > 1.0:
		var size := Vector2i(Vector2(image.get_size()) / cut)
		image = image.get_region(Rect2i((image.get_size() - size) / 2, size))
		image.resize(root.size.x, root.size.y)
	image.save_png(_out.path_join(name + ".png"))
