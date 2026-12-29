extends Node
## Same saved starting state, fresh simulation for each view. Real renderer only.
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Store := preload("res://scripts/world_store.gd")
const ModelCost := preload("res://experiments/view3d/model_cost.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const PerfFixes := preload("res://experiments/view3d/perf_fixes.gd")
const HitchRecorder := preload("res://experiments/view3d/hitch_recorder.gd")
const ModelLOD := preload("res://scripts/view3d/model_lod.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const Railside := preload("res://scripts/railside.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const Boat := preload("res://scripts/boat.gd")
const BoatPreview := preload("res://experiments/view3d/boats_preview.gd")
const StreamBoatFixture := preload("res://experiments/view3d/stream_boat_fixture.gd")
const SmokeVariants := preload("res://scripts/smoke_variants.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const AnimalPrewarm := preload("res://experiments/view3d/animal_prewarm.gd")
const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")
const WorldPresets := preload("res://scripts/world_presets/world_presets.gd")
## The finished worlds as benchmark fixtures (seed 1, see fixtures.gd).
const PRESET_FIXTURES := ["village", "town", "waterside"]

@onready var root: Window = get_tree().root
var profile := "original"
var profile_label := ""
var fixture := "demo"
var frames := 180
var warmup := 60
var clock := "realtime"
var warmup_seconds := 2.0
## A reduced gameplay view set for the Character Art III A/B (request key
## `people_only`): only views where people are visible, plus the crowd view.
var people_only := false
## CPU/GPU split, probe timings and vertex-data census for the people-only A/B.
var people_diagnostic := false
## Per-script CPU/draw/queue_redraw diagnostics and viewport CPU/GPU split (separate from smoothness runs).
var script_diag := false
## Dedicated 2D <-> 3D switch latency probe (separate from steady-state frame runs).
var switch_diag := false
## Include the platform crowd and 2D crowd views inside the full gameplay profile.
var include_crowd := false
## Optional subset of the people-only views (request `people_views`, PC
## `--people-views=`), e.g. only "crowd" for the quick mobile variant set.
var people_views: PackedStringArray = []
## Diagnostic 3D render scale (request `render_scale`, PC `--render-scale=`); 1 = full
## resolution. Separates fill and overdraw cost from per-vertex cost.
var render_scale := 1.0
## People diagnostic: 2D draws per script during the measured window (`draw` signals
## of the world's Node2D items), to see what still redraws while 3D is shown.
var _draw_census: Dictionary = {}
var _draw_census_hooks: Array = []
var measure_seconds := 8.0
## Optional steady window: when > 0, the case report also gets `steady` for frames
## at or after this many seconds. Off by default, so the method revision and the
## normal output stay comparable.
var steady_from := 0.0
## V-C season overrides from the benchmark request (`vc_season`, `vc_christmas`
## as "0"/"1"); empty keeps the S5 defaults (winter with Christmas).
var vc_season_override := ""
var vc_christmas_override := ""
var _pre_draw_usec := 0
## Longest frame of the last spawn, when the 3D world and its people are built;
## the case report pairs it with the preparation time so a cold-cache hitch is not hidden.
var _spawn_worst_ms := 0.0
## Subtractive frame profile: each extra case stops processing of every node
## using one script, so the drop in update time is that script's cost.
var breakdown := false
var character_art_animals := false
var environment_cases := false
## Real budget in fog, followed by clear weather to observe resolution recovery.
var fog_guard_cases := false
var fog_recovery_only := false
var game_ui := false
## A real boat of the game (Boat + WorldView.read_boats) in the shared world:
## the reference, a sailing boat without and with the wake, and the reference
## again. `live_boat_views` adds the 2D, winter, evening, shore and zoom cases
## used for real screenshots.
var live_boat_cases := false
var live_boat_views := false
var stream_boat_cases := false
var camera_cases := false
## Diagnostic A/B of what the picture costs: each case hides ONE group of
## objects of the same world and camera (lamps have the separate "lamps" profile:
## the benchmark worlds contain none). Hiding only locates a cost; it is
## never a finished optimisation, and the gaps of separate cases do not add up.
var render_cost_cases := false
## Same camera and world, but each case changes how one group is drawn (pixel
## count, shading model), to tell fill cost from vertex and draw-call cost.
var gpu_cost_cases := false
## Tree crowns as baked, half-way and fully widened (ModelLOD.silhouette), near overview
## and cab, with the triangle count and the number of instances per level.
var lod_cost_cases := false
## Tree trunk styles (Scenery.trunk_style 0, 1, 2) in the near overview, the cab and the
## car driver view with the game's own rendering.
var trunk_cost_cases := false
## Which scenery style the trunk_cost machinery compares ("trunk", "meadow", ...) and the
## numbers of the styles.
var scenery_cost_kind := "trunk"
var scenery_cost_styles: Array = [0, 1, 2]
## The gpu_cost machinery in a fog scene seen from the car: clear sky against
## fog, and what cheapens the fog (shorter far plane, fewer pixels, no small detail).
var fog_cost_cases := false
## PowerVR BXM: the shadow-compatibility path (alpha scissor on every opaque material) with
## and without it, both with shadows off, since the original crash was in the shadow pass.
var compat_cost_cases := false
## Materials the current case switched back from alpha scissor; dispose() restores them.
var _compat_stripped: Array = []
## Variants of gpu_cost to run (default: all); a check runs only the resolution ones.
var gpu_cost_variants: Array = ["base", "res_75", "res_50", "disc_vertex", "disc_unshaded", "box_vertex", "all_lambert", "all_vertex"]
## CPU split of the main update by system (CpuProbe), with the probe on and off
## in alternating runs to show what the instrumentation itself costs.
var cpu_cost_cases := false
## A/B of one road traffic setting (probe off): "step" = longest slow-frame step.
var cpu_ab_kind := ""
## Second render cost round: split the tree group into its mesh kinds.
var tree_kinds_only := false
var detail_cases := false
## Diagnostic: what makes a frame expensive (sky, meadow, shadows) on the weak GPU.
var cost_variants := false
## Diagnostic: the frame-time guard off, at its normal budget and at a tight one.
var guard_cases := false
## Diagnostic: what the close overview costs (meadow, detail range, shadow).
var near_cases := false
## Preparation profile: the first 3D build of a fresh world, then repeated
## rebuilds, each with per-phase milliseconds and the next rendered frames.
var prepare_cases := false
var painted_cases := false
var hybrid_shadow_cases := false
var supplied_world: Dictionary = {}
var landscape_cost_cases := false
## Far-forest A/B: the current thinning, a merged far canopy, and both, on the same cameras.
var forest_hlod_cases := false
## Real play A/B of the far forest over 60 s per view; `forest_hlod_play_order` decides
## which variant goes first, so a second run with the other order balances heat and order.
var forest_hlod_play_cases := false
var forest_hlod_play_order: Array = ["thin70", "trees"]
## Zoom across the far-canopy switching distance, slow and fast, with the frame of every
## switch, to see pop-in, density changes and frame-time spikes.
var forest_hlod_zoom_cases := false
## Cold build and a small landscape edit of both far-forest variants, with build phases.
var forest_hlod_prepare_cases := false
## The variants of `forest_hlod_prepare`: the far-forest pair, or `base` (sun shadow over the
## landscape) against `painted` (painted ground masks instead), as in `close_tune`.
var prepare_variants: Array = ["thin70", "trees"]
## Railside styles on the supplied world: 0 / B / B-lite (variants s0, sB, sBL) in a near
## view and the cab (`railside_cases`), and a slow and a fast zoom around a stretch of track
## (`railside_zoom_cases`), each twice in the opposite order.
var railside_cases := false
var railside_zoom_cases := false
var rebuild_ms := 0.0
var rebuild_count := 0
var hlod_distance := 55.0
## Real play on the supplied world with the hitch recorder: scripted camera scenarios of 60 s each.
var hitch_world_cases := false
var hitch_seconds := 60.0
var hitch_scenarios: Array = ["wide_static", "zoom_slow", "zoom_fast", "pan_orbit"]
## E5: the normal live gameplay measurement of the generated `stress` fixture (no supplied
## world), with the recorder and the per-system probe split. Views `near` and `cab`.
var hitch_gameplay_cases := false
var hitch_gameplay_views: Array = ["near", "cab"]
## E5 follow-up: attach the recorder but leave CpuProbe off; substeps are derived from the frame delta.
var hitch_no_probes := false
## VII-A one-factor switches for hitch_gameplay (benchmark only; production
## defaults): sun shadows (-1 production, 0 off, 1 on), the shared people and
## animal walk limit (-1 production, else 0/8/16/32), paused traffic, and the
## physical 3D viewport scale through the controller render factor (1 =
## production size). The scaling_3d_scale diagnostic does not resize the
## Compatibility viewport, so resolution A/B uses the real viewport size.
var hitch_shadows := -1
var hitch_walk_limit := -1
var hitch_walk_shader := false
var hitch_traffic_paused := false
var hitch_viewport_scale := 1.0
## Astronomical-sky A/B for hitch_gameplay (benchmark only; empty keeps the
## fixture world and the player's sky preferences): the light phase
## (`day`/`evening`/`night`), the sky mode (`classic`/`astronomical`) and
## the star renderer (`shader`/`standard`/`auto`). One APK serves the whole
## A/B: baseline classic night vs shader vs shader-free standard fallback.
var sky_bench_phase := ""
var sky_bench_mode := ""
var sky_bench_renderer := ""
## Astronomical Sky II-C automatic-cycle A/B (hitch_gameplay only): the
## request carries day_auto (-1 unset, 0/1), day_auto_minutes (0 unset,
## else 10/20/40/60) and day_progress (-1 unset, else 0..1). Applied
## through Main.set_day_auto when the production API exists (II-C+);
## older bases ignore the switches and report them unset.
var sky_bench_day_auto := -1
var sky_bench_day_auto_minutes := 0
var sky_bench_day_progress := -1.0
## Benchmark-only: >0 turns automatic seasons on next to the day cycle
## with this shortened interval (Main.season_cycle_override_seconds).
var sky_bench_season_auto_seconds := 0
## Fixed civil datetime for the sky clock (`YYYY-MM-DDTHH:MM:SS`, empty
## keeps the fixture date): applied through the game's own
## SkyState.apply_cli_arguments (`--sky-datetime=`) before the phase
## anchor, so a manual Night on a chosen date (e.g. a full-moon night
## for the II-B Moon disc check) measures that date's sky.
var sky_bench_datetime := ""
## Fixed sky weather for hitch_gameplay (`clear`/`rain`/`snow`/`fog`, empty
## keeps the fixture weather): applied through Main._set_weather after the
## phase/mode switches, so a foggy Night cab measures the fog path.
var sky_bench_weather := ""
## Astronomical Sky III deep-sky toggles (`on`/`off`, empty keeps
## production): applied through SkyState.apply_cli_arguments
## (`--sky-milky-way=` / `--sky-planets=`) together with the datetime, so
## one APK serves the Stage III overhead breakdown.
var sky_bench_milky_way := ""
var sky_bench_planets := ""
## Spoken sky names for the Sky Explorer scenarios ("" keeps the world's
## preference, "on"/"off" force SkyState.voice_enabled).
var sky_bench_voice := ""
## Etapa IV A7 harness (hitch_gameplay only, near view): a scripted
## Sky Explorer / Sky Telescope scenario driven through the public
## game APIs (enter, tap selection, open_telescope, enter_detail).
## Empty keeps production behaviour. Verified in the hitch metadata;
## a scenario that does not actually run fails the case.
var sky_explorer_scenario := ""
var _sky_explorer_node: Node = null
var _sky_explorer_info: Dictionary = {}
var _sky_explorer_rotated_deg := 0.0
var _sky_explorer_reselect_count := 0
var _sky_explorer_reselect_ids: Array = []
var _sky_explorer_next_tick := 0.0
var _sky_explorer_last_t := 0.0
## Celestial Atlas harness (Etapa P3): glide alternation state for the
## atlas_glide scenario (far-apart target pair, repeated select_target).
var _atlas_glide_count := 0
var _atlas_glide_ids: Array = []
var _atlas_glide_targets: Array = []
var _atlas_glide_next_is_b := false
## The renderer "auto" actually resolved to on this device (shader or
## standard); recorded in the hitch metadata so A/B runs are attributable.
var sky_renderer_resolved := ""
## A7's P95 is 41-52 ms, so 45 ms marks the slow frames there; a PC dry run uses 25 ms.
var hitch_threshold := 45.0 if OS.get_name() == "Android" else 25.0
var hitch_minor_threshold := 45.0 if OS.get_name() == "Android" else 25.0
## PC writes the hitch JSON into the run's temp directory; empty keeps `user://`.
var hitch_output_dir := ""
## The large-world benchmark with every tree always drawn (no far thinning), to compare with it.
var plain_groves := false
## The large-world benchmark with the merged far canopy on the distant groves.
var hlod_groves := false
var landscape_variants: Array = ["base", "no_groves", "no_fields", "lean_groves", "lean_fields", "lean_both", "freeze_lod", "chunks_32", "chunks_64"]
var large_world_cases := false
## Diagnostic breakdown of the close and cab view by geometry kind: how much of
## the drawn triangles and draw calls belongs to crowns, trunks/cones, details,
## the far canopy and the merged infrastructure.
var scene_breakdown_cases := false
## A/B of the close overview and the cab with the far-forest switch and the
## thinning limit pulled closer. Each case runs the real frame guard.
var close_tune_cases := false
## landscape_lite: the weak-GPU shadow policy (no sun shadow in the overview, contact shadows
## instead, cab unchanged) on a GPU that normally keeps it, e.g. PowerVR BXM.
## Shadow split for the close view (camera-distance limits, tree casters, no casters at all,
## cheaper sampling): sd30/sd20, trees_nocast, no_casters, filter_hard, map_1024.
## painted: the tablet policy, the overview without the sun shadow and with painted ground
## shadow masks (trees stop casting, the cab keeps the sun shadow).
var close_tune_variants: Array = ["base", "painted", "landscape_lite"]
## A close_tune case changed the global shadow quality or atlas; dispose() resets them.
var _shadow_globals_changed := false
## PC screenshots of the close view, one per close_tune variant (empty = none).
var close_tune_capture := ""
const LandscapeCost := preload("res://experiments/view3d/landscape_cost.gd")
var painted_final := false
var painted_tune := false
var universal_models := false
var universal_fog := false
var model_repeats := 2
var model_cases := false
var model_lod_cases := false
var model_lod_focus := false
## Renderer comparison: pin the picture to one size, so two renderers draw the
## same pixels. 0 keeps the automatic size of the device.
var fixed_render_factor := 0.0
## Measure without the display's pace, so a fast renderer is not hidden behind
## the refresh rate. The game's own play keeps the display's pace.
var uncapped_frames := false
var post3d_diag := false
## VI-B1/B2 live scenarios (S1 one playground, S2 six playgrounds, S3 four sailing
## boats, S4 playground + gardens + boats + lamps + crossings + waiting train,
## S5 inhabited Christmas houses with chimneys and moving locomotives).
## The empty string keeps every existing profile exactly as it was.
var scenario := ""
## Diagnostic run-level switch (PC `--frame-guard=off`, Android request
## `frame_guard`): disables the frame guard for every case, so an A/B run keeps
## one fixed 3D resolution. Production keeps the guard on; the report records it.
var frame_guard_disabled := false


## The renderer this run really used, with its API. A comparison must never
## report a renderer that was not active.
static func renderer_description() -> String:
	var method := RenderingServer.get_current_rendering_method()
	var label: String = {"gl_compatibility": "OpenGL ES", "mobile": "Vulkan", "forward_plus": "Vulkan"}.get(method, "unknown")
	var api := RenderingServer.get_video_adapter_api_version()
	# Android reports the API as a plain name; only a version adds information.
	if not api.is_empty() and api.substr(0, 1).is_valid_int(): label += " " + api
	return "%s/%s" % [method, label]


## The graphics driver behind the renderer, when the engine reports one.
static func driver_description() -> String:
	if not ClassDB.class_has_method("OS", "get_video_adapter_driver_info"): return ""
	var info = OS.get_video_adapter_driver_info()
	if info is String: return info
	var parts: PackedStringArray = PackedStringArray()
	for part in info: parts.append(str(part))
	return " ".join(parts)

func _ready() -> void:
	RenderingServer.frame_pre_draw.connect(func(): _pre_draw_usec = Time.get_ticks_usec())

func spawn(snapshot: Dictionary, keep_fixed := false, start_in_2d := false):
	var opts := RenderOptions.from_profile(profile)
	opts.grove_chunk_cells = 16  # A case may change it afterwards; every world starts with the usual batches.
	if hitch_walk_limit >= 0: opts.person_walk_max_animated = hitch_walk_limit
	if hitch_walk_shader:
		opts.person_walk_request = "shader"
		opts.animal_walk_request = "shader"
	opts.hlod_distance = hlod_distance if hlod_groves else 0.0  # The far-forest cases set their own value after spawning.
	if landscape_cost_cases or plain_groves: opts.far_thin = 0.0  # Thinning only where a case asks for it.
	var experiment := Experiment.new()
	experiment.render_profile = profile
	experiment.render_options = opts
	experiment.manual_simulation = true
	experiment.fixture_name = fixture
	experiment.initial_snapshot = snapshot
	experiment.probe_crop_batches = landscape_cost_cases
	experiment.skip_initial_3d = start_in_2d
	root.add_child(experiment)
	# The 3D world renders into its own SubViewport; the diagnostic scale applies there.
	if experiment.viewport_3d:
		experiment.viewport_3d.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		experiment.viewport_3d.scaling_3d_scale = render_scale
	_spawn_worst_ms = 0.0
	var spawn_tick := Time.get_ticks_usec()
	for i in 90:
		await get_tree().process_frame
		var spawn_now := Time.get_ticks_usec()
		_spawn_worst_ms = maxf(_spawn_worst_ms, (spawn_now - spawn_tick) / 1000.0)
		spawn_tick = spawn_now
		if experiment.ready_for_play: break
	if not experiment.ready_for_play:
		await dispose(experiment)
		return null
	if clock == "fixed": experiment.world._traffic.set_process(false)
	for i in experiment.world._trains.size():
		var train = experiment.world._trains[i]
		if clock == "fixed": train.set_process(false)
		if not snapshot.is_empty():
			var saved: Dictionary = snapshot.trains[i]
			train.restore_parked(saved.head, saved.facing, saved.direction, saved.spacing)
		train.set_stopped(false)
	for car in experiment.world._cars:
		# Save loading intentionally parks vehicles; a traffic benchmark must resume them.
		experiment.world.request_road_vehicle_action(car.get_instance_id(), "depart")
	if clock == "realtime" and not keep_fixed:
		experiment.world._traffic.set_process(true)
		for train in experiment.world._trains: train.set_process(true)
		for feature in experiment.world.world_state.features + experiment.world.world_state.road_crossings + experiment.world.world_state.rail_bridges:
			if feature.has_meta("benchmark_manual_tick"):
				feature.remove_meta("benchmark_manual_tick")
				feature.set_process(true)
	experiment.set_mode(0)
	if game_ui:
		# Run the actual game controller and toolbar, without the experiment HUD
		# or its per-frame catalog/status updates. Preparation stays outside timing.
		experiment._ui.hide()
		experiment.set_process(false)
		experiment.set_process_input(false)
		experiment.controller._layer.layer = 15
		experiment.controller._controls.layer = 17
		experiment.controller.show_game_toolbar = true
		experiment.controller.input_blocker = Callable()
		experiment.controller.set_process(true)
		experiment.controller.set_process_input(true)
		experiment.world._toolbar._view_map.show()
		experiment.world._toolbar._view_3d.show()
	return experiment

func dispose(experiment) -> void:
	Probe.enabled = false
	Probe.detail_enabled = false
	# Shared materials may outlive this experiment: give them their workaround back.
	for material in _compat_stripped: material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_compat_stripped.clear()
	if _shadow_globals_changed:
		RenderingServer.directional_soft_shadow_filter_set_quality(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"))
		RenderingServer.directional_shadow_atlas_set_size(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size"), ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/16_bits"))
		_shadow_globals_changed = false
	for player in experiment.world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	await get_tree().create_timer(0.1).timeout
	experiment.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout

## Runs one comparison; per-view `RenderOptions` isolates LOD and scenery knobs per experiment.
func run() -> Dictionary:
	Probe.enabled = false
	Probe.detail_enabled = false
	var report = await _run_inner()
	Probe.enabled = false
	Probe.detail_enabled = false
	return report if report is Dictionary else {}


func _run_inner() -> Dictionary:
	var gameplay_cases := profile_label.begins_with("gameplay") or post3d_diag or hitch_gameplay_cases
	var boat_cases := profile_label == "gameplay_boats"
	var hitch_cases := profile_label == "gameplay_hitch"
	var rocks_cases := profile_label == "gameplay_rocks"
	var playground_cases := profile_label == "gameplay_playground"
	var garden_cases := profile_label == "gameplay_garden"
	var forest_cases := profile_label == "gameplay_forest"
	var christmas_cases := profile_label == "gameplay_christmas"
	var smoke_cases := profile_label == "gameplay_smoke"
	var plot_cases := playground_cases or garden_cases or forest_cases
	var scenario_cases := scenario != ""
	var far_cases := forest_hlod_cases or forest_hlod_play_cases or forest_hlod_zoom_cases
	if DisplayServer.get_name() == "headless":
		push_error("Real rendering is required for the 3D comparison.")
		return {}
	if uncapped_frames:
		# Without the display's pace the frame times show the real cost of a
		# frame instead of the refresh rate.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	if prepare_cases: return await _run_prepare()
	if profile_label == "preset_build": return await _run_preset_build()
	if forest_hlod_prepare_cases: return await _run_forest_hlod_prepare()
	var initial_snapshot := supplied_world
	if stream_boat_cases and initial_snapshot.is_empty():
		initial_snapshot = await StreamBoatFixture.create_snapshot(get_tree())
	var pilot = await spawn(initial_snapshot, true)
	if pilot == null:
		return {}
	var snapshot: Dictionary = Store.capture(pilot.world) if initial_snapshot.is_empty() else initial_snapshot
	if character_art_animals:
		_add_character_art_animals(pilot.world)
		snapshot = Store.capture(pilot.world)
	var saved_bounds: Rect2 = pilot.view.bounds
	var railway_bounds: Rect2 = pilot.world._scene_bounds(false)
	var gameplay_stats := {}
	# A preset fixture is a finished world as it stands: the gameplay extras (parking lots, a depot
	# shed spur) belong to the generated fixtures and would pollute the settlement.
	if gameplay_cases and not stream_boat_cases and fixture not in PRESET_FIXTURES:
		gameplay_stats = preload("res://experiments/view3d/gameplay_fixture.gd").populate(pilot.world)
		if rocks_cases: gameplay_stats.merge(preload("res://experiments/view3d/rock_fixture.gd").populate(pilot.world))
		if christmas_cases: gameplay_stats.merge(preload("res://experiments/view3d/christmas_fixture.gd").populate(pilot.world))
		if smoke_cases: gameplay_stats.merge(_occupy_all_houses(pilot.world))
		snapshot = Store.capture(pilot.world)
		# Keep the original train count: the final train exercises the shed spur.
		var shed_train: Dictionary = snapshot.trains[-1]
		shed_train.track = snapshot.tracks.size() - 1
		shed_train.head = shed_train.wagons * shed_train.spacing + 30.0
		shed_train.facing = 1.0
		shed_train.direction = 1.0
		shed_train.routes = []
		if boat_cases or live_boat_cases:
			# The shared world gets the same open lake for the presentation rig
			# and for the real game boat, so both measure the same place.
			var boat_lake := BoatPreview.benchmark_lake()
			var lake_data := Array(boat_lake).map(func(point: Vector2): return [point.x, point.y])
			if snapshot.lakes.is_empty(): snapshot.lakes.append(lake_data)
			else: snapshot.lakes[0] = lake_data
	var fixture_stats := {"world_size": [2496, 1728] if fixture != "demo" else [1280, 820], "landscape_cells": snapshot.landscape.size(), "roads": snapshot.roads.size(), "houses": pilot.view.scenery.house_count, "trees": pilot.view.scenery.tree_count, "snapshot_sha256": JSON.stringify(snapshot).sha256_text()}
	if not supplied_world.is_empty() or fixture in PRESET_FIXTURES:
		if not supplied_world.is_empty(): fixture_stats["supplied_world"] = true
		fixture_stats.world_size = [roundi(saved_bounds.size.x), roundi(saved_bounds.size.y)]
	fixture_stats["shadow_compatibility"] = pilot.view.shadow_compatibility
	fixture_stats["static_nodes"] = pilot.view.static_root.get_child_count()
	if not gameplay_stats.is_empty(): fixture_stats["gameplay"] = gameplay_stats
	if scenario_cases: fixture_stats["scenario"] = scenario
	if not Store.validate(snapshot):
		push_error("Benchmark fixture is not a valid shared JSON world")
		await dispose(pilot)
		return {}
	var processing: Dictionary = {}
	for node in [pilot] + pilot.find_children("*", "", true, false):
		if node.get_script() != null and (node.is_processing() or node.is_physics_processing()):
			var name: String = node.get_script().resource_path.get_file()
			processing[name] = processing.get(name, 0) + 1
	# The pilot drives these manually; ordinary play processes them every frame.
	for name in ["train.gd", "road_traffic.gd", "road_car.gd", "station.gd", "toolbar.gd"]: processing[name] = processing.get(name, 0)
	await dispose(pilot)
	var results: Array = []
	var reference_motion := Vector2.ZERO
	var cases: Array = [["2d", 0, "train"], ["overview", 1, "train"], ["cab", 2, "train"], ["driver", 2, "car"], ["bus", 2, "bus"]]
	if fixture != "demo": cases.append_array([["2d_pan", 0, "train"], ["overview_pan", 1, "train"]])
	if environment_cases:
		cases = []
		for weather in ["clear", "rain", "snow", "fog"]:
			cases.append(["overview_" + weather, 1, "train", "", {"weather": weather}])
		cases.append(["overview_evening", 1, "train", "", {"evening": true}])
		cases.append(["overview_winter_snow", 1, "train", "", {"season": "winter", "weather": "snow", "evening": true}])
		for subject in [["cab", "train"], ["driver", "car"]]:
			for weather in ["clear", "rain", "snow", "fog"]:
				cases.append([subject[0] + "_" + weather, 2, subject[1], "", {"weather": weather}])
			cases.append([subject[0] + "_evening", 2, subject[1], "", {"evening": true}])
	if fog_guard_cases:
		cases = []
		for subject in [["overview", 1, "train"], ["cab", 2, "train"], ["driver", 2, "car"]]:
			for enabled in ([true] if fog_recovery_only else [false, true]):
				cases.append([subject[0] + ("_guard" if enabled else "_off"), subject[1], subject[2], "", {"weather": "fog", "guard": enabled, "seconds": 105.0 if enabled else 45.0, "clear_after": 45.0 if enabled else -1.0}])
	if breakdown:
		cases = [["2d", 0, "train"], ["overview", 1, "train"]]
		for name in processing:
			cases.append(["2d-no-" + name.get_basename(), 0, "train", name])
		cases.append(["overview-no-experiment", 1, "train", "experiment.gd"])
	if camera_cases:
		cases = []
		for motion in ["static", "pan", "zoom", "orbit", "combined"]:
			cases.append(["camera_" + motion, 1, "train", "", {"motion": motion}])
		for motion in ["pan", "zoom", "combined"]:
			cases.append(["camera_" + motion + "_reference", 1, "train", "", {"motion": motion, "closed_primitive_culling": false, "matte_lighting": false}])
		cases.append(["camera_pan_no_shadows", 1, "train", "", {"motion": "pan", "shadows": false, "diagnostic": true}])
		cases.append(["camera_pan_half_resolution", 1, "train", "", {"motion": "pan", "half_resolution": true, "diagnostic": true}])
		cases.append(["camera_pan_paused", 1, "train", "", {"motion": "pan", "paused": true, "diagnostic": true}])
	if render_cost_cases:
		cases = []
		# A B A B order, then the reverse, so heat does not favour one variant.
		var variants := ["base", "no_horizon", "no_wash", "no_grass", "no_trees", "no_shadows", "no_water", "paused"]
		if tree_kinds_only: variants = ["base", "no_trees", "no_crown", "no_cone", "no_trunk", "no_shrub"]
		if compat_cost_cases: variants = ["base", "no_shadows", "no_shadows_nocompat"]
		if gpu_cost_cases: variants = gpu_cost_variants.duplicate()
		if trunk_cost_cases:
			cases = []
			for repeat in 2:
				var trunk_order: Array = scenery_cost_styles.map(func(n): return "%s_%d" % [scenery_cost_kind, n])
				if repeat == 1: trunk_order.reverse()
				var views := [["near", 1, "train", "near"], ["wide", 1, "train", "static"], ["cab", 2, "train", ""], ["driver", 2, "car", ""]]
				if scenery_cost_kind == "shore": views = [["lake", 1, "train", ""], ["cab", 2, "train", ""]]
				if scenery_cost_kind.begins_with("field_") or scenery_cost_kind == "field":
					views = [["near", 1, "train", "near"], ["cab", 2, "train", ""], ["driver", 2, "car", ""]]
				if scenery_cost_kind == "field_press": views = [["driver", 2, "car", ""]]
				for entry in views:
					for variant in trunk_order:
						var trunk_settings := {"variant": variant, "repeat": repeat + 1, "diagnostic": true, "shadows": true}
						if entry[0] == "lake":
							trunk_settings.focus = Vector2(640, 680)
							trunk_settings.distance = 13.0
						if entry[3] != "": trunk_settings.motion = entry[3]
						if scenery_cost_kind == "field_winter": trunk_settings.season = "winter"
						cases.append(["rc_%s_%s_%d" % [entry[0], variant, repeat + 1], entry[1], entry[2], "", trunk_settings])
			variants = []
		if lod_cost_cases:
			cases = []
			for repeat in 2:
				var lod_order := ["lod_orig", "lod_half", "lod_full"]
				if repeat == 1: lod_order.reverse()
				for entry in [["near", 1, "train", "near"], ["cab", 2, "train", ""]]:
					for variant in lod_order:
						var lod_settings := {"variant": variant, "repeat": repeat + 1, "diagnostic": true, "shadows": true}
						if entry[3] != "": lod_settings.motion = entry[3]
						cases.append(["rc_%s_%s_%d" % [entry[0], variant, repeat + 1], entry[1], entry[2], "", lod_settings])
			variants = []
		if fog_cost_cases: variants = ["fog", "fog_thin", "fog_shared_off", "fog_large_off", "fog_small_off", "fog_envoff"]
		for repeat in 2:
			var order := variants.duplicate()
			if repeat == 1: order.reverse()
			for variant in order:
				if fog_cost_cases:
					cases.append(["rc_%s_%d" % [variant, repeat + 1], 2, "car", "", {"variant": variant, "weather": "clear" if variant == "clear" else "fog", "repeat": repeat + 1, "diagnostic": true, "shadows": true, "seconds": measure_seconds * 1.5}])
					continue
				cases.append(["rc_%s_%d" % [variant, repeat + 1], 1, "train", "", {"motion": "near", "variant": variant, "repeat": repeat + 1, "paused": variant == "paused", "shadows": not variant.begins_with("no_shadows"), "diagnostic": true}])
	if cpu_cost_cases:
		cases = []
		for repeat in 2:
			var order := ["probe_on", "probe_off"]
			if cpu_ab_kind == "step": order = ["step_30", "step_20"]
			if cpu_ab_kind == "index": order = ["idx_off", "idx_crossings", "idx_leader", "idx_candidates", "idx_all"]
			if repeat == 1: order.reverse()
			for entry in [["map", 0, "train", ""], ["near", 1, "train", "near"], ["cab", 2, "train", ""]]:
				for variant in order:
					var settings := {"variant": "base", "probe": variant == "probe_on", "slow_step": 1.0 / 30.0 if variant == "step_30" else 1.0 / 20.0, "idx": variant, "repeat": repeat + 1, "diagnostic": true, "shadows": true}
					if entry[3] != "": settings.motion = entry[3]
					cases.append(["cpu_%s_%s_%d" % [entry[0], variant, repeat + 1], entry[1], entry[2], "", settings])
	if detail_cases:
		cases = []
		# Interleave variants to limit heat/order bias. Same snapshot and APK.
		var entries := [["overview", 1, "train", "static"], ["cab", 2, "train", ""], ["driver", 2, "car", ""], ["zoom", 1, "train", "zoom"], ["combined", 1, "train", "combined"]]
		var variants := ["reference", "distance", "textures"]
		if cost_variants:
			entries = [["overview", 1, "train", "static"], ["near", 1, "train", "near"], ["zoom", 1, "train", "zoom"], ["driver", 2, "car", ""], ["toggle", 1, "train", "combined"]]
			variants = ["auto"]
		if guard_cases:
			entries = [["overview", 1, "train", "static"], ["driver", 2, "car", ""]]
			variants = ["off", "normal", "tight"]
		if near_cases:
			entries = [["near", 1, "train", "near"]]
			variants = ["base", "lite_casters", "dist30", "base_again"]
		for entry in entries:
			for variant in variants:
				var settings := {"detail_variant": variant}
				if near_cases: settings.tier = false
				if guard_cases:
					settings.tier = false
					settings.guard = variant != "off"
					settings.budget = 21.0 if variant == "tight" else 0.0
				if entry[3] != "": settings.motion = entry[3]
				cases.append([entry[0] + "_" + variant, entry[1], entry[2], "", settings])
	if model_cases:
		cases = []
		for entry in [["near", 1, "train"], ["cab", 2, "train"], ["driver", 2, "car"]]:
			for repeat in 2:
				var variants := ["current", "plain", "textured", "lod"] if model_lod_cases else ["current", "plain", "textured"]
				if model_lod_focus: variants = ["current", "lod"]
				if repeat == 1: variants.reverse()
				for variant in variants:
					var settings := {"model_variant":variant,"repeat":repeat + 1}
					if entry[0] == "near": settings.motion = "near"
					cases.append(["%s_%s_%d" % [entry[0],variant,repeat + 1], entry[1], entry[2], "", settings])
	if painted_cases:
		cases = []
		for repeat in 2:
			var variants := ["base", "masks", "lod"]
			if painted_tune: variants = ["base", "lod"]
			if repeat == 1: variants.reverse()
			for entry in [["near", 1, "train"], ["cab", 2, "train"], ["driver", 2, "car"], ["bus", 2, "bus"]]:
				for variant in variants:
					var settings := {"detail_variant": variant, "repeat": repeat + 1}
					if entry[0] == "near": settings.motion = "near"
					cases.append(["%s_%s_%d" % [entry[0], variant, repeat + 1], entry[1], entry[2], "", settings])
		if painted_final:
			cases = [
				["lod_zoom", 1, "train", "", {"detail_variant": "lod", "motion": "combined", "guard": true, "automatic": true}],
				["lod_cab", 2, "train", "", {"detail_variant": "lod", "guard": true, "automatic": true}],
				["lod_driver_fog", 2, "car", "", {"detail_variant": "lod", "weather": "fog", "guard": true, "automatic": true}],
				["lod_evening_snow", 1, "train", "", {"detail_variant": "lod", "motion": "near", "season": "winter", "weather": "snow", "evening": true, "guard": true, "automatic": true}]
			]
		if universal_models:
			cases = []
			for repeat in (1 if universal_fog else model_repeats):
				var variants := ["base", "models"]
				if repeat == 1: variants.reverse()
				var entries := [["driver_fog", 2, "car"]] if universal_fog else [["near", 1, "train"], ["cab", 2, "train"], ["driver", 2, "car"], ["bus", 2, "bus"]]
				for entry in entries:
					for variant in variants:
						var settings := {"detail_variant": variant, "repeat": repeat + 1, "automatic": true, "guard": true}
						if entry[0] == "near": settings.motion = "near"
						if universal_fog: settings.weather = "fog"
						cases.append(["%s_%s_%d" % [entry[0], variant, repeat + 1], entry[1], entry[2], "", settings])
	if hybrid_shadow_cases or landscape_cost_cases or large_world_cases or close_tune_cases or scene_breakdown_cases or hitch_world_cases or forest_hlod_cases or forest_hlod_play_cases or forest_hlod_zoom_cases or railside_cases or railside_zoom_cases:
		cases = []
		var wide := {"focus": Vector2(1248, 864), "distance": 31.0, "evening": true}
		var close := {"focus": Vector2(1248, 864), "distance": 12.0}
		if not supplied_world.is_empty():
			var environment := {"evening": snapshot.evening, "season": snapshot.season, "weather": snapshot.weather}
			wide = {"focus": saved_bounds.get_center(), "distance": maxf(saved_bounds.size.x, saved_bounds.size.y) * Experiment.View.SCALE * 0.48}
			close = {"focus": railway_bounds.get_center(), "distance": 16.0}
			wide.merge(environment)
			close.merge(environment)
		if forest_hlod_cases:
			var base := {"evening": snapshot.evening, "season": snapshot.season, "weather": snapshot.weather, "guard": false, "seconds": 12.0}
			for round in 2:
				var variants := ["thin70", "trees"]
				if round == 1: variants.reverse()
				for variant in variants:
					for entry in [["wide", 1, wide.distance], ["mid", 1, wide.distance * 0.55], ["near", 1, 9.0], ["cab", 2, 0.0]]:
						var config := base.duplicate()
						config.variant = variant
						if entry[1] == 1:
							config.focus = wide.focus
							config.distance = entry[2]
						cases.append(["%s_%s_r%d" % [variant, entry[0], round + 1], entry[1], "train", "", config])
		elif forest_hlod_play_cases:
			# Real play: the game's own guard and picture size, a full minute per view.
			var base := {"evening": snapshot.evening, "season": snapshot.season, "weather": snapshot.weather, "guard": true, "seconds": 60.0}
			for entry in [["wide", 1, wide.distance], ["mid", 1, wide.distance * 0.55], ["cab", 2, 0.0]]:
				for variant in forest_hlod_play_order:
					var config := base.duplicate()
					config.variant = variant
					if entry[1] == 1:
						config.focus = wide.focus
						config.distance = entry[2]
					cases.append(["%s_%s" % [variant, entry[0]], entry[1], "train", "", config])
		elif forest_hlod_zoom_cases:
			# The camera crosses the switching distance (55 units, jittered per grove).
			var base := {"evening": snapshot.evening, "season": snapshot.season, "weather": snapshot.weather, "guard": false, "seconds": 30.0, "focus": wide.focus, "distance": hlod_distance}
			for round in 2:
				var variants := ["thin70", "trees"]
				if round == 1: variants.reverse()
				for variant in variants:
					for motion in ["hlod_zoom_slow", "hlod_zoom_fast"]:
						var config := base.duplicate()
						config.variant = variant
						config.motion = motion
						cases.append(["%s_%s_r%d" % [variant, motion.trim_prefix("hlod_"), round + 1], 1, "train", "", config])
		elif railside_cases or railside_zoom_cases:
			var base := {"evening": snapshot.evening, "season": snapshot.season, "weather": snapshot.weather, "guard": false, "seconds": 12.0 if railside_cases else 30.0}
			var track_focus := _railside_focus(pilot, railway_bounds.get_center())
			for round in 2:
				var variants := ["s0", "sB", "sBL"]
				if round == 1: variants.reverse()
				for variant in variants:
					var views: Array = [["near", 1, "train"], ["wide", 1, "train"], ["cab", 2, "train"]] if railside_cases else [["zoom_slow", 1, "railside_zoom_slow"], ["zoom_fast", 1, "railside_zoom_fast"]]
					for entry in views:
						var config := base.duplicate()
						config.variant = variant
						if entry[1] == 1:
							if entry[0] == "wide":
								# The same wide overview as the other landscape profiles: decorations
								# should mostly disappear there, so this also guards against draw cost.
								config.focus = wide.focus
								config.distance = wide.distance
							else:
								config.focus = track_focus
								config.distance = 5.5
							if railside_zoom_cases: config.motion = entry[2]
						cases.append(["%s_%s_r%d" % [variant, entry[0], round + 1], entry[1], "train", "", config])
		elif hitch_world_cases:
			var base := {"evening": snapshot.evening, "season": snapshot.season, "weather": snapshot.weather, "guard": true, "seconds": hitch_seconds,
				"wide_focus": wide.focus, "wide_distance": wide.distance, "close_focus": close.focus, "close_distance": close.distance}
			for entry in [["wide_static", 1, "train"], ["zoom_slow", 1, "train"], ["zoom_fast", 1, "train"], ["pan_orbit", 1, "train"], ["cab", 2, "train"], ["play", 1, "train"], ["zoom_fast_off", 1, "train"]]:
				if entry[0] not in hitch_scenarios: continue
				var config := base.duplicate()
				var scenario: String = entry[0].trim_suffix("_off")
				config.scenario = scenario
				config.recorder_off = entry[0].ends_with("_off")
				config.focus = wide.focus if scenario == "wide_static" else close.focus
				config.distance = wide.distance if scenario == "wide_static" else (16.0 if scenario == "play" else close.distance)
				if entry[1] == 2: config.erase("focus")
				cases.append([entry[0], entry[1], entry[2], "", config])
		elif large_world_cases:
			var environment := {"evening": snapshot.evening, "season": snapshot.season, "weather": snapshot.weather, "guard": true}
			wide["guard"] = true
			close["guard"] = true
			# The cab gets its own copy with an explicit real frame guard, so a
			# later change to the map settings cannot silently leave it unguarded.
			var cab_cfg := environment.duplicate()
			cab_cfg["guard"] = true
			cases = [["map", 0, "train", "", environment], ["wide", 1, "train", "", wide], ["close", 1, "train", "", close], ["cab", 2, "train", "", cab_cfg]]
		elif close_tune_cases:
			# Same world and cameras as the large-world benchmark; only the far-forest
			# switch, the thinning limit and the detail range change. Each case keeps
			# the real frame guard on for the profile's 15 s. The close case keeps the
			# benchmark's day defaults, the cab keeps the saved world's environment.
			var environment := {"evening": snapshot.evening, "season": snapshot.season, "weather": snapshot.weather, "guard": true, "seconds": 15.0}
			var close_view := close.duplicate()
			close_view["guard"] = true
			close_view["seconds"] = 15.0
			var cab_view := environment.duplicate()
			cab_view["guard"] = true
			cases = []
			for variant in close_tune_variants:
				var close_case := close_view.duplicate()
				close_case["variant"] = variant
				cases.append(["close_" + variant, 1, "train", "", close_case])
				var cab_case := cab_view.duplicate()
				cab_case["variant"] = variant
				cases.append(["cab_" + variant, 2, "train", "", cab_case])
		elif scene_breakdown_cases:
			var environment := {"evening": snapshot.evening, "season": snapshot.season, "weather": snapshot.weather, "guard": false, "seconds": 2.0}
			var close_view := close.duplicate()
			close_view["seconds"] = 2.0
			var cab_view := environment.duplicate()
			cases = [["close", 1, "train", "", close_view], ["cab", 2, "train", "", cab_view]]
		else:
			var variants := ["base", "short", "hybrid"] if hybrid_shadow_cases else landscape_variants.duplicate()
			for repeat in 2:
				if repeat == 1: variants.reverse()
				for variant in variants:
					var config := wide.duplicate()
					config.merge({"variant": variant, "capture": repeat == 0 and variant in ["base", "hybrid", "lean_both"]})
					cases.append(["wide_%s_%d" % [variant, repeat + 1], 1, "train", "", config])
			for variant in ["base", "hybrid" if hybrid_shadow_cases else "lean_both"]:
				var config := close.duplicate()
				config.merge({"variant": variant, "capture": true})
				cases.append(["close_" + variant, 1, "train", "", config])
	if stream_boat_cases:
		cases = [
			["streams_2d", 0, "train", "", {"guard": true, "focus": StreamBoatFixture.OVERVIEW_FOCUS, "zoom": 0.56, "seconds": 8.0}],
			["streams_overview", 1, "train", "", {"guard": true, "focus": StreamBoatFixture.OVERVIEW_FOCUS, "distance": 21.0, "seconds": 10.0}],
			["stern_bridge_2d", 0, "train", "", {"guard": true, "focus": StreamBoatFixture.BRIDGE_FOCUS, "zoom": 1.35, "seconds": 5.5, "follow_boat": StreamBoatFixture.STERN_BOAT_INDEX}],
			["stern_bridge", 2, "boat", "", {"guard": true, "seconds": 5.5, "follow_boat": StreamBoatFixture.STERN_BOAT_INDEX}],
		]
	elif gameplay_cases and fixture in PRESET_FIXTURES:
		# The finished world as a child sees it: the 2D map, the whole settlement from above, a near
		# view of its middle, the train cab and the car cab. Every case runs the live traffic and
		# fails when the cars or the train did not move (the distance check below).
		var center: Vector2 = saved_bounds.get_center()
		var overview_distance: float = maxf(saved_bounds.size.x, saved_bounds.size.y) * Experiment.View.SCALE * 0.48
		cases = [
			["map", 0, "train", "", {"guard": true}],
			["overview", 1, "train", "", {"guard": true, "focus": center, "distance": overview_distance}],
			["near", 1, "train", "", {"guard": true, "focus": center, "distance": 14.0}],
			["cab", 2, "train", "", {"guard": true}],
			["driver", 2, "car", "", {"guard": true}],
		]
		if hitch_gameplay_cases:
			cases = cases.filter(func(entry): return entry[0] in hitch_gameplay_views)
			for entry in cases: entry[4]["seconds"] = hitch_seconds
			if hitch_traffic_paused:
				for entry in cases: entry[4]["paused"] = true
	elif gameplay_cases:
		cases = [
			["map", 0, "train", "", {"guard": true}],
			["parking", 1, "train", "", {"guard": true, "focus": Vector2(350, 438), "distance": 6.0}],
			["depot", 1, "train", "", {"guard": true, "focus": Vector2(1620, 800), "distance": 7.0}],
			["near", 1, "train", "", {"guard": true, "focus": Vector2(1248, 864), "distance": 20.0}],
			["cab", 2, "train", "", {"guard": true}],
			["driver", 2, "car", "", {"guard": true}],
			["driver_fog", 2, "car", "", {"guard": true, "weather": "fog", "seconds": measure_seconds * 2.5}]
		]
		if people_only:
			# A/B of the character catalogue: the views where people are visible;
			# parking, depot and fog hide them and only extend the run.
			cases = [cases[0], cases[3], cases[4], cases[5]]
			# Character Art III A/B: a full station platform seen from a child's eye
			# height, so the 18 look catalogue is judged among many figures. The
			# extra people and the two boat passengers are identical in C and D.
			# Only the people-only set adds it; the plain gameplay profile keeps its views.
			cases.append(["crowd", 1, "train", "", {"guard": true, "crowd": 12, "eye": true, "eye_height": 0.5, "distance": 3.2}])
			# The same platform crowd on the 2D map, close up (only when asked for).
			if "crowd_2d" in people_views: cases.append(["crowd_2d", 0, "train", "", {"guard": true, "crowd": 12, "zoom": 1.6}])
			if character_art_animals:
				# Character Art IV-C: the five modelled animals seen from one of their own
				# eye heights, among the group on the station platform.
				cases.append(["animal_eye", 1, "train", "", {"guard": true, "animal_eye": true, "distance": 2.2}])
			if not people_views.is_empty(): cases = cases.filter(func(entry): return entry[0] in people_views)
		elif include_crowd or not people_views.is_empty():
			cases.append(["crowd", 1, "train", "", {"guard": true, "crowd": 12, "eye": true, "eye_height": 0.5, "distance": 3.2}])
			cases.append(["crowd_2d", 0, "train", "", {"guard": true, "crowd": 12, "zoom": 1.6}])
			if not people_views.is_empty(): cases = cases.filter(func(entry): return entry[0] in people_views)
		if hitch_gameplay_cases:
			# E5 keeps the ordinary gameplay world and traffic, but only the two views
			# the plan asks for, each over the requested window.
			cases = cases.filter(func(entry): return entry[0] in hitch_gameplay_views)
			for entry in cases: entry[4]["seconds"] = hitch_seconds
			if not sky_explorer_scenario.is_empty():
				# The explorer enters from the landscape overview; one case.
				cases = cases.filter(func(entry): return entry[0] == "near")
			if hitch_traffic_paused:
				for entry in cases: entry[4]["paused"] = true
	if scenario_cases:
		# The full stress view set, so every scenario is measured in 2D, in the 3D
		# overview, the cab, the driver's seat, the crowd and in fog. Two extra
		# views look straight at the objects of the scenario.
		cases = [
			["map", 0, "train", "", {"guard": true}],
			["parking", 1, "train", "", {"guard": true, "focus": Vector2(350, 438), "distance": 6.0}],
			["depot", 1, "train", "", {"guard": true, "focus": Vector2(1620, 800), "distance": 7.0}],
			["near", 1, "train", "", {"guard": true, "focus": Vector2(1248, 864), "distance": 20.0}],
			["cab", 2, "train", "", {"guard": true}],
			["driver", 2, "car", "", {"guard": true}],
			["crowd", 1, "train", "", {"guard": true, "crowd": 12, "eye": true, "eye_height": 0.5, "distance": 3.2}],
			["crowd_2d", 0, "train", "", {"guard": true, "crowd": 12, "zoom": 1.6}],
			["driver_fog", 2, "car", "", {"guard": true, "weather": "fog", "seconds": measure_seconds * 2.5}],
		]
		if scenario in ["S1", "S2", "S4"]:
			cases.append(["plots_overview", 1, "train", "", {"guard": true, "focus": Vector2(3200, 850), "distance": 22.0}])
		if scenario in ["S3", "S4"]:
			cases.append(["boats_overview", 1, "train", "", {"guard": true, "focus": Vector2(1130, 800), "distance": 14.0}])
		if scenario == "S4":
			# The combined live world runs at evening, so the lamps really light.
			for entry in cases: entry[4]["evening"] = true
		if scenario == "S5":
			# A Christmas village: inhabited houses with chimneys and moving
			# locomotives. Chimney smoke exists only with Christmas on; the
			# locomotive steam runs all year. The BENCH_SCENARIO_* environment
			# switches repeat the cost split per season from the same fixture.
			var season_override := OS.get_environment("BENCH_SCENARIO_SEASON")
			var christmas_override := OS.get_environment("BENCH_SCENARIO_CHRISTMAS")
			var all_seasons_override := OS.get_environment("BENCH_SCENARIO_ALL_SEASONS")
			for entry in cases:
				entry[4]["season"] = season_override if not season_override.is_empty() else (vc_season_override if not vc_season_override.is_empty() else "winter")
				entry[4]["christmas"] = (christmas_override == "1") if not christmas_override.is_empty() else ((vc_christmas_override == "1") if not vc_christmas_override.is_empty() else true)
				entry[4]["month"] = 12
				if not all_seasons_override.is_empty():
					entry[4]["all_seasons"] = all_seasons_override == "1"
				if entry[0] == "near":
					# Look straight at the chimneys of the first four houses.
					entry[4]["focus"] = Vector2(720, 440)
					entry[4]["distance"] = 13.0
		if not people_views.is_empty():
			# A reduced set for slower devices; without the option every scenario
			# view runs as before.
			cases = cases.filter(func(entry): return entry[0] in people_views)
	if hitch_cases:
		cases = []
		for variant in ["baseline_1", "opaque_glass", "frozen_lod", "baseline_2"]:
			cases.append([variant, 1, "train", "", {"guard": false, "focus": Vector2(1620, 800), "distance": 7.0,
				"opaque_glass": variant == "opaque_glass", "freeze_lod": variant == "frozen_lod", "seconds": measure_seconds}])
	if boat_cases:
		cases = []
		var center := BoatPreview.BENCH_CENTER
		for variant in ["base", "no_wake", "wake", "low", "base_repeat"]:
			cases.append([variant, 1, "train", "", {"focus": center, "distance": 8.0}])
	if live_boat_cases:
		cases = []
		var center := BoatPreview.BENCH_CENTER
		if profile_label == "gameplay_piers":
			var pier_center := center + Vector2(0, 26)
			var test_view := {"focus": pier_center, "distance": 8.0, "pier_lake": true}
			cases = [
				["ref_piers", 1, "train", "", test_view],
				["piers", 1, "train", "", test_view.merged({"piers": true, "boat_at": pier_center + Vector2(-106, 39), "sail": false})],
				["ref_piers_repeat", 1, "train", "", test_view]
			]
		elif live_boat_views:
			# Visual checks only: a real screenshot follows every case.
			cases = [
				["2d", 0, "train", "", {"focus": center, "distance": 10.0, "zoom": 1.8}],
				["wide", 1, "train", "", {"focus": center, "distance": 10.0}],
				["close", 1, "train", "", {"focus": center, "distance": 4.0, "sail": false}],
				["chase", 1, "train", "", {"focus": center, "distance": 10.0, "chase": true}],
				["zoom", 1, "train", "", {"focus": center, "distance": 10.0, "motion": "boat_zoom", "seconds": 10.0}],
				["shore", 1, "train", "", {"focus": Vector2(999, 736), "distance": 4.0, "boat_at": Vector2(999, 736), "sail": false}],
				["winter", 1, "train", "", {"focus": center, "distance": 8.0, "season": "winter", "weather": "snow"}],
				["evening", 1, "train", "", {"focus": center, "distance": 8.0, "evening": true}]
			]
		else:
			# The same world and camera; only the boat and its wake change.
			cases = [
				["ref", 1, "train", "", {"focus": center, "distance": 10.0}],
				["sail_nowake", 1, "train", "", {"focus": center, "distance": 10.0, "hide_wake": true}],
				["sail_wake", 1, "train", "", {"focus": center, "distance": 10.0}],
				["ref_repeat", 1, "train", "", {"focus": center, "distance": 10.0}]
			]
	if profile_label == "post3d_diag":
		cases = []
	elif rocks_cases:
		cases = []
		for entry in [["map", 0, "train"], ["rocks", 1, "train"], ["cab", 2, "train"]]:
			for without_rocks in [true, false]:
				var settings := {"guard": false, "without_rocks": without_rocks}
				if entry[1] == 1:
					settings.focus = Vector2(1515, 1025)
					settings.distance = 16.0
				cases.append(["%s_%s" % [entry[0], "base" if without_rocks else "added"], entry[1], entry[2], "", settings])
	if plot_cases:
		cases = []
		for entry in [["map", 0], ["overview", 1]]:
			for count in [0, 1, 6]:
				cases.append(["%s_%d" % [entry[0], count], entry[1], "train", "", {"guard": false, "plot_count": count, "focus": Vector2(3200, 850), "distance": 22.0}])
	if christmas_cases:
		# Winter without and with the Christmas mode, by day and by evening. Each view
		# is measured in every environment with the same camera, vehicles and guard.
		cases = []
		for env_case in [["winter_day", false, false], ["winter_evening", false, true], ["christmas_day", true, false], ["christmas_evening", true, true]]:
			for view_case in [["overview", 1, "train", {"focus": Vector2(1248, 864), "distance": 20.0}], ["cab", 2, "train", {}], ["driver", 2, "car", {}]]:
				var settings: Dictionary = view_case[3].duplicate()
				settings.merge({"guard": true, "season": "winter", "evening": env_case[2], "christmas": env_case[1], "month": 12, "seconds": 12.0})
				cases.append(["%s_%s" % [env_case[0], view_case[0]], view_case[1], view_case[2], "", settings])
	if smoke_cases:
		# All occupied houses smoking simultaneously in winter Christmas mode: compare baseline
		# low-poly MultiMesh against billboard variants A, B and C in overview, close and cab.
		cases = []
		for variant in SmokeVariants.NAMES:
			for view_case in [
				["overview", 1, "train", {"focus": Vector2(780, 440), "distance": 19.0}],
				["close", 1, "train", {"focus": Vector2(780, 440), "distance": 7.5}],
				["cab", 2, "train", {}],
			]:
				var settings: Dictionary = view_case[3].duplicate()
				settings.merge({"guard": true, "season": "winter", "evening": false, "christmas": true, "month": 12, "smoke_variant": variant, "seconds": 10.0})
				cases.append(["%s_%s" % [variant, view_case[0]], view_case[1], view_case[2], "", settings])
	var boat_art = preload("res://experiments/view3d/boats_models.gd").new() if boat_cases else null
	for case in cases:
		var spawn_started := Time.get_ticks_usec()
		var config: Dictionary = case[4] if case.size() > 4 else {}
		var selected_snapshot := snapshot
		if config.get("without_rocks", false):
			selected_snapshot = snapshot.duplicate(true)
			selected_snapshot.features = selected_snapshot.features.filter(func(feature): return feature.kind != "rocks")
		var experiment = await spawn(selected_snapshot)
		var spawn_ms := (Time.get_ticks_usec() - spawn_started) / 1000.0
		if experiment == null:
			return {}
		var world = experiment.world
		if plot_cases:
			if forest_cases: preload("res://experiments/view3d/forest_fixture.gd").populate(world,config.plot_count)
			elif garden_cases: preload("res://experiments/view3d/garden_fixture.gd").populate(world,config.plot_count)
			else: preload("res://experiments/view3d/playground_fixture.gd").populate(world,config.plot_count)
			await experiment.view.rebuild(world.world_state)
		var scenario_stats := {}
		var activity = null
		if scenario_cases:
			# The live objects of the scenario come after every case has restored
			# the same snapshot, so each view sees exactly the same world.
			scenario_stats = preload("res://experiments/view3d/scenario_fixture.gd").populate(world, scenario)
			await experiment.view.rebuild(world.world_state)
			activity = preload("res://experiments/view3d/scenario_activity.gd").new()
			activity.scenario = scenario
			activity.attach(world, experiment.view)
		var case_seconds: float = config.get("seconds", measure_seconds)
		if steady_from > 0.0 and case_seconds <= steady_from + 10.0:
			push_error("Steady window requires the case window > steady_from + 10 s (case %s got %.1f s and %.1f s)" % [case[0], case_seconds, steady_from])
			await dispose(experiment)
			return {}
		# The frame-time guard would change what is measured, so only its own cases use it.
		# A diagnostic run can force it off while keeping the chosen render scale.
		experiment.controller.frame_guard_enabled = config.get("guard", false) and not frame_guard_disabled
		experiment.controller.guard_budget_override = config.get("budget", 0.0)
		if hybrid_shadow_cases or landscape_cost_cases or forest_hlod_cases:
			experiment.controller.render_factor = experiment.controller.pixel_ratio() * 0.7
			experiment.controller._refresh_factor()
		if landscape_cost_cases and config.variant in ["scale_75", "scale_50"]:
			experiment.controller.render_factor *= 0.75 if config.variant == "scale_75" else 0.5
			experiment.controller._refresh_factor()
		if hybrid_shadow_cases:
			experiment.view.landscape_shadow_range = 24.0 if config.variant != "base" else 0.0
			experiment.view.hybrid_shadows = config.variant == "hybrid"
			if experiment.view.hybrid_shadows:
				await experiment.view.rebuild(world.world_state)
		if near_cases:
			var variant: String = config.detail_variant
			if variant == "lite_casters": experiment.view.lite_casters = true
			elif variant == "dist30": experiment.view.sun.directional_shadow_max_distance = 30.0
			if variant == "no_meadow": experiment.view.meadow_enabled = false
			elif variant == "fixed_range":
				experiment.view.adaptive_detail_range = false
				experiment.view.detail_range = experiment.view.DETAIL_RANGE
			elif variant == "no_shadows":
				experiment.view.shadows_enabled = false
				experiment.controller.apply_shadows()
			experiment.view.rebuild(world.world_state)
		if painted_cases:
			experiment.controller.render_factor = 0.0 if config.get("automatic", false) else (Experiment.ViewMode.android_factor(RenderingServer.get_video_adapter_name()) if OS.get_name() == "Android" else 1.0)
			experiment.controller._refresh_factor()
			experiment.view.painted_shadows = config.detail_variant != "base"
			experiment.view.model_lod_enabled = config.detail_variant == "lod"
			if universal_models:
				experiment.view.painted_shadows = Experiment.ViewMode.View.SurfaceDetails.painted_ground(OS.get_name(), RenderingServer.get_video_adapter_name())
				experiment.view.model_lod_enabled = config.detail_variant == "models"
			experiment.view.incremental_build = painted_final
			await experiment.view.rebuild(world.world_state)
			experiment.view.incremental_build = false
			experiment.controller.apply_shadows()
		if detail_cases and not guard_cases and not near_cases and not painted_cases:
			experiment.view.distance_details = config.detail_variant in ["distance", "textures"]
			experiment.view.textured_details = config.detail_variant == "textures"
			if cost_variants:
				var tier: bool = config.detail_variant == "tier"
				experiment.view.distance_details = tier
				experiment.view.textured_details = tier
				experiment.view.lite_casters = tier
				experiment.view.shadows_in_landscape = not tier
				experiment.view.fake_shadows = true
				experiment.view.adaptive_detail_range = true
				if true:
					tier = true
					experiment.view.distance_details = true
					experiment.view.textured_details = true
					experiment.view.lite_casters = true
					experiment.view.shadows_in_landscape = false
				experiment.controller.apply_shadows()
			experiment.view.rebuild(world.world_state)
		if camera_cases:
			if not config.get("closed_primitive_culling", true) or not config.get("matte_lighting", true):
				experiment.view.closed_primitive_culling = config.get("closed_primitive_culling", true)
				experiment.view.matte_lighting = config.get("matte_lighting", true)
				experiment.view.rebuild(world.world_state)
			RenderingServer.viewport_set_measure_render_time(experiment.viewport_3d.get_viewport_rid(), true)
		if people_diagnostic or script_diag:
			RenderingServer.viewport_set_measure_render_time(experiment.viewport_3d.get_viewport_rid(), true)
			Probe.enabled = true
			Probe.detail_enabled = script_diag
			Probe.reset()
		if case.size() > 4:
			var environment: Dictionary = case[4]
			# Production smoke variant is B. Only cases that ask for a specific
			# variant may change it; the old "baseline" default silently measured
			# the baseline style in every scenario and configured case (VI-A).
			if environment.has("smoke_variant"):
				SmokeVariants.set_current(environment.smoke_variant)
			SmokeVariants.all_seasons = environment.get("all_seasons", false)
			world._set_season(environment.get("season", "summer"))
			world._set_evening(environment.get("evening", false))
			world._set_weather(environment.get("weather", "clear"))
			if environment.has("christmas"):
				# The month decides whether the mode is offered; the flag is the child's choice.
				world.set_calendar_month(environment.get("month", 0))
				world._set_christmas(environment.christmas)
				await experiment.view.rebuild(world.world_state)
			world._weather_effects._process(1.0)  # Finish the fade before timing.
		# restore() populates an EMPTY world; guard against accidental accumulation.
		if world.world_state.tracks.size() != snapshot.tracks.size() or world.world_state.trains.size() != snapshot.trains.size() or world._cars.size() != snapshot.cars.size():
			push_error("3D comparison duplicated its simulation entities")
			await dispose(experiment)
			return {}
		for i in experiment._catalog.size():
			if experiment._catalog[i].kind == case[2]:
				experiment.select_train(i)
				break
		var enter_started := Time.get_ticks_usec()
		if case.size() > 3 and not case[3].is_empty():
			for node in [experiment] + experiment.find_children("*", "", true, false):
				if node.get_script() != null and node.get_script().resource_path.get_file() == case[3]:
					node.set_process(false)
					node.set_physics_process(false)
		experiment.set_mode(case[1])
		if rocks_cases or plot_cases:
			var adapter := RenderingServer.get_video_adapter_name()
			experiment.controller.render_factor = (Experiment.ViewMode.android_still_factor(adapter) if case[1] == 2 else Experiment.ViewMode.android_factor(adapter)) if OS.get_name() == "Android" else 1.0
			experiment.controller._refresh_factor()
		if config.has("focus"):
			experiment._focus = Experiment.View.point(config.focus)
			if config.has("distance"): experiment._distance = config.distance
			if plot_cases and case[1] == 0: world._set_view_anchor(config.focus, Vector2(640, 330), 0.8)
		if config.get("animal_eye", false):
			# Character Art IV-C performance view: eye height of the animal group on
			# the station platform, looking across the line of five species.
			var animal_station = world._stations[0] if not world._stations.is_empty() else null
			var group := Vector2(1248, 864)
			if animal_station != null:
				group = animal_station.to_global(Vector2(0, -76))
				experiment.controller._yaw = -animal_station.rotation
			experiment._focus = Experiment.View.point(group, float(config.get("eye_height", 0.50)))
			experiment._distance = float(config.get("distance", 2.2))
			experiment.controller.landscape_lift = 0.05
		if character_art_animals and case[0] in ["near", "crowd", "animal_eye"] and case[1] != 0:
			# Benchmark-only: allocate the first shadow atlas before the measured window.
			experiment.controller._snap = true
			experiment.controller._update_camera(0)
			experiment.view.sync()
			experiment.view.model_lod.update(720, true)
			await AnimalPrewarm.run(experiment.view)
		if config.has("crowd"):
			# A full platform and two boat passengers, the same in C and D, so the
			# camera judges the real look catalogue among many figures. The boat
			# keeps the boat-passenger part of the census in a regular gameplay world.
			var station = world._stations[0] if not world._stations.is_empty() else null
			_place_boat_passengers(world)
			if station != null:
				var platform: Vector2 = _fill_platform(world, station, int(config.crowd))
				if case[1] == 0:
					var safe: Rect2 = world._toolbar.safe_view_rect()
					world._set_view_anchor(platform, safe.position + safe.size * 0.5, float(config.get("zoom", 1.6)))
				experiment._focus = Experiment.View.point(platform, float(config.get("eye_height", 0.55)))
				experiment._distance = float(config.get("distance", 2.8))
			if config.get("eye", false):
				# A true eye-level view: the overview camera normally sits 0.85 of its
				# distance above the focus; a child's eyes need almost none of that.
				# The camera looks along the platform, not across the track, so the
				# waiting train does not hide the crowd.
				experiment.controller.landscape_lift = 0.05
				experiment.controller._yaw = -station.rotation - PI * 0.5 if station != null else 0.0
		if gameplay_cases:
			# Verify the A/B: in C every figure must draw look 0, in D the real catalogue.
			print("BENCH_3D_PEOPLE ", JSON.stringify({"mode": case[0], "reference": PersonLookAssign.reference_only, "variant": PersonLookAssign.variant()}.merged(_look_census(world))))
		if smoke_cases:
			# Ensure locomotive models exist before pre-warming chimneys and locomotives to steady state.
			measure_seconds = 10.0
			experiment.view.sync()
			for _step in 50:
				experiment.view.update_live(0.1, false)
		if close_tune_cases:
			await _apply_close_tune(experiment, config.variant)
		var live_boat: Node2D = null
		if live_boat_cases:
			var adapter := RenderingServer.get_video_adapter_name()
			experiment.controller.render_factor = Experiment.ViewMode.android_factor(adapter) if OS.get_name() == "Android" else 1.0
			experiment.controller._refresh_factor()
			# Screenshots of the 3D boat stay clean; the 2D map keeps its toolbar.
			if live_boat_views: experiment.controller.show_game_toolbar = case[1] == 0
			if case[1] == 0:
				# The map camera is offset by the screen centre and the toolbar,
				# so use the game's own anchor instead of setting `position`.
				var safe: Rect2 = world._toolbar.safe_view_rect()
				world._set_view_anchor(config.get("focus", BoatPreview.BENCH_CENTER), safe.position + safe.size * 0.5, float(config.get("zoom", 1.8)))
			if config.get("pier_lake", false):
				var centre: Vector2 = config.focus
				world._streams.lakes[0] = PackedVector2Array([centre + Vector2(-164, -110), centre + Vector2(164, -110),
					centre + Vector2(164, 110), centre + Vector2(-164, 110)])
				world._streams.refresh()
				world.world_state.notify_edited()
				if config.get("piers", false):
					for bank in [centre + Vector2(-55, -110), centre + Vector2(55, 110)]:
						world._select_tool(world.Toolbar.Action.PIER)
						world._begin_feature(bank)
						world._finish_feature()
						world._cancel_feature()
					if world.piers_at(0).size() != 2:
						push_error("Pier benchmark could not place both piers")
						await dispose(experiment)
						return {}
			if not case[0].begins_with("ref"):
				var at: Vector2 = config.get("boat_at", BoatPreview.BENCH_CENTER)
				var plan: Dictionary = world._boat_placement(at)
				if not plan.valid:
					push_error("Live boat cannot be placed in %s: %s" % [case[0], plan.reason])
					await dispose(experiment)
					return {}
				live_boat = Boat.new()
				live_boat.world = world
				live_boat.position = plan.position
				live_boat.rotation = plan.rotation
				world.add_child(live_boat)
				world._boats.append(live_boat)
				world._settle_boats()
				if config.get("sail", true): live_boat.toggle_mode()
			if config.get("hide_wake", false):
				# The boat still sails and reports its wake; only the drawn 3D
				# mesh is hidden, so the case isolates the wake's render cost.
				var hider := WakeHider.new()
				hider.view = experiment.view
				hider.active = true
				experiment.add_child(hider)
			if config.get("chase", false) and live_boat != null:
				var chase := BoatChase.new()
				chase.view = experiment.view
				chase.boat = live_boat
				experiment.add_child(chase)
			RenderingServer.viewport_set_measure_render_time(experiment.viewport_3d.get_viewport_rid(), true)
		if stream_boat_cases:
			experiment.controller.show_game_toolbar = case[1] == 0
			if case[1] == 0:
				var safe: Rect2 = world._toolbar.safe_view_rect()
				world._set_view_anchor(config.get("focus", StreamBoatFixture.OVERVIEW_FOCUS), safe.position + safe.size * 0.5, float(config.get("zoom", 0.56)))
			elif case[1] == 2 and config.has("follow_boat"):
				var target_boat = world._boats[int(config.follow_boat)]
				experiment.controller.set_mode(2, target_boat.get_instance_id())
			RenderingServer.viewport_set_measure_render_time(experiment.viewport_3d.get_viewport_rid(), true)
		if boat_cases:
			var boat_preview := preload("res://experiments/view3d/boats_preview.gd")
			var adapter := RenderingServer.get_video_adapter_name()
			experiment.controller.render_factor = Experiment.ViewMode.android_factor(adapter) if OS.get_name() == "Android" else 1.0
			experiment.controller._refresh_factor()
			if not case[0].begins_with("base"):
				var rig = boat_preview.new()
				experiment.view.add_child(rig)
				rig.setup(experiment.view, boat_art, world.world_state.lakes[0], boat_preview.BENCH_DOCK)
				rig.play(world, case[0])
		if config.get("opaque_glass", false):
			var glass: StandardMaterial3D = experiment.view.model_lod._glass_material()
			glass.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			glass.albedo_color.a = 1.0
		var model_stats := {}
		var model_runtime: ModelCost.Adaptive
		if model_cases:
			# Freeze resolution across the three variants; no still sharpening or guard.
			experiment.controller.render_factor = Experiment.ViewMode.android_factor(RenderingServer.get_video_adapter_name()) if OS.get_name() == "Android" else 1.25
			experiment.controller._refresh_factor()
			if config.model_variant == "lod":
				model_runtime = ModelCost.Adaptive.new(experiment.view, experiment.controller)
				model_stats = model_runtime.install()
			else: model_stats = ModelCost.install(experiment.view, config.model_variant)
			if model_stats.is_empty():
				await dispose(experiment)
				return {}
		if camera_cases:
			# set_mode applies the game's shadows and viewport size. Diagnostics
			# must override those afterwards, using the same controller API.
			experiment.controller.set_shadows_enabled(config.get("shadows", true))
			if config.get("half_resolution", false):
				experiment.controller.note_motion()
				experiment.controller.render_factor = experiment.controller.current_render_factor() * 0.5
				experiment.controller._refresh_factor()
			if (not config.get("shadows", true) and experiment.view.sun.shadow_enabled) or (config.get("half_resolution", false) and experiment.viewport_3d.size.x >= root.get_visible_rect().size.x):
				push_error("Camera diagnostic did not apply its shadows or resolution")
				await dispose(experiment)
				return {}
		var closure_walkers: Array = []
		if hitch_walk_shader and hitch_gameplay_cases:
			# Two short rows of walkers exercise both shaders in the regular world.
			for i in 4:
				var item := Experiment.Main.Cargo.new()
				item.character_kind = ["person", "person", "cat", "dog"][i]
				world._cargo_layer.add_child(item)
				var start := Vector2(1140 + i * 36, 920)
				item.place(world._cargo_layer, start, false)
				world._cargo.append(item)
				item.walk_to(start + Vector2(260, 20), 45.0)
				closure_walkers.append([item, start])
		if hitch_gameplay_cases:
			# VII-A one-factor switches after set_mode, through the same controller
			# APIs the camera diagnostics use. The viewport scale goes through the
			# render factor, which physically resizes the 3D viewport on every
			# renderer (scaling_3d_scale does not on Compatibility).
			if hitch_shadows >= 0: experiment.controller.set_shadows_enabled(hitch_shadows == 1)
			if hitch_viewport_scale < 0.999:
				# Relative to the original resolution, as in Maintenance VII; a scale of
				# 1 (not requested) keeps the game's own share for the view.
				experiment.controller.render_factor = experiment.controller.original_render_factor() * hitch_viewport_scale
				experiment.controller._refresh_factor()
				var logical := root.get_visible_rect().size
				var expected := Vector2i(maxi(2, roundi(logical.x * experiment.controller.render_factor)), maxi(2, roundi(logical.y * experiment.controller.render_factor)))
				if experiment.viewport_3d != null and experiment.viewport_3d.size != expected:
					push_error("Hitch viewport scale did not resize the 3D viewport: have %s want %s" % [experiment.viewport_3d.size, expected])
					await dispose(experiment)
					return {}
			# Astronomical-sky A/B switches, applied through the game's own
			# APIs after the view exists: light phase, sky mode and the star
			# renderer kind. The sky is snapped so the measurement window
			# starts at the full target visibility, not mid-fade.
			if not sky_bench_datetime.is_empty() and world.sky_state != null:
				world.sky_state.apply_cli_arguments(PackedStringArray(["--sky-datetime=" + sky_bench_datetime]))
			if (not sky_bench_milky_way.is_empty() or not sky_bench_planets.is_empty()) and world.sky_state != null:
				var deep_sky_args := PackedStringArray()
				if not sky_bench_milky_way.is_empty(): deep_sky_args.append("--sky-milky-way=" + sky_bench_milky_way)
				if not sky_bench_planets.is_empty(): deep_sky_args.append("--sky-planets=" + sky_bench_planets)
				world.sky_state.apply_cli_arguments(deep_sky_args)
			if not sky_bench_voice.is_empty() and world.sky_state != null:
				world.sky_state.voice_enabled = sky_bench_voice == "on"
			if not sky_bench_phase.is_empty(): world._set_day_phase(sky_bench_phase)
			if not sky_bench_mode.is_empty() and world.sky_state != null: world.sky_state.sky_mode = sky_bench_mode
			if not sky_bench_weather.is_empty() and world.has_method("_set_weather"):
				world._set_weather(sky_bench_weather)
			if not sky_bench_renderer.is_empty() and experiment.view.astronomical_sky != null:
				# "auto" must resolve through the same device rule the game
				# uses (shader-unsafe devices get the standard fallback);
				# the resolved kind is what the report records.
				sky_renderer_resolved = AstronomicalSky.pick_renderer(sky_bench_renderer, ShadowCompatibility.detect())
				experiment.view.astronomical_sky.set_renderer_kind(sky_renderer_resolved)
			elif experiment.view.astronomical_sky != null and experiment.view.astronomical_sky.renderer_resolved:
				# No renderer switch requested (the game's own auto path):
				# record the kind AstronomicalSky actually resolved at
				# _ready instead of leaving the metadata field empty.
				sky_renderer_resolved = str(experiment.view.astronomical_sky.renderer_kind)
			if (not sky_bench_phase.is_empty() or not sky_bench_mode.is_empty() or not sky_bench_datetime.is_empty() or not sky_bench_weather.is_empty() or not sky_bench_milky_way.is_empty() or not sky_bench_planets.is_empty()) and experiment.view.astronomical_sky != null:
				experiment.view.astronomical_sky.snap_to(world.world_state)
			# II-C automatic cycle (II-C+ production API only): enabling the
			# cycle keeps the manual anchor's progress, then an explicit
			# day_progress places the clock so the measured window straddles
			# a phase boundary (e.g. Evening -> Night). Guarded by
			# has_method so this benchmark also runs on pre-II-C bases.
			if sky_bench_day_auto >= 0 and world.has_method("set_day_auto"):
				world.set_day_auto(sky_bench_day_auto == 1, sky_bench_day_auto_minutes if sky_bench_day_auto_minutes > 0 else -1)
				if sky_bench_day_progress >= 0.0:
					world._day_progress = sky_bench_day_progress
					world.sky_state.time.set_clock_progress(sky_bench_day_progress)
					world._refresh_day_light()
					world._apply_environment()
			# Benchmark-only: automatic seasons next to the day cycle, with a
			# shortened interval so a season change lands inside the window.
			if sky_bench_season_auto_seconds > 0 and world.has_method("_set_season_auto"):
				world.season_cycle_override_seconds = float(sky_bench_season_auto_seconds)
				world._set_season_auto(true)
				world._season_auto_remaining = float(sky_bench_season_auto_seconds)
			if not sky_explorer_scenario.is_empty():
				# Etapa IV scenario setup (before the warmup window, so the
				# first-open work lands in warmup_max_ms and the telescope's
				# own first_open_msec, not in the measured frames).
				if not await _sky_explorer_setup(experiment):
					push_error("Sky Explorer scenario did not run: " + sky_explorer_scenario)
					await dispose(experiment)
					return {}
		if hitch_gameplay_cases and not hitch_no_probes and experiment.viewport_3d != null:
			# Real engine render times for the recorder rows; a renderer that
			# cannot measure GPU time reports -1, which is recorded as-is.
			RenderingServer.viewport_set_measure_render_time(experiment.viewport_3d.get_viewport_rid(), true)
		var press_crops := false
		var hidden_nodes := 0
		if railside_cases or railside_zoom_cases:
			Railside.style = {"s0": 0, "sB": 2, "sBL": 3}[config.variant]
			var rebuild_started := Time.get_ticks_usec()
			await experiment.view.rebuild(world.world_state)
			rebuild_ms = (Time.get_ticks_usec() - rebuild_started) / 1000.0
			experiment.controller._update_camera(0.0)
			var height := root.get_visible_rect().size.y
			experiment.view.model_lod.next_update = 0
			experiment.view.model_lod.update(height, true)
			while experiment.view.model_lod._cursor != 0:
				experiment.view.model_lod.update(height, false)
		if far_cases:
			var variant: String = config.variant
			experiment.view.options.far_thin = 0.7 if variant in ["thin70", "hlod_thin", "trees"] else 0.0
			var canopy := variant.begins_with("hlod") or variant == "trees"
			if variant.begins_with("hlod"):
				push_warning("HLOD v1 (%s) is archived at commit 559a07f; using HLOD v2" % variant)
			experiment.view.options.hlod_distance = hlod_distance if canopy else 0.0
			# A different key every time, so each variant's rebuild is a full (cold) one and the
			# preparation costs are comparable; 0.0001 steps change no tree.
			rebuild_count += 1
			experiment.view.options.hlod_drop = 0.7 + 0.0001 * rebuild_count
			var rebuild_started := Time.get_ticks_usec()
			await experiment.view.rebuild(world.world_state)
			rebuild_ms = (Time.get_ticks_usec() - rebuild_started) / 1000.0
			experiment.controller._update_camera(0.0)
			var height := root.get_visible_rect().size.y
			experiment.view.model_lod.next_update = 0
			experiment.view.model_lod.update(height, true)
			while experiment.view.model_lod._cursor != 0:
				experiment.view.model_lod.update(height, false)
		if landscape_cost_cases and config.variant.begins_with("thin_"):
			experiment.view.options.far_thin = float(config.variant.trim_prefix("thin_")) / 100.0
			await experiment.view.rebuild(world.world_state)
			experiment.controller._update_camera(0.0)
			experiment.view.model_lod.update(root.get_visible_rect().size.y, true)
		elif landscape_cost_cases and (config.variant in ["freeze_lod", "chunks_32", "chunks_64", "unlit_far", "vertex_far", "lambert_far", "noshadow_far"] or config.variant.begins_with("density_")):
			# Cost of the periodic level-of-detail update, and of larger grove batches.
			if config.variant.begins_with("chunks_"):
				experiment.view.options.grove_chunk_cells = int(config.variant.trim_prefix("chunks_"))
				await experiment.view.rebuild(world.world_state)
			experiment.controller._update_camera(0.0)
			experiment.view.model_lod.update(root.get_visible_rect().size.y, true)
			# The thinning and material diagnostics work on the levels the camera has now.
			if config.variant in ["freeze_lod", "unlit_far", "vertex_far", "lambert_far", "noshadow_far"] or config.variant.begins_with("density_"): experiment.view.model_lod.next_update = Time.get_ticks_msec() + 3600000
			if config.variant in ["unlit_far", "vertex_far", "lambert_far", "noshadow_far"] or config.variant.begins_with("density_"):
				if LandscapeCost.apply(experiment.view, config.variant) == 0:
					push_error("Landscape variant did not change any distant batches: " + config.variant)
					await dispose(experiment)
					return {}
		elif landscape_cost_cases and config.variant not in ["base", "scale_75", "scale_50"] and not config.variant.begins_with("thin_"):
			experiment.controller._update_camera(0.0)
			if LandscapeCost.apply(experiment.view, config.variant) == 0:
				push_error("Landscape variant did not change any distant batches: " + config.variant)
				await dispose(experiment)
				return {}
		if cpu_cost_cases:
			world._traffic.slow_frame_step = config.get("slow_step", 1.0 / 20.0)
			var idx: String = config.get("idx", "idx_all")
			if not idx.begins_with("idx_"): idx = "idx_all"
			for flag in ["crossings", "leader", "candidates", "grid_once"]: world._traffic.set("idx_" + flag, idx == "idx_all" or idx == "idx_" + flag.trim_suffix("_once"))
		if render_cost_cases or cpu_cost_cases:
			# One picture size for every variant and no guard or automatic change.
			var adapter := RenderingServer.get_video_adapter_name()
			experiment.controller.render_factor = Experiment.ViewMode.android_factor(adapter) if OS.get_name() == "Android" else 1.0
			experiment.controller._refresh_factor()
			if trunk_cost_cases:
				# `field_heavy` and its relatives end with the style number as well.
				var style_number := int(config.variant.get_slice("_", config.variant.get_slice_count("_") - 1))
				var previous_shore_style: int = experiment.view.options.lake_style
				match scenery_cost_kind:
					"trunk": experiment.view.options.trunk_style = style_number
					"meadow": experiment.view.options.meadow_style = style_number
					"shore": experiment.view.options.lake_style = style_number
					"field": experiment.view.options.field_style = style_number
					"field_heavy", "field_winter":
						experiment.view.options.field_style = style_number
						_only_fields(world)
					"field_press":
						# Here the number says whether crops are pressed, not their style.
						_only_fields(world)
						press_crops = style_number == 1
					"fieldroad":
						experiment.view.options.field_style = style_number
						experiment.view.options.road_style = style_number
				if scenery_cost_kind != "shore":
					for key in ["trunk", "trunk1", "trunk2", "wash1", "wash2", "wash3", "fieldtile"]: experiment.view.scenery._meshes.erase(key)
				await experiment.view.rebuild(world.world_state)
				experiment.view.options.lake_style = previous_shore_style
				hidden_nodes = 1
			elif lod_cost_cases:
				experiment.view.options.silhouette = {"lod_orig": 0.0, "lod_half": 0.5, "lod_full": 1.0}[config.variant]
				experiment.view.model_lod.templates.clear()
				await experiment.view.rebuild(world.world_state)
				hidden_nodes = 1
			else: hidden_nodes = _apply_gpu_variant(experiment, config.variant) if gpu_cost_cases else _hide_render_cost_group(experiment, config.variant)
			if hidden_nodes == 0 and config.variant not in ["base", "paused"]:
				push_error("Render cost variant hid nothing: " + config.variant)
				await dispose(experiment)
				return {}
		if fixed_render_factor > 0.0 and not config.get("half_resolution", false):
			# Renderer comparison: one picture size and no edge smoothing in
			# every build, so a difference in frame times belongs to the
			# renderer and not to fewer pixels or a cheaper material.
			experiment.controller.render_factor = fixed_render_factor
			experiment.controller.render_msaa = Viewport.MSAA_DISABLED
			experiment.viewport_3d.msaa_3d = Viewport.MSAA_DISABLED
			experiment.controller._refresh_factor()
		if gpu_cost_cases and config.variant in ["res_75", "res_50", "fog_res_85", "fog_res_70"]:
			# After the base size (also a fixed one) and its smoothing are in place,
			# so the variants differ in pixel count only.
			experiment.controller.render_factor *= {"res_75": 0.75, "res_50": 0.5, "fog_res_85": 0.85, "fog_res_70": 0.7}[config.variant]
			experiment.controller._refresh_factor()
		var enter_ms := (Time.get_ticks_usec() - enter_started) / 1000.0
		if close_tune_cases and case[1] == 1 and not close_tune_capture.is_empty():
			await _capture_close_tune(experiment, case[0])
		seed(37511)
		if clock == "realtime": world.set_simulation_paused(true)
		var times: Array[float] = []
		var draws := 0.0
		var primitives := 0.0
		var samples: Array = []
		var guard_events: Array = []
		var guard_key: Array = []
		# Memory is read only at the measured window edges, never per frame.
		var video_memory_start := -1
		var memory_static_start := -1
		var steady_video_start := -1
		var steady_static_start := -1
		var car_distance := 0.0
		var train_distance := 0.0
		var shed_hidden_frames := 0
		var shed_departures := 0
		var lod_frozen := false
		var previous_lod_changes: int = experiment.view.model_lod.changes
		# The whole case: the per-frame delta above is for the recorder only.
		var lod_changes_case: int = experiment.view.model_lod.changes
		var recorder: HitchRecorder = null
		var bench_phase_last := ""
		var bench_season_last := ""
		var drive_params := {}
		if hitch_world_cases or hitch_gameplay_cases:
			if not config.get("recorder_off", false):
				recorder = HitchRecorder.new()
				if hitch_gameplay_cases:
					recorder.threshold = hitch_threshold
					recorder.minor_threshold = hitch_minor_threshold
				# E5 uses the flat slow-frame list; the event windows stay for the older profile.
				recorder.record_events = not hitch_gameplay_cases
				# `hitch_no_probes` only applies to the E5 gameplay profile.
				recorder.use_probes = not (hitch_gameplay_cases and hitch_no_probes)
			drive_params = {"wide_distance": config.wide_distance, "close_distance": config.close_distance, "close_focus": config.close_focus, "close_focus3": Experiment.View.point(config.close_focus)} if hitch_world_cases else {}
		var previous := Time.get_ticks_usec()
		var started := previous
		var measured_from := 0
		var warmup_max_ms := 0.0
		var diag_shapes_start := 0
		var diag_variants_start := 0
		var lod_changes_start := 0
		var live_unpaused := false
		var stream_boat_distances: Array[float] = []
		if stream_boat_cases:
			stream_boat_distances.resize(world._boats.size())
			stream_boat_distances.fill(0.0)
		var press_from := Vector2.INF
		var press_ms := 0.0
		var press_longest := 0.0
		if press_crops:
			# A long track laid 150 to 215 s ago, so that part of it rises all the time.
			for k in 260: experiment.view.field_crops.press(Vector2(200 + k * 6, 500), Vector2(206 + k * 6, 500), 9.5, 150.0 + k * 0.25)
		var i := 0
		while (i < warmup + frames if clock == "fixed" else measured_from == 0 or Time.get_ticks_usec() - measured_from < case_seconds * 1000000):
			var boat_before: Vector2 = live_boat.position if live_boat != null else Vector2.ZERO
			var stream_boats_before: Array = world._boats.map(func(b): return b.position) if stream_boat_cases else []
			await get_tree().process_frame
			var elapsed := (Time.get_ticks_usec() - started) / 1000000.0
			if model_runtime != null: model_runtime.update()
			if press_crops:
				# A wheel track beside the followed car, as fast as the car drives.
				var driven = experiment.controller.current_vehicle()
				if driven != null:
					var press_to: Vector2 = driven.transform * Vector2(40.0, 70.0)
					var press_started := Time.get_ticks_usec()
					if press_from != Vector2.INF: experiment.view.field_crops.press(press_from, press_to, 9.5)
					var one := (Time.get_ticks_usec() - press_started) / 1000.0
					if measured_from > 0:
						press_ms += one
						press_longest = maxf(press_longest, one)
					press_from = press_to
			var measuring: bool = i >= warmup if clock == "fixed" else measured_from > 0
			if measuring and config.get("freeze_lod", false) and not lod_frozen:
				experiment.view.model_lod.next_update = Time.get_ticks_msec() + 60000
				lod_frozen = true
			if fog_guard_cases and measuring and config.clear_after > 0 and (Time.get_ticks_usec() - measured_from) / 1000000.0 >= config.clear_after and world.world_state.weather != "clear":
				world._set_weather("clear")
			if measuring and not sky_explorer_scenario.is_empty() and _sky_explorer_node != null and _sky_explorer_node.active:
				# Etapa IV live scenario motion: steady 36 deg/s look-around
				# (360 deg in 10 s) or a fresh centre selection every 0.5 s.
				var t_meas := (Time.get_ticks_usec() - measured_from) / 1000000.0
				if sky_explorer_scenario == "lookaround":
					# Delta on the measured-window clock (the frame-end
					# timestamps would miss most of each frame here).
					var step := 36.0 * clampf(t_meas - _sky_explorer_last_t, 0.0, 0.1)
					_sky_explorer_node.az_deg = fposmod(_sky_explorer_node.az_deg + step, 360.0)
					_sky_explorer_rotated_deg += step
					_sky_explorer_last_t = t_meas
				elif sky_explorer_scenario == "telescope_jupiter" and t_meas >= 2.0 \
						and not _sky_explorer_info.has("planet_tap_frame"):
					_sky_explorer_info["planet_tap_frame"] = i
					var rect: Rect2 = _sky_explorer_node._rects.get("telescope", Rect2())
					_tap_explorer_control(experiment, rect.get_center())
					var telescope = _sky_explorer_node.telescope()
					if telescope != null and telescope.active:
						telescope.field_deg = 0.8
						telescope._refresh(true)
						_sky_explorer_info["telescope"] = {"active": true}
				elif sky_explorer_scenario == "reselect":
					var t_now := (Time.get_ticks_usec() - measured_from) / 1000000.0
					if t_now >= _sky_explorer_next_tick:
						_sky_explorer_next_tick = t_now + 0.5
						_sky_explorer_reselect_tick(experiment)
				elif sky_explorer_scenario == "atlas_glide":
					# Repeated auto-aim between the far-apart pair: a fresh
					# 1.0 s glide every 1.25 s, so most of the window is
					# gliding. No new glide starts within the last 1.5 s,
					# so the final glide is finished when the window ends.
					var t_glide := (Time.get_ticks_usec() - measured_from) / 1000000.0
					if t_glide >= _sky_explorer_next_tick and t_glide < hitch_seconds - 1.5:
						_sky_explorer_next_tick = t_glide + 1.25
						_atlas_glide_tick()
				elif sky_explorer_scenario == "balloon_night":
					var t_bn := (Time.get_ticks_usec() - measured_from) / 1000000.0
					if t_bn >= 30.0 and not bool(_sky_explorer_info.get("looked_down", false)):
						_sky_explorer_info["looked_down"] = true
						_sky_explorer_info["look_down_t"] = snappedf(t_bn, 1)
						_sky_explorer_node.el_deg = -60.0
				elif sky_explorer_scenario == "balloon_flight":
					var t_bf := (Time.get_ticks_usec() - measured_from) / 1000000.0
					if t_bf >= float(_sky_explorer_info.get("next_flight_t", 2.0)) \
							and not bool(_sky_explorer_node.snapshot().get("glide_active", false)):
						var n_f := int(_sky_explorer_info.get("flights", 0))
						var offs: Array = [Vector2(60, 0), Vector2(0, 60), Vector2(-60, 0), Vector2(0, -60), Vector2(45, 45), Vector2(-45, -45)]
						var off: Vector2 = offs[n_f % offs.size()]
						var eye_f: Vector3 = _sky_explorer_node._eye
						_sky_explorer_node.start_balloon_flight(Vector3(eye_f.x + off.x, 0.0, eye_f.z + off.y))
						_sky_explorer_info["flights"] = n_f + 1
						_sky_explorer_info["next_flight_t"] = t_bf + 2.8
				elif sky_explorer_scenario in ["solar_filter", "solar_eclipse"]:
					var t_sf := (Time.get_ticks_usec() - measured_from) / 1000000.0
					if not _sky_explorer_info.has("sun_selection_frame"):
						_sky_explorer_info["sun_selection_frame"] = i
						_sky_explorer_info["sun_selection_t"] = t_sf
						_sky_explorer_node.select_target("sun", false)
					if sky_explorer_scenario == "solar_eclipse" and t_sf >= 2.0 \
							and not _sky_explorer_info.has("press_t"):
						_sky_explorer_info["press_t"] = t_sf
						_solar_eclipse_press(experiment)
					var tel_a = _sky_explorer_node.telescope()
					if tel_a != null:
						if sky_explorer_scenario == "solar_filter" and t_sf >= 2.0 \
								and not bool(_sky_explorer_info.get("iris_opened", false)):
							_sky_explorer_info["iris_opened"] = true
							_sky_explorer_info["iris_t"] = snappedf(t_sf, 1)
							tel_a.open_solar(false)
						if sky_explorer_scenario == "solar_filter" and t_sf >= 2.8 \
								and bool(_sky_explorer_info.get("iris_opened", false)) \
								and not bool(_sky_explorer_info.get("slide_started", false)):
							_sky_explorer_info["slide_started"] = true
							_sky_explorer_info["slide_t"] = snappedf(t_sf, 1)
							_sky_explorer_info["press_t"] = snappedf(t_sf, 1)
							tel_a.start_filter_slide()
						if t_sf >= 30.0 and not bool(_sky_explorer_info.get("detail_toggled_on", false)) \
								and tel_a.solar_detail_toggle_available():
							_sky_explorer_info["detail_toggled_on"] = true
							_sky_explorer_info["detail_on_t"] = snappedf(t_sf, 1)
							tel_a.toggle_solar_detail()
						if t_sf >= 48.0 and bool(_sky_explorer_info.get("detail_toggled_on", false)) \
								and not bool(_sky_explorer_info.get("detail_toggled_off", false)) \
								and bool(tel_a.solar_detail_active):
							_sky_explorer_info["detail_toggled_off"] = true
							tel_a.toggle_solar_detail()
			if measuring and sky_explorer_scenario == "balloon_return" and _sky_explorer_node != null:
				var t_br := (Time.get_ticks_usec() - measured_from) / 1000000.0
				var node_r = _sky_explorer_node
				if t_br >= 14.0 and not bool(_sky_explorer_info.get("exited_once", false)):
					_sky_explorer_info["exited_once"] = true
					_sky_explorer_info["exit_t"] = snappedf(t_br, 1)
					node_r.exit()
				elif bool(_sky_explorer_info.get("exited_once", false)) and not bool(_sky_explorer_info.get("reentered", false)) \
						and t_br >= 16.0:
					if node_r.enter():
						_sky_explorer_info["reentered"] = true
						_sky_explorer_info["reenter_t"] = snappedf(t_br, 1)
						node_r.el_deg = -20.0
				if bool(_sky_explorer_info.get("reentered", false)) and t_br >= 38.0 \
						and not bool(_sky_explorer_info.get("season_flipped", false)):
					_sky_explorer_info["season_flipped"] = true
					_sky_explorer_info["rebuild_t"] = snappedf(t_br, 1)
					if world.has_method("_set_season"):
						world._set_season("winter")
				if t_br >= 54.0 and not bool(_sky_explorer_info.get("exited_twice", false)):
					_sky_explorer_info["exited_twice"] = true
					_sky_explorer_info["exit2_t"] = snappedf(t_br, 1)
					node_r.exit()
			if clock == "fixed" and measuring and measured_from == 0:
				measured_from = previous
				video_memory_start = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
				memory_static_start = int(Performance.get_monitor(Performance.MEMORY_STATIC))
				if activity != null: activity.begin()
			if hitch_world_cases and measuring and measured_from > 0 and case[1] == 1:
				if HitchRecorder.drive(experiment, config.scenario, drive_params, (Time.get_ticks_usec() - measured_from) / 1000000.0):
					experiment.controller.note_motion()
			if config.has("motion"):
				var phase := clampf((Time.get_ticks_usec() - measured_from) / (measure_seconds * 1000000), 0, 1) if measured_from > 0 else 0.0
				if entry_toggles(case[0]):
					# Alternately moves for 1.5 s and stands still for 1.5 s: the
					# picture sharpens and softens as the camera starts and stops.
					var cycle := fmod((Time.get_ticks_usec() - measured_from) / 1000000.0 if measured_from > 0 else 0.0, 3.0)
					if cycle < 1.5:
						experiment.controller.note_motion()
						camera_pose(experiment.controller, config.motion, phase, config.get("focus", Vector2.INF))
				else:
					if config.motion in ["pan", "zoom", "combined", "orbit"] or config.motion.begins_with("railside"): experiment.controller.note_motion()
					camera_pose(experiment.controller, config.motion, phase, config.get("focus", Vector2.INF))
			elif case[0].ends_with("_pan"):
				var phase := float(i) / (warmup + frames - 1) if clock == "fixed" else clampf((Time.get_ticks_usec() - measured_from) / (measure_seconds * 1000000), 0, 1) if measured_from > 0 else 0.0
				var center := Vector2(550 + phase * 1400, 860 + sin(phase * TAU) * 400)
				if case[1] == 0:
					world._camera.position = center
					world._camera.zoom = Vector2.ONE * (0.65 + 0.25 * sin(phase * PI))
					world._camera.force_update_scroll()
				else:
					experiment._focus = Experiment.View.point(center)
					experiment._distance = 18 + sin(phase * PI) * 14
			var sim_started := Time.get_ticks_usec()
			if gameplay_cases and measuring:
				var shed_train = world._trains[-1]
				if shed_train.garage != null and shed_train.is_stopped():
					shed_hidden_frames += 1
					shed_train.garage.tap()
					shed_departures += 1
			var before_cars: Array = world._cars.map(func(car): return car.global_position)
			var before_trains: Array = world._trains.map(func(train): return train.cars[0].global_position)
			if clock == "fixed":
				for train in world._trains: train._process(1.0 / 60.0)
			var train_done := Time.get_ticks_usec()
			if clock == "fixed":
				for feature in world.world_state.features + world.world_state.road_crossings + world.world_state.rail_bridges:
					if feature.has_meta("benchmark_manual_tick"): feature._process(1.0 / 60.0)
			var features_done := Time.get_ticks_usec()
			if clock == "fixed": world._traffic.step(1.0 / 60.0)
			var traffic_done := Time.get_ticks_usec()
			var sim_done := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if measuring:
				for k in world._cars.size(): car_distance += before_cars[k].distance_to(world._cars[k].global_position)
				for k in world._trains.size(): train_distance += before_trains[k].distance_to(world._trains[k].cars[0].global_position)
				if stream_boat_cases:
					for k in mini(stream_boats_before.size(), world._boats.size()):
						stream_boat_distances[k] += stream_boats_before[k].distance_to(world._boats[k].position)
				times.append((now - previous) / 1000.0)
				if activity != null: activity.tick((now - previous) / 1000000.0)
				samples.append({"frame": i, "frame_ms": (now - previous) / 1000.0, "main_update_ms": maxf(0, (_pre_draw_usec - sim_started) / 1000.0), "render_phase_ms": maxf(0, (now - _pre_draw_usec) / 1000.0), "before_step_ms": (sim_started - previous) / 1000.0, "train_ms": (train_done - sim_started) / 1000.0, "features_ms": (features_done - train_done) / 1000.0, "traffic_ms": (traffic_done - features_done) / 1000.0, "simulation_ms": (sim_done - sim_started) / 1000.0, "draw_wait_ms": (now - sim_done) / 1000.0, "sync_camera_ms": experiment.controller.last_sync_ms})
				if sky_explorer_scenario in ["solar_filter", "solar_eclipse"] \
						and _sky_explorer_info.has("sun_selection_frame") \
						and not _sky_explorer_info.has("filter_on_frame"):
					var solar_tel = _sky_explorer_node.telescope()
					if solar_tel != null and solar_tel.filter_state == "on" and solar_tel._solar_disc.visible:
						_sky_explorer_info["filter_on_frame"] = i
						_sky_explorer_info["filter_on_t"] = (now - measured_from) / 1000000.0
						_sky_explorer_info["filter_on_seen"] = true
						_sky_explorer_info["hmi_source"] = solar_tel._solar_tex.get_width() == 2048
						if sky_explorer_scenario == "solar_eclipse":
							_sky_explorer_info["eclipse_jd"] = float(experiment.view.astronomical_sky.telescope_jd())
							_sky_explorer_info["eclipse_silhouette"] = solar_tel._solar_moon_disc.visible
				if sky_explorer_scenario == "telescope_jupiter" \
						and _sky_explorer_info.has("planet_tap_frame") \
						and not _sky_explorer_info.has("planet_draw_frame"):
					var telescope = _sky_explorer_node.telescope()
					if telescope != null and telescope.active and telescope._disc_texture_ready("jupiter") \
							and (telescope._discs["jupiter"] as MeshInstance3D).visible:
						_sky_explorer_info["planet_draw_frame"] = i
						_sky_explorer_info["planet_ctex_ms"] = Probe.total_us("telescope.ctex_load") / 1000.0
						_sky_explorer_info["planet_compressed"] = telescope._planet_textures["jupiter"] is CompressedTexture2D
				if live_boat_cases:
					var sample: Dictionary = samples[-1]
					sample.viewport_cpu_ms = RenderingServer.viewport_get_measured_render_time_cpu(experiment.viewport_3d.get_viewport_rid())
					sample.viewport_gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(experiment.viewport_3d.get_viewport_rid())
					sample.frame_setup_ms = RenderingServer.get_frame_setup_time_cpu()
					if live_boat != null:
						var model = experiment.view._boats.get(live_boat.get_instance_id())
						sample.boat_moved = boat_before.distance_to(live_boat.position)
						sample.boat_speed = live_boat.speed
						sample.boat_wake_state = live_boat.wake_visible
						sample.boat_wake_drawn = model != null and model.get_meta("wake").visible
						sample.boat_lod = int(model.get_meta("lod")) if model != null else -1
				if recorder != null:
					var shown: Dictionary = samples[-1]
					var traffic_delta_ms := 0.0
					if world._traffic != null: traffic_delta_ms = world._traffic.get_process_delta_time() * 1000.0
					var viewport_cpu_ms := -1.0
					var viewport_gpu_ms := -1.0
					if hitch_gameplay_cases and not hitch_no_probes and experiment.viewport_3d != null:
						viewport_cpu_ms = RenderingServer.viewport_get_measured_render_time_cpu(experiment.viewport_3d.get_viewport_rid())
						viewport_gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(experiment.viewport_3d.get_viewport_rid())
					recorder.record((now - measured_from) / 1000000.0, shown.frame_ms, shown.main_update_ms, shown.render_phase_ms, shown.before_step_ms, experiment.view.model_lod.changes, experiment.view.geometry_builds, experiment.controller.frame_guard.level, experiment.viewport_3d.size.x, experiment._focus, experiment._distance, experiment.controller._yaw, shown.get("draw_wait_ms", 0.0), traffic_delta_ms, i, Time.get_unix_time_from_system() * 1000.0, viewport_cpu_ms, viewport_gpu_ms)
					# Day-phase transitions on the recorder's t basis, so slow
					# frames around an automatic-cycle boundary can be located
					# exactly (the first measured frame logs the initial phase).
					var phase_now: String = world._day_phase
					if phase_now != bench_phase_last:
						bench_phase_last = phase_now
						print("BENCH_DAY_PHASE ", JSON.stringify({"mode": case[0], "t": snappedf((now - measured_from) / 1000000.0, 0.01), "phase": phase_now, "progress": world._day_progress if world.has_method("set_day_auto") else -1.0}))
					var season_now: String = str(world._season)
					if season_now != bench_season_last:
						bench_season_last = season_now
						print("BENCH_SEASON ", JSON.stringify({"mode": case[0], "t": snappedf((now - measured_from) / 1000000.0, 0.01), "season": season_now}))
				if hitch_cases:
					var sample: Dictionary = samples[-1]
					sample.lod_changes = experiment.view.model_lod.changes - previous_lod_changes
					sample.primitives = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
					sample.shed_hidden = world._trains[-1].cars.filter(func(car): return not car.visible).size()
					sample.build_ms = experiment.view.last_build_ms
				if smoke_cases:
					var sample: Dictionary = samples[-1]
					sample.smoke_alive = experiment.view.chimney_smoke.alive()
					sample.smoke_in_range = experiment.view.chimney_smoke.in_range()
				if fog_guard_cases or universal_models or gameplay_cases or large_world_cases or close_tune_cases:
					var sample: Dictionary = samples[-1]
					sample.seconds = (now - measured_from) / 1000000.0
					if steady_from > 0.0 and steady_video_start < 0 and sample.seconds >= steady_from:
						steady_video_start = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
						steady_static_start = int(Performance.get_monitor(Performance.MEMORY_STATIC))
					sample.guard_level = experiment.controller.frame_guard.level
					sample.viewport_3d = [experiment.viewport_3d.size.x, experiment.viewport_3d.size.y]
					sample.weather = world.world_state.weather
					var key: Array = [sample.guard_level, sample.viewport_3d, sample.weather]
					if key != guard_key:
						guard_key = key.duplicate(true)
						var event := {"mode": case[0], "seconds": snappedf(sample.seconds, 0.01), "level": sample.guard_level, "viewport_3d": sample.viewport_3d, "weather": sample.weather}
						guard_events.append(event)
						print("BENCH_3D_GUARD ", JSON.stringify(event))
				if far_cases:
					# Trees drawn as real models, groves on the far canopy, and the switch count.
					var far_sample: Dictionary = samples[-1]
					far_sample.trees = experiment.view.model_lod.drawn_trees
					far_sample.hlod_on = experiment.view.model_lod.drawn_hlod
					far_sample.switches = experiment.view.model_lod.hlod_switches
				draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
				primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
				if camera_cases:
					var sample: Dictionary = samples[-1]
					sample.viewport_cpu_ms = RenderingServer.viewport_get_measured_render_time_cpu(experiment.viewport_3d.get_viewport_rid())
					sample.viewport_gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(experiment.viewport_3d.get_viewport_rid())
					sample.frame_setup_ms = RenderingServer.get_frame_setup_time_cpu()
				if people_diagnostic or script_diag:
					var sample: Dictionary = samples[-1]
					sample.viewport_cpu_ms = RenderingServer.viewport_get_measured_render_time_cpu(experiment.viewport_3d.get_viewport_rid())
					sample.viewport_gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(experiment.viewport_3d.get_viewport_rid())
					sample.frame_setup_ms = RenderingServer.get_frame_setup_time_cpu()
					sample.process_ms = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
					sample.draw_calls = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
					sample.primitives = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			else:
				warmup_max_ms = maxf(warmup_max_ms, (now - previous) / 1000.0)
				if clock == "realtime" and elapsed >= warmup_seconds:
					if (live_boat_cases or stream_boat_cases) and not live_unpaused:
						# A short unpaused pre-roll lets traffic and the boat leave
						# their cold start before the measured interval begins.
						world.set_simulation_paused(false)
						live_unpaused = true
					if (live_boat_cases or stream_boat_cases) and elapsed < warmup_seconds + 0.5:
						pass
					else:
						measured_from = now
						video_memory_start = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
						memory_static_start = int(Performance.get_monitor(Performance.MEMORY_STATIC))
						lod_changes_start = experiment.view.model_lod.changes
						if activity != null: activity.begin()
						if not live_boat_cases and not stream_boat_cases: world.set_simulation_paused(config.get("paused", false))
						if config.get("probe", false) or (recorder != null and recorder.use_probes) or people_diagnostic or script_diag:
							Probe.reset()
							Probe.enabled = true
							Probe.detail_enabled = script_diag
						if people_diagnostic or script_diag:
							_start_draw_census(world)
							diag_shapes_start = experiment.view.model_lod.shapes_built
							diag_variants_start = experiment.view.model_lod.variants_built
						if recorder != null:
							recorder.start(experiment.view.model_lod.changes, experiment.view.geometry_builds, experiment.controller.frame_guard.level)
			previous = now
			previous_lod_changes = experiment.view.model_lod.changes
			i += 1
		var video_memory_end := int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		var memory_static_end := int(Performance.get_monitor(Performance.MEMORY_STATIC))
		if _sky_explorer_info.has("filter_on_frame"):
			var first: int = _sky_explorer_info["sun_selection_frame"]
			var last: int = _sky_explorer_info["filter_on_frame"]
			var solar_frames := samples.filter(func(sample: Dictionary) -> bool: return sample.frame >= first and sample.frame <= last)
			var solar_stats := _sample_stats(solar_frames, "frame_ms")
			solar_stats["over_100_ms"] = solar_frames.filter(func(sample: Dictionary) -> bool: return sample.frame_ms > 100.0).size()
			_sky_explorer_info["selection_to_filter"] = solar_stats
		if _sky_explorer_info.has("planet_draw_frame"):
			var first: int = _sky_explorer_info["planet_tap_frame"]
			var last: int = _sky_explorer_info["planet_draw_frame"]
			var planet_frames := samples.filter(func(sample: Dictionary) -> bool: return sample.frame >= first and sample.frame <= last)
			_sky_explorer_info["tap_to_textured_planet"] = _sample_stats(planet_frames, "frame_ms")
		if not sky_explorer_scenario.is_empty():
			_sky_explorer_finalize(experiment)
		# Close the measured window before any failure return: the next profile
		# in the same process must not inherit an enabled probe or its counters.
		if not _draw_census_hooks.is_empty(): _finish_draw_census(case[0])
		var cpu_report := {}
		if Probe.enabled or Probe.detail_enabled:
			Probe.enabled = false
			Probe.detail_enabled = false
			cpu_report = Probe.snapshot()
		if (case.size() <= 3 or gameplay_cases or environment_cases or camera_cases or detail_cases or model_cases or close_tune_cases or christmas_cases or smoke_cases) and not config.get("paused", false) and (car_distance < 1 or train_distance < 1):
			push_error("Benchmark fixture did not exercise moving road and rail traffic: %s cars=%.2f trains=%.2f paused=%s" % [case[0], car_distance, train_distance, world.simulation_paused])
			await dispose(experiment)
			return {}
		var motion := Vector2(car_distance, train_distance)
		if (plot_cases or boat_cases or stream_boat_cases) and (car_distance < 1 or train_distance < 1):
			push_error("Benchmark requires actually moving road and rail traffic")
			await dispose(experiment)
			return {}
		if results.is_empty(): reference_motion = motion
		elif clock == "fixed" and case.size() <= 3 and motion.distance_to(reference_motion) > 0.1:
			push_error("Benchmark traffic diverged across camera modes: %s vs %s" % [motion, reference_motion])
			await dispose(experiment)
			return {}
		times.sort()
		var total := 0.0
		for ms in times: total += ms
		var hitch_stats := {"over_33": 0, "over_40": 0, "over_50": 0, "over_100": 0}
		for ms in times:
			if ms > 33.34: hitch_stats.over_33 += 1
			if ms > 40.0: hitch_stats.over_40 += 1
			if ms > 50.0: hitch_stats.over_50 += 1
			if ms > 100.0: hitch_stats.over_100 += 1
		var sorted_samples := samples.duplicate()
		sorted_samples.sort_custom(func(a, b): return a.frame_ms > b.frame_ms)
		var slowest_frames: Array = []
		for sample in sorted_samples.slice(0, 5):
			slowest_frames.append({"frame": sample.frame, "frame_ms": snappedf(sample.frame_ms, 0.01), "main_update_ms": snappedf(sample.main_update_ms, 0.01), "render_phase_ms": snappedf(sample.render_phase_ms, 0.01), "before_step_ms": snappedf(sample.before_step_ms, 0.01), "draw_wait_ms": snappedf(sample.draw_wait_ms, 0.01)})
		var picture_colors := _picture_colors(experiment.get_viewport())
		var result := {"picture_colors": picture_colors, "clock": clock, "measured_seconds": total / 1000.0, "warmup_max_ms": warmup_max_ms, "fixture": fixture, "spawn_ms": spawn_ms, "enter_ms": enter_ms, "video_memory_bytes": video_memory_end, "car_distance_world": car_distance, "train_distance_world": train_distance, "mode": case[0], "profile": profile_label if profile_label != "" else profile, "viewport_3d": [experiment.viewport_3d.size.x, experiment.viewport_3d.size.y], "msaa": experiment.viewport_3d.msaa_3d, "shadows": experiment.view.sun.shadow_enabled, "shadow_mode": experiment.view.sun.directional_shadow_mode, "shadow_distance": experiment.view.sun.directional_shadow_max_distance, "cars": world._cars.size(), "geometry_build_ms": experiment.view.last_build_ms, "tracks": world.world_state.tracks.size(), "trains": world.world_state.trains.size(), "frames": times.size(), "mean_ms": total / times.size(), "p50_ms": times[times.size() / 2], "p95_ms": times[ceili(times.size() * 0.95) - 1], "p99_ms": times[ceili(times.size() * 0.99) - 1], "max_ms": times[-1], "hitch_stats": hitch_stats, "slowest_frames": slowest_frames, "draw_calls_mean": draws / times.size(), "primitives_mean": primitives / times.size(), "lod_levels": experiment.view.model_lod.levels, "samples": samples}
		if people_diagnostic or script_diag:
			result["diagnostic"] = _people_diagnostic(experiment, samples, diag_shapes_start, diag_variants_start)
			result["draw_census"] = _draw_census.duplicate()
		if people_only:
			# Compact people buffer census and LOD stability for every variant, on PC
			# and Android alike (one short log line; the samples stay on PC only).
			var census := _person_mesh_stats(experiment.view)
			var model_lod = experiment.view.model_lod
			var line := {"mode": case[0], "variant": PersonLookAssign.variant(), "render_scale": experiment.viewport_3d.scaling_3d_scale if experiment.viewport_3d else 1.0, "perf_fixes": PerfFixes.label(), "render_size": [experiment.viewport_3d.size.x, experiment.viewport_3d.size.y] if experiment.viewport_3d else [0, 0], "p50_ms": times[times.size() / 2],
				"lod_changes": model_lod.changes - lod_changes_start, "people": census.people, "people_by_lod": census.people_by_lod,
				"unique_meshes": census.unique_meshes, "unique_by_lod": census.unique_by_lod, "unique_buffers": census.unique_buffers,
				"unique_bytes": census.unique_total_bytes, "instance_bytes": census.instance_total_bytes,
				"shapes": model_lod.person_shape_count(), "variants": model_lod.person_variant_count(), "cache_bytes": model_lod.person_cache_bytes()}
			result["people_mesh"] = line
			print("BENCH_3D_MESH ", JSON.stringify(line))
		if gameplay_cases:
			# One short line per case: the cold 3D preparation, the worst frame while
			# the people were built, and the memory the case left behind.
			var lod = experiment.view.model_lod
			print("BENCH_3D_PREP ", JSON.stringify({"mode": case[0], "spawn_ms": snappedf(spawn_ms, 0.1), "spawn_worst_ms": snappedf(_spawn_worst_ms, 0.1), "build_ms": snappedf(experiment.view.last_build_ms, 0.1), "warmup_max_ms": snappedf(warmup_max_ms, 0.1), "shapes": lod.shapes_built, "variants": lod.variants_built, "shape_ms": snappedf(lod.shape_ms, 0.1), "variant_ms": snappedf(lod.variant_ms, 0.1), "static_mem": OS.get_static_memory_usage(), "video_mem": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)}))
		if not cpu_report.is_empty(): result["cpu"] = cpu_report
		if scenery_cost_kind.begins_with("field"):
			var line := {"mode": case[0], "over": hitch_stats, "max_ms": snappedf(times[-1], 0.1), "p50_ms": snappedf(times[times.size() / 2], 0.01), "build_ms": snappedf(experiment.view.last_build_ms, 0.1), "terrain_ms": snappedf(experiment.view.build_phases.get("scenery_terrain", 0.0), 0.1)}
			if press_crops: line.merge({"press_mean_ms": snappedf(press_ms / times.size(), 0.001), "press_max_ms": snappedf(press_longest, 0.01), "pressed": experiment.view.field_crops.pressed_count(), "rising": experiment.view.field_crops.rising_count()})
			print("BENCH_FIELD ", JSON.stringify(line))
		if painted_cases:
			result.mask_tiles = experiment.view.ground_shadows.nodes.size() if experiment.view.painted_shadows else 0
			result.lod_levels = experiment.view.model_lod.levels if experiment.view.model_lod_enabled else []
			result.lod_changes = experiment.view.model_lod.changes if experiment.view.model_lod_enabled else 0
			result.preparation_slice_ms = experiment.view.longest_slice_ms
		if railside_cases or railside_zoom_cases:
			result.rebuild_ms = rebuild_ms
			result.railside_items = experiment.view.scenery.railside_count
			result.railside_style = Railside.style
			var railside_drawn := _visible_scenery(experiment.view)
			result.visible_multimeshes = railside_drawn.instances
			var over_33 := 0
			var over_40 := 0
			var over_50 := 0
			for sample in samples:
				if sample.frame_ms > 33.34: over_33 += 1
				if sample.frame_ms > 40.0: over_40 += 1
				if sample.frame_ms > 50.0: over_50 += 1
			result.long_33 = over_33
			result.long_40 = over_40
			result.long_50 = over_50
		if far_cases:
			var drawn := _visible_scenery(experiment.view)
			result.visible_multimeshes = drawn.instances
			result.visible_trees = drawn.trees
			result.hlod_nodes = drawn.canopies
			result.hlod_triangles = drawn.canopy_triangles
			result.hlod_build_ms = experiment.view.model_lod.hlod_build_ms
			result.hlod_attach_ms = experiment.view.model_lod.hlod_attach_ms
			result.hlod_parts_ms = experiment.view.scenery.hlod_far_parts_ms
			result.rebuild_ms = rebuild_ms
			result.hlod_switches = experiment.view.model_lod.hlod_switches
			result.hlod_distance = experiment.view.options.hlod_distance
			result.far_thin = experiment.view.options.far_thin
			# Density and frame times around the switches: the zoom runs cross the limit.
			result.lod_changes = experiment.view.model_lod.changes - lod_changes_case
			var switch_ms: Array = []
			var other_ms: Array = []
			var switches_before := -1
			var trees_before := -1
			var drop := 0
			var drop_at_switch := 0
			for sample in samples:
				var switched: bool = switches_before >= 0 and sample.switches != switches_before
				if switched: switch_ms.append(sample.frame_ms)
				else: other_ms.append(sample.frame_ms)
				if trees_before >= 0 and sample.trees >= 0 and sample.trees < trees_before:
					var lost: int = trees_before - sample.trees
					drop = maxi(drop, lost)
					if switched: drop_at_switch = maxi(drop_at_switch, lost)
				switches_before = sample.switches
				trees_before = sample.trees
			result.switch_frames = switch_ms.size()
			result.switch_max_ms = 0.0
			for ms in switch_ms:
				result.switch_max_ms = maxf(result.switch_max_ms, ms)
			result.switch_mean_ms = 0.0
			if not switch_ms.is_empty():
				for ms in switch_ms: result.switch_mean_ms += ms
				result.switch_mean_ms /= switch_ms.size()
			other_ms.sort()
			result.other_max_ms = other_ms[-1] if not other_ms.is_empty() else 0.0
			result.other_p95_ms = other_ms[ceili(other_ms.size() * 0.95) - 1] if not other_ms.is_empty() else 0.0
			result.max_density_drop = drop
			result.switch_density_drop = drop_at_switch
		if universal_models: _guard_windows(samples, case[0], case_seconds)
		if large_world_cases:
			result.guard = [experiment.controller.frame_guard.level, experiment.controller.frame_guard.changes]
			result.windows = _guard_windows(samples, case[0], case_seconds)
		if close_tune_cases:
			result.variant = config.variant
			result.hlod_distance = experiment.view.options.hlod_distance
			result.far_thin_distance = experiment.view.options.far_thin_distance
			result.detail_range = experiment.view.detail_range
			result.adaptive_detail_range = experiment.view.adaptive_detail_range
			result.guard = [experiment.controller.frame_guard.level, experiment.controller.frame_guard.changes]
			result.windows = _guard_windows(samples, case[0], case_seconds)
		if close_tune_cases or scene_breakdown_cases:
			result.breakdown = _scene_breakdown(experiment)
		if gameplay_cases:
			result.guard = [experiment.controller.frame_guard.level, experiment.controller.frame_guard.changes]
			result.shed_hidden_frames = shed_hidden_frames
			result.shed_departures = shed_departures
			result.windows = _guard_windows(samples, case[0], case_seconds)
		if live_boat_cases:
			var moved := 0.0
			var speed_sum := 0.0
			var wake_state := 0
			var wake_drawn := 0
			var wake_toggles := 0
			var last_drawn = null
			var lod_changes := 0
			var last_lod = null
			var cpu_ms := 0.0
			var gpu_ms := 0.0
			var setup_ms := 0.0
			for sample in samples:
				moved += sample.get("boat_moved", 0.0)
				speed_sum += sample.get("boat_speed", 0.0)
				if sample.get("boat_wake_state", false): wake_state += 1
				var drawn: bool = sample.get("boat_wake_drawn", false)
				if drawn: wake_drawn += 1
				if last_drawn != null and drawn != last_drawn: wake_toggles += 1
				last_drawn = drawn
				var level: int = sample.get("boat_lod", -1)
				if last_lod != null and level != last_lod: lod_changes += 1
				last_lod = level
				cpu_ms += sample.get("viewport_cpu_ms", 0.0)
				gpu_ms += sample.get("viewport_gpu_ms", 0.0)
				setup_ms += sample.get("frame_setup_ms", 0.0)
			var frames := maxf(1.0, samples.size())
			result.boat_distance = moved
			if config.get("piers", false):
				result.boat_docked = live_boat != null and live_boat.docked_pier() != null
				if not result.boat_docked or moved < 5.0:
					push_error("The boat did not approach and dock during the pier case")
					await dispose(experiment)
					return {}
			result.boat_speed = speed_sum / frames
			result.boat_wake_frames = wake_state
			result.boat_wake_drawn_frames = wake_drawn
			result.boat_wake_toggles = wake_toggles
			result.boat_lod_changes = lod_changes
			result.boat_lod = last_lod
			result.mean_viewport_cpu_ms = cpu_ms / frames
			result.mean_viewport_gpu_ms = gpu_ms / frames
			result.mean_frame_setup_ms = setup_ms / frames
			result.static_memory_bytes = OS.get_static_memory_usage()
			result.static_memory_peak_bytes = OS.get_static_memory_peak_usage()
			result.engine_static_memory = Performance.get_monitor(Performance.MEMORY_STATIC)
			# The measured interval itself must prove that the boat sailed and
			# that the wake variant really drew (or hid) the wake.
			var minimum_sail := 5.0 if live_boat_views else 20.0
			if live_boat != null and config.get("sail", true) and not live_boat.frozen and moved < minimum_sail:
				push_error("Live boat did not sail in %s: %.1f map units" % [case[0], moved])
				await dispose(experiment)
				return {}
			if case[0] == "sail_wake" and (wake_drawn == 0 or wake_state == 0):
				push_error("Live boat wake was not active in %s" % case[0])
				await dispose(experiment)
				return {}
			if case[0] == "sail_nowake" and wake_drawn != 0:
				push_error("Live boat wake was not hidden in %s" % case[0])
				await dispose(experiment)
				return {}
		if stream_boat_cases:
			var total_boat_distance := 0.0
			var boats_moved := 0
			for d in stream_boat_distances:
				total_boat_distance += d
				if d >= 5.0: boats_moved += 1
			var follow_idx: int = int(config.get("follow_boat", StreamBoatFixture.STERN_BOAT_INDEX))
			var stern_dist: float = stream_boat_distances[follow_idx] if follow_idx < stream_boat_distances.size() else 0.0
			result.boat_distance = total_boat_distance
			result.boat_distances = stream_boat_distances
			result.boats_moved = boats_moved
			result.stern_boat_distance = stern_dist
			if total_boat_distance < 20.0 or boats_moved < 3 or stern_dist < 10.0:
				push_error("Stream boats did not sail enough in %s: total=%.1f moved=%d stern=%.1f" % [case[0], total_boat_distance, boats_moved, stern_dist])
				await dispose(experiment)
				return {}
		if activity != null:
			var verdict: Dictionary = activity.finish()
			result.activity = verdict
			result.scenario_stats = scenario_stats
			# One short line for Android logcat; the full record stays in the report.
			# The guard state and the two window-edge memory readings travel here
			# because the gameplay summary line is kept under the 1024-byte limit.
			# The counters travel on a second line: the combined object no
			# longer fits into one logcat entry.
			print("BENCH_3D_ACTIVITY ", JSON.stringify({"mode": case[0], "profile": result.profile, "scenario": scenario, "perf_fixes": PerfFixes.label(),
				"frame_guard": "off" if frame_guard_disabled else "on", "guard_level": experiment.controller.frame_guard.level,
				"render_scale": experiment.viewport_3d.scaling_3d_scale,
				"render_size": [experiment.viewport_3d.size.x, experiment.viewport_3d.size.y],
				"video_memory_start_bytes": video_memory_start, "video_memory_bytes": video_memory_end,
				"memory_static_start_bytes": memory_static_start, "memory_static_end_bytes": memory_static_end,
				"ok": verdict.ok, "problems": verdict.problems}))
			print("BENCH_3D_ACTIVITY_COUNTERS ", JSON.stringify({"mode": case[0], "counters": verdict.counters}))
			if not verdict.ok:
				# A scenario that did not live would measure nothing: fail the run.
				push_error("Scenario %s activity missing in %s: %s" % [scenario, case[0], ", ".join(verdict.problems)])
				await dispose(experiment)
				return {}
		if steady_from > 0.0:
			result["steady"] = _steady_summary(samples, steady_from)
			var steady: Dictionary = result["steady"]
			steady.video_memory_start_bytes = steady_video_start
			steady.memory_static_start_bytes = steady_static_start
			steady.video_memory_end_bytes = video_memory_end
			steady.memory_static_end_bytes = memory_static_end
		if hitch_walk_shader and hitch_gameplay_cases:
			var travelled := {}
			for walker in closure_walkers:
				var kind: String = walker[0].character_kind
				travelled[kind] = float(travelled.get(kind, 0.0)) + walker[0].position.distance_to(walker[1])
			result.walk_closure = {"person_mode": experiment.view._walk_mode_effective(),
				"animal_mode": experiment.view._animal_walk_mode_effective(),
				"cap": experiment.view._walk_animated_limit(), "travel": travelled}
			print("BENCH_3D_WALK ", JSON.stringify(result.walk_closure))
		if gameplay_cases:
			# Whole-window and steady-window memory travel on their own short line,
			# so the compact BENCH_3D summary stays under the Android log limit.
			print("BENCH_3D_MEM ", JSON.stringify({"mode": case[0], "profile": result.profile,
				"video_start": video_memory_start, "video_end": video_memory_end,
				"static_start": memory_static_start, "static_end": memory_static_end,
				"steady_video_start": steady_video_start, "steady_static_start": steady_static_start,
				"steady_from": steady_from}))
		results.append(result)
		result.weather = world.world_state.weather
		result.season = world.world_state.season
		result.evening = world.world_state.evening
		if christmas_cases:
			result.christmas = world.world_state.christmas_active()
			result.calendar_month = world.world_state.calendar_month
		if smoke_cases:
			result.christmas = world.world_state.christmas_active()
			result.smoke_variant = SmokeVariants.current
			result.smoke_alive = experiment.view.chimney_smoke.alive()
			result.smoke_in_range = experiment.view.chimney_smoke.in_range()
			var in_range_sum := 0.0
			for sample in samples:
				in_range_sum += float(sample.get("smoke_in_range", 0))
			result.smoke_in_range_mean = snappedf(in_range_sum / maxf(1.0, float(samples.size())), 0.1)
			result.case_seconds = case_seconds
			result.model_lod_enabled = experiment.view.model_lod_enabled
			if result.smoke_alive <= 0:
				push_error("Smoke benchmark had no active clouds in %s" % case[0])
				await dispose(experiment)
				return {}
		result.game_ui = game_ui
		if playground_cases: result.playgrounds = config.plot_count
		if garden_cases: result.gardens = config.plot_count
		if forest_cases: result.forest_roads = config.plot_count
		if model_cases:
			result.model_variant = config.model_variant
			result.model_stats = model_stats
		if fog_guard_cases:
			result.case_seconds = case_seconds
			result.clear_after_seconds = config.clear_after
			result.guard = [experiment.controller.frame_guard.level, experiment.controller.frame_guard.changes]
			result.guard_enabled = config.guard
			result.guard_events = guard_events
			result.windows = _guard_windows(samples, case[0], case_seconds)
		if detail_cases:
			result.detail_variant = config.detail_variant
			result.guard = [experiment.controller.frame_guard.level, experiment.controller.frame_guard.changes]
			result.distance_details = experiment.view.distance_details
			result.textured_details = experiment.view.textured_details
		if camera_cases:
			result.camera_motion = config.get("motion", "")
			if render_cost_cases or cpu_cost_cases:
				result.variant = config.variant
				result.hidden = hidden_nodes
				result.repeat = config.repeat
				result.pixels = experiment.viewport_3d.size.x * experiment.viewport_3d.size.y
			result.diagnostic = config.get("diagnostic", false)
			result.closed_primitive_culling = experiment.view.closed_primitive_culling
			result.matte_lighting = experiment.view.matte_lighting
		var summary := result.duplicate()
		summary.erase("samples")
		summary.erase("guard_events")
		summary.erase("windows")
		summary.erase("breakdown")
		summary.erase("cpu")
		summary.erase("hitch_stats")
		summary.erase("slowest_frames")
		summary.erase("draw_census")
		summary.erase("activity")
		summary.erase("scenario_stats")
		# Guard and memory state per case, kept out of the compact log summary:
		# the Android transport cuts a single log entry at 1024 bytes.
		result.frame_guard = "off" if frame_guard_disabled else "on"
		result.guard_level = experiment.controller.frame_guard.level
		result.render_scale = experiment.viewport_3d.scaling_3d_scale
		result.render_size = [experiment.viewport_3d.size.x, experiment.viewport_3d.size.y]
		result.video_memory_start_bytes = video_memory_start
		result.memory_static_start_bytes = memory_static_start
		result.memory_static_end_bytes = memory_static_end
		summary["worst_frame"] = samples.reduce(func(a, b): return a if a.frame_ms > b.frame_ms else b)
		var max_sim := 0.0
		var max_sync := 0.0
		for sample in samples:
			max_sim = maxf(max_sim, sample.simulation_ms)
			max_sync = maxf(max_sync, sample.sync_camera_ms)
		for field in ["simulation_ms", "train_ms", "features_ms", "traffic_ms", "sync_camera_ms", "main_update_ms", "render_phase_ms"]:
			var sum := 0.0
			for sample in samples: sum += sample[field]
			var mean := sum / samples.size()
			summary["mean_" + field] = mean
			result["mean_" + field] = mean
		if camera_cases:
			for field in ["viewport_cpu_ms", "viewport_gpu_ms", "frame_setup_ms"]:
				var sum := 0.0
				for sample in samples: sum += sample[field]
				var mean := sum / samples.size()
				summary["mean_" + field] = mean
				result["mean_" + field] = mean
		summary["max_simulation_ms"] = max_sim
		summary["max_sync_camera_ms"] = max_sync
		result["max_simulation_ms"] = max_sim
		result["max_sync_camera_ms"] = max_sync
		if railside_cases or railside_zoom_cases:
			print("RAILSIDE_CASE ", JSON.stringify({"mode": case[0], "profile": summary.profile, "style": result.get("railside_style", 0),
				"items": result.get("railside_items", 0), "visible_multimeshes": result.get("visible_multimeshes", 0), "rebuild_ms": result.get("rebuild_ms", 0.0),
				"long_33": result.get("long_33", 0), "long_40": result.get("long_40", 0), "long_50": result.get("long_50", 0)}))
			for field in ["railside_items", "railside_style", "visible_multimeshes", "rebuild_ms"]: summary.erase(field)
		if far_cases:
			# Counts that do not fit the 1024-byte Android log entry travel separately.
			print("HLOD_CASE ", JSON.stringify({"mode": case[0], "profile": summary.profile,
				"visible_multimeshes": result.get("visible_multimeshes", 0), "visible_trees": result.get("visible_trees", 0),
				"hlod_nodes": result.get("hlod_nodes", 0), "hlod_triangles": result.get("hlod_triangles", 0),
				"hlod_build_ms": result.get("hlod_build_ms", 0.0), "hlod_attach_ms": result.get("hlod_attach_ms", 0.0),
				"hlod_parts_ms": result.get("hlod_parts_ms", 0.0), "rebuild_ms": result.get("rebuild_ms", 0.0),
				"hlod_switches": result.get("hlod_switches", 0), "lod_changes": result.get("lod_changes", 0),
				"switch_frames": result.get("switch_frames", 0), "switch_max_ms": result.get("switch_max_ms", 0.0),
				"switch_mean_ms": result.get("switch_mean_ms", 0.0), "other_p95_ms": result.get("other_p95_ms", 0.0),
				"other_max_ms": result.get("other_max_ms", 0.0), "max_density_drop": result.get("max_density_drop", 0),
				"switch_density_drop": result.get("switch_density_drop", 0),
				"hlod_distance": result.get("hlod_distance", 0.0), "far_thin": result.get("far_thin", 0.0)}))
			for field in ["visible_multimeshes", "visible_trees", "hlod_nodes", "hlod_triangles", "hlod_build_ms", "hlod_attach_ms", "hlod_parts_ms", "rebuild_ms", "hlod_switches", "hlod_distance", "far_thin", "lod_changes", "switch_frames", "switch_max_ms", "switch_mean_ms", "other_p95_ms", "other_max_ms", "max_density_drop", "switch_density_drop"]:
				summary.erase(field)
		if clock != "fixed":
			for field in ["mean_simulation_ms", "mean_train_ms", "mean_features_ms", "mean_traffic_ms", "max_simulation_ms"]: summary.erase(field)
		if live_boat_cases:
			# The transport line stays under the Android log limit; the full
			# per-frame report is kept by the launcher in its own JSON.
			var main_ms: float = summary.get("mean_main_update_ms", 0.0)
			var render_ms: float = summary.get("mean_render_phase_ms", 0.0)
			for field in ["lod_levels", "shed_hidden_frames", "shed_departures", "p99_ms", "max_sync_camera_ms", "mean_sync_camera_ms",
					"boat_distance", "boat_speed", "boat_wake_frames", "boat_wake_drawn_frames", "boat_wake_toggles", "boat_lod_changes", "boat_lod",
					"mean_viewport_cpu_ms", "mean_viewport_gpu_ms", "mean_frame_setup_ms", "static_memory_bytes", "static_memory_peak_bytes",
					"engine_static_memory", "video_memory_bytes", "mean_main_update_ms", "mean_render_phase_ms", "tracks", "trains", "cars",
					"shadows", "weather", "season", "evening", "game_ui", "guard"]:
				summary.erase(field)
			summary["main_ms"] = snappedf(main_ms, 0.01)
			summary["render_ms"] = snappedf(render_ms, 0.01)
			summary["boat_dist"] = snappedf(result.boat_distance, 0.1)
			summary["boat_spd"] = snappedf(result.boat_speed, 0.01)
			summary["wake_frames"] = result.boat_wake_frames
			summary["wake_drawn"] = result.boat_wake_drawn_frames
			summary["wake_toggles"] = result.boat_wake_toggles
			summary["boat_lod"] = result.boat_lod
			summary["lod_changes"] = result.boat_lod_changes
			summary["cpu_ms"] = snappedf(result.mean_viewport_cpu_ms, 0.01)
			summary["gpu_ms"] = snappedf(result.mean_viewport_gpu_ms, 0.01)
			summary["setup_ms"] = snappedf(result.mean_frame_setup_ms, 0.01)
			summary["mem_static"] = result.static_memory_bytes
			summary["mem_peak"] = result.static_memory_peak_bytes
			summary["mem_perf"] = result.engine_static_memory
			summary["mem_video"] = result.video_memory_bytes
		elif stream_boat_cases:
			var main_ms: float = summary.get("mean_main_update_ms", 0.0)
			var render_ms: float = summary.get("mean_render_phase_ms", 0.0)
			for field in ["lod_levels", "shed_hidden_frames", "shed_departures", "p99_ms", "max_sync_camera_ms", "mean_sync_camera_ms",
					"video_memory_bytes", "mean_main_update_ms", "mean_render_phase_ms", "tracks", "trains", "cars",
					"shadows", "weather", "season", "evening", "game_ui", "guard", "boat_distances", "boat_distance", "stern_boat_distance"]:
				summary.erase(field)
			summary["main_ms"] = snappedf(main_ms, 0.01)
			summary["render_ms"] = snappedf(render_ms, 0.01)
			summary["boat_dist"] = snappedf(result.boat_distance, 0.1)
			summary["boats_moved"] = result.boats_moved
			summary["stern_dist"] = snappedf(result.stern_boat_distance, 0.1)
		if camera_cases:
			# Android truncates a single Godot log message at 1024 bytes. Full
			# frames remain in the app report; keep the transport summary compact.
			for field in ["spawn_ms", "geometry_build_ms", "enter_ms", "warmup_max_ms", "video_memory_bytes", "msaa", "weather", "season", "evening", "shadow_mode", "shadow_distance", "max_sync_camera_ms"]: summary.erase(field)
		if environment_cases or gameplay_cases:
			for field in ["spawn_ms", "geometry_build_ms", "enter_ms", "video_memory_bytes", "msaa", "shadow_mode", "shadow_distance", "mean_sync_camera_ms", "max_sync_camera_ms"]: summary.erase(field)
		if close_tune_cases:
			# Android cuts one log entry at 1024 bytes; the full report keeps the
			# breakdown and every frame.
			for field in ["spawn_ms", "geometry_build_ms", "enter_ms", "warmup_max_ms", "video_memory_bytes", "msaa",
					"shadow_mode", "shadow_distance", "mean_sync_camera_ms", "max_sync_camera_ms", "season", "weather",
					"evening", "game_ui", "tracks", "trains", "cars", "p99_ms", "lod_levels", "fixture"]:
				summary.erase(field)
		if detail_cases:
			for field in ["spawn_ms", "enter_ms", "warmup_max_ms", "mean_main_update_ms", "mean_render_phase_ms", "mean_sync_camera_ms", "max_sync_camera_ms", "season", "weather", "evening", "shadow_mode", "shadow_distance", "msaa"]: summary.erase(field)
		if model_cases:
			for field in ["spawn_ms", "enter_ms", "warmup_max_ms", "geometry_build_ms", "mean_main_update_ms", "mean_render_phase_ms", "mean_sync_camera_ms", "max_sync_camera_ms", "season", "weather", "evening", "shadow_mode", "shadow_distance"]: summary.erase(field)
		# The worst interval travels on its own line, so the summary fits in one
		# log entry on every device.
		if people_diagnostic or script_diag: summary.erase("diagnostic")
		summary.erase("people_mesh")
		if steady_from > 0.0:
			print("BENCH_3D_STEADY ", JSON.stringify({"mode": case[0], "profile": summary.profile, "steady": result.get("steady", {})}))
			summary.erase("steady")
		print("BENCH_3D_WORST ", JSON.stringify({"mode": case[0], "profile": summary.profile, "frame": samples.reduce(func(a, b): return a if a.frame_ms > b.frame_ms else b)}))
		summary.erase("worst_frame")
		summary.hlod_distance = experiment.view.options.hlod_distance
		if JSON.stringify(summary).to_utf8_buffer().size() > 950:
			push_error("3D summary exceeds the Android log transport limit")
			await dispose(experiment)
			return {}
		if hitch_world_cases or hitch_gameplay_cases:
			Probe.enabled = false
			var report: Dictionary = recorder.result() if recorder != null else {}
			if recorder == null:
				var bare := times.duplicate()
				bare.sort()
				report = {"summary": {"frames": bare.size(), "mean_ms": snappedf(summary.mean_ms, 0.01), "p95_ms": snappedf(summary.p95_ms, 0.01), "max_ms": snappedf(summary.max_ms, 0.01)}}
			report.scenario = case[0]
			report.profile = profile_label if profile_label != "" else profile
			report.hitch_threshold_ms = hitch_threshold
			report.hitch_minor_threshold_ms = hitch_minor_threshold
			report.hitch_no_probes = hitch_no_probes and hitch_gameplay_cases
			report.hitch_shadows = hitch_shadows
			report.hitch_walk_limit = hitch_walk_limit
			report.hitch_traffic_paused = hitch_traffic_paused and hitch_gameplay_cases
			report.hitch_viewport_scale = hitch_viewport_scale
			report.hitch_views = hitch_gameplay_views if hitch_gameplay_cases else hitch_scenarios
			report.viewport_3d = [experiment.viewport_3d.size.x, experiment.viewport_3d.size.y]
			report.guard_level = experiment.controller.frame_guard.level
			report.guard = "off" if frame_guard_disabled else "on"
			report.car_distance_world = car_distance
			report.train_distance_world = train_distance
			var out_path: String
			if OS.get_name() == "Android":
				out_path = "/sdcard/Android/data/cz.vlacky.hra.benchmark/files/hitch-%s.json" % case[0]
			elif not hitch_output_dir.is_empty():
				DirAccess.make_dir_recursive_absolute(hitch_output_dir)
				out_path = hitch_output_dir.path_join("hitch-%s.json" % case[0])
			else:
				out_path = "user://hitch-%s.json" % case[0]
			var out_file := FileAccess.open(out_path, FileAccess.WRITE)
			if out_file != null: out_file.store_string(JSON.stringify(report))
			print("BENCH_HITCH_SUMMARY ", JSON.stringify({"scenario": case[0], "threshold": hitch_threshold, "summary": report.summary, "events": report.get("events", []).size(), "slow": report.get("slow", []).size(), "probe_mode": report.get("probe_mode", true), "substeps_source": report.get("substeps_source", "counter"), "viewport_3d": report.viewport_3d, "guard": report.guard_level, "car_distance": snappedf(car_distance, 1.0), "train_distance": snappedf(train_distance, 1.0), "saved": out_file != null}))
		print("BENCH_3D ", JSON.stringify(summary))
		if scenario_cases:
			# Additive JSON only: the log summary must stay under the Android limit.
			result.perf_fixes = PerfFixes.label()
			result.draw_counters = result.activity.counters.get("draw_counters", {})
		if not cpu_report.is_empty():
			var update_total := 0.0
			for sample in samples: update_total += sample.main_update_ms
			_print_cpu_report(case[0], cpu_report, update_total, samples.size())
		if hitch_cases:
			for sample in samples:
				if sample.frame_ms > 80.0: print("BENCH_HITCH ", JSON.stringify({"mode": case[0], "frame": sample}))
		if gameplay_cases and (not live_boat_cases or live_boat_views) and OS.get_name() == "Android":
			# Pausing clears the boat's wake. Freeze the boat first, so the
			# screenshot keeps the last sailing pose and its drawn wake.
			if live_boat_cases and live_boat != null: live_boat.set_process(false)
			if stream_boat_cases:
				for b in world._boats: b.set_process(false)
			world.set_simulation_paused(true)
			print("MODEL_CAPTURE ", case[0])
			await get_tree().create_timer(8.0).timeout
		if scenery_cost_kind == "shore" and OS.get_name() == "Android" and config.repeat == 1:
			world.set_simulation_paused(true)
			print("MODEL_CAPTURE ", case[0])
			await get_tree().create_timer(5.0).timeout
		if close_tune_cases and OS.get_name() == "Android":
			# Same camera for every variant: a picture after the measured interval to compare the look.
			world.set_simulation_paused(true)
			print("MODEL_CAPTURE ", case[0])
			await get_tree().create_timer(5.0).timeout
		if (hybrid_shadow_cases or landscape_cost_cases) and OS.get_name() == "Android" and config.capture:
			world.set_simulation_paused(true)
			print("MODEL_CAPTURE ", case[0])
			await get_tree().create_timer(5.0).timeout
		if painted_cases and (painted_final or config.repeat == 1) and config.detail_variant == "lod" and case[2] in ["train", "car"]:
			world.set_simulation_paused(true)
			print("MODEL_CAPTURE ", case[0])
			await get_tree().create_timer(8.0).timeout
		if universal_models and config.repeat == 1 and config.detail_variant == "models" and case[2] in ["train", "car"]:
			world.set_simulation_paused(true)
			print("MODEL_CAPTURE ", case[0])
			await get_tree().create_timer(8.0).timeout
		if model_cases and config.repeat == 1 and config.model_variant in ["textured", "lod"] and (case[2] != "train" or case[1] == 1):
			# Outside measurement, leave time for a real adb screenshot, then dispose.
			world.set_simulation_paused(true)
			print("MODEL_CAPTURE ", case[0])
			await get_tree().create_timer(10.0).timeout
		if live_boat_cases and not live_boat_views and OS.get_name() == "Android":
			# The launcher reads process memory for this case while the app waits.
			world.set_simulation_paused(true)
			print("MODEL_MEM ", case[0])
			await get_tree().create_timer(3.0).timeout
		await dispose(experiment)
	SmokeVariants.set_current("B")
	SmokeVariants.all_seasons = false
	var extra_report := {}
	if switch_diag and not results.is_empty():
		extra_report["switch_diag"] = await _run_switch_diag(snapshot, scenario if scenario_cases else "")
	if post3d_diag:
		extra_report["post3d_diag"] = await _run_post3d_diag(snapshot)
	var out := {"device": RenderingServer.get_video_adapter_name(), "os": OS.get_name(), "model": OS.get_model_name(), "renderer": renderer_description(), "driver": driver_description(), "vsync": DisplayServer.window_get_vsync_mode(), "fps_cap": Engine.max_fps, "viewport": [root.get_visible_rect().size.x, root.get_visible_rect().size.y], "profile": profile_label if profile_label != "" else profile, "clock": clock, "measure_seconds": measure_seconds if clock == "realtime" else 0, "fixture": fixture, "fixture_stats": fixture_stats, "cases": cases.size(), "warmup": warmup, "method_revision": "shared-view-controller-v6", "character_variant": PersonLookAssign.variant(), "perf_fixes": PerfFixes.label(), "frame_guard": "off" if frame_guard_disabled else "on", "render_scale": render_scale, "animal_model": "C", "animal_crowd": character_art_animals, "method": "Fresh world for each view from one snapshot; realtime warms paused and measures full frames with normal SceneTree processing; fixed uses 1/60 for train, crossings and cars with equal travel guard; intervals include pacing, not GPU time", "results": results}
	if hitch_gameplay_cases or hitch_world_cases:
		out["hitch"] = {"gameplay": hitch_gameplay_cases, "no_probes": hitch_no_probes and hitch_gameplay_cases, "probe_mode": not (hitch_gameplay_cases and hitch_no_probes), "threshold_ms": hitch_threshold, "minor_threshold_ms": hitch_minor_threshold, "seconds": hitch_seconds, "views": hitch_gameplay_views if hitch_gameplay_cases else hitch_scenarios, "shadows": hitch_shadows, "walk_limit": hitch_walk_limit, "traffic_paused": hitch_traffic_paused and hitch_gameplay_cases, "viewport_scale": hitch_viewport_scale, "sky_phase": sky_bench_phase, "sky_mode": sky_bench_mode, "sky_renderer": sky_bench_renderer, "sky_renderer_resolved": sky_renderer_resolved, "day_auto": sky_bench_day_auto == 1, "day_auto_minutes": sky_bench_day_auto_minutes, "day_progress": sky_bench_day_progress, "season_auto_seconds": sky_bench_season_auto_seconds, "sky_datetime": sky_bench_datetime, "sky_weather": sky_bench_weather, "sky_milky_way": sky_bench_milky_way, "sky_planets": sky_bench_planets, "sky_voice": sky_bench_voice, "sky_explorer_scenario": sky_explorer_scenario}
	# The full scenario evidence rides its own metadata line (the hitch
	# block already fills one logcat entry on Android).
	if not sky_explorer_scenario.is_empty(): out["sky_explorer"] = _sky_explorer_info
	if steady_from > 0.0: out["steady_from_s"] = steady_from
	if not extra_report.is_empty(): out.merge(extra_report)
	return out


## --- Etapa IV Sky Explorer harness scenarios (hitch_gameplay only) ---

func _sky_explorer_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _sky_explorer_find(sky: Node, kind: String, body: String) -> Dictionary:
	for entry in sky.visible_sky_objects(true, 3.0):
		var found: Dictionary = entry
		if str(found.get("kind", "")) == kind and str(found.get("body_key", "")) == body:
			return found
	return {}


func _sky_explorer_aim(explorer: Node, descriptor: Dictionary, fov_deg: float) -> void:
	var dir: Vector3 = descriptor.get("dir", Vector3.ZERO)
	if dir.length_squared() <= 0.0:
		return
	explorer.az_deg = fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)
	explorer.el_deg = float(descriptor.get("alt_deg", rad_to_deg(asin(clampf(dir.y, -1.0, 1.0)))))
	explorer.fov_deg = fov_deg
	explorer.update_camera(0.0)


## Taps the screen centre until the wanted object is selected: a point
## object near the aim outranks a constellation (and can outrank a
## planet), and the explorer cycles ranked candidates on repeated taps
## at the same point (SkyExplorer.tap_at), so cycling reaches the
## constellation/planet behind the bright star.
func _sky_explorer_tap_until(explorer: Node, kind: String, body: String) -> bool:
	for tap_index in 10:
		explorer.tap_at(get_tree().root.get_visible_rect().size * 0.5)
		await _sky_explorer_frames(2)
		var sel: Dictionary = explorer.selected
		var matched := false
		if kind == "constellation":
			matched = str(sel.get("id", "")) == "constellation:" + body
		elif kind == "moon":
			matched = str(sel.get("id", "")) == "moon"
		else:
			matched = str(sel.get("kind", "")) == "planet" and str(sel.get("body_key", "")) == body
		if matched:
			return true
	return false


func _sky_explorer_art_count(sky: Node) -> int:
	var layer = sky.constellation_layer if sky != null else null
	return layer.visible_art_count() if layer != null and layer.has_method("visible_art_count") else -1


## --- Celestial Atlas harness scenarios (Etapa P3, hitch_gameplay only) ---

func _atlas_drawn_ids(guide) -> Array:
	var ids: Array = []
	if guide != null:
		for item in guide.last_drawn_markers:
			ids.append(str((item as Dictionary).get("id", "")))
	return ids


func _atlas_first_visible(guide, wanted: Array) -> Dictionary:
	for raw in guide.states_list:
		var st: Dictionary = raw
		if str(st.get("id", "")) in wanted and str(st.get("status", "")) == "visible":
			return st
	return {}


func _atlas_aim_at(explorer: Node, guide, sky: Node, id: String, fov_deg: float) -> bool:
	if guide == null or sky == null:
		return false
	guide.refresh(sky, true, true)
	guide.prepare_live_rotation(sky)
	var aa: Vector2 = guide.live_alt_az(id)
	if aa.x <= 0.0:
		return false
	explorer.az_deg = fposmod(aa.y, 360.0)
	explorer.el_deg = aa.x
	explorer.fov_deg = fov_deg
	explorer.update_camera(0.0)
	return true


func _atlas_glide_tick() -> void:
	var explorer = _sky_explorer_node
	if explorer == null or not explorer.active or _atlas_glide_targets.size() < 2:
		return
	var idx := 1 if _atlas_glide_next_is_b else 0
	_atlas_glide_next_is_b = not _atlas_glide_next_is_b
	var id := str(_atlas_glide_targets[idx])
	explorer.select_target(id, true)
	_atlas_glide_count += 1
	if id not in _atlas_glide_ids:
		_atlas_glide_ids.append(id)


func _sky_explorer_setup(experiment: Node) -> bool:
	_sky_explorer_info = {"scenario": sky_explorer_scenario, "ok": false}
	_sky_explorer_rotated_deg = 0.0
	_sky_explorer_reselect_count = 0
	_sky_explorer_reselect_ids = []
	_sky_explorer_next_tick = 0.0
	_sky_explorer_last_t = 0.0
	_atlas_glide_count = 0
	_atlas_glide_ids = []
	_atlas_glide_targets = []
	_atlas_glide_next_is_b = false
	var explorer = experiment.controller._explorer
	var sky = experiment.view.astronomical_sky
	_sky_explorer_node = explorer
	if explorer == null or sky == null:
		push_error("Sky Explorer scenario without explorer/sky")
		return false
	for i in 300:
		await get_tree().process_frame
		if explorer.entry_shown():
			break
	var enter_started := Time.get_ticks_usec()
	if not explorer.enter():
		push_error("Sky Explorer enter() refused")
		return false
	_sky_explorer_info["enter_call_msec"] = snappedf((Time.get_ticks_usec() - enter_started) / 1000.0, 0.01)
	await _sky_explorer_frames(30)
	_sky_explorer_info["explorer_active"] = explorer.active
	_sky_explorer_info["resolve_calls_start"] = int(explorer.snapshot().get("resolve_calls", 0))
	if not explorer.active:
		return false
	match sky_explorer_scenario:
		"lines":
			sky.set_constellation_lines_mode("all")
			sky.set_constellation_art_mode("selected")
			await _sky_explorer_frames(20)
			var modes: Dictionary = explorer.snapshot().get("constellation", {})
			_sky_explorer_info["lines_mode"] = str(modes.get("lines", ""))
			_sky_explorer_info["art_mode"] = str(modes.get("art", ""))
			_sky_explorer_info["visible_art"] = _sky_explorer_art_count(sky)
			_sky_explorer_info["ok"] = str(modes.get("lines", "")) == "all" and str(modes.get("art", "")) == "selected"
		"leo":
			var desc := {}
			for i in 120:
				desc = _sky_explorer_find(sky, "constellation", "Leo")
				if not desc.is_empty():
					break
				await get_tree().process_frame
			if desc.is_empty():
				push_error("Leo descriptor not above the horizon")
				return false
			_sky_explorer_aim(explorer, desc, 45.0)
			await _sky_explorer_frames(3)
			if not await _sky_explorer_tap_until(explorer, "constellation", "Leo"):
				push_error("Leo selection did not land on the constellation")
				return false
			await _sky_explorer_frames(45)
			_sky_explorer_info["selected_id"] = str(explorer.selected.get("id", ""))
			_sky_explorer_info["selected_kind"] = str(explorer.selected.get("kind", ""))
			_sky_explorer_info["visible_art"] = _sky_explorer_art_count(sky)
			_sky_explorer_info["ok"] = _sky_explorer_info["selected_id"] == "constellation:Leo" and _sky_explorer_info["visible_art"] >= 1
		"all_art":
			sky.set_constellation_art_mode("all")
			await _sky_explorer_frames(90)
			var modes2: Dictionary = explorer.snapshot().get("constellation", {})
			_sky_explorer_info["art_mode"] = str(modes2.get("art", ""))
			_sky_explorer_info["visible_art"] = _sky_explorer_art_count(sky)
			_sky_explorer_info["ok"] = _sky_explorer_info["visible_art"] >= 2
		"lookaround", "reselect":
			_sky_explorer_info["ok"] = explorer.active
		"atlas_markers_off":
			var guide_off = explorer.guide()
			explorer.set_markers_mode("off")
			guide_off.clear_target()
			await _sky_explorer_frames(30)
			_sky_explorer_info["markers_mode"] = explorer.markers_mode()
			_sky_explorer_info["target_id"] = str(guide_off.target_id)
			_sky_explorer_info["atlas_opened"] = bool(explorer.snapshot().get("atlas_open", false))
			_sky_explorer_info["drawn_markers"] = _atlas_drawn_ids(guide_off).size()
			_sky_explorer_info["ok"] = explorer.active and str(_sky_explorer_info["markers_mode"]) == "off" and str(_sky_explorer_info["target_id"]).is_empty() and not bool(_sky_explorer_info["atlas_opened"]) and int(_sky_explorer_info["drawn_markers"]) == 0
		"atlas_markers_symbols", "atlas_markers_names":
			var mode_wanted := "symbols" if sky_explorer_scenario == "atlas_markers_symbols" else "names"
			var guide_m = explorer.guide()
			explorer.set_markers_mode(mode_wanted)
			guide_m.refresh(sky, false, true)
			var st_m := _atlas_first_visible(guide_m, ["moon", "planet:saturn", "planet:jupiter", "planet:mars", "planet:venus", "planet:mercury"])
			if st_m.is_empty():
				push_error("Atlas markers scenario: no visible moon/planet at the pinned instant")
				return false
			var target_m := str(st_m.get("id", ""))
			explorer.select_target(target_m, false)
			if not _atlas_aim_at(explorer, guide_m, sky, target_m, 60.0):
				push_error("Atlas markers scenario: aim at %s failed" % target_m)
				return false
			await _sky_explorer_frames(30)
			var drawn_m := _atlas_drawn_ids(guide_m)
			_sky_explorer_info["markers_mode"] = explorer.markers_mode()
			_sky_explorer_info["target_id"] = target_m
			_sky_explorer_info["target_alt_deg"] = snappedf(float(st_m.get("alt_deg", 0.0)), 0.1)
			_sky_explorer_info["drawn_markers"] = drawn_m.size()
			_sky_explorer_info["drawn_marker_ids"] = drawn_m.slice(0, 12)
			_sky_explorer_info["ok"] = explorer.active and str(_sky_explorer_info["markers_mode"]) == mode_wanted and target_m in drawn_m
		"atlas_open":
			var guide_o = explorer.guide()
			if explorer._atlas_panel == null:
				push_error("Atlas open scenario: no atlas panel bound")
				return false
			explorer.set_markers_mode("names")
			explorer.select_target("planet:saturn", false)
			explorer._atlas_panel.open()
			guide_o.refresh(sky, true, true)
			await _sky_explorer_frames(30)
			var st_o: Dictionary = guide_o.state_of("planet:saturn")
			_sky_explorer_info["markers_mode"] = explorer.markers_mode()
			_sky_explorer_info["target_id"] = str(guide_o.target_id)
			_sky_explorer_info["atlas_opened"] = bool(explorer._atlas_panel.opened)
			_sky_explorer_info["saturn_status"] = str(st_o.get("status", ""))
			_sky_explorer_info["saturn_alt_deg"] = snappedf(float(st_o.get("alt_deg", 0.0)), 0.1)
			_sky_explorer_info["drawn_markers"] = _atlas_drawn_ids(guide_o).size()
			_sky_explorer_info["ok"] = explorer.active and bool(_sky_explorer_info["atlas_opened"]) and str(_sky_explorer_info["target_id"]) == "planet:saturn" and str(_sky_explorer_info["markers_mode"]) == "names"
		"atlas_glide":
			var guide_g = explorer.guide()
			explorer.set_markers_mode("names")
			guide_g.refresh(sky, false, true)
			guide_g.prepare_live_rotation(sky)
			var visible_g: Array = []
			for raw in guide_g.states_list:
				var st_g: Dictionary = raw
				if str(st_g.get("status", "")) == "visible" and str(st_g.get("id", "")) not in ["earth", "sun"]:
					visible_g.append(st_g)
			if visible_g.size() < 2:
				push_error("Atlas glide scenario: fewer than two visible targets")
				return false
			var best_a := ""
			var best_b := ""
			var best_sep := -1.0
			for raw_a in visible_g:
				var sa: Dictionary = raw_a
				var aa_a: Vector2 = guide_g.live_alt_az(str(sa.get("id", "")))
				for raw_b in visible_g:
					var sb: Dictionary = raw_b
					if str(sb.get("id", "")) == str(sa.get("id", "")):
						continue
					var aa_b: Vector2 = guide_g.live_alt_az(str(sb.get("id", "")))
					var sep := absf(rad_to_deg(angle_difference(deg_to_rad(aa_a.y), deg_to_rad(aa_b.y))))
					if sep > best_sep:
						best_sep = sep
						best_a = str(sa.get("id", ""))
						best_b = str(sb.get("id", ""))
			_atlas_glide_targets = [best_a, best_b]
			_sky_explorer_next_tick = 1.25
			explorer.select_target(best_a, true)
			_atlas_glide_count = 1
			_atlas_glide_ids = [best_a]
			_atlas_glide_next_is_b = true
			_sky_explorer_info["markers_mode"] = explorer.markers_mode()
			_sky_explorer_info["glide_targets"] = [best_a, best_b]
			_sky_explorer_info["glide_separation_deg"] = snappedf(best_sep, 0.1)
			_sky_explorer_info["ok"] = explorer.active and bool(explorer.snapshot().get("glide_active", false))
		"atlas_telescope", "atlas_telescope_true", "atlas_telescope_uranus", "atlas_telescope_neptune_true":
			var guide_t = explorer.guide()
			if explorer._atlas_panel == null:
				push_error("Atlas telescope scenario: no atlas panel bound")
				return false
			explorer.set_markers_mode("names")
			guide_t.refresh(sky, true, true)
			var tel_id := ""
			# atlas_telescope_true drives the REAL player path: an
			# eligible detail planet only (never the Moon fallback),
			# through the atlas hand-over into its detail, then the rim
			# toggle back to the true view at the hand-over field.
			var candidates: Array = ["planet:saturn", "planet:jupiter", "planet:venus", "planet:mars", "planet:mercury"] \
				if sky_explorer_scenario == "atlas_telescope_true" \
				else ["planet:uranus"] if sky_explorer_scenario == "atlas_telescope_uranus" \
				else ["planet:neptune"] if sky_explorer_scenario == "atlas_telescope_neptune_true" \
				else ["planet:saturn", "moon"]
			for candidate in candidates:
				var st_c: Dictionary = guide_t.state_of(candidate)
				if not st_c.is_empty() and bool(st_c.get("telescope_ok", false)):
					tel_id = candidate
					break
			if tel_id.is_empty():
				push_error("Atlas telescope scenario: no eligible %s telescope-ready at the pinned instant" % ("named planet" if sky_explorer_scenario in ["atlas_telescope_uranus", "atlas_telescope_neptune_true"] else "detail planet" if sky_explorer_scenario == "atlas_telescope_true" else "Saturn/Moon"))
				return false
			var st_t: Dictionary = guide_t.state_of(tel_id)
			explorer.select_target(tel_id, false)
			explorer._atlas_panel.open()
			_sky_explorer_info["atlas_was_opened"] = bool(explorer._atlas_panel.opened)
			var opened_t: bool = explorer.open_telescope_for_atlas(tel_id)
			if not opened_t:
				push_error("Atlas telescope open refused for %s" % tel_id)
				return false
			if sky_explorer_scenario in ["atlas_telescope_true", "atlas_telescope_neptune_true"]:
				var tel_pre = explorer.telescope()
				var tel_body := tel_id.trim_prefix("planet:")
				if tel_pre == null or not tel_pre.detail_active or str(tel_pre.detail_body) != tel_body:
					push_error("%s: atlas hand-over did not enter the %s detail" % [sky_explorer_scenario, tel_body])
					return false
				if not tel_pre.toggle_detail():
					push_error("%s: rim toggle did not leave the detail" % sky_explorer_scenario)
					return false
				var snap_pre: Dictionary = tel_pre.snapshot()
				var expected_field := float(tel_pre.full_eyepiece_field_deg())
				if str(snap_pre.get("target_id", "")) != tel_id or bool(snap_pre.get("detail", true)) \
						or str(snap_pre.get("detail_toggle", "")) != tel_body \
						or absf(float(snap_pre.get("field_deg", -1.0)) - expected_field) > 0.02:
					push_error("%s: true view after toggle mismatch (snap=%s expected_field=%.3f)" % [sky_explorer_scenario, str(snap_pre), expected_field])
					return false
			elif sky_explorer_scenario == "atlas_telescope_uranus":
				var tel_u = explorer.telescope()
				if tel_u == null or not tel_u.detail_active or str(tel_u.detail_body) != "uranus":
					push_error("atlas_telescope_uranus: atlas hand-over did not enter the uranus detail")
					return false
			await _sky_explorer_frames(45)
			explorer.update_camera(0.0)
			await _sky_explorer_frames(10)
			var tel_node = explorer.telescope()
			var snap_t: Dictionary = tel_node.snapshot() if tel_node != null else {}
			if sky_explorer_scenario in ["atlas_telescope_uranus", "atlas_telescope_neptune_true"] \
					and not bool(snap_t.get("outer_point_visible_in_eyepiece", false)):
				push_error("%s: outer planet point/disc not visible inside the eyepiece at sampling time (snap=%s)" % [sky_explorer_scenario, str(snap_t)])
				return false
			_sky_explorer_info["markers_mode"] = explorer.markers_mode()
			_sky_explorer_info["target_id"] = tel_id
			_sky_explorer_info["target_alt_deg"] = snappedf(float(st_t.get("alt_deg", 0.0)), 0.1)
			# Compact telescope evidence only: the full snapshot travels in
			# telescope_end (finalize); duplicating both overflows the
			# 1024-byte logcat line on Android.
			_sky_explorer_info["telescope"] = {"active": bool(snap_t.get("active", false)), "target_id": str(snap_t.get("target_id", "")), "sun_blocked": bool(snap_t.get("sun_blocked", true)), "detail": bool(snap_t.get("detail", false)), "detail_body": str(snap_t.get("detail_body", "")), "detail_toggle": str(snap_t.get("detail_toggle", "")), "outer_point_visible_in_eyepiece": bool(snap_t.get("outer_point_visible_in_eyepiece", false))}
			_sky_explorer_info["ok"] = bool(_sky_explorer_info["atlas_was_opened"]) and bool(snap_t.get("active", false)) and not bool(snap_t.get("sun_blocked", true)) and str(snap_t.get("target_id", "")).contains(tel_id.trim_prefix("planet:"))
		"telescope_moon", "telescope_jupiter", "telescope_saturn_detail":
			var kind := "moon" if sky_explorer_scenario == "telescope_moon" else "planet"
			var body := "moon" if sky_explorer_scenario == "telescope_moon" else ("jupiter" if sky_explorer_scenario == "telescope_jupiter" else "saturn")
			var desc2 := {}
			for i in 120:
				desc2 = _sky_explorer_find(sky, kind, body)
				if not desc2.is_empty():
					break
				await get_tree().process_frame
			if desc2.is_empty():
				var seen_bodies: Array = []
				for entry in sky.visible_sky_objects(true, 3.0):
					var seen: Dictionary = entry
					if str(seen.get("kind", "")) in ["planet", "moon"]:
						seen_bodies.append("%s:%s@%.1f" % [str(seen.get("kind", "")), str(seen.get("body_key", "")), float(seen.get("alt_deg", 0.0))])
				var jd_now := float(sky.state.resolve_jd_utc()) if sky.state != null else 0.0
				push_error("Telescope target %s not found (jd=%.5f bodies=%s)" % [body, jd_now, ",".join(seen_bodies)])
				return false
			_sky_explorer_info["target_alt_deg"] = snappedf(float(desc2.get("alt_deg", 0.0)), 0.1)
			_sky_explorer_aim(explorer, desc2, 45.0)
			await _sky_explorer_frames(3)
			if not await _sky_explorer_tap_until(explorer, kind, body):
				push_error("Telescope target selection did not land on %s" % body)
				return false
			await _sky_explorer_frames(10)
			_sky_explorer_info["selected_id"] = str(explorer.selected.get("id", ""))
			if sky_explorer_scenario == "telescope_jupiter":
				# Open inside the measured window to include the cold texture.
				_sky_explorer_info["ok"] = true
				print("BENCH_SKY_EXPLORER ", JSON.stringify(_sky_explorer_info))
				return true
			if not explorer.open_telescope():
				push_error("Telescope open refused")
				return false
			var tel = explorer.telescope()
			if sky_explorer_scenario == "telescope_moon":
				tel.field_deg = 1.2
			if tel.has_method("_refresh"):
				tel._refresh(true)
			if sky_explorer_scenario == "telescope_saturn_detail":
				tel.enter_detail("saturn")
			await _sky_explorer_frames(45)
			explorer.update_camera(0.0)
			await _sky_explorer_frames(10)
			var snap: Dictionary = tel.snapshot()
			_sky_explorer_info["telescope"] = snap
			# Open shutter required: sun_blocked closes the iris (the
			# closed-shutter symbol is overlay, not scene content).
			var shutter_open := not bool(snap.get("sun_blocked", true))
			if sky_explorer_scenario == "telescope_saturn_detail":
				_sky_explorer_info["ok"] = bool(snap.get("active", false)) and shutter_open and bool(snap.get("detail", false)) and str(snap.get("detail_body", "")) == "saturn"
			else:
				_sky_explorer_info["ok"] = bool(snap.get("active", false)) and shutter_open and str(snap.get("target_id", "")).contains(body)
		"telescope_free":
			# True view, no tracked target, no planet in the field:
			# covers the untracked toggle path (item 4) at no target.
			var guide_free = explorer.guide()
			if guide_free == null:
				push_error("Free telescope scenario: no guide")
				return false
			guide_free.refresh(sky, true, true)
			guide_free.clear_target()
			explorer._clear_selection()
			var free_dirs: Array = []
			for gid in ["sun", "moon", "planet:mercury", "planet:venus", "planet:mars", "planet:jupiter", "planet:saturn"]:
				var gst_f: Dictionary = guide_free.state_of(gid)
				if not gst_f.is_empty() and gst_f.get("dir") is Vector3:
					free_dirs.append((gst_f["dir"] as Vector3).normalized())
			var free_az := 0.0
			var free_el := 25.0
			var free_best := -1.0
			for iaz in 24:
				for el_try in [15.0, 25.0, 40.0]:
					var az_try := float(iaz) * 15.0
					var az_r := deg_to_rad(az_try)
					var el_r := deg_to_rad(el_try)
					var aim_try := Vector3(sin(az_r) * cos(el_r), sin(el_r), -cos(az_r) * cos(el_r))
					var min_sep := 180.0
					for dvec in free_dirs:
						min_sep = minf(min_sep, rad_to_deg(aim_try.angle_to(dvec as Vector3)))
					if min_sep > free_best:
						free_best = min_sep
						free_az = az_try
						free_el = el_try
			if free_best < 9.0:
				push_error("Free telescope scenario: no aim clear of Sun/planets (best separation %.1f deg)" % free_best)
				return false
			explorer.az_deg = free_az
			explorer.el_deg = free_el
			if not explorer.open_telescope():
				push_error("Free telescope open refused")
				return false
			await _sky_explorer_frames(20)
			explorer.update_camera(0.0)
			await _sky_explorer_frames(10)
			var tel_free = explorer.telescope()
			var snap_free: Dictionary = tel_free.snapshot() if tel_free != null else {}
			_sky_explorer_info["markers_mode"] = explorer.markers_mode()
			_sky_explorer_info["target_id"] = str(snap_free.get("target_id", ""))
			_sky_explorer_info["target_alt_deg"] = snappedf(free_el, 0.1)
			_sky_explorer_info["free_aim_separation_deg"] = snappedf(free_best, 0.1)
			_sky_explorer_info["telescope"] = {"active": bool(snap_free.get("active", false)), "target_id": str(snap_free.get("target_id", "")), "sun_blocked": bool(snap_free.get("sun_blocked", true)), "detail": bool(snap_free.get("detail", false)), "detail_body": str(snap_free.get("detail_body", "")), "detail_toggle": str(snap_free.get("detail_toggle", ""))}
			var free_ok := bool(snap_free.get("active", false)) and str(snap_free.get("target_id", "x")).is_empty() \
				and not bool(snap_free.get("detail", true)) and str(snap_free.get("detail_toggle", "x")).is_empty() \
				and not bool(snap_free.get("sun_blocked", true))
			if not free_ok:
				push_error("Free telescope scenario: unexpected telescope state (snap=%s)" % str(snap_free))
				return false
			_sky_explorer_info["ok"] = free_ok
		"balloon_night":
			explorer.el_deg = 20.0
			explorer.update_camera(0.0)
			_sky_explorer_info["balloon_eye_y"] = snappedf(float(explorer._eye.y), 0.1)
			_sky_explorer_info["ok"] = explorer.active
		"balloon_flight":
			explorer.el_deg = -25.0
			explorer.fov_deg = 60.0
			_sky_explorer_info["flights"] = 0
			_sky_explorer_info["next_flight_t"] = 2.0
			_sky_explorer_info["ok"] = explorer.active
		"sun_day":
			var desc_sun := _sky_explorer_find(sky, "sun", "sun")
			if desc_sun.is_empty():
				push_error("sun_day scenario: Sun not visible at the pinned instant")
				return false
			explorer.select_target("sun", false)
			_sky_explorer_aim(explorer, desc_sun, 60.0)
			await _sky_explorer_frames(10)
			_sky_explorer_info["selected_id"] = str(explorer.selected.get("id", ""))
			_sky_explorer_info["sun_alt_deg"] = snappedf(float(desc_sun.get("alt_deg", 0.0)), 0.1)
			_sky_explorer_info["ok"] = explorer.active and str(explorer.selected.get("id", "")) == "sun"
		"balloon_return":
			explorer.el_deg = -20.0
			explorer.update_camera(0.0)
			_sky_explorer_info["ok"] = explorer.active
		"solar_filter", "solar_eclipse":
			explorer._ensure_telescope()
			# Selection, iris/filter open and the eclipse jump are all
			# triggered from the measured loop.
			if sky_explorer_scenario == "solar_eclipse":
				experiment.world.set_simulation_paused(false)
				var panel = explorer._atlas_panel
				for i in 60:
					if panel != null:
						break
					await get_tree().process_frame
					panel = explorer._atlas_panel
				if panel == null:
					push_error("solar_eclipse scenario: atlas panel unavailable")
					return false
				panel.open()
				if not panel.opened:
					push_error("solar_eclipse scenario: atlas panel did not open")
					return false
			_sky_explorer_info["ok"] = explorer.active
		_:
			push_error("Unknown sky explorer scenario: " + sky_explorer_scenario)
			return false
	print("BENCH_SKY_EXPLORER ", JSON.stringify(_sky_explorer_info))
	return bool(_sky_explorer_info.get("ok", false))


func _solar_eclipse_press(experiment: Node) -> void:
	var panel = _sky_explorer_node._atlas_panel
	panel._sync_layout()
	var rect: Rect2 = panel.eclipse_rect()
	if rect.size.x <= 0.0:
		push_error("solar_eclipse scenario: no eclipse button")
		return
	_tap_explorer_control(experiment, rect.get_center())


func _tap_explorer_control(experiment: Node, point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 31
		touch.position = point
		touch.pressed = pressed
		experiment.controller._input(touch)


func _sky_explorer_reselect_tick(experiment: Node) -> void:
	var explorer = _sky_explorer_node
	var sky = experiment.view.astronomical_sky
	if explorer == null or sky == null or not explorer.active:
		return
	var pool: Array = []
	for entry in sky.visible_sky_objects(true, 3.0):
		var desc: Dictionary = entry
		if float(desc.get("alt_deg", 0.0)) > 12.0:
			pool.append(desc)
	if pool.is_empty():
		return
	var picked_desc: Dictionary = pool[_sky_explorer_reselect_count % pool.size()]
	_sky_explorer_aim(explorer, picked_desc, 45.0)
	var picked: Dictionary = explorer.tap_at(explorer._size * 0.5)
	var picked_id := str(picked.get("id", ""))
	if not picked_id.is_empty():
		_sky_explorer_reselect_count += 1
		if picked_id not in _sky_explorer_reselect_ids:
			_sky_explorer_reselect_ids.append(picked_id)


## Bright samples inside the telescope eyepiece circle of the raw
## 3D picture (-1 when the picture or geometry is unavailable).
## The sample source is the telescope SubViewport texture sampled
## BEFORE the 2D frame/mask/shutter overlay: a bright eyepiece ring,
## magnifier glyph or closed-shutter symbol in the composite window
## picture must never pass as drawn scene content (review P2). A
## real telescope view can still be almost black (a true-size
## Jupiter is a small bright disc in a 0.8-degree field), so the
## global picture_colors blank check cannot judge it; this count is
## the telescope-scenario evidence that the 3D view itself drew
## something. Sampling is dense (about 180 steps across the
## diameter) so a disc far smaller than the picture_colors grid hits.
func _eyepiece_bright_samples(telescope: Node) -> int:
	if telescope == null or not telescope.has_method("eyepiece_texture") or not telescope.has_method("eyepiece_geometry"):
		return -1
	var texture: Texture2D = telescope.eyepiece_texture()
	var image := texture.get_image() if texture != null else null
	if image == null or image.is_empty():
		return -1
	var explorer = _sky_explorer_node
	if explorer == null or not explorer.has_method("_to_viewport_point"):
		return -1
	var geo: Dictionary = telescope.eyepiece_geometry()
	var center_logical: Vector2 = geo.get("center", Vector2.ZERO)
	var radius_logical := float(geo.get("radius", 0.0))
	if radius_logical <= 0.0:
		return -1
	# Eyepiece circle mapped into SubViewport pixels with the
	# explorer's own logical->viewport conversion (edge point gives
	# the radius under the same scale, no aspect assumption).
	var center_px: Vector2 = explorer._to_viewport_point(center_logical)
	var edge_px: Vector2 = explorer._to_viewport_point(center_logical + Vector2(radius_logical, 0.0))
	var radius_px := center_px.distance_to(edge_px)
	if radius_px <= 0.0:
		return -1
	var step := maxi(1, int(radius_px / 90.0))
	var bright := 0
	var y := int(center_px.y - radius_px)
	while y <= center_px.y + radius_px:
		var x := int(center_px.x - radius_px)
		while x <= center_px.x + radius_px:
			if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height() and Vector2(x, y).distance_to(center_px) <= radius_px:
				var color := image.get_pixel(x, y)
				if maxf(color.r, maxf(color.g, color.b)) > 0.25:
					bright += 1
			x += step
		y += step
	return bright


func _sky_explorer_finalize(experiment: Node) -> void:
	var explorer = _sky_explorer_node
	_sky_explorer_info["explorer_active_end"] = explorer.active if explorer != null else false
	var sky = experiment.view.astronomical_sky
	_sky_explorer_info["visible_art_end"] = _sky_explorer_art_count(sky)
	var voice = explorer.voice_node() if explorer != null and explorer.has_method("voice_node") else null
	if voice != null:
		_sky_explorer_info["voice_started"] = int(voice.get("_started"))
		var requests = voice.get("load_requests")
		_sky_explorer_info["voice_load_requests"] = int(requests) if requests != null else -1
	if sky_explorer_scenario == "lookaround":
		_sky_explorer_info["rotated_deg"] = snappedf(_sky_explorer_rotated_deg, 0.1)
		_sky_explorer_info["ok"] = _sky_explorer_rotated_deg >= 300.0 and explorer.active
	elif sky_explorer_scenario == "reselect":
		_sky_explorer_info["reselect_count"] = _sky_explorer_reselect_count
		_sky_explorer_info["reselect_distinct_ids"] = _sky_explorer_reselect_ids.slice(0, 12)
		_sky_explorer_info["ok"] = _sky_explorer_reselect_count >= 5 and _sky_explorer_reselect_ids.size() >= 3 and explorer.active
	elif sky_explorer_scenario.begins_with("telescope_") or sky_explorer_scenario in ["atlas_telescope", "atlas_telescope_true", "atlas_telescope_uranus", "atlas_telescope_neptune_true"]:
		var tel = explorer.telescope() if explorer != null else null
		if tel != null:
			# Compact end evidence for every telescope scenario: only
			# the fields the wrappers check. The full snapshot overflows
			# the 1024-byte logcat line on Android (VIEW3D_META_EXPLORER,
			# about 1086 bytes for the outer planets) and can arrive
			# truncated and unparseable; keep the line below 900 bytes.
			var end_snap: Dictionary = tel.snapshot()
			var end_compact := {}
			for key in ["active", "target_id", "detail", "detail_body", "detail_toggle", "sun_blocked", "field_deg", "outer_point_visible_in_eyepiece"]:
				if end_snap.has(key):
					end_compact[key] = end_snap[key]
			_sky_explorer_info["telescope_end"] = end_compact
			_sky_explorer_info["eyepiece_bright"] = _eyepiece_bright_samples(tel)
			if sky_explorer_scenario in ["atlas_telescope_uranus", "atlas_telescope_neptune_true"]:
				var end_ok := bool((_sky_explorer_info["telescope_end"] as Dictionary).get("outer_point_visible_in_eyepiece", false))
				_sky_explorer_info["ok"] = bool(_sky_explorer_info.get("ok", false)) and end_ok
				if not end_ok:
					push_error("%s: outer planet point/disc not visible inside the eyepiece at end sampling" % sky_explorer_scenario)
	if sky_explorer_scenario.begins_with("atlas_") and explorer != null:
		var guide_f = explorer.guide() if explorer.has_method("guide") else null
		var snap_f: Dictionary = explorer.snapshot()
		_sky_explorer_info["markers_mode_end"] = str(snap_f.get("markers_mode", ""))
		_sky_explorer_info["atlas_open_end"] = bool(snap_f.get("atlas_open", false))
		_sky_explorer_info["target_id_end"] = str(snap_f.get("target_id", ""))
		_sky_explorer_info["glide_active_end"] = bool(snap_f.get("glide_active", false))
		_sky_explorer_info["resolve_calls_end"] = int(snap_f.get("resolve_calls", 0))
		_sky_explorer_info["drawn_markers_end"] = _atlas_drawn_ids(guide_f).size() if guide_f != null else -1
		if sky_explorer_scenario == "atlas_glide":
			_sky_explorer_info["glide_count"] = _atlas_glide_count
			_sky_explorer_info["glide_ids"] = _atlas_glide_ids.slice(0, 12)
			_sky_explorer_info["ok"] = _atlas_glide_count >= 5 and not bool(_sky_explorer_info["glide_active_end"]) and explorer.active
	if sky_explorer_scenario in ["solar_filter", "solar_eclipse"]:
		_sky_explorer_info["ok"] = _sky_explorer_info.get("hmi_source", false) \
			and (sky_explorer_scenario != "solar_eclipse" or _sky_explorer_info.get("eclipse_silhouette", false))
	if sky_explorer_scenario == "telescope_jupiter":
		_sky_explorer_info["ok"] = _sky_explorer_info.get("planet_compressed", false)
	var end_line := JSON.stringify(_sky_explorer_info)
	if end_line.to_utf8_buffer().size() > 900:
		push_error("BENCH_SKY_EXPLORER_END line is %d bytes (limit 900): sky_explorer metadata must shrink before it truncates in logcat" % end_line.to_utf8_buffer().size())
	print("BENCH_SKY_EXPLORER_END ", end_line)


static func _node_draw_key(item: Node) -> String:
	var script: Script = item.get_script()
	if script != null:
		var file: String = script.resource_path.get_file()
		if not file.is_empty(): return file
		var parent := item.get_parent()
		var parent_script: Script = parent.get_script() if parent != null else null
		var parent_file: String = parent_script.resource_path.get_file() if parent_script != null else ""
		return (parent_file + "#inner") if not parent_file.is_empty() else item.get_class()
	var parent := item.get_parent()
	var parent_script: Script = parent.get_script() if parent != null else null
	var parent_file: String = parent_script.resource_path.get_file() if parent_script != null else ""
	return (parent_file + "#" + item.get_class()) if not parent_file.is_empty() else item.get_class()


## The probe report in several short log lines (Android cuts a line at 1024
## bytes): one header, then groups of probes as [inclusive ms, exclusive ms,
## calls, longest call ms], all summed over the measured frames.
func _start_draw_census(world: Node) -> void:
	_draw_census = {}
	for item in world.find_children("*", "Node2D", true, false):
		var key := _node_draw_key(item)
		var hook := func(): _draw_census[key] = _draw_census.get(key, 0) + 1
		item.draw.connect(hook)
		_draw_census_hooks.append([item, hook])


func _finish_draw_census(mode_name: String) -> void:
	for entry in _draw_census_hooks:
		if is_instance_valid(entry[0]) and entry[0].draw.is_connected(entry[1]): entry[0].draw.disconnect(entry[1])
	_draw_census_hooks.clear()
	print("BENCH_2D_DRAWS ", JSON.stringify({"mode": mode_name, "variant": PersonLookAssign.variant(), "draws": _draw_census}))


func _print_cpu_report(mode_name: String, report: Dictionary, update_total_ms: float, frames: int) -> void:
	print("BENCH_3D_CPU ", JSON.stringify({"mode": mode_name, "kind": "head", "frames": frames, "main_update_ms": snappedf(update_total_ms, 0.01), "mean_main_update_ms": snappedf(update_total_ms / maxf(1.0, frames), 0.01), "counters": report.counters}))
	var group: Dictionary = {}
	var size := 0
	for name in report.probes:
		var p: Dictionary = report.probes[name]
		group[name] = [snappedf(p.inclusive_ms, 0.01), snappedf(p.exclusive_ms, 0.01), p.calls, snappedf(p.longest_ms, 0.01)]
		size += name.length() + 40
		if size > 600:
			print("BENCH_3D_CPU ", JSON.stringify({"mode": mode_name, "kind": "probes", "p": group}))
			group = {}
			size = 0
	if not group.is_empty(): print("BENCH_3D_CPU ", JSON.stringify({"mode": mode_name, "kind": "probes", "p": group}))
	var queues: Dictionary = report.get("redraw_queues", {})
	if not queues.is_empty():
		var q_group: Dictionary = {}
		var q_size := 0
		for name in queues:
			q_group[name] = queues[name]
			q_size += name.length() + 14
			if q_size > 600:
				print("BENCH_2D_QUEUES ", JSON.stringify({"mode": mode_name, "q": q_group}))
				q_group = {}
				q_size = 0
		if not q_group.is_empty(): print("BENCH_2D_QUEUES ", JSON.stringify({"mode": mode_name, "q": q_group}))


## Full-frame summary of a 2D map window (same pacing as the measured cases).
func _measure_2d_window(seconds: float) -> Dictionary:
	var times: Array = []
	var main_sum := 0.0
	var render_sum := 0.0
	var start := Time.get_ticks_usec()
	var deadline := start + int(seconds * 1000000.0)
	var prev := start
	while Time.get_ticks_usec() < deadline:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var post := Time.get_ticks_usec()
		# frame_pre_draw is after _process and before drawing; unlike a stamp right
		# after process_frame it keeps _process inside main_update_ms.
		var pre_draw := clampi(_pre_draw_usec, prev, post)
		times.append((post - prev) / 1000.0)
		main_sum += (pre_draw - prev) / 1000.0
		render_sum += (post - pre_draw) / 1000.0
		prev = post
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for ms in times: total += ms
	return {
		"frames": times.size(),
		"mean_ms": snappedf(total / maxf(1.0, times.size()), 0.01),
		"p50_ms": snappedf(_sorted_at(sorted, 0.5), 0.01),
		"p95_ms": snappedf(_sorted_at(sorted, 0.95), 0.01),
		"max_ms": snappedf(sorted[-1] if not sorted.is_empty() else 0.0, 0.01),
		"main_update_ms": snappedf(main_sum / maxf(1.0, times.size()), 0.01),
		"render_phase_ms": snappedf(render_sum / maxf(1.0, times.size()), 0.01),
	}


static func _sorted_at(sorted_values: Array, fraction: float) -> float:
	if sorted_values.is_empty(): return 0.0
	return sorted_values[clampi(ceili(sorted_values.size() * fraction) - 1, 0, sorted_values.size() - 1)]


func _lamp_state(world, experiment) -> Dictionary:
	var lamps: Array = world._features.filter(func(feature): return is_instance_valid(feature) and feature.kind == "lamp")
	var lamp = experiment.view.lamp_lighting
	return {
		"count": lamps.size(),
		"lit_2d": lamps.size() if world._evening else 0,
		"evening": world._evening,
		"entries_3d": lamp.entries.size() if lamp != null and is_instance_valid(lamp) else 0,
		"lit_3d": lamp._lit if lamp != null and is_instance_valid(lamp) else false,
		"lights_3d": lamp.active_lights() if lamp != null and is_instance_valid(lamp) else -1,
		"processing": lamp != null and is_instance_valid(lamp) and lamp.is_processing(),
	}


## What of the 3D tree still exists and still has _process enabled.
func _view_tree_census(experiment) -> Dictionary:
	var view = experiment.view
	var nodes := 0
	var process_nodes: Dictionary = {}
	for node in view.find_children("*", "", true, false):
		nodes += 1
		if node.has_method("_process") and node.is_processing():
			var key := _node_draw_key(node)
			process_nodes[key] = process_nodes.get(key, 0) + 1
	var lamp = view.lamp_lighting
	var static_light = lamp.static_light if lamp != null and is_instance_valid(lamp) else null
	var figure = experiment.controller.figure_move
	return {
		"view_nodes": nodes,
		"process_nodes": process_nodes,
		"lamp_entries": lamp.entries.size() if lamp != null and is_instance_valid(lamp) else 0,
		"lamp_lit": lamp._lit if lamp != null and is_instance_valid(lamp) else false,
		"lamp_lights_3d": lamp.active_lights() if lamp != null and is_instance_valid(lamp) else -1,
		"lamp_processing": lamp != null and is_instance_valid(lamp) and lamp.is_processing(),
		"static_lamp_processing": static_light != null and is_instance_valid(static_light) and static_light.is_processing(),
		"figure_move_processing": figure != null and is_instance_valid(figure) and figure.is_processing(),
		"ground_shadow_nodes": view.ground_shadows.nodes.size(),
		"ground_shadow_pending": view.ground_shadows.pending,
		"static_root_children": view.static_root.get_child_count(),
	}


## Exclusive cost of the residual 3D _process work: engine processing is paused
## and the functions are timed directly (no production probe is added).
func _candidate_process_costs(experiment) -> Dictionary:
	var view = experiment.view
	var lamp = view.lamp_lighting
	if lamp == null or not is_instance_valid(lamp): return {"available": false, "lamp_entries": 0}
	var static_light = lamp.static_light
	var figure = experiment.controller.figure_move
	var lamp_on: bool = lamp.is_processing()
	var static_on: bool = static_light != null and is_instance_valid(static_light) and static_light.is_processing()
	var figure_on: bool = figure != null and is_instance_valid(figure) and figure.is_processing()
	lamp.set_process(false)
	if static_light != null and is_instance_valid(static_light): static_light.set_process(false)
	if figure != null and is_instance_valid(figure): figure.set_process(false)
	var saved_next: float = lamp._next_selection
	# The per-frame slot loop, with the 0.25 s selection tick parked.
	lamp._next_selection = 1000.0
	var t0 := Time.get_ticks_usec()
	for _i in 2000: lamp._process(0.0)
	var steady_us := (Time.get_ticks_usec() - t0) / 2000.0
	# The selection tick that normally runs every 0.25 s.
	lamp._next_selection = 0.0
	t0 = Time.get_ticks_usec()
	for _i in 500: lamp._process(0.26)
	var selection_us := (Time.get_ticks_usec() - t0) / 500.0
	var static_us := 0.0
	if static_light != null and is_instance_valid(static_light):
		t0 = Time.get_ticks_usec()
		for _i in 20000: static_light._process(0.0)
		static_us = (Time.get_ticks_usec() - t0) / 20000.0
	var figure_us := 0.0
	if figure != null and is_instance_valid(figure):
		t0 = Time.get_ticks_usec()
		for _i in 20000: figure._process(0.0)
		figure_us = (Time.get_ticks_usec() - t0) / 20000.0
	lamp._next_selection = saved_next
	lamp.set_process(lamp_on)
	if static_light != null and is_instance_valid(static_light): static_light.set_process(static_on)
	if figure != null and is_instance_valid(figure): figure.set_process(figure_on)
	var per_frame := steady_us + selection_us / 15.0 + static_us + figure_us
	return {
		"available": true,
		"lamp_entries": lamp.entries.size(),
		"lamp_steady_us": snappedf(steady_us, 0.01),
		"lamp_selection_us": snappedf(selection_us, 0.01),
		"static_us": snappedf(static_us, 0.01),
		"figure_us": snappedf(figure_us, 0.01),
		"amortized_60_us": snappedf(per_frame, 0.01),
		"amortized_60_ms": snappedf(per_frame / 1000.0, 0.0001),
	}


func _set_candidate_processes(experiment, enabled: bool) -> void:
	var lamp = experiment.view.lamp_lighting
	if lamp != null and is_instance_valid(lamp):
		lamp.set_process(enabled)
		var static_light = lamp.static_light
		if static_light != null and is_instance_valid(static_light): static_light.set_process(enabled)
	var figure = experiment.controller.figure_move
	if figure != null and is_instance_valid(figure): figure.set_process(enabled)


func _run_switch_diag(snapshot: Dictionary, switch_scenario := "") -> Dictionary:
	Probe.enabled = false
	Probe.detail_enabled = false
	# VI-C measures a true pre-3D baseline only for the combined S4 world. Every
	# other switch probe keeps the original warm start (3D built by spawn), so
	# warm_2d_to_3d[0] keeps its old meaning for check-bench-docs.py.
	var two_d_baseline := switch_scenario == "S4"
	var experiment = await spawn(snapshot, false, two_d_baseline)
	if experiment == null: return {}
	var world = experiment.world
	if switch_scenario != "":
		# The scenario objects exist before the first 3D entry, so the return
		# measurement includes their culled drawing and the smoke sources.
		preload("res://experiments/view3d/scenario_fixture.gd").populate(world, switch_scenario)
		if switch_scenario == "S4":
			# The combined live world runs at evening in the measured cases, so the
			# lamps really light; without this the switch probe measured dark lamps.
			world._set_evening(true)
		if switch_scenario == "S5":
			world._set_season("winter")
			world.set_calendar_month(12)
			world._set_christmas(true)
		# With the default 3D start, spawn built the tree before the scenario
		# existed; rebuild it so the scenario objects are included (old behaviour).
		if not two_d_baseline:
			await experiment.view.rebuild(world.world_state)
	world.set_simulation_paused(false)
	for _i in (90 if switch_scenario == "S5" else 30): await get_tree().process_frame
	var two_d: Dictionary = {}
	if two_d_baseline:
		two_d["lamps_before"] = _lamp_state(world, experiment)
		two_d["mem_before_3d"] = _memory_snapshot(experiment)
		two_d["census_before_3d"] = _view_tree_census(experiment)
		two_d["map_before_3d"] = await _measure_2d_window(2.0)
		# Build the 3D tree while still in 2D: this is the state the game keeps
		# after the first visit, including the residual 3D _process work.
		await experiment.view.rebuild(world.world_state)
		for _i in 5: await get_tree().process_frame
		two_d["lamps_after_build"] = _lamp_state(world, experiment)
		two_d["mem_after_build"] = _memory_snapshot(experiment)
		two_d["census_after_build"] = _view_tree_census(experiment)
		two_d["map_built_before_entry"] = await _measure_2d_window(2.0)
	var warm_to_3d: Array = []
	var warm_to_2d: Array = []
	for _cycle in 3:
		for _i in 20: await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		experiment.set_mode(1)
		var t1 := Time.get_ticks_usec()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var t2 := Time.get_ticks_usec()
		warm_to_3d.append({"set_mode_ms": snappedf((t1 - t0) / 1000.0, 0.01), "first_frame_ms": snappedf((t2 - t0) / 1000.0, 0.01)})
		var deadline := Time.get_ticks_usec() + 1500000
		while Time.get_ticks_usec() < deadline: await get_tree().process_frame
		var culled := get_tree().get_node_count_in_group("cargo_culled_figures")
		var smoke_before: int = world._smoke._live_clouds
		var s0 := Time.get_ticks_usec()
		experiment.set_mode(0)
		var s1 := Time.get_ticks_usec()
		var smoke_after: int = world._smoke._live_clouds
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var s2 := Time.get_ticks_usec()
		warm_to_2d.append({"set_mode_ms": snappedf((s1 - s0) / 1000.0, 0.01), "first_frame_ms": snappedf((s2 - s0) / 1000.0, 0.01), "culled_figures": culled, "smoke_live_before": smoke_before, "smoke_live_after": smoke_after})
	for _i in 10: await get_tree().process_frame
	if two_d_baseline:
		two_d["lamps_after_return"] = _lamp_state(world, experiment)
		two_d["mem_after_return"] = _memory_snapshot(experiment)
		two_d["census_after_return"] = _view_tree_census(experiment)
		two_d["map_after_3d"] = await _measure_2d_window(3.0)
		two_d["process_costs"] = _candidate_process_costs(experiment)
		# A/B of the same 2D map with the three candidates' _process disabled and back.
		_set_candidate_processes(experiment, false)
		two_d["map_candidates_off"] = await _measure_2d_window(2.0)
		_set_candidate_processes(experiment, true)
		two_d["map_candidates_on"] = await _measure_2d_window(2.0)
	experiment.view.scenery._chunk_cache.clear()
	experiment.view.ground_shadows.clear_cache()
	experiment.view._built_signature.clear()
	experiment.view._geometry_dirty = true
	var c0 := Time.get_ticks_usec()
	experiment.set_mode(1)
	var c1 := Time.get_ticks_usec()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var c2 := Time.get_ticks_usec()
	var cold_to_3d := {"set_mode_ms": snappedf((c1 - c0) / 1000.0, 0.01), "first_frame_ms": snappedf((c2 - c0) / 1000.0, 0.01), "build_ms": snappedf(experiment.view.last_build_ms, 0.01)}
	var warm_out := {"warm_2d_to_3d": warm_to_3d, "warm_3d_to_2d": warm_to_2d, "cold_2d_to_3d": cold_to_3d}
	if not two_d_baseline:
		await dispose(experiment)
		print("BENCH_3D_SWITCH ", JSON.stringify(warm_out))
		return warm_out
	# Let the cold rebuild finish its masks, then flip the evening in 3D and
	# return at once: the remaining mask work is what a 2D map still pays.
	var mask_wait := Time.get_ticks_usec()
	while experiment.view.ground_shadows.pending and (Time.get_ticks_usec() - mask_wait) < 10000000:
		await get_tree().process_frame
	world._set_evening(not world._evening)
	await get_tree().process_frame
	var e0 := Time.get_ticks_usec()
	experiment.set_mode(0)
	var e1 := Time.get_ticks_usec()
	var pending_on_exit: bool = experiment.view.ground_shadows.pending
	var tail_frames := 0
	var tail_max_ms := 0.0
	var tail_prev := Time.get_ticks_usec()
	while experiment.view.ground_shadows.pending and (Time.get_ticks_usec() - e0) < 10000000:
		await get_tree().process_frame
		var now_us := Time.get_ticks_usec()
		tail_max_ms = maxf(tail_max_ms, (now_us - tail_prev) / 1000.0)
		tail_prev = now_us
		tail_frames += 1
	var tail_wall_ms := (Time.get_ticks_usec() - e0) / 1000.0
	var tail_pending_after: bool = experiment.view.ground_shadows.pending
	two_d["mem_before_reset"] = _memory_snapshot(experiment)
	world._reset_world(false)
	for _i in 30: await get_tree().process_frame
	two_d["mem_after_reset"] = _memory_snapshot(experiment)
	two_d["census_after_reset"] = _view_tree_census(experiment)
	var painted_shadows: bool = experiment.view.painted_shadows
	var hybrid_shadows: bool = experiment.view.hybrid_shadows
	await dispose(experiment)
	var two_d_out := {
		"lamps": {"before_3d": two_d["lamps_before"], "after_build": two_d["lamps_after_build"], "after_return": two_d["lamps_after_return"]},
		"map_before_3d": two_d["map_before_3d"],
		"map_built_before_entry": two_d["map_built_before_entry"],
		"map_after_3d": two_d["map_after_3d"],
		"map_candidates_off": two_d["map_candidates_off"],
		"map_candidates_on": two_d["map_candidates_on"],
		"process_costs": two_d["process_costs"],
		"census": {"before_3d": two_d["census_before_3d"], "after_build": two_d["census_after_build"], "after_return": two_d["census_after_return"], "after_reset": two_d["census_after_reset"]},
		"memory": {"before_3d": two_d["mem_before_3d"], "after_build": two_d["mem_after_build"], "after_return": two_d["mem_after_return"], "before_reset": two_d["mem_before_reset"], "after_reset": two_d["mem_after_reset"]},
		"ground_shadows_tail_2d": {
			"painted_shadows": painted_shadows,
			"hybrid_shadows": hybrid_shadows,
			"set_mode_ms": snappedf((e1 - e0) / 1000.0, 0.01),
			"pending_on_exit": pending_on_exit,
			"pending_after_wait": tail_pending_after,
			"frames_until_done": tail_frames,
			"wall_ms_until_done": snappedf(tail_wall_ms, 0.01),
			"max_frame_ms": snappedf(tail_max_ms, 0.01),
		},
	}
	var out := warm_out.duplicate(true)
	out["two_d_after_3d"] = two_d_out
	print("BENCH_3D_SWITCH ", JSON.stringify(warm_out))
	print("BENCH_2D_VS_3D_MAP ", JSON.stringify({"before_3d": two_d_out["map_before_3d"], "built_before_entry": two_d_out["map_built_before_entry"], "after_3d": two_d_out["map_after_3d"], "candidates_off": two_d_out["map_candidates_off"], "candidates_on": two_d_out["map_candidates_on"]}))
	print("BENCH_2D_VS_3D_LAMPS ", JSON.stringify(two_d_out["lamps"]))
	print("BENCH_2D_VS_3D_PROCESS ", JSON.stringify(two_d_out["process_costs"]))
	print("BENCH_2D_VS_3D_MEMORY_A ", JSON.stringify({"before_3d": two_d_out["memory"]["before_3d"], "after_build": two_d_out["memory"]["after_build"]}))
	print("BENCH_2D_VS_3D_MEMORY_B ", JSON.stringify({"after_return": two_d_out["memory"]["after_return"], "before_reset": two_d_out["memory"]["before_reset"]}))
	print("BENCH_2D_VS_3D_MEMORY_C ", JSON.stringify({"after_reset": two_d_out["memory"]["after_reset"]}))
	print("BENCH_2D_VS_3D_CENSUS_A ", JSON.stringify({"before_3d": two_d_out["census"]["before_3d"], "after_build": two_d_out["census"]["after_build"]}))
	print("BENCH_2D_VS_3D_CENSUS_B ", JSON.stringify({"after_return": two_d_out["census"]["after_return"], "after_reset": two_d_out["census"]["after_reset"]}))
	print("BENCH_2D_VS_3D_TAIL ", JSON.stringify(two_d_out["ground_shadows_tail_2d"]))
	return out


static func _memory_snapshot(experiment) -> Dictionary:
	var view = experiment.view
	var lamp = view.lamp_lighting if view != null else null
	var static_light = lamp.static_light if lamp != null and is_instance_valid(lamp) else null
	var figure = experiment.controller.figure_move if experiment.controller != null else null
	return {
		"memory_static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.01),
		"memory_static_max_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0, 0.01),
		"video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.01),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"controller_exists": experiment.controller != null,
		"static_root_children": view.static_root.get_child_count() if view != null and view.static_root != null else 0,
		"ground_shadow_nodes": view.ground_shadows.nodes.size() if view != null and view.ground_shadows != null else 0,
		"lamp_entries": lamp.entries.size() if lamp != null and is_instance_valid(lamp) else 0,
		"view_nodes": view.find_children("*", "", true, false).size() if view != null else 0,
		"viewport_update": experiment.viewport_3d.render_target_update_mode if experiment.viewport_3d != null else -1,
		"lamp_processing": lamp != null and is_instance_valid(lamp) and lamp.is_processing(),
		"static_lamp_processing": static_light != null and is_instance_valid(static_light) and static_light.is_processing(),
		"figure_move_processing": figure != null and is_instance_valid(figure) and figure.is_processing(),
		"lamp_lights_3d": lamp.active_lights() if lamp != null and is_instance_valid(lamp) else -1,
	}


static func _world_census(world) -> Dictionary:
	var counts := {"tracks": world._tracks.size(), "switches": world._switches.size(), "trains": world._trains.size(), "cars": 0, "buses": 0, "boats": world._boats.size(), "people": 0, "animals_cargo": 0, "crossings": world.world_state.road_crossings.size(), "bridges": world.world_state.rail_bridges.size(), "gardens": 0, "playgrounds": 0, "depots": 0, "parking": 0, "houses": 0, "tunnels": 0, "bus_stops": 0, "lamps": 0, "other_features": 0}
	for car in world._cars:
		if car.kind == "bus": counts.buses += 1
		else: counts.cars += 1
	for item in world._cargo:
		if item.is_person: counts.people += 1
		else: counts.animals_cargo += 1
	for f in world._features:
		if not is_instance_valid(f): continue
		if f.is_house(): counts.houses += 1
		elif f.kind == "garden": counts.gardens += 1
		elif f.kind == "playground": counts.playgrounds += 1
		elif f.kind == "depot": counts.depots += 1
		elif f.kind == "parking": counts.parking += 1
		elif f.kind == "tunnel": counts.tunnels += 1
		elif f.kind == "bus_stop": counts.bus_stops += 1
		elif f.kind == "lamp": counts.lamps += 1
		elif f.kind not in ["bridge", "crossing"]: counts.other_features += 1
	return counts


func _run_post3d_diag(snapshot: Dictionary) -> Dictionary:
	Probe.enabled = true
	Probe.detail_enabled = true
	Probe.reset()
	var experiment = await spawn(snapshot)
	if experiment == null: return {}
	RenderingServer.viewport_set_measure_render_time(experiment.viewport_3d.get_viewport_rid(), true)
	var world = experiment.world
	world.set_simulation_paused(false)
	for _i in 20: await get_tree().process_frame
	var census := _world_census(world)
	var mem_before_3d := _memory_snapshot(experiment)
	Probe.reset()
	var t0 := Time.get_ticks_usec()
	experiment.set_mode(1)
	var t1 := Time.get_ticks_usec()
	var cold_mode_probes := Probe.snapshot()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var t2 := Time.get_ticks_usec()
	var cold_build_ms: float = experiment.view.last_build_ms
	Probe.reset()
	var settle_deadline := Time.get_ticks_usec() + 2000000
	var settle_frames := 0
	while Time.get_ticks_usec() < settle_deadline:
		await get_tree().process_frame
		settle_frames += 1
	var settle_3d_probes := Probe.snapshot()
	var mem_after_cold_3d := _memory_snapshot(experiment)
	Probe.reset()
	var s0 := Time.get_ticks_usec()
	experiment.set_mode(0)
	var s1 := Time.get_ticks_usec()
	var to_2d_mode_probes := Probe.snapshot()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var s2 := Time.get_ticks_usec()
	var mem_after_return_2d := _memory_snapshot(experiment)
	Probe.reset()
	_start_draw_census(world)
	var m_times: Array = []
	var m_main_sum := 0.0
	var m_rend_sum := 0.0
	var m_vp_cpu_sum := 0.0
	var m_vp_gpu_sum := 0.0
	var m_start := Time.get_ticks_usec()
	var prev_tick := m_start
	var vp_rid: RID = experiment.viewport_3d.get_viewport_rid()
	while Time.get_ticks_usec() - m_start < 8000000:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var post_us := Time.get_ticks_usec()
		var pre_draw := clampi(_pre_draw_usec, prev_tick, post_us)
		m_times.append((post_us - prev_tick) / 1000.0)
		m_main_sum += (pre_draw - prev_tick) / 1000.0
		m_rend_sum += (post_us - pre_draw) / 1000.0
		m_vp_cpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
		m_vp_gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		prev_tick = post_us
	var map_after_probes := Probe.snapshot()
	_finish_draw_census("map_after_3d")
	_print_cpu_report("map_after_3d", map_after_probes, m_main_sum, m_times.size())
	m_times.sort()
	var m_total := 0.0
	for ms in m_times: m_total += ms
	var map_after_summary := {
		"frames": m_times.size(),
		"mean_ms": snappedf(m_total / maxf(1.0, m_times.size()), 0.01),
		"p50_ms": snappedf(m_times[ceili(m_times.size() * 0.5) - 1], 0.01) if not m_times.is_empty() else 0.0,
		"p95_ms": snappedf(m_times[ceili(m_times.size() * 0.95) - 1], 0.01) if not m_times.is_empty() else 0.0,
		"main_update_ms": snappedf(m_main_sum / maxf(1.0, m_times.size()), 0.01),
		"render_phase_ms": snappedf(m_rend_sum / maxf(1.0, m_times.size()), 0.01),
		"viewport_cpu_ms": snappedf(m_vp_cpu_sum / maxf(1.0, m_times.size()), 0.01),
		"viewport_gpu_ms": snappedf(m_vp_gpu_sum / maxf(1.0, m_times.size()), 0.01),
	}
	# Trigger evening shadow rebuild in 3D, then immediately exit to 2D to observe tail work in MAP.
	experiment.set_mode(1)
	for _i in 3: await get_tree().process_frame
	world._set_evening(true)
	await get_tree().process_frame
	Probe.reset()
	var e0 := Time.get_ticks_usec()
	experiment.set_mode(0)
	var e1 := Time.get_ticks_usec()
	var evening_to_2d_probes := Probe.snapshot()
	var pending_on_exit: bool = experiment.view.ground_shadows.pending
	var tail_frames := 0
	var tail_max_ms := 0.0
	var tail_prev := Time.get_ticks_usec()
	while experiment.view.ground_shadows.pending and (Time.get_ticks_usec() - e0) < 10000000:
		await get_tree().process_frame
		var now_us := Time.get_ticks_usec()
		tail_max_ms = maxf(tail_max_ms, (now_us - tail_prev) / 1000.0)
		tail_prev = now_us
		tail_frames += 1
	var tail_wall_ms := (Time.get_ticks_usec() - e0) / 1000.0
	var tail_pending_after: bool = experiment.view.ground_shadows.pending
	# Reset world in 2D to verify memory held by the cached 3D view tree after generation bump.
	world._reset_world(false)
	for _i in 30: await get_tree().process_frame
	var mem_after_reset_2d := _memory_snapshot(experiment)
	mem_after_reset_2d["generation"] = world.world_state.generation
	await dispose(experiment)
	var out := {
		"fixture": fixture,
		"fixture_census": census,
		"memory": {
			"before_3d": mem_before_3d,
			"after_cold_3d": mem_after_cold_3d,
			"after_return_2d": mem_after_return_2d,
			"after_reset_in_2d": mem_after_reset_2d,
		},
		"transition_2d_to_3d_cold": {
			"set_mode_ms": snappedf((t1 - t0) / 1000.0, 0.01),
			"first_frame_ms": snappedf((t2 - t0) / 1000.0, 0.01),
			"build_ms": snappedf(cold_build_ms, 0.01),
			"probes": cold_mode_probes.probes,
		},
		"settle_3d_2s": {
			"frames": settle_frames,
			"probes": settle_3d_probes.probes,
			"redraw_queues": settle_3d_probes.get("redraw_queues", {}),
		},
		"transition_3d_to_2d": {
			"set_mode_ms": snappedf((s1 - s0) / 1000.0, 0.01),
			"first_frame_ms": snappedf((s2 - s0) / 1000.0, 0.01),
			"probes": to_2d_mode_probes.probes,
		},
		"map_after_3d": map_after_summary,
		"ground_shadows_evening_tail_2d": {
			"set_mode_ms": snappedf((e1 - e0) / 1000.0, 0.01),
			"pending_on_exit": pending_on_exit,
			"pending_after_wait": tail_pending_after,
			"frames_until_done": tail_frames,
			"wall_ms_until_done": snappedf(tail_wall_ms, 0.01),
			"max_frame_ms": snappedf(tail_max_ms, 0.01),
			"probes": evening_to_2d_probes.probes,
		},
	}
	print("BENCH_POST3D ", JSON.stringify(out))
	return out


func _steady_summary(samples: Array, from_s: float) -> Dictionary:
	var selected: Array = []
	var elapsed_ms := 0.0
	for sample in samples:
		elapsed_ms += sample.frame_ms
		if elapsed_ms / 1000.0 >= from_s: selected.append(sample)
	if selected.is_empty(): return {}
	var times: Array = selected.map(func(sample): return sample.frame_ms)
	times.sort()
	var total := 0.0
	var update_total := 0.0
	for sample in selected: update_total += sample.main_update_ms
	for ms in times: total += ms
	return {"from_s": from_s, "frames": times.size(), "p50": times[times.size() / 2], "p95": times[ceili(times.size() * 0.95) - 1], "p99": times[ceili(times.size() * 0.99) - 1], "mean": total / times.size(), "main_update": update_total / times.size()}


func _guard_windows(samples: Array, mode_name: String, seconds: float) -> Array:
	var windows: Array = []
	for index in ceili(seconds / 5.0):
		var selected: Array = samples.filter(func(sample): return sample.seconds >= index * 5.0 and sample.seconds < (index + 1) * 5.0)
		if selected.is_empty(): continue
		var times: Array = selected.map(func(sample): return sample.frame_ms)
		times.sort()
		var total := 0.0
		for ms in times: total += ms
		var last: Dictionary = selected[-1]
		var window := {"mode": mode_name, "from": index * 5, "to": (index + 1) * 5, "frames": times.size(), "mean_ms": snappedf(total / times.size(), 0.01), "p95_ms": times[ceili(times.size() * 0.95) - 1], "max_ms": times[-1], "level": last.guard_level, "viewport_3d": last.viewport_3d, "weather": last.weather}
		windows.append(window)
		print("BENCH_3D_WINDOW ", JSON.stringify(window))
	return windows


## Hides one group of 3D objects for a render cost case and returns how many
## nodes it hid. Groups follow the shared meshes of the scenery batches, so the
## same instances stay in every other case.
func _apply_gpu_variant(experiment, variant: String) -> int:
	var view = experiment.view
	match variant:
		"res_75", "res_50", "fog_res_85", "fog_res_70", "clear", "fog":
			return 1
		"fog_thin", "fog_shared_off", "fog_large_off", "fog_small_off":
			view._sync_environment()
			if variant == "fog_thin":
				view.environment.fog_density = 0.001
				return 1
			var count := 0
			if variant == "fog_shared_off":
				for material in view._materials.values():
					material.disable_fog = true
					count += 1
				return count
			for node in view.static_root.find_children("*", "GeometryInstance3D", true, false):
				var size: Vector3 = node.get_aabb().size
				var large: bool = not node is MultiMeshInstance3D and maxf(size.x, size.z) > 30.0
				if large != (variant == "fog_large_off"): continue
				var materials: Array = []
				if node.material_override != null: materials.append(node.material_override)
				elif node is MeshInstance3D and node.mesh != null:
					for surface in node.mesh.get_surface_count(): materials.append(node.get_active_material(surface))
				elif node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null:
					for surface in node.multimesh.mesh.get_surface_count(): materials.append(node.multimesh.mesh.surface_get_material(surface))
				for material in materials:
					if material is BaseMaterial3D and not material.disable_fog:
						material.disable_fog = true
						count += 1
			return count
		"fog_envoff", "fog_sky0", "fog_linear", "fog_mask0", "fog_overlay":
			view._sync_environment()
			var environment: Environment = view.environment
			if variant == "fog_sky0": environment.fog_sky_affect = 0.0
			elif variant == "fog_linear":
				environment.fog_mode = Environment.FOG_MODE_DEPTH
				environment.fog_depth_begin = 0.0
				environment.fog_depth_end = 160.0
				environment.fog_depth_curve = 1.0
			elif variant == "fog_mask0":
				for node in view.ground_shadows.nodes: node.material_override.set_shader_parameter("fog_density", 0.0)
			else: environment.fog_enabled = false
			if variant == "fog_overlay":
				var rect := ColorRect.new()
				rect.color = Color(view._horizon_color, 0.45)
				rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				experiment.controller.container.add_child(rect)
				rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			return 1  # Applied by _scale_resolution, after the base picture size is final.
		"fog_nodetail":
			return _hide_render_cost_group(experiment, "no_grass")
		"disc_vertex", "disc_unshaded", "box_vertex":
			var mesh: Mesh = view.scenery._mesh(Scenery._meadow_kind(view.options.meadow_style) if variant.begins_with("disc") else "box")
			var material: StandardMaterial3D = (mesh.surface_get_material(0) if mesh is ArrayMesh else mesh.material).duplicate()
			if variant == "disc_unshaded": material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			else:
				material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
				material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
			if mesh is ArrayMesh: mesh.surface_set_material(0, material)
			else: mesh.material = material
			return 1
		"all_lambert", "all_vertex":
			var count := 0
			for material in view._materials.values():
				material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
				if variant == "all_vertex": material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
				count += 1
			return count
	return 0


## Switches every opaque material the PowerVR workaround marked back to plain opacity, for the
## whole experiment (scenery, models, vehicles, figures); dispose() puts the workaround back.
func _strip_shadow_compatibility(experiment) -> int:
	var seen := {}
	for node in experiment.find_children("*", "GeometryInstance3D", true, false):
		var materials: Array = [node.material_override, node.material_overlay]
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
			for surface in node.get_surface_override_material_count(): materials.append(node.get_surface_override_material(surface))
		elif node is MultiMeshInstance3D and node.multimesh != null:
			mesh = node.multimesh.mesh
		if mesh != null:
			for surface in mesh.get_surface_count(): materials.append(mesh.surface_get_material(surface))
		for material in materials:
			if material == null or seen.has(material): continue
			seen[material] = true
			if material is StandardMaterial3D and material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR \
					and WorldView.ShadowCompatibility.is_opaque(material):
				material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				_compat_stripped.append(material)
	return _compat_stripped.size()


func _hide_render_cost_group(experiment, variant: String) -> int:
	var view = experiment.view
	var kinds: Array = []
	match variant:
		"no_wash": kinds = [Scenery._meadow_kind(view.options.meadow_style)]  # The meadow's own mesh; the contact discs under trees keep theirs.
		"no_grass": kinds = ["tuft", "bloom"]
		"no_trees": kinds = ["crown", "trunk", "cone", "ball", "shrub", "blob"]
		"no_crown": kinds = ["crown"]
		"no_cone": kinds = ["cone"]
		"no_trunk": kinds = ["trunk"]
		"no_shrub": kinds = ["shrub", "ball"]
		"no_horizon":
			view._horizon_ring.visible = false
			return 1
		"no_shadows":
			experiment.controller.set_shadows_enabled(false)
			return 1 if not view.sun.shadow_enabled else 0
		"no_shadows_nocompat":
			experiment.controller.set_shadows_enabled(false)
			# Never strip the workaround while a shadow pass could still compile its shaders.
			if view.sun.shadow_enabled: return 0
			var stripped := _strip_shadow_compatibility(experiment)
			print("VIEW3D_COMPAT stripped=%d active=%s" % [stripped, view.shadow_compatibility])
			# Without the workaround (other GPUs) the case equals no_shadows, still a valid control.
			return maxi(stripped, 1)
	var count := 0
	if variant == "no_water":
		for node in view.static_root.find_children("*", "MeshInstance3D", true, false):
			var material: Material = node.material_override
			if material is StandardMaterial3D and is_equal_approx(material.roughness, 0.32) and node.visible:
				node.visible = false
				count += 1
		return count
	var meshes: Array = kinds.map(func(kind): return view.scenery._mesh(kind))
	for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if node.multimesh != null and node.multimesh.mesh in meshes and node.visible:
			node.visible = false
			count += 1
	return count


## A point on the longest track, a third of the way along it: the stretch the railside pictures
## and zooms look at.
func _railside_focus(experiment, fallback: Vector2) -> Vector2:
	var geometry = experiment.world.world_state.read_geometry()
	var longest = null
	for track in geometry.tracks:
		if longest == null or track.length() > longest.length(): longest = track
	return longest.sample(longest.length() * 0.3).origin if longest != null else fallback


static func camera_pose(controller, motion: String, phase: float, focus := Vector2.INF) -> void:
	controller._focus = Experiment.View.point(Vector2(1248, 864))
	controller._distance = 32.0
	controller._yaw = 0.0
	if motion.begins_with("railside_zoom"):
		# A triangle sweep from close to the track to a wide view: once when slow, five times
		# when fast.
		var cycles := 1.0 if motion == "railside_zoom_slow" else 5.0
		controller._focus = Experiment.View.point(focus)
		controller._distance = lerpf(3.5, 16.0, absf(fposmod(phase * cycles, 1.0) * 2.0 - 1.0))
		controller._yaw = 0.9
		return
	if motion in ["pan", "combined"]:
		controller._focus = Experiment.View.point(Vector2(550 + phase * 1400, 860 + sin(phase * TAU) * 400))
	if motion in ["zoom", "combined"]: controller._distance = 18 + sin(phase * PI) * 14
	if motion == "boat_zoom":
		# A close-to-wide sweep over the lake of the real boat, crossing its LOD limits.
		controller._focus = Experiment.View.point(focus)
		controller._distance = lerpf(3.5, 18.0, absf(fposmod(phase, 1.0) * 2.0 - 1.0))
		return
	if motion == "hlod_zoom_slow" or motion == "hlod_zoom_fast":
		# A triangle sweep across the switching distance (55 units, jittered per grove):
		# one crossing per cycle when slow, five when fast.
		var cycles := 1.0 if motion == "hlod_zoom_slow" else 5.0
		var wave := absf(fposmod(phase * cycles, 1.0) * 2.0 - 1.0)
		controller._distance = lerpf(42.0, 74.0, wave)
	if motion == "near": controller._distance = 20.0
	if motion == "orbit": controller._yaw = sin(phase * TAU) * 0.7


## Cold build and a small landscape edit of both far-forest variants, with the build
## phases. `thin70` is the current far thinning; `trees` adds the small-tree canopy.
func _run_forest_hlod_prepare() -> Dictionary:
	var results: Array = []
	var experiment = await spawn(supplied_world, true)
	if experiment == null: return {}
	var view = experiment.view
	var world = experiment.world
	world.set_simulation_paused(true)
	var painted_pair := "painted" in prepare_variants
	if painted_pair: world._set_evening(false)
	var landscape_shadows: bool = view.shadows_in_landscape
	var fake_shadows: bool = view.fake_shadows
	for round in 2:
		var variants := prepare_variants.duplicate()
		if round == 1: variants.reverse()
		for variant in variants:
			view.options.far_thin = 0.7
			if painted_pair:
				view.options.hlod_distance = 55.0
				view.options.far_thin_distance = 36.0
				view.painted_shadows = variant == "painted"
				view.shadows_in_landscape = landscape_shadows if variant != "painted" else false
				view.fake_shadows = fake_shadows or variant == "painted"
			else:
				view.options.hlod_distance = hlod_distance if variant == "trees" else 0.0
			await get_tree().process_frame
			# Cold: no region cache, so every chunk (and every shadow mask) is built again.
			view.scenery._chunk_cache.clear()
			view.ground_shadows.clear_cache()
			# The painted pair builds as the game does under the "preparing" notice: in
			# slices, with the masks filled in after the picture is shown.
			view.incremental_build = painted_pair and round == 0
			var started := Time.get_ticks_usec()
			await view.rebuild(world.world_state)
			view.incremental_build = false
			var shown := (Time.get_ticks_usec() - started) / 1000.0
			results.append(_build_entry("%s_cold_%d" % [variant, round + 1], view, shown, await _mask_fill(view)))
			if painted_pair and variant == "painted":
				# Evening and back: the evening masks are drawn in the background, the
				# daytime ones come from the kept cache.
				for evening in [true, false]:
					world._set_evening(evening)
					view.sync()
					results.append(_build_entry("painted_%s_%d" % ["evening" if evening else "day", round + 1], view, 0.0, await _mask_fill(view)))
			# A small landscape edit: only the touched region is built again.
			var cells: Dictionary = world.world_state.landscape_cells
			var keys: Array = cells.keys()
			var cell = keys[(round * 37 + 11) % keys.size()]
			cells[cell] = "field" if cells[cell] == "forest" else "forest"
			var edited := Time.get_ticks_usec()
			await view.rebuild(world.world_state)
			results.append(_build_entry("%s_edit_%d" % [variant, round + 1], view, (Time.get_ticks_usec() - edited) / 1000.0))
	var bundle := {"world_size": [roundi(view.bounds.size.x), roundi(view.bounds.size.y)], "landscape_cells": world.world_state.landscape_cells.size(), "supplied_world": true}
	view.painted_shadows = false
	view.shadows_in_landscape = landscape_shadows
	view.fake_shadows = fake_shadows
	await dispose(experiment)
	return {"device": RenderingServer.get_video_adapter_name(), "os": OS.get_name(), "model": OS.get_model_name(), "renderer": renderer_description(), "driver": driver_description(), "profile": profile_label if painted_pair else "forest_hlod_prepare", "clock": clock, "fixture": fixture, "fixture_stats": bundle, "cases": results.size(), "method_revision": "painted-prepare-v2" if painted_pair else "hlod-build-v1", "method": ("Sun shadow vs painted masks: cold build in slices (time to picture, then the background mask fill), the evening switch and back, and a one-cell landscape edit" if painted_pair else "Cold build (region cache cleared) and a one-cell landscape edit of the far thinning and of the small-tree canopy, with the shared build phases"), "results": results}


## Waits until the background ground masks are complete: how long it took, in how many
## frames, and the longest frame meanwhile.
func _mask_fill(view) -> Dictionary:
	var started := Time.get_ticks_usec()
	var last := started
	var frames := 0
	var worst := 0.0
	while view.ground_shadows.pending:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
	return {"masks_ms": snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.1), "masks_frames": frames, "masks_worst_frame_ms": snappedf(worst, 0.1),
		"masks_work_ms": snappedf(view.ground_shadows.work_ms, 0.1) if frames > 0 else 0.0, "masks_upload_ms": snappedf(view.ground_shadows.upload_ms, 0.1) if frames > 0 else 0.0}


## One build entry with the shared phases and the far-canopy CPU split.
func _build_entry(label: String, view, wall_ms: float, extra := {}) -> Dictionary:
	var phases: Dictionary = {}
	for name in view.build_phases: phases[name] = snappedf(view.build_phases[name], 0.1)
	var entry := {"mode": label, "profile": profile_label if "painted" in prepare_variants else "forest_hlod_prepare", "fixture": fixture,
		"build_ms": snappedf(view.last_build_ms, 0.1), "wall_ms": snappedf(wall_ms, 0.1),
		"hlod_build_ms": snappedf(view.model_lod.hlod_build_ms, 0.1),
		"hlod_attach_ms": snappedf(view.model_lod.hlod_attach_ms, 0.1),
		"hlod_parts_ms": snappedf(view.scenery.hlod_far_parts_ms, 0.1),
		"lamp_bake_ms": snappedf(view.lamp_lighting.static_light.build_ms, 0.1) if view.lamp_lighting != null and view.lamp_lighting.static_light != null else 0.0,
		"phases": phases, "cache_hits": view.scenery.cache_hits, "cache_misses": view.scenery.cache_misses,
		"static_nodes": view.static_root.get_child_count(), "trees": view.scenery.tree_count,
		"mask_tiles": view.ground_shadows.nodes.size(), "mask_hits": view.ground_shadows.hits, "mask_misses": view.ground_shadows.misses}
	entry.merge(extra)
	print("BENCH_3D ", JSON.stringify(entry))
	return entry


## Creation time of the finished worlds on the device: for the fixture kind and seeds 1 to 3, the
## milliseconds of `WorldPresets.build` on an empty world (exactly the menu's reset path) and the
## longest frame around it. One short BENCH_3D line per seed; the fixture selects the kind, so the
## lead runs this profile once per fixture.
func _run_preset_build() -> Dictionary:
	if fixture not in PRESET_FIXTURES:
		push_error("preset_build needs a preset fixture (village, town or waterside), not " + fixture)
		return {}
	var experiment = await spawn({}, true)
	if experiment == null: return {}
	var world = experiment.world
	var tracker := FrameMax.new()
	add_child(tracker)
	world.set_simulation_paused(true)
	var results: Array = []
	for seed_value in [1, 2, 3]:
		world._reset_world()
		var empty: Dictionary = world._capture_history_state()
		for i in 3: await get_tree().process_frame
		tracker.reset()
		var started := Time.get_ticks_usec()
		var built = WorldPresets.build(world, fixture, seed_value, empty)
		var build_ms := (Time.get_ticks_usec() - started) / 1000.0
		for i in 3: await get_tree().process_frame
		var figures := 0
		for item in world._cargo:
			if is_instance_valid(item) and "character_kind" in item and not item.character_kind.is_empty(): figures += 1
		var entry := {"mode": "%s_%d" % [fixture, seed_value], "profile": "preset_build", "fixture": fixture, "preset_kind": fixture, "seed": seed_value, "build_ms": snappedf(build_ms, 0.1), "frame_max_ms": snappedf(tracker.max_ms, 0.1), "variant": built.plan.variant, "failed": built.failed.size(), "trains": world._trains.size(), "cars": world._cars.size(), "figures": figures}
		print("BENCH_PRESET_BUILD ", JSON.stringify(entry))
		print("BENCH_3D ", JSON.stringify(entry))
		results.append(entry)
	tracker.queue_free()
	await dispose(experiment)
	return {"device": RenderingServer.get_video_adapter_name(), "os": OS.get_name(), "model": OS.get_model_name(), "renderer": renderer_description(), "driver": driver_description(), "profile": "preset_build", "clock": clock, "fixture": fixture, "fixture_stats": {"preset_kind": fixture, "seeds": [1, 2, 3]}, "cases": results.size(), "method_revision": "preset-build-v1", "method": "WorldPresets.build on an empty world for seeds 1 to 3 of the fixture kind; build milliseconds and the longest frame around the build", "results": results}


func _run_prepare() -> Dictionary:
	var results: Array = []
	var started := Time.get_ticks_usec()
	var experiment = await spawn({}, true)
	if experiment == null: return {}
	var spawn_ms := (Time.get_ticks_usec() - started) / 1000.0
	results.append(await _prepare_entry("first", experiment, experiment.view.last_build_ms, spawn_ms))
	for i in 4:
		await get_tree().process_frame
		var rebuilt := Time.get_ticks_usec()
		experiment.view.rebuild(experiment.world.world_state)
		results.append(await _prepare_entry("rebuild_%d" % (i + 1), experiment, (Time.get_ticks_usec() - rebuilt) / 1000.0, 0.0))
	# Without the region cache, and after a small edit (one landscape cell changed).
	await get_tree().process_frame
	experiment.view.scenery._chunk_cache.clear()
	var cold_started := Time.get_ticks_usec()
	experiment.view.rebuild(experiment.world.world_state)
	results.append(await _prepare_entry("cold", experiment, (Time.get_ticks_usec() - cold_started) / 1000.0, 0.0))
	for i in 2:
		await get_tree().process_frame
		var cells: Dictionary = experiment.world.world_state.landscape_cells
		var edited_cell = cells.keys()[0]
		cells[edited_cell] = "field" if cells[edited_cell] == "forest" else "forest"
		var edited := Time.get_ticks_usec()
		experiment.view.rebuild(experiment.world.world_state)
		results.append(await _prepare_entry("edit_%d" % (i + 1), experiment, (Time.get_ticks_usec() - edited) / 1000.0, 0.0))
	# The same rebuild in slices, as under the "preparing" notice.
	for i in 3:
		await get_tree().process_frame
		results.append(await _sliced_entry("sliced_%d" % (i + 1), experiment))
	await dispose(experiment)
	# A second fresh world in the same run separates one-time shader work
	# from per-world mesh and node preparation.
	started = Time.get_ticks_usec()
	experiment = await spawn({}, true)
	if experiment == null: return {}
	var second_spawn := (Time.get_ticks_usec() - started) / 1000.0
	# First frames of the fresh world on the 2D map only, then in 3D: the map
	# draws every object once, which ordinary play does long before 3D.
	experiment.set_mode(0)
	results.append(await _prepare_entry("second_world_map", experiment, experiment.view.last_build_ms, second_spawn))
	experiment.set_mode(1)
	results.append(await _prepare_entry("second_world_3d", experiment, 0.0, 0.0))
	await dispose(experiment)
	return {"device": RenderingServer.get_video_adapter_name(), "os": OS.get_name(), "model": OS.get_model_name(), "renderer": renderer_description(), "driver": driver_description(), "profile": "prepare", "clock": clock, "fixture": fixture, "cases": results.size(), "method_revision": "prepare-phases-v1", "method": "First 3D build of a fresh world at experiment start, four full rebuilds of the same world, then a second fresh world; phases from WorldView.build_phases, then three rendered frames", "results": results}


## Rebuilds the static world in slices and records how long it took, the number
## of frames it spread over, its longest slice of work and the longest frame.
func _sliced_entry(label: String, experiment) -> Dictionary:
	var view = experiment.view
	view.incremental_build = true
	var finished := [false]
	var runner := func() -> void:
		await view.rebuild(experiment.world.world_state)
		finished[0] = true
	runner.call()
	var started := Time.get_ticks_usec()
	var previous := started
	var frames := 0
	var worst := 0.0
	while not finished[0]:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - previous) / 1000.0)
		previous = now
		frames += 1
	view.incremental_build = false
	var entry := {"mode": label, "profile": "prepare", "fixture": fixture, "build_ms": snappedf(view.last_build_ms, 0.1), "wall_ms": snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.1), "hits": view.scenery.cache_hits, "misses": view.scenery.cache_misses, "frames": frames, "longest_slice_ms": snappedf(view.longest_slice_ms, 0.1), "worst_frame_ms": snappedf(worst, 0.1), "static_nodes": view.static_root.get_child_count()}
	print("BENCH_3D ", JSON.stringify(entry))
	return entry


