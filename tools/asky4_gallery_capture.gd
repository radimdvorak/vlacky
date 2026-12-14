extends SceneTree
## Reproducible Etapa IV gallery renders (2000x1200 tablet, no
## --headless: nothing renders there and the process hangs). Every
## 3D shot sets view.model_lod_enabled = true (project rule).
## Driven by tools/asky4_gallery.py, which also runs
## tools/asky_telescope_capture.gd (telescope section) and builds
## index.html from the metadata.json files written here.
##
##   godot --path . --resolution 2000x1200 \
##     --script res://tools/asky4_gallery_capture.gd -- \
##     --output=%TEMP%\vlacky-asky4-gallery\renders \
##     [--only=constellations,seasons,planetarium,sequence,standard,telescope1deg]
##
## --output is validated before the first write (outside %TEMP%,
## inside the project, or through a symlink/junction segment is
## refused). Shots land as <name>.tmp.png and are renamed onto their
## final names; metadata.json (per shot: pin date/time, locality,
## camera az/el/FOV, renderer, git revision, constellation and
## explorer state) is published last. Shots that cannot be made are
## recorded under "missing" with a reason instead of failing the run.
##
## Sections:
##   constellations  9 constellations x 5 layers (stars / lines /
##                   gentle art / highlighted after tap / named)
##                   at per-constellation night pins (49 N, 16 E,
##                   constellation high above the horizon), plus
##                   two neighbour group views.
##   seasons         4 seasons x south/north in observation mode
##                   with artwork (winter in snow weather).
##   planetarium     gold entry star (overview + cab), entering
##                   observation mode, zenith, compass, planet and
##                   constellation selection, parents sky panel.
##   sequence        entry -> look around -> tap Leo -> artwork
##                   fades in -> telescope -> Jupiter -> detail ->
##                   back (8 frames, no animation recording).
##   standard        shader-free fallback: Leo with artwork.
##   telescope1deg   Jupiter at a true 1.0 deg field (the reused
##                   telescope tool covers 3 deg and 0.4 deg).

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")

const LAT := 49.0
const LON := 16.0

## Per-constellation pins (local civil time + UTC offset minutes):
## [id, Czech name, year, month, day, hour, minute, offset]
## chosen so the constellation culminates high (alt roughly
## 40-80 deg) in deep night at 49 N, 16 E.
const CONSTELLATION_PINS := [
	["Ori", "Orion", 2025, 1, 16, 22, 0, 60],
	["CMa", "Velký pes", 2025, 1, 16, 22, 0, 60],
	["Cnc", "Rak", 2025, 2, 24, 22, 0, 60],
	["Leo", "Lev", 2025, 3, 20, 22, 0, 60],
	["UMa", "Velká medvědice", 2025, 4, 10, 22, 0, 120],
	["UMi", "Malá medvědice", 2025, 1, 16, 21, 0, 60],
	["Dra", "Drak", 2025, 5, 10, 23, 0, 120],
	["Cyg", "Labuť", 2025, 8, 20, 22, 0, 120],
	["Peg", "Pegas", 2025, 9, 20, 22, 30, 120],
]
const LEO_PIN := [2025, 3, 20, 22, 0, 60]
const JUPITER_PIN := [2026, 4, 8, 22, 0, 60]

var destination := ""
var only: Array = []
var world
var sky_state
var _temp_root := ""
var _rejected := 0
var _meta := {"shots": {}, "missing": {}}
var _desired_jd := 0.0
var _pin_label := ""
var _revision := ""
var _cur_season := "winter"
var _cur_weather := "clear"


func _initialize() -> void:
	run.call_deferred()


