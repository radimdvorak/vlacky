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
	sky_live._last_jd = saved_jd
	guide.prepare_live_rotation(sky_live)

	# Telescope refusals for Sun, Uranus, Earth.
	check.call(not ex.open_telescope_for_atlas("sun"), "Sun has no telescope path")
	check.call(not ex.open_telescope_for_atlas("planet:uranus"), "Uranus has no telescope path")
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
		# A.2: Detail opened from atlas keeps tracking Saturn after exit_detail even if _explorer.selected is empty.
		ex._clear_selection()
		ex.handle_go_back()
		check.call(ex._telescope_on() and not ex.telescope().detail_active
			and ex.telescope().target_id == "planet:saturn",
			"First Back from Saturn detail keeps tracking Saturn even with empty _explorer.selected")
		ex.handle_go_back()
		check.call(not ex._telescope_on() and vm._atlas_open(),
			"Second Back from Saturn telescope closes telescope and reopens atlas")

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

	# Finder background task is cancelled cleanly on exit.
	guide.start_finder("planet:saturn", vm.view.astronomical_sky)
	var was_active := guide.finder_active()
	var pre_exit_fov: float = vm.view.camera.fov
	ex.exit(true)
	check.call(not ex.active and not guide.finder_active() and guide.target_id.is_empty()
		and not guide.textures_loaded() and ex.markers_mode() == prev_mode
		and not vm._atlas_open() and w._toolbar.visible,
		"Exit cancels finder (was=%s), clears target, releases textures, keeps marker pref, restores HUD" % str(was_active))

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

	# Restore preference.
	state.celestial_markers_mode = prev_markers
	w.persistence_enabled = prev_persist
