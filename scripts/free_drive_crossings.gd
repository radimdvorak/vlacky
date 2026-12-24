extends RefCounted
## Level crossings as the Free Drive car meets them: an opening in the rail
## corridor, a soft gate across the road while the crossing is closed, and a
## calm way off the rails when it closes around the car. Open or closed is what
## AI traffic reads (`RoadTraffic.crossing_blocked`).

const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const Obstacles := preload("res://scripts/free_drive_obstacles.gd")
const Track := preload("res://scripts/track.gd")
const RoadArt := preload("res://scripts/road_art.gd")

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
	var branches: Array[Dictionary] = []
	## Only a car this close to the centre is asked for: from further it cannot
	## reach a gate zone before the next look.
	var watch := 0.0
	## How far along its track the road takes it up, either side of the crossing
	## point.
	var cut := 0.0
	## The same for crossings close together along one track whose gate zones
	## overlap: to a car caught there they are one crossing.
	var place := 0


## One gap in the rail corridor, for one track only.
class Opening extends RefCounted:
	var track: Node2D
	## Where along that track the road meets it.
	var offset := 0.0
	## Of the angle between road and rails.
	var sine := 1.0
	var center := Vector2.ZERO
	## Across the road.
	var side := Vector2.RIGHT


var crossings: Array[Crossing] = []
## Gate zones closed right now, for the obstacle queries.
var gates: Array = []
var bus := false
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


## Forgets which gates are closed, so the next update reads them afresh. A
## session that ends or starts keeps nothing live.
func reset() -> void:
	for crossing in crossings: crossing.closed = false
	gates.clear()
	escaping = null
	_escape_crossing = null
	_clock = 0.0


## Road level crossings, and hand-placed ones standing on their own road stub.
## Returns where the rail corridor has to stay open. `travel` is the furthest
## the car gets between two looks at the gates.
func rebuild(world: Node, travel: float) -> Array[Opening]:
	clear()
	var openings: Array[Opening] = []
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
			crossing.cut = maxf(crossing.cut, (RoadArt.WIDTH * 0.5 + Track.BED_HALF) / CrossingGeometry.sine(local))
			crossing.zones.append(Obstacles.polygon_shape(PackedVector2Array([c - along - across,
				c + along - across, c + along + across, c - along + across]), GATE_HEIGHT))
			if not is_instance_valid(record.track): continue
			var opening := Opening.new()
			opening.track = record.track
			opening.offset = float(record.track_offset)
			opening.sine = CrossingGeometry.sine(local)
			opening.center = crossing.center
			opening.side = axis.orthogonal()
			openings.append(opening)
			_branch_openings(world, crossing, opening, openings)
		crossing.watch = _extent(crossing) + travel
		crossings.append(crossing)
	_group_places()
	return openings


## A switch can start a branch inside the road without that branch itself
## intersecting its centreline. Follow only a real shared port on this pass.
static func _branch_openings(world: Node, crossing: Crossing, source: Opening, openings: Array[Opening]) -> void:
	for junction in world._switches:
		if not junction.active: continue
		var point: Vector2 = junction.global_position
		if absf((point - source.center).dot(source.side)) > RoadArt.WIDTH * 0.5: continue
		var connected := false
		for port in junction.ports:
			if port.track != source.track: continue
			var gap := absf(port.offset - source.offset)
			if source.track.closed: gap = minf(gap, source.track.length() - gap)
			if gap <= RoadArt.WIDTH * 0.5 / source.sine + 1.0: connected = true
		if not connected: continue
		for port in junction.ports:
			if port.track == source.track or not is_instance_valid(port.track) or port.track.closed: continue
			if minf(port.offset, port.track.length() - port.offset) > 0.1: continue
			var branch := Opening.new()
			branch.track = port.track
			branch.offset = port.offset
			branch.center = source.center
			branch.side = source.side
			branch.sine = source.sine
			openings.append(branch)
			crossing.branches.append({"feature": crossing.record.feature, "track": port.track,
				"track_offset": clampf(port.offset + port.direction, 0.0, port.track.length())})


## How far from the centre the car's position can be while its body touches a zone.
static func _extent(crossing: Crossing) -> float:
	var extent := 0.0
	for zone: Obstacles.Shape in crossing.zones:
		for point in zone.polygon: extent = maxf(extent, point.distance_to(crossing.center))
	return extent + Obstacles.BUS_HALF_SPINE + Obstacles.BUS_RADIUS + Obstacles.SKIN