func _wanted(section: String) -> bool:
	return only.is_empty() or only.has(section)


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
			only = arg.trim_prefix("--only=").split(",", false)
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
	_cur_weather = "clear"
	world._set_season("winter")
	_cur_season = "winter"
	world.world_state.notify_edited()
	sky_state.sky_mode = "astronomical"
	sky_state.latitude_deg = LAT
	sky_state.longitude_deg = LON
	_pin(2025, 1, 16, 21, 0, 60)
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
	if not explorer.entry_shown():
		for i in 120:
			await process_frame
			if explorer.entry_shown():
				break
	# Every section observes from this open-field focus; without it
	# the default focus sits inside the village rows and a roof
	# occludes both the frames and the explorer tap rays.
	_frame_overview()
	await _frames(10)
	# Planetarium entry shots (outside observation mode) in the
	# closer village framing; the open-field focus comes after.
	if _wanted("planetarium") or _wanted("sequence"):
		_frame_entry()
		await _frames(90)
		if _wanted("planetarium"):
			await _shot("entry_gold_star", "planetarium", "Běžný 3D pohled: zlatá vstupní hvězda v pravém sloupci")
			var loco_id: int = world._trains[0].cars[0].get_instance_id()
			world.view_mode.set_mode(2, loco_id)
			await _frames(30)
			await _shot("entry_cab", "planetarium", "Vstupní hvězda v kabině lokomotivy")
			world.view_mode.set_mode(1)
			await _frames(10)
			_frame_overview()
			await _frames(30)
	if _wanted("constellations") or _wanted("seasons") or _wanted("planetarium") \
			or _wanted("sequence") or _wanted("standard") or _wanted("telescope1deg"):
		if not explorer.enter():
			push_error("ASKY4GAL explorer refused to enter")
			_rejected += 1
			_finish()
			return
	if _wanted("constellations"):
		await _section_constellations()
	if _wanted("seasons"):
		await _section_seasons()
	if _wanted("planetarium"):
		await _section_planetarium()
	if _wanted("standard"):
		await _section_standard()
	if _wanted("telescope1deg"):
		await _section_telescope_1deg()
	if _wanted("sequence"):
		await _section_sequence()
	if _wanted("planetarium"):
		explorer.exit()
		await _frames(10)
		world.set_view_mode(0)
		await _frames(10)
		world._open_sky_settings()
		await _frames(10)
		world._sky_panel.scroll_body(100000.0)
		await _frames(10)
		await _shot("parents_sky", "planetarium", "Pro rodiče -> Obloha (nové volby Pozorování oblohy dole v panelu)")
	_finish()


func _finish() -> void:
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	_save_metadata()
	var missing_count: int = (_meta["missing"] as Dictionary).size()
	print("ASKY4GAL renders written to ", destination, " rejected=", _rejected, " missing=", missing_count)
	quit(1 if _rejected > 0 else 0)


