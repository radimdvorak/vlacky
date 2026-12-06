extends Node
## Standalone reproducible benchmark driver comparing free vs grid/magnet aids on stress & open terrain.
## Designed to run unmodified across base (`origin/main`) and `experiment/building-aids` checkouts
## without instrumenting any gameplay script.
## Usage (temp checkout): copy this file over `tools/performance_scene.gd` (and
## `tools/performance_android.ps1` on older revisions without `-ExpectedCases`) in an isolated
## checkout. See tools/road_preview_diagnostics/README.md for the run commands.
const Main := preload("res://scripts/main.gd")

const STRESS_ANCHOR := Vector2(640, 450)
const OPEN_ANCHOR := Vector2(2650, 2200)
const ANCHOR_SCREEN := Vector2(640, 330)
const VIEW_ZOOM := 0.8

var world
var _current_anchor := STRESS_ANCHOR


func _ready() -> void:
	_run.call_deferred()


func _action_id(name: String) -> int:
	var actions: Dictionary = Main.Toolbar.Action
	return int(actions.get(name, -1))


func _aid_enabled(toolbar, prop: String) -> bool:
	var value = toolbar.get(prop)
	return value is bool and value


func _aid_visible(toolbar, action_id: int) -> bool:
	if action_id < 0: return false
	var buttons = toolbar.get("_buttons")
	if not (buttons is Dictionary) or not buttons.has(action_id): return false
	var button = buttons[action_id]
	return button != null and button.is_visible_in_tree()


## The grid mode a case wants: 0 off, 1 right angles, 2 with 45° diagonals (the "grid45" cases).
func _wanted_grid(mode: String) -> int:
	if mode in ["road_grid45", "open_road_grid45"]: return 2
	return 1 if mode in ["road_grid", "open_road_grid", "house_both"] else 0


## The toolbar's grid mode; older checkouts only know the on/off flag.
func _grid_mode(toolbar) -> int:
	var value = toolbar.get("grid_mode")
	if value is int: return value
	return 1 if _aid_enabled(toolbar, "grid_enabled") else 0


func supports_mode(mode: String) -> bool:
	var grid_id := _action_id("GRID_AID")
	var magnet_id := _action_id("MAGNET_AID")
	# The 45° cases need the three-state grid aid, which older revisions do not have.
	if _wanted_grid(mode) == 2 and world._toolbar.get("grid_mode") == null: return false
	var need_grid := _wanted_grid(mode) > 0
	var need_magnet := mode in ["house_magnet", "house_both"]
	if need_grid and grid_id < 0: return false
	if need_magnet and magnet_id < 0: return false
	return true


func set_aids(mode: String) -> bool:
	if not supports_mode(mode): return false
	var toolbar = world._toolbar
	var grid_id := _action_id("GRID_AID")
	var magnet_id := _action_id("MAGNET_AID")
	var road_mode := mode.contains("road")
	var wanted_grid := _wanted_grid(mode)
	var grid := wanted_grid > 0
	var magnet := mode in ["house_magnet", "house_both"]
	world._select_tool(Main.Toolbar.Action.ROAD if road_mode else Main.Toolbar.Action.COTTAGE)
	# One tap moves the grid 0 → 1 → 2 → 0.
	for _tap in 3:
		if grid_id < 0 or _grid_mode(toolbar) == wanted_grid: break
		toolbar.activate(grid_id)
	if magnet_id >= 0 and _aid_enabled(toolbar, "magnet_enabled") != magnet:
		toolbar.activate(magnet_id)
	if grid and not _aid_visible(toolbar, grid_id): return false
	if magnet and not _aid_visible(toolbar, magnet_id): return false
	return true


