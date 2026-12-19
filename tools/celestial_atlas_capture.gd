extends SceneTree
## Reproducible Celestial Atlas captures (NO --headless: nothing renders there).
## Writes PNGs into %TEMP%\vlacky-celestial-atlas\ by default (or --output=<dir>
## inside %TEMP%). Sets view.model_lod_enabled = true on every shot.
##
##   godot --path . --resolution 2000x1200 \
##     --script res://tools/celestial_atlas_capture.gd -- \
##     [--output=%TEMP%\vlacky-celestial-atlas] [--res=2000x1200] [--shot=all|layout]

const Main := preload("res://scripts/main.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")

const LAT := 49.0
const LON := 16.0

var out_dir := ""
var world
var res := Vector2i(2000, 1200)
var shot_mode := "all"


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_dir = arg.trim_prefix("--output=")
		elif arg.begins_with("--res="):
			var parts := arg.trim_prefix("--res=").split("x")
			if parts.size() == 2:
				res = Vector2i(parts[0].to_int(), parts[1].to_int())
		elif arg.begins_with("--shot="):
			shot_mode = arg.trim_prefix("--shot=")
	if out_dir.is_empty():
		out_dir = OS.get_environment("TEMP").path_join("vlacky-celestial-atlas")
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.size = res

	world = Main.new()
	world.persistence_enabled = false
	root.add_child(world)
	await _frames(4)
	world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _frames(6)
	for _i in 120:
		if not world.view_mode.preparing:
			break
		await process_frame
	var vm: ViewMode = world.view_mode
	if vm.view != null:
		vm.view.model_lod_enabled = true

	var st = world.sky_state
	st.sky_mode = "astronomical"
	st.latitude_deg = LAT
	st.longitude_deg = LON
	st.time_mode = "custom"
	st.time.custom_offset_explicit = true
	world._weather = "clear"

	var ex = vm._explorer
	_set_time(2025, 2, 28, 19, 15, 60, true)
	ex.enter()
	await _frames(4)

	if shot_mode == "layout":
		await _run_layout_shots(vm, ex)
	else:
		await _run_all_shots(vm, ex)

	ex.exit(true)
	print("Captures written to %s" % out_dir)
	quit(0)


func _run_layout_shots(vm: ViewMode, ex) -> void:
	var prefix := "%dx%d_" % [res.x, res.y]
	_set_time(2025, 11, 15, 20, 0, 60, true)
	ex.set_markers_mode("names")
	vm._atlas_panel.open()
	ex.select_target("planet:saturn", true)
	ex.update_camera(1.2)
	vm._atlas_panel._sync_layout()
	vm._atlas_panel.queue_redraw()
	await _frames(5)
	await _save(prefix + "atlas_saturn.png")

	if res.x < 1400:
		_set_time(2026, 7, 15, 20, 35, 120, true)
		ex.select_target("sun", true)
		ex.update_camera(1.2)
		vm._atlas_panel._sync_layout()
		vm._atlas_panel.queue_redraw()
		await _frames(5)
		await _save(prefix + "atlas_two_row_sun.png" if res.x < 900 else prefix + "atlas_sun_up.png")


