extends RefCounted
## Railway signals ('Návěstidlo'): the records, sections and aspects.
##
## Like the road traffic lights (traffic_lights.gd), only positions are
## saved (WorldState.train_signals, an optional JSON key): the track
## centre point and the direction of travel the signal is valid for.
## After every track edit the records are re-matched to the nearest
## track point; a signal whose track is gone drops out (Undo of the
## erase brings the record back). Erasing the track erases the signal.
##
## Automatic aspect: red while another train has any vehicle in the
## section ahead (about 500 units from the signal along the live route,
## or to the next signal valid for the same direction), else green.
## The train about to arrive never blocks itself, so the aspect is
## decided per arriving train; the shown aspect belongs to the nearest
## arriving train (without one: whether the section is occupied at all).
## The child's tap has priority: red by hand holds every train, green
## by hand lets one train pass and then the signal is automatic again
## (the same idea as a switch's `by_hand`). Hand state is live only:
## never saved, never an Undo step, automatic again after loading.
##
## Evaluation runs at most about 10x a second from Main's process
## (`step`); trains only read the cached decision (`limit_for`) and
## recompute their live distance to its stop point, like a station.
const RailNetwork := preload("res://scripts/rail_network.gd")
const TrainScript := preload("res://scripts/train.gd")
const MAX_SIGNALS := 20
## How far the protected section reaches from the signal.
const SECTION_LENGTH := 500.0
## The leading vehicle stops this far before a red signal.
const STOP_BEFORE := 14.0
## Beside the track centre, on the right hand of a train it is valid for.
const SIDE := 34.0
## How far a rebuilt track point may lie from the saved position.
const MATCH := 32.0
const TICK_SECONDS := 0.1
## After this long (simulation seconds) in front of an automatic red a
## held train is let through once, so nothing can jam for good.
const HOLD_LIMIT_SECONDS := 20.0
## Centre distance behind the last vehicle of a train held at a signal:
## about one coupling gap, as in a formation (Train.CAR_SPACING).
const QUEUE_CENTRE := 64.0
## Look-ahead for a stopping decision: braking from the fastest speed
## step (2x: (300-8)^2 / (2*90) is about 474) plus tick travel margin.
const LOOKAHEAD := 600.0
## Route budget for "is this train heading for the signal at all".
const LONG_BUDGET := 20000.0
const MODE_AUTO := 0
const MODE_HAND_RED := 1
const MODE_HAND_GREEN := 2

var world  # Main (composition root, like RailNetwork.world)
var sim_time := 0.0
var _tick_clock := 0.0
var _resolved: Array = []
var _modes: Dictionary = {}
var _live: Dictionary = {}
var _decisions: Dictionary = {}
var _dismissed: Dictionary = {}
var _grants: Dictionary = {}
var _held_seconds: Dictionary = {}
var _prev_approach: Dictionary = {}
var _signature: Array = []
var _next_uid := 1


func _init(main = null) -> void:
	world = main


## The saved records live on WorldState, reached through Main's getter.
func _records() -> Array:
	return world._train_signals if world != null else []


func _state():
	return world.world_state if world != null else null


## Static marks for the views (positions only; the live aspect rides in
## WorldState.rail_signal_aspects and never enters the 3D signature).
func marks() -> Array:
	return _resolved.duplicate(true)


func resolved_count() -> int:
	return _resolved.size()


## The resolved signal at a record index, or {} when there is none.
func at_index(index: int) -> Dictionary:
	for sig in _resolved:
		if int(sig.index) == index: return sig
	return {}


