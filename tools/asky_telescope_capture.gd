extends SceneTree
## Renders for Etapa IV-E2 (interactive telescope), tablet
## 2000x1200, no --headless. Run:
##   Godot --path . --resolution 2000x1200 \
##     --script res://tools/asky_telescope_capture.gd -- \
##     --output=<dir> --size=2000x1200
## Pins from work/astronomical-sky-iv-telescope.md section 9 (real
## high objects). Prints first-open time and draw-call counts into
## metadata.measurements.

const Support := preload("res://tests/test_support.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")

var world
var sky_state
var destination := ""
var _rejected := 0
var _meta := {"shots": {}, "measurements": {}}
var _desired_jd := 0.0
var _revision := ""
## Optional --only=name1,name2 subset filter for fast debugging
## renders: sections outside the subset still run their (cheap,
## synchronous) scene calls but skip the long frame waits and
## never save a PNG.
var _only: Array = []
var _section_wanted := true


func _initialize() -> void:
	run.call_deferred()


func _validate_destination() -> bool:
	if destination.is_empty():
		push_error("ASKY-TEL needs --output=<dir>")
		return false
	var normalized := destination.replace("\\", "/")
	if normalized.contains("vlacky") or normalized.contains("vláčky"):
		var lower := normalized.to_lower()
		if lower.contains("/appdata/local/temp/") or lower.contains("/temp/"):
			return true
		push_error("ASKY-TEL output must be a temp folder, got: " + destination)
		return false
	return true


