extends SceneTree
## Compares how the road traffic of the larger benchmark world behaves when slow
## frames use different longest steps. The same world and the same frame
## lengths are driven for every setting; the numbers are written to the log:
## how far the cars travel, how close they come to each other, how much their
## speed and heading flicker, how long they wait, and how many frames end with
## a car pushed back by the spacing rule.
##   godot --headless --path . --script res://tools/traffic_step_probe.gd -- --fixture=stress --seconds=90
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")

var _world: Main


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var fixture := "stress"
	var seconds := 90.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="): fixture = arg.trim_prefix("--fixture=")
		elif arg.begins_with("--seconds="): seconds = float(arg.trim_prefix("--seconds="))
	# frame length in ms (0 = jitter 28-52 ms, -1 = jitter 40-60 ms), longest slow step
	var configs: Array = [[16.7, 1.0 / 30.0], [40.0, 1.0 / 30.0], [40.0, 1.0 / 24.0], [40.0, 1.0 / 20.0], [40.0, 1.0 / 16.0], [0.0, 1.0 / 30.0], [0.0, 1.0 / 20.0], [50.0, 1.0 / 30.0], [50.0, 1.0 / 20.0], [35.0, 1.0 / 20.0], [-1.0, 1.0 / 30.0], [-1.0, 1.0 / 20.0], [52.0, 1.0 / 20.0]]
	for config in configs:
		await _measure(fixture, seconds, config[0], config[1])
	quit()


func _measure(fixture: String, seconds: float, frame_ms: float, slow_step: float) -> void:
	_world = await Support.fresh_world(self, _world)
	Fixtures.populate(_world, fixture)
	var traffic = _world._traffic
	traffic.set_process(false)
	traffic.slow_frame_step = slow_step
	for train in _world._trains: train.set_process(false)
	if _world.get("_helpers") != null: _world._helpers.set_process(false)
	for feature in _world.world_state.features + _world.world_state.road_crossings + _world.world_state.rail_bridges: feature.set_process(false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var cars: Array = _world._cars
	var clock := 0.0
	var frames := 0
	var distance := 0.0
	var min_gap := INF
	var overlaps := 0
	var speed_flicker := 0.0
	var heading_flicker := 0.0
	var waiting := 0
	var longest_wait := 0.0
	var pushed_back := 0
	var steps := 0
	var previous_speed: Array = cars.map(func(car): return car.speed)
	var previous_turn: Array = cars.map(func(_car): return 0.0)
	var previous_position: Array = cars.map(func(car): return car.position)
	var previous_angle: Array = cars.map(func(car): return car.rotation)
	while clock < seconds:
		var delta: float = (frame_ms if frame_ms > 0.0 else (rng.randf_range(40.0, 60.0) if frame_ms < 0.0 else rng.randf_range(28.0, 52.0))) / 1000.0
		for train in _world._trains: train._process(delta)
		for feature in _world.world_state.features + _world.world_state.road_crossings + _world.world_state.rail_bridges:
			if feature.has_method("_process"): feature._process(delta)
		traffic.run_frame(delta)
		clock += delta
		frames += 1
		for i in cars.size():
			var car = cars[i]
			var moved: float = car.position.distance_to(previous_position[i])
			distance += moved
			speed_flicker += absf(car.speed - previous_speed[i]) / delta
			var turn := angle_difference(previous_angle[i], car.rotation) / delta
			heading_flicker += absf(turn - previous_turn[i])
			previous_turn[i] = turn
			if car.waiting: waiting += 1
			longest_wait = maxf(longest_wait, car.wait_seconds)
			if previous_speed[i] > 5.0 and moved < 0.001: pushed_back += 1
			previous_speed[i] = car.speed
			previous_position[i] = car.position
			previous_angle[i] = car.rotation
		for i in cars.size():
			for j in range(i + 1, cars.size()):
				if cars[i].position.distance_squared_to(cars[j].position) > 3600.0: continue
				var gap: float = traffic._car_gap(cars[i].position, cars[i].rotation, cars[j], cars[i])
				min_gap = minf(min_gap, gap)
				if gap < 1.0: overlaps += 1
	var line := {"frame_ms": frame_ms, "slow_step_ms": snappedf(slow_step * 1000.0, 0.1), "sim_s": snappedf(clock, 0.1), "frames": frames,
		"distance_per_car": snappedf(distance / cars.size(), 1.0), "min_gap": snappedf(min_gap, 0.1), "overlap_pair_frames": overlaps,
		"speed_flicker": snappedf(speed_flicker / (cars.size() * frames), 0.01), "heading_flicker": snappedf(heading_flicker / (cars.size() * frames), 0.001),
		"waiting_share": snappedf(float(waiting) / (cars.size() * frames), 0.001), "longest_wait": snappedf(longest_wait, 0.1), "pushed_back_per_car": snappedf(float(pushed_back) / cars.size(), 0.1)}
	print("TRAFFIC_STEP ", JSON.stringify(line))
