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
const RailSignalArt := preload("res://scripts/rail_signal_art.gd")
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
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
## Route budget for "is this train heading for the signal at all":
## a sensible look-ahead, not the whole world (a train further away
## simply does not decide the shown aspect yet).
const LONG_BUDGET := 1200.0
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
## The previous tick's approach, per train: {train: {signal uid:
## distance}} (only signals the train's route actually collected).
var _prev_by_train: Dictionary = {}
var _signature: Array = []
var _next_uid := 1
## Section routes are reused until the rails, the signals or a switch
## change: the key is (RailNetwork.revision, the resolve signature,
## each signal's track/offset/direction). `_locs` caches one
## `car_locations()` per train for the duration of a tick.
var _section_cache_key: Array = []
var _section_cache: Dictionary = {}
## The key whose routes the resolved signals already carry (same
## dictionaries between resolves, so a steady tick touches nothing).
var _sec_applied_key: Array = []
var _locs: Dictionary = {}
## Bumped by every resolve(); with RailNetwork.revision it keys the
## section cache (a resolve recreates the resolved list, so budgets
## and offsets can be re-read from there instead of deep-compared).
var _resolve_gen := 0
## Signals indexed by track (typed columns) and by uid, rebuilt in
## resolve(): the tick walk then reads plain numbers, no dictionaries.
var _signals_by_track: Dictionary = {}
var _sig_by_uid: Dictionary = {}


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
	_resolve_gen += 1
	_signals_by_track.clear()
	_sig_by_uid.clear()
	for sig in resolved:
		_sig_by_uid[int(sig.uid)] = sig
		var entry: Dictionary = _signals_by_track.get(sig.track, {"uids": PackedInt64Array(), "offsets": PackedFloat64Array(), "dirs": PackedFloat64Array()})
		entry.uids.append(int(sig.uid))
		entry.offsets.append(float(sig.offset))
		entry.dirs.append(float(sig.dir))
		_signals_by_track[sig.track] = entry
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
	_forget_gone_signals()
	_publish_live()
	if state != null: state.rail_signal_revision += 1


## Drops every trace of signals that are gone (erased, undone, their
## track erased, a loaded or new world): cached decisions, grants,
## dismissals, hold timers, and the held state of trains waiting at
## them — those trains then drive on by themselves instead of
## standing at a signal that no longer exists.
func _forget_gone_signals() -> void:
	var live_uids: Dictionary = {}
	for sig in _resolved: live_uids[int(sig.uid)] = true
	for train in _decisions.keys():
		var uid: int = int(_decisions[train].get("signal_uid", -1))
		if uid > 0 and not live_uids.has(uid): _decisions.erase(train)
	for key in _grants.keys():
		if not live_uids.has(int(key[1])): _grants.erase(key)
	for key in _dismissed.keys():
		if not is_instance_valid(key[0]) or not live_uids.has(int(key[1])): _dismissed.erase(key)
	if world != null:
		for train in world._trains:
			if is_instance_valid(train) and train.signal_held and not live_uids.has(int(train._held_signal_uid)):
				train.signal_held = false
				train._held_signal_uid = -1
				_held_seconds.erase(train)
	for train in _held_seconds.keys():
		if not is_instance_valid(train) or not train.signal_held:
			_held_seconds.erase(train)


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
	# next resolve, so they take part in the signature as cheap
	# numeric fingerprints (count + coordinate sums), not deep-copied
	# path arrays compared ten times a second. Only read while
	# signals exist; without them `step` never reaches here.
	if world._roads != null: out.append(_fingerprint(world._roads.paths))
	if world._streams != null:
		out.append(_fingerprint(world._streams.paths))
		out.append(_fingerprint(world._streams.lakes))
	var features: Array = []
	for feature in world._features:
		if is_instance_valid(feature): features.append([feature.kind, feature.position, feature.rotation])
	out.append(features)
	return out


static func _fingerprint(arrays: Array) -> Array:
	var total := 0
	var sx := 0.0
	var sy := 0.0
	for entry in arrays:
		for point in entry:
			total += 1
			sx += (point as Vector2).x
			sy += (point as Vector2).y
	return [total, roundi(sx * 10.0), roundi(sy * 10.0)]


