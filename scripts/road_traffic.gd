extends Node
## Small fixed steps, exclusive junctions and capsule spacing keep traffic calm.
const Car := preload("res://scripts/road_car.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
const Stats := preload("res://scripts/simulation_stats.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const RailNetwork := preload("res://scripts/rail_network.gd")
const ForestRoad := preload("res://scripts/forest_road.gd")
const MAX_CARS := 32
const GAP := 21.0
const TURN_GAP := 19.0  # Two nine-unit bodies, plus clearance in tight turns.
const APPROACH := 26.0
const JUNCTION_APPROACH := 40.0  # Keep waiting noses outside turning traffic.
## Waiting line at a signalized junction: a little farther back, so even a
## long bus stops clear of the crossing street and its signal post.
const SIGNAL_APPROACH := 52.0
## Two arms of one junction whose directions have a cosine of at least this run
## alongside each other (a sharp or tangent join). Their lanes then need a longer trim.
## Two arms of a corner (a two-port node) count at any bend, see _junction_trim.
const ACUTE_DOT := 0.4
## Two arms of a two-port node whose directions have a cosine above this bend into a corner
## (about 135° or less between them); a cosine at or below it runs on nearly straight.
const STRAIGHT_DOT := -0.7
## Lanes of such arms closer than this are in each other's way.
const ACUTE_LANE_CLEARANCE := 28.0
## Room kept beyond the last such overlap, for the nose of a waiting car.
const ACUTE_RESERVE := 16.0
## The longest trim of an acute arm, a little beyond the blend of a road's bend.
const MAX_ACUTE_TRIM := 128.0
const YIELD_AFTER := 2.0
## Right of way at junctions of three or more roads: a vehicle gives way to one
## approaching from its right within this distance of the junction end of its road.
const PRIORITY_REACH := 110.0
## How far before the entry of a railway crossing block closed by a red
## signal a waiting vehicle still calls for that signal's green.
const BLOCK_ENTRY_REACH := Car.BUS_HALF_LENGTH + 48.0
## Arms closer to straight ahead or straight back than this (sine of the angle)
## are not on the right.
const PRIORITY_SIDE := 0.2
## After this long giving way, the vehicle that has waited longest goes first,
## which breaks a circle of cars each waiting for the next one.
const PRIORITY_PATIENCE := 1.5
## Nobody gives way for longer than this; the junction stays exclusive anyway.
const PRIORITY_GIVE_UP := 4.5
## A vehicle leaving a junction more than this angle (radians) away from straight
## ahead turns left or right; within it, it goes straight on.
const TURN_STRAIGHT := 0.6
## Switches off the rule that a vehicle turning left gives way to oncoming traffic
## (only for tests that prove the rule matters).
var left_turn_rule := true
## Junction signs (road_signs.gd): a vehicle on a minor road gives way to every
## vehicle coming along the main road. After this long it may go anyway, and the
## main road then waits for it, so a steady stream never shuts a side road for good.
const SIGN_GIVE_UP := 8.0
## STOP: a vehicle on a minor road stands this long at the line before it gives
## way as at the other signs, even when nothing is coming.
const STOP_SECONDS := 1.0
const STOP_LINE_TOLERANCE := 0.5
## A vehicle that has to wait at the junction brakes towards the stop line at
## this share of its acceleration, so it stops smoothly instead of at once.
const HOLD_BRAKE := 0.7
## What the junction ahead asks of a vehicle (see _junction_hold).
enum { HOLD_NONE, HOLD_OWN, HOLD_FREE, HOLD_OWNED, HOLD_GIVE_WAY }
## A vehicle in a bus terminal loop frees its entrance after this much of the
## loop, so the next one drives in and queues behind it instead of outside.
const TERMINAL_RELEASE := 48.0
## Vehicles on one road in opposite directions ignore each other this far apart along it.
const ONCOMING_REACH := 120.0
## Entering a loop only needs the first stretch free; the rest is followed live.
const TERMINAL_ENTRY_CHECK := 70.0
## A slow frame catches up at most this much road time. Without the cap each
## slow frame schedules more 1/60 s substeps and makes the next frame slower.
const MAX_FRAME_CATCH_UP := 4.0 / 60.0
## Fine road steps keep 60 FPS motion exactly as before. A slow frame uses
## coarser steps instead of repeating every rule many times per frame.
const FINE_STEP := 1.0 / 60.0
## Longest step a slow frame may use. A frame up to this long is one pass over
## every car; with 1/30 a frame above 33 ms doubled the passes (and the work)
## exactly when the game was already slow (A7, 32 cars: P95 48 -> 35 ms).
const SLOW_FRAME_STEP := 1.0 / 20.0
## A variable so benchmarks can compare other steps with the shipped one.
var slow_frame_step := SLOW_FRAME_STEP
## A bus that owns a junction and will swing through a bend of more than this
## angle (radians) claims the whole sweep of that bend before it starts: nobody
## else drives into it, so no one is left standing inside a bend the bus needs.
## Cannot raise to 1.5 rad or restrict to buses already stopped at the line:
## the hairpin fixtures need claims on the 0.89 rad lap-2 bend and while the
## bus approaches the line (rem 16..24 px).
const CLAIM_MIN_TURN := 0.35
## Switch for the claim above, so a test can prove that it matters.
var bus_claims := true
## After two vehicles have blocked only each other (no pedestrian, signal,
## crossing, STOP, leader or third vehicle involved) for this long, that pair
## stops testing spacing against each other until they clear.
const MUTUAL_BLOCK_SECONDS := 3.0
## Do not run sole-blocker scans until a vehicle has already stalled this long;
## keeps transient single-frame refusals free on the hot path.
const MUTUAL_BLOCK_TRACK_AFTER := 0.5
## Time limit for a pass. If the bodies still overlap, end it at safe spacing.
const PASS_THROUGH_MAX_SECONDS := 8.0
## After the cap, a pair where neither vehicle has moved for this long gets the
## winner's normal excuse back; if still nothing moves for another such interval
## the pair ends outright (the cap above still counts it only once).
const PASS_SEPARATING_STILL_SECONDS := 2.0
## Distance the winner drives before the yielder is also excused, and distance
## each vehicle drives before a close excuse can end.
const PASS_THROUGH_CLEAR_MOVE := 4.0
## If the winner makes no progress for this long, excuse the yielder too so a
## pair where only the yielder can move still clears.
const PASS_THROUGH_WINNER_STALL := 0.5
## Wait before re-opening a pair that hit PASS_THROUGH_MAX_SECONDS (doubles per
## repeated cap up to 60 s), so a pinned pair cannot cycle 8 s / 3 s forever.
const PASS_THROUGH_BACKOFF_SECONDS := 6.0
## Switch for mutual-block pass-through, so tests can prove that it matters.
var pass_through_enabled := true
## Cumulative pass-through diagnostics (kept across adopt_network for one world run).
var pass_through_count := 0
var pass_through_total_seconds := 0.0
var pass_through_max_seconds := 0.0
var pass_through_capped_count := 0
const TRAIN_BODY_HALF := 15.0
const TRAIN_CROSSING_WINDOW := 72.0
## How far before a held crossing group (or an occupied crossing) an incoming
## train stops. The stopped locomotive must stay clear of the road corridor
## beside the track, including turn curves that run alongside the rails past
## the crossing point: stopping only 60 px ahead left a turning car trapped
## between the locomotive beside it and the car behind.
const TRAIN_HOLD_MARGIN := 120.0
const CAR_BODY_HALF := 9.0
const CROSSING_REVERSE_SPEED := 22.0
## Sideways acceleration a vehicle accepts in a bend: speed = sqrt(this / curvature).
const LATERAL_ACCEL := 40.0
const MIN_CORNER_SPEED := 24.0
## Extra room kept behind the vehicle in front, beyond the spacing rule.
const FOLLOW_MARGIN := 6.0
const LEAD_REACH := 140.0
## Overtaking: faster while out in the oncoming lane, and how long a lane change takes.
const PASS_BOOST := 1.25
const PASS_LANE_TIME := 0.7
const PASS_CLEAR := 10.0
## A car that pulls out gives up if an oncoming vehicle comes this close.
const PASS_ABORT_REACH := 240.0
## While overtaking the oncoming lane belongs to the passer, per edge.
var _components: Dictionary = {}
var _passers: Dictionary = {}
var world
var dirty := false
var _paths: Array = []
var _owners: Dictionary = {}
## Sweeps claimed by the buses that own a junction (see _refresh_claims), rebuilt
## once per substep; empty (so free) while no bus waits to swing through a bend.
## _claim_cache keeps each sweep while its bus keeps the same plan.
var _claims: Array = []
var _claim_cache: Dictionary = {}
var _claim_spare: Dictionary = {}
var _saw_bus := false
## Active mutual-block pass-through pairs and sole-obstacle wait tracking.
## Empty in ordinary traffic (one branch per substep / per spacing query).
## _pass_partner holds directional excuses. _pass_active counts each vehicle's
## pairs, including the several one-way pairs an obstructed junction owner needs.
var _pass_pairs: Array = []
var _pass_partner: Dictionary = {}
var _pass_active: Dictionary = {}
var _separating_pass: Dictionary = {}
var _pass_cooldown: Dictionary = {}
var _block_target: Dictionary = {}
var _block_since: Dictionary = {}
## Co-blockers a follower edge rested on when recorded in _advance (car ->
## Array of vehicles); revalidated before a pair that rests on them opens.
var _follow_co_blockers: Dictionary = {}
var _targeted_by: Dictionary = {}
## Cars continuously held by vehicle spacing 0.5..16 px before an uncompleted
## STOP line (car -> _sim_time); empty in ordinary traffic.
var _spacing_stop_since: Dictionary = {}
var _has_blocks := false
## Scratch state populated only on 2 Hz stalled probe frames inside _advance(),
## so moving cars pay zero extra locals or hash lookups.
var _pb_sole: Node2D = null
var _pb_ambig := false
var _pb_rule := false
var _pb_probed := false
var _pb_skipped := false
var _pb_node := -1
var _pb_trim := 0.0
var _pb_stop := 0.0
var _pb_limit := -1.0
var _pb_dist := 0.0
var _pb_refused := false
var _pb_refused_pose := Vector2.ZERO
var _pb_refused_angle := 0.0
## Live traffic light controllers by junction node (see sync_signals):
## {"phase", "next_phase", "state", "elapsed", "conflict_wait", "key"}.
## Empty while no junction carries signals, so signaling costs one check.
var _signal_states: Dictionary = {}
## Last "id" given to a controller. A controller keeps its id while it runs
## undisturbed and gets a new one when created or reset by a network edit.
var _signal_ids := 0
## Bumped by every committing sync_signals; caches keyed by the resolved
## signal set (see _signal_exit_info) compare against it.
var _signal_serial := 0
## Pedestrian demand by junction node and blocked vehicle group: node ->
## {group: _sim_time of the last wait call}. A waiting figure refreshes its
## entry every 0.15 s; entries older than TrafficLights.PED_DEMAND_HOLD go.
var _ped_demand: Dictionary = {}
var _blocks: Array = []
var _stops: Array = []
var _body_half := Car.HALF_LENGTH
var _blocks_serial := 0
# Where cars hold crossing groups, shared by every train until a car moves.
var _presence_key: Array = []
var _presence: Dictionary = {}
# Crossing closure by feature for one substep; trains and barriers hold still
# while cars move, so every car may reuse the answer. Null outside step().
var _closed_memo = null
const SPACING_CELL := 96.0
const GRID_FROM_CARS := 12
var _using_spacing_grid := false
var _spacing_grid: Dictionary = {}
var _spacing_cells: Dictionary = {}
var _turning_cars: Dictionary = {}
## Search structures. Each replaces a scan of every car or every crossing by a
## lookup of the few that can matter, and gives the same answers as the scan;
## the flags exist so a benchmark can switch each one off and compare.
var idx_crossings := true
var idx_leader := true
var idx_candidates := true
var idx_grid_once := true
## Cheap exact tests in front of the crossing and zebra-signal searches (position cells, see
## _zone_cells; links of the car's edge, see _ped_signal_limit); same answers either way.
var opt_crossing_queries := true
## Skips, inside _advance, the checks that cannot change anything for the car's
## position on its edge (see _advance); same answers either way.
var opt_free_fast_path := true
## Geometry that depends only on the road network is looked up before it is worked out (see
## _trim); same answers either way.
var opt_static_memo := true
## Edges that carry a link of a pedestrian signal, collected once per step() (the
## layout cannot change inside one); only valid while _ped_link_edges_ready.
var _ped_link_edges: Dictionary = {}
var _ped_link_edges_ready := false
const _EMPTY: Array = []
var _blocks_by_road: Dictionary = {}
var _crossings_by_road: Dictionary = {}
var _union_cache: Dictionary = {}
var _roads_scratch := PackedInt32Array()
var _index_serial := -1
var _index_blocks := -1
var _index_crossings := -1
## Cells of CROSSING_CELL map units touched by a crossing block's bounds or a
## crossing's search disk (_zone_cells), or by a disk alone (_disk_cells). A
## point in no such cell lies outside every bounds and disk the position tests
## of on_crossing and _crossing_obstacle use, so they cannot match there.
## Rebuilt with the crossing index; _zone_ok is false when some bounds or
## radius is missing, which switches the cells off.
const CROSSING_CELL_INV := 1.0 / 128.0
const CROSSING_CELL_ROW := 65536
var _zone_cells: Dictionary = {}
var _disk_cells: Dictionary = {}
var _zone_ok := false
var _lead_buckets: Dictionary = {}
var _lead_keys: Dictionary = {}
var _lead_active := false
## Reused by _leader: _advance consumes the answer before asking again.
var _leader_result: Dictionary = {}
var _candidates: Array = []
## The crossing presence is reused while the frame, the layout and every car's
## signature (see _presence_signature_same) match.
var _presence_frame := -1
var _presence_serial := -1
var _presence_crossings := -1
var _presence_cars := -1
var _presence_ids := PackedInt64Array()
var _presence_floats := PackedFloat64Array()
## Zebra crossings with a walking figure on or right before them, refreshed once
## per substep. Empty means the traffic pays just one branch per car.
var _pedestrian_blocks: Array = []
var _pedestrian_by_road: Dictionary = {}
## Per junction node: incoming lane keys (as in the leader index) and outward
## directions of its roads. Cleared with every road network change.
var _arm_cache: Dictionary = {}
## Junction trims (see _trim) for the network serial in _trim_serial, raised and unraised.
var _trim_cache: Dictionary = {}
var _trim_cache_unraised: Dictionary = {}
var _trim_serial := -1
## Road time driven so far (never saved). A vehicle giving way remembers when it
## started, so all drivers compare the same waits within a step.
var _sim_time := 0.0
## Reseeded for each exit prediction (see _exit_arm), so it never allocates.
var _exit_draw := RandomNumberGenerator.new()
## Junction snapshot for one substep: per junction node the side-road winner and
## the left-turn winner (see _junction_winners), worked out before any car moves,
## so every driver reads the same answer whatever order cars move in. Covers the
## junctions where some driver was giving way in the previous substep; nobody can
## have waited long enough to win anywhere else. Null outside step().
var _snapshot = null
## Junction nodes where someone gives way in this substep: the next snapshot
## covers them.
var _active_nodes: Dictionary = {}
var _active_spare: Dictionary = {}
var _snapshot_store: Dictionary = {}
## Readiness of a waiting car (see _ready_at_line), once per car and substep.
var _ready_memo: Dictionary = {}
## The side-road winner of each junction in the last snapshot, so a car that stops
## being the winner loses its protection.
var _last_give_up: Dictionary = {}
## Counts substeps; a car remembers the one it last moved in (see _start_progress).
var _substep_serial := 0
## Whether a planned turn runs through a protected crossing block, by turn shape
## and block. Pure geometry, so a car waiting at a closed block does not search
## the road again every step; cleared when the blocks are rebuilt.
var _turn_over_block: Dictionary = {}
const _NO_WINNERS := {"give_up": null, "left": null}


func _process(delta: float) -> void:
	if world.simulation_paused: return
	if world.is_pointer_busy(): return
	if dirty: reconcile()
	Probe.begin("traffic.process")
	run_frame(delta)
	Probe.end()


## What one rendered frame of `delta` seconds advances the road traffic.
func run_frame(delta: float) -> void:
	step(minf(delta, MAX_FRAME_CATCH_UP), slow_frame_step if delta > 1.5 * FINE_STEP else FINE_STEP)


func step(delta: float, max_step := FINE_STEP) -> void:
	if world.simulation_paused: return
	var steps := maxi(1, ceili(minf(delta, 0.25) * 60)) if max_step == FINE_STEP else maxi(1, ceili(minf(delta, 0.25) / max_step - 0.0001))
	Probe.count("traffic.frames_with_steps")
	_collect_ped_link_edges()
	for _substep in steps:
		Probe.count("traffic.substeps")
		var dt := minf(delta, 0.25) / steps
		_sim_time += dt
		_substep_serial += 1
		_closed_memo = {}
		_prepare_pedestrian_blocks()
		if not _passers.is_empty(): _forget_passers()
		if world._cars.size() >= GRID_FROM_CARS and (_substep == 0 or not idx_grid_once):
			Probe.begin("traffic.grid_build")
			_build_spacing_grid()
			Probe.end()
		if _substep == 0 and idx_leader: _build_lead_index()
		for node in _owners.keys():
			var car = _owners[node]
			if not is_instance_valid(car) or car not in world._cars or car.road < 0:
				_owners.erase(node)
				continue
			if car.turn.is_empty() and car.edge >= 0 and not on_crossing(car) and not _leader(car).is_empty():
				_owners.erase(node)
				car.held_node = -1
				continue
			# Stopped by the child before its turn: it does not keep the junction,
			# unless it stands on a level crossing and has to clear it first.
			if car.stopped and car.turn.is_empty() and not on_crossing(car):
				_owners.erase(node)
				car.held_node = -1
				continue
			var leaving := false
			if car.road >= 0 and car.edge >= 0 and car.turn.is_empty():
				var edge: Dictionary = world._roads.network.edges[car.edge]
				var origin: int = edge.from if car.direction > 0 else edge.to
				# A returning road can have the same junction at both ends.
				# Its incoming car still owns the junction while near the far end.
				leaving = origin == node and car.progress >= _trim(car.edge, origin) - 0.01 and (edge.from != edge.to or car.progress < edge.length * 0.5)
			var inside_loop: bool = car.turn.get("terminal", false) and car.turn.distance > TERMINAL_RELEASE
			if leaving or inside_loop or (car.turn.is_empty() and car.position.distance_to(world._roads.network.nodes[node].position) > _release_distance(car, node)):
				_owners.erase(node)
		if not _pass_pairs.is_empty() or (pass_through_enabled and _block_target.size() >= 2): _refresh_pass_pairs()
		if bus_claims and _saw_bus and not _owners.is_empty(): _refresh_claims()
		elif not _claim_cache.is_empty(): _claim_cache.clear()
		if not world._roads.signal_nodes.is_empty(): _step_signals(dt)
		_take_snapshot()
		var saw_bus := false
		for car in world._cars:
			if car.kind == "bus": saw_bus = true
			if car.road < 0: continue
			Probe.begin("traffic.advance")
			_advance(car, dt)
			Probe.end()
			if _using_spacing_grid:
				Probe.begin("traffic.grid_index")
				_index_spacing_car(car)
				Probe.end()
			if _lead_active: _index_lead_car(car)
		_saw_bus = saw_bus
	_closed_memo = null
	_snapshot = null
	_claims.clear()
	_ped_link_edges_ready = false
	_clear_spacing_grid()
	_clear_lead_index()


func _collect_ped_link_edges() -> void:
	_ped_link_edges.clear()
	_ped_link_edges_ready = false
	if not opt_free_fast_path or world == null or world.get("_roads") == null: return
	for links in world._roads.ped_signal_by_node.values():
		for link in links: _ped_link_edges[int(link.get("edge", -1))] = true
	_ped_link_edges_ready = true


## A figure walking over a zebra has the right of way: the occupied crossings are
## collected once for the whole substep, never per car. With no walker the list
## stays empty and no road segment is examined.
func _prepare_pedestrian_blocks() -> void:
	_pedestrian_by_road.clear()
	if world._walkways == null or world._walkways.pedestrian_crossings.roads.is_empty():
		_pedestrian_blocks = _EMPTY
		return
	_pedestrian_blocks = world._walkways.occupied_road_crossings()
	for crossing in _pedestrian_blocks:
		if not _pedestrian_by_road.has(crossing.road): _pedestrian_by_road[crossing.road] = []
		_pedestrian_by_road[crossing.road].append(crossing)


## Distance to the stop line before an occupied zebra, or -1 when the car may go.
## A car already past the line (on the zebra) is allowed to clear it.
func _pedestrian_limit(car: Node2D, horizon: float) -> float:
	var nearest := INF
	for crossing in _pedestrian_by_road.get(car.road, _EMPTY):
		var stop: float = crossing.offset - car.direction * (crossing.get("stop_half", crossing.half) + car.body_half_length() + 2.0)
		var ahead: float = (stop - car.offset) * car.direction
		if crossing.closed: ahead = fposmod(ahead, crossing.length)
		if ahead < -0.01 or ahead > horizon: continue
		nearest = minf(nearest, ahead)
	return nearest if is_finite(nearest) else -1.0


func _advance(car: Node2D, delta: float) -> void:
	Stats.advance_calls += 1
	# Where the car stood when this substep began, for drivers judged after it.
	car.step_from = car.progress
	car.step_lane = car.edge * 2 + (1 if car.direction > 0 else 0)
	car.step_serial = _substep_serial
	var network = world._roads.network
	if car.edge < 0 or car.edge >= network.edges.size(): return
	var clearing := on_crossing(car)
	if car.crossing_retreat:
		if not clearing: car.crossing_retreat = false
		elif _back_up(car, delta):
			if _has_blocks: _clear_block(car)
			_forget_right_of_way(car)
			return
	if car.kind == "bus" and not clearing:
		if car.waiting_stop != null and (not is_instance_valid(car.waiting_stop) or car.waiting_stop not in world._features or (not car.turn.get("terminal", false) and (car.waiting_stop.road != car.road or car.waiting_stop.direction != car.direction or absf(car.waiting_stop.dock_offset - car.offset) > 3))):
			car.dwell_remaining = 0
			car.waiting_stop = null
		if car.loading_holds > 0 or (car.dwell_remaining > 0 and not car.stopped):
			if car.loading_holds == 0: car.dwell_remaining = maxf(0, car.dwell_remaining - delta)
			car.speed = 0
			if _has_blocks: _clear_block(car)
			_forget_right_of_way(car)
			car.refresh_visual()
			return
	if car.stopped and not clearing:
		car.speed = 0
		if _has_blocks: _clear_block(car)
		_forget_right_of_way(car)
		return
	# A passer far out in the oncoming lane no longer follows the car it overtakes.
	var lead: Dictionary = _leader(car) if car.turn.is_empty() and car.lane_mix > -0.6 else {}
	# A pass may finish its turn on the same lane as its yielder. While their
	# bodies overlap, following that yielder would stop the pass inside it.
	var clearing_partner := not lead.is_empty() and _pass_excused(car, lead.car) and _car_gap(car.position, car.rotation, lead.car, car) < TURN_GAP
	if clearing_partner:
		var overlapping: Array = []
		for other in _pass_partner[car]:
			if _car_gap(car.position, car.rotation, other, car) < TURN_GAP: overlapping.append(other)
		lead = _leader(car, overlapping)
	if not clearing_partner and car.kind == "car" and car.turn.is_empty() and car.pass_phase == 0 and not lead.is_empty(): _try_pass(car, delta, lead)
	var maximum: float = _cruise_speed(car, lead)
	if lead.is_empty() and car.turn.is_empty() and car.lane_mix > -0.6 and car.edge >= 0:
		var approach: Dictionary = network.edges[car.edge]
		var ahead_node: int = approach.to if car.direction > 0 else approach.from
		var turning_owner = _owners.get(ahead_node)
		if is_instance_valid(turning_owner) and turning_owner != car and not turning_owner.turn.is_empty() and turning_owner.edge == car.edge and turning_owner.direction == car.direction and turning_owner.turn.distance < 48.0:
			maximum = minf(maximum, _follow_speed(car, {"car": turning_owner, "distance": car.position.distance_to(turning_owner.position)}))
	var hold := HOLD_NONE
	if car.turn.is_empty():
		var hold_edge: Dictionary = network.edges[car.edge]
		# Far from the junction ahead _junction_state answers HOLD_NONE before it looks at anything,
		# and _junction_hold then only clears the car's right-of-way state.
		if opt_free_fast_path and hold_edge.length - car.progress > maxf(PRIORITY_REACH, _trim(car.edge, hold_edge.to if car.direction > 0 else hold_edge.from) + 50.0):
			car.junction_held = false
			car.priority_since = -1.0
			car.won_since = -1.0
			car.signal_side = 0
		else: hold = _junction_hold(car, lead.is_empty())
	if hold == HOLD_OWNED or hold == HOLD_GIVE_WAY: maximum = minf(maximum, _hold_speed(car))
	var pedestrian_limit := -1.0
	if not _pedestrian_by_road.is_empty() and car.turn.is_empty() and car.edge >= 0:
		pedestrian_limit = _pedestrian_limit(car, 180.0)
		if pedestrian_limit >= 0.0:
			if pedestrian_limit <= 0.5: maximum = 0.0
			else: maximum = minf(maximum, sqrt(2.0 * Car.ACCEL * 0.9 * maxf(0.0, pedestrian_limit - 4.0)) + 2.0)
	# A linked zebra ahead on a red vehicle aspect: stop before the zebra,
	# never on it, so the waiting cars stay clear of a green pedestrian
	# crossing (see _ped_signal_limit).
	var ped_signal_limit := -1.0
	# An edge without a pedestrian signal link has nothing to ask (_ped_signal_limit answers -1).
	if car.turn.is_empty() and car.edge >= 0 and not world._roads.ped_signal_by_node.is_empty() and not (_ped_link_edges_ready and not _ped_link_edges.has(car.edge)):
		ped_signal_limit = _ped_signal_limit(car, lead.is_empty())
		if ped_signal_limit >= 0.0:
			if ped_signal_limit <= 0.5: maximum = 0.0
			else: maximum = minf(maximum, sqrt(2.0 * Car.ACCEL * 0.9 * maxf(0.0, ped_signal_limit - 4.0)) + 2.0)
	car.speed = move_toward(car.speed, maximum, Car.ACCEL * delta)
	var distance: float = car.speed * delta
	if pedestrian_limit >= 0.0: distance = minf(distance, pedestrian_limit)
	if ped_signal_limit >= 0.0: distance = minf(distance, ped_signal_limit)
	var bus_stop: Dictionary = _next_bus_stop(car) if car.kind == "bus" and car.turn.is_empty() else {}
	if not bus_stop.is_empty():
		car.speed = minf(car.speed, sqrt(2 * Car.ACCEL * bus_stop.distance) + 8)
		distance = minf(distance, bus_stop.distance)
	var old: Vector2 = car.position
	var old_angle: float = car.rotation
	var old_offset: float = car.offset
	var obstructing_train: Node2D
	var stalled_on_crossing: bool = clearing and car.wait_seconds >= YIELD_AFTER
	# Sole-blocker scans only run twice per second once a vehicle has stalled
	# MUTUAL_BLOCK_TRACK_AFTER seconds (same cadence idea as _free_exit), keeping
	# moving cars, waiting queues and red lights off the hot path.
	var probe_block := false
	if car.wait_seconds >= MUTUAL_BLOCK_TRACK_AFTER - delta and floori((car.wait_seconds + delta) * 2.0) > floori(car.wait_seconds * 2.0):
		probe_block = true
		_pb_sole = null
		_pb_ambig = false
		_pb_rule = false
		_pb_probed = false
		_pb_skipped = false
		_pb_node = -1
		_pb_refused = false
	if not car.turn.is_empty():
		var previous: float = car.turn.distance
		if car.kind == "bus" and car.turn.get("terminal", false) and not car.turn.served:
			var remaining: float = maxf(0, car.turn.stop_at - previous)
			car.speed = minf(car.speed, sqrt(2 * Car.ACCEL * remaining) + 8)
			distance = minf(car.speed * delta, remaining)
		car.turn.distance = minf(car.turn_curve.get_baked_length(), previous + distance)
		car.pose()
		if not clear_pose(car, car.position, car.rotation, old, old_angle, false, true):
			if stalled_on_crossing: obstructing_train = _crossing_obstacle(car.position, car.rotation, car, old)
			if probe_block:
				_pb_probed = true
				if obstructing_train == null and _crossing_clear(car.position, car.rotation, car, old, old_angle):
					var hit := _sole_blocker(car, car.position, car.rotation, TURN_GAP, old, old_angle, true, false, true)
					if hit == null: _pb_ambig = true
					else: _pb_sole = hit
				else: _pb_rule = true
			car.turn.distance = previous
			car.position = old
			car.rotation = old_angle
			car.speed = 0
		elif car.kind == "bus" and car.turn.get("terminal", false) and not car.turn.served and car.turn.distance >= car.turn.stop_at - 0.001:
			car.turn.served = true
			car.waiting_stop = terminal_for(car.turn.road, -car.turn.direction)
			car.dwell_remaining = Car.STOP_SECONDS
			car.speed = 0
			if car.waiting_stop != null and world.get("_helpers") != null: world._helpers.arrive_bus(car, car.waiting_stop)
		elif car.turn.distance >= car.turn_curve.get_baked_length() - 0.001:
			car.road = car.turn.road
			car.offset = car.turn.offset
			car.direction = car.turn.direction
			car.turn = {}
			car.turn_node = -1
			bind_car(car)
			car.plan = {}
			car.pose()
	else:
		var edge: Dictionary = network.edges[car.edge]
		var node: int = edge.to if car.direction > 0 else edge.from
		var trim := minf(_trim(car.edge, node), maxf(0, edge.length - car.progress))
		var stop: float = edge.length - trim
		# The limit only shortens this move or gates the junction against 8 and
		# trim, so closed groups beyond all three cannot change this step.
		var limit := _crossing_limit(car, maxf(maxf(distance, trim), 8.0) + 1.0)
		if limit >= 0: distance = minf(distance, limit)
		if car.progress >= edge.length - _approach_reach(trim):
			if lead.is_empty() and not _owners.has(node) and (limit < 0 or limit > 8) and hold != HOLD_GIVE_WAY:
				_owners[node] = car
				car.held_node = node
			if car.plan.is_empty(): car.plan = _plan(car, node, trim)
			if _owners.get(node) != car: distance = minf(distance, maxf(0, stop - car.progress))
		if car.plan.has("start_progress"):
			if _owners.get(node) != car or not lead.is_empty() or absf(car.progress - car.plan.start_progress) > 0.001:
				_drop_early_plan(car)
			else:
				stop = car.plan.start_progress
		if car.progress + distance >= stop and not car.plan.is_empty():
			# An early recovery starts before the line (`stop` rewritten above): judge a pedestrian
			# and a bus stop by the whole remaining approach to the original line, not by the pose.
			var room: float = maxf(0.0, edge.length - trim - car.progress) + 0.01
			var ready: bool = (
				lead.is_empty() and _owners.get(node) == car
				and (pedestrian_limit < 0.0 or pedestrian_limit > room)
				and (ped_signal_limit < 0.0 or ped_signal_limit > room)
				and (bus_stop.is_empty() or float(bus_stop.distance) > room)
			)
			# The lane limit already prevented reaching a line within a closed
			# approach. From the line, the chosen turn has its own crossing checks.
			if ready and not _separating_pass.has(car) and not _turn_blocked(car) and not _entry_reserved(car.plan):
				if _maneuver_clear(car, car.plan):
					car.progress = stop
					car.pose()
					car.turn = car.plan.duplicate(true)
					for key in ["angle", "node", "exit", "start_progress", "stop_rescued"]: car.turn.erase(key)
					car.turn["distance"] = 0.0
					car.turn_node = node
					car.turn_curve = Car.curve_from(car.turn.points)
					# Mix the saved choice state: incrementing at every turn traps
					# cars in the same two exits after a dead-end round trip.
					car.choice = (car.choice * 48271 + 1) % 2147483647
				else:
					if probe_block:
						# Fast 2 Hz plan probe when another car already targets this one;
						# slow 1 Hz fallback after 1 s breaks plan-vs-plan mutual blocks.
						if _targeted_by.has(car) or (car.wait_seconds + delta >= 1.0 and floori(car.wait_seconds + delta) > floori(car.wait_seconds)):
							_pb_probed = true
							var blockers: Array = []
							var _clear := _maneuver_clear(car, car.plan, blockers)
							if blockers.size() > 1: _recover_blocked_turn(car, blockers)
							var hit: Node2D = blockers[0] if blockers.size() == 1 else null
							if hit == null: _pb_ambig = true
							elif _pb_sole == null: _pb_sole = hit
							elif _pb_sole != hit: _pb_ambig = true
						else:
							_pb_skipped = true
					if car.plan.has("start_progress"): _drop_early_plan(car)
					distance = minf(distance, maxf(0, stop - car.progress))
			else:
				if probe_block and lead.is_empty() and _owners.get(node) == car: _pb_rule = true
				if car.plan.has("start_progress"): _drop_early_plan(car)
				distance = minf(distance, maxf(0, stop - car.progress))
		if car.turn.is_empty():
			var previous: float = car.progress
			car.progress = minf(stop, car.progress + distance)
			_update_lane(car, delta, edge)
			car.pose()
			var pose_ok := clear_pose(car, car.position, car.rotation, old, old_angle, car.progress > previous, true)
			if not pose_ok or (not clearing and not _claims.is_empty() and _claim_blocks(car, car.position, car.rotation, old, old_angle)):
				if stalled_on_crossing: obstructing_train = _crossing_obstacle(car.position, car.rotation, car, old)
				if probe_block:
					_pb_probed = true
					if obstructing_train != null or (not pose_ok and not _crossing_clear(car.position, car.rotation, car, old, old_angle)):
						_pb_rule = true
					else:
						_pb_refused = not pose_ok
						_pb_refused_pose = car.position
						_pb_refused_angle = car.rotation
						var hit := _sole_blocker(car, car.position, car.rotation, GAP, old, old_angle, true, car.progress > previous, true) if not pose_ok else _sole_claim_blocker(car, car.position, car.rotation, old, old_angle)
						if hit == null: _pb_ambig = true
						elif _pb_sole == null: _pb_sole = hit
						elif _pb_sole != hit: _pb_ambig = true
				car.progress = previous
				car.offset = old_offset
				car.position = old
				car.rotation = old_angle
				car.speed = 0
		if probe_block:
			_pb_node = node
			_pb_trim = trim
			_pb_stop = stop
			_pb_limit = limit
			_pb_dist = distance
	if car.kind == "bus":
		car.since_stop += old.distance_to(car.position)
		if car.since_stop > 80: car.last_stop = null
		if not bus_stop.is_empty() and car.turn.is_empty() and absf(car.offset - bus_stop.stop.dock_offset) < 0.1 and not clearing:
			car.waiting_stop = bus_stop.stop
			car.last_stop = bus_stop.stop
			car.since_stop = 0
			car.dwell_remaining = Car.STOP_SECONDS
			car.speed = 0
			if world.get("_helpers") != null: world._helpers.arrive_bus(car, bus_stop.stop)
	var stalled := old.distance_to(car.position) < 0.001
	# After expiry the existing path may lead deeper into the overlap in the
	# forward direction. Retrace it only if the same separation checks pass.
	if stalled and _separating_pass.has(car) and not _block_excluded(car) and _back_up(car, delta, true):
		if _has_blocks: _clear_block(car)
		_forget_right_of_way(car)
		return
	car.waiting = stalled and not car.stopped
	var previous_wait: float = car.wait_seconds
	# A pause request takes effect after clearing the crossing, even when
	# reaching safety requires backing up first.
	car.wait_seconds = car.wait_seconds + delta if stalled and (car.waiting or clearing) else 0.0
	# A train held by a vehicle in the crossing can still block its way forward.
	# Retrace the approach until the block clears.
	if obstructing_train != null and not obstructing_train.is_stopped() and train_crossing_limit(obstructing_train) == 0:
		car.crossing_retreat = true
	# A vehicle clearing the rails records its blockers like any other
	# waiting vehicle: excluding it here left a mutual block on a crossing
	# without the edge that pair pass-through needs to open.
	if not car.waiting or car.crossing_retreat or car.wait_seconds < MUTUAL_BLOCK_TRACK_AFTER:
		if _has_blocks: _clear_block(car)
	elif not lead.is_empty() and car.turn.is_empty():
		# A standing follower records a real edge to its leader only with evidence
		# at the source. The sole-blocker case needs no hold check: the refused
		# step itself is the evidence, and a junction hold caps the step at the
		# line before any pose refusal. The other two cases also require that no
		# rule limit is smaller (pedestrian, linked zebra, crossing, bus stop,
		# stop line, junction hold): the following limit behind the standing
		# leader, or an ambiguous refusal where the leader blocks the captured
		# refused pose and every other blocker is itself waiting on this follower
		# (_leader_co_blocks, stored with the edge and revalidated at opening).
		# An ordinary queue then has only follower->leader edges and never a cycle,
		# so it cannot open a pair. A junction hold also covers a reservation
		# owned by the leader itself: that case keeps the old behaviour.
		if probe_block:
			var lead_car: Node2D = lead.car
			var evidence := false
			var co_blockers = null
			if not _pb_rule:
				if _pb_probed and _pb_sole == lead_car:
					evidence = true
				elif _pb_probed and _pb_ambig:
					co_blockers = _leader_co_blocks(car, lead_car, _pb_dist, pedestrian_limit, ped_signal_limit, _pb_limit, bus_stop, hold, _pb_stop - car.progress)
					evidence = co_blockers != null
				elif not _pb_probed and not _pb_ambig:
					var minimal: float = GAP + car.body_half_length() - 8.0 + lead_car.body_half_length() - 8.0 + FOLLOW_MARGIN
					var follow_room: float = float(lead.distance) - minimal
					evidence = follow_room <= 1.0 and lead_car.speed < 0.01 and hold != HOLD_OWNED and hold != HOLD_GIVE_WAY \
						and (pedestrian_limit < 0.0 or pedestrian_limit > follow_room) \
						and (ped_signal_limit < 0.0 or ped_signal_limit > follow_room) \
						and (_pb_limit < 0.0 or _pb_limit > follow_room) \
						and (bus_stop.is_empty() or float(bus_stop.distance) > follow_room) \
						and (_pb_stop - car.progress > follow_room)
			if evidence:
				_record_block(car, lead_car)
				if _block_target.get(car) == lead_car:
					if co_blockers != null: _follow_co_blockers[car] = co_blockers
					else: _follow_co_blockers.erase(car)
			elif _has_blocks: _clear_block(car)
	elif probe_block:
		if _pb_ambig or _pb_rule:
			if _has_blocks: _clear_block(car)
		elif not car.turn.is_empty():
			if _pb_probed: _record_block(car, _pb_sole)
			else: _erase_block_target(car)
		else:
			_update_non_turn_block(car, _pb_node, _pb_trim, _pb_stop, _pb_limit, _pb_dist, pedestrian_limit, ped_signal_limit, bus_stop, hold, _owners.get(_pb_node), _pb_sole, _pb_probed, _pb_skipped)
	# Keep total stall age; retry at most once per second rather than resetting
	# the age on every failed attempt and losing the evidence of a deadlock.
	if car.waiting and not car.crossing_retreat and car.turn.is_empty() and not _separating_pass.has(car) and floori(car.wait_seconds) > floori(previous_wait): _free_exit(car)
	car.refresh_visual()


## Speed the vehicle may keep now: its own pace, slower on a rough track, in a bend
## and behind a slower vehicle in front.
func _cruise_speed(car: Node2D, lead: Dictionary) -> float:
	var maximum: float = (65.0 if car.kind == "bus" else Car.MAX_SPEED) * car.speed_scale
	if car.pass_phase >= 1 and car.pass_phase <= 3: maximum *= PASS_BOOST
	if world._roads.rough_at(car.position): maximum *= ForestRoad.PACE
	if not car.turn.is_empty():
		maximum *= 0.75
		if not car.turn.get("terminal", false): maximum = minf(maximum, _turn_speed(car))
	elif car.edge >= 0:
		maximum = minf(maximum, _bend_speed(car))
		if not car.plan.is_empty(): maximum = minf(maximum, _plan_speed(car))
	if not lead.is_empty(): maximum = minf(maximum, _follow_speed(car, lead))
	return maximum


## Speed at which a bend of this angle over this length feels comfortable.
func _corner_speed(angle: float, length: float) -> float:
	if angle < 0.02 or length <= 1.0: return INF
	return maxf(MIN_CORNER_SPEED, sqrt(LATERAL_ACCEL * length / angle))


## The bend of the lane just ahead: sharper means slower.
func _bend_speed(car: Node2D) -> float:
	var network = world._roads.network
	if car.edge >= network.edges.size(): return INF
	var length: float = network.edges[car.edge].length
	var from_at: float = car.progress + 6.0
	var to_at: float = minf(length, car.progress + 56.0)
	if to_at - from_at < 20.0 or (car.direction != 1 and car.direction != -1): return INF
	var first: Transform2D = network.lane_frame(car.edge, car.direction, from_at)
	var second: Transform2D = network.lane_frame(car.edge, car.direction, to_at)
	return _corner_speed(absf(angle_difference(first.x.angle(), second.x.angle())), to_at - from_at)


## The turn the car is driving through, by its sharpness.
func _turn_speed(car: Node2D) -> float:
	if car.turn_curve == null: return INF
	var length: float = car.turn_curve.get_baked_length()
	var start: float = car.turn_curve.sample_baked_with_rotation(0.0).get_rotation()
	var end: float = car.turn_curve.sample_baked_with_rotation(length).get_rotation()
	return _corner_speed(absf(angle_difference(start, end)), length)


## Slows down before a planned junction turn so the car enters it at turning speed.
func _plan_speed(car: Node2D) -> float:
	if not car.plan.has("points") or car.plan.points.size() != 4: return INF
	var points: PackedVector2Array = car.plan.points
	var angle := absf((points[1] - points[0]).angle_to(points[3] - points[2]))
	var turn := _corner_speed(angle, points[0].distance_to(points[3]) * 1.15)
	if turn == INF: return INF
	var network = world._roads.network
	var edge: Dictionary = network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	var remaining := maxf(0.0, edge.length - _trim(car.edge, node) - car.progress)
	return sqrt(turn * turn + 2.0 * Car.ACCEL * 0.4 * remaining)


## The nearest vehicle in front in the same lane: {"car", "distance"} (between
## centres along the lane), or {}.
func _leader(car: Node2D, ignore: Array = _EMPTY) -> Dictionary:
	if _lead_active: return _leader_indexed(car, ignore)
	_leader_result.clear()
	var other_best: Node2D = null
	var nearest := LEAD_REACH
	Stats.leader_visits += world._cars.size()
	for other in world._cars:
		if other == car or other.road < 0 or other.edge != car.edge or other.direction != car.direction or not other.turn.is_empty(): continue
		if other.lane_mix <= -0.6: continue
		var distance: float = other.progress - car.progress
		if distance <= 0.0 or distance >= nearest: continue
		if other in ignore: continue
		nearest = distance
		other_best = other
	if other_best != null:
		_leader_result["car"] = other_best
		_leader_result["distance"] = nearest
	return _leader_result


## Cars on the same road edge and direction that a car in front can be: not
## turning, not out in the oncoming lane. Kept up to date after every car update.
func _build_lead_index() -> void:
	_lead_buckets.clear()
	_lead_keys.clear()
	_lead_active = true
	for i in world._cars.size():
		var car = world._cars[i]
		car.sim_slot = i
		_index_lead_car(car)


func _clear_lead_index() -> void:
	_lead_active = false
	_lead_buckets.clear()
	_lead_keys.clear()


func _index_lead_car(car: Node2D) -> void:
	var key := -1
	if car.road >= 0 and car.edge >= 0 and car.turn.is_empty() and car.lane_mix > -0.6: key = car.edge * 2 + (1 if car.direction > 0 else 0)
	var old: int = _lead_keys.get(car, -1)
	if old == key: return
	if old >= 0:
		var bucket: Array = _lead_buckets[old]
		bucket.erase(car)
		if bucket.is_empty(): _lead_buckets.erase(old)
	if key >= 0:
		if not _lead_buckets.has(key): _lead_buckets[key] = []
		_lead_buckets[key].append(car)
	_lead_keys[car] = key


## Same car as the scan of every car picks: the nearest in front, and on an exact
## tie the first one in the car list.
func _leader_indexed(car: Node2D, ignore: Array = _EMPTY) -> Dictionary:
	_leader_result.clear()
	var best_slot := 0
	var nearest := LEAD_REACH
	var bucket = _lead_buckets.get(car.edge * 2 + (1 if car.direction > 0 else 0))
	if bucket == null: return _leader_result
	Stats.leader_visits += bucket.size()
	for other in bucket:
		if other == car: continue
		var distance: float = other.progress - car.progress
		if distance <= 0.0 or distance > nearest: continue
		if other in ignore: continue
		if distance == nearest and (_leader_result.is_empty() or other.sim_slot > best_slot): continue
		nearest = distance
		best_slot = other.sim_slot
		_leader_result["car"] = other
		_leader_result["distance"] = distance
	return _leader_result


## Follows the vehicle in front at its pace and settles at the spacing rule plus a
## margin; a standing vehicle brings the car to a smooth stop behind it.
func _follow_speed(car: Node2D, lead: Dictionary) -> float:
	var other: Node2D = lead.car
	var minimal: float = GAP + car.body_half_length() - 8.0 + other.body_half_length() - 8.0 + FOLLOW_MARGIN
	var room: float = maxf(0.0, lead.distance - minimal)
	return other.speed + sqrt(2.0 * Car.ACCEL * 0.8 * room)


# --- Overtaking ---------------------------------------------------------------

## Starts overtaking the slow vehicle in front when the road is straight enough and the
## oncoming lane is free for the whole manoeuvre. The lane is reserved at once, so
## no vehicle can turn into it from a junction while the car is out.
func _try_pass(car: Node2D, delta: float, lead: Dictionary) -> void:
	car.pass_clock -= delta
	if car.pass_clock > 0.0: return
	car.pass_clock = 0.3
	if not _can_pass(car, lead): return
	_passers[car.edge] = car
	car.pass_phase = 1
	car.pass_leader = lead.car


func _can_pass(car: Node2D, lead: Dictionary) -> bool:
	var other: Node2D = lead.car
	if car.stopped or car.waiting_stop != null or car.edge < 0 or _passers.has(car.edge): return false
	if other.kind == "bus" and other.loading_holds > 0: return false
	var network = world._roads.network
	var edge: Dictionary = network.edges[car.edge]
	var target: float = Car.MAX_SPEED * car.speed_scale * (ForestRoad.PACE if world._roads.rough_at(car.position) else 1.0)
	if other.speed > target * 0.7: return false
	var vp := target * PASS_BOOST
	var closing := maxf(vp - other.speed, 1.0)
	var span: float = lead.distance + car.body_half_length() + other.body_half_length() + PASS_CLEAR + 8.0
	var time: float = 2.0 * PASS_LANE_TIME + span / maxf(closing * 0.75, 12.0)
	var reach: float = vp * time + 50.0
	if edge.length - car.progress < reach + 60.0: return false
	if not _straight_ahead(car, reach): return false
	if _crossing_limit(car, reach) >= 0.0: return false
	# Another slow vehicle just beyond the first one would leave no room to pull back.
	for second in world._cars:
		if second == car or second == other or second.road < 0 or second.edge != car.edge or second.direction != car.direction: continue
		var gap: float = second.progress - car.progress
		if gap > 0.0 and gap < lead.distance + 160.0: return false
	return not _oncoming_ahead(car, time * (vp + Car.MAX_SPEED) + 40.0)


func _straight_ahead(car: Node2D, reach: float) -> bool:
	var network = world._roads.network
	var length: float = network.edges[car.edge].length
	var here: Dictionary = network.sample_lane(car.edge, car.direction, car.progress)
	if here.is_empty(): return false
	for share in [0.33, 0.66, 1.0]:
		var ahead: Dictionary = network.sample_lane(car.edge, car.direction, minf(length, car.progress + reach * share))
		if ahead.is_empty() or absf(angle_difference(here.direction.angle(), ahead.direction.angle())) > 0.1: return false
	return true


## Whether a vehicle comes towards the car within `window` units ahead (any lane, any road).
func _oncoming_ahead(car: Node2D, window: float) -> bool:
	var along := Vector2.from_angle(car.rotation - car.lane_yaw)
	for other in world._cars:
		if other == car or other.road < 0: continue
		var offset: Vector2 = other.position - car.position
		var ahead := offset.dot(along)
		if ahead < -40.0 or ahead > window or absf(offset.cross(along)) > 52.0: continue
		if not other.turn.is_empty() or Vector2.from_angle(other.rotation).dot(along) < -0.3: return true
	return false


## Moves the lane position of an overtaking car and advances the phases.
func _update_lane(car: Node2D, delta: float, edge: Dictionary) -> void:
	if car.pass_phase == 0: return
	var leader: Node2D = car.pass_leader
	var leader_ok: bool = is_instance_valid(leader) and leader in world._cars and leader.edge == car.edge and leader.direction == car.direction and leader.turn.is_empty()
	match car.pass_phase:
		1:
			if not leader_ok or _oncoming_ahead(car, PASS_ABORT_REACH): car.pass_phase = 4
			elif car.lane_mix <= -0.99: car.pass_phase = 2
		2:
			if not leader_ok or car.progress - leader.progress >= car.body_half_length() + leader.body_half_length() + PASS_CLEAR: car.pass_phase = 3
	# Never still out in the oncoming lane when the junction comes near.
	if car.pass_phase <= 2 and edge.length - car.progress < 70.0: car.pass_phase = 3
	var pulling_back: bool = car.pass_phase >= 3
	var before: float = car.lane_mix
	car.lane_mix = move_toward(car.lane_mix, 1.0 if pulling_back else -1.0, 2.0 * delta / PASS_LANE_TIME)
	car.lane_yaw = atan2(world._roads.network.LANE_OFFSET * (car.lane_mix - before) / maxf(delta, 0.0001), maxf(car.speed, 8.0))
	if pulling_back and car.lane_mix >= 0.999: _end_pass(car)


func _end_pass(car: Node2D) -> void:
	if car.pass_phase == 0 and car.lane_mix == 1.0: return
	if _passers.get(car.edge) == car: _passers.erase(car.edge)
	car.pass_phase = 0
	car.pass_leader = null
	car.lane_mix = 1.0
	car.lane_yaw = 0.0


## Whether a car entering the road through this plan would meet an overtaking car
## in the lane it is about to drive in.
func _entry_reserved(plan: Dictionary) -> bool:
	if _passers.is_empty() or not plan.has("road"): return false
	var at: Dictionary = world._roads.network.locate(plan.road, plan.offset, plan.direction)
	if at.is_empty(): return false
	var passer = _passers.get(at.edge)
	return passer != null and is_instance_valid(passer) and passer.direction == -plan.direction


func _forget_passers() -> void:
	for edge in _passers.keys():
		var passer = _passers[edge]
		if not is_instance_valid(passer) or passer not in world._cars or passer.pass_phase == 0 or passer.edge != edge: _passers.erase(edge)


## How far from `node` along edge `edge_id` a vehicle waits before the junction. A dead end
## and a straight joint of two arms keep the short fixed distance. A junction of three or
## more arms, and a corner where two arms bend, keep a longer one where their lanes run
## alongside (see _junction_trim): a bus leaving a short blind arm of a corner otherwise
## turns through the cars waiting on the long arm.
func _trim(edge_id: int, node: int, raised := true) -> float:
	var network = world._roads.network
	if opt_static_memo:
		# The answer of an earlier call comes first: it is the same value the work below would store.
		if network.serial == _trim_serial:
			var known = (_trim_cache if raised else _trim_cache_unraised).get(Vector2i(edge_id, node))
			if known != null: return known
	var edge: Dictionary = network.edges[edge_id]
	if network.nodes[node].ports.size() < 2: return minf(APPROACH, edge.length * 0.3)
	var junction: bool = network.nodes[node].ports.size() > 2 or _arms_bend(node)
	if network.serial != _trim_serial:
		_trim_serial = network.serial
		_trim_cache.clear()
		_trim_cache_unraised.clear()
	var key := Vector2i(edge_id, node)
	var cache: Dictionary = _trim_cache if raised else _trim_cache_unraised
	if not cache.has(key):
		cache[key] = _junction_trim(edge_id, node, raised) if junction else minf(APPROACH, edge.length * 0.3)
	return cache[key]


## Whether the two arms of a two-port node bend into a corner rather than run on straight.
func _arms_bend(node: int) -> bool:
	var axes: PackedVector2Array = _arms(node).axes
	return axes[0].dot(axes[1]) > STRAIGHT_DOT


## The trim of a junction arm: the usual one, unless another arm of the same junction
## runs alongside it. Arms do at a sharp or tangent join, and at a corner of two arms at
## any bend (an L has no third arm to take the cars beside it). Then the arm keeps its
## waiting cars beyond the stretch where the two lanes come close, and the far end of the
## edge keeps a share of its own, so the two trims never meet.
func _junction_trim(edge_id: int, node: int, raised := true) -> float:
	var network = world._roads.network
	var edge: Dictionary = network.edges[edge_id]
	var far: int = edge.from if node == edge.to else edge.to
	var far_ports: int = network.nodes[far].ports.size()
	var far_bent: bool = far_ports > 2 or (far_ports == 2 and _arms_bend(far))
	var approach := SIGNAL_APPROACH if world._roads.signal_nodes.has(node) else JUNCTION_APPROACH
	var base := minf(approach, edge.length * 0.3)
	# Unless the far end is another junction or bend, never let the 30% share
	# shrink the trim so far that a waiting vehicle's nose reaches into the next
	# lane and holds the junction owner off its line (Town seed 202612143): keep
	# the usual trim when it fits beside the far end's own share. Between two
	# junctions a raised trim would instead park the waiting car in the other
	# junction's turning target pose, so there the 30% share stands.
	if raised and not far_bent:
		base = minf(approach, maxf(base, edge.length - minf(APPROACH, edge.length * 0.3) - 4.0))
	var ports: Array = network.nodes[node].ports
	var arms := _arms(node)
	var least_dot := ACUTE_DOT if ports.size() > 2 else -1.0
	var needed := base
	for p in ports.size():
		if ports[p].edge != edge_id: continue
		for q in ports.size():
			if q == p or arms.axes[p].dot(arms.axes[q]) < least_dot: continue
			var overlap := _arm_overlap(ports[p], ports[q])
			if overlap > 0.0: needed = maxf(needed, overlap + ACUTE_RESERVE)
	if needed <= approach: return base
	var cap: float
	if not far_bent:
		cap = minf(MAX_ACUTE_TRIM, edge.length - minf(APPROACH, edge.length * 0.3) - 4.0)
	else:
		cap = minf(MAX_ACUTE_TRIM, edge.length * 0.45)
	return maxf(base, minf(needed, cap))


## How far along arm `p` from its junction its lanes come closer than ACUTE_LANE_CLEARANCE
## to the lanes of arm `q`; 0 when they never do beyond the usual trim.
func _arm_overlap(p: Dictionary, q: Dictionary) -> float:
	var network = world._roads.network
	var p_length: float = network.edges[p.edge].length
	var q_length: float = network.edges[q.edge].length
	var q_lanes := PackedVector2Array()
	var t := 0.0
	while t <= minf(MAX_ACUTE_TRIM, q_length * 0.5):
		q_lanes.append(network.sample_lane(q.edge, q.direction, t).position)
		q_lanes.append(network.sample_lane(q.edge, -q.direction, q_length - t).position)
		t += 8.0
	var overlap := 0.0
	var s := 40.0
	while s <= minf(MAX_ACUTE_TRIM, p_length):
		var near := _near_any(network.sample_lane(p.edge, p.direction, s).position, q_lanes)
		near = near or _near_any(network.sample_lane(p.edge, -p.direction, p_length - s).position, q_lanes)
		if near: overlap = s
		s += 8.0
	return overlap


func _near_any(point: Vector2, others: PackedVector2Array) -> bool:
	for other in others:
		if point.distance_to(other) < ACUTE_LANE_CLEARANCE: return true
	return false


## The trim at the junction end of incoming lane `key` (edge * 2 + 1 when it arrives at edge.to).
func _key_trim(key: int) -> float:
	var network = world._roads.network
	var edge: Dictionary = network.edges[key >> 1]
	return _trim(key >> 1, edge.to if key & 1 else edge.from)


## How close to its junction a vehicle must be to reserve the junction and keep the reservation.
func _approach_reach(trim: float) -> float:
	return maxf(65.0, trim + 25.0)


## Beyond this distance from `node` a vehicle on its approach gives the junction up.
func _release_distance(car: Node2D, node: int) -> float:
	var network = world._roads.network
	if car.edge < 0 or car.edge >= network.edges.size(): return 65.0
	var edge: Dictionary = network.edges[car.edge]
	if edge.from != node and edge.to != node: return 65.0
	return _approach_reach(_trim(car.edge, node))


## The exits a vehicle may draw at `node`: every port but the way back, without
## a dead-end stub too short to hold its body clear of the junction at the place
## where it turns round. A bus parked there with its tail in the junction swings
## that tail into the car waiting at the next arm while the car waits for the
## tail to clear: neither can move. Stubs ending in a bus terminal stay open, and
## when every exit is such a stub the vehicle keeps them all.
func _exit_ports(car: Node2D, node: int) -> Array:
	var network = world._roads.network
	var ports: Array = network.nodes[node].ports.filter(func(port): return port.edge != car.edge or port.direction != -car.direction)
	var roomy: Array = ports.filter(func(port): return _stub_holds(car, port, node))
	return roomy if not roomy.is_empty() else ports


## Whether entering through `port` of `node` leads anywhere but a dead end where
## the vehicle's tail would still reach past the junction trim while it turns round.
## The trim compared against is the unraised one: raising waiting lines must not
## admit a long vehicle into a stub its tail would swing through the junction.
func _stub_holds(car: Node2D, port: Dictionary, node: int) -> bool:
	var network = world._roads.network
	var edge: Dictionary = network.edges[port.edge]
	var far: int = edge.to if port.direction > 0 else edge.from
	if far == node or network.nodes[far].ports.size() != 1: return true
	if edge.length - _trim(port.edge, far) - car.body_half_length() >= _trim(port.edge, node, false): return true
	return terminal_for(edge.road, port.direction) != null


func _plan(car: Node2D, node: int, trim: float, exit_index := -1, bend_scale := 1.0, forced_port: Dictionary = {}) -> Dictionary:
	var network = world._roads.network
	var terminal = terminal_for(car.road, car.direction)
	if terminal != null and network.nodes[node].ports.size() == 1 and terminal.position.distance_to(network.nodes[node].position) < 2:
		var approach: Dictionary = network.sample_lane(car.edge, car.direction, network.edges[car.edge].length - trim)
		var depart: Dictionary = network.sample_lane(car.edge, -car.direction, trim)
		var result: Dictionary = terminal.manoeuvre(approach.position, depart.position)
		result.merge({"road": car.road, "offset": car.offset + (network.edges[car.edge].length - trim - car.progress) * car.direction, "direction": -car.direction, "angle": depart.direction.angle()})
		return result
	var ports: Array = _exit_ports(car, node)
	if ports.is_empty(): ports = [{"edge": car.edge, "direction": -car.direction}]
	# One equally likely draw per junction, stable while waiting. The saved
	# seed keeps undo/reload reproducible; each new car starts independently.
	var rng := RandomNumberGenerator.new()
	rng.seed = car.choice
	var port: Dictionary = forced_port if not forced_port.is_empty() else ports[rng.randi_range(0, ports.size() - 1) if exit_index < 0 else exit_index]
	var target: Dictionary = network.edges[port.edge]
	var outgoing := _trim(port.edge, node)
	var start: Dictionary = network.sample_lane(car.edge, car.direction, network.edges[car.edge].length - trim)
	var end: Dictionary = network.sample_lane(port.edge, port.direction, outgoing)
	var v: Vector2 = end.position - start.position
	var chord := v.length()
	var dead_end: bool = port.edge == car.edge and port.direction == -car.direction
	var reach := clampf(chord * 0.55, 18.0 if dead_end else 2.0, 36.0) * bend_scale
	var r0 := reach
	var r1 := reach
	var det: float = start.direction.cross(end.direction)
	if not dead_end and absf(det) > 0.05:
		var t0: float = v.cross(end.direction) / det
		var t1: float = start.direction.cross(v) / det
		if t0 > 0 and t1 > 0:
			r0 = minf(r0, maxf(1.0, t0 * 0.8))
			r1 = minf(r1, maxf(1.0, t1 * 0.8))
		elif t0 <= 0.0 and t1 > 0.0:
			r0 = minf(r0, clampf(chord * 0.25, 1.5, 8.0) * bend_scale)
			r1 = minf(r1, maxf(2.0, t1 * 0.65))
		elif t1 <= 0.0 and t0 > 0.0:
			r0 = minf(r0, maxf(2.0, t0 * 0.65))
			r1 = minf(r1, clampf(chord * 0.25, 1.5, 8.0) * bend_scale)
		else:
			r0 = minf(r0, clampf(chord * 0.35, 1.5, 14.0) * bend_scale)
			r1 = r0
	r0 = maxf(r0, 2.0)
	r1 = maxf(r1, 2.0)
	return {"road": target.road, "offset": target.start + outgoing if port.direction > 0 else target.end - outgoing, "direction": port.direction,
		"points": PackedVector2Array([start.position, start.position + start.direction * r0, end.position - end.direction * r1, end.position]), "angle": end.direction.angle(),
		"node": node, "exit": port.edge * 2 + (1 if port.direction < 0 else 0)}


func clear_pose(car: Node2D, point: Vector2, angle: float, previous := Vector2(INF, INF), previous_angle := INF, allow_lane_pass := false, allow_close_escape := false) -> bool:
	if not previous.is_finite(): previous = car.position if car != null else point
	if not is_finite(previous_angle): previous_angle = car.rotation if car != null else angle
	var gap := TURN_GAP if car != null and not car.turn.is_empty() else GAP
	return clear_cars(car, point, angle, gap, previous, previous_angle, true, allow_lane_pass, allow_close_escape) and _crossing_clear(point, angle, car, previous, previous_angle)


func terminal_for(road: int, direction: int):
	for feature in world._features:
		if feature.kind == "bus_terminal" and feature.road == road and feature.direction == direction: return feature
	return null


func _next_bus_stop(car: Node2D) -> Dictionary:
	var result: Dictionary = {}
	var best := INF
	var edge: Dictionary = world._roads.network.edges[car.edge]
	for stop in _stops:
		if not is_instance_valid(stop) or stop not in world._features or stop == car.last_stop: continue
		if stop.road != car.road or stop.direction != car.direction: continue
		if stop.dock_offset < edge.start or stop.dock_offset > edge.end: continue
		var ahead: float = (stop.dock_offset - car.offset) * car.direction
		if ahead >= -0.1 and ahead < best:
			best = maxf(0, ahead)
			result = {"stop": stop, "distance": best}
	return result


func blocks() -> Array:
	return _blocks


func sim_time() -> float:
	return _sim_time


func _car_gap(point: Vector2, angle: float, other: Node2D, car: Node2D = null) -> float:
	return capsule_gap(point, angle, other.position, other.rotation, car.body_half_length() - 8 if car != null else 8, other.body_half_length() - 8)


func capsule_gap(point: Vector2, angle: float, other_point: Vector2, other_angle: float, own_half := 8.0, other_half := 8.0) -> float:
	var axis := Vector2.from_angle(angle) * own_half
	var a := point - axis
	var b := point + axis
	var along := Vector2.from_angle(other_angle) * other_half
	var c := other_point - along
	var d := other_point + along
	if Geometry2D.segment_intersects_segment(a, b, c, d) != null: return 0.0
	var gap := minf(Geometry2D.get_closest_point_to_segment(a, c, d).distance_to(a), Geometry2D.get_closest_point_to_segment(b, c, d).distance_to(b))
	return minf(gap, minf(Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c), Geometry2D.get_closest_point_to_segment(d, a, b).distance_to(d)))


## Compatibility alias for tests/tools.
func _capsule_gap(point: Vector2, angle: float, other_point: Vector2, other_angle: float, own_half := 8.0, other_half := 8.0) -> float:
	return capsule_gap(point, angle, other_point, other_angle, own_half, other_half)


func clear_cars(car: Node2D, point: Vector2, angle: float, spacing: float, previous: Vector2, previous_angle: float, ignore_oncoming := true, allow_lane_pass := false, allow_close_escape := false, close_previous := Vector2(INF, INF), close_previous_angle := INF) -> bool:
	var is_new: bool = car == null or car not in world._cars
	# Each capsule axis reaches eight units from its centre. Far bodies
	# cannot violate spacing; turning-path reservations still need checking.
	var own_half: float = car.body_half_length() - 8 if car != null else 8
	# Upper bound of the spacing test below, so far cars cost one comparison.
	var near_sq := pow(own_half + Car.BUS_HALF_LENGTH - 8 + spacing, 2)
	if idx_candidates and _using_spacing_grid: return _clear_cars_grid(car, point, angle, spacing, previous, previous_angle, ignore_oncoming, not is_new, own_half, near_sq, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle)
	var candidates: Array = _spacing_candidates(point, sqrt(near_sq)) if _using_spacing_grid else world._cars
	Stats.car_queries += 1
	Stats.car_candidates += candidates.size()
	var pass_partners: Array = _pass_partner.get(car, _EMPTY) if not _pass_partner.is_empty() and not is_new else _EMPTY
	for other in candidates:
		if other == car or _detached(other): continue
		if other in pass_partners:
			if not _pass_step_allowed(car, other, point, angle, previous, previous_angle): return false
			continue
		if ignore_oncoming and _oncoming(car, other): continue
		var distance_sq := point.distance_squared_to(other.position)
		var same_lane: bool = car != null and car.turn.is_empty() and car.edge >= 0 and other.edge == car.edge and other.direction == car.direction
		var required := minf(spacing, TURN_GAP) if not other.turn.is_empty() and not same_lane else spacing
		if distance_sq < near_sq and distance_sq < pow(own_half + other.body_half_length() - 8 + required, 2):
			Stats.car_exact += 1
			var gap := _car_gap(point, angle, other, car)
			# Older saves, or a car backing out of a lot, can sit inside the spacing.
			# Permit separating motion, never closing in.
			if gap < required and not (not is_new and _leaving_turn_exit(car, other, point, previous)) and _spacing_blocks(car, other, gap, required, previous, previous_angle, is_new, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle): return false
		if not other.turn.is_empty() and (is_new or point.distance_squared_to(previous) > 0.000001 or absf(angle_difference(angle, previous_angle)) > 0.0001):
			if _turn_reservation_blocks(car, other, point, angle, previous, previous_angle, own_half, is_new, allow_lane_pass): return false
	return true


## Compatibility alias for tests/tools.
func _clear_cars(car: Node2D, point: Vector2, angle: float, spacing: float, previous: Vector2, previous_angle: float, ignore_oncoming := true, allow_lane_pass := false, allow_close_escape := false, close_previous := Vector2(INF, INF), close_previous_angle := INF) -> bool:
	return clear_cars(car, point, angle, spacing, previous, previous_angle, ignore_oncoming, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle)


## The same test as the loop in _clear_cars, over the cells around the point and
## the turning cars outside them, without building a set of candidates and
## without asking the list of cars again for every candidate.
func _clear_cars_grid(car: Node2D, point: Vector2, angle: float, spacing: float, previous: Vector2, previous_angle: float, ignore_oncoming: bool, listed: bool, own_half: float, near_sq: float, allow_lane_pass := false, allow_close_escape := false, close_previous := Vector2(INF, INF), close_previous_angle := INF) -> bool:
	var radius := sqrt(near_sq)
	var low := Vector2i(((point - Vector2.ONE * radius) / SPACING_CELL).floor())
	var high := Vector2i(((point + Vector2.ONE * radius) / SPACING_CELL).floor())
	var candidates := _candidates
	candidates.clear()
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell = _spacing_grid.get(Vector2i(x, y))
			if cell != null: candidates.append_array(cell)
	for turning in _turning_cars:
		var cell: Vector2i = _spacing_cells[turning]
		if cell.x < low.x or cell.x > high.x or cell.y < low.y or cell.y > high.y: candidates.append(turning)
	Stats.car_queries += 1
	Stats.car_candidates += candidates.size()
	var is_new := not listed
	var check_oncoming: bool = ignore_oncoming and listed and car.turn.is_empty() and car.edge >= 0 and car.lane_mix > 0.9
	var moved: bool = is_new or point.distance_squared_to(previous) > 0.000001 or absf(angle_difference(angle, previous_angle)) > 0.0001
	var pass_partners: Array = _pass_partner.get(car, _EMPTY) if not _pass_partner.is_empty() and listed else _EMPTY
	for other in candidates:
		# _detached(other), inline: a car a road erase left off the road is no obstacle.
		if other == car or (other.road < 0 and other.parked_lot == null): continue
		if other in pass_partners:
			if not _pass_step_allowed(car, other, point, angle, previous, previous_angle): return false
			continue
		var other_turning: bool = not other.turn.is_empty()
		if check_oncoming and not other_turning and car.road == other.road and absf(car.offset - other.offset) < ONCOMING_REACH and car.direction != other.direction and other.lane_mix > 0.9: continue
		var distance_sq := point.distance_squared_to(other.position)
		# near_sq bounds the spacing test, so the lane and the spacing of a far body are never worked out.
		if distance_sq < near_sq:
			var same_lane: bool = car != null and car.turn.is_empty() and car.edge >= 0 and other.edge == car.edge and other.direction == car.direction
			var required := minf(spacing, TURN_GAP) if other_turning and not same_lane else spacing
			if distance_sq < pow(own_half + other.body_half_length() - 8 + required, 2):
				Stats.car_exact += 1
				var gap := _car_gap(point, angle, other, car)
				if gap < required and not (not is_new and _leaving_turn_exit(car, other, point, previous)) and _spacing_blocks(car, other, gap, required, previous, previous_angle, is_new, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle): return false
		if other_turning and moved:
			if _turn_reservation_blocks(car, other, point, angle, previous, previous_angle, own_half, is_new, allow_lane_pass): return false
	return true


## Collects, once per substep, the bend each waiting bus will swing through. A
## bus is long, so in a tight bend or hairpin its body sweeps well outside its
## own lane; a car that drives up to the next junction inside that sweep can
## neither pass the bus nor leave, and the bus cannot start (see _claim_blocks).
## The sweep is cached while the bus keeps the same plan and sampled exactly like
## _maneuver_clear samples it, so whoever keeps out of the claim also leaves the
## bus's own check clear. A bus already in its turn is protected by the live
## reservation (_turn_reservation_blocks) instead.
func _refresh_claims() -> void:
	_claims.clear()
	if _owners.is_empty() or not _saw_bus:
		if not _claim_cache.is_empty(): _claim_cache.clear()
		return
	var live := _claim_spare
	live.clear()
	for node in _owners:
		var owner = _owners[node]
		if owner.kind != "bus" or owner.stopped or owner.dwell_remaining > 0.0 or owner.loading_holds > 0 or live.has(owner) or not owner.turn.is_empty() or owner.plan.is_empty() or owner.plan.get("terminal", false): continue
		var points: PackedVector2Array = owner.plan.points
		var claim = _claim_cache.get(owner)
		if claim == null or claim.points != points: claim = _build_claim(owner, points)
		live[owner] = claim
		if not claim.origins.is_empty(): _claims.append(claim)
	_claim_spare = _claim_cache
	_claim_cache = live


func _build_claim(owner: Node2D, points: PackedVector2Array) -> Dictionary:
	var claim := {"car": owner, "points": points, "origins": PackedVector2Array(), "angles": PackedFloat64Array(), "half": owner.body_half_length() - 8.0, "center": Vector2.ZERO, "reach_sq": 0.0}
	if points.size() != 4: return claim
	if absf(angle_difference((points[1] - points[0]).angle(), (points[3] - points[2]).angle())) < CLAIM_MIN_TURN: return claim
	var curve := Car.curve_from(points)
	var length := curve.get_baked_length()
	var stride := 2.0 if length < 40.0 else 4.0
	var steps := maxi(1, ceili(length / stride))
	var origins := PackedVector2Array()
	var angles := PackedFloat64Array()
	var previous_s := 0.0
	var previous_angle := 0.0
	for i in steps + 1:
		var s := length * i / steps
		var at := curve.sample_baked_with_rotation(s)
		var rotation := at.get_rotation()
		if i > 0:
			var turn_step := absf(angle_difference(previous_angle, rotation))
			if turn_step > 0.25 and s - previous_s > 0.5:
				var sub := mini(8, maxi(2, ceili(turn_step / 0.25)))
				for k in range(1, sub):
					var between := curve.sample_baked_with_rotation(lerpf(previous_s, s, float(k) / sub))
					origins.append(between.origin)
					angles.append(between.get_rotation())
		origins.append(at.origin)
		angles.append(rotation)
		previous_s = s
		previous_angle = rotation
	var center := points[0]
	var radius := 0.0
	for origin in origins: radius = maxf(radius, center.distance_to(origin))
	# Any vehicle's capsule half is at most a bus's (BUS_HALF_LENGTH - 8).
	var reach: float = radius + claim.half + (Car.BUS_HALF_LENGTH - 8.0) + TURN_GAP + 1.0
	claim.origins = origins
	claim.angles = angles
	claim.center = center
	claim.reach_sq = reach * reach
	return claim


## Whether `car`, driving along its lane, would close in on a bus's claimed sweep
## closer than the clearance the bus itself needs for its manoeuvre, or into the
## claiming bus's own body when _oncoming skips lane-to-lane body checks. Moving
## away, or staying where it is, is never refused, so a vehicle already inside a
## claim keeps leaving it.
func _claim_blocks(car: Node2D, point: Vector2, angle: float, previous: Vector2, previous_angle: float) -> bool:
	if point.distance_squared_to(previous) < 0.000001 and absf(angle_difference(angle, previous_angle)) < 0.0001: return false
	var own_half: float = car.body_half_length() - 8.0
	var pass_partners: Array = _pass_partner.get(car, _EMPTY) if not _pass_partner.is_empty() else _EMPTY
	var car_can_oncoming: bool = car.turn.is_empty() and car.edge >= 0 and car.lane_mix > 0.9
	for claim in _claims:
		var owner: Node2D = claim.car
		if owner == car or not owner.turn.is_empty() or owner in pass_partners: continue
		var near_claim: bool = point.distance_squared_to(claim.center) <= claim.reach_sq
		if car_can_oncoming and car.road == owner.road:
			var owner_reach: float = own_half + float(claim.half) + GAP
			if point.distance_squared_to(owner.position) < owner_reach * owner_reach and absf(car.offset - owner.offset) < ONCOMING_REACH and car.direction != owner.direction and owner.lane_mix > 0.9:
				var owner_gap := capsule_gap(point, angle, owner.position, owner.rotation, own_half, claim.half)
				if owner_gap < GAP and owner_gap < capsule_gap(previous, previous_angle, owner.position, owner.rotation, own_half, claim.half) - 0.0001:
					return true
		if not near_claim: continue
		var gap := _claim_gap(claim, point, angle, own_half)
		if gap >= TURN_GAP + 1.0 or gap >= _claim_gap(claim, previous, previous_angle, own_half) - 0.0001: continue
		return true
	return false


## Whether `car` and `other` currently share a mutual-block pass-through excuse.
func _pass_excused(car: Node2D, other: Node2D) -> bool:
	return not _pass_partner.is_empty() and car != null and other in _pass_partner.get(car, _EMPTY)


func _set_pass_excuse(car, other, excused: bool) -> void:
	if excused:
		if not _pass_partner.has(car): _pass_partner[car] = []
		if other not in _pass_partner[car]: _pass_partner[car].append(other)
	elif _pass_partner.has(car):
		_pass_partner[car].erase(other)
		if _pass_partner[car].is_empty(): _pass_partner.erase(car)


func _clear_separating(car, other) -> void:
	if _separating_pass.has(car):
		_separating_pass[car].erase(other)
		if _separating_pass[car].is_empty(): _separating_pass.erase(car)


func _end_pass_participation(car, other) -> void:
	_set_pass_excuse(car, other, false)
	_clear_separating(car, other)
	var count := int(_pass_active.get(car, 0))
	if count > 1: _pass_active[car] = count - 1
	else: _pass_active.erase(car)


func _pass_step_allowed(car: Node2D, other: Node2D, point: Vector2, angle: float, previous: Vector2, previous_angle: float) -> bool:
	if other not in _separating_pass.get(car, _EMPTY): return true
	var before := _pass_signed_gap(car, other, previous, previous_angle)
	var after := _pass_signed_gap(car, other, point, angle)
	if after > before + 0.00001: return true
	# Parallel axes keep the same signed gap while sliding along themselves;
	# a step that does not reduce the gap and brings the ends apart along the
	# axis (the longitudinal centre distance grows) still separates them.
	var before_along := absf((previous - other.position).dot(Vector2.from_angle(previous_angle)))
	var after_along := absf((point - other.position).dot(Vector2.from_angle(angle)))
	if after >= before - 0.00001 and after_along > before_along + 0.00001: return true
	# Collinear axes can remain coincident while their ends slide apart.
	return is_zero_approx(before) and is_zero_approx(after) and point.distance_squared_to(other.position) > previous.distance_squared_to(other.position)


func _pass_signed_gap(car: Node2D, other: Node2D, point: Vector2, angle: float) -> float:
	var gap := _car_gap(point, angle, other, car)
	if gap > 0.0: return gap
	# For intersecting capsule axes, use the signed distance to the nearest
	# boundary of their segment difference, where an ordinary gap is zero.
	var axis := Vector2.from_angle(angle)
	var other_axis := Vector2.from_angle(other.rotation)
	var delta := point - other.position
	var own_normal := axis.orthogonal()
	var other_normal := other_axis.orthogonal()
	return maxf(
		absf(delta.dot(own_normal)) - absf(other_axis.dot(own_normal)) * (other.body_half_length() - 8.0),
		absf(delta.dot(other_normal)) - absf(axis.dot(other_normal)) * (car.body_half_length() - 8.0)
	)


static func _pair_key(a: Node2D, b: Node2D) -> String:
	var ia := a.get_instance_id()
	var ib := b.get_instance_id()
	return "%d:%d" % [mini(ia, ib), maxi(ia, ib)]


func _drop_early_plan(car: Node2D) -> void:
	if car.plan.get("stop_rescued", false):
		car.stop_done = false
		car.stop_since = -1.0
	car.plan = {}


func _set_block_target(car: Node2D, other: Node2D) -> void:
	var prev = _block_target.get(car)
	# Every successful record drops the co-blocker list the old evidence rested
	# on; the recording caller stores a fresh one when it has one. The edge age
	# below stays unchanged for a same-target re-record.
	_follow_co_blockers.erase(car)
	if prev == other: return
	if prev != null: _dec_targeted(prev)
	_block_target[car] = other
	_block_since[car] = _sim_time
	_targeted_by[other] = int(_targeted_by.get(other, 0)) + 1
	_has_blocks = true


func _erase_block_target(car) -> void:
	_follow_co_blockers.erase(car)
	if _block_target.is_empty(): return
	if _block_target.has(car):
		_dec_targeted(_block_target[car])
		_block_target.erase(car)
		_block_since.erase(car)
		_has_blocks = not _block_target.is_empty() or not _spacing_stop_since.is_empty()


func _dec_targeted(target) -> void:
	if not is_instance_valid(target):
		for key in _targeted_by.keys():
			if not is_instance_valid(key): _targeted_by.erase(key)
		return
	var next := int(_targeted_by.get(target, 0)) - 1
	if next <= 0: _targeted_by.erase(target)
	else: _targeted_by[target] = next


func _clear_block(car: Node2D) -> void:
	_erase_block_target(car)
	if not _spacing_stop_since.is_empty():
		_spacing_stop_since.erase(car)
		_has_blocks = not _block_target.is_empty() or not _spacing_stop_since.is_empty()


func _record_block(car: Node2D, other: Node2D) -> void:
	if other == null or other == car or _block_excluded(other):
		_clear_block(car)
		return
	_set_block_target(car, other)


func _stop_pending_here(car: Node2D, node: int) -> bool:
	var sign = _sign_at(node)
	return sign != null and sign.stop and not sign.keys.has(car.edge * 2 + (1 if car.direction > 0 else 0)) and not car.stop_done


func _signal_not_green(car: Node2D, node: int) -> bool:
	if world._roads.signal_nodes.is_empty() or not world._roads.signal_nodes.has(node): return false
	var info: Dictionary = world._roads.signal_nodes[node]
	var arm: int = info.lane_to_arm.get(car.edge * 2 + (1 if car.direction > 0 else 0), -1)
	return signal_aspect(node, arm) != TrafficLights.ASPECT_GREEN


func _rule_reach(move_dist: float, rem_to_line: float) -> float:
	# Bound reach to the movement needed on this car's own lane to separate
	# (never the other vehicle's forward projection across a hairpin or road).
	var reach := maxf(move_dist, PASS_THROUGH_CLEAR_MOVE)
	if rem_to_line <= 0.5: reach = maxf(reach, 8.0)
	return reach + 0.5


func _pair_clear_reach(car: Node2D, other: Node2D, rem_to_line: float) -> float:
	# Bound reach to the lane distance needed for `car` to clear `other`'s
	# overlap along `car`'s heading (capped sensibly), never extending to an
	# unrelated far-ahead vehicle projection.
	var reach := PASS_THROUGH_CLEAR_MOVE
	if rem_to_line <= 0.5: reach = maxf(reach, 8.0)
	if other != null and is_instance_valid(other):
		var fwd := Vector2.from_angle(car.rotation)
		var along := (other.position - car.position).dot(fwd)
		if along > 0.0:
			var own_half: float = car.body_half_length() - 8.0
			var other_ext: float = (other.body_half_length() - 8.0) * absf(Vector2.from_angle(other.rotation).dot(fwd))
			var overlap := own_half + other_ext + GAP - along
			reach = maxf(reach, minf(overlap, 48.0))
	return reach + 0.5


func _update_non_turn_block(car: Node2D, node: int, trim: float, stop: float, limit: float, distance: float, pedestrian_limit: float, ped_signal_limit: float, bus_stop: Dictionary, hold: int, owner: Node2D, sole_blocker: Node2D, probed_any: bool, plan_probe_skipped := false) -> void:
	var network = world._roads.network
	if node < 0 or car.edge < 0 or car.edge >= network.edges.size():
		_clear_block(car)
		return
	var rem_to_line := maxf(0.0, network.edges[car.edge].length - trim - car.progress)
	var rule_reach := _rule_reach(distance, rem_to_line)
	if (pedestrian_limit >= 0.0 and pedestrian_limit <= rule_reach) or (ped_signal_limit >= 0.0 and ped_signal_limit <= rule_reach):
		_clear_block(car)
		return
	if (limit >= 0.0 and limit <= rule_reach) or (not bus_stop.is_empty() and float(bus_stop.distance) <= rule_reach):
		_clear_block(car)
		return
	if rem_to_line <= 16.0 and _signal_not_green(car, node):
		_clear_block(car)
		return
	if rem_to_line <= 16.0 and _stop_pending_here(car, node):
		# The STOP still gates the turn itself, but a sole vehicle blocker is
		# real evidence: keep the edge (pair opening stays vetoed until the
		# spacing stand ages past STOP_SECONDS, see _pair_rule_held) instead
		# of erasing the only record of a mutual block at the line.
		if rem_to_line > 0.5 and probed_any and sole_blocker != null and is_instance_valid(sole_blocker) and sole_blocker != car and not _detached(sole_blocker):
			if not _spacing_stop_since.has(car):
				_spacing_stop_since[car] = _sim_time
				_has_blocks = true
			_record_block(car, sole_blocker)
			return
		_erase_block_target(car)
		if rem_to_line > 0.5:
			if probed_any and not _spacing_stop_since.is_empty():
				_spacing_stop_since.erase(car)
				_has_blocks = not _block_target.is_empty() or not _spacing_stop_since.is_empty()
		elif not _spacing_stop_since.is_empty():
			_spacing_stop_since.erase(car)
			_has_blocks = not _block_target.is_empty() or not _spacing_stop_since.is_empty()
		return
	if not _spacing_stop_since.is_empty():
		_spacing_stop_since.erase(car)
		_has_blocks = not _block_target.is_empty() or not _spacing_stop_since.is_empty()
	if not probed_any:
		if sole_blocker == null and hold == HOLD_OWNED and owner != null and owner != car and car.progress + distance >= stop - STOP_LINE_TOLERANCE:
			_record_block(car, owner)
		elif not plan_probe_skipped:
			_erase_block_target(car)
		return
	if sole_blocker == null and hold == HOLD_OWNED and owner != null and owner != car and car.progress + distance >= stop - STOP_LINE_TOLERANCE:
		sole_blocker = owner
	_record_block(car, sole_blocker)


## Purges all tracking state referencing a car that is leaving traffic (deleted
## or orphaned off-road), including incoming/outgoing block edges, STOP timers,
## active pass-through pairs, and cooldowns.
func forget_car(car: Node2D) -> void:
	if car == null: return
	_follow_co_blockers.erase(car)
	_claim_cache.erase(car)
	_claim_spare.erase(car)
	for node in _owners.keys():
		if _owners[node] == car: _owners.erase(node)
	if _has_blocks:
		_erase_block_target(car)
		if _targeted_by.has(car):
			for src in _block_target.keys():
				if _block_target[src] == car: _erase_block_target(src)
		if not _spacing_stop_since.is_empty(): _spacing_stop_since.erase(car)
		_has_blocks = not _block_target.is_empty() or not _spacing_stop_since.is_empty()
	if not _pass_pairs.is_empty():
		for i in range(_pass_pairs.size() - 1, -1, -1):
			var pair: Dictionary = _pass_pairs[i]
			if pair.a == car or pair.b == car:
				var other = pair.b if pair.a == car else pair.a
				_end_pass_participation(car, other)
				_end_pass_participation(other, car)
				_pass_pairs.remove_at(i)
	if not _pass_cooldown.is_empty():
		var id_str := str(car.get_instance_id())
		var prefix := id_str + ":"
		var suffix := ":" + id_str
		for key in _pass_cooldown.keys():
			if str(key).begins_with(prefix) or str(key).ends_with(suffix):
				_pass_cooldown.erase(key)


func _pass_crossings(car: Node2D) -> Array:
	if not _index_ok(): return world._roads.rail_crossings
	var turn_road: int = car.turn.get("road", -1) if not car.turn.is_empty() else -1
	return _crossings_for(car.road, turn_road, -1) if turn_road >= 0 and turn_road != car.road else _crossings_by_road.get(car.road, _EMPTY)


func _inside_closed_crossing(car: Node2D) -> bool:
	for crossing in _pass_crossings(car):
		if car.position.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
		if _occupies(car, crossing) and _closed(crossing): return true
	return false


## Maintains active pair pass-through excuses and opens one when two vehicles
## have blocked only each other for MUTUAL_BLOCK_SECONDS with no rule holding them.
## A follower standing behind its leader records a real edge to that leader in
## _advance when spacing behind the leader is the binding limit, so a leader
## sole-blocked by its follower (across a hairpin fold) forms the same exact
## two-edge cycle here; an ordinary queue has only follower->leader edges and
## never a cycle.
## Only the winner is excused at first; the yielder keeps normal spacing against
## the winner until the winner has moved PASS_THROUGH_CLEAR_MOVE or stalled for
## PASS_THROUGH_WINNER_STALL (so a yielder that is the only one able to move goes).
func _refresh_pass_pairs() -> void:
	for i in range(_pass_pairs.size() - 1, -1, -1):
		var pair: Dictionary = _pass_pairs[i]
		var raw_a = pair.a
		var raw_b = pair.b
		var a: Node2D = raw_a if is_instance_valid(raw_a) else null
		var b: Node2D = raw_b if is_instance_valid(raw_b) else null
		var reason := ""
		if a == null or b == null or a not in world._cars or b not in world._cars or a.road < 0 or b.road < 0:
			reason = "invalid"
		elif a.stopped or b.stopped or a.crossing_retreat or b.crossing_retreat or a.dwell_remaining > 0.0 or b.dwell_remaining > 0.0 or a.loading_holds > 0 or b.loading_holds > 0:
			reason = "stopped"
		else:
			var step_a := Vector2(pair.last_pos_a).distance_to(a.position)
			var step_b := Vector2(pair.last_pos_b).distance_to(b.position)
			pair.moved_a = float(pair.moved_a) + step_a
			pair.moved_b = float(pair.moved_b) + step_b
			pair.last_pos_a = a.position
			pair.last_pos_b = b.position
			if step_a > 0.001 or step_b > 0.001:
				pair.still_since = _sim_time
			elif not pair.has("still_since"):
				pair.still_since = _sim_time
			var clearing_a := _inside_closed_crossing(a)
			var clearing_b := _inside_closed_crossing(b)
			# Both vehicles on the rails: neither is the sole clearing vehicle,
			# so the crossing-clearance flag drops and the normal yielder upgrade can excuse
			# the other vehicle too. The exactly-one-inside case below re-arms
			# it for the vehicle still on the rails. Neither vehicle inside: the
			# clearing reason is gone, so the flag drops there too instead of
			# keeping the capped-phase and hard-end rules switched off forever.
			if pair.get("crossing_clearance", false) and (clearing_a == clearing_b):
				pair.crossing_clearance = false
			if clearing_a != clearing_b:
				var clearing := a if clearing_a else b
				var outside := b if clearing_a else a
				pair.winner = clearing
				pair.yielder = outside
				pair.crossing_clearance = true
				pair.yielder_excused = false
				_set_pass_excuse(outside, clearing, false)
				_set_pass_excuse(clearing, outside, true)
			var raw_winner = pair.winner
			var winner: Node2D = raw_winner if is_instance_valid(raw_winner) else a
			var winner_is_a := winner == a
			var yielder: Node2D = b if winner_is_a else a
			var winner_moved := float(pair.moved_a) if winner_is_a else float(pair.moved_b)
			var winner_step := step_a if winner_is_a else step_b
			var dt_step := maxf(0.0, _sim_time - float(pair.last_time))
			pair.last_time = _sim_time
			if winner_step < 0.001: pair.winner_stall = float(pair.winner_stall) + dt_step
			else: pair.winner_stall = 0.0
			var crossing_clearance: bool = pair.get("crossing_clearance", false)
			var winner_only: bool = pair.get("winner_only", false)
			if not crossing_clearance and not winner_only and not pair.get("winner_restored", false) and not bool(pair.yielder_excused) and (winner_moved >= PASS_THROUGH_CLEAR_MOVE or float(pair.winner_stall) >= PASS_THROUGH_WINNER_STALL):
				pair.yielder_excused = true
				_set_pass_excuse(yielder, winner, true)
			var duration := _sim_time - float(pair.started)
			var gap := _car_gap(a.position, a.rotation, b, a)
			var yielder_moved := float(pair.moved_b) if winner_is_a else float(pair.moved_a)
			var may_close_by_gap: bool = winner_moved >= PASS_THROUGH_CLEAR_MOVE or yielder_moved >= PASS_THROUGH_CLEAR_MOVE
			# Expiry ends the attempt once the bodies have room to separate
			# under normal spacing. Revoking the excuse inside the other body
			# can leave neither vehicle able to make its next step.
			if duration >= PASS_THROUGH_MAX_SECONDS:
				if not pair.get("capped", false):
					pair.capped = true
					pass_through_capped_count += 1
					if gap < TURN_GAP:
						if not _separating_pass.has(a): _separating_pass[a] = []
						if not _separating_pass.has(b): _separating_pass[b] = []
						_separating_pass[a].append(b)
						_separating_pass[b].append(a)
				if gap >= TURN_GAP or duration >= PASS_THROUGH_MAX_SECONDS + 3.0 * PASS_SEPARATING_STILL_SECONDS:
					# Absolute bound: separating, restored and both-excuse phases
					# together last at most three still intervals after the cap.
					reason = "cap"
				elif not pair.get("winner_restored", false) and _sim_time - float(pair.get("still_since", float(pair.started))) >= PASS_SEPARATING_STILL_SECONDS:
					# Bounded separating: neither vehicle moved, so the original
					# winner gets its normal excuse back and finishes along its
					# path (turn included; gates, lights, STOP and other vehicles
					# still apply outside the pair). Clearing the separating
					# entries is what lets its turn start again.
					pair.winner_restored = true
					pair.yielder_excused = false
					pair.still_since = _sim_time
					_clear_separating(a, b)
					_clear_separating(b, a)
					_set_pass_excuse(winner, yielder, true)
					_set_pass_excuse(yielder, winner, false)
				elif pair.get("winner_restored", false) and not pair.get("both_restored", false) and (clearing_a or clearing_b) and _sim_time - float(pair.get("still_since", _sim_time)) >= PASS_SEPARATING_STILL_SECONDS:
					# Still nothing moved on closed rails after the restore:
					# excuse both so either vehicle can work its way off the
					# rails past the other. _crossing_clear still refuses any
					# new entry onto the closed crossing for pair vehicles.
					pair.both_restored = true
					pair.still_since = _sim_time
					_set_pass_excuse(a, b, true)
					_set_pass_excuse(b, a, true)
				elif pair.get("winner_restored", false) and _sim_time - float(pair.get("still_since", _sim_time)) >= PASS_SEPARATING_STILL_SECONDS and (pair.get("both_restored", false) or (not crossing_clearance and not clearing_a and not clearing_b)):
					# Still nothing moved after the restore (or after the
					# both-excuse phase on closed rails): end the pair in
					# every state, so it cannot keep either vehicle out of
					# every other recovery - a winner blocked by a third
					# vehicle can then pair with that vehicle instead.
					reason = "cap"
				elif not crossing_clearance and not pair.get("winner_restored", false):
					_set_pass_excuse(a, b, true)
					_set_pass_excuse(b, a, true)
			elif may_close_by_gap and gap >= GAP and crossing_clearance and not clearing_a and not clearing_b:
				reason = "clear"
			elif may_close_by_gap and gap >= GAP and not clearing_a and not clearing_b and ((float(pair.moved_a) >= PASS_THROUGH_CLEAR_MOVE and float(pair.moved_b) >= PASS_THROUGH_CLEAR_MOVE) or gap >= GAP + 16.0) and not _pair_turn_conflicts(a, b, pair.get("junctions", []) if winner_only else []):
				reason = "clear"
		if not reason.is_empty():
			var elapsed := maxf(0.0, _sim_time - float(pair.started))
			pass_through_total_seconds += elapsed
			pass_through_max_seconds = maxf(pass_through_max_seconds, elapsed)
			if a != null and b != null:
				var key := _pair_key(a, b)
				if reason == "cap":
					var strikes := int(_pass_cooldown.get(key, {}).get("count", 0)) + 1
					var wait := minf(60.0, PASS_THROUGH_BACKOFF_SECONDS * pow(2.0, float(mini(strikes - 1, 4))))
					_pass_cooldown[key] = {"until": _sim_time + wait, "count": strikes}
				elif reason == "clear":
					_pass_cooldown.erase(key)
			_end_pass_participation(raw_a, raw_b)
			_end_pass_participation(raw_b, raw_a)
			if a != null: _erase_block_target(a)
			if b != null: _erase_block_target(b)
			_pass_pairs.remove_at(i)
	if not pass_through_enabled or _block_target.size() < 2: return
	for raw_a in _block_target.keys():
		if not is_instance_valid(raw_a):
			_erase_block_target(raw_a)
			continue
		var a: Node2D = raw_a
		if _pass_active.has(a): continue
		var raw_b = _block_target[a]
		if not is_instance_valid(raw_b):
			_erase_block_target(a)
			continue
		var b: Node2D = raw_b
		if _block_target.get(b) != a or _pass_active.has(b): continue
		if _car_order(a) >= _car_order(b): continue
		if a not in world._cars or b not in world._cars or a.road < 0 or b.road < 0: continue
		if a.stopped or b.stopped or a.crossing_retreat or b.crossing_retreat or a.dwell_remaining > 0.0 or b.dwell_remaining > 0.0 or a.loading_holds > 0 or b.loading_holds > 0: continue
		if _sim_time - float(_block_since.get(a, _sim_time)) < MUTUAL_BLOCK_SECONDS - MUTUAL_BLOCK_TRACK_AFTER: continue
		if _sim_time - float(_block_since.get(b, _sim_time)) < MUTUAL_BLOCK_SECONDS - MUTUAL_BLOCK_TRACK_AFTER: continue
		if not _pass_cooldown.is_empty():
			var cd: Dictionary = _pass_cooldown.get(_pair_key(a, b), {})
			if not cd.is_empty() and _sim_time < float(cd.until): continue
		var clearing_a := _inside_closed_crossing(a)
		var clearing_b := _inside_closed_crossing(b)
		if _pair_rule_held(a, b, clearing_b) or _pair_rule_held(b, a, clearing_a): continue
		# An edge recorded through ambiguous co-blockers rests on those cars
		# still standing in wait on the follower; revalidate at opening, since
		# a child stop since recording is not yet reflected in stored edges.
		var stale_co_blocker := false
		for side in [a, b]:
			var co_blockers = _follow_co_blockers.get(side)
			if co_blockers == null: continue
			for other in co_blockers:
				if _block_excluded(other) or not other.waiting or _block_target.get(other) != side:
					stale_co_blocker = true
					break
			if stale_co_blocker: break
		if stale_co_blocker: continue
		var winner := (a if clearing_a else b) if clearing_a != clearing_b else _pass_winner(a, b)
		_open_pass_pair(a, b, winner, clearing_a != clearing_b)


func _open_pass_pair(a: Node2D, b: Node2D, winner: Node2D, crossing_clearance: bool, winner_only := false) -> void:
	var yielder := b if winner == a else a
	# Junctions where a pending turn may keep this pair (finding 4): each
	# vehicle's turn, its adopted plan, or the junction it owns while waiting.
	var junctions: Array = []
	for vehicle in [a, b]:
		var junction_node := -1
		if not vehicle.turn.is_empty(): junction_node = int(vehicle.turn_node)
		if junction_node < 0 and not vehicle.plan.is_empty(): junction_node = int(vehicle.plan.get("node", -1))
		if junction_node < 0: junction_node = int(vehicle.held_node)
		if junction_node >= 0 and junction_node not in junctions: junctions.append(junction_node)
	_pass_pairs.append({"a": a, "b": b, "winner": winner, "yielder": yielder, "started": _sim_time, "last_time": _sim_time, "moved_a": 0.0, "moved_b": 0.0, "last_pos_a": a.position, "last_pos_b": b.position, "yielder_excused": false, "winner_stall": 0.0, "crossing_clearance": crossing_clearance, "winner_only": winner_only, "still_since": _sim_time, "junctions": junctions})
	_pass_active[a] = int(_pass_active.get(a, 0)) + 1
	_pass_active[b] = int(_pass_active.get(b, 0)) + 1
	_set_pass_excuse(winner, yielder, true)
	pass_through_count += 1
	_clear_block(a)
	_clear_block(b)


func _pair_rule_held(car: Node2D, other: Node2D = null, partner_clearing := false) -> bool:
	if not car.turn.is_empty() or car.edge < 0: return false
	var network = world._roads.network
	if car.edge >= network.edges.size(): return false
	var edge: Dictionary = network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	var trim := minf(_trim(car.edge, node), maxf(0.0, edge.length - car.progress))
	var rem_to_line := maxf(0.0, edge.length - trim - car.progress)
	# _signal_not_green covers all non-green aspects, including linked pedestrian signals.
	# Downstream STOP / red signals beyond early-rescue range (16 px) do not constrain
	# an upstream mutual block; the car still obeys them once freed. Inside that
	# range a red signal still vetoes. A STOP vetoes only until the car has
	# stood held by spacing for STOP_SECONDS (the same stand the early rescue
	# in _free_exit accepts in place of the line); the junction hold still
	# gates the turn itself until the STOP is done.
	if rem_to_line <= 16.0 and _signal_not_green(car, node): return true
	if rem_to_line <= 16.0 and _stop_pending_here(car, node):
		var spacing_aged: bool = _spacing_stop_since.has(car) and _sim_time - float(_spacing_stop_since[car]) >= STOP_SECONDS - 0.0001
		if not spacing_aged: return true
	var rule_reach := _pair_clear_reach(car, other, rem_to_line)
	if not _pedestrian_by_road.is_empty():
		var ped := _pedestrian_limit(car, rule_reach + 0.5)
		if ped >= 0.0 and ped <= rule_reach: return true
	# A linked zebra stops the car at its own line, which can sit far beyond the
	# 16 px signal gate above; a car standing there is held by the rule, not by
	# the other vehicle of the pair.
	if not world._roads.ped_signal_by_node.is_empty():
		var ped_sig := _ped_signal_limit(car, false)
		if ped_sig >= 0.0 and ped_sig <= rule_reach: return true
	var cross := _crossing_limit(car, rule_reach + 0.5)
	if cross >= 0.0 and cross <= rule_reach and not partner_clearing: return true
	if car.kind == "bus":
		var bus_stop := _next_bus_stop(car)
		if not bus_stop.is_empty() and float(bus_stop.distance) <= rule_reach: return true
	return false


## Whether a turn still conflicts with the partner body. An active turn always
## counts. A pending plan counts only when `junctions` is null (any junction,
## for direct callers) or when its plan belongs to one of the junctions where
## the pair opened; a later turn elsewhere takes normal spacing again.
func _pair_turn_conflicts(a: Node2D, b: Node2D, junctions = null) -> bool:
	if not a.turn.is_empty() and _remaining_gap(b.position, b.rotation, a, b.body_half_length() - 8.0) < TURN_GAP: return true
	if not b.turn.is_empty() and _remaining_gap(a.position, a.rotation, b, a.body_half_length() - 8.0) < TURN_GAP: return true
	if junctions == null: return _plan_conflicts(a, b) or _plan_conflicts(b, a)
	for mover in [a, b]:
		if mover.plan.is_empty(): continue
		if int(mover.plan.get("node", -1)) not in junctions: continue
		if _plan_conflicts(mover, b if mover == a else a): return true
	return false


func _plan_conflicts(mover: Node2D, other: Node2D) -> bool:
	if not mover.turn.is_empty() or mover.plan.is_empty() or not mover.plan.has("points"): return false
	var points: PackedVector2Array = mover.plan.points
	if points.size() != 4: return false
	var own_half: float = other.body_half_length() - 8.0
	var cached = _claim_cache.get(mover)
	if cached != null and cached.points == points and not cached.origins.is_empty():
		return other.position.distance_squared_to(cached.center) <= cached.reach_sq and _claim_gap(cached, other.position, other.rotation, own_half) < TURN_GAP + 1.0
	var curve := Car.curve_from(points)
	var checked: float = minf(curve.get_baked_length(), TERMINAL_ENTRY_CHECK) if mover.plan.get("terminal", false) else curve.get_baked_length()
	var stride := 2.0 if checked < 40.0 else 4.0
	var steps := maxi(1, ceili(checked / stride))
	var mover_half: float = mover.body_half_length() - 8.0
	var prev_s := 0.0
	var prev_angle := 0.0
	for i in steps + 1:
		var s := checked * i / steps
		var at := curve.sample_baked_with_rotation(s)
		var rot := at.get_rotation()
		if i > 0:
			var turn_step := absf(angle_difference(prev_angle, rot))
			if turn_step > 0.25 and s - prev_s > 0.5:
				var sub := mini(8, maxi(2, ceili(turn_step / 0.25)))
				for k in range(1, sub):
					var between := curve.sample_baked_with_rotation(lerpf(prev_s, s, float(k) / sub))
					if capsule_gap(other.position, other.rotation, between.origin, between.get_rotation(), own_half, mover_half) < TURN_GAP + 1.0:
						return true
		if capsule_gap(other.position, other.rotation, at.origin, rot, own_half, mover_half) < TURN_GAP + 1.0:
			return true
		prev_s = s
		prev_angle = rot
	return false


func _on_main_road(car: Node2D) -> bool:
	if not car.turn.is_empty() or car.edge < 0: return false
	var network = world._roads.network
	if car.edge >= network.edges.size(): return false
	var edge: Dictionary = network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	var sign = _sign_at(node)
	return sign != null and sign.keys.has(car.edge * 2 + (1 if car.direction > 0 else 0))


## Right of way for a mutual-block pair: main road by priority signs, else the
## vehicle already in its turn, else the bus, else deterministic car list order.
func _pass_winner(a: Node2D, b: Node2D) -> Node2D:
	var a_main := _on_main_road(a)
	var b_main := _on_main_road(b)
	if a_main != b_main: return a if a_main else b
	var a_turn: bool = not a.turn.is_empty()
	var b_turn: bool = not b.turn.is_empty()
	if a_turn != b_turn: return a if a_turn else b
	var a_bus: bool = a.kind == "bus"
	var b_bus: bool = b.kind == "bus"
	if a_bus != b_bus: return a if a_bus else b
	return a if _car_order(a) < _car_order(b) else b


## Returns the single vehicle blocking `point`/`angle` under clear_cars, or null
## when zero or two or more distinct vehicles block it. Called only after a refusal.
func _sole_blocker(car: Node2D, point: Vector2, angle: float, spacing: float, previous: Vector2, previous_angle: float, ignore_oncoming := true, allow_lane_pass := false, allow_close_escape := false, close_previous := Vector2(INF, INF), close_previous_angle := INF) -> Node2D:
	var is_new: bool = car == null or car not in world._cars
	var own_half: float = car.body_half_length() - 8.0 if car != null else 8.0
	var near_sq := pow(own_half + Car.BUS_HALF_LENGTH - 8.0 + spacing, 2)
	var moved: bool = is_new or point.distance_squared_to(previous) > 0.000001 or absf(angle_difference(angle, previous_angle)) > 0.0001
	var found: Node2D = null
	var candidates: Array = _spacing_candidates(point, sqrt(near_sq)) if _using_spacing_grid else world._cars
	var pass_partners: Array = _pass_partner.get(car, _EMPTY) if not _pass_partner.is_empty() and not is_new else _EMPTY
	var car_can_oncoming: bool = ignore_oncoming and not is_new and car.turn.is_empty() and car.edge >= 0 and car.lane_mix > 0.9
	for other in candidates:
		if other == car or _detached(other) or other in pass_partners: continue
		if car_can_oncoming and other.turn.is_empty() and car.road == other.road and absf(car.offset - other.offset) < ONCOMING_REACH and car.direction != other.direction and other.lane_mix > 0.9: continue
		var blocked := false
		var distance_sq := point.distance_squared_to(other.position)
		var same_lane: bool = car != null and car.turn.is_empty() and car.edge >= 0 and other.edge == car.edge and other.direction == car.direction
		var required := minf(spacing, TURN_GAP) if not other.turn.is_empty() and not same_lane else spacing
		if distance_sq < near_sq and distance_sq < pow(own_half + other.body_half_length() - 8.0 + required, 2):
			var gap := _car_gap(point, angle, other, car)
			if gap < required and not (not is_new and _leaving_turn_exit(car, other, point, previous)) and _spacing_blocks(car, other, gap, required, previous, previous_angle, is_new, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle):
				blocked = true
		if not blocked and not other.turn.is_empty() and moved:
			if _turn_reservation_blocks(car, other, point, angle, previous, previous_angle, own_half, is_new, allow_lane_pass):
				blocked = true
		if blocked:
			if found == null: found = other
			elif found != other: return null
	return found


## Every vehicle blocking `point`/`angle` under the _sole_blocker rules, without
## the early exit on the second blocker. Used only by the follower evidence in
## _advance, at the 2 Hz probe cadence.
func _pose_blockers(car: Node2D, point: Vector2, angle: float, spacing: float, previous: Vector2, previous_angle: float, ignore_oncoming := true, allow_lane_pass := false, allow_close_escape := false, close_previous := Vector2(INF, INF), close_previous_angle := INF) -> Array:
	var is_new: bool = car == null or car not in world._cars
	var own_half: float = car.body_half_length() - 8.0 if car != null else 8.0
	var near_sq := pow(own_half + Car.BUS_HALF_LENGTH - 8.0 + spacing, 2)
	var moved: bool = is_new or point.distance_squared_to(previous) > 0.000001 or absf(angle_difference(angle, previous_angle)) > 0.0001
	var found: Array = []
	var candidates: Array = _spacing_candidates(point, sqrt(near_sq)) if _using_spacing_grid else world._cars
	var pass_partners: Array = _pass_partner.get(car, _EMPTY) if not _pass_partner.is_empty() and not is_new else _EMPTY
	var car_can_oncoming: bool = ignore_oncoming and not is_new and car.turn.is_empty() and car.edge >= 0 and car.lane_mix > 0.9
	for other in candidates:
		if other == car or _detached(other) or other in pass_partners: continue
		if car_can_oncoming and other.turn.is_empty() and car.road == other.road and absf(car.offset - other.offset) < ONCOMING_REACH and car.direction != other.direction and other.lane_mix > 0.9: continue
		var blocked := false
		var distance_sq := point.distance_squared_to(other.position)
		var same_lane: bool = car != null and car.turn.is_empty() and car.edge >= 0 and other.edge == car.edge and other.direction == car.direction
		var required := minf(spacing, TURN_GAP) if not other.turn.is_empty() and not same_lane else spacing
		if distance_sq < near_sq and distance_sq < pow(own_half + other.body_half_length() - 8.0 + required, 2):
			var gap := _car_gap(point, angle, other, car)
			if gap < required and not (not is_new and _leaving_turn_exit(car, other, point, previous)) and _spacing_blocks(car, other, gap, required, previous, previous_angle, is_new, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle):
				blocked = true
		if not blocked and not other.turn.is_empty() and moved:
			if _turn_reservation_blocks(car, other, point, angle, previous, previous_angle, own_half, is_new, allow_lane_pass):
				blocked = true
		if blocked: found.append(other)
	return found


## Whether `other` may not hold a mutual-block edge at all: stopped by the
## child, dwelling, loading, retreating from a crossing, or gone. The same
## exclusion set _record_block uses.
func _block_excluded(other) -> bool:
	return other == null or not is_instance_valid(other) or other.road < 0 or other.is_queued_for_deletion() or other.stopped or other.crossing_retreat or other.dwell_remaining > 0.0 or other.loading_holds > 0


## Follower evidence for an ambiguous refusal (see _advance): at the actual
## refused pose captured in _advance (never a rebuilt centred pose, which a car
## returning from an overtake would not match), the leader itself blocks the
## attempted step, no rule limit capped that step, and every other blocker is
## standing in wait on this follower (its recorded edge targets the follower
## and it is not excluded), so spacing behind the leader is what holds the
## follower standing. Returns the other blockers, or null without evidence; a
## claim-only or crossing refusal records no edge here.
func _leader_co_blocks(car: Node2D, lead_car: Node2D, distance: float, pedestrian_limit: float, ped_signal_limit: float, limit: float, bus_stop: Dictionary, hold: int, stop_room: float):
	if car == null or lead_car == null or car.edge < 0 or car.turn.is_empty() == false: return null
	if not _pb_refused: return null
	if hold == HOLD_OWNED or hold == HOLD_GIVE_WAY: return null
	if pedestrian_limit >= 0.0 and pedestrian_limit <= distance: return null
	if ped_signal_limit >= 0.0 and ped_signal_limit <= distance: return null
	if limit >= 0.0 and limit <= distance: return null
	if not bus_stop.is_empty() and float(bus_stop.distance) <= distance: return null
	if stop_room <= distance: return null
	var gap_next := _car_gap(_pb_refused_pose, _pb_refused_angle, lead_car, car)
	if gap_next >= GAP: return null
	if not _spacing_blocks(car, lead_car, gap_next, GAP, car.position, car.rotation, false, distance > 0.0, true, Vector2(INF, INF), INF): return null
	var blockers: Array = _pose_blockers(car, _pb_refused_pose, _pb_refused_angle, GAP, car.position, car.rotation, true, distance > 0.0, true)
	if not blockers.has(lead_car): return null
	var co_blockers: Array = []
	for other in blockers:
		if other == lead_car: continue
		if _block_excluded(other) or not other.waiting or _block_target.get(other) != car: return null
		co_blockers.append(other)
	return co_blockers


func _sole_claim_blocker(car: Node2D, point: Vector2, angle: float, previous: Vector2, previous_angle: float) -> Node2D:
	var own_half: float = car.body_half_length() - 8.0
	var pass_partners: Array = _pass_partner.get(car, _EMPTY) if not _pass_partner.is_empty() else _EMPTY
	var car_can_oncoming: bool = car.turn.is_empty() and car.edge >= 0 and car.lane_mix > 0.9
	var found: Node2D = null
	for claim in _claims:
		var owner: Node2D = claim.car
		if owner == car or not owner.turn.is_empty() or owner in pass_partners: continue
		var blocked := false
		if car_can_oncoming and car.road == owner.road:
			var owner_reach: float = own_half + float(claim.half) + GAP
			if point.distance_squared_to(owner.position) < owner_reach * owner_reach and absf(car.offset - owner.offset) < ONCOMING_REACH and car.direction != owner.direction and owner.lane_mix > 0.9:
				var owner_gap := capsule_gap(point, angle, owner.position, owner.rotation, own_half, claim.half)
				if owner_gap < GAP and owner_gap < capsule_gap(previous, previous_angle, owner.position, owner.rotation, own_half, claim.half) - 0.0001:
					blocked = true
		if not blocked and point.distance_squared_to(claim.center) <= claim.reach_sq:
			var gap := _claim_gap(claim, point, angle, own_half)
			if gap < TURN_GAP + 1.0 and gap < _claim_gap(claim, previous, previous_angle, own_half) - 0.0001:
				blocked = true
		if blocked:
			if found == null: found = owner
			elif found != owner: return null
	return found


func _claim_gap(claim: Dictionary, point: Vector2, angle: float, own_half: float) -> float:
	var origins: PackedVector2Array = claim.origins
	var angles: PackedFloat64Array = claim.angles
	var half: float = claim.half
	var gap := INF
	for i in origins.size(): gap = minf(gap, capsule_gap(point, angle, origins[i], angles[i], own_half, half))
	return gap


func _turn_reservation_blocks(car: Node2D, other: Node2D, point: Vector2, angle: float, previous: Vector2, previous_angle: float, own_half: float, is_new: bool, allow_lane_pass: bool) -> bool:
	var reserved := _remaining_gap(point, angle, other, own_half)
	if reserved >= TURN_GAP: return false
	if is_new: return true
	if reserved >= _remaining_gap(previous, previous_angle, other, own_half) - 0.0001: return false
	return not (allow_lane_pass and _clearing_terminal_exit(car, other, point, angle, previous, previous_angle, own_half))


## A car that has left a terminal's exit lane and is moving away from the exit end
## of a turn that is still entering there. Its own motion can only open the gap,
## so the close-gap refusal against that turning car would only deadlock them.
func _leaving_turn_exit(car: Node2D, other: Node2D, point: Vector2, previous: Vector2) -> bool:
	if car == null or other == null: return false
	var turn: Dictionary = other.turn
	if not turn.get("terminal", false) or not car.turn.is_empty() or car.road != turn.road or car.direction != turn.direction: return false
	if (car.offset - turn.offset) * car.direction < -0.001: return false
	var points: PackedVector2Array = turn.points
	var endpoint := points[-1]
	var forward := (endpoint - points[-2]).normalized()
	return (point - endpoint).dot(forward) > (previous - endpoint).dot(forward) + 0.0001


## In the terminal's departure lane, a car already beyond the merge can
## clear it even while its tail still overlaps the reserved sweep. A small
## change in angle or rounding can decrease the capsule gap inside that
## sweep even as the whole car advances beyond its end. Live body and
## crossing clearance still apply.
func _clearing_terminal_exit(car: Node2D, other: Node2D, point: Vector2, angle: float, previous: Vector2, previous_angle: float, own_half: float) -> bool:
	var turn: Dictionary = other.turn
	if not turn.get("terminal", false) or car.pass_phase != 0 or car.lane_mix != 1.0: return false
	if car.road != turn.road or car.direction != turn.direction or (car.offset - turn.offset) * car.direction <= 0.0: return false
	var points: PackedVector2Array = turn.points
	var endpoint := points[-1]
	var forward := (endpoint - points[-2]).normalized()
	var rear_before := (previous - endpoint).dot(forward) - own_half * absf(Vector2.from_angle(previous_angle).dot(forward))
	var rear_after := (point - endpoint).dot(forward) - own_half * absf(Vector2.from_angle(angle).dot(forward))
	if rear_before < 0.0 or rear_after <= rear_before: return false
	# All Bézier handles (so the whole curve) must already be behind this car's axis.
	for i in points.size() - 1:
		if (points[i] - endpoint).dot(forward) > rear_before: return false
	return true


## Whether a pose `gap` from `other`, already under the `required` spacing, must be
## refused. Below physical clearance (`TURN_GAP`) only strictly separating motion
## passes, so a car pressed against the one behind it can still drive away.
func _spacing_blocks(car: Node2D, other: Node2D, gap: float, required: float, previous: Vector2, previous_angle: float, is_new: bool, allow_lane_pass: bool, allow_close_escape: bool, close_previous: Vector2, close_previous_angle: float) -> bool:
	if is_new: return true
	# Turn planning uses the original pose for the comfort margin, but compares
	# neighboring samples for movement below physical clearance.
	var before := _car_gap(previous, previous_angle, other, car)
	if gap < TURN_GAP:
		if close_previous.is_finite(): before = _car_gap(close_previous, close_previous_angle, other, car)
		return not allow_close_escape or gap <= before + 0.0001
	return gap < before - 0.0001 and not (allow_lane_pass and _clears_along_lane(car, other, required))


## Whether continuing along the car's own lane clears a stationary `other` back
## to `required` without ever dropping below physical clearance (`TURN_GAP`).
## Prevents a gentle curve from deadlocking a vehicle whose side is grazed at
## `GAP` by a waiting car.
func _clears_along_lane(car: Node2D, other: Node2D, required: float) -> bool:
	if car == null or not car.turn.is_empty() or car.edge < 0 or car.pass_phase != 0 or car.lane_mix != 1.0: return false
	if other.speed >= 0.01 and not (other.edge == car.edge and other.direction == car.direction and other.progress < car.progress): return false
	var network = world._roads.network
	if car.edge >= network.edges.size(): return false
	var edge: Dictionary = network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	var reach: float = car.body_half_length() + other.body_half_length() + required + 16.0
	var limit: float = minf(edge.length - _trim(car.edge, node), car.progress + reach)
	if limit <= car.progress: return false
	var cross_limit: float = _crossing_limit(car, limit - car.progress)
	if cross_limit >= 0.0: limit = minf(limit, car.progress + cross_limit)
	if not _pedestrian_by_road.is_empty():
		var ped_limit: float = _pedestrian_limit(car, limit - car.progress)
		if ped_limit >= 0.0: limit = minf(limit, car.progress + ped_limit)
	if limit <= car.progress: return false
	var at: float = car.progress
	while at < limit:
		at = minf(limit, at + 1.0)
		var frame: Transform2D = network.lane_frame(car.edge, car.direction, at)
		var ahead_gap := _car_gap(frame.origin, frame.x.angle(), other, car)
		if ahead_gap < TURN_GAP: return false
		if ahead_gap >= required: return true
	return false


## Vehicles passing each other in the two lanes of one road never block
## each other; in a tight bend their bodies would otherwise overlap and both stop.
func _oncoming(car: Node2D, other: Node2D) -> bool:
	# A car out in the oncoming lane shares it with the traffic there.
	return car != null and car in world._cars and car.turn.is_empty() and other.turn.is_empty() and car.edge >= 0 and car.road == other.road and absf(car.offset - other.offset) < ONCOMING_REACH and car.direction != other.direction and car.lane_mix > 0.9 and other.lane_mix > 0.9


func _build_spacing_grid() -> void:
	_clear_spacing_grid()
	_using_spacing_grid = true
	for car in world._cars:
		if _detached(car): continue
		_index_spacing_car(car)


func _clear_spacing_grid() -> void:
	_using_spacing_grid = false
	_spacing_grid.clear()
	_spacing_cells.clear()
	_turning_cars.clear()


## A car that a road erase left off the road (no road, no parking lot) is not an obstacle; the
## parked and the leaving cars keep their lot and still count.
static func _detached(other: Node2D) -> bool:
	return other.road < 0 and other.parked_lot == null


func _index_spacing_car(car: Node2D) -> void:
	var cell := Vector2i((car.position / SPACING_CELL).floor())
	if _spacing_cells.get(car) != cell:
		if _spacing_cells.has(car):
			var old: Vector2i = _spacing_cells[car]
			_spacing_grid[old].erase(car)
			if _spacing_grid[old].is_empty(): _spacing_grid.erase(old)
		if not _spacing_grid.has(cell): _spacing_grid[cell] = []
		_spacing_grid[cell].append(car)
		_spacing_cells[car] = cell
	if car.turn.is_empty(): _turning_cars.erase(car)
	else: _turning_cars[car] = true


func _spacing_candidates(point: Vector2, radius: float) -> Array:
	var low := Vector2i(((point - Vector2.ONE * radius) / SPACING_CELL).floor())
	var high := Vector2i(((point + Vector2.ONE * radius) / SPACING_CELL).floor())
	var candidates: Dictionary = {}
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for car in _spacing_grid.get(Vector2i(x, y), []): candidates[car] = true
	# A distant turning car reserves its whole future curve, not just its body.
	# Keep these few cars in every query, including long custom connectors.
	for car in _turning_cars: candidates[car] = true
	return candidates.keys()


func _remaining_gap(point: Vector2, angle: float, other: Node2D, own_half := 8.0) -> float:
	Stats.turn_queries += 1
	var start: float = other.turn.distance
	var length: float = other.turn_curve.get_baked_length()
	var reach: float = length - start + own_half + other.body_half_length() - 8 + TURN_GAP + 2
	if point.distance_squared_to(other.position) > reach * reach: return INF
	Stats.turn_exact += 1
	var stride := 2.0 if length - start < 40.0 else 4.0
	var steps := maxi(1, ceili((length - start) / stride))
	var gap := INF
	var previous_s := start
	var previous_angle := 0.0
	for i in steps + 1:
		var s := lerpf(start, length, float(i) / steps)
		var at: Transform2D = other.turn_curve.sample_baked_with_rotation(s)
		var rotation := at.get_rotation()
		if i > 0:
			var turn_step := absf(angle_difference(previous_angle, rotation))
			if turn_step > 0.25 and s - previous_s > 0.5:
				var sub := mini(8, maxi(2, ceili(turn_step / 0.25)))
				for k in range(1, sub):
					var between: Transform2D = other.turn_curve.sample_baked_with_rotation(lerpf(previous_s, s, float(k) / sub))
					gap = minf(gap, capsule_gap(point, angle, between.origin, between.get_rotation(), own_half, other.body_half_length() - 8))
		gap = minf(gap, capsule_gap(point, angle, at.origin, rotation, own_half, other.body_half_length() - 8))
		previous_s = s
		previous_angle = rotation
	return gap - 1.0  # Reserve a small allowance between sampled poses.


func _maneuver_clear(car: Node2D, plan: Dictionary, blockers = null) -> bool:
	var curve := Car.curve_from(plan.points)
	var checked: float = minf(curve.get_baked_length(), TERMINAL_ENTRY_CHECK) if plan.get("terminal", false) else curve.get_baked_length()
	var stride := 2.0 if checked < 40.0 else 4.0
	var steps := maxi(1, ceili(checked / stride))
	var previous: Vector2 = car.position
	var previous_angle: float = car.rotation
	var previous_s := 0.0
	var sample_angle := car.rotation
	for i in steps + 1:
		var s := checked * i / steps
		var at := curve.sample_baked_with_rotation(s)
		var rotation := at.get_rotation()
		if i > 0:
			var turn_step := absf(angle_difference(sample_angle, rotation))
			if turn_step > 0.25 and s - previous_s > 0.5:
				var sub := mini(8, maxi(2, ceili(turn_step / 0.25)))
				for k in range(1, sub):
					var between := curve.sample_baked_with_rotation(lerpf(previous_s, s, float(k) / sub))
					if not clear_cars(car, between.origin, between.get_rotation(), TURN_GAP + 1, car.position, car.rotation, false, false, true, previous, previous_angle):
						if blockers == null or not _collect_plan_blockers(car, between.origin, between.get_rotation(), previous, previous_angle, blockers): return false
					if not _crossing_clear(between.origin, between.get_rotation(), car, car.position):
						if blockers != null: blockers.clear()
						return false
					previous = between.origin
					previous_angle = between.get_rotation()
		if i != 0 or at.origin.distance_squared_to(previous) >= 0.000001 or absf(angle_difference(rotation, previous_angle)) >= 0.0001:
			if not clear_cars(car, at.origin, rotation, TURN_GAP + 1, car.position, car.rotation, false, false, true, previous, previous_angle):
				if blockers == null or not _collect_plan_blockers(car, at.origin, rotation, previous, previous_angle, blockers): return false
			if not _crossing_clear(at.origin, rotation, car, car.position):
				if blockers != null: blockers.clear()
				return false
			previous = at.origin
			previous_angle = rotation
		previous_s = s
		sample_angle = rotation
	return blockers == null or blockers.is_empty()


func _collect_plan_blockers(car: Node2D, point: Vector2, angle: float, previous: Vector2, previous_angle: float, blockers: Array) -> bool:
	var hits := _pose_blockers(car, point, angle, TURN_GAP + 1, car.position, car.rotation, false, false, true, previous, previous_angle)
	if hits.is_empty():
		blockers.clear()
		return false
	for hit in hits:
		if hit not in blockers: blockers.append(hit)
	return true


func _waits_on(other: Node2D, owner: Node2D) -> bool:
	var seen: Array = []
	while not _block_excluded(other) and other.waiting and not _pass_active.has(other) and other not in seen:
		seen.append(other)
		var next = _block_target.get(other)
		if not is_instance_valid(next): return false
		if next == owner: return true
		other = next
	return false


## A turn can be blocked at several points by a queue that cannot leave until
## its owner turns. Check the whole sweep and every dependency before granting
## any spacing excuse. The waiting cars retain normal spacing against each other.
func _recover_blocked_turn(owner: Node2D, blockers: Array) -> void:
	if not pass_through_enabled or owner.wait_seconds < MUTUAL_BLOCK_SECONDS or _block_excluded(owner) or _pass_active.has(owner): return
	var clearing := _inside_closed_crossing(owner)
	for other in blockers:
		if not _waits_on(other, owner) or _pair_rule_held(other, owner, clearing) or _pair_rule_held(owner, other): return
		if _inside_closed_crossing(other) and not clearing: return
		var cooldown: Dictionary = _pass_cooldown.get(_pair_key(owner, other), {})
		if not cooldown.is_empty() and _sim_time < float(cooldown.until): return
	for other in blockers:
		_open_pass_pair(owner, other, owner, clearing, true)


func _free_exit(car: Node2D) -> void:
	var network = world._roads.network
	var edge: Dictionary = network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	# A waiting vehicle never runs a red light to clear a blocked junction.
	if not world._roads.signal_nodes.is_empty() and world._roads.signal_nodes.has(node):
		var info: Dictionary = world._roads.signal_nodes[node]
		var arm: int = info.lane_to_arm.get(car.edge * 2 + (1 if car.direction > 0 else 0), -1)
		if signal_aspect(node, arm) != TrafficLights.ASPECT_GREEN: return
	var trim := minf(_trim(car.edge, node), maxf(0, edge.length - car.progress))
	# A car may stop just before the line and be unable to close even that
	# small remaining distance; a recovery must start at its actual pose.
	var stop: float = edge.length - trim
	var before_line: bool = car.progress < stop - 0.001
	var early: bool = car.progress < stop - 0.51
	var spacing_stop_ok := false
	if early:
		if not car.waiting or car.wait_seconds < YIELD_AFTER or car.progress < edge.length - _approach_reach(trim) or stop - car.progress > 16.0: return
		var sign = _sign_at(node)
		var lane_key: int = car.edge * 2 + (1 if car.direction > 0 else 0)
		if sign != null and sign.stop and not sign.keys.has(lane_key) and not car.stop_done:
			# Held by vehicle spacing before the STOP line for at least STOP_SECONDS:
			# may take a clear early rescue exit, without clearing stop_done until adopted.
			spacing_stop_ok = _spacing_stop_since.has(car) and _sim_time - float(_spacing_stop_since[car]) >= STOP_SECONDS - 0.0001
			if not spacing_stop_ok: return
	if before_line:
		if not _leader(car).is_empty(): return
		if not _pedestrian_by_road.is_empty() and _pedestrian_limit(car, stop - car.progress + 1.0) >= 0.0: return
		if _crossing_limit(car, stop - car.progress + 1.0) >= 0.0: return
		trim = edge.length - car.progress
	var owner = _owners.get(node)
	var yielding: bool = owner != car
	if yielding:
		if owner == null and spacing_stop_ok:
			if _right_of_way(car, node) == 1: return
		else:
			# A car already inside a tiny connector may block the reservation holder
			# outside it. Let a waiting driver with a safe exit clear the junction.
			# Never override an active turn, a deliberate stop or bus boarding.
			if not is_instance_valid(owner) or owner not in world._cars or owner.stopped or not owner.turn.is_empty(): return
			if not owner.waiting or owner.wait_seconds < YIELD_AFTER or car.wait_seconds < YIELD_AFTER: return
			if owner.dwell_remaining > 0 or owner.loading_holds > 0: return
			# At a junction with signs a side car takes over only after its STOP and
			# when the rules let it go, unless it is what blocks the holder's turn.
			var sign = _sign_at(node)
			if sign != null and not sign.keys.has(car.edge * 2 + (1 if car.direction > 0 else 0)) and not _blocks_plan(owner, car):
				if (sign.stop and not car.stop_done and not spacing_stop_ok) or _right_of_way(car, node) == 1: return
	# 0 = no plan adopted, 1 = adopted, 2 = the car's own drawn exit is blocked by a vehicle.
	var try_ports := func(ports: Array, indexed: bool) -> int:
		var result := 0
		for i in ports.size():
			for bend_scale in [1.0, 0.5]:
				# A driver already deep inside a restored junction may need a tighter
				# turn to clear another waiting car. Keep the same body clearance and
				# test the entire curve before transferring the reservation.
				if bend_scale != 1.0 and car.wait_seconds < YIELD_AFTER: continue
				var plan := _plan(car, node, trim, i, bend_scale, {} if indexed else ports[i])
				if not yielding and plan == car.plan:
					if not _maneuver_clear(car, plan): result = 2
					continue
				if _turn_blocked(car, plan) or _entry_reserved(plan): continue
				if not _maneuver_clear(car, plan):
					if plan == car.plan: result = 2
					continue
				# Turning left instead would cut across oncoming traffic it has to give
				# way to: leave that exit until the oncoming car has gone (it may take
				# the junction over itself), unless the car has stood very long.
				if car.wait_seconds < PRIORITY_GIVE_UP and _left_cuts_in(car, node, plan): continue
				if yielding:
					_owners[node] = car
					car.held_node = node
				var was_rescued: bool = car.plan.get("stop_rescued", false)
				if spacing_stop_ok:
					car.stop_done = true
					_spacing_stop_since.erase(car)
					_has_blocks = not _block_target.is_empty() or not _spacing_stop_since.is_empty()
				if before_line:
					plan["start_progress"] = car.progress
					if spacing_stop_ok or was_rescued: plan["stop_rescued"] = true
				car.plan = plan
				return 1
		return result
	var roomy_result: int = try_ports.call(_exit_ports(car, node), true)
	if roomy_result == 1: return
	# No roomy exit clears, and the car's own drawn exit is the blocked one (its
	# curve fails body clearance; crossing-blocked exits were already skipped
	# above): after a long wait a car (never a bus, whose tail would swing
	# through the junction while turning round in a short stub, see `_stub_holds`)
	# may clear the junction into such a stub and turn round there once the
	# junction is empty (Town seed 202612143).
	if roomy_result == 2 and car.kind != "bus" and car.wait_seconds >= PRIORITY_GIVE_UP:
		var ports: Array = _exit_ports(car, node)
		var stub_ports: Array = network.nodes[node].ports.filter(func(port): return (port.edge != car.edge or port.direction != -car.direction) and not (port in ports))
		try_ports.call(stub_ports, false)


## Whether following `plan` the car would turn left across an oncoming vehicle it
## has to give way to (and is not the junction's left-turn winner). Judged on the
## oncoming traffic alone, whatever other rule also holds the car.
func _left_cuts_in(car: Node2D, node: int, plan: Dictionary) -> bool:
	if not left_turn_rule: return false
	var kept: Dictionary = car.plan
	car.plan = plan
	var arms := _arms(node)
	var cuts := _turn_side(car, node, arms) < 0 and _left_turn_winner(node) != car and _oncoming_through(car, node, arms)
	car.plan = kept
	return cuts


## Whether arm `i` comes towards a vehicle on arm `own` (heading `heading`): at a
## junction without signs and between side roads, an arm straight ahead that the
## right-hand rule does not order; along the main road, the other main arm.
func _is_ahead(own: int, i: int, heading: Vector2, arms: Dictionary, sign, node := -1) -> bool:
	if not left_turn_rule or i == own: return false
	# At a signalized junction only the arms of the green group count.
	if node >= 0 and world._roads.signal_nodes.has(node) and not _signal_green_arm(node, i): return false
	# Two arms of one green group are a pair coming towards each other, even
	# when the group is skewed (a 120-degree Y pair is nowhere near straight
	# ahead): the paired arm is the oncoming arm, like the other main arm
	# of a bent main road at a signed junction.
	if node >= 0 and world._roads.signal_nodes.has(node):
		var info: Dictionary = world._roads.signal_nodes[node]
		if int(info.arm_group[i]) == int(info.arm_group[own]): return true
	if sign == null: return heading.cross(arms.axes[i]) <= PRIORITY_SIDE and _opposite(heading, arms.axes[i])
	var main: Dictionary = sign.keys
	if main.has(arms.keys[own]): return main.has(arms.keys[i])
	return not main.has(arms.keys[i]) and heading.cross(arms.axes[i]) <= PRIORITY_SIDE and _opposite(heading, arms.axes[i])


## How far along its lane a vehicle was when the substep began: drivers judged
## before and after it moves see the same distance to the junction.
func _start_progress(car: Node2D) -> float:
	# Only on the same lane: a car that turned round at a dead end keeps its edge
	# but now runs the other way.
	return car.step_from if car.step_serial == _substep_serial and car.step_lane == car.edge * 2 + (1 if car.direction > 0 else 0) else car.progress


func _lead_incoming(key: int, length: float) -> Node2D:
	var leader: Node2D = null
	var furthest := -INF
	for other in _incoming(key):
		var progress: float = _start_progress(other)
		if progress > furthest:
			leader = other
			furthest = progress
	if leader == null or length - furthest > maxf(PRIORITY_REACH, _key_trim(key) + 50.0): return null
	if leader.stopped or leader.crossing_retreat or leader.dwell_remaining > 0 or leader.loading_holds > 0: return null
	if leader.wait_seconds >= PRIORITY_PATIENCE and not leader.junction_held: return null
	return leader


## Whether a vehicle coming towards `car` goes straight on or turns right, near
## the junction and able to use its right of way.
func _oncoming_through(car: Node2D, node: int, arms: Dictionary) -> bool:
	var keys: PackedInt32Array = arms.keys
	var own := keys.find(car.edge * 2 + (1 if car.direction > 0 else 0))
	if own < 0: return false
	var heading: Vector2 = -arms.axes[own]
	var sign = _sign_at(node)
	var edges: Array = world._roads.network.edges
	for i in keys.size():
		if not _is_ahead(own, i, heading, arms, sign, node): continue
		var length: float = edges[keys[i] >> 1].length
		var other := _lead_incoming(keys[i], length)
		if other != null and other != car and _turn_side(other, node, arms) >= 0: return true
	return false


# --- Right of way at junctions ------------------------------------------------

## What the junction ahead asks of a vehicle on a road edge: nothing (no junction
## of three or more roads within PRIORITY_REACH), it already holds it, it may take
## it, another vehicle holds it, or it gives way to one from its right. Also keeps
## the vehicle's own right-of-way state, which the other drivers read.
func _junction_hold(car: Node2D, first_in_lane: bool) -> int:
	var hold := _junction_state(car, first_in_lane)
	car.junction_held = hold == HOLD_OWNED or hold == HOLD_GIVE_WAY
	if hold == HOLD_NONE or hold == HOLD_OWN:
		car.priority_since = -1.0
		car.won_since = -1.0
	# A vehicle held at the junction shows the way it will turn (its blinker).
	car.signal_side = 0
	if car.junction_held or car.priority_since >= 0.0:
		var edge: Dictionary = world._roads.network.edges[car.edge]
		var node: int = edge.to if car.direction > 0 else edge.from
		if car.junction_held: car.signal_side = _turn_side(car, node, _arms(node))
		# Someone gives way here: the next snapshot covers this junction. Nobody
		# can win anywhere else, as winning takes giving way first.
		if car.priority_since >= 0.0: _active_nodes[node] = true
	return hold


func _junction_state(car: Node2D, first_in_lane: bool) -> int:
	var network = world._roads.network
	var edge: Dictionary = network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	if edge.length - car.progress > maxf(PRIORITY_REACH, _trim(car.edge, node) + 50.0): return HOLD_NONE
	if network.nodes[node].ports.size() < 3: return HOLD_NONE
	if not world._roads.signal_nodes.is_empty() and world._roads.signal_nodes.has(node):
		return _signal_junction_state(car, first_in_lane, node)
	var sign = _sign_at(node)
	var stopping: bool = sign != null and sign.stop and _stop_pending(car, sign, edge.length - _trim(car.edge, node) - car.progress)
	if _owners.has(node) and _owners[node] == car:
		if not stopping: return HOLD_OWN
		# A STOP laid after the car reserved the junction: it gives the
		# reservation back until it has stood at the line.
		_owners.erase(node)
		car.held_node = -1
	if _owners.has(node):
		# A side road counts its wait while the main road holds the junction as
		# well, or a steady stream would never let it reach SIGN_GIVE_UP.
		if sign != null and first_in_lane and car.priority_since < 0.0 and not sign.keys.has(car.edge * 2 + (1 if car.direction > 0 else 0)): car.priority_since = _sim_time
		# So does a vehicle turning left across oncoming traffic: otherwise, with
		# the oncoming stream taking the junction one after another, whether it
		# ever starts its wait would depend on the order cars move in.
		if first_in_lane and car.priority_since < 0.0 and left_turn_rule and _turn_side(car, node, _arms(node)) < 0 and _right_of_way(car, node) != 0: car.priority_since = _sim_time
		return HOLD_OWNED
	# Only the first vehicle at the line counts its wait; a queue behind it does
	# not collect patience to jump the right of way later.
	if not first_in_lane:
		car.priority_since = -1.0
		car.won_since = -1.0
	var answer := _right_of_way(car, node)
	if answer != 0 and first_in_lane and car.priority_since < 0.0: car.priority_since = _sim_time
	return HOLD_GIVE_WAY if answer == 1 or stopping else HOLD_FREE


## The signs of a junction node, or null when it keeps the right-hand rule.
func _sign_at(node: int):
	var signs: Dictionary = world._roads.sign_nodes
	return null if signs.is_empty() else signs.get(node)


## Whether a vehicle on a STOP road has yet to stand at the line. Counts the
## standing time from the traffic clock, so it does not depend on the step.
func _stop_pending(car: Node2D, sign: Dictionary, remaining: float) -> bool:
	if car.stop_done or sign.keys.has(car.edge * 2 + (1 if car.direction > 0 else 0)): return false
	if remaining > 0.5 or car.speed > 0.01:
		car.stop_since = -1.0
		return true
	if car.stop_since < 0.0: car.stop_since = _sim_time
	elif _sim_time - car.stop_since >= STOP_SECONDS - 0.0001:
		car.stop_done = true
		return false
	return true


## How long the vehicle has been giving way at the junction ahead.
func _given_way(car: Node2D) -> float:
	return _sim_time - car.priority_since if car.priority_since >= 0.0 else 0.0


## Tie-break between vehicles that started giving way in the same step.
func _car_order(car: Node2D) -> int:
	return car.sim_slot if _lead_active else world._cars.find(car)


## Drops the right-of-way state of a vehicle that is not driving up to a junction
## on its own (stopped, boarding, backing off a crossing, moved or turned round).
func _forget_right_of_way(car: Node2D) -> void:
	car.priority_since = -1.0
	car.won_since = -1.0
	car.junction_held = false
	car.signal_side = 0
	car.stop_since = -1.0
	car.stop_done = false
	if not _spacing_stop_since.is_empty():
		_spacing_stop_since.erase(car)
		_has_blocks = not _block_target.is_empty() or not _spacing_stop_since.is_empty()


## 0 when no vehicle comes to the junction from the car's right (or, when it turns
## left, straight towards it and not turning left too), 1 when the car gives way to
## it, 2 when it has waited long enough to go first anyway. Looks only at vehicles
## on the junction's other incoming lanes, near their end. The start times compared
## here do not depend on the order in which cars are processed.
func _right_of_way(car: Node2D, node: int, skip_oncoming := false) -> int:
	var arms := _arms(node)
	var keys: PackedInt32Array = arms.keys
	var own := keys.find(car.edge * 2 + (1 if car.direction > 0 else 0))
	if own < 0: return 0
	var sign = _sign_at(node)
	if sign != null: return _signed_right_of_way(car, node, arms, own, sign, skip_oncoming)
	var heading: Vector2 = -arms.axes[own]
	var edges: Array = world._roads.network.edges
	var waited := _given_way(car)
	var patient: bool = waited >= PRIORITY_PATIENCE
	var longest := true
	var from_right := false
	var oncoming := false
	var turning := 2  # The car's own turn, worked out only once it matters.
	for i in keys.size():
		if i == own: continue
		var on_right: bool = heading.cross(arms.axes[i]) > PRIORITY_SIDE
		var ahead: bool = not skip_oncoming and not on_right and _is_ahead(own, i, heading, arms, null, node)
		if not on_right and not ahead and not patient: continue
		var length: float = edges[keys[i] >> 1].length
		var other := _lead_incoming(keys[i], length)
		if other == null or other == car: continue
		if on_right: from_right = true
		elif ahead and not oncoming:
			if turning == 2: turning = _turn_side(car, node, arms)
			oncoming = _oncoming_yield(turning, other, node, arms)
		if patient and longest and other.priority_since >= 0.0 and (other.priority_since < car.priority_since or (other.priority_since == car.priority_since and _car_order(other) < _car_order(car))): longest = false
	var answer := 0
	if from_right: answer = 2 if waited >= PRIORITY_GIVE_UP or (patient and longest) else 1
	return _with_oncoming(car, node, answer, oncoming, turning, waited)


## Between two vehicles coming towards each other: whether the one turning `turning`
## has to mind `other`. Turning left it gives way to the other going straight on or
## turning right; going straight on or right it lets the junction's left-turn winner
## go first. Two vehicles both turning left never wait for each other.
func _oncoming_yield(turning: int, other: Node2D, node: int, arms: Dictionary) -> bool:
	if turning < 0: return _turn_side(other, node, arms) >= 0
	return other == _left_turn_winner(node)


## Combines the answer from the other rules with oncoming traffic. Turning left,
## the car goes past oncoming vehicles only as the junction's left-turn winner (or
## after PRIORITY_GIVE_UP); going straight on or right, it waits for that winner.
## Both sides read the same winner, so they always agree.
func _with_oncoming(car: Node2D, node: int, answer: int, oncoming: bool, turning: int, waited: float) -> int:
	if not oncoming: return answer
	if turning >= 0: return 1
	if _left_turn_winner(node) == car or waited >= PRIORITY_GIVE_UP: return 2 if answer != 1 else 1
	return 1


## The vehicle turning left that oncoming traffic now lets go first (from the
## junction snapshot).
func _left_turn_winner(node: int) -> Node2D:
	return _winners(node).left


## The side-road vehicle the main road lets go after SIGN_GIVE_UP (from the
## junction snapshot).
func _give_up_winner(node: int, _arms_unused = null, _sign_unused = null) -> Node2D:
	return _winners(node).give_up


## Works out the snapshot of every junction judged in the previous substep, before
## any car moves in this one.
func _take_snapshot() -> void:
	_snapshot = _snapshot_store
	_snapshot.clear()
	_ready_memo.clear()
	var nodes := _active_nodes
	_active_nodes = _active_spare
	_active_spare = nodes
	_active_nodes.clear()
	var count: int = world._roads.network.nodes.size()
	for node in nodes:
		if node < count and world._roads.network.nodes[node].ports.size() >= 3:
			var entry := _junction_winners(node, true)
			if entry.give_up == null and entry.left == null: _snapshot.erase(node)
	for node in _last_give_up.keys():
		if not nodes.has(node): _lose_protection(node, null)


## The winners of a junction: the snapshot during a step; outside a step (tools,
## tests) the same answer worked out now.
func _winners(node: int) -> Dictionary:
	if _snapshot != null: return _snapshot.get(node, _NO_WINNERS)
	_snapshot = {}
	var result := _junction_winners(node, false)
	_snapshot = null
	return result


## The side-road winner of `node` is now `winner` (or nobody): a previous winner
## that is not any more loses its protection, so it starts afresh when it is ready
## again.
func _lose_protection(node: int, winner) -> void:
	var previous = _last_give_up.get(node)
	if previous != null and previous != winner and is_instance_valid(previous): previous.won_since = -1.0
	if winner == null: _last_give_up.erase(node)
	else: _last_give_up[node] = winner


## Whether a waiting vehicle could drive off now as far as the junction is
## concerned: standing at its line, not stopped or boarding, its STOP done, no
## closed crossing on the approach or on the turn it has planned.
func _ready_at_line(car: Node2D, node: int, key: int, sign) -> bool:
	if is_same(_snapshot, _snapshot_store):
		var known = _ready_memo.get(car)
		if known != null: return known
		var ready := _ready_now(car, node, key, sign)
		_ready_memo[car] = ready
		return ready
	return _ready_now(car, node, key, sign)


func _ready_now(car: Node2D, node: int, key: int, sign) -> bool:
	var edge_id: int = key >> 1
	var length: float = world._roads.network.edges[edge_id].length
	if car.progress < length - _trim(edge_id, node) - 1.0: return false
	if car.stopped or car.crossing_retreat or car.dwell_remaining > 0 or car.loading_holds > 0: return false
	if sign != null and sign.stop and not sign.keys.has(key) and not car.stop_done: return false
	var limit := _crossing_limit(car, maxf(0.0, length - car.progress) + 1.0)
	if limit >= 0.0 and limit <= 8.0: return false
	return car.plan.get("node", -1) == node and not _turn_blocked(car)


## Whether the side-road winner could start its turn now: the junction free for
## it and the same checks the turn itself makes (no closed crossing, no overtaking
## car in its new lane, its path clear of other vehicles).
func _winner_chance(car: Node2D, node: int) -> bool:
	if _owners.has(node) and _owners[node] != car: return false
	return not _turn_blocked(car) and not _entry_reserved(car.plan) and _maneuver_clear(car, car.plan)


## The side-road winner and the left-turn winner of a junction. Side-road winner:
## of the vehicles that have given way SIGN_GIVE_UP and stand ready, the one
## waiting longest; its protection (won_since) starts at its first real chance (see
## _winner_chance) and starts afresh when it loses that chance or stops winning.
## Left-turn winner: of the vehicles turning left that have given way
## PRIORITY_PATIENCE, stand ready and have no other reason to wait than oncoming
## traffic, the one waiting longest. Ties go to the first in order.
func _junction_winners(node: int, in_step: bool) -> Dictionary:
	var entry := {"give_up": null, "left": null}
	# Stored first: judging a left turner below reads the side-road winner.
	_snapshot[node] = entry
	var arms := _arms(node)
	var keys: PackedInt32Array = arms.keys
	var sign = _sign_at(node)
	if sign != null:
		var best: Node2D = null
		for i in keys.size():
			if sign.keys.has(keys[i]): continue
			for other in _incoming(keys[i]):
				if other.priority_since < 0.0 or _sim_time - other.priority_since < SIGN_GIVE_UP: continue
				if best != null and not (other.priority_since < best.priority_since or (other.priority_since == best.priority_since and _car_order(other) < _car_order(best))): continue
				if _ready_at_line(other, node, keys[i], sign): best = other
		entry.give_up = best
		if in_step:
			_lose_protection(node, best)
			if best != null:
				# A real chance: the junction free for it and its turn clear now, as
				# the turn itself requires. Without one the protection starts afresh.
				if _winner_chance(best, node):
					if best.won_since < 0.0: best.won_since = _sim_time
				else: best.won_since = -1.0
	var signalized: bool = world._roads.signal_nodes.has(node)
	if left_turn_rule:
		var best: Node2D = null
		for i in keys.size():
			# At a signalized junction only the green group's arms compete.
			if signalized and not _signal_green_arm(node, i): continue
			for other in _incoming(keys[i]):
				if other.priority_since < 0.0 or _sim_time - other.priority_since < PRIORITY_PATIENCE: continue
				if best != null and not (other.priority_since < best.priority_since or (other.priority_since == best.priority_since and _car_order(other) < _car_order(best))): continue
				if _turn_side(other, node, arms) >= 0: continue
				# With nothing coming towards it the winner would change nothing.
				if not _oncoming_through(other, node, arms): continue
				if not _ready_at_line(other, node, keys[i], sign): continue
				# Waiting for something besides oncoming traffic (a car on its right,
				# the main road, an older driver): the oncoming road does not stop for it.
				var row := _signal_right_of_way(other, node) if signalized else _right_of_way(other, node, true)
				if row == 1: continue
				best = other
		entry.left = best
	return entry


## Whether an arm lies straight ahead of a vehicle heading this way: neither of the
## two has the other on its right, so the right-hand rule does not order them.
func _opposite(heading: Vector2, axis: Vector2) -> bool:
	return left_turn_rule and heading.dot(axis) > 0.0 and absf(heading.cross(axis)) <= PRIORITY_SIDE


## Which way a vehicle leaves the junction ahead: -1 left, 0 straight on, 1 right,
## measured between the arm it arrives on and the arm it leaves by. Uses the turn
## planned at this junction; before the vehicle plans it, the exit the same draw in
## _plan will pick.
func _turn_side(car: Node2D, node: int, arms: Dictionary) -> int:
	var own: int = arms.keys.find(car.edge * 2 + (1 if car.direction > 0 else 0))
	var exit := _exit_arm(car, node)
	if own < 0 or exit < 0: return 0
	var heading: Vector2 = -arms.axes[own]
	var out: Vector2 = arms.axes[exit]
	var angle := atan2(heading.cross(out), heading.dot(out))
	return 1 if angle > TURN_STRAIGHT else (-1 if angle < -TURN_STRAIGHT else 0)


## Port (and arm) index of the junction exit the vehicle takes, or -1.
func _exit_arm(car: Node2D, node: int) -> int:
	var network = world._roads.network
	var ports: Array = network.nodes[node].ports
	# A plan made for this junction names its exit; any other plan is stale.
	if car.plan.get("node", -1) == node:
		for i in ports.size():
			if ports[i].edge * 2 + (1 if ports[i].direction < 0 else 0) == car.plan.exit: return i
		return -1
	var exits := _exit_ports(car, node)
	if exits.is_empty(): return -1
	_exit_draw.seed = car.choice
	return ports.find(exits[_exit_draw.randi_range(0, exits.size() - 1)])


## The same answer at a junction with signs. On the main road nobody gives way,
## except to a vehicle that has waited SIGN_GIVE_UP on a minor road and, turning
## left, to the oncoming main road. On a minor road a vehicle gives way to everything
## coming along the main road and, among the minor roads, to the right and turning
## left to the one opposite, as without signs.
func _signed_right_of_way(car: Node2D, node: int, arms: Dictionary, own: int, sign: Dictionary, skip_oncoming := false) -> int:
	var keys: PackedInt32Array = arms.keys
	var edges: Array = world._roads.network.edges
	var main: Dictionary = sign.keys
	var waited := _given_way(car)
	var heading: Vector2 = -arms.axes[own]
	var patient: bool = waited >= PRIORITY_PATIENCE
	var longest := true
	var turning := 2  # The car's own turn, worked out only once it matters.
	if main.has(keys[own]):
		# The main road waits for the side-road winner for PRIORITY_GIVE_UP from the
		# moment it first could go (won_since), whatever the main car waited before.
		# After that the ordinary main-road rules apply again.
		var winner := _give_up_winner(node)
		if winner != null:
			var since: float = winner.won_since if winner.won_since >= 0.0 else _sim_time
			if _sim_time - since < PRIORITY_GIVE_UP: return 1
		# Along the main road only turning left counts, between the vehicles of
		# its two arms (the other main arm is the oncoming one, also when bent).
		if skip_oncoming or not left_turn_rule: return 0
		var oncoming := false
		for i in keys.size():
			if i == own or not main.has(keys[i]): continue
			var length: float = edges[keys[i] >> 1].length
			var other := _lead_incoming(keys[i], length)
			if other == null or other == car: continue
			if turning == 2: turning = _turn_side(car, node, arms)
			if _oncoming_yield(turning, other, node, arms):
				oncoming = true
				break
		return _with_oncoming(car, node, 0, oncoming, turning, waited)
	var from_main := false
	var own_exit := -2
	var oncoming := false
	var from_right := false
	for i in keys.size():
		if i == own: continue
		var on_main: bool = main.has(keys[i])
		var on_right: bool = not on_main and heading.cross(arms.axes[i]) > PRIORITY_SIDE
		var ahead: bool = not skip_oncoming and not on_main and not on_right and _is_ahead(own, i, heading, arms, sign)
		if not on_main and not on_right and not ahead and not patient: continue
		var length: float = edges[keys[i] >> 1].length
		var other := _lead_incoming(keys[i], length)
		if other == null or other == car: continue
		if on_main:
			var other_exit := _exit_arm(other, node)
			if other_exit < 0 or other_exit in sign.main:
				from_main = true
			else:
				if own_exit == -2: own_exit = _exit_arm(car, node)
				if _paths_conflict(own, own_exit, i, other_exit, arms): from_main = true
		elif on_right: from_right = true
		elif ahead and not oncoming:
			if turning == 2: turning = _turn_side(car, node, arms)
			oncoming = _oncoming_yield(turning, other, node, arms)
		if patient and longest and not on_main and other.priority_since >= 0.0 and (other.priority_since < car.priority_since or (other.priority_since == car.priority_since and _car_order(other) < _car_order(car))): longest = false
	if from_main: return 2 if waited >= SIGN_GIVE_UP and _give_up_winner(node) == car else 1
	var answer := 0
	if from_right: answer = 2 if waited >= PRIORITY_GIVE_UP or (patient and longest) else 1
	return _with_oncoming(car, node, answer, oncoming, turning, waited)


## Gives up the reservation of a junction whose signs changed, unless the car
## already drives through it; the new signs then apply to it.
func release_junction(node: int) -> void:
	_lose_protection(node, null)
	var owner = _owners.get(node)
	if owner == null: return
	if is_instance_valid(owner) and not owner.turn.is_empty(): return
	_owners.erase(node)
	if is_instance_valid(owner): owner.held_node = -1


# --- Automatic traffic lights -------------------------------------------------
# One deterministic controller per signalized junction, advanced inside step()
# with the same dt as the cars, so pause freezes the signals with the traffic.
# Everything here is skipped while no junction carries signals.

## The resolved signalized junctions of the current network, or {}.
func _signal_map() -> Dictionary:
	if world == null or world.get("_roads") == null: return {}
	return world._roads.signal_nodes


## Redraws the 2D signal overlay after a revision bump; the road ribbons
## themselves never redraw for a colour change.
func _refresh_signal_visuals() -> void:
	if world != null and world.get("_roads") != null: world._roads.refresh_signal_visuals()


## Reconciles the live controllers with the resolved junctions. A previous
## controller is matched by position (within TrafficLights.MATCH, nearest
## first) and its phase mapped onto the new groups by arm direction: an
## intact or shrunk active group keeps its state and timers, a group that
## gained an arm (or vanished) goes through all-red first. New junctions
## start calmly on green, gone ones are dropped. With commit false (a road
## preview stroke) nothing is touched: cancelling the preview then
## restores the exact live controller state. Publishes the aspects and
## bumps the revision when anything actually changed. Also drops the
## junction trim cache, whose values depend on the signal set.
func sync_signals(commit := true) -> void:
	if not commit: return
	_signal_serial += 1
	var nodes := _signal_map()
	var state_model = world.get("world_state") if world != null else null
	if nodes.is_empty() and _signal_states.is_empty():
		_ped_demand.clear()
		if state_model != null and not state_model.traffic_light_aspects.is_empty():
			state_model.traffic_light_aspects.clear()
			state_model.traffic_light_revision += 1
			_refresh_signal_visuals()
		return
	_trim_cache.clear()
	_trim_cache_unraised.clear()
	var changed := false
	for node in _ped_demand.keys():
		if not nodes.has(node): _ped_demand.erase(node)
	var previous: Array = []
	for old_node in _signal_states.keys(): previous.append({"node": old_node, "st": _signal_states[old_node]})
	var used: Dictionary = {}
	var fresh_states: Dictionary = {}
	for node in nodes.keys():
		var info: Dictionary = nodes[node]
		var match_st: Dictionary = {}
		var match_node = null
		var best := TrafficLights.MATCH
		for entry in previous:
			if used.has(entry.node): continue
			var pst: Dictionary = entry.st
			var at: Vector2 = pst.get("key", info.position)
			var distance: float = at.distance_to(info.position)
			if distance <= best:
				best = distance
				match_st = pst
				match_node = entry.node
		var st: Dictionary
		if match_st.is_empty():
			st = _new_signal_state(info)
			changed = true
		else:
			used[match_node] = true
			var before: Dictionary = match_st.duplicate(true)
			st = _remap_signal_state(match_st, info)
			if match_node != node or st != before: changed = true
		fresh_states[node] = st
	for entry in previous:
		if not used.has(entry.node):
			_ped_demand.erase(entry.node)
			changed = true
	_signal_states = fresh_states
	for node in nodes.keys():
		if _publish_signal(node): changed = true
	if state_model != null:
		for node in state_model.traffic_light_aspects.keys():
			if not nodes.has(node):
				state_model.traffic_light_aspects.erase(node)
				changed = true
	if changed and state_model != null:
		state_model.traffic_light_revision += 1
		_refresh_signal_visuals()


## The live controllers as they are now, for a road stroke that may be cancelled.
func capture_signal_states() -> Dictionary:
	for st in _signal_states.values(): st.erase("edit_remapped")
	return _signal_states.duplicate(true)


## Gives back the controllers a cancelled road stroke dropped, reset or
## remapped onto changed arms (which may lose a pending next phase), after
## the roads and traffic light records are restored. They are matched by
## junction position. A controller that ran undisturbed through the stroke
## keeps its live phase: rewinding it would turn the lights under moving cars.
func restore_signal_states(snapshot: Dictionary) -> void:
	var nodes := _signal_map()
	var running: Dictionary = {}
	for st in _signal_states.values():
		if not st.get("edit_remapped", false): running[st.get("id", -1)] = true
	var changed := false
	for saved in snapshot.values():
		if running.has(saved.get("id", -1)): continue
		var best := TrafficLights.MATCH
		var found := -1
		for node in nodes:
			var distance: float = nodes[node].position.distance_to(saved.key)
			if distance <= best:
				best = distance
				found = node
		if found < 0: continue
		_signal_states[found] = _remap_signal_state(saved.duplicate(true), nodes[found])
		if _publish_signal(found): changed = true
	if not changed: return
	world.world_state.traffic_light_revision += 1
	_refresh_signal_visuals()


## A fresh controller for one junction: calmly green on its first phase.
func _new_signal_state(info: Dictionary) -> Dictionary:
	_signal_ids += 1
	var st := {"id": _signal_ids, "phase": 0, "next_phase": 0, "state": TrafficLights.STATE_GREEN, "elapsed": 0.0, "conflict_wait": 0.0, "key": info.position, "group_count": info.groups.size()}
	_refresh_active_axes(info, st)
	return st


## Outward arm axes per phase group of a resolved junction.
func _group_axes(info: Dictionary) -> Array:
	var result: Array = []
	var axes: PackedVector2Array = info.get("axes", PackedVector2Array())
	for group in info.get("groups", []):
		var owned := PackedVector2Array()
		for arm in group:
			if int(arm) >= 0 and int(arm) < axes.size(): owned.append(axes[int(arm)])
		result.append(owned)
	return result


## Stores the current group's outward axes (and every group's) in `st`, so
## a later rebuild can map the live phase onto the new groups by direction.
func _refresh_active_axes(info: Dictionary, st: Dictionary) -> void:
	var grouped := _group_axes(info)
	st.group_axes = grouped
	var phase := int(st.get("phase", 0))
	st.active_axes = grouped[phase] if phase >= 0 and phase < grouped.size() else PackedVector2Array()
	st.key = info.position
	st.group_count = info.get("groups", []).size()


## Pairs the arms of two group lists one to one by outward direction: as many
## pairs (dot at least 0.85) as possible, then the closest overall, ties by
## list order. A fan turned as a whole thus keeps every arm's identity even
## where an old arm ends up nearer to its neighbour's new direction.
## Returns counts[old group][new group] of paired arms.
func _match_group_arms(old_groups: Array, new_groups: Array) -> Array:
	var counts: Array = []
	var old_arms: Array = []
	var new_arms: Array = []
	for o in old_groups.size():
		var row := PackedInt32Array()
		row.resize(new_groups.size())
		counts.append(row)
		for axis in old_groups[o]: old_arms.append({"group": o, "axis": axis})
	for g in new_groups.size():
		for axis in new_groups[g]: new_arms.append({"group": g, "axis": axis})
	var best := {"count": -1, "score": 0.0, "picks": []}
	_search_arm_pairs(old_arms, new_arms, [], 0, 0.0, best)
	for o in best.picks.size():
		if best.picks[o] >= 0: counts[old_arms[o].group][new_arms[best.picks[o]].group] += 1
	return counts


## Tries every pairing of the old arms from picks.size() on (a junction with
## lights has at most four) and keeps the first best one in `best`; a pick is
## an index into `new_arms`, -1 leaves the old arm unpaired.
func _search_arm_pairs(old_arms: Array, new_arms: Array, picks: Array, count: int, score: float, best: Dictionary) -> void:
	if picks.size() == old_arms.size():
		if count > best.count or (count == best.count and score > best.score + 0.000001):
			best.count = count
			best.score = score
			best.picks = picks
		return
	for n in new_arms.size():
		var dot: float = old_arms[picks.size()].axis.dot(new_arms[n].axis)
		if dot >= 0.85 and n not in picks: _search_arm_pairs(old_arms, new_arms, picks + [n], count + 1, score + dot, best)
	_search_arm_pairs(old_arms, new_arms, picks + [-1], count, score, best)


## Maps a previous controller onto a rebuilt junction at (nearly) its
## position. An unchanged or shrunk active group keeps phase, state and
## timers; a group that gained an arm goes through all-red first, with the
## mapped group prepared next, so green never jumps onto changed arms.
## Any change of the groups' arms marks the controller "edit_remapped" until
## the next capture_signal_states, so a cancelled stroke can restore it.
func _remap_signal_state(st: Dictionary, info: Dictionary) -> Dictionary:
	var grouped := _group_axes(info)
	var old_groups: Array = st.get("group_axes", [])
	var old_phase := int(st.get("phase", 0))
	var old_next := int(st.get("next_phase", old_phase))
	var counts := _match_group_arms(old_groups, grouped)
	var exact_phase := -1
	var exact_next := -1
	var subset_phase := -1
	var best_phase := -1
	var best_score := -1
	var same := 0
	for g in grouped.size():
		var size: int = grouped[g].size()
		for o in old_groups.size():
			if size == 0 or counts[o][g] != size or old_groups[o].size() != size: continue
			same += 1
			if o == old_phase: exact_phase = g
			if o == old_next: exact_next = g
		# The phase field is authoritative (active_axes is its cached copy).
		var score: int = counts[old_phase][g] if old_phase >= 0 and old_phase < old_groups.size() else 0
		if size > 0 and score == size: subset_phase = g
		if score > best_score:
			best_score = score
			best_phase = g
	if same != grouped.size() or same != old_groups.size(): st["edit_remapped"] = true
	if exact_phase >= 0:
		st.phase = exact_phase
		st.next_phase = exact_next if exact_next >= 0 else exact_phase
	elif subset_phase >= 0:
		st.phase = subset_phase
		st.next_phase = exact_next if exact_next >= 0 else subset_phase
	else:
		var mapped_next: int = exact_next if exact_next >= 0 else maxi(0, best_phase)
		_signal_ids += 1
		st.id = _signal_ids
		st.phase = mapped_next
		st.next_phase = mapped_next
		st.state = TrafficLights.STATE_ALL_RED
		st.elapsed = 0.0
		st.conflict_wait = 0.0
	_refresh_active_axes(info, st)
	return st


## The aspects one junction shows for a controller state: the green (or
## yellow) group is `phase`, during red+yellow the next group prepares.
func _signal_aspects_calc(info: Dictionary, st: Dictionary) -> PackedInt32Array:
	var result := PackedInt32Array()
	result.resize(info.arm_group.size())
	var phase := int(st.get("phase", 0))
	var next_phase := int(st.get("next_phase", phase))
	var state := int(st.get("state", TrafficLights.STATE_GREEN))
	for arm in result.size():
		var group: int = info.arm_group[arm]
		var aspect := TrafficLights.ASPECT_RED
		match state:
			TrafficLights.STATE_GREEN:
				aspect = TrafficLights.ASPECT_GREEN if group == phase else TrafficLights.ASPECT_RED
			TrafficLights.STATE_YELLOW:
				aspect = TrafficLights.ASPECT_YELLOW if group == phase else TrafficLights.ASPECT_RED
			TrafficLights.STATE_RED_YELLOW:
				aspect = TrafficLights.ASPECT_RED_YELLOW if group == next_phase else TrafficLights.ASPECT_RED
		result[arm] = aspect
	return result


## The aspect of one arm of the group `group` for a controller state: what _signal_aspects_calc
## puts at that arm, without making the array of all of them.
func _arm_aspect(group: int, st: Dictionary) -> int:
	var phase := int(st.get("phase", 0))
	match int(st.get("state", TrafficLights.STATE_GREEN)):
		TrafficLights.STATE_GREEN:
			return TrafficLights.ASPECT_GREEN if group == phase else TrafficLights.ASPECT_RED
		TrafficLights.STATE_YELLOW:
			return TrafficLights.ASPECT_YELLOW if group == phase else TrafficLights.ASPECT_RED
		TrafficLights.STATE_RED_YELLOW:
			return TrafficLights.ASPECT_RED_YELLOW if group == int(st.get("next_phase", phase)) else TrafficLights.ASPECT_RED
	return TrafficLights.ASPECT_RED


## The pedestrian greens of one junction: a linked zebra is green only
## while the junction runs a conflicting vehicle phase in STATE_GREEN;
## during its own group's phase and during every transition (yellow,
## all-red, red+yellow) it is red, which leaves a full clearance window
## before the conflicting vehicles of its arm may go.
func _ped_green_map(node: int, st: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if world == null or world.get("_roads") == null: return result
	if not world._roads.ped_signal_by_node.has(node): return result
	var green_state := int(st.get("state", TrafficLights.STATE_GREEN)) == TrafficLights.STATE_GREEN
	var phase := int(st.get("phase", 0))
	for link in world._roads.ped_signal_by_node[node]:
		result[int(link.get("crossing_index", -1))] = green_state and phase != int(link.get("group", -1))
	return result


## Publishes one junction's aspects into the world state. Returns whether
## the vehicle aspects or the pedestrian greens actually changed (the
## revision is bumped by the caller, once a step).
func _publish_signal(node: int) -> bool:
	if world == null or world.get("world_state") == null: return false
	var state_model = world.world_state
	var nodes := _signal_map()
	if not nodes.has(node):
		if state_model.traffic_light_aspects.has(node):
			state_model.traffic_light_aspects.erase(node)
			return true
		return false
	var st: Dictionary = _signal_states.get(node, {})
	var current := {"state": int(st.get("state", TrafficLights.STATE_GREEN)), "phase": int(st.get("phase", 0)), "aspects": _signal_aspects_calc(nodes[node], st), "ped_green": _ped_green_map(node, st)}
	var known = state_model.traffic_light_aspects.get(node)
	if known != null and known.state == current.state and known.phase == current.phase and known.aspects == current.aspects and known.get("ped_green", {}) == current.ped_green: return false
	state_model.traffic_light_aspects[node] = current
	return true


## Whether the zebra `crossing_index` may be crossed on its pedestrian
## signal right now. A crossing not linked to any signalized junction (or
## a world without roads/traffic yet) is never held back.
func pedestrian_signal_green(crossing_index: int) -> bool:
	if world == null or world.get("_roads") == null: return true
	var by_crossing: Dictionary = world._roads.ped_signal_by_crossing
	if not by_crossing.has(crossing_index): return true
	var node := int(by_crossing[crossing_index].get("node", -1))
	if node >= 0 and world.get("world_state") != null:
		var published = world.world_state.traffic_light_aspects.get(node)
		if published is Dictionary and published.has("ped_green"):
			return bool(published.ped_green.get(crossing_index, false))
	var st: Dictionary = _signal_states.get(node, {})
	return bool(_ped_green_map(node, st).get(crossing_index, false))


## Whether a vehicle is already committed to roll over zebra `crossing`, so
## a pedestrian at the curb must wait even on pedestrian green: it is
## turning out onto the crossing's road with the zebra within reach of its
## turn end, or it drives on that road and either has passed the zebra's
## stop line without its tail clearing the zebra, or is rolling up to the
## line with no red signal to hold it there. Both reaches are the same, so
## the answer never lapses when a turn ends. A vehicle waiting at the line
## is not committed.
func crossing_vehicle_committed(crossing: Dictionary) -> bool:
	if world == null or crossing.is_empty() or not crossing.has("road") or not crossing.has("offset"): return false
	var stop_half := float(crossing.get("stop_half", crossing.get("half", 10.0)))
	for car in world._cars:
		if not is_instance_valid(car): continue
		var touch: float = car.body_half_length() + stop_half
		if not car.turn.is_empty():
			if int(car.turn.get("road", -1)) != int(crossing.road): continue
			if absf(_crossing_ahead(crossing, float(car.turn.offset), int(car.turn.direction))) <= touch + 16.0: return true
			continue
		if car.edge < 0 or car.road != int(crossing.road): continue
		var ahead := _crossing_ahead(crossing, car.offset, car.direction)
		if ahead < -(touch + 4.0) or ahead > touch + 16.0: continue
		# The stop line of _pedestrian_limit: past it the vehicle never stops.
		if ahead - touch - 2.0 < -0.01: return true
		if car.speed > 1.0 and _ped_signal_limit(car, false) < 0.0: return true
	return false


## Signed distance along the road from `offset` to the middle of a zebra in
## travel `direction`, the shorter way round on a closed road.
func _crossing_ahead(crossing: Dictionary, offset: float, direction: int) -> float:
	var along := float(crossing.offset) - offset
	if crossing.get("closed", false): along = wrapf(along, -float(crossing.length) * 0.5, float(crossing.length) * 0.5)
	return along * float(direction)


## Registers that a figure waits at `node` for a phase other than the
## vehicles' `blocked_group` (the group of its zebra's arm): while that
## group runs the junction, every conflicting group counts as demanded,
## so even a continuous car stream on the blocked arm cannot starve the
## pedestrian past MAX_GREEN. Demand lives PED_DEMAND_HOLD seconds and a
## waiting figure refreshes it every 0.15 s.
func request_pedestrian_signal(node: int, blocked_group: int) -> void:
	if not _ped_demand.has(node): _ped_demand[node] = {}
	_ped_demand[node][blocked_group] = _sim_time


## Drops the demand of `node` older than PED_DEMAND_HOLD at _sim_time.
func _prune_ped_demand(node: int) -> void:
	if not _ped_demand.has(node): return
	var demand: Dictionary = _ped_demand[node]
	for group in demand.keys():
		if _sim_time - float(demand[group]) > TrafficLights.PED_DEMAND_HOLD: demand.erase(group)
	if demand.is_empty(): _ped_demand.erase(node)


## Distance ahead to the stop line before a linked zebra of the junction
## the car approaches, or -1 when the car may drive on: the zebra must lie
## on the car's edge between the car and that junction, the lane's vehicle
## aspect must not be green (a committing yellow still goes), and the car
## must not have passed the zebra's stop line yet. A car already on a
## railway crossing ignores a line that would strand it on the rails; an
## occupied zebra still stops it (_pedestrian_limit).
func _ped_signal_limit(car: Node2D, first_in_lane: bool) -> float:
	if world == null or world.get("_roads") == null or not car.turn.is_empty(): return -1.0
	var network = world._roads.network
	if car.edge < 0 or car.edge >= network.edges.size(): return -1.0
	var edge: Dictionary = network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	if not world._roads.signal_nodes.has(node): return -1.0
	var links: Array = world._roads.ped_signal_by_node.get(node, [])
	if links.is_empty(): return -1.0
	if opt_crossing_queries:
		# Only a link on the car's own edge can stop it; asking the aspect first is a no-op.
		var on_edge := false
		for link in links:
			if int(link.get("edge", -1)) == car.edge:
				on_edge = true
				break
		if not on_edge: return -1.0
	var info: Dictionary = world._roads.signal_nodes[node]
	var arm: int = info.lane_to_arm.get(car.edge * 2 + (1 if car.direction > 0 else 0), -1)
	var aspect := signal_aspect(node, arm)
	if aspect == TrafficLights.ASPECT_GREEN: return -1.0
	if aspect == TrafficLights.ASPECT_YELLOW and _signal_yellow_commit(car, node, first_in_lane): return -1.0
	var junction_offset := float(edge.end) if car.direction > 0 else float(edge.start)
	var nearest := INF
	for link in links:
		if int(link.get("edge", -1)) != car.edge: continue
		var crossing: Dictionary = link.get("crossing", {})
		if crossing.is_empty() or not crossing.has("offset"): continue
		var stop_half := float(crossing.get("stop_half", crossing.get("half", 0.0)))
		var stop_offset: float = float(crossing.offset) - float(car.direction) * (stop_half + car.body_half_length() + 2.0)
		var ahead: float = (stop_offset - float(car.offset)) * float(car.direction)
		var to_junction: float = (junction_offset - float(car.offset)) * float(car.direction)
		if ahead < -0.01 or ahead > to_junction or _stop_strands(car, stop_offset): continue
		nearest = minf(nearest, ahead)
	return nearest if is_finite(nearest) else -1.0


## Advances every junction controller by one substep. Demand comes from the
## leader index buckets only; a group with no eligible vehicle near the
## junction never takes the green away, and round-robin selection bounds
## every wait. Nothing changes while the traffic is paused (step returns).
func _step_signals(dt: float) -> void:
	var nodes := _signal_map()
	if nodes.is_empty(): return
	var changed := false
	var ids: Array = nodes.keys()
	ids.sort()
	for node in ids:
		var info: Dictionary = nodes[node]
		var st: Dictionary = _signal_states.get(node, {})
		if st.is_empty():
			st = _new_signal_state(info)
			_signal_states[node] = st
		var group_count: int = info.groups.size()
		if group_count <= 0: continue
		var phase := int(st.get("phase", 0))
		if phase < 0 or phase >= group_count:
			phase = 0
			st.phase = 0
		var demand := _signal_demand(info)
		# A waiting pedestrian whose zebra is red under the running phase
		# demands every conflicting group: the phase must switch away even
		# when no vehicle on the conflicting arms asks for it, within
		# MAX_GREEN (anti-starvation against a continuous car stream).
		_prune_ped_demand(node)
		if _ped_demand.has(node) and _ped_demand[node].has(phase):
			for g in group_count:
				if g != phase: demand[g] = true
		var conflict := false
		for g in group_count:
			if g != phase and demand[g]:
				conflict = true
				break
		var conflict_wait := float(st.get("conflict_wait", 0.0)) + dt if conflict else 0.0
		st.conflict_wait = conflict_wait
		var elapsed := float(st.get("elapsed", 0.0))
		match int(st.get("state", TrafficLights.STATE_GREEN)):
			TrafficLights.STATE_GREEN:
				elapsed = minf(elapsed + dt, TrafficLights.MAX_GREEN)
				st.elapsed = elapsed
				if conflict and elapsed >= TrafficLights.MIN_GREEN and (elapsed >= TrafficLights.MAX_GREEN or (not demand[phase] and conflict_wait >= TrafficLights.GAP_SWITCH) or conflict_wait >= TrafficLights.MAX_GREEN):
					st.next_phase = _signal_next_phase(phase, demand)
					st.state = TrafficLights.STATE_YELLOW
					st.elapsed = 0.0
			TrafficLights.STATE_YELLOW:
				elapsed += dt
				st.elapsed = elapsed
				if elapsed >= TrafficLights.YELLOW_TIME:
					st.state = TrafficLights.STATE_ALL_RED
					st.elapsed = 0.0
			TrafficLights.STATE_ALL_RED:
				elapsed += dt
				st.elapsed = elapsed
				# All-red also waits (capped) while a pedestrian is still
				# physically on the roadway of a zebra of the next phase, and
				# while a vehicle is still turning through (capped by
				# ALL_RED_MAX, so a stopped mid-turn vehicle can never freeze
				# the controller; it still blocks every path physically).
				var ped_clear := elapsed >= TrafficLights.ALL_RED_MAX_PED or _signal_ped_clear(node, int(st.get("next_phase", phase)))
				var vehicle_clear := elapsed >= TrafficLights.ALL_RED_MAX or _signal_junction_clear(node)
				if elapsed >= TrafficLights.ALL_RED_MIN and vehicle_clear and ped_clear:
					st.state = TrafficLights.STATE_RED_YELLOW
					st.elapsed = 0.0
			TrafficLights.STATE_RED_YELLOW:
				elapsed += dt
				st.elapsed = elapsed
				if elapsed >= TrafficLights.RED_YELLOW_TIME:
					st.phase = int(st.get("next_phase", phase))
					_refresh_active_axes(info, st)
					st.state = TrafficLights.STATE_GREEN
					st.elapsed = 0.0
					st.conflict_wait = 0.0
			_:
				st.state = TrafficLights.STATE_GREEN
				st.elapsed = 0.0
		if _publish_signal(node): changed = true
	if changed and world != null and world.get("world_state") != null:
		world.world_state.traffic_light_revision += 1
		_refresh_signal_visuals()


## Per group: an eligible vehicle waits near the junction on one of its arms.
func _signal_demand(info: Dictionary) -> Array:
	var demand: Array = []
	demand.resize(info.groups.size())
	for g in demand.size(): demand[g] = false
	var keys: PackedInt32Array = info.keys
	for arm in keys.size():
		var group: int = info.arm_group[arm]
		if demand[group]: continue
		if _lane_demand(keys[arm]): demand[group] = true
	return demand


## Whether a lane calls for green: its frontmost vehicle is not stopped,
## backing off a crossing or dwelling at a bus stop, and stands within reach
## of the junction end. A held-back queue behind an ineligible leader never
## calls falsely. A vehicle before a railway crossing block that this
## junction's red keeps closed calls only through _block_entry_demand,
## however near the junction it stands.
func _lane_demand(key: int) -> bool:
	var front: Node2D = null
	var furthest := -INF
	for car in _incoming(key):
		if car.progress > furthest:
			furthest = car.progress
			front = car
	if front == null: return _block_entry_demand(key)
	# A vehicle already on a railway crossing always calls for green, even
	# manually stopped: it must clear the rails, never wait on them.
	for car in _incoming(key):
		if on_crossing(car): return true
	if not (front.stopped or front.crossing_retreat or front.dwell_remaining > 0 or front.loading_holds > 0):
		var length: float = world._roads.network.edges[key >> 1].length
		if length - furthest <= _lane_reach(key) and not _before_red_block(key, front): return true
	return _block_entry_demand(key)


## Whether `car` on lane `key` stands before a railway crossing block that
## the red of this lane's junction keeps closed to it.
func _before_red_block(key: int, car: Node2D) -> bool:
	var direction := 1 if key & 1 else -1
	for block in _blocks_by_road.get(car.road, _EMPTY):
		var entry: float = block.start if direction > 0 else block.end
		if (entry - block_offset(car.offset, block)) * direction < -0.01: continue
		var info := _signal_exit_info(block, direction)
		if info.is_empty() or int(info.edge) != key >> 1: continue
		if _signal_traps(block, direction, car.body_half_length(), info): return true
	return false


## Whether a vehicle calls for the green of lane `key` from before the rails,
## whatever stands beyond the block's exit: a railway crossing block that this
## junction's red keeps closed may begin before the previous (unsignalized)
## junction, so the vehicle held at the block's entry stands on an earlier edge of the road (or on this one,
## behind a stopped leader). An ineligible vehicle before the entry holds back
## those behind it, and an occupied block exit keeps it closed even on green.
func _block_entry_demand(key: int) -> bool:
	if _blocks_by_road.is_empty() or world == null or world.get("_roads") == null: return false
	var edge: Dictionary = world._roads.network.edges[key >> 1]
	var direction := 1 if key & 1 else -1
	for block in _blocks_by_road.get(edge.road, _EMPTY):
		var info := _signal_exit_info(block, direction)
		if info.is_empty() or int(info.edge) != key >> 1: continue
		var entry: float = block.start if direction > 0 else block.end
		var front: Node2D = null
		var nearest := INF
		for feeder in info.feeders:
			for car in _incoming(feeder):
				# Negative once the vehicle has passed the entry.
				var ahead: float = (entry - block_offset(car.offset, block)) * direction
				if ahead < nearest:
					nearest = ahead
					front = car
		for car in _incoming(key):
			var ahead: float = (entry - block_offset(car.offset, block)) * direction
			# The same tolerance as _crossing_limit, which holds it there.
			if ahead >= -0.01 and ahead < nearest:
				nearest = ahead
				front = car
		if front == null or nearest > BLOCK_ENTRY_REACH: continue
		if front.stopped or front.crossing_retreat or front.dwell_remaining > 0 or front.loading_holds > 0: continue
		if _signal_traps(block, direction, front.body_half_length(), info) and _block_exit_clear(block, direction, front): return true
	return false


## How close to the junction a vehicle on lane `key` must stand to call
## for green. A car held before a linked zebra stands farther back than
## the usual reach, so an arm with a linked zebra reaches past the zebra
## (plus a bus body and margin) to still see it. Railway crossing blocks
## never extend it: see _block_entry_demand.
func _lane_reach(key: int) -> float:
	var reach := maxf(PRIORITY_REACH, _key_trim(key) + 70.0)
	if world == null or world.get("_roads") == null: return reach
	var edge: Dictionary = world._roads.network.edges[key >> 1]
	var node: int = edge.to if key & 1 else edge.from
	for link in world._roads.ped_signal_by_node.get(node, []):
		if int(link.get("edge", -1)) != (key >> 1): continue
		var crossing: Dictionary = link.get("crossing", {})
		var stop_half := float(crossing.get("stop_half", crossing.get("half", 0.0)))
		reach = maxf(reach, float(link.get("dist_from_node", 0.0)) + stop_half + Car.BUS_HALF_LENGTH + 40.0)
	return reach


## The next group with demand, round-robin from `phase`.
func _signal_next_phase(phase: int, demand: Array) -> int:
	for offset in range(1, demand.size()):
		var candidate := (phase + offset) % demand.size()
		if demand[candidate]: return candidate
	return phase


## Whether `car` is actively turning through junction `node`: its runtime
## turn node is this junction, or (after a reload, before adopt_network
## restores it) it holds this junction as the turning owner.
func _turning_through(car: Node2D, node: int) -> bool:
	return not car.turn.is_empty() and (car.turn_node == node or (car.turn_node < 0 and _owners.get(node) == car))


## Whether no vehicle is still turning through the junction. Only a vehicle
## turning through this very node holds it: a turn at a neighbouring
## junction never does, and a manually stopped vehicle mid-turn does not
## hold all-red forever (the ALL_RED_MAX ceiling in _step_signals is the
## backstop; the stopped vehicle still blocks every path physically).
func _signal_junction_clear(node: int) -> bool:
	var turning: Array = _turning_cars.keys() if not _turning_cars.is_empty() else world._cars
	for car in turning:
		if is_instance_valid(car) and not car.stopped and _turning_through(car, node): return false
	return true


## Whether no pedestrian is currently on the roadway of a linked zebra
## belonging to `next_phase` (the occupied crossings of this substep;
## while the pedestrian signal is red only figures physically on the
## roadway count). The caller caps the wait at ALL_RED_MAX_PED.
func _signal_ped_clear(node: int, next_phase: int) -> bool:
	if world == null or world.get("_roads") == null or world._roads.ped_signal_by_node.is_empty(): return true
	for link in world._roads.ped_signal_by_node.get(node, []):
		if int(link.get("group", -1)) != next_phase: continue
		var crossing: Dictionary = link.get("crossing", {})
		var index := int(link.get("crossing_index", -1))
		for block in _pedestrian_by_road.get(int(crossing.get("road", -1)), _EMPTY):
			if int(block.get("index", -2)) == index: return false
			if block.get("index") == null and crossing.has("offset") and absf(float(block.get("offset", -1.0)) - float(crossing.offset)) < 0.5: return false
	return true


## The live controller of a signalized junction (with its current aspects),
## or {} when the junction has no signals.
func signal_state(node: int) -> Dictionary:
	var result: Dictionary = _signal_states.get(node, {}).duplicate()
	result["aspects"] = signal_aspects_for(node)
	result["ped_green"] = _ped_green_map(node, result)
	return result


## The current aspect of every arm of a signalized junction, or empty.
func signal_aspects_for(node: int) -> PackedInt32Array:
	var nodes := _signal_map()
	if not nodes.has(node) or not _signal_states.has(node): return PackedInt32Array()
	return _signal_aspects_calc(nodes[node], _signal_states[node])


## The current aspect of one arm, or -1 for an unknown junction or arm.
func signal_aspect(node: int, arm: int) -> int:
	var nodes := _signal_map()
	if not nodes.has(node) or not _signal_states.has(node): return -1
	var groups = nodes[node].arm_group
	if arm < 0 or arm >= groups.size(): return -1
	return _arm_aspect(groups[arm], _signal_states[node])


## Whether an arm currently belongs to the green group of its junction.
func _signal_green_arm(node: int, arm: int) -> bool:
	var nodes := _signal_map()
	if not nodes.has(node): return false
	var st: Dictionary = _signal_states.get(node, {})
	if st.is_empty() or int(st.get("state", -1)) != TrafficLights.STATE_GREEN: return false
	var info: Dictionary = nodes[node]
	if arm < 0 or arm >= info.arm_group.size(): return false
	return int(info.arm_group[arm]) == int(st.get("phase", 0))


## What a signalized junction asks of a vehicle on green (or committing on
## yellow): the reservation rules of the ordinary junction, but only within
## its own group — opposite arms keep the oncoming left-turn rule, and no
## vehicle on a red arm ever takes part.
func _signal_right_of_way(car: Node2D, node: int) -> int:
	if not left_turn_rule: return 0
	if world._roads.signal_nodes.is_empty() or not world._roads.signal_nodes.has(node): return 0
	var info: Dictionary = world._roads.signal_nodes[node]
	var arms := _arms(node)
	var keys: PackedInt32Array = arms.keys
	var own: int = info.lane_to_arm.get(car.edge * 2 + (1 if car.direction > 0 else 0), -1)
	if own < 0: return 0
	var group: int = info.arm_group[own]
	var heading: Vector2 = -arms.axes[own]
	var edges: Array = world._roads.network.edges
	var waited := _given_way(car)
	var turning := 2
	var oncoming := false
	for i in keys.size():
		if i == own or int(info.arm_group[i]) != group: continue
		if not _is_ahead(own, i, heading, arms, null, node): continue
		var other := _lead_incoming(keys[i], float(edges[keys[i] >> 1].length))
		if other == null or other == car: continue
		if turning == 2: turning = _turn_side(car, node, arms)
		# A skewed pair's paths conflict geometrically even when the
		# oncoming vehicle also turns left; a left-turner yields then too.
		var yield_now := false
		if turning < 0:
			yield_now = _paths_conflict(own, _exit_arm(car, node), i, _exit_arm(other, node), arms)
		if not yield_now and _oncoming_yield(turning, other, node, arms): yield_now = true
		if yield_now: oncoming = true
	if not oncoming: return 0
	if turning >= 0: return 1
	if _left_turn_winner(node) == car or waited >= PRIORITY_GIVE_UP: return 2
	return 1


## Whether a vehicle may still commit on yellow: first at its line, close to
## it and fast, early in the yellow, with the junction free for it.
func _signal_yellow_commit(car: Node2D, node: int, first_in_lane: bool) -> bool:
	if not first_in_lane: return false
	var st: Dictionary = _signal_states.get(node, {})
	if st.is_empty() or float(st.get("elapsed", 0.0)) >= TrafficLights.YELLOW_TIME * 0.5: return false
	var edge: Dictionary = world._roads.network.edges[car.edge]
	var remaining: float = float(edge.length) - _trim(car.edge, node) - car.progress
	if remaining > TrafficLights.YELLOW_COMMIT_DIST or car.speed < TrafficLights.YELLOW_COMMIT_SPEED: return false
	return not _owners.has(node) or _owners.get(node) == car


## The junction hold of a vehicle at a signalized junction: red and
## red+yellow always hold it at the line (releasing an unentered
## reservation); yellow holds it unless it may still commit; green goes
## through the ordinary reservation and within-phase rules. A vehicle
## already turning never reaches here and always finishes its turn.
func _signal_junction_state(car: Node2D, first_in_lane: bool, node: int) -> int:
	var info: Dictionary = world._roads.signal_nodes[node]
	var arm: int = info.lane_to_arm.get(car.edge * 2 + (1 if car.direction > 0 else 0), -1)
	var aspect := signal_aspect(node, arm)
	# A vehicle already on a railway crossing whose stop line would strand
	# it on the rails clears off instead, once the junction is physically
	# free: never wait in front of a train for a green light.
	var clearing_trap: bool = on_crossing(car) and (not _owners.has(node) or _owners.get(node) == car) and _crossing_trap_at_line(car, node)
	if aspect == TrafficLights.ASPECT_RED or aspect == TrafficLights.ASPECT_RED_YELLOW:
		if clearing_trap:
			if _owners.get(node) == car: return HOLD_OWN
		else:
			if _owners.get(node) == car:
				_owners.erase(node)
				car.held_node = -1
			car.priority_since = -1.0
			car.won_since = -1.0
			return HOLD_GIVE_WAY
	if aspect == TrafficLights.ASPECT_YELLOW and not clearing_trap and not _signal_yellow_commit(car, node, first_in_lane):
		if _owners.get(node) == car:
			_owners.erase(node)
			car.held_node = -1
		car.priority_since = -1.0
		car.won_since = -1.0
		return HOLD_GIVE_WAY
	if _owners.has(node) and _owners[node] == car: return HOLD_OWN
	if _owners.has(node):
		if first_in_lane and car.priority_since < 0.0 and left_turn_rule and _turn_side(car, node, _arms(node)) < 0 and _signal_right_of_way(car, node) != 0: car.priority_since = _sim_time
		return HOLD_OWNED
	if not first_in_lane:
		car.priority_since = -1.0
		car.won_since = -1.0
	var answer := _signal_right_of_way(car, node)
	if answer != 0 and first_in_lane and car.priority_since < 0.0: car.priority_since = _sim_time
	return HOLD_GIVE_WAY if answer == 1 else HOLD_FREE


## Whether `car` stands in the way of the turn `owner` has planned.
func _blocks_plan(owner: Node2D, car: Node2D) -> bool:
	if owner.plan.is_empty() or not owner.plan.has("points"): return false
	var curve := Car.curve_from(owner.plan.points)
	var length := curve.get_baked_length()
	var steps := maxi(1, ceili(length / 4.0))
	for i in steps + 1:
		var at := curve.sample_baked_with_rotation(length * i / steps)
		if capsule_gap(at.origin, at.get_rotation(), car.position, car.rotation, owner.body_half_length() - 8, car.body_half_length() - 8) < TURN_GAP + 1: return true
	return false


## Vehicles on one incoming lane (leader index key): the index during a step,
## otherwise the same vehicles found in the car list.
func _incoming(key: int) -> Array:
	if _lead_active: return _lead_buckets.get(key, _EMPTY)
	var found: Array = []
	for other in world._cars:
		if other.road >= 0 and other.edge >= 0 and other.turn.is_empty() and other.lane_mix > -0.6 and other.edge * 2 + (1 if other.direction > 0 else 0) == key: found.append(other)
	return found


## Incoming lane keys and outward road directions of a junction, measured like
## the junction test in the road network.
func _arms(node: int) -> Dictionary:
	var network = world._roads.network
	var data: Dictionary = network.nodes[node]
	var cached = _arm_cache.get(node)
	if cached != null and cached.position == data.position and cached.keys.size() == data.ports.size():
		# The same lanes as now: a rebuilt network may reuse the node number.
		var same := true
		for i in data.ports.size():
			var port: Dictionary = data.ports[i]
			same = same and cached.keys[i] == port.edge * 2 + (1 if port.direction < 0 else 0)
		if same: return cached
	var keys := PackedInt32Array()
	var axes := PackedVector2Array()
	for port in data.ports:
		var edge: Dictionary = network.edges[port.edge]
		var at: float = edge.start if port.direction > 0 else edge.end
		var look: float = minf(48.0, edge.length * 0.5) * port.direction
		keys.append(port.edge * 2 + (1 if port.direction < 0 else 0))
		axes.append((network.curves[edge.road].sample_baked(at + look) - data.position).normalized())
	var order: Array = range(axes.size())
	order.sort_custom(func(a, b): return axes[a].angle() < axes[b].angle())
	var ranks := PackedInt32Array()
	ranks.resize(axes.size())
	var degenerate := false
	for i in order.size():
		ranks[order[i]] = i
		for j in i:
			if axes[order[i]].dot(axes[order[j]]) > 0.999: degenerate = true
	cached = {"keys": keys, "axes": axes, "ranks": ranks, "degenerate": degenerate, "position": data.position}
	_arm_cache[node] = cached
	return cached


func _paths_conflict(in_a: int, out_a: int, in_b: int, out_b: int, arms: Dictionary) -> bool:
	if out_a < 0 or out_b < 0 or out_a == out_b or arms.degenerate: return true
	var ranks: PackedInt32Array = arms.ranks
	var slots := 2 * ranks.size()
	var a0 := 2 * ranks[in_a]
	var a1 := 2 * ranks[out_a] + 1
	var b0 := 2 * ranks[in_b]
	var b1 := 2 * ranks[out_b] + 1
	var da1 := posmod(a1 - a0, slots)
	return (posmod(b0 - a0, slots) < da1) != (posmod(b1 - a0, slots) < da1)


## Speed from which a vehicle that has to wait still stops at the junction's stop
## line with gentle braking.
func _hold_speed(car: Node2D) -> float:
	var network = world._roads.network
	var edge: Dictionary = network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	var remaining := maxf(0.0, edge.length - _trim(car.edge, node) - car.progress)
	# Standing at the line really stands, so passengers can board.
	if remaining <= STOP_LINE_TOLERANCE: return 0.0
	return sqrt(2.0 * Car.ACCEL * HOLD_BRAKE * maxf(0.0, remaining - 1.0)) + 3.0


func _crossing_clear(point: Vector2, angle: float, car: Node2D, previous: Vector2, previous_angle := INF) -> bool:
	# A spacing exemption cannot admit another vehicle onto closed rails. A
	# vehicle occupying these rails already still uses the train body check.
	if car != null and _pass_active.has(car):
		for crossing in _pass_crossings(car):
			if point.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
			var old_angle: float = previous_angle if is_finite(previous_angle) else car.rotation
			if _closed(crossing) and _occupies_at(car, crossing, point, angle) and not _occupies_at(car, crossing, previous, old_angle):
				return false
	return _crossing_obstacle(point, angle, car, previous) == null


func _crossing_obstacle(point: Vector2, angle: float, car: Node2D, previous: Vector2) -> Node2D:
	# Only a real, connected crossing can obstruct a car. Trains on adjacent
	# rails and cars detached by road editing do not participate in traffic.
	var visit: Array = world._roads.rail_crossings
	if _index_ok():
		if car == null: return null
		if opt_crossing_queries and _zone_ok and not _disk_cells.has(floori(point.x * CROSSING_CELL_INV) * CROSSING_CELL_ROW + floori(point.y * CROSSING_CELL_INV)): return null
		var turn_road: int = car.turn.get("road", -1) if not car.turn.is_empty() else -1
		visit = _crossings_by_road.get(car.road, _EMPTY) if turn_road < 0 or turn_road == car.road else _crossings_for(car.road, turn_road, -1)
	Stats.crossing_visits += visit.size()
	for crossing in visit:
		if point.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
		if not _uses_crossing(car, crossing, point): continue
		var track = crossing.track
		var at: float = _closest(track.curve, track.to_local(point))
		var gap: float = track.to_global(track.curve.sample_baked(at)).distance_to(point)
		var reach: float = 37 + car.body_half_length() - Car.HALF_LENGTH
		if gap >= reach: continue
		if world._streams.near_water(point, 19) or world._features.any(func(feature): return feature.bridge_covers(point)): continue
		for train in world._trains:
			if not _train_spans(train, crossing): continue
			# Do not enter an occupied crossing. A car already inside may escape,
			# but must wait for this crossing's wagons before moving through them.
			# The wider angle window stays with the gate and the train limit
			# only: turn samples deep in a maneuver must not be refused by a
			# train standing beyond 72 px (that could hold the train forever
			# by a car whose turn away the train body itself refuses).
			var old_offset: float = _closest(track.curve, track.to_local(previous))
			if track.to_global(track.curve.sample_baked(old_offset)).distance_to(previous) >= reach: return train
			if not _crossing_body_clear(point, angle, train, car): return train
	return null


func _back_up(car: Node2D, delta: float, separating := false) -> bool:
	if separating and not _pedestrian_by_road.get(car.road, _EMPTY).is_empty(): return false
	var distance := CROSSING_REVERSE_SPEED * delta
	var turn_distance: float = car.turn.get("distance", 0.0)
	var on_turn := turn_distance > 0
	var next_progress := maxf(0, car.progress - distance)
	var next: Transform2D
	if on_turn:
		next = car.turn_curve.sample_baked_with_rotation(maxf(0, turn_distance - distance))
	else:
		if next_progress >= car.progress: return false
		var lane: Dictionary = world._roads.network.sample_lane(car.edge, car.direction, next_progress)
		var heading: Vector2 = lane.direction
		var point: Vector2 = lane.position - heading.orthogonal() * world._roads.network.LANE_OFFSET * (1.0 - car.lane_mix)
		var yaw: float = car.lane_yaw if car.lane_mix != 1.0 else 0.0
		next = Transform2D(heading.angle() + yaw, point)
		# Editing may have rebuilt the lane underneath a saved turn.
		if not car.turn.is_empty() and point.distance_to(car.position) > distance + 1.0: return false
	var angle := next.get_rotation()
	if not clear_cars(car, next.origin, angle, GAP, car.position, car.rotation, false, false, separating): return false
	if separating and not _crossing_clear(next.origin, angle, car, car.position, car.rotation): return false
	for train in world._trains:
		if not _crossing_body_clear(next.origin, angle, train, car): return false
	if on_turn:
		car.turn.distance = maxf(0, turn_distance - distance)
	else:
		car.turn = {}
		car.turn_node = -1
		car.plan = {}
		car.progress = next_progress
	car.pose()
	car.speed = 0
	car.waiting = false
	car.wait_seconds = 0
	car.refresh_visual()
	return true


func _crossing_body_clear(point: Vector2, angle: float, train: Node2D, car: Node2D = null) -> bool:
	# A local recovery guard, evaluated only inside an occupied level crossing.
	var axis: Vector2 = Vector2.from_angle(angle) * (car.body_half_length() - 8 if car != null else 8)
	for vehicle in train.cars:
		var center: Vector2 = vehicle.global_position
		if center.distance_squared_to(point) > 80 * 80: continue
		var along := Vector2.from_angle(vehicle.global_rotation) * 18
		if Geometry2D.segment_intersects_segment(point - axis, point + axis, center - along, center + along) != null: return false
		var gap := INF
		for end in [point - axis, point + axis]: gap = minf(gap, Geometry2D.get_closest_point_to_segment(end, center - along, center + along).distance_to(end))
		for end in [center - along, center + along]: gap = minf(gap, Geometry2D.get_closest_point_to_segment(end, point - axis, point + axis).distance_to(end))
		if gap < TRAIN_BODY_HALF + CAR_BODY_HALF: return false
	return true


func nearest(point: Vector2, radius: float, car: Node2D = null) -> Dictionary:
	var result: Dictionary = {}
	var network = world._roads.network
	var best := radius
	for edge in network.edges.size():
		var section: Dictionary = network.edges[edge]
		var curve: Curve2D = network.curves[section.road]
		var offset := clampf(_closest(curve, point), section.start, section.end)
		for direction in [-1, 1]:
			var progress: float = offset - section.start if direction > 0 else section.end - offset
			var at: Dictionary = network.sample_lane(edge, direction, progress)
			var gap: float = point.distance_to(at.position)
			if car != null and Vector2.from_angle(car.rotation).dot(at.direction) < 0.5: continue
			if gap <= best:
				best = gap
				result = {"edge": edge, "progress": progress, "road": section.road, "offset": offset, "direction": direction, "position": at.position, "rotation": at.direction.angle()}
	return result


func place(point: Vector2, radius: float, car: Node2D = null) -> Dictionary:
	var result := nearest(point, radius)
	if result.is_empty() or not clear_pose(car, result.position, result.rotation): return {}
	for crossing in world._roads.rail_crossings:
		for port in crossing.roads:
			if port.road == result.road and absf(port.offset - result.offset) < crossing_reach(crossing, port): return {}
	for node in world._roads.network.nodes:
		if node.ports.size() > 2 and node.position.distance_to(result.position) < 48: return {}
	return result


func bind_car(car: Node2D) -> void:
	_end_pass(car)
	_forget_right_of_way(car)
	var at: Dictionary = world._roads.network.locate(car.road, car.offset, car.direction)
	car.edge = at.get("edge", -1)
	car.progress = at.get("progress", 0.0)
	if car.edge < 0:
		car.road = -1
		car.stopped = true
		car.turn = {}
		car.turn_node = -1
	car.plan = {}


## Compatibility alias for tests/tools.
func _bind(car: Node2D) -> void:
	bind_car(car)


## Swings the car into the opposite lane of its road, facing the other way.
## Refused inside a junction turn, off the road or when the other lane is occupied.
func turn_around(car: Node2D) -> bool:
	if car.road < 0 or not car.turn.is_empty() or on_crossing(car): return false
	var before := {"direction": car.direction, "position": car.position, "rotation": car.rotation, "edge": car.edge, "progress": car.progress}
	car.direction = -car.direction
	bind_car(car)
	car.pose()
	if car.edge < 0 or not clear_pose(car, car.position, car.rotation, before.position, before.rotation):
		car.direction = before.direction
		bind_car(car)
		car.pose()
		return false
	car.speed = 0.0
	car.waiting_stop = null
	car.dwell_remaining = 0
	car.refresh_visual()
	return true


## Whether a bus can drive from one stop to the other: the roads are connected and a bus
## drives on them.
func stops_connected(a: Node2D, b: Node2D) -> bool:
	if a.road < 0 or b.road < 0: return false
	var roads: Dictionary = _road_component(a.road)
	if not roads.has(b.road): return false
	return world._cars.any(func(car): return car.kind == "bus" and roads.has(car.road))


## The roads joined to `start` through junctions and seams (cached until the network changes).
func _road_component(start: int) -> Dictionary:
	if _components.has(start): return _components[start]
	var network = world._roads.network
	var found := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var road: int = queue.pop_back()
		for node in network.nodes:
			var touches := false
			for port in node.ports:
				if network.edges[port.edge].road == road: touches = true
			if not touches: continue
			for port in node.ports:
				var other: int = network.edges[port.edge].road
				if not found.has(other):
					found[other] = true
					queue.append(other)
	_components[start] = found
	return found


func adopt_network() -> void:
	_components.clear()
	for feature in world._features:
		if feature.kind == "bus_terminal": feature.rebind([])
	_stops = world._features.filter(func(feature): return feature.kind == "bus_stop")
	for stop in _stops: stop.rebind([])
	var max_half := Car.HALF_LENGTH
	for car in world._cars: max_half = maxf(max_half, car.body_half_length())
	if max_half != _body_half:
		_body_half = max_half
		rebuild_crossing_blocks()
	_paths = world._roads.paths.duplicate()
	_owners.clear()
	_passers.clear()
	_claims.clear()
	_claim_cache.clear()
	_claim_spare.clear()
	_pass_pairs.clear()
	_pass_partner.clear()
	_pass_active.clear()
	_separating_pass.clear()
	_pass_cooldown.clear()
	_block_target.clear()
	_follow_co_blockers.clear()
	_block_since.clear()
	_targeted_by.clear()
	_spacing_stop_since.clear()
	_has_blocks = false
	# Junction node ids may change with the network: pedestrian demand
	# keyed by node is dropped (a waiting figure re-registers within 0.15 s).
	_ped_demand.clear()
	_arm_cache.clear()
	_active_nodes.clear()
	_turn_over_block.clear()
	_last_give_up.clear()
	var saw_bus := false
	for car in world._cars:
		if car.kind == "bus": saw_bus = true
		car.wait_seconds = 0
		_forget_right_of_way(car)
		car.waiting = false
		car.crossing_retreat = false
		bind_car(car)
		car.pose()
		car.refresh_visual()
		if not car.turn.is_empty():
			var target: Dictionary = world._roads.network.locate(car.turn.road, car.turn.offset, car.turn.direction)
			if not target.is_empty():
				var edge: Dictionary = world._roads.network.edges[target.edge]
				var node: int = edge.from if car.turn.direction > 0 else edge.to
				car.turn_node = node
				_owners[node] = car
			else:
				car.turn_node = -1
	sync_signals()
	_saw_bus = saw_bus
	dirty = false


func reconcile() -> void:
	var paths: Array = world._roads.paths
	for car in world._cars:
		if car.road < 0: continue
		var mapped: int = paths.find(_paths[car.road]) if car.road < _paths.size() else -1
		var target := -1
		if not car.turn.is_empty() and car.turn.road < _paths.size(): target = paths.find(_paths[car.turn.road])
		if mapped >= 0 and (car.turn.is_empty() or target >= 0):
			car.road = mapped
			if not car.turn.is_empty(): car.turn.road = target
		else:
			var at := nearest(car.position, 5, car)
			car.turn = {}
			car.turn_node = -1
			car.road = at.get("road", -1)
			if not at.is_empty():
				car.offset = at.offset
				car.direction = at.direction
			else: car.stopped = true
		car.speed = 0
	adopt_network()


func remap_geometry(previous: Array) -> void:
	var paths: Array = world._roads.paths
	for car in world._cars:
		if car.road < 0: continue
		var survived: bool = car.road < _paths.size() and previous.has(_paths[car.road])
		if not car.turn.is_empty():
			survived = survived and car.turn.road < _paths.size() and previous.has(_paths[car.turn.road])
		var mapped: Dictionary = world._roads.Geometry.remap(paths, _paths, car.road, car.offset, car.direction) if survived else nearest(car.position, 5, car)
		if mapped.is_empty():
			car.road = -1
			car.stopped = true
			car.turn = {}
			car.turn_node = -1
			continue
		car.road = mapped.road
		car.offset = mapped.offset
		car.direction = mapped.direction
		if not car.turn.is_empty():
			var target: Dictionary = world._roads.Geometry.remap(paths, _paths, car.turn.road, car.turn.offset, car.turn.direction) if survived else {}
			if not target.is_empty():
				car.turn.road = target.road
				car.turn.offset = target.offset
				car.turn.direction = target.direction
			else:
				car.turn = {}
				car.turn_node = -1
	_paths = paths.duplicate()
	_arm_cache.clear()


func crossing_reach(crossing: Dictionary, port: Dictionary) -> float:
	var at: Transform2D = world._roads.network.curves[port.road].sample_baked_with_rotation(port.offset)
	var rail: Transform2D = crossing.track.global_transform * crossing.track.curve.sample_baked_with_rotation(crossing.track_offset)
	var axis := at.x.rotated(-rail.get_rotation()).normalized()
	# A rail-parallel gate meets the two lanes at different road offsets.
	# Keep the whole body (including the outer front corner of a bus) behind it.
	var lane_reach: float = (world._roads.network.LANE_OFFSET + CAR_BODY_HALF) * absf(axis.x) / CrossingGeometry.sine(axis)
	return CrossingGeometry.approach(axis) + lane_reach + _body_half + 8


func on_crossing(car: Node2D) -> bool:
	if _index_ok():
		var at: Vector2 = car.position
		if opt_crossing_queries and _zone_ok and not _zone_cells.has(floori(at.x * CROSSING_CELL_INV) * CROSSING_CELL_ROW + floori(at.y * CROSSING_CELL_INV)): return false
		var turn_road: int = car.turn.get("road", -1) if not car.turn.is_empty() else -1
		var near_blocks: Array = _blocks_by_road.get(car.road, _EMPTY) if turn_road < 0 or turn_road == car.road else _blocks_for(car.road, turn_road, -1)
		var near_crossings: Array = _crossings_by_road.get(car.road, _EMPTY) if turn_road < 0 or turn_road == car.road else _crossings_for(car.road, turn_road, -1)
		Stats.crossing_visits += near_blocks.size() + near_crossings.size()
		for block in near_blocks:
			if block.has("bounds") and not block.bounds.has_point(car.position): continue
			if _in_block(car, block): return true
		for crossing in near_crossings:
			if car.position.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
			if _occupies(car, crossing): return true
		return false
	Stats.crossing_visits += _blocks.size() + world._roads.rail_crossings.size()
	for block in _blocks:
		if block.has("bounds") and not block.bounds.has_point(car.position): continue
		if _in_block(car, block): return true
	for crossing in world._roads.rail_crossings:
		if car.position.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
		if _occupies(car, crossing): return true
	return false


## Compatibility alias for tests/tools.
func _on_crossing(car: Node2D) -> bool:
	return on_crossing(car)


func _occupies(car: Node2D, crossing: Dictionary) -> bool:
	return _occupies_at(car, crossing, car.position, car.global_rotation)


func _occupies_at(car: Node2D, crossing: Dictionary, position: Vector2, angle: float) -> bool:
	if not _uses_crossing(car, crossing, position): return false
	var track = crossing.track
	var at: float = _closest(track.curve, track.to_local(position))
	var point: Vector2 = track.to_global(track.curve.sample_baked(at))
	if world._streams.near_water(point, 19): return false
	if world._features.any(func(feature): return feature.kind == "bridge" and feature.attached_track == track and absf(feature.dock_offset - at) <= feature.half_length): return false
	return point.distance_to(position) < _rail_body_reach(car, track, at, angle)


func _rail_body_reach(car: Node2D, track: Node2D, offset: float, angle: float) -> float:
	var normal: Vector2 = track.global_transform.basis_xform(track.curve.sample_baked_with_rotation(offset).y).normalized()
	var axis := Vector2.from_angle(angle)
	return TRAIN_BODY_HALF + car.body_half_length() * absf(axis.dot(normal)) + CAR_BODY_HALF * absf(axis.orthogonal().dot(normal))


func _uses_crossing(car: Node2D, crossing: Dictionary, point: Vector2, target_road := -1) -> bool:
	if car == null: return false
	Stats.crossing_exact += 1
	# Match a real road approach and its local arc, not a radius around rails.
	# A pending turn may enter from another road; a folded/parallel leg may not.
	for port in crossing.roads:
		if port.road != car.road and port.road != car.turn.get("road", -1) and port.road != target_road: continue
		var reach: float = port.reach if port.has("reach") else crossing_reach(crossing, port)
		# A match lies within 40 of the road, at most `reach` along it from the
		# port; a chord never exceeds its arc, so farther points cannot match.
		if port.has("at") and point.distance_squared_to(port.at) > pow(reach + 41, 2): continue
		var curve: Curve2D = world._roads.network.curves[port.road]
		var offset := _closest(curve, point)
		var along: float = absf(offset - port.offset)
		if curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1)):
			along = minf(along, curve.get_baked_length() - along)
		if along <= reach and curve.sample_baked(offset).distance_to(point) <= 40: return true
	return false


