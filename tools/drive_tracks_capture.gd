extends "res://tools/driving_feel_capture.gd"
## Real-window capture of what a driven vehicle draws on the ground: a heart and a circle
## really driven with Free Drive on the meadow (snow in winter) and in a field, and a
## crossing over a road; from the chase camera, from above in 3D and on the 2D map.
##   godot --path . --script res://tools/drive_tracks_capture.gd -- --out=%TEMP%/vlacky-drive-tracks
## `--seasons=winter,summer` limits the seasons, `--evening=yes` takes the evening instead of
## the day, `--fade=yes` adds a half faded picture, `--panel=yes` takes only the Zvuk panel.
const MEADOW := Vector2(800, 940)
const FIELD := Vector2(2000, 940)


func _run() -> void:
	_out = _argument("--out", OS.get_environment("TEMP").path_join("vlacky-drive-tracks"))
	if DisplayServer.get_name() == "headless":
		push_error("drive_tracks_capture.gd requires a real window (no --headless).")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	AudioServer.set_bus_mute(0, true)
	root.size = SIZE
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_process(false)
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	if _argument("--panel") == "yes":
		await _panels()
		quit(0)
		return
	_world._toolbar.hide()
	_world._set_weather("clear")
	_world._set_christmas(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 600), Vector2(2700, 600)]), PackedVector2Array([Vector2(100, 1500), Vector2(2700, 1500)])])
	_world._roads.prepare_network()
	for x in range(35, 50):
		for y in range(14, 25): _world._landscape.cells[Vector2i(x, y)] = "field"
	_world._landscape.invalidate_clearance()
	var cars := {}
	for kind in KINDS:
		var car := RoadCar.new()
		car.kind = kind
		car.color = COLORS[kind]
		car.world = _world
		car.road = 0
		car.offset = 200.0 + 200.0 * cars.size()
		_world.add_child(car)
		_world._cars.append(car)
		cars[kind] = car
	_world._traffic.adopt_network()
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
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
	await process_frame
	var phase := "evening" if _argument("--evening") == "yes" else "day"
	var rows: Array = []
	for season in _argument("--seasons", "winter,spring,summer,autumn").split(","):
		_world._set_season(season)
		_world._set_day_phase(phase)
		_world._drive_tracks.step(0.0, season, _world.world_state.generation)
		await _view.rebuild(_world.world_state)
		var label := "%s_%s_" % [season, phase]
		for place in [["meadow", MEADOW], ["field", FIELD]]:
			await _draw_heart(cars.car, place[1])
			await _draw_circle(cars.car, place[1] + Vector2(260, 0))
			rows.append(await _shoot_3d(cars.car, label + place[0] + "_chase"))
			rows.append(await _shoot_top(place[1] + Vector2(130, 0), label + place[0] + "_top"))
			rows.append(await _shoot_map(place[1] + Vector2(130, 0), label + place[0] + "_map"))
			_world.request_free_drive_stop()
		_world.request_free_drive_start(cars.bus.get_instance_id())
		_follow_line(cars.bus, PackedVector2Array([Vector2(420, 820), Vector2(420, 380)]))
		rows.append(await _shoot_3d(cars.bus, label + "crossing_chase"))
		rows.append(await _shoot_top(Vector2(420, 600), label + "crossing_top"))
		rows.append(await _shoot_map(Vector2(420, 600), label + "crossing_map"))
		_world.request_free_drive_stop()
		if _argument("--fade") == "yes":
			_age(165.0)
			rows.append(await _shoot_top(MEADOW + Vector2(130, 0), label + "fading_top"))
			rows.append(await _shoot_map(MEADOW + Vector2(130, 0), label + "fading_map"))
			rows.append(await _shoot_map(FIELD + Vector2(130, 0), label + "fading_field_map"))
	_sheet(rows, 3, "sheet_" + phase)
	await Support.dispose_world(self, _world)
	print("DRIVE_TRACKS_CAPTURE_DONE ", _out)
	quit(0)