func run() -> void:
	var wanted_size := Vector2i(2000, 1200)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			destination = arg.trim_prefix("--output=")
		elif arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			if parts.size() == 2:
				wanted_size = Vector2i(parts[0].to_int(), parts[1].to_int())
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=").split(",", false)
	if not _validate_destination():
		quit(2)
		return
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = wanted_size
	sky_state = world.sky_state
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	world._set_season("winter")
	world.world_state.notify_edited()
	sky_state.sky_mode = "astronomical"
	sky_state.latitude_deg = 49.0
	sky_state.longitude_deg = 16.0
	_pin(2026, 4, 8, 22, 0)
	world.set_view_mode(1)
	await _ready_3d()
	world.view_mode.view.model_lod_enabled = true
	world.view_mode.view.sync(0.0)
	sky_state.time.set_clock_events("", {})
	sky_state.time._manual_anchor_jd = 0.0
	world._day_sample_timer = -9999.0
	world.view_mode.view.astronomical_sky.snap_to(world.world_state)
	world._refresh_day_light(true)
	world.view_mode.view.sync(0.0)
	var explorer = world.view_mode._explorer
	var sky = world.view_mode.view.astronomical_sky
	for i in 120:
		await process_frame
		if explorer.entry_shown():
			break
	explorer.enter()
	await _frames(30)
	# Jupiter: real view (variant A), then B and C for comparison.
	_section_wanted = _wanted_any(["jupiter_real", "eyepiece_b", "eyepiece_c", "jupiter_detail", "seq_1_field3", "seq_2_field04", "seq_3_detail"])
	var jupiter := _find(sky, "planet", "jupiter")
	_aim_dir(jupiter, 45.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	await _frames(10)
	explorer.open_telescope()
	var tel = explorer.telescope()
	await _frames(60)
	tel.field_deg = 0.8
	tel._refresh(true)
	explorer.update_camera(0.0)
	await _frames(60)
	_meta["measurements"]["first_open_msec"] = tel.first_open_msec
	_meta["measurements"]["draw_calls_real"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	print("ASKY-TEL first_open_ms=", tel.first_open_msec, " draw_calls_real=", _meta["measurements"]["draw_calls_real"])

	await _shot("jupiter_real", "Jupiter skutecny pohled 0,8 stupne s Galileovymi mesici (okular A)")
	tel.eyepiece_variant = "B"
	await _frames(20)
	await _shot("eyepiece_b", "Jupiter realny pohled, varianta okularu B (kovovy ramecek)")
	tel.eyepiece_variant = "C"
	await _frames(20)
	await _shot("eyepiece_c", "Jupiter realny pohled, varianta okularu C (hvezdicova osa)")
	tel.eyepiece_variant = "A"
	tel.enter_detail("jupiter")
	explorer.update_camera(0.0)
	await _frames(60)
	_meta["measurements"]["draw_calls_detail"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	print("ASKY-TEL draw_calls_detail=", _meta["measurements"]["draw_calls_detail"])
	await _shot("jupiter_detail", "Jupiter detail (stylizace, teply ramecek, mesice ve stejnem meritku)")
	tel.exit_detail()
	# Zoom sequence frames (for a GIF strip).
	tel.field_deg = 3.0
	tel._refresh(true)
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("seq_1_field3", "Sekvence: pole 3 stupne na Jupiter")
	tel.field_deg = 0.4
	tel._refresh(true)
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("seq_2_field04", "Sekvence: pole 0,4 stupne na Jupiter")
	tel.enter_detail("jupiter")
	explorer.update_camera(0.0)
	await _frames(30)
	await _shot("seq_3_detail", "Sekvence: prechod do detailu")
	tel.close()
	# Saturn detail at the 2017 opposition pin (2017-09-20
	# 21:00: rings near maximum opening, ~+26 deg -- the
	# 2025-09-21 pin sits at the ring-plane crossing, where the
	# rings are honestly edge-on and nearly invisible).
	_section_wanted = _wanted("saturn_detail")
	_pin(2017, 9, 20, 21, 0)
	await _frames(60)
	explorer.update_camera(0.0)
	var saturn := _find(sky, "planet", "saturn")
	_aim_dir(saturn, 45.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	await _frames(10)
	explorer.open_telescope()
	tel = explorer.telescope()
	tel.enter_detail("saturn")
	explorer.update_camera(0.0)
	await _frames(60)
	await _shot("saturn_detail", "Saturn detail s prstenci (stylizace)")
	tel.close()
	# Explorer-vs-telescope comparison on the same place: Jupiter
	# at the everyday 45 degree view, then the 3-degree field.
	_section_wanted = _wanted_any(["compare_explorer", "compare_telescope"])
	_aim_dir(jupiter, 45.0)
	await _frames(30)
	await _shot("compare_explorer", "Bezny pohled na Jupiter (45 stupnu)")
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	await _frames(10)
	explorer.open_telescope()
	tel = explorer.telescope()
	tel.field_deg = 3.0
	tel._refresh(true)
	explorer.update_camera(0.0)
	await _frames(60)
	await _shot("compare_telescope", "Dalekohled na totez misto (pole 3 stupne)")
	tel.close()
	# Moon: full (2025-01-13) and evening crescent (2025-01-04).
	_section_wanted = _wanted("moon_full")
	_pin(2025, 1, 13, 22, 0)
	await _frames(60)
	var moon := _find(sky, "moon", "moon")
	if not moon.is_empty():
		_aim_dir(moon, 45.0)
		explorer.tap_at(root.get_visible_rect().size * 0.5)
		await _frames(10)
		explorer.open_telescope()
		tel = explorer.telescope()
		tel.field_deg = 1.2
		tel._refresh(true)
		explorer.update_camera(0.0)
		await _frames(60)
		await _shot("moon_full", "Mesic v uplnku, skutecne pole 1,2 stupne (2K textura)")
		tel.close()
	elif _section_wanted:
		push_error("ASKY-TEL full Moon not found at the pinned instant")
		_rejected += 1
	_section_wanted = _wanted("moon_crescent")
	_pin(2025, 1, 4, 18, 30)
	await _frames(60)
	moon = _find(sky, "moon", "moon")
	if not moon.is_empty():
		_aim_dir(moon, 45.0)
		explorer.tap_at(root.get_visible_rect().size * 0.5)
		await _frames(10)
		explorer.open_telescope()
		tel = explorer.telescope()
		tel.field_deg = 1.2
		tel._refresh(true)
		explorer.update_camera(0.0)
		await _frames(60)
		await _shot("moon_crescent", "Vecerni srpek Mesice ve skutecnem poli 1,2 stupne")
		tel.close()
	elif _section_wanted:
		push_error("ASKY-TEL crescent Moon not found at the pinned instant")
		_rejected += 1
	# Mars detail (opposition 2025-01-16; the IV-E1 section 9 pin
	# said 2026-01-16, when Mars sits next to the Sun -- probe
	# verified alt 45.7 deg, vmag -1.38 at the corrected instant)
	# and Venus crescent detail (2025-02-15 18:30, probed:
	# alt 24.7 deg, illuminated 0.27, Sun already -12 deg).
	_pin(2025, 1, 16, 21, 0)
	await _frames(60)
	await _planet_detail_shot(sky, explorer, "mars", "mars_detail", "Mars detail (stylizace)")
	_pin(2025, 2, 15, 18, 30)
	await _frames(60)
	await _planet_detail_shot(sky, explorer, "venus", "venus_detail", "Venuse jako srpek v detailu (stylizace)")
	# Pleiades in the real 3-degree field (faint stars to mag 8).
	_section_wanted = _wanted("pleiades_real")
	_pin(2026, 1, 16, 21, 0)
	await _frames(60)
	explorer._clear_selection()
	# Probed Pleiades alt/az at the pin: az 211.0, alt 62.5
	# (the old az 105 / el 55 aim missed the cluster entirely).
	_aim(211.0, 62.5, 45.0)
	explorer.open_telescope()
	tel = explorer.telescope()
	tel.field_deg = 3.0
	tel._refresh(true)
	explorer.update_camera(0.0)
	await _frames(90)
	await _shot("pleiades_real", "Plejady ve skutecnem poli 3 stupne (slabe hvezdy do mag 8)")
	tel.close()
	# Sun block: scan the Jan 31 twilight for a minute with the
	# Sun up while the explorer stays available (crescent Moon).
	_section_wanted = _wanted("sun_block")
	var sun_ok := false
	for minute in range(15 * 60 + 50, 17 * 60 + 10, 5):
		_pin(2025, 1, 31, minute / 60, minute % 60)
		if sky.sun_dir.y > 0.0 and sky.explorer_available():
			sun_ok = true
			break
	if sun_ok:
		explorer._clear_selection()
		explorer.az_deg = fposmod(rad_to_deg(atan2(sky.sun_dir.x, -sky.sun_dir.z)), 360.0)
		explorer.el_deg = rad_to_deg(asin(clampf(sky.sun_dir.y, -1.0, 1.0)))
		explorer.open_telescope()
		tel = explorer.telescope()
		await _frames(60)
		if tel._sun_blocked:
			await _shot("sun_block", "Blokace Slunce: zavrena clona okularu, Slunce se nekresli")
		else:
			push_error("ASKY-TEL sun block did not engage")
			_rejected += 1
		tel.close()
	elif _section_wanted:
		push_error("ASKY-TEL no twilight minute with Sun up and explorer available")
		_rejected += 1
	# Standard (shader-free) fallback, as on PowerVR phones: Jupiter
	# and Saturn details drawn as textured spheres.
	var kind_before := str(sky.renderer_kind)
	sky.set_renderer_kind("standard")
	_pin(2026, 4, 8, 22, 0)
	await _frames(30)
	await _planet_detail_shot(sky, explorer, "jupiter", "standard_jupiter_detail", "Standard fallback: Jupiter detail jako texturovana koule")
	_pin(2017, 9, 20, 21, 0)
	await _frames(30)
	await _planet_detail_shot(sky, explorer, "saturn", "standard_saturn_detail", "Standard fallback: Saturn detail jako koule s prstenci")
	sky.set_renderer_kind(kind_before)
	_finish()


## One planet detail shot at the current pin: select the planet
## in the explorer, open the telescope, enter its detail.
func _planet_detail_shot(sky: Node, explorer: Node, body: String, shot_name: String, label: String) -> void:
	_section_wanted = _wanted(shot_name)
	if not _section_wanted:
		return
	var desc := _find(sky, "planet", body)
	if desc.is_empty():
		push_error("ASKY-TEL planet %s not found at the pinned instant" % body)
		_rejected += 1
		return
	_aim_dir(desc, 45.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	await _frames(10)
	explorer.open_telescope()
	var tel = explorer.telescope()
	tel.enter_detail(body)
	explorer.update_camera(0.0)
	await _frames(60)
	_meta["measurements"]["draw_calls_" + shot_name] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	await _shot(shot_name, label)
	tel.close()


func _pin(year: int, month: int, day: int, hour: int, minute: int) -> void:
	sky_state.set_custom_datetime(year, month, day, hour, minute, 0.0, 60)
	_desired_jd = SkyMath.julian_date(year, month, day, hour, minute, 0.0, 60)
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
		# Freeze the day clock at the pin (the automatic sample
		# would otherwise drift the instant away between shots)
		# and refresh the planet layer to the pinned instant.
		sky_state.time.set_clock_events("", {})
		sky_state.time._manual_anchor_jd = 0.0
		world._day_sample_timer = -9999.0
		sky_state.time.clock_paused = true
		sky_state.time.time_paused = true
		vm.view.astronomical_sky.refresh(world.world_state, 0.0, true)
		vm.view.sync(0.0)
	print("ASKY-TEL pin %04d-%02d-%02d %02d:%02d jd=%.5f delta_min=%.2f phase=%s" % [
		year, month, day, hour, minute, _desired_jd, _jd_delta_min(),
		str(world.world_state.day_light_sample.get("phase", "?"))])


func _find(sky: Node, kind: String, body: String) -> Dictionary:
	for entry in sky.visible_sky_objects(true, 3.0):
		var found: Dictionary = entry
		if str(found.get("kind", "")) == kind and str(found.get("body_key", "")) == body:
			return found
	return {}


func _finish() -> void:
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	_save_metadata()
	print("ASKY-TEL renders written to ", destination, " rejected=", _rejected)
	quit(1 if _rejected > 0 else 0)


func _wanted_any(names: Array) -> bool:
	if _only.is_empty():
		return true
	for n in names:
		if _only.has(n):
			return true
	return false


func _wanted(name: String) -> bool:
	return _wanted_any([name])


func _frames(count: int) -> void:
	var total := count if _section_wanted else mini(count, 3)
	for i in total:
		await process_frame
		await RenderingServer.frame_post_draw


func _ready_3d() -> void:
	for i in 300:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing:
			return
	push_error("3D view did not finish preparing")


func _aim(az_deg: float, el_deg: float, fov_deg: float) -> void:
	var explorer = world.view_mode._explorer
	explorer.az_deg = az_deg
	explorer.el_deg = el_deg
	explorer.fov_deg = fov_deg
	explorer.update_camera(0.0)


func _aim_dir(descriptor: Dictionary, fov_deg: float) -> void:
	if descriptor.is_empty() or not descriptor.has("dir"):
		push_warning("ASKY-TEL _aim_dir with empty descriptor")
		return
	var dir: Vector3 = descriptor["dir"]
	_aim(fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0), float(descriptor["alt_deg"]), fov_deg)


func _jd_delta_min() -> float:
	if _desired_jd <= 0.0:
		return 0.0
	return absf(float(sky_state.resolve_jd_utc()) - _desired_jd) * 1440.0


func _shot(name: String, label: String) -> void:
	if not _section_wanted:
		return
	await _frames(60)
	if _jd_delta_min() > 1.0:
		_rejected += 1
		push_error("REJECT %s: effective JD %d min off the pinned instant" % [name, int(_jd_delta_min())])
		return
	var final_path := destination.path_join(name + ".png")
	var tmp_path := destination.path_join(name + ".tmp.png")
	DirAccess.make_dir_recursive_absolute(destination)
	var image := root.get_texture().get_image()
	var error := image.save_png(tmp_path)
	if error != OK:
		_rejected += 1
		push_error("SAVE FAILED %s: save_png error %d -> %s" % [name, error, tmp_path])
		return
	error = DirAccess.rename_absolute(tmp_path, final_path)
	if error != OK:
		_rejected += 1
		push_error("RENAME FAILED %s: error %d" % [name, error])
		return
	print("%s %s OK" % [name, image.get_size()])
	_record_meta(name, label)


func _record_meta(name: String, label: String) -> void:
	var jd: float = sky_state.resolve_jd_utc()
	var cam = world.view_mode.view.camera
	var cam_pos: Vector3 = cam.global_position
	var fwd: Vector3 = -cam.global_basis.z
	var explorer = world.view_mode._explorer
	var tel = explorer.telescope()
	if _revision.is_empty():
		_revision = _git_revision()
	(_meta["shots"] as Dictionary)[name] = {
		"file": name + ".png",
		"git_revision": _revision,
		"label": label,
		"jd_utc": jd,
		"latitude_deg": float(sky_state.latitude_deg),
		"longitude_deg": float(sky_state.longitude_deg),
		"camera_pos": [cam_pos.x, cam_pos.y, cam_pos.z],
		"camera_forward": [fwd.x, fwd.y, fwd.z],
		"camera_pitch_deg": rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0))),
		"camera_yaw_deg": fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0),
		"camera_fov_deg": cam.fov,
		"explorer": {
			"active": explorer.active,
			"az_deg": explorer.az_deg,
			"el_deg": explorer.el_deg,
			"selected_id": str(explorer.selected.get("id", "")),
		},
		"telescope": tel.snapshot() if tel != null else {},
		"viewport_size": [root.size.x, root.size.y],
		"renderer": str(world.view_mode.view.astronomical_sky.get("renderer_kind")),
	}
	print("META %s az=%.1f el=%.1f fov=%.1f selected=%s" % [
		name, explorer.az_deg, explorer.el_deg, cam.fov, str(explorer.selected.get("id", ""))])