## Re-matches the saved records to the current tracks (the traffic
## light precedent): nearest track point within MATCH, the valid
## direction from the stored heading (so a reversed curve keeps the
## same world direction), the post recomputed on the right hand of
## that direction. Records whose track is gone drop out for good when
## `commit` (a preview resolve never mutates the saved list).
func resolve(commit := true) -> void:
	if world == null: return
	var records: Array = _records()
	var previous: Array = _resolved
	var kept: Array = []
	var resolved: Array = []
	var used_uids: Dictionary = {}
	for record in records:
		if not record is Dictionary or not record.get("at") is Vector2: continue
		var at: Vector2 = record.at
		var heading: Vector2 = record.get("heading", Vector2.RIGHT)
		if heading.length_squared() < 0.000001: heading = Vector2.RIGHT
		heading = heading.normalized()
		var found := _nearest_on_tracks(at)
		if found.is_empty(): continue
		var track = found.track
		var offset: float = found.offset
		var tangent: Vector2 = track.curve.sample_baked_with_rotation(offset).x.normalized()
		var dir := 1.0 if tangent.dot(heading) >= 0.0 else -1.0
		var travel := tangent * dir
		var centre: Vector2 = track.to_global(track.curve.sample_baked(offset))
		var duplicate := false
		for sig in resolved:
			if sig.dir == dir and sig.centre.distance_to(centre) < 6.0:
				duplicate = true
				break
		if duplicate: continue
		var post := centre + Vector2(-travel.y, travel.x) * SIDE
		# A later edit (a road, building or water over the post, a
		# tunnel or crossing reaching it) retires the signal with it.
		var posts: Array = resolved.map(func(sig): return sig.post)
		if commit and not _refusal(track, offset, centre, post, posts).is_empty(): continue
		kept.append({"at": centre, "heading": travel})
		resolved.append({"index": kept.size() - 1, "uid": _match_uid(previous, centre, dir, used_uids),
			"track": track, "offset": offset, "dir": dir, "heading": travel, "centre": centre, "post": post})
	if commit and kept != records:
		world._train_signals = kept
	var state = _state()
	if state != null:
		state.rail_signal_marks = resolved.map(func(sig): return {"index": sig.index, "uid": sig.uid, "position": sig.post,
			"centre": sig.centre, "heading": sig.heading, "track_id": sig.track.get_instance_id(), "offset": sig.offset, "direction": sig.dir})
	_resolved = resolved
	_signature = _compute_signature()
	var live_uids: Dictionary = {}
	for sig in resolved:
		live_uids[sig.uid] = true
		if not _modes.has(sig.uid): _modes[sig.uid] = MODE_AUTO
		if not _live.has(sig.uid): _live[sig.uid] = {"green": false, "from_green": false, "changed_at": -10.0}
	for uid in _modes.keys():
		if not live_uids.has(uid):
			_modes.erase(uid)
			_live.erase(uid)
	_publish_live()
	if state != null: state.rail_signal_revision += 1


## Keeps a signal's live identity (mode, aspect) across a re-match by
## nearest centre with the same direction; fresh signals get a new uid.
func _match_uid(previous: Array, centre: Vector2, dir: float, used: Dictionary) -> int:
	var best := 0
	var best_d := 48.0
	for sig in previous:
		if used.has(sig.uid): continue
		if sig.dir != dir: continue
		var d: float = sig.centre.distance_to(centre)
		if d < best_d:
			best_d = d
			best = sig.uid
	if best == 0:
		best = _next_uid
		_next_uid += 1
	used[best] = true
	return best


## The nearest point on any track to `at`: {"track", "offset", "distance"}
## in world coordinates (tracks may sit under a transform).
func _nearest_on_tracks(at: Vector2) -> Dictionary:
	var best := {}
	var best_d := MATCH
	for track in world._tracks:
		if not is_instance_valid(track): continue
		var offset: float = track.curve.get_closest_offset(track.to_local(at))
		var point: Vector2 = track.to_global(track.curve.sample_baked(offset))
		var d := point.distance_to(at)
		if d <= best_d:
			best_d = d
			best = {"track": track, "offset": offset, "distance": d}
	return best


