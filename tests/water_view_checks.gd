extends RefCounted
const Support := preload("res://tests/test_support.gd")

## Water freezes in winter: 2D and 3D show ice; other seasons stay liquid.
static func run(t) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	world._streams.replace([PackedVector2Array([Vector2(300, 200), Vector2(520, 260), Vector2(760, 230), Vector2(980, 330)])])
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--water-renders="): output = arg.trim_prefix("--water-renders=")
	world._set_view_anchor(Vector2(640, 420), Vector2(640, 330), 1.0)
	world._toolbar.activate(world.Toolbar.Action.LAKE)
	var canvas: Transform2D = world.get_canvas_transform()
	var shore := PackedVector2Array()
	for i in 55:
		var angle := -PI / 2.0 + (TAU - 0.22) * i / 54.0
		var radius := 1.0 + 0.16 * sin(3.0 * angle) - 0.1 * cos(2.0 * angle)
		shore.append(canvas * (Vector2(630, 500) + Vector2.from_angle(angle) * Vector2(176, 108) * radius))
	t._touch(0, true, shore[0])
	for i in range(1, shore.size()): t._drag(0, shore[i], shore[i] - shore[i - 1])
	if not output.is_empty():
		await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("water-preview.png"))
	t._touch(0, false, shore[-1])
	t._check(world._streams.lakes.size() == 1, "Hand-drawn lake enters the shared 2D and 3D water geometry")
	for season in ["spring", "summer", "autumn", "winter"]:
		if world.view_mode != null: world.view_mode.set_mode(0)
		world._set_season(season)
		world._set_view_anchor(Vector2(640, 420), Vector2(640, 330), 1.0)
		await t.process_frame
		if not output.is_empty():
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("water-2d-%s.png" % season))
		world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
		await t._settle()
		var mode = world.view_mode
		mode._focus = mode.View.point(Vector2(640, 420))
		mode._distance = 14.0
		mode._yaw = -0.3
		mode._update_camera(0)
		var key := "water:" + Color("c3dfeb").to_html()
		t._check(mode.view._materials.has(key) == (season == "winter"), "3D water is ice only in winter (%s)" % season)
		await t.process_frame
		if not output.is_empty():
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("water-3d-%s.png" % season))
