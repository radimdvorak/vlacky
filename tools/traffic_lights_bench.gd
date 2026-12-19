extends SceneTree
## PC smoothness benchmark of the automatic traffic lights (Stage E): real
## Main + WorldView + ViewMode, real time, model LOD on, never saves. One
## process measures one scenario; compare runs, not windows of one run.
## Needs a window (not --headless):
##   godot --path . --script res://tools/traffic_lights_bench.gd -- --scenario=regular_with_signals --report=C:/temp/run.json
## Scenarios: regular_no_signals, regular_with_signals, stress_no_signals,
## stress_with_signals, cab_through_signal. The _no_signals worlds are the
## same layouts with the same zebras and walkers, only without the lights;
## they also run on revisions that do not know traffic lights (pass this
## file by its absolute path with --path <older checkout>).
## --seconds=12      measured window (the cab ride extends it until it is through)
## --uncapped        no vsync and no frame cap: shows the cost below the refresh rate
## --probes          CPU probes on; attribution only, their overhead is in the frames
## --liveness=60     afterwards, simulated seconds at 4x to look for stuck cars
## --picture=x.png   the measured view, saved after the window
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Main := preload("res://scripts/main.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const LIGHTS := "res://scripts/traffic_lights.gd"
const SCENARIOS := ["regular_no_signals", "regular_with_signals", "stress_no_signals", "stress_with_signals", "cab_through_signal"]
const WARMUP := 2.5
const CAB_LIMIT := 30.0
const WALKERS_PER_ZEBRA := 2
## The body axes of two cars closer than this overlap (as in play_traffic).
const OVERLAP := 0.5
## As in tests/simulation/play_watch.gd: active, yet this long in one place.
const STALL_SECONDS := 40.0
const STALL_RADIUS := 20.0
const PROBES := ["traffic.process", "traffic.advance", "traffic.grid_build", "traffic.grid_index", "view.sync", "view.traffic_lights", "controller.process", "state.read_vehicles"]

var _args := {"scenario": "", "report": "", "picture": "", "seconds": "12", "liveness": "0", "uncapped": "", "probes": ""}
var _experiment
var _world
var _view
var _signalized := false
var _nodes: Array = []
var _ego: Node2D
var _ego_node := -1
var _ego_arm := -1
var _ego_edge := -1


func _initialize() -> void:
	_run.call_deferred()


func _fail(text: String) -> void:
	push_error("TL bench: " + text)
	quit(1)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		if not _args.has(pair[0]): return _fail("unknown argument " + arg)
		_args[pair[0]] = pair[1] if pair.size() > 1 else "on"
	var scenario: String = _args.scenario
	if scenario not in SCENARIOS: return _fail("choose --scenario from " + ", ".join(SCENARIOS))
	if DisplayServer.get_name() == "headless": return _fail("needs a window, not --headless")
	_signalized = not scenario.ends_with("_no_signals")
	if _signalized and not ResourceLoader.exists(LIGHTS): return _fail("this revision has no traffic lights")
	if _args.uncapped == "on":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	_experiment = Experiment.new()
	_experiment.skip_initial_3d = true
	# The picture settings of the game; the experiment's own default is a
	# historical diagnostic profile without LOD and figure animation.
	_experiment.render_options = RenderOptions.gameplay()
	_experiment.fixture_name = "stress" if scenario.begins_with("stress") else "regular"
	root.add_child(_experiment)
	for i in 600:
		await process_frame
		if _experiment.ready_for_play: break
	if not _experiment.ready_for_play: return _fail("the world did not start")
	_world = _experiment.world
	_view = _experiment.view
	if _world.persistence_enabled: return _fail("persistence must stay off")
	_view.model_lod_enabled = true
	if not _build_world(scenario): return
	if scenario == "cab_through_signal":
		_experiment.set_mode(1)
		_experiment.selected_road_id = _ego.get_instance_id()
		_experiment.controller.set_mode(2, _ego.get_instance_id())
	else:
		_experiment.set_mode(1)
		_experiment.controller._focus = Experiment.View.point(Vector2(1248, 864))
		_experiment.controller._distance = 26.0
		_experiment.controller._update_camera(0)
	var warm_from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - warm_from < WARMUP * 1000.0: await process_frame
	await RenderingServer.frame_post_draw
	if _ego != null: _start_ride()
	var result: Dictionary = await _measure(float(_args.seconds))
	if not String(_args.picture).is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_args.picture)
	if float(_args.liveness) > 0.0: result.liveness = await _liveness(float(_args.liveness))
	var problem := _problem(result)
	result.ok = problem.is_empty()
	result.problem = problem
	print("TL_BENCH ", JSON.stringify(result))
	if not String(_args.report).is_empty():
		var file := FileAccess.open(_args.report, FileAccess.WRITE)
		file.store_string(JSON.stringify(result, "\t"))
		file.close()
	if not problem.is_empty(): return _fail(problem)
	quit()


