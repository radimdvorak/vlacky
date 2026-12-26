extends RefCounted
## The Driving Assistant of Free Drive: a gentle co-pilot the child can always
## overrule. `FreeDrive` calls `update` once per step while the assistant is on
## and then reads `steer_nudge` (added to the child's own steering) and
## `speed_cap` (an upper limit; the assistant never adds throttle). With the
## assistant off nothing here runs. It only reads the road network, the traffic
## and the obstacle grid, and AI traffic keeps ignoring the driven vehicle.
const RoadArt := preload("res://scripts/road_art.gd")
const RoadNetwork := preload("res://scripts/road_network.gd")
const RoadTraffic := preload("res://scripts/road_traffic.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")

## What the HUD shows: nothing to follow, following a road, easing off.
enum Cue { IDLE, LANE, YIELD }

const MAX_ASSIST_STEER := 0.85
## The nudge never changes faster than this (share of full steering per second).
const STEER_SLEW := 3.2
## Steering against the nudge fades it out over this range, almost from the first touch.
const AGAINST_FROM := 0.04
const AGAINST_FULL := 0.32
## Steering this firm is meant: away from the road it lets go of it.
const OVERRIDE_FULL := 0.55
const OVERRIDE_ANY := 0.25
## Distances from the road's centre line, headings against its direction.
const ENGAGE_BAND := RoadArt.WIDTH * 0.55
const DISENGAGE_BAND := RoadArt.WIDTH * 0.85
const ENGAGE_ANGLE := deg_to_rad(40.0)
const DISENGAGE_ANGLE := deg_to_rad(55.0)
## Turning at a junction the vehicle belongs to neither road for a while.
const JUNCTION_REACH := 80.0
const JUNCTION_BAND := 75.0
const JUNCTION_ANGLE := deg_to_rad(85.0)
## Along the new road again: the turn, and its blinker, are over.
const TURN_DONE_ANGLE := deg_to_rad(12.0)
## Steering firmly off the road this long lets go of it.
const LET_GO_SECONDS := 0.25
const LET_GO_HELD_SECONDS := 0.8
## After that the road takes the vehicle back only once it was really left, or
## when the vehicle runs along it again for a moment.
const REJOIN_ANGLE := deg_to_rad(10.0)
const REJOIN_SECONDS := 0.45
## Leaning towards a road that turns off ahead picks it, however firmly: the assistant
## then steers the turn itself, and a moment longer for a hand that lets go late.
const CHOICE_STEER := 0.06
const CHOICE_ANGLE := 0.2
const CHOICE_SLEW := 6.0
const CHOICE_GRACE := 0.5
## How much better another way must be than the one picked, and while a hand that has
## just let go still counts.
const PICK_STICKY := 0.12
const PICK_KEPT := 2.0
const SEEK_SECONDS := 0.15
## How often the slower questions (gates, walkers, bays) are asked again.
const LOOK_SECONDS := 0.1
## Bend, obstacles and rules of the road take turns, one of them each step; in
## between their distances shrink by what the vehicle travelled.
const TURNS := 3
## The road is known this far ahead, over at most this many edges.
const ROUTE_REACH := 150.0
const ROUTE_EDGES := 6
## The guide: the lanes of the road ahead as one smooth line, its corners rounded over
## this much of both roads. A long body needs more room.
const GUIDE_BEHIND := 60.0
const GUIDE_AHEAD := 240.0
const GUIDE_STEP := 7.0
const GUIDE_CORNER := 44.0
const GUIDE_CORNER_LONG := 50.0
## Before and behind a tight right turn a long body swings out this far, over this much
## road, so that its side stays off the posts at the corner.
const SWING := 7.0
const SWING_REACH := 55.0
## Steering looks this far ahead along the guide, less in a tight bend.
const LOOK_NEAR := 22.0
const LOOK_FAR := 46.0
const LOOK_BEND := 24.0
const LOOK_BEND_LONG := 32.0
## Nearer to the middle of the lane than this the steering grows softer, never abruptly.
const CALM_LATERAL := 3.0
const CALM_LATERAL_BAY := 0.5
const CALM_ANGLE := deg_to_rad(3.0)
const CALM_GAIN := 0.45
## Bends: measured every BEND_STEP, taken with this sideways acceleration and no faster
## than the nudge can hold them (BEND_STRETCH: it may run a little wide), but never crawling.
const BEND_STEP := 12.0
const BEND_LOOKS := 12
const BEND_LATERAL := 50.0
const BEND_STRETCH := 1.2
const BEND_DECEL := 50.0
const TIGHT_CURVE_SPEED := 0.28
const PROBES := [26.0, 54.0, 84.0]
const BUFFER := 12.0
## The speed that still stops in time falls with this deceleration; the vehicle
## itself may brake a little harder, so it keeps up with the limit.
const EASE_DECEL := 70.0
const HARD_DECEL := 110.0
const SOFT_DECEL := 60.0
## Steering firmly beside a wall still rolls along it.
const CREEP := 22.0
const SIGNAL_REACH := 95.0
const YELLOW_GO := 35.0
## The line is made for cars; a long nose waits up to LONG_LINE earlier, so that it
## stays off the crossing road (half its width and a bit).
const JUNCTION_CLEAR := RoadArt.WIDTH * 0.5 + 2.0
const LONG_LINE := 6.0
const ZEBRA_REACH := 70.0
const LEADER_REACH := 95.0
const LEADER_LATERAL := 22.0
const LEADER_ANGLE := deg_to_rad(60.0)
const LEADER_GAP := 14.0
## Cars this near can become a leader before the next look around.
const LEADER_WATCH := 185.0
const BAY_REACH := 115.0
const BAY_SPEED := 42.0
const BAY_SETTLE := 30.0
const BAY_SHIFT := 2.5
## Longer than BAY_REACH, so a bay just left never eases the vehicle off again.
const BAY_COOLDOWN := 125.0
const CUE_SECONDS := 0.4

