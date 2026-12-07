extends RefCounted
const Support := preload("res://tests/test_support.gd")
const Main := preload("res://scripts/main.gd")
const WishArt := preload("res://scripts/wish_art.gd")
const View3D := preload("res://scripts/view3d/world_view.gd")

## A forest track in 2D and 3D: dirt on the map, bumps under a moving car in 3D.
static func run(t) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	var road := PackedVector2Array([Vector2(240, 360), Vector2(1040, 360)])
	world._roads.replace([road])
	world._roads.add_forest(PackedVector2Array([Vector2(520, 360), Vector2(1040, 360)]))
	world._traffic.reconcile()
	world._place_car(Vector2(800, 373))
	var car = world._cars[0]
	car.stopped = true
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	for season in ["summer", "winter"]:
		if world.view_mode != null: world.view_mode.set_mode(0)
		world._set_season(season)
		world._set_view_anchor(Vector2(640, 380), Vector2(640, 330), 1.0)
		await t.process_frame
		if not output.is_empty():
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("forest-2d-%s.png" % season))
		if season == "summer" and not output.is_empty():
			world.set_performance_info(true, false)
			world._toolbar.activate(world.Toolbar.Action.WORLD)
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("readout-menu.png"))
			world._toolbar.activate(world.Toolbar.Action.WORLD)
			await t.process_frame
		if season == "summer":
			world._select_tool(world.Toolbar.Action.HAND)
			world._vehicle_controls.select_vehicle(car)
			await t.process_frame
			t._check(world._vehicle_controls.speed_rect(-1).has_area() and world._vehicle_controls.speed_rect(1).has_area(), "Selecting a car shows the slower and faster buttons")
			t._check(world._vehicle_controls.action_at(world._vehicle_controls.speed_rect(1).get_center()) == "faster", "The right button is Faster")
			world.request_vehicle_speed(car.get_instance_id(), 1)
			await t.process_frame
			if not output.is_empty():
				await RenderingServer.frame_post_draw
				t.root.get_texture().get_image().save_png(output.path_join("forest-2d-speed.png"))
			world._vehicle_controls.clear()
			car.speed_scale = 1.0
		world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
		await t._settle()
		var mode = world.view_mode
		var view = mode.view
		mode._focus = mode.View.point(Vector2(700, 370))
		mode._distance = 9.0
		mode._yaw = 0.0
		mode._update_camera(0)
		t._check(not view.forest_index.is_empty(), "3D knows the forest track in %s" % season)
		var tilts: Array = []
		for x in [600, 640, 680, 720, 760, 800, 840]:
			car.position.x = x
			car.refresh_visual()
			view.sync()
			var model: Node3D = view.models[car.get_instance_id()]
			tilts.append(snappedf(absf(model.basis.x.y) + absf(model.basis.z.y), 0.0001))
		t._check(tilts.any(func(v): return v > 0.005), "A car on the forest track tilts with the bumps in %s" % season)
		car.position.x = 300
		car.refresh_visual()
		view.sync()
		var flat: Node3D = view.models[car.get_instance_id()]
		t._check(absf(flat.basis.x.y) < 0.0001 and absf(flat.basis.z.y) < 0.0001, "The same car on plain road stays level in %s" % season)
		car.position.x = 720
		car.refresh_visual()
		view.sync()
		if season == "summer": world._refresh_performance_text()
		await t.process_frame
		if not output.is_empty():
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("forest-3d-%s.png" % season))
			if season == "summer":
				# Close and low, from the side, where the tilt and the bumps show.
				mode._distance = 4.5
				mode._yaw = 1.45
				mode._update_camera(0)
				await t.process_frame
				await RenderingServer.frame_post_draw
				t.root.get_texture().get_image().save_png(output.path_join("forest-3d-close.png"))
	await run_bridge(t, world)
	await run_auto(t, world)
	await run_station(t, world)
	await run_trip(t, world)
	await run_bus_trip(t, world)
	await run_walkway(t, world)
	await run_parking(t, world)
	await run_fuel(t, world)
	await run_trees(t, world)
	await run_pass(t, world)
	await preload("res://tests/walkway_crossing_view_checks.gd").run(t, output)


