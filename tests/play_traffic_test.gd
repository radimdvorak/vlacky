extends "res://tests/play_suite_base.gd"
const PersonLooks := preload("res://scripts/person_looks.gd")
const Watch := preload("res://tests/simulation/play_watch.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
## Capsule gap below which two vehicle bodies would overlap (two bodies of radius 8).
const HAIRPIN_BODY_FLOOR := 16.0
## Doprava: auta, autobusy, parkování, lodě, zastávky a nádraží a vozidla v provozu podél tratí a silnic.

func _run() -> void:
	_saved_buses = _bus_levels()
	_suite_label = "Play traffic"
	await _fresh()
	var scenarios := [
		_personal_cars, _buses_and_stops, _bus_terminals, _boats, _parking_lots, _engine_depot, _car_passengers, _vehicle_turning, _forest_roads,
		_forest_junctions_and_bridges, _auto_trains, _station_helpers, _station_trips, _bus_trips, _terminal_trips, _auto_parking, _parking_backout_yields,
		_pulled_out_close_ahead, _detached_cars_are_not_obstacles, _turn_separating_then_closing, _turn_safe_clearance, _fuel_station, _waiting_wave,
		_following_bends_and_passing, _traffic_with_overtaking, _corner_dead_end_traffic, _short_stub_bus_deadlock, _hairpin_bus_car_mutual_block, _mutual_block_pass_through, _fold_follower_mutual_block, _stop_early_rescue_checks, _crossing_open_mutual_block, _stopped_car_at_dead_end, _stopped_car_in_turn, _stopped_car_queue, _stopped_car_overtaken, _stopped_car_at_crossing, _car_held_by_automatic_crossing, _automatic_crossing_attribution, _train_hold_shallow_crossing, _stopped_car_owns_node, _stopped_car_chain, _real_deadlock_near_stop, _bus_traffic, _car_traffic, _slow_frame_traffic,
		_multi_vehicle_junction_stall, _turn_beside_crossing_queue, _crossing_pair_closure, _train_hold_between_crossings, _train_hold_shallow_upstream, _parked_train_shallow_crossing, _flat_loop_gate, _departing_train_turn,
		_traffic_index_equivalence, _leader_reach_boundary, _presence_cache_external_changes, _crossing_query_shortcuts, _static_geometry_memo, _lane_frame_equivalence, _parallel_road_traffic,
		_car_route_choices, _car_editing, _traffic_broadphase
	]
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
	if "--lane-only" in OS.get_cmdline_user_args(): scenarios = [_lane_frame_equivalence]
	if "--leader-only" in OS.get_cmdline_user_args(): scenarios = [_leader_reach_boundary]
	if "--terminal-only" in OS.get_cmdline_user_args(): scenarios = [_bus_terminals]
	if "--boats-only" in OS.get_cmdline_user_args(): scenarios = [_boats]
	if "--vehicles-only" in OS.get_cmdline_user_args(): scenarios = [_vehicle_turning, _forest_roads, _forest_junctions_and_bridges, _auto_trains, _station_helpers, _station_trips, _waiting_wave, _following_bends_and_passing, _traffic_with_overtaking]
	if "--corner-only" in OS.get_cmdline_user_args(): scenarios = [_corner_dead_end_traffic]
	if "--hairpin-only" in OS.get_cmdline_user_args(): scenarios = [_hairpin_bus_car_mutual_block, _mutual_block_pass_through, _fold_follower_mutual_block, _stop_early_rescue_checks, _crossing_open_mutual_block]
	if "--open-crossing-only" in OS.get_cmdline_user_args(): scenarios = [_crossing_open_mutual_block]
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
## different arm of a short hairpin, whose lanes pass close without a shared junction, stood
## nose to nose at 21 px (`GAP`) for good. Prevention keeps a vehicle from driving into a waiting
## bus's claimed bend (or body on the same road); once a pair is already mutually blocked with no
## other obstacle, pair pass-through excuses only those two vehicles so both clear without
## changing lanes or excusing a third vehicle.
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
		_check(_world._traffic._pass_pairs.is_empty() and _world._traffic._pass_partner.is_empty(), "Saved stall %s ends with no active pass-through excuse (active %d)" % [name, _world._traffic._pass_pairs.size()])
	var lanes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hairpin_bus_car_lanes.json"))
	# Bus offset on the hairpin and car offset on the long road: the four bus-first
	# arrival races must clear within a 6 s window without closing below body floor.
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
		var drive := _drive_pair(bus, car, 6.0)
		_check(drive.still_at_end < 2.0 and drive.moved[0] > 80.0, "Bus (hairpin offset %.0f) and car (offset %.0f) clear the first pass inside 6 s (moved %.0f and %.0f px, both still %.1f s)" % [race[0], race[1], drive.moved[0], drive.moved[1], drive.still_at_end])
		_check(drive.smallest_gap >= HAIRPIN_BODY_FLOOR, "Bus (hairpin offset %.0f) and car (offset %.0f) keep their bodies apart in the 6 s arrival window (smallest gap %.1f)" % [race[0], race[1], drive.smallest_gap])
	# On lap 2 of [2, 70] both vehicles end up on the hairpin (road 1) in opposite
	# directions, where _oncoming normally skips body checks; the claiming bus must
	# still keep the car from closing into its body before pass-through resolves them.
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
	var lap_8 := _drive_pair(lap_bus, lap_car, 8.0)
	_check(lap_8.smallest_gap >= HAIRPIN_BODY_FLOOR, "On lap 2 of [2, 70] both on road 1, the claiming bus prevents the oncoming car from jumping into its body (smallest gap %.1f)" % lap_8.smallest_gap)
	var lap_rest := _drive_pair(lap_bus, lap_car, 17.0)
	_check(lap_rest.still_at_end < 8.0 and _world._traffic._pass_pairs.is_empty(), "Lap 2 of [2, 70] clears via pair pass-through and closes the excuse (both still %.1f s, active %d)" % [lap_rest.still_at_end, _world._traffic._pass_pairs.size()])
	# Car-first race [18, 50]: the car is already inside the bend when the bus claims.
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
	_check(late_drive.still_at_end < 8.0 and late_drive.moved[0] > 100.0 and late_drive.moved[1] > 100.0, "Bus (hairpin offset 18) and car (offset 50) resolve via pair pass-through instead of locking (moved %.0f and %.0f px, both still %.1f s)" % [late_drive.moved[0], late_drive.moved[1], late_drive.still_at_end])
	_check(_world._traffic._pass_pairs.is_empty() and _world._traffic.pass_through_count >= 1, "Race [18, 50] opens and closes its pass-through excuse cleanly (count %d, active %d)" % [_world._traffic.pass_through_count, _world._traffic._pass_pairs.size()])
	# Prove the bus_claims switch matters: disabling it lets [2, 70] close below the body floor.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	for vehicle in _world._cars.duplicate():
		_world._cars.erase(vehicle)
		vehicle.queue_free()
	var nc_bus := _junction_car(1, 2.0, 1, "bus", 1259211679)
	var nc_car := _junction_car(0, 70.0, -1, "car", 452808975)
	nc_bus.stopped = false
	nc_car.stopped = false
	_world._traffic.bus_claims = false
	_world._traffic.adopt_network()
	var nc_drive := _drive_pair(nc_bus, nc_car, 8.0)
	_check(nc_drive.smallest_gap < HAIRPIN_BODY_FLOOR, "With bus_claims off, race [2, 70] loses body clearance (smallest gap %.1f)" % nc_drive.smallest_gap)
	# Prove the pass_through_enabled switch matters: disabling it leaves hairpin_bus_car_lanes stalled.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	_world._traffic.pass_through_enabled = false
	_world._traffic.adopt_network()
	var np_drive := _drive_pair(_world._cars[0], _world._cars[1], 15.0)
	_check(np_drive.moved[0] < 10.0 and np_drive.moved[1] < 10.0 and _world._traffic.pass_through_count == 0, "With pass_through_enabled off, hairpin_bus_car_lanes stays stalled (moved %.1f and %.1f px, count %d)" % [np_drive.moved[0], np_drive.moved[1], _world._traffic.pass_through_count])
	# P2-1: a car on a level crossing next to a claiming bus must not be frozen by the claim.
	# Start xcar behind the gap wall so pose_ok passes while the bus's claim sweep blocks the
	# next step forward; with `not clearing`, the car drives straight off the crossing.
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
	# Step once so the bus owns its node and plans its turn, then verify a claim exists and
	# blocks non-clearing motion from xcar's pose while clearing motion still moves off the rails.
	_world._traffic.step(1.0 / 60.0)
	var started_on_crossing: bool = _world._traffic.on_crossing(xcar)
	var xstart_off: float = xcar.offset
	var claim_would_block := false
	if not xbus.plan.is_empty() and xbus.turn.is_empty():
		var claim: Dictionary = _world._traffic._build_claim(xbus, xbus.plan.points)
		if not claim.origins.is_empty():
			_world._traffic._claims = [claim]
			var next_pos: Vector2 = xcar.position + Vector2.from_angle(xcar.rotation) * 2.0
			claim_would_block = _world._traffic._claim_blocks(xcar, next_pos, xcar.rotation, xcar.position, xcar.rotation)
			_world._traffic._claims.clear()
	for frame in 8 * 60:
		_world._traffic.step(1.0 / 60.0)
		if not _world._traffic.on_crossing(xcar): break
	var x_advanced: bool = xcar.offset < xstart_off - 4.0 and not _world._traffic.on_crossing(xcar)
	_check(started_on_crossing and claim_would_block and x_advanced, "A car on a level crossing next to a claiming bus clears the rails instead of freezing (started_on=%s, claim_would_block=%s, advanced=%s, off %.1f->%.1f)" % [str(started_on_crossing), str(claim_would_block), str(x_advanced), xstart_off, xcar.offset])


## Contracts for mutual-block pair pass-through: winner moves first while yielder holds,
## yielder-only fallback when winner is stalled, no third-vehicle leakage (including an
## adjacent car), clean termination, cap + exponential backoff, adopt_network and freed
## partner safety, and preserved pedestrian/signal/crossing/STOP/child-stop rules on
## actual would-be pairs.
func _mutual_block_pass_through() -> void:
	var lanes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hairpin_bus_car_lanes.json"))
	# 1. P2-2 winner moves first while yielder holds, plus adjacent third vehicle stays blocked.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var bus: Node2D = _world._cars[0]
	var car: Node2D = _world._cars[1]
	bus.stopped = false
	car.stopped = false
	_world._traffic.adopt_network()
	var saw_active := false
	var saw_winner_only := false
	var winner_first_ok := true
	var saw_yielder_excused := false
	var winner_ok := true
	var third_never_excused := true
	var active_third_gap := INF
	var adj_third: Node2D = null
	var start_bus := Vector2.ZERO
	var start_car := Vector2.ZERO
	var active_step_max := 0.0
	var last_pair_pos := [bus.position, car.position]
	var third_blocks_pair := false
	for frame in 12 * 60:
		_world._traffic.step(1.0 / 60.0)
		var step_a: float = bus.position.distance_to(last_pair_pos[0])
		var step_b: float = car.position.distance_to(last_pair_pos[1])
		last_pair_pos = [bus.position, car.position]
		if not _world._traffic._pass_pairs.is_empty():
			var pair: Dictionary = _world._traffic._pass_pairs[0]
			if not saw_active:
				saw_active = true
				start_bus = bus.position
				start_car = car.position
				# Spawn a third car adjacent on road 0 ahead of car (within GAP of the active pair).
				adj_third = _junction_car(0, 26.0, -1, "car", 7)
				_world._traffic.bind_car(adj_third)
				adj_third.pose()
				adj_third.stopped = true
				_world._traffic._pass_pairs[0].started = _world._traffic._sim_time
				third_blocks_pair = not _world._traffic.clear_cars(bus, bus.position, bus.rotation, _world._traffic.GAP, bus.position, bus.rotation) or not _world._traffic.clear_cars(car, car.position, car.rotation, _world._traffic.GAP, car.position, car.rotation)
			if not bool(pair.yielder_excused):
				saw_winner_only = true
				if _world._traffic._pass_partner.size() != 1 or not _world._traffic._pass_excused(bus, car) or _world._traffic._pass_excused(car, bus):
					winner_first_ok = false
				if car.position.distance_to(start_car) > 0.05:
					winner_first_ok = false
			else:
				saw_yielder_excused = true
				if bus.position.distance_to(start_bus) < _world._traffic.PASS_THROUGH_CLEAR_MOVE - 0.05 and float(pair.winner_stall) < _world._traffic.PASS_THROUGH_WINNER_STALL:
					winner_first_ok = false
				if _world._traffic._pass_partner.size() != 2:
					winner_first_ok = false
			# Exclude road 1's pre-existing 180-degree hairpin lane flip and turn-exit bind.
			if car.road == 0 and bus.road == 0 and car.turn.is_empty() and bus.turn.is_empty():
				active_step_max = maxf(active_step_max, maxf(step_a, step_b))
			if adj_third != null:
				active_third_gap = minf(active_third_gap, minf(_world._traffic._car_gap(bus.position, bus.rotation, adj_third, bus), _world._traffic._car_gap(car.position, car.rotation, adj_third, car)))
				third_never_excused = third_never_excused and not _world._traffic._pass_excused(bus, adj_third) and not _world._traffic._pass_excused(adj_third, bus) and not _world._traffic._pass_excused(car, adj_third) and not _world._traffic._pass_excused(adj_third, car)
				third_never_excused = third_never_excused and not _world._traffic._pass_active.has(adj_third)
			winner_ok = winner_ok and pair.winner == bus and pair.yielder == car
	_check(saw_active and saw_winner_only and winner_first_ok and winner_ok, "During pair pass-through only the winner (bus) is excused at first and moves while the yielder holds (active %s, winner_only %s, first_ok %s, yielder_later %s)" % [str(saw_active), str(saw_winner_only), str(winner_first_ok), str(saw_yielder_excused)])
	_check(third_never_excused and third_blocks_pair and active_step_max < 3.0, "An adjacent third car is never excused and still blocks the active pair (isolated %s, blocks %s, min_gap %.1f, step %.2f)" % [str(third_never_excused), str(third_blocks_pair), active_third_gap, active_step_max])
	# 1b. P2-2 fallback: when the winner cannot move, the yielder is excused after PASS_THROUGH_WINNER_STALL and goes.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var fb_bus: Node2D = _world._cars[0]
	var fb_car: Node2D = _world._cars[1]
	fb_bus.stopped = false
	fb_car.stopped = false
	_world._traffic.adopt_network()
	var fb_opened := false
	var fb_blocker: Node2D = null
	var fb_yielder_went := false
	var fb_car_start := Vector2.ZERO
	var fb_bus_start := Vector2.ZERO
	for frame in 10 * 60:
		_world._traffic.step(1.0 / 60.0)
		if not fb_opened and not _world._traffic._pass_pairs.is_empty():
			fb_opened = true
			fb_bus_start = fb_bus.position
			fb_car_start = fb_car.position
			# Place a stopped third car directly inside the bus's turn exit (away from car's road-0 path).
			var exit_pt: Vector2 = fb_bus.plan.points[-1]
			fb_blocker = _junction_car(0, 2.4, 1, "car", 9)
			fb_blocker.position = exit_pt
			fb_blocker.stopped = true
		elif fb_opened and not _world._traffic._pass_pairs.is_empty():
			if bool(_world._traffic._pass_pairs[0].yielder_excused) and _world._traffic._pass_excused(fb_car, fb_bus):
				fb_yielder_went = true
	var fb_car_moved: float = fb_car.position.distance_to(fb_car_start) if fb_opened else 0.0
	var fb_bus_moved: float = fb_bus.position.distance_to(fb_bus_start) if fb_opened else 0.0
	# Without yielder_excused, fb_car cannot move at all against fb_bus; moving >= 2.0 px up to its stop line proves the fallback excused it.
	_check(fb_opened and fb_yielder_went and fb_bus_moved < 0.5 and fb_car_moved >= 2.0, "When the winner is stalled by another obstacle, the yielder is excused after PASS_THROUGH_WINNER_STALL and moves (opened %s, exc %s, bus %.1f, car %.1f)" % [str(fb_opened), str(fb_yielder_went), fb_bus_moved, fb_car_moved])
	# 2. Time cap ends a pair excuse, backoff prevents immediate 3 s re-opening, then it re-opens after backoff and doubles on second cap.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var cap_bus: Node2D = _world._cars[0]
	var cap_car: Node2D = _world._cars[1]
	cap_bus.stopped = false
	cap_car.stopped = false
	_world._traffic.adopt_network()
	var saved_bus_pos: Vector2 = cap_bus.position
	var saved_bus_rot: float = cap_bus.rotation
	var saved_bus_off: float = cap_bus.offset
	var saved_bus_prog: float = cap_bus.progress
	var saved_car_pos: Vector2 = cap_car.position
	var saved_car_rot: float = cap_car.rotation
	var saved_car_off: float = cap_car.offset
	var saved_car_prog: float = cap_car.progress
	var cap_started := false
	for frame in 12 * 60:
		_world._traffic.step(1.0 / 60.0)
		if not cap_started and not _world._traffic._pass_pairs.is_empty():
			cap_started = true
			_world._traffic._pass_pairs[0].started = _world._traffic._sim_time - _world._traffic.PASS_THROUGH_MAX_SECONDS - 0.1
			_world._traffic.step(1.0 / 60.0)
			break
	var cap1_ok: bool = cap_started and _world._traffic._pass_pairs.is_empty() and _world._traffic.pass_through_capped_count == 1
	# Pin both back at their stalled poses to verify backoff (no re-open at 3 s) and re-open after PASS_THROUGH_BACKOFF_SECONDS.
	var cap_time: float = _world._traffic._sim_time
	for pair_car in [[cap_bus, saved_bus_pos, saved_bus_rot, saved_bus_off, saved_bus_prog], [cap_car, saved_car_pos, saved_car_rot, saved_car_off, saved_car_prog]]:
		var v: Node2D = pair_car[0]
		v.turn = {}
		v.turn_node = -1
		v.road = 1 if v == cap_bus else 0
		v.offset = pair_car[3]
		v.direction = 1 if v == cap_bus else -1
		_world._traffic.bind_car(v)
		v.progress = pair_car[4]
		v.position = pair_car[1]
		v.rotation = pair_car[2]
		v.speed = 0.0
		v.wait_seconds = 0.0
	var reopened_early := false
	var reopened_after := false
	for frame in roundi((_world._traffic.PASS_THROUGH_BACKOFF_SECONDS + 3.0) * 60.0):
		_world._traffic.step(1.0 / 60.0)
		var since_cap: float = _world._traffic._sim_time - cap_time
		if _world._traffic.pass_through_count >= 2:
			if since_cap < _world._traffic.PASS_THROUGH_BACKOFF_SECONDS - 0.1: reopened_early = true
			else:
				reopened_after = true
				_world._traffic._pass_pairs[0].started = _world._traffic._sim_time - _world._traffic.PASS_THROUGH_MAX_SECONDS - 0.1
				_world._traffic.step(1.0 / 60.0)
				break
	var cd_key: String = _world._traffic._pair_key(cap_bus, cap_car)
	var second_wait: float = float(_world._traffic._pass_cooldown.get(cd_key, {}).get("until", 0.0)) - _world._traffic._sim_time
	_check(cap1_ok and not reopened_early and reopened_after and _world._traffic.pass_through_capped_count == 2 and second_wait > _world._traffic.PASS_THROUGH_BACKOFF_SECONDS + 1.0, "A capped pair waits out PASS_THROUGH_BACKOFF_SECONDS before re-opening and doubles backoff on a second cap (cap1 %s, early %s, after %s, capped %d, wait2 %.1f s)" % [str(cap1_ok), str(reopened_early), str(reopened_after), _world._traffic.pass_through_capped_count, second_wait])
	# Expire the same kind of pass mid-sweep, while its bodies still overlap.
	await _fresh()
	_world._traffic.set_process(false)
	var overlap_traffic = _world._traffic
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])])
	var overlap_bus := _junction_car(0, 320.0, 1, "bus")
	var overlap_car := _junction_car(0, 320.0 - 2.0 * (overlap_bus.body_half_length() - 8.0) - 8.0, 1, "bus")
	for vehicle in _world._cars: vehicle.stopped = false
	overlap_bus.speed_scale = 0.0
	overlap_traffic.adopt_network()
	var trailing_start: float = overlap_car.progress
	overlap_traffic._open_pass_pair(overlap_bus, overlap_car, overlap_car, false)
	overlap_traffic._pass_pairs[0].started = overlap_traffic._sim_time - overlap_traffic.PASS_THROUGH_MAX_SECONDS
	overlap_traffic.step(1.0 / 60.0)
	var kept_overlap_excuse: bool = not overlap_traffic._pass_pairs.is_empty()
	var before: Vector2 = overlap_bus.position
	var refused_deeper: bool = not overlap_traffic.clear_pose(overlap_bus, before - Vector2.RIGHT, overlap_bus.rotation, before, overlap_bus.rotation)
	var ended_separated := false
	for tick in 2 * 60:
		overlap_traffic.step(1.0 / 60.0)
		var gap: float = overlap_traffic._car_gap(overlap_bus.position, overlap_bus.rotation, overlap_car, overlap_bus)
		if overlap_traffic._pass_pairs.is_empty():
			ended_separated = gap >= overlap_traffic.TURN_GAP
			break
	_check(kept_overlap_excuse and refused_deeper and ended_separated and overlap_car.progress < trailing_start and overlap_traffic.pass_through_capped_count == 1, "After expiry the trailing vehicle can back out of overlap and the pair ends once the bodies are clear")
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var stopped_traffic = _world._traffic
	for vehicle in _world._cars: vehicle.stopped = false
	stopped_traffic.adopt_network()
	var stopped_winner: Node2D
	var stopped_yielder: Node2D
	var held_at := Vector2.ZERO
	for tick in 8 * 60:
		stopped_traffic.step(1.0 / 60.0)
		if stopped_traffic._pass_pairs.is_empty(): continue
		var active_pair: Dictionary = stopped_traffic._pass_pairs[0]
		if stopped_traffic._car_gap(active_pair.winner.position, active_pair.winner.rotation, active_pair.yielder, active_pair.winner) >= HAIRPIN_BODY_FLOOR: continue
		active_pair.started = stopped_traffic._sim_time - stopped_traffic.PASS_THROUGH_MAX_SECONDS
		stopped_traffic.step(1.0 / 60.0)
		if stopped_traffic._pass_pairs.is_empty(): break
		stopped_winner = active_pair.winner
		stopped_yielder = active_pair.yielder
		held_at = stopped_winner.position
		stopped_winner.stopped = true
		break
	_check(is_instance_valid(stopped_winner) and stopped_traffic.pass_through_capped_count == 1, "The player stops a winner during separation after the cap")
	if is_instance_valid(stopped_winner):
		for tick in 30: stopped_traffic.step(1.0 / 60.0)
		_check(stopped_winner.position.is_equal_approx(held_at) and stopped_traffic._pass_pairs.is_empty() and stopped_traffic._separating_pass.is_empty(), "A child stop cancels the spacing excuse immediately")
		stopped_winner.stopped = false
		var after_release := _drive_pair(stopped_winner, stopped_yielder, 14.0)
		_check(after_release.moved[0] > 45.0 and after_release.moved[1] > 45.0 and stopped_traffic._pass_pairs.is_empty(), "The overlapping vehicles clear after the child releases the winner")
	# 2b. adopt_network (undo/load) during an active pair clears all pair and block state cleanly.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	for v in _world._cars: v.stopped = false
	_world._traffic.adopt_network()
	var adopt_opened := false
	for frame in 10 * 60:
		_world._traffic.step(1.0 / 60.0)
		if not _world._traffic._pass_pairs.is_empty():
			adopt_opened = true
			_world._traffic.adopt_network()
			break
	var cleared_ok: bool = _world._traffic._pass_pairs.is_empty() and _world._traffic._pass_partner.is_empty() and _world._traffic._pass_active.is_empty() and _world._traffic._pass_cooldown.is_empty() and _world._traffic._block_target.is_empty() and _world._traffic._targeted_by.is_empty()
	for frame in 60: _world._traffic.step(1.0 / 60.0)
	_check(adopt_opened and cleared_ok, "adopt_network during an active pair clears all pass-through and block state cleanly (opened %s, cleared %s)" % [str(adopt_opened), str(cleared_ok)])
	# 2c. P3-4: freeing a partner car mid-pair does not error on the next step.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var rem_bus: Node2D = _world._cars[0]
	var rem_car: Node2D = _world._cars[1]
	rem_bus.stopped = false
	rem_car.stopped = false
	_world._traffic.adopt_network()
	var rem_opened := false
	for frame in 10 * 60:
		_world._traffic.step(1.0 / 60.0)
		if not _world._traffic._pass_pairs.is_empty():
			rem_opened = true
			_world._cars.erase(rem_bus)
			rem_bus.queue_free()
			await process_frame
			break
	for frame in 60: _world._traffic.step(1.0 / 60.0)
	_check(rem_opened and _world._traffic._pass_pairs.is_empty() and _world._traffic._pass_partner.is_empty() and _world._traffic._pass_active.is_empty(), "Removing and freeing one vehicle mid-pair cleans up cleanly without errors (opened %s, active %d)" % [str(rem_opened), _world._traffic._pass_pairs.size()])
	# 3. Winner priority: main road > turning > bus > deterministic order.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)]), PackedVector2Array([Vector2(600, 200), Vector2(600, 760)])])
	_world._traffic.adopt_network()
	var xnode := -1
	for n in _world._roads.network.nodes.size():
		if _world._roads.network.nodes[n].ports.size() == 4: xnode = n
	_world._roads.apply_sign(xnode, "main")
	var main_car := _junction_car(0, 360.0, 1, "car", 1)
	var minor_bus := _junction_car(1, 240.0, 1, "bus", 2)
	var minor_car := _junction_car(1, 200.0, 1, "car", 3)
	var turn_car := _junction_car(0, 300.0, 1, "car", 4)
	var bus_idle := _junction_car(1, 160.0, 1, "bus", 5)
	_world._traffic.adopt_network()
	minor_bus.turn = {"distance": 0.0}
	turn_car.turn = {"distance": 0.0}
	var t := _world._traffic
	var main_beats_turning_bus: bool = t._pass_winner(minor_bus, main_car) == main_car and t._pass_winner(main_car, minor_bus) == main_car
	var turning_beats_bus: bool = t._pass_winner(bus_idle, turn_car) == turn_car and t._pass_winner(turn_car, bus_idle) == turn_car
	var bus_beats_car: bool = t._pass_winner(minor_car, bus_idle) == bus_idle and t._pass_winner(bus_idle, minor_car) == bus_idle
	var det_order: bool = t._pass_winner(main_car, minor_car) == t._pass_winner(minor_car, main_car)
	_check(main_beats_turning_bus and turning_beats_bus and bus_beats_car and det_order, "Pass-through priority orders main road > turning > bus > deterministic (%s, %s, %s, %s)" % [str(main_beats_turning_bus), str(turning_beats_bus), str(bus_beats_car), str(det_order)])
	# 4. Occupied zebra on the actual would-be pair prevents pass-through and holds the car.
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
	for frame in 6 * 60: _world._traffic.step(1.0 / 60.0)
	var zebra_held: bool = _world._traffic.pass_through_count == 0 and zcar.offset > 40.0
	# Clear the walker and verify the exact same pair now opens and resolves.
	_world._walks._walkers.erase(walker)
	_world._cargo.erase(walker)
	walker.queue_free()
	for frame in 6 * 60: _world._traffic.step(1.0 / 60.0)
	_check(zebra_held and _world._traffic.pass_through_count >= 1, "An occupied zebra holds the would-be pair until the walker clears (held %s, count after %d)" % [str(zebra_held), _world._traffic.pass_through_count])
	# 4b. Even while a pass-through is already active, an occupied zebra ahead still stops the excused car.
	# Car starts at offset 49.4 heading toward stop line 47.0; Car.HALF_LENGTH is 16, so zebra at
	# offset 26.0 (half 4) puts stop at 26 + 4 + 16 + 2 = 48.0, strictly before the junction line.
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
	var forced_active := false
	var saw_pcar_yielder_excused := false
	for frame in 10 * 60:
		_world._traffic.step(1.0 / 60.0)
		if not forced_active and not _world._traffic._pass_pairs.is_empty():
			forced_active = true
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
		elif forced_active and not _world._traffic._pass_pairs.is_empty() and bool(_world._traffic._pass_pairs[0].yielder_excused):
			saw_pcar_yielder_excused = true
	_check(forced_active and saw_pcar_yielder_excused and pcar.road == 0 and pcar.offset >= 47.9, "An occupied zebra appearing during pass-through still stops the excused car before the stop line (active %s, exc %s, car road %d off %.1f)" % [str(forced_active), str(saw_pcar_yielder_excused), pcar.road, pcar.offset])
	# 5. Actual would-be pair where one side is child-stopped after both target each other never opens pass-through.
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
	var both_targeted: bool = _world._traffic._block_target.get(cs_bus) == cs_car and _world._traffic._block_target.get(cs_car) == cs_bus
	cs_bus.stopped = true
	for frame in 4 * 60: _world._traffic.step(1.0 / 60.0)
	_check(both_targeted and _world._traffic.pass_through_count == 0, "A child-stopped vehicle in an actual mutual block never opens pass-through (targeted %s, count %d)" % [str(both_targeted), _world._traffic.pass_through_count])
	# 6. Red traffic light on the actual would-be pair prevents pass-through until green.
	# (The hairpin node fails TrafficLights.validate_junction, so bind a synthetic signal entry on rcar's node.)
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
	for frame in 6 * 60:
		_world._traffic._signal_states[snode].elapsed = 0.0
		_world._traffic.step(1.0 / 60.0)
	var red_held: bool = _world._traffic.pass_through_count == 0
	# Clear the synthetic signal so the exact same pair now opens and resolves (proves it was a real would-be pair).
	_world._roads.signal_nodes.erase(snode)
	_world._traffic.sync_signals()
	for frame in 6 * 60: _world._traffic.step(1.0 / 60.0)
	_check(red_held and _world._traffic.pass_through_count >= 1, "A red traffic light on the would-be pair prevents pass-through until green (held %s, count after %d)" % [str(red_held), _world._traffic.pass_through_count])
	# 7. Uncompleted STOP sign holds off pass-through (verified during the pre-STOP wait on the fixture).
	var stop_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hairpin_bus_car_stop.json"))
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, stop_data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	_world._traffic.adopt_network()
	var sbus: Node2D = _world._cars[0]
	var scar: Node2D = _world._cars[1]
	# Before the narrow STOP rescue fires (wait < YIELD_AFTER), pass-through must stay off even past MUTUAL_BLOCK_SECONDS.
	var stop_ok := true
	for frame in 4 * 60:
		_world._traffic.step(1.0 / 60.0)
		if not scar.stop_done and _world._traffic.pass_through_count > 0: stop_ok = false
	_check(stop_ok, "Pass-through never bypasses an uncompleted STOP sign (count %d, stop_done %s)" % [_world._traffic.pass_through_count, str(scar.stop_done)])
	# 8. The car already on the closed crossing can clear. The bus stays outside.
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
	var bus_not_excused_on_rails := true
	var car_excused := false
	for frame in 6 * 60:
		_world._traffic.step(1.0 / 60.0)
		car_excused = car_excused or _world._traffic._pass_excused(ccar, cbus)
		if _world._traffic._occupies(ccar, closed_crossing):
			bus_not_excused_on_rails = bus_not_excused_on_rails and not _world._traffic._pass_excused(cbus, ccar)
		bus_stayed_outside = bus_stayed_outside and not _world._traffic._occupies(cbus, closed_crossing)
	_check(occupant_at_start and car_excused and not _world._traffic._occupies(ccar, closed_crossing) and bus_not_excused_on_rails and bus_stayed_outside and _world._traffic._pass_pairs.is_empty(), "Only the car already on the closed crossing is excused while it is on the rails, and it clears them (bus unexcused on rails %s, outside %s)" % [str(bus_not_excused_on_rails), str(bus_stayed_outside)])
	# The bus held outside then moves on once the gate opens, and this pass never hit the cap.
	var cbus_at_open: Vector2 = cbus.position
	closed_crossing.feature.barrier = 0.0
	var bus_moved_on := false
	for frame in 8 * 60:
		_world._traffic.step(1.0 / 60.0)
		if cbus.position.distance_to(cbus_at_open) > 20.0:
			bus_moved_on = true
			break
	_check(bus_moved_on and _world._traffic.pass_through_capped_count == 0, "After the gate opens the bus moves on and the crossing pass never caps (moved %s, capped %d)" % [str(bus_moved_on), _world._traffic.pass_through_capped_count])
	# 9. P2-A: a downstream STOP (> 16 px away) and a closed crossing past the blocker do not veto
	#    blocker tracking or pair recovery; a closed crossing before the blocker still does.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)]), PackedVector2Array([Vector2(1000, 200), Vector2(1000, 760)])])
	_tool(Action.TRACK)
	_stroke([Vector2(620, 380), Vector2(620, 580)])
	_world._traffic.adopt_network()
	var p2a_node := -1
	for n in _world._roads.network.nodes.size():
		if _world._roads.network.nodes[n].ports.size() >= 3: p2a_node = n
	_world._roads.apply_sign(p2a_node, "stop")
	for crossing in _world._roads.rail_crossings: crossing.feature.barrier = 1.0
	var p2a_car := _junction_car(0, 280.0, 1, "car", 1)
	var p2a_bus := _junction_car(0, 320.0, 1, "bus", 2)
	p2a_car.stopped = false
	p2a_bus.stopped = false
	_world._traffic.adopt_network()
	var p2a_t := _world._traffic
	var p2a_edge: Dictionary = _world._roads.network.edges[p2a_car.edge]
	var p2a_trim: float = p2a_t._trim(p2a_car.edge, p2a_node)
	var p2a_stop: float = p2a_edge.length - p2a_trim
	var p2a_far_limit: float = p2a_t._crossing_limit(p2a_car, p2a_stop - p2a_car.progress + 1.0)
	p2a_t._update_non_turn_block(p2a_car, p2a_node, p2a_trim, p2a_stop, p2a_far_limit, 0.5, -1.0, -1.0, {}, p2a_t.HOLD_NONE, null, p2a_bus, true, false)
	var kept_far_block: bool = p2a_t._blocks.size() >= 1 and p2a_far_limit > 0.0 and p2a_t._block_target.get(p2a_car) == p2a_bus and not p2a_car.stop_done
	var far_not_vetoed: bool = not p2a_t._pair_rule_held(p2a_car)
	# Closed crossing ~30 px ahead while the blocker projects ~130 px ahead must NOT veto
	# (car needs only a few px to separate and stops before the rails via _crossing_limit).
	var p2a_block_entry: float = p2a_t._blocks[0].start
	p2a_car.offset = p2a_block_entry - 30.0
	p2a_t.bind_car(p2a_car)
	p2a_car.pose()
	p2a_bus.offset = p2a_block_entry + 100.0
	p2a_t.bind_car(p2a_bus)
	p2a_bus.pose()
	var mid_cross_limit: float = p2a_t._crossing_limit(p2a_car, 100.0)
	var mid_not_vetoed: bool = mid_cross_limit > p2a_t.PASS_THROUGH_CLEAR_MOVE + 1.0 and not p2a_t._pair_rule_held(p2a_car)
	# Crossing immediately ahead (within PASS_THROUGH_CLEAR_MOVE) MUST still veto.
	p2a_car.offset = p2a_block_entry - 2.0
	p2a_t.bind_car(p2a_car)
	p2a_car.pose()
	var near_lim: float = p2a_t._crossing_limit(p2a_car, 20.0)
	var near_vetoed: bool = near_lim >= 0.0 and near_lim <= p2a_t.PASS_THROUGH_CLEAR_MOVE + 0.5 and p2a_t._pair_rule_held(p2a_car)
	_check(kept_far_block and far_not_vetoed and mid_not_vetoed and near_vetoed, "Downstream STOP (> 16 px) and crossing beyond separation reach allow tracking and recovery while an immediate crossing vetoes (kept %s, far_ok %s, mid_lim %.1f mid_ok %s, near_lim %.1f near_veto %s)" % [str(kept_far_block), str(far_not_vetoed), mid_cross_limit, str(mid_not_vetoed), near_lim, str(near_vetoed)])
	# 13. Finding 1: a capped pair overlapping on parallel axes with a small lateral offset keeps
	# the same signed gap when moving forward or back; backing out brings the ends apart along
	# the axis, so the pair must still end (counted once) instead of refusing every step.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])])
	var lat_t = _world._traffic
	var lat_front := _junction_car(0, 420.0, 1, "bus")
	var lat_back := _junction_car(0, 420.0 - ((lat_front.body_half_length() - 8.0) + 8.0) + 4.0, 1, "car")
	for vehicle in _world._cars: vehicle.stopped = false
	lat_front.speed_scale = 0.0
	lat_back.lane_mix = 0.5
	lat_t.adopt_network()
	lat_back.lane_mix = 0.5
	lat_back.pose()
	lat_t._open_pass_pair(lat_front, lat_back, lat_back, false)
	lat_t._pass_pairs[0].started = lat_t._sim_time - lat_t.PASS_THROUGH_MAX_SECONDS
	lat_t.step(1.0 / 60.0)
	var lat_back_start: float = lat_back.progress
	var lat_ended := false
	for tick in 4 * 60:
		lat_t.step(1.0 / 60.0)
		if lat_t._pass_pairs.is_empty():
			lat_ended = true
			break
	_check(lat_ended and lat_t.pass_through_capped_count == 1 and lat_back.progress < lat_back_start - 10.0, "A capped laterally offset pair separates by backing out along its axis and ends once (ended %s, capped %d, backed %.1f px)" % [str(lat_ended), lat_t.pass_through_capped_count, lat_back_start - lat_back.progress])
	# 14. Finding 1: neither vehicle can separate (the front cannot move, a queue stands behind
	# the trailing vehicle), so after about 2 s still the winner gets its normal excuse back and
	# the bounded separating phase still ends the pair, counted once.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])])
	var qb_t = _world._traffic
	var qb_front := _junction_car(0, 420.0, 1, "bus")
	var qb_back := _junction_car(0, 420.0 - ((qb_front.body_half_length() - 8.0) + 8.0) + 4.0, 1, "car")
	var qb_third := _junction_car(0, 420.0 - ((qb_front.body_half_length() - 8.0) + 8.0) + 4.0 - 37.0, 1, "car")
	for vehicle in _world._cars: vehicle.stopped = false
	qb_front.speed_scale = 0.0
	qb_back.lane_mix = 0.5
	qb_t.adopt_network()
	qb_back.lane_mix = 0.5
	qb_back.pose()
	qb_t._open_pass_pair(qb_front, qb_back, qb_front, false)
	qb_t._pass_pairs[0].started = qb_t._sim_time - qb_t.PASS_THROUGH_MAX_SECONDS
	qb_t.step(1.0 / 60.0)
	for tick in roundi(2.2 * 60.0): qb_t.step(1.0 / 60.0)
	var qb_winner_back: bool = not qb_t._pass_pairs.is_empty() and qb_t._pass_excused(qb_front, qb_back) and not qb_t._pass_excused(qb_back, qb_front) and not qb_t._separating_pass.has(qb_front)
	var qb_ended := false
	for tick in 5 * 60:
		qb_t.step(1.0 / 60.0)
		if qb_t._pass_pairs.is_empty():
			qb_ended = true
			break
	_check(qb_winner_back and qb_ended and qb_t.pass_through_capped_count == 1 and qb_t._pass_active.is_empty(), "With a queue behind, the capped pair restores the winner excuse after ~2 s still and still ends once (winner_back %s, ended %s, capped %d)" % [str(qb_winner_back), str(qb_ended), qb_t.pass_through_capped_count])
	# After that restored pair ended while still overlapping, its cap cooldown expires and
	# a second pass for the same two vehicles separates them once the front one can move.
	for tick in 7 * 60: qb_t.step(1.0 / 60.0)
	var qb_cooldown_expired: bool = float(qb_t._pass_cooldown.get(qb_t._pair_key(qb_front, qb_back), {}).get("until", 0.0)) <= qb_t._sim_time
	qb_front.speed_scale = 1.0
	qb_t._open_pass_pair(qb_front, qb_back, qb_front, false)
	var qb_second_opened: bool = qb_t.pass_through_count >= 2
	var qb_second_ended := false
	for tick in 15 * 60:
		qb_t.step(1.0 / 60.0)
		if qb_t._pass_pairs.is_empty():
			qb_second_ended = true
			break
	var qb_final_gap: float = qb_t._car_gap(qb_front.position, qb_front.rotation, qb_back, qb_front)
	_check(qb_cooldown_expired and qb_second_opened and qb_second_ended and qb_final_gap >= qb_t.TURN_GAP, "After a restored pair ends overlapping, a second pass (past the cap cooldown) separates the same vehicles (expired %s, second %s, ended %s, gap %.1f, count %d)" % [str(qb_cooldown_expired), str(qb_second_opened), str(qb_second_ended), qb_final_gap, qb_t.pass_through_count])
	# 15. Finding 4: a winner-only (junction-owner) pair checks pending turns before closing,
	# but only a turn at the junction where the pair opened may keep it; a later turn elsewhere
	# closes it. An ordinary pair keeps the present behaviour: it closes on separation without
	# a pending-turn check.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)])])
	var pj_t := _world._traffic
	pj_t.adopt_network()
	var pj_a := _junction_car(0, 300.0, 1, "bus", 1)
	var pj_b := _junction_car(0, 300.0 + pj_t.GAP + 70.0, -1, "car", 2)
	pj_a.stopped = false
	pj_b.stopped = false
	pj_t.adopt_network()
	var pj_points := PackedVector2Array([pj_a.position, pj_a.position.lerp(pj_b.position, 0.33), pj_a.position.lerp(pj_b.position, 0.66), pj_b.position])
	pj_a.plan = {"points": pj_points, "node": 7}
	pj_t._open_pass_pair(pj_a, pj_b, pj_a, false, true)
	pj_t._pass_pairs[0].moved_a = 5.0
	pj_t._pass_pairs[0].moved_b = 5.0
	for tick in 3:
		pj_t._sim_time += 1.0 / 60.0
		pj_t._refresh_pass_pairs()
	var pj_kept_same: bool = pj_t._pass_pairs.size() == 1
	pj_a.plan = pj_a.plan.duplicate()
	pj_a.plan.node = 9
	for tick in 3:
		pj_t._sim_time += 1.0 / 60.0
		pj_t._refresh_pass_pairs()
	var pj_closed_other: bool = pj_t._pass_pairs.is_empty()
	pj_a.plan = {"points": pj_points, "node": 7}
	pj_t._open_pass_pair(pj_a, pj_b, pj_a, false)
	pj_t._pass_pairs[0].moved_a = 5.0
	pj_t._pass_pairs[0].moved_b = 5.0
	for tick in 3:
		pj_t._sim_time += 1.0 / 60.0
		pj_t._refresh_pass_pairs()
	var pj_ordinary_closed: bool = pj_t._pass_pairs.is_empty()
	_check(pj_kept_same and pj_closed_other and pj_ordinary_closed, "A pending turn keeps a separated winner-only pair only at its opening junction, while an ordinary pair closes on separation (same %s, other closed %s, ordinary closed %s)" % [str(pj_kept_same), str(pj_closed_other), str(pj_ordinary_closed)])
	# 16. _waits_on: a transitive chain reaches its owner, a cycle ends without reaching an
	# outsider, and a car held by a red light (no block edge of its own) breaks the chain.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)]), PackedVector2Array([Vector2(1000, 200), Vector2(1000, 760)])])
	var wo_t = _world._traffic
	wo_t.adopt_network()
	var wo_node := -1
	for n in _world._roads.network.nodes.size():
		if _world._roads.network.nodes[n].ports.size() >= 3: wo_node = n
	var wo_edge_id := -1
	for e in _world._roads.network.edges.size():
		if _world._roads.network.edges[e].road == 0: wo_edge_id = e
	var wo_trim: float = wo_t._trim(wo_edge_id, wo_node)
	var wo_stop: float = _world._roads.network.edges[wo_edge_id].length - wo_trim
	var wo_owner := _junction_car(0, 200.0, 1, "car", 1)
	var wo_a := _junction_car(0, 300.0, 1, "car", 2)
	var wo_x := _junction_car(0, 400.0, 1, "car", 3)
	var wo_b := _junction_car(0, wo_stop - 8.0, 1, "car", 4)
	var wo_d := _junction_car(1, 300.0, 1, "car", 5)
	for vehicle in _world._cars: vehicle.stopped = false
	wo_t.adopt_network()
	wo_a.waiting = true
	wo_b.waiting = true
	var wo_b_key: int = wo_b.edge * 2 + (1 if wo_b.direction > 0 else 0)
	var wo_d_key: int = wo_d.edge * 2 + (1 if wo_d.direction > 0 else 0)
	var wo_sig := {"index": 0, "node": wo_node, "position": _world._roads.network.nodes[wo_node].position, "keys": PackedInt32Array([wo_b_key, wo_d_key]), "axes": PackedVector2Array([Vector2.LEFT, Vector2.UP]), "lane_to_arm": {wo_b_key: 0, wo_d_key: 1}, "arm_group": PackedInt32Array([0, 1]), "groups": [[0], [1]]}
	_world._roads.signal_nodes[wo_node] = wo_sig
	wo_t.sync_signals()
	wo_t._signal_states[wo_node].phase = 1
	wo_t._signal_states[wo_node].state = TrafficLights.STATE_GREEN
	wo_t._signal_states[wo_node].elapsed = 0.0
	wo_t._publish_signal(wo_node)
	wo_t._set_block_target(wo_a, wo_b)
	var wo_red_held: bool = wo_t._pair_rule_held(wo_b) and not wo_t._waits_on(wo_a, wo_owner) and not wo_t._waits_on(wo_b, wo_owner)
	wo_t._set_block_target(wo_b, wo_owner)
	var wo_chain: bool = wo_t._waits_on(wo_a, wo_owner) and wo_t._waits_on(wo_b, wo_owner) and not wo_t._waits_on(wo_a, wo_x)
	wo_t._set_block_target(wo_b, wo_a)
	var wo_cycle: bool = wo_t._waits_on(wo_a, wo_b) and not wo_t._waits_on(wo_a, wo_x) and not wo_t._waits_on(wo_b, wo_x)
	_check(wo_red_held and wo_chain and wo_cycle, "_waits_on follows a transitive chain, ends on a cycle and stops at a car held by a red light (red %s, chain %s, cycle %s)" % [str(wo_red_held), str(wo_chain), str(wo_cycle)])
	# 17. Finding 3: when both vehicles of a crossing-clearance pair are inside the closed
	# crossing, the flag drops so the yielder on the rails gets its excuse after the winner stalls.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])])
	_tool(Action.TRACK)
	_stroke([Vector2(600, 300), Vector2(600, 500)])
	var bi_t = _world._traffic
	bi_t.adopt_network()
	var bi_crossing: Dictionary = _world._roads.rail_crossings[0]
	bi_crossing.feature.set_process(false)
	bi_crossing.feature.barrier = 1.0
	var bi_port := float(bi_crossing.roads[0].offset)
	var bi_a := _junction_car(0, bi_port - 10.0, 1, "car", 1)
	var bi_b := _junction_car(0, bi_port + 10.0, 1, "car", 2)
	for vehicle in _world._cars:
		vehicle.stopped = false
		vehicle.speed_scale = 0.0
	bi_t.adopt_network()
	var bi_both_inside: bool = bi_t._occupies(bi_a, bi_crossing) and bi_t._occupies(bi_b, bi_crossing)
	bi_t._open_pass_pair(bi_a, bi_b, bi_a, true)
	for tick in 60: bi_t.step(1.0 / 60.0)
	var bi_pair: Dictionary = bi_t._pass_pairs[0] if not bi_t._pass_pairs.is_empty() else {}
	var bi_yielder_excused: bool = not bi_pair.is_empty() and not bool(bi_pair.get("crossing_clearance", false)) and bi_t._pass_excused(bi_b, bi_a)
	_check(bi_both_inside and bi_yielder_excused, "Both vehicles inside a closed crossing drop crossing_clearance so the yielder on the rails is excused after the winner stalls (inside %s, excused %s)" % [str(bi_both_inside), str(bi_yielder_excused)])
	# 18. P2-1a: a capped pair whose winner (a bus, so no lane pass around) stands on closed
	# rails blocked by a third car must still end (so the winner can pair with / follow
	# that third car), after which it leaves.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])])
	_tool(Action.TRACK)
	_stroke([Vector2(600, 300), Vector2(600, 500)])
	var r18_t = _world._traffic
	r18_t.adopt_network()
	var r18_crossing: Dictionary = _world._roads.rail_crossings[0]
	r18_crossing.feature.set_process(false)
	r18_crossing.feature.barrier = 1.0
	var r18_port := float(r18_crossing.roads[0].offset)
	var r18_w := _junction_car(0, r18_port, 1, "bus", 1)
	var r18_y := _junction_car(0, r18_port - 25.0, 1, "car", 2)
	var r18_c := _junction_car(0, r18_port + 25.0, 1, "car", 3)
	var r18_q := _junction_car(0, r18_port - 50.0, 1, "car", 4)
	for vehicle in _world._cars: vehicle.stopped = false
	r18_c.speed_scale = 0.0
	r18_q.speed_scale = 0.0
	r18_t.adopt_network()
	var r18_on_rails: bool = r18_t._occupies(r18_w, r18_crossing)
	r18_t._open_pass_pair(r18_w, r18_y, r18_w, true)
	r18_t._pass_pairs[0].started = r18_t._sim_time - r18_t.PASS_THROUGH_MAX_SECONDS
	r18_t.step(1.0 / 60.0)
	var r18_ended := false
	for tick in 25 * 60:
		r18_t.step(1.0 / 60.0)
		if r18_t._pass_pairs.is_empty():
			r18_ended = true
			break
	r18_c.speed_scale = 1.0
	var r18_left := false
	for tick in 15 * 60:
		r18_t.step(1.0 / 60.0)
		if not r18_t._occupies(r18_w, r18_crossing):
			r18_left = true
			break
	_check(r18_on_rails and r18_ended and r18_t.pass_through_capped_count == 1 and r18_left, "A capped pair with its winner on closed rails blocked by a third car ends once and the winner then leaves (ended %s, capped %d, left %s)" % [str(r18_ended), r18_t.pass_through_capped_count, str(r18_left)])
	# 19. P2-1b: both vehicles on closed rails, boxed in (a queue behind the yielder, a
	# third car ahead of the winner): the pair must still end through the restore phases,
	# and both vehicles leave once the third car moves.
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
	r19_t._open_pass_pair(r19_w, r19_y, r19_w, true)
	r19_t._pass_pairs[0].started = r19_t._sim_time - r19_t.PASS_THROUGH_MAX_SECONDS
	r19_t.step(1.0 / 60.0)
	var r19_ended := false
	for tick in 25 * 60:
		r19_t.step(1.0 / 60.0)
		if r19_t._pass_pairs.is_empty():
			r19_ended = true
			break
	r19_c.speed_scale = 1.0
	var r19_left := false
	for tick in 30 * 60:
		r19_t.step(1.0 / 60.0)
		if not r19_t._occupies(r19_w, r19_crossing) and not r19_t._occupies(r19_y, r19_crossing):
			r19_left = true
			break
	_check(r19_both and r19_ended and r19_t.pass_through_capped_count == 1 and r19_left, "Both vehicles on closed rails: the pair ends after the restore phases and both leave once the third car moves (ended %s, capped %d, left %s)" % [str(r19_ended), r19_t.pass_through_capped_count, str(r19_left)])
	# 10. P2-B: a plan-conflict pair with body gap >= GAP + 16 stays open past frame 1 so the
	#     stalled-winner fallback (PASS_THROUGH_WINNER_STALL) runs and excuses the yielder.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 480), Vector2(1000, 480)])])
	_world._traffic.adopt_network()
	var p2b_t := _world._traffic
	var p2b_a := _junction_car(0, 300.0, 1, "bus", 1)
	var p2b_b := _junction_car(0, 300.0 + p2b_t.GAP + 70.0, -1, "car", 2)
	p2b_a.stopped = false
	p2b_b.stopped = false
	_world._traffic.adopt_network()
	var body_gap_p2b: float = p2b_t._car_gap(p2b_a.position, p2b_a.rotation, p2b_b, p2b_a)
	p2b_a.plan = {"points": PackedVector2Array([p2b_a.position, p2b_a.position.lerp(p2b_b.position, 0.33), p2b_a.position.lerp(p2b_b.position, 0.66), p2b_b.position])}
	p2b_b.plan = {"points": PackedVector2Array([p2b_b.position, p2b_b.position.lerp(p2b_a.position, 0.33), p2b_b.position.lerp(p2b_a.position, 0.66), p2b_a.position])}
	var plan_conflict_detected: bool = p2b_t._pair_turn_conflicts(p2b_a, p2b_b)
	p2b_t._pass_pairs.append({"a": p2b_a, "b": p2b_b, "winner": p2b_a, "yielder": p2b_b, "started": p2b_t._sim_time, "last_time": p2b_t._sim_time, "moved_a": 0.0, "moved_b": 0.0, "last_pos_a": p2b_a.position, "last_pos_b": p2b_b.position, "yielder_excused": false, "winner_stall": 0.0})
	p2b_t._pass_active[p2b_a] = true
	p2b_t._pass_active[p2b_b] = true
	p2b_t._set_pass_excuse(p2b_a, p2b_b, true)
	for tick in roundi(0.2 * 60.0):
		p2b_t._sim_time += 1.0 / 60.0
		p2b_t._refresh_pass_pairs()
	var stayed_open_early: bool = p2b_t._pass_pairs.size() == 1 and not bool(p2b_t._pass_pairs[0].yielder_excused)
	for tick in roundi(0.45 * 60.0):
		p2b_t._sim_time += 1.0 / 60.0
		p2b_t._refresh_pass_pairs()
	var fallback_excused: bool = p2b_t._pass_pairs.size() == 1 and bool(p2b_t._pass_pairs[0].yielder_excused) and p2b_t._pass_excused(p2b_b, p2b_a)
	_check(body_gap_p2b >= p2b_t.GAP + 16.0 and plan_conflict_detected and stayed_open_early and fallback_excused, "A plan-conflict pair beyond GAP + 16 stays open until the stalled-winner fallback excuses the yielder (gap %.1f, conflict %s, early_open %s, fallback %s)" % [body_gap_p2b, str(plan_conflict_detected), str(stayed_open_early), str(fallback_excused)])
	# 11. P3: forget_car purges single-edge _targeted_by, STOP timers, cooldowns, and active pairs.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, lanes)
	_world._traffic.set_process(false)
	var fc_t := _world._traffic
	var fc_bus: Node2D = _world._cars[0]
	var fc_car: Node2D = _world._cars[1]
	fc_bus.stopped = false
	fc_car.stopped = false
	fc_t.adopt_network()
	fc_t._set_block_target(fc_car, fc_bus)
	fc_t._spacing_stop_since[fc_car] = 1.0
	fc_t._pass_cooldown[fc_t._pair_key(fc_car, fc_bus)] = {"until": 99.0, "count": 1}
	fc_t._claim_cache[fc_bus] = {"dummy": true}
	fc_t._claim_spare[fc_bus] = {"dummy": true}
	fc_t.forget_car(fc_car)
	var single_edge_clean: bool = fc_t._block_target.is_empty() and fc_t._targeted_by.is_empty() and fc_t._spacing_stop_since.is_empty() and fc_t._pass_cooldown.is_empty() and not fc_t._has_blocks
	fc_t._pass_pairs.append({"a": fc_bus, "b": fc_car, "winner": fc_bus, "yielder": fc_car, "started": fc_t._sim_time, "last_time": fc_t._sim_time, "moved_a": 0.0, "moved_b": 0.0, "last_pos_a": fc_bus.position, "last_pos_b": fc_car.position, "yielder_excused": false, "winner_stall": 0.0})
	fc_t._pass_active[fc_bus] = true
	fc_t._pass_active[fc_car] = true
	fc_t._set_pass_excuse(fc_bus, fc_car, true)
	fc_t.forget_car(fc_bus)
	var pair_clean: bool = fc_t._pass_pairs.is_empty() and fc_t._pass_partner.is_empty() and fc_t._pass_active.is_empty() and not fc_t._claim_cache.has(fc_bus) and not fc_t._claim_spare.has(fc_bus)
	_check(single_edge_clean and pair_clean, "forget_car purges single-edge _targeted_by, STOP timers, cooldowns, active pairs, and claim caches (single %s, pair %s)" % [str(single_edge_clean), str(pair_clean)])
	# 12. Round 5: a closed crossing 5 px ahead of a winner needing ~12 px to clear must veto
	#     the pair while advancing via step(), and a crossing beyond that distance must allow it.
	for cross_gap in [5.0, 25.0]:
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
		# Keep only the road-0 crossing block so r5_car on road 1 is never on_crossing.
		r5_t._blocks = r5_t._blocks.filter(func(blk): return blk.road == 0)
		r5_t._index_blocks = -1
		var r5_entry := -1.0
		for blk in r5_t._blocks:
			if blk.road == 0: r5_entry = float(blk.start)
		r5_bus.offset = r5_entry - cross_gap
		r5_t.bind_car(r5_bus)
		r5_bus.pose()
		r5_car.offset = r5_entry - cross_gap + 33.0
		r5_t.bind_car(r5_car)
		r5_car.pose()
		var r5_init_lim: float = r5_t._crossing_limit(r5_bus, 60.0)
		var r5_init_reach: float = r5_t._pair_clear_reach(r5_bus, r5_car, 200.0)
		var r5_init_gap: float = r5_t._car_gap(r5_bus.position, r5_bus.rotation, r5_car, r5_bus)
		var r5_min_gap := r5_init_gap
		for frame in roundi(4.0 * 60.0):
			r5_t.step(1.0 / 60.0)
			r5_min_gap = minf(r5_min_gap, r5_t._car_gap(r5_bus.position, r5_bus.rotation, r5_car, r5_bus))
		if cross_gap < 10.0:
			_check(r5_entry > 0.0 and r5_init_lim >= 4.5 and r5_init_lim <= 5.5 and r5_init_reach >= 11.5 and r5_t.pass_through_count == 0 and r5_t._pass_pairs.is_empty() and r5_min_gap >= r5_init_gap - 0.01, "A closed crossing 5 px ahead vetoes a pair needing ~12 px to clear (lim %.1f, reach %.1f, count %d, gap %.1f->%.1f)" % [r5_init_lim, r5_init_reach, r5_t.pass_through_count, r5_init_gap, r5_min_gap])
		else:
			_check(r5_entry > 0.0 and r5_init_lim > r5_init_reach and r5_t.pass_through_count >= 1, "A closed crossing beyond the clearing distance allows the pair to open (lim %.1f, reach %.1f, count %d)" % [r5_init_lim, r5_init_reach, r5_t.pass_through_count])


