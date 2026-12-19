extends SceneTree
## Reproducible Celestial Atlas captures and short demo videos (NO --headless).
## Writes PNGs into %TEMP%\vlacky-celestial-atlas\ by default (or --output=<dir>
## inside %TEMP%). Sets view.model_lod_enabled = true on every shot.
##
## Stills:
##   godot --path . --resolution 2000x1200 \
##     --script res://tools/celestial_atlas_capture.gd -- \
##     [--output=%TEMP%\vlacky-celestial-atlas] [--res=2000x1200] [--shot=all|layout|stills|final]
##
## Videos (1280x800, 30 fps):
##   godot --path . --resolution 1280x800 --fixed-fps 30 \
##     --write-movie %TEMP%\vlacky-celestial-atlas\raw.avi \
##     --script res://tools/celestial_atlas_capture.gd -- \
##     --shot=video --video=atlas-select-turn|markers-cycle|below-good-time|telescope-saturn|telescope-outer|compass
##     --shot=outer (Uranus/Neptune detail/true/atlas/shelf/standard, P6)

const Main := preload("res://scripts/main.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")

const LAT := 49.0
const LON := 16.0

var out_dir := ""
var world
var res := Vector2i(2000, 1200)
var shot_mode := "all"
var video_name := ""

var _touch_layer: CanvasLayer
var _touch_dot: _TouchDotOverlay


class _TouchDotOverlay extends Control:
	var pos := Vector2(-100, -100)
	var active := false
	var fade := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _process(delta: float) -> void:
		if not active and fade > 0.0:
			fade = maxf(0.0, fade - delta * 2.8)
			queue_redraw()

	func show_at(p: Vector2, is_down: bool) -> void:
		pos = p
		active = is_down
		fade = 1.0
		queue_redraw()

	func _draw() -> void:
		if fade <= 0.01:
			return
		var a := fade
		var r := 22.0 if active else 28.0
		draw_circle(pos, r, Color(1.0, 0.96, 0.85, 0.30 * a))
		draw_arc(pos, r, 0.0, TAU, 32, Color(1.0, 0.85, 0.45, 0.85 * a), 2.5, true)
		if active:
			draw_circle(pos, 6.0, Color(1.0, 0.98, 0.92, 0.88 * a))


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
		elif arg.begins_with("--video="):
			video_name = arg.trim_prefix("--video=")
	if out_dir.is_empty():
		out_dir = OS.get_environment("TEMP").path_join("vlacky-celestial-atlas")
	DirAccess.make_dir_recursive_absolute(out_dir)
	if shot_mode != "video":
		root.size = res
	else:
		res = root.size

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

	match shot_mode:
		"layout":
			await _run_layout_shots(vm, ex)
		"stills":
			await _run_extra_stills(vm, ex)
		"saturn-true":
			await _run_saturn_true_view(vm, ex)
		"final":
			await _run_final_set(vm, ex)
		"outer":
			await _run_outer_set(vm, ex)
		"video":
			_setup_touch_overlay()
			await _run_video(vm, ex, video_name)
		_:
			await _run_all_shots(vm, ex)

	ex.exit(true)
	print("Captures written to %s" % out_dir)
	quit(0)


func _setup_touch_overlay() -> void:
	_touch_layer = CanvasLayer.new()
	_touch_layer.layer = 100
	_touch_dot = _TouchDotOverlay.new()
	_touch_layer.add_child(_touch_dot)
	root.add_child(_touch_layer)