## Results of the last `update`.
var steer_nudge := 0.0
var speed_cap := INF
## How hard the vehicle brakes down to `speed_cap`.
var cap_decel := SOFT_DECEL
var cue_state := Cue.IDLE
## The side of the junction turn being taken (-1 left, 1 right, 0 none), for the blinker.
var turn_side := 0
## The road being followed: network edge, travel direction and distance along it.
var engaged := false
var hint_edge := -1
var hint_direction := 1
var hint_progress := 0.0
## The bay just left or passed: no easing for it until the vehicle is well away.
var last_departed: Node2D

var _serial := -1
## The road ahead: edges, directions, and where each starts relative to the
## vehicle (the first one lies partly behind it). `_reach` is where it ends.
var _edges := PackedInt32Array()
var _directions := PackedInt32Array()
var _bases := PackedFloat32Array()
var _reach := 0.0
## The exit picked at the first real junction ahead, kept unless another is clearly better.
var _picked := -1
var _corner := Vector2.INF
## The side the exit picked there turns to (0 straight on).
var _pick_side := 0
## How long the child's lean still counts as picking the way.
var _choice := 0.0
## The guide line, what it was laid along, and where on it the vehicle is.
var _guide := Curve2D.new()
var _guide_edges := PackedInt32Array()
var _guide_directions := PackedInt32Array()
var _guide_behind := -1
var _guide_open := false
var _guide_at := 0.0
## The road the vehicle has just come from (edge * 2 + direction), -1 for none.
var _behind := -1
## The turn already leads along the new road.
var _turned_in := false
var _aim := 0.0
var _outward := 0.0
var _held := 0.0
var _waiting := false
var _left_road := false
var _aligned := 0.0
var _seek := 0.0
var _look := 0.0
var _turn := 0
var _was_engaged := false
## The sharpest curvature (1/units) near ahead, and the speed all bends ahead allow.
var _bend_ahead := 0.0
var _bend_cap := INF
var _clear := INF
var _line := INF
var _near: Array = []
var _gates: Array = []
var _zebras: Array = []
var _held_signal := -1
var _bay: Node2D
var _terminal: Node2D
var _bay_shift := 0.0
var _yielding := 0.0
var _level := 0.0


## Forgets everything live; the preference itself belongs to `FreeDrive`.
func reset() -> void:
	rest()
	engaged = false
	turn_side = 0
	_turned_in = false
	hint_edge = -1
	hint_progress = 0.0
	last_departed = null
	cue_state = Cue.IDLE
	_serial = -1
	_left_road = false
	_aligned = 0.0
	_seek = 0.0
	_picked = -1
	_corner = Vector2.INF
	_clear_route()


## While something else moves or holds the vehicle: open doors, or a gate that
## closed around it. The road being followed is kept.
func rest() -> void:
	steer_nudge = 0.0
	speed_cap = INF
	cap_decel = SOFT_DECEL
	cue_state = Cue.LANE if engaged else Cue.IDLE
	_aim = 0.0
	_outward = 0.0
	_held = 0.0
	_waiting = false
	_look = 0.0
	_turn = -1
	_bend_ahead = 0.0
	_bend_cap = INF
	_choice = 0.0
	_clear = INF
	_line = INF
	_near.clear()
	_gates.clear()
	_zebras.clear()
	_held_signal = -1
	_bay = null
	_terminal = null
	_bay_shift = 0.0
	_yielding = 0.0


## The vehicle finished at (or passed) this stop, terminal or ramp.
func depart(feature: Node2D) -> void:
	last_departed = feature
	if _bay == feature: _bay = null
	if _terminal == feature: _terminal = null
	_bay_shift = 0.0


## How much of the nudge is left at the child's own steering `own`. In the same direction
## the two add up to `nudge` plus the child's share of the rest: more wheel always turns
## more, never less. Against it the nudge gives way.
static func nudge_share(own: float, nudge: float) -> float:
	if own * nudge >= 0.0: return 1.0 - minf(absf(own), 1.0)
	return 1.0 - smoothstep(AGAINST_FROM, AGAINST_FULL, absf(own))


## The speed from which the vehicle still eases down to `end_speed` within `distance`.
static func eased(distance: float, end_speed := 0.0, decel := EASE_DECEL) -> float:
	return sqrt(end_speed * end_speed + 2.0 * decel * maxf(0.0, distance - 0.5))


