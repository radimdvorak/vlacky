extends SceneTree
## Visual renders of the astronomical sky (Etapa I) from the real game.
## Needs a real renderer (not --headless):
##   godot --path <project> --resolution 1600x900 --script res://tools/astronomical_sky_capture.gd -- --output=<folder> [--only=modes]
## --only=modes runs just the Day/Evening/Night section (legacy runs).
## Default output: %TEMP%\vlacky-astronomical-sky-renders. The world runs
## with persistence off (as in tests), the simulation is paused, every 3D
## shot uses model_lod_enabled = true, and the sky state is deterministic
## (custom date/time per season at 22:30 local). Shots: four seasons at
## Night, classic vs astronomical Night, cab view, low horizon view, the
## three style presets, the north/Polaris view, and Day/Evening/Night in
## both 3D and 2D from the same world and camera.

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")

var destination := ""
var only_filter := ""
var world
var sky_state

# season -> [month, day, utc_offset_minutes] at 22:30 local, year 2026.
const SEASON_DATES := {
	"spring": [4, 15, 120],
	"summer": [7, 15, 120],
	"autumn": [10, 15, 120],
	"winter": [1, 15, 60],
}


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			destination = arg.trim_prefix("--output=")
		elif arg.begins_with("--only="):
			only_filter = arg.trim_prefix("--only=")
	if destination.is_empty():
		destination = OS.get_environment("TEMP").path_join("vlacky-astronomical-sky-renders")
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = Vector2i(1600, 900)
	sky_state = world.sky_state
	_populate_capture_world()
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	print("World: %d tracks, %d trains, %d features" % [world._tracks.size(), world._trains.size(), world._features.size()])

	# --only=modes fast path for the 0.38.0-vs-II legacy comparison
	# (tools/asky2_final_set.ps1): the Day/Evening/Night section below,
	# run standalone at its unchanged camera and summer 22:30 sky.
	if only_filter == "modes":
		world._set_season("summer")
		world.world_state.notify_edited()
		await _frames(10)
		world.set_view_mode(1)
		await _ready_3d()
		_enter_3d()
		_setup_sky("summer", "astronomical")
		_frame_landscape(-2.97, 22.0, 0.02)
		for phase in ["day", "evening", "night"]:
			world._set_day_phase(phase)
			_snap_sky()
			await _frames(6)
			await _shot("mode_" + phase + "_3d")
		world._toolbar.visible = true
		world.view_mode.set_mode(0)
		for phase in ["day", "evening", "night"]:
			world._set_day_phase(phase)
			await _frames(6)
			await _shot("mode_" + phase + "_2d")
		for player in world.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
		world.queue_free()
		await process_frame
		print("Astronomical sky renders written to ", destination)
		quit()
		return

	# Four seasons at Night, same camera (3D overview looking south-east:
	# winter shows Orion+Sirius, spring Leo/Arcturus, summer the Summer
	# Triangle, autumn Pegasus — sky fills the upper ~60 % of the frame).
	world._set_day_phase("night")
	for season in ["spring", "summer", "autumn", "winter"]:
		await _season_night(season)
		await _shot(season)

	# Classic vs astronomical at the same summer night.
	world._set_season("summer")
	world.world_state.notify_edited()
	_setup_sky("summer", "classic")
	await _frames(6)
	await _shot("classic")
	_setup_sky("summer", "astronomical")
	await _frames(6)
	await _shot("astronomical")
	# Shader-free standard-material fallback at the same instant/camera.
	await _await_view()
	var sky_node = world.view_mode.view.astronomical_sky
	var prev_kind: String = sky_node.renderer_kind
	sky_node.set_renderer_kind("standard")
	_snap_sky()
	await _frames(6)
	await _shot("fallback_standard")
	sky_node.set_renderer_kind(prev_kind)
	_snap_sky()

	# Cab view looking up at the sky (fixture train).
	if world._trains.size() > 0:
		world._select_tool(Main.Toolbar.Action.HAND)
		world.set_view_mode(1)
		await _ready_3d()
		_enter_3d()
		var train_id: int = world._trains[0].cars[0].get_instance_id()
		world.view_mode.set_mode(2, train_id)
		await _frames(10)
		world.view_mode._look_pitch = deg_to_rad(34.0)
		world.view_mode._update_camera(0.0)
		await _frames(6)
		await _shot("cab_view")
		# Due north from the cab, pitched up: Polaris and the Big Dipper.
		world.view_mode._look_pitch = deg_to_rad(38.0)
		world.view_mode._look_yaw = -PI / 2.0 - world.view_mode._cab_angle
		world.view_mode._update_camera(0.0)
		await _frames(6)
		await _shot("north_polaris")
	else:
		print("SKIP cab_view/north_polaris: the world has no train")

	# Low horizon view: landscape, lit houses/lamps and the sky above.
	world.set_view_mode(1)
	await _ready_3d()
	_enter_3d()
	_frame_landscape(0.8, 20.0, 0.30)
	await _frames(6)
	await _shot("horizon_view")

	# Three style presets at the same summer night.
	_frame_landscape(-2.97, 22.0, 0.02)
	for preset in ["subtle", "storybook", "vivid"]:
		sky_state.style_preset = preset
		_snap_sky()
		await _frames(5)
		await _shot("style_" + preset)
	sky_state.style_preset = "storybook"

	# Day vs Evening vs Night, same world and camera, 3D then 2D.
	_frame_landscape(-2.97, 22.0, 0.02)
	for phase in ["day", "evening", "night"]:
		world._set_day_phase(phase)
		_snap_sky()
		await _await_ground_settled()
		await _shot("mode_" + phase + "_3d")
	world._toolbar.visible = true
	world.view_mode.set_mode(0)
	for phase in ["day", "evening", "night"]:
		world._set_day_phase(phase)
		await _frames(6)
		await _shot("mode_" + phase + "_2d")

	# II-B Sun/Moon discs: six phases, styles A/B/C, day Moon, sunrise and
	# sunset, the shader-free fallback and weather attenuation, all framed
	# from the cab toward the true SunMoon azimuth/altitude of the instant.
	await _body_shots()
	await _glint_shots()
	await _village_shots()
	await _auto_shots()

	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	print("Astronomical sky renders written to ", destination)
	quit()


