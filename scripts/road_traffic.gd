extends Node
const RoadKind := preload("res://scripts/road_kind.gd")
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
enum { HOLD_NONE, HOLD_OWN, HOLD_FREE, HOLD_OWNED, HOLD_GIVE_WAY, HOLD_RULE }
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
## Patience: a vehicle that stood this long, with no rule holding it and no leader
## to queue behind, drives through other vehicles, a little slower, until it is out
## of its turn and touches nobody. Every rule is still checked at each step.
const PATIENCE_SECONDS := 4.0
## How often a vehicle looks for what holds it.
const ASK_SECONDS := 0.5
## A vehicle stands, however it jitters, until it has got this far away.
const PATIENCE_REACH := 24.0
## A trial that got nowhere this near a stopped or boarding vehicle is its doing.
const CHILD_HOLD_REACH := 150.0
## Waiting for a junction that is being served counts this much towards patience.
const TURN_SHARE := 0.25
## A line, light, gate or zebra this close holds the vehicle. Farther back it is
## stopped by something else, and may never reach the line at all.
const RULE_SOON := 16.0
## Speed share while impatient.
const PATIENCE_SPEED_SCALE := 0.7
## Switch for the patience rule, so tests can prove that it matters.
var patience_enabled := true
## Cumulative patience diagnostics (kept across adopt_network for one world run).
var patience_count := 0
var patience_total_seconds := 0.0
var patience_max_seconds := 0.0
const TRAIN_BODY_HALF := 15.0
const TRAIN_CROSSING_WINDOW := 72.0
## How deep a vehicle already touching a standing train may graze it as it leaves.
const TRAIN_GRAZE := 8.0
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
## The sharpest place of a junction turn is short, so more is accepted there, but it may
## be taken slower. It is measured over TURN_LOOK at every TURN_STEP and braked for in advance.
const PEAK_LATERAL := 72.0
const MIN_PEAK_SPEED := 20.0
const TURN_LOOK := 8.0
const TURN_STEP := 4.0
const TURN_BRAKE := Car.ACCEL * 0.6
## A junction turn that would bend more tightly than this anywhere (into a short stub,
## or back beside its own road) gets rounder handles (see _round_handles).
const ROUND_ENOUGH := 14.0
## Extra room kept behind the vehicle in front, beyond the spacing rule.
const FOLLOW_MARGIN := 6.0
const LEAD_REACH := 140.0
## Overtaking: faster while out in the oncoming lane, and how long a lane change takes.
const PASS_BOOST := 1.25
const PASS_LANE_TIME := 0.7
const PASS_CLEAR := 10.0
## A car that pulls out gives up if an oncoming vehicle comes this close.
const PASS_ABORT_REACH := 240.0
## How long before a junction, at the vehicle's own pace, its exits are on offer.
const WAY_SECONDS := 4.0
## While overtaking the oncoming lane belongs to the passer, per edge.
var _components: Dictionary = {}
var _passers: Dictionary = {}
var world
var dirty := false
var _paths: Array = []
var _owners: Dictionary = {}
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
var _warehouses: Array = []
var _body_half := Car.HALF_LENGTH
var _blocks_serial := 0
# Where cars hold crossing groups, shared by every train until a car moves.
var _presence_key: Array = []
var _presence: Dictionary = {}
# Crossing closure by feature for one substep; trains and barriers hold still
# while cars move, so every car may reuse the answer. Null outside step().
var _closed_memo = null
# Likewise the trains over a crossing by feature, and where the wagons of each train are.
var _spans_memo = null
var _train_places: Array = []
var _train_tracks: Dictionary = {}
# Nearest offsets by curve and point asked for in this step and in the one before (a car starts where
# it ended). A laid curve is replaced by another object, never edited, so an answer cannot go stale.
var _step_memo_live := false
var _closest_memo: Dictionary = {}
var _closest_before: Dictionary = {}
# The car list itself, the bridges among the features, whether any forest track is laid and whether the crossing index
# holds; only inside step().
var _step_bridges: Array = []
var _step_cars: Array = []
var _step_forest := false
var _step_index_ok := false
const SPACING_CELL := 96.0
const GRID_FROM_CARS := 12
var _using_spacing_grid := false
var _spacing_grid: Dictionary = {}
const NO_CELL := Vector2i.MAX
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
## Answers that hold for the whole step, as only cars move in it, are worked out once: nearest points
## of a curve, trains over a crossing and the bridges (see _closest); same answers either way.
var opt_step_memo := true
## Edges that carry a link of a pedestrian signal, collected once per step() (the
## layout cannot change inside one); only valid while _ped_link_edges_ready.
var _ped_link_edges: Dictionary = {}
var _ped_link_edges_ready := false
const _EMPTY: Array = []
var _blocks_by_road: Dictionary = {}
var _crossings_by_road: Dictionary = {}
## Start and end of every block of a road, in the order of _blocks_by_road (see _crossing_limit).
var _spans_by_road: Dictionary = {}
## Per crossing its rail's curve and the cells of RAIL_CELL units looked at so far: whether every
## point of the cell is too far from the rail to stand on it (see _off_rail).
const RAIL_CELL := 24.0
## The longest vehicle reaches this far (_rail_body_reach), plus half a cell's diagonal and a margin.
const RAIL_CLEAR := TRAIN_BODY_HALF + Car.BUS_HALF_LENGTH + 9.0 + RAIL_CELL * 0.7072 + 2.0
var _rail_cells: Array = []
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
## Each marked cell lists by road what lies in it, in the order of the full lists:
## _zone_cells[cell][road] is [blocks, crossings], _disk_cells[cell][road] the crossings.
var _zone_cells: Dictionary = {}
var _disk_cells: Dictionary = {}
var _zone_ok := false
var _lead_buckets: Dictionary = {}
var _lead_active := false
## Reused by _leader: _advance consumes the answer before asking again.
var _leader_result: Dictionary = {}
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
## Handle lengths of the turns _round_handles was asked for, per network.
var _round_cache: Dictionary = {}
var _round_serial := -1
## Exits on offer at the end of an incoming lane, by lane and body length (see _offered_exits).
var _way_cache: Dictionary = {}
var _way_serial := -1
var _trim_serial := -1
## Per road, how much the drawn line has turned so far (see _straight_within), for the network
## serial in _turns_serial.
var _road_turns: Array = []
## Edges on which that holds from end to end, so no place there slows a vehicle.
var _calm_edges := PackedByteArray()
var _turns_serial := -1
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
	_begin_step_memo()
	for _substep in steps:
		Probe.count("traffic.substeps")
		var dt := minf(delta, 0.25) / steps
		_sim_time += dt
		_substep_serial += 1
		_closed_memo = {}
		_spans_memo = {} if opt_step_memo else null
		_train_places.clear()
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
				continue
			# Stopped by the child or dwelling/loading at a stop before its turn: it
			# does not keep the junction, unless it stands on a level crossing.
			if (car.stopped or car.dwell_remaining > 0.0 or car.loading_holds > 0) and car.turn.is_empty() and not on_crossing(car):
				_owners.erase(node)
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
		if not world._roads.signal_nodes.is_empty(): _step_signals(dt)
		_take_snapshot()
		for car in world._cars:
			if car.road < 0 or car.free_drive: continue
			Probe.begin("traffic.advance")
			_advance(car, dt)
			Probe.end()
			if _using_spacing_grid:
				Probe.begin("traffic.grid_index")
				_index_spacing_car(car)
				Probe.end()
			if _lead_active: _index_lead_car(car)
	_closed_memo = null
	_end_step_memo()
	_snapshot = null
	_ped_link_edges_ready = false
	_clear_spacing_grid()
	_clear_lead_index()


func _begin_step_memo() -> void:
	var spare := _closest_before
	_closest_before = _closest_memo
	_closest_memo = spare
	_closest_memo.clear()
	_step_bridges.clear()
	_step_memo_live = false
	if not opt_step_memo: return
	_step_cars = world._cars
	_step_forest = not world._roads.forest.is_empty()
	_step_index_ok = _index_ok()
	_step_memo_live = true
	for feature in world._features:
		if feature.kind == "bridge": _step_bridges.append(feature)


