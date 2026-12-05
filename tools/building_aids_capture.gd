extends SceneTree
## Reproducible building-aids scene, with the actual game UI and ViewMode.
## Needs a renderer, not --headless. Example:
## godot --path . --resolution 1600x900 --script res://tools/building_aids_capture.gd -- --out=<temp>/vlacky-building-aids
## Integration: build_fixture(world), frame_2d(world, center, zoom), and
## frame_3d(world, center, distance, yaw) are deliberately independent of the shots.
const Main := preload("res://scripts/main.gd")
const VILLAGE := Vector2(350, 390)
const BLOCKS := Vector2(1000, 400)
const STATION := Vector2(900, 800)
var output := ""
var world


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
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
	build_fixture(world)
	world.set_simulation_paused(true)
	world._select_tool(Main.Toolbar.Action.HAND)
	frame_2d(world, Vector2(730, 490), 0.76)
	await shot("overview-2d")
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
	print("Fixture: roads=%d walkways=%d tracks=%d stations=%d houses=%d, LOD=%s" % [world._roads.paths.size(), world._walkways.paths.size(), world._tracks.size(), world._stations.size(), world._features.filter(func(f): return f.is_house()).size(), world.view_mode.view.model_lod_enabled])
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
		["farm", Vector2(1100, 285), 0.0], ["cottage", Vector2(1190, 300), 0.0],
		["townhouse", Vector2(840, 535), 0.0], ["farm", Vector2(1120, 545), 0.0]]:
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