## A forest track over a stream (bridge) and across an asphalt road: no dirt on the
## planks or on the junction, and in 3D it rides up the bridge ramp.
static func run_bridge(t, world) -> void:
	world._cars.clear()
	world._roads.set_forest([])
	world._roads.replace([PackedVector2Array([Vector2(240, 360), Vector2(1040, 360)]), PackedVector2Array([Vector2(420, 160), Vector2(420, 560)])])
	world._roads.add_forest(PackedVector2Array([Vector2(240, 360), Vector2(1040, 360)]))
	world._streams.replace([PackedVector2Array([Vector2(820, 200), Vector2(820, 520)])])
	world._roads.refresh()
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	t._check(world._roads.bridges.size() >= 1, "The forest road crosses the stream on a bridge")
	t._check(not world._roads.rough_at(Vector2(820, 360)) and not world._roads.rough_at(Vector2(420, 360)), "Neither the bridge deck nor the junction is rough")
	t._check(world._roads.rough_at(Vector2(620, 360)), "The forest between them is rough")
	if world.view_mode != null: world.view_mode.set_mode(0)
	world._set_season("summer")
	world._set_view_anchor(Vector2(640, 360), Vector2(640, 330), 1.0)
	await t.process_frame
	if not output.is_empty():
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("forest-2d-bridge.png"))
	world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	mode._focus = mode.View.point(Vector2(700, 360))
	mode._distance = 12.0
	mode._yaw = 0.5
	mode._update_camera(0)
	await t.process_frame
	if not output.is_empty():
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("forest-3d-bridge.png"))


## A train that drives by itself: the switch beside the speed buttons (map and cab row)
## and the green loop on the engine.
static func run_auto(t, world) -> void:
	if world.view_mode != null: world.view_mode.set_mode(0)
	world._cars.clear()
	world._roads.set_forest([])
	world._roads.replace([])
	world._streams.replace([])
	var curve := Curve2D.new()
	for i in 41: curve.add_point(Vector2(240 + i * 20, 360))
	var track := Main.Track.new()
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._refresh_station_stops()
	var train := Main.Train.new()
	train.network = world._network
	train.setup(track, Color.RED, 2)
	world._train_layer.add_child(train)
	world._trains.append(train)
	train.park_at(500)
	train.set_process(false)
	var id: int = train.cars[0].get_instance_id()
	world.request_train_auto(id)
	train.set_stopped(true)
	world._select_tool(world.Toolbar.Action.HAND)
	world._vehicle_controls.select_vehicle(train.cars[0])
	world._set_view_anchor(Vector2(640, 380), Vector2(640, 330), 1.0)
	await t.process_frame
	t._check(world._vehicle_controls.auto_rect().has_area() and world._vehicle_controls.action_at(world._vehicle_controls.auto_rect().get_center()) == "auto", "A selected train shows the switch for driving by itself")
	t._check(world.vehicle_auto_state(id) == 1 and train.cars[0].auto_mark, "The engine carries the green loop while it drives by itself")
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	if not output.is_empty():
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("auto-2d.png"))
		world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
		await t._settle()
		world.view_mode.set_mode(2, id)
		await t._settle()
		await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("auto-3d-cab.png"))