## Resolves only when the tracks or the saved records changed since
## the last resolve (edits, load, Undo/Redo all funnel through here).
func resolve_if_needed() -> bool:
	if world == null: return false
	if _compute_signature() == _signature: return false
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
	result.merge({"track": track, "offset": offset, "centre": centre, "dir": dir, "heading": travel, "post": post, "position": post, "drawn": RailSignalArt.drawn_foot(centre, post)})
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
		if crossing.track == track and _along_gap(track, offset, float(crossing.track_offset)) < _crossing_gap_limit(crossing.feature): return "crossing"
	for feature in world._features:
		if is_instance_valid(feature) and feature.kind == "crossing" and feature.attached_track == track and not feature.crossing_suppressed:
			if _along_gap(track, offset, feature._rail_contact()) < _crossing_gap_limit(feature): return "crossing"
	# The drawn foot (2D) is what must stand clear of road, building
	# and water; the logical post keeps the 3D and rule checks above.
	var drawn := RailSignalArt.drawn_foot(centre, post)
	if world._roads.network != null and world._roads.network.near(drawn, 32.0): return "road"
	for feature in world._features:
		if not is_instance_valid(feature) or feature.preview: continue
		if feature.kind == "crossing": continue
		var bounds: Rect2 = feature.art_bounds().grow(6.0)
		if bounds.has_point(feature.to_local(drawn)): return "building"
	for station in world._all_stations():
		var rect: Rect2 = (station.SMALL_PLATFORM if station.small else station.PLATFORM).grow(8.0)
		if rect.has_point(station.to_local(drawn)): return "building"
	if _in_water(drawn): return "water"
	# Callers that re-resolve kept records pass their posts explicitly
	# (possibly empty) so a signal never refuses its own previous post.
	var posts: Array = existing_posts if existing_posts != null else _resolved.map(func(sig): return sig.post)
	for other in posts:
		if other.distance_to(post) < 40.0: return "signal"
	return ""


## How close a signal may stand to a crossing along the track: the
## crossing's own angle-aware clearance (a held train's body still
## reaches that far into an oblique road) plus the 14-unit stop
## distance, so a train held at the signal stands clear of the road
## and the gates can open during the wait.
func _crossing_gap_limit(feature) -> float:
	var clearance := 72.5
	if feature != null and is_instance_valid(feature):
		var directions: Array = feature.road_directions if not feature.road_directions.is_empty() else [feature.road_direction]
		for direction in directions:
			clearance = maxf(clearance, CrossingGeometry.train_clearance(direction))
	return clearance + STOP_BEFORE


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


## Erases the signal whose drawn picture is nearest to `point`.
func erase_at(point: Vector2, margin: float) -> bool:
	var sig := hit_at(point, margin)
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


## The resolved signal whose drawn front view (foot to lamp, plus
## the arm) lies within `margin` of `point`; the nearest wins. The
## margin is a finger's width on top of the picture, so a tap in the
## middle of a train on the track (at least the post distance away
## from every segment) still reaches the train.
func hit_at(point: Vector2, margin: float) -> Dictionary:
	var best := {}
	var best_d := INF
	for sig in _resolved:
		var live: Dictionary = _live.get(int(sig.uid), {"green": false, "from_green": false, "changed_at": -10.0})
		var segs := RailSignalArt.segments(sig, RailSignalArt.arm_t(live, sim_time))
		var foot: Vector2 = segs[0]
		var pivot: Vector2 = segs[1]
		var tip: Vector2 = segs[2]
		var d: float = minf(Geometry2D.get_closest_point_to_segment(point, foot, pivot).distance_to(point), Geometry2D.get_closest_point_to_segment(point, pivot, tip).distance_to(point))
		d = minf(d, maxf(pivot.distance_to(point) - RailSignalArt.LAMP_R * 0.5, 0.0))
		if d <= margin and d < best_d:
			best_d = d
			best = sig.duplicate()
			best["distance"] = d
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
	_prev_by_train.clear()
	_resolved = []
	_signature = []
	_section_cache_key = []
	_section_cache.clear()
	_sec_applied_key = []
	_locs.clear()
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
	if _records().is_empty() and _resolved.is_empty():
		# No signals left (all erased or undone): held trains must not
		# keep following a stale cached decision forever.
		if not _decisions.is_empty() or not _grants.is_empty() or not _dismissed.is_empty() or not _held_seconds.is_empty():
			_forget_gone_signals()
		return
	_tick_clock += delta
	if _tick_clock >= TICK_SECONDS:
		var dt := _tick_clock
		_tick_clock = 0.0
		_tick(dt)