## Nightly 2026-12-22 (`car_stalled`, roads_stress seed 202612222 step 24): on a
## hairpin fold the leader and an oncoming car are both sole-blocked by the
## follower behind the leader, across the fold. The follower records no block
## edge of its own (followers are cleared in _advance), so no exact two-vehicle
## cycle formed and pass-through never fired. The leader-mutual pair through the
## leader edge resolves the saved stall, with that single edge alone (no oncoming
## car needed) and only when spacing behind the leader is what holds the follower
## standing; with pass-through off it stays put.
func _fold_follower_mutual_block() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/nightly_fold_stall.json"))
	# Three cars: the first pair to open must be leader+follower, and neither of
	# them may close on the oncoming car while that pair is active (the existing
	# oncoming-lane separation keeps bodies apart; measured gaps are reported).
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
	var first_pair_a: Node2D = null
	var first_pair_b: Node2D = null
	var first_pair_closed := false
	var min_gap_leader_oncoming := INF
	var min_gap_follower_oncoming := INF
	for frame in 25 * 60:
		_world._traffic.step(1.0 / 60.0)
		for i in trio.size():
			moved[i] += last[i].distance_to(trio[i].position)
			last[i] = trio[i].position
		if first_pair_a == null and not _world._traffic._pass_pairs.is_empty():
			first_pair_a = _world._traffic._pass_pairs[0].a
			first_pair_b = _world._traffic._pass_pairs[0].b
		if first_pair_a != null and not first_pair_closed:
			min_gap_leader_oncoming = minf(min_gap_leader_oncoming, _world._traffic._car_gap(leader.position, leader.rotation, oncoming, leader))
			min_gap_follower_oncoming = minf(min_gap_follower_oncoming, _world._traffic._car_gap(follower.position, follower.rotation, oncoming, follower))
			if _world._traffic._pass_pairs.is_empty(): first_pair_closed = true
	_check(moved[0] > 100.0 and moved[1] > 100.0 and moved[2] > 100.0, "Fold stall from nightly seed 202612222 clears (follower/oncoming/leader moved %.0f/%.0f/%.0f px in 25 s)" % [moved[0], moved[1], moved[2]])
	_check(first_pair_a != null and ((first_pair_a == leader and first_pair_b == follower) or (first_pair_a == follower and first_pair_b == leader)), "The first fold pair is the leader and its follower (opened %s-%s)" % [_world._cars.find(first_pair_a), _world._cars.find(first_pair_b)])
	_check(min_gap_leader_oncoming >= HAIRPIN_BODY_FLOOR and min_gap_follower_oncoming >= HAIRPIN_BODY_FLOOR, "Neither pair car closes on the oncoming car during recovery (min gaps leader %.1f px, follower %.1f px)" % [min_gap_leader_oncoming, min_gap_follower_oncoming])
	_check(_world._traffic.pass_through_count >= 1 and _world._traffic._pass_pairs.is_empty(), "Fold stall resolves through pair pass-through and closes cleanly (count %d, active %d)" % [_world._traffic.pass_through_count, _world._traffic._pass_pairs.size()])
	# Two cars only (leader + follower, the single-edge case): on the pre-fix
	# gates this stood forever because one block edge never reached the branch.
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
	var pair_first_a: Node2D = null
	var pair_first_b: Node2D = null
	for frame in 25 * 60:
		_world._traffic.step(1.0 / 60.0)
		for i in 2:
			var vehicle: Node2D = [keep_follower, keep_leader][i]
			pair_moved[i] += pair_last[i].distance_to(vehicle.position)
			pair_last[i] = vehicle.position
		if pair_first_a == null and not _world._traffic._pass_pairs.is_empty():
			pair_first_a = _world._traffic._pass_pairs[0].a
			pair_first_b = _world._traffic._pass_pairs[0].b
	_check(pair_moved[0] > 100.0 and pair_moved[1] > 100.0, "Two-car fold stall (leader + follower alone) clears on the follower source edge (moved %.0f/%.0f px in 25 s)" % [pair_moved[0], pair_moved[1]])
	_check(pair_first_a != null and ((pair_first_a == keep_leader and pair_first_b == keep_follower) or (pair_first_a == keep_follower and pair_first_b == keep_leader)), "The two-car pair is the leader and its follower (opened %s)" % str(pair_first_a != null))
	_check(_world._traffic.pass_through_count >= 1 and _world._traffic._pass_pairs.is_empty(), "Two-car fold stall opens through the leader edge and closes cleanly (count %d, active %d)" % [_world._traffic.pass_through_count, _world._traffic._pass_pairs.size()])
	# Two cars again, but settled with the standing gap just above GAP (21 px):
	# a refused step restores the previous pose, so the follower can stand there
	# forever with follow room exhausted. The source evidence must still fire.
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
	_check(settled_gap > 21.0, "Two-car fold settles just above GAP for the resting-gap case (gap %.2f px)" % settled_gap)
	var gap_moved := [0.0, 0.0]
	var gap_last: Array = [gap_follower.position, gap_leader.position]
	var gap_at_open := -1.0
	var edge_at_open := false
	var prev_gap: float = settled_gap
	var prev_edge: bool = _world._traffic._block_target.get(gap_follower) == gap_leader
	for frame in 25 * 60:
		_world._traffic.step(1.0 / 60.0)
		for i in 2:
			var vehicle: Node2D = [gap_follower, gap_leader][i]
			gap_moved[i] += gap_last[i].distance_to(vehicle.position)
			gap_last[i] = vehicle.position
		if gap_at_open < 0.0 and not _world._traffic._pass_pairs.is_empty():
			gap_at_open = prev_gap
			edge_at_open = prev_edge
		prev_gap = _world._traffic._car_gap(gap_follower.position, gap_follower.rotation, gap_leader, gap_follower)
		prev_edge = _world._traffic._block_target.get(gap_follower) == gap_leader
	_check(gap_at_open > 21.0, "The resting-gap pair opens while the gap is still above GAP (gap %.2f px at opening)" % gap_at_open)
	_check(edge_at_open, "The follower source edge to its leader is recorded at the step the pair opens")
	_check(gap_moved[0] > 100.0 and gap_moved[1] > 100.0 and _world._traffic.pass_through_count >= 1, "Two-car fold stall with resting gap above GAP still clears (moved %.0f/%.0f px, count %d)" % [gap_moved[0], gap_moved[1], _world._traffic.pass_through_count])
	# Negative: the oncoming car is stopped by the child, so the follower is
	# held by that stopped car as well as by its leader; no leader+follower
	# pair may open and neither car may drive through the other.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	var held_follower: Node2D = _world._cars[0]
	var held_leader: Node2D = _world._cars[3]
	_world._cars[1].stopped = true
	_world._traffic.adopt_network()
	var held_pair_opened := false
	var held_last2: Array = [held_follower.position, held_leader.position]
	var held_moved2 := [0.0, 0.0]
	for frame in 12 * 60:
		_world._traffic.step(1.0 / 60.0)
		for pair in _world._traffic._pass_pairs:
			if (pair.a == held_leader and pair.b == held_follower) or (pair.a == held_follower and pair.b == held_leader): held_pair_opened = true
		for i in 2:
			var vehicle: Node2D = [held_follower, held_leader][i]
			held_moved2[i] += held_last2[i].distance_to(vehicle.position)
			held_last2[i] = vehicle.position
	_check(not held_pair_opened, "No leader+follower pair opens while a child-stopped car also holds the follower")
	_check(held_moved2[0] < 10.0 and held_moved2[1] < 10.0, "Leader and follower stay put behind the child-stopped car (moved %.1f/%.1f px in 12 s)" % [held_moved2[0], held_moved2[1]])
	# Stale co-blocker, pinned to the opening step: a first identical run finds
	# the step at which the leader+follower pair opens; a second run stops the
	# oncoming car one step earlier, so the very next refresh would open the
	# pair on the stale stored co-blocker unless revalidation vetoes it. After
	# release all three recover.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	var pin_follower: Node2D = _world._cars[0]
	var pin_leader: Node2D = _world._cars[3]
	_world._traffic.adopt_network()
	var opening_step := -1
	for step_i in 600:
		_world._traffic.step(1.0 / 60.0)
		for pair in _world._traffic._pass_pairs:
			if (pair.a == pin_leader and pair.b == pin_follower) or (pair.a == pin_follower and pair.b == pin_leader): opening_step = step_i
		if opening_step >= 0: break
	_check(opening_step > 0, "Fold pair opening step pinned for the stale-stop case (step %d)" % opening_step)
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	var stale_follower: Node2D = _world._cars[0]
	var stale_oncoming: Node2D = _world._cars[1]
	var stale_leader: Node2D = _world._cars[3]
	_world._traffic.adopt_network()
	for step_i in opening_step:
		_world._traffic.step(1.0 / 60.0)
	var stale_cos = _world._traffic._follow_co_blockers.get(stale_follower)
	_check(_world._traffic._block_target.get(stale_follower) == stale_leader and stale_cos != null and stale_cos.has(stale_oncoming), "Fold edges form with the oncoming car stored as co-blocker one step before opening")
	# Bookkeeping: a same-target re-record drops the stored co-blocker list but
	# keeps the edge age. Shown on the oncoming car's own edge, whose stored
	# list is planted here and cleared by the re-record itself.
	_world._traffic._follow_co_blockers[stale_oncoming] = [stale_leader]
	var cos_since_before: float = _world._traffic._block_since.get(stale_oncoming, -1.0)
	_world._traffic._set_block_target(stale_oncoming, stale_follower)
	_check(not _world._traffic._follow_co_blockers.has(stale_oncoming) and is_equal_approx(float(_world._traffic._block_since.get(stale_oncoming, -2.0)), cos_since_before), "Same-target re-record clears stored co-blockers and keeps the edge age")
	stale_oncoming.stopped = true
	var stale_opened := false
	for frame in 6 * 60:
		_world._traffic.step(1.0 / 60.0)
		for pair in _world._traffic._pass_pairs:
			if (pair.a == stale_leader and pair.b == stale_follower) or (pair.a == stale_follower and pair.b == stale_leader): stale_opened = true
	_check(not stale_opened, "No leader+follower pair opens on the stale co-blocker edge after the child stop")
	stale_oncoming.stopped = false
	var stale_trio: Array = [stale_follower, stale_oncoming, stale_leader]
	var stale_moved := [0.0, 0.0, 0.0]
	var stale_last: Array = [stale_follower.position, stale_oncoming.position, stale_leader.position]
	var stale_recovered := false
	for frame in 25 * 60:
		_world._traffic.step(1.0 / 60.0)
		for i in stale_trio.size():
			stale_moved[i] += stale_last[i].distance_to(stale_trio[i].position)
			stale_last[i] = stale_trio[i].position
		for pair in _world._traffic._pass_pairs:
			if (pair.a == stale_leader and pair.b == stale_follower) or (pair.a == stale_follower and pair.b == stale_leader): stale_recovered = true
	_check(stale_recovered and stale_moved[0] > 100.0 and stale_moved[1] > 100.0 and stale_moved[2] > 100.0, "After release all three fold cars recover (moved %.0f/%.0f/%.0f px, pair reopened %s)" % [stale_moved[0], stale_moved[1], stale_moved[2], str(stale_recovered)])
	# Negative: an ordinary same-lane queue waiting at a STOP rule must open no
	# pair; the follower stands because of the line and its leader, and follows
	# normally once the leader goes.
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
	var queue_opened := 0
	for frame in 12 * 60:
		_world._traffic.step(1.0 / 60.0)
		queue_opened = maxi(queue_opened, _world._traffic.pass_through_count)
	_check(queue_opened == 0 and _world._traffic._pass_pairs.is_empty(), "An ordinary queue at a STOP line opens no pass-through pair (count %d, active %d)" % [_world._traffic.pass_through_count, _world._traffic._pass_pairs.size()])
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, data)
	_world._traffic.set_process(false)
	for vehicle in _world._cars: vehicle.stopped = false
	_world._traffic.pass_through_enabled = false
	_world._traffic.adopt_network()
	var held: Array = [_world._cars[0], _world._cars[1], _world._cars[3]]
	var held_moved := [0.0, 0.0, 0.0]
	var held_last: Array = [held[0].position, held[1].position, held[2].position]
	for frame in 12 * 60:
		_world._traffic.step(1.0 / 60.0)
		for i in held.size():
			held_moved[i] += held_last[i].distance_to(held[i].position)
			held_last[i] = held[i].position
	_check(held_moved[0] < 10.0 and held_moved[1] < 10.0 and held_moved[2] < 10.0, "With pass-through off, the fold stall stays (moved %.1f/%.1f/%.1f px in 12 s)" % [held_moved[0], held_moved[1], held_moved[2]])