## `drive` is the FreeDrive session, always active with a valid vehicle.
func update(drive, delta: float) -> void:
	var network = drive.world._roads.network
	var own: float = drive.curved_steer(drive.steer_input)
	var forward: bool = drive.drive_speed >= 0.0
	_follow(drive, network, own, delta)
	if engaged:
		_plan_route(drive, network)
		_lay_guide(drive, network)
	else: _clear_route()
	_choice = _choice_left(own, delta) if engaged and forward else 0.0
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_SECONDS
		_look_around(drive, network)
	# Everything at once when the road was just found or lost, then in turns.
	var all := _turn < 0 or engaged != _was_engaged
	_was_engaged = engaged
	_turn = (_turn + 1) % TURNS
	if all or _turn == 0:
		_bend_ahead = 0.0
		_bend_cap = INF
		if engaged and forward: _measure_bends(drive, network)
	_aim = _lane_steer(drive, network) if engaged and forward else 0.0
	# In reverse the same steering would swing the vehicle the other way.
	if forward and _choice > 0.0 and absf(own) >= CHOICE_STEER:
		# The child has picked the way; how hard the wheel is held no longer matters.
		steer_nudge = move_toward(steer_nudge, clampf(_aim, -1.0, 1.0) - own, CHOICE_SLEW * delta)
	elif forward:
		var wish := clampf(_aim, -MAX_ASSIST_STEER, MAX_ASSIST_STEER) * nudge_share(own, _aim)
		steer_nudge = move_toward(steer_nudge, wish, STEER_SLEW * delta)
		# The child's hand takes over at once, the nudge comes back slowly.
		var bound := MAX_ASSIST_STEER * nudge_share(own, steer_nudge)
		steer_nudge = clampf(steer_nudge, -bound, bound)
	else:
		steer_nudge = 0.0
		# What was measured before backing up is no longer true; ask afresh.
		_turn = -1
		_clear = INF
		_line = INF
		_waiting = false
		_held_signal = -1
	speed_cap = INF
	cap_decel = SOFT_DECEL
	var curvature: float = clampf(own + steer_nudge, -1.0, 1.0) / drive.turn_radius()
	var hold := INF
	if forward:
		var travelled: float = drive.drive_speed * delta
		if all or _turn == 1: _clear = _obstacle_distance(drive, network, own, curvature)
		else: _clear -= travelled
		if all or _turn == 2: _line = minf(_signal_line(drive, network), _zebra_line_ahead(drive, network)) if engaged else INF
		else: _line -= travelled
		if _clear < INF: hold = maxf(eased(_clear - BUFFER), CREEP * smoothstep(0.35, OVERRIDE_FULL, absf(own)))
		hold = minf(hold, _leader_cap(drive, own, curvature))
		var rule := eased(_line) if _line < INF else INF
		_waiting = rule < 1.0
		hold = minf(hold, rule)
		if hold < drive.drive_speed: cap_decel = HARD_DECEL
		hold = minf(hold, _bay_cap(drive, network, own))
		speed_cap = minf(hold, _curve_cap(drive))
	# Only what really slows the child down shows on the button.
	var wanted: float = drive.gas_target() if drive.gas_held else 8.0
	if hold < maxf(wanted, drive.drive_speed): _yielding = CUE_SECONDS
	else: _yielding = maxf(0.0, _yielding - delta)
	cue_state = Cue.YIELD if _yielding > 0.0 else Cue.LANE if engaged else Cue.IDLE


# --- The road being followed ---------------------------------------------------

func _follow(drive, network, own: float, delta: float) -> void:
	if network.serial != _serial:
		# Edited roads renumber their edges; look again right now.
		_serial = network.serial
		_let_go()
		_clear_route()
		_look = 0.0
		_gates.clear()
		_zebras.clear()
		_bay = null
		_terminal = null
		_bay_shift = 0.0
	if engaged:
		var firm := absf(own) >= OVERRIDE_FULL - 0.05
		var outward := firm and own * _aim <= 0.0 and _choice <= 0.0
		_outward = _outward + delta if outward else 0.0
		# Held at a light or a zebra, a firmly turned wheel means "let me go".
		_held = _held + delta if firm and _waiting and drive.gas_held else 0.0
		if _outward > LET_GO_SECONDS or _held > LET_GO_HELD_SECONDS:
			_let_go()
			_left_road = true
		elif not _track(drive, network): _let_go()
	# Backing out needs no road: nothing is steered or slowed in reverse.
	if engaged or drive.drive_speed < 0.0: return
	_seek -= delta
	if _seek > 0.0: return
	_seek = SEEK_SECONDS
	_seek_road(drive, network, own)


func _let_go() -> void:
	engaged = false
	turn_side = 0
	_turned_in = false
	_turn = -1
	_outward = 0.0
	_held = 0.0
	_waiting = false
	_aligned = 0.0
	_seek = 0.0
	_held_signal = -1
	_picked = -1
	_corner = Vector2.INF
	_behind = -1
	_choice = 0.0


## Whether the assistant steers here, not the child's own hand `own`.
func leads(own: float) -> bool:
	return engaged and (_choice > 0.0 or absf(own) <= OVERRIDE_ANY)


## How long the way the child has picked still counts. A hand that has let go leaves the
## assistant a moment to finish; any other steering is the child's own again at once.
func _choice_left(own: float, delta: float) -> float:
	if _picks_way(own): return CHOICE_GRACE
	return maxf(0.0, _choice - delta) if absf(own) < CHOICE_STEER else 0.0


## The side to signal: that of the turn being taken, unless the child steers out of it.
func signalled_side(own: float) -> int:
	return 0 if own * turn_side <= -AGAINST_FULL else turn_side


## Whether the child leans to the side the road picked ahead turns to, or into the turn
## being taken.
func _picks_way(own: float) -> bool:
	if absf(own) < CHOICE_STEER: return false
	var side := 1 if own > 0.0 else -1
	return turn_side == side or (turn_side == 0 and _pick_side == side)


