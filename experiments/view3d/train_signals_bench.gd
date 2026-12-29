extends "res://experiments/view3d/comparison.gd"
## Cost of the railway signals on a device: the stress fixture (5 trains,
## 32 cars) with live traffic and normal processing; once with 5 signals
## placed through the real place path on the loops the trains run on, once
## without any. Per view (map, near, cab) the order is off, on, on, off,
## about 3 s settle then `measure_seconds`. The evaluator running in the
## world is a timed subclass defined here: its step and tick spans are
## recorded while a case measures. A held train also drives less, so the
## driven distance travels next to every P95.
const RailSignalsScript := preload("res://scripts/rail_signals.gd")
const SETTLE_SECONDS := 3.0
const VIEW_ORDER := ["map", "near", "cab"]
const VARIANT_ORDER := ["off", "on", "on", "off"]
const SIGNAL_COUNT := 5


class TimedSignals extends RailSignalsScript:
	static var recording := false
	static var all_samples: Array = []
	static var tick_samples: Array = []

	static func reset_case() -> void:
		all_samples.clear()
		tick_samples.clear()

	func step(delta: float) -> void:
		if not recording:
			super(delta)
			return
		var from := Time.get_ticks_usec()
		super(delta)
		all_samples.append((Time.get_ticks_usec() - from) / 1000.0)

	func _tick(dt: float) -> void:
		if not recording:
			super(dt)
			return
		var from := Time.get_ticks_usec()
		super(dt)
		tick_samples.append((Time.get_ticks_usec() - from) / 1000.0)


var _experiment
var _world
var _spots: Array = []
var _switch_point := Vector2.ZERO
var _near_point := Vector2.ZERO
var _cab_train
var _shot_done: Dictionary = {}


func _run_inner() -> Dictionary:
	if DisplayServer.get_name() == "headless":
		push_error("Real rendering is required for the train signals benchmark.")
		return {}
	profile = ""
	game_ui = true
	clock = "realtime"
	_experiment = await spawn({})
	if _experiment == null: return {}
	_world = _experiment.world
	# Only one fixture station departs by itself; the others would park
	# their trains for good. Every station auto-departs here, and each
	# case releases waiting trains at its settle, so all five circulate.
	for station in _world._stations: station.automatic_departure = true
	_world._rail_signals = TimedSignals.new(_world)
	if not _find_spots():
		push_error("train_signals: could not place %d signals on the train tracks" % SIGNAL_COUNT)
		await dispose(_experiment)
		return {}
	var results: Array = []
	for view in VIEW_ORDER:
		var repeats := {"off": 0, "on": 0}
		for variant in VARIANT_ORDER:
			repeats[variant] += 1
			var result: Dictionary = await _case(view, variant, int(repeats[variant]))
			if result.is_empty():
				await dispose(_experiment)
				return {}
			results.append(result)
	return await _finish(results)


## Five valid places on tracks the trains run on (the first near a switch,
## for the map picture), found through the real proposal path.
func _find_spots() -> bool:
	_spots = []
	var centres: Array = []
	if not _world._switches.is_empty():
		var junction = _world._switches[0]
		_switch_point = junction.position
		var stem: Dictionary = junction.ports[0]
		var track = stem.track
		var base := float(stem.offset)
		var signs := [1.0, -1.0]
		for train in _world._trains:
			if train.track == track:
				signs = [train._dir, -train._dir]
				break
		for delta in [150.0, -150.0, 280.0, -280.0, 420.0, -420.0]:
			var offset: float = base + delta
			if offset < 60.0 or offset > track.length() - 60.0: continue
			var placed_here := false
			for sign in signs:
				if _try_spot(track, offset, sign, centres):
					placed_here = true
					break
			if placed_here: break
	for train in _world._trains:
		if _spots.size() >= SIGNAL_COUNT: break
		var track = train.track
		for frac in [0.16, 0.38, 0.58, 0.8]:
			if _spots.size() >= SIGNAL_COUNT: break
			for sign in [train._dir, -train._dir]:
				if _try_spot(track, track.length() * frac, sign, centres): break
	if _spots.size() != SIGNAL_COUNT: return false
	# The near-switch spot hides behind the tunnel hill from the usual
	# yaw; the second spot stands in the open on the same loop.
	_near_point = _spots[1].post if _spots.size() > 1 else _spots[0].post
	for train in _world._trains:
		if train.track == _spots[0].track:
			_cab_train = train
			break
	if _cab_train == null and not _world._trains.is_empty(): _cab_train = _world._trains[0]
	return _cab_train != null