## Narrow seed-193 STOP rescue: a car held by spacing >= STOP_SECONDS within 16 px of
## its STOP line may take a clear exit in _free_exit (leaving the line early after
## standing still), while a normal free approach or an obstacle that clears before
## _free_exit must still perform the full STOP at the line.
func _stop_early_rescue_checks() -> void:
	var stop_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hairpin_bus_car_stop.json"))
	# 1. Seed-193 fixture: early rescue adopts the capsule-clear exit (note: OBB overlaps sbus by ~3.8 px, validated separately).
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, stop_data)
	_world._traffic.set_process(false)
	var bus: Node2D = _world._cars[0]
	var car: Node2D = _world._cars[1]
	bus.stopped = false
	car.stopped = false
	_world._traffic.adopt_network()
	var rescued_at := -1.0
	var rescued_plan := {}
	for frame in 4 * 60:
		_world._traffic.step(1.0 / 60.0)
		if rescued_at < 0.0 and car.stop_done:
			rescued_at = frame / 60.0
			rescued_plan = car.plan.duplicate(true)
			break
	var rescue_capsule_ok := false
	if not rescued_plan.is_empty():
		var curve := Main.RoadCar.curve_from(rescued_plan.points)
		var min_cap := INF
		var length := curve.get_baked_length()
		for k in ceili(length) + 1:
			var at := curve.sample_baked_with_rotation(minf(length, float(k)))
			min_cap = minf(min_cap, _world._traffic.capsule_gap(at.origin, at.get_rotation(), bus.position, bus.rotation, car.body_half_length() - 8.0, bus.body_half_length() - 8.0))
		rescue_capsule_ok = min_cap >= HAIRPIN_BODY_FLOOR
	_check(rescued_at >= _world._traffic.YIELD_AFTER - 0.1 and rescued_plan.has("start_progress") and rescue_capsule_ok, "Car held by spacing before its STOP line gets an early capsule-clear rescue exit (at %.2f s, start_progress %s, cap_ok %s)" % [rescued_at, str(rescued_plan.has("start_progress")), str(rescue_capsule_ok)])
	# 2. If the spacing obstacle disappears after STOP_SECONDS but before _free_exit adopts an exit,
	#    the car must STILL stop at the line for STOP_SECONDS before entering the junction.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, stop_data)
	_world._traffic.set_process(false)
	var b2: Node2D = _world._cars[0]
	var c2: Node2D = _world._cars[1]
	b2.stopped = false
	c2.stopped = false
	_world._traffic.adopt_network()
	var net2 = _world._roads.network
	var ed2: Dictionary = net2.edges[c2.edge]
	var n2: int = ed2.to if c2.direction > 0 else ed2.from
	var stop_pos2: float = ed2.length - _world._traffic._trim(c2.edge, n2)
	for frame in roundi(1.3 * 60.0): _world._traffic.step(1.0 / 60.0)
	var pre_done: bool = c2.stop_done
	_world._cars.erase(b2)
	b2.queue_free()
	var entered_at := -1.0
	var stood_at_line := 0.0
	for frame in 4 * 60:
		_world._traffic.step(1.0 / 60.0)
		if c2.turn.is_empty() and stop_pos2 - c2.progress <= 0.5 and c2.speed <= 0.01: stood_at_line += 1.0 / 60.0
		if not c2.turn.is_empty():
			entered_at = frame / 60.0
			break
	_check(not pre_done and entered_at >= 0.0 and stood_at_line >= _world._traffic.STOP_SECONDS - 0.1, "Car released from spacing before rescue still stops at the STOP line (pre_done %s, stood %.2f s, entered %.2f s)" % [str(pre_done), stood_at_line, entered_at])
	# 3. Free approach to a STOP sign never passes the line without waiting STOP_SECONDS.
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
	# 4. A car held by a leader (not spacing) within 16 px of a STOP line never skips the STOP.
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
	_check(not lback.stop_done and not _world._traffic._spacing_stop_since.has(lback) and lback.turn.is_empty(), "Car held by a leader within 16 px of a STOP line is never rescued early (stop_done %s, spacing_since %s)" % [str(lback.stop_done), str(_world._traffic._spacing_stop_since.has(lback))])
	# 5. P3-1: if an early STOP-rescued plan is dropped before entering the turn, stop_done resets.
	await _fresh()
	_world._traffic.set_process(false)
	Main.WorldStore.restore(_world, stop_data)
	_world._traffic.set_process(false)
	var d_bus: Node2D = _world._cars[0]
	var d_car: Node2D = _world._cars[1]
	d_bus.stopped = false
	d_car.stopped = false
	_world._traffic.adopt_network()
	var d_rescued := false
	for frame in 4 * 60:
		_world._traffic.step(1.0 / 60.0)
		if d_car.stop_done and d_car.plan.has("start_progress") and d_car.plan.get("stop_rescued", false):
			d_rescued = true
			break
	var d_ed: Dictionary = _world._roads.network.edges[d_car.edge]
	var d_node: int = d_ed.to if d_car.direction > 0 else d_ed.from
	var d_line: float = d_ed.length - _world._traffic._trim(d_car.edge, d_node)
	_world._traffic._owners[d_node] = d_bus
	_world._traffic.step(1.0 / 60.0)
	var d_reset: bool = d_car.plan.is_empty() and not d_car.stop_done
	_world._traffic._owners.erase(d_node)
	_world._cars.erase(d_bus)
	d_bus.queue_free()
	var d_stood := 0.0
	var d_entered := false
	for frame in 4 * 60:
		_world._traffic.step(1.0 / 60.0)
		if d_car.turn.is_empty() and d_line - d_car.progress <= 0.5 and d_car.speed <= 0.01: d_stood += 1.0 / 60.0
		if not d_car.turn.is_empty():
			d_entered = true
			break
	_check(d_rescued and d_reset and d_entered and d_stood >= _world._traffic.STOP_SECONDS - 0.1, "Dropping an early STOP-rescued plan resets stop_done so the car stops at the line again (rescued %s, reset %s, stood %.2f s, entered %s)" % [str(d_rescued), str(d_reset), d_stood, str(d_entered)])


