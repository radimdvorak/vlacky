extends SceneTree
## Exploratory live-play simulation: a compact town with running traffic, then seeded random
## real inputs (construction, erasing, signs, switches, vehicles, seasons, weather, pause,
## undo and saving) while the vehicles keep moving. Every operation is written to a progress
## trace BEFORE it runs, so a crash or timeout keeps its input prefix; a finding keeps a replay
## file that `--replay=` plays back, and every step compares the world digest with the record.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Audit := preload("res://tests/simulation/audit.gd")
const Gesture := preload("res://tests/simulation/play_gesture.gd")
const Build := preload("res://tests/simulation/play_build.gd")
const Generated := preload("res://tests/simulation/play_generated.gd")
const Ops := preload("res://tests/simulation/play_ops.gd")
const Watch := preload("res://tests/simulation/play_watch.gd")
const Roads := preload("res://tests/simulation/play_roads_stress.gd")
const Action := Main.Toolbar.Action
## Profiles: `town` is the living town with a rail line, a lake and people; `roads_stress` is a road-only
## network with sharp merges, a tight hairpin and dense traffic (see play_roads_stress.gd).
const PROFILE_TOWN := "town"
const PROFILE_ROADS := "roads_stress"
const PROFILE_GENERATED := "generated"
const ROADS_WARM_UP := 4.0
const STEP := 1.0 / 60.0
const WARM_UP := 2.5
## The longest wait for a figure to walk after the warm-up; a figure with a wish sets off after its patience.
const FIGURE_WARM_UP := 12.0
## Geometry comparisons skip what moves with traffic and what the camera shows.
const DYNAMIC_KEYS := ["camera", "trains", "cars", "boats", "cargo", "loose_wagons"]

