extends SceneTree
## Windowed captures of railway signals for visual tuning: 2D red and
## green in all four seasons, evening and night, a zoomed-out map,
## the placement preview, and the 3D view (overhead red/green, winter,
## night and from the locomotive cab). Pictures land in
## %TEMP%/vlacky-train-signals/ and never touch the real save.
## Run (windowed): godot --path . --script res://tools/train_signals_capture.gd
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
var _world
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _frames(count := 3) -> void:
	for i in count: await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var path := _out.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _direct_track(points: Array, closed: bool) -> Main.Track:
	var track := Main.Track.new()
	_world._track_layer.add_child(track)
	var packed := PackedVector2Array()
	for point in points: packed.append(point)
	track.points = packed
	track.finalize(closed)
	_world._tracks.append(track)
	return track


func _ellipse(center: Vector2, radii: Vector2) -> Array:
	var points: Array = []
	for i in 33:
		points.append(center + Vector2(cos(TAU * float(i) / 32.0) * radii.x, sin(TAU * float(i) / 32.0) * radii.y))
	return points


func _signal_at(track, offset: float, heading_sign: float) -> void:
	var centre: Vector2 = track.curve.sample_baked(offset)
	var tangent: Vector2 = track.curve.sample_baked_with_rotation(offset).x.normalized() * heading_sign
	_world._rail_signals.place(centre + Vector2(-tangent.y, tangent.x) * 44.0)


func _train(track, head: float, color: Color, wagons: int, dir := 1.0) -> Node2D:
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(track, color, wagons)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	train.park_at(head)
	train._dir = dir
	train._speed = 0.0
	return train


func _camera_at(center: Vector2, zoom: float) -> void:
	# The 2D camera anchors fixed top-left: position is the view's
	# top-left corner in world units, not its centre.
	_world._camera.zoom = Vector2.ONE * zoom
	_world._camera.position = center - _world.get_viewport_rect().size * 0.5 / zoom
	_world._camera.force_update_scroll()


