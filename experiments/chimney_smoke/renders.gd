extends SceneTree
## Srovnávací rendery variant kouře z komínků (experiment `exp/chimney-smoke`). Spouští skutečnou hru se
## světem z experimentu `regular` (všechny domky obydlené) a pro každé roční období a každou variantu
## (`baseline`, `A`, `B`, `C`) uloží výřez 2D i 3D. Navíc večerní náhled varianty B.
## Potřebuje skutečné vykreslování (ne --headless):
##   godot --path <project> --resolution 1600x900 --script res://experiments/chimney_smoke/renders.gd -- --output=<složka>
## Výstup: PNG výřezy `2d|3d-<období>-<varianta>.png`, celé snímky v podsložce `full/` a dvě srovnávací
## mřížky `compare-2d.png`, `compare-3d.png` (řádky zima / léto, sloupce baseline | A | B | C).
## Výchozí složka je `%TEMP%\vlacky-smoke-exp`. Ukládání je vypnuté a `user://` se odmítá.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")
const SmokeVariants := preload("res://scripts/smoke_variants.gd")
const CROP := Vector2i(520, 340)
## Kolik sekund skutečného běhu čekáme, než se obláčky ustálí (život 3–4,8 s).
const WARM_UP := 5.2

var destination := ""
var world
var _cells_2d := {}  # "winter/B" -> Image
var _cells_3d := {}
var _names := []

func _initialize() -> void: run.call_deferred()