## Two stations with their own pennants: the people on the first platform wish to ride to
## the second one, and their bubbles show its colour (map and 3D).
static func run_trip(t, world) -> void:
	if world.view_mode != null: world.view_mode.set_mode(0)
	var first = world._station
	var second := Main.Station.new()
	world.add_child(second)
	second.snap_to(world._tracks[0], 800.0, false)
	world._stations.append(second)
	world._refresh_station_stops()
	world._refresh_wishes()
	world._set_view_anchor(Vector2(620, 330), Vector2(640, 330), 1.0)
	await t.process_frame
	var person = first.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())[0]
	t._check(person.wish == "trip%d" % second.flag, "The person on the first platform wishes to ride to the second station")
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	if not output.is_empty():
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("trip-2d.png"))
	world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	mode.set_mode(1)
	mode._focus = mode.View.point(first.global_position)
	mode._distance = 7.0
	mode._yaw = 0.4
	mode._update_camera(0)
	await t.process_frame
	# The trip balloon is a Sprite3D baked from the shared wish atlas (WishArt), not a
	# mesh with its own material. It must use the atlas slot allocated for this
	# person's wish, which WishArt draws with the goal station's pennant colour.
	var view = mode.view
	view.sync()
	var balloon: Sprite3D = null
	for child in view.payloads[person.get_instance_id()].get_children():
		if child is Sprite3D and child.get_meta("wish_bubble", false) and not child.get_meta("wish_dots", false) and child.position.y > 0.5:
			balloon = child
	var slot: int = view._wish_slots.get(person.wish, -1)
	var pennant := false
	if balloon != null and slot >= 0:
		var col := slot % View3D.WISH_ATLAS_COLS
		var row := slot / View3D.WISH_ATLAS_COLS
		var tile := Rect2(col * View3D.WISH_ATLAS_W, row * View3D.WISH_ATLAS_H, View3D.WISH_ATLAS_W, View3D.WISH_ATLAS_H)
		pennant = balloon.region_rect == tile and WishArt.pennant_flag(person.wish) == second.flag
	t._check(balloon != null and pennant, "The 3D trip balloon shows the pennant colour of the goal station")
	if output.is_empty(): return
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("trip-3d.png"))


## Two bus stops by a road with their pennants; the people at the first one wish to ride to
## the second (map and 3D).
static func run_bus_trip(t, world) -> void:
	if world.view_mode != null: world.view_mode.set_mode(0)
	for train in world._trains: train.queue_free()
	world._trains.clear()
	for track in world._tracks: track.queue_free()
	world._tracks.clear()
	for station in world._stations: station.queue_free()
	world._stations.clear()
	world._station = null
	for item in world._cargo:
		if is_instance_valid(item): item.queue_free()
	world._cargo.clear()
	world._cars.clear()
	world._roads.set_forest([])
	world._roads.replace([PackedVector2Array([Vector2(160, 360), Vector2(1120, 360)])])
	world._traffic.adopt_network()
	var stops: Array = []
	for x in [420.0, 800.0]:
		var stop := Main.BusStop.new()
		stop.world = world
		world.add_child(stop)
		stop.place_near(Vector2(x, 410))
		world._features.append(stop)
		stops.append(stop)
	var colors := [Color("648fc0"), Color("d2785a")]
	for i in 2:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		person.person_color = colors[i]
		stops[0].add_child(person)
		person.place(stops[0], stops[0].helper_spots()[i], false)
		world._cargo.append(person)
	var bus := Main.RoadCar.new()
	bus.kind = "bus"
	bus.world = world
	bus.road = 0
	bus.offset = 250.0
	bus.direction = 1
	bus.color = Color("e8a33d")
	world.add_child(bus)
	world._cars.append(bus)
	world._traffic.adopt_network()
	world._refresh_wishes()
	world._set_view_anchor(Vector2(620, 380), Vector2(640, 330), 1.0)
	await t.process_frame
	t._check(stops[0].flag >= 0 and stops[1].flag >= 0 and stops[0].flag != stops[1].flag, "The two bus stops have different pennants")
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	if output.is_empty(): return
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("bus-trip-2d.png"))
	world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	mode.set_mode(1)
	mode._focus = mode.View.point(stops[0].global_position)
	mode._distance = 6.0
	mode._yaw = 0.4
	mode._update_camera(0)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("bus-trip-3d.png"))


