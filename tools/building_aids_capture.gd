extends SceneTree
## Reproducible building-aids scene, with the actual game UI and ViewMode.
## Needs a renderer, not --headless. Example:
## godot --path . --resolution 1600x900 --script res://tools/building_aids_capture.gd -- --out=<temp>/vlacky-building-aids
## Add --grid-only on the A/B baseline; the full run requires C's magnet support.
## Add --grid45 for the three-state Grid: the button icons in light and dark, and one district drawn with 45° Grid shown
## under the 90° and the 45° underlay in 2D and in the game's 3D view (LOD models on).
## Integration: build_fixture(world), frame_2d(world, center, zoom), and
## frame_3d(world, center, distance, yaw) are deliberately independent of the shots.
const Main := preload("res://scripts/main.gd")
const VILLAGE := Vector2(350, 390)
const BLOCKS := Vector2(1000, 400)
const STATION := Vector2(900, 800)
var output := ""
var world
var grid_only := false
var grid45 := false
const PREVIEW_RAW := Vector2(942, 53)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
		elif arg == "--grid-only": grid_only = true
		elif arg == "--grid45": grid45 = true
	var temp := OS.get_environment("TEMP").simplify_path().replace("\\", "/").to_lower()
	var target := output.simplify_path().replace("\\", "/").to_lower()
	if output.is_empty() or not target.begins_with(temp + "/vlacky-") or target == temp + "/vlacky-":
		push_error("Pass --out=<TEMP>/vlacky-<name>")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		push_error("Cannot create output directory")
		quit(2)
		return
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1600, 900)
	world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	root.add_child(world)
	await process_frame
	if grid45:
		await run_grid45()
		return
	build_fixture(world)
	await process_frame
	frame_2d(world, Vector2(970, 300), 0.75)
	if not await build_with_grid():
		quit(1)
		return
	world.set_simulation_paused(false)
	world._select_tool(Main.Toolbar.Action.HAND)
	frame_2d(world, Vector2(730, 490), 0.76)
	await shot("overview-2d")
	world._toolbar.activate(Main.Toolbar.Action.COTTAGE)
	await process_frame
	if not grid_only and not world._toolbar._buttons[Main.Toolbar.Action.MAGNET_AID].is_visible_in_tree():
		push_error("Magnet unavailable: use --grid-only until C is integrated")
		quit(2)
		return
	frame_2d(world, Vector2(850, 225), 1.08)
	await process_frame
	var variants := [["off", false, false], ["grid", true, false]] if grid_only else [["off", false, false], ["grid", true, false], ["magnet", false, true], ["both", true, true]]
	var poses := {}
	for variant in variants:
		set_aids(variant[1], variant[2])
		begin_preview(PREVIEW_RAW)
		await process_frame
		if world._feature_preview == null or not world._feature_valid:
			push_error("Expected a valid house preview for " + variant[0])
			quit(1)
			return
		print("PREVIEW %s raw=%s pose=%s valid=%s" % [variant[0], PREVIEW_RAW, world._feature_preview.transform, world._feature_valid])
		poses[variant[0]] = world._feature_preview.transform
		if not grid_only and variant[2] == world._aid_magnet_snap.is_empty():
			push_error("Magnet indicator does not match the preview mode")
			quit(1)
			return
		await shot("preview-" + variant[0])
		world._cancel_interaction()
	if not grid_only and (poses.off.is_equal_approx(poses.magnet) or poses.grid.is_equal_approx(poses.both) or poses.magnet.is_equal_approx(poses.both)):
		push_error("Magnet and combined preview must produce distinct assisted poses")
		quit(1)
		return
	# A grid node touching the road shows the rejected placement in the real UI.
	set_aids(true, false)
	begin_preview(Vector2(590, 330))
	if world._feature_preview == null or world._feature_valid:
		push_error("Expected a rejected grid placement next to the road")
		quit(1)
		return
	await shot("preview-invalid")
	world._cancel_interaction()
	# Commit the exact selected preview, using the same real end-interaction path.
	set_aids(true, not grid_only)
	begin_preview(PREVIEW_RAW)
	if world._feature_preview == null or not world._feature_valid:
		push_error("Chosen 3D preview is invalid")
		quit(1)
		return
	var committed = world._feature_preview
	var pose: Transform2D = committed.transform
	var count: int = world._features.size()
	world._end_interaction(0, screen(PREVIEW_RAW))
	if world._features.size() != count + 1 or not world._features.has(committed) or not committed.transform.is_equal_approx(pose):
		push_error("Committed house did not preserve the preview pose")
		quit(1)
		return
	print("COMMITTED preview pose=", pose)
	# Narrow viewport: keep real controls and the preview visible in light appearance.
	root.size = Vector2i(720, 600)
	world._set_appearance("light")
	await process_frame
	await process_frame
	frame_2d(world, Vector2(650, 400), 0.65)
	world._toolbar.activate(Main.Toolbar.Action.COTTAGE)
	await process_frame
	if world._toolbar._grid.columns >= Main.Toolbar.TOOLS.size():
		push_error("Compact toolbar did not wrap")
		quit(1)
		return
	await shot("compact-light")
	root.size = Vector2i(568, 320)
	await process_frame
	await process_frame
	frame_2d(world, Vector2(650, 400), 0.65)
	await shot("short-light")
	root.size = Vector2i(1600, 900)
	await process_frame
	world.set_view_mode(1)
	var ready := false
	for i in 600:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing:
			ready = true
			break
	if not ready or not world.view_mode.view.model_lod_enabled:
		push_error("3D preparation failed or player LOD disabled")
		quit(1)
		return
	frame_3d(world, Vector2(730, 490), 15.0, -0.3)
	await shot("overview-3d")
	frame_3d(world, Vector2(925, 345), 9.0, -0.5)
	await shot("neighborhood-3d")
	print("Fixture: roads=%d walkways=%d tracks=%d stations=%d houses=%d, LOD=%s" % [world._roads.paths.size(), world._walkways.paths.size(), world._tracks.size(), world._stations.size(), world._features.filter(func(f): return f.is_house()).size(), world.view_mode.view.model_lod_enabled])
	quit()


