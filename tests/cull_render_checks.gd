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
const RailFeature := preload("res://scripts/rail_feature.gd")
const RailCrossingsScript := preload("res://scripts/rail_crossings.gd")
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
const TrainScript := preload("res://scripts/train.gd")
const TrainArt := preload("res://scripts/train_art.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
const TrafficLightArt := preload("res://scripts/traffic_light_art.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const RoadCarArt := preload("res://scripts/road_car_art.gd")
const PerfFixes := preload("res://experiments/view3d/perf_fixes.gd")
const Action := Main.Toolbar.Action


## Stands in for the signal overlay and records the discs painted by its last draw.
## Signals now paint through a BatchCanvas, so discs arrive as triangle fans:
## the fan centre is the one vertex of its colour repeated at every segment,
## which `painted` recovers (rim vertices repeat at most twice per fan).
class SignalCanvas extends Node2D:
	var discs: Array = []
	var tri_points := PackedVector2Array()
	var tri_colors := PackedColorArray()
	var tri_indices := PackedInt32Array()

	func _init() -> void:
		draw.connect(func(): discs.clear(); tri_points.clear(); tri_colors.clear(); tri_indices.clear())

	func add_triangles(indices: PackedInt32Array, points: PackedVector2Array, colors: PackedColorArray) -> void:
		var base := tri_points.size()
		for index in indices: tri_indices.append(base + index)
		tri_points.append_array(points)
		tri_colors.append_array(colors)

	@warning_ignore("native_method_override")
	func draw_circle(at: Vector2, radius: float, color: Color, filled := true, width := -1.0, antialiased := false) -> void:
		discs.append({"at": at, "color": color})
		super.draw_circle(at, radius, color, filled, width, antialiased)

	func painted(color: Color) -> Array:
		var found: Array = discs.filter(func(disc): return disc.color.is_equal_approx(color)).map(func(disc): return disc.at.round())
		var counts: Dictionary = {}
		for index in tri_indices:
			if tri_colors[index].is_equal_approx(color):
				var key: Vector2 = tri_points[index].round()
				counts[key] = int(counts.get(key, 0)) + 1
		for key in counts:
			# Fan centres repeat once per segment (at least 8); rim, polygon
			# and antialiased-stroke vertices stay below that.
			if int(counts[key]) >= 8: found.append(key)
		found.sort()
		return found


static func run(t, output := "") -> void:
	await cleanup(t)
	if not output.is_empty():
		await _render_compare(t, output)
		await cleanup(t)
		return
	# The previous view checks may leave the 3D view open; the fixture starts on the map.
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	await _playground(t)
	await _boat(t)
	await _crossing(t)
	await _wait_indicator(t)
	await _vehicle_sheet(t)
	await _road_cars(t)
	await _traffic_lights(t)
	await _deterministic_replay(t)
	await cleanup(t)


## Leaves the shared view state exactly as the following check modules expect:
## on the map, 2D drawing fully visible and every production fix on.
static func cleanup(t) -> void:
	if t._world != null and t._world.in_3d():
		await t._leave_to_map(t._world._toolbar)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	PerfFixes.reset()


## Manual render check (`--cull-only --cull-renders=<dir>`): the map after a 3D
## round trip must render exactly like the same paused state that never switched.
## Five live fixtures: playground, closed crossing with lit lights, sailing boat,
## a waiting train with its countdown bubble and standing road vehicles.
static func _render_compare(t, output: String) -> void:
	for scene in ["playground", "crossing", "boat", "waiting_train", "road_cars"]:
		await _render_scene(t, output, scene)


static func _render_scene(t, output: String, scene: String) -> void:
	t._world = await Support.fresh_world(t, t._world)
	var world = t._world
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	world._set_season("summer")
	world._set_evening(false)
	var focus := Vector2(640, 360)
	var zoom := 1.4
	match scene:
		"playground":
			world._select_tool(Action.PLAYGROUND)
			world._begin_feature(Vector2(620, 370))
			world._finish_feature()
			world._clear_press()
			var park = world._features[0]
			park.swing_angle = 0.3
			park.carousel_angle = 0.7
			park.set_process(false)
			focus = park.position + Vector2(0, -35)
			zoom = 1.3
		"crossing":
			var center := Vector2(640, 360)
			var rail := Vector2.from_angle(0.63)
			var track := Main.Track.new()
			track.add_point(center - rail * 500)
			track.add_point(center + rail * 500)
			track.finalize()
			world._track_layer.add_child(track)
			world._tracks.append(track)
			world._network.refresh()
			var roads: Array[PackedVector2Array] = []
			for i in 2:
				var at := center + rail * (i * 400 - 200)
				var axis := rail.rotated(0.5 if i == 0 else -0.8)
				roads.append(PackedVector2Array([at - axis * 200, at + axis * 200]))
			world._roads.replace(roads)
			var feature = world._roads.crossings[0].feature
			feature.set_process(false)
			feature.approaching = true
			feature.barrier = 1.0
			feature._clock = 0.25
			focus = feature.global_position
			zoom = 1.6
		"boat":
			var shore := PackedVector2Array()
			for i in 40: shore.append(Vector2(640, 380) + Vector2.from_angle(TAU * i / 40) * Vector2(210, 140))
			world._streams.lakes = [shore]
			world._streams.refresh()
			world._select_tool(Action.BOAT)
			world._place_boat(Vector2(640, 380))
			var boat = world._boats[0]
			boat.toggle_mode()
			boat._process(0.1)
			boat.set_process(false)
			boat.position = Vector2(640, 380)
			boat.speed = 20.0
			boat.wake_visible = true
			boat.wake_phase = 1
			boat.wake_bend = 3.0
			focus = boat.position
			zoom = 1.8
		"waiting_train":
			var track := Main.Track.new()
			track.add_point(Vector2(200, 430))
			track.add_point(Vector2(1150, 430))
			track.finalize()
			world._track_layer.add_child(track)
			world._tracks.append(track)
			world._network.refresh()
			world._select_tool(Action.STATION)
			world._begin_station_placement(Vector2(550, 320))
			world._finish_station_placement()
			world._clear_press()
			world._select_tool(Action.TRAIN)
			world._place_train(Vector2(400, 430))
			var train = world._trains[0]
			world.request_train_auto(train.cars[0].get_instance_id())
			for i in 2000:
				train._process(0.1)
				if train.stopped and train._waiting_station != null and train._departure_remaining > 9.9: break
			train.set_process(false)
			train._departure_remaining = 6.5
			train._wait_indicator.queue_redraw()
			focus = train.cars[0].global_position + Vector2(0, -40)
			zoom = 1.5
		"road_cars":
			for car in _road_vehicles(world):
				car.mud = 0.6
				car.stopped = true
				car.refresh_visual()
			focus = Vector2(640, 360)
			zoom = 1.8
	world._select_tool(Action.HAND)
	world._helpers.set_process(false)
	world._walks.set_process(false)
	world._traffic.set_process(false)
	world._smoke.clear()
	world._smoke.set_process(false)
	Support.settle_animations(t)
	world._set_view_anchor(focus, Vector2(640, 330), zoom)
	world.simulation_paused = true
	for i in 4: await t.process_frame
	await RenderingServer.frame_post_draw
	var before: Image = t.root.get_texture().get_image()
	before.save_png(output.path_join("cull-2d-%s-before.png" % scene))
	await t._enter_prepared_3d(t._world._toolbar)
	if scene == "road_cars":
		# A redraw asked in 3D drops the vehicle's 2D picture until the map returns.
		for car in world._cars: car.queue_redraw()
		for i in 2: await t.process_frame
	await t._leave_to_map(t._world._toolbar)
	world.simulation_paused = true
	for i in 6: await t.process_frame
	await RenderingServer.frame_post_draw
	var after: Image = t.root.get_texture().get_image()
	after.save_png(output.path_join("cull-2d-%s-after.png" % scene))
	if before.is_empty() or after.is_empty():
		t._check(false, "The %s render comparison needs a real window (run without --headless)" % scene)
		world.simulation_paused = false
		return
	# The bottom toolbar and its floating music note animate on their own; compare
	# the world above them.
	var crop := Rect2i(Vector2i.ZERO, Vector2i(before.get_width(), maxi(1, before.get_height() - 180)))
	var before_world: Image = before.get_region(crop)
	var after_world: Image = after.get_region(crop)
	t._check(before.get_size() == after.get_size() and before_world.get_data() == after_world.get_data(),
		"The %s 2D world after a 3D round trip renders exactly like the map that never switched" % scene)
	world.simulation_paused = false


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


static func _crossing(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var world = t._world
	var center := Vector2(640, 360)
	var rail := Vector2.from_angle(0.63)
	var track := Main.Track.new()
	track.add_point(center - rail * 500)
	track.add_point(center + rail * 500)
	track.finalize()
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	var roads: Array[PackedVector2Array] = []
	for i in 2:
		var at := center + rail * (i * 400 - 200)
		var axis := rail.rotated(0.5 if i == 0 else -0.8)
		roads.append(PackedVector2Array([at - axis * 200, at + axis * 200]))
	world._roads.replace(roads)
	var crossings: Array = world._roads.crossings
	t._check(crossings.size() == 2, "The crossing fixture builds two level crossings")
	var feature = crossings[0].feature
	feature.set_process(false)
	feature.approaching = true
	feature.barrier = 0.5
	feature._clock = 0.2
	CrossingGeometry.skipped_draws = 0
	var drawn_before: int = CrossingGeometry.drawn
	feature.queue_redraw()
	for i in 2: await t.process_frame
	t._check(CrossingGeometry.skipped_draws == 0 and CrossingGeometry.drawn > drawn_before, "A level crossing draws in the 2D map")

	CrossingGeometry.skipped_draws = 0
	drawn_before = CrossingGeometry.drawn
	await t._enter_prepared_3d(t._world._toolbar)
	feature.queue_redraw()
	for i in 2: await t.process_frame
	t._check(feature.is_in_group(RailFeature.CULLED_CROSSINGS) and CrossingGeometry.skipped_draws > 0 and CrossingGeometry.drawn == drawn_before,
		"The crossing skips its 2D drawing while culled")

	PerfFixes.apply("0")
	CrossingGeometry.skipped_draws = 0
	var off_before: int = CrossingGeometry.drawn
	feature.queue_redraw()
	for i in 3: await t.process_frame
	t._check(CrossingGeometry.skipped_draws == 0 and CrossingGeometry.drawn > off_before, "With B1C off the crossing draws even while culled")
	PerfFixes.reset()

	# The barrier keeps moving in 3D; the single return draw uses the live state.
	feature.barrier = 0.9
	feature.approaching = true
	feature._clock = 0.4
	world._set_season("winter")
	feature.queue_redraw()
	for i in 2: await t.process_frame
	t._check(CrossingGeometry.skipped_draws > 0, "The winter crossing drawing is skipped in 3D")
	feature._process(0.1)
	for i in 2: await t.process_frame
	t._check(is_equal_approx(feature.barrier, 0.65) and not feature.approaching and CrossingGeometry.skipped_draws > 0,
		"The crossing keeps closing its arms while culled")
	var seen := []
	feature.draw.connect(func(): seen.append([feature.barrier, feature.approaching]))
	var drawn_3d: int = CrossingGeometry.drawn
	await t._leave_to_map(t._world._toolbar)
	for i in 3: await t.process_frame
	var last: Array = seen[-1] if not seen.is_empty() else []
	t._check(CrossingGeometry.drawn > drawn_3d and not feature.is_in_group(RailFeature.CULLED_CROSSINGS), "The crossing draws once when the map returns")
	t._check(last.size() == 2 and is_equal_approx(last[0], feature.barrier) and last[1] == feature.approaching, "The returned crossing draws its current barrier and lights")
	world._set_season("summer")

	# The diamond-crossing layer follows the same switch.
	var layer = world._crossings
	CrossingGeometry.rail_skipped_draws = 0
	var rail_drawn: int = CrossingGeometry.rail_drawn
	layer.queue_redraw()
	for i in 2: await t.process_frame
	t._check(CrossingGeometry.rail_skipped_draws == 0 and CrossingGeometry.rail_drawn > rail_drawn, "The crossing diamonds layer draws in the 2D map")
	await t._enter_prepared_3d(t._world._toolbar)
	CrossingGeometry.rail_skipped_draws = 0
	rail_drawn = CrossingGeometry.rail_drawn
	layer.queue_redraw()
	for i in 2: await t.process_frame
	t._check(layer.is_in_group(RailCrossingsScript.CULLED_DRAWS) and CrossingGeometry.rail_skipped_draws > 0 and CrossingGeometry.rail_drawn == rail_drawn,
		"The crossing diamonds layer skips its drawing in 3D")
	await t._leave_to_map(t._world._toolbar)
	for i in 3: await t.process_frame
	t._check(CrossingGeometry.rail_drawn > rail_drawn and not layer.is_in_group(RailCrossingsScript.CULLED_DRAWS), "The crossing diamonds layer draws once when the map returns")

	var tree = world.get_tree()
	t._world = await Support.fresh_world(t, world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	t._check(tree.get_nodes_in_group(RailFeature.CULLED_CROSSINGS).is_empty() and tree.get_nodes_in_group(RailCrossingsScript.CULLED_DRAWS).is_empty(),
		"Replacing the world leaves no stale crossing in the cull groups")


static func _wait_indicator(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var world = t._world
	var track := Main.Track.new()
	track.add_point(Vector2(200, 430))
	track.add_point(Vector2(1150, 430))
	track.finalize()
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._select_tool(Action.STATION)
	world._begin_station_placement(Vector2(550, 320))
	world._finish_station_placement()
	world._clear_press()
	var station = world._station
	t._check(station != null, "The waiting-train fixture has a station")
	world._select_tool(Action.TRAIN)
	world._place_train(Vector2(400, 430))
	var train = world._trains[0]
	train.set_process(false)
	world.request_train_auto(train.cars[0].get_instance_id())
	for i in 2000:
		train._process(0.1)
		if train.stopped and train._waiting_station != null and train._departure_remaining > 9.9: break
	t._check(train.stopped and train._waiting_station == station and is_equal_approx(train._departure_remaining, 10.0),
		"The automatic train waits ten seconds at the station")
	TrainArt.skipped_draws = 0
	var drawn_before: int = TrainArt.drawn
	train._wait_indicator.queue_redraw()
	for i in 2: await t.process_frame
	t._check(TrainArt.skipped_draws == 0 and TrainArt.drawn > drawn_before, "The waiting countdown draws in the 2D map")

	TrainArt.skipped_draws = 0
	drawn_before = TrainArt.drawn
	await t._enter_prepared_3d(t._world._toolbar)
	train.set_process(false)
	var remaining: float = train._departure_remaining
	train._process(0.1)
	train._wait_indicator.queue_redraw()
	for i in 2: await t.process_frame
	t._check(train.is_in_group(TrainScript.CULLED_INDICATORS) and TrainArt.skipped_draws > 0 and TrainArt.drawn == drawn_before,
		"The waiting countdown skips its 2D drawing while culled")
	t._check(train.stopped and is_equal_approx(train._departure_remaining, remaining - 0.1), "The real wait keeps counting down while culled")

	PerfFixes.apply("0")
	TrainArt.skipped_draws = 0
	var off_before: int = TrainArt.drawn
	train._wait_indicator.queue_redraw()
	for i in 3: await t.process_frame
	t._check(TrainArt.skipped_draws == 0 and TrainArt.drawn > off_before, "With B1D off the countdown draws even while culled")
	PerfFixes.reset()

	var seen := []
	train._wait_indicator.draw.connect(func(): seen.append(train._departure_remaining))
	var drawn_3d: int = TrainArt.drawn
	await t._leave_to_map(t._world._toolbar)
	for i in 3: await t.process_frame
	t._check(TrainArt.drawn > drawn_3d and not train.is_in_group(TrainScript.CULLED_INDICATORS), "The countdown draws once when the map returns")
	t._check(not seen.is_empty() and is_equal_approx(seen[-1], train._departure_remaining), "The returned bubble uses the live remaining time")
	var before_map: float = train._departure_remaining
	train._process(1.0)
	t._check(train.stopped and is_equal_approx(train._departure_remaining, before_map - 1.0), "The countdown continues on the map")
	var departed := false
	for i in 200:
		train._process(0.1)
		if not train.stopped:
			departed = true
			break
	t._check(departed, "The train departs after the full wait")

	var tree = world.get_tree()
	t._world = await Support.fresh_world(t, world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	t._check(tree.get_nodes_in_group(TrainScript.CULLED_INDICATORS).is_empty(), "Replacing the world leaves no stale indicator in the cull group")


## A new picture on the shared vehicle sheet runs the drawing of that one only, and
## may be used only after it was drawn. Headless renders no frame, so the atlas is
## told about it by hand.
static func _vehicle_sheet(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var world = t._world
	var atlas: Node = world.get_meta("vehicle_atlas")
	var canvas := Node2D.new()
	world.add_child(canvas)
	var color := Color("2e86ab")
	# Pictures are asked for while drawing, as vehicles do.
	var wanted: Array = [["car", false], ["bus", false], ["loco", false]]
	var painted: Array = []
	var drawn: Array = []
	var before: Array = []
	canvas.draw.connect(func():
		painted.clear()
		for key in wanted:
			painted.append(atlas.paint(canvas, key[0], color, key[1]))
		if atlas._pages.is_empty(): return
		var art: Node2D = atlas._pages[0].art
		# A picture added just now has not been drawn yet.
		before.assign([art.rendered, atlas._pages[0].ready])
		if art.get_child_count() > 3 and art.get_child(3).draw.get_connections().is_empty():
			art.get_child(3).draw.connect(func(): drawn.append(3)))
	canvas.queue_redraw()
	await t.process_frame
	atlas._finish_pages()
	await t.process_frame
	var page: Dictionary = atlas._pages[0]
	var art: Node2D = page.art
	t._check(art.get_child_count() == 3 and page.ready == 3 and painted == [true, true, true],
		"Each vehicle picture is a canvas item of its own, usable once drawn")
	art.draw.connect(func(): drawn.append(-1))
	for i in art.get_child_count():
		art.get_child(i).draw.connect(func(): drawn.append(i))
	var slots: Dictionary = atlas._slots.duplicate(true)
	wanted.append(["car", true])
	canvas.queue_redraw()
	await t.process_frame
	t._check(drawn == [3] and art.rendered == 4, "Adding a picture to the vehicle sheet draws that picture only (%s)" % str(drawn))
	t._check(before == [3, 3] and painted == [true, true, true, false] and page.ready == 3,
		"A new vehicle picture is not used before the frame that drew it")
	atlas._finish_pages()
	await t.process_frame
	t._check(page.ready == 4 and painted == [true, true, true, true]
		and slots.keys().all(func(key): return atlas._slots[key] == slots[key]),
		"The new picture is used after it was drawn and the earlier ones keep their places")
	canvas.queue_free()


## A car, a bus and a truck standing on one straight road, moved only by the test.
static func _road_vehicles(world) -> Array:
	world._roads.replace([PackedVector2Array([Vector2(300, 360), Vector2(1000, 360)])])
	world._traffic.set_process(false)
	var cars: Array = []
	for entry in [["car", 120.0], ["bus", 260.0], [RoadKind.TRUCK, 420.0]]:
		var car := RoadCar.new()
		car.kind = entry[0]
		car.world = world
		car.road = 0
		car.offset = entry[1]
		car.direction = 1
		car.color = Color("2e86ab")
		world.add_child(car)
		world._cars.append(car)
		cars.append(car)
	world._traffic.adopt_network()
	for car in cars:
		car.set_process(false)
		car.pose()
	return cars


## Road vehicles keep driving in 3D without drawing their 2D picture, so the shared
## vehicle sheet is not redrawn off screen; the map draws their live state on return.
static func _road_cars(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var world = t._world
	world._set_season("summer")
	world._set_evening(false)
	var cars := _road_vehicles(world)
	var atlas: Node = world.get_meta("vehicle_atlas")
	RoadCarArt.skipped_draws = 0
	var drawn_before: int = RoadCarArt.drawn
	for car in cars: car.queue_redraw()
	for i in 2: await t.process_frame
	t._check(RoadCarArt.skipped_draws == 0 and RoadCarArt.drawn >= drawn_before + cars.size(), "Road vehicles draw in the 2D map")

	await t._enter_prepared_3d(world._toolbar)
	for i in 2: await t.process_frame
	RoadCarArt.skipped_draws = 0
	drawn_before = RoadCarArt.drawn
	var pictures: int = atlas._slots.size()
	# A changed look (brake lights, a new picture on the sheet) asks for no redraw...
	for car in cars:
		car.stopped = true
		car.refresh_visual()
	for i in 2: await t.process_frame
	t._check(cars.all(func(car): return car.is_in_group(RoadCar.CULLED_DRAWS)) and RoadCarArt.skipped_draws == 0
		and RoadCarArt.drawn == drawn_before and atlas._slots.size() == pictures, "A changed vehicle is only queued for the return while culled")
	# ...and a redraw asked past `refresh_visual` (season, evening) draws nothing either.
	world._set_evening(true)
	for i in 2: await t.process_frame
	t._check(RoadCarArt.skipped_draws >= cars.size() and RoadCarArt.drawn == drawn_before and atlas._slots.size() == pictures,
		"Vehicles skip their 2D drawing and leave the vehicle sheet alone in 3D")

	await t._leave_to_map(world._toolbar)
	for i in 3: await t.process_frame
	t._check(cars.all(func(car): return not car.is_in_group(RoadCar.CULLED_DRAWS)) and RoadCarArt.drawn >= drawn_before + cars.size()
		and atlas._slots.size() > pictures, "Returning to the map draws every vehicle in its current state")

	# A vehicle that did not change keeps being drawn after the round trip; force a redraw
	# while culled so it enters the cull group, then verify return restores it.
	await t._enter_prepared_3d(world._toolbar)
	RoadCarArt.skipped_draws = 0
	drawn_before = RoadCarArt.drawn
	for car in cars: car.queue_redraw()
	for i in 2: await t.process_frame
	t._check(cars.all(func(car): return car.is_in_group(RoadCar.CULLED_DRAWS)) and RoadCarArt.skipped_draws >= cars.size(),
		"Unchanged vehicles queue for return when redrawn while culled")
	await t._leave_to_map(world._toolbar)
	for i in 3: await t.process_frame
	t._check(cars.all(func(car): return not car.is_in_group(RoadCar.CULLED_DRAWS)) and RoadCarArt.drawn >= drawn_before + cars.size(),
		"Returning to the map restores unchanged vehicles redrawn while culled")
	drawn_before = RoadCarArt.drawn
	cars[0].stopped = false
	cars[0].refresh_visual()
	for i in 2: await t.process_frame
	t._check(RoadCarArt.drawn > drawn_before and not cars[0].is_in_group(RoadCar.CULLED_DRAWS), "A vehicle changed on the map draws at once")
	world._set_evening(false)

	# Enter 3D and queue a vehicle into the cull group before replacing the world.
	await t._enter_prepared_3d(world._toolbar)
	cars[0].queue_redraw()
	for i in 2: await t.process_frame
	t._check(cars[0].is_in_group(RoadCar.CULLED_DRAWS), "A vehicle is in the cull group before replacing the world")
	var tree = world.get_tree()
	t._world = await Support.fresh_world(t, world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	t._check(tree.get_nodes_in_group(RoadCar.CULLED_DRAWS).is_empty(), "Replacing the world leaves no stale vehicle in the cull group")


## Signals keep cycling in 3D without painting their 2D overlay; every return to
## the map paints the live aspects, also while the game is paused.
static func _traffic_lights(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var world = t._world
	var roads = world._roads
	world._traffic.set_process(false)
	world._set_season("summer")
	world._set_evening(false)
	var center := Vector2(640, 360)
	roads.replace([PackedVector2Array([center - Vector2(500, 0), center + Vector2(500, 0)]), PackedVector2Array([center - Vector2(0, 250), center + Vector2(0, 250)])])
	var node := TrafficLights.junction_at(roads.network, center, 24.0)
	roads.apply_traffic_light(node)
	world._traffic.adopt_network()
	roads._signal_overlay.free()
	var canvas := SignalCanvas.new()
	canvas.draw.connect(roads._draw_signals)
	roads._signal_overlay = canvas
	roads.add_child(canvas)
	for i in 2: await t.process_frame
	var first := _green_lenses(world, node)
	t._check(first.size() == 2 and canvas.painted(TrafficLightArt.LIT_GREEN) == first and canvas.painted(TrafficLightArt.LIT_RED).size() == 2,
		"The map paints the live red and green signals")
	world._select_tool(Action.TRAFFIC_LIGHT)
	roads.set_traffic_light_preview(node)
	for i in 2: await t.process_frame
	t._check(canvas.painted(Color("ffd76a")).size() == 1, "The map paints the lit junction of the traffic light tool")
	world._select_tool(Action.HAND)
	for i in 2: await t.process_frame

	for paused in [false, true]:
		var label := "paused" if paused else "running"
		var before := _green_lenses(world, node)
		await t._enter_prepared_3d(world._toolbar)
		var requests := [0]
		var painted := [0]
		var count := func():
			requests[0] += 1
			painted[0] += canvas.discs.size()
		canvas.draw.connect(count)
		var revision: int = world.world_state.traffic_light_revision
		_switch_signal_phase(world, node)
		if paused:
			world._set_season("winter")
			world._set_day_phase("night")
		for i in 3: await t.process_frame
		var live := _green_lenses(world, node)
		t._check(world.world_state.traffic_light_revision > revision and live.size() == 2 and live != before, "The signals switch their phase in 3D (%s)" % label)
		t._check(requests[0] > 0 and painted[0] == 0, "The signal overlay skips its 2D painting while culled (%s)" % label)
		canvas.draw.disconnect(count)
		world.simulation_paused = paused
		await t._leave_to_map(world._toolbar)
		t._check(canvas.painted(TrafficLightArt.LIT_GREEN) == live and canvas.painted(TrafficLightArt.LIT_RED).size() == 2,
			"Returning to the map paints the current signals (%s)" % label)
		t._check(canvas.painted(TrafficLightArt.SNOW).size() == (8 if paused else 0), "The returned signals match the season (%s)" % label)
	world.simulation_paused = false
	world._set_evening(false)
	world._set_season("summer")


## Map positions of the green lenses that the live aspects light up.
static func _green_lenses(world, node: int) -> Array:
	var aspects = world.world_state.traffic_light_aspects[node].aspects
	var lens := Vector2(0, TrafficLightArt.LENS_DY + 3.0 - TrafficLightArt.POST - TrafficLightArt.HOUSING_H * 0.5)
	var found: Array = []
	for mark in world.world_state.traffic_light_marks:
		if aspects[mark.arm] == TrafficLights.ASPECT_GREEN: found.append((mark.position + lens).round())
	found.sort()
	return found


## Runs the real controller from the end of one green to the next one.
static func _switch_signal_phase(world, node: int) -> void:
	var st: Dictionary = world._traffic._signal_states[node]
	st.next_phase = 1 - int(st.phase)
	st.state = TrafficLights.STATE_YELLOW
	st.elapsed = 0.0
	for i in 100:
		world._traffic._step_signals(0.1)
		if st.state == TrafficLights.STATE_GREEN: break


## The same live world (yard, boat, crossing, moving and waiting trains, a road
## car) stepped in batches once on the map and once with the 3D view culling the
## 2D drawing must end in the same state; the awaits let the skipped draws happen.
static func _deterministic_replay(t) -> void:
	var first: Dictionary = await _mixed_world(t)
	for i in 2: await t.process_frame
	var first_run: Dictionary = await _mixed_run(t, first, false)
	var second: Dictionary = await _mixed_world(t)
	for i in 2: await t.process_frame
	var second_run: Dictionary = await _mixed_run(t, second, true)
	t._check(_same_state(first_run.state, second_run.state), "Stepping the live world in 3D leaves the same simulation state as on the map")
	t._check(_zero_skips(first_run.draw) and _all_drawn(first_run.draw), "The 2D replay draws every checked object")
	t._check(_all_skipped(second_run.draw) and _zero_drawn(second_run.draw), "The 3D replay skips every checked object's drawing")


static func _mixed_world(t) -> Dictionary:
	t._world = await Support.fresh_world(t, t._world)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var world = t._world
	var track := Main.Track.new()
	track.add_point(Vector2(200, 430))
	track.add_point(Vector2(1150, 430))
	track.finalize()
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._roads.replace([PackedVector2Array([Vector2(700, 250), Vector2(700, 620)])])
	var car := Main.RoadCar.new()
	car.kind = "car"
	car.world = world
	car.road = 0
	car.offset = 30.0
	car.direction = 1
	car.speed_scale = 1.0
	car.color = Color("2e86ab")
	world.add_child(car)
	world._cars.append(car)
	world._traffic.adopt_network()
	car.stopped = false
	car.set_process(false)
	world._select_tool(Action.PLAYGROUND)
	world._begin_feature(Vector2(980, 200))
	world._finish_feature()
	world._clear_press()
	var park = world._features.filter(func(feature): return feature.kind == "playground")[0]
	var rider := Main.Cargo.new()
	rider.character_kind = "person"
	rider.person_color = Color("cf825b")
	world._cargo_layer.add_child(rider)
	world._cargo.append(rider)
	park.attach(rider, "swing")
	park.swing_angle = 0.3
	park.swing_speed = 0.5
	var shore := PackedVector2Array()
	for i in 40: shore.append(Vector2(400, 620) + Vector2.from_angle(TAU * i / 40) * Vector2(170, 75))
	world._streams.lakes = [shore]
	world._streams.refresh()
	world._select_tool(Action.BOAT)
	world._place_boat(Vector2(400, 620))
	var boat = world._boats[0]
	boat.toggle_mode()
	# A second track holds a train waiting at a station, so the replay covers the
	# live departure countdown as well as the moving train and its crossing.
	var waiting_track := Main.Track.new()
	waiting_track.add_point(Vector2(900, 650))
	waiting_track.add_point(Vector2(1180, 650))
	waiting_track.finalize()
	world._track_layer.add_child(waiting_track)
	world._tracks.append(waiting_track)
	world._network.refresh()
	world._select_tool(Action.STATION)
	world._begin_station_placement(Vector2(1000, 640))
	world._finish_station_placement()
	world._clear_press()
	world._select_tool(Action.TRAIN)
	world._place_train(Vector2(920, 650))
	var waiting = world._trains.filter(func(entry): return entry.track == waiting_track)[0]
	world.request_train_auto(waiting.cars[0].get_instance_id())
	for i in 2000:
		waiting._process(0.1)
		if waiting.stopped and waiting._waiting_station != null and waiting._departure_remaining > 9.9: break
	world._select_tool(Action.TRAIN)
	world._place_train(Vector2(300, 430))
	var train = world._trains.filter(func(entry): return entry.track == track)[0]
	world.request_train_auto(train.cars[0].get_instance_id())
	park.set_process(false)
	boat.set_process(false)
	train.set_process(false)
	waiting.set_process(false)
	var feature = world._roads.crossings[0].feature
	feature.set_process(false)
	world._traffic.set_process(false)
	world._helpers.set_process(false)
	world._walks.set_process(false)
	return {"world": world, "park": park, "boat": boat, "train": train, "waiting": waiting, "car": car, "feature": feature}


static func _mixed_run(t, fixture: Dictionary, in_3d: bool) -> Dictionary:
	if in_3d: await t._enter_prepared_3d(t._world._toolbar)
	for i in 2: await t.process_frame
	var world = fixture.world
	var park = fixture.park
	var boat = fixture.boat
	var train = fixture.train
	var waiting = fixture.waiting
	var car = fixture.car
	var feature = fixture.feature
	var draw_before := _draw_totals()
	var dt := 1.0 / 60.0
	for batch in 12:
		for i in 20:
			train._process(dt)
			waiting._process(dt)
			feature._process(dt)
			park.step(dt)
			boat._process(dt)
			world._traffic.step(dt)
		# Force one draw of each checked node per batch; step() re-arms the yard's
		# own _process, so keep the replay manual while the frame await runs the
		# 2D (drawn) or culled (skipped) draw path.
		park.queue_redraw()
		boat.queue_redraw()
		feature.queue_redraw()
		waiting._wait_indicator.queue_redraw()
		park.set_process(false)
		await t.process_frame
	var draw := _draw_delta(draw_before, _draw_totals())
	var pose = _boat_pose(world, boat)
	var state := {
		"swing": park.swing_angle, "swing_speed": park.swing_speed,
		"rider": park.get_children().filter(func(item): return item.get("is_person") == true)[0].position,
		"boat": boat.position, "boat_speed": boat.speed, "wake": boat.wake_visible,
		"wake_phase": boat.wake_phase, "wake_bend": boat.wake_bend,
		"pose_wake": pose.wake if pose != null else false, "pose_phase": pose.wake_phase if pose != null else -1,
		"barrier": feature.barrier, "approaching": feature.approaching, "crossing_clock": feature._clock,
		"head": train._head, "train_speed": train._speed, "stopped": train.stopped,
		"wait_head": waiting._head, "wait_remaining": waiting._departure_remaining, "wait_stopped": waiting.stopped,
		"car": car.position, "car_offset": car.offset, "car_speed": car.speed, "car_waiting": car.waiting,
	}
	return {"state": state, "draw": draw}


static func _draw_totals() -> Dictionary:
	return {
		"playground_drawn": PlaygroundArt.drawn, "playground_skipped": PlaygroundArt.skipped_draws,
		"boat_drawn": BoatArt.drawn, "boat_skipped": BoatArt.skipped_draws,
		"crossing_drawn": CrossingGeometry.drawn, "crossing_skipped": CrossingGeometry.skipped_draws,
		"train_drawn": TrainArt.drawn, "train_skipped": TrainArt.skipped_draws,
	}


static func _draw_delta(before: Dictionary, after: Dictionary) -> Dictionary:
	var result := {}
	for key in before: result[key] = int(after[key]) - int(before[key])
	return result


static func _zero_skips(draw: Dictionary) -> bool:
	return draw.playground_skipped == 0 and draw.boat_skipped == 0 and draw.crossing_skipped == 0 and draw.train_skipped == 0


static func _all_drawn(draw: Dictionary) -> bool:
	return draw.playground_drawn > 0 and draw.boat_drawn > 0 and draw.crossing_drawn > 0 and draw.train_drawn > 0


static func _all_skipped(draw: Dictionary) -> bool:
	return draw.playground_skipped > 0 and draw.boat_skipped > 0 and draw.crossing_skipped > 0 and draw.train_skipped > 0


static func _zero_drawn(draw: Dictionary) -> bool:
	return draw.playground_drawn == 0 and draw.boat_drawn == 0 and draw.crossing_drawn == 0 and draw.train_drawn == 0


static func _same_state(first: Dictionary, second: Dictionary) -> bool:
	if first.size() != second.size(): return false
	for key in first:
		if not second.has(key): return false
		var a = first[key]
		var b = second[key]
		if a is float:
			if not is_equal_approx(a, b): return false
		elif a is Vector2:
			if not a.is_equal_approx(b): return false
		elif a != b: return false
	return true