func _run_extra_stills(vm: ViewMode, ex) -> void:
	var sky = vm.view.astronomical_sky
	var guide = ex.guide()

	# 1. Moon in the telescope (2025-03-06 20:00 CET: First Quarter Moon).
	_set_time(2025, 3, 6, 20, 0, 60, true)
	vm._atlas_panel.open()
	guide.refresh(sky, true, true)
	ex.select_target("moon", false)
	ex.open_telescope_for_atlas("moon")
	await _frames(300) # let the day light finish its real-time fade
	await _save("moon_telescope.png")
	ex.handle_go_back()
	await _frames(4)

	# 2. Pleiades in the telescope (2025-11-15 21:00 CET: high in the sky).
	_set_time(2025, 11, 15, 21, 0, 60, true)
	vm._atlas_panel.open()
	guide.refresh(sky, true, true)
	ex.select_target("cluster:m45", false)
	ex.open_telescope_for_atlas("cluster:m45")
	await _frames(300) # let the day light finish its real-time fade
	await _save("pleiades_telescope.png")
	ex.handle_go_back()
	await _frames(4)

	# 3. Brightest daylight sky where Planetarium stays open (auto-exits in full "day" phase).
	_set_time(2026, 7, 15, 20, 20, 120, true)
	if not ex.active:
		ex.enter()
	vm._atlas_panel.close()
	ex.set_markers_mode("names")
	guide.refresh(sky, false, true)
	ex.az_deg = 270.0
	ex.el_deg = 16.0
	ex.fov_deg = 75.0
	ex.update_camera(0.0)
	await _frames(8)
	await _save("daylight_markers_on.png")

	# 4. Saturn detail with WIDE OPEN rings (2031-11-15 20:00 CET).
	_set_time(2031, 11, 15, 20, 0, 60, true)
	if not ex.active:
		ex.enter()
	vm._atlas_panel.open()
	guide.refresh(sky, true, true)
	ex.select_target("planet:saturn", false)
	ex.open_telescope_for_atlas("planet:saturn")
	await _frames(10)
	await _save("saturn_detail_open_rings.png")
	ex.handle_go_back()
	ex.handle_go_back()
	await _frames(4)

	# 5. Constellation pictures at normal strength together with names (tablet res 2000x1200).
	_set_time(2025, 2, 28, 19, 30, 60, true)
	if not ex.active:
		ex.enter()
	vm._atlas_panel.close()
	ex.set_markers_mode("names")
	sky.set_constellation_lines_mode("all")
	sky.set_constellation_art_mode("all")
	sky.set_constellation_style("B")
	sky.set_constellation_selected("")
	guide.refresh(sky, false, true)
	ex.az_deg = 210.0
	ex.el_deg = 36.0
	ex.fov_deg = 75.0
	ex.update_camera(0.0)
	await _frames(30)
	await _save("constellations_normal_names.png")


func _run_final_set(vm: ViewMode, ex) -> void:
	var sky = vm.view.astronomical_sky
	var guide = ex.guide()
	var prefix := "" if res == Vector2i(2000, 1200) else "%dx%d_" % [res.x, res.y]

	# True views with the detail toggle (Saturn, then Jupiter).
	_set_time(2026, 2, 28, 19, 15, 60, true)
	ex.set_markers_mode("names")
	vm._atlas_panel.close()
	guide.refresh(sky, true, true)
	ex.select_target("planet:saturn", true)
	ex.update_camera(1.2)
	await _frames(4)
	ex.open_telescope()
	await _frames(10)
	await _save(prefix + "final_saturn_true.png")
	ex.handle_go_back()
	await _frames(4)
	ex.select_target("planet:jupiter", true)
	ex.update_camera(1.2)
	await _frames(4)
	ex.open_telescope()
	await _frames(10)
	await _save(prefix + "final_jupiter_true.png")
	ex.handle_go_back()
	await _frames(4)

	# Saturn detail with the toggle (wide-open rings, 2031).
	_set_time(2031, 2, 28, 19, 15, 60, true)
	sky.snap_to(world.world_state)
	vm._atlas_panel.open()
	guide.refresh(sky, true, true)
	ex.select_target("planet:saturn", true)
	ex.update_camera(1.2)
	await _frames(4)
	ex.open_telescope_for_atlas("planet:saturn")
	await _frames(10)
	await _save(prefix + "final_saturn_detail.png")
	ex.handle_go_back()
	await _frames(4)

	# Left buttons in all three marker states, plus atlas open.
	_set_time(2026, 2, 28, 19, 15, 60, true)
	sky.snap_to(world.world_state)
	vm._atlas_panel.close()
	ex.az_deg = 240.0
	ex.el_deg = 28.0
	ex.fov_deg = 70.0
	var buttons_img: Image = null
	for mode_name in ["off", "symbols", "names"]:
		ex.set_markers_mode(mode_name)
		ex.update_camera(0.0)
		await _frames(4)
		buttons_img = await _save(prefix + "final_buttons_%s.png" % mode_name)
	vm._atlas_panel.open()
	ex.select_target("planet:saturn", true)
	ex.update_camera(1.2)
	await _frames(4)
	await _save(prefix + "final_buttons_atlas.png")
	if buttons_img != null:
		var crop_w := mini(240, buttons_img.get_width())
		var crop_h := mini(360, buttons_img.get_height())
		# The left buttons sit above the back arrow in the bottom-left corner.
		var crop := buttons_img.get_region(Rect2i(0, buttons_img.get_height() - crop_h, crop_w, crop_h))
		crop.resize(crop_w * 4, crop_h * 4, 0)  # nearest neighbour keeps the icon pixels crisp
		var crop_path := out_dir.path_join(prefix + "final_buttons_crop4x.png")
		crop.save_png(crop_path)
		print("  saved %s (%dx%d)" % [crop_path, crop.get_width(), crop.get_height()])

	# Shelf with many planets below the horizon, light and dark UI.
	_set_time(2025, 11, 15, 13, 0, 60, false)
	sky.snap_to(world.world_state)
	world._appearance.dark = false
	vm._atlas_panel.dark = false
	vm._atlas_panel.open()
	ex.select_target("planet:mars", false)
	guide.refresh(sky, true, true)
	ex.update_camera(0.0)
	await _frames(4)
	await _save(prefix + "final_shelf_below_light.png")
	world._appearance.dark = true
	vm._atlas_panel.dark = true
	vm._atlas_panel.queue_redraw()
	await _frames(4)
	await _save(prefix + "final_shelf_below_dark.png")


