extends SceneTree
## Visual set for Astronomical Sky IV-C (Sky Explorer): the entry
## star from overview and cab, looking south and north (Polaris),
## the zenith, zoom and centre-tap selections of a planet and the
## Moon, and the parent sky panel - at one deterministic night
## (2025-01-16 21:00 CET, 49 N 16 E: Mars and Jupiter high, the Moon
## low in the east, Polaris at alt ~49 in the north). Every 3D shot
## sets view.model_lod_enabled = true (project rule), but unlike
## asky3 the HUD stays visible: the icons, compass and selection
## ring are the subject. The world is paused for determinism (the
## production entry tap refuses while paused, so the capture enters
## and aims through the explorer API directly; geometry, camera and
## shading are the live production ones).
##
## Needs a real renderer (NEVER --headless):
##   godot --path <project> --resolution 2000x1200 \
##     --script res://tools/asky4_capture.gd -- \
##     --output=%TEMP%\vlacky-asky4-renders\iv-c2\tablet
## --output is validated before the first write (outside %TEMP%,
## inside the project, or through a symlink/junction segment is
## refused). Shots land as <name>.tmp.png and are renamed onto their
## final names; metadata.json (date/time, place, camera pose,
## explorer state, git revision per shot) is published last through
## its own tmp+rename. Unlike asky3 there is no runs/<id> layer:
## each --output folder is one resolution's set and a rerun refreshes
## it deliberately.

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")

const LAT := 49.0
const LON := 16.0