## Layer comparison per constellation at its own culmination pin:
## stars only / stars+lines / gentle artwork (style B) / artwork
## highlighted after a real centre tap (style C) / with its Czech
## name (names option on; the ring is not drawn for constellations).
func _section_constellations() -> void:
	var sky = world.view_mode.view.astronomical_sky
	for pin in CONSTELLATION_PINS:
		var cid: String = pin[0]
		var cname: String = pin[1]
		_pin(int(pin[2]), int(pin[3]), int(pin[4]), int(pin[5]), int(pin[6]), int(pin[7]))
		await _frames(45)
		var desc := _find_constellation(cid)
		if desc.is_empty():
			for layer in ["stars", "lines", "gentle", "highlight", "named"]:
				_missing("%s_%s" % [cid, layer], "constellation %s: descriptor not above the horizon at its pin" % cid)
			continue
		var fov := _fov_for_radius(float(desc.get("radius_deg", 8.0)))
		sky_state.names_enabled = false
		sky.set_constellation_selected("")
		# Stars only.
		sky.set_constellation_lines_mode("off")
		sky.set_constellation_art_mode("off")
		_aim_dir(desc, fov)
		await _frames(25)
		await _shot("%s_stars" % cid, "constellations", "%s: jen hvězdy" % cname)
		# Stars + lines.
		sky.set_constellation_lines_mode("all")
		_aim_dir(desc, fov)
		await _frames(25)
		await _shot("%s_lines" % cid, "constellations", "%s: hvězdy a spojnice" % cname)
		# Gentle artwork (saved style B, this constellation only).
		sky.set_constellation_style("B")
		sky.set_constellation_art_mode("selected")
		sky.set_constellation_selected(cid)
		_aim_dir(desc, fov)
		await _frames(60)
		await _shot("%s_gentle" % cid, "constellations", "%s: jemná ilustrace" % cname)
		# Highlighted after a real tap (explorer forces style C).
		sky.set_constellation_selected("")
		var tapped := await _tap_constellation(desc, cid)
		if tapped:
			await _frames(110)
			await _shot("%s_highlight" % cid, "constellations", "%s: zvýrazněná ilustrace po výběru" % cname)
			sky_state.names_enabled = true
			await _frames(30)
			await _shot("%s_named" % cid, "constellations", "%s: s českým názvem (volba Názvy objektů)" % cname)
			sky_state.names_enabled = false
		else:
			_missing("%s_highlight" % cid, "tap did not select %s at its pin" % cid)
			_missing("%s_named" % cid, "tap did not select %s at its pin" % cid)
		sky.set_constellation_selected("")
	# Neighbour groups: gentle artwork of all, wide field.
	sky.set_constellation_lines_mode("all")
	sky.set_constellation_art_mode("all")
	sky.set_constellation_style("B")
	sky.set_constellation_selected("")
	sky_state.names_enabled = false
	_pin(2025, 1, 16, 22, 0, 60)
	await _frames(45)
	_aim(168.0, 40.0, 75.0)
	await _frames(90)
	await _shot("group_winter_ori_cma_tau", "constellations", "Skupina: Orion, Velký pes a Býk (zimní obloha)")
	_pin(2025, 8, 20, 22, 0, 120)
	await _frames(45)
	_aim(152.0, 58.0, 75.0)
	await _frames(90)
	await _shot("group_summer_cyg_lyr_aql", "constellations", "Skupina: Labuť, Lyra a Orel (letní trojúhelník)")


func _fov_for_radius(radius_deg: float) -> float:
	return clampf(radius_deg * 2.6 + 14.0, 38.0, 75.0)


func _find_constellation(cid: String) -> Dictionary:
	for entry in world.view_mode.view.astronomical_sky.visible_sky_objects(true, 3.0):
		var found: Dictionary = entry
		if str(found.get("kind", "")) == "constellation" and str(found.get("body_key", "")) == cid:
			return found
	return {}


func _find_body(kind: String, body: String) -> Dictionary:
	for entry in world.view_mode.view.astronomical_sky.visible_sky_objects(true, 3.0):
		var found: Dictionary = entry
		if str(found.get("kind", "")) == kind and str(found.get("body_key", "")) == body:
			return found
	return {}


## Centre tap with the proven offset fallback (a bright point object
## may sit on the reference centre). Returns true when the explorer
## selection is the wanted constellation afterwards.
func _tap_constellation(desc: Dictionary, cid: String) -> bool:
	var explorer = world.view_mode._explorer
	var dir: Vector3 = desc["dir"]
	var base_az := fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)
	var base_el := float(desc["alt_deg"])
	var fov := _fov_for_radius(float(desc.get("radius_deg", 8.0)))
	for offset in [Vector2(0, 0), Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6), Vector2(10, 4), Vector2(-10, -4)]:
		_aim(fposmod(base_az + offset.x, 360.0), clampf(base_el + offset.y, -15.0, 90.0), fov)
		explorer.tap_at(root.get_visible_rect().size * 0.5)
		if str((explorer.selected as Dictionary).get("body_key", "")) == cid:
			return true
	# Bright stars on the centre win every offset tap (Orion): the
	# explorer cycles its ranked candidates on repeated centre taps
	# at the same screen point, so walk the cycle to our target.
	_aim(base_az, base_el, fov)
	for i in 12:
		explorer.tap_at(root.get_visible_rect().size * 0.5)
		if str((explorer.selected as Dictionary).get("body_key", "")) == cid:
			return true
	print("ASKY4GAL tap missed constellation ", cid)
	return false


