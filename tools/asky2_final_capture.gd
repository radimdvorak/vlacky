extends SceneTree
## One-command final visual set for Astronomical Sky II (Etapa II review):
## a single dense village (track + train + station, houses with windows and
## lamps, road + cars, a pond lake with a boat and a pier) shot at 1600x900
## in fixed groups -- G1 Moon phases from the cab (styles A/B/C at the full
## Moon and the waxing crescent), G2 Morning/Day/Evening/Night in 3D and 2D,
## G3 night lighting (new vs full Moon in 3D/2D, cab in the village, lake
## glint + frozen lake, winter snow, fog/rain/snowfall at night, shader vs
## shader-free standard renderer), G4 summer/winter solstice Sun at noon
## and sunset plus hourly fixed-camera path frames, and G5 (optional) a
## 20-minute-step summer day sequence for a timelapse video. The 0.38.0 pair
## is NOT shot here: tools/astronomical_sky_capture.gd --only=modes in this
## branch and the same tool at a514c18 give the legacy-vs-II comparison at
## an unchanged camera (see tools/asky2_final_set.ps1).
## Needs a real renderer (not --headless):
##   godot --path <project> --resolution 1600x900 \
##     --script res://tools/asky2_final_capture.gd -- \
##     --output=<folder> [--only=g1|g2|g3|g4|g5]
## Default output: %TEMP%\vlacky-asky2-final\raw. Every 3D shot uses
## view.model_lod_enabled = true (project rule); traffic stays paused
## while the sky clock is unfreezed and each custom instant is forced
## and verified per shot (a frame whose effective JD differs from the
## desired one by over a minute is rejected, never saved). Custom
## instants were verified with tools/asky2_sunmoon_probe.gd; the
## PIN/BODY/AUTO log lines print the true JD, altitude, azimuth and
## illumination each shot framed. Group g3f (in the full run) shoots
## the shader-free fallback twins in a fresh standard-first scene.

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")

const LAT := 49.0
const LON := 16.0
const FULL_MOON := [2026, 2, 1, 19, 15, 60]
const NEW_MOON_NIGHT := [2026, 2, 17, 22, 0, 60]

var destination := ""
var only := ""
var world
var sky_state
var atmosphere
## Desired UTC JD of the pinned instant being framed (0 = no gate, the
## 2D preview shots). _shot refuses to save a frame whose effective JD
## differs by more than one minute (review P1: the paused clock froze
## every custom instant at the pause moment).
var _desired_jd := 0.0
var _rejected := 0


func _initialize() -> void:
	run.call_deferred()