func _crossing_limit(car: Node2D, horizon := INF) -> float:
	var nearest := INF
	var visit: Array = _blocks_by_road.get(car.road, _EMPTY) if _index_ok() else _blocks
	Stats.crossing_visits += visit.size()
	for block in visit:
		if block.road != car.road: continue
		var offset := block_offset(car.offset, block)
		var entry: float = block.start if car.direction > 0 else block.end
		var ahead: float = (entry - offset) * car.direction
		if block.closed: ahead = fposmod(ahead, block.length)
		# The cheap range test first: _in_block only decides which blocks count.
		if ahead < -0.01 or ahead > horizon or _in_block(car, block): continue
		if _block_closed(block, car.direction, car): nearest = minf(nearest, maxf(0, ahead))
	return nearest if is_finite(nearest) else -1.0


func rebuild_crossing_blocks() -> void:
	_blocks_serial += 1
	_blocks.clear()
	_turn_over_block.clear()
	var network = world._roads.network
	for road in network.curves.size():
		var curve: Curve2D = network.curves[road]
		var intervals: Array = []
		var length := curve.get_baked_length()
		var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
		for crossing in world._roads.rail_crossings:
			for port in crossing.roads:
				if port.road != road: continue
				var reach := crossing_reach(crossing, port)
				# Static per layout; lets traffic skip far points cheaply.
				port.reach = reach
				port.at = curve.sample_baked(port.offset)
				intervals.append({"road": road, "start": port.offset - reach, "end": port.offset + reach,
					"crossings": [crossing], "closed": closed, "length": length})
		intervals.sort_custom(func(a, b): return a.start < b.start)
		var merged: Array = []
		for interval in intervals:
			# A gap must fit a whole waiting car with some margin.
			if not merged.is_empty() and interval.start <= merged[-1].end + _body_half * 2 + 8:
				merged[-1].end = maxf(merged[-1].end, interval.end)
				merged[-1].crossings.append_array(interval.crossings)
			else: merged.append(interval)
		if closed and merged.size() > 1 and merged[-1].end + _body_half * 2 + 8 >= merged[0].start + length:
			merged[-1].end = merged[0].end + length
			merged[-1].crossings.append_array(merged[0].crossings)
			merged.pop_front()
		for block in merged: block.bounds = _block_bounds(curve, block)
		_blocks.append_array(merged)
	# No port of a crossing can match a point beyond this radius (see
	# _uses_crossing), so callers skip far crossings without a call.
	for crossing in world._roads.rail_crossings:
		var radius := 0.0
		for port in crossing.roads:
			if not port.has("reach"):
				radius = INF
				break
			radius = maxf(radius, crossing.position.distance_to(port.at) + port.reach + 41)
		crossing.radius_sq = radius * radius
	_build_crossing_index()


