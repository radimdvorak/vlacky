extends Node
## Cars on the road now and then turn into a parking lot beside it, stay a while and
## back out again. A car also now and then turns into a filling station, stops at a pump and
## drives on in the same direction. Nothing is asked of the child: a car that is carried by hand
## (or a lot that is removed) simply drops out of this.
const CHECK_EVERY := 0.4
## Chance, per check while a car passes the mouth of a lot, that it turns in.
const PARK_CHANCE := 0.2
const STAY_MIN := 10.0
const STAY_MAX := 28.0
const SPEED := 38.0
## Distance before the mouth of the lot within which a car may decide to turn in.
const APPROACH_NEAR := 8.0
const APPROACH_FAR := 55.0
## Room that must be free behind a car that turns in and around a car that pulls out.
const ROOM_BEHIND := 90.0
const ROOM_AHEAD := 40.0
## A car backing out that sees traffic coming drives back onto its stall and tries again soon.
const RETRY_MIN := 2.0
const RETRY_MAX := 4.0
## A filling station: the car turns in from further away (the bay is longer to reach), the
## stop at the pump is shorter than parking, and it is chosen less often.
const FUEL_CHANCE := 0.1
const FUEL_STAY_MIN := 6.0
const FUEL_STAY_MAX := 12.0
const FUEL_NEAR := 85.0
const FUEL_FAR := 125.0
var world
var _clock := 0.0
var _drives: Array = []  # {car, curve, length, at (distance along), forward (true: in), lot, slot, entry; leave/exit for a car driving on from a pump}
var _stays: Dictionary = {}  # car -> seconds left


func _process(delta: float) -> void:
	if world.simulation_paused: return
	_move(delta)
	_clock += delta
	if _clock < CHECK_EVERY: return
	var elapsed := _clock
	_clock = 0.0
	if world._active_index != -1 or world._dragged_car != null: return
	_tidy()
	_leave(elapsed)
	_turn_in()


## After a world or a history state was put back: cars that parked by themselves sit on
## their stalls again and leave after a while.
func adopt() -> void:
	_drives.clear()
	_stays.clear()
	for car in world._cars:
		if not car.auto_parked or car.parked_lot == null: continue
		var pose: Dictionary = car.parked_lot.stall_pose(car.parked_slot)
		car.position = pose.position
		car.rotation = pose.rotation
		car.stopped = true
		car.refresh_visual()
		_stays[car] = _stay_of(car.parked_lot)


func _on_hand(car) -> bool:
	return car == world._dragged_car or car == world._pressed_car


## Drops a taken-over car from every parking plan at once (Free Drive):
## neither `_move` nor `_leave` may write its pose or bind it back afterwards.
## The stall itself frees when the caller clears `parked_lot`/`parked_slot`.
func detach_car(car) -> void:
	if car == null: return
	for drive in _drives.duplicate():
		if drive.car == car: _drives.erase(drive)
	_stays.erase(car)


## Forgets cars that were taken away, and frees cars whose lot disappeared.
func _tidy() -> void:
	for drive in _drives.duplicate():
		if _lost(drive.car) or _on_hand(drive.car) or not _lot_ok(drive.lot):
			_drives.erase(drive)
			if is_instance_valid(drive.car) and not _on_hand(drive.car): _orphan(drive.car)
	for car in _stays.keys():
		if _lost(car) or _on_hand(car) or car.parked_lot == null:
			_stays.erase(car)
		elif not _lot_ok(car.parked_lot):
			_stays.erase(car)
			_orphan(car)


func _lost(car) -> bool:
	return not is_instance_valid(car) or car not in world._cars


func _lot_ok(lot) -> bool:
	return is_instance_valid(lot) and lot in world._features


## A car whose lot is gone goes back onto the nearest road, or leaves the world.
func _orphan(car) -> void:
	car.parked_lot = null
	car.parked_slot = -1
	car.auto_parked = false
	var at: Dictionary = world._traffic.place(car.position, 160.0, car)
	if at.is_empty():
		world._cars.erase(car)
		world._traffic.forget_car(car)
		car.queue_free()
		return
	_join(car, at)