func _compute_signature() -> Array:
	var out: Array = []
	for track in world._tracks:
		out.append([track.get_instance_id(), track.curve.get_instance_id(), track.curve.point_count, roundi(track.curve.get_baked_length()), track.closed])
	out.append("records")
	for record in _records():
		if record is Dictionary: out.append([record.get("at", Vector2.ZERO), record.get("heading", Vector2.RIGHT)])
	# Roads, water and buildings over a post retire the signal on the
	# next resolve, so they take part in the signature (only read
	# while signals exist; without them `step` never reaches here).
	if world._roads != null: out.append(world._roads.paths)
	if world._streams != null:
		out.append(world._streams.paths)
		out.append(world._streams.lakes)
	var features: Array = []
	for feature in world._features:
		if is_instance_valid(feature): features.append([feature.kind, feature.position, feature.rotation])
	out.append(features)
	return out


## Resolves only when the tracks or the saved records changed since
## the last resolve (edits, load, Undo/Redo all funnel through here).
func resolve_if_needed() -> bool:
	if world == null: return false
	if _compute_signature() == _signature and not _resolved.is_empty(): return false
	if _compute_signature() == _signature and _records().is_empty(): return false
	var before: Array = _resolved.duplicate(true)
	resolve()
	return before != _resolved


func _publish_live() -> void:
	var state = _state()
	if state == null: return
	state.rail_signal_aspects = _live.duplicate(true)
	state.rail_signal_clock = sim_time


## Where a tap at `point` would put a signal: the nearest track point
## within PLACE_REACH, the post on the tapped side (valid for trains
## that have it on their right hand), and why the place is refused
## when it is ("": valid, else "limit", "switch", "tunnel",
## "crossing", "road", "building", "water", "signal", "track").
func proposal(point: Vector2) -> Dictionary:
	var result := {"valid": false, "reason": "track"}
	if world == null: return result
	if _records().size() >= MAX_SIGNALS:
		result.reason = "limit"
		return result
	var best := {}
	var best_d := 96.0
	for track in world._tracks:
		if not is_instance_valid(track): continue
		var offset: float = track.curve.get_closest_offset(track.to_local(point))
		var centre: Vector2 = track.to_global(track.curve.sample_baked(offset))
		var d := centre.distance_to(point)
		if d <= best_d:
			best_d = d
			best = {"track": track, "offset": offset, "centre": centre}
	if best.is_empty(): return result
	var track = best.track
	var offset: float = best.offset
	var centre: Vector2 = best.centre
	var tangent: Vector2 = track.curve.sample_baked_with_rotation(offset).x.normalized()
	# Right of the +tangent travel is (-t.y, t.x); a tap on that side
	# makes the signal valid for +tangent travel, on the other for -.
	var side_dot: float = (point - centre).dot(Vector2(-tangent.y, tangent.x))
	var dir := 1.0 if side_dot >= 0.0 else -1.0
	var travel := tangent * dir
	var post := centre + Vector2(-travel.y, travel.x) * SIDE
	result.merge({"track": track, "offset": offset, "centre": centre, "dir": dir, "heading": travel, "post": post, "position": post})
	var reason := _refusal(track, offset, centre, post)
	result.reason = reason
	result.valid = reason.is_empty()
	return result


## The refusal reason for a post at `post` anchored at (track, offset),
## or "" when the place is free. A signal never stands on a road, a
## crossing, a building, in water, in a tunnel or at a switch's
## points, and never on another signal.
func _refusal(track, offset: float, centre: Vector2, post: Vector2, existing_posts = null) -> String:
	for junction in world._switches:
		if not junction.active: continue
		for port in junction.ports:
			if port.track != track: continue
			if _along_gap(track, offset, float(port.offset)) < 48.0: return "switch"
	for feature in world._features:
		if not is_instance_valid(feature): continue
		if feature.kind == "tunnel" and (feature.covers(post) or feature.covers(centre)): return "tunnel"
	for crossing in world._roads.rail_crossings:
		if crossing.track == track and _along_gap(track, offset, float(crossing.track_offset)) < 80.0: return "crossing"
	for feature in world._features:
		if is_instance_valid(feature) and feature.kind == "crossing" and feature.attached_track == track and not feature.crossing_suppressed:
			if _along_gap(track, offset, feature._rail_contact()) < 80.0: return "crossing"
	if world._roads.network != null and world._roads.network.near(post, 32.0): return "road"
	for feature in world._features:
		if not is_instance_valid(feature) or feature.preview: continue
		if feature.kind == "crossing": continue
		var bounds: Rect2 = feature.art_bounds().grow(6.0)
		if bounds.has_point(feature.to_local(post)): return "building"
	for station in world._all_stations():
		var rect: Rect2 = (station.SMALL_PLATFORM if station.small else station.PLATFORM).grow(8.0)
		if rect.has_point(station.to_local(post)): return "building"
	if _in_water(post): return "water"
	# Callers that re-resolve kept records pass their posts explicitly
	# (possibly empty) so a signal never refuses its own previous post.
	var posts: Array = existing_posts if existing_posts != null else _resolved.map(func(sig): return sig.post)
	for other in posts:
		if other.distance_to(post) < 40.0: return "signal"
	return ""