func _save_metadata() -> void:
	if _revision.is_empty():
		_revision = _git_revision()
	_meta["capture"] = {
		"tool": "tools/asky_telescope_capture.gd",
		"git_revision": _revision,
		"viewport_size": [root.size.x, root.size.y],
		"latitude_deg": float(sky_state.latitude_deg) if sky_state != null else 0.0,
		"longitude_deg": float(sky_state.longitude_deg) if sky_state != null else 0.0,
		"model_lod_enabled": true,
		"godot": Engine.get_version_info().get("string", ""),
		"captured_utc": Time.get_datetime_string_from_system(true),
		"rejected": _rejected,
	}
	var final_path := destination.path_join("metadata.json")
	var tmp_path := destination.path_join("metadata.json.tmp")
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("ASKY-TEL metadata open failed: %s" % tmp_path)
		return
	file.store_string(JSON.stringify(_meta, "\t"))
	file.close()
	var error := DirAccess.rename_absolute(tmp_path, final_path)
	if error != OK:
		push_error("ASKY-TEL metadata rename failed: error %d" % error)


func _git_revision() -> String:
	var args := PackedStringArray(["rev-parse", "HEAD"])
	var output: Array = []
	var code := OS.execute("git", args, output, true)
	if code == 0 and not output.is_empty():
		return str(output[0]).strip_edges()
	return "unknown"
