extends SceneTree
## Polish captures for the Astronomical Sky II art pass (lead task):
## Moon dark-limb shots (new/crescent/full, day/twilight/fog), style-C
## size comparison at device resolutions, night landscape + cab-village
## + house close-up, manual 2D Evening, shader-free fallback twins and
## the Day 3D overview (unchanged-check frame). One dense village, same
## cameras before/after; every 3D shot forces model_lod_enabled = true
## and every auto-pinned instant goes through Main's DayLight sampler.
## Needs a real renderer (not --headless):
##   godot --path <project> --resolution <W>x<H> \
##     --script res://tools/asky2_polish_capture.gd -- \
##     --output=<folder> [--only=all|moon|sizes|scene|fallback] \
##     [--width=<W> --height=<H>]
## Groups moon/scene/fallback run at the given size (default 1600x900);
## the sizes group is meant for 2400x1080 (phone) and 2000x1200 (tablet).

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")

const LAT := 49.0
const LON := 16.0
const FULL_MOON := [2026, 2, 1, 19, 15, 60]
const NEW_MOON_NIGHT := [2026, 2, 17, 22, 0, 60]
const CRESCENT := [2026, 1, 21, 18, 0, 60]
const NEW_TWILIGHT := [2026, 3, 19, 18, 20, 60]
const DAY_MOON := [2026, 2, 24, 12, 30, 60]
## Daytime low crescent (review P2 round 3): 2026-06-10 14:40 CEST,
## Moon 5.2 deg up, Sun 56.9 deg, k=0.287 (SunMoon probe).
const DAY_LOW_CRESCENT := [2026, 6, 10, 14, 40, 120]

var destination := ""
var only := "all"
var width := 1600
var height := 900
var world
var sky_state
var _desired_jd := 0.0
var _rejected := 0


func _initialize() -> void:
	run.call_deferred()


func _wanted(group: String) -> bool:
	return only == "all" or only == group


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			destination = arg.trim_prefix("--output=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--width="):
			width = arg.trim_prefix("--width=").to_int()
		elif arg.begins_with("--height="):
			height = arg.trim_prefix("--height=").to_int()
	if destination.is_empty():
		destination = OS.get_environment("TEMP").path_join("vlacky-asky2-polish").path_join("raw")
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = Vector2i(width, height)
	sky_state = world.sky_state
	_populate_village()
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	print("POLISH world: %d tracks, %d trains, %d features, %d cars, %d boats" % [
		world._tracks.size(), world._trains.size(), world._features.size(),
		world._cars.size(), world._boats.size()])
	if _wanted("moon"):
		await _moon_group()
	if _wanted("sizes"):
		await _sizes_group()
	if _wanted("scene"):
		await _scene_group()
	if _wanted("fallback"):
		await _fallback_group()
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	print("Polish renders written to ", destination, " rejected=", _rejected)
	quit(1 if _rejected > 0 else 0)


## The dense village of tools/asky2_final_capture.gd (track + train +
## station, two house rows with lamps, road + cars, pond lake + boat):
## same world before/after so frame diffs stay meaningful.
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
	world._place_train(Vector2(320, 640))
	world._select_tool(Main.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(1120, 640))
	world._update_station_preview(Vector2(1120, 640))
	world._finish_station_placement()
	if world._all_stations().is_empty():
		world._select_tool(Main.Toolbar.Action.SMALL_STATION)
		world._begin_station_placement(Vector2(1120, 640))
		world._update_station_preview(Vector2(1120, 640))
		world._finish_station_placement()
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
	for pier_at in [Vector2(1420, 362), Vector2(1232, 250), Vector2(1420, 138)]:
		if _kind_count("pier") > 0:
			break
		world._select_tool(Main.Toolbar.Action.PIER)
		world._begin_feature(pier_at)
		world._finish_feature()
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
	print("POLISH village kinds=", kinds)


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


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


func _desired_for(spec: Array) -> float:
	_desired_jd = SkyMath.julian_date(int(spec[0]), int(spec[1]), int(spec[2]), int(spec[3]), int(spec[4]), 0.0, int(spec[5]))
	return _desired_jd


