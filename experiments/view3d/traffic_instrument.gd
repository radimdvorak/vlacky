extends "res://scripts/road_traffic.gd"
## Traffic performance II, stage 1: attribution counters for the road traffic.
##
## Not part of the game. The benchmark harness swaps this script in for
## `scripts/road_traffic.gd` (`set_script`, the same live state is copied), so the
## production class carries no counter code and costs exactly nothing when the
## instrument is not installed. Every override calls `super` with the unchanged
## arguments and returns its unchanged result; nothing here writes simulation
## state, so the traffic must behave identically (see tools/diag/traffic-performance-ii).
##
## Levels (`configure`):
##   classify  per-frame record (delta, passes, time), per-car-step class,
##             candidate-set and junction-hold histograms, call counters
##   timed     adds a microsecond timer around every wrapped method (inclusive:
##             a nested call is counted in its parent as well)
## Timer cost is measured separately (`calibrate`) and reported, never subtracted.

enum { S_STEP, S_ADVANCE, S_LEADER, S_JUNCTION_HOLD, S_JUNCTION_STATE, S_RIGHT_OF_WAY, S_SIGNAL_JUNCTION_STATE, S_PLAN, S_PLAN_SPEED, S_BEND_SPEED, S_CRUISE_SPEED,
	S_PEDESTRIAN_LIMIT, S_PED_SIGNAL_LIMIT, S_CROSSING_LIMIT, S_ON_CROSSING, S_CLEAR_POSE, S_CLEAR_CARS, S_CLEAR_CARS_GRID, S_CROSSING_CLEAR, S_NEXT_BUS_STOP, S_TRIM,
	S_UPDATE_LANE, S_TURN_BLOCKED, S_MANEUVER_CLEAR, S_ENTRY_RESERVED, S_TRY_PASS, S_FREE_EXIT, S_STEP_SIGNALS, S_SIGNAL_DEMAND, S_PUBLISH_SIGNAL, S_PRUNE_PED,
	S_TAKE_SNAPSHOT, S_BUILD_GRID, S_BUILD_LEAD, S_PREPARE_PED, S_INDEX_SPACING, S_INDEX_LEAD,
	S_IN_BLOCK, S_BLOCK_CLOSED, S_USES_CROSSING, S_CROSSING_OBSTACLE, S_BLOCK_EXIT_CLEAR, S_CLOSEST, S_INDEX_OK, S_SIGNAL_ASPECT,
	S_LANE_DEMAND, S_BLOCK_ENTRY_DEMAND, S_BEFORE_RED_BLOCK, S_LANE_REACH, S_SIGNAL_EXIT_INFO, S_INCOMING, S_COUNT }
const SCOPE_NAMES: Array[String] = ["step", "_advance", "_leader", "_junction_hold", "_junction_state", "_right_of_way", "_signal_junction_state", "_plan", "_plan_speed", "_bend_speed", "_cruise_speed",
	"_pedestrian_limit", "_ped_signal_limit", "_crossing_limit", "on_crossing", "clear_pose", "clear_cars", "_clear_cars_grid", "_crossing_clear", "_next_bus_stop", "_trim",
	"_update_lane", "_turn_blocked", "_maneuver_clear", "_entry_reserved", "_try_pass", "_free_exit", "_step_signals", "_signal_demand", "_publish_signal", "_prune_ped_demand",
	"_take_snapshot", "_build_spacing_grid", "_build_lead_index", "_prepare_pedestrian_blocks", "_index_spacing_car", "_index_lead_car",
	"_in_block", "_block_closed", "_uses_crossing", "_crossing_obstacle", "_block_exit_clear", "_closest", "_index_ok", "signal_aspect",
	"_lane_demand", "_block_entry_demand", "_before_red_block", "_lane_reach", "_signal_exit_info", "_incoming"]