func _wanted(group: String) -> bool:
	return only.is_empty() or only == group


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			destination = arg.trim_prefix("--output=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if destination.is_empty():
		destination = OS.get_environment("TEMP").path_join("vlacky-asky2-final").path_join("raw")
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = Vector2i(1600, 900)
	sky_state = world.sky_state
	_populate_village()
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	atmosphere = _find_atmosphere()
	print("FINAL world: %d tracks, %d trains, %d features, %d cars, %d boats, lakes=%d" % [
		world._tracks.size(), world._trains.size(), world._features.size(),
		world._cars.size(), world._boats.size(), world._streams.lakes.size()])
	if _wanted("g1"):
		await _g1_moon_phases()
	if _wanted("g2"):
		await _g2_day_phases()
	if _wanted("g3"):
		await _g3_night_lighting()
	if _wanted("g4"):
		await _g4_seasons()
	if _wanted("g5"):
		await _g5_day_sequence()
	if _wanted("g3f"):
		await _g3_fallback_session()
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	print("Final set renders written to ", destination, " rejected=", _rejected)
	quit(1 if _rejected > 0 else 0)


## The one dense village shared by every group, built through the game's
## own placement APIs (same snippets as tools/astronomical_sky_capture.gd
## and tools/day_palette_2d_capture.gd merged): straight track with a
## train, a station on the track, two rows of houses with lamps between
## the road and the track, a road with two cars, and a pond lake with a
## boat and tried pier placements. Placement results are logged per kind
## so a rejected station/pier is visible in the run log.
func _populate_village() -> void:
	world.record_object_history = false
	var track = Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(250, 640))
	curve.add_point(Vector2(1750, 640))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	# The train stands at the west end (320, 640): from the middle of the
	# dense rows the houses occlude low Moon azimuths in G1, while from
	# here every phase direction is open and the G3 cab shots look east
	# into the village.
	world._place_train(Vector2(320, 640))
	# Stations have their own placement API (Main._begin_station_placement);
	# _begin_feature with the STATION tool errors on the FEATURE_ACTIONS
	# lookup (main.gd _begin_feature), so stations go through this path.
	world._select_tool(Main.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(1120, 640))
	world._update_station_preview(Vector2(1120, 640))
	world._finish_station_placement()
	if world._all_stations().is_empty():
		world._select_tool(Main.Toolbar.Action.SMALL_STATION)
		world._begin_station_placement(Vector2(1120, 640))
		world._update_station_preview(Vector2(1120, 640))
		world._finish_station_placement()
	print("FINAL stations=", world._all_stations().size())
	world._roads.replace([PackedVector2Array([Vector2(220, 430), Vector2(1780, 430)])])
	world._select_tool(Main.Toolbar.Action.CAR)
	world._place_car(Vector2(660, 430))
	world._place_car(Vector2(1240, 430))
	var lake := PackedVector2Array()
	for i in 28:
		var angle := TAU * float(i) / 28.0
		lake.append(Vector2(1420, 250) + Vector2(cos(angle) * 190.0, sin(angle) * 105.0))
	world._streams.lakes.append(lake)
	world._streams.refresh()
	# Pier first (Pier.place_near snaps to the nearest bank within reach
	# and rejects sites whose berth is not in safe boat water -- the nav
	# parts are eroded by the 43.5-unit hull radius, so a short-axis bank
	# fails and the long south bank is used; a second far drag point is
	# itself out of bank reach and invalidates the preview, so begin at
	# the bank and finish immediately), then the boat at the centre.
	for pier_at in [Vector2(1420, 362), Vector2(1232, 250), Vector2(1420, 138)]:
		if _kind_count("pier") > 0:
			break
		world._select_tool(Main.Toolbar.Action.PIER)
		world._begin_feature(pier_at)
		print("PIER try at=", pier_at, " valid=", world._feature_valid, " access_empty=", world._feature_preview.access().is_empty())
		world._finish_feature()
	print("FINAL piers=", _kind_count("pier"))
	world._place_boat(Vector2(1420, 250))
	for i in 13:
		var x := 560.0 + float(i) * 68.0
		_place(Main.Toolbar.Action.TOWNHOUSE if i % 2 == 0 else Main.Toolbar.Action.COTTAGE, Vector2(x, 585))
		_place(Main.Toolbar.Action.COTTAGE if i % 2 == 0 else Main.Toolbar.Action.TOWNHOUSE, Vector2(x + 34.0, 695))
		if i % 2 == 0:
			_place(Main.Toolbar.Action.LAMP, Vector2(x + 18, 618))
			_place(Main.Toolbar.Action.LAMP, Vector2(x + 48, 662))
	_place(Main.Toolbar.Action.FARM, Vector2(340, 515))
	_place(Main.Toolbar.Action.LAMP, Vector2(480, 465))
	_place(Main.Toolbar.Action.LAMP, Vector2(1330, 465))
	world._select_tool(Main.Toolbar.Action.HAND)
	world.world_state.notify_edited()
	var kinds := {}
	for feature in world._features:
		kinds[feature.kind] = int(kinds.get(feature.kind, 0)) + 1
	print("FINAL village kinds=", kinds)


func _place(action: int, at: Vector2) -> void:
	world._select_tool(action)
	world._begin_feature(at)
	world._finish_feature()