func _end_step_memo() -> void:
	_step_memo_live = false
	_step_cars = _EMPTY
	_spans_memo = null
	_train_places.clear()
	_train_tracks.clear()
	_step_bridges.clear()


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
	if car.free_drive: return
	Stats.advance_calls += 1
	# Where the car stood when this substep began, for drivers judged after it.
	car.step_from = car.progress
	car.step_lane = car.edge * 2 + (1 if car.direction > 0 else 0)
	car.step_serial = _substep_serial
	var network = world._roads.network
	if car.edge < 0 or car.edge >= network.edges.size(): return
	var clearing := on_crossing(car)
	# Patience that ran out is on trial until the car has got somewhere.
	if car.trying: car.impatient = true
	# Holds until the car moves below: a car that backs up out of its turn returns at once.
	var had_turn: bool = not car.turn.is_empty()
	# Impatient, or getting off the rails: it passes what other vehicles claim.
	var passing: bool = car.impatient or clearing
	var waits_turn := false
	var held_back := false
	if car.crossing_retreat:
		if not clearing: car.crossing_retreat = false
		else:
			var retreat_result := _back_up(car, delta)
			if retreat_result == 1:
				if car.impatient: _drive_impatient(car, delta)
				_forget_right_of_way(car)
				return
			# Vehicles behind it: it waits for them rather than creeping toward the
			# train again. With no way back (or a solid body there) it goes on.
			held_back = retreat_result == -1 and not car.impatient
			car.crossing_retreat = held_back
	if car.kind in ["bus", RoadKind.TRUCK] and not clearing:
		if car.waiting_stop != null and (not is_instance_valid(car.waiting_stop) or car.waiting_stop not in world._features or (not car.turn.get("terminal", false) and (car.waiting_stop.road != car.road or car.waiting_stop.direction != car.direction or absf(car.waiting_stop.dock_offset - car.offset) > 3))):
			car.dwell_remaining = 0
			car.waiting_stop = null
		if car.loading_holds > 0 or (car.dwell_remaining > 0 and not car.stopped):
			if car.loading_holds == 0: car.dwell_remaining = maxf(0, car.dwell_remaining - delta)
			car.speed = 0
			_end_patience(car)
			_forget_right_of_way(car)
			car.refresh_visual()
			return
	if car.stopped and not clearing:
		car.speed = 0
		_end_patience(car)
		_forget_right_of_way(car)
		return
	# A passer far out in the oncoming lane no longer follows the car it overtakes.
	var lead: Dictionary = (_leader_indexed(car) if _lead_active else _leader(car)) if not had_turn and car.lane_mix > -0.6 else {}
	# An impatient car ignores what it already overlaps (also a body that became
	# solid mid-overlap), so it finishes leaving it, and on the rails every vehicle
	# that is not solid.
	if car.impatient and not lead.is_empty() and (clearing or _car_gap(car.position, car.rotation, lead.car, car) < GAP):
		lead = _leader(car, world._cars.filter(func(other): return other != car and ((clearing and not _is_hard_body(other)) or _car_gap(car.position, car.rotation, other, car) < GAP)))
	if not car.impatient and car.kind == "car" and not had_turn and car.pass_phase == 0 and not lead.is_empty(): _try_pass(car, delta, lead)
	var maximum: float = _cruise_speed(car, lead)
	if car.impatient: maximum *= PATIENCE_SPEED_SCALE
	if not passing and lead.is_empty() and not had_turn and car.lane_mix > -0.6 and car.edge >= 0:
		var approach: Dictionary = network.edges[car.edge]
		var ahead_node: int = approach.to if car.direction > 0 else approach.from
		var turning_owner = _owners.get(ahead_node)
		if is_instance_valid(turning_owner) and turning_owner != car and not turning_owner.turn.is_empty() and turning_owner.edge == car.edge and turning_owner.direction == car.direction and turning_owner.turn.distance < 48.0:
			maximum = minf(maximum, _follow_speed(car, {"car": turning_owner, "distance": car.position.distance_to(turning_owner.position)}))
	var hold := HOLD_NONE
	# The junction ahead and the car's trim there, for a car on a lane (nothing below moves it off
	# its edge before they are used again).
	var node := -1
	var full_trim := 0.0
	if not had_turn:
		var hold_edge: Dictionary = network.edges[car.edge]
		node = hold_edge.to if car.direction > 0 else hold_edge.from
		full_trim = _trim(car.edge, node)
		# Far from the junction ahead _junction_state answers HOLD_NONE before it looks at anything,
		# and _junction_hold then only clears the car's right-of-way state.
		if opt_free_fast_path and hold_edge.length - car.progress > maxf(PRIORITY_REACH, full_trim + 50.0):
			car.junction_held = false
			car.priority_since = -1.0
			car.won_since = -1.0
			car.signal_side = 0
		else: hold = _junction_hold(car, lead.is_empty())
	# Only a red light or a STOP still to serve holds a passing vehicle.
	if passing and hold != HOLD_RULE: hold = HOLD_NONE
	if hold >= HOLD_OWNED: maximum = minf(maximum, _hold_speed(car))
	var pedestrian_limit := -1.0
	if not _pedestrian_by_road.is_empty() and not had_turn and car.edge >= 0:
		pedestrian_limit = _pedestrian_limit(car, 180.0)
		if pedestrian_limit >= 0.0:
			if pedestrian_limit <= 0.5: maximum = 0.0
			else: maximum = minf(maximum, sqrt(2.0 * Car.ACCEL * 0.9 * maxf(0.0, pedestrian_limit - 4.0)) + 2.0)
	# A linked zebra ahead on a red vehicle aspect: stop before the zebra,
	# never on it, so the waiting cars stay clear of a green pedestrian
	# crossing (see _ped_signal_limit).
	var ped_signal_limit := -1.0
	# An edge without a pedestrian signal link has nothing to ask (_ped_signal_limit answers -1).
	if not had_turn and car.edge >= 0 and not world._roads.ped_signal_by_node.is_empty() and not (_ped_link_edges_ready and not _ped_link_edges.has(car.edge)):
		ped_signal_limit = _ped_signal_limit(car, lead.is_empty())
		if ped_signal_limit >= 0.0:
			if ped_signal_limit <= 0.5: maximum = 0.0
			else: maximum = minf(maximum, sqrt(2.0 * Car.ACCEL * 0.9 * maxf(0.0, ped_signal_limit - 4.0)) + 2.0)
	car.speed = 0.0 if held_back else move_toward(car.speed, maximum, Car.ACCEL * delta)
	var distance: float = car.speed * delta
	if pedestrian_limit >= 0.0: distance = minf(distance, pedestrian_limit)
	if ped_signal_limit >= 0.0: distance = minf(distance, ped_signal_limit)
	var bus_stop: Dictionary = _next_bus_stop(car) if car.kind == "bus" and not had_turn else (_next_warehouse(car) if car.kind == RoadKind.TRUCK and not had_turn else {})
	if not bus_stop.is_empty():
		car.speed = minf(car.speed, sqrt(2 * Car.ACCEL * bus_stop.distance) + 8)
		distance = minf(distance, bus_stop.distance)
	var old: Vector2 = car.position
	var old_angle: float = car.rotation
	var old_offset: float = car.offset
	var obstructing_train: Node2D
	var stalled_on_crossing: bool = clearing and car.wait_seconds >= YIELD_AFTER
	var limit := -1.0
	if not car.turn.is_empty():
		var previous: float = car.turn.distance
		if car.kind == "bus" and car.turn.get("terminal", false) and not car.turn.served:
			var remaining: float = maxf(0, car.turn.stop_at - previous)
			car.speed = minf(car.speed, sqrt(2 * Car.ACCEL * remaining) + 8)
			distance = minf(car.speed * delta, remaining)
		car.turn.distance = minf(car.turn_curve.get_baked_length(), previous + distance)
		car.pose()
		if not clear_pose(car, car.position, car.rotation, old, old_angle, false, true):
			if stalled_on_crossing: obstructing_train = _crossing_obstacle(car.position, car.rotation, car, old, old_angle)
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
			if not car.way.is_empty() and car.way.has("taken"): car.way = {}
			bind_car(car)
			car.plan = {}
			car.pose()
	else:
		var edge: Dictionary = network.edges[car.edge]
		var trim := minf(full_trim, maxf(0, edge.length - car.progress))
		var stop: float = edge.length - trim
		# The limit only shortens this move or gates the junction against 8 and
		# trim, so closed groups beyond all three cannot change this step.
		limit = _crossing_limit(car, maxf(maxf(distance, trim), 8.0) + 1.0)
		if limit >= 0: distance = minf(distance, limit)
		var near: bool = car.progress >= edge.length - _approach_reach(trim)
		if near:
			waits_turn = _owned_by_another(car, node)
			if lead.is_empty() and not _owners.has(node) and (limit < 0 or limit > 8) and hold < HOLD_GIVE_WAY:
				_owners[node] = car
			if car.plan.is_empty(): car.plan = _plan(car, node, trim)
		# No red light and no unserved STOP lets anyone in, however patient.
		var admitted: bool = hold != HOLD_RULE and (passing or _owners.get(node) == car)
		if near and not admitted: distance = minf(distance, maxf(0, stop - car.progress))
		if car.plan.has("start_progress"):
			if not admitted or not lead.is_empty() or absf(car.progress - car.plan.start_progress) > 0.001:
				car.plan = {}
			else:
				stop = car.plan.start_progress
		if car.progress + distance >= stop and not car.plan.is_empty():
			# An early recovery starts before the line (`stop` rewritten above): judge a pedestrian
			# and a bus stop by the whole remaining approach to the original line, not by the pose.
			var room: float = maxf(0.0, edge.length - trim - car.progress) + 0.01
			var ready: bool = (
				lead.is_empty() and admitted
				and (pedestrian_limit < 0.0 or pedestrian_limit > room)
				and (ped_signal_limit < 0.0 or ped_signal_limit > room)
				and (bus_stop.is_empty() or float(bus_stop.distance) > room)
			)
			# The lane limit already prevented reaching a line within a closed
			# approach. From the line, the chosen turn has its own crossing checks.
			if ready and not _turn_blocked(car) and (clearing or not _entry_reserved(car.plan)):
				if _maneuver_clear(car, car.plan):
					car.progress = stop
					car.pose()
					car.turn = car.plan.duplicate(true)
					for key in ["angle", "node", "exit", "start_progress"]: car.turn.erase(key)
					car.turn["distance"] = 0.0
					car.turn_node = node
					# The turn uses up the wish for this lane, whichever exit it takes; marked rather
					# than dropped, so backing off a crossing keeps it.
					if not car.way.is_empty() and car.way.node == node and car.way.from == car.step_lane: car.way["taken"] = true
					car.turn_curve = Car.curve_from(car.turn.points)
					car.choice = _next_choice(car.choice)
				else:
					if car.plan.has("start_progress"): car.plan = {}
					distance = minf(distance, maxf(0, stop - car.progress))
					if distance <= 0.0001: car.speed = 0
			else:
				if car.plan.has("start_progress"): car.plan = {}
				distance = minf(distance, maxf(0, stop - car.progress))
		if car.turn.is_empty():
			var previous: float = car.progress
			car.progress = minf(stop, car.progress + distance)
			if car.pass_phase != 0: _update_lane(car, delta, edge)
			car.pose()
			var pose_ok := clear_pose(car, car.position, car.rotation, old, old_angle, car.progress > previous, true)
			if not pose_ok:
				if stalled_on_crossing: obstructing_train = _crossing_obstacle(car.position, car.rotation, car, old, old_angle)
				car.progress = previous
				car.offset = old_offset
				car.position = old
				car.rotation = old_angle
				car.speed = 0
	if car.kind in ["bus", RoadKind.TRUCK]:
		car.since_stop += old.distance_to(car.position)
		if car.since_stop > 80: car.last_stop = null
		if not bus_stop.is_empty() and car.turn.is_empty() and absf(car.offset - bus_stop.stop.dock_offset) < 0.1 and not clearing:
			car.waiting_stop = bus_stop.stop
			car.last_stop = bus_stop.stop
			car.since_stop = 0
			car.dwell_remaining = Car.STOP_SECONDS
			car.speed = 0
			if world.get("_helpers") != null:
				if car.kind == RoadKind.TRUCK: world._helpers.arrive_truck(car, bus_stop.stop)
				else: world._helpers.arrive_bus(car, bus_stop.stop)
	var stalled := old.distance_to(car.position) < 0.001
	car.waiting = stalled and not car.stopped
	var previous_wait: float = car.wait_seconds
	# A pause request takes effect after clearing the crossing, even when
	# reaching safety requires backing up first.
	car.wait_seconds = car.wait_seconds + delta if stalled and (car.waiting or clearing) else 0.0
	# A train held by a vehicle in the crossing can still block its way forward.
	# Retrace the approach until the block clears.
	if obstructing_train != null and not obstructing_train.is_stopped() and train_crossing_limit(obstructing_train) == 0:
		car.crossing_retreat = true
	if car.trying:
		# Standing again before that: a rule or a solid body holds it.
		if stalled and (had_turn or car.turn.is_empty()):
			if car.waiting and not car.crossing_retreat and car.turn.is_empty(): _free_exit(car)
			_end_patience(car)
			car.patience_from = car.position
			car.held = _solid_near(car)
		elif car.position.distance_squared_to(car.patience_from) >= PATIENCE_REACH * PATIENCE_REACH:
			car.trying = false
			car.held = false
			patience_count += 1
	car.patience_clock += delta
	if car.impatient: _drive_impatient(car, delta)
	if car.patience_clock >= ASK_SECONDS:
		car.patience_clock = 0.0
		_weigh_patience(car, lead, hold, waits_turn, clearing, pedestrian_limit, ped_signal_limit)
	# Keep total stall age; retry at most once per second rather than resetting
	# the age on every failed attempt and losing the evidence of a deadlock.
	if car.waiting and not car.crossing_retreat and car.turn.is_empty() and floori(car.wait_seconds) > floori(previous_wait): _free_exit(car)
	car.refresh_visual()


## Speed the vehicle may keep now: its own pace, slower on a rough track, in a bend
## and behind a slower vehicle in front.
func _cruise_speed(car: Node2D, lead: Dictionary) -> float:
	var maximum := _own_pace(car)
	if car.pass_phase >= 1 and car.pass_phase <= 3: maximum *= PASS_BOOST
	if (_step_forest or not _step_memo_live) and world._roads.rough_at(car.position): maximum *= ForestRoad.PACE
	if not car.turn.is_empty():
		maximum *= 0.75
		if not car.turn.get("terminal", false): maximum = minf(maximum, _turn_speed(car))
	elif car.edge >= 0:
		if not (opt_static_memo and _calm_edge(car.edge)): maximum = minf(maximum, _bend_speed(car))
		if not car.plan.is_empty(): maximum = minf(maximum, _plan_speed(car))
	if not lead.is_empty(): maximum = minf(maximum, _follow_speed(car, lead))
	return maximum


## The speed of this kind of vehicle at the pace chosen for it.
func _own_pace(car: Node2D) -> float:
	return (RoadKind.TRUCK_SPEED if car.kind == RoadKind.TRUCK else 65.0 if car.kind == "bus" else Car.MAX_SPEED) * car.speed_scale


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
	if opt_static_memo and _straight_within(car.edge, car.direction, from_at, to_at): return INF
	var first: Transform2D = network.lane_frame(car.edge, car.direction, from_at)
	var second: Transform2D = network.lane_frame(car.edge, car.direction, to_at)
	return _corner_speed(absf(angle_difference(first.x.angle(), second.x.angle())), to_at - from_at)


## Whether the drawn road turns so little, all bends together, that the headings of its lane between
## these two places cannot differ by the 0.02 rad from which _corner_speed slows a car: a heading is
## the direction of a chord, so it lies among the directions of the pieces under that chord.
func _straight_within(edge_id: int, direction: int, from_at: float, to_at: float) -> bool:
	var network = world._roads.network
	if _turns_serial != network.serial: _measure_road_turns()
	return _turns_little(network.edges[edge_id], direction, from_at, to_at)


## Whether _bend_speed has nothing to say anywhere on this edge, in either direction.
func _calm_edge(edge_id: int) -> bool:
	if _turns_serial != world._roads.network.serial: _measure_road_turns()
	return edge_id < _calm_edges.size() and _calm_edges[edge_id] == 1


func _turns_little(edge: Dictionary, direction: int, from_at: float, to_at: float) -> bool:
	var network = world._roads.network
	var turns: Array = _road_turns[edge.road]
	if turns.is_empty(): return false
	var reach: float = network.HEADING_REACH + 2.0
	var low: float = (edge.start + from_at if direction > 0 else edge.end - to_at) - reach
	var high: float = (edge.start + to_at if direction > 0 else edge.end - from_at) + reach
	# The heading runs on over the seam of a closed road, whose own turn is not measured.
	if turns[2] and (low < 0.0 or high > turns[3]): return false
	var places: PackedFloat32Array = turns[0]
	if places.is_empty(): return true
	var sums: PackedFloat32Array = turns[1]
	return sums[places.bsearch(high, false)] - sums[places.bsearch(low)] < 0.015