var destination := ""
var world
var sky_state
var _temp_root := ""
var _rejected := 0
var _meta := {"shots": {}}
var _desired_jd := 0.0
var _revision := ""


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var wanted_size := Vector2i(2000, 1200)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			destination = arg.trim_prefix("--output=")
		elif arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			if parts.size() == 2:
				wanted_size = Vector2i(parts[0].to_int(), parts[1].to_int())
	if not _validate_destination():
		quit(2)
		return
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = wanted_size
	sky_state = world.sky_state
	_populate_village()
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	world._set_season("winter")
	world.world_state.notify_edited()
	# Pinned instant exactly as asky3's _pin_auto_instant: desired JD
	# from the calendar math (not from resolve), clock unfrozen for
	# the pin, then the automatic sample, then a sky snap after the
	# view exists so the fade starts at the night target.
	sky_state.sky_mode = "astronomical"
	sky_state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_desired_jd = SkyMath.julian_date(2025, 1, 16, 21, 0, 0.0, 60)
	sky_state.time.clock_paused = false
	sky_state.time.time_paused = false
	world.set_day_auto(true)
	world._refresh_day_light(true)
	print("ASKY4PIN desired_jd=%.5f effective_jd=%.5f delta_min=%.3f phase=%s" % [
		_desired_jd, float(sky_state.resolve_jd_utc()), _jd_delta_min(),
		str(world.world_state.day_light_sample.get("phase", "?"))])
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
	var view = world.view_mode
	var explorer = view._explorer
	# Entry from the overview (the star on the right column).
	_frame_overview()
	await _frames(90)
	await _shot("entry_landscape", "Vstupní hvězda v nadhledu (noc, astronomická obloha)")
	# Entry from the cab of the locomotive.
	var loco_id: int = world._trains[0].cars[0].get_instance_id()
	view.set_mode(2, loco_id)
	await _frames(30)
	await _shot("entry_cab", "Vstupní hvězda v kabině lokomotivy")
	view.set_mode(1)
	await _frames(10)
	# Inside the mode: south, north to Polaris, zenith.
	if not explorer.enter():
		push_error("ASKY4 explorer refused to enter")
		_rejected += 1
		_finish()
		return
	_aim(180.0, 28.0, 60.0)
	await _frames(30)
	await _shot("explore_south", "Pozorování k jihu (kompas: jih nahoře, sever červeně dole)")
	_aim(0.0, 45.0, 55.0)
	await _frames(30)
	await _shot("explore_north", "Pozorování k severu s Polárkou a kompasem")
	_aim(120.0, 90.0, 60.0)
	await _frames(30)
	await _shot("explore_zenith", "Zenit (90 stupňů)")
	var objects: Array = world.view_mode.view.astronomical_sky.visible_sky_objects(true, 3.0)
	var jupiter: Dictionary = {}
	var moon: Dictionary = {}
	for entry in objects:
		var found: Dictionary = entry
		if str(found.get("body_key", "")) == "jupiter":
			jupiter = found
		elif str(found.get("kind", "")) == "moon":
			moon = found
	if jupiter.is_empty() or moon.is_empty():
		push_error("ASKY4 missing Jupiter or Moon at the pinned instant")
		_rejected += 1
		_finish()
		return
	_aim_dir(jupiter, 27.0)
	await _frames(30)
	await _shot("explore_zoom", "Zoom (úzké zorné pole 27 stupňů) na Jupiter")
	_aim_dir(jupiter, 50.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	await _frames(10)
	await _shot("selection_planet", "Výběr planety (kroužek kolem Jupiteru)")
	sky_state.names_enabled = true
	_aim_dir(moon, 50.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	await _frames(10)
	await _shot("selection_moon", "Výběr Měsíce s volitelným českým názvem (volba názvy zapnuta)")
	sky_state.names_enabled = false
	# Constellation picks (IV-A/B merged): Leo, Orion and Ursa Major
	# on this January night; a tap inside each radius reveals its
	# style-C artwork over the gentle lines of all the others. The
	# aim offsets fall back around a bright point object if one sits
	# on the reference centre.
	var sky_objects: Array = world.view_mode.view.astronomical_sky.visible_sky_objects(true, 3.0)
	var constellation_shots := [
		["Leo", "selection_leo", "Výběr souhvězdí Lev (styl C)"],
		["Ori", "selection_orion", "Výběr souhvězdí Orion (styl C)"],
		["UMa", "selection_uma", "Výběr souhvězdí Velká medvědice (styl C)"],
	]
	for spec in constellation_shots:
		var wanted: String = spec[0]
		var chosen: Dictionary = {}
		for entry in sky_objects:
			var found: Dictionary = entry
			if str(found.get("kind", "")) == "constellation" and str(found.get("body_key", "")) == wanted:
				chosen = found
				break
		if chosen.is_empty() or not bool(chosen.get("has_art", false)):
			push_error("ASKY4 missing constellation %s with artwork" % wanted)
			_rejected += 1
			continue
		var dir: Vector3 = chosen["dir"]
		var base_az := fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)
		var base_el := float(chosen["alt_deg"])
		var picked_ok := false
		for offset in [Vector2(0, 0), Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6), Vector2(10, 4), Vector2(-10, -4)]:
			_aim(fposmod(base_az + offset.x, 360.0), clampf(base_el + offset.y, -15.0, 90.0), 45.0)
			explorer.tap_at(root.get_visible_rect().size * 0.5)
			if str((explorer.selected as Dictionary).get("body_key", "")) == wanted:
				picked_ok = true
				break
		if not picked_ok:
			push_error("ASKY4 tap did not select %s (got %s)" % [wanted, str((explorer.selected as Dictionary).get("id", ""))])
			_rejected += 1
			continue
		await _frames(120)
		await _shot(spec[1], spec[2])
	# All-available artwork (gentle saved style through the toggle).
	explorer._cycle_constellations()
	_aim(195.0, 38.0, 55.0)
	await _frames(150)
	await _shot("explore_all_art", "Režim všech obrázků (jemný uložený styl)")
	# A bright star inside a constellation: the star wins the tap
	# and the layer only boosts its lines (set_highlighted, no art).
	var inside_star: Dictionary = {}
	var inside_constellation := ""
	for entry in sky_objects:
		var star_found: Dictionary = entry
		if str(star_found.get("kind", "")) != "star":
			continue
		var sdir: Vector3 = star_found["dir"]
		for centry in sky_objects:
			var c_found: Dictionary = centry
			if str(c_found.get("kind", "")) != "constellation" or float(c_found.get("radius_deg", 0.0)) <= 0.0:
				continue
			if rad_to_deg(sdir.angle_to(c_found["dir"] as Vector3)) <= float(c_found["radius_deg"]):
				inside_star = star_found
				inside_constellation = str(c_found.get("body_key", ""))
				break
		if not inside_star.is_empty():
			break
	if not inside_star.is_empty():
		# Selected-only artwork for this shot: "all" would flood the
		# frame with every faint figure and hide the line highlight.
		world.view_mode.view.astronomical_sky.set_constellation_art_mode("selected")
		_aim_dir(inside_star, 45.0)
		explorer.tap_at(root.get_visible_rect().size * 0.5)
		if str((explorer.selected as Dictionary).get("kind", "")) == "star":
			await _frames(60)
			await _shot("selection_star_in_constellation", "Hvězda uvnitř souhvězdí %s (zvýrazněné spojnice, bez obrázku)" % inside_constellation)
		else:
			push_error("ASKY4 star-in-constellation tap missed the star")
			_rejected += 1
	else:
		push_error("ASKY4 no bright star inside a constellation at the pinned instant")
		_rejected += 1
	# Icon state: the 3-state constellations button cycled to off
	# (dimmed dipper icon, no lines and no artwork).
	for _i in 3:
		if explorer.constellation_toggle_state() == 0:
			break
		explorer._cycle_constellations()
	_aim(195.0, 38.0, 55.0)
	await _frames(60)
	await _shot("icons_off", "3-stavové tlačítko souhvězdí vypnuto (bledá ikonka dipperu, bez spojnic)")
	# Constellation name label (review P2 #1 round 2): the ring is
	# gone for constellations, the optional name must still show.
	var leo_named: Dictionary = {}
	for entry in sky_objects:
		var found_named: Dictionary = entry
		if str(found_named.get("kind", "")) == "constellation" and str(found_named.get("body_key", "")) == "Leo":
			leo_named = found_named
			break
	if not leo_named.is_empty():
		world.view_mode.view.astronomical_sky.set_constellation_art_mode("selected")
		world.view_mode.view.astronomical_sky.set_constellation_lines_mode("all")
		sky_state.names_enabled = true
		_aim_dir(leo_named, 45.0)
		explorer.tap_at(root.get_visible_rect().size * 0.5)
		if str((explorer.selected as Dictionary).get("body_key", "")) == "Leo":
			await _frames(120)
			await _shot("selection_leo_named", "Výběr Lva s českým názvem (volba názvy zapnuta, bez kroužku)")
		else:
			push_error("ASKY4 named-Leo tap missed Leo")
			_rejected += 1
		sky_state.names_enabled = false
	explorer.exit()
	await _frames(10)
	world.set_view_mode(0)
	await _frames(10)
	world._open_sky_settings()
	await _frames(10)
	world._sky_panel.scroll_body(100000.0)
	await _frames(10)
	await _shot("parents_sky", "Pro rodiče -> Obloha (řádky Kompas, Názvy objektů a Namluvené názvy dole)")
	_finish()