func _prepare_entry(label: String, experiment, build_ms: float, spawn_ms: float) -> Dictionary:
	var view = experiment.view
	var phases: Dictionary = {}
	for name in view.build_phases: phases[name] = snappedf(view.build_phases[name], 0.1)
	# The frames after a build upload meshes and may compile shaders.
	var frames: Array = []
	var previous := Time.get_ticks_usec()
	for i in 3:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append(snappedf((now - previous) / 1000.0, 0.1))
		previous = now
	var entry := {"mode": label, "profile": "prepare", "fixture": fixture, "build_ms": snappedf(build_ms, 0.1), "hits": view.scenery.cache_hits, "misses": view.scenery.cache_misses, "spawn_ms": snappedf(spawn_ms, 0.1), "next_frames_ms": frames, "phases": phases, "static_nodes": view.static_root.get_child_count(), "models": view.models.size()}
	print("BENCH_3D ", JSON.stringify(entry))
	return entry


## Number of distinct (coarsely quantized) colours in a grid sample of the
## window picture, or -1 when it cannot be read. A frame that was never drawn
## is one flat colour, however fast it is "rendered".
func _picture_colors(viewport: Viewport) -> int:
	var image := viewport.get_texture().get_image() if viewport.get_texture() != null else null
	if image == null or image.is_empty(): return -1
	var seen := {}
	for y in range(0, image.get_height(), maxi(1, image.get_height() / 24)):
		for x in range(0, image.get_width(), maxi(1, image.get_width() / 48)):
			var color := image.get_pixel(x, y)
			seen[Vector3i(int(color.r * 15.0), int(color.g * 15.0), int(color.b * 15.0))] = true
	return seen.size()