## Mutual fold block with one vehicle on an *open* level crossing (seen in
## saved worlds): the vehicle on the rails is sole-blocked by its pair partner
## across the fold, but clearing vehicles recorded no block edge and pairs were
## skipped on crossings, so both stood on/near the rails forever. With the
## crossing open (stopped train parked far away, barriers up) the pair must
## record, open and clear. The closed-gate case is tested separately.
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
	var drive := _drive_pair(bus, car, 23.0, true)
	_check(on_open_crossing, "Car stands on an open crossing at the fold stall (on_crossing %s)" % str(_world._traffic.on_crossing(car)))
	_check(drive.moved[0] > 100.0 and drive.moved[1] > 100.0, "Bus and car blocked on an open crossing clear the fold instead of standing on the rails (moved %.0f and %.0f px)" % [drive.moved[0], drive.moved[1]])
	_check(drive.max_still_at_end < 0.5, "Both vehicles move at the end of the open-crossing drive (longest wait %.2f s)" % drive.max_still_at_end)
	_check(drive.reciprocal and drive.separated and _world._traffic.pass_through_capped_count == 0 and _world._traffic._pass_pairs.is_empty(), "Open-crossing pair has both block edges and separates without a timeout (reciprocal %s, separated %s, capped %d, active %d)" % [str(drive.reciprocal), str(drive.separated), _world._traffic.pass_through_capped_count, _world._traffic._pass_pairs.size()])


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
		owner.held_node = node
		var start: Vector2 = owner.position
		var first_start: Vector2 = first.position
		var second_start: Vector2 = second.position
		first.stopped = stopped_waiter
		_check(not traffic._maneuver_clear(owner, owner.plan) and traffic._blocks_plan(owner, first) and traffic._blocks_plan(owner, second), "Two buses obstruct the reserved turn")
		var both_wait_for_owner := false
		var separated := false
		for frame in 12 * 60:
			traffic.step(1.0 / 60.0)
			both_wait_for_owner = both_wait_for_owner or (traffic._block_target.get(first) == owner and traffic._block_target.get(second) == owner)
			if owner.position.distance_to(start) > 85.0 and first.position.distance_to(first_start) > 25.0 and second.position.distance_to(second_start) > 25.0 and traffic._pass_pairs.is_empty():
				separated = true
				break
		if stopped_waiter:
			_check(traffic.pass_through_count == 0 and first.position.is_equal_approx(first_start), "A bus stopped by the player rules out junction pass-through")
		else:
			_check(both_wait_for_owner, "Both blockers wait for the owner")
			_check(separated and traffic.pass_through_capped_count == 0, "The owner and both waiters clear the multi-vehicle stall without a timeout")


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
	turning.held_node = node
	traffic._owners[node] = turning
	var gate: Node2D = block.crossings[0].feature
	gate.set_process(false)
	gate.barrier = 1.0
	_check(traffic._turn_blocked(turning), "The side-road turn respects the closed crossing")
	gate.barrier = 0.0
	_check(not traffic._block_exit_clear(block, 1, turning) and traffic._maneuver_clear(turning, turning.plan), "The incoming road's exit is queued and the turn onto the side road is clear")
	for frame in 2 * 60: traffic.step(1.0 / 60.0)
	_check(turning.road == 1 and queue.stopped and traffic.pass_through_count == 0, "The vehicle can turn away from the queued crossing and keeps normal spacing")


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
		var reciprocal := false
		var armed := false
		var closed_with_car := false
		var outsider_entry := false
		var outsider_excused := false
		var body_clear := true
		var was_on_rails: bool = traffic._occupies(car, crossing)
		var cleared := false
		var passed := false
		var closed_pair_safely := false
		var was_paired := false
		var moved := [0.0, 0.0]
		var dt := 1.0 / 60.0
		for frame in 30 * 60:
			if traffic._block_target.get(car) == bus and traffic._block_target.get(bus) == car:
				reciprocal = true
			if not armed and ((close_before_pair and reciprocal) or (not close_before_pair and not traffic._pass_pairs.is_empty())):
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
			if closed and bus_was_out and traffic._occupies(car, crossing) and traffic._pass_excused(bus, car): outsider_excused = true
			if was_paired and traffic._pass_pairs.is_empty():
				closed_pair_safely = traffic._car_gap(car.position, car.rotation, bus, car) >= traffic.GAP
			was_paired = not traffic._pass_pairs.is_empty()
			cleared = cleared or (closed_with_car and not traffic._occupies(car, crossing))
			passed = cleared and train._head > float(crossing.track_offset) + 72.0
			if passed and moved[0] > 45.0 and moved[1] > 45.0 and traffic._pass_pairs.is_empty(): break
		var phase := "before" if close_before_pair else "after"
		_check(was_on_rails and reciprocal and armed and closed_with_car, "Crossing closes %s the pair opens with one car already on the rails" % phase)
		_check(not outsider_entry and not outsider_excused and body_clear, "Closing %s pair opening keeps the outsider out and train bodies clear (entry %s, exemption %s, clearance %s)" % [phase, outsider_entry, outsider_excused, body_clear])
		_check(cleared and passed and moved[0] > 45.0 and moved[1] > 45.0, "Both vehicles get moving and then the train passes when the crossing closes %s pair opening" % phase)
		_check(closed_pair_safely and traffic.pass_through_capped_count == 0, "Pair separates without a timeout when the crossing closes %s pair opening" % phase)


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
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(track, Color.RED, wagons)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	return train


