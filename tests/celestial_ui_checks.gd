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
const GraphicsSettings := preload("res://scripts/view3d/graphics_settings.gd")
const SkyExplorer := preload("res://scripts/view3d/sky_explorer.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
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
	check.call(not CelestialMarkers.should_show_marker({"id": "planet:jupiter", "status": "visible"}, "off", "planet:jupiter"),
		"Markers off draws no marker")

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
	# 5 required sizes: 1280x720, 2000x1200, 2400x1080, 4:3 (1024x768), portrait (720x1280).
	var sizes := [
		["1280x720", Vector2(1280, 720), 1.0, 100.0, 1140.0],
		["2000x1200", Vector2(2000, 1200), 1.0, 100.0, 1860.0],
		["2400x1080", Vector2(2400, 1080), 1.0, 100.0, 2260.0],
		["4:3 1024x768", Vector2(1024, 768), 1.0, 100.0, 884.0],
		["portrait 720x1280", Vector2(720, 1280), 1.0, 12.0, 708.0],
	]
	for spec in sizes:
		var lbl: String = spec[0]
		var sz: Vector2 = spec[1]
		var sc: float = spec[2]
		var ll: float = spec[3]
		var rl: float = spec[4]
		var geo := CelestialAtlasPanel.compute_layout(sz, sc, ll, rl, true)
		var card: Rect2 = geo["card_rect"]
		var tsize: float = float(geo["tile_size"])
		var tiles: Dictionary = geo["tile_rects"]
		check.call(tiles.size() == 12, "Atlas layout %s has all 12 tiles" % lbl)
		check.call(tsize >= 48.0 * sc, "Atlas layout %s tile size >= 48 px (got %.1f)" % [lbl, tsize])
		check.call(Rect2(Vector2.ZERO, sz).encloses(card), "Atlas layout %s card stays inside viewport (%s)" % [lbl, str(card)])
		check.call(card.position.x >= ll - 0.5 and card.end.x <= rl + 0.5,
			"Atlas layout %s card stays clear of left/right HUD limits" % lbl)
		if lbl == "2000x1200":
			check.call(card.size.y <= sz.y * 0.30,
				"Atlas height on 2000x1200 <= 30%% of screen height (got %.1f / %.1f)" % [card.size.y, sz.y])


static func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	return ev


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
	# Zenith glide does not spin azimuth.
	ex.az_deg = 123.0
	ex.el_deg = 30.0
	ex.start_glide(func() -> Vector2: return Vector2(270.0, 89.0), 0.5)
	ex.update_camera(0.6)
	check.call(absf(ex.az_deg - 123.0) < 0.01 and absf(ex.el_deg - 89.0) < 0.1,
		"Zenith glide keeps azimuth steady (az=%.1f el=%.1f)" % [ex.az_deg, ex.el_deg])

	# Open atlas via real ViewMode._input tap on left-column atlas button.
	var atlas_btn: Rect2 = ex.atlas_button_rect()
	var markers_btn: Rect2 = ex.markers_button_rect()
	var back_btn: Rect2 = ex._rects.get("back", Rect2())
	check.call(atlas_btn.size.x > 0.0 and markers_btn.size.x > 0.0 and not atlas_btn.intersects(markers_btn) and not markers_btn.intersects(back_btn),
		"Left-column atlas, markers and back buttons do not overlap")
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
	vm._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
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

	# Telescope refusals for Sun, Uranus, Earth.
	check.call(not ex.open_telescope_for_atlas("sun"), "Sun has no telescope path")
	check.call(not ex.open_telescope_for_atlas("planet:uranus"), "Uranus has no telescope path")
	check.call(not ex.open_telescope_for_atlas("earth"), "Earth has no telescope path")
	check.call(ex.atlas_descriptor_by_id("sun").is_empty(), "atlas_descriptor_by_id refuses Sun")

	# Telescope handover for M45 (visible on clear winter night) and Saturn (if up) + FOV/marker restore.
	var prev_fov := ex.fov_deg
	var prev_mode := ex.markers_mode()
	vm._atlas_panel.open()
	var m45_ok: bool = ex.open_telescope_for_atlas("cluster:m45")
	check.call(m45_ok and ex._telescope_on() and not vm._atlas_open(),
		"Telescope opens for Pleiades (cluster:m45) and hides atlas visually")
	if m45_ok:
		check.call(ex.telescope().target_id == "cluster:m45" and absf(ex.telescope().field_deg - 3.0) < 0.05,
			"Telescope targets cluster:m45 at 3.0 deg field")
		ex.handle_go_back()
		check.call(not ex._telescope_on() and vm._atlas_open()
			and absf(ex.fov_deg - prev_fov) < 0.01 and ex.markers_mode() == prev_mode,
			"Back from telescope restores FOV, marker mode and reopens atlas")
	# Finder background task is cancelled cleanly on exit.
	guide.start_finder("planet:saturn", vm.view.astronomical_sky)
	var was_active := guide.finder_active()
	ex.exit(true)
	check.call(not ex.active and not guide.finder_active() and guide.target_id.is_empty()
		and not guide.textures_loaded() and ex.markers_mode() == prev_mode,
		"Exit cancels finder (was=%s), clears target, releases textures, keeps marker pref" % str(was_active))

	# Restore preference.
	state.celestial_markers_mode = prev_markers
	w.persistence_enabled = prev_persist
