extends RefCounted
## Celestial Atlas Package 2 checks: markers preference & persistence,
## label layout & hysteresis, symbol overlap, projection parity,
## real ViewMode._input routing (tap/drag/pinch/Back/SkyDate exclusivity),
## generalized glide, telescope hand-over, camera restore, finder cancel
## and zero idle cost when unused.

const CelestialAtlasPanel := preload("res://scripts/view3d/celestial_atlas_panel.gd")
const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
const CelestialGuide := preload("res://scripts/view3d/celestial_guide.gd")
const CelestialMarkers := preload("res://scripts/view3d/celestial_markers.gd")
const CelestialResolver := preload("res://scripts/astronomy/celestial_resolver.gd")
const ObservationFinder := preload("res://scripts/astronomy/observation_finder.gd")
const GraphicsSettings := preload("res://scripts/view3d/graphics_settings.gd")
const SkyTelescope := preload("res://scripts/view3d/sky_telescope.gd")
const SkyExplorer := preload("res://scripts/view3d/sky_explorer.gd")
const TestSupport := preload("res://tests/test_support.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const DayLight := preload("res://scripts/astronomy/day_light.gd")
const VehiclePick := preload("res://scripts/view3d/vehicle_pick.gd")
const SkyState := preload("res://scripts/astronomy/sky_state.gd")
const SkyTime := preload("res://scripts/astronomy/sky_time.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")


static func run(check: Callable) -> void:
	_preference_persistence_checks(check)
	_marker_rules_and_layout_checks(check)
	_atlas_layout_sizes_checks(check)


static func run_in_tree(runner, check: Callable) -> void:
	await _explorer_ui_checks(runner, check)


static func _preference_persistence_checks(check: Callable) -> void:
	var st := SkyState.new()
	check.call(st.celestial_markers_mode == "off", "Default celestial_markers_mode is off")
	var defs := GraphicsSettings.sky_defaults()
	check.call(defs.get("celestial_markers_mode", "") == "off", "GraphicsSettings sky_defaults has celestial_markers_mode = off")
	var tmp := OS.get_temp_dir().path_join("vlacky-atlas-prefs-%d.cfg" % Time.get_ticks_usec())
	for m in ["off", "symbols", "names"]:
		st.celestial_markers_mode = m
		var err := GraphicsSettings.save_sky(tmp, st.to_dict())
		check.call(err == OK, "save_sky succeeds for celestial_markers_mode = %s" % m)
		var loaded := GraphicsSettings.load_sky(tmp)
		var st2 := SkyState.new()
		st2.from_dict(loaded)
		check.call(st2.celestial_markers_mode == m, "celestial_markers_mode round-trips %s" % m)
	st.from_dict({"celestial_markers_mode": "invalid"})
	check.call(st.celestial_markers_mode == "names", "Invalid celestial_markers_mode is ignored")
	DirAccess.remove_absolute(tmp)


static func _marker_rules_and_layout_checks(check: Callable) -> void:
	# Visibility rules: nothing below horizon, home, or faint unless target.
	check.call(not CelestialMarkers.should_show_marker({"id": "planet:mars", "status": "below"}, "symbols", "planet:mars"),
		"Below-horizon target gets no sky marker")
	check.call(not CelestialMarkers.should_show_marker({"id": "earth", "status": "home"}, "names", "earth"),
		"Earth gets no sky marker")
	check.call(not CelestialMarkers.should_show_marker({"id": "planet:mars", "status": "faint"}, "symbols", ""),
		"Faint non-target gets no marker")
	check.call(CelestialMarkers.should_show_marker({"id": "planet:mars", "status": "faint"}, "symbols", "planet:mars"),
		"Faint target gets a marker")
	check.call(CelestialMarkers.should_show_marker({"id": "planet:uranus", "status": "telescope_only"}, "symbols", "planet:uranus"),
		"telescope_only target gets a marker")
	check.call(not CelestialMarkers.should_show_marker({"id": "planet:uranus", "status": "telescope_only"}, "symbols", ""),
		"telescope_only non-target gets no marker")
	check.call(not CelestialMarkers.should_show_marker({"id": "planet:jupiter", "status": "visible"}, "off", "planet:jupiter", false),
		"Markers off with atlas closed draws no marker")
	check.call(CelestialMarkers.should_show_marker({"id": "planet:jupiter", "status": "visible"}, "off", "planet:jupiter", true),
		"Markers off with atlas open draws target ring only")
	check.call(not CelestialMarkers.should_show_marker({"id": "planet:saturn", "status": "visible"}, "off", "planet:jupiter", true),
		"Markers off with atlas open hides non-target markers")

	# Symbol overlap resolution (nested radii).
	var close := [
		{"id": "planet:venus", "center": Vector2(400, 300), "radius": 20.0},
		{"id": "planet:jupiter", "center": Vector2(404, 302), "radius": 20.0},
	]
	var sep := CelestialMarkers.resolve_symbol_radii(close, 1.0)
	check.call(float(sep[1]["radius"]) > float(sep[0]["radius"]) + 4.0,
		"Overlapping conjunction symbols separate via nested radii (%.1f vs %.1f)" % [float(sep[0]["radius"]), float(sep[1]["radius"])])

	# Conjunction label layout: no overlap, stays inside screen, avoids HUD, hysteresis holds side.
	var screen := Rect2(0, 0, 1280, 720)
	var hud := [Rect2(1140, 12, 128, 128), Rect2(12, 620, 80, 88)]
	var items := [
		{"id": "planet:venus", "center": Vector2(520, 260), "radius": 24.0, "text_size": Vector2(56, 18)},
		{"id": "planet:jupiter", "center": Vector2(548, 268), "radius": 31.0, "text_size": Vector2(56, 18)},
		{"id": "moon", "center": Vector2(1120, 90), "radius": 34.0, "text_size": Vector2(48, 18)},
	]
	var l1 := CelestialMarkers.layout_labels(items, screen, hud, {}, 1.0)
	var r0: Rect2 = l1["planet:venus"]["rect"]
	var r1: Rect2 = l1["planet:jupiter"]["rect"]
	var r2: Rect2 = l1["moon"]["rect"]
	check.call(not r0.intersects(r1), "Conjunction labels do not overlap")
	check.call(screen.encloses(r0) and screen.encloses(r1) and screen.encloses(r2), "Labels stay inside screen")
	check.call(not r2.intersects(hud[0]), "Label avoids compass HUD rect")
	# Hysteresis: small camera move keeps chosen sides.
	var prev := {}
	for k in l1:
		prev[k] = int(l1[k]["side"])
	var moved := [
		{"id": "planet:venus", "center": Vector2(526, 263), "radius": 24.0, "text_size": Vector2(56, 18)},
		{"id": "planet:jupiter", "center": Vector2(554, 271), "radius": 31.0, "text_size": Vector2(56, 18)},
		{"id": "moon", "center": Vector2(1120, 92), "radius": 34.0, "text_size": Vector2(48, 18)},
	]
	var l2 := CelestialMarkers.layout_labels(moved, screen, hud, prev, 1.0)
	check.call(int(l2["planet:venus"]["side"]) == prev["planet:venus"]
		and int(l2["planet:jupiter"]["side"]) == prev["planet:jupiter"],
		"Label hysteresis keeps previous sides across small camera move")


static func _atlas_layout_sizes_checks(check: Callable) -> void:
	# Required sizes at several UI scales, plus a ~400 px corridor where
	# nine 48 px tiles cannot fit one row: every tile and the object
	# strip must lie inside the card, no tiles may overlap, tiles stay
	# >= 48 logical px (scaled), and reading order stays catalog order
	# (Sun first, then the planets in solar order).
	var sizes := [
		["1280x720", Vector2(1280, 720), 100.0, 1140.0],
		["2000x1200", Vector2(2000, 1200), 100.0, 1860.0],
		["2400x1080", Vector2(2400, 1080), 100.0, 2260.0],
		["4:3 1024x768", Vector2(1024, 768), 100.0, 884.0],
		["portrait 720x1280", Vector2(720, 1280), 12.0, 708.0],
		["narrow 400px corridor on 1280x720", Vector2(1280, 720), 440.0, 840.0],
		["boundary 646px corridor on 1280x720", Vector2(1280, 720), 317.0, 963.0],
	]
	var catalog_ids: Array = CelestialCatalog.ids()
	for spec in sizes:
		var lbl0: String = spec[0]
		var sz0: Vector2 = spec[1]
		var ll0: float = spec[2]
		var rl0: float = spec[3]
		for sc in [1.0, 1.5, 2.0]:
			var lbl := "%s scale %.1f" % [lbl0, sc]
			# The narrow corridor scales with the UI scale (400 logical
			# px at scale 1); the other corridors are fixed logical px.
			var ll_use := ll0
			var rl_use := rl0
			if lbl0.begins_with("narrow"):
				ll_use = 640.0 - 200.0 * sc
				rl_use = 640.0 + 200.0 * sc
			var geo := CelestialAtlasPanel.compute_layout(sz0, sc, ll_use, rl_use, true)
			var card: Rect2 = geo["card_rect"]
			var strip: Rect2 = geo["strip_rect"]
			var tsize: float = float(geo["tile_size"])
			var tiles: Dictionary = geo["tile_rects"]
			check.call(tiles.size() == 12, "Atlas layout %s has all 12 tiles" % lbl)
			check.call(tsize >= 48.0 * sc, "Atlas layout %s tile size >= 48 px scaled (got %.1f)" % [lbl, tsize])
			check.call(Rect2(Vector2.ZERO, sz0).encloses(card), "Atlas layout %s card stays inside viewport (%s)" % [lbl, str(card)])
			check.call(card.position.x >= ll_use - 0.5 and card.end.x <= rl_use + 0.5,
				"Atlas layout %s card stays clear of left/right HUD limits" % lbl)
			check.call(card.encloses(strip), "Atlas layout %s strip lies inside the card (%s in %s)" % [lbl, str(strip), str(card)])
			var all_inside := true
			var ids_list: Array = tiles.keys()
			for id in ids_list:
				if not card.encloses(tiles[id]):
					all_inside = false
			check.call(all_inside, "Atlas layout %s every tile lies inside the card" % lbl)
			var overlap := false
			for i in ids_list.size():
				for j in range(i + 1, ids_list.size()):
					if (tiles[ids_list[i]] as Rect2).intersects(tiles[ids_list[j]]):
						overlap = true
			check.call(not overlap, "Atlas layout %s no two tiles overlap" % lbl)
			var strip_clear := true
			if strip.size.y > 0.0:
				for id in ids_list:
					var tr: Rect2 = tiles[id]
					if tr.position.y < strip.end.y - 0.5:
						strip_clear = false
			check.call(strip_clear, "Atlas layout %s tiles start below the strip" % lbl)
			var ordered: Array = ids_list.duplicate()
			ordered.sort_custom(func(a: String, b: String) -> bool:
				var ra: Rect2 = tiles[a]
				var rb: Rect2 = tiles[b]
				if absf(ra.position.y - rb.position.y) > 0.5:
					return ra.position.y < rb.position.y
				return ra.position.x < rb.position.x)
			check.call(ordered == catalog_ids, "Atlas layout %s reading order is catalog order (Sun first)" % lbl)
			if lbl0.begins_with("boundary") and is_equal_approx(sc, 1.0):
				# Exact one-row boundary at scale 1 (46 px inner gaps
				# budget): the card exactly fills the corridor and the
				# tiles sit evenly between the card pads.
				var sun_rect_b: Rect2 = tiles["sun"]
				var last_rect_b: Rect2 = tiles[catalog_ids[catalog_ids.size() - 1]]
				check.call(absf(card.position.x - ll_use) < 0.5 and absf(card.end.x - rl_use) < 0.5
					and absf(sun_rect_b.position.x - card.position.x - 10.0) < 0.5
					and absf(card.end.x - last_rect_b.end.x - 10.0) < 0.5,
					"Boundary 646px: card exactly within limits, tiles evenly placed (card=%s sun=%s last=%s)" % [
						str(card), str(sun_rect_b), str(last_rect_b)])
			if lbl0 == "2000x1200" and is_equal_approx(sc, 1.0):
				check.call(card.size.y <= sz0.y * 0.30,
					"Atlas height on 2000x1200 <= 30%% of screen height (got %.1f / %.1f)" % [card.size.y, sz0.y])
	# Without a selection there is no strip and the tiles still fit.
	var geo_n := CelestialAtlasPanel.compute_layout(Vector2(720, 1280), 1.5, 12.0, 708.0, false)
	var card_n: Rect2 = geo_n["card_rect"]
	var tiles_n: Dictionary = geo_n["tile_rects"]
	var inside_n := (geo_n["strip_rect"] as Rect2).size.y <= 0.0
	for id in tiles_n.keys():
		if not card_n.encloses(tiles_n[id]):
			inside_n = false
	check.call(inside_n and tiles_n.size() == 12,
		"Atlas layout portrait scale 1.5 without selection: no strip, every tile inside the card")


static func _touch(index: int, pos: Vector2, pressed: bool, canceled := false) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	ev.canceled = canceled
	return ev


static func _mouse_btn(pos: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = pos
	event.global_position = pos
	return event


static func _drag(index: int, pos: Vector2, rel: Vector2) -> InputEventScreenDrag:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	ev.relative = rel
	return ev


static func _key(code: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.physical_keycode = code
	return ev


static func _explorer_ui_checks(runner, check: Callable) -> void:
	var w = runner._world
	var vm: ViewMode = w.view_mode
	var ex: SkyExplorer = vm._explorer
	var state = w.sky_state
	var prev_persist: bool = w.persistence_enabled
	var prev_markers: String = state.celestial_markers_mode
	w.persistence_enabled = false

	# Set deterministic winter night with Jupiter, Moon, Pleiades, Polaris above horizon.
	state.sky_mode = "astronomical"
	state.latitude_deg = 49.0
	state.longitude_deg = 16.0
	state.set_custom_datetime(2026, 1, 15, 22, 0, 0.0, 60)
	state.celestial_markers_mode = "off"
	w._day_auto = false
	w.world_state.set_day_phase("night")
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	vm.set_mode(ViewMode.LANDSCAPE)
	await runner.process_frame
	if vm.view != null and vm.view.astronomical_sky != null:
		vm.view.astronomical_sky.snap_to(w.world_state)
	await runner.process_frame

	var entered: bool = ex.enter()
	check.call(entered, "SkyExplorer enters for Package 2 UI checks")
	var guide: CelestialGuide = ex.guide()
	var calls_before: int = guide.resolve_calls
	for _i in 3:
		ex.update_camera(0.016)
	check.call(guide.resolve_calls == calls_before and not guide.textures_loaded(),
		"Zero resolver calls and zero atlas textures loaded when markers off, atlas closed, no target")

	# Generalized glide: 350 -> 10 deg crosses 0 (short way), zenith stays stable, touch interrupts.
	ex.az_deg = 350.0
	ex.el_deg = 25.0
	ex.start_glide(func() -> Vector2: return Vector2(10.0, 40.0), 1.0)
	ex.update_camera(0.25)
	var mid_az := ex.az_deg
	check.call(mid_az > 350.0 or mid_az < 10.0,
		"Glide 350->10 takes short path across north (mid=%.1f)" % mid_az)
	# Touch interrupts glide at once.
	vm._input(_touch(0, Vector2(600, 300), true))
	var interrupted_az := ex.az_deg
	vm._input(_touch(0, Vector2(600, 300), false))
	ex.update_camera(0.5)
	check.call(not bool(ex.snapshot()["glide_active"]) and absf(ex.az_deg - interrupted_az) < 0.01,
		"Touch press interrupts glide immediately")
	# Zenith glide: el=84 with 170 deg azimuth difference ends exactly on target (<= 0.1 deg).
	ex.az_deg = 100.0
	ex.el_deg = 30.0
	ex.start_glide(func() -> Vector2: return Vector2(270.0, 84.0), 0.5)
	ex.update_camera(0.6)
	var az_err := absf(rad_to_deg(angle_difference(deg_to_rad(ex.az_deg), deg_to_rad(270.0))))
	check.call(az_err < 0.1 and absf(ex.el_deg - 84.0) < 0.1,
		"High-el glide (el=84, daz=170) ends exactly on target (az=%.2f el=%.2f err=%.2f)" % [ex.az_deg, ex.el_deg, az_err])
	# Only within 0.5 deg of zenith does azimuth hold steady.
	ex.az_deg = 123.0
	ex.el_deg = 30.0
	ex.start_glide(func() -> Vector2: return Vector2(270.0, 89.8), 0.5)
	ex.update_camera(0.6)
	check.call(absf(ex.az_deg - 123.0) < 0.01 and absf(ex.el_deg - 89.8) < 0.1,
		"Zenith-pole glide (el=89.8) keeps azimuth steady (az=%.1f el=%.1f)" % [ex.az_deg, ex.el_deg])

	# Open atlas via real ViewMode._input tap on left-column atlas button.
	var atlas_btn: Rect2 = ex.atlas_button_rect()
	var markers_btn: Rect2 = ex.markers_button_rect()
	var const_btn: Rect2 = ex.constellations_button_rect()
	var back_btn: Rect2 = ex._rects.get("back", Rect2())
	check.call(atlas_btn.size.x > 0.0 and markers_btn.size.x > 0.0 and const_btn.size.x > 0.0
		and not atlas_btn.intersects(back_btn) and atlas_btn.end.y <= back_btn.position.y
		and not const_btn.intersects(markers_btn) and not markers_btn.intersects(back_btn)
		and not const_btn.intersects(ex.telescope_rect()),
		"Thumb zones: atlas above back on the left, constellations/markers/telescope apart on the right")
	vm._input(_touch(1, atlas_btn.get_center(), true))
	vm._input(_touch(1, atlas_btn.get_center(), false))
	check.call(vm._atlas_open(), "Tap on atlas button opens shelf through ViewMode._input")
	check.call(guide.textures_loaded(), "Atlas thumbnails loaded lazily on first open")

	# Sky Date exclusivity: opening Sky Date closes atlas, opening atlas closes Sky Date.
	var date_entry: Rect2 = vm._sky_date_bar.entry_rect()
	if date_entry.size.x > 0.0:
		vm._input(_touch(2, date_entry.get_center(), true))
		vm._input(_touch(2, date_entry.get_center(), false))
		check.call(vm.is_date_bar_open() and not vm._atlas_open(), "Opening Sky Date closes atlas")
		vm._input(_touch(3, atlas_btn.get_center(), true))
		vm._input(_touch(3, atlas_btn.get_center(), false))
		check.call(vm._atlas_open() and not vm.is_date_bar_open(), "Opening atlas closes Sky Date")

	# Android Back closes atlas first, does not exit explorer.
	w.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check.call(not vm._atlas_open() and ex.active, "Android Back closes atlas before exiting explorer")
	# Escape closes atlas too.
	vm._atlas_panel.open()
	vm._input(_key(KEY_ESCAPE))
	check.call(not vm._atlas_open() and ex.active, "Escape closes atlas before exiting explorer")

	# Cycle markers mode via button: off -> symbols -> names -> off.
	vm._input(_touch(4, markers_btn.get_center(), true))
	vm._input(_touch(4, markers_btn.get_center(), false))
	check.call(ex.markers_mode() == "symbols", "Markers button cycles off -> symbols")
	vm._input(_touch(4, markers_btn.get_center(), true))
	vm._input(_touch(4, markers_btn.get_center(), false))
	check.call(ex.markers_mode() == "names", "Markers button cycles symbols -> names")
	ex.update_camera(0.016)
	await runner.process_frame

	# Projection parity with _selection_geometry at current render factor.
	ex.select_target("star:hr424", false)
	ex.az_deg = 0.0
	ex.el_deg = 49.0
	ex.update_camera(0.0)
	if not ex.selected.is_empty():
		var g1: Dictionary = ex._selection_geometry()
		var g2: Dictionary = ex.project_sky_dir(ex.selected["dir"], 0.0)
		check.call(not g1.is_empty() and not g2.is_empty() and (g1["center"] as Vector2).distance_to(g2["center"]) < 0.01,
			"project_sky_dir matches _selection_geometry exactly")

	# Marker tap selects + glides; drag and pinch over a marker do not select.
	ex.guide().refresh(vm.view.astronomical_sky, false, true)
	ex.update_camera(0.0)
	var polaris_item := {}
	var screen_rect := Rect2(Vector2.ZERO, ex._size)
	var all_on_screen := true
	for item in guide.last_drawn_markers:
		var rad_i := float(item["radius"])
		if not screen_rect.grow(rad_i + 0.5).has_point(item["center"]):
			all_on_screen = false
		if str(item["id"]) == "star:hr424":
			polaris_item = item
	check.call(all_on_screen, "Drawn markers stay within viewport bounds (no clamped off-screen labels)")
	if not polaris_item.is_empty():
		var pt: Vector2 = polaris_item["center"]
		guide.clear_target()
		ex._clear_selection()
		# Drag over marker must not select.
		vm._input(_touch(5, pt, true))
		vm._input(_drag(5, pt + Vector2(40, 0), Vector2(40, 0)))
		vm._input(_touch(5, pt + Vector2(40, 0), false))
		check.call(guide.target_id.is_empty(), "Drag over marker does not select it")
		# Pinch over marker must not select.
		vm._input(_touch(6, pt, true))
		vm._input(_touch(7, pt + Vector2(80, 0), true))
		vm._input(_drag(7, pt + Vector2(120, 0), Vector2(40, 0)))
		vm._input(_touch(7, pt + Vector2(120, 0), false))
		vm._input(_touch(6, pt, false))
		check.call(guide.target_id.is_empty(), "Pinch over marker does not select it")
		# Real tap selects and glides.
		ex.az_deg = 20.0
		ex.el_deg = 30.0
		ex.update_camera(0.0)
		await runner.process_frame
		var pt2: Vector2 = ex.project_sky_dir(guide.state_of("star:hr424")["dir"]).get("center", Vector2(-100, -100))
		vm._input(_touch(8, pt2, true))
		vm._input(_touch(8, pt2, false))
		check.call(guide.target_id == "star:hr424", "Tap on marker selects target")

	# Below-horizon target survives and glides to its azimuth just above horizon.
	ex.select_target("sun", true)
	ex.update_camera(1.2)
	check.call(guide.target_id == "sun" and ex.el_deg >= 0.0 and ex.el_deg <= 10.0,
		"Below-horizon Sun target survives and glides just above horizon (el=%.1f)" % ex.el_deg)

	# Live diurnal rotation moves directions smoothly between 5 Hz resolves without forcing resolve.
	var sky_live = vm.view.astronomical_sky
	guide.refresh(sky_live, false, true)
	var saved_jd: float = sky_live._last_jd
	var m45_base_dir: Vector3 = guide.live_dir("cluster:m45")
	var calls_rot: int = guide.resolve_calls
	sky_live._last_jd = saved_jd + 120.0 / 86400.0
	guide.prepare_live_rotation(sky_live)
	var m45_rot_dir: Vector3 = guide.live_dir("cluster:m45")
	var rot_deg := rad_to_deg(m45_base_dir.angle_to(m45_rot_dir))
	check.call(guide.resolve_calls == calls_rot and rot_deg > 0.25 and rot_deg < 0.65,
		"Live rotation moves M45 smoothly between resolves without resolve call (d=%.3f deg)" % rot_deg)
	# Direction must match a fresh resolve at the advanced instant: a
	# reversed (or missing) rotation lands ~1 deg off and fails here.
	var fresh_ctx_rot := CelestialResolver.context_at(saved_jd + 120.0 / 86400.0,
		float(state.latitude_deg), float(state.longitude_deg), "clear", "night", false, "storybook", null)
	var fresh_m45 := CelestialResolver.resolve_one("cluster:m45", fresh_ctx_rot)
	var fresh_dir: Vector3 = fresh_m45.get("dir", Vector3.ZERO)
	var fresh_err := 999.0
	if fresh_dir.length_squared() > 0.0:
		fresh_err = rad_to_deg(m45_rot_dir.angle_to(fresh_dir))
	check.call(guide.resolve_calls == calls_rot and fresh_err < 0.05,
		"Live rotation matches a fresh resolve at the advanced JD within 0.05 deg (err=%.4f deg)" % fresh_err)
	sky_live._last_jd = saved_jd
	guide.prepare_live_rotation(sky_live)

	# Telescope refusals for Sun, Earth (Uranus has a telescope path now).
	check.call(not ex.open_telescope_for_atlas("sun"), "Sun has no telescope path")
	check.call(not ex.open_telescope_for_atlas("earth"), "Earth has no telescope path")
	check.call(ex.atlas_descriptor_by_id("sun").is_empty(), "atlas_descriptor_by_id refuses Sun")

	# Stale marker hits inside telescope must be blocked and marker list cleared on open.
	var prev_fov := ex.fov_deg
	var prev_mode := ex.markers_mode()
	var stale_pt := Vector2(-100, -100)
	if not polaris_item.is_empty():
		stale_pt = polaris_item["center"]
	vm._atlas_panel.open()
	var m45_ok: bool = ex.open_telescope_for_atlas("cluster:m45")
	check.call(m45_ok and ex._telescope_on() and not vm._atlas_open(),
		"Telescope opens for Pleiades (cluster:m45) and hides atlas visually")
	if m45_ok:
		check.call(guide.last_drawn_markers.is_empty(), "Opening telescope clears last_drawn_markers")
		var desc_calls: int = guide.resolve_calls
		for _i in 3:
			ex.atlas_descriptor_by_id("cluster:m45")
		check.call(guide.resolve_calls == desc_calls,
			"atlas_descriptor_by_id reuses live rotation without forcing resolve")
		if stale_pt.x > 0.0:
			guide.clear_target()
			ex._clear_selection()
			ex.tap_at(stale_pt)
			check.call(guide.target_id.is_empty() and not bool(ex.snapshot()["glide_active"]),
				"Tap inside telescope with markers on ignores stale markers and does not glide")
		check.call(ex.telescope().target_id == "cluster:m45" and absf(ex.telescope().field_deg - 3.0) < 0.05,
			"Telescope targets cluster:m45 at 3.0 deg field")
		# A.1: With an unrelated guide target (Saturn), an empty-sky tap in telescope releases tracking.
		guide.set_target("planet:saturn")
		ex._clear_selection()
		ex.az_deg = 220.0
		ex.el_deg = 60.0
		ex.update_camera(0.0)
		var empty_pt: Vector2 = ex.telescope().eyepiece_geometry()["center"]
		if ex.telescope()._pick_in_eyepiece(empty_pt).is_empty():
			ex.telescope()._tap(empty_pt)
			check.call(ex.telescope().target_id.is_empty(),
				"Empty tap inside telescope releases tracking even when guide target is Saturn")
		else:
			# Fallback: call the same explorer tap path directly to verify no guide fallback.
			ex.tap_at(empty_pt)
			check.call(ex.telescope().target_id == "cluster:m45" or ex.selected.is_empty(),
				"Empty tap check reached valid sky")
		# A.3: Entering detail of Jupiter while guide target is Saturn and telescope target is empty
		# must NOT restore Saturn on exit_detail.
		guide.set_target("planet:saturn")
		ex.telescope().target_id = ""
		if ex.telescope().enter_detail("jupiter"):
			ex.telescope().exit_detail()
			check.call(ex.telescope().target_id.is_empty(),
				"exit_detail of Jupiter with guide target Saturn restores empty target (not Saturn)")
		ex.handle_go_back()
		check.call(not ex._telescope_on() and vm._atlas_open()
			and absf(ex.fov_deg - prev_fov) < 0.01 and ex.markers_mode() == prev_mode,
			"Back from telescope restores FOV, marker mode and reopens atlas")

	# Saturn detail hand-over (2025-11-15 20:00 CET) with Back twice.
	state.set_custom_datetime(2025, 11, 15, 20, 0, 0.0, 60)
	w._day_auto = false
	w.world_state.set_day_phase("night")
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	vm.view.astronomical_sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(vm.view.astronomical_sky, true, true)
	ex.select_target("planet:saturn", false)
	var saturn_ok: bool = ex.open_telescope_for_atlas("planet:saturn")
	check.call(saturn_ok and ex._telescope_on() and ex.telescope().detail_active
		and str(ex.telescope().detail_body) == "saturn",
		"Saturn atlas hand-over enters telescope detail view")
	if saturn_ok:
		# A.2: a detail opened straight from the atlas leaves to the
		# sky with the atlas open again on one Back (no stop at the
		# true-view dot); the guide target survives.
		ex._clear_selection()
		ex.handle_go_back()
		check.call(not ex._telescope_on() and vm._atlas_open()
			and guide.target_id == "planet:saturn",
			"One Back from atlas-opened Saturn detail closes the telescope and reopens the atlas")
		# Reopen from the atlas, then drive the rim toggle with real
		# touch events through ViewMode._input: detail -> true view
		# at the derived full-eyepiece field -> detail again.
		check.call(ex.open_telescope_for_atlas("planet:saturn") and ex.telescope().detail_active,
			"Saturn detail reopens from the atlas for the toggle flow")
		ex.update_camera(0.0)
		var toggle_rect_s: Rect2 = ex.telescope().detail_toggle_rect()
		check.call(ex.telescope().detail_toggle_body() == "saturn"
			and toggle_rect_s.size.x >= 64.0
			and Rect2(Vector2.ZERO, ex._size).encloses(toggle_rect_s),
			"Detail toggle offered for Saturn, >= 64 px and fully on screen (%s)" % str(toggle_rect_s))
		vm._input(_touch(50, toggle_rect_s.get_center(), true))
		vm._input(_touch(50, toggle_rect_s.get_center(), false))
		check.call(ex._telescope_on() and not ex.telescope().detail_active
			and ex.telescope().target_id == "planet:saturn",
			"Toggle touch from the detail returns to the true view tracking Saturn")
		check.call(absf(ex.telescope().field_deg - ex.telescope().full_eyepiece_field_deg()) < 0.001
			and absf(ex.telescope().full_eyepiece_field_deg() - 0.8) < 0.01,
			"Atlas hand-over field is the derived full-eyepiece limit (got %.3f)" % ex.telescope().field_deg)
		var geo_full: Dictionary = ex.telescope().eyepiece_geometry(1.5)
		check.call(absf(float(ex.telescope().eyepiece_geometry()["diameter"]) - float(geo_full["diameter"])) < 1.0,
			"The planet field keeps the full-size eyepiece")
		ex.update_camera(0.0)
		toggle_rect_s = ex.telescope().detail_toggle_rect()
		vm._input(_touch(51, toggle_rect_s.get_center(), true))
		vm._input(_touch(51, toggle_rect_s.get_center(), false))
		check.call(ex.telescope().detail_active and str(ex.telescope().detail_body) == "saturn",
			"Toggle touch in the true view enters the Saturn detail again")
		# Back from a toggle-entered detail returns to the true view.
		ex.handle_go_back()
		check.call(ex._telescope_on() and not ex.telescope().detail_active
			and ex.telescope().target_id == "planet:saturn",
			"Back from the toggle-entered detail returns to the true view")
		# A.3 pinch: out widens, in stays in the true view down to the
		# derived limit, and past the limit enters the detail.
		ex.telescope()._zoom_by(1.5)
		check.call(absf(ex.telescope().field_deg - 1.2) < 0.001 and not ex.telescope().detail_active,
			"Zoom out widens the planet field from the limit (got %.3f)" % ex.telescope().field_deg)
		ex.telescope()._zoom_by(0.8)
		check.call(absf(ex.telescope().field_deg - 0.96) < 0.001 and not ex.telescope().detail_active,
			"Zoom in above the full-eyepiece limit stays in the true view (got %.3f)" % ex.telescope().field_deg)
		ex.telescope()._zoom_by(0.8)
		check.call(ex.telescope().detail_active and str(ex.telescope().detail_body) == "saturn",
			"Zoom in past the full-eyepiece limit enters the Saturn detail")
		# Escape takes the same one-step Back path to the true view.
		var esc_ev := InputEventKey.new()
		esc_ev.physical_keycode = KEY_ESCAPE
		esc_ev.pressed = true
		vm._input(esc_ev)
		check.call(ex._telescope_on() and not ex.telescope().detail_active
			and ex.telescope().target_id == "planet:saturn",
			"Escape from the detail returns to the true view")
		ex.handle_go_back()
		check.call(not ex._telescope_on() and vm._atlas_open()
			and guide.target_id == "planet:saturn" and ex.markers_mode() == prev_mode,
			"Final Back closes the telescope, reopens the atlas, target and marker mode unchanged")

	# Good Time end-to-end on a below-horizon planet (Jupiter on 2025-11-15 20:00 CET rises later that night):
	# nothing moves before tap; real tap on result moves sky within 2 s, target becomes visible,
	# camera glides toward it, one undo restores sky.
	var jd_before_gt: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	ex.select_target("planet:jupiter", false)
	guide.refresh(vm.view.astronomical_sky, true, true)
	var jup_status_before := str(guide.state_of("planet:jupiter").get("status", ""))
	if jup_status_before != CelestialResolver.STATUS_VISIBLE:
		guide.start_finder("planet:jupiter", vm.view.astronomical_sky)
		var deadline_gt := Time.get_ticks_msec() + 15000
		while guide.finder_active() and Time.get_ticks_msec() < deadline_gt:
			guide.pump_finder()
			OS.delay_msec(10)
		guide.pump_finder()
		check.call(guide.finder_state() == "found",
			"Good-time finder locates Jupiter (state=%s)" % guide.finder_state())
		if guide.finder_state() == "found":
			var found_jd := float(guide.finder_result().get("jd", NAN))
			check.call(absf(state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky()) - jd_before_gt) < 1.0 / 86400.0,
				"Sky does not move before tapping Good Time result")
			vm._atlas_panel._sync_layout()
			var gt_rect: Rect2 = vm._atlas_panel.good_time_rect()
			check.call(gt_rect.size.x > 0.0, "Good Time result pill has valid rect")
			var card_now: Rect2 = vm._atlas_panel.card_rect()
			var btns_inside := card_now.encloses(gt_rect)
			if vm._atlas_panel.find_rect().size.x > 0.0:
				btns_inside = btns_inside and card_now.encloses(vm._atlas_panel.find_rect())
			if vm._atlas_panel.telescope_rect().size.x > 0.0:
				btns_inside = btns_inside and card_now.encloses(vm._atlas_panel.telescope_rect())
			check.call(btns_inside, "Strip buttons (find/telescope/good-time pill) lie inside the card")
			vm._input(_touch(9, gt_rect.get_center(), true))
			vm._input(_touch(9, gt_rect.get_center(), false))
			var jd_after_gt: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
			check.call(absf(jd_after_gt - found_jd) <= 2.0 / 86400.0,
				"Tapping Good Time result moves sky to found instant within 2 s (diff=%.2f s)" % ((jd_after_gt - found_jd) * 86400.0))
			vm.view.astronomical_sky.snap_to(w.world_state)
			await runner.process_frame
			guide.refresh(vm.view.astronomical_sky, true, true)
			check.call(str(guide.state_of("planet:jupiter").get("status", "")) == CelestialResolver.STATUS_VISIBLE,
				"Target Jupiter is visible after accepting Good Time")
			check.call(bool(ex.snapshot()["glide_active"]),
				"Camera glides toward target after accepting Good Time")
			w._undo_last_track()
			var jd_undone: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
			check.call(absf(jd_undone - jd_before_gt) <= 2.0 / 86400.0,
				"Single undo after Good Time restores previous sky instant (diff=%.2f s)" % ((jd_undone - jd_before_gt) * 86400.0))
			vm.view.astronomical_sky.snap_to(w.world_state)
			await runner.process_frame

	# Moon telescope hand-over (2025-03-06 20:00 CET: First Quarter Moon high in SW sky).
	state.set_custom_datetime(2025, 3, 6, 20, 0, 0.0, 60)
	w._day_auto = true
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	vm.view.astronomical_sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(vm.view.astronomical_sky, true, true)
	ex.select_target("moon", false)
	var moon_ok: bool = ex.open_telescope_for_atlas("moon")
	check.call(moon_ok and ex._telescope_on() and ex.telescope().target_id == "moon"
		and absf(ex.telescope().field_deg - 1.5) < 0.05,
		"Moon atlas hand-over opens telescope at 1.5 deg field")
	if moon_ok:
		# B: Tracked Moon over 6 sky hours stays within 0.05 deg of a fresh resolve,
		# and releases ({}) once the Moon sets below the horizon.
		var moon_t0: Dictionary = ex.atlas_descriptor_by_id("moon")
		check.call(not moon_t0.is_empty(), "Moon descriptor valid at 2025-03-06 20:00 CET")
		state.set_custom_datetime(2025, 3, 7, 2, 0, 0.0, 60) # +6 sky hours
		w._day_auto = true
		w._day_events_key = ""
		w._apply_environment()
		vm.view.astronomical_sky.snap_to(w.world_state)
		await runner.process_frame
		var moon_t6: Dictionary = ex.atlas_descriptor_by_id("moon")
		var fresh_ctx := CelestialResolver.context_live(vm.view.astronomical_sky.atlas_context(), [])
		var moon_fresh := CelestialResolver.resolve_one("moon", fresh_ctx, {"body_key": "_skip_planets"})
		if str(moon_fresh.get("status", "")) == CelestialResolver.STATUS_BELOW:
			check.call(moon_t6.is_empty(), "Tracked Moon returns {} once it sets below horizon (+6 h)")
		else:
			var err_deg := rad_to_deg((moon_t6.get("dir", Vector3.ZERO) as Vector3).angle_to(moon_fresh.get("dir", Vector3.UP) as Vector3))
			check.call(not moon_t6.is_empty() and err_deg < 0.05,
				"Tracked Moon after +6 sky h stays within 0.05 deg of fresh resolve (err=%.4f deg)" % err_deg)
		# Verify setting release explicitly at 2025-03-07 06:00 CET (Moon below horizon).
		state.set_custom_datetime(2025, 3, 7, 6, 0, 0.0, 60)
		w._day_auto = true
		w._day_events_key = ""
		w._apply_environment()
		vm.view.astronomical_sky.snap_to(w.world_state)
		await runner.process_frame
		check.call(ex.atlas_descriptor_by_id("moon").is_empty(),
			"Tracked Moon returns {} when below horizon (2025-03-07 06:00 CET)")
		ex.handle_go_back()
		check.call(not ex._telescope_on() and vm._atlas_open(),
			"Back from Moon telescope closes telescope and reopens atlas")

	await _review_fixes_checks(runner, check)
	await _final_package_checks(runner, check, prev_mode)

	# Finder background task is cancelled cleanly on exit: first prove
	# a worker task is really running (active + searching) before exit.
	guide.refresh(vm.view.astronomical_sky, true, true)
	var finder_subject := ""
	for cand in ["planet:saturn", "planet:jupiter", "planet:mars", "planet:venus", "moon", "cluster:m45"]:
		var cst: Dictionary = guide.state_of(cand)
		if not cst.is_empty() and str(cst.get("status", "")) != CelestialResolver.STATUS_VISIBLE \
				and not bool(cst.get("weather_faint", false)):
			finder_subject = cand
			break
	check.call(not finder_subject.is_empty(),
		"Exit-cancellation fixture: a below/faint, non-weather target exists for the search")
	if not finder_subject.is_empty():
		ex.select_target(finder_subject, false)
		guide.start_finder(finder_subject, vm.view.astronomical_sky)
		check.call(guide.finder_active() and guide.finder_state() == "searching",
			"Finder task proven running (active + searching) before exit for %s" % finder_subject)
	var pre_exit_fov: float = vm.view.camera.fov
	ex.exit(true)
	check.call(not ex.active and not guide.finder_active() and guide.finder_state() == "idle" and guide.target_id.is_empty()
		and not guide.textures_loaded() and ex.markers_mode() == prev_mode
		and not vm._atlas_open() and w._toolbar.visible,
		"Exit cancels the running finder, clears target, releases textures, keeps marker pref, restores HUD")

	# Leaving Planetarium from LANDSCAPE restores exact camera transform and FOV.
	var land_fov_before: float = vm.view.camera.fov
	var land_xform_before: Transform3D = vm.view.camera.global_transform
	check.call(ex.enter(), "Re-enter Planetarium from landscape")
	vm._atlas_panel.open()
	ex.set_markers_mode("names")
	ex.select_target("planet:jupiter", true)
	ex.az_deg = 45.0
	ex.el_deg = 55.0
	ex.fov_deg = 32.0
	ex.update_camera(0.0)
	ex.exit(true)
	check.call(not ex.active and not vm._atlas_open() and guide.target_id.is_empty()
		and absf(vm.view.camera.fov - land_fov_before) < 0.05
		and vm.view.camera.global_transform.origin.distance_to(land_xform_before.origin) < 0.05
		and w._toolbar.visible,
		"Exit to landscape overview restores camera, FOV, HUD and closes atlas/target")

	# Leaving Planetarium from CAB restores cab mode/camera/HUD if a vehicle exists.
	var saved_cam_mode: int = vm.mode
	vm.set_mode(ViewMode.CAB)
	await runner.process_frame
	if vm.mode == ViewMode.CAB:
		var cab_fov_before: float = vm.view.camera.fov
		var cab_origin_before: Vector3 = vm.view.camera.global_transform.origin
		if ex.enter():
			vm._atlas_panel.open()
			ex.set_markers_mode("symbols")
			ex.select_target("star:hr424", false)
			ex.fov_deg = 30.0
			ex.update_camera(0.0)
			ex.exit(true)
			check.call(not ex.active and vm.mode == ViewMode.CAB and not vm._atlas_open()
				and absf(vm.view.camera.fov - cab_fov_before) < 0.05
				and vm.view.camera.global_transform.origin.distance_to(cab_origin_before) < 0.25
				and w._toolbar.visible,
				"Exit to cab restores cab mode, camera, FOV, HUD and closes atlas/target")
	vm.set_mode(saved_cam_mode)
	await runner.process_frame

	# Variant B narrow portrait (480x800): the Atlas shelf and the
	# Sky Date card must stay clear of the bottom-left Back thumb,
	# and a Back tap with the shelf open closes the shelf (one
	# level) instead of being swallowed by the card.
	var prev_root_size: Vector2i = runner.root.size
	runner.root.size = Vector2i(480, 800)
	await runner.process_frame
	await runner.process_frame
	vm._resize()
	# Restore the deterministic fixture night (earlier checks in
	# this function may have moved the sky time with the finder).
	state.set_custom_datetime(2026, 1, 15, 22, 0, 0.0, 60)
	w._day_auto = false
	w.world_state.set_day_phase("night")
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	if vm.view != null and vm.view.astronomical_sky != null:
		vm.view.astronomical_sky.snap_to(w.world_state)
	var entered_p: bool = ex.enter()
	check.call(entered_p, "Planetarium entry succeeds at 480x800")
	if entered_p:
		var back_r: Rect2 = ex._rects.get("back", Rect2())
		var atlas_zone_r: Rect2 = ex._rects.get("atlas", Rect2())
		var tel_target := ""
		for cand in ["moon", "planet:jupiter", "planet:venus", "planet:saturn", "planet:mars", "planet:mercury"]:
			ex.select_target(cand, false)
			if bool(guide.state_of(cand).get("telescope_ok", false)):
				tel_target = cand
				break
		check.call(not tel_target.is_empty(), "A telescope-ok body is available at the portrait fixture")
		vm._atlas_panel.open()
		await runner.process_frame
		await runner.process_frame
		check.call(back_r.size.x > 0.0 and not vm._atlas_panel.card_rect().intersects(back_r) and not vm._atlas_panel.card_rect().intersects(atlas_zone_r),
			"Atlas shelf clears Back and the Atlas button at 480x800 (card %s, back %s, atlas %s)" % [str(vm._atlas_panel.card_rect()), str(back_r), str(atlas_zone_r)])
		check.call(not vm._sky_date_bar.entry_shown(), "Sky Date entry hidden while the Atlas shelf covers it at 480x800")
		var tel_r: Rect2 = vm._atlas_panel._telescope_rect
		check.call(tel_r.size.x > 0.0, "Atlas Telescope button present for %s at 480x800" % tel_target)
		vm._input(_touch(10, tel_r.get_center(), true))
		vm._input(_touch(10, tel_r.get_center(), false))
		await runner.process_frame
		check.call(ex._telescope_on() and not vm._sky_date_bar.opened, "Atlas Telescope tap opens the Telescope, not Sky Date, at 480x800 (target=%s tel_on=%s sky_opened=%s)" % [tel_target, str(ex._telescope_on()), str(vm._sky_date_bar.opened)])
		vm._input(_touch(9, back_r.get_center(), true))
		vm._input(_touch(9, back_r.get_center(), false))
		await runner.process_frame
		vm._input(_touch(9, back_r.get_center(), true))
		vm._input(_touch(9, back_r.get_center(), false))
		check.call(not vm._atlas_open() and ex.active, "Tap on Back with the shelf open closes the shelf at 480x800 (not swallowed by the card)")
		await runner.process_frame
		await runner.process_frame
		check.call(vm._sky_date_bar.entry_shown(), "Sky Date entry reappears automatically after Atlas closes at 480x800 (no manual refresh)")
		vm._sky_date_bar.refresh_entry()
		vm._sky_date_bar.open()
		await runner.process_frame
		check.call(not vm._sky_date_bar.card_rect().intersects(back_r) and not vm._sky_date_bar.card_rect().intersects(atlas_zone_r),
			"Sky Date card clears Back and the Atlas button at 480x800 (card %s, back %s, atlas %s)" % [str(vm._sky_date_bar.card_rect()), str(back_r), str(atlas_zone_r)])
		vm._sky_date_bar.close()
		ex.exit(true)
	runner.root.size = prev_root_size
	await runner.process_frame
	await runner.process_frame
	vm._resize()
	vm.set_mode(saved_cam_mode)
	await runner.process_frame

	# Review P2-1: with the Sun selected (warning card + eclipse
	# button) at narrow portrait sizes, the shelf must not leave
	# half-covered live controls peeking out from under it, and
	# the warning must sit in its own row inside the strip, clear
	# of the action buttons.
	for sz in [Vector2i(360, 640), Vector2i(480, 800)]:
		runner.root.size = sz
		vm._resize()
		await runner.process_frame
		await runner.process_frame
		await runner.process_frame
		if ex.enter():
			ex.select_target("sun", false)
			vm._atlas_panel.open()
			await runner.process_frame
			await runner.process_frame
			var card_s: Rect2 = vm._atlas_panel.card_rect()
			var back_s: Rect2 = ex._rects.get("back", Rect2())
			var atlas_s: Rect2 = ex._rects.get("atlas", Rect2())
			check.call(not card_s.intersects(back_s) and not card_s.intersects(atlas_s),
				"Atlas shelf with Sun card clears Back/Atlas at %dx%d (card %s)" % [sz.x, sz.y, str(card_s)])
			for cname in ["constellations", "markers", "telescope"]:
				var crect: Rect2 = ex._rects.get(cname, Rect2())
				check.call(not card_s.intersects(crect) or ex._atlas_covers(crect),
					"Shelf-covered %s is hidden at %dx%d (rect %s card %s)" % [cname, sz.x, sz.y, str(crect), str(card_s)])
			var comp_s: Rect2 = ex._rects.get("compass", Rect2())
			check.call(comp_s.size.x <= 0.0 or not card_s.intersects(comp_s),
				"Atlas shelf clears the compass at %dx%d (compass %s)" % [sz.x, sz.y, str(comp_s)])
			var tel_s: Rect2 = ex._rects.get("telescope", Rect2())
			if ex._atlas_covers(tel_s):
				check.call(ex._target_at(tel_s.get_center()) != "telescope",
					"Covered telescope button is not tappable at %dx%d" % [sz.x, sz.y])
			var warn_s: Rect2 = vm._atlas_panel.warning_rect()
			var strip_s: Rect2 = vm._atlas_panel._strip_rect
			check.call(warn_s.size.x > 0.0 and strip_s.encloses(warn_s),
				"Sun warning row inside the strip at %dx%d (warn %s strip %s)" % [sz.x, sz.y, str(warn_s), str(strip_s)])
			var act_clear := true
			for arect in [vm._atlas_panel._find_rect, vm._atlas_panel._telescope_rect, vm._atlas_panel._good_time_rect, vm._atlas_panel._eclipse_rect]:
				if (arect as Rect2).size.x > 0.0 and warn_s.intersects(arect):
					act_clear = false
			check.call(act_clear, "Sun warning row clear of the strip actions at %dx%d" % [sz.x, sz.y])
			check.call(vm._atlas_panel._eclipse_rect.size.x > 0.0, "Eclipse button present on the Sun card at %dx%d" % [sz.x, sz.y])
			var s_sc: float = vm._atlas_panel._scale
			var strip_top_h_s: float = strip_s.size.y - vm._atlas_panel._warn_row_h
			if sz.x == 360:
				check.call(strip_top_h_s >= 116.0 * s_sc - 1.0,
					"Narrow strip reserves the full-width fact row at 360x640 (top h %.1f scale %.2f)" % [strip_top_h_s, s_sc])
				var fbtn: Rect2 = vm._atlas_panel._find_rect
				check.call(fbtn.size.x > 0.0 and absf(fbtn.size.x - 48.0 * s_sc) < 1.5,
					"Narrow strip actions shrink to the tile minimum at 360x640 (btn %s)" % str(fbtn))
			else:
				check.call(strip_top_h_s < 116.0 * s_sc,
					"Wide strip keeps the compact height at 480x800 (top h %.1f)" % strip_top_h_s)
			vm._atlas_panel.close()
			ex.exit(true)
	runner.root.size = prev_root_size
	await runner.process_frame
	await runner.process_frame
	vm._resize()
	await runner.process_frame

	# Review regression proof: at normal sizes the shelf geometry
	# is exactly compute_layout's (the narrow branch, the lift cap
	# and the band park are all inactive: avail >= 300 units), with
	# no selection and with a planet alike.
	for sz3 in [Vector2i(1200, 540), Vector2i(1280, 720), Vector2i(800, 1280)]:
		ex.layout(sz3, 1.0, 12.0)
		guide.set_target("")
		vm._atlas_panel.open()
		vm._atlas_panel.layout(sz3, 1.0)
		var geo_n: Dictionary = CelestialAtlasPanel.compute_layout(Vector2(sz3), 1.0, vm._atlas_panel._left_limit, vm._atlas_panel._right_limit, false)
		check.call(vm._atlas_panel.card_rect() == geo_n["card_rect"] and vm._atlas_panel._tile_rects == geo_n["tile_rects"],
			"No-selection shelf geometry unchanged at %dx%d (avail %.0f)" % [sz3.x, sz3.y, vm._atlas_panel._right_limit - vm._atlas_panel._left_limit])
		ex.select_target("planet:jupiter", false)
		vm._atlas_panel.layout(sz3, 1.0)
		var geo_p: Dictionary = CelestialAtlasPanel.compute_layout(Vector2(sz3), 1.0, vm._atlas_panel._left_limit, vm._atlas_panel._right_limit, true)
		check.call(vm._atlas_panel.card_rect() == geo_p["card_rect"] and vm._atlas_panel._strip_rect == geo_p["strip_rect"] and vm._atlas_panel._tile_rects == geo_p["tile_rects"],
			"Planet shelf geometry unchanged at %dx%d" % [sz3.x, sz3.y])
	# Review regression: at tiny windows the capped narrow lift
	# must never leave the shelf over the Atlas/Back centres.
	# Real taps through ViewMode at the game's own computed scale:
	# Atlas centre closes the shelf with nothing selected; with
	# the Sun selected (tile tap) the warning stays whole inside
	# the viewport and Back still closes the shelf.
	for sz2 in [Vector2i(320, 240), Vector2i(360, 640)]:
		runner.root.size = sz2
		vm._resize()
		await runner.process_frame
		await runner.process_frame
		await runner.process_frame
		state.set_custom_datetime(2026, 3, 15, 22, 0, 0.0, 60)
		w._day_auto = false
		w.world_state.set_day_phase("night")
		w._weather = "clear"
		w._day_events_key = ""
		w._apply_environment()
		if vm.view != null and vm.view.astronomical_sky != null:
			vm.view.astronomical_sky.snap_to(w.world_state)
		var entered_r: bool = ex.enter()
		check.call(entered_r, "Planetarium entry succeeds at %dx%d (tap regression)" % [sz2.x, sz2.y])
		if not entered_r:
			continue
		guide.set_target("")
		vm._atlas_panel.open()
		await runner.process_frame
		await runner.process_frame
		var atlas_r: Rect2 = ex._rects.get("atlas", Rect2())
		var back_r2: Rect2 = ex._rects.get("back", Rect2())
		var card_r: Rect2 = vm._atlas_panel.card_rect()
		check.call(atlas_r.size.x > 0.0 and not card_r.has_point(atlas_r.get_center()) and not card_r.has_point(back_r2.get_center()),
			"Shelf centres free with no selection at %dx%d (card %s atlas %s back %s)" % [sz2.x, sz2.y, str(card_r), str(atlas_r), str(back_r2)])
		vm._input(_touch(21, atlas_r.get_center(), true))
		vm._input(_touch(21, atlas_r.get_center(), false))
		await runner.process_frame
		await runner.process_frame
		check.call(not vm._atlas_open(), "Tap on Atlas centre closes the shelf at %dx%d with no selection" % [sz2.x, sz2.y])
		vm._atlas_panel.open()
		await runner.process_frame
		await runner.process_frame
		var sun_tile_r: Rect2 = vm._atlas_panel._tile_rects.get("sun", Rect2())
		check.call(sun_tile_r.size.x > 0.0, "Sun tile present at %dx%d" % [sz2.x, sz2.y])
		vm._input(_touch(22, sun_tile_r.get_center(), true))
		vm._input(_touch(22, sun_tile_r.get_center(), false))
		await runner.process_frame
		await runner.process_frame
		check.call(guide.target_id == "sun", "Tap on the Sun tile selects the Sun at %dx%d" % [sz2.x, sz2.y])
		var warn_r2: Rect2 = vm._atlas_panel.warning_rect()
		var vp_r2: Vector2 = vm._atlas_panel._size
		check.call(warn_r2.size.x > 0.0 and warn_r2.position.x >= -0.5 and warn_r2.position.y >= -0.5 and warn_r2.end.x <= vp_r2.x + 0.5 and warn_r2.end.y <= vp_r2.y + 0.5,
			"Sun warning whole inside the real viewport at %dx%d (warn %s vp %s)" % [sz2.x, sz2.y, str(warn_r2), str(vp_r2)])
		vm._input(_touch(23, back_r2.get_center(), true))
		vm._input(_touch(23, back_r2.get_center(), false))
		await runner.process_frame
		await runner.process_frame
		check.call(not vm._atlas_open() and ex.active, "Tap on Back centre closes the shelf with the Sun selected at %dx%d" % [sz2.x, sz2.y])
		ex.exit(true)
	runner.root.size = prev_root_size
	await runner.process_frame
	await runner.process_frame
	vm._resize()
	await runner.process_frame

	# Step 2 B-fixes (Sol P2/P3): the Sun warning always fits whole
	# (320x240 included) and the found good-time pill always fits its
	# longest label, in both languages; compass letters and marker
	# names are cached per locale and never looked up in icon mode.
	var prev_planets_b: bool = state.planets_enabled
	state.planets_enabled = true
	state.set_custom_datetime(2026, 3, 15, 22, 0, 0.0, 60)
	w._day_auto = false
	w.world_state.set_day_phase("night")
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	if vm.view != null and vm.view.astronomical_sky != null:
		vm.view.astronomical_sky.snap_to(w.world_state)
	var entered_b := ex.enter()
	await runner.process_frame
	await runner.process_frame
	await runner.process_frame
	await runner.process_frame
	check.call(entered_b, "B-fixes block: Planetarium entry succeeds")
	# A pill target with a prepared state that is not acceptable now
	# (the pill's own showing condition), picked from the live guide.
	var pill_target := ""
	for entry_b in CelestialCatalog.entries():
		var pid: String = entry_b["id"]
		if pid == "earth" or pid in ObservationFinder.UNSEARCHABLE_IDS:
			continue
		var pstate: Dictionary = guide.state_of(pid)
		if pstate.is_empty() or ObservationFinder.acceptable_state(pstate) or bool(pstate.get("weather_faint", false)):
			continue
		pill_target = pid
		break
	check.call(not pill_target.is_empty(), "B-fixes block: a good-time pill target exists in the fixture (%s)" % pill_target)
	var off_min: int = state.time.hybrid_offset_minutes_at_jd(SkyMath.julian_date(2026, 9, 30, 21, 0, 0.0))
	var jd_long: float = SkyMath.julian_date(2026, 9, 30, 21, 0, 0.0) - float(off_min) / 1440.0
	ex.exit(true)
	# Review P2-1/P3-3: through the explorer's own layout at the
	# real window sizes, the whole Sun warning lies inside the
	# viewport (every edge) and clear of the explorer controls and
	# the strip actions, in both languages — and a live language
	# switch re-measures it by itself (no manual layout call here).
	for sz in [Vector2i(320, 240), Vector2i(1200, 540), Vector2i(1280, 720), Vector2i(800, 1280)]:
		# The explorer's own layout at scale 1 (the harness window
		# stays large; the real 320x240 window is covered by the
		# render check). Rects and panel limits all come from here.
		ex.layout(sz, 1.0, 12.0)
		ex.select_target("sun", false)
		vm._atlas_panel.layout(sz, 1.0)
		vm._atlas_panel.open()
		await runner.process_frame
		await runner.process_frame
		for lang in ["cs", "en", "cs"]:
			w.set_language(lang)
			await runner.process_frame
			await runner.process_frame
			var panel_r = vm._atlas_panel
			var warn_r: Rect2 = panel_r.warning_rect()
			var vp_r := Vector2(sz)
			var inside_r := warn_r.size.x > 0.0 and warn_r.position.x >= -0.5 and warn_r.position.y >= -0.5 and warn_r.end.x <= vp_r.x + 0.5 and warn_r.end.y <= vp_r.y + 0.5
			var covered_r := ""
			for okey in ["back", "atlas", "compass", "constellations", "markers", "telescope"]:
				var orect_r: Rect2 = ex._rects.get(okey, Rect2())
				if orect_r.size.x > 0.0 and warn_r.intersects(orect_r):
					covered_r = okey
			var act_clear_r := true
			for arect_r in [panel_r._find_rect, panel_r._telescope_rect, panel_r._good_time_rect, panel_r._eclipse_rect]:
				if (arect_r as Rect2).size.x > 0.0 and warn_r.intersects(arect_r):
					act_clear_r = false
			var font_r = panel_r.get_theme_default_font()
			var wtext_r := TranslationServer.translate(str(CelestialCatalog.entry("sun").get("warning_cs", "")))
			var dsize_r := maxi(9, roundi(13.0 * panel_r._scale))
			while dsize_r > 9 and font_r.get_multiline_string_size(wtext_r, HORIZONTAL_ALIGNMENT_LEFT, warn_r.size.x, dsize_r, -1).y > warn_r.size.y:
				dsize_r -= 1
			var drawn_h_r: float = font_r.get_multiline_string_size(wtext_r, HORIZONTAL_ALIGNMENT_LEFT, warn_r.size.x, dsize_r, -1).y if warn_r.size.x > 0.0 else 9999.0
			check.call(inside_r and covered_r == "" and act_clear_r and drawn_h_r <= warn_r.size.y + 1.0,
				"Sun warning whole, inside and uncovered (%s %dx%d, warn %s, covered='%s', drawn %.1f at %dpx)" % [lang, sz.x, sz.y, str(warn_r), covered_r, drawn_h_r, dsize_r])
		vm._atlas_panel.close()
	# The good-time pill re-measures itself on a live switch (the
	# finder result is faked once; neither language lays out by hand).
	ex.layout(Vector2i(1200, 540), 1.0, 12.0)
	if true:
		ex.select_target(pill_target, false)
		guide._finder_target_id = pill_target
		guide._finder_state = "found"
		guide._finder_result = {"jd": jd_long}
		vm._atlas_panel.layout(Vector2i(1200, 540), 1.0)
		vm._atlas_panel.open()
		await runner.process_frame
		await runner.process_frame
		for lang2 in ["en", "cs"]:
			w.set_language(lang2)
			await runner.process_frame
			await runner.process_frame
			var panel_p = vm._atlas_panel
			var label_p: String = panel_p._format_good_time({"jd": jd_long})
			var expect_p := "30. 9. 21:00" if lang2 == "cs" else "30 Sep 21:00"
			check.call(label_p == expect_p, "Good-time longest label reads %s after the switch (got %s)" % [expect_p, label_p])
			var font_p = panel_p.get_theme_default_font()
			var fsize_p := maxi(10, roundi(14.0 * panel_p._scale))
			var need_w_p: float = 38.0 * panel_p._scale + font_p.get_string_size(label_p, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize_p).x + 16.0 * panel_p._scale
			check.call(panel_p._good_time_rect.size.x >= need_w_p - 0.5 and panel_p._good_time_rect.end.x <= 1200.5,
				"Good-time pill fits the longest label after the switch (%s, rect %.1f need %.1f)" % [lang2, panel_p._good_time_rect.size.x, need_w_p])
		guide._finder_state = "idle"
		guide._finder_target_id = ""
		guide._finder_result = {}
		vm._atlas_panel.close()
		ex.exit(true)
	runner.root.size = Vector2i(1280, 720)
	vm._resize()
	await runner.process_frame
	await runner.process_frame
	await runner.process_frame
	state.set_custom_datetime(2026, 3, 15, 22, 0, 0.0, 60)
	w._day_auto = false
	w.world_state.set_day_phase("night")
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	if vm.view != null and vm.view.astronomical_sky != null:
		vm.view.astronomical_sky.snap_to(w.world_state)
	ex.enter()
	await runner.process_frame
	await runner.process_frame
	await runner.process_frame
	await runner.process_frame

	# Explorer caches: compass letters and marker names per locale.
	w.set_language("cs")
	await runner.process_frame
	await runner.process_frame
	await runner.process_frame
	var comp1: Dictionary = ex._compass_letters_cached()
	var comp2: Dictionary = ex._compass_letters_cached()
	check.call(comp1 == comp2 and comp1.get("S") == 0.0, "Compass letters cache serves Czech S=0")
	ex.set_markers_mode("symbols")
	ex._marker_name_cache.clear()
	ex._marker_name_locale = TranslationServer.get_locale()
	ex._overlay.queue_redraw()
	await runner.process_frame
	await runner.process_frame
	check.call(ex._marker_name_cache.is_empty(), "Marker names are not looked up in icon-only mode")
	ex.set_markers_mode("names")
	ex._overlay.queue_redraw()
	await runner.process_frame
	await runner.process_frame
	check.call(not ex._marker_name_cache.is_empty(), "Marker names are cached in names mode")
	w.set_language("en")
	check.call(ex._marker_name_cache.is_empty(), "Marker name cache is cleared by the language switch")
	var comp_en: Dictionary = ex._compass_letters_cached()
	check.call(comp_en.get("N") == 0.0 and comp_en.get("S") == 180.0, "Compass cache rebuilds in English (N=0, S=180)")
	await runner.process_frame
	await runner.process_frame
	ex._marker_name("planet:venus")
	check.call(ex._marker_name("planet:venus") == "Venus", "Marker names read English after the switch")
	w.set_language("cs")
	await runner.process_frame
	ex.exit(true)
	state.planets_enabled = prev_planets_b

	# Restore preference.
	state.celestial_markers_mode = prev_markers
	w.persistence_enabled = prev_persist


## Review-fix regressions (P4): good-time press snapshot and stale
## results, planets-off hiding, split multi-touch shelf/sky, badge
## revision, and cleanup on 3D->2D / world disposal. Leaves the world
## back on the 2025-03-07 06:00 fixture the exit checks expect.
static func _review_fixes_checks(runner, check: Callable) -> void:
	var w = runner._world
	var vm: ViewMode = w.view_mode
	var ex: SkyExplorer = vm._explorer
	var state = w.sky_state
	var sky = vm.view.astronomical_sky
	var guide: CelestialGuide = ex.guide()
	state.sky_mode = "astronomical"
	state.latitude_deg = 49.0
	state.longitude_deg = 16.0
	state.planets_enabled = true
	state.set_custom_datetime(2025, 8, 15, 20, 0, 0.0, 60)
	w._day_auto = false
	w.world_state.set_day_phase("night")
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	sky.snap_to(w.world_state)
	await runner.process_frame
	check.call(ex.active, "Review-fixes block runs inside the active Planetarium")
	if not vm._atlas_open():
		vm._atlas_panel.open()
	check.call(vm._atlas_open(), "Review-fixes entry: shelf open (opened=%s)" % str(vm._atlas_panel.opened))
	ex.select_target("planet:jupiter", false)
	guide.refresh(sky, true, true)
	check.call(str(guide.state_of("planet:jupiter").get("status", "")) != CelestialResolver.STATUS_VISIBLE,
		"Review-fixes fixture: Jupiter is not visible at 2025-08-15 20:00 CET (got %s)"
		% str(guide.state_of("planet:jupiter").get("status", "")))
	var pump_until_found := func() -> bool:
		var deadline_msec := Time.get_ticks_msec() + 15000
		while guide.finder_active() and Time.get_ticks_msec() < deadline_msec:
			guide.pump_finder(sky)
			OS.delay_msec(10)
		guide.pump_finder(sky)
		return guide.finder_state() == "found"
	var jd_now_rf := func() -> float:
		return state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())

	## Finding 3 (guide/panel): with planets disabled Jupiter reads
	## faint, the clock button disappears, and no search is started.
	## Driven through the panel's own _process signature (which now
	## includes hidden_by_settings), never by calling _sync_layout.
	vm._atlas_panel._process(0.0)
	check.call(vm._atlas_panel._show_good_time_control("planet:jupiter"),
		"Good-time clock offered for a below-horizon Jupiter with planets on")
	state.planets_enabled = false
	guide.refresh(sky, true, true)
	vm._atlas_panel._process(0.0)
	check.call(str(guide.state_of("planet:jupiter").get("status", "")) != CelestialResolver.STATUS_VISIBLE
		and not bool(guide.state_of("planet:jupiter").get("telescope_ok", true)),
		"Jupiter reads below/faint (never visible) with planets disabled (got %s)"
		% str(guide.state_of("planet:jupiter").get("status", "")))
	check.call(not vm._atlas_panel._show_good_time_control("planet:jupiter")
		and vm._atlas_panel.good_time_rect().size.x <= 0.0,
		"No good-time clock for Jupiter with planets disabled")
	guide.start_finder("planet:jupiter", sky)
	check.call(guide.finder_state() == "none" and not guide.finder_active(),
		"start_finder refuses a hidden planet (state=%s)" % guide.finder_state())
	guide.cancel_finder()
	state.planets_enabled = true
	guide.refresh(sky, true, true)
	vm._atlas_panel._process(0.0)
	check.call(vm._atlas_panel._show_good_time_control("planet:jupiter"),
		"Good-time clock returns when planets are re-enabled (via the panel signature)")

	## Finding 5: the status revision changes only when a visible
	## badge state (status / weather_faint) changes, and the panel
	## signature follows the revision.
	guide.refresh(sky, true, true)
	var rev_before: int = guide.status_revision
	guide.refresh(sky, true, true)
	check.call(guide.status_revision == rev_before,
		"Status revision unchanged by an identical refresh (no 5 Hz redraw churn)")
	vm._atlas_panel._process(0.0)
	var sig_before: String = vm._atlas_panel._last_sig
	w._weather = "fog"
	w._day_events_key = ""
	w._apply_environment()
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	check.call(guide.status_revision > rev_before,
		"Status revision bumps when fog flips badges to weather-faint")
	vm._atlas_panel._process(0.0)
	check.call(vm._atlas_panel._last_sig != sig_before,
		"Panel redraw signature follows the status revision (opened=%s rev=%d sig=%s before=%s)" % [
			str(vm._atlas_panel.opened), guide.status_revision, vm._atlas_panel._last_sig, sig_before])
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)

	## Finding 4: split multi-touch between shelf and sky, both orders.
	## Polaris marker point at the current aim (markers mode is on).
	ex.update_camera(0.0)
	await runner.process_frame
	vm._atlas_panel._sync_layout()
	var polaris_pt_rf := Vector2(-100, -100)
	var pst_rf: Dictionary = guide.state_of("star:hr424")
	if not pst_rf.is_empty() and str(pst_rf.get("status", "")) == CelestialResolver.STATUS_VISIBLE:
		polaris_pt_rf = ex.project_sky_dir(guide.live_dir("star:hr424")).get("center", Vector2(-100, -100))
	var mars_tile_rf: Rect2 = vm._atlas_panel.tile_rects().get("planet:mars", Rect2())
	check.call(polaris_pt_rf.x > 0.0 and mars_tile_rf.size.x > 0.0,
		"Multi-touch fixture: Polaris marker and Mars tile have screen points")
	# Shelf finger first, sky finger second: sky may drag but never taps.
	guide.clear_target()
	ex._clear_selection()
	ex._cancel_glide()
	ex.update_camera(0.0)
	await runner.process_frame
	vm._atlas_panel._sync_layout()
	mars_tile_rf = vm._atlas_panel.tile_rects().get("planet:mars", mars_tile_rf)
	check.call(vm._atlas_open() and int(vm._atlas_panel.snapshot().get("pointer", -9)) == -2,
		"Multi-touch fixture: shelf open with no stuck pointer (opened=%s pointer=%d mode=%d preparing=%s datebar=%s paused=%s)" % [
			str(vm._atlas_open()), int(vm._atlas_panel.snapshot().get("pointer", -9)), vm.mode, str(vm.preparing),
			str(vm._sky_date_bar.snapshot().get("pointer", -9)), str(w.simulation_paused)])
	vm._input(_touch(20, mars_tile_rf.get_center(), true))
	check.call(int(vm._atlas_panel.snapshot().get("pointer", -9)) == 20,
		"Shelf press owns pointer 20 (pointer=%d opened=%s card=%s pt=%s mode=%d preparing=%s)" % [
			int(vm._atlas_panel.snapshot().get("pointer", -9)), str(vm._atlas_panel.opened),
			str(vm._atlas_panel.card_rect()), str(mars_tile_rf.get_center()), vm.mode, str(vm.preparing)])
	vm._input(_touch(21, polaris_pt_rf, true))
	vm._input(_drag(21, polaris_pt_rf + Vector2(30, 0), Vector2(30, 0)))
	vm._input(_touch(21, polaris_pt_rf + Vector2(30, 0), false))
	check.call(guide.target_id.is_empty() and not bool(ex.snapshot()["glide_active"]),
		"Sky tap while a shelf finger is held selects and glides nothing")
	vm._input(_touch(20, mars_tile_rf.get_center(), false))
	check.call(guide.target_id == "planet:mars",
		"Shelf finger that started first still activates its tile on release")
	# Sky finger first, shelf finger second: sky tap dies, shelf inert.
	guide.clear_target()
	ex._clear_selection()
	ex._cancel_glide()
	ex.update_camera(0.0)
	await runner.process_frame
	pst_rf = guide.state_of("star:hr424")
	if not pst_rf.is_empty() and str(pst_rf.get("status", "")) == CelestialResolver.STATUS_VISIBLE:
		polaris_pt_rf = ex.project_sky_dir(guide.live_dir("star:hr424")).get("center", polaris_pt_rf)
	vm._atlas_panel._sync_layout()
	mars_tile_rf = vm._atlas_panel.tile_rects().get("planet:mars", mars_tile_rf)
	vm._input(_touch(22, polaris_pt_rf, true))
	vm._input(_touch(23, mars_tile_rf.get_center(), true))
	check.call(str(vm._atlas_panel.snapshot().get("press_target", "?")) == "",
		"Shelf press while the sky is touched arms no shelf target")
	vm._input(_touch(22, polaris_pt_rf, false))
	check.call(guide.target_id.is_empty(),
		"Sky tap dies when a shelf finger presses during the touch")
	vm._input(_touch(23, mars_tile_rf.get_center(), false))
	check.call(guide.target_id.is_empty(),
		"Second shelf finger activates nothing on release")
	# A shelf press stops a running glide at press time.
	ex.start_glide(func() -> Vector2: return Vector2(80.0, 40.0), 5.0)
	check.call(bool(ex.snapshot()["glide_active"]), "Glide running before the shelf press")
	vm._input(_touch(24, mars_tile_rf.get_center(), true))
	check.call(not bool(ex.snapshot()["glide_active"]), "Shelf press stops the running glide")
	vm._input(_touch(24, mars_tile_rf.get_center(), false))
	ex._cancel_glide()
	# Lost shelf release: cancel_input (focus loss path) unblocks taps.
	guide.clear_target()
	ex._clear_selection()
	ex.update_camera(0.0)
	await runner.process_frame
	vm._atlas_panel._sync_layout()
	mars_tile_rf = vm._atlas_panel.tile_rects().get("planet:mars", mars_tile_rf)
	vm._input(_touch(25, mars_tile_rf.get_center(), true))
	vm._input(_touch(26, polaris_pt_rf, true))
	vm._input(_touch(26, polaris_pt_rf, false))
	check.call(guide.target_id.is_empty(),
		"Sky tap blocked while the (lost-release) shelf finger is held")
	vm.cancel_input(false)
	check.call(int(vm._atlas_panel.snapshot().get("pointer", -9)) == -2,
		"cancel_input drops the stuck shelf pointer")
	pst_rf = guide.state_of("star:hr424")
	if not pst_rf.is_empty() and str(pst_rf.get("status", "")) == CelestialResolver.STATUS_VISIBLE:
		polaris_pt_rf = ex.project_sky_dir(guide.live_dir("star:hr424")).get("center", polaris_pt_rf)
	vm._input(_touch(27, polaris_pt_rf, true))
	vm._input(_touch(27, polaris_pt_rf, false))
	check.call(guide.target_id == "star:hr424",
		"Normal sky tap works again after the lost release was cancelled")
	vm._input(_touch(25, mars_tile_rf.get_center(), false))
	ex._cancel_glide()
	# Lost sky release: a new press of the same index on the shelf
	# proves the stale sky touch gone; the tile tap works first try.
	guide.clear_target()
	ex._clear_selection()
	ex._cancel_glide()
	ex.update_camera(0.0)
	await runner.process_frame
	vm._atlas_panel._sync_layout()
	mars_tile_rf = vm._atlas_panel.tile_rects().get("planet:mars", mars_tile_rf)
	vm._input(_touch(40, polaris_pt_rf, true))
	check.call(ex.has_active_touch() and ex._touches.has(40),
		"Sky press 40 recorded (its release will be lost)")
	vm._input(_touch(40, mars_tile_rf.get_center(), true))
	check.call(not ex.has_active_touch(),
		"Shelf press of index 40 dropped the stale sky record")
	vm._input(_touch(40, mars_tile_rf.get_center(), false))
	check.call(guide.target_id == "planet:mars",
		"Tile tap works at the first try after a lost sky release")
	ex._cancel_glide()
	# Lost shelf release: a new press of the same index on the sky
	# drops the stale shelf pointer; the sky tap works first try and
	# the shelf is not stuck afterwards.
	guide.clear_target()
	ex._clear_selection()
	ex._cancel_glide()
	ex.update_camera(0.0)
	await runner.process_frame
	vm._atlas_panel._sync_layout()
	mars_tile_rf = vm._atlas_panel.tile_rects().get("planet:mars", mars_tile_rf)
	vm._input(_touch(41, mars_tile_rf.get_center(), true))
	check.call(int(vm._atlas_panel.snapshot().get("pointer", -9)) == 41,
		"Shelf press 41 recorded (its release will be lost)")
	pst_rf = guide.state_of("star:hr424")
	if not pst_rf.is_empty() and str(pst_rf.get("status", "")) == CelestialResolver.STATUS_VISIBLE:
		polaris_pt_rf = ex.project_sky_dir(guide.live_dir("star:hr424")).get("center", polaris_pt_rf)
	vm._input(_touch(41, polaris_pt_rf, true))
	check.call(int(vm._atlas_panel.snapshot().get("pointer", -9)) == -2,
		"Sky press of index 41 dropped the stale shelf pointer")
	vm._input(_touch(41, polaris_pt_rf, false))
	check.call(guide.target_id == "star:hr424",
		"Sky tap works at the first try after a lost shelf release")
	ex._cancel_glide()
	guide.clear_target()
	ex._clear_selection()
	ex._cancel_glide()
	ex.update_camera(0.0)
	await runner.process_frame
	vm._atlas_panel._sync_layout()
	mars_tile_rf = vm._atlas_panel.tile_rects().get("planet:mars", mars_tile_rf)
	vm._input(_touch(42, mars_tile_rf.get_center(), true))
	vm._input(_touch(42, mars_tile_rf.get_center(), false))
	check.call(guide.target_id == "planet:mars",
		"Shelf tap works at the first try after the stale shelf pointer was dropped in the sky")
	ex._cancel_glide()
	# Mouse: lost sky release, then a mouse press on the shelf.
	guide.clear_target()
	ex._clear_selection()
	ex._cancel_glide()
	ex.update_camera(0.0)
	await runner.process_frame
	vm._atlas_panel._sync_layout()
	mars_tile_rf = vm._atlas_panel.tile_rects().get("planet:mars", mars_tile_rf)
	vm._input(_mouse_btn(polaris_pt_rf, true))
	check.call(ex.has_active_touch(), "Mouse press on the sky recorded (its release will be lost)")
	vm._input(_mouse_btn(mars_tile_rf.get_center(), true))
	check.call(not ex.has_active_touch(), "Shelf mouse press dropped the stale mouse drag")
	vm._input(_mouse_btn(mars_tile_rf.get_center(), false))
	check.call(guide.target_id == "planet:mars",
		"Tile mouse tap works at the first try after a lost mouse release")
	ex._cancel_glide()
	# Mouse reversed: lost shelf release, then a mouse press on the sky.
	guide.clear_target()
	ex._clear_selection()
	ex._cancel_glide()
	ex.update_camera(0.0)
	await runner.process_frame
	vm._atlas_panel._sync_layout()
	mars_tile_rf = vm._atlas_panel.tile_rects().get("planet:mars", mars_tile_rf)
	vm._input(_mouse_btn(mars_tile_rf.get_center(), true))
	check.call(int(vm._atlas_panel.snapshot().get("pointer", -9)) == -1,
		"Shelf mouse press recorded (its release will be lost)")
	pst_rf = guide.state_of("star:hr424")
	if not pst_rf.is_empty() and str(pst_rf.get("status", "")) == CelestialResolver.STATUS_VISIBLE:
		polaris_pt_rf = ex.project_sky_dir(guide.live_dir("star:hr424")).get("center", polaris_pt_rf)
	vm._input(_mouse_btn(polaris_pt_rf, true))
	check.call(int(vm._atlas_panel.snapshot().get("pointer", -9)) == -2,
		"Sky mouse press dropped the stale shelf mouse pointer")
	vm._input(_mouse_btn(polaris_pt_rf, false))
	check.call(guide.target_id == "star:hr424",
		"Sky mouse tap works at the first try after a lost shelf mouse release")
	ex._cancel_glide()
	# Non-left mouse buttons over the card are consumed by the shelf
	# (no zoom, no activation); only the left button ever arms.
	guide.clear_target()
	ex._clear_selection()
	ex._cancel_glide()
	vm._atlas_panel._sync_layout()
	mars_tile_rf = vm._atlas_panel.tile_rects().get("planet:mars", mars_tile_rf)
	var fov_before_mouse: float = ex.fov_deg
	vm._input(_mouse_btn(mars_tile_rf.get_center(), true, MOUSE_BUTTON_WHEEL_UP))
	check.call(absf(ex.fov_deg - fov_before_mouse) < 0.001 and guide.target_id.is_empty()
		and int(vm._atlas_panel.snapshot().get("pointer", -9)) == -2,
		"Wheel over the shelf card is consumed (no zoom, no activation)")
	vm._input(_mouse_btn(mars_tile_rf.get_center(), true, MOUSE_BUTTON_RIGHT))
	vm._input(_mouse_btn(mars_tile_rf.get_center(), false, MOUSE_BUTTON_RIGHT))
	# A right drag begun on the sky and released over the shelf must end.
	var sky_point_rf := Vector2(mars_tile_rf.get_center().x, vm._atlas_panel.card_rect().position.y * 0.5)
	vm._input(_mouse_btn(sky_point_rf, true, MOUSE_BUTTON_RIGHT))
	check.call(ex.has_active_touch(), "Right press on the sky starts a drag")
	vm._input(_mouse_btn(mars_tile_rf.get_center(), false, MOUSE_BUTTON_RIGHT))
	check.call(not ex.has_active_touch(), "Right drag released over the shelf ends")
	check.call(guide.target_id.is_empty()
		and int(vm._atlas_panel.snapshot().get("pointer", -9)) == -2,
		"Right click over the shelf card is consumed (no activation)")

	## Findings 1+2: the good-time press remembers the state it
	## started in, and stale results are dropped/cancelled when
	## their inputs stop holding.
	ex.select_target("planet:jupiter", false)
	guide.refresh(sky, true, true)
	vm._atlas_panel._sync_layout()
	var jd_press0: float = jd_now_rf.call()
	guide.start_finder("planet:jupiter", sky)
	check.call(guide.finder_state() == "searching" and guide.finder_active(),
		"Good-time search running for the press-snapshot check")
	vm._atlas_panel._sync_layout()
	var circle_rect_rf: Rect2 = vm._atlas_panel.good_time_rect()
	check.call(circle_rect_rf.size.x > 0.0, "Good-time search button has a rect while searching")
	vm._input(_touch(30, circle_rect_rf.get_center(), true))
	check.call(str(vm._atlas_panel.snapshot().get("press_good_time_mode", "")) == "inert",
		"Press during the search remembers the inert (searching) state")
	var found_while_held: bool = pump_until_found.call()
	check.call(found_while_held, "Finder finishes while the finger is held down")
	var found_jd_rf := float(guide.finder_result().get("jd", NAN))
	vm._atlas_panel._sync_layout()
	vm._input(_touch(30, circle_rect_rf.get_center(), false))
	check.call(absf(float(jd_now_rf.call()) - jd_press0) < 1.0 / 86400.0,
		"Release after the result appeared mid-press does NOT jump the sky")
	check.call(guide.finder_state() == "found",
		"Result stays offered for a fresh tap after the held press")
	# A fresh tap on the grown pill accepts the very result it saw.
	var pill_rect_rf: Rect2 = vm._atlas_panel.good_time_rect()
	vm._input(_touch(31, pill_rect_rf.get_center(), true))
	check.call(str(vm._atlas_panel.snapshot().get("press_good_time_mode", "")) == "accept"
		and is_equal_approx(float(vm._atlas_panel.snapshot().get("press_good_time_jd", NAN)), found_jd_rf),
		"Press on the result pill remembers accept + that result JD")
	vm._input(_touch(31, pill_rect_rf.get_center(), false))
	check.call(absf(float(jd_now_rf.call()) - found_jd_rf) <= 2.0 / 86400.0,
		"Fresh tap on the pill accepts the remembered result")
	# go_to_sky_instant recorded no undo frame in this fixture
	# (record_object_history is off), so restore the fixture directly.
	# Clear the manual clock first: go_to anchored it on the found
	# date, which would otherwise override the custom datetime.
	state.time.clock_mode = ""
	state.set_custom_datetime(2025, 8, 15, 20, 0, 0.0, 60)
	w._day_auto = false
	w._day_events_key = ""
	w._apply_environment()
	w._set_day_phase("night")
	w._day_events_key = ""
	w._apply_environment()
	# _refresh_day_light preserves the found instant's manual elapsed
	# into the new anchor; reset it so the fixture lands on the anchor.
	state.time.set_manual_phase("night")
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	# Press on the pill, result cancelled during the press: no jump.
	ex.select_target("planet:jupiter", false)
	guide.refresh(sky, true, true)
	guide.start_finder("planet:jupiter", sky)
	check.call(pump_until_found.call(), "Press-cancel fixture: finder found a result (state=%s status=%s jd=%f)" % [
		guide.finder_state(), str(guide.state_of("planet:jupiter").get("status", "")), float(jd_now_rf.call())])
	vm._atlas_panel._sync_layout()
	var pill2_rf: Rect2 = vm._atlas_panel.good_time_rect()
	var jd_press1: float = jd_now_rf.call()
	vm._input(_touch(32, pill2_rf.get_center(), true))
	guide.cancel_finder()
	vm._input(_touch(32, pill2_rf.get_center(), false))
	check.call(absf(float(jd_now_rf.call()) - jd_press1) < 1.0 / 86400.0,
		"Release after the pressed result was cancelled does NOT jump the sky")
	# Place changed between press and release: the finder result is
	# dropped at accept time even though its JD is still ahead.
	ex.select_target("planet:jupiter", false)
	guide.refresh(sky, true, true)
	guide.start_finder("planet:jupiter", sky)
	check.call(pump_until_found.call(), "Press-release place-change fixture: finder found a result")
	vm._atlas_panel._sync_layout()
	var pill3_rf: Rect2 = vm._atlas_panel.good_time_rect()
	var jd_press2: float = jd_now_rf.call()
	vm._input(_touch(33, pill3_rf.get_center(), true))
	state.latitude_deg = 50.0
	vm._input(_touch(33, pill3_rf.get_center(), false))
	check.call(absf(float(jd_now_rf.call()) - jd_press2) < 1.0 / 86400.0,
		"Release after a place change during the press does NOT jump the sky (JD still ahead)")
	check.call(guide.finder_state() == "idle",
		"Stale result dropped by the accept guard after the place change")
	state.latitude_deg = 49.0
	guide.refresh(sky, true, true)
	# A found moment still ahead stays valid even after a forward
	# date move; a passed moment drops it (the simple time bounds).
	guide.start_finder("planet:jupiter", sky)
	pump_until_found.call()
	var flow_jd_rf := float(guide.finder_result().get("jd", NAN))
	check.call(flow_jd_rf > float(jd_now_rf.call()) + 3.0 / 24.0 + 60.0 / 86400.0,
		"Flow fixture: the offered Jupiter moment is more than 3 h ahead (ahead=%.1f s)" % ((flow_jd_rf - float(jd_now_rf.call())) * 86400.0))
	sky._last_jd = float(sky._last_jd) + 3.0 / 24.0
	guide.pump_finder(sky)
	check.call(guide.finder_state() == "found",
		"Forward date move keeps a still-future offered result")
	sky._last_jd = flow_jd_rf + 1.0 / 86400.0
	guide.pump_finder(sky)
	check.call(guide.finder_state() == "idle" and guide.finder_result().is_empty(),
		"Result dropped once the offered moment has passed")
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	# Before the search start (minus a minute) drops; a running
	# search is cancelled under the same bound.
	guide.start_finder("planet:jupiter", sky)
	check.call(pump_until_found.call(), "Backward-bound fixture: finder found a result")
	var from_rf := float(guide._finder_inputs.get("from_jd", NAN))
	sky._last_jd = from_rf - 1.0 / 24.0
	guide.pump_finder(sky)
	check.call(guide.finder_state() == "idle" and guide.finder_result().is_empty(),
		"Result dropped when now falls before the search start")
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	# "Nothing found" stays valid for one day after the start, then drops.
	guide.start_finder("planet:jupiter", sky)
	check.call(pump_until_found.call(), "None-window fixture: finder found a result")
	guide._finder_state = "none"
	guide._finder_result = {}
	var none_from_rf := float(guide._finder_inputs.get("from_jd", NAN))
	sky._last_jd = none_from_rf + 0.5
	guide.pump_finder(sky)
	check.call(guide.finder_state() == "none",
		"'Nothing found' still valid half a day after the search start")
	sky._last_jd = none_from_rf + 2.0
	guide.pump_finder(sky)
	check.call(guide.finder_state() == "idle",
		"'Nothing found' dropped more than a day after the search start")
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	# Place change drops the result.
	guide.start_finder("planet:jupiter", sky)
	check.call(pump_until_found.call(), "Place-change fixture: finder found a result")
	state.latitude_deg = 50.0
	guide.refresh(sky, true, true)
	check.call(guide.finder_state() == "idle" and guide.finder_result().is_empty(),
		"Result dropped after a place (latitude) change")
	state.latitude_deg = 49.0
	guide.refresh(sky, true, true)
	# Date jump (Sky Date style) drops the result and unblocks search.
	guide.start_finder("planet:jupiter", sky)
	check.call(pump_until_found.call(), "Date-jump fixture: finder found a result")
	state.set_custom_datetime(2025, 8, 17, 20, 0, 0.0, 60)
	w._day_events_key = ""
	w._apply_environment()
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	check.call(guide.finder_state() == "idle" and guide.finder_result().is_empty(),
		"Result dropped after a two-day date jump")
	state.set_custom_datetime(2025, 8, 15, 20, 0, 0.0, 60)
	w._day_events_key = ""
	w._apply_environment()
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	# Manual phase change drops the result.
	guide.start_finder("planet:jupiter", sky)
	check.call(pump_until_found.call(), "Phase-change fixture: finder found a result")
	w._set_day_phase("evening")
	w._day_events_key = ""
	w._apply_environment()
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	check.call(guide.finder_state() == "idle" and guide.finder_result().is_empty(),
		"Result dropped after a manual phase change")
	w._set_day_phase("night")
	w._day_events_key = ""
	w._apply_environment()
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	# A former "nothing found" must not block a new search after an
	# input change (white-box: reuse a real found search's inputs).
	guide.start_finder("planet:jupiter", sky)
	check.call(pump_until_found.call(), "None-unblock fixture: finder found a result")
	guide._finder_state = "none"
	guide._finder_result = {}
	state.longitude_deg = 17.0
	guide.refresh(sky, true, true)
	check.call(guide.finder_state() == "idle",
		"Stale 'nothing found' dropped after a place change (a new search is unblocked)")
	state.longitude_deg = 16.0
	guide.refresh(sky, true, true)
	# Accepting a past moment never moves the sky backwards.
	var jd_guard0: float = jd_now_rf.call()
	ex._on_atlas_good_time_accepted("planet:jupiter", jd_guard0 - 3600.0 / 86400.0)
	check.call(absf(float(jd_now_rf.call()) - jd_guard0) < 1.0 / 86400.0,
		"Good-time accept of a past instant is refused (never backwards)")

	## Cleanup: 3D -> 2D with the shelf open and a search running.
	ex.select_target("planet:jupiter", false)
	guide.refresh(sky, true, true)
	guide.start_finder("planet:jupiter", sky)
	check.call(guide.finder_active() and guide.finder_state() == "searching" and vm._atlas_open(),
		"Search running with the shelf open before the mode switch")
	vm.set_mode(ViewMode.MAP)
	check.call(not ex.active and not guide.finder_active() and guide.finder_state() == "idle"
		and guide.target_id.is_empty()
		and not vm._atlas_open() and int(vm._atlas_panel.snapshot().get("pointer", -9)) == -2,
		"3D->2D switch leaves no finder task, target or open shelf behind (active=%s finder=%s state=%s target=%s open=%s pointer=%d)" % [
			str(ex.active), str(guide.finder_active()), guide.finder_state(), guide.target_id,
			str(vm._atlas_open()), int(vm._atlas_panel.snapshot().get("pointer", -9))])
	vm.set_mode(ViewMode.LANDSCAPE)
	var prep_guard_rf := 0
	while vm.preparing and prep_guard_rf < 480:
		await runner.process_frame
		prep_guard_rf += 1
	check.call(ex.enter(), "Planetarium re-enters after the 3D->2D switch")
	sky = vm.view.astronomical_sky
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)

	## Cleanup: loading another world (disposing this Main) with a
	## search running leaves no finder task behind in the guide.
	var w2 = load("res://main.tscn").instantiate()
	w2.persistence_enabled = false
	w2.parent_gate_msec = 0
	w2.record_object_history = false
	w2.uploader_enabled = false
	runner.root.add_child(w2)
	await runner.process_frame
	await runner.process_frame
	w2.set_view_mode(ViewMode.LANDSCAPE)
	var vm2: ViewMode = w2.view_mode
	vm2.synchronous_preparation = true
	var state2 = w2.sky_state
	state2.sky_mode = "astronomical"
	state2.latitude_deg = 49.0
	state2.longitude_deg = 16.0
	state2.set_custom_datetime(2025, 8, 15, 20, 0, 0.0, 60)
	w2._day_auto = false
	w2.world_state.set_day_phase("night")
	w2._weather = "clear"
	w2._day_events_key = ""
	w2._apply_environment()
	var prep_guard_w2 := 0
	while vm2.preparing and prep_guard_w2 < 480:
		await runner.process_frame
		prep_guard_w2 += 1
	await runner.process_frame
	var sky2 = vm2.view.astronomical_sky if vm2.view != null else null
	check.call(sky2 != null and vm2._explorer.enter(), "Second world enters the Planetarium")
	var guide2: CelestialGuide = vm2._explorer.guide()
	if sky2 != null:
		sky2.snap_to(w2.world_state)
		guide2.refresh(sky2, true, true)
		vm2._explorer.select_target("planet:jupiter", false)
		guide2.refresh(sky2, true, true)
		guide2.start_finder("planet:jupiter", sky2)
		check.call(guide2.finder_active() and guide2.finder_state() == "searching",
			"Second world: search running before disposal")
	await TestSupport.dispose_world(runner, w2, 0.05)
	check.call(not guide2.finder_active() and guide2.finder_state() == "idle",
		"Disposing the world cancels its finder (no task or callback behind)")
	check.call(not is_instance_valid(w2), "Second world instance is gone after disposal")

	## One horizon rule for glide and compass (item 7): a Sun still
	## drawn in its fade band (status not below) is aimed at directly
	## and its compass dot is filled.
	var sun_glide_jd := NAN
	var sun_glide_alt := 0.0
	var sun_glide_status := ""
	for minute_i in 25:
		var total_min := 30 + minute_i * 5
		state.set_custom_datetime(2026, 1, 15, 15 + total_min / 60, total_min % 60, 0.0, 60)
		w._day_auto = true
		w._weather = "clear"
		w._day_events_key = ""
		w._apply_environment()
		sky.snap_to(w.world_state)
		guide.refresh(sky, true, true)
		var sst_g: Dictionary = guide.state_of("sun")
		var salt_g := float(sst_g.get("alt_deg", -90.0))
		if salt_g > -1.2 and salt_g < -0.03 and str(sst_g.get("status", "")) != CelestialResolver.STATUS_BELOW:
			sun_glide_jd = float(sky._last_jd)
			sun_glide_alt = salt_g
			sun_glide_status = str(sst_g.get("status", ""))
			break
	check.call(is_finite(sun_glide_jd),
		"Sun glide fixture: a drawn Sun just below the horizon exists on 2026-01-15 afternoon")
	if is_finite(sun_glide_jd):
		ex.select_target("sun", true)
		check.call(absf(ex._glide_target_el - sun_glide_alt) < 0.3 and ex._glide_target_el < 1.0,
			"Glide aims directly at the drawn Sun at alt %.2f deg (target_el=%.2f, not horizon+5)" % [
				sun_glide_alt, ex._glide_target_el])
		check.call(sun_glide_status != CelestialResolver.STATUS_BELOW,
			"Sun in the fade band is not below, so its compass dot is filled (status=%s)" % sun_glide_status)
		ex._cancel_glide()

	## Tracked crossing (item 8): the telescope tracks the Moon
	## while the Sun passes through the field at a close approach;
	## the iris must close before the Sun can be seen, and the Sun
	## disc must never become visible.
	var cross_start_jd := NAN
	var scan_jd0 := SkyMath.julian_date(2026, 1, 16, 0, 0, 0.0, 60)
	var conj_candidates: Array = []
	var prev_sep_scan := 1e9
	for scan_i in 24 * 800:
		var jd_i := scan_jd0 + float(scan_i) / 24.0
		var ctx_i := CelestialResolver.context_at(jd_i, 49.0, 16.0, "clear", "day", true, "storybook", null)
		var mst_i := CelestialResolver.resolve_one("moon", ctx_i)
		var sep_i := rad_to_deg((ctx_i["sun_dir"] as Vector3).angle_to(mst_i["dir"] as Vector3))
		if sep_i < 3.0 and prev_sep_scan >= 3.0:
			conj_candidates.append(jd_i)
		prev_sep_scan = sep_i
	# Pre-evaluate whole windows in pure resolver terms: the Moon must
	# be telescope-ready 18 h before the approach, the clamped tracked
	# aim must come within the 8 deg iris cone of a drawn Sun, and
	# within the telescope field itself.
	for conj_jd_raw in conj_candidates:
		var start_jd_c := float(conj_jd_raw) - 18.0 / 24.0
		var ctx_s := CelestialResolver.context_at(start_jd_c, 49.0, 16.0, "clear", "day", true, "storybook", null)
		var mst_s := CelestialResolver.resolve_one("moon", ctx_s)
		var sep_s := rad_to_deg((ctx_s["sun_dir"] as Vector3).angle_to(mst_s["dir"] as Vector3))
		if sep_s < 8.5 or sep_s > 13.0 or float(mst_s.get("alt_deg", -90.0)) <= 5.0 \
				or not bool(mst_s.get("telescope_ok", false)):
			continue
		var seen_block_p := false
		var seen_field_p := false
		for step_p in 48:
			var jd_p := start_jd_c + float(step_p) * 0.5 / 24.0
			var ctx_p := CelestialResolver.context_at(jd_p, 49.0, 16.0, "clear", "day", true, "storybook", null)
			var mst_p := CelestialResolver.resolve_one("moon", ctx_p)
			var aa_p := SkyMath.world_dir_to_alt_az(mst_p["dir"] as Vector3)
			var aim_el_p := maxf(rad_to_deg(aa_p.x), 0.0)
			var aim_az_p := rad_to_deg(aa_p.y)
			var aim_dir_p := Vector3(sin(deg_to_rad(aim_az_p)) * cos(deg_to_rad(aim_el_p)),
				sin(deg_to_rad(aim_el_p)), -cos(deg_to_rad(aim_az_p)) * cos(deg_to_rad(aim_el_p)))
			var aim_sep_p := rad_to_deg(aim_dir_p.angle_to(ctx_p["sun_dir"] as Vector3))
			var salt_p := float(CelestialResolver.resolve_one("sun", ctx_p).get("alt_deg", -90.0))
			if aim_sep_p < 7.9 and salt_p > -2.0:
				seen_block_p = true
			if aim_sep_p < 1.4:
				seen_field_p = true
		if seen_block_p and seen_field_p:
			cross_start_jd = start_jd_c
			break
	check.call(is_finite(cross_start_jd),
		"Tracked-crossing fixture: a close Moon-Sun approach with the Sun still drawn exists in the scan window")
	if is_finite(cross_start_jd):
		var cf := SkyMath.calendar_from_julian_date(cross_start_jd + 60.0 / 1440.0)
		state.set_custom_datetime(int(cf["year"]), int(cf["month"]), int(cf["day"]),
			int(cf["hour"]), int(cf["minute"]), float(cf["second"]), 60)
		w._day_auto = true
		w._weather = "clear"
		w._day_events_key = ""
		w._apply_environment()
		sky.snap_to(w.world_state)
		await runner.process_frame
		guide.refresh(sky, true, true)
		ex.select_target("moon", false)
		guide.refresh(sky, true, true)
		check.call(bool(guide.state_of("moon").get("telescope_ok", false)),
			"Crossing fixture: Moon telescope_ok at start (alt=%.1f)" % float(guide.state_of("moon").get("alt_deg", NAN)))
		check.call(ex.open_telescope() and ex.telescope().target_id == "moon" and not ex.telescope().detail_active,
			"Telescope opens tracked on the Moon for the crossing")
		var step_jd := cross_start_jd
		var blocked_seen := false
		var blocked_missing := 0
		var in_field_seen := false
		var sun_visible_bad := false
		for step_i in 64:
			var sf := SkyMath.calendar_from_julian_date(step_jd + 60.0 / 1440.0)
			state.set_custom_datetime(int(sf["year"]), int(sf["month"]), int(sf["day"]),
				int(sf["hour"]), int(sf["minute"]), float(sf["second"]), 60)
			sky.snap_to(w.world_state)
			guide.refresh(sky, true, true)
			guide.refresh_one("moon", sky, true)
			ex.update_camera(0.0)
			ex.telescope()._refresh(true)
			var sun_st_x: Dictionary = guide.state_of("sun")
			var tel_snap_x: Dictionary = ex.telescope().snapshot()
			var aim_az_r := deg_to_rad(ex.az_deg)
			var aim_el_r := deg_to_rad(ex.el_deg)
			var aim_dir_x := Vector3(sin(aim_az_r) * cos(aim_el_r), sin(aim_el_r), -cos(aim_az_r) * cos(aim_el_r))
			var aim_sep := rad_to_deg(aim_dir_x.angle_to(sun_st_x["dir"] as Vector3))
			if aim_sep < 7.9 and float(sun_st_x.get("alt_deg", -90.0)) > -2.0:
				if bool(tel_snap_x.get("sun_blocked", false)):
					blocked_seen = true
				else:
					blocked_missing += 1
			if aim_sep < 1.4:
				in_field_seen = true
			if sky.sun_instance != null and sky.sun_instance.visible:
				sun_visible_bad = true
			if aim_sep < 1.0:
				break
			step_jd += 0.5 / 24.0
		check.call(blocked_seen and blocked_missing == 0,
			"Iris closed whenever the tracked aim came within 8 deg of a drawn Sun (seen=%s missing=%d)" % [str(blocked_seen), blocked_missing])
		check.call(in_field_seen, "Sun came within 1.4 deg of the tracked aim, deep inside the 8 deg guard")
		check.call(not sun_visible_bad, "Sun disc never visible while the telescope tracked the Moon through the crossing")
		check.call(ex.telescope().target_id == "moon", "Telescope kept tracking the Moon through the crossing")
		ex.handle_go_back()

	## Restore the fixture the exit checks expect.
	state.set_custom_datetime(2025, 3, 7, 6, 0, 0.0, 60)
	state.latitude_deg = 49.0
	state.longitude_deg = 16.0
	state.planets_enabled = true
	state.style_preset = "storybook"
	w._day_auto = true
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	sky = vm.view.astronomical_sky
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	if not vm._atlas_open():
		vm._atlas_panel.open()