func _group_places() -> void:
	for i in crossings.size(): crossings[i].place = i
	for i in crossings.size():
		for j in i:
			if crossings[i].place == crossings[j].place or not _one_place(crossings[i], crossings[j]): continue
			var joined := crossings[i].place
			for crossing in crossings:
				if crossing.place == joined: crossing.place = crossings[j].place


## Even the cuts along the track can overlap at a tight hairpin. Compare
## directed rail tangents so a gentle bend counts but opposing legs do not.
static func _one_place(a: Crossing, b: Crossing) -> bool:
	var track = a.record.track
	if not is_instance_valid(track) or track != b.record.track: return false
	if a.rail.dot(b.rail) <= 0.0: return false
	var apart := absf(float(a.record.track_offset) - float(b.record.track_offset))
	if track.closed: apart = minf(apart, track.length() - apart)
	if apart > a.cut + b.cut: return false
	for first: Obstacles.Shape in a.zones:
		for second: Obstacles.Shape in b.zones:
			if first.bounds.intersects(second.bounds) \
					and not Geometry2D.intersect_polygons(first.polygon, second.polygon).is_empty(): return true
	return false


func update(delta: float, car_position: Vector2, traffic) -> void:
	_clock -= delta
	if _clock > 0.0 or traffic == null: return
	_clock = REFRESH
	var changed := false
	for crossing in crossings:
		var closed: bool = is_instance_valid(crossing.record.feature) and is_instance_valid(crossing.record.track) \
			and crossing.center.distance_squared_to(car_position) < crossing.watch * crossing.watch \
			and _blocked(crossing, traffic)
		if closed != crossing.closed:
			crossing.closed = closed
			changed = true
	if changed: _collect()


static func _blocked(crossing: Crossing, traffic) -> bool:
	if traffic.crossing_blocked(crossing.record): return true
	for branch in crossing.branches:
		if is_instance_valid(branch.track) and traffic.crossing_blocked(branch): return true
	return false


func _collect() -> void:
	gates.clear()
	for crossing in crossings:
		if crossing.closed and not _leaving(crossing): gates.append_array(crossing.zones)


## Whether the car is being led out of this crossing.
func _leaving(crossing: Crossing) -> bool:
	return escaping != null and crossing.place == _escape_crossing.place


func _stands_in(place: int, position: Vector2, angle: float) -> bool:
	for crossing in crossings:
		if crossing.place != place or not crossing.closed: continue
		for zone: Obstacles.Shape in crossing.zones:
			if Obstacles.depth_in(zone, position, angle, bus) > 0.0: return true
	return false


## Chooses the way off when a gate has closed around the car: off the nearest
## closed rails. The car keeps to its own side while it has not reached them,
## otherwise carries on the way it is heading.
func begin_escape(position: Vector2, angle: float, speed: float) -> bool:
	if escaping != null:
		if _escape_crossing.closed and _stands_in(_escape_crossing.place, position, angle): return true
		escaping = null
		_escape_crossing = null
		_collect()
	var nearest := INF
	var index := -1
	for crossing in crossings:
		if not crossing.closed: continue
		var away := _from_rails(crossing, position)
		for i in crossing.zones.size():
			if away >= nearest or Obstacles.depth_in(crossing.zones[i], position, angle, bus) <= INSIDE: continue
			nearest = away
			_escape_crossing = crossing
			index = i
	if index < 0: return false
	escaping = _escape_crossing.zones[index]
	_escape_axis = _escape_crossing.axes[index]
	var normal := _escape_crossing.rail.orthogonal()
	var side := (position - _escape_crossing.center).dot(normal)
	if absf(side) < Track.BED_HALF + (Obstacles.BUS_RADIUS if bus else Obstacles.BODY_RADIUS):
		var heading := Vector2.from_angle(angle) * (-1.0 if speed < -0.5 else 1.0)
		side = heading.dot(normal)
	_escape_side = 1.0 if side >= 0.0 else -1.0
	_collect()
	return true


## Whether this move takes the car further towards the rails of another closed
## crossing whose gate zone it stands in or enters. The one being left does not count.
func leads_into_gate(from: Vector2, to: Vector2, angle: float) -> bool:
	for crossing in crossings:
		if not crossing.closed or _leaving(crossing) or _from_rails(crossing, to) > _from_rails(crossing, from) - 0.001: continue
		for zone: Obstacles.Shape in crossing.zones:
			if Obstacles.depth_in(zone, to, angle, bus) > 0.0: return true
	return false


static func _from_rails(crossing: Crossing, position: Vector2) -> float:
	return absf((position - crossing.center).dot(crossing.rail.orthogonal()))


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
