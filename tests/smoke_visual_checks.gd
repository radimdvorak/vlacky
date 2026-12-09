extends RefCounted
## Maintenance VI-B2 manual visual board (`tools/b2-smoke-contact-sheet.ps1`,
## needs a real window): real Godot renders of the same paused Christmas village
## in the 2D map after a 3D round trip.
##   REF  the 2D map that never switched to 3D (same warm-up and time steps)
##   A    the round trip with no smoke suppression (production before VI-B2)
##   C    the round trip with spawning/ageing suppressed and the pool frozen
##   D    the round trip with spawning/ageing suppressed and a cheap rebuild on return
## Each variant is built from the same deterministic world, warmed for 3 s and
## advanced by the same time steps, so the only difference is what the culling
## switch did during the 2D->3D->2D visit. The sequence 0, 0.25, 0.5, 1, 2, 3 s
## after the return shows whether the smoke restarts from an empty sky.
## Images and the board are written outside the repository (temp).

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const Smoke := preload("res://scripts/smoke.gd")
const SmokeVariants := preload("res://scripts/smoke_variants.gd")
const PerfFixes := preload("res://experiments/view3d/perf_fixes.gd")
const Action := Main.Toolbar.Action

const SEED := 4321
const WARM_SECONDS := 3.0
const CULLED_SECONDS := 2.0
const MARKS := [0.0, 0.25, 0.5, 1.0, 2.0, 3.0]
const FOCUS := Vector2(640, 370)
const SCREEN_ANCHOR := Vector2(640, 300)
const ZOOM := 1.7
## Crop around the three cottages; the standing locomotive is below them.
const CROP := Rect2i(300, 40, 680, 500)

const SHEET_MARGIN := 24
const SHEET_LEFT := 300
const SHEET_GAP := 12
const SHEET_CELL := Vector2(400, 294)
const SHEET_HEADER := 112
const SHEET_CAPTION := 38
const SHEET_ROW_GAP := 12
const SHEET_BG := Color("1d232a")
const SHEET_INK := Color("e8eef4")
const SHEET_MUTED := Color("9fb0c0")
const SHEET_ACCENT := Color("7fd0b4")

const VARIANTS := {
	"A": "O1+O2+B1A+B1B+B1C+B1D",
	"C": "O1+O2+B1A+B1B+B1C+B1D+K1DRAW+K1UPD",
	"D": "O1+O2+B1A+B1B+B1C+B1D+K1DRAW+K1UPD+K1REBUILD",
}


static func run(t, output: String) -> void:
	DirAccess.make_dir_recursive_absolute(output)
	PerfFixes.reset()
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var reference := await _sequence(t, output, "REF", false)
	var rows := [reference]
	for variant in ["A", "C", "D"]:
		rows.append(await _sequence(t, output, variant, true))
	await _sheet(t, output, rows)
	_report(t, output, rows)
	PerfFixes.reset()
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS


## Builds one deterministic Christmas village and either runs a pure 2D reference
## sequence or a round trip through the 3D view before the same sequence.
static func _sequence(t, output: String, label: String, round_trip: bool) -> Dictionary:
	t._world = await Support.fresh_world(t, t._world, false, false)
	var world = t._world
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	world.set_calendar_month(12)
	world._set_season("winter")
	world._set_christmas(true)
	world._set_evening(false)
	SmokeVariants.set_current("B")
	SmokeVariants.all_seasons = false
	PerfFixes.apply(VARIANTS.get(label, VARIANTS["A"]))
	var smoke = world._smoke
	smoke.set_process(false)
	world.simulation_paused = false
	_build_scene(world)

	seed(SEED)
	smoke.clear()
	for _i in int(WARM_SECONDS * 60.0):
		smoke._process(1.0 / 60.0)
		await t.process_frame
	Support.settle_animations(t)
	world._set_view_anchor(FOCUS, SCREEN_ANCHOR, ZOOM)
	await _capture(t)
	var hidden_ref := await _capture_hidden(t, world)
	var live_ref: int = smoke._live_clouds

	var set_mode_ms := 0.0
	var first_frame_ms := 0.0
	var culled_smoke := 0
	var live_before_return := 0
	var live_after_return := 0
	if round_trip:
		# The same 3D visit for every variant: 2 s of smoke time while culled.
		await t._enter_prepared_3d(world._toolbar)
		for _i in int(CULLED_SECONDS * 60.0):
			smoke._process(1.0 / 60.0)
			await t.process_frame
		culled_smoke = t.get_nodes_in_group(Smoke.CULLED_DRAWS).size()
		live_before_return = int(smoke._live_clouds)
		var started := Time.get_ticks_usec()
		world.view_mode.set_mode(0)
		set_mode_ms = (Time.get_ticks_usec() - started) / 1000.0
		live_after_return = int(smoke._live_clouds)
		await t.process_frame
		await RenderingServer.frame_post_draw
		first_frame_ms = (Time.get_ticks_usec() - started) / 1000.0
		t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	Support.settle_animations(t)
	world._set_view_anchor(FOCUS, SCREEN_ANCHOR, ZOOM)
	# Row A is not in the cull group, so queue its current post-3D state explicitly.
	smoke.queue_redraw()
	await _capture(t)
	var hidden := await _capture_hidden(t, world)

	var images: Array[String] = []
	var lives: Array[int] = []
	var previous := 0.0
	for mark in MARKS:
		var steps := int(round((float(mark) - previous) * 60.0))
		for _i in steps:
			smoke._process(1.0 / 60.0)
			await t.process_frame
		previous = float(mark)
		var image := await _capture(t)
		var path := output.path_join("smoke-%s-t%s.png" % [label.to_lower(), str(mark).replace(".", "_")])
		_save(image, path)
		images.append(path)
		lives.append(int(smoke._live_clouds))
	var row := {
		"variant": label, "round_trip": round_trip, "images": images, "lives": lives,
		"live_ref": live_ref, "live_before_return": live_before_return, "live_after_return": live_after_return,
		"culled_smoke": culled_smoke, "set_mode_ms": snappedf(set_mode_ms, 0.01),
		"first_frame_ms": snappedf(first_frame_ms, 0.01),
		"hidden": hidden, "hidden_ref": hidden_ref,
	}
	return row


