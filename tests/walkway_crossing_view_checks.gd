extends RefCounted
## Walkway crossings in 2D and 3D: zebra, board crossing, footbridge, their
## heights, winter colours and a still static world while figures and cars move.
const Support := preload("res://tests/test_support.gd")
const Main := preload("res://scripts/main.gd")
const View3D := preload("res://scripts/view3d/world_view.gd")
const Walkways := preload("res://scripts/walkways.gd")
const CrossingRules := preload("res://scripts/walkway_crossings.gd")
const State := preload("res://scripts/world_state.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const Action := Main.Toolbar.Action


static func run(t, renders := "") -> void:
	await _footbridge_limit_3d(t)
	await _lake_clip_lifecycle(t)
	await _oblique_zebra_3d(t, renders)
	t._world = await Support.fresh_world(t, t._world)
	# A previous scenario may have left the window culled for the 3D overlay only.
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var world = t._world
	var road := PackedVector2Array([Vector2(240, 420), Vector2(1040, 420)])
	world._roads.replace([road])
	world._streams.replace([PackedVector2Array([Vector2(560, 260), Vector2(560, 620)])])
	var curve := Curve2D.new()
	for i in 29: curve.add_point(Vector2(900, 240 + i * 5))
	var track := Main.Track.new()
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._refresh_station_stops()
	world._walkways.replace([
		PackedVector2Array([Vector2(760, 340), Vector2(760, 500)]),
		PackedVector2Array([Vector2(460, 530), Vector2(660, 530)]),
		PackedVector2Array([Vector2(875, 266.7), Vector2(925, 353.3)]),
	])
	world._traffic.adopt_network()
	t._check(world._walkways.crossings.roads.size() == 1, "3D scene keeps one zebra for the road crossing")
	t._check(world._walkways.crossings.rails.size() == 1, "3D scene keeps one board crossing over the rail")
	t._check(world._walkways.crossings.bridges.size() == 1, "3D scene keeps one footbridge over the stream")
	if world._walkways.crossings.roads.is_empty() or world._walkways.crossings.rails.is_empty():
		return
	t._check(absf(world._walkways.crossings.roads[0].axis.y) < 0.1, "The zebra axis follows the road direction")
	# The three heights are the contract with the road, the rail and the water.
	t._check(is_equal_approx(Walkways.ZEBRA_HEIGHT, View3D.ROAD_MARK_HEIGHT) and Walkways.ZEBRA_HEIGHT < View3D.FOREST_ROAD_HEIGHT, "Zebra shares the centre-line layer; the line is skipped across it")
	t._check(Walkways.RAIL_PLANK_HEIGHT < View3D.RAIL_HEAD_HEIGHT and Walkways.RAIL_PLANK_HEIGHT > View3D.RAIL_BED_HEIGHT, "Board deck sits just under the rail head and above the ballast")
	# A walking figure on the footbridge and the board crossing is lifted; the
	# waiting figure and the braking car must not rebuild the static world.
	var bridge_walker := _person(t, world, Vector2(560, 530), Vector2(640, 530))
	var board_walker := _person(t, world, Vector2(900, 310), Vector2(915, 336))
	var zebra_walker := _person(t, world, Vector2(760, 392), Vector2(760, 500))
	var rail_walker_ok: bool = world._walkways.rail_wait(Vector2(875, 267), Vector2(925, 353))
	t._check(not rail_walker_ok, "A still rail lets the figure approach the boards")
	world._place_car(Vector2(500, 433))
	var car = world._cars[0] if not world._cars.is_empty() else null
	if car != null: car.stopped = false
	for i in 240: world._traffic.step(1.0 / 60.0)
	t._check(car == null or car.position.x < 748.0, "The car waits before the zebra in the 3D scene")
	var lamp := Main.Lamp.new()
	lamp.world = world
	lamp.position = Vector2(700, 382)
	world.add_child(lamp)
	world._features.append(lamp)
	if not renders.is_empty():
		if world.view_mode != null and world.in_3d(): world._toolbar.activate(Action.VIEW_MAP)
		await t.process_frame
		for season in ["spring", "summer", "autumn", "winter"]:
			world._set_season(season)
			world._set_view_anchor(Vector2(700, 430), Vector2(640, 380), 1.0)
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(renders.path_join("walkway-crossings-2d-%s.png" % season))
	world._set_season("summer")
	world._toolbar.activate(Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	var view = mode.view
	mode.set_mode(1)
	mode._focus = mode.View.point(Vector2(700, 430))
	mode._distance = 15.0
	mode._yaw = 0.35
	mode._update_camera(0)
	await t.process_frame
	var zebra := _crossing_node(view, "zebra")
	var boards := _crossing_node(view, "boards")
	var deck := _crossing_node(view, "footbridge")
	t._check(zebra != null and boards != null and deck != null, "The 3D world builds one merged mesh for each derived crossing")
	if zebra != null:
		var heights := _vertex_heights(zebra)
		t._check(heights.size() > 0 and absf(heights[0] - Walkways.ZEBRA_HEIGHT) < 0.0005, "Zebra bars stay on their own flat layer")
	if boards != null:
		var heights := _vertex_heights(boards)
		t._check(heights.size() > 0 and absf(heights[0] - Walkways.RAIL_PLANK_HEIGHT) < 0.0005, "Board planks lie just under the rail head")
		var board_box: AABB = boards.mesh.get_aabb()
		t._check(board_box.size.z > 1.5 and board_box.size.x < 1.2, "Oblique board planks spread along the rail footprint")
		var rail_crossing: Dictionary = world._walkways.crossings.rails[0]
		var rail_axis: Vector2 = rail_crossing.axis
		var rail_across := rail_axis.orthogonal()
		var on_edge := 0
		for vertex in boards.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var at := Vector2(vertex.x / View3D.SCALE, vertex.z / View3D.SCALE)
			var local: Vector2 = at - rail_crossing.point
			var u: float = local.dot(rail_axis) - local.dot(rail_across) * rail_crossing.shift
			if absf(absf(u) - rail_crossing.half) < 0.02: on_edge += 1
		t._check(on_edge > 0, "Oblique plank corners follow the sheared deck edge")
	if deck != null:
		var heights := _vertex_heights(deck)
		heights.sort()
		t._check(heights.size() > 0 and heights[-1] > 0.05 and heights[0] < 0.01, "The footbridge deck rises from the banks over the water")
		t._check(heights.size() <= CrossingRules.MAX_DRAW_PLANKS * 6, "Footbridge planks stay within the 3D vertex budget")
		var deck_box: AABB = deck.mesh.get_aabb()
		t._check(absf(deck_box.size.z - world._walkways.crossings.bridges[0].width * View3D.SCALE) < 0.03, "The 3D footbridge keeps the real map width")
	var posts := _crossing_batch(view, "walkway_crossing_posts")
	var rails := _crossing_batch(view, "walkway_crossing_handrails")
	var bridge_z: float = 530.0 * View3D.SCALE
	var post_span := _batch_z_span(posts) if posts != null else Vector2.ZERO
	var rail_span := _batch_z_span(rails) if rails != null else Vector2.ZERO
	t._check(posts != null and absf((post_span.x + post_span.y) * 0.5 - bridge_z) < 0.03 and post_span.y - post_span.x > 0.4, "Footbridge posts stand in two symmetric rows")
	t._check(rails != null and absf((rail_span.x + rail_span.y) * 0.5 - bridge_z) < 0.03 and rail_span.y - rail_span.x > 0.4, "Both handrails follow the deck symmetrically")
	if zebra != null:
		var zebra_box: AABB = zebra.mesh.get_aabb()
		t._check(zebra_box.size.x < 0.5 and zebra_box.size.z > 0.7, "Zebra bars run along the road, repeated across its width")
	# Walkway soil is cut away under streams and lakes, not only under roads.
	var fake := State.Geometry.new()
	fake.walkways = [PackedVector2Array([Vector2(400, 300), Vector2(800, 300)])]
	fake.streams = [PackedVector2Array([Vector2(600, 200), Vector2(600, 400)])]
	fake.lakes = [PackedVector2Array([Vector2(450, 350), Vector2(550, 350), Vector2(550, 460), Vector2(450, 460)])]
	var pieces: Array = view._walkway_polygons(fake)
	t._check(not pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(600, 300), polygon)) and not pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(500, 400), polygon)) and pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(420, 300), polygon)), "Footpath soil is clipped under stream and lake water")
	# The walking height reaches the 3D figure on both decks.
	view.sync()
	var bridge_pose = _payload(view, bridge_walker)
	t._check(bridge_pose != null and bridge_pose.position.y > 0.05, "A figure on the footbridge stands on the planks, not in the water")
	var board_pose = _payload(view, board_walker)
	t._check(board_pose != null and board_pose.position.y > 0.13, "A figure on the board crossing stands on the boards")
	var builds: int = view.geometry_builds
	for i in 60: world._traffic.step(1.0 / 60.0)
	Support.advance_animations(t, 0.5)
	view.sync()
	t._check(view.geometry_builds == builds, "Walking figures, waiting cars and crossing decks never rebuild the static 3D world")
	if not renders.is_empty():
		for season in ["spring", "summer", "autumn", "winter"]:
			world._set_season(season)
			world.world_state.notify_edited()
			await view.ensure_built(world.world_state, true)
			await t._settle()
			mode._focus = mode.View.point(Vector2(700, 430))
			mode._distance = 15.0
			mode._yaw = 0.35
			mode._update_camera(0)
			await t.process_frame
			t._check(_crossing_node(view, "zebra") != null and _crossing_node(view, "boards") != null and _crossing_node(view, "footbridge") != null, "All three crossing meshes are rebuilt in %s" % season)
			if season == "winter":
				var winter_zebra: MeshInstance3D = _crossing_node(view, "zebra")
				# The lamp light bake moves the shared material onto the mesh surface.
				var surface_material: Material = winter_zebra.material_override if winter_zebra != null and winter_zebra.material_override != null else (winter_zebra.mesh.surface_get_material(0) if winter_zebra != null and winter_zebra.mesh != null else null)
				t._check(is_instance_valid(winter_zebra) and surface_material is StandardMaterial3D and surface_material.albedo_color.is_equal_approx(Color("e7edee")), "Winter zebra is softly snow-toned but still drawn")
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(renders.path_join("walkway-crossings-3d-%s.png" % season))
		world._set_season("summer")
		world.world_state.notify_edited()
		await view.ensure_built(world.world_state, true)
		await t._settle()
		world._set_evening(true)
		view.sync()
		mode._focus = mode.View.point(Vector2(720, 415))
		mode._distance = 7.0
		mode._yaw = 0.35
		mode._update_camera(0)
		await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(renders.path_join("walkway-crossings-evening-3d.png"))
		world._set_evening(false)
		view.sync()
		# Low and close: the board planks and the zebra under the lamp.
		mode._focus = mode.View.point(Vector2(790, 410))
		mode._distance = 4.0
		mode._yaw = 1.1
		mode._update_camera(0)
		await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(renders.path_join("walkway-crossings-close-3d.png"))
	if world.has_method("_return_to_railway"): world._return_to_railway()


