extends SceneTree
## Screenshots of the tapped crossing (Chodník tool): the live preview under a pressed finger, the confirmed crossings
## on a right-angle and a 45° street, in summer and winter, light and dark, and the game's 3D view with LOD models.
## Needs a renderer, not --headless. Example:
## godot --path . --resolution 1600x900 --script res://tools/tap_crossing_capture.gd -- --out=<temp>/vlacky-etapa-g-captures
const Main := preload("res://scripts/main.gd")
const Action := Main.Toolbar.Action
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
	DirAccess.make_dir_recursive_absolute(output)
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1600, 900)
	world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	root.add_child(world)
	await process_frame
	world._set_appearance("light")
	build_streets()
	await process_frame
	world._select_tool(Action.WALKWAY)
	frame_2d(Vector2(560, 400), 1.0)
	await process_frame
	press(Vector2(560, 408))
	await shot("1-preview-2d-summer")
	release(Vector2(560, 408))
	await process_frame
	frame_2d(Vector2(560, 400), 1.0)
	await shot("2-crossing-90-2d-summer")
	tap(Vector2(870, 930))
	frame_2d(Vector2(870, 930), 1.0)
	await shot("3-crossing-45-2d-summer")
	world._set_season("winter")
	frame_2d(Vector2(560, 400), 1.0)
	await shot("4-crossing-90-2d-winter")
	frame_2d(Vector2(870, 930), 1.0)
	await shot("5-crossing-45-2d-winter")
	world._set_appearance("dark")
	frame_2d(Vector2(560, 400), 1.0)
	press(Vector2(420, 408))
	await shot("6-preview-2d-winter-dark")
	release(Vector2(420, 408))
	await process_frame
	world._set_appearance("light")
	world._select_tool(Action.HAND)
	for season in ["summer", "winter"]:
		world._set_season(season)
		world.set_view_mode(1)
		var ready := false
		for i in 600:
			await process_frame
			if world.view_mode.active() and not world.view_mode.preparing:
				ready = true
				break
		var view = world.view_mode.view
		view.model_lod_enabled = true
		if not ready:
			push_error("3D preparation failed")
			quit(1)
			return
		print("LOD ", view.model_lod_enabled)
		frame_3d(Vector2(560, 400), 8.0, -0.3)
		await shot("7-crossing-90-3d-" + season)
		frame_3d(Vector2(870, 930), 8.0, -0.5)
		await shot("8-crossing-45-3d-" + season)
		world.set_view_mode(0)
		for i in 30: await process_frame
	quit()


func build_streets() -> void:
	world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(900, 400)]), PackedVector2Array([Vector2(640, 700), Vector2(1100, 1160)])])
	var diagonal := Vector2(1, 1).normalized()
	var across := diagonal.orthogonal()
	var walks: Array = []
	for side in [-40.0, 40.0]:
		walks.append(PackedVector2Array([Vector2(240, 400 + side), Vector2(860, 400 + side)]))
		walks.append(PackedVector2Array([Vector2(680, 740) + across * side, Vector2(1060, 1120) + across * side]))
	world._walkways.replace(walks)
	for spot in [[Action.COTTAGE, Vector2(380, 280)], [Action.TOWNHOUSE, Vector2(700, 270)], [Action.GARDEN, Vector2(450, 540)], [Action.PLAYGROUND, Vector2(740, 545)], [Action.COTTAGE, Vector2(1010, 880)], [Action.GARDEN, Vector2(700, 1010)]]:
		world._select_tool(spot[0])
		world._begin_feature(spot[1])
		world._finish_feature()
	world._select_tool(Action.HAND)
	world._traffic.adopt_network()


func screen(point: Vector2) -> Vector2:
	return world.get_canvas_transform() * point


func press(point: Vector2) -> void:
	_button(true, screen(point))


func release(point: Vector2) -> void:
	_button(false, screen(point))


func tap(point: Vector2) -> void:
	frame_2d(point, 1.0)
	world._select_tool(Action.WALKWAY)
	press(point)
	release(point)


func _button(pressed: bool, at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	root.push_input(event, true)


func frame_2d(center: Vector2, zoom: float) -> void:
	var safe: Rect2 = world._toolbar.safe_view_rect()
	world._set_view_anchor(center, safe.get_center(), zoom)


func frame_3d(center: Vector2, distance: float, yaw: float) -> void:
	var mode = world.view_mode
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