## Moves the hint along with the vehicle. False when the road was left.
func _track(drive, network) -> bool:
	var car: Node2D = drive.car
	_project(network, car.position)
	var length: float = network.edges[hint_edge].length
	var remaining := length - hint_progress
	if _edges.size() > 1 and remaining < JUNCTION_REACH:
		var end: Vector2 = network.lane_frame(hint_edge, hint_direction, length).x
		var next: Vector2 = network.lane_frame(_edges[1], _directions[1], 0.0).x
		var corner := absf(end.angle_to(next))
		var node: int = network.edges[hint_edge].to if hint_direction > 0 else network.edges[hint_edge].from
		# A bend where two roads merely meet is no turn to announce.
		if corner > 0.4 and network.nodes[node].ports.size() > 2:
			turn_side = 1 if end.angle_to(next) > 0.0 else -1
			_turned_in = false
		elif not _corner.is_finite(): turn_side = 0
		# Cutting a corner never reaches the end of the old road, so there the
		# heading decides which of the two the vehicle is on.
		var turned: bool = corner > 0.6 and remaining < 60.0 \
			and absf(angle_difference(car.rotation, next.angle())) < absf(angle_difference(car.rotation, end.angle()))
		if remaining <= 0.0 or turned:
			_corner = network.nodes[node].position if corner > 0.4 else Vector2.INF
			_turned_in = true
			_behind = hint_edge * 2 + (1 if hint_direction > 0 else 0)
			hint_edge = _edges[1]
			hint_direction = _directions[1]
			hint_progress = -maxf(remaining, 0.0)
			# Past a mere seam the picked junction is still ahead.
			if network.nodes[node].ports.size() > 2: _picked = -1
			_project(network, car.position)
		elif corner > 0.4:
			_corner = car.position
	elif _edges.size() < 2 and remaining <= 0.0: return false # A dead end: the meadow begins.
	if hint_progress > GUIDE_BEHIND + GUIDE_CORNER_LONG: _behind = -1
	if hint_progress < -2.0 and drive.drive_speed < 0.0: return false
	if not _same_level(drive, network.edges[hint_edge].road, _offset(network)): return false
	var at: Transform2D = network.lane_frame(hint_edge, hint_direction, hint_progress)
	var turning: bool = _corner.is_finite() and car.position.distance_to(_corner) < JUNCTION_REACH
	if not turning: _corner = Vector2.INF
	var lateral := _lateral(at, car.position) + RoadNetwork.LANE_OFFSET
	var turned_away := absf(angle_difference(at.x.angle(), car.rotation))
	# The turn is over once the vehicle runs along the new road.
	if not turning or _turned_in and turned_away < TURN_DONE_ANGLE: turn_side = 0
	return absf(lateral) <= (JUNCTION_BAND if turning else DISENGAGE_BAND) \
		and turned_away <= (JUNCTION_ANGLE if turning else DISENGAGE_ANGLE)


## Slides the hint to the point of its edge beside the vehicle. A few steps
## along the tangent are enough, because it was there a moment ago.
func _project(network, point: Vector2) -> void:
	var length: float = network.edges[hint_edge].length
	for i in 3:
		var from := clampf(hint_progress, 0.0, length)
		var frame: Transform2D = network.lane_frame(hint_edge, hint_direction, from)
		var step := clampf((point - frame.origin).dot(frame.x), -60.0, 60.0)
		hint_progress = from + step
		if absf(step) < 0.05 or hint_progress < 0.0 or hint_progress > length: return


## Signed distance to the right of a lane point.
static func _lateral(lane: Transform2D, point: Vector2) -> float:
	return (point - lane.origin).dot(Vector2(-lane.x.y, lane.x.x))


func _offset(network) -> float:
	var edge: Dictionary = network.edges[hint_edge]
	var progress := clampf(hint_progress, 0.0, edge.length)
	return edge.start + progress if hint_direction > 0 else edge.end - progress


## A ground vehicle never follows the road on the bridge above it, nor the
## other way round.
func _same_level(drive, road: int, offset: float) -> bool:
	if drive.obstacles.bridges.is_empty(): return true
	var height: float = drive.obstacles.infrastructure.road_height(road, offset)
	return absf(height - _own_level(drive)) <= drive.LEVEL_REACH


static func _own_level(drive) -> float:
	return drive.support.height if drive.support != null else 0.0


## The full search for a road, only while none is followed.
func _seek_road(drive, network, own: float) -> void:
	var car: Node2D = drive.car
	var at := car.position
	var reach := Vector2.ONE * DISENGAGE_BAND
	var best := INF
	var beside := false
	var found := {}
	for id in network.candidates(at - reach, at + reach):
		var segment: Dictionary = network.segments[id]
		var closest := Geometry2D.get_closest_point_to_segment(at, segment.a, segment.b)
		var gap := at.distance_to(closest)
		if gap > DISENGAGE_BAND: continue
		var offset: float = segment.start + segment.a.distance_to(closest)
		if not _same_level(drive, segment.road, offset): continue
		beside = true
		if gap > ENGAGE_BAND: continue
		var along: Vector2 = (segment.b - segment.a) / segment.span
		var direction := 1 if along.dot(Vector2.from_angle(car.rotation)) >= 0.0 else -1
		var angle := absf(angle_difference((along * direction).angle(), car.rotation))
		if angle > ENGAGE_ANGLE or gap + angle * 20.0 >= best: continue
		var edge := _edge_at(network, segment.road, offset, direction)
		if edge < 0: continue
		# Past a dead end there is no road to follow any more.
		var section: Dictionary = network.edges[edge]
		var ending: float = section.end - offset if direction > 0 else offset - section.start
		if ending < 0.5 and network.nodes[section.to if direction > 0 else section.from].ports.size() < 2: continue
		best = gap + angle * 20.0
		found = {"edge": edge, "direction": direction, "progress": section.length - ending, "angle": angle}
	if not beside: _left_road = false
	if found.is_empty() or absf(own) > OVERRIDE_ANY:
		_aligned = 0.0
		return
	if _left_road:
		_aligned = _aligned + SEEK_SECONDS if found.angle < REJOIN_ANGLE else 0.0
		if _aligned < REJOIN_SECONDS: return
	engaged = true
	_left_road = false
	_aligned = 0.0
	_outward = 0.0
	hint_edge = found.edge
	hint_direction = found.direction
	hint_progress = found.progress


## At a cut between two edges the one the vehicle is driving into wins.
static func _edge_at(network, road: int, offset: float, direction: int) -> int:
	var result := -1
	for id in network.edges.size():
		var edge: Dictionary = network.edges[id]
		if edge.road != road or offset < edge.start - 0.01 or offset > edge.end + 0.01: continue
		result = id
		if (edge.end - offset if direction > 0 else offset - edge.start) > 0.5: return id
	return result


# --- The road ahead ------------------------------------------------------------

func _clear_route() -> void:
	_edges.clear()
	_directions.clear()
	_bases.clear()
	_reach = 0.0
	_pick_side = 0
	if not engaged: _guide_edges.clear()