## What happened inside one `_advance` call (bit mask, reset per call).
const EV_CRUISE := 1  ## reached the speed computation (no early return)
const EV_LEADER := 2  ## looked for a leader
const EV_LEAD_FOUND := 4
const EV_HOLD := 8  ## the junction ahead held, owned or gave way
const EV_JUNCTION := 16  ## junction state was other than "too far away"
const EV_PEDESTRIAN := 32
const EV_PED_SIGNAL := 64
const EV_CROSSING := 128  ## a closed rail block limits the move
const EV_PLAN := 256
const EV_BUS_STOP := 512
const EV_BEND := 1024  ## a bend within the lookahead slows the car
const EV_ON_CROSSING := 2048
const EV_CLEAR_FAIL := 4096  ## the new pose was refused (spacing)

## Mutually exclusive class of one car step, first match wins.
enum { C_IDLE, C_TURNING, C_PASSING, C_ON_CROSSING, C_LEADER, C_BLOCKED, C_NEAR_JUNCTION, C_HAZARD, C_BEND, C_FREE, C_COUNT }
const CLASS_NAMES: Array[String] = ["idle (early return)", "turning in junction", "overtaking", "on rail crossing", "leader within reach", "pose refused (spacing)", "near junction", "zebra/signal/rail/bus-stop limit", "bend ahead", "free straight (fast-path candidate)"]
const CAND_EDGES := [0, 1, 2, 3, 4, 5, 6, 8, 12, 24, 1000]  ## upper bounds of the candidate-set histogram bins

var classify := false
var timed := false
var _c := PackedInt64Array()
var _us := PackedInt64Array()
var _ev := 0
var _cur: Node2D = null  ## the car `_advance` is working on; events of other cars are not counted
var _cls_n := PackedInt64Array()
var _cls_us := PackedInt64Array()
var _cls_steady := PackedInt64Array()
var _cls_far := PackedInt64Array()
var _cls_scope_us := PackedInt64Array()  ## [class * S_COUNT + scope]: inclusive scope time inside the car steps of a class (timed only)
var _hold_hist := PackedInt64Array()
var _cand_hist := PackedInt64Array()
var _cand_sum := 0
var _grid_exact_before := 0
var _allocs := PackedInt64Array()  ## [empty `lead` literal, empty `bus_stop` literal, plan dictionaries, bus-stop results]
var _frame_ids := PackedInt32Array()
var _frame_delta_us := PackedInt32Array()
var _frame_passes := PackedByteArray()
var _frame_us := PackedInt32Array()
var _stats_start: Dictionary = {}
var _frames_in_step := 0


func _init() -> void:
	reset()


func configure(classify_on: bool, timed_on: bool) -> void:
	classify = classify_on
	timed = timed_on


func reset() -> void:
	_c = PackedInt64Array()
	_us = PackedInt64Array()
	_c.resize(S_COUNT)
	_us.resize(S_COUNT)
	_cls_n = PackedInt64Array()
	_cls_us = PackedInt64Array()
	_cls_steady = PackedInt64Array()
	_cls_far = PackedInt64Array()
	for array in [_cls_n, _cls_us, _cls_steady, _cls_far]: array.resize(C_COUNT)
	_cls_scope_us = PackedInt64Array()
	_cls_scope_us.resize(C_COUNT * S_COUNT)
	_hold_hist = PackedInt64Array()
	_hold_hist.resize(6)
	_cand_hist = PackedInt64Array()
	_cand_hist.resize(CAND_EDGES.size())
	_cand_sum = 0
	_allocs = PackedInt64Array()
	_allocs.resize(4)
	_frame_ids = PackedInt32Array()
	_frame_delta_us = PackedInt32Array()
	_frame_passes = PackedByteArray()
	_frame_us = PackedInt32Array()
	_stats_start = Stats.snapshot()


## One frame of road traffic: the delta it was given, the passes it ran, what it cost.
func run_frame(delta: float) -> void:
	if not classify:
		super.run_frame(delta)
		return
	var serial := _substep_serial
	var started := Time.get_ticks_usec()
	super.run_frame(delta)
	_frame_ids.append(Engine.get_process_frames())
	_frame_delta_us.append(int(delta * 1000000.0))
	_frame_passes.append(clampi(_substep_serial - serial, 0, 255))
	_frame_us.append(Time.get_ticks_usec() - started)


func step(delta: float, max_step := FINE_STEP) -> void:
	_c[S_STEP] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super.step(delta, max_step)
	if timed: _us[S_STEP] += Time.get_ticks_usec() - t