## II-B body shots from the cab. Instants were found with SunMoon (the
## probe scan in the II-B report): moon above the horizon, sun below it
## (except the intentional day/new-moon shots). Each shot prints the true
## alt/az/k it framed, so the log is the evidence for the framing.
func _body_shots() -> void:
	if world._trains.size() == 0:
		print("SKIP body shots: the world has no train")
		return
	world._set_season("summer")
	world.world_state.notify_edited()
	world._select_tool(Main.Toolbar.Action.HAND)
	world.set_view_mode(1)
	await _ready_3d()
	_enter_3d()
	var train_id: int = world._trains[0].cars[0].get_instance_id()
	world.view_mode.set_mode(2, train_id)
	await _frames(10)
	# [name, year, month, day, hour, minute, offset, phase, target, pitch]
	var shots := [
		["moon_new_day", 2026, 2, 17, 10, 15, 60, "day", "moon", -6.0],
		["moon_wax_crescent", 2026, 1, 21, 18, 0, 60, "night", "moon", -6.0],
		["moon_first_quarter", 2026, 3, 25, 18, 30, 60, "night", "moon", -12.0],
		["moon_full", 2026, 2, 1, 19, 15, 60, "night", "moon", -7.0],
		["moon_last_quarter", 2026, 3, 11, 6, 0, 60, "night", "moon", -5.0],
		["moon_wane_crescent", 2026, 5, 14, 4, 45, 120, "night", "moon", -4.0],
		["moon_day", 2026, 2, 24, 12, 30, 60, "day", "moon", -6.0],
	]
	for spec in shots:
		await _body_shot(spec[0], spec[1], spec[2], spec[3], spec[4], spec[5], spec[6], spec[7], spec[8], spec[9])
	# Style variants A/B/C at the same full-moon instant (default B again).
	sky_state.moon_style = "A"
	await _body_shot("moon_full_style_a", 2026, 2, 1, 19, 15, 60, "night", "moon", -7.0)
	sky_state.moon_style = "C"
	await _body_shot("moon_full_style_c", 2026, 2, 1, 19, 15, 60, "night", "moon", -7.0)
	sky_state.moon_style = "B"
	await _body_shot("moon_full_style_b", 2026, 2, 1, 19, 15, 60, "night", "moon", -7.0)
	sky_state.moon_style = "C"
	await _body_shot("moon_wax_crescent_c", 2026, 1, 21, 18, 0, 60, "night", "moon", -6.0)
	sky_state.moon_style = "B"
	# Shader-free fallback at the same instant.
	await _await_view()
	var sky_node = world.view_mode.view.astronomical_sky
	var prev_kind2: String = sky_node.renderer_kind
	sky_node.set_renderer_kind("standard")
	await _body_shot("moon_full_fallback", 2026, 2, 1, 19, 15, 60, "night", "moon", -7.0)
	sky_node.set_renderer_kind(prev_kind2)
	# Sunrise and sunset from SunMoon.sun_events (disc just clear of / on
	# the horizon), framed on the Sun itself.
	var events = SunMoon.sun_events(2026, 7, 15, 49.0, 16.0, 120, true)
	await _sun_event_shot("sun_sunrise", float(events["sunrise_jd_utc"]) + 6.0 / 1440.0, "day")
	await _sun_event_shot("sun_sunset", float(events["sunset_jd_utc"]) - 4.0 / 1440.0, "evening")
	# Morning (II-C phase): the sunrise disc and a waning crescent just
	# before sunrise, framed from the cab like the night shots. These go
	# through day_auto so the derived sample (phase, twilight, moonlight)
	# comes from the true Sun altitude at the pinned instant instead of
	# the manual-phase fallback.
	await _auto_sun_event_shot("morning_sun", float(events["sunrise_jd_utc"]) + 6.0 / 1440.0)
	await _auto_body_shot("morning_moon", 2026, 5, 14, 4, 45, 120, 2026, 5, 14, 3, 15, 120, "moon", -4.0)
	# Weather attenuation of the discs at the full-moon instant.
	for weather in ["rain", "fog", "snow"]:
		world._set_weather(weather)
		await _body_shot("moon_full_" + weather, 2026, 2, 1, 19, 15, 60, "night", "moon", -7.0)
	world._set_weather("clear")
	_snap_sky()


