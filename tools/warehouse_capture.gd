extends SceneTree
## Real-window capture of the roadside warehouse with loading ramp and a
## stopped flatbed truck across all four seasons (2D and 3D), plus evening
## and winter Christmas in 3D. Uses `view.model_lod_enabled = true`.
##   godot --path . --script res://tools/warehouse_capture.gd -- --out=%TEMP%/vlacky-warehouse
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Warehouse := preload("res://scripts/warehouse.gd")
const Station := preload("res://scripts/station.gd")
const Train := preload("res://scripts/train.gd")
const StationHelpers := preload("res://scripts/station_helpers.gd")
const Cargo := preload("res://scripts/cargo.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
const SEASONS := ["winter", "spring", "summer", "autumn"]
const SIZE := Vector2i(1280, 720)

var _out := ""
var _world
var _view
var _viewport: SubViewport
var _display: TextureRect
var _warehouse: Node2D
var _truck: Node2D


func _initialize() -> void:
	_run.call_deferred()


func _argument(name: String, fallback := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name + "="):
			return arg.trim_prefix(name + "=")
	return fallback


func _run() -> void:
	_out = _argument("--out")
	if _out.is_empty():
		_out = OS.get_environment("TEMP").path_join("vlacky-warehouse")
	if DisplayServer.get_name() == "headless":
		push_error("warehouse_capture.gd requires a real window (no --headless).")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("Could not create " + _out)
		quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	root.size = SIZE
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_world._traffic.set_process(false)
	_world._soundscape.set_enabled(false)
	_world._toolbar.hide()
	_world._set_appearance("light")
	_world._set_day_phase("day")
	_world._set_weather("clear")
	_world._set_christmas(false)
	_world._set_season("summer")
	if _argument("--phase") == "transship":
		await _run_transship()
		return
	# Straight horizontal road so warehouse sits cleanly facing +Z/-Z.
	_world._roads.replace([PackedVector2Array([Vector2(180, 500), Vector2(1180, 500)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()

	_warehouse = Warehouse.new()
	_warehouse.world = _world
	var placed: bool = _warehouse.place_near(Vector2(640, 540))
	if not placed:
		push_error("Warehouse failed to snap beside the road.")
		quit(1)
		return
	_world.add_child(_warehouse)
	_world._features.append(_warehouse)
	_warehouse.refresh()
	# Three crates on the ramp so seating and spacing are easy to inspect.
	for i in 3:
		var crate := Cargo.new()
		if i == 1: crate.produce = "apple"
		elif i == 2: crate.produce = "carrot"
		_warehouse.add_child(crate)
		crate.place(_warehouse, _warehouse.SLOTS[i], false)
		_world._cargo.append(crate)

	# Flatbed truck stopped right beside the loading ramp carrying 1 crate.
	_truck = RoadCar.new()
	_truck.kind = RoadKind.TRUCK
	_truck.color = Color("d66b4e")
	_truck.world = _world
	_world.add_child(_truck)
	_truck.road = _warehouse.road
	_truck.offset = _warehouse.dock_offset
	_truck.direction = _warehouse.direction
	_truck.stopped = true
	_world._cars.append(_truck)
	_world._traffic.bind_car(_truck)
	_truck.pose()
	_truck.refresh_visual()
	var bed_crate := Cargo.new()
	_truck.seats[0].add_child(bed_crate)
	bed_crate.place(_truck.seats[0], Vector2.ZERO, false)
	_truck.seats[0].load_item = bed_crate
	_world._cargo.append(bed_crate)

	_world._traffic.adopt_network()
	var view_size := Vector2(SIZE)
	_world._camera.zoom = Vector2(3.2, 3.2)
	_world._camera.position = _warehouse.position + Vector2(0, -16) - (view_size * 0.5) / _world._camera.zoom if _world._camera.anchor_mode == Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT else _warehouse.position + Vector2(0, -16)
	_world._camera.force_update_scroll()
	await _settle_frames(4)

	# 2D renders of all four seasons.
	for season in SEASONS:
		_world._set_season(season)
		_world._set_day_phase("day")
		_world._set_christmas(false)
		_warehouse.refresh()
		_truck.refresh_visual()
		for c in _world._cargo: c.queue_redraw()
		await _settle_frames(4)
		_save_2d("warehouse_2d_%s.png" % season)

	# Set up 3D SubViewport with real game LOD enabled. Keep `_world` visible
	# so `is_visible_in_tree()` stays true during `WorldView.rebuild()`.
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	_display = TextureRect.new()
	_display.texture = _viewport.get_texture()
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(_display)
	_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await process_frame

	var target: Vector3 = _view.point(_warehouse.position + Vector2(0, -16), 0.45)
	var cam_pos: Vector3 = target + Vector3(2.8, 2.2, -3.8)

	for season in SEASONS:
		await _capture_3d("warehouse_3d_%s.png" % season, season, "day", false, cam_pos, target)
	await _capture_3d("warehouse_3d_evening.png", "summer", "evening", false, cam_pos, target)
	await _capture_3d("warehouse_3d_night.png", "summer", "night", false, cam_pos, target)
	await _capture_3d("warehouse_3d_christmas.png", "winter", "evening", true, cam_pos, target)
	# Close-up shot where the stopped truck renders at LOD 0 right beside the ramp.
	var close_target: Vector3 = _view.point(_warehouse.position + Vector2(0, -24), 0.42)
	var close_cam: Vector3 = close_target + Vector3(1.55, 1.05, -2.05)
	await _capture_3d("warehouse_3d_closeup.png", "summer", "day", false, close_cam, close_target)

	if is_instance_valid(_world): await Support.dispose_world(self, _world)
	await process_frame
	print("WAREHOUSE_CAPTURE_DONE ", _out)
	quit(0)


func _capture_3d(filename: String, season: String, phase: String, christmas: bool, cam_pos: Vector3, target: Vector3) -> void:
	_world._set_season(season)
	_world._set_day_phase(phase)
	_world._set_christmas(christmas)
	await _view.rebuild(_world.world_state)
	_view.sync()
	_view.camera.position = cam_pos
	_view.camera.look_at(target, Vector3.UP)
	if _view.model_lod != null:
		_view.model_lod.update(SIZE.y, true)
	await _settle_frames(5)
	var img: Image = _viewport.get_texture().get_image()
	var path := _out.path_join(filename)
	img.save_png(path)
	print("SAVED ", path)


func _run_transship() -> void:
	# Build a calm transshipment scene: horizontal track above a horizontal road,
	# small station with helpers ON, linked warehouse with ramp crates, train with
	# wagons, flatbed truck stopped at the ramp, and a crate mid-glide between
	# wagon 1 (0.63 m) and warehouse ramp slot 1 (0.32 m).
	_world._select_tool(0)
	var track_pts := PackedVector2Array([Vector2(120, 320), Vector2(1180, 320)])
	var curve := Curve2D.new()
	curve.add_point(track_pts[0])
	curve.add_point(track_pts[1])
	var track := preload("res://scripts/track.gd").new()
	track.use_curve(curve, false)
	_world.add_child(track)
	_world._tracks.append(track)

	_world._roads.replace([PackedVector2Array([Vector2(120, 560), Vector2(1180, 560)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()

	var station := Station.new()
	station.small = true
	station.snap_to(track, track.length() * 0.5, false)
	station.automatic_departure = true
	station.helpers = true
	_world.add_child(station)
	_world._stations.append(station)
	_world._station = station

	_warehouse = Warehouse.new()
	_warehouse.world = _world
	if not _warehouse.place_near(Vector2(650, 515)):
		push_error("Transship warehouse failed to snap beside the road.")
		quit(1)
		return
	_world.add_child(_warehouse)
	_world._features.append(_warehouse)
	_world._refresh_station_stops()
	_warehouse.refresh()

	# Place train with 2 wagons stopped at the station.
	var train := Train.new()
	train.network = _world._network
	train.track = track
	train.add_to_group("trains")
	_world.add_child(train)
	train.setup(track, Color("528b80"), 2)
	var stop_off: float = station.stop_offset_for(train)
	train.restore_parked(stop_off, 1.0, 1.0, train._car_spacing)
	train.stopped = true
	train._waiting_station = station
	train.set_process(false)
	_world._trains.append(train)
	_world._refresh_station_stops()

	# Two resting crates on warehouse ramp + one crate gliding mid-transfer between wagon and ramp.
	for i in [0, 3]:
		var crate := Cargo.new()
		if i == 0: crate.produce = "carrot"
		_warehouse.add_child(crate)
		crate.place(_warehouse, _warehouse.SLOTS[i], false)
		_world._cargo.append(crate)
	var sliding := Cargo.new()
	sliding.produce = "apple"
	_warehouse.add_child(sliding)
	var wagon_local: Vector2 = _warehouse.to_local(train.cars[1].global_position)
	sliding.place(_warehouse, wagon_local, false)
	sliding.slide_to(_warehouse.SLOTS[1], 10.0, Callable(), StationHelpers.WAGON_HEIGHT_3D, Warehouse.RAMP_HEIGHT_3D)
	sliding._settle.custom_step(5.0)
	sliding._settle.pause()
	_world._cargo.append(sliding)

	# Flatbed truck stopped beside warehouse ramp carrying 1 crate.
	_truck = RoadCar.new()
	_truck.kind = RoadKind.TRUCK
	_truck.color = Color("d66b4e")
	_truck.world = _world
	_world.add_child(_truck)
	_truck.road = _warehouse.road
	_truck.offset = _warehouse.dock_offset
	_truck.direction = _warehouse.direction
	_truck.stopped = true
	_world._cars.append(_truck)
	_world._traffic.bind_car(_truck)
	_truck.pose()
	_truck.refresh_visual()
	var bed_crate := Cargo.new()
	_truck.seats[0].add_child(bed_crate)
	bed_crate.place(_truck.seats[0], Vector2.ZERO, false)
	_truck.seats[0].load_item = bed_crate
	_world._cargo.append(bed_crate)
	_world._traffic.adopt_network()

	# 2D capture showing station, linked connector dots, warehouse, train, truck and mid-slide crate.
	var center: Vector2 = (station.global_position + _warehouse.global_position) * 0.5 + Vector2(0, -18)
	_world._camera.zoom = Vector2(1.4, 1.4)
	_world._camera.position = center - (Vector2(SIZE) * 0.5) / _world._camera.zoom if _world._camera.anchor_mode == Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT else center
	_world._camera.force_update_scroll()
	_warehouse.refresh()
	station.queue_redraw()
	_truck.refresh_visual()
	for c in _world._cargo: c.queue_redraw()
	await _settle_frames(4)
	_save_2d("transship_2d.png")

	# 3D captures (summer + winter) with real game LOD enabled.
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	_display = TextureRect.new()
	_display.texture = _viewport.get_texture()
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(_display)
	_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await process_frame

	var target: Vector3 = _view.point((station.global_position + _warehouse.global_position) * 0.5, 0.48)
	var cam_pos: Vector3 = target + Vector3(5.6, 3.6, 5.2)
	await _capture_3d("transship_3d_summer.png", "summer", "day", false, cam_pos, target)
	await _capture_3d("transship_3d_winter.png", "winter", "day", false, cam_pos, target)

	if is_instance_valid(_world): await Support.dispose_world(self, _world)
	await process_frame
	print("TRANSSHIP_CAPTURE_DONE ", _out)
	quit(0)


func _save_2d(filename: String) -> void:
	var img: Image = root.get_texture().get_image()
	var path := _out.path_join(filename)
	img.save_png(path)
	print("SAVED ", path)


func _settle_frames(count: int) -> void:
	for _i in count:
		await process_frame
		await RenderingServer.frame_post_draw