## Roads, zebras, signals, vehicles and walkers on top of the shared fixture.
func _build_world(scenario: String) -> bool:
	var stress := scenario.begins_with("stress")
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
		_spawn_grid(4, "bus")
		_spawn_grid(20, "car")
		if _world._cars.size() != 24:
			_fail("only %d of 24 vehicles fit" % _world._cars.size())
			return false
	else:
		# Keep eight of the fixture's ten vehicles; the cab ride swaps in its
		# own car on a free approach to the junction at (650, 1254).
		if scenario == "cab_through_signal":
			_clear_cars(_world._cars.filter(func(car): return Rect2(120, 1200, 530, 110).has_point(car.position)))
			_clear_cars(_world._cars.slice(7))
			_spawn("car", Vector2(430, 1267))
			_ego = _world._cars[-1]
			_ego.stopped = true
		else: _clear_cars(_world._cars.slice(8))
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
		for i in WALKERS_PER_ZEBRA:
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


## The ride starts as the crossing street turns green, so the car meets a red
## light; from here on the controller runs by itself.
func _start_ride() -> void:
	var traffic = _world._traffic
	for node in _nodes:
		if _world._roads.network.nodes[node].position.distance_to(Vector2(650, 1254)) < 8.0: _ego_node = node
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


func _measure(seconds: float) -> Dictionary:
	var cars: Array = _world._cars.duplicate()
	var times := PackedFloat64Array()
	var poses: Array = []
	var states := {}
	var transitions := {}
	var changes := 0
	var ped_changes := 0
	var green_starts := 0
	var revision := -1
	var ride := {"stopped_at_red_s": -1.0, "green_s": -1.0, "through_s": -1.0}
	var walkers: Array = _world._walks._walkers.duplicate()
	var walked := 0.0
	var walker_at: Array = walkers.map(func(item): return item.global_position)
	var draws := 0.0
	var builds: int = _view.geometry_builds
	var guard_max := 0
	var probes: bool = _args.probes == "on"
	Probe.reset()
	Probe.enabled = probes
	var from := Time.get_ticks_usec()
	var previous := from
	while true:
		await process_frame
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - previous) / 1000.0)
		previous = now
		var at := (now - from) / 1000000.0
		# Only plain records here; everything costly is evaluated afterwards.
		var pose := PackedVector3Array()
		for car in cars: pose.append(Vector3(car.position.x, car.position.y, car.rotation))
		poses.append(pose)
		for i in walkers.size():
			walked += walker_at[i].distance_to(walkers[i].global_position)
			walker_at[i] = walkers[i].global_position
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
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
						transitions[node] = int(transitions.get(node, 0)) + 1
						if key[0] == 0: green_starts += 1
					if states[node][1] != peds: ped_changes += 1
				states[node] = [key, peds]
		if _ego != null:
			var aspect: int = _world._traffic.signal_aspect(_ego_node, _ego_arm)
			if ride.stopped_at_red_s < 0.0 and aspect == 0 and _ego.edge == _ego_edge and _ego.speed < 1.0 and at > 0.5: ride.stopped_at_red_s = at
			if ride.stopped_at_red_s >= 0.0 and ride.green_s < 0.0 and aspect == 2: ride.green_s = at
			if ride.green_s >= 0.0 and ride.through_s < 0.0 and _ego.edge != _ego_edge and _ego.turn.is_empty(): ride.through_s = at
			if at >= CAB_LIMIT or (at >= seconds and ride.through_s >= 0.0 and at >= ride.through_s + 1.5): break
		elif at >= seconds: break
	Probe.enabled = false
	var cpu := Probe.snapshot()
	var result := {"scenario": _args.scenario, "uncapped": _args.uncapped == "on", "probes_on": probes, "frames": times.size(), "measured_seconds": (previous - from) / 1000000.0}
	result.merge(_frame_stats(times))
	var travel := _travel(cars, poses)
	result.merge(travel)
	result.walker_count = walkers.size()
	result.walker_distance = snappedf(walked, 0.1)
	result.trains = _world._trains.size()
	result.traffic_lights = _nodes.size() if _signalized else 0
	result.junctions = _nodes.size()
	result.zebras = _world._walkways.pedestrian_crossings.roads.size()
	result.ped_signals = _world._roads.ped_signal_by_crossing.size() if _signalized else 0
	result.signal_state_transitions = changes
	result.signal_green_starts = green_starts
	result.signal_ped_changes = ped_changes
	result.signal_junctions_switched = transitions.size()
	if _ego != null: result.ride = ride
	result.draw_calls_mean = snappedf(draws / times.size(), 0.1)
	result.geometry_builds_in_window = _view.geometry_builds - builds
	result.mode = _experiment.mode
	result.chase_camera = _world.chase_camera
	result.model_lod_enabled = _view.model_lod_enabled
	result.persistence_enabled = _world.persistence_enabled
	result.frame_guard_max_level = guard_max
	result.render_profile = _view.options.profile
	result.msaa = _experiment.viewport_3d.msaa_3d
	result.person_walk = _view.options.person_walk_request
	result.shadows = _view.sun.shadow_enabled
	result.viewport = [root.size.x, root.size.y]
	result.viewport_3d = [_experiment.viewport_3d.size.x, _experiment.viewport_3d.size.y]
	result.device = RenderingServer.get_video_adapter_name()
	result.driver = RenderingServer.get_video_adapter_api_version()
	result.renderer = RenderingServer.get_current_rendering_method()
	result.vsync = DisplayServer.window_get_vsync_mode()
	result.refresh_rate = DisplayServer.screen_get_refresh_rate()
	result.godot = Engine.get_version_info().string
	result.timestamp = Time.get_datetime_string_from_system(true) + "Z"
	if probes:
		var shown := {}
		for name in PROBES:
			var probe: Dictionary = cpu.probes.get(name, {})
			if probe.is_empty(): continue
			shown[name] = {"ms_per_frame": snappedf(probe.inclusive_ms / times.size(), 0.0001), "exclusive_ms_per_frame": snappedf(probe.exclusive_ms / times.size(), 0.0001), "calls": probe.calls, "longest_ms": probe.longest_ms}
		result.cpu = shown
		result.cpu_counters = cpu.counters
	return result