func _kind_count(kind: String) -> int:
	var count := 0
	for feature in world._features:
		if feature.kind == kind:
			count += 1
	return count


func _find_atmosphere():
	for node in world.find_children("*", "CanvasLayer", true, false):
		var script: Script = node.get_script()
		if script != null and script.resource_path == "res://scripts/atmosphere.gd":
			return node
	return null


func _set_preview(phase: String, moon_light: float) -> void:
	if atmosphere == null:
		return
	atmosphere.set("preview_phase", phase)
	atmosphere.set("preview_moon_light", moon_light)
	atmosphere.set("preview_variant", "storybook")


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


## The paused simulation freezes SkyTime at the pause instant, so the
## capture unfreezes only the sky clock (traffic and Main's periodic
## sampler stay stopped) and forces each pin explicitly. The effective
## JD is then verified against the desired one before every save.
func _unfreeze_sky_clock() -> void:
	sky_state.time.clock_paused = false
	sky_state.time.time_paused = false


func _desired_for(year: int, month: int, day: int, hour: int, minute: int, offset: int) -> float:
	_desired_jd = SkyMath.julian_date(year, month, day, hour, minute, 0.0, offset)
	return _desired_jd


func _jd_delta_min() -> float:
	if _desired_jd <= 0.0:
		return 0.0
	return absf(float(sky_state.resolve_jd_utc()) - _desired_jd) * 1440.0


## Manual-phase pin: the phase's forced sample at its anchor is
## discarded, the custom instant wins, and the sky snaps to it.
func _pin_manual_instant(phase: String, year: int, month: int, day: int, hour: int, minute: int, offset: int) -> void:
	world._set_day_phase(phase)
	world.world_state.day_light_sample = {}
	sky_state.sky_mode = "astronomical"
	sky_state.set_custom_datetime(year, month, day, hour, minute, 0.0, offset)
	_desired_for(year, month, day, hour, minute, offset)
	_unfreeze_sky_clock()
	_snap_sky()
	print("PIN manual %s desired_jd=%.5f effective_jd=%.5f delta_min=%.3f" % [phase, _desired_jd, float(sky_state.resolve_jd_utc()), _jd_delta_min()])


## Automatic pin: force Main's sampler at the custom instant (the
## periodic one never runs while paused) and snap the sky to it.
func _pin_auto_instant(year: int, month: int, day: int, hour: int, minute: int, offset: int) -> void:
	sky_state.sky_mode = "astronomical"
	sky_state.set_custom_datetime(year, month, day, hour, minute, 0.0, offset)
	_desired_for(year, month, day, hour, minute, offset)
	_unfreeze_sky_clock()
	world.set_day_auto(true)
	world._refresh_day_light(true)
	_snap_sky()
	print("PIN auto desired_jd=%.5f effective_jd=%.5f delta_min=%.3f phase=%s" % [_desired_jd, float(sky_state.resolve_jd_utc()), _jd_delta_min(), str(world.world_state.day_light_sample.get("phase", "?"))])


func _shot(name: String) -> void:
	await _frames(2)
	if _desired_jd > 0.0 and _jd_delta_min() > 1.0:
		_rejected += 1
		push_error("REJECT %s: effective JD %.5f differs from desired %.5f by %.1f min" % [name, float(sky_state.resolve_jd_utc()), _desired_jd, _jd_delta_min()])
		print("REJECT %s delta_min=%.1f" % [name, _jd_delta_min()])
		return
	var image := root.get_texture().get_image()
	var path := destination.path_join(name + ".png")
	var error := image.save_png(path)
	print("%s %s %s" % [name, image.get_size(), "OK" if error == OK else "ERROR %d" % error])


func _ready_3d() -> void:
	for i in 300:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing:
			return
	push_error("3D view did not finish preparing")


## First 3D entry of a switch: force model LOD (project rule for every 3D
## render) and hide the controls for clean shots.
func _enter_3d() -> void:
	world.view_mode.view.model_lod_enabled = true
	world._toolbar.visible = false
	world.view_mode._controls.visible = false


