extends "res://tools/driving_feel_capture.gd"
## Real-window capture of the piles Free Drive runs through, really driven into: before,
## twice in the burst and the rest, from the chase camera, the cab, above and on the map.
##   godot --path . --script res://tools/drive_piles_capture.gd -- --out=%TEMP%/vlacky-drive-piles
## `--seasons=winter,summer` limits the seasons (one run each may go side by side),
## `--phase=evening` takes another light, `--kind=bus` another vehicle, `--video=yes` writes
## the frames of one burst at 30 a second instead of the pictures.
const PLACE := Vector2(800, 940)
const FRAME := 1.0 / 60.0
var _painted: Array = []


func _run() -> void:
	_out = _argument("--out", OS.get_environment("TEMP").path_join("vlacky-drive-piles"))
	if DisplayServer.get_name() == "headless":
		push_error("drive_piles_capture.gd requires a real window (no --headless).")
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
	_world._toolbar.hide()
	_world._set_appearance("light")
	_world._set_weather("clear")
	_world._set_christmas(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 700), Vector2(2700, 700)])])
	_world._roads.prepare_network()
	var kind := _argument("--kind", "car")
	var car := RoadCar.new()
	car.kind = kind
	car.color = COLORS[kind]
	car.world = _world
	car.road = 0
	car.offset = 200.0
	_world.add_child(car)
	_world._cars.append(car)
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
	var phase := _argument("--phase", "day")
	for season in _argument("--seasons", "autumn,winter,summer").split(","):
		_world._set_season(season)
		_paint_beside(season)
		_world._set_day_phase(phase)
		await _view.rebuild(_world.world_state)
		var label := "%s_%s_%s_" % [season, phase, kind]
		_world.request_free_drive_start(car.get_instance_id())
		if _argument("--video") == "yes": await _video(car, label)
		else: await _pictures(car, label)
		_world.request_free_drive_stop()
	await Support.dispose_world(self, _world)
	print("DRIVE_PILES_CAPTURE_DONE ", _out)
	quit(0)


## A real wood north of the first pile in autumn and a real field south of it in summer,
## so the colours can be compared beside them in 3D and on the map; erased in winter.
func _paint_beside(season: String) -> void:
	# Assign a new cells dictionary, so the landscape redraws its chunks on the map too,
	# not only the 3D rebuild that follows.
	var cells: Dictionary = _world._landscape.cells.duplicate()
	for cell in _painted: cells.erase(cell)
	_painted.clear()
	var kind := "forest" if season == "autumn" else "field" if season == "summer" else ""
	if kind != "":
		var rows := [15, 18] if kind == "forest" else [21, 26]
		var last_x := 18 if kind == "forest" else 22
		for cx in range(10, last_x + 1):
			for cy in range(rows[0], rows[1] + 1):
				var cell := Vector2i(cx, cy)
				cells[cell] = kind
				_painted.append(cell)
	_world._landscape.cells = cells


## The same three piles each time, the first one straight ahead of the vehicle.
func _set_out(car: Node2D) -> void:
	var piles = _world._drive_piles
	piles.rng.seed = 11
	piles.step(0.0, _world._season, _world.world_state.generation, car)
	piles.clear()
	for spot in [[Vector2.ZERO, 23.0], [Vector2(170, -70), 19.0], [Vector2(290, 50), 25.0]]: piles.place(PLACE + spot[0], spot[1])
	for pile in piles.piles: pile.wait = INF
	car.position = PLACE - Vector2(240, 0)
	car.rotation = 0.0
	_world._drive_tracks.clear()
	_world._free_drive.drive_speed = 80.0
	_world._free_drive.gas_held = true
	piles.step(4.0, _world._season, _world.world_state.generation, car)


