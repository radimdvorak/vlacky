extends SceneTree
## Headless shared-simulation probe: deterministic fixed steps on a larger world.
## Reports subsystem time, expensive query counts and a vehicle position trace,
## so optimisations can be compared for both speed and unchanged behaviour.
const Fixture := preload("res://tools/simulation_fixture.gd")
const Stats := preload("res://scripts/simulation_stats.gd")
const STEP := 1.0 / 60.0

var fixture := "stress"
var steps := 600
var report_path := ""
var baseline_path := ""
var trace_every := 30
## Frame length in 1/60 s units; above one, traffic uses the slow-frame step
## exactly like ordinary processing does.
var frame := 1


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="): fixture = arg.trim_prefix("--fixture=")
		elif arg.begins_with("--steps="): steps = int(arg.trim_prefix("--steps="))
		elif arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
		elif arg.begins_with("--baseline="): baseline_path = arg.trim_prefix("--baseline=")
		elif arg.begins_with("--frame="): frame = int(arg.trim_prefix("--frame="))
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	world.record_object_history = false
	root.add_child(world)
	await process_frame
	await process_frame
	Fixture.populate(world, fixture)
	# Drive the moving parts manually with one fixed step; everything else keeps
	# its ordinary processing (stations, cargo, animations).
	var features: Array = world._features.filter(func(feature): return feature.has_method("_car_location"))
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	for feature in features: feature.set_process(false)
	await process_frame
	if world._traffic.dirty: world._traffic.reconcile()
	var totals := {"train_ms": 0.0, "features_ms": 0.0, "traffic_ms": 0.0}
	var frames: Array[float] = []
	var trace: Array = []
	var car_distance := 0.0
	var train_distance := 0.0
	var overlaps := 0
	var dt := STEP * frame
	var road_step: float = world._traffic.FINE_STEP if frame == 1 else world._traffic.SLOW_FRAME_STEP
	Stats.reset()
	for step in steps:
		var cars_before: Array = world._cars.map(func(car): return car.global_position)
		var trains_before: Array = world._trains.map(func(train): return train.cars[0].global_position)
		var started := Time.get_ticks_usec()
		for train in world._trains: train._process(dt)
		var trains_done := Time.get_ticks_usec()
		for feature in features: feature._process(dt)
		var features_done := Time.get_ticks_usec()
		world._traffic.step(minf(dt, world._traffic.MAX_FRAME_CATCH_UP), road_step)
		var done := Time.get_ticks_usec()
		totals.train_ms += (trains_done - started) / 1000.0
		totals.features_ms += (features_done - trains_done) / 1000.0
		totals.traffic_ms += (done - features_done) / 1000.0
		frames.append((done - started) / 1000.0)
		for i in world._cars.size(): car_distance += cars_before[i].distance_to(world._cars[i].global_position)
		for i in world._trains.size(): train_distance += trains_before[i].distance_to(world._trains[i].cars[0].global_position)
		if step % trace_every == trace_every - 1: trace.append(_positions(world))
		overlaps += _overlaps(world)
		await process_frame
	var counts := Stats.snapshot()
	frames.sort()
	var total := 0.0
	for ms in frames: total += ms
	var summary := {
		"fixture": fixture, "steps": steps, "trains": world._trains.size(), "cars": world._cars.size(),
		"crossings": world._roads.crossings.size(), "switches": world._switches.size(), "features": features.size(),
		"mean_step_ms": total / steps, "p95_step_ms": frames[ceili(steps * 0.95) - 1], "max_step_ms": frames[-1],
		"car_distance": snappedf(car_distance, 0.01), "train_distance": snappedf(train_distance, 0.01),
		"trace_sha256": JSON.stringify(trace).sha256_text(), "frame": frame,
		"overlap_steps": overlaps, "stuck_cars": world._cars.filter(func(car): return car.wait_seconds > 20).size(),
		"waiting_cars": world._cars.filter(func(car): return car.waiting).size(),
	}
	for key in totals: summary["mean_" + key] = totals[key] / steps
	for key in counts: summary[key + "_per_step"] = float(counts[key]) / steps
	var ok: bool = car_distance > 1 and train_distance > 1
	if not ok: push_error("Probe traffic did not move")
	if summary.overlap_steps > 0 or summary.stuck_cars > 0:
		push_error("Road vehicles overlapped or stayed stuck")
		ok = false
	if baseline_path != "":
		var deviation := _deviation(trace, baseline_path)
		summary["max_deviation"] = deviation
		if deviation < 0: push_error("Baseline trace has a different shape")
		ok = ok and deviation >= 0
	print("SIM_PROBE ", JSON.stringify(summary))
	if report_path != "":
		var file := FileAccess.open(report_path, FileAccess.WRITE)
		file.store_string(JSON.stringify({"summary": summary, "trace": trace}, "\t"))
	for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	world.queue_free()
	await process_frame
	quit(0 if ok else 1)


func _positions(world) -> Array:
	# Rounded to keep the hash stable against harmless float noise in output.
	var out: Array = []
	for train in world._trains:
		for car in train.cars: out.append([snappedf(car.global_position.x, 0.01), snappedf(car.global_position.y, 0.01)])
	for car in world._cars: out.append([snappedf(car.global_position.x, 0.01), snappedf(car.global_position.y, 0.01), car.road])
	return out


func _deviation(trace: Array, path: String) -> float:
	# Largest position difference against an earlier run; -1 when incomparable.
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.has("trace") or data.trace.size() != trace.size(): return -1.0
	var worst := 0.0
	for i in trace.size():
		if data.trace[i].size() != trace[i].size(): return -1.0
		for j in trace[i].size():
			var a: Array = trace[i][j]
			var b: Array = data.trace[i][j]
			worst = maxf(worst, Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1])))
	return worst


func _overlaps(world) -> int:
	# Pairs of road vehicles whose bodies physically intersect.
	var count := 0
	for i in world._cars.size():
		for j in range(i + 1, world._cars.size()):
			var a = world._cars[i]
			var b = world._cars[j]
			if a.road < 0 or b.road < 0: continue
			if world._traffic._capsule_gap(a.position, a.rotation, b.position, b.rotation, a.body_half_length() - 8, b.body_half_length() - 8) < 2.0: count += 1
	return count