func _to_3d() -> void:
	world.set_view_mode(1)
	await _ready_3d()
	_enter_3d()


func _to_2d() -> void:
	_desired_jd = 0.0
	world._toolbar.visible = false
	world.view_mode.set_mode(0)
	await _frames(6)


## Manual-phase stills pin the custom instant: clear the II-C manual
## anchor (it would override the shot instant) and hold Main's sampler.
func _snap_sky() -> void:
	if world.view_mode == null or world.view_mode.view == null:
		return
	sky_state.time.set_clock_events("", {})
	sky_state.time._manual_anchor_jd = 0.0
	world._day_sample_timer = -9999.0
	var sky = world.view_mode.view.astronomical_sky
	if sky != null:
		sky.snap_to(world.world_state)


## The shared village overview (G2/G3/G4/G5): same focus/yaw/distance/lift
## in every shot of those groups.
func _frame_overview() -> void:
	var mode = world.view_mode
	mode._yaw = -2.97
	mode.landscape_lift = 0.22
	mode._focus = mode.View.point(Vector2(1050, 580), 1.2)
	mode._distance = 15.0
	mode._update_camera(0.0)


## The shared 2D layout camera: village centre (1000, 450) mid-frame.
func _frame_2d() -> void:
	world._camera.zoom = Vector2(0.92, 0.92)
	world._camera.position = Vector2(1000, 440) - Vector2(800, 450) / 0.92
	world._camera.force_update_scroll()


## West shore of the pond lake looking across the water toward the true
## Moon azimuth of the pinned instant (the analytic glint path).
func _frame_lake() -> void:
	var jd: float = sky_state.resolve_jd_utc()
	var moon_state = SunMoon.moon_state(jd, LAT, LON)
	print("LAKE frame malt=%.1f maz=%.1f k=%.3f" % [float(moon_state["alt_deg"]), float(moon_state["az_deg"]), float(moon_state["k"])])
	var mode = world.view_mode
	mode._yaw = -deg_to_rad(float(moon_state["az_deg"]))
	mode.landscape_lift = 0.07
	mode._focus = mode.View.point(Vector2(1330, 250), 0.4)
	mode._distance = 9.0
	mode._update_camera(0.0)


func _enter_cab() -> void:
	world._select_tool(Main.Toolbar.Action.HAND)
	await _to_3d()
	var train_id: int = world._trains[0].cars[0].get_instance_id()
	world.view_mode.set_mode(2, train_id)
	await _frames(10)


## Cab shot framed on a body at a pinned custom instant (pattern of
## tools/astronomical_sky_capture.gd _body_shot): prints the true
## alt/az/k of the instant as framing evidence.
func _body_shot(name: String, year: int, month: int, day: int, hour: int, minute: int, offset: int, phase: String, target: String, pitch_offset: float, yaw_offset_deg: float = 0.0) -> void:
	_pin_manual_instant(phase, year, month, day, hour, minute, offset)
	var jd: float = sky_state.resolve_jd_utc()
	var moon_state = SunMoon.moon_state(jd, LAT, LON)
	var sun_state = SunMoon.sun_state(jd, LAT, LON)
	var focus: Dictionary = moon_state if target == "moon" else sun_state
	print("BODY %s jd=%.5f malt=%.1f maz=%.1f k=%.3f salt=%.1f saz=%.1f" % [name, jd, float(moon_state["alt_deg"]), float(moon_state["az_deg"]), float(moon_state["k"]), float(sun_state["alt_deg"]), float(sun_state["az_deg"])])
	world.view_mode._look_yaw = deg_to_rad(float(focus["az_deg"]) + yaw_offset_deg) - PI / 2.0 - world.view_mode._cab_angle
	world.view_mode._look_pitch = deg_to_rad(clampf(float(focus["alt_deg"]) + pitch_offset, -60.0, 78.0)) - world.view_mode._cab_pitch
	world.view_mode._update_camera(0.0)
	await _frames(6)
	await _shot(name)