## A footpath from a house to a playground with a figure walking along it.
static func run_walkway(t, world) -> void:
	if world.view_mode != null: world.view_mode.set_mode(0)
	for item in world._cargo:
		if is_instance_valid(item): item.queue_free()
	world._cargo.clear()
	for feature in world._features: feature.queue_free()
	world._features.clear()
	world._cars.clear()
	world._roads.replace([])
	world._walkways.replace([])
	world._set_view_anchor(Vector2(640, 360), Vector2(640, 330), 1.0)
	await t.process_frame
	world._toolbar.activate(world.Toolbar.Action.PLAYGROUND)
	t._stroke(PackedVector2Array([Vector2(930, 330)]))
	world._toolbar.activate(world.Toolbar.Action.COTTAGE)
	t._stroke(PackedVector2Array([Vector2(330, 300)]))
	var house = world._features.filter(func(feature): return feature.is_house())[0]
	var door: Vector2 = house.door_global()
	world._toolbar.activate(world.Toolbar.Action.WALKWAY)
	t._stroke(PackedVector2Array([door + Vector2(0, 30), door + Vector2(120, 70), door + Vector2(300, 60), Vector2(800, 330), Vector2(840, 360)]))
	t._check(world._walkways.paths.size() == 1, "The footpath is drawn between the house and the playground")
	# A second stroke crosses the first one, a road crosses both, and a grove grows
	# right beside them: the render shows all three clearances together.
	world._landscape.paint_segment(Vector2(500, 220), Vector2(540, 460), "forest")
	world._landscape.paint_segment(Vector2(730, 230), Vector2(760, 460), "forest")
	world._walkways.paths.append(PackedVector2Array([Vector2(580, 210), Vector2(610, 470)]))
	world._walkways.refresh()
	var join: Vector2 = world._walk_snap(Vector2(475, 350))
	world._walkways.paths.append(PackedVector2Array([Vector2(450, 500), Vector2(470, 420), join]))
	world._walkways.paths.append(PackedVector2Array([Vector2(520, 240), Vector2(760, 460)]))
	world._walkways.paths.append(PackedVector2Array([Vector2(460, 360), Vector2(660, 360)]))
	world._walkways.refresh()
	# A track and a road cross the four footpaths; a lamp stands at the road.
	world._toolbar.activate(world.Toolbar.Action.TRACK)
	t._stroke(PackedVector2Array([Vector2(560, 220), Vector2(560, 500)]))
	world._toolbar.activate(world.Toolbar.Action.BRIDGE)
	t._stroke(PackedVector2Array([Vector2(560, 360)]))
	world._roads.replace([PackedVector2Array([Vector2(690, 210), Vector2(690, 470)])])
	world._traffic.adopt_network()
	var lamp := Main.Lamp.new()
	lamp.world = world
	lamp.position = Vector2(720, 340)
	world.add_child(lamp)
	world._features.append(lamp)
	var person := Main.Cargo.new()
	person.character_kind = "person"
	person.person_color = Color("d2785a")
	world._cargo_layer.add_child(person)
	person.place(world._cargo_layer, world._cargo_layer.to_local(door + Vector2(150, 74)), false)
	world._cargo.append(person)
	world._select_tool(world.Toolbar.Action.HAND)
	await t.process_frame
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	if output.is_empty(): return
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("walkway-2d.png"))
	world._select_tool(world.Toolbar.Action.WALKWAY)
	world._walk_anchor_clock = 1.0
	world._process(0.0)
	world._walkways.set_anchors(world._walkways.anchors, world._walkways.anchors[0])
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("walkway-anchors-2d.png"))
	world._select_tool(world.Toolbar.Action.HAND)
	person.place(world._cargo_layer, Vector2(760, 336), false)
	person.walk_to(Vector2(805, 332), 1.2)
	Support.advance_animations(t, 0.5)
	world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	mode.set_mode(1)
	mode._focus = mode.View.point(Vector2(640, 340))
	mode._distance = 12.0
	mode._yaw = 0.3
	mode._update_camera(0)
	await t.process_frame
	t._check(world.view_mode.view.payloads.has(person.get_instance_id()), "The walking figure reaches the 3D view")
	var person_model: Node3D = world.view_mode.view.payloads.get(person.get_instance_id())
	t._check(person_model != null and person_model.visible and person_model.is_visible_in_tree(), "The walking figure is visible in the 3D view")
	t._check(not world.view_mode.view.scenery.clear_at(Vector2(610, 470)), "3D vegetation keeps clear of the crossing footpaths")
	t._check(is_equal_approx(View3D.WALKWAY_HEIGHT, 0.002) and is_equal_approx(View3D.ROAD_SHOULDER_HEIGHT, 0.004) and is_equal_approx(View3D.ROAD_ASPHALT_HEIGHT, 0.008) and is_equal_approx(View3D.ROAD_MARK_HEIGHT, 0.012) and is_equal_approx(View3D.FOREST_ROAD_HEIGHT, 0.014) and is_equal_approx(View3D.RAIL_BED_HEIGHT, 0.020), "Footpaths and the road keep their original 3D ground heights")
	var pieces: Array = world.view_mode.view._walkway_polygons(world.world_state.read_geometry())
	var on_road := pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(690, 340), polygon))
	var on_rail := pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(560, 480), polygon))
	var under_bridge := pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(560, 360), polygon))
	var beside := pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(620, 345), polygon))
	t._check(not on_road and not on_rail and beside, "Four crossings stay one surface, clipped under the road and the ground rail bed")
	t._check(world._features.any(func(feature): return feature.kind == "bridge") and under_bridge, "A footpath under a raised railway bridge stays visible")
	t._check(world.view_mode.view.lamp_lighting != null and world.view_mode.view.lamp_lighting.entries.size() == 1, "The evening lamp survives the restored road height")
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("walkway-3d.png"))
	# Closer, where the crossing, the forest edge and the walking figure show.
	mode._focus = mode.View.point(person.global_position)
	mode._distance = 5.0
	mode._yaw = 0.7
	mode._update_camera(0)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("walkway-3d-close.png"))
	# Winter: the same scene, snow colours and the deeper shade under the footpaths.
	mode.set_mode(0)
	world._set_season("winter")
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("walkway-winter-2d.png"))
	world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
	await t._settle()
	mode = world.view_mode
	mode.set_mode(1)
	mode._focus = mode.View.point(Vector2(640, 340))
	mode._distance = 12.0
	mode._yaw = 0.3
	mode._update_camera(0)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("walkway-winter-3d.png"))
	mode.set_mode(0)
	world._set_season("summer")
	await t.process_frame
	# Evening: the lowered road must leave the lamp pool and the shadows visible.
	world._set_evening(true)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("walkway-evening-2d.png"))
	world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
	await t._settle()
	mode = world.view_mode
	mode.set_mode(1)
	mode._focus = mode.View.point(Vector2(640, 340))
	mode._distance = 10.0
	mode._yaw = 0.3
	mode._update_camera(0)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("walkway-evening-3d.png"))
	mode.set_mode(0)
	world._set_evening(false)
	await t.process_frame
	# A footpath edit rebuilds the static world, but chunks away from it keep
	# their cached geometry in this forest scene.
	var view = world.view_mode.view
	var warm_builds: int = view.geometry_builds
	world._walkways.paths.append(PackedVector2Array([Vector2(300, 650), Vector2(500, 650)]))
	world.world_state.notify_edited()
	await view.ensure_built(world.world_state, true)
	t._check(view.geometry_builds > warm_builds and view.scenery.cache_hits > 0, "A footpath edit rebuilds while untouched forest chunks stay cached")


