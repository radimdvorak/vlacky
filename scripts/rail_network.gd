extends RefCounted
## Directed ports subdivide drawn curves into graph edges without changing their shape.
const Stats := preload("res://scripts/simulation_stats.gd")
## Bumped by every switch change and graph refresh; cached routes compare it.
static var revision := 0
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


func _next(track, offset: float, direction: float) -> Dictionary:
	Stats.junction_scans += 1
	var nearest: Dictionary = {}
	var best := INF
	for junction in world._switches:
		if not junction.active: continue
		for i in junction.ports.size():
			var port: Dictionary = junction.ports[i]
			if port.track != track or port.direction != -direction: continue
			var distance: float = (port.offset - offset) * direction
			if distance > 0.001 and distance < best:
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
## the head, following remembered choices and switch settings, up to `cap`;
## INF when that route loops without reaching a dead end. The head can pass
## the nominal single-track limit while the tail travels on through a switch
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
		var out: Dictionary = next.node.ports[_exit(next.node, next.entry, train._route_choices, false)]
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
		var next := _next(train.track, train._head, train._dir)
		# Directional distance to the next switch (or the rail end): a limit
		# behind the head is already passed, never free track ahead.
		var forward: float = (train._length - train._head) if train._dir > 0 else train._head
		if not next.is_empty(): forward = (next.offset - train._head) * train._dir
		# Only a leading trailing end can run out of route; driving loco-first
		# moves the tail away from its end, so no tail limit applies there.
		var tail_slack := _tail_slack(train, forward) if train._dir == -train.facing else INF
		var available := minf(forward, tail_slack)
		if remaining < available:
			train._head += remaining * train._dir
			break
		train._head = clampf(train._head + train._dir * available, 0, train._length)
		remaining -= available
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
		var out: Dictionary = next.node.ports[_exit(next.node, next.entry, train._route_choices, true)]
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


func distance_ahead(track, offset: float, direction: float, target, target_offset: float, budget: float) -> float:
	return distance_on_route(route_ahead(track, offset, direction, budget), target, target_offset, budget)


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


static func distance_on_route(route: Array, target, target_offset: float, budget: float) -> float:
	for segment in route:
		var traveled: float = segment[3]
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