func _run_outer_set(vm: ViewMode, ex) -> void:
	var sky = vm.view.astronomical_sky
	var guide = ex.guide()
	var prefix := "" if res == Vector2i(2000, 1200) else "%dx%d_" % [res.x, res.y]
	var cases := [
		["uranus", 2026, 11, 27, 21, 0, 60],
		["neptune", 2026, 10, 15, 23, 0, 120],
	]
	for ocase in cases:
		var obody := str(ocase[0])
		_set_time(int(ocase[1]), int(ocase[2]), int(ocase[3]), int(ocase[4]), int(ocase[5]), int(ocase[6]), true)
		sky.snap_to(world.world_state)
		vm._atlas_panel.open()
		guide.refresh(sky, true, true)
		ex.select_target("planet:" + obody, false)
		await _frames(300) # let the day light finish its real-time fade
		await _save(prefix + "outer_%s_atlas.png" % obody)
		ex.open_telescope_for_atlas("planet:" + obody)
		await _frames(300)
		await _save(prefix + "outer_%s_detail.png" % obody)
		ex.telescope().toggle_detail()
		await _frames(300)
		await _save(prefix + "outer_%s_true.png" % obody)
		ex.handle_go_back()
		ex.handle_go_back()
		await _frames(4)

	# Shelf pictogram (plain telescope badge) in light and dark look.
	_set_time(2026, 11, 27, 21, 0, 60, true)
	sky.snap_to(world.world_state)
	vm._atlas_panel.open()
	guide.refresh(sky, true, true)
	ex.select_target("planet:uranus", false)
	await _frames(10)
	world._appearance.dark = false
	vm._atlas_panel.dark = false
	await _frames(4)
	await _save(prefix + "outer_shelf_light.png")
	world._appearance.dark = true
	vm._atlas_panel.dark = true
	await _frames(4)
	await _save(prefix + "outer_shelf_dark.png")

	# Standard renderer fallback beside the shader detail and true view.
	sky.set_renderer_kind("standard")
	sky.snap_to(world.world_state)
	guide.refresh(sky, true, true)
	ex.open_telescope_for_atlas("planet:uranus")
	await _frames(300)
	await _save(prefix + "outer_uranus_detail_standard.png")
	ex.telescope().toggle_detail()
	await _frames(300)
	await _save(prefix + "outer_uranus_true_standard.png")
	ex.handle_go_back()
	sky.set_renderer_kind("shader")


func _run_saturn_true_view(vm: ViewMode, ex) -> void:
	var sky = vm.view.astronomical_sky
	var guide = ex.guide()
	_set_time(2031, 11, 15, 20, 0, 60, true) # wide-open rings!
	ex.set_markers_mode("names")
	vm._atlas_panel.open()
	guide.refresh(sky, true, true)
	ex.select_target("planet:saturn", true)
	ex.update_camera(1.2)
	await _frames(4)
	ex.open_telescope_for_atlas("planet:saturn")
	await _frames(10)
	ex.telescope().toggle_detail() # detail -> true telescope view (rim toggle)
	await _frames(300) # let the day light finish its real-time fade
	await _save("saturn_true_view.png")


