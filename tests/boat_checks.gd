extends RefCounted
## Sailboats: placing on water, the two modes, safe free sailing, carrying,
## winter ice, saving and undo.
const Main := preload("res://scripts/main.gd")
const Boat := preload("res://scripts/boat.gd")
const Pier := preload("res://scripts/pier.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
const BoatModels := preload("res://scripts/view3d/boat_models.gd")
const LakeNavigation := preload("res://scripts/lake_navigation.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const HistoryState := preload("res://scripts/history_state.gd")
const WorldStore := Main.WorldStore
const Support := preload("res://tests/test_support.gd")
const BoatTestSupport := preload("res://tests/boat_test_support.gd")
const Action := Main.Toolbar.Action
const WATER := BoatTestSupport.WATER


static func run(t) -> void:
	await _piers(t)
	await _three_piers(t)
	await _angled_pier_placement(t)
	await _passenger(t)
	await _passenger_sailing(t)
	await _passenger_piers(t)
	await _rotated_pier_boarding(t)
	await _passenger_interruptions(t)
	await _passenger_exit(t)
	await _passenger_carrying(t)
	await _passenger_weather(t)
	await _water_recovery(t)
	await _passenger_saving(t)
	await _passenger_history(t)
	await _passenger_two_seats(t)
	await _passenger_two_exits(t)
	await _passenger_two_destinations(t)
	await _passenger_two_persistence(t)
	await _dock_wake(t)
	await _passenger_full_pier_boarding(t)
	await _pier_wait_indicator(t)
	await _passenger_drag_return(t)
	await _passenger_seat_guard(t)
	await _riding_flag_steady(t)
	await _boat_wishes(t)
	await _boat_wish_limits(t)
	await _boat_arrivals(t)
	await _reachable_boat_wish(t)
	await _pier_walks(t)
	await _pier_arrival_wish(t)
	await _pier_saving_history(t)
	await _pier_figure_move(t)
	await _placing(t)
	await _sailing(t)
	await _shore_safety(t)
	await _concave(t)
	await _no_route(t)
	await _waits(t)
	await _orientation(t)
	await _wake_geometry(t)
	await _wake_phase(t)
	await _retry_state(t)
	await _shared_lake(t)
	await _carrying_far(t)
	await _carrying(t)
	await _winter(t)
	await preload("res://tests/boat_stream_checks.gd").run(t)
	await _erased_water(t)
	await _continues(t)
	await _saving(t)


## A round lake drawn with the real tool, then a boat placed on it.
static func _piers(t) -> void:
	await t._fresh()
	var world = t._world
	var shore := PackedVector2Array([Vector2(350, 210), Vector2(930, 210), Vector2(930, 550), Vector2(350, 550)])
	world._streams.lakes = [shore]
	world._streams.refresh()
	t._tool(Action.PIER)
	t._stroke([Vector2(350, 350)])
	t._tool(Action.PIER)
	t._stroke([Vector2(930, 410)])
	var piers: Array = world.piers_at(0)
	t._check(piers.size() == 2, "Two piers fit on opposite shores")
	if piers.size() != 2: return
	var west = piers[0]
	var east = piers[1]
	t._check(west.flag != east.flag and west.transform.x.dot(east.transform.x) < -0.99, "Opposite piers face inward and have different flags")
	t._stroke([west.position, Vector2(350, 315)])
	t._check(west.position.distance_to(Vector2(359, 315)) < 2.0, "A pier can be moved along the shore")
	world._undo_last_track()
	t._check(west.position.distance_to(Vector2(359, 350)) < 2.0, "Undo restores the pier pose")
	world._redo_last_action()
	t._check(west.position.distance_to(Vector2(359, 315)) < 2.0, "Redo restores the moved pier")
	var route: Dictionary = world.pier_route(west, east)
	var return_route: Dictionary = world.pier_route(east, west)
	t._check(not route.is_empty() and not return_route.is_empty() and route.length > west.access().berth.distance_to(east.access().berth), "Routes work in both directions and include both manoeuvres")
	var original_length: float = route.length
	route.length = -1.0
	route.points = PackedVector2Array()
	t._check(world.pier_route(west, east).length == original_length and not world.pier_route(west, east).points.is_empty(), "A caller cannot corrupt a cached pier route")
	world.world_state.notify_edited()
	var after_edit: Dictionary = world.pier_route(west, east)
	t._check(not after_edit.is_empty() and world._pier_routes_revision == world.world_state.revision and world._pier_routes.size() == 1, "A world edit invalidates the routes in both directions")
	world._undo_last_track()
	var moved_route: Dictionary = world.pier_route(west, east)
	var fresh_route: Dictionary = world.route_to_pier(west.access().berth, east)
	t._check(not moved_route.is_empty() and moved_route == fresh_route and moved_route.points != after_edit.points, "Undoing a pier move rebuilds its route")
	world._redo_last_action()
	t._tool(Action.PERSON)
	t._stroke([west.waiting_points()[0]])
	t._check(world._cargo.size() == 1 and world._cargo[0].get_parent() == west, "A person can be placed on the deck by hand")
	# This pier test checks geometry and persistence; the person has just arrived
	# and must not start a passenger trip during the docking fixtures.
	world._cargo[0].arrived = true
	world._cargo[0].trip_to = null
	var boat: Boat = _boat_on(t, Vector2(530, 270))
	boat.set_process(false)
	for fixture in [[Vector2(530, 270), west], [Vector2(760, 485), east]]:
		boat.teleport(fixture[0])
		var safe := true
		for step in 400:
			var previous := boat.position
			boat._process(0.1)
			safe = safe and boat.on_water and boat.nav.can_see(previous, boat.position, boat.part)
			safe = safe and not west.blocks_lane(previous, boat.position, boat.rotation) and not east.blocks_lane(previous, boat.position, boat.rotation)
			safe = safe and previous.distance_to(boat.position) <= Boat.MAX_SPEED * 0.1 + 0.02
			if boat.docked_pier() != null: break
		t._check(safe and boat.docked_pier() == fixture[1], "The boat docks on the expected shore without crossing either deck or leaving safe water")
	world._set_season("winter")
	var stopped := boat.position
	for step in 15: boat._process(0.1)
	t._check(boat.frozen and boat.docked_pier() == null and boat.position == stopped, "Ice suspends docking")
	world._set_season("spring")
	boat._process(0.1)
	t._check(boat.docked_pier() == east, "Thaw restores the berth")
	boat.toggle_mode()
	for step in 100: boat._process(0.1)
	t._check(not east.in_lane(boat.position) and boat.sailing(), "Free sailing backs out of the narrow berth before turning")
	boat.toggle_mode()
	for step in 400:
		boat._process(0.1)
		if boat.docked_pier() != null: break
	var origin: Node2D = boat.docked_pier()
	var destination: Node2D = west if origin == east else east
	t._check(origin != null and boat.request_dock(destination), "A future passenger trip can request a specific pier")
	for step in 400:
		boat._process(0.1)
		if boat.docked_pier() == destination: break
	t._check(boat.docked_pier() == destination, "A boat departs one berth and docks at the requested other pier")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(world)))
	t._check(WorldStore.validate(saved), "Piers and a character on a pier validate after a JSON round trip")
	await t._fresh()
	world = t._world
	WorldStore.restore(world, saved)
	piers = world.piers_at(0)
	boat = world._boats[0]
	boat.set_process(false)
	boat._process(0.1)
	t._check(piers.size() == 2 and piers[0].flag != piers[1].flag and world._cargo[0].get_parent() == piers[0], "Both flags and the person on the deck survive loading")
	t._check(boat.docked_pier() != null, "A restored boat recognises its berth")
	var docked: Node2D = boat.docked_pier()
	if docked != null:
		t._tool(Action.ERASE)
		t._stroke([docked.entry_point()])
		boat._process(0.1)
		t._check(docked not in world._features and boat.docked_pier() != docked, "Removing an occupied pier clears the dock")
		world._undo_last_track()
		boat._process(0.1)
		t._check(docked in world._features and boat.docked_pier() == docked, "Undo restores the pier and berth")
		world._redo_last_action()
		t._check(docked not in world._features, "Redo removes the pier again")
	t._tool(Action.STREAM_ERASE)
	t._stroke([Vector2(650, 370)])
	boat._process(0.1)
	t._check(world._streams.lakes.is_empty() and world.piers_at(0).is_empty() and not boat.on_water and boat.docked_pier() == null, "Removing the lake stops docking and invalidates its remaining pier")
	# A diagonal shore offers the same aligned lane; a narrow inlet has no approach.
	await t._fresh()
	world = t._world
	var sloped := PackedVector2Array([Vector2(400, 190), Vector2(900, 320), Vector2(820, 620), Vector2(320, 490)])
	for direction in 2:
		world._streams.lakes = [sloped]
		world._streams.refresh()
		t._tool(Action.PIER)
		t._stroke([Vector2(640, 252)])
		var diagonal: Array = world.piers_at(0)
		t._check(diagonal.size() == 1 and absf(diagonal[0].transform.x.x) > 0.15 and diagonal[0].transform.x.y > 0.9, "A diagonal bank has a valid inward-facing approach in either winding")
		world._undo_last_track()
		sloped.reverse()
	await t._fresh()
	world = t._world
	world._streams.lakes = [PackedVector2Array([Vector2(350, 290), Vector2(900, 290), Vector2(900, 540), Vector2(560, 540), Vector2(560, 390), Vector2(350, 390)])]
	world._streams.refresh()
	t._tool(Action.PIER)
	t._stroke([Vector2(350, 340)])
	t._check(world._features.is_empty(), "A narrow inlet has no safe approach")


## A rectangular lake with two piers and one waiting figure. The boat is placed
## on open water with automatic processing off, so tests step it themselves.
static func _passenger_world(t, boat_point := Vector2(530, 270), from_east := false, angle := 0.0) -> Dictionary:
	await t._fresh()
	var world = t._world
	var center := Vector2(640, 380)
	var shore := PackedVector2Array([Vector2(350, 210), Vector2(930, 210), Vector2(930, 550), Vector2(350, 550)])
	if not is_zero_approx(angle):
		for i in shore.size(): shore[i] = center + (shore[i] - center).rotated(angle)
		boat_point = center + (boat_point - center).rotated(angle)
	world._streams.lakes = [shore]
	world._streams.refresh()
	var pier_points := [Vector2(350, 350), Vector2(930, 410)]
	if not is_zero_approx(angle):
		for i in 2: pier_points[i] = center + (pier_points[i] - center).rotated(angle)
	for point in pier_points:
		t._tool(Action.PIER)
		t._stroke([point])
	var piers: Array = world.piers_at(0)
	if piers.size() != 2:
		t._check(false, "A passenger fixture needs two piers")
		return {}
	var west = piers[0]
	var east = piers[1]
	var source = east if from_east else west
	t._tool(Action.PERSON)
	t._stroke([source.waiting_points()[0]])
	if world._cargo.size() != 1:
		t._check(false, "A passenger fixture needs one waiting figure")
		return {}
	var person = world._cargo[0]
	var boat: Boat = _boat_on(t, boat_point)
	if boat == null:
		t._check(false, "A passenger fixture needs a boat")
		return {}
	boat.set_process(false)
	return {"world": world, "west": west, "east": east, "person": person, "boat": boat, "source": source}


## A rotated pier: the walking heading is in world space, the 2D figure stays
## upright, and boarding onto the boat clears the heading like saving does.
static func _rotated_pier_boarding(t) -> void:
	var f: Dictionary = await _passenger_world(t, Vector2(530, 270), false, 0.4)
	if f.is_empty(): return
	var source = f.source
	var person = f.person
	var boat: Boat = f.boat
	t._check(absf(source.global_rotation) > 0.1, "A rotated shore gives the passenger a rotated pier")
	var checked_heading := false
	var boarded := false
	for i in 2000:
		if boat._transfer_phase == "boarding":
			if not checked_heading:
				checked_heading = true
				Support.advance_animations(t, 0.08)
				var expected: float = (source.to_local(source.transfer_point()) - person.position).angle() + source.global_rotation
				t._check(person.is_moving() and absf(angle_difference(person.walk_heading(), expected)) < 0.05, "A walk on a rotated pier reports a world heading")
				t._check(absf(person.global_rotation) < 0.001, "The figure stays upright in 2D on the rotated pier")
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if person.get_parent() == boat:
			boarded = true
			break
	t._check(boarded and is_nan(person.walk_heading()), "Boarding on the boat clears the walk heading")


## Steps the boat until the passenger stands on `destination`. Real frames are
## awaited only while the boarding walk tween runs.
static func _run_passenger(t, boat: Boat, person, destination: Node2D) -> bool:
	for i in 2000:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if person.get_parent() == destination and person.arrived: return true
	t._check(false, "The passenger reaches the destination within the step limit")
	return false


## Steps the boat until the passenger sits on its deck.
static func _board_passenger(t, boat: Boat, person) -> bool:
	for i in 800:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if person.get_parent() == boat: return true
	t._check(false, "The passenger boards within the step limit")
	return false


static func _pier_with_flag(world, flag: int) -> Node2D:
	for pier in world.piers_at(0):
		if pier.flag == flag: return pier
	return null


static func _reload_passengers(t, world) -> Dictionary:
	var saved: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(world)))
	t._check(WorldStore.validate(saved), "A passenger world survives the JSON round trip")
	await t._fresh()
	WorldStore.restore(t._world, saved)
	return saved