## Final-package regressions (P5 E): Sun safety surface, toggle
## gestures, time invariance, and cab/overview round trips through
## the atlas telescope. Restores the exit-check fixture at the end.
const SOLAR_WAIT_TIMEOUT_MSEC := 10000


static func _advance_solar_view(runner, telescope: SkyTelescope) -> void:
	var deadline := Time.get_ticks_msec() + SOLAR_WAIT_TIMEOUT_MSEC
	while Time.get_ticks_msec() < deadline:
		telescope.prepare_aim(0.2)
		if telescope.filter_state == "on" and telescope._solar_warm_stage == 5 \
				and not telescope._warm_disc.visible and not telescope._warm_quad.visible:
			return
		await runner.process_frame


static func _request_delayed_asset(telescope: SkyTelescope, key: String, gate: Semaphore, producer: Callable) -> int:
	# Match _request_asset: never overwrite an active job or retry a failed key.
	if telescope._asset_jobs.has(key) or telescope._asset_failures.has(key):
		return -1
	# Run Semaphore-blocked test fixtures on a high-priority WorkerThreadPool
	# slot so they cannot monopolize the lone low-priority thread on 2-6 vCPU
	# machines (Godot caps max_low_priority_threads to CLAMP(n * 0.3, 1, n - 1),
	# so 4-vCPU windows-latest has 1).
	var jobs := SkyTelescope.AssetJobs.of(telescope.get_tree())
	var result := SkyTelescope.AssetJobs.Result.new()
	var task := func() -> void:
		gate.wait()
		result.value = producer.call()
	var id := WorkerThreadPool.add_task(task, true)
	jobs._results[id] = result
	telescope._asset_jobs[key] = id
	return id


