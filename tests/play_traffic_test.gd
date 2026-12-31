extends "res://tests/play_suite_base.gd"
const PersonLooks := preload("res://scripts/person_looks.gd")
const Watch := preload("res://tests/simulation/play_watch.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
## Capsule gap below which two vehicle bodies would overlap (two bodies of radius 8).
const HAIRPIN_BODY_FLOOR := 16.0
## Longest a bus and a car may stay inside each other while one of them passes in
## the tight bend (longest measured: 7.2 s, the bus crawling round the loop).
const HAIRPIN_PASS_SECONDS := 8.0
## On that bend the two keep meeting; each meeting costs one patience. Limits for one stall and
## for all standing within 25 s (measured before and after lanes were smoothed: 4.6 and 13.8 s).
const HAIRPIN_STALL_SECONDS := 5.0
const HAIRPIN_STILL_SECONDS := 14.0
## Doprava: auta, autobusy, parkování, lodě, zastávky a nádraží a vozidla v provozu podél tratí a silnic.

func _run() -> void:
	_saved_buses = _bus_levels()
	_suite_label = "Play traffic"
	await _fresh()
	var scenarios := [
		_personal_cars, _buses_and_stops, _bus_terminals, _boats, _parking_lots, _engine_depot, _car_passengers, _vehicle_turning, _forest_roads,
		_forest_junctions_and_bridges, _auto_trains, _station_helpers, _station_trips, _bus_trips, _terminal_trips, _auto_parking, _parking_backout_yields,
		_pulled_out_close_ahead, _detached_cars_are_not_obstacles, _turn_separating_then_closing, _turn_safe_clearance, _fuel_station, _fuel_wash_stay, _waiting_wave,
		_following_bends_and_passing, _traffic_with_overtaking, _corner_dead_end_traffic, _short_stub_bus_deadlock, _hairpin_bus_car_mutual_block, _patience_recovery_checks, _hairpin_red_linked_zebra, _fold_follower_mutual_block, _stop_early_rescue_checks, _crossing_open_mutual_block, _patience_outcome_checks, _stopped_car_at_dead_end, _stopped_car_in_turn, _stopped_car_queue, _stopped_car_overtaken, _stopped_car_at_crossing, _car_held_by_automatic_crossing, _automatic_crossing_attribution, _train_hold_shallow_crossing, _stopped_car_owns_node, _stopped_car_chain, _real_deadlock_near_stop, _bus_traffic, _car_traffic, _slow_frame_traffic,
		_multi_vehicle_junction_stall, _turn_beside_crossing_queue, _crossing_pair_closure, _train_hold_between_crossings, _train_hold_shallow_upstream, _parked_train_shallow_crossing, _flat_loop_gate, _departing_train_turn, _car_touching_held_train, _standing_train_crossing_clears, _standing_train_crossing_guards, _stopped_train_body_excuse, _child_stopped_train_identity, _stop_held_short_by_a_vehicle, _patience_rule_checks,
		_traffic_index_equivalence, _leader_reach_boundary, _presence_cache_external_changes, _crossing_query_shortcuts, _static_geometry_memo, _arms_follow_rebuild, _spacing_query_reentry, _crossing_limit_parity, _branch_occupancy_parity, _lane_frame_equivalence, _parallel_road_traffic,
		_car_route_choices, _car_editing, _traffic_broadphase,
		_way_offers, _way_intended, _way_pass_through, _way_committed_stub, _way_change_of_mind, _way_other_approach, _way_short_link, _way_terminal_removed, _way_red_light, _way_blocked_exit, _way_level_crossing, _way_closed_crossing, _way_crossing_retreat, _way_right_of_way, _way_oncoming.bind(false), _way_oncoming.bind(true), _way_lifecycle, _way_dense_grid
	]
	if "--fuel-only" in OS.get_cmdline_user_args(): scenarios = [_fuel_station, _fuel_wash_stay]
	if "--way-only" in OS.get_cmdline_user_args(): scenarios = scenarios.slice(scenarios.find(_way_offers))
	if "--presence-only" in OS.get_cmdline_user_args(): scenarios = [_presence_cache_external_changes]
	if "--crossing-only" in OS.get_cmdline_user_args(): scenarios = [_crossing_query_shortcuts]
	if "--train-hold-only" in OS.get_cmdline_user_args(): scenarios = [_train_hold_shallow_crossing]
	if "--upstream-hold-only" in OS.get_cmdline_user_args(): scenarios = [_train_hold_shallow_upstream]
	if "--parked-hold-only" in OS.get_cmdline_user_args(): scenarios = [_parked_train_shallow_crossing]
	if "--flat-loop-only" in OS.get_cmdline_user_args(): scenarios = [_flat_loop_gate]
	if "--departing-turn-only" in OS.get_cmdline_user_args(): scenarios = [_departing_train_turn]
	if "--crossing-recovery-only" in OS.get_cmdline_user_args():
		scenarios = [_multi_vehicle_junction_stall, _turn_beside_crossing_queue, _crossing_pair_closure, _train_hold_between_crossings, _train_hold_shallow_upstream, _parked_train_shallow_crossing, _flat_loop_gate, _departing_train_turn]
	if "--memo-only" in OS.get_cmdline_user_args(): scenarios = [_static_geometry_memo]
	if "--parity-only" in OS.get_cmdline_user_args(): scenarios = [_arms_follow_rebuild, _spacing_query_reentry, _crossing_limit_parity, _branch_occupancy_parity]
	if "--lane-only" in OS.get_cmdline_user_args(): scenarios = [_lane_frame_equivalence]
	if "--leader-only" in OS.get_cmdline_user_args(): scenarios = [_leader_reach_boundary]
	if "--terminal-only" in OS.get_cmdline_user_args(): scenarios = [_bus_terminals]
	if "--boats-only" in OS.get_cmdline_user_args(): scenarios = [_boats]
	if "--vehicles-only" in OS.get_cmdline_user_args(): scenarios = [_vehicle_turning, _forest_roads, _forest_junctions_and_bridges, _auto_trains, _station_helpers, _station_trips, _waiting_wave, _following_bends_and_passing, _traffic_with_overtaking]
	if "--corner-only" in OS.get_cmdline_user_args(): scenarios = [_corner_dead_end_traffic]
	if "--hairpin-only" in OS.get_cmdline_user_args(): scenarios = [_hairpin_bus_car_mutual_block, _patience_recovery_checks, _hairpin_red_linked_zebra, _fold_follower_mutual_block, _stop_early_rescue_checks, _crossing_open_mutual_block, _patience_outcome_checks]
	if "--hairpin-zebra-only" in OS.get_cmdline_user_args(): scenarios = [_hairpin_red_linked_zebra]
	if "--open-crossing-only" in OS.get_cmdline_user_args(): scenarios = [_crossing_open_mutual_block]
	if "--touching-train-only" in OS.get_cmdline_user_args(): scenarios = [_car_touching_held_train]
	if "--standing-crossing-only" in OS.get_cmdline_user_args(): scenarios = [_standing_train_crossing_clears, _standing_train_crossing_guards, _stopped_train_body_excuse, _child_stopped_train_identity]
	if "--rules-only" in OS.get_cmdline_user_args(): scenarios = [_patience_rule_checks]
	if "--stop-short-only" in OS.get_cmdline_user_args(): scenarios = [_stop_held_short_by_a_vehicle]
	await _run_scenarios(scenarios)
	await _finish()

func _personal_cars() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.CAR, true)
	_stroke([Vector2(500, 443)])
	_check(_world._cars.size() == 1 and _world._tool == Action.HAND, "Native road menu places personal car and returns to hand mode")
	var car = _world._cars[0]
	_check(car.direction == 1 and car.position.distance_to(Vector2(500, 443)) < 0.1, "Car snaps to right-hand lane on tapped side of road")
	_advance_cars(1)
	_check(car.position.x > 520 and not car.stopped, "New car accelerates and drives without another tap")
	_tap_world(car.position, true)
	var parked: Vector2 = car.position
	_advance_cars(1)
	_check(car.stopped and car.position == parked, "Touch tap parks car without movement")
	_tap_world(car.position)
	var turning := false
	var safe := true
	var largest_step := 0.0
	for i in 600:
		var previous: Vector2 = car.position
		safe = _advance_cars(1.0 / 60) and safe
		largest_step = maxf(largest_step, previous.distance_to(car.position))
		turning = turning or not car.turn.is_empty()
	_check(turning and car.direction == -1 and car.position.y < 430 and not car.stopped, "Dead end turns car smoothly onto opposite lane and keeps it driving")
	_check(safe and largest_step < 2, "Turning does not teleport car across road or other vehicles")
	_tool(Action.CAR)
	_stroke([Vector2(400, 443)])
	_check(_world._cars.size() == 2 and _world._cars[1].color != car.color, "Additional personal cars use different train-palette colors")
	_world._undo_last_track()
	_check(_world._cars.size() == 1, "Undo removes placed car")
	_world._redo_last_action()
	_check(_world._cars.size() == 2, "Redo restores car with its lane and color")
	_tool(Action.CAR)
	_stroke([Vector2(400, 470)])
	_check(_world._cars.size() == 2 and _world._tool == Action.CAR, "Occupied lane refuses another car with a placement notice")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.ROADS, true)
	await process_frame
	var panel: Rect2 = _world._toolbar._group_panels[Action.ROADS].get_global_rect()
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel), "Three road options including car fit narrow screen")
	_control_tap(Action.CAR, true)
	_check(_world._tool == Action.CAR and not _world._toolbar.picker_open(), "Narrow native touch picker selects car")


func _parking_lots() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.PARKING, true)
	_stroke([Vector2(600, 430)])
	if _world._features.is_empty():
		_check(false, "Road menu places a parking lot")
		return
	var lot = _world._features[0]
	_check(lot.kind == "parking" and _world._cargo.is_empty() and not lot.occupied(), "Road menu places an empty parking lot beside the road")
	var road_gap: float = absf(lot.to_local(Vector2(600, 350)).y - Main.ParkingLot.SIDE)
	_check(road_gap < 2 and absf(lot.to_local(Vector2(600, 350)).x) < 20, "Parking lot snaps beside the lane and faces the road")
	_world._place_car(Vector2(400, 363))
	_world._place_car(Vector2(800, 363))
	var first = _world._cars[0]
	var second = _world._cars[1]
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	var stall: Vector2 = lot.to_global(Main.ParkingLot.stall_center(1))
	_stroke([first.position, stall])
	_check(first.parked_lot == lot and first.parked_slot == 1 and first.road < 0 and first.position.distance_to(stall) < 1, "Dropped car stands on the stall")
	_check(absf(angle_difference(first.rotation, lot.rotation - PI * 0.5)) < 0.01, "Parked car faces the hedge")
	_world._undo_last_track()
	_check(_world._cars[0].parked_lot == null and _world._cars[0].road >= 0, "Undo takes the car off the stall")
	_world._redo_last_action()
	lot = _world._features[0]
	first = _world._cars[0]
	_check(first.parked_lot == lot and first.parked_slot == 1, "Redo parks the car again")
	second = _world._cars[1]
	_stroke([second.position, stall])
	_check(second.parked_lot == null and second.road >= 0, "Occupied stall refuses another car")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.cars[0].has("parked") and not data.cars[1].has("parked"), "Parked car is saved with its stall")
	var broken := data.duplicate(true)
	broken.cars[1]["parked"] = {"lot": 0, "slot": 1}
	broken.cars[1].road = -1
	broken.cars[1].stopped = true
	_check(not Main.WorldStore.validate(broken), "Two cars cannot share a saved stall")
	_world._reset_world()
	Main.WorldStore.restore(_world, data)
	lot = _world._features[0]
	first = _world._cars[0]
	_check(first.parked_lot == lot and first.parked_slot == 1 and first.stopped, "Loading restores the parked car")
	_stroke([first.position, Vector2(500, 363)])
	_check(first.parked_lot == null and first.road >= 0, "Parked car can be carried back onto the road")
	_stroke([first.position, lot.to_global(Main.ParkingLot.stall_center(2))])
	_tool(Action.PARKING)
	_stroke([lot.position, lot.position + Vector2(200, 0)])
	var moved = _world._features[0]
	first = _world._cars[0]
	_check(moved.position.x > 700 and first.parked_lot == moved and first.position.distance_to(moved.to_global(Main.ParkingLot.stall_center(2))) < 1, "Moving the lot moves its parked car")
	_world._begin_feature(moved.position, moved)
	_world._remove_carried()
	_check(moved in _world._features and first.parked_lot == moved, "Occupied lot returns when thrown away")
	_world._cancel_interaction()
	_world._cars.erase(first)
	first.hide()
	_world._begin_feature(moved.position, moved)
	_world._remove_carried()
	_check(not (moved in _world._features), "Empty lot can be removed")


func _engine_depot() -> void:
	await _fresh()
	_stroke([Vector2(200, 300), Vector2(900, 300)])
	_tool(Action.DEPOT)
	_stroke([Vector2(880, 330)])
	if _world._features.is_empty() or _world._features[0].kind != "depot":
		_check(false, "Structures menu places an engine shed")
		return
	var depot = _world._features[0]
	_check(depot.track == _world._tracks[0] and depot.end_at_max and depot.position.distance_to(Vector2(900, 300)) < 2 and absf(depot.rotation) < 0.05 and not depot.door_open, "Shed snaps to the track end with a closed door")
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 300)])
	var train = _world._trains[0]
	train.set_process(false)
	train.set_stopped(false)
	_check(train.cars.size() == 4, "Whole train with wagons is used for the shed")
	for i in 4000:
		train._process(1.0 / 60)
		if train.is_stopped(): break
	_check(train.is_stopped() and train.garage == null and absf(train.front_offset() - (depot.door_offset - Main.Depot.FRONT_STOP)) < 0.5, "Closed door stops the whole train before the shed")
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	_stroke([depot.to_global(Vector2(-30, 0))])
	_check(depot.door_open, "Tapping the shed opens its door")
	for i in 20: depot._process(0.1)
	_check(depot.barrier > 0.99 and not train.is_stopped(), "Open door sets the waiting train off")
	var sizes: Array = []
	for i in 4000:
		train._process(1.0 / 60)
		if train.garage != null and sizes.is_empty(): sizes.append(train.cars.filter(func(car): return car.visible).size())
		if train.is_stopped(): break
	_check(train.is_stopped() and train.garage == depot and depot.occupied() and train.cars.all(func(car): return not car.visible), "Whole train drives in and is hidden inside")
	_check(not sizes.is_empty() and sizes[0] >= 1, "Train disappears gradually through the door")
	_check(_world._trains[0].hit_test(depot.global_position, 80.0) == false and train.hit_test(Vector2(-9999, 0), 5.0) == false, "Hidden train cannot be picked")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.trains[0].garage == 0 and data.features[0].open == true, "Train inside the shed and open door are saved")
	_world._begin_feature(depot.position, depot)
	_world._remove_carried()
	_check(depot in _world._features, "Shed with a train inside cannot be removed")
	_world._cancel_interaction()
	_world._reset_world()
	Main.WorldStore.restore(_world, data)
	depot = _world._features[0]
	train = _world._trains[0]
	train.set_process(false)
	_check(train.garage == depot and train.cars.all(func(car): return not car.visible) and train.is_stopped(), "Loading restores the hidden train inside")
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	_stroke([depot.to_global(Vector2(-30, 0))])
	_check(not train.is_stopped() and train.garage == depot, "Tapping the shed sends the train out")
	for i in 4000:
		train._process(1.0 / 60)
		if train.garage == null: break
	_check(train.garage == null and train.cars.all(func(car): return car.visible) and depot.depth_of(train.rear_offset()) < 0.0, "Whole train drives out and shows again")
	for i in 300: train._process(1.0 / 60)
	_stroke([depot.to_global(Vector2(-30, 0))])
	for i in 20: depot._process(0.1)
	_check(not depot.door_open and depot.barrier < 0.01, "Tapping an empty shed closes its door")
	_world._undo_last_track()
	_check(depot.door_open, "Undo restores the open door")
	_world._redo_last_action()
	_check(not depot.door_open, "Redo closes the door again")
	_tool(Action.TRACK)
	_stroke([Vector2(200, 500), Vector2(300, 500)])
	_tool(Action.DEPOT)
	_stroke([Vector2(290, 510)])
	_check(_world._features.size() == 1, "A short track cannot hold a shed")


func _car_passengers() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_world._place_car(Vector2(500, 363))
	var car = _world._cars[0]
	_check(car.kind == "car" and car.seats.size() == 2, "A car has two passenger seats")
	car.stopped = true
	_tool(Action.PERSON)
	_world._place_person(car.seats[0].global_position)
	_world._place_person(car.seats[1].global_position)
	_check(car.seats.all(func(seat): return seat.load_item != null) and _world._cargo.size() == 2, "Passengers sit in a standing car")
	var car_people: Array = _world._cargo.filter(func(item): return item.is_person)
	var car_looks: Array = car_people.map(func(item): return item.look)
	var car_counter: int = _world.look_counter
	_check(car_looks == [PersonLooks.look_for_seed_v1(0), PersonLooks.look_for_seed_v1(1)] and car_counter == 2,
		"Car passengers take the first two deterministic looks")
	_check(not _world._person_placement(car.position).valid, "Full car refuses another passenger")
	_check(absf(car.seats[0].rotation + car.rotation) < 0.001, "Passengers stay upright")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.version == Main.WorldStore.VERSION and data.cargo.filter(func(item): return item.parent == "bus").size() == 2, "Car passengers are saved with their seats")
	_world._reset_world()
	Main.WorldStore.restore(_world, data)
	car = _world._cars[0]
	_check(car.seats.all(func(seat): return seat.load_item != null and seat.load_item.get_parent() == seat), "Loading seats the passengers again")
	var restored_car_people: Array = _world._cargo.filter(func(item): return item.is_person)
	_check(restored_car_people.map(func(item): return item.look) == car_looks and _world.look_counter == car_counter,
		"Loading a car of passengers keeps every look and the counter")
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	var rider = car.seats[0].load_item
	_stroke([rider.global_position, Vector2(520, 470)])
	Support.settle_animations(self)
	_check(car.seats[0].load_item == null and rider.get_parent() != car.seats[0], "Passenger can be carried out of a car")
	_world._undo_last_track()
	car = _world._cars[0]
	_check(car.seats[0].load_item != null, "Undo seats the passenger again")
	_check(rider.look == car_looks[0] and _world.look_counter == car_counter,
		"Leaving and undoing a car keeps the passenger's look and the counter")
	car.stopped = false
	car.speed = 40.0
	_check(not car.can_board(), "A moving car is not boarded")


func _vehicle_turning() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_world._place_car(Vector2(500, 363))
	var car = _world._cars[0]
	var before: Vector2 = car.position
	var heading: int = car.direction
	_check(_world.request_vehicle_turn(car.get_instance_id()) and car.direction == -heading and car.position.y < 350 and absf(angle_difference(car.rotation, PI)) < 0.05 + (0.0 if heading > 0 else PI), "A car swings into the opposite lane and faces the other way")
	_world._undo_last_track()
	car = _world._cars[0]
	_check(car.direction == heading and car.position.distance_to(before) < 0.1, "Undo turns the car back")
	var blocker := Main.RoadCar.new()
	blocker.world = _world
	blocker.road = car.road
	blocker.offset = car.offset
	blocker.direction = -car.direction
	_world.add_child(blocker)
	_world._cars.append(blocker)
	_world._traffic.adopt_network()
	_check(not _world.request_vehicle_turn(car.get_instance_id()) and car.direction == heading, "A car cannot turn into an occupied lane")
	_world._cars.erase(blocker)
	blocker.queue_free()
	_world._traffic.adopt_network()
	await _speed_levels()


func _forest_roads() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(600, 350)])
	_tool(Action.FOREST_ROAD)
	_stroke([Vector2(600, 350), Vector2(1000, 350)])
	_check(_world._roads.paths.size() == 1 and _world._roads.forest.size() == 1, "A forest track continues the road and is kept as its own stroke")
	_check(_world._roads.rough_at(Vector2(800, 350)) and not _world._roads.rough_at(Vector2(400, 350)) and not _world._roads.rough_at(Vector2(800, 450)), "Only the forest part of the road is rough")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.forest_roads.size() == 1, "Forest tracks are saved and validate")
	_world._place_car(Vector2(800, 363))
	var rough_car = _world._cars[0]
	_world._place_car(Vector2(300, 363))
	var smooth_car = _world._cars[1]
	for car in [rough_car, smooth_car]:
		car.stopped = false
		car.speed = 70.0
	_world._traffic.adopt_network()
	for i in 20: _world._traffic.step(0.05)
	_check(rough_car.speed < Main.RoadCar.MAX_SPEED * 0.55 and smooth_car.speed > Main.RoadCar.MAX_SPEED * 0.8, "A car slows down on the forest track and not on the road")
	_tool(Action.ROAD_ERASE)
	_stroke([Vector2(800, 330), Vector2(800, 380)])
	_check(_world._roads.forest.size() == 2 and not _world._roads.rough_at(Vector2(800, 350)), "Erasing cuts the forest track together with the road")
	_world._undo_last_track()
	_check(_world._roads.forest.size() == 1 and _world._roads.rough_at(Vector2(800, 350)), "Undo brings the forest track back")
	_world._undo_last_track()
	_check(_world._roads.forest.is_empty() and not _world._roads.rough_at(Vector2(800, 350)), "Undoing the stroke removes the forest track")


func _forest_junctions_and_bridges() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1000, 350)])
	_tool(Action.FOREST_ROAD)
	_stroke([Vector2(600, 150), Vector2(600, 550)])
	var forest: Array = _world._roads.forest
	_check(forest.size() == 1, "A forest track can cross an asphalt road")
	_check(_world._roads.rough_at(Vector2(600, 250)) and _world._roads.rough_at(Vector2(600, 460)), "Both arms of the forest track are rough")
	_check(not _world._roads.rough_at(Vector2(600, 350)), "The asphalt junction itself stays plain road")
	_check(_world._roads.model.road_forest_active.size() == 2, "The drawn track is cut in two at the junction")
	var data := Main.WorldStore.capture(_world)
	_check(data.forest_roads.size() == 1, "The saved stroke is the whole one, not the cut pieces")
	# A stream across a forest road: the planks of the bridge are no forest.
	_tool(Action.FOREST_ROAD)
	_stroke([Vector2(700, 600), Vector2(1100, 600)])
	_tool(Action.STREAM)
	_stroke([Vector2(900, 480), Vector2(900, 720)])
	_check(_world._roads.bridges.size() >= 1, "A stream under the forest road makes a bridge")
	_check(not _world._roads.rough_at(Vector2(900, 600)) and _world._roads.rough_at(Vector2(760, 600)), "The bridge deck is not rough but the road before it is")


func _auto_trains() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	var id: int = train.cars[0].get_instance_id()
	_check(_world.vehicle_auto_state(id) == 0 and train.stopped, "A new train waits and does not drive by itself")
	_check(_world.request_train_auto(id) and train.auto_drive and not train.stopped and _world.vehicle_auto_state(id) == 1, "Switching driving by itself on sends the train off")
	_advance_to_stop(train)
	_check(train.stopped and train._end_waiting and is_equal_approx(train._departure_remaining, 10.0), "At the end of the track it rests ten seconds")
	train._process(9.0)
	_check(train.stopped, "It is still resting before the ten seconds pass")
	_world.set_simulation_paused(true)
	train._process(5.0)
	_check(train.stopped and is_equal_approx(train._departure_remaining, 1.0), "A paused game does not count the rest down")
	_world.set_simulation_paused(false)
	train._process(1.2)
	_check(not train.stopped and train.auto_drive, "After ten seconds it turns back by itself")
	_advance_to_stop(train)
	_check(train.stopped and train._end_waiting, "It rests again at the other end")
	_world.request_train_auto(id)
	train._process(30.0)
	_check(not train.auto_drive and train.stopped and not train._end_waiting and train._departure_remaining < 0.0, "Switching off ends the automatic rest and the train stays")
	_world.request_train_auto(id)
	_check(not train.stopped, "Switching on again sends it off again")
	train.set_stopped(true)
	train._process(60.0)
	_check(train.stopped and train.auto_drive, "A stop by hand stays stopped for good, even though the switch is on")
	train.honk()
	_check(not train.stopped, "A tap sends it off again")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.trains[0].auto_drive == true, "The switch is saved with the train")
	var broken: Dictionary = data.duplicate(true)
	broken.trains[0].auto_drive = "yes"
	_check(not Main.WorldStore.validate(broken), "A save with a broken switch is refused")
	var old: Dictionary = data.duplicate(true)
	old.trains[0].erase("auto_drive")
	_check(Main.WorldStore.validate(old), "A save without the switch still loads")
	# A station that waits for the child does not hold an automatic train for good.
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(550, 320)])
	var station = _world._station
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	train = _world._trains[0]
	train.set_process(false)
	_world.request_train_auto(train.cars[0].get_instance_id())
	_advance_to_stop(train)
	_check(not station.automatic_departure and train._waiting_station == station and is_equal_approx(train._departure_remaining, 10.0), "An automatic train waits ten seconds even at a manual station")
	train._process(10.2)
	_check(not train.stopped, "and then drives on")


## Runs the traffic for `seconds`; returns the smallest gap between two bodies seen.
func _run_traffic(seconds: float, first = null, second = null) -> float:
	var smallest := INF
	for i in roundi(seconds * 60.0):
		_world._traffic.step(1.0 / 60.0)
		if first != null: smallest = minf(smallest, _world._traffic._car_gap(first.position, first.rotation, second, first))
	return smallest


func _following_bends_and_passing() -> void:
	# Behind a slower bus a car takes its pace and keeps its distance.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 360), Vector2(1200, 360)])
	var bus := _spawn_road_car("bus", 400.0, 1)
	var car := _spawn_road_car("car", 300.0, 1)
	# A parked oncoming car far ahead keeps the oncoming lane closed: no overtaking here.
	var oncoming := _spawn_road_car("car", 700.0, -1)
	oncoming.stopped = true
	var smallest := _run_traffic(8.0, car, bus)
	_check(absf(car.speed - bus.speed) < 4.0 and car.speed < Main.RoadCar.MAX_SPEED * 0.9, "A car behind a bus slows to the speed of the bus")
	_check(smallest >= 18.0 and car.pass_phase == 0, "It follows at a safe distance and does not overtake into a closed lane")
	# The same road, nothing in the oncoming lane: the car overtakes the slow bus.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 360), Vector2(1200, 360)])
	bus = _spawn_road_car("bus", 400.0, 1, 0.5)
	car = _spawn_road_car("car", 200.0, 1)
	var seen_out := false
	var reserved := false
	var lowest_mix := 1.0
	var gap := INF
	for i in 60 * 22:
		_world._traffic.step(1.0 / 60.0)
		gap = minf(gap, _world._traffic._car_gap(car.position, car.rotation, bus, car))
		if car.pass_phase > 0:
			seen_out = true
			reserved = reserved or _world._traffic._passers.get(car.edge) == car
		lowest_mix = minf(lowest_mix, car.lane_mix)
		if seen_out and car.pass_phase == 0: break
	_check(seen_out and lowest_mix < -0.95, "A car pulls out into the oncoming lane behind a slow bus on a straight road")
	_check(reserved, "While it is out, the oncoming lane is reserved on that stretch of road")
	_check(car.pass_phase == 0 and is_equal_approx(car.lane_mix, 1.0) and car.progress > bus.progress and _world._traffic._passers.is_empty(), "It ends up in front of the bus, back in its own lane, with the reservation released")
	_check(gap >= 10.0, "The bodies never touch while overtaking")
	# An oncoming car in the way: no overtaking, the car stays behind the bus.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 360), Vector2(1200, 360)])
	bus = _spawn_road_car("bus", 400.0, 1, 0.5)
	car = _spawn_road_car("car", 200.0, 1)
	oncoming = _spawn_road_car("car", 800.0, -1)
	var started := false
	for i in 60 * 3:
		_world._traffic.step(1.0 / 60.0)
		started = started or car.pass_phase > 0
	_check(not started and car.progress < bus.progress, "No overtaking while a car comes the other way")
	# Too little straight road left: the car waits behind the bus.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 360), Vector2(560, 360)])
	bus = _spawn_road_car("bus", 250.0, 1, 0.5)
	car = _spawn_road_car("car", 130.0, 1)
	started = false
	for i in 60 * 4:
		_world._traffic.step(1.0 / 60.0)
		started = started or car.pass_phase > 0
	_check(not started, "No overtaking on a road too short for it")
	# A tight bend takes the speed down, a straight road does not.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 200), Vector2(1100, 200)])
	var straight := _spawn_road_car("car", 150.0, 1)
	var fastest := 0.0
	for i in 60 * 6:
		_world._traffic.step(1.0 / 60.0)
		fastest = maxf(fastest, straight.speed)
	_check(fastest > Main.RoadCar.MAX_SPEED * 0.95, "On a straight road a car reaches its full speed")
	var traffic = _world._traffic
	_check(traffic._corner_speed(0.01, 50.0) == INF and traffic._corner_speed(0.5, 50.0) > traffic._corner_speed(1.2, 50.0) and traffic._corner_speed(2.0, 20.0) >= Main.RoadTraffic.MIN_CORNER_SPEED, "A sharper bend gives a lower comfortable speed, never below the minimum")
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 300), Vector2(500, 300), Vector2(560, 330), Vector2(560, 390), Vector2(500, 420), Vector2(100, 420)])
	var bendy := _spawn_road_car("car", 150.0, 1)
	var slowest := INF
	var reached := false
	for i in 60 * 14:
		_world._traffic.step(1.0 / 60.0)
		if bendy.speed > 70.0: reached = true
		if reached and i > 200: slowest = minf(slowest, bendy.speed)
		if bendy.road < 0: break
	_check(reached and slowest < Main.RoadCar.MAX_SPEED * 0.75, "A car slows down in a sharp bend")


func _traffic_with_overtaking() -> void:
	# A busy loop with a crossing road, slow buses and fast cars: nothing overlaps and
	# nothing gets stuck, whatever the overtaking decides.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 150), Vector2(1100, 150), Vector2(1100, 600), Vector2(150, 600), Vector2(150, 150)])
	_stroke([Vector2(620, 100), Vector2(620, 650)])
	var cars: Array = []
	var length: float = _world._roads.network.curves[0].get_baked_length()
	for i in 12:
		var kind := "bus" if i % 5 == 2 else "car"
		var car := _spawn_road_car(kind, fposmod(120.0 + i * (length / 12.0), length), 1 if i % 3 != 1 else -1, 0.5 if kind == "bus" else 1.0)
		car.choice = 1000 + i * 37
		cars.append(car)
	var smallest := INF
	var passes := 0
	var was_passing: Dictionary = {}
	for i in 60 * 70:
		_world._traffic.step(1.0 / 60.0)
		if i % 6 != 0: continue
		for a in cars.size():
			if cars[a].pass_phase > 0 and not was_passing.get(a, false): passes += 1
			was_passing[a] = cars[a].pass_phase > 0
			for b in range(a + 1, cars.size()):
				var one: Node2D = cars[a]
				var two: Node2D = cars[b]
				if one.road < 0 or two.road < 0 or not one.turn.is_empty() or not two.turn.is_empty(): continue
				if one.edge == two.edge and one.direction != two.direction and one.lane_mix > 0.9 and two.lane_mix > 0.9: continue
				smallest = minf(smallest, _world._traffic._car_gap(one.position, one.rotation, two, one))
	var moving := 0
	for car in cars: if car.speed > 5.0: moving += 1
	_check(smallest > 0.5, "No two bodies overlap in busy traffic with overtaking (smallest gap %.1f)" % smallest)
	# Vehicles queued on a straight road, their axes in one line but for a rounding error.
	var phantom := 0
	for i in 2000:
		var gap: float = _world._traffic.capsule_gap(Vector2(137, 200 + i * 0.13), PI * 0.5 + (i % 7 - 3) * 1e-7, Vector2(137, 258 + i * 0.13), PI * 0.5 + (i % 5 - 2) * 1e-7, 14.0, 22.0)
		if absf(gap - 22.0) > 0.01: phantom += 1
	_check(phantom == 0 and _world._traffic.capsule_gap(Vector2.ZERO, 0.0, Vector2(5, 5), PI * 0.5, 14.0, 22.0) == 0.0, "Vehicles in one line are as far apart as they look, crossing ones touch (%d wrong)" % phantom)
	_check(moving >= 4, "Traffic keeps moving (%d of 12 vehicles moving, %d overtakes)" % [moving, passes])
	_check(cars.all(func(car): return car.lane_mix == 1.0 or car.pass_phase > 0), "Every vehicle is in its own lane or visibly overtaking")


## A loop touching a straight road at a 0° tangent (the layout of seed 202612043): its
## first and last lanes run alongside the road's lanes, so cars driving towards each
## other there used to stop nose to nose. The trim of such an arm must grow beyond 40 px.


## An L-shaped corner: a long street and a short blind arm meet at a right angle, so the
## corner has only two ports. A bus comes back out of the blind arm to turn onto the street,
## a car drives in along the street and a car goes down the arm to its dead end and back.
## The car waiting on the street stopped inside the bus's turn, and the bus waited for it
## while the car in the arm waited for the bus: all three froze for the whole run.
func _corner_dead_end_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(620, 600), Vector2(1100, 600)]), PackedVector2Array([Vector2(620, 600), Vector2(620, 690)])])
	_world._traffic.adopt_network()
	var corner := Vector2(620, 600)
	var cars: Array = [
		_spawn_road_car("bus", 80.0, -1, 1.0, 1),
		_spawn_road_car("car", 110.0, -1, 1.0, 0),
		_spawn_road_car("car", 63.0, 1, 1.0, 1),
	]
	var last := {}
	var travelled := {}
	for car in cars:
		last[car] = car.position
		travelled[car] = 0.0
	var longest_wait := 0.0
	var bus_on_street := false
	for i in 40 * 60:
		_world._traffic.step(1.0 / 60.0)
		for car in cars:
			travelled[car] += car.position.distance_to(last[car])
			last[car] = car.position
			longest_wait = maxf(longest_wait, car.wait_seconds)
		bus_on_street = bus_on_street or cars[0].position.x > corner.x + 60.0
	var least_travelled := INF
	for car in cars: least_travelled = minf(least_travelled, travelled[car])
	# The deadlock held all three still for the whole run; a clear corner lets each car move on.
	_check(longest_wait < 20.0, "No car waits long at an L-shaped corner with a blind arm (longest wait %.1f s)" % longest_wait)
	_check(least_travelled > 150.0, "Every car keeps moving at the L-shaped corner (least %.0f px in 40 s)" % least_travelled)
	_check(bus_on_street, "The bus turns out of the blind arm onto the street past the corner")
	# A short edge between two sharply bent corners: each end takes a long corner trim,
	# capped so the two never meet (the cap counted only the far dead end before a26032a).
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 300), Vector2(700, 300)]), PackedVector2Array([Vector2(700, 300), Vector2(560, 340)]), PackedVector2Array([Vector2(560, 340), Vector2(1060, 340)])])
	_world._traffic.adopt_network()
	var network = _world._roads.network
	var middle := -1
	for e in network.edges.size():
		if network.nodes[network.edges[e].from].ports.size() == 2 and network.nodes[network.edges[e].to].ports.size() == 2: middle = e
	if middle < 0:
		_check(false, "A short edge joins two bent corners")
		return
	var edge: Dictionary = network.edges[middle]
	var near_trim: float = _world._traffic._trim(middle, edge.from)
	var far_trim: float = _world._traffic._trim(middle, edge.to)
	_check(near_trim > Main.RoadTraffic.JUNCTION_APPROACH and far_trim > Main.RoadTraffic.JUNCTION_APPROACH and near_trim + far_trim < edge.length, "Trims at both bent corners of a short edge stay long and never meet (%.1f + %.1f of %.1f px)" % [near_trim, far_trim, edge.length])


## Village seed 101 (`car_stalled`): a bus turned into a dead-end stub shorter than
## itself and kept its tail in the junction. Turning round, it swung that tail at the
## car waiting on the next arm, and the car waited for the tail to clear. A bus now
## leaves such a stub out of its exits; a car, short enough to turn round clear of
## the junction, still drives into it.
func _short_stub_bus_deadlock() -> void:
	var network
	var stub := -1
	var junction := -1
	var bus_entered := false
	var car_entered := false
	for choice in range(1, 7):
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(120, 480), Vector2(1080, 480)]), PackedVector2Array([Vector2(480, 437), Vector2(480, 600)])])
		_world._traffic.adopt_network()
		network = _world._roads.network
		stub = -1
		for e in network.edges.size():
			var edge: Dictionary = network.edges[e]
			for end in [edge.from, edge.to]:
				if network.nodes[end].ports.size() == 1 and network.nodes[end].position.y < 440: stub = e
		for n in network.nodes.size():
			if network.nodes[n].ports.size() == 4: junction = n
		if stub < 0 or junction < 0 or network.edges[stub].length > 50.0:
			_check(false, "Crossing with a short dead-end stub is built (stub %d, junction %d)" % [stub, junction])
			return
		var bus := _junction_car(0, 250.0, 1, "bus", choice)
		var car := _junction_car(0, 600.0, -1, "car", choice)
		bus.stopped = false
		car.stopped = false
		_world._traffic.adopt_network()
		var longest_wait := 0.0
		for i in 40 * 60:
			_world._traffic.step(1.0 / 60.0)
			for vehicle in [bus, car]: longest_wait = maxf(longest_wait, vehicle.wait_seconds)
			bus_entered = bus_entered or bus.edge == stub
			car_entered = car_entered or car.edge == stub
		_check(longest_wait < 20.0, "Bus and car never stand locked at a junction with a stub shorter than the bus (choice %d, longest wait %.1f s)" % [choice, longest_wait])
	_check(not bus_entered, "A bus never turns into a dead-end stub too short to turn round in clear of the junction")
	_check(car_entered, "A car still turns into the short stub and back out of it")


## RoadsStress seeds 202612211 and 202612193 (`car_stalled`): a bus at a junction and a car on a
## different arm of a short hairpin stood nose to nose at 21 px (`GAP`). With the patience rule,
## a blocked vehicle waits PATIENCE_SECONDS and then drives slowly ignoring non-hard bodies until clear.
func _hairpin_bus_car_mutual_block() -> void:
	for name in ["hairpin_bus_car_lanes", "hairpin_bus_car_stop"]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/%s.json" % name))
		await _fresh()
		_world._traffic.set_process(false)
		Main.WorldStore.restore(_world, data)
		_world._traffic.set_process(false)
		for vehicle in _world._cars: vehicle.stopped = false
		var drive := _drive_pair(_world._cars[0], _world._cars[1], 25.0)
		_check(drive.moved[0] > 100.0 and drive.moved[1] > 100.0, "Bus and car get away from the saved stall %s instead of standing nose to nose (moved %.0f and %.0f px in 25 s)" % [name, drive.moved[0], drive.moved[1]])
		_check(not _world._cars[0].impatient and not _world._cars[1].impatient, "Saved stall %s ends with no impatient vehicle" % name)
	var lanes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hairpin_bus_car_lanes.json"))
	for race in [[2.0, 70.0], [2.0, 90.0], [6.0, 70.0], [10.0, 70.0]]:
		await _fresh()
		_world._traffic.set_process(false)
		Main.WorldStore.restore(_world, lanes)
		_world._traffic.set_process(false)
		for vehicle in _world._cars.duplicate():
			_world._cars.erase(vehicle)
			vehicle.queue_free()
		var bus := _junction_car(1, race[0], 1, "bus", 1259211679)
		var car := _junction_car(0, race[1], -1, "car", 452808975)
		bus.stopped = false
		car.stopped = false
		_world._traffic.adopt_network()
		var overlap := {"current": 0.0, "longest": 0.0, "unexplained": 0}
		var first_pass: float = 3.0 + _world._traffic.PATIENCE_SECONDS
		var drive := _drive_pair(bus, car, first_pass, overlap)
		_check(drive.still_at_end < 2.0 and drive.moved[0] > 80.0, "Bus (hairpin offset %.0f) and car (offset %.0f) clear the first pass inside %.0f s (moved %.0f and %.0f px, both still %.1f s)" % [race[0], race[1], first_pass, drive.moved[0], drive.moved[1], drive.still_at_end])
		var after := _drive_pair(bus, car, 8.0, overlap)
		# They may just be meeting once more, which takes one patience and one pass.
		var driven: float = first_pass + 8.0
		for half in 20:
			if overlap.current == 0.0 and not bus.impatient and not car.impatient: break
			_drive_pair(bus, car, 0.5, overlap)
			driven += 0.5
		var apart: bool = overlap.current == 0.0 and not bus.impatient and not car.impatient
		var passed := [drive.moved[0] + after.moved[0], drive.moved[1] + after.moved[1]]
		_drive_pair(bus, car, 25.0 - driven, overlap)
		_check(overlap.stall <= HAIRPIN_STALL_SECONDS and maxf(overlap.stood[0], overlap.stood[1]) <= HAIRPIN_STILL_SECONDS, "Bus (hairpin offset %.0f) and car (offset %.0f) never stand longer than one patience, nor most of the time (longest %.1f s, %.1f and %.1f of 25 s)" % [race[0], race[1], overlap.stall, overlap.stood[0], overlap.stood[1]])
		_check(overlap.unexplained == 0 and overlap.longest <= HAIRPIN_PASS_SECONDS, "Bus (hairpin offset %.0f) and car (offset %.0f) overlap only while one passes, and not for long (longest %.1f s, %d frames without impatience)" % [race[0], race[1], overlap.longest, overlap.unexplained])
		_check(apart and passed[0] > 100.0 and passed[1] > 100.0, "Bus (hairpin offset %.0f) and car (offset %.0f) both move on and are apart again within 10 s more (%.1f s, moved %.0f and %.0f px)" % [race[0], race[1], driven, passed[0], passed[1]])
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	for vehicle in _world._cars.duplicate():
		_world._cars.erase(vehicle)
		vehicle.queue_free()
	var lap_bus := _junction_car(1, 2.0, 1, "bus", 1259211679)
	var lap_car := _junction_car(0, 70.0, -1, "car", 452808975)
	lap_bus.stopped = false
	lap_car.stopped = false
	_world._traffic.adopt_network()
	var lap_overlap := {"current": 0.0, "longest": 0.0, "unexplained": 0}
	_drive_pair(lap_bus, lap_car, 8.0, lap_overlap)
	var lap_rest := _drive_pair(lap_bus, lap_car, 17.0, lap_overlap)
	_check(lap_overlap.unexplained == 0 and lap_overlap.longest <= HAIRPIN_PASS_SECONDS, "Over the laps of [2, 70] bodies overlap only while one passes, and not for long (longest %.1f s, %d frames without impatience)" % [lap_overlap.longest, lap_overlap.unexplained])
	_check(lap_rest.still_at_end < 8.0 and not lap_bus.impatient and not lap_car.impatient, "Lap 2 of [2, 70] clears cleanly without lasting impatience (both still %.1f s)" % lap_rest.still_at_end)
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	for vehicle in _world._cars.duplicate():
		_world._cars.erase(vehicle)
		vehicle.queue_free()
	var late_bus := _junction_car(1, 18.0, 1, "bus", 1259211679)
	var early_car := _junction_car(0, 50.0, -1, "car", 452808975)
	late_bus.stopped = false
	early_car.stopped = false
	_world._traffic.adopt_network()
	var late_drive := _drive_pair(late_bus, early_car, 25.0)
	_check(late_drive.still_at_end < 8.0 and late_drive.moved[0] > 100.0 and late_drive.moved[1] > 100.0 and not late_bus.impatient and not early_car.impatient and _world._traffic.patience_count >= 1, "Bus (hairpin offset 18) and car (offset 50) resolve via patience instead of locking (moved %.0f and %.0f px, both still %.1f s, count %d)" % [late_drive.moved[0], late_drive.moved[1], late_drive.still_at_end, _world._traffic.patience_count])
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	_world._traffic.patience_enabled = false
	_world._traffic.adopt_network()
	var np_drive := _drive_pair(_world._cars[0], _world._cars[1], 15.0)
	_check(np_drive.moved[0] < 10.0 and np_drive.moved[1] < 10.0 and _world._traffic.patience_count == 0, "With patience_enabled off, hairpin_bus_car_lanes stays stalled (moved %.1f and %.1f px, count %d)" % [np_drive.moved[0], np_drive.moved[1], _world._traffic.patience_count])
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var xbus: Node2D = _world._cars[0]
	var xcar: Node2D = _world._cars[1]
	xbus.stopped = false
	xcar.stopped = false
	xcar.offset = 58.0
	_world._traffic.adopt_network()
	var xtrack_x: float = xcar.position.x
	_tool(Action.TRACK)
	_stroke([Vector2(xtrack_x, 500.0), Vector2(xtrack_x, 700.0)])
	_world._traffic.adopt_network()
	_world._traffic.step(1.0 / 60.0)
	var started_on_crossing: bool = _world._traffic.on_crossing(xcar)
	var xstart_off: float = xcar.offset
	for frame in 8 * 60:
		_world._traffic.step(1.0 / 60.0)
		if not _world._traffic.on_crossing(xcar): break
	var x_advanced: bool = xcar.offset < xstart_off - 4.0 and not _world._traffic.on_crossing(xcar)
	_check(started_on_crossing and x_advanced, "A car on a level crossing next to the bus clears the rails instead of freezing (started_on=%s, advanced=%s, off %.1f->%.1f)" % [str(started_on_crossing), str(x_advanced), xstart_off, xcar.offset])


## Outcome contracts for the patience rule: hard rules (child-stopped vehicle, occupied zebra,
## red light, uncompleted STOP, closed crossing entry from the road) are never bypassed,
## adopt_network and vehicle removal clear state safely, and vehicles already on rails clear
## off them.
func _patience_recovery_checks() -> void:
	var lanes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hairpin_bus_car_lanes.json"))
	# 1. Adjacent child-stopped third car stays put and blocks vehicles that have not overlapped it.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var bus: Node2D = _world._cars[0]
	var car: Node2D = _world._cars[1]
	bus.stopped = false
	car.stopped = false
	_world._traffic.adopt_network()
	var adj_third := _junction_car(0, 10.0, -1, "car", 7)
	_world._traffic.bind_car(adj_third)
	adj_third.pose()
	adj_third.stopped = true
	var third_start: Vector2 = adj_third.position
	var min_car_third: float = _world._traffic._car_gap(car.position, car.rotation, adj_third, car)
	var start_car_third: float = min_car_third
	for frame in 12 * 60:
		_world._traffic.step(1.0 / 60.0)
		min_car_third = minf(min_car_third, _world._traffic._car_gap(car.position, car.rotation, adj_third, car))
	_check(adj_third.position.is_equal_approx(third_start) and start_car_third >= _world._traffic.GAP and min_car_third >= _world._traffic.GAP - 0.1, "An adjacent child-stopped car stays put and is not entered by the waiting car (gap %.1f -> %.1f)" % [start_car_third, min_car_third])
	# 2. adopt_network during active impatience clears impatient and patience_wait cleanly.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	for v in _world._cars: v.stopped = false
	_world._traffic.adopt_network()
	var adopt_saw := false
	for frame in 10 * 60:
		_world._traffic.step(1.0 / 60.0)
		if _world._cars.any(func(v): return v.impatient):
			adopt_saw = true
			_world._traffic.adopt_network()
			break
	var calm := func(v): return not v.impatient and not v.trying and not v.held and v.patience_wait == 0.0
	var cleared_ok: bool = _world._cars.all(calm)
	for frame in 60: _world._traffic.step(1.0 / 60.0)
	var stayed_ok: bool = _world._cars.all(func(v): return not v.impatient and not v.trying and not v.held)
	_check(adopt_saw and cleared_ok and stayed_ok, "adopt_network clears active patience state cleanly (saw %s, cleared %s, still clear after 1 s %s)" % [str(adopt_saw), str(cleared_ok), str(stayed_ok)])
	# 3. Freeing a vehicle mid-impatience causes no errors and the survivor clears.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var rem_bus: Node2D = _world._cars[0]
	var rem_car: Node2D = _world._cars[1]
	rem_bus.stopped = false
	rem_car.stopped = false
	_world._traffic.adopt_network()
	var rem_saw := false
	for frame in 10 * 60:
		_world._traffic.step(1.0 / 60.0)
		if rem_bus.impatient or rem_car.impatient:
			rem_saw = true
			_world._cars.erase(rem_bus)
			_world._traffic.forget_car(rem_bus)
			rem_bus.queue_free()
			await process_frame
			break
	for frame in 6 * 60: _world._traffic.step(1.0 / 60.0)
	_check(rem_saw and not rem_car.impatient, "Removing and freeing one vehicle mid-impatience clears the survivor cleanly (saw %s)" % str(rem_saw))
	# 4. Occupied zebra holds vehicles without impatience until the walker clears.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var zpos := Vector2(536.0, 597.5)
	var zcrossing := {"road": 0, "offset": 23.8, "half": 6.0, "stop_half": 6.0, "point": zpos, "axis": Vector2.RIGHT, "shift": 0.0, "closed": false, "length": _world._roads.network.curves[0].get_baked_length(), "index": 0}
	_world._walkways.pedestrian_crossings.roads = [zcrossing]
	var zcell := Vector2i((zpos / _world._walkways.CROSSING_BUCKET).floor())
	_world._walkways._zebra_buckets = {zcell: [0]}
	var zbus: Node2D = _world._cars[0]
	var zcar: Node2D = _world._cars[1]
	zbus.stopped = false
	zcar.stopped = false
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	_world._cargo_layer.add_child(walker)
	walker.place(_world._cargo_layer, zpos, false)
	_world._cargo.append(walker)
	walker.walk_goal = {"node": null, "slot": "door"}
	_world._walks._walkers.append(walker)
	var zroute: Array = []
	for leg in 20: zroute.append(Vector2(536, 594 if leg % 2 == 0 else 602))
	_world._walks._step(walker, {}, zroute, 0)
	_world._traffic.adopt_network()
	var zbus_start: Vector2 = zbus.position
	for frame in 6 * 60: _world._traffic.step(1.0 / 60.0)
	var zebra_held: bool = not zcar.impatient and zcar.offset > 40.0
	_world._walks._walkers.erase(walker)
	_world._cargo.erase(walker)
	walker.queue_free()
	var zcar_start: Vector2 = zcar.position
	var z_both_moved := false
	for frame in 30 * 60:
		_world._traffic.step(1.0 / 60.0)
		if zcar.position.distance_to(zcar_start) > 30.0 and zbus.position.distance_to(zbus_start) > 30.0:
			z_both_moved = true
			break
	_check(zebra_held and z_both_moved, "An occupied zebra holds the car without impatience until the walker clears (held %s, moved %.0f/%.0f)" % [str(zebra_held), zcar.position.distance_to(zcar_start), zbus.position.distance_to(zbus_start)])
	# 4b. Occupied zebra appearing during impatience still stops the car before the stop line.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var pcrossing := {"road": 0, "offset": 26.0, "half": 4.0, "stop_half": 4.0, "point": Vector2(527.0, 597.5), "axis": Vector2.RIGHT, "shift": 0.0, "closed": false, "length": _world._roads.network.curves[0].get_baked_length(), "index": 0}
	_world._walkways.pedestrian_crossings.roads = [pcrossing]
	var pcell := Vector2i((Vector2(527.0, 597.5) / _world._walkways.CROSSING_BUCKET).floor())
	_world._walkways._zebra_buckets = {pcell: [0]}
	var pbus: Node2D = _world._cars[0]
	var pcar: Node2D = _world._cars[1]
	pbus.stopped = false
	pcar.stopped = false
	_world._traffic.adopt_network()
	var p_saw_imp := false
	for frame in 10 * 60:
		_world._traffic.step(1.0 / 60.0)
		if not p_saw_imp and (pbus.impatient or pcar.impatient):
			p_saw_imp = true
			var pwalker := Main.Cargo.new()
			pwalker.character_kind = "person"
			_world._cargo_layer.add_child(pwalker)
			pwalker.place(_world._cargo_layer, Vector2(527.0, 597.5), false)
			_world._cargo.append(pwalker)
			pwalker.walk_goal = {"node": null, "slot": "door"}
			_world._walks._walkers.append(pwalker)
			var proute: Array = []
			for leg in 20: proute.append(Vector2(527, 594 if leg % 2 == 0 else 602))
			_world._walks._step(pwalker, {}, proute, 0)
	_check(p_saw_imp and pcar.road == 0 and pcar.offset >= 47.9, "An occupied zebra appearing during impatience still stops the car before the stop line (saw %s, car road %d off %.1f)" % [str(p_saw_imp), pcar.road, pcar.offset])
	# 5. Child-stopped vehicle in a mutual block stays put and blocks impatience.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var cs_bus: Node2D = _world._cars[0]
	var cs_car: Node2D = _world._cars[1]
	cs_bus.stopped = false
	cs_car.stopped = false
	_world._traffic.adopt_network()
	for frame in roundi(2.0 * 60.0): _world._traffic.step(1.0 / 60.0)
	var cs_bus_at: Vector2 = cs_bus.position
	cs_bus.stopped = true
	for frame in 6 * 60: _world._traffic.step(1.0 / 60.0)
	_check(cs_bus.position.is_equal_approx(cs_bus_at) and not cs_car.impatient and _world._traffic.patience_count == 0, "A child-stopped vehicle in a mutual block stays put and prevents impatience (count %d)" % _world._traffic.patience_count)
	# 6. Red traffic light holds the car without impatience until green.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var rbus: Node2D = _world._cars[0]
	var rcar: Node2D = _world._cars[1]
	rbus.stopped = false
	rcar.stopped = false
	_world._traffic.adopt_network()
	var red_edge: Dictionary = _world._roads.network.edges[rcar.edge]
	var snode: int = red_edge.to if rcar.direction > 0 else red_edge.from
	var rcar_key: int = rcar.edge * 2 + (1 if rcar.direction > 0 else 0)
	var rbus_key: int = rbus.edge * 2 + (1 if rbus.direction > 0 else 0)
	var sig_info := {"index": 0, "node": snode, "position": _world._roads.network.nodes[snode].position, "keys": PackedInt32Array([rcar_key, rbus_key]), "axes": PackedVector2Array([Vector2.LEFT, Vector2.UP]), "lane_to_arm": {rcar_key: 0, rbus_key: 1}, "arm_group": PackedInt32Array([0, 1]), "groups": [[0], [1]]}
	_world._roads.signal_nodes[snode] = sig_info
	_world._traffic.sync_signals()
	_world._traffic._signal_states[snode].phase = 1
	_world._traffic._signal_states[snode].state = TrafficLights.STATE_GREEN
	_world._traffic._signal_states[snode].elapsed = 0.0
	_world._traffic._publish_signal(snode)
	var rcar_start: Vector2 = rcar.position
	for frame in 6 * 60:
		_world._traffic._signal_states[snode].elapsed = 0.0
		_world._traffic.step(1.0 / 60.0)
	var red_held: bool = not rcar.impatient and rcar.position.distance_to(rcar_start) < 5.0
	_world._roads.signal_nodes.erase(snode)
	_world._traffic.sync_signals()
	var red_released := false
	for frame in 25 * 60:
		_world._traffic.step(1.0 / 60.0)
		if rcar.position.distance_to(rcar_start) > 40.0 and not rcar.impatient:
			red_released = true
			break
	_check(red_held and red_released, "A red traffic light holds the car without impatience until green (held %s, moved %.0f px, imp %s)" % [str(red_held), rcar.position.distance_to(rcar_start), str(rcar.impatient)])
	# 7. Uncompleted STOP sign on hairpin_bus_car_stop.json: car completes its STOP while bus clears.
	var stop_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hairpin_bus_car_stop.json"))
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, stop_data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	_world._traffic.adopt_network()
	var sbus: Node2D = _world._cars[0]
	var scar: Node2D = _world._cars[1]
	var sed: Dictionary = _world._roads.network.edges[scar.edge]
	var stop_node: int = sed.to if scar.direction > 0 else sed.from
	var stop_line: float = sed.length - _world._traffic._trim(scar.edge, stop_node)
	var stop_stood := 0.0
	var scar_entered_early := false
	for frame in 12 * 60:
		_world._traffic.step(1.0 / 60.0)
		if scar.turn.is_empty() and stop_line - scar.progress <= 0.5 and scar.speed <= 0.01: stop_stood += 1.0 / 60.0
		if not scar.turn.is_empty() and stop_stood < _world._traffic.STOP_SECONDS - 0.1: scar_entered_early = true
		if not scar.turn.is_empty(): break
	_check(not scar_entered_early and stop_stood >= _world._traffic.STOP_SECONDS - 0.1, "Patience never bypasses an uncompleted STOP sign (stood %.2f s, early %s)" % [stop_stood, str(scar_entered_early)])
	# 8. Car already on a closed crossing clears off while the outsider bus stays outside.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var cbus: Node2D = _world._cars[0]
	var ccar: Node2D = _world._cars[1]
	cbus.stopped = false
	ccar.stopped = false
	_tool(Action.TRACK)
	_stroke([Vector2(538.0, 500.0), Vector2(538.0, 700.0)])
	var closed_crossing: Dictionary = _world._roads.rail_crossings[0]
	closed_crossing.feature.set_process(false)
	closed_crossing.feature.barrier = 1.0
	_world._traffic.adopt_network()
	var occupant_at_start: bool = _world._traffic._occupies(ccar, closed_crossing)
	var bus_stayed_outside: bool = not _world._traffic._occupies(cbus, closed_crossing)
	var ccar_cleared_calm := false
	for frame in 18 * 60:
		_world._traffic.step(1.0 / 60.0)
		bus_stayed_outside = bus_stayed_outside and not _world._traffic._occupies(cbus, closed_crossing)
		if not _world._traffic._occupies(ccar, closed_crossing) and not ccar.impatient:
			ccar_cleared_calm = true
	_check(occupant_at_start and not _world._traffic._occupies(ccar, closed_crossing) and bus_stayed_outside and ccar_cleared_calm, "Only the car already on the closed crossing clears off the rails while the outsider bus stays outside (outside %s, cleared_calm %s, occ %s)" % [str(bus_stayed_outside), str(ccar_cleared_calm), str(_world._traffic._occupies(ccar, closed_crossing))])
	var cbus_at_open: Vector2 = cbus.position
	closed_crossing.feature.barrier = 0.0
	var bus_moved_on := false
	for frame in 8 * 60:
		_world._traffic.step(1.0 / 60.0)
		if cbus.position.distance_to(cbus_at_open) > 20.0:
			bus_moved_on = true
			break
	_check(bus_moved_on, "After the gate opens the bus moves on")
	# 9. Boxed-in vehicles on closed rails both leave once the blocker ahead moves.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])])
	_tool(Action.TRACK)
	_stroke([Vector2(600, 300), Vector2(600, 500)])
	var r19_t = _world._traffic
	r19_t.adopt_network()
	var r19_crossing: Dictionary = _world._roads.rail_crossings[0]
	r19_crossing.feature.set_process(false)
	r19_crossing.feature.barrier = 1.0
	var r19_port := float(r19_crossing.roads[0].offset)
	var r19_w := _junction_car(0, r19_port + 10.0, 1, "bus", 1)
	var r19_y := _junction_car(0, r19_port - 10.0, 1, "car", 2)
	var r19_c := _junction_car(0, r19_port + 64.0, 1, "car", 3)
	var r19_q := _junction_car(0, r19_port - 35.0, 1, "car", 4)
	for vehicle in _world._cars: vehicle.stopped = false
	r19_c.speed_scale = 0.0
	r19_q.speed_scale = 0.0
	r19_t.adopt_network()
	var r19_both: bool = r19_t._occupies(r19_w, r19_crossing) and r19_t._occupies(r19_y, r19_crossing)
	for tick in 8 * 60: r19_t.step(1.0 / 60.0)
	r19_c.speed_scale = 1.0
	var r19_left := false
	for tick in 30 * 60:
		r19_t.step(1.0 / 60.0)
		if not r19_t._occupies(r19_w, r19_crossing) and not r19_t._occupies(r19_y, r19_crossing) and not r19_w.impatient and not r19_y.impatient:
			r19_left = true
			break
	_check(r19_both and r19_left, "Vehicles boxed in on closed rails leave once the car ahead moves")
	# 10. A closed crossing 5 px ahead holds the bus back instead of letting impatience enter it.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)]), PackedVector2Array([Vector2(200, 514), Vector2(1000, 514)])])
	_tool(Action.TRACK)
	_stroke([Vector2(620, 380), Vector2(620, 580)])
	for crossing in _world._roads.rail_crossings: crossing.feature.barrier = 1.0
	var r5_bus := _junction_car(0, 100.0, 1, "bus", 1)
	var r5_car := _junction_car(1, 200.0, -1, "car", 2)
	r5_bus.stopped = false
	r5_car.stopped = false
	_world._traffic.adopt_network()
	var r5_t := _world._traffic
	r5_t._blocks = r5_t._blocks.filter(func(blk): return blk.road == 0)
	r5_t._index_blocks = -1
	var r5_entry := float(r5_t._blocks[0].start)
	r5_bus.offset = r5_entry - 5.0
	r5_t.bind_car(r5_bus)
	r5_bus.pose()
	r5_car.offset = r5_entry + 28.0
	r5_t.bind_car(r5_car)
	r5_car.pose()
	var r5_start: float = r5_bus.offset
	for frame in 6 * 60: r5_t.step(1.0 / 60.0)
	_check(not r5_bus.impatient and r5_bus.offset <= r5_entry + 0.1 and r5_bus.offset >= r5_start - 0.1, "A closed crossing 5 px ahead prevents impatience from entering closed rails (off %.1f -> %.1f, entry %.1f)" % [r5_start, r5_bus.offset, r5_entry])


## A red linked zebra on the hairpin where a bus and a car meet nose to nose. On red neither loses
## patience, however long it takes, and the car stays before the zebra; on green both drive away.
## First the saved stall: the mutual block is still there on green and patience has to clear it. The
## fold pushes the stop line of the light so far back that it holds the car there as well. So the zebra
## then lies farther out, where only its own line can stop the car: without the link the car drives
## over it to its light.
func _hairpin_red_linked_zebra() -> void:
	await _hairpin_zebra_scene(26.0, -1.0, true)
	await _hairpin_zebra_scene(62.0, 110.0, false)
	await _hairpin_zebra_scene(62.0, 110.0, true)


## The zebra lies at `zebra_at` on the car's road; a `car_at` of 0 or more moves the car there first.
func _hairpin_zebra_scene(zebra_at: float, car_at: float, linked: bool) -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	Main.WorldStore.restore(_world, JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hairpin_bus_car_lanes.json")))
	traffic = _world._traffic
	traffic.set_process(false)
	var bus: Node2D = _world._cars[0]
	var car: Node2D = _world._cars[1]
	bus.stopped = false
	car.stopped = false
	traffic.adopt_network()
	var network = _world._roads.network
	var edge: Dictionary = network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	var zebra := {"road": 0, "offset": zebra_at, "half": 4.0, "stop_half": 4.0, "point": network.curves[0].sample_baked(zebra_at), "axis": Vector2.RIGHT, "shift": 0.0, "closed": false, "length": network.curves[0].get_baked_length(), "index": 0}
	_world._walkways.pedestrian_crossings.roads = [zebra]
	var alone := car_at >= 0.0
	if alone:
		car.offset = car_at
		traffic.bind_car(car)
		car.pose()
	# The fold is a cluster of junctions a few px apart, too sharp for the traffic light tool, so its
	# lights are laid by hand on all of them (the bus and the car come to different ones): every arm is
	# in group 0, and group 1 stands for the pedestrians' phase. The zebra is linked by the game.
	var lights: Array = range(network.nodes.size()).filter(func(id): return network.nodes[id].ports.size() >= 3)
	for id in lights:
		var info := {"index": id, "node": id, "position": network.nodes[id].position, "keys": PackedInt32Array(), "axes": TrafficLights.arms(network, id), "lane_to_arm": {}, "arm_group": PackedInt32Array(), "groups": [[], []]}
		for port in network.nodes[id].ports:
			var key: int = TrafficLights.lane_key(port)
			info.lane_to_arm[key] = info.keys.size()
			info.groups[0].append(info.keys.size())
			info.keys.append(key)
			info.arm_group.append(0)
		_world._roads.signal_nodes[id] = info
	_world._roads.refresh_pedestrian_signals()
	var show := func(phase: int) -> void:
		for id in lights:
			traffic._signal_states[id].merge({"phase": phase, "next_phase": phase, "state": TrafficLights.STATE_GREEN, "elapsed": 0.0}, true)
			traffic._publish_signal(id)
	show.call(1)
	var line: float = zebra.offset + zebra.stop_half
	if not linked:
		_world._roads.ped_signal_by_node = {}
		_world._roads.ped_signal_by_crossing = {}
		for frame in 10 * 60:
			show.call(1)
			traffic.step(1.0 / 60.0)
		_check(car.road == 0 and car.turn.is_empty() and car.waiting and car.offset - car.body_half_length() < line - 1.0, "Without the link the car drives over the zebra to the stop line of its light (front %.1f, line %.1f)" % [car.offset - car.body_half_length(), line])
		return
	var links: Array = _world._roads.ped_signal_by_node.get(node, [])
	_check(links.size() == 1 and links[0].edge == car.edge and traffic.pedestrian_signal_green(0) and traffic._ped_signal_limit(car, true) >= 0.0, "The zebra on the hairpin links to its light and the red holds the car before it (links %d, limit %.1f)" % [links.size(), traffic._ped_signal_limit(car, true)])
	var car_start: Vector2 = car.position
	var bus_start: Vector2 = bus.position
	var calm := true
	var before_line := true
	var no_turn := true
	for frame in 20 * 60:
		show.call(1)
		traffic.step(1.0 / 60.0)
		calm = calm and [bus, car].all(func(v): return not v.impatient and not v.trying and v.patience_wait < traffic.PATIENCE_SECONDS)
		before_line = before_line and car.road == 0 and car.offset - car.body_half_length() >= line
		no_turn = no_turn and car.turn.is_empty() and bus.turn.is_empty()
	_check(calm and traffic.patience_count == 0, "At the red linked zebra on the hairpin nobody loses patience for 20 s (count %d)" % traffic.patience_count)
	_check(before_line and no_turn, "Nobody drives over the red zebra or into the junction (car front %.1f, line %.1f, moved %.1f and %.1f px)" % [car.offset - car.body_half_length(), line, bus.position.distance_to(bus_start), car.position.distance_to(car_start)])
	var limit: float = traffic._ped_signal_limit(car, true)
	edge = network.edges[car.edge]
	var to_light: float = edge.length - traffic._trim(car.edge, node) - car.progress
	_check(car.waiting and bus.waiting and limit >= 0.0 and limit < 2.0, "The car stands at the zebra line and the bus waits as well (%.1f px before the zebra line)" % limit)
	if alone: _check(to_light > traffic.RULE_SOON, "Only the zebra holds the car, its light is too far ahead (%.1f px)" % to_light)
	show.call(0)
	_check(not traffic.pedestrian_signal_green(0) and traffic._ped_signal_limit(car, true) < 0.0, "Green for the vehicles releases the zebra line")
	var overlap := {"current": 0.0, "longest": 0.0, "unexplained": 0, "stall": 0.0}
	var moved := [0.0, 0.0]
	var apart := false
	var took := 0.0
	while took < 30.0 and not apart:
		show.call(0)
		var drive := _drive_pair(bus, car, 0.5, overlap)
		took += 0.5
		for i in 2: moved[i] += drive.moved[i]
		apart = moved.min() > 100.0 and overlap.current == 0.0 and not bus.impatient and not car.impatient
	_check(apart and (alone or traffic.patience_count >= 1), "After green both drive away calm, out of the saved stall by patience (%.1f s, moved %.0f and %.0f px, count %d)" % [took, moved[0], moved[1], traffic.patience_count])
	_check(overlap.unexplained == 0 and overlap.longest <= HAIRPIN_PASS_SECONDS and overlap.stall <= HAIRPIN_STALL_SECONDS, "They overlap only while one passes and stand no longer than one patience (overlap %.1f s, %d frames without impatience, stall %.1f s)" % [overlap.longest, overlap.unexplained, overlap.stall])


## Nightly 2026-12-22 (`car_stalled`, roads_stress seed 202612222 step 24): on a hairpin fold
## the leader and oncoming car are blocked by the follower behind the leader. The leader becomes
## impatient after PATIENCE_SECONDS (the follower stays calm behind it) and all three clear.
func _fold_follower_mutual_block() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/nightly_fold_stall.json"))
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	var follower: Node2D = _world._cars[0]
	var oncoming: Node2D = _world._cars[1]
	var leader: Node2D = _world._cars[3]
	var trio: Array = [follower, oncoming, leader]
	var moved := [0.0, 0.0, 0.0]
	var last: Array = [follower.position, oncoming.position, leader.position]
	var follower_impatient := false
	for frame in 25 * 60:
		_world._traffic.step(1.0 / 60.0)
		follower_impatient = follower_impatient or follower.impatient
		for i in trio.size():
			moved[i] += last[i].distance_to(trio[i].position)
			last[i] = trio[i].position
	_check(moved[0] > 100.0 and moved[1] > 100.0 and moved[2] > 100.0 and not follower.impatient and not oncoming.impatient and not leader.impatient, "Fold stall from nightly seed 202612222 clears without lasting impatience (moved %.0f/%.0f/%.0f px)" % [moved[0], moved[1], moved[2]])
	_check(_world._traffic.patience_count >= 1 and not follower_impatient, "In the fold stall the leader/oncoming clear while the following car stays calm (count %d, follower_imp %s)" % [_world._traffic.patience_count, str(follower_impatient)])
	# Two cars only (leader + follower alone).
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	var keep_follower: Node2D = _world._cars[0]
	var keep_leader: Node2D = _world._cars[3]
	for vehicle in _world._cars.duplicate():
		if vehicle != keep_follower and vehicle != keep_leader:
			_world._cars.erase(vehicle)
			vehicle.queue_free()
	_world._traffic.adopt_network()
	var pair_moved := [0.0, 0.0]
	var pair_last: Array = [keep_follower.position, keep_leader.position]
	var keep_follower_imp := false
	for frame in 25 * 60:
		_world._traffic.step(1.0 / 60.0)
		keep_follower_imp = keep_follower_imp or keep_follower.impatient
		for i in 2:
			var vehicle: Node2D = [keep_follower, keep_leader][i]
			pair_moved[i] += pair_last[i].distance_to(vehicle.position)
			pair_last[i] = vehicle.position
	_check(pair_moved[0] > 100.0 and pair_moved[1] > 100.0 and not keep_follower_imp and not keep_leader.impatient, "Two-car fold stall clears via leader patience without follower impatience (moved %.0f/%.0f px)" % [pair_moved[0], pair_moved[1]])
	# Two cars settled just above GAP.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	var gap_follower: Node2D = _world._cars[0]
	var gap_leader: Node2D = _world._cars[3]
	for vehicle in _world._cars.duplicate():
		if vehicle != gap_follower and vehicle != gap_leader:
			_world._cars.erase(vehicle)
			vehicle.queue_free()
	_world._traffic.adopt_network()
	for frame in 6 * 60:
		_world._traffic.step(1.0 / 60.0)
		if gap_follower.wait_seconds >= 2.5 and gap_leader.wait_seconds >= 2.5: break
	gap_follower.progress -= 2.5
	gap_follower.pose()
	var settled_gap: float = _world._traffic._car_gap(gap_follower.position, gap_follower.rotation, gap_leader, gap_follower)
	var gap_moved := [0.0, 0.0]
	var gap_last: Array = [gap_follower.position, gap_leader.position]
	for frame in 25 * 60:
		_world._traffic.step(1.0 / 60.0)
		for i in 2:
			var vehicle: Node2D = [gap_follower, gap_leader][i]
			gap_moved[i] += gap_last[i].distance_to(vehicle.position)
			gap_last[i] = vehicle.position
	_check(settled_gap > 21.0 and gap_moved[0] > 100.0 and gap_moved[1] > 100.0 and not gap_leader.impatient and not gap_follower.impatient, "Two-car fold stall with resting gap above GAP clears (gap %.2f px, moved %.0f/%.0f px)" % [settled_gap, gap_moved[0], gap_moved[1]])
	# Negative: oncoming car stopped by the child keeps follower put behind it; leader never enters oncoming.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	var held_follower: Node2D = _world._cars[0]
	var held_oncoming: Node2D = _world._cars[1]
	var held_leader: Node2D = _world._cars[3]
	held_oncoming.stopped = true
	_world._traffic.adopt_network()
	var oncoming_start: Vector2 = held_oncoming.position
	var follower_start: Vector2 = held_follower.position
	var min_leader_oncoming := INF
	for frame in 12 * 60:
		_world._traffic.step(1.0 / 60.0)
		min_leader_oncoming = minf(min_leader_oncoming, _world._traffic._car_gap(held_leader.position, held_leader.rotation, held_oncoming, held_leader))
	_check(held_oncoming.position.is_equal_approx(oncoming_start) and held_follower.position.distance_to(follower_start) < 1.0 and not held_follower.impatient and min_leader_oncoming >= _world._traffic.GAP - 0.1, "Follower stays put behind a child-stopped car and leader never enters the stopped car (f_moved %.1f, min_gap %.1f)" % [held_follower.position.distance_to(follower_start), min_leader_oncoming])
	# Negative: ordinary queue at a STOP line stays calm.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 600), Vector2(1100, 600)]), PackedVector2Array([Vector2(650, 600), Vector2(650, 300)])])
	_world._traffic.adopt_network()
	var stop_node := Main.Roads.Signs.junction_at(_world._roads.network, Vector2(650, 600), 40.0)
	_world._roads.apply_sign(stop_node, "stop")
	for attempt in 7:
		var sign = _world._roads.sign_nodes[stop_node]
		var axes: PackedVector2Array = Main.Roads.Signs.arms(_world._roads.network, stop_node)
		if sign != null and absf(axes[sign.main[0]].dot(Vector2.RIGHT)) > 0.9 and absf(axes[sign.main[1]].dot(Vector2.RIGHT)) > 0.9: break
		_world._roads.apply_sign(stop_node, "main")
	_world._traffic.adopt_network()
	var queue_leader := _junction_car(1, 55.0, -1)
	var queue_follower := _junction_car(1, 105.0, -1)
	_world._traffic.adopt_network()
	queue_leader.stopped = false
	queue_follower.stopped = false
	for frame in 12 * 60: _world._traffic.step(1.0 / 60.0)
	_check(_world._traffic.patience_count == 0, "An ordinary queue at a STOP line triggers no impatience (count %d)" % _world._traffic.patience_count)
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	_world._traffic.patience_enabled = false
	_world._traffic.adopt_network()
	var held: Array = [_world._cars[0], _world._cars[1], _world._cars[3]]
	var held_moved := [0.0, 0.0, 0.0]
	var held_last: Array = [held[0].position, held[1].position, held[2].position]
	for frame in 12 * 60:
		_world._traffic.step(1.0 / 60.0)
		for i in held.size():
			held_moved[i] += held_last[i].distance_to(held[i].position)
			held_last[i] = held[i].position
	_check(held_moved[0] < 10.0 and held_moved[1] < 10.0 and held_moved[2] < 10.0, "With patience_enabled off, the fold stall stays (moved %.1f/%.1f/%.1f px in 12 s)" % [held_moved[0], held_moved[1], held_moved[2]])


## STOP rule outcome checks (early STOP rescue is removed): a car held before its STOP line
## completes its full STOP_SECONDS wait at the line once free, while the bus clears the fold.
func _stop_early_rescue_checks() -> void:
	var stop_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hairpin_bus_car_stop.json"))
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, stop_data)
	_world._traffic.set_process(false)
	var bus: Node2D = _world._cars[0]
	var car: Node2D = _world._cars[1]
	bus.stopped = false
	car.stopped = false
	_world._traffic.adopt_network()
	var net = _world._roads.network
	var ed: Dictionary = net.edges[car.edge]
	var node: int = ed.to if car.direction > 0 else ed.from
	var stop_pos: float = ed.length - _world._traffic._trim(car.edge, node)
	var stood_at_line := 0.0
	var entered_early := false
	var bus_start: Vector2 = bus.position
	var car_start: Vector2 = car.position
	for frame in 20 * 60:
		_world._traffic.step(1.0 / 60.0)
		if car.turn.is_empty() and stop_pos - car.progress <= 0.5 and car.speed <= 0.01: stood_at_line += 1.0 / 60.0
		if not car.turn.is_empty() and stood_at_line < _world._traffic.STOP_SECONDS - 0.1: entered_early = true
		if bus.position.distance_to(bus_start) > 100.0 and car.position.distance_to(car_start) > 100.0: break
	_check(not entered_early and stood_at_line >= _world._traffic.STOP_SECONDS - 0.1 and bus.position.distance_to(bus_start) > 100.0 and car.position.distance_to(car_start) > 100.0, "In hairpin_bus_car_stop the car performs its full STOP at the line while both clear (stood %.2f s, early %s)" % [stood_at_line, str(entered_early)])
	# Free approach to a STOP sign never passes the line without waiting STOP_SECONDS.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)]), PackedVector2Array([Vector2(600, 200), Vector2(600, 760)])])
	_world._traffic.adopt_network()
	var snode := -1
	for n in _world._roads.network.nodes.size():
		if _world._roads.network.nodes[n].ports.size() == 4: snode = n
	_world._roads.apply_sign(snode, "stop")
	var scar := _junction_car(1, 200.0, 1, "car", 1)
	scar.stopped = false
	_world._traffic.adopt_network()
	var snet = _world._roads.network
	var sed: Dictionary = snet.edges[scar.edge]
	var sline: float = sed.length - _world._traffic._trim(scar.edge, snode)
	var line_wait := 0.0
	var passed := false
	for frame in 6 * 60:
		_world._traffic.step(1.0 / 60.0)
		if scar.turn.is_empty() and sline - scar.progress <= 0.5 and scar.speed <= 0.01: line_wait += 1.0 / 60.0
		if not scar.turn.is_empty():
			passed = true
			break
	_check(passed and line_wait >= _world._traffic.STOP_SECONDS - 0.1, "Car on a free STOP approach waits STOP_SECONDS at the line before entering (passed %s, waited %.2f s)" % [str(passed), line_wait])
	# A follower behind a leader within 16 px of a STOP line waits calmly without skipping STOP.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)]), PackedVector2Array([Vector2(600, 200), Vector2(600, 760)])])
	_world._traffic.adopt_network()
	var lnode := -1
	for n in _world._roads.network.nodes.size():
		if _world._roads.network.nodes[n].ports.size() == 4: lnode = n
	_world._roads.apply_sign(lnode, "stop")
	var lnet = _world._roads.network
	var lprobe := _junction_car(1, 200.0, 1, "car", 1)
	_world._traffic.adopt_network()
	var led: Dictionary = lnet.edges[lprobe.edge]
	var lline: float = led.end - _world._traffic._trim(lprobe.edge, lnode)
	lprobe.offset = lline - 2.0
	lprobe.stopped = true
	var lback := _junction_car(1, lline - 12.0, 1, "car", 2)
	lback.stopped = false
	_world._traffic.adopt_network()
	for frame in 4 * 60: _world._traffic.step(1.0 / 60.0)
	_check(not lback.stop_done and not lback.impatient and lback.turn.is_empty(), "Car held by a leader within 16 px of a STOP line never skips STOP or turns impatient")


## Mutual fold block with one vehicle on an open level crossing: clears cleanly.
func _crossing_open_mutual_block() -> void:
	var lanes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hairpin_bus_car_lanes.json"))
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var bus: Node2D = _world._cars[0]
	var car: Node2D = _world._cars[1]
	bus.stopped = false
	car.stopped = false
	_tool(Action.TRACK)
	_stroke([Vector2(538.0, 500.0), Vector2(538.0, 700.0)])
	for crossing in _world._roads.rail_crossings: crossing.feature.set_process(false)
	if not _world._trains.is_empty():
		_world._trains[0].set_process(false)
	_world._traffic.adopt_network()
	_check(not _world._roads.rail_crossings.is_empty(), "Track stroke creates a crossing over the fold fixture")
	for frame in 120: _world._traffic.step(1.0 / 60.0)
	var on_open_crossing: bool = _world._traffic.on_crossing(car) and _world._roads.rail_crossings.all(func(crossing): return not _world._traffic._closed(crossing))
	var drive := _drive_pair(bus, car, 23.0)
	_check(on_open_crossing, "Car stands on an open crossing at the fold stall (on_crossing %s)" % str(_world._traffic.on_crossing(car)))
	_check(drive.moved[0] > 100.0 and drive.moved[1] > 100.0, "Bus and car blocked on an open crossing clear the fold instead of standing on the rails (moved %.0f and %.0f px)" % [drive.moved[0], drive.moved[1]])
	_check(drive.max_still_at_end < 0.5 and not bus.impatient and not car.impatient, "Both vehicles move at the end of the open-crossing drive without lasting impatience (longest wait %.2f s)" % drive.max_still_at_end)


## New outcome checks required for the patience rule: two-vehicle mutual block, owner blocked
## by several vehicles, chain of three, blocked crossing retreat, 30 s queues at red light and
## closed gate, child-stopped car, stopped mid-overlap (both roles + rails), and not-yet-reached
## child-stopped car.
func _patience_outcome_checks() -> void:
	# 1. Chain of three: three cars on a 3-arm junction cycle past each other via patience.
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var center := Vector2(640, 380)
	var roads: Array = []
	for i in 3:
		var axis := Vector2.LEFT.rotated(deg_to_rad(120.0 * i))
		roads.append(PackedVector2Array([center + axis * 220.0, center]))
	_world._roads.replace(roads)
	var c0 := _junction_car(0, 180.0, 1, "bus", 1)
	var c1 := _junction_car(1, 180.0, 1, "bus", 2)
	var c2 := _junction_car(2, 180.0, 1, "bus", 3)
	var chain: Array[Node2D] = [c0, c1, c2]
	traffic.adopt_network()
	var cnode: int = _world._roads.network.edges[c0.edge].to
	for v in chain:
		v.offset = 220.0 - traffic._trim(v.edge, cnode) + 12.0
		traffic.bind_car(v)
		v.pose()
		v.stopped = false
	var c_starts: Array = [c0.position, c1.position, c2.position]
	traffic._owners[cnode] = c0
	var chain_cleared := false
	for frame in 18 * 60:
		traffic.step(1.0 / 60.0)
		if c0.position.distance_to(c_starts[0]) > 60.0 and c1.position.distance_to(c_starts[1]) > 60.0 and c2.position.distance_to(c_starts[2]) > 60.0 and not c0.impatient and not c1.impatient and not c2.impatient:
			chain_cleared = true
			break
	_check(chain_cleared, "Chain of three blocked buses at a 3-arm junction clears cleanly")
	# 2. Blocked retreat from a crossing: held train ahead, vehicle behind -> backs off through vehicle behind.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	var ret_train := _crossing_test_train(Vector2(600, 150), Vector2(600, 750))
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])])
	var ret_crossing: Dictionary = _world._roads.rail_crossings[0]
	var ret_port := float(ret_crossing.roads[0].offset)
	var on_rails := _junction_car(0, ret_port, 1, "bus", 1)
	var behind := _junction_car(0, ret_port - 49.0, 1, "car", 2)
	traffic.adopt_network()
	on_rails.stopped = false
	behind.stopped = false
	behind.speed_scale = 0.0
	# Put the train in front of the crossing corridor so the bus triggers retreat without spawning in contact.
	ret_train.park_at(float(ret_crossing.track_offset) - 20.0)
	on_rails.crossing_retreat = true
	ret_train.set_stopped(false)
	ret_crossing.feature.set_process(false)
	ret_crossing.feature.barrier = 1.0
	# Re-seat the train clear of the bus body so forward motion is blocked while retreat is legal.
	ret_train.park_at(float(ret_crossing.track_offset) - 44.0)
	var ret_started_on: bool = traffic.on_crossing(on_rails)
	var ret_body_ok := true
	var ret_backed_off := false
	for frame in 12 * 60:
		ret_train._process(1.0 / 60.0)
		ret_body_ok = ret_body_ok and traffic._crossing_body_clear(on_rails.position, on_rails.rotation, ret_train, on_rails)
		traffic.step(1.0 / 60.0)
		if not traffic.on_crossing(on_rails) and on_rails.offset < ret_port:
			ret_backed_off = true
			break
	behind.speed_scale = 1.0
	var ret_separated := false
	for frame in 12 * 60:
		traffic.step(1.0 / 60.0)
		if traffic._car_gap(on_rails.position, on_rails.rotation, behind, on_rails) >= traffic.GAP and not on_rails.impatient and not behind.impatient:
			ret_separated = true
			break
	_check(ret_started_on and ret_backed_off and ret_body_ok and ret_separated, "A vehicle blocked on retreat backs off the rails through the car behind and then separates (on=%s, backed=%s, train_clear=%s, sep=%s)" % [str(ret_started_on), str(ret_backed_off), str(ret_body_ok), str(ret_separated)])
	# 3. Queue of three at a red light for 30 s: nobody becomes impatient, then all drive on green.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)]), PackedVector2Array([Vector2(600, 200), Vector2(600, 760)])])
	var sig_cars: Array[Node2D] = [_junction_car(0, 260.0, 1, "car", 1), _junction_car(0, 210.0, 1, "car", 2), _junction_car(0, 160.0, 1, "car", 3)]
	traffic.adopt_network()
	var sig_node: int = _world._roads.network.edges[sig_cars[0].edge].to
	_place_signals(sig_node)
	traffic.sync_signals()
	for v in sig_cars: v.stopped = false
	for frame in 30 * 60:
		traffic._signal_states[sig_node].phase = 1
		traffic._signal_states[sig_node].state = TrafficLights.STATE_GREEN
		traffic._signal_states[sig_node].elapsed = 0.0
		traffic._publish_signal(sig_node)
		traffic.step(1.0 / 60.0)
	var red_calm: bool = traffic.patience_count == 0 and sig_cars.all(func(v): return not v.impatient and v.position.x < 570.0)
	var sig_pos: Array = [sig_cars[0].position, sig_cars[1].position, sig_cars[2].position]
	traffic._signal_states[sig_node].phase = 0
	traffic._signal_states[sig_node].state = TrafficLights.STATE_GREEN
	traffic._signal_states[sig_node].elapsed = 0.0
	traffic._publish_signal(sig_node)
	for frame in 10 * 60:
		traffic._signal_states[sig_node].elapsed = 0.0
		traffic.step(1.0 / 60.0)
	var red_went: bool = sig_cars[0].position.distance_to(sig_pos[0]) > 80.0 and sig_cars[1].position.distance_to(sig_pos[1]) > 80.0 and sig_cars[2].position.distance_to(sig_pos[2]) > 80.0
	_check(red_calm and red_went, "Queue of three at a red light stays calm for 30 s then moves on green (calm=%s, went=%s, count=%d)" % [str(red_calm), str(red_went), traffic.patience_count])
	# 4. Queue of three at a closed gate for 30 s: nobody becomes impatient, then all drive when open.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_crossing_test_train(Vector2(600, 150), Vector2(600, 750)).park_at(80.0)
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])])
	var g_crossing: Dictionary = _world._roads.rail_crossings[0]
	var g_entry := float(traffic.blocks()[0].start)
	var g_cars: Array[Node2D] = [_junction_car(0, g_entry - 40.0, 1, "car", 1), _junction_car(0, g_entry - 90.0, 1, "car", 2), _junction_car(0, g_entry - 140.0, 1, "car", 3)]
	traffic.adopt_network()
	g_crossing.feature.set_process(false)
	g_crossing.feature.barrier = 1.0
	for v in g_cars: v.stopped = false
	for frame in 30 * 60: traffic.step(1.0 / 60.0)
	var gate_calm: bool = traffic.patience_count == 0 and g_cars.all(func(v): return not v.impatient and v.offset <= g_entry + 0.2)
	g_crossing.feature.barrier = 0.0
	for frame in 10 * 60: traffic.step(1.0 / 60.0)
	var gate_went: bool = g_cars.all(func(v): return v.offset > g_entry + 80.0)
	_check(gate_calm and gate_went, "Queue of three at a closed gate stays calm for 30 s then moves when open (calm=%s, went=%s, count=%d)" % [str(gate_calm), str(gate_went), traffic.patience_count])
	# 5. Child-stopped car: queue waits calmly, and an impatient car that has not reached it stops behind it.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])])
	var blocker_stopped := _junction_car(0, 450.0, 1, "car", 1)
	var approver := _junction_car(0, 390.0, 1, "car", 2)
	var queued := _junction_car(0, 340.0, 1, "car", 3)
	traffic.adopt_network()
	blocker_stopped.stopped = true
	approver.stopped = false
	queued.stopped = false
	approver.impatient = true
	var bs_pos: Vector2 = blocker_stopped.position
	var min_app_gap := INF
	for frame in 6 * 60:
		traffic.step(1.0 / 60.0)
		min_app_gap = minf(min_app_gap, traffic._car_gap(approver.position, approver.rotation, blocker_stopped, approver))
	_check(blocker_stopped.position.is_equal_approx(bs_pos) and min_app_gap >= traffic.GAP - 0.1 and not queued.impatient, "An impatient car that has not reached a child-stopped car stops behind it and never enters it (min_gap %.1f)" % min_app_gap)
	# 6. Stopped mid-overlap (both roles).
	# Role A: impatient car already overlaps other; child stops other -> impatient car finishes leaving.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])])
	var ra_imp := _junction_car(0, 400.0, 1, "car", 1)
	var ra_other := _junction_car(0, 412.0, 1, "car", 2)
	traffic.adopt_network()
	ra_imp.stopped = false
	ra_imp.impatient = true
	ra_other.stopped = true
	var ra_other_pos: Vector2 = ra_other.position
	var ra_start_gap: float = traffic._car_gap(ra_imp.position, ra_imp.rotation, ra_other, ra_imp)
	for frame in 8 * 60: traffic.step(1.0 / 60.0)
	var ra_end_gap: float = traffic._car_gap(ra_imp.position, ra_imp.rotation, ra_other, ra_imp)
	_check(ra_start_gap < traffic.GAP and ra_other.position.is_equal_approx(ra_other_pos) and ra_end_gap >= traffic.GAP and not ra_imp.impatient, "Mid-overlap Role A: impatient car leaves a car stopped inside it while the stopped car stays put (gap %.1f -> %.1f)" % [ra_start_gap, ra_end_gap])
	# Role B: child stops the impatient car inside a non-impatient car -> other car finishes leaving.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])])
	var rb_other := _junction_car(0, 400.0, 1, "car", 1)
	var rb_stopped := _junction_car(0, 412.0, 1, "car", 2)
	traffic.adopt_network()
	rb_other.stopped = false
	rb_stopped.stopped = true
	var rb_stopped_pos: Vector2 = rb_stopped.position
	var rb_start_gap: float = traffic._car_gap(rb_other.position, rb_other.rotation, rb_stopped, rb_other)
	for frame in 10 * 60: traffic.step(1.0 / 60.0)
	var rb_end_gap: float = traffic._car_gap(rb_other.position, rb_other.rotation, rb_stopped, rb_other)
	_check(rb_start_gap < traffic.GAP and rb_stopped.position.is_equal_approx(rb_stopped_pos) and rb_end_gap >= traffic.GAP and not rb_other.impatient, "Mid-overlap Role B: non-impatient car leaves a car stopped inside it while the stopped car stays put (gap %.1f -> %.1f)" % [rb_start_gap, rb_end_gap])
	# Rail variant: child stops a car directly overlapping an impatient car on the rails -> rail car gets off.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_crossing_test_train(Vector2(600, 150), Vector2(600, 750)).park_at(80.0)
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])])
	var rr_crossing: Dictionary = _world._roads.rail_crossings[0]
	var rr_port := float(rr_crossing.roads[0].offset)
	var rr_rail := _junction_car(0, rr_port, 1, "car", 1)
	var rr_stopped := _junction_car(0, rr_port + 12.0, 1, "car", 2)
	traffic.adopt_network()
	rr_crossing.feature.set_process(false)
	rr_crossing.feature.barrier = 1.0
	rr_rail.stopped = false
	rr_rail.impatient = true
	rr_stopped.stopped = true
	var rr_start_on: bool = traffic.on_crossing(rr_rail)
	for frame in 10 * 60: traffic.step(1.0 / 60.0)
	# A stopped car that started on the rails clears off them first, then stops.
	_check(rr_start_on and not traffic.on_crossing(rr_rail) and not rr_rail.impatient and not traffic.on_crossing(rr_stopped), "Mid-overlap on rails: impatient car still clears off the rails past a car stopped inside it")


## Lights at a junction of one road along x and one along y: phase 0 is green for
## the first, phase 1 for the second.
func _place_signals(node: int) -> void:
	var keys := PackedInt32Array()
	var axes := PackedVector2Array()
	var lane_to_arm := {}
	var arm_group := PackedInt32Array()
	var groups := [[], []]
	var ports: Array = _world._roads.network.nodes[node].ports
	for i in ports.size():
		var port: Dictionary = ports[i]
		var key: int = port.edge * 2 + (1 if port.direction < 0 else 0)
		var road: int = _world._roads.network.edges[port.edge].road
		keys.append(key)
		axes.append(Vector2.LEFT if road == 0 and port.direction < 0 else Vector2.RIGHT if road == 0 else Vector2.UP if port.direction < 0 else Vector2.DOWN)
		lane_to_arm[key] = i
		var group := 0 if road == 0 else 1
		arm_group.append(group)
		groups[group].append(i)
	_world._roads.signal_nodes[node] = {"index": 0, "node": node, "position": _world._roads.network.nodes[node].position, "keys": keys, "axes": axes, "lane_to_arm": lane_to_arm, "arm_group": arm_group, "groups": groups}


## The node a vehicle is heading to and how far its stop line is from the start of its edge.
func _line_ahead(car: Node2D) -> Dictionary:
	var edge: Dictionary = _world._roads.network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	return {"node": node, "line": float(edge.length) - _world._traffic._trim(car.edge, node)}


## Impatience passes vehicles only: a rule holds an impatient one too, and a
## vehicle on the rails gets off them whatever else stands in its way.
func _patience_rule_checks() -> void:
	# 1. A red light and a STOP still to serve keep an impatient car out of the junction.
	for rule in ["red light", "STOP"]:
		await _fresh()
		var traffic = _world._traffic
		traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(200, 500), Vector2(1000, 500)]), PackedVector2Array([Vector2(640, 500), Vector2(640, 800)])])
		var car := _junction_car(1, 100.0, -1, "car", 1)
		traffic.adopt_network()
		var ahead := _line_ahead(car)
		car.offset = 100.0 - (ahead.line - car.progress)
		traffic.bind_car(car)
		car.pose()
		car.stopped = false
		if rule == "STOP": _world._roads.apply_sign(ahead.node, "stop")
		else:
			_place_signals(ahead.node)
			traffic.sync_signals()
		var waited := 0.0
		var early := false
		for frame in 12 * 60:
			var holds: bool = frame < 6 * 60 if rule == "red light" else waited < traffic.STOP_SECONDS - 0.1
			if rule == "red light":
				traffic._signal_states[ahead.node].phase = 0 if holds else 1
				traffic._signal_states[ahead.node].state = TrafficLights.STATE_GREEN
				traffic._signal_states[ahead.node].elapsed = 0.0
				traffic._publish_signal(ahead.node)
			# Alone on the road it would calm down by itself.
			car.impatient = true
			traffic.step(1.0 / 60.0)
			if not car.turn.is_empty():
				early = holds
				break
			if car.speed <= 0.01 and ahead.line - car.progress <= 0.5: waited += 1.0 / 60.0
		_check(not early and not car.turn.is_empty(), "An impatient car at the line waits as long as the %s holds and then goes (stood %.1f s, early %s)" % [rule, waited, str(early)])
	# 2. On the rails: the closed gate of the next crossing does not hold the vehicle,
	# whose train could never pass to open it, also while it drives through a
	# vehicle that stays there, and it never touches a train.
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var near := _crossing_test_train(Vector2(600, 150), Vector2(600, 750))
	var far := _crossing_test_train(Vector2(656, 150), Vector2(656, 750))
	near.park_at(80.0)
	far.park_at(80.0)
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])])
	for crossing in _world._roads.rail_crossings:
		crossing.feature.set_process(false)
		crossing.feature.barrier = 1.0
	var bus := _junction_car(0, 400.0, 1, "bus", 1)
	var standing := _junction_car(0, 440.0, 1, "car", 2)
	traffic.adopt_network()
	bus.stopped = false
	standing.stopped = false
	standing.speed_scale = 0.0
	var was_on: bool = traffic.on_crossing(bus)
	far.set_stopped(false)
	var clear := true
	for frame in 15 * 60:
		far._process(1.0 / 60.0)
		traffic.step(1.0 / 60.0)
		clear = clear and traffic._crossing_body_clear(bus.position, bus.rotation, near, bus) and traffic._crossing_body_clear(bus.position, bus.rotation, far, bus)
	_check(was_on and clear and bus.position.x > 720.0, "A vehicle on the rails drives off over the next track of its crossing group without touching a train (on %s, clear %s, x %.0f)" % [str(was_on), str(clear), bus.position.x])
	# The pose check refuses a closed crossing only from the road: a turn over two
	# crossings has no line between them. On a straight road the second line holds.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_crossing_test_train(Vector2(600, 150), Vector2(600, 750)).park_at(80.0)
	_crossing_test_train(Vector2(900, 150), Vector2(900, 750)).park_at(80.0)
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1100, 450)])])
	for crossing in _world._roads.rail_crossings:
		crossing.feature.set_process(false)
		crossing.feature.barrier = 1.0
	var on_one := _junction_car(0, 400.0, 1, "bus", 1)
	var off_rails := _junction_car(0, 200.0, 1, "bus", 1)
	traffic.adopt_network()
	var answers := []
	for vehicle in [on_one, off_rails]:
		vehicle.impatient = true
		answers.append(traffic._crossing_clear(Vector2(900, vehicle.position.y), vehicle.rotation, vehicle, vehicle.position, vehicle.rotation))
	_check(answers == [true, false], "The pose check refuses an impatient vehicle a closed crossing from the road, not from another one's rails (%s)" % str(answers))
	var next_line := INF
	for block in traffic.blocks(): if float(block.start) > on_one.offset: next_line = minf(next_line, float(block.start))
	on_one.stopped = false
	for frame in 15 * 60: traffic.step(1.0 / 60.0)
	_check(on_one.offset > 500.0 and on_one.offset <= next_line + 0.1 and not traffic.on_crossing(on_one), "A vehicle that leaves the rails stops at the next crossing's closed gate (offset %.0f, line %.0f)" % [on_one.offset, next_line])
	# 3. On the rails: a junction reserved by a vehicle that will not move does not hold it.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 500), Vector2(1000, 500)]), PackedVector2Array([Vector2(640, 500), Vector2(640, 800)])])
	var probe := _junction_car(0, 300.0, 1, "car", 1)
	traffic.adopt_network()
	var line: float = _line_ahead(probe).line
	_world._cars.erase(probe)
	probe.free()
	var parked := _crossing_test_train(Vector2(200.0 + line - 12.0, 150), Vector2(200.0 + line - 12.0, 750))
	parked.park_at(80.0)
	_world._roads.replace([PackedVector2Array([Vector2(200, 500), Vector2(1000, 500)]), PackedVector2Array([Vector2(640, 500), Vector2(640, 800)])])
	_world._roads.rail_crossings[0].feature.set_process(false)
	_world._roads.rail_crossings[0].feature.barrier = 1.0
	var on_rails := _junction_car(0, line, 1, "car", 1)
	var holder := _junction_car(1, 140.0, -1, "car", 2)
	traffic.adopt_network()
	var node: int = _line_ahead(on_rails).node
	on_rails.stopped = false
	# Stopped by the child in a turn of its own, it keeps what it reserved.
	holder.stopped = true
	var heading := Vector2.from_angle(holder.rotation)
	var points := PackedVector2Array([holder.position, holder.position + heading * 30.0, holder.position + heading * 60.0, holder.position + heading * 90.0])
	holder.turn = {"road": 1, "offset": holder.offset - 90.0, "direction": -1, "points": points, "distance": 5.0}
	holder.turn_curve = Main.RoadCar.curve_from(points)
	traffic._owners[node] = holder
	var stood_on: bool = traffic.on_crossing(on_rails)
	var from: Vector2 = on_rails.position
	for frame in 10 * 60: traffic.step(1.0 / 60.0)
	_check(stood_on and on_rails.position.distance_to(from) > 80.0, "A vehicle on the rails takes a junction a stopped vehicle has reserved (on %s, moved %.0f px)" % [str(stood_on), on_rails.position.distance_to(from)])
	# 4. Retreating with a vehicle behind, after it has stood behind one the child
	# had stopped: what held it earlier does not keep its patience empty.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	var train := _crossing_test_train(Vector2(600, 150), Vector2(600, 750))
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])])
	var crossing: Dictionary = _world._roads.rail_crossings[0]
	var port := float(crossing.roads[0].offset)
	var retreating := _junction_car(0, port, 1, "bus", 1)
	var behind := _junction_car(0, port - 60.0, 1, "bus", 2)
	var ahead_car := _junction_car(0, port + 56.0, 1, "car", 3)
	traffic.adopt_network()
	crossing.feature.set_process(false)
	crossing.feature.barrier = 1.0
	train.park_at(float(crossing.track_offset) - 200.0)
	retreating.stopped = false
	behind.stopped = false
	behind.speed_scale = 0.0
	ahead_car.stopped = true
	for frame in 4 * 60: traffic.step(1.0 / 60.0)
	_world._cars.erase(ahead_car)
	traffic.forget_car(ahead_car)
	ahead_car.free()
	retreating.crossing_retreat = true
	train.set_stopped(false)
	train.park_at(float(crossing.track_offset) - 44.0)
	var backed := false
	for frame in 15 * 60:
		train._process(1.0 / 60.0)
		traffic.step(1.0 / 60.0)
		if not traffic.on_crossing(retreating):
			backed = true
			break
	_check(backed, "A vehicle retreating with another behind it runs out of patience and leaves the rails, whatever held it before (offset %.0f, port %.0f)" % [retreating.offset, port])
	# 5. A queue behind a vehicle the child stopped is solid down to its last car,
	# far beyond the reach of a failed trial; released, it drives on.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1100, 450)]), PackedVector2Array([Vector2(320, 750), Vector2(320, 450)])])
	var queue: Array[Node2D] = []
	# Buses, so that nobody overtakes the stopped one.
	for i in 6: queue.append(_junction_car(0, 500.0 - 66.0 * i, 1, "bus", i + 1))
	var joiner := _junction_car(1, 100.0, 1, "car", 1)
	traffic.adopt_network()
	var join := _line_ahead(joiner)
	joiner.offset += join.line - joiner.progress
	traffic.bind_car(joiner)
	joiner.pose()
	for vehicle in _world._cars: vehicle.stopped = false
	queue[0].stopped = true
	for choice in 30:
		joiner.choice = choice
		var plan: Dictionary = traffic._plan(joiner, join.node, traffic._trim(joiner.edge, join.node))
		if plan.road == 0 and plan.direction == 1: break
	var tried := false
	var entered := false
	for frame in 20 * 60:
		# It keeps to the exit into the queue instead of taking the other one.
		joiner.wait_seconds = 0.0
		traffic.step(1.0 / 60.0)
		tried = tried or joiner.trying
		entered = entered or not joiner.turn.is_empty()
	var length: float = queue[0].position.distance_to(queue[5].position)
	_check(tried and not entered and length > traffic.CHILD_HOLD_REACH + 50.0, "A vehicle out of patience does not drive into the tail of a queue the child's stop holds (tried %s, entered %s, queue %.0f px)" % [str(tried), str(entered), length])
	var starts: Array = _world._cars.map(func(v): return v.position)
	queue[0].stopped = false
	var moved: Array = starts.map(func(_at): return 0.0)
	for frame in 10 * 60:
		traffic.step(1.0 / 60.0)
		for i in moved.size(): moved[i] = maxf(moved[i], _world._cars[i].position.distance_to(starts[i]))
	_check(moved.min() > 60.0 and _world._cars.all(func(v): return not v.held), "Once the child lets go the queue and the vehicle beside it drive on and no mark stays (least moved %.0f px)" % moved.min())
	# 6. Marks left with no stopped vehicle do not keep vehicles solid to each other.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	var center := Vector2(640, 380)
	var roads: Array = []
	for i in 3: roads.append(PackedVector2Array([center + Vector2.LEFT.rotated(deg_to_rad(120.0 * i)) * 220.0, center]))
	_world._roads.replace(roads)
	var marked: Array[Node2D] = []
	for i in 3: marked.append(_junction_car(i, 180.0, 1, "bus", i + 1))
	traffic.adopt_network()
	for vehicle in marked:
		vehicle.offset = 220.0 - traffic._trim(vehicle.edge, _line_ahead(vehicle).node) + 12.0
		traffic.bind_car(vehicle)
		vehicle.pose()
		vehicle.stopped = false
		vehicle.held = true
	var froms: Array = marked.map(func(v): return v.position)
	for frame in 18 * 60: traffic.step(1.0 / 60.0)
	var freed: Array = range(3).map(func(i): return marked[i].position.distance_to(froms[i]))
	_check(freed.min() > 60.0 and marked.all(func(v): return not v.held), "Vehicles marked with nothing stopped drive past each other again (least moved %.0f px)" % freed.min())
	# 7. Of two vehicles that have both waited long, only the longer wait takes over.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	traffic.patience_enabled = false
	_world._roads.replace([PackedVector2Array([Vector2(200, 500), Vector2(1000, 500)]), PackedVector2Array([Vector2(640, 500), Vector2(640, 800)])])
	var pair: Array[Node2D] = [_junction_car(0, 300.0, 1, "car", 1), _junction_car(1, 140.0, -1, "car", 2)]
	traffic.adopt_network()
	var junction: int = _line_ahead(pair[0]).node
	for vehicle in pair:
		vehicle.offset += vehicle.direction * (_line_ahead(vehicle).line - vehicle.progress)
		traffic.bind_car(vehicle)
		vehicle.pose()
		vehicle.stopped = false
		vehicle.speed_scale = 0.0
	for frame in 8 * 60: traffic.step(1.0 / 60.0)
	# Asked in turn every substep, two equals used to take it from each other.
	var owner = traffic._owners.get(junction)
	var other: Node2D = pair[1] if owner == pair[0] else pair[0]
	var equal: bool = traffic._owned_by_another(other, junction)
	other.wait_seconds += 1.0
	var longer: bool = traffic._owned_by_another(other, junction)
	_check(owner != null and equal and not longer, "Only a vehicle that has waited longer than a standing owner takes its junction over (equal refused %s, longer refused %s)" % [str(equal), str(longer)])


## A vehicle on the rails whose body already touches the train it holds: it
## leaves (whichever way is away from the train) and the train goes on, while no
## vehicle ever gets to touch a train it did not touch before.
func _car_touching_held_train() -> void:
	for side in [-10.0, 10.0]:
		await _fresh()
		var traffic = _world._traffic
		traffic.set_process(false)
		var train := _crossing_test_train(Vector2(600, 150), Vector2(600, 750))
		_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])])
		var crossing: Dictionary = _world._roads.rail_crossings[0]
		var gate: Node2D = crossing.feature
		gate.set_process(false)
		gate.barrier = 1.0
		var port := float(crossing.roads[0].offset)
		var car := _junction_car(0, port + side, 1, "car", 1)
		var outside := _junction_car(0, port - 90.0, 1, "car", 2)
		traffic.adopt_network()
		car.stopped = false
		outside.stopped = false
		# Run the train down the track until it just touches the car on the rails.
		var head := 180.0
		train.park_at(head)
		while traffic._crossing_body_clear(car.position, car.rotation, train, car) and head < 320.0:
			head += 1.0
			train.park_at(head)
		var touching: bool = not traffic._crossing_body_clear(car.position, car.rotation, train, car)
		var outside_clear: bool = traffic._crossing_body_clear(outside.position, outside.rotation, train, outside)
		train.set_stopped(false)
		var left := false
		var entered := false
		var train_start: Vector2 = train.cars[0].global_position
		for frame in 30 * 60:
			train._process(1.0 / 60.0)
			traffic.step(1.0 / 60.0)
			left = left or not traffic.on_crossing(car)
			entered = entered or not traffic._crossing_body_clear(outside.position, outside.rotation, train, outside)
			if left and train.cars[0].global_position.distance_to(train_start) > 100.0: break
		var went: float = train.cars[0].global_position.distance_to(train_start)
		_check(touching and left and went > 100.0, "A vehicle touching the held train leaves the rails and the train goes on (side %d, touching %s, left %s, train %.0f px)" % [int(side), touching, left, went])
		_check(outside_clear and not entered, "A vehicle not touching the train never drives into it (side %d)" % int(side))
		# Alongside a standing train the distance wavers as the road runs on: a
		# vehicle touching it may graze along, not deeper. Beside a moving one it
		# gets no nearer; one apart from either stays out.
		var wagon: Node2D = train.cars[0]
		var along := Vector2.from_angle(wagon.global_rotation)
		var out := along.orthogonal()
		var yaw: float = wagon.global_rotation
		var beside: Vector2 = wagon.global_position + out * 20.0
		train._speed = 50.0
		_check(not traffic._crossing_body_clear(wagon.global_position + out * 19.8 + along * 4.0, yaw, train, car, beside, yaw), "A vehicle touching a moving train gets no nearer (side %d)" % int(side))
		train._speed = 0.0
		_check(traffic._crossing_body_clear(wagon.global_position + out * 19.8 + along * 4.0, yaw, train, car, beside, yaw) and not traffic._crossing_body_clear(wagon.global_position + out * 15.0, yaw, train, car, beside, yaw), "A vehicle touching a standing train grazes along it, never deep into it (side %d)" % int(side))
		_check(not traffic._crossing_body_clear(wagon.global_position + out * 23.5, yaw, train, car, wagon.global_position + out * 24.5, yaw), "A vehicle apart from a train cannot move into touching it (side %d)" % int(side))


## Vehicles already on a crossing clear the block and let the train pass: with a
## held train the car clears the block (forward or by retreating), with a
## child-stopped train it may wait until the train is released, and at a
## T-junction beside a crossing the bus leaves via its clear east exit both when
## drawing east and when drawing west.
func _standing_train_crossing_clears() -> void:
	# 1. Car inside the block with old_gap >= reach: with a held train it clears
	#    the block (forward or by retreating) and the train passes after release;
	#    with a child-stopped train it may wait, and both clear after release.
	for hold_train in [false, true]:
		await _fresh()
		var traffic = _world._traffic
		traffic.set_process(false)
		var train := _crossing_test_train(Vector2(600, 150), Vector2(600, 750))
		var roads: Array = [PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])]
		if hold_train: roads.append(PackedVector2Array([Vector2(200, 560), Vector2(1000, 560)]))
		_world._roads.replace(roads)
		var crossing: Dictionary = _world._roads.rail_crossings[0]
		var gate: Node2D = crossing.feature
		gate.set_process(false)
		gate.barrier = 1.0
		var port := float(crossing.roads[0].offset)
		var car := _junction_car(0, port - 42.0, 1, "car", 1)
		var holder: Node2D = null
		if hold_train:
			var downstream: Dictionary = _world._roads.rail_crossings[1]
			downstream.feature.set_process(false)
			holder = _junction_car(1, float(downstream.roads[0].offset), 1, "car", 2)
			holder.speed_scale = 0.0
			holder.stopped = true
		traffic.adopt_network()
		train.park_at(float(crossing.track_offset) - 55.0)
		if hold_train: train.set_stopped(false)
		car.stopped = false
		var started_on: bool = traffic.on_crossing(car)
		var spans: bool = traffic._train_spans(train, crossing)
		var held_at_zero: bool = not hold_train or is_zero_approx(traffic.train_crossing_limit(train))
		var dt := 1.0 / 60.0
		var body_clear := true
		var cleared_while_standing := false
		for frame in 12 * 60:
			train._process(dt)
			traffic.step(dt)
			body_clear = body_clear and traffic._crossing_body_clear(car.position, car.rotation, train, car)
			if not traffic.on_crossing(car):
				cleared_while_standing = true
				break
		if hold_train:
			holder.speed_scale = 1.0
			holder.stopped = false
		else:
			train.set_stopped(false)
		var train_passed := false
		var cleared_after_release: bool = not traffic.on_crossing(car)
		for frame in 20 * 60:
			train._process(dt)
			gate._process(dt)
			traffic.step(dt)
			body_clear = body_clear and traffic._crossing_body_clear(car.position, car.rotation, train, car)
			cleared_after_release = cleared_after_release or not traffic.on_crossing(car)
			if train._head > float(crossing.track_offset) + 120.0:
				train_passed = true
			if train_passed and cleared_after_release: break
		if hold_train:
			_check(started_on and spans and held_at_zero and cleared_while_standing and body_clear and train_passed, "Car inside crossing block clears (forward or retreating) before held train and train passes (on %s, spans %s, held0 %s, cleared %s, clear %s, passed %s, off %.1f)" % [started_on, spans, held_at_zero, cleared_while_standing, body_clear, train_passed, car.offset])
		else:
			_check(started_on and spans and body_clear and cleared_after_release and train_passed, "Car inside crossing block never touches child-stopped train and both clear after release (on %s, spans %s, clear %s, cleared_after %s, passed %s, off %.1f)" % [started_on, spans, body_clear, cleared_after_release, train_passed, car.offset])
	# 2. T-junction beside a crossing (shape of Town seed 202612231): bus on a
	#    short shallow-crossing stub leaves via its clear east exit both when
	#    it draws east and when it draws west (into the held locomotive, while
	#    the car blocks the east exit calmly).
	for draw_west in [false, true]:
		await _fresh()
		var traffic = _world._traffic
		traffic.set_process(false)
		var train := _crossing_test_train(Vector2(617, 250), Vector2(620, 850))
		_world._roads.replace([
			PackedVector2Array([Vector2(619, 601), Vector2(619, 691)]),
			PackedVector2Array([Vector2(200, 601), Vector2(1050, 601)]),
		])
		if _world._roads.rail_crossings.size() != 2:
			_check(false, "T-junction beside crossing fixture registers two crossings (got %d)" % _world._roads.rail_crossings.size())
			return
		var x0: Dictionary = _world._roads.rail_crossings[0]
		var x1: Dictionary = _world._roads.rail_crossings[1]
		if x0.track_offset > x1.track_offset:
			var tmp := x0
			x0 = x1
			x1 = tmp
		var network = _world._roads.network
		var node := -1
		var e_stub := -1
		var e_east := -1
		var e_west := -1
		for i in network.nodes.size():
			if network.nodes[i].ports.size() == 3: node = i
		for i in network.edges.size():
			var edge: Dictionary = network.edges[i]
			if edge.road == 0: e_stub = i
			elif edge.road == 1 and (edge.from == node or edge.to == node):
				var far: Vector2 = network.nodes[edge.to if edge.from == node else edge.from].position
				if far.x > 800.0: e_east = i
				else: e_west = i
		var bus := _junction_car(0, 40.0, -1, "bus", 1)
		var car := _junction_car(1, float(network.edges[e_east].start) + 40.0, -1, "car", 2)
		traffic.adopt_network()
		var trim_stub: float = traffic._trim(e_stub, node)
		var trim_east: float = traffic._trim(e_east, node)
		bus.progress = float(network.edges[e_stub].length) - trim_stub
		bus.pose()
		car.progress = float(network.edges[e_east].length) - trim_east
		car.pose()
		var west_key: int = e_west * 2 + (0 if network.edges[e_west].from == node else 1)
		if draw_west:
			for c in range(1, 50):
				bus.choice = c
				if traffic._plan(bus, node, trim_stub).get("exit", -1) == west_key: break
		bus.plan = traffic._plan(bus, node, trim_stub)
		bus.stopped = false
		car.stopped = false
		for gate in [x0.feature, x1.feature]: gate.set_process(false)
		train.park_at(float(x0.track_offset) - 45.0)
		train.set_stopped(false)
		var dt := 1.0 / 60.0
		var bus_on: bool = traffic.on_crossing(bus)
		var held_zero: bool = is_zero_approx(traffic.train_crossing_limit(train))
		var drawn_west: bool = bus.plan.get("exit", -1) == west_key
		var west_plan: Dictionary = traffic._plan(bus, node, trim_stub, -1, 1.0, {"edge": e_west, "direction": -1})
		var west_refused: bool = not traffic._maneuver_clear(bus, west_plan)
		var west_sample: Transform2D = Main.RoadCar.curve_from(west_plan.points).sample_baked_with_rotation(36.0)
		var west_obs_with_target: bool = traffic._crossing_obstacle(west_sample.origin, west_sample.get_rotation(), bus, bus.position, bus.rotation, west_plan.road) == train
		var west_obs_no_target: bool = traffic._crossing_obstacle(west_sample.origin, west_sample.get_rotation(), bus, bus.position, bus.rotation, -1) == null
		var body_clear := true
		var both_left := false
		var train_passed := false
		for frame in 60 * 60:
			train._process(dt)
			traffic.step(dt)
			body_clear = body_clear and traffic._crossing_body_clear(bus.position, bus.rotation, train, bus) and traffic._crossing_body_clear(car.position, car.rotation, train, car)
			both_left = both_left or (not traffic.on_crossing(bus) and not traffic.on_crossing(car))
			if both_left and train._head > float(x1.track_offset) + 120.0:
				train_passed = true
				break
		var draw_label := "west" if draw_west else "east"
		if not draw_west:
			_check(bus_on and held_zero and west_refused, "Turn planning refuses the west exit into the standing locomotive (bus_on %s, held0 %s, refused %s)" % [bus_on, held_zero, west_refused])
			_check(west_obs_with_target and west_obs_no_target, "West-exit sample flags the train only with target_road (with %s, without_null %s)" % [west_obs_with_target, west_obs_no_target])
		_check((not draw_west or drawn_west) and both_left and train_passed and body_clear, "Bus drawing %s takes the clear east exit, car clears and the held train drives on (drawn_west %s, left %s, passed %s, clear %s)" % [draw_label, drawn_west, both_left, train_passed, body_clear])


## Guards accompanying the standing-train crossing rule: a vehicle never touches
## a standing train across its lane, a vehicle before a closed gate waits, and a
## vehicle inside a block still refuses entering rails in front of a moving train.
func _standing_train_crossing_guards() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var train := _crossing_test_train(Vector2(600, 150), Vector2(600, 750))
	_world._roads.replace([
		PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)]),
		PackedVector2Array([Vector2(200, 560), Vector2(1000, 560)]),
	])
	var crossing: Dictionary = _world._roads.rail_crossings[0]
	var downstream: Dictionary = _world._roads.rail_crossings[1]
	var gate: Node2D = crossing.feature
	gate.set_process(false)
	gate.barrier = 1.0
	downstream.feature.set_process(false)
	var port := float(crossing.roads[0].offset)
	var blocker := _junction_car(1, float(downstream.roads[0].offset), 1, "car", 3)
	blocker.speed_scale = 0.0
	blocker.stopped = true
	var inside := _junction_car(0, port - 48.0, 1, "car", 1)
	var outside := _junction_car(0, port - 160.0, 1, "car", 2)
	traffic.adopt_network()
	# Park the locomotive right across road 0's eastbound lane (y = 463).
	train.park_at(float(crossing.track_offset) + 13.0)
	train.set_stopped(false)
	inside.stopped = false
	outside.stopped = false
	var start_clear: bool = traffic._crossing_body_clear(inside.position, inside.rotation, train, inside)
	var body_clear := start_clear
	var outside_stayed := true
	var dt := 1.0 / 60.0
	for frame in 10 * 60:
		train._process(dt)
		traffic.step(dt)
		body_clear = body_clear and traffic._crossing_body_clear(inside.position, inside.rotation, train, inside) and traffic._crossing_body_clear(outside.position, outside.rotation, train, outside)
		if traffic.on_crossing(outside) or outside.offset >= port - 60.0: outside_stayed = false
	_check(start_clear and body_clear, "A vehicle on a crossing never drives into a standing train across its lane")
	_check(outside_stayed, "A vehicle outside a closed crossing stays behind the gate (offset %.1f, port %.1f)" % [outside.offset, port])
	# Moving train spanning the crossing: old_gap >= reach still refuses entry.
	blocker.speed_scale = 1.0
	blocker.stopped = false
	inside.turn = {}
	inside.offset = port - 42.0
	traffic.bind_car(inside)
	inside.pose()
	train.park_at(float(crossing.track_offset) - 55.0)
	train.set_stopped(false)
	train._speed = 60.0
	var moving_on: bool = traffic.on_crossing(inside)
	var moving_spans: bool = traffic._train_spans(train, crossing)
	var moving_refused: bool = traffic._crossing_obstacle(Vector2(600.0 - 35.0, inside.position.y), inside.rotation, inside, inside.position, inside.rotation) == train
	_check(moving_on and moving_spans and moving_refused, "A vehicle inside the block still refuses entering rails in front of a moving train (on %s, spans %s, refused %s)" % [moving_on, moving_spans, moving_refused])
	# 1. A car inside crossing block A must still be refused entry into a separate
	#    crossing block B spanned by a standing train (even with body clear).
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_crossing_test_train(Vector2(500, 150), Vector2(500, 750)).park_at(80.0)
	var train_b := _crossing_test_train(Vector2(700, 150), Vector2(700, 750))
	_world._roads.replace([PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])])
	var x_a: Dictionary = _world._roads.rail_crossings[0]
	var x_b: Dictionary = _world._roads.rail_crossings[1]
	if x_a.position.x > x_b.position.x:
		var tmp := x_a
		x_a = x_b
		x_b = tmp
	var car_a := _junction_car(0, float(x_a.roads[0].offset), 1, "car", 1)
	traffic.adopt_network()
	train_b.park_at(float(x_b.track_offset) - 55.0)
	var in_a: bool = traffic._in_crossing_block(car_a, x_a)
	var in_b: bool = traffic._in_crossing_block(car_a, x_b)
	var sep_entry := Vector2(x_b.position.x - 30.0, car_a.position.y)
	var sep_body_ok: bool = traffic._crossing_body_clear(sep_entry, car_a.rotation, train_b, car_a, car_a.position, car_a.rotation)
	var sep_refused: bool = traffic._crossing_obstacle(sep_entry, car_a.rotation, car_a, car_a.position, car_a.rotation) == train_b
	_check(in_a and not in_b and sep_body_ok and sep_refused, "A car in block A is refused entry into separate block B spanned by a standing train (in_a %s, in_b %s, body_ok %s, refused %s)" % [in_a, in_b, sep_body_ok, sep_refused])
	# 2. Same-crossing queue: leader at the held train's body boundary and a
	#    follower behind it, both inside the same oblique crossing block. After
	#    the downstream holder is released, both vehicles and the train clear.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	var q_train := _crossing_test_train(Vector2(600, 100), Vector2(600, 1050))
	_world._roads.replace([
		PackedVector2Array([Vector2(490, 740), Vector2(710, 160)]),
		PackedVector2Array([Vector2(200, 820), Vector2(1000, 820)]),
	])
	var qx: Dictionary = _world._roads.rail_crossings[0]
	var qdown: Dictionary = _world._roads.rail_crossings[1]
	if qx.track_offset > qdown.track_offset:
		var tmp := qx
		qx = qdown
		qdown = tmp
	qx.feature.set_process(false)
	qx.feature.barrier = 1.0
	qdown.feature.set_process(false)
	var qport := float(qx.roads[0].offset)
	var qholder := _junction_car(1, float(qdown.roads[0].offset), 1, "car", 3)
	qholder.speed_scale = 0.0
	qholder.stopped = true
	var qleader := _junction_car(0, qport - 10.0, 1, "car", 1)
	var qfollower := _junction_car(0, qport - 60.0, 1, "car", 2)
	traffic.adopt_network()
	q_train.park_at(float(qx.track_offset) + 18.0)
	q_train.set_stopped(false)
	var qoff := qport - 10.0
	while qoff > qport - 120.0:
		qleader.offset = qoff
		traffic.bind_car(qleader)
		qleader.pose()
		if traffic._crossing_body_clear(qleader.position, qleader.rotation, q_train, qleader): break
		qoff -= 1.0
	qfollower.offset = qoff - 40.0
	traffic.bind_car(qfollower)
	qfollower.pose()
	qleader.stopped = false
	qfollower.stopped = false
	var q_in_block: bool = traffic._in_crossing_block(qleader, qx) and traffic._in_crossing_block(qfollower, qx)
	var q_follow_ok: bool = traffic._leader(qfollower).get("car") == qleader
	var q_held0: bool = is_zero_approx(traffic.train_crossing_limit(q_train))
	var q_clear := true
	dt = 1.0 / 60.0
	for frame in 10 * 60:
		q_train._process(dt)
		qx.feature._process(dt)
		qdown.feature._process(dt)
		traffic.step(dt)
		q_clear = q_clear and traffic._crossing_body_clear(qleader.position, qleader.rotation, q_train, qleader) and traffic._crossing_body_clear(qfollower.position, qfollower.rotation, q_train, qfollower)
	qholder.speed_scale = 1.0
	qholder.stopped = false
	var q_done := false
	for frame in 40 * 60:
		q_train._process(dt)
		qx.feature._process(dt)
		qdown.feature._process(dt)
		traffic.step(dt)
		if not traffic.on_crossing(qleader) and not traffic.on_crossing(qfollower) and qleader.offset > qport and qfollower.offset > qport and q_train._head > float(qdown.track_offset) + 120.0:
			q_done = true
			break
	_check(q_in_block and q_follow_ok and q_held0 and q_clear and q_done, "Same-crossing queue at held train body clears after downstream release (in_block %s, follow %s, held0 %s, clear %s, done %s, l=%.0f, f=%.0f, port=%.0f, th=%.0f, down=%.0f)" % [q_in_block, q_follow_ok, q_held0, q_clear, q_done, qleader.offset, qfollower.offset, qport, q_train._head, float(qdown.track_offset)])


## Live-play watch excuses a vehicle whose next forward step is physically
## refused solely by a child-stopped train's body, never a held/station/end
## train, a car with another obstacle, or a car at a junction stop line.
func _stopped_train_body_excuse() -> void:
	for mode in ["child", "held", "station", "end_wait", "car_also"]:
		await _fresh()
		var traffic = _world._traffic
		traffic.set_process(false)
		var train := _crossing_test_train(Vector2(600, 150), Vector2(600, 750))
		var roads: Array = [PackedVector2Array([Vector2(200, 450), Vector2(1000, 450)])]
		if mode == "held": roads.append(PackedVector2Array([Vector2(200, 560), Vector2(1000, 560)]))
		_world._roads.replace(roads)
		var crossing: Dictionary = _world._roads.rail_crossings[0]
		crossing.feature.set_process(false)
		var port := float(crossing.roads[0].offset)
		var car := _junction_car(0, port - 30.0, 1, "car", 1)
		if mode == "held":
			var downstream: Dictionary = _world._roads.rail_crossings[1]
			downstream.feature.set_process(false)
			var blocker := _junction_car(1, float(downstream.roads[0].offset), 1, "car", 2)
			blocker.speed_scale = 0.0
			blocker.stopped = true
		var extra: Node2D = null
		if mode == "car_also":
			extra = _junction_car(0, port + 4.0, 1, "car", 3)
			extra.stopped = true
		traffic.adopt_network()
		# Place the car just outside the train's body (train_gap = 24.0 px: 32 - 8)
		# so its next forward step hits the locomotive body directly.
		train.park_at(float(crossing.track_offset) + 13.0)
		var dummy_station := Node2D.new()
		if mode == "held": train.set_stopped(false)
		elif mode == "station": train._waiting_station = dummy_station
		elif mode == "end_wait": train._end_waiting = true
		car.offset = port - 32.0
		traffic.bind_car(car)
		car.pose()
		car.stopped = false
		car.wait_seconds = 5.0
		var watch := Watch.new()
		var excused: bool = watch._blocked_by_stopped_train(_world, car)
		if mode == "child":
			var codes := _watched_traffic(watch, 45.0)
			_check(excused and codes.is_empty(), "A car blocked solely by a child-stopped train body is excused (excused %s, codes %s)" % [excused, codes.keys()])
		else:
			_check(not excused, "Watch does not excuse train mode '%s'" % mode)
		dummy_station.free()
	# A car at a junction stop line (even with one exit hitting a child-stopped
	# train) is not excused because another exit may be clear.
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var train := _crossing_test_train(Vector2(617, 250), Vector2(620, 850))
	_world._roads.replace([
		PackedVector2Array([Vector2(619, 601), Vector2(619, 691)]),
		PackedVector2Array([Vector2(200, 601), Vector2(1050, 601)]),
	])
	var x0: Dictionary = _world._roads.rail_crossings[0]
	var x1: Dictionary = _world._roads.rail_crossings[1]
	if x0.track_offset > x1.track_offset: x0 = x1
	var network = _world._roads.network
	var node := -1
	var e_stub := -1
	for i in network.nodes.size():
		if network.nodes[i].ports.size() == 3: node = i
	for i in network.edges.size():
		if network.edges[i].road == 0: e_stub = i
	var bus := _junction_car(0, 40.0, -1, "bus", 1)
	traffic.adopt_network()
	bus.progress = float(network.edges[e_stub].length) - traffic._trim(e_stub, node)
	bus.pose()
	bus.stopped = false
	bus.wait_seconds = 5.0
	for gate in [x0.feature, x1.feature]: gate.set_process(false)
	train.park_at(float(x0.track_offset) - 45.0)
	var watch := Watch.new()
	_check(not watch._blocked_by_stopped_train(_world, bus), "Watch does not excuse a bus at a junction stop line beside a child-stopped train")


## Only the child's stop excuses the cars a standing train holds. The game stops trains itself at a
## station, at the end of a track and at an engine shed. The train drives to each of those stops here,
## so that it stands over the crossing, and both excuses of the watch are asked: the closed gate (a car
## before the crossing) and the body of the train (a car right in front of it). The same train at the
## same place is excused as soon as only the child's stop is left. A train inside a shed cannot reach
## a crossing, so that mode marks the train in front of the shed as being in it.
func _child_stopped_train_identity() -> void:
	for mode in ["child", "station", "timed_station", "end_wait", "shed_door", "shed"]:
		await _fresh()
		var traffic = _world._traffic
		traffic.set_process(false)
		_stroke([Vector2(200, 300), Vector2(900, 300)])
		var x := 850.0 if mode == "end_wait" else 715.0
		_world._roads.replace([PackedVector2Array([Vector2(x, 60), Vector2(x, 640)])])
		var depot: Node2D = null
		if mode in ["shed_door", "shed"]:
			_tool(Action.DEPOT)
			_stroke([Vector2(880, 330)])
			depot = _world._depots[0] if not _world._depots.is_empty() else null
			_check(depot != null, "Shed stands at the track end beyond the crossing (%s)" % mode)
			if depot == null: continue
		if mode in ["station", "timed_station"]:
			_tool(Action.SMALL_STATION)
			_world._begin_station_placement(Vector2(570, 260))
			_world._finish_station_placement()
			_check(_world._station != null, "Station stands beside the crossing (%s)" % mode)
			if _world._station == null: continue
			_world._station.automatic_departure = mode == "timed_station"
		# Long enough to reach the road from a platform that stands clear of it.
		var train := _test_train_on(_world._tracks[0], 9)
		_world._refresh_station_stops()
		train.auto_drive = mode == "end_wait"
		var gate: Node2D = _world._roads.rail_crossings[0].feature
		gate.set_process(false)
		train.set_stopped(false)
		for frame in 30 * 60:
			train._process(1.0 / 60.0)
			if mode == "child" and train.cars[0].global_position.x > x + 20.0: train.set_stopped(true)
			if train.stopped: break
		if mode == "shed": train.garage = depot
		var reason: bool = {"child": true, "station": train._waiting_station != null and train._departure_remaining < 0.0, "timed_station": train._waiting_station != null and train._departure_remaining > 0.0, "end_wait": train._end_waiting, "shed_door": train.garage == null and depot != null, "shed": train.garage != null}[mode]
		_check(train.stopped and reason and traffic._train_spans(train, _world._roads.rail_crossings[0]), "Train stands over the crossing for the reason '%s' (x %.0f)" % [mode, train.cars[0].global_position.x])
		traffic.adopt_network()
		gate._process(0.0)
		var queued := _junction_car(0, traffic.blocks()[0].start, 1, "car", 1)
		var close := _junction_car(0, 0.0, 1, "car", 2)
		# The last place in front of the train where the car's body is still clear.
		var free := func(offset: float) -> bool:
			close.offset = offset
			traffic.bind_car(close)
			close.pose()
			return traffic._crossing_body_clear(close.position, close.rotation, train, close)
		var last: float = _world._roads.rail_crossings[0].roads[0].offset
		while last > 60.0 and not free.call(last): last -= 1.0
		while free.call(last + Watch.STEP_PROBE * 0.5): last += Watch.STEP_PROBE * 0.5
		var excuses := func() -> Array:
			var watch := Watch.new()
			# One car at a time: each must be refused by the train alone.
			var answers := [watch._is_child_stopped_train(train)]
			for car in [queued, close]:
				_world._cars.assign([car])
				car.offset = traffic.blocks()[0].start if car == queued else last
				traffic.bind_car(car)
				car.pose()
				car.stopped = false
				car.waiting = true
				car.wait_seconds = Watch.DEADLOCK_LIMIT + 1.0
				answers.append(watch._occupied_automatic_gate(_world, car) == gate if car == queued else watch._blocked_by_stopped_train(_world, car))
			_world._cars.assign([queued, close])
			return answers
		var asked: Array = excuses.call()
		if mode == "child":
			_check(asked == [true, true, true], "A train stopped by the child is excused, at the gate and by its body (%s)" % [asked])
			continue
		_check(asked == [false, false, false], "A train standing for the reason '%s' is not excused as stopped by the child (%s)" % [mode, asked])
		train.garage = null
		_world._depots.clear()
		train.set_stopped(true)
		asked = excuses.call()
		_check(asked == [true, true, true], "The train of '%s' is excused at the same place once only the child's stop is left (%s)" % [mode, asked])


## A car on a STOP road stands short of its line, held there by the body of a
## bus that owns the junction. Its STOP cannot count, so it does not wait for a
## rule: the two must not lock.
func _stop_held_short_by_a_vehicle() -> void:
	for angle in [-100.0, -110.0]:
		await _fresh()
		var traffic = _world._traffic
		traffic.set_process(false)
		var junction := Vector2(640, 500)
		var side := junction + Vector2.LEFT.rotated(deg_to_rad(angle)) * 300.0
		_world._roads.replace([PackedVector2Array([Vector2(200, 500), Vector2(1000, 500)]), PackedVector2Array([junction, side])])
		traffic.adopt_network()
		var network = _world._roads.network
		var node := -1
		for i in network.nodes.size():
			if network.nodes[i].position.distance_to(junction) < 0.5: node = i
		_world._roads.apply_sign(node, "stop")
		var trim := [0.0, 0.0]
		for i in network.edges.size():
			var edge: Dictionary = network.edges[i]
			if edge.to == node or edge.from == node: trim[edge.road] = traffic._trim(i, node)
		# The bus stands 28 px over its line, the car 1.5 px short of its own.
		var bus := _junction_car(0, 440.0 - trim[0] + 28.0, 1, "bus", 2)
		var car := _junction_car(1, trim[1] + 1.5, -1, "car", 1)
		car.stopped = false
		bus.stopped = false
		traffic.adopt_network()
		var drive := _drive_pair(car, bus, 15.0)
		_check(drive.moved[0] > 80.0 and drive.moved[1] > 80.0, "A car held short of its STOP line by the bus that owns the junction does not lock with it (arm %.0f, moved %.0f and %.0f px)" % [angle, drive.moved[0], drive.moved[1]])


func _multi_vehicle_junction_stall() -> void:
	for stopped_waiter in [false, true]:
		await _fresh()
		var traffic = _world._traffic
		traffic.set_process(false)
		var center := Vector2(640, 380)
		var roads: Array = []
		for axis in [Vector2.LEFT, Vector2.LEFT.rotated(deg_to_rad(70.0)), Vector2.RIGHT, Vector2.LEFT.rotated(deg_to_rad(-70.0))]:
			roads.append(PackedVector2Array([center + axis * 240.0, center]))
		_world._roads.replace(roads)
		var owner := _junction_car(0, 200, 1, "bus", 7)
		var first := _junction_car(1, 200, 1, "bus", 11)
		var second := _junction_car(3, 200, 1, "bus", 13)
		var vehicles: Array[Node2D] = [owner, first, second]
		traffic.adopt_network()
		var node: int = _world._roads.network.edges[owner.edge].to
		# A restored junction can already have a vehicle past its stop line.
		for vehicle in vehicles:
			vehicle.offset = 240.0 - traffic._trim(vehicle.edge, node) + (0.0 if vehicle == first else 8.0)
			traffic.bind_car(vehicle)
			vehicle.pose()
			vehicle.stopped = false
		var trim: float = float(_world._roads.network.edges[owner.edge].length) - owner.progress
		owner.plan = traffic._plan(owner, node, trim, 2)
		traffic._owners[node] = owner
		var start: Vector2 = owner.position
		var first_start: Vector2 = first.position
		var second_start: Vector2 = second.position
		first.stopped = stopped_waiter
		_check(not traffic._maneuver_clear(owner, owner.plan) and traffic._blocks_plan(owner, first) and traffic._blocks_plan(owner, second), "Two buses obstruct the reserved turn")
		var owner_impatient := false
		var min_first_gap: float = traffic._car_gap(owner.position, owner.rotation, first, owner)
		var original_exit: int = owner.plan.get("exit", -1)
		var separated := false
		for frame in 12 * 60:
			traffic.step(1.0 / 60.0)
			owner_impatient = owner_impatient or owner.impatient
			min_first_gap = minf(min_first_gap, traffic._car_gap(owner.position, owner.rotation, first, owner))
			if not stopped_waiter and owner.position.distance_to(start) > 85.0 and first.position.distance_to(first_start) > 25.0 and second.position.distance_to(second_start) > 25.0 and not owner.impatient and not first.impatient and not second.impatient:
				separated = true
				break
		if stopped_waiter:
			_check(first.position.is_equal_approx(first_start) and min_first_gap >= traffic.TURN_GAP and (not owner_impatient or (owner.plan.get("exit", -1) != original_exit and not owner.impatient)), "A bus stopped by the player is never moved or entered; owner may take another exit around it (min gap %.1f, imp_end %s)" % [min_first_gap, owner.impatient])
		else:
			_check(owner_impatient, "Owner blocked by several vehicles becomes impatient and leaves")
			_check(separated, "The owner and both waiters clear the multi-vehicle stall cleanly")


func _turn_beside_crossing_queue() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	_crossing_test_train(Vector2(545, 100), Vector2(545, 690)).park_at(80.0)
	_world._roads.replace([
		PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)]),
		PackedVector2Array([Vector2(505, 400), Vector2(505, 680)]),
	])
	var block: Dictionary = traffic.blocks()[0]
	var queue := _junction_car(0, block.end, 1, "bus")
	var turning := _junction_car(0, 240.0, 1)
	traffic.adopt_network()
	queue.stopped = true
	turning.stopped = false
	var network = _world._roads.network
	var edge: Dictionary = network.edges[turning.edge]
	var node: int = edge.to
	var trim: float = traffic._trim(turning.edge, node)
	turning.offset = edge.end - trim
	traffic.bind_car(turning)
	turning.pose()
	var side_road: Dictionary = network.nodes[node].ports.filter(func(port): return network.edges[port.edge].road == 1)[0]
	turning.plan = traffic._plan(turning, node, trim, -1, 1.0, side_road)
	traffic._owners[node] = turning
	var gate: Node2D = block.crossings[0].feature
	gate.set_process(false)
	gate.barrier = 1.0
	_check(traffic._turn_blocked(turning), "The side-road turn respects the closed crossing")
	gate.barrier = 0.0
	_check(not traffic._block_exit_clear(block, 1, turning) and traffic._maneuver_clear(turning, turning.plan), "The incoming road's exit is queued and the turn onto the side road is clear")
	for frame in 2 * 60: traffic.step(1.0 / 60.0)
	_check(turning.road == 1 and queue.stopped and traffic.patience_count == 0, "The vehicle can turn away from the queued crossing and keeps normal spacing")


func _crossing_pair_closure() -> void:
	for close_before_pair in [true, false]:
		await _fresh()
		var traffic = _world._traffic
		traffic.set_process(false)
		var train := _crossing_test_train(Vector2(500, 200), Vector2(500, 750))
		_world._roads.replace([
			PackedVector2Array([Vector2(553, 597), Vector2(556, 598), Vector2(550, 598), Vector2(204, 597)]),
			PackedVector2Array([Vector2(556, 598), Vector2(556, 579), Vector2(553, 597), Vector2(550, 598)]),
		])
		var bus := _junction_car(1, 26.4, 1, "bus", 7)
		var car := _junction_car(0, 49.4, -1, "car", 17)
		traffic.adopt_network()
		_check(_world._roads.rail_crossings.size() == 1, "The fold fixture has one crossing")
		if _world._roads.rail_crossings.size() != 1: return
		var crossing: Dictionary = _world._roads.rail_crossings[0]
		var gate: Node2D = crossing.feature
		gate.set_process(false)
		train.park_at(float(crossing.track_offset) - 200.01)
		var vehicles: Array[Node2D] = [bus, car]
		for vehicle in vehicles: vehicle.stopped = false
		var armed := false
		var closed_with_car := false
		var outsider_entry := false
		var body_clear := true
		var was_on_rails: bool = traffic._occupies(car, crossing)
		var cleared := false
		var passed := false
		var separated := false
		var moved := [0.0, 0.0]
		var dt := 1.0 / 60.0
		for frame in 30 * 60:
			if not armed and ((close_before_pair and car.wait_seconds >= 1.5) or (not close_before_pair and (car.impatient or bus.impatient))):
				armed = true
				train.set_stopped(false)
			train._process(dt)
			for vehicle in vehicles:
				body_clear = body_clear and traffic._crossing_body_clear(vehicle.position, vehicle.rotation, train, vehicle)
			gate._process(dt)
			var closed: bool = traffic._closed(crossing)
			closed_with_car = closed_with_car or (closed and traffic._occupies(car, crossing))
			var bus_was_out: bool = not traffic._occupies(bus, crossing)
			var positions := [bus.position, car.position]
			traffic.step(dt)
			for i in vehicles.size(): moved[i] += vehicles[i].position.distance_to(positions[i])
			if closed and bus_was_out and traffic._occupies(bus, crossing): outsider_entry = true
			cleared = cleared or (closed_with_car and not traffic._occupies(car, crossing))
			passed = cleared and train._head > float(crossing.track_offset) + 72.0
			separated = traffic._car_gap(car.position, car.rotation, bus, car) >= traffic.GAP and not car.impatient and not bus.impatient
			if passed and moved[0] > 45.0 and moved[1] > 45.0 and separated: break
		var phase := "before" if close_before_pair else "after"
		_check(was_on_rails and armed and closed_with_car, "Crossing closes %s impatience with one car already on the rails" % phase)
		_check(not outsider_entry and body_clear, "Closing %s impatience keeps the outsider out and train bodies clear (entry %s, clearance %s)" % [phase, outsider_entry, body_clear])
		_check(cleared and passed and moved[0] > 45.0 and moved[1] > 45.0 and separated, "Both vehicles get moving, separate and the train passes when the crossing closes %s impatience" % phase)


func _train_hold_between_crossings() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var train := _crossing_test_train(Vector2(200, 400), Vector2(1100, 400))
	_world._roads.replace([
		PackedVector2Array([Vector2(600, 150), Vector2(600, 850)]),
		PackedVector2Array([Vector2(750, 150), Vector2(750, 850)]),
	])
	var upstream: Dictionary = _world._roads.rail_crossings[0]
	var downstream: Dictionary = _world._roads.rail_crossings[1]
	var car := _junction_car(1, float(downstream.roads[0].offset), 1)
	car.stopped = true
	traffic.adopt_network()
	for gate in [upstream.feature, downstream.feature]: gate.set_process(false)
	train.park_at(float(upstream.track_offset) - 180.0)
	train.set_stopped(false)
	var dt := 1.0 / 60.0
	for frame in 10 * 60:
		train._process(dt)
		upstream.feature._process(dt)
		downstream.feature._process(dt)
	_check(is_zero_approx(traffic.train_crossing_limit(train)) and traffic._occupies(car, downstream), "The downstream crossing holds the train while a road vehicle occupies the rails")
	_check(not traffic._train_spans(train, upstream) and not traffic._closed(upstream), "The waiting train leaves the upstream crossing open")
	# A stale held-before list must not survive a setter: one traffic step could otherwise read
	# the upstream gate open (or closed) from the train's previous position and direction.
	var held_feature: Node2D = upstream.feature
	train._held_before_road_crossings = [held_feature]
	train.set_stopped(true)
	var setters_clear: bool = train._held_before_road_crossings.is_empty()
	train._held_before_road_crossings = [held_feature]
	train.set_stopped(false)
	setters_clear = setters_clear and train._held_before_road_crossings.is_empty()
	train._held_before_road_crossings = [held_feature]
	train.turn_around()
	setters_clear = setters_clear and train._held_before_road_crossings.is_empty()
	train._held_before_road_crossings = [held_feature]
	train.park_at(float(upstream.track_offset) - 180.0)
	setters_clear = setters_clear and train._held_before_road_crossings.is_empty()
	var held_motion: Dictionary = train.capture_motion()
	train._held_before_road_crossings = [held_feature]
	train.restore_motion(held_motion)
	setters_clear = setters_clear and train._held_before_road_crossings.is_empty()
	train._held_before_road_crossings = [held_feature]
	train.rebind_track(train.track, train._head, false)
	setters_clear = setters_clear and train._held_before_road_crossings.is_empty()
	_check(setters_clear, "set_stopped, turn_around, park_at, restore_motion and rebind_track clear the held-before list")


## Finding 2: two shallow (~27 degree) crossings 170 px apart on one track. A car stopped on
## the downstream rails holds the train; the train must stand clear of the opened upstream
## crossing corridor (not merely 72.5 px before it along the track, which at this angle puts
## the locomotive body in the car's path), the car drives over the upstream crossing while the
## train is held, and after the hold is released the train passes both crossings. The frame
## order is the game's: traffic, then train, then gates.
func _train_hold_shallow_upstream() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var train := _crossing_test_train(Vector2(200, 800), Vector2(1000, 0))
	var track_dir := Vector2(1, -1).normalized()
	var road_vec := Vector2(450, -150)
	var up_at: Vector2 = Vector2(200, 800) + track_dir * 400.0
	var down_at: Vector2 = Vector2(200, 800) + track_dir * 570.0
	_world._roads.replace([
		PackedVector2Array([up_at - road_vec, up_at + road_vec]),
		PackedVector2Array([down_at - road_vec, down_at + road_vec]),
	])
	var upstream: Dictionary = {}
	var downstream: Dictionary = {}
	for crossing in _world._roads.rail_crossings:
		if absf(float(crossing.track_offset) - 400.0) < 1.0: upstream = crossing
		elif absf(float(crossing.track_offset) - 570.0) < 1.0: downstream = crossing
	_check(not upstream.is_empty() and not downstream.is_empty(), "Shallow fixture registers both crossings")
	if upstream.is_empty() or downstream.is_empty(): return
	var down_port := float(downstream.roads[0].offset)
	var up_port := float(upstream.roads[0].offset)
	var holder := _junction_car(int(downstream.roads[0].road), down_port, 1)
	holder.speed_scale = 0.0
	var crosser := _junction_car(int(upstream.roads[0].road), up_port - 400.0, 1)
	crosser.speed_scale = 0.0
	traffic.adopt_network()
	crosser.stopped = false
	crosser.speed_scale = 0.0
	for gate in [upstream.feature, downstream.feature]: gate.set_process(false)
	train.park_at(float(upstream.track_offset) - 180.0)
	train.set_stopped(false)
	var dt := 1.0 / 60.0
	var body_clear := true
	var held_min_dist := INF
	var crossed_while_held := false
	var saw_upstream_open := false
	var crossed := false
	# Phase A: with the crosser waiting outside the upstream block, the train
	# comes to its downstream hold and stands before the opened upstream gate.
	for frame in 20 * 60:
		traffic.step(dt)
		train._process(dt)
		upstream.feature._process(dt)
		downstream.feature._process(dt)
		if train._speed < 0.05 and train._head < float(upstream.track_offset):
			held_min_dist = minf(held_min_dist, float(upstream.track_offset) - train._head)
		if train._speed < 0.05 and train._head < float(upstream.track_offset) and not traffic._closed(upstream): saw_upstream_open = true
		if saw_upstream_open and frame > 120: break
	# Phase B: the crosser, already admitted inside the block, drives over the
	# rails beside the held train under the game's step order.
	crosser.offset = up_port - 30.0
	traffic.bind_car(crosser)
	crosser.pose()
	crosser.speed_scale = 1.0
	for frame in 45 * 60:
		traffic.step(dt)
		train._process(dt)
		upstream.feature._process(dt)
		downstream.feature._process(dt)
		body_clear = body_clear and traffic._crossing_body_clear(crosser.position, crosser.rotation, train, crosser)
		if not crossed and crosser.offset > up_port + 80.0:
			crossed = true
			crossed_while_held = train._head < float(upstream.track_offset)
			break
	_check(crossed and crossed_while_held, "Car drives over the opened upstream crossing while the train is held before it (crossed %s, held %s)" % [str(crossed), str(crossed_while_held)])
	_check(body_clear, "The crossing car never comes within body clearance of the held train at the shallow angle")
	_check(is_finite(held_min_dist) and held_min_dist >= 110.0, "Held train stands clear of the shallow upstream corridor (closest %.0f px along the track)" % held_min_dist)
	_check(saw_upstream_open, "The upstream gate is open while the train stands clear before it")
	holder.speed_scale = 1.0
	var passed := false
	for frame in 40 * 60:
		traffic.step(dt)
		train._process(dt)
		upstream.feature._process(dt)
		downstream.feature._process(dt)
		body_clear = body_clear and traffic._crossing_body_clear(holder.position, holder.rotation, train, holder)
		if train._head > float(downstream.track_offset) + 150.0:
			passed = true
			break
	_check(passed and body_clear, "After the downstream hold is released the train passes both crossings clear of the cars (passed %s)" % str(passed))


## Lead re-review of finding 2: a train the child parked, or one waiting at a station, 90 px
## from a shallow (~27 degree) crossing keeps the plain 72 px gate window - the gate stays
## open and cars pass, exactly as on main. Only a moving or road-held train uses the wider
## angle clearance; in that band (72 px to clearance) a car already on the crossing can
## still leave, a car outside cannot enter, and parking the train reopens the way.
func _parked_train_shallow_crossing() -> void:
	var track_dir := Vector2(1, -1).normalized()
	var road_vec := Vector2(450, -150)
	var cross_at: Vector2 = Vector2(200, 800) + track_dir * 400.0
	var dt := 1.0 / 60.0
	# Parked by the child 90 px before the crossing.
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var train := _crossing_test_train(Vector2(200, 800), Vector2(1000, 0))
	_world._roads.replace([PackedVector2Array([cross_at - road_vec, cross_at + road_vec])])
	var crossing: Dictionary = _world._roads.rail_crossings[0]
	var port := float(crossing.roads[0].offset)
	var car := _junction_car(int(crossing.roads[0].road), port - 200.0, 1)
	traffic.adopt_network()
	car.stopped = false
	crossing.feature.set_process(false)
	train.park_at(float(crossing.track_offset) - 90.0)
	var parked_open := false
	var parked_crossed := false
	for frame in 20 * 60:
		traffic.step(dt)
		train._process(dt)
		crossing.feature._process(dt)
		parked_open = parked_open or not traffic._closed(crossing)
		if car.offset > port + 80.0:
			parked_crossed = true
			break
	_check(train.is_stopped() and absf(float(crossing.track_offset) - train._head - 90.0) < 1.0 and parked_open and parked_crossed, "A child-parked train 90 px from a shallow crossing leaves the gate open and the car passes (open %s, crossed %s)" % [str(parked_open), str(parked_crossed)])
	# Waiting at a station whose stop point is 90 px before the crossing.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([cross_at - road_vec, cross_at + road_vec])])
	_tool(Action.TRACK)
	_stroke([Vector2(200, 800), Vector2(1000, 0)])
	if _world._tracks.is_empty() or _world._roads.rail_crossings.is_empty():
		_check(false, "Station fixture places a train track over the shallow road")
		return
	var station = Main.Station.new()
	_world.add_child(station)
	station.snap_to(_world._tracks[0], 310.0, false)
	_world._stations.append(station)
	_tool(Action.TRAIN)
	_stroke([Vector2(200, 800) + track_dir * 100.0])
	if _world._trains.is_empty():
		_check(false, "Station fixture places a train on the shallow track")
		return
	train = _world._trains[0]
	train.set_process(false)
	_world._refresh_train_stations(train)
	# The stop point shifts by half the formation span; re-dock so the train
	# itself stops 90 px before the crossing.
	var stop_now: float = station.stop_offset_for(train)
	if stop_now >= 0.0:
		station.snap_to(_world._tracks[0], 310.0 - (stop_now - 310.0), false)
		_world._refresh_train_stations(train)
	_world.request_train_auto(train.cars[0].get_instance_id())
	_advance_to_stop(train)
	crossing = _world._roads.rail_crossings[0]
	port = float(crossing.roads[0].offset)
	var station_at_90: bool = train._waiting_station == station and absf(float(crossing.track_offset) - train._head - 90.0) < 2.0
	train.auto_drive = false
	car = _junction_car(int(crossing.roads[0].road), port - 200.0, 1)
	traffic.adopt_network()
	car.stopped = false
	crossing.feature.set_process(false)
	var station_open := false
	var station_crossed := false
	for frame in 20 * 60:
		traffic.step(dt)
		train._process(dt)
		crossing.feature._process(dt)
		station_open = station_open or not traffic._closed(crossing)
		if car.offset > port + 80.0:
			station_crossed = true
			break
	_check(station_at_90 and train._waiting_station == station and station_open and station_crossed, "A station-waiting train 90 px from a shallow crossing leaves the gate open and the car passes (at90 %s, head %.0f, waiting %s, open %s, crossed %s)" % [str(station_at_90), train._head, str(train._waiting_station == station), str(station_open), str(station_crossed)])
	# Held (not stopped) in the band: a car already inside leaves, a car outside waits.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	train = _crossing_test_train(Vector2(200, 800), Vector2(1000, 0))
	_world._roads.replace([PackedVector2Array([cross_at - road_vec, cross_at + road_vec])])
	crossing = _world._roads.rail_crossings[0]
	port = float(crossing.roads[0].offset)
	crossing.feature.set_process(false)
	train.park_at(float(crossing.track_offset) - 90.0)
	train.set_stopped(false)
	var band_car := _junction_car(int(crossing.roads[0].road), port - 30.0, 1)
	traffic.adopt_network()
	band_car.stopped = false
	var band_left := false
	for frame in 10 * 60:
		traffic.step(dt)
		crossing.feature._process(dt)
		if band_car.offset > port + 80.0:
			band_left = true
			break
	band_car.offset = port - 200.0
	traffic.bind_car(band_car)
	band_car.pose()
	band_car.speed = 0.0
	for frame in 6 * 60:
		traffic.step(dt)
		crossing.feature._process(dt)
	var band_outside_waits: bool = band_car.offset < port - 80.0 and not traffic._occupies(band_car, crossing)
	train.set_stopped(true)
	var band_after_park := false
	for frame in 15 * 60:
		traffic.step(dt)
		crossing.feature._process(dt)
		if band_car.offset > port + 80.0:
			band_after_park = true
			break
	_check(band_left and band_outside_waits and band_after_park, "In the 72-to-clearance band a held train lets the inside car leave and keeps the outside car out, until parking it reopens the crossing (left %s, outside waits %s, after park %s)" % [str(band_left), str(band_outside_waits), str(band_after_park)])


## P2-2: a 10-degree crossing on a ~615 px loop with three wagons. The uncapped
## angle clearance (~266 px) would keep some wagon centre within range on the
## whole loop and the gate would never open; the gate window capped at 150 px
## leaves an open arc during every lap.
func _flat_loop_gate() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var loop_track := Main.Track.new()
	for i in 25:
		var theta := -PI / 2.0 + float(i) * TAU / 24.0
		loop_track.add_point(Vector2(600.0 + 110.0 * cos(theta), 400.0 + 85.0 * sin(theta)))
	loop_track.finalize()
	_world._track_layer.add_child(loop_track)
	_world._tracks.append(loop_track)
	_world._network.refresh()
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(loop_track, Color.RED, 3)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	var road_dir := Vector2(cos(deg_to_rad(10.0)), sin(deg_to_rad(10.0)))
	var top := Vector2(600, 315)
	_world._roads.replace([PackedVector2Array([top - road_dir * 300.0, top + road_dir * 300.0])])
	traffic.adopt_network()
	if _world._roads.rail_crossings.is_empty():
		_check(false, "Flat loop fixture registers its crossing")
		return
	var crossing: Dictionary = _world._roads.rail_crossings[0]
	crossing.feature.set_process(false)
	train.park_at(200.0)
	train.set_stopped(false)
	var dt := 1.0 / 60.0
	var laps := 0
	var prev_head := train._head
	var saw_closed := false
	var saw_open := false
	for frame in 30 * 60:
		train._process(dt)
		crossing.feature._process(dt)
		if prev_head > train._head + 300.0: laps += 1
		prev_head = train._head
		if traffic._closed(crossing): saw_closed = true
		elif laps >= 1:
			saw_open = true
			break
	_check(loop_track.closed and loop_track.length() < 721.0 and saw_closed and saw_open, "On a short loop at a 10-degree crossing the gate shut for the train opens again during the lap (closed loop %s, length %.0f, shut %s, open %s, laps %d)" % [str(loop_track.closed), loop_track.length(), str(saw_closed), str(saw_open), laps])


## P2-3: a train held 90 px before a shallow crossing by a car inside the block
## must not refuse that car's maneuver samples through `_crossing_obstacle`
## (the plain 72 px span check): the car turns/drives away and the train departs.
func _departing_train_turn() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var train := _crossing_test_train(Vector2(200, 800), Vector2(1000, 0))
	var track_dir := Vector2(1, -1).normalized()
	var road_vec := Vector2(450, -150)
	var cross_at: Vector2 = Vector2(200, 800) + track_dir * 400.0
	_world._roads.replace([PackedVector2Array([cross_at - road_vec, cross_at + road_vec])])
	var crossing: Dictionary = _world._roads.rail_crossings[0]
	var port := float(crossing.roads[0].offset)
	var car := _junction_car(int(crossing.roads[0].road), port - 120.0, 1)
	traffic.adopt_network()
	car.stopped = false
	crossing.feature.set_process(false)
	train.park_at(float(crossing.track_offset) - 90.0)
	train.set_stopped(false)
	var ahead: Vector2 = car.position + road_vec.normalized() * 240.0
	var plan := {"points": PackedVector2Array([car.position, car.position.lerp(ahead, 0.33), car.position.lerp(ahead, 0.66), ahead])}
	var maneuver_ok: bool = traffic._maneuver_clear(car, plan)
	var held_at_zero: bool = is_zero_approx(traffic.train_crossing_limit(train))
	var dt := 1.0 / 60.0
	var car_crossed := false
	var car_crossed_held := false
	var train_passed := false
	for frame in 30 * 60:
		traffic.step(dt)
		train._process(dt)
		crossing.feature._process(dt)
		if not car_crossed and car.offset > port + 80.0:
			car_crossed = true
			car_crossed_held = train._head < float(crossing.track_offset)
		if train._head > float(crossing.track_offset) + 150.0:
			train_passed = true
			break
	_check(maneuver_ok and held_at_zero and car_crossed and car_crossed_held and train_passed, "A car inside the block can maneuver out past a train held 90 px away, and the train then departs (maneuver %s, held %s, crossed %s held %s, passed %s)" % [str(maneuver_ok), str(held_at_zero), str(car_crossed), str(car_crossed_held), str(train_passed)])


func _crossing_test_train(start: Vector2, finish: Vector2, wagons := 0) -> Node2D:
	var track := Main.Track.new()
	track.add_point(start)
	track.add_point(finish)
	track.finalize()
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._network.refresh()
	return _test_train_on(track, wagons)


func _test_train_on(track: Node2D, wagons: int) -> Node2D:
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(track, Color.RED, wagons)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	return train


## Drives two vehicles for `seconds` and reports how far each went, the smallest capsule gap
## between them, the longest single step and how long both had stood still at the end.
## `overlap` collects, across calls, how long the bodies stay inside each other
## (`current`, `longest`) and the frames of that with neither vehicle impatient.
func _drive_pair(first: Node2D, second: Node2D, seconds: float, overlap := {}) -> Dictionary:
	var moved := [0.0, 0.0]
	var last := [first.position, second.position]
	var still := [0.0, 0.0]
	var smallest_gap := INF
	var largest_step := 0.0
	var traffic = _world._traffic
	for frame in roundi(seconds * 60.0):
		traffic.step(1.0 / 60.0)
		for i in 2:
			var vehicle: Node2D = [first, second][i]
			var step: float = vehicle.position.distance_to(last[i])
			last[i] = vehicle.position
			moved[i] += step
			largest_step = maxf(largest_step, step)
			still[i] = still[i] + 1.0 / 60.0 if step < 0.001 else 0.0
			# Standing over all the drives that share `overlap`.
			var standing: Array = overlap.get_or_add("standing", [0.0, 0.0])
			var stood: Array = overlap.get_or_add("stood", [0.0, 0.0])
			standing[i] = standing[i] + 1.0 / 60.0 if step < 0.001 else 0.0
			if step < 0.001: stood[i] += 1.0 / 60.0
			overlap.stall = maxf(overlap.get("stall", 0.0), standing[i])
		var gap: float = traffic._car_gap(first.position, first.rotation, second, first)
		smallest_gap = minf(smallest_gap, gap)
		if gap < HAIRPIN_BODY_FLOOR:
			overlap.current = overlap.get("current", 0.0) + 1.0 / 60.0
			overlap.longest = maxf(overlap.get("longest", 0.0), overlap.current)
			if not first.impatient and not second.impatient: overlap.unexplained = overlap.get("unexplained", 0) + 1
		else:
			overlap.current = 0.0
	return {"moved": moved, "smallest_gap": smallest_gap, "largest_step": largest_step, "still_at_end": minf(still[0], still[1]), "max_still_at_end": maxf(still[0], still[1])}


## Town seed 202612083 (`road_deadlock`): a child stopped a car just past a dead end, and the next car
## could not turn round past it there. That wait is play, not a deadlock: the watch excuses the time
## the stopped car holds it, also while it pulls away after the child lets it go, and the waiting car
## then turns round. Waiting for anything else, before or after, is still judged.
func _stopped_car_at_dead_end() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)])])
	_world._traffic.adopt_network()
	var waiting := _junction_car(0, 160.0, -1)
	var stopped := _junction_car(0, 35.6, 1)
	# Stopped far from the dead end: off the waiting car's turn round.
	var aside := _junction_car(0, 700.0, 1)
	_world._traffic.adopt_network()
	waiting.stopped = false
	stopped.stopped = true
	aside.stopped = true
	var watch := Watch.new()
	var codes := {}
	for i in 40 * 60:
		_world._traffic.step(1.0 / 60.0)
		for issue in watch.tick(_world, 1.0 / 60.0): codes[issue.code] = true
	_check(waiting.direction == -1 and waiting.wait_seconds > Watch.DEADLOCK_LIMIT, "A car cannot turn round at a dead end past a car the child stopped there (waited %.1f s)" % waiting.wait_seconds)
	_check(codes.is_empty(), "Waiting to turn round past a stopped car is not a deadlock or a stall (%s)" % [codes.keys()])
	_check(watch._held_set(_world).has(waiting), "The stopped car in the turn round holds the waiting car")
	# The same car in the way, not stopped by the child: only the stopped car beside the path is left.
	stopped.stopped = false
	_check(not watch._held_set(_world).has(waiting), "A stopped car off the turn path does not excuse the wait")
	# A stopped car and a driving one both in the way: the driving one would still hold it.
	stopped.stopped = true
	aside.progress = 60.0
	aside.offset = 60.0
	aside.pose()
	aside.stopped = false
	_check(not watch._held_set(_world).has(waiting), "A stopped car in the way excuses nothing while a driving car blocks the turn too")
	aside.progress = 700.0
	aside.offset = 700.0
	aside.pose()
	aside.stopped = true
	stopped.stopped = false
	_check(_has_code(Watch.new().tick(_world, 0.0), "road_deadlock"), "The same long wait with no stopped car in the way is still a deadlock")
	# 34 s of unexcused waiting, then the child holds it for 1 s: the earlier wait still counts.
	var mixed := Watch.new()
	var full_wait: float = waiting.wait_seconds
	waiting.wait_seconds = 34.0
	_check(mixed.tick(_world, 1.0).is_empty(), "34 s of waiting is not yet a deadlock")
	stopped.stopped = true
	waiting.wait_seconds = 35.0
	_check(mixed.tick(_world, 1.0).is_empty(), "A second held by a stopped car is excused")
	stopped.stopped = false
	waiting.wait_seconds = 36.5
	_check(_has_code(mixed.tick(_world, 1.5), "road_deadlock"), "A short hold by a stopped car does not hide the wait before it")
	waiting.wait_seconds = full_wait
	var start: Vector2 = waiting.position
	var travelled := 0.0
	for i in 10 * 60:
		var last: Vector2 = waiting.position
		_world._traffic.step(1.0 / 60.0)
		travelled += waiting.position.distance_to(last)
		for issue in watch.tick(_world, 1.0 / 60.0): codes[issue.code] = true
	_check(codes.is_empty(), "Pulling away after the child lets the stopped car go is not a deadlock (%s)" % [codes.keys()])
	_check(waiting.direction == 1 and travelled > 100.0 and waiting.position.distance_to(start) > 50.0, "Released, the waiting car turns round and drives on (%.0f px)" % travelled)
	# The same watch still reports a real block after the release.
	waiting.wait_seconds = Watch.DEADLOCK_LIMIT + 1.0
	_check(_has_code(watch.tick(_world, 1.0 / 60.0), "road_deadlock"), "After the release the same watch reports a wait over the limit")
	# The bookkeeping of a car that left the world is dropped, that of a car still in it is kept.
	var gone_id := aside.get_instance_id()
	var kept_id := waiting.get_instance_id()
	watch._held_wait[gone_id] = Vector2.ONE
	watch._anchored[gone_id] = {"at": Vector2.ZERO, "time": 1.0}
	watch._held_wait[kept_id] = Vector2.ONE
	_world._cars.erase(aside)
	aside.queue_free()
	watch._forget_gone_cars(_world)
	_check(not watch._held_wait.has(gone_id) and not watch._anchored.has(gone_id) and watch._held_wait.has(kept_id), "The watch forgets the cars that left the world and keeps the others")


## A car that a child stops inside its turn round holds the queue behind it, and so does a car
## held in its turn by a car the child stopped in its way: neither queue is a deadlock.
func _stopped_car_in_turn() -> void:
	for held_in_turn in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)])])
		_world._traffic.adopt_network()
		var turning := _junction_car(0, 160.0, -1)
		var queued := _junction_car(0, 300.0, -1)
		_world._traffic.adopt_network()
		turning.stopped = false
		queued.stopped = false
		for i in 20 * 60:
			_world._traffic.step(1.0 / 60.0)
			if not turning.turn.is_empty() and turning.turn.distance > 10.0: break
		var label := "held in its turn by a stopped car" if held_in_turn else "stopped in its turn"
		if not held_in_turn: turning.stopped = true
		else:
			var stopped := _junction_car(0, 40.0, 1)
			_world._traffic.adopt_network()
			stopped.stopped = true
		var watch := Watch.new()
		var codes := {}
		for i in 40 * 60:
			_world._traffic.step(1.0 / 60.0)
			for issue in watch.tick(_world, 1.0 / 60.0): codes[issue.code] = true
		_check(not turning.turn.is_empty() and queued.wait_seconds > Watch.DEADLOCK_LIMIT, "A queue waits behind a car %s (waited %.1f s)" % [label, queued.wait_seconds])
		if held_in_turn: _check(watch._held_set(_world).has(turning), "A stopped car in the way holds the car in its turn")
		_check(watch._queued_behind_stopped(_world, queued), "The queue behind a car %s is held by the child" % label)
		_check(codes.is_empty(), "A queue behind a car %s is not a deadlock or a stall (%s)" % [label, codes.keys()])


## A straight road whose west end (offset 0) is a dead end, with cars given as [offset, direction, stopped, kind].
func _dead_end_cars(specs: Array) -> Array:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)])])
	_world._traffic.adopt_network()
	var cars: Array = []
	for spec in specs: cars.append(_junction_car(0, spec[0], spec[1], spec[3] if spec.size() > 3 else "car"))
	_world._traffic.adopt_network()
	for i in cars.size(): cars[i].stopped = specs[i][2]
	return cars


## Runs the traffic and the watch for `seconds`; returns the codes the watch reported.
func _watched_traffic(watch, seconds: float) -> Dictionary:
	var codes := {}
	for i in roundi(seconds * 60):
		_world._traffic.step(1.0 / 60.0)
		for issue in watch.tick(_world, 1.0 / 60.0): codes[issue.code] = true
	return codes


## The chain of the child's stop: `held` turns round and queues behind a car the child stopped
## 70 px from the dead end, and `blocked` then waits at the dead end because `held` stands in its
## turn round. `extra` more cars queue behind `blocked`. Returns [stopped, held, blocked, extra...].
func _turn_chain(extra := 0) -> Array:
	var specs: Array = [[160.0, -1, false], [300.0, -1, false]]
	for i in extra: specs.append([440.0 + 140.0 * i, -1, false])
	var cars: Array = await _dead_end_cars(specs)
	for i in 20 * 60:
		_world._traffic.step(1.0 / 60.0)
		if not cars[0].turn.is_empty() and cars[0].turn.distance > 10.0: break
	var stopped := _junction_car(0, 70.0, 1)
	_world._traffic.adopt_network()
	stopped.stopped = true
	return [stopped] + cars


## A queue behind a car the child stopped near a dead end, where nobody can pass: one car, then four.
## Each waiting car is held through the cars ahead of it. A stopped car beside the way excuses nothing,
## and when a car leaves the middle of the queue, or the road is rebuilt, the cars behind it are judged
## again on their own.
func _stopped_car_queue() -> void:
	var single: Array = await _dead_end_cars([[100.0, -1, true], [250.0, -1, false]])
	var watch := Watch.new()
	var codes := _watched_traffic(watch, 40.0)
	_check(single[1].wait_seconds > Watch.DEADLOCK_LIMIT and watch._held_set(_world).has(single[1]), "One car waits held behind a car the child stopped (%.1f s)" % single[1].wait_seconds)
	_check(codes.is_empty(), "One car waiting behind a stopped car is not a deadlock or a stall (%s)" % [codes.keys()])
	# Out in the oncoming lane a car follows nobody, so it queues behind nothing.
	single[1].lane_mix = -1.0
	_check(not watch._held_set(_world).has(single[1]), "A car out in the oncoming lane is not part of the queue")
	single[1].lane_mix = 1.0
	# The child lets the car go, but it stays put of its own (it cannot drive): the wait behind it is
	# judged again from then on and is a finding once it is over the limit on its own.
	single[0].stopped = false
	single[0].speed_scale = 0.0
	var after := _watched_traffic(watch, Watch.DEADLOCK_LIMIT - 2.0)
	_check(after.is_empty(), "A car the child let go that stays put is not a finding before the limit (%s)" % [after.keys()])
	after = _watched_traffic(watch, 4.0)
	_check(after.has("road_deadlock"), "The wait behind a car that stays put after the child let it go is a deadlock (%s)" % [after.keys()])
	# A bus never overtakes: it queues behind a stopped car, and a car queues behind the bus.
	var bus_queue: Array = await _dead_end_cars([[100.0, -1, true], [250.0, -1, false, "bus"], [400.0, -1, false]])
	watch = Watch.new()
	codes = _watched_traffic(watch, 40.0)
	var bus_held: Dictionary = watch._held_set(_world)
	_check(bus_held.has(bus_queue[1]) and bus_held.has(bus_queue[2]) and codes.is_empty(), "A bus and the car behind it queue held behind a stopped car (%s)" % [codes.keys()])
	# A bus that has finished its stop drives on like any car and holds the queue behind it; while it
	# still dwells there the queue waits for the bus, not for the child.
	var stop_mark := Node2D.new()
	bus_queue[1].waiting_stop = stop_mark
	bus_queue[1].dwell_remaining = 0.0
	bus_held = watch._held_set(_world)
	_check(bus_held.has(bus_queue[1]) and bus_held.has(bus_queue[2]), "A bus that has finished its stop is held, with the queue behind it")
	bus_queue[1].dwell_remaining = 2.0
	bus_held = watch._held_set(_world)
	_check(not bus_held.has(bus_queue[1]) and not bus_held.has(bus_queue[2]), "A bus still dwelling at its stop is not held by the child, nor the queue behind it")
	bus_queue[1].waiting_stop = null
	bus_queue[1].dwell_remaining = 0.0
	stop_mark.free()
	var cars: Array = await _dead_end_cars([[100.0, -1, true], [250.0, -1, false], [400.0, -1, false], [550.0, -1, false], [700.0, -1, false]])
	watch = Watch.new()
	codes = _watched_traffic(watch, 40.0)
	var held: Dictionary = watch._held_set(_world)
	var all_held := true
	for i in range(1, cars.size()): all_held = all_held and held.has(cars[i]) and cars[i].wait_seconds > Watch.DEADLOCK_LIMIT - 5.0
	_check(all_held, "Four cars queue held behind a stopped car")
	_check(codes.is_empty(), "A queue of four behind a stopped car is not a deadlock or a stall (%s)" % [codes.keys()])
	# A car leaves the middle of the queue: the car before the gap is still held, the two behind it are not.
	var gone = cars[2]
	_world._cars.erase(gone)
	gone.queue_free()
	held = watch._held_set(_world)
	_check(held.has(cars[1]) and not held.has(cars[3]) and not held.has(cars[4]), "After a car leaves the middle of a queue only the cars still behind the stopped car are held")
	var behind_gap: Vector2 = cars[3].position
	var gap_codes := _watched_traffic(watch, 5.0)
	_check(gap_codes.is_empty() and cars[3].position.distance_to(behind_gap) > 20.0, "The cars behind the gap close it up and nothing is reported (%s, %.0f px)" % [gap_codes.keys(), cars[3].position.distance_to(behind_gap)])
	# The road is rebuilt under the queue: the held cars are worked out again on the new network.
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(900, 480)])])
	_world._traffic.adopt_network()
	var rebuilt := _watched_traffic(watch, 3.0)
	held = watch._held_set(_world)
	_check(held.has(cars[1]) and rebuilt.is_empty(), "After the road changes the queue behind the stopped car is held again (%s)" % [rebuilt.keys()])
	# A stopped car in the other lane, away from a car that waits for something else, excuses nothing.
	var apart: Array = await _dead_end_cars([[500.0, 1, true], [300.0, -1, false]])
	apart[1].wait_seconds = Watch.DEADLOCK_LIMIT + 5.0
	var judge := Watch.new()
	_check(not judge._held_set(_world).has(apart[1]) and _has_code(judge.tick(_world, 1.0 / 60.0), "road_deadlock"), "A stopped car outside the queue does not excuse a long wait")


## A car the child stopped on a long open road: the car behind overtakes it and nothing is reported.
func _stopped_car_overtaken() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 480), Vector2(1500, 480)])])
	_world._traffic.adopt_network()
	var stopped := _junction_car(0, 900.0, -1)
	var passer := _junction_car(0, 1200.0, -1)
	_world._traffic.adopt_network()
	stopped.stopped = true
	passer.stopped = false
	var watch := Watch.new()
	var codes := _watched_traffic(watch, 8.0)
	_check(passer.direction == -1 and passer.offset < stopped.offset - 40.0 and codes.is_empty(), "A car overtakes a car the child stopped on an open road (%.0f px past, %s)" % [stopped.offset - passer.offset, codes.keys()])
	# A query lifts every held car, also one farther than any spacing reach, and puts it back.
	var road: int = stopped.road
	_check(stopped.position.distance_to(passer.position) > 300.0 and watch._clear_with_lifted(passer, {stopped: true}, func() -> bool: return stopped.road < 0) and stopped.road == road, "A held car more than 300 px away is lifted for the query too and put back")


## A car the child stopped just past a railway holds the car behind it before the rails, with no train:
## the traffic keeps the crossing closed while its far side is taken. A car that stands there of its own
## does not excuse the wait.
func _stopped_car_at_crossing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 400), Vector2(1100, 400)])
	_world._roads.replace([PackedVector2Array([Vector2(600, 100), Vector2(600, 900)])])
	_world._traffic.adopt_network()
	for crossing in _world._roads.crossings: crossing.feature.set_process(false)
	var block: Dictionary = _world._traffic._blocks[0]
	var blocker := _junction_car(0, block.end, 1)
	var waiting := _junction_car(0, 150.0, 1)
	_world._traffic.adopt_network()
	blocker.stopped = true
	waiting.stopped = false
	var watch := Watch.new()
	var codes := _watched_traffic(watch, 40.0)
	_check(waiting.wait_seconds > Watch.DEADLOCK_LIMIT and waiting.position.y < 380.0, "A car waits before a railway whose far side a stopped car takes (waited %.1f s at y %.0f)" % [waiting.wait_seconds, waiting.position.y])
	_check(watch._held_set(_world).has(waiting) and codes.is_empty(), "Waiting before the railway for a stopped car is not a deadlock (%s)" % [codes.keys()])
	# A train on its way closes the crossing too: lifting the stopped car does not open it.
	var gate = _world._roads.crossings[0].feature
	gate.approaching = true
	_check(not watch._held_set(_world).has(waiting), "A crossing closed for a train holds the car on its own")
	gate.approaching = false
	# A car of its own stands right in front of the waiting car inside the block: lifting the stopped
	# car opens the crossing, but the waiting car still cannot move.
	var wait: float = waiting.wait_seconds
	var inside := _junction_car(0, waiting.offset + _world._traffic.GAP + 2.0 * (waiting.body_half_length() - 8.0) + _world._traffic.FOLLOW_MARGIN, 1)
	_world._traffic.bind_car(inside)
	inside.pose()
	inside.speed_scale = 0.0
	waiting.wait_seconds = wait
	_check(_world._traffic._crossing_limit(waiting, 1.0) == 0.0 and not watch._held_set(_world).has(waiting), "A car of its own right in front of a car waiting at a railway is a block of its own")
	_world._cars.erase(inside)
	inside.queue_free()
	blocker.stopped = false
	blocker.speed_scale = 0.0
	var judge := Watch.new()
	_check(not judge._held_set(_world).has(waiting) and _has_code(judge.tick(_world, 1.0 / 60.0), "road_deadlock"), "Waiting before the railway for a car standing there of its own is a deadlock")


func _automatic_crossing_train(diagonal := false) -> Node2D:
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 400), Vector2(1100, 400)])
	var road := PackedVector2Array([Vector2(535, 100), Vector2(700, 900)]) if diagonal else PackedVector2Array([Vector2(600, 100), Vector2(600, 900)])
	_world._roads.replace([
		road,
		PackedVector2Array([Vector2(670, 130), Vector2(670, 360)]),
	])
	_world._traffic.adopt_network()
	_tool(Action.TRAIN)
	_stroke([Vector2(480, 400)])
	var train: Node2D = _world._trains[0]
	train.set_process(false)
	train.park_at(400.0)
	var gate: Node2D = _world._roads.rail_crossings[0].feature
	gate.set_process(false)
	gate._process(0.0)
	return train


## A parked train holds a queue even when the fixed-step harness leaves the
## arms unanimated. Release it with real train motion and a stepped gate.
func _car_held_by_automatic_crossing() -> void:
	await _release_automatic_crossing_queue(false)
	await _release_automatic_crossing_queue(true)


func _release_automatic_crossing_queue(stick_follower: bool) -> void:
	var train: Node2D = await _automatic_crossing_train()
	var traffic = _world._traffic
	var crossing: Dictionary = _world._roads.rail_crossings[0]
	var gate = crossing.feature
	var last := _junction_car(0, 48.0, 1)
	var follower := _junction_car(0, 99.0, 1)
	var car := _junction_car(0, 150.0, 1)
	var jammed := _junction_car(1, 156.0, 1)
	var blocker := _junction_car(1, 195.0, 1)
	blocker.speed_scale = 0.0
	traffic.adopt_network()

	var watch := Watch.new()
	_watched_traffic(watch, 44.0)
	_check(gate.automatic_crossing and gate not in _world._features and gate.barrier == 0.0 and train.is_stopped() and traffic._train_spans(train, crossing) and traffic._crossing_limit(car, 1.0) == 0.0 and car.wait_seconds > Watch.STALL_LIMIT, "A stopped train holds the lead car at an automatic gate with unanimated arms")
	var rail_reports: Array = watch._reported.get(car.get_instance_id(), [])
	_check(rail_reports.is_empty(), "A car held by the automatic crossing has no traffic finding (%s)" % [rail_reports])
	_check(traffic._leader(follower).get("car") == car and traffic._leader(last).get("car") == follower and follower.wait_seconds > Watch.STALL_LIMIT and last.wait_seconds > Watch.STALL_LIMIT, "Two followers wait in order in the rail-held car's lane")
	_check(not watch._reported.has(follower.get_instance_id()) and not watch._reported.has(last.get_instance_id()), "Both followers are excused through the same automatic crossing")
	var jam_reports: Array = watch._reported.get(jammed.get_instance_id(), [])
	_check(traffic._leader(jammed).get("car") == blocker and jammed.position.distance_to(gate.position) < 140.0 and jam_reports.has("road_deadlock") and jam_reports.has("car_stalled"), "An independent queue %.0f px from the occupied crossing still reports both findings (%s)" % [jammed.position.distance_to(gate.position), jam_reports])

	gate._process(0.5)
	train.set_stopped(false)
	if stick_follower: last.speed_scale = 0.0
	var lifting := false
	var crossed := {}
	var step := 1.0 / 60.0
	for _frame in 12 * 60:
		train._process(step)
		gate._process(step)
		traffic.step(step)
		watch.tick(_world, step)
		if not gate.approaching and gate.barrier > 0.01 and gate.barrier < 1.0: lifting = true
		for queued in [car, follower, last]:
			if queued.direction > 0 and queued.offset > crossing.roads[0].offset: crossed[queued] = true
	_check(lifting and gate.barrier < 0.01 and crossed.has(car) and crossed.has(follower), "The train drives away, the barrier lifts in steps and the front two cars cross")
	_check([car, follower, last].all(func(queued): return not watch._reported.has(queued.get_instance_id())), "The released queue produces no finding before any new wait reaches the limit")
	if not stick_follower:
		_check(crossed.has(last), "The whole queue drives off normally after the gate reopens")
		return
	var last_id: int = last.get_instance_id()
	var first_report_wait := INF
	# The original wait never reset for this car. Its first report must reflect
	# a fresh wait of its own since the train was released.
	for frame in range(12 * 60 + 1, 38 * 60):
		traffic.step(step)
		watch.tick(_world, step)
		if watch._reported.get(last_id, []).has("road_deadlock"):
			first_report_wait = frame * step
			break
	_check(absf(first_report_wait - Watch.DEADLOCK_LIMIT) <= step, "The stuck follower reports after %.2f s of its own wait following release" % first_report_wait)


func _automatic_crossing_attribution() -> void:
	var train: Node2D = await _automatic_crossing_train(true)
	var traffic = _world._traffic
	var crossing: Dictionary = _world._roads.rail_crossings[0]
	var gate = crossing.feature
	var block: Dictionary = traffic.blocks()[0]
	var car := _junction_car(0, float(block.start) - Watch.STEP_PROBE * 0.25, 1)
	var opposite := _junction_car(0, block.end, -1)
	traffic.adopt_network()
	for queued in [car, opposite]:
		queued.waiting = true
		queued.wait_seconds = Watch.DEADLOCK_LIMIT + 1.0
	var watch := Watch.new()
	var entry: float = traffic._crossing_limit(car, Watch.STEP_PROBE)
	_check(entry > 0.0 and entry <= Watch.STEP_PROBE and watch._occupied_automatic_gate(_world, car) == gate, "A car a fraction of a step short of the diagonal entry is attributed to the gate (%.6f px short)" % entry)
	_check(watch._occupied_automatic_gate(_world, opposite) == gate and traffic._leader(opposite).is_empty(), "The opposite lane is attributed through its own entry")
	opposite.direction = 1
	opposite.offset = block.end + 70.0
	traffic.bind_car(opposite)
	opposite.pose()
	_check(traffic._crossing_limit(opposite, 1.0) < 0.0 and watch._occupied_automatic_gate(_world, opposite) == null, "A car already past the crossing gets no rail excuse")

	car.offset = block.start
	traffic.bind_car(car)
	car.pose()
	train.set_stopped(false)
	train.hold_for_loading()
	train._process(1.0 / 60.0)
	gate._process(0.0)
	_check(not train.stopped and train.is_stopped() and traffic._train_spans(train, crossing) and traffic._crossing_limit(car, 1.0) == 0.0 and watch._occupied_automatic_gate(_world, car) == null, "A train held on the crossing by the game gives no excuse")
	train.release_loading()
	train.set_stopped(true)
	_check(watch._occupied_automatic_gate(_world, car) == gate, "A deliberately stopped train at the same position gives an excuse")

	opposite.offset = block.end
	traffic.bind_car(opposite)
	opposite.pose()
	_check(not traffic._block_exit_clear(block, car.direction, car) and watch._occupied_automatic_gate(_world, car) == null, "An occupied road exit independently denies entry to the root car")
	_world._cars.erase(opposite)
	opposite.queue_free()

	var follower := _junction_car(0, car.offset - 39.0, 1)
	traffic.bind_car(follower)
	follower.pose()
	follower.waiting = true
	follower.wait_seconds = Watch.DEADLOCK_LIMIT + 1.0
	_check(watch._held_set(_world, true).has(follower), "With a clear lane the diagonal root holds its follower")
	for queued in [car, follower]:
		traffic._pedestrian_by_road[queued.road] = [{"offset": queued.offset + queued.body_half_length() + 2.0, "half": 0.0, "closed": false}]
		var rail_held: Dictionary = watch._held_set(_world, true)
		_check(is_zero_approx(traffic._pedestrian_limit(queued, 1.0)) and not rail_held.has(queued) and (queued == car or rail_held.has(car)), "A zebra walker independently holds the %s" % ("root" if queued == car else "follower"))
	traffic._pedestrian_by_road.clear()


## Cars held inside a shallow-angle crossing corridor (seen in a saved world):
## the incoming train must stop clear of the corridor beside the track, not
## creep up beside the cars at the crossing point, where its body traps a
## turning car between the locomotive and the follower behind it. Holding
## the train farther back keeps it clear until the cars exit: they cross
## first, then the train passes, with body clearance throughout.
func _train_hold_shallow_crossing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 600), Vector2(1100, 300)])])
	_tool(Action.TRACK)
	_stroke([Vector2(100, 900), Vector2(900, 100)])
	_tool(Action.TRAIN)
	_stroke([Vector2(453, 547)])
	_world._traffic.adopt_network()
	var crossing: Dictionary = _world._roads.rail_crossings[0]
	var port_offset := float(crossing.roads[0].offset)
	_check(not _world._trains.is_empty(), "Track tap creates a train on the shallow track")
	if _world._trains.is_empty(): return
	var train: Node2D = _world._trains[0]
	train.set_process(false)
	train.park_at(maxf(0.0, float(crossing.track_offset) - 185.0))
	for cr in _world._roads.rail_crossings: cr.feature.set_process(false)
	var victim := _junction_car(0, port_offset - 60.0, 1)
	var follower := _junction_car(0, port_offset - 95.0, 1)
	_world._traffic.adopt_network()
	victim.stopped = false
	follower.stopped = false
	train.set_stopped(false)
	var step := 1.0 / 60.0
	var crossed_at := -1.0
	var train_passed_at := -1.0
	var body_clear := true
	var held_min_dist := INF
	for frame in 45 * 60:
		train._process(step)
		for cr in _world._roads.rail_crossings: cr.feature._process(step)
		_world._traffic.step(step)
		body_clear = body_clear and _world._traffic._crossing_body_clear(victim.position, victim.rotation, train, victim) and _world._traffic._crossing_body_clear(follower.position, follower.rotation, train, follower)
		if crossed_at < 0.0 and train._head < float(crossing.track_offset): held_min_dist = minf(held_min_dist, float(crossing.track_offset) - train._head)
		if crossed_at < 0.0 and victim.offset > port_offset + 80.0: crossed_at = frame * step
		if crossed_at >= 0.0 and train_passed_at < 0.0 and train._head > float(crossing.track_offset) + 150.0: train_passed_at = frame * step
		if train_passed_at >= 0.0: break
	_check(crossed_at >= 0.0, "Car held in a shallow crossing corridor crosses before the held train instead of standing beside it (crossed at %s s, offset %.0f of %.0f)" % [str(crossed_at), victim.offset, port_offset])
	_check(train_passed_at >= 0.0, "Train passes after the corridor car clears (passed at %s s)" % str(train_passed_at))
	_check(body_clear, "Neither corridor car comes within body clearance of the held or passing train")
	_check(held_min_dist >= 110.0, "Train stays clear of the shallow corridor until the cars clear it (closest approach %.0f px)" % held_min_dist)


## A stopped car in its turn that owns the node at a dead end keeps the car waiting at the line there;
## a held car waiting in its lane does so only while the held cars also block the turn, since otherwise
## `_free_exit` takes the node over. A car at the line can only start its turn: queued behind a stopped
## car early in the turn round, it is not excused while a car of its own stands in its turn round.
func _stopped_car_owns_node() -> void:
	var cars: Array = await _dead_end_cars([[160.0, -1, false], [600.0, 1, true]])
	var waiting = cars[0]
	var owner = cars[1]
	var traffic = _world._traffic
	var edge: Dictionary = _world._roads.network.edges[waiting.edge]
	var node: int = edge.to if waiting.direction > 0 else edge.from
	# The owner was stopped in a turn of its own, far from the dead end.
	var heading := Vector2.from_angle(owner.rotation)
	var points := PackedVector2Array([owner.position, owner.position + heading * 30.0, owner.position + heading * 60.0, owner.position + heading * 90.0])
	owner.turn = {"road": 0, "offset": owner.offset + 90.0, "direction": 1, "points": points, "distance": 5.0}
	owner.turn_curve = Main.RoadCar.curve_from(points)
	traffic._owners[node] = owner
	for i in 8 * 60: traffic.step(1.0 / 60.0)
	_check(traffic._owners.get(node) == owner and waiting.turn.is_empty() and not waiting.plan.is_empty() and waiting.wait_seconds > Watch.HELD_AFTER and traffic._maneuver_clear(waiting, waiting.plan), "A car waits with a clear turn round at a dead end whose node a stopped turning car owns (%.1f s)" % waiting.wait_seconds)
	var watch := Watch.new()
	_check(watch._held_set(_world).has(waiting), "A stopped car in its turn that owns the node holds the car waiting for it")
	var owner_turn: Dictionary = owner.turn
	owner.turn = {}
	_check(not watch._freed_by(_world, waiting, {owner: true}), "A held car in its lane that owns the node does not hold a car whose turn is clear")
	owner.turn = owner_turn
	# A stopped car early in the same turn round owns the node, right in front of the waiting car.
	var turning := _junction_car(0, waiting.offset, -1)
	traffic.bind_car(turning)
	turning.turn = waiting.plan.duplicate(true)
	for key in ["angle", "node", "exit", "start_progress"]: turning.turn.erase(key)
	turning.turn["distance"] = 20.0
	turning.turn_curve = Main.RoadCar.curve_from(turning.turn.points)
	turning.pose()
	turning.stopped = true
	traffic._owners[node] = turning
	var held: Dictionary = watch._held_set(_world)
	_check(watch._queued_on(_world, waiting, held) and held.has(waiting), "A car at the line queued behind a stopped car in its turn round is held")
	var other := _junction_car(0, waiting.offset + 4.0, 1)
	traffic.bind_car(other)
	other.pose()
	other.speed_scale = 0.0
	_check(not watch._held_set(_world).has(waiting), "A car of its own in the turn round of a car at the line is a block of its own, also behind a stopped car")
	# At a T junction the junction holds a car up to 0.5 px before its line while another car owns it.
	await _fresh()
	traffic = _world._traffic
	traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)]), PackedVector2Array([Vector2(650, 400), Vector2(650, 150)])])
	traffic.adopt_network()
	var side := _junction_car(1, 200.0, -1)
	var main := _junction_car(0, 100.0, 1)
	traffic.adopt_network()
	side.stopped = false
	main.stopped = true
	heading = Vector2.from_angle(main.rotation)
	points = PackedVector2Array([main.position, main.position + heading * 30.0, main.position + heading * 60.0, main.position + heading * 90.0])
	main.turn = {"road": 0, "offset": main.offset + 90.0, "direction": 1, "points": points, "distance": 5.0}
	main.turn_curve = Main.RoadCar.curve_from(points)
	edge = _world._roads.network.edges[side.edge]
	node = edge.to if side.direction > 0 else edge.from
	traffic._owners[node] = main
	for i in 8 * 60: traffic.step(1.0 / 60.0)
	var short: float = watch._turn_start(_world, side) - side.progress
	_check(traffic._owners.get(node) == main and side.turn.is_empty() and side.wait_seconds > Watch.HELD_AFTER and short > 0.01, "A side road car waits short of its line at a T junction a stopped turning car owns (%.2f px short)" % short)
	_check(watch._held_set(_world).has(side), "The car the junction holds short of its line is held by the stopped car that owns it")


## Town seed 202612083 follow-up: a wait the child's stop causes only through other waiting cars is
## play too. `held` turns round and queues behind a car stopped 70 px from the dead end; `blocked`
## cannot turn round past it, and two more cars queue behind `blocked`: a chain of queue and turn waits.
## Nothing is reported, the evaluation leaves the traffic as it was, a driving car in the way still
## counts, and once the child lets the stopped car go the traffic flows and a later wait is judged again.
func _stopped_car_chain() -> void:
	var cars: Array = await _turn_chain(2)
	var stopped = cars[0]
	var blocked = cars[2]
	var watch := Watch.new()
	var codes := _watched_traffic(watch, 40.0)
	var held: Dictionary = watch._held_set(_world)
	_check(codes.is_empty(), "Waiting through a chain at a stopped car is not a deadlock or a stall (%s)" % [codes.keys()])
	_check(held.has(cars[1]) and held.has(cars[2]) and held.has(cars[3]) and held.has(cars[4]), "Every waiting car of the stopped-car chain is held by the stopped car")
	# The same traffic judged again gives the same answer and leaves every car and junction as it was.
	var before := _traffic_state()
	var counters: Dictionary = Watch.Stats.snapshot()
	var again: Dictionary = watch._held_set(_world)
	_check(Watch.Stats.snapshot() == counters, "Judging the chain leaves the traffic's call counters as they were")
	_world._traffic.clear_pose(blocked, blocked.position, blocked.rotation)
	_check(Watch.Stats.snapshot() != counters, "A traffic query outside the watch is counted")
	_check(again.keys() == held.keys() and _traffic_state() == before, "Judging the chain again changes nothing and gives the same cars")
	# A held car that owns the dead end's node keeps `blocked` waiting, whatever it does, while the held
	# cars block its turn round too (see `_stopped_car_owns_node` for a clear turn round).
	var edge: Dictionary = _world._roads.network.edges[blocked.edge]
	var node: int = edge.to if blocked.direction > 0 else edge.from
	var owners: Dictionary = _world._traffic._owners.duplicate()
	_check(blocked.turn.is_empty() and not blocked.plan.is_empty(), "The car at the dead end waits to start its turn round")
	_world._traffic._owners[node] = cars[1]
	_check(watch._freed_by(_world, blocked, held), "A held car waiting in its lane that owns the node holds the car at the node while the held cars block its turn too")
	_world._traffic._owners[node] = stopped
	_check(watch._freed_by(_world, blocked, held), "A stopped car that owns the node holds the car waiting for it")
	_world._traffic._owners = owners
	# A query that gives no answer (as a script error does) still puts every car back.
	var answer = watch._clear_with_lifted(blocked, held, func(): return null)
	_check(answer == false and watch._lifted.is_empty() and _traffic_state() == before, "A query without an answer leaves every car on its road")
	# A query cut short would leave a car lifted: the next tick puts it back and reports it.
	var guard := Watch.new()
	guard._lifted.append([blocked, blocked.road, blocked.parked_lot])
	blocked.road = -1
	_check(_has_code(guard.tick(_world, 0.0), "watch_lifted") and blocked.road == before[blocked][0], "A car left lifted by a query is put back and reported")
	# A driving car that nothing holds stands in front of `blocked`: then its wait is not excused.
	var mover = cars[4]
	var kept: Array = [mover.edge, mover.direction, mover.progress, mover.offset, mover.plan, mover.turn, mover.wait_seconds]
	mover.progress = blocked.progress + 12.0
	mover.offset = blocked.offset - 12.0
	mover.plan = {}
	mover.wait_seconds = 0.0
	mover.pose()
	_check(not watch._held_set(_world).has(blocked), "A driving car in the way of a chained car is still a block of its own")
	mover.edge = kept[0]
	mover.direction = kept[1]
	mover.progress = kept[2]
	mover.offset = kept[3]
	mover.plan = kept[4]
	mover.turn = kept[5]
	mover.wait_seconds = kept[6]
	mover.pose()
	_check(_traffic_state() == before, "The test puts the driving car back")
	# The child lets the stopped car go: the whole chain drives on, and a later long wait is a finding.
	stopped.stopped = false
	var start: Array = cars.map(func(car): return car.position)
	codes = _watched_traffic(watch, 20.0)
	var all_moved := true
	for i in range(1, cars.size()): all_moved = all_moved and cars[i].position.distance_to(start[i]) > 50.0
	_check(all_moved and codes.is_empty(), "Released, the whole chain drives on and nothing is reported (%s)" % [codes.keys()])
	blocked.wait_seconds = Watch.DEADLOCK_LIMIT + 1.0
	_check(_has_code(watch.tick(_world, 1.0 / 60.0), "road_deadlock"), "After the release the same watch reports a long wait again")


## The state of every road car and junction owner, to tell that a watch query changed nothing.
func _traffic_state() -> Dictionary:
	var state := {}
	for car in _world._cars:
		state[car] = [car.road, car.parked_lot, car.position, car.rotation, car.wait_seconds, car.progress, car.turn.get("distance", -1.0), car.stopped, car.edge]
	state["owners"] = _world._traffic._owners.duplicate()
	return state


## A real deadlock: at an L corner with an 89 px blind arm, a bus leaving the arm, a car waiting on
## the street and a car turning round in the arm hold each other for good (the Town seed 731 jam of
## the old corner trim, placed where those cars stood). No stop of the child feeds it, so it is
## reported, also with a car the child stopped close by.
func _real_deadlock_near_stop() -> void:
	for stopped_near in ["", "near", "behind"]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(621, 600), Vector2(1100, 600)]), PackedVector2Array([Vector2(621, 600), Vector2(621, 689)])])
		_world._traffic.adopt_network()
		var jam: Array = [_junction_car(1, 28.1, -1, "bus"), _junction_car(0, 26.0, -1), _junction_car(1, 63.0, 1)]
		# "behind": the stopped car stands right behind a car of the jam, with a car queued behind it.
		var near = null
		var queued = null
		if stopped_near == "near": near = _junction_car(0, 150.0, 1)
		elif stopped_near == "behind":
			near = _junction_car(0, 70.0, -1)
			queued = _junction_car(0, 200.0, -1)
		_world._traffic.adopt_network()
		for car in jam: car.stopped = false
		if near != null: near.stopped = true
		if queued != null: queued.stopped = false
		var watch := Watch.new()
		var codes := _watched_traffic(watch, 40.0)
		var held: Dictionary = watch._held_set(_world)
		var label: String = {"": "with no stopped car", "near": "with a stopped car close by", "behind": "with a stopped car and its queue right behind it"}[stopped_near]
		_check(codes.is_empty() and jam.all(func(car): return car.wait_seconds < Watch.DEADLOCK_LIMIT), "With patience enabled the former corner deadlock %s escapes instead of stalling (%s)" % [label, codes.keys()])
		if queued != null: _check(held.has(queued), "The car queued behind the stopped car next to the corner junction is held by the child")


func _has_code(issues: Array, code: String) -> bool:
	return issues.any(func(issue): return issue.code == code)


## A closed circle of `sides` straight pieces, starting and ending at its bottom point.


func _station_helpers() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(550, 320)])
	var station = _world._station
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	var roof: Vector2 = station.to_global(Main.Station.BUILDING_CENTER)
	var badge: Vector2 = station.to_global(station.helper_badge())
	_check(not station.helper_hit(badge), "The helper badge is not there while the station is manual")
	_tap_world(roof)
	_check(station.automatic_departure and not station.helpers and station.helper_hit(badge), "With the automatic departure on the helper badge appears")
	_tap_world(badge)
	_check(station.helpers and station.automatic_departure, "Tapping the badge switches the helpers on")
	_tap_world(badge)
	_check(not station.helpers and station.automatic_departure, "Tapping it again switches them off")
	_tap_world(badge)
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.stations[0].helpers == true, "The helpers are saved with the station")
	var broken: Dictionary = data.duplicate(true)
	broken.stations[0].helpers = "yes"
	_check(not Main.WorldStore.validate(broken), "A save with a broken helpers value is refused")
	var old: Dictionary = data.duplicate(true)
	old.stations[0].erase("helpers")
	_check(Main.WorldStore.validate(old), "A save without the helpers value still loads")
	# The train comes in: the two people standing on the platform board two wagons.
	var people := station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(people.size() == 2 and train.cars.size() >= 3, "A new station has two people on the platform and the train has wagons")
	train.honk()
	_advance_to_stop(train)
	_check(train._waiting_station == station and _world._helpers._visits.size() == 1, "A train arriving at a station with helpers starts a visit")
	_run_helpers()
	var aboard := 0
	for i in range(1, train.cars.size()):
		if train.cars[i].load_item != null and train.cars[i].load_item.get_parent() == train.cars[i]: aboard += 1
	_check(aboard == 2 and station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty()).is_empty(), "The people on the platform board the empty wagons")
	_check(train._loading_holds == 0 and train.stopped, "The train is released again and still waits for its departure")
	# At the next stop they get off first and stay off for this visit.
	_world._helpers.arrive(train, station)
	_run_helpers()
	aboard = 0
	for i in range(1, train.cars.size()):
		if train.cars[i].load_item != null: aboard += 1
	var standing := station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty() and child.visible)
	_check(aboard == 0 and standing.size() == 2, "Passengers get off onto the platform and do not board the same train again")
	_check(train._loading_holds == 0, "The train is not held when everyone is off")
	# An animal on the platform boards too.
	var rabbit := Main.Cargo.new()
	rabbit.character_kind = "rabbit"
	station.add_child(rabbit)
	rabbit.place(station, Vector2(20, -52), false)
	_world._cargo.append(rabbit)
	_world._helpers.arrive(train, station)
	_run_helpers()
	_check(rabbit.get_parent() != station and rabbit.get_parent() in train.cars, "An animal on the platform boards a wagon as well")
	# A stop by hand ends the visit; helpers off means no visit at all.
	_world._helpers.arrive(train, station)
	train.set_stopped(true)
	_world._helpers._process(0.5)
	_check(_world._helpers._visits.is_empty(), "Stopping the train by hand cancels the helpers' visit")
	station.helpers = false
	_world._helpers.arrive(train, station)
	_check(_world._helpers._visits.is_empty(), "A station with the helpers off starts no visit")
	_check(train._loading_holds == 0, "The train is never left on hold")


func _waiting_wave() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(700, 320)])
	var station = _world._station
	_tool(Action.TRAIN)
	_stroke([Vector2(250, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	var people := station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(not people.is_empty(), "A new station has someone waiting on the platform")
	var figure = people[0]
	var invitations = _world._invitations
	_world.set_simulation_paused(false)
	train.set_stopped(false)
	train.cars[0].global_position = figure.global_position + Vector2(-200, 0)
	invitations._quiet = 0.0
	_check(invitations._waiting_figure() in people, "A figure on the platform is found when a train comes by")
	invitations._quiet = 100.0
	invitations._process(1.0)
	var waving := people.filter(func(person): return person.wave_left > 0.0)
	if not waving.is_empty(): figure = waving[0]
	_check(figure.wave_left > 0.0 and invitations._quiet == 0.0, "A person waves at the approaching train")
	_check(figure.hop_height() >= 0.0 and figure.react_transform() != Transform2D.IDENTITY, "The wave moves the figure in 2D and 3D")
	invitations._process(1.0)
	_check(invitations._quiet < 3.0, "Right after a wave the world stays quiet for a longer while")
	for i in 6: figure._process(0.5)
	_check(figure.wave_left == 0.0 and figure.hop_height() == 0.0, "The wave ends by itself")
	# A rabbit on the ground and an empty wagon standing by answer as well.
	var rabbit := Main.Cargo.new()
	rabbit.character_kind = "rabbit"
	_world._cargo_layer.add_child(rabbit)
	rabbit.global_position = figure.global_position + Vector2(0, -120)
	_world._cargo.append(rabbit)
	_world.set_simulation_paused(true)
	invitations._quiet = 100.0
	invitations._process(1.0)
	_check(figure.wave_left == 0.0 and rabbit.wave_left == 0.0, "Nobody waves while the game is paused")
	_world.set_simulation_paused(false)
	invitations._quiet = 100.0
	var wavers := {}
	for i in 30:
		var thing = invitations._waiting_figure()
		if thing != null: wavers[thing] = true
	_check(wavers.has(rabbit), "A rabbit standing in the open can lift its head for a train")
	var other = _world._trains[0]
	var wagon = other.cars[1]
	_check(wagon.load_item == null and not wagon.wave() == false, "An empty wagon starts to sway")
	for i in 10: wagon._process(0.5)
	_check(wagon.sway_left == 0.0, "The sway of the wagon ends by itself")
	_world.set_simulation_paused(false)
	train.set_stopped(true)
	invitations._process(1.0)
	_check(figure.wave_left == 0.0, "Nobody waves at a stopped train")


func _station_trips() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(400, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(850, 320)])
	var first = _world._stations[0]
	var second = _world._stations[1]
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	_world._refresh_wishes()
	_check(first.flag >= 0 and second.flag >= 0 and first.flag != second.flag, "Every station gets its own pennant colour")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.stations[0].flag == first.flag, "The pennant colour is saved with the station")
	var old: Dictionary = data.duplicate(true)
	old.stations[0].erase("flag")
	_check(Main.WorldStore.validate(old), "A save without a pennant colour still loads")
	var people := first.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	var traveller = people[0]
	_check(traveller.wish == "trip%d" % second.flag and traveller.trip_to == second, "A figure on a platform wishes to ride to the other station")
	_check(people.all(func(person): return person.wish == "trip%d" % second.flag), "Everyone on the platform has that wish")
	# The train stops at the first station: the figures board without any helpers.
	_check(not first.helpers, "The helpers are off")
	train.honk()
	_advance_to_stop(train)
	_check(train._waiting_station == first and _world._helpers._visits.size() == 1, "A train stopping where somebody wishes to ride starts a visit even without helpers")
	_run_helpers()
	var aboard: Array = []
	for i in range(1, train.cars.size()):
		if train.cars[i].load_item != null: aboard.append(train.cars[i].load_item)
	_check(aboard.size() == 2 and aboard.all(func(item): return item.trip_to == second), "The wishing figures board and remember their goal")
	_check(train._loading_holds == 0, "The train is not left on hold")
	var boarded := Main.WorldStore.capture(_world)
	_check(boarded.cargo.filter(func(record): return record.get("trip", -1) == 1).size() == 2, "The goals of the passengers are saved")
	# At the goal they get off; at a station that is not the goal they stay aboard.
	train._waiting_station = first
	_world._helpers.arrive(train, first)
	_check(_world._helpers._visits.is_empty() or aboard.all(func(item): return item.get_parent() in train.cars), "Passengers stay aboard at a station that is not their goal")
	_world._helpers._visits.clear()
	train.set_stopped(true)
	train._waiting_station = second
	_world._helpers.arrive(train, second)
	_run_helpers()
	_check(aboard.all(func(item): return item.get_parent() == second and item.trip_to == null), "At the goal the passengers get off onto the platform")
	_check(train._loading_holds == 0, "The train is released at the goal")
	_check(aboard.all(func(item): return item.arrived), "Whoever got off at the goal has arrived")
	_world._refresh_wishes()
	# With nowhere to play it rests; it does not wish to ride straight back.
	_check(aboard.all(func(item): return item.wish == ""), "A figure that arrived with nowhere to play rests instead of riding back")
	# With a playground in the world the arrived figures wish to play there.
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(600, 600)])
	_world._refresh_wishes()
	_check(aboard.all(func(item): return item.wish == "playground"), "A figure that has arrived wishes for the playground, to be carried there")
	# A full playground is not wished for after arrival either.
	var arrival_park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var fillers: Array = []
	for slot in arrival_park.Art.SLOTS:
		var filler := Main.Cargo.new()
		filler.character_kind = "person"
		filler.person_color = Main.TRAIN_COLORS[_world._cargo.size() % Main.TRAIN_COLORS.size()]
		_world._cargo_layer.add_child(filler)
		_world._cargo.append(filler)
		arrival_park.attach(filler, slot)
		fillers.append(filler)
	_world._refresh_wishes()
	_check(aboard.all(func(item): return item.wish == ""), "A full playground is not wished for after arrival")
	var bench_filler = fillers.filter(func(filler): return filler.play_slot == "bench")[0]
	bench_filler.place(_world._cargo_layer, Vector2(200, 700), false)
	_world._refresh_wishes()
	_check(aboard.all(func(item): return item.wish == "playground"), "A freed place brings the arrived figure's wish back")
	for filler in fillers:
		filler.visible = false
		_world._cargo.erase(filler)
		filler.queue_free()
	var saved := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(saved), "A world with trip goals is still valid")
	var again: Dictionary = saved.duplicate(true)
	again.cargo[0].trip = "x"
	_check(not Main.WorldStore.validate(again), "A broken trip goal is refused")

	# A full platform still lets the passenger off: it stands where there is room.
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(450, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(880, 320)])
	var home_station = _world._stations[0]
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	var arriving = _world._trains[0]
	var rider := Main.Cargo.new()
	rider.character_kind = "person"
	arriving.cars[1].add_child(rider)
	arriving.cars[1].load_item = rider
	rider.place(arriving.cars[1], Vector2.ZERO, false)
	rider.trip_to = home_station
	_world._cargo.append(rider)
	# Every place on the platform is taken.
	for i in 4:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		home_station.add_child(person)
		person.place(home_station, home_station.helper_spots()[i + 2], false)
		_world._cargo.append(person)
	arriving.honk()
	_advance_to_stop(arriving)
	_run_helpers()
	_check(rider.get_parent() == home_station and rider.arrived, "A passenger gets off even when the platform is full")


func _bus_trips() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(450, 410)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(850, 410)])
	var stops: Array = _world._features.filter(func(feature): return feature.kind == "bus_stop")
	if stops.size() != 2:
		_check(false, "Two bus stops stand by the road")
		return
	_tool(Action.BUS)
	_mouse(true, _screen(Vector2(300, 363)))
	_mouse(false, _screen(Vector2(300, 363)))
	var bus = _world._cars[0]
	_world._refresh_wishes()
	_check(stops[0].flag >= 0 and stops[1].flag >= 0 and stops[0].flag != stops[1].flag, "Bus stops get their own pennant colours")
	var waiting: Array = stops[0].get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(waiting.size() == 2 and waiting.all(func(person): return person.wish == "bus%d" % stops[1].flag and person.trip_to == stops[1]), "People at a bus stop wish to ride to the other stop")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.features.filter(func(record): return record.get("flag", -1) >= 0).size() == 2, "The stop pennants are saved")
	var history := Main.HistoryState.capture(_world)
	_check(history.cargo.any(func(record): return record.node in waiting and record.trip == -1 and record.trip_stop >= 0), "Undo captures a passenger's bus destination without looking it up as a railway station")
	for i in 1200:
		_world._traffic.step(1.0 / 60)
		if bus.waiting_stop == stops[0]: break
	_check(bus.waiting_stop == stops[0] and _world._helpers._visits.size() == 1, "A bus stopping where somebody wishes to ride starts a visit")
	_run_helpers()
	_check(bus.seats.all(func(seat): return seat.load_item != null and seat.load_item.trip_to == stops[1]), "The waiting people board the bus and remember their goal")
	_check(bus.loading_holds == 0, "The bus is not left on hold")
	for i in 3000:
		_world._traffic.step(1.0 / 60)
		_world._helpers._process(1.0 / 60)
		if bus.waiting_stop == stops[1]: break
	_check(bus.waiting_stop == stops[1], "The bus drives on to the second stop")
	_run_helpers()
	var got_off: bool = waiting.all(func(person): return person.get_parent() == stops[1] and person.arrived and person.trip_to == null)
	_check(got_off, "At the goal the passengers get off onto the platform")
	_check(bus.loading_holds == 0, "The bus is released at the goal")


func _terminal_trips() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(120, 360), Vector2(700, 360)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(330, 410)])
	_tool(Action.BUS_TERMINAL)
	_stroke([Vector2(700, 360)])
	var stop = _world._features.filter(func(feature): return feature.kind == "bus_stop")[0]
	var terminal = _world._features.filter(func(feature): return feature.kind == "bus_terminal")[0]
	_tool(Action.BUS)
	_stroke([Vector2(170, 373)])
	var bus = _world._cars[0]
	_world._refresh_wishes()
	_check(stop.flag >= 0 and terminal.flag >= 0 and stop.flag != terminal.flag, "The terminal has its own pennant colour too")
	var waiting: Array = stop.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(waiting.size() == 2 and waiting.all(func(person): return person.trip_to == terminal and person.wish == "bus%d" % terminal.flag), "People at the stop wish to ride to the terminal")
	var data := Main.WorldStore.capture(_world)
	_check(data.features.filter(func(record): return record.get("flag", -1) >= 0).size() == 2, "Both pennant colours are saved")
	for i in 3000:
		_world._traffic.step(1.0 / 60)
		if bus.waiting_stop == stop: break
	_run_helpers()
	_check(bus.seats.all(func(seat): return seat.load_item != null and seat.load_item.trip_to == terminal), "The waiting people board the bus")
	for i in 4000:
		_world._traffic.step(1.0 / 60)
		_world._helpers._process(1.0 / 60)
		if bus.waiting_stop == terminal: break
	_check(bus.waiting_stop == terminal and _world._helpers._visits.size() == 1, "A bus at the terminal starts a visit")
	var terminal_people: Array = terminal.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty() and child not in waiting)
	_run_helpers()
	_check(waiting.all(func(person): return person.get_parent() == terminal and person.arrived), "At the terminal the passengers get off")
	_check(bus.loading_holds == 0, "The bus is released at the terminal")
	_check(terminal_people.all(func(person): return is_instance_valid(person)), "The people of the terminal stay valid")


func _auto_parking() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	seed(7)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250), Vector2(1100, 600), Vector2(150, 600), Vector2(150, 250)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.PARKING, true)
	_stroke([Vector2(600, 340)])
	var lots: Array = _world._features.filter(func(feature): return feature.kind == "parking")
	if lots.size() != 1:
		_check(false, "A parking lot stands beside the road")
		return
	var lot = lots[0]
	_tool(Action.CAR)
	_stroke([Vector2(300, 263)])
	var car = _world._cars[0]
	var parked_at := -1.0
	var left_at := -1.0
	var saw_drive := false
	var smallest := INF
	for i in 60 * 400:
		_world._traffic.step(1.0 / 60.0)
		_world._parking._process(1.0 / 60.0)
		if car.parked_lot != null and parked_at < 0.0 and not _world._parking._stays.is_empty(): parked_at = i / 60.0
		if car.parked_lot != null and car.road < 0 and not _world._parking._drives.is_empty(): saw_drive = true
		if parked_at >= 0.0 and car.parked_lot == null and car.road >= 0:
			left_at = i / 60.0
			break
	_check(parked_at >= 0.0 and saw_drive, "A passing car turns into the parking lot by itself (after %.0f s)" % parked_at)
	_check(left_at > parked_at + 9.0, "It stays a while and then pulls out (left after %.0f s)" % left_at)
	_check(car.road >= 0 and car.parked_lot == null and not car.auto_parked and not car.stopped, "Back on the road it drives on")
	_check(not lot.occupied(), "A car that parked itself does not keep the lot from being moved")
	# A car that parked by itself is saved as parked and leaves again after loading.
	for i in 60 * 400:
		_world._traffic.step(1.0 / 60.0)
		_world._parking._process(1.0 / 60.0)
		if car.parked_lot != null and car.road < 0 and _world._parking._drives.is_empty(): break
	var data := Main.WorldStore.capture(_world)
	var records: Array = data.cars.filter(func(record): return record.has("parked"))
	_check(not records.is_empty() and records[0].parked.auto == true and Main.WorldStore.validate(data), "A car parked by itself is saved as such")
	Main.WorldStore.restore(_world, data)
	var again = _world._cars[0]
	_check(again.auto_parked and again.parked_lot != null and _world._parking._stays.has(again), "After loading it sits on its stall and will leave again")
	# A hand wins: carrying it away cancels the plan.
	_world._parking._stays[again] = 0.0
	_world._dragged_car = again
	_world._parking._tidy()
	_world._dragged_car = null
	_check(not _world._parking._stays.has(again), "A car taken by hand drops out of the parking plans")



## A car backing out of a lot that sees a vehicle coming returns to its stall and
## tries again later instead of ending up right in front of it.


## A car backing out of a lot that sees a vehicle coming returns to its stall and
## tries again later instead of ending up right in front of it.
func _parking_backout_yields() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.PARKING, true)
	_stroke([Vector2(600, 340)])
	var lots: Array = _world._features.filter(func(feature): return feature.kind == "parking")
	if lots.size() != 1:
		_check(false, "A parking lot stands beside the road for backing out")
		return
	var lot = lots[0]
	var entry: Dictionary = _world._parking.entry_of(lot)
	var car := _spawn_road_car("car", entry.offset - entry.direction * 150.0, entry.direction)
	car.direction = entry.direction
	_world._parking._start_in(car, lot, 0)
	for i in 60 * 10:
		if _world._parking._drives.is_empty(): break
		_world._parking._move(1.0 / 60.0)
	_world._parking._stays[car] = 0.0
	_world._parking._leave(0.1)
	_check(_world._parking._drives.size() == 1 and not _world._parking._drives[0].forward, "A parked car starts backing out onto a free lane")
	_world._parking._move(0.2)
	var coming := _spawn_road_car("bus", entry.offset + entry.direction * 42.0, entry.direction)
	coming.stopped = true
	for i in 300: _world._parking._move(1.0 / 60.0)
	_check(car.parked_lot == lot and car.road < 0 and _world._parking._drives.is_empty() and _world._parking._stays.get(car, INF) <= _world._parking.RETRY_MAX,
		"A bus 42 units ahead during backing out sends the car back onto its stall")
	coming.stopped = false
	var left := false
	for i in 60 * 20:
		_world._traffic.step(1.0 / 60.0)
		_world._parking._process(1.0 / 60.0)
		if car.parked_lot == null and car.road >= 0:
			left = true
			break
	_check(left and _world._traffic._car_gap(car.position, car.rotation, coming, car) >= _world._traffic.TURN_GAP, "Once the lane is free the car pulls out with room to spare")


## A car that ended up closer than physical clearance in front of a waiting bus
## (an old save) drives away; the bus does not close in until the gap is restored.


## A car that ended up closer than physical clearance in front of a waiting bus
## (an old save) drives away; the bus does not close in until the gap is restored.
func _pulled_out_close_ahead() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	var bus := _spawn_road_car("bus", 260.0, 1)
	var car := _spawn_road_car("car", 260.0 + 21.0 + 8.0 + 12.0, 1)
	bus.stopped = false
	bus.speed = 30.0
	var car_offset: float = car.offset
	var bus_offset: float = bus.offset
	var start_gap: float = _world._traffic._car_gap(car.position, car.rotation, bus, car)
	var close: Vector2 = bus.position + Vector2.from_angle(bus.rotation) * 0.5
	_check(not _world._traffic.clear_pose(bus, close, bus.rotation, bus.position, bus.rotation, false, true), "A bus cannot close an already unsafe gap")
	var saved: Vector2 = car.position
	car.position = bus.position
	var drop: Dictionary = _world._traffic.place(saved, 8.0, car)
	_check(drop.is_empty(), "A dragged car cannot be dropped too close to a bus even if its preview overlaps")
	car.position = saved
	var start: Vector2 = car.position
	var bus_start: Vector2 = bus.position
	var smallest := start_gap
	for i in 120:
		_world._traffic.step(1.0 / 60.0)
		smallest = minf(smallest, _world._traffic._car_gap(car.position, car.rotation, bus, car))
	_check(start_gap < _world._traffic.TURN_GAP and car.position.distance_to(start) > 40.0, "A car pressed against the bus behind it drives away (gap was %.1f)" % start_gap)
	_check(smallest >= start_gap - 0.001, "The bus behind never closes in on the car while it pulls away")
	_check(bus.position.distance_to(bus_start) > 1.0, "The bus follows once the gap opens")
	car.position = start
	bus.position = bus_start
	for i in 10: _spawn_road_car("car", 500.0 + i * 35.0, 1)
	car.position = start
	bus.position = bus_start
	_world._traffic._build_spacing_grid()
	_check(_world._traffic._using_spacing_grid, "Spacing grid is active with twelve vehicles")
	var ahead: Vector2 = car.position + Vector2.from_angle(car.rotation)
	var towards: Vector2 = bus.position + Vector2.from_angle(bus.rotation)
	_check(_world._traffic.clear_pose(car, ahead, car.rotation, car.position, car.rotation, false, true), "Grid allows an unsafe gap to grow during driving")
	_check(not _world._traffic.clear_pose(bus, towards, bus.rotation, bus.position, bus.rotation, false, true), "Grid rejects a shrinking unsafe gap")
	var saved_position: Vector2 = car.position
	car.position = bus.position
	_check(_world._traffic.place(saved_position, 8.0, car).is_empty(), "Grid rejects a dragged car dropped too close")
	car.position = saved_position
	_world._traffic._clear_spacing_grid()
	car.offset = car_offset
	bus.offset = bus_offset
	_world._traffic._bind(car)
	_world._traffic._bind(bus)
	car.pose()
	bus.pose()
	car.speed = 0.0
	bus.speed = 30.0
	var grid_start: Vector2 = car.position
	var grid_gap: float = _world._traffic._car_gap(car.position, car.rotation, bus, car)
	var grid_smallest := grid_gap
	for i in 120:
		_world._traffic.step(1.0 / 60.0)
		grid_smallest = minf(grid_smallest, _world._traffic._car_gap(car.position, car.rotation, bus, car))
	_check(car.position.distance_to(grid_start) > 40.0 and grid_smallest >= grid_gap - 0.001, "With twelve vehicles the car escapes and the bus does not close the unsafe gap")


## A road car that a road erase left off the road (road < 0, no parking lot) is no obstacle for the cars
## still driving: they drive past it in the list and in the grid mode. A car parked in or leaving a lot
## (parked_lot set) still holds back the traffic behind it.


## A road car that a road erase left off the road (road < 0, no parking lot) is no obstacle for the cars
## still driving: they drive past it in the list and in the grid mode. A car parked in or leaving a lot
## (parked_lot set) still holds back the traffic behind it.
func _detached_cars_are_not_obstacles() -> void:
	await _fresh()
	for grid in [false, true]:
		for parked in [false, true]:
			var mode := "grid" if grid else "list"
			await _fresh()
			_world._traffic.set_process(false)
			_world._parking.set_process(false)
			_tool(Action.ROAD)
			_stroke([Vector2(150, 250), Vector2(1100, 250)])
			var driver := _spawn_road_car("car", 300.0, 1)
			var left := _spawn_road_car("car", 420.0, 1)
			driver.speed = 30.0
			var lot := Node2D.new()
			left.road = -1
			left.edge = -1
			left.turn = {}
			left.stopped = true
			left.speed = 0.0
			if parked: left.parked_lot = lot
			if grid: _world._traffic._build_spacing_grid()
			else: _world._traffic._clear_spacing_grid()
			var furthest: float = driver.offset
			for i in 360:
				_world._traffic.step(1.0 / 60.0)
				furthest = maxf(furthest, driver.offset)
			if parked:
				_check(furthest < 420.0 - 2.0, "%s: a car parked or leaving a lot still holds back the traffic behind it (furthest %.1f)" % [mode, furthest])
			else:
				_check(furthest > 420.0 + 40.0 and driver.wait_seconds < 1.0, "%s: a car drives past a road car that a road erase left off the road (furthest %.1f)" % [mode, furthest])
			left.parked_lot = null
			lot.free()


func _turn_separating_then_closing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	var car := _spawn_road_car("car", 300.0, 1)
	var other := _spawn_road_car("bus", 500.0, 1)
	other.stopped = true
	var origin: Vector2 = car.position
	var plan := {"points": PackedVector2Array([origin + Vector2(5, 0), origin + Vector2(40, 0), origin + Vector2(70, 10), origin + Vector2(0, 10)])}
	var curve = car.curve_from(plan.points)
	var length: float = curve.get_baked_length()
	var steps := ceili(length / 4.0)
	var found := false
	for x in range(-40, 81, 4):
		if found: break
		for y in range(-40, 101, 4):
			other.position = origin + Vector2(x, y)
			other.rotation = 0.0
			var initial: float = _world._traffic._car_gap(origin, car.rotation, other, car)
			if initial >= _world._traffic.TURN_GAP: continue
			var before := initial
			var all_above := true
			var closes := false
			for i in steps + 1:
				var pose: Transform2D = curve.sample_baked_with_rotation(length * i / steps)
				var gap: float = _world._traffic._car_gap(pose.origin, pose.get_rotation(), other, car)
				if gap <= initial + 0.0001: all_above = false
				if gap < _world._traffic.TURN_GAP and gap <= before + 0.0001: closes = true
				before = gap
			if all_above and closes:
				found = true
				break
	_check(found, "Turn fixture grows then shrinks an unsafe gap while staying above the initial gap")
	if found: _check(not _world._traffic._maneuver_clear(car, plan), "Turn planning rejects a closing step that driving would refuse")


func _turn_safe_clearance() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	var car := _spawn_road_car("car", 300.0, 1)
	var other := _spawn_road_car("bus", 500.0, 1)
	other.stopped = true
	var origin: Vector2 = car.position
	var plan := {"points": PackedVector2Array([origin + Vector2(5, 0), origin + Vector2(40, 0), origin + Vector2(70, 10), origin + Vector2(0, 10)])}
	var curve = car.curve_from(plan.points)
	var length: float = curve.get_baked_length()
	var steps := ceili(length / 4.0)
	other.position = origin + Vector2(-48, 4)
	other.rotation = 0.0
	var initial: float = _world._traffic._car_gap(origin, car.rotation, other, car)
	var before := initial
	var safe := true
	var closes := false
	var driving_clear := true
	var previous: Vector2 = car.position
	var previous_angle: float = car.rotation
	car.turn = {"distance": 0.0}
	for i in steps + 1:
		var pose: Transform2D = curve.sample_baked_with_rotation(length * i / steps)
		var gap: float = _world._traffic._car_gap(pose.origin, pose.get_rotation(), other, car)
		if not _world._traffic.clear_pose(car, pose.origin, pose.get_rotation(), previous, previous_angle, false, true): driving_clear = false
		previous = pose.origin
		previous_angle = pose.get_rotation()
		if gap < _world._traffic.TURN_GAP or (gap < _world._traffic.TURN_GAP + 1 and gap < initial - 0.0001): safe = false
		if gap >= _world._traffic.TURN_GAP and gap < _world._traffic.TURN_GAP + 1 and gap < before - 0.0001: closes = true
		before = gap
	car.turn = {}
	_check(initial >= 19.0 and initial < 20.0 and safe and closes and driving_clear, "Turn stays driveable while its gap decreases in the 19 to 20 band")
	_check(_world._traffic._maneuver_clear(car, plan), "Turn planning accepts a safe decrease above physical clearance")


func _fuel_station() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.FUEL, true)
	_stroke([Vector2(600, 600)])
	_check(_world._features.filter(func(feature): return feature.kind == "fuel").is_empty(), "A filling station far from any road is not placed")
	_stroke([Vector2(600, 285)])
	var stations: Array = _world._features.filter(func(feature): return feature.kind == "fuel")
	if stations.size() != 1:
		_check(false, "A filling station stands beside the road")
		return
	var station = stations[0]
	var entry: Dictionary = _world._parking.entry_of(station)
	_check(not entry.is_empty() and station.global_position.distance_to(entry.position) > 30.0 and station.global_position.distance_to(entry.position) < 40.0, "It stands beside the nearest lane")
	_check(absf(angle_difference(station.rotation, entry.rotation)) < 0.05, "Its bays face the way that lane drives")
	var road_edge: float = Main.Roads.Art.SHOULDER * 0.5 - station.RoadNetwork.LANE_OFFSET - station.SIDE
	var heading: float = station.rotation
	for turn in [0.0, PI * 0.25, PI * 0.5, PI]:
		station.rotation = heading + turn
		var projected_edge: float = station.map_canopy().position.y + minf(0.0, station._up(station.CANOPY_HEIGHT + station.CANOPY_THICKNESS).y)
		_check(projected_edge > road_edge, "The map canopy clears the road shoulder at heading %.2f" % station.rotation)
	station.rotation = heading
	for slot in station.STALL_COUNT:
		_tap_world(station.to_global(station.pump_base(slot) + station._up(station.PUMP_HEIGHT * 0.5)), true)
		_check(station._reacting_pump == slot, "Tapping pump %d starts its own hose animation (active: %d)" % [slot, station._reacting_pump])
	Support.settle_animations(self)
	_check(station._reacting_pump == -1, "The pump and attendant return to rest")
	# The far bay is used first, the near one only behind a car in the far bay.
	var park = _world._parking
	_check(park._free_stall(station) == 0, "A car first drives to the far bay")
	_tool(Action.CAR)
	_stroke([Vector2(300, 263)])
	_tool(Action.CAR)
	_stroke([Vector2(420, 263)])
	var first = _world._cars[0]
	var second = _world._cars[1]
	_world._parking._start_in(first, station, 0)
	_check(park._free_stall(station) == 1, "The next car goes to the near bay")
	_world._parking._start_in(second, station, 1)
	_check(park._free_stall(station) == -1, "With both bays taken nobody drives in")
	first.mud = 0.6
	var touched := func() -> int:
		var posts: Array = station.POSTS.map(func(post): return station.to_global(post))
		var count := 0
		for car in [first, second]:
			for post in posts: count += int(Main.RoadCar.Art.BODY_BOUNDS.grow(2.0).has_point(car.to_local(post)))
		return count
	var touches := 0
	for i in 60 * 20:
		park._move(1.0 / 60.0)
		_world._car_wash.step(1.0 / 60.0, null)
		touches += touched.call()
	_check(touches == 0, "On the way in no car goes through a post of the roof")
	_check(first.mud == 0.0 and first.foam == 0.0 and second.mud == 0.0 and second.foam == 0.0, "A dirty car is washed while it stands at its pump")
	_check(first.global_position.distance_to(station.stall_pose(0).position) < 1.0 and second.global_position.distance_to(station.stall_pose(1).position) < 1.0, "Both cars stand in their bays")
	_check(park._stays.has(first) and park._stays.has(second) and park._stays[first] >= park.FUEL_STAY_MIN - 0.01 and park._stays[first] <= park.FUEL_STAY_MAX + 0.01, "A stop at a pump is short")
	var exposed_pump: Vector2 = station.to_global(station.pump_base(0) + station._up(2.0))
	_tap_world(exposed_pump, true)
	_check(station._reacting_pump == 0, "Touching the visible part of a pump beside a car animates the hose")
	Support.settle_animations(self)
	_tap_world(first.global_position, true)
	_check(station._reacting_pump == -1 and park._stays.has(first), "Touching the car keeps its own tap and planned departure")
	_check(not _world._toolbar._play_notice.visible, "A car that will leave itself gives no instruction to carry it back")
	_check(not station.occupied(), "Cars that stopped by themselves do not keep the station from being moved")
	# The car in the near bay waits for the one in front of it.
	park._stays[second] = 0.0
	park._leave(0.5)
	_check(park._stays.has(second) and park._drives.is_empty(), "The near car waits while the far bay is taken")
	# The far car drives on along the lane, ahead of the station.
	park._stays[first] = 0.0
	park._leave(0.5)
	_check(park._drives.size() == 1 and park._drives[0].get("leave", false), "The far car pulls out")
	touches = 0
	for i in 60 * 12:
		park._move(1.0 / 60.0)
		touches += touched.call()
	_check(touches == 0, "Nor on the way out")
	_check(first.parked_lot == null and first.road >= 0 and first.direction == entry.direction and (first.offset - entry.offset) * entry.direction > 20.0, "It drives on ahead of the station the same way")
	# Saved and loaded: the station and the car in it.
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.features.any(func(record): return record.kind == "fuel"), "A world with a filling station is saved and valid")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	var loaded: Array = _world._features.filter(func(feature): return feature.kind == "fuel")
	_check(loaded.size() == 1 and loaded[0].has_method("stall_pose"), "The station comes back after loading")
	var stalled: Array = _world._cars.filter(func(car): return car.parked_lot != null)
	_check(stalled.size() == 1 and stalled[0].auto_parked and _world._parking._stays.has(stalled[0]), "A car at a pump is back in its bay and will drive on")
	# Carried by hand: a car can be put to a pump and stays there.
	var spare = _world._cars.filter(func(car): return car.parked_lot == null)
	if not spare.is_empty():
		var pose: Dictionary = _world._stall_for(loaded[0].stall_pose(0).position, spare[0])
		_check(not pose.is_empty() and pose.lot == loaded[0], "A carried car is offered the bay of the station")
	# The old preview and the tool menu know the new kind.
	_check(Main.Toolbar.FEATURE_ACTIONS.get(Action.FUEL) == "fuel" and (Main.Toolbar.group_of(Action.FUEL) == Action.ROADS), "The road menu offers the filling station")
	await _fresh()
	_tool(Action.TRACK)
	_stroke([Vector2(530, 150), Vector2(530, 530)])
	_stroke([Vector2(720, 327), Vector2(1080, 327)])
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1130, 250)])
	_check(_world._roads.crossings.size() == 1, "The road crosses the first track")
	for at in [Vector2(415, 285), Vector2(655, 218), Vector2(875, 288)]:
		_tool(Action.FUEL)
		_stroke([at])
	_check(_world._features.all(func(feature): return feature.kind != "fuel"), "A crossing in the driveway and a parallel track under the station block placement")
	_tool(Action.FUEL)
	_stroke([Vector2(875, 218)])
	_check(_world._features.any(func(feature): return feature.kind == "fuel"), "The opposite roadside is available once the station clears the crossing")


## A dirty car that drove to the pump by itself leaves it clean, also after the shortest
## stop and with a free road; a wash that cannot go on does not hold it.
func _fuel_wash_stay() -> void:
	for case in ["clean", "dirty", "rain", "carried"]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._parking.set_process(false)
		_world._weather = "clear"
		_tool(Action.ROAD)
		_stroke([Vector2(150, 250), Vector2(1100, 250)])
		_tool(Action.FUEL)
		_stroke([Vector2(600, 285)])
		_tool(Action.CAR)
		_stroke([Vector2(420, 263)])
		var car = _world._cars[0]
		var station = _world._features[-1]
		var park = _world._parking
		car.mud = 0.0 if case == "clean" else 1.0
		if case == "rain": _world._weather = "rain"
		park._start_in(car, station, 0)
		var stood := 0.0
		var there := false
		for i in 60 * 60:
			park._process(1.0 / 60.0)
			_world._car_wash.step(1.0 / 60.0, null)
			if park._stays.has(car):
				if not there: park._stays[car] = park.FUEL_STAY_MIN
				there = true
				stood += 1.0 / 60.0
				# The child lifts the station in the middle of the wash.
				if case == "carried" and stood > 4.0: _world._feature_original = station
			elif there: break
		_check(there and not park._drives.is_empty() and park._drives[0].get("leave", false), "A %s car leaves the pump (stood %.1f s)" % [case, stood])
		if case == "clean": _check(stood < 6.6, "A clean car stays no longer than before (%.1f s)" % stood)
		elif case == "carried": _check(car.mud > 0.0 and stood < 6.6, "A wash that ended does not hold the car (%.1f s)" % stood)
		else: _check(car.mud == 0.0 and car.foam == 0.0 and stood < 12.0, "After the shortest stop it is clean (%s, %.2f, %.1f s)" % [case, car.mud, stood])
		_world._feature_original = null
	_world._weather = "clear"


func _speed_levels() -> void:
	_world._traffic.set_process(false)
	var car = _world._cars[0]
	var id: int = car.get_instance_id()
	_check(_world.vehicle_speed_level(id) == 2 and car.speed_scale == 1.0, "A vehicle starts at the normal pace")
	_check(_world.request_vehicle_speed(id, 1) and _world.vehicle_speed_level(id) == 3 and is_equal_approx(car.speed_scale, 1.5), "A vehicle can be made faster one step")
	_check(_world.request_vehicle_speed(id, 1) and not _world.request_vehicle_speed(id, 1) and _world.vehicle_speed_level(id) == 4, "The fastest pace is the end of the range")
	car.stopped = false
	car.speed = 0.0
	for i in 120: _world._traffic.step(0.05)
	var fast: float = car.speed
	_check(fast > Main.RoadCar.MAX_SPEED * 1.5, "The faster car really exceeds the original top speed")
	for i in 4: _world.request_vehicle_speed(id, -1)
	_check(_world.vehicle_speed_level(id) == 0, "Four steps down reach the slowest pace")
	for i in 120: _world._traffic.step(0.05)
	_check(car.speed < Main.RoadCar.MAX_SPEED * 0.6, "The slowed car settles below the original top speed")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and is_equal_approx(float(data.cars[0].speed_scale), 0.5), "The chosen pace is saved with the car")
	_world.request_vehicle_speed(id, 1)
	Main.WorldStore.restore(_world, data)
	_check(is_equal_approx(_world._cars[-1].speed_scale, 0.5) and is_equal_approx(_world._cars[0].speed_scale, 0.75), "The saved pace returns after loading")


func _bus_terminals() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(120, 360), Vector2(700, 360)])
	_tool(Action.BUS_TERMINAL)
	_stroke([Vector2(400, 360)])
	_check(_world._features.is_empty(), "Terminal refuses middle of road")
	_stroke([Vector2(700, 360)])
	_check(_world._features.size() == 1, "Road tool places terminal at free end")
	if _world._features.size() != 1: return
	var terminal = _world._features[0]
	_check(terminal.kind == "bus_terminal" and terminal.road == 0 and terminal.direction == 1 and _world._cargo.size() == 2, "Terminal binds to road and supplies two passengers")
	var roads: Array = _world._roads.paths.duplicate()
	_tool(Action.ROAD)
	_stroke([Vector2(700, 360), Vector2(1080, 360)])
	_check(_world._roads.paths == roads, "Road cannot extend through terminal")
	_tool(Action.ROAD)
	_stroke([Vector2(560, 120), Vector2(640, 250), Vector2(695, 358)])
	var joined := false
	for path in _world._roads.paths:
		if path.size() > 2 and absf(path[-1].y - 360) < 2.0 and path[-1].x < 700 - 80 and path[-1].x > 500: joined = true
	_check(joined and _world._roads.paths.size() == roads.size() + 1 and terminal.road == 0, "Road drawn to the terminal joins the approach before it and leaves the terminal free")
	_world._roads.replace(roads)
	_world._roads.erase(Vector2(100, 360), Vector2(560, 360), 64)
	_tool(Action.ROAD)
	_stroke([Vector2(450, 150), Vector2(560, 300), Vector2(626, 360)])
	var reconnected := false
	for path in _world._roads.paths:
		if path.size() > 2 and (path[-1].distance_to(Vector2(700, 360)) < 2.0 or path[0].distance_to(Vector2(700, 360)) < 2.0) and Main.Streams.length(path) > 300.0: reconnected = true
	_check(reconnected, "Road joins the short stub left of a terminal without turning it red")
	_world._roads.replace(roads)
	_tool(Action.TRACK)
	_stroke([Vector2(820, 160), Vector2(820, 560)])
	_check(_world._tracks.is_empty(), "Railway cannot cut through terminal loop")
	_tool(Action.BUS)
	_stroke([Vector2(350, 373)])
	_check(_world._cars.size() == 1, "Bus is placed for terminal journey")
	if _world._cars.size() != 1: return
	var bus = _world._cars[0]
	for i in 1500:
		_world._traffic.step(1.0 / 60)
		if bus.dwell_remaining > 0: break
	_check(bus.dwell_remaining > 0 and bus.waiting_stop == terminal and bus.turn.get("terminal", false) and bus.position.distance_to(terminal.to_global(Vector2(210, 0))) < 1, "Bus follows loop and stops at outer shelter")
	_check(bus.can_board() and terminal.occupied(), "Loop berth accepts boarding and keeps terminal occupied")
	var clear_portraits := true
	var portrait := Rect2(-14, -23, 30, 45)  # Person art, hair and shadow, always upright.
	for angle in range(0, 360, 15):
		var frame := Transform2D(deg_to_rad(angle), Vector2.ZERO)
		var body := PackedVector2Array()
		for point in [Vector2(-30, -16), Vector2(32, -16), Vector2(32, 16), Vector2(-30, 16)]:
			body.append(frame * (Vector2(210, 0) + point.rotated(-PI * 0.5)))
		var portraits: Array[Rect2] = []
		for spot in terminal.SEATS:
			var bounds := Rect2(frame * spot + portrait.position, portrait.size)
			var outline := PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)])
			clear_portraits = clear_portraits and Geometry2D.intersect_polygons(body, outline).is_empty() and terminal.platform_hit_test(terminal.to_global(spot))
			portraits.append(bounds)
		clear_portraits = clear_portraits and not portraits[0].intersects(portraits[1])
	_check(clear_portraits, "Waiting portraits clear bus and each other on platform at every terminal heading")
	_world._cargo[0].position = terminal.LEGACY_SEATS[0]
	_world._cargo[1].position = terminal.LEGACY_SEATS[1]
	terminal.rebind([])
	_check(_world._cargo[0].position == terminal.SEATS[0] and _world._cargo[1].position == terminal.SEATS[1], "Legacy waiting positions move away from bus")
	var hand_position: Vector2 = terminal.SEATS[1] + Vector2(3, 4)
	_world._cargo[1].position = hand_position
	terminal.rebind([])
	_check(_world._cargo[1].position == hand_position, "Rebinding preserves hand-placed passengers")
	var before: Transform2D = terminal.transform
	_tool(Action.HAND)
	_stroke([terminal.to_global(Vector2(126, 0)), Vector2(120, 360)])
	_check(terminal.transform == before, "Occupied terminal cannot move away from bus")
	_stroke([terminal.to_global(Vector2(126, 0)), _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())])
	_check(terminal in _world._features and _world._active_index == -1, "Occupied terminal refuses trash drop and releases pointer")
	_world._roads.erase(Vector2(600, 360), Vector2(600, 360), 64)
	_check(_world._roads.paths == roads, "Occupied loop protects its return road")
	var person = _world._cargo[0]
	_stroke([person.global_position, bus.seats[0].global_position])
	Support.settle_animations(self)
	_check(bus.seats[0].load_item == person, "Passenger boards at loop berth")
	var saved := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(saved), "Save validates a loaded bus midway through multi-segment loop")
	var invalid: Dictionary = saved.duplicate(true)
	invalid.cars[0].turn.stop_at = -10
	_check(not Main.WorldStore.validate(invalid), "Invalid terminal stop offset is rejected")
	await _fresh()
	Main.WorldStore.restore(_world, saved)
	_world._traffic.set_process(false)
	bus = _world._cars[0]
	terminal = _world._features[0]
	_check(bus.stopped and terminal.occupied() and bus.seats[0].load_item != null and bus.position.distance_to(terminal.to_global(Vector2(210, 0))) < 1, "Reload preserves loop pose and passengers parked")
	bus.stopped = false
	var released := false
	for i in 900:
		_world._traffic.step(1.0 / 60)
		if bus.turn.is_empty() and bus.direction == -1 and bus.position.x < 610:
			released = true
			break
	_check(released and bus.road == 0 and absf(bus.position.y - 347) < 1, "Bus returns to correct opposite lane without teleporting")
	bus.stopped = true
	_tool(Action.BUS_TERMINAL)
	_stroke([terminal.to_global(Vector2(126, 0)), Vector2(120, 360)])
	_check(terminal.position.distance_to(Vector2(120, 360)) < 1 and terminal.direction == -1, "Empty terminal moves to opposite road end and rotates with it")
	_world._undo_last_track()
	_check(terminal.position.distance_to(Vector2(700, 360)) < 1 and terminal.road == 0, "Undo restores terminal road binding")
	_world._redo_last_action()
	_check(terminal.direction == -1, "Redo restores reversed terminal")
	_world._roads.erase(Vector2(120, 360), Vector2(120, 360), 70)
	if _world._traffic.dirty: _world._traffic.reconcile()
	_check(terminal.road == -1 and _world._cars.size() == 1 and bus.seats[0].load_item != null, "Removed idle approach leaves detached terminal and keeps passengers")
	var old := Main.WorldStore.capture(_world)
	old.version = 26
	old.features = []
	old.cargo = old.cargo.filter(func(item): return item.parent != "bus_stop")
	_check(Main.WorldStore.validate(Main.WorldStore._upgrade(old)), "Previous save version still migrates")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(120, 360), Vector2(700, 360)])])
	_world._traffic.reconcile()
	terminal = Main.BusTerminal.new()
	terminal.world = _world
	_world.add_child(terminal)
	terminal.place_near(Vector2(700, 360))
	_world._features.append(terminal)
	_world._traffic.adopt_network()
	_tool(Action.BUS)
	_world._place_car(Vector2(580, 373))
	_world._place_car(Vector2(390, 373))
	var returned := {}
	var smooth := true
	var separated := true
	for i in 3600:
		var positions: Array = _world._cars.map(func(car): return car.position)
		_world._traffic.step(1.0 / 60)
		for j in _world._cars.size():
			var car = _world._cars[j]
			smooth = smooth and car.position.distance_to(positions[j]) < 3
			if car.direction == -1 and car.turn.is_empty() and car.position.x < 610: returned[car] = true
		if _world._cars.size() == 2: separated = separated and _world._traffic._car_gap(_world._cars[0].position, _world._cars[0].rotation, _world._cars[1], _world._cars[0]) >= 17.9
		if returned.size() == 2: break
	_check(returned.size() == 2 and smooth and separated, "Two buses queue, stop and return smoothly without overlap or deadlock")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(120, 360), Vector2(700, 360)])])
	_world._traffic.reconcile()
	terminal = Main.BusTerminal.new()
	terminal.world = _world
	_world.add_child(terminal)
	terminal.place_near(Vector2(700, 360))
	_world._features.append(terminal)
	_world._traffic.adopt_network()
	_tool(Action.BUS)
	_world._place_car(Vector2(560, 373))
	_tool(Action.CAR)
	_world._place_car(Vector2(380, 373))
	var waiting_bus = _world._cars[0]
	var following_car = _world._cars[1]
	var entered_behind := false
	var car_left := false
	var apart := true
	for i in 3600:
		_world._traffic.step(1.0 / 60)
		if waiting_bus.dwell_remaining > 0 and following_car.turn.get("terminal", false): entered_behind = true
		apart = apart and _world._traffic._car_gap(waiting_bus.position, waiting_bus.rotation, following_car, waiting_bus) >= 17.9
		if following_car.direction == -1 and following_car.turn.is_empty() and following_car.position.x < 610:
			car_left = true
			break
	_check(entered_behind and car_left and apart, "Car drives into the terminal loop and waits behind the loading bus instead of outside")
	await _fresh()
	_world._traffic.set_process(false)
	var hairpin := PackedVector2Array([Vector2(100, 300), Vector2(400, 300)])
	for i in range(1, 24):
		var turn_angle := -PI * 0.5 + PI * i / 24.0
		hairpin.append(Vector2(400, 340) + Vector2(cos(turn_angle), sin(turn_angle)) * 40.0)
	hairpin.append_array([Vector2(400, 380), Vector2(100, 380)])
	_world._roads.replace([hairpin])
	_world._traffic.reconcile()
	_tool(Action.BUS)
	_world._place_car(Vector2(330, 313))
	_tool(Action.CAR)
	_world._place_car(Vector2(330, 367))
	for vehicle in _world._cars: vehicle.stopped = false
	var longest_wait := 0.0
	for i in 1800:
		_world._traffic.step(1.0 / 60)
		for vehicle in _world._cars: longest_wait = maxf(longest_wait, vehicle.wait_seconds)
	_check(longest_wait < 3.0, "Oncoming bus and car pass in a tight bend without stopping each other")
	# A junction in the bend splits it into several sections; the rule follows the road, not the section.
	var first = _world._cars[0]
	var second = _world._cars[1]
	var pose_before := [first.road, first.edge, first.offset, first.direction, second.road, second.edge, second.offset, second.direction]
	first.road = 0
	second.road = 0
	first.edge = 0
	second.edge = 1
	first.offset = 200.0
	second.offset = 260.0
	first.direction = 1
	second.direction = -1
	var across: bool = _world._traffic._oncoming(first, second)
	second.offset = 600.0
	var far: bool = _world._traffic._oncoming(first, second)
	second.offset = 260.0
	second.road = 1
	var other_road: bool = _world._traffic._oncoming(first, second)
	_check(across and not far and not other_road, "Opposite vehicles ignore each other across sections of one road but not far apart or on another road")
	first.road = pose_before[0]; first.edge = pose_before[1]; first.offset = pose_before[2]; first.direction = pose_before[3]
	second.road = pose_before[4]; second.edge = pose_before[5]; second.offset = pose_before[6]; second.direction = pose_before[7]
	await _terminal_exit_queue()


func _terminal_exit_queue() -> void:
	# Reduce the Town and Generated stalls to just one road, its terminal and the
	# cars at the exit. Preserve the slight lane/loop angle and the map coordinates.
	var cases := [
		{"name": "Town", "incoming": -1, "front_progress": 38.49861, "turn_distances": [584.00278, 535.15226],
			"path": PackedVector2Array([Vector2(-30.4, 676.12), Vector2(-19.438, 669.785), Vector2(-8.358, 663.387),
			Vector2(2.923, 656.886), Vector2(14.445, 650.284), Vector2(26.202, 643.63), Vector2(38.168, 637.022),
			Vector2(50.32, 630.605), Vector2(62.656, 624.561), Vector2(90, 613), Vector2(200, 602), Vector2(650, 601)])},
		{"name": "Generated", "incoming": 1, "front_progress": 34.83056, "turn_distances": [580.32778],
			"path": PackedVector2Array([Vector2(1938.02, -2574.139), Vector2(1378.02, -2573.803), Vector2(1364.02, -2573.795),
			Vector2(1350.02, -2573.786), Vector2(1339.31, -2573.78)])},
	]
	# Cars and buses just past the exit on the curving Town road, the turning pair still in the terminal.
	for past in [["bus", 28.0], ["car", 28.0], ["car", 34.0], ["bus", 34.0]]:
		cases.append({"name": "Town %s %.0f px past the exit" % [past[0], past[1] - 26.0], "incoming": -1, "front_kind": past[0], "front_progress": past[1], "turn_distances": [584.00278, 535.15226], "path": cases[0].path})
	for fixture in cases:
		await _fresh()
		var traffic := _world._traffic
		traffic.set_process(false)
		var path: PackedVector2Array = fixture.path
		_world._roads.replace([path])
		var terminal := Main.BusTerminal.new()
		terminal.world = _world
		_world.add_child(terminal)
		var incoming: int = fixture.incoming
		var placed := terminal.place_near(path[0] if incoming < 0 else path[-1])
		_check(placed, "%s terminal fits the exit queue fixture" % fixture.name)
		if not placed: continue
		_world._features.append(terminal)
		var length: float = _world._roads.network.edges[0].length
		var merge := 26.0 if incoming < 0 else length - 26.0
		var front_offset: float = fixture.front_progress if incoming < 0 else length - fixture.front_progress
		var front := _junction_car(0, front_offset, -incoming, fixture.get("front_kind", "car"))
		var turning := _junction_car(0, merge, incoming)
		var cars := [front, turning]
		if fixture.turn_distances.size() > 1: cars.append(_junction_car(0, merge, incoming, "bus"))
		traffic.adopt_network()
		var end_edge: Dictionary = _world._roads.network.edges[turning.edge]
		var plan: Dictionary = traffic._plan(turning, end_edge.from if incoming < 0 else end_edge.to, 26.0)
		for i in range(1, cars.size()):
			var car: Node2D = cars[i]
			car.turn = plan.duplicate(true)
			car.turn.distance = fixture.turn_distances[i - 1]
			car.turn.served = i == 2
			car.turn_curve = Main.RoadCar.curve_from(plan.points)
		traffic.adopt_network()
		# A vehicle being placed beside a car turning in the terminal is refused, not a crash or a bypassed check.
		var placed_beside: bool = not traffic._clear_cars(null, turning.position, turning.rotation, traffic.TURN_GAP, turning.position, turning.rotation, true, true, true)
		_check(placed_beside, "%s new vehicle placed on a car turning in the terminal is refused without a null car" % fixture.name)
		var cleared := {}
		var smallest_gap := INF
		var largest_step := 0.0
		# Cars may start closer than the clearance; they must never close in further.
		var start_gap := INF
		for i in cars.size():
			for j in range(i + 1, cars.size()):
				start_gap = minf(start_gap, traffic._car_gap(cars[i].position, cars[i].rotation, cars[j], cars[i]))
		for frame in 360:
			var before := cars.map(func(car): return car.position)
			traffic.step(1.0 / 60)
			for i in cars.size():
				var car: Node2D = cars[i]
				largest_step = maxf(largest_step, car.position.distance_to(before[i]))
				if car.turn.is_empty() and car.direction == -incoming and (car.offset - merge) * car.direction > 100.0:
					if not cleared.has(car): cleared[car] = frame
				for j in range(i + 1, cars.size()):
					smallest_gap = minf(smallest_gap, traffic._car_gap(car.position, car.rotation, cars[j], car))
			if cleared.size() == cars.size(): break
		_check(cleared.keys() == cars and _world._cars.size() == cars.size() and smallest_gap >= minf(traffic.TURN_GAP, start_gap) - 0.01 and largest_step < 3.0,
			"%s terminal exit empties in order with full clearance and continuous motion (cleared %d/%d, gap %.2f from start %.2f, step %.2f)" % [fixture.name, cleared.size(), cars.size(), smallest_gap, start_gap, largest_step])


func _boats() -> void:
	await _fresh()
	await preload("res://tests/boat_checks.gd").run(self)


func _buses_and_stops() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(600, 410)])
	if _world._features.is_empty():
		_check(false, "Road menu places a roadside bus stop")
		return
	var stop = _world._features[0]
	_check(stop.kind == "bus_stop" and stop.road == 0 and stop.direction == 1 and _world._cargo.size() == 2, "Road menu places bound bus stop with two waiting people")
	var stop_people: Array = _world._cargo.filter(func(item): return item.is_person)
	_check(stop_people.size() == 2 and stop_people[0].look == PersonLooks.look_for_seed_v1(0)
		and stop_people[1].look == PersonLooks.look_for_seed_v1(1) and _world.look_counter == 2,
		"Bus stop waiting people take the first two deterministic looks")
	_tool(Action.BUS)
	_mouse(true, _screen(Vector2(300, 363)))
	_check(_world._placement_preview.kind == "bus" and _world._placement_preview.plan.valid, "Held bus tool previews whole bus on the lane")
	_mouse(false, _screen(Vector2(300, 363)))
	if _world._cars.is_empty():
		_check(false, "Bus can be placed on road")
		return
	var bus = _world._cars[0]
	_check(bus.kind == "bus" and bus.seats.size() == 2 and _world._tool == Action.HAND, "Bus has two passenger places and returns to hand mode")
	for i in 400:
		_world._traffic.step(1.0 / 60)
		if bus.dwell_remaining > 0: break
	_check(bus.dwell_remaining > 9.9 and absf(bus.offset - stop.dock_offset) < 0.1 and bus.can_board(), "Bus brakes at a stop on its side and starts ten-second wait")
	var parked: Vector2 = bus.position
	_world._traffic.step(0.25)
	_check(bus.position == parked and bus.dwell_remaining < 10, "Stop timer runs without moving bus")
	_world.simulation_paused = true
	var timer: float = bus.dwell_remaining
	_world._traffic.step(0.25)
	_check(bus.dwell_remaining == timer, "Game pause freezes bus stop timer")
	_world.simulation_paused = false
	var person = _world._cargo[0]
	var waiting_look: int = person.look
	var waiting_counter: int = _world.look_counter
	_stroke([person.global_position, bus.seats[0].global_position])
	Support.settle_animations(self)
	_check(bus.seats[0].load_item == person and person.get_parent() == bus.seats[0], "Waiting passenger can be carried into bus")
	_check(person.look == waiting_look and _world.look_counter == waiting_counter,
		"Boarding a bus keeps the passenger's look and the world counter")
	_world._undo_last_track()
	_check(person.get_parent() == stop and bus.seats[0].load_item == null and bus.dwell_remaining == timer, "Undo boarding restores waiting passenger and remaining bus wait")
	_check(person.look == waiting_look and _world.look_counter == waiting_counter,
		"Leaving a bus keeps the passenger's look and the world counter")
	_world._redo_last_action()
	_check(bus.seats[0].load_item == person, "Redo boarding restores same passenger and bus seat")
	bus.stopped = true
	person = _world._cargo[1]
	_stroke([person.global_position, bus.seats[1].global_position])
	Support.settle_animations(self)
	_check(bus.seats.all(func(seat): return seat.load_item != null), "Second passenger fills bus")
	_check(not _world._person_placement(bus.position).valid, "Full bus refuses another passenger instead of leaving one on its roof")
	_mouse(true, _screen(person.global_position))
	_check(bus.loading_holds == 1, "Picking up bus passenger holds vehicle for loading")
	_motion_world(Vector2(850, 500))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(850, 500)))
	Support.settle_animations(self)
	_check(bus.loading_holds == 0 and bus.seats[1].load_item == person, "Cancelled passenger drag restores seat and releases loading hold")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_mouse(true, _screen(person.global_position))
	_motion_world(stop.to_global(Main.BusStop.SEATS[0]))
	_mouse(false, _screen(stop.to_global(Main.BusStop.SEATS[0])))
	Support.settle_animations(self)
	_check(person.get_parent() == stop and bus.seats[1].load_item == null and bus.loading_holds == 0, "Passenger can be returned to bus stop platform")
	_tool(Action.TRACK)
	_stroke([Vector2(200, 150), Vector2(1000, 150)])
	_tool(Action.TRAIN)
	_stroke([Vector2(450, 150)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	var traveller = bus.seats[0].load_item
	_stroke([traveller.global_position, train.cars[1].global_position])
	Support.settle_animations(self)
	_check(train.cars[1].load_item == traveller and bus.seats[0].load_item == null and bus.loading_holds == 0, "Passenger transfers freely from bus to a train wagon")
	_world._undo_last_track()
	_check(bus.seats[0].load_item == traveller and train.cars[1].load_item == null, "Undo transfer restores bus seat and clears train wagon")
	bus.stopped = false
	bus.dwell_remaining = 0.15
	bus.waiting_stop = stop
	bus.last_stop = stop
	_advance_cars(1)
	_check(bus.position.x > parked.x + 10 and bus.dwell_remaining == 0, "Bus automatically leaves after stop timer expires")
	var opposite_passed := false
	var safe := true
	for i in 1600:
		safe = _advance_cars(1.0 / 60) and safe
		if bus.direction == -1 and bus.position.x < 570:
			opposite_passed = bus.dwell_remaining == 0
			break
	_check(safe and opposite_passed, "Bus makes smooth dead-end turn and ignores stop on opposite side")
	_tool(Action.BUS_STOP)
	_stroke([Vector2(790, 290)])
	_check(_world._features.size() == 2 and _world._features[1].direction == -1, "Opposite roadside creates a stop for the other direction")
	_tool(Action.BUS_STOP)
	_stroke([Vector2(215, 410)])
	_check(_world._features.size() == 2, "Bus stop cannot obstruct a dead-end turn")
	_tool(Action.HAND)
	_stroke([stop.position + Vector2(0, -16), Vector2(690, 397)])
	_check(absf(stop.dock_offset - 490) < 2 and stop.road == 0, "Hand moves bus stop along road without losing its binding")
	_world._undo_last_track()
	_check(absf(stop.dock_offset - 400) < 0.1, "Undo restores moved bus stop and road anchor")
	var remaining = bus.seats[0].load_item
	bus.stopped = true
	_world._toolbar.close_menus()
	var bin: Vector2 = _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_mouse(true, _screen(bus.to_global(Vector2(22, 0))))
	_motion_world(bus.position + Vector2(0, -80))
	_motion_world(bin)
	_mouse(false, _screen(bin))
	_check(_world._cars.is_empty() and remaining not in _world._cargo, "Bus windshield stays grabbable when occupied and trash removes carried passengers")
	_world._undo_last_track()
	_check(bus in _world._cars and remaining in _world._cargo and bus.seats[0].load_item == remaining, "Undo bus removal restores passengers and seat ownership")
	_tool(Action.ROAD_ERASE)
	_stroke([stop.position - Vector2(0, 47)])
	_check(stop.road == -1, "Erasing road unbinds its bus stop")
	_world._undo_last_track()
	_check(stop.road == 0, "Undo road erasure rebinds bus stop")
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	_mouse(true, _screen(stop.to_global(Vector2(-25, -15))))
	_motion_world(stop.position + Vector2(0, -80))
	_motion_world(bin)
	_mouse(false, _screen(bin))
	_check(stop not in _world._features and person not in _world._cargo, "Trash removes bus stop and its waiting passengers")
	_world._undo_last_track()
	_check(stop in _world._features and person in _world._cargo and person.get_parent() == stop, "Undo stop removal restores its waiting passengers")
	_check(Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Bus world stays valid through moves, boarding, trash and road edits")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.ROADS, true)
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(_world._toolbar._group_panels[Action.ROADS].get_global_rect()), "Five road choices including buses and stops fit narrow viewport")


func _bus_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(180, 350), Vector2(1120, 350)])
	_stroke([Vector2(650, 130), Vector2(650, 560)])
	_tool(Action.BUS_STOP)
	_stroke([Vector2(400, 410)])
	for spawn in [[Action.BUS, Vector2(300, 363)], [Action.CAR, Vector2(900, 337)], [Action.BUS, Vector2(637, 220)], [Action.CAR, Vector2(500, 363)]]:
		_tool(spawn[0])
		_stroke([spawn[1]])
	_check(_world._cars.size() == 4, "Buses and cars can share both lanes and intersecting roads")
	var moved := {}
	var travelled := {}
	for i in _world._cars.size():
		var car = _world._cars[i]
		car.choice = i
		moved[car] = car.position
		travelled[car] = 0.0
	var safe := true
	var crossed := false
	for i in 2400:
		safe = _advance_cars(1.0 / 60) and safe
		for car in _world._cars:
			travelled[car] += car.position.distance_to(moved[car])
			moved[car] = car.position
		crossed = crossed or _world._cars.any(func(car): return car.kind == "bus" and not car.turn.is_empty() and car.turn.road != car.road)
	_check(safe and crossed and travelled.values().all(func(distance): return distance > 80), "Mixed bus traffic keeps body clearance through stops, junctions and dead-end turns")
	var bus = _world._cars[0]
	bus.stopped = true
	bus.turn = {}
	bus.road = 0
	bus.offset = 150
	bus.direction = 1
	_world._traffic.adopt_network()
	_tool(Action.BUS)
	_check(not _world._car_placement(bus.position + Vector2(-45, 0)).valid, "Bus placement checks its full length behind another bus")
	_tool(Action.BUS_STOP)
	_stroke([Vector2(650, 410)])
	_check(_world._features.size() == 1, "Bus stop cannot obstruct a road intersection")
	var stop = _world._features[0]
	bus.offset = stop.dock_offset
	bus.direction = stop.direction
	bus.stopped = false
	bus.dwell_remaining = 0
	bus.last_stop = null
	_world._traffic.adopt_network()
	_world._traffic.step(1.0 / 60)
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	_tap_world(bus.to_global(Vector2(23, 0)))
	_check(bus.dwell_remaining == 0 and not bus.stopped, "Tap on bus windshield departs early from stop")
	bus.dwell_remaining = 8
	bus.waiting_stop = stop
	_world._tool = Action.BUS_STOP
	_world._begin_feature(stop.position, stop)
	_world._update_feature(Vector2(500, 397))
	_world._finish_feature()
	_world._cancel_feature()
	_world._traffic.step(1.0 / 60)
	_check(bus.dwell_remaining == 0, "Moving bus stop releases bus waiting at its old position")
	_check(not _world._streams.can_add(PackedVector2Array([stop.position - Vector2(100, 0), stop.position + Vector2(100, 0)])), "Stream drawing protects bus stop platform")
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.ROAD)
	_stroke([Vector2(650, 130), Vector2(650, 560)])
	_tool(Action.BUS)
	_stroke([Vector2(637, 180)])
	bus = _world._cars[0]
	_tool(Action.TRAIN)
	_stroke([Vector2(500, 350)])
	var train = _world._trains[0]
	train.set_process(false)
	train.honk()
	var gate = _world._roads.crossings[0].feature
	gate._process(1)
	_advance_cars(3)
	_check(bus.position.y < 275 and bus.waiting and not bus.can_board(), "Long bus waits fully outside a closed railway crossing")
	var through := false
	for i in 600:
		train._process(1.0 / 60)
		gate._process(1.0 / 60)
		_world._traffic.step(1.0 / 60)
		through = through or bus.position.y > 430
	_check(through, "Bus resumes through crossing after whole train clears")
	_tool(Action.BUS_STOP)
	_stroke([Vector2(700, 350)])
	_check(_world._features.is_empty(), "Bus stop cannot be placed in railway crossing approach")
	await _fresh()
	_world._traffic.set_process(false)
	var ring := PackedVector2Array()
	for i in 32: ring.append(Vector2(650, 350) + Vector2.from_angle(TAU * i / 32) * 170)
	ring.append(ring[0])
	_world._roads.replace([ring])
	var at: Dictionary = _world._roads.network.sample_lane(0, 1, 230)
	_world._tool = Action.BUS_STOP
	_world._begin_feature(at.position + Vector2(-at.direction.y, at.direction.x) * 34)
	_world._finish_feature()
	_world._cancel_feature()
	stop = _world._features[0]
	at = _world._roads.network.sample_lane(0, stop.direction, 100)
	_world._tool = Action.BUS
	_world._place_car(at.position)
	bus = _world._cars[0]
	var arrivals := 0
	var was_waiting := false
	for i in 2400:
		_world._traffic.step(1.0 / 60)
		var waiting: bool = bus.dwell_remaining > 0
		if waiting and not was_waiting: arrivals += 1
		was_waiting = waiting
	_check(arrivals >= 2 and bus.road == 0, "Closed-road bus returns to same stop on later laps without sticking or skipping it")


## Slow frames (25 FPS) advance the traffic in one longer step. Cars must still
## keep their spacing, keep moving and not flicker in heading.


## Slow frames (25 FPS) advance the traffic in one longer step. Cars must still
## keep their spacing, keep moving and not flicker in heading.
func _slow_frame_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(180, 350), Vector2(1100, 350)])
	_stroke([Vector2(650, 130), Vector2(650, 550)])
	for point in [Vector2(350, 363), Vector2(637, 220), Vector2(950, 337), Vector2(800, 337), Vector2(660, 480)]:
		_tool(Action.CAR)
		_stroke([point])
	var cars: Array = _world._cars
	for lengths in [[0.04], [0.05], [0.028, 0.052, 0.04, 0.036]]:
		var traveled := 0.0
		var min_gap := INF
		var largest_turn := 0.0
		var before: Array = cars.map(func(car): return car.position)
		var angles: Array = cars.map(func(car): return car.rotation)
		for i in 500:
			_world._traffic.run_frame(lengths[i % lengths.size()])
			for k in cars.size():
				traveled += cars[k].position.distance_to(before[k])
				before[k] = cars[k].position
				largest_turn = maxf(largest_turn, absf(angle_difference(angles[k], cars[k].rotation)))
				angles[k] = cars[k].rotation
				for j in range(k + 1, cars.size()): min_gap = minf(min_gap, _world._traffic._car_gap(cars[k].position, cars[k].rotation, cars[j], cars[k]))
		_check(traveled > 300.0 * cars.size() * 0.2, "Slow frames keep cars driving (%s: %.0f units)" % [lengths, traveled])
		_check(min_gap > 1.0, "Slow frames never overlap two cars (%s: closest %.1f)" % [lengths, min_gap])
		_check(largest_turn < 0.5, "Slow frames turn a car smoothly, not in jumps (%s: %.2f rad per frame)" % [lengths, largest_turn])


## The search structures of the road traffic (crossings by road, car in front by
## edge, spacing candidates, one grid per step) must change nothing but speed:
## two identical worlds, one with them and one without, driven by the same
## frames, end in exactly the same state.


## The search structures of the road traffic (crossings by road, car in front by
## edge, spacing candidates, one grid per step) must change nothing but speed:
## two identical worlds, one with them and one without, driven by the same
## frames, end in exactly the same state.
func _traffic_index_equivalence() -> void:
	await _fresh()
	var results: Array = []
	var pose_probes := 0
	var pose_refused := 0
	var pose_mismatches := 0
	for indexed in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._traffic.idx_crossings = indexed
		_world._traffic.idx_leader = indexed
		_world._traffic.idx_candidates = indexed
		_world._traffic.idx_grid_once = indexed
		_world._traffic.opt_crossing_queries = indexed
		_world._traffic.opt_free_fast_path = indexed
		_world._traffic.opt_static_memo = indexed
		_world._traffic.opt_step_memo = indexed
		for y in [300, 520]: _stroke([Vector2(150, y), Vector2(1150, y)])
		_world._roads.replace([PackedVector2Array([Vector2(300, 100), Vector2(300, 620)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 620)]), PackedVector2Array([Vector2(1000, 100), Vector2(1000, 620)]), PackedVector2Array([Vector2(150, 420), Vector2(1150, 420)])])
		seed(77)
		for i in 14:
			var car = Main.RoadCar.new()
			car.kind = "bus" if i == 5 else "car"
			car.world = _world
			car.road = i % 3
			car.offset = 40.0 + float(i / 3) * 90.0
			car.direction = 1 if (i / 3) % 2 == 0 else -1
			car.choice = 100 + i * 7919
			_world.add_child(car)
			_world._cars.append(car)
		_world._traffic.adopt_network()
		for car in _world._cars: _world.request_road_vehicle_action(car.get_instance_id(), "depart")
		var train = Main.Train.new()
		train.network = _world._network
		train.setup(_world._tracks[0], Color.RED, 0)
		_world._train_layer.add_child(train)
		_world._trains.append(train)
		train.park_at(300)
		train.set_stopped(false)
		train.set_process(false)
		for gate in _world._roads.crossings.map(func(c): return c.feature): gate.set_process(false)
		var lengths := [0.0167, 0.04, 0.025, 0.05, 0.033, 0.06, 0.04]
		for i in 700:
			var delta: float = lengths[i % lengths.size()]
			train._process(delta)
			for gate in _world._roads.crossings.map(func(c): return c.feature): gate._process(delta)
			_world._traffic.run_frame(delta)
		var state: Array = _world._cars.map(func(car): return [car.position, car.rotation, car.speed, car.road, car.offset, car.direction, car.turn.get("distance", -1.0), car.wait_seconds, car.choice])
		state.append(train.get("_head"))
		state.append(_world._roads.crossings.map(func(c): return c.feature.barrier))
		results.append(state)
		# The grid query of the spacing test answers as the full scan of every car for poses around
		# every car, turning cars included (the scan: no grid in use, so every car is a candidate).
		var traffic = _world._traffic
		traffic._build_spacing_grid()
		traffic.idx_candidates = true
		var rng := RandomNumberGenerator.new()
		rng.seed = 9
		for car in _world._cars:
			for k in 16:
				var point: Vector2 = car.position + Vector2(rng.randf_range(-45.0, 45.0), rng.randf_range(-45.0, 45.0))
				var heading := rng.randf_range(-PI, PI)
				var answers: Array = []
				for grid in [true, false]:
					traffic._using_spacing_grid = grid
					answers.append(traffic.clear_cars(car, point, heading, traffic.GAP, car.position, car.rotation, true, k % 2 == 0, k % 3 == 0))
				traffic._using_spacing_grid = true
				pose_probes += 1
				pose_refused += int(not answers[0])
				pose_mismatches += int(answers[0] != answers[1])
		traffic._clear_spacing_grid()
	_check(results[0].size() >= 12 + 2, "Index equivalence world holds enough cars for the spacing grid, a train and its crossings (%d entries)" % results[0].size())
	_check(pose_mismatches == 0 and pose_refused > 20 and pose_refused < pose_probes - 20, "The spacing grid answers as the scan for random poses around the cars (%d probes, %d refused, %d differences)" % [pose_probes, pose_refused, pose_mismatches])
	_check(results[0] == results[1], "Crossing, leader and candidate indexes and the shortcuts of the crossing queries and the free-flowing car leave the traffic state exactly as the full scans do")


## The leader search treats a vehicle at exactly LEAD_REACH as out of reach in
## both the full scan and the by-edge index; only a strictly shorter gap counts.


## The leader search treats a vehicle at exactly LEAD_REACH as out of reach in
## both the full scan and the by-edge index; only a strictly shorter gap counts.
func _leader_reach_boundary() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1150, 350)])])
	var car = Main.RoadCar.new()
	var other = Main.RoadCar.new()
	for node in [car, other]:
		node.world = _world
		node.road = 0
		node.direction = 1
		_world.add_child(node)
		_world._cars.append(node)
	car.offset = 300.0
	other.offset = 440.0
	traffic._bind(car)
	traffic._bind(other)
	other.edge = car.edge
	var probe := func(distance: float) -> Array:
		other.progress = car.progress + distance
		traffic.idx_leader = false
		traffic._clear_lead_index()
		var scanned: Dictionary = traffic._leader(car)
		var scanned_found := not scanned.is_empty()
		traffic.idx_leader = true
		traffic._build_lead_index()
		var indexed: Dictionary = traffic._leader(car)
		var indexed_found := not indexed.is_empty()
		traffic._clear_lead_index()
		return [scanned_found, indexed_found]
	var exact: Array = probe.call(traffic.LEAD_REACH)
	var below: Array = probe.call(traffic.LEAD_REACH - 0.5)
	var above: Array = probe.call(traffic.LEAD_REACH + 0.5)
	_check(exact == [false, false], "A leader at exactly LEAD_REACH is ignored by the scan and the index")
	_check(below == [true, true], "A leader just inside LEAD_REACH is found by the scan and the index")
	_check(above == [false, false], "A leader just beyond LEAD_REACH is ignored by the scan and the index")


## A car moved, parked, added or removed from outside the traffic step, in the same
## frame as an earlier crossing query, must be seen by the next one: the indexed
## answer equals the full scan in every case.


## A car moved, parked, added or removed from outside the traffic step, in the same
## frame as an earlier crossing query, must be seen by the next one: the indexed
## answer equals the full scan in every case.
func _presence_cache_external_changes() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.ROAD)
	_stroke([Vector2(650, 130), Vector2(650, 550)])
	_tool(Action.CAR)
	_stroke([Vector2(637, 190)])
	_tool(Action.CAR)
	_stroke([Vector2(660, 520)])
	_tool(Action.TRAIN)
	_stroke([Vector2(420, 350)])
	var train = _world._trains[0]
	train.set_process(false)
	var traffic = _world._traffic
	var cars: Array = _world._cars
	_check(cars.size() == 2 and not _world._roads.crossings.is_empty(), "Presence cache world holds two cars and a crossing")
	var gate = _world._roads.crossings[0].feature
	var crossing_position: Vector2 = _world._roads.crossings[0].position
	var seen := {"mismatches": 0, "held": false}
	var probe := func(label: String) -> void:
		traffic.idx_crossings = true
		var fast: float = traffic.train_crossing_limit(train)
		traffic.idx_crossings = false
		var scan: float = traffic.train_crossing_limit(train)
		traffic.idx_crossings = true
		if not is_equal_approx(fast, scan):
			seen.mismatches += 1
			push_error("Presence cache differs after %s: indexed %s, scan %s" % [label, fast, scan])
		seen.held = seen.held or scan >= 0.0
	probe.call("start")
	var saved: Vector2 = cars[0].position
	cars[0].position = crossing_position
	probe.call("moving a car onto the crossing")
	var held_on: bool = seen.held
	cars[0].position = Vector2(637, 190)
	probe.call("moving it away")
	cars[0].position = crossing_position
	probe.call("moving it back")
	var other = cars[1]
	cars.erase(other)
	probe.call("removing the second car")
	cars.append(other)
	probe.call("adding it again")
	other.position = crossing_position + Vector2(6, 0)
	other.road = cars[0].road
	probe.call("a different car on the crossing with the same car count")
	var kept = cars[0]
	cars[0] = other
	cars[1] = kept
	probe.call("swapping the cars in the list")
	var save := Main.WorldStore.capture(_world)
	Main.WorldStore.restore(_world, save)
	train = _world._trains[0]
	probe.call("restoring a saved world")
	_check(seen.mismatches == 0, "Crossing presence answers match the full scan after external changes (%d differences)" % seen.mismatches)
	_check(held_on, "Presence test places a car on the crossing so the train is held back (not a vacuous comparison)")


## The position cells in front of on_crossing and _crossing_obstacle must answer exactly as the
## searches do without them, and follow every edit of the layout: a second crossing, its removal,
## and a saved world loaded back. (The zebra-link shortcut of _ped_signal_limit, the other half of
## opt_crossing_queries, is covered in play_roads `_free_fast_path_equivalence`.)
func _crossing_query_shortcuts() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.ROAD)
	_stroke([Vector2(650, 130), Vector2(650, 550)])
	_tool(Action.CAR)
	_stroke([Vector2(637, 190)])
	_tool(Action.TRAIN)
	_stroke([Vector2(420, 350)])
	var traffic = _world._traffic
	var train = _world._trains[0]
	train.set_process(false)
	var car = _world._cars[0]
	var seen := {"mismatches": 0, "step_mismatches": 0, "on": 0, "obstacles": 0, "probes": 0}
	var probe := func(label: String, columns: Array) -> void:
		var network = _world._roads.network
		for x in columns:
			# The road of this column and a heading across the rails, as a car on it has.
			car.road = -1
			for road in network.curves.size():
				if network.curves[road].get_closest_point(Vector2(x, 300)).distance_to(Vector2(x, 300)) < 2.0: car.road = road
			if car.road < 0: continue
			car.rotation = PI * 0.5
			for y in range(110, 580, 10):
				car.position = Vector2(x, y)
				for offset in [320.0, 450.0, 560.0, 700.0]:
					train.park_at(offset)
					var answers: Array = []
					for shortcuts in [true, false]:
						traffic.opt_crossing_queries = shortcuts
						answers.append([traffic.on_crossing(car), traffic._crossing_obstacle(car.position, car.rotation, car, car.position)])
					traffic.opt_crossing_queries = true
					seen.probes += 1
					# As inside step(), twice: the second round finds the nearest points of the first.
					for round in 2:
						traffic._begin_step_memo()
						traffic._spans_memo = {}
						var remembered := [traffic.on_crossing(car), traffic._crossing_obstacle(car.position, car.rotation, car, car.position)]
						traffic._end_step_memo()
						if remembered != answers[1]:
							seen.step_mismatches += 1
							push_error("Step memos differ after %s at %s, train %s: %s" % [label, car.position, offset, remembered])
					if answers[0] != answers[1]:
						seen.mismatches += 1
						push_error("Crossing shortcuts differ after %s at %s, train %s: %s" % [label, car.position, offset, answers])
					if answers[1][0]: seen.on += 1
					if answers[1][1] != null: seen.obstacles += 1
	probe.call("the first crossing", [650])
	_check(seen.on > 0 and seen.obstacles > 0, "Crossing shortcut test finds a car on the crossing and a train that blocks it (%d, %d)" % [seen.on, seen.obstacles])
	var first_on: int = seen.on
	_tool(Action.ROAD)
	_stroke([Vector2(900, 130), Vector2(900, 550)])
	probe.call("a second crossing", [650, 900])
	_check(seen.on > first_on * 2 - 1, "A second crossing is covered by the shortcuts as well (%d positions on a crossing)" % seen.on)
	var after_second: int = seen.on
	var save := Main.WorldStore.capture(_world)
	_world._roads.replace([PackedVector2Array([Vector2(650, 130), Vector2(650, 550)])])
	train = _world._trains[0]
	probe.call("removing the second road", [650, 900])
	var removed_gain: int = seen.on - after_second
	_check(removed_gain == first_on, "After the second road is gone only the first crossing is occupied (%d of %d)" % [removed_gain, first_on])
	Main.WorldStore.restore(_world, save)
	train = _world._trains[0]
	train.set_process(false)
	car = _world._cars[0]
	var before_restore: int = seen.on
	probe.call("restoring a saved world", [650, 900])
	_check(seen.on - before_restore == after_second - first_on, "The restored second crossing is occupied again (%d positions, as with both crossings before)" % (seen.on - before_restore))
	# A rail bent away under the same crossing records: the cells far from the rail follow its curve.
	var laid: Curve2D = _world._tracks[0].curve
	var bent := Curve2D.new()
	for point in [Vector2(200, 350), Vector2(500, 350), Vector2(650, 400), Vector2(800, 350), Vector2(1100, 350)]: bent.add_point(point)
	_world._tracks[0].curve = bent
	var before_bend: int = seen.on
	probe.call("bending the rail", [650, 900])
	_check(seen.on > before_bend, "The bent rail is still crossed (%d positions)" % (seen.on - before_bend))
	_world._tracks[0].curve = laid
	_check(seen.step_mismatches == 0, "What a step remembers answers as the full searches after every edit (%d differences in %d probes)" % [seen.step_mismatches, seen.probes])
	_check(seen.mismatches == 0, "Crossing shortcuts answer as the full searches after every edit (%d differences in %d probes)" % [seen.mismatches, seen.probes])


## A rebuilt network may keep a junction's number, place and lanes and still turn one of its arms:
## the arms and trims remembered for the old one must not come back.
func _arms_follow_rebuild() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var main := PackedVector2Array([Vector2(200, 300), Vector2(600, 300), Vector2(1000, 300)])
	_world._roads.replace([main, PackedVector2Array([Vector2(600, 300), Vector2(600, 600)])])
	traffic.adopt_network()
	var network = _world._roads.network
	var node := -1
	for id in network.nodes.size():
		if network.nodes[id].ports.size() == 3: node = id
	_check(node >= 0, "Rotated arm test has a T junction")
	if node < 0: return
	var before: Dictionary = traffic._arms(node).duplicate(true)
	var side: int = network.nodes[node].ports.filter(func(port): return network.edges[port.edge].road == 1)[0].edge
	var trim_before: float = traffic._trim(side, node)
	# The network alone, as between an edit and the traffic adopting it.
	network.rebuild([main, PackedVector2Array([Vector2(600, 300), Vector2(880, 408)])])
	var after: Dictionary = traffic._arms(node).duplicate(true)
	var trim_after: float = traffic._trim(side, node)
	traffic._arm_cache.clear()
	traffic._trim_cache.clear()
	var afresh: Dictionary = traffic._arms(node)
	_check(after.keys == before.keys and after.position == before.position, "The rotated arm keeps the junction's number, place and lanes")
	_check(after.axes == afresh.axes and after.ranks == afresh.ranks and after.axes != before.axes, "The arms of the rebuilt junction are measured again (%s, were %s)" % [after.axes, before.axes])
	_check(trim_after == traffic._trim(side, node) and trim_after > trim_before, "And so is the trim of the arm now running beside the main road (%.1f, was %.1f)" % [trim_after, trim_before])


func _parity_track(points: Array) -> Node2D:
	var curve := Curve2D.new()
	curve.bake_interval = 4.0
	for point in points: curve.add_point(point)
	var track := Main.Track.new()
	track.use_curve(curve, false)
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	return track


## Judging one neighbour may ask the spacing grid again, about the exit of the crossing ahead, in
## the middle of the first question. The other neighbours must still be looked at afterwards.
func _spacing_query_reentry() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	_parity_track([Vector2(690, 100), Vector2(690, 600)])
	_world._roads.replace([PackedVector2Array([Vector2(100, 323), Vector2(1200, 323)]), PackedVector2Array([Vector2(60, 660), Vector2(1240, 660)])])
	# Ten vehicles far away make the traffic use its grid.
	for i in 10: _spawn_road_car("car", 60.0 + i * 100.0, 1, 1.0, 1)
	var grazed := _spawn_road_car("car", 1080.0, 1, 1.0, 1)
	var blocker := _spawn_road_car("car", 1140.0, 1, 1.0, 1)
	var car := _spawn_road_car("car", 465.0, 1)
	var gates: Array = _world._roads.rail_crossings.map(func(crossing): return crossing.feature)
	for gate in gates: gate.set_process(false)
	_check(_world._cars.size() >= traffic.GRID_FROM_CARS and gates.size() == 1 and traffic._blocks.size() == 1, "Re-entry test has enough cars for the grid and one crossing")
	if traffic._blocks.size() != 1: return
	car.pose()
	var point: Vector2 = car.position + Vector2(1, 0)
	# Both stand crosswise with their noses level with the car's: one beyond physical clearance,
	# which driving on clears again, the other closer than that.
	var place := func(other: Node2D, side: float) -> void:
		other.rotation = PI * 0.5
		other.position = point + Vector2(8.0, side)
		other.speed = 0.0
	var away := Vector2(200, 60)
	var ask := func(grid: bool) -> bool:
		traffic._build_spacing_grid()
		traffic._using_spacing_grid = grid
		var clear: bool = traffic.clear_pose(car, point, car.rotation, car.position, car.rotation, true, true)
		traffic._clear_spacing_grid()
		return clear
	place.call(grazed, 28.0)
	blocker.position = away
	var limit: float = traffic._block_entry_gap(car, traffic._blocks[0])
	_check(limit > 24.0 and limit < 60.0 and traffic._clears_along_lane(car, grazed, traffic.GAP), "The grazed car is cleared before the crossing, whose exit is within the look ahead (%.1f)" % limit)
	# The widest question reaches 8 + 21 + GAP around a car.
	var reach: float = 29.0 + traffic.GAP
	_check(floori((traffic._blocks[0].end + 100.0 - reach) / traffic.SPACING_CELL) > floori((point.x + reach) / traffic.SPACING_CELL), "The crossing's exit lies beyond the cells around the car")
	_check(ask.call(true) and ask.call(false), "The grazed car alone lets the car drive on")
	place.call(blocker, -26.0)
	var cell := func(other: Node2D) -> Vector2i: return Vector2i((other.position / traffic.SPACING_CELL).floor())
	_check(cell.call(blocker) == cell.call(grazed) and _world._cars.find(grazed) < _world._cars.find(blocker), "The grazed car is asked about before the blocking one")
	_check(not ask.call(false), "The scan of every car sees the second car in the way")
	_check(not ask.call(true), "The grid sees it as well, although the first one asked about the crossing's exit")
	grazed.position = away
	_check(not ask.call(true), "And so it does without the first one")


## _crossing_limit skips blocks behind the car or beyond the horizon by their ends alone. With the
## skips and without them it must answer the same, for horizons right at the entry as well.
func _crossing_limit_parity() -> void:
	var ring := PackedVector2Array()
	for i in 41: ring.append(Vector2(650, 380) + Vector2.from_angle(TAU * i / 40.0) * 220.0)
	ring[40] = ring[0]
	var straight := PackedVector2Array([Vector2(100, 350), Vector2(1200, 350)])
	for spec in [
		["an open road", straight, [[Vector2(650, 100), Vector2(650, 620)]], ["car"]],
		["a closed road's seam", ring, [[Vector2(700, 388), Vector2(1100, 388)]], ["car", "bus"]],
		["merged crossings", straight, [[Vector2(530, 100), Vector2(530, 620)], [Vector2(745, 100), Vector2(745, 620)]], ["car", "bus", "truck"]],
	]:
		await _fresh()
		var traffic = _world._traffic
		traffic.set_process(false)
		for rail in spec[2]: _parity_track(rail)
		_world._roads.replace([spec[1]])
		var cars: Array = []
		for kind in spec[3]: cars.append(_spawn_road_car(kind, 40.0 + cars.size() * 80.0, 1))
		var gates: Array = _world._roads.rail_crossings.map(func(crossing): return crossing.feature)
		for gate in gates: gate.set_process(false)
		var length: float = _world._roads.network.curves[0].get_baked_length()
		var blocks: Array = traffic._blocks
		match spec[0]:
			"an open road": _check(blocks.size() == 1 and traffic._spans_by_road.has(0), "The open road has one block with plain ends")
			"a closed road's seam": _check(blocks.any(func(block): return block.closed and (block.start < 0.0 or block.end > length)) and not traffic._spans_by_road.has(0), "A block lies over the seam of the closed road")
			_: _check(blocks.size() == 1 and blocks[0].crossings.size() == 2 and not blocks[0].car_gaps.is_empty() and not traffic._spans_by_road.has(0), "The long vehicles join two crossings into one block with a gap for a short car")
		var seen := {"probes": 0, "mismatches": 0, "held": 0, "edge": 0, "in_gap": 0}
		for closed in [true, false]:
			for gate in gates: gate.approaching = closed
			for car in cars:
				# The others out of the way, so only gates and the car's own place decide.
				for other in cars:
					if other != car: other.position = Vector2(-4000, -4000)
				for direction in [1, -1]:
					var at := 3.0
					while at < length - 3.0:
						car.direction = direction
						car.offset = at
						traffic.bind_car(car)
						car.pose()
						var horizons: Array = [8.0, 60.0, 180.0, INF]
						for block in blocks:
							var ahead: float = traffic._block_entry_gap(car, block)
							if block.closed and ahead < -0.01: ahead = fposmod(ahead, block.length)
							if ahead >= 0.0: horizons.append_array([maxf(0.0, ahead - 0.001), ahead, ahead + 0.001])
							for gap in block.car_gaps: seen.in_gap += int(car.kind == "car" and at > gap.x and at < gap.y)
						for horizon in horizons:
							var answers: Array = []
							for skips in [true, false]:
								traffic.opt_crossing_queries = skips
								answers.append(traffic._crossing_limit(car, horizon))
							traffic.opt_crossing_queries = true
							seen.probes += 1
							seen.held += int(answers[1] >= 0.0)
							seen.edge += int(answers[1] >= 0.0 and answers[1] == horizon)
							if answers[0] != answers[1]:
								seen.mismatches += 1
								push_error("Crossing limit differs on %s, %s at %.1f (%d), horizon %s: %s" % [spec[0], car.kind, at, direction, horizon, answers])
						at += 7.0
		_check(seen.mismatches == 0, "On %s the crossing limit is the same with the skips as without them (%d differences in %d probes)" % [spec[0], seen.mismatches, seen.probes])
		_check(seen.held > 50 and seen.held < seen.probes and seen.edge > 20, "On %s the probes meet held and free cars and entries exactly at the horizon (%d, %d of %d)" % [spec[0], seen.held, seen.edge, seen.probes])
		if spec[0] == "merged crossings": _check(seen.in_gap > 0, "A short car is asked about inside the gap between the merged crossings (%d)" % seen.in_gap)


## The trains over a crossing as a step remembers them, against each train asked by itself, while a
## train drives onto a branch that starts in the road, reverses astride the switch and comes back.
func _branch_occupancy_parity() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var main := _parity_track([Vector2(100, 350), Vector2(1200, 350)])
	_world._roads.replace([PackedVector2Array([Vector2(600, 100), Vector2(600, 620)]), PackedVector2Array([Vector2(300, 100), Vector2(300, 620)])])
	var branch := _parity_track([Vector2(612, 350), Vector2(1150, 560)])
	_world._create_junction({"track": main, "position": Vector2(612, 350), "offset": 512.0}, branch, 0, 1)
	_world._network.refresh()
	_world._switches[0].selected = 2
	_check(_world._roads.rail_crossings.any(func(crossing): return not crossing.feature.crossing_branches().is_empty()), "A branch starts inside the road of a crossing")
	for start in [400.0, 215.0]:
		var train := Main.Train.new()
		train.network = _world._network
		train.setup(main, Color.RED, 3 if start > 300.0 else 0)
		_world._train_layer.add_child(train)
		_world._trains.append(train)
		train.set_process(false)
		train.park_at(start)
		train.set_stopped(start < 300.0)
	var train = _world._trains[0]
	var seen := {"mismatches": 0, "over": 0, "free": 0, "split": 0, "split_back": 0, "branch_only": 0}
	var reversed := false
	for i in 900:
		train._process(1.0 / 30.0)
		var tracks: Dictionary = {}
		for at in train.car_locations(): tracks[at.track] = true
		if tracks.size() == 2: seen["split_back" if reversed else "split"] += 1
		elif reversed and seen.split_back > 0 and not tracks.has(branch): break
		traffic._begin_step_memo()
		traffic._spans_memo = {}
		for crossing in _world._roads.rail_crossings:
			var remembered: Array = traffic._trains_over(crossing)
			var again: Array = traffic._trains_over(crossing)
			var asked: Array = _world._trains.filter(func(item): return traffic._train_spans(item, crossing))
			if remembered != asked or again != asked:
				seen.mismatches += 1
				push_error("Trains over a crossing differ in tick %d: %s against %s" % [i, remembered, asked])
			seen.over += int(not asked.is_empty())
			seen.free += int(asked.is_empty())
			seen.branch_only += int(train in asked and not tracks.has(main))
		traffic._end_step_memo()
		if not reversed and seen.split >= 20:
			train.turn_around()
			reversed = true
	_check(seen.split >= 20 and seen.split_back > 0, "The train reverses while it stands astride the switch (%d, %d ticks)" % [seen.split, seen.split_back])
	# All of it on the branch: no wagon is on the crossing's own rail.
	train.rebind_track(branch, 40.0, false)
	train.park_at(40.0)
	traffic._begin_step_memo()
	traffic._spans_memo = {}
	for crossing in _world._roads.rail_crossings:
		var remembered: Array = traffic._trains_over(crossing)
		var asked: Array = _world._trains.filter(func(item): return traffic._train_spans(item, crossing))
		seen.mismatches += int(remembered != asked)
		seen.branch_only += int(train in asked and train.car_locations().any(func(at): return at.track == branch))
	traffic._end_step_memo()
	_check(seen.branch_only > 0 and seen.over > 0 and seen.free > 0, "Crossings are seen occupied, also from the branch, and free (%d, %d, %d)" % [seen.over, seen.branch_only, seen.free])
	_check(seen.mismatches == 0, "What a step remembers about the trains over a crossing is what each train answers (%d differences)" % seen.mismatches)


## What the traffic remembers about the road network (junction trims) must give what it works out
## afresh, before and after the layout is edited and a traffic light changes the trims; and the
## bend limit of awkward geometry (sub-unit kink, narrow spike, float32-flattened chords) stays.
func _static_geometry_memo() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var probe_car = Main.RoadCar.new()
	probe_car.world = _world
	var seen := {"straight": 0, "bent": 0, "probes": 0, "mismatches": 0, "trims": 0, "calm": 0}
	var compare := func(label: String, steps := 40) -> void:
		var network = _world._roads.network
		for edge in network.edges.size():
			var length: float = network.edges[edge].length
			for direction in [1, -1]:
				for k in steps + 1:
					probe_car.edge = edge
					probe_car.direction = direction
					probe_car.progress = length * k / float(steps)
					traffic.opt_static_memo = true
					var memo: float = traffic._bend_speed(probe_car)
					traffic.opt_static_memo = false
					var plain: float = traffic._bend_speed(probe_car)
					seen.probes += 1
					# An edge marked as calm is not asked about its bends at all.
					var calm: bool = traffic._calm_edge(edge)
					seen.calm += int(calm)
					if memo != plain or (calm and not is_inf(plain)):
						seen.mismatches += 1
						push_error("Bend speed differs after %s on edge %d (%s), progress %.1f: %s against %s" % [label, edge, direction, probe_car.progress, memo, plain])
					if is_inf(plain): seen.straight += 1
					else: seen.bent += 1
		# Trims asked for as the memo answers them (the cache may still hold an earlier layout), then
		# worked out afresh: nothing remembered.
		var asked: Array = []
		for edge in network.edges.size():
			for node in [network.edges[edge].from, network.edges[edge].to]:
				for raised in [true, false]: asked.append([edge, node, raised])
		traffic.opt_static_memo = true
		var remembered: Array = asked.map(func(item): return traffic._trim(item[0], item[1], item[2]))
		traffic._trim_cache.clear()
		traffic._trim_cache_unraised.clear()
		traffic.opt_static_memo = false
		for i in asked.size():
			var fresh_trim: float = traffic._trim(asked[i][0], asked[i][1], asked[i][2])
			seen.trims += 1
			if remembered[i] != fresh_trim:
				seen.mismatches += 1
				push_error("Trim differs after %s on edge %d, node %d: %s against %s" % [label, asked[i][0], asked[i][1], remembered[i], fresh_trim])
		traffic.opt_static_memo = true
	# Fills the trim caches with a wrong value for every junction end of the current network.
	var poison := func() -> void:
		var network = _world._roads.network
		for edge in network.edges.size():
			for node in [network.edges[edge].from, network.edges[edge].to]:
				traffic._trim_cache[Vector2i(edge, node)] = 777.0
				traffic._trim_cache_unraised[Vector2i(edge, node)] = 777.0
	var ring := PackedVector2Array()
	for i in 25: ring.append(Vector2(900, 400) + Vector2.from_angle(TAU * i / 24.0) * 120.0)
	_world._roads.replace([PackedVector2Array([Vector2(150, 300), Vector2(800, 300)]), ring, PackedVector2Array([Vector2(300, 100), Vector2(300, 600)]), PackedVector2Array([Vector2(150, 520), Vector2(500, 520), Vector2(800, 529)])])
	traffic.adopt_network()
	traffic._trim(0, 0)
	traffic._bend_speed(probe_car)
	compare.call("the first layout")
	# Bends in the drawn line too short for a vehicle to feel: the lane runs over them without a jerk,
	# so nothing slows the car either (RoadNetwork.HEADING_REACH).
	# A kink shorter than a unit: a car at forward progress 84.5 looks at the lane 90.5 and 140.5 along the road.
	_world._roads.replace([PackedVector2Array([Vector2(100, 300), Vector2(240.25, 300), Vector2(240.25, 300.25), Vector2(240.5, 300.25), Vector2(500, 300.25)])])
	traffic.adopt_network()
	probe_car.edge = 0
	probe_car.direction = 1
	probe_car.progress = 84.5
	var kink_speed: float = traffic._bend_speed(probe_car)
	_check(is_inf(kink_speed) and _lane_twist(0, 100.0, 180.0) < deg_to_rad(2.0), "A kink inside one unit of road neither slows nor turns the car (%s, %.3f rad)" % [kink_speed, _lane_twist(0, 100.0, 180.0)])
	compare.call("a sub-unit kink", 1600)
	# A narrow spike far along a long edge (vertical heading at float32 offset 2048.0): a car at forward
	# progress 1992.0 looks at 1998 and 2048.
	var spike := PackedVector2Array()
	for i in 512: spike.append(Vector2(100.0 + 2.0 * i, 300.0))
	spike.append(Vector2(1123.996, 300.0))
	var lift := 0.0
	for i in 512:
		lift += 0.008
		spike.append(Vector2(1123.996 + 2.0 * (i + 1), 300.0 + lift))
	spike.append(Vector2(2147.996, 304.1))
	spike.append(Vector2(2147.998, 304.1))
	spike.append(Vector2(2600.0, 304.1))
	spike.append(Vector2(3200.0, 304.1))
	_world._roads.replace([spike])
	traffic.adopt_network()
	probe_car.edge = 0
	probe_car.direction = 1
	probe_car.progress = 1992.0
	var spike_speed: float = traffic._bend_speed(probe_car)
	_check(is_inf(spike_speed) and _lane_twist(0, 2000.0, 2100.0) < deg_to_rad(2.0), "A narrow spike far along a long edge neither slows nor turns the car (%s, %.3f rad)" % [spike_speed, _lane_twist(0, 2000.0, 2100.0)])
	compare.call("a far spike", 1500)
	# Float32-flattened chords at a huge coordinate: the lane of the clipped edge bends where the baked chords look flat.
	var huge := 67108864.0
	_world._roads.replace([PackedVector2Array([Vector2(0, huge - 8.0), Vector2(169, huge), Vector2(225, huge)]), PackedVector2Array([Vector2(169, huge - 60.0), Vector2(169, huge), Vector2(169, huge + 60.0)])])
	traffic.adopt_network()
	var clipped := 0
	for edge in _world._roads.network.edges.size():
		for direction in [1, -1]:
			probe_car.edge = edge
			probe_car.direction = direction
			probe_car.progress = 0.0
			var plain_speed: float = traffic._bend_speed(probe_car)
			clipped += int(is_finite(plain_speed))
	_check(clipped == 2, "The clipped edge far from the origin, whose chords the float32 bake flattens, still gets its bend limit in both directions (%d of 2)" % clipped)
	compare.call("a clipped edge far from the origin", 20)

	# The same edge numbers with other geometry: stale answers would show here.
	_world._roads.replace([PackedVector2Array([Vector2(150, 300), Vector2(500, 300), Vector2(600, 420), Vector2(800, 330)]), PackedVector2Array([Vector2(900, 100), Vector2(900, 600)]), PackedVector2Array([Vector2(190, 100), Vector2(190, 600)]), PackedVector2Array([Vector2(300, 520), Vector2(1000, 520)]), PackedVector2Array([Vector2(650, 380), Vector2(650, 700)])])
	traffic.adopt_network()
	# Entries of the first layout, left in the caches, must be dropped with its network serial.
	poison.call()
	compare.call("a bent layout")
	var lit := false
	for id in _world._roads.network.nodes.size():
		if _world._roads.network.nodes[id].ports.size() < 3: continue
		poison.call()
		if _world._roads.apply_traffic_light(id).changed:
			lit = true
			break
		traffic._trim_cache.clear()
		traffic._trim_cache_unraised.clear()
	_check(lit, "Static memo test layout takes a traffic light")
	traffic.adopt_network()
	compare.call("a traffic light")
	_check(seen.calm > 100 and seen.calm < seen.straight, "Static memo test covers edges with no bend at all and straight stretches of bent ones (%d of %d)" % [seen.calm, seen.straight])
	_check(seen.straight > 100 and seen.bent > 20 and seen.trims > 20, "Static memo test covers straight and bent lanes and junction trims (%d, %d, %d)" % [seen.straight, seen.bent, seen.trims])
	probe_car.free()
	_check(seen.mismatches == 0, "Remembered trims and bend speeds equal the ones worked out afresh after every edit (%d differences in %d probes)" % [seen.mismatches, seen.probes])


## RoadNetwork.lane_frame is the allocation-free twin of sample_lane: the same
## position and heading, bit for bit, on every edge in both directions, at both
## ends, beyond them (clamped), on a closed road, in sharp bends and at joints.


## RoadNetwork.lane_frame is the allocation-free twin of sample_lane: the same
## position and heading, bit for bit, on every edge in both directions, at both
## ends, beyond them (clamped), on a closed road, in sharp bends and at joints.
func _lane_frame_equivalence() -> void:
	await _fresh()
	_world._roads.replace([
		PackedVector2Array([Vector2(150, 200), Vector2(1100, 200)]),
		PackedVector2Array([Vector2(600, 100), Vector2(600, 600)]),
		PackedVector2Array([Vector2(200, 400), Vector2(400, 400), Vector2(450, 470), Vector2(380, 520), Vector2(300, 460), Vector2(200, 400)]),
		PackedVector2Array([Vector2(700, 300), Vector2(800, 320), Vector2(805, 330), Vector2(900, 500), Vector2(1100, 520)])])
	var network = _world._roads.network
	var compared := 0
	var identical := true
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for edge in network.edges.size():
		var length: float = network.edges[edge].length
		var distances: Array = [-5.0, 0.0, 0.001, length * 0.5, length - 0.001, length, length + 7.0]
		for i in 20: distances.append(rng.randf_range(0.0, length))
		for direction in [1, -1]:
			for distance in distances:
				var old: Dictionary = network.sample_lane(edge, direction, distance)
				var frame: Transform2D = network.lane_frame(edge, direction, distance)
				compared += 1
				if frame.origin != old.position or frame.x != old.direction: identical = false
	_check(compared > 200 and network.edges.size() >= 6, "Lane frame comparison covers many edges, both directions and the closed road (%d samples on %d edges)" % [compared, network.edges.size()])
	_check(identical, "lane_frame gives exactly the position and heading of sample_lane")


## The most the lane heading turns away from its start between two places of an edge.
func _lane_twist(edge: int, from: float, to: float) -> float:
	var network = _world._roads.network
	var heading: float = network.lane_frame(edge, 1, from).x.angle()
	var most := 0.0
	var at := from
	while at <= to:
		most = maxf(most, absf(angle_difference(heading, network.lane_frame(edge, 1, at).x.angle())))
		at += 0.5
	return most


func _car_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	for point in [Vector2(360, 443), Vector2(520, 443), Vector2(800, 417), Vector2(960, 417)]:
		_tool(Action.CAR)
		_stroke([point])
	_check(_world._cars.size() == 4, "Both road directions accept multiple personal cars")
	_check(_advance_cars(18), "Opposing cars pass and queue safely through repeated dead-end turns")
	var leader = _world._cars[0]
	leader.stopped = true
	_check(_advance_cars(5), "Following cars stop behind parked traffic instead of overlapping")
	var queued_positions: Array = _world._cars.map(func(car): return car.position)
	var queued_save := Main.WorldStore.capture(_world)
	await _fresh()
	Main.WorldStore.restore(_world, queued_save)
	var stable_queue := true
	for i in queued_positions.size(): stable_queue = stable_queue and _world._cars[i].position.distance_to(queued_positions[i]) < 0.01
	_check(stable_queue, "Reload preserves exact queued car positions after collision rollback instead of advancing saved lane offsets")
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(180, 350), Vector2(1100, 350)])
	_stroke([Vector2(650, 130), Vector2(650, 550)])
	for point in [Vector2(350, 363), Vector2(637, 220), Vector2(950, 337)]:
		_tool(Action.CAR)
		_stroke([point])
	for i in _world._cars.size(): _world._cars[i].choice = i
	var changed_road := false
	var safe := true
	for i in 720:
		safe = _advance_cars(1.0 / 60) and safe
		changed_road = changed_road or _world._cars.any(func(car): return not car.turn.is_empty() and car.turn.road != car.road)
	_check(changed_road and safe, "Cars choose connected junction exits and turn without crossing each other")
	_check(_world._cars.all(func(car): return car.road >= 0), "Junctions keep all cars attached to road network")
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.ROAD)
	_stroke([Vector2(650, 130), Vector2(650, 550)])
	_tool(Action.CAR)
	_stroke([Vector2(637, 190)])
	var car = _world._cars[0]
	_tool(Action.TRAIN)
	_stroke([Vector2(500, 350)])
	var train = _world._trains[0]
	train.set_process(false)
	train.honk()
	var gate = _world._roads.crossings[0].feature
	gate._process(1)
	_advance_cars(3)
	_check(car.position.y <= 283.1 and car.waiting and gate.approaching, "Car stops before approaching train and lowered barrier")
	var crossed := false
	for i in 600:
		train._process(1.0 / 60)
		gate._process(1.0 / 60)
		_world._traffic.step(1.0 / 60)
		crossed = crossed or car.position.y > 400
	_check(crossed, "Car resumes after whole train clears and barrier opens")
	train.park_at(590 - train.track.points[0].x)
	car.road = 0
	car.offset = 220
	car.direction = 1
	car.turn = {}
	car.stopped = true
	_world._traffic.adopt_network()
	train.honk()
	var waited := false
	for i in 240:
		train._process(1.0 / 60)
		gate._process(1.0 / 60)
		_world._traffic.step(1.0 / 60)
		waited = waited or train._speed < 0.01 and not train.stopped
	_check(waited and car.stopped and car.position.distance_to(_world._roads.crossings[0].position) >= 42 and train.cars[0].position.x > 700, "Car stopped on crossing clears railway before parking and train waits safely")
	train.park_at(590 - train.track.points[0].x)
	car.road = 0
	car.offset = 220
	car.direction = 1
	car.turn = {}
	car.stopped = true
	_world._traffic.adopt_network()
	_tool(Action.ROAD_ERASE)
	_stroke([car.position])
	train.honk()
	var head: float = train._head
	train._process(0.25)
	_check(car.road == -1 and train._head > head, "Erasing the road and its crossing releases train even with a detached car left on railway")
	_tool(Action.CAR)
	_stroke([car.position, Vector2(637, 500)])
	train._process(1)
	_check(car.road >= 0 and train._head > head, "Detached car can return to remaining road while train continues")
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.ROAD)
	_stroke([Vector2(300, 200), Vector2(1000, 480)])
	_world._place_car(Vector2(500, 292))
	car = _world._cars[0]
	car.offset = _world._roads.network.curves[0].get_closest_offset(Vector2(675, 350) + Vector2(700, 280).normalized() * 80)
	car.stopped = true
	_world._traffic.adopt_network()
	var occupied: bool = _world._traffic._on_crossing(car)
	var before: Vector2 = car.position
	_world._traffic.step(0.25)
	_check(occupied and before.distance_to(Vector2(675, 350)) > 42 and car.position.distance_to(before) > 0.1, "Shallow crossing protects car body along actual rails beyond a circular intersection marker")
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	var loop: Array = []
	for i in 25: loop.append(Vector2(600, 340) + Vector2.from_angle(TAU * i / 24.0) * 160)
	_stroke(loop)
	_world._place_car(Vector2(760, 353))
	var loop_car = _world._cars[0]
	_check(_advance_cars(16) and loop_car.direction != 0 and not loop_car.stopped and loop_car.road == 0, "Closed road loops continue across seam in same traffic direction")


func _parallel_road_traffic() -> void:
	for folded in [true, false]:
		await _fresh()
		_world._traffic.set_process(false)
		_stroke([Vector2(200, 350), Vector2(1100, 350)])
		if folded:
			_world._roads.replace([PackedVector2Array([Vector2(600, 100), Vector2(600, 389), Vector2(1100, 389)])])
		else:
			_world._roads.replace([PackedVector2Array([Vector2(600, 100), Vector2(600, 600)]), PackedVector2Array([Vector2(600, 389), Vector2(1100, 389)])])
		_world._place_car(Vector2(680, 376))
		var car = _world._cars[0]
		var train = Main.Train.new()
		train.network = _world._network
		train.setup(_world._tracks[0], Color.RED, 3)
		_world._train_layer.add_child(train)
		_world._trains.append(train)
		train.set_process(false)
		var crossing: Dictionary = _world._roads.crossings[0]
		crossing.feature.set_process(false)
		if folded:
			car.road = 0
			car.offset = 304  # Parallel lane just beyond the bend, still near crossing's stop line.
			car.direction = -1
			_world._traffic.adopt_network()
			train.restore_parked(355, 1, 1, 64)
			train.set_stopped(false)
			_check(not _world._traffic._occupies(car, crossing) and _world._traffic.train_crossing_limit(train) < 0, "Parallel car near same road's crossing approach is clear when real body fits beside railway")
		for direction in [1, -1]:
			car.road = 0 if folded else 1
			car.offset = 369 if folded else 80
			car.direction = -1
			car.stopped = true
			car.turn = {}
			_world._traffic.adopt_network()
			train.restore_parked(420 if direction > 0 else 540, direction, direction, 64)
			train.set_stopped(false)
			crossing.feature._process(1)
			_check(not _world._traffic._on_crossing(car) and _world._traffic.train_crossing_limit(train) < 0, "Nearby parallel lane outside crossing does not reserve or obstruct railway, including folded road and either train direction")
			var parked: Vector2 = car.position
			var passed := false
			var safe := true
			for frame in 300:
				train._process(1.0 / 60)
				crossing.feature._process(1.0 / 60)
				_world._traffic.step(1.0 / 60)
				safe = safe and _world._traffic.clear_pose(car, car.position, car.rotation)
				var beyond: bool = train.cars[0].position.x > 850 if direction > 0 else train.cars[0].position.x < 500
				passed = passed or beyond
			_check(passed and safe and car.stopped and car.position == parked, "Train passes parked car on parallel road without collision, forced car departure or mutual waiting")
	# A source road can turn into the actual crossing: retain that protection.
	var car = _world._cars[0]
	var train = _world._trains[0]
	var crossing: Dictionary = _world._roads.crossings[0]
	car.road = 1
	car.offset = 26
	car.direction = -1
	car.choice = 2
	car.stopped = false
	_world._traffic.adopt_network()
	var node: int = _world._roads.network.edges[car.edge].from
	car.plan = _world._traffic._plan(car, node, 26)
	car.turn = car.plan.duplicate(true)
	car.turn.erase("angle")
	car.turn_curve = Main.RoadCar.curve_from(car.turn.points)
	car.turn.distance = car.turn_curve.get_baked_length() - 0.01
	car.pose()
	train.restore_parked(car.position.x - 200 - 60, 1, 1, 64)
	train.set_stopped(false)
	_check(car.turn.road == 0 and _world._traffic._occupies(car, crossing) and _world._traffic.train_crossing_limit(train) == 0, "Car actually turning from another road onto crossing still stops approaching train")
	car.turn = {}
	car.road = -1
	car.stopped = true
	car.position = Vector2(680, 385)
	car.rotation = 0
	train.restore_parked(420, 1, 1, 64)
	train.set_stopped(false)
	var beside: float = _world._traffic.train_crossing_limit(train)
	car.position.y = 350
	_check(beside < 0 and _world._traffic.train_crossing_limit(train) < 0, "Detached car never reserves a crossing or stops a train, even when placed directly on rails")
	_check(_world._traffic.clear_pose(car, train.cars[0].global_position, 0), "Detached car has no general body collision against a nearby train")
	# Legacy worlds can have a road so close that vehicle drawings overlap.
	# Without a real crossing, neither driver should wait for the other.
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_world._roads.replace([PackedVector2Array([Vector2(200, 330), Vector2(1100, 330)])])
	_world._place_car(Vector2(500, 343))
	car = _world._cars[0]
	_tool(Action.TRAIN)
	_stroke([Vector2(500, 350)])
	train = _world._trains[0]
	train.set_process(false)
	train.honk()
	_check(_world._roads.crossings.is_empty() and _world._traffic.clear_pose(car, car.position, car.rotation) and _world._traffic.train_crossing_limit(train) < 0, "Overlapping vehicle drawings on a parallel road do not create an implicit crossing")
	var head: float = train._head
	var start: Vector2 = car.position
	train._process(0.25)
	_world._traffic.step(0.25)
	_check(train._head > head and car.position.distance_to(start) > 0.1, "Train and moving car continue independently on close parallel routes")


func _car_route_choices() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)]), PackedVector2Array([Vector2(650, 150), Vector2(650, 650)])])
	_world._place_car(Vector2(550, 413))
	var approaching = _world._cars[0]
	approaching.choice = 0  # Repeatable random sequence; production cars get independent seeds.
	var directions := [0, 0, 0]  # Left, straight, right from the same approach.
	var valid := true
	for visit in 48:
		approaching.road = 0
		approaching.offset = 350
		approaching.direction = 1
		approaching.turn = {}
		approaching.speed = 0
		_world._traffic.adopt_network()
		for frame in 180:
			_world._traffic.step(1.0 / 60)
			if not approaching.turn.is_empty(): break
		if approaching.turn.is_empty():
			valid = false
			continue
		var angle: float = approaching.plan.angle
		valid = valid and absf(angle) < PI - 0.1
		directions[1 if absf(angle) < 0.1 else (0 if angle < 0 else 2)] += 1
	_check(valid and directions.min() >= 8 and directions.max() <= 30, "Repeated arrivals from same approach randomly use left, straight and right without strong direction bias")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)]), PackedVector2Array([Vector2(650, 400), Vector2(650, 150)])])
	_world._place_car(Vector2(663, 250))
	var car = _world._cars[0]
	car.choice = 0
	var left := false
	var right := false
	var branch := false
	var safe := true
	for i in 7200:
		safe = _advance_cars(1.0 / 60) and safe
		left = left or car.position.x < 400
		right = right or car.position.x > 900
		branch = branch or (i > 1200 and car.road == 1)
	_check(left and right and branch and safe, "Repeated dead-end returns explore both junction exits instead of cycling between same two roads")
	var node: int = _world._roads.network.edges[car.edge].to if car.direction > 0 else _world._roads.network.edges[car.edge].from
	var choice: int = car.choice
	var plan: Dictionary = _world._traffic._plan(car, node, 26)
	_check(car.choice == choice and plan == _world._traffic._plan(car, node, 26), "Planning remains deterministic and does not consume saved route-choice state")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)]),
		PackedVector2Array([Vector2(640, 400), Vector2(640, 150)]), PackedVector2Array([Vector2(720, 400), Vector2(720, 600)])])
	for point in [Vector2(570, 413), Vector2(790, 387)]: _world._place_car(point)
	var east = _world._cars[0]
	var west = _world._cars[1]
	east.choice = 2
	west.choice = 2
	var east_passed := false
	var west_passed := false
	safe = true
	for i in 720:
		safe = _advance_cars(1.0 / 60) and safe
		east_passed = east_passed or east.position.x > 800 or east.road == 2
		west_passed = west_passed or west.position.x < 550 or west.road == 1
	_check(east_passed and west_passed and safe, "Opposing cars clear two close junctions without retaining each other's previous reservation")


func _car_editing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.CAR)
	_stroke([Vector2(500, 443)])
	var car = _world._cars[0]
	var before: Dictionary = car.capture_motion()
	_mouse(true, _screen(car.position))
	_motion_world(Vector2(750, 300))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(750, 300)))
	_check(car.capture_motion() == before and _world._dragged_car == null, "Cancelled car drag restores exact lane, motion intent and position")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_stroke([car.position, Vector2(750, 443)])
	_check(car.road == 0 and car.stopped and car.position.distance_to(Vector2(750, 443)) < 0.1, "Dragging car repositions it on free lane and parks it")
	_world._undo_last_track()
	_check(car.position == before.position and not car.stopped, "Undo car drag restores original pose and driving intent")
	_world._redo_last_action()
	var pose: Vector2 = car.position
	_tool(Action.ROAD)
	_mouse(true, _screen(Vector2(300, 200)))
	_motion_world(Vector2(1000, 200))
	_world._traffic._process(0.2)
	_check(car.position == pose, "Drawing preview pauses cars before replacing derived graph")
	_mouse(false, _screen(Vector2(1000, 200)))
	_check(car.road == 0 and car.position == pose, "Unrelated new road preserves car lane and position")
	_tool(Action.ROAD_ERASE)
	_stroke([car.position])
	_check(car.road == -1 and car.stopped and car.position == pose, "Erasing road below car parks it in place without teleporting or deleting it")
	_tool(Action.TRACK)
	_tap_world(car.position)
	_check(car.stopped and Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Tapping detached car keeps valid parked save and explains how to return it to road")
	_world._undo_last_track()
	_check(car.road == 0 and car.position == pose, "Undo road eraser restores car binding with road")
	_tool(Action.HAND)
	var bin: Vector2 = _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_stroke([car.position, car.position + Vector2(0, -80), bin])
	_check(_world._cars.is_empty(), "Car can be carried to shared trash target")
	_world._undo_last_track()
	_check(_world._cars.size() == 1 and car.position == pose, "Undo restores removed car")
	_world._reset_world()
	_check(_world._cars.is_empty(), "Reset clears personal cars")
	_world._undo_last_track()
	_check(_world._cars.size() == 1 and car.road == 0, "Undo reset restores car and road graph")


func _traffic_broadphase() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var other := Main.RoadCar.new()
	other.world = _world
	other.road = 0  # On the road: a car with no road and no lot is detached and not an obstacle.
	other.position = Vector2(900, 500)
	_world.add_child(other)
	_world._cars.append(other)
	_world._traffic._build_spacing_grid()
	var equivalent := true
	for angle in [0.0, PI / 6, PI / 2, PI]:
		other.rotation = angle
		for radius in [18.0, 20.99, 21.01, 35.0, 36.99, 37.01, 90.0]:
			for i in 24:
				var point: Vector2 = other.position + Vector2.from_angle(TAU * i / 24.0) * radius
				var heading: float = TAU * i / 17.0
				var exact: bool = _world._traffic._car_gap(point, heading, other) >= _world._traffic.GAP
				equivalent = equivalent and _world._traffic._clear_cars(null, point, heading, _world._traffic.GAP, point, heading) == exact
	_check(equivalent, "Broad-phase car clearance matches exact capsule distances at spacing boundaries and angles")
	other.turn = {"distance": 0.0}
	other.turn_curve = Main.RoadCar.curve_from(PackedVector2Array([Vector2(900, 500), Vector2(750, 500), Vector2(650, 500), Vector2(500, 500)]))
	_world._traffic._index_spacing_car(other)
	_check(not _world._traffic._clear_cars(null, Vector2(600, 500), 0, 21, Vector2(600, 500), 0), "A distant turning car still reserves the path it will drive through")
	# The same poses against the full scan of every car: the turning car's body is far outside the spacing
	# radius of each pose, only its swept reservation can refuse one.
	var reserved_equal := true
	var refused := 0
	for x in range(520, 880, 20):
		for y in [470.0, 500.0, 530.0]:
			var pose := Vector2(x, y)
			var with_grid: bool = _world._traffic._clear_cars(null, pose, 0, 21, pose, 0)
			_world._traffic._using_spacing_grid = false
			var scanned: bool = _world._traffic._clear_cars(null, pose, 0, 21, pose, 0)
			_world._traffic._using_spacing_grid = true
			reserved_equal = reserved_equal and with_grid == scanned
			refused += int(not with_grid and pose.distance_to(other.position) > 60.0)
	_check(reserved_equal and refused > 5, "The grid query and the full scan agree on poses only a far turning car's reservation refuses (%d refused)" % refused)
	other.turn = {}
	other.kind = "bus"
	other.position = Vector2(-96.1, -0.1)
	_world._traffic._index_spacing_car(other)
	var bus_clearance := true
	for x in [-160.0, -120.0, -96.0, -72.0, -48.0, -0.01, 0.01]:
		var point := Vector2(x, -0.1)
		bus_clearance = bus_clearance and _world._traffic._clear_cars(null, point, 0, 21, point, 0) == (_world._traffic._car_gap(point, 0, other) >= 21)
	_check(bus_clearance and other not in _world._traffic._spacing_grid.get(Vector2i(9, 5), []), "Grid updates moved buses across negative cells and removes their old position")
	_world._traffic._clear_spacing_grid()
	_check(not _world._traffic._using_spacing_grid, "Placement and hand movement outside a simulation step use live poses")


# --- The child's choice of exit ------------------------------------------------

const WAY_CENTER := Vector2(640, 400)


func _way_dir(degrees: float) -> Vector2:
	return Vector2.from_angle(deg_to_rad(degrees))


func _way_node(point: Vector2) -> int:
	var nodes: Array = _world._roads.network.nodes
	for i in nodes.size():
		if nodes[i].position.distance_to(point) < 2.0: return i
	return -1


func _way_roads(roads: Array) -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(roads)
	_world._traffic.adopt_network()


## Arms as separate roads from one point, in degrees clockwise on screen from the east.
func _way_junction(angles: Array, length := 600.0) -> int:
	await _way_roads(angles.map(func(angle): return PackedVector2Array([WAY_CENTER, WAY_CENTER + _way_dir(angle) * length])))
	return _way_node(WAY_CENTER)


## A driving vehicle in the lane beside `point` that heads `heading`.
func _way_car(kind: String, point: Vector2, heading: Vector2, choice := 1) -> Node2D:
	var car := _junction_car(0, 0.0, 1, kind, choice)
	car.rotation = heading.angle()
	var at: Dictionary = _world._traffic.nearest(point, 30.0, car)
	car.road = at.road
	car.offset = at.offset
	car.direction = at.direction
	_world._traffic.bind_car(car)
	car.pose()
	return car


func _way_remove(car: Node2D) -> void:
	_world._cars.erase(car)
	_world._traffic.forget_car(car)
	car.queue_free()


func _way_lane(car: Node2D) -> int:
	return car.edge * 2 + (1 if car.direction > 0 else 0)


## The offered exit of `node` whose arm points along `direction`, or -1.
func _way_exit(offer: Dictionary, node: int, direction: Vector2) -> int:
	var arms: Dictionary = _world._traffic._arms(node)
	for entry in offer.get("exits", []):
		if arms.axes[arms.keys.find(entry.exit)].dot(direction) > 0.95: return entry.exit
	return -1


## A choice seed with which the vehicle's own draw is `exit` (`same`) or another one.
func _way_seed(car: Node2D, node: int, exit: int, same: bool) -> int:
	var ports: Array = _world._roads.network.nodes[node].ports
	for choice in range(1, 400):
		car.choice = choice
		var port: Dictionary = ports[_world._traffic._exit_arm(car, node)]
		if (port.edge * 2 + (1 if port.direction < 0 else 0) == exit) == same: return choice
	return -1


## Chooses `exit` of `node` on the approach the vehicle is being offered now.
func _way_choose(car: Node2D, node: int, exit: int) -> bool:
	return _world._traffic.choose_way(car, node, _world._traffic.way_ahead(car).get("from", -1), exit)


## The same through the facade of Main.
func _way_request(id: int, node: int, exit: int) -> bool:
	return _world.request_vehicle_way(id, node, _world.vehicle_way(id).get("from", -1), exit)


## Steps the traffic until `done` answers true; false when it never does.
func _way_until(seconds: float, done: Callable) -> bool:
	for frame in roundi(seconds * 60):
		if done.call(): return true
		_world._traffic.step(1.0 / 60)
	return done.call()


func _way_gone(car: Node2D, center: Vector2, direction: Vector2) -> bool:
	var away: Vector2 = car.position - center
	return car.turn.is_empty() and away.length() > 150.0 and away.normalized().dot(direction) > 0.98


func _way_offers() -> void:
	var kinds := ["car", "bus", "truck"]
	var run := 0
	for angles in [[180, 0, 90], [180, 270, 0, 90], [180, 0, 60, 240], [180, 252, 324, 36, 108]]:
		var node := await _way_junction(angles)
		var from := _way_dir(angles[0])
		var expected: Array = angles.slice(1).map(func(angle): return (-from).angle_to(_way_dir(angle)))
		expected.sort()
		var listed := true
		var left_by := true
		for arm in range(1, angles.size()):
			var car := _way_car(kinds[run % 3], WAY_CENTER + from * 250.0, -from, 1 + run)
			run += 1
			var offer: Dictionary = _world._traffic.way_ahead(car)
			listed = listed and not offer.is_empty() and offer.node == node and offer.from == _way_lane(car) and offer.chosen == -1 and not offer.locked and offer.exits.size() == expected.size()
			if listed:
				for i in expected.size(): listed = listed and absf(offer.exits[i].angle - expected[i]) < 0.06
			var exit := _way_exit(offer, node, _way_dir(angles[arm]))
			left_by = left_by and _way_choose(car, node, exit) and _world._traffic.way_ahead(car).chosen == exit
			left_by = left_by and _way_until(20.0, func(): return _way_gone(car, WAY_CENTER, _way_dir(angles[arm]))) and car.way.is_empty()
			_way_remove(car)
		_check(listed, "Exits of a junction with arms at %s are offered from left to right at their real angles" % str(angles))
		_check(left_by, "Cars, buses and trucks leave a junction with arms at %s by the wished exit" % str(angles))


## Drives until the vehicle starts its turn at `node`, reading the offer every frame on the
## way. `honest` says that every `intended` read for that junction, and the settled offer in
## the first half of the turn, named the exit then taken; `far` and `joint` that it was also
## read before the last node on the way and while turning at one.
func _way_forecasts(car: Node2D, node: int) -> Dictionary:
	var told: Array = []
	var seen := {"far": false, "joint": false}
	var turning := _way_until(30.0, func():
		if car.turn_node == node and not car.turn.is_empty(): return true
		var offer: Dictionary = _world._traffic.way_ahead(car)
		if offer.get("node", -1) == node:
			told.append(offer.intended)
			if not car.turn.is_empty(): seen.joint = true
			elif offer.from != _way_lane(car): seen.far = true
		return false)
	var taken: int = car.plan.get("exit", -2)
	var settled: Dictionary = _world._traffic.way_ahead(car)
	var honest: bool = turning and not told.is_empty() and told.all(func(key): return key == taken) \
		and settled.get("locked", false) and settled.get("intended", -1) == taken and settled.get("seconds", -1.0) == 0.0
	return {"honest": honest, "taken": taken, "far": seen.far, "joint": seen.joint, "told": told}


## Everything `way_ahead` must leave alone.
func _way_state(car: Node2D) -> Array:
	return [car.choice, car.plan.duplicate(true), car.way.duplicate(true), _world._traffic._owners.duplicate(),
		car.won_since, car.priority_since, car.edge, car.progress, car.speed, car.turn.duplicate(true)]


func _way_reads_nothing(car: Node2D) -> bool:
	var before := _way_state(car)
	for i in 5: _world._traffic.way_ahead(car)
	return _way_state(car) == before


## Two joints, then a junction: every node on the way moves the vehicle's choice state on.
func _way_behind_joints(angles: Array) -> int:
	var fork := Vector2(590, 460)
	var roads: Array = [PackedVector2Array([Vector2(100, 400), Vector2(440, 400)]),
		PackedVector2Array([Vector2(440, 400), Vector2(500, 460)]), PackedVector2Array([Vector2(500, 460), fork])]
	roads.append_array(angles.map(func(angle): return PackedVector2Array([fork, fork + _way_dir(angle) * 500.0])))
	await _way_roads(roads)
	return _way_node(fork)


## The exit `intended` names is the one the vehicle really leaves by, with or without a wish:
## at the junction ahead and behind nodes with a single way on, for every kind and many draws.
func _way_intended() -> void:
	var kinds := ["car", "bus", "truck"]
	for behind in [false, true]:
		for arms in [2, 3]:
			var node := 0
			if behind: node = await _way_behind_joints([0, 90] if arms == 2 else [0, 90, 270])
			else: node = await _way_junction([180, 0, 90] if arms == 2 else [180, 0, 90, 270])
			var start := Vector2(380, 400) if behind else WAY_CENTER + Vector2(-200, 0)
			var honest := true
			var read_ahead := true
			var exits := {}
			var wrong: Array = []
			for run in 24:
				var car := _way_car(kinds[run % 3], start, Vector2.RIGHT, 1 + run * 7)
				var told := _way_forecasts(car, node)
				honest = honest and told.honest
				if not told.honest: wrong.append([car.kind, 1 + run * 7, told.taken, told.told.slice(0, 1)])
				read_ahead = read_ahead and (not behind or (told.far and told.joint))
				exits[told.taken] = true
				_way_remove(car)
			var place := "behind two joints" if behind else "ahead"
			_check(honest and exits.size() == arms, "Without a wish the intended exit of a junction %s with %d ways on is the one taken (%d of them, wrong %s)" % [place, arms, exits.size(), str(wrong)])
			_check(read_ahead, "The junction %s with %d ways on is read before the vehicle reaches it" % [place, arms])
			# With a wish it is the wished exit, whatever the draw would have been.
			var wished := true
			var offered: Array = []
			var first := _way_car("car", start, Vector2.RIGHT)
			offered = _world._traffic.way_ahead(first).get("exits", []).map(func(entry): return entry.exit)
			_way_remove(first)
			for i in offered.size():
				var car := _way_car(kinds[i % 3], start, Vector2.RIGHT, 1 + i)
				wished = wished and _way_choose(car, node, offered[i]) and _world._traffic.way_ahead(car).intended == offered[i]
				var told := _way_forecasts(car, node)
				wished = wished and told.honest and told.taken == offered[i]
				_way_remove(car)
			_check(wished and offered.size() == arms, "With a wish the intended exit of a junction %s with %d ways on is the wished one" % [place, arms])
			# Reading the offer changes nothing: from afar, planned at the line and while turning.
			var reader := _way_car("car", start, Vector2.RIGHT, 5)
			var quiet := _way_reads_nothing(reader)
			var planned := _way_until(30.0, func(): return reader.plan.get("node", -1) == node and _world._traffic._owners.get(node) == reader)
			quiet = quiet and planned and _way_reads_nothing(reader)
			var turned := _way_until(30.0, func(): return reader.turn_node == node and not reader.turn.is_empty())
			quiet = quiet and turned and _way_reads_nothing(reader)
			_check(quiet, "Reading the offer of a junction %s with %d ways on changes no traffic state" % [place, arms])


func _way_pass_through() -> void:
	# A bent joint of two roads, then a junction with two ways on.
	var joint := Vector2(500, 400)
	var fork := Vector2(700, 600)
	await _way_roads([PackedVector2Array([Vector2(100, 400), joint]), PackedVector2Array([joint, fork]),
		PackedVector2Array([fork, Vector2(700, 1100)]), PackedVector2Array([fork, Vector2(1200, 600)])])
	var node := _way_node(fork)
	var car := _way_car("car", Vector2(250, 400), Vector2.RIGHT)
	var far: Dictionary = _world._traffic.way_ahead(car)
	car.speed_scale = 2.0
	var early: Dictionary = _world._traffic.way_ahead(car)
	car.speed_scale = 1.0
	_check(far.is_empty() and early.get("node", -1) == node and _world._roads.network.nodes[_way_node(joint)].ports.size() == 2, "A junction is offered about four seconds ahead, so a faster vehicle is asked earlier")
	var shown := _way_until(10.0, func(): return not _world._traffic.way_ahead(car).is_empty())
	var offer: Dictionary = _world._traffic.way_ahead(car)
	_check(shown and offer.node == node and offer.from != _way_lane(car) and offer.distance > 260.0 and offer.distance <= 320.0, "The offer looks through a joint with one way on (distance %.0f)" % offer.get("distance", -1.0))
	car.speed_scale = 1.5
	var faster: Dictionary = _world._traffic.way_ahead(car)
	car.speed_scale = 1.0
	_check(is_equal_approx(offer.get("seconds", -1.0), offer.distance / 80.0) and is_equal_approx(faster.get("seconds", -1.0), faster.distance / 120.0), "The offer tells the seconds left at the vehicle's own pace")
	var exit := _way_exit(offer, node, Vector2.DOWN)
	car.choice = 1
	_way_choose(car, node, exit)
	var held := _way_until(20.0, func(): return car.turn.is_empty() and _way_lane(car) == offer.from)
	_check(held and car.way.get("exit", -1) == exit and _way_until(20.0, func(): return _way_gone(car, fork, Vector2.DOWN)), "A wish survives the turn at the joint and decides the junction behind it")
	# A dead-end stub too short for a truck offers it no way on, though a car may turn into it.
	await _way_roads([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)]), PackedVector2Array([Vector2(500, 400), Vector2(500, 445)]),
		PackedVector2Array([Vector2(900, 400), Vector2(900, 100)]), PackedVector2Array([Vector2(900, 400), Vector2(900, 800)])])
	car = _way_car("car", Vector2(420, 400), Vector2.RIGHT)
	var short: Dictionary = _world._traffic.way_ahead(car)
	_way_remove(car)
	car = _way_car("truck", Vector2(420, 400), Vector2.RIGHT)
	car.speed_scale = 2.0
	_check(short.get("node", -1) == _way_node(Vector2(500, 400)) and _world._traffic.way_ahead(car).get("node", -1) == _way_node(Vector2(900, 400)), "A dead-end stub too short to turn round in is passed by")
	# A loop without any junction ends the search.
	await _way_roads([PackedVector2Array(range(13).map(func(i): return WAY_CENTER + _way_dir(30.0 * (i % 12)) * 120.0))])
	car = _way_car("car", WAY_CENTER + Vector2(120, 0), Vector2.DOWN)
	car.speed_scale = 2.0
	_check(car.edge >= 0 and _world._traffic.way_ahead(car).is_empty(), "A loop road without a junction offers nothing")


## The patience rule may commit a waiting vehicle into a dead-end stub that is not on offer,
## at a node with a single way on. The junction behind that node is then not ahead of it.
func _way_committed_stub() -> void:
	await _way_roads([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)]), PackedVector2Array([Vector2(500, 400), Vector2(500, 445)]),
		PackedVector2Array([Vector2(900, 400), Vector2(900, 100)]), PackedVector2Array([Vector2(900, 400), Vector2(900, 800)])])
	var near := _way_node(Vector2(500, 400))
	var node := _way_node(Vector2(900, 400))
	var car := _way_car("truck", Vector2(420, 400), Vector2.RIGHT)
	car.speed_scale = 2.0
	var offer: Dictionary = _world._traffic.way_ahead(car)
	var wished: bool = offer.get("node", -1) == node and _way_choose(car, node, _way_exit(offer, node, Vector2.UP))
	var way: Dictionary = car.way.duplicate()
	var network = _world._roads.network
	var trim: float = _world._traffic._trim(car.edge, near)
	var plans := {}
	for port in network.nodes[near].ports:
		if port.edge != car.edge: plans[network.edges[port.edge].road] = _world._traffic._plan(car, near, trim, -1, 1.0, port)
	# The way on is road 0, the stub road 1.
	car.plan = plans.get(0, {})
	var onward: bool = not car.plan.is_empty() and _world._traffic.way_ahead(car).get("node", -1) == node
	car.plan = plans.get(1, {})
	var committed: bool = not car.plan.is_empty() and _world._traffic.way_ahead(car).is_empty()
	_check(wished and onward and committed, "A vehicle committed into a stub that is not on offer is promised no junction behind it")
	_check(car.way == way and _world._traffic._way_still_ahead(car), "Its wish for that junction is kept")


func _way_change_of_mind() -> void:
	var node := await _way_junction([180, 270, 0, 90])
	var car := _way_car("car", WAY_CENTER + Vector2(-200, 0), Vector2.RIGHT)
	# Slow enough to plan its turn while it can still stop before the line.
	car.speed_scale = 0.5
	var offer: Dictionary = _world._traffic.way_ahead(car)
	var left := _way_exit(offer, node, Vector2.UP)
	var right := _way_exit(offer, node, Vector2.DOWN)
	var id := car.get_instance_id()
	var refused: bool = not _way_choose(car, node + 50, right) and not _way_choose(car, node, 987654) and car.way.is_empty()
	refused = refused and not _world.request_vehicle_way(id + 1, node, offer.from, right) and _world.vehicle_way(id + 1).is_empty()
	_check(refused, "A junction, exit or vehicle that is not on offer is refused without a change")
	_check(_world.vehicle_way(id) == offer and _way_request(id, node, right) and car.way == {"node": node, "from": _way_lane(car), "exit": right}, "The main facade offers the same choice and takes the wish")
	offer.exits.clear()
	_check(_world._traffic.way_ahead(car).exits.size() == 3, "A view may keep and change the returned offer")
	var planned := _way_until(10.0, func(): return car.plan.get("node", -1) == node and _world._traffic._owners.get(node) == car)
	planned = planned and car.plan.exit == right
	car.won_since = 1.0
	car.priority_since = 2.0
	var repeated: bool = _way_choose(car, node, right) and car.plan.get("exit", -1) == right and _world._traffic._owners.get(node) == car and car.won_since == 1.0
	_check(planned and repeated, "Choosing the exit already planned keeps the plan and the reservation")
	car.impatient = true
	var changed: bool = _way_choose(car, node, left) and car.plan.is_empty() and not _world._traffic._owners.has(node)
	_check(changed and car.won_since < 0.0 and car.priority_since == 2.0 and not car.impatient, "Changing the wish gives back what was granted for the old turn, but not the time spent giving way")
	car.priority_since = -1.0
	_world._traffic.step(1.0 / 60)
	_check(car.plan.get("exit", -1) == left, "The next substep plans the new exit")
	var settled := _way_until(10.0, func(): return _world._traffic.way_ahead(car).get("locked", false))
	var line_open: bool = car.turn.is_empty()
	var kept: bool = not _way_choose(car, node, right) and car.way.exit == left
	_check(settled and line_open and kept, "Once the vehicle can no longer stop before the line the choice is settled")
	_way_until(10.0, func(): return not car.turn.is_empty())
	offer = _world._traffic.way_ahead(car)
	_check(offer.get("locked", false) and offer.chosen == left and offer.distance == 0.0 and not _way_choose(car, node, right) and car.turn.road >= 0, "During the first half of the turn the finished junction stays reported, settled")
	_check(_way_until(20.0, func(): return _way_gone(car, WAY_CENTER, Vector2.UP)) and car.way.is_empty(), "The vehicle leaves by the last wish and the wish ends with the turn")


## An arrow shown on one approach must not choose once the vehicle reaches the same node by
## another arm, as after a short loop.
func _way_other_approach() -> void:
	var node := await _way_junction([180, 270, 0, 90])
	var car := _way_car("car", WAY_CENTER + Vector2(-200, 0), Vector2.RIGHT)
	var id := car.get_instance_id()
	var old: Dictionary = _world.vehicle_way(id)
	car.rotation = Vector2.UP.angle()
	var at: Dictionary = _world._traffic.nearest(WAY_CENTER + Vector2(0, 200), 30.0, car)
	car.road = at.road
	car.offset = at.offset
	car.direction = at.direction
	_world._traffic.bind_car(car)
	car.pose()
	var offer: Dictionary = _world.vehicle_way(id)
	# North is on offer from both approaches, so only the approach can refuse it.
	var north := _way_exit(offer, node, Vector2.UP)
	var same: bool = offer.get("node", -1) == node and offer.from != old.from and north == _way_exit(old, node, Vector2.UP) and north >= 0
	_check(same and not _world.request_vehicle_way(id, node, old.from, north) and car.way.is_empty(), "A choice made for another approach of the same junction is refused")
	_check(_world.request_vehicle_way(id, node, offer.from, north) and car.way.from == offer.from, "The choice for the live approach is taken")


func _way_short_link() -> void:
	var second := WAY_CENTER + Vector2(230, 0)
	await _way_roads([PackedVector2Array([Vector2(40, 400), second + Vector2(500, 0)]),
		PackedVector2Array([WAY_CENTER + Vector2(0, -400), WAY_CENTER + Vector2(0, 400)]),
		PackedVector2Array([second + Vector2(0, -400), second + Vector2(0, 400)])])
	var first := _way_node(WAY_CENTER)
	var next := _way_node(second)
	var car := _way_car("car", WAY_CENTER + Vector2(-300, 0), Vector2.RIGHT)
	_way_choose(car, first, _way_exit(_world._traffic.way_ahead(car), first, Vector2.RIGHT))
	var offered := _way_until(15.0, func(): return not car.turn.is_empty() and _world._traffic.way_ahead(car).get("node", -1) == next)
	var offer: Dictionary = _world._traffic.way_ahead(car)
	var exit := _way_exit(offer, next, Vector2.DOWN)
	car.choice = _way_seed(car, next, exit, false) if offered else car.choice
	var taken: bool = offered and _way_choose(car, next, exit)
	_check(taken and not car.turn.is_empty(), "The next junction is offered in the second half of a turn")
	_check(_way_until(20.0, func(): return car.turn.is_empty()) and car.way.get("node", -1) == next and _way_until(20.0, func(): return _way_gone(car, second, Vector2.DOWN)), "A wish made during a turn survives its end and decides the next junction")


## A bus terminal keeps a stub too short for a truck on offer; removing it leaves the roads
## as they are, so the offer must be forgotten without them changing.
func _way_terminal_removed() -> void:
	var road := PackedVector2Array([Vector2(40, 400), Vector2(700, 400)])
	await _way_roads([road])
	_tool(Action.BUS_TERMINAL)
	_stroke([Vector2(700, 400)])
	var terminal = _world._features[0] if _world._features.size() == 1 else null
	# A road drawn so near the end that only the terminal makes the stub a way to go.
	_world._roads.replace([road, PackedVector2Array([Vector2(640, 100), Vector2(640, 700)])])
	_world._traffic.adopt_network()
	var node := _way_node(Vector2(640, 400))
	var car := _way_car("truck", Vector2(400, 400), Vector2.RIGHT)
	var offer: Dictionary = _world._traffic.way_ahead(car)
	var stub := _way_exit(offer, node, Vector2.RIGHT)
	var before: bool = terminal != null and offer.get("exits", []).size() == 3 and stub >= 0 and _way_choose(car, node, stub)
	var serial: int = _world._roads.network.serial
	if terminal != null:
		_world._begin_feature(terminal.position, terminal)
		_world._remove_carried()
	offer = _world._traffic.way_ahead(car)
	_check(before and terminal not in _world._features and _world._roads.network.serial == serial, "A terminal is removed without a new road network")
	_check(offer.get("exits", []).size() == 2 and offer.chosen == -1 and car.way.is_empty(), "The stub it kept on offer is gone with it, and so is the wish for it")


func _way_red_light() -> void:
	var node := await _way_junction([180, 270, 0, 90])
	var placed: bool = _world._roads.apply_traffic_light(node).changed
	_world._traffic.step(1.0 / 60)
	var info: Dictionary = _world._roads.signal_nodes[node]
	var from := Vector2.ZERO
	var arm := -1
	for direction in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
		var probe := _way_car("car", WAY_CENTER + direction * 150.0, -direction)
		var at: int = info.lane_to_arm.get(_way_lane(probe), -1)
		if arm < 0 and at >= 0 and _world._traffic.signal_aspect(node, at) != TrafficLights.ASPECT_GREEN:
			arm = at
			from = direction
		_way_remove(probe)
	var car := _way_car("car", WAY_CENTER + from * 150.0, -from)
	var waits := _way_until(8.0, func(): return car.waiting and car.wait_seconds > 0.5)
	var red: bool = _world._traffic.signal_aspect(node, arm) != TrafficLights.ASPECT_GREEN
	var offer: Dictionary = _world._traffic.way_ahead(car)
	var direction := from.rotated(PI * 0.5)
	var exit := _way_exit(offer, node, direction)
	car.choice = _way_seed(car, node, exit, false)
	var accepted: bool = not offer.get("locked", true) and _way_choose(car, node, exit)
	_check(placed and waits and red and accepted and car.turn.is_empty(), "A vehicle standing at a red light still takes a wish")
	# The aspect in the step the turn starts: a standing vehicle may not start on yellow.
	var aspect := [-1]
	var left := _way_until(40.0, func():
		if aspect[0] < 0 and not car.turn.is_empty(): aspect[0] = _world._traffic.signal_aspect(node, arm)
		return _way_gone(car, WAY_CENTER, direction))
	_check(left and aspect[0] == TrafficLights.ASPECT_GREEN, "It starts its turn on green and leaves by the wished exit (aspect %d)" % aspect[0])


func _way_blocked_exit() -> void:
	var results: Array = []
	for wished in [false, true]:
		var node := await _way_junction([180, 270, 0, 90])
		var blocker := _way_car("car", WAY_CENTER + Vector2(0, 52), Vector2.DOWN)
		blocker.stopped = true
		var car := _way_car("car", WAY_CENTER + Vector2(-200, 0), Vector2.RIGHT)
		var exit := _way_exit(_world._traffic.way_ahead(car), node, Vector2.DOWN)
		# Without a wish the vehicle draws the blocked exit; with one it draws another.
		car.choice = _way_seed(car, node, exit, not wished)
		if wished: _way_choose(car, node, exit)
		if not wished:
			# The intention is the blocked exit at first, then the one the vehicle frees itself by.
			var intentions: Array = [_world._traffic.way_ahead(car).intended]
			var freed := [-2]
			results.append(_way_until(25.0, func():
				var offer: Dictionary = _world._traffic.way_ahead(car)
				if car.turn.is_empty() and offer.get("node", -1) == node and offer.intended != intentions[-1]: intentions.append(offer.intended)
				elif not car.turn.is_empty() and car.turn_node == node: freed[0] = car.plan.exit
				return car.position.y < WAY_CENTER.y - 100.0 or car.position.x > WAY_CENTER.x + 100.0))
			_check(intentions.size() == 2 and intentions[0] == exit and intentions[1] == freed[0] and freed[0] != exit, "A blocked exit moves the intention to the one the vehicle frees itself by (%s, left by %d)" % [str(intentions), freed[0]])
			continue
		for frame in 25 * 60: _world._traffic.step(1.0 / 60)
		results.append(car.turn.is_empty() and car.position.x < WAY_CENTER.x - 20.0 and car.wait_seconds > 10.0 and car.way.get("exit", -1) == exit)
		blocker.stopped = false
		results.append(_way_until(30.0, func(): return _way_gone(car, WAY_CENTER, Vector2.DOWN)))
	_check(results[0], "Without a wish a vehicle held by a blocked exit frees itself by another one")
	_check(results[1], "A wished exit that stays blocked means waiting, through every retry and patience")
	_check(results[2], "Once the wished exit is free the vehicle takes it")


func _way_level_crossing() -> void:
	# Standing on the rails just before the junction with the wished exit blocked, a vehicle
	# holding a train leaves by any clear exit instead.
	await _fresh()
	_world._traffic.set_process(false)
	var train := _crossing_test_train(WAY_CENTER + Vector2(-52, -300), WAY_CENTER + Vector2(-52, 300))
	train.park_at(20.0)
	_world._roads.replace([180, 270, 0, 90].map(func(angle): return PackedVector2Array([WAY_CENTER, WAY_CENTER + _way_dir(angle) * 600.0])))
	_world._traffic.adopt_network()
	var gate = _world._roads.crossings[0].feature
	gate.set_process(false)
	var node := _way_node(WAY_CENTER)
	var blocker := _way_car("car", WAY_CENTER + Vector2(0, 52), Vector2.DOWN)
	blocker.stopped = true
	var car := _way_car("car", WAY_CENTER + Vector2(-200, 0), Vector2.RIGHT)
	var exit := _way_exit(_world._traffic.way_ahead(car), node, Vector2.DOWN)
	var accepted := _way_choose(car, node, exit)
	car.progress = _world._roads.network.edges[car.edge].length - _world._traffic._trim(car.edge, node) - 8.0
	car.pose()
	train.park_at(180.0)
	train.set_stopped(false)
	var held: bool = accepted and _world._traffic.on_crossing(car) and _world._traffic.train_crossing_limit(train) == 0
	var safe := true
	var aside := false
	var repeated := []
	for frame in 20 * 60:
		train._process(1.0 / 60)
		gate._process(1.0 / 60)
		_world._traffic.step(1.0 / 60)
		# The highlighted arrow tapped again once another way off the rails is planned.
		if repeated.is_empty() and car.turn.is_empty() and car.plan.get("exit", exit) != exit:
			var plan: Dictionary = car.plan.duplicate()
			var shown: bool = _world.vehicle_way(car.get_instance_id()).get("chosen", -1) == exit
			var answer := _way_request(car.get_instance_id(), node, exit)
			repeated = [shown, answer, car.plan == plan, _world._traffic._owners.get(node) == car]
		safe = safe and _world._traffic._crossing_body_clear(car.position, car.rotation, train, car)
		# Out by the north or the east arm, never past the vehicle standing in the south one.
		aside = aside or (car.turn.is_empty() and (car.position.y < WAY_CENTER.y - 100.0 or car.position.x > WAY_CENTER.x + 100.0))
	_check(held and aside and car.way.is_empty(), "A vehicle holding a train on a level crossing leaves by another exit than the blocked wished one, which ends the wish")
	_check(safe and train.cars[0].position.y > WAY_CENTER.y + 60.0, "The held train then passes without touching it")
	_check(repeated == [true, true, true, true], "Repeating the wish leaves the way off the rails planned and reserved (%s)" % str(repeated))


## A closed crossing just behind the junction holds the wished exit like any other.
func _way_closed_crossing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var train := _crossing_test_train(WAY_CENTER + Vector2(-300, 78), WAY_CENTER + Vector2(300, 78))
	train.park_at(60.0)
	_world._roads.replace([180, 270, 0, 90].map(func(angle): return PackedVector2Array([WAY_CENTER, WAY_CENTER + _way_dir(angle) * 600.0])))
	_world._traffic.adopt_network()
	var node := _way_node(WAY_CENTER)
	train.park_at(300.0)
	var gate = _world._roads.rail_crossings[0].feature
	gate.set_process(false)
	gate._process(0.0)
	var car := _way_car("car", WAY_CENTER + Vector2(-200, 0), Vector2.RIGHT)
	var exit := _way_exit(_world._traffic.way_ahead(car), node, Vector2.DOWN)
	car.choice = _way_seed(car, node, exit, false)
	_way_choose(car, node, exit)
	for frame in 12 * 60: _world._traffic.step(1.0 / 60)
	var waits: bool = car.turn.is_empty() and car.position.x < WAY_CENTER.x - 20.0 and car.way.get("exit", -1) == exit
	train.park_at(60.0)
	var left := _way_until(30.0, func():
		gate._process(1.0 / 60)
		return car.turn.is_empty() and car.position.y > WAY_CENTER.y + 200.0)
	_check(waits and left, "A closed crossing right behind the wished exit is waited for (%s, %s)" % [str(waits), str(left)])


## A turn already started toward the wished exit holds a train and is backed out of: the
## wish stays, can be changed again, and decides the second attempt.
func _way_crossing_retreat() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var train := _crossing_test_train(Vector2(640, 100), Vector2(640, 660))
	train.park_at(60.0)
	_world._roads.replace([PackedVector2Array([Vector2(340, 400), Vector2(920, 400)]), PackedVector2Array([Vector2(630, 400), Vector2(630, 170)])])
	_world._traffic.adopt_network()
	var gate = _world._roads.crossings[0].feature
	gate.set_process(false)
	var node := _way_node(Vector2(630, 400))
	var bus := _way_car("bus", Vector2(460, 400), Vector2.RIGHT)
	var north := _way_exit(_world._traffic.way_ahead(bus), node, Vector2.UP)
	bus.choice = _way_seed(bus, node, north, false)
	var accepted := _way_choose(bus, node, north)
	for frame in 10 * 60:
		if not bus.turn.is_empty() and bus.turn.distance >= 10.0: break
		gate._process(1.0 / 60)
		_world._traffic.step(1.0 / 60)
	var started: bool = accepted and not bus.turn.is_empty() and _world._traffic.on_crossing(bus)
	train.park_at(275.0)
	train.set_stopped(false)
	var held: bool = _world._traffic.train_crossing_limit(train) == 0
	var retreated := false
	var unwound := {}
	var safe := true
	var gone := false
	for frame in 20 * 60:
		var previous := bus.position
		train._process(1.0 / 60)
		gate._process(1.0 / 60)
		_world._traffic.step(1.0 / 60)
		safe = safe and _world._traffic._crossing_body_clear(bus.position, bus.rotation, train, bus) and previous.distance_to(bus.position) < 2.0
		retreated = retreated or bus.crossing_retreat
		if retreated and unwound.is_empty() and bus.turn.is_empty():
			unwound = _world._traffic.way_ahead(bus)
		gone = bus.turn.is_empty() and bus.position.y < 340.0
		if gone: break
	_check(started and held and retreated and unwound.get("chosen", -1) == north and not unwound.get("locked", true), "Backing out of a started turn keeps the wish, open to change again (%s, %s, %s, %s)" % [started, held, retreated, unwound.get("chosen", -1)])
	_check(safe and gone and bus.way.is_empty() and train.cars[0].position.y > 470.0, "After the train the vehicle takes the wished exit, which ends the wish")


func _way_right_of_way() -> void:
	var node := await _way_junction([180, 270, 0, 90])
	var car := _way_car("car", WAY_CENTER + Vector2(-90, 0), Vector2.RIGHT)
	var oncoming := _way_car("car", WAY_CENTER + Vector2(90, 0), Vector2.LEFT)
	var offer: Dictionary = _world._traffic.way_ahead(car)
	var left := _way_exit(offer, node, Vector2.UP)
	var straight := _way_exit(offer, node, Vector2.RIGHT)
	car.choice = _way_seed(car, node, straight, true)
	_way_choose(oncoming, node, _way_exit(_world._traffic.way_ahead(oncoming), node, Vector2.LEFT))
	var arms: Dictionary = _world._traffic._arms(node)
	var drawn: Array = [_world._traffic._turn_side(car, node, arms), _world._traffic._right_of_way(car, node)]
	_way_choose(car, node, left)
	var wished: Array = [_world._traffic._turn_side(car, node, arms), _world._traffic._right_of_way(car, node)]
	_check(drawn == [0, 0] and wished == [-1, 1], "Right of way and the blinker see the wished turn before any plan exists (%s, %s)" % [str(drawn), str(wished)])
	var started: Array = []
	var blinked := [false]
	_way_until(20.0, func():
		blinked[0] = blinked[0] or car.signal_side == -1
		for vehicle in [car, oncoming]:
			if not vehicle.turn.is_empty() and vehicle not in started: started.append(vehicle)
		return started.size() == 2)
	_check(started == [oncoming, car] and blinked[0], "A vehicle wished to turn left gives way to the oncoming one and signals left")


## A vehicle holding the junction to go straight is turned left while an oncoming one waits:
## the old reservation must not carry it across the oncoming vehicle's path.
func _way_oncoming(lights: bool) -> void:
	var node := await _way_junction([180, 270, 0, 90])
	var from := Vector2.LEFT
	if lights:
		_world._roads.apply_traffic_light(node)
		_world._traffic.step(1.0 / 60)
		var info: Dictionary = _world._roads.signal_nodes[node]
		for direction in [Vector2.LEFT, Vector2.UP]:
			var probe := _way_car("car", WAY_CENTER + direction * 90.0, -direction)
			if _world._traffic.signal_aspect(node, info.lane_to_arm[_way_lane(probe)]) == TrafficLights.ASPECT_GREEN: from = direction
			_way_remove(probe)
	var car := _way_car("car", WAY_CENTER + from * 60.0, -from)
	var oncoming := _way_car("car", WAY_CENTER - from * 100.0, from)
	car.speed_scale = 0.5
	oncoming.speed_scale = 0.5
	var offer: Dictionary = _world._traffic.way_ahead(car)
	var left := _way_exit(offer, node, (-from).rotated(-PI * 0.5))
	var straight := _way_exit(offer, node, -from)
	car.choice = _way_seed(car, node, straight, true)
	_way_choose(oncoming, node, _way_exit(_world._traffic.way_ahead(oncoming), node, from))
	var held := _way_until(5.0, func(): return _world._traffic._owners.get(node) == car and car.plan.get("node", -1) == node and oncoming.junction_held and not _world._traffic.way_ahead(car).get("locked", true))
	var released: bool = held and _way_choose(car, node, left) and _world._traffic._owners.get(node) != car
	# The oncoming vehicle's own reservation is never touched.
	var taken := _way_until(2.0, func(): return _world._traffic._owners.get(node) == oncoming)
	var untouched: bool = taken and _way_choose(car, node, straight) and _way_choose(car, node, left) and _world._traffic._owners.get(node) == oncoming
	var started: Array = []
	_way_until(30.0, func():
		for vehicle in [car, oncoming]:
			if not vehicle.turn.is_empty() and vehicle not in started: started.append(vehicle)
		return started.size() == 2)
	var order: Array = started.map(func(vehicle): return "car" if vehicle == car else "oncoming")
	var where := "on green" if lights else "without lights"
	_check(released and untouched, "A changed exit gives back the vehicle's own reservation and no other %s (%s, %s, %s)" % [where, held, released, untouched])
	_check(order == ["oncoming", "car"], "A vehicle turned left at the line waits for the oncoming one %s (%s)" % [where, str(order)])


func _way_lifecycle() -> void:
	var node := await _way_junction([180, 270, 0, 90])
	var car := _way_car("car", WAY_CENTER + Vector2(-300, 0), Vector2.RIGHT)
	var id := car.get_instance_id()
	var exit := _way_exit(_world._traffic.way_ahead(car), node, Vector2.DOWN)
	var wish := func() -> bool: return _way_request(id, node, exit)
	var accepted: bool = wish.call()
	var motion: Dictionary = car.capture_motion()
	_check(accepted and not motion.has("way") and not JSON.stringify(Main.WorldStore.capture(_world)).contains("\"way\""), "A wish is neither part of the vehicle's state nor saved")
	car.restore_motion(motion)
	_check(car.way.is_empty(), "Restoring a vehicle drops the wish")
	_world._traffic.bind_car(car)
	car.stopped = false
	car.way = {"node": node, "from": _way_lane(car), "exit": 987654}
	var stale: Dictionary = _world._traffic.way_ahead(car)
	_check(stale.chosen == -1 and car.way.is_empty(), "A wish whose exit is gone is dropped")
	wish.call()
	car.direction = -car.direction
	_world._traffic.bind_car(car)
	_check(car.way.is_empty(), "A wish is dropped once its junction is no longer ahead")
	car.direction = -car.direction
	_world._traffic.bind_car(car)
	car.pose()
	var other := _way_car("car", WAY_CENTER + Vector2(-300, 0), Vector2.LEFT)
	other.stopped = true
	accepted = wish.call()
	var refused_turn: bool = not _world._traffic.turn_around(car)
	_check(accepted and refused_turn and car.way.get("exit", -1) == exit, "A refused turn round keeps the wish")
	_way_remove(other)
	_check(_world._traffic.turn_around(car) and car.way.is_empty(), "Turning round drops the wish")
	_world._traffic.turn_around(car)
	accepted = wish.call()
	var started: bool = _world.request_free_drive_start(id)
	var during: bool = car.way.is_empty() and _world.vehicle_way(id).is_empty() and not wish.call()
	_world.request_free_drive_stop(true)
	_check(accepted and started and during and car.way.is_empty() and car.road >= 0, "Free Drive drops the wish, offers nothing while driving and hands back without one")
	_world._action_before = _world._capture_history_state()
	car.color = Color.GREEN
	_world._commit_object_action()
	_world._action_before = {}
	accepted = wish.call()
	_world._undo_last_track()
	_check(accepted and car.color != Color.GREEN and car.way.is_empty() and car in _world._cars, "Undo drops the wish")
	car.stopped = false
	accepted = wish.call()
	_world._traffic.adopt_network()
	_check(accepted and car.way.is_empty(), "Adopting the network again drops every wish")
	accepted = wish.call()
	var roads: Array = _world._roads.paths.duplicate()
	roads.append(PackedVector2Array([Vector2(100, 1100), Vector2(400, 1100)]))
	_world._roads.replace(roads)
	var pending: bool = _world.vehicle_way(id).is_empty() and not wish.call()
	_world._traffic.reconcile()
	_check(accepted and pending and car.way.is_empty() and _world.vehicle_way(id).get("chosen", 0) == -1, "A road edit drops the wish and the choice is offered afresh")
	car.stopped = false
	node = _way_node(WAY_CENTER)
	exit = _way_exit(_world._traffic.way_ahead(car), node, Vector2.DOWN)
	accepted = _way_request(id, node, exit)
	_world._traffic.remap_geometry(_world._roads.paths.duplicate())
	_check(accepted and car.way.is_empty(), "Remapped roads drop the wish")
	node = _way_node(WAY_CENTER)
	exit = _way_exit(_world._traffic.way_ahead(car), node, Vector2.DOWN)
	accepted = _way_request(id, node, exit)
	car.parked_lot = _world
	var parked: bool = _world.vehicle_way(id).is_empty()
	car.parked_lot = null
	_way_remove(car)
	_check(accepted and parked and car.way.is_empty() and _world.vehicle_way(id).is_empty(), "A parked or removed vehicle offers nothing and keeps no wish")


## A grid of junctions full of vehicles: no calm vehicle may overlap another, nobody may
## stand for good, and every wish that a turn uses must be the exit taken.
func _way_dense_grid() -> void:
	var results: Array = []
	for wishing in [false, true]:
		var roads: Array = []
		for y in [250.0, 520.0, 790.0]: roads.append(PackedVector2Array([Vector2(60, y), Vector2(1240, y)]))
		for x in [300.0, 640.0, 980.0]: roads.append(PackedVector2Array([Vector2(x, 60), Vector2(x, 990)]))
		await _way_roads(roads)
		var network = _world._roads.network
		for road in network.curves.size():
			var length: float = network.curves[road].get_baked_length()
			for slot in 3:
				var car := _junction_car(road, 80.0 + slot * (length - 160.0) / 3.0 + road * 9.0, 1 if slot % 2 == 0 else -1, ["car", "car", "bus", "car", "truck"][(road + slot) % 5], 500 + road * 41 + slot * 13)
				_world._traffic.bind_car(car)
				car.pose()
		var dice := RandomNumberGenerator.new()
		dice.seed = 20261227
		var seen := {}
		var turning := {}
		var result := {"overlaps": 0, "still": 0.0, "honoured": 0, "broken": 0, "travelled": 0.0}
		for car in _world._cars: seen[car] = [car.position, 0.0, car.position]
		for frame in 150 * 60:
			if wishing and frame % 20 == 0:
				for car in _world._cars:
					var offer: Dictionary = _world._traffic.way_ahead(car)
					if offer.is_empty() or offer.locked or (offer.chosen >= 0 and dice.randf() > 0.05): continue
					_way_choose(car, offer.node, offer.exits[dice.randi_range(0, offer.exits.size() - 1)].exit)
			_world._traffic.step(1.0 / 60)
			for car in _world._cars:
				if car.turn.is_empty(): turning.erase(car)
				elif not turning.has(car):
					turning[car] = true
					if car.way.has("taken"):
						var target: Dictionary = network.locate(car.turn.road, car.turn.offset, car.turn.direction)
						var taken: int = target.edge * 2 + (1 if car.turn.direction < 0 else 0)
						result["honoured" if taken == car.way.exit else "broken"] += 1
				var record: Array = seen[car]
				result.travelled += car.position.distance_to(record[2])
				record[2] = car.position
				if car.position.distance_squared_to(record[0]) > 4.0:
					record[0] = car.position
					record[1] = 0.0
				else: record[1] += 1.0 / 60
				result.still = maxf(result.still, record[1])
			if frame % 6 != 0: continue
			for i in _world._cars.size():
				for j in range(i + 1, _world._cars.size()):
					var a: Node2D = _world._cars[i]
					var b: Node2D = _world._cars[j]
					if a.impatient or b.impatient or a.position.distance_squared_to(b.position) > 6400.0 or _world._traffic._oncoming(a, b): continue
					if _world._traffic._car_gap(a.position, a.rotation, b, a) < HAIRPIN_BODY_FLOOR: result.overlaps += 1
		results.append(result)
	print("WAY dense grid: without %s; with %s" % [str(results[0]), str(results[1])])
	var free: Dictionary = results[0]
	var wishes: Dictionary = results[1]
	_check(wishes.honoured >= 40 and wishes.broken == 0, "Every wish a turn uses in a dense grid is the exit taken (%d, %d other)" % [wishes.honoured, wishes.broken])
	_check(wishes.overlaps <= free.overlaps, "Random wishes add no overlapping vehicles (%d, without %d)" % [wishes.overlaps, free.overlaps])
	_check(wishes.still <= maxf(30.0, free.still + 10.0) and wishes.travelled > free.travelled * 0.8, "Random wishes leave nobody standing for good (longest %.1f s, without %.1f s)" % [wishes.still, free.still])
