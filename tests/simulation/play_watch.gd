extends RefCounted
## Live-play invariants. Every function returns issue dictionaries and never edits the world; only
## the traffic probes temporarily lift cars or override one automatic crossing's closure.
const DEADLOCK_LIMIT := 35.0
## A vehicle that stays inside a STALL_RADIUS circle for STALL_LIMIT seconds of active driving is stuck,
## even when it keeps resetting its own wait (for example by oscillating in a hairpin).
const STALL_LIMIT := 40.0
const STALL_RADIUS := 20.0
const WALK_LIMIT := 35.0
## A walking figure that has moved at least this far from its last progress anchor is making progress,
## so its no-progress time starts again. An honest walk through a large world may take far longer than
## WALK_LIMIT in total; only a figure that stops making progress is stuck.
const WALK_PROGRESS_PX := 20.0
## A road car within this reach of a car that a child has stopped is queued behind it, also across a junction,
## so its waiting is not a stall. Farther away, a silent stall is still reported.
const STOPPED_CAR_REACH := 220.0
const COORDINATE_LIMIT := 1.0e6
## Closed barrier threshold: a railway crossing with a lowered arm holds road traffic back.
const BARRIER_CLOSED := 0.05
## A figure moving less than this between two watch ticks (about 1.2 px per tick at walking speed) stands still.
const STILL_PX := 0.25
## Reach of a train's cars along the rail from a board crossing: the walkways count a crossing busy within this.
const BOARD_REACH := 72.0
## A figure this close to a board crossing may be waiting for it.
const HOLD_RADIUS := 120.0
## A figure farther than this from the origin has left the world (the constructed worlds stay within a few thousand px).
const OUTSIDE_LIMIT := 50000.0
## A car stands at the start of its planned turn when it is this close to the place where the traffic starts it:
## a car the junction holds stops within 0.5 px of it (`_hold_speed`), as `_free_exit` allows for.
const STOP_TOLERANCE := 0.51
## A train this close to the limit of a shed door it faces stands at that door (as in depot.gd).
const DEPOT_STOP_REACH := 1.0
const Station := preload("res://scripts/station.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const Stats := preload("res://scripts/simulation_stats.gd")
## The step a waiting car tries on its next frame: one frame of acceleration from rest at 60 fps.
const STEP_PROBE := RoadCar.ACCEL / 3600.0
## Only a car that has waited longer than this can join the held set, so the short waits of ordinary
## traffic cost the watch nothing; the first second of a held wait is judged as unexcused.
const HELD_AFTER := 1.0
## The traffic follows a turning car that owns the node ahead only this early in its turn (`_advance`).
const OWNER_FOLLOW := 48.0
## A car this far out in the oncoming lane neither follows nor leads a queue (`_leader`).
const PASS_LANE := -0.6
## A car within this much of its following distance behind a standing car cannot move up to it.
const FOLLOW_SLACK := 1.0

var _walking := {}  # Figure instance id -> seconds of continuous walking.
## Completed-walk bookkeeping: the figures that had a walk goal on the previous tick, and the counts for the report.
var _has_goal := {}
var stories := {"walks_started": 0, "arrivals_playground": 0, "arrivals_garden": 0, "arrivals_home": 0, "arrivals_stop": 0, "total_arrivals": 0}
var _anchored := {}  # Road car instance id -> {"at": reference position, "time": seconds kept inside STALL_RADIUS}.
## Road car instance id -> Vector2(seconds of its current wait spent held by a car the child stopped, its
## wait_seconds at the previous tick). Only that held time is play; it stays excused after the child lets
## the car go, while the held car is still pulling away, and the rest of the wait is still judged.
var _held_wait := {}
## [car, road, parked_lot] of each car a traffic query has lifted off the road; empty between queries.
var _lifted: Array = []
var longest_wait := 0.0  # Longest wait_seconds of an active road car seen by tick(), for the report.
var _reported := {}  # Entity id -> codes already returned, so one fault is one issue.
var _checks := 0


## Number of entity evaluations since the last call, for the run's check count.
func take_checks() -> int:
	var taken := _checks
	_checks = 0
	return taken


## Structural and ownership invariants of the living world: valid references, finite
## positions, and every passenger owned by exactly one vehicle or seat.
func inspect(world) -> Array:
	var issues: Array = _restore_left_lifted()
	# Membership by instance id: `in` on the typed cargo array rejects objects of other scripts.
	var cargo := {}
	for item in world._cargo:
		if not is_instance_valid(item):
			issues.append(_bad("entity_reference", "The cargo list holds a freed object", true))
			continue
		cargo[item.get_instance_id()] = true
		_checks += 1
		if not finite_point(item.position): issues.append(_bad("entity_position", "A figure or crate has a non-finite position", true))
		if figure(item) and item.get_parent() == null: issues.append(_bad("figure_orphan", "A figure in the cargo list has no parent", false))
		if figure(item): issues.append_array(_figure_links(world, item))
	var owners := {}
	for train in world._trains:
		if not is_instance_valid(train):
			issues.append(_bad("entity_reference", "The train list holds a freed object", true))
			continue
		for car in train.cars:
			if not is_instance_valid(car):
				issues.append(_bad("entity_reference", "A train car is freed", true))
				continue
			_checks += 1
			if not finite_point(car.position): issues.append(_bad("entity_position", "A train car has a non-finite position", true))
			issues.append_array(_owned(car.load_item, cargo, owners, "A wagon"))
	for car in world._cars:
		if not is_instance_valid(car):
			issues.append(_bad("entity_reference", "The road car list holds a freed object", true))
			continue
		_checks += 1
		if not finite_point(car.position): issues.append(_bad("entity_position", "A road car has a non-finite position", true))
		# Road car seats are Seat nodes that hold their passenger in `load_item`.
		for seat in car.seats:
			if not is_instance_valid(seat):
				issues.append(_bad("load_reference", "A road car seat is freed", true))
				continue
			issues.append_array(_owned(seat.load_item, cargo, owners, "A road car seat"))
	for boat in world._boats:
		if not is_instance_valid(boat):
			issues.append(_bad("entity_reference", "The boat list holds a freed object", true))
			continue
		_checks += 1
		if not finite_point(boat.position): issues.append(_bad("entity_position", "A boat has a non-finite position", true))
		for seat in boat.seats: issues.append_array(_owned(seat, cargo, owners, "A boat seat"))
	for station in world._stations:
		if not is_instance_valid(station):
			issues.append(_bad("entity_reference", "The station list holds a freed object", true))
			continue
		_checks += 1
		if not finite_point(station.position): issues.append(_bad("entity_position", "A station has a non-finite position", true))
	for feature in world._features:
		if not is_instance_valid(feature):
			issues.append(_bad("entity_reference", "The feature list holds a freed object", true))
			continue
		_checks += 1
		if not finite_point(feature.position): issues.append(_bad("entity_position", "A building or plant has a non-finite position", true))
	return issues


## Per-frame watches: a road car that waits too long without a railway block, and a
## figure that keeps walking too long. Each entity reports its fault once.
func tick(world, delta: float) -> Array:
	var issues: Array = _restore_left_lifted()
	var railway_closed := _railway_closed(world)
	if _held_wait.size() > world._cars.size() or _anchored.size() > world._cars.size(): _forget_gone_cars(world)
	var held_by_child: Dictionary = _held_set(world) if not world.simulation_paused else {}
	var held_by_rail: Dictionary = _held_set(world, true) if not world.simulation_paused and not railway_closed else {}
	for car in world._cars:
		if not is_instance_valid(car): continue
		_checks += 1
		var id: int = car.get_instance_id()
		var active: bool = not car.stopped and car.waiting_stop == null and car.road >= 0 and not world.simulation_paused
		# A car boxed in on an isolated stub cannot physically turn round, so its wait is not a fault.
		var boxed: bool = active and _boxed_in_isolated_stub(world, car)
		var parked_queue: bool = active and held_by_child.has(car)
		var rail_queue: bool = active and held_by_rail.has(car)
		var behind_stopped: bool = active and _stopped_car_near(world, car)
		var child_train_block: bool = active and car.wait_seconds > HELD_AFTER and _blocked_by_stopped_train(world, car)
		var rail_blocked: bool = railway_closed or rail_queue
		issues.append_array(_stall(car, id, active and not rail_blocked and not boxed, delta, parked_queue or behind_stopped or child_train_block))
		if active: longest_wait = maxf(longest_wait, car.wait_seconds)
		var held: Vector2 = _held_wait.get(id, Vector2.ZERO)
		if car.wait_seconds <= 0.0 or car.wait_seconds < held.y: held = Vector2.ZERO
		# The traffic may skip a frame (catch-up limit, a busy pointer): only the wait it really added counts.
		if parked_queue or rail_queue or child_train_block: held.x = minf(car.wait_seconds, held.x + minf(delta, maxf(0.0, car.wait_seconds - held.y)))
		held.y = car.wait_seconds
		if held == Vector2.ZERO: _held_wait.erase(id)
		else: _held_wait[id] = held
		if _reported.get(id, []).has("road_deadlock"): continue
		var unexcused: float = car.wait_seconds - held.x
		if active and unexcused > DEADLOCK_LIMIT and not rail_blocked and not boxed and not parked_queue and not world._traffic._on_crossing(car):
			_mark(id, "road_deadlock")
			issues.append(_bad("road_deadlock", "An active road car has waited %.1f s without a railway block" % unexcused, false))
	for item in world._cargo:
		if not is_instance_valid(item) or not figure(item): continue
		_checks += 1
		var id: int = item.get_instance_id()
		_count_walk(item, id)
		issues.append_array(_figure_walk(world, item, id, delta))
	return issues


## A moving figure is stuck only when it makes no progress: `time` counts the seconds since it last
## moved WALK_PROGRESS_PX from its anchor, so a long honest walk (more than WALK_LIMIT seconds in all,
## in a large world) is not reported, while a figure walking against an obstacle or pacing in place is.
## Standing before a board crossing that a parked train occupies is waiting for the train, not stuck.
func _figure_walk(world, item, id: int, delta: float) -> Array:
	if not item.is_moving():
		_walking.erase(id)
		return []
	if not _walking.has(id): _walking[id] = {"time": 0.0, "from": item.position, "anchor": item.position, "last": item.position}
	var walk: Dictionary = _walking[id]
	var still: bool = item.position.distance_to(walk.last) < STILL_PX
	walk.last = item.position
	if item.position.distance_to(walk.anchor) >= WALK_PROGRESS_PX:
		walk.anchor = item.position
		walk.time = 0.0
	elif not (still and _held_by_parked_train(world, item.position)):
		walk.time += delta
	if walk.time <= WALK_LIMIT or _reported.get(id, []).has("figure_walk_stuck"): return []
	_mark(id, "figure_walk_stuck")
	var parent: Node = item.get_parent()
	var where := "parent %s" % (parent.name if parent != null else "none")
	var moved: float = item.position.distance_to(walk.from)
	var tween_time: float = item._settle.get_total_elapsed_time() if item._settle != null and item._settle.is_valid() else -1.0
	return [_bad("figure_walk_stuck", "A figure has made no progress for more than %.0f s of walking: %.1f px from the start of this walk, tween %.1f s, at %s, %s, wish '%s'" % [WALK_LIMIT, moved, tween_time, item.position, where, item.wish], false)]


## True when a stopped train has its cars on the board crossing near `point`.
static func _held_by_parked_train(world, point: Vector2) -> bool:
	if world._walkways == null: return false
	for crossing in world._walkways.crossings.rails:
		if point.distance_to(crossing.point) > HOLD_RADIUS: continue
		for train in world._trains:
			if not is_instance_valid(train) or not train.is_stopped(): continue
			for at in train.car_locations():
				if at.track != crossing.track: continue
				var gap: float = absf(at.offset - crossing.track_offset)
				if crossing.track.closed: gap = minf(gap, crossing.track.length() - gap)
				if gap < BOARD_REACH: return true
	return false


## The links of a figure: its house and its destination must be live places of the world (a freed or removed
## one is a finding, since a removal clears them), and a figure far outside the world is a finding too.
func _figure_links(world, item) -> Array:
	var issues: Array = []
	_checks += 1
	if absf(item.position.x) > OUTSIDE_LIMIT or absf(item.position.y) > OUTSIDE_LIMIT:
		issues.append(_bad("figure_outside_world", "A figure stands %.0f px from the origin" % item.position.length(), false))
	# A freed object compares equal to null, so a freed link is told apart by its type, as in `_owned`.
	var home = item.home
	if typeof(home) != TYPE_NIL and not is_instance_valid(home):
		issues.append(_bad("figure_home_freed", "A figure keeps a home that has been freed", false))
	elif is_instance_valid(home) and not _listed(world._features, home):
		issues.append(_bad("figure_home_gone", "A figure's home is no longer a place of the world", false))
	var trip = item.trip_to
	if typeof(trip) != TYPE_NIL and not is_instance_valid(trip):
		issues.append(_bad("figure_trip_freed", "A figure keeps a destination that has been freed", false))
	elif is_instance_valid(trip) and not (_listed(world._stations, trip) or _listed(world._features, trip)):
		issues.append(_bad("figure_trip_gone", "A figure's destination is no longer a place of the world", false))
	return issues


## Whether a node is in a list of the world; freed entries are skipped, so the comparison never touches them.
static func _listed(list: Array, node) -> bool:
	for entry in list:
		if is_instance_valid(entry) and entry == node: return true
	return false


## Counts walks as they begin and end. A figure whose walk goal appears has started one; when the goal
## goes, the walk has ended, and it counts as an arrival only if the figure now stands in a place (a
## station, a house, a playground, a garden or a bus stop). An interrupted walk leaves the figure outside.
func _count_walk(item, id: int) -> void:
	var walking: bool = not item.walk_goal.is_empty()
	if walking and not _has_goal.has(id):
		_has_goal[id] = true
		stories.walks_started += 1
	elif not walking and _has_goal.has(id):
		_has_goal.erase(id)
		var place = item.get_parent()
		if place is Station: stories.arrivals_stop += 1
		elif place == null: return
		elif place.has_method("is_house") and place.is_house(): stories.arrivals_home += 1
		elif place.get("kind") == "playground": stories.arrivals_playground += 1
		elif place.get("kind") == "garden": stories.arrivals_garden += 1
		elif place.get("kind") == "bus_stop": stories.arrivals_stop += 1
		else: return
		stories.total_arrivals += 1


## The completed-walk counts since the last call. The test adds them up, because a save and reload makes a new watch.
func take_stories() -> Dictionary:
	var taken := stories.duplicate()
	for key in stories: stories[key] = 0
	return taken


static func figure(item) -> bool:
	return is_instance_valid(item) and "character_kind" in item and not item.character_kind.is_empty()


static func finite_point(point) -> bool:
	return point is Vector2 and point.is_finite() and absf(point.x) < COORDINATE_LIMIT and absf(point.y) < COORDINATE_LIMIT


## Equality with a tolerance for numbers, used for geometry and pose comparisons.
static func same(a, b) -> bool:
	if (a is float or a is int) and (b is float or b is int): return absf(float(a) - float(b)) <= 0.01
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for i in a.size():
			if not same(a[i], b[i]): return false
		return true
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size(): return false
		for key in a:
			if not b.has(key) or not same(a[key], b[key]): return false
		return true
	return a == b


## Silent stall: an active car that stays inside STALL_RADIUS of its reference position for STALL_LIMIT
## seconds. Leaving the circle moves the reference; any pause in active driving forgets it. While a car
## the child stopped holds it (`excused`), the time stands still but the reference stays, so a car that
## touches the held set for a moment does not start its count again.
func _stall(car, id: int, watched: bool, delta: float, excused := false) -> Array:
	# The detail names the car's place, so a finding can be read without opening the state file.
	if not watched:
		_anchored.erase(id)
		return []
	if not _anchored.has(id): _anchored[id] = {"at": car.position, "time": 0.0}
	var anchor: Dictionary = _anchored[id]
	if car.position.distance_to(anchor.at) > STALL_RADIUS:
		anchor.at = car.position
		anchor.time = 0.0
		return []
	if excused: return []
	anchor.time += delta
	if anchor.time > STALL_LIMIT and not _reported.get(id, []).has("car_stalled"):
		_mark(id, "car_stalled")
		var where := "road %d, offset %.1f, at (%.1f, %.1f), rotation %.3f, %s, %s" % [car.road, car.offset, car.position.x, car.position.y, car.rotation, "turning" if not car.turn.is_empty() else "driving straight", car.kind]
		return [_bad("car_stalled", "An active road car has stayed within %.0f px for %.1f s of driving (%s)" % [STALL_RADIUS, anchor.time, where], false)]
	return []


## Whether a road car that a child has stopped stands within STOPPED_CAR_REACH of `car`.
func _stopped_car_near(world, car) -> bool:
	for other in world._cars:
		if not is_instance_valid(other) or other == car or not other.stopped or other.road < 0: continue
		if other.position.distance_to(car.position) < STOPPED_CAR_REACH: return true
	return false


## True only for a car on an isolated stub: one road edge whose two ends both have a single port (no junction),
## where the cars on it, with their lengths and the turn gap, are longer than the edge. Such cars cannot turn
## round without overlapping, so their waiting is physical. Junctions, merges, hairpins and long streets return false.
func _boxed_in_isolated_stub(world, car) -> bool:
	var network = world._roads.network
	if car.edge < 0 or car.edge >= network.edges.size(): return false
	var edge: Dictionary = network.edges[car.edge]
	for node_id in [edge.from, edge.to]:
		var node: Dictionary = network.nodes[node_id]
		if node.ports.size() != 1: return false
	var count := 0
	var needed: float = world._traffic.TURN_GAP
	for other in world._cars:
		if not is_instance_valid(other) or other.road < 0 or other.edge != car.edge: continue
		count += 1
		needed += 2.0 * other.body_half_length()
	return count >= 2 and needed > edge.length


## Grow a waiting chain from explicitly stopped cars or from cars denied entry
## by an occupied automatic railway crossing. Each round uses the previous
## round's set so vehicle order does not affect the result. A car joins only
## when the traffic checks attribute its wait to that set.
##
## Known limits of the stopped-car chain: a car at a junction whose planned turn the held cars block may still find another
## free exit through `_free_exit` after a few seconds; until it does, its wait counts as held. And a
## car at its line that nobody's node it may take because a railway block starts within 8 px beyond
## the line, closed only by held cars on its far side, is not held (`_freed_by` needs an owner): its
## long wait is reported though the child causes it.
func _held_set(world, automatic_rail := false) -> Dictionary:
	var held := {}
	if automatic_rail and (world._trains.is_empty() or world._traffic.blocks().is_empty()): return held
	var candidates: Array = []
	var edge_count: int = world._roads.network.edges.size()
	var minimum_wait := 0.0 if automatic_rail else HELD_AFTER
	for car in world._cars:
		if not is_instance_valid(car) or car.road < 0: continue
		if car.stopped:
			if not automatic_rail: held[car] = true
		# A bus that has finished its dwell at a stop drives on like any car and can join a queue.
		elif car.wait_seconds > minimum_wait and car.edge >= 0 and car.edge < edge_count and car.loading_holds == 0 and (car.waiting_stop == null or car.dwell_remaining <= 0.0):
			if automatic_rail and _occupied_automatic_gate(world, car) != null: held[car] = true
			else: candidates.append(car)
	if held.is_empty() or candidates.is_empty(): return held
	var counters: Dictionary = Stats.snapshot()
	var caused_by := _held_by_rail if automatic_rail else _held_by
	for _pass in candidates.size():
		var joined: Array = []
		for car in candidates:
			if not held.has(car) and caused_by.call(world, car, held): joined.append(car)
		if joined.is_empty(): break
		for car in joined: held[car] = true
	Stats.restore(counters)
	return held


## Whether a child's stop holds `car`, directly or through other waiting cars (see `_held_set`).
func _queued_behind_stopped(world, car) -> bool:
	return not car.stopped and _held_set(world).has(car)


## A queue from an automatic crossing extends only through the game's immediate
## lane leader. Lift just that leader so other obstacles remain in the probe.
func _held_by_rail(world, car, held: Dictionary) -> bool:
	var traffic = world._traffic
	var lead: Dictionary = traffic._leader(car)
	if lead.is_empty() or not held.has(lead.car): return false
	var leader: Node2D = lead.car
	if lead.distance > _follow_gap(traffic, car, leader) + FOLLOW_SLACK: return false
	if not _rail_lane_available(world, car, false) or traffic._crossing_limit(car, STEP_PROBE) >= 0.0: return false
	return _clear_with_lifted(car, {leader: true}, func() -> bool: return _lane_step_free(world, car))


## Whether the held cars, and nothing else, keep `car` waiting. A car in a turn is held when its next
## small step is refused now and allowed with the held cars lifted. A car at the start of its turn
## can only start the turn, so `_freed_by` judges it. Before that line a car is held when it stands
## before a railway block or queues close behind a held car (`_queued_on`), and with the held cars
## lifted it could move on in its lane (`_lane_step_free`). A walker on a zebra ahead holds it on its own.
func _held_by(world, car, held: Dictionary) -> bool:
	var traffic = world._traffic
	if not car.turn.is_empty():
		if car.turn_curve == null: return false
		var at: Transform2D = car.turn_curve.sample_baked_with_rotation(minf(car.turn_curve.get_baked_length(), float(car.turn.get("distance", 0.0)) + STEP_PROBE))
		var turn_step := func() -> bool: return traffic.clear_pose(car, at.origin, at.get_rotation(), car.position, car.rotation, false, true)
		return not turn_step.call() and _clear_with_lifted(car, held, turn_step)
	if car.lane_mix <= PASS_LANE: return false
	if not traffic._pedestrian_by_road.is_empty():
		var walker: float = traffic._pedestrian_limit(car, 180.0)
		if walker >= 0.0 and walker <= 0.5: return false
	if car.progress >= _turn_start(world, car) - STOP_TOLERANCE: return _freed_by(world, car, held)
	var railway: float = traffic._crossing_limit(car, 1.0)
	if (railway >= 0.0 and railway <= STEP_PROBE) or _queued_on(world, car, held):
		return _clear_with_lifted(car, held, func() -> bool: return _lane_step_free(world, car))
	return false


## Where the traffic stops `car` in its lane to start the turn at the node ahead.
func _turn_start(world, car) -> float:
	if car.plan.has("start_progress"): return car.plan.start_progress
	var edge: Dictionary = world._roads.network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	return edge.length - minf(world._traffic._trim(car.edge, node), maxf(0.0, edge.length - car.progress))


## The traffic's following distance of `car` behind `other`.
static func _follow_gap(traffic, car, other) -> float:
	return traffic.GAP + car.body_half_length() - 8.0 + other.body_half_length() - 8.0 + traffic.FOLLOW_MARGIN


## Whether `car` could move on in its lane now, as the traffic moves it: no closed railway block just
## ahead, no standing car right in front (the leader, or the turning car that owns the node ahead), and
## its next small step clear of every car.
func _lane_step_free(world, car) -> bool:
	var traffic = world._traffic
	var limit: float = traffic._crossing_limit(car, 1.0)
	if limit >= 0.0 and limit <= STEP_PROBE: return false
	var lead: Dictionary = traffic._leader(car)
	if not lead.is_empty():
		if lead.distance <= _follow_gap(traffic, car, lead.car) + FOLLOW_SLACK: return false
	else:
		var edge: Dictionary = world._roads.network.edges[car.edge]
		var owner = traffic._owners.get(edge.to if car.direction > 0 else edge.from)
		if owner != null and is_instance_valid(owner) and owner != car and owner.road >= 0 and not owner.turn.is_empty() and owner.edge == car.edge and owner.direction == car.direction and float(owner.turn.get("distance", INF)) < OWNER_FOLLOW and car.position.distance_to(owner.position) <= _follow_gap(traffic, car, owner) + FOLLOW_SLACK: return false
	var ahead: Vector2 = car.position + Vector2.from_angle(car.rotation) * STEP_PROBE
	return traffic.clear_pose(car, ahead, car.rotation, car.position, car.rotation, true, true)


## A close queue behind a held car, as the traffic follows: the nearest car ahead in the same lane
## within the leader reach, or else the turning car that owns the node ahead while it is early in its
## turn and in front of `car`. That car is held, stands within the following distance, and `car`
## cannot pass it. A car out in the oncoming lane is no part of a queue.
func _queued_on(world, car, held: Dictionary) -> bool:
	var traffic = world._traffic
	var edge: Dictionary = world._roads.network.edges[car.edge]
	var owner = traffic._owners.get(edge.to if car.direction > 0 else edge.from)
	var heading := Vector2.from_angle(car.rotation)
	var next = null
	var distance: float = traffic.LEAD_REACH
	var turning = null
	var turning_distance := INF
	for other in world._cars:
		if not is_instance_valid(other) or other == car or other.road < 0 or other.edge != car.edge or other.direction != car.direction or other.lane_mix <= PASS_LANE: continue
		if not other.turn.is_empty():
			if other != owner or float(other.turn.get("distance", INF)) >= OWNER_FOLLOW or (other.position - car.position).dot(heading) <= 0.0: continue
			turning = other
			turning_distance = car.position.distance_to(other.position)
			continue
		var gap: float = other.progress - car.progress
		if gap > 0 and gap < distance:
			next = other
			distance = gap
	# Like the traffic, follow the turning owner only when no car in the lane leads.
	if next == null:
		next = turning
		distance = turning_distance
	if next == null or not held.has(next): return false
	if distance > _follow_gap(traffic, car, next) + 8.0: return false
	# Only a car overtakes; a bus always stays behind.
	return car.kind != "car" or not traffic._can_pass(car, {"car": next, "distance": distance})


## Whether the held cars keep `car` at the start of its turn, judged by the traffic's own gate: the car
## stands where the traffic would start it, has no leader, and the node ahead is its own or a held
## car's. The gate (crossing, `_turn_blocked`, `_entry_reserved`, `_maneuver_clear`) then refuses the
## plan now and lets it through with the held cars lifted. If the gate lets it through now, only a held
## owner in its turn keeps the car there: `_free_exit` takes the node from any other waiting owner, and
## the traffic releases the node of a car the child stops before its turn.
func _freed_by(world, car, held: Dictionary) -> bool:
	var traffic = world._traffic
	if car.plan.is_empty(): return false
	var edge: Dictionary = world._roads.network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	var owner = traffic._owners.get(node)
	var owner_held: bool = owner != car and owner != null and is_instance_valid(owner) and held.has(owner)
	if owner != car and not owner_held: return false
	var trim: float = minf(traffic._trim(car.edge, node), maxf(0.0, edge.length - car.progress))
	if car.progress < _turn_start(world, car) - STOP_TOLERANCE or not traffic._leader(car).is_empty(): return false
	var gate := func() -> bool:
		var limit: float = traffic._crossing_limit(car, maxf(trim, 8.0) + 1.0)
		if limit >= 0.0 and limit <= trim: return false
		return not traffic._turn_blocked(car) and not traffic._entry_reserved(car.plan) and traffic._maneuver_clear(car, car.plan)
	if gate.call(): return owner_held and not owner.turn.is_empty()
	return _clear_with_lifted(car, held, gate)


## Runs `test` with all held cars lifted off the road (`_detached`, which the traffic skips) and puts
## them back. The held set is small, and a held turning car reserves its whole curve, so no car is
## left out by distance. Everything between the lift and the restore runs synchronously, with no await
## and no return in between. The result is read untyped, so a query that fails with a script error
## (it returns null) still reaches the restore; a query aborted some other way leaves `_lifted`
## filled, and the next `tick` or `inspect` restores the cars and reports it.
func _clear_with_lifted(car, held: Dictionary, test: Callable) -> bool:
	for other in held:
		if other != car and is_instance_valid(other) and other.road >= 0: _lifted.append([other, other.road, other.parked_lot])
	if _lifted.is_empty(): return false
	for entry in _lifted:
		entry[0].road = -1
		entry[0].parked_lot = null
	var result = test.call()
	_restore_lifted()
	return result == true


## Puts every lifted car back on its road.
func _restore_lifted() -> void:
	for entry in _lifted:
		if is_instance_valid(entry[0]):
			entry[0].road = entry[1]
			entry[0].parked_lot = entry[2]
	_lifted.clear()


## A query that never reached its restore left cars lifted: put them back and report it.
func _restore_left_lifted() -> Array:
	if _lifted.is_empty(): return []
	_restore_lifted()
	return [_bad("watch_lifted", "A traffic query of the watch left road cars lifted off the road", true)]


## Drops the bookkeeping of road cars that have left the world.
func _forget_gone_cars(world) -> void:
	var live := {}
	for car in world._cars:
		if is_instance_valid(car): live[car.get_instance_id()] = true
	for book in [_held_wait, _anchored]:
		for id in book.keys():
			if not live.has(id): book.erase(id)


func _owned(item, cargo: Dictionary, owners: Dictionary, place: String) -> Array:
	# A freed object compares equal to null in GDScript, so the empty seat is told apart by type.
	if typeof(item) == TYPE_NIL: return []
	_checks += 1
	if not is_instance_valid(item): return [_bad("load_reference", "%s holds a freed passenger" % place, true)]
	var id: int = item.get_instance_id()
	if not cargo.has(id): return [_bad("load_foreign", "%s holds a passenger that is not in the world" % place, false)]
	if owners.has(id): return [_bad("load_duplicate", "%s holds a passenger that another seat already holds" % place, false)]
	owners[id] = place
	return []


func _railway_closed(world) -> bool:
	for feature in world._features:
		if is_instance_valid(feature) and feature.kind == "crossing" and feature.barrier > BARRIER_CLOSED: return true
	return false


## Identify the automatic gate that alone denies this car entry to the railway.
## The play step does not animate its arms. Use live rail occupancy and ask the
## normal admission and lane checks with just this gate's closure removed.
func _occupied_automatic_gate(world, car) -> Node2D:
	var traffic = world._traffic
	if not car.waiting or car.wait_seconds <= 0.0 or car.edge < 0 or car.edge >= world._roads.network.edges.size() or not car.turn.is_empty(): return null
	if world._trains.is_empty() or traffic.blocks().is_empty(): return null
	if car.speed_scale <= 0.0 or car.dwell_remaining > 0.0 or car.loading_holds > 0 or car.crossing_retreat: return null
	var counters: Dictionary = Stats.snapshot()
	var gate := _admission_gate(world, car)
	Stats.restore(counters)
	return gate


func _admission_gate(world, car) -> Node2D:
	var traffic = world._traffic
	var entry: float = traffic._crossing_limit(car, STEP_PROBE)
	if entry < 0.0 or entry > STEP_PROBE or not _rail_lane_available(world, car, traffic._leader(car).is_empty()): return null
	for block in traffic.blocks():
		if block.road != car.road: continue
		for crossing in block.crossings:
			var gate: Node2D = crossing.feature
			if not is_instance_valid(gate) or not gate.automatic_crossing: continue
			var occupying: Array = world._trains.filter(func(train): return is_instance_valid(train) and traffic._train_spans(train, crossing))
			if occupying.is_empty() or not occupying.all(_is_child_stopped_train): continue
			var original_memo = traffic._closed_memo
			traffic._closed_memo = {gate: false}
			var free := _lane_step_free(world, car)
			traffic._closed_memo = original_memo
			if free: return gate
	return null


## Whether the child's stop holds this train. The game sets `stopped` as well for
## a station stop, the timed wait at the end of a track and an engine shed: inside
## it (`garage`), or in front of its closed door or a shed already taken, where
## `garage` is still null and only the shed's own limit tells. is_stopped() would
## also include editing and loading holds.
## Known limit: a child's own stop within DEPOT_STOP_REACH of a closed shed door counts as the shed's.
func _is_child_stopped_train(train) -> bool:
	if not train.stopped or train._waiting_station != null or train._end_waiting or train.garage != null: return false
	var gate: Dictionary = train._gate_ahead()
	return gate.is_empty() or gate.distance >= DEPOT_STOP_REACH


## Whether `car`'s next forward step is refused solely by the body of a train
## stopped by the child (no station wait, no end wait). Never excuses a vehicle
## at a junction stop line (which may have another exit), one blocked by another
## vehicle, or one blocked by a moving/held/station/end-waiting/depot train.
func _blocked_by_stopped_train(world, car) -> bool:
	if world._trains.is_empty() or car.edge < 0 or car.edge >= world._roads.network.edges.size(): return false
	if car.speed_scale <= 0.0 or car.dwell_remaining > 0.0 or car.loading_holds > 0 or car.crossing_retreat: return false
	var traffic = world._traffic
	var next_pos: Vector2
	var next_rot: float
	if not car.turn.is_empty():
		if car.turn_curve == null: return false
		var at: Transform2D = car.turn_curve.sample_baked_with_rotation(minf(car.turn_curve.get_baked_length(), float(car.turn.get("distance", 0.0)) + STEP_PROBE))
		next_pos = at.origin
		next_rot = at.get_rotation()
	else:
		if car.progress >= _turn_start(world, car) - STOP_TOLERANCE: return false
		next_pos = car.position + Vector2.from_angle(car.rotation) * STEP_PROBE
		next_rot = car.rotation
	var counters: Dictionary = Stats.snapshot()
	var gap: float = traffic.TURN_GAP if not car.turn.is_empty() else traffic.GAP
	var blocked := false
	if traffic.clear_cars(car, next_pos, next_rot, gap, car.position, car.rotation, true, car.turn.is_empty(), true):
		for train in world._trains:
			if not is_instance_valid(train): continue
			if traffic._crossing_body_clear(next_pos, next_rot, train, car, car.position, car.rotation): continue
			if not _is_child_stopped_train(train):
				blocked = false
				break
			blocked = true
	Stats.restore(counters)
	return blocked


## Reject an independent reason the car cannot take a forward lane step.
func _rail_lane_available(world, car, first_in_lane: bool) -> bool:
	if not car.waiting or not car.turn.is_empty() or car.lane_mix <= PASS_LANE or car.junction_held or car.crossing_retreat: return false
	if car.speed_scale <= 0.0 or car.dwell_remaining > 0.0 or car.loading_holds > 0: return false
	if car.progress >= _turn_start(world, car) - STOP_TOLERANCE: return false
	var traffic = world._traffic
	var walker: float = traffic._pedestrian_limit(car, 180.0)
	if walker >= 0.0 and walker <= 0.5: return false
	var zebra_signal: float = traffic._ped_signal_limit(car, first_in_lane)
	if zebra_signal >= 0.0 and zebra_signal <= 0.5: return false
	if car.kind == "bus":
		var stop: Dictionary = traffic._next_bus_stop(car)
		if not stop.is_empty() and stop.distance <= STEP_PROBE: return false
	return true


func _mark(id: int, code: String) -> void:
	if not _reported.has(id): _reported[id] = []
	_reported[id].append(code)


func _bad(code: String, detail: String, fatal: bool) -> Dictionary:
	return {"code": code, "detail": detail, "fatal": fatal}