## One close_tune variant: pull the far-canopy switch and the thinning limit
## closer. Returns to the built-in defaults in `base`.
func _apply_close_tune(experiment, variant: String) -> void:
	var switch_distance := 55.0
	var thin_distance := 36.0
	match variant:
		"hlod42", "lite_hlod42":
			switch_distance = 42.0
			thin_distance = 28.0
		"hlod36":
			switch_distance = 36.0
			thin_distance = 24.0
		"thin28":
			thin_distance = 28.0
	experiment.view.options.hlod_distance = switch_distance
	experiment.view.options.far_thin_distance = thin_distance
	experiment.view.options.far_thin = 0.7
	if variant in ["landscape_lite", "lite_hlod42"]:
		experiment.view.shadows_in_landscape = false
		experiment.view.fake_shadows = true
	if variant in ["sd30", "sd20"]: experiment.view.landscape_shadow_range = float(variant.trim_prefix("sd"))
	if variant == "painted":
		experiment.view.shadows_in_landscape = false
		experiment.view.fake_shadows = true
		experiment.view.painted_shadows = true
	if variant == "filter_hard":
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		_shadow_globals_changed = true
	if variant == "map_1024":
		RenderingServer.directional_shadow_atlas_set_size(1024, true)
		_shadow_globals_changed = true
	var rebuild_started := Time.get_ticks_usec()
	await experiment.view.rebuild(experiment.world.world_state)
	print("VIEW3D_REBUILD %s %.1f ms" % [variant, (Time.get_ticks_usec() - rebuild_started) / 1000.0])
	experiment.controller.apply_shadows()
	experiment.controller._update_camera(0.0)
	var height := root.get_visible_rect().size.y
	experiment.view.model_lod.mark_dirty()
	experiment.view.model_lod.update(height, true)
	while experiment.view.model_lod._cursor != 0:
		experiment.view.model_lod.update(height, false)
	if variant in ["trees_nocast", "no_casters"]:
		var stopped := _stop_shadow_casters(experiment, variant == "trees_nocast")
		print("VIEW3D_CASTERS %s stopped=%d" % [variant, stopped])