static func _magenta_sentinel() -> Image:
	var image := Image.create_empty(8, 8, true, Image.FORMAT_RGBA8)
	image.fill(Color.MAGENTA)
	return image


static func _image_hash(image: Image) -> PackedByteArray:
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(image.get_data())
	return sha.finish()


static func _solar_job_lifetime_checks(runner, check: Callable, telescope: SkyTelescope) -> void:
	var jobs := SkyTelescope.AssetJobs.of(runner)
	# Drain any abandoned work from earlier opens before installing a gated job.
	var drain_deadline := Time.get_ticks_msec() + SOLAR_WAIT_TIMEOUT_MSEC
	while (not jobs._abandoned.is_empty() or not jobs._results.is_empty()) and Time.get_ticks_msec() < drain_deadline:
		await runner.process_frame
	var clean_start := telescope._asset_jobs.is_empty() and telescope._solar_304_tex == null \
			and not telescope._asset_failures.has(SkyTelescope.SUN_304_PATH) \
			and jobs._abandoned.is_empty() and jobs._results.is_empty()
	check.call(clean_start,
		"Solar job lifetime checks start with no stale jobs, failures, or 304 texture (jobs=%s failures=%s tex304=%s abandoned=%d results=%d)" % [
			str(telescope._asset_jobs), str(telescope._asset_failures), str(telescope._solar_304_tex != null),
			jobs._abandoned.size(), jobs._results.size()])
	if not clean_start:
		return
	var delayed_304 := Semaphore.new()
	var delayed_304_id := _request_delayed_asset(telescope, SkyTelescope.SUN_304_PATH, delayed_304,
		SkyTelescope._decode_image.bind(SkyTelescope.SUN_304_PATH, true))
	if delayed_304_id == -1:
		check.call(false, "Delayed 304 fixture failed to install")
		return
	var opened_304 := telescope.open_solar(true)
	if opened_304:
		var wait_304_deadline := Time.get_ticks_msec() + SOLAR_WAIT_TIMEOUT_MSEC
		while Time.get_ticks_msec() < wait_304_deadline:
			telescope.prepare_aim(0.2)
			if telescope.filter_state == "on":
				break
			await runner.process_frame
	var filter_304: String = telescope.filter_state
	var warm_304: int = telescope._solar_warm_stage
	var disc_vis_304: bool = telescope._solar_disc != null and telescope._solar_disc.visible
	var has_tex_304: bool = telescope._solar_tex != null
	var tex_304_null: bool = telescope._solar_304_tex == null
	var toggle_304: bool = telescope.solar_detail_toggle_available()
	delayed_304.post()
	check.call(opened_304, "Solar path opens before the 304 map arrives")
	check.call(filter_304 == "on",
		"Pending 304 reaches filtered state (filter=%s warm=%d)" % [filter_304, warm_304])
	check.call(disc_vis_304,
		"Pending 304 shows filtered white light disc (tex=%s)" % str(has_tex_304))
	check.call(tex_304_null,
		"Pending 304 keeps _solar_304_tex null before release")
	check.call(not toggle_304,
		"Pending 304 keeps the toggle disabled before release")
	await _advance_solar_view(runner, telescope)
	check.call(telescope.solar_detail_toggle_available() and telescope._solar_304_tex.get_image().has_mipmaps(),
		"Completed 304 enables the toggle with a mipmapped texture")
	telescope.close()

	# A missing optional file is a terminal result, even across a close.
	var missing_path := SkyTelescope.SUN_304_PATH + ".missing.jpg"
	telescope._request_asset(SkyTelescope.SUN_304_PATH, SkyTelescope._decode_image.bind(missing_path, false))
	check.call(telescope.open_solar(true), "Solar path opens with a missing 304 map")
	await _advance_solar_view(runner, telescope)
	telescope.toggle_solar_detail()
	check.call(telescope._asset_failures.has(SkyTelescope.SUN_304_PATH)
			and not telescope.solar_detail_toggle_available() and not telescope.solar_detail_active
			and telescope.filter_state == "on" and telescope._solar_disc.visible,
		"A failed 304 load leaves white light showing and the detail toggle disabled")
	telescope.close()
	telescope.preload_solar_textures()
	check.call(not telescope._asset_jobs.has(SkyTelescope.SUN_304_PATH),
		"A failed optional map is not retried on another preload")
	telescope.close()
	telescope._asset_failures.erase(SkyTelescope.SUN_304_PATH)

	var missing_hmi := SkyTelescope.SUN_HMI_PATH + ".missing.jpg"
	telescope._request_asset(SkyTelescope.SUN_HMI_PATH, SkyTelescope._decode_image.bind(missing_hmi, true))
	check.call(telescope.open_solar(true), "Solar path opens with a missing HMI map")
	await _advance_solar_view(runner, telescope)
	check.call(telescope._asset_failures.has(SkyTelescope.SUN_HMI_PATH)
			and telescope.filter_state == "on" and telescope._solar_disc.visible
			and telescope._solar_tex.get_width() == 1024,
		"Failed HMI resolves to the procedural white-light image")
	telescope.close()
	check.call(telescope.open_solar(true) and not telescope._asset_jobs.has(SkyTelescope.SUN_HMI_PATH),
		"Reopening after a failed HMI does not retry the source map")
	await _advance_solar_view(runner, telescope)
	check.call(telescope.filter_state == "on" and telescope._solar_disc.visible
			and telescope._solar_tex.get_width() == 1024,
		"Reopening after a failed HMI still shows the fallback")
	telescope.close()
	telescope._asset_failures.erase(SkyTelescope.SUN_HMI_PATH)

	# Abandon a blocked worker, reopen before releasing it, then check
	# that only the new session gets a texture and the old IDs are reaped.
	var delayed := Semaphore.new()
	var abandoned_id: int = _request_delayed_asset(telescope, SkyTelescope.SUN_HMI_PATH, delayed, _magenta_sentinel)
	if abandoned_id == -1:
		check.call(false, "Abandoned HMI sentinel fixture failed to install")
		return
	var opened_abandon := telescope.open_solar(true)
	telescope.close()
	var closed_clean := not telescope.active and telescope._asset_jobs.is_empty() \
			and jobs._abandoned.has(abandoned_id) and jobs._results.has(abandoned_id)
	var reopened_abandon := telescope.open_solar(true)
	var fresh_hmi_id: int = int(telescope._asset_jobs.get(SkyTelescope.SUN_HMI_PATH, -1))
	delayed.post()
	check.call(opened_abandon, "Solar view opens with a pending job to abandon")
	check.call(closed_clean,
		"Closing hands unfinished work to the tree without waiting or adopting the result")
	check.call(reopened_abandon and fresh_hmi_id != abandoned_id,
		"Re-entering the telescope starts a fresh HMI job")
	await _advance_solar_view(runner, telescope)
	var reap_deadline := Time.get_ticks_msec() + SOLAR_WAIT_TIMEOUT_MSEC
	while not jobs._results.is_empty() and Time.get_ticks_msec() < reap_deadline:
		await runner.process_frame
	check.call(telescope._solar_disc.visible and telescope._asset_jobs.is_empty()
			and telescope._solar_tex != null and telescope._solar_tex.get_width() == 2048
			and jobs._results.is_empty() and jobs._abandoned.is_empty(),
		"Re-entered view adopts HMI instead of the abandoned magenta sentinel and reaps all jobs")
	telescope.close()