func _finish() -> void:
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	_save_metadata()
	print("ASKY4 renders written to ", destination, " rejected=", _rejected)
	quit(1 if _rejected > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


func _ready_3d() -> void:
	for i in 300:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing:
			return
	push_error("3D view did not finish preparing")


func _frame_overview() -> void:
	var mode = world.view_mode
	mode._yaw = -2.97
	mode.landscape_lift = 0.22
	mode._focus = mode.View.point(Vector2(1050, 580), 1.2)
	mode._distance = 15.0
	mode._update_camera(0.0)


func _aim(az_deg: float, el_deg: float, fov_deg: float) -> void:
	var explorer = world.view_mode._explorer
	explorer.az_deg = az_deg
	explorer.el_deg = el_deg
	explorer.fov_deg = fov_deg
	explorer.update_camera(0.0)


func _aim_dir(descriptor: Dictionary, fov_deg: float) -> void:
	var dir: Vector3 = descriptor["dir"]
	_aim(fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0), float(descriptor["alt_deg"]), fov_deg)


func _jd_delta_min() -> float:
	if _desired_jd <= 0.0:
		return 0.0
	return absf(float(sky_state.resolve_jd_utc()) - _desired_jd) * 1440.0


func _shot(name: String, label: String) -> void:
	await _frames(60)
	if _jd_delta_min() > 1.0:
		_rejected += 1
		push_error("REJECT %s: effective JD %d min off the pinned instant" % [name, int(_jd_delta_min())])
		return
	var final_path := destination.path_join(name + ".png")
	var tmp_path := destination.path_join(name + ".tmp.png")
	if not _check_write_target(final_path) or not _check_write_target(tmp_path):
		_rejected += 1
		return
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
	if _revision.is_empty():
		_revision = _git_revision()
	(_meta["shots"] as Dictionary)[name] = {
		"file": name + ".png",
		"git_revision": _revision,
		"label": label,
		"jd_utc": jd,
		"local_time": "2025-01-16 21:00 CET (UTC+1)",
		"latitude_deg": LAT,
		"longitude_deg": LON,
		"season": "winter",
		"weather": "clear",
		"camera_pos": [cam_pos.x, cam_pos.y, cam_pos.z],
		"camera_forward": [fwd.x, fwd.y, fwd.z],
		"camera_pitch_deg": rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0))),
		"camera_yaw_deg": fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0),
		"camera_fov_deg": cam.fov,
		"explorer": {
			"active": explorer.active,
			"entry_visible": explorer.entry_shown(),
			"az_deg": explorer.az_deg,
			"el_deg": explorer.el_deg,
			"fov_deg": explorer.fov_deg,
			"selected_id": str(explorer.selected.get("id", "")),
			"constellation_selected": str(sky_state.constellation_selected),
			"constellation_lines_mode": str(sky_state.constellation_lines_mode),
			"constellation_art_mode": str(sky_state.constellation_art_mode),
			"constellation_style": str(sky_state.constellation_style),
			"constellation_scope": str(sky_state.constellation_scope),
			"compass": sky_state.compass,
			"names_enabled": sky_state.names_enabled,
		},
		"sun_alt_deg": float(SunMoon.sun_state(jd, LAT, LON)["alt_deg"]),
		"moon_alt_deg": float(SunMoon.moon_state(jd, LAT, LON)["alt_deg"]),
		"viewport_size": [root.size.x, root.size.y],
		"renderer": str(world.view_mode.view.astronomical_sky.get("renderer_kind")),
	}
	print("META %s az=%.1f el=%.1f fov=%.1f selected=%s" % [
		name, explorer.az_deg, explorer.el_deg, cam.fov, str(explorer.selected.get("id", ""))])