func _advance(car: Node2D, delta: float) -> void:
	_c[S_ADVANCE] += 1
	if not classify:
		var t0 := Time.get_ticks_usec() if timed else 0
		super._advance(car, delta)
		if timed: _us[S_ADVANCE] += Time.get_ticks_usec() - t0
		return
	_ev = 0
	var turning: bool = not car.turn.is_empty()
	var passing: bool = car.pass_phase != 0 or car.lane_mix <= -0.6
	var is_bus: bool = car.kind == "bus"
	var near := false
	var far := INF
	var network = world._roads.network
	if car.edge >= 0 and car.edge < network.edges.size():
		var edge: Dictionary = network.edges[car.edge]
		var node: int = edge.to if car.direction > 0 else edge.from
		var trim: float = super._trim(car.edge, node)
		far = edge.length - car.progress
		near = far <= maxf(maxf(PRIORITY_REACH, trim + 50.0), _approach_reach(trim))
	var speed_before: float = car.speed
	var scopes_before := _us.duplicate() if timed else _us
	var started := Time.get_ticks_usec()
	_cur = car
	super._advance(car, delta)
	_cur = null
	var spent := Time.get_ticks_usec() - started
	if timed: _us[S_ADVANCE] += spent
	var cls := C_FREE
	if turning: cls = C_TURNING
	elif (_ev & EV_CRUISE) == 0: cls = C_IDLE
	elif passing: cls = C_PASSING
	elif (_ev & EV_ON_CROSSING) != 0: cls = C_ON_CROSSING
	elif (_ev & EV_LEAD_FOUND) != 0: cls = C_LEADER
	elif (_ev & EV_CLEAR_FAIL) != 0: cls = C_BLOCKED
	elif near or (_ev & (EV_HOLD | EV_JUNCTION | EV_PLAN)) != 0: cls = C_NEAR_JUNCTION
	elif (_ev & (EV_PEDESTRIAN | EV_PED_SIGNAL | EV_CROSSING | EV_BUS_STOP)) != 0: cls = C_HAZARD
	elif (_ev & EV_BEND) != 0: cls = C_BEND
	if timed:
		for scope in S_COUNT:
			if scope != S_STEP and scope != S_ADVANCE: _cls_scope_us[cls * S_COUNT + scope] += _us[scope] - scopes_before[scope]
	_cls_n[cls] += 1
	_cls_us[cls] += spent
	if absf(car.speed - speed_before) < 0.0001: _cls_steady[cls] += 1
	if far > 400.0: _cls_far[cls] += 1
	if (_ev & EV_CRUISE) != 0:
		if turning or car.lane_mix <= -0.6 or passing: _allocs[0] += 1
		if not (is_bus and not turning): _allocs[1] += 1


func _leader(car: Node2D, ignore: Array = _EMPTY) -> Dictionary:
	_c[S_LEADER] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: Dictionary = super._leader(car, ignore)
	if timed: _us[S_LEADER] += Time.get_ticks_usec() - t
	if car == _cur: _ev |= EV_LEADER | (EV_LEAD_FOUND if not result.is_empty() else 0)
	return result


func _junction_hold(car: Node2D, first_in_lane: bool) -> int:
	_c[S_JUNCTION_HOLD] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: int = super._junction_hold(car, first_in_lane)
	if timed: _us[S_JUNCTION_HOLD] += Time.get_ticks_usec() - t
	_hold_hist[result] += 1
	if car == _cur:
		if result != HOLD_NONE: _ev |= EV_JUNCTION
		if result >= HOLD_OWNED: _ev |= EV_HOLD
	return result


func _junction_state(car: Node2D, first_in_lane: bool) -> int:
	_c[S_JUNCTION_STATE] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: int = super._junction_state(car, first_in_lane)
	if timed: _us[S_JUNCTION_STATE] += Time.get_ticks_usec() - t
	return result


func _right_of_way(car: Node2D, node: int, skip_oncoming := false) -> int:
	_c[S_RIGHT_OF_WAY] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: int = super._right_of_way(car, node, skip_oncoming)
	if timed: _us[S_RIGHT_OF_WAY] += Time.get_ticks_usec() - t
	return result