func _plan_route(drive, network) -> void:
	_clear_route()
	var edge := hint_edge
	var direction := hint_direction
	var base := -hint_progress
	var steer: float = drive.steer_input
	var turned: float = 0.0
	var first_junction := true
	if hint_progress > network.edges[edge].length - 90.0:
		turned = angle_difference(network.lane_frame(edge, direction, hint_progress).x.angle(), drive.car.rotation)
	while true:
		_edges.append(edge)
		_directions.append(direction)
		_bases.append(base)
		var section: Dictionary = network.edges[edge]
		_reach = base + section.length
		if _reach >= ROUTE_REACH or _edges.size() >= ROUTE_EDGES: break
		var node: int = section.to if direction > 0 else section.from
		var ports: Array = network.nodes[node].ports
		if ports.size() < 2: break
		var port: Dictionary
		if ports.size() == 2: port = ports[1] if ports[0].edge == edge and ports[0].direction == -direction else ports[0]
		else:
			port = _exit(network, edge, direction, node, turned, steer, first_junction)
			# The child's lean picks at the first junction only.
			steer = 0.0
			turned = 0.0
			first_junction = false
		edge = port.edge
		direction = port.direction
		base = _reach
	if first_junction: _picked = -1


## The way on at a junction: straight ahead, or the side the child leans to.
func _exit(network, edge: int, direction: int, node: int, turned: float, steer: float, first_junction: bool) -> Dictionary:
	var arrival: float = network.lane_frame(edge, direction, network.edges[edge].length).x.angle()
	var wish := arrival + clampf(turned, -0.6, 0.6) + steer * 0.9
	var lean := smoothstep(0.12, 0.35, absf(steer))
	var first := _picked if first_junction else -1
	var best := -INF
	var result := {}
	var result_side := 0
	for port in network.nodes[node].ports:
		if port.edge == edge and port.direction == -direction: continue
		var section: Dictionary = network.edges[port.edge]
		var look: float = minf(48.0, section.length * 0.5) * port.direction
		var from: float = section.start if port.direction > 0 else section.end
		var way: float = (network.curves[section.road].sample_baked(from + look) - network.nodes[node].position).angle()
		var side := angle_difference(arrival, way)
		var score := cos(angle_difference(wish, way))
		if absf(side) > 0.3 and side * steer > 0.0: score += lean
		# Two equal ways: right, which crosses nobody, and no change of mind.
		if side > 0.0: score += 0.04
		if _key(port) == first: score += PICK_KEPT if _choice > 0.0 and steer == 0.0 else PICK_STICKY
		if score > best:
			best = score
			result = port
			result_side = 0 if absf(side) <= CHOICE_ANGLE else 1 if side > 0.0 else -1
	if first_junction:
		_picked = _key(result)
		_pick_side = result_side
	return result


static func _key(port: Dictionary) -> int:
	return port.edge * 2 + (1 if port.direction > 0 else 0)


## Lays the guide along the route when that changed or the vehicle nears its end, and
## finds the vehicle on it.
func _lay_guide(drive, network) -> void:
	var from := _guide_at
	if _guide_edges != _edges or _guide_directions != _directions or _guide_behind != _behind \
			or (_guide_open and _guide.get_baked_length() - _guide_at < ROUTE_REACH):
		from = _build_guide(drive, network)
		# The estimate is rough inside a rounded corner: take the nearest place around it.
		var best := INF
		for i in range(-10, 11):
			var at := clampf(from + i * 5.0, 0.0, _guide.get_baked_length())
			var gap: float = _guide.sample_baked(at).distance_squared_to(drive.car.position)
			if gap >= best: continue
			best = gap
			_guide_at = at
	var length := _guide.get_baked_length()
	for i in 3:
		var frame := _ahead(network, 0.0)
		var step := clampf((drive.car.position - frame.origin).dot(frame.x), -40.0, 40.0)
		_guide_at = clampf(_guide_at + step, 0.0, length)
		if absf(step) < 0.05: return


## Returns about how far along the new guide the vehicle is.
func _build_guide(drive, network) -> float:
	_guide_edges = _edges.duplicate()
	_guide_directions = _directions.duplicate()
	_guide_behind = _behind
	_guide_open = false
	_guide.clear_points()
	_guide.bake_interval = 4
	var room := GUIDE_CORNER_LONG if drive.long_body else GUIDE_CORNER
	var edges := _edges
	var directions := _directions
	var first := 0
	if _behind >= 0:
		edges = PackedInt32Array([_behind >> 1])
		edges.append_array(_edges)
		directions = PackedInt32Array([1 if _behind & 1 else -1])
		directions.append_array(_directions)
		first = 1
	var laid := 0.0
	var here := -1.0
	var last := Vector2.INF
	# Swinging out for the right turn at the start and at the end of the edge being laid.
	var swing_in := 0.0
	var start := maxf(0.0, network.edges[edges[0]].length - GUIDE_BEHIND - room) if first == 1 else maxf(0.0, hint_progress - GUIDE_BEHIND)
	for i in edges.size():
		var length: float = network.edges[edges[i]].length
		var stop := length
		var next := 0.0
		var swing_out := 0.0
		if i + 1 < edges.size():
			var turn: float = network.lane_frame(edges[i], directions[i], length).x.angle_to(network.lane_frame(edges[i + 1], directions[i + 1], 0.0).x)
			var corner := absf(turn)
			if drive.long_body and turn > 0.0: swing_out = SWING * smoothstep(0.5, 1.2, turn)
			var trim := lerpf(8.0, room, smoothstep(0.1, 1.0, corner))
			stop = maxf(start, length - minf(trim, length * 0.45))
			next = minf(trim, network.edges[edges[i + 1]].length * 0.45)
		if i >= first:
			var limit: float = hint_progress + GUIDE_AHEAD if i == first else GUIDE_AHEAD - _bases[i - first]
			if stop > limit:
				stop = maxf(start, limit)
				_guide_open = true
		var steps := maxi(1, ceili((stop - start) / GUIDE_STEP))
		for k in steps + 1:
			var at := lerpf(start, stop, float(k) / steps)
			var point := _swung(network.lane_frame(edges[i], directions[i], at), at - start, swing_in, stop - at, swing_out).origin
			if last.is_finite():
				if last.distance_to(point) < 0.5: continue
				laid += last.distance_to(point)
			if i == first and here < 0.0 and at >= hint_progress: here = laid
			_guide.add_point(point)
			last = point
		if i == first and here < 0.0: here = laid + hint_progress - stop
		if _guide_open: break
		if i + 1 < edges.size():
			var from := _swung(network.lane_frame(edges[i], directions[i], stop), stop - start, swing_in, 0.0, swing_out)
			var to := _swung(network.lane_frame(edges[i + 1], directions[i + 1], next), 0.0, swing_out, INF, 0.0)
			for point in _round_corner(from, to):
				if last.distance_to(point) < 0.5: continue
				laid += last.distance_to(point)
				_guide.add_point(point)
				last = point
			start = next
			swing_in = swing_out
		else:
			# Past a dead end straight on.
			_guide.add_point(last + network.lane_frame(edges[i], directions[i], length).x * GUIDE_AHEAD)
	return maxf(here, 0.0)


