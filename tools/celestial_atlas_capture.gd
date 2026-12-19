extends SceneTree
## Reproducible Celestial Atlas captures (NO --headless: nothing renders there).
## Writes PNGs into %TEMP%\vlacky-celestial-atlas\ by default (or --output=<dir>
## inside %TEMP%). Sets view.model_lod_enabled = true on every shot.
##
##   godot --path . --resolution 2000x1200 \
##     --script res://tools/celestial_atlas_capture.gd -- \
##     [--output=%TEMP%\vlacky-celestial-atlas] [--res=2000x1200|1280x720]

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")

const LAT := 49.0
const LON := 16.0

var out_dir := ""
var world
var res := Vector2i(2000, 1200)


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
	if out_dir.is_empty():
		out_dir = OS.get_environment("TEMP").path_join("vlacky-celestial-atlas")
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.size = res

	world = Main.new()
	world.persistence_enabled = false
	root.add_child(world)
	await _frames(4)
	var vm: ViewMode = world.view_mode
	if vm == null:
		vm = world.get_node_or_null("ViewMode")
	world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _frames(6)
	for _i in 120:
		if not world.view_mode.preparing:
			break
		await process_frame
	vm = world.view_mode
	if vm.view != null:
		vm.view.model_lod_enabled = true

	var st = world.sky_state
	st.sky_mode = "astronomical"
	st.latitude_deg = LAT
	st.longitude_deg = LON
	st.time_mode = "custom"
	st.time.custom_offset_explicit = true
	# Nov 15, 2025 20:00 CET: Saturn is high in the southern sky (visible!).
	st.set_custom_datetime(2025, 11, 15, 20, 0, 0.0, 60)
	world._day_auto = true
	world.world_state.set_day_phase("night")
	world._weather = "clear"
	world._day_events_key = ""
	world._apply_environment()
	vm.view.astronomical_sky.snap_to(world.world_state)
	await _frames(8)

	var ex = vm._explorer
	ex.enter()
	await _frames(4)

	var prefix := "%dx%d_" % [res.x, res.y]

	# 1. Markers off (atlas closed, calm sky).
	ex.set_markers_mode("off")
	ex.select_target("planet:saturn", true)
	ex.update_camera(1.2)
	vm.view.astronomical_sky.snap_to(world.world_state)
	await _frames(4)
	await _save(prefix + "markers_off.png")

	# 2. Markers symbols (Saturn visible in centre).
	ex.set_markers_mode("symbols")
	ex.update_camera(0.4)
	await _frames(4)
	await _save(prefix + "markers_symbols.png")

	# 3. Markers names + compass with target.
	ex.set_markers_mode("names")
	ex.update_camera(0.4)
	await _frames(4)
	await _save(prefix + "markers_names.png")

	# 4. Atlas open with Saturn selected (visible, active telescope button).
	vm._atlas_panel.open()
	ex.select_target("planet:saturn", true)
	ex.update_camera(1.2)
	vm._atlas_panel._sync_layout()
	vm._atlas_panel.queue_redraw()
	await _frames(5)
	await _save(prefix + "atlas_saturn.png")

	# 5. Atlas open with Sun selected (below horizon in Nov 20:00 -> safety warning + below badge).
	ex.select_target("sun", true)
	ex.update_camera(1.2)
	vm._atlas_panel._sync_layout()
	vm._atlas_panel.queue_redraw()
	await _frames(5)
	await _save(prefix + "atlas_sun_below.png")

	# 6. Sunset Sun above horizon (+3 deg, auto twilight phase) with atlas open.
	st.set_custom_datetime(2026, 7, 15, 20, 35, 0.0, 120)
	world._day_auto = true
	world._day_events_key = ""
	world._apply_environment()
	vm.view.astronomical_sky.snap_to(world.world_state)
	ex.select_target("sun", true)
	ex.update_camera(1.2)
	vm._atlas_panel._sync_layout()
	vm._atlas_panel.queue_redraw()
	await _frames(5)
	await _save(prefix + "atlas_sun_up.png")

	ex.exit(true)
	print("Captures written to %s" % out_dir)
	quit(0)


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _save(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out_dir.path_join(filename)
	img.save_png(path)
	print("  saved %s (%dx%d)" % [path, img.get_width(), img.get_height()])
