extends Node
## Traffic performance II benchmark (Galaxy Tab A7 and PC). World building and frame
## statistics are copied from experiments/view3d/tl_a7_bench.gd (the Traffic Lights I harness,
## tools/diag/traffic-lights-a7 @ 788d9262), which copied tools/traffic_lights_bench.gd. Adds
## per segment `instr` (off | count | timed): swaps experiments/view3d/traffic_instrument.gd in
## or out and reports its counters; `kind: replay` (deterministic state hash with frozen
## trains) and `kind: calibrate`. Never saves.
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Main := preload("res://scripts/main.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const LIGHTS := "res://scripts/traffic_lights.gd"
const INSTRUMENT := "res://experiments/view3d/traffic_instrument.gd"
const BASE_TRAFFIC := "res://scripts/road_traffic.gd"
const DIR := "/sdcard/Android/data/cz.vlacky.hra.benchmark/files/"
const SCENARIOS := ["regular_no_signals", "regular_with_signals", "stress_no_signals", "stress_with_signals"]
const WARMUP := 4.0
const WALKERS_PER_ZEBRA := 2
const OVERLAP := 0.5

var _experiment
var _world
var _view
var _signalized := false
var _stress := false
var _nodes: Array = []
var _ego: Node2D
var _ego_node := -1
var _ego_arm := -1
var _ego_edge := -1
var _config := {}
var _draw_us := 0
var _draw_calls := 0
var _draw_began := 0


func _ready() -> void:
	_run.call_deferred()


func _fail(text: String) -> void:
	push_error("ERROR: TL bench: " + text)
	print("ERROR: TL bench: " + text)
	if OS.get_name() != "Android": get_tree().quit(1)


func _run() -> void:
	var path := DIR + "vlacky-tl-request.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--request="): path = arg.trim_prefix("--request=")
	if not FileAccess.file_exists(path): return _fail("no request")
	_config = JSON.parse_string(FileAccess.get_file_as_string(path))
	if OS.get_name() == "Android": DirAccess.remove_absolute(path)
	var scenario: String = _config.scenario
	if scenario not in SCENARIOS: return _fail("unknown scenario")
	_signalized = scenario.ends_with("_with_signals")
	_stress = scenario.begins_with("stress")
	if _signalized and not ResourceLoader.exists(LIGHTS): return _fail("this revision has no traffic lights")
	_experiment = Experiment.new()
	_experiment.skip_initial_3d = true
	_experiment.render_options = RenderOptions.gameplay()
	_experiment.fixture_name = "stress" if _stress else "regular"
	add_child(_experiment)
	for i in 600:
		await get_tree().process_frame
		if _experiment.ready_for_play: break
	if not _experiment.ready_for_play: return _fail("the world did not start")
	_world = _experiment.world
	_view = _experiment.view
	# A replay must not let the live world run before its first frame.
	if bool(_config.get("freeze", false)): _freeze_world()
	var wanted = _config.get("window", [])
	if OS.get_name() != "Android" and wanted is Array and wanted.size() == 2:
		get_window().size = Vector2i(int(wanted[0]), int(wanted[1]))
		for i in 10: await get_tree().process_frame
	if _world.persistence_enabled: return _fail("persistence must stay off")
	_view.model_lod_enabled = true
	# A replay needs the same global random stream for every vehicle it spawns.
	debug_parts = bool(_config.get("debug_parts", false))
	if int(_config.get("seed", 0)) != 0: seed(int(_config.seed))
	if not _build_world(scenario): return
	_experiment.controller.frame_guard_enabled = bool(_config.guard)
	_hook_overlay_draw()
	var report := {"config": _config, "lights_code": ResourceLoader.exists(LIGHTS), "segments": []}
	for segment in _config.segments:
		var kind := str(segment.get("kind", "measure"))
		if kind == "calibrate":
			var calibration: Dictionary = load(INSTRUMENT).calibrate(int(segment.get("loops", 200000)))
			report.segments.append({"kind": "calibrate", "calibration": calibration, "gpu": RenderingServer.get_video_adapter_name()})
			print("BENCH " + JSON.stringify({"kind": "calibrate", "calibration": calibration}))
			continue
		_set_instrument(str(segment.get("instr", "off")))
		if kind == "replay":
			var replayed: Dictionary = await _replay(segment)
			report.segments.append(replayed)
			print("BENCH " + JSON.stringify({"kind": "replay", "instr": _instr_mode, "initial": replayed.initial, "final": replayed.hashes[-1]}))
			continue
		await _look(segment.view)
		var warm_from := Time.get_ticks_msec()
		while Time.get_ticks_msec() - warm_from < WARMUP * 1000.0: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if segment.view == "cab" and not segment.probes: _start_ride()
		var result: Dictionary = await _measure(segment)
		report.segments.append(result)
		var short := {}
		for key in ["side", "run", "scenario", "view", "probes", "instr", "guard", "frames", "mean_ms", "p50_ms", "p95_ms", "p99_ms", "max_ms", "vehicles", "vehicles_moving", "vehicle_distance", "ego_distance", "trains", "train_distance", "traffic_lights", "ped_links", "live_aspects", "signal_changes", "ped_changes", "lod_on", "lod", "guard_max", "viewport_3d"]:
			if result.has(key): short[key] = result[key]
		for key in ["mean_ms", "p50_ms", "p95_ms", "p99_ms", "max_ms"]: short[key] = snappedf(short[key], 0.01)
		print("BENCH " + JSON.stringify(short))
	if _config.get("picture", false):
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png(path.get_base_dir() + "/vlacky-tl-picture.png")
	var file := FileAccess.open(path.get_base_dir() + "/vlacky-tl-result.json", FileAccess.WRITE)
	if file == null: return _fail("result file")
	file.store_string(JSON.stringify(report))
	file.close()
	print("PROBE_DONE")
	if OS.get_name() != "Android": get_tree().quit()


