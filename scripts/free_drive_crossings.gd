extends RefCounted
## Level crossings as the Free Drive car meets them: an opening in the rail
## corridor, a soft gate across the road while the crossing is closed, and a
## calm way off the rails when it closes around the car. Open or closed is what
## AI traffic reads (`RoadTraffic.crossing_blocked`).

const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const Obstacles := preload("res://scripts/free_drive_obstacles.gd")
const Track := preload("res://scripts/track.gd")

## Only crossings this close to the car are asked whether they are closed.
const WATCH := 220.0
const REFRESH := 0.1
const ESCAPE_SPEED := 70.0
const ESCAPE_TURN := 1.6
## Overlap with a closed gate zone that counts as standing inside it.
const INSIDE := 0.5
const GATE_HEIGHT := Vector2(-0.1, 0.5)


class Crossing extends RefCounted:
	## {feature, track, track_offset}, as `RoadTraffic` expects.
	var record: Dictionary
	var center := Vector2.ZERO
	var rail := Vector2.RIGHT
	var axes := PackedVector2Array()
	var zones: Array = []
	var closed := false


var crossings: Array[Crossing] = []
## Gate zones closed right now, for the obstacle queries.
var gates: Array = []
## The zone the car is being led out of, and towards which side of the rails.
var escaping: Obstacles.Shape
var _escape_crossing: Crossing
var _escape_axis := Vector2.DOWN
var _escape_side := 1.0
var _clock := 0.0


func clear() -> void:
	crossings.clear()
	gates.clear()
	escaping = null
	_escape_crossing = null
	_clock = 0.0


## Road level crossings, and hand-placed ones standing on their own road stub.
## Returns centre/axis pairs: where the rail corridor has to stay open.
func rebuild(world: Node) -> PackedVector2Array:
	clear()
	var openings := PackedVector2Array()
	if world == null or world.get("_roads") == null: return openings
	var records: Array = []
	for entry: Dictionary in world._roads.rail_crossings: records.append(entry)
	for feature in world._features:
		if is_instance_valid(feature) and feature.kind == "crossing" and not feature.road_connected \
				and not feature.crossing_suppressed and is_instance_valid(feature.attached_track):
			records.append({"feature": feature, "track": feature.attached_track, "track_offset": feature.dock_offset})
	for record: Dictionary in records:
		var feature: Node2D = record.feature
		if not is_instance_valid(feature) or not feature.is_visible_in_tree(): continue
		var crossing := Crossing.new()
		crossing.record = record
		crossing.center = feature.global_transform * feature.road_origin
		crossing.rail = feature.global_transform.x.normalized()
		var directions: Array = feature.road_directions if not feature.road_directions.is_empty() else [feature.road_direction]
		for local: Vector2 in directions:
			var axis := local.rotated(feature.global_rotation).normalized()
			var along := axis * CrossingGeometry.approach(local)
			var across := crossing.rail * CrossingGeometry.WIDTH * 0.5 / CrossingGeometry.sine(local)
			var c := crossing.center
			crossing.axes.append(axis)
			crossing.zones.append(Obstacles.polygon_shape(PackedVector2Array([c - along - across,
				c + along - across, c + along + across, c - along + across]), GATE_HEIGHT))
			openings.append(crossing.center)
			openings.append(axis)
		crossings.append(crossing)
	return openings


func update(delta: float, car_position: Vector2, traffic) -> void:
	_clock -= delta
	if _clock > 0.0 or traffic == null: return
	_clock = REFRESH
	var changed := false
	for crossing in crossings:
		var closed: bool = is_instance_valid(crossing.record.feature) and is_instance_valid(crossing.record.track) \
			and crossing.center.distance_squared_to(car_position) < WATCH * WATCH \
			and traffic.crossing_blocked(crossing.record)
		if closed != crossing.closed:
			crossing.closed = closed
			changed = true
	if changed: _collect()


func _collect() -> void:
	gates.clear()
	for crossing in crossings:
		if not crossing.closed: continue
		for zone: Obstacles.Shape in crossing.zones:
			if zone != escaping: gates.append(zone)


## Chooses the way off when a gate has closed around the car. The car keeps to
## its own side while it has not reached the rails, otherwise carries on the
## way it is heading.
func begin_escape(position: Vector2, angle: float, speed: float) -> bool:
	if escaping != null:
		if _escape_crossing.closed and Obstacles.depth_in(escaping, position, angle) > 0.0: return true
		escaping = null
		_escape_crossing = null
		_collect()
	for crossing in crossings:
		if not crossing.closed: continue
		for i in crossing.zones.size():
			var zone: Obstacles.Shape = crossing.zones[i]
			if Obstacles.depth_in(zone, position, angle) <= INSIDE: continue
			escaping = zone
			_escape_crossing = crossing
			_escape_axis = crossing.axes[i]
			var normal := crossing.rail.orthogonal()
			var side := (position - crossing.center).dot(normal)
			if absf(side) < Track.BED_HALF + Obstacles.BODY_RADIUS:
				var heading := Vector2.from_angle(angle) * (-1.0 if speed < -0.5 else 1.0)
				side = heading.dot(normal)
			_escape_side = 1.0 if side >= 0.0 else -1.0
			_collect()
			return true
	return false


## The other way off, when something stands in the first one.
func turn_back() -> void:
	_escape_side = -_escape_side


## Direction along the road that leads off the rails.
func escape_direction() -> Vector2:
	var normal := _escape_crossing.rail.orthogonal()
	return _escape_axis if _escape_axis.dot(normal) * _escape_side >= 0.0 else -_escape_axis


## The velocity of the guided way off: along the road, easing to its middle.
func escape_velocity(position: Vector2) -> Vector2:
	var offset := position - _escape_crossing.center
	var error := offset - _escape_axis * offset.dot(_escape_axis)
	var correction := Vector2.ZERO
	if error.length() > 14.0: correction = -(error - error.limit_length(14.0)) * 3.0
	return escape_direction() * ESCAPE_SPEED + correction.limit_length(30.0)
