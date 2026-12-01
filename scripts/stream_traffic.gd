extends RefCounted
## Reservations use the live registration of at most eight boats. A stream
## segment carries one direction, a dead branch admits one boat, and a pool
## has one lane in either direction. Node passages cover the water shared by
## several segments. The actual hull is checked separately before it moves.

const StreamNetwork := preload("res://scripts/stream_network.gd")
const PASSAGE_RADIUS := StreamNetwork.PASSAGE_RADIUS

var net: StreamNetwork
var _convoys: Dictionary[Vector2i, int] = {}
var _passages: Array = []
var _boats: Array


func setup(network: StreamNetwork) -> void:
	net = network
	_passages.resize(net.nodes.size())


## Live registration is refreshed before the first boat moves and updated
## immediately on each committed segment transition.
func begin(boats: Array) -> void:
	_boats = boats
	for rank in boats.size():
		var boat = boats[rank]
		if not is_instance_valid(boat): continue
		boat.traffic_rank = rank
		if boat.on_stream and boat._stream_graph == net:
			enter(boat, boat.stream_segment(), boat.registered_dir())
		else:
			leave(boat)


func enter(boat, segment: int, dir: int) -> void:
	boat.traffic_segment = segment
	boat.traffic_dir = dir


func leave(boat) -> void:
	enter(boat, -1, 0)


func segment_blocked(segment: int, dir: int, boat) -> bool:
	if segment < 0 or segment >= net.segments.size(): return true
	var span: Dictionary = net.segments[segment]
	if span.barrier: return true
	var own: int = boat.traffic_segment
	var from_same_chain: bool = own >= 0 and net.segments[own].chain == span.chain
	var entry: int = span.from if dir > 0 else span.to
	var leaving_lake: bool = boat.lake_index() >= 0 and net.nodes[entry].lake == boat.lake_index()
	for other in _boats:
		if other == boat or not is_instance_valid(other) or not other.visible: continue
		var occupied: int = other.traffic_segment
		if occupied < 0: continue
		if occupied == segment:
			if own == segment and not span.pool and (other.stream_position_u() - boat.stream_position_u()) * dir < 0.0:
				continue
			if other.traffic_dir == 0: return true
			if span.pool and other.traffic_dir == dir: return true
			if not span.pool and other.traffic_dir != dir: return true
		if span.dead and not from_same_chain and net.segments[occupied].chain == span.chain:
			# The lake holder must be able to follow a boat retreating from this
			# mouth. Otherwise neither boat can release its current water.
			if not leaving_lake or occupied != segment or other.traffic_dir != dir: return true
	return false


func lake_blocked(lake: int, boat) -> bool:
	for other in _boats:
		if other == boat or not is_instance_valid(other) or not other.visible or not other.autonomous or other.on_stream: continue
		if other.lake_index() == lake: return true
		if other.lake_index() < 0 and other.world._boat_lake(other.position) == lake: return true
	return false


func mouth_blocked(node: int, boat) -> bool:
	var point: Vector2 = net.nodes[node].pos
	for other in _boats:
		if other == boat or not is_instance_valid(other) or not other.visible or other.on_stream: continue
		if other.position.distance_squared_to(point) < PASSAGE_RADIUS * PASSAGE_RADIUS: return true
	return false


## A junction/shore crossing has one owner until its hull clears the approach.
## This check runs again during execution, including for a previously planned leg.
func claim_passage(node: int, boat) -> bool:
	if passage_blocked(node, boat): return false
	_passages[node] = boat
	return true


func passage_blocked(node: int, boat) -> bool:
	var junction: Dictionary = net.nodes[node]
	if junction.kind == "pool" or junction.kind == "end": return false
	var owner = _passages[node]
	var point: Vector2 = junction.pos
	var own_distance: float = boat.position.distance_squared_to(point)
	for other in _boats:
		if other == boat or not is_instance_valid(other) or not other.visible: continue
		var distance: float = other.position.distance_squared_to(point)
		if distance > PASSAGE_RADIUS * PASSAGE_RADIUS: continue
		if other == owner or not other.sailing() or (junction.kind == "mouth" and not other.on_stream): return true
		# Of moving hulls already in the unclaimed approach, the one nearest
		# the node goes first. A stable rank breaks ties after a world edit.
		if owner == boat: continue
		if is_equal_approx(distance, own_distance):
			if other.traffic_rank > boat.traffic_rank: return true
		elif distance < own_distance:
			return true
	return false


## Anchored hulls divide a dead segment into independent convoys. The third
## component identifies the interval by the number of anchored hulls below it.
func convoy_bounds(segment: int, boat) -> Vector3:
	var span: Dictionary = net.segments[segment]
	var bounds := Vector3(span.a0, span.a1, 0.0)
	for other in _boats:
		if not is_instance_valid(other) or not other.visible or other == boat or other.traffic_segment != segment or other.sailing(): continue
		var arc: float = other.stream_position_u()
		if arc < boat.stream_position_u():
			bounds.x = maxf(bounds.x, arc)
			bounds.z += 1.0
		else:
			bounds.y = minf(bounds.y, arc)
	return bounds


## Direction persists across retries and turns within each occupied interval.
func convoy_direction(segment: int, bounds: Vector3) -> int:
	if not net.segments[segment].dead: return 0
	var key := Vector2i(segment, int(bounds.z))
	var last: Node2D
	var count := 0
	var aligned := true
	for other in _boats:
		if not is_instance_valid(other) or not other.visible or other.traffic_segment != segment or not other.sailing(): continue
		var arc: float = other.stream_position_u()
		if arc < bounds.x or arc > bounds.y: continue
		if last != null and last.stream_dir() != other.stream_dir(): aligned = false
		count += 1
		last = other
	if count < 2:
		_convoys.erase(key)
		return 0
	if not _convoys.has(key):
		var span: Dictionary = net.segments[segment]
		var from_end: bool = net.nodes[span.from].kind == "end" or bounds.x > span.a0 + StreamNetwork.ARC_EPSILON
		var to_end: bool = net.nodes[span.to].kind == "end" or bounds.y < span.a1 - StreamNetwork.ARC_EPSILON
		_convoys[key] = int(last.stream_dir()) if aligned or from_end == to_end else (1 if from_end else -1)
	return _convoys[key]


func reverse_convoy(segment: int, bounds: Vector3, dir: int) -> void:
	_convoys[Vector2i(segment, int(bounds.z))] = -dir


## Nearest hull ahead on this segment. A pool's opposite lane is independent.
func leader_on(segment: int, dir: int, from_arc: float, boat, only_oncoming := false) -> Node2D:
	if segment < 0 or segment >= net.segments.size() or net.segments[segment].pool: return null
	var best: Node2D
	var best_gap := INF
	for other in _boats:
		if other == boat or not is_instance_valid(other) or not other.visible or other.traffic_segment != segment: continue
		if only_oncoming and other.traffic_dir != -dir: continue
		var gap: float = (other.stream_position_u() - from_arc) * float(dir)
		if gap <= 0.0 or gap >= best_gap: continue
		best_gap = gap
		best = other
	return best