## Per road [places of its corners, turning before each of them and in all, closed, length], or []
## where the baked curve does not keep the offsets of the drawn line.
func _measure_road_turns() -> void:
	var network = world._roads.network
	_turns_serial = network.serial
	_road_turns.clear()
	for road in network.curves.size():
		if absf(network.curves[road].get_baked_length() - network.road_lengths[road]) > 0.5:
			_road_turns.append([])
			continue
		var places := PackedFloat32Array()
		var sums := PackedFloat32Array([0.0])
		var before := Vector2.ZERO
		for id in network.road_segments[road]:
			var segment: Dictionary = network.segments[id]
			var way: Vector2 = segment.b - segment.a
			if before != Vector2.ZERO:
				var turn := absf(before.angle_to(way))
				if turn > 0.0:
					places.append(segment.start)
					sums.append(sums[-1] + turn)
			before = way
		_road_turns.append([places, sums, network.closed_roads[road] == 1, network.road_lengths[road]])
	_calm_edges.resize(network.edges.size())
	for id in network.edges.size(): _calm_edges[id] = 1 if _turns_little(network.edges[id], 1, 0.0, network.edges[id].length) else 0


## The turn the car is driving through, by its sharpness as a whole and by the
## sharpest place still ahead. Its limits are worked out once, for the whole curve.
func _turn_speed(car: Node2D) -> float:
	if car.turn_curve == null: return INF
	if car.turn_paces_of != car.turn_curve:
		car.turn_paces_of = car.turn_curve
		car.turn_paces = _turn_paces(car.turn_curve)
	var paces: PackedFloat32Array = car.turn_paces
	var at := maxf(0.0, car.turn.distance)
	var piece := mini(int(at / TURN_STEP), paces.size() - 1)
	if piece == paces.size() - 1: return paces[piece]
	var next := paces[piece + 1]
	return minf(paces[piece], sqrt(next * next + 2.0 * TURN_BRAKE * maxf(0.0, (piece + 1) * TURN_STEP - at)))


## The speed limit on each TURN_STEP of a turn: low enough for the bend over the next
## TURN_LOOK and to brake in time for every sharper place further on.
func _turn_paces(curve: Curve2D) -> PackedFloat32Array:
	var length := curve.get_baked_length()
	var pieces := maxi(1, ceili(length / TURN_STEP))
	var headings := PackedFloat32Array()
	for i in pieces + 1: headings.append(curve.sample_baked_with_rotation(minf(length, i * TURN_STEP)).get_rotation())
	var whole := _corner_speed(absf(angle_difference(headings[0], headings[pieces])), length)
	var window := int(TURN_LOOK / TURN_STEP)
	var result := PackedFloat32Array()
	result.resize(pieces)
	var after := INF
	for i in range(pieces - 1, -1, -1):
		var to := mini(pieces, i + window)
		var span := minf(length, to * TURN_STEP) - i * TURN_STEP
		var pace := whole
		# A last scrap of the curve is too short to tell its bend from.
		if span >= 1.0: pace = minf(pace, _peak_speed(absf(angle_difference(headings[i], headings[to])), span, 0.0))
		if after < INF: pace = minf(pace, sqrt(after * after + 2.0 * TURN_BRAKE * TURN_STEP))
		result[i] = pace
		after = pace
	return result


## The speed now from which a place this sharp, `distance` ahead, is still taken calmly.
static func _peak_speed(angle: float, length: float, distance: float) -> float:
	if angle < 0.02: return INF
	var peak := maxf(MIN_PEAK_SPEED, sqrt(PEAK_LATERAL * length / angle))
	return sqrt(peak * peak + 2.0 * TURN_BRAKE * distance)


## Slows down before a planned junction turn so the car enters it at turning speed.
func _plan_speed(car: Node2D) -> float:
	if not car.plan.has("points") or car.plan.points.size() != 4: return INF
	if car.plan_pace_of != car.plan.points:
		car.plan_pace_of = car.plan.points
		car.plan_pace = _plan_pace(car.plan.points)
	var turn: float = car.plan_pace
	if turn == INF: return INF
	var network = world._roads.network
	var edge: Dictionary = network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	var remaining := maxf(0.0, edge.length - _trim(car.edge, node) - car.progress)
	return sqrt(turn * turn + 2.0 * Car.ACCEL * 0.4 * remaining)


## The speed to enter a turn with: the one for the whole of it, or less when its
## sharpest place comes too soon to brake for it inside.
func _plan_pace(points: PackedVector2Array) -> float:
	var angle := absf((points[1] - points[0]).angle_to(points[3] - points[2]))
	var result := _corner_speed(angle, points[0].distance_to(points[3]) * 1.15)
	var before := points[0]
	var heading := points[1] - points[0]
	var distance := 0.0
	for i in range(1, 9):
		var t := i / 8.0
		var point := points[0].bezier_interpolate(points[1], points[2], points[3], t)
		var next := points[0].bezier_derivative(points[1], points[2], points[3], t)
		var span := before.distance_to(point)
		if span > 0.1: result = minf(result, _peak_speed(absf(heading.angle_to(next)), span, distance))
		distance += span
		before = point
		heading = next
	return result


## The smallest radius of a cubic turn from `a` to `d`, or 0 once it is known to be below
## `at_least`. The ends, where a turn is mostly the sharpest, are looked at first.
static func _least_radius(a: Vector2, b: Vector2, c: Vector2, d: Vector2, at_least := 0.0) -> float:
	var from := (b - a) * 3.0
	var middle := (c - b) * 3.0
	var to := (d - c) * 3.0
	var sharpest := 0.0
	var allowed := 1.0 / at_least if at_least > 0.0 else INF
	for i in 21:
		var t := (i / 2 if i % 2 == 0 else 20 - i / 2) / 20.0
		var u := 1.0 - t
		var first := from * (u * u) + middle * (2.0 * u * t) + to * (t * t)
		var second := ((middle - from) * u + (to - middle) * t) * 2.0
		var square := first.length_squared()
		sharpest = maxf(sharpest, absf(first.cross(second)) / maxf(square * sqrt(square), 0.001))
		if sharpest > allowed: return 0.0
	return 1.0 / maxf(sharpest, 0.0001)


## Handle lengths (x at the start, y at the end) that leave a wide smallest radius, for a
## turn whose usual ones, `handles`, would bend it almost into a corner: first nine
## lengths far apart, then those around the best of them.
static func _round_handles(from: Vector2, heading: Vector2, to: Vector2, leaving: Vector2, handles: Vector2) -> Vector2:
	var best := _least_radius(from, from + heading * handles.x, to - leaving * handles.y, to)
	if best >= ROUND_ENOUGH: return handles
	var result := handles
	var unit := from.distance_to(to) * 0.15
	var middle := Vector2i.ZERO
	for i in [4, 2, 6]:
		for k in [4, 2, 6]:
			var tried := Vector2(i, k) * unit
			var radius := _least_radius(from, from + heading * tried.x, to - leaving * tried.y, to, best)
			if radius <= best: continue
			best = radius
			result = tried
			middle = Vector2i(i, k)
	if middle == Vector2i.ZERO: return result
	for i in range(middle.x - 1, middle.x + 2):
		for k in range(middle.y - 1, middle.y + 2):
			if (i == middle.x and k == middle.y) or i > 6 or k > 6: continue
			var tried := Vector2(i, k) * unit
			var radius := _least_radius(from, from + heading * tried.x, to - leaving * tried.y, to, best)
			if radius <= best: continue
			best = radius
			result = tried
	return result


## The nearest vehicle in front in the same lane: {"car", "distance"} (between
## centres along the lane), or {}.
func _leader(car: Node2D, ignore: Array = _EMPTY) -> Dictionary:
	if _lead_active: return _leader_indexed(car, ignore)
	_leader_result.clear()
	var other_best: Node2D = null
	var nearest := LEAD_REACH
	Stats.leader_visits += world._cars.size()
	for other in world._cars:
		if other == car or other.free_drive or other.road < 0 or other.edge != car.edge or other.direction != car.direction or not other.turn.is_empty(): continue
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
	_lead_active = true
	for i in world._cars.size():
		var car = world._cars[i]
		car.sim_slot = i
		car.lead_key = -1
		_index_lead_car(car)


func _clear_lead_index() -> void:
	_lead_active = false
	_lead_buckets.clear()


func _index_lead_car(car: Node2D) -> void:
	var key := -1
	if car.road >= 0 and car.edge >= 0 and car.turn.is_empty() and car.lane_mix > -0.6: key = car.edge * 2 + (1 if car.direction > 0 else 0)
	var old: int = car.lead_key
	if old == key: return
	if old >= 0:
		var bucket: Array = _lead_buckets[old]
		bucket.erase(car)
		if bucket.is_empty(): _lead_buckets.erase(old)
	if key >= 0:
		if not _lead_buckets.has(key): _lead_buckets[key] = []
		_lead_buckets[key].append(car)
	car.lead_key = key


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
	if other.kind in RoadKind.LONG and other.loading_holds > 0: return false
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


## For a car outside the traffic (Free Drive): how far before `node` the middle of
## a vehicle waits on this edge.
func stop_line_trim(edge_id: int, node: int) -> float:
	return _trim(edge_id, node)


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
## when every exit is such a stub the vehicle keeps them all. The way back is that of
## the vehicle's own lane unless another incoming lane is named.
func _exit_ports(car: Node2D, node: int, edge_id := -1, direction := 0) -> Array:
	if edge_id < 0:
		edge_id = car.edge
		direction = car.direction
	var network = world._roads.network
	var ports: Array = network.nodes[node].ports.filter(func(port): return port.edge != edge_id or port.direction != -direction)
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
	var named := forced_port
	if named.is_empty() and exit_index < 0 and not car.way.is_empty(): named = _wished_port(car, node, ports)
	var port: Dictionary = named if not named.is_empty() else (_drawn_port(car.choice, ports) if exit_index < 0 else ports[exit_index])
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
	# A recovery starts elsewhere than from the line and wants the tightest way out.
	if not dead_end and bend_scale == 1.0 and is_equal_approx(trim, _trim(car.edge, node)):
		if network.serial != _round_serial:
			_round_serial = network.serial
			_round_cache.clear()
		var key := Vector2i(car.edge * 2 + (1 if car.direction > 0 else 0), port.edge * 2 + (1 if port.direction > 0 else 0))
		if not _round_cache.has(key): _round_cache[key] = _round_handles(start.position, start.direction, end.position, end.direction, Vector2(r0, r1))
		var handles: Vector2 = _round_cache[key]
		r0 = handles.x
		r1 = handles.y
	return {"road": target.road, "offset": target.start + outgoing if port.direction > 0 else target.end - outgoing, "direction": port.direction,
		"points": PackedVector2Array([start.position, start.position + start.direction * r0, end.position - end.direction * r1, end.position]), "angle": end.direction.angle(),
		"node": node, "exit": port.edge * 2 + (1 if port.direction < 0 else 0)}


func clear_pose(car: Node2D, point: Vector2, angle: float, previous := Vector2(INF, INF), previous_angle := INF, allow_lane_pass := false, allow_close_escape := false) -> bool:
	if not previous.is_finite(): previous = car.position if car != null else point
	if not is_finite(previous_angle): previous_angle = car.rotation if car != null else angle
	var gap := TURN_GAP if car != null and not car.turn.is_empty() else GAP
	if car != null and idx_candidates and _using_spacing_grid:
		# What clear_cars does with a grid, one call less for the pose every moving car asks about.
		var listed := _listed(car)
		var own_half: float = car.body_half_length() - 8
		if not _clear_cars_grid(car, point, angle, gap, previous, previous_angle, true, listed, own_half, pow(own_half + Car.BUS_HALF_LENGTH - 8 + gap, 2), allow_lane_pass, allow_close_escape, Vector2(INF, INF), INF, car.impatient and listed): return false
	elif not clear_cars(car, point, angle, gap, previous, previous_angle, true, allow_lane_pass, allow_close_escape): return false
	# What _crossing_clear answers far from every crossing.
	if opt_crossing_queries and _zone_ok and car != null and not car.impatient and _index_ok() and not _disk_cells.has(floori(point.x * CROSSING_CELL_INV) * CROSSING_CELL_ROW + floori(point.y * CROSSING_CELL_INV)): return true
	if car != null and not car.impatient: return _crossing_obstacle(point, angle, car, previous, previous_angle) == null
	return _crossing_clear(point, angle, car, previous, previous_angle)


func terminal_for(road: int, direction: int):
	for feature in world._features:
		if feature.kind == "bus_terminal" and feature.road == road and feature.direction == direction: return feature
	return null