## Four seasons in observation mode with artwork of all gentle
## constellations, looking south and north. Winter keeps clear
## weather over the snow-covered winter landscape: with snow
## weather the star penalty (mag +1.8, attenuation 0.45) leaves
## the artwork nearly invisible (first gallery run, winter_south).
func _section_seasons() -> void:
	var sky = world.view_mode.view.astronomical_sky
	sky.set_constellation_lines_mode("all")
	sky.set_constellation_art_mode("all")
	sky.set_constellation_style("B")
	sky.set_constellation_selected("")
	sky_state.names_enabled = false
	var seasons := [
		["winter", "Zima (sněhem pokrytá krajina)", 2025, 1, 16, 21, 0, 60, "clear"],
		["spring", "Jaro", 2025, 4, 15, 22, 0, 120, "clear"],
		["summer", "Léto", 2025, 7, 15, 23, 0, 120, "clear"],
		["autumn", "Podzim", 2025, 10, 15, 22, 0, 120, "clear"],
	]
	for spec in seasons:
		world._set_season(str(spec[0]))
		world._set_weather(str(spec[8]))
		_cur_season = str(spec[0])
		_cur_weather = str(spec[8])
		world.world_state.notify_edited()
		_pin(int(spec[2]), int(spec[3]), int(spec[4]), int(spec[5]), int(spec[6]), int(spec[7]))
		_aim(180.0, 32.0, 60.0)
		await _frames(90)
		await _shot("%s_south" % str(spec[0]), "seasons", "%s: noc v pozorování k jihu s ilustracemi" % str(spec[1]))
		_aim(0.0, 32.0, 60.0)
		await _frames(60)
		await _shot("%s_north" % str(spec[0]), "seasons", "%s: noc v pozorování k severu s ilustracemi" % str(spec[1]))
	world._set_weather("clear")
	_cur_weather = "clear"


## In-mode planetarium moments at the winter pin (Mars/Jupiter
## high, Leo rising in the south-east; the asky4 capture proofs).
func _section_planetarium() -> void:
	var sky = world.view_mode.view.astronomical_sky
	var explorer = world.view_mode._explorer
	_pin(2025, 1, 16, 21, 0, 60)
	await _frames(45)
	sky.set_constellation_lines_mode("all")
	sky.set_constellation_art_mode("selected")
	sky.set_constellation_style("B")
	sky_state.names_enabled = false
	_aim(180.0, 30.0, 60.0)
	await _frames(40)
	await _shot("explore_south", "planetarium", "Vstup do režimu pozorování: volné rozhlížení k jihu")
	_aim(120.0, 90.0, 60.0)
	await _frames(40)
	await _shot("explore_zenith", "planetarium", "Volné rozhlížení: zenit (90 stupňů)")
	_aim(0.0, 38.0, 55.0)
	await _frames(40)
	await _shot("compass_north", "planetarium", "Kompas: při pohledu na sever je severní hrot nahoře")
	var jupiter := _find_body("planet", "jupiter")
	if jupiter.is_empty():
		_missing("selection_planet", "Jupiter descriptor missing at the winter pin")
	else:
		_aim_dir(jupiter, 50.0)
		explorer.tap_at(root.get_visible_rect().size * 0.5)
		if str((explorer.selected as Dictionary).get("body_key", "")) == "jupiter":
			await _frames(30)
			await _shot("selection_planet", "planetarium", "Výběr planety: kroužek kolem Jupiteru")
		else:
			_missing("selection_planet", "centre tap did not select Jupiter")
	var leo := _find_constellation("Leo")
	if leo.is_empty():
		_missing("selection_constellation", "Leo descriptor missing at the winter pin")
	elif await _tap_constellation(leo, "Leo"):
		await _frames(110)
		await _shot("selection_constellation", "planetarium", "Výběr souhvězdí: Lev se zvýrazněnou ilustrací")
	else:
		_missing("selection_constellation", "tap did not select Leo")


