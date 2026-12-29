extends SceneTree
## Long simulated run for railway signals: several seeded worlds with
## loops, a switch spur with a shed, stations, a road crossing and
## 5 signals, driven for 20 simulated minutes each. Trains step by
## hand (deterministic), the signal evaluator ticks inside its step,
## traffic and the crossing features step with them. Reports the
## longest continuous hold at an automatic red (must stay near the
## 20 s let-through) and that every train kept travelling.
## Usage: godot --headless --path . --script res://tools/train_signals_simulation.gd -- --seeds=11,22,33 --minutes=20
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const DT := 0.05
var _world
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _screen(point: Vector2) -> Vector2:
	return _world.get_canvas_transform() * point


func _mouse(pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = _screen(point)
	root.push_input(event, true)


func _stroke(points: Array) -> void:
	_mouse(true, points[0])
	for point in points.slice(1):
		var event := InputEventMouseMotion.new()
		event.position = _screen(point)
		root.push_input(event, true)
	_mouse(false, points[-1])


func _frames(count := 2) -> void:
	for i in count: await process_frame



func _tool(action: int) -> void:
	_world._toolbar.activate(action)
	for i in 3: await process_frame


func _tap(point: Vector2) -> void:
	_stroke([point])


func _ellipse(center: Vector2, radii: Vector2) -> Array:
	var points: Array = []
	for i in 33:
		points.append(center + Vector2(cos(TAU * float(i) / 32.0) * radii.x, sin(TAU * float(i) / 32.0) * radii.y))
	return points


func _train(track, head: float, color: Color, wagons: int, speed_scale: float, dir := 1.0) -> Node2D:
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(track, color, wagons)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	train.park_at(head)
	train._dir = dir
	train.speed_scale = speed_scale
	train.auto_drive = true
	train.set_stopped(false)
	return train


## A track from stroke points, the way a finished drawing lands it.
func _direct_track(points: Array, closed: bool) -> Main.Track:
	var track := Main.Track.new()
	_world._track_layer.add_child(track)
	var packed := PackedVector2Array()
	for point in points: packed.append(point)
	track.points = packed
	track.finalize(closed)
	_world._tracks.append(track)
	return track


## Places a signal valid for travel `heading_sign` along `track` at
## `offset` (the post on the right hand of that travel).
func _signal_at(track, offset: float, heading_sign: float) -> bool:
	var centre: Vector2 = track.curve.sample_baked(offset)
	var tangent: Vector2 = track.curve.sample_baked_with_rotation(offset).x.normalized() * heading_sign
	var tap := centre + Vector2(-tangent.y, tangent.x) * 44.0
	return bool(_world._rail_signals.place(tap).changed)


func _run() -> void:
	var seeds: Array = [11, 22, 33]
	var minutes := 20.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			seeds = []
			for part in arg.trim_prefix("--seeds=").split(","):
				if part.is_valid_int(): seeds.append(int(part))
		elif arg.begins_with("--minutes="):
			minutes = float(arg.trim_prefix("--minutes="))
	var failures := 0
	for seed in seeds:
		failures += await _seed(int(seed), minutes)
	print("SIMULATION failures=", failures)
	quit(1 if failures > 0 else 0)


func _seed(seed: int, minutes: float) -> int:
	_rng.seed = seed
	root.size = Vector2i(1280, 720)
	_world = await Support.fresh_world(self, _world)
	_world._traffic.set_process(false)
	# Layout: two loops, a spur with a shed, a station, a crossing road.
	# Tracks are built directly (as a restore would): mouse strokes
	# drain too slowly through the input queue for a headless tool.
	var outer := _direct_track(_ellipse(Vector2(640, 380), Vector2(520, 250)), true)
	var inner := _direct_track(_ellipse(Vector2(640, 380), Vector2(300, 140)), true)
	var junction_offset: float = outer.length() * 0.62
	var junction_point: Vector2 = outer.curve.sample_baked(junction_offset)
	var spur := _direct_track([junction_point, junction_point + Vector2(90, 70), Vector2(1120, 690)], false)
	_world._create_junction({"track": outer, "offset": junction_offset, "position": junction_point}, spur, spur.length(), -1.0)
	_world._refresh_station_stops()
	await _tool(Main.Toolbar.Action.STATION)
	for station_tap in [Vector2(900, 100), Vector2(900, 150), Vector2(850, 120)]:
		_tap(station_tap)
		await _frames(4)
		if not _world._all_stations().is_empty(): break
	_world._roads.replace([PackedVector2Array([Vector2(1050, 140), Vector2(1050, 660)])])
	for car_data in [[0, 300.0, -1], [0, 150.0, 1]]:
		var car := Main.RoadCar.new()
		car.kind = "car"
		car.world = _world
		car.road = int(car_data[0])
		car.offset = float(car_data[1])
		car.direction = int(car_data[2])
		car.color = Color("2e86ab")
		_world.add_child(car)
		_world._cars.append(car)
		car.set_process(false)
	_world._traffic.adopt_network()
	# The shed stands at the spur end with a train inside it.
	var depot := Main.Depot.new()
	depot.kind = "depot"
	depot.world = _world
	depot.attached_track = spur
	depot.end_at_max = true
	depot.dock_offset = spur.length()
	depot.position = spur.curve.sample_baked(spur.length() - 60.0)
	_world.add_child(depot)
	_world._features.append(depot)
	depot.rebind(_world._tracks)
	# Five signals: three on the outer loop, one inner, one on the spur
	# valid for travel towards the loop.
	var placed := 0
	for fraction in [0.06, 0.38, 0.74, 0.2, 0.55, 0.85]:
		if placed >= 3: break
		placed += 1 if _signal_at(outer, outer.length() * fraction, 1.0) else 0
	placed += 1 if _signal_at(inner, inner.length() * 0.3, 1.0) else 0
	for fraction in [0.45, 0.3, 0.6]:
		if placed >= 5: break
		placed += 1 if _signal_at(spur, spur.length() * fraction, -1.0) else 0
	var trains: Array = []
	trains.append(_train(outer, outer.length() * 0.15, Color("c73e2e"), 2, [1.0, 1.4, 2.0][seed % 3]))
	trains.append(_train(outer, outer.length() * 0.55, Color("2e86ab"), 1, [1.4, 2.0, 1.0][seed % 3]))
	trains.append(_train(inner, inner.length() * 0.4, Color("2e8b57"), 2, 1.0))
	trains.append(_train(spur, spur.length() * 0.55, Color("8a5aa0"), 1, 1.2, -1.0))
	var insider := _train(spur, spur.length() - 90.0, Color("555555"), 1, 1.0)
	insider.garage = depot
	insider.set_stopped(true)
	insider.set_process(false)
	_world._rail_signals.evaluate_now()
	var features: Array = []
	for crossing in _world._roads.rail_crossings:
		var feature = crossing.feature
		if is_instance_valid(feature):
			feature.set_process(false)
			features.append(feature)
	var total_steps := int(minutes * 60.0 / DT)
	var held_now: Dictionary = {}
	var held_max := 0.0
	var travel: Dictionary = {}
	var holds := 0
	var was_held: Dictionary = {}
	for step_i in total_steps:
		for train in trains:
			train._process(DT)
			travel[train] = float(travel.get(train, 0.0)) + train._speed * DT
			var held_uid: int = int(train._held_signal_uid)
			var held_here: bool = train.signal_held and not bool(_world._rail_signals.limit_for(train).get("queue", false)) and _world._rail_signals.mode_of(held_uid) == 0
			if held_here:
				held_now[train] = float(held_now.get(train, 0.0)) + DT
				held_max = maxf(held_max, float(held_now[train]))
			else:
				held_now[train] = 0.0
			if train.signal_held and not bool(was_held.get(train, false)): holds += 1
			was_held[train] = train.signal_held
		for feature in features: feature._process(DT)
		for junction in _world._switches: junction._process(DT)
		_world._traffic.step(DT, DT)
		_world._rail_signals.step(DT)
		# The children play too: now and then a switch flips by hand,
		# rarer a signal tap (never in the first minute).
		var t := float(step_i) * DT
		if t > 60.0 and _rng.randf() < DT / 45.0 and not _world._switches.is_empty():
			_world._switches[_rng.randi_range(0, _world._switches.size() - 1)].toggle()
		if t > 60.0 and _rng.randf() < DT / 240.0 and not _world.world_state.rail_signal_marks.is_empty():
			_world.request_rail_signal_toggle(_rng.randi_range(0, _world.world_state.rail_signal_marks.size() - 1))
	var failures := 0
	if placed < 5:
		print("SIM seed=", seed, " signals placed=", placed, " (want 5)")
		failures += 1
	if held_max > 24.0:
		print("SIM seed=", seed, " longest automatic hold=", held_max, "s (want <= ~24)")
		failures += 1
	for train in trains:
		if float(travel.get(train, 0.0)) < 600.0:
			print("SIM seed=", seed, " train travelled only ", travel.get(train), " units")
			failures += 1
	print("SIM seed=", seed, " minutes=", minutes, " signals=", placed, " holds=", holds, " longest_auto_hold_s=", snappedf(held_max, 0.1),
		" travel=", trains.map(func(t): return int(travel.get(t, 0.0))), " crossings=", features.size(), " trains=", trains.size())
	await Support.dispose_world(self, _world)
	_world = null
	return failures