## Three inhabited cottages and one standing locomotive on a straight track.
static func _build_scene(world) -> void:
	for spot in [Vector2(540, 320), Vector2(720, 330), Vector2(630, 420)]:
		var cottage = preload("res://tests/christmas_checks.gd")._place_feature(world, Action.COTTAGE, spot)
		assert(cottage != null, "Smoke visual board places a cottage")
		var person := Main.Cargo.new()
		person.character_kind = "person"
		world._cargo_layer.add_child(person)
		world._cargo.append(person)
		cottage.enter(person)
	var track := Main.Track.new()
	track.add_point(Vector2(100, 500))
	track.add_point(Vector2(1180, 500))
	track.finalize()
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._select_tool(Action.TRAIN)
	world._place_train(Vector2(640, 500))
	world._select_tool(Action.HAND)
	var train = world._trains[0] if not world._trains.is_empty() else null
	assert(train != null, "Smoke visual board places a locomotive")
	train.set_process(false)
	train.set_stopped(true)


static func _capture(t) -> Image:
	for _i in 2: await t.process_frame
	await RenderingServer.frame_post_draw
	return t.root.get_texture().get_image()


## The same frame with the smoke node hidden: any pixel difference against the
## reference means something other than the smoke moved during the round trip.
static func _capture_hidden(t, world) -> Image:
	world._smoke.visible = false
	var image := await _capture(t)
	world._smoke.visible = true
	await _capture(t)
	return image


static func _save(image: Image, path: String) -> void:
	if image == null or image.is_empty():
		push_error("Empty smoke visual render: %s" % path)
		return
	var err := image.save_png(path)
	if err != OK: push_error("Could not save %s (%d)" % [path, err])


static func _diff_stats(a: Image, b: Image) -> Dictionary:
	var ia := a.duplicate()
	var ib := b.duplicate()
	ia.convert(Image.FORMAT_RGBA8)
	ib.convert(Image.FORMAT_RGBA8)
	var da: PackedByteArray = ia.get_data()
	var db: PackedByteArray = ib.get_data()
	var size: int = mini(da.size(), db.size())
	var changed := 0
	var max_delta := 0
	for i in range(0, size, 4):
		var delta := maxi(maxi(absi(int(da[i]) - int(db[i])), absi(int(da[i + 1]) - int(db[i + 1]))), absi(int(da[i + 2]) - int(db[i + 2])))
		if delta > 0:
			changed += 1
			max_delta = maxi(max_delta, delta)
	return {"changed": changed, "pixels": maxi(1, size / 4), "max": max_delta}


static func _report(t, output: String, rows: Array) -> void:
	var ref: Dictionary = rows[0]
	var lines := PackedStringArray()
	lines.append("VI-B2 visual board — 2D kouř po návratu z 3D")
	lines.append("==============================================================")
	lines.append("Stejný svět, semínko %d, %d s teplý běh, 3D návštěva %.1f s, kroky 1/60 s." % [SEED, int(WARM_SECONDS), CULLED_SECONDS])
	lines.append("REF = 2D bez přepnutí; A = bez potlačení; C = zmrazené; D = předehřáté.")
	lines.append("")
	lines.append("časy po návratu (s): %s" % str(MARKS))
	for row in rows:
		lines.append("%-4s živé obláčky: %s   (před návratem %d, po návratu %d, culled %d)" % [
			row.variant, str(row.lives), int(row.live_before_return), int(row.live_after_return), int(row.culled_smoke)])
		if row.round_trip:
			lines.append("     set_mode %.2f ms, první snímek %.2f ms" % [row.set_mode_ms, row.first_frame_ms])
			var diff: Dictionary = _diff_stats(row.hidden_ref, row.hidden)
			lines.append("     skrytý kouř vs REF: %d px (%.3f %%), max %d" % [diff.changed, 100.0 * diff.changed / diff.pixels, diff.max])
	lines.append("")
	lines.append("REF živé obláčky: %s" % str(ref.lives))
	lines.append("REF skrytý snímek: %s" % output.path_join("smoke-ref-hidden.png"))
	lines.append("Kontaktní arch: %s" % output.path_join("smoke-contact-sheet.png"))
	var text := "\n".join(lines) + "\n"
	FileAccess.open(output.path_join("smoke-visual-report.txt"), FileAccess.WRITE).store_string(text)
	print(text)


