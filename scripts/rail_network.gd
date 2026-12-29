extends RefCounted
## Directed ports subdivide drawn curves into graph edges without changing their shape.
const Stats := preload("res://scripts/simulation_stats.gd")
## Bumped by every switch change and graph refresh; cached routes compare it.
static var revision := 0
## Inside this distance a self-driving train only flips a switch when
## the proposed route meets no road crossing within the gates'
## look-ahead (see _route_crossing_near); further out the flip is
## always early enough for the gates behind the switch.
const AUTO_FLIP_MIN_DISTANCE := 280.0
## How far a station stop keeps from the points; well above their contact.
const STOP_CLEARANCE := 0.02
var world


func refresh() -> void:
	revision += 1
	for junction in world._switches:
		junction.active = true
		for port in junction.ports:
			var old_tangent: Vector2 = port.get("tangent", Vector2.RIGHT)
			var track = port.track
			var origin = port.get("origin", track)
			if track == null or track not in world._tracks or track.curve.sample_baked(track.curve.get_closest_offset(junction.position)).distance_to(junction.position) > 4.0:
				track = null
				var best := 4.0
				for candidate in world._tracks:
					if origin == null or (candidate != origin and origin not in candidate.sources and port.track not in candidate.sources): continue
					var at: float = candidate.curve.get_closest_offset(junction.position)
					if candidate.curve.sample_baked(at).distance_to(junction.position) < best:
						best = candidate.curve.sample_baked(at).distance_to(junction.position)
						track = candidate
			if track == null:
				# Keep origin/tangent for undo or a later reconnection, but never
				# serialize a stale offset on a shortened or removed live rail.
				port.track = null
				port.offset = 0.0
				junction.active = false
				continue
			var offset: float = track.curve.get_closest_offset(junction.position)
			if track.curve.sample_baked(offset).distance_to(junction.position) > 4:
				port.track = null
				port.offset = 0.0
				junction.active = false
				continue
			var tangent: Vector2 = track.curve.sample_baked_with_rotation(offset).x
			port.track = track
			port.offset = offset
			port.direction = 1.0 if tangent.dot(old_tangent) >= 0 else -1.0
			port.tangent = tangent * port.direction
		junction.queue_redraw()


func limits(train) -> Vector2:
	var low: float = train.car_span() if train.facing > 0 else 0.0
	var high: float = train._length - train.car_span() if train.facing < 0 else train._length
	if train.track.closed: return Vector2(0, train._length)
	for junction in world._switches:
		if not junction.active: continue
		for port in junction.ports:
			if port.track != train.track: continue
			if port.offset < 0.1: low = 0
			if port.offset > train._length - 0.1: high = train._length
	return Vector2(low, high)


## A switch within 0.001 of `offset` counts as already behind. Only a leading
## locomotive asks with `contact`: standing exactly at the points it still has
## to cross them, as the walk back to its wagons does not find them yet.
func _next(track, offset: float, direction: float, contact := false) -> Dictionary:
	Stats.junction_scans += 1
	var nearest: Dictionary = {}
	var best := INF
	for junction in world._switches:
		if not junction.active: continue
		for i in junction.ports.size():
			var port: Dictionary = junction.ports[i]
			if port.track != track or port.direction != -direction: continue
			var distance: float = (port.offset - offset) * direction
			if (distance > 0.001 or (contact and distance >= -0.001)) and distance < best:
				best = distance
				nearest = {"node": junction, "entry": i, "distance": distance, "offset": port.offset}
	return nearest


func _exit(junction, entry: int, choices: Dictionary, remember: bool) -> int:
	if not remember and choices.has(junction) and choices[junction].has(entry): return choices[junction][entry]
	var exit_port: int = 1 - entry if junction.ports.size() == 2 else (junction.selected if entry == 0 else 0)
	if remember:
		if not choices.has(junction): choices[junction] = {}
		choices[junction][entry] = exit_port
		choices[junction][exit_port] = entry
	return exit_port