func screen(point: Vector2) -> Vector2:
	return world.get_global_transform_with_canvas() * point


## `grid` is the grid mode (0 off, 1 right angles, 2 with 45° diagonals); a bool means off or right angles.
func set_aids(grid, magnet: bool) -> void:
	var bar = world._toolbar
	var mode: int = (1 if grid else 0) if grid is bool else int(grid)
	for _tap in 3:
		if bar.grid_mode == mode: break
		bar.activate(Main.Toolbar.Action.GRID_AID)
	if bar.magnet_enabled != magnet: bar.activate(Main.Toolbar.Action.MAGNET_AID)
	assert(bar.grid_mode == mode and bar.magnet_enabled == magnet)


func begin_preview(raw: Vector2) -> void:
	var p := screen(raw)
	world._begin_interaction(0, p)
	world._move_interaction(0, p + Vector2(1, 0))
	world._move_interaction(0, p)


func build_with_grid() -> bool:
	world._toolbar.activate(Main.Toolbar.Action.ROAD)
	set_aids(true, false)
	var before := JSON.stringify(world._roads.paths)
	var start := screen(Vector2(760, 100))
	var end := screen(Vector2(1260, 100))
	world._begin_interaction(0, start)
	world._move_interaction(0, end)
	var points: PackedVector2Array = world._road_points
	if points.size() < 2 or not is_equal_approx(points[0].y, points[-1].y):
		push_error("Grid road gesture did not produce the expected horizontal plan")
		return false
	world._end_interaction(0, end)
	if JSON.stringify(world._roads.paths) == before:
		push_error("Grid road did not commit")
		return false
	for entry in [[Main.Toolbar.Action.TOWNHOUSE, Vector2(840, 520)], [Main.Toolbar.Action.COTTAGE, Vector2(1130, 530)]]:
		world._toolbar.activate(entry[0])
		var point: Vector2 = entry[1]
		var expected: Vector2 = world._grid_point(point)
		var old_count: int = world._features.size()
		world._begin_interaction(0, screen(point))
		var house = world._feature_preview
		if house == null or not world._feature_valid or not house.position.is_equal_approx(expected):
			push_error("Grid house preview invalid: %s expected=%s actual=%s" % [point, expected, house.position if house != null else "missing"])
			return false
		var pose: Transform2D = house.transform
		world._end_interaction(0, screen(point))
		if world._features.size() != old_count + 1 or not world._features.has(house) or not house.transform.is_equal_approx(pose):
			push_error("Grid house did not commit")
			return false
	print("GRID_FIXTURE committed road and two houses")
	set_aids(false, false)
	return true