## Shader-free fallback (standard): Leo with lines and gentle
## artwork drawn as textured geometry, as on PowerVR phones.
func _section_standard() -> void:
	var sky = world.view_mode.view.astronomical_sky
	var explorer = world.view_mode._explorer
	var kind_before := str(sky.renderer_kind)
	# Find Leo in the shader sky first: after the renderer switch the
	# layer (and the explorer, which auto-exits when the sky is
	# briefly unavailable) needs frames to come back.
	world._set_season("spring")
	_cur_season = "spring"
	world.world_state.notify_edited()
	_pin(LEO_PIN[0], LEO_PIN[1], LEO_PIN[2], LEO_PIN[3], LEO_PIN[4], LEO_PIN[5])
	await _frames(60)
	var leo := _find_constellation("Leo")
	for retry in 6:
		if not leo.is_empty():
			break
		# The season rebuild can keep the layer visibility/basis
		# unsettled for a while; poll instead of giving up at once.
		await _frames(30)
		leo = _find_constellation("Leo")
	if leo.is_empty():
		_missing("standard_constellation_leo", "Leo descriptor missing at its pin (standard) after settle retries")
		return
	sky.set_renderer_kind("standard")
	await _frames(60)
	if not explorer.active:
		explorer.enter()
	await _frames(30)
	sky.set_constellation_lines_mode("all")
	sky.set_constellation_art_mode("selected")
	sky.set_constellation_style("B")
	sky.set_constellation_selected("Leo")
	_aim_dir(leo, _fov_for_radius(float(leo.get("radius_deg", 8.0))))
	await _frames(120)
	await _shot("standard_constellation_leo", "standard", "Standard fallback: Lev se spojnicemi a jemnou ilustrací bez shaderů")
	sky.set_constellation_selected("")
	sky.set_renderer_kind(kind_before)