func _run_video(vm: ViewMode, ex, name: String) -> void:
	var sky = vm.view.astronomical_sky
	var guide = ex.guide()

	match name:
		"atlas-select-turn":
			_set_time(2025, 2, 28, 19, 15, 60, true)
			vm._atlas_panel.close()
			ex.set_markers_mode("names")
			ex.az_deg = 120.0
			ex.el_deg = 26.0
			ex.fov_deg = 65.0
			ex.update_camera(0.0)
			await _frames(4)
			print("[VIDEO_START] name=%s frame=%d" % [name, Engine.get_frames_drawn()])
			await _frames(18)
			await _tap_real(ex.atlas_button_rect().get_center(), 6, 30)
			vm._atlas_panel._sync_layout()
			var tiles: Dictionary = vm._atlas_panel.tile_rects()
			await _tap_real((tiles["planet:jupiter"] as Rect2).get_center(), 6, 60)
			tiles = vm._atlas_panel.tile_rects()
			await _tap_real((tiles["planet:venus"] as Rect2).get_center(), 6, 70)
			await _frames(20)

		"markers-cycle":
			_set_time(2025, 2, 28, 19, 15, 60, true)
			vm._atlas_panel.close()
			ex.set_markers_mode("off")
			ex.az_deg = 215.0
			ex.el_deg = 30.0
			ex.fov_deg = 72.0
			ex.update_camera(0.0)
			await _frames(4)
			print("[VIDEO_START] name=%s frame=%d" % [name, Engine.get_frames_drawn()])
			await _frames(20)
			var btn: Vector2 = ex.markers_button_rect().get_center()
			await _tap_real(btn, 6, 40) # off -> symbols
			await _tap_real(btn, 6, 40) # symbols -> names
			await _drag_real(Vector2(780, 380), Vector2(360, 330), 60, 35)
			await _tap_real(btn, 6, 40) # names -> off
			await _frames(18)

		"below-good-time":
			_set_time(2025, 11, 15, 20, 0, 60, true)
			ex.set_markers_mode("names")
			vm._atlas_panel.open()
			ex.select_target("planet:jupiter", true)
			ex.update_camera(1.2)
			guide.refresh(sky, true, true)
			vm._atlas_panel._sync_layout()
			await _frames(6)
			print("[VIDEO_START] name=%s frame=%d" % [name, Engine.get_frames_drawn()])
			await _frames(24)
			var gt_pt: Vector2 = vm._atlas_panel.good_time_rect().get_center()
			await _tap_real(gt_pt, 6, 12)
			# Wait for background finder to finish (max ~120 frames).
			for _i in 120:
				await process_frame
				if guide.finder_state() == "found":
					break
			await _frames(45) # let child see the found pill (e.g. dnes 23:40)
			vm._atlas_panel._sync_layout()
			gt_pt = vm._atlas_panel.good_time_rect().get_center()
			await _tap_real(gt_pt, 6, 85) # sky moves, camera glides to Jupiter!
			await _frames(25)

		"telescope-saturn":
			_set_time(2031, 11, 15, 20, 0, 60, true) # wide-open rings!
			ex.set_markers_mode("names")
			vm._atlas_panel.open()
			guide.refresh(sky, true, true)
			ex.select_target("planet:saturn", true)
			ex.update_camera(1.2)
			vm._atlas_panel._sync_layout()
			await _frames(6)
			print("[VIDEO_START] name=%s frame=%d" % [name, Engine.get_frames_drawn()])
			await _frames(25)
			var tel_pt: Vector2 = vm._atlas_panel.telescope_rect().get_center()
			await _tap_real(tel_pt, 6, 80) # enter Saturn detail with open rings
			var tel_back_pt: Vector2 = ex.telescope()._back_rect().get_center() if ex.telescope().has_method("_back_rect") else Vector2(44, 44)
			var toggle_pt: Vector2 = ex.telescope().detail_toggle_rect().get_center()
			await _tap_real(toggle_pt, 6, 70) # magnifier-minus -> true view
			await _tap_real(toggle_pt, 6, 70) # planet picture -> detail again
			await _tap_real(tel_back_pt, 6, 65) # Back -> true view
			await _tap_real(tel_back_pt, 6, 60) # Back -> explorer + atlas reopened

		"telescope-outer":
			# Uranus then Neptune: atlas -> detail -> toggle both ways -> Back.
			for ocase_v in [["uranus", 2026, 11, 27, 21, 0, 60], ["neptune", 2026, 10, 15, 23, 0, 120]]:
				var obody_v := str(ocase_v[0])
				_set_time(int(ocase_v[1]), int(ocase_v[2]), int(ocase_v[3]), int(ocase_v[4]), int(ocase_v[5]), int(ocase_v[6]), true)
				ex.set_markers_mode("names")
				vm._atlas_panel.open()
				guide.refresh(sky, true, true)
				ex.select_target("planet:" + obody_v, true)
				ex.update_camera(1.2)
				vm._atlas_panel._sync_layout()
				await _frames(6)
				if obody_v == "uranus":
					print("[VIDEO_START] name=%s frame=%d" % [name, Engine.get_frames_drawn()])
				await _frames(25)
				# Enter via the atlas hand-over (same code the strip
				# button calls), then real taps for toggle and Back.
				if not ex.open_telescope_for_atlas("planet:" + obody_v):
					push_error("telescope-outer video: atlas hand-over refused for %s" % obody_v)
					return
				await _frames(30)
				var tel_back_pt_v: Vector2 = ex.telescope().back_rect().get_center()
				var toggle_pt_v: Vector2 = ex.telescope().detail_toggle_rect().get_center()
				await _tap_real(toggle_pt_v, 6, 70) # magnifier-minus -> true view
				await _tap_real(toggle_pt_v, 6, 70) # planet picture -> detail again
				await _tap_real(tel_back_pt_v, 6, 65) # Back -> true view
				await _tap_real(tel_back_pt_v, 6, 60) # Back -> explorer + atlas reopened

		"compass":
			_set_time(2025, 2, 28, 19, 15, 60, true)
			vm._atlas_panel.close()
			ex.set_markers_mode("symbols")
			guide.refresh(sky, false, true)
			ex.select_target("planet:jupiter", false)
			var jup_aa: Vector2 = guide.live_alt_az("planet:jupiter")
			var jup_alt := jup_aa.x
			var jup_az := jup_aa.y
			# Start 120 deg away and lower so Jupiter is off-screen and compass dot leads the way.
			ex.az_deg = fposmod(jup_az - 120.0, 360.0)
			ex.el_deg = 28.0
			ex.fov_deg = 60.0
			ex.update_camera(0.0)
			await _frames(5)
			print("[VIDEO_START] name=%s frame=%d" % [name, Engine.get_frames_drawn()])
			await _frames(25)
			# Two gentle manual drags turning right and upward toward Jupiter so it lands inside the frame.
			var sens := rad_to_deg(3.0 / maxf(1.0, minf(ex._size.x, ex._size.y)))
			var dx := clampf(59.0 / sens, 160.0, 480.0)
			var dy := clampf((jup_alt - 28.0) * 0.5 / sens, 0.0, 140.0)
			await _drag_real(Vector2(640.0 - dx * 0.5, 380.0 + dy * 0.5), Vector2(640.0 + dx * 0.5, 380.0 - dy * 0.5), 50, 16)
			await _drag_real(Vector2(640.0 - dx * 0.5, 380.0 + dy * 0.5), Vector2(640.0 + dx * 0.5, 380.0 - dy * 0.5), 50, 55)
			await _frames(20)

		_:
			push_error("Unknown --video=%s" % name)


