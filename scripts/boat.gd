extends Node2D
## A small sailboat toy. It waits at a reachable pier or sails on its own.
## A short tap switches the mode and a drag carries it.
## Navigation lives in LakeNavigation (water shared with the map view); this node
## only follows the waypoints.

const Art := preload("res://scripts/boat_art.gd")
const LakeNavigation := preload("res://scripts/lake_navigation.gd")
const BoatWake := preload("res://scripts/boat_wake.gd")
const WorldScale := preload("res://scripts/world_scale.gd")
const Pier := preload("res://scripts/pier.gd")

const MODE_WAIT := "wait"
const MODE_SAIL := "sail"
## Boats whose 2D drawing was skipped while the window culled the 2D world (3D);
## the view calls `redraw_after_cull` on them when the map is shown again.
const CULLED_DRAWS := "boat_culled_draws"
## Calm cruising speed in map units per second; one hull length takes about two
## seconds.
const MAX_SPEED := 34.0
const ACCEL := 16.0
const BRAKE := 38.0
## The sharpest turn the boat takes, in radians per second.
const TURN_RATE := 0.8
## Heading error, in radians, at which the boat slows to a crawl.
const SLOW_TURN := 1.25
## Distance at which a waypoint counts as reached, in map units.
const ARRIVE := 24.0
## Half length of the boat between the waypoints of a path.
const HULL_RADIUS := Art.HULL_RADIUS
## The wake's bends, in 3D world units; also the largest cached variant.
const WAKE_BENDS := [2.2, 3.6, 6.0, 12.0]
const WAKE_MIN_SPEED := 6.0
## Seconds to wait after no safe target was found before trying again.
const RETRY_DELAY := 2.0
const MAP_SCALE := WorldScale.MAP_SCALE
const DOCK_SPEED := 12.0
const DOCK_ALIGNMENT := 0.001
## The two places on the stern bench, in map units, side by side across the beam.
## A passenger child sits at its seat's place; index 0 is the port side.
const SEAT_LOCALS := [Vector2(-15, -7.5), Vector2(-15, 7.5)]
## Seated figures turn their heads to the bow and shrink, so two fit across the beam.
const SEAT_TURN := PI * 0.5
const SEAT_FIGURE_SCALE := 0.62
const TRANSFER_SCAN := 0.4
const BOARD_WALK_SPEED := 60.0
const StreamNetwork := preload("res://scripts/stream_network.gd")
## Cruising speed on a stream, in map units per second; the lake is faster.
const STREAM_SPEED := 22.0
## Turning on the spot, in radians per second.
const TURN_IN_PLACE := 1.0
## Seconds before a boat that has just turned may be turned by a meeting again.
const TURN_COOLDOWN := 3.0
## Centre-to-centre gap kept behind a boat ahead on the same stream (no overtaking).
const FOLLOW_GAP := 96.0
## Seconds a boat may stand still on its way before it turns round.
const STUCK_LIMIT := 8.0
## How far ahead a stream boat looks for a bend before it slows.
const STREAM_LOOK := 30.0
## The least distance along the stream for a random goal on the same stream segment.
const STREAM_GOAL_MIN := 60.0
## Half the stream water, less the hull margin: the widest wake that stays in the water.
const STREAM_WAKE_HALF := 18.0
## Begin folding before the first point where any part of the hull can be below the deck.
const FOLD_APPROACH := 14.0
## Fold speed of the mast, as a fraction of its whole travel per second.
const FOLD_RATE := 2.5
## In a passing pool each boat keeps to its own side, this far from the centre line.
const POOL_LANE := 30.0
## Sideways speed, in map units per second, of a boat moving over to or from its lane.
const POOL_SHIFT_SPEED := 30.0
## Retries a boat waits in a pool for its own goal before it may pick another.
const POOL_PATIENCE := 20
## A boat held in a pool stops with its whole hull inside it, so it never reaches over the entrance.
const HULL_HALF := Art.LENGTH * 0.5
## Seconds a sailing boat must stand still in traffic before showing the hourglass.
const WAIT_ICON_DELAY := 3.0
const WAIT_MOVE_SPEED := 1.5
const WAIT_TURN_RATE := 0.1

var world
var mode := MODE_WAIT
## Radius of the whole hull on the water; every waypoint keeps this far from the bank.
var radius := HULL_RADIUS
var speed := 0.0
var held := false:
	set(value):
		held = value
		if held: _wait_time = 0.0
		_update_map_layer()
## Only the first boat of a lake sails; a carried extra one stays a toy.
var autonomous := true
## False on the bank, on ice, or when the lake was erased under the boat.
var on_water := false
var frozen := false
## Bend of the wake in 3D world units, signed by the turn; 0 is a straight wake.
var wake_bend := 0.0
var wake_phase := 0
var wake_visible := false
var nav: LakeNavigation = null
var part := -1
## Deep water of the lake (the layer the 3D wake belongs to), in map units.
var deep: Array = []
var _target := Vector2.INF
var _path := PackedVector2Array()
var _waypoint := 0
var _water_revision := -1
var _scene_frozen := false
var _restored_route := false
var _retry_in := 0.0
var _retry_restored := false
var _bob := 0.0
var _rng := RandomNumberGenerator.new()
var _seed_salt := 20261123
var _wake_model
var _pier_revision := -1
var _piers: Array = []
var _transit: LakeNavigation
var _dock: Node2D
var _dock_route := PackedVector2Array()
var _dock_leg := 1
## The seats on the bench: the figure sitting in each, or null. Cargo is reparented
## to the boat while seated and remains in world._cargo. Use the helpers below.
var seats: Array = [null, null]
## The pier each seated figure boarded at, so a cancelled trip is not an arrival.
var _seat_origin: Array = [null, null]
var _transfer_phase := ""
var _transfer_source: Node2D = null
var _transfer_destination: Node2D = null
var _transfer_walker: Node2D = null
var _transfer_scan_in := 0.0
var _board_grace := 0.0
## Stream state. A boat on a stream is at arc length `_s_u` of the stream path `_s_path`,
## moving `_s_dir` (+1 along the path, -1 against it). On a lake these stay unused.
var on_stream := false:
	set(value):
		on_stream = value
		_update_map_layer()
var _s_path := -1
var _s_u := 0.0
var _s_dir := 1
var _s_segment := -1
var _stream_graph: StreamNetwork
var _s_turning := false
var _s_turn_target := 0.0
var _s_cooldown := 0.0
var _s_stuck := 0.0
## Lake index while the boat sails a lake (-1 otherwise).
var _lake := -1
## The way planned through the stream network: legs (see StreamNetwork._legs), the leg in
## progress and the goal. Empty means no network route is in use.
var _net_route: Array = []
var _net_leg := 0
var _net_goal: Dictionary = {}
var _leg_walking := false
## Occupancy as the traffic keeps it (read by StreamTraffic, written only there).
var traffic_segment := -1
var traffic_dir := 0
## Sideways offset from the stream centre line (0 except in a passing pool).
var _lateral := 0.0
## Fold of the mast under a low deck, from 0 (raised) to 1 (folded); see mast_fold_target().
var _fold := 0.0
## Retries made while waiting in a pool for the goal to clear.
var _pool_waits := 0
## Position in the world's boat list; a meeting turns the boat with the lower rank.
var traffic_rank := 0
var _wait_time := 0.0


func _ready() -> void:
	_update_map_layer()
	_pick_seed()

## One up-to-date redraw of a boat whose drawing was skipped in 3D.
func redraw_after_cull() -> void:
	remove_from_group(CULLED_DRAWS)
	queue_redraw()

func _update_map_layer() -> void:
	# Stream water is drawn first at -3, then the boat, then the roads and footpaths.
	z_index = -3 if on_stream and not held else 1


## Each boat keeps its own decision sequence, so a saved boat sails the same way.
func _pick_seed() -> void:
	_rng.seed = hash(Vector3i(int(rotation * 1000.0), int(position.x) ^ int(position.y), _seed_salt))


func set_seed(salt: int) -> void:
	_seed_salt = salt
	_pick_seed()


func toggle_mode() -> bool:
	# A boat stranded outside the water cannot sail.
	if mode == MODE_WAIT and not autonomous: return false
	# A transfer keeps its route; only the mode to resume afterwards changes.
	_wait_time = 0.0
	if _transfer_phase != "" or has_passengers():
		mode = MODE_SAIL if mode == MODE_WAIT else MODE_WAIT
		queue_redraw()
		return true
	mode = MODE_SAIL if mode == MODE_WAIT else MODE_WAIT
	_clear_dock()
	_target = Vector2.INF
	_path = PackedVector2Array()
	_waypoint = 0
	_drop_route()
	_retry_in = 0.0
	_retry_restored = false
	queue_redraw()
	return true


func sailing() -> bool:
	return autonomous and mode == MODE_SAIL and on_water and not frozen and not held


## True while a sailing boat has stood still in traffic long enough to show the hourglass.
func waiting() -> bool:
	return sailing() and _wait_time > WAIT_ICON_DELAY


func mode_icon() -> String:
	if not sailing(): return "wait"
	return "hourglass" if waiting() else "sail"


## A point on the hull for a tap or a grab, in map units.
func hit_test(point: Vector2, reach := 0.0) -> bool:
	var local := to_local(point)
	if absf(local.x) <= Art.LENGTH * 0.5 + reach and absf(local.y) <= Art.HALF_WIDTH + reach:
		return true
	# A fingertip near the raised bow or the mode mark still finds the boat.
	return local.distance_to(Vector2(0, -34)) <= 18.0 + reach


func _process(delta: float) -> void:
	if world == null or held: return
	world.begin_traffic_frame()
	# Water and season are re-read even while paused, so the pose never goes stale.
	_refresh_water()
	_prune_seats()
	var deck_distance := _mast_deck_distance()
	_fold = 1.0 if deck_distance <= 0.0 else move_toward(_fold, float(deck_distance <= FOLD_APPROACH), FOLD_RATE * delta)
	if world.simulation_paused:
		wake_visible = false
		wake_bend = 0.0
		return
	_bob += delta
	var before_pos := position
	var before_rot := rotation
	_step_motion(delta)
	_update_wait(delta, before_pos, before_rot)