func _jd_delta_min() -> float:
	if _desired_jd <= 0.0:
		return 0.0
	return absf(float(sky_state.resolve_jd_utc()) - _desired_jd) * 1440.0


## Automatic pin: force Main's sampler at the custom instant (the
## periodic one never runs while paused) and snap the sky to it. The
## sample carries the true sky colours and moonlight for the instant.
func _pin_auto_instant(spec: Array) -> void:
	sky_state.sky_mode = "astronomical"
	sky_state.set_custom_datetime(int(spec[0]), int(spec[1]), int(spec[2]), int(spec[3]), int(spec[4]), 0.0, int(spec[5]))
	_desired_for(spec)
	sky_state.time.clock_paused = false
	sky_state.time.time_paused = false
	world.set_day_auto(true)
	world._refresh_day_light(true)
	_snap_sky()
	print("PIN auto desired_jd=%.5f effective_jd=%.5f delta_min=%.3f phase=%s sky_top=%s sky_horizon=%s moon_light=%.3f" % [
		_desired_jd, float(sky_state.resolve_jd_utc()), _jd_delta_min(),
		str(world.world_state.day_light_sample.get("phase", "?")),
		str(world.world_state.day_light_sample.get("sky_top", "?")),
		str(world.world_state.day_light_sample.get("sky_horizon", "?")),
		float(world.world_state.day_light_sample.get("moon_light", -1.0))])


func _snap_sky() -> void:
	if world.view_mode == null or world.view_mode.view == null:
		return
	sky_state.time.set_clock_events("", {})
	sky_state.time._manual_anchor_jd = 0.0
	world._day_sample_timer = -9999.0
	var sky = world.view_mode.view.astronomical_sky
	if sky != null:
		sky.snap_to(world.world_state)


func _shot(name: String) -> void:
	await _frames(2)
	if _desired_jd > 0.0 and _jd_delta_min() > 1.0:
		_rejected += 1
		push_error("REJECT %s: effective JD differs by %.1f min" % [name, _jd_delta_min()])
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


func _sky_node():
	if world.view_mode == null or world.view_mode.view == null:
		return null
	return world.view_mode.view.astronomical_sky


func _set_moon(style: String, multiplier: float) -> void:
	sky_state.moon_style = style
	var sky = _sky_node()
	if sky != null:
		sky.set("moon_size_multiplier", multiplier)


func _enter_cab() -> void:
	world._select_tool(Main.Toolbar.Action.HAND)
	await _to_3d()
	var train_id: int = world._trains[0].cars[0].get_instance_id()
	world.view_mode.set_mode(2, train_id)
	await _frames(10)


## Cab shot framed on the Moon at an auto-pinned instant.
func _moon_shot(name: String, spec: Array, pitch_offset: float) -> void:
	_pin_auto_instant(spec)
	var jd: float = sky_state.resolve_jd_utc()
	var moon_state = SunMoon.moon_state(jd, LAT, LON)
	var sun_state = SunMoon.sun_state(jd, LAT, LON)
	print("BODY %s jd=%.5f malt=%.1f maz=%.1f k=%.3f salt=%.1f saz=%.1f" % [name, jd, float(moon_state["alt_deg"]), float(moon_state["az_deg"]), float(moon_state["k"]), float(sun_state["alt_deg"]), float(sun_state["az_deg"])])
	world.view_mode._look_yaw = deg_to_rad(float(moon_state["az_deg"])) - PI / 2.0 - world.view_mode._cab_angle
	world.view_mode._look_pitch = deg_to_rad(clampf(float(moon_state["alt_deg"]) + pitch_offset, -60.0, 78.0)) - world.view_mode._cab_pitch
	world.view_mode._update_camera(0.0)
	await _frames(6)
	await _shot(name)


func _frame_overview() -> void:
	var mode = world.view_mode
	mode._yaw = -2.97
	mode.landscape_lift = 0.22
	mode._focus = mode.View.point(Vector2(1050, 580), 1.2)
	mode._distance = 15.0
	mode._update_camera(0.0)


func _overview_shot(name: String, spec: Array) -> void:
	_pin_auto_instant(spec)
	_frame_overview()
	await _frames(6)
	await _shot(name)