func _signal_junction_state(car: Node2D, first_in_lane: bool, node: int) -> int:
	_c[S_SIGNAL_JUNCTION_STATE] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: int = super._signal_junction_state(car, first_in_lane, node)
	if timed: _us[S_SIGNAL_JUNCTION_STATE] += Time.get_ticks_usec() - t
	return result


func _plan(car: Node2D, node: int, trim: float, exit_index := -1, bend_scale := 1.0, forced_port: Dictionary = {}) -> Dictionary:
	_c[S_PLAN] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: Dictionary = super._plan(car, node, trim, exit_index, bend_scale, forced_port)
	if timed: _us[S_PLAN] += Time.get_ticks_usec() - t
	if car == _cur: _ev |= EV_PLAN
	_allocs[2] += 1
	return result


func _plan_speed(car: Node2D) -> float:
	_c[S_PLAN_SPEED] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: float = super._plan_speed(car)
	if timed: _us[S_PLAN_SPEED] += Time.get_ticks_usec() - t
	return result


func _bend_speed(car: Node2D) -> float:
	_c[S_BEND_SPEED] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: float = super._bend_speed(car)
	if timed: _us[S_BEND_SPEED] += Time.get_ticks_usec() - t
	if result != INF and car == _cur: _ev |= EV_BEND
	return result


func _cruise_speed(car: Node2D, lead: Dictionary) -> float:
	_c[S_CRUISE_SPEED] += 1
	if car == _cur: _ev |= EV_CRUISE
	var t := Time.get_ticks_usec() if timed else 0
	var result: float = super._cruise_speed(car, lead)
	if timed: _us[S_CRUISE_SPEED] += Time.get_ticks_usec() - t
	return result


func _pedestrian_limit(car: Node2D, horizon: float) -> float:
	_c[S_PEDESTRIAN_LIMIT] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: float = super._pedestrian_limit(car, horizon)
	if timed: _us[S_PEDESTRIAN_LIMIT] += Time.get_ticks_usec() - t
	if result >= 0.0 and car == _cur: _ev |= EV_PEDESTRIAN
	return result


func _ped_signal_limit(car: Node2D, first_in_lane: bool) -> float:
	_c[S_PED_SIGNAL_LIMIT] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: float = super._ped_signal_limit(car, first_in_lane)
	if timed: _us[S_PED_SIGNAL_LIMIT] += Time.get_ticks_usec() - t
	if result >= 0.0 and car == _cur: _ev |= EV_PED_SIGNAL
	return result


func _crossing_limit(car: Node2D, horizon := INF, vehicles := true) -> float:
	_c[S_CROSSING_LIMIT] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: float = super._crossing_limit(car, horizon, vehicles)
	if timed: _us[S_CROSSING_LIMIT] += Time.get_ticks_usec() - t
	if result >= 0.0 and car == _cur: _ev |= EV_CROSSING
	return result


func on_crossing(car: Node2D) -> bool:
	_c[S_ON_CROSSING] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super.on_crossing(car)
	if timed: _us[S_ON_CROSSING] += Time.get_ticks_usec() - t
	if result and car == _cur: _ev |= EV_ON_CROSSING
	return result


func clear_pose(car: Node2D, point: Vector2, angle: float, previous := Vector2(INF, INF), previous_angle := INF, allow_lane_pass := false, allow_close_escape := false) -> bool:
	_c[S_CLEAR_POSE] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super.clear_pose(car, point, angle, previous, previous_angle, allow_lane_pass, allow_close_escape)
	if timed: _us[S_CLEAR_POSE] += Time.get_ticks_usec() - t
	if not result and car == _cur: _ev |= EV_CLEAR_FAIL
	return result


func clear_cars(car: Node2D, point: Vector2, angle: float, spacing: float, previous: Vector2, previous_angle: float, ignore_oncoming := true, allow_lane_pass := false, allow_close_escape := false, close_previous := Vector2(INF, INF), close_previous_angle := INF) -> bool:
	_c[S_CLEAR_CARS] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super.clear_cars(car, point, angle, spacing, previous, previous_angle, ignore_oncoming, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle)
	if timed: _us[S_CLEAR_CARS] += Time.get_ticks_usec() - t
	return result