func _body_shot(name: String, year: int, month: int, day: int, hour: int, minute: int, offset: int, phase: String, target: String, pitch_offset: float) -> void:
	world._set_day_phase(phase)
	# The manual day/night samples would carry the game-date anchor's
	# Moon; clear the sample so the bodies use the phase fallback at the
	# pinned custom instant instead.
	world.world_state.day_light_sample = {}
	sky_state.sky_mode = "astronomical"
	sky_state.set_custom_datetime(year, month, day, hour, minute, 0.0, offset)
	_snap_sky()
	var jd: float = sky_state.resolve_jd_utc()
	var moon_state = SunMoon.moon_state(jd, 49.0, 16.0)
	var sun_state = SunMoon.sun_state(jd, 49.0, 16.0)
	var focus: Dictionary = moon_state if target == "moon" else sun_state
	print("BODY %s jd=%.5f malt=%.1f maz=%.1f k=%.3f salt=%.1f saz=%.1f" % [name, jd, float(moon_state["alt_deg"]), float(moon_state["az_deg"]), float(moon_state["k"]), float(sun_state["alt_deg"]), float(sun_state["az_deg"])])
	world.view_mode._look_yaw = deg_to_rad(float(focus["az_deg"])) - PI / 2.0 - world.view_mode._cab_angle
	world.view_mode._look_pitch = deg_to_rad(clampf(float(focus["alt_deg"]) + pitch_offset, -60.0, 78.0)) - world.view_mode._cab_pitch
	world.view_mode._update_camera(0.0)
	await _frames(6)
	await _shot(name)