## A lane point moved to the left near a turn: `before` and `after` are its distances from
## the turns at both ends of the edge, with how far each of them swings out.
static func _swung(lane: Transform2D, before: float, swing_in: float, after: float, swing_out: float) -> Transform2D:
	var shift := maxf(swing_in * (1.0 - smoothstep(0.0, SWING_REACH, before)), swing_out * (1.0 - smoothstep(0.0, SWING_REACH, after)))
	if shift > 0.0: lane.origin -= Vector2(-lane.x.y, lane.x.x) * shift
	return lane


## Points of a round way between two lanes, without its ends.
static func _round_corner(from: Transform2D, to: Transform2D) -> PackedVector2Array:
	var way := to.origin - from.origin
	var handles := Vector2.ONE * way.length() * 0.36
	var turn := absf(from.x.angle_to(to.x))
	var cross := from.x.cross(to.x)
	if absf(cross) > 0.05:
		var reach := Vector2(way.cross(to.x), from.x.cross(way)) / cross
		# As long as those of a circle between the two.
		if reach.x > 0.0 and reach.y > 0.0: handles = (reach * (4.0 / 3.0) * tan(turn * 0.25) / tan(turn * 0.5)).min(Vector2.ONE * way.length())
	var points := PackedVector2Array()
	for i in range(1, 10):
		points.append(from.origin.bezier_interpolate(from.origin + from.x * handles.x, to.origin - to.x * handles.y, to.origin, i / 10.0))
	return points


## The place this far ahead along the guide, and the way it leads there.
func _ahead(_network, distance: float) -> Transform2D:
	var length := _guide.get_baked_length()
	var at := clampf(_guide_at + distance, 0.0, length)
	var heading := (_guide.sample_baked(minf(at + 4.0, length)) - _guide.sample_baked(maxf(at - 4.0, 0.0))).normalized()
	return Transform2D(heading, Vector2.ZERO, _guide.sample_baked(at) + heading * maxf(0.0, _guide_at + distance - length))


## How far along the route a place on a road lies, INF when it is not on it.
## `direction` 0 takes either side of the road.
func _along(network, road: int, offset: float, direction := 0) -> float:
	for i in _edges.size():
		var edge: Dictionary = network.edges[_edges[i]]
		if edge.road != road or offset < edge.start - 0.1 or offset > edge.end + 0.1: continue
		if direction != 0 and direction != _directions[i]: continue
		return _bases[i] + (offset - edge.start if _directions[i] > 0 else edge.end - offset)
	return INF


## The bends from just behind the vehicle on: how sharp the near ones are, and the
## speed from which all of them can still be reached calmly.
func _measure_bends(drive, network) -> void:
	var top: float = drive.MAX_FORWARD_SPEED
	var heading: Vector2 = _ahead(network, -BEND_STEP * 0.5).x
	var cap := INF
	for i in BEND_LOOKS:
		var next: Vector2 = _ahead(network, BEND_STEP * (i + 0.5)).x
		var bend := absf(heading.angle_to(next)) / BEND_STEP
		heading = next
		if bend < 0.0005: continue
		if i < 4: _bend_ahead = maxf(_bend_ahead, bend)
		# The turning radius grows with speed: slow enough for the nudge to hold the bend.
		var radius: float = MAX_ASSIST_STEER * BEND_STRETCH / bend / (drive.LONG_TURN if drive.long_body else 1.0)
		var held: float = top * inverse_lerp(drive.MIN_TURN_RADIUS, drive.MAX_TURN_RADIUS, radius)
		var speed := maxf(top * TIGHT_CURVE_SPEED, minf(held, sqrt(BEND_LATERAL / bend)))
		cap = minf(cap, eased(BEND_STEP * (i - 0.5), speed, BEND_DECEL))
	_bend_cap = cap if cap < top else INF


# --- 1 and 2: road guidance and curves -------------------------------------------