func _step_motion(delta: float) -> void:
	if frozen:
		speed = 0.0
		wake_visible = false
		_wake_tick()
		return
	if on_stream:
		_stream_tick(delta)
		_wake_tick()
		return
	if not autonomous or not on_water:
		_brake(delta)
		wake_visible = false
		return
	_scan_for_transfer(delta)
	if _transfer_phase != "" or has_passengers():
		_transfer_tick(delta)
		_wake_tick()
		return
	if _dock != null:
		_follow_pier(delta)
		wake_visible = false
		return
	if mode == MODE_WAIT:
		_follow_pier(delta)
		wake_visible = false
		return
	var lane := _current_lane()
	if lane != null and lane.blocks_turn(position):
		var access: Dictionary = lane.access()
		if not position.is_equal_approx(access.approach):
			_pier_step(access.approach, access.heading, DOCK_SPEED, delta, true)
			wake_visible = false
			return
	_follow(delta)
	_wake_tick()


func _update_wait(delta: float, before_pos: Vector2, before_rot: float) -> void:
	if delta <= 0.0: return
	var was_waiting := waiting()
	if not sailing() or _transfer_phase == "boarding":
		_wait_time = 0.0
	elif before_pos.distance_to(position) <= WAIT_MOVE_SPEED * delta and absf(angle_difference(before_rot, rotation)) <= WAIT_TURN_RATE * delta:
		_wait_time += delta
	else:
		_wait_time = 0.0
	if waiting() != was_waiting:
		queue_redraw()


## The reached pier, or null while approaching, frozen or carried.
func docked_pier() -> Node2D:
	if world == null or held or frozen or not on_water or speed > 0.0: return null
	for pier in _piers:
		var access: Dictionary = pier.access()
		if not access.is_empty() and pier in world._features and position.is_equal_approx(access.berth) and absf(angle_difference(rotation, access.heading)) < DOCK_ALIGNMENT:
			return pier
	return null


## Commands the same slow manoeuvre used by waiting mode. Call once per trip;
## an edit or a load can invalidate the route and requires a new decision.
func request_dock(pier: Node2D) -> bool:
	if world == null or held or not autonomous or world._season == "winter": return false
	_refresh_water()
	var route: Dictionary = world.route_to_pier(position, pier)
	if route.is_empty(): return false
	_target = Vector2.INF
	_path = PackedVector2Array()
	_waypoint = 0
	_dock = pier
	_dock_route = route.points
	_dock_leg = 1
	wake_visible = false
	wake_bend = 0.0
	queue_redraw()
	return true


func _current_lane() -> Node2D:
	for pier in _piers:
		if pier.in_lane(position): return pier
	return null


func _clear_dock() -> void:
	_dock = null
	_dock_route = PackedVector2Array()
	_dock_leg = 1


## Seated passengers, in seat order. A figure still walking to a seat is not one yet.
func passengers() -> Array:
	var result: Array = []
	for seat in seats.size():
		if _seat_taken(seat): result.append(seats[seat])
	return result


func has_passengers() -> bool:
	return not passengers().is_empty()


func has_free_seat() -> bool:
	return free_seat_index() >= 0


func free_seat_index() -> int:
	for seat in seats.size():
		if not _seat_taken(seat): return seat
	return -1


func seat_index_of(item) -> int:
	for seat in seats.size():
		if _seat_taken(seat) and seats[seat] == item: return seat
	return -1


## Puts a figure on a free seat, as loading does.
func seat_item(item: Node2D, seat: int) -> void:
	seats[seat] = item
	_seat_origin[seat] = null


## Takes a figure off its seat, for a drag or a cancelled drag. Returns the seat it
## left, or -1.
func unseat(item) -> int:
	var seat := seat_index_of(item)
	if seat >= 0:
		seats[seat] = null
		_seat_origin[seat] = null
	return seat


func clear_seats() -> void:
	for seat in seats.size():
		seats[seat] = null
		_seat_origin[seat] = null


func _seat_taken(seat: int) -> bool:
	var item = seats[seat]
	return is_instance_valid(item) and item.get_parent() == self


## A figure that left its seat by other means (deleted, moved) frees the seat; any
## trip in progress is dropped, because its passenger count changed.
func _prune_seats() -> void:
	var lost := false
	for seat in seats.size():
		if _seat_taken(seat): continue
		if seats[seat] != null: lost = true
		seats[seat] = null
		_seat_origin[seat] = null
	if lost: _reset_transfer()


## The pier this boat sails for on a passenger run: the pier a passenger aboard rides
## to, else the pier it fetches from. Null outside such a run.
func service_pier() -> Node2D:
	if not autonomous or not on_water or frozen or held or _transfer_phase == "stalled": return null
	var riding := _riding_pier()
	if riding != null: return riding
	if _transfer_phase == "to_source" or _transfer_phase == "boarding":
		return _valid_source_pier()
	return null


## True while the boat fetches or carries a passenger on a service run.
func in_service_run() -> bool:
	return service_pier() != null


## The pier of a passenger aboard that the boat sails for, or else the first
## passenger's pier. A figure boarding later does not change the flag.
func _riding_pier() -> Node2D:
	var aboard := passengers()
	if aboard.is_empty(): return null
	if _valid_pier(_transfer_destination):
		for item in aboard:
			if item.trip_to == _transfer_destination: return _transfer_destination
	for item in aboard:
		if _valid_pier(item.trip_to): return item.trip_to
	return null


## The flag index of service_pier(), or -1 when the boat is not on a run.
func service_flag() -> int:
	var pier := service_pier()
	return pier.flag if pier != null else -1


## Passengers board where the boat docks; a figure starts a pick-up trip only while
## the boat carries nobody.
func _scan_for_transfer(delta: float) -> void:
	if not autonomous or _transfer_phase != "" or has_passengers(): return
	if _transfer_scan_in > 0.0:
		_transfer_scan_in = maxf(0.0, _transfer_scan_in - delta)
		if _transfer_scan_in > 0.0: return
	_transfer_scan_in = TRANSFER_SCAN
	for item in world._cargo:
		var source = item.get_parent()
		if not source is Pier or not _piers.has(source): continue
		if not _boardable(item, source): continue
		_transfer_source = source
		_transfer_walker = item
		_transfer_phase = "to_source"
		if docked_pier() == source:
			_begin_boarding()
		elif not request_dock(source):
			_reset_transfer()
		return


## A figure may board only at the pier where it waits, when it wants another
## reachable pier of this lake and is not walking already.
func _boardable(item, dock: Node2D) -> bool:
	if not is_instance_valid(item) or item == world._dragged_cargo: return false
	if item.character_kind.is_empty() or not item.visible or item.is_moving() or item.arrived: return false
	if item.get_parent() != dock or not _valid_pier(dock): return false
	var wanted = item.trip_to
	if wanted == dock or not _valid_pier(wanted): return false
	return not world.pier_route(dock, wanted).is_empty()


## Starts boarding the first figure waiting at this docked pier that can board.
func _board_here(dock: Node2D) -> bool:
	if not has_free_seat() or not _valid_pier(dock): return false
	for item in world._cargo:
		if not _boardable(item, dock): continue
		_transfer_source = dock
		_transfer_walker = item
		_transfer_phase = "to_source"
		_begin_boarding()
		if _transfer_phase == "boarding": return true
		_reset_transfer()
		return false
	return false


func _transfer_tick(delta: float) -> void:
	_board_grace = maxf(0.0, _board_grace - delta)
	# A stalled boat waits a whole second before another route search.
	if _transfer_phase == "stalled":
		_retry_stalled(delta)
		return
	if _transfer_phase == "boarding":
		_poll_boarding()
		return
	var dock := docked_pier()
	if dock != null:
		# Passengers leave before anyone boards, but a full pier must not block boarding:
		# a figure boarding from it frees a waiting place for the passenger aboard.
		var blocked := _unload_here(dock)
		if _board_here(dock): return
		if blocked: return
	if has_passengers():
		_transfer_phase = "to_destination"
		_drive_passengers(delta)
		return
	if _transfer_phase == "to_source":
		if not _valid_source() or not is_instance_valid(_transfer_walker) or _transfer_walker.get_parent() != _transfer_source:
			_reset_transfer()
			return
		if dock == _transfer_source:
			# Boarding was tried above; nobody can board here now.
			_reset_transfer()
		else:
			_drive_to(_transfer_source, delta)
		return
	_reset_transfer()


func _begin_boarding() -> void:
	if _transfer_phase == "boarding": return
	if not _valid_source() or not is_instance_valid(_transfer_walker) or not has_free_seat(): return
	if docked_pier() != _transfer_source: return
	if not _refresh_transfer_destination():
		_reset_transfer()
		return
	_transfer_phase = "boarding"
	_transfer_walker.arrived = false
	var target: Vector2 = _transfer_source.to_local(_transfer_source.transfer_point())
	var duration := clampf(_transfer_walker.position.distance_to(target) / BOARD_WALK_SPEED, 0.35, 1.4)
	_transfer_walker.walk_to(target, duration)
	# The freshly created tween has not ticked yet; do not mistake it for a
	# walker that stopped far from the boat.
	_board_grace = 0.2


func _poll_boarding() -> void:
	if not _valid_source() or not is_instance_valid(_transfer_walker) or not has_free_seat():
		_reset_transfer()
		return
	if _transfer_walker.get_parent() != _transfer_source or docked_pier() != _transfer_source:
		_reset_transfer()
		return
	if not _refresh_transfer_destination():
		_reset_transfer()
		return
	if _board_grace > 0.0: return
	if _transfer_walker.is_moving(): return
	var target: Vector2 = _transfer_source.transfer_point()
	if _transfer_walker.global_position.distance_to(target) > 3.0:
		_reset_transfer()
		return
	var item = _transfer_walker
	var seat := free_seat_index()
	_transfer_walker = null
	seats[seat] = item
	_seat_origin[seat] = _transfer_source
	item.arrived = false
	item.set_wish("")
	item.place(self, SEAT_LOCALS[seat], true)
	# The next figure at this pier, or the sail to the nearest destination, follows.
	_transfer_phase = "to_destination"