static func _final_package_checks(runner, check: Callable, prev_mode: String) -> void:
	var w = runner._world
	var vm: ViewMode = w.view_mode
	var ex: SkyExplorer = vm._explorer
	var state = w.sky_state
	var sky = vm.view.astronomical_sky
	var guide: CelestialGuide = ex.guide()
	# Sun safety: no telescope button, no toggle, iris closed at the
	# Sun, and no way into a detail while the iris is closed.
	state.sky_mode = "astronomical"
	state.latitude_deg = 49.0
	state.longitude_deg = 16.0
	state.set_custom_datetime(2026, 7, 15, 20, 35, 0.0, 120)
	w._day_auto = true
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	sky.snap_to(w.world_state)
	await runner.process_frame
	ex.select_target("sun", false)
	var speculative: SkyTelescope = ex.telescope()
	var speculative_ids := speculative._asset_jobs.values()
	check.call(not speculative.active and speculative_ids.size() == 3,
		"Day Planetarium starts speculative jobs with the telescope still closed")
	ex.exit(true)
	check.call(not ex.active and speculative._asset_jobs.is_empty(),
		"Exiting the Planetarium abandons speculative work even with a closed telescope")
	var jobs := SkyTelescope.AssetJobs.of(runner)
	var spec_deadline := Time.get_ticks_msec() + SOLAR_WAIT_TIMEOUT_MSEC
	while not speculative_ids.all(func(id: int) -> bool: return not jobs._results.has(id)) and Time.get_ticks_msec() < spec_deadline:
		await runner.process_frame
	check.call(speculative_ids.all(func(id: int) -> bool: return not jobs._results.has(id)),
		"The tree reaps the abandoned daytime preloads")
	check.call(ex.enter(), "Planetarium re-enters for solar checks after abandoned preloads")
	guide.refresh(sky, true, true)
	ex.select_target("sun", false)
	guide.refresh(sky, true, true)
	if not vm._atlas_open():
		vm._atlas_panel.open()
	vm._atlas_panel._process(0.0)
	check.call(str(guide.state_of("sun").get("status", "")) == CelestialResolver.STATUS_VISIBLE,
		"Sun fixture: Sun visible on 2026-07-15 20:35 CEST (got %s)" % str(guide.state_of("sun").get("status", "")))
	check.call(vm._atlas_panel.telescope_rect().size.x > 0.0,
		"Sun has the filtered telescope button in the atlas strip")
	var sun_aa: Dictionary = guide.state_of("sun")
	guide.clear_target()
	ex._clear_selection()
	ex.az_deg = float(sun_aa.get("az_deg", 0.0))
	ex.el_deg = float(sun_aa.get("alt_deg", 0.0))
	check.call(ex.open_telescope(), "Free telescope opens aimed at the Sun")
	ex.update_camera(0.0)
	check.call(bool(ex.telescope().snapshot().get("sun_blocked", false)),
		"Iris closed while aimed at the Sun")
	check.call(ex.telescope().detail_toggle_body().is_empty(),
		"No detail toggle while the iris is closed at the Sun")
	ex.telescope()._tap(ex._size * 0.5)
	check.call(not ex.telescope().detail_active, "Tap at the Sun opens no detail")
	check.call(not ex.telescope().enter_detail("saturn"),
		"enter_detail refused while the iris is closed")
	ex.handle_go_back()
	check.call(not ex._telescope_on(), "Telescope closes after the Sun safety checks")
	# Filtered path (Stage B): the unfiltered open still strips the
	# Sun, the iris offers the filter button, and only the slid-on
	# filter draws the Sun sphere.
	var tel_solar = ex.telescope()
	check.call(tel_solar.open("sun") and tel_solar.target_id != "sun",
		"Unfiltered open never targets the Sun")
	check.call(tel_solar._descriptor_by_id("sun").is_empty(),
		"Sun descriptor stays empty for unfiltered paths")
	tel_solar.close()
	tel_solar.free()
	tel_solar = ex._ensure_telescope()
	var env_before: Environment = vm.view.environment
	var bg_mode_before: int = int(env_before.background_mode)
	var bg_color_before: Color = env_before.background_color
	check.call(tel_solar.open_solar(true), "Solar path opens the telescope on the Sun")
	check.call(tel_solar.filter_state == "sliding", "Filter starts sliding before any Sun shows")
	check.call(not tel_solar._solar_disc.visible, "No Sun disc while the filter slides")
	# Review P3-10: one long frame (focus loss) advances the slide
	# by at most the capped step - the filter is always seen
	# travelling, never skipped instantly.
	tel_solar.prepare_aim(5.0)
	check.call(tel_solar.filter_state == "sliding" and tel_solar._filter_slide <= tel_solar.FILTER_STEP_MAX_SECONDS / tel_solar.FILTER_SLIDE_SECONDS + 0.001,
		"One long frame advances the filter slide by at most the capped step")
	await _advance_solar_view(runner, tel_solar)
	check.call(tel_solar.filter_state == "on" and tel_solar._solar_disc.visible,
		"Slid-on filter shows the filtered Sun sphere")
	check.call(tel_solar._solar_warm_stage == 5 and not tel_solar._warm_disc.visible and not tel_solar._warm_quad.visible,
		"Solar warm-up completes and hides both dummies")
	check.call(not tel_solar._planet_content_ready,
		"Opening the iris and sliding the filter build no planet content")
	check.call(is_equal_approx(tel_solar.field_deg, 0.85),
		"Filtered Sun opens near two-thirds of the eyepiece (field 0.85 deg)")
	check.call(int(env_before.background_mode) == Environment.BG_COLOR and env_before.background_color == Color(0.0, 0.0, 0.0),
		"Filtered view blackens the sky background")
	var moon_tex: Texture2D = tel_solar._solar_moon_tex
	var moon_img := moon_tex.get_image() if moon_tex != null else Image.new()
	check.call(not moon_img.is_empty() and moon_img.get_pixel(256, 256).a > 0.99
		and moon_img.get_pixel(486, 256).a > 0.99 and moon_img.get_pixel(511, 511).a < 0.01,
		"Moon silhouette is a crisp disc (hard edge, not the soft dot)")

	tel_solar.close()
	var delayed_hmi := Semaphore.new()
	var delayed_hmi_id := _request_delayed_asset(tel_solar, SkyTelescope.SUN_HMI_PATH, delayed_hmi,
		SkyTelescope._decode_image.bind(SkyTelescope.SUN_HMI_PATH, true))
	if delayed_hmi_id == -1:
		check.call(false, "Delayed HMI fixture failed to install")
	else:
		var opened_late: bool = tel_solar.open_solar(true)
		if opened_late:
			for i in 20:
				tel_solar.prepare_aim(1.0)
				await runner.process_frame
		var late_filter: String = tel_solar.filter_state
		var late_slide: float = tel_solar._filter_slide
		var late_tex_null: bool = tel_solar._solar_tex == null
		var late_disc_hidden: bool = tel_solar._solar_disc != null and not tel_solar._solar_disc.visible
		delayed_hmi.post()
		check.call(opened_late, "Solar path reopens while HMI is still decoding")
		check.call(late_filter == "sliding" and is_equal_approx(late_slide, 1.0)
				and late_tex_null and late_disc_hidden,
			"A certified late HMI result holds the eyepiece fully covered at the slide deadline")
	await _advance_solar_view(runner, tel_solar)
	var reference := Image.new()
	var reference_ok := reference.load_jpg_from_buffer(FileAccess.get_file_as_bytes(SkyTelescope.SUN_HMI_PATH)) == OK
	if reference_ok:
		reference_ok = reference.generate_mipmaps() == OK
	var hmi: Texture2D = tel_solar._solar_mat.albedo_texture
	check.call(tel_solar.filter_state == "on" and tel_solar._solar_disc.visible
			and hmi != null and hmi == tel_solar._solar_tex
			and reference_ok and _image_hash(hmi.get_image()) == _image_hash(reference),
		"Late HMI shows the same image bytes as the synchronous reference")
	var eye_geo: Dictionary = tel_solar.eyepiece_geometry()
	var toggle_dist: float = tel_solar.solar_toggle_rect().get_center().distance_to(eye_geo["center"])
	check.call(toggle_dist > float(eye_geo["radius"]) * 0.98,
		"304 toggle sits outside the eyepiece disc area")
	check.call(tel_solar.filter_button_rect().size.x >= 64.0, "Filter button is a large touch target")
	var field_before_zoom: float = tel_solar.field_deg
	tel_solar._zoom_by(0.4)
	check.call(tel_solar.field_deg < field_before_zoom and tel_solar.field_deg >= tel_solar.SOLAR_FIELD_MIN_DEG,
		"Pinch zooms the filtered Sun toward a full eyepiece")
	# Stage C: the sphere basis is a proper rotation (no mirror),
	# the 304 big picture toggles inside the filtered view, and
	# Back steps out of it one level at a time.
	var sun_basis: Basis = tel_solar._solar_disc.global_transform.basis
	check.call(absf(sun_basis.determinant() - pow(sun_basis.x.length(), 3.0)) < 0.02 * pow(sun_basis.x.length(), 3.0),
		"Sun sphere basis is a proper (unmirrored) rotation")
	check.call(tel_solar.solar_detail_toggle_available(), "304 big-picture toggle offered in the filtered view")
	tel_solar.toggle_solar_detail()
	check.call(tel_solar.solar_detail_active, "Big picture opens inside the filtered view")
	ex.update_camera(0.0)
	check.call(tel_solar._solar_detail_root.visible and not tel_solar._solar_disc.visible,
		"Big picture shows the 304 sphere without the white-light disc")
	check.call(not tel_solar._solar_moon_disc.visible, "No Moon silhouette in the big picture")
	ex.handle_go_back()
	check.call(ex._telescope_on() and not tel_solar.solar_detail_active,
		"Back leaves the big picture, still in the filtered view")
	ex.handle_go_back()
	check.call(not ex._telescope_on(), "Back from the filtered Sun returns to observing")
	check.call(int(env_before.background_mode) == bg_mode_before and env_before.background_color == bg_color_before,
		"Sky background restored after leaving the filtered Sun")
	ex.az_deg = fposmod(ex.az_deg + 180.0, 360.0)
	check.call(tel_solar.open("moon"), "Telescope opens the Moon before switching to the Sun")
	var moon_tex_deadline := Time.get_ticks_msec() + SOLAR_WAIT_TIMEOUT_MSEC
	while Time.get_ticks_msec() < moon_tex_deadline:
		tel_solar.prepare_aim(0.0)
		if tel_solar._planet_textures.has("moon"):
			break
		await runner.process_frame
	check.call(tel_solar._planet_textures.get("moon") is CompressedTexture2D,
		"Moon texture is resident before the solar handover")
	check.call(tel_solar.open_solar(false) and tel_solar._planet_textures.is_empty() and not sky._moon_hires_on,
		"Opening the solar iris releases the planet textures and the Moon shader's reference")
	tel_solar.close()
	await _solar_job_lifetime_checks(runner, check, tel_solar)
	env_before.background_mode = Environment.BG_COLOR
	env_before.background_color = Color(0.2, 0.3, 0.4)
	check.call(tel_solar.open_solar(true), "Solar path reopens over a flat background")
	await _advance_solar_view(runner, tel_solar)
	ex.handle_go_back()
	check.call(int(env_before.background_mode) == Environment.BG_COLOR and env_before.background_color == Color(0.2, 0.3, 0.4),
		"A flat user background is respected and restored")
	# Review P3-4: restoring a flat background invalidates the
	# world view's environment cache, so the current sample
	# colour is rewritten instead of the older saved one
	# staying stale forever.
	check.call(not vm.view._environment_set,
		"Flat-background release invalidates the world environment cache")
	vm.view._sync_environment()
	check.call(env_before.background_color == vm.view._horizon_color,
		"Current sky colour rewritten after the flat restore (not the stale saved one)")
	env_before.background_mode = bg_mode_before
	env_before.background_color = bg_color_before

	# Review P2-1: stars come back after the filtered view in both
	# renderers (the mesh child re-shows through the sky's solar
	# suppression flag + live refresh, never a stranded poke).
	var sky_solar = vm.view.astronomical_sky
	for kind in ["standard", "shader"]:
		sky_solar.set_renderer_kind(kind)
		sky_solar.snap_to(w.world_state)
		await runner.process_frame
		check.call(tel_solar.open_solar(true), "Solar view opens (%s renderer)" % kind)
		var renderer_deadline := Time.get_ticks_msec() + SOLAR_WAIT_TIMEOUT_MSEC
		while Time.get_ticks_msec() < renderer_deadline:
			if tel_solar.filter_state == "on":
				break
			tel_solar.prepare_aim(0.2)
			await runner.process_frame
		ex.update_camera(0.0)
		check.call(sky_solar.solar_suppressed and not sky_solar.mesh_instance.visible,
			"Sky dome/stars suppressed during the filtered view (%s)" % kind)
		ex.handle_go_back()
		ex.update_camera(0.0)
		await runner.process_frame
		check.call(sky_solar.mesh_instance.visible and not sky_solar.solar_suppressed,
			"Stars mesh visible again after the filtered view (%s)" % kind)
	state.set_custom_datetime(2026, 1, 16, 21, 0, 0.0, 60)
	vm.view.astronomical_sky.snap_to(w.world_state)
	await runner.process_frame
	ex.update_camera(0.0)
	check.call(sky_solar.visible and sky_solar.mesh_instance.visible, "Clear night sky shows its stars after the solar view")
	state.set_custom_datetime(2026, 8, 12, 20, 0, 0.0, 120)
	vm.view.astronomical_sky.snap_to(w.world_state)
	await runner.process_frame
	# Review P3-11: at the eclipse instant the enlarged storybook
	# new Moon would swallow the drawn Sun whole; only that Moon
	# is not drawn (the Sun stays). A control instant with k<1%
	# but the Moon clear of the Sun draws normally.
	check.call(vm.view.astronomical_sky.sun_instance.visible and not vm.view.astronomical_sky.moon_instance.visible,
		"Near-new Moon overlapping the drawn Sun is not drawn over it (eclipse instant)")
	var control_jd := NAN
	var scan_base := SkyMath.julian_date(2026, 8, 9, 18, 0, 0.0, 0)
	for i in 145:
		var cand_jd := scan_base + float(i) * 3600.0 / 86400.0
		var cm: Dictionary = SunMoon.moon_state(cand_jd, 49.0, 16.0)
		var cs: Dictionary = SunMoon.sun_state(cand_jd, 49.0, 16.0)
		var csep := rad_to_deg((cm["dir"] as Vector3).normalized().angle_to((cs["dir"] as Vector3).normalized()))
		if float(cm["k"]) < 0.01 and csep > 2.5 and float(cm["alt_deg"]) > 5.0:
			control_jd = cand_jd
			break
	check.call(is_finite(control_jd), "Found a control instant (k<1%, Moon clear of the Sun)")
	if is_finite(control_jd):
		var cf := SkyMath.calendar_from_julian_date(control_jd + 120.0 / 1440.0)
		state.set_custom_datetime(int(cf["year"]), int(cf["month"]), int(cf["day"]), int(cf["hour"]), int(cf["minute"]), float(cf["second"]), 120)
		vm.view.astronomical_sky.snap_to(w.world_state)
		await runner.process_frame
		check.call(vm.view.astronomical_sky.moon_instance.visible, "Near-new Moon clear of the Sun draws normally")
	state.set_custom_datetime(2026, 8, 12, 12, 0, 0.0, 120)
	vm.view.astronomical_sky.snap_to(w.world_state)
	await runner.process_frame
	# Review P3-8 (ray side): the landscape ray ignores
	# shadow-only casters and hidden subtrees.
	var ray_parent := Node3D.new()
	vm.view.static_root.add_child(ray_parent)
	var ray_box := MeshInstance3D.new()
	var ray_mesh := BoxMesh.new()
	ray_mesh.size = Vector3(2.0, 2.0, 2.0)
	ray_box.mesh = ray_mesh
	var eye_now: Vector3 = ex._eye
	ray_box.position = eye_now + Vector3(0.0, 1.2, -6.0)
	ray_parent.add_child(ray_box)
	var ray_dir: Vector3 = (ray_box.position - eye_now).normalized()
	var hit_vis: float = VehiclePick.ray_static(vm.view, eye_now, ray_dir, 100.0)
	ray_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var hit_shadow: float = VehiclePick.ray_static(vm.view, eye_now, ray_dir, 100.0)
	ray_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	ray_parent.visible = false
	var hit_hidden: float = VehiclePick.ray_static(vm.view, eye_now, ray_dir, 100.0)
	ray_parent.visible = true
	ray_parent.free()
	check.call(hit_vis < 100.0 and hit_shadow >= 100.0 and hit_hidden >= 100.0,
		"Landscape ray ignores shadow-only and hidden geometry (vis=%.2f shadow=%.2f hidden=%.2f)" % [hit_vis, hit_shadow, hit_hidden])

	# Eclipse button + jump (review P2-2/P2-3, integration): the
	# button shows wherever the eclipse overlaps (Reykjavik day
	# totality included); fog/pause make it inactive with no
	# clock change; a routed tap jumps, slides the filter and
	# shows the filtered Sun; routed Back steps out with the
	# sky restored; Undo returns the previous instant.
	var jd_before_eclipse: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	var panel_e = vm._atlas_panel
	ex.select_target("sun", false)
	panel_e.open()
	panel_e._sync_layout()
	check.call(panel_e.eclipse_rect().size.x > 0.0 and bool(panel_e.eclipse_best().get("visible", false)),
		"Eclipse button shown at the default place")
	check.call(panel_e.eclipse_active(), "Eclipse destination eligible in clear weather")
	w._set_weather("fog")
	vm.view.astronomical_sky.snap_to(w.world_state)
	await runner.process_frame
	check.call(not panel_e.eclipse_active(), "Eclipse destination ineligible under fog")
	vm._input(_touch(11, panel_e.eclipse_rect().get_center(), true))
	vm._input(_touch(11, panel_e.eclipse_rect().get_center(), false))
	await runner.process_frame
	var jd_after_fog_tap: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	check.call(absf(jd_after_fog_tap - jd_before_eclipse) <= 2.0 / 86400.0 and not ex._telescope_on(),
		"Fogged eclipse tap changes no clock and opens nothing")
	w.set_simulation_paused(true)
	check.call(not panel_e.eclipse_active(), "Eclipse destination ineligible while paused")
	w.set_simulation_paused(false)
	w._set_weather("clear")
	vm.view.astronomical_sky.snap_to(w.world_state)
	await runner.process_frame
	check.call(panel_e.eclipse_active(), "Eclipse destination eligible again in clear weather")
	var lat_before_e := float(state.latitude_deg)
	var lon_before_e := float(state.longitude_deg)
	state.latitude_deg = 64.15
	state.longitude_deg = -21.94
	panel_e._sync_layout()
	check.call(panel_e.eclipse_rect().size.x > 0.0 and bool(panel_e.eclipse_best().get("visible", false)),
		"Eclipse button shown at Reykjavik (day-phase totality kept)")
	check.call(panel_e.eclipse_active(), "Eclipse destination eligible at Reykjavik by day")
	# Routed Reykjavik jump (review P3-6): the tap jumps in
	# phase "day", the Moon covers the Sun at true size in the
	# filtered view, and Undo returns both instant and phase.
	var phase_at := func(jd: float, la: float, lo: float) -> String:
		var ps0: Dictionary = SunMoon.sun_state(jd, la, lo)
		var ps1: Dictionary = SunMoon.sun_state(jd + 240.0 / 86400.0, la, lo)
		return DayLight.derive_phase(float(ps0["alt_deg"]), float(ps1["alt_deg"]) >= float(ps0["alt_deg"]))
	var reyk_best2: Dictionary = panel_e.eclipse_best()
	var reyk_jd: float = float(reyk_best2.get("jd_utc", NAN))
	var phase_before_reyk: String = phase_at.call(jd_before_eclipse, 49.0, 16.0)
	var record_before_reyk: bool = w.record_object_history
	w.record_object_history = true
	vm._input(_touch(13, panel_e.eclipse_rect().get_center(), true))
	vm._input(_touch(13, panel_e.eclipse_rect().get_center(), false))
	await runner.process_frame
	var jd_reyk_after: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	check.call(absf(jd_reyk_after - reyk_jd) <= 2.0 / 86400.0,
		"Reykjavik eclipse tap jumps to its best instant (diff %.2f s)" % ((jd_reyk_after - reyk_jd) * 86400.0))
	check.call(phase_at.call(jd_reyk_after, 64.15, -21.94) == "day",
		"Reykjavik jump lands in phase \"day\"")
	check.call(ex._telescope_on() and tel_solar.filter_state == "sliding",
		"Reykjavik tap opens the telescope with the filter sliding")
	await _advance_solar_view(runner, tel_solar)
	check.call(tel_solar.filter_state == "on" and tel_solar._solar_disc.visible,
		"Filter slides on at Reykjavik; filtered Sun shows")
	check.call(float(reyk_best2.get("separation_deg", 9.0)) < float(reyk_best2.get("sun_radius_deg", 0.0)) + float(reyk_best2.get("moon_radius_deg", 0.0)) and tel_solar._solar_moon_disc.visible,
		"Moon silhouette overlaps the Sun at true size in the filtered view (sep %.3f)" % float(reyk_best2.get("separation_deg", -1.0)))
	# Review P3-1: the silhouette quad is placed at 0.97x the disc
	# radius, so it must be sized from that distance - its angular
	# radius from the eye must match the true semidiameter.
	var moon_eye_dist := vm.view.camera.global_position.distance_to(tel_solar._solar_moon_disc.global_position)
	var moon_ang_deg := rad_to_deg(atan(tel_solar._solar_moon_disc.global_transform.basis.x.length() / moon_eye_dist))
	var moon_true_deg := float(reyk_best2.get("moon_radius_deg", 0.26))
	check.call(absf(moon_ang_deg - moon_true_deg) <= moon_true_deg * 0.02,
		"Eclipse Moon silhouette angular radius matches true size (got %.4f vs %.4f deg)" % [moon_ang_deg, moon_true_deg])
	vm._input(_key(KEY_ESCAPE))
	await runner.process_frame
	check.call(not ex._telescope_on(), "Back leaves the Reykjavik filtered view")
	w._undo_last_track()
	await runner.process_frame
	var jd_reyk_undone: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	check.call(absf(jd_reyk_undone - jd_before_eclipse) <= 2.0 / 86400.0 and phase_at.call(jd_reyk_undone, 49.0, 16.0) == phase_before_reyk,
		"Undo after the Reykjavik jump returns date and phase (diff %.2f s)" % ((jd_reyk_undone - jd_before_eclipse) * 86400.0))
	w.record_object_history = record_before_reyk
	state.latitude_deg = lat_before_e
	state.longitude_deg = lon_before_e
	panel_e._sync_layout()
	# The jump must push its undo track (the fixture runs with
	# history recording off in this section).
	var record_before_e: bool = w.record_object_history
	w.record_object_history = true
	vm._input(_touch(12, panel_e.eclipse_rect().get_center(), true))
	vm._input(_touch(12, panel_e.eclipse_rect().get_center(), false))
	await runner.process_frame
	var jd_after_eclipse: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	var best_ejd: float = float(panel_e.eclipse_best().get("jd_utc", NAN))
	check.call(absf(jd_after_eclipse - best_ejd) <= 2.0 / 86400.0,
		"Eclipse tap jumps to the best instant (diff %.2f s)" % ((jd_after_eclipse - best_ejd) * 86400.0))
	check.call(ex._telescope_on() and tel_solar.filter_state == "sliding",
		"Eclipse tap opens the telescope with the filter sliding")
	# Environment state after the jump, before the slide blackens
	# it: the Back restore must return exactly this (the jump
	# itself legitimately re-lights the sky for the new instant).
	var env_eclipse_mode := int(vm.view.environment.background_mode)
	var env_eclipse_color: Color = vm.view.environment.background_color
	await _advance_solar_view(runner, tel_solar)
	check.call(tel_solar.filter_state == "on" and tel_solar._solar_disc.visible,
		"Filter slides on after the eclipse jump; filtered Sun shows")
	vm._input(_key(KEY_ESCAPE))
	await runner.process_frame
	check.call(not ex._telescope_on(), "Back (routed Escape) leaves the filtered eclipse view")
	check.call(int(vm.view.environment.background_mode) == env_eclipse_mode and vm.view.environment.background_color == env_eclipse_color,
		"Sky background restored after the eclipse Back (mode %d==%d color %s==%s)" % [int(vm.view.environment.background_mode), env_eclipse_mode, str(vm.view.environment.background_color), str(env_eclipse_color)])
	check.call(sky_solar.mesh_instance.visible, "Stars mesh visible after the eclipse Back")
	var hist_dbg: Array = w.get("_history")
	var kinds_dbg := ""
	for hf in hist_dbg:
		kinds_dbg += str((hf as Dictionary).get("kind", "?")) + ","
	var top_kind := str(((hist_dbg.back() as Dictionary).get("kind", "?"))) if not hist_dbg.is_empty() else "<empty>"
	var undo_result = w._undo_last_track()
	await runner.process_frame
	var jd_undone_e: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	check.call(absf(jd_undone_e - jd_before_eclipse) <= 2.0 / 86400.0,
		"Undo after the eclipse returns the previous instant (and its phase) (undo=%s top=%s hist=%d kinds=%s rec=%s diff=%.2f s)" % [str(undo_result), top_kind, hist_dbg.size(), kinds_dbg, str(w.get("record_object_history")), (jd_undone_e - jd_before_eclipse) * 86400.0])
	w.record_object_history = record_before_e

	# Covered-Moon picking (review P2-2): at the eclipse
	# conjunction the near-new Moon is covered by the drawn Sun -
	# a centre tap on the Sun picks the Sun in moon styles A and
	# C (never the hidden Moon), the atlas still tiles the Moon,
	# and away from conjunction a tap on the Moon picks the Moon.
	var sky_live3: Node = vm.view.astronomical_sky
	var saved_moon_style := str(state.moon_style)
	for mstyle in ["A", "C"]:
		state.moon_style = mstyle
		state.set_custom_datetime(2026, 8, 12, 20, 0, 0.0, 120)
		sky_live3.snap_to(w.world_state)
		await runner.process_frame
		await runner.process_frame
		check.call(sky_live3.moon_covered_by_sun(),
			"Eclipse conjunction Moon is covered (style %s)" % mstyle)
		var sun_desc2 := {}
		var moon_desc2 := {}
		for entry2 in sky_live3.visible_sky_objects(true, 3.0):
			if str(entry2.get("id", "")) == "sun":
				sun_desc2 = entry2
			elif str(entry2.get("id", "")) == "moon":
				moon_desc2 = entry2
		check.call(not sun_desc2.is_empty() and not moon_desc2.is_empty() and bool(moon_desc2.get("covered_by_sun", false)),
			"Covered Moon stays in the sky list flagged (style %s)" % mstyle)
		if not sun_desc2.is_empty():
			ex.az_deg = float(sun_desc2.get("az_deg", 0.0))
			ex.el_deg = clampf(float(sun_desc2.get("alt_deg", 0.0)), -80.0, 80.0)
			ex.update_camera(0.0)
			ex.tap_at(runner.root.get_visible_rect().size * 0.5)
			await runner.process_frame
			await runner.process_frame
			check.call(str(ex.selected.get("id", "")) == "sun",
				"Tap on the covered conjunction picks the Sun (style %s)" % mstyle)
	var moon_ctrl_jds: Array = []
	var moon_scan_base := SkyMath.julian_date(2026, 1, 10, 18, 0, 0.0, 0)
	var last_ctrl_jd := -1.0
	for i in 24 * 20:
		var cand2 := moon_scan_base + float(i) * 3600.0 / 86400.0
		var mm2: Dictionary = SunMoon.moon_state(cand2, 49.0, 16.0)
		var ss2: Dictionary = SunMoon.sun_state(cand2, 49.0, 16.0)
		var sep2 := rad_to_deg((mm2["dir"] as Vector3).normalized().angle_to((ss2["dir"] as Vector3).normalized()))
		if float(mm2["k"]) > 0.15 and float(mm2["alt_deg"]) > 20.0 and sep2 > 12.0 and float(ss2["alt_deg"]) < -6.0 \
				and cand2 - last_ctrl_jd >= 6.0 / 24.0:
			moon_ctrl_jds.append(cand2)
			last_ctrl_jd = cand2
			if moon_ctrl_jds.size() >= 6:
				break
	check.call(not moon_ctrl_jds.is_empty(), "Found uncovered Moon instants for the tap control")
	var moon_picked := false
	for ctrl_jd in moon_ctrl_jds:
		if moon_picked:
			break
		var mf := SkyMath.calendar_from_julian_date(float(ctrl_jd) + 120.0 / 1440.0)
		state.set_custom_datetime(int(mf["year"]), int(mf["month"]), int(mf["day"]), int(mf["hour"]), int(mf["minute"]), float(mf["second"]), 120)
		sky_live3.snap_to(w.world_state)
		await runner.process_frame
		await runner.process_frame
		if sky_live3.moon_covered_by_sun():
			continue
		var moon_desc3 := {}
		for entry3 in sky_live3.visible_sky_objects(true, 3.0):
			if str(entry3.get("id", "")) == "moon":
				moon_desc3 = entry3
		if moon_desc3.is_empty():
			continue
		ex.az_deg = float(moon_desc3.get("az_deg", 0.0))
		ex.el_deg = clampf(float(moon_desc3.get("alt_deg", 0.0)), -80.0, 80.0)
		# Force the aim glide to completion (update_camera(0)
		# would leave the camera at the previous orientation).
		for glide_i in 12:
			ex.update_camera(0.5)
		# Tap-at cycles ranked candidates (a stale marker from
		# the previous aim can take the first tap, and a low Moon
		# can sit behind scenery); the Moon must be reachable by
		# tapping its disc at some clear instant.
		for tap_i in 6:
			if str(ex.selected.get("id", "")) == "moon":
				moon_picked = true
				break
			ex.tap_at(runner.root.get_visible_rect().size * 0.5)
			await runner.process_frame
			await runner.process_frame
	check.call(moon_picked, "Tap on the uncovered Moon still picks the Moon (selected=%s)" % str(ex.selected.get("id", "<none>")))
	state.set_custom_datetime(2026, 8, 12, 20, 0, 0.0, 120)
	sky_live3.snap_to(w.world_state)
	await runner.process_frame
	ex.select_target("sun", false)
	panel_e.open()
	panel_e._sync_layout()
	check.call(panel_e._tile_rects.has("moon") and (panel_e._tile_rects["moon"] as Rect2).size.x > 0.0,
		"Atlas still tiles the covered Moon")
	panel_e.close()

	# Same-mode rebuild survival (review P2-4): a season-change
	# static rebuild through the real async path keeps the
	# planetarium, the selection and an open telescope; the
	# balloon height follows the new geometry.
	ex.select_target("mars", false)
	check.call(tel_solar.open_solar(true), "Solar view open for the rebuild survival check")
	await _advance_solar_view(runner, tel_solar)
	var sel_before_rebuild := str(guide.target_id)
	var season_before := str(w.get("_season"))
	# Force the real async preparation path (ViewMode._process):
	# with painted/hybrid shadows off and LOD off the rebuild
	# would run synchronously and never exercise _prepare.
	vm.view.model_lod_enabled = true
	var scans_before_rebuild: int = ex.balloon_height_scans
	w._set_season("winter" if season_before == "summer" else "summer")
	w.world_state.notify_edited()
	state.set_custom_datetime(2026, 8, 12, 12, 0, 0.0, 120)
	vm.view.astronomical_sky.snap_to(w.world_state)
	var rebuild_start_guard := 0
	while not vm.preparing and rebuild_start_guard < 180:
		await runner.process_frame
		rebuild_start_guard += 1
	var rebuild_guard := 0
	while vm.preparing and rebuild_guard < 900:
		await runner.process_frame
		rebuild_guard += 1
	await runner.process_frame
	ex.update_camera(0.0)
	check.call(not vm.preparing, "Async rebuild finishes (guard=%d mode=%d)" % [rebuild_guard, int(vm.mode)])
	check.call(ex.active, "Planetarium survives the async rebuild")
	check.call(ex._telescope_on() and tel_solar.filter_state == "on", "Open telescope survives the rebuild")
	check.call(str(guide.target_id) == sel_before_rebuild, "Sky selection survives the rebuild")
	# Exactly one height scan per finished rebuild (review
	# P2-1): the static MultiMesh visibility settles with the
	# first completed ModelLOD pass after the build, and the
	# height re-measures exactly once then - never polled.
	# (The height comparison below scans once more, after
	# these counts.)
	var scan_settled := false
	for i in 900:
		await runner.process_frame
		ex.update_camera(0.016)
		if ex.balloon_height_scans == scans_before_rebuild + 1:
			scan_settled = true
			break
	check.call(scan_settled,
		"Balloon height re-measured once the finished build settled (scans %d -> %d)" % [scans_before_rebuild, ex.balloon_height_scans])
	for i in 130:
		ex.update_camera(0.016)
	check.call(ex.balloon_height_scans == scans_before_rebuild + 1,
		"No further height scans while stepping (no settle polling, scans %d)" % ex.balloon_height_scans)
	check.call(is_equal_approx(ex._balloon_height, ex.compute_balloon_height()),
		"Balloon height follows the rebuilt geometry (h=%s computed=%s seen=%s builds=%s flying=%s)" % [str(ex._balloon_height), str(ex.compute_balloon_height()), str(ex._static_builds_seen), str(ex._geometry_builds()), str(ex._balloon_flying)])
	ex.handle_go_back()
	w._set_season(season_before)
	w.world_state.notify_edited()
	state.set_custom_datetime(2026, 8, 12, 12, 0, 0.0, 120)
	var rebuild_start_guard2 := 0
	while not vm.preparing and rebuild_start_guard2 < 180:
		await runner.process_frame
		rebuild_start_guard2 += 1
	var rebuild_guard2 := 0
	while vm.preparing and rebuild_guard2 < 900:
		await runner.process_frame
		rebuild_guard2 += 1
	vm.view.model_lod_enabled = false
	panel_e.close()

	# Teardown with a surviving sky (review P2-3): freeing the
	# telescope while the filtered view is on runs the same
	# guarded cleanup as close() - every flag lifted, Moon size
	# and star pixel size restored, background restored - and
	# the explorer reads the freed telescope as absent.
	var mult_before_disposal: float = sky_solar.moon_size_multiplier
	vm.view.environment.background_mode = Environment.BG_SKY
	check.call(tel_solar.open_solar(true), "Solar view open for the disposal check")
	await _advance_solar_view(runner, tel_solar)
	check.call(tel_solar.filter_state == "on" and sky_solar.solar_suppressed,
		"Filtered view armed for the disposal check")
	var env_mode_disposal := Environment.BG_SKY
	check.call(tel_solar._saved_bg_mode == env_mode_disposal and vm.view.environment.background_mode == Environment.BG_COLOR,
		"Disposal fixture captured a sky background before the telescope blackened it")
	var env_color_disposal: Color = tel_solar._saved_bg_color
	tel_solar.free()
	check.call(not ex._telescope_on() and ex.telescope() == null,
		"Explorer reads a freed telescope as absent")
	check.call(not sky_solar.sun_suppressed and not sky_solar.stars_suppressed and not sky_solar.solar_suppressed \
			and not sky_solar.planets_suppressed and not sky_solar.constellation_art_suppressed \
			and not sky_solar.constellation_lines_suppressed and not sky_solar.milkyway_suppressed \
			and not sky_solar._moon_hires_on,
		"Disposal lifts every sky suppression flag (incl. Moon telescope texture)")
	check.call(is_equal_approx(sky_solar.moon_size_multiplier, mult_before_disposal) and not sky_solar.star_pixel_mode,
		"Disposal restores Moon size multiplier and star pixel size")
	check.call(int(vm.view.environment.background_mode) == env_mode_disposal and vm.view.environment.background_color == env_color_disposal,
		"Disposal restores the sky background")
	tel_solar = ex._ensure_telescope()
	check.call(tel_solar != null and is_instance_valid(tel_solar), "Explorer rebuilds a fresh telescope after disposal")

	# Live renderer switch with the filtered view on (review
	# P2-3): the resource rebuild is separate from the exit
	# cleanup - the filter stays on, suppression stays up and
	# the Sun disc shows again on the new renderer.
	var kind_other := "standard" if str(sky_solar.renderer_kind) == "shader" else "shader"
	check.call(tel_solar.open_solar(true), "Solar view open for the live switch check")
	var live_on_deadline := Time.get_ticks_msec() + SOLAR_WAIT_TIMEOUT_MSEC
	while Time.get_ticks_msec() < live_on_deadline:
		if tel_solar.filter_state == "on":
			break
		tel_solar.prepare_aim(0.2)
		await runner.process_frame
	sky_solar.set_renderer_kind(kind_other)
	tel_solar._check_renderer()
	var live_tex_deadline := Time.get_ticks_msec() + SOLAR_WAIT_TIMEOUT_MSEC
	while Time.get_ticks_msec() < live_tex_deadline:
		if tel_solar._solar_tex != null:
			break
		tel_solar.prepare_aim(0.2)
		await runner.process_frame
	ex.update_camera(0.0)
	check.call(ex._telescope_on() and tel_solar.filter_state == "on" and tel_solar._solar_disc.visible and sky_solar.solar_suppressed,
		"Live renderer switch keeps the filtered view on")
	tel_solar.close()

	# Destination guard (review item 1): enter_detail validates where
	# the detail will aim, not the current camera aim. One scan finds
	# a safe detail planet (up, far from the Sun, telescope-ready) and
	# a planet sitting inside the 8 deg iris cone.
	var guard_safe_jd := NAN
	var guard_safe_body := ""
	var guard_near_jd := NAN
	var guard_near_body := ""
	var guard_jd := SkyMath.julian_date(2026, 1, 1, 0, 0, 0.0, 0)
	var guard_jd_end := guard_jd + 365.0
	while guard_jd < guard_jd_end and (not is_finite(guard_safe_jd) or not is_finite(guard_near_jd)):
		var gctx := CelestialResolver.context_at(guard_jd, 49.0, 16.0, "clear", "evening", true, "storybook", null)
		var gsdan := CelestialResolver.resolve_one("sun", gctx)
		var sun_alt_g := float(gsdan.get("alt_deg", -90.0))
		for gbody in ["mercury", "venus", "mars", "jupiter", "saturn"]:
			var gst: Dictionary = CelestialResolver.resolve_one("planet:" + gbody, gctx)
			if gst.is_empty():
				continue
			var galt := float(gst.get("alt_deg", -90.0))
			var gsep := rad_to_deg((gctx["sun_dir"] as Vector3).angle_to(gst["dir"] as Vector3))
			if not is_finite(guard_safe_jd) and galt > 15.0 and gsep > 20.0 and sun_alt_g > -1.0 and sun_alt_g < 3.0 and bool(gst.get("telescope_ok", false)):
				guard_safe_jd = guard_jd
				guard_safe_body = gbody
			if not is_finite(guard_near_jd) and galt > 3.0 and sun_alt_g > -1.0 and sun_alt_g < 3.0 and gsep < 6.0:
				guard_near_jd = guard_jd
				guard_near_body = gbody
		guard_jd += 0.25
	check.call(is_finite(guard_safe_jd) and is_finite(guard_near_jd),
		"Destination-guard fixture: safe and near-Sun detail planets exist in the scan (safe=%s near=%s)" % [guard_safe_body, guard_near_body])

	# Pinch entry attempt at a Sun aim: tracked safe planet, field at
	# the full-eyepiece limit, aim dragged onto the Sun (iris closed).
	# Pinching in must reach enter_detail and open the detail, because
	# the destination (the planet) is safe.
	if is_finite(guard_safe_jd):
		var pf := SkyMath.calendar_from_julian_date(guard_safe_jd + 60.0 / 1440.0)
		state.set_custom_datetime(int(pf["year"]), int(pf["month"]), int(pf["day"]),
			int(pf["hour"]), int(pf["minute"]), float(pf["second"]), 60)
		state.sky_mode = "astronomical"
		state.planets_enabled = true
		w._day_auto = true
		w._weather = "clear"
		w._day_events_key = ""
		w._apply_environment()
		sky.snap_to(w.world_state)
		await runner.process_frame
		guide.refresh(sky, true, true)
		ex.select_target("planet:" + guard_safe_body, false)
		guide.refresh(sky, true, true)
		check.call(ex.open_telescope() and ex.telescope().target_id == "planet:" + guard_safe_body,
			"Pinch fixture: true view tracked on the safe planet")
		ex.update_camera(0.0)
		var sun_g: Dictionary = guide.state_of("sun")
		ex.az_deg = float(sun_g.get("az_deg", 0.0))
		ex.el_deg = float(sun_g.get("alt_deg", 0.0))
		ex.telescope()._update_sun_block()
		check.call(bool(ex.telescope().snapshot().get("sun_blocked", false)),
			"Pinch fixture: iris closed at the dragged Sun aim")
		ex.telescope().field_deg = ex.telescope().full_eyepiece_field_deg()
		ex.telescope()._zoom_by(0.5)
		check.call(ex.telescope().detail_active and ex.telescope().detail_body == guard_safe_body,
			"Pinch past the limit at a Sun aim opens the safe planet's detail (destination guard)")
		ex.handle_go_back()
		check.call(ex._telescope_on() and not ex.telescope().detail_active,
			"Back from the pinch-entered detail returns to the true view")
		ex.handle_go_back()
		check.call(not ex._telescope_on(), "Telescope closes after the pinch destination check")

		# Atlas hand-over while the camera still sits on the Sun: the
		# safe planet's detail must open (old aim must not refuse it).
		if not vm._atlas_open():
			vm._atlas_panel.open()
		var sun_g2: Dictionary = guide.state_of("sun")
		ex.az_deg = float(sun_g2.get("az_deg", 0.0))
		ex.el_deg = float(sun_g2.get("alt_deg", 0.0))
		check.call(ex.open_telescope_for_atlas("planet:" + guard_safe_body) and ex.telescope().detail_active,
			"Atlas hand-over opens the safe detail although the camera sits on the Sun")
		check.call(not bool(ex.telescope().snapshot().get("sun_blocked", true))
			and not (sky.sun_instance != null and sky.sun_instance.visible),
			"Sun disc suppressed and iris open on the safe destination right after entry")
		ex.handle_go_back()
		check.call(not ex._telescope_on() and vm._atlas_open(),
			"One Back from the atlas-opened detail returns to the sky/atlas")

	# Refused side: tracked planet inside the iris cone, current aim
	# safe. Entry must be refused with no state change at all, and
	# Back behaves as in the true view.
	if is_finite(guard_near_jd):
		var nf := SkyMath.calendar_from_julian_date(guard_near_jd + 60.0 / 1440.0)
		state.set_custom_datetime(int(nf["year"]), int(nf["month"]), int(nf["day"]),
			int(nf["hour"]), int(nf["minute"]), float(nf["second"]), 60)
		state.sky_mode = "astronomical"
		state.planets_enabled = true
		w._day_auto = true
		w._weather = "clear"
		w._day_events_key = ""
		w._apply_environment()
		sky.snap_to(w.world_state)
		await runner.process_frame
		guide.refresh(sky, true, true)
		if not ex.active:
			ex.enter()
		var near_st: Dictionary = guide.state_of("planet:" + guard_near_body)
		check.call(ex.open_telescope("planet:" + guard_near_body) and ex.telescope().target_id == "planet:" + guard_near_body
			and not ex.telescope().detail_active,
			"Refusal fixture: true view tracked on the near-Sun planet")
		ex.az_deg = fposmod(float(near_st.get("az_deg", 0.0)) + 25.0, 360.0)
		ex.el_deg = float(near_st.get("alt_deg", 0.0))
		ex.telescope()._update_sun_block()
		check.call(not bool(ex.telescope().snapshot().get("sun_blocked", true)),
			"Refusal fixture: iris open at the safe dragged aim")
		var keep_az := ex.az_deg
		var keep_el := ex.el_deg
		var keep_field := float(ex.telescope().field_deg)
		check.call(not ex.telescope().enter_detail(guard_near_body),
			"Destination inside the iris cone refused although the current aim is safe")
		check.call(not ex.telescope().detail_active and ex.telescope().target_id == "planet:" + guard_near_body
			and is_equal_approx(ex.az_deg, keep_az) and is_equal_approx(ex.el_deg, keep_el)
			and is_equal_approx(ex.telescope().field_deg, keep_field),
			"Refused entry leaves target, aim and field untouched")
		ex.handle_go_back()
		check.call(not ex._telescope_on(), "Back after the refused entry closes the true view")

	# Portrait toggle (review item 5): at 720x1280 the toggle rect must
	# stay fully on screen and clear of Back, and press+release must
	# toggle both ways. Also covers the untracked nearest-in-field
	# offer (item 4 cache path) before the tracked toggle.
	if is_finite(guard_safe_jd):
		var saved_ex_size: Vector2 = ex._size
		var saved_ex_scale: float = ex._scale
		ex.layout(Vector2(720, 1280), 1280.0 / 720.0, 0.0)
		await runner.process_frame
		var qf := SkyMath.calendar_from_julian_date(guard_safe_jd + 60.0 / 1440.0)
		state.set_custom_datetime(int(qf["year"]), int(qf["month"]), int(qf["day"]),
			int(qf["hour"]), int(qf["minute"]), float(qf["second"]), 60)
		state.sky_mode = "astronomical"
		state.planets_enabled = true
		w._day_auto = true
		w._weather = "clear"
		w._day_events_key = ""
		w._apply_environment()
		sky.snap_to(w.world_state)
		await runner.process_frame
		guide.refresh(sky, true, true)
		if not ex.active:
			ex.enter()
		var safe_st_q: Dictionary = guide.state_of("planet:" + guard_safe_body)
		if ex._telescope_on():
			ex.handle_go_back()
		guide.clear_target()
		ex._clear_selection()
		ex.selected = {}
		ex.az_deg = float(safe_st_q.get("az_deg", 0.0))
		ex.el_deg = float(safe_st_q.get("alt_deg", 0.0))
		check.call(ex.open_telescope() and ex.telescope().target_id.is_empty(),
			"Portrait fixture: free telescope aimed at the safe planet")
		ex.update_camera(0.0)
		check.call(ex.telescope().detail_toggle_body() == guard_safe_body,
			"Untracked toggle offers the nearest detail planet inside the field (cache path)")
		ex.handle_go_back()
		ex.select_target("planet:" + guard_safe_body, false)
		guide.refresh(sky, true, true)
		check.call(ex.open_telescope() and ex.telescope().target_id == "planet:" + guard_safe_body,
			"Portrait fixture: tracked true view on the safe planet")
		ex.update_camera(0.0)
		var rect_q: Rect2 = ex.telescope().detail_toggle_rect()
		var back_q: Rect2 = ex.telescope().back_rect()
		check.call(rect_q.position.x >= 0.0 and rect_q.position.y >= 0.0
			and rect_q.end.x <= 720.0 and rect_q.end.y <= 1280.0,
			"Portrait toggle rect fully on screen at 720x1280 (rect %s)" % str(rect_q))
		check.call(not rect_q.intersects(back_q), "Portrait toggle rect does not intersect Back")
		var tc_q: Vector2 = rect_q.get_center()
		vm._input(_touch(70, tc_q, true))
		vm._input(_touch(70, tc_q, false))
		check.call(ex.telescope().detail_active, "Portrait toggle press+release enters the detail")
		vm._input(_touch(71, tc_q, true))
		vm._input(_touch(71, tc_q, false))
		check.call(not ex.telescope().detail_active, "Portrait toggle press+release returns to the true view")
		ex.handle_go_back()
		ex.layout(saved_ex_size, saved_ex_scale, 0.0)
		await runner.process_frame

	# Outer planets (Uranus/Neptune): atlas -> detail -> toggle -> true
	# view -> pick -> Escape -> Back, by touch, for both. Fixture
	# instants are their 2026 oppositions (evening, high in the sky).
	ex.set_markers_mode("symbols")
	for outer_case in [["uranus", 2026, 11, 27, 21, 0, 60], ["neptune", 2026, 10, 15, 23, 0, 120]]:
		var obody := str(outer_case[0])
		var oid := "planet:" + obody
		state.set_custom_datetime(int(outer_case[1]), int(outer_case[2]), int(outer_case[3]),
			int(outer_case[4]), int(outer_case[5]), 0.0, int(outer_case[6]))
		state.sky_mode = "astronomical"
		state.planets_enabled = true
		w._day_auto = true
		w.world_state.set_day_phase("night")
		w._weather = "clear"
		w._day_events_key = ""
		w._apply_environment()
		sky.snap_to(w.world_state)
		await runner.process_frame
		await runner.process_frame
		guide.refresh(sky, true, true)
		if not ex.active:
			ex.enter()
		var naked_ids := {}
		if sky.planet_layer != null:
			for lp in sky.planet_layer.live_planets():
				naked_ids[str(lp.get("body_key", ""))] = true
		check.call(not naked_ids.has("uranus") and not naked_ids.has("neptune"),
			"Naked-eye sky draws neither outer planet (%s fixture)" % obody)
		if not vm._atlas_open():
			vm._atlas_panel.open()
		ex.select_target(oid, false)
		guide.refresh(sky, true, true)
		check.call(str(guide.state_of(oid).get("status", "")) == "telescope_only"
			and bool(guide.state_of(oid).get("telescope_ok", false)),
			"%s reads telescope_only + telescope_ok at the fixture" % obody)
		check.call(not vm._atlas_panel._show_good_time_control(oid),
			"No clock button for %s while the telescope shows it" % obody)
		guide.start_finder(oid, sky)
		check.call(guide.finder_state() == "idle" and not guide.finder_active(),
			"No good-time search starts for %s while the telescope shows it" % obody)
		check.call(ex.open_telescope_for_atlas(oid) and ex.telescope().detail_active
			and str(ex.telescope().detail_body) == obody,
			"Atlas hand-over opens the %s detail" % obody)
		var orect: Rect2 = ex.telescope().detail_toggle_rect()
		var oc: Vector2 = orect.get_center()
		vm._input(_touch(80, oc, true))
		vm._input(_touch(80, oc, false))
		check.call(ex._telescope_on() and not ex.telescope().detail_active
			and str(ex.telescope().snapshot().get("target_id", "")) == oid
			and str(ex.telescope().snapshot().get("detail_toggle", "")) == obody,
			"Toggle touch leaves the %s detail to the true view at the hand-over field" % obody)
		# Pick in the eyepiece: tap the tracked planet at the centre
		# (settle the tracked aim first so the planet sits centred).
		ex.update_camera(0.0)
		await runner.process_frame
		# True-view star point: real projected diameter of the drawn
		# quad (camera projection of its two side points), scaled to
		# the 1200 px reference height -- a soft point a child can
		# find, ~6 px (Uranus) / ~5 px (Neptune) at that height.
		var dot_inst: MeshInstance3D = (ex.telescope()._outer_dots as Dictionary).get(obody, null)
		check.call(dot_inst != null and dot_inst.visible,
			"%s star point is drawn in the true view" % obody)
		if dot_inst != null and dot_inst.visible:
			var cam_o: Camera3D = vm.view.camera
			var basis_x: Vector3 = dot_inst.global_transform.basis.x
			var proj_px := cam_o.unproject_position(dot_inst.global_position - basis_x) \
				.distance_to(cam_o.unproject_position(dot_inst.global_position + basis_x))
			var vp_h_o := maxf(1.0, float(vm.viewport.size.y))
			var at_1200 := proj_px * 1200.0 / vp_h_o
			var want_px := 6.0 if obody == "uranus" else 5.0
			check.call(absf(at_1200 - want_px) <= 0.75,
				"%s star point projected diameter %.1f px at 1200 height (want ~%.0f, viewport h %.0f)" % [obody, at_1200, want_px, vp_h_o])
		var center_o: Vector2 = ex.telescope().eyepiece_geometry()["center"]
		vm._input(_touch(81, center_o, true))
		vm._input(_touch(81, center_o, false))
		check.call(ex.telescope().detail_active and str(ex.telescope().detail_body) == obody,
			"Eyepiece pick tap re-enters the %s detail" % obody)
		vm._input(_key(KEY_ESCAPE))
		check.call(ex._telescope_on() and not ex.telescope().detail_active
			and str(ex.telescope().target_id) == oid,
			"Escape from the %s detail returns to the true view" % obody)
		ex.handle_go_back()
		check.call(not ex._telescope_on() and vm._atlas_open() and guide.target_id == oid
			and ex.markers_mode() == "symbols",
			"Back closes the %s telescope to sky/atlas, target and markers unchanged" % obody)
		# Threshold crossing while tracking (bad weather kills the
		# telescope limit): the toggle offer and detail entry follow
		# the shared rule live, an open detail hands back
		# automatically, both directions, and Back always works.
		# Uranus needs fog (rain still reaches mag 5.6); Neptune at
		# its moon-down fixture takes rain (fog would empty the sky
		# and auto-exit the explorer). Five bright planets untouched.
		var bad_weather := "fog" if obody == "uranus" else "rain"
		check.call(ex.open_telescope_for_atlas(oid) and ex.telescope().detail_active,
			"Reopen %s detail for the threshold crossing" % obody)
		check.call(ex.telescope().toggle_detail() and not ex.telescope().detail_active,
			"Toggle back to the %s true view before bad weather" % obody)
		check.call(str(ex.telescope().detail_toggle_body()) == obody,
			"%s toggle offered in the true view on a clear night" % obody)
		w._weather = bad_weather
		w._day_events_key = ""
		w._apply_environment()
		sky.snap_to(w.world_state)
		await runner.process_frame
		guide.refresh(sky, true, true)
		ex.telescope()._refresh(true)
		ex.update_camera(0.0)
		await runner.process_frame
		check.call(ex._telescope_on() and str(ex.telescope().detail_toggle_body()) == "",
			"%s toggle no longer offered in %s (rule fails)" % [obody, bad_weather])
		check.call(not ex.telescope().enter_detail(obody) and not ex.telescope().detail_active
			and str(ex.telescope().target_id) == oid,
			"%s detail entry refused in %s without side effects" % [obody, bad_weather])
		w._weather = "clear"
		w._day_events_key = ""
		w._apply_environment()
		sky.snap_to(w.world_state)
		await runner.process_frame
		guide.refresh(sky, true, true)
		ex.telescope()._refresh(true)
		ex.update_camera(0.0)
		await runner.process_frame
		check.call(str(ex.telescope().detail_toggle_body()) == obody,
			"%s toggle offered again after bad weather clears (reverse crossing)" % obody)
		check.call(ex.telescope().enter_detail(obody) and ex.telescope().detail_active,
			"%s detail entry works again after bad weather clears" % obody)
		w._weather = bad_weather
		w._day_events_key = ""
		w._apply_environment()
		sky.snap_to(w.world_state)
		await runner.process_frame
		guide.refresh(sky, true, true)
		ex.telescope()._refresh(true)
		ex.update_camera(0.0)
		await runner.process_frame
		check.call(not ex.telescope().detail_active and ex._telescope_on()
			and str(ex.telescope().target_id) == oid,
			"Open %s detail hands back to the true view in %s (telescope stays up)" % [obody, bad_weather])
		ex.handle_go_back()
		check.call(not ex._telescope_on() and vm._atlas_open(),
			"Back still closes the %s telescope after the automatic hand-back" % obody)
		w._weather = "clear"
		w._day_events_key = ""
		w._apply_environment()
		sky.snap_to(w.world_state)
		await runner.process_frame
		guide.refresh(sky, true, true)

	# Time invariance: opening, selecting, finding and leaving never
	# move the sky; only the tap on the offered result may.
	state.set_custom_datetime(2025, 8, 15, 20, 0, 0.0, 60)
	state.latitude_deg = 49.0
	state.longitude_deg = 16.0
	state.planets_enabled = true
	w._day_auto = false
	w.world_state.set_day_phase("night")
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	var jd_time0: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	if not vm._atlas_open():
		vm._atlas_panel.open()
	ex.select_target("planet:jupiter", false)
	guide.refresh(sky, true, true)
	guide.start_finder("planet:jupiter", sky)
	var pump_deadline := Time.get_ticks_msec() + 15000
	while guide.finder_active() and Time.get_ticks_msec() < pump_deadline:
		guide.pump_finder(sky)
		OS.delay_msec(10)
	guide.pump_finder(sky)
	var jd_found_t := float(guide.finder_result().get("jd", NAN))
	check.call(guide.finder_state() == "found" and is_finite(jd_found_t),
		"Time-invariance fixture: finder found a Jupiter moment")
	var jd_after_find: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	check.call(absf(jd_after_find - jd_time0) < 10.0 / 86400.0
		and absf(jd_after_find - jd_found_t) > 3600.0 / 86400.0,
		"Opening/selecting/finding does not move the sky (drift %.1f s)" % absf((jd_after_find - jd_time0) * 86400.0))
	ex.exit(true)
	var jd_after_leave: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	check.call(absf(jd_after_leave - jd_time0) < 10.0 / 86400.0,
		"Leaving the Planetarium does not move the sky")
	check.call(ex.enter(), "Planetarium re-enters for the toggle gesture checks")
	sky = vm.view.astronomical_sky
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)

	# Toggle gestures in the true view (Saturn tracked): drag, pinch
	# (two fingers), cancel and lost release all behave like the
	# Back button; time does not move.
	state.set_custom_datetime(2025, 11, 15, 20, 0, 0.0, 60)
	w._day_auto = false
	w.world_state.set_day_phase("night")
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	sky.snap_to(w.world_state)
	await runner.process_frame
	guide.refresh(sky, true, true)
	ex.select_target("planet:saturn", false)
	guide.refresh(sky, true, true)
	check.call(ex.open_telescope() and not ex.telescope().detail_active
		and ex.telescope().target_id == "planet:saturn",
		"True view opens tracked on Saturn for the toggle gestures")
	var jd_toggle0: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	ex.update_camera(0.0)
	var tc_g: Vector2 = ex.telescope().detail_toggle_rect().get_center()
	vm._input(_touch(60, tc_g, true))
	vm._input(_drag(60, tc_g + Vector2(20, 0), Vector2(20, 0)))
	vm._input(_touch(60, tc_g + Vector2(20, 0), false))
	check.call(not ex.telescope().detail_active,
		"Drag starting on the toggle does not toggle")
	vm._input(_touch(60, tc_g, true))
	vm._input(_touch(61, tc_g + Vector2(140, 0), true))
	vm._input(_drag(61, tc_g + Vector2(180, 0), Vector2(40, 0)))
	vm._input(_touch(61, tc_g + Vector2(180, 0), false))
	vm._input(_touch(60, tc_g, false))
	check.call(not ex.telescope().detail_active,
		"Pinch (two fingers) starting on the toggle does not toggle")
	vm._input(_touch(62, tc_g, true))
	vm._input(_touch(62, tc_g, false, true))
	check.call(not ex.telescope().detail_active,
		"Cancelled release on the toggle does not toggle")
	vm._input(_touch(63, tc_g, true))
	check.call(not ex.telescope().detail_active,
		"Toggle press alone (lost release) does not toggle yet")
	vm._input(_touch(63, tc_g, true))
	vm._input(_touch(63, tc_g, false))
	check.call(ex.telescope().detail_active and str(ex.telescope().detail_body) == "saturn",
		"Toggle works at the first try after a lost toggle release")
	var jd_toggle1: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
	check.call(absf(jd_toggle1 - jd_toggle0) < 15.0 / 86400.0,
		"Toggling the detail does not move the sky (drift %.1f s)" % absf((jd_toggle1 - jd_toggle0) * 86400.0))
	ex.handle_go_back()
	check.call(ex._telescope_on() and not ex.telescope().detail_active,
		"Back from the toggle-entered detail returns to the true view")
	ex.handle_go_back()
	check.call(not ex._telescope_on(), "Telescope closed after the toggle gesture checks")

	# Cab round trip: cab -> Planetarium -> atlas telescope -> cab. Needs a
	# followed vehicle; this fixture has none, so the trip is proven in the
	# view_ui suite (with a train) instead of failing here.
	ex.exit(true)
	await runner.process_frame
	var cab_subject_g = vm.current_vehicle()
	var cab_ok_g := false
	if cab_subject_g != null:
		vm.set_mode(ViewMode.CAB, cab_subject_g)
		var cab_guard_g := 0
		while vm.mode != ViewMode.CAB and cab_guard_g < 480:
			await runner.process_frame
			cab_guard_g += 1
		await runner.process_frame
		cab_ok_g = vm.mode == ViewMode.CAB
	if cab_ok_g:
		var cab_fov_g: float = vm.view.camera.fov
		var cab_origin_g: Vector3 = vm.view.camera.global_transform.origin
		check.call(ex.enter(), "Planetarium enters from the cab")
		if not vm._atlas_open():
			vm._atlas_panel.open()
		ex.select_target("planet:saturn", false)
		check.call(ex.open_telescope_for_atlas("planet:saturn") and ex.telescope().detail_active,
			"Atlas Saturn detail opens from the cab round trip")
		ex.handle_go_back()
		check.call(vm._atlas_open() and not ex._telescope_on(),
			"One Back from the atlas detail returns to the sky/atlas (cab trip)")
		ex.exit(true)
		check.call(not ex.active and vm.mode == ViewMode.CAB and not vm._atlas_open()
			and absf(vm.view.camera.fov - cab_fov_g) < 0.05
			and vm.view.camera.global_transform.origin.distance_to(cab_origin_g) < 0.25
			and w._toolbar.visible,
			"Cab round trip restores camera, FOV and HUD")

	# Overview round trip: overview -> Planetarium -> atlas -> toggle -> overview.
	vm.set_mode(ViewMode.LANDSCAPE)
	var prep_guard_g := 0
	while vm.preparing and prep_guard_g < 480:
		await runner.process_frame
		prep_guard_g += 1
	await runner.process_frame
	var ov_fov_g: float = vm.view.camera.fov
	var ov_origin_g: Vector3 = vm.view.camera.global_transform.origin
	check.call(ex.enter(), "Planetarium enters from the overview")
	if not vm._atlas_open():
		vm._atlas_panel.open()
	ex.select_target("planet:saturn", false)
	check.call(ex.open_telescope_for_atlas("planet:saturn") and ex.telescope().detail_active,
		"Atlas Saturn detail opens from the overview round trip")
	ex.update_camera(0.0)
	var tc_ov: Vector2 = ex.telescope().detail_toggle_rect().get_center()
	vm._input(_touch(64, tc_ov, true))
	vm._input(_touch(64, tc_ov, false))
	check.call(ex._telescope_on() and not ex.telescope().detail_active,
		"Toggle touch returns to the true view (overview trip)")
	ex.exit(true)
	check.call(not ex.active and vm.mode == ViewMode.LANDSCAPE and not vm._atlas_open()
		and absf(vm.view.camera.fov - ov_fov_g) < 0.05
		and vm.view.camera.global_transform.origin.distance_to(ov_origin_g) < 0.25
		and w._toolbar.visible,
		"Overview round trip restores camera, FOV and HUD")

	# Restore the fixture the exit checks expect.
	state.set_custom_datetime(2025, 3, 7, 6, 0, 0.0, 60)
	state.latitude_deg = 49.0
	state.longitude_deg = 16.0
	state.planets_enabled = true
	state.style_preset = "storybook"
	w._day_auto = true
	w._weather = "clear"
	w._day_events_key = ""
	w._apply_environment()
	vm.set_mode(ViewMode.LANDSCAPE)
	var prep_guard_r := 0
	while vm.preparing and prep_guard_r < 480:
		await runner.process_frame
		prep_guard_r += 1
	check.call(ex.enter(), "Planetarium re-enters for the exit fixture restore")
	sky = vm.view.astronomical_sky
	sky.snap_to(w.world_state)
	await runner.process_frame
	if not prev_mode.is_empty():
		ex.set_markers_mode(prev_mode)
	guide.refresh(sky, true, true)
	if not vm._atlas_open():
		vm._atlas_panel.open()
