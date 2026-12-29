extends SceneTree
const Comparison := preload("res://experiments/view3d/comparison.gd")
const DriveBench := preload("res://experiments/view3d/drive_tracks_bench.gd")
const TrainSignalsBench := preload("res://experiments/view3d/train_signals_bench.gd")
const Store := preload("res://scripts/world_store.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const PerfFixes := preload("res://experiments/view3d/perf_fixes.gd")

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var comparison = Comparison.new()
	var requested_profiles: Array[String] = []
	var fixed_step := false
	var arguments := OS.get_cmdline_user_args()
	if arguments.has("--drive-preset"):
		comparison.free()
		comparison = DriveBench.new()
	if arguments.has("--train-signals"):
		comparison.free()
		comparison = TrainSignalsBench.new()
	# Character Art III A/B display mode (display only; C reference, D production).
	if not PersonLookAssign.apply_cli(arguments):
		push_error("Unknown --character-variant; use C or D")
		comparison.free()
		quit(1)
		return
	for argument_index in arguments.size():
		var arg: String = arguments[argument_index]
		if arg == "--fixed-step": fixed_step = true
		if arg.begins_with("--fixture="): comparison.fixture = arg.trim_prefix("--fixture=")
		if arg == "--animal-crowd": comparison.character_art_animals = true
		if arg.begins_with("--world="):
			var stored := Store.load_world(arg.trim_prefix("--world="))
			if stored.status != "loaded":
				push_error("Unable to load the supplied world: " + stored.status)
				comparison.free()
				quit(1)
				return
			comparison.supplied_world = stored.data
		if arg == "--close-tune":
			requested_profiles.append("close_tune")
			comparison.profile = ""
			comparison.profile_label = "close_tune"
			comparison.close_tune_cases = true
			comparison.hlod_groves = true
			comparison.game_ui = true
		if arg == "--scene-breakdown":
			requested_profiles.append("scene_breakdown")
			comparison.profile = ""
			comparison.profile_label = "scene_breakdown"
			comparison.scene_breakdown_cases = true
			comparison.hlod_groves = true
			comparison.game_ui = true
		if arg.begins_with("--capture="): comparison.close_tune_capture = arg.trim_prefix("--capture=")
		if arg in ["--render-cost", "--render-cost-trees"]:
			requested_profiles.append("render_cost")
			comparison.profile = "tablet"
			comparison.profile_label = "render_cost"
			comparison.camera_cases = true
			comparison.render_cost_cases = true
			comparison.tree_kinds_only = arg == "--render-cost-trees"
			comparison.game_ui = true
		if arg == "--gpu-cost":
			requested_profiles.append("gpu_cost")
			comparison.profile = "tablet"
			comparison.profile_label = "gpu_cost"
			comparison.camera_cases = true
			comparison.render_cost_cases = true
			comparison.gpu_cost_cases = true
			comparison.game_ui = true
		if arg == "--camera":
			requested_profiles.append("camera")
			comparison.profile = "tablet"
			comparison.profile_label = "camera"
			comparison.camera_cases = true
			comparison.game_ui = true
		if arg in ["--cpu-cost", "--profile=cpu_cost"] or (arg == "--profile" and argument_index + 1 < arguments.size() and arguments[argument_index + 1] == "cpu_cost"):
			requested_profiles.append("cpu_cost")
			comparison.profile = "tablet"
			comparison.profile_label = "cpu_cost"
			comparison.camera_cases = true
			comparison.cpu_cost_cases = true
			comparison.game_ui = true
		if arg == "--models":
			requested_profiles.append("models")
			comparison.profile = "tablet"
			comparison.profile_label = "models"
			comparison.model_cases = true
			comparison.game_ui = true
		if arg == "--model-lod":
			requested_profiles.append("model_lod")
			comparison.profile = "tablet"
			comparison.profile_label = "model_lod"
			comparison.model_cases = true
			comparison.model_lod_cases = true
			comparison.game_ui = true
		if arg == "--model-lod-tune":
			requested_profiles.append("model_lod_tune")
			comparison.profile = "tablet"
			comparison.profile_label = "model_lod_tune"
			comparison.model_cases = true
			comparison.model_lod_cases = true
			comparison.model_lod_focus = true
			comparison.game_ui = true
		if arg == "--gameplay":
			requested_profiles.append("gameplay")
			comparison.profile = ""
			comparison.profile_label = "gameplay"
			comparison.game_ui = true
		if arg == "--preset-build":
			requested_profiles.append("preset_build")
			comparison.profile = ""
			comparison.profile_label = "preset_build"
			comparison.game_ui = true
		if arg == "--drive-preset":
			requested_profiles.append("drive_preset")
			comparison.profile = ""
			comparison.profile_label = "drive_preset"
			comparison.game_ui = true
		if arg == "--train-signals":
			requested_profiles.append("train_signals")
			comparison.profile = ""
			comparison.profile_label = "train_signals"
			comparison.game_ui = true
		if arg.begins_with("--scenario="):
			var scenario_name: String = arg.trim_prefix("--scenario=").to_upper()
			if scenario_name not in ["S1", "S2", "S3", "S4", "S5"]:
				push_error("Unknown --scenario; use S1, S2, S3, S4 or S5")
				comparison.free()
				quit(1)
				return
			requested_profiles.append("gameplay_" + scenario_name.to_lower())
			comparison.profile = ""
			comparison.profile_label = "gameplay_" + scenario_name.to_lower()
			comparison.scenario = scenario_name
			comparison.game_ui = true
			comparison.measure_seconds = 8.0
		if arg == "--gameplay-smoke":
			requested_profiles.append("gameplay_smoke")
			comparison.profile = ""
			comparison.profile_label = "gameplay_smoke"
			comparison.game_ui = true
			comparison.measure_seconds = 10.0
		if arg == "--people-only":
			# Character Art III PC A/B: the gameplay views with people plus the
			# full-platform crowd; CPU/GPU and vertex-data diagnostics are included.
			requested_profiles.append("people_only")
			comparison.profile = ""
			comparison.profile_label = "gameplay"
			comparison.game_ui = true
			comparison.people_only = true
			comparison.people_diagnostic = true
		if arg == "--include-crowd": comparison.include_crowd = true
		if arg == "--script-diag": comparison.script_diag = true
		if arg == "--switch-diag": comparison.switch_diag = true
		if arg in ["--gameplay-boat-live", "--gameplay-boat-view", "--gameplay-piers", "--gameplay-boat-streams", "--gameplay-garden", "--gameplay-playground"]:
			requested_profiles.append(arg.trim_prefix("--"))
			comparison.profile = ""
			comparison.profile_label = arg.trim_prefix("--").replace("-", "_")
			comparison.game_ui = true
			if arg == "--gameplay-boat-streams":
				comparison.stream_boat_cases = true
				comparison.measure_seconds = 8.0
			elif arg in ["--gameplay-garden", "--gameplay-playground"]:
				comparison.measure_seconds = 12.0
			else:
				comparison.live_boat_cases = true
				comparison.live_boat_views = arg != "--gameplay-boat-live"
				comparison.measure_seconds = 4.0 if arg == "--gameplay-boat-view" else 12.0
		if arg == "--post3d-diag":
			comparison.post3d_diag = true
		if arg == "--hitch-gameplay":
			requested_profiles.append("hitch_gameplay")
			comparison.profile = ""
			comparison.profile_label = "hitch_gameplay"
			comparison.hitch_gameplay_cases = true
			comparison.game_ui = true
		if arg == "--hitch-no-probes": comparison.hitch_no_probes = true
		if arg == "--hitch-traffic-off": comparison.hitch_traffic_paused = true
		if arg.begins_with("--hitch-shadows="):
			var shadow_value: String = arg.trim_prefix("--hitch-shadows=").to_lower()
			if shadow_value not in ["off", "on"]:
				push_error("Unknown --hitch-shadows; use off or on")
				comparison.free()
				quit(1)
				return
			comparison.hitch_shadows = 1 if shadow_value == "on" else 0
		if arg.begins_with("--hitch-walk-limit="): comparison.hitch_walk_limit = int(arg.trim_prefix("--hitch-walk-limit="))
		if arg.begins_with("--hitch-viewport-scale="): comparison.hitch_viewport_scale = clampf(float(arg.trim_prefix("--hitch-viewport-scale=")), 0.25, 1.0)
		if arg.begins_with("--hitch-threshold="):
			comparison.hitch_threshold = clampf(float(arg.trim_prefix("--hitch-threshold=")), 1.0, 1000.0)
			comparison.hitch_minor_threshold = comparison.hitch_threshold
		if arg.begins_with("--hitch-minor-threshold="): comparison.hitch_minor_threshold = clampf(float(arg.trim_prefix("--hitch-minor-threshold=")), 1.0, 1000.0)
		if arg.begins_with("--hitch-seconds="): comparison.hitch_seconds = clampf(float(arg.trim_prefix("--hitch-seconds=")), 1.0, 600.0)
		if arg.begins_with("--hitch-views="): comparison.hitch_gameplay_views = Array(PackedStringArray(arg.trim_prefix("--hitch-views=").split(",", false)))
		if arg.begins_with("--hitch-dir="): comparison.hitch_output_dir = arg.trim_prefix("--hitch-dir=")
		if arg.begins_with("--sky-bench-phase="):
			var sky_phase_value: String = arg.trim_prefix("--sky-bench-phase=").to_lower()
			if sky_phase_value not in ["day", "evening", "night"]:
				push_error("Unknown --sky-bench-phase; use day, evening or night")
				comparison.free()
				quit(1)
				return
			comparison.sky_bench_phase = sky_phase_value
		if arg.begins_with("--sky-bench-mode="):
			var sky_mode_value: String = arg.trim_prefix("--sky-bench-mode=").to_lower()
			if sky_mode_value not in ["classic", "astronomical"]:
				push_error("Unknown --sky-bench-mode; use classic or astronomical")
				comparison.free()
				quit(1)
				return
			comparison.sky_bench_mode = sky_mode_value
		if arg.begins_with("--sky-bench-renderer="):
			var sky_renderer_value: String = arg.trim_prefix("--sky-bench-renderer=").to_lower()
			if sky_renderer_value not in ["auto", "shader", "standard"]:
				push_error("Unknown --sky-bench-renderer; use auto, shader or standard")
				comparison.free()
				quit(1)
				return
			comparison.sky_bench_renderer = sky_renderer_value
		if arg.begins_with("--sky-bench-datetime="):
			comparison.sky_bench_datetime = arg.trim_prefix("--sky-bench-datetime=")
		if arg.begins_with("--sky-bench-milky-way="):
			var milky_way_value: String = arg.trim_prefix("--sky-bench-milky-way=").to_lower()
			if milky_way_value not in ["on", "off"]:
				push_error("Unknown --sky-bench-milky-way; use on or off")
				comparison.free()
				quit(1)
				return
			comparison.sky_bench_milky_way = milky_way_value
		if arg.begins_with("--sky-bench-planets="):
			var planets_value: String = arg.trim_prefix("--sky-bench-planets=").to_lower()
			if planets_value not in ["on", "off"]:
				push_error("Unknown --sky-bench-planets; use on or off")
				comparison.free()
				quit(1)
				return
			comparison.sky_bench_planets = planets_value
		if arg.begins_with("--sky-bench-voice="):
			var voice_value: String = arg.trim_prefix("--sky-bench-voice=").to_lower()
			if voice_value not in ["on", "off"]:
				push_error("Unknown --sky-bench-voice; use on or off")
				comparison.free()
				quit(1)
				return
			comparison.sky_bench_voice = voice_value
		if arg.begins_with("--sky-explorer-scenario="):
			var explorer_scenario_value: String = arg.trim_prefix("--sky-explorer-scenario=").to_lower()
			if explorer_scenario_value not in ["lines", "leo", "all_art", "lookaround", "reselect", "telescope_moon", "telescope_jupiter", "telescope_saturn_detail", "atlas_markers_off", "atlas_markers_symbols", "atlas_markers_names", "atlas_open", "atlas_glide", "atlas_telescope", "atlas_telescope_true", "atlas_telescope_uranus", "atlas_telescope_neptune_true", "telescope_free", "balloon_night", "balloon_flight", "sun_day", "solar_filter", "solar_eclipse", "balloon_return"]:
				push_error("Unknown --sky-explorer-scenario: " + explorer_scenario_value)
				comparison.free()
				quit(1)
				return
			comparison.sky_explorer_scenario = explorer_scenario_value
		if arg.begins_with("--steady-from="): comparison.steady_from = clampf(float(arg.trim_prefix("--steady-from=")), 0.0, 600.0)
		if arg.begins_with("--perf-fixes=") and not PerfFixes.apply(arg.trim_prefix("--perf-fixes=")):
			push_error("Unknown --perf-fixes: " + arg)
			comparison.free()
			quit(1)
			return
		if arg.begins_with("--render-scale="): comparison.render_scale = clampf(float(arg.trim_prefix("--render-scale=")), 0.25, 1.0)
		if arg.begins_with("--frame-guard="):
			var guard_value: String = arg.trim_prefix("--frame-guard=").to_lower()
			if guard_value not in ["on", "off"]:
				push_error("Unknown --frame-guard; use on or off")
				comparison.free()
				quit(1)
				return
			comparison.frame_guard_disabled = guard_value == "off"
		if arg.begins_with("--people-views="): comparison.people_views = PackedStringArray(arg.trim_prefix("--people-views=").split(",", false))
		if arg.begins_with("--seconds="): comparison.measure_seconds = float(arg.trim_prefix("--seconds="))
		if arg.begins_with("--fixed-factor="): comparison.fixed_render_factor = float(arg.trim_prefix("--fixed-factor="))
		if arg == "--uncapped": comparison.uncapped_frames = true
	if OS.get_environment("BENCH_SCRIPT_DIAG") == "1": comparison.script_diag = true
	if OS.get_environment("BENCH_POST3D_DIAG") == "1": comparison.post3d_diag = true
	if comparison.post3d_diag and requested_profiles.is_empty():
		requested_profiles.append("post3d_diag")
		comparison.profile = ""
		comparison.profile_label = "post3d_diag"
		comparison.game_ui = true
	var unique_profiles: Array[String] = []
	for name in requested_profiles:
		if name not in unique_profiles: unique_profiles.append(name)
	if comparison.hitch_gameplay_cases:
		comparison.measure_seconds = comparison.hitch_seconds
		if comparison.hitch_gameplay_views.is_empty():
			push_error("--hitch-gameplay needs at least one of --hitch-views=near,cab")
			comparison.free()
			quit(1)
			return
	elif comparison.hitch_shadows >= 0 or comparison.hitch_walk_limit >= 0 or comparison.hitch_traffic_paused or comparison.hitch_viewport_scale < 0.999:
		push_error("--hitch-shadows/--hitch-walk-limit/--hitch-traffic-off/--hitch-viewport-scale require --hitch-gameplay")
		comparison.free()
		quit(1)
		return
	elif comparison.hitch_no_probes:
		push_error("--hitch-no-probes requires --hitch-gameplay")
		comparison.free()
		quit(1)
		return
	elif not comparison.sky_bench_phase.is_empty() or not comparison.sky_bench_mode.is_empty() or not comparison.sky_bench_renderer.is_empty() or not comparison.sky_bench_milky_way.is_empty() or not comparison.sky_bench_planets.is_empty() or not comparison.sky_explorer_scenario.is_empty():
		push_error("--sky-bench-phase/--sky-bench-mode/--sky-bench-renderer/--sky-bench-milky-way/--sky-bench-planets/--sky-explorer-scenario require --hitch-gameplay")
		comparison.free()
		quit(1)
		return
	if unique_profiles.size() > 1:
		push_error("Choose only one comparison profile: " + ", ".join(unique_profiles))
		comparison.free()
		quit(1)
		return
	if fixed_step and (unique_profiles.has("close_tune") or unique_profiles.has("cpu_cost") or unique_profiles.has("hitch_gameplay")):
		push_error("--close-tune, --cpu-cost and --hitch-gameplay measure real time and cannot be combined with --fixed-step")
		comparison.free()
		quit(1)
		return
	if fixed_step: comparison.clock = "fixed"
	root.add_child(comparison)
	var report := await comparison.run()
	if report.is_empty():
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			file.store_string(JSON.stringify(report, "\t"))
	comparison.queue_free()
	print("PC frame comparison complete")
	quit()