## Passengers bound for this pier step off here. Those without a free place stay
## aboard; the function reports true while some of them still wait.
func _unload_here(dock: Node2D) -> bool:
	var waiting := false
	for seat in seats.size():
		if not _seat_taken(seat): continue
		var wanted = seats[seat].trip_to
		if not is_instance_valid(wanted) or wanted != dock: continue
		if not _disembark_seat(seat, dock): waiting = true
	return waiting


## Steps one passenger onto the pier if it has a place; false keeps them aboard.
func _disembark_seat(seat: int, destination: Node2D) -> bool:
	var spot := _free_pier_spot(destination)
	# A truly full pier keeps the passenger aboard until a place frees up.
	if spot == Vector2.INF: return false
	var item = seats[seat]
	# A fallback back to the boarding pier is a cancelled trip, not an arrival.
	var origin = _seat_origin[seat]
	var returned: bool = is_instance_valid(origin) and origin == destination
	seats[seat] = null
	_seat_origin[seat] = null
	item.arrived = not returned
	item.trip_to = null
	item.set_wish("")
	var from: Vector2 = destination.transfer_point()
	item.place(destination, destination.to_local(from), false)
	var target := destination.to_local(spot)
	var duration := clampf(from.distance_to(spot) / BOARD_WALK_SPEED, 0.35, 1.2)
	item.walk_to(target, duration)
	return true


## Used when the child removes the boat: every passenger is put on a pier or, with
## no pier left, on the ground instead of disappearing with the toy.
func release_passenger_safely() -> void:
	var walker = _transfer_walker if is_instance_valid(_transfer_walker) else null
	if walker != null and walker.get_parent() is Pier:
		# A figure still walking to a seat returns to the pier instead of walking to nothing.
		var pier: Node2D = walker.get_parent()
		var walker_spot := _free_pier_spot(pier)
		if walker_spot == Vector2.INF: walker_spot = pier.entry_point()
		walker.set_wish("")
		walker.place(pier, pier.to_local(walker_spot), false)
	for seat in seats.size():
		if not _seat_taken(seat): continue
		var item = seats[seat]
		seats[seat] = null
		_seat_origin[seat] = null
		_set_down(item)
	_reset_transfer()


## A passenger lifted from a seat returns to it when its drag is cancelled. When that
## seat is taken meanwhile, another free seat takes it; a full boat sets it down as a
## release does.
func return_passenger(item, seat: int) -> void:
	var target := seat if seat >= 0 and seat < seats.size() and not _seat_taken(seat) else free_seat_index()
	if target < 0:
		_set_down(item)
		return
	seat_item(item, target)
	item.place(self, SEAT_LOCALS[target], true)


## Puts a passenger on the nearest pier with a free place, or on the ground when no
## pier is left, and ends the trip.
func _set_down(item) -> void:
	item.arrived = false
	item.trip_to = null
	item.set_wish("")
	var best: Node2D = null
	var spot := Vector2.ZERO
	for pier in _piers:
		if not is_instance_valid(pier) or pier.access().is_empty(): continue
		spot = _free_pier_spot(pier)
		if spot == Vector2.INF: continue
		best = pier
		break
	if best != null:
		item.place(best, best.to_local(spot), false)
	else:
		item.place(world._cargo_layer, world._cargo_layer.to_local(position), false)


## A free waiting place, the dry entry as a fallback, or Vector2.INF when the
## pier is genuinely full.
func _free_pier_spot(pier: Node2D) -> Vector2:
	return pier.free_disembark_spot()


func _valid_source() -> bool:
	return _valid_pier(_transfer_source)


func _valid_source_pier() -> Node2D:
	return _transfer_source if _valid_source() else null


## A pier this lake serves: still in the world, with a usable approach.
func _valid_pier(pier) -> bool:
	return is_instance_valid(pier) and pier is Pier and pier in world._features and _piers.has(pier) and not pier.access().is_empty()


## The waiting figure may change or lose its wish while the boat docks. Use the
## live wish before the walk starts and again before it steps aboard.
func _refresh_transfer_destination() -> bool:
	if not _valid_source() or not is_instance_valid(_transfer_walker): return false
	var wanted = _transfer_walker.trip_to
	if not _valid_pier(wanted) or wanted == _transfer_source: return false
	if world.pier_route(_transfer_source, wanted).is_empty(): return false
	return true


## Every passenger on board is delivered to a pier it can still reach. One whose
## pier vanished or cannot be reached goes to another reachable pier, or back to its
## boarding pier. With neither, the boat stalls. Returns false when it stalled.
func _reroute_passengers() -> bool:
	for seat in seats.size():
		if not _seat_taken(seat): continue
		var item = seats[seat]
		if _passenger_route_ok(item.trip_to): continue
		var alternate := _find_reachable_pier()
		var origin = _seat_origin[seat]
		if alternate == null and _valid_pier(origin): alternate = origin
		if alternate == null:
			_stall()
			return false
		item.trip_to = alternate
	return true


func _passenger_route_ok(pier) -> bool:
	if not _valid_pier(pier): return false
	if _dock == pier and not _dock_route.is_empty(): return true
	return not world.route_to_pier(position, pier).is_empty()


## The reachable destination of a passenger nearest by route. The pier already being
## sailed to stays chosen, so the course does not flip between two piers.
func _nearest_passenger_pier() -> Node2D:
	var best: Node2D = null
	var best_length := INF
	for item in passengers():
		var pier = item.trip_to
		if not _valid_pier(pier): continue
		if pier == _transfer_destination and _dock == pier and not _dock_route.is_empty(): return pier
		var route: Dictionary = world.route_to_pier(position, pier)
		if route.is_empty() or route.length >= best_length: continue
		best_length = route.length
		best = pier
	return best


func _drive_passengers(delta: float) -> void:
	if not _reroute_passengers(): return
	var destination := _nearest_passenger_pier()
	if destination == null:
		_stall()
		return
	_transfer_destination = destination
	_drive_to(destination, delta)


func _find_reachable_pier() -> Node2D:
	var best: Node2D = null
	var best_length := INF
	for pier in _piers:
		if not is_instance_valid(pier) or pier.access().is_empty(): continue
		var route: Dictionary = world.route_to_pier(position, pier)
		if route.is_empty(): continue
		if route.length < best_length:
			best_length = route.length
			best = pier
	return best


func _drive_to(pier: Node2D, delta: float) -> void:
	if not is_instance_valid(pier) or not _piers.has(pier) or pier.access().is_empty():
		_stall()
		return
	if docked_pier() == pier: return
	if _dock != pier or _dock_route.is_empty():
		if not request_dock(pier):
			_stall()
			return
	_follow_pier(delta)


func _stall() -> void:
	_transfer_phase = "stalled"
	_transfer_scan_in = 1.0
	_stop()


func _retry_stalled(delta: float) -> void:
	if _transfer_scan_in > 0.0:
		_transfer_scan_in = maxf(0.0, _transfer_scan_in - delta)
		if _transfer_scan_in > 0.0: return
	_transfer_scan_in = 1.0
	if has_passengers():
		_transfer_phase = "to_destination"
		_drive_passengers(delta)
		return
	if is_instance_valid(_transfer_walker) and _valid_source() and _transfer_walker.get_parent() == _transfer_source:
		_transfer_phase = "to_source"
		_drive_to(_transfer_source, delta)
		return
	_reset_transfer()


func _reset_transfer() -> void:
	_transfer_phase = ""
	_transfer_source = null
	_transfer_destination = null
	_transfer_walker = null
	_transfer_scan_in = 0.0
	_board_grace = 0.0


func _follow_pier(delta: float) -> void:
	var docked := docked_pier()
	if docked != null and (_dock == null or _dock == docked):
		_clear_dock()
		speed = 0.0
		return
	if _dock == null or _dock_route.is_empty():
		if _piers.is_empty() or _retry_in > 0.0:
			_retry_in = maxf(0.0, _retry_in - delta)
			_brake(delta)
			return
		var length := INF
		for pier in _piers:
			var route: Dictionary = world.route_to_pier(position, pier)
			if route.is_empty() or route.length >= length: continue
			_dock = pier
			_dock_route = route.points
			length = route.length
		if _dock == null:
			_retry_in = RETRY_DELAY
			_brake(delta)
			return
	var goal: Dictionary = _dock.access()
	if goal.is_empty() or _dock_leg >= _dock_route.size():
		_clear_dock()
		return
	var point := _dock_route[_dock_leg]
	var source := _current_lane()
	var last := _dock_leg == _dock_route.size() - 1
	var departure := source != null and not position.is_equal_approx(source.access().approach) and point.is_equal_approx(source.access().approach)
	var heading := float(goal.heading) if last else ((point - position).angle() if not position.is_equal_approx(point) else rotation)
	if departure: heading = source.access().heading
	if _pier_step(point, heading, DOCK_SPEED if last or departure else MAX_SPEED, delta, last or departure):
		_dock_leg += 1
		if last: _clear_dock()


## Turn gradually while stationary, then advance along the verified straight leg.
## A final approach or departure uses the original safe water and aligned hull.
func _pier_step(point: Vector2, heading: float, limit: float, delta: float, lane: bool) -> bool:
	var error := angle_difference(rotation, heading)
	if absf(error) >= DOCK_ALIGNMENT:
		speed = move_toward(speed, 0.0, BRAKE * delta)
		# In the narrow lane no turn is safe except the final tiny alignment.
		var current := _current_lane() if lane else null
		if current != null and current.blocks_turn(position):
			_clear_dock()
			return false
		_move_hull(position, rotation + clampf(error, -TURN_RATE * delta, TURN_RATE * delta))
		queue_redraw()
		return false
	var distance := position.distance_to(point)
	if distance <= 0.001:
		speed = 0.0
		return true
	var desired := minf(limit, sqrt(2.0 * BRAKE * distance) * 0.65)
	speed = move_toward(speed, desired, (ACCEL if desired > speed else BRAKE) * delta)
	var next := position.move_toward(point, speed * delta)
	var water_nav := nav if lane else _transit
	if water_nav == null or not water_nav.can_see(position, next, water_nav.part_at(position)):
		_stop()
		_retry_in = RETRY_DELAY
		return false
	if not _move_hull(next, rotation):
		speed = 0.0
		return false
	queue_redraw()
	if position == point:
		speed = 0.0
		return true
	return false