var _instr_mode := "off"
var debug_parts := false


## Swaps the road traffic script: the production class ("off") or the counting subclass.
func _set_instrument(mode: String) -> void:
	if mode not in ["off", "count", "timed"]:
		_fail("unknown instr " + mode)
		return
	var traffic = _world._traffic
	var want := BASE_TRAFFIC if mode == "off" else INSTRUMENT
	if str(traffic.get_script().resource_path) != want:
		var names := {}
		for property in load(BASE_TRAFFIC).get_script_property_list(): names[property.name] = true
		var kept := {}
		for property in traffic.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and names.has(property.name): kept[property.name] = traffic.get(property.name)
		traffic.set_script(load(want))
		for key in kept: traffic.set(key, kept[key])
		traffic.set_process(true)
	if mode != "off":
		_world._traffic.reset()
		_world._traffic.configure(true, mode == "timed")
	_instr_mode = mode


## Deterministic replay for the inertness proof: every other process is driven by hand,
## the road traffic gets seeded deltas, and the full traffic state is hashed at checkpoints.
func _replay(segment: Dictionary) -> Dictionary:
	var traffic = _world._traffic
	var drivers: Array = _freeze_world()
	for item in _world._cargo:
		if item.has_method("_process"): item.set_process(false)
	for walker in _world._walks._walkers: drivers.append(walker)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(segment.get("seed", 5))
	var deltas: Array = segment.get("deltas", [0.0167, 0.04, 0.025, 0.05, 0.033, 0.04, 0.0167, 0.06])
	var frames := int(segment.get("frames", 1500))
	var every := int(segment.get("every", 150))
	var initial := _state_hash()
	var hashes: Array = []
	var cars: Array = _world._cars.duplicate()
	var last: Array = cars.map(func(car): return car.position)
	var driven := PackedFloat64Array()
	driven.resize(cars.size())
	var signal_keys := {}
	var signal_changes := 0
	var traffic_us := 0
	# `toggle` names a boolean switch of the traffic script (an `opt_*` / `idx_*` flag).
	# Frames alternate with the switch on and off, so machine noise hits both sides alike;
	# the optimisations must give identical results, so the world follows the same course.
	var toggle := str(segment.get("toggle", ""))
	var toggle_us := [0, 0]
	var toggle_frames := [0, 0]
	var started := Time.get_ticks_usec()
	for i in frames:
		var delta: float = deltas[rng.randi_range(0, deltas.size() - 1)]
		if toggle != "": traffic.set(toggle, i % 2 == 0)
		for driver in drivers: driver._process(delta)
		_world._walks._process(delta)
		var traffic_from := Time.get_ticks_usec()
		traffic.run_frame(delta)
		var spent_us := Time.get_ticks_usec() - traffic_from
		traffic_us += spent_us
		toggle_us[i % 2] += spent_us
		toggle_frames[i % 2] += 1
		for k in cars.size():
			driven[k] += last[k].distance_to(cars[k].position)
			last[k] = cars[k].position
		for node in traffic._signal_states:
			var entry: Dictionary = traffic._signal_states[node]
			var key := [int(entry.get("state", -1)), int(entry.get("phase", -1))]
			if signal_keys.has(node) and signal_keys[node] != key: signal_changes += 1
			signal_keys[node] = key
		if i % every == every - 1: hashes.append(_state_hash())
	var spent := Time.get_ticks_usec() - started
	var moving := 0
	var total := 0.0
	for value in driven:
		total += value
		if value >= 20.0: moving += 1
	var out := {"kind": "replay", "instr": _instr_mode, "initial": initial, "hashes": hashes, "frames": frames, "traffic_and_drivers_ms": snappedf(spent / 1000.0, 0.01), "cars": cars.size(), "cars_moving": moving, "car_distance": snappedf(total, 0.1), "signal_changes": signal_changes, "traffic_us_per_frame": snappedf(float(traffic_us) / frames, 0.01)}
	var net = _world._roads.network
	var straight := 0
	for edge_id in net.edges.size():
		if traffic._edge_straight(net, edge_id): straight += 1
	out.edges = net.edges.size()
	out.straight_edges = straight
	if toggle != "":
		traffic.set(toggle, true)
		out.toggle = toggle
		out.toggle_on_us_per_frame = snappedf(float(toggle_us[0]) / maxi(1, toggle_frames[0]), 0.01)
		out.toggle_off_us_per_frame = snappedf(float(toggle_us[1]) / maxi(1, toggle_frames[1]), 0.01)
	if _instr_mode != "off": out.instrument = traffic.report()
	return out