func run() -> void:
	destination = OS.get_environment("TEMP").path_join("vlacky-smoke-exp")
	var train_only := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): destination = arg.trim_prefix("--output=")
		if arg == "--train-only": train_only = true
	var user_dir := ProjectSettings.globalize_path("user://").simplify_path().to_lower()
	if destination.simplify_path().to_lower().begins_with(user_dir):
		push_error("Refusing to write inside user://")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(destination.path_join("full"))
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = Vector2i(1600, 900)  # fresh_world resizes the window to 1280x720
	await frames(3)
	Fixtures.populate(world, "regular")
	var occupied := _occupy_all_houses()
	print("Fixture regular: %d houses, %d occupied" % [world._features.filter(func(f): return f.is_house()).size(), occupied])
	world._toolbar.visible = false
	world.set_simulation_paused(false)
	world._set_weather("clear")
	world._set_evening(false)
	world.set_calendar_month(12)
	var target := _target_2d()
	print("Target (2D world point): %s" % target)
	if not train_only:
		_save_image("atlas", SmokeVariants.atlas().get_image())

		for season in ["winter", "summer"]:
			SmokeVariants.all_seasons = season == "summer"
			world.set_view_mode(0)
			world._set_season(season)
			world._set_christmas(season == "winter")
			await frames(5)
			for variant in SmokeVariants.NAMES:
				SmokeVariants.set_current(variant)
				await run_for(WARM_UP)
				_frame_2d(target)
				await frames(3)
				_capture("2d", season, variant, _cells_2d)
			world.set_view_mode(1)
			await ready_3d()
			world.view_mode.view.model_lod_enabled = true
			print("3D model LOD: %s" % world.view_mode.view.model_lod_enabled)
			for variant in SmokeVariants.NAMES:
				SmokeVariants.set_current(variant)
				_frame_3d(target, 7.5)
				await run_for(WARM_UP)
				await frames(3)
				_capture("3d", season, variant, _cells_3d)
			world.set_view_mode(0)
			await frames(3)

		# Evening preview of B (winter with the Christmas mode): 2D and 3D side by side.
		SmokeVariants.all_seasons = false
		SmokeVariants.set_current("B")
		world._set_season("winter")
		world._set_christmas(true)
		world._set_evening(true)
		await frames(5)
		await run_for(WARM_UP)
		_frame_2d(target)
		await frames(3)
		var evening_2d := _crop(_shot())
		_save_image("2d-winter-B-evening", evening_2d)
		world.set_view_mode(1)
		await ready_3d()
		world.view_mode.view.model_lod_enabled = true
		_frame_3d(target, 7.5)
		await run_for(WARM_UP)
		await frames(3)
		var evening_3d := _crop(_shot())
		_save_image("3d-winter-B-evening", evening_3d)
		_pair_sheet("detail-b-evening", evening_2d, evening_3d)

		# Overview distance comparison in winter day: baseline vs B with LOD enabled.
		world._set_evening(false)
		await frames(5)
		SmokeVariants.set_current("baseline")
		_frame_3d(target, 19.0)
		await run_for(WARM_UP)
		await frames(3)
		var overview_base := _crop(_shot())
		SmokeVariants.set_current("B")
		_frame_3d(target, 19.0)
		await run_for(WARM_UP)
		await frames(3)
		var overview_b := _crop(_shot())
		_pair_sheet("compare-3d-overview", overview_base, overview_b)

	# Year-round locomotive steam preview in summer (Christmas off): 2D, 3D exterior and 3D cab.
	SmokeVariants.all_seasons = false
	SmokeVariants.set_current("B")
	world.set_view_mode(0)
	world._set_season("summer")
	world._set_christmas(false)
	world._set_evening(false)
	await frames(5)
	var loco_train = world._trains[0]
	loco_train.set_stopped(false)
	loco_train.speed_scale = 1.0
	await run_for(3.5)
	for _wait in 60:
		if loco_train.garage == null and loco_train.cars[0].visible and not _train_covered(loco_train): break
		await run_for(0.1)
	var loco_pos: Vector2 = loco_train.cars[0].global_position
	world._set_view_anchor(loco_pos, world.get_viewport_rect().size * 0.5, 2.0)
	await frames(3)
	_save_image("train-smoke-2d", _shot())

	world.set_view_mode(1)
	await ready_3d()
	world.view_mode.view.model_lod_enabled = true
	await run_for(2.5)
	for _wait in 60:
		if loco_train.garage == null and loco_train.cars[0].visible and not _train_covered(loco_train): break
		await run_for(0.1)
	var loco_pos_3d: Vector2 = loco_train.cars[0].global_position
	_frame_3d(loco_pos_3d, 5.5)
	await frames(3)
	_save_image("train-smoke-3d", _shot())

	world.set_view_mode(2)
	await ready_3d()
	world.view_mode.reset_look()
	await run_for(2.5)
	for _wait in 60:
		if loco_train.garage == null and loco_train.cars[0].visible and not _train_covered(loco_train): break
		await run_for(0.1)
	await frames(3)
	_save_image("train-smoke-cab", _shot())

	world.set_view_mode(0)
	await frames(3)

	if not train_only:
		_sheet("compare-2d.png", _cells_2d)
		_sheet("compare-3d.png", _cells_3d)
	for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	SmokeVariants.set_current("B")
	SmokeVariants.all_seasons = false
	await create_timer(0.1).timeout
	world.queue_free()
	await process_frame
	print("Smoke renders written to ", destination)
	quit()


func _train_covered(train) -> bool:
	var pos: Vector2 = train.cars[0].to_global(Vector2(14, 0))
	for feature in world._features:
		if is_instance_valid(feature) and feature.covers(pos): return true
	return false


## Fills every house with someone inside, so that each house smokes (the view can only show what the game shows).
func _occupy_all_houses() -> int:
	var count := 0
	for house in world._features.filter(func(feature): return feature.is_house()):
		if house.resident() != null: continue
		var item := Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = Main.TRAIN_COLORS[count % Main.TRAIN_COLORS.size()]
		world._cargo_layer.add_child(item)
		world._cargo.append(item)
		house.enter(item)
		count += 1
	return world._features.filter(func(feature): return feature.is_house() and feature.resident() != null).size()