## Sun disc shot at a UTC JD: converts to the civil custom fields at
## CEST (+120) and frames the Sun a few degrees below its exact height so
## the horizon sits in the lower frame.
func _sun_event_shot(name: String, jd_utc: float, phase: String) -> void:
	var fields := SkyMath.calendar_from_julian_date(jd_utc + 120.0 / 1440.0)
	await _body_shot(name, int(fields["year"]), int(fields["month"]), int(fields["day"]), int(fields["hour"]), int(fields["minute"]), 120, phase, "sun", -3.0)


## Body shot driven by day_auto (II-C): prime the sampler 90 minutes
## earlier (lower Sun) so the derived travel direction reads rising,
## then pin the target instant; the sample phase/twilight/moonlight at
## the target is printed as evidence. Manual phase shots cannot do
## this: their sample is anchored to the game date, not the instant.
func _auto_body_shot(name: String, year: int, month: int, day: int, hour: int, minute: int, offset: int, p_year: int, p_month: int, p_day: int, p_hour: int, p_minute: int, p_offset: int, target: String, pitch_offset: float) -> void:
	world.set_day_auto(true)
	sky_state.sky_mode = "astronomical"
	sky_state.set_custom_datetime(p_year, p_month, p_day, p_hour, p_minute, 0.0, p_offset)
	world._day_sample_timer = 999.0
	await _frames(10)
	sky_state.set_custom_datetime(year, month, day, hour, minute, 0.0, offset)
	world._day_sample_timer = 999.0
	await _frames(12)
	print("AUTO-BODY %s sample phase=%s twilight=%.2f lights_on=%s moon_light=%.3f" % [name, str(world.world_state.day_light_sample.get("phase", "?")), float(world.world_state.day_light_sample.get("twilight_factor", -1.0)), str(world.world_state.lights_on), float(world.world_state.day_light_sample.get("moon_light", -1.0))])
	var sky = world.view_mode.view.astronomical_sky
	if sky != null:
		sky.snap_to(world.world_state)
	var jd: float = sky_state.resolve_jd_utc()
	var moon_state = SunMoon.moon_state(jd, 49.0, 16.0)
	var sun_state = SunMoon.sun_state(jd, 49.0, 16.0)
	var focus: Dictionary = moon_state if target == "moon" else sun_state
	print("BODY %s jd=%.5f malt=%.1f maz=%.1f k=%.3f salt=%.1f saz=%.1f" % [name, jd, float(moon_state["alt_deg"]), float(moon_state["az_deg"]), float(moon_state["k"]), float(sun_state["alt_deg"]), float(sun_state["az_deg"])])
	world.view_mode._look_yaw = deg_to_rad(float(focus["az_deg"])) - PI / 2.0 - world.view_mode._cab_angle
	world.view_mode._look_pitch = deg_to_rad(clampf(float(focus["alt_deg"]) + pitch_offset, -60.0, 78.0)) - world.view_mode._cab_pitch
	world.view_mode._update_camera(0.0)
	await _frames(6)
	await _shot(name)
	world.set_day_auto(false)


func _auto_sun_event_shot(name: String, jd_utc: float) -> void:
	var fields := SkyMath.calendar_from_julian_date(jd_utc + 120.0 / 1440.0)
	var prime := SkyMath.calendar_from_julian_date(jd_utc - 90.0 / 1440.0 + 120.0 / 1440.0)
	await _auto_body_shot(name, int(fields["year"]), int(fields["month"]), int(fields["day"]), int(fields["hour"]), int(fields["minute"]), 120, int(prime["year"]), int(prime["month"]), int(prime["day"]), int(prime["hour"]), int(prime["minute"]), 120, "sun", -3.0)