static func _footbridge_limit_3d(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	var world = t._world
	world._streams.replace([PackedVector2Array([Vector2(0, 400), Vector2(20000, 400)])])
	world._walkways.replace([PackedVector2Array([Vector2(0, 400), Vector2(20000, 400)])])
	t._check(world._walkways.crossings.bridges.is_empty(), "A parallel stream does not make a 2D kilometre footbridge")
	world._toolbar.activate(Action.VIEW_3D)
	await t._settle()
	while world.view_mode.preparing or world.view_mode._notice.visible: await t.process_frame
	t._check(_crossing_node(world.view_mode.view, "footbridge") == null, "A parallel stream does not build a 3D kilometre footbridge")
	world._toolbar.activate(Action.VIEW_MAP)


static func _lake_clip_lifecycle(t) -> void:
	t._world = await Support.fresh_world(t, t._world, true)
	var world = t._world
	var lake := PackedVector2Array([Vector2(350, 300), Vector2(550, 300), Vector2(550, 460), Vector2(350, 460)])
	var path := PackedVector2Array([Vector2(300, 380), Vector2(600, 380)])
	var before := Main.HistoryState.capture(world)
	world._action_before = before
	world._streams.lakes.append(lake)
	world._streams.refresh()
	world._walkways.paths.append(path)
	world._walkways.refresh()
	world.world_state.notify_edited()
	world._commit_object_action()
	t._check(world._walkways.route(Vector2(300, 380), Vector2(600, 380), 40.0, 40.0).is_empty(), "A path through a new lake is cut in the walk graph")
	world._toolbar.activate(Action.VIEW_3D)
	await t._settle()
	while world.view_mode.preparing or world.view_mode._notice.visible: await t.process_frame
	var view = world.view_mode.view
	var pieces: Array = view._walkway_polygons(world.world_state.read_geometry())
	t._check(not pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(450, 380), polygon)), "The 3D walkway is clipped under the real lake surface")
	t._check(pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(310, 380), polygon)), "The dry shore of the lake keeps its walkway")
	# The eraser cuts the path; the water part stays out of the built geometry.
	world._walkways.erase(Vector2(450, 380), Vector2(450, 380), 40.0)
	world._walkways.refresh()
	world.world_state.notify_edited()
	await view.ensure_built(world.world_state, true)
	var erased: Array = view._walkway_polygons(world.world_state.read_geometry())
	t._check(world._walkways.paths.size() >= 2 and not erased.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(450, 380), polygon)), "After the eraser the lake stay dry and the footpath is split")
	# Undo/redo and a saved world must restore the same clipped geometry.
	world._undo_last_track()
	await view.ensure_built(world.world_state, true)
	t._check(world._walkways.paths.is_empty() and world._streams.lakes.is_empty(), "Undo removes the lake and its path")
	world._redo_last_action()
	await view.ensure_built(world.world_state, true)
	var redone: Array = view._walkway_polygons(world.world_state.read_geometry())
	t._check(world._walkways.paths.size() == 1 and not redone.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(450, 380), polygon)), "Redo restores the path and the lake clipping")
	var data := Main.WorldStore.capture(world)
	Main.WorldStore.restore(world, data)
	await view.ensure_built(world.world_state, true)
	var loaded: Array = view._walkway_polygons(world.world_state.read_geometry())
	t._check(world._walkways.paths.size() == 1 and not loaded.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(450, 380), polygon)), "A loaded old world keeps the lake clipping")
	world._toolbar.activate(Action.VIEW_MAP)