## Distance along a track between two offsets (wrapping on a loop).
static func _along_gap(track, a: float, b: float) -> float:
	var gap := absf(a - b)
	if track.closed: gap = minf(gap, track.length() - gap)
	return gap


func _in_water(point: Vector2) -> bool:
	var streams = world._streams
	if streams == null: return false
	for lake in streams.lakes:
		var poly := PackedVector2Array()
		for p in lake: poly.append(p)
		if poly.size() >= 3 and Geometry2D.is_point_in_polygon(point, poly): return true
	for pool in streams.pools:
		if pool.distance_to(point) < 32.0: return true
	for path in streams.paths:
		for i in path.size() - 1:
			if Geometry2D.get_closest_point_to_segment(point, path[i], path[i + 1]).distance_to(point) < 26.0: return true
	return false


## Places a signal at a tap: one Undo step is the caller's; the new
## signal is automatic. Returns {"changed", "reason", "proposal"}.
func place(point: Vector2) -> Dictionary:
	var plan := proposal(point)
	if not plan.valid: return {"changed": false, "reason": plan.reason, "proposal": plan}
	var records := _records().duplicate(true)
	records.append({"at": plan.centre, "heading": plan.heading})
	world._train_signals = records
	resolve()
	evaluate_now()
	return {"changed": true, "reason": "", "proposal": plan}


## Erases the signal whose post is nearest to `point` within `radius`.
func erase_at(point: Vector2, radius: float) -> bool:
	var sig := hit_at(point, radius)
	if sig.is_empty(): return false
	return erase_index(int(sig.index))


func erase_index(index: int) -> bool:
	if index < 0 or index >= _records().size(): return false
	var records := _records().duplicate(true)
	records.remove_at(index)
	world._train_signals = records
	resolve()
	evaluate_now()
	return true


## The resolved signal whose post lies within `radius` of `point`.
func hit_at(point: Vector2, radius: float) -> Dictionary:
	var best := {}
	var best_d := radius
	for sig in _resolved:
		var d: float = sig.post.distance_to(point)
		if d <= best_d:
			best_d = d
			best = sig
	return best


## The child's tap (2D Hand, 3D play tap): flips what the signal
## shows. Never an Undo step, never saved; the caller plays the
## switch click.
func tap_index(index: int) -> bool:
	var sig := at_index(index)
	return tap_uid(int(sig.get("uid", 0))) if not sig.is_empty() else false


func tap_uid(uid: int) -> bool:
	if uid <= 0 or not _live.has(uid): return false
	var green: bool = _live[uid].green
	_modes[uid] = MODE_HAND_RED if green else MODE_HAND_GREEN
	evaluate_now()
	return true


func mode_of(uid: int) -> int:
	return int(_modes.get(uid, MODE_AUTO))


## Whether the signal shows green (its live aspect; red when unknown).
func shown_green(uid: int) -> bool:
	return bool(_live.get(uid, {}).get("green", false))