## Stops shadow casting for the trees (grove LOD batches, thinned batches and the scenery's
## tree kinds) or for everything in the experiment; the sun shadow itself stays on.
func _stop_shadow_casters(experiment, trees_only: bool) -> int:
	var view = experiment.view
	var nodes: Array = []
	if trees_only:
		for grove in view.model_lod.groves: nodes.append_array(grove.batches)
		for entry in view.model_lod.thin_batches: nodes.append(entry.node)
		var meshes: Array = ["crown", "trunk", "cone", "ball", "shrub"].map(func(kind): return view.scenery._mesh(kind))
		for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
			if node.multimesh != null and node.multimesh.mesh in meshes: nodes.append(node)
	else:
		nodes = experiment.find_children("*", "GeometryInstance3D", true, false)
	var stopped := 0
	for node in nodes:
		if node is GeometryInstance3D and node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stopped += 1
	return stopped


## PC-only comparison picture of the close view; the camera and the world are
## the same as in the measurement, so base and candidates differ only in the LOD.
func _capture_close_tune(experiment, case_name: String) -> void:
	DirAccess.make_dir_recursive_absolute(close_tune_capture)
	experiment.world.set_simulation_paused(true)
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	var texture: ViewportTexture = experiment.viewport_3d.get_texture()
	var image: Image = texture.get_image() if texture != null else null
	if image != null and not image.is_empty():
		var path := close_tune_capture.path_join(case_name + ".png")
		if image.save_png(path) == OK: print("CLOSE_TUNE_CAPTURE ", path)
		else: push_error("Could not save close-tune capture: " + path)
	experiment.world.set_simulation_paused(false)