## Stops every process of the world and returns the nodes the replay drives by hand.
func _freeze_world() -> Array:
	_world._traffic.set_process(false)
	var drivers: Array = []
	if _world.get("_helpers") != null: _world._helpers.set_process(false)
	_world._walks.set_process(false)
	for train in _world._trains:
		train.set_process(false)
		drivers.append(train)
	for feature in _world.world_state.features + _world.world_state.road_crossings + _world.world_state.rail_bridges:
		if feature.has_method("_process"):
			feature.set_process(false)
			drivers.append(feature)
	return drivers


func _state_hash() -> String:
	var traffic = _world._traffic
	var cars: Array = _world._cars
	var state: Array = []
	for car in cars:
		state.append([car.position, car.rotation, car.speed, car.road, car.offset, car.direction, car.edge, car.progress, car.turn.get("distance", -1.0), car.turn.get("road", -1), car.plan.get("road", -1),
			car.choice, car.waiting, car.wait_seconds, car.stopped, car.pass_phase, car.lane_mix, car.crossing_retreat, car.held_node, car.dwell_remaining, car.lane_yaw, car.priority_since, car.won_since, car.stop_since])
	var owners: Array = []
	for node in traffic._owners: owners.append([node, cars.find(traffic._owners[node])])
	owners.sort()
	state.append(owners)
	state.append([traffic._sim_time, traffic._substep_serial])
	var signals: Array = []
	for node in traffic._signal_states:
		var entry: Dictionary = traffic._signal_states[node]
		signals.append([node, entry.get("phase", -1), entry.get("state", -1), entry.get("elapsed", -1.0), entry.get("conflict_wait", -1.0)])
	signals.sort()
	state.append(signals)
	for crossing in _world._roads.crossings: state.append([crossing.feature.barrier, crossing.feature.approaching])
	for train in _world._trains: state.append([train.get("_head"), train.get("_speed"), train.is_stopped()])
	for walker in _world._walks._walkers: state.append([walker.global_position])
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(state))
	var full := context.finish().hex_encode().substr(0, 20)
	if debug_parts:
		var parts: Array = []
		for part in state:
			var each := HashingContext.new()
			each.start(HashingContext.HASH_SHA256)
			each.update(var_to_bytes(part))
			parts.append(each.finish().hex_encode().substr(0, 6))
		print("PARTS ", full, " ", parts)
	return full