## Body shot at a UTC JD (solstice noon/sunset from SunMoon.sun_events).
func _jd_shot(name: String, jd_utc: float, offset: int, phase: String, target: String, pitch_offset: float, yaw_offset_deg: float = 0.0) -> void:
	var fields := SkyMath.calendar_from_julian_date(jd_utc + float(offset) / 1440.0)
	await _body_shot(name, int(fields["year"]), int(fields["month"]), int(fields["day"]), int(fields["hour"]), int(fields["minute"]), offset, phase, target, pitch_offset, yaw_offset_deg)


## Overview shot at a UTC JD (summer sunset above over the farmhouse
## roofline from the shared overview camera).
func _jd_overview_shot(name: String, jd_utc: float, offset: int, phase: String) -> void:
	await _to_3d()
	var fields := SkyMath.calendar_from_julian_date(jd_utc + float(offset) / 1440.0)
	_pin_manual_instant(phase, int(fields["year"]), int(fields["month"]), int(fields["day"]), int(fields["hour"]), int(fields["minute"]), offset)
	_frame_overview()
	await _frames(6)
	await _shot(name)


## Fixed cab camera due south pitched up 14 deg for the G4 path frames
## and the G5 sequence: horizon and landscape stay in frame with the
## low arc (winter all day, summer mornings/evenings); the summer noon
## Sun (64 deg) is above the top edge (honest crop, see the model arc
## chart in tools/asky2_final_images.py).
func _frame_cab_south() -> void:
	world.view_mode._look_yaw = deg_to_rad(180.0) - PI / 2.0 - world.view_mode._cab_angle
	world.view_mode._look_pitch = deg_to_rad(14.0) - world.view_mode._cab_pitch
	world.view_mode._update_camera(0.0)


## One day_auto instant (G4 path / G5 sequence): the sampler derives the
## phase/twilight/moonlight from the true Sun altitude; stepping the
## instants in time order keeps the travel direction correct. Prints the
## derived sample as evidence.
func _auto_instant(year: int, month: int, day: int, hour: int, minute: int, offset: int) -> void:
	_pin_auto_instant(year, month, day, hour, minute, offset)
	await _frames(10)
	print("AUTO %04d-%02d-%02d %02d:%02d jd=%.5f delta_min=%.3f phase=%s twilight=%.2f lights_on=%s moon_light=%.3f salt=%.1f" % [
		year, month, day, hour, minute,
		float(sky_state.resolve_jd_utc()), _jd_delta_min(),
		str(world.world_state.day_light_sample.get("phase", "?")),
		float(world.world_state.day_light_sample.get("twilight_factor", -1.0)),
		str(world.world_state.lights_on),
		float(world.world_state.day_light_sample.get("moon_light", -1.0)),
		float(SunMoon.sun_state(sky_state.resolve_jd_utc(), LAT, LON)["alt_deg"])])


## G1 -- Moon phases from the cab, framed on the Moon (instants verified
## by tools/asky2_sunmoon_probe.gd: new moon 2026-03-19 just after sunset
## at alt ~6 deg, the rest the proven II-B moments). Styles A/B/C are
## shot at the full Moon and at the waxing crescent; B is the default.
func _g1_moon_phases() -> void:
	world._set_season("summer")
	world.world_state.notify_edited()
	world.set_day_auto(false)
	world._set_weather("clear")
	sky_state.moon_style = "B"
	await _enter_cab()
	await _body_shot("g1_moon_new", 2026, 3, 19, 18, 20, 60, "evening", "moon", -1.0)
	await _body_shot("g1_moon_wax_crescent", 2026, 1, 21, 18, 0, 60, "night", "moon", -6.0)
	await _body_shot("g1_moon_first_quarter", 2026, 3, 25, 18, 30, 60, "night", "moon", -12.0)
	await _body_shot("g1_moon_full", 2026, 2, 1, 19, 15, 60, "night", "moon", -7.0)
	await _body_shot("g1_moon_last_quarter", 2026, 3, 11, 6, 0, 60, "night", "moon", -5.0)
	await _body_shot("g1_moon_wane_crescent", 2026, 5, 14, 4, 45, 120, "night", "moon", -4.0)
	for style in ["A", "B", "C"]:
		sky_state.moon_style = style
		await _body_shot("g1_full_style_" + style.to_lower(), 2026, 2, 1, 19, 15, 60, "night", "moon", -7.0)
		await _body_shot("g1_wax_crescent_style_" + style.to_lower(), 2026, 1, 21, 18, 0, 60, "night", "moon", -6.0)
	sky_state.moon_style = "B"
	world.view_mode.set_mode(0)


