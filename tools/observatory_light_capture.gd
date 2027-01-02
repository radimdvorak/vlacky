extends SceneTree
## Prototype capture for observatory occupancy sign variants.
## Renders each variant in 2D and 3D near (model_lod_enabled = true) with
## nobody inside vs 3 inside, day vs night, plus a 3D far (> 32 m) comparison.
##   LIBGL_ALWAYS_SOFTWARE=1 LD_LIBRARY_PATH=... xvfb-run -a $GODOT_CONSOLE \
##     --path . --script res://tools/observatory_light_capture.gd -- --out=/tmp/vlacky-observatory-light
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Observatory := preload("res://scripts/observatory.gd")
const ObservatoryArt := preload("res://scripts/observatory_art.gd")
const Cargo := preload("res://scripts/cargo.gd")

const TILE := Vector2i(360, 360)
const VARIANTS := [
	{"id": "door_window", "title": "Variant 1: door_window — Round door window + figure silhouette + step glow (1-2 draws, 18-20 tris)"},
	{"id": "dome_band", "title": "Variant 2: dome_band — 360° warm glowing band under dome cornice (0-1 draws, 48 tris)"},
	{"id": "visitor_pips", "title": "Variant 3: visitor_pips — 6 visitor indicator pips on dome base ring (1 draw, 120 tris)"},
]

var _out := "/tmp/vlacky-observatory-light"
var _world
var _tower: Node2D
var _dummies: Array = []
var _viewport_3d: SubViewport
var _view
var _display: TextureRect


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.trim_prefix(name + "=")
	return fallback


func _run() -> void:
	_out = _arg("--out", _out)
	if DisplayServer.get_name() == "headless":
		push_error("observatory_light_capture.gd requires a real window (no --headless).")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1280, 720)

	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_world._traffic.set_process(false)
	_world._soundscape.set_enabled(false)
	_world._toolbar.hide()
	_world._set_appearance("light")
	_world._set_season("summer")
	_world._set_weather("clear")
	_world._set_christmas(false)
	_world._set_day_phase("day")

	_tower = Observatory.new()
	_tower.world = _world
	_tower.position = Vector2(640, 400)
	_world.add_child(_tower)
	_world._features.append(_tower)
	_tower.refresh()

	# Prepare 3 hidden visitor dummies matching real TowerGazing residents.
	for i in 3:
		var d := Cargo.new()
		d.character_kind = "person"
		d.play_slot = Cargo.TOWER
		d.visible = false
		_dummies.append(d)

	# Frame the 2D tower nicely in the center of the window so we can crop TILE.
	_world._camera.anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	_world._camera.zoom = Vector2(2.6, 2.6)
	_world._camera.position = _tower.position + Vector2(0, -14)
	_world._camera.force_update_scroll()
	await _settle(4)

	# Capture 2D tiles first while the 2D scene is unobstructed.
	var tiles_2d := {}
	for v in VARIANTS:
		var vid: String = v.id
		ObservatoryArt.occupancy_variant = vid
		for inside in [0, 3]:
			_set_inside(inside)
			for phase in ["day", "night"]:
				_world._set_day_phase(phase)
				_tower.refresh()
				await _settle(3)
				var img: Image = _crop_center(root.get_texture().get_image(), TILE)
				tiles_2d["%s_%d_%s" % [vid, inside, phase]] = img

	# Set up 3D SubViewport with real game LOD enabled.
	_viewport_3d = SubViewport.new()
	_viewport_3d.size = TILE
	_viewport_3d.msaa_3d = Viewport.MSAA_2X
	_viewport_3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_3d.own_world_3d = true
	root.add_child(_viewport_3d)
	_display = TextureRect.new()
	_display.texture = _viewport_3d.get_texture()
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(_display)
	_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport_3d.add_child(_view)
	await process_frame

	var target: Vector3 = _view.point(_tower.transform * ObservatoryArt.GROUND_CENTER, 0.65)
	var near_cam: Vector3 = target + Vector3(1.15, 0.72, 2.85)
	# Distance > 32 m triggers the coarse far dome mesh (`Observatory.FAR = 32.0`).
	var far_cam: Vector3 = target + Vector3(11.0, 12.0, 30.0)

	# Build once per day phase, then switch variants & inside count live with NO rebuild!
	var tiles_3d_near := {}
	var tiles_3d_far := {}
	for phase in ["day", "night"]:
		_world._set_day_phase(phase)
		await _view.rebuild(_world.world_state)
		for v in VARIANTS:
			var vid: String = v.id
			ObservatoryArt.occupancy_variant = vid
			for inside in [0, 3]:
				_set_inside(inside)
				_view.camera.position = near_cam
				_view.camera.look_at(target, Vector3.UP)
				_view.sync()
				if _view.model_lod != null:
					_view.model_lod.update(TILE.y, true)
				await _settle(4)
				tiles_3d_near["%s_%d_%s" % [vid, inside, phase]] = _viewport_3d.get_texture().get_image()
			# Far shot (occupied, 3 inside) for each variant.
			_set_inside(3)
			_view.camera.position = far_cam
			_view.camera.look_at(target, Vector3.UP)
			_view.camera.fov = 38.0
			_view.sync()
			if _view.model_lod != null:
				_view.model_lod.update(TILE.y, true)
			await _settle(4)
			tiles_3d_far["%s_%s" % [vid, phase]] = _viewport_3d.get_texture().get_image()
			_view.camera.fov = 50.0

	# Clean up 3D display so we can compose clean labelled comparison sheets.
	_display.queue_free()
	_viewport_3d.queue_free()
	await _settle(2)

	for v in VARIANTS:
		var vid: String = v.id
		var cols := ["Nobody / Day", "3 Inside / Day", "Nobody / Night", "3 Inside / Night"]
		var rows := [
			{"label": "2D", "images": [
				tiles_2d["%s_0_day" % vid],
				tiles_2d["%s_3_day" % vid],
				tiles_2d["%s_0_night" % vid],
				tiles_2d["%s_3_night" % vid],
			]},
			{"label": "3D near\n(LOD on)", "images": [
				tiles_3d_near["%s_0_day" % vid],
				tiles_3d_near["%s_3_day" % vid],
				tiles_3d_near["%s_0_night" % vid],
				tiles_3d_near["%s_3_night" % vid],
			]},
		]
		var sheet := await _compose_sheet(v.title, cols, rows)
		var out_path := _out.path_join("variant_%s.png" % vid)
		sheet.save_png(out_path)
		print("SAVED ", out_path)

	# Far comparison sheet (occupied, 3 inside, > 32 m away).
	var far_sheet := await _compose_sheet(
		"3D far comparison (> 32 m, coarse dome active, 3 inside)",
		["door_window", "dome_band", "visitor_pips"],
		[
			{"label": "Day", "images": [tiles_3d_far["door_window_day"], tiles_3d_far["dome_band_day"], tiles_3d_far["visitor_pips_day"]]},
			{"label": "Night", "images": [tiles_3d_far["door_window_night"], tiles_3d_far["dome_band_night"], tiles_3d_far["visitor_pips_night"]]},
		]
	)
	var far_path := _out.path_join("far_compare.png")
	far_sheet.save_png(far_path)
	print("SAVED ", far_path)

	# Detach dummies before disposing world so they are freed cleanly.
	_set_inside(0)
	for d in _dummies:
		if is_instance_valid(d): d.free()
	_dummies.clear()
	if is_instance_valid(_world): await Support.dispose_world(self, _world)
	print("OBS_LIGHT_CAPTURE_DONE ", _out)
	quit(0)