func _look(kind: String) -> void:
	if kind == "cab":
		_experiment.set_mode(1)
		_experiment.selected_road_id = _ego.get_instance_id()
		_experiment.controller.set_mode(2, _ego.get_instance_id())
		return
	_experiment.set_mode(1)
	var focus := Vector2(1248, 864)
	var distance := 26.0
	if kind == "junction":
		focus = Vector2(1248, 1254) if _stress else Vector2(650, 1254)
		distance = 9.0
	_experiment.controller._focus = Experiment.View.point(focus)
	_experiment.controller._distance = distance
	_experiment.controller._update_camera(0)


## Roads, zebras, signals, vehicles and walkers on top of the shared fixture.
func _build_world(scenario: String) -> bool:
	var stress := _stress
	if stress:
		_clear_cars(_world._cars.duplicate())
		# A 2 x 3 grid. The two outer columns and both streets keep the
		# fixture's railway crossings, bridges and bus stops.
		_world._roads.replace([
			PackedVector2Array([Vector2(120, 390), Vector2(2448, 390)]), PackedVector2Array([Vector2(120, 1254), Vector2(2448, 1254)]),
			PackedVector2Array([Vector2(650, 390), Vector2(650, 1684)]), PackedVector2Array([Vector2(1248, 160), Vector2(1248, 1684)]), PackedVector2Array([Vector2(1898, 390), Vector2(1898, 1684)])])
	var network = _world._roads.network
	var points: Array = [Vector2(650, 390), Vector2(1898, 390), Vector2(650, 1254), Vector2(1898, 1254)]
	if stress: points += [Vector2(1248, 390), Vector2(1248, 1254)]
	for point in points:
		for id in network.nodes.size():
			if network.nodes[id].ports.size() >= 3 and network.nodes[id].position.distance_to(point) < 8.0: _nodes.append(id)
	if _nodes.size() != points.size():
		_fail("expected %d junctions, found %d" % [points.size(), _nodes.size()])
		return false
	# One zebra per junction: 100 map units out on the west arm, but 140 on the
	# cross street of the middle column, where a bridge ramp takes the main road.
	var paths: Array = []
	for point in points:
		if point.x == 1248:
			var crossing: Vector2 = point + Vector2(0, 140 if point.y == 390 else -140)
			paths.append(PackedVector2Array([crossing + Vector2(-62, 0), crossing + Vector2(100, 0)]))
		else: paths.append(PackedVector2Array([point + Vector2(-100, -100), point + Vector2(-100, 100)]))
	_world._walkways.replace(paths)
	if _world._walkways.pedestrian_crossings.roads.size() != points.size():
		_fail("expected %d zebras, found %d" % [points.size(), _world._walkways.pedestrian_crossings.roads.size()] + str(_world._walkways.pedestrian_crossings.roads.map(func(crossing): return crossing.point)))
		return false
	if _signalized:
		for node in _nodes:
			var placed: Dictionary = _world._roads.apply_traffic_light(node)
			if not placed.changed:
				_fail("traffic light refused: " + str(placed.reason))
				return false
		if _world._roads.ped_signal_by_crossing.size() != points.size():
			_fail("only %d of %d zebras got pedestrian signals" % [_world._roads.ped_signal_by_crossing.size(), points.size()])
			return false
	_world._traffic.adopt_network()
	if stress:
		var buses := int(_config.get("buses", 4))
		var plain := int(_config.get("cars", 20))
		_spawn_grid(buses, "bus")
		_spawn_grid(plain, "car")
		if _world._cars.size() != buses + plain:
			_fail("only %d of %d vehicles fit" % [_world._cars.size(), buses + plain])
			return false
		for car in _world._cars:
			if car.kind == "car":
				_ego = car
				break
	else:
		if true:
			_clear_cars(_world._cars.filter(func(car): return Rect2(120, 1200, 530, 110).has_point(car.position)))
			_clear_cars(_world._cars.slice(7))
			_spawn("car", Vector2(430, 1267))
			_ego = _world._cars[-1]
			_ego.stopped = true
		if _world._cars.size() != 8:
			_fail("expected 8 vehicles, found %d" % _world._cars.size())
			return false
	for car in _world._cars:
		if car != _ego: car.stopped = false
	_spawn_walkers(paths)
	_world._select_tool(Main.Toolbar.Action.HAND)
	_world.world_state.notify_edited()
	return true