## G2 -- Morning/Day/Evening/Night in 3D (shared overview) and 2D (shared
## layout camera), same village throughout.
func _g2_day_phases() -> void:
	world.set_day_auto(false)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	sky_state.sky_mode = "astronomical"
	sky_state.moon_style = "B"
	await _to_3d()
	await _frames(20)
	_frame_overview()
	for spec in [["morning", 2026, 7, 15, 5, 0, 120], ["day", 2026, 7, 15, 10, 30, 120], ["evening", 2026, 7, 15, 21, 10, 120], ["night", 2026, 7, 15, 23, 30, 120]]:
		_pin_manual_instant(spec[0], int(spec[1]), int(spec[2]), int(spec[3]), int(spec[4]), int(spec[5]), int(spec[6]))
		await _frames(6)
		await _shot("g2_phase_" + spec[0] + "_3d")
	await _to_2d()
	_frame_2d()
	for phase in ["morning", "day", "evening", "night"]:
		_set_preview(phase, 0.5)
		world._set_day_phase("evening" if phase == "morning" else phase)
		await _frames(6)
		await _shot("g2_phase_" + phase + "_2d")
	_set_preview("", -1.0)


func _overview_instant(name: String, spec: Array, phase: String) -> void:
	_pin_manual_instant(phase, int(spec[0]), int(spec[1]), int(spec[2]), int(spec[3]), int(spec[4]), int(spec[5]))
	_frame_overview()
	await _frames(6)
	await _shot(name)