## Forgets all live state (a new world): every signal automatic again.
func reset_live() -> void:
	_modes.clear()
	_live.clear()
	_decisions.clear()
	_dismissed.clear()
	_grants.clear()
	_held_seconds.clear()
	_prev_approach.clear()
	_resolved = []
	_signature = []
	resolve()
	evaluate_now()


## Per-frame step from Main (simulation time only; Main does not call
## this while paused, so the 20 s hold limit and the arm animation
## stand still in pause). The evaluation itself ticks at ~10x/s.
func step(delta: float) -> void:
	if world == null or delta <= 0.0: return
	sim_time += delta
	var state = _state()
	if state != null: state.rail_signal_clock = sim_time
	if _records().is_empty() and _resolved.is_empty(): return
	_tick_clock += delta
	if _tick_clock >= TICK_SECONDS:
		var dt := _tick_clock
		_tick_clock = 0.0
		_tick(dt)


## Evaluates now (placement, tap, tests): aspects, decisions, timers.
func evaluate_now() -> void:
	_tick(0.0)


## The cached stopping decision for a train: {} when it may drive, else
## {"uid", "signal_uid", "queue", "track", "offset", "backoff"} — the
## stop point is `backoff` before the (track, offset) target along the
## train's live route. Read-only; the train recomputes the distance.
func limit_for(train) -> Dictionary:
	return _decisions.get(train, {})


## Live distance from the train's leading vehicle to the decision's
## stop point along its selected route, or -1 when not on the route.
func live_distance(train, decision: Dictionary) -> float:
	if decision.is_empty() or world == null: return -1.0
	var d: float = train.distance_ahead_to(world._network, decision.track, float(decision.offset), LOOKAHEAD + 120.0)
	return d - float(decision.backoff) if d >= 0.0 else -1.0


static func _front_index(train) -> int:
	return 0 if train._dir == train.facing else train.cars.size() - 1


static func _front_loc(train) -> Dictionary:
	var locations: Array = train.car_locations()
	return locations[_front_index(train)] if not locations.is_empty() else {}


static func _tail_loc(train) -> Dictionary:
	var locations: Array = train.car_locations()
	return locations[train.cars.size() - 1 - _front_index(train)] if not locations.is_empty() else {}


## The travel direction (relative the target track's offsets) of the
## route segment at distance `d` on `track`, or 0 when not there.
static func _dir_at(route: Array, d: float, track) -> float:
	for segment in route:
		if segment[0] == track and d >= float(segment[3]) - 0.001 and d <= float(segment[3]) + float(segment[4]) + 0.001:
			return float(segment[2])
	return 0.0


## The trains that count: in the world, not inside a shed. Loose
## wagons are not trains and never count.
func _counting_trains() -> Array:
	var result: Array = []
	for train in world._trains:
		if is_instance_valid(train) and not train.cars.is_empty() and train.garage == null:
			result.append(train)
	return result