## Scene split of what the current 3D view draws, by scenery kind and by a few
## larger groups. Draw calls below are mesh surfaces and triangles are mesh
## counts times visible instances, so they are an ESTIMATE of the main pass:
## they do not include the UI, shadow-pass culling or engine batching. The real
## frame draw calls and primitives are in `measured`.
func _scene_breakdown(experiment) -> Dictionary:
	var camera: Camera3D = experiment.view.camera
	var kinds := {}
	var groups := {}
	var total := {"nodes": 0, "estimated_draw_calls": 0, "estimated_triangles": 0, "instances": 0,
		"estimated_shadow_nodes": 0, "estimated_shadow_draw_calls": 0, "estimated_shadow_triangles": 0}
	var canopy_nodes := 0
	var canopy_visible := 0
	for node in experiment.view.static_root.find_children("*", "MeshInstance3D", true, false):
		if not node.get_meta("forest_hlod", false): continue
		canopy_nodes += 1
		if node.visible: canopy_visible += 1
	for entry in [["static", experiment.view.static_root], ["vehicles", experiment.view.vehicle_root], ["payload", experiment.view.payload_root]]:
		for node in entry[1].find_children("*", "GeometryInstance3D", true, false):
			if not node.visible: continue
			# The cab hides its own locomotive with a layer outside the camera mask.
			if (camera.cull_mask & node.layers) == 0: continue
			var mesh: Mesh = null
			var count := 1
			if node is MultiMeshInstance3D:
				if node.multimesh == null or node.multimesh.mesh == null: continue
				count = node.multimesh.visible_instance_count if node.multimesh.visible_instance_count >= 0 else node.multimesh.instance_count
				mesh = node.multimesh.mesh
			elif node is MeshInstance3D:
				mesh = node.mesh
			if mesh == null or count <= 0: continue
			var world_box: AABB = node.global_transform * node.get_aabb()
			var distance := camera.global_position.distance_to(world_box.get_center())
			if node.visibility_range_begin > 0.0 and distance < node.visibility_range_begin: continue
			if node.visibility_range_end > 0.0 and distance > node.visibility_range_end + node.visibility_range_end_margin: continue
			if not _box_in_frustum(camera, world_box): continue
			var surfaces := mesh.get_surface_count()
			var triangles := _mesh_triangles(mesh) * count
			var kind: String = node.get_meta("scenery_kind", "")
			var category: String
			if node.get_meta("forest_hlod", false): category = "forest_hlod"
			elif not kind.is_empty(): category = kind
			elif entry[0] == "vehicles": category = "vehicles"
			elif entry[0] == "payload": category = "payload"
			elif node.get_meta("surface_details", false): category = "surface_details"
			elif node.get_meta("merged", false) or node.get_meta("unmerged", false) or node.get_meta("walkway_crossing", false): category = "infrastructure"
			elif entry[0] == "static": category = "infrastructure"
			else: category = entry[0]
			_add_breakdown(kinds, category, surfaces, triangles, count, 1)
			_add_breakdown(groups, _breakdown_group(category), surfaces, triangles, count, 1)
			total.nodes += 1
			total.estimated_draw_calls += surfaces
			total.estimated_triangles += triangles
			total.instances += count
			if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				total.estimated_shadow_nodes += 1
				total.estimated_shadow_draw_calls += surfaces
				total.estimated_shadow_triangles += triangles
	return {
		"estimated": true,
		"camera": [camera.global_position.x, camera.global_position.y, camera.global_position.z],
		"viewport_3d": [experiment.viewport_3d.size.x, experiment.viewport_3d.size.y],
		"kinds": kinds,
		"groups": groups,
		"total": total,
		"canopy_nodes": canopy_nodes,
		"canopy_visible": canopy_visible,
		"measured": {"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))},
	}


func _breakdown_group(category: String) -> String:
	if category == "forest_hlod": return "far_canopy"
	if category in ["crown", "shrub", "ball", "blob"]: return "groves"
	if category in ["cone", "trunk"]: return "tree_parts"
	if category in ["tuft", "bloom", "pebble", "blossom", "leaf"]: return "details"
	if category in ["slab", "flatdisc", "wash", "disc", "crop", "groundtile"]: return "ground_cover"
	if category == "fieldtile": return "fields"
	if category == "rock": return "rocks"
	if category in ["infrastructure", "surface_details"]: return "infrastructure"
	if category in ["vehicles", "payload"]: return category
	return "other"


func _add_breakdown(dictionary: Dictionary, key: String, draw_calls: int, triangles: int, instances: int, nodes: int) -> void:
	var item: Dictionary = dictionary.get(key, {"nodes": 0, "estimated_draw_calls": 0, "estimated_triangles": 0, "instances": 0})
	item.nodes += nodes
	item.estimated_draw_calls += draw_calls
	item.estimated_triangles += triangles
	item.instances += instances
	dictionary[key] = item


func _mesh_triangles(mesh: Mesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		if mesh is ArrayMesh:
			var indices: int = mesh.surface_get_array_index_len(surface)
			var length: int = indices if indices > 0 else mesh.surface_get_array_len(surface)
			total += length / 3
		else:
			total += mesh.get_faces().size() / 3
			break
	return total


## A node is counted when any box corner (or its centre) is inside the camera
## frustum; a box crossing the frustum without a corner inside is kept too.
func _box_in_frustum(camera: Camera3D, box: AABB) -> bool:
	for corner in 8:
		if camera.is_position_in_frustum(box.get_endpoint(corner)): return true
	if camera.is_position_in_frustum(box.get_center()): return true
	for plane in camera.get_frustum():
		var outside := true
		for corner in 8:
			if not plane.is_point_over(box.get_endpoint(corner)):
				outside = false
				break
		if outside: return false
	return true


## Trees, instances and merged far canopies that the camera is really drawing now.
func _visible_scenery(view) -> Dictionary:
	var instances := 0
	var trees := 0
	var canopy := 0
	var canopy_triangles := 0
	for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if not node.visible: continue
		var count: int = node.multimesh.visible_instance_count if node.multimesh.visible_instance_count >= 0 else node.multimesh.instance_count
		if count <= 0: continue
		instances += 1
		if node.get_meta("scenery_kind", "") in ["crown", "cone", "trunk", "shrub"]: trees += count
	for node in view.static_root.find_children("*", "MeshInstance3D", true, false):
		if not node.visible or not node.get_meta("forest_hlod", false): continue
		canopy += 1
		canopy_triangles += node.mesh.get_faces().size() / 3
	return {"instances": instances, "trees": trees, "canopies": canopy, "canopy_triangles": canopy_triangles}


static func entry_toggles(name: String) -> bool:
	return name.begins_with("toggle")


## Diagnostics only: keeps the real boat sailing and its wake state reported,
## but hides the drawn wake mesh after the view has synced it. This isolates
## the wake's render cost from the rest of the boat.
class WakeHider extends Node:
	var view
	var active := false

	func _ready() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		if not active or view == null: return
		for model in view._boats.values():
			var wake = model.get_meta("wake", null)
			if wake != null: wake.visible = false


## The longest frame delta since `reset`, for the preset_build profile: a synchronous build inside
## one frame shows up in the next frame's delta.
class FrameMax extends Node:
	var active := false
	var max_ms := 0.0
	func reset() -> void:
		active = true
		max_ms = 0.0
	func _process(delta: float) -> void:
		if active: max_ms = maxf(max_ms, delta * 1000.0)


## Follows the real boat with the presentation chase camera after the normal
## view has updated, so a screenshot shows the hull, the wake and the turn.
class BoatChase extends Node:
	var view
	var boat: Node2D

	func _ready() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		if view == null or boat == null or not is_instance_valid(boat): return
		var frame := Transform3D(Basis(Vector3.UP, -boat.rotation),
			WorldView.point(boat.position, view.options.water_layer_heights[2]))
		# Directly behind and above the hull, looking a little ahead of it, so
		# the whole boat and the wake behind it stay in the picture.
		view.camera.near = 0.04
		view.camera.position = frame * Vector3(-2.8, 1.6, 0.0)
		view.camera.look_at(frame * Vector3(0.8, 0.15, 0.0), Vector3.UP)


## Add all five animal species to the benchmark fixture.
static func _add_character_art_animals(world) -> void:
	var kinds := Experiment.View.ANIMAL_KINDS.keys()
	var stations: Array = world._stations
	for i in kinds.size():
		var item := Experiment.Main.Cargo.new()
		item.character_kind = kinds[i]
		if not stations.is_empty():
			var station = stations[0]
			station.add_child(item)
			item.place(station, Vector2(-44 + i * 22, -76), false)
		else:
			world._cargo_layer.add_child(item)
			item.position = Vector2(1248, 864)
		world._cargo.append(item)


## A crowd on the first station platform: extra figures (the same in C and D) so
## the look catalogue shows among people. Returns the platform centre in world units.
static func _fill_platform(world, station, count: int) -> Vector2:
	var colours: Array = Experiment.Main.TRAIN_COLORS
	for i in count:
		var item := Experiment.Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = colours[i % colours.size()]
		PersonLookAssign.assign_new(world, item)
		station.add_child(item)
		var row := i % 2
		item.place(station, Vector2(-55 + (i / 2) * 22, -56 + row * 20), false)
		world._cargo.append(item)
	return station.to_global(Vector2(0, -46))


## Two passengers on a real boat in the first lake, so the A/B census also covers
## boat passengers. The boat is a toy standing on the water; no saving is involved.
static func _place_boat_passengers(world) -> Dictionary:
	if not world._boats.is_empty() or world.world_state.lakes.is_empty():
		return {}
	var lake: PackedVector2Array = world.world_state.lakes[0]
	var centre := Vector2.ZERO
	for point in lake: centre += point
	centre /= maxf(1.0, lake.size())
	var plan: Dictionary = world._boat_placement(centre)
	if not plan.valid: return {}
	var boat := Boat.new()
	boat.world = world
	boat.position = plan.position
	boat.rotation = plan.rotation
	world.add_child(boat)
	world._boats.append(boat)
	var colours: Array = Experiment.Main.TRAIN_COLORS
	for seat in 2:
		var item := Experiment.Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = colours[seat % colours.size()]
		PersonLookAssign.assign_new(world, item)
		boat.add_child(item)
		item.place(boat, Boat.SEAT_LOCALS[seat], false)
		boat.seat_item(item, seat)
		world._cargo.append(item)
	world._settle_boats()
	return {"boats": world._boats.size()}


## CPU/GPU split, probe timings and the vertex-data census of the people actually
## drawn in a people-only case. C and D share the same scene; only the drawn looks differ.
static func _people_diagnostic(experiment, samples: Array, shape_start: int, variant_start: int) -> Dictionary:
	var lod = experiment.view.model_lod
	return {
		"shape_builds": lod.shapes_built - shape_start,
		"variant_builds": lod.variants_built - variant_start,
		"probe": Probe.snapshot(),
		"frame_ms": _sample_stats(samples, "frame_ms"),
		"process_ms": _sample_stats(samples, "process_ms"),
		"viewport_cpu_ms": _sample_stats(samples, "viewport_cpu_ms"),
		"viewport_gpu_ms": _sample_stats(samples, "viewport_gpu_ms"),
		"frame_setup_ms": _sample_stats(samples, "frame_setup_ms"),
		"main_update_ms": _sample_stats(samples, "main_update_ms"),
		"render_phase_ms": _sample_stats(samples, "render_phase_ms"),
		"draw_wait_ms": _sample_stats(samples, "draw_wait_ms"),
		"mesh": _person_mesh_stats(experiment.view),
	}


static func _sample_stats(samples: Array, field: String) -> Dictionary:
	var values: Array[float] = []
	for sample in samples:
		var value = sample.get(field, -1.0)
		if (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0:
			values.append(float(value))
	if values.is_empty(): return {}
	values.sort()
	var total := 0.0
	for value in values: total += value
	return {"samples": values.size(), "mean_ms": total / values.size(),
		"p95_ms": values[ceili(values.size() * 0.95) - 1],
		"p99_ms": values[ceili(values.size() * 0.99) - 1],
		"max_ms": values[-1]}


## GPU buffers of the person meshes in the current view, read back from the
## RenderingServer surface (`mesh_get_surface`), not estimated from the format:
## Godot 4.7 stores positions as 3 floats, normal + tangent octahedral (4 + 4 B),
## colours as RGBA8 in a separate attribute buffer and 16-bit indices below
## 65 536 vertices. `instance_*` sums every drawn person; `unique_*` counts each
## mesh once (its own vertex, attribute and index buffer).
static func _person_mesh_stats(view) -> Dictionary:
	var seen := {}
	var formats := {}
	var people := 0
	var vertices := 0
	var indices := 0
	var instance_bytes := 0
	var unique := {"vertex_bytes": 0, "attribute_bytes": 0, "index_bytes": 0, "vertices": 0}
	var unique_by_lod := [0, 0, 0]
	var people_by_lod := [0, 0, 0]
	for model in view.payloads.values():
		if not model.has_meta("character_kind") or model.get_meta("character_kind") != "person": continue
		if model.get_child_count() == 0: continue
		var mesh: Mesh = model.get_child(0).mesh
		if mesh == null or mesh.get_surface_count() == 0: continue
		people += 1
		var lod := clampi(int(model.get_meta("lod_level", 0)), 0, 2)
		people_by_lod[lod] += 1
		var info: Dictionary = seen.get(mesh, {})
		if info.is_empty():
			info = surface_buffers(mesh)
			seen[mesh] = info
			unique_by_lod[lod] += 1
			unique.vertex_bytes += int(info.vertex_bytes)
			unique.attribute_bytes += int(info.attribute_bytes)
			unique.index_bytes += int(info.index_bytes)
			unique.vertices += int(info.vertex_count)
			var key: String = info.format
			if not formats.has(key):
				formats[key] = {"meshes": 0, "vertex_stride": info.vertex_stride, "normal_tangent_stride": info.normal_tangent_stride,
					"attribute_stride": info.attribute_stride, "index_bytes_per_index": info.index_size,
					"tangent": info.tangent, "compressed": info.compressed}
			formats[key].meshes = int(formats[key].meshes) + 1
		vertices += int(info.vertex_count)
		indices += int(info.index_count)
		instance_bytes += int(info.total_bytes)
	return {"people": people, "people_by_lod": people_by_lod, "unique_meshes": seen.size(), "unique_by_lod": unique_by_lod,
		"unique_buffers": seen.size() * 3, "unique_vertex_bytes": unique.vertex_bytes, "unique_attribute_bytes": unique.attribute_bytes,
		"unique_index_bytes": unique.index_bytes, "unique_total_bytes": unique.vertex_bytes + unique.attribute_bytes + unique.index_bytes,
		"unique_vertices": unique.vertices, "instance_vertices": vertices, "instance_indices": indices,
		"instance_total_bytes": instance_bytes, "formats": formats}


## The real buffer sizes of a mesh's first surface, as the renderer holds them.
static func surface_buffers(mesh: Mesh) -> Dictionary:
	var surface: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var fmt: int = surface.get("format", 0)
	var count: int = surface.get("vertex_count", 0)
	var index_count: int = surface.get("index_count", 0)
	var vertex_bytes: int = (surface.get("vertex_data", PackedByteArray()) as PackedByteArray).size()
	var attribute_bytes: int = (surface.get("attribute_data", PackedByteArray()) as PackedByteArray).size()
	var index_bytes: int = (surface.get("index_data", PackedByteArray()) as PackedByteArray).size()
	return {"format": "0x%X" % fmt, "vertex_count": count, "index_count": index_count,
		"vertex_bytes": vertex_bytes, "attribute_bytes": attribute_bytes, "index_bytes": index_bytes,
		"total_bytes": vertex_bytes + attribute_bytes + index_bytes,
		"vertex_stride": RenderingServer.mesh_surface_get_format_vertex_stride(fmt, count),
		"normal_tangent_stride": RenderingServer.mesh_surface_get_format_normal_tangent_stride(fmt, count),
		"attribute_stride": RenderingServer.mesh_surface_get_format_attribute_stride(fmt, count),
		"index_size": 0 if index_count == 0 else index_bytes / index_count,
		"tangent": (fmt & Mesh.ARRAY_FORMAT_TANGENT) != 0,
		"compressed": (fmt & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0}


## Unique drawn looks of every person the 3D view reads, split by support, so the
## A/B reference (all look 0) and the catalogue can be checked from the log.
static func _look_census(world) -> Dictionary:
	var histogram := {}
	var people := 0
	var boats := 0
	var vehicles := 0
	var ground := 0
	for pose in world.world_state.read_payloads():
		if pose.kind != "person": continue
		people += 1
		var look: int = pose.look
		histogram[look] = histogram.get(look, 0) + 1
		if pose.support_kind == "boat": boats += 1
		elif pose.owner_id != 0: vehicles += 1
		else: ground += 1
	var looks: Array = histogram.keys()
	looks.sort()
	return {"people": people, "unique": looks.size(), "looks": looks, "histogram": histogram,
		"boat": boats, "vehicle": vehicles, "ground": ground}


static func _occupy_all_houses(world) -> Dictionary:
	var count := 0
	for house in world._features.filter(func(feature): return feature.is_house()):
		if house.resident() != null: continue
		var item := Experiment.Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = Experiment.Main.TRAIN_COLORS[count % Experiment.Main.TRAIN_COLORS.size()]
		world._cargo_layer.add_child(item)
		world._cargo.append(item)
		house.enter(item)
		count += 1
	world.world_state.notify_edited()
	return {"houses": world._features.filter(func(feature): return feature.is_house()).size(),
		"occupied_houses": world._features.filter(func(feature): return feature.is_house() and feature.resident() != null).size()}


## Everything but forest becomes a field: roads and rails then run through crops.
static func _only_fields(world) -> void:
	for x in 52:
		for y in 36:
			var cell := Vector2i(x, y)
			if world.world_state.landscape_cells.get(cell, "") != "forest": world.world_state.landscape_cells[cell] = "field"
	world._landscape.invalidate_clearance()