## A car turning into a parking lot by itself (the map) and the same car parked (3D).
static func run_parking(t, world) -> void:
	if world.view_mode != null: world.view_mode.set_mode(0)
	for item in world._cargo:
		if is_instance_valid(item): item.queue_free()
	world._cargo.clear()
	for feature in world._features: feature.queue_free()
	world._features.clear()
	for car in world._cars:
		if is_instance_valid(car): car.queue_free()
	world._cars.clear()
	world._walkways.replace([])
	world._roads.replace([PackedVector2Array([Vector2(160, 300), Vector2(1120, 300)])])
	world._traffic.adopt_network()
	world._set_view_anchor(Vector2(640, 360), Vector2(640, 330), 1.0)
	await t.process_frame
	world._toolbar.activate(world.Toolbar.Action.PARKING)
	t._stroke(PackedVector2Array([Vector2(640, 380)]))
	var lot = world._features.filter(func(feature): return feature.kind == "parking")[0]
	var car := Main.RoadCar.new()
	car.world = world
	car.road = 0
	car.offset = 520.0
	car.direction = 1
	car.color = Color("2e86ab")
	world.add_child(car)
	world._cars.append(car)
	world._traffic.adopt_network()
	world._select_tool(world.Toolbar.Action.HAND)
	world._parking.set_process(false)
	world._traffic.set_process(false)
	var entry: Dictionary = world._parking.entry_of(lot)
	t._check(not entry.is_empty() and entry.direction == 1, "The lot opens onto the lane of the car")
	world._parking._start_in(car, lot, 1)
	for i in 40: world._parking._move(0.1)
	await t.process_frame
	t._check(not world._parking._drives.is_empty() or car.parked_lot != null, "The car is turning into the lot")
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	if output.is_empty(): return
	world._parking._drives.clear()
	var back: Dictionary = {"car": car, "curve": world._parking._curve(entry.position, entry.rotation, lot, 1), "forward": false, "lot": lot, "slot": 1, "entry": entry}
	back.length = back.curve.get_baked_length()
	back.at = back.length * 0.55
	world._parking._drives.append(back)
	world._parking._move(0.0)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("parking-2d.png"))


