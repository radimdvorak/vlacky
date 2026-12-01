extends SceneTree
## Actual game toolbar, saved lamps and shared 3D renderer. No user's saves.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Checks := preload("res://tests/lamp_checks.gd")
var destination := ""
var world

func _initialize() -> void: run.call_deferred()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): destination = arg.trim_prefix("--output=")
	assert(not destination.is_empty())
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null, true)
	world._roads.replace([PackedVector2Array([Vector2(100, 380), Vector2(550, 380), Vector2(710, 420), Vector2(1180, 420)])])
	var track := Main.Track.new()
	track.add_point(Vector2(100, 210))
	track.add_point(Vector2(1180, 210))
	track.finalize()
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._select_tool(Main.Toolbar.Action.LAMP)
	Checks.gesture(world, Vector2(220, 380), Vector2(1110, 420))
	world._select_tool(Main.Toolbar.Action.LAMP)
	Checks.gesture(world, Vector2(300, 210), Vector2(780, 210))
	world._select_tool(Main.Toolbar.Action.COTTAGE)
	Checks.gesture(world, Vector2(850, 290), Vector2(850, 290))
	world._select_tool(Main.Toolbar.Action.CAR)
	Checks.gesture(world, Vector2(540, 380), Vector2(540, 380))
	world._select_tool(Main.Toolbar.Action.TRAIN)
	Checks.gesture(world, Vector2(500, 210), Vector2(500, 210))
	world.set_simulation_paused(true)
	world._set_evening(true)
	world._house_rotation.clear_selection()
	world._landscape.paint_segment(Vector2(960, 510), Vector2(1130, 530), "forest")
	world._select_tool(Main.Toolbar.Action.HAND)
	assert(world._features.filter(func(f): return f.kind == "lamp").size() >= 10)
	var signature: Dictionary = Main.WorldStore.capture(world)
	for season in ["spring", "summer", "autumn", "winter"]:
		world.set_view_mode(0)
		world._set_season(season)
		await frames(8)
		root.get_texture().get_image().save_png(destination.path_join(season + "-2d.png"))
		world.set_view_mode(1)
		await Checks.ready(self, world)
		world.view_mode._focus = world.view_mode.view.point(Vector2(670, 340))
		world.view_mode._distance = 14.0
		world.view_mode._yaw = -0.35
		world.view_mode._update_camera(0)
		await frames(30)
		root.get_texture().get_image().save_png(destination.path_join(season + "-3d.png"))
		assert(world.view_mode.view.lamp_lighting.entries.size() >= 10)
	world.set_view_mode(0)
	await frames(3)
	var lamp = world._features.filter(func(f): return f.kind == "lamp")[0]
	# Sample beside the overhead shade, where the road is not hidden by it.
	var pixel: Vector2i = Vector2i(world.get_canvas_transform() * lamp.to_global(Vector2(17, 12)))
	var with_pool := root.get_texture().get_image().get_pixelv(pixel)
	lamp.set_meta("hide_lamp_glow", true)
	await frames(3)
	var without_pool := root.get_texture().get_image().get_pixelv(pixel)
	assert(with_pool.r > without_pool.r + 0.01 and with_pool.b < without_pool.b, "The 2D pool must visibly warm the actual road pixel")
	lamp.remove_meta("hide_lamp_glow")
	world._toolbar.activate(Main.Toolbar.Action.PLACES)
	await frames(3)
	root.get_texture().get_image().save_png(destination.path_join("menu.png"))
	var after: Dictionary = Main.WorldStore.capture(world)
	assert(signature.features == after.features and signature.tracks == after.tracks and signature.roads == after.roads)
	for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	await create_timer(0.1).timeout
	world.queue_free()
	await process_frame
	await create_timer(0.1).timeout
	print("Actual-game lamp captures passed: four seasons, 2D/3D, toolbar, unchanged saved objects")
	quit()

func frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