func _move(delta: float) -> void:
	for drive in _drives.duplicate():
		var car = drive.car
		if _lost(car) or _on_hand(car): continue
		# The lane was free when the car started backing out, but a vehicle may have come
		# since. Pulling out in front of it would leave both too close to drive on.
		if not drive.forward and not drive.get("leave", false) and (not _lane_free(drive.entry.road, drive.entry.direction, drive.entry.offset, ROOM_BEHIND, ROOM_AHEAD, car) or not _entry_clear(car, drive.entry)):
			drive.forward = true
			drive["retry"] = true
		drive.at += SPEED * delta * (1.0 if drive.forward else -1.0)
		var done: bool = drive.at >= drive.length if drive.forward else drive.at <= 0.0
		var at: Transform2D = drive.curve.sample_baked_with_rotation(clampf(drive.at, 0.0, drive.length))
		car.position = at.origin
		car.rotation = at.get_rotation()
		for seat in car.seats: seat.rotation = -car.rotation
		if not done: continue
		_drives.erase(drive)
		if drive.get("leave", false):
			# Driving on from a pump: back on the lane ahead of the station.
			car.parked_lot = null
			car.parked_slot = -1
			car.auto_parked = false
			_join(car, drive.exit)
			drive.lot.refresh()
		elif drive.forward:
			var pose: Dictionary = drive.lot.stall_pose(drive.slot)
			car.position = pose.position
			car.rotation = pose.rotation
			_stays[car] = randf_range(RETRY_MIN, RETRY_MAX) if drive.get("retry", false) else _stay_of(drive.lot)
			drive.lot.refresh()
		else:
			car.parked_lot = null
			car.parked_slot = -1
			car.auto_parked = false
			_join(car, drive.entry)
		car.refresh_visual()


## Back on the road at the mouth of the lot, driving on.
func _join(car, at: Dictionary) -> void:
	car.road = at.road
	car.offset = at.offset
	car.direction = at.direction
	world._traffic.bind_car(car)
	car.pose()
	car.stopped = false
	car.speed = 20.0
	car.refresh_visual()


## Where a lot opens onto its road: the lane next to it ({} when no road passes).
func entry_of(lot) -> Dictionary:
	return world._traffic.nearest(lot.position, 150.0)


func _curve(from: Vector2, heading: float, lot, slot: int) -> Curve2D:
	var pose: Dictionary = lot.stall_pose(slot)
	var span: float = from.distance_to(pose.position)
	var curve := Curve2D.new()
	curve.bake_interval = 3.0
	curve.add_point(from, Vector2.ZERO, Vector2.from_angle(heading) * span * 0.45)
	curve.add_point(pose.position, -Vector2.from_angle(pose.rotation) * span * 0.45, Vector2.ZERO)
	return curve


func _free_stall(lot) -> int:
	if lot.kind == "fuel":
		# The far bay first; the near one only while the car in the far bay stands there
		# (it could not drive out past a car in front of it otherwise).
		if lot.car_in(1) != null: return -1
		return 0 if lot.car_in(0) == null else 1
	for slot in lot.STALL_COUNT:
		if lot.car_in(slot) != null: continue
		if _drives.any(func(drive) -> bool: return drive.lot == lot and drive.slot == slot): continue
		return slot
	return -1


## Whether the lane around `offset` is free of other cars: `behind` units back, `ahead` forward.
func _lane_free(road: int, direction: int, offset: float, behind: float, ahead: float, ignored) -> bool:
	for other in world._cars:
		if other == ignored or other.road != road or other.direction != direction: continue
		var along: float = (other.offset - offset) * direction
		if along > -behind and along < ahead: return false
	return true


func _entry_clear(car, entry: Dictionary) -> bool:
	return world._traffic.clear_cars(car, entry.position, entry.rotation, world._traffic.TURN_GAP, entry.position, entry.rotation, false)


func _stay_of(lot) -> float:
	return randf_range(FUEL_STAY_MIN, FUEL_STAY_MAX) if lot != null and lot.kind == "fuel" else randf_range(STAY_MIN, STAY_MAX)