func _clear_cars(gone: Array) -> void:
	for car in gone:
		for seat in car.seats:
			if seat.load_item != null: _world._cargo.erase(seat.load_item)
		_world._cars.erase(car)
		car.queue_free()
	_world._traffic.adopt_network()


func _spawn(kind: String, at: Vector2) -> void:
	_world._select_tool(Main.Toolbar.Action.BUS if kind == "bus" else Main.Toolbar.Action.CAR)
	_world._place_car(at)


## Spreads vehicles over all roads, both directions, in a fixed order.
func _spawn_grid(count: int, kind: String) -> void:
	var target: int = _world._cars.size() + count
	for wave in 40:
		for road in _world._roads.network.curves:
			if _world._cars.size() >= target: return
			var offset := 90.0 + wave * 85.0
			if offset > road.get_baked_length() - 70.0: continue
			var at: Transform2D = road.sample_baked_with_rotation(offset)
			var side := 1.0 if (wave + _world._cars.size()) % 2 == 0 else -1.0
			_spawn(kind, at.origin + Vector2(-at.x.y, at.x.x) * side * 13.0)


## Figures pacing over every zebra through the game's own walk steps, so they
## wait at a red pedestrian signal and hold cars while they cross.
func _spawn_walkers(paths: Array) -> void:
	for path in paths:
		for i in int(_config.get("walkers", WALKERS_PER_ZEBRA)):
			var walker := Main.Cargo.new()
			walker.character_kind = "person"
			_world._cargo_layer.add_child(walker)
			walker.place(_world._cargo_layer, path[i % 2], false)
			_world._cargo.append(walker)
			walker.walk_goal = {"node": null, "slot": "door"}
			_world._walks._walkers.append(walker)
			var route: Array = []
			# More legs than any run can walk: these figures never arrive.
			for leg in 1000: route.append(path[(i + 1 + leg) % 2])
			_world._walks._step(walker, {}, route, 0)


## Times the 2D signal overlay's _draw callback (CanvasItem draw signal order = connection order).
func _hook_overlay_draw() -> void:
	var roads = _world._roads
	var overlay = roads.get("_signal_overlay")
	if overlay == null: return
	overlay.draw.disconnect(roads._draw_signals)
	overlay.draw.connect(func(): _draw_began = Time.get_ticks_usec())
	overlay.draw.connect(roads._draw_signals)
	overlay.draw.connect(func():
		_draw_us += Time.get_ticks_usec() - _draw_began
		_draw_calls += 1)


## The ride starts as the crossing street turns green, so the car meets a red
## light; from here on the controller runs by itself.
func _start_ride() -> void:
	if _stress:
		return
	var traffic = _world._traffic
	for node in _nodes:
		if _world._roads.network.nodes[node].position.distance_to(Vector2(650, 1254)) < 8.0: _ego_node = node
	if not _signalized:
		_ego.stopped = false
		return
	var info: Dictionary = _world._roads.signal_nodes[_ego_node]
	_ego_edge = _ego.edge
	_ego_arm = int(info.lane_to_arm.get(_ego.edge * 2 + (1 if _ego.direction > 0 else 0), -1))
	var lights = load(LIGHTS)
	var state: Dictionary = traffic._signal_states[_ego_node]
	state.phase = (int(info.arm_group[_ego_arm]) + 1) % info.groups.size()
	state.next_phase = state.phase
	state.state = lights.STATE_GREEN
	state.elapsed = 0.0
	state.conflict_wait = 0.0
	if traffic._publish_signal(_ego_node): _world.world_state.traffic_light_revision += 1
	_ego.stopped = false