## Drives two vehicles for `seconds` and reports how far each went, the smallest capsule gap
## between them, the longest single step and how long both had stood still at the end.
func _drive_pair(first: Node2D, second: Node2D, seconds: float, inspect_pair := false) -> Dictionary:
	var moved := [0.0, 0.0]
	var last := [first.position, second.position]
	var still := [0.0, 0.0]
	var smallest_gap := INF
	var largest_step := 0.0
	var reciprocal := false
	var separated := false
	var was_active := false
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
		var gap: float = traffic._car_gap(first.position, first.rotation, second, first)
		smallest_gap = minf(smallest_gap, gap)
		if inspect_pair:
			reciprocal = reciprocal or (traffic._block_target.get(first) == second and traffic._block_target.get(second) == first)
			if was_active and traffic._pass_pairs.is_empty(): separated = gap >= traffic.GAP
			was_active = not traffic._pass_pairs.is_empty()
	return {"moved": moved, "smallest_gap": smallest_gap, "largest_step": largest_step, "still_at_end": minf(still[0], still[1]), "max_still_at_end": maxf(still[0], still[1]), "reciprocal": reciprocal, "separated": separated}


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
	_check(cars[1].turn.is_empty() and cars[1].direction == 1 and blocked.wait_seconds > Watch.DEADLOCK_LIMIT, "A car waits at the dead end behind a car queued at a stopped car (waited %.1f s)" % blocked.wait_seconds)
	_check(held.has(cars[1]) and held.has(blocked) and held.has(cars[3]) and held.has(cars[4]), "Every car of the queue and turn chain is held by the stopped car")
	_check(codes.is_empty(), "Waiting through a chain of queues at a stopped car is not a deadlock or a stall (%s)" % [codes.keys()])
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
		_check(jam.all(func(car): return car.wait_seconds > Watch.DEADLOCK_LIMIT and not held.has(car)), "The corner jam %s holds its three vehicles and none is excused" % label)
		_check(codes.has("road_deadlock"), "The corner jam %s is reported as a deadlock (%s)" % [label, codes.keys()])
		if queued != null: _check(held.has(queued), "The car queued behind the stopped car next to the jam is held by the child")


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
	for i in 60 * 20: park._move(1.0 / 60.0)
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
	for i in 60 * 12: park._move(1.0 / 60.0)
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
	var seen := {"mismatches": 0, "on": 0, "obstacles": 0, "probes": 0}
	var probe := func(label: String, columns: Array) -> void:
		var network = _world._roads.network
		for x in columns:
			# The road of this column and a heading across the rails, as a car on it has.
			car.road = -1
			for road in network.curves.size():
				if network.curves[road].get_closest_point(Vector2(x, 300)).distance_to(Vector2(x, 300)) < 2.0: car.road = road
			if car.road < 0: continue
			car.rotation = PI * 0.5
			for y in range(110, 580, 24):
				car.position = Vector2(x, y)
				for offset in [320.0, 450.0, 560.0, 700.0]:
					train.park_at(offset)
					var answers: Array = []
					for shortcuts in [true, false]:
						traffic.opt_crossing_queries = shortcuts
						answers.append([traffic.on_crossing(car), traffic._crossing_obstacle(car.position, car.rotation, car, car.position)])
					traffic.opt_crossing_queries = true
					seen.probes += 1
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
	_check(seen.mismatches == 0, "Crossing shortcuts answer as the full searches after every edit (%d differences in %d probes)" % [seen.mismatches, seen.probes])