static func _sheet(t, output: String, rows: Array) -> void:
	var columns: int = MARKS.size()
	var cell_w: float = SHEET_CELL.x
	var cell_h: float = SHEET_CELL.y
	var width: int = int(SHEET_MARGIN * 2 + SHEET_LEFT + columns * cell_w + (columns - 1) * SHEET_GAP)
	var height: int = int(SHEET_HEADER + rows.size() * (cell_h + SHEET_CAPTION + SHEET_ROW_GAP) + SHEET_MARGIN)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(width, height)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = true
	viewport.transparent_bg = false
	t.root.add_child(viewport)
	var background := ColorRect.new()
	background.color = SHEET_BG
	background.position = Vector2.ZERO
	background.size = Vector2(width, height)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.add_child(background)
	_label(viewport, "VI-B2 — 2D kouř po návratu z 3D: REF vs A vs C vs D", Vector2(SHEET_MARGIN, 14), Vector2(width - 2 * SHEET_MARGIN, 40), 30, SHEET_INK)
	_label(viewport, "Stejný svět, semínko %d, %d s teplý běh, 3D %.1f s; snímky 0 / 0,25 / 0,5 / 1 / 2 / 3 s po návratu." % [SEED, int(WARM_SECONDS), CULLED_SECONDS], Vector2(SHEET_MARGIN, 54), Vector2(width - 2 * SHEET_MARGIN, 24), 17, SHEET_MUTED)
	_label(viewport, "REF: 2D bez 3D", Vector2(SHEET_MARGIN, SHEET_HEADER - 34), Vector2(SHEET_LEFT - 10, 28), 20, SHEET_ACCENT)
	for column in columns:
		var x := SHEET_MARGIN + SHEET_LEFT + column * (cell_w + SHEET_GAP)
		_label(viewport, "%s s" % str(MARKS[column]), Vector2(x, SHEET_HEADER - 34), Vector2(cell_w, 28), 20, SHEET_ACCENT)
	var row_y := SHEET_HEADER
	for row in rows:
		var title := "%s — %s" % [row.variant, "2D bez 3D" if not row.round_trip else ("bez potlačení" if row.variant == "A" else ("zmrazené" if row.variant == "C" else "předehřáté"))]
		_label(viewport, title, Vector2(SHEET_MARGIN, row_y), Vector2(SHEET_LEFT - 10, 52), 22, SHEET_INK)
		var details := "živé: %s" % str(row.lives)
		if row.round_trip:
			details += "\nset_mode %.2f ms" % row.set_mode_ms
			details += "\n1. snímek %.2f ms" % row.first_frame_ms
			details += "\nculled %d, před/po %d/%d" % [int(row.culled_smoke), int(row.live_before_return), int(row.live_after_return)]
			var diff: Dictionary = _diff_stats(row.hidden_ref, row.hidden)
			details += "\nskrytý vs REF: %d px" % int(diff.changed)
		_label(viewport, details, Vector2(SHEET_MARGIN, row_y + 52), Vector2(SHEET_LEFT - 10, cell_h - 54), 15, SHEET_MUTED)
		for column in columns:
			var source := Image.load_from_file(row.images[column])
			if source == null or source.is_empty(): continue
			var crop: Image = source.get_region(CROP)
			_thumb(viewport, crop, Vector2(SHEET_MARGIN + SHEET_LEFT + column * (cell_w + SHEET_GAP), row_y), Vector2(cell_w, cell_h))
		row_y += int(cell_h + SHEET_CAPTION + SHEET_ROW_GAP)
	for _i in 3: await t.process_frame
	await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	_save(image, output.path_join("smoke-contact-sheet.png"))
	viewport.queue_free()
	await t.process_frame


static func _label(parent: Node, text: String, at: Vector2, size: Vector2, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.size = size
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


static func _thumb(parent: Node, image: Image, at: Vector2, size: Vector2) -> void:
	var texture := ImageTexture.create_from_image(image)
	var rect := TextureRect.new()
	rect.texture = texture
	rect.position = at
	rect.size = size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