## One stroke of a tool as the finger draws it: the real press, a move every 15 world units and the release.
func stroke(tool: int, points: Array, grid_mode: int, sidewalk := 0, magnet := false) -> void:
	var bar = world._toolbar
	bar.activate(tool)
	for _tap in 3:
		if bar.grid_mode == grid_mode: break
		bar.activate(Main.Toolbar.Action.GRID_AID)
	for _tap in 3:
		if bar.sidewalk_mode == sidewalk or not bar._buttons[Main.Toolbar.Action.SIDEWALK_AID].is_visible_in_tree(): break
		bar.activate(Main.Toolbar.Action.SIDEWALK_AID)
	if bar.magnet_enabled != magnet and bar._buttons[Main.Toolbar.Action.MAGNET_AID].is_visible_in_tree(): bar.activate(Main.Toolbar.Action.MAGNET_AID)
	world._begin_interaction(0, screen(points[0]))
	print("PRESS tool=%d feature=%s valid=%s pos=%s rot=%s snap=%s raw=%s" % [tool, world._feature_preview.kind if world._feature_preview != null else "-", world._feature_valid, world._feature_preview.position if world._feature_preview != null else "-", world._feature_preview.rotation if world._feature_preview != null else "-", world._aid_magnet_snap.get("kind"), points[0]])
	var last: Vector2 = points[0]
	for k in range(1, points.size()):
		var target: Vector2 = points[k]
		var count := maxi(1, int(last.distance_to(target) / 15.0))
		for i in range(1, count + 1): world._move_interaction(0, screen(last.lerp(target, float(i) / count)))
		last = target
	print("RELEASE road_valid=%s feature_valid=%s points=%s" % [world._roads.preview_valid, world._feature_valid, world._road_points.size()])
	world._end_interaction(0, screen(last))
	print("STROKE tool=%d grid=%d roads=%d forest=%d walkways=%d features=%d" % [tool, grid_mode, world._roads.paths.size(), world._roads.forest.size(), world._walkways.paths.size(), world._features.size()])