## II-E lake shots: a real lake (plus a boat for the occlusion check) on
## the capture world, the February full Moon over it in summer, then the
## same instant frozen in winter. The camera sits west of the lake looking
## east across the water toward the Moon's azimuth, where the analytic
## glitter path falls.
func _glint_shots() -> void:
	var lake := PackedVector2Array()
	for i in 28:
		var angle := TAU * float(i) / 28.0
		lake.append(Vector2(1050, 430) + Vector2(cos(angle) * 95.0, sin(angle) * 58.0))
	world._streams.lakes.append(lake)
	world._streams.refresh()
	world._place_boat(Vector2(1050, 430))
	print("GLINT lake added, boats=", world._boats.size())
	world.world_state.notify_edited()
	world._set_weather("clear")
	world._set_season("summer")
	world.set_view_mode(1)
	await _ready_3d()
	_enter_3d()
	await _frames(30)
	world._set_day_phase("night")
	sky_state.sky_mode = "astronomical"
	sky_state.set_custom_datetime(2026, 2, 1, 19, 15, 0.0, 60)
	_snap_sky()
	await _frame_glint_lake()
	await _frames(8)
	await _shot("lake_glint_full")
	world._set_season("winter")
	world.world_state.notify_edited()
	await _frames(40)
	_snap_sky()
	await _frame_glint_lake()
	await _frames(8)
	await _shot("lake_glint_frozen")
	world._set_season("summer")
	world.world_state.notify_edited()
	await _frames(20)


func _frame_glint_lake() -> void:
	var jd: float = sky_state.resolve_jd_utc()
	var moon_state = SunMoon.moon_state(jd, 49.0, 16.0)
	print("GLINT frame malt=%.1f maz=%.1f k=%.3f" % [float(moon_state["alt_deg"]), float(moon_state["az_deg"]), float(moon_state["k"])])
	var mode = world.view_mode
	mode._yaw = -deg_to_rad(float(moon_state["az_deg"]))
	mode.landscape_lift = 0.07
	mode._focus = mode.View.point(Vector2(1020, 430), 0.4)
	mode._distance = 9.0
	mode._update_camera(0.0)


## A dense village along the straight track for the II-D3D night shots:
## two rows of houses with lamps between them, built only for the last
## section so earlier shots keep their baselines.
func _populate_dense_village() -> void:
	for i in 13:
		var x := 700.0 + float(i) * 62.0
		_village_place(Main.Toolbar.Action.TOWNHOUSE if i % 2 == 0 else Main.Toolbar.Action.COTTAGE, Vector2(x, 585))
		_village_place(Main.Toolbar.Action.COTTAGE if i % 2 == 0 else Main.Toolbar.Action.TOWNHOUSE, Vector2(x + 30.0, 695))
		if i % 2 == 0:
			_village_place(Main.Toolbar.Action.LAMP, Vector2(x + 18.0, 618))
			_village_place(Main.Toolbar.Action.LAMP, Vector2(x + 48.0, 662))
	world._select_tool(Main.Toolbar.Action.HAND)
	world.world_state.notify_edited()
	print("VILLAGE features=", world._features.size())


func _village_place(action: int, at: Vector2) -> void:
	world._select_tool(action)
	world._begin_feature(at)
	world._finish_feature()