func _clear_cars_grid(car: Node2D, point: Vector2, angle: float, spacing: float, previous: Vector2, previous_angle: float, ignore_oncoming: bool, listed: bool, own_half: float, near_sq: float, allow_lane_pass := false, allow_close_escape := false, close_previous := Vector2(INF, INF), close_previous_angle := INF, skip_bodies := false) -> bool:
	_c[S_CLEAR_CARS_GRID] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._clear_cars_grid(car, point, angle, spacing, previous, previous_angle, ignore_oncoming, listed, own_half, near_sq, allow_lane_pass, allow_close_escape, close_previous, close_previous_angle, skip_bodies)
	if timed: _us[S_CLEAR_CARS_GRID] += Time.get_ticks_usec() - t
	if classify:
		var size := _candidates.size()
		_cand_sum += size
		for bin in CAND_EDGES.size():
			if size <= CAND_EDGES[bin]:
				_cand_hist[bin] += 1
				break
	return result


func _crossing_clear(point: Vector2, angle: float, car: Node2D, previous: Vector2, previous_angle := INF, target_road := -1) -> bool:
	_c[S_CROSSING_CLEAR] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._crossing_clear(point, angle, car, previous, previous_angle, target_road)
	if timed: _us[S_CROSSING_CLEAR] += Time.get_ticks_usec() - t
	return result


func _in_block(car: Node2D, block: Dictionary) -> bool:
	_c[S_IN_BLOCK] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._in_block(car, block)
	if timed: _us[S_IN_BLOCK] += Time.get_ticks_usec() - t
	return result


func _block_closed(block: Dictionary, direction: int, car: Node2D, vehicles := true) -> bool:
	_c[S_BLOCK_CLOSED] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._block_closed(block, direction, car, vehicles)
	if timed: _us[S_BLOCK_CLOSED] += Time.get_ticks_usec() - t
	return result


func _uses_crossing(car: Node2D, crossing: Dictionary, point: Vector2, target_road := -1) -> bool:
	_c[S_USES_CROSSING] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._uses_crossing(car, crossing, point, target_road)
	if timed: _us[S_USES_CROSSING] += Time.get_ticks_usec() - t
	return result


func _crossing_obstacle(point: Vector2, angle: float, car: Node2D, previous: Vector2, previous_angle := INF, target_road := -1) -> Node2D:
	_c[S_CROSSING_OBSTACLE] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: Node2D = super._crossing_obstacle(point, angle, car, previous, previous_angle, target_road)
	if timed: _us[S_CROSSING_OBSTACLE] += Time.get_ticks_usec() - t
	return result


func _block_exit_clear(block: Dictionary, direction: int, car: Node2D) -> bool:
	_c[S_BLOCK_EXIT_CLEAR] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._block_exit_clear(block, direction, car)
	if timed: _us[S_BLOCK_EXIT_CLEAR] += Time.get_ticks_usec() - t
	return result


func _closest(curve: Curve2D, point: Vector2) -> float:
	_c[S_CLOSEST] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: float = super._closest(curve, point)
	if timed: _us[S_CLOSEST] += Time.get_ticks_usec() - t
	return result


func _index_ok() -> bool:
	_c[S_INDEX_OK] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._index_ok()
	if timed: _us[S_INDEX_OK] += Time.get_ticks_usec() - t
	return result


func signal_aspect(node: int, arm: int) -> int:
	_c[S_SIGNAL_ASPECT] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: int = super.signal_aspect(node, arm)
	if timed: _us[S_SIGNAL_ASPECT] += Time.get_ticks_usec() - t
	return result


func _lane_demand(key: int) -> bool:
	_c[S_LANE_DEMAND] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._lane_demand(key)
	if timed: _us[S_LANE_DEMAND] += Time.get_ticks_usec() - t
	return result


func _block_entry_demand(key: int) -> bool:
	_c[S_BLOCK_ENTRY_DEMAND] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._block_entry_demand(key)
	if timed: _us[S_BLOCK_ENTRY_DEMAND] += Time.get_ticks_usec() - t
	return result