## A district with right-angle and 45° streets, footpaths, houses, a garden, a playground and a lamp row; all of it drawn
## with the real strokes of the Grid aid.
func build_district() -> void:
	var Action = Main.Toolbar.Action
	frame_2d(world, Vector2(1000, 500), 0.6)
	# A right-angle main street with footpaths on both sides, then a street that turns onto the diagonal.
	stroke(Action.ROAD, [Vector2(480, 480), Vector2(960, 480)], 1, 2)
	stroke(Action.ROAD, [Vector2(960, 480), Vector2(1200, 480), Vector2(1440, 720), Vector2(1680, 720)], 2, 2)
	stroke(Action.ROAD, [Vector2(1200, 480), Vector2(1440, 240), Vector2(1680, 240)], 2, 1)
	# A forest track along a diagonal and a footpath across the corner.
	stroke(Action.FOREST_ROAD, [Vector2(1560, 480), Vector2(1740, 480), Vector2(1920, 660)], 2)
	stroke(Action.WALKWAY, [Vector2(360, 720), Vector2(960, 720), Vector2(1080, 840)], 2)
	# Houses beside the diagonal street, a garden and a playground beside the footpath.
	stroke(Action.COTTAGE, [Vector2(1360, 560)], 2, 0, true)
	stroke(Action.TOWNHOUSE, [Vector2(1300, 780)], 2, 0, true)
	stroke(Action.COTTAGE, [Vector2(820, 380)], 1, 0, true)
	stroke(Action.PLAYGROUND, [Vector2(520, 800)], 2, 0, true)
	# The garden takes the first of a few spots beside the footpaths that the game accepts.
	for spot in [Vector2(840, 250), Vector2(960, 380), Vector2(720, 380), Vector2(1180, 330), Vector2(1380, 420)]:
		var before: int = world._features.size()
		stroke(Action.GARDEN, [spot], 2, 0, true)
		if world._features.size() > before: break
	# A row of lamps along a diagonal of the grid.
	stroke(Action.LAMP, [Vector2(480, 240), Vector2(840, 600)], 2, 0, false)
	print("DISTRICT roads=%d walkways=%d houses=%d features=%d" % [world._roads.paths.size(), world._walkways.paths.size(), world._features.filter(func(f): return f.is_house()).size(), world._features.size()])
	for car_at in [Vector2(560, 492), Vector2(1560, 732)]:
		world._select_tool(Action.CAR)
		world._place_car(car_at)
	world._select_tool(Action.HAND)


## The aid panel with the Grid button in each state, in the light and in the dark appearance, one row per appearance.
func capture_icons() -> void:
	var Action = Main.Toolbar.Action
	var bar = world._toolbar
	var frames: Array = []
	for appearance in ["light", "dark"]:
		world._set_appearance(appearance)
		bar.activate(Action.ROAD)
		for mode in 3:
			for _tap in 3:
				if bar.grid_mode == mode: break
				bar.activate(Action.GRID_AID)
			await create_timer(0.4).timeout
			for i in 3: await process_frame
			await RenderingServer.frame_post_draw
			var shot_image: Image = root.get_texture().get_image()
			# The picture may be larger than the window's UI coordinates (content scale).
			var ratio: float = float(shot_image.get_width()) / root.get_visible_rect().size.x
			var rect: Rect2 = bar._buttons[Action.GRID_AID].get_global_rect().grow(8)
			var image: Image = shot_image.get_region(Rect2i(Rect2(rect.position * ratio, rect.size * ratio)))
			image.resize(image.get_width() * 3, image.get_height() * 3, Image.INTERPOLATE_NEAREST)
			frames.append(image)
	var cell: Vector2i = frames[0].get_size()
	var sheet := Image.create(cell.x * 3 + 20, cell.y * 2 + 10, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.5, 0.5, 0.5))
	for i in frames.size(): sheet.blit_rect(frames[i], Rect2i(Vector2i.ZERO, cell), Vector2i((i % 3) * (cell.x + 10), (i / 3) * (cell.y + 10)))
	if sheet.save_png(output.path_join("grid-icons.png")) != OK:
		push_error("Icon sheet failed")
		quit(1)
	print("Saved ", output.path_join("grid-icons.png"))
	world._set_appearance("light")
	for _tap in 3:
		if bar.grid_mode == 0: break
		bar.activate(Action.GRID_AID)