## A real house with the most neighbours within 200 px, so that the crops show several smoking chimneys together.
## (An average of all positions can land on empty ground, as the first contact sheets did.)
func _target_2d() -> Vector2:
	var houses: Array = world._features.filter(func(feature): return feature.is_house())
	var best: Vector2 = houses[0].position
	var best_count := -1
	for house in houses:
		var count := 0
		for other in houses:
			if house.position.distance_to(other.position) < 200.0: count += 1
		if count > best_count:
			best_count = count
			best = house.position
	return best


func _frame_2d(target: Vector2) -> void:
	world._set_view_anchor(target + Vector2(10.0, -32.0), world.get_viewport_rect().size * 0.5, 2.0)


## A 3D camera on the same target as the 2D crop: looking down at the same houses from a short distance.
func _frame_3d(target: Vector2, distance := 7.5) -> void:
	var mode = world.view_mode
	mode._yaw = -0.35
	mode.reset_look()
	mode._focus = mode.View.point(target + Vector2(-10.0, -16.0), 1.3)
	mode._distance = distance
	mode._update_camera(0)


func _shot() -> Image:
	var image := root.get_texture().get_image()
	return image


func _crop(image: Image) -> Image:
	var origin := (Vector2i(image.get_size()) - CROP) / 2
	return image.get_region(Rect2i(origin, CROP))


func _capture(kind: String, season: String, variant: String, cells: Dictionary) -> void:
	# Live cloud counts go into the log, so that an empty variant cannot pass as a smoke render.
	if kind == "2d": print("%s %s %s: live clouds %d" % [kind, season, variant, world._smoke._live_clouds])
	else: print("%s %s %s: live clouds %d" % [kind, season, variant, world.view_mode.view.chimney_smoke.alive()])
	var image := _shot()
	_save_image("full/%s-%s-%s" % [kind, season, variant], image)
	var crop := _crop(image)
	cells["%s/%s" % [season, variant]] = crop
	_save_image("%s-%s-%s" % [kind, season, variant], crop)
	print("%s %s %s %s" % [kind, season, variant, image.get_size()])


func _save_image(name: String, image: Image) -> void:
	var path := destination.path_join(name + ".png")
	var error := image.save_png(path)
	if error != OK: push_error("Could not save %s (%d)" % [path, error])


## Contact sheet: rows winter, summer; columns baseline, A, B, C.
func _sheet(name: String, cells: Dictionary) -> void:
	var gap := 8
	var sheet := Image.create_empty(4 * CROP.x + 5 * gap, 2 * CROP.y + 3 * gap, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.12, 0.12, 0.12))
	for row in ["winter", "summer"]:
		for column in SmokeVariants.NAMES:
			var cell: Image = cells.get("%s/%s" % [row, column])
			if cell == null: continue
			var at := Vector2i(gap + SmokeVariants.NAMES.find(column) * (CROP.x + gap), gap + (0 if row == "winter" else 1) * (CROP.y + gap))
			var rgba := cell.duplicate() as Image
			rgba.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(rgba, Rect2i(Vector2i.ZERO, CROP), at)
	_save_image(name.get_basename(), sheet)
	print("Contact sheet %s: rows winter, summer; columns %s" % [name, ", ".join(SmokeVariants.NAMES)])


func _pair_sheet(name: String, left_img: Image, right_img: Image) -> void:
	var gap := 8
	var sheet := Image.create_empty(2 * CROP.x + 3 * gap, CROP.y + 2 * gap, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.12, 0.12, 0.12))
	for i in 2:
		var src: Image = (left_img if i == 0 else right_img).duplicate() as Image
		src.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(src, Rect2i(Vector2i.ZERO, CROP), Vector2i(gap + i * (CROP.x + gap), gap))
	_save_image(name, sheet)


## The 3D view is rebuilt when the view mode changes; wait until it is ready (as in tools/readme_shots.gd).
func ready_3d() -> void:
	for i in 200:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing: return
	push_error("3D view did not finish preparing")


func frames(count: int) -> void:
	for i in count: await process_frame


func run_for(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until: await process_frame
