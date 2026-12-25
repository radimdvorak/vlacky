extends RefCounted
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")


static func run(t) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	world._traffic.set_process(false)
	world._roads.replace([PackedVector2Array([Vector2(120, 360), Vector2(700, 360)])])
	world._traffic.reconcile()
	var terminal := Main.BusTerminal.new()
	terminal.world = world
	world.add_child(terminal)
	t._check(terminal.place_near(Vector2(700, 360)), "Terminal render fixture snaps to road")
	world._features.append(terminal)
	t._check(not Geometry2D.triangulate_polygon(terminal.Art.outer()).is_empty() and not Geometry2D.triangulate_polygon(terminal.Art.island()).is_empty(), "Terminal pavement and island triangulate into real 3D surfaces")
	world._traffic.adopt_network()
	world._select_tool(Main.Toolbar.Action.BUS)
	world._place_car(Vector2(600, 373))
	var bus = world._cars[0]
	var first: Vector2 = bus.position
	for i in 800:
		world._traffic.step(1.0 / 60)
		if bus.dwell_remaining > 0: break
	t._check(bus.position.distance_to(first) > 200 and bus.dwell_remaining > 0, "Rendered bus actually drives to terminal berth")
	bus.stopped = true
	for spot in terminal.SEATS:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		terminal.add_child(person)
		person.position = spot
		world._cargo.append(person)
	Support.settle_animations(t)
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--terminal-renders="): output = arg.trim_prefix("--terminal-renders=")
	var bare_top := 0.0
	for season in ["spring", "summer", "autumn", "winter"]:
		if world.view_mode != null: world.view_mode.set_mode(0)
		world._set_season(season)
		world._select_tool(Main.Toolbar.Action.HAND)
		world._set_view_anchor(terminal.to_global(terminal.Art.CENTER), Vector2(640, 330), 1.7)
		await t.process_frame
		if not output.is_empty():
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("terminal-2d-%s.png" % season))
		world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
		await t._settle()
		var mode = world.view_mode
		mode._focus = mode.View.point(terminal.to_global(terminal.Art.CENTER))
		mode._distance = 8.5
		mode._yaw = -0.3
		mode._update_camera(0)
		var view = mode.view
		t._check(view.scenery.geometry.season == season and not view.model_lod.groves.is_empty(), "Terminal tree uses shared LOD batches in %s" % season)
		var count: Array = []
		for lod in 3:
			var template: Dictionary = view.model_lod.mesh("bus", bus.color, lod)
			count.append(template.mesh.surface_get_array_len(0))
		t._check(count[0] > count[1] and count[1] > count[2] and view.models[bus.get_instance_id()].has_meta("lod_color"), "Shared bus models have three decreasing LODs in %s" % season)
		var top: float = view.model_lod.mesh("bus", bus.color, 0).mesh.get_aabb().end.y
		if season == "spring": bare_top = top
		var live: Node3D = view.models[bus.get_instance_id()]
		var current: bool = live.get_child(0).mesh == view.model_lod.mesh("bus", bus.color, live.get_meta("lod_level")).mesh
		t._check(current and top <= 1.0 and (top > bare_top) == (season == "winter"), "The live bus wears the roof of %s inside its envelope" % season)
		for kind in ["bus", "truck"]:
			var within := true
			for lod in 3:
				within = within and view.model_lod.mesh(kind, bus.color, lod).mesh.surface_get_array_index_len(0) / 3 <= [3000, 900, 250][lod]
			t._check(within, "The %s keeps its triangle ceilings in %s" % [kind, season])
		var builds: int = view.geometry_builds
		world._traffic.step(1.0 / 60)
		view.sync()
		t._check(view.geometry_builds == builds, "Terminal waiting does not rebuild static scene")
		await t.process_frame
		if not output.is_empty():
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("terminal-3d-%s.png" % season))