func _turn_in() -> void:
	for lot in world._features:
		if lot.kind not in ["parking", "fuel"] or lot == world._feature_original: continue
		var fuel: bool = lot.kind == "fuel"
		var near := FUEL_NEAR if fuel else APPROACH_NEAR
		var far := FUEL_FAR if fuel else APPROACH_FAR
		var chance := FUEL_CHANCE if fuel else PARK_CHANCE
		var entry := entry_of(lot)
		if entry.is_empty(): continue
		var slot := _free_stall(lot)
		if slot < 0: continue
		for car in world._cars:
			if car.kind != "car" or car.road != entry.road or car.direction != entry.direction: continue
			if car.stopped or car.speed < 5.0 or not car.turn.is_empty() or car.edge < 0 or car.pass_phase != 0 or car in _stays or _on_hand(car) or car.parked_lot != null: continue
			var ahead: float = (entry.offset - car.offset) * car.direction
			if ahead < near or ahead > far: continue
			if world._traffic.on_crossing(car) or randf() > chance: continue
			if not _lane_free(car.road, car.direction, car.offset, ROOM_BEHIND, 0.0, car): continue
			_start_in(car, lot, slot)
			break


func _start_in(car, lot, slot: int) -> void:
	var curve := _curve(car.position, car.rotation, lot, slot)
	car.road = -1
	world._traffic.forget_car(car)
	car.stopped = true
	car.speed = 0.0
	car.edge = -1
	car.auto_parked = true
	car.parked_lot = lot
	car.parked_slot = slot
	_drives.append({"car": car, "curve": curve, "length": curve.get_baked_length(), "at": 0.0, "forward": true, "lot": lot, "slot": slot, "entry": {}})
	car.refresh_visual()


func _leave(elapsed: float) -> void:
	for car in _stays.keys():
		_stays[car] -= elapsed
		if _stays[car] > 0.0: continue
		var lot = car.parked_lot
		if lot.kind == "fuel":
			if world._car_wash.washing(car): continue
			_leave_fuel(car, lot)
			continue
		var entry := entry_of(lot)
		if entry.is_empty():
			_stays.erase(car)
			_orphan(car)
			continue
		if not _lane_free(entry.road, entry.direction, entry.offset, ROOM_BEHIND, ROOM_AHEAD, car) or not _entry_clear(car, entry): continue
		var clear: Dictionary = world._traffic.place(entry.position, 8.0, car)
		if clear.is_empty(): continue
		_stays.erase(car)
		var curve := _curve(entry.position, entry.rotation, lot, car.parked_slot)
		_drives.append({"car": car, "curve": curve, "length": curve.get_baked_length(), "at": curve.get_baked_length(), "forward": false, "lot": lot, "slot": car.parked_slot, "entry": entry})


## A car at a pump drives on along the lane in front: through the exit point ahead of the bay.
func _leave_fuel(car, lot) -> void:
	var exit: Dictionary = world._traffic.nearest(lot.exit_point(), 60.0)
	if exit.is_empty():
		_stays.erase(car)
		_orphan(car)
		return
	# The car in the near bay waits for the one in the far bay (it stands in its way).
	if car.parked_slot == 1 and lot.car_in(0, car) != null: return
	if not _lane_free(exit.road, exit.direction, exit.offset, ROOM_BEHIND, ROOM_AHEAD, car): return
	if world._traffic.place(exit.position, 8.0, car).is_empty(): return
	_stays.erase(car)
	var pose: Dictionary = lot.stall_pose(car.parked_slot)
	var span: float = pose.position.distance_to(exit.position)
	var curve := Curve2D.new()
	curve.bake_interval = 3.0
	curve.add_point(pose.position, Vector2.ZERO, Vector2.from_angle(pose.rotation) * span * 0.45)
	curve.add_point(exit.position, -Vector2.from_angle(exit.rotation) * span * 0.45, Vector2.ZERO)
	_drives.append({"car": car, "curve": curve, "length": curve.get_baked_length(), "at": 0.0, "forward": true, "leave": true, "lot": lot, "slot": car.parked_slot, "entry": {}, "exit": exit})
	lot.refresh()