func _before_red_block(key: int, car: Node2D) -> bool:
	_c[S_BEFORE_RED_BLOCK] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._before_red_block(key, car)
	if timed: _us[S_BEFORE_RED_BLOCK] += Time.get_ticks_usec() - t
	return result


func _lane_reach(key: int) -> float:
	_c[S_LANE_REACH] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: float = super._lane_reach(key)
	if timed: _us[S_LANE_REACH] += Time.get_ticks_usec() - t
	return result


func _signal_exit_info(block: Dictionary, direction: int) -> Dictionary:
	_c[S_SIGNAL_EXIT_INFO] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: Dictionary = super._signal_exit_info(block, direction)
	if timed: _us[S_SIGNAL_EXIT_INFO] += Time.get_ticks_usec() - t
	return result


func _incoming(key: int) -> Array:
	_c[S_INCOMING] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: Array = super._incoming(key)
	if timed: _us[S_INCOMING] += Time.get_ticks_usec() - t
	return result


func _next_bus_stop(car: Node2D) -> Dictionary:
	_c[S_NEXT_BUS_STOP] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: Dictionary = super._next_bus_stop(car)
	if timed: _us[S_NEXT_BUS_STOP] += Time.get_ticks_usec() - t
	_allocs[3] += 1
	if not result.is_empty() and car == _cur: _ev |= EV_BUS_STOP
	return result


func _trim(edge_id: int, node: int, raised := true) -> float:
	_c[S_TRIM] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: float = super._trim(edge_id, node, raised)
	if timed: _us[S_TRIM] += Time.get_ticks_usec() - t
	return result


func _update_lane(car: Node2D, delta: float, edge: Dictionary) -> void:
	_c[S_UPDATE_LANE] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._update_lane(car, delta, edge)
	if timed: _us[S_UPDATE_LANE] += Time.get_ticks_usec() - t


func _turn_blocked(car: Node2D, plan: Dictionary = {}, vehicles := true) -> bool:
	_c[S_TURN_BLOCKED] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._turn_blocked(car, plan, vehicles)
	if timed: _us[S_TURN_BLOCKED] += Time.get_ticks_usec() - t
	return result


func _maneuver_clear(car: Node2D, plan: Dictionary) -> bool:
	_c[S_MANEUVER_CLEAR] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._maneuver_clear(car, plan)
	if timed: _us[S_MANEUVER_CLEAR] += Time.get_ticks_usec() - t
	return result


func _entry_reserved(plan: Dictionary) -> bool:
	_c[S_ENTRY_RESERVED] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._entry_reserved(plan)
	if timed: _us[S_ENTRY_RESERVED] += Time.get_ticks_usec() - t
	return result


func _try_pass(car: Node2D, delta: float, lead: Dictionary) -> void:
	_c[S_TRY_PASS] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._try_pass(car, delta, lead)
	if timed: _us[S_TRY_PASS] += Time.get_ticks_usec() - t


func _free_exit(car: Node2D) -> void:
	_c[S_FREE_EXIT] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._free_exit(car)
	if timed: _us[S_FREE_EXIT] += Time.get_ticks_usec() - t


func _step_signals(dt: float) -> void:
	_c[S_STEP_SIGNALS] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._step_signals(dt)
	if timed: _us[S_STEP_SIGNALS] += Time.get_ticks_usec() - t


func _signal_demand(info: Dictionary) -> Array:
	_c[S_SIGNAL_DEMAND] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: Array = super._signal_demand(info)
	if timed: _us[S_SIGNAL_DEMAND] += Time.get_ticks_usec() - t
	return result


func _publish_signal(node: int) -> bool:
	_c[S_PUBLISH_SIGNAL] += 1
	var t := Time.get_ticks_usec() if timed else 0
	var result: bool = super._publish_signal(node)
	if timed: _us[S_PUBLISH_SIGNAL] += Time.get_ticks_usec() - t
	return result


func _prune_ped_demand(node: int) -> void:
	_c[S_PRUNE_PED] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._prune_ped_demand(node)
	if timed: _us[S_PRUNE_PED] += Time.get_ticks_usec() - t


