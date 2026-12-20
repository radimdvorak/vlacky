extends SceneTree
## Renders for the balloon planetarium + filtered Sun acceptance
## (Stages A/B/C): village seasons, day planetarium, atlas Sun
## card, closed iris + filter button, filtered Sun (noon, zoom,
## +5 days), eclipse, sky after solar, both renderers.
## Tablet 2000x1200, no --headless, model LOD on. Run:
##   Godot --path . --resolution 2000x1200 \
##     --script res://tools/asky_balloon_capture.gd -- \
##     --output=%TEMP%\vlacky-balloon

const Support := preload("res://tests/test_support.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const MainScript := preload("res://scripts/main.gd")

var world
var sky_state
var destination := ""
var portrait := false
var merge_only := false
var shot_prefix := ""
var forced_size := Vector2i.ZERO


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			destination = arg.trim_prefix("--output=")
		elif arg == "--portrait":
			portrait = true
		elif arg == "--merge-only":
			merge_only = true
		elif arg.begins_with("--prefix="):
			shot_prefix = arg.trim_prefix("--prefix=")
		elif arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			if parts.size() == 2:
				forced_size = Vector2i(int(parts[0]), int(parts[1]))
	if destination.is_empty():
		push_error("needs --output=<dir>")
		quit(2)
		return
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = forced_size if forced_size.x > 0 else (Vector2i(1200, 2000) if portrait else Vector2i(2000, 1200))
	sky_state = world.sky_state
	_populate_village()
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	sky_state.sky_mode = "astronomical"
	sky_state.latitude_deg = 49.0
	sky_state.longitude_deg = 16.0
	world.set_view_mode(1)
	await _ready_3d()
	world.view_mode.view.model_lod_enabled = true
	world.view_mode.view.sync(0.0)
	var explorer = world.view_mode._explorer
	var sky = world.view_mode.view.astronomical_sky
	var vm = world.view_mode
	# --- Balloon over the village in four seasons ---
	# Pins follow the gallery seasons (asky4 _section_seasons).
	# Aim ESE along the village street (az 95, el -10): due south
	# at el +10 the house strip passes under the frame bottom
	# (roof tops are ~55-70 deg below horizontal within a unit
	# of the eye); along the street the rows ahead stay in frame.
	var season_pins := {
		"winter": [2026, 1, 16, 21, 0, 60],
		"spring": [2026, 4, 15, 22, 0, 120],
		"summer": [2026, 7, 15, 23, 0, 120],
		"autumn": [2026, 10, 15, 22, 0, 120],
	}
	for season in (["summer"] if merge_only else ["winter", "spring", "summer", "autumn"]):
		await _apply_season(season)
		var sp: Array = season_pins[season]
		_pin(int(sp[0]), int(sp[1]), int(sp[2]), int(sp[3]), int(sp[4]), int(sp[5]))
		await _frames(10)
		if not explorer.active:
			await _enter_explorer(explorer)
		await _frames(30)
		explorer.az_deg = 95.0
		explorer.el_deg = -10.0
		explorer.fov_deg = 60.0
		explorer.update_camera(0.0)
		print("BALLOON ", season, " eye=", explorer._eye, " h=", explorer._balloon_height)
		await _shot("balloon_" + season)
		if season == "spring":
			explorer.az_deg = 180.0
			explorer.el_deg = -50.0
			explorer.update_camera(0.0)
			await _frames(20)
			await _shot("balloon_down")
	# --- Day entry button + planetarium by day ---
	await _apply_season("summer")
	_pin(2026, 7, 15, 12, 0, 120)
	world.view_mode.view.sync(0.0)
	explorer.exit()
	await _frames(30)
	for i in 120:
		await process_frame
		explorer.refresh_entry()
		if explorer.entry_shown():
			break
	await _shot("day_entry")
	await _enter_explorer(explorer)
	await _frames(20)
	var sun_noon := _find(sky, "sun", "sun")
	if not sun_noon.is_empty():
		explorer.az_deg = float(sun_noon.get("az_deg", 0.0))
		explorer.el_deg = clampf(float(sun_noon.get("alt_deg", 30.0)), 5.0, 80.0)
		if merge_only:
			explorer.select_target("sun", false)
		explorer.update_camera(0.0)
	await _frames(30)
	await _shot("day_planetarium")
	# --- Atlas Sun card + closed iris with the filter button ---
	_pin(2026, 7, 15, 20, 35, 120)
	world.view_mode.view.sync(0.0)
	await _frames(30)
	explorer.select_target("sun", false)
	vm._atlas_panel.open()
	vm._atlas_panel._process(0.0)
	await _frames(20)
	await _shot("atlas_sun_card")
	vm._atlas_panel.close()
	var sun_even := _find(sky, "sun", "sun")
	if not sun_even.is_empty():
		explorer.az_deg = float(sun_even.get("az_deg", 0.0))
		explorer.el_deg = float(sun_even.get("alt_deg", 10.0))
	explorer.open_telescope()
	await _frames(40)
	await _shot("iris_filter_button")
	explorer.telescope().close()
	# --- Filter sliding, ordinary noon filtered Sun, zoom, +5d ---
	_pin(2026, 8, 12, 12, 0, 120)
	world.view_mode.view.sync(0.0)
	await _frames(30)
	var tel = explorer._ensure_telescope()
	tel.open_solar(true)
	await _frames(6)
	await _shot("filter_sliding")
	await _wait_filter_on(tel, explorer)
	await _frames(30)
	await _shot("filtered_sun_noon")
	tel._zoom_by(0.65)
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("filtered_sun_zoom")
	tel.toggle_solar_detail()
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("sun_304_detail")
	tel.toggle_solar_detail()
	_pin(2026, 8, 17, 12, 0, 120)
	world.view_mode.view.sync(0.0)
	await _frames(30)
	tel.open_solar(false)
	tel.start_filter_slide()
	await _wait_filter_on(tel, explorer)
	await _frames(30)
	await _shot("filtered_sun_plus5d")
	if merge_only:
		_finish()
		return
	# --- Eclipse at the best instant (default place) ---
	world.set_simulation_paused(false)
	tel.close()
	var best: Dictionary = SunMoon.eclipse_2026_08_12_best(49.0, 16.0)
	print("ECLIPSE best=", best)
	world.go_to_sky_instant(float(best["jd_utc"]))
	sky.snap_to(world.world_state)
	await _frames(30)
	if not explorer.active:
		await _enter_explorer(explorer)
	tel.open_solar(true)
	await _wait_filter_on(tel, explorer)
	await _frames(40)
	await _shot("eclipse")
	# --- Sky right after leaving the solar view ---
	tel.close()
	await _frames(30)
	explorer.update_camera(0.0)
	await _frames(20)
	await _shot("sky_after_solar")
	# --- Standard renderer ---
	sky.set_renderer_kind("standard")
	tel._ensure_built()
	sky.snap_to(world.world_state)
	await _frames(40)
	# Ordinary noon Sun in the standard renderer (the instant is
	# still the eclipse one from the segment above).
	_pin(2026, 8, 12, 12, 0, 120)
	await _frames(30)
	tel.open_solar(true)
	await _wait_filter_on(tel, explorer)
	await _frames(30)
	await _shot("filtered_sun_standard")
	tel.toggle_solar_detail()
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("sun_304_standard")
	tel.close()
	world.go_to_sky_instant(float(best["jd_utc"]))
	sky.snap_to(world.world_state)
	await _frames(30)
	tel.open_solar(true)
	await _wait_filter_on(tel, explorer)
	await _frames(40)
	await _shot("eclipse_standard")
	# --- Reykjavik through the real eclipse button: totality
	# high in the sky, phase "day"; the button's best instant
	# now stops just before totality (thin crescent) instead
	# of the black-on-black totality moment.
	tel.close()
	sky_state.latitude_deg = 64.15
	sky_state.longitude_deg = -21.94
	world.set_simulation_paused(false)
	sky.snap_to(world.world_state)
	await _frames(30)
	if not explorer.active:
		await _enter_explorer(explorer)
	print("REYKJAVIK best=", SunMoon.eclipse_2026_08_12_best(64.15, -21.94))
	explorer.select_target("sun", false)
	vm._atlas_panel.open()
	vm._atlas_panel._sync_layout()
	vm._atlas_panel._process(0.0)
	await _frames(20)
	var press_at: Vector2 = vm._atlas_panel.eclipse_rect().get_center()
	print("REYKJAVIK eclipse rect=", vm._atlas_panel.eclipse_rect(), " active=", vm._atlas_panel.eclipse_active())
	var press := InputEventScreenTouch.new()
	press.index = 31
	press.position = press_at
	press.pressed = true
	vm._input(press)
	var release := InputEventScreenTouch.new()
	release.index = 31
	release.position = press_at
	release.pressed = false
	vm._input(release)
	await _frames(30)
	await _wait_filter_on(tel, explorer)
	await _frames(40)
	await _shot("eclipse_reykjavik_day")
	tel.close()
	# --- Drawn Sun = drawn Moon: centred day Sun (both
	# renderers), near-full Moon pair at the same FOV for the
	# px measure, sunset Sun, cab Sun by day ---
	sky_state.latitude_deg = 49.0
	sky_state.longitude_deg = 16.0
	sky.set_renderer_kind("shader")
	world.set_simulation_paused(false)
	_pin(2026, 8, 12, 12, 0, 120)
	world.view_mode.view.sync(0.0)
	await _frames(30)
	if not explorer.active:
		await _enter_explorer(explorer)
	var sun_centre := _find(sky, "sun", "sun")
	if not sun_centre.is_empty():
		explorer.az_deg = float(sun_centre.get("az_deg", 0.0))
		explorer.el_deg = clampf(float(sun_centre.get("alt_deg", 30.0)), 5.0, 80.0)
	explorer.fov_deg = 60.0
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("day_sun_shader")
	sky.set_renderer_kind("standard")
	sky.snap_to(world.world_state)
	await _frames(40)
	sun_centre = _find(sky, "sun", "sun")
	if not sun_centre.is_empty():
		explorer.az_deg = float(sun_centre.get("az_deg", 0.0))
		explorer.el_deg = clampf(float(sun_centre.get("alt_deg", 30.0)), 5.0, 80.0)
	explorer.fov_deg = 60.0
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("day_sun_standard")
	# Near-full Moon at night, same FOV (standard first, then
	# shader): the pair measures the drawn disc equality.
	_pin(2026, 8, 28, 23, 0, 120)
	world.view_mode.view.sync(0.0)
	await _frames(30)
	var moon_centre := _find(sky, "moon", "moon")
	print("MOONPAIR ", moon_centre)
	if not moon_centre.is_empty():
		explorer.az_deg = float(moon_centre.get("az_deg", 0.0))
		explorer.el_deg = clampf(float(moon_centre.get("alt_deg", 20.0)), -30.0, 80.0)
	explorer.fov_deg = 60.0
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("moon_night_standard")
	sky.set_renderer_kind("shader")
	sky.snap_to(world.world_state)
	await _frames(40)
	moon_centre = _find(sky, "moon", "moon")
	if not moon_centre.is_empty():
		explorer.az_deg = float(moon_centre.get("az_deg", 0.0))
		explorer.el_deg = clampf(float(moon_centre.get("alt_deg", 20.0)), -30.0, 80.0)
	explorer.fov_deg = 60.0
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("moon_night_shader")
	# Sunset Sun near the horizon (planetarium, both renderers).
	_pin(2026, 8, 12, 19, 45, 120)
	world.view_mode.view.sync(0.0)
	await _frames(30)
	var sun_set := _find(sky, "sun", "sun")
	print("SUNSET ", sun_set)
	if not sun_set.is_empty():
		explorer.az_deg = float(sun_set.get("az_deg", 0.0))
		explorer.el_deg = clampf(float(sun_set.get("alt_deg", 4.0)), -10.0, 80.0)
	explorer.fov_deg = 60.0
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("sunset_sun_shader")
	sky.set_renderer_kind("standard")
	sky.snap_to(world.world_state)
	await _frames(40)
	sun_set = _find(sky, "sun", "sun")
	if not sun_set.is_empty():
		explorer.az_deg = float(sun_set.get("az_deg", 0.0))
		explorer.el_deg = clampf(float(sun_set.get("alt_deg", 4.0)), -10.0, 80.0)
	explorer.fov_deg = 60.0
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("sunset_sun_standard")
	# Cab with the Sun in frame by day (late afternoon, phase
	# "day"): look offsets solve forward == sun direction.
	sky.set_renderer_kind("shader")
	_pin(2026, 8, 12, 18, 30, 120)
	world.view_mode.view.sync(0.0)
	await _frames(30)
	var sun_pm := _find(sky, "sun", "sun")
	print("CAB ", sun_pm)
	vm.set_mode(vm.CAB, world._trains[0].cars[0].get_instance_id())
	await _frames(60)
	if not sun_pm.is_empty():
		vm._look_yaw = deg_to_rad(float(sun_pm.get("az_deg", 0.0))) - PI * 0.5 - vm._cab_angle
		vm._look_pitch = deg_to_rad(float(sun_pm.get("alt_deg", 15.0))) - vm._cab_pitch
	await _frames(30)
	await _shot("day_sun_cab")
	_finish()


func _apply_season(season: String) -> void:
	# geometry_builds increments EARLY in the rebuild coroutine
	# (before the static root is cleared), so "changed once" is
	# not "finished": wait for the dirty flag to clear and the
	# build count to stay stable across frames.
	var view = world.view_mode.view
	var builds_before: int = view.geometry_builds
	world._set_season(season)
	# _set_season alone does not dirty the geometry; the gallery
	# tool's notify_edited is what makes the rebuild happen.
	world.world_state.notify_edited()
	view.sync(0.0)
	var stable := 0
	var last_builds: int = view.geometry_builds
	var waited := 0
	for i in 1800:
		await process_frame
		view.sync(0.0)
		waited = i
		if view.geometry_builds != last_builds:
			last_builds = view.geometry_builds
			stable = 0
		elif view.geometry_builds != builds_before and not view._geometry_dirty:
			stable += 1
			if stable >= 30:
				break
		elif view.geometry_builds == builds_before and not view._geometry_dirty and i > 180:
			# Season already current (signature match, no rebuild).
			break
		else:
			stable = 0
	print("SEASON ", season, " builds=", view.geometry_builds,
		" dirty=", view._geometry_dirty, " waited=", waited)
	await _frames(10)
	view.sync(0.0)


func _enter_explorer(explorer) -> void:
	for i in 120:
		await process_frame
		explorer.refresh_entry()
		if explorer.entry_shown():
			break
	explorer.enter()
	await _frames(15)


func _find(sky: Node, kind: String, body: String) -> Dictionary:
	for entry in sky.visible_sky_objects(true, 3.0):
		var found: Dictionary = entry
		if str(found.get("kind", "")) == kind and str(found.get("body_key", "")) == body:
			return found
	return {}


func _pin(year: int, month: int, day: int, hour: int, minute: int, tz: int) -> void:
	sky_state.set_custom_datetime(year, month, day, hour, minute, 0.0, tz)
	sky_state.time.clock_paused = false
	sky_state.time.time_paused = false
	world.set_day_auto(true)
	world._refresh_day_light(true)
	var vm = world.view_mode
	if vm != null and vm.view != null:
		vm.view.astronomical_sky.snap_to(world.world_state)
		vm.view.sync(0.0)
		world._refresh_day_light(true)
		vm.view.sync(0.0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


## Steps the filter slide with ordinary frame deltas until it
## is fully on (review P3-5): the per-step delta is capped now,
## so one large prepare_aim call can leave the shutter
## half-closed in the shot. Bounded wait, loud on timeout.
func _wait_filter_on(tel, explorer) -> void:
	for i in 1200:
		if tel.filter_state == "on":
			return
		tel.prepare_aim(0.05)
		explorer.update_camera(0.0)
		await process_frame
	print("WARN filter slide never completed (state=", tel.filter_state, ")")


func _ready_3d() -> void:
	for i in 300:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing:
			return
	push_error("3D view did not finish preparing")


func _shot(name: String) -> void:
	name = shot_prefix + name
	await _frames(45)
	var final_path := destination.path_join(name + ".png")
	var tmp_path := destination.path_join(name + ".tmp.png")
	DirAccess.make_dir_recursive_absolute(destination)
	var image := root.get_texture().get_image()
	var error := image.save_png(tmp_path)
	if error != OK:
		push_error("shot %s save failed %d" % [name, error])
		return
	DirAccess.rename_absolute(tmp_path, final_path)
	print("SHOT ", final_path)


func _finish() -> void:
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	quit(0)


## Village (shared provenance with asky4_gallery_capture.gd).
func _populate_village() -> void:
	world.record_object_history = false
	var track = MainScript.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(250, 640))
	curve.add_point(Vector2(1750, 640))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._place_train(Vector2(320, 640))
	world._select_tool(MainScript.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(1120, 640))
	world._update_station_preview(Vector2(1120, 640))
	world._finish_station_placement()
	if world._all_stations().is_empty():
		world._select_tool(MainScript.Toolbar.Action.SMALL_STATION)
		world._begin_station_placement(Vector2(1120, 640))
		world._update_station_preview(Vector2(1120, 640))
		world._finish_station_placement()
	world._roads.replace([PackedVector2Array([Vector2(220, 430), Vector2(1780, 430)])])
	world._select_tool(MainScript.Toolbar.Action.CAR)
	world._place_car(Vector2(660, 430))
	world._place_car(Vector2(1240, 430))
	for i in 13:
		var x := 560.0 + float(i) * 68.0
		_place(MainScript.Toolbar.Action.TOWNHOUSE if i % 2 == 0 else MainScript.Toolbar.Action.COTTAGE, Vector2(x, 585))
		_place(MainScript.Toolbar.Action.COTTAGE if i % 2 == 0 else MainScript.Toolbar.Action.TOWNHOUSE, Vector2(x + 34.0, 695))
		if i % 2 == 0:
			_place(MainScript.Toolbar.Action.LAMP, Vector2(x + 18, 618))
			_place(MainScript.Toolbar.Action.LAMP, Vector2(x + 48, 662))
	_place(MainScript.Toolbar.Action.FARM, Vector2(340, 515))
	_place(MainScript.Toolbar.Action.LAMP, Vector2(480, 465))
	_place(MainScript.Toolbar.Action.LAMP, Vector2(1330, 465))
	world._select_tool(MainScript.Toolbar.Action.HAND)
	world.world_state.notify_edited()


func _place(action: int, at: Vector2) -> void:
	world._select_tool(action)
	world._begin_feature(at)
	world._finish_feature()
