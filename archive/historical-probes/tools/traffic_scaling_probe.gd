extends SceneTree
## Scaling and replay probe of the road traffic (PC, headless).
##   --mode=scale   cost of one traffic frame for growing worlds, plus how many
##                  cars, crossings and turns the searches looked at
##   --mode=replay  deterministic replay: a hash of the full traffic state at
##                  checkpoints; compare two runs (before/after a change) with
##                  diff, the lines must be identical
##   --only=<name>  run only the scenarios whose name contains this text
##   --flags=       search structures to use: all (default), none, or a list of
##                  crossings,leader,candidates,grid
## Worlds are built by hand (limits of the game are not touched): 8 vertical
## roads, optional horizontal roads (dense network = junctions) and a number of
## rails that cross a chosen group of the vertical roads (= crossings).
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")
const Stats := preload("res://scripts/simulation_stats.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const ROADS := 8
const ROAD_X := 160.0
const ROAD_GAP := 300.0
const ROAD_TOP := 100.0
const ROAD_BOTTOM := 1620.0
const CROSS_ROADS_Y := [420.0, 960.0, 1400.0]
const RAIL_Y := [200.0, 300.0, 680.0, 780.0, 1120.0, 1220.0, 1520.0, 1600.0]

var _world: Main
var _flags := "all"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var mode := "scale"
	var only := ""
	var frame := 0.04
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="): mode = arg.trim_prefix("--mode=")
		elif arg.begins_with("--only="): only = arg.trim_prefix("--only=")
		elif arg.begins_with("--frame="): frame = float(arg.trim_prefix("--frame="))
		elif arg.begins_with("--flags="): _flags = arg.trim_prefix("--flags=")
	var scenarios := _scenarios(mode)
	for scenario in scenarios:
		if only != "" and only not in scenario.name: continue
		if mode == "scale": await _scale(scenario, frame)
		else: await _replay(scenario)
	quit()


## name, cars, dense (horizontal roads), rails, crossing roads, first crossing road, placement
func _scenarios(mode: String) -> Array:
	var list: Array = []
	if mode == "scale":
		for cars in [4, 8, 16, 32]:
			list.append(_s("cars%d_sparse_c8" % cars, cars, false, 2, 4, 0, "spread"))
		for crossings in [[0, 0], [1, 2], [2, 4], [4, 4], [4, 8]]:
			list.append(_s("x%d_spread32_dense" % (crossings[0] * crossings[1]), 32, true, crossings[0], crossings[1], 0, "spread"))
		# Cars on road 0, crossings only on the far roads: unrelated crossings.
		for crossings in [[0, 0], [1, 2], [2, 4], [4, 4]]:
			list.append(_s("far_x%d_cars16" % (crossings[0] * crossings[1]), 16, true, crossings[0], crossings[1], 4, "far"))
		list.append(_s("single_road_c8", 24, true, 2, 4, 0, "single"))
		list.append(_s("single_road_c0", 24, true, 0, 0, 0, "single"))
		list.append(_s("turning_dense_c8", 24, true, 2, 4, 0, "turning"))
		list.append(_s("turning_dense_c0", 24, true, 0, 0, 0, "turning"))
		list.append(_s("sparse_spread32_c32", 32, false, 4, 8, 0, "spread"))
		list.append({"name": "fixture_stress", "fixture": "stress"})
		list.append({"name": "fixture_regular", "fixture": "regular"})
	else:
		list.append(_s("replay_spread16_c8", 16, true, 2, 4, 0, "spread"))
		list.append(_s("replay_spread32_c32", 32, true, 4, 8, 0, "spread"))
		list.append(_s("replay_single24_c8", 24, true, 2, 4, 0, "single"))
		list.append(_s("replay_turning24_c8", 24, true, 2, 4, 0, "turning"))
		list.append(_s("replay_far16_c16", 16, true, 4, 4, 4, "far"))
		list.append(_s("replay_sparse16_c0", 16, false, 0, 0, 0, "spread"))
		list.append({"name": "replay_stress_fixture", "fixture": "stress"})
		list.append({"name": "replay_regular_fixture", "fixture": "regular"})
	return list


func _apply_flags(traffic) -> void:
	var on := _flags.split(",")
	traffic.idx_crossings = _flags == "all" or "crossings" in on
	traffic.idx_leader = _flags == "all" or "leader" in on
	traffic.idx_candidates = _flags == "all" or "candidates" in on
	traffic.idx_grid_once = _flags == "all" or "grid" in on


func _s(name: String, cars: int, dense: bool, rails: int, crossing_roads: int, first: int, placement: String) -> Dictionary:
	return {"name": name, "cars": cars, "dense": dense, "rails": rails, "crossing_roads": crossing_roads, "first": first, "placement": placement}


# --- world building -------------------------------------------------------

func _build(scenario: Dictionary) -> void:
	_world = await Support.fresh_world(self, _world)
	seed(37511)
	if scenario.has("fixture"):
		Fixtures.populate(_world, scenario.fixture)
		return
	_world._traffic.set_process(false)
	if _world.get("_helpers") != null: _world._helpers.set_process(false)
	var first: int = scenario.first
	var last: int = first + scenario.crossing_roads - 1
	for k in scenario.rails:
		var curve := Curve2D.new()
		curve.add_point(Vector2(ROAD_X + first * ROAD_GAP - 90.0, RAIL_Y[k]))
		curve.add_point(Vector2(ROAD_X + last * ROAD_GAP + 90.0, RAIL_Y[k]))
		var track := Main.Track.new()
		track.use_curve(curve, false)
		_world._track_layer.add_child(track)
		_world._tracks.append(track)
	var paths: Array = []
	for i in ROADS: paths.append(PackedVector2Array([Vector2(ROAD_X + i * ROAD_GAP, ROAD_TOP), Vector2(ROAD_X + i * ROAD_GAP, ROAD_BOTTOM)]))
	if scenario.dense:
		for y in CROSS_ROADS_Y: paths.append(PackedVector2Array([Vector2(ROAD_X - 40.0, y), Vector2(ROAD_X + (ROADS - 1) * ROAD_GAP + 40.0, y)]))
	_world._roads.replace(paths)
	_place_cars(scenario)


## Offsets along vertical road `road` that stay clear of junctions and rails.
func _free_offsets(road: int, scenario: Dictionary) -> Array:
	var allowed: Array = []
	var forbidden: Array = []
	if scenario.dense:
		for y in CROSS_ROADS_Y: forbidden.append([y - ROAD_TOP - 95.0, y - ROAD_TOP + 95.0])
	if road >= scenario.first and road < scenario.first + scenario.crossing_roads:
		for k in scenario.rails: forbidden.append([RAIL_Y[k] - ROAD_TOP - 85.0, RAIL_Y[k] - ROAD_TOP + 85.0])
	var offset := 60.0
	while offset < ROAD_BOTTOM - ROAD_TOP - 60.0:
		var blocked := false
		for window in forbidden:
			if offset > window[0] and offset < window[1]:
				blocked = true
				break
		if not blocked: allowed.append(offset)
		offset += 30.0
	return allowed


func _place_cars(scenario: Dictionary) -> void:
	var placed := 0
	var used: Dictionary = {}
	var count: int = scenario.cars
	var attempts := 0
	while placed < count and attempts < 4000:
		attempts += 1
		var road := placed % ROADS
		var direction := 1 if (placed / ROADS) % 2 == 0 else -1
		var offset := 0.0
		match scenario.placement:
			"single":
				road = 0
				direction = 1 if placed % 2 == 0 else -1
			"far":
				road = 0
				direction = 1 if placed % 2 == 0 else -1
			"turning":
				direction = 1
		var offsets: Array = _free_offsets(road, scenario)
		if scenario.placement == "turning":
			# Just before each horizontal road, closely bunched: many turns at once.
			var y: float = CROSS_ROADS_Y[(placed / ROADS) % CROSS_ROADS_Y.size()]
			offset = y - ROAD_TOP - 120.0 - float((placed / (ROADS * 3)) % 3) * 34.0
		else:
			var key := "%d_%d" % [road, direction]
			var slot: int = used.get(key, 0)
			used[key] = slot + 1
			if offsets.is_empty() or slot >= offsets.size(): continue
			offset = offsets[(slot * 7 + road * 3) % offsets.size()]
		var car := RoadCar.new()
		car.kind = "bus" if placed % 11 == 5 else "car"
		car.world = _world
		car.color = Color.from_hsv(float(placed % 12) / 12.0, 0.6, 0.9)
		car.road = road
		car.offset = offset
		car.direction = direction
		car.choice = 1000 + placed * 7919
		_world.add_child(car)
		_world._cars.append(car)
		placed += 1
	_world._traffic.adopt_network()
	for car in _world._cars: _world.request_road_vehicle_action(car.get_instance_id(), "depart")


# --- scaling --------------------------------------------------------------

func _scale(scenario: Dictionary, frame: float) -> void:
	await _build(scenario)
	var traffic = _world._traffic
	_apply_flags(traffic)
	var cars: Array = _world._cars
	var crossings: int = _world._roads.crossings.size()
	var fixture := scenario.has("fixture")
	if fixture:
		if _world.get("_helpers") != null: _world._helpers.set_process(false)
		for train in _world._trains: train.set_process(false)
		for feature in _world.world_state.features + _world.world_state.road_crossings + _world.world_state.rail_bridges: feature.set_process(false)
	for i in 100: _scale_frame(traffic, frame, fixture)
	Stats.reset()
	var times: Array[float] = []
	var measured := 400
	for i in measured:
		times.append(_scale_frame(traffic, frame, fixture))
	var turning := 0
	for car in cars: turning += 0 if car.turn.is_empty() else 1
	times.sort()
	var total := 0.0
	for t in times: total += t
	var s: Dictionary = Stats.snapshot()
	var per_frame := func(key: String) -> float: return snappedf(float(s[key]) / measured, 0.1)
	var line := {"name": scenario.name, "cars": cars.size(), "crossings": crossings, "blocks": traffic._blocks.size(), "turning_end": turning,
		"frame_ms": snappedf(total / measured, 0.001), "p95_ms": snappedf(times[int(measured * 0.95)], 0.001),
		"adv": per_frame.call("advance_calls"), "car_q": per_frame.call("car_queries"), "car_cand": per_frame.call("car_candidates"), "car_exact": per_frame.call("car_exact"),
		"turn_q": per_frame.call("turn_queries"), "turn_exact": per_frame.call("turn_exact"), "lead": per_frame.call("leader_visits"),
		"cross_vis": per_frame.call("crossing_visits"), "cross_exact": per_frame.call("crossing_exact")}
	print("SCALE ", JSON.stringify(line))


## One frame; with a fixture the trains and gates move too, outside the timing.
func _scale_frame(traffic, frame: float, fixture: bool) -> float:
	if fixture:
		for train in _world._trains: train._process(frame)
		for feature in _world.world_state.features + _world.world_state.road_crossings + _world.world_state.rail_bridges:
			if feature.has_method("_process"): feature._process(frame)
	var started := Time.get_ticks_usec()
	traffic.run_frame(frame)
	return (Time.get_ticks_usec() - started) / 1000.0


# --- replay ---------------------------------------------------------------

func _replay(scenario: Dictionary) -> void:
	await _build(scenario)
	var traffic = _world._traffic
	_apply_flags(traffic)
	traffic.set_process(false)
	var fixture := scenario.has("fixture")
	if fixture:
		if _world.get("_helpers") != null: _world._helpers.set_process(false)
		for train in _world._trains: train.set_process(false)
		for feature in _world.world_state.features + _world.world_state.road_crossings + _world.world_state.rail_bridges: feature.set_process(false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var deltas := [0.0167, 0.04, 0.025, 0.05, 0.033, 0.04, 0.0167, 0.06]
	var frames := 1500
	for i in frames:
		var delta: float = deltas[rng.randi_range(0, deltas.size() - 1)]
		if fixture:
			for train in _world._trains: train._process(delta)
			for feature in _world.world_state.features + _world.world_state.road_crossings + _world.world_state.rail_bridges:
				if feature.has_method("_process"): feature._process(delta)
		traffic.run_frame(delta)
		if i % 75 == 74: print("REPLAY ", scenario.name, " ", i + 1, " ", _state_hash())


func _state_hash() -> String:
	var traffic = _world._traffic
	var cars: Array = _world._cars
	var state: Array = []
	for car in cars:
		state.append([car.position, car.rotation, car.speed, car.road, car.offset, car.direction, car.edge, car.progress, car.turn.get("distance", -1.0), car.turn.get("road", -1), car.plan.get("road", -1),
			car.choice, car.waiting, car.wait_seconds, car.stopped, car.pass_phase, car.lane_mix, car.crossing_retreat, car.held_node, car.dwell_remaining, car.lane_yaw])
	var owners: Array = []
	for node in traffic._owners: owners.append([node, cars.find(traffic._owners[node])])
	owners.sort()
	state.append(owners)
	for crossing in _world._roads.crossings: state.append([crossing.feature.barrier, crossing.feature.approaching])
	for train in _world._trains: state.append([train.get("_head"), train.get("_speed"), train.is_stopped()])
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(state))
	return context.finish().hex_encode().substr(0, 20)