## The leading wagons of a wagons-first train move on by `distance`: every
## switch they enter from the stem takes the live `selected` as this train's
## choice, and that is the passage event. Same path and same contact rule as
## `walk()`, so event and placement agree; a switch already under the
## formation keeps its choice, also when a tiny loop leads into it again.
## Call right before the head really moves, never from a query.
func enter_switches(train, distance: float) -> void:
	if train.cars.size() < 2 or train._dir == train.facing or world._switches.is_empty(): return
	var track = train.track
	var offset: float = train._head
	var direction: float = train._dir
	var span: float = train.car_span()
	var traveled := 0.0
	var under: Array = []
	for iteration in 128:
		var next := _next(track, offset, direction)
		var boundary: float = track.length() if direction > 0 else 0.0
		if not next.is_empty(): boundary = next.offset
		traveled += absf(boundary - offset)
		if span + distance <= traveled + 0.001: return
		if next.is_empty():
			if not track.closed: return
			offset = 0.002 if direction > 0 else track.length() - 0.002
			continue
		if next.entry == 0 and next.node.is_switch():
			if span <= traveled + 0.001:
				if next.node not in under:
					if not train._route_choices.has(next.node): train._route_choices[next.node] = {}
					train._route_choices[next.node][0] = next.node.selected
				_record_passage(next.node, train._route_choices[next.node][0])
			under.append(next.node)
		var out: Dictionary = next.node.ports[_exit(next.node, next.entry, train._route_choices, false)]
		track = out.track
		direction = out.direction
		offset = out.offset + direction * 0.002


## A station stop never lies on the points themselves, where it is open which
## side of the switch the locomotive stands on: it moves a hair towards the
## wagons, or the other way where the rail ends.
func stop_clear_of_points(train, stop: float) -> float:
	for junction in world._switches:
		if not junction.active: continue
		for port in junction.ports:
			if port.track != train.track: continue
			var gap: float = absf(port.offset - stop)
			if train.track.closed: gap = minf(gap, train.track.length() - gap)
			if gap >= STOP_CLEARANCE: continue
			var clear: float = port.offset - train.facing * STOP_CLEARANCE
			if train.track.closed: return fposmod(clear, train.track.length())
			if clear < train._min_head or clear > train._max_head:
				clear = port.offset + train.facing * STOP_CLEARANCE
			return clear
	return stop


## The last bit to a station stop `distance` ahead on this rail. True when the
## caller can set the head there; false when a switch before the stop led the
## train onto another rail, so it drives on.
func reach_stop(train, stop: float, distance: float) -> bool:
	var next := _next(train.track, train._head, train._dir, train.cars.size() < 2 or train._dir == train.facing)
	var rest: float = (train._length - train._head) if train._dir > 0 else train._head
	var wraps: bool = train.track.closed and distance > rest
	if not wraps and (next.is_empty() or (next.offset - train._head) * train._dir >= distance):
		enter_switches(train, distance)
		return true
	var rail = train.track
	move_head(train, distance)
	var gap: float = absf(train._head - stop)
	if train.track == rail and train.track.closed: gap = minf(gap, train._length - gap)
	return train.track == rail and not train.stopped and gap < STOP_CLEARANCE


func _record_passage(junction, exit_port: int) -> void:
	junction.last_taken = exit_port
	junction.by_hand = false


func walk(track, offset: float, distance: float, choices: Dictionary, follow_selection := false) -> Dictionary:
	Stats.rail_walks += 1
	var direction := 1.0 if distance >= 0 else -1.0
	var remaining := absf(distance)
	for iteration in 128:
		var next := _next(track, offset, direction)
		var boundary: float = track.length() if direction > 0 else 0.0
		if not next.is_empty(): boundary = next.offset
		var available: float = absf(boundary - offset)
		if next.is_empty() and track.closed and remaining > available + 0.001:
			remaining -= available
			offset = 0.002 if direction > 0 else track.length() - 0.002
			continue
		if remaining <= available + 0.001 or next.is_empty():
			offset = clampf(offset + direction * remaining, 0, track.length())
			return {"track": track, "offset": offset, "direction": direction, "position": track.curve.sample_baked(offset), "overflow": maxf(0, remaining - available) if next.is_empty() else 0.0}
		remaining -= available
		var out: Dictionary = next.node.ports[_exit(next.node, next.entry, choices, follow_selection)]
		track = out.track
		direction = out.direction
		offset = out.offset + direction * 0.002
	return {"track": track, "offset": offset, "direction": direction, "position": track.curve.sample_baked(offset), "overflow": remaining}