## Runs the boat down to a stop; it never leaves safe water on the way.
func _brake(delta: float) -> void:
	if speed <= 0.0:
		speed = 0.0
		wake_visible = false
		return
	speed = maxf(0.0, speed - BRAKE * delta)
	_advance(delta)
	if speed <= 0.0: wake_visible = false


func _follow(delta: float) -> void:
	if _transit == null or part < 0 or _transit.part_at(position) < 0:
		_brake(delta)
		return
	if not _net_route.is_empty():
		_follow_route(delta)
		return
	if _path.is_empty() or _waypoint >= _path.size():
		# A saved target is rebuilt as a route before any new draw.
		if _target != Vector2.INF:
			var route := _transit.path(position, _target)
			if route.size() >= 2:
				_path = route
				_waypoint = 1
			else:
				_target = Vector2.INF
		if _path.is_empty():
			if _retry_in > 0.0:
				_retry_in = maxf(0.0, _retry_in - delta)
				_brake(delta)
				return
			# A lake with a stream mouth routes through the network, to a stream or the lake.
			if _has_mouths() and _plan_route():
				_follow_route(delta)
				return
			if not _choose_target():
				# No safe goal now: wait for a water change or a moment, without
				# spending the boat's own decisions every frame.
				_retry_in = RETRY_DELAY
				_brake(delta)
				return
	var point := _path[_waypoint]
	var wanted := (point - position).angle()
	var error := wrapf(wanted - rotation, -PI, PI)
	var turn := clampf(error, -TURN_RATE * delta, TURN_RATE * delta)
	_move_hull(position, rotation + turn)
	var omega := turn / maxf(delta, 0.0001)
	# Slow down for a sharp turn, and stop at the end of the last leg.
	var want := MAX_SPEED * clampf(1.0 - absf(error) / SLOW_TURN, 0.22, 1.0)
	var distance := position.distance_to(point)
	if _waypoint == _path.size() - 1:
		want = minf(want, maxf(MAX_SPEED * 0.35, distance * 0.6))
	speed = move_toward(speed, want, (ACCEL if want > speed else BRAKE) * delta)
	if not _advance(delta): return
	wake_bend = _wake_bend(speed * 0.02, omega)
	if position.distance_to(point) <= ARRIVE + speed * delta:
		_waypoint += 1
		if _waypoint >= _path.size():
			_target = Vector2.INF
			_path = PackedVector2Array()
			_waypoint = 0


func _advance(delta: float) -> bool:
	if speed <= 0.0: return true
	var next := position + Vector2.from_angle(rotation) * speed * delta
	# The whole step, not just its end, must stay on safe water.
	if _transit == null or not _transit.can_see(position, next, _transit.part_at(position)):
		_stop()
		return false
	if not _move_hull(next, rotation):
		_stop()
		_retry_in = RETRY_DELAY
		return false
	queue_redraw()
	return true


func _move_hull(point: Vector2, heading: float) -> bool:
	if point == position and heading == rotation: return true
	if self in world._boats and not world.boat_pose_clear(self, point, heading): return false
	position = point
	rotation = heading
	return true


## Calm stop: no speed, no route, no wake.
func _stop() -> void:
	_clear_dock()
	speed = 0.0
	_target = Vector2.INF
	_path = PackedVector2Array()
	_waypoint = 0
	_drop_route()
	wake_visible = false
	wake_bend = 0.0


## A new place, put there by hand: the water, the route and the wake of the old
## lake are dropped, so the next frame resolves the lake under the new position.
func teleport(point: Vector2) -> void:
	var had_passenger := has_passengers()
	position = point
	# The stream and its direction are read again from the new place.
	if world != null: world.stream_traffic().leave(self)
	on_stream = false
	_s_turning = false
	_lateral = 0.0
	_stop()
	_reset_transfer()
	if had_passenger: _transfer_phase = "to_destination"
	_water_revision = -1
	_restored_route = false
	_retry_in = 0.0
	_retry_restored = false
	_wait_time = 0.0
	queue_redraw()


## Chooses open water in the same reachable part and a safe path to it.
func _choose_target() -> bool:
	if _transit == null: return false
	var transit_part := _transit.part_at(position)
	if transit_part < 0: return false
	for _attempt in 4:
		var candidate := _transit.random_target(position, transit_part, _rng)
		if candidate == Vector2.INF: return false
		var route := _transit.path(position, candidate)
		if route.size() >= 2:
			_target = candidate
			_path = route
			_waypoint = 1
			return true
	return false


## The water under the boat is re-read only when the water or the season changed. A
## stream or a lake under it decides which; a change drops the network route and stops
## a boat on a stream, the same way a lost lake stops it.
func _refresh_water() -> void:
	var revision: int = world._streams.revision
	var winter: bool = world._season == "winter"
	var pier_revision: int = world.pier_geometry_revision()
	var network: StreamNetwork = _network()
	var graph_changed := network != _stream_graph
	if not graph_changed and revision == _water_revision and winter == _scene_frozen and pier_revision == _pier_revision: return
	if graph_changed or _water_revision < 0 or not on_stream:
		# A lane pose can be too far from the centre line for a normal snap. On an
		# edit, locate the old centre in the new graph. On load, verify the saved pose.
		var found := {}
		var centre := position
		var keep_lane := false
		var previous_tangent := Vector2.ZERO
		var loading_stream := on_stream and _stream_graph == null
		if on_stream and graph_changed:
			if loading_stream:
				found = _saved_stream_location(network)
				keep_lane = not found.is_empty()
			elif _s_path >= 0 and _s_path < _stream_graph.paths.size():
				centre = _stream_graph.point_at(_s_path, _s_u)
				previous_tangent = _stream_graph.tangent_at(_s_path, _s_u, 1)
				keep_lane = true
		if graph_changed and not loading_stream: _drop_route()
		var water: Dictionary = world.boat_water(position)
		var lake_part := (water.nav as LakeNavigation).part_at(position) if not water.is_empty() else -1
		if found.is_empty() and (on_stream or lake_part < 0):
			found = network.locate(centre, 2.5)
		_stream_graph = network
		var segment: int = found.get("segment", -1)
		if segment < 0 and not found.is_empty(): segment = network.segment_at(int(found.path), float(found.u))
		if segment >= 0 and not network.segments[segment].barrier and absf(_lateral) > 0.001:
			var span: Dictionary = network.segments[segment]
			if network.pool_lane_weight(span, float(found.u)) <= 0.0:
				keep_lane = false
				var axis := network.point_at(int(found.path), float(found.u))
				if not _move_hull(axis, rotation): segment = -1
			elif previous_tangent.dot(network.tangent_at(int(found.path), float(found.u), 1)) < 0.0:
				_lateral = -_lateral
		if segment >= 0 and not network.segments[segment].barrier:
			found["segment"] = segment
			if loading_stream and (not keep_lane or not _saved_route_fits(network, found)):
				_stop()
				_s_turning = false
			_adopt_stream(found, keep_lane, graph_changed and not loading_stream)
		else:
			_leave_stream_state()
			if graph_changed: _water_revision = -1
			_refresh_lake_water()
	_water_revision = revision
	_scene_frozen = winter
	frozen = winter
	if frozen or not on_water: _wait_time = 0.0
	_pier_revision = pier_revision
	_restored_route = false
	queue_redraw()


## A boat that leaves its stream (on a lake, or on land) is no longer on one.
func _leave_stream_state() -> void:
	_lateral = 0.0
	if on_stream:
		on_stream = false
		_s_segment = -1
		_drop_route()
		world.stream_traffic().leave(self)


## Puts the boat on the stream at `found` (a located point on the centre line).
func _adopt_stream(found: Dictionary, keep_lane: bool, rebind: bool) -> void:
	var net: StreamNetwork = world.stream_network()
	var was_stream := on_stream
	on_stream = true
	on_water = true
	autonomous = true
	nav = null
	_transit = null
	_piers = []
	deep = []
	part = -1
	_lake = -1
	_s_path = int(found.path)
	_s_u = float(found.u)
	_s_segment = int(found.segment)
	if not keep_lane: _lateral = 0.0
	if not was_stream or rebind:
		var along := net.tangent_at(_s_path, _s_u, 1).angle()
		_s_dir = 1 if cos(rotation - along) >= 0.0 else -1
		_s_turning = false
		_stop()
	world.stream_traffic().enter(self, _s_segment, registered_dir())
	queue_redraw()


func _refresh_lake_water() -> void:
	var revision: int = world._streams.revision
	var winter: bool = world._season == "winter"
	var pier_revision: int = world.pier_geometry_revision()
	if revision == _water_revision and winter == _scene_frozen and pier_revision == _pier_revision: return
	# Rebind approach geometry after a world edit or thaw. Routes for free sailing
	# retain the existing save format and are checked against the new clearance.
	var had_piers := not _piers.is_empty()
	_clear_dock()
	_pier_revision = pier_revision
	var previous := part
	_water_revision = revision
	_scene_frozen = winter
	frozen = winter
	var water: Dictionary = world.boat_water(position)
	if water.is_empty():
		nav = null
		_transit = null
		_piers = []
		deep = []
		part = -1
	else:
		nav = water.nav
		_piers = world.piers_at(water.index)
		_transit = world.pier_navigation(water)
		deep = LakeNavigation.filled(water.deep)
		part = nav.part_at(position)
	on_water = part >= 0
	_lake = int(water.get("index", -1)) if on_water else -1
	var changed: bool = previous >= 0 and part != previous
	if not on_water:
		_stop()
	elif _restored_route:
		_restored_route = false  # The saved route belongs to this very water.
	elif changed:
		_stop()
	if not on_water or changed:
		_retry_in = 0.0
		_retry_restored = false
	elif _retry_restored:
		_retry_restored = false  # The saved cooldown belongs to this water.
	if mode == MODE_WAIT and (had_piers or not _piers.is_empty()): _retry_in = 0.0
	if frozen or not on_water: _wait_time = 0.0
	queue_redraw()


## --- Streams --------------------------------------------------------------------
## On a stream the boat rides the centre line: its position is always a point of the
## stream path, so it cannot leave the water. Lake legs use the lake code above.

func stream_segment() -> int:
	return _s_segment


func stream_dir() -> int:
	return _s_dir