func _next_bus_stop(car: Node2D) -> Dictionary:
	return _next_stop_in(car, _stops)


func _next_warehouse(car: Node2D) -> Dictionary:
	return _next_stop_in(car, _warehouses)


func _next_stop_in(car: Node2D, list: Array) -> Dictionary:
	var result: Dictionary = {}
	var best := INF
	var edge: Dictionary = world._roads.network.edges[car.edge]
	for stop in list:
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
	if _axes_cross(a, b, c, d): return 0.0
	var gap := minf(Geometry2D.get_closest_point_to_segment(a, c, d).distance_to(a), Geometry2D.get_closest_point_to_segment(b, c, d).distance_to(b))
	return minf(gap, minf(Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c), Geometry2D.get_closest_point_to_segment(d, a, b).distance_to(d)))


## Whether two body axes cross. For two axes almost in one line, like those of vehicles
## queued on a straight road, the engine may name a point far from the second one.
static func _axes_cross(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var hit = Geometry2D.segment_intersects_segment(a, b, c, d)
	return hit != null and Geometry2D.get_closest_point_to_segment(hit, c, d).distance_squared_to(hit) < 0.01


## Compatibility alias for tests/tools.
func _capsule_gap(point: Vector2, angle: float, other_point: Vector2, other_angle: float, own_half := 8.0, other_half := 8.0) -> float:
	return capsule_gap(point, angle, other_point, other_angle, own_half, other_half)


func clear_cars(car: Node2D, point: Vector2, angle: float, spacing: float, previous: Vector2, previous_angle: float, ignore_oncoming := true, allow_lane_pass := false, allow_close_escape := false, close_previous := Vector2(INF, INF), close_previous_angle := INF) -> bool:
	var is_new: bool = car == null or not _listed(car)
	# An impatient car sees only what it may not drive through.
	var skip_bodies: bool = car != null and car.impatient and not is_new
	# Each capsule axis reaches eight units from its centre. Far bodies
	# cannot violate spacing; turning-path reservations still need checking.
	var own_half: float = car.body_half_length() - 8 if car != null else 8
	# Upper bound of the spacing test below, so far cars cost one comparison.
	var near_sq := pow(own_half + Car.BUS_HALF_LENGTH - 8 + spacing, 2)
	if idx_candidates and _using_spacing_grid: return _clear_cars_grid(car, point, angle, spacing, previous, previous_angle, ignore_oncoming, not is_new, own_half, near_sq, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle, skip_bodies)
	var candidates: Array = _spacing_candidates(point, sqrt(near_sq)) if _using_spacing_grid else world._cars
	Stats.car_queries += 1
	Stats.car_candidates += candidates.size()
	for other in candidates:
		if other == car or _detached(other): continue
		if ignore_oncoming and _oncoming(car, other): continue
		if skip_bodies and _drives_through(car, other, spacing, previous, previous_angle): continue
		var distance_sq := point.distance_squared_to(other.position)
		if distance_sq < near_sq:
			var same_lane: bool = car != null and car.turn.is_empty() and car.edge >= 0 and other.edge == car.edge and other.direction == car.direction
			var required := minf(spacing, TURN_GAP) if not other.turn.is_empty() and not same_lane else spacing
			if distance_sq < pow(own_half + other.body_half_length() - 8 + required, 2):
				Stats.car_exact += 1
				var gap := _car_gap(point, angle, other, car)
				# Older saves, or a car backing out of a lot, can sit inside the spacing.
				# Permit separating motion, never closing in.
				if gap < required and not (not is_new and _leaving_turn_exit(car, other, point, previous)) and _spacing_blocks(car, other, gap, required, previous, previous_angle, is_new, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle): return false
		if not other.turn.is_empty() and (is_new or point.distance_squared_to(previous) > 0.000001 or absf(angle_difference(angle, previous_angle)) > 0.0001):
			if _turn_reservation_blocks(car, other, point, angle, previous, previous_angle, own_half, is_new, allow_lane_pass): return false
	return true


## Whether the car is in the car list, looked for first at the place it had there in the last step.
func _listed(car: Node2D) -> bool:
	var cars: Array = _step_cars if _step_memo_live else world._cars
	var slot: int = car.sim_slot
	return (slot < cars.size() and cars[slot] == car) or car in cars


## Whether an impatient car may ignore `other`: a vehicle that is neither solid
## nor held by the child's stop, or one it already overlaps (it may always leave).
func _drives_through(car: Node2D, other: Node2D, spacing: float, previous: Vector2, previous_angle: float) -> bool:
	if not _is_hard_body(other) and not other.held: return true
	var limit := minf(spacing, TURN_GAP)
	var reach: float = car.body_half_length() + other.body_half_length() - 16.0 + limit
	return previous.distance_squared_to(other.position) < reach * reach and _car_gap(previous, previous_angle, other, car) < limit


## Compatibility alias for tests/tools.
func _clear_cars(car: Node2D, point: Vector2, angle: float, spacing: float, previous: Vector2, previous_angle: float, ignore_oncoming := true, allow_lane_pass := false, allow_close_escape := false, close_previous := Vector2(INF, INF), close_previous_angle := INF) -> bool:
	return clear_cars(car, point, angle, spacing, previous, previous_angle, ignore_oncoming, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle)


## The same test as the loop in _clear_cars: first the bodies in the cells around the
## point, then what the turning cars reserve, without building a set of candidates and
## without asking the list of cars again for every candidate.
func _clear_cars_grid(car: Node2D, point: Vector2, angle: float, spacing: float, previous: Vector2, previous_angle: float, ignore_oncoming: bool, listed: bool, own_half: float, near_sq: float, allow_lane_pass := false, allow_close_escape := false, close_previous := Vector2(INF, INF), close_previous_angle := INF, skip_bodies := false) -> bool:
	var radius := sqrt(near_sq)
	var low := Vector2i(((point - Vector2.ONE * radius) / SPACING_CELL).floor())
	var high := Vector2i(((point + Vector2.ONE * radius) / SPACING_CELL).floor())
	var is_new := not listed
	var check_oncoming: bool = ignore_oncoming and listed and car.turn.is_empty() and car.edge >= 0 and car.lane_mix > 0.9
	Stats.car_queries += 1
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell = _spacing_grid.get(Vector2i(x, y))
			if cell == null: continue
			Stats.car_candidates += cell.size()
			for other in cell:
				if other == car: continue
				var distance_sq := point.distance_squared_to(other.position)
				# near_sq bounds the spacing test, so nothing more is asked about a far body.
				if distance_sq >= near_sq: continue
				# _detached(other), inline: a car a road erase left off the road is no obstacle.
				if other.free_drive or (other.road < 0 and other.parked_lot == null): continue
				var other_turning: bool = not other.turn.is_empty()
				if check_oncoming and not other_turning and car.road == other.road and absf(car.offset - other.offset) < ONCOMING_REACH and car.direction != other.direction and other.lane_mix > 0.9: continue
				if skip_bodies and _drives_through(car, other, spacing, previous, previous_angle): continue
				var same_lane: bool = car != null and car.turn.is_empty() and car.edge >= 0 and other.edge == car.edge and other.direction == car.direction
				var required := minf(spacing, TURN_GAP) if other_turning and not same_lane else spacing
				if distance_sq < pow(own_half + other.body_half_length() - 8 + required, 2):
					Stats.car_exact += 1
					var gap := _car_gap(point, angle, other, car)
					if gap < required and not (not is_new and _leaving_turn_exit(car, other, point, previous)) and _spacing_blocks(car, other, gap, required, previous, previous_angle, is_new, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle): return false
	if _turning_cars.is_empty() or not (is_new or point.distance_squared_to(previous) > 0.000001 or absf(angle_difference(angle, previous_angle)) > 0.0001): return true
	# A turning car reserves the rest of its curve as well, however far its body is.
	for other in _turning_cars:
		if other == car: continue
		# Beyond that reach _remaining_gap answers INF: nothing to block. (Its slack leaves a
		# distance at the very edge to the full test.)
		var reach: float = _turning_cars[other] + own_half
		if point.distance_squared_to(other.position) > reach * reach: continue
		if other.turn.is_empty() or _detached(other): continue
		if skip_bodies and _drives_through(car, other, spacing, previous, previous_angle): continue
		if _turn_reservation_blocks(car, other, point, angle, previous, previous_angle, own_half, is_new, allow_lane_pass): return false
	return true


## Solid even to an impatient vehicle: stopped by the child, or boarding.
## A Free Drive car is never solid: AI traffic behaves as if it were absent.
static func _is_hard_body(other: Node2D) -> bool:
	return not other.free_drive and (other.stopped or other.dwell_remaining > 0.0 or other.loading_holds > 0)


## A solid vehicle close enough to be what the car is waiting for.
func _solid_near(car: Node2D) -> bool:
	return world._cars.any(func(other): return other != car and not _detached(other) and _is_hard_body(other) and car.position.distance_squared_to(other.position) < CHILD_HOLD_REACH * CHILD_HOLD_REACH)


func _end_patience(car: Node2D) -> void:
	if car.impatient: patience_max_seconds = maxf(patience_max_seconds, car.patience_wait)
	car.impatient = false
	car.trying = false
	car.held = false
	car.patience_wait = 0.0
	car.patience_from = Vector2.INF
	car.patience_clock = 0.0


## A vehicle behind a leader waits with it (not on the rails), and a rule holds it
## as long as it lasts. Whatever else keeps it standing, named or not, patience ends.
func _weigh_patience(car: Node2D, lead: Dictionary, hold: int, waits_turn: bool, clearing: bool, pedestrian_limit: float, ped_signal_limit: float) -> void:
	var queued := not clearing and not lead.is_empty()
	var standing: bool = car.position.distance_squared_to(car.patience_from) < PATIENCE_REACH * PATIENCE_REACH
	# A queue passes the child's stop down, however long it is. Without one the mark
	# lasts only while the car stands where it got it, near a solid vehicle.
	if queued: car.held = _is_hard_body(lead.car) or lead.car.held
	elif car.held: car.held = standing and _solid_near(car)
	if car.impatient: return
	if not standing: car.patience_from = car.position
	if not standing or queued or not patience_enabled or _held_by_rule(car, hold, pedestrian_limit, ped_signal_limit):
		car.patience_wait = 0.0
		return
	# A junction that is being served will get to the car: patience runs slowly.
	car.patience_wait += ASK_SECONDS * (TURN_SHARE if waits_turn or hold == HOLD_GIVE_WAY else 1.0)
	if car.patience_wait >= PATIENCE_SECONDS:
		car.trying = true
		car.patience_wait = 0.0
		car.patience_from = car.position


## Whether another vehicle holds the junction. One that has stood for
## PATIENCE_SECONDS loses it to whoever has waited longer; a moving one keeps it.
func _owned_by_another(car: Node2D, node: int) -> bool:
	var owner = _owners.get(node)
	if owner == null or owner == car: return false
	if is_instance_valid(owner) and (_is_hard_body(owner) or owner.held or owner.wait_seconds < PATIENCE_SECONDS or car.wait_seconds <= owner.wait_seconds): return true
	_owners.erase(node)
	return false


## One substep of an impatient car. After its trial it calms down as soon as it is
## out of its turn and overlaps nobody but oncoming vehicles.
func _drive_impatient(car: Node2D, delta: float) -> void:
	car.patience_wait += delta
	patience_total_seconds += delta
	if car.trying or not car.turn.is_empty(): return
	for other in world._cars:
		if other == car or _detached(other) or _oncoming(car, other): continue
		var required := TURN_GAP if not other.turn.is_empty() else GAP
		var reach: float = car.body_half_length() + other.body_half_length() - 16.0 + required
		if car.position.distance_squared_to(other.position) < reach * reach and _car_gap(car.position, car.rotation, other, car) < required: return
	_end_patience(car)


## Whether a rule or the child holds the standing car: a zebra, a closed gate, a
## red light, a STOP whose clock runs, or a junction the child holds.
func _held_by_rule(car: Node2D, hold: int, pedestrian_limit: float, ped_signal_limit: float) -> bool:
	if (pedestrian_limit >= 0.0 and pedestrian_limit <= RULE_SOON) or (ped_signal_limit >= 0.0 and ped_signal_limit <= RULE_SOON): return true
	if not car.turn.is_empty() or car.edge < 0: return false
	if _crossing_limit(car, RULE_SOON, false) >= 0.0: return true
	var edge: Dictionary = world._roads.network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	var owner = _owners.get(node)
	if owner != null and owner != car and is_instance_valid(owner) and (_is_hard_body(owner) or owner.held): return true
	var stop := _stop_pending_here(car, node)
	if stop and car.stop_since >= 0.0: return true
	if edge.length - _trim(car.edge, node) - car.progress > RULE_SOON: return false
	return (hold == HOLD_RULE and not stop) or (not car.plan.is_empty() and _turn_blocked(car, {}, false))


func _stop_pending_here(car: Node2D, node: int) -> bool:
	var sign = _sign_at(node)
	return sign != null and sign.stop and not sign.keys.has(car.edge * 2 + (1 if car.direction > 0 else 0)) and not car.stop_done


## Purges all tracking state referencing a car that is leaving traffic (deleted
## or orphaned off-road).
func forget_car(car: Node2D) -> void:
	if car == null: return
	_end_pass(car)
	_end_patience(car)
	car.way = {}
	for node in _owners.keys():
		if _owners[node] == car: _owners.erase(node)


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
		car.grid_cell = NO_CELL
		if _detached(car): continue
		var cell := Vector2i((car.position / SPACING_CELL).floor())
		var bucket = _spacing_grid.get(cell)
		if bucket == null: _spacing_grid[cell] = [car]
		else: bucket.append(car)
		car.grid_cell = cell
		if not car.turn.is_empty(): _turning_cars[car] = _turn_reach(car)


func _clear_spacing_grid() -> void:
	_using_spacing_grid = false
	_spacing_grid.clear()
	_turning_cars.clear()


## A car that a road erase left off the road (no road, no parking lot) is not an obstacle; the
## parked and the leaving cars keep their lot and still count. A Free Drive car
## is detached by definition, whatever lane fields it still carries mid-handback.
static func _detached(other: Node2D) -> bool:
	return other.free_drive or (other.road < 0 and other.parked_lot == null)


func _index_spacing_car(car: Node2D) -> void:
	var cell := Vector2i((car.position / SPACING_CELL).floor())
	var old: Vector2i = car.grid_cell
	if old != cell:
		if old != NO_CELL:
			_spacing_grid[old].erase(car)
			if _spacing_grid[old].is_empty(): _spacing_grid.erase(old)
		if not _spacing_grid.has(cell): _spacing_grid[cell] = []
		_spacing_grid[cell].append(car)
		car.grid_cell = cell
	if car.turn.is_empty(): _turning_cars.erase(car)
	else: _turning_cars[car] = _turn_reach(car)


## How far from a turning car the rest of its turn can still matter, a little rounded up (see
## _remaining_gap), without the half length of the car that asks.
func _turn_reach(car: Node2D) -> float:
	return car.turn_curve.get_baked_length() - car.turn.distance + car.body_half_length() - 8 + TURN_GAP + 2 + 0.01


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


func _maneuver_clear(car: Node2D, plan: Dictionary) -> bool:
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
					if not clear_cars(car, between.origin, between.get_rotation(), TURN_GAP + 1, car.position, car.rotation, false, false, true, previous, previous_angle): return false
					if not _crossing_clear(between.origin, between.get_rotation(), car, car.position, INF, plan.get("road", -1)): return false
					previous = between.origin
					previous_angle = between.get_rotation()
		if i != 0 or at.origin.distance_squared_to(previous) >= 0.000001 or absf(angle_difference(rotation, previous_angle)) >= 0.0001:
			if not clear_cars(car, at.origin, rotation, TURN_GAP + 1, car.position, car.rotation, false, false, true, previous, previous_angle): return false
			if not _crossing_clear(at.origin, rotation, car, car.position, INF, plan.get("road", -1)): return false
			previous = at.origin
			previous_angle = rotation
		previous_s = s
		sample_angle = rotation
	return true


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
	if early:
		if not car.waiting or car.wait_seconds < YIELD_AFTER or car.progress < edge.length - _approach_reach(trim) or stop - car.progress > 16.0: return
		var sign = _sign_at(node)
		var lane_key: int = car.edge * 2 + (1 if car.direction > 0 else 0)
		if sign != null and sign.stop and not sign.keys.has(lane_key) and not car.stop_done: return
	if before_line:
		if not _leader(car).is_empty(): return
		if not _pedestrian_by_road.is_empty() and _pedestrian_limit(car, stop - car.progress + 1.0) >= 0.0: return
		if _crossing_limit(car, stop - car.progress + 1.0) >= 0.0: return
		trim = edge.length - car.progress
	var owner = _owners.get(node)
	var yielding: bool = owner != car
	if yielding:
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
			if (sign.stop and not car.stop_done) or _right_of_way(car, node) == 1: return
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
				if yielding: _owners[node] = car
				if before_line:
					plan["start_progress"] = car.progress
				car.plan = plan
				return 1
		return result
	# A wished exit is the only one tried, so a blocked one means waiting. On the rails
	# any exit will do.
	if not car.way.is_empty():
		var wished := _wished_port(car, node, _exit_ports(car, node))
		if not wished.is_empty() and not on_crossing(car):
			try_ports.call([wished], false)
			return
	var roomy_result: int = try_ports.call(_exit_ports(car, node), true)
	if roomy_result == 1: return
	# No roomy exit clears, and the car's own drawn exit is the blocked one (its
	# curve fails body clearance; crossing-blocked exits were already skipped
	# above): after a long wait a car (never a bus, whose tail would swing
	# through the junction while turning round in a short stub, see `_stub_holds`)
	# may clear the junction into such a stub and turn round there once the
	# junction is empty (Town seed 202612143).
	if roomy_result == 2 and car.kind == "car" and car.wait_seconds >= PRIORITY_GIVE_UP:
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
## the junction and able to use its right of way. At a signalized junction
## only arms of the green phase count, and also a vehicle turning left
## whose path geometrically conflicts with `car`'s on a skewed pair: two
## such left-turners still need a winner between them (see
## `_signal_right_of_way`), while at a straight opposite pair they pass
## side by side and neither counts as oncoming through traffic.
func _oncoming_through(car: Node2D, node: int, arms: Dictionary) -> bool:
	var keys: PackedInt32Array = arms.keys
	var own := keys.find(car.edge * 2 + (1 if car.direction > 0 else 0))
	if own < 0: return false
	var heading: Vector2 = -arms.axes[own]
	var sign = _sign_at(node)
	var edges: Array = world._roads.network.edges
	var signalized: bool = world._roads.signal_nodes.has(node)
	var info: Dictionary = world._roads.signal_nodes.get(node, {})
	for i in keys.size():
		if signalized:
			if i == own or not _signal_green_arm(node, i): continue
			if int(info.arm_group[i]) != int(info.arm_group[own]): continue
		elif not _is_ahead(own, i, heading, arms, sign, node): continue
		var length: float = edges[keys[i] >> 1].length
		var other := _lead_incoming(keys[i], length)
		if other == null or other == car: continue
		if _turn_side(other, node, arms) >= 0: return true
		if signalized and _paths_conflict(own, _exit_arm(car, node), i, _exit_arm(other, node), arms): return true
	return false


# --- Right of way at junctions ------------------------------------------------

## What the junction ahead asks of a vehicle on a road edge: nothing (no junction
## of three or more roads within PRIORITY_REACH), it already holds it, it may take
## it, another vehicle holds it, or it gives way to one from its right. Also keeps
## the vehicle's own right-of-way state, which the other drivers read.
func _junction_hold(car: Node2D, first_in_lane: bool) -> int:
	var hold := _junction_state(car, first_in_lane)
	car.junction_held = hold >= HOLD_OWNED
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
	if not car.impatient and _owned_by_another(car, node):
		# A side road counts its wait while the main road holds the junction as
		# well, or a steady stream would never let it reach SIGN_GIVE_UP.
		if sign != null and first_in_lane and car.priority_since < 0.0 and not sign.keys.has(car.edge * 2 + (1 if car.direction > 0 else 0)): car.priority_since = _sim_time
		# So does a vehicle turning left across oncoming traffic: otherwise, with
		# the oncoming stream taking the junction one after another, whether it
		# ever starts its wait would depend on the order cars move in.
		if first_in_lane and car.priority_since < 0.0 and left_turn_rule and _turn_side(car, node, _arms(node)) < 0 and _right_of_way(car, node) != 0: car.priority_since = _sim_time
		return HOLD_RULE if stopping else HOLD_OWNED
	# Only the first vehicle at the line counts its wait; a queue behind it does
	# not collect patience to jump the right of way later.
	if not first_in_lane:
		car.priority_since = -1.0
		car.won_since = -1.0
	var answer := _right_of_way(car, node)
	if answer != 0 and first_in_lane and car.priority_since < 0.0: car.priority_since = _sim_time
	return HOLD_RULE if stopping else (HOLD_GIVE_WAY if answer == 1 else HOLD_FREE)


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
				# At a signalized junction on green there is no right-hand or main-road
				# rule - only oncoming traffic, checked above - so a signalized
				# left-turner is never held back here by its own oncoming answer
				# (which reads this very winner and would block it until the
				# give-up time, by when the yellow may already reset its wait).
				if not signalized and _right_of_way(other, node, true) == 1: continue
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
	if not car.way.is_empty():
		var wished := _wished_port(car, node, exits)
		if not wished.is_empty(): return ports.find(wished)
	return ports.find(_drawn_port(car.choice, exits))


## The exit a vehicle in choice state `choice` draws among `ports` (in `_exit_ports` order):
## one equally likely draw per junction, stable while waiting. The saved state keeps
## undo/reload reproducible; each new car starts independently.
func _drawn_port(choice: int, ports: Array) -> Dictionary:
	_exit_draw.seed = choice
	return ports[_exit_draw.randi_range(0, ports.size() - 1)]


## The choice state after one more turn. It is mixed: incrementing at every turn traps
## cars in the same two exits after a dead-end round trip.
static func _next_choice(choice: int) -> int:
	return (choice * 48271 + 1) % 2147483647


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
## leader index buckets only; waiting traffic triggers an early switch at
## MIN_GREEN, and the phases also cycle automatically at MAX_GREEN even
## when nobody waits, so round-robin bounds every wait. Nothing changes
## while the traffic is paused (step returns).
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
		var prev_phase := int(st.get("phase", 0))
		var phase := prev_phase
		if phase < 0 or phase >= group_count:
			phase = 0
			st.phase = 0
		var prev_state := int(st.get("state", TrafficLights.STATE_GREEN))
		var prev_next := int(st.get("next_phase", phase))
		var elapsed := float(st.get("elapsed", 0.0))
		_prune_ped_demand(node)
		# Demand can move the outcome only in GREEN, and a switch there
		# needs elapsed >= MIN_GREEN with conflict_wait >= GAP_SWITCH
		# (or MAX_GREEN): evaluating from MIN_GREEN - GAP_SWITCH - 0.3 s
		# (a margin of several substeps, more than the largest 1/20 s
		# step) accumulates the same GAP_SWITCH by MIN_GREEN. Outside,
		# conflict_wait restarts at 0, as on green entry. A waiting
		# pedestrian demands every conflicting group (anti-starvation
		# within MAX_GREEN).
		var demand: Array = []
		var conflict := false
		var conflict_wait := 0.0
		if prev_state == TrafficLights.STATE_GREEN and elapsed >= TrafficLights.MIN_GREEN - TrafficLights.GAP_SWITCH - 0.3:
			demand = _signal_demand(info)
			if _ped_demand.has(node) and _ped_demand[node].has(phase):
				for g in group_count:
					if g != phase: demand[g] = true
			for g in group_count:
				if g != phase and demand[g]:
					conflict = true
					break
			conflict_wait = float(st.get("conflict_wait", 0.0)) + dt if conflict else 0.0
		st.conflict_wait = conflict_wait
		match prev_state:
			TrafficLights.STATE_GREEN:
				elapsed = minf(elapsed + dt, TrafficLights.MAX_GREEN)
				st.elapsed = elapsed
				if conflict and elapsed >= TrafficLights.MIN_GREEN and (elapsed >= TrafficLights.MAX_GREEN or (not demand[phase] and conflict_wait >= TrafficLights.GAP_SWITCH) or conflict_wait >= TrafficLights.MAX_GREEN):
					st.next_phase = _signal_next_phase(phase, demand)
					st.state = TrafficLights.STATE_YELLOW
					st.elapsed = 0.0
				elif group_count > 1 and elapsed >= TrafficLights.MAX_GREEN:
					st.next_phase = (phase + 1) % group_count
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
		# Aspects and pedestrian greens depend only on state/phase/next
		# phase (the junction layout and zebra links cannot change inside
		# this step), so an unchanged triple with a published entry needs
		# no republish.
		var unchanged: bool = int(st.get("state", TrafficLights.STATE_GREEN)) == prev_state and int(st.get("phase", 0)) == prev_phase and int(st.get("next_phase", prev_next)) == prev_next and world != null and world.get("world_state") != null and world.world_state.traffic_light_aspects.has(node)
		if not unchanged and _publish_signal(node): changed = true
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
		if _block_entry_gap(car, block) < -0.01: continue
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
		var front: Node2D = null
		var nearest := INF
		for feeder in info.feeders:
			for car in _incoming(feeder):
				# Negative once the vehicle has passed the entry.
				var ahead := _block_entry_gap(car, block)
				if ahead < nearest:
					nearest = ahead
					front = car
		for car in _incoming(key):
			var ahead := _block_entry_gap(car, block)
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
	var clearing_trap: bool = on_crossing(car) and not _owned_by_another(car, node) and _crossing_trap_at_line(car, node)
	if aspect == TrafficLights.ASPECT_RED or aspect == TrafficLights.ASPECT_RED_YELLOW:
		if clearing_trap:
			if _owners.get(node) == car: return HOLD_OWN
		else:
			if _owners.get(node) == car: _owners.erase(node)
			car.priority_since = -1.0
			car.won_since = -1.0
			return HOLD_RULE
	if aspect == TrafficLights.ASPECT_YELLOW and not clearing_trap and not _signal_yellow_commit(car, node, first_in_lane):
		if _owners.get(node) == car: _owners.erase(node)
		car.priority_since = -1.0
		car.won_since = -1.0
		return HOLD_RULE
	if _owners.has(node) and _owners[node] == car: return HOLD_OWN
	if not car.impatient and _owned_by_another(car, node):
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
	# Ports change only when the network is built again.
	if opt_static_memo and cached != null and cached.serial == network.serial: return cached
	if cached != null and cached.position == data.position and cached.keys.size() == data.ports.size():
		# The same lanes as now: a rebuilt network may reuse the node number.
		var same := true
		for i in data.ports.size():
			var port: Dictionary = data.ports[i]
			same = same and cached.keys[i] == port.edge * 2 + (1 if port.direction < 0 else 0)
		if same:
			cached.serial = network.serial
			return cached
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
	cached = {"keys": keys, "axes": axes, "ranks": ranks, "degenerate": degenerate, "position": data.position, "serial": network.serial}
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


func _crossing_clear(point: Vector2, angle: float, car: Node2D, previous: Vector2, previous_angle := INF, target_road := -1) -> bool:
	# Patience cannot admit a vehicle onto closed rails. One already on rails
	# (holding a train) drives on to get off them, under the train body check below.
	if car != null and car.impatient and not on_crossing(car):
		var near_crossings: Array = world._roads.rail_crossings
		if _index_ok():
			var turn_road: int = car.turn.get("road", -1) if not car.turn.is_empty() else -1
			near_crossings = _crossings_for(car.road, turn_road, -1) if turn_road >= 0 and turn_road != car.road else _crossings_by_road.get(car.road, _EMPTY)
		for crossing in near_crossings:
			if point.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
			var old_angle: float = previous_angle if is_finite(previous_angle) else car.rotation
			if _closed(crossing) and _occupies_at(car, crossing, point, angle) and not _occupies_at(car, crossing, previous, old_angle) and not _in_crossing_block(car, crossing):
				return false
	return _crossing_obstacle(point, angle, car, previous, previous_angle if is_finite(previous_angle) else car.rotation, target_road) == null


func _in_crossing_block(car: Node2D, crossing: Dictionary) -> bool:
	var visit: Array = _blocks
	if _index_ok():
		var turn_road: int = car.turn.get("road", -1) if not car.turn.is_empty() else -1
		visit = _blocks_for(car.road, turn_road, -1) if turn_road >= 0 and turn_road != car.road else _blocks_by_road.get(car.road, _EMPTY)
	for block in visit:
		if crossing in block.crossings and _in_block(car, block): return true
	return false


func _crossing_obstacle(point: Vector2, angle: float, car: Node2D, previous: Vector2, previous_angle := INF, target_road := -1) -> Node2D:
	# Only a real, connected crossing can obstruct a car. Trains on adjacent
	# rails and cars detached by road editing do not participate in traffic.
	var visit: Array = world._roads.rail_crossings
	if _index_ok():
		if car == null: return null
		var by_road: Dictionary = _crossings_by_road
		if opt_crossing_queries and _zone_ok:
			var cell = _disk_cells.get(floori(point.x * CROSSING_CELL_INV) * CROSSING_CELL_ROW + floori(point.y * CROSSING_CELL_INV))
			if cell == null: return null
			by_road = cell
		var turn_road: int = car.turn.get("road", -1) if not car.turn.is_empty() else target_road
		visit = by_road.get(car.road, _EMPTY) if turn_road < 0 or turn_road == car.road else _crossings_for(car.road, turn_road, -1)
	Stats.crossing_visits += visit.size()
	for crossing in visit:
		if point.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
		# Usually no train is there, which decides without the geometry below.
		var spanning := _trains_over(crossing)
		if spanning.is_empty(): continue
		if not _uses_crossing(car, crossing, point, target_road): continue
		var track = crossing.track
		var at: float = _closest(track.curve, track.to_local(point))
		var gap: float = track.to_global(track.curve.sample_baked(at)).distance_to(point)
		var reach: float = 37 + car.body_half_length() - Car.HALF_LENGTH
		if gap >= reach: continue
		if world._streams.near_water(point, 19) or _bridges().any(func(feature): return feature.bridge_covers(point)): continue
		for train in spanning:
			# Do not enter an occupied crossing. A car already inside may escape,
			# but must wait for this crossing's wagons before moving through them.
			# The wider angle window stays with the gate and the train limit
			# only: turn samples deep in a maneuver must not be refused by a
			# train standing beyond 72 px (that could hold the train forever
			# by a car whose turn away the train body itself refuses).
			var old_offset: float = _closest(track.curve, track.to_local(previous))
			if track.to_global(track.curve.sample_baked(old_offset)).distance_to(previous) >= reach: return train
			if not _crossing_body_clear(point, angle, train, car, previous, previous_angle): return train
	return null


## One step backwards: 1 done, -1 refused by vehicles behind, 0 otherwise.
func _back_up(car: Node2D, delta: float) -> int:
	var distance := CROSSING_REVERSE_SPEED * delta
	var turn_distance: float = car.turn.get("distance", 0.0)
	var on_turn := turn_distance > 0
	var next_progress := maxf(0, car.progress - distance)
	var next: Transform2D
	if on_turn:
		next = car.turn_curve.sample_baked_with_rotation(maxf(0, turn_distance - distance))
	else:
		if next_progress >= car.progress: return 0
		var lane: Dictionary = world._roads.network.sample_lane(car.edge, car.direction, next_progress)
		var heading: Vector2 = lane.direction
		var point: Vector2 = lane.position - heading.orthogonal() * world._roads.network.LANE_OFFSET * (1.0 - car.lane_mix)
		var yaw: float = car.lane_yaw if car.lane_mix != 1.0 else 0.0
		next = Transform2D(heading.angle() + yaw, point)
		# Editing may have rebuilt the lane underneath a saved turn.
		if not car.turn.is_empty() and point.distance_to(car.position) > distance + 1.0: return 0
	var angle := next.get_rotation()
	for train in world._trains:
		if not _crossing_body_clear(next.origin, angle, train, car, car.position, car.rotation): return 0
	if not clear_cars(car, next.origin, angle, GAP, car.position, car.rotation, false, false, false): return -1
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
	return 1


## A local guard inside an occupied level crossing: the pose is clear of the
## train, or the vehicle touches it already at `from` and gets no nearer. Beside
## a standing train, one it may be holding, it may graze up to TRAIN_GRAZE in (a
## road rarely runs exactly parallel to the rails). It can leave a train it
## touches, and never drives into one it does not.
func _crossing_body_clear(point: Vector2, angle: float, train: Node2D, car: Node2D = null, from := Vector2(INF, INF), from_angle := 0.0) -> bool:
	var gap := _train_gap(point, angle, train, car)
	if gap >= TRAIN_BODY_HALF + CAR_BODY_HALF: return true
	if not from.is_finite() or not is_finite(from_angle): return false
	var before := _train_gap(from, from_angle, train, car)
	var graze := TRAIN_GRAZE if train._speed == 0.0 else 0.0
	return before < TRAIN_BODY_HALF + CAR_BODY_HALF and gap >= minf(before - 0.0001, TRAIN_BODY_HALF + CAR_BODY_HALF - graze)


## Distance between the vehicle's axis at this pose and the nearest wagon axis.
func _train_gap(point: Vector2, angle: float, train: Node2D, car: Node2D) -> float:
	var axis: Vector2 = Vector2.from_angle(angle) * (car.body_half_length() - 8 if car != null else 8)
	var gap := INF
	for vehicle in train.cars:
		var center: Vector2 = vehicle.global_position
		if center.distance_squared_to(point) > 80 * 80: continue
		var along := Vector2.from_angle(vehicle.global_rotation) * 18
		if _axes_cross(point - axis, point + axis, center - along, center + along): return 0.0
		for end in [point - axis, point + axis]: gap = minf(gap, Geometry2D.get_closest_point_to_segment(end, center - along, center + along).distance_to(end))
		for end in [center - along, center + along]: gap = minf(gap, Geometry2D.get_closest_point_to_segment(end, point - axis, point + axis).distance_to(end))
	return gap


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
	# A placement prototype is not yet in the fleet used by adopt_network.
	var candidate_half: float = car.body_half_length() if car != null else Car.HALF_LENGTH
	for crossing in world._roads.rail_crossings:
		for port in crossing.roads:
			if port.road == result.road and absf(port.offset - result.offset) < crossing_reach(crossing, port, candidate_half): return {}
	for node in world._roads.network.nodes:
		if node.ports.size() > 2 and node.position.distance_to(result.position) < 48: return {}
	return result


## Whether a detached car (Free Drive handback) may be placed at a candidate
## lane pose on `road`/`offset`. `clear_pose` alone is not enough there: with
## `car.road == -1` the indexed crossing visit sees no crossings on the
## candidate road, so trains would never be checked, and per-port offsets miss
## the gaps inside merged crossing groups and the seam of a closed road. This
## check reuses the merged blocks (wrapped offsets), the train body gap and
## the spacing rules, in that order.
func candidate_pose_clear(car: Node2D, road: int, offset: float, point: Vector2, angle: float) -> bool:
	if not clear_cars(car, point, angle, GAP, car.position, car.rotation, true): return false
	var margin: float = car.body_half_length() + 8.0
	for block in _blocks:
		if int(block.road) != road: continue
		var wrapped := block_offset(offset, block)
		if wrapped > float(block.start) - margin and wrapped < float(block.end) + margin: return false
	for train in world._trains:
		if _train_gap(point, angle, train, car) < TURN_GAP: return false
	for crossing in world._roads.rail_crossings:
		var on_road := false
		for port in crossing.roads:
			if int(port.road) == road:
				on_road = true
				break
		if not on_road: continue
		if point.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
		if not _uses_crossing(car, crossing, point, road): continue
		var track = crossing.track
		var at: float = _closest(track.curve, track.to_local(point))
		var gap: float = track.to_global(track.curve.sample_baked(at)).distance_to(point)
		var reach: float = 37 + car.body_half_length() - Car.HALF_LENGTH
		if gap >= reach: continue
		if world._streams.near_water(point, 19) or world._features.any(func(feature): return feature.bridge_covers(point)): continue
		for train in world._trains:
			if _train_spans(train, crossing): return false
	return true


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
	car.crossing_retreat = false
	if not car.way.is_empty() and not _way_still_ahead(car): car.way = {}


## Compatibility alias for tests/tools.
func _bind(car: Node2D) -> void:
	bind_car(car)


## Swings the car into the opposite lane of its road, facing the other way.
## Refused inside a junction turn, off the road or when the other lane is occupied.
func turn_around(car: Node2D) -> bool:
	if car.road < 0 or not car.turn.is_empty() or on_crossing(car): return false
	var before := {"direction": car.direction, "position": car.position, "rotation": car.rotation, "edge": car.edge, "progress": car.progress}
	var way: Dictionary = car.way
	car.direction = -car.direction
	bind_car(car)
	car.pose()
	if car.edge < 0 or not clear_pose(car, car.position, car.rotation, before.position, before.rotation):
		car.direction = before.direction
		bind_car(car)
		car.way = way
		car.pose()
		return false
	car.way = {}
	car.speed = 0.0
	car.waiting_stop = null
	car.dwell_remaining = 0
	_end_patience(car)
	car.refresh_visual()
	return true


# --- The child's choice of exit ------------------------------------------------
# A wish (RoadCar.way) only names the exit at the next junction with a choice; every
# rule, gate and reservation runs on the plan made from it.

## The exits offered to a vehicle driving by itself at the junction ahead: {} when there
## are none, otherwise {"node", "from", "distance", "seconds", "locked", "chosen", "intended",
## "exits"}. `from` is the incoming lane key there, `distance` what is left to its line,
## `seconds` that distance at the vehicle's own cruising pace, `chosen` an exit key or -1,
## `locked` whether it is too late to change, and `exits` two or more {"exit", "angle"} from
## left to right (radians from the way of travel, positive to the right). `intended` is the
## offered exit the vehicle will leave by as things stand, its wish included, or -1 if it
## cannot be told. Changes no traffic state, apart from dropping a wish no longer on offer.
func way_ahead(car: Node2D) -> Dictionary:
	if dirty or car.free_drive or car.road < 0 or car.parked_lot != null: return {}
	var network = world._roads.network
	if car.edge < 0 or car.edge >= network.edges.size(): return {}
	var lane: int = car.edge * 2 + (1 if car.direction > 0 else 0)
	var progress: float = car.progress
	if not car.turn.is_empty():
		var target: Dictionary = network.locate(car.turn.road, car.turn.offset, car.turn.direction)
		if target.is_empty(): return {}
		var length: float = car.turn_curve.get_baked_length()
		# The junction being turned through stays on offer, settled, for the first half.
		if car.turn_node == _lane_end(lane) and not car.turn.get("terminal", false) and car.turn.distance < length * 0.5:
			var here := _offered_exits(car, lane)
			if here.size() >= 2:
				var taken: int = target.edge * 2 + (1 if car.turn.direction < 0 else 0)
				var shown: bool = car.way.has("taken") and here.any(func(entry): return entry.exit == taken)
				var intended: int = taken if here.any(func(entry): return entry.exit == taken) else -1
				return {"node": car.turn_node, "from": lane, "distance": 0.0, "seconds": 0.0, "locked": true, "chosen": taken if shown else -1, "intended": intended, "exits": here.duplicate(true)}
		lane = target.edge * 2 + (1 if car.turn.direction > 0 else 0)
		# What is left of the turn counts into the distance.
		progress = target.progress - (length - car.turn.distance)
	var pace := _own_pace(car)
	var found := _choice_ahead(car, lane, progress, pace * WAY_SECONDS)
	if found.is_empty(): return {}
	var turns: int = found.turns
	found.erase("turns")
	# A vehicle already committed into a stub that is not on offer, at a node with a single
	# way on, never gets to the junction behind it. Judged here only: for `_way_still_ahead`
	# that junction stays the next one, so a wish for it is not dropped.
	if turns > 0 and car.turn.is_empty() and car.plan.get("node", -1) == _lane_end(lane) and car.plan.exit != _offered_exits(car, lane)[0].exit:
		return {}
	var chosen := -1
	if not car.way.is_empty() and car.way.node == found.node and car.way.from == found.from:
		if found.exits.any(func(entry): return entry.exit == car.way.exit): chosen = car.way.exit
		else: car.way = {}
	found["chosen"] = chosen
	found["seconds"] = found.distance / pace
	found["intended"] = _intended_exit(car, found, turns)
	# Too near the line to stop before it: the exit is settled. A vehicle held in place
	# may keep a speed it does not drive at.
	found["locked"] = not car.waiting and car.speed * car.speed / (2.0 * Car.ACCEL) > found.distance
	found.exits = found.exits.duplicate(true)
	return found


## The exit on offer by which the vehicle will leave the junction of `found` as things stand,
## `turns` turns (past nodes with a single way on) after the one it may be making now; -1 if
## that cannot be told. Changes nothing.
func _intended_exit(car: Node2D, found: Dictionary, turns: int) -> int:
	var key := -1
	if turns == 0 and car.turn.is_empty():
		# The junction right ahead: a plan made for it, else the wish, else the draw.
		var arm := _exit_arm(car, found.node)
		if arm >= 0: key = _arms(found.node).keys[arm]
	elif found.chosen >= 0:
		key = found.chosen
	else:
		# The draw `_plan` will make there: every turn on the way, a single way on included,
		# moves the choice state on. A turn under way has already done so.
		var choice: int = car.choice
		for i in turns: choice = _next_choice(choice)
		var port := _drawn_port(choice, _exit_ports(car, found.node, found.from >> 1, 1 if found.from & 1 else -1))
		key = port.edge * 2 + (1 if port.direction < 0 else 0)
	return key if found.exits.any(func(entry): return entry.exit == key) else -1


## Notes the child's wish for an exit on offer (see way_ahead); false, changing nothing,
## for any other junction, approach or exit, or once it is settled. `from` tells apart two
## approaches to one node.
func choose_way(car: Node2D, node: int, from: int, exit: int) -> bool:
	var offer := way_ahead(car)
	if offer.is_empty() or offer.node != node or offer.from != from: return false
	if not offer.exits.any(func(entry): return entry.exit == exit): return false
	# The wish it already holds (a taken one has a key more): nothing changes, so a plan
	# made since, such as another way off the rails, stands.
	if car.way == {"node": node, "from": from, "exit": exit}: return true
	if offer.locked: return false
	# Whether the vehicle was about to take another exit of the junction right ahead.
	var changed := false
	if car.turn.is_empty() and from == car.edge * 2 + (1 if car.direction > 0 else 0):
		var arm := _exit_arm(car, node)
		changed = arm < 0 or _arms(node).keys[arm] != exit
	car.way = {"node": node, "from": from, "exit": exit}
	if changed: _revoke_turn(car, node)
	return true


## Takes back what was granted for the exit the vehicle no longer takes: its plan, the
## reservation of the junction if this vehicle holds it (another's is left alone), a side
## road winner's protection and a patience trial, which passes claims and right of way. The
## next substep judges the new turn afresh. How long it has given way or stood at a STOP
## is about waiting, not about the exit, and stays.
func _revoke_turn(car: Node2D, node: int) -> void:
	car.plan = {}
	if _owners.get(node) == car: _owners.erase(node)
	car.won_since = -1.0
	if car.trying or car.impatient: _end_patience(car)


## Forgets the offered exits: removing a bus terminal changes them without a new network.
func forget_offers() -> void:
	_way_cache.clear()


## The port among `exits` of `node` that the wish names for the vehicle's lane, or {} when
## the wish is for elsewhere. A wish whose exit is no longer on offer is dropped.
func _wished_port(car: Node2D, node: int, exits: Array) -> Dictionary:
	var way: Dictionary = car.way
	if way.node != node or way.from != car.edge * 2 + (1 if car.direction > 0 else 0): return {}
	for port in exits:
		if port.edge * 2 + (1 if port.direction < 0 else 0) == way.exit: return port
	car.way = {}
	return {}


## Whether the wished junction, on the wished lane, is still the next one with a choice.
func _way_still_ahead(car: Node2D) -> bool:
	if car.edge < 0: return false
	var found := _choice_ahead(car, car.edge * 2 + (1 if car.direction > 0 else 0), 0.0, INF)
	return not found.is_empty() and found.node == car.way.node and found.from == car.way.from


## The next junction with a choice from `progress` along incoming lane `lane`, passing nodes
## with a single way on: {"node", "from", "distance", "exits", "turns"}, `distance` being what
## is left to its line and `turns` the number of nodes passed on the way. {} beyond `reach`, at
## a dead end or once the road loops round.
func _choice_ahead(car: Node2D, lane: int, progress: float, reach: float) -> Dictionary:
	var edges: Array = world._roads.network.edges
	var travelled := -progress
	var passed := {}
	while not passed.has(lane):
		passed[lane] = true
		var edge: Dictionary = edges[lane >> 1]
		var node := _lane_end(lane)
		var line: float = travelled + edge.length - _trim(lane >> 1, node)
		if line > reach: break
		var exits := _offered_exits(car, lane)
		if exits.size() >= 2: return {"node": node, "from": lane, "distance": maxf(0.0, line), "exits": exits, "turns": passed.size() - 1}
		if exits.is_empty(): break
		travelled += edge.length
		# The lane leaving by an exit is the other one of its arm.
		lane = exits[0].exit ^ 1
	return {}


## The node incoming lane `lane` runs to.
func _lane_end(lane: int) -> int:
	var edge: Dictionary = world._roads.network.edges[lane >> 1]
	return edge.to if lane & 1 else edge.from


## The exits offered at the end of incoming lane `lane`, from left to right, with the angle of
## each arm (see _arms; an exit key is the key of the arm it leaves by). Shared, not to be changed.
func _offered_exits(car: Node2D, lane: int) -> Array:
	var serial: int = world._roads.network.serial
	if serial != _way_serial:
		_way_serial = serial
		_way_cache.clear()
	var key := Vector2i(lane, int(car.body_half_length()))
	var known = _way_cache.get(key)
	if known != null: return known
	var node := _lane_end(lane)
	var arms := _arms(node)
	var result: Array = []
	var own: int = arms.keys.find(lane)
	if own >= 0:
		var heading: Vector2 = -arms.axes[own]
		for port in _exit_ports(car, node, lane >> 1, 1 if lane & 1 else -1):
			var exit: int = port.edge * 2 + (1 if port.direction < 0 else 0)
			result.append({"exit": exit, "angle": heading.angle_to(arms.axes[arms.keys.find(exit)])})
	result.sort_custom(func(a, b): return a.angle < b.angle if a.angle != b.angle else a.exit < b.exit)
	_way_cache[key] = result
	return result


## Whether a bus can drive from one stop to the other: the roads are connected and a bus
## drives on them.
func stops_connected(a: Node2D, b: Node2D) -> bool:
	if a.road < 0 or b.road < 0: return false
	var roads: Dictionary = _road_component(a.road)
	if not roads.has(b.road): return false
	return world._cars.any(func(car): return car.kind == "bus" and roads.has(
		world._free_drive.service_road if car.free_drive else car.road))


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
	_warehouses = world._features.filter(func(feature): return feature.kind == "warehouse")
	for warehouse in _warehouses: warehouse.rebind([])
	var max_half := Car.HALF_LENGTH
	for car in world._cars: max_half = maxf(max_half, car.body_half_length())
	if max_half != _body_half:
		_body_half = max_half
		rebuild_crossing_blocks()
	_paths = world._roads.paths.duplicate()
	_closest_memo.clear()
	_closest_before.clear()
	_owners.clear()
	_passers.clear()
	# Junction node ids may change with the network: pedestrian demand
	# keyed by node is dropped (a waiting figure re-registers within 0.15 s).
	_ped_demand.clear()
	_arm_cache.clear()
	_active_nodes.clear()
	_turn_over_block.clear()
	_last_give_up.clear()
	# Terminals change which exits are offered; junction ids may change with the network.
	_way_cache.clear()
	for car in world._cars:
		car.way = {}
		car.wait_seconds = 0
		_end_patience(car)
		_forget_right_of_way(car)
		car.waiting = false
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
		car.way = {}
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


func crossing_reach(crossing: Dictionary, port: Dictionary, candidate_half := 0.0) -> float:
	var at: Transform2D = world._roads.network.curves[port.road].sample_baked_with_rotation(port.offset)
	var rail: Transform2D = crossing.track.global_transform * crossing.track.curve.sample_baked_with_rotation(crossing.track_offset)
	var axis := at.x.rotated(-rail.get_rotation()).normalized()
	# A rail-parallel gate meets the two lanes at different road offsets.
	# Keep the whole body (including the outer front corner of a bus) behind it.
	var lane_reach: float = (world._roads.network.LANE_OFFSET + CAR_BODY_HALF) * absf(axis.x) / CrossingGeometry.sine(axis)
	return CrossingGeometry.approach(axis) + lane_reach + maxf(_body_half, candidate_half) + 8


func on_crossing(car: Node2D) -> bool:
	if _index_ok():
		var at: Vector2 = car.position
		var cell := floori(at.x * CROSSING_CELL_INV) * CROSSING_CELL_ROW + floori(at.y * CROSSING_CELL_INV)
		if opt_crossing_queries and _zone_ok and not _zone_cells.has(cell): return false
		var turn_road: int = car.turn.get("road", -1) if not car.turn.is_empty() else -1
		var near_blocks: Array
		var near_crossings: Array
		if turn_road >= 0 and turn_road != car.road:
			near_blocks = _blocks_for(car.road, turn_road, -1)
			near_crossings = _crossings_for(car.road, turn_road, -1)
		elif opt_crossing_queries and _zone_ok:
			var here = _zone_cells[cell].get(car.road)
			if here == null: return false
			near_blocks = here[0]
			near_crossings = here[1]
		else:
			near_blocks = _blocks_by_road.get(car.road, _EMPTY)
			near_crossings = _crossings_by_road.get(car.road, _EMPTY)
		Stats.crossing_visits += near_blocks.size() + near_crossings.size()
		for block in near_blocks:
			if block.has("bounds") and not block.bounds.has_point(car.position): continue
			if _in_block(car, block): return true
		for crossing in near_crossings:
			if car.position.distance_squared_to(crossing.position) > crossing.get("radius_sq", INF): continue
			if opt_crossing_queries and _off_rail(crossing, at): continue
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


## Whether the point is in a cell so far from the crossing's rail that no vehicle there can stand on
## it. Each cell is measured once per layout (the crossing index is built again with every edit).
func _off_rail(crossing: Dictionary, point: Vector2) -> bool:
	var known: Array = _rail_cells[crossing.order]
	var track = crossing.track
	if known[0] != track.curve:
		known[0] = track.curve
		known[1].clear()
	var cell := Vector2i((point / RAIL_CELL).floor())
	var far = known[1].get(cell)
	if far == null:
		var middle: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * RAIL_CELL
		far = track.to_global(track.curve.get_closest_point(track.to_local(middle))).distance_to(middle) > RAIL_CLEAR
		known[1][cell] = far
	return far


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
	if point.distance_to(position) >= _rail_body_reach(car, track, at, angle): return false
	if world._streams.near_water(point, 19): return false
	for feature in _bridges():
		if feature.kind == "bridge" and feature.attached_track == track and absf(feature.dock_offset - at) <= feature.half_length: return false
	return true


## The features a bridge can be among: only the bridges inside step(), else all of them.
func _bridges() -> Array:
	return _step_bridges if _step_memo_live else world._features


## The trains over a crossing (see _train_spans), in the order of the train list.
func _trains_over(crossing: Dictionary) -> Array:
	if _spans_memo != null:
		var known = _spans_memo.get(crossing.feature)
		if known != null: return known
	var result: Array = []
	if _spans_memo == null:
		for train in world._trains:
			if _train_spans(train, crossing): result.append(train)
		return result
	if _train_places.is_empty():
		_train_tracks.clear()
		for train in world._trains:
			var locations: Array = train.car_locations()
			_train_places.append([train, locations])
			for at in locations: _train_tracks[at.track] = true
	var feature = crossing.feature
	# No wagon on its rail and no branch from a switch in the road: nothing to measure.
	if _train_tracks.has(feature.attached_track) or not feature.crossing_branches().is_empty():
		for entry in _train_places:
			if feature.occupied_at(entry[1], TRAIN_CROSSING_WINDOW): result.append(entry[0])
	_spans_memo[feature] = result
	return result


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


func _crossing_limit(car: Node2D, horizon := INF, vehicles := true) -> float:
	var nearest := INF
	var indexed := _index_ok()
	var visit: Array = _blocks_by_road.get(car.road, _EMPTY) if indexed else _blocks
	Stats.crossing_visits += visit.size()
	if visit.is_empty(): return -1.0
	var spans = _spans_by_road.get(car.road) if opt_crossing_queries and indexed else null
	var offset: float = car.offset
	var forward: bool = car.direction > 0
	var behind: float = -maxf(0.01, _body_half - car.body_half_length() + 8.0)
	for i in visit.size():
		if spans != null:
			# Blocks beyond the horizon or wholly behind the car, without asking _block_entry_gap.
			var plain: float = spans[i * 2] - offset if forward else offset - spans[i * 2 + 1]
			if plain < behind or (plain > horizon and plain >= 0.0): continue
		var block: Dictionary = visit[i]
		if block.road != car.road: continue
		var ahead := _block_entry_gap(car, block)
		if block.closed and ahead < -0.01: ahead = fposmod(ahead, block.length)
		# The cheap range test first: _in_block only decides which blocks count.
		if ahead < -0.01 or ahead > horizon or _in_block(car, block): continue
		if _block_closed(block, car.direction, car, vehicles): nearest = minf(nearest, maxf(0, ahead))
	return nearest if is_finite(nearest) else -1.0


## A longer vehicle can join two formerly separate blocks around a
## waiting car. Keep the gaps where a short car still fits, including
## those carried across the seam when joining the first and last blocks.
func _merge_crossing_blocks(block: Dictionary, other: Dictionary, shift := 0.0) -> void:
	var extra := _body_half - Car.HALF_LENGTH
	if extra > 0.0:
		var gap := Vector2(block.end - extra, other.start + shift + extra)
		if gap.y - gap.x > Car.HALF_LENGTH * 2 + 8: block.car_gaps.append(gap)
		for next in other.car_gaps: block.car_gaps.append(next + Vector2(shift, shift))
	block.end = maxf(block.end, other.end + shift)
	block.crossings.append_array(other.crossings)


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
					"crossings": [crossing], "closed": closed, "length": length, "car_gaps": []})
		intervals.sort_custom(func(a, b): return a.start < b.start)
		var merged: Array = []
		for interval in intervals:
			# A gap must fit a whole waiting car with some margin.
			if not merged.is_empty() and interval.start <= merged[-1].end + _body_half * 2 + 8:
				_merge_crossing_blocks(merged[-1], interval)
			else: merged.append(interval)
		if closed and merged.size() > 1 and merged[-1].end + _body_half * 2 + 8 >= merged[0].start + length:
			_merge_crossing_blocks(merged[-1], merged[0], length)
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
	_spans_by_road.clear()
	for i in _blocks.size():
		var block: Dictionary = _blocks[i]
		block.order = i
		if not _blocks_by_road.has(block.road): _blocks_by_road[block.road] = []
		_blocks_by_road[block.road].append(block)
	for road in _blocks_by_road:
		# A closed road counts offsets round its seam, and a block with gaps for short cars is not
		# behind a car standing in one: those are always asked in full.
		if _blocks_by_road[road].any(func(block): return block.closed or not block.car_gaps.is_empty()): continue
		var spans := PackedFloat64Array()
		for block in _blocks_by_road[road]: spans.append_array([block.start, block.end])
		_spans_by_road[road] = spans
	var crossings: Array = world._roads.rail_crossings
	_rail_cells.clear()
	for i in crossings.size():
		_rail_cells.append([null, {}])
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
		for cell in _cells_of(block.bounds): _zone_entry(cell, block.road)[0].append(block)
	for crossing in world._roads.rail_crossings:
		var radius_sq: float = crossing.get("radius_sq", INF)
		if not is_finite(radius_sq):
			_zone_ok = false
			return
		var radius := sqrt(radius_sq) + 1.0
		var box := Rect2(crossing.position - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
		var roads: Dictionary = {}
		for port in crossing.roads: roads[port.road] = true
		for cell in _cells_of(box):
			if not _disk_cells.has(cell): _disk_cells[cell] = {}
			for road in roads:
				_zone_entry(cell, road)[1].append(crossing)
				if not _disk_cells[cell].has(road): _disk_cells[cell][road] = []
				_disk_cells[cell][road].append(crossing)


func _zone_entry(cell: int, road: int) -> Array:
	if not _zone_cells.has(cell): _zone_cells[cell] = {}
	if not _zone_cells[cell].has(road): _zone_cells[cell][road] = [[], []]
	return _zone_cells[cell][road]


func _cells_of(box: Rect2) -> PackedInt64Array:
	var cells := PackedInt64Array()
	box = box.grow(1.0)
	for column in range(floori(box.position.x * CROSSING_CELL_INV), floori(box.end.x * CROSSING_CELL_INV) + 1):
		for row in range(floori(box.position.y * CROSSING_CELL_INV), floori(box.end.y * CROSSING_CELL_INV) + 1):
			cells.append(column * CROSSING_CELL_ROW + row)
	return cells


## The index describes the lists as they are now (and was not switched off).
func _index_ok() -> bool:
	if _step_memo_live: return _step_index_ok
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


## The fleet's longest vehicle sets the shared stop line. A shorter car may
## already be waiting beyond it when the first truck or bus arrives. Keep it
## at rest through that extra margin, without reversing into a follower.
func _block_entry_gap(car: Node2D, block: Dictionary, offset := INF) -> float:
	if offset == INF: offset = block_offset(car.offset, block)
	var ahead: float = block.start - offset if car.direction > 0 else offset - block.end
	if ahead >= 0.0: return ahead
	var extra: float = _body_half - car.body_half_length()
	if extra <= 0.0: return ahead
	if ahead >= -extra - 8: return minf(0.0, ahead + extra)
	for gap in block.car_gaps:
		if offset >= gap.x - 8 and offset <= gap.y + 8:
			return gap.y - offset if car.direction > 0 else offset - gap.x
	return ahead


func _in_block(car: Node2D, block: Dictionary) -> bool:
	if car.road != block.road and (car.turn.is_empty() or car.turn.road != block.road): return false
	if block.has("bounds") and not block.bounds.has_point(car.position): return false
	Stats.crossing_exact += 1
	var curve: Curve2D = world._roads.network.curves[block.road]
	var offset := block_offset(_closest(curve, car.position), block)
	if curve.sample_baked(fposmod(offset, block.length) if block.closed else offset).distance_to(car.position) > 40: return false
	if offset <= block.start + 8 or offset >= block.end - 8: return false
	# A turn can enter from another road. Keep its full sweep and the far exit.
	return not car.turn.is_empty() or _block_entry_gap(car, block, offset) < -8.0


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


## `vehicles` off asks only about the gates and lights, not about who is in the way.
func _block_closed(block: Dictionary, direction: int, car: Node2D, vehicles := true) -> bool:
	for crossing in block.crossings:
		if _closed(crossing): return true
	# Do not queue on the railway when the exit lane is occupied.
	if vehicles and not _block_exit_clear(block, direction, car): return true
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
		if crossing.feature.train_incoming(train): return true
	return false


## For a car outside the traffic (Free Drive): the gate state AI cars read,
## or a train standing on the crossing.
func crossing_blocked(crossing: Dictionary) -> bool:
	if _closed_now(crossing): return true
	for train in world._trains:
		if _train_spans(train, crossing): return true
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


func _turn_blocked(car: Node2D, plan: Dictionary = {}, vehicles := true) -> bool:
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
			if _block_closed(block, plan.direction, car, vehicles): return true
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
	var limit := _road_crossing_limit(train, held_before)
	var drive = world.get("_free_drive")
	if drive != null and drive.active and is_instance_valid(drive.car):
		var clearance: float = drive.obstacles.train_limit(train, drive.car, drive.support, TRAIN_HOLD_MARGIN)
		if is_finite(clearance): return clearance if limit < 0 else minf(limit, clearance)
	return limit


func _road_crossing_limit(train: Node2D, held_before: Array) -> float:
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
		var crossing: Dictionary = occupant[0]
		var distance := _train_distance_on(route, train, crossing.track, occupant[1], budget)
		# The car's main-rail projection can lie just beyond a fork that
		# the train takes in either direction. Also protect the shared
		# branch contact, but only if it lies ahead on the selected route.
		for branch in crossing.feature.crossing_branches():
			var ahead := _train_distance_on(route, train, branch.track, branch.track_offset, budget)
			if ahead >= 0 and (distance < 0 or ahead < distance): distance = ahead
		if distance >= 0 and distance < nearest:
			nearest = distance
			held_crossing = crossing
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
			if opt_crossing_queries and _off_rail(crossing, car.position): continue
			if not _occupies(car, crossing): continue
			found.append([crossing.order, i, crossing, _closest(crossing.track.curve, crossing.track.to_local(car.position))])
	found.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var occupants: Array = []
	for entry in found: occupants.append([entry[2], entry[3]])
	_presence = {"held": held, "occupants": occupants}
	return _presence


func _train_spans(train: Node2D, crossing: Dictionary) -> bool:
	return crossing.feature.train_occupies(train, TRAIN_CROSSING_WINDOW)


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


## The offset of `curve` nearest to the point, a search of the whole curve. Inside step() an answer is
## kept: the same car asks again for its place in several rules, and no curve changes there.
func _closest(curve: Curve2D, point: Vector2) -> float:
	if _step_memo_live:
		var known = _closest_memo.get(curve)
		if known == null:
			known = {}
			_closest_memo[curve] = known
		var offset = known.get(point)
		if offset == null:
			var before = _closest_before.get(curve)
			if before != null: offset = before.get(point)
			if offset == null:
				Stats.closest_offset += 1
				offset = curve.get_closest_offset(point)
			known[point] = offset
		return offset
	Stats.closest_offset += 1
	return curve.get_closest_offset(point)