## Evaluates now (placement, tap, tests): aspects, decisions, timers.
func evaluate_now() -> void:
	_tick(0.0)


## The cached stopping decision for a train: {} when it may drive, else
## {"uid", "signal_uid", "queue", "track", "offset", "backoff", "dir"} —
## the stop point is `backoff` before the (track, offset) target along
## the train's live route, measured in the target's travel direction
## `dir` (the signal's, or the route segment's at a queue tail).
## Read-only; the train recomputes the distance.
func limit_for(train) -> Dictionary:
	return _decisions.get(train, {})


## Live distance from the train's leading vehicle to the decision's
## stop point along its selected route, or -1 when not on the route.
func live_distance(train, decision: Dictionary) -> float:
	if decision.is_empty() or world == null: return -1.0
	# Only a visit of the stop point in the decision's own direction
	# counts: on a loop the same point is also visited the wrong way,
	# and stopping for that visit would halt the train behind the red.
	# The direction travels with the decision (the signal's for a
	# signal stop, the route segment's at the tail for a queue stop,
	# whose target track may run against the signal's).
	var dir := float(decision.get("dir", 0.0))
	var d: float = train.distance_ahead_to(world._network, decision.track, float(decision.offset), LOOKAHEAD + 120.0, dir)
	return d - float(decision.backoff) if d >= 0.0 else -1.0


static func _front_index(train) -> int:
	return 0 if train._dir == train.facing else train.cars.size() - 1


## This tick's vehicle locations of a train (read once per tick).
func _locations(train) -> Array:
	if not _locs.has(train): _locs[train] = train.car_locations()
	return _locs[train]


func _front_loc(train) -> Dictionary:
	var locations: Array = _locations(train)
	return locations[_front_index(train)] if not locations.is_empty() else {}


func _tail_loc(train) -> Dictionary:
	var locations: Array = _locations(train)
	return locations[train.cars.size() - 1 - _front_index(train)] if not locations.is_empty() else {}


## The travel direction (relative the target track's offsets) of the
## route segment at distance `d` on `track`, or 0 when not there.
static func _dir_at(route: Array, d: float, track) -> float:
	for segment in route:
		if segment[0] == track and d >= float(segment[3]) - 0.001 and d <= float(segment[3]) + float(segment[4]) + 0.001:
			return float(segment[2])
	return 0.0


## The trains that count as obstacles: in the world, not inside a
## shed. Loose wagons are not trains and never count.
func _counting_trains() -> Array:
	var result: Array = []
	for train in world._trains:
		if is_instance_valid(train) and not train.cars.is_empty() and train.garage == null:
			result.append(train)
	return result


## The trains signals can hold: the counting trains plus a train
## leaving a shed whose leading vehicle is already outside the door
## (a red just outside the door must hold it like any other train;
## its inside vehicles still occupy nothing).
func _subject_trains(counting: Array) -> Array:
	var result: Array = counting.duplicate()
	for train in world._trains:
		if is_instance_valid(train) and not train.cars.is_empty() and train.garage != null and not result.has(train) and train.leaving_shed():
			result.append(train)
	return result