func _take_snapshot() -> void:
	_c[S_TAKE_SNAPSHOT] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._take_snapshot()
	if timed: _us[S_TAKE_SNAPSHOT] += Time.get_ticks_usec() - t


func _build_spacing_grid() -> void:
	_c[S_BUILD_GRID] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._build_spacing_grid()
	if timed: _us[S_BUILD_GRID] += Time.get_ticks_usec() - t


func _build_lead_index() -> void:
	_c[S_BUILD_LEAD] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._build_lead_index()
	if timed: _us[S_BUILD_LEAD] += Time.get_ticks_usec() - t


func _prepare_pedestrian_blocks() -> void:
	_c[S_PREPARE_PED] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._prepare_pedestrian_blocks()
	if timed: _us[S_PREPARE_PED] += Time.get_ticks_usec() - t


func _index_spacing_car(car: Node2D) -> void:
	_c[S_INDEX_SPACING] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._index_spacing_car(car)
	if timed: _us[S_INDEX_SPACING] += Time.get_ticks_usec() - t


func _index_lead_car(car: Node2D) -> void:
	_c[S_INDEX_LEAD] += 1
	var t := Time.get_ticks_usec() if timed else 0
	super._index_lead_car(car)
	if timed: _us[S_INDEX_LEAD] += Time.get_ticks_usec() - t


## Cost of the instrument itself, in microseconds per call, measured here with the
## same GDScript constructs it uses: one clock read, one wrapper call that only calls
## through, and one empty Dictionary literal (what `_advance` allocates per car step).
static func calibrate(loops := 200000) -> Dictionary:
	var out := {}
	var started := Time.get_ticks_usec()
	var sink := 0
	for i in loops: sink += Time.get_ticks_usec()
	out.clock_read_us = float(Time.get_ticks_usec() - started) / loops
	started = Time.get_ticks_usec()
	for i in loops: sink += i
	out.empty_loop_us = float(Time.get_ticks_usec() - started) / loops
	started = Time.get_ticks_usec()
	var holder: Dictionary
	for i in loops: holder = {}
	out.empty_dictionary_us = float(Time.get_ticks_usec() - started) / loops
	started = Time.get_ticks_usec()
	var counters := PackedInt64Array()
	counters.resize(4)
	for i in loops: counters[1] += 1
	out.counter_increment_us = float(Time.get_ticks_usec() - started) / loops
	out.sink = sink + holder.size()
	return out


## Everything gathered since `reset`, as plain data for the result JSON.
func report() -> Dictionary:
	var scopes := {}
	for id in S_COUNT:
		if _c[id] == 0: continue
		scopes[SCOPE_NAMES[id]] = {"calls": _c[id], "us": _us[id] if timed else -1}
	var classes := {}
	for id in C_COUNT:
		var inside := {}
		if timed:
			for scope in S_COUNT:
				var spent: int = _cls_scope_us[id * S_COUNT + scope]
				if spent > 0: inside[SCOPE_NAMES[scope]] = spent
		classes[CLASS_NAMES[id]] = {"steps": _cls_n[id], "us": _cls_us[id], "steady_speed": _cls_steady[id], "far_from_junction": _cls_far[id], "scope_us": inside}
	var edges := {}
	for bin in CAND_EDGES.size(): edges["<=%d" % CAND_EDGES[bin]] = _cand_hist[bin]
	var stats_now: Dictionary = Stats.snapshot()
	var stats := {}
	for key in stats_now: stats[key] = stats_now[key] - int(_stats_start.get(key, 0))
	var holds := {}
	var hold_names := ["none", "own", "free", "owned", "give_way"]
	for i in hold_names.size(): holds[hold_names[i]] = _hold_hist[i]
	return {"scopes": scopes, "classes": classes, "candidate_sizes": edges, "candidate_sum": _cand_sum, "holds": holds, "stats": stats,
		"allocs": {"empty_lead_literal": _allocs[0], "empty_bus_stop_literal": _allocs[1], "plan_dictionaries": _allocs[2], "next_bus_stop_results": _allocs[3]},
		"frames": {"ids": Array(_frame_ids), "delta_us": Array(_frame_delta_us), "passes": Array(_frame_passes), "us": Array(_frame_us)}, "timed": timed, "classify": classify}