func _try_spot(track, offset: float, sign: float, centres: Array) -> bool:
	var centre: Vector2 = track.to_global(track.curve.sample_baked(offset))
	for taken in centres:
		if centre.distance_to(taken) < 350.0: return false
	var tangent: Vector2 = track.curve.sample_baked_with_rotation(offset).x.normalized() * sign
	var tap := centre + Vector2(-tangent.y, tangent.x) * 44.0
	var plan: Dictionary = _world._rail_signals.proposal(tap)
	if not plan.valid: return false
	_spots.append({"track": track, "tap": tap, "centre": plan.centre, "post": plan.post})
	centres.append(plan.centre)
	return true


func _place_signals() -> bool:
	if _world.world_state.rail_signal_marks.size() == SIGNAL_COUNT: return true
	for spot in _spots:
		if not bool(_world._rail_signals.place(spot.tap).changed): return false
	return _world.world_state.rail_signal_marks.size() == SIGNAL_COUNT


func _remove_signals() -> bool:
	while not _world._train_signals.is_empty():
		if not _world._rail_signals.erase_index(_world._train_signals.size() - 1): return false
	return _world.world_state.rail_signal_marks.is_empty()


func _setup_view(view: String) -> void:
	if view == "map":
		_experiment.set_mode(0)
		var safe: Rect2 = _world._toolbar.safe_view_rect()
		_world._set_view_anchor(_switch_point, safe.position + safe.size * 0.5, 1.1)
	elif view == "near":
		_experiment.set_mode(1)
		_experiment._focus = Experiment.View.point(_near_point)
		_experiment._distance = 3.0
		_experiment.controller._yaw = 2.4
		_experiment.controller._snap = true
		_experiment.controller._update_camera(0)
		_experiment.view.sync()
	else:
		_experiment.set_mode(2)
		for i in _experiment._catalog.size():
			if int(_experiment._catalog[i].id) == _cab_train.get_instance_id():
				_experiment.select_train(i)
				break