## Pure pursuit of the right-hand lane, as a share of full steering.
func _lane_steer(drive, network) -> float:
	var car: Node2D = drive.car
	var here := _ahead(network, 0.0)
	var look := clampf(LOOK_NEAR + 0.24 * absf(drive.drive_speed), LOOK_NEAR, LOOK_FAR)
	# Far ahead of a tight bend lies its other side: aiming there would cut over the grass.
	look = lerpf(look, minf(look, LOOK_BEND_LONG if drive.long_body else LOOK_BEND), smoothstep(0.008, 0.025, _bend_ahead))
	var lane := _ahead(network, look)
	var target := (lane.origin + Vector2(-lane.x.y, lane.x.x) * _bay_shift - car.position).rotated(-car.rotation)
	if target.x < 1.0: return signf(target.y)
	var aim: float = 2.0 * target.y / target.length_squared() * drive.turn_radius()
	# The shift towards a kerb is smaller than the ordinary calm middle of the lane.
	var off := absf(_lateral(here, car.position) - _bay_shift) / (CALM_LATERAL if _bay_shift == 0.0 else CALM_LATERAL_BAY)
	off = maxf(off, maxf(absf(angle_difference(here.x.angle(), car.rotation)) / CALM_ANGLE, _bend_ahead / 0.003))
	aim *= lerpf(CALM_GAIN, 1.0, smoothstep(0.0, 1.0, off))
	return aim if absf(aim) > 0.001 else 0.0


func _curve_cap(drive) -> float:
	# Still short of the lane behind a sharp bend: finish the turn before speeding up.
	if absf(_aim) > 1.0 and (_bend_ahead > 0.003 or _corner.is_finite()): return drive.MAX_FORWARD_SPEED * TIGHT_CURVE_SPEED
	return _bend_cap


# --- 3: obstacles ----------------------------------------------------------------

## How far the vehicle can go before it meets something, INF when nothing is near.
func _obstacle_distance(drive, network, own: float, curvature: float) -> float:
	var car: Node2D = drive.car
	var level := _own_level(drive)
	# Already touching something: the child needs to get out, not to be held.
	if _blocked(drive, Transform2D(car.rotation, car.position), level): return INF
	# On the road the vehicle will follow the bend, not its present arc.
	var on_road := engaged and (absf(own) <= OVERRIDE_ANY or _choice > 0.0)
	var error := _lateral(_ahead(network, 0.0), car.position) if on_road else 0.0
	var share := clampf(absf(drive.drive_speed) / drive.MAX_FORWARD_SPEED, 0.45, 1.0)
	var clear := 0.0
	for i in PROBES.size():
		var reach: float = PROBES[i] * share
		var guided := on_road and i > 0
		if _blocked(drive, _pose_ahead(network, car, reach, curvature, guided, error), level):
			var high := reach
			for step in 4:
				var middle := (clear + high) * 0.5
				if _blocked(drive, _pose_ahead(network, car, middle, curvature, guided, error), level): high = middle
				else:
					clear = middle
					level = _level
			return clear
		clear = reach
		level = _level
	return INF


func _pose_ahead(network, car: Node2D, distance: float, curvature: float, guided: bool, error: float) -> Transform2D:
	if guided:
		var lane := _ahead(network, distance)
		return Transform2D(lane.x.angle(), lane.origin + Vector2(-lane.x.y, lane.x.x) * error * exp(-distance / 45.0))
	var turn := curvature * distance
	var chord := Vector2(distance, 0.0)
	if absf(turn) > 0.001: chord = Vector2(sin(turn), 1.0 - cos(turn)) / curvature
	return Transform2D(car.rotation + turn, car.position + chord.rotated(car.rotation))


## Whether the vehicle meets something at this pose, coming from height `level`.
## A ramp it drives up lengthways is a way on, from the side it is a bank.
func _blocked(drive, pose: Transform2D, level: float) -> bool:
	var deck = null
	var bridges = drive.obstacles.bridges
	if not bridges.is_empty():
		deck = bridges.support_at(pose.origin, level)
		if deck != null and drive.support == null:
			var along: Vector2 = drive.obstacles.infrastructure.road_curves[deck.road].sample_baked_with_rotation(deck.offset).x
			if absf(along.dot(pose.x)) < bridges.ENTRY_ALIGN: deck = null
	_level = deck.height if deck != null else 0.0
	return drive.obstacles.contact(pose.origin, pose.get_rotation(), deck, _gates, drive.long_body) != Vector2.ZERO


# --- The slower look around --------------------------------------------------------

func _look_around(drive, network) -> void:
	var world = drive.world
	var at: Vector2 = drive.car.position
	# `FreeDrive` itself knows only the gates right in front of the vehicle.
	_gates.clear()
	for crossing in drive.crossings.crossings:
		var reach: float = crossing.watch + PROBES[-1]
		if crossing.center.distance_squared_to(at) > reach * reach: continue
		if not is_instance_valid(crossing.record.feature) or not is_instance_valid(crossing.record.track): continue
		if world._traffic.crossing_blocked(crossing.record): _gates.append_array(crossing.zones)
	_near.clear()
	for other in world._cars:
		if other != drive.car and is_instance_valid(other) and at.distance_squared_to(other.position) < LEADER_WATCH * LEADER_WATCH: _near.append(other)
	_zebras.clear()
	if engaged and world._walkways != null: _zebras = world._walkways.occupied_road_crossings()
	if last_departed != null and (not is_instance_valid(last_departed) \
			or at.distance_to(drive.bay_pose(last_departed).origin) > BAY_COOLDOWN): last_departed = null
	_bay = null
	_terminal = null
	if not drive.long_body or drive.support != null: return
	var nearest := BAY_REACH
	for feature in world._features:
		if feature == last_departed or feature.kind not in ["bus_stop", "bus_terminal", "warehouse"]: continue
		if feature.road < 0 or not drive._serves(feature): continue
		if feature.kind == "bus_terminal" and feature.BOUNDS.has_point(feature.to_local(at)): _terminal = feature
		if not engaged: continue
		# The open bed of a truck is loaded from either side of the road.
		var distance := _along(network, feature.road, feature.dock_offset, 0 if feature.kind == "warehouse" else feature.direction)
		if distance <= 0.0 or distance >= nearest: continue
		nearest = distance
		_bay = feature