## Jupiter at a true 1.0 degree field (3 deg and 0.4 deg frames
## come from the reused telescope capture tool).
func _section_telescope_1deg() -> void:
	var explorer = world.view_mode._explorer
	var sky = world.view_mode.view.astronomical_sky
	_pin(JUPITER_PIN[0], JUPITER_PIN[1], JUPITER_PIN[2], JUPITER_PIN[3], JUPITER_PIN[4], JUPITER_PIN[5])
	await _frames(45)
	if not explorer.active:
		# The explorer auto-exits when the sky is briefly unavailable
		# (e.g. across the standard-renderer switch); re-enter.
		explorer.enter()
		await _frames(30)
	explorer._clear_selection()
	var jupiter := _find_body("planet", "jupiter")
	if jupiter.is_empty():
		_missing("telescope_zoom_1deg", "Jupiter descriptor missing at the telescope pin")
		return
	_aim_dir(jupiter, 45.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	await _frames(10)
	if not explorer.open_telescope():
		_missing("telescope_zoom_1deg", "telescope did not open on Jupiter")
		return
	var tel = explorer.telescope()
	tel.field_deg = 1.0
	tel._refresh(true)
	explorer.update_camera(0.0)
	await _frames(60)
	await _shot("telescope_zoom_1deg", "telescope", "Dalekohled: Jupiter v pravém poli 1,0 stupně")
	tel.close()


## One continuous visit at the Leo pin: entry -> look around ->
## aim Leo -> tap Leo (fade-in) -> artwork -> telescope on
## Jupiter -> detail -> back to the Leo view. Still frames only.
func _section_sequence() -> void:
	var sky = world.view_mode.view.astronomical_sky
	var explorer = world.view_mode._explorer
	_pin(LEO_PIN[0], LEO_PIN[1], LEO_PIN[2], LEO_PIN[3], LEO_PIN[4], LEO_PIN[5])
	world._set_season("spring")
	_cur_season = "spring"
	world._set_weather("clear")
	_cur_weather = "clear"
	world.world_state.notify_edited()
	await _frames(45)
	if explorer.active:
		explorer.exit()
	await _frames(10)
	_frame_entry()
	await _frames(60)
	await _shot("seq_1_entry", "sequence", "Sekvence 1/8: běžný pohled, zlatá hvězda zve k obloze")
	_frame_overview()
	await _frames(10)
	if not explorer.enter():
		for name in ["seq_2_enter", "seq_3_aim_leo", "seq_4_tap_leo", "seq_5_leo_art", "seq_6_telescope", "seq_7_detail", "seq_8_back"]:
			_missing(name, "explorer refused to enter for the sequence")
		return
	sky.set_constellation_lines_mode("all")
	sky.set_constellation_art_mode("selected")
	sky.set_constellation_style("B")
	sky_state.names_enabled = false
	_aim(180.0, 30.0, 60.0)
	await _frames(40)
	await _shot("seq_2_enter", "sequence", "Sekvence 2/8: vstup do režimu pozorování, rozhlédnutí k jihu")
	var leo := _find_constellation("Leo")
	if leo.is_empty():
		for name in ["seq_3_aim_leo", "seq_4_tap_leo", "seq_5_leo_art", "seq_6_telescope", "seq_7_detail", "seq_8_back"]:
			_missing(name, "Leo descriptor missing at the sequence pin")
		return
	_aim_dir(leo, _fov_for_radius(float(leo.get("radius_deg", 8.0))))
	await _frames(40)
	await _shot("seq_3_aim_leo", "sequence", "Sekvence 3/8: namířeno na Lva, zatím jen spojnice")
	if not await _tap_constellation(leo, "Leo"):
		for name in ["seq_4_tap_leo", "seq_5_leo_art"]:
			_missing(name, "tap did not select Leo in the sequence")
	else:
		await _frames(25)
		await _shot("seq_4_tap_leo", "sequence", "Sekvence 4/8: ťuk na Lva, ilustrace teprve nadechuje")
		await _frames(100)
		await _shot("seq_5_leo_art", "sequence", "Sekvence 5/8: ilustrace Lva se jemně objevila")
	var jupiter := _find_body("planet", "jupiter")
	if jupiter.is_empty():
		_missing("seq_6_telescope", "Jupiter descriptor missing at the sequence pin")
		_missing("seq_7_detail", "Jupiter descriptor missing at the sequence pin")
	else:
		_aim_dir(jupiter, 45.0)
		explorer.tap_at(root.get_visible_rect().size * 0.5)
		await _frames(10)
		if not explorer.open_telescope():
			_missing("seq_6_telescope", "telescope did not open in the sequence")
			_missing("seq_7_detail", "telescope did not open in the sequence")
			jupiter = {}
	if not jupiter.is_empty():
		var tel = explorer.telescope()
		tel.field_deg = 3.0
		tel._refresh(true)
		explorer.update_camera(0.0)
		await _frames(60)
		await _shot("seq_6_telescope", "sequence", "Sekvence 6/8: dalekohled na Jupiter v poli 3 stupně")
		tel.enter_detail("jupiter")
		explorer.update_camera(0.0)
		await _frames(60)
		await _shot("seq_7_detail", "sequence", "Sekvence 7/8: stylizovaný detail Jupiteru")
		tel.close()
		await _frames(30)
	leo = _find_constellation("Leo")
	if not leo.is_empty() and await _tap_constellation(leo, "Leo"):
		await _frames(100)
	else:
		_aim(180.0, 30.0, 60.0)
		await _frames(40)
	await _shot("seq_8_back", "sequence", "Sekvence 8/8: zpět v pozorování u Lva")


func _pin(year: int, month: int, day: int, hour: int, minute: int, offset: int) -> void:
	sky_state.set_custom_datetime(year, month, day, hour, minute, 0.0, offset)
	_desired_jd = SkyMath.julian_date(year, month, day, hour, minute, 0.0, offset)
	_pin_label = "%04d-%02d-%02d %02d:%02d UTC%+d" % [year, month, day, hour, minute, offset]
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
		sky_state.time.set_clock_events("", {})
		sky_state.time._manual_anchor_jd = 0.0
		world._day_sample_timer = -9999.0
		sky_state.time.clock_paused = true
		sky_state.time.time_paused = true
		vm.view.astronomical_sky.refresh(world.world_state, 0.0, true)
		vm.view.sync(0.0)
	print("ASKY4GAL pin %s jd=%.5f delta_min=%.2f phase=%s" % [
		_pin_label, _desired_jd, _jd_delta_min(),
		str(world.world_state.day_light_sample.get("phase", "?"))])


func _jd_delta_min() -> float:
	if _desired_jd <= 0.0:
		return 0.0
	return absf(float(sky_state.resolve_jd_utc()) - _desired_jd) * 1440.0


func _aim(az_deg: float, el_deg: float, fov_deg: float) -> void:
	var explorer = world.view_mode._explorer
	explorer.az_deg = az_deg
	explorer.el_deg = el_deg
	explorer.fov_deg = fov_deg
	explorer.update_camera(0.0)


func _aim_dir(descriptor: Dictionary, fov_deg: float) -> void:
	if descriptor.is_empty() or not descriptor.has("dir"):
		push_warning("ASKY4GAL _aim_dir with empty descriptor")
		return
	var dir: Vector3 = descriptor["dir"]
	_aim(fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0), float(descriptor["alt_deg"]), fov_deg)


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
	# Open north field: the village rows stay a distant foreground
	# instead of swallowing the observer (focus inside a house row
	# put a roof over half the constellation frames in testing).
	mode._focus = mode.View.point(Vector2(1000, 300), 1.2)
	mode._distance = 15.0
	mode._update_camera(0.0)