## Distance the trailing end can still travel along the walked route behind
## the head, up to `cap`: the train's own choices under the formation, the
## live switch settings beyond its trailing end (a choice left there by an
## earlier passage is stale). INF when that route loops without reaching a
## dead end. The head can pass the nominal single-track limit while the tail travels on through a switch
## onto a continuation that still holds it, and must stop once the tail
## itself reaches the end of that continuation.
func _tail_slack(train, cap: float) -> float:
	var track = train.track
	var offset: float = train._head
	var direction: float = -train.facing
	var total := 0.0
	var span: float = train.car_span()
	var visited := {}
	for iteration in 128:
		var key := "%d:%s:%d" % [track.get_instance_id(), str(direction), roundi(offset * 100.0)]
		if visited.has(key): return INF
		visited[key] = true
		var next := _next(track, offset, direction)
		var boundary: float = track.length() if direction > 0 else 0.0
		if not next.is_empty(): boundary = next.offset
		total += absf(boundary - offset)
		if total - span > cap:
			return total - span
		if next.is_empty():
			if not track.closed:
				return maxf(0.0, total - span)
			offset = 0.002 if direction > 0 else track.length() - 0.002
			continue
		var choices: Dictionary = train._route_choices if span > total + 0.001 else {}
		var out: Dictionary = next.node.ports[_exit(next.node, next.entry, choices, false)]
		if out.track == null:
			return maxf(0.0, total - span)
		track = out.track
		direction = out.direction
		offset = clampf(out.offset + direction * 0.002, 0, track.length())
	return INF


func move_head(train, distance: float) -> void:
	var remaining := absf(distance)
	if remaining <= 0.001: return
	for iteration in 32:
		var loco_leads: bool = train.cars.size() < 2 or train._dir == train.facing
		var next := _next(train.track, train._head, train._dir, loco_leads)
		# Directional distance to the next switch (or the rail end): a limit
		# behind the head is already passed, never free track ahead.
		var forward: float = (train._length - train._head) if train._dir > 0 else train._head
		if not next.is_empty(): forward = maxf(0.0, (next.offset - train._head) * train._dir)
		# Only a leading trailing end can run out of route; driving loco-first
		# moves the tail away from its end, so no tail limit applies there.
		var tail_slack := INF if loco_leads else _tail_slack(train, forward)
		var available := minf(forward, tail_slack)
		var reached: float = train._head + remaining * train._dir
		# Within contact of the points (see _next) the head crosses them now:
		# a later step would no longer see them.
		if remaining < available and (next.is_empty() or (next.offset - reached) * train._dir > 0.001):
			enter_switches(train, remaining)
			train._head = reached
			break
		enter_switches(train, available)
		train._head = clampf(train._head + train._dir * available, 0, train._length)
		remaining = maxf(0.0, remaining - available)
		if tail_slack <= forward + 0.001:
			# The trailing end reached the end of its route (possibly exactly
			# at the switch): the whole formation can go no further this way.
			train.arrive_at_end()
			break
		if next.is_empty():
			if train.track.closed:
				train._head = 0.002 if train._dir > 0 else train._length - 0.002
				continue
			train.arrive_at_end()
			break
		# A leading locomotive takes the present setting and its crossing is
		# the passage event. Behind leading wagons it follows their choice.
		var exit_port := _exit(next.node, next.entry, train._route_choices, loco_leads)
		if loco_leads and next.entry == 0 and next.node.is_switch(): _record_passage(next.node, exit_port)
		var out: Dictionary = next.node.ports[exit_port]
		train.facing *= out.direction / train._dir
		train._dir = out.direction
		train.track = out.track
		train._length = train.track.length()
		train._head = clampf(out.offset + train._dir * 0.002, 0, train._length)
		var updated := limits(train)
		train._min_head = updated.x
		train._max_head = updated.y
		train._last_station = -1
		train._station_armed = false
		world._refresh_train_stations(train)