## II-D3D shots: the dense village by night (overview + cab), with the
## same overview at evening and day so the preserved phases can be
## compared pixel-wise against the night change.
func _village_shots() -> void:
	_populate_dense_village()
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	world.set_view_mode(1)
	await _ready_3d()
	_enter_3d()
	await _frames(30)
	_frame_landscape(0.0, 13.0, 0.38)
	sky_state.sky_mode = "astronomical"
	sky_state.set_custom_datetime(2026, 2, 1, 19, 15, 0.0, 60)
	world._set_day_phase("night")
	_snap_sky()
	await _await_ground_settled()
	await _shot("village_night")
	world._set_day_phase("evening")
	_snap_sky()
	await _await_ground_settled()
	await _shot("village_evening")
	world._set_day_phase("day")
	_snap_sky()
	await _await_ground_settled()
	await _shot("village_day")
	world._set_day_phase("night")
	_snap_sky()
	await _frames(4)
	var train_id: int = world._trains[0].cars[0].get_instance_id()
	world.view_mode.set_mode(2, train_id)
	await _frames(10)
	world.view_mode._look_yaw = deg_to_rad(270.0) - PI / 2.0 - world.view_mode._cab_angle
	world.view_mode._look_pitch = deg_to_rad(-8.0) - world.view_mode._cab_pitch
	world.view_mode._update_camera(0.0)
	await _frames(6)
	await _shot("village_cab_night")
	world.view_mode.set_mode(0)


## II-C automatic cycle shots: day_auto derives the phase from the sky
## instant (summer evening dusk, then deep night) with no manual phase
## set; the log prints each derived sample phase/twilight as evidence.
func _auto_shots() -> void:
	world.set_day_auto(true)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	sky_state.sky_mode = "astronomical"
	world.set_view_mode(1)
	await _ready_3d()
	_enter_3d()
	_frame_landscape(-2.97, 26.0, 0.55)
	# Resume Main's DayLight sampler (held off by _snap_sky) and prime the
	# travel direction with a dusk instant before the evening still, so
	# the derived phase reads falling, not the previous shot's rising.
	# Timer 999 forces a sample on the next frame (0.25 s throttle).
	world._day_sample_timer = 999.0
	sky_state.set_custom_datetime(2026, 7, 15, 20, 30, 0.0, 120)
	await _frames(10)
	sky_state.set_custom_datetime(2026, 7, 15, 21, 15, 0.0, 120)
	world._day_sample_timer = 999.0
	await _frames(12)
	print("AUTO evening sample phase=%s blend=%s twilight=%.2f lights_on=%s salt=%.1f rising=%s day_phase=%s" % [str(world.world_state.day_light_sample.get("phase", "?")), str(world.world_state.day_light_sample.get("phase_blend", {})), float(world.world_state.day_light_sample.get("twilight_factor", -1.0)), str(world.world_state.lights_on), float(SunMoon.sun_state(sky_state.resolve_jd_utc(), 49.0, 16.0)["alt_deg"]), str(world._sun_rising_prev), world.world_state.day_phase])
	await _shot("auto_evening")
	sky_state.set_custom_datetime(2026, 7, 15, 23, 30, 0.0, 120)
	world._day_sample_timer = 999.0
	await _frames(12)
	print("AUTO night sample phase=%s twilight=%.2f lights_on=%s" % [str(world.world_state.day_light_sample.get("phase", "?")), float(world.world_state.day_light_sample.get("twilight_factor", -1.0)), str(world.world_state.lights_on)])
	await _shot("auto_night")
	world.set_day_auto(false)


## A small lit settlement on the empty fresh world: one straight track with
## a train, houses and a lamp, built through the game's own placement APIs
## (the benchmark fixture assumes a populated saved world instead).
func _populate_capture_world() -> void:
	world.record_object_history = false
	var track = Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(250, 640))
	curve.add_point(Vector2(1750, 640))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._place_train(Vector2(850, 640))
	for spec in [[Main.Toolbar.Action.COTTAGE, Vector2(520, 505)], [Main.Toolbar.Action.TOWNHOUSE, Vector2(900, 500)], [Main.Toolbar.Action.COTTAGE, Vector2(1250, 510)], [Main.Toolbar.Action.LAMP, Vector2(700, 590)], [Main.Toolbar.Action.LAMP, Vector2(1100, 590)]]:
		world._select_tool(spec[0])
		world._begin_feature(spec[1])
		world._finish_feature()
	world._select_tool(Main.Toolbar.Action.HAND)
	world.world_state.notify_edited()
	print("Capture world: %d tracks, %d trains, %d features" % [world._tracks.size(), world._trains.size(), world._features.size()])