var _world
var _seeds: Array = [101, 2026, 731]
var _steps := 30
var _output := ""
var _replay: Dictionary = {}
var _self_test := false
var _checks := 0
var _failures := 0
var _seen := {}
var _seed := 0
var _profile := PROFILE_TOWN
var _trace: Dictionary = {}
var _report := {"schema": 1, "status": "running", "profile": PROFILE_TOWN, "seeds": [], "findings": [], "coverage": {}, "operations": 0, "timing": "gesture wall time with event dispatch; headless, not tablet or GPU timing"}
var _watch
var _longest_wait := 0.0  # Longest road-car wait of the current seed, kept across watch replacements.
var _issues: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var requested_profile := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="): _seeds = Array(arg.trim_prefix("--seeds=").split(",")).map(func(value): return int(value))
		elif arg.begins_with("--steps="): _steps = clampi(int(arg.trim_prefix("--steps=")), 2, 500)
		elif arg.begins_with("--output="): _output = arg.trim_prefix("--output=")
		elif arg.begins_with("--profile="): requested_profile = arg.trim_prefix("--profile=")
		elif arg.begins_with("--replay="):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--replay=")))
			if not parsed is Dictionary or parsed.get("schema") != 1 or not parsed.get("steps") is Array:
				push_error("Invalid live-play replay")
				quit(2)
				return
			_replay = parsed
		elif arg == "--self-test": _self_test = true
		elif arg.begins_with("--revision="): _report["source_revision"] = arg.trim_prefix("--revision=")
		elif arg == "--dirty": _report["source_dirty"] = true
	# A replay records its profile; a recording made before profiles existed is the town.
	var replay_profile: String = str(_replay.get("profile", PROFILE_TOWN)) if not _replay.is_empty() else ""
	if not _replay.is_empty() and not requested_profile.is_empty() and requested_profile != replay_profile:
		push_error("The replay was recorded with profile %s, not %s" % [replay_profile, requested_profile])
		quit(2)
		return
	_profile = replay_profile if not _replay.is_empty() else (requested_profile if not requested_profile.is_empty() else PROFILE_TOWN)
	if _profile != PROFILE_TOWN and _profile != PROFILE_ROADS and _profile != PROFILE_GENERATED:
		push_error("Unknown live-play profile: " + _profile)
		quit(2)
		return
	_report["profile"] = _profile
	if _output.is_empty():
		_output = OS.get_environment("TEMP").path_join("vlacky-play-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(_output) != OK:
		push_error("Cannot create simulation output: " + _output)
		quit(2)
		return
	if not _replay.is_empty(): _seeds = [int(_replay.get("seed", 0))]
	_write("engine-pid.json", {"pid": OS.get_process_id()})
	print("SIMULATION_OUTPUT ", _output)
	_report["engine"] = Engine.get_version_info().string
	_report["game_version"] = ProjectSettings.get_setting("application/config/version")
	if _self_test:
		await _verify_harness()
	else:
		for seed_value in _seeds: await _run_seed(int(seed_value))
	if is_instance_valid(_world):
		_world.process_mode = Node.PROCESS_MODE_DISABLED
		for tween in get_processed_tweens(): tween.kill()
		await _release(_world)
	_report["checks"] = _checks
	_report["failures"] = _failures
	_report.status = "passed" if _failures == 0 else "findings"
	_write("report.json", _report)
	print("Play simulation: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _run_seed(seed_value: int) -> void:
	var started := Time.get_ticks_msec()
	_seed = seed_value
	seed(seed_value)  # The game's few random draws come from Godot's global generator.
	if is_instance_valid(_world): await _release(_world)
	_world = await Support.fresh_world(self, null, true, true)
	if _profile == PROFILE_GENERATED:
		# The same reset path as the player's Generate button, with deterministic global RNG.
		seed(seed_value)
		_world._reset_world(true)
	_seen.clear()
	_watch = Watch.new()
	_longest_wait = 0.0
	_trace = {"schema": 1, "digest_version": int(_replay.get("digest_version", 1)) if not _replay.is_empty() else 2, "fixture_version": int(_replay.get("fixture_version", 1)) if not _replay.is_empty() else 2, "profile": _profile, "seed": _seed, "steps": [], "viewport": [1280, 720]}
	var built: Dictionary
	if _profile == PROFILE_ROADS: built = await Roads.build(self, _world, _seed)
	elif _profile == PROFILE_GENERATED and _trace.fixture_version >= 2: built = await Generated.build(self, _world, _seed)
	else: built = await Build.build(self, _world, _seed)
	var entry := {"seed": _seed, "build": built}
	var living: bool
	if _profile == PROFILE_ROADS: living = await _phase_a_roads(entry)
	elif _profile == PROFILE_GENERATED: living = await _phase_a_generated(entry)
	else: living = await _phase_a(entry)
	if living:
		var generator = Roads.new(_seed) if _profile == PROFILE_ROADS else Ops.new(_seed)
		var count: int = _replay.steps.size() if not _replay.is_empty() else _steps
		for step in count:
			var op: Dictionary
			if not _replay.is_empty():
				op = _replay.steps[step].duplicate(true)
			else:
				op = generator.next(_world, step)
				op["digest_before"] = _digest()
				op = JSON.parse_string(JSON.stringify(op))
			_trace.steps.append(op)
			_write("seed-%s-progress.json" % _seed, _trace)
			if not await _step(op): break
	entry["steps"] = _trace.steps.size()
	entry["longest_wait_s"] = snappedf(maxf(_longest_wait, _watch.longest_wait), 0.1)
	entry["wall_ms"] = Time.get_ticks_msec() - started
	_report.seeds.append(entry)
	_write("report.json", _report)


## Phase A: a living town. The warm-up must show a moving train, car, boat and figure.
func _phase_a(entry: Dictionary) -> bool:
	var built: Dictionary = entry.build
	var before := _living_poses()
	_simulate(WARM_UP)
	# A figure with a wish waits PATIENCE (3 s) before it sets off, so the warm-up waits longer for one to move.
	var waited := WARM_UP
	while int(_moved_kinds(before, _living_poses()).get("figure", 0)) == 0 and waited < FIGURE_WARM_UP:
		_simulate(0.5)
		waited += 0.5
	entry["figure_warm_up"] = snappedf(waited, 0.1)
	var moved := _moved_kinds(before, _living_poses())
	var living := {"train": int(moved.get("train", 0)), "road_car": int(moved.get("road_car", 0)), "boat": int(moved.get("boat", 0)), "figure": int(moved.get("figure", 0))}
	entry["living"] = living
	entry["layout"] = Build.layout(_world)
	_check(built.stations == 2, "phase_build_stations", "Two stations stand on the line")
	_check(built.active_switches >= 1, "phase_build_switch", "A switch branches from the rail")
	_check(built.trains >= 1, "phase_build_train", "A train runs on the line")
	_check(built.road_junctions >= 1, "phase_build_junction", "The road has a T or X junction")
	_check(built.bus_stops >= 2, "phase_build_bus_stops", "Two bus stops stand by the road")
	_check(built.road_cars >= 3, "phase_build_cars", "Two cars and a bus drive on the road")
	_check(built.boats >= 1 and built.piers == 2, "phase_build_lake", "The lake has two piers and a boat")
	_check(built.houses >= 2 and built.playgrounds >= 1 and built.gardens >= 1 and built.lamps >= 1, "phase_build_places", "Two houses, a playground, a garden and a lamp stand")
	_check(built.walkways >= 2 and built.walkway_road_crossings >= 1, "phase_build_walkways", "Footpaths join the places and cross the road")
	_check(built.figures >= 3, "phase_build_figures", "Three or more people stand in the town")
	_check(living.train >= 1, "phase_living_train", "The train moves after the warm-up")
	_check(living.road_car >= 1, "phase_living_car", "A road car drives after the warm-up")
	_check(living.boat >= 1 or _world._boats.any(func(boat): return is_instance_valid(boat) and boat.on_water), "phase_living_boat", "The boat sails or floats on the lake")
	_check(living.figure >= 1, "phase_living_figure", "A figure walks within the warm-up (up to %.0f s)" % FIGURE_WARM_UP)
	return _start_is_sound("The constructed town differs from the recorded run")


## The generated landscape has no guaranteed places of its own. Record the actual fixture
## and movement without treating optional features as failures; still run all structural checks.
func _phase_a_generated(entry: Dictionary) -> bool:
	var before := _living_poses()
	_simulate(WARM_UP)
	entry["living"] = _moved_kinds(before, _living_poses())
	entry["layout"] = Build.layout(_world)
	entry["generation_seed"] = _world._crash_reports.generation_seed
	return _start_is_sound("The generated world differs from the recorded run")


## Phase A of RoadsStress: a short warm-up must show junctions, five vehicles and a moving road car.
func _phase_a_roads(entry: Dictionary) -> bool:
	var built: Dictionary = entry.build
	var before := _living_poses()
	_simulate(ROADS_WARM_UP)
	var moved := _moved_kinds(before, _living_poses())
	var living := {"road_car": int(moved.get("road_car", 0))}
	entry["living"] = living
	entry["layout"] = Build.layout(_world)
	_check(built.junctions >= 2, "phase_roads_junctions", "The road network has two or more junctions (%d)" % built.junctions)
	_check(built.road_cars >= 5, "phase_roads_vehicles", "Five or more vehicles stand on the network (%d)" % built.road_cars)
	_check(living.road_car >= 1, "phase_roads_moving", "A road car drives after the warm-up")
	return _start_is_sound("The constructed road network differs from the recorded run")


## The structural audit and the live watch of the constructed world; a fatal issue ends the run.
func _start_is_sound(replay_detail: String) -> bool:
	var structural: Array = Audit.inspect(_world, true)
	structural.append_array(_watch.inspect(_world))
	_checks += 1 + _watch.take_checks()
	var fatal := false
	for issue in structural:
		fatal = fatal or issue.get("fatal", false)
		_finding(issue)
	_trace["start_digest"] = _digest()
	if not _replay.is_empty(): _check(str(_replay.get("start_digest", "")) == _trace.start_digest, "replay_divergence", replay_detail)
	return not fatal


func _step(op: Dictionary) -> bool:
	var started := Time.get_ticks_usec()
	_issues = []
	if not _replay.is_empty() and str(op.get("digest_before", "")) != _digest():
		_finding(_bad("replay_divergence", "The world differs from the recorded run before this operation", true))
		return false
	var before := _geometry()
	var living_before := _living_counts()
	var wagons_before: int = _world._loose_wagons.size()
	var issues: Array = await _apply(op)
	# Vehicles are not constructed geometry, so an added one counts as a change on its own.
	var changed: bool = not Watch.same(before, _geometry()) or not Watch.same(living_before, _living_counts()) or wagons_before != _world._loose_wagons.size()
	await Gesture.idle(self)
	Support.settle_animations(self)
	_simulate(float(op.advance))
	if op.op == "season_change": issues.append_array(_season_check())
	issues.append_array(_issues)
	issues.append_array(_structure())
	var after_digest := _digest()
	if not _replay.is_empty() and op.has("digest_after") and str(op.digest_after) != after_digest:
		issues.append(_bad("replay_divergence", "The world differs from the recorded run after this operation", true))
	op["digest_after"] = after_digest
	_record(op, changed, (Time.get_ticks_usec() - started) / 1000.0)
	var fatal := false
	for issue in issues:
		fatal = fatal or issue.get("fatal", false)
		_finding(issue)
	_write("seed-%s-progress.json" % _seed, _trace)
	_write("report.json", _report)
	return not fatal


func _apply(op: Dictionary) -> Array:
	var touch: bool = op.get("input", "mouse") == "touch"
	# Past the cap a vehicle is not added; the step then records no change, which is the expected outcome.
	if op.op == "add_vehicle" and _road_vehicle_count() >= Roads.VEHICLE_CAP: return []
	match op.op:
		"erase_character_place":
			if not bool(op.get("eligible", true)): return []
			if int(op.action) == Action.ERASE:
				await Gesture.select(self, _world, Action.ERASE, touch)
				Gesture.frame(_world, op)
				Gesture.gesture(self, _world, op)
				return []
			await Gesture.select(self, _world, Action.HAND, touch)
			Gesture.frame(_world, op)
			var start := Vector2(float(op.points[0][0]), float(op.points[0][1]))
			var target: Vector2 = _world.get_canvas_transform().affine_inverse() * _world._toolbar._remove.get_global_rect().get_center()
			Gesture.pointer(self, _world, start, true, touch)
			Gesture.motion(self, _world, start.lerp(target, 0.15), touch)
			Gesture.motion(self, _world, target, touch)
			Gesture.pointer(self, _world, target, false, touch)
		"rail_extend", "road_extend", "road_branch", "rail_erase", "road_erase", "walkway_add", "walkway_erase", "place_feature", "junction_sign", "toggle_switch", "sharp_merge", "hairpin_branch", "add_vehicle", "rail_feature", "rail_vehicle", "wagon", "water_draw", "water_erase", "boat", "pier", "person", "animal", "landscape", "road_place", "forest_road":
			await Gesture.select(self, _world, int(op.action), touch)
			Gesture.frame(_world, op)
			Gesture.gesture(self, _world, op)
		"toggle_vehicle":
			await Gesture.select(self, _world, Action.HAND, false)
			Gesture.frame(_world, op)
			var point := Vector2(float(op.points[0][0]), float(op.points[0][1]))
			Gesture.pointer(self, _world, point, true, false)
			_simulate(float(op.get("hold", 0.0)))
			Gesture.pointer(self, _world, point, false, false)
		"season_change", "environment_toggle":
			await Gesture.environment(self, _world, int(op.action), touch)
			Support.settle_animations(self)
			return _choice_check(op)
		"pause_resume": return await _pause_resume()
		"undo_redo": return await _undo_redo()
		"save_reload": return await _save_reload()
	return []


## The toolbar choice must really take effect; a silently ignored tap is a finding.
func _choice_check(op: Dictionary) -> Array:
	var holds := false
	if op.op == "season_change":
		holds = _world._season == str(op.label).to_lower()
	else:
		var expect: Array = op.expect
		holds = (_world._evening == expect[1]) if expect[0] == "evening" else (_world._weather == expect[1])
	_checks += 1
	if holds: return []
	return [_bad("%s_ignored" % op.op, "The toolbar choice %s did not take effect" % op.label, false)]


## After a season change the lake must freeze in winter and thaw afterwards.
func _season_check() -> Array:
	var winter: bool = _world._season == "winter"
	for boat in _world._boats:
		if not is_instance_valid(boat): continue
		_checks += 1
		if boat.frozen != winter: return [_bad("boat_freeze", "A boat does not match the winter freeze of its lake", false)]
	return []


func _pause_resume() -> Array:
	var issues: Array = []
	await Gesture.button(self, _world, Action.PAUSE)
	await Gesture.idle(self)
	Support.settle_animations(self)
	_checks += 1
	if not _world.simulation_paused: issues.append(_bad("pause_ignored", "The pause button did not pause the live world", false))
	var still := _poses()
	_simulate(0.5)
	_checks += 1
	if not Watch.same(still, _poses()): issues.append(_bad("pause_moved", "Vehicles moved while the world was paused", false))
	await Gesture.button(self, _world, Action.PAUSE)
	await Gesture.idle(self)
	Support.settle_animations(self)
	_checks += 1
	if _world.simulation_paused: issues.append(_bad("resume_ignored", "Tapping pause again did not resume the live world", false))
	return issues


## Undo and redo in the middle of traffic: the audit runs after each, and the constructed
## geometry must come back exactly after the redo.
func _undo_redo() -> Array:
	var issues: Array = []
	var depth: int = _world._history.size()
	var before := _geometry()
	await Gesture.button(self, _world, Action.UNDO)
	await Gesture.idle(self)
	Support.settle_animations(self)
	issues.append_array(_structure())
	await Gesture.button(self, _world, Action.REDO)
	await Gesture.idle(self)
	Support.settle_animations(self)
	issues.append_array(_structure())
	if depth > 0:
		_checks += 1
		if not _same_geometry(before, _geometry()): issues.append(_bad("undo_redo_state", "Undo followed by redo changed the constructed geometry", false))
	return issues


## Save and reload in the middle of traffic: the document goes through its file format and
## validation, a fresh world restores it, and no living object may be lost. Nothing is written to disk.
func _save_reload() -> Array:
	var issues: Array = []
	var before := _living_counts()
	# A restored vehicle waits for a child's tap (world_store.gd), so the ones that were moving are
	# started again after the load: a save must not leave the live traffic parked for the rest of the run.
	var moving := _moving_vehicles()
	var document = JSON.parse_string(Main.WorldStore.encode(Main.WorldStore.capture(_world)))
	_checks += 1
	if not document is Dictionary or not Main.WorldStore.validate(document):
		return [_bad("world_document", "The saved document does not pass save-format validation", false)]
	var previous = _world
	_world = await Support.fresh_world(self, null, true, true)
	await _release(previous)
	Main.WorldStore.restore(_world, document)
	issues.append_array(_resume_vehicles(moving))
	Support.settle_animations(self)
	await Gesture.idle(self)
	_longest_wait = maxf(_longest_wait, _watch.longest_wait)
	_watch = Watch.new()
	_checks += 1
	var after := _living_counts()
	if not Watch.same(before, after): issues.append(_bad("reload_lost_objects", "The restored world has other object counts: %s before, %s after" % [before, after], false))
	issues.append_array(Audit.inspect(_world, true))
	issues.append_array(_watch.inspect(_world))
	_checks += 1 + _watch.take_checks()
	return issues


## Road cars and trains that are moving now, by index and position, so that they can be matched after a restore.
func _moving_vehicles() -> Dictionary:
	var cars: Array = []
	for i in _world._cars.size():
		var car = _world._cars[i]
		if is_instance_valid(car) and not car.stopped and car.road >= 0: cars.append([i, car.position])
	var trains: Array = []
	for i in _world._trains.size():
		var train = _world._trains[i]
		if is_instance_valid(train) and not train.cars.is_empty() and not train.is_stopped(): trains.append([i, train.cars[0].position])
	return {"cars": cars, "trains": trains}


## Starts the vehicles that were moving before the save, as a child's tap would. A vehicle is matched only
## when the restored one at the same index stands where it stood, so a shuffled restore is a finding.
func _resume_vehicles(moving: Dictionary) -> Array:
	var issues: Array = []
	for entry in moving.cars:
		var index: int = entry[0]
		var car = _world._cars[index] if index < _world._cars.size() else null
		_checks += 1
		if car == null or not is_instance_valid(car) or car.position.distance_to(entry[1]) > 1.0:
			issues.append(_bad("reload_order", "A road car at index %d does not stand where it stood before the save" % index, false))
			continue
		car.stopped = false
		_report["resumed_vehicles"] = int(_report.get("resumed_vehicles", 0)) + 1
	for entry in moving.trains:
		var index: int = entry[0]
		var train = _world._trains[index] if index < _world._trains.size() else null
		_checks += 1
		if train == null or not is_instance_valid(train) or train.cars.is_empty() or train.cars[0].position.distance_to(entry[1]) > 1.0:
			issues.append(_bad("reload_order", "A train at index %d does not stand where it stood before the save" % index, false))
			continue
		train.set_stopped(false)
		_report["resumed_vehicles"] = int(_report.get("resumed_vehicles", 0)) + 1
	return issues


func _structure() -> Array:
	var issues: Array = Audit.inspect(_world, _trace.steps.size() % 5 == 0)
	issues.append_array(_watch.inspect(_world))
	_checks += 2 + _watch.take_checks()
	if not Main.WorldStore.validate(Main.WorldStore.capture(_world)):
		issues.append(_bad("world_document", "The constructed world fails save-format validation", false))
	return issues


## Simulates `seconds` of live play at a fixed step; the engine's own process is paused so the
## world advances exactly once per step.
func _simulate(seconds: float) -> void:
	_pause_engine()
	for i in int(round(seconds / STEP)):
		_world._process(STEP)
		for train in _world._trains:
			if is_instance_valid(train): train._process(STEP)
		for boat in _world._boats:
			if is_instance_valid(boat): boat._process(STEP)
		for feature in _world._features:
			if is_instance_valid(feature) and feature.has_method("_process"): feature._process(STEP)
		_world._traffic.step(STEP, _world._traffic.FINE_STEP)
		_world._helpers._process(STEP)
		_world._walks._process(STEP)
		_world._takers._process(STEP)
		_world._invitations._process(STEP)
		Support.advance_animations(self, STEP)
		_issues.append_array(_watch.tick(_world, STEP))
	_checks += _watch.take_checks()
	_resume_engine()


func _pause_engine() -> void:
	_world.set_process(false)
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._walks.set_process(false)
	_world._takers.set_process(false)
	_world._invitations.set_process(false)
	for train in _world._trains: if is_instance_valid(train): train.set_process(false)
	for boat in _world._boats: if is_instance_valid(boat): boat.set_process(false)
	for feature in _world._features: if is_instance_valid(feature): feature.set_process(false)


func _resume_engine() -> void:
	_world.set_process(true)
	_world._traffic.set_process(true)
	_world._helpers.set_process(true)
	_world._walks.set_process(true)
	_world._takers.set_process(true)
	_world._invitations.set_process(true)
	for train in _world._trains: if is_instance_valid(train): train.set_process(true)
	for boat in _world._boats: if is_instance_valid(boat): boat.set_process(true)
	for feature in _world._features: if is_instance_valid(feature): feature.set_process(true)


func _release(world) -> void:
	# No new sounds may start while the audio thread releases the stopped voices.
	world.process_mode = Node.PROCESS_MODE_DISABLED
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.1).timeout
	world.queue_free()
	await Gesture.idle(self)
	# The dummy audio driver still releases playback instances asynchronously.
	await create_timer(0.25).timeout


func _living_poses() -> Dictionary:
	var rows := {}
	for train in _world._trains:
		if is_instance_valid(train) and not train.cars.is_empty() and is_instance_valid(train.cars[0]):
			rows[train.cars[0].get_instance_id()] = ["train", train.cars[0].position]
	for car in _world._cars:
		if is_instance_valid(car): rows[car.get_instance_id()] = ["road_car", car.position]
	for boat in _world._boats:
		if is_instance_valid(boat): rows[boat.get_instance_id()] = ["boat", boat.position]
	for item in _world._cargo:
		if Watch.figure(item): rows[item.get_instance_id()] = ["figure", item.position]
	return rows


func _moved_kinds(before: Dictionary, after: Dictionary) -> Dictionary:
	var counts := {}
	for id in before:
		if after.has(id) and before[id][1].distance_to(after[id][1]) > 0.5:
			counts[before[id][0]] = int(counts.get(before[id][0], 0)) + 1
	return counts


func _poses() -> Array:
	var rows: Array = []
	for train in _world._trains:
		if not is_instance_valid(train): continue
		for car in train.cars:
			if is_instance_valid(car): rows.append(_pose(car))
	for car in _world._cars:
		if is_instance_valid(car): rows.append(_pose(car))
	for boat in _world._boats:
		if is_instance_valid(boat): rows.append(_pose(boat))
	return rows


func _pose(node) -> Array:
	return [snappedf(node.position.x, 0.001), snappedf(node.position.y, 0.001), snappedf(node.rotation, 0.0001)]


func _road_vehicle_count() -> int:
	return _world._cars.filter(func(car): return is_instance_valid(car)).size()


func _living_counts() -> Array:
	var figures := 0
	for item in _world._cargo:
		if Watch.figure(item): figures += 1
	return [_world._trains.size(), _world._cars.size(), _world._boats.size(), figures, _world._features.size(), _world._stations.size()]


func _geometry() -> Dictionary:
	var data: Dictionary = Main.WorldStore.capture(_world)
	for key in DYNAMIC_KEYS: data.erase(key)
	# A garden keeps growing between actions, while a history snapshot holds its growth from the action;
	# tapping a switch is live play. Neither is constructed geometry.
	for feature in data.features: feature.erase("growth")
	for junction in data.switches: junction.erase("selected")
	return data


## A restored transform can express the same orientation one full turn apart.
## Compare the actual geometry, while keeping replay digests backward compatible.
func _same_geometry(a: Dictionary, b: Dictionary) -> bool:
	var left := a.duplicate(true)
	var right := b.duplicate(true)
	for key in ["features", "stations"]:
		var lentries: Array = left.get(key, [])
		var rentries: Array = right.get(key, [])
		for i in mini(lentries.size(), rentries.size()):
			if lentries[i].has("rotation") and rentries[i].has("rotation"):
				var angle: float = float(lentries[i].rotation)
				rentries[i].rotation = angle + wrapf(float(rentries[i].rotation) - angle, -PI, PI)
	return Watch.same(left, right)


## Digest of every moving thing; a replay that diverges shows up on the first differing step.
func _digest() -> String:
	var rows: Array = []
	for train in _world._trains:
		if not is_instance_valid(train): continue
		for car in train.cars:
			if is_instance_valid(car): rows.append(_pose(car))
	for car in _world._cars:
		if is_instance_valid(car): rows.append(_pose(car) + [car.road, car.stopped, snappedf(car.wait_seconds, 0.001)])
	for boat in _world._boats:
		if is_instance_valid(boat): rows.append(_pose(boat) + [boat.frozen, boat.on_water])
	for item in _world._cargo:
		if is_instance_valid(item): rows.append(_pose(item))
	rows.append([_world.simulation_paused, _world._season, _world._evening, _world._weather, _world._history.size(), _world._stations.size(), _world._features.size()])
	if int(_trace.get("digest_version", 1)) >= 2: rows.append(JSON.stringify(_geometry(), "", true).md5_text())
	return JSON.stringify(rows).md5_text()


func _record(op: Dictionary, changed: bool, elapsed_ms: float) -> void:
	var category: String = str(op.get("label", op.op)) if op.op in ["rail_feature", "rail_vehicle", "water_draw", "landscape", "road_place", "animal"] else op.op
	if not _report.coverage.has(category): _report.coverage[category] = {"attempts": 0, "changed": 0, "unchanged": 0, "max_ms": 0.0}
	var entry: Dictionary = _report.coverage[category]
	entry.attempts += 1
	entry["changed" if changed else "unchanged"] += 1
	entry.max_ms = maxf(entry.max_ms, elapsed_ms)
	_report.operations += 1


func _check(ok: bool, code: String, detail: String) -> void:
	_checks += 1
	if not ok: _finding(_bad(code, detail, false))


func _finding(issue: Dictionary) -> void:
	if _seen.has(issue.code): return
	_seen[issue.code] = true
	_failures += 1
	var step: int = _trace.steps.size()
	var prefix := "seed-%s-step-%s-%s" % [_seed, step, issue.code]
	_write(prefix + ".replay.json", _trace)
	_write(prefix + ".state.json", Main.WorldStore.capture(_world))
	var record := {"seed": _seed, "step": step, "code": issue.code, "detail": issue.detail, "replay": prefix + ".replay.json", "reproduce": ".\\tools\\simulate_play.ps1 -Replay \"%s\"" % _output.path_join(prefix + ".replay.json"), "context": _summary()}
	_report.findings.append(record)
	print("FINDING ", JSON.stringify(record))
	_write("report.json", _report)


## The state a reader needs to judge a finding: each train's stop, occupancy and position.
func _summary() -> Dictionary:
	var trains: Array = []
	for train in _world._trains:
		if not is_instance_valid(train) or train.cars.is_empty(): continue
		var at: Vector2 = train.cars[0].position
		trains.append({"stopped": train.stopped, "is_stopped": train.is_stopped(), "editing": train.editing, "cars": train.cars.size(), "first_car": [snappedf(at.x, 1.0), snappedf(at.y, 1.0)]})
	return {"trains": trains, "season": _world._season, "paused": _world.simulation_paused, "history": _world._history.size()}


func _bad(code: String, detail: String, fatal: bool) -> Dictionary:
	return {"code": code, "detail": detail, "fatal": fatal}


func _write(name: String, data) -> void:
	var file := FileAccess.open(_output.path_join(name), FileAccess.WRITE)
	if file == null:
		push_error("Cannot write simulation evidence: " + _output.path_join(name))
		quit(2)
		return
	file.store_string(JSON.stringify(data, "\t", true, true))
	if file.get_error() != OK: push_error("Failed to write simulation evidence: " + name)


## Self-test: the watch must catch planted faults and pass again once they are removed.
## Planted faults are expected, so they count as checks here, not as failures of the run.
func _verify_harness() -> void:
	_expect(_same_geometry({"features": [{"rotation": 4.0}]}, {"features": [{"rotation": 4.0 - TAU}]}), "Equivalent feature rotations compare equal")
	_expect(not _same_geometry({"features": [{"rotation": 4.0}]}, {"features": [{"rotation": 3.8}]}), "A different feature rotation is detected")
	_expect(_same_geometry({"stations": [{"rotation": 6.28}]}, {"stations": [{"rotation": 6.28 - TAU}]}), "Equivalent station rotations compare equal")
	seed(101)
	_world = await Support.fresh_world(self, _world, true, true)
	_watch = Watch.new()
	await Build.build(self, _world, 101)
	_simulate(1.0)
	var structure: Array = Audit.inspect(_world, true)
	_expect(structure.is_empty(), "A built town passes the structural audit", structure)
	var live: Array = _watch.inspect(_world)
	live.append_array(Watch.new().tick(_world, 0.0))
	_expect(live.is_empty(), "A built town passes the live checks", live)

	var boats: Array = _world._boats.filter(func(boat): return is_instance_valid(boat))
	if boats.is_empty():
		_expect(false, "The self-test needs a boat")
	else:
		var boat = boats[0]
		var saved_seats: Array = boat.seats.duplicate()
		var dead := Node2D.new()
		dead.free()
		var foreign := Main.Cargo.new()
		boat.seats = [dead, foreign]
		var issues := Watch.new().inspect(_world)
		_expect(_has(issues, "load_reference") and _has(issues, "load_foreign"), "A freed and a foreign passenger in a boat seat are reported")
		boat.seats = saved_seats
		foreign.free()
	var trains: Array = _world._trains.filter(func(train): return is_instance_valid(train) and not train.cars.is_empty())
	if trains.is_empty():
		_expect(false, "The self-test needs a train")
	else:
		var wagon = trains[0].cars[0]
		var stranger := Main.Cargo.new()
		wagon.load_item = stranger
		_expect(_has(Watch.new().inspect(_world), "load_foreign"), "A foreign passenger in a wagon is reported")
		wagon.load_item = null
		stranger.free()

	var edges: Array = _world._roads.network.edges
	if edges.is_empty():
		_expect(false, "The self-test needs a road edge")
	else:
		var old_to: int = edges[0].to
		edges[0].to = 999999
		_expect(_has(Audit.inspect(_world), "road_reference"), "A road edge outside the graph is reported")
		edges[0].to = old_to

	var cars: Array = _world._cars.filter(func(car): return is_instance_valid(car) and not car.stopped and car.waiting_stop == null and car.road >= 0)
	if cars.size() >= 2 and not edges.is_empty():
		var follower = cars[0]
		var leader = cars[1]
		var saved := []
		for car in [follower, leader]: saved.append([car.edge, car.direction, car.progress, car.stopped, car.turn])
		var edge_length: float = edges[0].length
		edges[0].length = 50.0
		follower.edge = 0
		follower.direction = 1
		follower.progress = 0.0
		follower.turn = {}
		leader.edge = 0
		leader.direction = 1
		leader.progress = 35.0
		leader.stopped = true
		leader.turn = {}
		var queue_watch := Watch.new()
		_expect(queue_watch._queued_behind_stopped(_world, follower), "A close queue unable to pass a stopped car is not a deadlock")
		leader.turn = {"distance": 1.0}
		_expect(queue_watch._queued_behind_stopped(_world, follower), "A car stopped during a turn can block a close queue")
		leader.turn = {}
		leader.stopped = false
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A queue without a stopped leader remains watched")
		leader.stopped = true
		leader.progress = 500.0
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A distant stopped car does not excuse a stall")
		var points := PackedVector2Array([Vector2.ZERO, Vector2(30, 0), Vector2(60, 0), Vector2(90, 0)])
		follower.turn = {"terminal": true, "road": 0, "direction": -1, "points": points, "distance": 10.0}
		leader.turn = follower.turn.duplicate(true)
		leader.turn.distance = 45.0
		_expect(queue_watch._queued_behind_stopped(_world, follower), "A stopped car ahead on the same terminal curve blocks its follower")
		var turn_watch := Watch.new()
		_expect(turn_watch._stall(follower, follower.get_instance_id(), not queue_watch._queued_behind_stopped(_world, follower), 41.0).is_empty(), "A queue behind a stopped car does not report a stall")
		leader.stopped = false
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A turning queue with no stopped leader remains watched")
		_expect(_has(turn_watch._stall(follower, follower.get_instance_id(), not queue_watch._queued_behind_stopped(_world, follower), 41.0), "car_stalled"), "A turning car without a stopped leader still reports a stall")
		leader.stopped = true
		leader.turn.points = PackedVector2Array([Vector2.ZERO, Vector2(30, 10), Vector2(60, 0), Vector2(90, 0)])
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A stopped car on a different curve does not excuse a stall")
		leader.turn.points = points
		leader.turn.distance = 500.0
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A distant stopped car on a terminal curve does not excuse a stall")
		edges[0].length = edge_length
		for i in 2:
			var car = [follower, leader][i]
			car.edge = saved[i][0]
			car.direction = saved[i][1]
			car.progress = saved[i][2]
			car.stopped = saved[i][3]
			car.turn = saved[i][4]
	if cars.is_empty():
		_expect(false, "The self-test needs an active road car")
	else:
		var car = cars[0]
		car.wait_seconds = 40.0
		_expect(_has(Watch.new().tick(_world, 0.0), "road_deadlock"), "A road car waiting 40 s is reported as a deadlock")
		car.wait_seconds = 0.0
	# A silent stall: the car never reports a wait, yet it stays where it was for 41 s of driving.
	if not cars.is_empty():
		var parked = cars[0]
		var stalled_watch := Watch.new()
		stalled_watch.tick(_world, 0.0)
		var stalled: Array = stalled_watch.tick(_world, 41.0)
		_expect(_has(stalled, "car_stalled"), "A road car that stays within 20 px for 41 s is reported as stalled", stalled)
		var moving_watch := Watch.new()
		moving_watch.tick(_world, 0.0)
		var start: Vector2 = parked.position
		parked.position = start + Vector2(30.0, 0.0)
		var moved: Array = moving_watch.tick(_world, 41.0)
		parked.position = start
		# Other cars stand still in this test, so only the moved car is judged.
		var moved_reports: Array = moving_watch._reported.get(parked.get_instance_id(), [])
		_expect(not moved_reports.has("car_stalled"), "A road car that leaves its 20 px circle is not reported as stalled", moved)
	# The stub exemption: a car on a junction edge is always judged, and two cars that cannot fit on an
	# isolated stub are boxed in only while the stub is too short for them.
	if cars.size() < 2 or edges.is_empty():
		_expect(false, "The self-test needs two active road cars and a road edge")
	else:
		var network = _world._roads.network
		var judge := Watch.new()
		var first = cars[0]
		var second = cars[1]
		var saved_edges: Array = [first.edge, second.edge]
		var junction := -1
		for i in edges.size():
			if network.nodes[edges[i].from].ports.size() > 1 or network.nodes[edges[i].to].ports.size() > 1:
				junction = i
				break
		if junction < 0:
			_expect(false, "The self-test needs a road edge at a junction")
		else:
			first.edge = junction
			_expect(not judge._boxed_in_isolated_stub(_world, first), "A car on a junction edge is never boxed in")
			first.edge = saved_edges[0]
		var stub: Dictionary = edges[0]
		var saved_length: float = stub.length
		var saved_from = network.nodes[stub.from].ports
		var saved_to = network.nodes[stub.to].ports
		network.nodes[stub.from].ports = [{"edge": 0, "direction": 1}]
		network.nodes[stub.to].ports = [{"edge": 0, "direction": -1}]
		first.edge = 0
		second.edge = 0
		stub.length = 40.0
		var short_stub: bool = judge._boxed_in_isolated_stub(_world, first)
		stub.length = 400.0
		var long_stub: bool = judge._boxed_in_isolated_stub(_world, first)
		stub.length = saved_length
		network.nodes[stub.from].ports = saved_from
		network.nodes[stub.to].ports = saved_to
		first.edge = saved_edges[0]
		second.edge = saved_edges[1]
		_expect(short_stub and not long_stub, "Two cars that cannot fit on an isolated stub are boxed in; on a long enough stub they are not")
	var cleared: Array = Watch.new().tick(_world, 0.0)
	_expect(cleared.is_empty(), "After the planted faults are removed the live checks pass again", cleared)
	var restored: Array = Audit.inspect(_world, true)
	restored.append_array(Watch.new().inspect(_world))
	_expect(restored.is_empty(), "After the planted faults are removed the audit passes again", restored)


func _expect(ok: bool, label: String, issues: Array = []) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("SELF-TEST FAILED ", label)
		for issue in issues: print("  reported: ", issue.code, " - ", issue.detail)


func _has(issues: Array, code: String) -> bool:
	return issues.any(func(issue): return issue.code == code)