## Two strokes from the tip up to the notch, as a child would draw it.
func _draw_heart(car: Node2D, center: Vector2) -> void:
	_world.request_free_drive_start(car.get_instance_id())
	for side in [-1.0, 1.0]:
		var line := PackedVector2Array()
		for i in 91:
			var t := PI - PI * i / 90.0
			line.append(center + 8.5 * Vector2(side * 16 * pow(sin(t), 3), -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t))))
		_follow_line(car, line)


func _draw_circle(car: Node2D, center: Vector2) -> void:
	var line := PackedVector2Array()
	for i in 80: line.append(center + Vector2.from_angle(TAU * i / 72.0) * 80.0)
	_follow_line(car, line)


## Puts the vehicle at the start of `line` and steers it along by Free Drive's own steps.
func _follow_line(car: Node2D, line: PackedVector2Array) -> void:
	var drive = _world._free_drive
	drive.drive_speed = 0.0
	car.position = line[0]
	car.rotation = (line[3 if line.size() > 3 else 1] - line[0]).angle()
	drive.gas_held = true
	drive.gas_throttle = 0.45
	var goal := 0
	for i in 3000:
		while goal < line.size() - 1 and line[goal].distance_to(car.position) < 26.0: goal += 1
		if goal == line.size() - 1 and line[goal].distance_to(car.position) < 6.0 + 20.0 * float(line.size() > 3): break
		drive.steer_input = clampf(angle_difference(car.rotation, (line[goal] - car.position).angle()) * 2.5, -1.0, 1.0)
		drive.step(1.0 / 60.0)
		_world._drive_tracks.step(1.0 / 60.0, _world._season, _world.world_state.generation)
		_view.sync(1.0 / 60.0)
		_view.update_live(1.0 / 60.0, false)
	drive.clear_inputs()
	for i in 12: _view.sync(1.0 / 60.0)


func _age(seconds: float) -> void:
	_world._drive_tracks.step(seconds, _world._season, _world.world_state.generation)
	for i in 40: _view.sync(1.0 / 60.0)
	_view.model_lod.update(SIZE.y, true)


func _shoot_top(center: Vector2, name: String) -> Image:
	var middle: Vector3 = View.point(center)
	_view.camera.position = middle + Vector3(0, 8.5, 5.2)
	_view.camera.look_at(middle, Vector3.UP)
	_view.model_lod.update(SIZE.y, true)
	_display.show()
	return await _save(name)


func _shoot_map(center: Vector2, name: String) -> Image:
	_display.hide()
	var camera: Camera2D = _world._camera
	camera.zoom = Vector2.ONE * 1.8
	camera.position = center - Vector2(SIZE) * 0.5 / camera.zoom
	camera.force_update_scroll()
	_world._landscape.queue_redraw()
	for i in 40:
		_world._drive_tracks_2d.sync(_world._season)
		await process_frame
	return await _save(name)


## The Zvuk panel on a narrow phone, a phone on its side and a tablet, also over 3D.
func _panels() -> void:
	for look in [["phone_tall", Vector2i(412, 915)], ["phone_wide", Vector2i(915, 412)], ["tablet", Vector2i(1333, 800)], ["window", Vector2i(1280, 720)]]:
		root.size = look[1]
		for i in 4: await process_frame
		_world._open_audio_settings()
		await _save("panel_" + look[0])
		var panel = _world._audio_panel
		if panel._scroll_limit() > 0.0:
			panel._scroll_to(panel._scroll_limit())
			await _save("panel_" + look[0] + "_scrolled")
		panel.close()
	root.size = Vector2i(1333, 800)
	_world._set_appearance("dark")
	_world.set_process(true)
	_world.set_view_mode(ViewMode.LANDSCAPE)
	for i in 600:
		await process_frame
		if _world.in_3d() and not _world.view_mode.preparing: break
	for i in 20: await process_frame
	_world._open_audio_settings()
	await _save("panel_from_3d")
	print("DRIVE_TRACKS_PANELS_DONE ", _out)