## Deterministic custom sky time for a season (22:30 local) and sky mode.
func _setup_sky(season: String, mode: String) -> void:
	var date: Array = SEASON_DATES[season]
	sky_state.sky_mode = mode
	sky_state.set_custom_datetime(2026, int(date[0]), int(date[1]), 22, 30, 0.0, int(date[2]))
	_snap_sky()


func _season_night(season: String) -> void:
	world._set_season(season)
	world.world_state.notify_edited()
	await _frames(4)
	world.set_view_mode(1)
	await _ready_3d()
	_enter_3d()
	_setup_sky(season, "astronomical")
	_frame_landscape(-2.97, 22.0, 0.02)
	await _frames(6)


## Frames the fixture settlement (tracks/trains near 2D (1050, 620)) with
## the overview camera at a chosen yaw, distance and lift.
func _frame_landscape(yaw: float, distance: float, lift: float) -> void:
	var mode = world.view_mode
	mode._yaw = yaw
	mode.landscape_lift = lift
	mode._focus = mode.View.point(Vector2(1050, 620), 1.2)
	mode._distance = distance
	mode._update_camera(0.0)


## First 3D entry of the session: force model LOD on (rule for every 3D
## render in this project) and hide the controls for clean sky shots.
func _enter_3d() -> void:
	world.view_mode.view.model_lod_enabled = true
	for arg in OS.get_cmdline_user_args():
		if arg == "--soft-daylight=off":
			world.view_mode.view.soft_daylight = false
	world._toolbar.visible = false
	world.view_mode._controls.visible = false


func _snap_sky() -> void:
	if world.view_mode == null or world.view_mode.view == null:
		return
	# II-C manual phases anchor the clock to the game date's phase window,
	# which would override the capture's custom instants. Clear the
	# anchor (custom JD wins again) and hold Main's 0.25 s DayLight
	# sampler off so it cannot re-anchor mid-still; the auto section
	# re-enables it explicitly.
	sky_state.time.set_clock_events("", {})
	sky_state.time._manual_anchor_jd = 0.0
	world._day_sample_timer = -9999.0
	var sky = world.view_mode.view.astronomical_sky
	if sky != null:
		sky.snap_to(world.world_state)


func _ready_3d() -> void:
	for i in 300:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing:
			return
	push_error("3D view did not finish preparing")


func _shot(name: String) -> void:
	await _frames(2)
	var image := root.get_texture().get_image()
	var path := destination.path_join(name + ".png")
	var error := image.save_png(path)
	print("%s %s %s" % [name, image.get_size(), "OK" if error == OK else "ERROR %d" % error])


## Waits until the sliced ground-shadow build finishes (tiles stream in
## over many frames; a fixed frame count races it on slower frames, which
## showed the flat plate box instead of the textured tiles).
func _await_ground_settled() -> void:
	var view = world.view_mode.view
	if view != null:
		for i in 1800:
			var deferred: bool = bool(view.get("ground_shadows_deferred"))
			var pending: bool = bool(view.ground_shadows.get("pending"))
			if not deferred and not pending:
				break
			await process_frame
	await _frames(3)


## Waits until a 3D view exists (a rebuild frees and recreates it; reading
## it mid-swap aborts the capture coroutine on a Nil access).
func _await_view() -> void:
	for i in 900:
		if world.view_mode != null and world.view_mode.view != null:
			return
		await process_frame
	push_error("3D view never appeared")


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
