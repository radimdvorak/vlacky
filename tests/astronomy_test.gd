extends "res://tests/view_suite_base.gd"
## Astronomie, Planetárium, dalekohled a nebeské hodiny.

const BackChecks := preload("res://tests/back_checks.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const SkyTelescope := preload("res://scripts/view3d/sky_telescope.gd")
const SkyExplorer := preload("res://scripts/view3d/sky_explorer.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
const PlanetDisc := preload("res://scripts/astronomy/planet_disc.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")


func _run() -> void:
	_start_suite("Astronomy")
	var Action = Main.Toolbar.Action
	_world = await TestSupport.fresh_world(self, _world)
	_record_suite_fixture()
	_group_begin("astronomy_checks.run")
	preload("res://tests/astronomy_checks.gd").run(_check)
	_group_end()
	_group_begin("sun_moon_checks.run")
	preload("res://tests/sun_moon_checks.gd").run(_check)
	_group_end()
	_group_begin("milky_way_checks.run")
	preload("res://tests/milky_way_checks.gd").run(_check)
	_group_end()
	_group_begin("planet_checks.run")
	preload("res://tests/planet_checks.gd").run(_check)
	_group_end()
	_group_begin("deep_sky_integration_checks.run")
	preload("res://tests/deep_sky_integration_checks.gd").run(_check)
	_group_end()
	_group_begin("deep_sky_integration_checks.run_in_tree")
	await preload("res://tests/deep_sky_integration_checks.gd").run_in_tree(self, _check)
	_group_end()
	_group_begin("constellation_checks.run")
	preload("res://tests/constellation_checks.gd").run(_check)
	_group_end()
	_group_begin("constellation_checks.run_in_tree")
	await preload("res://tests/constellation_checks.gd").run_in_tree(self, _check)
	_group_end()
	_group_begin("visibility_checks.run")
	preload("res://tests/visibility_checks.gd").run(_check)
	_group_end()
	_group_begin("celestial_atlas_checks.run")
	preload("res://tests/celestial_atlas_checks.gd").run(_check)
	_group_end()
	_group_begin("celestial_atlas_checks.run_in_tree")
	await preload("res://tests/celestial_atlas_checks.gd").run_in_tree(self, _check)
	_group_end()
	_group_begin("celestial_ui_checks.run")
	preload("res://tests/celestial_ui_checks.gd").run(_check)
	_group_end()
	_group_begin("_day_clock_checks")
	await _day_clock_checks(_world._toolbar)
	_group_end()

	await _prepare_fixture_s1_in_place()
	var toolbar = _world._toolbar
	_group_begin("_day_clock_3d_checks")
	await _day_clock_3d_checks(toolbar)
	_group_end()
	_group_begin("_sky_panel_3d_checks")
	await _sky_panel_3d_checks()
	_group_end()
	_group_begin("_sky_date_bar_checks")
	await _sky_date_bar_checks()
	_group_end()
	_group_begin("_real_now_checks")
	await _real_now_checks()
	_group_end()
	_group_begin("_sky_explorer_checks")
	await _sky_explorer_checks()
	_group_end()
	_group_begin("_observatory_entry_checks")
	await _observatory_entry_checks()
	_group_end()
	_group_begin("_telescope_checks")
	await _telescope_checks()
	_group_end()
	_group_begin("celestial_ui_checks.run_in_tree")
	await preload("res://tests/celestial_ui_checks.gd").run_in_tree(self, _check)
	_group_end()
	_group_begin("_standard_renderer_tree_checks")
	await _standard_renderer_tree_checks(toolbar)
	_group_end()
	toolbar.activate(Action.VIEW_MAP)
	_check(not _world.in_3d() and root.canvas_cull_mask == ViewMode.ALL_LAYERS and toolbar._panel.visible, "Map restores 2D drawing and the building tools")

	await _prepare_fixture_s4()
	var view: ViewMode = _world.view_mode
	var locomotive: int = _world._trains[0].cars[0].get_instance_id()
	view.set_mode(ViewMode.CAB, locomotive)
	_group_begin("_sky_explorer_cab_checks")
	await _sky_explorer_cab_checks(view)
	_group_end()
	_group_begin("_camera_snapshot_explorer_checks")
	await _camera_snapshot_explorer_checks(view)
	_group_end()

	await _prepare_fixture_s7("winter", "day")
	_group_begin("_time_sky_fix_checks")
	await _time_sky_fix_checks()
	_group_end()
	_group_begin("_dst_panel_modes_checks")
	await _dst_panel_modes_checks()
	_group_end()
	_group_begin("_auto_off_window_edge_checks")
	await _auto_off_window_edge_checks()
	_group_end()
	_group_begin("_day_events_prefetch_checks")
	await _day_events_prefetch_checks()
	_group_end()
	await _finish()


func _day_clock_checks(toolbar) -> void:
	var SunMoon = preload("res://scripts/astronomy/sun_moon.gd")
	var SkyMath = preload("res://scripts/astronomy/sky_math.gd")
	var time = _world.sky_state.time
	_world.sky_state.time_mode = "game"
	_world.sky_state.latitude_deg = 49.0
	_world.sky_state.longitude_deg = 16.0
	_world.sky_state.seasonal_day_length = false
	time.reset_cycle_floor("summer", false, 0.0)
	_world._day_events_key = ""
	_world._set_season("summer")
	_world._set_day_phase("morning")
	_check(_world._day_phase == "morning" and _world._evening and _world.world_state.lights_on, "Manual Morning in Main burns lamps")
	var date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var events: Dictionary = SunMoon.sun_events(int(date[0]), int(date[1]), int(date[2]), 49.0, 16.0, time.clock_offset_minutes(_world._season, _world._season_auto, _world._season_progress_for_sky()), time.clock_use_eu_dst())
	var jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((jd - float(events["sunrise_jd_utc"])) * 86400.0 + 600.0) < 3.0, "Main manual Morning sits at sunrise minus ten minutes")
	_world._set_day_phase("night")
	jd = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((jd - float(events["solar_midnight_jd_utc"])) * 86400.0 + 5400.0) < 3.0, "Main manual Night sits ninety minutes before solar midnight")
	# Manual window: time flows 1x, then stops at the window edge.
	_world._set_day_phase("evening")
	var start_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.advance_day_clock(60.0)
	var flowed_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((flowed_jd - start_jd) * 86400.0 - 60.0) < 0.5, "Manual Evening time flows at 1x")
	_world.advance_day_clock(100000.0)
	var capped_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(capped_jd > flowed_jd and absf((capped_jd - start_jd) * 86400.0 - time.manual_window_seconds()) < 0.5, "Manual Evening stops at its window edge")
	# Manual -> automatic starts at the anchor progress (no jump).
	_world._set_day_phase("day")
	var manual_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.set_day_auto(true, 10)
	var auto_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((auto_jd - manual_jd) * 86400.0) < 1.0, "Manual to automatic keeps the same instant (under one second)")
	# Night anchor sits before the cycle midnight: enabling automatic
	# from it must invert into the previous cycle, not clip to 0.
	_world._set_day_phase("night")
	manual_jd = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.set_day_auto(true, 10)
	auto_jd = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((auto_jd - manual_jd) * 86400.0) < 1.0, "Manual Night to automatic keeps the instant (no 90-minute clip)")
	# First sample after a jump derives direction locally: at an
	# evening instant with no previous sample it must not assume rising.
	_world._sun_alt_prev = NAN
	_world._day_last_jd = NAN
	time.set_clock_progress(0.75)
	_world._day_progress = 0.75
	_world._refresh_day_light(true)
	_check(_world._day_phase == "evening" and bool(_world.world_state.day_light_sample.get("time_jump", false)), "First sample at evening derives Evening locally and flags the jump")
	time.day_date_offset = 0
	time.set_clock_progress(0.0)
	_world._day_progress = 0.0
	_world._day_events_key = ""
	_world._refresh_day_light()
	var visits: Array = []
	var phase_now := ""
	var shadow_prev: bool = bool(_world.world_state.day_light_sample.get("shadow_low", false))
	var shadow_switches := 0
	for step in 200:
		_world.advance_day_clock(3.0)
		if _world._day_phase != phase_now:
			phase_now = _world._day_phase
			visits.append(phase_now)
		var low_now: bool = bool(_world.world_state.day_light_sample.get("shadow_low", false))
		if low_now != shadow_prev:
			shadow_switches += 1
			shadow_prev = low_now
	_check(visits == ["night", "morning", "day", "evening", "night"], "Automatic traversal visits phases in order without flicker (got %s)" % str(visits))
	_check(shadow_switches <= 2, "Automatic day switches the shadow mask set at most twice (got %d)" % shadow_switches)
	_check(_world._day_progress < 0.01, "Automatic traversal of one day wraps back to its start")
	# Automatic -> manual keeps the derived phase (and its anchor).
	var derived_phase := _world._day_phase
	_world._set_day_phase(derived_phase)
	_check(not _world._day_auto and _world._day_phase == derived_phase, "Automatic to manual keeps the derived phase")
	# Pause freezes the clock in both modes.
	_world.set_day_auto(true, 10)
	var paused_progress := _world._day_progress
	_world.set_simulation_paused(true)
	_world.advance_day_clock(600.0)
	_check(is_equal_approx(_world._day_progress, paused_progress), "Paused simulation freezes the automatic clock")
	_world.set_simulation_paused(false)
	# Speed change keeps the progress; the new speed applies at once.
	var speed_progress := _world._day_progress
	_world.set_day_auto(true, 20)
	_check(is_equal_approx(_world._day_progress, speed_progress), "Changing automatic speed keeps day_progress")
	_world.advance_day_clock(120.0)
	_check(absf(_world._day_progress - fposmod(speed_progress + 0.1, 1.0)) < 0.000001, "New automatic speed advances at the new rate")
	# II-F: the sky pause (Etapa I) freezes the automatic progress too, not
	# only the resolved JD — otherwise unpausing jumps the clock forward.
	var sky_progress := _world._day_progress
	_world.sky_state.time_paused = true
	_world.advance_day_clock(600.0)
	_check(is_equal_approx(_world._day_progress, sky_progress), "Paused sky time freezes the automatic clock")
	_world.sky_state.time_paused = false
	_world._set_day_phase("day")
	var manual_jd_paused: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.sky_state.time_paused = true
	_world.advance_day_clock(600.0)
	var manual_jd_after: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(is_equal_approx(manual_jd_paused, manual_jd_after), "Paused sky time freezes manual flow too")
	_world.sky_state.time_paused = false
	_world.set_day_auto(true, 20)
	# Season auto runs beside the day clock.
	_world._set_season_auto(true)
	var season_progress_before := _world._day_progress
	_world.advance_season_cycle(30.0)
	_world.advance_day_clock(30.0)
	_check(_world._day_auto and not is_equal_approx(_world._day_progress, season_progress_before), "Season auto and day auto advance together")
	_world._set_season_auto(false)
	# Manual season change keeps the phase on the new date's anchor.
	_world._set_day_phase("morning")
	_world._set_season("winter")
	var winter_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var winter_events: Dictionary = SunMoon.sun_events(int(winter_date[0]), int(winter_date[1]), int(winter_date[2]), 49.0, 16.0, time.clock_offset_minutes(_world._season, _world._season_auto, _world._season_progress_for_sky()), time.clock_use_eu_dst())
	jd = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world._day_phase == "morning" and absf((jd - float(winter_events["sunrise_jd_utc"])) * 86400.0 + 600.0) < 3.0, "Manual season change re-anchors Morning on the new date")
	_world._set_season("summer")
	# Polar latitude: every manual anchor and the automatic JD stay finite.
	_world.sky_state.latitude_deg = 78.0
	_world._day_events_key = ""
	var polar_ok := true
	for phase in ["morning", "day", "evening", "night"]:
		_world._set_day_phase(phase)
		polar_ok = polar_ok and time.manual_anchor_jd() > 0.0 and is_finite(_world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky()))
	_world.set_day_auto(true, 10)
	_world.advance_day_clock(60.0)
	polar_ok = polar_ok and is_finite(_world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky()))
	_check(polar_ok, "Polar latitude keeps day-clock anchors and automatic time finite")
	_world.sky_state.latitude_deg = 49.0
	_world._day_events_key = ""
	_world._set_day_phase("day")
	# The clock flows in the map and in 3D alike (Main owns it).
	_world.set_day_auto(true, 10)
	var map_progress := _world._day_progress
	for i in 20:
		await process_frame
	_check(_world._day_progress != map_progress, "Automatic clock advances on the 2D map")
	# Paused simulation freezes the automatic clock in the `real`
	# source too (injected system time across the CET/CEST fall-back):
	# no sampling, no phase/lamp flips, panel status stays frozen.
	var fake_holder := {"unix": float(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 10, "day": 25, "hour": 0, "minute": 30, "second": 0}))}
	_world.sky_state.time_mode = "real"
	_world.sky_state.time.real_now_provider = func(): return float(fake_holder["unix"])
	_world.set_day_auto(true, 10)
	_world._refresh_day_light(true)
	var real_jd0: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var real_phase0: String = _world._day_phase
	var real_progress0: float = _world._day_progress
	var paused_status: Dictionary = _world.sky_panel_status()
	_world.set_simulation_paused(true)
	fake_holder["unix"] = float(fake_holder["unix"]) + 7200.0
	var paused_refreshed: bool = _world._refresh_day_light()
	var paused_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var paused_status2: Dictionary = _world.sky_panel_status()
	_check(not paused_refreshed and _world._day_phase == real_phase0 and is_equal_approx(_world._day_progress, real_progress0)
		and absf((paused_jd - real_jd0) * 86400.0) < 0.01, "Paused simulation freezes the real-source clock (no sampling ahead)")
	_check(paused_status2["date"] == paused_status["date"] and paused_status2["time"] == paused_status["time"], "Panel status derives from the frozen JD while paused (%s %s)" % [paused_status2["date"], paused_status2["time"]])
	_world.set_simulation_paused(false)
	_world._refresh_day_light(true)
	var unpaused_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((unpaused_jd - real_jd0) * 86400.0 - 7200.0) < 2.0, "Unpaused real clock follows the injected time across the DST fall-back")
	_world.sky_state.time.real_now_provider = Callable()
	_world.sky_state.time_mode = "game"
	_world._set_day_phase("day")
	# Both automatics together: JD never runs backwards across the
	# season transition (one calendar authority under season_auto).
	_world._set_season("winter")
	_world._set_season_auto(true)
	_world.set_day_auto(true, 10)
	_world._season_auto_remaining = 30.0
	var season0: String = _world._season
	var mono_prev := -INF
	var mono_ok := true
	var crossed := false
	var after_cross := 0
	for i in 400:
		_world.advance_season_cycle(0.5)
		_world.advance_day_clock(0.5)
		var jd_now: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		if jd_now < mono_prev - 1e-7:
			mono_ok = false
			break
		mono_prev = jd_now
		if _world._season != season0:
			crossed = true
			after_cross += 1
			if after_cross >= 10:
				break
	_check(mono_ok and crossed, "JD stays monotonic across the winter->spring transition with both automatics")
	_world._set_season_auto(false)
	# Determinism at Main level: ten days in variable steps.
	_world.set_day_auto(true, 20)
	time.day_date_offset = 0
	time.set_clock_progress(0.37)
	_world._day_progress = 0.37
	var steps: Array = []
	var step_total := 0.0
	for w in [7.3, 61.9, 0.4, 333.3, 12.0, 99.9, 3.3, 250.0, 41.0, 8.8]:
		steps.append(w)
		step_total += w
	for i in 40:
		var w := 5.0 + float((i * 37) % 23)
		steps.append(w)
		step_total += w
	var ten_base: Array = time._base_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var ten_base_noon := SkyMath.julian_date(int(ten_base[0]), int(ten_base[1]), int(ten_base[2]), 12, 0, 0.0, 0)
	var ten_expect_fields := SkyMath.calendar_from_julian_date(ten_base_noon + 10.0)
	var ten_expect := [int(ten_expect_fields["year"]), int(ten_expect_fields["month"]), int(ten_expect_fields["day"])]
	for w in steps:
		_world.advance_day_clock(float(w) / step_total * 12000.0)
	_check(absf(_world._day_progress - 0.37) < 0.001 and time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky()) == ten_expect, "Main automatic clock over ten variable days ends where it started (progress %f, date %s)" % [_world._day_progress, str(time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky()))])
	# Next-date Sun events prefetch in the background (midnight rollover
	# must not pay the computation inside the frame).
	_world._ensure_day_events()
	var prefetched_key: String = _world._day_prefetch_key
	var prefetch_done := false
	for i in 300:
		if _world._day_prefetch_task != 0 and WorkerThreadPool.is_task_completed(_world._day_prefetch_task):
			prefetch_done = true
			break
		await process_frame
	_check(prefetch_done and prefetched_key != "", "Day-after-next civil date events prefetch completes in the background")
	# The captured key can still name the just-finished prefetch when
	# its task was running at capture time (`_start_day_prefetch`
	# keeps a running task's key): re-ensure now that it completed so
	# the rollover below compares against the day-after-next prefetch.
	_world._ensure_day_events()
	prefetched_key = _world._day_prefetch_key
	_world.sky_state.time.set_clock_progress(0.999)
	_world._day_progress = 0.999
	_world._day_events_key = ""
	_world._refresh_day_light()
	var date_before_roll: Array = _world.sky_state.time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var roll_shifted := SkyMath.calendar_from_julian_date(SkyMath.julian_date(int(date_before_roll[0]), int(date_before_roll[1]), int(date_before_roll[2]), 12, 0, 0.0, 0) + 1.0)
	var expect_roll_date := [int(roll_shifted["year"]), int(roll_shifted["month"]), int(roll_shifted["day"])]
	_world.advance_day_clock(120.0)
	_check(_world.sky_state.time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky()) == expect_roll_date and _world._day_events_key == _world._day_key_for_date(expect_roll_date) and prefetched_key == _world._day_key_for_date(_world._shift_date(expect_roll_date, 1)), "Midnight rollover lands on cached events with the next neighbour prefetched (date %s vs %s, key %s, prefetched %s)" % [str(_world.sky_state.time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())), str(expect_roll_date), _world._day_events_key, prefetched_key])
	# Session-only CLI overrides apply and reject garbage quietly.
	_world._apply_day_cli(PackedStringArray(["--day-phase=morning", "--day-auto-minutes=40", "--day-progress=0.5", "--seasonal-day-length=1"]))
	_check(_world._day_phase == "morning" and not _world._day_auto and _world._day_auto_minutes == 40 and is_equal_approx(_world._day_progress, 0.5) and _world.sky_state.seasonal_day_length, "Day CLI overrides apply to the session")
	_world._apply_day_cli(PackedStringArray(["--day-phase=bogus", "--day-auto-minutes=15", "--day-progress=abc"]))
	_check(_world._day_phase == "morning" and _world._day_auto_minutes == 40 and is_equal_approx(_world._day_progress, 0.5), "Invalid day CLI values are ignored")
	# Restore a plain summer day for the checks that follow.
	_world.sky_state.seasonal_day_length = false
	time.day_date_offset = 0
	_world._set_day_phase("day")
	_world._set_season("summer")


## II-F: the advanced sky panel opens over the 3D view, fits the viewport
## and drives the same SkyState preferences there (presets, custom time).
## Review P1: on the shader-unsafe (standard) renderer the 3D tree must
## contain no ShaderMaterial from the Etapa II sky shaders (horizon,
## glint, discs, starfield) — the horizon falls back to a lit
## StandardMaterial ring and the glint mesh is never collected or built.

func _standard_renderer_tree_checks(toolbar) -> void:
	await _leave_to_map(toolbar)
	# A second fresh world: the shared fixture's sky node was already
	# resolved to the shader kind, so only a fresh build under the
	# forced request proves nothing shader-based is created (the same
	# pick path a PowerVR adapter takes).
	var world2 = await TestSupport.fresh_world(self, null)
	world2.set_simulation_paused(true)
	world2.sky_state.sky_renderer_request = "standard"
	var lake := PackedVector2Array()
	for i in 20:
		var angle := TAU * float(i) / 20.0
		lake.append(Vector2(900, 400) + Vector2(cos(angle) * 70.0, sin(angle) * 45.0))
	world2._streams.lakes.append(lake)
	world2._streams.refresh()
	world2.world_state.notify_edited()
	world2.set_view_mode(1)
	for i in 300:
		await process_frame
		if world2.view_mode.active() and not world2.view_mode.preparing:
			break
	var view = world2.view_mode.view
	_check(view != null and view.astronomical_sky != null and view.astronomical_sky.renderer_kind == "standard", "Forced standard renderer resolves on the sky node")
	var offenders: Array = []
	if view != null:
		for node in world2.find_children("*", "MeshInstance3D", true, false):
			var mat = node.material_override
			if mat is ShaderMaterial:
				var shader: Shader = mat.shader
				var path := shader.resource_path if shader != null else ""
				var code := shader.code if shader != null else ""
				if path.contains("moon_glint") or path.contains("moon_disc") or path.contains("sun_disc") or path.contains("starfield") or code.contains("plate_linear"):
					offenders.append(node.name)
	_check(offenders.is_empty(), "Standard renderer builds no Etapa II ShaderMaterial in the 3D tree (%s)" % str(offenders))
	if view != null:
		_check(view._glint_instance == null and view._glint_arrays.is_empty(), "Standard renderer collects and builds no glint mesh")
		_check(view._horizon_ring.material_override is StandardMaterial3D, "Standard renderer horizon uses a StandardMaterial3D")
	world2.set_view_mode(0)
	await process_frame
	world2.queue_free()
	await process_frame
	await process_frame
	await _leave_to_map(toolbar)

func _sky_panel_3d_checks() -> void:
	var panel = _world._sky_panel
	var state = _world.sky_state
	var lat_before: float = state.latitude_deg
	var lon_before: float = state.longitude_deg
	var mode_before: String = state.time_mode
	_world._open_sky_settings()
	await process_frame
	_check(panel.opened, "Advanced sky panel opens in 3D")
	_check((panel._surface.visibility_layer & _world.view_mode.OVERLAY_BIT) != 0, "Sky panel is marked for the 3D overlay canvas (visible, not culled)")
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel._panel), "Sky panel fits the 3D viewport")
	panel.press("preset_south")
	_check(is_equal_approx(state.latitude_deg, -35.0) and is_equal_approx(state.longitude_deg, 16.0), "Sky panel preset works in 3D")
	panel.press("time_custom")
	var hour_before: int = state.custom_hour
	panel.press("custom_hour_plus")
	_check(state.time_mode == "custom" and state.custom_hour == posmod(hour_before + 1, 24), "Sky panel custom hour step works in 3D")
	# The four time sources in a 2x2 grid; picking today's date also
	# resets the session offset, and the custom row gains Dnes/Rok.
	_check(panel.target_names().has("time_real_date_game_time") and panel.target_names().has("custom_today") and panel.target_names().has("custom_year_minus") and panel.target_names().has("custom_year_plus"), "Sky panel exposes all four time sources plus custom Dnes and Rok steppers")
	var today_rect: Rect2 = panel.target_rect("time_real_date_game_time")
	var game_rect: Rect2 = panel.target_rect("time_game")
	var real_rect: Rect2 = panel.target_rect("time_real")
	_check(is_equal_approx(today_rect.position.y, game_rect.position.y) and real_rect.position.y > today_rect.position.y + today_rect.size.y and is_equal_approx(today_rect.size.x, real_rect.size.x), "Sky panel time sources form a clean 2x2 grid")
	state.date_offset_days = 5
	panel.press("time_real_date_game_time")
	_check(state.time_mode == "real_date_game_time" and state.date_offset_days == 0, "Sky panel Dnešní datum selects the hybrid source at Today")
	panel.press("time_game")
	_check(state.time_mode == "game", "Sky panel Podle období selects the game source")
	panel.press("time_real")
	_check(state.time_mode == "real", "Sky panel Skutečný čas select works in 3D")
	state.set_custom_datetime(2028, 2, 29, 22, 30, 0.0, 60)
	panel.press("custom_year_plus")
	_check(state.custom_year == 2029 and state.custom_month == 2 and state.custom_day == 28, "Sky panel Rok +1 rolls the year and clamps Feb 29")
	panel.press("custom_year_minus")
	_check(state.custom_year == 2028 and state.custom_day == 28, "Sky panel Rok −1 rolls the year back")
	panel.press("custom_today")
	var local_today: Array = state.time.local_today_date()
	_check(state.time_mode == "custom" and state.custom_year == int(local_today[0]) and state.custom_month == int(local_today[1]) and state.custom_day == int(local_today[2]), "Sky panel Dnes sets the custom date to today's local date")
	panel.press("close")
	_check(not panel.opened, "Sky panel closes in 3D")
	state.latitude_deg = lat_before
	state.longitude_deg = lon_before
	state.time_mode = mode_before
	_world._apply_sky_preference()


## Sky Date bar: the Moon entry + year card in landscape, cab and
## Planetarium — Main API defer/settle, tap steps with year
## rollover, scrub preview without a Sun-events recomputation,
## hold repeat, landmark jumps, rival popovers, Escape/Back
## stepping, touch cancel/focus-out/multi-finger/emulation
## cleanliness, and zero-overlap layout at tablet/phone/desktop
## sizes. Deterministic local "today" is injected (2026-12-18).
func _sky_date_bar_checks() -> void:
	var SkyTime = preload("res://scripts/astronomy/sky_time.gd")
	var view = _world.view_mode
	var bar = view._sky_date_bar
	var explorer = view._explorer
	var state = _world.sky_state
	var time = state.time
	var phase_before: String = str(_world._day_phase)
	var auto_before: bool = _world._day_auto
	var minutes_before: int = _world._day_auto_minutes
	var mode_before: String = state.time_mode
	var offset_before: int = state.date_offset_days
	var holder := {"unix": SkyMath.unix_from_calendar(2026, 12, 18, 11, 0, 0.0, 0)}
	time.real_now_provider = func() -> float: return float(holder["unix"])
	time.real_offset_provider = func(unix_sec: float) -> int: return SkyTime.eu_dst_offset_minutes_at_jd(SkyMath.julian_date_from_unix(unix_sec))
	_check(_world.sky_local_today_date() == [2026, 12, 18], "Injected local today is 2026-12-18 (got %s)" % str(_world.sky_local_today_date()))
	state.set_custom_datetime(2026, 1, 16, 21, 0, 0.0, 60)
	_world._apply_sky_preference()
	_world.set_day_auto(false, minutes_before)
	_world._set_day_phase("night")
	if view.mode == ViewMode.MAP:
		_world.set_view_mode(ViewMode.LANDSCAPE)
		await _settle()
	bar.refresh_entry()
	_check(not bar.entry_shown() and bar.entry_rect().size == Vector2.ZERO, "Sky Date entry stays hidden in the landscape (Planetarium only)")
	bar.open()
	_check(not bar.opened, "The Sky Date bar cannot open in the landscape")
	# Main API: defer keeps the loaded events, settle publishes them.
	_world._refresh_day_light(true)
	var events_key0: String = _world._day_events_key
	var syncs0: int = _world._day_events_sync_count
	var jd0: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.set_sky_date_offset(3, true)
	var preview_armed: bool = _world._sky_date_preview_active
	_check(state.time_mode == "custom" and state.date_offset_days == 0 and preview_armed, "Deferred set arms the preview without switching the mode or the offset (pure JD shift)")
	_check(_world._day_events_key == events_key0 and _world._day_events_sync_count == syncs0, "Deferred set does not recompute Sun events")
	var jd_preview: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var shift_days := SkyMath.julian_date(2026, 12, 21, 12, 0, 0.0, 0) - SkyMath.julian_date(2026, 1, 16, 12, 0, 0.0, 0)
	_check(absf((jd_preview - jd0) - shift_days) < 3600.0 / 86400.0, "Preview JD shifts by the whole-day distance to the target date")
	_world.set_sky_date_offset(3, false)
	_check(not _world._sky_date_preview_active and time.live_preview_shift_days == 0.0, "Settle clears the preview state")
	_check(_world.sky_displayed_date() == [2026, 12, 21] and _world._day_events_key == _world._day_key_for_date([2026, 12, 21]), "Settle publishes the shifted date's Sun events (displayed %s)" % str(_world.sky_displayed_date()))
	_check(not _world.is_sky_date_today() and _world._day_phase == "night" and not _world._day_auto, "Shifted date keeps the manual Night phase (no custom switch)")
	_world.reset_sky_date_today()
	_check(state.date_offset_days == 0 and _world.is_sky_date_today() and _world.sky_displayed_date() == [2026, 12, 18], "Reset returns to Today")
	# Paused sky: preview and settled date changes move the frozen
	# instant while time itself stays paused.
	state.time_paused = true
	_world._refresh_day_light(true)
	var frozen0: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.set_sky_date_offset(4, true)
	var frozen_preview: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((frozen_preview - frozen0) - 4.0) < 1.0 / 86400.0, "Paused sky: scrub preview shifts the frozen JD by whole days")
	_world.cancel_sky_date_scrub()
	_check(is_equal_approx(state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky()), frozen0), "Paused sky: cancel returns to the frozen instant")
	_world.set_sky_date_offset(4, true)
	_world.set_sky_date_offset(4, false)
	var frozen_settled: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world.sky_displayed_date() == [2026, 12, 22] and absf((frozen_settled - frozen0) * 86400.0 - 4.0 * 86400.0) < 3600.0, "Paused sky: settled date re-anchors the frozen instant (displayed %s)" % str(_world.sky_displayed_date()))
	_check(is_equal_approx(state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky()), frozen_settled) and state.time_paused, "Paused sky stays frozen at the new date afterwards")
	_world.reset_sky_date_today()
	state.time_paused = false
	_world._refresh_day_light(true)
	_check(_world.is_sky_date_today() and _world._day_phase == "night", "Unpaused reset returns to Today at Night")
	# Wrap continuity + is_today derivation: an automatic wrap
	# during a held preview never jumps the JD backward, the
	# authoritative events keep publishing underneath, and after
	# the rollover the shown date is no longer Today.
	_world.set_day_auto(true, 10)
	_world._refresh_day_light(true)
	_world.set_sky_date_offset(30, true)
	var wrap_jd_before: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.advance_day_clock(1200.0)
	var wrap_jd_after: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(wrap_jd_after >= wrap_jd_before and wrap_jd_after - wrap_jd_before > 1.9 and wrap_jd_after - wrap_jd_before < 2.1, "Held preview survives an automatic wrap with a continuous JD (step %.3f d)" % (wrap_jd_after - wrap_jd_before))
	_check(_world._sky_date_preview_active and _world._day_events_key == _world._day_key_for_date(time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())), "Authoritative events keep publishing during the preview (no suppression)")
	_world.cancel_sky_date_scrub()
	_check(state.date_offset_days == 0 and _world.sky_displayed_date() != [2026, 12, 18] and not _world.is_sky_date_today(), "After rollover the shown date is no longer Today (offset still 0, displayed %s)" % str(_world.sky_displayed_date()))
	_world.reset_sky_date_today()
	_world.set_day_auto(false, minutes_before)
	_world._set_day_phase("day")
	_world._set_day_phase("night")
	_check(_world.is_sky_date_today() and _world.sky_displayed_date() == [2026, 12, 18], "Wrap block restores Today at Night")
	# Twilight derive: in _day_auto with the authoritative Sun
	# still below civil twilight (Night, rising), a preview to a
	# summer date (preview altitude in Day) must not flip the
	# derived phase — altitude AND rising read the authoritative JD.
	state.set_custom_datetime(2026, 1, 16, 7, 5, 0.0, 60)
	_world._apply_sky_preference()
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	_check(_world._day_phase == "night", "Twilight fixture derives Night in auto (phase %s)" % _world._day_phase)
	var summer_offset: int = roundi(SkyMath.julian_date(2026, 7, 15, 12, 0, 0.0, 0) - SkyMath.julian_date(2026, 12, 18, 12, 0, 0.0, 0))
	_world.set_sky_date_offset(summer_offset, true)
	_world._refresh_day_light(true)
	_check(_world._day_phase == "night", "Preview to summer does not flip the derived phase (phase %s)" % _world._day_phase)
	_world.cancel_sky_date_scrub()
	_world.reset_sky_date_today()
	_world.set_day_auto(false, minutes_before)
	_world._set_day_phase("day")
	_world._set_day_phase("night")
	# Zero-overlap layout at tablet, phone and desktop sizes — inside
	# the Planetarium, under the telescope slot. The landscape right
	# column stays clean (Environment button + entry star only).
	_check(not bar.entry_shown(), "Sky Date entry stays hidden in the landscape before the layout checks")
	_tap(explorer.entry_rect().get_center())
	await process_frame
	await process_frame
	_check(explorer.active, "Planetarium opens for the Sky Date layout checks")
	for i in 30:
		await process_frame
		bar.refresh_entry()
		if bar.entry_shown():
			break
	_check(bar.entry_shown(), "Sky Date entry shows inside the Planetarium")
	var original_size := root.size
	for layout_size in [Vector2i(2000, 1200), Vector2i(2400, 1080), Vector2i(1280, 720)]:
		root.size = layout_size
		await process_frame
		await process_frame
		view._resize()
		bar.refresh_entry()
		var entry: Rect2 = bar.entry_rect()
		var telescope: Rect2 = explorer.telescope_rect()
		_check(entry.size == telescope.size and entry.position.y >= telescope.end.y and is_equal_approx(entry.end.x, telescope.end.x), "Entry matches the telescope slot size under it at %s (entry %s, telescope %s)" % [str(layout_size), str(entry), str(telescope)])
		var const_r: Rect2 = explorer.constellations_button_rect()
		var mark_r: Rect2 = explorer.markers_button_rect()
		var back_r: Rect2 = explorer._rects["back"]
		var atlas_r: Rect2 = explorer.atlas_button_rect()
		_check(not const_r.intersects(mark_r) and not mark_r.intersects(telescope) and not telescope.intersects(entry) and not const_r.intersects(explorer.compass_rect()) and not entry.intersects(back_r) and atlas_r.end.y <= back_r.position.y, "Thumb-zone columns do not overlap at %s (const %s, markers %s, telescope %s, date %s, atlas %s, back %s)" % [str(layout_size), str(const_r), str(mark_r), str(telescope), str(entry), str(atlas_r), str(back_r)])
		bar.open()
		await process_frame
		var card: Rect2 = bar.card_rect()
		var visible_size := root.get_visible_rect().size
		var inside := Rect2(Vector2.ZERO, visible_size).encloses(card)
		_check(inside and card.end.y <= visible_size.y - 8.0 and card.position.y >= visible_size.y - card.size.y - 20.0, "Card fits with margins at %s (visible %s, card %s)" % [str(layout_size), str(visible_size), str(card)])
		_check(is_equal_approx(card.size.y, 138.0) and card.size.x <= 660.0, "Card is 138px tall and at most 660px wide at %s (card %s)" % [str(layout_size), str(card)])
		var displayed_year := int(_world.sky_displayed_date()[0])
		var jan1: Vector2 = bar._track_point([displayed_year, 1, 1])
		var dec31: Vector2 = bar._track_point([displayed_year, 12, 31])
		_check(is_equal_approx(jan1.x, bar.track_rect().position.x + 24.0) and is_equal_approx(dec31.x, bar.track_rect().end.x - 24.0), "Track inset keeps year ends 24px inside the track at %s" % str(layout_size))
		_check(jan1.x + 22.0 <= bar.next_rect().position.x and dec31.x - 22.0 >= bar.prev_rect().end.x, "Year-end thumbs clear the side buttons at %s" % str(layout_size))
		var first_landmark: Rect2 = bar.landmark_rects()[0]
		_check(is_equal_approx(first_landmark.get_center().y, card.position.y + 50.0) and first_landmark.get_center().y < jan1.y - 40.0 and first_landmark.size.x >= 42.0, "Landmark medallions sit above the track with a 42px target at %s" % str(layout_size))
		_check(not card.intersects(entry) and not card.intersects(telescope) and not card.intersects(explorer.compass_rect()) and not card.intersects(explorer._rects["back"]), "Card overlaps neither entry, telescope, compass nor Back at %s" % str(layout_size))
		_check(bar.opened and explorer.active, "Card opens without leaving the Planetarium at %s" % str(layout_size))
		bar.close()
		await process_frame
		_check(bar.entry_shown(), "Moon entry returns on close at %s" % str(layout_size))
	root.size = original_size
	await process_frame
	await process_frame
	view._resize()
	bar.refresh_entry()
	# Classic sky: the Planetarium auto-exits and the entry goes
	# with it; astronomical sky brings both back.
	state.sky_mode = "classic"
	_world._apply_sky_preference()
	await process_frame
	await process_frame
	explorer.refresh_entry()
	bar.refresh_entry()
	_check(not explorer.active and not bar.entry_shown() and not bar.opened, "Classic sky exits the Planetarium and hides the Sky Date entry")
	state.sky_mode = "astronomical"
	_world._apply_sky_preference()
	await process_frame
	await process_frame
	_tap(explorer.entry_rect().get_center())
	await process_frame
	await process_frame
	bar.refresh_entry()
	_check(explorer.active and bar.entry_shown(), "Astronomical sky reopens the Planetarium with the Sky Date entry")
	# Manual Day no longer empties the Planetarium (the Sun is up
	# there): it stays open paused or not; the Sky Date Moon entry
	# still hides by day.
	var night_entry: Rect2 = bar.entry_rect()
	_world.set_simulation_paused(true)
	bar.refresh_entry()
	_world._set_day_phase("day")
	view.view.astronomical_sky.refresh(_world.world_state, 0.0, true)
	await process_frame
	explorer.refresh_entry()
	bar.refresh_entry()
	_check(explorer.active and not bar.entry_shown() and not bar.opened, "Manual Day (paused) keeps the Planetarium and hides the Moon entry")
	explorer.exit()
	_world.set_simulation_paused(false)
	_world._set_day_phase("night")
	await process_frame
	await process_frame
	_tap(explorer.entry_rect().get_center())
	await process_frame
	await process_frame
	bar.refresh_entry()
	_check(explorer.active and bar.entry_shown() and is_equal_approx(bar.entry_rect().position.y, night_entry.position.y), "Night again reopens the Planetarium with the entry under the telescope")
	# Open by tapping the entry; the bottom row hides cleanly.
	# A finger held on the scene when the card opens must be
	# cleared (no camera drag / vehicle pick / HUD press leaks
	# through its release), and Back ownership moves to the card.
	view._touches[230] = Vector2(640, 360)
	view._drag_mouse = true
	view._hud_pointer = 231
	_tap(bar.entry_rect().get_center())
	await process_frame
	_check(bar.opened and bool(view.input_state_snapshot().get("sky_date_bar_open")), "Entry tap opens the Sky Date card")
	_check(view._touches.is_empty() and not view._drag_mouse and view._hud_pointer == -2, "Opening the card clears underlying camera/pick/HUD touches")
	_touch(230, false, Vector2(640, 360))
	_check(explorer.active and bar.opened, "The pre-open finger's release cannot leave the Planetarium or close the card")
	_check(not quit_on_go_back, "quit_on_go_back stays false while the card is open in the Planetarium")
	# Previous/next day taps (manual Night keeps working).
	var jd_before: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_touch_tap(201, bar.prev_rect().get_center())
	await process_frame
	_check(state.date_offset_days == -1 and _world.sky_displayed_date() == [2026, 12, 17] and _world._day_phase == "night", "Previous-day tap shifts one day back, phase kept (displayed %s)" % str(_world.sky_displayed_date()))
	var jd_prev: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((jd_before - jd_prev) * 86400.0 - 86400.0) < 600.0, "Previous-day tap moves the sky instant back a day (step %.1f s)" % ((jd_before - jd_prev) * 86400.0))
	_touch_tap(202, bar.next_rect().get_center())
	_touch_tap(203, bar.next_rect().get_center())
	await process_frame
	_check(state.date_offset_days == 1 and _world.sky_displayed_date() == [2026, 12, 19], "Next-day taps shift forward (displayed %s)" % str(_world.sky_displayed_date()))
	_touch_tap(204, bar.today_rect().get_center())
	await process_frame
	_check(state.date_offset_days == 0 and _world.is_sky_date_today() and _world.sky_displayed_date() == [2026, 12, 18], "Today button resets to today")
	# Year rollover in both directions.
	var to_dec31: int = roundi(SkyMath.julian_date(2026, 12, 31, 12, 0, 0.0, 0) - SkyMath.julian_date(2026, 12, 18, 12, 0, 0.0, 0))
	_world.set_sky_date_offset(to_dec31, false)
	_touch_tap(205, bar.next_rect().get_center())
	await process_frame
	_check(_world.sky_displayed_date() == [2027, 1, 1], "Next day crosses the year boundary (displayed %s)" % str(_world.sky_displayed_date()))
	_touch_tap(206, bar.prev_rect().get_center())
	await process_frame
	_check(_world.sky_displayed_date() == [2026, 12, 31], "Previous day crosses back over the year boundary")
	_world.reset_sky_date_today()
	# Seasonal landmark tap jumps to that season of the displayed year.
	_touch_tap(207, (bar.landmark_rects()[2] as Rect2).get_center())
	await process_frame
	_check(_world.sky_displayed_date() == [2026, 7, 15], "Summer landmark jumps to Jul 15 (displayed %s)" % str(_world.sky_displayed_date()))
	_world.reset_sky_date_today()
	# Scrub: drags preview by JD shift only, release settles events.
	var syncs_before: int = _world._day_events_sync_count
	var key_before: String = _world._day_events_key
	var jd_settled: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	# Scrub points stay clear of the landmark hit rects (the 15ths).
	var scrub_start: Vector2 = bar._track_point([2026, 8, 20])
	var scrub_mid: Vector2 = bar._track_point([2026, 5, 20])
	_touch(210, true, scrub_start)
	_check(bar._scrubbing and int(view.input_state_snapshot().get("sky_date_bar_pointer", -2)) == 210 and bool(view.input_state_snapshot().get("sky_date_bar_scrubbing")), "Track press starts a scrub owned by its pointer")
	_check(_world.sky_displayed_date() == [2026, 8, 20] and _world._day_events_key == key_before and _world._day_events_sync_count == syncs_before, "Scrub previews the target date without recomputing Sun events (displayed %s)" % str(_world.sky_displayed_date()))
	var jd_scrub: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var scrub_shift := SkyMath.julian_date(2026, 8, 20, 12, 0, 0.0, 0) - SkyMath.julian_date(2026, 12, 18, 12, 0, 0.0, 0)
	_check(absf((jd_scrub - jd_settled) - scrub_shift) * 86400.0 < 3600.0, "Scrub preview moves the sky JD to the target date")
	_drag(210, scrub_mid, scrub_mid - scrub_start)
	_check(_world.sky_displayed_date() == [2026, 5, 20], "Scrub drag follows the finger to May 20 (displayed %s)" % str(_world.sky_displayed_date()))
	# A second finger neither hijacks nor disturbs the scrub.
	_touch(211, true, bar.next_rect().get_center())
	_drag(211, bar.prev_rect().get_center(), Vector2(-40, 0))
	_touch(211, false, bar.prev_rect().get_center())
	_check(bar._pointer == 210 and bar._scrubbing and _world.sky_displayed_date() == [2026, 5, 20], "Second finger cannot hijack an owned scrub")
	_touch(210, false, scrub_mid)
	_check(not bar._scrubbing and bar._pointer == -2 and not _world._sky_date_preview_active and time.live_preview_shift_days == 0.0, "Scrub release settles and clears every preview flag")
	_check(_world._day_events_key == _world._day_key_for_date([2026, 5, 20]), "Scrub release publishes the target date's events")
	# Touch cancel reverts a scrub to its starting date.
	var cancel_start: Vector2 = bar._track_point([2026, 11, 20])
	_touch(212, true, cancel_start)
	_drag(212, bar._track_point([2026, 2, 20]), Vector2(-80, 0))
	_check(_world.sky_displayed_date() == [2026, 2, 20], "Scrub reaches Feb 20 before cancel (displayed %s)" % str(_world.sky_displayed_date()))
	_touch(212, false, bar._track_point([2026, 2, 20]), true)
	_check(not bar._scrubbing and bar._pointer == -2 and not _world._sky_date_preview_active and _world.sky_displayed_date() == [2026, 5, 20], "Touch cancel reverts the scrub to May 20 with no stale preview")
	# Normal release after an automatic wrap while holding the
	# track: the previewed date rides the live authoritative date,
	# so the commit lands on the exact rolled date, no backward jump.
	_world.reset_sky_date_today()
	_world.set_day_auto(true, 10)
	_world._refresh_day_light(true)
	var wrap_press: Vector2 = bar._track_point([2026, 8, 20])
	_touch(220, true, wrap_press)
	_check(_world.sky_displayed_date() == [2026, 8, 20], "Held scrub previews Aug 20 before the wrap")
	_world.advance_day_clock(1200.0)
	_check(_world.sky_displayed_date() == [2026, 8, 22], "Previewed date rolls with the authoritative clock (displayed %s)" % str(_world.sky_displayed_date()))
	# Dragging on after the wraps targets Sep 1 exactly (the shift
	# is recomputed against the live authoritative date, so the
	# 2 rolled days are not added a second time -> not Sep 3).
	var sep_point: Vector2 = bar._track_point([2026, 9, 1])
	_drag(220, sep_point, sep_point - wrap_press)
	_check(_world.sky_displayed_date() == [2026, 9, 1], "Post-wrap drag targets Sep 1 exactly (displayed %s)" % str(_world.sky_displayed_date()))
	var jd_held: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_touch(220, false, sep_point)
	var jd_committed: float = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(not _world._sky_date_preview_active and _world.sky_displayed_date() == [2026, 9, 1] and jd_committed >= jd_held - 3600.0 / 86400.0, "Release after wrap commits Sep 1 with no backward JD jump (step %.1f s)" % ((jd_committed - jd_held) * 86400.0))
	_world.reset_sky_date_today()
	_world.set_day_auto(false, minutes_before)
	_world._set_day_phase("day")
	_world._set_day_phase("night")
	# Hold-to-repeat: aged holds step deferred, release settles once.
	_world.reset_sky_date_today()
	_touch(213, true, bar.next_rect().get_center())
	bar._hold_next_msec = Time.get_ticks_msec() - 1
	bar._process(0.0)
	bar._hold_next_msec = Time.get_ticks_msec() - 1
	bar._process(0.0)
	_check(bar._hold_repeats == 2 and _world.sky_displayed_date() == [2026, 12, 20] and _world._sky_date_preview_active, "Held next button repeats days in preview (displayed %s)" % str(_world.sky_displayed_date()))
	_touch(213, false, bar.next_rect().get_center())
	_check(not _world._sky_date_preview_active and _world.sky_displayed_date() == [2026, 12, 20] and _world._day_events_key == _world._day_key_for_date([2026, 12, 20]), "Hold release settles the final date's events")
	_world.reset_sky_date_today()
	# Releasing a held arrow OUTSIDE its button still commits the
	# preview (never strands `_ensure_day_events` in preview).
	_touch(216, true, bar.next_rect().get_center())
	bar._hold_next_msec = Time.get_ticks_msec() - 1
	bar._process(0.0)
	_check(bar._previewing and _world._sky_date_preview_active, "Hold repeat arms the unified preview")
	_drag(216, Vector2(320, 300), Vector2(-200, -260))
	_touch(216, false, Vector2(320, 300))
	_check(not bar._previewing and not _world._sky_date_preview_active and _world.sky_displayed_date() == [2026, 12, 19] and _world._day_events_key == _world._day_key_for_date([2026, 12, 19]), "Release outside the held button commits the preview cleanly")
	_world.reset_sky_date_today()
	# Canceling a held arrow reverts the whole preview.
	_touch(217, true, bar.prev_rect().get_center())
	bar._hold_next_msec = Time.get_ticks_msec() - 1
	bar._process(0.0)
	_touch(217, false, bar.prev_rect().get_center(), true)
	_check(not bar._previewing and not _world._sky_date_preview_active and _world.sky_displayed_date() == [2026, 12, 18] and state.date_offset_days == 0, "Touch-cancelled hold reverts to the pre-hold date")
	# Emulated (mouse-generated touch) events never reach the bar.
	var emulation := InputEventMouseButton.new()
	emulation.device = InputEvent.DEVICE_ID_EMULATION
	emulation.button_index = MOUSE_BUTTON_LEFT
	emulation.pressed = true
	emulation.position = bar.entry_rect().get_center()
	root.push_input(emulation, true)
	var emulation_up := InputEventMouseButton.new()
	emulation_up.device = InputEvent.DEVICE_ID_EMULATION
	emulation_up.button_index = MOUSE_BUTTON_LEFT
	emulation_up.pressed = false
	emulation_up.position = bar.entry_rect().get_center()
	root.push_input(emulation_up, true)
	_check(bar.opened, "Emulated device events are ignored by the bar")
	# Focus loss mid-scrub cancels cleanly (revert + close + settled).
	_touch(214, true, bar._track_point([2026, 8, 20]))
	view._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not bar.opened and bar._pointer == -2 and not bar._scrubbing and not _world._sky_date_preview_active and _world.sky_displayed_date() == [2026, 12, 18], "Focus-out cancels the scrub, closes the card and reverts to Today")
	_touch(214, false, bar._track_point([2026, 8, 20]))
	# The Moon entry toggles the card inside the Planetarium.
	_tap(bar.entry_rect().get_center())
	await process_frame
	_check(bar.opened, "Moon entry tap opens the card in the Planetarium")
	_tap(bar.entry_rect().get_center())
	await process_frame
	_check(not bar.opened and explorer.active, "Moon entry tap again closes the card without leaving the Planetarium")
	_tap(bar.entry_rect().get_center())
	await process_frame
	# Outside tap closes the card; the Planetarium keeps Back
	# ownership until Escape leaves it for real.
	var outside_point := Vector2(root.get_visible_rect().size.x * 0.5, 150.0)
	_tap(outside_point)
	await process_frame
	_check(not bar.opened and explorer.active and not quit_on_go_back, "Outside tap closes the card; Planetarium keeps Back ownership")
	_escape_key()
	await process_frame
	await process_frame
	_check(not explorer.active and await BackChecks.bare_view_leaves(_world, _settle), "Escape leaves the Planetarium and quit_on_go_back restores")
	_tap(explorer.entry_rect().get_center())
	await process_frame
	await process_frame
	_check(explorer.active, "Planetarium reopens for the mode-switch check")
	bar.refresh_entry()
	# A mode switch closes the card too (never carries over).
	_tap(bar.entry_rect().get_center())
	await process_frame
	view.set_mode(ViewMode.MAP)
	await process_frame
	_check(not bar.opened and not explorer.active, "Switching to the map closes the Sky Date card and the Planetarium")
	view.set_mode(ViewMode.LANDSCAPE)
	await _settle()
	bar.refresh_entry()
	_check(not bar.entry_shown(), "Back in the landscape the Moon entry stays hidden")
	# A date shifted inside the Planetarium stays active after
	# leaving it (only the card UI closes), until reset/season/Teď.
	_tap(explorer.entry_rect().get_center())
	await process_frame
	await process_frame
	_check(explorer.active, "Planetarium reopens for the shifted-date check")
	for i in 30:
		await process_frame
		bar.refresh_entry()
		if bar.entry_shown():
			break
	_tap(bar.entry_rect().get_center())
	await process_frame
	_touch_tap(215, bar.next_rect().get_center())
	await process_frame
	_check(state.date_offset_days == 1 and bar.opened, "Next-day tap shifts the date inside the Planetarium")
	_escape_key()
	await process_frame
	_check(not bar.opened and explorer.active and not quit_on_go_back, "Escape closes the card first, Planetarium stays open and keeps Back ownership")
	_tap(bar.entry_rect().get_center())
	await process_frame
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(not bar.opened and explorer.active and not quit_on_go_back, "Android Back closes the card first, Planetarium stays open and keeps Back ownership")
	_tap(bar.entry_rect().get_center())
	await process_frame
	_check(bar.opened, "Card reopens inside the Planetarium before exit")
	var back_rect: Rect2 = explorer._rects["back"]
	_tap(back_rect.get_center())
	await process_frame
	_check(not bar.opened and explorer.active, "First Back tap closes only the card")
	_tap(back_rect.get_center())
	await process_frame
	await process_frame
	_check(not explorer.active and not bar.opened, "Back button leaves the Planetarium and closes the card")
	_check(state.date_offset_days == 1 and state.time_mode == "real_date_game_time", "Shifted date stays active after leaving the Planetarium (offset %d, mode %s)" % [state.date_offset_days, state.time_mode])
	_world.reset_sky_date_today()
	await process_frame
	await process_frame
	_check(await BackChecks.bare_view_leaves(_world, _settle), "quit_on_go_back restores after Planetarium exit")
	# Clean snapshot after every gesture above.
	var snap: Dictionary = view.input_state_snapshot()
	_check(int(snap.get("sky_date_bar_pointer", -1)) == -2 and not bool(snap.get("sky_date_bar_scrubbing", true)) and not bool(snap.get("sky_date_bar_open", true)), "Input snapshot is clean after the Sky Date gestures")
	_check_input_clean(view, "after Sky Date bar checks")
	# Preview never persists: starting from saved "game", a drag
	# preview and its cancel leave memory AND the config file at
	# "game" (zero disk writes); only the commit persists hybrid.
	var GraphicsSettings = preload("res://scripts/view3d/graphics_settings.gd")
	var persist_dir := OS.get_cache_dir().path_join("vlacky-skydate-persist-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(persist_dir)
	var persist_path := persist_dir.path_join("graphics.cfg")
	var language_before := _world.language_settings_path
	_world.graphics_settings_path = persist_path
	_world.language_settings_path = persist_dir.path_join("language.cfg")
	state.time_mode = "game"
	state.date_offset_days = 0
	_world._sky_pref_source_key = _world._sky_preference_source_key()
	var check_persist_save: bool = GraphicsSettings.save_sky(persist_path, state.to_dict()) == OK
	_check(check_persist_save and str(GraphicsSettings.load_sky(persist_path).get("sky_time_mode", "")) == "game", "Saved config starts at game for the preview-persistence check")
	_world.persistence_enabled = true
	_world.set_sky_date_offset(5, true)
	_check(state.time_mode == "game" and state.date_offset_days == 0 and _world._sky_date_preview_active and str(GraphicsSettings.load_sky(persist_path).get("sky_time_mode", "")) == "game", "Drag preview writes nothing: mode, offset and file stay at game")
	_world.cancel_sky_date_scrub()
	_check(state.time_mode == "game" and state.date_offset_days == 0 and not _world._sky_date_preview_active and str(GraphicsSettings.load_sky(persist_path).get("sky_time_mode", "")) == "game", "Cancelled preview restores game in memory and on disk")
	_world.set_sky_date_offset(5, true)
	_world.set_sky_date_offset(5, false)
	_check(state.time_mode == "real_date_game_time" and str(GraphicsSettings.load_sky(persist_path).get("sky_time_mode", "")) == "real_date_game_time", "Committed preview persists the hybrid mode exactly once")
	# External mutation invalidates the bar's armed gesture: a
	# scrub started from "game", then _set_day_phase, then the
	# stale release must commit nothing and persist nothing.
	state.time_mode = "game"
	state.date_offset_days = 0
	_world._sky_pref_source_key = _world._sky_preference_source_key()
	GraphicsSettings.save_sky(persist_path, state.to_dict())
	_world._day_events_key = ""
	_world._apply_sky_preference()
	await process_frame
	await process_frame
	_tap(explorer.entry_rect().get_center())
	await process_frame
	await process_frame
	bar.refresh_entry()
	_tap(bar.entry_rect().get_center())
	await process_frame
	var gen_before: int = _world._sky_date_preview_generation
	_touch(240, true, bar._track_point([2026, 8, 20]))
	_check(bar._previewing and _world._sky_date_preview_active and state.time_mode == "game", "Scrub from game arms the preview without switching modes")
	_world._set_day_phase("day")
	_check(not _world._sky_date_preview_active and not bar._previewing and bar._pointer == -2 and _world._sky_date_preview_generation > gen_before, "External phase pick cancels the preview and invalidates the armed gesture")
	_touch(240, false, bar._track_point([2026, 8, 20]))
	_check(state.time_mode == "game" and str(GraphicsSettings.load_sky(persist_path).get("sky_time_mode", "")) == "game", "Stale release after invalidation commits and persists nothing")
	bar.close()
	_world._set_day_phase("night")
	_world.persistence_enabled = false
	_world.graphics_settings_path = "user://graphics.cfg"
	_world.language_settings_path = language_before
	DirAccess.remove_absolute(persist_path)
	DirAccess.remove_absolute(persist_dir)
	# Restore the incoming world exactly.
	time.real_now_provider = Callable()
	time.real_offset_provider = Callable()
	_world.reset_sky_date_today()
	state.time_mode = mode_before
	state.date_offset_days = offset_before
	_world._day_events_key = ""
	_world._apply_sky_preference()
	_world.set_day_auto(auto_before, minutes_before)
	if not auto_before and str(_world._day_phase) != phase_before:
		_world._set_day_phase(phase_before)


## "Teď" (Variant A1): the Environment menu's real-now button puts
## the world into the real season/date/time; season picks return the
## sky to "game", manual phase picks keep today's real date, the
## shifted Planetarium date survives phase picks, the step is
## undoable, and a fresh install (empty temp dir, persistence on)
## starts in "Teď" while saved preferences/worlds are preserved.
func _real_now_checks() -> void:
	var view = _world.view_mode
	var state = _world.sky_state
	var time = state.time
	var season_before := str(_world._season)
	var season_auto_before: bool = _world._season_auto
	var auto_before: bool = _world._day_auto
	var minutes_before: int = _world._day_auto_minutes
	var phase_before := str(_world._day_phase)
	var mode_before: String = state.time_mode
	var offset_before: int = time.date_offset_days
	var history_before: bool = _world.record_object_history
	# Injected real instant: 2026-12-18 11:00 UTC = 12:00 local (CET).
	time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 12, 18, 11, 0, 0.0, 0)
	time.real_offset_provider = func(_unix_sec: float) -> int: return 60
	_world.activate_real_now()
	_check(_world._season == "winter" and not _world._season_auto and _world._day_auto and state.time_mode == "real" and time.date_offset_days == 0, "activate_real_now sets the real season, real source, automatic day cycle (season %s, mode %s)" % [_world._season, state.time_mode])
	_check(_world.is_real_now_active(), "is_real_now_active is true right after activation")
	var info_now: Dictionary = _world.real_now_preview_info()
	_check(str(info_now.get("season", "")) == "winter" and int(info_now.get("hour", -1)) == 12 and int(info_now.get("minute", -1)) == 0 and str(info_now.get("phase", "")) == "day" and float(info_now.get("moon_phase", -1.0)) >= 0.0 and float(info_now.get("moon_phase", 2.0)) <= 1.0 and bool(info_now.get("active", false)), "real_now_preview_info is live and accurate at the injected noon (got %s)" % str(info_now))
	# Season tap: back to the game source at zero offset, and the
	# preview info still pictures the real outside.
	_world.set_sky_date_offset(5, false)
	_world._set_season("summer")
	_check(state.time_mode == "game" and time.date_offset_days == 0 and _world._season == "summer" and not _world.is_real_now_active(), "Season tap returns the sky to game at offset 0")
	var info_idle: Dictionary = _world.real_now_preview_info()
	_check(str(info_idle.get("season", "")) == "winter" and not bool(info_idle.get("active", true)), "Preview info stays the real outside while the game sits in summer/game")
	# Season-cycle toggle from "Teď" also returns to "game".
	_world.activate_real_now()
	_world._set_season_auto(true)
	_check(state.time_mode == "game" and _world._season_auto and not _world.is_real_now_active(), "Season-auto toggle returns the sky to game")
	_world._set_season_auto(false)
	# Manual phase after "Teď": today's real date, game time.
	_world.activate_real_now()
	_world._set_day_phase("night")
	_check(state.time_mode == "real_date_game_time" and time.date_offset_days == 0 and str(_world._day_phase) == "night" and not _world.is_real_now_active(), "Manual Night after Teď keeps today's real date at game time")
	_check(_world.sky_displayed_date() == [2026, 12, 18], "Displayed date is still the real today after the manual pick (got %s)" % str(_world.sky_displayed_date()))
	# Manual phase in "game" keeps "game".
	_world._set_day_phase("evening")
	_check(state.time_mode == "real_date_game_time", "Manual phase keeps the hybrid source after leaving real")
	_world._set_season("autumn")
	_world._set_day_phase("morning")
	_check(state.time_mode == "game", "Manual phase in the game source keeps game")
	# A Planetarium-shifted hybrid date is untouched by phase picks.
	_world.activate_real_now()
	_world.set_sky_date_offset(3, false)
	_world._set_day_phase("morning")
	_check(state.time_mode == "real_date_game_time" and time.date_offset_days == 3, "Manual phase keeps a shifted Planetarium date (offset %d)" % time.date_offset_days)
	# Switching the day cycle off from "real" keeps today's date.
	_world.activate_real_now()
	_world.set_day_auto(false)
	_check(state.time_mode == "real_date_game_time" and not _world._day_auto and not _world.is_real_now_active(), "Day-auto off from Teď transitions to the hybrid today source")
	# Undo/redo of the "Teď" tap restores season AND sky source.
	_world.record_object_history = true
	_world._set_season("autumn")
	_world._set_day_phase("evening")
	_world.activate_real_now()
	_check(_world.is_real_now_active(), "Teď active before undo")
	_world._undo_last_track()
	await process_frame
	await process_frame
	_check(_world._season == "autumn" and str(_world._day_phase) == "evening" and state.time_mode == "game" and not _world.is_real_now_active(), "Undo restores the pre-Teď season, phase and sky source (season %s, phase %s, mode %s)" % [_world._season, str(_world._day_phase), state.time_mode])
	_world._redo_last_action()
	await process_frame
	await process_frame
	_check(_world.is_real_now_active(), "Redo re-applies Teď")
	_world.record_object_history = history_before
	# The 2D toolbar button drives the same activation.
	_world._set_season("summer")
	_check(_world._toolbar._buttons.has(Main.Toolbar.Action.ENVIRONMENT_NOW), "2D Environment menu carries the Teď button")
	_world._toolbar.activate(Main.Toolbar.Action.ENVIRONMENT_NOW)
	_check(_world.is_real_now_active(), "Toolbar Teď tap activates real-now")
	# The 3D popover button does too. The mode switch and the season
	# change each start an asynchronous rebuild during which ViewMode
	# ignores input entirely (preparing), and the popover's container
	# layout settles a frame or two after it opens; none of that is
	# bounded by a fixed frame count on a slow or loaded core, so wait
	# for the states themselves instead of counting frames.
	view.set_mode(ViewMode.LANDSCAPE)
	for i in 900:
		await process_frame
		if not view.preparing: break
	var mode_ready: bool = not view.preparing
	_check(mode_ready, "Mode switch finishes preparing before the 3D popover tap (preparing=%s)" % view.preparing)
	_world._set_season("summer")
	for i in 900:
		await process_frame
		if not view.preparing: break
	var season_ready: bool = not view.preparing
	_check(season_ready, "Season switch finishes preparing before the 3D popover tap (preparing=%s)" % view.preparing)
	# Dependent input only runs once its wait actually succeeded; a
	# timeout above has already been recorded as its own failure.
	var popover_opened := false
	if mode_ready and season_ready:
		_tap(view._env_button.get_global_rect().get_center())
		await process_frame
		if view._env_now_button == null:
			_check(false, "3D Environment popover carries the Teď button (button missing)")
		else:
			var settled_rect: Rect2 = view._env_now_button.get_global_rect()
			var rect_settled := false
			for i in 900:
				await process_frame
				var rect_now: Rect2 = view._env_now_button.get_global_rect()
				if rect_now == settled_rect and rect_now.size.x > 0.0 and rect_now.size.y > 0.0 and view._env_now_button.is_visible_in_tree():
					rect_settled = true
					break
				settled_rect = rect_now
			popover_opened = view._env_open and view._env_now_button.is_visible_in_tree() and rect_settled
			_check(popover_opened, "3D Environment popover carries the Teď button (open=%s, visible=%s, settled=%s, rect=%s)" % [view._env_open, view._env_now_button.is_visible_in_tree(), rect_settled, view._env_now_button.get_global_rect()])
	if popover_opened:
		_tap(view._env_now_button.get_global_rect().get_center())
		# Activation itself is synchronous once the tap reaches the button
		# (the toolbar check above needs no frame at all), but the pushed
		# press/release plus the popover container layout can take more
		# than the single resumed frame on a slow core. Wait for the
		# condition under a bounded deadline; a tap that never activates
		# still fails the check below.
		var now_deadline := Time.get_ticks_msec() + 5000
		while not _world.is_real_now_active() and Time.get_ticks_msec() < now_deadline:
			await process_frame
	_check(_world.is_real_now_active(), "3D popover Teď tap activates real-now")
	if popover_opened:
		_tap(view._env_button.get_global_rect().get_center())
		await process_frame
	# Undo persistence: game -> Teď -> Undo reloads "game" from the
	# config file (the mode change persists; the offset never does).
	var GraphicsSettings := preload("res://scripts/view3d/graphics_settings.gd")
	var undo_dir := OS.get_cache_dir().path_join("vlacky-realnow-undo-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(undo_dir)
	var undo_path := undo_dir.path_join("graphics.cfg")
	var language_before_undo := _world.language_settings_path
	_world.graphics_settings_path = undo_path
	_world.language_settings_path = undo_dir.path_join("language.cfg")
	_world.persistence_enabled = true
	_world.record_object_history = true
	state.time_mode = "game"
	time.date_offset_days = 0
	_world._sky_pref_source_key = _world._sky_preference_source_key()
	GraphicsSettings.save_sky(undo_path, state.to_dict())
	_world.activate_real_now()
	_check(str(GraphicsSettings.load_sky(undo_path).get("sky_time_mode", "")) == "real", "Teď tap persists sky_time_mode=real")
	_world._undo_last_track()
	await process_frame
	await process_frame
	_check(state.time_mode == "game" and str(GraphicsSettings.load_sky(undo_path).get("sky_time_mode", "")) == "game", "Undo of Teď restores and persists game (live %s)" % state.time_mode)
	# Paused undo: shift the date, pause the sky clock, tap Teď, then
	# undo — the frozen instant must re-anchor to the shifted date
	# (not stay on Teď's instant) while time stays paused.
	_world.set_sky_date_offset(3, false)
	# Deliberately different phases: the game sky sits paused at
	# Night (day progress 0.95) while the real clock reads noon.
	_world._day_auto = true
	_world._day_progress = 0.95
	_world._refresh_day_light(true)
	state.time_paused = true
	var PausedSunMoon = preload("res://scripts/astronomy/sun_moon.gd")
	var jd_paused_shifted := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var alt_paused_night := float(PausedSunMoon.sun_state(jd_paused_shifted, state.latitude_deg, state.longitude_deg)["alt_deg"])
	_check(alt_paused_night < 0.0, "Paused shifted sky sits at Night before the Teď tap (alt %.1f deg)" % alt_paused_night)
	_world.activate_real_now()
	var jd_te_now := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var alt_te_now := float(PausedSunMoon.sun_state(jd_te_now, state.latitude_deg, state.longitude_deg)["alt_deg"])
	_check(state.time_mode == "real" and absf(jd_te_now - jd_paused_shifted) > 1.0 / 86400.0 and alt_te_now > 0.0, "Teď tap while paused moves the frozen sky to the real noon instant (alt %.1f deg)" % alt_te_now)
	_world._undo_last_track()
	await process_frame
	await process_frame
	var jd_restored := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var alt_restored := float(PausedSunMoon.sun_state(jd_restored, state.latitude_deg, state.longitude_deg)["alt_deg"])
	_check(state.time_mode == "real_date_game_time" and time.date_offset_days == 3 and state.time_paused and absf(jd_restored - jd_paused_shifted) < 10.0 / 86400.0 and absf(_world._day_progress - 0.95) < 0.02 and alt_restored < 0.0, "Undo while paused restores shifted date AND Night time-of-day (progress %.3f, alt %.1f deg, delta %.2f s)" % [_world._day_progress, alt_restored, (jd_restored - jd_paused_shifted) * 86400.0])
	state.time_paused = false
	# Ordinary building edit: undoing it must NOT rewind the running
	# sky clock (only genuine environment/sky steps restore it).
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	for i in 120:
		await process_frame
		if not _world.in_3d(): break
	_world._select_tool(Main.Toolbar.Action.TRACK)
	_world.set_day_auto(false)
	_world._set_day_phase("day")
	var tracks_before_clock := _world._tracks.size()
	var elapsed_at_stroke: float = time.manual_elapsed_seconds
	_stroke(PackedVector2Array([Vector2(200, 380), Vector2(500, 380)]))
	await process_frame
	await process_frame
	await process_frame
	var elapsed_before_undo: float = time.manual_elapsed_seconds
	_check(_world._tracks.size() == tracks_before_clock + 1 and elapsed_before_undo > elapsed_at_stroke + 0.0005, "Manual sky clock advances during an ordinary track edit (%.3f -> %.3f s)" % [elapsed_at_stroke, elapsed_before_undo])
	_world._undo_last_track()
	_check(time.manual_elapsed_seconds >= elapsed_before_undo - 0.0005, "Undo of an ordinary track edit leaves the running sky clock untouched (%.3f s)" % time.manual_elapsed_seconds)
	# Rolled-over day survives undo: shift +3, wrap the automatic
	# clock to +4 (cycle floor advances), pause, tap Teď, undo —
	# the restored paused date must stay on day +4.
	_world.set_sky_date_offset(3, false)
	_world.set_day_auto(true, 10)
	_world._day_progress = 0.999
	_world._advance_day_clock(60.6, false)
	# Settle the last-JD cache at the post-wrap instant (production
	# resolves continuously; the pause freezes the last resolve).
	var _jd_after_wrap := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(time.get_cycle_floor() == [2026, 12, 22] and _world.sky_displayed_date() == [2026, 12, 22], "Automatic wrap rolls the cycle floor to day +4 (floor %s, displayed %s)" % [str(time.get_cycle_floor()), str(_world.sky_displayed_date())])
	state.time_paused = true
	var jd_wrap_paused := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.activate_real_now()
	_world._undo_last_track()
	await process_frame
	await process_frame
	var jd_wrap_restored := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(state.time_mode == "real_date_game_time" and time.date_offset_days == 3 and state.time_paused and time.get_cycle_floor() == [2026, 12, 22] and _world.sky_displayed_date() == [2026, 12, 22] and absf(jd_wrap_restored - jd_wrap_paused) < 10.0 / 86400.0, "Undo after wrap keeps day +4 (floor %s, displayed %s, delta %.2f s)" % [str(time.get_cycle_floor()), str(_world.sky_displayed_date()), (jd_wrap_restored - jd_wrap_paused) * 86400.0])
	state.time_paused = false
	# Ordinary placement across an automatic phase transition: the
	# frame carries no restore_sky_clock flag, so undo must not
	# rewind the running sky clock to the pre-transition progress.
	_world.set_day_auto(true, 10)
	_world._day_progress = 0.30
	_world._refresh_day_light(true)
	_world._action_before = Main.HistoryState.capture(_world)
	_world._advance_day_clock(270.0, true)
	var progress_evening: float = _world._day_progress
	_check(str(_world._day_phase) == "evening", "Automatic clock crossed into Evening during the placement (phase %s)" % str(_world._day_phase))
	_world._commit_object_action()
	_world._action_before = {}
	_world._undo_last_track()
	_check(absf(_world._day_progress - progress_evening) < 0.001, "Undo of ordinary placement across a phase change leaves the sky clock untouched (progress %.3f)" % _world._day_progress)
	# Manual Night inverted into the previous cycle by day_auto:
	# day_date_offset -1 (and the exact instant) survive a paused
	# Teď undo through the flagged restore.
	_world._set_day_phase("night")
	_world.set_day_auto(true, 10)
	_check(time.day_date_offset == -1, "Manual Night + day_auto inverts into the previous cycle (offset %d)" % time.day_date_offset)
	state.time_paused = true
	var jd_offset_paused := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.activate_real_now()
	_world._undo_last_track()
	await process_frame
	await process_frame
	var jd_offset_restored := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(time.day_date_offset == -1 and state.time_paused and absf(jd_offset_restored - jd_offset_paused) < 10.0 / 86400.0, "Paused undo restores day_date_offset -1 and the exact instant (offset %d, delta %.2f s)" % [time.day_date_offset, (jd_offset_restored - jd_offset_paused) * 86400.0])
	state.time_paused = false
	# Flagged toggle undo: manual Night -> day_auto (offset -1) ->
	# pause -> Undo must re-anchor on the current cycle (offset 0,
	# fresh manual anchor, exact instant); Redo returns to -1.
	time.day_date_offset = 0
	_world.set_day_auto(true, 10)
	_world._day_progress = 0.30
	_world._refresh_day_light(true)
	_world._set_day_phase("night")
	_world.set_day_auto(true, 10)
	_check(time.day_date_offset == -1, "Manual Night + day_auto setup inverts to offset -1 (offset %d)" % time.day_date_offset)
	state.time_paused = true
	var jd_toggle_paused := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._undo_last_track()
	await process_frame
	await process_frame
	var jd_toggle_restored := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var anchor_expected: float = time._cycle_midnight_jd() - 90.0 / 1440.0
	_check(not _world._day_auto and time.day_date_offset == 0 and state.time_paused and absf(time.manual_anchor_jd() - anchor_expected) < 10.0 / 86400.0 and absf(jd_toggle_restored - jd_toggle_paused) < 10.0 / 86400.0, "Flagged undo restores manual Night on the current cycle (offset %d, anchor delta %.2f s, JD delta %.2f s)" % [time.day_date_offset, (time.manual_anchor_jd() - anchor_expected) * 86400.0, (jd_toggle_restored - jd_toggle_paused) * 86400.0])
	_world._redo_last_action()
	await process_frame
	await process_frame
	var jd_toggle_redone := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world._day_auto and time.day_date_offset == -1 and absf(jd_toggle_redone - jd_toggle_paused) < 10.0 / 86400.0, "Redo returns cleanly to day_auto at offset -1 (offset %d, delta %.2f s)" % [time.day_date_offset, (jd_toggle_redone - jd_toggle_paused) * 86400.0])
	state.time_paused = false
	# Deep-night preserved elapsed (past the manual window end)
	# survives a flagged Teď undo unclamped: the restore lands
	# after events publication re-anchors the manual phase.
	_world._day_progress = 0.943
	_world._refresh_day_light(true)
	_world.set_day_auto(false)
	var elapsed_deep: float = time.manual_elapsed_seconds
	_check(elapsed_deep > time.manual_window_seconds(), "Deep-night elapsed preserved beyond the manual window (%.1f > %.1f s)" % [elapsed_deep, time.manual_window_seconds()])
	time._manual_anchor_jd -= 7.0
	state.time_paused = true
	var jd_deep_paused := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.activate_real_now()
	_world._undo_last_track()
	await process_frame
	await process_frame
	var jd_deep_restored := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(state.time_paused and is_equal_approx(time.manual_elapsed_seconds, elapsed_deep) and absf(jd_deep_restored - jd_deep_paused) < 10.0 / 86400.0, "Flagged undo preserves deep-night elapsed unclamped (%.1f s, JD delta %.2f s)" % [time.manual_elapsed_seconds, (jd_deep_restored - jd_deep_paused) * 86400.0])
	state.time_paused = false
	# Non-environment redo isolation: undo a track draw, shift the
	# Planetarium date, redo — the track returns, the date stays.
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	for i in 120:
		await process_frame
		if not _world.in_3d(): break
	_world._select_tool(Main.Toolbar.Action.TRACK)
	var tracks_before := _world._tracks.size()
	_stroke(PackedVector2Array([Vector2(200, 300), Vector2(500, 300)]))
	await process_frame
	await process_frame
	await process_frame
	_check(_world._tracks.size() == tracks_before + 1, "Track stroke draws one track for the redo check")
	_world._undo_last_track()
	await process_frame
	await process_frame
	_check(_world._tracks.size() == tracks_before, "Undo removes the drawn track")
	_world.set_sky_date_offset(2, false)
	_world._redo_last_action()
	await process_frame
	await process_frame
	_check(_world._tracks.size() == tracks_before + 1 and time.date_offset_days == 2 and state.time_mode == "real_date_game_time", "Track redo keeps the shifted Planetarium date (offset %d, mode %s)" % [time.date_offset_days, state.time_mode])
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	_world.record_object_history = history_before
	_world.persistence_enabled = false
	_world.graphics_settings_path = "user://graphics.cfg"
	_world.language_settings_path = language_before_undo
	DirAccess.remove_absolute(undo_path)
	DirAccess.remove_absolute(undo_dir)
	# Fresh installs: empty temp dir starts in Teď; a saved "game"
	# preference and a saved world season are preserved verbatim.
	var Store := preload("res://scripts/world_store.gd")
	var fresh_dir := OS.get_cache_dir().path_join("vlacky-realnow-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(fresh_dir)
	var fresh_world = load("res://main.tscn").instantiate()
	fresh_world.persistence_enabled = true
	fresh_world.save_path = fresh_dir.path_join("world.json")
	fresh_world.graphics_settings_path = fresh_dir.path_join("graphics.cfg")
	fresh_world.audio_settings_path = fresh_dir.path_join("audio.cfg")
	fresh_world.language_settings_path = fresh_dir.path_join("language.cfg")
	fresh_world.android_import_source = ""
	fresh_world.record_object_history = false
	fresh_world.uploader_enabled = false
	fresh_world.updater_enabled = false
	fresh_world._fresh_real_now_opt_in = true
	fresh_world.sky_state.time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 12, 18, 11, 0, 0.0, 0)
	fresh_world.sky_state.time.real_offset_provider = func(_unix_sec: float) -> int: return 60
	root.add_child(fresh_world)
	await process_frame
	await process_frame
	_check(fresh_world.is_real_now_active() and fresh_world._season == "winter", "Fresh install (empty temp dir) starts in Teď (season %s, mode %s)" % [fresh_world._season, fresh_world.sky_state.time_mode])
	_check(fresh_world._uploader == null and fresh_world._updater == null, "Fresh-install fixture creates no WorldUploader and no Updater (user:// upload files untouched)")
	_check(not FileAccess.file_exists(fresh_world.graphics_settings_path), "Fresh Teď activation leaves graphics.cfg unwritten before the first world save")
	await TestSupport.dispose_world(self, fresh_world, 0.0)
	# Interrupted first launch: a second launch in the same saveless
	# directory initializes Teď again; the first world save flushes it.
	var relaunch_world = load("res://main.tscn").instantiate()
	relaunch_world.persistence_enabled = true
	relaunch_world.save_path = fresh_dir.path_join("world.json")
	relaunch_world.graphics_settings_path = fresh_dir.path_join("graphics.cfg")
	relaunch_world.audio_settings_path = fresh_dir.path_join("audio.cfg")
	relaunch_world.language_settings_path = fresh_dir.path_join("language.cfg")
	relaunch_world.android_import_source = ""
	relaunch_world.record_object_history = false
	relaunch_world.uploader_enabled = false
	relaunch_world.updater_enabled = false
	relaunch_world._fresh_real_now_opt_in = true
	relaunch_world.sky_state.time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 12, 18, 11, 0, 0.0, 0)
	relaunch_world.sky_state.time.real_offset_provider = func(_unix_sec: float) -> int: return 60
	root.add_child(relaunch_world)
	await process_frame
	await process_frame
	_check(relaunch_world.is_real_now_active(), "Second fresh launch (no save yet) initializes Teď again")
	# Simulate an interruption between the preference flush and the
	# world write (the flush _save_world/_autosave_world run BEFORE
	# the world write starts): cfg=real on disk, still no world.json.
	relaunch_world._flush_pending_fresh_sky_save()
	_check(FileAccess.file_exists(fresh_dir.path_join("graphics.cfg")) and str(GraphicsSettings.load_sky(fresh_dir.path_join("graphics.cfg")).get("sky_time_mode", "")) == "real" and not FileAccess.file_exists(fresh_dir.path_join("world.json")), "Interrupted first save leaves cfg=real and no world.json")
	await TestSupport.dispose_world(self, relaunch_world, 0.0)
	# Crash window: cfg=real + no world file -> the next launch
	# initializes Teď again (real season + automatic day cycle).
	var crash_world = load("res://main.tscn").instantiate()
	crash_world.persistence_enabled = true
	crash_world.save_path = fresh_dir.path_join("world.json")
	crash_world.graphics_settings_path = fresh_dir.path_join("graphics.cfg")
	crash_world.audio_settings_path = fresh_dir.path_join("audio.cfg")
	crash_world.language_settings_path = fresh_dir.path_join("language.cfg")
	crash_world.android_import_source = ""
	crash_world.record_object_history = false
	crash_world.uploader_enabled = false
	crash_world.updater_enabled = false
	crash_world._fresh_real_now_opt_in = true
	crash_world.sky_state.time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 12, 18, 11, 0, 0.0, 0)
	crash_world.sky_state.time.real_offset_provider = func(_unix_sec: float) -> int: return 60
	root.add_child(crash_world)
	await process_frame
	await process_frame
	_check(crash_world.is_real_now_active() and crash_world._day_auto and crash_world._season == "winter", "Launch with cfg=real but no world re-initializes Teď (season %s, mode %s)" % [crash_world._season, crash_world.sky_state.time_mode])
	var crash_save_err: int = crash_world._save_world()
	_check(crash_save_err == OK and FileAccess.file_exists(fresh_dir.path_join("world.json")) and str(GraphicsSettings.load_sky(fresh_dir.path_join("graphics.cfg")).get("sky_time_mode", "")) == "real", "First completed save has world.json with cfg=real already flushed (err %d)" % crash_save_err)
	await TestSupport.dispose_world(self, crash_world, 0.0)
	# An accepted CLI sky override wins over fresh "Teď" init: preset
	# the override flag (as `_ready` derives it from the cmdline) with
	# the CLI value already applied, in an otherwise fresh directory.
	var cli_dir := OS.get_cache_dir().path_join("vlacky-realnow-cli-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(cli_dir)
	var cli_world = load("res://main.tscn").instantiate()
	cli_world.persistence_enabled = true
	cli_world.save_path = cli_dir.path_join("world.json")
	cli_world.graphics_settings_path = cli_dir.path_join("graphics.cfg")
	cli_world.audio_settings_path = cli_dir.path_join("audio.cfg")
	cli_world.language_settings_path = cli_dir.path_join("language.cfg")
	cli_world.android_import_source = ""
	cli_world.record_object_history = false
	cli_world.uploader_enabled = false
	cli_world.updater_enabled = false
	cli_world._fresh_real_now_opt_in = true
	cli_world._sky_time_cli_override = true
	cli_world.sky_state.time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 12, 18, 11, 0, 0.0, 0)
	cli_world.sky_state.time.real_offset_provider = func(_unix_sec: float) -> int: return 60
	root.add_child(cli_world)
	await process_frame
	await process_frame
	_check(cli_world.sky_state.time_mode != "real" and not cli_world.is_real_now_active(), "Fresh install with a CLI sky override keeps the CLI value instead of Teď (mode %s)" % cli_world.sky_state.time_mode)
	await TestSupport.dispose_world(self, cli_world, 0.0)
	DirAccess.remove_absolute(cli_dir.path_join("world.json"))
	DirAccess.remove_absolute(cli_dir.path_join("graphics.cfg"))
	DirAccess.remove_absolute(cli_dir.path_join("audio.cfg"))
	DirAccess.remove_absolute(cli_dir)
	# Upgraded install: a saved world WITHOUT any graphics_settings
	# must stay on the safe "game" fallback, season preserved.
	var upgrade_dir := OS.get_cache_dir().path_join("vlacky-realnow-upgrade-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(upgrade_dir)
	_world._set_season("spring")
	Store.save_world(upgrade_dir.path_join("world.json"), Store.capture(_world))
	_world._set_season(season_before)
	var upgrade_world = load("res://main.tscn").instantiate()
	upgrade_world.persistence_enabled = true
	upgrade_world.uploader_enabled = false
	upgrade_world.updater_enabled = false
	upgrade_world.save_path = upgrade_dir.path_join("world.json")
	upgrade_world.graphics_settings_path = upgrade_dir.path_join("graphics.cfg")
	upgrade_world.audio_settings_path = upgrade_dir.path_join("audio.cfg")
	upgrade_world.language_settings_path = upgrade_dir.path_join("language.cfg")
	upgrade_world.android_import_source = ""
	upgrade_world.record_object_history = false
	upgrade_world._fresh_real_now_opt_in = true
	upgrade_world.sky_state.time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 12, 18, 11, 0, 0.0, 0)
	upgrade_world.sky_state.time.real_offset_provider = func(_unix_sec: float) -> int: return 60
	root.add_child(upgrade_world)
	await process_frame
	await process_frame
	_check(upgrade_world._season == "spring" and upgrade_world.sky_state.time_mode == "game" and not upgrade_world.is_real_now_active(), "Saved world without a sky preference stays on game after upgrade (season %s, mode %s)" % [upgrade_world._season, upgrade_world.sky_state.time_mode])
	_check(upgrade_world._uploader == null and upgrade_world._updater == null, "Upgrade fixture creates no WorldUploader and no Updater")
	await TestSupport.dispose_world(self, upgrade_world, 0.0)
	DirAccess.remove_absolute(upgrade_dir.path_join("world.json"))
	DirAccess.remove_absolute(upgrade_dir.path_join("graphics.cfg"))
	DirAccess.remove_absolute(upgrade_dir.path_join("audio.cfg"))
	DirAccess.remove_absolute(upgrade_dir)
	# Backup-only recovery: world.json.bak without world.json and no
	# graphics.cfg — the recovered world counts as loaded, so fresh
	# "Teď" init must NOT fire (season/phase and "game" preserved).
	var backup_dir := OS.get_cache_dir().path_join("vlacky-realnow-backup-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(backup_dir)
	_world._set_season("spring")
	var backup_phase := str(_world._day_phase)
	Store.save_world(backup_dir.path_join("world.json"), Store.capture(_world))
	_world._set_season(season_before)
	DirAccess.rename_absolute(backup_dir.path_join("world.json"), backup_dir.path_join("world.json.bak"))
	var backup_world = load("res://main.tscn").instantiate()
	backup_world.persistence_enabled = true
	backup_world.save_path = backup_dir.path_join("world.json")
	backup_world.graphics_settings_path = backup_dir.path_join("graphics.cfg")
	backup_world.audio_settings_path = backup_dir.path_join("audio.cfg")
	backup_world.language_settings_path = backup_dir.path_join("language.cfg")
	backup_world.android_import_source = ""
	backup_world.record_object_history = false
	backup_world.uploader_enabled = false
	backup_world.updater_enabled = false
	backup_world._fresh_real_now_opt_in = true
	backup_world.sky_state.time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 12, 18, 11, 0, 0.0, 0)
	backup_world.sky_state.time.real_offset_provider = func(_unix_sec: float) -> int: return 60
	root.add_child(backup_world)
	await process_frame
	await process_frame
	_check(backup_world._season == "spring" and str(backup_world._day_phase) == backup_phase and backup_world.sky_state.time_mode == "game" and not backup_world.is_real_now_active(), "Backup-only recovery keeps saved season/phase and game mode (season %s, phase %s, mode %s)" % [backup_world._season, str(backup_world._day_phase), backup_world.sky_state.time_mode])
	await TestSupport.dispose_world(self, backup_world, 0.0)
	DirAccess.remove_absolute(backup_dir.path_join("world.json"))
	DirAccess.remove_absolute(backup_dir.path_join("world.json.bak"))
	DirAccess.remove_absolute(backup_dir.path_join("graphics.cfg"))
	DirAccess.remove_absolute(backup_dir.path_join("audio.cfg"))
	DirAccess.remove_absolute(backup_dir)
	var saved_dir := OS.get_cache_dir().path_join("vlacky-realnow-saved-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(saved_dir)
	var game_state = preload("res://scripts/astronomy/sky_state.gd").new()
	game_state.time_mode = "game"
	GraphicsSettings.save_sky(saved_dir.path_join("graphics.cfg"), game_state.to_dict())
	_world._set_season("spring")
	Store.save_world(saved_dir.path_join("world.json"), Store.capture(_world))
	_world._set_season(season_before)
	var kept_world = load("res://main.tscn").instantiate()
	kept_world.persistence_enabled = true
	kept_world.save_path = saved_dir.path_join("world.json")
	kept_world.graphics_settings_path = saved_dir.path_join("graphics.cfg")
	kept_world.audio_settings_path = saved_dir.path_join("audio.cfg")
	kept_world.language_settings_path = saved_dir.path_join("language.cfg")
	kept_world.android_import_source = ""
	kept_world.record_object_history = false
	kept_world.uploader_enabled = false
	kept_world.updater_enabled = false
	kept_world.sky_state.time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 12, 18, 11, 0, 0.0, 0)
	kept_world.sky_state.time.real_offset_provider = func(_unix_sec: float) -> int: return 60
	root.add_child(kept_world)
	await process_frame
	await process_frame
	_check(kept_world._season == "spring" and kept_world.sky_state.time_mode == "game" and not kept_world.is_real_now_active(), "Saved world season and saved game preference survive (season %s, mode %s)" % [kept_world._season, kept_world.sky_state.time_mode])
	await TestSupport.dispose_world(self, kept_world, 0.0)
	DirAccess.remove_absolute(fresh_dir.path_join("world.json"))
	DirAccess.remove_absolute(fresh_dir.path_join("graphics.cfg"))
	DirAccess.remove_absolute(fresh_dir.path_join("audio.cfg"))
	DirAccess.remove_absolute(fresh_dir)
	DirAccess.remove_absolute(saved_dir.path_join("world.json"))
	DirAccess.remove_absolute(saved_dir.path_join("graphics.cfg"))
	DirAccess.remove_absolute(saved_dir.path_join("audio.cfg"))
	DirAccess.remove_absolute(saved_dir)
	# Leaving "real" at 00:15 CEST (summer): the instant is captured
	# in "real" first, so neither the phase tap nor day-auto-off
	# jumps ~a day across local midnight.
	time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 7, 18, 22, 15, 0.0, 0)
	time.real_offset_provider = func(_unix_sec: float) -> int: return 120
	_world.activate_real_now()
	_check(str(_world._day_phase) == "night" and _world._season == "summer", "Injected 00:15 CEST derives night in summer (phase %s)" % str(_world._day_phase))
	var jd_real := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._set_day_phase("night")
	var jd_after := state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(state.time_mode == "real_date_game_time" and absf(jd_after - jd_real) < 2.0 / 24.0 and _world.sky_displayed_date() == [2026, 7, 19], "Phase tap at 00:15 CEST leaves real without a day jump (jd delta %.3f d, date %s)" % [jd_after - jd_real, str(_world.sky_displayed_date())])
	_world.activate_real_now()
	jd_real = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.set_day_auto(false)
	jd_after = state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(state.time_mode == "real_date_game_time" and absf(jd_after - jd_real) < 2.0 / 24.0, "Day-auto off at 00:15 CEST leaves real without a day jump (jd delta %.3f d)" % (jd_after - jd_real))
	# Explicit same-phase tap while "real" with the cycle off still
	# leaves "real" (the no-op yields only outside "real").
	_world.activate_real_now()
	_world._day_auto = false
	_world._set_day_phase("night")
	_check(state.time_mode == "real_date_game_time" and str(_world._day_phase) == "night", "Same-phase tap in real (cycle off) leaves real for the hybrid today")
	# Closed Teď menus do zero idle preview work: counting ACTUAL
	# Main.real_now_preview_info() calls, an environment apply plus
	# idle frames with both menus closed must not read the preview
	# at all; opening the 2D menu refreshes through the button once.
	var preview_before: int = _world._real_now_preview_calls
	_world._toolbar.close_menus()
	view._close_env_panel()
	_world._apply_environment()
	for i in 6: await process_frame
	_check(_world._real_now_preview_calls == preview_before, "Closed menus: _apply_environment + idle frames read the Teď preview 0 times (%d calls)" % (_world._real_now_preview_calls - preview_before))
	_world._toolbar.activate(Main.Toolbar.Action.ENVIRONMENT)
	await process_frame
	await process_frame
	_check(_world._real_now_preview_calls > preview_before, "Opening the 2D menu refreshes Teď artwork through the button (%d calls)" % (_world._real_now_preview_calls - preview_before))
	var preview_after_open: int = _world._real_now_preview_calls
	_world._toolbar.close_menus()
	_world._apply_environment()
	for i in 6: await process_frame
	_check(_world._real_now_preview_calls == preview_after_open, "Closed 2D menu returns to zero preview reads (%d extra calls)" % (_world._real_now_preview_calls - preview_after_open))
	# World-file environment apply ignores history-only sky keys:
	# an imported dict can never override the device preference.
	var EntityState := preload("res://scripts/entity_state.gd")
	var env_before: Dictionary = EntityState.capture_environment(_world)
	var mode_keep: String = state.time_mode
	var offset_keep: int = time.date_offset_days
	EntityState.apply_environment(_world, {"sky_time_mode": "custom", "sky_date_offset_days": 7})
	_check(state.time_mode == mode_keep and time.date_offset_days == offset_keep, "World-file apply ignores sky_time_mode/sky_date_offset_days keys (mode %s, offset %d)" % [state.time_mode, time.date_offset_days])
	EntityState.apply_environment(_world, env_before)
	# Restore the incoming world exactly.
	time.real_now_provider = Callable()
	time.real_offset_provider = Callable()
	state.time_mode = mode_before
	time.date_offset_days = offset_before
	_world._season = season_before
	_world._season_auto = season_auto_before
	_world._season_auto_minutes = minutes_before
	_world._day_events_key = ""
	_world._apply_environment()
	_world.set_day_auto(auto_before, minutes_before)
	if not auto_before and str(_world._day_phase) != phase_before:
		_world._set_day_phase(phase_before)
	# The throwaway worlds above resolve "auto" against this machine's
	# locale (English here), flipping the global locale; re-pin the
	# suite world's Czech so later checks (the voice gate included)
	# see the language the suite runs in.
	_world.set_language("cs")


## Sky Explorer (Etapa IV-C): the entry star's visibility rules
## (night yes, classic/Day no), entry/exit with full state restore,
## mouse drag + wheel and touch pinch, the zenith and horizon
## limits, centre-tap picking of Moon/planet/star on the
## deterministic custom night, empty-sky clearing, no building
## during observing, and the compass north tap + toggle.

func _sky_explorer_checks() -> void:
	var view = _world.view_mode
	var explorer = view._explorer
	var sky = view.view.astronomical_sky
	var state = _world.sky_state
	var phase_before: String = str(_world._day_phase)
	var time_before: String = state.time_mode
	var compass_before: bool = state.compass
	var names_before: bool = state.names_enabled
	var voice_before: bool = state.voice_enabled
	var auto_before: bool = _world._day_auto
	var auto_minutes_before: int = _world._day_auto_minutes
	# The day-clock checks leave the world on the map; observing
	# starts from the landscape (the sky panel above ran in 2D too).
	var mode_before: int = view.mode
	if mode_before == ViewMode.MAP:
		_world.set_view_mode(ViewMode.LANDSCAPE)
		await _settle()
	# Deterministic night as the stage checks do it: the custom
	# source in automatic mode is the fixed instant itself (the
	# manual Night anchor from the checks' leftover clock state
	# lands on the wrong morning). 
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._apply_sky_preference()
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 180:
		await process_frame
		if sky.explorer_available() and _world._day_phase == "night":
			break
	_check(sky.explorer_available(), "Deterministic night offers the Sky Explorer entry")
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Entry star shows over the landscape at night")
	state.sky_mode = "classic"
	_world._apply_sky_preference()
	await process_frame
	await process_frame
	_check(not explorer.entry_shown(), "Classic sky hides the entry star (no entry in classic mode)")
	state.sky_mode = "astronomical"
	_world._apply_sky_preference()
	await process_frame
	_world._set_day_phase("day")
	sky.refresh(_world.world_state, 0.0, true)
	for i in 60:
		await process_frame
		explorer.refresh_entry()
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown() and explorer.entry_is_day(), "Manual Day shows the Sun entry button (day is open too)")
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Night brings the entry star back")
	# P1 #3: the entry star must never steal taps from open menus.
	var tb = _world._toolbar
	var group0: int = int(tb.group_keys()[0])
	tb._group_panels[group0].show()
	explorer.refresh_entry()
	_check(not explorer.entry_shown() and explorer._popovers_open(), "Entry star hides while a toolbar menu is open")
	tb.close_menus()
	explorer.refresh_entry()
	_check(explorer.entry_shown(), "Entry star returns when the menu closes")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	explorer.refresh_entry()
	_check(not explorer.entry_shown() and view._env_open, "Entry star hides while the Environment popover is open")
	_escape_key()
	await process_frame
	explorer.refresh_entry()
	_check(explorer.entry_shown() and not view._env_open, "Entry star returns after the popover closes")
	view._cab_picker.opened = true  # open() needs cab choices; only the flag matters here
	explorer.refresh_entry()
	_check(not explorer.entry_shown() and view._cab_picker.opened, "Entry star hides while the cab picker is open")
	view._cab_picker.close()
	_world._start_cinema()
	explorer.refresh_entry()
	_check(not explorer.entry_shown() and _world._cinema, "Entry star hides during cinema")
	_world._stop_cinema()
	explorer.refresh_entry()
	_check(explorer.entry_shown(), "Entry star returns after cinema")
	tb._group_panels[group0].show()
	_check(explorer.enter() and not tb.picker_open(), "Entering observation closes open menus")
	_escape_key()
	await process_frame
	_check(not explorer.active, "Escape leaves after the menu-closing entry")
	_world.set_simulation_paused(true)
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(not explorer.active, "Entry tap while paused does not open the mode (the 3D camera stands still too)")
	_world.set_simulation_paused(false)
	await process_frame
	var focus0: Vector3 = view._focus
	var dist0: float = view._distance
	var yaw0: float = view._yaw
	var tool0: int = int(_world._toolbar._tool)
	var history0: int = _world._history.size()
	var trains0: int = _world._trains.size()
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view.mode == ViewMode.LANDSCAPE, "Entry star opens observation inside the landscape view")
	# P2 #12: while active the explorer consumes every event kind.
	var key_probe := InputEventKey.new()
	key_probe.physical_keycode = KEY_A
	key_probe.pressed = true
	_check(explorer.handle_input(key_probe), "Explorer consumes key events while active")
	var motion_probe := InputEventMouseMotion.new()
	motion_probe.position = Vector2(640, 360)
	_check(explorer.handle_input(motion_probe), "Explorer consumes pointer motion while active")
	var emu_probe := InputEventMouseButton.new()
	emu_probe.device = InputEvent.DEVICE_ID_EMULATION
	emu_probe.button_index = MOUSE_BUTTON_LEFT
	emu_probe.position = Vector2(640, 360)
	_check(explorer.handle_input(emu_probe) and explorer._touches.is_empty() and not explorer._mouse_drag, "Emulated events are consumed while active without touching gestures")
	_check(not _world._toolbar.visible and not view._env_button.visible and not view._bird_button.visible and not view._cab_button.visible, "Building toolbar and 3D HUD hide while observing")
	explorer.fov_deg = 30.0
	explorer.update_camera(0.0)
	_check(is_equal_approx(view.view.camera.fov, 30.0), "Observation FOV reaches the camera")
	var eye: Vector3 = view.view.camera.position
	_check(is_equal_approx(eye.x, focus0.x) and is_equal_approx(eye.z, focus0.z) and is_equal_approx(eye.y, explorer._balloon_height), "Balloon floats above the view centre from the overview")
	_check(eye.y >= SkyExplorer.static_top_y(view.view.static_root) + explorer.BALLOON_CLEARANCE - 0.001 and eye.y >= explorer.BALLOON_MIN_HEIGHT, "Balloon eye is above every static scenery top")

	var az0: float = explorer.az_deg
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 400))
	_motion(Vector2(740, 400), Vector2(100, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(740, 400))
	await process_frame
	_check(absf(wrapf(explorer.az_deg - az0 + 180.0, 0.0, 360.0) - 180.0) > 5.0, "Mouse drag looks around (azimuth turns)")
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 400))
	_motion(Vector2(640, 300), Vector2(0, -5000))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(640, 300))
	_check(is_equal_approx(explorer.el_deg, 90.0), "Drag upward reaches the zenith exactly")
	var zenith_basis: Basis = SkyExplorer.basis_of(explorer.az_deg, explorer.el_deg)
	_check(is_equal_approx(absf(zenith_basis.determinant()), 1.0) and is_equal_approx(zenith_basis.x.length(), 1.0) and is_equal_approx(zenith_basis.z.length(), 1.0), "Zenith basis stays orthonormal (no gimbal flip)")
	_check((-zenith_basis.z).distance_to(Vector3.UP) < 0.001, "Zenith forward is straight up")
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 400))
	_motion(Vector2(640, 500), Vector2(0, 5000))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(640, 500))
	_check(is_equal_approx(explorer.el_deg, -60.0), "Drag downward stops 60 degrees below the horizon (balloon look-down)")
	# Balloon (Stage A): pure height/clamp math, an eased flight at
	# constant height, a landscape tap that keeps the selection,
	# and looking around during the flight.
	var synth_root := Node3D.new()
	var synth_box := MeshInstance3D.new()
	var synth_mesh := BoxMesh.new()
	synth_mesh.size = Vector3(1.0, 3.0, 1.0)
	synth_box.mesh = synth_mesh
	synth_box.position = Vector3(0.0, 2.0, 0.0)
	synth_root.add_child(synth_box)
	_check(is_equal_approx(SkyExplorer.static_top_y(synth_root), 3.5), "Static top scan finds the highest scenery top")
	synth_root.free()
	# Shadow-only casters (tunnel shells) and hidden ancestors are
	# not scenery (review P3-8): the balloon must not climb for them.
	var shadow_root := Node3D.new()
	var vis_box := MeshInstance3D.new()
	var vis_mesh := BoxMesh.new()
	vis_mesh.size = Vector3(1.0, 2.0, 1.0)
	vis_box.mesh = vis_mesh
	vis_box.position = Vector3(0.0, 1.0, 0.0)
	shadow_root.add_child(vis_box)
	var shadow_box := MeshInstance3D.new()
	var shadow_mesh := BoxMesh.new()
	shadow_mesh.size = Vector3(1.0, 1.0, 1.0)
	shadow_box.mesh = shadow_mesh
	shadow_box.position = Vector3(0.0, 8.0, 0.0)
	shadow_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shadow_root.add_child(shadow_box)
	var hidden_parent := Node3D.new()
	hidden_parent.visible = false
	var hidden_box := MeshInstance3D.new()
	hidden_box.mesh = shadow_mesh
	hidden_box.position = Vector3(0.0, 11.0, 0.0)
	hidden_parent.add_child(hidden_box)
	shadow_root.add_child(hidden_parent)
	_check(is_equal_approx(SkyExplorer.static_top_y(shadow_root), 2.0), "Static top scan ignores shadow-only casters and hidden ancestors")
	shadow_root.free()
	_check(is_equal_approx(SkyExplorer.balloon_height_for_top(0.0), explorer.BALLOON_MIN_HEIGHT), "Empty meadow keeps the minimum balloon height")
	_check(is_equal_approx(SkyExplorer.balloon_height_for_top(2.72), 2.72 + explorer.BALLOON_CLEARANCE), "Balloon height is the static top plus the clearance")
	_check(SkyExplorer.balloon_flight_duration(0.0) >= 1.0 and SkyExplorer.balloon_flight_duration(1000.0) <= 2.5, "Balloon flight lasts between 1 and 2.5 seconds")
	var grown_bounds: Rect2 = explorer.world_bounds_3d().grow(explorer.BALLOON_MARGIN)
	_check(grown_bounds.has_area(), "Balloon clamp area is the world ground plate plus margin")
	var far_dest: Dictionary = explorer.landscape_destination(Vector3(1.0, -0.02, 0.3).normalized())
	_check(bool(far_dest.get("ok", false)) and grown_bounds.grow(0.01).has_point(Vector2((far_dest["point"] as Vector3).x, (far_dest["point"] as Vector3).z)), "Near-horizon landscape tap clamps to the world bounds")
	_check(not bool(explorer.landscape_destination(Vector3.UP).get("ok", false)), "Upward ray has no landscape destination")
	var eye_before_flight: Vector3 = explorer._eye
	explorer.start_balloon_flight(Vector3(eye_before_flight.x + 10.0, 0.0, eye_before_flight.z))
	_check(explorer._balloon_flying, "Landscape destination starts the balloon flight")
	var az_before_flight: float = explorer.az_deg
	explorer._apply_drag(Vector2(40.0, 0.0))
	_check(explorer._balloon_flying and absf(wrapf(explorer.az_deg - az_before_flight + 180.0, 0.0, 360.0) - 180.0) > 0.5, "Drag keeps looking around during the balloon flight")
	explorer.update_camera(explorer._balloon_duration)
	_check(not explorer._balloon_flying and is_equal_approx(explorer._eye.x, eye_before_flight.x + 10.0) and is_equal_approx(explorer._eye.y, explorer._balloon_height), "Balloon flight lands at the destination at constant height")
	# Static hit: tapping a roof/tree sends the balloon to THAT
	# place, not far behind it on the ground plane.
	var tap_box := MeshInstance3D.new()
	var tap_mesh := BoxMesh.new()
	tap_mesh.size = Vector3(3.0, 3.0, 3.0)
	tap_box.mesh = tap_mesh
	tap_box.position = Vector3(explorer._eye.x + 6.0, 1.0, explorer._eye.z)
	view.view.static_root.add_child(tap_box)
	var tap_dir: Vector3 = (tap_box.position + Vector3(0.0, 1.0, 0.0) - explorer._eye).normalized()
	var tap_dest: Dictionary = explorer.landscape_destination(tap_dir)
	_check(bool(tap_dest.get("ok", false)) and absf((tap_dest["point"] as Vector3).x - tap_box.position.x) < 2.5 and absf((tap_dest["point"] as Vector3).z - tap_box.position.z) < 2.5,
		"Landscape tap on a static object stops at the object, not beyond it")
	view.view.static_root.remove_child(tap_box)
	tap_box.free()
	# Redirect mid-flight keeps the velocity (no stop-and-restart)
	# and the moving-picture factor stays on during the flight.
	explorer.start_balloon_flight(Vector3(explorer._eye.x + 30.0, 0.0, explorer._eye.z))
	explorer.update_camera(0.35)
	var vel_before: Vector3 = explorer._balloon_vel
	explorer.start_balloon_flight(Vector3(explorer._eye.x + 30.0, 0.0, explorer._eye.z))
	explorer.update_camera(0.05)
	var vel_after: Vector3 = explorer._balloon_vel
	_check(vel_before.length() > 0.5 and vel_after.length() > 0.3 * vel_before.length() and vel_after.normalized().dot(vel_before.normalized()) > 0.5,
		"Balloon redirect keeps its velocity (continuous flight)")
	_check(view.is_moving(), "Moving-picture factor applies during the balloon flight")
	# Bounded redirect (review P2-5): an edge-parallel flight and a
	# reverse redirect mid-flight; every stepped eye position
	# stays inside the grown bounds (the Hermite entry tangent
	# can overshoot the rect mid-flight otherwise).
	var flight_bounds_ok := true
	explorer._eye = Vector3(grown_bounds.position.x + 0.3, explorer._balloon_height, grown_bounds.position.y + 0.3)
	explorer.start_balloon_flight(Vector3(grown_bounds.end.x - 0.3, 0.0, grown_bounds.position.y + 0.3))
	for i in 50:
		explorer.update_camera(0.02)
		if not grown_bounds.grow(0.001).has_point(Vector2(explorer._eye.x, explorer._eye.z)):
			flight_bounds_ok = false
	explorer.start_balloon_flight(Vector3(grown_bounds.position.x + 0.2, 0.0, grown_bounds.end.y - 0.2))
	for i in 240:
		explorer.update_camera(0.02)
		if not grown_bounds.grow(0.001).has_point(Vector2(explorer._eye.x, explorer._eye.z)):
			flight_bounds_ok = false
	_check(flight_bounds_ok, "Redirected balloon flight stays inside the grown bounds (edge-parallel + reverse)")
	# Tangent-limited redirect (review P2-2): a fast outward
	# velocity at the bound retargeted across the world. The
	# tangent is limited before the curve runs (its Bezier
	# control point clamped), so every step stays inside AND
	# step lengths stay continuous - the old per-step clamp
	# pinned the outward axis exactly on the bound while the
	# velocity still pointed out.
	explorer._eye = Vector3(grown_bounds.end.x - 1.0, explorer._balloon_height, grown_bounds.position.y + 1.0)
	explorer._balloon_from = explorer._eye
	explorer._balloon_to = explorer._eye
	explorer._balloon_flying = true
	explorer._balloon_vel = Vector3(80.0, 0.0, 0.0)
	explorer.start_balloon_flight(Vector3(grown_bounds.position.x + 1.0, 0.0, grown_bounds.end.y - 1.0))
	var tangent_ok := true
	var prev_tangent_eye: Vector3 = explorer._eye
	var prev_tangent_step := 0.0
	for i in 170:
		explorer.update_camera(1.0 / 60.0)
		if not grown_bounds.grow(0.001).has_point(Vector2(explorer._eye.x, explorer._eye.z)):
			tangent_ok = false
		var tangent_step: float = explorer._eye.distance_to(prev_tangent_eye)
		prev_tangent_eye = explorer._eye
		var tangent_left: float = Vector2(explorer._balloon_to.x - explorer._eye.x, explorer._balloon_to.z - explorer._eye.z).length()
		if explorer._balloon_flying and tangent_left > 5.0 and (tangent_step < 0.001 or absf(explorer._eye.x - grown_bounds.end.x) < 0.0001 or absf(explorer._eye.z - grown_bounds.position.y) < 0.0001):
			tangent_ok = false
		if prev_tangent_step > 0.001 and tangent_step > prev_tangent_step * 4.0 + 0.02:
			tangent_ok = false
		prev_tangent_step = tangent_step
	_check(tangent_ok, "Tangent-limited redirect stays inside with continuous steps (no axis pinning)")
	explorer.update_camera(explorer._balloon_duration + 0.5)
	# Entry clamp (review P2-2): an overview focus outside the
	# grown bounds still starts the balloon inside them; the
	# saved camera (the exact return pose) is not clamped.
	var focus_home: Vector3 = view._focus
	view._focus = Vector3(grown_bounds.end.x + 500.0, 0.0, grown_bounds.position.y - 300.0)
	explorer.exit()
	explorer.enter()
	_check(grown_bounds.grow(0.001).has_point(Vector2(explorer._eye.x, explorer._eye.z)),
		"Balloon entry XZ clamps into the grown bounds from an outside focus")
	explorer.exit()
	view._focus = focus_home
	explorer.enter()
	explorer.update_camera(0.0)
	explorer.selected = {"id": "moon", "kind": "moon", "dir": Vector3.UP}
	explorer.el_deg = -45.0
	explorer.update_camera(0.0)
	explorer.tap_at(explorer._size * 0.5)
	_check(str(explorer.selected.get("id", "")) == "moon", "Landscape tap keeps the sky selection")
	explorer.selected = {}
	explorer.el_deg = 35.0
	explorer.update_camera(0.0)
	explorer.fov_deg = 60.0
	for i in 12:
		_mouse(MOUSE_BUTTON_WHEEL_UP, true, Vector2(640, 360))
	_check(is_equal_approx(explorer.fov_deg, 25.0), "Wheel zoom stops at the 25 degree limit")
	for i in 30:
		_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, Vector2(640, 360))
	_check(is_equal_approx(explorer.fov_deg, 75.0), "Wheel zoom stops at the 75 degree limit")
	explorer.fov_deg = 60.0
	_touch(41, true, Vector2(540, 360))
	_touch(42, true, Vector2(740, 360))
	_drag(42, Vector2(800, 360), Vector2(60, 0))
	_touch(42, false, Vector2(800, 360))
	_touch(41, false, Vector2(540, 360))
	_check(absf(explorer.fov_deg - 60.0 * 200.0 / 260.0) < 1.5, "Two-finger pinch zooms the field of view")
	# P3: a third finger joins nothing and cannot break the pinch.
	explorer.fov_deg = 60.0
	_touch(61, true, Vector2(540, 360))
	_touch(62, true, Vector2(740, 360))
	_touch(63, true, Vector2(900, 360))
	_check(explorer._touches.size() == 2, "Third finger is not tracked")
	_drag(62, Vector2(800, 360), Vector2(60, 0))
	var fov_after_pinch: float = explorer.fov_deg
	_touch(63, false, Vector2(900, 360))
	_drag(62, Vector2(860, 360), Vector2(60, 0))
	_check(absf(explorer.fov_deg - fov_after_pinch) > 1.0, "Pinch keeps working after the third finger lifts")
	_touch(62, false, Vector2(860, 360))
	_touch(61, false, Vector2(540, 360))
	explorer.fov_deg = 60.0
	# Constellations (IV-A/B merged): entering stages the observation
	# defaults, the slots cycle the layer modes, and a tap inside a
	# candidate's radius selects it below every point object.
	_check(state.constellation_lines_mode == "all" and state.constellation_art_mode == "selected" and state.constellation_scope == "kids" and state.constellation_selected == "", "Entering stages kids lines-all and art-selected")
	for i in 90:
		await process_frame
		if sky.constellation_layer != null:
			break
	_check(sky.constellation_layer != null, "Constellation layer materializes on the first enabled frame")
	# Variant B: one 3-state button cycles lines -> lines+artwork
	# -> off -> lines (entry default is state 1, lines).
	_check(explorer.constellation_toggle_state() == 1, "Constellations button starts in state 1 (lines) on entry")
	_touch_tap(48, explorer.constellations_button_rect().get_center())
	_check(state.constellation_lines_mode == "all" and state.constellation_art_mode == "all" and explorer.constellation_toggle_state() == 2, "Constellations button cycles lines -> lines+artwork")
	_touch_tap(49, explorer.constellations_button_rect().get_center())
	_check(state.constellation_lines_mode == "off" and state.constellation_art_mode == "off" and explorer.constellation_toggle_state() == 0, "Constellations button cycles lines+artwork -> off")
	_touch_tap(50, explorer.constellations_button_rect().get_center())
	_check(state.constellation_lines_mode == "all" and state.constellation_art_mode == "selected" and explorer.constellation_toggle_state() == 1, "Constellations button cycles off -> lines (selected artwork only)")
	_check(not explorer._rects.has("lines") and not explorer._rects.has("pictures") and not explorer._rects.has("compass_toggle"), "Thumb zones carry no separate lines/pictures/compass-toggle slots")
	# The 3-state toggle value follows the live layer modes.
	sky.set_constellation_lines_mode("off")
	_check(state.constellation_lines_mode == "off", "Lines mode off")
	sky.set_constellation_lines_mode("all")
	_check(state.constellation_lines_mode == "all" and explorer.constellation_toggle_state() == 1, "Lines on with selected artwork is toggle state 1")
	sky.set_constellation_art_mode("off")
	_check(state.constellation_art_mode == "off", "Art mode off")
	sky.set_constellation_art_mode("selected")
	_check(explorer.constellation_toggle_state() == 1, "Selected artwork returns the toggle to state 1")
	var sky_objects: Array = sky.visible_sky_objects(true, 3.0)
	var constellation: Dictionary = {}
	var point_objects: Array = []
	for entry in sky_objects:
		var found: Dictionary = entry
		var found_kind := str(found.get("kind", ""))
		if found_kind == "constellation" and float(found.get("radius_deg", 0.0)) > 0.0:
			if constellation.is_empty():
				constellation = found
		elif found_kind in ["moon", "planet", "star"]:
			point_objects.append(found)
	if not constellation.is_empty():
		# Prefer Leo or Orion (children's favourites, both up on this
		# January night) when one sits clear of point objects beyond
		# the tap tolerance; otherwise any far kids constellation.
		var chosen_preferred := false
		for wanted in ["Leo", "Ori"]:  # catalog id is Ori, not Orion (review P3)
			for entry in sky_objects:
				var found: Dictionary = entry
				if str(found.get("kind", "")) != "constellation" or str(found.get("body_key", "")) != wanted or float(found.get("radius_deg", 0.0)) <= 0.0:
					continue
				var far_from_points := true
				for point in point_objects:
					if (found["dir"] as Vector3).angle_to(point["dir"] as Vector3) < deg_to_rad(5.0):
						far_from_points = false
						break
				if far_from_points:
					constellation = found
					chosen_preferred = true
					break
			if chosen_preferred:
				break
		if not chosen_preferred:
			for entry in sky_objects:
				var found: Dictionary = entry
				if str(found.get("kind", "")) != "constellation" or float(found.get("radius_deg", 0.0)) <= 0.0:
					continue
				var far_from_points := true
				for point in point_objects:
					if (found["dir"] as Vector3).angle_to(point["dir"] as Vector3) < deg_to_rad(7.0):
						far_from_points = false
						break
				if far_from_points:
					constellation = found
					break
	_check(not constellation.is_empty(), "Kids constellations are offered to the picker at night")
	if not constellation.is_empty():
		var constellation_dir: Vector3 = constellation["dir"]
		explorer.az_deg = fposmod(rad_to_deg(atan2(constellation_dir.x, -constellation_dir.z)), 360.0)
		explorer.el_deg = float(constellation["alt_deg"])
		explorer.fov_deg = 45.0
		explorer.update_camera(0.0)
		var constellation_pick: Dictionary = explorer.tap_at(root.get_visible_rect().size * 0.5)
		_check(str(constellation_pick.get("id", "")) == str(constellation["id"]) and str(constellation_pick.get("kind", "")) == "constellation", "Tap inside the constellation radius picks it below point objects")
		_check(state.constellation_selected == str(constellation.get("body_key", "")), "Constellation selection reaches the layer state")
		_check(state.constellation_style == "C", "Constellation pick reveals style C artwork")
		_check(state.constellation_art_mode != "off", "Artwork is on for the selected constellation")
		_check(explorer.selection_ring().is_empty(), "No selection ring around a picked constellation (artwork is the feedback)")
		_check(not explorer.selection_label_geometry().is_empty(), "Constellation keeps its name-label anchor without the ring")
		# Back to all-available artwork: the gentle saved style, not
		# the style-C reveal the pick just forced (state 1 -> 2).
		_touch_tap(54, explorer.constellations_button_rect().get_center())
		_check(state.constellation_art_mode == "all" and state.constellation_style == "B" and explorer.constellation_toggle_state() == 2, "Constellations button shows all artwork in the gentle saved style")
		_touch_tap(55, explorer.constellations_button_rect().get_center())
		_check(state.constellation_art_mode == "off" and explorer.constellation_toggle_state() == 0, "Constellations button cycles all artwork -> off after a pick")
		# P2 #6: in all-artwork mode a constellation pick must not
		# force the global style C; clearing restores nothing.
		sky.set_constellation_art_mode("all")
		sky.set_constellation_style("B")
		explorer.selected = constellation.duplicate()
		explorer._sync_constellation_selection("", "")
		_check(state.constellation_style == "B", "Style C is not forced while all artwork shows")
		_check(state.constellation_selected == str(constellation.get("body_key", "")), "Constellation still selects in all-artwork mode")
		explorer.selected = {}
		explorer._sync_constellation_selection("constellation")
		_check(state.constellation_style == "B" and state.constellation_selected == "", "Clearing in all-artwork mode hides the pick and keeps the style")
		sky.set_constellation_art_mode("selected")
	# A bright star inside a constellation wins the tap, and its
	# constellation is gently marked in the layer behind it.
	var inside_star: Dictionary = {}
	var inside_constellation := ""
	for entry in sky_objects:
		var star_found: Dictionary = entry
		if str(star_found.get("kind", "")) != "star":
			continue
		for centry in sky_objects:
			var c_found: Dictionary = centry
			if str(c_found.get("kind", "")) != "constellation" or float(c_found.get("radius_deg", 0.0)) <= 0.0:
				continue
			if rad_to_deg((star_found["dir"] as Vector3).angle_to(c_found["dir"] as Vector3)) > float(c_found["radius_deg"]):
				continue
			var clear_of_bodies := true
			for bentry in sky_objects:
				var b_found: Dictionary = bentry
				if str(b_found.get("kind", "")) in ["moon", "planet"] and (star_found["dir"] as Vector3).angle_to(b_found["dir"] as Vector3) < deg_to_rad(6.0):
					clear_of_bodies = false
					break
			if clear_of_bodies:
				inside_star = star_found
				inside_constellation = str(c_found.get("body_key", ""))
				break
		if not inside_star.is_empty():
			break
	_check(not inside_star.is_empty(), "A bright star sits inside a kids constellation at night")
	if not inside_star.is_empty():
		var inside_dir: Vector3 = inside_star["dir"]
		explorer.az_deg = fposmod(rad_to_deg(atan2(inside_dir.x, -inside_dir.z)), 360.0)
		explorer.el_deg = float(inside_star["alt_deg"])
		explorer.fov_deg = 45.0
		explorer.update_camera(0.0)
		var inside_pick: Dictionary = explorer.tap_at(root.get_visible_rect().size * 0.5)
		_check(str(inside_pick.get("id", "")) == str(inside_star["id"]) and str(inside_pick.get("kind", "")) == "star", "Star inside a constellation wins the tap over the area")
		_check(explorer._highlighted == inside_constellation, "Star inside a constellation highlights its lines only")
		_check(state.constellation_selected == "", "Star pick shows no constellation artwork")
		_check(sky.constellation_highlighted == inside_constellation, "Sky stores the line highlight for the star pick")
		await process_frame
		await process_frame
		_check(sky.constellation_layer != null and sky.constellation_layer.highlighted_id == inside_constellation, "Layer keeps the highlight across frames (highlighted_id)")
	# Centre-tap picking on the deterministic night (2025-01-16:
	# Mars/Jupiter high, Moon low in the east).
	var objects: Array = sky.visible_sky_objects(true, 3.0)
	var moon: Dictionary = {}
	var planet: Dictionary = {}
	var star: Dictionary = {}
	var planets: Array = []
	for entry in objects:
		var found: Dictionary = entry
		match str(found.get("kind", "")):
			"moon":
				if moon.is_empty():
					moon = found
			"planet":
				planets.append(found)
	if not moon.is_empty():
		for entry in planets:
			var candidate: Dictionary = entry
			if (candidate["dir"] as Vector3).angle_to(moon["dir"] as Vector3) > deg_to_rad(8.0):
				planet = candidate
				break
	if not moon.is_empty() and not planet.is_empty():
		for entry in objects:
			var candidate: Dictionary = entry
			if str(candidate.get("kind", "")) == "star" \
					and (candidate["dir"] as Vector3).angle_to(moon["dir"] as Vector3) > deg_to_rad(8.0) \
					and (candidate["dir"] as Vector3).angle_to(planet["dir"] as Vector3) > deg_to_rad(8.0):
				star = candidate
				break
	_check(not moon.is_empty() and not planet.is_empty() and not star.is_empty(), "Deterministic night offers Moon, a planet and a bright star kept apart")
	var seen: Array = []
	var cleared := [false]
	explorer.sky_object_selected.connect(func(d: Dictionary) -> void: seen.append(str(d.get("id", ""))))
	explorer.sky_selection_cleared.connect(func() -> void: cleared[0] = true)
	for target in [moon, planet, star]:
		var dir: Vector3 = target["dir"]
		explorer.az_deg = fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)
		explorer.el_deg = float(target["alt_deg"])
		explorer.fov_deg = 60.0
		explorer.update_camera(0.0)
		var picked: Dictionary = explorer.tap_at(root.get_visible_rect().size * 0.5)
		_check(str(picked.get("id", "")) == str(target["id"]), "Centre tap picks the %s under the finger" % str(target["kind"]))
	_check(seen.size() >= 3 and str(seen[0]) == str(moon["id"]), "Selection signal reports each picked object")
	# Spoken names (IV-D): default off loads nothing; on, a pick
	# starts its sentence and a fast re-pick replaces it.
	_check(explorer.voice_node() == null, "Voice preference off: picks create no voice node")
	state.voice_enabled = true
	var planet_dir: Vector3 = planet["dir"]
	explorer.az_deg = fposmod(rad_to_deg(atan2(planet_dir.x, -planet_dir.z)), 360.0)
	explorer.el_deg = float(planet["alt_deg"])
	explorer.fov_deg = 60.0
	explorer.update_camera(0.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	var voice_now = explorer.voice_node()
	_check(voice_now != null and str(voice_now.wanted_key()) == "planet." + str(planet.get("name_key", planet.get("body_key", ""))), "Voice on: a planet pick requests its spoken name")
	voice_now.finish_pending()
	_check(int(voice_now.get("_started")) >= 1, "Voice on: the loaded name of the pick is spoken")
	_check(str(voice_now.get("_last_key")) == "planet." + str(planet.get("name_key", planet.get("body_key", ""))), "Spoken key follows the planet mapping")
	var moon_dir: Vector3 = moon["dir"]
	explorer.az_deg = fposmod(rad_to_deg(atan2(moon_dir.x, -moon_dir.z)), 360.0)
	explorer.el_deg = float(moon["alt_deg"])
	explorer.update_camera(0.0)
	var started_before_moon: int = int(voice_now.get("_started"))
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	voice_now.finish_pending()
	_check(int(voice_now.get("_started")) == started_before_moon + 1 and str(voice_now.get("_last_key")) == "moon", "Fast re-pick replaces the sentence (no pile-up)")
	# Review P2 #2: deselecting (or a pick with the voice off) cancels
	# a sentence that is still loading -- it never speaks afterwards.
	voice_now._cache.clear()
	voice_now._cache_order.clear()
	var started_before_clear: int = int(voice_now.get("_started"))
	explorer._clear_selection()  # no tap cycling: the tap picks the Moon again
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	var moon_waiting: bool = str(voice_now.wanted_key()) == "moon"
	explorer._clear_selection()
	voice_now.finish_pending()
	var cleared_silent: bool = voice_now.wanted_key() == "" and int(voice_now.get("_started")) == started_before_clear
	voice_now._cache.clear()
	voice_now._cache_order.clear()
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	state.voice_enabled = false
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	voice_now.finish_pending()
	_check(moon_waiting and cleared_silent and voice_now.wanted_key() == "" and int(voice_now.get("_started")) == started_before_clear,
		"Deselecting or picking with the voice off cancels a sentence still loading")
	state.voice_enabled = voice_before
	explorer._stop_voice()
	# Step 2 part B: the Czech spoken names stay silent unless the
	# effective language is Czech, whatever the saved preference says;
	# switching stops a sentence, switching back restores it.
	state.voice_enabled = true
	explorer._play_voice_for({"kind": "moon"})
	voice_now.finish_pending()
	var started_before_en: int = int(voice_now.get("_started"))
	_world.set_language("en")
	await process_frame
	_check(not explorer.voice_enabled() and state.voice_enabled and str(voice_now.playing_key()) == "" and str(voice_now.wanted_key()) == "" and not voice_now.is_playing(), "English effective language silences the voice and stops the sentence, preference untouched")
	_world.set_language("cs")
	await process_frame
	_check(explorer.voice_enabled(), "Czech effective language restores the voice")
	explorer._play_voice_for({"kind": "moon"})
	voice_now.finish_pending()
	_check(int(voice_now.get("_started")) == started_before_en + 1, "The voice plays again after switching back to Czech")
	state.voice_enabled = voice_before
	explorer._stop_voice()
	# Live selection (P2 #8): the pick tracks its object as JD flows.
	var star_dir2: Vector3 = star["dir"]
	explorer.az_deg = fposmod(rad_to_deg(atan2(star_dir2.x, -star_dir2.z)), 360.0)
	explorer.el_deg = float(star["alt_deg"])
	explorer.update_camera(0.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	var star_dir_before: Vector3 = explorer.selected["dir"]
	state.set_custom_datetime(2025, 1, 16, 21, 20, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	explorer._selected_refresh_msec = 0
	explorer.refresh_selection_dir()
	_check(str(explorer.selected.get("id", "")) == str(star["id"]) and rad_to_deg(star_dir_before.angle_to(explorer.selected["dir"] as Vector3)) > 1.0, "Live selection tracks the star as time flows")
	var ring_now: Dictionary = explorer.selection_ring()
	var expected_center: Vector2 = explorer._to_logical_point(view.view.camera.unproject_position(explorer._eye + (explorer.selected["dir"] as Vector3).normalized() * 100.0))
	_check(not ring_now.is_empty() and (ring_now["center"] as Vector2).distance_to(expected_center) < 1.5, "Selection ring centre is the exact inverse projection")
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	explorer._selected_refresh_msec = 0
	explorer.refresh_selection_dir()
	var star_containing := ""
	for entry in sky_objects:
		var c_found: Dictionary = entry
		if str(c_found.get("kind", "")) == "constellation" and float(c_found.get("radius_deg", 0.0)) > 0.0 and rad_to_deg((star["dir"] as Vector3).angle_to(c_found["dir"] as Vector3)) <= float(c_found["radius_deg"]):
			star_containing = str(c_found.get("body_key", ""))
			break
	if star_containing.is_empty():
		_check(state.constellation_selected == "" and explorer._highlighted == "", "Point picks away from constellations hide the highlight")
	else:
		_check(explorer._highlighted == star_containing and state.constellation_selected == "", "Star inside a constellation keeps only the gentle highlight")
	var empty_found := false
	for az_step in 12:
		if empty_found:
			break
		# Above-horizon taps only: below the horizon a tap now
		# sends the balloon to the landscape instead of clearing.
		for el_value in [5.0, 25.0, 50.0, 75.0, 90.0]:
			explorer.az_deg = float(az_step * 30)
			explorer.el_deg = el_value
			explorer.fov_deg = 25.0
			explorer.update_camera(0.0)
			if explorer.tap_at(root.get_visible_rect().size * 0.5).is_empty():
				empty_found = true
				break
	_check(empty_found and explorer.selected.is_empty(), "Tap on empty sky clears the selection")
	_check(bool(cleared[0]), "Cleared signal fires when the selection empties")
	# Live selection clears itself when the object is gone (day).
	explorer.az_deg = fposmod(rad_to_deg(atan2(star_dir2.x, -star_dir2.z)), 360.0)
	explorer.el_deg = float(star["alt_deg"])
	explorer.fov_deg = 60.0
	explorer.update_camera(0.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	state.set_custom_datetime(2025, 1, 17, 9, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	explorer._selected_refresh_msec = 0
	explorer.refresh_selection_dir()
	_check(explorer.selected.is_empty(), "Live selection clears when the object sets into the day")
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	_check(state.constellation_selected == "", "Empty-sky tap also hides the constellation highlight")
	_check(_world._history.size() == history0 and _world._trains.size() == trains0, "Observing taps and drags build nothing (undo history and entities unchanged)")
	# Compass: the disc geometry, the north tap, the toggle icon.
	_check(SkyExplorer.compass_point(0.0, 0.0, Vector2(100, 100), 50.0).y < 100.0, "Compass: north is up when looking north (-Z)")
	_check(SkyExplorer.compass_point(90.0, 90.0, Vector2(100, 100), 50.0).y < 100.0, "Compass: east is up when looking east (+X)")
	explorer.az_deg = 120.0
	explorer.el_deg = 30.0
	explorer.update_camera(0.0)
	var compass: Rect2 = explorer.compass_rect()
	var north_point := SkyExplorer.compass_point(0.0, 120.0, compass.get_center(), compass.size.x * 0.5)
	_touch_tap(43, north_point)
	for i in 80:
		explorer.update_camera(0.1)
	_check(absf(wrapf(explorer.az_deg + 180.0, 0.0, 360.0) - 180.0) < 1.0, "Tap on north glides the view onto the Polaris azimuth")
	# Variant B: no compass-toggle slot under the disc - its
	# visibility stays with the sky preference (Obloha) alone.
	var compass_pref_before: bool = state.compass
	_check(not explorer._rects.has("compass_toggle"), "No compass toggle slot under the compass disc")
	_touch_tap(44, compass.get_center())
	_check(state.compass == compass_pref_before and absf(wrapf(explorer.az_deg + 180.0, 0.0, 360.0) - 180.0) < 1.0, "Compass disc tap glides north without toggling the compass preference")
	_touch_tap(46, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	_check(not explorer.active, "Return button leaves the observation mode")
	_check(view._focus == focus0 and is_equal_approx(view._distance, dist0) and is_equal_approx(view._yaw, yaw0), "Return restores focus, zoom distance and yaw")
	_check(int(_world._toolbar._tool) == tool0, "Return restores the active building tool")
	_check(_world._toolbar.visible and view._bird_button.visible, "Toolbar and view buttons are back after return")
	_check(not view._look_reset.visible, "Forward-look button stays hidden in the landscape after return")
	await process_frame
	_check(view._env_button.visible, "Environment button is back after the landscape return")
	_check(explorer.entry_shown(), "Entry star is back after returning")
	# VIII-C0: a pan finger held on the landscape camera when a second
	# finger taps the entry star stays tracked in ViewMode (its release
	# inside the planetarium is consumed by the explorer); the takeover
	# must drop it so the next touch starts from a clean gesture.
	_touch(30, true, Vector2(640, 380))
	_touch_tap(31, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view._touches.is_empty(), "Landscape entry drops the held pan finger from ViewMode")
	_touch(30, false, Vector2(640, 380))
	_touch_tap(32, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.LANDSCAPE and view._touches.is_empty(), "Landscape return leaves no stuck ViewMode finger")
	_touch(33, true, Vector2(640, 380))
	_check(view._touches.size() == 1 and view._touches.has(33), "First landscape touch after return is the only tracked finger")
	_touch(33, false, Vector2(640, 380))
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Entry star reopens the mode")
	_escape_key()
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.LANDSCAPE, "Escape returns from observing to the saved view")
	_check(state.constellation_lines_mode == "off" and state.constellation_art_mode == "off" and state.constellation_selected == "", "Leaving restores the constellation modes from before entry")
	# P2 #5: Android Back leaves observation instead of quitting.
	# Production setup (Main): auto_accept_quit stays false forever;
	# quit_on_go_back is off for good, Main decides what Back does.
	_world.get_tree().auto_accept_quit = false
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Re-entry for the Back-button check")
	_check(not _world.get_tree().quit_on_go_back, "quit_on_go_back is off while observing")
	_check(not _world.get_tree().auto_accept_quit, "auto_accept_quit stays false at entry (Main owns it)")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not explorer.active, "Android Back leaves observation instead of quitting")
	_check(not _world.get_tree().auto_accept_quit, "auto_accept_quit stays false after Back")
	_check(await BackChecks.bare_view_leaves(_world, _settle), "The next Back after observing goes to the map")
	# P2 #13: the classic sky ends the mode by itself; manual Day does not (Sun up).
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_tap(explorer.entry_rect().get_center())
	await process_frame
	state.sky_mode = "classic"
	_world._apply_sky_preference()
	explorer.refresh_entry()
	_check(not explorer.active, "Switching to the classic sky ends observation")
	state.sky_mode = "astronomical"
	_world._apply_sky_preference()
	sky.refresh(_world.world_state, 0.0, true)
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Re-entry for the manual-Day check")
	_world._set_day_phase("day")
	sky.refresh(_world.world_state, 0.0, true)
	explorer.refresh_entry()
	_check(explorer.active, "Manual Day keeps observation (the Sun is up there)")
	explorer.exit()
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	_check_input_clean(view, "after Sky Explorer checks")
	state.time_mode = time_before
	state.compass = compass_before
	state.names_enabled = names_before
	state.voice_enabled = voice_before
	_world._apply_sky_preference()
	_world._set_day_phase(phase_before)
	if auto_before:
		_world.set_day_auto(true, auto_minutes_before)
	if mode_before == ViewMode.MAP:
		_world.set_view_mode(ViewMode.MAP)
		await _settle()


## A tap on an observatory (observatory_visit.gd): the dome, the glide, the
## observation from above the tower and the way back, all by routed input.
## Leaves the world as it found it (map, no observatory).

func _observatory_entry_checks() -> void:
	var view = _world.view_mode
	var explorer = view._explorer
	var visit = _world.observatory_visit
	var state = _world.sky_state
	var Visit = _world.ObservatoryVisit
	var Action = Main.Toolbar.Action
	var weather_before: String = _world._weather
	var time_before: String = state.time_mode
	var auto_before: bool = _world._day_auto
	var auto_minutes_before: int = _world._day_auto_minutes
	var phase_before: String = str(_world._day_phase)
	var tool_before: int = _world._tool
	var camera_before: Vector2 = _world._camera.position
	var zoom_before: Vector2 = _world._camera.zoom
	# The same deterministic night as the explorer checks, new Moon.
	state.set_custom_datetime(2025, 1, 29, 21, 0, 0.0, 60)
	_world._apply_sky_preference()
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	view.set_mode(ViewMode.MAP)
	await _settle()
	_world._select_tool(Action.HAND)
	var first := _add_observatory(Vector2(420, 330))
	var second := _add_observatory(Vector2(640, 330))
	_world._camera.zoom = Vector2(1.5, 1.5)
	_world._camera.position = first.position - _world.get_viewport_rect().size / 3.0
	_world._camera.force_update_scroll()
	var map_camera: Vector2 = _world._camera.position
	var map_zoom: Vector2 = _world._camera.zoom

	# From the map: the dome first, then 3D, the glide and the sky.
	_tap(_map_point(first))
	_check(visit.state == Visit.OPENING and first.dome_wanted == 1.0 and not _world.in_3d(), "A Hand tap on the map starts opening that dome before any view change")
	_check(second.dome_wanted == 0.0, "Only the tapped observatory opens")
	await _until(func(): return explorer.active, 30.0)
	_check(explorer.active and explorer.approaching and explorer.from_observatory() and view.mode == ViewMode.LANDSCAPE, "The open dome leads into a glide in the landscape view")
	await process_frame
	_check(not view._sky_date_bar.snapshot().get("entry_visible", false) and not view._sky_date_bar._entry_visible, "No sky HUD shows during the glide")
	await _until(func(): return not explorer.approaching, 10.0)
	var eye: Vector3 = view.view.point(first.transform * first.Art.GROUND_CENTER) + Vector3.UP * Visit.EYE_HEIGHT
	_check(view.view.camera.global_position.is_equal_approx(eye), "The eye stands just above the tapped dome")
	_tower_budget_checks(view, first)
	_tower_range_checks(view, first)
	_check(_dome_holes(view, first) == 0, "The dome around the slit has no hole the inner glow could show through")
	var scans: int = explorer.balloon_height_scans
	# A landscape tap below the horizon flies no balloon from a tower.
	explorer.el_deg = -40.0
	await process_frame
	_tap(root.get_visible_rect().size * 0.5)
	for i in 3: await process_frame
	_check(explorer.active and not explorer._balloon_flying and explorer._balloon_ring_msec == 0 and view.view.camera.global_position.is_equal_approx(eye) and explorer.balloon_height_scans == scans, "A landscape tap neither flies nor draws a balloon ring")
	_escape_key()
	await process_frame
	_check(not explorer.active and not _world.in_3d() and _world._camera.position.is_equal_approx(map_camera) and _world._camera.zoom.is_equal_approx(map_zoom), "One Escape returns to the map with the same camera and zoom")
	_check(first.dome_wanted == 0.0 and visit.state == Visit.IDLE, "Returning shuts the dome")

	# A drag carries the tower; another tool does not open it.
	var home: Vector2 = first.position
	_mouse(MOUSE_BUTTON_LEFT, true, _map_point(first))
	var target := _map_point(first) + Vector2(0, 90)
	_motion(target, Vector2(0, 90))
	_mouse(MOUSE_BUTTON_LEFT, false, target)
	_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0 and not first.position.is_equal_approx(home), "Dragging carries the observatory and does not enter")
	first.position = home
	_world._select_tool(Action.TRACK)
	_tap(_map_point(first))
	_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0, "A tap with another tool does not open the dome")
	_world._select_tool(Action.HAND)
	_world._follow = second
	_tap(_map_point(first))
	_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0, "While following, the observatory does not react")
	_world._follow = null

	# Paused: the first tap only resumes, as everywhere.
	_world.set_simulation_paused(true)
	_tap(_map_point(first))
	_check(not _world.simulation_paused and visit.state == Visit.IDLE and first.dome_wanted == 0.0, "A paused tap only resumes")
	_tap(_map_point(first))
	_check(visit.state == Visit.OPENING, "The next tap opens the observatory")

	# Pending entry: Back, another press, Undo and removal all drop it.
	_check(not TestSupport.press_back(_world) and visit.state == Visit.IDLE and first.dome_wanted == 0.0 and not _world.in_3d(), "One Back drops the pending entry on the map")
	_tap(_map_point(first))
	_escape_key()
	_check(visit.state == Visit.IDLE and not _world.in_3d(), "One Escape drops the pending entry")
	_tap(_map_point(first))
	_tap(_map_point(first) + Vector2(0, 160))
	_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0, "Another press drops the pending entry")
	_tap(_map_point(first))
	_world._undo_last_track()
	_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0, "Undo drops the pending entry")

	# While 3D is being prepared (a changed world forces it).
	for way in ["Back", "tap", "mode"]:
		var extra := _add_observatory(Vector2(900, 520))
		_tap(_map_point(first))
		first.step(3.0)
		await _until(func(): return view.preparing, 5.0)
		_check(view.preparing and visit.state == Visit.PREPARING, "A changed world is prepared while the entry waits (%s)" % way)
		if way == "Back": TestSupport.press_back(_world)
		elif way == "tap": _tap(root.get_visible_rect().size * 0.5)
		else: view.set_mode(ViewMode.MAP)  # Only the request; the visit has to notice by itself.
		if way != "mode": _check(visit.state == Visit.IDLE and first.dome_wanted == 0.0, "%s during preparation cancels the entry" % way)
		await _until(func(): return not view.preparing, 60.0)
		for i in 10: await process_frame
		_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0, "The dome is shut after %s during preparation" % way)
		_check(not _world.in_3d() and not explorer.active, "The cancelled preparation stays on the map (%s)" % way)
		_remove_observatory(extra)

	# The press that cancels never starts a visit with its own release.
	for finger in ["mouse", "touch"]:
		for other in [first, second]:
			_press_on(finger, _map_point(first))
			_check(visit.state == Visit.OPENING, "A %s tap on the map starts the visit" % finger)
			_press_on(finger, _map_point(other))
			_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0 and second.dome_wanted == 0.0, "A second %s tap only cancels (%s tower)" % [finger, "same" if other == first else "other"])
			_press_on(finger, _map_point(other))
			_check(visit.state == Visit.OPENING and other.dome_wanted == 1.0, "The tap after that opens again (%s)" % finger)
			_escape_key()
	_press_on("touch", _map_point(first))
	_touch(1, true, _map_point(second))
	_touch(2, true, _map_point(first))
	_touch(1, false, _map_point(second))
	_touch(2, false, _map_point(first))
	_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0 and second.dome_wanted == 0.0, "Two fingers during the opening only cancel")
	var blocker := _add_observatory(Vector2(900, 520))
	_tap(_map_point(first))
	first.step(3.0)
	await _until(func(): return view.preparing, 5.0)
	_tap(_map_point(first))
	_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0, "A tap on the tower during preparation only cancels")
	await _until(func(): return not view.preparing, 60.0)
	_remove_observatory(blocker)
	await _settle()

	# The sky goes away while the dome opens, or while 3D is prepared.
	_tap(_map_point(first))
	_world._set_weather("fog")
	first.step(3.0)
	for i in 3: await process_frame
	_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0 and not view.preparing and not _world.in_3d(), "A sky lost during the opening shuts the dome without a view change")
	_world._set_weather(weather_before)
	blocker = _add_observatory(Vector2(900, 520))
	await process_frame
	_tap(_map_point(first))
	first.step(3.0)
	await _until(func(): return view.preparing, 5.0)
	_world._set_weather("fog")
	await _until(func(): return not view.preparing and visit.state == Visit.IDLE, 60.0)
	_check(not _world.in_3d() and not explorer.active and first.dome_wanted == 0.0, "A sky lost during preparation ends back on the map")
	_world._set_weather(weather_before)
	_remove_observatory(blocker)
	await _settle()

	# From 3D: the same camera comes back, by Android Back and by the button.
	view.set_mode(ViewMode.LANDSCAPE)
	await _until(func(): return not view.preparing and view.mode == ViewMode.LANDSCAPE, 60.0)
	view._focus = view.view.point(first.position)
	view._distance = 12.0
	view._yaw = 0.7
	view._snap = true
	await _settle()
	var pose: Transform3D = view.view.camera.global_transform
	var at: Vector2 = _tower_point(view, first)
	for way in ["Back", "button", "glide press"]:
		_tap(at)
		_check(visit.state == Visit.OPENING, "A Hand tap on the tower in 3D opens its dome (%s)" % way)
		first.step(3.0)
		await _until(func(): return explorer.active, 10.0)
		if way == "glide press":
			_check(explorer.approaching, "The glide is under way")
			_tap(root.get_visible_rect().size * 0.5)
		else:
			await _until(func(): return not explorer.approaching, 10.0)
			if way == "Back": TestSupport.press_back(_world)
			else: _tap(explorer._rects["back"].get_center())
		await process_frame
		_check(not explorer.active and view.mode == ViewMode.LANDSCAPE and view.view.camera.global_transform.is_equal_approx(pose), "Leaving returns to the same 3D camera (%s)" % way)
		_check(first.dome_wanted == 0.0 and visit.state == Visit.IDLE, "The dome shuts after leaving (%s)" % way)
		first.step(3.0)
	for finger in ["mouse", "touch"]:
		_press_on(finger, at)
		_press_on(finger, at)
		_check(visit.state == Visit.IDLE and first.dome_wanted == 0.0, "A second %s tap in 3D only cancels" % finger)
	# A static rebuild during the glide, then a press or Back.
	for way in ["mouse", "touch", "Back"]:
		_tap(at)
		first.step(3.0)
		await _until(func(): return explorer.active, 10.0)
		# Not awaited: the press lands while the rebuild runs.
		view._prepare(view.mode, view.subject_id)
		_check(view.preparing and explorer.approaching, "A rebuild runs during the glide (%s)" % way)
		if way == "Back": TestSupport.press_back(_world)
		else: _press_on(way, root.get_visible_rect().size * 0.5)
		_check(not explorer.active and visit.state == Visit.IDLE and first.dome_wanted == 0.0, "%s turns back during a rebuild" % way)
		await _until(func(): return not view.preparing, 60.0)
		for i in 3: await process_frame
		_check(view.mode == ViewMode.LANDSCAPE and view.view.camera.global_transform.is_equal_approx(pose), "The camera is back after the rebuild (%s)" % way)
		first.step(3.0)
	# Paused during the glide: the press only resumes.
	_tap(at)
	first.step(3.0)
	await _until(func(): return explorer.active, 10.0)
	_world.set_simulation_paused(true)
	_tap(root.get_visible_rect().size * 0.5)
	_check(not _world.simulation_paused and explorer.active and visit.state == Visit.INSIDE, "A paused press during the glide only resumes")
	_escape_key()
	await process_frame
	first.step(3.0)
	_mouse(MOUSE_BUTTON_LEFT, true, at)
	_motion(at + Vector2(60, 0), Vector2(60, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, at + Vector2(60, 0))
	_check(visit.state == Visit.IDLE, "Panning the 3D view from the tower does not enter")

	# A sky that cannot be observed: a third open, wait, shut; nothing else.
	view.set_mode(ViewMode.MAP)
	await _settle()
	_world._set_weather("fog")
	await process_frame
	_check(not AstronomicalSky.observable(_world.world_state, state), "A foggy night with no Moon cannot be observed")
	_tap(_map_point(first))
	_check(visit.state == Visit.REFUSED and is_equal_approx(first.dome_wanted, Visit.REFUSED_OPEN), "The dome opens only a third")
	await _until(func(): return visit.state == Visit.IDLE, 10.0)
	_check(first.dome_wanted == 0.0 and not _world.in_3d() and not explorer.active and not view.preparing, "The refusal shuts again and stays on the map")
	_world._set_weather(weather_before)
	await process_frame

	# The tower disappears during the observation: back to a valid view.
	_tap(_map_point(first))
	first.step(3.0)
	await _until(func(): return explorer.active and not explorer.approaching, 30.0)
	_remove_observatory(first)
	await process_frame
	await process_frame
	_check(not explorer.active and not _world.in_3d() and visit.state == Visit.IDLE, "A removed observatory ends the observation on the map")
	_tap(_map_point(second))
	_remove_observatory(second)
	await process_frame
	await process_frame
	_check(visit.state == Visit.IDLE and not _world.in_3d(), "A removed observatory drops its pending entry")

	view.set_mode(ViewMode.LANDSCAPE)
	await _until(func(): return not view.preparing and view.mode == ViewMode.LANDSCAPE, 60.0)
	_check(explorer.enter() and not explorer.from_observatory() and not explorer.approaching, "The star still enters by balloon")
	explorer.exit()
	view.set_mode(ViewMode.MAP)
	_world._select_tool(tool_before)
	_world._camera.position = camera_before
	_world._camera.zoom = zoom_before
	_world._camera.force_update_scroll()
	state.time_mode = time_before
	_world._apply_sky_preference()
	_world._set_day_phase(phase_before)
	if auto_before: _world.set_day_auto(true, auto_minutes_before)
	await _settle()


## Directions over the upper half-ball, outside the slit, in which nothing of
## the static dome stands between the outside and the inner shell.
func _dome_holes(view, feature: Node2D) -> int:
	var shell: MeshInstance3D = view.view.scenery._observatories[feature.get_instance_id()].shell
	var faces: PackedVector3Array = shell.transform * shell.mesh.get_faces()
	var holes := 0
	for azimuth in range(-85, 86, 10):
		for elevation in range(8, 178, 13):
			# Only the slit itself may be open, and it ends just short of the top.
			if absi(azimuth) < 22 and elevation < 86: continue
			var a := deg_to_rad(float(azimuth))
			var e := deg_to_rad(float(elevation))
			var direction := Vector3(sin(a), cos(a) * sin(e), cos(a) * cos(e))
			var covered := false
			for i in range(0, faces.size(), 3):
				if Geometry3D.segment_intersects_triangle(direction * 1.2, direction * 0.645, faces[i], faces[i + 1], faces[i + 2]) != null:
					covered = true
					break
			if not covered: holes += 1
	return holes


## Triangles one closed tower sends to the GPU from `distance`: everything drawn plus one shadow pass.
func _tower_triangles(view, feature: Node2D, season: String, distance: float) -> int:
	var world_view = view.view
	var lod_before: bool = world_view.model_lod_enabled
	world_view.model_lod_enabled = true
	var standing: Array = world_view.static_root.get_children()
	world_view.scenery.ObservatoryModel.build(world_view, feature, season)
	world_view.model_lod_enabled = lod_before
	var total := 0
	for top in world_view.static_root.get_children():
		if top in standing: continue
		var nodes: Array = top.find_children("*", "MeshInstance3D", true, false)
		if top is MeshInstance3D: nodes.append(top)
		for node: MeshInstance3D in nodes:
			if node.is_queued_for_deletion() or not node.is_visible_in_tree(): continue
			if distance < node.visibility_range_begin or (node.visibility_range_end > 0.0 and distance >= node.visibility_range_end): continue
			var passes := 1 if node.cast_shadow in [GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY] else 2
			total += node.mesh.get_faces().size() / 3 * passes
		top.free()
	return total


## Keeps the round tower affordable on a weak tablet (it once cost 40 cottages).
func _tower_budget_checks(view, feature: Node2D) -> void:
	for season in ["summer", "winter"]:
		var near := _tower_triangles(view, feature, season, 9.0)
		var far := _tower_triangles(view, feature, season, 60.0)
		_check(near > 500 and near <= 2400, "A closed %s observatory up close stays within its triangle budget (%d)" % [season, near])
		_check(far > 200 and far <= 900, "A closed %s observatory far away stays within its triangle budget (%d)" % [season, far])


## Visibility ranges count from the centre of the world bounds, so a near and a far mesh that replace each other need
## the same centre: otherwise both or neither show around the limit.
func _tower_range_checks(view, feature: Node2D) -> void:
	var world_view = view.view
	var lod_before: bool = world_view.model_lod_enabled
	world_view.model_lod_enabled = true
	for season in ["spring", "summer", "autumn", "winter"]:
		var standing: Array = world_view.static_root.get_children()
		var built: Dictionary = world_view.scenery.ObservatoryModel.build(world_view, feature, season)
		var pairs := 0
		var matched := true
		for far: MeshInstance3D in built.root.find_children("*", "MeshInstance3D", true, false):
			if far.visibility_range_begin <= 0.0: continue
			var partners := 0
			for near in far.get_parent().get_children():
				if near == far or not near is MeshInstance3D or near.visibility_range_end != far.visibility_range_begin: continue
				partners += 1
				var centers: Array[Vector3] = []
				for node: MeshInstance3D in [near, far]:
					var mesh_bounds: AABB = node.mesh.get_aabb()
					var bounds: AABB = node.custom_aabb if node.custom_aabb.has_volume() else mesh_bounds
					centers.append((node.global_transform * bounds).get_center())
					matched = matched and bounds.grow(0.0001).encloses(mesh_bounds)
				matched = matched and centers[0].is_equal_approx(centers[1]) and near.visibility_range_end_margin == far.visibility_range_begin_margin
			matched = matched and partners == 1
			pairs += 1
		_check(pairs > 0 and matched, "The near and far dome of a %s observatory switch at the same distance" % season)
		for top in world_view.static_root.get_children():
			if top not in standing: top.free()
	world_view.model_lod_enabled = lod_before


func _press_on(finger: String, at: Vector2) -> void:
	if finger == "mouse": _tap(at)
	else: _touch_tap(3, at)


func _add_observatory(at: Vector2) -> Node2D:
	var feature: Node2D = _world.Observatory.new()
	feature.world = _world
	feature.position = at
	_world.add_child(feature)
	_world._features.append(feature)
	return feature


func _remove_observatory(feature: Node2D) -> void:
	_world._features.erase(feature)
	feature.queue_free()


func _map_point(feature: Node2D) -> Vector2:
	return _world.get_viewport().get_canvas_transform() * feature.position


func _tower_point(view, feature: Node2D) -> Vector2:
	var at: Vector2 = view.view.camera.unproject_position(view.view.point(feature.transform * feature.Art.GROUND_CENTER) + Vector3.UP * 0.65)
	return at * view.container.size * view.container.scale / Vector2(view.viewport.size) + view.container.position


## Real frames until the condition holds or the time is up.
func _until(condition: Callable, seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < until:
		await process_frame


## Sky Explorer from the cab (IV-C): the observer rides at the
## locomotive eye, drags turn the heading, and the return button
## restores subject, look and FOV.

func _sky_explorer_cab_checks(view: ViewMode) -> void:
	var explorer = view._explorer
	var sky = view.view.astronomical_sky
	var state = _world.sky_state
	var phase_before: String = str(_world._day_phase)
	var time_before: String = state.time_mode
	var auto_before: bool = _world._day_auto
	var auto_minutes_before: int = _world._day_auto_minutes
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._apply_sky_preference()
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 180:
		await process_frame
		if sky.explorer_available() and _world._day_phase == "night":
			break
	view.reset_look()
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Entry star shows in the cab at night")
	var subject0: int = view.subject_id
	var fov0: float = view.view.camera.fov
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view.mode == ViewMode.CAB, "Entry star opens observing from the cab")
	_check(state.constellation_lines_mode == "all" and state.constellation_art_mode == "selected", "Cab entry stages the same constellation defaults")
	explorer.update_camera(0.0)
	var vehicle = view.current_vehicle()
	var frame: Transform3D = view.view.pose_frame(vehicle)
	_check(is_equal_approx(view.view.camera.position.x, frame.origin.x) and is_equal_approx(view.view.camera.position.z, frame.origin.z) and is_equal_approx(view.view.camera.position.y, explorer._balloon_height), "Cab entry puts the balloon above the subject (no ride-along eye)")
	_check(is_equal_approx(view.view.camera.near, ViewMode.LANDSCAPE_NEAR), "Balloon eye uses the one landscape near plane")
	var az0: float = explorer.az_deg
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 400))
	_motion(Vector2(760, 400), Vector2(120, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(760, 400))
	await process_frame
	_check(absf(wrapf(explorer.az_deg - az0 + 180.0, 0.0, 360.0) - 180.0) > 5.0, "Cab drag turns the observation heading")
	_touch_tap(47, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0 and is_equal_approx(view._look_yaw, 0.0), "Cab return restores subject and look")
	_check(state.constellation_lines_mode == "off" and state.constellation_art_mode == "off", "Cab return restores constellation modes")
	_check(is_equal_approx(view.view.camera.fov, fov0), "Cab return restores the camera FOV")
	# VIII-C0 bug 1: explorer entry hides the whole HUD row, but only
	# set_mode re-shows the forward-look button; the plain planetarium
	# return (mode restored directly) must bring it back too.
	await process_frame
	_check(view._look_reset.visible and view._look_reset.is_visible_in_tree(), "Forward-look button is back after the cab return")
	_check(view._chase_button.visible and view._turn_button.visible and view._slower_button.visible and view._faster_button.visible and view._auto_button.visible and view._bird_button.visible and view._cab_button.visible and view._env_button.visible and view._cab_picker.visible and _world._toolbar.visible, "Cab HUD row, picker and toolbar are back after the cab return")
	view._look_yaw = 0.5
	_touch_tap(5, view._look_reset.get_global_rect().get_center())
	await process_frame
	_check(is_equal_approx(view._look_yaw, 0.0), "Forward-look button works after the cab return")
	# Sky Date bar in the cab: the entry never shows outside the
	# Planetarium — the cab right column stays clean (Env + star)
	# and the vehicle row is never hidden for a card.
	var cab_bar = view._sky_date_bar
	for i in 60:
		await process_frame
		cab_bar.refresh_entry()
		if not cab_bar.entry_shown():
			break
	_check(not cab_bar.entry_shown() and cab_bar.entry_rect().size == Vector2.ZERO and view.mode == ViewMode.CAB, "Sky Date entry stays hidden in the cab at night")
	cab_bar.open()
	_check(not cab_bar.opened, "The Sky Date bar cannot open in the cab")
	_check(view._chase_button.visible and view._env_button.visible and view._cab_picker.visible, "Cab HUD row stays put (no card hiding)")
	# VIII-C0 bug 2: a finger held on the cab camera when a second finger
	# taps the entry star; the held finger's release inside the
	# planetarium never reaches ViewMode._gesture, so the stale entry
	# must not survive into the returned cab (it blocks the next touch
	# pressed with a different index: _gesture CAB branch).
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(0, true, Vector2(640, 380))
	_drag(0, Vector2(700, 380), Vector2(60, 0))
	_touch_tap(1, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view.mode == ViewMode.CAB, "Held cab finger plus entry tap opens observing")
	_check(view._touches.is_empty(), "Cab entry drops the held camera finger from ViewMode")
	_touch(0, false, Vector2(700, 380))
	_touch(2, true, Vector2(540, 360))
	_touch(3, true, Vector2(740, 360))
	_drag(3, Vector2(800, 360), Vector2(60, 0))
	_touch(3, false, Vector2(800, 360))
	_touch(2, false, Vector2(540, 360))
	_check(explorer._touches.is_empty(), "Planetarium pinch fingers release cleanly")
	_touch_tap(4, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0, "Held-finger return restores the cab subject")
	_check(view._touches.is_empty(), "No stuck ViewMode finger after the held-finger cab return")
	_check(view._look_reset.visible, "Forward-look button is back after the held-finger return")
	_check(is_equal_approx(view.view.camera.fov, fov0), "Held-finger return restores the camera FOV")
	var yaw_after_return: float = view._look_yaw
	_touch(7, true, Vector2(640, 380))
	_check(view._touches.size() == 1 and view._touches.has(7), "First cab touch after return is tracked under its own index")
	_drag(7, Vector2(760, 380), Vector2(120, 0))
	_touch(7, false, Vector2(760, 380))
	_check(absf(view._look_yaw - yaw_after_return) > 0.05, "First cab touch after return turns the view")
	# Same held-finger entry, but the way back goes through the telescope
	# (own _touches) and Android Back, one level at a time.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(8, true, Vector2(640, 380))
	_touch_tap(9, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view._touches.is_empty(), "Second held-finger entry drops the ViewMode finger (telescope leg)")
	_touch(8, false, Vector2(640, 380))
	_touch_tap(10, (explorer._rects["telescope"] as Rect2).get_center())
	await process_frame
	await process_frame
	var tel = explorer.telescope()
	_check(tel != null and tel.active, "Telescope opens over the held-finger session")
	_touch(11, true, Vector2(640, 360))
	_drag(11, Vector2(700, 360), Vector2(60, 0))
	_touch(11, false, Vector2(700, 360))
	_check(tel._touches.is_empty(), "Telescope finger releases cleanly")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(explorer.active and not tel.active, "Android Back leaves the telescope one level")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0, "Android Back returns from observing to the cab")
	_check(view._touches.is_empty() and view._look_reset.visible, "Clean cab state after telescope and Android Back return")
	_check(is_equal_approx(view.view.camera.fov, fov0), "Telescope leg restores the camera FOV")
	var yaw_after_back: float = view._look_yaw
	_touch(12, true, Vector2(640, 380))
	_drag(12, Vector2(760, 380), Vector2(120, 0))
	_touch(12, false, Vector2(760, 380))
	_check(absf(view._look_yaw - yaw_after_back) > 0.05, "Touch turns the cab view after the Android Back return")
	# Review (VIII-C0): the entry star must take only the release of the
	# finger that pressed it. Here the camera finger lifts FIRST and
	# outside the star while the star finger is still down: the foreign
	# release must neither cancel the entry press nor stick in ViewMode.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(20, true, Vector2(640, 380))
	_touch(21, true, explorer.entry_rect().get_center())
	_touch(20, false, Vector2(640, 380))
	_check(view._touches.is_empty(), "Foreign finger release reaches ViewMode and does not cancel the entry press")
	_touch(21, false, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Star finger release opens the planetarium after the foreign finger lifted")
	_check(view._touches.is_empty(), "No ViewMode finger survives the reverse-release entry")
	_touch_tap(22, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0 and view._look_reset.visible, "Reverse-release return restores the cab with its HUD")
	var yaw_after_reverse: float = view._look_yaw
	_touch(23, true, Vector2(640, 380))
	_drag(23, Vector2(760, 380), Vector2(120, 0))
	_touch(23, false, Vector2(760, 380))
	_check(absf(view._look_yaw - yaw_after_reverse) > 0.05, "Touch turns the cab after the reverse-release return")
	# The star finger itself releasing outside the star aborts the
	# entry without opening, and the held camera finger must then
	# release normally instead of sticking.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(24, true, Vector2(640, 380))
	_touch(25, true, explorer.entry_rect().get_center())
	_touch(25, false, Vector2(640, 380))
	await process_frame
	_check(not explorer.active, "Star finger released outside the star does not open the planetarium")
	_check(view._touches.has(24), "Camera finger stays tracked after the aborted entry")
	_touch(24, false, Vector2(640, 380))
	_check(view._touches.is_empty(), "Camera finger releases normally after the aborted entry")
	# A finger held down across the whole planetarium visit and the
	# Android Back return: its late drag and release are ignored.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(26, true, Vector2(640, 380))
	_touch_tap(27, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view._touches.is_empty(), "Held-across-Back entry drops the ViewMode finger")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB, "Android Back returns with the finger still down")
	var yaw_held: float = view._look_yaw
	_drag(26, Vector2(760, 380), Vector2(120, 0))
	_touch(26, false, Vector2(760, 380))
	_check(is_equal_approx(view._look_yaw, yaw_held) and view._touches.is_empty(), "Late drag and release of the held finger are ignored after the return")
	var yaw_after_held: float = view._look_yaw
	_touch(28, true, Vector2(640, 380))
	_drag(28, Vector2(760, 380), Vector2(120, 0))
	_touch(28, false, Vector2(760, 380))
	_check(absf(view._look_yaw - yaw_after_held) > 0.05, "Camera touch works after the held finger lifts")
	# Review round 2: a star press armed while a second finger hides the
	# star (Environment popover) must be forgotten; otherwise the next
	# press of the same index on the cab camera gets its release eaten
	# by the star and sticks in ViewMode.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(30, true, explorer.entry_rect().get_center())
	_touch_tap(31, view._env_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	explorer.refresh_entry()
	_check(view._env_open and not explorer.entry_shown(), "Environment popover hides the star during its press")
	_touch(30, false, explorer.entry_rect().get_center())
	_escape_key()
	await process_frame
	await process_frame
	explorer.refresh_entry()
	_check(not view._env_open and explorer.entry_shown(), "Star returns after the Environment popover closes")
	var yaw_after_hidden: float = view._look_yaw
	_touch(30, true, Vector2(640, 380))
	_drag(30, Vector2(760, 380), Vector2(120, 0))
	_touch(30, false, Vector2(760, 380))
	await process_frame
	_check(not explorer.active, "Camera touch after the hidden-star episode does not open the planetarium")
	_check(view._touches.is_empty(), "No stuck ViewMode finger after the hidden-star episode")
	_check(absf(view._look_yaw - yaw_after_hidden) > 0.05, "Camera touch turns the cab after the hidden-star episode")
	view.reset_look()
	var yaw_after_hidden2: float = view._look_yaw
	_touch(32, true, Vector2(640, 380))
	_drag(32, Vector2(760, 380), Vector2(120, 0))
	_touch(32, false, Vector2(760, 380))
	_check(absf(view._look_yaw - yaw_after_hidden2) > 0.05, "Next camera touch still turns after the hidden-star episode")
	# A canceled release of the star finger must not open the mode.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(33, true, explorer.entry_rect().get_center())
	_touch(33, false, explorer.entry_rect().get_center(), true)
	await process_frame
	_check(not explorer.active, "Canceled star release does not open the planetarium")
	_touch_tap(33, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Normal star tap still opens after the canceled release")
	_touch_tap(34, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0 and view._touches.is_empty(), "Clean cab return after the canceled-release leg")
	_check_input_clean(view, "after cab Sky Explorer checks")
	state.time_mode = time_before
	_world._apply_sky_preference()
	_world._set_day_phase(phase_before)
	if auto_before:
		_world.set_day_auto(true, auto_minutes_before)


## VIII-C1 camera ownership: the ViewMode snapshot/restore API driven
## directly (landscape and cab), the two remaining VIII-C0 entry-press
## edge cases, a mode/subject switch under the open explorer, a
## followed vehicle vanishing while observing, and repeated
## landscape/cab <-> observing <-> telescope round-trips. Runs on the
## S4 fixture after _sky_explorer_cab_checks (which restores the sky
## state, so the night is staged again here) and restores it at the
## end; the vanished-vehicle leg runs last because it frees the train.
func _camera_snapshot_explorer_checks(view: ViewMode) -> void:
	var explorer = view._explorer
	var sky = view.view.astronomical_sky
	var state = _world.sky_state
	var phase_before: String = str(_world._day_phase)
	var time_before: String = state.time_mode
	var auto_before: bool = _world._day_auto
	var auto_minutes_before: int = _world._day_auto_minutes
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._apply_sky_preference()
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 180:
		await process_frame
		if sky.explorer_available() and _world._day_phase == "night":
			break
	var subject0: int = _world._trains[0].cars[0].get_instance_id()
	var tool0: int = _world._toolbar.active_tool()
	# (P2-1) A same-frame re-entry must not leave Back without effect.
	_check(explorer.enter(), "Back-setting leg enters observing")
	explorer.exit()
	explorer.enter()
	explorer.exit()
	await process_frame
	await process_frame
	await process_frame
	_check(await BackChecks.bare_view_leaves(_world, _settle), "After a same-frame re-entry Back still goes to the map")
	# One Back or Escape is one level of the Planetarium, also without a frame between.
	var planetarium := func():
		if view.mode != ViewMode.CAB:
			view.set_mode(ViewMode.CAB, subject0)
			await _settle()
		explorer.refresh_entry()
		explorer.enter()
	await BackChecks.run_table(self, _world, [
		["planetarium", planetarium, "3d", ""],
		["planetarium with the date card", func(): await planetarium.call(); view._sky_date_bar.refresh_entry(); view._sky_date_bar.open(), "planetarium 3d", "3d"],
		["planetarium with the atlas", func(): await planetarium.call(); view._atlas_panel.open(), "planetarium 3d", "3d"],
		["telescope", func(): await planetarium.call(); explorer.open_telescope(), "planetarium 3d", "3d"],
	], _check)
	if view.mode != ViewMode.CAB:
		view.set_mode(ViewMode.CAB, subject0)
		await _settle()
	# (a) Landscape snapshot/restore, driven directly on ViewMode.
	view.set_mode(ViewMode.LANDSCAPE)
	await _settle()
	view._focus = Vector3(3, 0, -2)
	view._distance = 40.0
	view._yaw = 0.7
	view._look_yaw = 0.3
	view._look_pitch = -0.2
	view.view.camera.fov = 55.0
	_world._toolbar.set_tool(Main.Toolbar.Action.TRACK)
	var snap_land := view.capture_camera_snapshot()
	view._focus = Vector3(-9, 0, 9)
	view._distance = 90.0
	view._yaw = -1.2
	view._look_yaw = -0.9
	view._look_pitch = 0.6
	view.mode = ViewMode.CAB
	view.subject_id = 424242
	view.view.camera.fov = 70.0
	view.view.camera.near = 1.0
	view.view.camera.far = 400.0
	_world._toolbar.set_tool(Main.Toolbar.Action.HAND)
	view.restore_camera_snapshot(snap_land)
	_check(view.mode == ViewMode.LANDSCAPE and view.subject_id == int(snap_land["subject_id"]), "Landscape snapshot restores mode and subject")
	_check(view._focus == Vector3(3, 0, -2) and is_equal_approx(view._distance, 40.0) and is_equal_approx(view._yaw, 0.7), "Landscape snapshot restores focus, distance and yaw")
	_check(is_equal_approx(view._look_yaw, 0.3) and is_equal_approx(view._look_pitch, -0.2), "Landscape snapshot restores the look offsets")
	_check(is_equal_approx(view.view.camera.fov, 55.0), "Landscape snapshot restores the camera FOV")
	_check(is_equal_approx(view.view.camera.near, ViewMode.LANDSCAPE_NEAR) and is_equal_approx(view.view.camera.far, 250.0), "Landscape snapshot restore derives the canonical landscape near and far planes")
	_check(_world._toolbar.active_tool() == Main.Toolbar.Action.TRACK, "Landscape snapshot restores the active tool")
	_check(bool(snap_land["toolbar_visible"]), "Landscape snapshot carries the toolbar visibility")
	_world._toolbar.set_tool(tool0)
	# (f) Repeated landscape <-> observing round-trips.
	for trip in 2:
		for i in 60:
			await process_frame
			if explorer.entry_shown():
				break
		_check(explorer.entry_shown(), "Entry star shows for landscape round-trip %d" % trip)
		view._focus = Vector3(4, 0, -6)
		view._distance = 48.0
		view._yaw = 0.9
		view._look_yaw = 0.2
		view._look_pitch = 0.1
		view.view.camera.fov = 58.0
		_touch_tap(90 + trip * 2, explorer.entry_rect().get_center())
		await process_frame
		_check(explorer.active and view.mode == ViewMode.LANDSCAPE, "Landscape round-trip %d opens observing in the landscape" % trip)
		explorer.fov_deg = explorer.FOV_MIN_DEG
		explorer.update_camera(0.0)
		_touch_tap(91 + trip * 2, (explorer._rects["back"] as Rect2).get_center())
		await process_frame
		await process_frame
		_check(not explorer.active and view.mode == ViewMode.LANDSCAPE, "Landscape round-trip %d returns to the landscape" % trip)
		_check(view._focus == Vector3(4, 0, -6) and is_equal_approx(view._distance, 48.0) and is_equal_approx(view._yaw, 0.9), "Landscape round-trip %d preserves focus, distance and yaw" % trip)
		_check(is_equal_approx(view._look_yaw, 0.2) and is_equal_approx(view._look_pitch, 0.1), "Landscape round-trip %d preserves the look offsets" % trip)
		_check(is_equal_approx(view.view.camera.fov, 58.0), "Landscape round-trip %d preserves the camera FOV" % trip)
		_check(not view._look_reset.visible and view._env_button.visible and _world._toolbar.visible, "Landscape round-trip %d restores the landscape HUD" % trip)
		_check(view._touches.is_empty() and explorer._touches.is_empty(), "Landscape round-trip %d leaves no stuck finger" % trip)
	# (P3-1) set_mode(LANDSCAPE) over observing LANDSCAPE would skip
	# the rebuild below, so it must restore the snapshot synchronously.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	view._update_camera(0)
	var overview_pose: Transform3D = view.view.camera.global_transform
	var overview_fov: float = view.view.camera.fov
	_touch_tap(126, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view.mode == ViewMode.LANDSCAPE, "Observing opens in the landscape for the same-mode switch")
	explorer.fov_deg = explorer.FOV_MIN_DEG
	explorer.update_camera(0.0)
	view.set_mode(ViewMode.LANDSCAPE)
	_check(not explorer.active, "Same-mode switch ends observing synchronously")
	_check(absf(view.view.camera.fov - overview_fov) < 0.01, "Same-mode switch restores the FOV synchronously")
	_check(is_equal_approx(view.view.camera.near, ViewMode.LANDSCAPE_NEAR) and is_equal_approx(view.view.camera.far, 250.0), "Same-mode switch restores the landscape clip planes")
	_check(view.view.camera.position.distance_to(overview_pose.origin) < 0.05 and view.view.camera.position.distance_to(explorer._eye) > 1.0, "Same-mode switch puts the camera back at the landscape overview")
	_check(view._env_button.visible, "Same-mode switch shows the Environment button synchronously")
	await process_frame
	await process_frame
	_check_input_clean(view, "after the same-mode switch leg")
	# (a) Cab snapshot/restore, driven directly on ViewMode.
	view.set_mode(ViewMode.CAB, subject0)
	await _settle()
	view.reset_look()
	await process_frame
	view._focus = Vector3(5, 0, 6)
	view._distance = 33.0
	view._yaw = -0.4
	view._look_yaw = 0.45
	view._look_pitch = 0.25
	view.view.camera.fov = 62.0
	_world._toolbar.set_tool(Main.Toolbar.Action.TRAIN)
	var snap_cab := view.capture_camera_snapshot()
	view._focus = Vector3.ZERO
	view._distance = 80.0
	view._yaw = 2.0
	view._look_yaw = -0.8
	view._look_pitch = -0.5
	view._cab_angle_velocity = 3.0
	view._cab_pitch_velocity = -2.0
	view.mode = ViewMode.LANDSCAPE
	view.subject_id = 424242
	view.view.camera.fov = 75.0
	view.view.camera.near = 0.9
	view.view.camera.far = 500.0
	_world._toolbar.set_tool(Main.Toolbar.Action.HAND)
	view.restore_camera_snapshot(snap_cab)
	_check(view.mode == ViewMode.CAB and view.subject_id == subject0, "Cab snapshot restores mode and subject")
	_check(view._focus == Vector3(5, 0, 6) and is_equal_approx(view._distance, 33.0) and is_equal_approx(view._yaw, -0.4), "Cab snapshot restores focus, distance and yaw")
	_check(is_equal_approx(view._look_yaw, 0.45) and is_equal_approx(view._look_pitch, 0.25), "Cab snapshot restores the look offsets")
	_check(is_equal_approx(view.view.camera.fov, 62.0), "Cab snapshot restores the camera FOV")
	_check(is_equal_approx(view.view.camera.near, ViewMode.CAB_NEAR) and is_equal_approx(view.view.camera.far, 250.0), "Cab snapshot restore derives the canonical cab near and far planes")
	_check(is_equal_approx(view._cab_angle_velocity, 0.0) and is_equal_approx(view._cab_pitch_velocity, 0.0), "Cab snapshot restore snaps to the live vehicle with zeroed spring velocities")
	_check(_world._toolbar.active_tool() == Main.Toolbar.Action.TRAIN, "Cab snapshot restores the active tool")
	_check(bool(snap_cab["toolbar_visible"]), "Cab snapshot carries the toolbar visibility")
	_world._toolbar.set_tool(tool0)
	view.reset_look()
	await process_frame
	# (b) A canceled touch press on the entry star must not arm it.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Entry star shows for the canceled-press check")
	_touch(80, true, explorer.entry_rect().get_center(), true)
	await process_frame
	_check(not explorer.active and explorer._press_target == "" and explorer._entry_pointer == -2, "Canceled star press does not arm the entry star")
	_touch(80, false, explorer.entry_rect().get_center())
	await process_frame
	_check(not explorer.active, "Release after a canceled star press does not open observing")
	_check(view._touches.is_empty(), "Canceled-press episode leaves no ViewMode finger")
	_touch_tap(81, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Normal star tap opens observing after the canceled press")
	_touch_tap(82, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0, "Canceled-press leg returns to the cab")
	# (c) A second finger on the star must not hijack the pending press.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(83, true, explorer.entry_rect().get_center())
	_touch(84, true, explorer.entry_rect().get_center())
	_check(explorer._press_target == "entry" and explorer._entry_pointer == 83, "Second star finger does not hijack the pending entry press")
	_touch(84, false, explorer.entry_rect().get_center())
	await process_frame
	_check(not explorer.active, "Second finger release on the star does not open observing")
	_touch(83, false, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "First finger release on the star opens observing")
	_touch_tap(85, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0, "Double-press leg returns to the cab")
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(86, true, explorer.entry_rect().get_center())
	_touch(87, true, explorer.entry_rect().get_center())
	_touch(86, false, Vector2(640, 380))
	await process_frame
	_check(not explorer.active, "First finger released outside the star aborts the entry")
	_touch(87, false, explorer.entry_rect().get_center())
	await process_frame
	_check(not explorer.active, "Second finger release on the star does not open observing after the abort")
	_check(view._touches.is_empty() and explorer._entry_pointer == -2 and explorer._press_target == "", "Aborted double-press leaves the entry input clean")
	# (P2-2) An armed star press must not survive a cab-picker round
	# trip: opening the picker hides (and forgets) the star, so the
	# held finger's release after the picker closes opens nothing.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(122, true, explorer.entry_rect().get_center())
	_check(explorer._press_target == "entry" and explorer._entry_pointer == 122, "Stage: entry press armed before the picker round trip")
	_touch_tap(123, view._cab_picker._selector.get_global_rect().get_center())
	await process_frame
	await process_frame
	explorer.refresh_entry()
	_check(view._cab_picker.opened and not explorer.entry_shown(), "Cab picker opening hides the entry star")
	_touch_tap(123, Vector2(8, 220))
	await process_frame
	await process_frame
	explorer.refresh_entry()
	_check(not view._cab_picker.opened and explorer.entry_shown(), "Entry star returns after the cab picker closes")
	_touch(122, false, explorer.entry_rect().get_center())
	await process_frame
	_check(not explorer.active, "Star finger released after the picker round trip does not open observing")
	_check(view._touches.is_empty(), "Picker round trip leaves no ViewMode finger")
	_touch_tap(124, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Normal star tap opens cleanly after the picker round trip")
	_touch_tap(125, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0, "Picker round-trip leg returns to the cab")
	# (e) A mode/subject switch under the open explorer ends it cleanly.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	var fov_pre_switch: float = view.view.camera.fov
	_touch_tap(100, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view.mode == ViewMode.CAB, "Observing opens for the mode-switch leg")
	explorer.fov_deg = explorer.FOV_MIN_DEG
	explorer.update_camera(0.0)
	_check(absf(view.view.camera.fov - explorer.FOV_MIN_DEG) < 0.01, "Stage: pinch zoom narrows the camera FOV before the mode switch")
	view.set_mode(ViewMode.LANDSCAPE)
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.LANDSCAPE, "Mode switch to the landscape ends observing")
	_check(absf(view.view.camera.fov - fov_pre_switch) < 0.01, "Mode switch restores the FOV instead of the zoomed observing FOV")
	_check(not view._look_reset.visible and view._env_button.visible and _world._toolbar.visible, "Landscape HUD matches after the mode switch")
	_check_input_clean(view, "after the mode-switch-to-landscape leg")
	view.set_mode(ViewMode.CAB, subject0)
	await _settle()
	view.reset_look()
	var other_id := 0
	for pose in _world.world_state.read_vehicles():
		if pose.id != subject0:
			other_id = pose.id
			break
	_check(other_id != 0, "Stage: a second vehicle exists for the subject-switch leg")
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	fov_pre_switch = view.view.camera.fov
	_touch_tap(102, explorer.entry_rect().get_center())
	await process_frame
	explorer.fov_deg = explorer.FOV_MIN_DEG
	explorer.update_camera(0.0)
	view.set_mode(ViewMode.CAB, other_id)
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == other_id, "Subject switch ends observing on the new subject")
	_check(absf(view.view.camera.fov - fov_pre_switch) < 0.01, "Subject switch restores the FOV instead of the zoomed observing FOV")
	_check(view._look_reset.visible and _world._toolbar.visible, "Cab HUD matches after the subject switch")
	_check_input_clean(view, "after the subject-switch leg")
	view.set_mode(ViewMode.CAB, subject0)
	await _settle()
	view.reset_look()
	# (f) Repeated cab <-> observing round-trips, plain and via telescope.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	view._look_yaw = 0.35
	view._look_pitch = -0.15
	var fov_pre_trip: float = view.view.camera.fov
	_touch_tap(110, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view.mode == ViewMode.CAB, "Cab round-trip opens observing in the cab")
	explorer.fov_deg = explorer.FOV_MAX_DEG
	explorer.update_camera(0.0)
	_touch_tap(111, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0, "Cab round-trip returns to the cab subject")
	_check(is_equal_approx(view._look_yaw, 0.35) and is_equal_approx(view._look_pitch, -0.15), "Cab round-trip preserves the look offsets")
	_check(is_equal_approx(view.view.camera.fov, fov_pre_trip), "Cab round-trip preserves the camera FOV")
	_check(view._look_reset.visible and view._env_button.visible and _world._toolbar.visible, "Cab round-trip restores the cab HUD")
	_check(view._touches.is_empty() and explorer._touches.is_empty(), "Cab round-trip leaves no stuck finger")
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	view._look_yaw = -0.25
	view._look_pitch = 0.2
	fov_pre_trip = view.view.camera.fov
	_touch_tap(112, explorer.entry_rect().get_center())
	await process_frame
	_touch_tap(113, (explorer._rects["telescope"] as Rect2).get_center())
	await process_frame
	await process_frame
	var tel = explorer.telescope()
	_check(tel != null and tel.active, "Telescope opens on the cab round-trip leg")
	explorer.update_camera(0.0)
	explorer.handle_go_back()
	await process_frame
	_check(explorer.active and not tel.active, "Back closes the telescope and stays in observing")
	_check(not view._pill_backdrop.visible, "Pill capsule backdrop stays hidden back in observing")
	_touch_tap(115, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0, "Telescope round-trip returns to the cab subject")
	_check(view._pill_backdrop.visible, "Pill capsule backdrop is visible again after exiting Planetarium to 3D")
	_check(is_equal_approx(view._look_yaw, -0.25) and is_equal_approx(view._look_pitch, 0.2), "Telescope round-trip preserves the look offsets")
	_check(is_equal_approx(view.view.camera.fov, fov_pre_trip), "Telescope round-trip preserves the camera FOV")
	_check(view._look_reset.visible and view._env_button.visible and _world._toolbar.visible and view._touches.is_empty(), "Telescope round-trip restores the cab HUD with clean input")
	view.reset_look()
	# (d) The followed vehicle vanishes while observing.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	var fov_pre_removal: float = view.view.camera.fov
	_touch_tap(120, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0, "Observing opens in the cab for the removal leg")
	explorer.fov_deg = explorer.FOV_MIN_DEG
	explorer.update_camera(0.0)
	var train = _world._trains[0]
	_check(train.cars.size() > 0 and train.cars[0].get_instance_id() == subject0, "Stage: the followed vehicle is the fixture train")
	# Hold the world still so the balloon stay point is fixed:
	# after the free, the balloon must stay exactly where it rose
	# above the subject (it never followed it, and keeps its height).
	_world.set_simulation_paused(true)
	var last_eye: Vector3 = explorer._eye
	_world._trains.erase(train)
	train.queue_free()
	await process_frame
	await process_frame
	await process_frame
	explorer.update_camera(0.0)
	_check(view.current_vehicle() == null, "Followed vehicle is gone while observing")
	_check(explorer.active, "Observing stays open after the followed vehicle vanished")
	_check(is_equal_approx(explorer._eye.x, last_eye.x) and is_equal_approx(explorer._eye.z, last_eye.z), "Balloon X and Z stay fixed where the vehicle vanished")
	_check(is_equal_approx(explorer._eye.y, explorer._balloon_height), "Balloon keeps its float height where the vehicle vanished")
	_world.set_simulation_paused(false)
	explorer.exit()
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.LANDSCAPE, "Exit after the vehicle removal falls back to the landscape")
	_check(absf(view.view.camera.fov - fov_pre_removal) < 0.01, "Vehicle-removal exit restores the camera FOV")
	_check(_world._toolbar.visible and view._env_button.visible and not view._look_reset.visible, "Vehicle-removal exit restores the landscape toolbar and HUD")
	_check_input_clean(view, "after the removed-vehicle leg")
	if explorer.active:
		explorer.exit()
	_check_input_clean(view, "after the camera snapshot and explorer edge checks")
	_world._toolbar.set_tool(tool0)
	state.time_mode = time_before
	_world._apply_sky_preference()
	_world._set_day_phase(phase_before)
	if auto_before:
		_world.set_day_auto(true, auto_minutes_before)


## Telescope (IV-E2): lazy build, slot open, tracking by id, zoom
## limits into the stylized detail, parallactic orientation,
## Galilean moon sides, Saturn ring orientation, constant-pixel
## stars, the Sun iris block, horizon stop, a planet setting while
## its detail is open, pause and view-mode switch with the detail
## open, classic-sky exit and texture release on close.

func _await_planet_textures(telescope: SkyTelescope, body: String, rings := false) -> void:
	for i in 300:
		if telescope._planet_textures.has(body) and (not rings or telescope._ring_tex != null) \
				and telescope._asset_jobs.is_empty():
			return
		telescope.prepare_aim(0.0)
		await process_frame


func _telescope_checks() -> void:
	var view = _world.view_mode
	var explorer = view._explorer
	var sky = view.view.astronomical_sky
	var state = _world.sky_state
	var phase_before: String = str(_world._day_phase)
	var time_before: String = state.time_mode
	var auto_before: bool = _world._day_auto
	var auto_minutes_before: int = _world._day_auto_minutes
	var mode_before: int = view.mode
	if mode_before == ViewMode.MAP:
		_world.set_view_mode(ViewMode.LANDSCAPE)
		await _settle()
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._apply_sky_preference()
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 180:
		await process_frame
		if sky.explorer_available() and _world._day_phase == "night":
			break
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.telescope() == null, "Telescope node does not exist before first open (lazy)")
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Observing active for the telescope checks")
	_check(view._pill_backdrop != null and not view._pill_backdrop.visible, "Pill capsule backdrop hides on Planetarium entry")
	sky.refresh(_world.world_state, 0.0, true)
	var _mw_before: bool = sky.milky_way_layer != null and sky.milky_way_layer.visible
	var jupiter: Dictionary = {}
	var bright_star: Dictionary = {}
	var moon_desc: Dictionary = {}
	for entry in sky.visible_sky_objects(true, 3.0):
		var found: Dictionary = entry
		if str(found.get("kind", "")) == "planet" and str(found.get("body_key", "")) == "jupiter":
			jupiter = found
		elif str(found.get("kind", "")) == "star" and bright_star.is_empty() \
				and float(found.get("alt_deg", -90.0)) > 25.0 and float(found.get("alt_deg", -90.0)) < 55.0 \
				and float(found.get("az_deg", 0.0)) > 180.0 and float(found.get("az_deg", 0.0)) < 330.0:
			bright_star = found  # a western star that sets within hours
		elif str(found.get("kind", "")) == "moon" and moon_desc.is_empty():
			moon_desc = found
	_check(not jupiter.is_empty() and not bright_star.is_empty(), "Deterministic night offers Jupiter and a bright star (telescope stage)")
	if jupiter.is_empty():
		return
	_check(explorer.open_telescope("moon"), "Night telescope opens on the Moon")
	var moon_telescope: SkyTelescope = explorer.telescope()
	var moon_jobs := moon_telescope._asset_jobs.keys()
	await _await_planet_textures(moon_telescope, "moon")
	_check(moon_telescope.target_id == "moon" and not moon_jobs.is_empty()
			and moon_jobs.all(func(key: String) -> bool: return key not in SkyTelescope.SOLAR_UPLOAD_ORDER)
			and moon_telescope._asset_jobs.is_empty()
			and moon_telescope._solar_disc == null and moon_telescope._solar_tex == null,
		"A Moon-only night session never schedules solar work")
	if sky.moon_material != null:
		var moon_param: Texture2D = sky.moon_material.get_shader_parameter("surface_texture")
		_check(sky._moon_hires_texture != null and moon_param == sky._moon_hires_texture
			and moon_param.get_width() == 2048,
			"Moon shader and telescope share the on-demand compressed 2K map")
	else:
		_check(sky._moon_hires_on, "Moon hi-res swap armed (standard fallback keeps the baked phase texture)")
	_check(moon_telescope._planet_textures.keys() == ["moon"] and moon_telescope._ring_tex == null,
		"Moon-only telescope keeps only the compressed Moon texture")
	moon_telescope.close()
	var jdir: Vector3 = jupiter["dir"]
	explorer.az_deg = fposmod(rad_to_deg(atan2(jdir.x, -jdir.z)), 360.0)
	explorer.el_deg = float(jupiter["alt_deg"])
	explorer.update_camera(0.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	_check(str(explorer.selected.get("id", "")) == "planet:jupiter", "Centre tap picks Jupiter before the telescope")
	var fov_before: float = explorer.fov_deg
	_touch_tap(71, (explorer._rects["telescope"] as Rect2).get_center())
	await process_frame
	var tel = explorer.telescope()
	_check(tel != null and tel.active, "Telescope slot opens the telescope")
	_check(not view._pill_backdrop.visible, "Pill capsule backdrop stays hidden in the Telescope")
	_check(tel != null and tel.back_rect() == (explorer._rects["back"] as Rect2), "Telescope Back rect equals the Planetarium bottom-left Back rect")
	_check(tel != null and tel.first_open_msec >= 0, "First (cold) telescope open is measured")
	_check(tel != null and tel.target_id == "planet:jupiter", "Telescope locks onto the picked planet")
	_check(sky.sun_suppressed, "Sun disc suppressed while the telescope is up")
	_check(sky.planets_suppressed and sky.constellation_art_suppressed, "Stylized planet points and constellation art suppressed in the telescope")
	sky.refresh(_world.world_state, 0.0, true)
	_check(sky.planet_layer != null and not sky.planet_layer.visible and not sky.planet_layer.mesh_instance.visible, "Planet glow quads hidden in the telescope (no white blowout at tiny FOV)")
	var _tel_jupiter_seen := false
	for _entry in sky.visible_sky_objects(true, 3.0):
		var _ed: Dictionary = _entry
		if str(_ed.get("body_key")) == "jupiter":
			_tel_jupiter_seen = true
	_check(_tel_jupiter_seen, "Planet descriptors stay live for telescope discs while glow quads are suppressed")
	await _await_planet_textures(tel, "jupiter")
	_check(absf(sky.moon_angular_radius_rad() - AstronomicalSky.MOON_REAL_RADIUS_RAD) < 0.00001, "Telescope Moon shows its TRUE angular size (storybook style scale cancelled)")
	_check(absf(sky.moon_size_multiplier * AstronomicalSky.moon_style_scale(str(sky.state.moon_style)) - 1.0) < 0.00001, "Moon size multiplier cancels the style scale exactly")
	explorer.update_camera(0.0)
	_check(absf(explorer.el_deg - float(jupiter["alt_deg"])) < 0.6, "Telescope aims at the followed planet")
	_check(absf(explorer.fov_deg - tel.vfov_for_field(tel.field_deg)) < 0.01, "Camera FOV follows the true eyepiece field")
	# Real view must actually DRAW Jupiter + Galilean moons in the
	# SubViewport (regression: discs parented in the main tree
	# rendered for the wrong camera and the eyepiece stayed empty).
	_check(tel.get_viewport() == explorer._vm.viewport, "Telescope 3D nodes live inside the SubViewport world")
	_check(tel._planet_textures.get("jupiter") is CompressedTexture2D and tel._ring_tex == null,
		"Jupiter loads as a compressed texture without requesting Saturn's ring")
	tel._asset_failures[SkyTelescope.TEXTURE_PATHS["jupiter"]] = true
	_check(tel.detail_toggle_body().is_empty() and not tel.enter_detail("jupiter"),
		"A planet texture failure hides its detail toggle")
	tel._asset_failures.erase(SkyTelescope.TEXTURE_PATHS["jupiter"])
	var _jup_disc: MeshInstance3D = tel._discs["jupiter"]
	_check(_jup_disc.visible and _jup_disc.is_inside_tree(), "Jupiter true-size disc is shown in the real view")
	var _moons_shown := 0
	for _dot in tel._moon_dots:
		if (_dot as MeshInstance3D).visible:
			_moons_shown += 1
	_check(_moons_shown >= 3, "At least 3 Galilean moon points shown in the real view (%d)" % _moons_shown)
	# Constellation lines carry angular width: inside the eyepiece
	# one segment fills the field as a bar, so the telescope turns
	# them off (the preference itself is untouched). Dance: close,
	# turn lines on (layer materializes), reopen, refresh.
	var _lines_before := str(sky.state.constellation_lines_mode)
	tel.close()
	sky.set_constellation_lines_mode("all")
	sky.refresh(_world.world_state, 0.0, true)
	_check(sky.constellation_layer != null and sky.constellation_layer.lines_mode == "all", "Stage check: constellation layer exists with lines on before the telescope")
	explorer.open_telescope()
	sky.refresh(_world.world_state, 0.0, true)
	# Both modes suppressed => _update_constellations hides the
	# whole layer instead of re-moding it (lines_mode stays stale),
	# so the observable contract is: layer + line mesh not drawn.
	_check(sky.constellation_lines_suppressed and sky.constellation_layer != null and not sky.constellation_layer.visible, "Constellation lines forced off inside the telescope")
	_check(sky.constellation_layer.lines_instance == null or not sky.constellation_layer.lines_instance.visible, "Constellation line mesh hidden inside the telescope")
	sky.set_constellation_lines_mode(_lines_before)
	sky.refresh(_world.world_state, 0.0, true)
	await _await_planet_textures(tel, "jupiter")
	# Real-view screen offsets of the Galilean moons from Jupiter
	# (the projection the detail must reproduce).
	explorer.update_camera(0.0)
	var _jup_px: Vector2 = tel.screen_point((tel._discs["jupiter"] as Node3D).global_position)
	var _real_moon_px: Dictionary = {}
	var _eph_moons: Array = tel._eph_jup.get("moons", [])
	var _behind_ok := true
	for i in tel._moon_dots.size():
		var _md: MeshInstance3D = tel._moon_dots[i]
		if i < _eph_moons.size() and bool((_eph_moons[i] as Dictionary).get("behind_disc", false)) and _md.visible:
			_behind_ok = false
		if _md.visible:
			_real_moon_px[i] = tel.screen_point(_md.global_position) - _jup_px
	_check(_behind_ok, "Moons hidden behind Jupiter are not drawn in the real view")
	# Zoom to the real-view limit, then one more pinch into detail.
	tel.field_deg = tel.FIELD_MIN_DEG
	tel._zoom_by(0.9)
	_check(tel.detail_active and tel.detail_body == "jupiter", "Zoom past the real limit flows into the Jupiter detail")
	explorer.update_camera(0.0)
	_check(not sky.stars_suppressed, "The stylized detail keeps the sky's starfield as its backdrop")
	var _full_r: float = minf(explorer._size.x, explorer._size.y) * 0.4
	_check(absf(float(tel.eyepiece_geometry()["radius"]) - _full_r) < 0.5, "Detail keeps the full eyepiece circle after zooming to 0.4 deg (%.1f vs %.1f)" % [float(tel.eyepiece_geometry()["radius"]), _full_r])
	explorer.update_camera(0.0)
	var jd_now: float = sky.telescope_jd()
	var ds_jup: Dictionary = PlanetDisc.disc_state("jupiter", jd_now, float(state.latitude_deg), float(state.longitude_deg))
	var basis_now := SkyMath.j2000_to_world_basis(jd_now, float(state.latitude_deg), float(state.longitude_deg), true)
	var pole_world: Vector3 = (basis_now * (ds_jup["pole_dir_j2000"] as Vector3)).normalized()
	var expected_roll: float = tel.north_screen_angle_deg(jdir, pole_world)
	var got_roll: float = tel.detail_screen_angle_deg()
	_check(absf(wrapf(got_roll - expected_roll + 180.0, 0.0, 360.0) - 180.0) < 2.0, "Detail orientation follows celestial north (parallactic, +-2 deg)")
	# Each moon must sit in the detail in the same screen direction
	# as in the real view (sky east is LEFT when north is up).
	var _det_center: Vector2 = tel.screen_point(tel._detail_disc.global_position)
	var moon_side_ok := true
	var _moons_compared := 0
	var _worst_deg := 0.0
	for i in _real_moon_px:
		var _real_off: Vector2 = _real_moon_px[i]
		if _real_off.length() < 2.0:
			continue
		var _dm: MeshInstance3D = tel._detail_moons[i]
		if not _dm.visible:
			moon_side_ok = false
			continue
		var _det_off: Vector2 = tel.screen_point(_dm.global_position) - _det_center
		var _err := absf(rad_to_deg(_real_off.angle_to(_det_off)))
		_worst_deg = maxf(_worst_deg, _err)
		if _err > 5.0:
			moon_side_ok = false
		_moons_compared += 1
	_check(moon_side_ok and _moons_compared >= 2, "Galilean moons in detail lie where the real view shows them (%d compared, worst %.1f deg)" % [_moons_compared, _worst_deg])
	var _behind_detail_ok := true
	for i in mini(_eph_moons.size(), tel._detail_moons.size()):
		if bool((_eph_moons[i] as Dictionary).get("behind_disc", false)) and (tel._detail_moons[i] as MeshInstance3D).visible:
			_behind_detail_ok = false
	_check(_behind_detail_ok, "Moons hidden behind Jupiter are not drawn in the detail")
	# Tap off the disc returns to the real view.
	var geo: Dictionary = tel.eyepiece_geometry()
	tel._tap((geo["center"] as Vector2) + Vector2(float(geo["radius"]) * 0.92, 0.0))
	_check(not tel.detail_active, "Tap off the detail disc returns to the real view")
	# Saturn detail: rings aligned with the pole. Staged at 20:00,
	# when Saturn is still above the horizon (it sets by 21:30 --
	# see the setting-planet checks at the end of this function).
	state.set_custom_datetime(2025, 1, 16, 20, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	_check(tel.enter_detail("saturn"), "Saturn detail opens")
	await _await_planet_textures(tel, "saturn")
	_check(tel._planet_textures.has("saturn") and tel._ring_tex == null,
		"Saturn's disc loads first without loading the ring in the same frame")
	await _await_planet_textures(tel, "saturn", true)
	explorer.update_camera(0.0)
	var jd_sat: float = sky.telescope_jd()
	var ds_sat: Dictionary = PlanetDisc.disc_state("saturn", jd_sat, float(state.latitude_deg), float(state.longitude_deg))
	var basis_sat := SkyMath.j2000_to_world_basis(jd_sat, float(state.latitude_deg), float(state.longitude_deg), true)
	var pole_sat: Vector3 = (basis_sat * (ds_sat["pole_dir_j2000"] as Vector3)).normalized()
	var ring_z: Vector3 = (tel._detail_ring_far as Node3D).global_transform.basis.z.normalized()
	var ring_err := rad_to_deg(ring_z.angle_to(pole_sat))
	ring_err = minf(ring_err, rad_to_deg(ring_z.angle_to(-pole_sat)))
	var ring_local_z: Vector3 = (tel._detail_ring_far as Node3D).transform.basis.z.normalized()
	var cam_basis_now: Basis = explorer.basis_of(explorer.az_deg, explorer.el_deg)
	var local_expected: Vector3 = (cam_basis_now.inverse() * pole_sat).normalized()
	_check(ring_err < 3.0, "Saturn detail rings lie in the equatorial plane (normal along the pole; err %.2f deg ring_z=%s pole=%s local_z=%s local_exp=%s)" % [ring_err, str(ring_z), str(pole_sat), str(ring_local_z), str(local_expected)])
	_check((tel._detail_ring_far as MeshInstance3D).visible, "Saturn detail shows its rings")
	var _fit_ok := true
	var _fit_max := 0.0
	for _frac in [tel.DETAIL_FRAC_DEFAULT, 0.80]:
		tel.detail_frac = _frac
		explorer.update_camera(0.0)
		var _geo_s: Dictionary = tel.eyepiece_geometry()
		var _c_s: Vector2 = _geo_s["center"]
		var _r_s: float = _geo_s["radius"]
		var _max_px := 0.0
		for _ring in [tel._detail_ring_far, tel._detail_ring_near]:
			var _gt: Transform3D = (_ring as Node3D).global_transform
			var _sign := 1.0 if _ring == tel._detail_ring_far else -1.0
			for k in 25:
				var _a := PI * float(k) / 24.0 * _sign
				var _p := _gt * Vector3(cos(_a) * tel.RING_OUTER_RATIO, sin(_a) * tel.RING_OUTER_RATIO, 0.0)
				_max_px = maxf(_max_px, tel.screen_point(_p).distance_to(_c_s))
		_fit_max = maxf(_fit_max, _max_px / maxf(_r_s, 1.0))
		if _max_px > _r_s * 0.86 or _max_px < _r_s * 0.5:
			_fit_ok = false
	tel.detail_frac = tel.DETAIL_FRAC_DEFAULT
	_check(_fit_ok, "Saturn rings fit inside the eyepiece at the default and the max pinch (outer edge %.3f of the radius)" % _fit_max)
	tel.exit_detail()
	# Tracking follows the planet as JD flows.
	var az_before: float = explorer.az_deg
	state.set_custom_datetime(2025, 1, 16, 21, 40, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	explorer._selected_refresh_msec = 0
	explorer.update_camera(0.0)
	_check(absf(wrapf(explorer.az_deg - az_before + 180.0, 0.0, 360.0) - 180.0) > 0.3, "Telescope tracking follows Jupiter as time flows")
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	explorer.update_camera(0.0)
	# Standard (shader-free) fallback: opaque textured spheres turned
	# to the planet pole, never flat equirectangular squares.
	var _kind_before: String = str(sky.renderer_kind)
	sky.set_renderer_kind("standard")
	sky.refresh(_world.world_state, 0.0, true)
	explorer.update_camera(0.0)
	await _await_planet_textures(tel, "jupiter")
	explorer.update_camera(0.0)
	var _std_disc: MeshInstance3D = tel._discs["jupiter"]
	_check(_std_disc.mesh is SphereMesh and _std_disc.visible and _std_disc.material_override is StandardMaterial3D \
		and (_std_disc.material_override as StandardMaterial3D).albedo_texture != null, "Standard fallback draws Jupiter as a textured sphere, not a quad")
	_check(tel.enter_detail("jupiter"), "Standard fallback opens the Jupiter detail")
	explorer.update_camera(0.0)
	_check(tel._detail_disc.mesh is SphereMesh and tel._detail_disc.visible, "Standard detail disc is a sphere")
	var jupiter_tex: Texture2D = tel._planet_textures.get("jupiter")
	var switch_kind := "shader" if str(sky.renderer_kind) == "standard" else "standard"
	sky.set_renderer_kind(switch_kind)
	explorer.update_camera(0.0)
	var switched_material: Material = tel._detail_disc.material_override
	var switched_texture: Texture2D = null
	if switched_material is ShaderMaterial:
		switched_texture = switched_material.get_shader_parameter("albedo_texture")
	elif switched_material is StandardMaterial3D:
		switched_texture = switched_material.albedo_texture
	_check(tel.detail_active and tel._detail_disc.visible and jupiter_tex != null
			and switched_texture == jupiter_tex and switched_material == tel._disc_mats["jupiter"],
		"Switching the renderer with Jupiter detail open keeps the same uploaded texture")
	sky.set_renderer_kind("standard")
	explorer.update_camera(0.0)
	var _std_expected: float = tel.north_screen_angle_deg(jdir, pole_world)
	var _std_got: float = tel.detail_screen_angle_deg()
	_check(absf(wrapf(_std_got - _std_expected + 180.0, 0.0, 360.0) - 180.0) < 2.0, "Standard detail sphere pole follows the sky (+-2 deg)")
	state.set_custom_datetime(2025, 1, 16, 20, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	tel.enter_detail("saturn")
	await _await_planet_textures(tel, "saturn", true)
	explorer.update_camera(0.0)
	_check(tel._detail_disc.mesh is SphereMesh and (tel._detail_ring_far as MeshInstance3D).visible, "Standard Saturn detail: sphere with rings")
	tel.exit_detail()
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	# Entering the constant-pixel mode is a hard standard rebuild,
	# never throttled behind the 250 ms movement window.
	tel.close()
	sky.refresh(_world.world_state, 0.0, true)
	explorer.open_telescope()
	sky.refresh(_world.world_state, 0.016, false)
	_check(sky._std_px_mode_built, "Standard starfield rebuilds in pixel mode on the first telescope frame")
	# Shared ephemeris: forced refresh ticks at one JD reuse it.
	var _eph_before: int = tel.eph_computations
	for i in 5:
		tel._refresh_msec = 0
		explorer.update_camera(0.0)
	_check(tel.eph_computations == _eph_before, "Telescope refresh ticks at one instant reuse the shared ephemeris (%d -> %d)" % [_eph_before, tel.eph_computations])
	sky.set_renderer_kind(_kind_before)
	sky.refresh(_world.world_state, 0.0, true)
	explorer.update_camera(0.0)
	_check(str(tel.snapshot().get("renderer", "")) == _kind_before and (_kind_before != "shader" or not ((tel._discs["jupiter"] as MeshInstance3D).mesh is SphereMesh)), "Renderer switch back rebuilds the telescope for the shader path")
	# Back steps exactly one level (Android Back, Esc, back arrow).
	tel.enter_detail("jupiter")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(explorer.active and tel.active and not tel.detail_active, "Android Back in detail returns to the real view, not the landscape")
	tel.enter_detail("jupiter")
	var _esc := InputEventKey.new()
	_esc.keycode = KEY_ESCAPE
	_esc.physical_keycode = KEY_ESCAPE
	_esc.pressed = true
	root.push_input(_esc, true)
	_check(tel.active and not tel.detail_active, "Esc in detail returns to the real view")
	tel.enter_detail("jupiter")
	_touch_tap(73, tel.back_rect().get_center())
	await process_frame
	_check(tel.active and not tel.detail_active, "Back arrow in detail returns to the real view")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(explorer.active and not tel.active, "Android Back in the real view returns to observing")
	_check(not quit_on_go_back, "quit_on_go_back stays off while observing continues")
	# Every open starts at the default field and detail size.
	explorer.open_telescope()
	tel.field_deg = tel.FIELD_MIN_DEG
	tel.detail_frac = 0.8
	tel.close()
	explorer.open_telescope()
	_check(is_equal_approx(tel.field_deg, tel.FIELD_DEFAULT_DEG) and is_equal_approx(tel.detail_frac, tel.DETAIL_FRAC_DEFAULT), "Reopening resets the field and the detail size")
	explorer.update_camera(0.0)
	# Pointer cancel and cancelled releases trigger nothing.
	var _geo_c: Dictionary = tel.eyepiece_geometry()
	var _press := InputEventScreenTouch.new()
	_press.index = 9
	_press.pressed = true
	_press.position = _geo_c["center"]
	explorer.handle_input(_press)
	_check(tel._touches.size() == 1 and tel._dragging, "Stage: a finger is down inside the eyepiece")
	explorer.cancel_pointer()
	_check(tel._touches.is_empty() and not tel._dragging and not tel._tap_possible, "SkyExplorer.cancel_pointer clears the telescope gesture too")
	var _rel := InputEventScreenTouch.new()
	_rel.index = 9
	_rel.position = _geo_c["center"]
	explorer.handle_input(_rel)
	_check(tel.active and not tel.detail_active, "A release after cancel_pointer does not tap (no detail on the centred planet)")
	var _bp := InputEventScreenTouch.new()
	_bp.index = 10
	_bp.pressed = true
	_bp.position = tel.back_rect().get_center()
	explorer.handle_input(_bp)
	var _br := InputEventScreenTouch.new()
	_br.index = 10
	_br.canceled = true
	_br.position = tel.back_rect().get_center()
	explorer.handle_input(_br)
	_check(tel.active and tel._touches.is_empty(), "A cancelled release on the back arrow does not leave the telescope")
	var _cp := InputEventScreenTouch.new()
	_cp.index = 11
	_cp.pressed = true
	_cp.position = _geo_c["center"]
	explorer.handle_input(_cp)
	var _cr := InputEventScreenTouch.new()
	_cr.index = 11
	_cr.canceled = true
	_cr.position = _geo_c["center"]
	explorer.handle_input(_cr)
	_check(not tel.detail_active, "A cancelled release on the centred planet does not open its detail")
	var _sel_before := str(explorer.selected.get("id", ""))
	var _target_before: String = tel.target_id
	var _outside: Vector2 = (_geo_c["center"] as Vector2) + Vector2(float(_geo_c["radius"]) * 1.15, 0.0)
	tel._tap(_outside)
	_check(not tel.detail_active and str(explorer.selected.get("id", "")) == _sel_before and tel.target_id == _target_before, "A tap outside the eyepiece circle picks nothing")
	# Constant-pixel stars: standard mesh quads at two FOVs project
	# to the same pixel size; the shader uniform follows the mode.
	var mesh_wide: ArrayMesh = sky.build_standard_mesh(basis_now, 180.0, 1.0, 6.5, 1.0, 1.0, 0.52, true, 1200.0, 60.0)
	var mesh_narrow: ArrayMesh = sky.build_standard_mesh(basis_now, 180.0, 1.0, 6.5, 1.0, 1.0, 0.52, true, 1200.0, 3.0)
	_check(mesh_wide != null and mesh_narrow != null and mesh_wide.get_surface_count() > 0, "Pixel-standard star meshes build at both FOVs")
	if mesh_wide != null and mesh_narrow != null and mesh_wide.get_surface_count() > 0:
		var vw: PackedVector3Array = mesh_wide.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var vn: PackedVector3Array = mesh_narrow.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var px_wide := (vw[1] - vw[0]).length() / 180.0 * (1.0 / tan(deg_to_rad(30.0))) * 600.0
		var px_narrow := (vn[1] - vn[0]).length() / 180.0 * (1.0 / tan(deg_to_rad(1.5))) * 600.0
		_check(absf(px_wide - px_narrow) / maxf(px_wide, 0.001) < 0.02, "Standard star quads keep constant pixel size across FOV (%.2f vs %.2f px)" % [px_wide, px_narrow])
	if sky.material != null:
		_check(is_equal_approx(float(sky.material.get_shader_parameter("pixel_mode")), 1.0), "Starfield shader runs in constant-pixel mode during the telescope")
	# Back arrow returns to observing, textures released, every
	# suppressed layer really drawn again.
	sky.set_constellation_lines_mode("all")
	sky.refresh(_world.world_state, 0.0, true)
	_touch_tap(72, tel.back_rect().get_center())
	await process_frame
	_check(not tel.active and explorer.active, "Back arrow returns to observing in the same direction")
	sky.refresh(_world.world_state, 0.0, true)
	_check(sky.planet_layer != null and sky.planet_layer.visible and sky.planet_layer.mesh_instance.visible, "Planet glow layer really shows again after the telescope")
	_check(sky.constellation_layer != null and sky.constellation_layer.visible and sky.constellation_layer.lines_instance != null and sky.constellation_layer.lines_instance.visible, "Constellation lines really show again after the telescope")
	_check((sky.milky_way_layer != null and sky.milky_way_layer.visible) == _mw_before, "Milky Way layer visibility restored after the telescope (before: %s)" % str(_mw_before))
	sky.set_constellation_lines_mode(_lines_before)
	sky.refresh(_world.world_state, 0.0, true)
	_check(not sky.sun_suppressed, "Sun suppression lifts on telescope close")
	_check(not sky.planets_suppressed and not sky.constellation_art_suppressed and not sky.constellation_lines_suppressed and not sky.milkyway_suppressed, "Planet/art/lines/Milky Way suppression lifts on telescope close")
	# Pleiades cone (J2000 RA 56.75, Dec +24.12): the bright catalog
	# alone must offer the cluster's bright members, and the lazy
	# faint catalog adds the mag 6.5-8 background (telescope cone).
	var _pleiades_dir := Vector3(cos(deg_to_rad(24.12)) * cos(deg_to_rad(56.75)), cos(deg_to_rad(24.12)) * sin(deg_to_rad(56.75)), sin(deg_to_rad(24.12))).normalized()
	var _pleiades_bright: int = sky.catalog.stars_in_cone(_pleiades_dir, 3.3, 8.0).size() if sky.catalog != null else 0
	_check(_pleiades_bright >= 6, "Pleiades cone holds at least 6 bright members (%d)" % _pleiades_bright)
	var _faint_cat = tel._faint_catalog
	_check(_faint_cat != null and _faint_cat.loaded, "Telescope faint catalog (hyg_faint_stars.bin) loaded lazily")
	var _pleiades_faint: int = _faint_cat.stars_in_cone(_pleiades_dir, 3.3, 8.0).size() if _faint_cat != null else 0
	_check(_pleiades_faint >= 10, "Pleiades cone holds at least 10 faint (mag 6.5-8) stars (%d)" % _pleiades_faint)
	# Telescope aimed at the Pleiades draws the faint cone.
	explorer._clear_selection()
	explorer.guide().clear_target()
	var _pl_world: Vector3 = (sky._last_basis * _pleiades_dir).normalized()
	_check(_pl_world.y > 0.3, "Stage: the Pleiades stand high on the test night")
	explorer.az_deg = fposmod(rad_to_deg(atan2(_pl_world.x, -_pl_world.z)), 360.0)
	explorer.el_deg = rad_to_deg(asin(clampf(_pl_world.y, -1.0, 1.0)))
	explorer.update_camera(0.0)
	explorer.open_telescope()
	tel.field_deg = 3.0
	tel._refresh(true)
	explorer.update_camera(0.0)
	var _fm: Mesh = tel._faint_instance.mesh
	var _fq := 0
	if _fm != null and _fm.get_surface_count() > 0:
		_fq = (_fm.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 4
	_check(_fq >= 10 and tel._faint_instance.visible, "Telescope on the Pleiades draws a non-empty faint-star mesh (%d stars)" % _fq)
	_check(tel._faint_descriptors.size() >= 10, "Pleiades faint stars are pickable in the telescope (%d)" % tel._faint_descriptors.size())
	print("TELCHK moons_compared=%d worst_deg=%.2f saturn_fit=%.3f pleiades_quads=%d pleiades_pickable=%d faint_main_stars=%.0f star_limit=%.2f mw_before=%s" % [
		_moons_compared, _worst_deg, _fit_max, _fq, tel._faint_descriptors.size(), float(tel.faint_main_stars), float(sky._star_mag_limit), str(_mw_before)])
	_check(sky.stars_suppressed and not sky.visible and tel.faint_main_stars >= 6, "Real view draws every star once: starfield hidden, the cone holds the bright members (%d)" % tel.faint_main_stars)
	var _body_r: float = float(sky._bodies_radius)
	var _fr: float = tel._faint_instance.global_transform.basis.x.length()
	_check(_fr > _body_r * 0.98 + 0.5 and _fr < _body_r, "Faint stars sit between the Moon and the star sphere (%.1f, Moon %.1f, sphere %.1f)" % [_fr, _body_r * 0.98, _body_r])
	var _ff: float = (tel._faint_instance.material_override as StandardMaterial3D).albedo_color.r
	_check(absf(_ff - clampf(float(sky._visibility) * float(sky._star_weather_att), 0.0, 1.0)) < 0.01, "Faint stars follow the live star visibility and weather (%.3f)" % _ff)
	if not tel._faint_descriptors.is_empty():
		var _faint0: Dictionary = tel._faint_descriptors[0]
		explorer.selected = tel._fresh_faint(_faint0)
		explorer._selected_refresh_msec = 0
		explorer.refresh_selection_dir()
		_check(str(explorer.selected.get("id", "")) == str(_faint0["id"]), "A selected faint star survives the explorer's selection refresh")
		explorer._clear_selection()
	# A fast drag past the cone margin rebuilds in the same frame,
	# even inside the refresh throttle; a small move waits for it.
	var _rb0: int = tel.faint_rebuilds
	tel._refresh_msec = Time.get_ticks_msec()
	explorer.el_deg -= 0.5
	explorer.update_camera(0.0)
	_check(tel.faint_rebuilds == _rb0, "A small drag inside the cone margin waits for the refresh tick")
	var _margin: float = tel.field_deg * 0.30 + 0.60
	tel._refresh_msec = Time.get_ticks_msec()
	explorer.el_deg -= _margin + 0.3
	explorer.update_camera(0.0)
	var _aim_now := SkyExplorer.basis_of(explorer.az_deg, explorer.el_deg) * Vector3.FORWARD
	_check(tel.faint_rebuilds == _rb0 + 1 and rad_to_deg(tel._faint_built_aim.angle_to(_aim_now)) < 0.01, "A drag past the cone margin rebuilds the star cone in the same frame")
	tel.close()
	# Low live limit (twilight, rain, fog): the brightest star the
	# explorer still shows must stay in the telescope.
	sky.refresh(_world.world_state, 0.0, true)
	sky._star_mag_limit = 0.5
	var _brightest: Dictionary = {}
	for _entry in sky.visible_sky_objects(true, 3.0):
		var _bd: Dictionary = _entry
		if str(_bd.get("kind", "")) == "star" and (_brightest.is_empty() or float(_bd["vmag"]) < float(_brightest["vmag"])):
			_brightest = _bd
	_check(not _brightest.is_empty(), "Stage: a bright star stays visible to the explorer at a 0.5 mag limit")
	if not _brightest.is_empty():
		var _bdir: Vector3 = _brightest["dir"]
		explorer.az_deg = fposmod(rad_to_deg(atan2(_bdir.x, -_bdir.z)), 360.0)
		explorer.el_deg = rad_to_deg(asin(clampf(_bdir.y, -1.0, 1.0)))
		explorer.update_camera(0.0)
		explorer.open_telescope()
		_check(tel._faint_instance.mesh != null and tel.faint_main_stars >= 1 and tel._faint_instance.visible, "At a low limit the telescope still shows the bright star the explorer shows (%s, %.2f mag)" % [str(_brightest.get("id", "")), float(_brightest["vmag"])])
		tel.close()
	sky.refresh(_world.world_state, 0.0, true)
	sky.refresh(_world.world_state, 0.0, true)
	_check(not sky.stars_suppressed and sky.visible, "The starfield shows again after the telescope closes")
	_check(is_equal_approx(explorer.fov_deg, fov_before), "Pre-telescope FOV restored on close")
	if sky.moon_material != null:
		var moon_back = sky.moon_material.get_shader_parameter("surface_texture")
		_check(moon_back != null and str((moon_back as Texture2D).resource_path).ends_with("moon_surface_512.png"), "Moon texture restored after the telescope")
	if sky.renderer_kind == "shader":
		_check((tel._disc_mats["jupiter"] as ShaderMaterial).get_shader_parameter("albedo_texture") == null, "Planet textures released on telescope close")
	# Sun block on a summer evening: scan for the twilight minute
	# where the Sun is still up AND the explorer stays available
	# (synchronous, so no frame runs the auto-exit meanwhile).
	var sun_stage_ok := false
	for minute in range(15 * 60 + 50, 17 * 60 + 10, 5):
		state.set_custom_datetime(2025, 1, 31, minute / 60, float(minute % 60), 0.0, 60)
		_world._refresh_day_light(true)
		sky.refresh(_world.world_state, 0.0, true)
		if sky.sun_dir.y > 0.0 and sky.explorer_available() and str(_world._day_phase) != "day":
			sun_stage_ok = true
			break
	_check(sun_stage_ok, "Stage check: a twilight minute with the Sun up and the explorer available")
	# Moon style A keeps the size multiplier unchanged, so nothing
	# but the suppression itself may hide the Sun (regression).
	var _style_before := str(state.moon_style)
	state.moon_style = "A"
	_world._apply_sky_preference()
	sky.refresh(_world.world_state, 0.0, true)
	_check(sky.sun_instance.visible, "Stage: the twilight Sun disc is drawn before the telescope (moon style A)")
	explorer._clear_selection()
	explorer.az_deg = fposmod(rad_to_deg(atan2(sky.sun_dir.x, -sky.sun_dir.z)), 360.0)
	explorer.el_deg = rad_to_deg(asin(clampf(sky.sun_dir.y, -1.0, 1.0)))
	explorer.update_camera(0.0)
	_check(explorer.open_telescope(), "Telescope reopens aimed at the Sun")
	_check(not sky.sun_instance.visible, "The Sun disc hides the moment the telescope opens (style A, no snap)")
	_check(tel._sun_blocked, "Eyepiece centre on the Sun closes the iris at once")
	for i in 3:
		sky.refresh(_world.world_state, 0.016, false)
	_check(not sky.sun_instance.visible, "The Sun disc stays hidden on regular sky frames in the telescope")
	var _sun_az: float = explorer.az_deg
	explorer.az_deg = wrapf(_sun_az + 30.0, 0.0, 360.0)
	explorer.update_camera(0.0)
	_check(not tel._sun_blocked, "The iris opens away from the Sun")
	tel._refresh_msec = Time.get_ticks_msec()
	explorer.az_deg = _sun_az
	explorer.update_camera(0.0)
	_check(tel._sun_blocked, "The iris closes on the very frame the aim reaches the Sun (no refresh tick)")
	tel.close()
	_check(sky.sun_instance.visible, "The Sun disc returns after the telescope closes")
	state.moon_style = _style_before
	_world._apply_sky_preference()
	# Between -2 and 0 degrees the sky still draws the Sun: block.
	var _low_aim := SkyMath.horizontal_to_world_dir(deg_to_rad(1.0), deg_to_rad(250.0))
	_check(tel.sun_blocks_aim(_low_aim, SkyMath.horizontal_to_world_dir(deg_to_rad(-1.0), deg_to_rad(250.0))), "A Sun 1 deg below the horizon (still drawn) closes the iris")
	_check(not tel.sun_blocks_aim(_low_aim, SkyMath.horizontal_to_world_dir(deg_to_rad(-3.0), deg_to_rad(250.0))), "A Sun 3 deg below the horizon (no longer drawn) does not")
	# Horizon stop: follow a bright star down to the horizon.
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	explorer.selected = bright_star.duplicate()
	explorer.open_telescope()
	tel._refresh(true)
	explorer.update_camera(0.0)
	var el_start: float = explorer.el_deg
	state.set_custom_datetime(2025, 1, 17, 3, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	explorer._selected_refresh_msec = 0
	for i in 8:
		tel.prepare_aim(0.5)
	_check(tel.active and explorer.el_deg >= 0.0 and explorer.el_deg < el_start, "Tracking stops at the horizon when the star sets (no error, landscape shows)")
	tel.close()
	# A planet that sets while its enlarged detail is open (Saturn,
	# 2025-01-16: alt ~+7 deg at 20:00, ~-7 deg at 21:30, lat/lon
	# defaults): sky time flows the same way the game flows it
	# (custom sky time + day-light refresh + sky refresh), and the
	# detail must hand back to the real telescope view on its own --
	# the child stays in the telescope and in the observation.
	for _kind in ["shader", "standard"]:
		sky.set_renderer_kind(_kind)
		state.set_custom_datetime(2025, 1, 16, 20, 0, 0.0, 60)
		_world._refresh_day_light(true)
		sky.refresh(_world.world_state, 0.0, true)
		explorer.open_telescope()
		tel._refresh(true)
		var _sat_up: Vector3 = tel._planet_dir("saturn")
		_check(_sat_up.y > 0.03, "Stage: Saturn is above the horizon before its detail (%s, alt %.1f deg)" % [_kind, rad_to_deg(asin(clampf(_sat_up.y, -1.0, 1.0)))])
		_check(tel.enter_detail("saturn") and tel.detail_active, "Saturn detail opens above the horizon (%s)" % _kind)
		await _await_planet_textures(tel, "saturn", true)
		explorer.update_camera(0.0)
		_check(tel._detail_root.visible and tel._detail_disc.visible, "Saturn detail disc is drawn above the horizon (%s)" % _kind)
		state.set_custom_datetime(2025, 1, 16, 21, 30, 0.0, 60)
		_world._refresh_day_light(true)
		sky.refresh(_world.world_state, 0.0, true)
		tel._refresh(true)
		explorer._selected_refresh_msec = 0
		explorer.update_camera(0.0)
		var _sat_down: Vector3 = tel._planet_dir("saturn")
		_check(_sat_down.y < -0.03, "Stage: Saturn has set by 21:30 (%s, alt %.1f deg)" % [_kind, rad_to_deg(asin(clampf(_sat_down.y, -1.0, 1.0)))])
		_check(not tel.detail_active and tel.active and explorer.active, "Detail of a setting planet returns to the real telescope view, telescope and observation stay up (%s)" % _kind)
		_check(not tel._detail_root.visible, "The setting planet's enlarged detail is no longer drawn (%s)" % _kind)
		tel.close()
	sky.set_renderer_kind(_kind_before)
	sky.refresh(_world.world_state, 0.0, true)
	# Classic sky ends telescope and observing together.
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	explorer.open_telescope()
	state.sky_mode = "classic"
	_world._apply_sky_preference()
	explorer.refresh_entry()
	_check(not explorer.active and not tel.active, "Classic sky ends the telescope and observing together")
	state.sky_mode = "astronomical"
	_world._apply_sky_preference()
	sky.refresh(_world.world_state, 0.0, true)
	# Pause and view-mode switch with the detail open: pausing holds
	# the tracked detail still (and resuming tracks again), leaving
	# 3D for the 2D map ends observing and telescope cleanly, and
	# returning to the 3D overhead reopens nothing on its own.
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 180:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Stage: entry star shows again for the pause and mode-switch checks")
	var _fov_pre_mode_switch: float = view.view.camera.fov
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Stage: observing reopened for the pause and mode-switch checks")
	explorer.open_telescope()
	tel._refresh(true)
	_check(tel.enter_detail("jupiter") and tel.detail_active, "Stage: Jupiter detail opens at 21:00")
	explorer.update_camera(0.0)
	var _az_pause: float = explorer.az_deg
	var _el_pause: float = explorer.el_deg
	_world.set_simulation_paused(true)
	_world.advance_day_clock(600.0)
	tel._refresh(true)
	explorer.update_camera(0.0)
	_check(tel.detail_active and absf(explorer.az_deg - _az_pause) < 0.01 and absf(explorer.el_deg - _el_pause) < 0.01, "Paused simulation holds the tracked detail still")
	_world.set_simulation_paused(false)
	state.set_custom_datetime(2025, 1, 16, 21, 40, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	explorer.update_camera(0.0)
	_check(tel.detail_active and absf(wrapf(explorer.az_deg - _az_pause + 180.0, 0.0, 360.0) - 180.0) > 0.3, "Resumed sky time tracks the planet in the detail again")
	view.set_mode(ViewMode.MAP)
	_check(not explorer.active and not tel.active and not tel.detail_active, "Switching to the 2D map ends observing and the telescope detail together")
	sky.refresh(_world.world_state, 0.0, true)
	_check(not sky.sun_suppressed, "The mode switch lifts the telescope Sun suppression")
	_world.set_view_mode(ViewMode.LANDSCAPE)
	await _settle()
	_check(not explorer.active and not tel.active, "Back in the 3D overhead nothing reopens on its own")
	# Regression: switching out of an open telescope through
	# ViewMode.set_mode ends the explorer with exit(false); the
	# eyepiece FOV (~2 deg) must not survive into the landscape.
	_check(absf(view.view.camera.fov - _fov_pre_mode_switch) < 0.01, "Camera FOV is restored after switching back from the map with the telescope detail open (camera %.2f deg, before %.2f)" % [view.view.camera.fov, _fov_pre_mode_switch])
	# Same switch out of plain observing (no telescope), pinch
	# zoomed to the limit: the narrowed FOV must not survive either.
	for i in 180:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Stage: entry star shows again for the observing-only FOV check")
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and not tel.active, "Stage: observing reopened without the telescope")
	explorer.fov_deg = explorer.FOV_MIN_DEG
	explorer.update_camera(0.0)
	_check(absf(view.view.camera.fov - explorer.FOV_MIN_DEG) < 0.01, "Stage: observing pinch zoom narrows the camera FOV")
	view.set_mode(ViewMode.MAP)
	_world.set_view_mode(ViewMode.LANDSCAPE)
	await _settle()
	_check(absf(view.view.camera.fov - _fov_pre_mode_switch) < 0.01, "Camera FOV is restored after switching back from the map with zoomed observing open (camera %.2f deg, before %.2f)" % [view.view.camera.fov, _fov_pre_mode_switch])
	_check_input_clean(view, "after telescope checks")
	state.time_mode = time_before
	_world._apply_sky_preference()
	_world._set_day_phase(phase_before)
	if auto_before:
		_world.set_day_auto(true, auto_minutes_before)
	if mode_before == ViewMode.MAP:
		_world.set_view_mode(ViewMode.MAP)
		await _settle()


## Regression: modal panels opened over 3D must own their input. ViewMode used
## to run its `_input` before the panels, so a click inside a panel started a
## camera gesture and the panel never saw the release; Escape left 3D instead
## of closing the panel, and a panel overlapping the cab picker opened it
## behind the panel.

func _day_clock_3d_checks(toolbar) -> void:
	_world.set_day_auto(true, 10)
	var before := _world._day_progress
	for i in 20:
		await process_frame
	_check(_world.in_3d() and _world._day_progress != before, "Automatic clock advances while 3D is showing")
	var view = _world.view_mode.view
	# Window pane images bake on worker threads from the 3D build:
	# wait (test-side only) for adoption so every window material
	# check below is deterministic; production never blocks on it.
	view._start_window_bake()
	for i in 900:
		view._poll_window_bake()
		if view._window_worker_bakes >= 21:
			break
		await process_frame
	_check(view._window_worker_bakes == 21, "Window pane images finish on worker threads (got %d/21)" % view._window_worker_bakes)
	# Revision fast path: re-syncing without a new sample applies nothing.
	view._sync_environment()
	var applies_before: int = view.env_applies
	for i in 30:
		view._sync_environment()
	_check(view.env_applies == applies_before, "Environment sync without a new sample revision applies nothing (%d extra)" % (view.env_applies - applies_before))
	# A full automatic day (20 min at 5 s steps, throttle bypassed):
	# the ring geometry never rebuilds (colors ride on uniforms; the
	# pre-rework threshold build measured 50 builds/day on PC).
	_world.set_day_auto(true, 20)
	_world.sky_state.time.day_date_offset = 0
	_world.sky_state.time.set_clock_progress(0.0)
	_world._day_progress = 0.0
	_world._refresh_day_light()
	var builds_before: int = view.horizon_builds
	var full_before: int = _world.full_environment_applies
	for i in 240:
		_world.advance_day_clock(5.0)
		view._env_last_apply_msec = 0
		view._sync_environment()
	_check(view.horizon_builds - builds_before <= 2, "Horizon ring geometry builds at most twice per automatic day (%d)" % (view.horizon_builds - builds_before))
	_check(_world.full_environment_applies == full_before, "Automatic day in 3D never runs the full environment apply (%d extra)" % (_world.full_environment_applies - full_before))
	_check(_world._light_dirty_2d, "Automatic transitions in 3D defer the 2D redraws behind the dirty flag")
	# Live Main twilight (review P2): stepping Main's automatic clock
	# through the evening drives the star sphere's SkyVisibility
	# outputs (single source for stars/planets/Milky Way) smoothly
	# from day to full night.
	var live_sky = view.astronomical_sky
	var live_ok := live_sky != null
	var live_prev := -1.0
	var live_first := -1.0
	var live_last := -1.0
	if live_ok:
		for progress_step in 16:
			var progress_value := 0.70 + float(progress_step) * 0.02
			_world.sky_state.time.set_clock_progress(progress_value)
			_world._day_progress = progress_value
			_world._refresh_day_light()
			live_sky.refresh(_world.world_state, 0.0, true)
			var star_value := float(live_sky._sky_vis.get("star_visibility", -1.0))
			if live_first < 0.0:
				live_first = star_value
			live_last = star_value
			if star_value < live_prev - 1e-9:
				live_ok = false
			live_prev = star_value
	# (The midnight ceiling here is the summer solstice minimum Sun
	# altitude modulated by whatever moon the game date carries, so
	# the assertion is deepening past civil twilight, not a hard 0.9.)
	_check(live_ok and live_last > live_first + 0.3 and live_last > 0.65,
		"Live Main automatic twilight deepens star visibility (%.2f -> %.2f)" % [live_first, live_last])
	# Etapa III automatic stages through Main (review 2): pin Main's
	# automatic clock to the scanned sunset instants (Sun 0 / -6 / -12 /
	# -18 deg on 2026-07-13) and read the star sphere's single
	# SkyVisibility evaluation: Venus-first at sunset, first bright
	# stars at civil end, clear constellations at nautical end
	# (~5.5 mag, ~0.82), full night at astronomical nightfall. Main's
	# time state is restored afterwards for the checks below.
	var StageSunMoon = preload("res://scripts/astronomy/sun_moon.gd")
	var StageSkyMath = preload("res://scripts/astronomy/sky_math.gd")
	var saved_mode := str(_world.sky_state.time_mode)
	var saved_progress: float = _world._day_progress
	var saved_auto := bool(_world.world_state.day_auto)
	var saved_custom := [_world.sky_state.custom_year, _world.sky_state.custom_month,
		_world.sky_state.custom_day, _world.sky_state.custom_hour,
		_world.sky_state.custom_minute, _world.sky_state.custom_second,
		_world.sky_state.utc_offset_minutes]
	var stage_vis: Array = []
	var stage_lim: Array = []
	var stage_mw: Array = []
	for target_alt in [0.0, -6.0, -12.0, -18.0]:
		var scan_jd := StageSkyMath.julian_date(2026, 7, 13, 15, 0, 0.0, 120)
		var found_jd := 0.0
		for scan_step in 400:
			if float(StageSunMoon.sun_state(scan_jd, 49.0, 16.0)["alt_deg"]) <= target_alt:
				found_jd = scan_jd
				break
			scan_jd += 3.0 / 1440.0
		if found_jd > 0.0 and live_sky != null:
			var cal: Dictionary = StageSkyMath.calendar_from_julian_date(found_jd + 120.0 / 1440.0)
			_world.sky_state.set_custom_datetime(int(cal["year"]), int(cal["month"]), int(cal["day"]), int(cal["hour"]), int(cal["minute"]), 0.0, 120)
			_world.set_day_auto(true)
			_world._refresh_day_light(true)
			live_sky.refresh(_world.world_state, 0.0, true)
			stage_vis.append(float(live_sky._sky_vis.get("star_visibility", -1.0)))
			stage_lim.append(float(live_sky._sky_vis.get("star_mag_limit", -99.0)))
			stage_mw.append(float(live_sky._sky_vis.get("milky_way_visibility", -1.0)))
		else:
			stage_vis.append(-1.0)
			stage_lim.append(-99.0)
			stage_mw.append(-1.0)
	_check(stage_vis.size() == 4 and stage_vis[0] < 0.10 and stage_vis[1] > 0.25 and stage_vis[1] < 0.50
		and stage_vis[2] > 0.65 and stage_vis[2] < 0.92 and stage_vis[3] > 0.85
		and stage_lim[1] > 2.2 and stage_lim[1] < 3.3 and stage_lim[2] > 4.8 and stage_lim[2] < 6.0 and stage_lim[3] > 6.2
		and stage_mw[3] > 0.85,
		"Live Main automatic stages 0/-6/-12/-18 deg deepen stars and Milky Way (vis %s, limit %s, MW %s)" % [str(stage_vis), str(stage_lim), str(stage_mw)])
	_world.sky_state.set_custom_datetime(int(saved_custom[0]), int(saved_custom[1]), int(saved_custom[2]), int(saved_custom[3]), int(saved_custom[4]), float(saved_custom[5]), int(saved_custom[6]))
	_world.sky_state.time_mode = saved_mode
	_world._day_progress = saved_progress
	_world.set_day_auto(saved_auto)
	_world._refresh_day_light(true)
	if live_sky != null:
		live_sky.refresh(_world.world_state, 0.0, true)
	# A manual player choice still takes the full apply (and clears the deferral).
	_world._set_day_phase("evening")
	_check(_world.full_environment_applies == full_before + 1 and not _world._light_dirty_2d, "Manual phase choice in 3D runs one full apply")
	_world.set_day_auto(true, 20)
	var revision_before: int = _world.world_state.day_light_revision
	_world.advance_day_clock(300.0)
	_check(_world.world_state.day_light_revision > revision_before, "Automatic progress bumps the sample revision on real light change")
	_world._refresh_day_light()
	var revision_settled: int = _world.world_state.day_light_revision
	_world._refresh_day_light()
	_check(_world.world_state.day_light_revision == revision_settled, "Re-sampling the same instant keeps the sample revision")
	# Shadow restyle gating: color flow alone never restyles the masks;
	# only a set switch or a quantized strength step does. Both mask
	# sets are built with the view (review P2), so refresh() is a pure
	# restyle even on a switch — no _built=false cheat needed.
	var was_painted: bool = view.painted_shadows
	view.painted_shadows = true
	# Force a non-empty scene with both mask sets built (review P2): the
	# checks below must never skip silently when no masks were built.
	_world.world_state.landscape_cells[Vector2i(18, 12)] = "forest"
	_world.world_state.landscape_cells[Vector2i(19, 12)] = "forest"
	_world.world_state.landscape_cells[Vector2i(18, 13)] = "forest"
	_world._select_tool(Main.Toolbar.Action.COTTAGE)
	_world._begin_feature(Vector2(100, 180))
	_world._finish_feature()
	_world.world_state.notify_edited()
	await view.rebuild(_world.world_state)
	for i in 900:
		if not view.ground_shadows_deferred and not view.ground_shadows.pending:
			break
		await process_frame
	var gs_built = view.ground_shadows
	if not (gs_built._built_high and gs_built._built_low and not gs_built.nodes.is_empty()):
		await gs_built.build(view)
	_check(gs_built._built_high and gs_built._built_low and not gs_built.nodes.is_empty(), "Both painted shadow mask sets are built for the counter checks")
	var has_high_set := false
	var has_low_set := false
	for node in gs_built.nodes:
		has_high_set = has_high_set or not bool(node.get_meta("shadow_dusk"))
		has_low_set = has_low_set or bool(node.get_meta("shadow_dusk"))
	_check(has_high_set and has_low_set, "Both shadow mask sets have tiles (%d nodes)" % gs_built.nodes.size())
	gs_built.refresh(view)
	_world._set_day_phase("day")
	view._env_last_apply_msec = 0
	view._sync_environment()
	var refreshes_before: int = view.env_shadow_refreshes
	for i in 10:
		_world.advance_day_clock(6.0)
		view._env_last_apply_msec = 0
		view._sync_environment()
	_check(view.env_shadow_refreshes == refreshes_before, "Manual day flow without strength change never restyles shadows (%d extra)" % (view.env_shadow_refreshes - refreshes_before))
	_world._set_day_phase("evening")
	view._env_last_apply_msec = 0
	view._sync_environment()
	_check(view.env_shadow_refreshes > refreshes_before, "Switching to the low shadow set restyles the masks once")
	# Real automatic day against the built masks (review P2): switches
	# restyle visibility only — no tile is created or rasterized again,
	# and steady restyles write no uniform twice.
	var gs = view.ground_shadows
	# A pure set switch (only shadow_low flips in the sample) may change
	# tile visibility and nothing else: no tile creation, rasterization,
	# texture upload or shader-parameter write (review P2). The fixture
	# left 3D shadows off, which would hide both sets at once, so the
	# switch checks run with shadows enabled and restore after.
	var pure_shadows_before: bool = view.shadows_enabled
	view.shadows_enabled = true
	_world._set_day_phase("day")
	view._env_last_apply_msec = 0
	view._sync_environment()
	gs.refresh(view)
	var pure_counters := [gs.tiles_created, gs.rasterizations, gs.texture_uploads, gs.material_writes]
	var pure_visible := {}
	for node in gs.nodes:
		pure_visible[node.get_instance_id()] = node.visible
	var pure_sample: Dictionary = _world.world_state.day_light_sample.duplicate()
	pure_sample["shadow_low"] = true
	_world.world_state.day_light_sample = pure_sample
	gs.refresh(view)
	_check([gs.tiles_created, gs.rasterizations, gs.texture_uploads, gs.material_writes] == pure_counters, "Switching the built shadow set writes no tile, raster, upload or uniform (%s -> %s)" % [pure_counters, [gs.tiles_created, gs.rasterizations, gs.texture_uploads, gs.material_writes]])
	var pure_flipped: bool = not gs.nodes.is_empty()
	for node in gs.nodes:
		pure_flipped = pure_flipped and node.visible != bool(pure_visible[node.get_instance_id()])
	_world.world_state.day_light_sample = _world.world_state.day_light_sample.duplicate()
	_world.world_state.day_light_sample["shadow_low"] = false
	gs.refresh(view)
	var pure_restored := true
	for node in gs.nodes:
		pure_restored = pure_restored and node.visible == pure_visible[node.get_instance_id()]
	_check(pure_flipped and pure_restored, "Switching the shadow set changes only tile visibility")
	_world.set_day_auto(true, 10)
	var gs_switches_before: int = gs.shadow_set_switches
	var gs_tiles_before: int = gs.tiles_created
	var gs_raster_before: int = gs.rasterizations
	var gs_uploads_before: int = gs.texture_uploads
	var gs_writes_before: int = gs.material_writes
	for i in 200:
		_world.advance_day_clock(3.0)
		view._env_last_apply_msec = 0
		view._sync_environment()
	_check(gs.shadow_set_switches - gs_switches_before <= 2, "Real automatic day switches shadow sets at most twice (%d)" % (gs.shadow_set_switches - gs_switches_before))
	_check(gs.tiles_created == gs_tiles_before, "Shadow set switches create no tiles over a real day (%d extra)" % (gs.tiles_created - gs_tiles_before))
	_check(gs.rasterizations == gs_raster_before, "Shadow set switches rasterize nothing over a real day (%d extra)" % (gs.rasterizations - gs_raster_before))
	_check(gs.texture_uploads == gs_uploads_before, "Shadow set switches upload no textures over a real day (%d extra)" % (gs.texture_uploads - gs_uploads_before))
	# Strength follows the sample in 0.02 quanta across the whole day
	# (about 17 writes per node observed), so the bound is per strength
	# step, not per restyle; duplicate writes stay impossible via metas.
	_check(gs.material_writes - gs_writes_before <= 40 * maxi(gs.nodes.size(), 1), "Real-day shadow restyles stay bounded (%d writes for %d nodes)" % [gs.material_writes - gs_writes_before, gs.nodes.size()])
	view.shadows_enabled = pure_shadows_before
	gs.refresh(view)
	# Windows follow the sample lights_on, not the phase weight (review
	# P2): a morning sample with lamps already off keeps day glass.
	_world._set_day_phase("morning")
	_check(view._windows_intensity() > 0.9, "Manual morning windows start warm with lights on (got %.2f)" % view._windows_intensity())
	_world.world_state.day_light_sample = {"phase": "morning", "phase_blend": {"morning": 1.0}, "lights_on": false}
	view._sync_night_windows()
	_check(view._windows_intensity() == 0.0, "Morning windows go dark when the sample turns lights off (got %.2f)" % view._windows_intensity())
	if view._night_windows != null:
		_check(view._night_windows.material_override == view._window_day_material(), "Dark morning windows use the exact day glass material")
	_world.world_state.day_light_sample = {"phase": "night", "phase_blend": {"night": 1.0}, "lights_on": true}
	view._sync_night_windows()
	if view._night_windows != null:
		_check(view._night_windows.material_override == view._window_night_material(), "Night windows use the warm material at full intensity")
	# The DayLight sample's continuous window_warmth (II-C) scales the
	# Morning+Night weight; manual Evening keeps the legacy glass.
	_world.world_state.day_light_sample = {"phase": "morning", "phase_blend": {"morning": 1.0}, "lights_on": true, "window_warmth": 0.5}
	_check(is_equal_approx(view._windows_intensity(), 0.5), "Morning windows follow the sample window_warmth (got %.2f)" % view._windows_intensity())
	_world._set_day_phase("evening")
	_check(_world.world_state.day_light_sample.has("window_warmth") and view._windows_intensity() == 0.0, "Manual Evening keeps the legacy window glass despite lit lamps (got %.2f)" % view._windows_intensity())
	# Warm-window continuity (review P3 + polish): the exact legacy
	# day glass at zero (manual Day/Evening); every intermediate step
	# uses the one shaded warm material whose albedo crossfades from
	# the day colour to the dark night tint by warmth 0.5 while the
	# emission grows, so no step jumps or dips dark.
	_check(view._window_material_for(0.0) == view._window_day_material() and view._window_material_for(0.02) == view._window_day_material(), "Zero warm intensity keeps the exact day glass")
	_check(view._window_material_for(1.0) == view._window_night_material() and view._window_material_for(0.98) == view._window_night_material(), "Full warm intensity keeps the exact night amber")
	var warmth_steps_ok := true
	var warmth_prev_energy := 0.0
	var warmth_prev_lum := -1.0
	for step in range(1, 20):
		var t := float(step) / 20.0
		var blend: StandardMaterial3D = view._window_material_for(t)
		var lum := 0.2126 * blend.albedo_color.r + 0.7152 * blend.albedo_color.g + 0.0722 * blend.albedo_color.b
		var energy: float = blend.emission_energy_multiplier if blend.emission_enabled else 0.0
		var expected_albedo: Color = view._window_day_material().albedo_color * lerpf(1.18, 0.14, smoothstep(0.0, 0.5, t))
		warmth_steps_ok = warmth_steps_ok and blend.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and blend.emission_enabled \
			and blend.albedo_color.is_equal_approx(expected_albedo) \
			and is_equal_approx(energy, t) and energy >= warmth_prev_energy \
			and (warmth_prev_lum < 0.0 or lum <= warmth_prev_lum + 0.001)
		warmth_prev_energy = energy
		warmth_prev_lum = lum
	_check(warmth_steps_ok, "Intermediate warm windows crossfade albedo day to dark night tint by warmth 0.5 with emission growing in 1/20 steps")
	await _window_warmth_polish_checks(view)
	view.painted_shadows = was_painted
	_world._set_day_phase("day")
	_world.set_day_auto(false)
	# Deferred 2D redraws flush exactly once on the way back to the map.
	_world.set_day_auto(true, 20)
	_world.advance_day_clock(600.0)
	_check(_world._light_dirty_2d, "Automatic advance in 3D leaves the 2D redraws deferred")
	var full_at_leave: int = _world.full_environment_applies
	await _leave_to_map(toolbar)
	await process_frame
	await process_frame
	_check(not _world._light_dirty_2d and _world.full_environment_applies == full_at_leave + 1, "Returning to the 2D map flushes the deferred redraws with one full apply")
	var atmosphere = _world.get_children().filter(func(node): return node.get_script() == Main.Atmosphere)[0]
	var params: Dictionary = atmosphere.params()
	_check(float(params.get("lights", 0.0)) > 0.01, "2D lamp glow follows the flushed light state")
	# Restore the manual day the function found (the sky-panel checks
	# after this one run fine from the map, as they did before II-C).
	_world._set_day_phase("day")
	_world.set_day_auto(false)
	# 0.38.0 anchor (pixel-diff task): manual Day and Evening must apply
	# exactly the 0.38.0 environment and light constants through BOTH
	# paths (DayLight sample with soft daylight on, legacy branch with
	# it off), including the ground-light estimates the horizon ring
	# divides by. Evening ignores the soft toggle in both revs.
	_world._set_weather("clear")
	var anchor_cases := [
		["day", true, Color("c5d0df"), 0.49, Color("fff0db"), 0.27, Color("86b6e4"), Color("dcebf0"), Color(1.10, 1.14, 1.09), Color(1.69, 1.85, 1.43), -55.0],
		["day", false, Color("b9c9e6"), 0.41, Color("ffeccc"), 0.36, Color("86b6e4"), Color("dcebf0"), Color(1.15, 1.18, 1.08), Color(1.77, 1.92, 1.41), -55.0],
		["evening", true, Color("b6bfd7"), 0.32, Color("efbb94"), 0.28, Color("46598c"), Color("c99f9d"), Color(0.59, 0.48, 0.47), Color(0.80, 0.70, 0.59), -22.0],
		["evening", false, Color("b6bfd7"), 0.32, Color("efbb94"), 0.28, Color("46598c"), Color("c99f9d"), Color(0.59, 0.48, 0.47), Color(0.80, 0.70, 0.59), -22.0],
	]
	# Force one clean apply of the manual sample before the anchor: the
	# quantized env key ignores alpha, and an automatic sample's colors
	# carry alpha 2 (DayLight blends onto an alpha-1 base color), so a
	# hot-path skip could leave those alphas in the environment.
	view._environment_set = false
	view._env_last_key = []
	view._env_last_revision = -1
	view._env_pending_key = []
	view._sync_environment()
	for ac in anchor_cases:
		view.soft_daylight = bool(ac[1])
		_world._set_day_phase(ac[0])
		view._env_last_apply_msec = 0
		view._sync_environment()
		var env: Environment = view.environment
		var tag := "%s soft=%s" % [ac[0], ac[1]]
		_check(env.ambient_light_color == ac[2] and is_equal_approx(env.ambient_light_energy, ac[3]), "0.38.0 anchor %s ambient (%s/%.2f, got %s/%.2f)" % [tag, ac[2], ac[3], env.ambient_light_color, env.ambient_light_energy])
		_check(view.sun.light_color == ac[4] and is_equal_approx(view._sun_energy, ac[5]), "0.38.0 anchor %s sun (%s/%.2f, got %s/%.2f)" % [tag, ac[4], ac[5], view.sun.light_color, view._sun_energy])
		_check(is_equal_approx(view.sun.rotation_degrees.x, ac[10]), "0.38.0 anchor %s sun pitch (got %.1f)" % [tag, view.sun.rotation_degrees.x])
		_check(view._ground_lit == ac[8] and view._ground_far_lit == ac[9], "0.38.0 anchor %s ground light estimates (got %s/%s)" % [tag, view._ground_lit, view._ground_far_lit])
		_check(view._horizon_color == ac[7] and env.background_color == ac[7], "0.38.0 anchor %s horizon color (got %s)" % [tag, view._horizon_color])
		_check(view._sky_material.sky_top_color == ac[6] and view._sky_material.sky_horizon_color == ac[7], "0.38.0 anchor %s sky colors (got %s/%s)" % [tag, view._sky_material.sky_top_color, view._sky_material.sky_horizon_color])
	view.soft_daylight = true
	_world._set_day_phase("day")
	view._env_last_apply_msec = 0
	view._sync_environment()
	# Horizon gradient texture (review P2): the material never wraps the
	# gradient, a light change reuses the one image/texture through
	# update() (zero new allocations), and a far-light-only change still
	# rewrites the gradient (every input is in the cache key).
	_check(view._horizon_std_material != null and not view._horizon_std_material.texture_repeat, "Horizon gradient texture does not wrap (repeat disabled)")
	var hz_creates: int = view.horizon_texture_creates
	var hz_updates: int = view.horizon_texture_updates
	var hz_texture = view._horizon_std_material.albedo_texture
	_world._set_day_phase("evening")
	view._env_last_apply_msec = 0
	view._sync_environment()
	_check(view.horizon_texture_creates == hz_creates and view.horizon_texture_updates > hz_updates and view._horizon_std_material.albedo_texture == hz_texture, "Light change updates the horizon texture in place (%d creates, %d updates)" % [view.horizon_texture_creates, view.horizon_texture_updates])
	hz_updates = view.horizon_texture_updates
	var hz_far_before: Color = view._ground_far_lit
	view._ground_far_lit = hz_far_before * 0.9
	view._build_horizon()
	_check(view.horizon_texture_updates > hz_updates and view.horizon_texture_creates == hz_creates, "Far-light-only change rewrites the horizon gradient")
	view._ground_far_lit = hz_far_before
	_world._set_day_phase("day")
	view._env_last_apply_msec = 0
	view._sync_environment()


## Polish pass, warm windows: one shaded glass with growing warm
## emission across the whole 0..1 warmth range (full Night included),
## softer and less saturated than the legacy unshaded amber, with a
## mullion/gradient texture; the Day endpoint stays the exact 0.38.0
## glass. Representative brightness uses the EFFECTIVE albedo
## (albedo colour x sampled albedo-texture average, so the dark
## tint of the first polish iteration shows up here) at a fixed
## ambient weight plus effective emission x energy: the pane must
## never dip below half the day-glass brightness at any warmth
## (the low-warmth near-black regression) and never drop between
## adjacent sampled steps (0, 0.02, 0.05 .. 1).

func _window_warmth_polish_checks(view) -> void:
	var day_mat: StandardMaterial3D = view._window_material_for(0.0)
	_check(day_mat == view._window_day_material() and day_mat.albedo_color == Color("86b8c1") and not day_mat.emission_enabled and day_mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED, "Warmth 0 keeps the exact 0.38.0 day window glass")
	var tex_avg := func(tex) -> float:
		if tex == null:
			return 1.0
		var img: Image = tex.get_image()
		var sum := 0.0
		var n := 0
		for yy in range(0, img.get_height(), 4):
			for xx in range(0, img.get_width(), 4):
				var px := img.get_pixel(xx, yy)
				sum += 0.2126 * px.r + 0.7152 * px.g + 0.0722 * px.b
				n += 1
		return sum / float(maxi(n, 1))
	var continuous := true
	var same_mat := true
	var warm_ref: Material = null
	var prev_total := -1.0
	var day_total := -1.0
	var min_total := 1e9
	var monotonic_all := true
	var max_step := 0.0
	var samples: Array = [0.0, 0.02]
	for step in range(1, 21):
		samples.append(float(step) / 20.0)
	for idx in samples.size():
		var t: float = samples[idx]
		var mat: StandardMaterial3D = view._window_material_for(t)
		var total := (0.2126 * mat.albedo_color.r + 0.7152 * mat.albedo_color.g + 0.0722 * mat.albedo_color.b) * float(tex_avg.call(mat.albedo_texture)) * 0.35
		if mat.emission_enabled:
			total += (0.2126 * mat.emission.r + 0.7152 * mat.emission.g + 0.0722 * mat.emission.b) * float(tex_avg.call(mat.emission_texture)) * mat.emission_energy_multiplier
		if idx == 0:
			day_total = total
		min_total = minf(min_total, total)
		if prev_total >= 0.0:
			max_step = maxf(max_step, absf(total - prev_total))
			continuous = continuous and absf(total - prev_total) <= 0.09
			monotonic_all = monotonic_all and total >= prev_total - 0.001
		prev_total = total
		if t > 0.02:
			if warm_ref == null:
				warm_ref = mat
			same_mat = same_mat and mat == warm_ref
			continuous = continuous and mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and mat.emission_enabled and is_equal_approx(mat.emission_energy_multiplier, t)
	_check(continuous and monotonic_all, "Window warmth effective brightness never drops between adjacent samples (0, 0.02, 0.05..1) and stays continuous (max step %.3f)" % max_step)
	_check(min_total >= day_total * 0.5, "Window warmth never dips below half the day-glass brightness at any warmth (min %.3f vs day %.3f; low-warmth regression guard)" % [min_total, day_total])
	_check(same_mat and view._window_material_for(1.0) == view._window_night_material(), "Every warmth above 0.02 (full Night included) uses the one warm window material")
	# Per-texel first-step continuity (review P2 round 3): glass and
	# mullion brightness separately (not the texture average) must not
	# jump between warmth 0, 0.02, 0.05, 0.1, 0.2, and neither may dip
	# below half the day glass. The full-pattern texture previously
	# dropped the mullion to ~half day brightness in the first step.
	var texel_lum := func(mat, px, py) -> float:
		if mat.albedo_texture == null:
			return 1.0
		var img: Image = mat.albedo_texture.get_image()
		var p := img.get_pixel(px, py)
		return 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b
	var eff_of := func(mat, texel) -> float:
		var tot: float = (0.2126 * mat.albedo_color.r + 0.7152 * mat.albedo_color.g + 0.0722 * mat.albedo_color.b) * texel * 0.35
		if mat.emission_enabled:
			tot += (0.2126 * mat.emission.r + 0.7152 * mat.emission.g + 0.0722 * mat.emission.b) * texel * mat.emission_energy_multiplier
		return tot
	var glass_px := Vector2i(int(0.25 * 96), int(0.125 * 96))
	var mull_px := Vector2i(int((1.0 / 6.0) * 96), int(0.125 * 96))
	var prev_glass := -1.0
	var prev_mull := -1.0
	var day_glass := -1.0
	var jump_glass := 0.0
	var jump_mull := 0.0
	var min_glass := 1e9
	var min_mull := 1e9
	for t in [0.0, 0.02, 0.05, 0.1, 0.2]:
		var m: StandardMaterial3D = view._window_material_for(t)
		var eg := float(eff_of.call(m, float(texel_lum.call(m, glass_px.x, glass_px.y))))
		var em := float(eff_of.call(m, float(texel_lum.call(m, mull_px.x, mull_px.y))))
		if day_glass < 0.0:
			day_glass = eg
		if prev_glass >= 0.0:
			jump_glass = maxf(jump_glass, absf(eg - prev_glass))
			jump_mull = maxf(jump_mull, absf(em - prev_mull))
		prev_glass = eg
		prev_mull = em
		min_glass = minf(min_glass, eg)
		min_mull = minf(min_mull, em)
	_check(jump_glass <= 0.05 and jump_mull <= 0.05, "Window glass and mullion texels separately show no step over 0.05 between warmth 0, 0.02, 0.05, 0.1, 0.2 (glass %.3f mullion %.3f)" % [jump_glass, jump_mull])
	_check(min_glass >= day_glass * 0.5 and min_mull >= day_glass * 0.5, "Window glass and mullion texels never dip below half the day glass in the first warmth steps (min glass %.3f mullion %.3f vs day %.3f)" % [min_glass, min_mull, day_glass])
	# Worker-bake lifecycle (review P2 round 5): discarding the tasks
	# (3D close path) leaves none pending; a sweep BEFORE the worker
	# finishes falls back without crash and without main-thread pixel
	# baking (uploads only ever happen for adopted worker images, so
	# main uploads never exceed adopted images); after completion the
	# sweep there and back creates nothing new on either thread.
	view._discard_window_bake_tasks()
	_check(view._window_pending_tasks() == 0, "Discarding window bake tasks on 3D close leaves none pending (got %d)" % view._window_pending_tasks())
	view._start_window_bake()
	var pre_ok := true
	for step in range(0, 21):
		var pm: StandardMaterial3D = view._window_material_for(float(step) / 20.0)
		pre_ok = pre_ok and pm != null
	_check(pre_ok and view._window_main_bakes <= view._window_worker_bakes, "Pre-completion sweep falls back without crash and without main-thread pixel baking (main uploads %d, worker images %d)" % [view._window_main_bakes, view._window_worker_bakes])
	for i in 900:
		view._poll_window_bake()
		if view._window_worker_bakes >= 21:
			break
		await process_frame
	_check(view._window_worker_bakes == 21, "Window pane images all finish on worker threads after restart (got %d/21)" % view._window_worker_bakes)
	var refs_ok := true
	for step in range(0, 21):
		var mm: StandardMaterial3D = view._window_material_for(float(step) / 20.0)
		if step >= 1:
			refs_ok = refs_ok and mm.albedo_texture != null and mm.albedo_texture == mm.emission_texture
	_check(refs_ok, "Every warm step shares one pane texture for albedo and emission (worker-baked step images)")
	var main_after_first_sweep: int = view._window_main_bakes
	for step in range(20, -1, -1):
		view._window_material_for(float(step) / 20.0)
	_check(view._window_main_bakes == main_after_first_sweep and view._window_worker_bakes == 21, "Post-completion sweep there and back creates nothing new on either thread (main uploads %d, worker images %d)" % [view._window_main_bakes, view._window_worker_bakes])
	# Build-time exact texture (review P3 round 7), deterministic via
	# the hold switch: a fresh 3D build at warmth 0.05 and at full
	# Night synchronously bakes ONLY the current step, so through the
	# real `_sync_night_windows` path the batch carries the exact
	# step texture with the worker held back, and worker delivery
	# afterwards changes no texture reference and no brightness.
	# Stepping UP with the worker held reuses the lower finished
	# step (never higher) within the 0.05 continuity bound.
	var saved_sample = _world.world_state.day_light_sample
	for spec in [[0.05, 1, "morning"], [1.0, 20, "night"]]:
		var inten: float = spec[0]
		var step_i: int = spec[1]
		var phase_name: String = spec[2]
		view._discard_window_bake_tasks()
		view._window_hold_steps = []
		for hs in 21:
			view._window_hold_steps.append(hs)
		_world.world_state.day_light_sample = {"phase": phase_name, "phase_blend": {phase_name: 1.0}, "lights_on": true, "window_warmth": inten}
		view._build_window_batch()
		view._sync_night_windows()
		_world.world_state.day_light_sample = saved_sample
		var bmat: StandardMaterial3D = view._night_windows.material_override if view._night_windows != null else null
		var btex = bmat.albedo_texture if bmat != null else null
		var bg := float(eff_of.call(bmat, float(texel_lum.call(bmat, glass_px.x, glass_px.y)))) if bmat != null else -1.0
		var bm := float(eff_of.call(bmat, float(texel_lum.call(bmat, mull_px.x, mull_px.y)))) if bmat != null else -1.0
		_check(view._window_build_bakes == (1 if step_i == 1 else 2), "3D build synchronously bakes step 1 plus the current step only (build bakes %d at warmth %.2f)" % [view._window_build_bakes, inten])
		_check(bmat != null and btex != null and btex == view._window_texture_for_step(step_i), "Right after build at warmth %.2f the batch carries the exact step texture with the worker held back" % inten)
		view._window_hold_steps = []
		for i in 900:
			view._poll_window_bake()
			if view._window_worker_bakes >= 21:
				break
			await process_frame
		_world.world_state.day_light_sample = {"phase": phase_name, "phase_blend": {phase_name: 1.0}, "lights_on": true, "window_warmth": inten}
		view._sync_night_windows()
		_world.world_state.day_light_sample = saved_sample
		var amat: StandardMaterial3D = view._night_windows.material_override if view._night_windows != null else null
		var ag := float(eff_of.call(amat, float(texel_lum.call(amat, glass_px.x, glass_px.y)))) if amat != null else -1.0
		var am := float(eff_of.call(amat, float(texel_lum.call(amat, mull_px.x, mull_px.y)))) if amat != null else -1.0
		_check(amat != null and amat.albedo_texture == btex, "Worker delivery at warmth %.2f changes no texture reference" % inten)
		_check(absf(ag - bg) <= 0.001 and absf(am - bm) <= 0.001, "Worker delivery at warmth %.2f changes no glass or mullion brightness (glass %.3f->%.3f mullion %.3f->%.3f)" % [inten, bg, ag, bm, am])
	# Step up 0.05 -> 0.1 with the worker held: lower step stands in.
	view._discard_window_bake_tasks()
	view._window_hold_steps = []
	for hs in 21:
		view._window_hold_steps.append(hs)
	_world.world_state.day_light_sample = {"phase": "morning", "phase_blend": {"morning": 1.0}, "lights_on": true, "window_warmth": 0.05}
	view._build_window_batch()
	view._sync_night_windows()
	_world.world_state.day_light_sample = saved_sample
	var low_mat: StandardMaterial3D = view._night_windows.material_override if view._night_windows != null else null
	var low_tex = low_mat.albedo_texture if low_mat != null else null
	_world.world_state.day_light_sample = {"phase": "morning", "phase_blend": {"morning": 1.0}, "lights_on": true, "window_warmth": 0.1}
	view._sync_night_windows()
	_world.world_state.day_light_sample = saved_sample
	var up_mat: StandardMaterial3D = view._night_windows.material_override if view._night_windows != null else null
	var up_g := float(eff_of.call(up_mat, float(texel_lum.call(up_mat, glass_px.x, glass_px.y)))) if up_mat != null else -1.0
	var up_m := float(eff_of.call(up_mat, float(texel_lum.call(up_mat, mull_px.x, mull_px.y)))) if up_mat != null else -1.0
	_check(up_mat != null and up_mat.albedo_texture == low_tex and low_tex != null, "Step-up with worker held reuses the lower finished step's texture, never a higher one")
	view._window_hold_steps = []
	for i in 900:
		view._poll_window_bake()
		if view._window_worker_bakes >= 21:
			break
		await process_frame
	var exact2: StandardMaterial3D = view._window_material_for(0.1)
	var ex_g := float(eff_of.call(exact2, float(texel_lum.call(exact2, glass_px.x, glass_px.y))))
	var ex_m := float(eff_of.call(exact2, float(texel_lum.call(exact2, mull_px.x, mull_px.y))))
	_check(absf(up_g - ex_g) <= 0.05 and absf(up_m - ex_m) <= 0.05, "Step-up glass and mullion brightness jump vs the exact step is at most 0.05 (glass %.3f mullion %.3f)" % [absf(up_g - ex_g), absf(up_m - ex_m)])
	# Day build -> first warm step (review P3 round 8): with steps
	# >= 2 held back, a build at intensity 0 still sync-bakes step 1,
	# so jumping straight to 0.05 glows immediately on step 1's
	# texture at the requested emission — no day-glass wait.
	view._discard_window_bake_tasks()
	view._window_hold_steps = []
	for hs in range(2, 21):
		view._window_hold_steps.append(hs)
	_world.world_state.day_light_sample = {"phase": "day", "lights_on": true}
	view._build_window_batch()
	_world.world_state.day_light_sample = saved_sample
	_check(view._window_build_bakes == 1, "Day build synchronously bakes only step 1 (got %d)" % view._window_build_bakes)
	_world.world_state.day_light_sample = {"phase": "morning", "phase_blend": {"morning": 1.0}, "lights_on": true, "window_warmth": 0.05}
	view._sync_night_windows()
	_world.world_state.day_light_sample = saved_sample
	var jump_mat: StandardMaterial3D = view._night_windows.material_override if view._night_windows != null else null
	_check(jump_mat != null and jump_mat == view._window_night_material() and jump_mat.emission_enabled and jump_mat.emission_energy_multiplier > 0.0, "Day->0.05 jump with steps >=2 held glows immediately (warm material, no day-glass wait)")
	_check(jump_mat != null and jump_mat.albedo_texture != null and jump_mat.albedo_texture == view._window_texture_for_step(1), "Day->0.05 jump uses the always-ready step 1 texture")
	view._window_hold_steps = []
	for i in 900:
		view._poll_window_bake()
		if view._window_worker_bakes >= 21:
			break
		await process_frame
	var warm: StandardMaterial3D = view._window_material_for(1.0)
	var legacy := Scenery.window_night_color()
	var sat_of := func(c: Color) -> float:
		var hi := maxf(c.r, maxf(c.g, c.b))
		return (hi - minf(c.r, minf(c.g, c.b))) / hi if hi > 0.0 else 0.0
	# Compare in rendered space: the Compatibility renderer outputs
	# linear emission x pane texture (~0.9) directly (MULTIPLY
	# operator), and the legacy amber renders clipped at
	# (1.0, 0.92, 0.44).
	var warm_rendered := Color(warm.emission.r * 0.9, warm.emission.g * 0.9, warm.emission.b * 0.9)
	var legacy_rendered := Color(minf(legacy.r, 1.0), minf(legacy.g, 1.0), legacy.b)
	_check(warm_rendered.get_luminance() < legacy_rendered.get_luminance() and warm_rendered.get_luminance() > 0.35 and sat_of.call(warm_rendered) < sat_of.call(legacy_rendered), "Warm window emission renders softer and less saturated than the legacy amber but still bright (lum %.2f vs %.2f)" % [warm_rendered.get_luminance(), legacy_rendered.get_luminance()])
	var tex_ok := warm.albedo_texture != null and warm.emission_texture != null
	var bar_dark := false
	if tex_ok:
		var img := warm.emission_texture.get_image()
		var corner := img.get_pixel(4, 4).r
		var bar := img.get_pixel(img.get_width() / 2, img.get_height() / 4).r
		bar_dark = corner > 0.5 and bar < corner * 0.8
	_check(tex_ok and bar_dark, "Warm window glass carries the mullion/gradient texture (no extra draw calls)")


## Automatic seasons across views: the countdown alone never rebuilds the
## 3D world, switching 2D/3D neither resets nor hurries it, and crossing into
## a new season rebuilds the 3D world in that season while 3D is showing.

func _time_sky_fix_checks() -> void:
	var SunMoon = preload("res://scripts/astronomy/sun_moon.gd")
	var SkyMath = preload("res://scripts/astronomy/sky_math.gd")
	var SkyTime = preload("res://scripts/astronomy/sky_time.gd")
	var time = _world.sky_state.time
	_world.sky_state.time_mode = "game"
	_world.sky_state.latitude_deg = 49.0
	_world.sky_state.longitude_deg = 16.0
	_world.sky_state.seasonal_day_length = false
	_world._set_season("summer")
	_world.set_day_auto(true, 10)
	# (1) Wrap with season_auto held at a fixed fraction (the seasonal
	# date does not move during the wrap): JD must cross monotonically.
	_world._set_season_auto(true)
	_world._season_auto_remaining = _world.season_auto_interval_seconds() * 0.5
	time.day_date_offset = 0
	_world._day_events_key = ""
	_world._day_progress = 0.999
	time.set_clock_progress(0.999)
	_world._refresh_day_light(true)
	var jd_before: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var date_before: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.advance_day_clock(6.0)
	var jd_after: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var date_after: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var shifted_fields := SkyMath.calendar_from_julian_date(SkyMath.julian_date(int(date_before[0]), int(date_before[1]), int(date_before[2]), 12, 0, 0.0, 0) + 1.0)
	var expect_next := [int(shifted_fields["year"]), int(shifted_fields["month"]), int(shifted_fields["day"])]
	_check(jd_after > jd_before and (jd_after - jd_before) * 86400.0 < 7200.0 and date_after == expect_next and time.day_date_offset == 0,
		"Day wrap under held season_auto rolls the date and keeps the JD monotonic (step %.1f s, offset %d)" % [(jd_after - jd_before) * 86400.0, time.day_date_offset])
	# Same wrap without season_auto (the control case of the same rule).
	_world._set_season_auto(false)
	time.day_date_offset = 0
	_world._day_events_key = ""
	_world._day_progress = 0.999
	time.set_clock_progress(0.999)
	_world._refresh_day_light(true)
	jd_before = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.advance_day_clock(6.0)
	jd_after = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(jd_after > jd_before and (jd_after - jd_before) * 86400.0 < 7200.0 and time.day_date_offset == 0,
		"Day wrap without season_auto rolls the date and keeps the JD monotonic (step %.1f s)" % ((jd_after - jd_before) * 86400.0))
	# (1b) Review fix3 P1: the FIRST NORMAL frame (`_process`, not the
	# forced `advance_day_clock`) after a wrap must already resolve
	# against the new date's events. The sample timer is held below
	# the 250 ms sampling gate, so no `_refresh_day_light` runs in
	# this frame: if the wrap only published progress+date and left
	# the events for the next sample, this frame would resolve the
	# new ~0 progress against the old boundaries and land almost a
	# day in the past.
	_world._set_season_auto(false)
	time.day_date_offset = 0
	_world._day_events_key = ""
	_world._day_progress = 0.99
	time.set_clock_progress(0.99)
	_world._refresh_day_light(true)
	_world._day_progress = 0.9999
	time.set_clock_progress(0.9999)
	var frame_before: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_sample_timer = 0.0
	_world._day_snap = false
	_world._process(0.1)
	var frame_after: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(frame_after > frame_before and (frame_after - frame_before) * 86400.0 < 600.0 and time.day_date_offset == 0,
		"First normal _process frame after the wrap publishes new events atomically (step %.1f s, offset %d)" % [(frame_after - frame_before) * 86400.0, time.day_date_offset])
	# (2b) Review fix3 P1: several whole seasons with the automatic
	# day at 10 min — the JD never runs backwards and the civil date
	# stays inside the running season's window ± 1 day at every
	# sample (the former cumulative wrap offset drifted out of the
	# window across season transitions). The preview override
	# shortens one season to 120 s so the run covers many seasons
	# and day wraps; the production ratio is wider still (slowest
	# season 20 min vs fastest day 10 min ≈ 45 seasonal days per
	# day cycle).
	var saved_override: float = _world.season_cycle_override_seconds
	var saved_cycle_year: int = time._cycle_year
	var saved_last_season: String = time._last_season
	_world.season_cycle_override_seconds = 120.0
	_world._set_season("spring")
	_world._set_season_auto(true)
	_world.set_day_auto(true, 10)
	time.day_date_offset = 0
	_world._day_events_key = ""
	_world._refresh_day_light(true)
	var drift_prev := -INF
	var drift_ok := true
	var drift_detail := ""
	var drift_seasons: Dictionary = {}
	var drift_wraps := 0
	var drift_prev_progress: float = _world._day_progress
	for step in 60:
		_world.advance_season_cycle(60.0)
		_world.advance_day_clock(60.0)
		if _world._day_progress < drift_prev_progress - 0.5:
			drift_wraps += 1
		drift_prev_progress = _world._day_progress
		drift_seasons[_world._season] = true
		var drift_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		if drift_jd < drift_prev - 1e-7:
			drift_ok = false
			drift_detail = "JD backwards at step %d" % step
			break
		drift_prev = drift_jd
		var drift_window: Dictionary = time._season_window_jd(_world._season, time.anchor_year + time._cycle_year)
		var drift_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
		var drift_noon := SkyMath.julian_date(int(drift_date[0]), int(drift_date[1]), int(drift_date[2]), 12, 0, 0.0, 0)
		var drift_base: Array = time._base_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
		var drift_dev := drift_noon - SkyMath.julian_date(int(drift_base[0]), int(drift_base[1]), int(drift_base[2]), 12, 0, 0.0, 0)
		if drift_dev > 1.0 + 1e-6 or drift_dev < -1e-6:
			drift_ok = false
			drift_detail = "used date %.1f days from seasonal date at step %d (drift)" % [drift_dev, step]
			break
		if drift_noon < float(drift_window["start"]) - 1.0 or drift_noon > float(drift_window["end"]) + 1.0:
			drift_ok = false
			drift_detail = "date %s outside %s window +/-1 day at step %d" % [str(drift_date), _world._season, step]
			break
	_check(drift_ok and drift_seasons.size() == 4 and drift_wraps >= 4,
		"Season-auto drift: monotonic JD and date in window over several seasons at 10-min day (seasons %d, wraps %d, %s)" % [drift_seasons.size(), drift_wraps, drift_detail])
	_world.season_cycle_override_seconds = saved_override
	_world._set_season_auto(false)
	# The drift run legitimately advanced the season-cycle year
	# (winter -> spring wraps in SkyTime); restore it so the DST
	# panel cases below stay in 2026 as they set up to be.
	time._cycle_year = saved_cycle_year
	time._last_season = saved_last_season
	# (1c) Review fix3 corrected rule at Main level: the SECOND and
	# THIRD wraps under season_auto (20-min summer, 10-min day) on
	# adjacent NORMAL `_process` frames (sample timer held below the
	# sampling gate). Between stages the seasonal remaining jumps
	# forward to simulate the seasonal date advancing during the
	# cycle; the former wrap-assigned pin rewound the used date at
	# wrap 2 and sent the JD back almost a day. Each stage: remaining
	# -> seasonal date, expected used date after the wrap frame.
	_world._set_season("summer")
	_world._set_season_auto(true)
	_world._set_season_auto_minutes(20)
	_world.set_day_auto(true, 10)
	time.day_date_offset = 0
	_world._day_events_key = ""
	var floor_ok := true
	var floor_detail := ""
	var floor_stages := [
		[900.0, [2026, 6, 25]],
		[285.0, [2026, 8, 11]],
		[156.0, [2026, 8, 21]],
	]
	for stage in floor_stages:
		_world._season_auto_remaining = float(stage[0])
		_world._day_progress = 0.9999
		time.set_clock_progress(0.9999)
		_world._day_events_key = ""
		_world._refresh_day_light(true)
		var floor_jd_before: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_world._day_sample_timer = 0.0
		_world._day_snap = false
		_world._process(0.1)
		var floor_jd_after: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		var floor_date_now: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
		if not (floor_jd_after > floor_jd_before and (floor_jd_after - floor_jd_before) * 86400.0 < 600.0 and floor_date_now == stage[1]):
			floor_ok = false
			floor_detail = "remaining %s: step %.1f s, date %s (want %s)" % [str(stage[0]), (floor_jd_after - floor_jd_before) * 86400.0, str(floor_date_now), str(stage[1])]
			break
	_check(floor_ok, "Second/third wraps under season_auto stay monotonic on normal frames (20-min summer, 10-min day; %s)" % floor_detail)
	# (2c) Turning season_auto OFF mid-summer is a season-date source
	# change: the cycle floor resets to the new (mid-season) date, so
	# the next wrap lands one day past mid-season instead of jumping
	# weeks forward from the flowing seasonal date. A manual season
	# pick resets the same way (used date = new seasonal base).
	_world._set_season("summer")
	_world._set_season_auto(true)
	_world._season_auto_remaining = 240.0
	_world._day_events_key = ""
	_world._day_progress = 0.9999
	time.set_clock_progress(0.9999)
	_world._refresh_day_light(true)
	_world._day_sample_timer = 0.0
	_world._day_snap = false
	_world._process(0.1)
	var reset_date_auto: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._set_season_auto(false)
	_world._day_events_key = ""
	_world._day_progress = 0.9999
	time.set_clock_progress(0.9999)
	_world._refresh_day_light(true)
	var reset_jd_before: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_sample_timer = 0.0
	_world._day_snap = false
	_world._process(0.1)
	var reset_jd_after: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var reset_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(reset_date_auto == [2026, 8, 14] and reset_date == [2026, 7, 18] and reset_jd_after > reset_jd_before and (reset_jd_after - reset_jd_before) * 86400.0 < 600.0,
		"Turning season_auto off resets the cycle floor (auto date %s, after off+wrap %s, step %.1f s)" % [str(reset_date_auto), str(reset_date), (reset_jd_after - reset_jd_before) * 86400.0])
	_world._set_season("winter")
	var pick_base: Array = time._base_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var pick_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(pick_date == pick_base, "Manual season pick resets the used date to the new seasonal base (%s vs %s)" % [str(pick_date), str(pick_base)])
	# Back to summer so the season-cycle tracking state matches the
	# pre-block state the DST panel cases below set up from (a winter
	# -> spring pick there would advance the cycle year).
	_world._set_season("summer")
	_world._set_season_auto_minutes(10)
	# (1d) Review fix3 point 1: the cycle floor governs only the game
	# source. A winter floor far in the future (2027-02-27)
	# must not pull a custom summer date back to winter events —
	# neither directly after switching the source fields, nor after
	# the preference funnel resets the floor.
	_world._set_season("winter")
	_world._set_day_phase("day")
	time.day_date_offset = 0
	time._cycle_floor = [2027, 2, 27]
	_world.sky_state.set_custom_datetime(2026, 6, 21, 12, 0, 0, 120)
	_world._day_events_key = ""
	# Through Morning and back: re-picking the same "day" phase alone
	# would not recompute the manual anchor.
	_world._set_day_phase("morning")
	_world._set_day_phase("day")
	var summer_events: Dictionary = SunMoon.sun_events(2026, 6, 21, 49.0, 16.0, 120, true)
	var custom_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((custom_jd - float(summer_events["transit_jd_utc"])) * 86400.0 + 7200.0) < 3.0, "Custom summer date anchors Day at summer transit despite winter floor")
	_world._apply_sky_preference()
	_world._set_day_phase("day")
	custom_jd = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((custom_jd - float(summer_events["transit_jd_utc"])) * 86400.0 + 7200.0) < 3.0, "Preference funnel keeps Day anchored at custom summer transit")
	_world.sky_state.time_mode = "game"
	_world._apply_sky_preference()
	var game_date1: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var game_base1: Array = time._base_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(game_date1 == game_base1, "Returning to game source starts from its seasonal date (floor reset at source change)")
	# (2d) Review fix3 point 2: undo that re-enables season_auto must
	# publish the FINAL state's Sun events before the first normal
	# frame. EntityState samples during apply with the pre-restart
	# countdown; the forced ensure+resample after the final floor
	# reset makes the stored events key match the final used date
	# immediately on undo return, and the next `_process` frame
	# across a wrap steps only minutes.
	var world2 = await TestSupport.fresh_world(self, null, true)
	world2.sky_state.time_mode = "game"
	world2.sky_state.latitude_deg = 49.0
	world2.sky_state.longitude_deg = 16.0
	world2._set_season("summer")
	world2._set_season_auto(true)
	world2._set_season_auto_minutes(20)
	world2._season_auto_remaining = 300.0
	world2.set_day_auto(true, 10)
	world2._refresh_day_light(true)
	world2._set_season_auto(false)
	var undo_pre_ok: bool = world2._season_auto == false
	world2._undo_last_track()
	var undo_date: Array = world2.sky_state.time.clock_civil_date(world2._season, world2._season_auto, world2._season_progress_for_sky())
	var undo_key: String = world2._day_key_for_date(undo_date)
	_check(undo_pre_ok and world2._season_auto and world2._day_events_key == undo_key, "Undo re-enabling season_auto publishes final events immediately (key %s vs %s, date %s)" % [world2._day_events_key, undo_key, str(undo_date)])
	world2._day_progress = 0.9999
	world2.sky_state.time.set_clock_progress(0.9999)
	var undo_jd_before: float = world2.sky_state.resolve_jd_utc(world2._season, world2._season_auto, world2._season_progress_for_sky())
	world2._day_sample_timer = 0.0
	world2._day_snap = false
	world2._process(0.1)
	var undo_jd_after: float = world2.sky_state.resolve_jd_utc(world2._season, world2._season_auto, world2._season_progress_for_sky())
	_check(undo_jd_after > undo_jd_before and (undo_jd_after - undo_jd_before) * 86400.0 < 600.0, "First normal frame after undo uses the new boundaries (step %.1f s)" % ((undo_jd_after - undo_jd_before) * 86400.0))
	world2.queue_free()
	await process_frame
	await process_frame
	_world._set_season("summer")
	# (2) Panel DST formatting: spring-forward morning (displayed CET,
	# sunrise already CEST) and fall-back day (displayed early CEST,
	# sunset already CET). Expected texts are computed independently
	# from the events with the EU offset at the event instant.
	for dst_case in [
		["spring", 0.3098, 0.03, 2026, 3, 29, "sunrise_jd_utc", "sunrise"],
		["autumn", 0.599, 0.01, 2026, 10, 25, "sunset_jd_utc", "sunset"],
	]:
		_world._set_season(dst_case[0])
		_world._set_season_auto(true)
		_world._season_auto_remaining = _world.season_auto_interval_seconds() * (1.0 - float(dst_case[1]))
		time.day_date_offset = 0
		_world._day_events_key = ""
		_world._day_progress = float(dst_case[2])
		time.set_clock_progress(float(dst_case[2]))
		_world._refresh_day_light(true)
		var status: Dictionary = _world.sky_panel_status()
		var dst_events: Dictionary = SunMoon.sun_events(int(dst_case[3]), int(dst_case[4]), int(dst_case[5]), 49.0, 16.0, 60, true)
		var event_jd := float(dst_events[dst_case[6]])
		var event_offset: int = SkyTime.eu_dst_offset_minutes_at_jd(event_jd)
		var event_fields := SkyMath.calendar_from_julian_date(event_jd + float(event_offset) / 1440.0)
		var expect_text := "%02d:%02d" % [int(event_fields["hour"]), int(event_fields["minute"])]
		_check(int(event_fields["day"]) == int(dst_case[5]) and String(status[dst_case[7]]) == expect_text,
			"Panel %s on the %s DST day uses the event offset (%s, expect %s)" % [dst_case[7], dst_case[0], str(status[dst_case[7]]), expect_text])
	# (4) Unified jump threshold: a 150 s leap of the injected real
	# clock is past 120 s (the shared threshold) but below the former
	# 180 s JD threshold — the sample must flag exactly one new jump.
	_world._set_season_auto(false)
	_world.sky_state.time_mode = "real"
	var leap_holder := {"unix": float(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 7, "day": 15, "hour": 12, "minute": 0, "second": 0}))}
	_world.sky_state.time.real_now_provider = func(): return float(leap_holder["unix"])
	_world.set_day_auto(true, 10)
	_world._day_last_real_unix = 0.0
	_world._day_snap = false
	_world.advance_day_clock(1.0)
	var jump_id0: int = _world._day_jump_id
	leap_holder["unix"] = float(leap_holder["unix"]) + 150.0
	_world.advance_day_clock(1.0)
	_check(bool(_world.world_state.day_light_sample.get("time_jump", false)) and _world._day_jump_id == jump_id0 + 1 and not _world._day_snap,
		"150 s real leap flags one unified time jump (id %d -> %d)" % [jump_id0, _world._day_jump_id])
	_world.sky_state.time.real_now_provider = Callable()
	_world.sky_state.time_mode = "game"
	_world._set_day_phase("day")
	_world._set_season("summer")


## Panel DST in every time source (regression): the Obloha status
## formats sunrise/sunset with the offset valid at the EVENT instant
## on both 2026 transition days, for the real (injected now + EU
## system zone, no per-instant offset provider) and hybrid
## sources — the game source is covered in `_time_sky_fix_checks`.
## A custom source with an explicit offset formats verbatim with
## the entered offset instead (review P2).
## Also: a hybrid day wrap at Main level rolls the date and
## publishes the new events in the same step, and switching the
## automatic day off lands in manual mode at the same instant.

func _dst_panel_modes_checks() -> void:
	var SunMoon = preload("res://scripts/astronomy/sun_moon.gd")
	var SkyMath = preload("res://scripts/astronomy/sky_math.gd")
	var SkyTime = preload("res://scripts/astronomy/sky_time.gd")
	var time = _world.sky_state.time
	_world.sky_state.latitude_deg = 49.0
	_world.sky_state.longitude_deg = 16.0
	_world.sky_state.seasonal_day_length = false
	_world._set_season("summer")
	_world._set_season_auto(false)
	time.system_zone_provider = func() -> Dictionary: return {"bias": 60, "name": "Central Europe Standard Time"}
	var event_text := func(events: Dictionary, key: String) -> String:
		var event_jd := float(events[key])
		var fields := SkyMath.calendar_from_julian_date(event_jd + float(SkyTime.eu_dst_offset_minutes_at_jd(event_jd)) / 1440.0)
		return "%02d:%02d" % [int(fields["hour"]), int(fields["minute"])]
	# Custom source with an explicit offset (review P2): the entered
	# offset applies verbatim — spring sunrise reads +01:00 and
	# autumn sunset reads +02:00, never the EU-rule counterpart.
	var fixed_text := func(events: Dictionary, key: String, offset_minutes: int) -> String:
		var event_jd := float(events[key])
		var fields := SkyMath.calendar_from_julian_date(event_jd + float(offset_minutes) / 1440.0)
		return "%02d:%02d" % [int(fields["hour"]), int(fields["minute"])]
	_world.sky_state.set_custom_datetime(2026, 3, 29, 0, 30, 0.0, 60)
	_world._set_day_phase("day")
	var custom_spring: Dictionary = _world.sky_panel_status()
	var spring_events: Dictionary = SunMoon.sun_events(2026, 3, 29, 49.0, 16.0, 60, false)
	_check(String(custom_spring["date"]) == "29. 3. 2026" and String(custom_spring["sunrise"]) == fixed_text.call(spring_events, "sunrise_jd_utc", 60),
		"Panel explicit custom spring: sunrise at the entered +01:00 (%s, expect %s)" % [str(custom_spring), fixed_text.call(spring_events, "sunrise_jd_utc", 60)])
	_world.sky_state.set_custom_datetime(2026, 10, 25, 0, 30, 0.0, 120)
	_world._set_day_phase("evening")
	var custom_autumn: Dictionary = _world.sky_panel_status()
	var autumn_events: Dictionary = SunMoon.sun_events(2026, 10, 25, 49.0, 16.0, 120, false)
	_check(String(custom_autumn["date"]) == "25. 10. 2026" and String(custom_autumn["sunset"]) == fixed_text.call(autumn_events, "sunset_jd_utc", 120),
		"Panel explicit custom autumn: sunset at the entered +02:00 (%s, expect %s)" % [str(custom_autumn), fixed_text.call(autumn_events, "sunset_jd_utc", 120)])
	# Explicit custom in automatic mode shows the entered civil
	# hour itself (22:30 at +01:00 in summer), not the EU reading.
	_world.sky_state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 60)
	_world.set_day_auto(true, 10)
	_world._refresh_day_light(true)
	var custom_summer: Dictionary = _world.sky_panel_status()
	_check(String(custom_summer["date"]) == "15. 7. 2026" and String(custom_summer["time"]) == "22:30",
		"Panel explicit custom summer auto: entered 22:30 at +01:00 (%s)" % str(custom_summer))
	# Implicit custom (review P2 round 2): fields entered without
	# an explicit offset — fresh-install defaults switched to
	# Vlastní untouched. Conversion and formatting share the EU
	# rule, so the entered hour shows as entered in summer AND
	# winter; the panel steppers then make it explicit.
	_world.sky_state.time.custom_offset_explicit = false
	_world.sky_state.utc_offset_minutes = 60
	_world.sky_state.custom_year = 2026
	_world.sky_state.custom_month = 7
	_world.sky_state.custom_day = 15
	_world.sky_state.custom_hour = 22
	_world.sky_state.custom_minute = 30
	_world.sky_state.custom_second = 0.0
	_world._refresh_day_light(true)
	var implicit_summer: Dictionary = _world.sky_panel_status()
	_check(String(implicit_summer["date"]) == "15. 7. 2026" and String(implicit_summer["time"]) == "22:30",
		"Panel implicit custom summer: entered 22:30 shows 22:30 (%s)" % str(implicit_summer))
	_world.sky_state.custom_month = 1
	_world._refresh_day_light(true)
	var implicit_winter: Dictionary = _world.sky_panel_status()
	_check(String(implicit_winter["date"]) == "15. 1. 2026" and String(implicit_winter["time"]) == "22:30",
		"Panel implicit custom winter: entered 22:30 shows 22:30 (%s)" % str(implicit_winter))
	_world.sky_state.custom_month = 3
	_world.sky_state.custom_day = 28
	_world._refresh_day_light(true)
	_world._sky_panel.open(_world)
	_world._sky_panel.press("custom_day_plus")
	var stepped_day: Dictionary = _world.sky_panel_status()
	_check(String(stepped_day["date"]) == "29. 3. 2026" and String(stepped_day["time"]) == "22:30" and _world.sky_state.time.custom_offset_explicit,
		"Panel custom day step across spring DST: explicit entered 22:30 on 29. 3. (%s)" % str(stepped_day))
	_world._sky_panel.press("custom_hour_plus")
	var stepped_hour: Dictionary = _world.sky_panel_status()
	_check(String(stepped_hour["time"]) == "23:30",
		"Panel custom hour step: entered 23:30 shows 23:30 (%s)" % str(stepped_hour))
	_world._sky_panel.close()
	# Real source with injected now (no offset provider): the live
	# system bias must not rewrite the event across the transition.
	var real_holder := {"unix": SkyMath.unix_from_calendar(2026, 3, 29, 0, 30, 0.0, 0)}
	_world.sky_state.time_mode = "real"
	time.real_now_provider = func() -> float: return float(real_holder["unix"])
	_world.set_day_auto(true, 10)
	_world._refresh_day_light(true)
	var real_spring: Dictionary = _world.sky_panel_status()
	_check(real_spring["time"] == "01:30" and String(real_spring["sunrise"]) == event_text.call(spring_events, "sunrise_jd_utc"),
		"Panel real spring before the jump: CET display, CEST sunrise (%s, expect %s)" % [str(real_spring), event_text.call(spring_events, "sunrise_jd_utc")])
	real_holder["unix"] = SkyMath.unix_from_calendar(2026, 10, 25, 0, 30, 0.0, 0)
	_world._refresh_day_light(true)
	var real_autumn: Dictionary = _world.sky_panel_status()
	_check(real_autumn["time"] == "02:30" and String(real_autumn["sunset"]) == event_text.call(autumn_events, "sunset_jd_utc"),
		"Panel real autumn before the fall-back: CEST display, CET sunset (%s, expect %s)" % [str(real_autumn), event_text.call(autumn_events, "sunset_jd_utc")])
	# Hybrid source on both transition days.
	_world.sky_state.time_mode = "real_date_game_time"
	real_holder["unix"] = SkyMath.unix_from_calendar(2026, 3, 29, 12, 0, 0.0, 0)
	time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_events_key = ""
	_world._day_progress = 0.03
	time.set_clock_progress(0.03)
	_world._refresh_day_light(true)
	var hybrid_spring: Dictionary = _world.sky_panel_status()
	_check(String(hybrid_spring["date"]) == "29. 3. 2026" and String(hybrid_spring["sunrise"]) == event_text.call(spring_events, "sunrise_jd_utc"),
		"Panel hybrid spring: CEST sunrise on 29. 3. (%s, expect %s)" % [str(hybrid_spring), event_text.call(spring_events, "sunrise_jd_utc")])
	real_holder["unix"] = SkyMath.unix_from_calendar(2026, 10, 25, 12, 0, 0.0, 0)
	time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_events_key = ""
	_world._day_progress = 0.5
	time.set_clock_progress(0.5)
	_world._refresh_day_light(true)
	var hybrid_autumn: Dictionary = _world.sky_panel_status()
	_check(String(hybrid_autumn["date"]) == "25. 10. 2026" and String(hybrid_autumn["sunset"]) == event_text.call(autumn_events, "sunset_jd_utc"),
		"Panel hybrid autumn: CET sunset on 25. 10. (%s, expect %s)" % [str(hybrid_autumn), event_text.call(autumn_events, "sunset_jd_utc")])
	# Hybrid wrap at Main level: the date rolls and the new date's
	# events publish in the same step (no stale-boundary frame).
	real_holder["unix"] = SkyMath.unix_from_calendar(2026, 6, 19, 12, 0, 0.0, 0)
	time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_events_key = ""
	_world._day_progress = 0.999
	time.set_clock_progress(0.999)
	_world._refresh_day_light(true)
	var hybrid_date0: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var hybrid_jd0: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.advance_day_clock(6.0)
	var hybrid_jd1: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var hybrid_date1: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var hybrid_next_fields := SkyMath.calendar_from_julian_date(SkyMath.julian_date(int(hybrid_date0[0]), int(hybrid_date0[1]), int(hybrid_date0[2]), 12, 0, 0.0, 0) + 1.0)
	var hybrid_expect := [int(hybrid_next_fields["year"]), int(hybrid_next_fields["month"]), int(hybrid_next_fields["day"])]
	_check(hybrid_date1 == hybrid_expect and hybrid_jd1 > hybrid_jd0 and (hybrid_jd1 - hybrid_jd0) * 86400.0 < 7200.0
		and _world._day_events_key == _world._day_key_for_date(hybrid_date1),
		"Hybrid wrap at Main level rolls the date and publishes its events (step %.1f s)" % ((hybrid_jd1 - hybrid_jd0) * 86400.0))
	time.real_now_provider = Callable()
	time.system_zone_provider = Callable()
	# Automatic off: manual mode continues at the same instant.
	_world.sky_state.time_mode = "game"
	_world._set_season("summer")
	_world._set_day_phase("evening")
	_world._set_day_phase("day")
	_world.set_day_auto(true, 10)
	_world.advance_day_clock(120.0)
	var auto_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.set_day_auto(false)
	var manual_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(not _world._day_auto and absf((manual_jd - auto_jd) * 86400.0) < 1.0,
		"Automatic off keeps the instant (step %.1f s)" % ((manual_jd - auto_jd) * 86400.0))
	_world.advance_day_clock(60.0)
	var flowed_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((flowed_jd - manual_jd) * 86400.0 - 60.0) < 0.5, "Manual flow continues at 1x after automatic off")
	# Picking the derived phase by hand also only leaves automatic
	# mode — including the Night tail before solar midnight, where
	# the anchor used to land almost a day in the past.
	for keep_phase in ["day", "night"]:
		_world._set_day_phase("evening")
		_world._set_day_phase(keep_phase)
		_world.set_day_auto(true, 10)
		_world.advance_day_clock(30.0)
		var keep_jd0: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		var derived_phase: String = _world._day_phase
		_world._set_day_phase(derived_phase)
		var keep_jd1: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(derived_phase == keep_phase and not _world._day_auto and absf((keep_jd1 - keep_jd0) * 86400.0) < 1.0,
			"Picking the derived %s phase keeps the instant (step %.1f s)" % [keep_phase, (keep_jd1 - keep_jd0) * 86400.0])
	_world._set_day_phase("day")


## Review P1/P2 regressions: leaving automatic mode at the edges
## of the manual phase windows (deep winter Night past the window
## end, summer/winter phase edges) preserves the instant within
## one second — by cycle boundaries, not by window clamp; and the
## real/hybrid sources build 23/25 h civil windows on the 2026 DST
## transition days like formatting does.

func _auto_off_window_edge_checks() -> void:
	var SkyMath = preload("res://scripts/astronomy/sky_math.gd")
	var time = _world.sky_state.time
	_world.sky_state.time_mode = "game"
	_world.sky_state.latitude_deg = 49.0
	_world.sky_state.longitude_deg = 16.0
	_world.sky_state.seasonal_day_length = false
	time.real_now_provider = Callable()
	time.system_zone_provider = Callable()
	var place_auto_at := func(target_jd: float) -> float:
		var progress := time.progress_for_jd(target_jd)
		_world._day_progress = progress
		time.set_clock_progress(progress)
		_world._refresh_day_light(true)
		return _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	# [season, phase, offset seconds, expected derived phase] —
	# offset >= 0 lands that far past the manual window end,
	# < 0 that far before the anchor. The placement asserts below
	# prove the helper really reached the target JD in the
	# expected derived phase before each landing is measured.
	for edge in [
		["winter", "night", 5400.0, "night"],
		["winter", "night", 12600.0, "night"],
		["winter", "night", -1800.0, "night"],
		["summer", "morning", 120.0, "morning"],
		["summer", "morning", -900.0, "morning"],
		["summer", "day", 900.0, "evening"],
		["winter", "day", -900.0, "day"],
		["summer", "evening", 900.0, "evening"],
		["winter", "evening", -900.0, "evening"],
	]:
		_world._set_season_auto(false)
		_world._set_season(String(edge[0]))
		time.day_date_offset = 0
		_world._day_events_key = ""
		_world._set_day_phase("day" if String(edge[1]) == "evening" else "evening")
		_world._set_day_phase(String(edge[1]))
		var anchor: float = time.manual_anchor_jd()
		var window: float = time.manual_window_seconds()
		var offset_seconds := float(edge[2])
		var target_jd := anchor + ((window + offset_seconds) if offset_seconds >= 0.0 else offset_seconds) / 86400.0
		_world.set_day_auto(true, 10)
		# Normalize the cycle-date state to the anchor's own date
		# (enabling from the Night anchor leaves it shifted into
		# the previous cycle): placement and landing then share
		# the cycle containing the target. The one exception is
		# the Night before-anchor target, which lives in that
		# shifted previous cycle by construction.
		if not (String(edge[1]) == "night" and offset_seconds < 0.0):
			time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
			_world._day_events_key = ""
			_world._refresh_day_light(true)
		var placed_jd: float = place_auto_at.call(target_jd)
		_check(absf((placed_jd - target_jd) * 86400.0) < 2.0 and _world._day_phase == String(edge[3]),
			"Edge helper reached %s %s target (placed %.1f s off, derived %s, expect %s)" % [String(edge[0]), String(edge[1]), (placed_jd - target_jd) * 86400.0, _world._day_phase, String(edge[3])])
		_world.set_day_auto(false)
		var off_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(absf((off_jd - placed_jd) * 86400.0) < 1.0,
			"Auto off at %s %s edge keeps the instant (step %.1f s)" % [String(edge[0]), String(edge[1]), (off_jd - placed_jd) * 86400.0])
		_world.set_day_auto(true, 10)
		if not (String(edge[1]) == "night" and offset_seconds < 0.0):
			time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
			_world._day_events_key = ""
			_world._refresh_day_light(true)
		placed_jd = place_auto_at.call(target_jd)
		_check(absf((placed_jd - target_jd) * 86400.0) < 2.0 and _world._day_phase == String(edge[3]),
			"Edge helper reached %s %s target again (placed %.1f s off, derived %s, expect %s)" % [String(edge[0]), String(edge[1]), (placed_jd - target_jd) * 86400.0, _world._day_phase, String(edge[3])])
		_world._set_day_phase(_world._day_phase)
		var pick_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(not _world._day_auto and absf((pick_jd - placed_jd) * 86400.0) < 1.0,
			"Derived-phase pick at %s %s edge keeps the instant (step %.1f s)" % [String(edge[0]), String(edge[1]), (pick_jd - placed_jd) * 86400.0])
	# P1 (review round 2): picking the derived phase keeps the
	# automatic progress too — undo returns to automatic mode at
	# the same day_progress and instant (not the phase anchor),
	# redo lands back in manual at the same instant.
	_world.sky_state.time_mode = "game"
	_world._set_season_auto(false)
	_world._set_season("summer")
	time.day_date_offset = 0
	_world._day_events_key = ""
	_world._set_day_phase("evening")
	_world._set_day_phase("day")
	var day_anchor: float = time.manual_anchor_jd()
	_world.record_object_history = true
	_world.set_day_auto(true, 10)
	time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_events_key = ""
	_world._refresh_day_light(true)
	var progress_jd: float = place_auto_at.call(day_anchor + 14400.0 / 86400.0)
	var progress0: float = _world._day_progress
	_check(_world._day_phase == "day" and absf((progress_jd - day_anchor) * 86400.0 - 14400.0) < 2.0,
		"Progress helper reached late Day (derived %s)" % _world._day_phase)
	_world._set_day_phase(_world._day_phase)
	var picked_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(not _world._day_auto and absf((_world._day_progress - progress0)) < 0.000001 and absf((picked_jd - progress_jd) * 86400.0) < 1.0,
		"Derived-phase pick keeps day_progress %.6f and the instant (progress %f, step %.2f s)" % [progress0, _world._day_progress, (picked_jd - progress_jd) * 86400.0])
	_world._undo_last_track()
	var undo_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world._day_auto and absf((_world._day_progress - progress0)) < 0.000001 and absf((undo_jd - progress_jd) * 86400.0) < 1.0,
		"Undo of the derived-phase pick restores automatic progress and instant (progress %f, step %.2f s)" % [_world._day_progress, (undo_jd - progress_jd) * 86400.0])
	_world._redo_last_action()
	var redo_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(not _world._day_auto and absf((redo_jd - progress_jd) * 86400.0) < 1.0,
		"Redo of the derived-phase pick lands manual at the same instant (step %.2f s)" % ((redo_jd - progress_jd) * 86400.0))
	_world.record_object_history = false
	# P1 (review round 3): with `seasonal_day_length` the automatic
	# cycle spans exactly [midnight, midnight + 1 day), which can
	# run past the next solar midnight on dates whose midnight
	# span is shorter than a day (31 Aug: −18 s, 28 Feb: −11 s).
	# Picking the derived Night there must not roll the cycle
	# date: undo must resume automatic mode at the same JD.
	for cycle_case in [
		["summer", 91.0 / 92.0, true],
		["summer", 91.0 / 92.0, false],
		["winter", 89.0 / 90.0, true],
		["winter", 89.0 / 90.0, false],
	]:
		var cycle_season: String = String(cycle_case[0])
		var cycle_seasonal := bool(cycle_case[2])
		_world.sky_state.seasonal_day_length = cycle_seasonal
		_world.sky_state.time_mode = "game"
		time.day_date_offset = 0
		_world._set_season(cycle_season)
		_world._set_season_auto(true)
		# Remaining counts real seconds of the cycle interval.
		_world._season_auto_remaining = _world.season_auto_interval_seconds() * (1.0 - float(cycle_case[1]))
		_world._day_events_key = ""
		_world._set_day_phase("evening")
		_world._set_day_phase("night")
		_world.record_object_history = true
		_world.set_day_auto(true, 10)
		time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_world._day_events_key = ""
		_world._refresh_day_light(true)
		var cycle_bounds: Array = time._current_boundaries()
		_check(not cycle_bounds.is_empty(), "Cycle-end case %s has boundaries" % cycle_season)
		var cycle_target := float(cycle_bounds[0]) + 1.0 - 5.0 / 86400.0 if cycle_seasonal else float(cycle_bounds[cycle_bounds.size() - 1]) - 300.0 / 86400.0
		var cycle_placed: float = place_auto_at.call(cycle_target)
		_check(absf((cycle_placed - cycle_target) * 86400.0) < 2.0 and _world._day_phase == "night",
			"Cycle-end helper reached %s target (seasonal=%s, placed %.1f s off, derived %s)" % [cycle_season, str(cycle_seasonal), (cycle_placed - cycle_target) * 86400.0, _world._day_phase])
		_world._set_day_phase(_world._day_phase)
		_world._undo_last_track()
		var cycle_undo_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(_world._day_auto and absf((cycle_undo_jd - cycle_placed) * 86400.0) < 1.0,
			"Undo at cycle end (%s, seasonal=%s) restores the same JD (step %.2f s)" % [cycle_season, str(cycle_seasonal), (cycle_undo_jd - cycle_placed) * 86400.0])
		_world._redo_last_action()
		var cycle_redo_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(not _world._day_auto and absf((cycle_redo_jd - cycle_placed) * 86400.0) < 1.0,
			"Redo at cycle end (%s, seasonal=%s) lands at the same JD (step %.2f s)" % [cycle_season, str(cycle_seasonal), (cycle_redo_jd - cycle_placed) * 86400.0])
		_world.record_object_history = false
	_world.sky_state.seasonal_day_length = false
	# EU civil windows for real and hybrid on both transition days.
	# The same _events_for_date cache serves explicit fixed-offset
	# custom and EU-rule sources back and forth: the window-rule
	# tag in the key must keep 24 h fixed windows apart from the
	# 23/25 h EU ones in BOTH directions.
	time.system_zone_provider = func() -> Dictionary: return {"bias": 60, "name": "Central Europe Standard Time"}
	var window_holder := {"unix": SkyMath.unix_from_calendar(2026, 3, 29, 12, 0, 0.0, 0)}
	time.real_now_provider = func() -> float: return float(window_holder["unix"])
	for day_case in [[2026, 3, 29, 120, 23.0], [2026, 10, 25, 60, 25.0]]:
		var case_date := [int(day_case[0]), int(day_case[1]), int(day_case[2])]
		window_holder["unix"] = SkyMath.unix_from_calendar(int(day_case[0]), int(day_case[1]), int(day_case[2]), 12, 0, 0.0, 0)
		# Fixed explicit custom first: seeds the shared cache with
		# a 24 h window at the same date+offset the EU sources key.
		_world.sky_state.set_custom_datetime(int(day_case[0]), int(day_case[1]), int(day_case[2]), 12, 0, 0.0, int(day_case[3]))
		var fixed_key: String = _world._day_key_for_date(case_date)
		var fixed_events: Dictionary = _world._events_for_date(case_date)
		var fixed_span := (float(fixed_events["day_end_jd_utc"]) - float(fixed_events["day_start_jd_utc"])) * 24.0
		_check(absf(fixed_span - 24.0) < 0.05,
			"Explicit custom civil day %d-%02d-%02d spans %.1f h (expect 24)" % [int(day_case[0]), int(day_case[1]), int(day_case[2]), fixed_span])
		for window_mode in ["real_date_game_time", "real"]:
			_world.sky_state.time_mode = window_mode
			var eu_key: String = _world._day_key_for_date(case_date)
			var day_events: Dictionary = _world._events_for_date(case_date)
			var span_hours := (float(day_events["day_end_jd_utc"]) - float(day_events["day_start_jd_utc"])) * 24.0
			_check(eu_key != fixed_key and absf(span_hours - float(day_case[4])) < 0.05,
				"%s civil day %d-%02d-%02d spans %.1f h (expect %.0f, key %s vs fixed %s)" % [window_mode, int(day_case[0]), int(day_case[1]), int(day_case[2]), span_hours, float(day_case[4]), eu_key, fixed_key])
		# Back to the fixed source: the EU entry must not shadow it.
		_world.sky_state.set_custom_datetime(int(day_case[0]), int(day_case[1]), int(day_case[2]), 12, 0, 0.0, int(day_case[3]))
		var back_events: Dictionary = _world._events_for_date(case_date)
		var back_span := (float(back_events["day_end_jd_utc"]) - float(back_events["day_start_jd_utc"])) * 24.0
		_check(absf(back_span - 24.0) < 0.05 and _world._day_key_for_date(case_date) == fixed_key,
			"Back to explicit custom civil day %d-%02d-%02d spans %.1f h (expect 24)" % [int(day_case[0]), int(day_case[1]), int(day_case[2]), back_span])
	time.real_now_provider = Callable()
	time.system_zone_provider = Callable()
	_world.sky_state.time_mode = "game"
	_world._set_season("summer")
	_world._set_day_phase("day")


## Performance regression (A7 measurement): a one-day season-date
## step under `season_auto` must never compute SunMoon events
## synchronously on the main thread after warm-up. The
## day-after-next prefetch keeps both neighbours of the new date
## ready: the current date from cache, the next neighbour from
## the finished worker task. Synchronous computation remains for
## multi-day jumps only (counted by `_day_events_sync_count`).

func _day_events_prefetch_checks() -> void:
	var time = _world.sky_state.time
	_world.sky_state.time_mode = "game"
	_world.sky_state.seasonal_day_length = false
	_world.sky_state.latitude_deg = 49.0
	_world.sky_state.longitude_deg = 16.0
	time.real_now_provider = Callable()
	time.real_offset_provider = Callable()
	time.system_zone_provider = Callable()
	_world.set_day_auto(false)
	_world._set_season("summer")
	_world._set_season_auto(true)
	var previous_override: float = _world.season_cycle_override_seconds
	_world.season_cycle_override_seconds = 1.0e9
	# Remaining counts real seconds of the cycle interval (with
	# the huge override the per-frame flow is negligible here).
	var interval_seconds := _world.season_auto_interval_seconds()
	_world._season_auto_remaining = interval_seconds * (1.0 - 10.5 / 92.0)
	_world._day_events_key = ""
	_world._refresh_day_light(true)
	# Warm-up: the first ensure may compute synchronously; wait
	# for the lookahead prefetch to finish, then count from zero.
	var wait_frames := 0
	while _world._day_prefetch_task != 0 and not WorkerThreadPool.is_task_completed(_world._day_prefetch_task) and wait_frames < 600:
		await process_frame
		wait_frames += 1
	_check(wait_frames < 600, "Warm-up day-after-next prefetch completes")
	var sync_after_warmup: int = _world._day_events_sync_count
	var date0: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(date0 == _world._shift_date(date0, 0), "Warm-up landed on a civil date")
	# Not-ready neighbour (deterministic via the hold): step the
	# season date by one day while the lookahead result is held
	# back — exactly one synchronous computation, the correct new
	# date publishes immediately, JD moves forward (never deferred,
	# so no date can be skipped by a following step).
	_world._day_prefetch_hold = true
	var sync_key0: String = _world._day_events_key
	var sync_jd0: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._season_auto_remaining -= interval_seconds / 92.0
	_world._refresh_day_light(true)
	var sync_jd1: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var sync_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world._day_events_sync_count == sync_after_warmup + 1 and _world._day_events_key == _world._day_key_for_date(sync_date) and _world._day_events_key != sync_key0 and sync_jd1 > sync_jd0,
		"Held prefetch at a one-day step: one synchronous computation, correct new date, JD forward (count %d, step %.1f s)" % [_world._day_events_sync_count, (sync_jd1 - sync_jd0) * 86400.0])
	_world._day_prefetch_hold = false
	_world._refresh_day_light(true)
	wait_frames = 0
	while _world._day_prefetch_task != 0 and not WorkerThreadPool.is_task_completed(_world._day_prefetch_task) and wait_frames < 600:
		await process_frame
		wait_frames += 1
	sync_after_warmup = _world._day_events_sync_count
	date0 = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	for step in 10:
		_world._season_auto_remaining -= interval_seconds / 92.0
		_world._refresh_day_light(true)
		var date_now: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(date_now == _world._shift_date(date0, step + 1) and _world._day_events_sync_count == sync_after_warmup,
			"One-day season step %d: date %s with no synchronous sun_events (sync count %d, warm-up %d)" % [step + 1, str(date_now), _world._day_events_sync_count, sync_after_warmup])
		wait_frames = 0
		while _world._day_prefetch_task != 0 and not WorkerThreadPool.is_task_completed(_world._day_prefetch_task) and wait_frames < 600:
			await process_frame
			wait_frames += 1
		# Second sample after completion (the production cadence):
		# publishes a date deferred in this step and starts the
		# following lookahead, which the next step then finds ready.
		_world._refresh_day_light(true)
		wait_frames = 0
		while _world._day_prefetch_task != 0 and not WorkerThreadPool.is_task_completed(_world._day_prefetch_task) and wait_frames < 600:
			await process_frame
			wait_frames += 1
	_check(wait_frames < 600, "Steady-state lookahead prefetch completes each step")
	# Fast key change (position) while a worker task still runs:
	# the last desired prefetch starts right after the old task
	# completes (desired key remembered, probed non-blockingly).
	_world.sky_state.latitude_deg = 48.25
	_world._refresh_day_light(true)
	var old_task: int = _world._day_prefetch_task
	_check(old_task != 0 and not WorkerThreadPool.is_task_completed(old_task), "Lookahead task is running at the new place for the position-change case")
	if old_task != 0 and not WorkerThreadPool.is_task_completed(old_task):
		_world.sky_state.latitude_deg = 49.0
		_world._refresh_day_light(true)
		var desired_key: String = _world._day_key_for_date(_world._shift_date(time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky()), 2))
		var pump_frames := 0
		while _world._day_prefetch_key != desired_key and pump_frames < 600:
			_world._refresh_day_light(true)
			await process_frame
			pump_frames += 1
		_check(_world._day_prefetch_key == desired_key and _world._day_prefetch_task != 0 and _world._day_prefetch_task != old_task,
			"Desired prefetch starts right after the old task completes (%d frames)" % pump_frames)
		_world._day_events_key = ""
		_world._refresh_day_light(true)
	# Manual phase pick and day rollover while the lookahead is
	# held back: both publish the correct date in the same step
	# (synchronous neighbour), JD monotonic, no skipped date.
	_world._day_prefetch_hold = true
	_world._season_auto_remaining -= interval_seconds / 92.0
	var pick_sync0: int = _world._day_events_sync_count
	_world._set_day_phase("night")
	var pick_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var pick_events: Dictionary = _world._events_for_date(pick_date)
	var pick_bounds: Array = time.cycle_boundaries(_world._events_for_date(_world._shift_date(pick_date, -1)), pick_events, _world._events_for_date(_world._shift_date(pick_date, 1)))
	var pick_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world._day_events_key == _world._day_key_for_date(pick_date) and _world._day_events_sync_count == pick_sync0 + 1
		and not pick_bounds.is_empty() and absf((pick_jd - (float(pick_bounds[0]) - 5400.0 / 86400.0)) * 86400.0) < 1.0,
		"Manual Night pick with held prefetch publishes the new date at its anchor (sync +%d, key %s vs %s)" % [_world._day_events_sync_count - pick_sync0, _world._day_events_key, _world._day_key_for_date(pick_date)])
	_world.set_day_auto(true, 10)
	_world._day_progress = 0.999
	time.set_clock_progress(0.999)
	_world._refresh_day_light(true)
	var roll_date0: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var roll_jd0: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var roll_sync0: int = _world._day_events_sync_count
	_world.advance_day_clock(6.0)
	var roll_date1: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var roll_jd1: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(roll_date1 == _world._shift_date(roll_date0, 1) and _world._day_events_key == _world._day_key_for_date(roll_date1)
		and _world._day_events_sync_count == roll_sync0 + 1 and roll_jd1 > roll_jd0 and (roll_jd1 - roll_jd0) * 86400.0 < 7200.0,
		"Day rollover with held prefetch publishes the next date atomically (sync +%d, step %.1f s)" % [_world._day_events_sync_count - roll_sync0, (roll_jd1 - roll_jd0) * 86400.0])
	_world._day_prefetch_hold = false
	_world.set_day_auto(false)
	_world.season_cycle_override_seconds = previous_override
	_world._set_season_auto(false)
	_world._set_season("summer")
	_world._day_events_key = ""
	_world._refresh_day_light(true)