func _draw_calls_probe(label: String) -> void:
	var total := 0.0
	var frames := 20
	for i in frames:
		await process_frame
		await RenderingServer.frame_post_draw
		total += float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	print("DRAWCALLS %s mean=%.1f over %d frames" % [label, total / float(frames), frames])


## Moon dark-limb set at the default style (B, multiplier 1): new moon
## in twilight, thin crescent and full moon at night, daytime Moon.
func _moon_group() -> void:
	world.set_day_auto(false)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	await _enter_cab()
	_set_moon("B", 1.0)
	await _moon_shot("moon_new_twilight", NEW_TWILIGHT, -1.0)
	await _moon_shot("moon_crescent_night", CRESCENT, -6.0)
	await _moon_shot("moon_full_night", FULL_MOON, -7.0)
	await _moon_shot("moon_day", DAY_MOON, -6.0)
	await _moon_shot("moon_first_quarter_night", [2026, 3, 25, 18, 30, 60], -12.0)
	# Crescent at twilight (review P2 evidence: coverage at low fade).
	await _moon_shot("moon_crescent_twilight", [2026, 2, 19, 18, 20, 60], -6.0)
	world._set_weather("fog")
	await _moon_shot("moon_crescent_fog", CRESCENT, -6.0)
	world._set_weather("clear")
	world.view_mode.set_mode(0)


## Style-C size comparison (multipliers against the code's current C)
## at the run's resolution, plus the B reference at the crescent/full
## instants. Conditions: full+crescent at night, new in twilight,
## daytime Moon, full Moon in fog.
func _sizes_group() -> void:
	world.set_day_auto(false)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	await _enter_cab()
	for spec in [[1.0, "c100"], [1.25, "c125"], [1.5, "c150"]]:
		_set_moon("C", float(spec[0]))
		await _moon_shot("size_%s_full_night" % spec[1], FULL_MOON, -7.0)
		await _moon_shot("size_%s_crescent_night" % spec[1], CRESCENT, -6.0)
		await _moon_shot("size_%s_new_twilight" % spec[1], NEW_TWILIGHT, -1.0)
		await _moon_shot("size_%s_day" % spec[1], DAY_MOON, -6.0)
		world._set_weather("fog")
		await _moon_shot("size_%s_full_fog" % spec[1], FULL_MOON, -7.0)
		world._set_weather("clear")
	_set_moon("B", 1.0)
	await _moon_shot("size_b100_full_night", FULL_MOON, -7.0)
	await _moon_shot("size_b100_crescent_night", CRESCENT, -6.0)
	world.view_mode.set_mode(0)


