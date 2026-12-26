extends RefCounted
## The automatic blinkers of Free Drive: where a careful driver would signal, and
## nowhere else. `FreeDrive` calls `update` once per step and shows the answer. Only
## rolling forward on a road counts, and just following it, however bent, is no
## manoeuvre: what the bend itself needs is taken off the steering first.
const RoadArt := preload("res://scripts/road_art.gd")
const RoadCar := preload("res://scripts/road_car.gd")

## The nearby junctions and buildings are looked up this often, and at once on a
## changed road network or a rebuilt obstacle grid.
const LOOK_SECONDS := 0.25
const LOOK_AHEAD := 40.0
## A turn at a junction: how near it is, and how far the front wheels turn (rad).
const JUNCTION_REACH := 95.0
const STEER_ON := 0.28
const STEER_OFF := 0.20
## The junction may start a signal until the vehicle is this far past its middle ...
const JUNCTION_PAST := 15.0
## ... and this near, any hard steering is a turn. Farther away it may be a bend.
const JUNCTION_CORE := 45.0
## A corner may be cut this far beside the road.
const CORNER_CUT := 12.0
const ARM_FROM := deg_to_rad(20.0)
const ARM_TO := deg_to_rad(130.0)
## Turning in to a car park, a fuel station or a depot.
const PLACES := ["parking", "fuel", "depot"]
const PLACE_REACH := 110.0
const PLACE_PAST := 50.0
const PLACE_ON := 0.16
const PLACE_OFF := 0.10
## Rolling up to a stop or a ramp, along its road, until this far past the bay.
const BAY_PAST := 10.0
const BAY_ANGLE := deg_to_rad(50.0)
const BAY_LATERAL := 60.0
## Pulling over: slowly, outwards over the middle of the lane.
const CURB_SPEED := 55.0
const CURB_EASING := 0.15
const CURB_LATERAL := 10.0
const CURB_ANGLE := deg_to_rad(4.0)
const CURB_ANGLE_OFF := deg_to_rad(1.0)
const CURB_ANGLE_MOST := deg_to_rad(60.0)
const CURB_STEER := 0.05
## Steering beyond the bend of the road, as a share of full steering.
const BEYOND_BEND := 0.12
## Where the bend is measured: 25 units of road ending this far ahead.
const BEND_LOOKS := [-25.0, 5.0, 35.0]
## A finished manoeuvre blinks on this long, so that nothing flickers.
const HOLD_SECONDS := 0.35

var side := 0
var _cause: StringName = &""
var _hold := 0.0
var _look := 0.0
var _serial := -1
## [position, directions of its roads] and positions, near the vehicle.
var _junctions: Array = []
var _places := PackedVector2Array()
## The bay the vehicle has already stopped at: leaving it is no arrival.
var _served: Node2D
## The road under the vehicle: heading to its direction (positive to the right),
## offset from its middle (positive on the right), and where along it.
var _road := -1
var _road_offset := 0.0
var _road_direction := 1
var _road_angle := 0.0
var _road_lateral := 0.0


func reset() -> void:
	_quiet()
	_served = null
	forget_places()


## The roads or buildings have changed.
func forget_places() -> void:
	_look = 0.0
	_junctions.clear()
	_places.clear()


func update(drive, delta: float) -> int:
	_look -= delta
	if not is_instance_valid(_served) or _served != drive.active_bay_feature: _served = null
	if drive.drive_speed <= drive.STOPPED_EPSILON:
		if drive.active_bay_ready: _served = drive.active_bay_feature
		_quiet()
		return side
	if not drive.on_road():
		if not _cuts_corner(drive): _quiet()
		return side
	var wish := _wish(drive)
	if wish != 0:
		side = wish
		_hold = HOLD_SECONDS
	elif side != 0:
		_hold -= delta
		if _hold <= 0.0: _quiet()
	return side


func _quiet() -> void:
	side = 0
	_cause = &""
	_hold = 0.0


func _wish(drive) -> int:
	if drive.assist_enabled and drive.assist.turn_side != 0:
		_cause = &"junction"
		return drive.assist.turn_side
	var turn: float = drive.car.steer_visual
	var way := 1 if turn > 0.0 else -1
	var steered := absf(turn)
	_road = -1
	if steered >= CURB_STEER or _cause == &"curb": _find_road(drive)
	if steered >= PLACE_OFF: _look_around(drive)
	if _at_junction(drive, way, steered):
		_cause = &"junction"
		return way
	var bay := _bay_side(drive)
	if bay != 0:
		_cause = &"bay"
		return bay
	if _at_place(drive, way, steered):
		_cause = &"place"
		return way
	var curb := _curb_side(drive, way, steered)
	if curb != 0: _cause = &"curb"
	return curb


## Turning at a junction, a wheel's breadth of grass on the inside of the corner
## does not break off a signal that began on the road.
func _cuts_corner(drive) -> bool:
	if _cause != &"junction" or drive.car.steer_visual * side < STEER_OFF: return false
	return drive.world._roads.network.near(drive.car.position, RoadArt.WIDTH * 0.5 + CORNER_CUT)


func _look_around(drive) -> void:
	var network = drive.world._roads.network
	if _look > 0.0 and _serial == network.serial: return
	forget_places()
	_look = LOOK_SECONDS
	_serial = network.serial
	var at: Vector2 = drive.car.position
	for node in network.nodes:
		if node.ports.size() < 3 or at.distance_to(node.position) > JUNCTION_REACH + LOOK_AHEAD: continue
		var arms := PackedVector2Array()
		for port in node.ports:
			var edge: Dictionary = network.edges[port.edge]
			var start: float = edge.start if port.direction > 0 else edge.end
			if arms.is_empty() and not drive.assist._same_level(drive, edge.road, start): break
			arms.append(node.position.direction_to(network.curves[edge.road].sample_baked(start + minf(48.0, edge.length * 0.5) * port.direction)))
		if not arms.is_empty(): _junctions.append([node.position, arms])
	for feature in drive.world._features:
		if feature.kind in PLACES and at.distance_to(feature.position) <= PLACE_REACH + LOOK_AHEAD: _places.append(feature.position)