func _run_all_shots(vm: ViewMode, ex) -> void:
	var sky = vm.view.astronomical_sky
	var guide = ex.guide()

	# Parade evening: 2025-02-28 19:15 CET (Venus, thin Moon, Jupiter, Mars).
	_set_time(2025, 2, 28, 19, 15, 60, true)
	ex.set_markers_mode("off")
	guide.refresh(sky, false, true)
	ex.az_deg = 240.0
	ex.el_deg = 28.0
	ex.fov_deg = 70.0
	ex.update_camera(0.0)
	await _frames(4)
	await _save("parade_markers_off.png")

	ex.set_markers_mode("symbols")
	ex.az_deg = 235.0
	ex.el_deg = 30.0
	ex.fov_deg = 75.0
	ex.update_camera(0.2)
	await _frames(4)
	await _save("parade_markers_symbols.png")

	ex.set_markers_mode("names")
	ex.update_camera(0.2)
	await _frames(4)
	await _save("parade_markers_names.png")

	# Constellations (lines + pictures) together with names.
	sky.set_constellation_lines_mode("all")
	sky.set_constellation_art_mode("all")
	sky.set_constellation_style("C")
	sky.set_constellation_selected("Ori")
	ex.az_deg = 200.0
	ex.el_deg = 42.0
	ex.fov_deg = 72.0
	ex.update_camera(0.2)
	await _frames(15)
	await _save("parade_constellations_names.png")
	sky.set_constellation_art_mode("selected")
	sky.set_constellation_selected("")
	sky.set_constellation_style("B")

	# Conjunction: 2025-08-12 04:00 CEST (before dawn, Venus + Jupiter close pair).
	_set_time(2025, 8, 12, 4, 0, 120, true)
	ex.set_markers_mode("names")
	guide.refresh(sky, false, true)
	ex.select_target("planet:venus", true)
	ex.fov_deg = 50.0
	ex.update_camera(1.2)
	await _frames(5)
	await _save("conjunction_2025_08_12_names.png")

	# Light UI appearance + evening twilight (2025-02-28 18:10 CET).
	_set_time(2025, 2, 28, 18, 10, 60, true)
	var prev_dark: bool = world._appearance.dark
	world._appearance.dark = false
	vm._atlas_panel.dark = false
	vm._atlas_panel.open()
	ex.set_markers_mode("names")
	ex.select_target("planet:venus", true)
	ex.fov_deg = 60.0
	ex.update_camera(1.2)
	vm._atlas_panel._sync_layout()
	vm._atlas_panel.queue_redraw()
	await _frames(5)
	await _save("atlas_light_twilight.png")
	world._appearance.dark = prev_dark
	vm._atlas_panel.dark = prev_dark

	# Jupiter detail from atlas (2025-02-28 19:30 CET).
	_set_time(2025, 2, 28, 19, 30, 60, true)
	guide.refresh(sky, true, true)
	ex.select_target("planet:jupiter", false)
	ex.open_telescope_for_atlas("planet:jupiter")
	await _frames(6)
	await _save("atlas_jupiter_detail.png")
	ex.handle_go_back()
	ex.handle_go_back()
	await _frames(3)

	# Nov 15, 2025 20:00 CET: Saturn visible, Uranus up (muted grey crossed telescope), Mars below.
	_set_time(2025, 11, 15, 20, 0, 60, true)
	vm._atlas_panel.open()
	ex.set_markers_mode("off")
	ex.select_target("planet:saturn", true)
	ex.fov_deg = 55.0
	ex.update_camera(1.2)
	vm._atlas_panel._sync_layout()
	vm._atlas_panel.queue_redraw()
	await _frames(5)
	await _save("atlas_markers_off_target_ring.png")

	ex.set_markers_mode("names")
	ex.select_target("planet:uranus", true)
	ex.update_camera(1.2)
	vm._atlas_panel._sync_layout()
	vm._atlas_panel.queue_redraw()
	await _frames(5)
	await _save("atlas_uranus_selected.png")

	# Below-horizon object (Jupiter on Nov 15 20:00 CET) with Good Time finder result card shown.
	ex.select_target("planet:jupiter", true)
	ex.update_camera(1.2)
	guide.refresh(sky, true, true)
	guide.start_finder("planet:jupiter", sky)
	var deadline := Time.get_ticks_msec() + 15000
	while guide.finder_active() and Time.get_ticks_msec() < deadline:
		guide.pump_finder()
		OS.delay_msec(10)
	guide.pump_finder()
	vm._atlas_panel._sync_layout()
	vm._atlas_panel.queue_redraw()
	await _frames(5)
	await _save("atlas_below_good_time.png")

	# Saturn detail from atlas (2025-11-15 20:00 CET).
	ex.select_target("planet:saturn", false)
	ex.open_telescope_for_atlas("planet:saturn")
	await _frames(6)
	await _save("atlas_saturn_detail.png")
	ex.handle_go_back()
	ex.handle_go_back()
	await _frames(3)

	# Sun above horizon (2026-07-15 20:35 CEST) with warning text and markers off (target ring only).
	_set_time(2026, 7, 15, 20, 35, 120, true)
	ex.set_markers_mode("off")
	vm._atlas_panel.open()
	ex.select_target("sun", true)
	ex.fov_deg = 55.0
	ex.update_camera(1.2)
	vm._atlas_panel._sync_layout()
	vm._atlas_panel.queue_redraw()
	await _frames(5)
	await _save("atlas_sun_up.png")


func _set_time(y: int, mo: int, d: int, h: int, mi: int, off_min: int, auto_day: bool) -> void:
	var st = world.sky_state
	st.set_custom_datetime(y, mo, d, h, mi, 0.0, off_min)
	world._day_auto = auto_day
	if not auto_day:
		world.world_state.set_day_phase("night")
	world._day_events_key = ""
	world._apply_environment()
	world.view_mode.view.astronomical_sky.snap_to(world.world_state)


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _save(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out_dir.path_join(filename)
	img.save_png(path)
	print("  saved %s (%dx%d)" % [path, img.get_width(), img.get_height()])