func distance_ahead(track, offset: float, direction: float, target, target_offset: float, budget: float, dir := 0.0) -> float:
	return distance_on_route(route_ahead(track, offset, direction, budget), target, target_offset, budget, dir)


## Selected future route as [track, offset, direction, traveled, available]
## segments reaching just past the budget; one route answers many targets.
func route_ahead(track, offset: float, direction: float, budget: float) -> Array:
	Stats.rail_lookahead += 1
	# Predict the selected future route without modifying the formation's past route memory.
	var route: Array = []
	var traveled := 0.0
	for iteration in 128:
		var next := _next(track, offset, direction)
		var end: float = next.offset if not next.is_empty() else (track.length() if direction > 0 else 0.0)
		var available := absf(end - offset)
		route.append([track, offset, direction, traveled, available])
		if traveled + available > budget: return route
		traveled += available
		if next.is_empty():
			if not track.closed: return route
			offset = 0.002 if direction > 0 else track.length() - 0.002
			continue
		var out: Dictionary = next.node.ports[_exit(next.node, next.entry, {}, false)]
		track = out.track
		direction = out.direction
		offset = out.offset + direction * 0.002
	return route


## The shared switch query for a train: the next real switch entered
## from the stem (port 0) along its route, measured from the leading
## vehicle (a train may drive wagons first), passing plain joints and
## switches entered from a branch. {} beyond `budget` or at a dead end.
## Returns {"node", "distance", "entry", "track", "offset", "direction"},
## where track/offset/direction describe the arrival at the switch.
func switch_ahead(train, budget: float) -> Dictionary:
	if train == null or train.cars.is_empty() or world._switches.is_empty() or budget <= 0.0: return {}
	var locations: Array = train.car_locations()
	var front: Dictionary = locations[0 if train._dir == train.facing else train.cars.size() - 1]
	var track = front.track
	var offset: float = front.offset
	var direction: float = front.direction
	var traveled := 0.0
	for iteration in 128:
		var next := _next(track, offset, direction)
		var end: float = next.offset if not next.is_empty() else (track.length() if direction > 0 else 0.0)
		var available := absf(end - offset)
		if next.is_empty():
			if track.closed and traveled + available <= budget:
				traveled += available
				offset = 0.002 if direction > 0 else track.length() - 0.002
				continue
			return {}
		var distance := traveled + available
		if distance > budget: return {}
		if next.entry == 0 and next.node.is_switch() and next.node.active:
			return {"node": next.node, "distance": distance, "entry": 0, "track": track, "offset": next.offset, "direction": direction}
		var out: Dictionary = next.node.ports[_exit(next.node, next.entry, {}, false)]
		if out.track == null: return {}
		traveled = distance
		track = out.track
		direction = out.direction
		offset = out.offset + direction * 0.002
	return {}


## Look-ahead for the switch query: about 4 s at the train's own pace,
## and never under 300 units.
func switch_lookahead(train) -> float:
	return maxf(300.0, 4.0 * train.MAX_SPEED * train.speed_scale)


## Whether another train is nearer than `distance` to the same switch,
## heading for its stem. Only a nearer train matters, so the candidate's
## own distance is the whole budget for the other train's search.
## Trains in a shed are not heading anywhere.
func nearer_to_switch(train, junction, distance: float) -> bool:
	for other in world._trains:
		if other == train or other.cars.is_empty() or other.garage != null: continue
		var found := switch_ahead(other, distance)
		if not found.is_empty() and found.node == junction and float(found.distance) < distance: return true
	return false


## The route the alternation wants for this switch, or -1 when there is
## nothing to want: the child's own setting (`by_hand`), or no passage
## from the stem recorded yet.
static func alternation_target(junction) -> int:
	if junction.by_hand or junction.last_taken not in [1, 2]: return -1
	return 2 if junction.last_taken == 1 else 1