func stream_position_u() -> float:
	return _s_u


## The direction the boat moves in now, or 0 while it stands, turns or waits. Traffic
## reads it to decide who may enter a segment.
func moving_dir() -> int:
	if not on_stream or _s_turning or not sailing(): return 0
	return _s_dir


## The direction the boat holds its segment with: in a passing pool it keeps its lane
## even while it waits; elsewhere a boat that stands still holds no direction.
func registered_dir() -> int:
	if not on_stream or _s_turning: return 0
	if _in_pool(_network()): return _s_dir
	return moving_dir()


func _in_pool(net: StreamNetwork) -> bool:
	return net != null and _s_segment >= 0 and _s_segment < net.segments.size() and net.segments[_s_segment].pool


## Fully fold the mast while the hull is within reach of a low deck over the water.
func mast_fold_target() -> float:
	return float(_mast_deck_distance() <= FOLD_APPROACH)


func _mast_deck_distance() -> float:
	if world == null or held: return INF
	var net := _network()
	if net == null: return INF
	if on_stream and _s_path >= 0 and _stream_graph == net and not net.deck_arcs.is_empty():
		return net.deck_distance(_s_path, _s_u)
	if not on_stream:
		# On a lake the next low deck over the water decides, along the
		# route the boat is actually sailing.
		var lake_d := net.lake_deck_distance(position, _path, _waypoint)
		if lake_d < INF: return lake_d
		if _water_revision >= 0: return INF
	elif net.deck_arcs.is_empty():
		# On a stream without charted decks a low lake deck over the mouth
		# extension can still be ahead.
		var mouth_d := net.lake_deck_distance(position, PackedVector2Array(), -1)
		if mouth_d < INF: return mouth_d
	# The 3D view can be opened during the same frame as a deck edit.
	var found := net.locate(position, POOL_LANE + 2.5 if on_stream else 2.5)
	return INF if found.is_empty() else net.deck_distance(found.path, found.u)


## The fold the mast has now (see mast_fold_target); the 3D view folds the rig by it.
func mast_fold(deck_distance := -1.0) -> float:
	if deck_distance < 0.0: deck_distance = _mast_deck_distance()
	return 1.0 if deck_distance <= 0.0 else _fold


## The lake the boat sails on, or -1 on a stream or on land.
func lake_index() -> int:
	return _lake if not on_stream else -1


func _network() -> StreamNetwork:
	return world.stream_network() if world != null else null


## The part of the transit navigation the boat is in; stream mouths use the same parts.
func _transit_part() -> int:
	return _transit.part_at(position) if _transit != null else -1


func _has_mouths() -> bool:
	var net: StreamNetwork = _network()
	return net != null and _lake >= 0 and not net.mouths_of(_lake, _transit_part()).is_empty()


## Forgets the route. A boat held up on its way keeps its goal and plans to it again.
func _drop_route(keep_goal := false) -> void:
	if not _net_route.is_empty(): _net_route = []
	_net_leg = 0
	if not keep_goal and not _net_goal.is_empty(): _net_goal = {}
	_leg_walking = false


func _plan_start() -> Dictionary:
	if on_stream:
		return {"kind": "stream", "segment": _s_segment, "path": _s_path, "u": _s_u, "dir": _s_dir, "pos": position}
	return {"kind": "lake", "lake": _lake, "part": _transit_part(), "pos": position}


## Plans a route through the network to a new random goal. False when none can be reached.
func _plan_route() -> bool:
	var net: StreamNetwork = _network()
	if net == null or (on_stream and _s_segment < 0): return false
	var traffic = world.stream_traffic()
	var start := _plan_start()
	var blocked := func(segment: int, dir: int) -> bool: return traffic.segment_blocked(segment, dir, self)
	var busy := func(lake: int) -> bool: return traffic.lake_blocked(lake, self)
	var node_busy := func(node: int) -> bool: return traffic.passage_blocked(node, self)
	# A boat held in a pool keeps its goal and waits for it; other goals come after a long wait.
	var waiting_in_pool := _in_pool(net) and _goal_known(net) and _pool_waits < POOL_PATIENCE
	for attempt in (1 if waiting_in_pool else 4):
		# The goal held before is tried first, so a boat held up on the way sails on to it.
		var goal: Dictionary = _net_goal if attempt == 0 and _goal_known(net) else _choose_goal(net)
		if goal.is_empty(): return false
		var legs: Array = net.plan(start, goal, blocked, busy, node_busy)
		if legs.is_empty(): continue
		_net_route = legs
		_net_leg = 0
		_net_goal = goal
		_leg_walking = false
		_pool_waits = 0
		return true
	if _in_pool(net): _pool_waits += 1
	return false


## A random goal the boat can reach: a point on a stream, or open water of a lake part.
## The goal held before still names a stream segment or lake part of this network.
func _goal_known(net: StreamNetwork) -> bool:
	if _net_goal.is_empty(): return false
	if _net_goal.get("kind") == "stream": return int(_net_goal.get("segment", -1)) < net.segments.size()
	return net.lake_navs.has(int(_net_goal.get("lake", -1)))


func _choose_goal(net: StreamNetwork) -> Dictionary:
	var reach := _reachable_segments(net)
	var stream_goal := _stream_goal(net, reach)
	var lake_goal := _lake_goal(net, reach)
	if stream_goal.is_empty(): return lake_goal
	if lake_goal.is_empty(): return stream_goal
	return lake_goal if _rng.randf() < 0.5 else stream_goal


func _reachable_segments(net: StreamNetwork) -> Array:
	var reach: Array = []
	var seen := {}
	var starts: Array = []
	if on_stream:
		starts.append(_s_segment)
	else:
		for mouth in net.mouths_of(_lake, _transit_part()):
			starts.append_array(net.nodes[mouth].segments)
	for start in starts:
		for id in net.reachable_segments(start):
			if seen.has(id): continue
			seen[id] = true
			reach.append(id)
	return reach


func _stream_goal(net: StreamNetwork, reach: Array) -> Dictionary:
	if reach.is_empty(): return {}
	var id := -1
	var u := 0.0
	# A goal a little way off is no trip: draw again while it is too close to the boat.
	for _try in 4:
		id = reach[_rng.randi() % reach.size()]
		var seg: Dictionary = net.segments[id]
		u = lerpf(seg.a0, seg.a1, 0.2 + 0.6 * _rng.randf())
		var here := on_stream and id == _s_segment and absf(u - _s_u) >= STREAM_GOAL_MIN
		if not on_stream or here or _try == 3 or id != _s_segment: break
	var chosen: Dictionary = net.segments[id]
	return {"kind": "stream", "segment": id, "path": chosen.path, "u": u, "pos": net.point_at(chosen.path, u)}


func _lake_goal(net: StreamNetwork, reach: Array) -> Dictionary:
	if not on_stream:
		var part := _transit_part()
		if part < 0 or not net.lake_navs.has(_lake): return {}
		var target: Vector2 = net.lake_navs[_lake].random_target(position, part, _rng)
		if target == Vector2.INF: return {}
		return {"kind": "lake", "lake": _lake, "part": part, "pos": target}
	# A stream boat may aim at open water of a lake part it can reach through a mouth.
	var parts: Array = []
	for id in reach:
		for node in [net.segments[id].from, net.segments[id].to]:
			if net.nodes[node].lake >= 0: parts.append(node)
	if parts.is_empty(): return {}
	var mouth: int = parts[_rng.randi() % parts.size()]
	var lake: int = net.nodes[mouth].lake
	var lake_part: int = net.nodes[mouth].part
	if not net.lake_navs.has(lake): return {}
	var aim: Vector2 = net.lake_navs[lake].random_target(net.nodes[mouth].pos, lake_part, _rng)
	if aim == Vector2.INF: return {}
	return {"kind": "lake", "lake": lake, "part": lake_part, "pos": aim}


## Stream boat per frame: the leg in progress, a turn on the spot, or standing still.
func _stream_tick(delta: float) -> void:
	var net: StreamNetwork = _network()
	var traffic = world.stream_traffic()
	_s_cooldown = maxf(0.0, _s_cooldown - delta)
	if net == null or _s_path < 0 or _s_path >= net.paths.size() or _s_segment < 0:
		_stop()
		traffic.enter(self, _s_segment, registered_dir())
		return
	if not sailing():
		_drop_route()
		_stream_brake(delta, net, traffic)
		return
	if net.segments[_s_segment].dead:
		var bounds: Vector3 = traffic.convoy_bounds(_s_segment, self)
		var flow: int = traffic.convoy_direction(_s_segment, bounds)
		if flow != 0:
			_drive_convoy(flow, bounds, delta, net, traffic)
			return
	if _s_turning:
		_stream_turn(delta, net, traffic)
		return
	if _net_route.is_empty():
		_stream_hold(delta, net, traffic)
		return
	if _net_leg >= _net_route.size():
		_drop_route()
		return
	var leg: Dictionary = _net_route[_net_leg]
	match leg.t:
		"x":
			# In a pool a boat turns only when the other lane is free; otherwise it waits.
			if _in_pool(net) and traffic.segment_blocked(_s_segment, -_s_dir, self):
				_stream_brake(delta, net, traffic)
				_s_stuck += delta
				if _s_stuck >= STUCK_LIMIT:
					_s_stuck = 0.0
					_drop_route()
			else:
				_begin_turn(traffic)
		"l":
			var span: Dictionary = net.segments[_s_segment]
			var node: int = span.to if _s_dir > 0 else span.from
			if traffic.lake_blocked(int(leg.lake), self) or traffic.mouth_blocked(node, self) or not traffic.claim_passage(node, self):
				_wait_for_mouth(delta, traffic)
			else:
				_leave_stream_for_lake()
		_: _drive_leg(leg, delta, net, traffic)


