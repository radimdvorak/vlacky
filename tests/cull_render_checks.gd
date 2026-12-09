extends RefCounted
## Maintenance VI-B1: the 2D drawing of live world nodes is skipped while the 3D
## view culls the map. The nodes keep simulating, the view redraws them once when
## the map returns. Checks the A/B switches, the skipped-draw counters and the
## group recovery after edits, undo/redo and a replaced world.

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const Playground := preload("res://scripts/playground.gd")
const PlaygroundArt := preload("res://scripts/playground_art.gd")
const Boat := preload("res://scripts/boat.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
const PerfFixes := preload("res://experiments/view3d/perf_fixes.gd")
const Action := Main.Toolbar.Action


static func run(t, _output := "") -> void:
	# The previous view checks may leave the 3D view open; the fixture starts on the map.
	if t._world != null and t._world.in_3d(): await t._leave_to_map(t._world._toolbar)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	await _playground(t)
	await _boat(t)
	PerfFixes.reset()


static func _playground(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	var world = t._world
	world._select_tool(Action.PLAYGROUND)
	world._begin_feature(Vector2(560, 340))
	world._finish_feature()
	world._clear_press()
	var park = world._features[0]
	var rider := Main.Cargo.new()
	rider.character_kind = "person"
	rider.person_color = Color("cf825b")
	world._cargo_layer.add_child(rider)
	world._cargo.append(rider)
	park.attach(rider, "swing")
	park.swing_angle = 0.35
	park.swing_speed = 0.4
	park.set_process(false)
	for i in 2: await t.process_frame
	PlaygroundArt.skipped_draws = 0
	var drawn_before: int = PlaygroundArt.drawn
	park.queue_redraw()
	for i in 2: await t.process_frame
	t._check(PlaygroundArt.skipped_draws == 0 and PlaygroundArt.drawn > drawn_before, "The playground draws in the 2D map")

	# In 3D the yard keeps its state but skips the costly 2D tessellation.
	PlaygroundArt.skipped_draws = 0
	drawn_before = PlaygroundArt.drawn
	await t._enter_prepared_3d(t._world._toolbar)
	t._check(world.in_3d(), "The playground fixture enters the 3D view")
	world.simulation_paused = true
	park.refresh()
	for i in 3: await t.process_frame
	t._check(park.is_in_group(Playground.CULLED_DRAWS) and PlaygroundArt.skipped_draws > 0 and PlaygroundArt.drawn == drawn_before,
		"The playground skips its 2D drawing while culled")
	t._check(park.swing_angle == 0.35 and rider.get_parent() == park and rider.is_visible_in_tree(), "The culled yard keeps its swing state and passenger")

	# The benchmark switch turns the skip off for an A/B run.
	PerfFixes.apply("0")
	PlaygroundArt.skipped_draws = 0
	var off_before: int = PlaygroundArt.drawn
	park.refresh()
	for i in 3: await t.process_frame
	t._check(PlaygroundArt.skipped_draws == 0 and PlaygroundArt.drawn > off_before, "With B1A off the playground draws even while culled")
	PerfFixes.reset()

	# A season, Christmas and evening change made in 3D reaches the single redraw
	# when the map returns; the yard is never drawn from a stale cached state.
	world.set_calendar_month(12)
	world._set_season("winter")
	world._set_christmas(true)
	world._set_evening(true)
	PlaygroundArt.skipped_draws = 0
	park.refresh()
	for i in 3: await t.process_frame
	t._check(PlaygroundArt.skipped_draws > 0, "Winter, Christmas and evening changes are skipped in 3D")
	var drawn_in_3d: int = PlaygroundArt.drawn
	await t._leave_to_map(t._world._toolbar)
	for i in 3: await t.process_frame
	t._check(PlaygroundArt.drawn > drawn_in_3d and not park.is_in_group(Playground.CULLED_DRAWS), "Returning to 2D redraws the winter yard once")
	world._set_evening(false)
	world._set_christmas(false)
	world._set_season("summer")
	world.set_calendar_month(0)

	# Repeated live switches draw the current swing angle every time.
	for cycle in 3:
		await t._enter_prepared_3d(t._world._toolbar)
		world.simulation_paused = true
		world._set_season(["winter", "autumn", "spring"][cycle])
		park.swing_angle = 0.1 * (cycle + 1)
		park.refresh()
		for i in 2: await t.process_frame
		var skipped_cycle: int = PlaygroundArt.skipped_draws
		var drawn_cycle: int = PlaygroundArt.drawn
		await t._leave_to_map(t._world._toolbar)
		for i in 3: await t.process_frame
		t._check(skipped_cycle > 0 and not park.is_in_group(Playground.CULLED_DRAWS) and PlaygroundArt.drawn > drawn_cycle,
			"2D/3D cycle %d redraws the yard at its current state" % (cycle + 1))

	# Building in 3D: the new yard registers itself for the single return redraw.
	await t._enter_prepared_3d(t._world._toolbar)
	world.simulation_paused = true
	drawn_in_3d = PlaygroundArt.drawn
	world._select_tool(Action.PLAYGROUND)
	world._begin_feature(Vector2(980, 220))
	world._finish_feature()
	world._clear_press()
	for i in 3: await t.process_frame
	var yards: Array = world._features.filter(func(feature): return feature.kind == "playground")
	var built = yards[-1] if not yards.is_empty() else null
	t._check(yards.size() == 2 and built != null and built.is_in_group(Playground.CULLED_DRAWS) and PlaygroundArt.drawn == drawn_in_3d,
		"A yard built in 3D skips its drawing and queues for the return")
	await t._leave_to_map(t._world._toolbar)
	for i in 3: await t.process_frame
	t._check(PlaygroundArt.drawn > drawn_in_3d and not built.is_in_group(Playground.CULLED_DRAWS), "The yard built in 3D draws when the map returns")

	# Moving and undo/redo in 3D keep the group clean and redraw the live object.
	await t._enter_prepared_3d(t._world._toolbar)
	world.simulation_paused = true
	park.position += Vector2(40, 20)
	park.refresh()
	for i in 2: await t.process_frame
	t._check(park.is_in_group(Playground.CULLED_DRAWS), "A yard moved in 3D stays queued for the return")
	world._undo_last_track()
	for i in 2: await t.process_frame
	world._redo_last_action()
	for i in 2: await t.process_frame
	drawn_in_3d = PlaygroundArt.drawn
	await t._leave_to_map(t._world._toolbar)
	for i in 3: await t.process_frame
	yards = world._features.filter(func(feature): return feature.kind == "playground")
	park = yards[0] if not yards.is_empty() else null
	t._check(park != null and park.visible and PlaygroundArt.drawn > drawn_in_3d, "Undo and redo of a yard in 3D leave a visible yard that draws on the map")

	# Reset in 3D clears the world; the old group members must not break the return.
	await t._enter_prepared_3d(t._world._toolbar)
	world.simulation_paused = true
	world._reset_world()
	for i in 3: await t.process_frame
	t._check(world._features.is_empty(), "Reset in 3D clears the world")
	var skipped_before_return: int = PlaygroundArt.skipped_draws
	await t._leave_to_map(t._world._toolbar)
	for i in 3: await t.process_frame
	t._check(world._features.is_empty() and PlaygroundArt.skipped_draws == skipped_before_return, "The map after a 3D reset has no yard left to draw")

	# Replacing the whole world (load/reset from outside) frees grouped yards.
	await t._enter_prepared_3d(t._world._toolbar)
	world._select_tool(Action.PLAYGROUND)
	world._begin_feature(Vector2(560, 340))
	world._finish_feature()
	world._clear_press()
	for i in 3: await t.process_frame
	t._check(PlaygroundArt.skipped_draws > 0, "A yard built before the world is replaced is culled")
	var tree = world.get_tree()
	t._world = await Support.fresh_world(t, world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	t._check(tree.get_nodes_in_group(Playground.CULLED_DRAWS).is_empty(), "Replacing the world leaves no stale yard in the cull group")


static func _boat(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var world = t._world
	var shore := PackedVector2Array()
	var second := PackedVector2Array()
	for i in 40:
		shore.append(Vector2(640, 380) + Vector2.from_angle(TAU * i / 40) * Vector2(210, 140))
		second.append(Vector2(1100, 560) + Vector2.from_angle(TAU * i / 40) * Vector2(110, 80))
	world._streams.lakes = [shore, second]
	world._streams.refresh()
	world._select_tool(Action.BOAT)
	world._place_boat(Vector2(640, 380))
	var boat = world._boats[0]
	boat.set_process(false)
	boat.toggle_mode()
	for i in 30: boat._process(0.1)
	t._check(boat.sailing() and boat.wake_visible, "The boat sails with a wake in 2D")
	BoatArt.skipped_draws = 0
	var drawn_before: int = BoatArt.drawn
	boat.queue_redraw()
	for i in 2: await t.process_frame
	t._check(BoatArt.skipped_draws == 0 and BoatArt.drawn > drawn_before, "The boat draws in the 2D map")

	# The 2D hull is culled in 3D, but the boat keeps sailing and the 3D wake
	# still reads its live phase and bend.
	BoatArt.skipped_draws = 0
	drawn_before = BoatArt.drawn
	await t._enter_prepared_3d(t._world._toolbar)
	for i in 30: boat._process(0.1)
	boat.queue_redraw()
	for i in 2: await t.process_frame
	t._check(boat.is_in_group(Boat.CULLED_DRAWS) and BoatArt.skipped_draws > 0 and BoatArt.drawn == drawn_before,
		"The boat skips its 2D drawing while culled")
	var pose = _boat_pose(world, boat)
	t._check(pose != null and pose.wake == boat.wake_visible and pose.wake_phase == boat.wake_phase and is_equal_approx(pose.wake_bend, boat.wake_bend) and pose.sailing,
		"The 3D wake reads the live boat while its 2D drawing is skipped")

	# A/B switch.
	PerfFixes.apply("0")
	BoatArt.skipped_draws = 0
	var off_before: int = BoatArt.drawn
	boat.queue_redraw()
	for i in 3: await t.process_frame
	t._check(BoatArt.skipped_draws == 0 and BoatArt.drawn > off_before, "With B1B off the boat draws even while culled")
	PerfFixes.reset()

	# Winter ice in 3D: the boat keeps its pose and draws its snow hull once on return.
	world._set_season("winter")
	for i in 5: boat._process(0.1)
	BoatArt.skipped_draws = 0
	boat.queue_redraw()
	for i in 2: await t.process_frame
	t._check(boat.frozen and not boat.wake_visible and BoatArt.skipped_draws > 0, "A frozen boat skips its winter 2D drawing in 3D")
	var drawn_3d: int = BoatArt.drawn
	await t._leave_to_map(t._world._toolbar)
	for i in 3: await t.process_frame
	t._check(BoatArt.drawn > drawn_3d and not boat.is_in_group(Boat.CULLED_DRAWS), "The winter boat draws once when the map returns")
	world._set_season("summer")
	for i in 20: boat._process(0.1)
	t._check(boat.sailing(), "After the thaw the boat sails again")

	# A dock run in 3D: the boat reaches the pier and keeps its berth on return.
	world._select_tool(Action.PIER)
	world._begin_feature(Vector2(850, 380))
	world._finish_feature()
	world._clear_press()
	var piers: Array = world._features.filter(func(feature): return feature.kind == "pier")
	var pier = piers[0] if not piers.is_empty() else null
	t._check(pier != null, "The boat fixture has a pier")
	await t._enter_prepared_3d(t._world._toolbar)
	var dock_requested: bool = pier != null and boat.request_dock(pier)
	for i in 2000:
		boat._process(0.1)
		if boat.docked_pier() != null: break
	boat.queue_redraw()
	for i in 2: await t.process_frame
	t._check(dock_requested and boat.docked_pier() == pier and boat.is_in_group(Boat.CULLED_DRAWS), "The boat docks in 3D while its 2D drawing is skipped")
	await t._leave_to_map(t._world._toolbar)
	for i in 3: await t.process_frame
	t._check(boat.docked_pier() == pier and not boat.is_in_group(Boat.CULLED_DRAWS), "The docked boat keeps its berth on the map")

	# Carrying the boat to a second lake (teleport) while the map is culled.
	await t._enter_prepared_3d(t._world._toolbar)
	boat.teleport(Vector2(1100, 560))
	world._settle_boats()
	for i in 10: boat._process(0.1)
	boat.queue_redraw()
	for i in 2: await t.process_frame
	t._check(boat.on_water and boat.position.distance_to(Vector2(1100, 560)) < 2.0 and boat.is_in_group(Boat.CULLED_DRAWS),
		"The boat moved to the second lake stays afloat while culled")
	drawn_3d = BoatArt.drawn
	await t._leave_to_map(t._world._toolbar)
	for i in 3: await t.process_frame
	t._check(BoatArt.drawn > drawn_3d and not boat.is_in_group(Boat.CULLED_DRAWS), "The boat on the second lake draws on the map")


static func _boat_pose(world, boat):
	for pose in world.world_state.read_boats():
		if pose.id == boat.get_instance_id(): return pose
	return null