func _tick(dt: float) -> void:
	if world == null: return
	resolve_if_needed()
	_decisions.clear()
	if _resolved.is_empty():
		_publish_live()
		return
	var network = world._network
	var trains := _counting_trains()
	var routes: Dictionary = {}
	for train in trains:
		var front := _front_loc(train)
		routes[train] = network.route_ahead(front.track, float(front.offset), float(front.direction), LONG_BUDGET) if not front.is_empty() else []
	# Sections: the live route from each signal, cut at the next signal
	# valid for the same direction (excluding the signal itself).
	for sig in _resolved:
		var route: Array = network.route_ahead(sig.track, sig.offset, sig.dir, SECTION_LENGTH)
		var length := SECTION_LENGTH
		for other in _resolved:
			if other.uid == sig.uid: continue
			var d: float = RailNetwork.distance_on_route(route, other.track, other.offset, SECTION_LENGTH)
			if d > 1.0 and _dir_at(route, d, other.track) == other.dir:
				length = minf(length, d)
		sig["section_route"] = route
		sig["section_len"] = length
	# Section occupancy per train (computed once per signal, then the
	# per-train aspect is "occupied by anyone but me").
	var occupancy: Dictionary = {}
	for sig in _resolved:
		var occ: Dictionary = {}
		for train in trains:
			if _train_in_section(sig, train): occ[train] = true
		occupancy[sig.uid] = occ
	# The nearest arriving train per signal (valid direction, signal
	# ahead on its live route) decides the shown aspect.
	var approach: Dictionary = {}
	for sig in _resolved:
		var best = null
		var best_d := INF
		var here: Dictionary = {}
		for train in trains:
			var d: float = RailNetwork.distance_on_route(routes[train], sig.track, sig.offset, LONG_BUDGET)
			if d < 0.0: continue
			if _dir_at(routes[train], d, sig.track) != sig.dir: continue
			here[train] = d
			if d < best_d:
				best_d = d
				best = train
		approach[sig.uid] = here
		sig["_nearest"] = best
	_consume_passages(dt, trains)
	# Shown aspects.
	var changed := false
	for sig in _resolved:
		var green := _aspect_green(sig, sig.get("_nearest"), occupancy[sig.uid])
		var live: Dictionary = _live[sig.uid]
		if live.green != green:
			live["from_green"] = live.green
			live["green"] = green
			live["changed_at"] = sim_time
			changed = true
	if changed:
		_publish_live()
		var state = _state()
		if state != null: state.rail_signal_revision += 1
	_decide(trains, routes, occupancy, approach)
	_prev_approach = approach
	_update_hold_timers(dt, trains, routes)
	_publish_live()


## Whether any vehicle of `train` stands in the signal's section
## (from the signal along its live route to the section end).
func _train_in_section(sig: Dictionary, train) -> bool:
	for loc in train.car_locations():
		var d: float = RailNetwork.distance_on_route(sig.section_route, loc.track, float(loc.offset), float(sig.section_len))
		if d >= 0.0: return true
	return false


## The aspect one train sees: hand modes win; a granted pass (20 s
## rule) goes; else red while anyone but this train is in the section.
## `train` null gives the "no arrival" aspect (occupied by anyone).
func _aspect_green(sig: Dictionary, train, occupancy: Dictionary) -> bool:
	var mode: int = _modes.get(sig.uid, MODE_AUTO)
	if mode == MODE_HAND_RED: return false
	if mode == MODE_HAND_GREEN: return true
	if train != null and _grants.has([train, sig.uid]): return true
	for other in occupancy.keys():
		if other != train: return false
	return true


## Whether `train`'s leading vehicle crossed the signal since the
## last tick (was approaching, now just past the point).
func _crossed(sig: Dictionary, train, dt: float) -> bool:
	var front := _front_loc(train)
	if front.is_empty(): return false
	var d: float = RailNetwork.distance_on_route(sig.section_route, front.track, float(front.offset), float(sig.section_len))
	if d < 0.0: return false
	return d <= maxf(2.0, train._speed * dt + 2.0)


## Green by hand lets exactly one train pass (then automatic again);
## a 20 s grant is spent by its train's passage. Both need the train
## to have been approaching at the previous tick within look-ahead.
func _consume_passages(dt: float, trains: Array) -> void:
	if dt <= 0.0: return
	for sig in _resolved:
		var uid: int = sig.uid
		var was: Dictionary = _prev_approach.get(uid, {})
		if was.is_empty(): continue
		for train in trains:
			if not was.has(train) or float(was[train]) > LOOKAHEAD: continue
			if not _crossed(sig, train, dt): continue
			if int(_modes.get(uid, MODE_AUTO)) == MODE_HAND_GREEN:
				_modes[uid] = MODE_AUTO
			_grants.erase([train, uid])


## Braking distance the train needs to stop smoothly (its station
## formula inverted: speed cap sqrt(2*a*s) + 8).
static func _needed(train) -> float:
	var over: float = maxf(train._speed - 8.0, 0.0)
	return over * over / (2.0 * TrainScript.ACCEL)