func _frame_stats(times: PackedFloat64Array) -> Dictionary:
	var sorted := times.duplicate()
	sorted.sort()
	var count := sorted.size()
	var total := 0.0
	var over := {"over_16_7": 0, "over_33_3": 0, "over_50": 0, "over_100": 0}
	for ms in sorted:
		total += ms
		if ms > 16.7: over.over_16_7 += 1
		if ms > 33.34: over.over_33_3 += 1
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


## Not a smoothness window: the same world runs on at 4x game speed to see
## whether any active car stays in one place longer than the game watchdog allows.
func _liveness(seconds: float) -> Dictionary:
	var cars: Array = _world._cars.duplicate()
	var anchors: Array = cars.map(func(car): return car.position)
	var waits := PackedFloat64Array()
	waits.resize(cars.size())
	var longest := 0.0
	var where := {}
	var poses: Array = []
	var from: float = _world._traffic.sim_time()
	var last := from
	var wall := Time.get_ticks_msec()
	Engine.time_scale = 4.0
	while _world._traffic.sim_time() - from < seconds and Time.get_ticks_msec() - wall < seconds * 2000.0:
		await process_frame
		var now: float = _world._traffic.sim_time()
		var pose := PackedVector3Array()
		for i in cars.size():
			var car: Node2D = cars[i]
			pose.append(Vector3(car.position.x, car.position.y, car.rotation))
			if car.stopped or car.position.distance_to(anchors[i]) > STALL_RADIUS:
				anchors[i] = car.position
				waits[i] = 0.0
			else: waits[i] += now - last
			if waits[i] > longest:
				longest = waits[i]
				where = {"kind": car.kind, "at": [roundi(car.position.x), roundi(car.position.y)], "held_at_junction": car.junction_held, "since_s": snappedf(now - from - longest, 0.1)}
		poses.append(pose)
		last = now
	Engine.time_scale = 1.0
	var travel := _travel(cars, poses)
	return {"simulated_seconds": snappedf(last - from, 0.1), "longest_wait_s": snappedf(longest, 0.1), "longest_wait": where, "stalled_now": Array(waits).filter(func(value): return value > STALL_SECONDS).size(), "stalls": 1 if longest > STALL_SECONDS else 0, "vehicle_distance": travel.vehicle_distance, "vehicles_moving": travel.vehicles_moving, "collisions": travel.collisions, "smallest_gap": travel.smallest_gap}


## Why this run proves nothing (or shows a defect); empty when it is valid.
func _problem(result: Dictionary) -> String:
	if result.vehicle_distance < 100.0: return "the vehicles did not drive"
	if result.collisions > 0: return "%d pairs of vehicles overlapped" % result.collisions
	if _signalized and result.signal_state_transitions == 0: return "no traffic light changed"
	if not result.model_lod_enabled: return "model LOD was off"
	if _ego != null and (result.mode != 2 or result.ride.through_s < 0.0): return "the cab did not stop at red and drive through: " + str(result.ride)
	if result.has("liveness") and (result.liveness.stalls > 0 or result.liveness.collisions > 0): return "stuck or overlapping cars: " + str(result.liveness)
	return ""