static func _person(t, world, at: Vector2, target: Vector2) -> Main.Cargo:
	var person := Main.Cargo.new()
	person.character_kind = "person"
	world._cargo_layer.add_child(person)
	person.place(world._cargo_layer, at, false)
	world._cargo.append(person)
	person.walk_goal = {"node": null, "slot": "door"}
	person.walk_to(target, 30.0)
	world._walks._walkers.append(person)
	return person


static func _oblique_zebra_3d(t, renders := "") -> void:
	t._world = await Support.fresh_world(t, t._world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var world = t._world
	world._roads.replace([PackedVector2Array([Vector2(240, 420), Vector2(1040, 420)])])
	world._walkways.replace([PackedVector2Array([Vector2(560, 340), Vector2(720, 500)])])
	world._traffic.adopt_network()
	t._check(world._walkways.crossings.roads.size() == 1, "Oblique 3D check creates one road zebra")
	if world._walkways.crossings.roads.is_empty(): return
	var crossing: Dictionary = world._walkways.crossings.roads[0]
	if not renders.is_empty():
		world._set_season("summer")
		world._set_view_anchor(Vector2(640, 420), Vector2(640, 380), 2.5)
		await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(renders.path_join("oblique-zebra-2d.png"))
	world._toolbar.activate(Action.VIEW_3D)
	await t._settle()
	var view = world.view_mode.view
	var zebra := _crossing_node(view, "zebra")
	t._check(zebra != null, "Oblique zebra builds a 3D mesh")
	if zebra != null:
		var axis: Vector2 = crossing.axis
		var normal := axis.orthogonal()
		var box: AABB = zebra.mesh.get_aabb()
		var expected_x: float = (crossing.half * 2.0 + absf(crossing.shift) * CrossingRules.ZEBRA_SPAN) * View3D.SCALE
		t._check(absf(box.size.x - expected_x) < 0.05, "3D oblique zebra bars step along the road to match the crossing shift")
		var on_step := 0
		for vertex in zebra.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var at := Vector2(vertex.x / View3D.SCALE, vertex.z / View3D.SCALE)
			var local: Vector2 = at - crossing.point
			var across: float = local.dot(normal)
			var stripe_center_across: float = roundf((across + CrossingRules.ZEBRA_SPAN * 0.5) / (CrossingRules.ZEBRA_STRIPE + CrossingRules.ZEBRA_GAP)) * (CrossingRules.ZEBRA_STRIPE + CrossingRules.ZEBRA_GAP) - CrossingRules.ZEBRA_SPAN * 0.5
			var u: float = local.dot(axis) - stripe_center_across * crossing.shift
			if absf(absf(u) - crossing.half) < 0.05: on_step += 1
		t._check(on_step >= CrossingRules.ZEBRA_COUNT * 4, "Each 3D oblique zebra stripe aligns with the sheared walkway edges")
	if not renders.is_empty():
		var mode = world.view_mode
		mode.set_mode(1)
		mode._focus = mode.View.point(Vector2(640, 420))
		mode._distance = 6.0
		mode._yaw = 0.25
		mode._update_camera(0)
		await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(renders.path_join("oblique-zebra-3d.png"))


static func _crossing_node(view, kind: String) -> MeshInstance3D:
	for child in view.static_root.get_children():
		if child is MeshInstance3D and child.get_meta("walkway_crossing", "") == kind: return child
	return null


static func _crossing_batch(view, key: String) -> MultiMeshInstance3D:
	for child in view.static_root.get_children():
		if child is MultiMeshInstance3D and child.has_meta(key): return child
	return null


## Authored z span of a box batch, for the two rows of a footbridge.
static func _batch_z_span(node: MultiMeshInstance3D) -> Vector2:
	return node.get_meta("batch_z_span", Vector2.ZERO)


static func _vertex_heights(node) -> Array:
	var heights: Array = []
	var arrays: Array = node.mesh.surface_get_arrays(0)
	for vertex in arrays[Mesh.ARRAY_VERTEX]: heights.append(vertex.y)
	return heights


static func _payload(view, item) -> Node3D:
	return view.payloads.get(item.get_instance_id())