## What the traffic remembers about the road network (junction trims) must give what it works out
## afresh, before and after the layout is edited and a traffic light changes the trims; and the
## bend limit of awkward geometry (sub-unit kink, narrow spike, float32-flattened chords) stays.
func _static_geometry_memo() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var probe_car = Main.RoadCar.new()
	probe_car.world = _world
	var seen := {"straight": 0, "bent": 0, "probes": 0, "mismatches": 0, "trims": 0}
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
					if memo != plain:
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
	# Bends the lane ahead sees but sampled shortcuts could miss (there is no shortcut now): _bend_speed itself must slow the car.
	# A kink shorter than a unit: a car at forward progress 84.5 looks at the lane 90.5 and 140.5 along the road.
	_world._roads.replace([PackedVector2Array([Vector2(100, 300), Vector2(240.25, 300), Vector2(240.25, 300.25), Vector2(240.5, 300.25), Vector2(500, 300.25)])])
	traffic.adopt_network()
	probe_car.edge = 0
	probe_car.direction = 1
	probe_car.progress = 84.5
	var kink_speed: float = traffic._bend_speed(probe_car)
	_check(is_finite(kink_speed) and kink_speed < 36.0, "A kink inside one unit of road slows the car that looks ahead across it (%s)" % kink_speed)
	compare.call("a sub-unit kink", 1600)
	# A narrow spike far along a long edge (vertical heading at float32 offset 2048.0): a car at forward
	# progress 1992.0 looks at 1998 and 2048 and must slow down for it.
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
	_check(is_finite(spike_speed) and spike_speed < 36.0, "A narrow spike far along a long edge slows the car that looks ahead across it (%s)" % spike_speed)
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