## Steering hard at a junction that has a road on that side.
func _at_junction(drive, way: int, steered: float) -> bool:
	var kept := _cause == &"junction" and side == way
	if steered < (STEER_OFF if kept else STEER_ON): return false
	var car: Node2D = drive.car
	for junction in _junctions:
		var at: Vector2 = (junction[0] - car.position).rotated(-car.rotation)
		var distance := at.length()
		if distance > JUNCTION_REACH: continue
		if kept: return true
		if at.x < -JUNCTION_PAST or (distance > JUNCTION_CORE and _beyond_bend(drive, way) < BEYOND_BEND): continue
		for arm in junction[1]:
			var angle: float = angle_difference(car.rotation, arm.angle()) * way
			if angle >= ARM_FROM and angle <= ARM_TO: return true
	return false


## The side on which the stop or the ramp ahead stands beside this road. A terminal
## lies beyond the end of its road and has no such side.
func _bay_side(drive) -> int:
	var feature: Node2D = drive.active_bay_feature
	if not is_instance_valid(feature) or feature == _served or feature.kind == "bus_terminal": return 0
	var bay: Transform2D = drive.bay_pose(feature)
	var car: Node2D = drive.car
	var at := (bay.origin - car.position).rotated(-car.rotation)
	if at.x <= -BAY_PAST or absf(at.y) > BAY_LATERAL: return 0
	var turned := absf(angle_difference(bay.get_rotation(), car.rotation))
	if minf(turned, PI - turned) > BAY_ANGLE: return 0
	var right := (feature.position - bay.origin).dot(bay.y) > 0.0
	return 1 if right == (turned < PI * 0.5) else -1


func _at_place(drive, way: int, steered: float) -> bool:
	var kept := _cause == &"place" and side == way
	if steered < (PLACE_OFF if kept else PLACE_ON): return false
	if not kept and _beyond_bend(drive, way) < BEYOND_BEND: return false
	var car: Node2D = drive.car
	for place in _places:
		var at := (place - car.position).rotated(-car.rotation)
		if at.length() <= PLACE_REACH and at.x > -PLACE_PAST and at.y * way > 0.0: return true
	return false


## Slowly leaving the lane for the edge of the road, until the vehicle stands.
func _curb_side(drive, way: int, steered: float) -> int:
	if _road < 0 or drive.support != null or drive.accel_feel > CURB_EASING: return 0
	var easing: bool = drive.brake_held or drive.accel_feel < -CURB_EASING
	if not easing and drive.drive_speed >= CURB_SPEED: return 0
	if _cause == &"curb" and _road_lateral * side >= CURB_LATERAL:
		var out := _road_angle * side
		if out > CURB_ANGLE_OFF or (easing and out > -CURB_ANGLE_OFF): return side
	if steered < CURB_STEER or _road_lateral * way < CURB_LATERAL: return 0
	if _road_angle * way < CURB_ANGLE or _road_angle * way > CURB_ANGLE_MOST: return 0
	return way if _beyond_bend(drive, way) >= BEYOND_BEND else 0


## The nearest road under the vehicle, in the direction it drives.
func _find_road(drive) -> void:
	var network = drive.world._roads.network
	var at: Vector2 = drive.car.position
	var bucket = network.buckets.get(Vector2i((at / network.CELL).floor()))
	if bucket == null: return
	var nearest := RoadArt.WIDTH
	var found: Dictionary = {}
	var middle := Vector2.ZERO
	for id in bucket:
		var segment: Dictionary = network.segments[id]
		var closest := Geometry2D.get_closest_point_to_segment(at, segment.a, segment.b)
		var distance := at.distance_to(closest)
		if distance >= nearest: continue
		nearest = distance
		found = segment
		middle = closest
	if found.is_empty(): return
	_road = found.road
	_road_offset = found.start + found.a.distance_to(middle)
	var along: Vector2 = network.curves[_road].sample_baked_with_rotation(_road_offset).x
	_road_direction = 1 if along.dot(Vector2.from_angle(drive.car.rotation)) >= 0.0 else -1
	along *= _road_direction
	_road_angle = angle_difference(along.angle(), drive.car.rotation)
	_road_lateral = along.cross(at - middle)


## How much more the vehicle steers to `way` than its road bends, here or just
## ahead: a driver turns in a little before a bend and out a little after it.
func _beyond_bend(drive, way: int) -> float:
	if _road < 0: return INF
	var curve: Curve2D = drive.world._roads.network.curves[_road]
	var steer: float = drive.car.steer_visual / RoadCar.MAX_STEER_VISUAL
	var result := INF
	for reach in BEND_LOOKS:
		var from := clampf(_road_offset + (reach - 25.0) * _road_direction, 0.0, curve.get_baked_length())
		var to := clampf(_road_offset + reach * _road_direction, 0.0, curve.get_baked_length())
		if absf(to - from) < 5.0: continue
		var bend := angle_difference(curve.sample_baked_with_rotation(from).get_rotation(), curve.sample_baked_with_rotation(to).get_rotation())
		result = minf(result, (steer - bend / absf(to - from) * drive.turn_radius()) * way)
	return result if is_finite(result) else steer * way