func _lod_evidence() -> Dictionary:
	var cars := {"0": 0, "1": 0, "2": 0}
	var stack: Array = [_view]
	var light_batches := 0
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if node.has_meta("lod_level") and node is Node3D and node.is_visible_in_tree():
			var key := str(node.get_meta("lod_level"))
			cars[key] = int(cars.get(key, 0)) + 1
		if node.has_meta("traffic_lights_lod"): light_batches += 1
	var out := {"model_lod": cars, "light_batches": light_batches}
	if _signalized:
		var at: Vector3 = _experiment.viewport_3d.get_camera_3d().global_position
		var by := {"lod0": 0, "lod1": 0, "hidden": 0, "in_view": 0, "vehicle": 0, "pedestrian": 0}
		for mark in _world.world_state.traffic_light_marks:
			var point: Vector3 = Experiment.View.point(mark.position, 0.5)
			var far := at.distance_to(point)
			by["lod0" if far < 22.0 else ("lod1" if far < 56.0 else "hidden")] += 1
			by[mark.kind] += 1
			if far < 56.0 and _experiment.viewport_3d.get_camera_3d().is_position_in_frustum(point): by.in_view += 1
		out.lights = by
	return out


func _measure(segment: Dictionary) -> Dictionary:
	var seconds := float(segment.seconds)
	var probes := bool(segment.probes)
	var cars: Array = _world._cars.duplicate()
	var times := PackedFloat64Array()
	var poses: Array = []
	var states := {}
	var switched := {}
	var changes := 0
	var ped_changes := 0
	var revision := -1
	var ride := {"stopped_at_red_s": -1.0, "green_s": -1.0, "through_s": -1.0}
	var walkers: Array = _world._walks._walkers.duplicate()
	var walked := 0.0
	var trains: Array = _world._trains.duplicate()
	var train_at: Array = trains.map(func(item): return item.cars[0].global_position)
	var train_walked := 0.0
	var train_head := PackedFloat64Array()
	for train in trains: train_head.append(train._head)
	var walker_at: Array = walkers.map(func(item): return item.global_position)
	var draws := 0.0
	var builds: int = _view.geometry_builds
	var want := bool(segment.get("series", false)) or probes
	var series := {"frame_id": [], "revision": [], "substeps": [], "process_ms": [], "physics_ms": [], "vp_cpu_ms": [], "vp_gpu_ms": [], "draws": [], "objects": [], "draw2d_us": [], "draw2d_calls": [], "wall_ms": []}
	var tracked := {"process": "traffic.process", "signals": "tl._step_signals", "advance": "traffic.advance", "train": "train.process", "controller": "controller.process", "sync": "view.sync", "lights": "view.traffic_lights"}
	if probes:
		for key in tracked: series[key] = []
	var totals := {}
	var last_draw_us := _draw_us
	var last_draw_calls := _draw_calls
	var last_serial := int(_world._traffic.get("_substep_serial"))
	var vp: RID = _experiment.viewport_3d.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, want)
	var guard_max := 0
	var lod := _lod_evidence()
	var clock: float = _world._traffic.sim_time()
	for i in 5: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	Probe.reset()
	Probe.enabled = probes
	if _instr_mode != "off": _world._traffic.reset()
	var from := Time.get_ticks_usec()
	var previous := from
	while true:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - previous) / 1000.0)
		previous = now
		var at := (now - from) / 1000000.0
		var pose := PackedVector3Array()
		for car in cars: pose.append(Vector3(car.position.x, car.position.y, car.rotation))
		poses.append(pose)
		for i in trains.size():
			train_walked += train_at[i].distance_to(trains[i].cars[0].global_position)
			train_at[i] = trains[i].cars[0].global_position
		for i in walkers.size():
			walked += walker_at[i].distance_to(walkers[i].global_position)
			walker_at[i] = walkers[i].global_position
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		if want:
			var serial := int(_world._traffic.get("_substep_serial"))
			series.frame_id.append(Engine.get_process_frames())
			series.substeps.append(serial - last_serial)
			last_serial = serial
			series.draw2d_us.append(_draw_us - last_draw_us)
			series.draw2d_calls.append(_draw_calls - last_draw_calls)
			last_draw_us = _draw_us
			last_draw_calls = _draw_calls
			series.revision.append(_world.world_state.get("traffic_light_revision"))
			series.process_ms.append(snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01))
			series.physics_ms.append(snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01))
			series.vp_cpu_ms.append(snappedf(RenderingServer.viewport_get_measured_render_time_cpu(vp), 0.01))
			series.vp_gpu_ms.append(snappedf(RenderingServer.viewport_get_measured_render_time_gpu(vp), 0.01))
			series.draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			series.objects.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
			series.wall_ms.append(snappedf(Time.get_unix_time_from_system() * 1000.0 - 1.0e12, 1.0))
			if probes:
				for key in tracked:
					var sum: int = Probe.total_us(tracked[key])
					series[key].append(sum - int(totals.get(key, 0)))
					totals[key] = sum
		guard_max = maxi(guard_max, _experiment.controller.frame_guard.level)
		if _signalized and _world.world_state.traffic_light_revision != revision:
			revision = _world.world_state.traffic_light_revision
			for node in _world.world_state.traffic_light_aspects:
				var entry: Dictionary = _world.world_state.traffic_light_aspects[node]
				var key := [int(entry.state), int(entry.phase)]
				var peds: Dictionary = entry.get("ped_green", {}).duplicate()
				if states.has(node):
					if states[node][0] != key:
						changes += 1
						switched[node] = true
					if states[node][1] != peds: ped_changes += 1
				states[node] = [key, peds]
		if segment.view == "cab" and _signalized and _ego_node >= 0:
			var aspect: int = _world._traffic.signal_aspect(_ego_node, _ego_arm)
			if ride.stopped_at_red_s < 0.0 and aspect == 0 and _ego.edge == _ego_edge and _ego.speed < 1.0 and at > 0.5: ride.stopped_at_red_s = at
			if ride.stopped_at_red_s >= 0.0 and ride.green_s < 0.0 and aspect == 2: ride.green_s = at
			if ride.green_s >= 0.0 and ride.through_s < 0.0 and _ego.edge != _ego_edge and _ego.turn.is_empty(): ride.through_s = at
		if at >= seconds: break
	Probe.enabled = false
	var cpu := Probe.snapshot()
	var result := {"view": segment.view, "probes": probes, "scenario": _config.scenario, "side": _config.side, "run": _config.run, "guard": _config.guard, "frames": times.size(), "seconds": (previous - from) / 1000000.0}
	result.merge(_frame_stats(times))
	result.merge(_travel(cars, poses))
	result.sim_seconds = snappedf(_world._traffic.sim_time() - clock, 0.01)
	if _ego != null: result.ego_distance = result.distance_by_vehicle[cars.find(_ego)]
	result.walkers = walkers.size()
	result.walker_distance = snappedf(walked, 0.1)
	result.trains = _world._trains.size()
	result.train_distance = snappedf(train_walked, 0.1)
	result.train_head_delta = Array(train_head).map(func(v): return v)
	for i in trains.size(): result.train_head_delta[i] = snappedf(trains[i]._head - train_head[i], 0.1)
	result.junctions = _nodes.size()
	result.zebras = _world._walkways.pedestrian_crossings.roads.size()
	result.traffic_lights = _world._roads.signal_nodes.size() if _signalized else 0
	result.ped_links = _world._roads.ped_signal_by_crossing.size() if _signalized else 0
	result.live_aspects = states.size()
	result.signal_changes = changes
	result.ped_changes = ped_changes
	result.junctions_switched = switched.size()
	if segment.view == "cab" and _signalized: result.ride = ride
	result.draw_calls_mean = snappedf(draws / times.size(), 0.1)
	result.geometry_builds = _view.geometry_builds - builds
	result.mode = _experiment.mode
	result.lod = lod
	result.lod_on = _view.model_lod_enabled
	result.guard_max = guard_max
	result.profile = _view.options.profile
	result.shadows = _view.sun.shadow_enabled
	result.viewport_3d = [_experiment.viewport_3d.size.x, _experiment.viewport_3d.size.y]
	result.window = [get_window().size.x, get_window().size.y]
	result.gpu = RenderingServer.get_video_adapter_name()
	result.refresh = DisplayServer.screen_get_refresh_rate()
	result.persistence = _world.persistence_enabled
	result.frame_ms = Array(times).map(func(ms): return snappedf(ms, 0.01))
	if want: result.series = series
	result.instr = _instr_mode
	if _instr_mode != "off": result.instrument = _world._traffic.report()
	if probes:
		var shown := {}
		for name in cpu.probes:
			var probe: Dictionary = cpu.probes[name]
			shown[name] = {"ms": snappedf(probe.inclusive_ms / times.size(), 0.0001), "excl": snappedf(probe.exclusive_ms / times.size(), 0.0001), "calls": probe.calls, "longest_ms": probe.longest_ms}
		result.cpu = shown
		result.cpu_counters = cpu.counters
	return result