# --- 4: stops and ramps -------------------------------------------------------------

func _bay_cap(drive, network, own: float) -> float:
	_bay_shift = 0.0
	if absf(own) > 0.35: return INF
	var cap := INF
	if is_instance_valid(_terminal):
		# The stand lies across the end of the loop, past the end of the road.
		var bay: Transform2D = drive.bay_pose(_terminal)
		var local: Vector2 = (drive.car.position - bay.origin).rotated(-bay.get_rotation())
		if local.x > 6.0 and absf(local.y) < 45.0: depart(_terminal)
		elif local.length() < BAY_REACH: cap = eased(local.length() - BAY_SETTLE, BAY_SPEED, SOFT_DECEL)
	if not engaged or not is_instance_valid(_bay): return cap
	var right: bool = _bay.kind != "warehouse" or _along(network, _bay.road, _bay.dock_offset, _bay.direction) < INF
	var distance := _along(network, _bay.road, _bay.dock_offset, 0 if _bay.kind == "warehouse" else _bay.direction)
	if distance <= 0.0:
		if _bay.kind != "bus_terminal": depart(_bay)
		return cap
	if distance > BAY_REACH: return cap
	if right and _bay.kind != "bus_terminal": _bay_shift = BAY_SHIFT * smoothstep(BAY_REACH, BAY_REACH * 0.5, distance)
	return minf(cap, eased(distance - BAY_SETTLE, BAY_SPEED, SOFT_DECEL))


# --- 5: lights, zebras and other vehicles ----------------------------------------------

## Whether the vehicle can still stop calmly within `distance`.
static func _can_stop(drive, distance: float) -> bool:
	return drive.drive_speed * drive.drive_speed <= 2.0 * HARD_DECEL * maxf(0.0, distance + 4.0)


## The same stop line as AI traffic; past it, or too late to stop, drive on.
func _signal_line(drive, network) -> float:
	var roads = drive.world._roads
	# Only a light still on the way keeps holding.
	var held_before := _held_signal
	_held_signal = -1
	if roads.signal_nodes.is_empty(): return INF
	for i in _edges.size():
		if _bases[i] > SIGNAL_REACH: break
		var edge: Dictionary = network.edges[_edges[i]]
		var node: int = edge.to if _directions[i] > 0 else edge.from
		var info = roads.signal_nodes.get(node)
		if info == null: continue
		var arm: int = info.lane_to_arm.get(_edges[i] * 2 + (1 if _directions[i] > 0 else 0), -1)
		var aspect: int = drive.world._traffic.signal_aspect(node, arm)
		var held := node == held_before
		if aspect < 0 or aspect == TrafficLights.ASPECT_GREEN: continue
		var trim: float = drive.world._traffic.stop_line_trim(_edges[i], node)
		var line: float = _bases[i] + edge.length - trim - clampf(drive.car.body_half_length() + JUNCTION_CLEAR - trim, 0.0, LONG_LINE)
		# A zebra linked to the light has its own line before it.
		for link in roads.ped_signal_by_node.get(node, []):
			if int(link.get("edge", -1)) != _edges[i]: continue
			var zebra := _zebra_line(drive, network, link.crossing)
			if zebra > -6.0: line = minf(line, zebra)
		if line > SIGNAL_REACH or line < -6.0: continue
		if not held and ((aspect == TrafficLights.ASPECT_YELLOW and line <= YELLOW_GO) or not _can_stop(drive, line)): continue
		_held_signal = node
		return line
	return INF


func _zebra_line(drive, network, crossing: Dictionary) -> float:
	return _along(network, crossing.road, crossing.offset) - float(crossing.get("stop_half", crossing.half)) - drive.car.body_half_length() - 2.0


## Zebras with somebody on them or about to step on them.
func _zebra_line_ahead(drive, network) -> float:
	var nearest := INF
	for crossing in _zebras:
		var line := _zebra_line(drive, network, crossing)
		if line >= -2.0 and line < ZEBRA_REACH: nearest = minf(nearest, line)
	return nearest


## Queue behind a vehicle in front, wait for one crossing right ahead.
func _leader_cap(drive, own: float, curvature: float) -> float:
	var car: Node2D = drive.car
	var half: float = car.body_half_length()
	var raised: bool = not drive.obstacles.bridges.is_empty()
	var follow := engaged and (absf(own) <= OVERRIDE_ANY or _choice > 0.0)
	var cap := INF
	for other in _near:
		if not is_instance_valid(other) or RoadTraffic._detached(other): continue
		var reach: float = LEADER_REACH + half + other.body_half_length()
		if car.position.distance_squared_to(other.position) > reach * reach: continue
		if raised:
			var height: float = drive.obstacles.infrastructure.road_height(other.road, other.offset) if other.road >= 0 else 0.0
			if absf(height - _own_level(drive)) > drive.LEVEL_REACH: continue
		var turned := absf(angle_difference(car.rotation, other.rotation))
		var ahead := -1.0
		var speed := 0.0
		if follow and other.edge >= 0 and other.turn.is_empty():
			# Round a bend the leader is on the same lane, not straight ahead.
			for i in _edges.size():
				if _edges[i] != other.edge or _directions[i] != other.direction: continue
				ahead = _bases[i] + other.progress
				speed = other.speed
				break
		if ahead <= 0.0:
			var local: Vector2 = (other.position - car.position).rotated(-car.rotation)
			if local.x <= 0.0 or absf(local.y - curvature * local.x * local.x * 0.5) > LEADER_LATERAL or turned > PI - LEADER_ANGLE: continue
			ahead = local.x
			speed = other.speed * cos(turned) if turned <= LEADER_ANGLE else 0.0
		if ahead < reach: cap = minf(cap, eased(ahead - half - other.body_half_length() - LEADER_GAP, speed))
	return cap