## A hand-placed conflict moves in the same direction until the leading boat can
## leave the branch or reverses the whole convoy at a closed end.
func _drive_convoy(dir: int, bounds: Vector3, delta: float, net: StreamNetwork, traffic) -> void:
	if not _net_route.is_empty(): _drop_route()
	if _s_turning:
		_stream_turn(delta, net, traffic)
		return
	if dir != _s_dir:
		_begin_turn(traffic)
		return
	var segment: Dictionary = net.segments[_s_segment]
	var node: int = segment.to if dir > 0 else segment.from
	var end_arc: float = segment.a1 if dir > 0 else segment.a0
	var boundary := bounds.y if dir > 0 else bounds.x
	var anchor := absf(boundary - end_arc) > StreamNetwork.ARC_EPSILON
	var closed: bool = anchor or net.nodes[node].kind == "end"
	var target := boundary
	var exit_segment := -1
	var can_enter_lake := false
	if closed:
		target -= dir * (FOLLOW_GAP if anchor else minf(StreamNetwork.TURN_BACK, float(segment.length) * 0.25))
	elif absf(boundary - _s_u) <= traffic.PASSAGE_RADIUS + STREAM_LOOK:
		exit_segment = _convoy_exit_segment(node, net, traffic)
		var lake: int = net.nodes[node].lake
		can_enter_lake = lake >= 0 and not traffic.lake_blocked(lake, self) and not traffic.mouth_blocked(node, self)
		if (exit_segment < 0 and not can_enter_lake) or not traffic.claim_passage(node, self):
			target -= dir * traffic.PASSAGE_RADIUS
	var remaining := maxf(0.0, (target - _s_u) * dir)
	var ahead: Node2D = traffic.leader_on(_s_segment, dir, _s_u, self)
	if ahead != null and not ahead.sailing(): ahead = null
	if remaining < 0.03 and ahead == null:
		speed = 0.0
		if not closed and absf(end_arc - _s_u) < 0.03:
			if traffic.claim_passage(node, self) and _convoy_exit(node, exit_segment, can_enter_lake, delta, net, traffic):
				_s_stuck = 0.0
				return
		_s_stuck += delta
		if closed or _s_stuck >= STUCK_LIMIT:
			traffic.reverse_convoy(_s_segment, bounds, dir)
			_s_stuck = 0.0
		return
	var limit := minf(STREAM_SPEED, sqrt(2.0 * BRAKE * remaining) * 0.65)
	if ahead != null:
		var gap := (float(ahead.stream_position_u()) - _s_u) * dir
		limit = minf(limit, maxf(0.0, float(ahead.speed) + (gap - FOLLOW_GAP) * 0.8))
	speed = move_toward(speed, limit, (ACCEL if limit > speed else BRAKE) * delta)
	var before := position
	if not _apply_stream_pose(net, _s_segment, _s_u + dir * minf(remaining, speed * delta), dir, delta, true):
		speed = 0.0
	_s_stuck = _s_stuck + delta if ahead == null and before.distance_squared_to(position) < 0.00001 else 0.0
	if _s_stuck >= STUCK_LIMIT:
		traffic.reverse_convoy(_s_segment, bounds, dir)
		_s_stuck = 0.0
	traffic.enter(self, _s_segment, dir)


func _convoy_exit_segment(node: int, net: StreamNetwork, traffic) -> int:
	for id in net.nodes[node].segments:
		if id == _s_segment: continue
		var next: Dictionary = net.segments[id]
		var dir := 1 if next.from == node else -1
		if not traffic.segment_blocked(id, dir, self): return id
	return -1


func _convoy_exit(node: int, exit_segment: int, can_enter_lake: bool, delta: float, net: StreamNetwork, traffic) -> bool:
	if exit_segment >= 0:
		var next: Dictionary = net.segments[exit_segment]
		var dir := 1 if next.from == node else -1
		var start: float = next.a0 if dir > 0 else next.a1
		var target: float = next.a1 if dir > 0 else next.a0
		_net_route = [{"t": "s", "segment": exit_segment, "p": next.path, "dir": dir, "a": start, "b": target}]
		_drive_leg(_net_route[0], delta, net, traffic)
		return _s_segment == exit_segment
	if can_enter_lake:
		_leave_stream_for_lake()
		return true
	return false


## No route: wait a retry delay, plan again, and turn round when nothing is free.
func _stream_hold(delta: float, net: StreamNetwork, traffic) -> void:
	_stream_brake(delta, net, traffic)
	if speed > 0.01: return
	_retry_in = maxf(0.0, _retry_in - delta)
	if _retry_in > 0.0: return
	if _plan_route(): return
	# With no free way, a boat goes to a free passing pool and waits there for the way to clear.
	if not _in_pool(net) and _plan_to_pool(net): return
	if _in_pool(net):
		_retry_in = RETRY_DELAY
		return
	# Elsewhere on a stream a boat never waits for a way to open: it turns round.
	_retry_in = 0.0
	_begin_turn(traffic)


## A way to the nearest passing pool that a boat can enter, so it may wait there.
func _plan_to_pool(net: StreamNetwork) -> bool:
	var traffic = world.stream_traffic()
	for id in net.reachable_segments(_s_segment):
		var seg: Dictionary = net.segments[id]
		if not seg.pool: continue
		var mid := (float(seg.a0) + float(seg.a1)) * 0.5
		var goal := {"kind": "stream", "segment": id, "path": seg.path, "u": mid, "pos": net.point_at(seg.path, mid)}
		var legs: Array = net.plan(_plan_start(), goal,
			func(segment: int, dir: int) -> bool: return traffic.segment_blocked(segment, dir, self),
			func(lake: int) -> bool: return traffic.lake_blocked(lake, self),
			func(node: int) -> bool: return traffic.passage_blocked(node, self))
		if legs.is_empty(): continue
		_net_route = legs
		_net_leg = 0
		_net_goal = goal
		_leg_walking = false
		return true
	return false


## Calculate and check the complete pose before changing either graph or hull state.
func _apply_stream_pose(net: StreamNetwork, segment: int, arc: float, dir: int, delta: float, align: bool) -> bool:
	var span: Dictionary = net.segments[segment]
	var path: int = span.path
	var weight := net.pool_lane_weight(span, arc)
	var along := StreamNetwork.lane_tangent(net.paths[path], net.arcs[path], arc) if weight > 0.0 or _lateral != 0.0 else net.tangent_at(path, arc, 1)
	var target := POOL_LANE * float(dir) * weight
	var lateral := move_toward(_lateral, target, POOL_SHIFT_SPEED * delta)
	var next := net.point_at(path, arc) + Vector2(-along.y, along.x) * lateral
	var heading := rotation
	if align:
		var error := angle_difference(rotation, (along * float(dir)).angle())
		heading += clampf(error, -TURN_RATE * delta, TURN_RATE * delta)
	if not _move_hull(next, heading):
		# First let the neighbouring hull clear. The lane can finish merging
		# on the following steps without taking both boats' forward motion.
		if absf(_lateral - lateral) < 0.001: return false
		lateral = _lateral
		next = net.point_at(path, arc) + Vector2(-along.y, along.x) * lateral
		if not _move_hull(next, heading): return false
	_s_segment = segment
	_s_path = path
	_s_u = arc
	_s_dir = dir
	_lateral = lateral
	wake_bend = 0.0
	queue_redraw()
	return true


func _stream_brake(delta: float, net: StreamNetwork, traffic) -> void:
	if speed <= 0.0 and not sailing():
		traffic.enter(self, _s_segment, registered_dir())
		return
	if speed > 0.0:
		speed = maxf(0.0, speed - BRAKE * delta)
	var span: Dictionary = net.segments[_s_segment]
	var next := clampf(_s_u + _s_dir * speed * delta, span.a0, span.a1)
	if not _apply_stream_pose(net, _s_segment, next, _s_dir, delta, false): speed = 0.0
	if speed <= 0.0: wake_visible = false
	traffic.enter(self, _s_segment, registered_dir())
	queue_redraw()


## Stops and turns round on the spot; the turn is complete when the hull has swung half a
## circle, and then the boat sails the other way.
func _begin_turn(traffic) -> void:
	_s_turning = true
	_s_turn_target = wrapf(rotation + PI, -PI, PI)
	_s_stuck = 0.0
	traffic.enter(self, _s_segment, registered_dir())


func _stream_turn(delta: float, net: StreamNetwork, traffic) -> void:
	if speed > 0.0:
		_stream_brake(delta, net, traffic)
		return
	var error := angle_difference(rotation, _s_turn_target)
	var heading := rotation + clampf(error, -TURN_IN_PLACE * delta, TURN_IN_PLACE * delta)
	if not _move_hull(position, heading):
		var span: Dictionary = net.segments[_s_segment]
		var east: Node2D = traffic.leader_on(_s_segment, 1, _s_u, self)
		var west: Node2D = traffic.leader_on(_s_segment, -1, _s_u, self)
		var space_ahead: float = span.a1 - _s_u if east == null else east.stream_position_u() - _s_u
		var space_behind: float = _s_u - span.a0 if west == null else _s_u - west.stream_position_u()
		var escape := 1 if space_ahead > space_behind else -1
		var step := STREAM_SPEED * 0.35 * delta
		for _attempt in 2:
			var next := clampf(_s_u + escape * step, span.a0, span.a1)
			if absf(next - _s_u) > 0.001 and _apply_stream_pose(net, _s_segment, next, _s_dir, delta, false):
				_drop_route()
				break
			escape = -escape
		_s_stuck += delta
		if _s_stuck >= STUCK_LIMIT:
			_s_turning = false
			_s_stuck = 0.0
			_retry_in = RETRY_DELAY
			_drop_route()
			traffic.enter(self, _s_segment, registered_dir())
		return
	_s_stuck = 0.0
	if absf(error) > TURN_IN_PLACE * delta + 0.002:
		queue_redraw()
		return
	_s_turning = false
	_s_dir = -_s_dir
	_s_cooldown = TURN_COOLDOWN
	if _net_leg < _net_route.size() and _net_route[_net_leg].t == "x": _net_leg += 1
	else: _drop_route()
	traffic.enter(self, _s_segment, registered_dir())
	queue_redraw()