func run_grid45() -> void:
	var Action = Main.Toolbar.Action
	world.set_simulation_paused(true)
	await process_frame
	build_district()
	await process_frame
	world._toolbar.activate(Action.ROAD)
	for mode in [1, 2]:
		set_aids(mode, false)
		frame_2d(world, Vector2(1060, 560), 0.62)
		await shot("district-grid%d-2d" % (90 if mode == 1 else 45))
	set_aids(2, false)
	world._set_appearance("dark")
	await shot("district-grid45-2d-dark")
	world._set_appearance("light")
	await capture_icons()
	world.set_simulation_paused(false)
	world.set_view_mode(1)
	var ready := false
	for i in 600:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing:
			ready = true
			break
	if not ready or not world.view_mode.view.model_lod_enabled:
		push_error("3D preparation failed or player LOD disabled")
		quit(1)
		return
	frame_3d(world, Vector2(1160, 560), 16.0, -0.35)
	await shot("district-3d")
	frame_3d(world, Vector2(1380, 600), 8.0, -0.6)
	await shot("district-3d-closeup")
	print("Fixture 45: roads=%d walkways=%d houses=%d, LOD=%s" % [world._roads.paths.size(), world._walkways.paths.size(), world._features.filter(func(f): return f.is_house()).size(), world.view_mode.view.model_lod_enabled])
	quit()


static func build_fixture(w) -> void:
	# Left: winding forest approach and irregular village. Right: rectangular blocks.
	var forest := PackedVector2Array([Vector2(70, 260), Vector2(180, 280), Vector2(260, 340), Vector2(350, 410), Vector2(470, 440)])
	w._roads.replace([
		forest,
		PackedVector2Array([Vector2(470, 440), Vector2(600, 440), Vector2(650, 400), Vector2(1320, 400)]),
		PackedVector2Array([Vector2(760, 210), Vector2(760, 610)]),
		PackedVector2Array([Vector2(1010, 210), Vector2(1010, 610)]),
		PackedVector2Array([Vector2(1260, 210), Vector2(1260, 610)]),
		PackedVector2Array([Vector2(760, 210), Vector2(1260, 210)]),
		PackedVector2Array([Vector2(760, 610), Vector2(1260, 610)])])
	w._roads.add_forest(forest)
	w._walkways.replace([PackedVector2Array([Vector2(650, 455), Vector2(1310, 455)])])
	for x in range(0, 5):
		for y in range(0, 4):
			if x + y < 5: w._landscape.cells[Vector2i(x, y + 1)] = "forest"
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(400, 840))
	curve.add_point(Vector2(1350, 840))
	track.use_curve(curve, false)
	w._track_layer.add_child(track)
	w._tracks.append(track)
	var station := Main.Station.new()
	w.add_child(station)
	station.snap_to(track, 500.0, false)
	w._stations.append(station)
	w._station = station
	for item in [
		["cottage", Vector2(295, 270), -0.2], ["farm", Vector2(430, 315), 0.15],
		["townhouse", Vector2(450, 555), -0.2], ["cottage", Vector2(610, 570), 0.12],
		["cottage", Vector2(830, 285), 0.0], ["townhouse", Vector2(930, 285), 0.0],
		["farm", Vector2(1100, 285), 0.0], ["cottage", Vector2(1190, 300), 0.0]]:
		var house := Main.RailFeature.new()
		house.kind = item[0]
		house.position = item[1]
		house.rotation = item[2]
		house.world = w
		w.add_child(house)
		w._features.append(house)
	w._roads.refresh()
	w._refresh_station_stops()
	w._landscape.queue_redraw()
	w.queue_redraw()


static func frame_2d(w, center: Vector2, zoom: float) -> void:
	var safe: Rect2 = w._toolbar.safe_view_rect()
	w._set_view_anchor(center, safe.get_center(), zoom)


static func frame_3d(w, center: Vector2, distance: float, yaw: float) -> void:
	var mode = w.view_mode
	mode._focus = mode.View.point(center)
	mode._distance = distance
	mode._yaw = yaw
	mode.reset_look()
	mode._update_camera(0)


func shot(name: String) -> void:
	await create_timer(1.0).timeout
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(output.path_join(name + ".png"))
	if error != OK:
		push_error("Screenshot failed: %s" % error_string(error))
		quit(1)
	print("Saved ", output.path_join(name + ".png"))