func _tick(dt: float) -> void:
	if world == null: return
	resolve_if_needed()
	_decisions.clear()
	_locs.clear()
	if _resolved.is_empty(): return
	var network = world._network
	var trains := _counting_trains()
	var subjects := _subject_trains(trains)
	# Each train's vehicles read once and indexed by track (typed
	# columns), so a section only reads vehicles on its own segments.
	var vehicles_by_track: Dictionary = {}
	for train in trains:
		for loc in _locations(train):
			var entry = vehicles_by_track.get(loc.track)
			if entry == null:
				entry = {"trains": [], "offsets": PackedFloat64Array()}
				vehicles_by_track[loc.track] = entry
			entry.trains.append(train)
			entry.offsets.append(float(loc.offset))
	# A leaving train is no counting train, but its vehicles that are
	# already outside the door occupy their sections like any other's.
	for train in subjects:
		if trains.has(train): continue
		for loc in _locations(train):
			if train.garage != null and train.garage.depth_of(float(loc.offset)) >= 0.0: continue
			var entry = vehicles_by_track.get(loc.track)
			if entry == null:
				entry = {"trains": [], "offsets": PackedFloat64Array()}
				vehicles_by_track[loc.track] = entry
			entry.trains.append(train)
			entry.offsets.append(float(loc.offset))
	var routes: Dictionary = {}
	for train in subjects:
		var front := _front_loc(train)
		routes[train] = network.route_ahead(front.track, float(front.offset), float(front.direction), LONG_BUDGET) if not front.is_empty() else []
	_ensure_sections(network)
	# Approach: walk each train's route once and collect the signals
	# on its segments, instead of every signal asking every train.
	# The nearest arriving train per signal decides the shown aspect.
	var approach_list: Dictionary = {}
	var cur_by_train: Dictionary = {}
	var nearest: Dictionary = {}
	var nearest_d: Dictionary = {}
	for train in subjects:
		var found: Dictionary = {}
		var collected: Array = []
		for segment in routes[train]:
			if float(segment[3]) > LONG_BUDGET: break
			var entry = _signals_by_track.get(segment[0])
			if entry == null: continue
			var seg_start := float(segment[1])
			var seg_dir := float(segment[2])
			var seg_travel := float(segment[3])
			var seg_len := float(segment[4])
			var uids: PackedInt64Array = entry.uids
			var offsets: PackedFloat64Array = entry.offsets
			var dirs: PackedFloat64Array = entry.dirs
			for i in uids.size():
				if dirs[i] != seg_dir: continue
				var ahead: float = (offsets[i] - seg_start) * seg_dir
				if ahead < -0.001 or ahead > seg_len + 0.001: continue
				var d := seg_travel + maxf(0.0, ahead)
				if d > LONG_BUDGET: continue
				var uid: int = int(uids[i])
				if found.has(uid): continue
				found[uid] = d
				collected.append([uid, d])
				if d < float(nearest_d.get(uid, INF)):
					nearest_d[uid] = d
					nearest[uid] = train
		approach_list[train] = collected
		cur_by_train[train] = found
	for sig in _resolved:
		sig["_nearest"] = nearest.get(int(sig.uid))
	# Occupancy per signal as [any vehicle inside, the only train
	# inside (null when mixed)]: the per-train aspect is then an O(1)
	# comparison. A signal far from every train costs one empty
	# lookup per section segment here.
	var occupancy: Dictionary = {}
	for sig in _resolved:
		var sec: Dictionary = sig._sec
		var only = null
		var any_inside := false
		var mixed := false
		var tracks: Array = sec.tracks
		var starts: PackedFloat64Array = sec.starts
		var sdirs: PackedFloat64Array = sec.dirs
		var travels: PackedFloat64Array = sec.travels
		var slens: PackedFloat64Array = sec.lens
		var section_len := float(sig.section_len)
		for s in tracks.size():
			var entry = vehicles_by_track.get(tracks[s])
			if entry == null: continue
			var vtrains: Array = entry.trains
			var voffsets: PackedFloat64Array = entry.offsets
			var start := starts[s]
			var dir := sdirs[s]
			var travel := travels[s]
			var slen := slens[s]
			for j in voffsets.size():
				var ahead: float = (voffsets[j] - start) * dir
				if ahead < -0.001 or ahead > slen + 0.001: continue
				if travel + maxf(0.0, ahead) > section_len: continue
				any_inside = true
				if not mixed:
					if only == null:
						only = vtrains[j]
					elif only != vtrains[j]:
						mixed = true
						only = null
		occupancy[int(sig.uid)] = [any_inside, only]
	_consume_passages(dt, subjects)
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
	_decide(subjects, routes, occupancy, approach_list)
	_prev_by_train = cur_by_train
	_update_hold_timers(dt, subjects, routes)
	# Publishing is for aspect changes only (resolve() publishes new
	# signals): the clock still advances every frame in step(), which
	# is all the arm animation needs between changes.