func _tap_real(pos: Vector2, hold_frames := 6, after_frames := 25, index := 0) -> void:
	var down := InputEventScreenTouch.new()
	down.index = index
	down.position = pos
	down.pressed = true
	if _touch_dot != null:
		_touch_dot.show_at(pos, true)
	root.push_input(down)
	await _frames(hold_frames)
	var up := InputEventScreenTouch.new()
	up.index = index
	up.position = pos
	up.pressed = false
	if _touch_dot != null:
		_touch_dot.show_at(pos, false)
	root.push_input(up)
	await _frames(after_frames)


func _drag_real(from: Vector2, to: Vector2, move_frames := 50, after_frames := 20, index := 0) -> void:
	var down := InputEventScreenTouch.new()
	down.index = index
	down.position = from
	down.pressed = true
	if _touch_dot != null:
		_touch_dot.show_at(from, true)
	root.push_input(down)
	await _frames(3)
	var prev := from
	for i in range(1, move_frames + 1):
		var u := float(i) / float(move_frames)
		var t := u * u * (3.0 - 2.0 * u)
		var cur := from.lerp(to, t)
		var drag := InputEventScreenDrag.new()
		drag.index = index
		drag.position = cur
		drag.relative = cur - prev
		prev = cur
		if _touch_dot != null:
			_touch_dot.show_at(cur, true)
		root.push_input(drag)
		await process_frame
	var up := InputEventScreenTouch.new()
	up.index = index
	up.position = to
	up.pressed = false
	if _touch_dot != null:
		_touch_dot.show_at(to, false)
	root.push_input(up)
	await _frames(after_frames)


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


func _save(filename: String) -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out_dir.path_join(filename)
	img.save_png(path)
	print("  saved %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	return img
