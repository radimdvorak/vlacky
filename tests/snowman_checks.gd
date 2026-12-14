extends RefCounted
## The built snowman: offered in the places menu in winter only, built, carried, turned and trashed
## like a lamp, saved and undone, leaned and chimed in winter whatever the Christmas mode, and shown
## in 2D and 3D in all four seasons. `--snowman-renders=<dir>` writes the 2D and 3D pictures per season.

const Support := preload("res://tests/test_support.gd")
const Main := preload("res://scripts/main.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const SnowmanModels := preload("res://scripts/view3d/snowman_models.gd")
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const Action := Main.Toolbar.Action
const SEASONS := ["spring", "summer", "autumn", "winter"]


## A press, a move and a release at world points through the real input path.
static func _gesture(world, from: Vector2, to: Vector2) -> void:
	var canvas: Transform2D = world.get_canvas_transform()
	world._begin_interaction(0, canvas * from)
	world._move_interaction(0, canvas * to)
	world._end_interaction(0, canvas * to)


## 2D: the menu button, building, undo and redo, aids, carrying, trash, turning, the save round trip and the tap.
static func building(tree, check: Callable) -> void:
	var world = await Support.fresh_world(tree, tree._world, true)
	tree._world = world
	world.set_calendar_month(1)  # January: the Christmas mode is not offered, so the snowman must stand on its own.
	world._set_season("winter")
	var toolbar = world._toolbar
	check.call(toolbar._buttons[Action.SNOWMAN].visible and Main.Toolbar.group_of(Action.SNOWMAN) == Action.PLACES, "In winter the snowman is offered in the places menu")
	world._set_season("summer")
	check.call(not toolbar._buttons[Action.SNOWMAN].visible and not toolbar.group_options(Action.PLACES).is_empty(), "Outside winter the snowman button is hidden")
	world._set_season("winter")
	world._select_tool(Action.SNOWMAN)
	check.call(world._tool == Action.SNOWMAN and toolbar._buttons[Action.SNOWMAN].visible, "The snowman tool can be chosen in winter")
	var spot := Vector2(640, 400)
	_gesture(world, spot, spot)
	check.call(world._features.size() == 1 and world._features[0] is Main.Snowman and world._features[0].kind == "snowman", "A tap builds one snowman")
	if world._features.is_empty(): return
	var snowman = world._features[0]
	check.call(snowman.has_snowman() and not snowman.creates_water, "The built snowman stands in winter and creates no water")
	world._undo_last_track()
	check.call(world._features.is_empty(), "Undo removes the snowman")
	world._redo_last_action()
	check.call(world._features.size() == 1 and world._features[0] == snowman, "Redo restores the same snowman")

	world._select_tool(Action.HAND)

	# The grid snaps a snowman to its points; the magnet lies it beside a road like a lamp, one at a time.
	world._select_tool(Action.SNOWMAN)
	toolbar.grid_enabled = true
	var gridded := Vector2(760.3, 401.7)
	_gesture(world, gridded, gridded)
	toolbar.grid_enabled = false
	var grid_snowman = world._features.back()
	check.call(world._features.size() == 2 and grid_snowman.position.is_equal_approx(world._grid_point(grid_snowman.position)), "With the grid a snowman lands on a grid point")
	world._undo_last_track()
	check.call(world._features.size() == 1 and world._features[0] == snowman, "Undo removes only the gridded snowman")
	world._roads.replace([PackedVector2Array([Vector2(200, 300), Vector2(1100, 300)])])
	world._select_tool(Action.SNOWMAN)
	toolbar.magnet_enabled = true
	_gesture(world, Vector2(640, 330), Vector2(640, 330))
	toolbar.magnet_enabled = false
	var beside = world._features.back()
	check.call(world._features.size() == 2 and is_equal_approx(beside.position.y, 340) and is_equal_approx(beside.position.x, 640), "With the magnet a snowman stands beside the road, outside the carriageway")
	world._undo_last_track()
	world._roads.replace([])
	world._select_tool(Action.HAND)

	# Turning with the normal rotation handle, then undo.
	world._house_rotation.clear_selection()
	world._house_rotation.select_house(snowman)
	var turn: float = snowman.rotation
	var handle: Vector2 = world._house_rotation.handle_position()
	_gesture(world, handle, handle)
	check.call(not is_equal_approx(turn, snowman.rotation), "A snowman turns with the rotation handle")
	world._undo_last_track()
	check.call(is_equal_approx(turn, snowman.rotation), "Undo restores the snowman's turn")
	world._house_rotation.clear_selection()

	# A tap leans a standing snowman and rings its soft chime, without carrying it.
	var bells: int = world._soundscape.chimes
	var before: Vector2 = snowman.position
	var at: Vector2 = snowman.position + Vector2(0, -12)
	_gesture(world, at, at)
	check.call(snowman.position.is_equal_approx(before) and world._soundscape.chimes == bells + 1, "A tap on the standing snowman rings a chime without carrying it, with the Christmas mode off")
	Support.advance_animations(tree, 0.3)
	check.call(absf(snowman.snow_sway) > 0.001, "The snowman leans while it sways")
	Support.settle_animations(tree)
	check.call(is_zero_approx(snowman.snow_sway), "The snowman settles upright")

	# A drag carries it like a lamp: one undo step, and the same snowman again.
	_gesture(world, at, at + Vector2(160, 0))
	check.call(snowman.position.distance_to(before + Vector2(160, 0)) < 1.5 and world._features.size() == 1, "Hand carries the snowman to a new spot")
	world._undo_last_track()
	check.call(snowman.position.is_equal_approx(before), "Undo puts the snowman back")

	# Dragged into the trash, the snowman goes; undo brings it back.
	var trash: Vector2 = toolbar._remove.get_global_rect().get_center()
	world._begin_interaction(0, world.get_canvas_transform() * at)
	world._move_interaction(0, trash)
	world._end_interaction(0, trash)
	check.call(world._features.is_empty(), "A snowman can be carried into the trash")
	world._undo_last_track()
	check.call(world._features.size() == 1 and world._features[0] == snowman, "Undo restores a trashed snowman")

	# The save round trip, and the validator refusing a snowman with an unknown look.
	var snapshot := Main.WorldStore.capture(world)
	check.call(Main.WorldStore.validate(snapshot), "Saved snowmen pass world validation")
	var broken: Dictionary = snapshot.duplicate(true)
	for record in broken.features:
		if record.kind == "snowman": record.variant = 7
	check.call(not Main.WorldStore.validate(broken), "A snowman with an unknown look fails world validation")
	world = await Support.fresh_world(tree, world, true)
	tree._world = world
	Main.WorldStore.restore(world, snapshot)
	check.call(world._features.size() == 1 and world._features[0] is Main.Snowman and world._features[0].kind == "snowman", "Loading restores a real snowman object")
	check.call(Main.WorldStore.capture(world).features == snapshot.features, "Snowman positions and turns survive a save and load")

	# In 2D the snowman stands in winter only; spring, summer and autumn leave its melt or its hat and carrot.
	for season in SEASONS:
		world._set_season(season)
		await tree.process_frame
		check.call(world._features[0].has_snowman() == (season == "winter") and world._features[0].is_visible_in_tree(), "2D %s: the snowman %s" % [season, "stands" if season == "winter" else "is melted or only its hat and carrot remain"])

	# Leaving winter drops the snowman tool back to Hand; the places menu keeps no snowman after it.
	world._set_season("winter")
	world._select_tool(Action.SNOWMAN)
	world._set_season("autumn")
	check.call(world._tool == Action.HAND and world._toolbar._group_last[Action.PLACES] != Action.SNOWMAN and not world._toolbar._buttons[Action.SNOWMAN].visible, "Leaving winter drops the snowman tool back to Hand and hides the button")


## A built snowman standing where the Christmas snowman stands: the tap greets
## the built one (it leans and chimes) and a drag carries it, instead of the
## Christmas greeting swallowing the press (nightly snowman_tap_still).
static func christmas_overlap(tree, check: Callable) -> void:
	var world = await Support.fresh_world(tree, tree._world)
	tree._world = world
	world.set_simulation_paused(false)
	world.set_calendar_month(12)
	world._set_season("winter")
	world._set_christmas(true)
	await tree.process_frame
	world._select_tool(Action.COTTAGE)
	_gesture(world, Vector2(400, 400), Vector2(400, 400))
	world._select_tool(Action.HAND)
	var cottage = world._features.filter(func(feature): return feature.kind == "cottage").back()
	check.call(cottage != null and cottage.has_snowman(), "The overlap check places a cottage with its Christmas snowman")
	if cottage == null: return
	var spot: Vector2 = cottage.to_global(cottage.snowman_local())
	world._select_tool(Action.SNOWMAN)
	_gesture(world, spot, spot)
	world._select_tool(Action.HAND)
	var built = world._features.filter(func(feature): return feature.kind == "snowman").back()
	check.call(built != null and built.position.distance_to(spot) < 2.0, "A built snowman can stand where the Christmas snowman stands")
	if built == null: return
	var bells: int = world._soundscape.chimes
	var at: Vector2 = spot + Vector2(0, -12)
	_gesture(world, at, at)
	check.call(built.position.distance_to(spot) < 2.0 and world._soundscape.chimes == bells + 1, "A tap on the built snowman beside the Christmas one rings and does not carry it")
	Support.advance_animations(tree, 0.3)
	check.call(absf(built.snow_sway) > 0.001, "The built snowman leans, not only its Christmas neighbour")
	Support.settle_animations(tree)
	# At the cottage's front corner the press hits the cottage, the Christmas
	# snowman and the built one alike; the built one must still take it.
	var edge: Vector2 = cottage.to_global(Vector2(48, 25))
	bells = world._soundscape.chimes
	_gesture(world, edge, edge)
	check.call(built.position.distance_to(spot) < 2.0 and world._soundscape.chimes == bells + 1, "A tap on the cottage corner over both snowmen rings for the built one")
	Support.advance_animations(tree, 0.3)
	check.call(absf(built.snow_sway) > 0.001, "The built snowman leans at the overlapped corner tap too")
	Support.settle_animations(tree)
	_gesture(world, edge, edge + Vector2(160, 0))
	check.call(built.position.distance_to(spot + Vector2(160, 0)) < 2.0, "A drag from the overlapped corner carries the built snowman away")


## 3D: the snowman in each season, shared meshes, distance detail, the tap and the lean.
static func view(tree, check: Callable) -> void:
	var world = await Support.fresh_world(tree, tree._world)
	tree._world = world
	world.set_calendar_month(1)
	world._set_season("winter")
	var snowman := Main.Snowman.new()
	snowman.world = world
	snowman.position = Vector2(600, 340)
	world.add_child(snowman)
	world._features.append(snowman)
	var view := WorldView.new()
	view.model_lod_enabled = true
	world.add_child(view)
	for season in SEASONS:
		world._set_season(season)
		await view.rebuild(world.world_state)
		view.sync()
		var nodes := _built_nodes(view)
		check.call(nodes.size() == 1, "%s: the built snowman is one 3D node" % season)
		if nodes.size() != 1: continue
		var node: Node3D = nodes[0]
		var expected: Mesh = SnowmanModels.standing() if season == "winter" else (SnowmanModels.remains() if season == "summer" else SnowmanModels.melt())
		check.call(node.mesh == expected, "%s: the shared mesh of the season is used" % season)
		check.call(node.get_meta("distance_detail", false) and not node.has_meta("christmas") and node.visibility_range_end > 0.0, "%s: the snowman hides with the far details and is not a Christmas decoration" % season)
		var body: Vector3 = node.global_position + Vector3(0, 0.45, 0)
		var tapped: Node3D = view.snowman_at(body + Vector3(0, 0, 4), Vector3(0, 0, -1))
		check.call((tapped == node) == (season == "winter"), "%s: a 3D tap finds the snowman only while it stands" % season)
		if season == "winter":
			view.wobble_snowman(node)
			Support.advance_animations(tree, 0.3)
			check.call(absf(node.rotation.z) > 0.001, "The 3D snowman leans in winter")
			Support.settle_animations(tree)
			check.call(is_zero_approx(node.rotation.z), "The 3D snowman settles upright")


## Every built snowman node in the static scenery: the standing, melted and summer models.
static func _built_nodes(view) -> Array:
	var found: Array = []
	for node in view.static_root.get_children():
		if node is MeshInstance3D and node.mesh in [SnowmanModels.standing(), SnowmanModels.melt(), SnowmanModels.remains()]: found.append(node)
	return found


## Pictures of one built snowman per season, in 2D and 3D, written to `output`.
static func renders(tree, output: String) -> void:
	var world = await Support.fresh_world(tree, tree._world)
	tree._world = world
	world.set_calendar_month(1)
	world._toolbar.close_menus()
	for at in [Vector2(560, 400), Vector2(720, 400)]:
		var snowman := Main.Snowman.new()
		snowman.world = world
		snowman.position = at
		world.add_child(snowman)
		world._features.append(snowman)
	world._set_view_anchor(Vector2(640, 400), Vector2(640, 360), 1.0)
	for season in SEASONS:
		world._set_season(season)
		world._toolbar.activate(Action.VIEW_MAP)
		await tree.process_frame
		Support.advance_animations(tree, 2.0)
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png(output.path_join("snowman-2d-%s.png" % season))
		# The places menu: the snowman button shows in winter only.
		world._toolbar.activate(Action.PLACES)
		for i in 4: await tree.process_frame
		tree.root.get_texture().get_image().save_png(output.path_join("snowman-places-%s.png" % season))
		world._toolbar.close_menus()
		world._toolbar.activate(Action.VIEW_3D)
		for i in 6: await tree.process_frame
		var mode = world.view_mode
		mode._focus = mode.View.point(Vector2(640, 400))
		mode._distance = 4.0
		mode._yaw = 0.0
		mode._update_camera(0)
		for i in 6: await tree.process_frame
		Support.advance_animations(tree, 2.0)
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png(output.path_join("snowman-3d-%s.png" % season))
		world._toolbar.activate(Action.VIEW_MAP)
		await tree.process_frame