## The section routes from the signals, cut at the next signal valid
## for the same direction (excluding the signal itself). Recomputed
## only when the rails, the signals or a switch changed: the network
## revision counts switch changes, the resolve signature covers the
## tracks and records, and each signal's own place is listed too.
func _ensure_sections(network) -> void:
	var key: Array = [RailNetwork.revision, _resolve_gen]
	if key == _section_cache_key:
		if key == _sec_applied_key: return
		_sec_applied_key = key
		for sig in _resolved:
			var cached: Dictionary = _section_cache.get(int(sig.uid), {})
			if not cached.is_empty():
				sig["section_route"] = cached.route
				sig["section_len"] = cached.len
				sig["_sec"] = cached.sec
		return
	_section_cache_key = key
	_sec_applied_key = key
	_section_cache.clear()
	for sig in _resolved:
		var route: Array = network.route_ahead(sig.track, sig.offset, sig.dir, SECTION_LENGTH)
		var length := SECTION_LENGTH
		for other in _resolved:
			if other.uid == sig.uid: continue
			var d: float = RailNetwork.distance_on_route(route, other.track, other.offset, SECTION_LENGTH)
			if d > 1.0 and _dir_at(route, d, other.track) == other.dir:
				length = minf(length, d)
		# Typed columns for the occupancy walk: the plain segment
		# arrays stay for distance_on_route callers (passages).
		var sec := {"tracks": [], "starts": PackedFloat64Array(), "dirs": PackedFloat64Array(),
			"travels": PackedFloat64Array(), "lens": PackedFloat64Array()}
		for segment in route:
			sec.tracks.append(segment[0])
			sec.starts.append(float(segment[1]))
			sec.dirs.append(float(segment[2]))
			sec.travels.append(float(segment[3]))
			sec.lens.append(float(segment[4]))
		sig["section_route"] = route
		sig["section_len"] = length
		sig["_sec"] = sec
		_section_cache[int(sig.uid)] = {"route": route, "len": length, "sec": sec}


## The aspect one train sees: hand modes win; a granted pass (20 s
## rule) goes; else red while anyone but this train is in the section.
## `occupancy` is [any vehicle inside, sole train inside or null];
## `train` null gives the "no arrival" aspect (occupied by anyone).
func _aspect_green(sig: Dictionary, train, occupancy: Array) -> bool:
	var mode: int = _modes.get(sig.uid, MODE_AUTO)
	if mode == MODE_HAND_RED: return false
	if mode == MODE_HAND_GREEN: return true
	if train != null and not _grants.is_empty() and _grants.has([train, sig.uid]): return true
	return not occupancy[0] or occupancy[1] == train


## Whether `train`'s leading vehicle really crossed the signal since
## the last tick: it was before the signal at the previous tick
## (`prev_d` ahead of it), it moved since, and it is now just past
## the point. A train merely standing just past the signal (its
## next lap within look-ahead on a short loop) is not a passage and
## must not spend a green by hand or a 20 s grant.
func _crossed(sig: Dictionary, train, dt: float, prev_d: float) -> bool:
	if prev_d <= 0.001 or train._speed <= 0.01: return false
	var front := _front_loc(train)
	if front.is_empty(): return false
	var d: float = RailNetwork.distance_on_route(sig.section_route, front.track, float(front.offset), float(sig.section_len))
	if d < 0.0: return false
	var travelled := maxf(2.0, train._speed * dt + 2.0)
	return d <= travelled and prev_d <= travelled


## Green by hand lets exactly one train pass (then automatic again);
## a 20 s grant is spent by its train's passage. Both need the train
## to have been approaching at the previous tick within look-ahead.
func _consume_passages(dt: float, trains: Array) -> void:
	if dt <= 0.0: return
	for train in _prev_by_train.keys():
		if not trains.has(train): continue
		for uid in _prev_by_train[train].keys():
			var prev_d: float = float(_prev_by_train[train][uid])
			if prev_d > LOOKAHEAD: continue
			var sig: Dictionary = _sig_by_uid.get(int(uid), {})
			if sig.is_empty(): continue
			if not _crossed(sig, train, dt, prev_d): continue
			if int(_modes.get(int(uid), MODE_AUTO)) == MODE_HAND_GREEN:
				_modes[int(uid)] = MODE_AUTO
			_grants.erase([train, int(uid)])