## Close village framing for the outside-mode entry shots (the
## asky4 capture framing); the observer then stands among the
## houses, which is fine for a HUD shot but not for sky frames.
func _frame_entry() -> void:
	var mode = world.view_mode
	mode._yaw = -2.97
	mode.landscape_lift = 0.22
	mode._focus = mode.View.point(Vector2(1050, 580), 1.2)
	mode._distance = 15.0
	mode._update_camera(0.0)


func _missing(name: String, reason: String) -> void:
	(_meta["missing"] as Dictionary)[name] = {"reason": reason, "pin": _pin_label}
	print("MISSING %s: %s" % [name, reason])


func _shot(name: String, section: String, label: String) -> void:
	await _frames(60)
	if _jd_delta_min() > 1.0:
		_missing(name, "effective JD %.1f min off the pinned instant" % _jd_delta_min())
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
	_record_meta(name, section, label)


func _record_meta(name: String, section: String, label: String) -> void:
	var jd: float = sky_state.resolve_jd_utc()
	var cam = world.view_mode.view.camera
	var cam_pos: Vector3 = cam.global_position
	var fwd: Vector3 = -cam.global_basis.z
	var explorer = world.view_mode._explorer
	var tel = explorer.telescope() if explorer.active else null
	if _revision.is_empty():
		_revision = _git_revision()
	(_meta["shots"] as Dictionary)[name] = {
		"file": name + ".png",
		"section": section,
		"label": label,
		"git_revision": _revision,
		"jd_utc": jd,
		"local_time": _pin_label,
		"latitude_deg": LAT,
		"longitude_deg": LON,
		"season": _cur_season,
		"weather": _cur_weather,
		"camera_pos": [cam_pos.x, cam_pos.y, cam_pos.z],
		"camera_forward": [fwd.x, fwd.y, fwd.z],
		"camera_pitch_deg": rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0))),
		"camera_yaw_deg": fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0),
		"camera_fov_deg": cam.fov,
		"explorer": {
			"active": explorer.active,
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
		"telescope": tel.snapshot() if tel != null else {},
		"sun_alt_deg": float(SunMoon.sun_state(jd, LAT, LON)["alt_deg"]),
		"moon_alt_deg": float(SunMoon.moon_state(jd, LAT, LON)["alt_deg"]),
		"viewport_size": [root.size.x, root.size.y],
		"renderer": str(world.view_mode.view.astronomical_sky.get("renderer_kind")),
	}
	print("META %s az=%.1f el=%.1f fov=%.1f selected=%s renderer=%s" % [
		name, explorer.az_deg, explorer.el_deg, cam.fov,
		str(explorer.selected.get("id", "")),
		str(world.view_mode.view.astronomical_sky.get("renderer_kind"))])