func _set_cam(target: Vector3, yaw: float, _pitch: float, distance: float) -> void:
	_world.view_mode._focus = target
	_world.view_mode._yaw = deg_to_rad(yaw)
	_world.view_mode._distance = distance
	_world.view_mode._snap = true


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_out = OS.get_environment("TEMP").path_join("vlacky-train-signals")
	DirAccess.make_dir_absolute(_out)
	_world = await Support.fresh_world(self, null)
	var loop := _direct_track(_ellipse(Vector2(640, 380), Vector2(500, 240)), true)
	_world._refresh_station_stops()
	_world._roads.replace([PackedVector2Array([Vector2(1050, 140), Vector2(1050, 660)])])
	# Signals: eastbound (clockwise) on the north-east arc, the south
	# arc and the west arc, plus one facing the other way.
	var north_offset: float = loop.curve.get_closest_offset(Vector2(640, 140))
	_signal_at(loop, north_offset, 1.0)
	_signal_at(loop, loop.length() * 0.38, 1.0)
	_signal_at(loop, loop.length() * 0.68, 1.0)
	_signal_at(loop, loop.length() * 0.82, -1.0)
	var train := _train(loop, north_offset - 300.0, Color("c73e2e"), 2)
	var other := _train(loop, loop.length() * 0.45, Color("2e86ab"), 1)
	other.set_stopped(true)
	_world._rail_signals.evaluate_now()
	# The north signal shows red by hand for the close-ups (the train
	# waits before it although the section is empty).
	_world._rail_signals.tap_index(0)
	await _frames(30)
	var north_point: Vector2 = loop.curve.sample_baked(north_offset)
	_camera_at(north_point + Vector2(-40, 90), 1.35)
	await _frames(3)
	await _shot("01_2d_red_summer")
	_world._set_season("spring")
	await _frames(3)
	await _shot("02_2d_red_spring")
	_world._set_season("autumn")
	await _frames(3)
	await _shot("03_2d_red_autumn")
	_world._set_season("winter")
	await _frames(3)
	await _shot("04_2d_red_winter")
	_world._set_season("summer")
	_world._rail_signals.tap_index(0)
	await _frames(30)
	await _shot("05_2d_green_summer")
	_world._rail_signals.tap_index(0)
	await _frames(30)
	_world._set_day_phase("evening")
	await _frames(3)
	await _shot("06_2d_red_evening")
	_world._set_day_phase("night")
	await _frames(3)
	await _shot("07_2d_red_night")
	_world._set_day_phase("day")
	_world._set_season("winter")
	_world._set_day_phase("night")
	await _frames(3)
	await _shot("08_2d_red_winter_night")
	_world._set_season("summer")
	_world._set_day_phase("day")
	# Placement preview: a valid place with its direction arrow, then
	# a refused one on the crossing road.
	_world._toolbar.activate(Main.Toolbar.Action.TRAIN_SIGNAL)
	_world._placing_signal = true
	var preview_centre: Vector2 = loop.curve.sample_baked(loop.length() * 0.22)
	var preview_tangent: Vector2 = loop.curve.sample_baked_with_rotation(loop.length() * 0.22).x.normalized()
	_world._update_signal_preview(preview_centre + Vector2(-preview_tangent.y, preview_tangent.x) * 44.0)
	_camera_at(preview_centre + Vector2(0, 30), 1.2)
	await _frames(4)
	await _shot("09_preview_valid")
	_world._update_signal_preview(Vector2(1050, 470))
	_camera_at(Vector2(1050, 430), 1.2)
	await _frames(4)
	await _shot("10_preview_refused")
	_world._placing_signal = false
	_world._signal_preview = {}
	_world._snap_hints.set_meta("shown", false)
	# Zoomed-out map with every signal.
	_camera_at(Vector2(640, 380), 0.42)
	await _frames(3)
	await _shot("11_2d_map_zoomed_out")
	# Close-ups on the other sides of a track: below the south arc,
	# and left and right of a straight vertical track.
	var south_point: Vector2 = loop.curve.sample_baked(loop.length() * 0.68)
	for mark in _world.world_state.rail_signal_marks:
		if int(mark.track_id) == loop.get_instance_id() and absf(float(mark.offset) - loop.length() * 0.68) < 2.0 and _world._rail_signals.shown_green(int(mark.uid)):
			_world._rail_signals.tap_uid(int(mark.uid))
	await _frames(20)
	_camera_at(south_point + Vector2(0, 20), 1.6)
	await _frames(3)
	await _shot("17_2d_red_below_track")
	var vertical := _direct_track([Vector2(640, 60), Vector2(640, 360), Vector2(640, 700)], false)
	_world._refresh_station_stops()
	_signal_at(vertical, 260.0, -1.0)
	_signal_at(vertical, 430.0, 1.0)
	_world._rail_signals.evaluate_now()
	for mark in _world.world_state.rail_signal_marks:
		if int(mark.track_id) == vertical.get_instance_id() and _world._rail_signals.shown_green(int(mark.uid)):
			_world._rail_signals.tap_uid(int(mark.uid))
	await _frames(20)
	_camera_at(Vector2(640, 320) + Vector2(-30, 40), 1.5)
	await _frames(3)
	await _shot("18_2d_red_right_of_track")
	var right_uid := 0
	for mark in _world.world_state.rail_signal_marks:
		if int(mark.track_id) == vertical.get_instance_id() and absf(float(mark.offset) - 260.0) < 2.0:
			right_uid = int(mark.uid)
	if right_uid > 0:
		_world._rail_signals.tap_uid(right_uid)
	await _frames(20)
	await _shot("19_2d_green_right_of_track")
	_camera_at(Vector2(640, 490) + Vector2(30, 40), 1.5)
	await _frames(3)
	await _shot("20_2d_red_left_of_track")
	# 3D overhead: the north signal red, then green by hand.
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	for i in 240:
		await process_frame
		if _world.in_3d(): break
	await _frames(10)
	var mark: Dictionary = _world.world_state.rail_signal_marks[0]
	var post3 := Vector3(mark.position.x * 0.02, 0.0, mark.position.y * 0.02)
	_set_cam(post3, -90.0, 38.0, 4.2)
	await _frames(6)
	await _shot("12_3d_red_overhead")
	_world._rail_signals.tap_index(0)
	await _frames(40)
	await _shot("13_3d_green_overhead")
	_world._set_season("winter")
	_world.view_mode.view.rebuild(_world.world_state)
	await _frames(30)
	await _shot("14_3d_green_winter")
	_world._set_day_phase("night")
	await _frames(10)
	await _shot("15_3d_green_night")
	_world._set_day_phase("day")
	_world._set_season("summer")
	# From the cab: the train stands before the signal, which waits
	# on its right hand ahead of the locomotive.
	_world.view_mode.set_mode(Main.ViewMode.CAB, train.cars[0].get_instance_id())
	for i in 120:
		await process_frame
		if _world.view_mode.mode == Main.ViewMode.CAB: break
	await _frames(10)
	await _shot("16_3d_cab_signal")
	await Support.dispose_world(self, _world)
	print("CAPTURES DONE -> ", _out)
	quit(0)