## A filling station beside a road: a car drives in, stops at a pump, drives on. Rendered in
## the map and in 3D in all seasons and in the evening.
static func run_fuel(t, world) -> void:
	if world.view_mode != null: world.view_mode.set_mode(0)
	for item in world._cargo:
		if is_instance_valid(item): item.queue_free()
	world._cargo.clear()
	for feature in world._features: feature.queue_free()
	world._features.clear()
	for car in world._cars:
		if is_instance_valid(car): car.queue_free()
	world._cars.clear()
	# Cars left over from earlier scenes that were only dropped from the list.
	for child in world.get_children():
		if child is Main.RoadCar and is_instance_valid(child): child.queue_free()
	for train in world._trains: train.queue_free()
	world._trains.clear()
	for track in world._tracks: track.queue_free()
	world._tracks.clear()
	world._walkways.replace([])
	world._roads.replace([PackedVector2Array([Vector2(100, 300), Vector2(1180, 300)])])
	world._traffic.adopt_network()
	world._set_season("summer")
	world._set_view_anchor(Vector2(640, 360), Vector2(640, 330), 1.4)
	await t.process_frame
	world._toolbar.activate(world.Toolbar.Action.FUEL)
	t._stroke(PackedVector2Array([Vector2(640, 380)]))
	var fuels: Array = world._features.filter(func(feature): return feature.kind == "fuel")
	t._check(fuels.size() == 1, "A filling station stands beside the road")
	if fuels.size() != 1: return
	var station = fuels[0]
	var car := Main.RoadCar.new()
	car.world = world
	car.road = 0
	car.offset = 430.0
	car.direction = 1
	car.color = Color("2e86ab")
	world.add_child(car)
	world._cars.append(car)
	world._traffic.adopt_network()
	world._select_tool(world.Toolbar.Action.HAND)
	world._parking.set_process(false)
	world._traffic.set_process(false)
	var entry: Dictionary = world._parking.entry_of(station)
	t._check(not entry.is_empty() and absf(angle_difference(station.rotation, entry.rotation)) < 0.05, "The station faces the way the lane in front of it drives")
	t._check(station.global_position.distance_to(entry.position) < 40.0 and station.global_position.distance_to(entry.position) > 30.0, "The station stands beside the lane, not across the road")
	# A car on the road drives in by itself, now and then: pass the station until one does.
	var turned := false
	for attempt in 120:
		car.offset = 430.0
		car.direction = 1
		world._traffic._bind(car)
		car.pose()
		car.stopped = false
		car.speed = 20.0
		for i in 60 * 3:
			world._traffic.step(1.0 / 60.0)
			world._parking._process(1.0 / 60.0)
			if car.parked_lot == station:
				turned = true
				break
		if turned: break
	for i in 60 * 20:
		world._parking._process(1.0 / 60.0)
		if world._parking._stays.has(car): break
	t._check(turned and car.parked_lot == station and world._parking._stays.has(car), "A passing car turns in and stops at a pump")
	t._check(car.global_position.distance_to(station.stall_pose(car.parked_slot).position) < 1.0 and absf(angle_difference(car.rotation, station.rotation)) < 0.05, "It stands in the bay, nose along the lane")
	await t.process_frame
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	if not output.is_empty():
		var opposite := Main.FuelStation.new()
		opposite.world = world
		world.add_child(opposite)
		t._check(opposite.place_near(Vector2(385, 260)), "A filling station can stand on the other side of the road")
		t._check(absf(angle_difference(station.rotation, opposite.rotation)) > 3.0, "The two map canopies face opposite directions")
		opposite.react_at_pump(0)
		Support.advance_animations(t, 0.18)
		await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("fuel-2d-both-sides.png"))
		opposite.queue_free()
		for season in ["summer", "autumn", "winter", "spring"]:
			world._set_season(season)
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("fuel-2d-%s.png" % season))
		world._set_season("summer")
		world._evening = true
		world._apply_environment()
		station.refresh()
		await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("fuel-2d-evening.png"))
		world._evening = false
		world._apply_environment()
		world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
		await t._settle()
		var mode = world.view_mode
		while mode.preparing or mode._notice.visible: await t.process_frame
		mode.set_mode(1)
		var synchronous: bool = mode.synchronous_preparation
		mode.synchronous_preparation = true
		for season in ["summer", "autumn", "winter", "spring"]:
			world._set_season(season)
			await t._settle()
			mode._focus = mode.View.point(station.global_position)
			mode._distance = 6.0
			mode._yaw = PI + 0.6
			mode._update_camera(0)
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("fuel-3d-%s.png" % season))
		mode.set_mode(0)
		mode.synchronous_preparation = synchronous
		world._set_season("summer")
	# Driving on: after the stay the car leaves along the lane, ahead of the station.
	world._parking._stays[car] = 0.0
	var left := false
	for i in 60 * 60:
		world._traffic.step(1.0 / 60.0)
		world._parking._process(1.0 / 60.0)
		if car.parked_lot == null and car.road >= 0 and world._parking._drives.is_empty():
			left = true
			break
	t._check(left and car.direction == 1 and car.offset > entry.offset, "After the stop the car drives on ahead of the station, the same way")