func _save_metadata() -> void:
	if _revision.is_empty():
		_revision = _git_revision()
	_meta["capture"] = {
		"tool": "tools/asky4_gallery_capture.gd",
		"git_revision": _revision,
		"viewport_size": [root.size.x, root.size.y],
		"latitude_deg": LAT,
		"longitude_deg": LON,
		"model_lod_enabled": true,
		"rejected": _rejected,
	}
	var final_path := destination.path_join("metadata.json")
	var tmp_path := destination.path_join("metadata.json.tmp")
	if not _check_write_target(final_path) or not _check_write_target(tmp_path):
		return
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("ASKY4GAL metadata open failed: %s" % tmp_path)
		return
	file.store_string(JSON.stringify(_meta, "\t"))
	file.close()
	var error := DirAccess.rename_absolute(tmp_path, final_path)
	if error != OK:
		push_error("ASKY4GAL metadata rename failed: error %d" % error)


## --- Village (shared provenance with asky4_capture.gd) ---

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


## --- Destination safety (same discipline as asky4_capture.gd) ---

func _validate_destination() -> bool:
	if destination.is_empty() or destination.begins_with("user://") or destination.begins_with("res://"):
		push_error("ASKY4GAL refused --output (empty, user:// or res://): %s" % destination)
		return false
	var temp_raw := OS.get_environment("TEMP")
	if temp_raw.strip_edges().is_empty():
		temp_raw = OS.get_environment("TMP")
	if temp_raw.strip_edges().is_empty():
		push_error("ASKY4GAL refused --output: neither %%TEMP%% nor %%TMP%% is set")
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
		push_error("ASKY4GAL refused --output inside the project checkout: %s (use %%TEMP%%)" % destination)
		return false
	if dest_cmp != temp_cmp and not dest_cmp.begins_with(temp_cmp + "/"):
		push_error("ASKY4GAL refused --output outside %%TEMP%%: %s" % destination)
		return false
	_temp_root = temp_dir
	var bad_segment := _link_segment_of(dest_abs)
	if not bad_segment.is_empty():
		push_error("ASKY4GAL refused --output through a symlink/junction under %%TEMP%%: %s (segment %s)" % [destination, bad_segment])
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
	var parts := rel.split("/", false)
	var probe := _temp_root
	for part in parts:
		probe = probe + "/" + part
		if _is_link_at(probe):
			return probe
	return ""


func _check_write_target(path_abs: String) -> bool:
	var bad := _link_segment_of(path_abs)
	if not bad.is_empty():
		push_error("ASKY4GAL refused write through a symlink/junction or outside %%TEMP%%: %s (segment %s)" % [path_abs, bad])
		return false
	return true


func _git_revision() -> String:
	var out: Array = []
	var code := OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "HEAD"], out, true)
	if code == 0 and not out.is_empty():
		return str(out[0]).strip_edges()
	return ""
