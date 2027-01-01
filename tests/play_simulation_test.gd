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
const RoadCar := preload("res://scripts/road_car.gd")
const Roads := preload("res://tests/simulation/play_roads_stress.gd")
const Village := preload("res://tests/simulation/play_village.gd")
const Presets := preload("res://tests/simulation/play_presets.gd")
const WalkCrossings := preload("res://scripts/walkway_crossings.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const Action := Main.Toolbar.Action
## Profiles: `town` is the living town with a rail line, a lake and people; `roads_stress` is a road-only
## network with sharp merges, a tight hairpin and dense traffic (see play_roads_stress.gd); `village` is a
## village built with the construction aids (grid, magnet, sidewalks), a stream with footbridges, a station
## and a bus, and its operations change it while it lives (see play_village.gd).
const PROFILE_TOWN := "town"
const PROFILE_ROADS := "roads_stress"
const PROFILE_GENERATED := "generated"
const PROFILE_VILLAGE := "village"
const PROFILE_PRESETS := "presets"
## The finished worlds of the menu, in the order every seed goes through them in the Presets profile.
const PRESET_KINDS := ["village", "town", "waterside"]
## Every new recording fixes the calendar month: the Christmas mode is offered in December and winter only,
## so a replay must not depend on the day it runs. Recordings without `calendar_month` keep the system clock.
const CALENDAR_MONTH := 12
## The schema of the report; the replay file keeps schema 1 and stays readable by older runs.
const REPORT_SCHEMA := 2
## The harness behaviour a replay was recorded with; a recording without `format` is format 1. Format 2 keeps
## the wall clock out of the run: the 2D simulation is held while the 3D view is prepared (`view_switch`), the
## waits of a world swap (`save_reload`, a seed start) run with the engine time frozen and the old world held,
## and a hold restarts only the nodes it stopped. Format 3 also advances the automatic crossing gates, the
## parking manoeuvres and the crate wishes in the fixed step (`_simulate`), in scene-tree order like the
## real loop, and the hold includes them; in formats 1 and 2 their barrier and approaching were only
## recomputed at the frames between operations, so a gate could hold cars with a stale state for a whole
## advance. A format 1 or 2 replay plays back with the earlier behaviour, so an older recording does not
## diverge only because the harness changed.
const REPLAY_FORMAT := 3
const CREATED_KEYS := ["sidewalks", "ride_sidewalks", "footbridges", "entrance_walkways", "walkway_joins", "lamp_rows", "hand_moves"]
const STORY_KEYS := ["walks_started", "arrivals_playground", "arrivals_garden", "arrivals_home", "arrivals_stop", "total_arrivals"]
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
var _format := REPLAY_FORMAT
var _held: Array = []  # The simulation nodes that _pause_engine stopped, for _resume_engine.
var _checks := 0
var _failures := 0
var _seen := {}
var _seed := 0
var _profile := PROFILE_TOWN
var _preset_kind := ""
var _preset_kinds: Array = PRESET_KINDS.duplicate()
var _watch_seconds := 0.0
var _trace: Dictionary = {}
var _report := {"schema": REPORT_SCHEMA, "status": "running", "profile": PROFILE_TOWN, "seeds": [], "findings": [], "coverage": {}, "aid_combinations": {}, "created": _zeroes(CREATED_KEYS), "figure_stories": _zeroes(STORY_KEYS), "operations": 0, "timing": "gesture wall time with event dispatch; headless, not tablet or GPU timing"}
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
		elif arg.begins_with("--watch-seconds="): _watch_seconds = clampf(float(arg.trim_prefix("--watch-seconds=")), 0.0, 3600.0)
		elif arg.begins_with("--preset-kinds="):
			_preset_kinds = Array(arg.trim_prefix("--preset-kinds=").split(",", false)).filter(func(kind): return kind in PRESET_KINDS)
		elif arg.begins_with("--replay="):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--replay=")))
			var replay_format: int = _replay_format(parsed)
			if replay_format < 1:
				push_error("Invalid live-play replay")
				quit(2)
				return
			_replay = parsed
			_format = replay_format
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
	if _profile not in [PROFILE_TOWN, PROFILE_ROADS, PROFILE_GENERATED, PROFILE_VILLAGE, PROFILE_PRESETS]:
		push_error("Unknown live-play profile: " + _profile)
		quit(2)
		return
	_report["profile"] = _profile
	if _output.is_empty():
		_output = OS.get_temp_dir().path_join("vlacky-play-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(_output) != OK:
		push_error("Cannot create simulation output: " + _output)
		quit(2)
		return
	if not _replay.is_empty(): _seeds = [int(_replay.get("seed", 0))]
	if not _replay.is_empty() and _watch_seconds <= 0.0: _watch_seconds = float(_replay.get("watch_seconds", 0.0))
	_write("engine-pid.json", {"pid": OS.get_process_id()})
	print("SIMULATION_OUTPUT ", _output)
	_report["engine"] = Engine.get_version_info().string
	_report["game_version"] = ProjectSettings.get_setting("application/config/version")
	if _self_test:
		await _verify_harness()
	else:
		for seed_value in _seeds:
			if _profile == PROFILE_PRESETS and _replay.is_empty():
				# Every seed goes through the finished worlds (all three unless --preset-kinds narrows it).
				for kind in _preset_kinds:
					_preset_kind = kind
					await _run_seed(int(seed_value))
			else:
				if _profile == PROFILE_PRESETS: _preset_kind = str(_replay.get("preset_kind", PRESET_KINDS[0]))
				await _run_seed(int(seed_value))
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
	_world = await _fresh_world()
	if _profile == PROFILE_GENERATED:
		# The same reset path as the player's Generate button, with deterministic global RNG.
		seed(seed_value)
		_world._reset_world(true)
	elif _profile == PROFILE_PRESETS:
		# The same reset path as the menu's finished worlds, with deterministic global RNG.
		seed(seed_value)
		_world._reset_world(true, _preset_kind)
	_seen.clear()
	_watch = Watch.new()
	_longest_wait = 0.0
	# The calendar and the aids are part of the fixture: a recording names them, a replay restores them.
	var calendar: int = CALENDAR_MONTH if _replay.is_empty() else int(_replay.get("calendar_month", 0))
	_world.set_calendar_month(calendar)
	_apply_initial_aids()
	var fixture: int = int(_replay.get("fixture_version", 1)) if not _replay.is_empty() else (3 if _profile == PROFILE_VILLAGE else 2)
	_trace = {"schema": 1, "format": _format, "digest_version": int(_replay.get("digest_version", 1)) if not _replay.is_empty() else 2, "fixture_version": fixture, "profile": _profile, "seed": _seed, "calendar_month": calendar, "initial_aids": _aids_state(), "steps": [], "viewport": [1280, 720]}
	if _profile == PROFILE_PRESETS: _trace["preset_kind"] = _preset_kind
	if _watch_seconds > 0.0: _trace["watch_seconds"] = _watch_seconds
	var built: Dictionary
	if _profile == PROFILE_ROADS: built = await Roads.build(self, _world, _seed)
	elif _profile == PROFILE_VILLAGE: built = await Village.build(self, _world, _seed)
	elif _profile == PROFILE_GENERATED and _trace.fixture_version >= 2: built = await Generated.build(self, _world, _seed)
	elif _profile == PROFILE_PRESETS: built = Presets.build(_world, _preset_kind)
	else: built = await Build.build(self, _world, _seed)
	var entry := {"seed": _seed, "build": built}
	if _profile == PROFILE_PRESETS: entry["preset_kind"] = _preset_kind
	var living: bool
	if _profile == PROFILE_ROADS: living = await _phase_a_roads(entry)
	elif _profile == PROFILE_VILLAGE: living = await _phase_a_village(entry)
	elif _profile == PROFILE_GENERATED: living = await _phase_a_generated(entry)
	elif _profile == PROFILE_PRESETS: living = await _phase_a_presets(entry)
	else: living = await _phase_a(entry)
	_collect_stories()
	if living and _watch_seconds > 0.0 and _profile == PROFILE_PRESETS:
		# A pure watch: no player actions at all, the world just lives for the watched game time.
		entry["watch_seconds"] = _watch_seconds
		_pure_watch(entry)
	elif living:
		var generator = Roads.new(_seed) if _profile == PROFILE_ROADS else (Village.Generator.new(_seed) if _profile == PROFILE_VILLAGE else Ops.new(_seed))
		var count: int = _replay.steps.size() if not _replay.is_empty() else _steps
		var generator_step := 0
		var stopped := false
		for step in count:
			var generated: Dictionary = {}
			var op: Dictionary
			if not _replay.is_empty():
				op = _replay.steps[step].duplicate(true)
				# The generator runs in a replay too and its operation is discarded: a generator's probes of the
				# placement rules change the game's preview state, so a replay must make the same probes, in the
				# same order. A winter probe was appended outside the generator, so it makes no such probes.
				if not bool(op.get("probe", false)):
					generated = generator.next(_world, generator_step)
					generator_step += 1
			else:
				generated = generator.next(_world, generator_step)
				generator_step += 1
				op = generated
				op["digest_before"] = _digest()
				op = JSON.parse_string(JSON.stringify(op))
			_trace.steps.append(op)
			_write("seed-%s-progress.json" % _seed, _trace)
			if not await _step(op):
				stopped = true
				break
		# A new town or village recording ends with a real winter visit, so the snowman, Sněhošlápek,
		# their seasons and the 3D figure camera are exercised without changing the random run before
		# them. A replay holds the recorded probe steps in its own list.
		if not stopped and _replay.is_empty() and _profile in [PROFILE_TOWN, PROFILE_VILLAGE]:
			if not await _winter_probe(): return
	entry["steps"] = _trace.steps.size()
	entry["longest_wait_s"] = snappedf(maxf(_longest_wait, _watch.longest_wait), 0.1)
	if _world != null and _world._traffic != null:
		var tf = _world._traffic
		var active_imp := 0
		for car in _world._cars:
			if car.impatient: active_imp += 1
		entry["patience"] = {"count": tf.patience_count, "total_s": snappedf(tf.patience_total_seconds, 0.01), "max_s": snappedf(tf.patience_max_seconds, 0.01), "active_at_end": active_imp}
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


## Phase A of Village: the warm-up must show a moving train, car and figure, and the built village must hold the
## parts that the operations later change (footbridges, a bus stop, a station, houses, a playground and a garden).
func _phase_a_village(entry: Dictionary) -> bool:
	var built: Dictionary = entry.build
	var before := _living_poses()
	_simulate(WARM_UP)
	var waited := WARM_UP
	while int(_moved_kinds(before, _living_poses()).get("figure", 0)) == 0 and waited < FIGURE_WARM_UP:
		_simulate(0.5)
		waited += 0.5
	entry["figure_warm_up"] = snappedf(waited, 0.1)
	var moved := _moved_kinds(before, _living_poses())
	var living := {"train": int(moved.get("train", 0)), "road_car": int(moved.get("road_car", 0)), "figure": int(moved.get("figure", 0))}
	entry["living"] = living
	entry["layout"] = Village.layout(_world)
	# The counts and the layout of the built village beside the progress trace, for a reader of a finding.
	_write("seed-%s-village.json" % _seed, {"build": built, "living": living, "layout": entry.layout})
	_check(built.stations >= 1 and built.trains >= 1, "phase_village_rail", "A station and a train stand on the line")
	_check(built.road_cars >= 2 and built.bus_stops >= 1, "phase_village_road", "Cars and a bus stop stand on the village roads")
	_check(built.footpaths >= 2 and built.footbridges >= 1, "phase_village_footpaths", "Footpaths stand beside the roads and a footbridge crosses the stream")
	_check(built.houses >= 2 and built.playgrounds >= 1 and built.gardens >= 1, "phase_village_places", "Two houses, a playground and a garden stand")
	_check(built.lamps >= 3, "phase_village_lamps", "A row of lamps stands along a road")
	_check(living.train >= 1, "phase_living_train", "The train moves after the warm-up")
	_check(living.road_car >= 1, "phase_living_car", "A road car drives after the warm-up")
	_check(living.figure >= 1, "phase_living_figure", "A figure walks within the warm-up (up to %.0f s)" % FIGURE_WARM_UP)
	return _start_is_sound("The constructed village differs from the recorded run")


## Phase A of Presets: the finished world must hold a station, a train, cars and figures, and the
## warm-up must show a train, a car and a figure moving. The tick findings of the warm-up are kept,
## unlike the other profiles, because the pure watch judges exactly this living traffic.
func _phase_a_presets(entry: Dictionary) -> bool:
	var built: Dictionary = entry.build
	if _preset_kind == "waterside": entry["waterside_crossing"] = _waterside_crossing(entry)
	var before := _living_poses()
	_simulate(WARM_UP)
	var waited := WARM_UP
	while int(_moved_kinds(before, _living_poses()).get("figure", 0)) == 0 and waited < FIGURE_WARM_UP:
		_simulate(0.5)
		waited += 0.5
	entry["figure_warm_up"] = snappedf(waited, 0.1)
	var moved := _moved_kinds(before, _living_poses())
	var living := {"train": int(moved.get("train", 0)), "road_car": int(moved.get("road_car", 0)), "boat": int(moved.get("boat", 0)), "figure": int(moved.get("figure", 0))}
	entry["living"] = living
	entry["layout"] = Build.layout(_world)
	_write("seed-%s-%s.json" % [_seed, _preset_kind], {"build": built, "living": living, "layout": entry.layout})
	_check(built.stations >= 1 and built.trains >= 1, "phase_presets_rail", "A station and a train stand on the line (%s)" % _preset_kind)
	_check(built.road_cars >= 2, "phase_presets_road", "Cars stand on the roads (%s)" % _preset_kind)
	_check(built.figures >= 3, "phase_presets_figures", "Three or more people stand in the world (%s)" % _preset_kind)
	_check(built.houses >= 1 and built.road_junctions >= 1, "phase_presets_places", "A house and a road junction stand (%s)" % _preset_kind)
	_check(living.train >= 1, "phase_living_train", "The train moves after the warm-up (%s)" % _preset_kind)
	_check(living.road_car >= 1, "phase_living_car", "A road car drives after the warm-up (%s)" % _preset_kind)
	_check(living.figure >= 1, "phase_living_figure", "A figure walks within the warm-up (up to %.0f s, %s)" % [FIGURE_WARM_UP, _preset_kind])
	for issue in _issues: _finding(issue)
	_issues = []
	return _start_is_sound("The finished world (%s) differs from the recorded run" % _preset_kind)


## The start of U vody: the lower train stands with its wagons over the forest-road crossing.
## While it occupies the crossing no car may stand on or enter it, and once it has left, the gate
## must open again. Sampled every quarter second of game time; violations are counted per sample.
func _waterside_crossing(entry: Dictionary) -> Dictionary:
	var traffic = _world._traffic
	var result := {"found": false, "car_violations": 0, "gate_opened": false, "left_after_s": -1.0}
	var crossing: Dictionary = {}
	var train = null
	for candidate in _world._roads.rail_crossings:
		if not _world._roads.rough_at(candidate.position): continue
		for item in _world._trains:
			if is_instance_valid(item) and item.track == candidate.track and _train_spans(item, candidate):
				crossing = candidate
				train = item
				break
		if not crossing.is_empty(): break
	if crossing.is_empty():
		result["note"] = "no train stands on a forest-road crossing at the start"
		return result
	result["found"] = true
	result["position"] = [crossing.position.x, crossing.position.y]
	var waited := 0.0
	while waited < 120.0:
		_simulate(0.25)
		waited += 0.25
		if _train_spans(train, crossing):
			for car in _world._cars:
				if is_instance_valid(car) and traffic._occupies(car, crossing): result["car_violations"] = int(result["car_violations"]) + 1
		elif float(result["left_after_s"]) < 0.0:
			result["left_after_s"] = waited
		if float(result["left_after_s"]) >= 0.0 and not traffic.crossing_blocked(crossing):
			result["gate_opened"] = true
			break
		if float(result["left_after_s"]) >= 0.0 and waited - float(result["left_after_s"]) > 15.0: break
	_check(not result["found"] or (result["car_violations"] == 0 and result["gate_opened"]), "waterside_start_crossing", "The train leaves the forest crossing, no car stands on it meanwhile and the gate opens (%s)" % str(result))
	return result


## Whether any car of `train` stands on `crossing` (the watch's board reach along the track).
func _train_spans(train, crossing: Dictionary) -> bool:
	for at in train.car_locations():
		if at.track != crossing.track: continue
		var gap: float = absf(at.offset - crossing.track_offset)
		if crossing.track.closed: gap = minf(gap, crossing.track.length() - gap)
		if gap < Watch.BOARD_REACH: return true
	return false


## The pure watch of the Presets profile: simulate the watched game time with no player actions,
## flush every watch finding, and run the structural checks along the way. Movement over the whole
## watch is recorded per kind, so a train, car, boat or figure that never moves is visible in the report.
func _pure_watch(entry: Dictionary) -> void:
	var before := _living_poses()
	var remaining := _watch_seconds
	var chunk_no := 0
	var found: Array = []
	while remaining > 0.0:
		var chunk := minf(10.0, remaining)
		_simulate(chunk)
		# Every finding, not only the first of a code: the report names each stalled entity.
		for issue in _issues:
			found.append(issue)
			_finding(issue)
		_issues = []
		chunk_no += 1
		if chunk_no % 3 == 0 or remaining <= chunk:
			for issue in _structure():
				found.append(issue)
				_finding(issue)
		_collect_stories()
		remaining -= chunk
		_write("seed-%s-%s-progress.json" % [_seed, _preset_kind], _trace)
		_write("report.json", _report)
	entry["watch_issues"] = found
	entry["watch_living"] = _moved_kinds(before, _living_poses())
	entry["watch_movers"] = before.size()
	_collect_stories()


## A real winter visit: the snowman is built through the places menu, a Sněhošlápek through the passenger
## picker, the snowman is tapped and undone, and a thaw and a summer must hide the winter buttons while both
## stay in the world. The steps are recorded like any other operation, so a replay checks them too.
func _winter_probe() -> bool:
	for op in _winter_probe_ops():
		op["probe"] = true
		op["digest_before"] = _digest()
		_trace.steps.append(op)
		_write("seed-%s-progress.json" % _seed, _trace)
		if not await _step(op): return false
	_check(_world._season == "winter", "winter_probe_season", "The winter probe did not leave the world in winter")
	_check(_world._features.any(func(feature): return is_instance_valid(feature) and feature.kind == "snowman" and feature.has_snowman()), "winter_probe_snowman", "The winter probe built no standing snowman")
	_check(_world._cargo.any(func(item): return is_instance_valid(item) and item.get("character_kind") == "snowman"), "winter_probe_person", "The winter probe added no Sněhošlápek")
	_check(_world._toolbar._buttons[Action.SNOWMAN].visible and _world._toolbar._buttons[Action.SNOWMAN_CHARACTER].visible, "winter_probe_buttons", "The winter buttons are not offered in winter")
	return true


## The probe's operations, with a spot the game accepts for the snowman and a free point beside it for the passenger.
func _winter_probe_ops() -> Array:
	var snowman_spot: Vector2 = Ops.new(_seed + 977)._snowman_point(_world)
	var ops: Array = [
		{"op": "season_change", "action": Action.WINTER, "label": "WINTER", "input": "touch", "advance": 0.0},
		_probe_gesture("snowman", Action.SNOWMAN, [snowman_spot], {"grid": false, "magnet": false}),
		{"op": "undo_redo", "input": "touch", "advance": 0.0},
		_probe_gesture("person", Action.SNOWMAN_CHARACTER, [_probe_person_spot(snowman_spot)]),
		_probe_gesture("snowman_tap", Action.HAND, [snowman_spot + Vector2(0, -12)]),
		{"op": "season_change", "action": Action.SPRING, "label": "SPRING", "input": "touch", "advance": 0.0},
		{"op": "season_change", "action": Action.SUMMER, "label": "SUMMER", "input": "touch", "advance": 0.0},
		{"op": "season_change", "action": Action.WINTER, "label": "WINTER", "input": "touch", "advance": 0.0},
	]
	return ops


## A point near the snowman where the game really places a passenger: not on a track, a full vehicle
## or an existing passenger that the tap would pick up instead.
func _probe_person_spot(snowman_spot: Vector2) -> Vector2:
	for offset in [Vector2(70, 0), Vector2(-70, 0), Vector2(0, 70), Vector2(0, -70), Vector2(100, 0), Vector2(-100, 0), Vector2(0, 100), Vector2(0, -100), Vector2(70, 70), Vector2(-70, 70), Vector2(70, -70), Vector2(-70, -70)]:
		var spot: Vector2 = snowman_spot + offset
		if _world._cargo_at(spot) != null or _world._train_at(spot, 30) != null or _world._road_car_at(spot) != null: continue
		if _world._person_placement(spot).valid: return spot
	return snowman_spot + Vector2(70, 0)


func _probe_gesture(kind: String, action: int, points: Array, aids := {}) -> Dictionary:
	var encoded := Gesture.encode(points)
	var op := {"op": kind, "action": action, "points": encoded, "input": "touch", "zoom": 1.0, "cancel": "", "advance": 0.0, "view": Gesture.view_for(encoded, 1.0)}
	if not aids.is_empty(): op["aids"] = aids
	if kind in ["snowman_tap"]: op["eligible"] = true
	return op


## The construction aids as the run starts: a replay restores the recorded ones; a new run starts without any.
func _apply_initial_aids() -> void:
	var initial: Dictionary = _replay.get("initial_aids", {}) if not _replay.is_empty() else {}
	var toolbar = _world._toolbar
	toolbar.grid_mode = Gesture.grid_mode(initial.get("grid", 0))
	toolbar.magnet_enabled = bool(initial.get("magnet", false))
	toolbar.sidewalk_mode = int(initial.get("sidewalk", 0))


func _aids_state() -> Dictionary:
	var toolbar = _world._toolbar
	return {"grid": int(toolbar.grid_mode), "magnet": bool(toolbar.magnet_enabled), "sidewalk": int(toolbar.sidewalk_mode)}


## The aid state as the report and the replay name it, e.g. "grid=1,magnet=0,sidewalk=2".
func _aid_key() -> String:
	var state := _aids_state()
	return "grid=%d,magnet=%d,sidewalk=%d" % [int(state.grid), int(state.magnet), int(state.sidewalk)]


## Whether the toolbar holds every aid that an operation asks for.
func _aids_hold(target: Dictionary) -> bool:
	var state := _aids_state()
	for key in target:
		if key == "sidewalk":
			if int(state.sidewalk) != int(target.sidewalk): return false
		elif state.has(key) and bool(state[key]) != bool(target[key]):
			return false
	return true


static func _zeroes(keys: Array) -> Dictionary:
	var zero := {}
	for key in keys: zero[key] = 0
	return zero


func _collect_stories() -> void:
	var taken: Dictionary = _watch.take_stories()
	for key in taken: _report.figure_stories[key] = int(_report.figure_stories.get(key, 0)) + int(taken[key])


## The parts an operation can create, read before it runs and compared after it.
func _made_snapshot() -> Dictionary:
	var positions := {}
	for feature in _world._features:
		if is_instance_valid(feature): positions[feature.get_instance_id()] = feature.position
	return {"paths": _world._walkways.paths.size(), "bridges": _world._walkways.crossings.bridges.size(), "lamps": _lamp_count(), "positions": positions, "joins": _walkway_joins(), "roads": _world._roads.paths.duplicate()}


func _lamp_count() -> int:
	return _world._features.filter(func(feature): return is_instance_valid(feature) and feature.kind == "lamp").size()


## Footpath ends that meet another footpath's end: a corner, a branch or a join of a new footpath to the network.
func _walkway_joins() -> int:
	var paths: Array = _world._walkways.paths
	var joins := 0
	for i in paths.size():
		for j in range(i + 1, paths.size()):
			if paths[i].is_empty() or paths[j].is_empty(): continue
			for a in [paths[i][0], paths[i][-1]]:
				for b in [paths[j][0], paths[j][-1]]:
					if a.distance_to(b) < 2.0: joins += 1
	return joins


func _moved_feature(before: Dictionary) -> bool:
	for feature in _world._features:
		if not is_instance_valid(feature) or not before.has(feature.get_instance_id()): continue
		if feature.position.distance_to(before[feature.get_instance_id()]) > 1.0: return true
	return false


## What one operation created: sidewalks beside a road drawn with the sidewalk aid, footbridges over a stream,
## entrance footpaths of a place placed with the magnet, joins of footpaths, lamp rows and hand moves.
func _count_created(op: Dictionary, made: Dictionary) -> void:
	var created: Dictionary = _report.created
	var action := int(op.get("action", -1))
	var toolbar = _world._toolbar
	var paths: int = maxi(_world._walkways.paths.size() - int(made.paths), 0)
	if action == Action.ROAD and toolbar.sidewalk_mode > 0: created.sidewalks += paths
	# Footpaths that a stroke along an existing road adds: the road itself stays as it was.
	# Only a ride that left the roads as they were counts: a footpath that came with a new road is a road's footpath.
	if str(op.get("op", "")) == "sidewalk_ride" and toolbar.sidewalk_mode > 0 and _world._roads.paths == made.roads: created.ride_sidewalks += paths
	created.footbridges += maxi(_world._walkways.crossings.bridges.size() - int(made.bridges), 0)
	if toolbar.magnet_enabled and action in [Action.COTTAGE, Action.TOWNHOUSE, Action.GARDEN, Action.PLAYGROUND, Action.LAMP]: created.entrance_walkways += paths
	created.walkway_joins += maxi(_walkway_joins() - int(made.joins), 0)
	if action == Action.LAMP and _lamp_count() - int(made.lamps) >= 2: created.lamp_rows += 1
	if action == Action.HAND and _moved_feature(made.positions): created.hand_moves += 1


## Real construction aids and the Christmas mode. The Christmas button shows in winter in December only, so the
## season is set to winter with a real environment tap first; the calendar month comes from the fixture.
func _christmas(touch: bool) -> Array:
	if _world._season != "winter": await Gesture.environment(self, _world, Action.WINTER, touch)
	_checks += 1
	if not _world._toolbar._christmas_button.is_visible_in_tree(): return [_bad("christmas_hidden", "The Christmas button is not offered in winter in December", false)]
	var before: bool = _world._christmas
	await Gesture.christmas(self, _world, touch)
	_checks += 1
	if _world._christmas == before: return [_bad("christmas_ignored", "The Christmas button did not switch the Christmas mode", false)]
	return []


func _music(op: Dictionary, touch: bool) -> Array:
	var on: bool = int(op.action) == Action.MUSIC_ON
	await Gesture.music(self, _world, on, touch)
	_checks += 1
	if _world._toolbar._music_enabled != on: return [_bad("music_ignored", "The music choice %s did not take effect" % op.label, false)]
	return []


## The 3D view and back: a tap must switch the view, and the map button must return to the 2D view for the next
## construction. Now and then the step follows an outdoor figure picked in the cab picker, from behind and from
## its own eyes; the camera must stay finite and the figure must be hidden in the first person.
func _view_switch(op: Dictionary, touch: bool) -> Array:
	var issues: Array = []
	await _view(Action.VIEW_3D, touch)
	for frame in 3: await Gesture.idle(self)
	_checks += 1
	if not _world.in_3d(): issues.append(_bad("view_ignored", "The 3D button did not switch to the 3D view", false))
	if bool(op.get("follow", false)) and _world.in_3d() and _world.view_mode != null:
		issues.append_array(_follow_figure(_world.view_mode))
	await _view(Action.VIEW_MAP, touch)
	_checks += 1
	if _world.in_3d(): issues.append(_bad("view_stuck", "The map button did not return to the 2D view", false))
	return issues


## Third and first person of one outdoor figure from the picker. A town without an outdoor figure has
## nothing to follow, which is not a finding.
func _follow_figure(view) -> Array:
	var issues: Array = []
	view._refresh_cab_picker()
	var figures: Array = []
	for id in view._cab_picker._buttons:
		if view._cab_picker._buttons[id].is_figure: figures.append(id)
	if figures.is_empty(): return issues
	var id: int = figures[(_seed + _trace.steps.size()) % figures.size()]
	_checks += 1
	if not view._cab_picker._buttons.has(id): issues.append(_bad("figure_picker_missing", "The cab picker no longer lists the chosen figure", false))
	_world.set_chase_camera(true)
	view.set_mode(ViewMode.CAB, id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(id))
	_checks += 1
	if not _finite_transform(view.view.camera.transform): issues.append(_bad("figure_camera_nan", "The third-person figure camera is not finite", false))
	var pose = view.view.pose_for(id)
	if pose != null:
		var frame: Transform3D = view.view.figure_frame(pose)
		_checks += 1
		if view.view.camera.position.distance_to(frame.origin) <= 1.0 or view.view.camera.position.y <= frame.origin.y:
			issues.append(_bad("figure_camera_place", "The third-person camera does not stand behind and above the figure", false))
	_world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(id))
	_checks += 1
	if not _finite_transform(view.view.camera.transform): issues.append(_bad("figure_camera_nan", "The first-person figure camera is not finite", false))
	view.view.sync()
	if view.view.payloads.has(id):
		var visuals: Array = view.view.payloads[id].find_children("*", "VisualInstance3D", true, false)
		_checks += 1
		if visuals.is_empty() or not visuals.all(func(mesh): return mesh.layers == 2):
			issues.append(_bad("figure_first_person_visible", "The followed figure is still drawn in the first person", false))
	_checks += 1
	if not _world._cargo.any(func(item): return is_instance_valid(item) and item.get_instance_id() == id):
		issues.append(_bad("figure_lost", "The followed figure left the world during the 3D view", false))
	return issues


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
	var winter_before := _winter_ids() if op.op == "season_change" else {}
	var living_before := _living_counts()
	var wagons_before: int = _world._loose_wagons.size()
	var made := _made_snapshot()
	var issues: Array = await _apply(op)
	_count_created(op, made)
	# Vehicles are not constructed geometry, so an added one counts as a change on its own.
	var changed: bool = not Watch.same(before, _geometry()) or not Watch.same(living_before, _living_counts()) or wagons_before != _world._loose_wagons.size()
	await Gesture.idle(self)
	Support.settle_animations(self)
	_simulate(float(op.advance))
	_collect_stories()
	if op.op == "season_change": issues.append_array(_season_check(winter_before))
	issues.append_array(_issues)
	issues.append_array(_structure())
	var after_digest := _digest()
	if not _replay.is_empty() and op.has("digest_after") and str(op.digest_after) != after_digest:
		issues.append(_bad("replay_divergence", "The world differs from the recorded run after this operation", true))
	# The construction aids are not in the digest; a recording names them after each operation instead.
	if not _replay.is_empty() and op.has("aids_after") and str(op.aids_after) != _aid_key():
		issues.append(_bad("replay_divergence", "The construction aids differ from the recorded run after this operation", true))
	op["aids_after"] = _aid_key()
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
	# A ride with no road to ride is skipped: it records no change and no gesture.
	if bool(op.get("skipped", false)): return []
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
		"snowman_tap":
			if not bool(op.get("eligible", false)): return []
			await _select_hand(touch)
			Gesture.frame(_world, op)
			var tap_point := Vector2(float(op.points[0][0]), float(op.points[0][1]))
			var tapped = _world._feature_at(tap_point)
			# A train, a passenger or a rotation handle in the way takes the tap instead; that is not a snowman finding.
			if tapped == null or tapped.kind != "snowman" or not Ops.snowman_tap_clear(_world, tap_point, tapped): return []
			var chimes: int = _world._soundscape.chimes
			Gesture.gesture(self, _world, op)
			_checks += 1
			if _world._soundscape.chimes != chimes + 1:
				return [_bad("snowman_tap_ignored", "A tap on the standing snowman rang no chime", false)]
			Support.advance_animations(self, 0.3)
			_checks += 1
			if not _world._features.any(func(feature): return is_instance_valid(feature) and feature.kind == "snowman" and absf(feature.snow_sway) > 0.001):
				return [_bad("snowman_tap_still", "The tapped snowman did not lean", false)]
			return []
		"snowman_trash":
			if not bool(op.get("eligible", false)): return []
			await _select_hand(touch)
			Gesture.frame(_world, op)
			var start := Vector2(float(op.points[0][0]), float(op.points[0][1]))
			var trashed = _world._feature_at(start)
			if trashed == null or trashed.kind != "snowman" or not Ops.snowman_tap_clear(_world, start, trashed): return []
			var target: Vector2 = _world.get_canvas_transform().affine_inverse() * _world._toolbar._remove.get_global_rect().get_center()
			Gesture.pointer(self, _world, start, true, touch)
			Gesture.motion(self, _world, start.lerp(target, 0.25), touch)
			Gesture.motion(self, _world, target, touch)
			Gesture.pointer(self, _world, target, false, touch)
			_checks += 1
			if _world._features.any(func(feature): return is_instance_valid(feature) and feature.kind == "snowman" and feature.position.distance_to(start) < 2.0):
				return [_bad("snowman_trash_stuck", "The snowman did not leave the world when carried into the trash", false)]
			return []
		"rail_extend", "road_extend", "road_branch", "rail_erase", "road_erase", "walkway_add", "walkway_erase", "place_feature", "snowman", "junction_sign", "toggle_switch", "sharp_merge", "hairpin_branch", "add_vehicle", "rail_feature", "rail_vehicle", "wagon", "water_draw", "water_erase", "boat", "pier", "person", "animal", "landscape", "road_place", "forest_road", "sidewalk_road", "sidewalk_ride", "lamp_row", "hand_move", "cancel_stroke", "place_magnet", "walkway_aided", "stream_road":
			# Construction aids are set by real taps first, when the operation names them; a tap that does not take is a finding.
			if op.has("aids"):
				await Gesture.aids(self, _world, int(op.action), op.aids, touch)
				_checks += 1
				if not _aids_hold(op.aids): _issues.append(_bad("aid_ignored", "The construction aids did not take the state %s" % str(op.aids), false))
			if op.has("candidates"): Village.resolve_drop(_world, op)
			await Gesture.select(self, _world, int(op.action), touch)
			Gesture.frame(_world, op)
			Gesture.gesture(self, _world, op)
		"tap_crossing":
			await Gesture.select(self, _world, Action.WALKWAY, touch)
			Gesture.frame(_world, op)
			var tapped := Vector2(float(op.points[0][0]), float(op.points[0][1]))
			var planned: bool = not WalkCrossings.plan_auto_crossing(_world, tapped).is_empty()
			var paths_before: int = _world._walkways.paths.size()
			Gesture.gesture(self, _world, op)
			_checks += 1
			var added: int = _world._walkways.paths.size() - paths_before
			if added != (1 if planned else 0): return [_bad("tap_crossing_mismatch", "A tap on a street planned %s but added %d footpaths" % [str(planned), added], false)]
			return []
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
		"christmas": return await _christmas(touch)
		"music": return await _music(op, touch)
		"view_switch": return await _view_switch(op, touch)
		"pause_resume": return await _pause_resume()
		"undo_redo": return await _undo_redo()
		"save_reload": return await _save_reload()
	return []


## Hand is often the current tool already; tapping it again would only open its extras and the next
## tap on the map would close the panel instead. An open menu is closed with its own button, and the
## selected hand is left alone.
func _select_hand(touch: bool) -> void:
	if _world._tool != Action.HAND:
		await Gesture.select(self, _world, Action.HAND, touch)
		return
	if _world._toolbar.environment_menu_open():
		await Gesture.button(self, _world, Action.ENVIRONMENT, touch)
	elif _world._toolbar.hand_menu_open():
		await Gesture.button(self, _world, Action.HAND, touch)
	elif _world._toolbar.picker_open():
		var closed := false
		for group in Main.Toolbar.group_keys():
			if not _world._toolbar.group_menu_open(group): continue
			await Gesture.button(self, _world, group, touch)
			closed = true
			break
		if not closed: _world._toolbar.close_menus()
	await Gesture.idle(self)
	Support.settle_animations(self)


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


## After a season change the lake must freeze in winter and thaw afterwards, the winter buttons must show
## only in winter, a hidden winter tool must fall back to Hand, and the snowmen and Sněhošlápci that stood
## before the change must stay in the world and keep their season.
func _season_check(winter_before: Dictionary = {}) -> Array:
	var issues: Array = []
	var winter: bool = _world._season == "winter"
	for boat in _world._boats:
		if not is_instance_valid(boat): continue
		# A carried boat re-reads the season when it is set down; until then its freeze is
		# legitimately the old one. A boat restored by Undo has its water revision reset
		# (Boat.restore_state sets it to -1), so its next frame recomputes `frozen` from the
		# season — with zero-length advances no frame ran between the restore and this check,
		# and the boat still showed the pre-restore freeze (710018). Flag only a boat whose
		# next refresh would leave it stale: _refresh_water early-returns only when the
		# stream graph, both revisions and the scene season already match, in which case
		# `frozen` was set from that same season at the previous refresh.
		if boat.held: continue
		if boat._network() != boat._stream_graph or boat._water_revision != _world._streams.revision or boat._scene_frozen != winter or boat._pier_revision != _world.pier_geometry_revision(): continue
		_checks += 1
		if boat.frozen != winter: issues.append(_bad("boat_freeze", "A boat does not match the winter freeze of its lake", false))
	_checks += 1
	if bool(_world._toolbar._buttons[Action.SNOWMAN].visible) != winter:
		issues.append(_bad("snowman_button_season", "The snowman button does not match the %s season" % _world._season, false))
	_checks += 1
	if bool(_world._toolbar._buttons[Action.SNOWMAN_CHARACTER].visible) != winter:
		issues.append(_bad("snowman_person_button_season", "Sněhošlápek's button does not match the %s season" % _world._season, false))
	if not winter:
		_checks += 1
		if _world._tool in [Action.SNOWMAN, Action.SNOWMAN_CHARACTER]:
			issues.append(_bad("winter_tool_hidden", "A hidden winter tool stayed selected outside winter", false))
	for id in winter_before.get("snowmen", []):
		_checks += 1
		var snowman_found := false
		for feature in _world._features:
			if is_instance_valid(feature) and feature.get_instance_id() == id:
				snowman_found = feature.kind == "snowman" and feature.has_snowman() == winter
				break
		if not snowman_found:
			issues.append(_bad("snowman_season_lost", "A built snowman disappeared or kept its snow outside winter", false))
	for id in winter_before.get("characters", []):
		_checks += 1
		var person_found := false
		for item in _world._cargo:
			if is_instance_valid(item) and item.get_instance_id() == id:
				person_found = item.get("character_kind") == "snowman"
				break
		if not person_found:
			issues.append(_bad("snowman_person_season_lost", "A placed Sněhošlápek disappeared in the season change", false))
	return issues


## Built snowmen and Sněhošlápek passengers by instance id, for a season change comparison.
func _winter_ids() -> Dictionary:
	var snowmen: Array = []
	for feature in _world._features:
		if is_instance_valid(feature) and feature.kind == "snowman": snowmen.append(feature.get_instance_id())
	var characters: Array = []
	for item in _world._cargo:
		if is_instance_valid(item) and item.get("character_kind") == "snowman": characters.append(item.get_instance_id())
	return {"snowmen": snowmen, "characters": characters}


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
		var after := _geometry()
		if not _same_geometry(before, after):
			# The two states beside the finding show what the redo changed.
			var prefix := "seed-%s-step-%s-undo_redo" % [_seed, _trace.steps.size()]
			_write(prefix + ".before.json", before)
			_write(prefix + ".after.json", after)
			issues.append(_bad("undo_redo_state", "Undo followed by redo changed the constructed geometry", false))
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
	var saved_aids: Dictionary = _aids_state()
	# The old world is stopped before the new one takes its layout frames: with the time frozen it would
	# still run _process(0) in them, and a waiting figure setting off draws from the global generator.
	if not _legacy(): Gesture.hold_simulation(previous, _gates_advanced())
	_world = await _fresh_world()
	await _release(previous)
	Main.WorldStore.restore(_world, document)
	# Calendar month and toolbar aids are not part of world.json: restore them so replays stay deterministic.
	_world.set_calendar_month(int(_trace.get("calendar_month", 0)))
	_world._toolbar.grid_mode = Gesture.grid_mode(saved_aids.grid)
	_world._toolbar.magnet_enabled = bool(saved_aids.magnet)
	_world._toolbar.sidewalk_mode = int(saved_aids.sidewalk)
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
## world advances exactly once per step, in `_step_nodes` order.
func _simulate(seconds: float) -> void:
	_pause_engine()
	var nodes := _step_nodes()
	for i in int(round(seconds / STEP)):
		for node in nodes:
			if node == _world._traffic: node.step(STEP, node.FINE_STEP)
			elif is_instance_valid(node) and node.has_method("_process"): node._process(STEP)
		Support.advance_animations(self, STEP)
		_issues.append_array(_watch.tick(_world, STEP))
	_checks += _watch.take_checks()
	_resume_engine()


## The nodes the fixed step advances, in the order it advances them. Formats 1 and 2 keep the
## order they were recorded with. Format 3 uses the production order — the nodes in the order
## the scene tree calls them (traffic and the parking manoeuvres before the trains, the boats,
## the features and the generated crossing gates, which are the roads' own nodes) — and also
## advances the parking manoeuvres and the crate wishes, which the real loop processes every
## frame but formats 1 and 2 left to the engine frames between operations.
func _step_nodes() -> Array:
	var nodes: Array = [_world]
	nodes.append_array(_world._trains)
	nodes.append_array(_world._boats)
	nodes.append_array(_world._features)
	nodes.append_array([_world._traffic, _world._helpers, _world._walks, _world._takers, _world._invitations])
	if not _gates_advanced(): return nodes
	nodes.append_array([_world._crate_wishes, _world._parking])
	for node in _world._roads._crossing_nodes:
		if is_instance_valid(node) and not (node in nodes): nodes.append(node)
	var flat: Array = [_world]
	flat.append_array(_world.find_children("*", "Node", true, false))
	var index := {}
	for i in flat.size(): index[flat[i]] = i
	nodes.sort_custom(func(a, b): return int(index.get(a, flat.size())) < int(index.get(b, flat.size())))
	return nodes


func _pause_engine() -> void:
	_held = Gesture.hold_simulation(_world, _gates_advanced())


## Format 1 restarted every simulation node, also one that was idle on its own.
func _resume_engine() -> void:
	if _legacy():
		for node in Gesture.simulation_nodes(_world): node.set_process(true)
	else:
		Gesture.release_simulation(_held)
	_held = []


## True for a format 1 replay, which keeps the harness behaviour it was recorded with.
func _legacy() -> bool:
	return _format < 2


## True from format 3 on: the fixed step advances the automatic crossing gates, the parking
## manoeuvres and the crate wishes, in scene-tree order, and the hold includes them.
func _gates_advanced() -> bool:
	return _format >= 3


## The 3D view or the map through its button; format 2 holds the 2D simulation while the view is prepared.
func _view(action: int, touch := false) -> int:
	return await Gesture.view(self, _world, action, touch, not _legacy(), _gates_advanced())


## The behaviour format of a parsed replay, or -1 for a file that is not a live-play replay or names a
## format this harness does not know. JSON reads numbers as floats.
static func _replay_format(parsed) -> int:
	if not parsed is Dictionary or parsed.get("schema") != 1 or not parsed.get("steps") is Array: return -1
	var value = parsed.get("format", 1)
	if not (value is int or value is float) or float(value) != floorf(float(value)): return -1
	var format := int(value)
	return format if format >= 1 and format <= REPLAY_FORMAT else -1


## A new empty world for a seed or a reload. Its layout frames run with the engine time standing still: the empty
## world's clocks (wishes, parking, traffic, invitations) keep running in them and would otherwise start the run
## with as much wall time as the frames took, which a replay on a busier or calmer CPU does not repeat.
func _fresh_world():
	if _legacy(): return await Support.fresh_world(self, null, true, true)
	var time := Gesture.freeze_time()
	var world = await Support.fresh_world(self, null, true, true)
	Gesture.restore_time(time)
	return world


func _release(world) -> void:
	# The old world stops before any wait: no new sounds may start while the audio thread releases the
	# stopped voices, and its simulation may not move on while the next world already lives.
	if not _legacy(): Gesture.hold_simulation(world, _gates_advanced())
	world.process_mode = Node.PROCESS_MODE_DISABLED
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	# The waits take wall time while the next world already lives; its clocks must not run with them.
	await _audio_wait(0.1)
	world.queue_free()
	await Gesture.idle(self)
	# The dummy audio driver still releases playback instances asynchronously.
	await _audio_wait(0.25)


## A real-time wait for the dummy audio driver; format 1 let the engine time run in it.
func _audio_wait(seconds: float) -> void:
	if _legacy(): await create_timer(seconds).timeout
	else: await Gesture.frozen_wait(self, seconds)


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


## `animated` keeps the swing and carousel of a playground: digest version 2 includes them, while the comparisons
## of an operation (changed, undo and redo) do not, since both keep moving between actions (a figure on a seat sets
## the carousel turning) and neither is constructed geometry. A history snapshot restores the angle and speed it
## captured at the stroke, so an undo followed by a redo rewinds the carousel to that moment, like the swing.
func _geometry(animated := false) -> Dictionary:
	var data: Dictionary = Main.WorldStore.capture(_world)
	for key in DYNAMIC_KEYS: data.erase(key)
	# A garden keeps growing between actions, while a history snapshot holds its growth from the action;
	# tapping a switch is live play. Neither is constructed geometry.
	for feature in data.features:
		feature.erase("growth")
		if not animated:
			feature.erase("swing")
			feature.erase("carousel")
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
	if int(_trace.get("digest_version", 1)) >= 2: rows.append(JSON.stringify(_geometry(true), "", true).md5_text())
	return JSON.stringify(rows).md5_text()


func _record(op: Dictionary, changed: bool, elapsed_ms: float) -> void:
	var category: String = str(op.get("label", op.op)) if op.op in ["rail_feature", "rail_vehicle", "water_draw", "landscape", "road_place", "animal"] else op.op
	if not _report.coverage.has(category): _report.coverage[category] = {"attempts": 0, "changed": 0, "unchanged": 0, "rejected": 0, "cancelled": 0, "max_ms": 0.0}
	var entry: Dictionary = _report.coverage[category]
	entry.attempts += 1
	entry["changed" if changed else "unchanged"] += 1
	# A drawing the child cancelled is not a refusal. A refusal is a drawn stroke that the game rejected without a
	# change; settings and views (music, views, pauses, saves) have no stroke and are judged by their own checks,
	# and a tap that stops a vehicle changes its state, not the constructed geometry, so it is not a refusal either.
	if str(op.get("cancel", "")) != "": entry["cancelled"] = int(entry.get("cancelled", 0)) + 1
	elif not changed and op.has("points") and op.op not in ["toggle_vehicle", "snowman_tap"]: entry["rejected"] = int(entry.get("rejected", 0)) + 1
	entry.max_ms = maxf(entry.max_ms, elapsed_ms)
	var key := _aid_key()
	var combo: Dictionary = _report.aid_combinations.get(key, {"attempts": 0, "changed": 0})
	combo.attempts += 1
	if changed: combo.changed += 1
	_report.aid_combinations[key] = combo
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
	# A placement probe is freed before it enters the tree. It must not allocate a sound
	# player that free() cannot release (the leak seen at exit).
	var probe := Main.Snowman.new()
	_expect(probe._sound == null, "A rail feature prototype allocates no sound player before entering the tree")
	probe.free()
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
		for car in [follower, leader]: saved.append([car.edge, car.direction, car.progress, car.stopped, car.turn, car.position, car.rotation, car.turn_curve, car.wait_seconds])
		var owners: Dictionary = _world._traffic._owners.duplicate()
		var edge_length: float = edges[0].length
		edges[0].length = 50.0
		follower.edge = 0
		follower.direction = 1
		follower.progress = 0.0
		follower.turn = {}
		# The watch joins only cars that have waited a moment.
		follower.wait_seconds = Watch.HELD_AFTER + 1.0
		var heading := Vector2.from_angle(follower.rotation)
		leader.edge = 0
		leader.direction = 1
		leader.progress = 35.0
		leader.position = follower.position + heading * 35.0
		leader.rotation = follower.rotation
		leader.stopped = true
		leader.turn = {}
		var queue_watch := Watch.new()
		_expect(queue_watch._queued_behind_stopped(_world, follower), "A close queue unable to pass a stopped car is not a deadlock")
		# The traffic follows a turning car only while it owns the node ahead early in its turn, by its place.
		leader.turn = {"distance": 1.0}
		leader.turn_curve = RoadCar.curve_from(PackedVector2Array([leader.position, leader.position + heading * 30.0, leader.position + heading * 60.0, leader.position + heading * 90.0]))
		_world._traffic._owners[edges[0].to] = leader
		_expect(queue_watch._queued_behind_stopped(_world, follower), "A car stopped during a turn can block a close queue")
		_world._traffic._owners.erase(edges[0].to)
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A turning car that does not own the node ahead does not hold a queue")
		_world._traffic._owners[edges[0].to] = leader
		leader.turn.distance = Watch.OWNER_FOLLOW + 1.0
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A car stopped far into its turn does not hold a queue")
		leader.position = follower.position + heading * 35.0
		leader.turn = {}
		leader.stopped = false
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A queue without a stopped leader remains watched")
		leader.stopped = true
		follower.wait_seconds = Watch.HELD_AFTER * 0.5
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A car that has only just stopped is not judged yet")
		follower.wait_seconds = Watch.HELD_AFTER + 1.0
		leader.progress = 500.0
		leader.position = follower.position + heading * 500.0
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A distant stopped car does not excuse a stall")
		# Two cars on one terminal curve: the follower's next step meets the stopped car ahead.
		var origin: Vector2 = follower.position
		var points := PackedVector2Array([origin, origin + heading * 30.0, origin + heading * 60.0, origin + heading * 90.0])
		var curve: Curve2D = RoadCar.curve_from(points)
		follower.turn = {"terminal": true, "road": 0, "direction": -1, "points": points, "distance": 10.0}
		follower.turn_curve = curve
		follower.position = curve.sample_baked(10.0)
		leader.turn = follower.turn.duplicate(true)
		leader.turn.distance = 32.0
		leader.turn_curve = curve
		leader.position = curve.sample_baked(32.0)
		_expect(queue_watch._queued_behind_stopped(_world, follower), "A stopped car ahead on the same terminal curve blocks its follower")
		var turn_watch := Watch.new()
		_expect(turn_watch._stall(follower, follower.get_instance_id(), not queue_watch._queued_behind_stopped(_world, follower), 41.0).is_empty(), "A queue behind a stopped car does not report a stall")
		var flicker_watch := Watch.new()
		flicker_watch._stall(follower, follower.get_instance_id(), true, 30.0)
		flicker_watch._stall(follower, follower.get_instance_id(), true, 1.0, true)
		_expect(_has(flicker_watch._stall(follower, follower.get_instance_id(), true, 11.0), "car_stalled"), "A moment held by a stopped car does not restart the stall count")
		leader.stopped = false
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A turning queue with no stopped leader remains watched")
		_expect(_has(turn_watch._stall(follower, follower.get_instance_id(), not queue_watch._queued_behind_stopped(_world, follower), 41.0), "car_stalled"), "A turning car without a stopped leader still reports a stall")
		leader.stopped = true
		var aside: Vector2 = heading.orthogonal() * 80.0
		leader.turn_curve = RoadCar.curve_from(PackedVector2Array([points[0] + aside, points[1] + aside, points[2] + aside, points[3] + aside]))
		leader.position = leader.turn_curve.sample_baked(32.0)
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A stopped car on a different curve does not excuse a stall")
		leader.turn_curve = curve
		leader.turn.distance = 500.0
		leader.position = origin + heading * 500.0
		_expect(not queue_watch._queued_behind_stopped(_world, follower), "A distant stopped car on a terminal curve does not excuse a stall")
		edges[0].length = edge_length
		_world._traffic._owners = owners
		for i in 2:
			var car = [follower, leader][i]
			car.edge = saved[i][0]
			car.direction = saved[i][1]
			car.progress = saved[i][2]
			car.stopped = saved[i][3]
			car.turn = saved[i][4]
			car.position = saved[i][5]
			car.rotation = saved[i][6]
			car.turn_curve = saved[i][7]
			car.wait_seconds = saved[i][8]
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
	# A walking figure is judged by progress, not by total walk time: making progress restarts its
	# no-progress time, so a long honest walk is not reported, but standing still while "walking" is.
	var walk_people: Array = _world._cargo.filter(func(item): return is_instance_valid(item) and Watch.figure(item))
	if walk_people.is_empty():
		_expect(false, "The self-test needs a figure for the walk progress check")
	else:
		var walker = walk_people[0]
		var walker_parent: Node = walker.get_parent()
		var walker_position: Vector2 = walker.position
		var walker_rotation: float = walker.rotation
		var walker_settle = walker._settle
		walker.reparent(_world._cargo_layer, false)
		walker.position = Vector2(100000.0, 100000.0)
		walker._settle = walker.create_tween()
		walker._settle.tween_property(walker, "rotation", walker_rotation + 1.0, 1000.0)
		var figure_watch := Watch.new()
		var walker_id: int = walker.get_instance_id()
		figure_watch._figure_walk(_world, walker, walker_id, 20.0)
		walker.position += Vector2(Watch.WALK_PROGRESS_PX + 10.0, 0.0)
		_expect(figure_watch._figure_walk(_world, walker, walker_id, 20.0).is_empty(), "A figure that moves on is not reported for the length of its walk")
		figure_watch._figure_walk(_world, walker, walker_id, 20.0)
		_expect(_has(figure_watch._figure_walk(_world, walker, walker_id, 16.0), "figure_walk_stuck"), "A figure that makes no progress for more than the walk limit is reported")
		walker._settle.kill()
		walker._settle = walker_settle
		walker.reparent(walker_parent, false)
		walker.position = walker_position
		walker.rotation = walker_rotation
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
	await _verify_figures_and_walks()
	_verify_stopped_car_reach()
	await _verify_aids_by_taps()
	_verify_replay_formats()
	await _verify_view_wait()
	await _verify_reload_clocks()
	# A format 1 replay keeps the behaviour it was recorded with. A restored world has no figure ready to set
	# off yet, so these checks start from a new town.
	_format = 1
	seed(101)
	_world = await Support.fresh_world(self, _world, true, true)
	_watch = Watch.new()
	await Build.build(self, _world, 101)
	_simulate(1.0)
	await _verify_view_wait()
	await _verify_reload_clocks()
	_format = REPLAY_FORMAT
	await _verify_village()
	await _verify_crossing_gate()


## The figure links and the walk counts: a freed or stray house or destination, and a figure far outside the world, are
## reported; a walk that begins and ends in a house is one arrival there, and an interrupted walk is not counted.
func _verify_figures_and_walks() -> void:
	var people: Array = _world._cargo.filter(func(item): return is_instance_valid(item) and Watch.figure(item))
	if people.is_empty():
		_expect(false, "The self-test needs a figure")
		return
	var person = people[0]
	var saved_home = person.home
	var saved_trip = person.trip_to
	var saved_position: Vector2 = person.position
	# A typed link cannot be given a freed object, so the link is set while the object lives and freed afterwards.
	var dead := Node2D.new()
	person.home = dead
	dead.free()
	_expect(_has(Watch.new().inspect(_world), "figure_home_freed"), "A figure whose house was freed is reported")
	person.home = saved_home
	var gone := Node2D.new()
	person.trip_to = gone
	gone.free()
	_expect(_has(Watch.new().inspect(_world), "figure_trip_freed"), "A figure whose destination was freed is reported")
	person.trip_to = saved_trip
	var stray := Node2D.new()
	person.home = stray
	_expect(_has(Watch.new().inspect(_world), "figure_home_gone"), "A figure whose house is no place of the world is reported")
	person.home = saved_home
	stray.free()
	person.position = Vector2(90000.0, 0.0)
	_expect(_has(Watch.new().inspect(_world), "figure_outside_world"), "A figure far outside the world is reported")
	person.position = saved_position
	var linked: Array = Watch.new().inspect(_world)
	_expect(linked.is_empty(), "After the planted links are removed the figures pass the watch", linked)
	var houses: Array = _world._features.filter(func(feature): return is_instance_valid(feature) and feature.is_house())
	var parent: Node = person.get_parent()
	var counter := Watch.new()
	if houses.is_empty():
		_expect(false, "The self-test needs a house")
		return
	person.reparent(houses[0], false)
	person.walk_goal = {"node": houses[0]}
	counter._count_walk(person, person.get_instance_id())
	person.walk_goal = {}
	counter._count_walk(person, person.get_instance_id())
	var stories: Dictionary = counter.take_stories()
	person.reparent(parent, false)
	_expect(stories.walks_started == 1 and stories.arrivals_home == 1 and stories.total_arrivals == 1, "A walk that starts and ends in a house is one arrival there", [{"code": "stories", "detail": str(stories)}])
	# The figure starts this walk on the world's own figure layer, outside every place, so the walk ends in no place.
	person.reparent(_world._cargo_layer, false)
	person.walk_goal = {"node": houses[0]}
	counter._count_walk(person, person.get_instance_id())
	person.walk_goal = {}
	counter._count_walk(person, person.get_instance_id())
	stories = counter.take_stories()
	person.reparent(parent, false)
	_expect(stories.walks_started == 1 and stories.total_arrivals == 0, "A walk that ends outside every place is not an arrival", [{"code": "stories", "detail": str(stories)}])


## A stopped car within STOPPED_CAR_REACH of a road car queues it, so the car's waiting is not a stall; a farther one is not.
func _verify_stopped_car_reach() -> void:
	var cars: Array = _world._cars.filter(func(car): return is_instance_valid(car) and car.road >= 0 and not car.stopped)
	if cars.size() < 2:
		_expect(false, "The self-test needs two active road cars")
		return
	var car = cars[0]
	var other = cars[1]
	var saved_position: Vector2 = other.position
	other.stopped = true
	other.position = car.position + Vector2(100.0, 0.0)
	_expect(Watch.new()._stopped_car_near(_world, car), "A road car within 220 px of a stopped car is queued behind it")
	other.position = car.position + Vector2(400.0, 0.0)
	_expect(not Watch.new()._stopped_car_near(_world, car), "A road car farther than 220 px from a stopped car is not excused")
	other.position = saved_position
	other.stopped = false


## The construction aids by real taps. The magnet button shows only for houses and plots, so it is set while a house
## is picked; the grid and the sidewalk aid are set while the road is picked. Each tap reads back in the aid state.
func _verify_aids_by_taps() -> void:
	await Gesture.aids(self, _world, Action.COTTAGE, {"magnet": true})
	_expect(_aids_state().magnet, "A real tap on the magnet button while a house is picked turns the magnet on", [{"code": _aid_key(), "detail": "expected magnet=1"}])
	await Gesture.aids(self, _world, Action.ROAD, {"grid": true, "magnet": true, "sidewalk": 2})
	_expect(_aid_key() == "grid=1,magnet=1,sidewalk=2", "Real taps set the grid and the two-sided sidewalk aid on the road", [{"code": _aid_key(), "detail": "expected grid=1,magnet=1,sidewalk=2"}])
	await Gesture.aids(self, _world, Action.COTTAGE, {"magnet": false})
	_expect(_aid_key() == "grid=1,magnet=0,sidewalk=2", "A second real tap on the magnet turns it off again", [{"code": _aid_key(), "detail": "expected grid=1,magnet=0,sidewalk=2"}])
	await Gesture.aids(self, _world, Action.ROAD, {"grid": false, "sidewalk": 0})
	_expect(_aid_key() == "grid=0,magnet=0,sidewalk=0", "Real taps clear the grid and the sidewalk aid", [{"code": _aid_key(), "detail": "expected grid=0,magnet=0,sidewalk=0"}])


## A replay names the harness behaviour it was recorded with; a file without it is format 1, and a format this
## harness does not know is refused rather than played back with another behaviour.
func _verify_replay_formats() -> void:
	_expect(_replay_format(JSON.parse_string('{"schema": 1, "steps": []}')) == 1, "A replay without a format reads as format 1")
	_expect(_replay_format(JSON.parse_string('{"schema": 1, "format": 1, "steps": []}')) == 1, "A format 1 replay reads as format 1")
	_expect(_replay_format(JSON.parse_string('{"schema": 1, "format": 2, "steps": []}')) == 2, "A format 2 replay reads as format 2")
	_expect(_replay_format(JSON.parse_string('{"schema": 1, "format": 3, "steps": []}')) == 3, "A format 3 replay reads as format 3")
	var refused: Array = ['{"schema": 1, "format": 4, "steps": []}', '{"schema": 1, "format": 1.5, "steps": []}', '{"schema": 1, "format": "2", "steps": []}', '{"schema": 2, "steps": []}', '{"schema": 1}']
	_expect(refused.all(func(text): return _replay_format(JSON.parse_string(text)) == -1), "Unknown replay formats and schemas are refused")


## `count` figures that can set off now, made ready at once: their patience is spent and they queue to walk. The
## walks send off one queued figure per engine frame. Returns them, or nothing when the world has too few.
func _ready_figures(count: int) -> Array:
	var walks = _world._walks
	var ready: Array = []
	for item in _world._cargo:
		if is_instance_valid(item) and Watch.figure(item) and walks._can_start(item): ready.append(item)
	if ready.size() < count:
		_expect(false, "The format %d self-test needs %d figures that can set off (%d)" % [_format, count, ready.size()])
		return []
	ready = ready.slice(0, count)
	for item in ready:
		walks._waiting[item.get_instance_id()] = 99.0
		walks._retry.erase(item.get_instance_id())
	walks._ready_to_walk = ready.duplicate()
	return ready


## The 3D view is built in time slices, so its preparation takes as many frames as the CPU needs (8 to 11 were
## seen for one village). In format 2 the 2D world must not feel them: figures that are ready to set off, one per
## engine frame, are still waiting when the preparation ends, and only the settling frame after it sends one off.
## Format 1 keeps its recorded behaviour: the world runs in those frames and sends off one figure in each.
func _verify_view_wait() -> void:
	var walks = _world._walks
	var ready: Array = _ready_figures(3 if not _legacy() else 2)
	if ready.is_empty(): return
	var frames: int = await _view(Action.VIEW_3D)
	var gone: int = ready.filter(func(item): return item not in walks._ready_to_walk).size()
	if _legacy():
		_expect(_world.in_3d() and frames >= 2 and gone >= 2, "Format 1: the 3D preparation (%d frames) runs the 2D world as recorded, yet sent off only %d of the waiting figures" % [frames, gone])
	else:
		_expect(_world.in_3d() and frames >= 2 and gone == 1, "The 3D preparation (%d frames) sent off %d of the waiting figures, not only the one of its settling frame" % [frames, gone])
	await _view(Action.VIEW_MAP)
	_expect(not _world.in_3d(), "The map button returns from the 3D view in the format %d self-test" % _format)
	walks._ready_to_walk.clear()


## A save and reload replaces the world while the dummy audio driver releases the old one. Those waits take wall time.
## In format 2 the old world stands still from the capture until it is freed (its queued figures are all still
## waiting), and the restored world starts its clocks (not part of world.json) from zero, not from that time.
## Format 1 keeps its recorded behaviour: the old world runs during the new world's layout frames.
func _verify_reload_clocks() -> void:
	var old = _world
	var walks = old._walks
	var ready: Array = _ready_figures(2 if not _legacy() else 1)
	var queued: int = walks._ready_to_walk.size()
	var left := {"count": -1}
	old.tree_exiting.connect(func(): left.count = walks._ready_to_walk.size(), CONNECT_ONE_SHOT)
	var issues: Array = await _save_reload()
	_expect(issues.is_empty(), "A save and reload in the format %d self-test keeps the world" % _format, issues)
	if ready.is_empty(): return
	if _legacy():
		_expect(left.count >= 0 and left.count < queued, "Format 1: the old world runs while the new one is laid out, as recorded, yet kept %d of %d queued figures" % [left.count, queued])
		return
	_expect(left.count == queued, "The old world moved on while it was released: %d of %d queued figures were left" % [left.count, queued])
	var clocks := {"wishes": _world._wish_clock, "parking": _world._parking._clock, "traffic": _world._traffic._sim_time, "takers": _world._takers._clock, "invitations": _world._invitations._clock}
	_expect(clocks.values().all(func(value): return is_zero_approx(value)), "The restored world's clocks ran with the wall time of the reload: %s" % str(clocks))


## The Village fixture passes the structural audit and the live checks, and its footbridge and station stand.
func _verify_village() -> void:
	seed(101)
	_world = await Support.fresh_world(self, _world, true, true)
	_world.set_calendar_month(CALENDAR_MONTH)
	_watch = Watch.new()
	var built: Dictionary = await Village.build(self, _world, 101)
	_simulate(1.0)
	var structure: Array = Audit.inspect(_world, true)
	_expect(structure.is_empty(), "A built village passes the structural audit", structure)
	var live: Array = _watch.inspect(_world)
	live.append_array(Watch.new().tick(_world, 0.0))
	_expect(live.is_empty(), "A built village passes the live checks", live)
	_expect(built.footbridges >= 1 and built.stations >= 1 and built.gardens >= 1, "The village has a footbridge, a station and a garden")


## Format 3 advances the automatic crossing gates in the fixed step: on the waterside fixture the
## barrier must come down while the train stands over the forest crossing and open again once it
## has left. (Formats 1 and 2 never advanced it in `_simulate`; the barrier stayed at 0.0 there.)
func _verify_crossing_gate() -> void:
	seed(101)
	_world = await Support.fresh_world(self, _world, true, true)
	_world.set_calendar_month(CALENDAR_MONTH)
	_watch = Watch.new()
	seed(101)
	_world._reset_world(true, "waterside")
	var crossing: Dictionary = {}
	var train = null
	for candidate in _world._roads.rail_crossings:
		if not _world._roads.rough_at(candidate.position): continue
		for item in _world._trains:
			if is_instance_valid(item) and item.track == candidate.track and _train_spans(item, candidate):
				crossing = candidate
				train = item
				break
		if not crossing.is_empty(): break
	if crossing.is_empty():
		_expect(false, "The gate self-test needs a train standing over the waterside forest crossing")
		return
	var feature = crossing.feature
	# Format 3 steps the gates, the parking manoeuvres and the crate wishes, in scene-tree
	# order; format 2 has none of them. The order is read from the running tree, not assumed.
	var nodes := _step_nodes()
	var flat: Array = [_world]
	flat.append_array(_world.find_children("*", "Node", true, false))
	var tree_index := {}
	for i in flat.size(): tree_index[flat[i]] = i
	var ordered := true
	var last := -1
	for node in nodes:
		if not (node in tree_index): ordered = false
		elif int(tree_index[node]) < last: ordered = false
		else: last = int(tree_index[node])
	_expect(ordered, "Format 3 steps its nodes in scene-tree (production) order")
	_expect(feature in nodes and _world._parking in nodes and _world._crate_wishes in nodes, "Format 3 steps the crossing gates, the parking manoeuvres and the crate wishes")
	var saved_format := _format
	_format = 2
	var legacy_nodes := _step_nodes()
	_format = saved_format
	_expect(not (feature in legacy_nodes) and not (_world._parking in legacy_nodes), "Format 2 steps neither the gates nor the parking manoeuvres, as recorded")
	# The hold includes them from format 3 on, and restarts only the nodes that were
	# processing: the gate under test is actively processing throughout (so a hold that
	# forgot the gates fails here), and a second gate stopped by hand beforehand is the
	# control that must stay stopped after the release.
	var idle_gate = null
	for node in _world._roads._crossing_nodes:
		if is_instance_valid(node) and node != feature:
			idle_gate = node
			break
	_expect(idle_gate != null, "The gate self-test needs a second crossing gate for the hold control")
	if idle_gate != null: idle_gate.set_process(false)
	var held_now: Array = Gesture.hold_simulation(_world, true)
	_expect(held_now.has(feature) and not feature.is_processing(), "The format 3 hold stops an actively processing gate")
	_expect(held_now.has(_world._parking) and not _world._parking.is_processing(), "The format 3 hold stops the parking manoeuvres that were processing")
	var barrier_held: float = feature.barrier
	await process_frame
	_expect(is_equal_approx(feature.barrier, barrier_held), "A held gate does not move on an engine frame")
	Gesture.release_simulation(held_now)
	_expect(feature.is_processing() and _world._parking.is_processing(), "Releasing the hold restarts the gates and parking that were processing")
	if idle_gate != null:
		_expect(not idle_gate.is_processing() and not held_now.has(idle_gate), "Releasing the hold does not restart a gate that was idle")
		idle_gate.set_process(true)
	var saw_down := false
	var saw_open := false
	# The car held by this very gate is picked up while the gate is down: its limit (vehicles
	# excluded, so only the gate closure counts) is 0, and forcing this gate open frees it.
	# By the time the train has left, such a car may already have gone.
	var watch_car = null
	var waited := 0.0
	while waited < 300.0 and watch_car == null:
		_simulate(0.25)
		waited += 0.25
		if feature.barrier > 0.9: saw_down = true
		for car in _world._cars:
			if not is_instance_valid(car): continue
			if _world._traffic._crossing_limit(car, INF, false) != 0.0: continue
			var was_approaching: bool = feature.approaching
			var was_barrier: float = feature.barrier
			feature.approaching = false
			feature.barrier = 0.0
			var freed_here: bool = _world._traffic._crossing_limit(car, INF, false) != 0.0
			feature.approaching = was_approaching
			feature.barrier = was_barrier
			if freed_here:
				watch_car = car
				break
	_expect(saw_down, "The automatic gate barrier comes down in the fixed step while the train is over the crossing")
	# Opening, one step at a time: the barrier moves by at most one update per step (a second
	# update would move it twice as far), and traffic reads the barrier of the step it starts
	# in — a car held at the line does not move on the step whose gate update takes the
	# barrier to opening, only on the next (production order: traffic before the gates).
	_expect(watch_car != null, "The gate self-test needs a car held at this crossing's line")
	var one_update := true
	var read_old_barrier := watch_car != null
	var moved_after_open := false
	var steps := 0
	while steps < 600 and not moved_after_open:
		var barrier_before: float = feature.barrier
		var approaching_before: bool = feature.approaching
		var pos_before: Vector2 = watch_car.position if watch_car != null and is_instance_valid(watch_car) else Vector2.INF
		_simulate(STEP)
		steps += 1
		var moved_down: float = barrier_before - feature.barrier
		if not feature.approaching and barrier_before < 1.0 and moved_down > 2.5 * STEP + 0.001: one_update = false
		if watch_car != null and is_instance_valid(watch_car):
			if barrier_before > 0.01 and watch_car.position != pos_before: read_old_barrier = false
			if barrier_before <= 0.01 and not approaching_before and watch_car.position != pos_before: moved_after_open = true
		if not feature.approaching and feature.barrier < 0.05: saw_open = true
	_expect(saw_open, "The automatic gate opens in the fixed step after the train has left the crossing")
	_expect(one_update, "The gate barrier moves by one update per fixed step, never two")
	_expect(read_old_barrier and moved_after_open, "Traffic reads the barrier from before the gate update of its step, and the held car moves once it is open")


func _expect(ok: bool, label: String, issues: Array = []) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("SELF-TEST FAILED ", label)
		for issue in issues: print("  reported: ", issue.code, " - ", issue.detail)


func _has(issues: Array, code: String) -> bool:
	return issues.any(func(issue): return issue.code == code)


func _finite_transform(transform: Transform3D) -> bool:
	var basis := transform.basis
	return is_finite(transform.origin.x) and is_finite(transform.origin.y) and is_finite(transform.origin.z) and is_finite(basis.x.x) and is_finite(basis.x.y) and is_finite(basis.x.z) and is_finite(basis.y.x) and is_finite(basis.y.y) and is_finite(basis.y.z) and is_finite(basis.z.x) and is_finite(basis.z.y) and is_finite(basis.z.z)