## G3 -- night lighting: new vs full Moon (3D overview at true instants,
## 2D by the Atmosphere moon_light preview), the cab inside the dense
## village, the pond glint and its frozen winter twin, winter snow at
## night in 3D and 2D, fog/rain/snowfall at night, and the shader vs
## shader-free (standard) pair at the same instant and camera. The
## 0.38.0-vs-II pair lives outside this group (see the file header).
func _g3_night_lighting() -> void:
	world.set_day_auto(false)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	sky_state.sky_mode = "astronomical"
	sky_state.moon_style = "B"
	await _to_3d()
	await _frames(20)
	await _overview_instant("g3_night_new_3d", NEW_MOON_NIGHT, "night")
	await _overview_instant("g3_night_full_3d", FULL_MOON, "night")
	# The shader twin of the full-Moon overview, same camera. The
	# shader-free (standard) twins live in _g3_fallback_session: a fresh
	# scene built with standard from the start, so no Etapa II shader
	# material (glint included) is ever created for them (review P2).
	await _overview_instant("g3_shader_night_3d", FULL_MOON, "night")
	# Cab at the west end looking east along the track into the dense
	# village (houses, lamps and the station ahead), full then new Moon.
	await _enter_cab()
	for spec in [["g3_cab_village_full", FULL_MOON], ["g3_cab_village_new", NEW_MOON_NIGHT]]:
		_pin_manual_instant("night", int(spec[1][0]), int(spec[1][1]), int(spec[1][2]), int(spec[1][3]), int(spec[1][4]), int(spec[1][5]))
		world.view_mode._look_yaw = deg_to_rad(90.0) - PI / 2.0 - world.view_mode._cab_angle
		world.view_mode._look_pitch = deg_to_rad(-8.0) - world.view_mode._cab_pitch
		world.view_mode._update_camera(0.0)
		await _frames(6)
		await _shot(spec[0])
	world.view_mode.set_mode(0)
	# Pond glint (full Moon) and frozen pond (winter, same instant): the
	# glint law needs the live DayLight moon_light, so the instant goes
	# through the automatic pin (forced sample at the custom JD).
	await _to_3d()
	await _frames(20)
	_pin_auto_instant(2026, 2, 1, 19, 15, 60)
	await _frames(10)
	print("LAKE sample moon_light=", float(world.world_state.day_light_sample.get("moon_light", -1.0)))
	_frame_lake()
	await _frames(8)
	await _shot("g3_lake_glint_full")
	world._set_season("winter")
	world.world_state.notify_edited()
	await _frames(40)
	_pin_auto_instant(2026, 2, 1, 19, 15, 60)
	_frame_lake()
	await _frames(8)
	await _shot("g3_lake_frozen")
	world.set_day_auto(false)
	# Winter night with snow, 3D overview then 2D.
	await _overview_instant("g3_winter_night_3d", FULL_MOON, "night")
	world._set_season("winter")
	world.world_state.notify_edited()
	await _frames(20)
	await _to_2d()
	_frame_2d()
	_set_preview("night", 0.5)
	world._set_day_phase("night")
	await _frames(6)
	await _shot("g3_winter_night_2d")
	# New vs full Moon in 2D (Atmosphere moon_light preview, same camera).
	world._set_season("summer")
	world.world_state.notify_edited()
	for spec in [["g3_night_new_2d", 0.0], ["g3_night_full_2d", 1.0]]:
		_set_preview("night", float(spec[1]))
		world._set_day_phase("night")
		await _frames(6)
		await _shot(spec[0])
	_set_preview("", -1.0)
	# Night weather in 3D (summer fog/rain, winter snowfall), then 2D.
	await _to_3d()
	for spec in [["fog", "summer"], ["rain", "summer"], ["snow", "winter"]]:
		world._set_season(spec[1])
		world.world_state.notify_edited()
		world._set_weather(spec[0])
		await _frames(30)
		await _overview_instant("g3_night_" + spec[0] + "_3d", FULL_MOON, "night")
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	await _frames(20)
	await _to_2d()
	_frame_2d()
	for spec in [["fog", "summer"], ["rain", "summer"], ["snow", "winter"]]:
		_set_preview("night", 0.5)
		world._set_season(spec[1])
		world._set_weather(spec[0])
		world._set_day_phase("night")
		await _frames(55)
		await _shot("g3_night_" + spec[0] + "_2d")
		world._set_weather("clear")
		world._set_season("summer")
		await _frames(30)
	_set_preview("", -1.0)


## G3 fallback twins in a fresh scene built with the shader-free
## standard renderer from the start (review P2): the request is forced
## before the first 3D entry, so the sky node resolves standard at
## _ready and no Etapa II shader material (starfield, discs, glint) is
## ever created. The original request is restored afterwards instead
## of forcing the shader kind on the live node.
func _g3_fallback_session() -> void:
	var prev_request: String = str(sky_state.sky_renderer_request)
	world = await Support.fresh_world(self, world)
	root.size = Vector2i(1600, 900)
	sky_state = world.sky_state
	sky_state.sky_renderer_request = "standard"
	_populate_village()
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	atmosphere = _find_atmosphere()
	sky_state.sky_mode = "astronomical"
	sky_state.moon_style = "B"
	await _to_3d()
	await _frames(20)
	var sky_node = world.view_mode.view.astronomical_sky
	print("FALLBACK fresh-scene renderer_kind=", str(sky_node.renderer_kind))
	if str(sky_node.renderer_kind) != "standard":
		_rejected += 1
		push_error("FALLBACK fresh scene did not resolve to standard (got %s)" % str(sky_node.renderer_kind))
	await _overview_instant("g3_fallback_night_3d", FULL_MOON, "night")
	await _enter_cab()
	await _body_shot("g3_fallback_moon_full", 2026, 2, 1, 19, 15, 60, "night", "moon", -7.0)
	world.view_mode.set_mode(0)
	sky_state.sky_renderer_request = prev_request
	print("FALLBACK restored sky_renderer_request=", prev_request)