func _set_case_camera(anchor: Vector2) -> void:
	if anchor.is_equal_approx(_current_anchor): return
	_current_anchor = anchor
	world._set_view_anchor(anchor, ANCHOR_SCREEN, VIEW_ZOOM)
	for _i in 20:
		await get_tree().process_frame


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	if OS.get_name() != "Android": get_tree().root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	world.multiple_stations_enabled = true
	get_tree().root.add_child(world)
	await get_tree().process_frame
	var fixture_path := "res://tools/simulation_fixture.gd" if ResourceLoader.exists("res://tools/simulation_fixture.gd") else "res://simulation_fixture.gd"
	load(fixture_path).populate(world, "stress")
	# One train also gets an isolated loop so station stops cannot exhaust the run.
	var removed_train = world._trains.pop_back()
	for cargo in world._cargo.duplicate():
		if removed_train.is_ancestor_of(cargo):
			world._cargo.erase(cargo)
			cargo.queue_free()
	removed_train.queue_free()
	var loop := Main.Track.new()
	var curve := Curve2D.new()
	for i in 17:
		var angle := i * TAU / 16.0
		var point := Vector2(3800, 1300) + Vector2(cos(angle), sin(angle)) * 400.0
		var handle := Vector2(-sin(angle), cos(angle)) * (400.0 * 4.0 / 3.0 * tan(TAU / 64.0))
		curve.add_point(point, -handle, handle)
	loop.use_curve(curve, true)
	world._track_layer.add_child(loop)
	world._tracks.append(loop)
	world._network.refresh()
	world._place_train(Vector2(4200, 1300))
	if world._trains.size() != 5:
		push_error("Could not place the moving probe train")
		get_tree().quit(1)
		return
	# Reserve three of the game's 32 vehicle slots for an isolated straight road.
	for i in 3:
		var removed = world._cars.pop_back()
		removed.queue_free()
	var roads: Array = world._roads.paths.duplicate()
	roads.append(PackedVector2Array([Vector2(3000, 3000), Vector2(7000, 3000)]))
	world._roads.replace(roads)
	world._traffic.adopt_network()
	for x in [3300, 3900, 4500]:
		world._select_tool(Main.Toolbar.Action.CAR)
		world._place_car(Vector2(x, 3013))
	if world._cars.size() != 32:
		push_error("Could not place the three moving probe cars")
		get_tree().quit(1)
		return
	var probe_cars: Array = world._cars.slice(-3)
	_current_anchor = STRESS_ANCHOR
	world._set_view_anchor(STRESS_ANCHOR, ANCHOR_SCREEN, VIEW_ZOOM)
	for train in world._trains: train.set_stopped(false)
	for car in world._cars: world.request_road_vehicle_action(car.get_instance_id(), "depart")
	for _i in 60: await get_tree().process_frame
	var modes := ["road_off", "road_grid", "road_grid45", "open_road_off", "open_road_grid", "open_road_grid45", "house_off", "house_magnet", "house_both"]
	var available: Array[String] = []
	for mode in modes:
		if set_aids(mode): available.append(mode)
		else: print("SKIP ", mode)
	print("PROBE_START ", JSON.stringify({
		"persistence": world.persistence_enabled,
		"trains": world._trains.size(),
		"cars": world._cars.size(),
		"zoom": world._camera.zoom.x,
		"viewport": str(get_viewport().get_visible_rect().size),
		"device": OS.get_model_name(),
		"modes": available,
	}))
	for repetition in 3:
		var order: Array[String] = available.duplicate()
		if repetition % 2 == 1: order.reverse()
		for mode in order:
			if not set_aids(mode):
				push_error("Mode unavailable: " + mode)
				get_tree().quit(1)
				return
			await _set_case_camera(OPEN_ANCHOR if mode.begins_with("open_") else STRESS_ANCHOR)
			if not await measure(mode, repetition + 1, probe_cars):
				get_tree().quit(1)
				return
	await _set_case_camera(STRESS_ANCHOR)
	print("PROBE_DONE cases=", available.size() * 3, " modes=", available.size())
	get_tree().quit()