func _case(view: String, variant: String, repeat: int) -> Dictionary:
	_setup_view(view)
	var placed_ok: bool = _place_signals() if variant == "on" else _remove_signals()
	if not placed_ok:
		push_error("train_signals: could not apply variant %s for %s" % [variant, view])
		return {}
	# The experiment does not sync the 3D view per frame; rebuild it the
	# way a signature change would, still inside the settle window.
	_experiment.view.rebuild(_world.world_state)
	for i in 5: await get_tree().process_frame
	for train in _world._trains:
		if train.stopped and not train.signal_held:
			train._clear_station_wait()
			train.set_stopped(false)
	TimedSignals.reset_case()
	TimedSignals.recording = true
	var times: Array = []
	var heads: Array = _world._trains.map(func(train): return train.cars[0].global_position)
	var distance := 0.0
	var held_frames := 0
	var started := Time.get_ticks_usec()
	var previous := started
	var from := 0
	while true:
		if view == "near":
			# Mode 1 otherwise glides the focus to the selected vehicle.
			_experiment._focus = Experiment.View.point(_near_point)
			_experiment._distance = 3.0
			_experiment.controller._yaw = 2.4
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var heads_now: Array = _world._trains.map(func(train): return train.cars[0].global_position)
		if from == 0:
			if now - started >= int(SETTLE_SECONDS * 1000000.0):
				from = now
				heads = heads_now
				if variant == "on" and not _shot_done.has(view):
					_shot_done[view] = true
					await _shot(view)
			previous = now
			continue
		times.append((now - previous) / 1000.0)
		for i in heads_now.size():
			distance += heads_now[i].distance_to(heads[i])
		heads = heads_now
		if _world._trains.any(func(train): return train.signal_held): held_frames += 1
		previous = now
		if now - from >= int(measure_seconds * 1000000.0): break
	TimedSignals.recording = false
	if times.is_empty() or distance < 1.0:
		push_error("train_signals case %s/%s did not move (distance %s)" % [view, variant, snappedf(distance, 0.1)])
		return {}
	if variant == "on" and _world.world_state.rail_signal_marks.size() != SIGNAL_COUNT:
		push_error("train_signals case %s/%s lost its signals" % [view, variant])
		return {}
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for ms in sorted: total += ms
	var mode := "%s_%s_%d" % [view, variant, repeat]
	var step_stats := _median_p95(TimedSignals.all_samples)
	var tick_stats := _median_p95(TimedSignals.tick_samples)
	var line := {"mode": mode, "signals": _world.world_state.rail_signal_marks.size(), "held_frames": held_frames,
		"step_calls": TimedSignals.all_samples.size(), "step_tick_calls": TimedSignals.tick_samples.size()}
	print("BENCH_FIELD ", JSON.stringify(line))
	var result := {"mode": mode, "profile": profile_label, "fixture": fixture, "view": view, "variant": variant, "repeat": repeat,
		"frames": sorted.size(), "measured_seconds": snappedf(total / 1000.0, 0.01), "mean_ms": snappedf(total / sorted.size(), 0.01),
		"p95_ms": snappedf(sorted[ceili(sorted.size() * 0.95) - 1], 0.01), "max_ms": snappedf(sorted[-1], 0.01),
		"over_40": sorted.filter(func(ms): return ms > 40.0).size(), "train_distance_world": snappedf(distance, 0.1),
		"signals": _world.world_state.rail_signal_marks.size(), "held_frames": held_frames,
		"step_calls": TimedSignals.all_samples.size(), "step_median_ms": step_stats[0], "step_p95_ms": step_stats[1],
		"step_tick_calls": TimedSignals.tick_samples.size(), "step_tick_median_ms": tick_stats[0], "step_tick_p95_ms": tick_stats[1],
		"viewport_3d": [_experiment.viewport_3d.size.x, _experiment.viewport_3d.size.y]}
	print("BENCH_3D ", JSON.stringify(result))
	return result


func _median_p95(samples: Array) -> Array:
	if samples.is_empty(): return [0.0, 0.0]
	var sorted := samples.duplicate()
	sorted.sort()
	return [snappedf(float(sorted[sorted.size() / 2]), 0.001), snappedf(float(sorted[ceili(sorted.size() * 0.95) - 1]), 0.001)]


func _shot(view: String) -> void:
	if OS.get_name() == "Android": return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("TEMP").path_join("vlacky-train-signals-a7")
	DirAccess.make_dir_absolute(dir)
	var path := dir.path_join("bench_" + view + ".png")
	get_tree().root.get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _finish(results: Array) -> Dictionary:
	var size: Vector2 = _world._scene_bounds(false).size
	var stats := {"world_size": [roundi(size.x), roundi(size.y)] if fixture in PRESET_FIXTURES else [2496, 1728], "trains": _world._trains.size(), "cars": _world._cars.size()}
	await dispose(_experiment)
	if results.any(func(result): return result.is_empty()): return {}
	return {"device": RenderingServer.get_video_adapter_name(), "os": OS.get_name(), "model": OS.get_model_name(), "renderer": renderer_description(), "profile": profile_label, "clock": clock, "measure_seconds": measure_seconds, "fixture": fixture, "fixture_stats": stats, "cases": results.size(), "frame_guard": "on", "method_revision": "train-signals-v1", "method": "One live stress world; per view off/on/on/off through the real place path, 3 s settle then measured real frames; evaluator timed by a harness subclass", "results": results}