## Whether the automatic flip may happen for this arrival now: the
## switch is active and not locked, and no other train is nearer to its
## stem. Close to the switch (under AUTO_FLIP_MIN_DISTANCE) the flip is
## still allowed on a short stem or from a nearby station — unless the
## proposed route meets a road crossing within the gates' own
## look-ahead of the leading vehicle, where a late flip would leave the
## gates open for a train suddenly coming at them (standing trains do
## not close gates, so no time-based exception can cover that).
func _may_flip(train, junction, found: Dictionary, target: int) -> bool:
	if not junction.active or locked(junction): return false
	if float(found.distance) < AUTO_FLIP_MIN_DISTANCE and _route_crossing_near(junction, target, float(found.distance)): return false
	return not nearer_to_switch(train, junction, float(found.distance))


## The gates' approach look-ahead plus margin: a proposed route that
## meets a crossing this close to the leading vehicle must not be
## switched to late.
const CROSSING_GUARD_DISTANCE := 270.0


## Whether the route through `target_exit` at this switch meets a road
## crossing (automatic or placed by hand, branch contacts included) within
## CROSSING_GUARD_DISTANCE of the leading vehicle.
func _route_crossing_near(junction, target_exit: int, switch_distance: float) -> bool:
	var budget := CROSSING_GUARD_DISTANCE - switch_distance
	if budget < 0.0: return false
	var port: Dictionary = junction.ports[target_exit]
	var route := route_ahead(port.track, port.offset, port.direction, budget)
	for record in world._roads.rail_crossings:
		if distance_on_route(route, record.track, record.track_offset, budget) >= 0.0: return true
		if record.get("feature") != null and _branch_on_route(route, record.feature, budget): return true
	for feature in world._features:
		if feature.kind != "crossing" or feature.attached_track == null: continue
		if distance_on_route(route, feature.attached_track, feature._rail_contact(), budget) >= 0.0: return true
		if _branch_on_route(route, feature, budget): return true
	return false


func _branch_on_route(route: Array, crossing, budget: float) -> bool:
	for branch in crossing.crossing_branches():
		if distance_on_route(route, branch.track, branch.track_offset, budget) >= 0.0: return true
	return false


## The automatic alternation for a self-driving train: flips the next
## stem switch to the other route than the last passage took. Only
## while running or in its automatic timed wait (never stopped by the
## child, held for editing, in a shed, or paused). No Undo step and no
## save request: the flip is live state only, like the passage memory.
func auto_flip_for(train) -> bool:
	if train == null or not train.auto_drive or train.cars.is_empty() or train.garage != null: return false
	if world._switches.is_empty() or world.simulation_paused: return false
	if train.editing or train._loading_holds > 0: return false
	var timed_wait: bool = train.stopped and train._departure_remaining >= 0.0 and (is_instance_valid(train._waiting_station) or train._end_waiting)
	if train.stopped and not timed_wait: return false
	var found := switch_ahead(train, switch_lookahead(train))
	if found.is_empty(): return false
	var junction = found.node
	var target := alternation_target(junction)
	if target < 0 or target == junction.selected: return false
	if not _may_flip(train, junction, found, target): return false
	junction.flip_auto()
	return true


## The exits of a found switch for the arrows, left to right: the angle
## is taken where the routes have visibly parted, because the tangents
## at the junction point itself are nearly equal. Positive is right.
func _switch_exits(found: Dictionary) -> Array:
	var junction = found.node
	var heading: Vector2 = found.track.curve.sample_baked_with_rotation(found.offset).x * found.direction
	var reach := 110.0
	for step in range(20, 111, 10):
		var a := _port_point(junction.ports[1], float(step))
		var b := _port_point(junction.ports[2], float(step))
		if a[0] and b[0] and (a[1] as Vector2).distance_to(b[1]) >= 38.0:
			reach = float(step)
			break
	var exits: Array = []
	for exit_port in [1, 2]:
		var at := _port_point(junction.ports[exit_port], reach)
		var angle := 0.0
		if at[0] and (at[1] as Vector2).distance_to(junction.position) > 0.001:
			angle = heading.angle_to(((at[1] as Vector2) - junction.position).normalized())
		else:
			angle = heading.angle_to(junction.ports[exit_port].tangent)
		exits.append({"exit": exit_port, "angle": angle})
	exits.sort_custom(func(a, b): return float(a["angle"]) < float(b["angle"]) if a["angle"] != b["angle"] else int(a["exit"]) < int(b["exit"]))
	return exits