func measure(mode: String, repetition: int, probe_cars: Array) -> bool:
	var road_mode := mode.contains("road")
	world._select_tool(Main.Toolbar.Action.ROAD if road_mode else Main.Toolbar.Action.COTTAGE)
	var roads_before := JSON.stringify(world._roads.paths)
	var features_before: int = world._features.size()
	var vehicles: Array = world._cars.duplicate()
	for train in world._trains: vehicles.append(train.cars[0])
	var previous := {}
	var distance := 0.0
	var car_distance := 0.0
	var train_distance := 0.0
	var moved := {}
	var probe_distance := 0.0
	for vehicle in vehicles: previous[vehicle.get_instance_id()] = vehicle.global_position
	var input_ms: Array[float] = []
	var drag_input_ms: Array[float] = []
	var frame_ms: Array[float] = []
	var held_frame_ms: Array[float] = []
	var drag_frame_ms: Array[float] = []
	var idle_frame_ms: Array[float] = []
	var starts := 0
	var aided_samples := 0
	var valid_samples := 0
	var invalid_samples := 0
	await RenderingServer.frame_post_draw
	var last_frame := Time.get_ticks_usec()
	for i in 240:
		var phase := i % 60
		var point := Vector2(390 + phase * 12, 300 + 24 * sin(phase * 0.17))
		# A 45° grid is drawn along a diagonal: an eighth of a turn in every step of the finger.
		if mode.ends_with("grid45"): point = Vector2(390 + phase * 10, 190 + phase * 10)
		if phase <= 29 and world._toolbar.contains(point):
			push_error("Gesture collides with toolbar/aids panel at %s in mode %s" % [point, mode])
			return false
		var event: InputEvent = null
		if phase == 0 or phase == 29:
			var touch := InputEventScreenTouch.new()
			touch.index = 0
			touch.position = point
			touch.pressed = phase == 0
			touch.canceled = phase == 29
			event = touch
		elif phase < 29:
			var drag := InputEventScreenDrag.new()
			drag.index = 0
			drag.position = point
			event = drag
		if event != null:
			var before := Time.get_ticks_usec()
			world._unhandled_input(event)
			var elapsed_in := (Time.get_ticks_usec() - before) / 1000.0
			input_ms.append(elapsed_in)
			if phase >= 1 and phase <= 28:
				drag_input_ms.append(elapsed_in)
		if phase >= 1 and phase <= 28:
			if road_mode:
				if world._roads.preview_valid: valid_samples += 1
				else: invalid_samples += 1
			else:
				if world._feature_valid: valid_samples += 1
				else: invalid_samples += 1
		if phase < 29:
			if mode in ["road_grid", "open_road_grid", "road_grid45", "open_road_grid45"] and world._road_drawing and world.get("_aid_stroke_grid") == true and (not mode.ends_with("grid45") or world.get("_aid_stroke_grid_mode") == 2):
				aided_samples += 1
			if mode in ["house_magnet", "house_both"]:
				var snap = world.get("_aid_magnet_snap")
				if snap is Dictionary and not snap.is_empty(): aided_samples += 1
		if phase == 1:
			if world._road_drawing if road_mode else world._feature_preview != null: starts += 1
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var elapsed_frame := (now - last_frame) / 1000.0
		frame_ms.append(elapsed_frame)
		if phase < 29: held_frame_ms.append(elapsed_frame)
		if phase >= 1 and phase <= 28: drag_frame_ms.append(elapsed_frame)
		elif phase >= 30: idle_frame_ms.append(elapsed_frame)
		last_frame = now
		for vehicle in vehicles:
			var id: int = vehicle.get_instance_id()
			var step: float = vehicle.global_position.distance_to(previous[id])
			distance += step
			if vehicle in world._cars: car_distance += step
			else: train_distance += step
			if vehicle in probe_cars: probe_distance += step
			if step > 0.001: moved[id] = true
			previous[id] = vehicle.global_position
	if mode in ["road_grid", "open_road_grid", "road_grid45", "open_road_grid45", "house_magnet", "house_both"] and aided_samples == 0:
		push_error("Aid never affected the drag: " + mode)
		return false
	if starts != 4 or JSON.stringify(world._roads.paths) != roads_before or world._features.size() != features_before or probe_distance <= 5.0 or train_distance <= 1.0 or world.simulation_paused or world.persistence_enabled:
		push_error("Invalid fixture: mode=%s starts=%d road_same=%s features_same=%s probe_car_movement=%s train_movement=%s" % [mode, starts, JSON.stringify(world._roads.paths) == roads_before, world._features.size() == features_before, probe_distance, train_distance])
		return false
	input_ms.sort()
	drag_input_ms.sort()
	frame_ms.sort()
	held_frame_ms.sort()
	drag_frame_ms.sort()
	idle_frame_ms.sort()
	print("BENCH ", JSON.stringify({
		"case": mode, "repeat": repetition,
		"samples": frame_ms.size(), "input_samples": input_ms.size(),
		"drag_samples": drag_frame_ms.size(), "idle_samples": idle_frame_ms.size(),
		"aided_samples": aided_samples,
		"valid_samples": valid_samples, "invalid_samples": invalid_samples,
		"input_ms_p95": snappedf(_quantile(input_ms, 0.95), 0.001),
		"drag_input_ms_p95": snappedf(_quantile(drag_input_ms, 0.95), 0.001),
		"input_ms_max": snappedf(input_ms[-1], 0.001),
		"frame_ms_p95": snappedf(_quantile(frame_ms, 0.95), 0.001),
		"held_frame_ms_p95": snappedf(_quantile(held_frame_ms, 0.95), 0.001),
		"drag_frame_ms_p95": snappedf(_quantile(drag_frame_ms, 0.95), 0.001),
		"idle_frame_ms_p95": snappedf(_quantile(idle_frame_ms, 0.95), 0.001),
		"frame_ms_max": snappedf(frame_ms[-1], 0.001),
		"probe_car_movement": snappedf(probe_distance, 0.01),
		"train_movement": snappedf(train_distance, 0.01),
		"vehicles_moved": moved.size(),
		"timing": "realtime", "zoom": world._camera.zoom.x,
	}))
	print("PROFILE ", JSON.stringify({
		"kind": "spread", "case": mode, "repeat": repetition,
		"frame_ms_mean": snappedf(_mean(frame_ms), 0.001),
		"frame_ms_med": snappedf(_quantile(frame_ms, 0.5), 0.001),
		"frame_ms_iqr": snappedf(_quantile(frame_ms, 0.75) - _quantile(frame_ms, 0.25), 0.001),
		"frame_ms_sd": snappedf(_stddev(frame_ms), 0.001),
		"held_frame_ms_mean": snappedf(_mean(held_frame_ms), 0.001),
		"drag_frame_ms_mean": snappedf(_mean(drag_frame_ms), 0.001),
		"idle_frame_ms_mean": snappedf(_mean(idle_frame_ms), 0.001),
		"input_ms_mean": snappedf(_mean(input_ms), 0.001),
		"input_ms_med": snappedf(_quantile(input_ms, 0.5), 0.001),
		"input_ms_iqr": snappedf(_quantile(input_ms, 0.75) - _quantile(input_ms, 0.25), 0.001),
		"drag_input_ms_mean": snappedf(_mean(drag_input_ms), 0.001),
		"car_movement": snappedf(car_distance, 0.01),
		"movement_sum": snappedf(distance, 0.01),
	}))
	return true


func _quantile(sorted: Array[float], q: float) -> float:
	if sorted.is_empty(): return 0.0
	return sorted[clampi(ceili(sorted.size() * q) - 1, 0, sorted.size() - 1)]


func _mean(values: Array[float]) -> float:
	if values.is_empty(): return 0.0
	var s := 0.0
	for v in values: s += v
	return s / float(values.size())


func _stddev(values: Array[float]) -> float:
	if values.size() < 2: return 0.0
	var m := _mean(values)
	var acc := 0.0
	for v in values:
		var d := v - m
		acc += d * d
	return sqrt(acc / float(values.size()))
