extends Node
## Little helpers at a station that sends trains off by itself and has its helper
## badge switched on. When a train stops there, the passengers in its wagons get off
## one after another onto the platform; then the people and animals standing on the
## platform board the empty wagons. Everyone walks, the train waits for them, and
## whatever the child does by hand (stopping the train, carrying someone) wins.
const Station := preload("res://scripts/station.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const STEP_GAP := 0.55
const WALK_SPEED := 60.0
const CRATE_SLIDE_TIME := 0.65
const TRANSSHIP_REACH := 280.0
const WAGON_HEIGHT_3D := 0.63
const TRUCK_BED_HEIGHT_3D := 0.48
## A bus the child drives also picks up figures standing this close around the
## shelter, and its wider bays allow longer last steps (map units).
const PLATFORM_MARGIN := 14.0
const BOARD_REACH := 40.0
const MANUAL_BOARD_REACH := 56.0
const BED_REACH := 48.0
const MANUAL_BED_REACH := 64.0
## On a figure without a destination: the stop where it got on a bus the child
## drives, so it rides at least to another one. Never saved.
const BOARDED_STOP := "boarded_stop"
var world
var _visits: Array = []
var _counter := 0


## Finds the nearest visible warehouse within `TRANSSHIP_REACH` of `station_pos`,
## preferring one bound to a road if multiple are within reach.
static func find_linked_warehouse(world_ref, station_pos: Vector2, exclude: Node2D = null) -> Node2D:
	if world_ref == null: return null
	var best: Node2D = null
	var best_bound := false
	var best_dist := INF
	for feature in world_ref._features:
		if not is_instance_valid(feature) or not feature.visible or feature == exclude: continue
		if feature.kind != "warehouse": continue
		var dist: float = feature.global_position.distance_to(station_pos)
		if dist > TRANSSHIP_REACH: continue
		var bound: bool = feature.road >= 0
		if best == null or (bound and not best_bound) or (bound == best_bound and dist < best_dist):
			best = feature
			best_bound = bound
			best_dist = dist
	return best


## Finds the nearest visible station within `TRANSSHIP_REACH` of `warehouse_pos`.
static func find_linked_station(world_ref, warehouse_pos: Vector2, exclude: Node2D = null) -> Node2D:
	if world_ref == null: return null
	var best: Node2D = null
	var best_dist := INF
	for station in world_ref._all_stations():
		if not is_instance_valid(station) or not station.visible or station == exclude: continue
		var dist: float = station.global_position.distance_to(warehouse_pos)
		if dist > TRANSSHIP_REACH: continue
		if best == null or dist < best_dist:
			best = station
			best_dist = dist
	return best


func linked_warehouse(station: Node2D) -> Node2D:
	if not is_instance_valid(station): return null
	return find_linked_warehouse(world, station.global_position)


func linked_station(warehouse: Node2D) -> Node2D:
	if not is_instance_valid(warehouse): return null
	return find_linked_station(world, warehouse.global_position)


func _visit_owns_parent(visit: Dictionary, parent: Node) -> bool:
	return parent != null and (visit.station == parent or visit.get("warehouse") == parent)


func _is_crate_boarding(item: Node2D) -> bool:
	for visit in _visits:
		if visit.has("boarding") and visit.boarding.has(item): return true
	return false


## A flatbed truck has stopped at a warehouse ramp: calmly load or unload
## crates one by one without forced destinations or points. In Free Drive the
## child may ask for "load" or "unload"; empty chooses as for an AI truck.
## Returns the exchange that started, or "" when there is nothing to do.
func arrive_truck(truck: Node2D, warehouse: Node2D, preferred_action := "") -> String:
	if not is_instance_valid(truck) or not is_instance_valid(warehouse): return ""
	var loaded := _truck_crates(truck).size()
	var ramp := _warehouse_crates(warehouse).size()
	var free_slots := _warehouse_free_slots(warehouse).size()
	var action := ""
	if preferred_action == "load":
		if ramp > 0 and loaded < truck.seats.size(): action = "load"
	elif preferred_action == "unload":
		if loaded > 0 and free_slots > 0: action = "unload"
	elif loaded == 0 and ramp > 0:
		action = "load"
	elif loaded >= 2 and free_slots > 0:
		action = "unload"
	elif loaded == 1:
		if ramp > 0: action = "load"
		elif free_slots > 0: action = "unload"
	if action.is_empty(): return ""
	for visit in _visits.duplicate():
		if visit.station == warehouse:
			if visit.train == truck: return ""
			# Like the bus platform: the child's exchange is never taken over.
			if is_instance_valid(visit.train) and visit.train.free_drive: return ""
			_finish(visit)
	_counter += 1
	_visits.append({"mode": "truck", "action": action, "train": truck, "station": warehouse, "warehouse": warehouse, "wait": 0.7, "id": _counter, "reserved": [], "seat_for": {}, "walkers": [], "boarding": {}, "unloading": {}, "held": false, "full": false})
	return action


## A bus has stopped at a bus stop: people waiting there who wish to ride to another
## stop board it, and passengers whose goal this is get off.
func arrive_bus(bus: Node2D, stop: Node2D) -> void:
	if not _has_trip_business(bus, stop): return
	for visit in _visits.duplicate():
		if visit.station != stop: continue
		# A detached bus does not take part in lane spacing. Keep its
		# platform until the child's exchange finishes or the doors close.
		if is_instance_valid(visit.train) and visit.train.free_drive: return
		_finish(visit)
	_counter += 1
	_visits.append({"train": bus, "station": stop, "phase": "alight", "wait": 0.7, "id": _counter, "reserved": [], "walkers": [], "boarding": {}, "held": false, "full": false})


## A pending boarder still belongs to the platform until the seat accepts
## them. In particular a save must not put them at the moving seat's target.
func platform_position(item: Node2D) -> Vector2:
	for visit in _visits:
		if _visit_owns_parent(visit, item.get_parent()) and visit.has("boarding") and visit.boarding.has(item):
			return visit.boarding[item]
	return item.saved_position()


func bus_walking(bus: Node2D) -> bool:
	for visit in _visits:
		if visit.train != bus: continue
		for item in visit.walkers:
			if is_instance_valid(item) and item.is_moving(): return true
	return false


func vehicle_visit_active(vehicle: Node2D) -> bool:
	return _visits.any(func(visit): return visit.train == vehicle)


## A takeover, handback or drive-off cannot wait for the next helper tick.
## Cancel unfinished transfers before the bus or truck moves or a snapshot is
## taken: walkers return to the platform, a sliding crate to where it came from.
func cancel_vehicle_visit(vehicle: Node2D) -> void:
	for visit in _visits.duplicate():
		if visit.train == vehicle: _finish(visit)


func cancel_bus_visit(bus: Node2D) -> void:
	cancel_vehicle_visit(bus)


## Synchronously cancels any active visit whose primary station/warehouse matches
## `station`. When `station` is a warehouse linked to an active train visit,
## detaches the warehouse and restores its mid-slide crates while keeping the
## station's passenger visit alive.
func cancel_station_visits(station: Node2D) -> void:
	for visit in _visits.duplicate():
		if visit.station == station:
			_finish(visit)
		elif visit.get("warehouse") == station:
			_release_warehouse_boarding(visit, station)
			visit.warehouse = null
			visit.walkers = visit.walkers.filter(func(item) -> bool:
				return is_instance_valid(item) and item != world._dragged_cargo and item.is_moving())
			if visit.walkers.is_empty() and visit.held and is_instance_valid(visit.train):
				visit.train.release_loading()
				visit.held = false


## Resets pending in-flight boarding/slide tracking across every active visit
## before HistoryState restores snapshot positions, releasing loading holds
## while keeping active visits alive so unrelated Undo/Redo edits do not kill
## ongoing passenger, bus or truck exchanges.
func reset_pending_visits() -> void:
	for visit in _visits:
		if visit.has("boarding"):
			for item in visit.boarding:
				if not is_instance_valid(item) or not item.is_moving(): continue
				var parent = item.get_parent()
				if is_instance_valid(parent) and _visit_owns_parent(visit, parent):
					item.place(parent, visit.boarding[item], false)
			visit.boarding.clear()
		if visit.has("unloading"): _return_unloading(visit)
		if visit.has("seat_for"): visit.seat_for.clear()
		if visit.has("reserved"): visit.reserved.clear()
		if visit.has("walkers"): visit.walkers.clear()
		if visit.held and is_instance_valid(visit.train):
			visit.train.release_loading()
		visit.held = false


## Synchronously cancels every active visit (e.g. test reset).
func cancel_all_visits() -> void:
	for visit in _visits.duplicate():
		_finish(visit)


## Called when the child picks up a crate or figure directly: drops it from
## any pending boarding/walker tracking so a slide tween or stale reservation
## cannot fight the child's drag or overwrite the ramp position.
func cancel_item_boarding(item: Node2D) -> void:
	if item.has_meta(BOARDED_STOP): item.remove_meta(BOARDED_STOP)
	for visit in _visits:
		if visit.has("boarding"): visit.boarding.erase(item)
		if visit.has("unloading"): visit.unloading.erase(item)
		visit.walkers.erase(item)
		if visit.has("seat_for") and visit.seat_for.has(item):
			var seat = visit.seat_for[item]
			visit.seat_for.erase(item)
			visit.reserved.erase(seat)


## A train has just stopped at `station`: starts a visit.
func arrive(train: Node2D, station: Node2D) -> void:
	var full: bool = station.helpers and station.automatic_departure
	if not full and not _has_trip_business(train, station): return
	for visit in _visits.duplicate():
		if visit.station == station: _finish(visit)
	var wh: Node2D = linked_warehouse(station) if full else null
	_counter += 1
	_visits.append({"train": train, "station": station, "warehouse": wh, "phase": "alight", "wait": 0.7, "id": _counter, "reserved": [], "seat_for": {}, "walkers": [], "boarding": {}, "unloaded_crates": [], "held": false, "full": full})


func _process(delta: float) -> void:
	if _visits.is_empty() or world.simulation_paused: return
	for visit in _visits.duplicate():
		if not _step(visit, delta): _finish(visit)


## Ends a visit and lets the train go on if it was kept waiting for it.
func _finish(visit: Dictionary) -> void:
	if visit.has("boarding"):
		for item in visit.boarding:
			if not is_instance_valid(item) or not item.is_moving(): continue
			var parent = item.get_parent()
			if is_instance_valid(parent) and _visit_owns_parent(visit, parent):
				item.place(parent, visit.boarding[item], false)
	if visit.has("unloading"): _return_unloading(visit)
	_visits.erase(visit)
	if visit.held and is_instance_valid(visit.train): visit.train.release_loading()
	visit.held = false


## Crates still sliding off a truck the child drives go back to their bed slots.
## When its slot is taken or the truck is going away, the crate stays on the ramp
## place it was heading for.
func _return_unloading(visit: Dictionary) -> void:
	var truck_stays: bool = is_instance_valid(visit.train) and not visit.train.is_queued_for_deletion() and visit.train in world._cars
	var ramp_stays: bool = is_instance_valid(visit.station) and not visit.station.is_queued_for_deletion()
	for item in visit.unloading:
		if not is_instance_valid(item) or not item.is_moving() or item == world._dragged_cargo: continue
		if item.get_parent() != visit.station: continue
		var seat = visit.unloading[item]
		if truck_stays and is_instance_valid(seat) and not seat.is_queued_for_deletion() and seat.load_item == null and not (seat == world._drag_parent and world._dragged_cargo != null):
			seat.load_item = item
			item.place(seat, Vector2.ZERO, false)
		elif ramp_stays:
			item.place(visit.station, item.saved_position(), false)
	visit.unloading.clear()


## Advances one visit; false when it is over or cancelled.
func _step(visit: Dictionary, delta: float) -> bool:
	if visit.get("mode", "") == "truck": return _step_truck(visit, delta)
	var train: Node2D = visit.train
	var station: Node2D = visit.station
	if not is_instance_valid(train) or not is_instance_valid(station): return false
	# Rail stations and bus stops live in differently typed lists; looking one up in the
	# other's list is an engine error.
	if station not in (world._all_stations() if station is Station else world._features): return false
	# A stop by hand, or a vehicle that has left or been undone, ends the visit.
	if _is_bus(train):
		if train not in world._cars or train.waiting_stop != station: return false
	elif train not in world._trains or not train.stopped or train._waiting_station != station or (visit.full and not station.helpers): return false
	var wh: Node2D = visit.get("warehouse")
	if wh != null and (not is_instance_valid(wh) or wh not in world._features or wh.global_position.distance_to(station.global_position) > TRANSSHIP_REACH):
		_release_warehouse_boarding(visit, wh)
		visit.warehouse = null
		wh = null
	# The train waits while anyone is still on the way (one hold per visit, so a figure
	# that disappears on the way can never keep the train for good).
	visit.walkers = visit.walkers.filter(func(item) -> bool:
		return is_instance_valid(item) and item != world._dragged_cargo and item.is_moving())
	var walking: bool = not visit.walkers.is_empty()
	if walking != visit.held:
		visit.held = walking
		if walking: train.hold_for_loading()
		else: train.release_loading()
	visit.wait -= delta
	if visit.wait > 0.0: return true
	# The child is holding Gas to drive on: only the current walkers finish.
	if _is_manual_bus(train) and world._free_drive.leaving_platform(train): return true
	if visit.phase == "alight":
		var wagon = _wagon_with_passenger(train, visit)
		if wagon != null and _alight(visit, wagon): visit.wait = STEP_GAP
		elif wh != null and not _is_bus(train) and _unload_crate(visit, wh): visit.wait = STEP_GAP
		else:
			visit.phase = "board"
			visit.wait = 0.9
		return true
	if walking: return true
	var pair: Dictionary = _next_boarding(visit)
	if not pair.is_empty():
		_board(visit, pair.item, pair.wagon)
		visit.wait = STEP_GAP
		return true
	if wh != null and not _is_bus(train):
		var crate_pair: Dictionary = _next_crate_boarding(visit, wh)
		if not crate_pair.is_empty():
			_board_crate(visit, crate_pair.item, crate_pair.wagon)
			visit.wait = STEP_GAP
			return true
	return false


func _release_warehouse_boarding(visit: Dictionary, wh: Node2D) -> void:
	if not visit.has("boarding"): return
	for item in visit.boarding.keys():
		if not is_instance_valid(item) or (is_instance_valid(wh) and item.get_parent() == wh):
			if is_instance_valid(item) and is_instance_valid(wh) and item.is_moving():
				item.place(wh, visit.boarding[item], false)
			visit.boarding.erase(item)
			visit.walkers.erase(item)
			if visit.has("seat_for") and visit.seat_for.has(item):
				visit.reserved.erase(visit.seat_for[item])
				visit.seat_for.erase(item)
	# Also stop any phase-1 unload crate that is still sliding onto this warehouse.
	if is_instance_valid(wh):
		for item in visit.walkers.duplicate():
			if is_instance_valid(item) and item.get_parent() == wh and item.is_moving():
				item.place(wh, item.saved_position(), false)
				visit.walkers.erase(item)


func _is_bus(vehicle) -> bool:
	return "seats" in vehicle


## A bus in Free Drive. Only for this one are the relaxed boarding rules below;
## buses driven by the traffic keep to real trips.
func _is_manual_bus(vehicle) -> bool:
	return _is_bus(vehicle) and vehicle.free_drive


## The places of a vehicle that carry a passenger: the wagons of a train, the seats of a bus.
func _carriers(vehicle) -> Array:
	return vehicle.seats if _is_bus(vehicle) else vehicle.cars.slice(1)


func _is_character(item) -> bool:
	return is_instance_valid(item) and "character_kind" in item and not item.character_kind.is_empty()


func _wagon_with_passenger(train: Node2D, visit: Dictionary):
	for carrier in _carriers(train):
		var item = carrier.load_item
		if _is_character(item) and item.visible and (visit.full or _gets_off(item, train, visit.station)): return carrier
	return null


## Whether this passenger wants to leave here: at its goal, or without any. One
## who just hopped on for a ride with the child stays until another stop.
func _gets_off(item: Node2D, train: Node2D, station: Node2D) -> bool:
	if item.trip_to == station: return true
	if not _is_bus(train) or is_instance_valid(item.trip_to): return false
	return not train.free_drive or item.get_meta(BOARDED_STOP, null) != station


## A figure on the platform that wishes to ride to a station this train serves.
func _trip_ready(item, train: Node2D, station: Node2D) -> bool:
	if not _is_character(item) or not is_instance_valid(item.trip_to) or item.trip_to == station: return false
	if _is_bus(train): return _is_bus_stop(item.trip_to) and world._traffic.stops_connected(station, item.trip_to)
	return item.trip_to in train._stations


## Train stations have no `kind`.
func _is_bus_stop(place: Node2D) -> bool:
	return "kind" in place and place.kind in FeatureKinds.BUS_STOPS


## Whether somebody arrives here or waits to ride, so a visit is worth starting.
func _has_trip_business(train: Node2D, station: Node2D) -> bool:
	for carrier in _carriers(train):
		var item = carrier.load_item
		if _is_character(item) and _gets_off(item, train, station): return true
	for child in station.get_children():
		if _trip_ready(child, train, station): return true
	if not _is_manual_bus(train): return false
	return train.seats.any(func(seat): return seat.load_item == null) and not _riders_around(station).is_empty()


## Figures standing at the shelter who may come along for a ride: on the
## platform or a few steps around it, idle and not on the way elsewhere. Whoever
## wishes for another bus stop may come even without a road there; whoever waits
## for a train, or is already where it wanted to be, stays.
func _riders_around(stop: Node2D, visit_id := -1) -> Array:
	return world._cargo.filter(func(item) -> bool:
		if not _is_character(item) or not item.visible or item.is_moving() or item == world._dragged_cargo: return false
		if item.get_parent() != stop and item.get_parent() != world._cargo_layer: return false
		if not item.play_slot.is_empty() or not item.walk_goal.is_empty() or item.helper_visit == visit_id: return false
		if is_instance_valid(item.trip_to) and (item.trip_to == stop or not _is_bus_stop(item.trip_to)): return false
		return stop.near_platform(item.global_position, PLATFORM_MARGIN))


## Lets the passenger of `wagon` step out onto a free place of the platform.
func _alight(visit: Dictionary, wagon: Node2D) -> bool:
	var station: Node2D = visit.station
	var spot = free_spot(station)
	if spot == null: return false
	var item = wagon.load_item
	wagon.load_item = null
	item.arrived = item.trip_to == station or (_is_bus(visit.train) and not is_instance_valid(item.trip_to))
	item.trip_to = null
	if item.has_meta(BOARDED_STOP): item.remove_meta(BOARDED_STOP)
	item.helper_visit = visit.id
	item.place(station, station.to_local(item.global_position), false)
	var from: Vector2 = item.position
	item.walk_to(spot, clampf(from.distance_to(spot) / WALK_SPEED, 0.5, 1.6), func() -> void:
		if is_instance_valid(item): item.hop())
	# The platform already owns the passenger and the walk has a saved
	# destination. A parked manual bus may never trigger a motion save.
	if _is_bus(visit.train) and visit.train.free_drive: world._request_save()
	visit.walkers.append(item)
	return true


## A free place on the platform, or null when it is full.
func free_spot(station: Node2D):
	var taken: Array[Vector2] = []
	for child in station.get_children():
		if "character_kind" in child and child.visible: taken.append(child.saved_position())
	for spot in station.helper_spots():
		if taken.all(func(other: Vector2) -> bool: return other.distance_to(spot) >= 18.0): return spot
	return _free_place(station, taken)


## Every marked place is taken: any free place on the platform will do, so that a
## passenger still gets off where it wants to be.
func _free_place(station: Node2D, taken: Array[Vector2]):
	for spot in station.helper_spots():
		for offset in [Vector2(-22, 0), Vector2(22, 0), Vector2(0, -20), Vector2(0, 20), Vector2(-20, -18), Vector2(20, 18)]:
			var candidate: Vector2 = spot + offset
			if not station.platform_hit_test(station.to_global(candidate)): continue
			if taken.all(func(other: Vector2) -> bool: return other.distance_to(candidate) >= 18.0): return candidate
	return null


## The person or animal standing on the platform closest to an empty wagon, with that wagon.
func _next_boarding(visit: Dictionary) -> Dictionary:
	var station: Node2D = visit.station
	var train: Node2D = visit.train
	var best: Dictionary = {}
	var nearest := INF
	for child in station.get_children():
		if not _is_character(child) or not child.visible or child.is_moving() or child == world._dragged_cargo: continue
		if not child.play_slot.is_empty() or child.helper_visit == visit.id or not station.platform_hit_test(child.global_position): continue
		if not visit.full and not _trip_ready(child, train, station): continue
		for wagon in _carriers(train):
			if wagon == world._drag_parent and world._dragged_cargo != null: continue
			if wagon.load_item != null or wagon in visit.reserved: continue
			var distance: float = child.global_position.distance_to(wagon.global_position)
			if distance < nearest:
				nearest = distance
				best = {"item": child, "wagon": wagon}
	if not best.is_empty() or not _is_manual_bus(train): return best
	# Seats left over after the real trips: anybody standing here may come along.
	for rider in _riders_around(station, visit.id):
		for seat in train.seats:
			if seat == world._drag_parent and world._dragged_cargo != null: continue
			if seat.load_item != null or seat in visit.reserved: continue
			var distance: float = rider.global_position.distance_to(seat.global_position)
			if distance < nearest:
				nearest = distance
				best = {"item": rider, "wagon": seat}
	return best


## Sends the figure walking to the wagon; the train waits until it is aboard.
func _board(visit: Dictionary, item: Node2D, wagon: Node2D) -> void:
	var station: Node2D = visit.station
	var train: Node2D = visit.train
	visit.reserved.append(wagon)
	var boarding: Dictionary = visit.get("boarding", {})
	var manual := _is_manual_bus(train)
	if manual:
		# From beside the shelter: the platform owns the walk from here on, and an
		# interrupted one (or a save) leaves the figure standing on it.
		if item.get_parent() != station: item.place(station, station.to_local(item.global_position), false)
	if _is_bus(train): boarding[item] = station.clamp_to_platform(item.position) if manual else item.position
	item.arrived = false
	var target: Vector2 = station.to_local(wagon.global_position)
	item.walk_to(target, clampf(item.position.distance_to(target) / WALK_SPEED, 0.5, 1.8), func() -> void:
		if not is_instance_valid(item) or not is_instance_valid(station): return
		var home_pos: Vector2 = boarding.get(item, item.position) if manual else item.position
		boarding.erase(item)
		if is_instance_valid(train) and is_instance_valid(wagon) and wagon in _carriers(train) and wagon.load_item == null and item.global_position.distance_to(wagon.global_position) < (MANUAL_BOARD_REACH if manual else BOARD_REACH):
			wagon.load_item = item
			item.place(wagon, Vector2.ZERO)
			if manual and not is_instance_valid(item.trip_to): item.set_meta(BOARDED_STOP, station)
			elif item.has_meta(BOARDED_STOP): item.remove_meta(BOARDED_STOP)
			if _is_bus(train) and train.free_drive: world._request_save()
		else:
			# The train has moved on: the figure stays on the platform.
			item.place(station, home_pos, false))
	visit.walkers.append(item)


func _wagon_with_crate(train: Node2D):
	for wagon in _carriers(train):
		if wagon == world._drag_parent and world._dragged_cargo != null: continue
		var item = wagon.load_item
		if is_instance_valid(item) and "character_kind" in item and item.character_kind.is_empty() and item.visible and not item.is_moving() and item != world._dragged_cargo:
			return wagon
	return null


func _unload_crate(visit: Dictionary, wh: Node2D) -> bool:
	var train: Node2D = visit.train
	var wagon = _wagon_with_crate(train)
	if wagon == null: return false
	var free_slots := _warehouse_free_slots(wh)
	if free_slots.is_empty(): return false
	var crate: Node2D = wagon.load_item
	var spot: Vector2 = free_slots[0]
	var best_dist := INF
	for candidate in free_slots:
		var d: float = wh.to_global(candidate).distance_squared_to(wagon.global_position)
		if d < best_dist:
			best_dist = d
			spot = candidate
	wagon.load_item = null
	visit.unloaded_crates.append(crate)
	var start_local: Vector2 = wh.to_local(crate.global_position)
	crate.place(wh, start_local, false)
	var duration := clampf(start_local.distance_to(spot) / 140.0, 0.55, 1.4)
	crate.slide_to(spot, duration, Callable(), WAGON_HEIGHT_3D, wh.RAMP_HEIGHT_3D)
	visit.walkers.append(crate)
	return true


func _next_crate_boarding(visit: Dictionary, wh: Node2D) -> Dictionary:
	var train: Node2D = visit.train
	var best: Dictionary = {}
	var nearest := INF
	for crate in _warehouse_crates(wh, visit.unloaded_crates):
		for wagon in _carriers(train):
			if wagon == world._drag_parent and world._dragged_cargo != null: continue
			if wagon.load_item != null or wagon in visit.reserved: continue
			var distance: float = crate.global_position.distance_to(wagon.global_position)
			if distance < nearest:
				nearest = distance
				best = {"item": crate, "wagon": wagon}
	return best


func _board_crate(visit: Dictionary, item: Node2D, wagon: Node2D) -> void:
	var wh: Node2D = visit.warehouse
	var train: Node2D = visit.train
	var station: Node2D = visit.station
	visit.reserved.append(wagon)
	visit.seat_for[item] = wagon
	visit.boarding[item] = item.position
	var target: Vector2 = wh.to_local(wagon.global_position)
	var duration := clampf(item.position.distance_to(target) / 140.0, 0.55, 1.4)
	item.slide_to(target, duration, func() -> void:
		if not is_instance_valid(item) or not is_instance_valid(wh): return
		var home_pos = visit.boarding.get(item)
		visit.boarding.erase(item)
		if visit.seat_for.has(item):
			visit.reserved.erase(visit.seat_for[item])
			visit.seat_for.erase(item)
		if item == world._dragged_cargo or item.get_parent() != wh: return
		if is_instance_valid(train) and is_instance_valid(wagon) and train.stopped and train._waiting_station == station and wagon in _carriers(train) and wagon.load_item == null and not (wagon == world._drag_parent and world._dragged_cargo != null) and item.global_position.distance_to(wagon.global_position) < 48.0:
			wagon.load_item = item
			item.place(wagon, Vector2.ZERO, false)
		elif home_pos != null:
			item.place(wh, home_pos, false), wh.RAMP_HEIGHT_3D, WAGON_HEIGHT_3D)
	visit.walkers.append(item)


func _truck_crates(truck: Node2D) -> Array:
	var result: Array = []
	for seat in truck.seats:
		var item = seat.load_item
		if is_instance_valid(item) and "character_kind" in item and item.character_kind.is_empty() and item != world._dragged_cargo:
			result.append(seat)
	return result


func _warehouse_crates(warehouse: Node2D, exclude: Array = []) -> Array:
	var result: Array = []
	for child in warehouse.get_children():
		if "character_kind" in child and child.character_kind.is_empty() and child.visible and not child.is_moving() and child != world._dragged_cargo and child not in exclude and not _is_crate_boarding(child):
			result.append(child)
	return result


func _warehouse_free_slots(warehouse: Node2D) -> Array:
	var taken: Array[Vector2] = []
	for child in warehouse.get_children():
		if "character_kind" in child and child.character_kind.is_empty() and child.visible:
			taken.append(platform_position(child))
	if world._dragged_cargo != null and world._drag_parent == warehouse and world._dragged_cargo.character_kind.is_empty():
		taken.append(world._drag_local_pos)
	for visit in _visits:
		if _visit_owns_parent(visit, warehouse) and visit.has("boarding"):
			for item in visit.boarding:
				if is_instance_valid(item) and item.get_parent() == warehouse:
					taken.append(visit.boarding[item])
	var free: Array = []
	for slot in warehouse.crate_spots():
		if taken.all(func(other: Vector2) -> bool: return other.distance_to(slot) >= 14.0):
			free.append(slot)
	return free


func _step_truck(visit: Dictionary, delta: float) -> bool:
	var truck: Node2D = visit.train
	var warehouse: Node2D = visit.station
	if not is_instance_valid(truck) or not is_instance_valid(warehouse): return false
	if truck not in world._cars or warehouse not in world._features: return false
	# A truck in Free Drive always counts as stopped; there FreeDrive ends the
	# visit as soon as the child drives off.
	if (not truck.free_drive and truck.stopped) or truck.waiting_stop != warehouse: return false
	# Drop any crate the child grabbed or that finished sliding.
	visit.walkers = visit.walkers.filter(func(item) -> bool:
		return is_instance_valid(item) and item != world._dragged_cargo and item.is_moving())
	var moving: bool = not visit.walkers.is_empty()
	if moving != visit.held:
		visit.held = moving
		if moving: truck.hold_for_loading()
		else: truck.release_loading()
	visit.wait -= delta
	if visit.wait > 0.0 or moving: return true
	if visit.action == "load":
		var empty_seat: Node2D = null
		for seat in truck.seats:
			if seat == world._drag_parent and world._dragged_cargo != null: continue
			if seat.load_item == null and seat not in visit.reserved:
				empty_seat = seat
				break
		if empty_seat == null: return false
		var crates := _warehouse_crates(warehouse)
		if crates.is_empty(): return false
		crates.sort_custom(func(a: Node2D, b: Node2D) -> bool:
			return a.global_position.distance_squared_to(empty_seat.global_position) < b.global_position.distance_squared_to(empty_seat.global_position))
		var item: Node2D = crates[0]
		visit.reserved.append(empty_seat)
		if visit.has("seat_for"): visit.seat_for[item] = empty_seat
		var boarding: Dictionary = visit.get("boarding", {})
		boarding[item] = item.position
		var target: Vector2 = warehouse.to_local(empty_seat.global_position)
		item.slide_to(target, CRATE_SLIDE_TIME, func() -> void:
			if not is_instance_valid(item) or not is_instance_valid(warehouse): return
			var home_pos = boarding.get(item)
			boarding.erase(item)
			if visit.has("seat_for") and visit.seat_for.has(item):
				visit.reserved.erase(visit.seat_for[item])
				visit.seat_for.erase(item)
			if item == world._dragged_cargo or item.get_parent() != warehouse: return
			if is_instance_valid(truck) and is_instance_valid(empty_seat) and (truck.free_drive or not truck.stopped) and truck.waiting_stop == warehouse and empty_seat.load_item == null and not (empty_seat == world._drag_parent and world._dragged_cargo != null) and item.global_position.distance_to(empty_seat.global_position) < (MANUAL_BED_REACH if truck.free_drive else BED_REACH):
				empty_seat.load_item = item
				item.place(empty_seat, Vector2.ZERO, false)
				if truck.free_drive: world._request_save()
			elif home_pos != null:
				item.place(warehouse, home_pos, false), warehouse.RAMP_HEIGHT_3D, TRUCK_BED_HEIGHT_3D)
		visit.walkers.append(item)
		visit.wait = STEP_GAP
		return true
	# Unload crates from truck bed onto free ramp slots.
	var loaded := _truck_crates(truck)
	var free_slots := _warehouse_free_slots(warehouse)
	if loaded.is_empty() or free_slots.is_empty(): return false
	var seat: Node2D = loaded[0]
	if seat == world._drag_parent and world._dragged_cargo != null: return true
	var crate: Node2D = seat.load_item
	var spot: Vector2 = free_slots[0]
	seat.load_item = null
	var start_local: Vector2 = warehouse.to_local(crate.global_position)
	crate.place(warehouse, start_local, false)
	var landed := Callable()
	if truck.free_drive:
		var unloading: Dictionary = visit.unloading
		unloading[crate] = seat
		landed = func() -> void:
			unloading.erase(crate)
			world._request_save()
	crate.slide_to(spot, CRATE_SLIDE_TIME, landed, TRUCK_BED_HEIGHT_3D, warehouse.RAMP_HEIGHT_3D)
	visit.walkers.append(crate)
	visit.wait = STEP_GAP
	return true