func _go(car: Node2D, seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		_world._drive_piles.step(FRAME, _world._season, _world.world_state.generation, car)
		_world._drive_tracks.step(FRAME, _world._season, _world.world_state.generation)
		_world._free_drive.step(FRAME)
		_view.sync(FRAME)
		_view.update_live(FRAME, false)
		_chase(car)


## Drives until the first pile bursts, then `after` seconds on.
func _hit(car: Node2D, after: float) -> void:
	_set_out(car)
	var hits: int = _world._drive_piles.hits
	for i in 400:
		_go(car, FRAME)
		if _world._drive_piles.hits != hits: break
	_go(car, after)


func _pictures(car: Node2D, label: String) -> void:
	var rows: Array = []
	_set_out(car)
	_go(car, 1.5)
	rows.append(await _shoot_3d(car, label + "1_before"))
	rows.append(await _shoot_cab(car, label + "1_before_cab"))
	rows.append(await _shoot_top(PLACE, label + "1_before_top"))
	rows.append(await _shoot_map(PLACE, label + "1_before_map"))
	for moment in [["2_burst", 0.3], ["3_later", 0.95]]:
		await _hit(car, moment[1])
		rows.append(await _shoot_3d(car, label + moment[0]))
		if moment[0] == "2_burst": rows.append(await _shoot_cab(car, label + moment[0] + "_cab"))
		else: rows.append(await _shoot_3d(car, label + moment[0] + "_side", Vector3(-1.2, 1.1, 2.2)))
		rows.append(await _shoot_top(PLACE + Vector2(40, 0), label + moment[0] + "_top"))
		rows.append(await _shoot_map(PLACE + Vector2(40, 0), label + moment[0] + "_map"))
	await _hit(car, 0.0)
	_go(car, 5.0)
	car.position = PLACE - Vector2(110, 0)
	_view.sync(FRAME)
	rows.append(await _shoot_3d(car, label + "4_rest"))
	rows.append(await _shoot_3d(car, label + "4_rest_side", Vector3(1.0, 1.4, 2.6)))
	rows.append(await _shoot_top(PLACE + Vector2(40, 0), label + "4_rest_top"))
	rows.append(await _shoot_map(PLACE + Vector2(40, 0), label + "4_rest_map"))
	_sheet(rows, 4, "sheet_" + label.trim_suffix("_"))


func _video(car: Node2D, label: String) -> void:
	_set_out(car)
	_go(car, 1.6)
	_display.show()
	for i in 120:
		_go(car, 1.0 / 30.0)
		_view.model_lod.update(SIZE.y, true)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(_out.path_join("%sframe_%03d.jpg" % [label, i]), 0.92)


func _shoot_cab(car: Node2D, name: String) -> Image:
	return await _shoot_from(car, name, Vector3(0.0, 0.34 if car.kind == "car" else 1.1, 0.0), Vector3(1.0, 0.34 if car.kind == "car" else 1.1, 0.0))


func _shoot_from(car: Node2D, name: String, eye: Vector3, aim: Vector3) -> Image:
	var frame: Transform3D = _view.pose_frame(_view.pose_for(car.get_instance_id()))
	_view.set_cab_subject(car.get_instance_id())
	_view.camera.position = frame * eye
	_view.camera.look_at(frame * aim, Vector3.UP)
	_view.model_lod.update(SIZE.y, true)
	_display.show()
	var image := await _save(name)
	_view.set_cab_subject(0)
	return image


func _shoot_top(center: Vector2, name: String) -> Image:
	var middle: Vector3 = View.point(center)
	_view.camera.position = middle + Vector3(0, 5.5, 3.4)
	_view.camera.look_at(middle, Vector3.UP)
	_view.model_lod.update(SIZE.y, true)
	_display.show()
	return await _save(name)


func _shoot_map(center: Vector2, name: String) -> Image:
	_display.hide()
	var camera: Camera2D = _world._camera
	camera.zoom = Vector2.ONE * 3.0
	camera.position = center - Vector2(SIZE) * 0.5 / camera.zoom
	camera.force_update_scroll()
	_world._landscape.queue_redraw()
	for i in 12:
		_world._drive_piles_2d.sync()
		_world._drive_tracks_2d.sync(_world._season)
		await process_frame
	return await _save(name)