func _save_metadata() -> void:
	var final_path := destination.path_join("metadata.json")
	var tmp_path := destination.path_join("metadata.json.tmp")
	if not _check_write_target(final_path) or not _check_write_target(tmp_path):
		return
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("ASKY4 metadata open failed: %s" % tmp_path)
		return
	file.store_string(JSON.stringify(_meta, "\t"))
	file.close()
	var error := DirAccess.rename_absolute(tmp_path, final_path)
	if error != OK:
		push_error("ASKY4 metadata rename failed: error %d" % error)


## --- Village (shared provenance with asky2/asky3 captures) ---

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


func _place(action: int, at: Vector2) -> void:
	world._select_tool(action)
	world._begin_feature(at)
	world._finish_feature()


## --- Destination safety (same discipline as asky3, one run deep) ---

func _validate_destination() -> bool:
	if destination.is_empty() or destination.begins_with("user://") or destination.begins_with("res://"):
		push_error("ASKY4 refused --output (empty, user:// or res://): %s" % destination)
		return false
	var temp_raw := OS.get_environment("TEMP")
	if temp_raw.strip_edges().is_empty():
		temp_raw = OS.get_environment("TMP")
	if temp_raw.strip_edges().is_empty():
		push_error("ASKY4 refused --output: neither %%TEMP%% nor %%TMP%% is set")
		return false
	var dest_abs := destination
	if not dest_abs.is_absolute_path():
		dest_abs = ProjectSettings.globalize_path("res://").path_join(dest_abs)
	dest_abs = dest_abs.replace("\\", "/").simplify_path().trim_suffix("/")
	var project_dir := ProjectSettings.globalize_path("res://").replace("\\", "/").simplify_path().trim_suffix("/")
	var temp_dir := temp_raw.replace("\\", "/").simplify_path().trim_suffix("/")
	var dest_cmp := dest_abs.to_lower()
	var project_cmp := project_dir.to_lower()
	var temp_cmp := temp_dir.to_lower()
	if dest_cmp == project_cmp or dest_cmp.begins_with(project_cmp + "/"):
		push_error("ASKY4 refused --output inside the project checkout: %s (use %%TEMP%%)" % destination)
		return false
	if dest_cmp != temp_cmp and not dest_cmp.begins_with(temp_cmp + "/"):
		push_error("ASKY4 refused --output outside %%TEMP%%: %s" % destination)
		return false
	_temp_root = temp_dir
	var bad_segment := _link_segment_of(dest_abs)
	if not bad_segment.is_empty():
		push_error("ASKY4 refused --output through a symlink/junction under %%TEMP%%: %s (segment %s)" % [destination, bad_segment])
		return false
	destination = dest_abs
	return true


func _norm_abs(path: String) -> String:
	return path.replace("\\", "/").simplify_path().trim_suffix("/")


func _is_link_at(path_abs: String) -> bool:
	var parent := DirAccess.open(path_abs.get_base_dir())
	if parent == null:
		return false
	return parent.is_link(path_abs)


func _link_segment_of(path_abs: String) -> String:
	var norm := _norm_abs(path_abs)
	if _temp_root.is_empty():
		return norm
	var norm_cmp := norm.to_lower()
	var root_cmp := _temp_root.to_lower()
	if norm_cmp != root_cmp and not norm_cmp.begins_with(root_cmp + "/"):
		return norm
	var rel := norm.substr(_temp_root.length())
	var probe := _temp_root
	for part in rel.split("/", false):
		probe = probe + "/" + part
		if _is_link_at(probe):
			return probe
	return ""


func _check_write_target(path_abs: String) -> bool:
	var bad := _link_segment_of(path_abs)
	if not bad.is_empty():
		push_error("ASKY4 refused write through a symlink/junction or outside %%TEMP%%: %s (segment %s)" % [path_abs, bad])
		return false
	return true


func _git_revision() -> String:
	var out: Array = []
	var code := OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "HEAD"], out, true)
	if code == 0 and not out.is_empty():
		return str(out[0]).strip_edges()
	return ""