## Drives one stream leg. A segment is entered only when it is free in this direction; a
## blocked one replans from here (the planner avoids it, or the boat turns round).
func _drive_leg(leg: Dictionary, delta: float, net: StreamNetwork, traffic) -> void:
	var dir: int = int(leg.dir)
	var segment: int = int(leg.segment)
	var from := _s_u
	if segment != _s_segment:
		if traffic.segment_blocked(segment, dir, self):
			_drop_route(true)
			_stream_brake(delta, net, traffic)
			return
		from = float(leg.a)
	var remaining := (float(leg.b) - from) * float(dir)
	var hold := _approach_clearance(leg, remaining, net, traffic)
	if remaining <= hold + 0.03 and hold > 0.0:
		if _net_route[_net_leg + 1].t == "l":
			_wait_for_mouth(delta, traffic)
		else:
			_drop_route(true)
			speed = 0.0
			_retry_in = RETRY_DELAY
		return
	if remaining <= 0.02:
		if _apply_stream_pose(net, segment, float(leg.b), dir, delta, true):
			traffic.enter(self, segment, dir)
			_net_leg += 1
		else: speed = 0.0
		return
	# In a non-exclusive segment, yield to the higher-ranked oncoming boat.
	var meet: Node2D = traffic.leader_on(segment, dir, from, self, true)
	if meet != null and absf(meet.stream_position_u() - from) < FOLLOW_GAP * 1.5 and traffic_rank < int(meet.traffic_rank):
		_begin_turn(traffic)
		return
	var limit := _stream_limit(leg, from, remaining, net, traffic)
	if limit < 0.0: return
	if hold > 0.0: limit = minf(limit, sqrt(2.0 * BRAKE * maxf(0.0, remaining - hold)) * 0.65)
	speed = move_toward(speed, limit, (ACCEL if limit > speed else BRAKE) * delta)
	var travel := minf(speed * delta, maxf(0.0, remaining - hold))
	var before := position
	if _apply_stream_pose(net, segment, from + dir * travel, dir, delta, true):
		traffic.enter(self, segment, dir)
	else:
		speed = 0.0
	_s_stuck = _s_stuck + delta if before.distance_squared_to(position) < 0.00001 else 0.0
	if _s_stuck >= STUCK_LIMIT:
		_s_stuck = 0.0
		_drop_route()


## Keep the hull outside an occupied approach and re-check plans made before traffic
## reached the node. A passing pool's two lanes do not share an exclusive approach.
func _approach_clearance(leg: Dictionary, remaining: float, net: StreamNetwork, traffic) -> float:
	if _net_leg + 1 >= _net_route.size() or remaining > FOLLOW_GAP + STREAM_LOOK: return 0.0
	var span: Dictionary = net.segments[leg.segment]
	var node: int = span.to if leg.dir > 0 else span.from
	var junction: Dictionary = net.nodes[node]
	var next: Dictionary = _net_route[_net_leg + 1]
	var exclusive: bool = junction.kind != "pool" and junction.kind != "end"
	var clearance: float = traffic.PASSAGE_RADIUS if exclusive else HULL_HALF
	if next.t == "s" and int(next.segment) != int(leg.segment):
		if traffic.segment_blocked(int(next.segment), int(next.dir), self): return clearance
	elif next.t == "l":
		if traffic.lake_blocked(int(next.lake), self) or traffic.mouth_blocked(node, self): return clearance
	else:
		return 0.0
	if exclusive and remaining <= traffic.PASSAGE_RADIUS and not traffic.claim_passage(node, self): return clearance
	return 0.0


func _wait_for_mouth(delta: float, traffic) -> void:
	speed = 0.0
	_s_stuck += delta
	# A boat passing across the lake can clear the mouth in time for the
	# current route. A boat anchored there prompts a new destination.
	if _s_stuck <= 2.0 * STUCK_LIMIT: return
	_drop_route()
	_begin_turn(traffic)


## The fastest the boat may go now: the bend ahead, the gap to the boat in front on this
## segment (or the next one), and a stop before a turn. -1 means the boat turns instead.
func _stream_limit(leg: Dictionary, from: float, remaining: float, net: StreamNetwork, traffic) -> float:
	var dir: int = int(leg.dir)
	var segment := int(leg.segment)
	var limit := STREAM_SPEED * clampf(1.0 - net.bend_ahead(int(leg.p), from, dir, STREAM_LOOK), 0.35, 1.0)
	var leader: Node2D = traffic.leader_on(segment, dir, from, self)
	var gap := INF
	var lead_dir := dir
	if leader != null: gap = (float(leader.stream_position_u()) - from) * dir
	if leader == null and remaining < FOLLOW_GAP and _net_leg + 1 < _net_route.size():
		var next: Dictionary = _net_route[_net_leg + 1]
		if next.t == "s":
			lead_dir = int(next.dir)
			leader = traffic.leader_on(int(next.segment), lead_dir, float(next.a), self)
			if leader != null: gap = remaining + (float(leader.stream_position_u()) - float(next.a)) * lead_dir
	if leader != null:
		if (leader.traffic_dir == 0 and not leader.sailing()) and gap < FOLLOW_GAP:
			# A boat that waits or turns in front cannot be passed: turn round instead.
			_begin_turn(traffic)
			return -1.0
		var lead_speed: float = leader.speed if leader.traffic_dir == lead_dir else 0.0
		limit = minf(limit, maxf(0.0, lead_speed + (gap - FOLLOW_GAP) * 0.8))
	if _net_leg + 1 < _net_route.size():
		var next: Dictionary = _net_route[_net_leg + 1]
		if next.t == "x":
			limit = minf(limit, sqrt(2.0 * BRAKE * maxf(0.0, remaining)) * 0.65)
	return limit


## Lake leg of a network route, walked like a route to a target.
func _follow_route(delta: float) -> void:
	if _net_leg >= _net_route.size():
		_drop_route()
		return
	var leg: Dictionary = _net_route[_net_leg]
	if leg.t == "s":
		_enter_stream_leg(leg, delta)
		return
	if leg.t == "x":
		_net_leg += 1
		return
	if not _leg_walking:
		_path = leg.pts
		_waypoint = 1
		_leg_walking = true
	if _net_leg + 1 < _net_route.size() and _net_route[_net_leg + 1].t == "s":
		var next: Dictionary = _net_route[_net_leg + 1]
		var net := _network()
		var segment: Dictionary = net.segments[next.segment]
		var node: int = segment.from if next.dir > 0 else segment.to
		var traffic = world.stream_traffic()
		if position.distance_to(net.nodes[node].pos) < traffic.PASSAGE_RADIUS:
			if traffic.segment_blocked(int(next.segment), int(next.dir), self) or not traffic.claim_passage(node, self):
				speed = 0.0
				_s_stuck += delta
				if _s_stuck >= 3.0 * STUCK_LIMIT:
					_stop()
					_retry_in = RETRY_DELAY
					_s_stuck = 0.0
				return
	if _path.is_empty() or _waypoint >= _path.size():
		_path = PackedVector2Array()
		_waypoint = 0
		_leg_walking = false
		_net_leg += 1
		return
	_s_stuck = 0.0
	_walk_path(delta)


## Sails towards the next waypoint of the lake leg. The last point of a leg is reached
## exactly, so the handover to a stream starts at the mouth itself.
func _walk_path(delta: float) -> void:
	var point := _path[_waypoint]
	var last := _waypoint == _path.size() - 1
	var wanted := (point - position).angle()
	var error := wrapf(wanted - rotation, -PI, PI)
	var turn := clampf(error, -TURN_RATE * delta, TURN_RATE * delta)
	_move_hull(position, rotation + turn)
	var omega := turn / maxf(delta, 0.0001)
	var want := MAX_SPEED * clampf(1.0 - absf(error) / SLOW_TURN, 0.22, 1.0)
	if last: want = minf(want, maxf(MAX_SPEED * 0.35, position.distance_to(point) * 0.6))
	speed = move_toward(speed, want, (ACCEL if want > speed else BRAKE) * delta)
	if not _advance(delta): return
	wake_bend = _wake_bend(speed * 0.02, omega)
	var arrive := maxf(1.0, speed * delta) if last else ARRIVE + speed * delta
	if position.distance_to(point) <= arrive:
		if last and not _move_hull(point, rotation): return
		_waypoint += 1


## The boat is at a stream mouth and the next leg runs up the stream. It enters only when
## that segment is free; otherwise it waits on the lake side and plans again later.
func _enter_stream_leg(leg: Dictionary, delta: float) -> void:
	var net: StreamNetwork = _network()
	if net == null: return
	var traffic = world.stream_traffic()
	var span: Dictionary = net.segments[leg.segment]
	var node: int = span.from if leg.dir > 0 else span.to
	if position.distance_to(net.point_at(int(leg.p), float(leg.a))) > 2.0 or traffic.segment_blocked(int(leg.segment), int(leg.dir), self) or not traffic.claim_passage(node, self):
		_drop_route()
		_brake(delta)
		_retry_in = RETRY_DELAY
		return
	if not _move_hull(net.point_at(int(leg.p), float(leg.a)), rotation): return
	on_stream = true
	_lake = -1
	part = -1
	nav = null
	deep = []
	_piers = []
	_s_path = int(leg.p)
	_s_u = float(leg.a)
	_s_dir = int(leg.dir)
	_s_segment = int(leg.segment)
	_s_stuck = 0.0
	_path = PackedVector2Array()
	_waypoint = 0
	_leg_walking = false
	traffic.enter(self, _s_segment, registered_dir())
	world._settle_boats()
	queue_redraw()


## The stream ends at a lake mouth: the boat carries on in the lake with the next leg.
func _leave_stream_for_lake() -> void:
	world.stream_traffic().leave(self)
	on_stream = false
	_s_segment = -1
	_lateral = 0.0
	_water_revision = -1
	_refresh_lake_water()
	queue_redraw()


func _stream_wake_fits(phase: int) -> bool:
	if _wake_model == null: _wake_model = BoatWake.new()
	var reach := 0.0
	for point in _wake_model.wake_hull(phase, 0.0): reach = maxf(reach, absf(point.y) * MAP_SCALE)
	return reach <= STREAM_WAKE_HALF


func _wake_tick() -> void:
	if not sailing() and not in_service_run():
		wake_visible = false
		return
	# The renderer will use this phase. Check that exact pair before publishing
	# it; checking the previous phase would let a new one reach the bank.
	var next_phase := int(_bob * 1.4) % 3
	var visible_now := speed >= WAKE_MIN_SPEED and _wake_on_water(next_phase)
	if visible_now:
		wake_phase = next_phase
	wake_visible = visible_now