## Braking distance the train needs to stop smoothly (its station
## formula inverted: speed cap sqrt(2*a*s) + 8).
static func _needed(train) -> float:
	var over: float = maxf(train._speed - 8.0, 0.0)
	return over * over / (2.0 * TrainScript.ACCEL)


## The stopping decision per train: the nearest red signal ahead
## (too close to stop smoothly: dismissed for this approach and the
## train goes on) and the queue behind a held train. Only trains
## held by a signal count as queue obstacles.
func _decide(trains: Array, routes: Dictionary, occupancy: Dictionary, approach_list: Dictionary) -> void:
	var present: Dictionary = {}
	for train in trains:
		var route: Array = routes[train]
		var needed := _needed(train)
		var best_stop := INF
		var best := {}
		for entry in approach_list.get(train, []):
			var uid: int = int(entry[0])
			var d: float = float(entry[1])
			if d > LOOKAHEAD + STOP_BEFORE: continue
			var key := [train, uid]
			present[key] = true
			if _dismissed.has(key): continue
			var sig: Dictionary = _sig_by_uid.get(uid, {})
			if sig.is_empty(): continue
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
				best = {"uid": uid, "signal_uid": uid, "queue": false, "track": sig.track, "offset": sig.offset, "backoff": STOP_BEFORE, "dir": sig.dir}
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
				best = {"uid": int(other._held_signal_uid), "signal_uid": int(other._held_signal_uid), "queue": true, "track": tail.track, "offset": float(tail.offset), "backoff": QUEUE_CENTRE, "dir": _dir_at(route, d_tail, tail.track)}
		if not best.is_empty():
			_decisions[train] = best
	# A dismissal lasts for one approach: forget it once the signal is
	# no longer ahead, and whenever the train is held or stopped.
	# Validity first: the train may have been freed since the tick
	# that dismissed it, and a freed instance answers nothing.
	for key in _dismissed.keys():
		var train = key[0]
		if not is_instance_valid(train) or train.signal_held or train.stopped or not present.has(key):
			_dismissed.erase(key)


## The 20 s rule: a train held in front of an automatic red is let
## through once (grant spent by its passage, see _consume_passages).
## Only the train standing at the signal itself counts: a queued
## train behind a held leader collects none of its leader's time (it
## would otherwise run through the moment it reaches the signal).
## A red by hand has no limit. Stale grants (train left) are dropped.
func _update_hold_timers(dt: float, trains: Array, routes: Dictionary) -> void:
	for train in trains:
		var decision: Dictionary = _decisions.get(train, {})
		var at_signal: bool = train.signal_held and not decision.is_empty() and not bool(decision.get("queue", false))
		if dt > 0.0 and at_signal and int(train._held_signal_uid) > 0:
			_held_seconds[train] = float(_held_seconds.get(train, 0.0)) + dt
			var uid: int = int(train._held_signal_uid)
			if float(_held_seconds[train]) >= HOLD_LIMIT_SECONDS and int(_modes.get(uid, MODE_AUTO)) == MODE_AUTO:
				_grants[[train, uid]] = true
		elif not at_signal:
			_held_seconds.erase(train)
	for key in _held_seconds.keys():
		if not is_instance_valid(key) or not trains.has(key):
			_held_seconds.erase(key)
	for key in _grants.keys():
		var train = key[0]
		var uid: int = int(key[1])
		if not is_instance_valid(train) or not trains.has(train):
			_grants.erase(key)
			continue
		var prev: Dictionary = _prev_by_train.get(train, {})
		if not prev.has(uid) and not (train.signal_held and int(train._held_signal_uid) == uid):
			_grants.erase(key)


## True while any arm is still moving (views redraw only then).
func animating() -> bool:
	for live in _live.values():
		if sim_time - float(live.changed_at) < 0.4: return true
	return false