## G4 -- seasons: the Sun at solar noon and at sunset on the summer
## (2026-06-21) and winter (2026-12-21) solstices, framed from the cab
## (BODY log lines give the true altitude/azimuth of each), plus hourly
## fixed-cab-south path frames driven by day_auto for the composite Sun
## path (tools/asky2_final_images.py). Noon altitudes 64.4 deg (summer)
## vs 17.6 deg (winter), sunset azimuths 308.5 vs 233.9 deg at 49 N.
func _g4_seasons() -> void:
	world.set_day_auto(false)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	sky_state.sky_mode = "astronomical"
	await _enter_cab()
	var summer = SunMoon.sun_events(2026, 6, 21, LAT, LON, 120, true)
	var winter = SunMoon.sun_events(2026, 12, 21, LAT, LON, 60, true)
	await _jd_shot("g4_summer_noon", float(summer["transit_jd_utc"]), 120, "day", "sun", -18.0)
	# Summer sunset disc at alt ~0 sits behind the farmhouse roofline
	# from every cab heading tried (centred and yaw-offset shots place
	# the disc on the roof slope); the shared overview sees over the
	# roofs toward the same azimuth, so the sunset comes from there.
	await _jd_overview_shot("g4_summer_sunset", float(summer["sunset_jd_utc"]) - 4.0 / 1440.0, 120, "evening")
	world.view_mode.set_mode(0)
	await _to_3d()
	world._set_season("winter")
	world.world_state.notify_edited()
	await _frames(30)
	await _enter_cab()
	await _jd_shot("g4_winter_noon", float(winter["transit_jd_utc"]), 60, "day", "sun", -12.0)
	await _jd_shot("g4_winter_sunset", float(winter["sunset_jd_utc"]) - 4.0 / 1440.0, 60, "evening", "sun", -8.0)
	world.view_mode.set_mode(0)
	# Hourly path frames from the shared overview, day_auto-driven.
	for spec in [["summer", 2026, 6, 21, 120, 4, 21], ["winter", 2026, 12, 21, 60, 7, 17]]:
		world._set_season(spec[0])
		world.world_state.notify_edited()
		await _enter_cab()
		_frame_cab_south()
		world.set_day_auto(true)
		await _auto_instant(int(spec[1]), int(spec[2]), int(spec[3]), int(spec[5]) - 1, 0, int(spec[4]))
		for hour in range(int(spec[5]), int(spec[6]) + 1):
			await _auto_instant(int(spec[1]), int(spec[2]), int(spec[3]), hour, 0, int(spec[4]))
			_frame_cab_south()
			await _frames(4)
			await _shot("g4_path_%s_%02d" % [spec[0], hour])
		world.set_day_auto(false)
	world._set_season("summer")
	world.world_state.notify_edited()


## G5 -- optional timelapse source: the summer-solstice day from the
## fixed cab-south camera in 20-minute steps (04:00-22:00 CEST), driven by day_auto;
## tools/asky2_final_set.ps1 encodes it with ffmpeg when available.
func _g5_day_sequence() -> void:
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	sky_state.sky_mode = "astronomical"
	await _enter_cab()
	_frame_cab_south()
	world.set_day_auto(true)
	await _auto_instant(2026, 6, 21, 3, 0, 120)
	var index := 0
	for step in 55:
		var total := 240 + step * 20
		await _auto_instant(2026, 6, 21, total / 60, total % 60, 120)
		_frame_cab_south()
		await _frames(3)
		await _shot("g5_frame_%03d" % index)
		index += 1
	world.set_day_auto(false)