## The drawn wake's whole mesh is checked through the conservative hull cached
## with its exact variant. The hull, not only its corners, must lie inside one
## deep-water polygon and must not cross any bank edge.
func _wake_on_water(phase := -1) -> bool:
	# A stream is narrow: its wake only shows when the whole wake stays between the banks.
	if on_stream: return _stream_wake_fits(phase if phase >= 0 else wake_phase)
	if deep.is_empty(): return false
	if phase < 0: phase = wake_phase
	if _wake_model == null: _wake_model = BoatWake.new()
	var hull: PackedVector2Array = _wake_model.wake_hull(phase, wake_bend)
	if hull.size() < 3: return false
	var turn := Transform2D(rotation, position)
	var points := PackedVector2Array()
	for point in hull:
		points.append(turn * (point * MAP_SCALE))
	for pier in _piers:
		if pier.position.distance_squared_to(position) < 250.0 * 250.0 and not Geometry2D.intersect_polygons(points, pier.polygon(pier.BOUNDS)).is_empty(): return false
	for pool in deep:
		if _hull_on_deep(points, pool): return true
	return false


static func _hull_on_deep(points: PackedVector2Array, pool: PackedVector2Array) -> bool:
	if points.size() < 3 or pool.size() < 3: return false
	for point in points:
		if not Geometry2D.is_point_in_polygon(point, pool): return false
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		for j in pool.size():
			if Geometry2D.segment_intersects_segment(a, b, pool[j], pool[(j + 1) % pool.size()]) != null:
				return false
	return true


func _on_deep(point: Vector2) -> bool:
	for pool in deep:
		if Geometry2D.is_point_in_polygon(point, pool): return true
	return false


## Bend of the wake for this turn, or 0 for a straight one.
static func _wake_bend(speed_world: float, omega: float) -> float:
	if absf(omega) < 0.06 or speed_world < 0.05: return 0.0
	var radius := speed_world / absf(omega)
	for bend in WAKE_BENDS:
		if radius <= bend * 1.35:
			return signf(omega) * bend
	return 0.0


## Everything a running sail needs to continue: pose, mode, speed, the goal, the
## remaining route and the exact generator state. Values are JSON-safe.
func capture_state() -> Dictionary:
	var points: Array = []
	for point in _path: points.append([point.x, point.y])
	return {
		"position": [position.x, position.y],
		"rotation": rotation,
		"mode": mode,
		"seed": _seed_salt,
		"speed": speed,
		"target": [(_target as Vector2).x, _target.y] if _target != Vector2.INF else null,
		"path": points,
		"waypoint": _waypoint,
		"rng": str(_rng.state),
		"retry_in": _retry_in,
		"autonomous": autonomous,
		"stream": _stream_record(),
		"route": _route_record(),
		"leg": _net_leg,
		"goal": _goal_record(),
		"turn": {"turning": _s_turning, "target": _s_turn_target},
		"cooldown": _s_cooldown,
		"lateral": _lateral,
	}


func restore_state(state: Dictionary) -> void:
	_clear_dock()
	_reset_transfer()
	position = _vec(state.get("position"), position)
	rotation = float(state.get("rotation", rotation))
	mode = MODE_SAIL if state.get("mode", MODE_WAIT) == MODE_SAIL else MODE_WAIT
	_seed_salt = int(state.get("seed", _seed_salt))
	speed = float(state.get("speed", 0.0))
	_target = _vec(state.get("target"), Vector2.INF) if state.get("target") != null else Vector2.INF
	_path = PackedVector2Array()
	for point in state.get("path", []):
		_path.append(_vec(point, Vector2.ZERO))
	_waypoint = clampi(int(state.get("waypoint", 0)), 0, _path.size())
	autonomous = state.get("autonomous", true) == true
	if state.has("rng"):
		_rng.state = int(String(state.rng))
	else:
		_pick_seed()
	held = false
	wake_visible = false
	wake_bend = 0.0
	_retry_in = maxf(0.0, float(state.get("retry_in", 0.0)))
	_retry_restored = _retry_in > 0.0
	_water_revision = -1
	_scene_frozen = false
	_restore_stream(state)
	_restored_route = _target != Vector2.INF or on_stream or not _net_route.is_empty()
	_wait_time = 0.0
	queue_redraw()


## The stream part of a saved boat: where it sails, the route through the network that
## it still follows, its goal and any turn in progress. Missing or invalid data leaves the
## boat on the lake (or ashore) and it plans again.
func _restore_stream(state: Dictionary) -> void:
	_stream_graph = null
	on_stream = false
	_s_segment = -1
	_drop_route()
	_s_turning = false
	_s_cooldown = maxf(0.0, float(state.get("cooldown", 0.0)))
	_lateral = float(state.get("lateral", 0.0))
	var record = state.get("stream")
	if record is Dictionary:
		on_stream = true
		_s_path = int(record.get("path", -1))
		_s_u = float(record.get("u", 0.0))
		_s_dir = 1 if int(record.get("dir", 1)) >= 0 else -1
		_s_segment = int(record.get("segment", -1))
	for leg in state.get("route", []):
		if not StreamNetwork.valid_leg_record(leg):
			_drop_route()
			break
		if leg.get("t") == "l":
			var points := PackedVector2Array()
			for point in leg.get("pts", []): points.append(_vec(point, Vector2.ZERO))
			_net_route.append({"t": "l", "pts": points, "lake": int(leg.get("lake", -1))})
		else:
			_net_route.append(leg.duplicate())
	_net_leg = clampi(int(state.get("leg", 0)), 0, _net_route.size())
	var turn = state.get("turn")
	if turn is Dictionary:
		_s_turning = bool(turn.get("turning", false)) and on_stream
		_s_turn_target = float(turn.get("target", 0.0))
	if not on_stream: _drop_route()


## The saved arc and lateral offset must describe the actual saved hull position.
## At a shared endpoint prefer the saved side, if that segment still exists.
func _saved_stream_location(net: StreamNetwork) -> Dictionary:
	if _s_path < 0 or _s_path >= net.paths.size() or not is_finite(_s_u): return {}
	if _s_u < 0.0 or _s_u > net.length_of(_s_path) or not is_finite(_lateral) or absf(_lateral) > POOL_LANE: return {}
	var centre := net.point_at(_s_path, _s_u)
	var along := net.tangent_at(_s_path, _s_u, 1)
	var lane := Vector2(-along.y, along.x) * _lateral
	if position.distance_to(centre + lane) > 2.5:
		along = StreamNetwork.lane_tangent(net.paths[_s_path], net.arcs[_s_path], _s_u)
		lane = Vector2(-along.y, along.x) * _lateral
		if position.distance_to(centre + lane) > 2.5: return {}
	var segment := _s_segment
	if not net.segment_contains(segment, _s_path, _s_u): segment = net.segment_at(_s_path, _s_u)
	return {"path": _s_path, "u": _s_u, "segment": segment}


func _saved_route_fits(net: StreamNetwork, found: Dictionary) -> bool:
	if _net_route.is_empty(): return true
	if _net_leg >= _net_route.size() or int(found.segment) != _s_segment: return false
	var previous_point := Vector2.INF
	var previous_segment := -1
	var previous_arc := 0.0
	for i in range(_net_leg, _net_route.size()):
		var leg: Dictionary = _net_route[i]
		if leg.t == "x": continue
		var first := previous_point == Vector2.INF
		if leg.t == "l":
			if not net.lake_navs.has(leg.lake) or leg.pts.size() < 2: return false
			var source := position if first else previous_point
			if source.distance_to(leg.pts[0]) > 2.5: return false
			previous_point = leg.pts[-1]
			previous_segment = -1
		elif leg.t == "s":
			var segment := int(leg.segment)
			var path := int(leg.p)
			if not net.segment_contains(segment, path, float(leg.a)) or not net.segment_contains(segment, path, float(leg.b)): return false
			if net.segments[segment].barrier: return false
			if first:
				if int(leg.segment) != _s_segment or not net.segment_contains(_s_segment, int(leg.p), _s_u): return false
				if _s_u < minf(leg.a, leg.b) - 0.5 or _s_u > maxf(leg.a, leg.b) + 0.5: return false
			elif previous_point.distance_to(net.point_at(path, leg.a)) > 2.5:
				# v37 turns at a dead end short of the nominal start of the return leg.
				if previous_segment != segment or previous_arc < minf(leg.a, leg.b) or previous_arc > maxf(leg.a, leg.b): return false
			previous_point = net.point_at(path, leg.b)
			previous_segment = segment
			previous_arc = float(leg.b)
	return previous_point != Vector2.INF


func _stream_record():
	if not on_stream: return null
	return {"path": _s_path, "u": _s_u, "dir": _s_dir, "segment": _s_segment}


func _route_record() -> Array:
	var legs: Array = []
	for leg in _net_route:
		if leg.t == "l":
			var points: Array = []
			for point in leg.pts: points.append([point.x, point.y])
			legs.append({"t": "l", "pts": points, "lake": int(leg.get("lake", -1))})
		elif leg.t == "s":
			legs.append({"t": "s", "p": int(leg.p), "a": float(leg.a), "b": float(leg.b), "segment": int(leg.segment), "dir": int(leg.dir)})
		else:
			legs.append({"t": "x"})
	return legs


func _goal_record():
	if _net_goal.is_empty(): return null
	var record := _net_goal.duplicate()
	var pos: Vector2 = record.get("pos", Vector2.ZERO)
	record["pos"] = [pos.x, pos.y]
	return record


static func _vec(value, fallback: Vector2) -> Vector2:
	if value is Vector2: return value
	if value is Array and value.size() == 2: return Vector2(float(value[0]), float(value[1]))
	return fallback


func _draw() -> void:
	# In 3D the boat keeps sailing (the 3D view reads its pose and wake) but the
	# window culls its 2D hull: skip the drawing until the map is shown again.
	if Art.skip_culled_draws and get_viewport().canvas_cull_mask & visibility_layer == 0:
		Art.skipped_draws += 1
		add_to_group(CULLED_DRAWS)
		return
	Art.drawn += 1
	var winter: bool = world != null and world._season == "winter"
	Art.draw_hull(self, winter)
	if not held:
		Art.draw_mode(self, mode_icon(), 0.85 if frozen else 1.0)