## The stopping decision per train: the nearest red signal ahead
## (too close to stop smoothly: dismissed for this approach and the
## train goes on) and the queue behind a held train. Only trains
## held by a signal count as queue obstacles.
func _decide(trains: Array, routes: Dictionary, occupancy: Dictionary, approach: Dictionary) -> void:
	var present: Dictionary = {}
	for train in trains:
		var route: Array = routes[train]
		var needed := _needed(train)
		var best_stop := INF
		var best := {}
		for sig in _resolved:
			var uid: int = sig.uid
			var here: Dictionary = approach[uid]
			if not here.has(train): continue
			var d: float = float(here[train])
			if d > LOOKAHEAD + STOP_BEFORE: continue
			var key := [train, uid]
			present[key] = true
			if _dismissed.has(key) or train.signal_held and int(train._held_signal_uid) == uid and false: continue
			if _aspect_green(sig, train, occupancy[uid]): continue
			var stop_d := d - STOP_BEFORE
			# Too close to stop smoothly: the shortfall must beat the
			# travel of a few ticks (a train already braking along the
			# curve reads needed ~= the stop distance of the last tick).
			if stop_d < needed - maxf(24.0, train._speed * 0.25) and not train.signal_held:
				_dismissed[key] = true
				continue
			if stop_d < best_stop:
				best_stop = stop_d
				best = {"uid": uid, "signal_uid": uid, "queue": false, "track": sig.track, "offset": sig.offset, "backoff": STOP_BEFORE}
		for other in trains:
			if other == train or not other.signal_held: continue
			var tail := _tail_loc(other)
			var front := _front_loc(other)
			if tail.is_empty() or front.is_empty(): continue
			var d_tail: float = RailNetwork.distance_on_route(route, tail.track, float(tail.offset), LOOKAHEAD + QUEUE_CENTRE)
			if d_tail < 0.0: continue
			var d_front: float = RailNetwork.distance_on_route(route, front.track, float(front.offset), LONG_BUDGET)
			if d_front >= 0.0 and d_front < d_tail: continue
			var stop_d := d_tail - QUEUE_CENTRE
			if stop_d < needed - maxf(24.0, train._speed * 0.25) and not train.signal_held: continue
			if stop_d < best_stop:
				best_stop = stop_d
				best = {"uid": int(other._held_signal_uid), "signal_uid": int(other._held_signal_uid), "queue": true, "track": tail.track, "offset": float(tail.offset), "backoff": QUEUE_CENTRE}
		if not best.is_empty():
			_decisions[train] = best
	# A dismissal lasts for one approach: forget it once the signal is
	# no longer ahead, and whenever the train is held or stopped.
	for key in _dismissed.keys():
		var train = key[0]
		if train.signal_held or not is_instance_valid(train) or train.stopped or not present.has(key):
			_dismissed.erase(key)


## The 20 s rule: a train held in front of an automatic red is let
## through once (grant spent by its passage, see _consume_passages).
## A red by hand has no limit. Stale grants (train left) are dropped.
func _update_hold_timers(dt: float, trains: Array, routes: Dictionary) -> void:
	for train in trains:
		if dt > 0.0 and train.signal_held and int(train._held_signal_uid) > 0:
			_held_seconds[train] = float(_held_seconds.get(train, 0.0)) + dt
			var uid: int = int(train._held_signal_uid)
			if float(_held_seconds[train]) >= HOLD_LIMIT_SECONDS and int(_modes.get(uid, MODE_AUTO)) == MODE_AUTO:
				_grants[[train, uid]] = true
		elif not train.signal_held:
			_held_seconds.erase(train)
	for key in _grants.keys():
		var train = key[0]
		var uid: int = int(key[1])
		if not is_instance_valid(train) or not trains.has(train):
			_grants.erase(key)
			continue
		var here: Dictionary = _prev_approach.get(uid, {})
		if not here.has(train) and not (train.signal_held and int(train._held_signal_uid) == uid):
			_grants.erase(key)


## True while any arm is still moving (views redraw only then).
func animating() -> bool:
	for live in _live.values():
		if sim_time - float(live.changed_at) < 0.4: return true
	return false