## Night landscape (new vs full Moon overview + draw-call probes), the
## cab inside the dense village, a close house row for the window
## material, the Day 3D overview and manual 2D Evening.
func _scene_group() -> void:
	world.set_day_auto(false)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	sky_state.sky_mode = "astronomical"
	_set_moon("B", 1.0)
	await _to_3d()
	await _frames(20)
	await _overview_shot("night_new_overview3d", NEW_MOON_NIGHT)
	await _draw_calls_probe("night_new_overview")
	await _overview_shot("night_full_overview3d", FULL_MOON)
	await _draw_calls_probe("night_full_overview")
	await _overview_shot("day_overview3d", [2026, 7, 15, 10, 30, 120])
	# Automatic twilight at low window warmth (sun just set): the
	# Day -> warm-window crossfade zone the polish regression hid in.
	await _overview_shot("auto_evening_low_warmth", NEW_TWILIGHT)
	# Cab at the west end looking east along the track into the village.
	await _enter_cab()
	_pin_auto_instant(FULL_MOON)
	world.view_mode._look_yaw = deg_to_rad(90.0) - PI / 2.0 - world.view_mode._cab_angle
	world.view_mode._look_pitch = deg_to_rad(-8.0) - world.view_mode._cab_pitch
	world.view_mode._update_camera(0.0)
	await _frames(6)
	await _shot("cab_village_night")
	await _draw_calls_probe("cab_village_night")
	var win_mat = world.view_mode.view._window_material_for(1.0)
	print("WINMAT emission=", win_mat.emission, " energy=", win_mat.emission_energy_multiplier, " albedo=", win_mat.albedo_color, " albedo_tex=", win_mat.albedo_texture != null, " emission_tex=", win_mat.emission_texture != null, " shading=", win_mat.shading_mode)
	world.view_mode.set_mode(0)
	# Close row of houses for the window glass at night.
	_pin_auto_instant(FULL_MOON)
	var mode = world.view_mode
	mode._yaw = -2.97
	mode.landscape_lift = 0.05
	mode._focus = mode.View.point(Vector2(800, 618), 1.2)
	mode._distance = 6.0
	mode._update_camera(0.0)
	await _frames(10)
	await _shot("houses_close_night")
	# Window first-step sequence (review P2 round 3 evidence): cab
	# framing down the track (house fronts with windows on the left,
	# as in cab_village_night) at warmth 0, 0.02, 0.05, 0.1, 0.2 —
	# the mullion pattern must fade in gradually, never jump to half
	# brightness. (The houses_close framing above runs in 2D mode.)
	await _enter_cab()
	_pin_auto_instant(FULL_MOON)
	world.view_mode._look_yaw = deg_to_rad(90.0) - PI / 2.0 - world.view_mode._cab_angle
	world.view_mode._look_pitch = deg_to_rad(-8.0) - world.view_mode._cab_pitch
	world.view_mode._update_camera(0.0)
	world.set_simulation_paused(true)
	await _frames(6)
	var win_batch = world.view_mode.view._night_windows
	print("WINSEQ batch=", win_batch != null)
	if win_batch == null or not is_instance_valid(win_batch):
		# Review P3 round 4: never silently emit a win_step series
		# that shows no windows at all.
		_rejected += 1
		push_error("WINSEQ window batch missing: win_step series would show no windows")
	for spec in [[0.0, "00"], [0.02, "02"], [0.05, "05"], [0.1, "10"], [0.2, "20"]]:
		if win_batch != null and is_instance_valid(win_batch):
			win_batch.material_override = world.view_mode.view._window_material_for(float(spec[0]))
		await _frames(4)
		await _shot("win_step_%s" % str(spec[1]))
	if win_batch != null and is_instance_valid(win_batch):
		win_batch.material_override = world.view_mode.view._window_material_for(1.0)
	# Manual 2D Evening (real play path, no preview overrides).
	await _to_2d()
	world.set_day_auto(false)
	world._set_day_phase("evening")
	world._camera.zoom = Vector2(0.92, 0.92)
	world._camera.position = Vector2(1000, 440) - Vector2(800, 450) / 0.92
	world._camera.force_update_scroll()
	await _frames(8)
	await _shot("evening_2d_manual")
	world._set_day_phase("day")


## Shader-free fallback twins in a fresh standard-first scene (the
## request is forced before the first 3D entry, like the final set's
## g3f): crescent, full and new-twilighting Moon from the cab.
func _fallback_group() -> void:
	var prev_request: String = str(sky_state.sky_renderer_request)
	world = await Support.fresh_world(self, world)
	root.size = Vector2i(width, height)
	sky_state = world.sky_state
	sky_state.sky_renderer_request = "standard"
	_populate_village()
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	world._set_season("summer")
	world.world_state.notify_edited()
	sky_state.sky_mode = "astronomical"
	_set_moon("B", 1.0)
	await _enter_cab()
	var sky_node = _sky_node()
	print("FALLBACK fresh-scene renderer_kind=", str(sky_node.renderer_kind) if sky_node != null else "?")
	if sky_node == null or str(sky_node.renderer_kind) != "standard":
		_rejected += 1
		push_error("FALLBACK fresh scene did not resolve to standard")
	await _moon_shot("fallback_crescent_night", CRESCENT, -6.0)
	await _moon_shot("fallback_full_night", FULL_MOON, -7.0)
	await _moon_shot("fallback_new_twilight", NEW_TWILIGHT, -1.0)
	# Daytime low crescent (review P2 round 3): the dark limb must
	# melt into the day sky at ~5 deg, not render as a tinted disc.
	await _moon_shot("fallback_crescent_day_low", DAY_LOW_CRESCENT, -4.0)
	world._set_weather("fog")
	await _moon_shot("fallback_crescent_fog", CRESCENT, -6.0)
	world._set_weather("clear")
	world.view_mode.set_mode(0)
	sky_state.sky_renderer_request = prev_request
