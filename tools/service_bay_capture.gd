extends SceneTree
## Real-window capture of the Free Drive bay glow: a bus at a stop and a truck at
## a warehouse, approaching (amber) and ready (green-gold), in 2D and 3D across
## all four seasons, plus evening and night. Uses `view.model_lod_enabled = true`.
##   godot --path . --script res://tools/service_bay_capture.gd -- --out=%TEMP%/vlacky-stagec-renders
## `--seasons=winter,summer` limits the seasons (several runs can share the work).
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const Hud := preload("res://scripts/view3d/driving_hud.gd")
const Warehouse := preload("res://scripts/warehouse.gd")
const BusStop := preload("res://scripts/bus_stop.gd")
const Cargo := preload("res://scripts/cargo.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
const SIZE := Vector2i(1280, 720)

var _out := ""
var _world
var _view
var _viewport: SubViewport
var _display: TextureRect
var _hud


func _initialize() -> void:
	_run.call_deferred()


func _argument(name: String, fallback := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name + "="): return arg.trim_prefix(name + "=")
	return fallback


func _run() -> void:
	_out = _argument("--out", OS.get_environment("TEMP").path_join("vlacky-stagec-renders"))
	if DisplayServer.get_name() == "headless":
		push_error("service_bay_capture.gd requires a real window (no --headless).")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	AudioServer.set_bus_mute(0, true)
	root.size = SIZE
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._soundscape.set_enabled(false)
	_world._toolbar.hide()
	_world._set_appearance("light")
	_world._set_weather("clear")
	_world._set_christmas(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 500), Vector2(1500, 500)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	var stop := BusStop.new()
	var ramp := Warehouse.new()
	for feature in [stop, ramp]:
		feature.world = _world
		_world.add_child(feature)
		if not feature.place_near(Vector2(480 if feature == stop else 1050, 540)):
			push_error("The %s failed to snap beside the road." % feature.kind)
			quit(1)
			return
		_world._features.append(feature)
	for i in 2:
		_world._place_person(stop.to_global(stop.SEATS[i]))
		var crate := Cargo.new()
		ramp.add_child(crate)
		crate.place(ramp, ramp.SLOTS[i], false)
		_world._cargo.append(crate)
	var vehicles := {}
	for kind in ["bus", RoadKind.TRUCK]:
		var vehicle := RoadCar.new()
		vehicle.kind = kind
		vehicle.color = Color("e6a543") if kind == "bus" else Color("d66b4e")
		vehicle.world = _world
		vehicle.road = 0
		vehicle.offset = 100.0 if kind == "bus" else 800.0
		_world.add_child(vehicle)
		_world._cars.append(vehicle)
		vehicles[kind] = vehicle
	_world._traffic.adopt_network()
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(_viewport)
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	_display = TextureRect.new()
	_display.texture = _viewport.get_texture()
	_display.size = Vector2(SIZE)
	_display.hide()
	layer.add_child(_display)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	_hud = Hud.new()
	_hud.hide()
	layer.add_child(_hud)
	await process_frame
	var looks: Array = []
	for season in _argument("--seasons", "winter,spring,summer,autumn").split(","): looks.append([season, "day"])
	if _argument("--phases", "yes") == "yes": looks.append_array([["winter", "evening"], ["summer", "night"]])
	for look in looks:
		_world._set_season(look[0])
		_world._set_day_phase(look[1])
		await _view.rebuild(_world.world_state)
		for kind in ["bus", RoadKind.TRUCK]:
			for ready in [false, true]: await _capture(vehicles[kind], stop if kind == "bus" else ramp, ready, look)
	await Support.dispose_world(self, _world)
	print("SERVICE_BAY_CAPTURE_DONE ", _out)
	quit(0)


func _capture(vehicle: Node2D, place: Node2D, ready: bool, look: Array) -> void:
	var drive = _world._free_drive
	if not vehicle.free_drive: _world.request_free_drive_start(vehicle.get_instance_id())
	var bay: Vector2 = place.to_global(Vector2(0, -place.SIDE))
	vehicle.position = bay - Vector2(6 if ready else 105, 0)
	vehicle.rotation = 0.0
	vehicle.speed = 0.0
	drive.drive_speed = 0.0
	drive.step(0.001)
	var name := "%s_%s_%s%s" % ["bus" if vehicle.kind == "bus" else "truck", "ready" if ready else "approach", look[0], "" if look[1] == "day" else "_" + look[1]]
	var camera: Camera2D = _world._camera
	camera.zoom = Vector2.ONE * 3.2
	var focus := bay + Vector2(-35, 14)
	camera.position = focus - Vector2(SIZE) * 0.5 / camera.zoom if camera.anchor_mode == Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT else focus
	camera.force_update_scroll()
	_world.queue_redraw()
	await _frames(3)
	root.get_texture().get_image().save_png(_out.path_join("2d_%s.png" % name))
	# Exactly the free-drive chase camera (`ViewMode._update_camera`).
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.sync()
	var back: float = ViewMode.CHASE_DISTANCE[vehicle.kind]
	var height: float = ViewMode.CHASE_HEIGHT[vehicle.kind]
	var pivot: Vector3 = _view.point(vehicle.position, height * 0.45)
	var lift := deg_to_rad(18)
	_view.camera.position = pivot + Vector3(-back * cos(lift), back * sin(lift) + height, 0.0)
	_view.camera.look_at(pivot + Vector3(back * 0.5, 0, 0), Vector3.UP)
	_view.model_lod.update(SIZE.y, true)
	_display.show()
	_hud.layout(Vector2(SIZE), 1.0, 0.0)
	_hud.set_active(true, drive)
	_hud.step(0.016)
	await _frames(3)
	root.get_texture().get_image().save_png(_out.path_join("3d_%s.png" % name))
	_hud.set_active(false)
	_display.hide()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