func _frame_stats(times: PackedFloat64Array) -> Dictionary:
	var sorted := times.duplicate()
	sorted.sort()
	var count := sorted.size()
	var total := 0.0
	var over := {"over_16_7": 0, "over_33_3": 0, "over_40": 0, "over_50": 0, "over_100": 0}
	for ms in sorted:
		total += ms
		if ms > 16.7: over.over_16_7 += 1
		if ms > 33.34: over.over_33_3 += 1
		if ms > 40.0: over.over_40 += 1
		if ms > 50.0: over.over_50 += 1
		if ms > 100.0: over.over_100 += 1
	return {"mean_ms": total / count, "p50_ms": sorted[count / 2], "p95_ms": sorted[ceili(count * 0.95) - 1], "p99_ms": sorted[ceili(count * 0.99) - 1], "max_ms": sorted[-1], "outliers": over, "slowest_ms": Array(sorted.slice(maxi(0, count - 5)))}


## Distance driven by every car and the smallest gap any two bodies had.
func _travel(cars: Array, poses: Array) -> Dictionary:
	var driven := PackedFloat64Array()
	driven.resize(cars.size())
	var smallest := INF
	var overlaps := {}
	for f in poses.size():
		var pose: PackedVector3Array = poses[f]
		for i in cars.size():
			var at := Vector2(pose[i].x, pose[i].y)
			if f > 0: driven[i] += at.distance_to(Vector2(poses[f - 1][i].x, poses[f - 1][i].y))
			for j in range(i + 1, cars.size()):
				var other := Vector2(pose[j].x, pose[j].y)
				if at.distance_squared_to(other) > 10000.0: continue
				var gap: float = _world._traffic.capsule_gap(at, pose[i].z, other, pose[j].z, cars[i].body_half_length() - 8.0, cars[j].body_half_length() - 8.0)
				smallest = minf(smallest, gap)
				if gap <= OVERLAP: overlaps[Vector2i(i, j)] = true
	var total := 0.0
	var moving := 0
	for value in driven:
		total += value
		if value >= 20.0: moving += 1
	return {"vehicles": cars.size(), "buses": cars.filter(func(car): return car.kind == "bus").size(), "vehicles_moving": moving, "vehicle_distance": snappedf(total, 0.1), "distance_by_vehicle": Array(driven).map(func(value): return snappedf(value, 0.1)), "collisions": overlaps.size(), "smallest_gap": snappedf(smallest, 0.01) if is_finite(smallest) else -1.0}