## [valid, position] of the point `reach` units out of a port, in world
## coordinates; invalid past a rail end (or with no rail).
static func _port_point(port: Dictionary, reach: float) -> Array:
	var track = port.get("track")
	if track == null or not is_instance_valid(track): return [false, Vector2.ZERO]
	var offset: float = float(port.offset) + float(port.direction) * reach
	var length: float = track.length()
	if track.closed: offset = fposmod(offset, length)
	elif offset < 0.0 or offset > length: return [false, Vector2.ZERO]
	return [true, track.to_global(track.curve.sample_baked(offset))]


## The offer of `vehicle_way` for a followed train (see
## RoadTraffic.way_ahead for the shared contract): {} when there is no
## switch from the stem within the look-ahead, or while another train
## is nearer to that stem. `from` is the entry port (0, the stem).
## `chosen` is the selected route when the child set it by hand since
## the last passage, else -1. `intended` is simply the route the switch
## shows now; the glow moves when the switch itself moves, never ahead
## of it on a prediction.
func train_way(train) -> Dictionary:
	if train == null or train.cars.is_empty() or train.garage != null: return {}
	if world._switches.is_empty(): return {}
	var found := switch_ahead(train, switch_lookahead(train))
	if found.is_empty(): return {}
	var junction = found.node
	if nearer_to_switch(train, junction, float(found.distance)): return {}
	var exits := _switch_exits(found)
	if exits.size() < 2: return {}
	var intended: int = junction.selected
	var pace: float = train.MAX_SPEED * train.speed_scale
	return {"node": junction.get_instance_id(), "from": 0, "distance": float(found.distance), "seconds": float(found.distance) / maxf(pace, 0.001),
		"locked": not junction.active or locked(junction), "chosen": junction.selected if junction.by_hand else -1, "intended": intended, "exits": exits}


## The child's arrow choice for a train: -1 refused (not on offer, or
## locked), 0 accepted without changing the route (only `by_hand` is
## noted, so no Undo step), 1 accepted with a real change.
func choose_train_way(train, node: int, from_key: int, exit_key: int) -> int:
	var offer := train_way(train)
	if offer.is_empty() or int(offer.node) != node or int(offer.from) != from_key or bool(offer.locked): return -1
	var offered := false
	for entry in offer.exits:
		if int(entry["exit"]) == exit_key: offered = true
	if not offered: return -1
	for junction in world._switches:
		if junction.get_instance_id() == node:
			return 1 if junction.choose_route(exit_key) else 0
	return -1


static func distance_on_route(route: Array, target, target_offset: float, budget: float, dir := 0.0) -> float:
	for segment in route:
		var traveled: float = segment[3]
		if dir != 0.0 and float(segment[2]) != dir:
			if traveled + segment[4] > budget: return -1.0
			continue
		if segment[0] == target:
			var ahead: float = (target_offset - segment[1]) * segment[2]
			if ahead >= -0.001 and ahead <= segment[4] + 0.001 and traveled + ahead <= budget:
				return traveled + maxf(0, ahead)
		if traveled + segment[4] > budget: return -1.0
	return -1.0


func protected_span(track, span: Dictionary, train) -> bool:
	for i in range(0, ceili(train.car_span() / 12.0) + 1):
		var at := walk(train.track, train._head, -minf(i * 12.0, train.car_span()) * train.facing, train._route_choices)
		if at.track == track:
			for lap in [-1, 0, 1] if track.closed else [0]:
				var offset: float = at.offset + lap * track.length()
				if offset >= span.low - 32 and offset <= span.high + 32: return true
	return false


func locked(junction) -> bool:
	for train in world._trains:
		for car in train.cars:
			if car.global_position.distance_to(junction.position) < 80: return true
	return false