## One complete voluntary trip from the west pier to the east pier.
static func _passenger(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = f.person
	var boat: Boat = f.boat
	t._check(world._cargo.size() == 1 and person.get_parent() == west, "A passenger waits on the source pier")
	t._check(person.trip_to == east and person.wish == "boat%d" % east.flag, "The waiting passenger asks for the boat to the other pier")
	var history_depth: int = world._history.size()
	var boarded := false
	var boarded_at_pier := false
	var seat_kind := ""
	var delivered := false
	var transfer_wake := false
	var transfer_pose := false
	for i in 1600:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if boat.wake_visible and boat.mode == Boat.MODE_WAIT:
			transfer_wake = transfer_wake or boat._wake_on_water(boat.wake_phase)
			for boat_pose in world.world_state.read_boats():
				if boat_pose.id == boat.get_instance_id(): transfer_pose = boat_pose.wake and boat_pose.sailing
		if person.get_parent() == boat and not boarded:
			boarded = true
			boarded_at_pier = boat.docked_pier() == west
			for pose in world.world_state.read_payloads():
				if pose.id == person.get_instance_id(): seat_kind = pose.support_kind
		if person.get_parent() == east and person.arrived:
			delivered = true
			break
	t._check(boarded and boarded_at_pier, "The passenger boards only after the boat stopped at the pier")
	t._check(seat_kind == "boat", "The passenger is carried visibly on the boat deck")
	t._check(delivered, "The passenger reaches the other pier")
	t._check(transfer_wake and transfer_pose, "The passenger service in waiting mode shows its checked wake and sailing pose")
	t._check(person.get_parent() == east and person.arrived and person.trip_to == null, "The passenger steps onto the destination pier")
	t._check(not boat.has_passengers() and boat.docked_pier() == east and boat.mode == Boat.MODE_WAIT, "The boat finishes the trip and keeps the chosen waiting mode")
	t._check(world._cargo.size() == 1 and person.get_parent() == east, "The passenger is neither lost nor duplicated")
	t._check(world._history.size() == history_depth, "The automatic trip adds no undo step")
	# After leaving, the figure does not ask for an immediate return trip.
	world._refresh_wishes()
	t._check(person.wish == "" and person.trip_to == null, "An arrived passenger does not ask to go straight back")
	# Deliberately moving the arrived figure is a new journey.
	world._select_tool(Action.HAND)
	t._stroke([person.global_position, west.waiting_points()[1]])
	await Support.settle_animations(t)
	t._check(person.get_parent() == west and not person.arrived and person.trip_to == east, "A carried arrived figure asks for a new crossing")


## The same service while the boat is freely sailing. Tapping the boat mid-crossing
## changes only the mode to resume afterwards.
static func _passenger_sailing(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = f.person
	var boat: Boat = f.boat
	boat.toggle_mode()
	boat._process(0.1)
	t._check(boat.mode == Boat.MODE_SAIL and boat.sailing(), "A sailing boat can pick up a waiting passenger")
	if not await _board_passenger(t, boat, person): return
	t._check(boat.mode == Boat.MODE_SAIL and boat.docked_pier() == west, "Boarding does not change the chosen sailing mode")
	var first: bool = await _run_passenger(t, boat, person, east)
	t._check(first and boat.mode == Boat.MODE_SAIL, "A sailing boat finishes the passenger trip in its mode")
	t._check(person.get_parent() == east and person.arrived and world._cargo.size() == 1, "The passenger leaves the sailing boat on the other pier")
	t._check(boat.sailing(), "After the trip the boat resumes free sailing")
	t._tool(Action.PERSON)
	t._stroke([east.waiting_points()[1]])
	var back = world._cargo[-1]
	t._check(back.get_parent() == east and back.trip_to == west, "A second passenger waits for the return trip")
	var turned := false
	var returned := false
	for i in 2000:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if not turned and boat._transfer_phase == "to_destination" and boat.passengers().has(back):
			boat.toggle_mode()
			turned = boat.mode == Boat.MODE_WAIT
		if back.get_parent() == west and back.arrived:
			returned = true
			break
	t._check(turned, "Tapping the boat during the crossing changes only the mode to resume")
	t._check(returned and boat.mode == Boat.MODE_WAIT, "The return trip finishes and keeps the newly chosen waiting mode")
	t._check(world._cargo.size() == 2, "Two passengers remain, one on each pier")


## Removing and moving piers must never lose or duplicate the waiting figure.
static func _passenger_piers(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = f.person
	var boat: Boat = f.boat
	t._tool(Action.ERASE)
	t._stroke([west.entry_point()])
	t._check(west not in world._features and world._cargo.size() == 1 and person.get_parent() == world._cargo_layer, "Removing the source pier sets the waiting passenger down")
	for i in 20: boat._process(0.1)
	t._check(not boat.has_passengers() and person.get_parent() == world._cargo_layer, "Without its pier the boat boards nobody")
	world._undo_last_track()
	t._check(west in world._features and person.get_parent() == west, "Undo restores the pier and the waiting passenger")
	world._refresh_wishes()
	t._check(person.trip_to == east and person.wish == "boat%d" % east.flag, "The restored passenger asks for the boat again")

	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = f.person
	boat = f.boat
	t._tool(Action.ERASE)
	t._stroke([east.entry_point()])
	t._check(east not in world._features and person.trip_to == null and person.wish == "", "With no destination pier the wish disappears")
	for i in 20: boat._process(0.1)
	t._check(not boat.has_passengers() and person.get_parent() == west, "The boat does not take a passenger with nowhere to go")
	world._undo_last_track()
	world._refresh_wishes()
	t._check(east in world._features and person.trip_to == east and person.wish == "boat%d" % east.flag, "Undo restores the destination and the wish")

	f = await _passenger_world(t, Vector2(530, 270), true)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = f.person
	boat = f.boat
	world._select_tool(Action.HAND)
	var before: Vector2 = west.position
	t._stroke([west.position, Vector2(350, 315)])
	t._check(west.position.distance_to(before) > 20.0 and person.trip_to == west, "A moved destination pier keeps the passenger's wish")
	t._check(await _run_passenger(t, boat, person, west), "The passenger follows the moved pier and arrives")


## A pier deleted while the walk or the crossing runs must not become a false
## destination; a boat without any pier waits instead of searching every frame.
static func _passenger_interruptions(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = f.person
	var boat: Boat = f.boat
	var boarding := false
	for i in 800:
		if boat._transfer_phase == "boarding":
			boarding = true
			break
		boat._process(0.1)
	t._check(boarding, "The interruption test starts the boarding walk")
	t._tool(Action.ERASE)
	t._stroke([east.entry_point()])
	Support.settle_animations(t)
	for i in 10: boat._process(0.1)
	t._check(east not in world._features and not boat.has_passengers() and person.get_parent() == west, "Deleting the destination during boarding cancels it")
	world._undo_last_track()
	world._refresh_wishes()
	t._check(east in world._features and person.trip_to == east, "Undo restores the destination wish after a cancelled boarding")
	t._check(await _run_passenger(t, boat, person, east), "The passenger still travels after the cancelled boarding")

	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = f.person
	boat = f.boat
	if not await _board_passenger(t, boat, person): return
	t._tool(Action.ERASE)
	t._stroke([east.entry_point()])
	for i in 30: boat._process(0.1)
	t._check(east not in world._features and person.get_parent() == west and not person.arrived and world._cargo.size() == 1, "Deleting the target after boarding returns the passenger to the source")
	world._undo_last_track()
	world._refresh_wishes()
	t._check(east in world._features and person.trip_to == east, "Undo restores the target after the returned trip")
	t._check(await _run_passenger(t, boat, person, east), "The passenger still reaches the restored target")

	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = f.person
	boat = f.boat
	if not await _board_passenger(t, boat, person): return
	t._tool(Action.ERASE)
	t._stroke([west.entry_point()])
	t._tool(Action.ERASE)
	t._stroke([east.entry_point()])
	boat._process(0.1)
	t._check(boat._transfer_phase == "stalled" and person.get_parent() == boat, "A loaded boat with no pier stalls and keeps the passenger")
	for i in 5: boat._process(0.1)
	t._check(boat._transfer_phase == "stalled" and boat._transfer_scan_in < 0.9, "A stalled loaded boat waits a second before searching again")
	t._check(world._cargo.size() == 1 and person.get_parent() == boat, "The stalled boat neither loses nor duplicates the passenger")


## A full destination pier gets the exiting passenger only where there is room.
static func _passenger_exit(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = f.person
	var boat: Boat = f.boat
	for point in east.waiting_points():
		t._tool(Action.PERSON)
		t._stroke([point])
	t._check(world._cargo.size() == 3 and world._cargo.filter(func(item): return item.get_parent() == east).size() == 2, "Two figures fill the destination waiting places")
	t._check(await _run_passenger(t, boat, person, east), "A passenger exits even when the waiting places are full")
	var clear: bool = person.get_parent() == east and person.arrived
	for other in world._cargo:
		if other == person or other.get_parent() != east: continue
		clear = clear and other.global_position.distance_to(person.global_position) >= 18.0
	t._check(clear, "The exiting passenger takes a free place on the pier")

	# A completely full pier keeps the passenger aboard until a place is freed.
	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = f.person
	boat = f.boat
	for point in east.waiting_points():
		t._tool(Action.PERSON)
		t._stroke([point])
	world._select_tool(Action.PERSON)
	world._place_person(east.entry_point())
	t._check(world._cargo.size() == 4, "Every place on the destination pier is occupied")
	for i in 2000:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if boat.docked_pier() == east and person.get_parent() == boat: break
	t._check(person.get_parent() == boat and boat.passengers().has(person), "A full pier keeps the exiting passenger aboard")
	var entry_figure = world._cargo[-1]
	world._select_tool(Action.HAND)
	t._stroke([entry_figure.global_position, west.waiting_points()[1]])
	await Support.settle_animations(t)
	for i in 10:
		boat._process(0.1)
		if person.get_parent() == east: break
	t._check(person.get_parent() == east and person.arrived, "A freed place lets the passenger step off")
	t._check(world._cargo.size() == 4, "The wait at a full pier neither loses nor duplicates anyone")


## An erased lake may be saved and drawn again; the saved boat must sail again.
static func _water_recovery(t) -> void:
	await t._fresh()
	await _lake(t)
	var boat: Boat = _boat_on(t, WATER)
	boat.set_process(false)
	t._tool(Action.STREAM_ERASE)
	t._stroke([WATER, WATER + Vector2(30, 0)])
	t._check(t._world._streams.lakes.is_empty(), "The water eraser removes the whole lake")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(t._world)))
	await t._fresh()
	WorldStore.restore(t._world, saved)
	boat = t._world._boats[0]
	boat.set_process(false)
	t._check(not boat.autonomous, "A boat saved without water is a toy")
	var shore := PackedVector2Array()
	for i in 40: shore.append(WATER + Vector2.from_angle(TAU * i / 40) * Vector2(205, 140))
	t._tool(Action.LAKE)
	t._stroke(shore)
	t._check(t._world._streams.lakes.size() == 1 and boat.autonomous, "New water makes the saved boat autonomous again")
	boat._process(0.1)
	t._check(boat.on_water, "The recovered boat accepts the new water")


## Hand lifting, carrying a loaded boat and removing it.
static func _passenger_carrying(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = f.person
	var boat: Boat = f.boat
	world._select_tool(Action.HAND)
	t._stroke([person.global_position, east.waiting_points()[1]])
	t._check(person.get_parent() == east and world._cargo.size() == 1, "A waiting figure can be carried to the other pier")
	t._check(person.trip_to == west and person.wish == "boat%d" % west.flag, "The carried figure now asks for the boat back")
	await Support.settle_animations(t)
	t._check(await _run_passenger(t, boat, person, west), "The carried figure gets the return trip")

	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = f.person
	boat = f.boat
	if not await _board_passenger(t, boat, person): return
	var from: Vector2 = boat.position
	var target := Vector2(600, 300)
	t._mouse(true, t._screen(from))
	var drag := InputEventMouseMotion.new()
	drag.position = t._screen(from + Vector2(70, 0))
	t.root.push_input(drag, true)
	t._mouse(false, t._screen(target))
	t._check(boat.position.distance_to(target) < 2.0 and person.get_parent() == boat, "A loaded boat can be carried with its passenger")
	t._check(await _run_passenger(t, boat, person, east), "After carrying, the passenger still reaches the destination")

	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = f.person
	boat = f.boat
	if not await _board_passenger(t, boat, person): return
	t._tool(Action.ERASE)
	t._stroke([boat.position])
	var placed = person.get_parent()
	t._check(not boat.has_passengers() and world._cargo.size() == 1 and (placed == west or placed == east), "Removing a loaded boat sets the passenger down on a pier")
	world._undo_last_track()
	t._check(world._boats.size() == 1 and boat.passengers().has(person) and person.get_parent() == boat, "Undo returns the boat with its passenger aboard")
	t._check(await _run_passenger(t, boat, person, east) and world._cargo.size() == 1, "The restored boat finishes the interrupted trip")

	# The shared trash target is another way to remove a loaded boat.
	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = f.person
	boat = f.boat
	if not await _board_passenger(t, boat, person): return
	var start: Vector2 = boat.position
	t._mouse(true, t._screen(start))
	var trash_drag := InputEventMouseMotion.new()
	trash_drag.position = t._screen(start + Vector2(60, 0))
	t.root.push_input(trash_drag, true)
	world._remove_carried()
	t._check(boat not in world._boats and not boat.visible and world._cargo.size() == 1 and person.get_parent() != boat, "Trash removes the loaded boat and sets the passenger down")
	t._check(WorldStore.validate(WorldStore.capture(world)), "A world after trashing a loaded boat stays valid")
	world._undo_last_track()
	t._check(world._boats.size() == 1 and boat.passengers().has(person) and person.get_parent() == boat, "Undo restores the trashed loaded boat and its passenger")


## Winter ice, a paused world and erased water keep the passenger safe.
static func _passenger_weather(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var east = f.east
	var person = f.person
	var boat: Boat = f.boat
	if not await _board_passenger(t, boat, person): return
	var stopped: Vector2 = boat.position
	world._set_season("winter")
	for i in 20: boat._process(0.1)
	t._check(boat.frozen and boat.position.distance_to(stopped) < 0.01 and person.get_parent() == boat, "Winter halts the loaded boat without losing the passenger")
	world._set_season("spring")
	t._check(await _run_passenger(t, boat, person, east), "After the thaw the same passenger finishes the trip")
	t._check(world._cargo.size() == 1, "The winter pause neither duplicates nor loses the passenger")

	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	person = f.person
	boat = f.boat
	if not await _board_passenger(t, boat, person): return
	world.set_simulation_paused(true)
	var paused_at: Vector2 = boat.position
	for i in 20: boat._process(0.1)
	t._check(boat.position.distance_to(paused_at) < 0.01 and person.get_parent() == boat, "A paused world keeps the loaded boat still")
	world.set_simulation_paused(false)
	world._streams.erase(boat.position, boat.position, 120)
	world._streams.refresh()
	boat._process(0.1)
	t._check(not boat.on_water and person.get_parent() == boat and world._cargo.size() == 1, "Erasing the water leaves the passenger safely in the boat")
	t._tool(Action.ERASE)
	t._stroke([boat.position])
	t._check(world._cargo.size() == 1 and person.get_parent() == world._cargo_layer, "Removing a stranded boat puts the passenger on the ground")


## Waiting, boarding and seated states survive saving and loading.
static func _passenger_saving(t) -> void:
	# A figure waiting on a pier.
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var boat: Boat = f.boat
	var west_flag: int = west.flag
	var east_flag: int = east.flag
	var saved: Dictionary = await _reload_passengers(t, world)
	var waiting_saved := saved.duplicate(true)
	t._check(saved.cargo.size() == 1 and saved.cargo[0].parent == "pier", "A waiting passenger is saved on the pier")
	world = t._world
	var person = world._cargo[0]
	var loaded_west = _pier_with_flag(world, west_flag)
	var loaded_east = _pier_with_flag(world, east_flag)
	world._refresh_wishes()
	t._check(person.get_parent() == loaded_west and person.trip_to == loaded_east, "Loading restores the waiting passenger and its destination")
	boat = world._boats[0]
	boat.set_process(false)
	t._check(await _run_passenger(t, boat, person, loaded_east), "A loaded waiting passenger still gets the complete trip")

	# A passenger walking towards the docked boat.
	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = f.person
	boat = f.boat
	var walking := false
	for i in 800:
		boat._process(0.1)
		if boat._transfer_phase == "boarding":
			walking = true
			break
	t._check(walking and person.get_parent() == west, "The boarding walk starts at the pier")
	west_flag = west.flag
	east_flag = east.flag
	saved = await _reload_passengers(t, world)
	t._check(saved.cargo[0].parent == "pier", "A boarding passenger is saved safely on the pier")
	world = t._world
	person = world._cargo[0]
	loaded_east = _pier_with_flag(world, east_flag)
	boat = world._boats[0]
	boat.set_process(false)
	t._check(await _run_passenger(t, boat, person, loaded_east), "A reloaded boarding walk finishes with one passenger")

	# A passenger seated in the boat midway across.
	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = f.person
	boat = f.boat
	if not await _board_passenger(t, boat, person): return
	boat.toggle_mode()
	t._check(boat.mode == Boat.MODE_SAIL, "The crossing can switch to sailing before saving")
	west_flag = west.flag
	east_flag = east.flag
	var mode: String = boat.mode
	saved = await _reload_passengers(t, world)
	t._check(saved.cargo.size() == 1 and saved.cargo[0].parent == "boat", "A seated passenger is saved with the boat")
	world = t._world
	person = world._cargo[0]
	boat = world._boats[0]
	boat.set_process(false)
	loaded_west = _pier_with_flag(world, west_flag)
	loaded_east = _pier_with_flag(world, east_flag)
	t._check(person.get_parent() == boat and boat.passengers().has(person), "Loading puts the passenger back into the boat")
	t._check(person.trip_to == loaded_east and boat.mode == mode, "The saved destination and mode survive the crossing")
	t._check(await _run_passenger(t, boat, person, loaded_east), "A reloaded crossing lands at the saved pier, not the nearest one")
	t._check(world._cargo.size() == 1 and person.get_parent() == loaded_east and loaded_west != loaded_east, "The reloaded crossing leaves exactly one passenger")
	t._check(boat.mode == Boat.MODE_SAIL, "The reloaded crossing keeps the chosen sailing mode")

	# Version 34 saves predate the boat passenger but keep a waiting figure on a pier.
	var old: Dictionary = waiting_saved
	old.version = 34
	for record in old.cargo: record.erase("arrived")
	var upgraded := WorldStore._upgrade(old)
	t._check(upgraded.version == WorldStore.VERSION and WorldStore.validate(upgraded), "Version 34 worlds migrate and keep their waiting passenger")
	t._check(upgraded.cargo[0].parent == "pier", "The older save keeps the waiting passenger on its pier")


## A manual boat move is undoable; the trip itself never is.
static func _passenger_history(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var east = f.east
	var person = f.person
	var boat: Boat = f.boat
	if not await _board_passenger(t, boat, person): return
	var depth: int = world._history.size()
	var from: Vector2 = boat.position
	var target := Vector2(600, 300)
	t._mouse(true, t._screen(from))
	var drag := InputEventMouseMotion.new()
	drag.position = t._screen(from + Vector2(70, 0))
	t.root.push_input(drag, true)
	t._mouse(false, t._screen(target))
	t._check(boat.position.distance_to(target) < 2.0 and person.get_parent() == boat, "A loaded boat is undoably carried")
	t._check(world._history.size() > depth, "Carrying a loaded boat records one user action")
	world._undo_last_track()
	t._check(boat.position.distance_to(from) < 2.0 and person.get_parent() == boat and world._cargo.size() == 1, "Undo restores the loaded boat and exactly one passenger")
	world._redo_last_action()
	t._check(boat.position.distance_to(target) < 2.0 and person.get_parent() == boat and world._cargo.size() == 1, "Redo carries the boat and its passenger again")
	world._undo_last_track()
	t._check(boat.position.distance_to(from) < 2.0 and person.get_parent() == boat, "A second undo returns the loaded boat")
	t._check(await _run_passenger(t, boat, person, east), "The undone trip still delivers the passenger")
	t._check(world._history.size() == depth and world._cargo.size() == 1, "Undo, redo and the trip leave one passenger and no extra history")


## Steps the boat until both passengers sit aboard, on their own seats.
static func _board_both(t, boat: Boat, first, second) -> bool:
	for i in 2000:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if boat.passengers().size() == 2 and first.get_parent() == boat and second.get_parent() == boat: return true
	t._check(false, "Both passengers board within the step limit")
	return false


## A second figure waits on the other place of the source pier.
static func _second_waiting(t, world, source: Node2D) -> Node2D:
	t._tool(Action.PERSON)
	t._stroke([source.waiting_points()[1]])
	return world._cargo[-1]


## Two figures share the boat: both board at one pier onto their own seats, the boat
## carries both to the same destination, and the pier service flag follows the run.
static func _passenger_two_seats(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var first = f.person
	var boat: Boat = f.boat
	var second = await _second_waiting(t, world, west)
	Support.settle_animations(t)
	t._check(world._cargo.size() == 2 and second.get_parent() == west and second.trip_to == east, "A second figure waits on the same pier for the same destination")
	var flag_while_fetching := -2
	var boarded := false
	for i in 2000:
		if boat._transfer_phase == "to_source" and flag_while_fetching == -2: flag_while_fetching = boat.service_flag()
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if boat.passengers().size() == 2: boarded = true; break
	t._check(boarded, "Both figures board the boat at the same pier")
	t._check(flag_while_fetching == west.flag, "While it fetches, the boat shows the flag of the pier it sails for")
	Support.settle_animations(t)
	var seat_first: int = boat.seat_index_of(first)
	var seat_second: int = boat.seat_index_of(second)
	t._check(first.get_parent() == boat and second.get_parent() == boat and seat_first != seat_second and seat_first >= 0 and seat_second >= 0, "Each passenger takes its own seat")
	t._check(first.position.distance_to(Boat.SEAT_LOCALS[seat_first]) < 0.5 and second.position.distance_to(Boat.SEAT_LOCALS[seat_second]) < 0.5, "Seated figures sit at their seat places")
	t._check(boat.service_pier() == east and boat.service_flag() == east.flag, "Carrying passengers, the boat shows the flag of their destination")
	var pose_flag := -2
	for pose in world.world_state.read_boats():
		if pose.id == boat.get_instance_id(): pose_flag = pose.service_flag
	t._check(pose_flag == east.flag, "The 3D pose carries the destination flag while passengers are aboard")
	t._check(await _run_passenger(t, boat, first, east), "The first passenger reaches the destination")
	t._check(await _run_passenger(t, boat, second, east), "The second passenger reaches the same destination")
	Support.settle_animations(t)
	t._check(not boat.has_passengers() and world._cargo.size() == 2 and first.get_parent() == east and second.get_parent() == east, "Both passengers leave on the destination pier")
	t._check(boat.service_flag() == -1, "A finished trip drops the service flag")
	pose_flag = -2
	for pose in world.world_state.read_boats():
		if pose.id == boat.get_instance_id(): pose_flag = pose.service_flag
	t._check(pose_flag == -1, "The 3D pose has no service flag once the run is over")


## One free place on a full destination: one passenger steps off, the other waits
## aboard until the dry entry frees as well.
static func _passenger_two_exits(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var first = f.person
	var boat: Boat = f.boat
	var second = await _second_waiting(t, world, west)
	# Occupy one waiting place and the dry entry: a single place stays free.
	t._tool(Action.PERSON)
	t._stroke([east.waiting_points()[0]])
	world._select_tool(Action.PERSON)
	world._place_person(east.entry_point())
	Support.settle_animations(t)
	t._check(world._cargo.size() == 4, "The destination has one free place and two occupied ones")
	t._check(await _board_both(t, boat, first, second), "Both passengers board for the partly full destination")
	var one_left := false
	for i in 2000:
		boat._process(0.1)
		if boat.docked_pier() == east and boat.passengers().size() == 1: one_left = true; break
	t._check(one_left, "The first passenger steps off the partly full pier")
	var stayed = boat.passengers()[0]
	var stepped = first if stayed == second else second
	t._check(stepped.get_parent() == east and stepped.arrived and stayed.get_parent() == boat, "Exactly one passenger steps off; the other waits aboard")
	# A figure boarding from the full pier frees its place, and the passenger aboard steps off.
	var stepped_back := false
	for i in 2000:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if stayed.get_parent() == east and stayed.arrived:
			stepped_back = true
			break
	t._check(stepped_back, "A figure boarding from the full pier frees a place for the passenger aboard")
	var boarded: Array = boat.passengers()
	t._check(boarded.size() == 1 and boarded[0] != stayed and boarded[0] != stepped, "The figure that boarded from the full pier is the one aboard now")
	t._check(world._cargo.size() == 4 and stepped.get_parent() == east and stayed.get_parent() == east, "No passenger is lost or duplicated at the full pier")


## Two figures aboard with different destinations: the boat sails for the nearer one
## first, drops that passenger, then sails for the other.
static func _passenger_two_destinations(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var first = f.person
	var boat: Boat = f.boat
	var second = await _second_waiting(t, world, west)
	first.place(boat, Boat.SEAT_LOCALS[0], false)
	boat.seat_item(first, 0)
	first.trip_to = east
	second.place(boat, Boat.SEAT_LOCALS[1], false)
	boat.seat_item(second, 1)
	second.trip_to = west
	boat._process(0.1)
	t._check(boat.passengers().size() == 2 and boat.service_flag() == west.flag, "The nearer destination is sailed for first")
	for i in 2000:
		boat._process(0.1)
		if second.get_parent() == west and second.arrived: break
	t._check(second.get_parent() == west and second.arrived and first.get_parent() == boat, "The nearer passenger steps off; the other stays aboard")
	boat._process(0.1)
	t._check(boat.service_flag() == east.flag, "After the first drop the boat sails for the other destination")
	t._check(await _run_passenger(t, boat, first, east), "The remaining passenger reaches its own destination")
	t._check(not boat.has_passengers() and world._cargo.size() == 2, "The multi-destination run leaves no one aboard")


## Save and load keep both seats, a removal sets both passengers down, and a version
## 35 save with one passenger upgrades onto seat 0. Undo and redo keep both seats too.
static func _passenger_two_persistence(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var first = f.person
	var boat: Boat = f.boat
	var second = await _second_waiting(t, world, west)
	if not await _board_both(t, boat, first, second): return
	Support.settle_animations(t)
	var seat_first: int = boat.seat_index_of(first)
	var seat_second: int = boat.seat_index_of(second)

	# Undo and redo of a carried boat keep both figures on their seats.
	var depth: int = world._history.size()
	var from: Vector2 = boat.position
	var target := Vector2(600, 300)
	t._mouse(true, t._screen(from))
	var drag := InputEventMouseMotion.new()
	drag.position = t._screen(from + Vector2(70, 0))
	t.root.push_input(drag, true)
	t._mouse(false, t._screen(target))
	t._check(world._history.size() > depth and boat.passengers().size() == 2, "Carrying the boat with two passengers records one user action")
	world._undo_last_track()
	t._check(boat.position.distance_to(from) < 2.0 and boat.seat_index_of(first) == seat_first and boat.seat_index_of(second) == seat_second and world._cargo.size() == 2, "Undo restores both passengers on their own seats")
	world._redo_last_action()
	t._check(boat.position.distance_to(target) < 2.0 and boat.seat_index_of(first) == seat_first and boat.seat_index_of(second) == seat_second, "Redo carries both passengers on their seats again")
	world._undo_last_track()

	# A saved world remembers the seat of each passenger.
	var saved: Dictionary = await _reload_passengers(t, world)
	var seats_saved := []
	for record in saved.cargo:
		if record.parent == "boat": seats_saved.append(int(record.seat))
	t._check(seats_saved.size() == 2 and seats_saved.has(0) and seats_saved.has(1), "Both boat passengers are saved with seat 0 and seat 1")
	var reloaded = t._world
	var loaded_boat = reloaded._boats[0]
	var riders: Array = reloaded._cargo.filter(func(item): return item.get_parent() == loaded_boat)
	t._check(riders.size() == 2 and loaded_boat.seat_index_of(riders[0]) != loaded_boat.seat_index_of(riders[1]), "Loading seats both passengers on different seats")

	# Version 35 saves carry one passenger without a seat; it moves to seat 0.
	var old: Dictionary = saved.duplicate(true)
	old.version = 35
	var kept := []
	var boat_records := 0
	for record in old.cargo:
		if record.parent == "boat":
			boat_records += 1
			if boat_records > 1: continue
			record.erase("seat")
			record.position = [-15.0, 0.0]
		kept.append(record)
	old.cargo = kept
	var upgraded := WorldStore._upgrade(old)
	var upgraded_seat := -1
	for record in upgraded.cargo:
		if record.parent == "boat": upgraded_seat = int(record.seat)
	t._check(upgraded.version == WorldStore.VERSION and WorldStore.validate(upgraded) and upgraded_seat == 0, "A version 35 passenger migrates onto seat 0")
	await t._fresh()
	WorldStore.restore(t._world, upgraded)
	var migrated = t._world._boats[0]
	var migrated_rider: Array = t._world._cargo.filter(func(item): return item.get_parent() == migrated)
	t._check(migrated_rider.size() == 1 and migrated.seat_index_of(migrated_rider[0]) == 0, "The migrated passenger sits on seat 0 after loading")

	# Removing the boat sets both passengers down on piers.
	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	first = f.person
	boat = f.boat
	second = await _second_waiting(t, world, west)
	if not await _board_both(t, boat, first, second): return
	world._remove_boat(boat)
	t._check(not boat.has_passengers() and first.get_parent() is Pier and second.get_parent() is Pier, "Removing the boat sets both passengers down on piers")
	t._check(world._cargo.size() == 2 and first in world._cargo and second in world._cargo, "Removing the boat keeps both passengers in the world")

	# With no pier left, both passengers stay on the ground instead of vanishing.
	f = await _passenger_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	first = f.person
	boat = f.boat
	second = await _second_waiting(t, world, west)
	if not await _board_both(t, boat, first, second): return
	boat._piers = []
	boat.release_passenger_safely()
	t._check(not boat.has_passengers() and first.get_parent() == world._cargo_layer and second.get_parent() == world._cargo_layer, "With no pier left, both passengers are put on the ground")
	t._check(world._cargo.size() == 2 and first in world._cargo and second in world._cargo, "The ground fallback neither loses nor duplicates a passenger")


## A docked boat starts its dock run with a straight wake, not the bend of free sailing.
static func _dock_wake(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var boat: Boat = f.boat
	boat.wake_bend = 3.0
	t._check(boat.request_dock(f.west), "A boat can start a dock run")
	t._check(is_zero_approx(boat.wake_bend), "A dock run starts with a straight wake")


## A destination with no free place still lets its passenger out: a figure boarding from
## the full pier frees a waiting place first, so nobody waits aboard for ever.
static func _passenger_full_pier_boarding(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var east = f.east
	var rider = f.person
	var boat: Boat = f.boat
	if not await _board_passenger(t, boat, rider): return
	# Both waiting places and the dry entry of the destination are taken.
	t._tool(Action.PERSON)
	t._stroke([east.waiting_points()[0]])
	t._tool(Action.PERSON)
	t._stroke([east.waiting_points()[1]])
	world._select_tool(Action.PERSON)
	world._place_person(east.entry_point())
	Support.settle_animations(t)
	t._check(east.free_disembark_spot() == Vector2.INF and world._cargo.size() == 4, "The destination pier is full when the boat arrives")
	t._check(await _run_passenger(t, boat, rider, east), "The passenger aboard steps off the full pier")
	var aboard: Array = boat.passengers()
	t._check(aboard.size() == 1 and aboard[0] != rider and world._cargo.size() == 4, "A figure boarded from the full pier and nobody was lost")


static func _pier_wait_indicator(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var first = f.person
	var boat: Boat = f.boat
	var second = await _second_waiting(t, world, west)
	Support.settle_animations(t)
	if not await _board_both(t, boat, first, second): return
	# Fill every disembark place at east so the full boat must wait at the pier.
	t._tool(Action.PERSON)
	t._stroke([east.waiting_points()[0]])
	t._tool(Action.PERSON)
	t._stroke([east.waiting_points()[1]])
	world._select_tool(Action.PERSON)
	world._place_person(east.entry_point())
	Support.settle_animations(t)
	boat.toggle_mode()
	var docked := false
	for _step in 2000:
		boat._process(0.1)
		if boat.docked_pier() == east:
			docked = true
			break
	t._check(docked, "The full sailing boat reaches the full destination pier")
	for _step in 20: boat._process(0.1)
	t._check(not boat.waiting() and boat.mode_icon() == "sail", "Under 3 s at a full pier keeps the sailing waves")
	for _step in 20: boat._process(0.1)
	t._check(boat.waiting() and boat.mode_icon() == "hourglass", "Waiting over 3 s at a full pier shows the hourglass")
	boat.toggle_mode()
	t._check(not boat.waiting() and boat.mode_icon() == "wait", "Anchor still takes precedence over waiting at a full pier")


## A lifted passenger returns to its seat when the drag is cancelled. While it is lifted
## another figure may take that seat; then the free seat takes it back, and a full boat
## sets it down on a pier. The save keeps two distinct seats afterwards.
static func _passenger_drag_return(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var first = f.person
	var boat: Boat = f.boat
	if not await _board_passenger(t, boat, first): return
	# The boat stays anchored at the pier; a second figure waits there.
	var second = await _second_waiting(t, world, west)
	Support.settle_animations(t)
	world._pick_up_cargo(first, first.global_position)
	t._check(first.get_parent() == world._cargo_layer and boat.seat_index_of(first) == -1 and not boat.has_passengers(), "A lifted passenger leaves its seat")
	for i in 2000:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if second.get_parent() == boat: break
	Support.settle_animations(t)
	t._check(boat.seat_index_of(second) == 0, "The second figure takes the seat freed by the lifted passenger")
	world._cancel_interaction()
	Support.settle_animations(t)
	t._check(first.get_parent() == boat and boat.seat_index_of(first) == 1 and boat.seat_index_of(second) == 0 and boat.passengers().size() == 2, "A cancelled drag takes the free seat when its own seat is taken")
	t._check(world._dragged_cargo == null and world._cargo.size() == 2, "The cancelled drag neither doubles nor loses a figure")

	# Both seats are taken now. A third figure waits on the pier; the next lift frees a
	# seat for it, and a cancelled drag then finds no seat: the lifted figure is set down.
	world._select_tool(Action.PERSON)
	t._stroke([west.waiting_points()[0]])
	var third = world._cargo[-1]
	Support.settle_animations(t)
	t._check(third.get_parent() == west and third.trip_to != null and third.wish.begins_with("boat"), "The third figure waits on the pier and asks for the boat")
	world._pick_up_cargo(first, first.global_position)
	for i in 2000:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if third.get_parent() == boat: break
	Support.settle_animations(t)
	t._check(boat.passengers().size() == 2 and boat.seat_index_of(third) == 1, "A third figure takes the seat freed by the lifted passenger")
	world._cancel_interaction()
	Support.settle_animations(t)
	t._check(first.get_parent() is Pier and not boat.passengers().has(first) and boat.passengers().size() == 2, "A full boat sets the cancelled passenger down on a pier")
	t._check(world._cargo.size() == 3 and world._dragged_cargo == null, "Setting it down neither doubles nor loses a figure")
	var saved: Dictionary = await _reload_passengers(t, world)
	var seats_saved := []
	for record in saved.cargo:
		if record.parent == "boat": seats_saved.append(int(record.seat))
	t._check(seats_saved.size() == 2 and seats_saved.has(0) and seats_saved.has(1), "The save keeps two distinct seats after the cancelled drags")


## A figure that only lies on a boat is no passenger: the save and the history keep it on
## the ground, and no record ever names the seat -1.
static func _passenger_seat_guard(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var person = f.person
	var boat: Boat = f.boat
	person.place(boat, Vector2.ZERO, false)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(world)))
	var record: Dictionary = saved.cargo[0]
	t._check(saved.cargo.size() == 1 and record.parent == "ground" and not record.has("seat"), "A figure lying on a boat without a seat is saved on the ground")
	t._check(WorldStore.validate(saved), "A save with such a figure validates")
	record.parent = "boat"
	record.boat = 0
	record.seat = -1
	t._check(not WorldStore.validate(saved), "A boat passenger naming seat -1 is refused")
	var state: Dictionary = HistoryState.capture(world)
	var kept: Dictionary = state.cargo[0]
	t._check(kept.parent == world._cargo_layer and int(kept.seat) == -1, "History keeps a figure lying on a boat on the ground")
	HistoryState.apply(world, state)
	t._check(person.get_parent() == world._cargo_layer and not boat.has_passengers(), "Applying that history leaves the figure on the ground")


## While a second figure boards a boat already carrying one, the pennant keeps the
## destination of the passenger aboard instead of switching to the pier it boards at.
static func _riding_flag_steady(t) -> void:
	var f: Dictionary = await _passenger_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var first = f.person
	var boat: Boat = f.boat
	if not await _board_passenger(t, boat, first): return
	var second = await _second_waiting(t, world, west)
	Support.settle_animations(t)
	var seen_boarding := false
	var steady := true
	for i in 2000:
		if boat._transfer_phase == "boarding":
			seen_boarding = true
			steady = steady and boat.service_flag() == east.flag
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if second.get_parent() == boat: break
	t._check(seen_boarding and steady, "While a second figure boards, the pennant keeps the destination of the passenger aboard")


## A lake with two sailing piers and a waiting boat, but no other feature.
static func _sailing_world(t) -> Dictionary:
	await t._fresh()
	var world = t._world
	var shore := PackedVector2Array([Vector2(420, 180), Vector2(1000, 180), Vector2(1000, 480), Vector2(420, 480)])
	world._streams.lakes = [shore]
	world._streams.refresh()
	for point in [Vector2(420, 300), Vector2(1000, 360)]:
		t._tool(Action.PIER)
		t._stroke([point])
	var piers: Array = world.piers_at(0)
	if piers.size() != 2:
		t._check(false, "The boat fixture needs two piers")
		return {}
	var boat := _boat_on(t, Vector2(600, 280))
	if boat == null:
		t._check(false, "The boat fixture needs a boat")
		return {}
	boat.set_process(false)
	return {"world": world, "west": piers[0], "east": piers[1], "boat": boat}


## A lake with two sailing piers, a waiting boat and a cottage, but no figure yet.
static func _boat_wish_world(t) -> Dictionary:
	var f: Dictionary = await _sailing_world(t)
	if f.is_empty(): return {}
	var world = f.world
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(210, 170)])
	var houses: Array = world._features.filter(func(feature): return feature.is_house())
	if houses.is_empty():
		t._check(false, "The boat wish fixture needs a cottage")
		return {}
	f["house"] = houses[0]
	return f


static func _figure_at_door(world, house, offset := Vector2.ZERO) -> Node2D:
	var person := Main.Cargo.new()
	person.character_kind = "person"
	world._cargo_layer.add_child(person)
	person.place(world._cargo_layer, world._cargo_layer.to_local(house.door_global() + Vector2(0, 30) + offset), false)
	world._cargo.append(person)
	return person


## Advances the short walk tweens, watching that nobody steps into the lake except
## on the planks of a pier. Returns when every figure stands still.
static func _settle_walks(t, world, items: Array, piers: Array, limit := 500) -> Dictionary:
	var breaches := 0
	var settled := false
	for i in limit:
		Support.advance_animations(t, 0.1)
		for item in items:
			if not is_instance_valid(item) or item.get_parent() != world._cargo_layer: continue
			if not world._streams.near_water(item.global_position): continue
			var on_deck := false
			for pier in piers:
				if Geometry2D.is_point_in_polygon(item.global_position, pier.polygon(pier.BOUNDS)): on_deck = true
			if not on_deck: breaches += 1
		settled = items.all(func(item): return not item.is_moving() and item.walk_goal.is_empty())
		if settled: break
	return {"settled": settled, "breaches": breaches}


## A free boat trip is offered at a house, on the ground and after arriving by
## train or bus, and it alternates with the playground and the garden.
static func _boat_wishes(t) -> void:
	var f: Dictionary = await _boat_wish_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = _figure_at_door(world, f.house)
	var piers: Array = world.sailing_piers()
	t._check(world._walks._goals_for_wish(person, "boat", piers) == world._walks._goals_for_wish(person, "boat"), "Supplied sailing piers preserve boat goals")
	t._check(world._walks._goals_for_wish(person, "boat", []).is_empty() and world._walks._transit_hubs([]).all(func(hub): return hub not in piers), "An explicitly empty pier list is respected")
	t._check(world._walks.plan_transit(person, "boat", piers) == world._walks.plan_transit(person, "boat"), "Supplied piers preserve transit planning")
	world._refresh_wishes()
	t._check(person.wish == "boat", "A figure at a house door wishes for a free boat trip")
	t._check(world.sailing_piers().has(west) and world.sailing_piers().has(east), "Both piers of the lake are ready for a crossing")
	# Direct kind parity at real piers, at the door and on the home pier:
	# _open_places (legacy and pass context) matches the play_spots oracle.
	var boat_places: Array[String] = ["playground", "garden", "boat"]
	var check_open := func(item) -> Array[String]:
		var expected: Array[String] = []
		for spot in world.play_spots(item, piers):
			if not spot.free or spot.slot == "door": continue
			var feat = null
			for cand in world._features:
				if cand.get_instance_id() == spot.feature:
					feat = cand
					break
			if feat == null: continue
			var kind: String = "boat" if feat.kind == "pier" else feat.kind
			if kind not in boat_places or kind in expected: continue
			expected.append(kind)
		return expected
	var door_expected: Array[String] = check_open.call(person)
	t._check(door_expected == ["boat"], "The oracle offers the boat at the house door")
	t._check(world._open_places(person, boat_places, piers) == door_expected, "Legacy open places match the oracle at real piers")
	t._check(world._open_places(person, boat_places, piers, world._wish_pass_context()) == door_expected, "Pass-context open places match the oracle at real piers")
	t._check(world._open_places(person, boat_places, []).is_empty(), "An explicitly empty pier list closes the boat kind")
	person.place(west, west.to_local(west.waiting_points()[0]), false)
	var pier_expected: Array[String] = check_open.call(person)
	t._check(pier_expected == ["boat"], "The oracle keeps the boat open from the home pier via the far pier")
	t._check(world._open_places(person, boat_places, piers, world._wish_pass_context()) == pier_expected, "Pass-context open places match the oracle on the home pier")
	person.place(world._cargo_layer, world._cargo_layer.to_local(Vector2(330, 540)), false)
	person.home = null
	world._refresh_wishes()
	t._check(person.wish == "boat", "A figure on the ground wishes for the boat too")
	world._select_tool(Action.PLAYGROUND)
	world._begin_feature(Vector2(400, 650))
	world._finish_feature()
	world._cancel_feature()
	world._select_tool(Action.GARDEN)
	world._begin_feature(Vector2(900, 650))
	world._finish_feature()
	world._cancel_feature()
	t._check(world._features.any(func(feature): return feature.kind == "playground") and world._features.any(func(feature): return feature.kind == "garden"), "The alternation fixture places a playground and a garden")
	world._refresh_wishes()
	var seen: Dictionary = {}
	for i in 6:
		person.set_wish("")
		world._refresh_wishes()
		seen[person.wish] = true
	t._check(seen.has("boat") and seen.has("playground") and seen.has("garden"), "The boat alternates with the playground and the garden")
	world._set_season("winter")
	world._refresh_wishes()
	t._check(person.wish != "boat", "In winter the boat wish is not offered")
	world._set_season("summer")
	var thawed := false
	for i in 4:
		person.set_wish("")
		world._refresh_wishes()
		if person.wish == "boat": thawed = true
	t._check(thawed, "After the thaw the boat wish comes back")


## No boat, no second pier or no free waiting place means no boat wish at all.
static func _boat_wish_limits(t) -> void:
	var f: Dictionary = await _boat_wish_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = _figure_at_door(world, f.house)
	world._refresh_wishes()
	t._check(person.wish == "boat", "The limits fixture starts with a sailing trip")
	t._tool(Action.ERASE)
	t._stroke([f.boat.position])
	world._refresh_wishes()
	t._check(world.sailing_piers().is_empty() and person.wish == "", "Without a boat the figure does not wish for the trip")
	world._undo_last_track()
	world._refresh_wishes()
	t._check(person.wish == "boat", "Undo brings the boat and the wish back")
	t._tool(Action.ERASE)
	t._stroke([east.entry_point()])
	world._refresh_wishes()
	t._check(world.sailing_piers().is_empty() and person.wish == "", "A single pier offers no crossing")
	world._undo_last_track()
	world._refresh_wishes()
	t._check(person.wish == "boat", "Undo brings the second pier and the wish back")
	var fillers: Array = []
	for pier in [west, east]:
		for point in pier.waiting_points():
			var filler := Main.Cargo.new()
			filler.character_kind = "person"
			pier.add_child(filler)
			filler.place(pier, pier.to_local(point), false)
			filler.arrived = true
			world._cargo.append(filler)
			fillers.append(filler)
	world._refresh_wishes()
	t._check(world.sailing_piers().is_empty() and person.wish == "", "A full pier offers no place to a new passenger")
	fillers[0].place(world._cargo_layer, world._cargo_layer.to_local(Vector2(330, 600)), false)
	world._refresh_wishes()
	t._check(world.sailing_piers().has(west) and person.wish == "boat", "A freed waiting place brings the boat wish back")


## A figure that has just left a train or a bus may wish for the boat as well.
static func _boat_arrivals(t) -> void:
	var f: Dictionary = await _sailing_world(t)
	if f.is_empty(): return
	var world = f.world
	t._tool(Action.TRACK)
	t._stroke([Vector2(120, 100), Vector2(120, 550)])
	t._tool(Action.STATION)
	t._stroke([Vector2(220, 400)])
	var stations: Array = world._all_stations()
	if stations.size() != 1:
		t._check(false, "The arrival fixture needs a station")
	else:
		var rider := Main.Cargo.new()
		rider.character_kind = "person"
		stations[0].add_child(rider)
		rider.place(stations[0], Vector2(0, -52), false)
		rider.arrived = true
		world._cargo.append(rider)
		world._refresh_wishes()
		t._check(rider.wish == "boat", "A figure that has just arrived by train wishes for the boat")

	f = await _sailing_world(t)
	if f.is_empty(): return
	world = f.world
	t._tool(Action.ROAD)
	t._stroke([Vector2(150, 560), Vector2(1150, 560)])
	t._tool(Action.BUS_STOP)
	t._stroke([Vector2(700, 590)])
	var stops: Array = world._features.filter(func(feature): return feature.kind == "bus_stop")
	if stops.size() != 1:
		t._check(false, "The arrival fixture needs a bus stop")
		return
	var bus_rider := Main.Cargo.new()
	bus_rider.character_kind = "person"
	stops[0].add_child(bus_rider)
	bus_rider.place(stops[0], Vector2.ZERO, false)
	bus_rider.arrived = true
	world._cargo.append(bus_rider)
	world._refresh_wishes()
	t._check(bus_rider.wish == "boat", "A figure that has just arrived by bus wishes for the boat")


## The footpath ends at the dry entry and the figure walks over the planks. Two
## figures coming together take different waiting places; a waiting passenger
## never sets off on foot to the other pier.
static func _pier_walks(t) -> void:
	var f: Dictionary = await _boat_wish_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = _figure_at_door(world, f.house)
	var walks = world._walks
	walks.set_process(false)
	world._refresh_wishes()
	t._check(person.wish == "boat", "The walk fixture starts with a boat wish")
	world._walkways.paths.append(PackedVector2Array([person.global_position, Vector2(320, 300), west.entry_point()]))
	world._walkways.refresh()
	var anchors: Array = world._walk_anchors()
	t._check(anchors.any(func(point): return point.distance_to(west.entry_point()) < 0.5), "A footpath can end at the dry entry of the pier")
	var depth: int = world._history.size()
	t._check(walks.start(person), "A figure with a boat wish sets off along the footpath")
	var result: Dictionary = await _settle_walks(t, world, [person], [west, east])
	t._check(result.settled and person.get_parent() == west, "The figure walks to the pier and steps onto its planks")
	t._check(not person.arrived and person.trip_to == null, "A new passenger waits on the pier without a chosen trip yet")
	t._check(result.breaches == 0, "The walk uses the dry entry and the planks, never the water")
	t._check(world._history.size() == depth, "Walking onto the pier adds no undo step")
	t._check(Array(west.waiting_points()).any(func(spot): return person.global_position.distance_to(spot) < 3.0), "The figure stops at a waiting place on the planks")
	# Two figures coming along the same footpath must not choose one place.
	var second = _figure_at_door(world, f.house, Vector2(20, 0))
	person.place(world._cargo_layer, world._cargo_layer.to_local(f.house.door_global() + Vector2(0, 30)), false)
	world._refresh_wishes()
	t._check(person.wish == "boat" and second.wish == "boat", "Both figures at the door wish for the boat")
	t._check(walks.start(person) and walks.start(second), "Both figures set off together")
	var together: Dictionary = await _settle_walks(t, world, [person, second], [west, east])
	t._check(together.settled and person.get_parent() == west and second.get_parent() == west, "Both figures reach the pier")
	t._check(person.global_position.distance_to(second.global_position) >= 18.0, "Two figures coming onto the planks take different waiting places")
	t._check(together.breaches == 0, "Neither figure crosses water on the way")
	world._refresh_wishes()
	t._check(person.wish == "boat%d" % east.flag and person.trip_to == east, "A waiting passenger asks for the boat to the other pier")
	world._walkways.paths.append(PackedVector2Array([west.entry_point(), Vector2(600, 160), east.entry_point()]))
	world._walkways.refresh()
	t._check(not walks.start(person), "A waiting passenger never sets off on foot to the other pier")
	Support.settle_animations(t)
	t._check(person.get_parent() == west and person.global_position.distance_to(second.global_position) >= 18.0, "The waiting passengers stay apart on their pier")
	world._set_season("winter")
	world._refresh_wishes()
	t._check(person.wish == "" and person.trip_to == east, "On winter ice the waiting passenger hides the boat wish but keeps its pier")
	t._check(second.wish == "", "The other waiting passenger hides the boat wish too")
	world._set_season("summer")
	world._refresh_wishes()
	t._check(person.wish == "boat%d" % east.flag and person.trip_to == east, "After the thaw the waiting passenger asks for the boat again")


## After leaving the boat the figure wishes for a playground or its own free home
## and walks down the planks through the dry entry.
static func _pier_arrival_wish(t) -> void:
	# A free house to go home to.
	var f: Dictionary = await _boat_wish_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var house = f.house
	var boat: Boat = f.boat
	var walks = world._walks
	walks.set_process(false)
	var person = _figure_at_door(world, house)
	person.home = house
	person.place(west, west.to_local(west.waiting_points()[0]), false)
	world._refresh_wishes()
	t._check(person.trip_to == east, "The passenger on the pier chooses the other pier")
	t._check(await _run_passenger(t, boat, person, east), "The boat carries the passenger to the other pier")
	Support.settle_animations(t)
	world._refresh_wishes()
	t._check(person.wish == "house", "After leaving the boat the figure wishes for its own free home")
	world._walkways.paths.append(PackedVector2Array([east.entry_point(), Vector2(1049, 140), Vector2(600, 130), house.door_global()]))
	world._walkways.refresh()
	t._check(walks.start(person), "The arrived figure sets off home from the pier")
	var home_walk: Dictionary = await _settle_walks(t, world, [person], [west, east])
	t._check(home_walk.settled and person.inside() and person.get_parent() == house, "The figure walks down the planks, through the dry entry and home")
	t._check(home_walk.breaches == 0, "The walk down from the pier never crosses water")

	# A free playground at the other side of the lake.
	f = await _boat_wish_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	boat = f.boat
	walks = world._walks
	walks.set_process(false)
	# The home is reached by a footpath from the west pier: a boat back there is a real option.
	world._walkways.paths.append(PackedVector2Array([west.entry_point(), Vector2(300, 240), f.house.door_global()]))
	world._walkways.refresh()
	world._select_tool(Action.PLAYGROUND)
	world._begin_feature(Vector2(1150, 650))
	world._finish_feature()
	world._cancel_feature()
	var parks: Array = world._features.filter(func(feature): return feature.kind == "playground")
	if parks.is_empty():
		t._check(false, "The pier arrival needs a playground")
		return
	var park = parks[0]
	person = _figure_at_door(world, f.house)
	person.place(west, west.to_local(west.waiting_points()[0]), false)
	world._refresh_wishes()
	t._check(await _run_passenger(t, boat, person, east), "A second passenger leaves the boat on the far pier")
	Support.settle_animations(t)
	world._refresh_wishes()
	t._check(person.wish == "playground", "After leaving the boat the figure wishes for the free playground")
	# No footpath from the far pier yet: the figure waits on the pier. Its fallback home
	# wish must not send it back on the boat to the pier it has just left.
	var waits: bool = not walks.start(person)
	Support.advance_animations(t, 4.0)
	t._check(waits and person.get_parent() == east and person.arrived and person.trip_to == null and not person.is_moving(), "Without a footpath the arrived figure waits on the far pier, not a boat back")
	t._check(person.wish == "playground", "The waiting arrived figure keeps its playground wish")
	world._walkways.paths.append(PackedVector2Array([east.entry_point(), park.position + Vector2(270, -150), park.position + Vector2(260, 255), park.to_global(Vector2(0, 115.0))]))
	world._walkways.refresh()
	t._check(walks.start(person), "The figure sets off to the playground from the pier")
	var park_walk: Dictionary = await _settle_walks(t, world, [person], [west, east])
	t._check(park_walk.settled and person.get_parent() == park and not person.play_slot.is_empty(), "The figure reaches the playground from the pier")
	t._check(park_walk.breaches == 0, "The walk to the playground never crosses water")


## Saving and undo/redo in the middle of a walk to the pier keep the goal and the
## restored boats make the pier sailing again.
static func _pier_saving_history(t) -> void:
	var f: Dictionary = await _boat_wish_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = _figure_at_door(world, f.house)
	var walks = world._walks
	walks.set_process(false)
	world._refresh_wishes()
	world._walkways.paths.append(PackedVector2Array([person.global_position, Vector2(320, 300), west.entry_point()]))
	world._walkways.refresh()
	t._check(walks.start(person), "The saving fixture starts a walk to the pier")
	Support.advance_animations(t, 0.3)
	var data := Main.WorldStore.capture(world)
	var walk_records: Array = data.cargo.filter(func(record): return record.get("walk_slot", "") == "pier_entry")
	t._check(walk_records.size() == 1 and Main.WorldStore.validate(data), "A walk to the pier is saved with the pier_entry slot")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(data))
	t._check(Main.WorldStore.validate(saved), "The pier walk survives the JSON round trip")
	await t._fresh()
	Main.WorldStore.restore(t._world, saved)
	var loaded = t._world._cargo[0]
	var loaded_piers: Array = t._world.piers_at(0)
	t._check(loaded.is_moving() and not loaded.walk_goal.is_empty(), "After loading the figure sets off again towards the pier")
	var loaded_walk: Dictionary = await _settle_walks(t, t._world, [loaded], loaded_piers)
	t._check(loaded_walk.settled and loaded.get_parent() in loaded_piers, "The loaded walk reaches a pier again")

	# Undo and redo in the middle of the same walk.
	f = await _boat_wish_world(t)
	if f.is_empty(): return
	world = f.world
	west = f.west
	east = f.east
	person = _figure_at_door(world, f.house)
	walks = world._walks
	walks.set_process(false)
	world._refresh_wishes()
	world._walkways.paths.append(PackedVector2Array([person.global_position, Vector2(320, 300), west.entry_point()]))
	world._walkways.refresh()
	var before := HistoryState.capture(world)
	t._check(walks.start(person), "The undo fixture starts a walk to the pier")
	Support.advance_animations(t, 0.3)
	var after := HistoryState.capture(world)
	t._check(not person.walk_goal.is_empty(), "The figure is still walking when the state is captured")
	world._push_history({"kind": "state", "before": before, "after": after})
	world._undo_last_track()
	t._check(person.get_parent() == world._cargo_layer and not person.is_moving() and person.walk_goal.is_empty(), "Undo puts the walking figure back at its start")
	world._redo_last_action()
	t._check(person.is_moving() and not person.walk_goal.is_empty(), "Redo makes the figure walk to the pier again")
	var redone: Dictionary = await _settle_walks(t, world, [person], [west, east])
	t._check(redone.settled and person.get_parent() == west, "The redone walk reaches the pier")


## The 3D ring on the planks is offered only where a boat really sails, and a tap
## moves the figure there with one undo step.
static func _pier_figure_move(t) -> void:
	var f: Dictionary = await _boat_wish_world(t)
	if f.is_empty(): return
	var world = f.world
	var west = f.west
	var east = f.east
	var person = _figure_at_door(world, f.house)
	world._refresh_wishes()
	var spots: Array = world.play_spots(person).filter(func(spot): return spot.slot == "pier_entry")
	t._check(spots.size() == 2, "Both sailing piers offer a place on the planks")
	if spots.size() != 2: return
	var spot: Dictionary = spots.filter(func(entry): return entry.feature == west.get_instance_id())[0]
	t._check(spot.point.distance_to(west.waiting_points()[0]) < 0.5 or spot.point.distance_to(west.waiting_points()[1]) < 0.5, "The ring lies on a waiting place of the planks")
	t._check(spot.approach.distance_to(west.entry_point()) < 0.5 and is_equal_approx(spot.height, 0.158) and spot.free, "The ring leads to the dry entry and sits on the planks")
	person.place(west, west.to_local(west.waiting_points()[0]), false)
	world._refresh_wishes()
	spots = world.play_spots(person).filter(func(spot): return spot.slot == "pier_entry")
	t._check(spots.all(func(entry): return entry.feature != west.get_instance_id()), "The pier the figure stands on offers no ring")
	person.place(world._cargo_layer, world._cargo_layer.to_local(f.house.door_global() + Vector2(0, 30)), false)
	world._refresh_wishes()
	world._set_season("winter")
	t._check(world.play_spots(person).filter(func(entry): return entry.slot == "pier_entry").is_empty(), "In winter the planks offer no ring")
	world._set_season("summer")
	t._tool(Action.ERASE)
	t._stroke([f.boat.position])
	t._check(world.play_spots(person).filter(func(entry): return entry.slot == "pier_entry").is_empty(), "Without a boat there is no ring on the planks")
	world._undo_last_track()
	t._check(not world.play_spots(person).filter(func(entry): return entry.slot == "pier_entry").is_empty(), "Undo brings the boat and its ring back")
	t._tool(Action.ERASE)
	t._stroke([east.entry_point()])
	t._check(world.play_spots(person).filter(func(entry): return entry.slot == "pier_entry").is_empty(), "A single pier offers no ring")
	world._undo_last_track()
	var depth: int = world._history.size()
	t._check(world.request_figure_move(person.get_instance_id(), west.get_instance_id(), "pier_entry", true), "The 3D ring sends the figure onto the planks")
	t._check(person.get_parent() == west and not person.arrived and person.trip_to == east, "The figure stands on the planks and asks for the other pier")
	t._check(world._history.size() == depth + 1, "The 3D move to the pier is one undo step")
	Support.settle_animations(t)
	world._undo_last_track()
	t._check(person.get_parent() == world._cargo_layer, "Undo returns the figure from the planks")
	world._redo_last_action()
	t._check(person.get_parent() == west and not person.arrived, "Redo puts the figure back onto the planks")


static func _lake(t, centre := WATER, radii := Vector2(205, 140), steps := 40) -> void:
	BoatTestSupport.lake(t, centre, radii, steps)


static func _boat_on(t, point: Vector2) -> Boat:
	return BoatTestSupport.boat_on(t, point)


static func _placing(t) -> void:
	await t._fresh()
	await _lake(t)
	t._check(t._world._streams.lakes.size() == 1, "A boat test starts with one drawn lake")
	t._tool(Action.BOAT)
	t._stroke([WATER + Vector2(430, 0)])
	t._check(t._world._boats.is_empty(), "A boat cannot be placed on dry land")
	t._stroke([WATER + Vector2(190, 0)])
	t._check(t._world._boats.is_empty(), "A boat cannot stand with its hull over the bank")
	var boat: Boat = _boat_on(t, WATER)
	t._check(boat != null and t._world._boats.size() == 1, "A boat is placed on open water")
	t._check(boat.mode == Boat.MODE_WAIT, "A new boat waits")
	t._check(t._world._tool == Action.HAND, "Placing a boat returns to the hand")
	boat.set_process(false)
	var still := boat.position
	for i in 8: boat._process(0.25)
	t._check(boat.position.distance_to(still) < 0.01 and not boat.sailing(), "A waiting boat does not move")
	# A tap switches to free sailing; the same tap never carries the boat.
	var before: int = t._world._history.size()
	t._stroke([WATER])
	t._check(boat.mode == Boat.MODE_SAIL and t._world._history.size() == before + 1, "A tap switches the mode as one undo step")
	t._stroke([WATER])
	t._check(boat.mode == Boat.MODE_WAIT, "A second tap waits again")
	t._stroke([WATER])
	t._check(boat.mode == Boat.MODE_SAIL, "The tap toggles without moving the boat")


static func _sailing(t) -> void:
	await t._fresh()
	await _lake(t)
	var boat: Boat = _boat_on(t, WATER)
	boat.set_process(false)
	boat.toggle_mode()
	var start := boat.position
	var travelled := 0.0
	var furthest := 0.0
	var last := boat.position
	var last_heading := boat.rotation
	var smooth := true
	var inside := true
	var saw_wake := false
	for i in 90:
		boat._process(0.1)
		# No frame turns the bow by more than the boat is allowed to.
		smooth = smooth and absf(wrapf(boat.rotation - last_heading, -PI, PI)) <= Boat.TURN_RATE * 0.1 + 0.02
		last_heading = boat.rotation
		travelled += last.distance_to(boat.position)
		furthest = maxf(furthest, start.distance_to(boat.position))
		last = boat.position
		inside = inside and boat.nav != null and boat.nav.contains(boat.position, boat.part)
		saw_wake = saw_wake or boat.wake_visible
	t._check(travelled > 120.0, "A sailing boat makes way on its own")
	t._check(furthest > 80.0, "A sailing boat leaves its starting point")
	t._check(smooth, "The bow turns at the limited rate, never in a jump")
	t._check(inside, "The whole hull stays on safe water while sailing")
	t._check(saw_wake, "A moving boat shows a wake on deep water")
	# The 3D view reads the same pose, so both views cannot drift apart.
	var poses: Array = t._world.world_state.read_boats()
	var pose = poses[0] if not poses.is_empty() else null
	t._check(pose != null and pose.transform.origin.distance_to(boat.position) < 0.01 and absf(wrapf(pose.transform.get_rotation() - boat.rotation, -PI, PI)) < 0.001, "The 3D pose follows the 2D boat")
	t._check(pose != null and pose.sailing == boat.sailing() and pose.mode == boat.mode, "The 3D pose carries the mode and sailing state")


## The corners of the turned hull, in map units, around the boat's origin.
static func _hull_corners(heading: float, point: Vector2) -> Array:
	var basis := Transform2D(heading, point)
	var corners: Array = []
	for local in [Vector2(BoatArt.LENGTH * 0.5, 0), Vector2(-BoatArt.LENGTH * 0.5, 0),
			Vector2(0, BoatArt.HALF_WIDTH), Vector2(0, -BoatArt.HALF_WIDTH),
			Vector2(BoatArt.LENGTH * 0.5, BoatArt.HALF_WIDTH), Vector2(BoatArt.LENGTH * 0.5, -BoatArt.HALF_WIDTH),
			Vector2(-BoatArt.LENGTH * 0.5, BoatArt.HALF_WIDTH), Vector2(-BoatArt.LENGTH * 0.5, -BoatArt.HALF_WIDTH)]:
		corners.append(basis * local)
	return corners


## A U-shaped lake: its reflex corners are where the rounded 3D water used to grow
## past the drawn map shore. Every accepted place must keep the whole turned hull
## inside the map polygon.
static func _shore_safety(t) -> void:
	await t._fresh()
	var shore: Array[Vector2] = [Vector2(380, 200), Vector2(880, 200), Vector2(880, 560),
		Vector2(700, 560), Vector2(700, 380), Vector2(640, 380), Vector2(640, 560),
		Vector2(380, 560), Vector2(380, 200)]
	t._tool(Action.LAKE)
	t._stroke(shore)
	t._check(t._world._streams.lakes.size() == 1, "A U-shaped lake is drawn")
	var lake: PackedVector2Array = t._world._streams.lakes[0]
	var accepted := 0
	var escaped := 0
	for x in range(420, 861, 40):
		for y in range(240, 541, 40):
			for heading in [0.0, PI * 0.25, -PI * 0.25, PI * 0.5]:
				var point := Vector2(x, y)
				if not t._world._boat_placement(point, heading).valid: continue
				accepted += 1
				for corner in _hull_corners(heading, point):
					if not Geometry2D.is_point_in_polygon(corner, lake): escaped += 1
	t._check(accepted > 20, "Open water of a U lake accepts boats")
	t._check(escaped == 0, "Every accepted boat place keeps the turned hull inside the drawn shore")
	# A boat sailing there never crosses the map shore either, whatever its heading.
	var boat: Boat = _boat_on(t, Vector2(520, 470))
	boat.set_process(false)
	boat.toggle_mode()
	var outside := 0
	for i in 160:
		boat._process(0.1)
		for corner in _hull_corners(boat.rotation, boat.position):
			if not Geometry2D.is_point_in_polygon(corner, lake): outside += 1
	t._check(outside == 0, "A sailing boat never turns its hull over the drawn shore")
	# The narrow arm is closed for the hull: the boat keeps to the reachable part.
	if boat.nav != null:
		var other := boat.nav.part_at(Vector2(520, 240))
		t._check(other != boat.part, "A narrow neck separates the two arms for the whole hull")


## Without a safe goal the boat waits without spending its own decisions.
static func _waits(t) -> void:
	await t._fresh()
	await _lake(t, WATER, Vector2(80, 65))
	var boat: Boat = _boat_on(t, WATER)
	t._check(boat != null, "A small lake still takes a boat")
	boat.set_process(false)
	boat.toggle_mode()
	boat._process(0.1)
	var before: int = boat._rng.state
	for i in 15: boat._process(0.1)
	t._check(boat._rng.state == before, "Waiting for a goal does not spend the boat's decisions")
	t._check(boat.speed < 0.5 and not boat.wake_visible, "Without a goal the boat stands still")


static func _nav_for(lake: PackedVector2Array) -> LakeNavigation:
	var nav := LakeNavigation.new()
	var profile: Dictionary = Scenery.lake_profile(lake)
	nav.build(lake, BoatArt.HULL_RADIUS, profile.water)
	return nav


static func _nav_area(nav: LakeNavigation) -> float:
	var total := 0.0
	for part in nav.parts:
		total += absf(LakeNavigation._signed_area(part))
	return total


## The same lake must be safe whether its shore was drawn clockwise or counter-
## clockwise. The real placement path is checked too, not only LakeNavigation.
static func _orientation(t) -> void:
	var rectangle := PackedVector2Array([Vector2(360, 300), Vector2(900, 300),
		Vector2(900, 520), Vector2(360, 520), Vector2(360, 300)])
	var reverse := rectangle.duplicate()
	reverse.reverse()
	var forward_nav := _nav_for(rectangle)
	var reverse_nav := _nav_for(reverse)
	t._check(forward_nav.valid() and reverse_nav.valid(), "A rectangle is safe water in both drawing directions")
	t._check(absf(_nav_area(forward_nav) - _nav_area(reverse_nav)) < 1.0, "Both drawing directions give the same safe area")
	var same := true
	for point in [Vector2(500, 360), Vector2(630, 410), Vector2(760, 460)]:
		same = same and forward_nav.part_at(point) == reverse_nav.part_at(point) and forward_nav.part_at(point) >= 0
	t._check(same, "Both drawing directions contain the same water points")
	# Holes are classified by winding, not mistaken for separate sailable parts.
	var outer := PackedVector2Array([Vector2(500, 600), Vector2(700, 600), Vector2(700, 700), Vector2(500, 700)])
	var hole := PackedVector2Array([Vector2(560, 630), Vector2(560, 670), Vector2(640, 670), Vector2(640, 630)])
	var reverse_outer := outer.duplicate()
	var reverse_hole := hole.duplicate()
	reverse_outer.reverse()
	reverse_hole.reverse()
	var pieces := LakeNavigation.filled([outer, hole])
	var reverse_pieces := LakeNavigation.filled([reverse_outer, reverse_hole])
	t._check(pieces.size() == 1 and reverse_pieces.size() == 1, "A hole is not a separate sailable part in either winding")
	t._check(absf(absf(LakeNavigation._signed_area(pieces[0])) - absf(LakeNavigation._signed_area(reverse_pieces[0]))) < 0.1, "Hole classification is independent of winding")
	for flip in [false, true]:
		await t._fresh()
		var stroke := Array(rectangle)
		if flip: stroke.reverse()
		t._tool(Action.LAKE)
		t._stroke(stroke)
		var boat: Boat = _boat_on(t, Vector2(630, 410))
		t._check(boat != null, "A boat is placed on the rectangle drawn %s" % ("against the clock" if flip else "with the clock"))
		if boat == null: continue
		boat.set_process(false)
		boat.toggle_mode()
		var start := boat.position
		var inside := true
		for i in 80:
			boat._process(0.1)
			inside = inside and boat.nav != null and boat.nav.contains(boat.position, boat.part)
		t._check(inside and boat.position.distance_to(start) > 20.0, "A boat sails in the rectangle drawn %s" % ("against the clock" if flip else "with the clock"))
	# A concave bay must stay safe in both directions: the fix must not trade
	# orientation for a hull that cuts across the headland.
	var shore: Array[Vector2] = [Vector2(380, 250), Vector2(860, 250), Vector2(860, 420),
		Vector2(680, 420), Vector2(680, 520), Vector2(380, 520), Vector2(380, 250)]
	for flip in [false, true]:
		await t._fresh()
		var stroke := shore.duplicate()
		if flip: stroke.reverse()
		t._tool(Action.LAKE)
		t._stroke(stroke)
		var lake: PackedVector2Array = t._world._streams.lakes[0]
		var boat: Boat = _boat_on(t, Vector2(560, 470))
		t._check(boat != null, "A boat is placed in the concave lake drawn %s" % ("against the clock" if flip else "with the clock"))
		if boat == null: continue
		boat.set_process(false)
		boat.toggle_mode()
		var outside := 0
		for i in 120:
			boat._process(0.1)
			for corner in _hull_corners(boat.rotation, boat.position):
				if not Geometry2D.is_point_in_polygon(corner, lake): outside += 1
		t._check(outside == 0, "A concave lake keeps the whole hull on water in both drawing directions")


static func _wake_points(boat: Boat, mesh: ArrayMesh) -> PackedVector2Array:
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var turn := Transform2D(boat.rotation, boat.position)
	var points := PackedVector2Array()
	for vertex in vertices:
		points.append(turn * (Vector2(vertex.x, vertex.z) * Boat.MAP_SCALE))
	return points


static func _wake_dry(boat: Boat, mesh: ArrayMesh) -> int:
	var dry := 0
	for point in _wake_points(boat, mesh):
		if not boat._on_deep(point): dry += 1
	return dry


## Triangle edges, not only vertices: a thin spit must not be crossed.
static func _wake_crosses(boat: Boat, mesh: ArrayMesh) -> bool:
	var arrays: Array = mesh.surface_get_arrays(0)
	var points := _wake_points(boat, mesh)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var edges: Array = []
	if indices.is_empty():
		for i in range(0, points.size(), 3):
			edges.append([points[i], points[i + 1]])
			edges.append([points[i + 1], points[i + 2]])
			edges.append([points[i + 2], points[i]])
	else:
		for i in range(0, indices.size(), 3):
			var a := points[indices[i]]
			var b := points[indices[i + 1]]
			var c := points[indices[i + 2]]
			edges.append([a, b])
			edges.append([b, c])
			edges.append([c, a])
	for edge in edges:
		for pool in boat.deep:
			for i in pool.size():
				if Geometry2D.segment_intersects_segment(edge[0], edge[1], pool[i], pool[(i + 1) % pool.size()]) != null:
					return true
	return false


## The old fixed rectangle passed its 12 samples while five real mesh vertices
## were on land. Check the actual cached mesh and its edges.
static func _wake_geometry(t) -> void:
	await t._fresh()
	var shore := PackedVector2Array([Vector2(0, 40), Vector2(400, 40),
		Vector2(400, 300), Vector2(0, 300), Vector2(0, 40)])
	t._world._streams.lakes = [shore]
	t._world._streams.refresh()
	var boat := Boat.new()
	boat.world = t._world
	boat.position = Vector2(230, 88)
	t._world.add_child(boat)
	boat._refresh_water()
	t._check(boat.on_water, "The wake regression lake has water under the boat")
	var model := BoatModels.new()
	var mesh := model.wake(0, 2.2)
	t._check(_wake_dry(boat, mesh) > 0, "The original curved wake has mesh vertices on land")
	boat.wake_phase = 0
	boat.wake_bend = 2.2
	t._check(not boat._wake_on_water(), "A curved wake touching the bank is hidden")
	var visible_safe := 0
	for phase in 3:
		for bend in [0.0, 2.2, 3.6, 6.0, 12.0]:
			mesh = model.wake(phase, bend)
			for y in [88, 110, 160]:
				boat.position = Vector2(230, y)
				boat.wake_phase = phase
				boat.wake_bend = bend
				var safe := boat._wake_on_water()
				var dry := _wake_dry(boat, mesh)
				if safe:
					visible_safe += 1
					t._check(dry == 0 and not _wake_crosses(boat, mesh), "A visible wake stays on deep water (phase %d, bend %.1f, y %d)" % [phase, bend, y])
				if y == 88 and phase == 0 and is_equal_approx(bend, 2.2):
					t._check(not safe, "The reproduced curved wake is hidden")
				if y == 160 and is_zero_approx(bend):
					t._check(safe and dry == 0, "A straight wake in open water stays visible")
	t._check(visible_safe > 10, "Several wake shapes remain visible on open water")


## A phase change must be checked with the phase the renderer will use, not
## with the old one. Near the bank 0 → 2 used to leave four vertices on land.
static func _wake_phase(t) -> void:
	await t._fresh()
	var shore := PackedVector2Array([Vector2(0, 0), Vector2(400, 0),
		Vector2(400, 300), Vector2(0, 300), Vector2(0, 0)])
	t._world._streams.lakes = [shore]
	t._world._streams.refresh()
	var boat := Boat.new()
	boat.world = t._world
	boat.position = Vector2(104, 150)
	boat.mode = Boat.MODE_SAIL
	boat.speed = 20.0
	boat.wake_phase = 0
	boat.wake_bend = 0.0
	t._world.add_child(boat)
	boat._refresh_water()
	t._check(boat.on_water, "The phase regression lake has water under the boat")
	var model := BoatModels.new()
	var mesh := model.wake(2, 0.0)
	t._check(_wake_dry(boat, mesh) > 0, "The new phase at the shore has mesh vertices on land")
	boat._bob = 1.5
	boat._wake_tick()
	t._check(not boat.wake_visible, "A phase change to geometry on the bank hides the wake")
	t._check(not boat.wake_visible or boat._wake_on_water(boat.wake_phase), "A visible wake always uses the checked phase")
	# Every old/new phase pair near the bank: if something is visible, its
	# actual phase must pass the same check.
	for old_phase in 3:
		for new_phase in 3:
			boat.wake_phase = old_phase
			boat._bob = (float(new_phase) + 0.5) / 1.4
			boat._wake_tick()
			if boat.wake_visible:
				t._check(boat.wake_phase == new_phase and boat._wake_on_water(new_phase), "A phase transition near the bank only shows a checked phase")
	# Open water: the same phase changes stay visible and use the new phase.
	boat.position = Vector2(200, 150)
	for old_phase in 3:
		for new_phase in 3:
			boat.wake_phase = old_phase
			boat._bob = (float(new_phase) + 0.5) / 1.4
			boat._wake_tick()
			t._check(boat.wake_visible and boat.wake_phase == new_phase and boat._wake_on_water(new_phase), "A phase transition on open water shows the checked new phase")


static func _restored_copy(t, state: Dictionary) -> Boat:
	var copy := Boat.new()
	copy.world = t._world
	t._world.add_child(copy)
	copy.restore_state(state)
	copy.set_process(false)
	return copy


## Waiting after a failed target search must survive save/load and undo/redo with
## the exact RNG state, so the next decisions are the same.
static func _retry_state(t) -> void:
	await t._fresh()
	await _lake(t, WATER, Vector2(80, 65))
	var boat: Boat = _boat_on(t, WATER)
	boat.set_process(false)
	boat.toggle_mode()
	boat._process(0.1)
	t._check(boat._retry_in > 1.8, "A small lake starts the two-second retry delay")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(boat.capture_state()))
	var copy := _restored_copy(t, saved)
	t._check(absf(copy._retry_in - boat._retry_in) < 0.001, "Loading keeps the remaining retry delay")
	t._check(copy._rng.state == boat._rng.state, "Loading keeps the exact RNG state during the wait")
	for i in 10:
		boat._process(0.1)
		copy._process(0.1)
	t._check(absf(boat._retry_in - copy._retry_in) < 0.001 and boat._rng.state == copy._rng.state, "A loaded boat waits exactly like the live one")
	for i in 25:
		boat._process(0.1)
		copy._process(0.1)
	t._check(boat._rng.state == copy._rng.state and boat._target == copy._target, "After the wait both boats continue with the same decision state")
	copy.free()
	# A forced wait on a lake that can find a target: the next target must match.
	await t._fresh()
	await _lake(t, WATER, Vector2(205, 140))
	var live: Boat = _boat_on(t, WATER)
	live.set_process(false)
	live.toggle_mode()
	live._retry_in = 1.0
	var state: Dictionary = JSON.parse_string(JSON.stringify(live.capture_state()))
	var restored := _restored_copy(t, state)
	for i in 20:
		live._process(0.1)
		restored._process(0.1)
	t._check(absf(live._retry_in - restored._retry_in) < 0.001, "The loaded wait expires at the same time")
	t._check(live._rng.state == restored._rng.state and live._target == restored._target, "The next target after the wait is identical")
	restored.free()
	# Undo/redo keeps the same waiting snapshot.
	await t._fresh()
	await _lake(t, WATER, Vector2(80, 65))
	var waiting: Boat = _boat_on(t, WATER)
	waiting.set_process(false)
	waiting.toggle_mode()
	var before := HistoryState.capture(t._world)
	waiting._process(0.1)
	t._check(waiting._retry_in > 1.8, "The undo test starts with a live retry delay")
	var rng := waiting._rng.state
	var after := HistoryState.capture(t._world)
	t._world._push_history({"kind": "state", "before": before, "after": after})
	t._world._undo_last_track()
	t._check(waiting._retry_in == 0.0, "Undo removes the retry delay with the waiting state")
	t._world._redo_last_action()
	t._check(waiting._retry_in > 1.8 and waiting._rng.state == rng, "Redo restores the exact retry delay and RNG")


## Carrying a running boat to another lake: the preview, the water and the route
## must all switch over. Also between separate parts of one lake, and back again.
static func _carrying_far(t) -> void:
	await t._fresh()
	await _lake(t, Vector2(420, 330), Vector2(180, 120))
	await _lake(t, Vector2(900, 420), Vector2(170, 115))
	var first: PackedVector2Array = t._world._streams.lakes[0]
	var second: PackedVector2Array = t._world._streams.lakes[1]
	var boat: Boat = _boat_on(t, Vector2(420, 330))
	boat.set_process(false)
	boat.toggle_mode()
	for i in 20: boat._process(0.1)
	t._check(boat.sailing() and boat.nav.shore == first, "The boat sails on the first lake")
	# A carried boat must not count itself as the boat already standing there.
	var at := boat.position
	t._mouse(true, t._screen(at))
	var drag := InputEventMouseMotion.new()
	drag.position = t._screen(at + Vector2(70, 0))
	t.root.push_input(drag, true)
	t._check(boat.held and boat.modulate.g > 0.9 and boat.modulate.r > 0.9, "A carried boat previews its own place as valid")
	t._mouse(false, t._screen(Vector2(900, 420)))
	t._check(boat.position.distance_to(Vector2(900, 420)) < 2.0, "A running boat can be carried to another lake")
	t._check(boat._path.is_empty() and boat.speed == 0.0, "Carrying drops the route of the old lake")
	boat._process(0.1)
	t._check(boat.on_water and boat.nav != null and boat.nav.shore == second, "After carrying the boat uses the new lake")
	var stayed := true
	for i in 90:
		boat._process(0.1)
		if boat.nav == null or not boat.nav.contains(boat.position, boat.part): stayed = false
	t._check(stayed, "A carried boat never sails with the water of the old lake")
	t._check(boat.position.distance_to(Vector2(900, 420)) > 20.0, "The carried boat sails on its new lake")
	# Back to the first lake, where it sails again.
	t._mouse(true, t._screen(boat.position))
	var back := InputEventMouseMotion.new()
	back.position = t._screen(boat.position + Vector2(60, 0))
	t.root.push_input(back, true)
	t._mouse(false, t._screen(Vector2(420, 330)))
	t._check(boat.position.distance_to(Vector2(420, 330)) < 2.0, "The boat can be carried back to the first lake")
	boat._process(0.1)
	t._check(boat.on_water and boat.nav.shore == first, "Coming back resolves the first lake again")
	# One lake whose narrow neck splits the safe water into two parts.
	await t._fresh()
	var shore: Array[Vector2] = [Vector2(360, 300), Vector2(700, 300), Vector2(700, 380),
		Vector2(740, 380), Vector2(740, 300), Vector2(900, 300), Vector2(900, 410),
		Vector2(740, 410), Vector2(740, 420), Vector2(700, 420), Vector2(700, 500),
		Vector2(360, 500), Vector2(360, 300)]
	t._tool(Action.LAKE)
	t._stroke(shore)
	var wide: Boat = _boat_on(t, Vector2(500, 400))
	t._check(wide != null, "A boat sits in the wide part of the split lake")
	var pocket := Vector2(820, 355)
	t._check(t._world._boat_placement(pocket, 0.0, wide).valid, "The pocket of the split lake is a valid place")
	t._mouse(true, t._screen(wide.position))
	var across := InputEventMouseMotion.new()
	across.position = t._screen(wide.position + Vector2(60, 0))
	t.root.push_input(across, true)
	t._mouse(false, t._screen(pocket))
	t._check(wide.position.distance_to(pocket) < 2.0, "A boat can be carried between separate parts of one lake")
	wide._process(0.1)
	t._check(wide.on_water and wide.part >= 0, "The carried boat accepts the water of its new part")


static func _shared_lake(t) -> void:
	await t._fresh()
	await _lake(t, Vector2(420, 330), Vector2(190, 130))
	await _lake(t, Vector2(880, 430), Vector2(180, 120))
	t._check(t._world._streams.lakes.size() == 2, "Two lakes are ready for the boat limit")
	var first: Boat = _boat_on(t, Vector2(345, 330))
	t._check(first != null and first.autonomous, "The first boat of a lake sails")
	t._tool(Action.BOAT)
	t._stroke([Vector2(365, 330)])
	t._check(t._world._boats.size() == 1, "A hull cannot be placed over a boat in the same lake")
	t._stroke([Vector2(455, 330)])
	t._check(t._world._boats.size() == 1, "A second boat cannot be placed on an occupied lake")
	t._tool(Action.BOAT)
	t._stroke([Vector2(880, 430)])
	t._check(t._world._boats.size() == 2 and t._world._boats[1].autonomous, "A boat on another lake is allowed")
	if t._world._boats.size() != 2: return
	var second: Boat = t._world._boats[1]
	t._stroke([Vector2(880, 430), Vector2(700, 380), Vector2(550, 330)])
	t._check(second.position.distance_to(Vector2(880, 430)) < 2.0, "Carrying to an occupied lake restores the original placement")

	var f := await _passenger_world(t)
	if f.is_empty(): return
	var boat: Boat = f.boat
	var snapshot := boat.capture_state()
	snapshot.position = [750, 270]
	snapshot.mode = Boat.MODE_SAIL
	var extra := Boat.new()
	extra.world = f.world
	f.world.add_child(extra)
	extra.set_process(false)
	extra.restore_state(snapshot)
	f.world._boats.append(extra)
	f.world._settle_boats()
	var parked := extra.position
	t._check(boat.autonomous and not extra.autonomous and extra.mode == Boat.MODE_WAIT and not extra.toggle_mode(),
		"Only the lake's first boat may sail or collect passengers")
	var delivered := await _run_passenger(t, boat, f.person, f.east)
	t._check(delivered and extra.position == parked and not extra.has_passengers(),
		"The autonomous boat completes the pier trip while the second boat stays anchored")


static func _concave(t) -> void:
	await t._fresh()
	var shore: Array[Vector2] = [Vector2(380, 250), Vector2(860, 250), Vector2(860, 420),
		Vector2(680, 420), Vector2(680, 520), Vector2(380, 520), Vector2(380, 250)]
	t._tool(Action.LAKE)
	t._stroke(shore)
	t._check(t._world._streams.lakes.size() == 1, "A bay behind a headland is a valid lake")
	var lake: PackedVector2Array = t._world._streams.lakes[0]
	var profile: Dictionary = preload("res://scripts/view3d/scenery.gd").lake_profile(lake)
	var probe := LakeNavigation.new()
	probe.build(profile.water, BoatArt.HULL_RADIUS)
	var boat: Boat = _boat_on(t, Vector2(560, 470))
	t._check(boat != null, "A boat is placed in the bay of a concave lake")
	boat.set_process(false)
	boat.toggle_mode()
	var inside := true
	var blocked := false
	for i in 160:
		boat._process(0.1)
		inside = inside and boat.nav != null and boat.nav.contains(boat.position, boat.part)
		if boat.nav != null and not boat._path.is_empty():
			for i2 in range(0, boat._path.size() - 1):
				if not boat.nav.can_see(boat._path[i2], boat._path[i2 + 1], boat.part): blocked = true
	t._check(inside, "A boat rounds a headland without touching the bank")
	t._check(not blocked, "Every leg of the route stays on safe water")


static func _no_route(t) -> void:
	await t._fresh()
	# Two lobes joined by a corridor too narrow for the hull: the small lobe has
	# no room for a route, the wide one does.
	var shore: Array[Vector2] = [Vector2(360, 300), Vector2(700, 300), Vector2(700, 380),
		Vector2(740, 380), Vector2(740, 300), Vector2(900, 300), Vector2(900, 410),
		Vector2(740, 410), Vector2(740, 420), Vector2(700, 420), Vector2(700, 500),
		Vector2(360, 500), Vector2(360, 300)]
	t._tool(Action.LAKE)
	t._stroke(shore)
	var pocket := Vector2(820, 355)
	var boat: Boat = _boat_on(t, pocket)
	if boat == null:
		t._check(true, "A pocket too small for the hull is refused when placing")
		return
	boat.set_process(false)
	boat.toggle_mode()
	var start := boat.position
	for i in 40: boat._process(0.1)
	t._check(boat.position.distance_to(start) < 1.0 and boat.speed < 0.5, "Without a safe route the boat calmly stops")
	t._check(boat._target == Vector2.INF, "Without a safe route no target is kept")


static func _carrying(t) -> void:
	await t._fresh()
	await _lake(t, Vector2(420, 330), Vector2(180, 120))
	await _lake(t, Vector2(880, 430), Vector2(170, 115))
	t._check(t._world._streams.lakes.size() == 2, "Two lakes are ready for carrying")
	var boat: Boat = _boat_on(t, Vector2(420, 330))
	boat.set_process(false)
	t._stroke([Vector2(420, 330), Vector2(520, 330), Vector2(880, 430)])
	t._check(boat.position.distance_to(Vector2(880, 430)) < 2.0, "A dragged boat lands on another lake")
	var saved_mode: String = boat.mode
	t._check(saved_mode == Boat.MODE_WAIT, "Carrying keeps the waiting mode")
	t._stroke([Vector2(880, 430), Vector2(640, 300), Vector2(640, 200)])
	t._check(boat.position.distance_to(Vector2(880, 430)) < 2.0, "Dropping a boat on land restores it to the water")
	# A boat can be removed with the eraser and brought back by undo.
	var count: int = t._world._boats.size()
	t._tool(Action.ERASE)
	t._stroke([boat.position])
	t._check(t._world._boats.is_empty() and count == 1, "The eraser removes a boat")
	t._world._undo_last_track()
	t._check(t._world._boats.size() == 1 and t._world._boats[0].visible, "Undo brings the removed boat back")


static func _winter(t) -> void:
	await t._fresh()
	await _lake(t)
	var boat: Boat = _boat_on(t, WATER)
	boat.set_process(false)
	boat.toggle_mode()
	boat._process(0.5)
	t._check(boat.sailing(), "The boat sails in summer")
	t._world._set_season("winter")
	boat._process(0.2)
	var frozen_at := boat.position
	for i in 20: boat._process(0.1)
	t._check(not boat.sailing() and boat.frozen, "On winter ice the boat stops sailing")
	t._check(boat.position.distance_to(frozen_at) < 0.01 and not boat.wake_visible, "A frozen boat stays put and draws no wake")
	t._world._set_season("summer")
	boat._process(0.2)
	for i in 30: boat._process(0.1)
	t._check(boat.sailing() and boat.position.distance_to(frozen_at) > 20.0, "After the thaw the boat sails again")


static func _erased_water(t) -> void:
	await t._fresh()
	await _lake(t)
	var boat: Boat = _boat_on(t, WATER)
	boat.set_process(false)
	boat.toggle_mode()
	for i in 20: boat._process(0.1)
	var sailing_at := boat.position
	t._check(boat.sailing(), "The boat sails before the water is erased")
	# The water eraser changes only the water; no world edit is committed while it
	# is held, so the boat must notice the lost lake from the water alone.
	t._world._streams.erase(WATER, WATER, 260)
	t._world._streams.refresh()
	t._check(boat.speed > 0.0, "Erasing the lake does not move the boat by itself")
	boat._process(0.1)
	t._check(not boat.on_water and boat.speed == 0.0, "Losing the lake stops the boat at once")
	t._check(boat.position.distance_to(sailing_at) < 1.0, "A stopped boat does not coast onto the bank")
	t._check(not boat.wake_visible and boat._target == Vector2.INF and boat._path.is_empty(), "Lost water clears the goal and the wake")
	# Holding the eraser over the empty spot must not wake the boat again.
	for i in 5:
		t._world._streams.erase(WATER, WATER, 260)
		t._world._streams.refresh()
		boat._process(0.2)
	t._check(boat.position.distance_to(sailing_at) < 1.0 and not boat.sailing(), "A long eraser hold keeps the boat stopped")
	t._check(t._world._boats.size() == 1 and boat.visible, "A stranded boat stays a toy that can be carried")


## A saved sail continues exactly where the live one would have gone.
static func _continues(t) -> void:
	var live: Array = await _sail_positions(t, 60, -1)
	var reloaded: Array = await _sail_positions(t, 60, 26)
	var drift := 0.0
	for i in range(26, mini(live.size(), reloaded.size())):
		drift = maxf(drift, live[i].distance_to(reloaded[i]))
	t._check(live.size() == 60 and reloaded.size() == 60, "Both sail runs finish")
	t._check(drift < 0.05, "A loaded boat continues the same sail, not a new one: %.3f" % drift)


static func _sail_positions(t, ticks: int, reload_at: int) -> Array:
	await t._fresh()
	await _lake(t)
	var boat: Boat = _boat_on(t, WATER)
	boat.set_process(false)
	boat.toggle_mode()
	var positions: Array = []
	for i in ticks:
		if i == reload_at:
			# The same JSON round trip the world store performs.
			var state: Dictionary = JSON.parse_string(JSON.stringify(boat.capture_state()))
			boat.restore_state(state)
		boat._process(0.1)
		positions.append(boat.position)
	return positions


static func _saving(t) -> void:
	await t._fresh()
	await _lake(t)
	var boat: Boat = _boat_on(t, WATER)
	boat.set_process(false)
	boat.toggle_mode()
	for i in 30: boat._process(0.1)
	var at: Vector2 = boat.position
	var angle: float = boat.rotation
	var generator: int = boat._rng.state
	var sails: bool = boat.autonomous
	var saved: Dictionary = Main.WorldStore.capture(t._world)
	t._check(Main.WorldStore.validate(saved) and saved.boats.size() == 1, "A world with a boat passes validation")
	var json: Dictionary = JSON.parse_string(JSON.stringify(saved))
	t._check(Main.WorldStore.validate(json), "A boat world survives the JSON round trip")
	await t._fresh()
	Main.WorldStore.restore(t._world, json)
	t._check(t._world._boats.size() == 1, "Loading creates the boat again")
	var loaded: Boat = t._world._boats[0]
	t._check(loaded.position.distance_to(at) < 0.01 and absf(loaded.rotation - angle) < 0.001, "Loading restores the boat pose")
	t._check(loaded.mode == Boat.MODE_SAIL and loaded.speed > 0.0, "Loading restores the running sail and its speed")
	t._check(loaded._rng.state == generator, "Loading restores the exact decision state, not a new one")
	t._check(loaded.autonomous == sails, "Loading restores which boat of the lake sails")
	# Older worlds have no boats and must keep loading.
	var old: Dictionary = saved.duplicate(true)
	old.version = 32
	old.erase("boats")
	var previous := saved.duplicate(true)
	previous.version = 33
	var migrated := WorldStore._upgrade(previous)
	t._check(WorldStore.validate(migrated) and migrated.boats == saved.boats, "Version 33 keeps its existing boats and their cruising state")
	var upgraded: Dictionary = Main.WorldStore._upgrade(old.duplicate(true))
	t._check(upgraded.version == WorldStore.VERSION and upgraded.get("boats") is Array and upgraded.boats.is_empty(), "Older saves gain an empty boat list")
	t._check(Main.WorldStore.validate(upgraded), "An upgraded older world stays valid")


static func _reachable_boat_wish(t) -> void:
	var f: Dictionary = await _boat_wish_world(t)
	if f.is_empty(): return
	var world = f.world
	var person = _figure_at_door(world, f.house)
	person.place(world._cargo_layer, world._cargo_layer.to_local(Vector2(250, 300)), false)
	person.home = null
	world._walks.set_process(false)
	world._select_tool(Action.PLAYGROUND)
	world._begin_feature(Vector2(1000, 700))
	world._finish_feature()
	world._cancel_feature()
	person.set_wish("playground")
	var neighbor := Main.Cargo.new()
	neighbor.character_kind = "person"
	world._cargo_layer.add_child(neighbor)
	neighbor.place(world._cargo_layer, world._cargo_layer.to_local(person.global_position + Vector2(30, 0)), false)
	world._cargo.append(neighbor)
	neighbor.set_wish("boat")
	world._refresh_wish_crowding()
	t._check(not neighbor.wish_hidden, "Different nearby wishes both remain visible")
	world._walkways.paths.append(PackedVector2Array([person.global_position, Vector2(320, 300), f.west.entry_point()]))
	world._walkways.refresh()
	t._check(world._walks.start(person) and person.wish == "boat", "An unreachable playground switches to the reachable boat")
	t._check(neighbor.wish_hidden, "Switching wishes immediately merges nearby matching bubbles")
	world._cargo.erase(neighbor)
	neighbor.queue_free()
	world._refresh_wishes()
	t._check(person.wish == "boat", "A reachable alternative stays selected while walking")
	var result: Dictionary = await _settle_walks(t, world, [person], [f.west, f.east])
	t._check(result.settled and person.get_parent() == f.west, "The loose figure reaches the pier")


static func _three_piers(t) -> void:
	await t._fresh()
	var world = t._world
	world._streams.lakes = [PackedVector2Array([Vector2(350, 210), Vector2(930, 210), Vector2(930, 550), Vector2(350, 550)])]
	world._streams.refresh()
	for point in [Vector2(350, 350), Vector2(930, 410), Vector2(640, 210)]:
		t._tool(Action.PIER)
		t._stroke([point])
	var piers: Array = world.piers_at(0)
	t._check(piers.size() == 3, "A third pier fits on a large lake")
	if piers.size() != 3: return
	t._check(piers[2].flag not in [piers[0].flag, piers[1].flag] and not world.pier_route(piers[0], piers[2]).is_empty() and not world.pier_route(piers[2], piers[1]).is_empty(), "The third pier has its own flag and sailing routes")


static func _angled_pier_placement(t) -> void:
	await t._fresh()
	var world = t._world
	var lake := PackedVector2Array()
	for i in 12:
		var radius := 0.85 if i == 1 else 1.0
		lake.append(Vector2(640, 380) + Vector2.from_angle(TAU * i / 12) * Vector2(280, 114) * radius)
	world._streams.lakes = [lake]
	world._streams.refresh()
	var point := lake[0].lerp(lake[1], 0.25)
	var inward := (lake[1] - lake[0]).normalized().orthogonal()
	if not Geometry2D.is_point_in_polygon(point + inward * 3.0, lake): inward = -inward
	var pier := Pier.new()
	pier.world = world
	world.add_child(pier)
	pier.position = point + inward * 9.0
	pier.rotation = inward.angle()
	var perpendicular_ok := false
	for side in [1.0, -1.0]:
		pier.dock_offset = side
		var access: Dictionary = pier.access()
		if not access.is_empty() and pier._site_clear([], null, access): perpendicular_ok = true
	t._check(not perpendicular_ok, "A perpendicular pier cannot fit at the rounded bank")
	var placed := pier.place_near(point)
	t._check(placed and absf(angle_difference(pier.rotation, inward.angle())) > 0.1 and not pier.access().is_empty(), "A slight turn gives the pier a safe approach at the same bank")
	pier.queue_free()