func _set_inside(count: int) -> void:
	for i in _dummies.size():
		var d = _dummies[i]
		if i < count:
			if d.get_parent() != _tower:
				_tower.add_child(d)
		else:
			if d.get_parent() == _tower:
				_tower.remove_child(d)


func _crop_center(src: Image, sz: Vector2i) -> Image:
	var x := clampi((src.get_width() - sz.x) / 2, 0, maxi(0, src.get_width() - sz.x))
	var y := clampi((src.get_height() - sz.y) / 2, 0, maxi(0, src.get_height() - sz.y))
	return src.get_region(Rect2i(x, y, sz.x, sz.y))


func _compose_sheet(title: String, col_labels: Array, rows: Array) -> Image:
	var pad := 12
	var label_w := 86
	var header_h := 46
	var col_h := 28
	var n_cols := col_labels.size()
	var n_rows := rows.size()
	var w := label_w + n_cols * TILE.x + (n_cols + 1) * pad
	var h := header_h + col_h + n_rows * TILE.y + (n_rows + 1) * pad

	var vp := SubViewport.new()
	vp.size = Vector2i(w, h)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	root.add_child(vp)

	var bg := ColorRect.new()
	bg.color = Color("1f252b")
	bg.size = Vector2(w, h)
	vp.add_child(bg)

	var title_lbl := Label.new()
	title_lbl.text = title
	title_lbl.position = Vector2(pad, 10)
	title_lbl.add_theme_font_size_override("font_size", 20)
	title_lbl.add_theme_color_override("font_color", Color("f4ecd8"))
	vp.add_child(title_lbl)

	for c in n_cols:
		var lbl := Label.new()
		lbl.text = col_labels[c]
		lbl.position = Vector2(label_w + pad + c * (TILE.x + pad), header_h)
		lbl.size = Vector2(TILE.x, col_h)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", Color("ffd162") if "3 Inside" in col_labels[c] else Color("d8e1e8"))
		vp.add_child(lbl)

	for r in n_rows:
		var row: Dictionary = rows[r]
		var y := header_h + col_h + pad + r * (TILE.y + pad)
		var rlbl := Label.new()
		rlbl.text = row.label
		rlbl.position = Vector2(6, y)
		rlbl.size = Vector2(label_w - 10, TILE.y)
		rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rlbl.add_theme_font_size_override("font_size", 17)
		rlbl.add_theme_color_override("font_color", Color("d8e1e8"))
		vp.add_child(rlbl)
		for c in n_cols:
			var tr := TextureRect.new()
			tr.texture = ImageTexture.create_from_image(row.images[c])
			tr.position = Vector2(label_w + pad + c * (TILE.x + pad), y)
			tr.size = Vector2(TILE)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			vp.add_child(tr)

	await _settle(3)
	var out_img: Image = vp.get_texture().get_image()
	vp.queue_free()
	await process_frame
	return out_img


func _settle(frames: int) -> void:
	for _i in frames:
		await process_frame