## Blocks and crossings by road, in the order of the full lists, so a search
## visits only those of the roads a car is on. Rebuilt with the blocks.
func _build_crossing_index() -> void:
	_blocks_by_road.clear()
	_crossings_by_road.clear()
	_union_cache.clear()
	for i in _blocks.size():
		var block: Dictionary = _blocks[i]
		block.order = i
		if not _blocks_by_road.has(block.road): _blocks_by_road[block.road] = []
		_blocks_by_road[block.road].append(block)
	var crossings: Array = world._roads.rail_crossings
	for i in crossings.size():
		var crossing: Dictionary = crossings[i]
		crossing.order = i
		var seen: Dictionary = {}
		for port in crossing.roads:
			if seen.has(port.road): continue
			seen[port.road] = true
			if not _crossings_by_road.has(port.road): _crossings_by_road[port.road] = []
			_crossings_by_road[port.road].append(crossing)
	_index_serial = _blocks_serial
	_index_blocks = _blocks.size()
	_index_crossings = crossings.size()
	_build_zone_cells()


func _build_zone_cells() -> void:
	_zone_cells.clear()
	_disk_cells.clear()
	_zone_ok = true
	for block in _blocks:
		if not block.has("bounds"):
			_zone_ok = false
			return
		_mark_cells(_zone_cells, block.bounds)
	for crossing in world._roads.rail_crossings:
		var radius_sq: float = crossing.get("radius_sq", INF)
		if not is_finite(radius_sq):
			_zone_ok = false
			return
		var radius := sqrt(radius_sq) + 1.0
		var box := Rect2(crossing.position - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
		_mark_cells(_zone_cells, box)
		_mark_cells(_disk_cells, box)


func _mark_cells(cells: Dictionary, box: Rect2) -> void:
	box = box.grow(1.0)
	for column in range(floori(box.position.x * CROSSING_CELL_INV), floori(box.end.x * CROSSING_CELL_INV) + 1):
		for row in range(floori(box.position.y * CROSSING_CELL_INV), floori(box.end.y * CROSSING_CELL_INV) + 1):
			cells[column * CROSSING_CELL_ROW + row] = true


## The index describes the lists as they are now (and was not switched off).
func _index_ok() -> bool:
	return idx_crossings and _index_serial == _blocks_serial and _index_blocks == _blocks.size() and _index_crossings == world._roads.rail_crossings.size()


func _blocks_for(a: int, b: int, c: int) -> Array:
	return _road_union(a, b, c, _blocks_by_road, 0)


func _crossings_for(a: int, b: int, c: int) -> Array:
	return _road_union(a, b, c, _crossings_by_road, 1)


## Entries of up to three roads, once each, in the order of the full list.
func _road_union(a: int, b: int, c: int, by_road: Dictionary, kind: int) -> Array:
	_roads_scratch.clear()
	if a >= 0: _roads_scratch.append(a)
	if b >= 0 and b != a: _roads_scratch.append(b)
	if c >= 0 and c != a and c != b: _roads_scratch.append(c)
	var count := _roads_scratch.size()
	if count == 0: return _EMPTY
	if count == 1: return by_road.get(_roads_scratch[0], _EMPTY)
	_roads_scratch.sort()
	var key := Vector3i(_roads_scratch[0], _roads_scratch[1], _roads_scratch[2] if count > 2 else -1) * 2 + Vector3i(kind, kind, kind)
	if _union_cache.has(key): return _union_cache[key]
	var seen: Dictionary = {}
	var merged: Array = []
	for road in _roads_scratch:
		for entry in by_road.get(road, _EMPTY):
			if seen.has(entry.order): continue
			seen[entry.order] = true
			merged.append(entry)
	merged.sort_custom(func(x, y): return x.order < y.order)
	_union_cache[key] = merged
	return merged


func _block_bounds(curve: Curve2D, block: Dictionary) -> Rect2:
	# Every point of the block's road section, grown by the 40-unit lane test
	# plus the sampling step, so only cars near the section are examined.
	var low: float = block.start if block.closed else maxf(0, block.start)
	var high: float = block.end if block.closed else minf(block.length, block.end)
	var at := low
	var bounds := Rect2(curve.sample_baked(fposmod(low, block.length) if block.closed else low), Vector2.ZERO)
	while at < high:
		at = minf(high, at + 8)
		bounds = bounds.expand(curve.sample_baked(fposmod(at, block.length) if block.closed else at))
	return bounds.grow(48)


func block_offset(offset: float, block: Dictionary) -> float:
	if not block.closed: return offset
	# Unwrap around the middle of this block, including a road-loop seam.
	return (block.start + block.end) * 0.5 + wrapf(offset - (block.start + block.end) * 0.5, -block.length * 0.5, block.length * 0.5)


func _in_block(car: Node2D, block: Dictionary) -> bool:
	if car.road != block.road and (car.turn.is_empty() or car.turn.road != block.road): return false
	if block.has("bounds") and not block.bounds.has_point(car.position): return false
	Stats.crossing_exact += 1
	var curve: Curve2D = world._roads.network.curves[block.road]
	var offset := block_offset(_closest(curve, car.position), block)
	if curve.sample_baked(fposmod(offset, block.length) if block.closed else offset).distance_to(car.position) > 40: return false
	return offset > block.start + 8 and offset < block.end - 8


## Whether `car` would fit right beyond a crossing block's exit.
func _block_exit_clear(block: Dictionary, direction: int, car: Node2D) -> bool:
	# The exit pose belongs to the layout, so blocks remember it per direction.
	if not block.has("exits"): block.exits = {}
	if not block.exits.has(direction):
		var offset: float = block.end if direction > 0 else block.start
		if block.closed: offset = fposmod(offset, block.length)
		var at: Dictionary = world._roads.network.locate(block.road, offset, direction)
		block.exits[direction] = {} if at.is_empty() else world._roads.network.sample_lane(at.edge, direction, at.progress)
	var pose: Dictionary = block.exits[direction]
	return pose.is_empty() or clear_pose(car, pose.position, pose.direction.angle())


func _block_closed(block: Dictionary, direction: int, car: Node2D) -> bool:
	for crossing in block.crossings:
		if _closed(crossing): return true
	# Do not queue on the railway when the exit lane is occupied.
	if not _block_exit_clear(block, direction, car): return true
	# Do not enter the railway when the signal (or a linked zebra) right
	# beyond the block exit is red and the gap between the exit and its
	# stop line cannot hold this vehicle clear of the rails: waiting
	# before the crossing beats getting trapped on it.
	var info := _signal_exit_info(block, direction)
	return not info.is_empty() and signal_aspect(int(info.node), int(info.arm)) != TrafficLights.ASPECT_GREEN and _signal_traps(block, direction, car.body_half_length(), info)


## The first signalized junction ahead of a crossing block's exit in
## travel `direction`, or {} when none follows on the block's road:
## {"node", "edge", "arm", "stop_offset", "zebras", "feeders"} with road
## offsets along the block's road ("zebras" holds the near edge of every
## linked zebra of the junction on this edge, "feeders" the lane keys of the
## road's earlier edges from BLOCK_ENTRY_REACH before the block entry on).
## Cached per block and direction against _signal_serial, which every
## committing sync_signals bumps.
func _signal_exit_info(block: Dictionary, direction: int) -> Dictionary:
	if not block.has("signal_exits"): block.signal_exits = {}
	var cached: Dictionary = block.signal_exits.get(direction, {})
	if not cached.is_empty() and int(cached.get("serial", -1)) == _signal_serial: return cached.get("info", {})
	var result: Dictionary = {}
	if world != null and world.get("_roads") != null and not world._roads.signal_nodes.is_empty():
		var network = world._roads.network
		# Candidates are measured from the block entry: a stop line inside
		# the block itself (negative exit gap) is exactly the trap case.
		var entry_offset: float = block.start if direction > 0 else block.end
		if block.get("closed", false): entry_offset = fposmod(entry_offset, float(block.length))
		var best := INF
		for edge_id in network.edges.size():
			var edge: Dictionary = network.edges[edge_id]
			if int(edge.road) != int(block.road): continue
			var node: int = edge.to if direction > 0 else edge.from
			if not world._roads.signal_nodes.has(node): continue
			var stop_offset: float = float(edge.end) - _trim(edge_id, node) if direction > 0 else float(edge.start) + _trim(edge_id, node)
			var gap := _travel_gap(entry_offset, stop_offset, direction, block)
			if gap < 0.0 or gap >= best: continue
			best = gap
			var info: Dictionary = world._roads.signal_nodes[node]
			var arm: int = int(info.lane_to_arm.get(edge_id * 2 + (1 if direction > 0 else 0), -1))
			var zebras: Array = []
			for link in world._roads.ped_signal_by_node.get(node, []):
				if int(link.get("edge", -1)) != edge_id: continue
				var crossing: Dictionary = link.get("crossing", {})
				if crossing.is_empty() or not crossing.has("offset"): continue
				zebras.append(float(crossing.offset) - float(direction) * float(crossing.get("stop_half", crossing.get("half", 0.0))))
			result = {"node": node, "edge": edge_id, "arm": arm, "stop_offset": stop_offset, "zebras": zebras, "feeders": PackedInt32Array()}
		if not result.is_empty():
			var reach_start := entry_offset - BLOCK_ENTRY_REACH * direction
			for edge_id in network.edges.size():
				var edge: Dictionary = network.edges[edge_id]
				if int(edge.road) != int(block.road) or edge_id == int(result.edge): continue
				var edge_start: float = edge.start if direction > 0 else edge.end
				var after := _travel_gap(reach_start, edge_start, direction, block)
				var before := _travel_gap(edge_start, reach_start, direction, block)
				if (after >= 0.0 and after < best + BLOCK_ENTRY_REACH) or (before >= 0.0 and before < float(edge.length)):
					result.feeders.append(edge_id * 2 + (1 if direction > 0 else 0))
	block.signal_exits[direction] = {"serial": _signal_serial, "info": result}
	return result


## Travel distance from `from_offset` to `to_offset` along a road in
## `direction` (around the loop for a closed road), negative when behind.
func _travel_gap(from_offset: float, to_offset: float, direction: int, block: Dictionary) -> float:
	if block.get("closed", false): return fposmod((to_offset - from_offset) * float(direction), float(block.length))
	return (to_offset - from_offset) * float(direction)


## Whether a vehicle waiting with its middle at road offset `stop_offset`
## would stand on crossing block `block`: the stop lies beyond the block's
## entry and less than `room` past its exit. Every signal stop line, of a junction or
## of a linked zebra, is judged here, both before a vehicle enters the block
## (_signal_traps) and once it is on it (_stop_strands).
func _stop_in_block(block: Dictionary, direction: int, stop_offset: float, room: float) -> bool:
	var at := block_offset(stop_offset, block)
	if direction > 0: return at > float(block.start) and at < float(block.end) + room
	return at < float(block.end) and at > float(block.start) - room


## Whether a red signal beyond `block` would hold a vehicle of half length
## `half` on the rails, at the junction's stop line or at a linked zebra.
## Asks for a whole body of room past the exit, which leaves space for a
## vehicle following the first; whatever would strand a vehicle on the block
## (_stop_strands) therefore always keeps it from entering on red.
func _signal_traps(block: Dictionary, direction: int, half: float, info: Dictionary) -> bool:
	var room := half * 2.0 + 8.0
	if _stop_in_block(block, direction, float(info.stop_offset), room): return true
	for base in info.zebras:
		if _stop_in_block(block, direction, base - float(direction) * (half + 2.0), room): return true
	return false


## Whether `car` already stands on a crossing block and stopping at road
## offset `stop_offset` would keep it there. The block's ends already leave
## half a body and 8 units to the rails, so this is exactly _in_block: a
## stop beyond that is clear, and red holds the vehicle there as usual.
func _stop_strands(car: Node2D, stop_offset: float) -> bool:
	var visit: Array = _blocks_by_road.get(car.road, _EMPTY) if _index_ok() else _blocks
	for block in visit:
		if int(block.road) != car.road or not _in_block(car, block): continue
		if _stop_in_block(block, car.direction, stop_offset, -8.0): return true
	return false


## Whether stopping at junction `node`'s stop line would keep `car` (already
## on a railway crossing) on the rails.
func _crossing_trap_at_line(car: Node2D, node: int) -> bool:
	if car.edge < 0 or car.edge >= world._roads.network.edges.size(): return false
	var edge: Dictionary = world._roads.network.edges[car.edge]
	var trim := _trim(car.edge, node)
	return _stop_strands(car, float(edge.end) - trim if car.direction > 0 else float(edge.start) + trim)


func _closed(crossing: Dictionary) -> bool:
	if _closed_memo == null: return _closed_now(crossing)
	if not _closed_memo.has(crossing.feature): _closed_memo[crossing.feature] = _closed_now(crossing)
	return _closed_memo[crossing.feature]


func _closed_now(crossing: Dictionary) -> bool:
	if crossing.feature.approaching or crossing.feature.barrier > 0.01: return true
	for train in world._trains:
		if train.is_stopped(): continue
		# Once admitted, cars reserve the group and incoming trains yield.
		# Looking a whole block traversal ahead starves cars on small loops.
		if train.approaches_road_crossing(crossing.feature, crossing.track, crossing.track_offset): return true
	return false


## Whether the zebra on the exit arm of `plan` is occupied and this vehicle
## (a long bus above all) would reach it as it leaves the junction: it waits
## at the line until the pedestrian has cleared the crossing. Scoped strictly
## to zebras linked to a signalized junction: unsignalized junctions keep
## their plain behaviour (the vehicle turns out and yields at the zebra
## itself through _pedestrian_limit).
func _exit_pedestrian_blocked(car: Node2D, plan: Dictionary) -> bool:
	if _pedestrian_by_road.is_empty() or world._roads.ped_signal_by_crossing.is_empty(): return false
	if not plan.has("node") or not plan.has("exit") or not world._roads.signal_nodes.has(int(plan.node)): return false
	var network = world._roads.network
	var node := int(plan.node)
	var edge_id := int(plan.exit) >> 1
	if node < 0 or node >= network.nodes.size() or edge_id < 0 or edge_id >= network.edges.size(): return false
	var edge: Dictionary = network.edges[edge_id]
	var outgoing := _trim(edge_id, node)
	for crossing in _pedestrian_by_road.get(int(plan.get("road", -1)), _EMPTY):
		var link = world._roads.ped_signal_by_crossing.get(int(crossing.get("index", -1)))
		if link == null or int(link.get("node", -1)) != node: continue
		var dist := float(crossing.offset) - float(edge.start) if int(plan.get("direction", 1)) > 0 else float(edge.end) - float(crossing.offset)
		if dist >= 0.0 and dist <= outgoing + car.body_half_length() + float(crossing.get("stop_half", crossing.get("half", 0.0))) + 6.0: return true
	return false


func _turn_blocked(car: Node2D, plan: Dictionary = {}) -> bool:
	if plan.is_empty(): plan = car.plan
	# Nobody may turn onto a pedestrian, not even to clear the rails.
	if _exit_pedestrian_blocked(car, plan): return true
	if on_crossing(car): return false
	var near_blocks: Array = _blocks
	var near_crossings: Array = world._roads.rail_crossings
	if _index_ok():
		near_blocks = _blocks_for(car.road, plan.road, -1)
		near_crossings = _crossings_for(car.road, plan.road, car.turn.get("road", -1))
	# The turn's curve is built only for a closed block or crossing near it.
	var curve: Curve2D = null
	for block in near_blocks:
		if block.road != car.road and block.road != plan.road: continue
		# Whether the turn runs through the block first: remembered geometry,
		# cheaper than asking whether the block is closed.
		var key := [plan.points, block.road, block.start, block.end]
		if not _turn_over_block.has(key):
			if _turn_over_block.size() >= 256: _turn_over_block.clear()
			if curve == null: curve = Car.curve_from(plan.points)
			var road: Curve2D = world._roads.network.curves[block.road]
			var over := false
			for i in 9:
				var point := curve.sample_baked(curve.get_baked_length() * i / 8.0)
				var offset := block_offset(_closest(road, point), block)
				if offset > block.start and offset < block.end and road.sample_baked(fposmod(offset, block.length) if block.closed else offset).distance_to(point) < 40:
					over = true
					break
			_turn_over_block[key] = over
		if not _turn_over_block[key]: continue
		# The sweep still respects the gates on its incoming road. The
		# queue beyond a block matters only on the road the car turns onto.
		if block.road == plan.road:
			if _block_closed(block, plan.direction, car): return true
		else:
			for crossing in block.crossings:
				if _closed(crossing): return true
	for crossing in near_crossings:
		if not _closed(crossing): continue
		if curve == null: curve = Car.curve_from(plan.points)
		for i in 9:
			var point := curve.sample_baked(curve.get_baked_length() * i / 8.0)
			if point.distance_to(crossing.position) < 45 and _uses_crossing(car, crossing, point, plan.road): return true
	return false


func train_crossing_limit(train: Node2D, held_before: Array = []) -> float:
	held_before.clear()
	if world._cars.is_empty() or world._roads.rail_crossings.is_empty(): return -1
	var nearest := INF
	var held_crossing: Dictionary = {}
	# Normally cars yield. Only a car already admitted to a crossing group
	# can hold an incoming train briefly, until the road corridor is clear.
	var presence := _crossing_presence()
	# Longer look-ahead only for an actually held multi-crossing route: the
	# downstream hold must become visible while the train can still stop
	# clear of an earlier shallow crossing (spacing plus clearance). With
	# nothing held, or a single crossing, the plain 250 px budget suffices
	# and every other distance_ahead_to caller keeps the cached 250 px route.
	var held_any: bool = not presence.occupants.is_empty()
	if not held_any:
		for held in presence.held:
			if held:
				held_any = true
				break
	var budget := 500.0 if held_any and world._roads.rail_crossings.size() > 1 else 250.0
	var route: Array = _train_route(train, budget) if budget > 250.0 else []
	for index in _blocks.size():
		if not presence.held[index]: continue
		var block: Dictionary = _blocks[index]
		# A train already spanning this group must be allowed to finish,
		# subject to an occupied road crossing below.
		var occupying := false
		for crossing in block.crossings:
			occupying = occupying or _train_spans(train, crossing)
		if occupying: continue
		for crossing in block.crossings:
			var distance := _train_distance_on(route, train, crossing.track, crossing.track_offset, budget)
			if distance >= 0 and distance < nearest:
				nearest = distance
				held_crossing = crossing
	for occupant in presence.occupants:
		var distance := _train_distance_on(route, train, occupant[0].track, occupant[1], budget)
		if distance >= 0 and distance < nearest:
			nearest = distance
			held_crossing = occupant[0]
	if held_crossing.is_empty(): return -1.0
	var limit := maxf(0.0, nearest - TRAIN_HOLD_MARGIN)
	if world._roads.rail_crossings.size() == 1: return limit
	# Work back from the occupied crossing along the train's selected route.
	# A stop must leave the entire formation clear of earlier crossings. If it
	# cannot fit after one, stop before its occupancy window instead.
	var intervening: Array = []
	for crossing in world._roads.rail_crossings:
		if crossing.feature == held_crossing.feature: continue
		var distance := _train_distance_on(route, train, crossing.track, crossing.track_offset, budget)
		if distance >= 0.0 and distance < nearest:
			intervening.append([distance, crossing.feature, crossing])
	var formation: float = train.car_span()
	intervening.sort_custom(func(a, b): return a[0] > b[0])
	for earlier in intervening:
		var distance: float = earlier[0]
		# At a shallow crossing angle the plain 72 px window leaves the held
		# train's body in the car corridor beside the earlier crossing, so the
		# window grows with the angle (see CrossingGeometry.train_clearance).
		# The stop itself stays within 400 px; a wider needed clearance only
		# means the train cannot stand clear there, so held_before below
		# keeps that gate shut until the downstream hold ends. The hold ends
		# independently: the vehicle on the downstream rails leaves by its
		# clearing movement, which no gate state can block.
		var clearance := _crossing_train_clearance(earlier[2])
		if limit <= distance + clearance + formation:
			limit = minf(limit, maxf(0.0, distance - minf(clearance, 400.0)))
		# Only a stop that stands clear of the earlier crossing may leave its
		# gate open; otherwise the train still approaches it and it stays shut.
		if limit <= distance - clearance + 0.5:
			held_before.append(earlier[1])
	return limit


func _crossing_presence() -> Dictionary:
	if _index_ok(): return _crossing_presence_indexed()
	# Crossing groups holding a car and cars standing on level crossings with
	# their rail offset. Identical for every train until a car moves or turns.
	var key: Array = [Engine.get_process_frames(), _blocks_serial, world._roads.rail_crossings.size()]
	for car in world._cars: key.append([car, car.position, car.rotation, car.road, car.turn.get("road", -1)])
	if key == _presence_key: return _presence
	_presence_key = key
	Stats.crossing_visits += (_blocks.size() + world._roads.rail_crossings.size()) * world._cars.size()
	var held: Array[bool] = []
	for block in _blocks:
		var holding := false
		for car in world._cars:
			if block.bounds.has_point(car.position) and _in_block(car, block):
				holding = true
				break
		held.append(holding)
	var occupants: Array = []
	for crossing in world._roads.rail_crossings:
		for car in world._cars:
			if car.position.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
			if not _occupies(car, crossing): continue
			occupants.append([crossing, _closest(crossing.track.curve, crossing.track.to_local(car.position))])
	_presence = {"held": held, "occupants": occupants}
	return _presence


## What decides a car's presence on a crossing, compared with the last answer
## without building anything: a car moved from outside the traffic step (drag,
## parking, loading a world) changes it, so the answer is never stale.
func _presence_signature_same(cars: Array) -> bool:
	var floats := _presence_floats
	var ids := _presence_ids
	if ids.size() != cars.size(): return false
	for i in cars.size():
		var car = cars[i]
		var at := i * 5
		if ids[i] != car.get_instance_id() or floats[at] != car.position.x or floats[at + 1] != car.position.y or floats[at + 2] != car.rotation or floats[at + 3] != car.road or floats[at + 4] != car.turn.get("road", -1): return false
	return true


func _store_presence_signature(cars: Array) -> void:
	_presence_ids.resize(cars.size())
	_presence_floats.resize(cars.size() * 5)
	for i in cars.size():
		var car = cars[i]
		var at := i * 5
		_presence_ids[i] = car.get_instance_id()
		_presence_floats[at] = car.position.x
		_presence_floats[at + 1] = car.position.y
		_presence_floats[at + 2] = car.rotation
		_presence_floats[at + 3] = car.road
		_presence_floats[at + 4] = car.turn.get("road", -1)


## The same answer without the whole-world scans or the cache key: each car looks
## only at the crossing groups and crossings of its own road (and the road it is
## turning into). Occupants keep the order of the scan (crossing, then car).
func _crossing_presence_indexed() -> Dictionary:
	var frame := Engine.get_process_frames()
	var cars: Array = world._cars
	if _presence_frame == frame and _presence_serial == _blocks_serial and _presence_crossings == world._roads.rail_crossings.size() and _presence_cars == cars.size() and _presence_signature_same(cars): return _presence
	_presence_frame = frame
	_presence_serial = _blocks_serial
	_presence_crossings = world._roads.rail_crossings.size()
	_presence_cars = cars.size()
	_store_presence_signature(cars)
	var held: Array[bool] = []
	held.resize(_blocks.size())
	held.fill(false)
	var found: Array = []
	for i in cars.size():
		var car = cars[i]
		var turn_road: int = car.turn.get("road", -1)
		var near_blocks: Array = _blocks_for(car.road, turn_road, -1)
		var near_crossings: Array = _crossings_for(car.road, turn_road, -1)
		Stats.crossing_visits += near_blocks.size() + near_crossings.size()
		for block in near_blocks:
			if block.bounds.has_point(car.position) and _in_block(car, block): held[block.order] = true
		for crossing in near_crossings:
			if car.position.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
			if not _occupies(car, crossing): continue
			found.append([crossing.order, i, crossing, _closest(crossing.track.curve, crossing.track.to_local(car.position))])
	found.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var occupants: Array = []
	for entry in found: occupants.append([entry[2], entry[3]])
	_presence = {"held": held, "occupants": occupants}
	return _presence


func _train_spans(train: Node2D, crossing: Dictionary) -> bool:
	for at in train.car_locations():
		if at.track != crossing.track: continue
		var gap: float = absf(at.offset - crossing.track_offset)
		if at.track.closed: gap = minf(gap, at.track.length() - gap)
		if gap < TRAIN_CROSSING_WINDOW: return true
	return false


## Along-track clearance a standing train needs at this crossing (see
## CrossingGeometry.train_clearance); the widest road direction governs.
func _crossing_train_clearance(crossing: Dictionary) -> float:
	var clearance := 72.5
	var feature = crossing.get("feature")
	if feature != null and is_instance_valid(feature):
		for direction in feature.road_directions:
			clearance = maxf(clearance, CrossingGeometry.train_clearance(direction))
	return clearance


func _train_distance(train: Node2D, target: Node2D, offset: float, budget := 250.0) -> float:
	return train.distance_ahead_to(world._network, target, offset, budget)


## The longer route for one train_crossing_limit call, built at most once;
## the plain budget keeps using the train's cached 250 px route instead.
func _train_route(train: Node2D, budget: float) -> Array:
	var locations: Array = train.car_locations()
	if locations.is_empty(): return []
	var front: Dictionary = locations[0 if train._dir == train.facing else train.cars.size() - 1]
	return world._network.route_ahead(front.track, front.offset, front.direction, budget)


func _train_distance_on(route: Array, train: Node2D, target: Node2D, offset: float, budget: float) -> float:
	if route.is_empty(): return _train_distance(train, target, offset, budget)
	return RailNetwork.distance_on_route(route, target, offset, budget)


func _closest(curve: Curve2D, point: Vector2) -> float:
	Stats.closest_offset += 1
	return curve.get_closest_offset(point)
