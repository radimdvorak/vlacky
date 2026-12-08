extends RefCounted
## Live-play invariants. Every function returns issue dictionaries and never edits the world; only
## `_held_by_stopped` lifts the stopped cars off the road for one traffic query and puts them straight back.
const DEADLOCK_LIMIT := 35.0
## A vehicle that stays inside a STALL_RADIUS circle for STALL_LIMIT seconds of active driving is stuck,
## even when it keeps resetting its own wait (for example by oscillating in a hairpin).
const STALL_LIMIT := 40.0
const STALL_RADIUS := 20.0
const WALK_LIMIT := 35.0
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
## A car stands at the start of its planned turn when it is this close to the place where the traffic starts it.
const STOP_TOLERANCE := 0.01
## The step a car standing in a turn tries on its next frame: one frame of acceleration from rest at 60 fps.
const Station := preload("res://scripts/station.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const TURN_PROBE := RoadCar.ACCEL / 3600.0

var _walking := {}  # Figure instance id -> seconds of continuous walking.
## Completed-walk bookkeeping: the figures that had a walk goal on the previous tick, and the counts for the report.
var _has_goal := {}
var stories := {"walks_started": 0, "arrivals_playground": 0, "arrivals_garden": 0, "arrivals_home": 0, "arrivals_stop": 0, "total_arrivals": 0}
var _anchored := {}  # Road car instance id -> {"at": reference position, "time": seconds kept inside STALL_RADIUS}.
## Road car instance id -> Vector2(seconds of its current wait spent held by a car the child stopped, its
## wait_seconds at the previous tick). Only that held time is play; it stays excused after the child lets
## the car go, while the held car is still pulling away, and the rest of the wait is still judged.
var _held_wait := {}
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
	var issues: Array = []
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
	var issues: Array = []
	var railway_closed := _railway_closed(world)
	if _held_wait.size() > world._cars.size() or _anchored.size() > world._cars.size(): _forget_gone_cars(world)
	for car in world._cars:
		if not is_instance_valid(car): continue
		_checks += 1
		var id: int = car.get_instance_id()
		var active: bool = not car.stopped and car.waiting_stop == null and car.road >= 0 and not world.simulation_paused
		# A car boxed in on an isolated stub cannot physically turn round, so its wait is not a fault.
		var boxed: bool = active and _boxed_in_isolated_stub(world, car)
		var parked_queue: bool = active and (car.wait_seconds > 1.0 or float(_anchored.get(id, {}).get("time", 0.0)) > 1.0) and _queued_behind_stopped(world, car)
		var behind_stopped: bool = active and _stopped_car_near(world, car)
		issues.append_array(_stall(car, id, active and not railway_closed and not boxed and not parked_queue and not behind_stopped, delta))
		if active: longest_wait = maxf(longest_wait, car.wait_seconds)
		var held: Vector2 = _held_wait.get(id, Vector2.ZERO)
		if car.wait_seconds <= 0.0 or car.wait_seconds < held.y: held = Vector2.ZERO
		# The traffic may skip a frame (catch-up limit, a busy pointer): only the wait it really added counts.
		if parked_queue: held.x = minf(car.wait_seconds, held.x + minf(delta, maxf(0.0, car.wait_seconds - held.y)))
		held.y = car.wait_seconds
		if held == Vector2.ZERO: _held_wait.erase(id)
		else: _held_wait[id] = held
		if _reported.get(id, []).has("road_deadlock"): continue
		var unexcused: float = car.wait_seconds - held.x
		if active and unexcused > DEADLOCK_LIMIT and not railway_closed and not boxed and not parked_queue and not world._traffic._on_crossing(car):
			_mark(id, "road_deadlock")
			issues.append(_bad("road_deadlock", "An active road car has waited %.1f s without a railway block" % unexcused, false))
	for item in world._cargo:
		if not is_instance_valid(item) or not figure(item): continue
		_checks += 1
		var id: int = item.get_instance_id()
		_count_walk(item, id)
		if item.is_moving():
			if not _walking.has(id): _walking[id] = {"time": 0.0, "from": item.position, "last": item.position}
			var still: bool = item.position.distance_to(_walking[id].last) < STILL_PX
			_walking[id].last = item.position
			# Standing before a board crossing that a parked train occupies is waiting for the train, not a stuck walk.
			if not (still and _held_by_parked_train(world, item.position)): _walking[id].time += delta
			if _walking[id].time > WALK_LIMIT and not _reported.get(id, []).has("figure_walk_stuck"):
				_mark(id, "figure_walk_stuck")
				var parent: Node = item.get_parent()
				var where := "parent %s" % (parent.name if parent != null else "none")
				var moved: float = item.position.distance_to(_walking[id].from)
				var tween_time: float = item._settle.get_total_elapsed_time() if item._settle != null and item._settle.is_valid() else -1.0
				issues.append(_bad("figure_walk_stuck", "A figure has kept walking for more than %.0f s: %.1f px from the start of this walk, tween %.1f s, at %s, %s, wish '%s'" % [WALK_LIMIT, moved, tween_time, item.position, where, item.wish], false))
		else:
			_walking.erase(id)
	return issues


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
## seconds. Leaving the circle moves the reference; any pause in active driving forgets it.
func _stall(car, id: int, watched: bool, delta: float) -> Array:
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


## A child can stop a car. A closely spaced queue behind it is expected only if
## none of its members can currently pass; an unblocked stall remains a finding.
## The queue also ends at a car that a stopped car holds in its turn (`_held_by_stopped`), such as
## a car turning round at a dead end beside a car stopped in the other lane.
func _queued_behind_stopped(world, car) -> bool:
	var current = car
	var visited := {}
	for i in world._cars.size():
		if current.edge < 0 or visited.has(current): return false
		visited[current] = true
		if _held_by_stopped(world, current): return true
		var next = null
		var distance := INF
		for other in world._cars:
			if not is_instance_valid(other) or other == current or other.road < 0 or other.edge != current.edge or other.direction != current.direction: continue
			if not current.turn.is_empty():
				# Only the same terminal curve establishes an ordering inside a turn.
				if not current.turn.get("terminal", false) or not other.turn.get("terminal", false): continue
				if current.turn.get("points") != other.turn.get("points") or current.turn.get("road") != other.turn.get("road") or current.turn.get("direction") != other.turn.get("direction"): continue
				var turn_gap: float = other.turn.distance - current.turn.distance
				if turn_gap > 0 and turn_gap < distance:
					next = other
					distance = turn_gap
				continue
			# A child may stop a vehicle halfway through its turn at a dead end, or hold one in its turn.
			# Its progress stays where the turn began, so only its order comes from it; the gap is its place.
			if not other.turn.is_empty():
				if not other.stopped and not _held_by_stopped(world, other): continue
				if other.progress < current.progress: continue
				var reach: float = current.position.distance_to(other.position)
				if reach < distance:
					next = other
					distance = reach
				continue
			var gap: float = other.progress - current.progress
			if gap > 0 and gap < distance:
				next = other
				distance = gap
		if next == null: return false
		var near: float = world._traffic.GAP + current.body_half_length() - 8.0 + next.body_half_length() - 8.0 + world._traffic.FOLLOW_MARGIN + 8.0
		if distance > near: return false
		if current.turn.is_empty() and world._traffic._can_pass(current, {"car": next, "distance": distance}): return false
		if next.stopped: return true
		current = next
	return false


## True when a car that a child has stopped is what holds `car` now, judged by the traffic's own tests.
## Before a turn the car stands where the traffic would start it, owns the node, has no leader, and
## only `_maneuver_clear` refuses the plan; inside a turn, `clear_pose` refuses its next small step.
## The same test must pass with the stopped cars lifted off the road (`_detached`), so a stopped car
## beside the path, or any other blocker on it, excuses nothing.
func _held_by_stopped(world, car) -> bool:
	if not is_instance_valid(car) or car.stopped or car.road < 0 or car.edge < 0 or car.edge >= world._roads.network.edges.size(): return false
	var stopped: Array = []
	for other in world._cars:
		if is_instance_valid(other) and other != car and other.stopped and other.road >= 0: stopped.append(other)
	if stopped.is_empty(): return false
	var traffic = world._traffic
	var test: Callable
	if not car.turn.is_empty():
		if car.turn_curve == null: return false
		var at: Transform2D = car.turn_curve.sample_baked_with_rotation(minf(car.turn_curve.get_baked_length(), float(car.turn.get("distance", 0.0)) + TURN_PROBE))
		test = func() -> bool: return traffic.clear_pose(car, at.origin, at.get_rotation(), car.position, car.rotation, false, true)
	else:
		if car.plan.is_empty() or not traffic._leader(car).is_empty(): return false
		var edge: Dictionary = world._roads.network.edges[car.edge]
		var node: int = edge.to if car.direction > 0 else edge.from
		if traffic._owners.get(node) != car or traffic._turn_blocked(car) or traffic._entry_reserved(car.plan): return false
		var stop: float = edge.length - minf(traffic._trim(car.edge, node), maxf(0.0, edge.length - car.progress))
		if car.plan.has("start_progress"): stop = car.plan.start_progress
		if car.progress < stop - STOP_TOLERANCE: return false
		test = func() -> bool: return traffic._maneuver_clear(car, car.plan)
	if test.call(): return false
	# The stopped cars are lifted off the road (`_detached`) for this one query only. It is safe: everything from
	# here to the restore below runs synchronously, with no await and no return in between, so no frame and no
	# other code sees the change. GDScript has no finally; a script error inside the query would abort the
	# whole simulation run anyway, and that run is reported as failed.
	var saved: Array = []
	for other in stopped:
		saved.append([other.road, other.parked_lot])
		other.road = -1
		other.parked_lot = null
	var clear: bool = test.call()
	for i in stopped.size():
		stopped[i].road = saved[i][0]
		stopped[i].parked_lot = saved[i][1]
	return clear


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


func _mark(id: int, code: String) -> void:
	if not _reported.has(id): _reported[id] = []
	_reported[id].append(code)


func _bad(code: String, detail: String, fatal: bool) -> Dictionary:
	return {"code": code, "detail": detail, "fatal": fatal}