## A garden whose trees bear unripe fruit (left) and ripe apples (right), in the map and 3D.
static func run_trees(t, world) -> void:
	if world.view_mode != null: world.view_mode.set_mode(0)
	for item in world._cargo:
		if is_instance_valid(item): item.queue_free()
	world._cargo.clear()
	for feature in world._features: feature.queue_free()
	world._features.clear()
	for car in world._cars:
		if is_instance_valid(car): car.queue_free()
	world._cars.clear()
	world._roads.replace([])
	world._set_view_anchor(Vector2(640, 360), Vector2(640, 330), 1.0)
	await t.process_frame
	world._toolbar.activate(world.Toolbar.Action.GARDEN)
	t._stroke(PackedVector2Array([Vector2(640, 330)]))
	var garden = world._features.filter(func(feature): return feature.kind == "garden")[0]
	garden.set_growth([0.6, 1.0, 0.7, 1.0])
	world._select_tool(world.Toolbar.Action.HAND)
	await t.process_frame
	t._check(garden.ripe_at(garden.to_global(garden.Art.fruit_point(1))) == "tree_b", "The ripe apples of the second tree can be tapped")
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	if output.is_empty(): return
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("trees-2d.png"))
	world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	mode.set_mode(1)
	mode._focus = mode.View.point(garden.global_position)
	mode._distance = 9.0
	mode._yaw = 0.3
	mode._update_camera(0)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(output.path_join("trees-3d.png"))


## A car overtaking a slow bus: out in the oncoming lane, in the map and in 3D.
static func run_pass(t, world) -> void:
	if world.view_mode != null: world.view_mode.set_mode(0)
	for train in world._trains: train.queue_free()
	world._trains.clear()
	for track in world._tracks: track.queue_free()
	world._tracks.clear()
	world._roads.set_forest([])
	world._roads.replace([PackedVector2Array([Vector2(100, 360), Vector2(1200, 360)])])
	var bus := Main.RoadCar.new()
	bus.kind = "bus"
	bus.world = world
	bus.road = 0
	bus.offset = 420.0
	bus.direction = 1
	bus.speed_scale = 0.5
	bus.color = Color("e8a33d")
	world.add_child(bus)
	world._cars.append(bus)
	var car := Main.RoadCar.new()
	car.world = world
	car.road = 0
	car.offset = 300.0
	car.direction = 1
	car.color = Color("2e86ab")
	world.add_child(car)
	world._cars.append(car)
	world._traffic.adopt_network()
	world._traffic.set_process(false)
	bus.stopped = false
	car.stopped = false
	for i in 60 * 12:
		world._traffic.step(1.0 / 60.0)
		if car.pass_phase == 2 and car.progress > bus.progress - 30.0: break
	t._check(car.pass_phase == 2 and car.lane_mix < -0.9, "The car is out in the oncoming lane beside the bus")
	world._set_season("summer")
	world._set_view_anchor(Vector2(bus.position.x, 360), Vector2(640, 330), 1.6)
	await t.process_frame
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	if not output.is_empty():
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("pass-2d.png"))
		world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
		await t._settle()
		var mode = world.view_mode
		mode.set_mode(1)
		await t._settle()
		mode._focus = mode.View.point(bus.position)
		mode._distance = 7.0
		mode._yaw = 0.7
		mode._update_camera(0)
		await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("pass-3d.png"))


## A station with its helper badge on, a waiting train and people on the platform.
static func run_station(t, world) -> void:
	if world.view_mode != null: world.view_mode.set_mode(0)
	world._cars.clear()
	world._roads.replace([])
	var station := Main.Station.new()
	world.add_child(station)
	station.snap_to(world._tracks[0], 430.0, false)
	world._stations.append(station)
	world._station = station
	station.automatic_departure = true
	station.helpers = true
	var colors := [Color("648fc0"), Color("d2785a")]
	for i in 2:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		person.person_color = colors[i]
		station.add_child(person)
		person.place(station, station.passenger_spots()[i], false)
		world._cargo.append(person)
	world._refresh_station_stops()
	var train = world._trains[0]
	train.park_at(station.stop_offset_for(train))
	world._select_tool(world.Toolbar.Action.HAND)
	world._set_view_anchor(station.global_position + Vector2(0, -60), Vector2(640, 330), 1.4)
	await t.process_frame
	t._check(station.helper_hit(station.to_global(station.helper_badge())), "The station shows its helper badge")
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
	if not output.is_empty():
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("helpers-2d.png"))
