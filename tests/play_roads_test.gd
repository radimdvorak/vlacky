extends "res://tests/play_suite_base.gd"
const Obstacles := preload("res://scripts/free_drive_obstacles.gd")
const DriveView := preload("res://scripts/view3d/world_view.gd")
const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
## Silnice a křižovatky: přechody, mosty přes silnici, kontakty silnic a provoz na křižovatkách (přednost, odbočování, značky).

## `--assist-only=<part>` runs one part of `_free_drive_assist_checks`.
var _assist_only := ""


func _run() -> void:
	_saved_buses = _bus_levels()
	_suite_label = "Play roads"
	await _fresh()
	var scenarios := [
		_tangent_loop_junction_traffic, _crossing_gate_alignment, _close_crossing_traffic, _short_junction_gridlock, _junction_yield_recovery,
		_junction_right_of_way, _junction_signs, _junction_queue_regressions, _junction_left_turns, _junction_snapshot_races, _junction_round3,
		_junction_final, _junction_sign_editing, _junction_sign_review, _near_endpoint_gridlock, _traffic_lights,
		_traffic_light_editing, _traffic_light_lifecycle, _traffic_light_overlay, _traffic_light_pedestrians, _traffic_light_review_fixes, _bridge_post_rail, _bridge_post_water_edits, _bridge_post_clearance, _bridge_post_room, _bridge_post_deck_signals, _bridge_post_pedestrian_frames, _free_fast_path_equivalence, _fast_path_stores_at_reach, _signal_aspect_lookup, _free_drive_stage1, _free_drive_throttle_and_inertia, _protected_drive_motion, _protected_drive_geometry, _protected_drive_history, _protected_drive_invalidation,
		_connected_bridges, _free_drive_raised_junctions, _connected_bridge_elevation, _connected_bridge_edits, _connected_underpass, _connected_crossings, _connected_rail_clearance, _connected_obstacle_details, _connected_gate_restart, _connected_parallel_track, _connected_shallow_crossing, _connected_adjacent_gates, _connected_ramp_entry, _connected_bridge_history, _connected_restore_strip, _drive_deck_reload, _drive_crossing_clearance, _drive_switch_opening, _flatbed, _drive_truck, _manual_truck_cargo, _warehouse_play, _transship_play, _drive_bus_motion, _drive_bus_doors, _manual_bus_rides, _manual_bus_destinations, _service_bay_edits, _free_drive_assist_checks, _driving_feel, _driving_feel_grounds, _driving_feel_signals, _driving_tracks, _driving_tracks_lifetime, _piles_places, _piles_hits, _piles_lifetime, _piles_sounds, _lift_invitation, _lift_ride, _lift_out, _lift_release, _lift_way, _lift_ways_round, _lift_taken_goal, _lift_undo, _lift_saving, _lift_saving_out, _lift_tower_ride, _lift_tower_choice, _lift_tower_troubles, _lift_tower_kept, _wash_dirt, _wash_foam, _wash_edits, _wash_camera, _wash_room, _wash_passenger, _wash_sound, _driving_sounds, _field_sounds, _manual_truck_guards, _connected_rail_headroom, _connected_shallow_gate, _connected_merged_crossing, _connected_loop_gates
	]
	if "--service-bays-only" in OS.get_cmdline_user_args(): scenarios = [_drive_bus_doors, _manual_bus_rides, _drive_truck, _manual_truck_cargo, _manual_bus_destinations, _service_bay_edits, _free_drive_assist_checks, _manual_truck_guards]
	if "--free-drive-only" in OS.get_cmdline_user_args(): scenarios = [_free_drive_stage1, _free_drive_throttle_and_inertia, _protected_drive_motion, _protected_drive_geometry, _protected_drive_history, _protected_drive_invalidation, _connected_bridges, _free_drive_raised_junctions, _connected_bridge_elevation, _connected_bridge_edits, _connected_underpass, _connected_crossings, _connected_rail_clearance, _connected_obstacle_details, _connected_gate_restart, _connected_parallel_track, _connected_shallow_crossing, _connected_adjacent_gates, _connected_ramp_entry, _connected_bridge_history, _connected_restore_strip, _drive_deck_reload, _drive_crossing_clearance, _drive_switch_opening, _flatbed, _drive_truck, _manual_truck_cargo, _drive_bus_motion, _drive_bus_doors, _manual_bus_rides, _manual_bus_destinations, _service_bay_edits, _free_drive_assist_checks, _driving_feel, _driving_feel_grounds, _driving_feel_signals, _driving_tracks, _driving_tracks_lifetime, _piles_places, _piles_hits, _piles_lifetime, _piles_sounds, _lift_invitation, _lift_ride, _lift_out, _lift_release, _lift_way, _lift_ways_round, _lift_taken_goal, _lift_undo, _lift_saving, _lift_saving_out, _lift_tower_ride, _lift_tower_choice, _lift_tower_troubles, _lift_tower_kept, _driving_sounds, _field_sounds, _manual_truck_guards, _connected_rail_headroom, _connected_shallow_gate, _connected_merged_crossing, _connected_loop_gates]
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--assist-only"): continue
		scenarios = [_free_drive_assist_checks]
		_assist_only = arg.trim_prefix("--assist-only").trim_prefix("=")
	if "--feel-only" in OS.get_cmdline_user_args(): scenarios = [_driving_feel, _driving_feel_grounds, _driving_feel_signals, _driving_tracks, _driving_tracks_lifetime, _piles_places, _piles_hits, _piles_lifetime, _piles_sounds, _driving_sounds, _field_sounds]
	if "--junctions-only" in OS.get_cmdline_user_args(): scenarios = [_short_junction_gridlock, _junction_yield_recovery, _junction_right_of_way, _junction_signs, _junction_queue_regressions, _junction_left_turns, _junction_snapshot_races, _junction_round3, _junction_final, _junction_sign_editing, _junction_sign_review, _near_endpoint_gridlock, _traffic_lights, _traffic_light_editing, _traffic_light_lifecycle, _traffic_light_overlay, _traffic_light_pedestrians, _traffic_light_review_fixes]
	if "--fastpath-only" in OS.get_cmdline_user_args(): scenarios = [_free_fast_path_equivalence, _fast_path_stores_at_reach, _signal_aspect_lookup]
	if "--signs-only" in OS.get_cmdline_user_args(): scenarios = [_junction_signs, _junction_sign_editing, _junction_sign_review]
	if "--left-turns-only" in OS.get_cmdline_user_args(): scenarios = [_junction_left_turns, _junction_snapshot_races, _junction_round3, _junction_final]
	if "--piles-only" in OS.get_cmdline_user_args(): scenarios = [_piles_places, _piles_hits, _piles_lifetime, _piles_sounds, _field_sounds]
	if "--wash-only" in OS.get_cmdline_user_args(): scenarios = [_wash_dirt, _wash_foam, _wash_edits, _wash_camera, _wash_room, _wash_passenger, _wash_sound]
	if "--lift-only" in OS.get_cmdline_user_args(): scenarios = [_lift_invitation, _lift_ride, _lift_out, _lift_release, _lift_way, _lift_ways_round, _lift_taken_goal, _lift_undo, _lift_saving, _lift_saving_out, _lift_tower_ride, _lift_tower_choice, _lift_tower_troubles, _lift_tower_kept]
	if "--tangent-only" in OS.get_cmdline_user_args(): scenarios = [_tangent_loop_junction_traffic]
	await _run_scenarios(scenarios)
	await _finish()

## The checks `_advance` skips for a car far from every junction, zebra link and crossing
## (opt_free_fast_path) cannot change the course of the traffic: a signalized crossroads with a
## linked zebra, driven with the skips on and off, ends in the same state, also after the link is
## removed and laid again (the set of linked edges is collected afresh in every step).
func _free_fast_path_equivalence() -> void:
	var results: Array = []
	var seen := {"limited": 0, "linked": 0, "unlinked": 0, "link_mismatches": 0}
	for fast in [false, true]:
		var node := await _tl_ped_scene()
		_world._traffic.opt_free_fast_path = fast
		_world._traffic.opt_crossing_queries = fast
		_world._traffic._sim_time = 0.0
		_tl_ped_west_zebra()
		seed(31)
		for i in 6:
			var spec: Array = [[100.0, 1, 0], [330.0, 1, 0], [700.0, -1, 0], [900.0, -1, 0], [60.0, 1, 1], [420.0, -1, 1]][i]
			_spawn_road_car("car", spec[0], spec[1], 1.0, spec[2]).choice = 100 + i * 7919
		var traffic = _world._traffic
		var lengths := [1.0 / 60, 0.04, 1.0 / 60, 0.025, 0.05]
		for phase in 3:
			if phase == 1: _world._walkways.replace([])
			if phase == 2: _tl_ped_west_zebra()
			if not fast:
				if phase == 1: seen.unlinked += int(_world._roads.ped_signal_by_node.is_empty())
				else: seen.linked += int(not _world._roads.ped_signal_by_node.is_empty())
			for i in 420:
				traffic.step(lengths[i % lengths.size()])
				if not fast:
					# The zebra-link shortcut of _ped_signal_limit, asked both ways for every car, linked or not.
					for car in _world._cars:
						if not car.turn.is_empty(): continue
						traffic.opt_crossing_queries = true
						var shortcut: float = traffic._ped_signal_limit(car, true)
						traffic.opt_crossing_queries = false
						var full: float = traffic._ped_signal_limit(car, true)
						seen.link_mismatches += int(shortcut != full)
						seen.limited += int(full >= 0.0)
			var state: Array = _world._cars.map(func(car): return _right_of_way_snapshot(car))
			state.append(traffic._owners.keys().map(func(owner_node): return [owner_node, _world._cars.find(traffic._owners[owner_node])]))
			state.append(traffic._signal_states.keys().map(func(key): return [traffic._signal_states[key].get("phase"), traffic._signal_states[key].get("state"), traffic._signal_states[key].get("elapsed")]))
			results.append(state)
	_check(results.size() == 6 and results.slice(0, 3) == results.slice(3, 6), "Skipping the checks of a free-flowing car leaves the traffic state exactly as the full checks do, also as the zebra link is removed and laid again")
	_check(seen.linked == 2 and seen.unlinked == 1 and seen.limited > 0 and seen.link_mismatches == 0, "Fast-path test world links a zebra, loses and regains it, a car is held before it, and the link shortcut answers as the full test (%d, %d, %d, %d differences)" % [seen.linked, seen.unlinked, seen.limited, seen.link_mismatches])


## Everything a car remembers about its right of way, its place and its junction reservation.
func _right_of_way_snapshot(car) -> Array:
	return [car.position, car.rotation, car.speed, car.edge, car.progress, car.offset, car.junction_held, car.waiting, car.priority_since, car.won_since, car.signal_side, car.stop_since, car.stop_done, car.wait_seconds, car.turn.get("distance", -1.0)]


## The four stores of the fast path in _advance (a car far from the junction ahead has no hold: it
## forgets junction_held, priority_since, won_since and signal_side) are the same as what the full
## _junction_hold leaves, also for stale right-of-way state, at the boundary of the reach and with
## the junction reserved by another car standing at it: the car inside the reach must keep giving
## way to it (its hold stays), the car beyond the reach does not feel it (its hold is cleared), and
## both paths leave the reservation itself alone (the approaching car is advanced last).
func _fast_path_stores_at_reach() -> void:
	var seen := {"far_cleared": 0, "inside_held": 0, "reservations": 0}
	var results: Dictionary = {}
	for fast in [false, true]:
		for margin in [-30.0, -0.05, 0.05, 30.0]:
			await _tl_ped_scene(false)
			var traffic = _world._traffic
			traffic.opt_free_fast_path = fast
			traffic._sim_time = 10.0
			var car = _spawn_road_car("car", 100.0, 1, 1.0, 0)
			var other = _spawn_road_car("car", 700.0, -1, 1.0, 0)
			traffic.step(0.0001)
			var network = _world._roads.network
			var edge: Dictionary = network.edges[car.edge]
			var node: int = edge.to if car.direction > 0 else edge.from
			# The owner stands 20 units before the same junction on another of its roads.
			for candidate in network.edges.size():
				if candidate == car.edge: continue
				var arm: Dictionary = network.edges[candidate]
				if arm.to != node and arm.from != node: continue
				other.edge = candidate
				other.direction = 1 if arm.to == node else -1
				other.progress = arm.length - 20.0
				other.speed = 0.0
				other.pose()
				break
			var reach: float = maxf(traffic.PRIORITY_REACH, traffic._trim(car.edge, node) + 50.0)
			# margin > 0: farther from the junction than the reach, so no hold
			car.progress = edge.length - reach - margin
			car.speed = 0.0
			car.pose()
			car.junction_held = true
			car.priority_since = 3.0
			car.won_since = 4.0
			car.signal_side = 1
			traffic._owners[node] = other
			# The owner is advanced first, so it cannot take the reservation back after the approaching
			# car (the last one moved) has been through the fast path or the full hold.
			_world._cars.erase(other)
			_world._cars.insert(0, other)
			traffic.step(0.0001)
			var reserved: bool = traffic._owners.get(node) == other
			seen.reservations += int(reserved)
			_check(reserved and other.edge != car.edge, "The junction stays reserved by the car standing at it (fast %s, margin %+.2f)" % [fast, margin])
			var snapshot: Array = _right_of_way_snapshot(car)
			snapshot.append(_right_of_way_snapshot(other))
			snapshot.append(traffic._owners.keys().map(func(owner_node): return [owner_node, _world._cars.find(traffic._owners[owner_node])]))
			results[[fast, margin]] = snapshot
			if margin > 0.0 and fast:
				_check(not car.junction_held and car.priority_since == -1.0 and car.won_since == -1.0 and car.signal_side == 0, "Beyond the reach (%+.2f) the fast path clears the four right-of-way stores" % margin)
				seen.far_cleared += 1
			if margin < 0.0:
				_check(car.junction_held, "Inside the reach (%+.2f) a car still gives way to the car that owns the junction (fast %s)" % [margin, fast])
				seen.inside_held += int(car.junction_held)
	var same := true
	for margin in [-30.0, -0.05, 0.05, 30.0]: same = same and results[[false, margin]] == results[[true, margin]]
	_check(same, "At and around the edge of the junction reach the fast path leaves the same right-of-way and reservation state as the full hold, with the junction reserved")
	_check(seen.far_cleared == 2 and seen.inside_held == 4 and seen.reservations == 8, "Far margins, held cars inside the reach and every reservation were checked directly (%s)" % [seen])


## signal_aspect answers one arm without the array of all arms: the same aspect as that array
## holds, for every controller state, phase and arm, and -1 beyond the arms and for an unknown junction.
func _signal_aspect_lookup() -> void:
	var node := await _tl_ped_scene()
	var traffic = _world._traffic
	var info: Dictionary = _world._roads.signal_nodes[node]
	var st: Dictionary = traffic._signal_states[node]
	var arms: int = info.arm_group.size()
	var groups: int = info.groups.size()
	var compared := 0
	var differences := 0
	var distinct := {}
	for state in [TrafficLights.STATE_GREEN, TrafficLights.STATE_YELLOW, TrafficLights.STATE_ALL_RED, TrafficLights.STATE_RED_YELLOW, 9]:
		for phase in groups:
			for next_phase in groups:
				st.state = state
				st.phase = phase
				st.next_phase = next_phase
				var all: PackedInt32Array = traffic.signal_aspects_for(node)
				for arm in range(-1, arms + 2):
					var expected: int = all[arm] if arm >= 0 and arm < all.size() else -1
					compared += 1
					if traffic.signal_aspect(node, arm) != expected: differences += 1
					distinct[expected] = true
	_check(traffic.signal_aspect(node + 1000, 0) == -1 and traffic.signal_aspects_for(node + 1000).is_empty(), "An unknown junction has no aspect")
	_check(compared > 100 and distinct.size() >= 4 and differences == 0, "signal_aspect equals the aspects array for every state, phase and arm (%d compared, %d aspects seen, %d differences)" % [compared, distinct.size(), differences])


## A loop touching a straight road at a 0° tangent (the layout of seed 202612043): its
## first and last lanes run alongside the road's lanes, so cars driving towards each
## other there used to stop nose to nose. The trim of such an arm must grow beyond 40 px.
func _tangent_loop_junction_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 600), Vector2(1120, 600)]), _ring_road(Vector2(1000, 490), 110.0, 24)])
	_world._traffic.adopt_network()
	var arms := _junction_arms(Vector2(1000, 600))
	var tangent_trim: float = _world._traffic._trim(arms["east_0"], arms["node"])
	_check(tangent_trim > Main.RoadTraffic.JUNCTION_APPROACH + 1.0 and _world._traffic._trim(arms["east_1"], arms["node"]) > Main.RoadTraffic.JUNCTION_APPROACH + 1.0, "Tangent arms of a road and a loop keep a longer junction trim (%.0f px)" % tangent_trim)
	# A right-angled T junction keeps the usual trim exactly.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 600), Vector2(1120, 600)]), PackedVector2Array([Vector2(1000, 600), Vector2(1000, 380)])])
	_world._traffic.adopt_network()
	arms = _junction_arms(Vector2(1000, 600))
	_check(_world._traffic._trim(arms["north_1"], arms["node"]) == Main.RoadTraffic.JUNCTION_APPROACH, "A right-angled junction keeps the usual 40 px trim")
	# Cars on the straight road and on the loop, a bus turning back at the blind end.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 600), Vector2(1120, 600)]), _ring_road(Vector2(1000, 490), 110.0, 24)])
	_world._traffic.adopt_network()
	var ring_length: float = _world._roads.network.curves[1].get_baked_length()
	# Every car starts clear of the others and before its own waiting line.
	var cars: Array = [
		_spawn_road_car("bus", 855.0, 1, 1.0, 0),
		_spawn_road_car("car", 905.0, -1, 1.0, 0),
		_spawn_road_car("car", 90.0, 1, 1.0, 1),
		_spawn_road_car("car", 300.0, -1, 1.0, 1),
		_spawn_road_car("car", ring_length - 150.0, 1, 1.0, 1),
	]
	var last := {}
	var travelled := {}
	var passed := {}
	var inside := {}
	var longest_wait := 0.0
	for car in cars:
		last[car] = car.position
		travelled[car] = 0.0
		passed[car] = false
		inside[car] = false
	arms = _junction_arms(Vector2(1000, 600))
	var network = _world._roads.network
	for i in 60 * 60:
		_world._traffic.step(1.0 / 60.0)
		for car in cars:
			travelled[car] += car.position.distance_to(last[car])
			last[car] = car.position
			# Through means out again: the turn is over and the car well along a road leaving the node.
			if not car.turn.is_empty(): inside[car] = car.turn_node == arms["node"]
			elif inside[car] and car.edge >= 0:
				var edge: Dictionary = network.edges[car.edge]
				var from: int = edge.from if car.direction > 0 else edge.to
				if from == arms["node"] and car.progress > _world._traffic._trim(car.edge, from) + 20.0: passed[car] = true
			longest_wait = maxf(longest_wait, car.wait_seconds)
	var least_travelled := INF
	for car in cars: least_travelled = minf(least_travelled, travelled[car])
	# The old deadlock held a car still for the whole minute; a queue here clears within seconds.
	_check(longest_wait < 20.0, "No car waits long at a tangent junction (longest wait %.1f s)" % longest_wait)
	_check(least_travelled > 250.0, "Every car drives on past the tangent junction (least %.0f px in 60 s)" % least_travelled)
	_check(cars.all(func(car): return passed[car]), "Every car drives through the tangent junction and out along a road (%d of %d)" % [cars.filter(func(car): return passed[car]).size(), cars.size()])


## An L-shaped corner: a long street and a short blind arm meet at a right angle, so the
## corner has only two ports. A bus comes back out of the blind arm to turn onto the street,
## a car drives in along the street and a car goes down the arm to its dead end and back.
## The car waiting on the street stopped inside the bus's turn, and the bus waited for it
## while the car in the arm waited for the bus: all three froze for the whole run.


## A closed circle of `sides` straight pieces, starting and ending at its bottom point.
func _ring_road(center: Vector2, radius: float, sides: int) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in sides + 1:
		var angle := PI * 0.5 + TAU * i / sides
		ring.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return ring


## The junction at `point`: its node and the edge of each arm, keyed by compass side and road ("east_0").


## The junction at `point`: its node and the edge of each arm, keyed by compass side and road ("east_0").
func _junction_arms(point: Vector2) -> Dictionary:
	var network = _world._roads.network
	var found := {}
	for node in network.nodes.size():
		if network.nodes[node].position.distance_to(point) > 0.5: continue
		found["node"] = node
		var arms: Dictionary = _world._traffic._arms(node)
		for i in network.nodes[node].ports.size():
			var port: Dictionary = network.nodes[node].ports[i]
			var axis: Vector2 = arms.axes[i]
			var side := "east" if axis.x > 0.5 else "west" if axis.x < -0.5 else "south" if axis.y > 0.0 else "north"
			found["%s_%d" % [side, network.edges[port.edge].road]] = port.edge
	return found


## Runs the helpers' clock and the walking animations until the visit is over.


func _crossing_gate_alignment() -> void:
	for angles in [Vector2(0, 0.35), Vector2(0.7, 0.8), Vector2(-0.9, -0.35), Vector2(0.4, PI * 0.5)]:
		await _fresh()
		_world._traffic.set_process(false)
		var center := Vector2(640, 360)
		var rail := Vector2.from_angle(angles.x)
		var axis := Vector2.from_angle(angles.x + angles.y)
		var track := Main.Track.new()
		track.add_point(center - rail * 1000)
		track.add_point(center + rail * 1000)
		track.finalize()
		_world._track_layer.add_child(track)
		_world._tracks.append(track)
		_world._roads.replace([PackedVector2Array([center - axis * 650, center + axis * 650])])
		var gate = _world._roads.crossings[0].feature
		gate.set_process(false)
		gate.barrier = 1
		var aligned := true
		for side in [-1, 1]:
			var post: Vector2 = gate.crossing_post(side)
			var arm: Vector2 = gate.barrier_arm(side)
			var normal: Vector2 = gate.road_direction.orthogonal()
			aligned = aligned and absf(arm.y) < 0.01 and absf(post.y) > Main.Track.BED_HALF
			# A lowered arm must span both shoulders, even on an oblique road.
			aligned = aligned and absf(absf((post - gate.road_origin).dot(normal)) - 31) < 0.1
			aligned = aligned and absf(absf((post + arm - gate.road_origin).dot(normal)) - 31) < 0.1
		_check(aligned, "Closed gates follow rotated rails and span the full road at " + str(angles))
		for kind in ["car", "bus"]:
			for direction in [-1, 1]:
				var car := Main.RoadCar.new()
				car.world = _world
				car.kind = kind
				car.road = 0
				car.direction = direction
				car.offset = 650 - direction * 450
				_world.add_child(car)
				_world._cars.append(car)
			_world._traffic.adopt_network()
			gate.barrier = 1
			_advance_cars(7)
			for car in _world._cars:
				var side: int = -car.direction
				var post: Vector2 = gate.crossing_post(side)
				var position: Vector2 = gate.to_local(car.position)
				var forward := Vector2.from_angle(car.rotation - gate.global_rotation)
				var body_reach: float = car.body_half_length() * absf(forward.y) + 9 * absf(forward.x)
				var gap: float = (position.y - post.y) * signf(side * gate.road_direction.y) - body_reach
				_check(car.waiting and gap > 0, "Both directions stop the entire " + kind + " behind the oblique gate at " + str(angles))
			gate.barrier = 0
			_advance_cars(7)
			for car in _world._cars:
				_check((car.offset - 650) * car.direction > 100, kind + " resumes through the open crossing at " + str(angles))
				car.queue_free()
			_world._cars.clear()


func _close_crossing_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	for y in [300, 400]: _stroke([Vector2(200, y), Vector2(1100, y)])
	_world._roads.replace([PackedVector2Array([Vector2(600, 100), Vector2(600, 600)])])
	_world._place_car(Vector2(587, 180))
	var car = _world._cars[0]
	var gates: Array = _world._roads.crossings.map(func(c): return c.feature)
	for gate in gates: gate.set_process(false)
	gates[1].barrier = 1
	_check(_world._traffic._blocks.size() == 1, "Nearby crossings share one protected road block")
	_advance_cars(2)
	_check(car.waiting and car.position.y < 234, "Closed second crossing holds incoming car before first railway")
	car.offset = 420
	car.direction = -1
	_world._traffic.adopt_network()
	gates[1].barrier = 0
	gates[0].barrier = 1
	_advance_cars(2)
	_check(car.waiting and car.position.y > 466, "Shared crossing block protects opposite traffic direction too")
	for gate in gates: gate.barrier = 0
	car.offset = 233
	car.direction = 1
	car.stopped = true
	_world._traffic.adopt_network()
	for i in 2:
		var train = Main.Train.new()
		train.network = _world._network
		train.setup(_world._tracks[i], Color.RED, 0)
		_world._train_layer.add_child(train)
		_world._trains.append(train)
		train.park_at(340 + i * 10)
		train.set_stopped(false)
		train.set_process(false)
	for gate in gates: gate._process(1)
	var safe := true
	var largest_step := 0.0
	for i in 240:
		for train in _world._trains: train._process(1.0 / 60)
		for gate in gates: gate._process(1.0 / 60)
		var previous: Vector2 = car.position
		_world._traffic.step(1.0 / 60)
		largest_step = maxf(largest_step, previous.distance_to(car.position))
		safe = safe and _world._traffic.clear_pose(car, car.position, car.rotation)
	_check(safe and largest_step < 2, "Trapped car clears nearby crossings continuously without driving through either train")
	_check(car.stopped and car.position.y > 455 and _world._trains.all(func(train): return train.cars[0].position.x > 800), "Existing mutual wait resolves and pause request applies only after whole crossing block clears")
	var parked: Vector2 = car.position
	_advance_cars(1)
	_check(car.position == parked, "Car keeps requested pause after leaving grouped crossings")
	# A parked exit queue must not draw another car into the railway block.
	for train in _world._trains:
		train.park_at(850)
		train.set_stopped(true)
	for gate in gates:
		gate.approaching = false
		gate.barrier = 0
	car.offset = 367
	_world._traffic.adopt_network()
	_world._place_car(Vector2(587, 180))
	var follower = _world._cars[-1]
	_advance_cars(3)
	_check(follower != car and follower.waiting and follower.position.y < 234, "Occupied far exit holds cars outside both crossings")
	await _fresh()
	_world._traffic.set_process(false)
	for x in [500, 600]: _stroke([Vector2(x, 150), Vector2(x, 500)])
	var loop := PackedVector2Array([Vector2(550, 300), Vector2(1000, 300), Vector2(1000, 650), Vector2(100, 650), Vector2(100, 300), Vector2(550, 300)])
	_world._roads.replace([loop])
	_world._place_car(Vector2(750, 287))
	car = _world._cars[0]
	for crossing in _world._roads.crossings:
		crossing.feature.set_process(false)
		crossing.feature.barrier = 1
	_check(_world._traffic._blocks.size() == 1 and _world._traffic._blocks[0].end > _world._roads.network.curves[0].get_baked_length(), "Crossing block merges across closed road seam")
	var forward_limit: float = _world._traffic._crossing_limit(car)
	car.offset = _world._roads.network.curves[0].get_baked_length() - 200
	car.direction = 1
	_world._traffic.adopt_network()
	var reverse_limit: float = _world._traffic._crossing_limit(car)
	_check(forward_limit > 0 and forward_limit < 100 and reverse_limit > 0 and reverse_limit < 100, "Loop-seam block stops either lane at correct outer approach")
	# Derived traffic repair leaves stored road geometry and car binding intact.
	var expected_roads: Array = _world._roads.paths.duplicate()
	var data := Main.WorldStore.capture(_world)
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._roads.paths == expected_roads and _world._cars[0].road == 0 and _world._traffic._blocks.size() == 1, "Reload rebuilds crossing groups without changing canonical road paths or schema")
	await _crossing_turn_retreat()


func _crossing_turn_retreat() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var track := Main.Track.new()
	track.add_point(Vector2(640, 100))
	track.add_point(Vector2(640, 660))
	track.finalize()
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._roads.replace([PackedVector2Array([Vector2(340, 400), Vector2(920, 400)]),
		PackedVector2Array([Vector2(630, 400), Vector2(630, 170)])])
	var gate = _world._roads.crossings[0].feature
	gate.set_process(false)
	var bus := Main.RoadCar.new()
	bus.world = _world
	bus.kind = "bus"
	bus.road = 0
	bus.offset = 250
	bus.choice = 2  # Select the straight exit through the junction after retreating.
	_world.add_child(bus)
	_world._cars.append(bus)
	traffic.adopt_network()
	var node: int = _world._roads.network.edges[bus.edge].to
	bus.turn = traffic._plan(bus, node, traffic._trim(bus.edge, node))
	bus.turn.distance = 10.0
	bus.turn_curve = Main.RoadCar.curve_from(bus.turn.points)
	bus.pose()
	_world._place_car(Vector2(540, 413))
	var behind = _world._cars[-1]
	behind.stopped = true
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(_world._tracks[0], Color.RED, 0)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.park_at(275)
	train.set_stopped(false)
	train.set_process(false)
	_check(traffic.train_crossing_limit(train) == 0, "Bus part way through a turn holds an approaching locomotive")
	var left_turn := false
	var safe := true
	var farthest_back := bus.position.x
	var dt := 1.0 / 60
	for i in 720:
		if i == 240:
			_check(behind != bus and bus.crossing_retreat and absf(bus.position.x - 590) < 1, "Bus leaves room for the car behind it while backing away")
			_world._cars.erase(behind)
			behind.queue_free()
		var previous := bus.position
		train._process(dt)
		gate._process(dt)
		traffic.step(dt)
		farthest_back = minf(farthest_back, bus.position.x)
		left_turn = left_turn or (bus.position.x < 590 and bus.turn.is_empty())
		safe = safe and traffic._crossing_body_clear(bus.position, bus.rotation, train, bus) and previous.distance_to(bus.position) < 2.0
	_check(left_turn and farthest_back < 580, "Bus safely backs out of the turn and along its own lane until the crossing block is clear")
	_check(safe and train.cars[0].position.y > 470 and bus.position.x > 690, "Train passes the waiting bus and the bus then crosses without overlap or a jump")


func _short_junction_gridlock() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/short_bridge_junction.json"))
	var roads: Array = []
	for path in fixture.roads:
		var points := PackedVector2Array()
		for point in path: points.append(Vector2(point[0], point[1]))
		roads.append(points)
	_world._streams.replace([PackedVector2Array([Vector2(650, 180), Vector2(650, 320)])])
	_world._roads.replace(roads)
	_check(_world._roads.network.nodes.filter(func(node): return node.ports.size() == 3).size() == 2 and not _world._roads.bridges.is_empty(), "Bridge-junction fixture retains two nearby T junctions and automatic road bridge")
	for record in fixture.cars:
		var car = Main.RoadCar.new()
		car.world = _world
		_world.add_child(car)
		var state: Dictionary = record.duplicate(true)
		state.merge({"position": Vector2.ZERO, "rotation": 0.0, "stopped": false, "color": Main.TRAIN_COLORS[_world._cars.size() % Main.TRAIN_COLORS.size()]})
		if not state.turn.is_empty():
			var points := PackedVector2Array()
			for point in state.turn.points: points.append(Vector2(point[0], point[1]))
			state.turn.points = points
		car.restore_motion(state)
		_world._cars.append(car)
	_world._traffic.adopt_network()
	var traveled: Array = []
	for car in _world._cars: traveled.append(0.0)
	var safe := true
	var largest_step := 0.0
	for frame in 720:
		var previous: Array = _world._cars.map(func(car): return car.position)
		var step_safe := _advance_cars(1.0 / 60)
		safe = step_safe and safe
		for i in _world._cars.size():
			var step: float = previous[i].distance_to(_world._cars[i].position)
			traveled[i] += step
			largest_step = maxf(largest_step, step)
	_check(traveled.all(func(distance): return distance > 80), "All six cars escape reported short-connector gridlock instead of waiting on each other")
	# Outer lanes travel farther than their centreline on curved approaches.
	_check(safe and largest_step < 3, "Dense turning traffic keeps physical clearance and moves continuously without teleporting")
	var saved := Main.WorldStore.capture(_world)
	var positions: Array = _world._cars.map(func(car): return car.position)
	await _fresh()
	Main.WorldStore.restore(_world, saved)
	var stable := Main.WorldStore.validate(saved)
	for i in positions.size(): stable = stable and _world._cars[i].position.distance_to(positions[i]) < 0.01
	_check(stable, "Restart preserves six-car poses and pending turns without serializing temporary waiting state")
	_world._traffic.set_process(false)
	for car in _world._cars: car.stopped = false
	traveled.fill(0.0)
	safe = true
	for frame in 720:
		var previous: Array = _world._cars.map(func(car): return car.position)
		safe = _advance_cars(1.0 / 60) and safe
		for i in _world._cars.size(): traveled[i] += previous[i].distance_to(_world._cars[i].position)
	_check(safe and traveled.all(func(distance): return distance > 80), "Restored dense traffic continues safely through repeated junction and dead-end turns")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 150)])])
	_world._place_car(Vector2(663, 290))
	var parked = _world._cars[0]
	parked.stopped = true
	var parked_at: Vector2 = parked.position
	_world._place_car(Vector2(550, 363))
	var arriving = _world._cars[1]
	arriving.choice = 0  # Preferred branch is blocked; straight exit stays clear.
	var safe_exit := _advance_cars(5.5)
	_check(safe_exit and arriving.position.x > 750 and parked.position == parked_at and parked.stopped, "Waiting driver selects free junction exit while respecting deliberately parked car")


func _near_endpoint_gridlock() -> void:
	# Reduced from the two cars stuck in the player's saved world. The last
	# point of this returning road misses its own centreline by 0.64 units.
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/near_endpoint_gridlock.json"))
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		var paths: Array = []
		for path in fixture.roads:
			var points := PackedVector2Array()
			for point in path: points.append(Vector2(point[0], point[1]))
			paths.append(points)
		_world._roads.replace(paths)
		var records: Array = fixture.cars.duplicate(true)
		if reverse_order: records.reverse()
		for record in records:
			var car := Main.RoadCar.new()
			car.world = _world
			_world.add_child(car)
			record.merge({"position": Vector2.ZERO, "rotation": 0.0, "stopped": false, "color": Color.RED, "turn": {}})
			car.restore_motion(record)
			_world._cars.append(car)
		_world._traffic.adopt_network()
		var saved := Main.WorldStore.capture(_world)
		var positions: Array = _world._cars.map(func(car): return car.position)
		await _fresh()
		Main.WorldStore.restore(_world, saved)
		_world._traffic.set_process(false)
		var stable := true
		for i in 2:
			stable = stable and _world._cars[i].position.distance_to(positions[i]) < 0.01
			_world._cars[i].stopped = false
		var network = _world._roads.network
		_check(stable and network.edges.size() == 2 and network.nodes.any(func(node): return node.ports.size() == 3), "Saved returning road reconnects at its nearly touching end without a tiny extra loop")
		var traveled := [0.0, 0.0]
		var smallest_gap := INF
		var largest_step := 0.0
		for frame in 600:
			var before: Array = _world._cars.map(func(car): return car.position)
			_world._traffic.step(1.0 / 60)
			for i in 2:
				var distance: float = before[i].distance_to(_world._cars[i].position)
				traveled[i] += distance
				largest_step = maxf(largest_step, distance)
			var first = _world._cars[0]
			smallest_gap = minf(smallest_gap, _world._traffic._car_gap(first.position, first.rotation, _world._cars[1], first))
			if traveled.all(func(distance): return distance > 100): break
		_check(traveled.all(func(distance): return distance > 100), "Both reported cars escape the near-endpoint junction in either processing order")
		_check(smallest_gap >= _world._traffic.TURN_GAP - 0.01 and largest_step < 3, "Tighter recovery turns retain full physical clearance and continuous motion")


func _stalled_reservation(reverse_order := false) -> Dictionary:
	await _fresh()
	_world._traffic.set_process(false)
	# Minimal geometry from the reported scene: a 6.6-unit seam ends at a T.
	var original_roads := [
		PackedVector2Array([Vector2(500, 300), Vector2(487.059, 305.182), Vector2(473.846, 309.631), Vector2(460.393, 313.411), Vector2(220, 360)]),
		PackedVector2Array([Vector2(500, 300), Vector2(512.109, 293.962), Vector2(524.507, 291.088), Vector2(537.193, 292.812), Vector2(900, 440)]),
		PackedVector2Array([Vector2(505.912, 297.052), Vector2(507.181, 310.704), Vector2(506.570, 324.415), Vector2(504.290, 338.137), Vector2(450, 580)])]
	_world._roads.replace(original_roads)
	var records := [{"road": 1, "offset": 4.6245, "direction": 1, "choice": 123}, {"road": 2, "offset": 40.0, "direction": -1, "choice": 2}]
	if reverse_order: records.reverse()
	for record in records:
		record.merge(Main.Roads.Geometry.remap(_world._roads.paths, original_roads, record.road, record.offset, record.direction), true)
		var car = Main.RoadCar.new()
		car.world = _world
		_world.add_child(car)
		record.merge({"position": Vector2.ZERO, "rotation": 0.0, "stopped": false, "color": Color.RED, "turn": {}})
		car.restore_motion(record)
		_world._cars.append(car)
	_world._traffic.adopt_network()
	var inside = _world._cars[1 if reverse_order else 0]
	var owner = _world._cars[0 if reverse_order else 1]
	var edge: Dictionary = _world._roads.network.edges[inside.edge]
	var node: int = edge.to if inside.direction > 0 else edge.from
	_world._traffic._owners[node] = owner
	return {"inside": inside, "owner": owner, "node": node}


func _junction_yield_recovery() -> void:
	await _fresh()
	for reverse_order in [false, true]:
		var state := await _stalled_reservation(reverse_order)
		var poses: Array = _world._cars.map(func(car): return car.position)
		_world.set_simulation_paused(true)
		_world._traffic.step(10)
		_check(_world._cars.all(func(car): return car.wait_seconds == 0), "Paused traffic cannot age a stall or transfer a reservation")
		_world.set_simulation_paused(false)
		_advance_cars(0.75)
		_check(_world._traffic._owners[state.node] == state.owner and _world._cars[0].position.distance_to(poses[0]) < 0.01,
			"Recovery preserves ordinary short waits before attempting a yield")
		var traveled := [0.0, 0.0]
		var safe := true
		var largest_step := 0.0
		for frame in 600:
			var previous: Array = _world._cars.map(func(car): return car.position)
			safe = _advance_cars(1.0 / 60) and safe
			for i in 2:
				var distance: float = _world._cars[i].position.distance_to(previous[i])
				traveled[i] += distance
				largest_step = maxf(largest_step, distance)
		_check(traveled.all(func(distance): return distance > 100), "Both cars escape short-seam reservation deadlock regardless of vehicle iteration order")
		_check(safe and largest_step < 3, "Yielding recovery keeps collision clearance and continuous motion instead of teleporting")
	var state := await _stalled_reservation()
	state.owner.stopped = true
	var parked: Vector2 = state.owner.position
	_advance_cars(4)
	_check(state.owner.position == parked and state.owner.stopped and not _world._traffic._owners.values().has(state.owner),
		"A reservation holder stopped by a tap stays parked but gives the junction back")
	state.owner.stopped = false
	_advance_cars(8)
	_check(state.owner.position.distance_to(parked) > 80 and not state.inside.waiting, "Traffic recovers normally after manually stopped owner is released")
	state.inside.wait_seconds = 10
	state.inside.waiting = true
	_world._traffic.adopt_network()
	_check(state.inside.wait_seconds == 0 and not state.inside.waiting, "Rebuilding the road network discards stale stall age with old reservations")
	# Acute junction with a gentle bend on the leaving road: a waiting bus on the
	# side approach stops at GAP against the leaving bus's flank, whose forward
	# arc dips slightly below GAP (still above TURN_GAP) before clearing.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([
			PackedVector2Array([Vector2(460, 48), Vector2(350, 30), Vector2(284, 44), Vector2(240, 92), Vector2(234, 352)]),
			PackedVector2Array([Vector2(240, 92), Vector2(241, 45), Vector2(243.5, 22), Vector2(242, -30), Vector2(240, -240)])])
		var records := [
			{"kind": "bus", "road": 1, "offset": 52.0, "direction": 1, "choice": 7, "stopped": true},
			{"kind": "bus", "road": 0, "offset": 120.0, "direction": 1, "choice": 11, "stopped": false}]
		if reverse_order: records.reverse()
		for record in records:
			var bus := Main.RoadCar.new()
			bus.world = _world
			_world.add_child(bus)
			record.merge({"position": Vector2.ZERO, "rotation": 0.0, "color": Color.ORANGE, "turn": {}})
			bus.restore_motion(record)
			_world._cars.append(bus)
		_world._traffic.adopt_network()
		var leaving = _world._cars[1 if reverse_order else 0]
		var waiting_bus = _world._cars[0 if reverse_order else 1]
		# Let the approaching bus pull all the way up to the stopped leaving bus.
		_advance_cars(2.0)
		var grazed_gap: float = _world._traffic._car_gap(leaving.position, leaving.rotation, waiting_bus, leaving)
		leaving.stopped = false
		var traveled := [0.0, 0.0]
		var smallest_gap := INF
		var safe := true
		var largest_step := 0.0
		var saw_narrow_pass := false
		for frame in 360:
			var before: Array = _world._cars.map(func(car): return car.position)
			var before_rot: float = leaving.rotation
			var before_gap: float = _world._traffic._car_gap(leaving.position, leaving.rotation, waiting_bus, leaving)
			safe = _advance_cars(1.0 / 60) and safe
			for i in 2:
				var d: float = before[i].distance_to(_world._cars[i].position)
				traveled[i] += d
				largest_step = maxf(largest_step, d)
			var after_gap: float = _world._traffic._car_gap(leaving.position, leaving.rotation, waiting_bus, leaving)
			if not saw_narrow_pass and after_gap < _world._traffic.GAP and after_gap < before_gap - 0.0001 and leaving.position.distance_to(before[1 if reverse_order else 0]) > 0.01:
				var prev_pos: Vector2 = before[1 if reverse_order else 0]
				var list_rejects: bool = not _world._traffic.clear_pose(leaving, leaving.position, leaving.rotation, prev_pos, before_rot, false)
				var list_allows: bool = _world._traffic.clear_pose(leaving, leaving.position, leaving.rotation, prev_pos, before_rot, true)
				_world._traffic._build_spacing_grid()
				var grid_rejects: bool = not _world._traffic.clear_pose(leaving, leaving.position, leaving.rotation, prev_pos, before_rot, false)
				var grid_allows: bool = _world._traffic.clear_pose(leaving, leaving.position, leaving.rotation, prev_pos, before_rot, true)
				_world._traffic._clear_spacing_grid()
				saw_narrow_pass = list_rejects and list_allows and grid_rejects and grid_allows
			smallest_gap = minf(smallest_gap, after_gap)
		_check(saw_narrow_pass and grazed_gap < _world._traffic.GAP + 1.0 and smallest_gap < _world._traffic.GAP and traveled.all(func(distance): return distance > 100) and safe and smallest_gap >= _world._traffic.TURN_GAP - 0.01 and largest_step < 3,
			"Leaving bus clears a side-grazing waiting bus on a gently curved acute junction without deadlocking (list and grid)")


## Drives until every car has started its junction turn or `seconds` pass; returns
## the cars in the order they started turning, whether motion stayed safe,
## continuous and smoothly braked, and how long after any car began giving way
## one of them took the junction and started its turn. `frame` above 1/60 s drives through the slow-frame step.
func _junction_order(cars: Array, seconds: float, frame := 1.0 / 60) -> Dictionary:
	var order: Array = []
	var safe := true
	var largest_step := 0.0
	var harshest_brake := 0.0
	var steps: Array = cars.map(func(_car): return 0.0)
	var giving_way := -1.0
	var standoff := INF
	var claimed := INF
	for i in roundi(seconds / frame):
		var before: Array = cars.map(func(car): return car.position)
		if frame > 1.5 / 60: _world._traffic.run_frame(frame)
		else: _world._traffic.step(frame)
		for car in _world._cars: safe = safe and _world._traffic.clear_pose(car, car.position, car.rotation)
		if giving_way < 0.0 and cars.any(func(car): return car.priority_since >= 0.0): giving_way = i * frame
		if giving_way >= 0.0 and claimed == INF and _world._traffic._owners.values().any(func(owner): return owner in cars): claimed = (i + 1) * frame - giving_way
		for c in cars.size():
			var step: float = before[c].distance_to(cars[c].position)
			largest_step = maxf(largest_step, step)
			if cars[c] in order: continue
			# The step that enters the turn ends at the stop line; skip it.
			if not cars[c].turn.is_empty():
				order.append(cars[c])
				if order.size() == 1 and giving_way >= 0.0: standoff = (i + 1) * frame - giving_way
			else: harshest_brake = maxf(harshest_brake, steps[c] - step)
			steps[c] = step
		if order.size() == cars.size(): break
	return {"order": order, "safe": safe, "largest_step": largest_step, "harshest_brake": harshest_brake, "standoff": standoff, "claimed": claimed}


func _junction_right_of_way() -> void:
	await _fresh()
	# Each arm's car starts 150 units before the junction: they arrive together.
	var layouts := {
		"T": [PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])],
		"X": [PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 650)])]}
	for layout in layouts:
		var south_offset := 150.0 if layout == "T" else 400.0
		for variant in ["cars", "reversed", "bus"]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(layouts[layout])
			# From the west heading east, the south arm is on the right.
			var west: Node2D
			var south: Node2D
			if variant == "reversed":
				south = _junction_car(1, south_offset, -1)
				west = _junction_car(0, 300.0, 1)
			else:
				west = _junction_car(0, 300.0, 1)
				south = _junction_car(1, south_offset, -1, "bus" if variant == "bus" else "car")
			_world._traffic.adopt_network()
			var result := _junction_order([west, south], 8.0)
			_check(result.order == [south, west], "%s junction (%s): the vehicle from the right goes first" % [layout, variant])
			_check(result.safe and result.largest_step < 3 and result.harshest_brake < 0.1,
				"%s junction (%s): the car giving way brakes smoothly and keeps clearance" % [layout, variant])
	# All four arms taken: everyone has someone on the right, so the longest
	# waiting car goes after a short pause and the rest follow without a stall.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(layouts.X)
		var records := [[0, 300.0, 1], [0, 600.0, -1], [1, 100.0, 1], [1, 400.0, -1]]
		if reverse_order: records.reverse()
		var cars: Array = []
		for i in records.size(): cars.append(_junction_car(records[i][0], records[i][1], records[i][2], "bus" if i == 2 else "car", 3 + i * 17))
		_world._traffic.adopt_network()
		var started := _junction_order(cars, 4.0)
		var result := _junction_order(cars.filter(func(car): return car not in started.order), 10.0)
		_check(started.order.size() >= 1, "Four-way standoff: one vehicle starts within a few seconds")
		_check(started.order.size() + result.order.size() == 4 and started.safe and result.safe and maxf(started.largest_step, result.largest_step) < 3,
			"Four-way standoff: all four vehicles cross one at a time and traffic does not freeze")
	# One arm arrives a step or a few steps before the others, at full and at slow
	# frame steps: the patience rule must still pick one driver, not wait for the
	# 4.5 s give-up while processing order makes the waits leapfrog.
	var all_prompt := true
	var all_safe := true
	for frame in [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]:
		for early in [1.3, 6.0]:
			for shifted in 4:
				await _fresh()
				_world._traffic.set_process(false)
				_world._roads.replace(layouts.X)
				var records := [[0, 300.0, 1], [0, 600.0, -1], [1, 100.0, 1], [1, 400.0, -1]]
				var cars: Array = []
				for i in records.size():
					var offset: float = records[i][1] + early * records[i][2] * (1 if i == shifted else 0)
					cars.append(_junction_car(records[i][0], offset, records[i][2], "car", 3 + i * 17))
				_world._traffic.adopt_network()
				var started := _junction_order(cars, 5.0, frame)
				var rest := _junction_order(cars.filter(func(car): return car not in started.order), 10.0, frame)
				all_prompt = all_prompt and started.order.size() >= 1 and started.claimed < 2.0 and started.standoff < 3.0
				all_safe = all_safe and started.safe and rest.safe and started.order.size() + rest.order.size() == 4
	_check(all_prompt, "Four-way standoff with one arm a step or a few steps early: one driver takes the junction within 2 s and starts within 3 s at fine and slow frame steps")
	_check(all_safe, "Staggered four-way standoffs clear every arm safely at fine and slow frame steps")
	# A car from the right that the child stopped by tapping does not hold anyone.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(layouts.T)
	var stopped_right := _junction_car(1, 70.0, -1)
	var through := _junction_car(0, 300.0, 1)
	_world._traffic.adopt_network()
	stopped_right.stopped = true
	stopped_right.priority_since = 0.0  # A stale wait from before the tap is dropped.
	var parked_at: Vector2 = stopped_right.position
	var passed := _junction_order([through], 3.0)
	_check(passed.order == [through] and stopped_right.position == parked_at and stopped_right.priority_since < 0.0,
		"A car stopped by a tap on the right does not make others wait and forgets its old wait")
	# A skewed Y junction: from the west, the branch leaving down-left is on the right.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(450, 600)])])
		var west: Node2D
		var branch: Node2D
		if reverse_order:
			branch = _junction_car(1, 150.0, -1)
			west = _junction_car(0, 300.0, 1)
		else:
			west = _junction_car(0, 300.0, 1)
			branch = _junction_car(1, 150.0, -1)
		_world._traffic.adopt_network()
		var result := _junction_order([west, branch], 8.0)
		_check(result.order == [branch, west] and result.safe, "Skewed Y junction: the car from the slanted arm on the right goes first (%s)" % ("reversed" if reverse_order else "listed"))
	# The pair rule also holds when the game runs at the slow-frame step.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(layouts.X)
	var slow_west := _junction_car(0, 300.0, 1)
	var slow_south := _junction_car(1, 400.0, -1)
	_world._traffic.adopt_network()
	var slow := _junction_order([slow_west, slow_south], 8.0, _world._traffic.SLOW_FRAME_STEP)
	_check(slow.order == [slow_south, slow_west] and slow.safe, "X junction at the slow-frame step: the vehicle from the right goes first")


const SIGN_WEST := Vector2(-1, 0)
const SIGN_EAST := Vector2(1, 0)
const SIGN_NORTH := Vector2(0, -1)
const SIGN_SOUTH := Vector2(0, 1)


func _sign_layout(layout: String) -> Array:
	var cross := PackedVector2Array([Vector2(650, 100), Vector2(650, 650)])
	return [PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), cross if layout == "X" else PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])]


func _sign_node() -> int:
	return Main.Roads.Signs.junction_at(_world._roads.network, Vector2(650, 350), 8)


## Whether the main road of the junction runs between arms pointing along a and b.


## Whether the main road of the junction runs between arms pointing along a and b.
func _main_is(node: int, a: Vector2, b: Vector2) -> bool:
	var sign = _world._roads.sign_nodes.get(node)
	if sign == null: return false
	var axes: PackedVector2Array = Main.Roads.Signs.arms(_world._roads.network, node)
	var first: Vector2 = axes[sign.main[0]]
	var second: Vector2 = axes[sign.main[1]]
	return (first.dot(a) > 0.9 and second.dot(b) > 0.9) or (first.dot(b) > 0.9 and second.dot(a) > 0.9)


## Taps the main-road sign until it runs between a and b.


## Taps the main-road sign until it runs between a and b.
func _choose_main(node: int, a: Vector2, b: Vector2) -> bool:
	for i in 7:
		_world._roads.apply_sign(node, "main")
		if _main_is(node, a, b): return true
	return false


func _sign_step(frame: float) -> void:
	if frame > 1.5 / 60: _world._traffic.run_frame(frame)
	else: _world._traffic.step(frame)


func _junction_signs() -> void:
	var Signs = Main.Roads.Signs
	# Choosing signs: only the main pair cycles, the others are always minor.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var node := _sign_node()
	_check(node >= 0 and Signs.junction_at(_world._roads.network, Vector2(400, 350), 40) < 0, "Only the point of a junction takes a sign, not a plain road")
	_world._roads.apply_sign(node, "main")
	_check(_main_is(node, SIGN_WEST, SIGN_EAST), "T junction: the first main road is the straight one")
	var kinds: Array = _world.world_state.road_sign_marks.map(func(mark): return mark.kind)
	_check(kinds.count("main") == 2 and kinds.count("yield") == 1 and kinds.size() == 3, "T junction: two main signs and one give-way sign on the side road")
	_world._roads.apply_sign(node, "main")
	var second := _main_is(node, SIGN_WEST, SIGN_SOUTH) or _main_is(node, SIGN_EAST, SIGN_SOUTH)
	var second_pair: Array = _world._roads.sign_nodes[node].main.duplicate()
	_world._roads.apply_sign(node, "main")
	var third := _main_is(node, SIGN_WEST, SIGN_SOUTH) or _main_is(node, SIGN_EAST, SIGN_SOUTH)
	var both_bent: bool = second and third and _world._roads.sign_nodes[node].main != second_pair
	_world._roads.apply_sign(node, "main")
	_check(both_bent and _main_is(node, SIGN_WEST, SIGN_EAST) and _world._roads.signs.size() == 1, "T junction: further taps visit both bent main roads and return to the straight one")
	_world._roads.apply_sign(node, "stop")
	kinds = _world.world_state.road_sign_marks.map(func(mark): return mark.kind)
	_check(kinds.count("stop") == 1 and kinds.count("main") == 2 and _main_is(node, SIGN_WEST, SIGN_EAST), "STOP replaces give way on the side road and keeps the main road")
	_world._roads.apply_sign(node, "stop")
	_check(_world.world_state.road_sign_marks.any(func(mark): return mark.kind == "yield"), "A second STOP tap returns the side road to give way")
	_world._roads.apply_sign(node, "erase")
	_check(_world._roads.signs.is_empty() and _world.world_state.road_sign_marks.is_empty() and not _world._roads.apply_sign(node, "erase"), "The sign eraser removes every sign of the junction")
	_world._roads.apply_sign(node, "stop")
	_check(_main_is(node, SIGN_WEST, SIGN_EAST) and _world._roads.sign_nodes[node].stop, "STOP on an unsigned junction also lays the straightest main road")
	await _fresh()
	_world._roads.replace(_sign_layout("X"))
	node = _sign_node()
	_world._roads.apply_sign(node, "main")
	var first_straight := _main_is(node, SIGN_WEST, SIGN_EAST) or _main_is(node, SIGN_NORTH, SIGN_SOUTH)
	_world._roads.apply_sign(node, "main")
	var second_straight := _main_is(node, SIGN_WEST, SIGN_EAST) or _main_is(node, SIGN_NORTH, SIGN_SOUTH)
	_world._roads.apply_sign(node, "main")
	var then_bent := not (_main_is(node, SIGN_WEST, SIGN_EAST) or _main_is(node, SIGN_NORTH, SIGN_SOUTH))
	_check(first_straight and second_straight and then_bent, "X junction: both straight main roads come first, then the bent ones")
	var pairs := {}
	for i in 6:
		var sign = _world._roads.sign_nodes[node]
		pairs[[mini(sign.main[0], sign.main[1]), maxi(sign.main[0], sign.main[1])]] = true
		_world._roads.apply_sign(node, "main")
	_check(pairs.size() == 6 and _world.world_state.road_sign_marks.filter(func(mark): return mark.kind == "main").size() == 2, "X junction: six taps visit all six main roads, always exactly two main arms")
	# A side road gives way to the main road even when that comes from its left.
	# West starts nearer: at 300 a bus hits the straight car's reserved path
	# before its stop line even on the unchanged baseline.
	for frame in [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]:
		for variant in ["cars", "reversed", "bus"]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("T"))
			_world._roads.apply_sign(_sign_node(), "main")
			var west: Node2D
			var south: Node2D
			if variant == "reversed":
				south = _junction_car(1, 150.0, -1)
				west = _junction_car(0, 390.0, 1)
			else:
				west = _junction_car(0, 390.0, 1)
				south = _junction_car(1, 150.0, -1, "bus" if variant == "bus" else "car")
			_world._traffic.adopt_network()
			_check(_aim(west, SIGN_EAST) and _aim(south, SIGN_WEST), "Both vehicles are directed to their intended roads")
			var result := _junction_order([west, south], 8.0, frame)
			_check(result.order == [west, south] and result.safe and result.harshest_brake < 0.15 * frame * 60,
				"Main road (%s, %.3f s step): the side road gives way to the main road from its left, braking smoothly" % [variant, frame])
	# Among side roads the right-hand rule stays: main road west-north, both
	# others minor; the car from the south has the east arm on its right.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("X"))
		_check(_choose_main(_sign_node(), SIGN_WEST, SIGN_NORTH), "A bent main road can be chosen")
		var east: Node2D
		var south: Node2D
		if reverse_order:
			south = _junction_car(1, 400.0, -1)
			east = _junction_car(0, 600.0, -1)
		else:
			east = _junction_car(0, 600.0, -1)
			south = _junction_car(1, 400.0, -1)
		_world._traffic.adopt_network()
		var result := _junction_order([east, south], 8.0)
		_check(result.order == [east, south] and result.safe, "Two side roads: the one with the other on its right gives way (%s)" % ("reversed" if reverse_order else "listed"))
	# Two cars on the main road do not apply the right-hand rule to each other:
	# from the west, the main road's south arm is on the right. Neither turns
	# left here (that rule has its own scenario).
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	_choose_main(_sign_node(), SIGN_WEST, SIGN_SOUTH)
	var main_west := _junction_car(0, 330.0, 1)
	var main_south := _junction_car(1, 400.0, -1)
	_world._traffic.adopt_network()
	_check(_aim(main_west, SIGN_EAST) and _aim(main_south, SIGN_EAST), "Bent main road: the cars can be sent straight on and right")
	var never_yielded := true
	for i in 90:
		_world._traffic.step(1.0 / 60)
		never_yielded = never_yielded and main_west.priority_since < 0.0 and main_south.priority_since < 0.0
	var crossed := _junction_order([main_west, main_south].filter(func(car): return car.turn.is_empty() and car.edge >= 0), 8.0)
	_check(never_yielded and crossed.safe, "On a bent main road neither car gives way to the other from the right")
	# STOP: a side car stops fully at the line for about a second even with no
	# traffic, braking smoothly, at fine and slow steps.
	for frame in [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("T"))
		_world._roads.apply_sign(_sign_node(), "stop")
		var alone := _junction_car(1, 250.0, -1)
		_world._traffic.adopt_network()
		var stood := -1.0
		var went := -1.0
		var harshest := 0.0
		var previous := 0.0
		var line: float = _world._roads.network.edges[alone.edge].length - _world._traffic._trim(alone.edge, _sign_node())
		for i in roundi(8.0 / frame):
			var before: Vector2 = alone.position
			_sign_step(frame)
			var moved: float = before.distance_to(alone.position)
			if alone.turn.is_empty(): harshest = maxf(harshest, previous - moved)
			previous = moved
			if stood < 0.0 and moved < 0.001 and alone.progress >= line - 0.6: stood = i * frame
			if went < 0.0 and not alone.turn.is_empty(): went = i * frame
			if went >= 0.0: break
		_check(stood > 0.0 and went - stood >= 0.95 - frame and went - stood <= 1.3 + frame and harshest < 0.15 * frame * 60,
			"STOP with no traffic: the car stands at the line about a second before it turns (%.3f s step: stood %.2f, went %.2f, brake %.2f)" % [frame, stood, went, harshest])
	# A steady stream on the main road: the side car waits, then takes its turn
	# after SIGN_GIVE_UP while main cars are still coming; nothing freezes. The
	# time does not depend on the order of cars or on the step.
	var starts: Array = []
	var all_safe := true
	var stream_left := true
	for setup in [[1.0 / 60, false], [1.0 / 60, true], [_world._traffic.SLOW_FRAME_STEP, false]]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(-1100, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])])
		_world._roads.apply_sign(_sign_node(), "main")
		var side := _junction_car(1, 150.0, -1)
		var stream: Array = []
		for i in 22: stream.append(_junction_car(0, 1700.0 - 52.0 * i, 1, "car", 5 + i * 7))
		if setup[1]: _world._cars.reverse()
		_world._traffic.adopt_network()
		for car in stream: _aim(car, SIGN_EAST)
		var started := -1.0
		var waiting_from := -1.0
		var frame: float = setup[0]
		for i in roundi(16.0 / frame):
			_sign_step(frame)
			for car in _world._cars: all_safe = all_safe and _world._traffic.clear_pose(car, car.position, car.rotation)
			if waiting_from < 0.0 and side.priority_since >= 0.0: waiting_from = side.priority_since
			if not side.turn.is_empty():
				started = _world._traffic._sim_time - waiting_from
				stream_left = stream_left and stream.any(func(car): return car.road == 0 and car.direction == 1 and car.turn.is_empty() and car.position.x < 560)
				break
		starts.append(started)
	_check(starts.all(func(t): return t >= _world._traffic.SIGN_GIVE_UP - 0.05 and t <= _world._traffic.SIGN_GIVE_UP + 3.0) and stream_left,
		"Steady main stream: the side car goes after waiting about %.0f s while main cars keep coming (%s)" % [_world._traffic.SIGN_GIVE_UP, str(starts)])
	_check(all_safe and absf(starts[0] - starts[1]) <= 0.1 and absf(starts[0] - starts[2]) <= 0.25, "The side car's turn does not depend on the order of cars or the step, and spacing stays safe (%s)" % str(starts))


## The junction node at the end of the car's lane.


## The junction node at the end of the car's lane.
func _node_ahead(car: Node2D) -> int:
	var edge: Dictionary = _world._roads.network.edges[car.edge]
	return edge.to if car.direction > 0 else edge.from


## Gives a car (bound to its road) a route draw that leaves the junction ahead by
## the road pointing along `toward` (a map direction, not a turn side).


## Gives a car (bound to its road) a route draw that leaves the junction ahead by
## the road pointing along `toward` (a map direction, not a turn side).
func _aim(car: Node2D, toward: Vector2) -> bool:
	var node := _node_ahead(car)
	var axes: PackedVector2Array = Main.Roads.Signs.arms(_world._roads.network, node)
	for seed in range(1, 500):
		car.choice = seed
		var exit: int = _world._traffic._exit_arm(car, node)
		if exit >= 0 and axes[exit].dot(toward) > 0.9: return true
	return false


## Cars as [road, offset, direction, exit direction, expected turn side], listed in
## this order or reversed. Also checks that the traffic names each turn as expected.


## Cars as [road, offset, direction, exit direction, expected turn side], listed in
## this order or reversed. Also checks that the traffic names each turn as expected.
func _left_turn_cars(records: Array, reversed: bool) -> Array:
	var cars: Array = []
	for record in records: cars.append(_junction_car(record[0], record[1], record[2]))
	_world._traffic.adopt_network()
	var aimed := true
	var named := true
	for i in records.size():
		aimed = _aim(cars[i], records[i][3]) and aimed
		var node := _node_ahead(cars[i])
		named = named and _world._traffic._turn_side(cars[i], node, _world._traffic._arms(node)) == records[i][4]
	_check(aimed and named, "Left turns: every car can be sent its way and the turn is named left, straight or right correctly")
	if reversed: _world._cars.reverse()
	return cars


## Moves a car to the stop line of the junction ahead.


## Moves a car to the stop line of the junction ahead.
func _to_line(car: Node2D) -> void:
	var node := _node_ahead(car)
	var trim: float = _world._traffic._trim(car.edge, node)
	car.progress = _world._roads.network.edges[car.edge].length - trim
	car.pose()
	car.plan = _world._traffic._plan(car, node, trim)


## The traffic pose of `car` for the 3D view.


## The traffic pose of `car` for the 3D view.
func _vehicle_pose(car: Node2D):
	return _world.world_state.read_vehicles().filter(func(item): return item.id == car.get_instance_id())[0]


func _test_maneuver_samples(car: Node2D, plan: Dictionary, stride: float) -> bool:
	var curve = car.curve_from(plan.points)
	var length: float = curve.get_baked_length()
	var steps := maxi(1, ceili(length / stride))
	var previous: Vector2 = car.position
	var previous_angle: float = car.rotation
	for i in steps + 1:
		var pose: Transform2D = curve.sample_baked_with_rotation(length * i / steps)
		if i == 0 and pose.origin.distance_squared_to(previous) < 0.000001 and absf(angle_difference(pose.get_rotation(), previous_angle)) < 0.0001: continue
		if not _world._traffic._clear_cars(car, pose.origin, pose.get_rotation(), _world._traffic.TURN_GAP + 1, car.position, car.rotation, false, false, true, previous, previous_angle): return false
		previous = pose.origin
		previous_angle = pose.get_rotation()
	return true


func _junction_queue_regressions() -> void:
	# A tight reversal immediately after the start has safe coarse endpoints,
	# but its first interval swings the car into a stationary obstacle.
	await _fresh()
	_world._traffic.set_process(false)
	var sharp_car := _junction_car(0, 0, 1)
	var sharp_obstacle := _junction_car(0, 0, 1)
	var sharp_plan := {"points": PackedVector2Array([Vector2(908.3034, 289.0615), Vector2(907.7418, 289.9931), Vector2(890.0391, 276.3604), Vector2(906.2302, 278.3828), Vector2(922.4213, 280.4055), Vector2(955, 285), Vector2(985, 289)])}
	var sharp_curve: Curve2D = sharp_car.curve_from(sharp_plan.points)
	var sharp_start := sharp_curve.sample_baked_with_rotation(0.0)
	sharp_car.position = sharp_start.origin
	sharp_car.rotation = sharp_start.get_rotation()
	sharp_obstacle.position = Vector2(930, 310)
	sharp_obstacle.rotation = 0.0
	_check(_test_maneuver_samples(sharp_car, sharp_plan, 4.0) and not _test_maneuver_samples(sharp_car, sharp_plan, 0.25), "Sharp entry fixture hides a collision between coarse samples")
	_check(not _world._traffic._maneuver_clear(sharp_car, sharp_plan), "Sharp entry rejects an obstruction between its first two samples")

	# The same hook in the other direction must reserve its sharply turning end.
	sharp_car.turn = {"distance": 0.0}
	sharp_car.turn_curve = sharp_car.curve_from(PackedVector2Array([Vector2(906.2302, 278.3828), Vector2(890.0391, 276.3604), Vector2(907.7418, 289.9931), Vector2(908.3034, 289.0615)]))
	sharp_car.position = sharp_car.turn_curve.sample_baked(0.0)
	var sharp_length: float = sharp_car.turn_curve.get_baked_length()
	var sharp_steps := ceili(sharp_length / 2.0)
	var coarse_gap := INF
	for i in sharp_steps + 1:
		var sample: Transform2D = sharp_car.turn_curve.sample_baked_with_rotation(sharp_length * i / sharp_steps)
		coarse_gap = minf(coarse_gap, _world._traffic._capsule_gap(Vector2(880, 256), 0.0, sample.origin, sample.get_rotation()) - 1.0)
	_check(coarse_gap >= _world._traffic.TURN_GAP and _world._traffic._remaining_gap(Vector2(880, 256), 0.0, sharp_car) < _world._traffic.TURN_GAP, "Sharp end reserves clearance missed between two-unit samples")

	# The approach bends back before the junction, as in the reported world.
	# Exercise both update orders with the opposing car close to its stop line.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([
			PackedVector2Array([Vector2(1013.603, 378.148), Vector2(1017.605, 388.415), Vector2(1022.404, 399.694), Vector2(1027.581, 411.458), Vector2(1032.717, 423.172), Vector2(1037.394, 434.303), Vector2(1041.193, 444.318), Vector2(1043.696, 452.684), Vector2(1044.485, 458.868), Vector2(1043.140, 462.338), Vector2(1039.243, 462.560), Vector2(1032.376, 459.001), Vector2(1022.561, 452.080), Vector2(1016.857, 448.538), Vector2(1012.5, 445.9), Vector2(1002.1, 440.9), Vector2(950, 435)]),
			PackedVector2Array([Vector2(1016.857, 448.538), Vector2(1016.6, 457.9), Vector2(1016.1, 466.1), Vector2(1015.6, 473.5), Vector2(1015.0, 480.2), Vector2(1014.4, 486.5), Vector2(1013.9, 492.6), Vector2(1013.6, 505.6), Vector2(1015.6, 530.3), Vector2(1030, 650)])])
		var entering := _junction_car(0, 60.0, 1)
		var opposing := _junction_car(1, 40.0, -1)
		_world._traffic.adopt_network()
		_to_line(entering)
		_to_line(opposing)
		while opposing.progress > 0 and _world._traffic._car_gap(entering.position, entering.rotation, opposing, entering) < 21.0:
			opposing.progress -= 0.1
			opposing.pose()
		entering.plan = {}
		opposing.plan = {}
		var aimed_entry := _aim(entering, Vector2.DOWN)
		var aimed_opposing := _aim(opposing, Vector2.RIGHT)
		var aimed := aimed_entry and aimed_opposing
		entering.plan = {}
		opposing.plan = {}
		if reverse_order: _world._cars.reverse()
		var traveled := [0.0, 0.0]
		var turns_checked := [false, false]
		var curves_clear := true
		var handles_valid := true
		var worst_turn := 0.0
		var minimum: float = _world._traffic._car_gap(entering.position, entering.rotation, opposing, entering)
		for frame in 1800:
			var before := [entering.position, opposing.position]
			_world._traffic.step(1.0 / 60.0)
			for i in 2:
				var current = [entering, opposing][i]
				if turns_checked[i] or current.turn.is_empty(): continue
				turns_checked[i] = true
				var points: PackedVector2Array = current.turn.points
				handles_valid = handles_valid and points[0].distance_to(points[1]) >= 1.999 and points[3].distance_to(points[2]) >= 1.999
				curves_clear = curves_clear and _test_maneuver_samples(current, current.turn, 0.25)
				var curve: Curve2D = current.turn_curve
				var curve_length: float = curve.get_baked_length()
				var sample_count := maxi(1, ceili(curve_length / 0.5))
				var prev_angle: float = curve.sample_baked_with_rotation(0.0).get_rotation()
				for k in range(1, sample_count + 1):
					var angle: float = curve.sample_baked_with_rotation(curve_length * k / sample_count).get_rotation()
					worst_turn = maxf(worst_turn, absf(angle_difference(prev_angle, angle)) * sample_count / curve_length)
					prev_angle = angle
			traveled[0] += before[0].distance_to(entering.position)
			traveled[1] += before[1].distance_to(opposing.position)
			minimum = minf(minimum, _world._traffic._car_gap(entering.position, entering.rotation, opposing, entering))
			if traveled[0] > 100 and traveled[1] > 100: break
		_check(aimed and minimum >= _world._traffic.TURN_GAP - 0.01 and traveled[0] > 100 and traveled[1] > 100 and turns_checked[0] and turns_checked[1] and handles_valid and curves_clear, "Bent approach clears safely in both car orders (gap %.2f, distance %s, turn %.3f rad/unit)" % [minimum, str(traveled), worst_turn])

	# A moving follower behind the car cannot prevent its safe departure.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	var leading := _junction_car(0, 400.0, 1)
	var following := _junction_car(0, 360.0, 1)
	_world._traffic.adopt_network()
	following.progress = leading.progress - 40.0
	following.pose()
	var gap: float = _world._traffic._car_gap(leading.position, leading.rotation, following, leading)
	following.progress += gap - 19.1
	following.pose()
	following.speed = 1.0
	gap = _world._traffic._car_gap(leading.position, leading.rotation, following, leading)
	_check(gap >= 19.0 and gap < 19.25 and _world._traffic._clears_along_lane(leading, following, 21.0), "Moving follower behind allows a safe separation at gap %.3f" % gap)

	# A moving vehicle ahead remains a blocker, even on the same lane.
	following.progress = leading.progress + 40.0
	following.pose()
	_check(not _world._traffic._clears_along_lane(leading, following, 21.0), "A moving vehicle ahead cannot be treated as a separating follower")

	# A follower must reserve the turning car's remaining path before closing in.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	leading = _junction_car(0, 400.0, 1)
	following = _junction_car(0, 360.0, 1)
	_world._traffic.adopt_network()
	var start: Vector2 = leading.position
	leading.turn = {"distance": 0.0}
	leading.turn_curve = leading.curve_from(PackedVector2Array([start, start + Vector2(10, 0), start + Vector2(20, 0), start + Vector2(30, 0)]))
	gap = _world._traffic._car_gap(following.position, following.rotation, leading, following)
	following.position.x += gap - 21.5
	var before: Vector2 = following.position
	var closer := before + Vector2(1.0, 0.0)
	var farther := before - Vector2(1.0, 0.0)
	var list_rejects: bool = not _world._traffic.clear_pose(following, closer, following.rotation, before, following.rotation)
	var list_separates: bool = _world._traffic.clear_pose(following, farther, following.rotation, before, following.rotation)
	_world._traffic._build_spacing_grid()
	var grid_rejects: bool = not _world._traffic.clear_pose(following, closer, following.rotation, before, following.rotation)
	var grid_separates: bool = _world._traffic.clear_pose(following, farther, following.rotation, before, following.rotation)
	_world._traffic._clear_spacing_grid()
	_check(list_rejects and grid_rejects and list_separates and grid_separates, "Following a turning car reserves its path while allowing separation (list and grid)")

	# The turning junction holder is a speed-only leader for its follower;
	# it stays out of the incoming-lane index and keeps the reservation.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	leading = _junction_car(0, 410.0, 1)
	following = _junction_car(0, 370.0, 1)
	_world._traffic.adopt_network()
	var follow_node := _node_ahead(following)
	start = leading.position
	leading.turn = {"distance": 0.0}
	leading.turn_curve = leading.curve_from(PackedVector2Array([start, start + Vector2(10, 0), start + Vector2(20, 0), start + Vector2(30, 0)]))
	leading.speed = 0.0
	_world._traffic._owners[follow_node] = leading
	following.speed = 50.0
	var empty_lane: bool = _world._traffic._leader(following).is_empty()
	_world._traffic._advance(following, 1.0 / 60)
	_check(empty_lane and following.speed < 50.0 and _world._traffic._owners.get(follow_node) == leading, "A following car brakes for its turning owner without claiming priority")

	# Dead-end turnarounds retain enough room for a bus to turn.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	var turning := _junction_car(0, 850.0, 1)
	_world._traffic.adopt_network()
	var end_node := _node_ahead(turning)
	var plan: Dictionary = _world._traffic._plan(turning, end_node, _world._traffic._trim(turning.edge, end_node))
	var chord: float = plan.points[0].distance_to(plan.points[3])
	var handle: float = plan.points[0].distance_to(plan.points[1])
	_check(chord < 33.0 and absf(handle - 18.0) < 0.01, "Short dead-end turn retains the original handle (chord %.2f, handle %.2f)" % [chord, handle])

	# Find a narrow obstruction between four-unit samples on a short bend.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	var turning_car := _junction_car(0, 300.0, 1)
	var obstacle := _junction_car(0, 500.0, 1)
	_world._traffic.adopt_network()
	obstacle.stopped = true
	var origin: Vector2 = turning_car.position
	var short_plan := {"points": PackedVector2Array([origin, origin + Vector2(8, 0), origin + Vector2(12, 12), origin + Vector2(20, 12)])}
	var found_narrow := false
	for x in range(-40, 71):
		if found_narrow: break
		for y in range(-40, 71):
			obstacle.position = origin + Vector2(x, y)
			obstacle.rotation = 0.0
			if _test_maneuver_samples(turning_car, short_plan, 4.0) and not _test_maneuver_samples(turning_car, short_plan, 2.0):
				found_narrow = true
				break
	_check(found_narrow, "Short bend fixture contains an obstruction missed by coarse samples")
	if found_narrow: _check(not _world._traffic._maneuver_clear(turning_car, short_plan), "Turn planner rejects a narrow obstruction between coarse samples")

	# A reservation holder stopped just short of the line must plan from its
	# actual pose, even inside the normal half-unit stopping tolerance.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var near_line := _junction_car(0, 410.0, 1)
	_world._traffic.adopt_network()
	var near_node := _node_ahead(near_line)
	_to_line(near_line)
	near_line.progress -= 0.43
	near_line.pose()
	near_line.waiting = true
	near_line.wait_seconds = 1.0
	near_line.plan = {}
	_world._traffic._owners[near_node] = near_line
	_world._traffic._free_exit(near_line)
	var near_ready: Dictionary = near_line.plan.duplicate(true)
	_check(near_line.plan.has("start_progress") and absf(near_line.plan.get("start_progress", -100.0) - near_line.progress) < 0.001 and near_line.plan.points[0].distance_to(near_line.position) < 0.01, "A waiting holder 0.43 before the line plans a continuous escape from its current pose")
	var near_zebra_offset: float = near_line.offset + near_line.direction * (near_line.body_half_length() + 2.3)
	_world._traffic._pedestrian_by_road[near_line.road] = [{"offset": near_zebra_offset, "half": 0.0, "road": near_line.road, "closed": false}]
	near_line.plan = {}
	_world._traffic._free_exit(near_line)
	_check(near_line.plan.is_empty(), "A pedestrian blocks recovery 0.43 before the line")
	_world._traffic._pedestrian_by_road.clear()
	near_line.plan = near_ready
	var near_start: Vector2 = near_line.position
	_world._traffic._advance(near_line, 1.0 / 60.0)
	var near_started: bool = not near_line.turn.is_empty() and near_line.position.distance_to(near_start) < 0.1
	var near_continuous := true
	for i in 600:
		var previous: Vector2 = near_line.position
		_world._traffic.step(1.0 / 60.0)
		near_continuous = near_continuous and near_line.position.distance_to(previous) < 3.0
		if near_line.turn.is_empty(): break
	_check(near_started and near_continuous and near_line.turn.is_empty() and near_line.position.distance_to(near_start) > 5.0, "A near-line recovery starts after one second and completes continuously")

	# Town seed 202612143 proportions: a bus owns the junction, a car waits
	# across the corner on the short west arm. The junction trim keeps the
	# waiting car's nose out of the bus lane, so the owner reaches its line
	# and turns normally, then the waiting car escapes too.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(584, 602), Vector2(1096, 602)]), PackedVector2Array([Vector2(621, 602), Vector2(621, 693)])])
	var far_owner := _junction_car(1, 46.0, -1, "bus")
	var corner_car := _junction_car(0, 25.0, 1)
	_world._traffic.adopt_network()
	_aim(far_owner, Vector2.RIGHT)
	_to_line(far_owner)
	_to_line(corner_car)
	far_owner.waiting = true
	far_owner.wait_seconds = 0.5
	corner_car.waiting = true
	corner_car.wait_seconds = 0.5
	_world._traffic._owners[_node_ahead(far_owner)] = far_owner
	var line_progress: float = far_owner.progress
	var far_start: Vector2 = far_owner.position
	var corner_start: Vector2 = corner_car.position
	var far_started := false
	var far_safe := true
	var previous_far: Vector2 = far_owner.position
	var started_progress := INF
	for i in 900:
		previous_far = far_owner.position
		_world._traffic.step(1.0 / 60.0)
		far_safe = far_safe and far_owner.position.distance_to(previous_far) < 3.0
		if not far_started and not far_owner.turn.is_empty():
			far_started = true
			started_progress = far_owner.progress
		if far_started and far_owner.turn.is_empty() and corner_car.position.distance_to(corner_start) > 5.0: break
	_check(far_started and absf(started_progress - line_progress) < 0.01, "The junction owner turns from its line in the Town seed 202612143 geometry")
	_check(far_safe and far_owner.turn.is_empty() and far_owner.position.distance_to(far_start) > 5.0 and corner_car.position.distance_to(corner_start) > 5.0, "Both cars escape the corner junction continuously")

	# A pedestrian reaching the zebra after the recovery plan was made blocks
	# starting it: the whole remaining approach to the line is rechecked.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(584, 602), Vector2(1096, 602)]), PackedVector2Array([Vector2(621, 602), Vector2(621, 693)])])
	var zebra_bus := _junction_car(1, 46.0, -1, "bus")
	var zebra_corner := _junction_car(0, 25.0, 1)
	_world._traffic.adopt_network()
	_aim(zebra_bus, Vector2.RIGHT)
	_to_line(zebra_bus)
	_to_line(zebra_corner)
	zebra_bus.progress -= 3.0
	zebra_bus.pose()
	zebra_bus.waiting = true
	zebra_bus.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	zebra_bus.plan = {}
	zebra_corner.waiting = true
	zebra_corner.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	_world._traffic._owners[_node_ahead(zebra_bus)] = zebra_bus
	_world._traffic._free_exit(zebra_bus)
	var zebra_adopted: bool = zebra_bus.plan.has("start_progress")
	var zebra_bus_offset: float = zebra_bus.offset + zebra_bus.direction * (2.0 + zebra_bus.body_half_length() + 2.0)
	_world._traffic._pedestrian_by_road[zebra_bus.road] = [{"offset": zebra_bus_offset, "half": 0.0, "road": zebra_bus.road, "closed": false}]
	_world._traffic._advance(zebra_bus, 1.0 / 60.0)
	_check(zebra_adopted and zebra_bus.turn.is_empty(), "A pedestrian on the zebra ahead blocks starting the recovery turn before the line")
	_world._traffic._pedestrian_by_road.clear()

	# A bus stop ahead on the remaining approach blocks starting the recovery
	# turn: the bus must serve the stop first.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(584, 602), Vector2(1096, 602)]), PackedVector2Array([Vector2(621, 602), Vector2(621, 693)])])
	var stop_bus := _junction_car(1, 46.0, -1, "bus")
	var stop_corner := _junction_car(0, 25.0, 1)
	_world._traffic.adopt_network()
	_aim(stop_bus, Vector2.RIGHT)
	_to_line(stop_bus)
	_to_line(stop_corner)
	stop_bus.progress -= 10.0
	stop_bus.pose()
	stop_bus.waiting = true
	stop_bus.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	stop_bus.plan = {}
	stop_corner.waiting = true
	stop_corner.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	_world._traffic._owners[_node_ahead(stop_bus)] = stop_bus
	var stop_node := Main.BusStop.new()
	stop_node.world = _world
	stop_node.road = stop_bus.road
	stop_node.direction = stop_bus.direction
	stop_node.dock_offset = stop_bus.offset + stop_bus.direction * 5.0
	_world.add_child(stop_node)
	_world._features.append(stop_node)
	_world._traffic._stops = [stop_node]
	_world._traffic._free_exit(stop_bus)
	var stop_adopted: bool = stop_bus.plan.has("start_progress")
	_world._traffic._advance(stop_bus, 1.0 / 60.0)
	_check(stop_adopted and stop_bus.turn.is_empty(), "A bus stop ahead on the approach blocks starting the recovery turn")

	# Recovery from before the line is bounded: 30 px before the line the
	# junction owner cannot plan its way out.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(584, 602), Vector2(1096, 602)]), PackedVector2Array([Vector2(621, 602), Vector2(621, 693)])])
	var road_bus := _junction_car(1, 46.0, -1, "bus")
	var road_corner := _junction_car(0, 25.0, 1)
	_world._traffic.adopt_network()
	_aim(road_bus, Vector2.RIGHT)
	_to_line(road_bus)
	_to_line(road_corner)
	road_bus.progress -= 20.0
	road_bus.pose()
	road_bus.waiting = true
	road_bus.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	road_bus.plan = {}
	road_corner.waiting = true
	road_corner.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	_world._traffic._owners[_node_ahead(road_bus)] = road_bus
	var adopted_progress: float = road_bus.progress
	road_bus.progress -= 10.0
	road_bus.pose()
	road_bus.plan = {}
	_world._traffic._free_exit(road_bus)
	var beyond_reach: bool = road_bus.plan.is_empty()
	road_bus.progress = adopted_progress
	road_bus.pose()
	_check(beyond_reach, "Recovery is refused more than 16 px before the line")

	# Town seed 202612143 with the larger junction trim: the westbound car owns
	# the junction, its only roomy exit (south) is blocked by the cars in the
	# south arm, and the short west stub is not a roomy exit. The waiting car
	# clears the junction into the stub; a bus in the same spot never does.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(584, 602), Vector2(1096, 602)]), PackedVector2Array([Vector2(621, 602), Vector2(621, 693)])])
	var stub_car := _junction_car(0, 77.0, -1)
	var stub_bus := _junction_car(1, 46.0, -1, "bus")
	var stub_blue := _junction_car(1, 64.8, 1)
	_world._traffic.adopt_network()
	_aim(stub_bus, Vector2.RIGHT)
	_to_line(stub_car)
	_to_line(stub_bus)
	_to_line(stub_blue)
	stub_car.waiting = true
	stub_car.wait_seconds = _world._traffic.PRIORITY_GIVE_UP + 0.5
	stub_bus.waiting = true
	stub_bus.wait_seconds = _world._traffic.PRIORITY_GIVE_UP + 0.5
	stub_blue.waiting = true
	stub_blue.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	_world._traffic._owners[_node_ahead(stub_car)] = stub_car
	var stub_bus_plan: Dictionary = stub_bus.plan.duplicate(true)
	# Driving up to the line worked out the speed of the planned turn; the plan stays comparable.
	var stub_car_plan: Dictionary = stub_car.plan.duplicate(true)
	for vehicle in [stub_car, stub_bus]: _world._traffic._plan_speed(vehicle)
	_check(stub_car.plan_pace < INF and stub_car.plan == stub_car_plan and stub_bus.plan == stub_bus_plan, "Working out the speed of a turn leaves its plan as it was")
	_world._traffic._free_exit(stub_car)
	_check(int(stub_car.plan.get("exit", -1)) == 1 and int(stub_car.plan.get("direction", 0)) == -1, "A long-waiting car blocked by vehicles clears the junction into the short stub no roomy exit serves")
	_world._traffic._free_exit(stub_bus)
	_check(stub_bus.plan == stub_bus_plan, "A bus never takes the short stub as its rescue exit")
	var stub_entered := false
	var stub_exited := false
	for i in 1800:
		_world._traffic.step(1.0 / 60.0)
		if stub_car.position.x < 610.0: stub_entered = true
		if stub_entered and stub_car.position.x > 640.0:
			stub_exited = true
			break
	_check(stub_entered and stub_exited, "The car turns round in the stub and drives back out")

	# The same long wait with the bus's only roomy exit blocked by a vehicle in
	# its merge lane: the bus still never takes the stub exit.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(584, 602), Vector2(1096, 602)]), PackedVector2Array([Vector2(621, 602), Vector2(621, 693)])])
	var blocked_bus := _junction_car(1, 46.0, -1, "bus")
	var merge_blocker := _junction_car(0, 96.0, 1)
	_world._traffic.adopt_network()
	_aim(blocked_bus, Vector2.RIGHT)
	_to_line(blocked_bus)
	blocked_bus.waiting = true
	blocked_bus.wait_seconds = _world._traffic.PRIORITY_GIVE_UP + 0.5
	merge_blocker.waiting = true
	merge_blocker.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	_world._traffic._owners[_node_ahead(blocked_bus)] = blocked_bus
	var blocked_bus_plan: Dictionary = blocked_bus.plan.duplicate(true)
	_world._traffic._free_exit(blocked_bus)
	_check(blocked_bus.plan == blocked_bus_plan, "A bus whose roomy exit is blocked by a vehicle still never takes the stub exit")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	near_line = _junction_car(0, 410.0, 1)
	var near_side := _junction_car(1, 250.0, -1)
	_world._traffic.adopt_network()
	near_node = _node_ahead(near_line)
	_to_line(near_side)
	near_side.progress -= 0.43
	near_side.pose()
	near_side.waiting = true
	near_side.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	near_side.stop_done = false
	near_side.plan = {}
	near_line.waiting = true
	near_line.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	near_line.plan = {"points": PackedVector2Array([Vector2(50, 50), Vector2(60, 50), Vector2(70, 50), Vector2(80, 50)])}
	_world._traffic._owners[near_node] = near_line
	_world._roads.sign_nodes[near_node] = {"keys": {}, "main": [], "stop": true}
	var near_blocks: bool = _world._traffic._blocks_plan(near_line, near_side)
	_world._traffic._free_exit(near_side)
	_check(_node_ahead(near_side) == near_node and not near_blocks and near_side.plan.is_empty() and _world._traffic._owners.get(near_node) == near_line, "A nonblocking side car 0.43 before the line cannot bypass STOP")

	# A waiting leader just before the line may request a continuous recovery.
	var recovery := await _stalled_reservation()
	var inside: Node2D = recovery.inside
	var holder: Node2D = recovery.owner
	var network = _world._roads.network
	var length: float = network.edges[inside.edge].length
	var stop: float = length - _world._traffic._trim(inside.edge, recovery.node)
	inside.progress = maxf(0.0, stop - 3.0)
	inside.pose()
	inside.waiting = true
	inside.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	holder.waiting = true
	holder.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	inside.plan = {}
	_world._traffic._free_exit(inside)
	_check(not inside.plan.is_empty() and inside.plan.points[0].distance_to(inside.position) < 0.01, "Recovery plans from the current position before the stop line")

	# A planned early escape actually starts continuously and completes.
	_world._cars.erase(holder)
	holder.road = -1
	var planned_at: Vector2 = inside.position
	_world._traffic._advance(inside, 1.0 / 60)
	var started: bool = not inside.turn.is_empty()
	var no_saved_marker: bool = started and not inside.turn.has("start_progress")
	var continuous: bool = inside.position.distance_to(planned_at) < 0.1
	var initial_road: int = inside.road
	var safe := true
	for i in 600:
		safe = _advance_cars(1.0 / 60) and safe
		if inside.turn.is_empty() and inside.road != initial_road: break
	_check(started and no_saved_marker and continuous and safe and inside.turn.is_empty() and inside.road != initial_road, "Early recovery starts without teleport or stored marker and completes safely")

	# Refused early plans are dropped so the car can approach its normal line.
	recovery = await _stalled_reservation()
	inside = recovery.inside
	holder = recovery.owner
	network = _world._roads.network
	length = network.edges[inside.edge].length
	stop = length - _world._traffic._trim(inside.edge, recovery.node)
	inside.progress = maxf(0.0, stop - 3.0)
	inside.pose()
	inside.waiting = true
	inside.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	holder.waiting = true
	holder.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	inside.plan = {}
	_world._traffic._free_exit(inside)
	var made_early: bool = inside.plan.has("start_progress")
	if made_early:
		holder.position = inside.plan.points[3]
		_world._traffic._advance(inside, 1.0 / 60)
	var discarded: bool = inside.plan.is_empty()
	_world._cars.erase(holder)
	holder.road = -1
	var reached_turn := false
	for i in 360:
		_world._traffic.step(1.0 / 60)
		if not inside.turn.is_empty():
			reached_turn = true
			break
	_check(made_early and discarded and reached_turn, "A refused early plan is cleared, then the car reaches its line and turns")

	# Pedestrian occupancy blocks both creating and starting an early escape.
	recovery = await _stalled_reservation()
	inside = recovery.inside
	holder = recovery.owner
	network = _world._roads.network
	length = network.edges[inside.edge].length
	stop = length - _world._traffic._trim(inside.edge, recovery.node)
	inside.progress = maxf(0.0, stop - 3.0)
	inside.pose()
	inside.waiting = true
	inside.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	holder.waiting = true
	holder.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	inside.plan = {}
	_world._traffic._free_exit(inside)
	var ready_plan: Dictionary = inside.plan.duplicate(true)
	_world._cars.erase(holder)
	holder.road = -1
	var zebra_offset: float = inside.offset + inside.direction * (inside.body_half_length() + 2.0)
	_world._traffic._pedestrian_by_road[inside.road] = [{"offset": zebra_offset, "half": 0.0, "road": inside.road, "closed": false}]
	inside.plan = {}
	_world._traffic._free_exit(inside)
	var did_not_plan: bool = inside.plan.is_empty()
	inside.plan = ready_plan
	_world._traffic._advance(inside, 1.0 / 60)
	_check(not ready_plan.is_empty() and did_not_plan and inside.turn.is_empty(), "A waiting pedestrian blocks early recovery planning and starting")
	_world._traffic._pedestrian_by_road.clear()

	# A side road cannot take over early before completing its STOP, even if it
	# physically obstructs the holder's planned path.
	recovery = await _stalled_reservation()
	inside = recovery.inside
	holder = recovery.owner
	network = _world._roads.network
	length = network.edges[inside.edge].length
	stop = length - _world._traffic._trim(inside.edge, recovery.node)
	inside.progress = maxf(0.0, stop - 3.0)
	inside.pose()
	inside.waiting = true
	inside.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	inside.stop_done = false
	inside.plan = {}
	holder.waiting = true
	holder.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	var spot: Vector2 = inside.position
	holder.plan = {"points": PackedVector2Array([spot + Vector2(-30, 0), spot + Vector2(-10, 0), spot + Vector2(10, 0), spot + Vector2(30, 0)])}
	_world._roads.sign_nodes[recovery.node] = {"keys": {}, "main": [], "stop": true}
	var blocks_holder: bool = _world._traffic._blocks_plan(holder, inside)
	_world._traffic._free_exit(inside)
	_check(blocks_holder and _world._traffic._owners.get(recovery.node) == holder and inside.plan.is_empty(), "Early recovery cannot bypass STOP even while blocking the owner")

	# A stopped leader masks the queued car behind it when judging priority.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("T"))
		var node := _sign_node()
		_world._roads.apply_sign(node, "main")
		var front := _junction_car(0, 410.0, 1)
		var rear := _junction_car(0, 360.0, 1)
		var side := _junction_car(1, 250.0, -1)
		if reverse_order: _world._cars.reverse()
		_world._traffic.adopt_network()
		front.stopped = true
		_check(_world._traffic._right_of_way(side, node) == 0, "Stopped main-road leader masks the queued follower (%s)" % reverse_order)
		front.stopped = false
		front.wait_seconds = _world._traffic.PRIORITY_PATIENCE + 1.0
		front.junction_held = false
		_check(_world._traffic._right_of_way(side, node) == 0, "Stalled main-road leader masks the queued follower (%s)" % reverse_order)

	# The rear vehicle may neither acquire nor retain an approach reservation.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var node := _sign_node()
	var front := _junction_car(0, 410.0, 1)
	var rear := _junction_car(0, 390.0, 1)
	_world._traffic.adopt_network()
	front.stopped = true
	_world._traffic.step(1.0 / 60)
	_check(_world._traffic._owners.get(node) != rear, "A follower does not acquire the junction behind a stopped leader")
	_world._traffic._owners[node] = rear
	_world._traffic.step(1.0 / 60)
	_check(_world._traffic._owners.get(node) != rear, "A follower releases an existing junction reservation")

	# A right turn from main and a right turn from minor do not cross.
	for layout in ["T", "X"]:
		for reverse_order in [false, true]:
			for frame in [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]:
				await _fresh()
				_world._traffic.set_process(false)
				_world._roads.replace(_sign_layout(layout))
				node = _sign_node()
				_choose_main(node, SIGN_WEST, SIGN_EAST)
				var west := _junction_car(0, 400.0, 1)
				var south_offset := 250.0 if layout == "T" else 500.0
				var south := _junction_car(1, south_offset, -1)
				if reverse_order: _world._cars.reverse()
				_world._traffic.adopt_network()
				var aimed := _aim(west, SIGN_SOUTH) and _aim(south, SIGN_EAST)
				_sign_step(frame)
				_check(aimed and _world._traffic._right_of_way(south, node) == 0, "Nonconflicting main and minor right turns (%s, %s, %.3f)" % [layout, reverse_order, frame])
				south.plan = {}
				_aim(south, SIGN_WEST)
				south.plan = {}
				west.plan = {}
				_aim(south, SIGN_EAST)
				_aim(west, SIGN_EAST)
				_check(_world._traffic._right_of_way(south, node) == 1, "Straight main traffic retains priority (%s, %s, %.3f)" % [layout, reverse_order, frame])

	# A main-road vehicle from the east turning toward the minor south arm
	# crosses the south vehicle's route to the west, on both T and X layouts.
	for layout in ["T", "X"]:
		for reverse_order in [false, true]:
			for frame in [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]:
				await _fresh()
				_world._traffic.set_process(false)
				_world._roads.replace(_sign_layout(layout))
				node = _sign_node()
				_choose_main(node, SIGN_WEST, SIGN_EAST)
				var east := _junction_car(0, 500.0, -1)
				var side_offset := 250.0 if layout == "T" else 500.0
				var side := _junction_car(1, side_offset, -1)
				if reverse_order: _world._cars.reverse()
				_world._traffic.adopt_network()
				var aimed := _aim(east, SIGN_SOUTH) and _aim(side, SIGN_WEST)
				_sign_step(frame)
				_check(aimed and _world._traffic._right_of_way(side, node) == 1, "Crossing turn from main retains priority (%s, %s, %.3f)" % [layout, reverse_order, frame])

	# At X, both routes may also merge into the same outgoing arm.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	node = _sign_node()
	_choose_main(node, SIGN_WEST, SIGN_EAST)
	var west := _junction_car(0, 400.0, 1)
	var south := _junction_car(1, 500.0, -1)
	_world._traffic.adopt_network()
	_check(_aim(west, SIGN_NORTH) and _aim(south, SIGN_NORTH) and _world._traffic._right_of_way(south, node) == 1, "Merging routes give priority to the main road")


func _junction_left_turns() -> void:
	await _fresh()
	var traffic = _world._traffic
	# X junction without signs: from the west turning left (north), the car from the
	# east comes straight on or turns right, so it goes first. Opposite arms are
	# not ordered by the right-hand rule.
	var unsigned_ok := true
	var signals_ok := true
	var plan_matches := true
	var pose_lit := false
	for frame in [1.0 / 60, traffic.SLOW_FRAME_STEP]:
		for oncoming_side in [0, 1]:
			for reversed in [false, true]:
				await _fresh()
				traffic = _world._traffic
				_world._traffic.set_process(false)
				_world._roads.replace(_sign_layout("X"))
				var cars := _left_turn_cars([[0, 300.0, 1, SIGN_NORTH, -1], [0, 600.0, -1, SIGN_WEST if oncoming_side == 0 else SIGN_NORTH, oncoming_side]], reversed)
				var left: Node2D = cars[0]
				var oncoming: Node2D = cars[1]
				var node := _sign_node()
				var predicted: int = traffic._exit_arm(left, node)
				# Signals: none before the car has to wait; brake lights and the left
				# blinker (on and off) while it waits; nothing once it drives off. The
				# oncoming car with the way free never blinks.
				var quiet_before: bool = not left.braking() and left.blinker_lit() == 0
				var saw_lit := false
				var saw_dark := false
				var saw_brake := false
				var oncoming_blinked := false
				var after_ok := true
				var order: Array = []
				for i in roundi(8.0 / frame):
					var was: Vector2 = left.position
					_sign_step(frame)
					if not left.plan.is_empty() and left.turn.is_empty(): plan_matches = plan_matches and traffic._exit_arm(left, node) == predicted and (left.plan.points[3] - left.plan.points[2]).normalized().dot(SIGN_NORTH) > 0.9
					oncoming_blinked = oncoming_blinked or oncoming.blinker_lit() != 0
					if left.turn.is_empty() and left.junction_held:
						saw_brake = saw_brake or left.braking()
						if left.blinker_lit() == -1:
							saw_lit = true
							if not pose_lit:
								var pose = _vehicle_pose(left)
								pose_lit = pose.brake and pose.blinker == -1
						elif saw_lit and left.blinker_lit() == 0: saw_dark = true
					for car in cars:
						if car not in order and not car.turn.is_empty(): order.append(car)
					# Driving off: moving on in its turn (not the step that starts it).
					if left in order and left.position.distance_to(was) > 0.1: after_ok = after_ok and not left.braking() and left.blinker_lit() == 0 and left.signal_side == 0
					if order.size() == 2: break
				var pose = _vehicle_pose(left)
				after_ok = after_ok and pose.brake == left.braking() and pose.blinker == 0
				unsigned_ok = unsigned_ok and order == [oncoming, left]
				signals_ok = signals_ok and quiet_before and saw_lit and saw_dark and saw_brake and after_ok and not oncoming_blinked
	_check(unsigned_ok, "No signs: a car turning left gives way to the oncoming car going straight on or right (both orders, fine and slow steps)")
	_check(plan_matches, "The exit predicted for a car without a plan is the turn it then plans")
	_check(signals_ok, "A car waiting to turn left shows brake lights and a blinking left blinker, a car with the way free shows none, and both go out once it drives off")
	_check(pose_lit, "The 3D pose of a waiting left-turning car carries its brake lights and left blinker")
	# Main road: on a T with the main road west-east, from the east turning left
	# into the side road gives way to the car from the west going straight on or
	# turning right. On a bent main road (west-south) the car from the south
	# follows it by turning left and gives way to the one from the west.
	var main_ok := true
	var bent_ok := true
	for frame in [1.0 / 60, traffic.SLOW_FRAME_STEP]:
		for reversed in [false, true]:
			for oncoming_side in [0, 1]:
				await _fresh()
				traffic = _world._traffic
				_world._traffic.set_process(false)
				_world._roads.replace(_sign_layout("T"))
				_world._roads.apply_sign(_sign_node(), "main")
				var cars := _left_turn_cars([[0, 600.0, -1, SIGN_SOUTH, -1], [0, 300.0, 1, SIGN_EAST if oncoming_side == 0 else SIGN_SOUTH, oncoming_side]], reversed)
				var result := _junction_order(cars, 8.0, frame)
				main_ok = main_ok and result.order == [cars[1], cars[0]] and result.safe
			await _fresh()
			traffic = _world._traffic
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			_choose_main(_sign_node(), SIGN_WEST, SIGN_SOUTH)
			var bent := _left_turn_cars([[1, 400.0, -1, SIGN_WEST, -1], [0, 300.0, 1, SIGN_SOUTH, 1]], reversed)
			var result := _junction_order(bent, 8.0, frame)
			bent_ok = bent_ok and result.order == [bent[1], bent[0]] and result.safe
	_check(main_ok, "Main road: a car turning left gives way to the oncoming main car going straight on or right (both orders, fine and slow steps)")
	_check(bent_ok, "Bent main road: the car following it to the left gives way to the one from the other main arm")
	# Two side roads facing each other (main road west-east): turning left gives way
	# to the one opposite going straight on.
	var minor_ok := true
	for reversed in [false, true]:
		await _fresh()
		traffic = _world._traffic
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("X"))
		_choose_main(_sign_node(), SIGN_WEST, SIGN_EAST)
		var cars := _left_turn_cars([[1, 400.0, -1, SIGN_WEST, -1], [1, 100.0, 1, SIGN_SOUTH, 0]], reversed)
		var result := _junction_order(cars, 8.0)
		minor_ok = minor_ok and result.order == [cars[1], cars[0]] and result.safe
	_check(minor_ok, "Two side roads facing each other: the car turning left gives way to the one going straight on")
	# Two oncoming cars both turning left do not wait for each other.
	var both_ok := true
	for frame in [1.0 / 60, traffic.SLOW_FRAME_STEP]:
		for signed in [false, true]:
			for reversed in [false, true]:
				await _fresh()
				traffic = _world._traffic
				_world._traffic.set_process(false)
				_world._roads.replace(_sign_layout("X"))
				if signed: _choose_main(_sign_node(), SIGN_WEST, SIGN_EAST)
				var cars := _left_turn_cars([[0, 300.0, 1, SIGN_NORTH, -1], [0, 600.0, -1, SIGN_SOUTH, -1]], reversed)
				var gave_way := false
				var order: Array = []
				for i in roundi(6.0 / frame):
					_sign_step(frame)
					gave_way = gave_way or cars.any(func(car): return car.priority_since >= 0.0)
					for car in cars:
						if car not in order and not car.turn.is_empty(): order.append(car)
					if order.size() == 2: break
				both_ok = both_ok and order.size() == 2 and not gave_way
	_check(both_ok, "Two oncoming cars both turning left do not give way to each other and both cross (with and without signs)")
	# A circle of waits: from the south straight on (gives way to the east on its
	# right), from the east turning left (gives way to the west coming straight on),
	# from the west straight on (gives way to the south on its right). Patience
	# lets one go and all three cross, in either order of cars and at either step.
	var circle_ok := true
	var circle_prompt := true
	for frame in [1.0 / 60, traffic.SLOW_FRAME_STEP]:
		for reversed in [false, true]:
			await _fresh()
			traffic = _world._traffic
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			var cars := _left_turn_cars([[1, 400.0, -1, SIGN_NORTH, 0], [0, 600.0, -1, SIGN_SOUTH, -1], [0, 300.0, 1, SIGN_EAST, 0]], reversed)
			var circled := false
			for i in roundi(3.0 / frame):
				_sign_step(frame)
				circled = cars.all(func(car): return car.priority_since >= 0.0)
				if circled: break
			var started := _junction_order(cars, 5.0, frame)
			var rest := _junction_order(cars.filter(func(car): return car not in started.order), 10.0, frame)
			circle_prompt = circle_prompt and circled and started.order.size() >= 1
			circle_ok = circle_ok and started.safe and rest.safe and started.order.size() + rest.order.size() == 3
	_check(circle_prompt and circle_ok, "Right-hand and left-turn waits in a circle: all three wait, one goes, all three cross safely")
	# A steady oncoming stream on the main road: the car turning left waits, then
	# goes after the patience while main cars still come, whatever the order of
	# cars or the step.
	var starts: Array = []
	var stream_safe := true
	var stream_left := true
	for setup in [[1.0 / 60, false], [1.0 / 60, true], [traffic.SLOW_FRAME_STEP, false], [traffic.SLOW_FRAME_STEP, true]]:
		await _fresh()
		traffic = _world._traffic
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(-1100, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])])
		_world._roads.apply_sign(_sign_node(), "main")
		var turner := _junction_car(0, 1920.0, -1)
		var stream: Array = []
		for i in 22: stream.append(_junction_car(0, 1600.0 - 52.0 * i, 1, "car", 5 + i * 7))
		_world._traffic.adopt_network()
		_check(_aim(turner, SIGN_SOUTH), "Stream: the car from the east can be sent left into the side road")
		if setup[1]: _world._cars.reverse()
		var started := -1.0
		var waiting_from := -1.0
		var frame: float = setup[0]
		for i in roundi(12.0 / frame):
			_sign_step(frame)
			for car in _world._cars: stream_safe = stream_safe and traffic.clear_pose(car, car.position, car.rotation)
			if waiting_from < 0.0 and turner.priority_since >= 0.0: waiting_from = turner.priority_since
			if not turner.turn.is_empty():
				started = traffic._sim_time - waiting_from if waiting_from >= 0.0 else -1.0
				stream_left = stream_left and stream.any(func(car): return car.road == 0 and car.direction == 1 and car.turn.is_empty() and car.position.x < 560)
				break
		starts.append(started)
	_check(starts.all(func(t): return t >= traffic.PRIORITY_PATIENCE - 0.05 and t <= traffic.PRIORITY_PATIENCE + 2.0) and stream_left,
		"Oncoming stream: the car turning left waits, then goes after its patience while main cars still come (%s)" % str(starts))
	_check(stream_safe and absf(starts[0] - starts[1]) <= 0.1 and absf(starts[2] - starts[3]) <= 0.1 and absf(starts[0] - starts[2]) <= 0.25,
		"The left turn in a stream does not depend on the order of cars or the step, and spacing stays safe (%s)" % str(starts))

	# The oncoming road waits only for a left turner that may really go: one that
	# also gives way to an older car on its right is not let through, and on a STOP
	# road it must have stood at the line first. Both drivers read the same winner.
	await _fresh()
	traffic = _world._traffic
	_world._roads.replace(_sign_layout("X"))
	var race := _left_turn_cars([[0, 300.0, 1, SIGN_NORTH, -1], [0, 600.0, -1, SIGN_WEST, 0], [1, 400.0, -1, SIGN_NORTH, 0]], false)
	for car in race:
		_to_line(car)
		car.junction_held = true
	traffic._sim_time = 3.0
	race[0].priority_since = 0.5
	race[2].priority_since = 0.0
	var turner_yields: bool = traffic._right_of_way(race[0], _sign_node()) == 1
	var oncoming_free: bool = traffic._right_of_way(race[1], _sign_node()) == 0
	race[2].stopped = true
	var oncoming_waits: bool = traffic._right_of_way(race[1], _sign_node()) == 1 and traffic._right_of_way(race[0], _sign_node()) == 2
	_check(turner_yields and oncoming_free and oncoming_waits, "The oncoming car does not wait for a left turner that still gives way to an older car on its right; once that one is gone, both agree the left turner goes")
	await _fresh()
	traffic = _world._traffic
	_world._roads.replace(_sign_layout("X"))
	_choose_main(_sign_node(), SIGN_WEST, SIGN_EAST)
	_world._roads.apply_sign(_sign_node(), "stop")
	var stop_pair := _left_turn_cars([[1, 400.0, -1, SIGN_WEST, -1], [1, 100.0, 1, SIGN_SOUTH, 0]], false)
	for car in stop_pair:
		_to_line(car)
		car.junction_held = true
	traffic._sim_time = 3.0
	stop_pair[0].priority_since = 0.0
	var before_stop: bool = traffic._right_of_way(stop_pair[1], _sign_node()) == 0
	stop_pair[0].stop_done = true
	var after_stop: bool = traffic._right_of_way(stop_pair[1], _sign_node()) == 1
	_check(_world._roads.sign_nodes[_sign_node()].stop and before_stop and after_stop, "At a STOP the opposite side road waits for the left turner only after it has stood at the line")
	# A main car turning left that has long given way to oncoming traffic does not
	# jump ahead of the side-road winner once that one may go.
	await _fresh()
	traffic = _world._traffic
	_world._roads.replace(_sign_layout("T"))
	_world._roads.apply_sign(_sign_node(), "main")
	var side_and_main := _left_turn_cars([[1, 150.0, -1, SIGN_EAST, 1], [0, 600.0, -1, SIGN_SOUTH, -1]], false)
	for car in side_and_main:
		_to_line(car)
		car.junction_held = true
		car.priority_since = 0.0
	traffic._sim_time = traffic.SIGN_GIVE_UP + 1.0
	var main_waits: bool = traffic._give_up_winner(_sign_node()) == side_and_main[0] and traffic._right_of_way(side_and_main[1], _sign_node()) == 1
	side_and_main[0].won_since = traffic._sim_time
	traffic._sim_time += traffic.PRIORITY_GIVE_UP + 0.05
	var main_back: bool = traffic._right_of_way(side_and_main[1], _sign_node()) == 0
	_check(main_waits and main_back, "A main car with a long wait for oncoming traffic still lets the side-road winner go first; after the winner's own protection the ordinary main-road rules apply again")
	# A car holding the junction whose way straight on is blocked does not swing
	# left in front of the oncoming car turning right: that one takes the junction
	# over and goes first, then the blocked car turns left.
	var reroute_ok := true
	for reversed in [false, true]:
		await _fresh()
		traffic = _world._traffic
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("X"))
		var owner := _junction_car(0, 300.0, 1)
		var oncoming := _junction_car(0, 530.0, -1)
		var block_east := _junction_car(0, 520.0, 1)
		var block_south := _junction_car(1, 300.0, 1)
		_world._traffic.adopt_network()
		_check(_aim(owner, SIGN_EAST) and _aim(oncoming, SIGN_NORTH), "Reroute: the holder can be sent straight on and the oncoming car right")
		_to_line(owner)
		for blocker in [block_east, block_south]: blocker.stopped = true
		if reversed: _world._cars.reverse()
		var order: Array = []
		for i in roundi(12.0 / (1.0 / 60)):
			_sign_step(1.0 / 60)
			for car in [owner, oncoming]:
				if car not in order and not car.turn.is_empty(): order.append(car)
			if order.size() == 2: break
		reroute_ok = reroute_ok and order == [oncoming, owner] and _world._cars.all(func(car): return traffic.clear_pose(car, car.position, car.rotation))
	_check(reroute_ok, "A blocked junction holder is not rerouted left in front of an oncoming car; the oncoming car goes first (both orders)")
	# A car carried to another road forgets its plan, and a plan made for another
	# junction never decides the turn or the blinker at this one.
	await _fresh()
	traffic = _world._traffic
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 650)]), PackedVector2Array([Vector2(950, 100), Vector2(950, 650)])])
	var carried := _junction_car(0, 400.0, 1)
	_world._traffic.adopt_network()
	for i in 120:
		_sign_step(1.0 / 60)
		if not carried.plan.is_empty(): break
	var first_node := _node_ahead(carried)
	var old_plan: Dictionary = carried.plan.duplicate(true)
	carried.offset = 650.0
	_world._traffic.adopt_network()
	var second_node := _node_ahead(carried)
	var forgot: bool = not old_plan.is_empty() and old_plan.node == first_node and carried.plan.is_empty() and second_node != first_node
	var predicted: int = traffic._exit_arm(carried, second_node)
	carried.plan = old_plan
	var ignored: bool = traffic._exit_arm(carried, second_node) == predicted and predicted >= 0
	carried.plan = {}
	_check(forgot and ignored, "A carried car forgets its plan, and a plan for another junction does not decide its turn")


## Drives `frame` steps until every car in `cars` has started its junction turn or
## `seconds` pass; returns the cars in the order they started, whether spacing
## stayed safe, and whether any of `watched` gave way (priority_since set).


## Drives `frame` steps until every car in `cars` has started its junction turn or
## `seconds` pass; returns the cars in the order they started, whether spacing
## stayed safe, and whether any of `watched` gave way (priority_since set).
func _turn_order(cars: Array, seconds: float, frame: float, watched: Array = [], at := {}) -> Dictionary:
	var order: Array = []
	var safe := true
	var gave_way := false
	for i in roundi(seconds / frame):
		if at.has(i): at[i].call()
		_sign_step(frame)
		for car in _world._cars: safe = safe and _world._traffic.clear_pose(car, car.position, car.rotation)
		gave_way = gave_way or watched.any(func(car): return car.priority_since >= 0.0)
		for car in cars:
			if car not in order and not car.turn.is_empty(): order.append(car)
		if order.size() == cars.size(): break
	return {"order": order, "safe": safe, "gave_way": gave_way}


## The review races, each in both orders of cars and at fine and slow steps.


## The review races, each in both orders of cars and at fine and slow steps.
func _junction_snapshot_races() -> void:
	await _fresh()
	var steps := [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]
	# 1. A holder whose way straight on is blocked, with a car from its right and an
	# oncoming car turning right: it is not rerouted left in front of the oncoming
	# car, even though the car on its right holds it as well.
	var reroute_ok := true
	for frame in steps:
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			var owner := _junction_car(0, 300.0, 1)
			var oncoming := _junction_car(0, 530.0, -1)
			var from_right := _junction_car(1, 430.0, -1)
			var block_east := _junction_car(0, 520.0, 1)
			var block_south := _junction_car(1, 300.0, 1)
			_world._traffic.adopt_network()
			_check(_aim(owner, SIGN_EAST) and _aim(oncoming, SIGN_NORTH) and _aim(from_right, SIGN_NORTH), "Race 1: the cars can be sent their ways")
			_to_line(owner)
			for blocker in [block_east, block_south]: blocker.stopped = true
			if reversed: _world._cars.reverse()
			var result := _turn_order([owner, oncoming], 14.0, frame)
			reroute_ok = reroute_ok and result.order.size() == 2 and result.order[0] == oncoming and result.safe
	_check(reroute_ok, "A blocked holder with a car on its right is still not rerouted left in front of the oncoming car (both orders, fine and slow steps)")
	# 2. Two side roads facing each other, both with STOP, arriving together: the
	# left turner finishes its STOP in the same substep the oncoming car may go.
	# The outcome does not depend on which of them moves first.
	var stop_ok := true
	for frame in steps:
		var firsts: Array = []
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			_choose_main(_sign_node(), SIGN_WEST, SIGN_EAST)
			_world._roads.apply_sign(_sign_node(), "stop")
			var cars := _left_turn_cars([[1, 400.0, -1, SIGN_WEST, -1], [1, 100.0, 1, SIGN_SOUTH, 0]], reversed)
			var result := _turn_order(cars, 10.0, frame)
			stop_ok = stop_ok and result.order.size() == 2 and result.safe
			firsts.append(cars.find(result.order[0]) if not result.order.is_empty() else -1)
		stop_ok = stop_ok and firsts[0] == firsts[1] and firsts[0] == 1
	_check(stop_ok, "STOP on both side roads: the oncoming car goes first whichever of the two moves first in a step (fine and slow steps)")
	# 3. A left turner whose planned exit has a closed crossing never wins: the
	# oncoming cars do not wait for a car that cannot turn.
	var closed_exit_ok := true
	for frame in steps:
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_stroke([Vector2(200, 285), Vector2(1100, 285)])
			_world._roads.replace(_sign_layout("X"))
			var gates: Array = _world._roads.crossings.map(func(c): return c.feature)
			for gate in gates:
				gate.set_process(false)
				gate.barrier = 1
			var cars := _left_turn_cars([[0, 300.0, 1, SIGN_NORTH, -1], [0, 560.0, -1, SIGN_WEST, 0], [0, 612.0, -1, SIGN_WEST, 0], [0, 664.0, -1, SIGN_WEST, 0]], reversed)
			var blocked: bool = not gates.is_empty() and _world._traffic._turn_blocked(cars[0], _world._traffic._plan(cars[0], _sign_node(), _world._traffic._trim(cars[0].edge, _sign_node())))
			var result := _turn_order(cars.slice(1), 10.0, frame, cars.slice(1))
			closed_exit_ok = closed_exit_ok and blocked and result.order.size() == 3 and not result.gave_way and result.safe and cars[0].turn.is_empty()
	_check(closed_exit_ok, "A left turner with a closed crossing on its exit does not make the oncoming cars wait (both orders, fine and slow steps)")
	# 4. A side car that first stands ready as the winner only after it has waited
	# longer than the old give-up time (as after a long hold at a closed crossing):
	# its protection starts only then, so the main road still lets it go.
	var starts: Array = []
	var late_ok := true
	for frame in steps:
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace([PackedVector2Array([Vector2(-1100, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])])
			_world._roads.apply_sign(_sign_node(), "main")
			var side := _junction_car(1, 200.0, -1)
			var stream: Array = []
			for i in 26: stream.append(_junction_car(0, 1600.0 - 52.0 * i, 1, "car", 5 + i * 7))
			_world._traffic.adopt_network()
			_check(_aim(side, SIGN_EAST), "Late winner: the side car can be sent right")
			_to_line(side)
			# Held by the child until the main road is near, so it has to wait. The
			# clock starts late enough to age the wait without going below zero.
			side.stopped = true
			_world._traffic._sim_time = 30.0
			if reversed: _world._cars.reverse()
			var aged := -1.0
			var started := -1.0
			for i in roundi(12.0 / frame):
				if side.stopped and _world._traffic._sim_time >= 31.8: side.stopped = false
				if aged < 0.0 and side.priority_since >= 0.0 and _world._traffic._sim_time - side.priority_since > 0.5:
					side.priority_since -= _world._traffic.SIGN_GIVE_UP + _world._traffic.PRIORITY_GIVE_UP + 0.5
					aged = _world._traffic._sim_time
				_sign_step(frame)
				late_ok = late_ok and _world._cars.all(func(car): return _world._traffic.clear_pose(car, car.position, car.rotation))
				if not side.turn.is_empty():
					started = _world._traffic._sim_time - aged if aged >= 0.0 else -1.0
					late_ok = late_ok and stream.any(func(car): return car.road == 0 and car.direction == 1 and car.turn.is_empty() and car.position.x < 560)
					break
			starts.append(started)
	_check(late_ok and starts.all(func(t): return t > 0.0 and t <= 3.0), "A side car that stands ready only after a long wait still gets its turn while the main road keeps coming (%s)" % str(starts))


## The snapshot of one junction as the next substep would take it (outside a step).


## The snapshot of one junction as the next substep would take it (outside a step).
func _snapshot_of(node: int) -> Dictionary:
	var traffic = _world._traffic
	traffic._active_nodes[node] = true
	traffic._take_snapshot()
	var entry: Dictionary = traffic._snapshot.get(node, {"give_up": null, "left": null}).duplicate()
	traffic._snapshot = null
	return entry


## Third review: arrivals across the reach, the winner's protection, a holder
## stopped by a tap.


## Third review: arrivals across the reach, the winner's protection, a holder
## stopped by a tap.
func _junction_round3() -> void:
	await _fresh()
	var steps := [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]
	# 1. A left turner at its line while the oncoming car crosses the reach in the
	# same substep: whichever moves first, both see where the oncoming car stood
	# when the substep began.
	var reach_ok := true
	for frame in steps:
		var firsts: Array = []
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			var cars := _left_turn_cars([[0, 300.0, 1, SIGN_NORTH, -1], [0, 600.0, -1, SIGN_WEST, 0]], reversed)
			_to_line(cars[0])
			var oncoming: Node2D = cars[1]
			oncoming.progress = _world._roads.network.edges[oncoming.edge].length - _world._traffic.PRIORITY_REACH - 0.3
			oncoming.pose()
			oncoming.speed = 40.0
			var result := _turn_order(cars, 8.0, frame)
			reach_ok = reach_ok and result.order.size() == 2 and result.safe
			firsts.append(cars.find(result.order[0]) if not result.order.is_empty() else -1)
		reach_ok = reach_ok and firsts[0] == firsts[1]
	_check(reach_ok, "An oncoming car crossing the reach in a substep counts the same for the left turner whichever moves first (fine and slow steps)")
	# 2. The side-road winner's protection starts at its first real chance and
	# starts afresh after a crossing on its way closed and opened again.
	await _fresh()
	var traffic = _world._traffic
	_world._traffic.set_process(false)
	_stroke([Vector2(700, 100), Vector2(700, 600)])
	_world._roads.replace(_sign_layout("T"))
	_world._roads.apply_sign(_sign_node(), "main")
	var gates: Array = _world._roads.crossings.map(func(c): return c.feature)
	for gate in gates: gate.set_process(false)
	var pair := _left_turn_cars([[1, 150.0, -1, SIGN_EAST, 1], [0, 300.0, 1, SIGN_EAST, 0]], false)
	var side: Node2D = pair[0]
	var main_car: Node2D = pair[1]
	for car in pair: _to_line(car)
	var node := _sign_node()
	side.priority_since = 1.0
	traffic._sim_time = 10.0
	traffic._owners[node] = main_car
	var held: bool = _snapshot_of(node).give_up == side and side.won_since < 0.0
	traffic._owners.erase(node)
	traffic._sim_time = 10.5
	var started: bool = _snapshot_of(node).give_up == side and side.won_since == 10.5
	for gate in gates: gate.barrier = 1
	traffic._sim_time = 11.0
	var lost: bool = _snapshot_of(node).give_up == null and side.won_since < 0.0
	for gate in gates: gate.barrier = 0
	traffic._sim_time = 12.0
	var again: bool = _snapshot_of(node).give_up == side and side.won_since == 12.0
	traffic._sim_time = 12.0 + traffic.PRIORITY_GIVE_UP - 0.1
	var protected: bool = traffic._right_of_way(main_car, node) == 1
	traffic._sim_time = 12.0 + traffic.PRIORITY_GIVE_UP + 0.1
	var expired: bool = traffic._right_of_way(main_car, node) == 0
	_check(not gates.is_empty() and held and started and lost and again, "The winner's protection waits for a free junction and starts afresh after its way closed and opened again")
	_check(protected and expired, "The main road waits for the winner while protected and drives on its own rules after")
	_world._roads.apply_sign(node, "erase")
	_check(side.won_since < 0.0, "Changing the signs drops the winner's protection too")
	# 3. A winner that cannot leave (a parked car on its way out) does not hold the
	# main road for good: the main car crosses once the protection has run out.
	var expiry_ok := true
	for reversed in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("T"))
		_world._roads.apply_sign(_sign_node(), "main")
		var cars := _left_turn_cars([[1, 150.0, -1, SIGN_EAST, 1], [0, 750.0, -1, SIGN_WEST, 0]], false)
		var blocker := _junction_car(0, 520.0, 1)
		_world._traffic.adopt_network()
		_check(_aim(cars[0], SIGN_EAST) and _aim(cars[1], SIGN_WEST), "Expiry: the cars can be sent their ways")
		blocker.stopped = true
		_to_line(cars[0])
		cars[0].stopped = true
		_world._traffic._sim_time = 30.0
		if reversed: _world._cars.reverse()
		var aged := false
		var crossed := false
		for i in roundi(14.0 / (1.0 / 60)):
			if cars[0].stopped and _world._roads.network.edges[cars[1].edge].length - cars[1].progress < 100.0: cars[0].stopped = false
			if not aged and cars[0].priority_since >= 0.0:
				cars[0].priority_since -= _world._traffic.SIGN_GIVE_UP + 0.5
				aged = true
			_sign_step(1.0 / 60)
			if not cars[1].turn.is_empty():
				crossed = true
				break
		expiry_ok = expiry_ok and aged and crossed and cars[0].turn.is_empty()
	_check(expiry_ok, "A side winner that cannot leave does not hold the main road for good (both orders)")
	# 4. A car stopped by a tap after it reserved the junction gives it back: the
	# car from the side crosses while it stays parked.
	var tap_ok := true
	for frame in steps:
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			var cars := _left_turn_cars([[0, 300.0, 1, SIGN_EAST, 0], [1, 400.0, -1, SIGN_NORTH, 0]], reversed)
			var holder: Node2D = cars[0]
			_to_line(holder)
			holder.stopped = true
			var node_x := _sign_node()
			_world._traffic._owners[node_x] = holder
			var parked: Vector2 = holder.position
			var result := _turn_order([cars[1]], 6.0, frame)
			tap_ok = tap_ok and result.order == [cars[1]] and holder.position == parked and holder.turn.is_empty() and result.safe
	_check(tap_ok, "A holder stopped by a tap before its turn gives the junction back; the other car crosses and it stays parked (fine and slow steps)")


## Final review: a tapped holder on a level crossing, a car turned round at a dead
## end, a side winner whose way out is parked up.


## Final review: a tapped holder on a level crossing, a car turned round at a dead
## end, a side winner whose way out is parked up.
func _junction_final() -> void:
	# 1. Stopped by a tap while standing on a level crossing before its turn: it
	# keeps the reservation, so it can still clear the crossing.
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(600, 100), Vector2(600, 600)])
	_world._roads.replace(_sign_layout("T"))
	# The oncoming car moves first in each step, so it would take a freed junction.
	var oncoming := _junction_car(0, 600.0, -1)
	var holder := _junction_car(0, 300.0, 1)
	_world._traffic.adopt_network()
	_check(_aim(holder, SIGN_EAST) and _aim(oncoming, SIGN_WEST), "Crossing holder: the cars can be sent straight on")
	_to_line(holder)
	_to_line(oncoming)
	var node := _sign_node()
	var on_crossing: bool = _world._traffic._on_crossing(holder)
	_world._traffic._owners[node] = holder
	holder.stopped = true
	_sign_step(1.0 / 60)
	_check(not _world._roads.crossings.is_empty() and on_crossing and _world._traffic._owners.get(node) == holder, "A holder stopped by a tap while on a level crossing keeps the junction, so it can clear the crossing")
	# 2. A car that turned round at a dead end keeps its edge but runs the other
	# way: where it stood before counts only on the same lane.
	await _fresh()
	var traffic = _world._traffic
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	var car := _junction_car(0, 300.0, 1)
	_world._traffic.adopt_network()
	traffic._substep_serial = 7
	car.step_serial = 7
	car.step_from = 5.0
	car.step_lane = car.edge * 2
	var turned: bool = traffic._start_progress(car) == car.progress and car.progress != 5.0
	car.step_lane = car.edge * 2 + 1
	var same: bool = traffic._start_progress(car) == 5.0
	_check(turned and same, "Where a car stood at the start of the substep counts only while it is on the same lane, not after turning round")
	# 3. A side winner whose way out is blocked by a parked car has no real chance:
	# its protection starts only once the way is clear, and starts afresh after.
	await _fresh()
	traffic = _world._traffic
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	_world._roads.apply_sign(_sign_node(), "main")
	var side := _junction_car(1, 150.0, -1)
	var blocker := _junction_car(0, 520.0, 1)
	_world._traffic.adopt_network()
	_check(_aim(side, SIGN_EAST), "Parked exit: the side car can be sent right")
	_to_line(side)
	blocker.stopped = true
	node = _sign_node()
	side.priority_since = 1.0
	traffic._sim_time = 10.0
	var waits: bool = _snapshot_of(node).give_up == side and side.won_since < 0.0
	blocker.progress += 300.0
	blocker.pose()
	traffic._sim_time = 10.5
	var starts: bool = _snapshot_of(node).give_up == side and side.won_since == 10.5
	blocker.progress -= 300.0
	blocker.pose()
	traffic._sim_time = 11.0
	var lost: bool = _snapshot_of(node).give_up == side and side.won_since < 0.0
	_check(waits and starts and lost, "A side winner's protection starts only when its turn is clear of a parked car, and starts afresh when it is blocked again")


func _junction_sign_editing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	_world._history.clear()
	_tool(Action.SIGNS)
	_check(_world._toolbar.group_menu_open(Action.SIGNS), "The Značky button opens its menu")
	_tool(Action.SIGN_MAIN)
	await process_frame
	_check(_world._roads.signs_shown and _world._toolbar._buttons[Action.SIGNS].icon_action == Action.SIGNS, "With a sign tool the junctions are lit and the button keeps its sign icon")
	_tap_world(Vector2(420, 350))
	_check(_world._roads.signs.is_empty() and _world._history.is_empty() and _world._toolbar._play_notice.visible, "A tap beside a junction lays no sign and hints at the junction")
	_tap_world(Vector2(650, 350), true)
	_check(_world._roads.signs.size() == 1 and _world._history.size() == 1 and _main_is(_sign_node(), SIGN_WEST, SIGN_EAST), "A touch on the junction lays the straight main road as one step")
	_tap_world(Vector2(655, 348))
	_check(_world._history.size() == 2 and not _main_is(_sign_node(), SIGN_WEST, SIGN_EAST), "A second tap turns the main road, as another step")
	_world._undo_last_track()
	_check(_main_is(_sign_node(), SIGN_WEST, SIGN_EAST), "Undo returns the previous main road")
	_world._undo_last_track()
	_check(_world._roads.signs.is_empty() and _world.world_state.road_sign_marks.is_empty(), "Undo removes the signs")
	_world._redo_last_action()
	_check(_main_is(_sign_node(), SIGN_WEST, SIGN_EAST), "Redo lays them again")
	_tool(Action.SIGNS)
	_tool(Action.SIGN_STOP)
	_tap_world(Vector2(650, 350))
	_check(_world._roads.sign_nodes[_sign_node()].stop, "The STOP tool switches the side road to STOP")
	_tool(Action.SIGNS)
	_tool(Action.SIGN_ERASE)
	_tap_world(Vector2(650, 350))
	_check(_world._roads.signs.is_empty() and _world._history.size() == 3, "The sign eraser clears the junction in one step")
	_world._undo_last_track()
	_check(_world._roads.sign_nodes.has(_sign_node()) and _world._roads.sign_nodes[_sign_node()].stop, "Undo of the eraser brings the STOP junction back")
	# The road eraser cuts the side road away: the junction and its signs go,
	# undo brings both; a cancelled eraser stroke keeps them.
	_tool(Action.ROADS)
	_tool(Action.ROAD_ERASE)
	var depth: int = _world._history.size()
	_mouse(true, _screen(Vector2(600, 395)))
	var motion := InputEventMouseMotion.new()
	motion.position = _screen(Vector2(700, 395))
	root.push_input(motion, true)
	_check(_world._roads.signs.is_empty(), "Erasing the side road at the junction drops its signs at once")
	_world._cancel_interaction()
	_world._clear_press()
	_check(_world._roads.signs.size() == 1 and _world._roads.sign_nodes.has(_sign_node()), "A cancelled eraser stroke keeps the junction and its signs")
	_stroke([Vector2(600, 395), Vector2(700, 395)])
	_check(_world._roads.signs.is_empty() and _sign_node() < 0 and _world._history.size() == depth + 1, "The road eraser removes the junction with its signs in one step")
	_world._undo_last_track()
	_check(_sign_node() >= 0 and _world._roads.sign_nodes.has(_sign_node()) and _world._roads.sign_nodes[_sign_node()].stop, "Undo returns the side road with its STOP sign")
	# Rebuilding the junction: a new arm drawn into it becomes a side road; a
	# slightly moved junction keeps its signs; a lost main arm drops them.
	_tool(Action.ROADS)
	_tool(Action.ROAD)
	_stroke([Vector2(650, 120), Vector2(650, 220), Vector2(650, 350)])
	var node := _sign_node()
	var kinds: Array = _world.world_state.road_sign_marks.map(func(mark): return mark.kind)
	_check(node >= 0 and _world._roads.network.nodes[node].ports.size() == 4 and _main_is(node, SIGN_WEST, SIGN_EAST) and kinds.count("main") == 2 and kinds.count("stop") == 2,
		"A road drawn into the junction becomes another side road with the same sign (%s)" % str(kinds))
	_world._undo_last_track()
	_check(_sign_node() >= 0 and _world._roads.network.nodes[_sign_node()].ports.size() == 3 and _world.world_state.road_sign_marks.size() == 3, "Undo of the new arm returns the T junction with its signs")
	_world._roads.replace([PackedVector2Array([Vector2(200, 356), Vector2(1100, 356)]), PackedVector2Array([Vector2(656, 356), Vector2(656, 650)])])
	_check(_world._roads.signs.size() == 1 and _world._roads.sign_nodes.size() == 1, "A junction rebuilt a few units away keeps its signs")
	_world._roads.replace([PackedVector2Array([Vector2(650, 356), Vector2(1100, 356)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 650)])])
	_check(_world._roads.signs.is_empty(), "A junction that lost a main arm drops its signs; the rest is never left as only side roads")
	# A new world starts without signs; undo brings them back.
	_world._roads.replace(_sign_layout("T"))
	_world._roads.apply_sign(_sign_node(), "main")
	_world._reset_world()
	_check(_world._roads.signs.is_empty() and _world.world_state.road_sign_marks.is_empty(), "A new world has no signs")
	_world._undo_last_track()
	_check(_world._roads.signs.size() == 1, "Undo of the new world returns the signs")


func _junction_sign_review() -> void:
	var Signs = Main.Roads.Signs
	# Two side roads reach the give-up in the same step: exactly one goes, the
	# first in the car list, whatever order they are listed in.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(-1100, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 650)])])
		_world._roads.apply_sign(_sign_node(), "main")
		_choose_main(_sign_node(), SIGN_WEST, SIGN_EAST)
		var north := _junction_car(1, 100.0, 1)
		var south := _junction_car(1, 400.0, -1)
		var stream: Array = []
		for i in 22: stream.append(_junction_car(0, 1700.0 - 52.0 * i, 1, "car", 5 + i * 7))
		if reverse_order:
			_world._cars.erase(north)
			_world._cars.append(north)
		_world._traffic.adopt_network()
		for car in stream: _aim(car, SIGN_EAST)
		var first: Node2D = null
		var both := false
		var same_start := false
		var started_at := -1.0
		for i in roundi(16.0 / (1.0 / 60)):
			_world._traffic.step(1.0 / 60)
			if first == null and north.priority_since >= 0.0 and south.priority_since >= 0.0:
				same_start = north.priority_since == south.priority_since
				started_at = north.priority_since
			if first == null:
				if not north.turn.is_empty(): first = north
				elif not south.turn.is_empty(): first = south
			if first != null:
				both = not north.turn.is_empty() and not south.turn.is_empty() and north.turn.distance < 1.0 and south.turn.distance < 1.0
				break
		var expected: Node2D = north if _world._cars.find(north) < _world._cars.find(south) else south
		_check(same_start and first == expected and not both and _world._traffic._sim_time - started_at >= _world._traffic.SIGN_GIVE_UP - 0.05, "Two side roads giving up in one step: only the first in the car list goes (%s)" % ("reversed" if reverse_order else "listed"))
	# The main road waits only for a side car really ready at its line, not for
	# one held further back (by a closed crossing or a car in front).
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var node := _sign_node()
	_world._roads.apply_sign(node, "main")
	var side := _junction_car(1, 80.0, -1)
	var main_car := _junction_car(0, 330.0, 1)
	_world._traffic.adopt_network()
	_world._traffic._sim_time = 20.0
	side.priority_since = 10.0
	side.speed = 0.0
	var arms: Dictionary = _world._traffic._arms(node)
	var sign: Dictionary = _world._roads.sign_nodes[node]
	var held_back: bool = _world._traffic._give_up_winner(node, arms, sign) == null and _world._traffic._right_of_way(main_car, node) == 0
	var line: float = _world._roads.network.edges[side.edge].length - _world._traffic._trim(side.edge, node)
	side.offset = 300.0 - line - 0.3
	_world._traffic._bind(side)
	side.priority_since = 10.0
	side.pose()
	side.plan = _world._traffic._plan(side, node, _world._traffic._trim(side.edge, node))
	var at_line: bool = _world._traffic._give_up_winner(node, arms, sign) == side and _world._traffic._right_of_way(main_car, node) == 1
	_check(held_back and at_line, "The main road waits for a side car that gave up only once it stands at its line")
	_world._roads.apply_sign(node, "stop")
	side.priority_since = 10.0
	_check(_world._traffic._give_up_winner(node, arms, _world._roads.sign_nodes[node]) == null, "A side car that has not stood at its STOP does not stop the main road")
	# A STOP laid while a car already holds the junction: it still stands first.
	for keep_reservation in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("T"))
		node = _sign_node()
		var car := _junction_car(1, 150.0, -1)
		_world._traffic.adopt_network()
		for i in 180:
			_world._traffic.step(1.0 / 60)
			if _world._traffic._owners.get(node) == car: break
		var reserved: bool = _world._traffic._owners.get(node) == car and car.turn.is_empty()
		_world._roads.apply_sign(node, "stop")
		if keep_reservation: _world._traffic._owners[node] = car
		var stood := -1.0
		var went := -1.0
		for i in 360:
			var before: Vector2 = car.position
			_world._traffic.step(1.0 / 60)
			if stood < 0.0 and before.distance_to(car.position) < 0.001 and car.turn.is_empty(): stood = i / 60.0
			if not car.turn.is_empty():
				went = i / 60.0
				break
		_check(reserved and stood >= 0.0 and went - stood >= 0.95, "STOP laid after the car reserved the junction (%s): it still stands at the line first" % ("kept" if keep_reservation else "released"))
	# _free_exit: a side car does not take the junction over from a stalled main
	# holder while main traffic comes, or before its STOP; only when it is itself
	# what blocks the holder's turn.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	node = _sign_node()
	_world._roads.apply_sign(node, "main")
	_choose_main(node, SIGN_WEST, SIGN_EAST)
	var holder := _junction_car(0, 300.0 - _world._traffic.JUNCTION_APPROACH + 150.0, 1)
	var waiting_side := _junction_car(1, 400.0 - 150.0 + _world._traffic.JUNCTION_APPROACH, -1)
	var coming := _junction_car(0, 540.0, -1)
	_world._traffic.adopt_network()
	_world._traffic._owners[node] = holder
	for exit in 3:
		holder.plan = _world._traffic._plan(holder, node, _world._traffic._trim(holder.edge, node), exit)
		if holder.plan.points[3].x > 700.0: break  # Straight on to the east.
	for car in [holder, waiting_side]:
		car.waiting = true
		car.wait_seconds = 3.0
	_world._traffic._free_exit(waiting_side)
	var kept_main: bool = _world._traffic._owners.get(node) == holder
	coming.offset = 2000.0
	coming.road = -1
	_world._cars.erase(coming)
	_world._traffic._free_exit(waiting_side)
	var took_free: bool = _world._traffic._owners.get(node) == waiting_side
	_check(kept_main and took_free, "A stalled main holder is passed by a side car only when no main traffic comes")
	_check(not _world._traffic._blocks_plan(holder, waiting_side), "The side car at its own line does not block the holder's straight turn")
	# Signs and rebuilt junctions: a nearer new junction without the main arms
	# does not hide the old one; merged junctions keep the better fitting sign;
	# the main arms are chosen together, not one after the other.
	# On the bare network (no road clean-up in between): the junction moved 20
	# units, a new one 12 units away has no east arm.
	var network = Main.Roads.Network.new()
	network.rebuild([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(670, 350), Vector2(670, 650)]),
		PackedVector2Array([Vector2(600, 412), Vector2(648, 362), Vector2(560, 380)]), PackedVector2Array([Vector2(648, 362), Vector2(648, 378)])])
	var found: Dictionary = Signs.resolve(network, [{"at": Vector2(650, 350), "main": PackedVector2Array([SIGN_WEST, SIGN_EAST]), "stop": false}])
	var near_foreign: int = Signs.junction_at(network, Vector2(648, 362), 3)
	var moved: int = Signs.junction_at(network, Vector2(670, 350), 3)
	_check(near_foreign >= 0 and moved >= 0 and found.nodes.has(moved) and found.records.size() == 1 and found.records[0].at == Vector2(670, 350), "A shifted junction keeps its sign although a nearer new junction lacks the main arms")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	_world._roads.signs = [{"at": Vector2(670, 350), "main": PackedVector2Array([SIGN_NORTH, SIGN_SOUTH]), "stop": true}, {"at": Vector2(652, 350), "main": PackedVector2Array([SIGN_WEST, SIGN_EAST]), "stop": false}]
	_world._roads.resolve_signs()
	_check(_world._roads.signs.size() == 1 and _main_is(_sign_node(), SIGN_WEST, SIGN_EAST) and not _world._roads.sign_nodes[_sign_node()].stop, "Two signs on one merged junction: the closer fit keeps it, not the first listed")
	var up := Vector2.from_angle(-PI / 6.0)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 350) + up * 400.0])])
	_world._roads.signs = [{"at": Vector2(650, 350), "main": PackedVector2Array([Vector2.from_angle(-deg_to_rad(12.0)), Vector2.from_angle(deg_to_rad(15.0))]), "stop": false}]
	_world._roads.resolve_signs()
	var tilted := Signs.junction_at(_world._roads.network, Vector2(650, 350), 5)
	_check(_world._roads.signs.size() == 1 and _main_is(tilted, up, SIGN_EAST), "Both main arms are matched together, so the first direction does not take the only arm the second fits")
	# A drag away from the junction and back is no tap.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	_world._history.clear()
	_tool(Action.SIGNS)
	_tool(Action.SIGN_MAIN)
	_stroke([Vector2(650, 350), Vector2(800, 350), Vector2(650, 350)])
	_check(_world._roads.signs.is_empty() and _world._history.is_empty(), "Dragging off the junction and back lays no sign")
	# 3D batches are split by cell, so the visibility range holds near the camera.
	var parent := Node3D.new()
	var marks: Array = []
	for at in [Vector2(0, 0), Vector2(30, 0), Vector2(9000, 0), Vector2(9030, 0)]: marks.append({"position": at, "facing": Vector2.RIGHT, "kind": "main"})
	var batches: Array = preload("res://scripts/view3d/sign_models.gd").build(parent, marks, false, null, {})
	var spread := 0.0
	for batch in batches:
		for i in batch.multimesh.instance_count:
			spread = maxf(spread, batch.multimesh.get_instance_transform(i).origin.distance_to(batch.multimesh.get_instance_transform(0).origin))
	_check(batches.size() == 2 and spread <= 4.0 * 1.5, "Distant junction signs go to separate 3D batches")
	parent.free()


## Automatic traffic lights (Stage A): geometry groups, the Czech aspect
## sequence, demand fairness, compliance and the sign exclusion. Pure phase
## grouping checks live in tests/traffic_lights_checks.gd.
func _traffic_lights() -> void:
	preload("res://tests/traffic_lights_checks.gd").run(_check)
	await _tl_sequence()
	await _tl_one_way()
	await _tl_fan_red_wait()
	await _tl_simultaneous()
	await _tl_queues()
	await _tl_asymmetric()
	await _tl_left_turn()
	await _tl_left_stream()
	await _tl_bus()
	await _tl_mid_turn()
	await _tl_blocked_exit()
	await _tl_pause()
	await _tl_demand_window()
	var trace_a: Array = await _tl_trace()
	var trace_b: Array = await _tl_trace()
	_check(trace_a == trace_b, "Identical signalized runs are bit-for-bit deterministic")
	await _tl_exclusion()


func _tl_node_at(point: Vector2) -> int:
	return _junction_arms(point)["node"]


## A four-arm crossroads centred at `center`; returns the junction node.
## The horizontal road is road 0 (centre at offset 500), the vertical road 1
## (centre at offset 250).
func _tl_crossroads(center := Vector2(640, 360)) -> int:
	_world._roads.replace([PackedVector2Array([center + Vector2(-500, 0), center + Vector2(500, 0)]), PackedVector2Array([center + Vector2(0, -250), center + Vector2(0, 250)])])
	return _junction_arms(center)["node"]


func _tl_arm_of_edge(node: int, edge_id: int) -> int:
	for i in _world._roads.network.nodes[node].ports.size():
		if _world._roads.network.nodes[node].ports[i].edge == edge_id: return i
	return -1


func _tl_car_arm(car, node: int) -> int:
	var info: Dictionary = _world._roads.signal_nodes.get(node, {})
	return info.lane_to_arm.get(car.edge * 2 + (1 if car.direction > 0 else 0), -1)


func _tl_signalize(node: int) -> Dictionary:
	var result: Dictionary = _world._roads.apply_traffic_light(node)
	_world._traffic.adopt_network()
	return result


## Puts a junction controller onto a known green phase (test-only shortcut).
func _tl_force_green(node: int, phase: int) -> void:
	var st: Dictionary = _world._traffic._signal_states[node]
	st.phase = phase
	st.next_phase = phase
	st.state = TrafficLights.STATE_GREEN
	st.elapsed = 0.0
	st.conflict_wait = 0.0
	if _world._traffic._publish_signal(node): _world.world_state.traffic_light_revision += 1


## Gives a car the choice seed whose drawn exit at `node` is `exit_edge`.
func _tl_choice_for(car, node: int, exit_edge: int) -> void:
	var exits: Array = _world._traffic._exit_ports(car, node)
	var wanted := -1
	for i in exits.size():
		if exits[i].edge == exit_edge: wanted = i
	if wanted < 0: return
	for seed in range(1, 1000):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		if rng.randi_range(0, exits.size() - 1) == wanted:
			car.choice = seed
			return


func _tl_sequence() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	var center := Vector2(640, 360)
	var placed := _tl_signalize(node)
	_check(placed.changed and _world._roads.signal_nodes.has(node), "Traffic light places on a four-arm junction")
	var info: Dictionary = _world._roads.signal_nodes[node]
	_check(info.groups.size() == 2 and info.groups.all(func(group): return group.size() == 2), "Four-arm junction forms two 2-arm phases")
	_check(_world.world_state.traffic_light_aspects.has(node) and _world.world_state.traffic_light_aspects[node].aspects.size() == 4 and _world.world_state.traffic_light_aspects[node].ped_green.is_empty(), "Placing publishes the initial aspects with no pedestrian greens yet")
	# An empty junction cycles its phases by itself: it runs the full
	# sequence to the next phase within MAX_GREEN plus one transition,
	# and frames without a state change never bump the revision.
	var first_phase: int = int(_world._traffic.signal_state(node).phase)
	_tl_force_green(node, first_phase)
	var empty_sequence: Array = [TrafficLights.STATE_GREEN]
	var empty_last_state: int = TrafficLights.STATE_GREEN
	var empty_last_phase: int = first_phase
	var empty_last_next: int = first_phase
	var empty_prev_revision: int = _world.world_state.traffic_light_revision
	var empty_revision_ok := true
	var transition_s: float = TrafficLights.YELLOW_TIME + TrafficLights.ALL_RED_MIN + TrafficLights.RED_YELLOW_TIME
	var empty_limit: float = TrafficLights.MAX_GREEN + transition_s
	var second_green_at := -1.0
	for step_i in roundi(empty_limit * 60) + 120:
		_advance_cars(1.0 / 60)
		var st_empty: Dictionary = _world._traffic.signal_state(node)
		var revision_now: int = _world.world_state.traffic_light_revision
		if int(st_empty.state) == empty_last_state and int(st_empty.phase) == empty_last_phase and int(st_empty.next_phase) == empty_last_next and revision_now != empty_prev_revision:
			empty_revision_ok = false
		empty_prev_revision = revision_now
		empty_last_state = int(st_empty.state)
		empty_last_phase = int(st_empty.phase)
		empty_last_next = int(st_empty.next_phase)
		if int(st_empty.state) != empty_sequence.back():
			empty_sequence.append(int(st_empty.state))
		if int(st_empty.state) == TrafficLights.STATE_GREEN and int(st_empty.phase) != first_phase:
			second_green_at = float(step_i + 1) / 60.0
			break
	_check(empty_sequence.slice(0, 5) == [TrafficLights.STATE_GREEN, TrafficLights.STATE_YELLOW, TrafficLights.STATE_ALL_RED, TrafficLights.STATE_RED_YELLOW, TrafficLights.STATE_GREEN], "Empty signalized junction cycles GREEN, YELLOW, ALL_RED, RED_YELLOW, GREEN by itself")
	_check(second_green_at >= 0.0 and second_green_at <= empty_limit + 0.05, "Empty junction reaches the next green within MAX_GREEN plus transition (at %.2f s of %.2f s)" % [second_green_at, empty_limit])
	_check(empty_revision_ok, "Unchanged signal frames never bump the published revision")
	# Conflicting arrivals run the full Czech sequence in order.
	var west = _spawn_road_car("car", 430.0, 1, 1.0, 0)
	var north = _spawn_road_car("car", 180.0, 1, 1.0, 1)
	var sequence: Array = []
	var greens: Array = []
	var all_red := PackedInt32Array()
	var red_yellows: Array = []
	var initial: Dictionary = _world._traffic.signal_state(node)
	sequence.append(initial.state)
	greens.append(initial.phase)
	var last_state: int = initial.state
	var safe := true
	var west_passed := false
	var north_passed := false
	for i in 60 * 45:
		safe = _advance_cars(1.0 / 60) and safe
		var st: Dictionary = _world._traffic.signal_state(node)
		if st.state != last_state:
			sequence.append(st.state)
			last_state = st.state
			if st.state == TrafficLights.STATE_GREEN: greens.append(st.phase)
			elif st.state == TrafficLights.STATE_ALL_RED: all_red = st.aspects
			elif st.state == TrafficLights.STATE_RED_YELLOW: red_yellows.append(st.aspects)
		west_passed = west_passed or west.position.distance_to(center) < 60.0
		north_passed = north_passed or north.position.distance_to(center) < 60.0
		if sequence.size() >= 5 and west_passed and north_passed: break
	_check(safe, "Sequence traffic keeps physical clearance")
	_check(sequence.size() >= 5 and sequence.slice(0, 5) == [TrafficLights.STATE_GREEN, TrafficLights.STATE_YELLOW, TrafficLights.STATE_ALL_RED, TrafficLights.STATE_RED_YELLOW, TrafficLights.STATE_GREEN], "Signals run GREEN, YELLOW, ALL_RED, RED_YELLOW, GREEN in order")
	_check(greens.size() >= 2 and greens[0] != greens[1], "The second green belongs to the conflicting phase")
	_check(all_red.size() == 4 and Array(all_red).all(func(aspect): return aspect == TrafficLights.ASPECT_RED), "All-red shows red on every arm")
	_check(not red_yellows.is_empty() and red_yellows[0].count(TrafficLights.ASPECT_RED_YELLOW) == 2, "Red+yellow prepares exactly the next group")
	_check(west_passed and north_passed, "Both conflicting cars pass the junction")


func _tl_one_way() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var center := Vector2(640, 360)
	var arms := _junction_arms(center)
	var home_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["west_0"])]
	var west = _spawn_road_car("car", 430.0, 1, 1.0, 0)
	_tl_choice_for(west, node, arms["east_0"])
	var east = _spawn_road_car("car", 570.0, -1, 1.0, 0)
	_tl_choice_for(east, node, arms["west_0"])
	var saw_home_green := false
	var saw_other_green := false
	var transitions := 0
	var last_state := -1
	var safe := true
	var west_passed := false
	var east_passed := false
	for i in 60 * 30:
		safe = _advance_cars(1.0 / 60) and safe
		var st: Dictionary = _world._traffic.signal_state(node)
		if st.state == TrafficLights.STATE_GREEN:
			if int(st.phase) == home_group: saw_home_green = true
			else: saw_other_green = true
		if last_state >= 0 and int(st.state) != last_state: transitions += 1
		last_state = int(st.state)
		west_passed = west_passed or west.position.distance_to(center) < 60.0
		east_passed = east_passed or east.position.distance_to(center) < 60.0
	_check(saw_home_green and saw_other_green and transitions >= 4, "One-way traffic flows while the junction cycles cleanly through its phases (%d transitions)" % transitions)
	_check(safe and west_passed and east_passed, "One-way cars pass the junction safely")


## A 3-phase fan (three single-arm groups at 0, 50 and 100 degrees): an
## empty junction idle-cycles, and the measured hold from an arm's red
## onset (all-red, just after its yellow) to its next green stays
## within 15 s, as `tests/traffic_lights_checks.gd` bounds it.
func _tl_fan_red_wait() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var center := Vector2(640, 360)
	var fan_roads: Array = []
	for ang in [0.0, deg_to_rad(50.0), deg_to_rad(100.0)]:
		fan_roads.append(PackedVector2Array([center, center + Vector2.from_angle(float(ang)) * 450.0]))
	_world._roads.replace(fan_roads)
	var node := _tl_node_at(center)
	var placed := _tl_signalize(node)
	var info: Dictionary = _world._roads.signal_nodes.get(node, {})
	_check(placed.changed and info.groups.size() == 3 and info.groups.all(func(group): return group.size() == 1), "3-phase fan junction forms three single-arm phases")
	if info.is_empty(): return
	var arm := 0
	var red_since := -1.0
	var measured_red := -1.0
	var prev_aspect: int = _world._traffic.signal_aspect(node, arm)
	var safe := true
	for i in 60 * 60:
		safe = _advance_cars(1.0 / 60) and safe
		var aspect: int = _world._traffic.signal_aspect(node, arm)
		var t := float(i + 1) / 60.0
		if aspect == TrafficLights.ASPECT_RED and prev_aspect == TrafficLights.ASPECT_YELLOW:
			red_since = t
		elif aspect == TrafficLights.ASPECT_GREEN and red_since >= 0.0:
			measured_red = t - red_since
			break
		prev_aspect = aspect
	_check(safe, "3-phase fan idle cycling keeps physical clearance")
	_check(measured_red >= 0.0 and measured_red <= 15.0, "3-phase fan red-onset-to-next-green hold stays within 15 s (measured %.2f s)" % measured_red)


func _tl_simultaneous() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var center := Vector2(640, 360)
	var cars: Array = [
		_spawn_road_car("car", 430.0, 1, 1.0, 0),
		_spawn_road_car("car", 570.0, -1, 1.0, 0),
		_spawn_road_car("car", 180.0, 1, 1.0, 1),
		_spawn_road_car("car", 320.0, -1, 1.0, 1),
	]
	var travelled: Array = [0.0, 0.0, 0.0, 0.0]
	var last: Array = cars.map(func(car): return car.position)
	var max_wait := 0.0
	var passed: Array = [false, false, false, false]
	var greens: Dictionary = {}
	var safe := true
	for i in 60 * 45:
		safe = _advance_cars(1.0 / 60) and safe
		for c in cars.size():
			travelled[c] += last[c].distance_to(cars[c].position)
			last[c] = cars[c].position
			max_wait = maxf(max_wait, cars[c].wait_seconds)
			passed[c] = passed[c] or cars[c].position.distance_to(center) < 60.0
		var st: Dictionary = _world._traffic.signal_state(node)
		if st.state == TrafficLights.STATE_GREEN: greens[st.phase] = true
	_check(safe, "Simultaneous arrivals keep physical clearance")
	_check(greens.size() == 2, "Simultaneous arrivals alternate both greens")
	_check(passed.all(func(flag): return flag), "Every simultaneous car passes the junction")
	_check(travelled.all(func(distance): return distance > 450.0), "Simultaneous traffic keeps flowing (least %.0f px)" % travelled.min())
	_check(max_wait < 20.0, "No simultaneous car waits without bound (max %.1f s)" % max_wait)


func _tl_queues() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var center := Vector2(640, 360)
	var arms := _junction_arms(center)
	var west_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["west_0"])]
	_tl_force_green(node, west_group)
	var west_lane: Array = []
	for offset in [430.0, 375.0, 320.0, 265.0]: west_lane.append(_spawn_road_car("car", offset, 1, 1.0, 0))
	var north_lane: Array = []
	for offset in [180.0, 125.0, 70.0]: north_lane.append(_spawn_road_car("car", offset, 1, 1.0, 1))
	var queues: Array = [west_lane, north_lane]
	var order: Array = [[], []]
	var was_turning: Dictionary = {}
	var seen_turning: Dictionary = {}
	var violations := 0
	var safe := true
	for i in 60 * 45:
		safe = _advance_cars(1.0 / 60) and safe
		for q in queues.size():
			for c in queues[q].size():
				var car = queues[q][c]
				var turning_now: bool = not car.turn.is_empty()
				if turning_now and not was_turning.get(car, false) and not seen_turning.has(car):
					seen_turning[car] = true
					order[q].append(c)
				was_turning[car] = turning_now
				if car.turn.is_empty() and car.edge >= 0:
					var aspect: int = _world._traffic.signal_aspect(node, _tl_car_arm(car, node))
					if aspect == TrafficLights.ASPECT_RED or aspect == TrafficLights.ASPECT_RED_YELLOW:
						var trim: float = _world._traffic._trim(car.edge, node)
						if car.progress > float(_world._roads.network.edges[car.edge].length) - trim + 0.01: violations += 1
		if order[0].size() == 4 and order[1].size() == 3: break
	_check(safe, "Queued traffic keeps physical clearance")
	_check(violations == 0, "Queued cars never cross the stop line on red")
	_check(order[0] == [0, 1, 2, 3], "West queue discharges in arrival order")
	_check(order[1] == [0, 1, 2], "North queue discharges in arrival order")


func _tl_asymmetric() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var center := Vector2(640, 360)
	var arms := _junction_arms(center)
	var west_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["west_0"])]
	_tl_force_green(node, west_group)
	for offset in [430.0, 310.0, 190.0, 70.0]:
		var streamer = _spawn_road_car("car", offset, 1, 1.0, 0)
		_tl_choice_for(streamer, node, arms["east_0"])
	var north = _spawn_road_car("car", 180.0, 1, 1.0, 1)
	_tl_choice_for(north, node, arms["south_1"])
	var north_arm := _tl_arm_of_edge(node, arms["north_1"])
	var green_at := -1.0
	var turn_at := -1.0
	var safe := true
	for i in 60 * 30:
		safe = _advance_cars(1.0 / 60) and safe
		var t := i / 60.0
		if green_at < 0.0 and _world._traffic.signal_aspect(node, north_arm) == TrafficLights.ASPECT_GREEN: green_at = t
		if turn_at < 0.0 and not north.turn.is_empty(): turn_at = t
		if turn_at >= 0.0: break
	var bound := TrafficLights.MAX_GREEN + TrafficLights.YELLOW_TIME + TrafficLights.ALL_RED_MIN + TrafficLights.RED_YELLOW_TIME + 1.0
	_check(safe, "Asymmetric traffic keeps physical clearance")
	_check(green_at >= 0.0 and green_at <= bound, "A single side car gets green within the bound (at %.1f s, bound %.1f s)" % [green_at, bound])
	_check(turn_at >= 0.0 and turn_at <= green_at + 8.0, "The waiting side car then drives through")


func _tl_left_turn() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var arms := _junction_arms(Vector2(640, 360))
	var east = _spawn_road_car("car", 570.0, -1, 1.0, 0)
	_tl_choice_for(east, node, arms["west_0"])
	var west = _spawn_road_car("car", 430.0, 1, 1.0, 0)
	_tl_choice_for(west, node, arms["north_1"])
	var east_start := -1
	var east_end := -1
	var west_start := -1
	var west_min_y := INF
	var safe := true
	for i in 60 * 35:
		safe = _advance_cars(1.0 / 60) and safe
		if east_start < 0 and not east.turn.is_empty(): east_start = i
		elif east_start >= 0 and east_end < 0 and east.turn.is_empty(): east_end = i
		if west_start < 0 and not west.turn.is_empty(): west_start = i
		west_min_y = minf(west_min_y, west.position.y)
		if west_start >= 0 and west.position.y < 250.0: break
	_check(safe, "Left-turn traffic keeps physical clearance")
	_check(east_start >= 0 and east_end >= 0, "The oncoming straight car passes first")
	_check(west_start > east_end, "The left-turning car yields to oncoming green traffic (starts at %d, oncoming clears at %d)" % [west_start, east_end])
	_check(west_min_y < 250.0, "The left-turning car completes its turn north")


## A left-turner facing a sustained stream of oncoming straight cars on
## green must not starve: after the patience wait it becomes the
## oncoming junction's left-turn winner and turns, while the stream
## still has cars to come. (With the signal answer read back into the
## winner pick, the winner could never be assigned before the yellow
## reset the wait, and the turner starved across cycles.)
func _tl_left_stream() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var center := Vector2(640, 360)
	var arms := _junction_arms(center)
	var west_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["west_0"])]
	_tl_force_green(node, west_group)
	var stream: Array = []
	for offset in [590.0, 690.0, 790.0, 890.0, 990.0]:
		var streamer = _spawn_road_car("car", offset, -1, 1.0, 0)
		_tl_choice_for(streamer, node, arms["west_0"])
		stream.append(streamer)
	# The turner starts far enough back that the stream's leader is
	# already coming towards it when it first reaches the junction's
	# judgement reach, so it gives way (and counts its wait) instead of
	# reserving the junction before any oncoming car is near.
	var west = _spawn_road_car("car", 300.0, 1, 1.0, 0)
	_tl_choice_for(west, node, arms["north_1"])
	var winner_seen := false
	var winner_at := -1.0
	var passed_count := 0
	var passed_flags: Dictionary = {}
	var west_min_y := INF
	var safe := true
	for i in 60 * 35:
		safe = _advance_cars(1.0 / 60) and safe
		for index in stream.size():
			if not passed_flags.get(index, false) and stream[index].position.distance_to(center) < 60.0:
				passed_flags[index] = true
				passed_count += 1
		if not winner_seen and passed_count < stream.size() and _world._traffic._left_turn_winner(node) == west:
			winner_seen = true
			winner_at = float(i + 1) / 60.0
		west_min_y = minf(west_min_y, west.position.y)
		if not west.turn.is_empty() and west.position.y < 250.0: break
	_check(safe, "Sustained-stream left turn keeps physical clearance")
	_check(winner_seen and winner_at <= TrafficLights.MAX_GREEN + TrafficLights.YELLOW_TIME + TrafficLights.ALL_RED_MIN + TrafficLights.RED_YELLOW_TIME + 1.0, "The left-turner becomes the left-turn winner while the opposing stream is still coming (at %.2f s)" % winner_at)
	_check(west_min_y < 250.0, "The sustained-stream left-turner completes its turn north without starving")


func _tl_bus() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var arms := _junction_arms(Vector2(640, 360))
	var west_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["west_0"])]
	_tl_force_green(node, west_group)
	var bus = _spawn_road_car("bus", 170.0, 1, 1.0, 1)
	_spawn_road_car("car", 430.0, 1, 1.0, 0)
	var violations := 0
	var waited_at_red := false
	var turned := false
	var max_y := -INF
	var safe := true
	for i in 60 * 35:
		safe = _advance_cars(1.0 / 60) and safe
		turned = turned or not bus.turn.is_empty()
		max_y = maxf(max_y, bus.position.y)
		if bus.turn.is_empty() and bus.edge >= 0:
			var aspect: int = _world._traffic.signal_aspect(node, _tl_car_arm(bus, node))
			var trim: float = _world._traffic._trim(bus.edge, node)
			var stop: float = float(_world._roads.network.edges[bus.edge].length) - trim
			if aspect == TrafficLights.ASPECT_RED and bus.progress > stop + 0.01: violations += 1
			if aspect == TrafficLights.ASPECT_RED and bus.speed < 0.5 and bus.progress <= stop + 1.0: waited_at_red = true
		if turned and bus.turn.is_empty() and bus.position.y > 480.0: break
	_check(safe, "Bus traffic keeps physical clearance")
	_check(violations == 0, "The bus never crosses the stop line on red")
	_check(waited_at_red, "The bus stops cleanly behind the stop line on red")
	_check(turned and max_y > 480.0, "The bus clears the junction on its green")


func _tl_mid_turn() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var arms := _junction_arms(Vector2(640, 360))
	var west_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["west_0"])]
	var north_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["north_1"])]
	_tl_force_green(node, west_group)
	var west = _spawn_road_car("car", 452.0, 1, 1.0, 0)
	var north = _spawn_road_car("car", 180.0, 1, 1.0, 1)
	var safe := true
	for i in 60 * 5:
		safe = _advance_cars(1.0 / 60) and safe
		if not west.turn.is_empty(): break
	_check(not west.turn.is_empty(), "The west car entered its turn on green")
	# The signal changes under the turning car: it must finish, unstopped,
	# and the conflicting side must not be prepared until it has cleared.
	var st: Dictionary = _world._traffic._signal_states[node]
	st.state = TrafficLights.STATE_YELLOW
	st.next_phase = north_group
	st.elapsed = TrafficLights.YELLOW_TIME - 0.05
	var north_arm := _tl_arm_of_edge(node, arms["north_1"])
	var previous_distance: float = west.turn.distance
	var stalled := 0
	var prepared_early := false
	var west_done := -1
	var north_green_at := -1.0
	for i in 60 * 20:
		safe = _advance_cars(1.0 / 60) and safe
		if not west.turn.is_empty():
			if float(west.turn.distance) <= previous_distance: stalled += 1
			previous_distance = float(west.turn.distance)
			var aspect: int = _world._traffic.signal_aspect(node, north_arm)
			if aspect == TrafficLights.ASPECT_RED_YELLOW or aspect == TrafficLights.ASPECT_GREEN: prepared_early = true
		elif west_done < 0:
			west_done = i
		var current: Dictionary = _world._traffic.signal_state(node)
		if current.state == TrafficLights.STATE_GREEN and current.phase == north_group:
			north_green_at = i / 60.0
			break
	_check(safe, "Mid-turn traffic keeps physical clearance")
	_check(stalled == 0, "The turning car never stops in the middle of the junction")
	_check(not prepared_early, "All-red waits until the turning car clears")
	_check(west_done >= 0 and north_green_at >= 0.0, "The conflicting side gets green after the clear")


func _tl_blocked_exit() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var arms := _junction_arms(Vector2(640, 360))
	var west_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["west_0"])]
	_tl_force_green(node, west_group)
	# Every exit lane is held by a stopped car just beyond the junction.
	var east_block = _spawn_road_car("car", 565.0, 1, 1.0, 0)
	east_block.stopped = true
	var north_block = _spawn_road_car("car", 185.0, -1, 1.0, 1)
	north_block.stopped = true
	var south_block = _spawn_road_car("car", 315.0, 1, 1.0, 1)
	south_block.stopped = true
	var west = _spawn_road_car("car", 430.0, 1, 1.0, 0)
	_tl_choice_for(west, node, arms["east_0"])
	var entered := false
	var waited := false
	var safe := true
	var stop_line: float = float(_world._roads.network.edges[west.edge].length) - _world._traffic._trim(west.edge, node)
	for i in 60 * 8:
		safe = _advance_cars(1.0 / 60) and safe
		entered = entered or not west.turn.is_empty()
		waited = waited or (west.turn.is_empty() and west.progress >= stop_line - 1.0)
	_check(safe, "Blocked-exit traffic keeps physical clearance")
	_check(not entered, "On green the car does not enter while its exit lanes are blocked")
	_check(waited, "The car holds at the line behind the blocked exits")
	east_block.stopped = false
	north_block.stopped = false
	south_block.stopped = false
	var went := false
	for i in 60 * 12:
		safe = _advance_cars(1.0 / 60) and safe
		went = went or not west.turn.is_empty()
		if went: break
	_check(went, "The car enters once the exits are free again")


func _tl_pause() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var west = _spawn_road_car("car", 430.0, 1, 1.0, 0)
	var north = _spawn_road_car("car", 180.0, 1, 1.0, 1)
	_advance_cars(3)
	var before: Dictionary = _world._traffic.signal_state(node)
	var revision: int = _world.world_state.traffic_light_revision
	var positions: Array = [west.position, north.position]
	_world.set_simulation_paused(true)
	for i in 120: _world._traffic.step(1.0 / 60)
	_check(_world._traffic.signal_state(node) == before, "Paused traffic lights freeze their timers and aspects")
	_check(_world.world_state.traffic_light_revision == revision, "Paused traffic lights never bump the revision")
	_check([west.position, north.position] == positions, "Paused cars do not move")
	_world.set_simulation_paused(false)


## Demand is evaluated only inside the green window (from
## MIN_GREEN - GAP_SWITCH minus a margin): a conflicting arrival inside
## the window still takes the green at MIN_GREEN, and a pedestrian
## waiting alone still switches the phase away. Ignoring demand in the
## window leaves the late car at red and starves the pedestrian. An
## out-of-range phase is clamped and the correction republished.
func _tl_demand_window() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var arms := _junction_arms(Vector2(640, 360))
	var west_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["west_0"])]
	var conflict_group: int = _world._roads.signal_nodes[node].groups.size() - 1 - west_group
	_tl_force_green(node, _world._roads.signal_nodes[node].groups.size() - 1)
	_world._traffic._signal_states[node].phase = 99
	_advance_cars(1.0 / 60)
	_check(int(_world.world_state.traffic_light_aspects[node].phase) == 0, "An out-of-range phase is clamped to 0 and republished (published %d)" % int(_world.world_state.traffic_light_aspects[node].phase))
	_tl_force_green(node, west_group)
	var safe := true
	var pre_arrival: float = TrafficLights.MIN_GREEN - 0.5
	for i in roundi(pre_arrival * 60):
		safe = _advance_cars(1.0 / 60) and safe
	# The empty green is already inside the demand window when the
	# conflicting car arrives; it calls for green at once.
	var north = _spawn_road_car("car", 150.0, 1, 1.0, 1)
	_tl_choice_for(north, node, arms["south_1"])
	var yellow_at := -1.0
	var green_at := -1.0
	var passed := false
	for i in 60 * 14:
		safe = _advance_cars(1.0 / 60) and safe
		var st: Dictionary = _world._traffic.signal_state(node)
		var t := pre_arrival + float(i + 1) / 60.0
		if yellow_at < 0.0 and st.state == TrafficLights.STATE_YELLOW:
			yellow_at = t
			_check(int(st.next_phase) == conflict_group, "The late arrival's group is prepared next (next phase %d)" % int(st.next_phase))
		if green_at < 0.0 and st.state == TrafficLights.STATE_GREEN and int(st.phase) == conflict_group:
			green_at = t
		if north.position.distance_to(Vector2(640, 360)) < 60.0:
			passed = true
		if green_at >= 0.0 and passed:
			break
	_check(safe, "Late-arrival traffic keeps physical clearance")
	_check(yellow_at >= TrafficLights.MIN_GREEN - 0.05 and yellow_at <= TrafficLights.MIN_GREEN + 0.35, "A conflicting arrival inside the demand window takes the green at MIN_GREEN (yellow at %.2f s)" % yellow_at)
	_check(green_at >= 0.0 and passed, "The late conflicting car gets its green and passes the junction")
	# A pedestrian waiting alone, with no vehicle demanding the
	# conflicting phase, still switches the phase away: only the
	# pedestrian demand can do it, so ignoring it in the window leaves
	# the phase where it is. (The continuous-stream case is covered by
	# _tl_ped_starvation.)
	var ped_node := await _tl_ped_scene()
	_tl_ped_west_zebra()
	var link: Dictionary = _world._roads.ped_signal_by_crossing[0]
	var own: int = link.group
	_tl_ped_force(ped_node, TrafficLights.STATE_GREEN, own, own)
	_world._walkways.pedestrian_signal_wait(Vector2(540, 320), Vector2(540, 470))
	_check(_world._traffic._ped_demand.get(ped_node, {}).has(own), "Waiting at the red pedestrian signal registers pedestrian demand")
	var ped_green_at := -1.0
	for i in 60 * 16:
		if i % 9 == 0:
			_world._walkways.pedestrian_signal_wait(Vector2(540, 320), Vector2(540, 470))
		_advance_cars(1.0 / 60)
		var st2: Dictionary = _world._traffic.signal_state(ped_node)
		if st2.state == TrafficLights.STATE_GREEN and int(st2.phase) != own:
			ped_green_at = float(i + 1) / 60.0
			break
	var bound := TrafficLights.MIN_GREEN + TrafficLights.YELLOW_TIME + TrafficLights.ALL_RED_MIN + TrafficLights.RED_YELLOW_TIME + 1.0
	_check(ped_green_at >= 0.0 and ped_green_at <= bound, "A lone waiting pedestrian switches the phase within the bound (at %.1f s, bound %.1f s)" % [ped_green_at, bound])
	_check(_world._traffic.pedestrian_signal_green(0) and _world.world_state.traffic_light_aspects[ped_node].ped_green.get(0, false), "After the switch the published pedestrian signal is green")


## One deterministic signalized run: the phase trace and final positions.
func _tl_trace() -> Array:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var cars: Array = [
		_spawn_road_car("car", 430.0, 1, 1.0, 0),
		_spawn_road_car("car", 570.0, -1, 1.0, 0),
		_spawn_road_car("car", 180.0, 1, 1.0, 1),
		_spawn_road_car("car", 320.0, -1, 1.0, 1),
	]
	for car in cars: car.choice = 7
	var trace: Array = []
	var last := Vector2i(-1, -1)
	for i in 60 * 20:
		_world._traffic.step(1.0 / 60)
		var st: Dictionary = _world._traffic.signal_state(node)
		var key := Vector2i(st.phase, st.state)
		if key != last:
			trace.append([i, st.phase, st.state])
			last = key
	for car in cars: trace.append(car.position)
	return trace


func _tl_exclusion() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	var center := Vector2(640, 360)
	var arms := _junction_arms(center)
	var west_edge: int = arms["west_0"]
	_check(_world._traffic._trim(west_edge, node) == Main.RoadTraffic.JUNCTION_APPROACH, "An unsignalized junction keeps the usual trim")
	_check(_world._roads.apply_sign(node, "main"), "A main sign places on the junction")
	var placed: Dictionary = _world._roads.apply_traffic_light(node)
	_check(placed.changed and _world._roads.sign_nodes.is_empty() and _world._roads.signs.is_empty() and _world._roads.signal_nodes.has(node), "Placing traffic lights removes the signs of the junction")
	_check(_world._traffic._trim(west_edge, node) == Main.RoadTraffic.SIGNAL_APPROACH, "A signalized junction raises the waiting line")
	_check(_world._roads.apply_traffic_light(node).reason == "already_present", "Placing twice reports already present")
	_check(_world._roads.apply_sign(node, "stop") and not _world._roads.signal_nodes.has(node) and _world._roads.sign_nodes.has(node), "Placing a sign removes the traffic lights")
	_check(_world._roads.traffic_lights.is_empty() and _world.world_state.traffic_light_aspects.is_empty(), "Removing the signals clears their records and live aspects")
	_check(_world._traffic._trim(west_edge, node) == Main.RoadTraffic.JUNCTION_APPROACH, "Erasing the signals restores the usual trim")
	_tl_signalize(node)
	_check(_world._roads.apply_sign(node, "erase") and _world._roads.sign_nodes.is_empty() and _world._roads.signal_nodes.is_empty(), "The sign eraser removes the traffic lights")
	_check(not _world._roads.apply_sign(node, "erase"), "Erasing an empty junction changes nothing")
	_tl_signalize(node)
	_check(_world._roads.apply_traffic_light(node, true).changed and _world._roads.signal_nodes.is_empty(), "The traffic light eraser restores the unsignalized junction")
	_check(not _world._roads.apply_traffic_light(node, true).changed, "Erasing absent traffic lights changes nothing")
	_check(_world._roads.apply_traffic_light(-1).reason == "not_junction", "No junction is rejected")
	var dead_end := -1
	for id in _world._roads.network.nodes.size():
		if _world._roads.network.nodes[id].position.distance_to(Vector2(140, 360)) < 0.5: dead_end = id
	_check(_world._roads.apply_traffic_light(dead_end).reason == "not_junction", "A dead end is rejected as no junction")
	_world._roads.traffic_lights = []
	for i in TrafficLights.MAX_TRAFFIC_LIGHTS: _world._roads.traffic_lights.append({"at": Vector2(9999.0 + i, 9999.0)})
	_check(_world._roads.apply_traffic_light(node).reason == "limit", "The world limit is reported")
	_world._roads.traffic_lights = []
	_world._roads.resolve_traffic_lights()
	# Supported junctions and rejection of a five-arm star.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1140, 360)]), PackedVector2Array([Vector2(400, 110), Vector2(400, 610)]), PackedVector2Array([Vector2(900, 110), Vector2(900, 610)])])
	var supported: PackedVector2Array = TrafficLights.supported_junctions(_world._roads.network)
	_check(supported.has(Vector2(400, 360)) and supported.has(Vector2(900, 360)), "Both T junctions are supported")
	await _fresh()
	_world._traffic.set_process(false)
	var star: Array = []
	for k in 5: star.append(PackedVector2Array([center, center + Vector2.from_angle(PI / 2.0 + TAU * k / 5.0) * 300.0]))
	_world._roads.replace(star)
	var star_node := _tl_node_at(center)
	_check(_world._roads.network.nodes[star_node].ports.size() == 5 and TrafficLights.validate_junction(_world._roads.network, star_node).reason == "too_many_arms", "A five-arm star is rejected as too many arms")
	_check(_world._roads.apply_traffic_light(star_node).reason == "too_many_arms", "Placing on a five-arm star is rejected")
	_check(TrafficLights.junction_at(_world._roads.network, center, 10.0) == star_node, "The star is still found as a junction")
	# A stem nearly parallel to a main arm is degenerate.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 360), Vector2(1140, 360)]), PackedVector2Array([center, center + Vector2.from_angle(-0.1745) * 300.0])])
	var bent_node := _tl_node_at(center)
	_check(TrafficLights.validate_junction(_world._roads.network, bent_node).reason == "degenerate", "Near-parallel arms are degenerate")
	_check(_world._roads.apply_traffic_light(bent_node).reason == "degenerate", "Placing on a degenerate junction is rejected")
	# Post marks: one per arm, slid clear of an acute neighbour.
	await _fresh()
	_world._traffic.set_process(false)
	var stem := Vector2.from_angle(-0.8727)
	_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1140, 360)]), PackedVector2Array([center, center + stem * 300.0]), PackedVector2Array([center, center + Vector2(0, 250)])])
	var mark_node := _tl_node_at(center)
	_tl_signalize(mark_node)
	var marks: Array = _world.world_state.traffic_light_marks
	var mark_info: Dictionary = _world._roads.signal_nodes[mark_node]
	_check(marks.size() == 4 and marks.all(func(mark): return mark.kind == "vehicle" and mark.group == mark_info.arm_group[mark.arm] and mark.node == mark_node), "One vehicle post mark per arm with its phase group")
	var mark_arms := _junction_arms(center)
	var east_arm := _tl_arm_of_edge(mark_node, mark_arms["east_0"])
	var east_mark: Dictionary = {}
	for mark in marks:
		if mark.arm == east_arm: east_mark = mark
	var rel: Vector2 = east_mark.position - center
	_check(rel.dot(Vector2.RIGHT) >= 70.0 and absf(rel.cross(stem)) >= TrafficLights.CLEAR_ROAD - 1.0, "The east post slides out along its arm, clear of the acute stem")
	_check(east_mark.facing.dot(Vector2.RIGHT) > 0.97, "The east post faces its approaching driver")
	# Signals follow their junction across small rebuild shifts, then drop.
	await _fresh()
	_world._traffic.set_process(false)
	_tl_signalize(_tl_crossroads(Vector2(640, 360)))
	_tl_crossroads(Vector2(650, 360))
	_check(_world._roads.signal_nodes.size() == 1 and _world._roads.traffic_lights.size() == 1 and _world._roads.traffic_lights[0].at == Vector2(650, 360), "A small junction shift re-anchors the signal")
	_tl_crossroads(Vector2(800, 360))
	_check(_world._roads.signal_nodes.is_empty() and _world._roads.traffic_lights.is_empty() and _world.world_state.traffic_light_marks.is_empty(), "A moved-away junction drops its signal cleanly")


## Stage B tap editing of the traffic light tool: hover preview, placement
## and rejection in one undo step each, sign replacement, the sign eraser,
## and preview clearing on tool switch.
func _traffic_light_editing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	_world._history.clear()
	_tool(Action.SIGNS)
	_tool(Action.TRAFFIC_LIGHT)
	await process_frame
	_check(_world._roads.traffic_lights_shown and not _world._roads.signs_shown, "With the traffic light tool the junctions are lit for signals, not for signs")
	_motion_world(Vector2(650, 350))
	_check(_world._roads.traffic_light_preview_node == _sign_node() and _world._roads.traffic_light_preview_marks.size() == 3, "Hovering a junction previews its three signal posts")
	_motion_world(Vector2(420, 350))
	_check(_world._roads.traffic_light_preview_node == -1 and _world._roads.traffic_light_preview_marks.is_empty(), "Hovering away from a junction clears the preview")
	_tap_world(Vector2(420, 350))
	_check(_world._roads.traffic_lights.is_empty() and _world._history.is_empty() and _world._roads._rejection_active and _world._toolbar._play_notice.visible, "A tap beside a junction lays no signals, pulses red and hints")
	_tap_world(Vector2(650, 350), true)
	_check(_world._roads.traffic_lights.size() == 1 and _world._roads.signal_nodes.has(_sign_node()) and _world._history.size() == 1 and _world.world_state.traffic_light_marks.size() == 3, "A touch on the junction lays its signals as one step")
	_check(_world._roads.traffic_light_preview_node == -1, "Placing clears the preview")
	_tap_world(Vector2(650, 350))
	_check(_world._roads.traffic_lights.size() == 1 and _world._history.size() == 1 and _world._roads._rejection_active, "A second tap on a signalized junction is rejected without a step")
	_world._undo_last_track()
	_check(_world._roads.traffic_lights.is_empty() and _world.world_state.traffic_light_marks.is_empty(), "Undo removes the signals")
	_world._redo_last_action()
	_check(_world._roads.signal_nodes.has(_sign_node()), "Redo lays them again")
	_tool(Action.SIGNS)
	_tool(Action.SIGN_MAIN)
	_tap_world(Vector2(650, 350))
	_check(_world._roads.sign_nodes.has(_sign_node()) and _world._roads.signal_nodes.is_empty() and _world._history.size() == 2, "A sign tap replaces the signals in one step")
	_world._undo_last_track()
	_check(_world._roads.signal_nodes.has(_sign_node()) and _world._roads.sign_nodes.is_empty(), "Undo brings the signals back instead of the sign")
	_world._redo_last_action()
	_tool(Action.SIGNS)
	_tool(Action.TRAFFIC_LIGHT)
	_tap_world(Vector2(650, 350))
	_check(_world._roads.signal_nodes.has(_sign_node()) and _world._roads.sign_nodes.is_empty(), "A traffic light tap replaces the sign")
	_tool(Action.SIGNS)
	_tool(Action.SIGN_ERASE)
	_tap_world(Vector2(650, 350))
	_check(_world._roads.traffic_lights.is_empty() and _world._roads.signal_nodes.is_empty(), "The sign eraser removes the traffic lights")
	_tool(Action.SIGNS)
	_tool(Action.TRAFFIC_LIGHT)
	_motion_world(Vector2(650, 350))
	_check(_world._roads.traffic_light_preview_node == _sign_node(), "Hover previews again with the traffic light tool")
	_tool(Action.HAND)
	await process_frame
	_check(not _world._roads.traffic_lights_shown and _world._roads.traffic_light_preview_node == -1, "Leaving the tool hides the spots and clears the preview")
	# A new world starts without traffic lights; undo brings them back.
	_world._roads.apply_traffic_light(_sign_node())
	_world._reset_world()
	_check(_world._roads.traffic_lights.is_empty() and _world.world_state.traffic_light_marks.is_empty(), "A new world has no traffic lights")
	_world._undo_last_track()
	_check(_world._roads.traffic_lights.size() == 1, "Undo of the new world returns the traffic lights")


## Where every sign and signal post of the world stands, as comparable values.
func _post_spots() -> Array:
	return (_world.world_state.road_sign_marks + _world.world_state.traffic_light_marks).map(func(mark): return [mark.kind, mark.position, mark.road, mark.offset, mark.side, mark.on_bridge])


## Distance of the nearest post to the deck centre line of any rail bridge.
func _post_rail_gap() -> float:
	var best := INF
	for bridge in _world._features.filter(func(feature): return feature.kind == "bridge") + _world._streams.bridges:
		var track = bridge.attached_track
		for mark in _world.world_state.road_sign_marks + _world.world_state.traffic_light_marks:
			var at: float = track.curve.get_closest_offset(track.to_local(mark.position))
			if absf(at - bridge.dock_offset) > bridge.half_length: continue
			best = minf(best, mark.position.distance_to(track.to_global(track.curve.sample_baked(at))))
	return best


func _post_track(from: Vector2, to: Vector2):
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(from)
	curve.add_point(to)
	track.use_curve(curve, false)
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	return track


## Posts slide clear of manual and stream-made rail bridges near a junction;
## the records and the rail piers stay as they were.
func _bridge_post_rail() -> void:
	const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
	var center := Vector2(640, 360)
	for stream_made in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		var node := _tl_crossroads(center)
		_world._roads.apply_sign(node, "main")
		var usual := _post_spots()
		var records: Array = _world._roads.signs.duplicate(true)
		var track = _post_track(center + Vector2(72, -300), center + Vector2(72, 300))
		if stream_made:
			_world._streams.replace([PackedVector2Array([center + Vector2(52, -90), center + Vector2(200, -90)])])
			_check(_world._streams.bridges.size() == 1 and _world._streams.bridges[0].attached_track == track, "A stream under the rail gives a stream-made rail bridge")
		else:
			var bridge := Main.RailFeature.new()
			bridge.world = _world
			bridge.kind = "bridge"
			bridge.creates_water = false
			bridge.attached_track = track
			bridge.dock_offset = 260.0
			bridge.half_length = 70.0
			_world.add_child(bridge)
			_world._features.append(bridge)
			_world._streams.refresh()
		var label := "stream-made" if stream_made else "manual"
		_check(_post_spots() != usual and _post_rail_gap() >= 37.9, "Sign posts slide clear of the %s rail bridge (gap %.1f)" % [label, _post_rail_gap()])
		_check(_world.world_state.road_sign_marks.all(func(mark): return mark.clear and mark.along <= 50.0 and mark.along >= 28.0), "Slid sign posts stay between the junction and their usual spot beside the %s rail bridge" % label)
		_check(_world._roads.signs == records, "A %s rail bridge never changes the saved sign records" % label)
		var state = _world.world_state
		var key := Infrastructure._configure_key(state.read_geometry(), state.read_crossings())
		_world._roads.apply_sign(node, "erase")
		_check(Infrastructure._configure_key(state.read_geometry(), state.read_crossings()) == key, "Rail piers and heights do not depend on the signs beside a %s bridge" % label)


## Water drawn over and removed around a signed and a signalized junction:
## records stay, posts follow, and Undo/Redo and a cancelled preview are exact.
func _bridge_post_water_edits() -> void:
	for signals in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		var center := Vector2(640, 360)
		var node := _tl_crossroads(center)
		if signals: _tl_signalize(node)
		else: _world._roads.apply_sign(node, "stop")
		var records: Array = (_world._roads.traffic_lights if signals else _world._roads.signs).duplicate(true)
		var dry := _post_spots()
		var label := "signalized" if signals else "signed"
		var stroke := PackedVector2Array([center + Vector2(34, -200), center + Vector2(34, 200)])
		_world._streams.set_preview(stroke)
		var wet := _post_spots()
		_check(wet != dry and (_world._roads.traffic_lights if signals else _world._roads.signs) == records, "A water preview moves the posts of the %s junction but not its record" % label)
		_world._streams.set_preview(PackedVector2Array())
		_check(_post_spots() == dry, "A cancelled water stroke restores the %s posts exactly" % label)
		_world._history.clear()
		_world._redo_stack.clear()
		_world.record_object_history = true
		_tool(Action.STREAM)
		_stroke([stroke[0], stroke[0].lerp(stroke[1], 0.5), stroke[1]])
		var built := _post_spots()
		_check(_world._streams.paths.size() == 1 and built != dry and (_world._roads.traffic_lights if signals else _world._roads.signs) == records
			and _world.world_state.road_sign_marks.size() + _world.world_state.traffic_light_marks.size() == 4, "A committed stream keeps every %s post and its record" % label)
		_check((_world.world_state.road_sign_marks + _world.world_state.traffic_light_marks).all(func(mark): return mark.on_bridge or not _world._streams.near_water(mark.position)), "No %s post stands in the water without a deck" % label)
		_world._undo_last_track()
		_check(_world._streams.paths.is_empty() and _post_spots() == dry, "Undo of the stream restores the %s posts" % label)
		_world._redo_last_action()
		_check(_post_spots() == built, "Redo of the stream moves the %s posts again" % label)
		if signals: _check(_world._traffic._signal_states.has(_tl_node_at(center)), "The live signal controller survives the water edits")


## Distance from `point` to the body of a bus whose middle follows `pose`.
func _bus_gap(point: Vector2, pose: Transform2D) -> float:
	var local := pose.affine_inverse() * point
	return Vector2(maxf(absf(local.x) - 29.0, 0.0), maxf(absf(local.y) - 13.25, 0.0)).length()


## Junctions on a lake deck and on a stream ramp: every post is visible from
## the stop line and no bus sweeping any turn touches it.
func _bridge_post_clearance() -> void:
	for layout in ["lake deck", "stream ramp"]:
		for signals in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			var center := Vector2(650, 360)
			if layout == "lake deck":
				_world._streams.lakes = [PackedVector2Array([Vector2(540, 250), Vector2(760, 250), Vector2(760, 470), Vector2(540, 470)])]
				_world._streams.refresh()
				_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1240, 360)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 660)])])
			else:
				center = Vector2(700, 360)
				_world._streams.replace([PackedVector2Array([Vector2(760, 0), Vector2(760, 720)])])
				_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1240, 360)]), PackedVector2Array([center, center + Vector2(0, 300)])])
			var node := _tl_node_at(center)
			if signals: _tl_signalize(node)
			else: _world._roads.apply_sign(node, "stop")
			_world._traffic.adopt_network()
			var marks: Array = _world.world_state.traffic_light_marks if signals else _world.world_state.road_sign_marks
			var ports: Array = _world._roads.network.nodes[node].ports
			var label := "%s %s" % [layout, "signals" if signals else "signs"]
			_check(marks.size() == ports.size() and marks.all(func(mark): return mark.clear) and marks.any(func(mark): return mark.on_bridge and mark.side == 33.0), "A new %s junction gets every post, deck posts just outside the guard rail" % label)
			_check(marks.all(func(mark): return mark.along <= (maxf(_world._traffic.stop_line_trim(mark.edge, node) - 16.0, 36.0) if signals else 50.0) + 0.01), "Every %s post is visible from its stop line" % label)
			var gap := INF
			var car := Main.RoadCar.new()
			car.kind = "bus"
			car.world = _world
			for incoming in ports:
				var network = _world._roads.network
				car.edge = incoming.edge
				car.direction = -incoming.direction
				car.road = network.edges[incoming.edge].road
				var trim: float = _world._traffic.stop_line_trim(incoming.edge, node)
				car.progress = network.edges[incoming.edge].length - trim
				for outgoing in ports:
					if outgoing == incoming: continue
					var points: PackedVector2Array = _world._traffic._plan(car, node, trim, -1, 1.0, outgoing).points
					for i in 41:
						var t := i / 40.0
						var at := points[0].bezier_interpolate(points[1], points[2], points[3], t)
						var heading := points[0].bezier_derivative(points[1], points[2], points[3], clampf(t, 0.02, 0.98))
						for mark in marks: gap = minf(gap, _bus_gap(mark.position, Transform2D(heading.angle(), at)))
					# The straight lanes before and after the turn.
					for s in range(0, 101, 4):
						for lane in [network.sample_lane(incoming.edge, -incoming.direction, network.edges[incoming.edge].length - s), network.sample_lane(outgoing.edge, outgoing.direction, s)]:
							for mark in marks: gap = minf(gap, _bus_gap(mark.position, Transform2D(lane.direction.angle(), lane.position)))
			car.free()
			# Half the post and its collar is just over 2 px.
			_check(gap >= 3.0, "A bus on every turn keeps clear of the %s posts (%.1f px)" % [label, gap])


## A junction on a deck with no room refuses new controls with a reason, while
## saved ones stay with a visible fallback.
func _bridge_post_room() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var center := Vector2(650, 360)
	var fork: Array = [PackedVector2Array([Vector2(140, 360), Vector2(1140, 360)]), PackedVector2Array([center, center + Vector2.from_angle(-0.6) * 300.0])]
	var lake := PackedVector2Array([Vector2(520, 200), Vector2(800, 200), Vector2(800, 440), Vector2(520, 440)])
	_world._streams.lakes = [lake]
	_world._streams.refresh()
	_world._roads.replace(fork)
	var node := _tl_node_at(center)
	_check(not _world._roads.apply_sign(node, "main") and _world._roads.sign_rejection == "no_room" and _world._roads.signs.is_empty(), "A sharp fork on a deck refuses new signs for lack of room")
	_tool(Action.SIGNS)
	_tool(Action.SIGN_MAIN)
	_tap_world(center)
	_check(_world._toolbar._play_notice.visible and _world._roads.signs.is_empty(), "A tap there explains the refusal")
	_world._streams.lakes = []
	_world._streams.refresh()
	_check(_world._roads.apply_sign(_tl_node_at(center), "main") and _world._roads.sign_rejection == "", "The same fork on dry ground takes signs")
	var records: Array = _world._roads.signs.duplicate(true)
	_world._streams.lakes = [lake]
	_world._streams.refresh()
	_check(_world._roads.signs == records and _world.world_state.road_sign_marks.size() == 3 and _world.world_state.road_sign_marks.any(func(mark): return not mark.clear), "Water under an existing signed fork keeps every post in a visible fallback")
	_check(_world._roads.apply_sign(_tl_node_at(center), "stop") and _world._roads.signs.size() == 1, "Saved signs on a deck can still be edited")


## Signals on a lake deck junction: with a rail bridge crossing beside one arm
## the hover already shows there is no room and the tap refuses with a reason;
## without it the preview shows exactly the posts the tap places.
func _bridge_post_deck_signals() -> void:
	var center := Vector2(650, 360)
	for blocked in [true, false]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._streams.lakes = [PackedVector2Array([Vector2(540, 250), Vector2(760, 250), Vector2(760, 470), Vector2(540, 470)])]
		_world._streams.refresh()
		_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1240, 360)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 660)])])
		if blocked:
			var bridge := Main.RailFeature.new()
			bridge.world = _world
			bridge.kind = "bridge"
			bridge.creates_water = false
			bridge.attached_track = _post_track(Vector2(716, 60), Vector2(716, 660))
			bridge.dock_offset = 300.0
			bridge.half_length = 70.0
			_world.add_child(bridge)
			_world._features.append(bridge)
			_world._streams.refresh()
		var node := _tl_node_at(center)
		_tool(Action.TRAFFIC_LIGHT)
		await process_frame
		_motion_world(center)
		var shown: Array = _world._roads.traffic_light_preview_marks.map(func(mark): return mark.position)
		if blocked:
			_check(_world._roads.traffic_light_preview_node == node and not _world._roads.traffic_light_preview_room and shown.is_empty(),
				"Hovering a deck junction with no room previews no posts and marks the spot")
			_tap_world(center)
			_check(_world._roads.signal_nodes.is_empty() and _world._roads.traffic_lights.is_empty() and _world._toolbar._play_notice.visible,
				"Tapping it refuses the signals with a notice")
			_check(_world._roads.apply_traffic_light(node).reason == "no_room" and not _world._roads.apply_sign(node, "main") and _world._roads.sign_rejection == "no_room",
				"Signals and signs are refused there for the same lack of room")
		else:
			_check(_world._roads.traffic_light_preview_room and shown.size() == 4, "Hovering a deck junction with room previews its four posts")
			_tap_world(center)
			var placed: Array = _world.world_state.traffic_light_marks.map(func(mark): return mark.position)
			_check(_world._roads.signal_nodes.has(node) and placed == shown and _world.world_state.traffic_light_marks.all(func(mark): return mark.clear and mark.on_bridge),
				"The tap places the signals exactly where the preview showed them")
		var at: Vector2 = _world._roads.network.nodes[node].position
		_tool(Action.SIGN_STOP)
		await process_frame
		_check(_world._roads.sign_spots().has(at) != blocked, "The sign tool lights a deck junction only where its signs fit (blocked: %s)" % blocked)
		_tool(Action.SIGN_ERASE)
		await process_frame
		_check(_world._roads.sign_spots().has(at), "The sign eraser lights every junction")


## A pedestrian post stands on the road frame at its own offset on a bend,
## across the seam of a loop and at an open end.
func _bridge_post_pedestrian_frames() -> void:
	const TrafficLights := preload("res://scripts/traffic_lights.gd")
	await _fresh()
	_world._traffic.set_process(false)
	var bend := PackedVector2Array()
	for angle in range(180, 361, 5): bend.append(Vector2(360, 420) + Vector2.from_angle(deg_to_rad(angle)) * 150.0)
	var loop := PackedVector2Array()
	for angle in range(0, 361, 10): loop.append(Vector2(900, 320) + Vector2.from_angle(deg_to_rad(angle % 360)) * 110.0)
	_world._roads.replace([bend, loop, PackedVector2Array([Vector2(140, 640), Vector2(600, 640)])])
	var network = _world._roads.network
	for case in [["bend", Vector2(360, 270), 0.0], ["loop seam", Vector2(1010, 320), -6.0], ["open end", Vector2(600, 640), -4.0]]:
		var road := -1
		for i in network.curves.size():
			if network.curves[i].get_closest_point(case[1]).distance_to(case[1]) < 3.0: road = i
		var curve: Curve2D = network.curves[road]
		var length := curve.get_baked_length()
		var at: float = length * 0.5 if case[0] == "bend" else (length + case[2] if case[0] == "loop seam" else curve.get_closest_offset(case[1]) + case[2])
		var crossing := {"point": curve.sample_baked(at), "road": road, "offset": at, "axis": curve.sample_baked_with_rotation(at).x, "half": 10.0, "stop_half": 12.0}
		var posts: Array = TrafficLights.marks(network, {}, {"by_crossing": {0: {"node": 0, "arm": 0, "group": 0, "crossing": crossing}}})
		var expected: float = fposmod(at + 16.0, length) if case[0] == "loop seam" else minf(at + 16.0, length)
		var frame := curve.sample_baked_with_rotation(expected)
		var good := posts.size() == 2
		for mark in posts:
			var beside: Vector2 = mark.position - frame.origin
			good = good and absf(mark.offset - expected) < 0.01 and absf(beside.length() - 33.0) < 0.05 and absf(beside.dot(frame.x.normalized())) < 0.05 \
				and mark.facing.distance_to(-beside.normalized()) < 0.01
		_check(good and posts[0].position.distance_to(posts[1].position) > 60.0, "Pedestrian posts stand square to the road at their own offset on the %s" % case[0])


## Stage B road-edit lifecycle: arms added or removed under a committed
## signal upgrade, downgrade or drop it on commit; a cancelled road preview
## stroke keeps it.
func _traffic_light_lifecycle() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	_tl_signalize(_sign_node())
	_world._roads.replace(_sign_layout("X"))
	_check(_world._roads.signal_nodes.has(_sign_node()) and _world._roads.traffic_lights.size() == 1 and _world.world_state.traffic_light_marks.size() == 4, "Adding a fourth arm upgrades a signalized T junction to a signalized X")
	_world._roads.replace(_sign_layout("T"))
	_check(_world._roads.signal_nodes.has(_sign_node()) and _world._roads.traffic_lights.size() == 1 and _world.world_state.traffic_light_marks.size() == 3, "Removing an arm downgrades a signalized X junction to a signalized T")
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	_check(_world._roads.traffic_lights.is_empty() and _world._roads.signal_nodes.is_empty() and _world.world_state.traffic_light_marks.is_empty(), "Losing the third arm drops the traffic lights")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	_tl_signalize(_sign_node())
	var center := Vector2(650, 350)
	var star: Array = []
	for k in 5: star.append(PackedVector2Array([center, center + Vector2.from_angle(PI / 2.0 + TAU * k / 5.0) * 300.0]))
	_world._roads.replace(star)
	_check(_world._roads.traffic_lights.is_empty() and _world._roads.signal_nodes.is_empty() and _world.world_state.traffic_light_marks.is_empty(), "Adding a fifth arm drops the traffic lights on commit")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var node := _sign_node()
	_tl_signalize(node)
	_tool(Action.ROADS)
	_tool(Action.ROAD_ERASE)
	_mouse(true, _screen(Vector2(600, 395)))
	var motion := InputEventMouseMotion.new()
	motion.position = _screen(Vector2(700, 395))
	root.push_input(motion, true)
	_world._cancel_interaction()
	_world._clear_press()
	_check(_world._roads.traffic_lights.size() == 1 and _world._roads.signal_nodes.has(node) and _world.world_state.traffic_light_marks.size() == 3, "A cancelled road preview keeps the committed traffic lights")


## Stage B overlay: signals draw on their own layer above the roads and
## below the cars; aspect changes, winter and night redraw only it, and the
## rejection timer runs only while fading.
func _traffic_light_overlay() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	var overlay: Node2D = _world._roads._signal_overlay
	_check(overlay != null and overlay.get_parent() == _world._roads and not overlay.z_as_relative and overlay.z_index == 0, "Signals draw on their own overlay above the roads and below the cars")
	var draws := {"roads": 0, "overlay": 0}
	_world._roads.draw.connect(func(): draws.roads += 1)
	overlay.draw.connect(func(): draws.overlay += 1)
	await process_frame
	await process_frame
	draws.roads = 0
	draws.overlay = 0
	_world._roads.refresh_signal_visuals()
	await process_frame
	await process_frame
	_check(draws.overlay > 0 and draws.roads == 0, "A signal refresh redraws only the overlay, never the roads")
	# Live aspect changes while cars demand both phases redraw the overlay alone.
	var west = _spawn_road_car("car", 430.0, 1, 1.0, 0)
	var north = _spawn_road_car("car", 180.0, 1, 1.0, 1)
	_aim(west, SIGN_EAST)
	_aim(north, SIGN_SOUTH)
	draws.roads = 0
	draws.overlay = 0
	var revision: int = _world.world_state.traffic_light_revision
	for second in 40:
		_advance_cars(1.0)
		await process_frame
		if _world.world_state.traffic_light_revision != revision: break
	_check(_world.world_state.traffic_light_revision != revision and draws.overlay > 0 and draws.roads == 0, "Advancing aspects redraw the overlay without redrawing the roads")
	var seen: int = draws.overlay
	_world._set_season("winter")
	await process_frame
	await process_frame
	_check(draws.overlay > seen, "Winter redraws the signals with their snow caps")
	seen = draws.overlay
	_world._set_day_phase("night")
	await process_frame
	await process_frame
	_check(draws.overlay > seen and _world.world_state.lights_on, "Night redraws the signals with their halo")
	_world._roads.show_traffic_light_rejection(Vector2(640, 360))
	_check(_world._roads._rejection_active and _world._roads.is_processing(), "The rejection pulse runs its timer only while fading")
	_world._roads._process(1.0)
	_check(not _world._roads._rejection_active and not _world._roads.is_processing(), "The rejection timer stops after the pulse faded")


## Stage D: pedestrian traffic lights at existing zebras of signalized
## junctions — linking, phasing, waiting, vehicle safety and the
## unchanged unsignalized crossings.
func _traffic_light_pedestrians() -> void:
	await _tl_ped_marks()
	await _tl_ped_phasing()
	await _tl_ped_waiting()
	await _tl_ped_on_zebra()
	await _tl_ped_starvation()
	await _tl_ped_turning()
	await _tl_ped_unsignalized()


## A signalized (or plain) crossroads at (640, 360); returns its node.
func _tl_ped_scene(signalized := true) -> int:
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	if signalized: _tl_signalize(node)
	else: _world._traffic.adopt_network()
	return node


## The west-arm zebra: a footpath across the horizontal road at x=540,
## 100 px from the junction centre (zebras sit at least 74 px out).
func _tl_ped_west_zebra() -> void:
	_world._walkways.replace([PackedVector2Array([Vector2(540, 260), Vector2(540, 460)])])


## Puts a junction controller onto a known state (test-only shortcut) and
## publishes it, like _tl_force_green but for every state.
func _tl_ped_force(node: int, state: int, phase: int, next_phase: int) -> void:
	var st: Dictionary = _world._traffic._signal_states[node]
	st.phase = phase
	st.next_phase = next_phase
	st.state = state
	st.elapsed = 0.0
	st.conflict_wait = 0.0
	if _world._traffic._publish_signal(node): _world.world_state.traffic_light_revision += 1


## A walking figure (not yet walking) standing at `at` in the cargo layer.
func _tl_ped_figure(at: Vector2) -> Node2D:
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	_world._cargo_layer.add_child(walker)
	walker.place(_world._cargo_layer, at, false)
	_world._cargo.append(walker)
	walker.walk_goal = {"node": null, "slot": "door"}
	return walker


## The figure walking towards `target` for a long time (so it stays
## "moving" while the traffic steps run synchronously).
func _tl_ped_walking_figure(at: Vector2, target: Vector2) -> Node2D:
	var walker := _tl_ped_figure(at)
	walker.walk_to(target, 30.0)
	_world._walks._walkers.append(walker)
	return walker


func _tl_ped_marks() -> void:
	var node := await _tl_ped_scene()
	var marks0: Array = _world.world_state.traffic_light_marks
	_check(marks0.size() == 4 and marks0.all(func(mark): return mark.kind == "vehicle") and _world._roads.ped_signal_by_crossing.is_empty() and _world._walkways.pedestrian_crossings.roads.is_empty(), "A signalized junction without sidewalks gets no pedestrian marks and no crossings are created")
	var revision: int = _world.world_state.traffic_light_revision
	_tl_ped_west_zebra()
	_check(_world._walkways.pedestrian_crossings.roads.size() == 1 and _world._roads.ped_signal_by_crossing.size() == 1 and _world._roads.ped_signal_by_node.get(node, []).size() == 1, "An existing zebra near the signalized junction links to it")
	var link: Dictionary = _world._roads.ped_signal_by_crossing[0]
	var arms := _junction_arms(Vector2(640, 360))
	var west_arm := _tl_arm_of_edge(node, arms["west_0"])
	var info: Dictionary = _world._roads.signal_nodes[node]
	_check(link.node == node and link.arm == west_arm and link.group == info.arm_group[west_arm] and link.edge == arms["west_0"] and absf(link.dist_from_node - 100.0) < 2.0, "The link names the west arm, its phase group and the distance along the edge")
	var crossing: Dictionary = link.crossing
	var marks: Array = _world.world_state.traffic_light_marks
	var ped_marks: Array = marks.filter(func(mark): return mark.kind == "pedestrian")
	_check(marks.size() == 6 and marks.slice(0, 4).all(func(mark): return mark.kind == "vehicle") and ped_marks.size() == 2, "The linked zebra gets exactly two pedestrian marks after the vehicle marks")
	var ids_ok := true
	for i in marks.size(): ids_ok = ids_ok and int(marks[i].id) == i
	_check(ids_ok, "Mark ids stay sequential across vehicle and pedestrian posts")
	var north_ok := false
	var south_ok := false
	for mark in ped_marks:
		north_ok = north_ok or (absf(mark.position.y - (crossing.point.y - TrafficLights.PED_SIDE)) < 1.0 and mark.facing.y > 0.99 and mark.crossing_index == 0 and mark.node == node and mark.arm == west_arm and mark.group == link.group)
		south_ok = south_ok or (absf(mark.position.y - (crossing.point.y + TrafficLights.PED_SIDE)) < 1.0 and mark.facing.y < -0.99 and mark.crossing_index == 0)
	_check(north_ok and south_ok, "Pedestrian posts stand on both curbs facing the waiting pedestrians")
	_check(absf(ped_marks[0].position.x - (crossing.point.x + crossing.axis.x * (crossing.stop_half + 4.0))) < 1.0 and absf(ped_marks[0].position.x - crossing.point.x) >= crossing.half, "Pedestrian posts are shifted to the zebra's side edge, clear of the footpath")
	_check(_world.world_state.traffic_light_revision > revision and _world.world_state.traffic_light_aspects[node].ped_green.has(0), "Linking publishes the pedestrian green and bumps the revision")
	_world._walkways.replace([])
	_check(_world._roads.ped_signal_by_crossing.is_empty() and _world._roads.ped_signal_by_node.is_empty() and _world.world_state.traffic_light_marks.size() == 4 and _world.world_state.traffic_light_marks.all(func(mark): return mark.kind == "vehicle"), "Removing the footpath removes the pedestrian marks with no orphans")
	_tl_ped_west_zebra()
	_check(_world.world_state.traffic_light_marks.size() == 6 and _world._roads.ped_signal_by_crossing.size() == 1, "Adding the footpath back re-links the zebra cleanly")


func _tl_ped_phasing() -> void:
	var node := await _tl_ped_scene()
	_tl_ped_west_zebra()
	var link: Dictionary = _world._roads.ped_signal_by_crossing[0]
	var own: int = link.group
	var other: int = 1 - own
	_tl_ped_force(node, TrafficLights.STATE_GREEN, own, own)
	_check(not _world._traffic.pedestrian_signal_green(0) and not _world.world_state.traffic_light_aspects[node].ped_green[0], "Pedestrian signal is red during its own group's green")
	_tl_ped_force(node, TrafficLights.STATE_GREEN, other, other)
	_check(_world._traffic.pedestrian_signal_green(0) and _world.world_state.traffic_light_aspects[node].ped_green[0], "Pedestrian signal is green during a conflicting green")
	_tl_ped_force(node, TrafficLights.STATE_YELLOW, other, own)
	_check(not _world._traffic.pedestrian_signal_green(0), "Pedestrian signal turns red already on yellow")
	_tl_ped_force(node, TrafficLights.STATE_ALL_RED, other, own)
	_check(not _world._traffic.pedestrian_signal_green(0), "Pedestrian signal stays red through all-red")
	_tl_ped_force(node, TrafficLights.STATE_RED_YELLOW, other, own)
	_check(not _world._traffic.pedestrian_signal_green(0), "Pedestrian signal stays red through red+yellow")
	var revision: int = _world.world_state.traffic_light_revision
	_tl_ped_force(node, TrafficLights.STATE_RED_YELLOW, other, own)
	_check(_world.world_state.traffic_light_revision == revision, "Republishing the same state does not bump the revision")
	_check(_world._traffic.pedestrian_signal_green(99), "An unlinked crossing is never held back by a pedestrian signal")


func _tl_ped_waiting() -> void:
	var node := await _tl_ped_scene()
	_tl_ped_west_zebra()
	var link: Dictionary = _world._roads.ped_signal_by_crossing[0]
	var own: int = link.group
	var other: int = _world._roads.signal_nodes[node].groups.size() - 1 - own
	_tl_ped_force(node, TrafficLights.STATE_GREEN, own, own)
	_check(_world._walkways.pedestrian_signal_wait(Vector2(540, 320), Vector2(540, 470)), "A figure before a red pedestrian signal waits at the curb")
	_check(_world._traffic._ped_demand.get(node, {}).has(own), "Waiting registers pedestrian demand for the blocked group")
	_check(not _world._walkways.pedestrian_signal_wait(Vector2(540, 355), Vector2(540, 470)), "A figure already on the roadway finishes its crossing on red")
	_world._walks.set_process(false)
	var walker := _tl_ped_figure(Vector2(540, 320))
	_world._walks._step(walker, {}, [Vector2(540, 470)], 0)
	Support.advance_animations(self, 0.3)
	await process_frame
	Support.advance_animations(self, 0.3)
	_check(walker.position.y < 340.0, "The waiting figure stays calmly before the red pedestrian signal")
	_tl_ped_force(node, TrafficLights.STATE_GREEN, other, other)
	var crossed := false
	for i in 12:
		Support.advance_animations(self, 0.3)
		await process_frame
		if walker.position.y > 395.0:
			crossed = true
			break
	_check(crossed, "On pedestrian green the waiting figure crosses the zebra")


func _tl_ped_on_zebra() -> void:
	var node := await _tl_ped_scene()
	_tl_ped_west_zebra()
	var link: Dictionary = _world._roads.ped_signal_by_crossing[0]
	var own: int = link.group
	var other: int = _world._roads.signal_nodes[node].groups.size() - 1 - own
	var crossing: Dictionary = link.crossing
	_tl_ped_force(node, TrafficLights.STATE_GREEN, other, other)
	var walker := _tl_ped_walking_figure(Vector2(540, 360), Vector2(540, 470))
	_check(_world._walkways.occupied_road_crossings().size() == 1, "A figure on the zebra occupies it on pedestrian green")
	_tl_ped_force(node, TrafficLights.STATE_GREEN, own, own)
	_check(not _world._traffic.pedestrian_signal_green(0) and not _world._walkways.pedestrian_signal_wait(Vector2(540, 360), Vector2(540, 470)), "The light turns red under a figure already crossing, and the figure finishes")
	_check(_world._walkways.occupied_road_crossings().size() == 1, "A figure physically on the roadway still occupies the zebra on red")
	# A green vehicle approaching the occupied zebra yields before it.
	var car = _spawn_road_car("car", 200.0, 1, 1.0, 0)
	var safe := _advance_cars(6)
	_check(safe, "Traffic before the occupied zebra keeps physical clearance")
	_check(car.speed < 2.0 and car.position.x + car.body_half_length() <= crossing.point.x - crossing.stop_half + 2.0, "The approaching car brakes and waits before the zebra (nose %.0f, zebra %.0f)" % [car.position.x + car.body_half_length(), crossing.point.x - crossing.stop_half])
	# The same figure waiting legally at the curb on red holds no car.
	walker.place(_world._cargo_layer, Vector2(540, 328), false)
	walker.walk_goal = {"node": null, "slot": "door"}
	walker.walk_to(Vector2(540, 470), 30.0)
	_check(_world._walkways.occupied_road_crossings().is_empty(), "On red a figure waiting at the curb does not occupy the zebra")
	_tl_ped_force(node, TrafficLights.STATE_GREEN, other, other)
	_check(_world._walkways.occupied_road_crossings().size() == 1, "On green the waiting figure counts again, so turning cars yield")


## Anti-starvation: a continuous stream on the zebra's own arm with no
## vehicle on the cross arms still switches within MAX_GREEN's bound, and
## the red-aspect cars hold before the zebra while pedestrians cross.
func _tl_ped_starvation() -> void:
	var node := await _tl_ped_scene()
	_tl_ped_west_zebra()
	var link: Dictionary = _world._roads.ped_signal_by_crossing[0]
	var own: int = link.group
	_tl_ped_force(node, TrafficLights.STATE_GREEN, own, own)
	var stream: Array = []
	for offset in [60.0, 125.0, 190.0, 255.0, 320.0]:
		stream.append(_spawn_road_car("car", offset, 1, 1.0, 0))
	for offset in [940.0, 875.0, 810.0, 745.0, 680.0]:
		stream.append(_spawn_road_car("car", offset, -1, 1.0, 0))
	var ped_green_at := -1.0
	var passed := false
	var safe := true
	for i in 60 * 25:
		if i % 9 == 0: _world._walkways.pedestrian_signal_wait(Vector2(540, 320), Vector2(540, 470))
		safe = _advance_cars(1.0 / 60) and safe
		var st: Dictionary = _world._traffic.signal_state(node)
		if st.state == TrafficLights.STATE_GREEN and st.phase != own:
			ped_green_at = i / 60.0
			break
		for car in stream:
			if car.position.distance_to(Vector2(640, 360)) < 60.0: passed = true
	var bound := TrafficLights.MAX_GREEN + TrafficLights.YELLOW_TIME + TrafficLights.ALL_RED_MIN + TrafficLights.RED_YELLOW_TIME + 2.0
	_check(safe, "The continuous stream keeps physical clearance")
	_check(passed, "Stream cars flow through the junction on their green")
	_check(ped_green_at >= 0.0 and ped_green_at <= bound, "A waiting pedestrian switches the phase within the bound (at %.1f s, bound %.1f s)" % [ped_green_at, bound])
	_check(_world._traffic.pedestrian_signal_green(0), "After the switch the pedestrian signal is green")


## A car stopped on a red aspect holds before the linked zebra (not at
## the signal line beyond it), and its lane still calls for green.
func _tl_ped_red_stop() -> void:
	var node := await _tl_ped_scene()
	_tl_ped_west_zebra()
	var link: Dictionary = _world._roads.ped_signal_by_crossing[0]
	var own: int = link.group
	var other: int = _world._roads.signal_nodes[node].groups.size() - 1 - own
	var crossing: Dictionary = link.crossing
	_tl_ped_force(node, TrafficLights.STATE_GREEN, other, other)
	var car = _spawn_road_car("car", 200.0, 1, 1.0, 0)
	# Drive only until the car stands at the zebra, re-forcing the
	# conflicting green every half second so the red holds meanwhile.
	var safe := true
	for i in 60 * 6:
		if i % 30 == 0: _tl_ped_force(node, TrafficLights.STATE_GREEN, other, other)
		safe = _advance_cars(1.0 / 60) and safe
		if car.speed < 1.0 and car.position.x > crossing.point.x - crossing.stop_half - 40.0: break
	for i in 30: safe = _advance_cars(1.0 / 60) and safe
	_check(safe, "Red-stop traffic keeps physical clearance")
	_check(car.speed < 2.0 and car.position.x + car.body_half_length() <= crossing.point.x - crossing.stop_half + 2.0, "On red the car stops before the zebra, not beyond it at the signal line (nose %.0f)" % (car.position.x + car.body_half_length()))
	_check(_world._traffic._signal_demand(_world._roads.signal_nodes[node])[own], "A car held before the zebra still calls for green on its lane")


## A queue at a red linked zebra on a folded approach: the zebra holds the leader and
## the leader holds its follower, so neither runs out of patience. On green the queue
## drives on.
func _tl_ped_folded_zebra() -> void:
	var node := await _tl_ped_scene()
	_tl_ped_west_zebra()
	var link: Dictionary = _world._roads.ped_signal_by_crossing[0]
	var own: int = link.group
	var other: int = _world._roads.signal_nodes[node].groups.size() - 1 - own
	_tl_ped_force(node, TrafficLights.STATE_GREEN, other, other)
	var follower = _spawn_road_car("car", 275.0, 1, 1.0, 0)
	var leader = _spawn_road_car("car", 340.0, 1, 1.0, 0)
	var safe := true
	for i in 60 * 10:
		if i % 30 == 0: _tl_ped_force(node, TrafficLights.STATE_GREEN, other, other)
		safe = _advance_cars(1.0 / 60) and safe
		if i > 120 and leader.speed < 1.0 and follower.wait_seconds >= 2.0 and _world._traffic._ped_signal_limit(leader, true) >= 0.0 and _world._traffic._ped_signal_limit(leader, true) < 1.0: break
	for i in 30: safe = _advance_cars(1.0 / 60) and safe
	_check(safe, "Red-zebra queue keeps physical clearance")
	_check(_world._traffic._ped_signal_limit(leader, true) >= 0.0 and _world._traffic._ped_signal_limit(leader, true) < 1.0, "Leader stands at the linked zebra line on red (limit %.1f)" % _world._traffic._ped_signal_limit(leader, true))
	_check(not leader.impatient and not follower.impatient and _world._traffic.patience_count == 0, "Queue at the red zebra stays calm without becoming impatient (count %d)" % _world._traffic.patience_count)
	_tl_ped_force(node, TrafficLights.STATE_GREEN, own, own)
	var start_pos: Vector2 = leader.position
	var follower_start: Vector2 = follower.position
	safe = _advance_cars(10.0) and safe
	_check(safe, "Green-zebra recovery keeps physical clearance")
	_check(leader.position.distance_to(start_pos) > 100.0 and follower.position.distance_to(follower_start) > 100.0, "Leader and follower recover and drive on after green (moved %.0f / %.0f px)" % [leader.position.distance_to(start_pos), follower.position.distance_to(follower_start)])


func _tl_ped_turning() -> void:
	await _tl_ped_turning_one("car")
	await _tl_ped_turning_one("bus")
	await _tl_ped_red_stop()
	await _tl_ped_folded_zebra()


## A vehicle turning onto the south arm (zebra 80 px out) waits at the
## line while a figure is on its exit zebra, then goes once it clears.
func _tl_ped_turning_one(kind: String) -> void:
	var node := await _tl_ped_scene()
	_world._walkways.replace([PackedVector2Array([Vector2(540, 440), Vector2(740, 440)])])
	var link: Dictionary = _world._roads.ped_signal_by_crossing.get(0, {})
	_check(link.size() > 0 and absf(float(link.get("dist_from_node", -1.0)) - 80.0) < 2.0, "The exit-arm zebra links to the junction")
	var west_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, _junction_arms(Vector2(640, 360))["west_0"])]
	_tl_ped_force(node, TrafficLights.STATE_GREEN, west_group, west_group)
	var walker := _tl_ped_walking_figure(Vector2(640, 440), Vector2(760, 440))
	_check(_world._walkways.occupied_road_crossings().size() == 1, "The figure occupies the exit zebra")
	var arms := _junction_arms(Vector2(640, 360))
	# Every other exit is held by a stopped car, so only the south exit
	# could ever be taken (as in the blocked-exit check).
	var east_block = _spawn_road_car("car", 565.0, 1, 1.0, 0)
	east_block.stopped = true
	var north_block = _spawn_road_car("car", 185.0, -1, 1.0, 1)
	north_block.stopped = true
	var vehicle = _spawn_road_car(kind, 430.0, 1, 1.0, 0)
	_tl_choice_for(vehicle, node, arms["south_1"])
	var entered := false
	var safe := true
	for i in 60 * 6:
		safe = _advance_cars(1.0 / 60) and safe
		entered = entered or not vehicle.turn.is_empty()
	_check(safe, "The turning %s keeps physical clearance" % kind)
	_check(not entered and vehicle.position.y < 440.0, "The turning %s does not enter while its exit zebra is occupied" % kind)
	_check(not vehicle.plan.is_empty() and _world._traffic._turn_blocked(vehicle), "The %s's southbound plan is blocked by the occupied exit zebra" % kind)
	walker.place(_world._cargo_layer, Vector2(640, 580), false)
	_world._traffic._prepare_pedestrian_blocks()
	_check(not _world._traffic._turn_blocked(vehicle), "Once the pedestrian clears, the %s's southbound plan is free" % kind)
	var went := false
	for i in 60 * 10:
		safe = _advance_cars(1.0 / 60) and safe
		went = went or not vehicle.turn.is_empty()
		if went and vehicle.position.y > 470.0: break
	_check(safe and went and vehicle.position.y > 470.0, "Once the pedestrian clears, the %s turns onto the south arm" % kind)


## Unsignalized zebras behave exactly as before: no pedestrian signal
## waits, the curb counts as occupied, and cars yield.
func _tl_ped_unsignalized() -> void:
	await _tl_ped_scene(false)
	_tl_ped_west_zebra()
	var crossing: Dictionary = _world._walkways.pedestrian_crossings.roads[0]
	_check(_world._roads.signal_nodes.is_empty() and _world._roads.ped_signal_by_crossing.is_empty() and _world.world_state.traffic_light_marks.is_empty(), "An unsignalized junction gets no pedestrian signals")
	_tl_ped_walking_figure(Vector2(540, 328), Vector2(540, 470))
	_check(_world._walkways.occupied_road_crossings().size() == 1, "At an unsignalized zebra the figure at the curb still occupies it")
	_check(not _world._walkways.pedestrian_signal_wait(Vector2(540, 328), Vector2(540, 470)), "At an unsignalized zebra the figure never waits for a signal")
	var car = _spawn_road_car("car", 200.0, 1, 1.0, 0)
	var safe := _advance_cars(6)
	_check(safe and car.speed < 2.0 and car.position.x + car.body_half_length() <= crossing.point.x - crossing.stop_half + 2.0, "At an unsignalized zebra the car still yields before the stripes")


## Independent-review regressions (P1-1..P2-6): stopped mid-turn clearance,
## the railway trap, committed turning vehicles at zebras, skewed pairs,
## edit clearance, preview preservation, degenerate forks, the sign limit,
## unsignalized exits, yellow commitment and a heavy-traffic stress run.
func _traffic_light_review_fixes() -> void:
	await _tlr_stopped_mid_turn()
	await _tlr_rail_trap()
	await _tlr_rail_clearing()
	await _tlr_rail_zebra_clearing()
	await _tlr_rail_demand()
	await _tlr_rail_demand_same_edge()
	await _tlr_rail_demand_upstream()
	await _tlr_rail_demand_past_stopped()
	await _tlr_rail_exit_zebra()
	await _tlr_ped_committed()
	await _tlr_skewed_yield()
	await _tlr_edit_clearance()
	await _tlr_erase_cancel()
	await _tlr_erase_cancel_pending()
	await _tlr_fan_remap()
	await _tlr_fan_turn()
	await _tlr_razor_fork()
	await _tlr_max_signs()
	await _tlr_unsignalized_exit()
	await _tlr_yellow_commit()
	await _tlr_heavy_stress()


## P1-1: a manually stopped vehicle mid-turn does not hold its junction's
## all-red forever (the ALL_RED_MAX ceiling lets the cycle proceed while
## the stopped car still blocks every path), and a turn at one junction
## never holds the neighbouring junction's controller.
func _tlr_stopped_mid_turn() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([
		PackedVector2Array([Vector2(140, 360), Vector2(1140, 360)]),
		PackedVector2Array([Vector2(400, 110), Vector2(400, 610)]),
		PackedVector2Array([Vector2(880, 110), Vector2(880, 610)]),
	])
	var west_node: int = _junction_arms(Vector2(400, 360))["node"]
	var east_node: int = _junction_arms(Vector2(880, 360))["node"]
	_tl_signalize(west_node)
	_tl_signalize(east_node)
	var arms := _junction_arms(Vector2(400, 360))
	var west_group: int = _world._roads.signal_nodes[west_node].arm_group[_tl_arm_of_edge(west_node, arms["west_0"])]
	var other_group: int = _world._roads.signal_nodes[west_node].groups.size() - 1 - west_group
	_tl_force_green(west_node, west_group)
	var car = _spawn_road_car("car", 170.0, 1, 1.0, 0)
	_tl_choice_for(car, west_node, arms["east_0"])
	var safe := true
	for i in 60 * 6:
		safe = _advance_cars(1.0 / 60) and safe
		if not car.turn.is_empty(): break
	_check(safe and not car.turn.is_empty(), "P1-1: the car enters its turn at the first junction")
	_check(car.turn_node == west_node, "P1-1: the turning car remembers its junction node")
	_check(not _world._traffic._signal_junction_clear(west_node), "P1-1: a moving mid-turn car holds its own junction's all-red")
	_check(_world._traffic._signal_junction_clear(east_node), "P1-1: a turn at one junction does not hold the neighbouring controller")
	car.stopped = true
	_check(_world._traffic._signal_junction_clear(west_node), "P1-1: a manually stopped mid-turn car no longer holds all-red")
	var st: Dictionary = _world._traffic._signal_states[west_node]
	st.state = TrafficLights.STATE_ALL_RED
	st.next_phase = other_group
	st.elapsed = 0.0
	if _world._traffic._publish_signal(west_node): _world.world_state.traffic_light_revision += 1
	for i in 60 * 8:
		safe = _advance_cars(1.0 / 60) and safe
		if int(_world._traffic._signal_states[west_node].state) != TrafficLights.STATE_ALL_RED: break
	var after: Dictionary = _world._traffic.signal_state(west_node)
	_check(safe, "P1-1: stopped mid-turn traffic keeps physical clearance")
	_check(after.state != TrafficLights.STATE_ALL_RED and not car.turn.is_empty(), "P1-1: all-red ends within the ceiling (state %d) while the stopped car still sits mid-turn" % int(after.state))


## A signalized junction just beyond two railway crossings on the vertical
## road (x=600): the merged crossing block ends past the junction's stop
## line, so a red light there would trap a car on the rails. Returns the
## junction node, its arms dict and the crossing block of the vertical road.
func _tlr_rail_scene(rails := [300.0, 400.0]) -> Dictionary:
	await _fresh()
	_world._traffic.set_process(false)
	for y in rails: _stroke([Vector2(200, y), Vector2(1100, y)])
	_world._roads.replace([
		PackedVector2Array([Vector2(600, 100), Vector2(600, 700)]),
		PackedVector2Array([Vector2(200, 500), Vector2(1000, 500)]),
	])
	for crossing in _world._roads.crossings:
		crossing.feature.set_process(false)
		crossing.feature.barrier = 0
		crossing.feature.approaching = false
	var node: int = _junction_arms(Vector2(600, 500))["node"]
	_tl_signalize(node)
	var block: Dictionary = {}
	for candidate in _world._traffic._blocks:
		if int(candidate.road) == 0:
			block = candidate
			break
	return {"node": node, "arms": _junction_arms(Vector2(600, 500)), "block": block}


## P1-2 (entry side): on red, a car waits before the railway block when the
## gap between the block exit and the signal stop line cannot hold it
## clear of the rails; on green it drives through.
func _tlr_rail_trap() -> void:
	var scene: Dictionary = await _tlr_rail_scene()
	var node: int = scene.node
	var arms: Dictionary = scene.arms
	var block: Dictionary = scene.block
	_check(not block.is_empty(), "P1-2: the vertical road carries a railway crossing block")
	var info: Dictionary = _world._roads.signal_nodes[node]
	var south_arm := _tl_arm_of_edge(node, arms["north_0"])
	var south_group: int = info.arm_group[south_arm]
	var road_group: int = info.arm_group[_tl_arm_of_edge(node, arms["east_1"])]
	_tl_force_green(node, road_group)
	var car = _spawn_road_car("car", 40.0, 1, 1.0, 0)
	_tl_choice_for(car, node, arms["south_0"])
	_world._traffic._prepare_pedestrian_blocks()
	var exit_info: Dictionary = _world._traffic._signal_exit_info(block, 1)
	_check(not exit_info.is_empty() and _world._traffic._signal_traps(block, 1, car.body_half_length(), exit_info), "P1-2: the scene really traps")
	_check(_world._traffic._block_closed(block, 1, car), "P1-2: on red the block reads closed before the car reaches it")
	var safe := true
	for i in 60 * 5:
		if i % 30 == 0: _tl_force_green(node, road_group)
		safe = _advance_cars(1.0 / 60) and safe
	_check(safe, "P1-2: waiting before the rails keeps physical clearance")
	_check(not _world._traffic.on_crossing(car) and car.offset <= float(block.start) + 1.0, "P1-2: on red the car waits before the railway block (offset %.0f, block %.0f..%.0f)" % [car.offset, float(block.start), float(block.end)])
	_tl_force_green(node, south_group)
	_check(not _world._traffic._block_closed(block, 1, car), "P1-2: on green the block is open again")
	for i in 60 * 10:
		safe = _advance_cars(1.0 / 60) and safe
		if car.position.y > 560.0: break
	_check(safe and car.position.y > 560.0, "P1-2: on green the car crosses the rails and the junction")


## P1-2 (clearing side): a car already on the crossing at a red stop line
## inside the block calls for green even when stopped, is not held by the
## red, and clears off the rails once the junction is physically free.
func _tlr_rail_clearing() -> void:
	var scene: Dictionary = await _tlr_rail_scene()
	var node: int = scene.node
	var arms: Dictionary = scene.arms
	var block: Dictionary = scene.block
	var info: Dictionary = _world._roads.signal_nodes[node]
	var south_arm := _tl_arm_of_edge(node, arms["north_0"])
	var south_group: int = info.arm_group[south_arm]
	var road_group: int = info.arm_group[_tl_arm_of_edge(node, arms["east_1"])]
	_tl_force_green(node, road_group)
	var edge_id: int = arms["north_0"]
	var edge: Dictionary = _world._roads.network.edges[edge_id]
	var stop_offset: float = float(edge.end) - _world._traffic._trim(edge_id, node)
	var car = _spawn_road_car("car", stop_offset - 6.0, 1, 1.0, 0)
	_tl_choice_for(car, node, arms["south_0"])
	_check(_world._traffic.on_crossing(car), "P1-2: the placed car really stands on the crossing block")
	_check(_world._traffic._crossing_trap_at_line(car, node), "P1-2: its stop line would strand it on the rails")
	car.stopped = true
	_check(_world._traffic._lane_demand(car.edge * 2 + 1), "P1-2: a stopped car on the crossing still calls for green")
	car.stopped = false
	var hold: int = _world._traffic._signal_junction_state(car, true, node)
	_check(hold < _world._traffic.HOLD_GIVE_WAY, "P1-2: the red does not hold a car that must clear the rails (hold %d)" % hold)
	var safe := true
	var cleared := false
	for i in 60 * 8:
		safe = _advance_cars(1.0 / 60) and safe
		if not _world._traffic.on_crossing(car) and car.position.y > 500.0:
			cleared = true
			break
	_check(safe, "P1-2: clearing traffic keeps physical clearance")
	_check(cleared, "P1-2: the car clears off the rails through the junction on red (y %.0f)" % car.position.y)


## A railway crossing whose block ends between the stop line of a linked
## zebra and that of the junction: red arriving while a car or a bus is on
## the rails must not hold it at the zebra, unless somebody walks there.
## The car gets a slanted zebra, whose stop line lies farther back.
func _tlr_rail_zebra_clearing() -> void:
	for kind in ["car", "bus"]:
		for occupied in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_stroke([Vector2(200, 315), Vector2(1100, 315)])
			_world._roads.replace([
				PackedVector2Array([Vector2(600, 20), Vector2(600, 700)]),
				PackedVector2Array([Vector2(200, 500), Vector2(1000, 500)]),
			])
			for crossing in _world._roads.crossings:
				crossing.feature.set_process(false)
				crossing.feature.barrier = 0
				crossing.feature.approaching = false
			var footpath := PackedVector2Array([Vector2(500, 424), Vector2(700, 424)] if kind == "bus" else [Vector2(565, 466), Vector2(635, 382)])
			_world._walkways.replace([footpath])
			var node: int = _junction_arms(Vector2(600, 500))["node"]
			_tl_signalize(node)
			var arms := _junction_arms(Vector2(600, 500))
			var label := "Rail zebra (%s%s)" % [kind, ", occupied" if occupied else ""]
			_check(_world._roads.ped_signal_by_node.get(node, []).size() == 1, "%s: the zebra links to the junction" % label)
			if _world._roads.ped_signal_by_node.get(node, []).is_empty(): return
			var traffic = _world._traffic
			var info: Dictionary = _world._roads.signal_nodes[node]
			var own: int = info.arm_group[_tl_arm_of_edge(node, arms["north_0"])]
			var other: int = info.arm_group[_tl_arm_of_edge(node, arms["east_1"])]
			var car = _spawn_road_car(kind, 160.0, 1, 1.0, 0)
			traffic.step(0.0001)
			var block: Dictionary = traffic._blocks_by_road[0][0]
			_tl_choice_for(car, node, arms["south_0"])
			var zebra: Dictionary = _world._walkways.pedestrian_crossings.roads[0]
			var zebra_stop: float = zebra.offset - zebra.stop_half - car.body_half_length() - 2.0
			var line: float = float(_world._roads.network.edges[arms["north_0"]].end) - traffic._trim(arms["north_0"], node)
			_check(zebra_stop > float(block.start) and zebra_stop < float(block.end) - 8.0 and line > float(block.end) + car.body_half_length(), "%s: only the zebra line lies on the rails (block %.0f..%.0f, zebra %.0f, junction %.0f)" % [label, float(block.start), float(block.end), zebra_stop, line])
			_tl_force_green(node, other)
			_check(traffic._block_closed(block, 1, car), "%s: on red the block is closed to a waiting vehicle" % label)
			_tl_force_green(node, own)
			_check(not traffic._block_closed(block, 1, car), "%s: on green it is admitted" % label)
			var safe := true
			for i in 60 * 5:
				safe = _advance_cars(1.0 / 60) and safe
				if traffic.on_crossing(car): break
			_check(safe and traffic.on_crossing(car) and car.offset < zebra_stop, "%s: the vehicle drives onto the rails on green" % label)
			_tl_force_green(node, other)
			_check(traffic._ped_signal_limit(car, true) < 0.0 and not traffic._crossing_trap_at_line(car, node), "%s: red releases the zebra line but not the junction line" % label)
			var walker: Node2D = null
			if occupied:
				walker = _tl_ped_walking_figure(Vector2(600, 424), footpath[1])
				_check(_world._walkways.occupied_road_crossings().size() == 1, "%s: a figure is on the zebra" % label)
				for i in 60 * 4:
					_tl_force_green(node, other)
					safe = _advance_cars(1.0 / 60) and safe
				_check(safe and car.offset <= zebra_stop + 0.5 and car.offset > zebra_stop - 4.0, "%s: the vehicle still stops before the walking figure (offset %.0f)" % [label, car.offset])
				walker.walk_goal = {}
				traffic._prepare_pedestrian_blocks()
			for i in 60 * 6:
				_tl_force_green(node, other)
				safe = _advance_cars(1.0 / 60) and safe
			_check(safe and not traffic.on_crossing(car) and car.offset > float(block.end), "%s: the vehicle clears the rails although red holds (offset %.0f)" % [label, car.offset])
			_check(car.turn.is_empty() and absf(car.offset - line) < 2.0, "%s: it then waits for green at the junction line" % label)


## A vehicle held by red before a long railway block stands farther from the
## junction than the usual demand reach: it must still call for its green.
func _tlr_rail_demand() -> void:
	for kind in ["car", "bus"]:
		var scene: Dictionary = await _tlr_rail_scene()
		var node: int = scene.node
		var arms: Dictionary = scene.arms
		var block: Dictionary = scene.block
		var info: Dictionary = _world._roads.signal_nodes[node]
		var own: int = info.arm_group[_tl_arm_of_edge(node, arms["north_0"])]
		var other: int = info.arm_group[_tl_arm_of_edge(node, arms["east_1"])]
		_tl_force_green(node, other)
		var car = _spawn_road_car(kind, float(block.start) - 40.0, 1, 1.0, 0)
		_tl_choice_for(car, node, arms["south_0"])
		var traffic = _world._traffic
		# A bus lengthens the block on the first step.
		traffic.step(0.0001)
		block = traffic._blocks_by_road[0][0]
		var key: int = arms["north_0"] * 2 + 1
		var usual: float = maxf(traffic.PRIORITY_REACH, traffic._key_trim(key) + 70.0)
		var edge: Dictionary = _world._roads.network.edges[arms["north_0"]]
		_check(float(edge.end) - float(block.start) > usual, "Rail demand (%s): the block begins beyond the usual reach" % kind)
		var back: int = arms["south_0"] * 2
		_check(traffic._lane_reach(back) == maxf(traffic.PRIORITY_REACH, traffic._key_trim(back) + 70.0), "Rail demand (%s): an arm without rails keeps the usual reach" % kind)
		var safe := true
		var waited_before := false
		var green_at := -1.0
		var limit: float = TrafficLights.MAX_GREEN + TrafficLights.YELLOW_TIME + TrafficLights.ALL_RED_MIN + TrafficLights.RED_YELLOW_TIME
		for i in ceili((limit + 0.5) * 60):
			safe = _advance_cars(1.0 / 60) and safe
			if car.wait_seconds > 0.5 and car.offset > float(block.start) - 2.0 and not traffic.on_crossing(car): waited_before = true
			var st: Dictionary = traffic._signal_states[node]
			if int(st.state) == TrafficLights.STATE_GREEN and int(st.phase) == own:
				green_at = i / 60.0
				break
		_check(safe and waited_before, "Rail demand (%s): the vehicle really waited before the rails" % kind)
		_check(green_at >= 0.0 and green_at <= limit, "Rail demand (%s): it gets green by itself (after %.1f s)" % [kind, green_at])
		for i in 60 * 12:
			safe = _advance_cars(1.0 / 60) and safe
			if car.turn.is_empty() and car.position.y > 560.0: break
		_check(safe and car.position.y > 560.0, "Rail demand (%s): it crosses the rails and the junction (y %.0f)" % [kind, car.position.y])


## A bus held before a railway block on the signal's own incoming edge calls
## for green only while the block's exit is clear, both when the block begins
## beyond the usual demand reach and when it begins within it.
func _tlr_rail_demand_same_edge() -> void:
	for rails in [[300.0, 400.0], [465.0]]:
		var scene: Dictionary = await _tlr_rail_scene(rails)
		var traffic = _world._traffic
		var node: int = scene.node
		var arms: Dictionary = scene.arms
		var info: Dictionary = _world._roads.signal_nodes[node]
		var own: int = info.arm_group[_tl_arm_of_edge(node, arms["north_0"])]
		var other: int = info.arm_group[_tl_arm_of_edge(node, arms["east_1"])]
		_tl_force_green(node, other)
		var bus = _spawn_road_car("bus", 60.0, 1, 1.0, 0)
		_tl_choice_for(bus, node, arms["south_0"])
		# A bus lengthens the block on the first step.
		traffic.step(0.0001)
		var block: Dictionary = traffic._blocks_by_road[0][0]
		var edge: Dictionary = _world._roads.network.edges[arms["north_0"]]
		var key: int = arms["north_0"] * 2 + 1
		var near: bool = rails.size() == 1
		var label := "Same-edge rail demand (%s)" % ("near" if near else "far")
		var entry_gap: float = float(edge.end) - float(block.start)
		_check(float(block.start) > float(edge.start) and (entry_gap < traffic._lane_reach(key)) == near, "%s: the block begins on the incoming edge, %.0f before the junction (usual reach %.0f)" % [label, entry_gap, traffic._lane_reach(key)])
		# Something of another lane stands in the exit, so the bus stays the
		# frontmost vehicle of its own lane.
		var blocker = _spawn_road_car("car", 60.0, 1, 1.0, 1)
		blocker.stopped = true
		traffic._block_exit_clear(block, 1, bus)
		var home: Vector2 = blocker.position
		blocker.position = block.exits[1].position
		var called := false
		var demand_seen := false
		var entry_demand_seen := false
		var early_switch := false
		for i in 60 * 20:
			_advance_cars(1.0 / 60)
			called = called or traffic._lane_demand(key)
			demand_seen = demand_seen or traffic._signal_demand(info)[own]
			entry_demand_seen = entry_demand_seen or traffic._block_entry_demand(key)
			if i < roundi((TrafficLights.MIN_GREEN + 0.5) * 60):
				var st_now: Dictionary = traffic._signal_states[node]
				early_switch = early_switch or int(st_now.state) != TrafficLights.STATE_GREEN or int(st_now.phase) != other
		_check(bus.edge == arms["north_0"] and absf(bus.offset - float(block.start)) < 2.0 and not traffic.on_crossing(bus), "%s: the bus waits at the block entry (offset %.1f, entry %.1f)" % [label, bus.offset, float(block.start)])
		_check(not traffic._block_exit_clear(block, 1, bus) and not called and not demand_seen and not entry_demand_seen and not early_switch, "%s: with the exit occupied the bus registers no demand (lane, group or block entry) and triggers no early switch at MIN_GREEN, even as the phases idle-cycle around" % label)
		blocker.position = home
		_check(traffic._block_exit_clear(block, 1, bus) and traffic._lane_demand(key), "%s: once the exit clears the bus calls for green" % label)
		var safe := true
		var green := false
		for i in 60 * 30:
			safe = _advance_cars(1.0 / 60) and safe
			green = green or (int(traffic._signal_states[node].state) == TrafficLights.STATE_GREEN and int(traffic._signal_states[node].phase) == own)
			if bus.turn.is_empty() and bus.position.y > 560.0: break
		_check(safe and green and bus.position.y > 560.0 and not traffic.on_crossing(bus), "%s: the bus gets green and crosses the rails and the junction (y %.0f)" % [label, bus.position.y])


## The merged railway block begins before an unsignalized junction, so the
## vehicle that red keeps off the rails waits on an earlier edge than the
## signal's own: it must still call for its green and cross.
func _tlr_rail_demand_upstream() -> void:
	for kind in ["car", "bus"]:
		await _fresh()
		_world._traffic.set_process(false)
		for y in [300.0, 400.0]: _stroke([Vector2(200, y), Vector2(1100, y)])
		_world._roads.replace([
			PackedVector2Array([Vector2(600, 50), Vector2(600, 800)]),
			PackedVector2Array([Vector2(200, 500), Vector2(1000, 500)]),
			PackedVector2Array([Vector2(600, 350), Vector2(1000, 350)]),
		])
		for crossing in _world._roads.crossings:
			crossing.feature.set_process(false)
			crossing.feature.barrier = 0
			crossing.feature.approaching = false
		var traffic = _world._traffic
		var node: int = _junction_arms(Vector2(600, 500))["node"]
		var middle: int = _junction_arms(Vector2(600, 350))["node"]
		_tl_signalize(node)
		var arms := _junction_arms(Vector2(600, 500))
		var middle_arms := _junction_arms(Vector2(600, 350))
		var info: Dictionary = _world._roads.signal_nodes[node]
		var own: int = info.arm_group[_tl_arm_of_edge(node, arms["north_0"])]
		var other: int = info.arm_group[_tl_arm_of_edge(node, arms["east_1"])]
		_tl_force_green(node, other)
		var car = _spawn_road_car(kind, 80.0, 1, 1.0, 0)
		_tl_choice_for(car, middle, middle_arms["south_0"])
		traffic.step(0.0001)
		var label := "Upstream rail demand (%s)" % kind
		var blocks: Array = traffic._blocks_by_road.get(0, [])
		_check(blocks.size() == 1 and middle != node and not _world._roads.signal_nodes.has(middle), "%s: one merged block and an unsignalized junction before the signal" % label)
		if blocks.size() != 1: return
		var block: Dictionary = blocks[0]
		var edge: Dictionary = _world._roads.network.edges[arms["north_0"]]
		_check(float(block.start) < float(edge.start) and float(block.end) > float(edge.start), "%s: the block spans the unsignalized junction (block %.0f..%.0f, edge from %.0f)" % [label, float(block.start), float(block.end), float(edge.start)])
		var key: int = arms["north_0"] * 2 + 1
		_check(not traffic._lane_demand(key), "%s: a vehicle still far from the block calls for nothing" % label)
		var safe := true
		var waited := false
		var green_at := -1.0
		var limit: float = TrafficLights.MAX_GREEN + TrafficLights.YELLOW_TIME + TrafficLights.ALL_RED_MIN + TrafficLights.RED_YELLOW_TIME
		for i in ceili((limit + 5.0) * 60):
			safe = _advance_cars(1.0 / 60) and safe
			if car.wait_seconds > 0.3 and car.edge != arms["north_0"] and car.offset > float(block.start) - 2.0 and not traffic.on_crossing(car):
				if not waited:
					car.stopped = true
					_check(not traffic._lane_demand(key), "%s: a manually stopped vehicle at the entry calls for nothing" % label)
					car.stopped = false
					_check(traffic._lane_demand(key), "%s: the vehicle waiting at the entry calls for green" % label)
				waited = true
			var st: Dictionary = traffic._signal_states[node]
			if int(st.state) == TrafficLights.STATE_GREEN and int(st.phase) == own:
				green_at = i / 60.0
				break
		_check(safe and waited, "%s: the vehicle really waited before the rails" % label)
		_check(green_at >= 0.0, "%s: it gets green by itself (after %.1f s)" % [label, green_at])
		var chosen := false
		for i in 60 * 20:
			if not chosen and car.turn.is_empty() and car.edge == arms["north_0"]:
				_tl_choice_for(car, node, arms["south_0"])
				chosen = true
			safe = _advance_cars(1.0 / 60) and safe
			if car.turn.is_empty() and car.position.y > 560.0: break
		_check(safe and car.position.y > 560.0 and not traffic.on_crossing(car), "%s: it crosses the rails and the signalized junction (y %.0f)" % [label, car.position.y])


## A manually stopped car at the signal, past the block's clear exit, does
## not hide a bus that red keeps before the rails on an earlier edge. With
## the exit occupied, or behind a stopped car, the bus calls for nothing.
func _tlr_rail_demand_past_stopped() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	for y in [300.0, 400.0]: _stroke([Vector2(200, y), Vector2(1100, y)])
	_world._roads.replace([
		PackedVector2Array([Vector2(600, 50), Vector2(600, 900)]),
		PackedVector2Array([Vector2(200, 595), Vector2(1000, 595)]),
		PackedVector2Array([Vector2(600, 350), Vector2(1000, 350)]),
	])
	for crossing in _world._roads.crossings:
		crossing.feature.set_process(false)
		crossing.feature.barrier = 0
		crossing.feature.approaching = false
	var traffic = _world._traffic
	var node: int = _junction_arms(Vector2(600, 595))["node"]
	_tl_signalize(node)
	var arms := _junction_arms(Vector2(600, 595))
	var middle_arms := _junction_arms(Vector2(600, 350))
	var info: Dictionary = _world._roads.signal_nodes[node]
	var own: int = info.arm_group[_tl_arm_of_edge(node, arms["north_0"])]
	_tl_force_green(node, info.arm_group[_tl_arm_of_edge(node, arms["east_1"])])
	var edge: Dictionary = _world._roads.network.edges[arms["north_0"]]
	var leader = _spawn_road_car("car", float(edge.end) - traffic._trim(arms["north_0"], node), 1, 1.0, 0)
	leader.stopped = true
	var bus = _spawn_road_car("bus", 80.0, 1, 1.0, 0)
	_tl_choice_for(bus, _junction_arms(Vector2(600, 350))["node"], middle_arms["south_0"])
	traffic.step(0.0001)
	var blocks: Array = traffic._blocks_by_road.get(0, [])
	_check(blocks.size() == 1 and float(blocks[0].start) < float(edge.start) and leader.edge == arms["north_0"], "Demand past a stopped car: one merged block begins before the signal's incoming edge")
	if blocks.size() != 1: return
	var block: Dictionary = blocks[0]
	var key: int = arms["north_0"] * 2 + 1
	_check(traffic._block_exit_clear(block, 1, bus) and not traffic._lane_demand(key), "Demand past a stopped car: the exit is clear and the stopped car itself calls for nothing")
	var safe := true
	var waited := false
	var green := false
	for i in 60 * 25:
		safe = _advance_cars(1.0 / 60) and safe
		if not waited and bus.wait_seconds > 0.3 and bus.offset > float(block.start) - 2.0 - traffic.BLOCK_ENTRY_REACH and bus.edge != arms["north_0"] and not traffic.on_crossing(bus):
			waited = true
			_check(traffic._lane_demand(key), "Demand past a stopped car: the bus at the block entry calls for green")
			bus.stopped = true
			_check(not traffic._lane_demand(key), "Demand past a stopped car: a stopped bus at the entry calls for nothing")
			bus.stopped = false
			var at: Vector2 = leader.position
			leader.position = Vector2(at.x, at.y - 40.0)
			_check(not traffic._block_exit_clear(block, 1, bus) and not traffic._lane_demand(key), "Demand past a stopped car: with the block exit occupied the bus calls for nothing")
			leader.position = at
		var st: Dictionary = traffic._signal_states[node]
		if int(st.state) == TrafficLights.STATE_GREEN and int(st.phase) == own:
			green = true
			break
	_check(safe and waited and green, "Demand past a stopped car: the waiting bus gets green by itself (waited %s, green %s)" % [waited, green])


## A bus that must clear the rails through a signalized junction still never
## turns out onto a linked zebra somebody is walking on.
func _tlr_rail_exit_zebra() -> void:
	var scene: Dictionary = await _tlr_rail_scene()
	var node: int = scene.node
	var arms: Dictionary = scene.arms
	var traffic = _world._traffic
	_world._walkways.replace([PackedVector2Array([Vector2(500, 580), Vector2(700, 580)])])
	_check(_world._roads.ped_signal_by_node.get(node, []).size() == 1, "Rail exit zebra: the south zebra links to the junction")
	var edge: Dictionary = _world._roads.network.edges[arms["north_0"]]
	var stop_offset: float = float(edge.end) - traffic._trim(arms["north_0"], node)
	var bus = _spawn_road_car("bus", stop_offset - 6.0, 1, 1.0, 0)
	_tl_choice_for(bus, node, arms["south_0"])
	var info: Dictionary = _world._roads.signal_nodes[node]
	# On red the bus clears the rails by its own plan only; on green it could
	# also pick a side exit without a zebra.
	var other: int = info.arm_group[_tl_arm_of_edge(node, arms["east_1"])]
	_tl_force_green(node, other)
	var walker := _tl_ped_walking_figure(Vector2(600, 580), Vector2(700, 580))
	traffic.step(0.0001)
	_check(traffic.on_crossing(bus) and _world._walkways.occupied_road_crossings().size() == 1, "Rail exit zebra: the bus is on the rails and a figure on the zebra")
	var safe := true
	var blocked := true
	var entered := false
	for i in 60 * 5:
		_tl_force_green(node, other)
		safe = _advance_cars(1.0 / 60) and safe
		entered = entered or not bus.turn.is_empty()
		if int(bus.plan.get("exit", -1)) >> 1 == arms["south_0"]: blocked = blocked and traffic._turn_blocked(bus)
	_check(int(bus.plan.get("exit", -1)) >> 1 == arms["south_0"] and traffic.on_crossing(bus), "Rail exit zebra: the bus on the rails still plans the exit over the zebra")
	_check(safe and blocked and not entered, "Rail exit zebra: the occupied zebra holds the bus at the line although it is on the rails")
	walker.walk_goal = {}
	traffic._prepare_pedestrian_blocks()
	_check(not traffic._turn_blocked(bus), "Rail exit zebra: the bus may go once the figure has left")
	for i in 60 * 10:
		_tl_force_green(node, other)
		safe = _advance_cars(1.0 / 60) and safe
		if bus.turn.is_empty() and bus.position.y > 600.0: break
	_check(safe and bus.position.y > 600.0, "Rail exit zebra: the bus clears the rails and the junction (y %.0f)" % bus.position.y)


## P1-3: a pedestrian at the curb waits while a bus is mid-turn committed
## to exit over its zebra (even on pedestrian green), a long approach step
## stops at the curb and re-checks permission there (red arriving mid-walk
## holds the figure at the curb).
func _tlr_ped_committed() -> void:
	var node := await _tl_ped_scene()
	_world._walkways.replace([PackedVector2Array([Vector2(540, 440), Vector2(740, 440)])])
	var link: Dictionary = _world._roads.ped_signal_by_crossing.get(0, {})
	_check(not link.is_empty(), "P1-3: the south-arm zebra links to the junction")
	var crossing: Dictionary = _world._walkways.pedestrian_crossings.roads[0]
	var arms := _junction_arms(Vector2(640, 360))
	var west_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["west_0"])]
	_tl_ped_force(node, TrafficLights.STATE_GREEN, west_group, west_group)
	var curb_from := Vector2(608, 440)
	var across_to := Vector2(700, 440)
	_check(_world._traffic.pedestrian_signal_green(0), "P1-3: the pedestrian signal is green while the west group runs")
	_check(not _world._traffic.crossing_vehicle_committed(crossing) and not _world._walkways.pedestrian_signal_wait(curb_from, across_to), "P1-3: with nothing turning the curb figure may step out")
	var bus = _spawn_road_car("bus", 430.0, 1, 1.0, 0)
	_tl_choice_for(bus, node, arms["south_1"])
	var committed_at := -1
	var lapsed := false
	var ended := false
	var waits_at_end := false
	var overlap_frames := 0
	var green := true
	var safe := true
	var clear_y: float = crossing.point.y + crossing.stop_half + bus.body_half_length()
	for i in 60 * 22:
		var was_turning: bool = not bus.turn.is_empty()
		safe = _advance_cars(1.0 / 60) and safe
		var waits: bool = _world._walkways.pedestrian_signal_wait(curb_from, across_to)
		green = green and _world._traffic.pedestrian_signal_green(0)
		if committed_at < 0 and waits: committed_at = i
		if was_turning and bus.turn.is_empty():
			ended = true
			waits_at_end = waits
		if committed_at >= 0 and bus.position.y < clear_y: lapsed = lapsed or not waits
		if ended and bus.position.y < clear_y: overlap_frames += 1
		if ended and bus.position.y > clear_y + 6.0: break
	_check(safe, "P1-3: the committed bus keeps physical clearance")
	_check(committed_at >= 0 and green, "P1-3: on green the curb figure still waits for the bus turning south")
	_check(ended and waits_at_end and overlap_frames > 5, "P1-3: the wait holds in the very step the turn ends, before the bus clears the zebra (%d steps)" % overlap_frames)
	_check(not lapsed, "P1-3: the wait never lapses from commitment until the bus body clears the zebra")
	_check(safe and not _world._traffic.crossing_vehicle_committed(crossing) and not _world._walkways.pedestrian_signal_wait(curb_from, across_to), "P1-3: once the bus has passed, the curb figure may cross")
	# Long approach: the step stops at the curb first and permission is
	# re-checked there; turning red mid-walk holds the figure at the curb.
	var node2 := await _tl_ped_scene()
	_tl_ped_west_zebra()
	var link2: Dictionary = _world._roads.ped_signal_by_crossing[0]
	var own2: int = link2.group
	var other2: int = _world._roads.signal_nodes[node2].groups.size() - 1 - own2
	var stop: Vector2 = _world._walkways.pedestrian_curb_stop(Vector2(540, 240), Vector2(540, 470))
	_check(stop.is_finite() and absf(stop.y - 330.0) < 2.0 and absf(stop.x - 540.0) < 1.0, "P1-3: a long approach stops at the curb (%.0f, %.0f)" % [stop.x, stop.y])
	_check(not _world._walkways.pedestrian_curb_stop(Vector2(540, 322), Vector2(540, 470)).is_finite(), "P1-3: near the curb no extra stop is inserted")
	_tl_ped_force(node2, TrafficLights.STATE_GREEN, other2, other2)
	_world._walks.set_process(false)
	var walker := _tl_ped_figure(Vector2(540, 240))
	_world._walks._step(walker, {}, [Vector2(540, 470)], 0)
	Support.advance_animations(self, 0.6)
	await process_frame
	_check(walker.position.y > 255.0 and walker.position.y < 330.0, "P1-3: the figure walks towards the curb first, not across (y %.0f)" % walker.position.y)
	_tl_ped_force(node2, TrafficLights.STATE_GREEN, own2, own2)
	for i in 16:
		Support.advance_animations(self, 0.3)
		await process_frame
	_check(absf(walker.position.y - 330.0) < 4.0, "P1-3: turning red mid-walk holds the figure at the curb (y %.0f)" % walker.position.y)
	_tl_ped_force(node2, TrafficLights.STATE_GREEN, other2, other2)
	var crossed := false
	for i in 20:
		Support.advance_animations(self, 0.3)
		await process_frame
		if walker.position.y > 395.0:
			crossed = true
			break
	_check(crossed, "P1-3: on green again the figure crosses from the curb")


## P2-1: at a 120-degree Y the green pair is skewed, yet the paired arm is
## the oncoming arm: a left-turner yields to oncoming traffic of its pair.
func _tlr_skewed_yield() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var center := Vector2(640, 360)
	var paths: Array = []
	for angle in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
		paths.append(PackedVector2Array([center, center + Vector2.from_angle(angle) * 450.0]))
	_world._roads.replace(paths)
	var node: int = _junction_arms(center)["node"]
	var placed := _tl_signalize(node)
	_check(placed.changed and _world._roads.signal_nodes.has(node), "P2-1: the 120-degree Y junction can carry signals")
	var info: Dictionary = _world._roads.signal_nodes[node]
	var pair_group := -1
	for g in info.groups.size():
		if info.groups[g].size() == 2: pair_group = g
	_check(pair_group >= 0, "P2-1: the Y forms one 2-arm green pair")
	_tl_force_green(node, pair_group)
	var axes: PackedVector2Array = TrafficLights.arms(_world._roads.network, node)
	var arm_of: Dictionary = {}
	for i in axes.size():
		for label in ["east", "120", "240"]:
			var want: Vector2 = Vector2.RIGHT if label == "east" else Vector2.from_angle(TAU / 3.0 if label == "120" else TAU * 2.0 / 3.0)
			if axes[i].dot(want) > 0.9: arm_of[label] = i
	var ports: Array = _world._roads.network.nodes[node].ports
	var east_edge: int = ports[arm_of["east"]].edge
	var arm120_edge: int = ports[arm_of["120"]].edge
	var road_of_edge := func(edge_id: int) -> int: return int(_world._roads.network.edges[edge_id].road)
	var oncoming = _spawn_road_car("car", 360.0, -1, 1.0, road_of_edge.call(arm120_edge))
	_tl_choice_for(oncoming, node, east_edge)
	var left = _spawn_road_car("car", 360.0, -1, 1.0, road_of_edge.call(east_edge))
	_tl_choice_for(left, node, arm120_edge)
	_to_line(oncoming)
	_to_line(left)
	var arms: Dictionary = _world._traffic._arms(node)
	var heading: Vector2 = -axes[arm_of["east"]]
	_check(_world._traffic._is_ahead(arm_of["east"], arm_of["120"], heading, arms, null, node), "P2-1: the paired arm counts as ahead for the left-turner")
	_check(_world._traffic._turn_side(left, node, arms) == -1, "P2-1: the east car really turns left onto the 120-degree arm")
	_check(_world._traffic._signal_right_of_way(left, node) == 1, "P2-1: the left-turner must yield to its green pair")
	var oncoming_start := -1
	var left_start := -1
	var left_gave_way := false
	var safe := true
	for i in 60 * 35:
		safe = _advance_cars(1.0 / 60) and safe
		if oncoming_start < 0 and not oncoming.turn.is_empty(): oncoming_start = i
		if left.priority_since >= 0.0: left_gave_way = true
		if left_start < 0 and not left.turn.is_empty(): left_start = i
		if left_start >= 0 and not left.turn.is_empty() and left.position.distance_to(center) > 130.0: break
	_check(safe, "P2-1: skewed-pair traffic keeps physical clearance")
	_check(oncoming_start >= 0 and left_start > oncoming_start, "P2-1: the oncoming car of the pair goes first (oncoming %d, left %d)" % [oncoming_start, left_start])
	_check(left_gave_way or left_start > oncoming_start + 60, "P2-1: the left-turner visibly yields to the pair")
	for i in 60 * 15:
		safe = _advance_cars(1.0 / 60) and safe
		if left.turn.is_empty() and left.road == road_of_edge.call(arm120_edge): break
	_check(safe and left.turn.is_empty() and left.road == road_of_edge.call(arm120_edge), "P2-1: the left-turner completes its turn after the pair clears")


## P2-2: editing a junction so a new arm joins the active group runs
## all-red before that group greens again; an intact group keeps its
## phase and timers; a cancelled road preview preserves the live
## controller state bit for bit.
func _tlr_edit_clearance() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var node := _sign_node()
	_tl_signalize(node)
	var info: Dictionary = _world._roads.signal_nodes[node]
	var stem_group := -1
	for g in info.groups.size():
		if info.groups[g].size() == 1: stem_group = g
	_tl_force_green(node, stem_group)
	_world._roads.replace(_sign_layout("X"))
	var node_x := _sign_node()
	var info_x: Dictionary = _world._roads.signal_nodes[node_x]
	var pair_group := -1
	var arms_x := _junction_arms(Vector2(650, 350))
	var south_arm_x := _tl_arm_of_edge(node_x, arms_x["south_1"])
	for g in info_x.groups.size():
		if info_x.arm_group[south_arm_x] == g and info_x.groups[g].size() == 2: pair_group = g
	var st: Dictionary = _world._traffic._signal_states[node_x]
	_check(pair_group >= 0 and int(st.state) == TrafficLights.STATE_ALL_RED and int(st.next_phase) == pair_group, "P2-2: T to X with a new arm in the active group enters all-red first (state %d, next %d, want %d)" % [int(st.state), int(st.next_phase), pair_group])
	var safe := _advance_cars(3)
	var after: Dictionary = _world._traffic.signal_state(node_x)
	_check(safe and after.state == TrafficLights.STATE_GREEN and int(after.phase) == pair_group, "P2-2: after clearance the enlarged group greens")
	# An intact active group survives the same edit with its timers.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	node = _sign_node()
	_tl_signalize(node)
	info = _world._roads.signal_nodes[node]
	var through_group := -1
	for g in info.groups.size():
		if info.groups[g].size() == 2: through_group = g
	_tl_force_green(node, through_group)
	_world._traffic._signal_states[node].elapsed = 2.0
	_world._roads.replace(_sign_layout("X"))
	node_x = _sign_node()
	info_x = _world._roads.signal_nodes[node_x]
	var arms_x2 := _junction_arms(Vector2(650, 350))
	var east_arm_x := _tl_arm_of_edge(node_x, arms_x2["east_0"])
	var st2: Dictionary = _world._traffic._signal_states[node_x]
	_check(int(st2.state) == TrafficLights.STATE_GREEN and int(st2.phase) == int(info_x.arm_group[east_arm_x]) and absf(float(st2.elapsed) - 2.0) < 0.001, "P2-2: an intact green pair keeps phase and elapsed through the edit")
	# A cancelled road preview stroke leaves the controller untouched.
	_tl_ped_force(node_x, TrafficLights.STATE_YELLOW, int(st2.phase), 1 - int(st2.phase))
	_world._traffic._signal_states[node_x].elapsed = 0.5
	var snapshot: Dictionary = _world._traffic._signal_states[node_x].duplicate(true)
	var aspects_before: Dictionary = _world._traffic.signal_state(node_x)
	_world._traffic.sync_signals(false)
	_check(_world._traffic._signal_states[node_x] == snapshot, "P2-2: a non-committing sync touches no controller state")
	_tool(Action.ROADS)
	_mouse(true, _screen(Vector2(600, 395)))
	var motion := InputEventMouseMotion.new()
	motion.position = _screen(Vector2(700, 395))
	root.push_input(motion, true)
	_world._cancel_interaction()
	_world._clear_press()
	var preserved: Dictionary = _world._traffic._signal_states[node_x]
	_check(int(preserved.state) == TrafficLights.STATE_YELLOW and absf(float(preserved.elapsed) - 0.5) < 0.001 and _world._traffic.signal_state(node_x).aspects == aspects_before.aspects, "P2-2: a cancelled preview preserves the live controller exactly (state %s elapsed %s aspects %s want %s)" % [str(preserved.get("state")), str(preserved.get("elapsed")), str(_world._traffic.signal_state(node_x).aspects), str(aspects_before.aspects)])


## Cancelling a road erase stroke gives an erased junction its controller
## back exactly, while a junction the stroke never touched keeps running.
func _tlr_erase_cancel() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([
		PackedVector2Array([Vector2(140, 360), Vector2(1140, 360)]),
		PackedVector2Array([Vector2(400, 110), Vector2(400, 610)]),
		PackedVector2Array([Vector2(880, 110), Vector2(880, 610)]),
	])
	var node: int = _junction_arms(Vector2(400, 360))["node"]
	_tl_signalize(node)
	_tl_signalize(_junction_arms(Vector2(880, 360))["node"])
	_tl_force_green(node, 1)
	_world._traffic._refresh_active_axes(_world._roads.signal_nodes[node], _world._traffic._signal_states[node])
	_world._traffic._signal_states[node].elapsed = 3.0
	var before: Dictionary = _world._traffic._signal_states[node].duplicate(true)
	var aspects: PackedInt32Array = _world._traffic.signal_state(node).aspects
	_tool(Action.ROAD_ERASE)
	_mouse(true, _screen(Vector2(400, 300)))
	var motion := InputEventMouseMotion.new()
	motion.position = _screen(Vector2(400, 420))
	root.push_input(motion, true)
	_check(_world._road_drawing and _world._roads.signal_nodes.size() == 1, "Erase cancel: the stroke really erases the first junction")
	var far: int = _junction_arms(Vector2(880, 360))["node"]
	_tl_force_green(far, 1)
	_world._traffic._signal_states[far].elapsed = 1.5
	_world._cancel_interaction()
	_world._clear_press()
	node = _junction_arms(Vector2(400, 360))["node"]
	far = _junction_arms(Vector2(880, 360))["node"]
	_check(_world._roads.signal_nodes.size() == 2 and _world._traffic._signal_states.get(node, {}) == before, "Erase cancel: the junction gets its exact phase 1 green back (%s)" % str(_world._traffic._signal_states.get(node, {})))
	_check(_world._traffic.signal_state(node).aspects == aspects and _world.world_state.traffic_light_aspects[node].aspects == aspects, "Erase cancel: the restored aspects are published")
	var running: Dictionary = _world._traffic._signal_states[far]
	_check(int(running.phase) == 1 and absf(float(running.elapsed) - 1.5) < 0.001, "Erase cancel: the untouched junction keeps its live phase")


## A stroke that erases one arm of the pending green pair leaves the active
## pair (and the controller) running; cancelling it must bring the pending
## phase back too, also when the light changed meanwhile.
func _tlr_erase_cancel_pending() -> void:
	for wait in [0.0, TrafficLights.YELLOW_TIME]:
		await _fresh()
		_world._traffic.set_process(false)
		var node := _tl_crossroads()
		_tl_signalize(node)
		var arms := _junction_arms(Vector2(640, 360))
		var info: Dictionary = _world._roads.signal_nodes[node]
		var active: int = info.arm_group[_tl_arm_of_edge(node, arms["west_0"])]
		var pending: int = info.arm_group[_tl_arm_of_edge(node, arms["south_1"])]
		_tl_ped_force(node, TrafficLights.STATE_YELLOW, active, pending)
		_world._traffic._refresh_active_axes(info, _world._traffic._signal_states[node])
		_world._traffic._signal_states[node].elapsed = 0.4
		var before: Dictionary = _world._traffic._signal_states[node].duplicate(true)
		_tool(Action.ROAD_ERASE)
		_mouse(true, _screen(Vector2(640, 426)))
		var motion := InputEventMouseMotion.new()
		motion.position = _screen(Vector2(640, 560))
		root.push_input(motion, true)
		node = _junction_arms(Vector2(640, 360))["node"]
		_check(_world._road_drawing and _world._roads.signal_nodes.has(node) and _world._roads.network.nodes[node].ports.size() == 3, "Pending cancel: the stroke really erases one arm of the pending pair")
		var live: Dictionary = _world._traffic._signal_states.get(node, {})
		_check(live.get("id") == before.id and live.get("state") == TrafficLights.STATE_YELLOW and live.get("next_phase") == live.get("phase"), "Pending cancel: the controller survives the stroke without its pending phase")
		if wait > 0.0:
			_advance_cars(wait)
			_check(int(_world._traffic._signal_states[node].state) != TrafficLights.STATE_YELLOW, "Pending cancel: the light changes during the stroke")
		_world._cancel_interaction()
		_world._clear_press()
		node = _junction_arms(Vector2(640, 360))["node"]
		var after: Dictionary = _world._traffic._signal_states.get(node, {})
		_check(active != pending and after == before and int(after.next_phase) == pending, "Pending cancel: yellow and the pending phase come back exactly (%s)" % str(after))


## A fan whose two arms lie 31.75 degrees apart, within the matching
## tolerance of each other: a cancelled erase and a slight edit both keep the
## active and the pending phase on their own arms, never on the neighbour.
## The second fan turns across the +-180 degree seam, which renumbers groups.
func _tlr_fan_remap() -> void:
	var center := Vector2(640, 360)
	var fan := func(turn: float) -> Array:
		return [0.0, 31.75, 110.0].map(func(angle): return PackedVector2Array([center, center + Vector2.from_angle(deg_to_rad(angle + turn)) * 300.0]))
	# The group that owns the arm leaving at `angle` degrees.
	var group_at := func(info: Dictionary, angle: float) -> int:
		for arm in info.axes.size():
			if info.axes[arm].dot(Vector2.from_angle(deg_to_rad(angle))) > 0.99: return info.arm_group[arm]
		return -1
	for setup in [[0.0, 0.0, 31.75], [0.0, 31.75, 110.0], [178.0, 0.0, 31.75], [178.0, 31.75, 110.0]]:
		var base: float = setup[0]
		var label := "Fan remap %s" % str(setup)
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(fan.call(base))
		var node: int = _junction_arms(center)["node"]
		_tl_signalize(node)
		var info: Dictionary = _world._roads.signal_nodes.get(node, {})
		_check(info.get("groups", []).size() == 3 and group_at.call(info, base) != group_at.call(info, base + 31.75) and cos(deg_to_rad(31.75)) >= 0.85, "%s: a valid fan of three single arms, two within the tolerance" % label)
		if info.is_empty(): return
		_tl_ped_force(node, TrafficLights.STATE_YELLOW, group_at.call(info, base + setup[1]), group_at.call(info, base + setup[2]))
		_world._traffic._refresh_active_axes(info, _world._traffic._signal_states[node])
		_world._traffic._signal_states[node].elapsed = 0.4
		var before: Dictionary = _world._traffic._signal_states[node].duplicate(true)
		_tool(Action.ROAD_ERASE)
		_mouse(true, _screen(center + Vector2.from_angle(deg_to_rad(base + 110.0)) * 120.0))
		var motion := InputEventMouseMotion.new()
		motion.position = _screen(center + Vector2.from_angle(deg_to_rad(base + 110.0)) * 10.0)
		root.push_input(motion, true)
		_check(_world._road_drawing and _world._roads.signal_nodes.is_empty(), "%s: the stroke really erases the junction" % label)
		_world._cancel_interaction()
		_world._clear_press()
		node = _junction_arms(center)["node"]
		var after: Dictionary = _world._traffic._signal_states.get(node, {})
		_check(after == before, "%s: the cancelled erase restores both phases exactly (%s)" % [label, str(after)])
		_world._roads.replace(fan.call(base + 4.0))
		node = _junction_arms(center)["node"]
		after = _world._traffic._signal_states.get(node, {})
		info = _world._roads.signal_nodes.get(node, {"axes": []})
		_check(int(after.get("phase", -1)) == group_at.call(info, base + 4.0 + setup[1]) and int(after.get("next_phase", -1)) == group_at.call(info, base + 4.0 + setup[2]) and after.get("id") == before.id and absf(float(after.get("elapsed", -1.0)) - 0.4) < 0.001, "%s: a slightly turned fan keeps both phases on their arms (%s)" % [label, str(after)])


## Two arms of a fan turn by 20 degrees at once, so the second old arm lies
## closest to the new direction of the first: every arm still keeps its
## identity, and the active green stays on its own arm.
func _tlr_fan_turn() -> void:
	var axes := func(angles: Array) -> Array:
		return angles.map(func(angle): return PackedVector2Array([Vector2.from_angle(deg_to_rad(angle))]))
	var old_angles := [0.0, 31.75, 110.0]
	var new_angles := [20.0, 51.75, 110.0]
	await _fresh()
	_world._traffic.set_process(false)
	var traffic = _world._traffic
	var one := func(row: int) -> PackedInt32Array:
		var result := PackedInt32Array([0, 0, 0])
		result[row] = 1
		return result
	var counts: Array = traffic._match_group_arms(axes.call(old_angles), axes.call(new_angles))
	_check(counts == [one.call(0), one.call(1), one.call(2)], "Fan turn: all three arms pair with their own new direction (%s)" % str(counts))
	counts = traffic._match_group_arms(axes.call([31.75, 110.0]), axes.call([0.0, 31.75, 110.0]))
	_check(counts == [one.call(1), one.call(2)], "Fan turn: with equally many pairs an unmoved arm keeps its identity (%s)" % str(counts))
	var center := Vector2(640, 360)
	var fan := func(angles: Array) -> Array:
		return angles.map(func(angle): return PackedVector2Array([center, center + Vector2.from_angle(deg_to_rad(angle)) * 300.0]))
	var group_at := func(info: Dictionary, angle: float) -> int:
		for arm in info.axes.size():
			if info.axes[arm].dot(Vector2.from_angle(deg_to_rad(angle))) > 0.99: return info.arm_group[arm]
		return -1
	for active in 3:
		_world._roads.replace(fan.call(old_angles))
		var node: int = _junction_arms(center)["node"]
		if not _world._roads.signal_nodes.has(node): _tl_signalize(node)
		var info: Dictionary = _world._roads.signal_nodes[node]
		_tl_force_green(node, group_at.call(info, old_angles[active]))
		traffic._refresh_active_axes(info, traffic._signal_states[node])
		traffic._signal_states[node].elapsed = 2.0
		var id: int = traffic._signal_states[node].id
		_world._roads.replace(fan.call(new_angles))
		node = _junction_arms(center)["node"]
		info = _world._roads.signal_nodes.get(node, {"axes": []})
		var after: Dictionary = traffic._signal_states.get(node, {})
		_check(after.get("id") == id and after.get("state") == TrafficLights.STATE_GREEN and int(after.get("phase", -1)) == group_at.call(info, new_angles[active]) and absf(float(after.get("elapsed", -1.0)) - 2.0) < 0.001, "Fan turn: green stays on the arm turned from %.2f to %.2f degrees (%s)" % [old_angles[active], new_angles[active], str(after)])


## P2-3: a razor-sharp 21-degree fork is degenerate: at least one arm's
## post cannot stand clear of the neighbouring road within the slide
## limit, so no signals are placed there at all.
func _tlr_razor_fork() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var center := Vector2(640, 360)
	var paths: Array = []
	for angle in [0.0, deg_to_rad(21.0), deg_to_rad(140.0)]:
		paths.append(PackedVector2Array([center, center + Vector2.from_angle(angle) * 420.0]))
	_world._roads.replace(paths)
	var node: int = _junction_arms(center)["node"]
	var verdict: Dictionary = TrafficLights.validate_junction(_world._roads.network, node)
	_check(not verdict.valid and verdict.reason == "degenerate", "P2-3: the 21-degree fork is rejected as degenerate (%s)" % str(verdict))
	var placed: Dictionary = _world._roads.apply_traffic_light(node)
	_check(not placed.changed and placed.reason == "degenerate" and not _world._roads.signal_nodes.has(node), "P2-3: no posts are placed on the neighbouring road")


## P2-4: at the sign limit a rejected sign placement changes nothing —
## above all it does not erase the junction's traffic lights.
func _tlr_max_signs() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var node := _sign_node()
	_tl_signalize(node)
	var fill: Array = []
	for i in Main.Roads.Signs.MAX_SIGNS: fill.append({"at": Vector2.ZERO})
	_world._roads.signs = fill
	_check(not _world._roads.apply_sign(node, "main"), "P2-4: a main sign at the limit is rejected")
	_check(_world._roads.signal_nodes.has(node) and _world._roads.traffic_lights.size() == 1, "P2-4: the rejected sign leaves the traffic lights in place")
	_check(not _world._roads.apply_sign(node, "stop"), "P2-4: a stop sign at the limit is rejected too")
	_check(_world._roads.signal_nodes.has(node) and _world._roads.traffic_lights.size() == 1, "P2-4: the lights survive both rejections")
	_world._roads.signs = []
	_check(_world._roads.apply_sign(node, "main") and _world._roads.signal_nodes.is_empty(), "P2-4: below the limit the sign still replaces the lights")


## P2-5: at an unsignalized junction the exit-zebra guard does not apply:
## the vehicle turns out and yields at the zebra itself, exactly as before.
func _tlr_unsignalized_exit() -> void:
	var node := await _tl_ped_scene(false)
	_world._walkways.replace([PackedVector2Array([Vector2(540, 440), Vector2(740, 440)])])
	var crossing: Dictionary = _world._walkways.pedestrian_crossings.roads[0]
	var walker := _tl_ped_walking_figure(Vector2(640, 440), Vector2(760, 440))
	_check(_world._walkways.occupied_road_crossings().size() == 1, "P2-5: the figure occupies the exit zebra")
	var arms := _junction_arms(Vector2(640, 360))
	var vehicle = _spawn_road_car("car", 430.0, 1, 1.0, 0)
	_tl_choice_for(vehicle, node, arms["south_1"])
	var turned := false
	var blocked_at_line := false
	var safe := true
	for i in 60 * 6:
		safe = _advance_cars(1.0 / 60) and safe
		if not vehicle.turn.is_empty(): turned = true
		if not vehicle.plan.is_empty() and _world._traffic._turn_blocked(vehicle): blocked_at_line = true
		if turned: break
	_check(safe and turned and not blocked_at_line, "P2-5: unsignalized, the vehicle turns towards the occupied zebra (no signalized guard)")
	var stopped_before := false
	for i in 60 * 12:
		safe = _advance_cars(1.0 / 60) and safe
		if vehicle.turn.is_empty() and vehicle.road == 1 and vehicle.speed < 2.0 and vehicle.position.y + vehicle.body_half_length() <= crossing.point.y - crossing.stop_half + 2.0:
			stopped_before = true
			break
	_check(safe and stopped_before, "P2-5: the vehicle still yields before the occupied zebra itself (y %.0f)" % vehicle.position.y)
	walker.walk_goal = {}
	_world._traffic._prepare_pedestrian_blocks()
	var went := false
	for i in 60 * 10:
		safe = _advance_cars(1.0 / 60) and safe
		if vehicle.position.y > 480.0:
			went = true
			break
	_check(safe and went, "P2-5: once the figure clears, the vehicle proceeds south")


## Yellow commitment, both sides: a fast car close to the line in early
## yellow commits and clears; a farther or slower car stops at the line.
func _tlr_yellow_commit() -> void:
	for variant in ["fast_close", "far", "slow_close"]:
		await _fresh()
		_world._traffic.set_process(false)
		var node := _tl_crossroads()
		_tl_signalize(node)
		var arms := _junction_arms(Vector2(640, 360))
		var west_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["west_0"])]
		var north_group: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, arms["north_1"])]
		var st: Dictionary = _world._traffic._signal_states[node]
		st.state = TrafficLights.STATE_YELLOW
		st.phase = west_group
		st.next_phase = north_group
		st.elapsed = 0.1
		if _world._traffic._publish_signal(node): _world.world_state.traffic_light_revision += 1
		var edge_id: int = arms["west_0"]
		var stop_progress: float = float(_world._roads.network.edges[edge_id].length) - _world._traffic._trim(edge_id, node)
		var back := 70.0 if variant == "far" else 8.0
		var car = _spawn_road_car("car", stop_progress - back, 1, 1.0, 0)
		_tl_choice_for(car, node, arms["east_0"])
		car.speed = 10.0 if variant == "slow_close" else 50.0
		var commit: bool = _world._traffic._signal_yellow_commit(car, node, true)
		var safe := true
		var entered := false
		for i in 60 * 2:
			safe = _advance_cars(1.0 / 60) and safe
			entered = entered or not car.turn.is_empty()
		if variant == "fast_close":
			_check(commit and entered and safe, "Yellow: a fast close car commits on early yellow and enters")
		else:
			_check(not commit and not entered and car.speed < 2.0 and car.progress <= stop_progress + 0.5 and safe, "Yellow: a %s car stops before the line (commit %s, progress %.0f of %.0f)" % [variant.replace("_", " "), str(commit), car.progress, stop_progress])


## Extended stress: a 2x2 grid of four signalized junctions (two linked
## zebras) with twelve cars and buses for over a minute of simulated
## traffic. Expects zero collisions, zero deadlocks (every car keeps
## making progress, no stall reaches 30 s) and clean cycling everywhere.
func _tlr_heavy_stress() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([
		PackedVector2Array([Vector2(0, 520), Vector2(1200, 520)]),
		PackedVector2Array([Vector2(0, 980), Vector2(1200, 980)]),
		PackedVector2Array([Vector2(380, 60), Vector2(380, 1240)]),
		PackedVector2Array([Vector2(980, 60), Vector2(980, 1240)]),
	])
	var nodes: Array = []
	for point in [Vector2(380, 520), Vector2(980, 520), Vector2(380, 980), Vector2(980, 980)]:
		var node: int = _junction_arms(point)["node"]
		_tl_signalize(node)
		nodes.append(node)
	_world._walkways.replace([
		PackedVector2Array([Vector2(280, 420), Vector2(480, 420)]),
		PackedVector2Array([Vector2(880, 420), Vector2(880, 620)]),
	])
	_check(_world._roads.signal_nodes.size() == 4 and _world._roads.ped_signal_by_crossing.size() == 2, "Stress: four signalized junctions and two linked zebras (%d nodes, %d zebras)" % [_world._roads.signal_nodes.size(), _world._roads.ped_signal_by_crossing.size()])
	var spawns: Array = [
		["car", 150.0, 1, 0], ["car", 700.0, -1, 0], ["bus", 1050.0, -1, 0],
		["car", 200.0, 1, 1], ["car", 850.0, -1, 1], ["car", 1050.0, 1, 1],
		["car", 150.0, 1, 2], ["bus", 700.0, 1, 2], ["car", 1050.0, -1, 2],
		["car", 80.0, 1, 3], ["car", 600.0, -1, 3], ["car", 1000.0, 1, 3],
	]
	var cars: Array = []
	for spec in spawns:
		cars.append(_spawn_road_car(spec[0], spec[1], spec[2], 1.0, spec[3]))
	var travelled: Array = []
	var last_mark: Array = []
	var last_mark_t: Array = []
	var max_stall: Array = []
	for car in cars:
		travelled.append(0.0)
		last_mark.append(car.position)
		last_mark_t.append(0.0)
		max_stall.append(0.0)
	var phases_seen: Dictionary = {}
	for node in nodes: phases_seen[node] = {}
	var collisions := 0
	var previous_pos: Array = []
	for car in cars: previous_pos.append(car.position)
	var steps := 60 * 65
	for i in steps:
		if not _advance_cars(1.0 / 60): collisions += 1
		var t := (i + 1) / 60.0
		for c in cars.size():
			var moved: float = previous_pos[c].distance_to(cars[c].position)
			previous_pos[c] = cars[c].position
			travelled[c] += moved
			if cars[c].position.distance_to(last_mark[c]) > 25.0:
				last_mark[c] = cars[c].position
				last_mark_t[c] = t
			max_stall[c] = maxf(max_stall[c], t - last_mark_t[c])
		if i % 30 == 0:
			for node in nodes:
				var st: Dictionary = _world._traffic.signal_state(node)
				if int(st.state) == TrafficLights.STATE_GREEN: phases_seen[node][int(st.phase)] = true
	_check(collisions == 0, "Stress: zero collisions over %d simulated seconds" % (steps / 60))
	var least_travel: float = travelled.min()
	var longest_stall: float = max_stall.max()
	_check(least_travel > 250.0, "Stress: every car keeps moving (least travelled %.0f px)" % least_travel)
	_check(longest_stall < 30.0, "Stress: no car stalls anywhere near 30 s (worst %.1f s)" % longest_stall)
	var cycling := true
	for node in nodes:
		if phases_seen[node].size() < 2: cycling = false
	_check(cycling, "Stress: all four junctions cycle through both phases")
	var all_driving := true
	for car in cars:
		all_driving = all_driving and car.road >= 0
	_check(all_driving and _world._cars.size() == cars.size(), "Stress: every car is still driving on the network at the end")


## Builds the road + parking lot scene of the parking tests (play_traffic
## pattern) and returns the lot, or null when placement failed.
func _fd_place_parking() -> Node2D:
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.PARKING, true)
	_stroke([Vector2(600, 430)])
	var lots: Array = _world._features.filter(func(feature): return feature.kind == "parking")
	return lots[0] if lots.size() == 1 else null


## Builds the road + filling station scene and returns the station, or null.
func _fd_place_fuel() -> Node2D:
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.FUEL, true)
	_stroke([Vector2(600, 285)])
	var stations: Array = _world._features.filter(func(feature): return feature.kind == "fuel")
	return stations[0] if stations.size() == 1 else null


## Free Drive Stage 1: toy-car kinematics (accel, coast, brake wins, two-step
## reverse, steering sign), full AI isolation, handback to a free lane and
## meadow parking through a WorldStore round-trip.
func _fd_steps(drive, count: int) -> void:
	for i in count: drive.step(1.0 / 60.0)


func _free_drive_stage1() -> void:
	var FreeDriveScript := preload("res://scripts/free_drive.gd")
	_check(is_equal_approx(FreeDriveScript.curved_steer(1.0), 1.0) and is_equal_approx(FreeDriveScript.curved_steer(-1.0), -1.0) and is_equal_approx(FreeDriveScript.curved_steer(0.04), 0.0) and absf(FreeDriveScript.curved_steer(0.5) - pow(0.5, 1.25)) < 0.000001, "FreeDrive steering curve: dead zone, full lock and progressive curve")
	# --- Kinematics on one detached car -------------------------------------
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(-1500, 400), Vector2(1500, 400)])])
	var driven := _junction_car(0, 1400.0, 1)
	_world._traffic.adopt_network()
	# Transient Chase preference: with persistence on, entering Free Drive
	# must not overwrite the saved chase choice on disk.
	var chase_path := OS.get_temp_dir().path_join("vlacky-freedrive-chase-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_msec()])
	DirAccess.remove_absolute(chase_path)
	_check(Main.GraphicsSettings.save_chase(chase_path, false) == OK, "Chase fixture writes the saved preference")
	_world.graphics_settings_path = chase_path
	_world.language_settings_path = chase_path.get_base_dir().path_join("vlacky-freedrive-language-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_msec()])
	_world.persistence_enabled = true
	var drive = _world._free_drive
	var start_ok: bool = _world.request_free_drive_start(driven.get_instance_id())
	_check(_world.chase_camera and Main.GraphicsSettings.load_chase(chase_path) == false, "Entering Free Drive switches Chase in memory only; the saved preference on disk stays untouched")
	_world.set_chase_camera(false)
	_world.set_chase_camera(true)
	_check(_world.chase_camera and Main.GraphicsSettings.load_chase(chase_path) == false, "Toggling the camera mid-drive to the other value does not persist either")
	_world.persistence_enabled = false
	DirAccess.remove_absolute(chase_path)
	_check(not FileAccess.file_exists(chase_path), "Chase fixture file is cleaned up")
	_check(start_ok and driven.free_drive and driven.road == -1 and driven.edge == -1 and driven.stopped and driven in _world._cars and driven.kind == "car" and not driven.last_road_state.is_empty(), "Free Drive start detaches the same car node (road -1, still in road_cars, road pose saved)")
	_check(not _world.request_free_drive_start(999999), "Free Drive start refuses an unknown vehicle")
	_check(is_nan(_world.world_state.read_heading_ahead(driven.get_instance_id(), 0.4)), "Free Drive heading ahead reports NAN (3D camera follows the live toy heading)")
	drive.brake_held = true
	drive.reverse_held = true
	drive.step(1.0 / 60.0)
	_check(driven.braking() and driven.blinker_lit() == 0, "Free Drive brake lights follow the pedal and the blinker stays dark")
	drive.brake_held = false
	drive.reverse_held = false
	var start_pos := driven.position
	drive.gas_held = true
	_fd_steps(drive, 150)
	_check(is_equal_approx(drive.drive_speed, 110.0) and driven.position.x > start_pos.x + 100.0, "Gas accelerates to the capped toy top speed (%.1f)" % drive.drive_speed)
	# Autosave: a moving toy car marks motion dirty even off-road.
	_world.persistence_enabled = true
	_world._persistence_ready = true
	_world._motion_dirty = false
	_world._process(1.0 / 60.0)
	_check(_world._motion_dirty, "A moving Free Drive car marks _motion_dirty so periodic autosave captures meadow driving")
	_world._persistence_ready = false
	_world.persistence_enabled = false
	_world._motion_dirty = false
	# Steering sign: positive steer (wheel/D key, right) turns clockwise.
	var rot_before := driven.rotation
	drive.steer_input = 1.0
	_fd_steps(drive, 30)
	_check(angle_difference(rot_before, driven.rotation) > 0.15, "Positive steer turns the car clockwise = RIGHT (%0.2f -> %0.2f)" % [rot_before, driven.rotation])
	drive.steer_input = 0.0
	# Brake wins over gas and never crosses into reverse while held.
	drive.reverse_held = true
	var min_speed: float = drive.drive_speed
	for i in 150:
		drive.step(1.0 / 60.0)
		min_speed = minf(min_speed, drive.drive_speed)
	_check(is_equal_approx(drive.drive_speed, 0.0) and min_speed >= -0.001, "Holding brake from forward speed stops at zero without reversing (min %.2f)" % min_speed)
	# Release arms the reverse; pressing brake again reverses to the cap.
	drive.reverse_held = false
	drive.gas_held = false
	_fd_steps(drive, 6)
	drive.reverse_held = true
	_fd_steps(drive, 90)
	_check(is_equal_approx(drive.drive_speed, -26.0), "Two-step reverse: release at a standstill arms, re-press reverses to the cap (%0.1f)" % drive.drive_speed)
	# Reversing with the wheel right swings the rear right (rotation falls).
	rot_before = driven.rotation
	drive.steer_input = 1.0
	_fd_steps(drive, 20)
	_check(angle_difference(rot_before, driven.rotation) < -0.05, "Reversing with a right wheel turns the heading counter-clockwise (rear swings right)")
	drive.steer_input = 0.0
	drive.reverse_held = false
	_fd_steps(drive, 120)
	_check(is_equal_approx(drive.drive_speed, 0.0), "Coasting in reverse settles to a stop")
	# No spinning in place, and the dead zone swallows tiny steer inputs.
	rot_before = driven.rotation
	drive.steer_input = 1.0
	_fd_steps(drive, 30)
	_check(is_equal_approx(driven.rotation, rot_before), "At a standstill the car does not spin in place")
	drive.steer_input = 0.04
	drive.gas_held = true
	_fd_steps(drive, 30)
	_check(is_equal_approx(driven.rotation, rot_before), "A steer inside the dead zone does not turn the moving car")
	# Coast to stop after gas.
	drive.steer_input = 0.0
	drive.gas_held = false
	var coast_from := driven.position
	for i in 300:
		if is_equal_approx(drive.drive_speed, 0.0): break
		drive.step(1.0 / 60.0)
	_check(is_equal_approx(drive.drive_speed, 0.0) and driven.position.distance_to(coast_from) > 12.0, "Releasing gas coasts gently to a stop")
	# Brake-only (Space) never reverses, even after the release arm.
	drive.gas_held = true
	_fd_steps(drive, 60)
	drive.gas_held = false
	drive.brake_held = true
	_fd_steps(drive, 120)
	_check(is_equal_approx(drive.drive_speed, 0.0), "Space braking stops the car")
	drive.brake_held = false
	_fd_steps(drive, 6)
	drive.brake_held = true
	_fd_steps(drive, 60)
	_check(is_equal_approx(drive.drive_speed, 0.0), "Space alone never reverses after arming (two-step is the pedal only)")
	drive.brake_held = false
	# Handback near a road rejoins a lane and resumes AI driving.
	driven.position = Vector2(100, 412)
	driven.rotation = 0.0
	var history_depth := _world._history.size()
	_check(_world.request_free_drive_stop(false) and not driven.free_drive and driven.road >= 0 and not driven.stopped, "Handback near the road rejoins a lane and resumes driving")
	_check(_world._history.size() == history_depth, "Free Drive start/stop pushes no undo entries for the movement itself")
	for i in 120: _world._traffic.step(1.0 / 60.0)
	_check(driven.speed > 1.0, "The handed-back car drives on by itself (speed %.1f)" % driven.speed)
	# --- Full AI isolation ----------------------------------------------------
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(-1500, 400), Vector2(1500, 400)])])
	var ai := _junction_car(0, 800.0, 1)
	var toy := _junction_car(0, 1100.0, 1)
	_world._traffic.adopt_network()
	drive = _world._free_drive
	_check(_world.request_free_drive_start(toy.get_instance_id()), "Isolation fixture: the toy car detaches ahead of the AI car")
	var toy_pos := toy.position
	_check(not _world._traffic._solid_near(ai), "A detached toy car is never a solid patience hold for AI traffic")
	_check(_world._traffic.clear_pose(ai, toy.position, toy.rotation), "A detached toy car never blocks an AI lane pose")
	_check(_world._traffic._leader(ai).is_empty(), "A detached toy car is never the AI leader")
	for i in 480: _world._traffic.step(1.0 / 60.0)
	_check(ai.position.x > toy_pos.x + 60.0 and toy.position == toy_pos, "AI car passes cleanly through the detached toy car's place without stalling (ai x %.0f, toy x %.0f)" % [ai.position.x, toy_pos.x])
	_check(not ai.held and not ai.impatient, "AI car stays calm (no held/impatient) behind a detached toy car")
	# Occupied handback: the toy sits on the AI lane pose; stop must refuse
	# that lane and take the free opposite lane instead.
	toy.position = ai.position
	toy.rotation = ai.rotation
	_check(_world.request_free_drive_stop(false) and toy.road >= 0 and toy.direction == -ai.direction, "Handback rejects the occupied lane and takes the free opposite lane")
	# --- CarParking takeover (entry, exit, fuel) ------------------------------
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	var lot = await _fd_place_parking()
	_check(lot != null, "Parking takeover fixture places the lot")
	if lot != null:
		_world._place_car(Vector2(400, 363))
		var pcar = _world._cars[0]
		_world._parking._start_in(pcar, lot, 0)
		_check(_world._parking._drives.any(func(drive): return drive.car == pcar) and pcar.parked_lot == lot, "Parking entry fixture: the car drives in")
		_check(_world.request_free_drive_start(pcar.get_instance_id()) and pcar.free_drive, "Free Drive takes over mid parking entry")
		_check(not _world._parking._drives.any(func(drive): return drive.car == pcar) and not _world._parking._stays.has(pcar) and pcar.parked_lot == null, "Takeover removes the car from parking plans and frees the stall")
		var entry_pos: Vector2 = pcar.position
		for i in 120:
			_world._parking._process(1.0 / 60.0)
			_world._free_drive.step(1.0 / 60.0)
		_check(pcar.position == entry_pos and pcar.road == -1 and pcar.free_drive, "CarParking never moves or re-binds the taken-over car during parking entry")
		_world.request_free_drive_stop(false)
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	lot = await _fd_place_parking()
	if lot != null:
		_world._place_car(Vector2(400, 363))
		var xcar = _world._cars[0]
		_world._parking._start_in(xcar, lot, 0)
		for i in 60 * 20:
			if _world._parking._drives.is_empty(): break
			_world._parking._move(1.0 / 60.0)
		_check(_world._parking._stays.has(xcar), "Parking exit fixture: the car stands on the stall")
		_world._parking._stays[xcar] = 0.0
		_world._parking._leave(0.5)
		_check(_world._parking._drives.any(func(drive): return drive.car == xcar and not drive.forward), "Parking exit fixture: the car drives out")
		_check(_world.request_free_drive_start(xcar.get_instance_id()) and xcar.free_drive, "Free Drive takes over mid parking exit")
		_check(not _world._parking._drives.any(func(drive): return drive.car == xcar) and not _world._parking._stays.has(xcar), "Exit takeover leaves no parking plan behind")
		var exit_pos: Vector2 = xcar.position
		for i in 120:
			_world._parking._process(1.0 / 60.0)
			_world._free_drive.step(1.0 / 60.0)
		_check(xcar.position == exit_pos and xcar.road == -1 and xcar.free_drive, "CarParking never moves or re-binds the taken-over car during parking exit")
		_world.request_free_drive_stop(false)
	# Fuel-station exit takeover: stand at the pump, leave, take over.
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	var station = await _fd_place_fuel()
	_check(station != null, "Fuel takeover fixture places the station")
	if station != null:
		_tool(Action.CAR)
		_stroke([Vector2(300, 263)])
		var fcar = _world._cars[0]
		_world._parking._start_in(fcar, station, 0)
		for i in 60 * 20:
			if _world._parking._stays.has(fcar): break
			_world._parking._move(1.0 / 60.0)
		_check(_world._parking._stays.has(fcar), "Fuel fixture: the car stands at the pump")
		_world._parking._stays[fcar] = 0.0
		_world._parking._leave(0.5)
		_check(_world._parking._drives.any(func(drive): return drive.car == fcar and drive.get("leave", false)), "Fuel fixture: the car pulls out")
		_check(_world.request_free_drive_start(fcar.get_instance_id()) and fcar.free_drive, "Free Drive takes over the fuel-station exit")
		_check(not _world._parking._drives.any(func(drive): return drive.car == fcar) and not _world._parking._stays.has(fcar) and fcar.parked_lot == null, "Fuel takeover leaves no parking plan behind")
		var fuel_pos: Vector2 = fcar.position
		for i in 120:
			_world._parking._process(1.0 / 60.0)
			_world._free_drive.step(1.0 / 60.0)
		_check(fcar.position == fuel_pos and fcar.road == -1 and fcar.free_drive, "CarParking never moves or re-binds the car leaving the pump")
		_world.request_free_drive_stop(false)
	# --- Handback at a merged crossing group on a closed-road seam -----------
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.TRACK)
	_stroke([Vector2(750, 150), Vector2(750, 900)])
	_stroke([Vector2(790, 150), Vector2(790, 900)])
	var loop := PackedVector2Array([Vector2(750, 300), Vector2(1150, 300), Vector2(1150, 700), Vector2(350, 700), Vector2(350, 300), Vector2(750, 300)])
	_world._roads.replace([loop])
	_world._traffic.adopt_network()
	_world._traffic.rebuild_crossing_blocks()
	_check(not _world._traffic._blocks.is_empty(), "Crossing seam fixture rebuilds merged crossing blocks")
	var parked_train = Main.Train.new()
	parked_train.network = _world._network
	parked_train.setup(_world._tracks[0], Color.RED, 0)
	_world._train_layer.add_child(parked_train)
	_world._trains.append(parked_train)
	parked_train.park_at(150.0)
	parked_train.set_stopped(true)
	parked_train.set_process(false)
	var seam_toy := _junction_car(0, 30.0, 1)
	_world._traffic.adopt_network()
	drive = _world._free_drive
	var network = _world._roads.network
	var seam_at: Dictionary = network.locate(0, 30.0, 1)
	var seam_pose: Dictionary = network.sample_lane(int(seam_at.edge), 1, float(seam_at.progress))
	var far_at: Dictionary = network.locate(0, 900.0, 1)
	var far_pose: Dictionary = network.sample_lane(int(far_at.edge), 1, float(far_at.progress))
	_check(_world.request_free_drive_start(seam_toy.get_instance_id()), "Crossing seam fixture: the toy car detaches beside the crossing")
	_check(not _world._traffic.candidate_pose_clear(seam_toy, 0, 30.0, seam_pose.position, float(seam_pose.direction.angle())), "Candidate inside the merged seam block (closed-road wrap) is refused")
	_check(_world._traffic.candidate_pose_clear(seam_toy, 0, 900.0, far_pose.position, float(far_pose.direction.angle())), "Candidate outside every block and clear of the stopped train is accepted")
	_check(_world.request_free_drive_stop(false) and seam_toy.road == -1 and seam_toy.stopped, "Handback beside the stopped train at the seam stays parked; it never binds into the crossing block")
	var seam_pos := seam_toy.position
	_check(absf(seam_pos.x - 750) > 34 and absf(seam_pos.x - 790) > 34, "Parking clears both tracks at the seam")
	for i in 120: _world._traffic.step(1.0 / 60.0)
	_check(seam_toy.position == seam_pos and seam_toy.road == -1, "The seam-parked toy car is untouched while the train stands")
	# --- Season edit ordering (session ends before the before-capture) -------
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(-1500, 400), Vector2(1500, 400)])])
	var season_car := _junction_car(0, 1400.0, 1)
	_world._traffic.adopt_network()
	drive = _world._free_drive
	var season_before: String = _world._season
	var season_target := "winter" if season_before != "winter" else "summer"
	_check(_world.request_free_drive_start(season_car.get_instance_id()) and season_car.free_drive, "Season fixture: the toy car detaches beside a free lane")
	_world._set_season(season_target)
	_check(not _world.is_free_drive_active() and season_car.road >= 0 and not season_car.stopped and _world._season == season_target, "Setting the season ends Free Drive first and hands back to the lane")
	_world._undo_last_track()
	_check(_world._season == season_before and season_car.road >= 0 and not season_car.free_drive, "Season Undo restores the bound car, never the detached pose")
	_world._redo_last_action()
	_check(_world._season == season_target and season_car.road >= 0, "Season Redo keeps the bound car on the lane")
	# --- Background produce pickup waits out the drive -----------------------
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.TRACK)
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(600, 320)])
	var produce_station = _world._station
	var takers = _world._takers
	takers.set_process(false)
	_world._action_before = _world._capture_history_state()
	var crate := Main.Cargo.new()
	crate.produce = "apple"
	produce_station.add_child(crate)
	crate.place(produce_station, Vector2(-100, -52), false)
	_world._cargo.append(crate)
	_world._commit_object_action()
	_world._action_before = {}
	_world._roads.replace([PackedVector2Array([Vector2(-1500, 400), Vector2(1500, 400)])])
	var driven_far := _junction_car(0, 1400.0, 1)
	_world._traffic.adopt_network()
	drive = _world._free_drive
	_check(_world.request_free_drive_start(driven_far.get_instance_id()), "Produce fixture: Free Drive starts beside the station scene")
	drive.gas_held = true
	_fd_steps(drive, 10)
	var depth_before_pickup := _world._history.size()
	for i in 10: takers._process(0.5)
	Support.advance_animations(self, 2.0)
	_check(_world.is_free_drive_active() and drive.gas_held and crate.visible and crate in _world._cargo, "An NPC arriving at a produce crate during Free Drive does not end the session; the crate waits")
	_check(_world._history.size() == depth_before_pickup, "No history entry is written while the drive is active")
	drive.gas_held = false
	_world.request_free_drive_stop(false)
	for i in 12: takers._process(0.5)
	Support.advance_animations(self, 4.0)
	_check(not crate.visible and crate not in _world._cargo, "The pickup proceeds calmly after the handback")
	# --- Meadow parking, Play return, save/load ------------------------------
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(-1500, 400), Vector2(1500, 400)])])
	var meadow := _junction_car(0, 1500.0, 1)
	_world._traffic.adopt_network()
	drive = _world._free_drive
	_check(_world.request_free_drive_start(meadow.get_instance_id()), "Meadow fixture: the toy car detaches on the road")
	meadow.rotation = PI * 0.5
	drive.gas_held = true
	_fd_steps(drive, 180)
	drive.gas_held = false
	var drove_south := meadow.position.y > 520.0
	_check(drove_south and _world.request_free_drive_stop(false) and meadow.road == -1 and meadow.stopped and not meadow.free_drive, "Far out in the meadow the car stays parked where the child left it (y %.0f)" % meadow.position.y)
	var parked_pos := meadow.position
	for i in 120: _world._traffic.step(1.0 / 60.0)
	_check(meadow.position == parked_pos and meadow.road == -1, "A meadow-parked toy car is untouched by AI traffic steps")
	_check(_world.vehicle_drive_action(meadow.get_instance_id()) == "depart", "A meadow-parked toy car offers Play again")
	_check(_world.request_vehicle_drive(meadow.get_instance_id(), "depart") and meadow.road >= 0 and not meadow.stopped, "Play on a meadow car rejoins the nearest free road lane within reach")
	# Park south again and round-trip the world through WorldStore.
	_check(_world.request_free_drive_start(meadow.get_instance_id()), "Meadow fixture: the toy car detaches again for the save check")
	meadow.rotation = PI * 0.5
	drive.gas_held = true
	_fd_steps(drive, 180)
	drive.gas_held = false
	_world.request_free_drive_stop(false)
	var parked_again := meadow.position
	var data: Dictionary = Main.WorldStore.capture(_world)
	_check(data.version == Main.WorldStore.VERSION and data.cars.size() == 1 and int(data.cars[0].road) == -1 and bool(data.cars[0].stopped), "WorldStore capture uses the current format and writes the meadow car detached and stopped")
	var saved_pos := Vector2(float(data.cars[0].position[0]), float(data.cars[0].position[1]))
	_check(saved_pos.distance_to(parked_again) < 2.0, "The saved record carries the meadow position (%s vs %s)" % [str(saved_pos), str(parked_again)])
	_world = await Support.fresh_world(self, _world, true, true)
	Main.WorldStore.restore(_world, data)
	_check(_world._cars.size() == 1 and _world._cars[0].road == -1 and not _world._cars[0].free_drive and _world._cars[0].position.distance_to(parked_again) < 2.0, "Save/load restores the meadow-parked toy car at its place with no transient session")
	_check(_world._cars[0].last_road_state.is_empty() and _world.vehicle_drive_action(_world._cars[0].get_instance_id()) == "depart", "A restored off-road car offers Play after reload without any transient state")
	_check(_world.request_vehicle_drive(_world._cars[0].get_instance_id(), "depart") and _world._cars[0].road >= 0, "Play rejoins the lane after reload")
	var old_edge: float = _world._scene_bounds(false).end.y + 380.0
	meadow = _world._cars[0]
	drive = _world._free_drive
	var invalid := Main.RoadCar.new()
	invalid.position = Vector2(NAN, 0)
	_check(not drive.start(invalid) and not drive.active, "A non-finite starting pose cannot begin a drive")
	invalid.free()
	_check(_world.request_free_drive_start(meadow.get_instance_id()), "Take over the restored car")
	meadow.rotation = PI * 0.5
	drive.gas_held = true
	var stationary := meadow.transform
	drive.step(INF)
	drive.steer_input = NAN
	drive.step(0.05)
	drive.steer_input = 0.0
	_check(meadow.transform == stationary and drive.drive_speed == 0.0,
		"Non-finite time or steering leaves the detached car still")
	_fd_steps(drive, 900)
	_check(meadow.position.y > old_edge + 500 and drive.drive_speed > 50,
		"Full gas carries the car beyond the former meadow boundary (y %.1f, edge %.1f)" % [meadow.position.y, old_edge])
	var moving := meadow.transform
	var moving_speed: float = drive.drive_speed
	drive.steer_input = NAN
	drive.step(0.05)
	drive.steer_input = 0.0
	drive.gas_throttle = NAN
	drive.step(0.05)
	drive.gas_throttle = 1.0
	drive.drive_speed = NAN
	drive.step(0.05)
	drive.drive_speed = moving_speed
	_check(meadow.transform == moving, "Invalid steering, throttle and speed cannot corrupt a moving pose")
	var far := meadow.position
	_check(_world.request_free_drive_stop() and meadow.road == -1 and meadow.position == far,
		"No automatic return to a distant road")
	data = Main.WorldStore.capture(_world)
	_world = await Support.fresh_world(self, _world, true, true)
	Main.WorldStore.restore(_world, data)
	_check(_world._cars.size() == 1 and _world._cars[0].road == -1 and _world._cars[0].position.distance_to(far) < 0.1,
		"A detached car beyond the old boundary stays there after reload")
	meadow = _world._cars[0]
	meadow.position = Vector2(22000, -23000)
	_world._return_to_railway()
	var center := _world._camera.position + _world._toolbar.safe_view_rect().get_center() / _world._camera.zoom
	_check(center.distance_to(Vector2(0, 400)) < 1 and _world._scene_bounds().has_point(meadow.position),
		"Home centres the road while full scene bounds still include the distant car")
	_world._choose_cinema_target()
	_check(absf(_world._cinema_point.y - 400) < 32 and absf(_world._cinema_point.x) < 1540,
		"Idle Cinema chooses a point in the layout")
	var id := meadow.get_instance_id()
	_check(_world.vehicle_drive_action(id) == "depart" and _world.request_vehicle_drive(id, "depart")
		and meadow.road == 0 and not meadow.stopped, "Play explicitly returns a distant car to the available road")


func _free_drive_throttle_and_inertia() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(-2600, 0), Vector2(2600, 0)])])
	var car := _junction_car(0, 1600.0, 1)
	_world._traffic.adopt_network()
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()), "The throttle fixture starts Free Drive")
	var tick := 1.0 / 60.0

	var throttle_script := preload("res://scripts/free_drive.gd")
	_check(is_equal_approx(throttle_script.MIN_THROTTLE_SHARE, 0.22) and is_equal_approx(throttle_script.THROTTLE_CURVE, 1.35)
		and is_equal_approx(throttle_script.throttle_share(0.0), 0.22) and is_equal_approx(throttle_script.throttle_share(1.0), 1.0)
		and is_equal_approx(throttle_script.throttle_share(0.5), lerpf(0.22, 1.0, pow(0.5, 1.35)))
		and is_equal_approx(throttle_script.throttle_share(-1.0), 0.22) and is_equal_approx(throttle_script.throttle_share(2.0), 1.0),
		"Throttle share: bottom crawls at 0.22, top reaches 1, middle follows the progressive curve")
	_check(throttle_script.MAX_FORWARD_SPEED == 110.0 and throttle_script.MAX_REVERSE_SPEED == 26.0 and throttle_script.MEADOW_SPEED_FACTOR == 0.80
		and throttle_script.ACCEL == 72.0 and throttle_script.COAST_DECEL == 17.0 and throttle_script.BRAKE_DECEL == 165.0,
		"The speedometer leaves the Free Drive speeds and inertia alone")
	_check(is_equal_approx(throttle_script.speed_to_kmh(110.0), 49.5) and is_equal_approx(throttle_script.speed_to_kmh(-82.5), 37.125)
		and throttle_script.display_kmh(0.6) == 0 and throttle_script.display_kmh(1.2) == 1 and throttle_script.display_kmh(110.0) == 50
		and throttle_script.display_kmh(82.5) == 37 and throttle_script.display_kmh(-26.0) == 12
		and throttle_script.display_kmh(NAN) == 0 and throttle_script.display_kmh(INF) == 0,
		"Map speeds convert to whole km/h on the toy scale")
	_check(throttle_script.max_forward_speed_for("car") == 110.0 and throttle_script.max_forward_speed_for("bus") == 110.0
		and is_equal_approx(throttle_script.max_forward_speed_for("truck"), 82.5),
		"Each vehicle kind has its own speedometer top speed")
	drive.drive_speed = 82.5
	var car_share := drive.speedometer_ratio()
	car.kind = "bus"
	var bus_share := drive.speedometer_ratio()
	car.kind = "truck"
	var truck_share := drive.speedometer_ratio()
	car.kind = "car"
	drive.drive_speed = 0.0
	_check(is_equal_approx(car_share, 0.75) and is_equal_approx(bus_share, 0.75) and is_equal_approx(truck_share, 1.0),
		"The speedometer ratio follows the driven vehicle's own top speed")
	var still := true
	for speed in [0.0, 0.4, 0.5, -0.5]:
		drive.drive_speed = speed
		still = still and drive.speedometer_ratio() == 0.0 and not drive.is_reversing()
	drive.drive_speed = -0.6
	var creeping := drive.speedometer_ratio() > 0.0 and drive.is_reversing()
	drive.drive_speed = -INF
	_check(still and creeping and drive.speedometer_ratio() == 0.0 and not drive.is_reversing(),
		"Standing within the stop threshold shows no bar, and a broken speed never reads as reversing")
	drive.drive_speed = 0.0

	drive.gas_held = true
	drive.gas_throttle = 0.0
	_fd_steps(drive, 95)
	_check(absf(drive.drive_speed - 24.2) < 0.01, "Bottom of Gas drives forward at 24.2 on asphalt")
	drive.gas_throttle = 0.5
	_fd_steps(drive, 45)
	_check(absf(drive.drive_speed - 110.0 * throttle_script.throttle_share(0.5)) < 0.01, "The middle of Gas gives the curved intermediate asphalt speed")
	drive.gas_throttle = 1.0
	_fd_steps(drive, 45)
	_check(is_equal_approx(drive.drive_speed, 110.0), "Top of Gas reaches 110 on asphalt")
	drive.gas_throttle = 0.0
	drive.step(tick)
	var smooth: bool = absf(drive.drive_speed - (110.0 - 17.0 * 1.4 * tick)) < 0.001 and not car.braking()
	for i in 230:
		var before := drive.drive_speed
		drive.step(tick)
		smooth = smooth and drive.drive_speed <= before and drive.drive_speed >= 24.2 - 0.001 and not car.braking()
	_check(smooth and absf(drive.drive_speed - 24.2) < 0.01, "Sliding Gas down eases to the 24.2 crawl without lighting the brakes")

	car.position.y = 70.0
	_fd_steps(drive, 220)
	_check(absf(drive.drive_speed - 19.36) < 0.01, "Bottom of Gas settles at 19.36 on meadow")
	drive.gas_throttle = 1.0
	_fd_steps(drive, 90)
	_check(absf(drive.drive_speed - 88.0) < 0.01, "Top of Gas settles at 88 on meadow")
	_check(throttle_script.display_kmh(drive.drive_speed) == 40 and absf(drive.speedometer_ratio() - 0.8) < 0.001,
		"Flat out on the meadow reads 40 km/h without rescaling the speedometer")

	car.position.y = 0.0
	_fd_steps(drive, 240)
	drive.gas_held = false
	_fd_steps(drive, 60)
	_check(absf(drive.drive_speed - 93.0) < 0.01 and not car.braking(), "Coasting from 110 loses just 17 in the first second")
	_fd_steps(drive, 300)
	_check(absf(drive.drive_speed - 8.0) < 0.01, "After six seconds of coasting the car is still gliding at speed 8")
	_fd_steps(drive, 30)
	_check(is_zero_approx(drive.drive_speed), "Coasting comes to rest after about six and a half seconds")

	drive.gas_held = true
	_fd_steps(drive, 90)
	_check(absf(drive.drive_speed - 108.0) < 0.01, "Full Gas accelerates by 72 per second")
	_fd_steps(drive, 2)
	drive.steer_input = 1.0
	drive.step(tick)
	_check(absf(car.rotation - 110.0 / 56.0 * tick) < 0.001, "Full-speed steering uses the wider 56-unit turn radius")
	drive.steer_input = 0.0
	drive.gas_held = false
	drive.brake_held = true
	_fd_steps(drive, 39)
	_check(absf(drive.drive_speed - 2.75) < 0.01 and car.braking(), "The brake sheds 165 per second and lights the brake lamps")
	drive.step(tick)
	_check(is_zero_approx(drive.drive_speed), "A brake from 110 stops in 40 ticks at 60 Hz")

	# Stage B: live steering-mode switches through the real HUD keep
	# the held Gas finger, the speed and the two-step reverse arm.
	var DrivingHUDScript := preload("res://scripts/view3d/driving_hud.gd")
	var hud = DrivingHUDScript.new()
	_world.add_child(hud)
	hud.set_process(false)
	hud.set_active(true, drive)
	hud.layout(Vector2(1280, 720), 1.0, 0.0)
	drive.drive_speed = 60.0
	drive._reverse_armed = true
	var gas_press := InputEventScreenTouch.new()
	gas_press.device = 0
	gas_press.index = 5
	gas_press.pressed = true
	gas_press.position = hud.gas_rect.get_center()
	_check(hud.handle(gas_press) and hud._gas_pointer == 5 and drive.gas_held, "Stage B fixture: a finger holds Gas through the HUD")
	for switch_mode in ["arrows", "tilt", "wheel"]:
		hud.set_steering_mode(switch_mode)
		_check(hud._gas_pointer == 5 and hud.gas_held and drive.gas_held and is_equal_approx(drive.drive_speed, 60.0) and drive._reverse_armed and hud._wheel_pointer == -2 and hud._arrow_pointer == -2 and hud._horn_pointer == -2, "Switching steering to %s keeps Gas held, speed 60 and the reverse arm" % switch_mode)
	var gas_release := InputEventScreenTouch.new()
	gas_release.device = 0
	gas_release.index = 5
	gas_release.pressed = false
	gas_release.position = hud.gas_rect.get_center()
	hud.handle(gas_release)
	drive.drive_speed = 0.0
	drive.gas_held = false
	drive.brake_held = false
	drive.reverse_held = true
	_fd_steps(drive, 60)
	_check(drive.drive_speed < -10.0, "The two-step reverse still engages after live mode switches")
	hud.set_active(false)
	_world.remove_child(hud)
	hud.queue_free()


func _protected_drive_motion() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()), "Protected movement starts in clear meadow")
	var grid := drive.obstacles
	grid._box(Transform2D.IDENTITY, Rect2(80, -400, 18, 800), Vector2(0, 1.4))
	drive.gas_held = true
	_fd_steps(drive, 180)
	var stopped := car.position
	_check(stopped.x > 62 and stopped.x < 64 and absf(stopped.y) < 0.1 and drive.drive_speed < 1 and grid.pose_clear(stopped, car.rotation), "Head-on contact stops on the clear side of a wall (%s)" % stopped)
	_fd_steps(drive, 60)
	_check(car.position.distance_to(stopped) < 0.1, "Holding Gas at a wall neither creeps through nor bounces")
	drive.gas_held = false
	drive.step(1.0 / 60.0)
	drive.reverse_held = true
	_fd_steps(drive, 60)
	_check(car.position.x < stopped.x - 10, "The car backs away immediately after the deliberate reverse gesture")

	drive.reverse_held = false
	drive.gas_held = true
	drive.drive_speed = 0.0
	car.position = Vector2.ZERO
	car.rotation = PI * 0.25
	_fd_steps(drive, 180)
	_check(car.position.x > 64 and car.position.x < 68 and car.position.y > 105 and drive.drive_speed > 45 and grid.pose_clear(car.position, car.rotation),
		"Glancing contact keeps the tangent, heading and a clear capsule (%s)" % car.position)

	grid._box(Transform2D.IDENTITY, Rect2(-400, 115, 480, 18), Vector2(0, 1.4))
	car.position = Vector2.ZERO
	drive.drive_speed = 0.0
	_fd_steps(drive, 180)
	var corner := car.position
	_fd_steps(drive, 60)
	_check(corner.x > 64 and corner.x < 68 and corner.y > 99 and corner.y < 103 and car.position.distance_to(corner) < 0.2
		and drive.drive_speed < 1 and grid.pose_clear(car.position, car.rotation), "Two walls stop a glancing car in the corner without jitter (%s)" % corner)
	drive.gas_held = false
	drive.step(1.0 / 60.0)
	drive.reverse_held = true
	drive.steer_input = 1.0
	_fd_steps(drive, 60)
	_check(car.position.x < corner.x - 7 and car.position.y < corner.y - 7 and grid.pose_clear(car.position, car.rotation), "Reverse with steering clears the two-wall corner")

	# Both loop seams and narrow features remain covered by bounded substeps.
	grid._round(Vector2(-40, 20), Vector2(-40, 20), 2, Vector2(0, 0.7))
	car.position = Vector2(-75, 20)
	car.rotation = 0
	drive.reverse_held = false
	drive.steer_input = 0
	drive.gas_held = true
	drive.drive_speed = 110.0
	for i in 12: drive.step(0.1)
	_check(car.position.x < -57 and grid.pose_clear(car.position, car.rotation), "Long frames cannot tunnel through a narrow trunk")

	# Force overlap after attachment so the one-shot recovery cannot move the fixture.
	car.position = Vector2(-40, 20)
	car.rotation = 0.0
	drive.drive_speed = 0.0
	drive.gas_held = false
	drive.step(1.0 / 60.0)
	var previous_depth := grid.penetration(car.position, car.rotation)
	drive.reverse_held = true
	var backed_out := previous_depth > 0.0
	for i in 65:
		drive.step(1.0 / 60.0)
		var depth := grid.penetration(car.position, car.rotation)
		backed_out = backed_out and (previous_depth == 0.0 or depth < previous_depth)
		previous_depth = depth
	_check(backed_out and previous_depth == 0.0 and car.position.x < -57.0,
		"Each deliberate reverse substep reduces a forced trunk overlap until the car clears it")

	car.position = Vector2(85, 0)
	car.rotation = 0.0
	drive.drive_speed = 0.0
	_fd_steps(drive, 95)
	_check(car.position.x < 64.0 and grid.pose_clear(car.position, car.rotation), "A car forced partway through a wall can still reverse out")

	# Static obstacles still stop the car beyond the scene it started in.
	grid._box(Transform2D.IDENTITY, Rect2(-800, -100, 18, 200), Vector2(0, 1.4))
	for i in 350: drive.step(0.1)
	_check(car.position.x < -750 and car.position.x > -782 and grid.pose_clear(car.position, car.rotation),
		"Reversing far from the starting place stops at the actual wall (%s)" % car.position)
	_world.request_free_drive_stop()
	_world._return_to_railway()
	var center := _world._camera.position + _world._toolbar.safe_view_rect().get_center() / _world._camera.zoom
	_check(center.distance_to(car.position) < 1, "With no layout, Home still finds the detached car")
	_check(not _world.request_vehicle_drive(car.get_instance_id(), "depart") and car.road == -1
		and _world._toolbar._play_notice.visible, "Play with no road keeps the car parked and explains how to return it")

	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(-900, 0), Vector2(900, 0)])])
	car = _junction_car(0, 900, 1)
	_world._traffic.adopt_network()
	drive = _world._free_drive
	_world.request_free_drive_start(car.get_instance_id())
	var highway_speed := 110.0
	drive.gas_held = true
	_fd_steps(drive, 110)
	_check(is_equal_approx(drive.drive_speed, highway_speed), "The confirmed asphalt reaches full forward speed")
	car.position.y = 27.0
	drive.step(1.0 / 60.0)
	_check(drive._on_asphalt, "Road classification stays on inside the outside hysteresis band")
	car.position.y = 29.0
	drive.step(1.0 / 60.0)
	_check(not drive._on_asphalt and drive.drive_speed < highway_speed and drive.drive_speed > highway_speed - 1.0, "Leaving asphalt begins a gradual speed transition")
	car.position.y = 25.0
	_fd_steps(drive, 170)
	_check(not drive._on_asphalt and absf(drive.drive_speed - highway_speed * drive.MEADOW_SPEED_FACTOR) < 0.1, "Meadow speed settles below road speed through the inside hysteresis band")
	car.position.y = 23.0
	drive.step(1.0 / 60.0)
	_check(drive._on_asphalt and drive.drive_speed < highway_speed * drive.MEADOW_SPEED_FACTOR + 1.0, "Re-entering the road blends speed back without a jump")

	# Give the detached car a stationary overlap while an AI car traverses it.
	var ai := _junction_car(0, 830, 1)
	_world._traffic.adopt_network()
	ai.stopped = false
	car.position = Vector2(0, ai.position.y)
	car.rotation = 0.0
	var parked := car.position
	var overlapped := false
	for i in 300:
		_world._traffic.step(1.0 / 60.0)
		if ai.position.distance_to(parked) < 6: overlapped = true
	_check(overlapped and ai.position.x > 60 and car.position == parked, "AI passes through the detached body without moving it")

	var lane := Vector2(450, 0)
	drive.obstacles._box(Transform2D.IDENTITY, Rect2(lane - Vector2(30, 25), Vector2(60, 50)), Vector2(0, 1.4))
	_check(drive.find_rejoin_pose(lane, 65.0, car).is_empty(), "Handback refuses the nearest lanes when their capsules are obstructed")
	_check(not drive.find_rejoin_pose(Vector2(590, 0), 65.0, car).is_empty(), "Handback still offers an unobstructed nearby lane")
	car.position = Vector2(lane.x, 17000)
	_world.request_free_drive_stop()
	_check(car.road == -1 and _world.request_vehicle_drive(car.get_instance_id(), "depart")
		and car.road == 0 and drive.obstacles.pose_clear(car.position, car.rotation),
		"Explicit Play can use clear road beside a blocked projection without binding inside the obstacle")


func _protected_drive_geometry() -> void:
	await _fresh()
	var state := Main.WorldState.Geometry.new()
	state.season = "winter"
	var locations := {"fuel": Vector2.ZERO, "bus_terminal": Vector2(500, 0), "playground": Vector2(1000, 0), "garden": Vector2(1500, 0), "rocks": Vector2(1950, 0), "depot": Vector2(2200, 0), "lamp": Vector2(3550, 0), "snowman": Vector2(3650, 0)}
	for kind in locations:
		var feature := Main.WorldState.FeatureData.new()
		feature.kind = kind
		feature.transform = Transform2D(0.0, locations[kind])
		if kind == "rocks": feature.stones = [{"center": Vector2.ZERO, "radius": Vector2(12, 9), "height": 18.0}]
		state.features.append(feature)
	var station := Main.WorldState.FeatureData.new()
	station.transform = Transform2D(0.0, Vector2(2500, 0))
	state.stations.append(station)
	state.streams = [PackedVector2Array([Vector2(2800, -180), Vector2(2800, 180)])]
	state.pools = [Vector2(2800, 0)]
	state.lakes = [PackedVector2Array([Vector2(3150, 0), Vector2(3370, 0), Vector2(3370, 220), Vector2(3150, 220)])]
	_world._streams.lakes = state.lakes.duplicate()
	_world._streams.pools = state.pools.duplicate()
	_world._streams.replace(state.streams)
	var grid := Obstacles.new()
	# A road bridge over the stream, clear of the pond.
	state.roads = [PackedVector2Array([Vector2(2600, -120), Vector2(3000, -120)])]
	state.road_bridges = [{"road": 0, "interval": Vector2(170, 230)}]
	grid.build(state, _world._streams.pond_banks(), 1, 2)
	_check(grid.pose_clear(Vector2(0, 0), 0) and not grid.pose_clear(Vector2(106, 30), 0), "The fuel forecourt is drivable and its booth is solid")
	_check(not grid.pose_clear(Vector2(22, 15), 0) and not grid.pose_clear(Vector2(-66, 22), 0) and grid.pose_clear(Vector2(-66, -2), 0), "Fuel pumps and canopy pillars have individual footprints, none on the side of the road")
	_check(grid.pose_clear(Vector2(626, 81), 0) and not grid.pose_clear(Vector2(626, 0), 0) and not grid.pose_clear(Vector2(746, 28), PI * 0.5),
		"The terminal loop remains clear around the island and shelter")
	_check(grid.pose_clear(Vector2(1000, 115), PI * 0.5) and grid.pose_clear(Vector2(1070, 115), PI * 0.5)
		and grid.pose_clear(Vector2(1190, -40), 0), "The unfenced playground perimeter stays drivable")
	_check(not grid.pose_clear(Vector2(1002, 46), 0) and not grid.pose_clear(Vector2(872, -65), 0)
		and not grid.pose_clear(Vector2(1146, -70), 0) and not grid.pose_clear(Vector2(1037, -42), 0)
		and not grid.pose_clear(Vector2(1113, 8), 0) and not grid.pose_clear(Vector2(868, 94), 0),
		"Visible playground equipment and both tree trunks block the car")
	_check(grid.pose_clear(Vector2(1500, 104), PI * 0.5) and not grid.pose_clear(Vector2(1580, 104), PI * 0.5)
		and not grid.pose_clear(Vector2(1463, -5), 0), "The garden entrance stays open alongside the fence and beds")
	_check(not grid.pose_clear(Vector2(1950, 0), 0) and grid.pose_clear(Vector2(1950, 28), 0), "A visible rock blocks its own footprint only")
	_check(grid.pose_clear(Vector2(2128, 0), 0) and not grid.pose_clear(Vector2(2170, 38), 0), "Depot checks the side walls and leaves the hall entry open")
	_check(grid.pose_clear(Vector2(2500, 0), 0) and not grid.pose_clear(Vector2(2500, -105), 0), "Station walls block and the open platform remains drivable")
	_check(not grid.pose_clear(Vector2(3220, 80), 0) and not grid.pose_clear(Vector2(3140, 90), 0)
		and grid.pose_clear(Vector2(3130, -20), 0), "Lake interior and shore block, with open ground at the rounded outside corner")
	_check(not grid.pose_clear(Vector2(2816, 90), PI * 0.5), "A confirmed stream blocks its strip")
	_check(not grid.pose_clear(Vector2(2843, 0), PI * 0.5) and grid.pose_clear(Vector2(2843, 147), PI * 0.5),
		"The pond bank blocks beyond the stream strip and tapers back to its normal width")
	var over := Vector2(2800, -120)
	var deck := grid.bridges.support_at(over)
	_check(deck != null and deck.road == 0 and not grid.pose_clear(over, 0.0),
		"The stream under a bridge stays closed to a car that is not carried by the deck")
	_check(deck != null and grid.pose_clear(over, 0.0, deck) and not grid.pose_clear(over + Vector2(0, 24), 0.0, deck),
		"A carried car ignores the water and meets the side rail of the deck")

	var lamp := Vector2(3550, 0)
	var snowman := Vector2(3650, 0)
	_check(not grid.pose_clear(lamp, 0.0) and grid.pose_clear(lamp + Vector2(0, 17), 0.0),
		"The lamp foot and post block locally without turning the overhanging head into a wall")
	_check(not grid.pose_clear(snowman, 0.0) and grid.pose_clear(snowman + Vector2(0, 20), 0.0),
		"The standing snowman's round base blocks only its footprint")
	var lamp_from := DriveView.point(lamp - Vector2(0, 32), 1.4)
	var lamp_to := DriveView.point(lamp + Vector2(0, 32), 1.4)
	_check(grid.camera_fraction(lamp_from, lamp_to, 0.05) < 1.0 and grid.camera_fraction(lamp_from + Vector3.UP, lamp_to + Vector3.UP, 0.05) == 1.0,
		"Chase sees the lamp post up to its model height")
	var snow_from := DriveView.point(snowman - Vector2(0, 32), 0.7)
	var snow_to := DriveView.point(snowman + Vector2(0, 32), 0.7)
	_check(grid.camera_fraction(snow_from, snow_to, 0.05) < 1.0 and grid.camera_fraction(snow_from + Vector3.UP, snow_to + Vector3.UP, 0.05) == 1.0,
		"Chase sees the winter snowman's model height")
	state.season = "summer"
	grid.build(state, _world._streams.pond_banks(), 1, 2)
	_check(grid.pose_clear(snowman, 0.0), "The snowman's low summer remains stay pass-through")

	var p := Vector2(3800, 0)
	grid._polygon(PackedVector2Array([p, p, p + Vector2(40, 0), p + Vector2(40, 40), p + Vector2(0, 40)]), Vector2(0, 1))
	_check(not grid.pose_clear(p, 0.0), "Duplicate polygon vertices cannot erase a contact normal")

	await _protected_tree_parity()


func _protected_tree_parity() -> void:
	# Fixture signatures recorded on Stage 1 before extraction, including a
	# rejected candidate, two forest varieties, bushes and negative chunks.
	var state := Main.WorldState.Geometry.new()
	state.season = "autumn"
	for y in range(-4, 5):
		for x in range(-5, 6):
			state.landscape[Vector2i(x, y)] = "field" if x == 4 else "forest"
	state.roads = [PackedVector2Array([Vector2(-300, -24), Vector2(280, 46)])]
	state.walkways = [PackedVector2Array([Vector2(-108, -250), Vector2(-80, 260)])]
	state.lakes = [PackedVector2Array([Vector2(45, 80), Vector2(148, 77), Vector2(155, 175), Vector2(60, 200)])]
	var house := Main.WorldState.FeatureData.new()
	house.kind = "cottage"
	house.transform = Transform2D(0.7, Vector2(0, -104))
	state.features.append(house)
	var renderer := DriveView.new()
	renderer.model_lod_enabled = true
	root.add_child(renderer)
	renderer.model_lod.configure(renderer)
	renderer.field_crops.begin(renderer)
	await renderer.scenery.build(renderer, state)
	var baseline := {"trunk": [91, 856505459], "cone": [108, 3451213267], "crown": [55, 3777349680], "shrub": [10, 1522788436]}
	var grid := Obstacles.new()
	grid.build(state, [], renderer.options.lake_style, renderer.options.trunk_style)
	var trunks := {}
	for shape in grid._shapes:
		if shape.polygon.is_empty() and not shape.water:
			var at := DriveView.point(shape.a, shape.height.y * 0.5)
			trunks[Vector3i((at * 10000).round())] = true
	for kind in baseline:
		var poses := []
		for batch in renderer.scenery._batches.get(kind, {}).values():
			for pose in batch.poses:
				var at: Vector3 = pose.origin
				poses.append(Vector3i((at * 10000).round()))
		_check([poses.size(), hash(poses)] == baseline[kind], "%s placement preserves the Stage 1 world and random sequence" % kind)
		if kind == "trunk":
			_check(poses.size() == trunks.size() and poses.all(func(at): return trunks.has(at)), "Every rendered trunk matches one indexed obstacle, with bushes excluded")
	renderer.queue_free()


func _protected_drive_history() -> void:
	await _fresh()
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = Vector2(330, 300)
	var original := car.position
	var drive := _world._free_drive
	drive.ensure_obstacles()
	var built_before := _world._features.size()
	_world._select_tool(Action.COTTAGE)
	_mouse(true, _screen(original))
	_check(not drive.car_overlaps(car) and car.position == original and _world._features.size() == built_before, "The live cottage preview cannot displace or block a parked car")
	_mouse(false, _screen(original))
	drive.ensure_obstacles()
	var pushed := car.position
	_check(_world._features.size() == built_before + 1 and pushed.distance_to(original) > 10
		and not drive.car_overlaps(car) and not drive.obstacles.pose_clear(original, car.rotation), "A confirmed cottage takes priority and nudges the parked car clear")
	_world._undo_last_track()
	drive.ensure_obstacles()
	_check(_world._features.size() == built_before and car.position == original and not drive.car_overlaps(car), "One Undo removes the cottage and restores the original parking pose")
	_world._redo_last_action()
	drive.ensure_obstacles()
	_check(_world._features.size() == built_before + 1 and car.position == pushed and not drive.car_overlaps(car), "One Redo restores both the cottage and the recovered parking pose")

	var snapshot := Main.WorldStore.capture(_world)
	snapshot.cars[0].position = [original.x, original.y]
	await _fresh()
	drive = _world._free_drive
	Main.WorldStore.restore(_world, snapshot)
	var restored: Node2D = _world._cars[0]
	_check(restored.position.distance_to(original) > 10 and not drive.car_overlaps(restored) and restored.road == -1, "Loading an overlapping parked pose recovers once without changing the saved schema")

	var forest_at := Vector2(554, 344)
	_world._select_tool(Action.FOREST)
	_tap_world(forest_at)
	drive.ensure_obstacles()
	var shape_count := drive.obstacles._shapes.size()
	_world._undo_last_track()
	drive.ensure_obstacles()
	_check(drive.obstacles._shapes.size() < shape_count, "Forest Undo removes its derived trunks")
	_world._redo_last_action()
	drive.ensure_obstacles()
	_check(drive.obstacles._shapes.size() == shape_count, "Forest Redo restores its derived trunks")


func _protected_drive_invalidation() -> void:
	await _fresh()
	_tool(Action.TRACK)
	_stroke([Vector2(350, 150), Vector2(850, 150)])
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(_world._tracks[0], Color.RED, 0)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.park_at(150.0)
	train.set_process(false)
	var car := _junction_car(-1, 0, 1)
	car.position = Vector2(430, 300)
	car.stopped = true
	_check(_world.request_free_drive_start(car.get_instance_id()), "The grid reuse fixture starts Free Drive")
	var drive := _world._free_drive
	var grid := drive.obstacles
	var pin := Vector2(600, 400)
	grid._round(pin, pin, 5.0, Vector2(0, 0.8))
	var marker: Obstacles.Shape = grid._shapes.back()
	var train_id := train.get_instance_id()
	var locomotive_id: int = train.cars[0].get_instance_id()
	var accepted := _world.request_vehicle_speed(locomotive_id, 1)
	accepted = _world.request_train_action(train_id, "honk") and accepted
	accepted = _world.request_train_auto(locomotive_id) and accepted
	accepted = _world.request_train_action(train_id, "stop") and accepted
	var ready_after_notifications := grid.ready
	drive.step(1.0 / 60.0)
	_check(accepted and ready_after_notifications and drive.active and grid._shapes.has(marker),
		"Train speed, horn, auto-drive and stop preserve the ready grid during Free Drive")

	_world.request_free_drive_stop()
	_check(_world.request_vehicle_turn(locomotive_id) and car.road == -1 and grid.ready and grid._shapes.has(marker),
		"A committed train action skips parked-car recovery and preserves the grid")
	_world._undo_last_track()
	drive.ensure_obstacles()
	_check(grid._shapes.has(marker), "Undo of a train action preserves the obstacle grid")
	_world._redo_last_action()
	drive.ensure_obstacles()
	_check(grid._shapes.has(marker), "Redo of a train action preserves the obstacle grid")

	_tool(Action.TRACK)
	_stroke([Vector2(440, 470), Vector2(840, 470)])
	_check(not grid.ready and grid._shapes.has(marker), "A confirmed track edit dirties clearance lazily around a meadow-parked car")
	drive.ensure_obstacles()
	_check(grid.ready and not grid._shapes.has(marker), "The next obstacle query builds from the confirmed track change")


## Stage 3: a road over a stream, with its automatic bridge.
func _stream_bridge_world() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._streams.replace([PackedVector2Array([Vector2(500, 150), Vector2(500, 650)])])
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	_world._traffic.adopt_network()


## Puts the driven car somewhere on open ground, standing still.
func _place_driven(drive, at: Vector2, angle: float) -> void:
	drive.car.position = at
	drive.car.rotation = angle
	drive.car.support_road = -1
	drive.support = null
	drive.drive_speed = 0.0
	drive.steer_input = 0.0


func _connected_bridges() -> void:
	await _stream_bridge_world()
	_check(_world.world_state.road_bridges.size() == 1, "Stage 3 fixture: the road over the stream has a bridge")
	var car := _junction_car(0, 100.0, 1)
	_world._traffic.adopt_network()
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()) and drive.support == null, "A car taken over on level road is not carried")
	drive.gas_held = true
	var peak := 0.0
	var unbound := true
	var drift := 0.0
	for i in 600:
		drive.step(1.0 / 60.0)
		drift = maxf(drift, absf(car.position.y - 413.0))
		if drive.support != null:
			peak = maxf(peak, drive.support.height)
			unbound = unbound and car.road == -1 and car.live_support()
		if car.position.x > 700: break
	_check(peak > 0.4 and unbound, "Driving up the ramp carries the still unbound car onto the deck (peak %.2f)" % peak)
	_check(car.position.x > 700 and drive.support == null and not car.live_support() and drift < 1.0,
		"The deck lets the car down on the far side without pushing it aside")

	# Soft side rails on both sides of the deck.
	for side in [1.0, -1.0]:
		_place_driven(drive, Vector2(250, 400 + side * 10), 0.0)
		for i in 600:
			drive.step(1.0 / 60.0)
			if car.position.x >= 455: break
		car.rotation = side * 0.35
		var widest := 0.0
		var carried := true
		var from := car.position.x
		for i in 45:
			drive.step(1.0 / 60.0)
			widest = maxf(widest, (car.position.y - 400.0) * side)
			carried = carried and drive.support != null
		_check(carried and widest > 14.0 and widest < 19.0 and car.position.x > from + 30,
			"The side rail holds the car on the deck while it slides along (side %d, widest %.1f)" % [int(side), widest])

	# Heading for the ramp from the side or for the water beside the bridge.
	for start in [[Vector2(420, 320), PI * 0.5], [Vector2(420, 480), -PI * 0.5], [Vector2(400, 340), 0.0]]:
		_place_driven(drive, start[0], start[1])
		var attached := false
		for i in 240:
			drive.step(1.0 / 60.0)
			attached = attached or drive.support != null
		_check(not attached and drive.obstacles.pose_clear(car.position, car.rotation)
			and (absf(car.position.y - 400.0) > 32.0 or car.position.x < 462.0),
			"Neither a ramp side nor the water lifts the car onto the bridge (%v)" % car.position)

	# Taking over a car that stands on the deck, and handing it back there.
	await _stream_bridge_world()
	car = _junction_car(0, 400.0, 1)
	_world._traffic.adopt_network()
	drive = _world._free_drive
	var on_deck := car.position
	_check(_world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: a car on the bridge starts Free Drive")
	_check(drive.support != null and drive.support.height > 0.4 and car.position == on_deck and car.road == -1 and car.live_support(),
		"A car taken over on the bridge stays on its deck over the water")
	_check(not drive.car_overlaps(car), "The carried car is clear of the water below")
	var saved: Dictionary = Main.WorldStore.capture(_world).cars[0]
	_check(not saved.keys().any(func(key): return str(key).begins_with("support")), "The deck under the car never reaches the saved world")
	_world.request_free_drive_stop()
	_check(car.road == 0 and car.position.distance_to(on_deck) < 48 and car.support_road == -1,
		"A car stopped on a clear bridge lane rejoins it there")


## A raised junction fixture (roads as point arrays, bridges as
## [{"road", "interval"}]) as a bare obstacle grid for guard queries.
func _junction_grid(roads: Array, bridges: Array):
	var state := Main.WorldState.Geometry.new()
	for road in roads: state.roads.append(PackedVector2Array(road))
	for bridge in bridges: state.road_bridges.append(bridge)
	var grid := Obstacles.new()
	grid.build(state, [], 1, 2)
	return grid


## The pursuit path of a turn: straight from `from`, an arc of `radius`
## round `corner`, then straight to `to`.
func _junction_turn_path(from: Vector2, corner: Vector2, to: Vector2, radius: float) -> Curve2D:
	var u := (from - corner).normalized()
	var v := (to - corner).normalized()
	var half := absf(u.angle_to(v)) * 0.5
	var t := radius / tan(half)
	var curve := Curve2D.new()
	curve.add_point(from)
	if half <= 1.56:
		var p := corner + u * t
		var q := corner + v * t
		var arc := Curve2D.new()
		var k := 4.0 / 3.0 * tan((PI - 2.0 * half) * 0.25) * radius
		arc.add_point(p, Vector2.ZERO, -u * k)
		arc.add_point(q, -v * k, Vector2.ZERO)
		for point in arc.get_baked_points(): curve.add_point(point)
	curve.add_point(to)
	return curve


## Drives the driven vehicle of `drive` along the turn path and reports
## {done, stalls, saw_support, lost, max_height_jump}: `lost` counts steps
## without support while the car is still over the raised plateau, and
## `max_height_jump` is the largest per-step support height change while
## carried (a road change at the junction must not jump by more than the
## same-deck tolerance).
func _drive_junction_turn(drive, from: Vector2, corner: Vector2, to: Vector2, radius: float, speed: float, lookahead: float) -> Dictionary:
	var car = drive.car
	car.position = from
	car.rotation = (corner - from).angle()
	drive.support = drive.obstacles.bridges.support_at(from)
	drive.drive_speed = 0.0
	drive.clear_inputs()
	var curve := _junction_turn_path(from, corner, to, radius)
	var result := {"done": false, "stalls": 0, "saw_support": drive.support != null, "lost": 0, "max_height_jump": 0.0}
	var previous_height := -1.0
	for i in 1200:
		if car.position.distance_to(to) < 25.0:
			result.done = true
			break
		var offset := curve.get_closest_offset(car.position)
		var aim: Vector2 = curve.sample_baked(minf(offset + lookahead, curve.get_baked_length()))
		drive.steer_input = clampf(angle_difference(car.rotation, (aim - car.position).angle()) * 3.0, -1.0, 1.0)
		drive.gas_held = drive.drive_speed < speed
		drive.step(1.0 / 60.0)
		if drive.drive_speed == 0.0 and i > 1: result.stalls += 1
		if drive.support != null:
			result.saw_support = true
			if previous_height >= 0.0:
				result.max_height_jump = maxf(result.max_height_jump, absf(drive.support.height - previous_height))
			previous_height = drive.support.height
		else:
			previous_height = -1.0
			if result.saw_support:
				var under = drive.obstacles.bridges.support_at(car.position)
				if under != null and under.height >= 0.3: result.lost += 1
	return result


## A driven vehicle over a raised junction fixture, after `_synthetic_drive`.
func _junction_drive(roads: Array, bridges: Array, kind: String):
	await _fresh()
	_world._traffic.set_process(false)
	var car := _junction_car(-1, 0, 1, kind)
	car.stopped = true
	car.position = Vector2(100, 300)
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()), "Raised junction fixture: a drive over prepared geometry")
	var state := Main.WorldState.Geometry.new()
	for road in roads: state.roads.append(PackedVector2Array(road))
	for bridge in bridges: state.road_bridges.append(bridge)
	drive.obstacles.build(state, [], drive._obstacle_styles.x, drive._obstacle_styles.y)
	return drive


## Turning on a raised deck: the joined strips are one area with a cut
## inner corner, an open end behind a junction is no wall when another deck
## at this height carries the point, and the outer edges, the closed side
## of a T and a bare open bridge end stay walls.
func _free_drive_raised_junctions() -> void:
	var through := PackedVector2Array([Vector2(0, 0), Vector2(800, 0)])
	var side := PackedVector2Array([Vector2(400, 0), Vector2(400, 700)])
	var grid = _junction_grid([through, side], [{"road": 0, "interval": Vector2(250, 550)}])
	var support = grid.bridges.support_at(Vector2(330, 0))
	_check(support != null and support.height > 0.3, "Raised T fixture: the through road is a deck at the junction")
	# The inner corner: a point past both narrowed strips but inside the
	# cut corner is on the joined deck (the renderer leaves the rails out).
	var at := Vector2(378, 22)
	var corner_over := float(grid.bridges.guard(at, at, at, support, Obstacles.BODY_RADIUS))
	_check(corner_over <= 0.001,
		"A car body point cuts the raised T inner corner without meeting an invisible rail (over %.3f)" % corner_over)
	at = Vector2(381, 19)
	_check(grid.bridges.guard(at, at, at, support, Obstacles.BUS_RADIUS) <= 0.001,
		"A bus body point cuts the raised T inner corner without meeting an invisible rail")
	# Past the cut corner the wall stands diagonally between the two roads.
	at = Vector2(372, 26)
	var over := float(grid.bridges.guard(at, at, at, support, Obstacles.BODY_RADIUS))
	_check(over > 1.0 and grid.bridges.normal.x > 0.5 and grid.bridges.normal.y < -0.5,
		"Past the cut corner the T rail runs diagonally between both roads (over %.2f, normal %v)" % [over, grid.bridges.normal])
	# The outer edges are unchanged: the south edge west of the opening and
	# the closed north side of the T still hold the car.
	at = Vector2(330, 20)
	_check(grid.bridges.guard(at, at, at, support, Obstacles.BODY_RADIUS) > 0.5,
		"The outer edge of the through deck still holds west of the junction opening")
	at = Vector2(360, -20)
	over = grid.bridges.guard(at, at, at, support, Obstacles.BODY_RADIUS)
	_check(over > 0.5 and grid.bridges.normal.y > 0.9,
		"The closed side of the raised T still holds the car on the deck (over %.2f)" % over)

	# No wall behind the side road's end, whichever road is listed first and
	# even when the side road overshoots the through centreline a little:
	# the through deck at the same height carries those points.
	grid = _junction_grid([side, through], [{"road": 1, "interval": Vector2(250, 550)}])
	support = grid.bridges.support_at(Vector2(330, 0))
	at = Vector2(400, -8)
	_check(support != null and grid.bridges.guard(at, at, at, support, Obstacles.BODY_RADIUS) <= 0.001,
		"No wall stands on the through deck behind the side road end (side road first)")
	var overshoot := PackedVector2Array([Vector2(400, -6), Vector2(400, 700)])
	grid = _junction_grid([through, overshoot], [{"road": 0, "interval": Vector2(250, 550)}])
	support = grid.bridges.support_at(Vector2(330, 0))
	at = Vector2(400, -12)
	_check(support != null and grid.bridges.guard(at, at, at, support, Obstacles.BUS_RADIUS) <= 0.001,
		"No wall stands on the through deck behind an overshooting side road end (bus)")
	at = Vector2(396, -16)
	_check(grid.bridges.guard(at, at, at, support, Obstacles.BODY_RADIUS) <= 0.001,
		"No wedge of wall stands behind an overshooting side road end (car)")

	# A bare open bridge end with no other deck near is still a wall, and a
	# deck crossing below at ground level carries nothing up here.
	grid = _junction_grid([[Vector2(400, 0), Vector2(400, 700)]], [{"road": 0, "interval": Vector2(0, 300)}])
	support = grid.bridges.support_at(Vector2(400, 0))
	at = Vector2(400, -10)
	_check(support != null and grid.bridges.guard(at, at, at, support, Obstacles.BODY_RADIUS) > 0.5,
		"The open end of a bare bridge deck still stops the car")
	grid = _junction_grid([through, PackedVector2Array([Vector2(400, -700), Vector2(400, 700)])], [{"road": 0, "interval": Vector2(250, 550)}])
	support = grid.bridges.support_at(Vector2(330, 0))
	at = Vector2(400, 100)
	_check(support != null and grid.bridges.guard(at, at, at, support, Obstacles.BODY_RADIUS) > 0.5,
		"A ground road under the deck does not carry a carried car off the deck")
	at = Vector2(400, 0)
	_check(grid.bridges.guard(at, at, at, support, Obstacles.BODY_RADIUS) <= 0.001,
		"The deck over the crossing road still carries the car at the crossing")

	# A shallow crossing of two level decks: no chamfer below a steep angle,
	# so a bus end point between the arms near where the first rail starts
	# stays walled off by the plain strips.
	var shallow_dir := Vector2.from_angle(deg_to_rad(9.0))
	grid = _junction_grid([
		PackedVector2Array([Vector2(-400, 0), Vector2(1200, 0)]),
		PackedVector2Array([Vector2(400, 0) - shallow_dir * 800.0, Vector2(400, 0) + shallow_dir * 800.0])],
		[{"road": 0, "interval": Vector2(500, 1150)}, {"road": 1, "interval": Vector2(500, 1150)}])
	support = grid.bridges.support_at(Vector2(300, 0))
	at = Vector2(628.5, 19.5)
	var shallow_over := 0.0
	if support != null: shallow_over = float(grid.bridges.guard(at, at, at, support, Obstacles.BUS_RADIUS))
	_check(support != null and support.height > 0.3 and shallow_over > 0.5,
		"At a shallow deck crossing a bus end point between the arms is not carried by a chamfer (over %.2f)" % shallow_over)

	# Driving through: a raised T right turn with car and bus, and a raised
	# X right turn (bus) and left turn (car), at the speeds and lanes where
	# the corners used to stall the vehicle.
	var cross := PackedVector2Array([Vector2(400, -700), Vector2(400, 700)])
	for spec in [
		{"kind": "car", "roads": [through, side], "lane": 14.0, "left": false, "label": "car right at a raised T"},
		{"kind": "bus", "roads": [through, side], "lane": 8.0, "left": false, "label": "bus right at a raised T"},
		{"kind": "bus", "roads": [through, cross], "lane": 8.0, "left": false, "label": "bus right at a raised X"},
		{"kind": "car", "roads": [through, cross], "lane": 14.0, "left": true, "label": "car left at a raised X"},
	]:
		var lane := float(spec.lane)
		var drive = await _junction_drive(spec.roads, [{"road": 0, "interval": Vector2(250, 550)}], spec.kind)
		var from := Vector2(260, lane)
		var to := Vector2(400 + lane, 140) if not spec.left else Vector2(400 - lane, -140)
		var corner := Vector2(400 + lane, lane) if not spec.left else Vector2(400 - lane, lane)
		var bus: bool = spec.kind == "bus"
		var driven := _drive_junction_turn(drive, from, corner, to, 40.0 if bus else 28.0, 35.0, 34.0 if bus else 22.0)
		_check(driven.done and driven.stalls == 0 and driven.saw_support and driven.lost == 0,
			"The %s turns through without stalling or losing the deck (done %s, stalls %d, lost %d)" % [spec.label, driven.done, driven.stalls, driven.lost])
		_check(driven.max_height_jump < 0.25,
			"The %s changes roads at the junction without a height jump above the same-deck tolerance (%.3f)" % [spec.label, driven.max_height_jump])

	# A bus sliding along the railing of a bent raised road at speed keeps
	# rolling: on the bend the slide used to end a hair past the rail and
	# zero the speed, although the substep had mostly got somewhere.
	var bend_center := Vector2(200, 150)
	var bend_points := PackedVector2Array([Vector2(-200, 400), Vector2(0, 400), Vector2(200, 400)])
	for a_deg in range(80, 9, -10):
		var a := deg_to_rad(float(a_deg))
		bend_points.append(bend_center + Vector2(cos(a), sin(a)) * 250.0)
	var bend_last: Vector2 = bend_points[bend_points.size() - 1]
	var bend_heading := (bend_last - bend_center).normalized().orthogonal()
	if bend_heading.y > 0: bend_heading = -bend_heading
	bend_points.append(bend_last + bend_heading * 220.0)
	bend_points.append(bend_last + bend_heading * 420.0)
	var bend_curve := Curve2D.new()
	for point in bend_points: bend_curve.add_point(point)
	var bend_length := bend_curve.get_baked_length()
	var bend_drive = await _junction_drive([bend_points], [{"road": 0, "interval": Vector2(bend_length * 0.15, bend_length * 0.9)}], "bus")
	var bend_path := Curve2D.new()
	var bend_road: Curve2D = bend_drive.obstacles.infrastructure.road_curves[0]
	for k in range(250, int(bend_length) - 250, 6):
		var bend_at := bend_road.sample_baked_with_rotation(float(k))
		bend_path.add_point(bend_at.origin + bend_at.y * 14.0)
	var bend_car = bend_drive.car
	bend_car.position = bend_path.sample_baked(0)
	bend_car.rotation = (bend_path.sample_baked(5) - bend_car.position).angle()
	bend_drive.support = bend_drive.obstacles.bridges.support_at(bend_car.position)
	bend_drive.drive_speed = 0.0
	bend_drive.clear_inputs()
	var bend_stalls := 0
	var bend_lost := 0
	var bend_done := false
	for i in 1500:
		var bend_offset := bend_path.get_closest_offset(bend_car.position)
		if bend_offset > bend_path.get_baked_length() - 15.0:
			bend_done = true
			break
		var bend_aim: Vector2 = bend_path.sample_baked(minf(bend_offset + 24.0, bend_path.get_baked_length()))
		bend_drive.steer_input = clampf(angle_difference(bend_car.rotation, (bend_aim - bend_car.position).angle()) * 3.0, -1.0, 1.0)
		bend_drive.gas_held = bend_drive.drive_speed < 70.0
		bend_drive.step(1.0 / 60.0)
		if bend_drive.drive_speed == 0.0 and i > 1: bend_stalls += 1
		if bend_drive.support == null: bend_lost += 1
	_check(bend_done and bend_stalls == 0 and bend_lost == 0,
		"A bus sliding along the bent deck railing at speed keeps rolling and stays on the deck (done %s, stalls %d, lost %d)" % [bend_done, bend_stalls, bend_lost])


func _connected_bridge_elevation() -> void:
	await _stream_bridge_world()
	var car := _junction_car(0, 200.0, 1)
	_world._traffic.adopt_network()
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: the elevation car starts")
	drive.gas_held = true
	for i in 600:
		drive.step(1.0 / 60.0)
		if car.position.x >= 415: break
	var infrastructure := Infrastructure.new()
	# Only the static scale and projection of the view are needed.
	infrastructure.configure(DriveView, _world.world_state.read_geometry(), _world.world_state.read_crossings())
	var pose = _world.world_state.read_vehicles().filter(func(item): return item.id == car.get_instance_id())[0]
	_check(pose.road == -1 and pose.support_road == 0, "The pose names the carrying road while the car stays unbound")
	var up := infrastructure.pose_frame(pose)
	_check(up.origin.y > 0.1 and up.basis.x.y > 0.02, "The car rides the ramp and pitches its nose up (%.2f, %.3f)" % [up.origin.y, up.basis.x.y])
	pose.transform = Transform2D(PI, car.position)
	_check(infrastructure.pose_frame(pose).basis.x.y < -0.02, "Reversed on the ramp it pitches nose down")
	pose.transform = Transform2D(PI * 0.5, car.position)
	var across := infrastructure.pose_frame(pose)
	_check(absf(across.basis.x.y) < 0.002 and across.origin.y > 0.1, "Standing across the ramp it stays level at the ramp height")
	pose.support_road = -1
	_check(infrastructure.pose_frame(pose).origin.y == 0.0, "Without a carrying road the unbound car is drawn on the ground")


func _connected_bridge_edits() -> void:
	await _stream_bridge_world()
	var car := _junction_car(0, 400.0, 1)
	_world._traffic.adopt_network()
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()) and drive.support != null, "Stage 3 fixture: driving on the deck")
	_world._roads.replace([])
	_world._traffic.adopt_network()
	_world.invalidate_free_drive_obstacles()
	drive.step(1.0 / 60.0)
	_check(drive.active and drive.support == null and not car.live_support() and absf(car.position.x - 500.0) > 34.0
		and drive.obstacles.pose_clear(car.position, car.rotation), "Removing the bridge under the driven car drops it onto clear dry ground")
	_world.request_free_drive_stop()

	# A car parked on the deck without a remembered deck, as after loading.
	await _stream_bridge_world()
	car = _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = Vector2(500, 413)
	car.rotation = 0.0
	drive = _world._free_drive
	_world.recover_free_drive_parking()
	_check(car.position == Vector2(500, 413) and car.live_support() and not drive.car_overlaps(car),
		"A car found standing on a bridge is left on its deck")
	_world._roads.replace([])
	_world._traffic.adopt_network()
	_world.invalidate_free_drive_obstacles()
	_world.recover_free_drive_parking()
	_check(car.support_road == -1 and absf(car.position.x - 500.0) > 34.0 and not drive.car_overlaps(car),
		"Erasing the bridge under a parked car moves it to the bank")


## A long deck with dry ground below it, built directly into the drive's grid.
func _underpass_geometry():
	var state := Main.WorldState.Geometry.new()
	state.roads = [PackedVector2Array([Vector2(0, 0), Vector2(800, 0)])]
	state.streams = [PackedVector2Array([Vector2(400, -220), Vector2(400, 220)])]
	state.road_bridges = [{"road": 0, "interval": Vector2(200, 600)}]
	return state


func _synthetic_drive(state):
	await _fresh()
	_world._traffic.set_process(false)
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = Vector2(100, 300)
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: a drive over prepared geometry")
	drive.obstacles.build(state, [], drive._obstacle_styles.x, drive._obstacle_styles.y)
	return drive


func _connected_underpass() -> void:
	var drive = await _synthetic_drive(_underpass_geometry())
	var car = drive.car
	drive.gas_held = true
	_place_driven(drive, Vector2(296, -90), PI * 0.5)
	var attached := false
	for i in 300:
		drive.step(1.0 / 60.0)
		attached = attached or drive.support != null
		if car.position.y > 50: break
	_check(not attached and car.position.y > 50, "A car passes straight under the deck without snapping onto it (%v)" % car.position)
	_check(not drive.obstacles.pose_clear(Vector2(296, 0), PI * 0.5, null, [], true), "The taller bus cannot pass under the same road deck")
	_place_driven(drive, Vector2(282, -4), 0.2)
	attached = false
	for i in 90:
		drive.step(1.0 / 60.0)
		attached = attached or drive.support != null
	_check(not attached and car.position.x > 292, "Driving along below the deck never lifts the car onto it (%v)" % car.position)
	_check(not drive.obstacles.pose_clear(Vector2(264, 0), PI * 0.5), "A pier under the deck stays solid")
	_place_driven(drive, Vector2(180, -90), PI * 0.5)
	attached = false
	for i in 120:
		drive.step(1.0 / 60.0)
		attached = attached or drive.support != null
	_check(not attached and car.position.y < -30, "The raised ramp side is a bank that neither lifts nor lets the car through")


func _connected_rail_world() -> Dictionary:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.TRACK)
	_stroke([Vector2(350, 150), Vector2(850, 150)])
	_world._roads.replace([PackedVector2Array([Vector2(600, -100), Vector2(600, 500)])])
	_world._traffic.adopt_network()
	_check(_world._roads.rail_crossings.size() == 1, "Stage 3 fixture: the road meets the railway at one level crossing")
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = Vector2(450, 60)
	car.rotation = PI * 0.5
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: a car beside the railway starts")
	return {"car": car, "drive": drive, "record": _world._roads.rail_crossings[0]}


func _connected_crossings() -> void:
	var fixture: Dictionary = await _connected_rail_world()
	var car: Node2D = fixture.car
	var drive = fixture.drive
	var gate: Node2D = fixture.record.feature
	drive.gas_held = true
	_fd_steps(drive, 150)
	_check(car.position.y > 90 and car.position.y < 126, "The rails are a soft barrier away from the crossing (%.1f)" % car.position.y)
	_place_driven(drive, Vector2(587, 40), PI * 0.5)
	_fd_steps(drive, 200)
	_check(car.position.y > 260, "An open crossing lets the car drive over the rails (%.1f)" % car.position.y)

	gate.approaching = true
	_place_driven(drive, Vector2(587, 30), PI * 0.5)
	drive.crossings.update(1.0, car.position, _world._traffic)
	_fd_steps(drive, 200)
	_check(car.position.y > 75 and car.position.y < 92 and drive.drive_speed < 12.0,
		"A closed gate stops the car before the crossing (%.1f)" % car.position.y)
	gate.approaching = false
	_fd_steps(drive, 200)
	_check(car.position.y > 230, "The opened crossing lets the waiting car through")

	# Already inside when the gates start closing.
	for start in [[136.0, 1.0, "carries on across"], [100.0, -1.0, "backs out to its own side"]]:
		_place_driven(drive, Vector2(590, start[0]), PI * 0.5)
		gate.approaching = true
		drive.crossings.update(1.0, car.position, _world._traffic)
		drive.gas_held = false
		var clipped := false
		for i in 180:
			drive.step(1.0 / 60.0)
			if not drive.obstacles.pose_clear(car.position, car.rotation): clipped = true
		var gone: bool = car.position.y > 208.0 if start[1] > 0 else car.position.y < 92.0
		_check(gone and not clipped and absf(car.position.x - 600.0) < 17.0 and drive.crossings.escaping == null,
			"A car caught by the closing gates %s (%v)" % [start[2], car.position])
		gate.approaching = false
		drive.crossings.update(1.0, car.position, _world._traffic)

	# A train standing on the crossing counts the same as closed gates.
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(_world._tracks[0], Color.RED, 0)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.park_at(250.0)
	train.set_process(false)
	drive.gas_held = true
	_place_driven(drive, Vector2(587, 30), PI * 0.5)
	drive.crossings.update(1.0, car.position, _world._traffic)
	_fd_steps(drive, 200)
	_check(_world._traffic.crossing_blocked(fixture.record) and car.position.y < 92,
		"A train on the crossing holds the car back (%.1f)" % car.position.y)


func _connected_rail_clearance() -> void:
	var state := Main.WorldState.Geometry.new()
	var track := Main.WorldState.TrackData.new()
	track.id = 7
	track.curve = Curve2D.new()
	track.curve.add_point(Vector2.ZERO)
	track.curve.add_point(Vector2(1200, 0))
	state.tracks.append(track)
	state.streams = [PackedVector2Array([Vector2(700, -220), Vector2(700, 220)])]
	for spec in [["tunnel", 200.0, 80.0], ["bridge", 700.0, 150.0]]:
		var feature := Main.WorldState.FeatureData.new()
		feature.kind = spec[0]
		feature.track_id = 7
		feature.offset = spec[1]
		feature.half_length = spec[2]
		feature.transform = Transform2D(0.0, Vector2(spec[1], 0))
		state.features.append(feature)
	var grid := Obstacles.new()
	grid.build(state, [], 1, 2)
	var crosses := func(x: float) -> bool:
		for y in range(-60, 61, 2):
			if not grid.pose_clear(Vector2(x, y), PI * 0.5): return false
		return true
	_check(crosses.call(200.0), "Ground over a tunnel has no invisible wall")
	_check(grid.infrastructure.rail_height(7, 582.0) >= 0.42 and crosses.call(582.0),
		"A car passes under a raised rail bridge (%.2f)" % grid.infrastructure.rail_height(7, 582.0))
	_check(not crosses.call(60.0) and not crosses.call(340.0), "Rails on the ground outside tunnels and bridges still block")
	var ramp := 550.0
	while ramp > 300.0 and grid.infrastructure.rail_height(7, ramp) > 0.25: ramp -= 4.0
	_check(grid.infrastructure.rail_height(7, ramp) > 0.1 and not crosses.call(ramp), "A rail embankment ramp stays closed")


func _connected_obstacle_details() -> void:
	var state := Main.WorldState.Geometry.new()
	var lamp := Main.WorldState.FeatureData.new()
	lamp.kind = "lamp"
	lamp.transform = Transform2D(1.1, Vector2(100, 100))
	state.features.append(lamp)
	var grid := Obstacles.new()
	grid.build(state, [], 1, 2)
	# The same placement as WorldView's lamp entry and LampLighting's pose.
	var inward: Vector2 = lamp.transform.x.normalized()
	var post := DriveView.point(lamp.transform.origin, 0.0)
	var head := Transform3D(Basis(Vector3.UP, -inward.angle()), post) * Vector3(0.34, 1.45, 0)
	var mirrored := Vector3(2.0 * post.x - head.x, head.y, 2.0 * post.z - head.z)
	var across := Vector3(-inward.y, 0, inward.x) * 0.5
	_check(grid.camera_fraction(head - across, head + across, 0.02) < 1.0
		and grid.camera_fraction(mirrored - across, mirrored + across, 0.02) == 1.0,
		"The lamp arm and head sit where the rendered lamp has them")

	# A road joining on the deck: the renderer leaves the side rail out there.
	var joined = _underpass_geometry()
	joined.roads.append(PackedVector2Array([Vector2(320, -200), Vector2(320, 200)]))
	var raised := Obstacles.new()
	raised.build(joined, [], 1, 2)
	var rail_height: float = raised.infrastructure.road_height(0, 500.0)
	var sideways := func(x: float) -> float:
		var from: Vector3 = Vector3(x, 0, 0) * Obstacles.SCALE + Vector3.UP * (rail_height + 0.2)
		return raised.bridges.camera_fraction(from, from + Vector3(0, 0, 60) * Obstacles.SCALE, 0.05, 1.0)
	_check(rail_height > 0.4 and sideways.call(500.0) < 1.0 and sideways.call(320.0) == 1.0,
		"The Chase arm meets side rails only where the bridge has them (%.2f, %.2f)" % [sideways.call(500.0), sideways.call(320.0)])

	var wall := Main.WorldState.Geometry.new()
	var drive = await _synthetic_drive(wall)
	var car = drive.car
	drive.obstacles._box(Transform2D.IDENTITY, Rect2(0, 0, 400, 40), Vector2(0, 1))
	var touch: float = 40.0 + Obstacles.BODY_RADIUS + Obstacles.SKIN - Obstacles.BODY_SIDE_OFFSET
	_check(drive.obstacles.pose_clear(Vector2(100, touch - 0.0005), 0.0) and not drive.obstacles.pose_clear(Vector2(100, touch - 0.01), 0.0),
		"A hair of rounding overlap counts as clear, a real overlap does not")
	_place_driven(drive, Vector2(100, touch - 0.0005), 0.0)
	drive.gas_held = true
	_fd_steps(drive, 60)
	_check(car.position.x > 125 and absf(car.position.y - touch) < 0.1, "A grazing car keeps sliding along the wall")


func _connected_gate_restart() -> void:
	var fixture: Dictionary = await _connected_rail_world()
	var car: Node2D = fixture.car
	var drive = fixture.drive
	fixture.record.feature.approaching = true
	_place_driven(drive, Vector2(587, 30), PI * 0.5)
	_fd_steps(drive, 2)
	_world.request_free_drive_stop()
	_check(_world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: the car is taken over again at a closed crossing")
	drive.gas_held = true
	_place_driven(drive, Vector2(587, 30), PI * 0.5)
	_fd_steps(drive, 200)
	_check(car.position.y < 92, "A restart while the gates stay closed still stops the car (%.1f)" % car.position.y)


## Two parallel tracks 60 apart and a road from the north ending at `road_end`.
func _connected_rail_pair(road_end: float) -> Dictionary:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.TRACK)
	_stroke([Vector2(350, 150), Vector2(850, 150)])
	_stroke([Vector2(350, 210), Vector2(850, 210)])
	_world._roads.replace([PackedVector2Array([Vector2(600, -100), Vector2(600, road_end)])])
	_world._traffic.adopt_network()
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = Vector2(450, 60)
	var drive := _world._free_drive
	_check(_world._tracks.size() == 2 and _world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: two parallel tracks")
	return {"car": car, "drive": drive}


func _connected_parallel_track() -> void:
	var fixture: Dictionary = await _connected_rail_pair(180.0)
	var grid = fixture.drive.obstacles
	_check(_world._roads.rail_crossings.size() == 1, "Stage 3 fixture: the road ends between the tracks")
	_check(grid.pose_clear(Vector2(600, 150), PI * 0.5), "The crossed track is open on the road")
	_check(not grid.pose_clear(Vector2(600, 210), PI * 0.5), "A parallel track the road does not cross stays closed")


func _connected_shallow_crossing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.TRACK)
	_stroke([Vector2(200, 300), Vector2(1000, 300)])
	var along := Vector2.from_angle(deg_to_rad(20))
	var middle := Vector2(600, 300)
	_world._roads.replace([PackedVector2Array([middle - along * 320, middle + along * 320])])
	_world._traffic.adopt_network()
	_check(_world._roads.rail_crossings.size() == 1, "Stage 3 fixture: a road meets the railway at twenty degrees")
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = Vector2(450, 500)
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: a car near the shallow crossing")
	var blocked: Array = []
	for step in range(-160, 161, 4):
		for side in [-15.0, 0.0, 15.0]:
			var at: Vector2 = middle + along * step + along.orthogonal() * side
			if not drive.obstacles.pose_clear(at, along.angle()): blocked.append([step, side])
	_check(blocked.is_empty(), "A shallow crossing is open along the whole road (%d blocked, %s)" % [blocked.size(), blocked.slice(0, 3)])
	_check(not drive.obstacles.pose_clear(Vector2(420, 300), PI * 0.5) and not drive.obstacles.pose_clear(Vector2(780, 300), PI * 0.5),
		"The rails beside a shallow crossing stay closed")


func _connected_adjacent_gates() -> void:
	var fixture: Dictionary = await _connected_rail_pair(500.0)
	var car: Node2D = fixture.car
	var drive = fixture.drive
	_check(_world._roads.rail_crossings.size() == 2, "Stage 3 fixture: the road crosses both tracks")
	# Both gate zones overlap; the way ahead leads into the other closed one.
	for start in [[165.0, PI * 0.5, 1.0], [195.0, -PI * 0.5, -1.0]]:
		_place_driven(drive, Vector2(590, start[0]), start[1])
		for record in _world._roads.rail_crossings: record.feature.approaching = true
		drive.crossings.update(1.0, car.position, _world._traffic)
		var onward := 0.0
		for i in 240:
			drive.step(1.0 / 60.0)
			onward = maxf(onward, (car.position.y - start[0]) * start[2])
		var clear: bool = car.position.y < 95.0 if start[2] > 0 else car.position.y > 262.0
		_check(onward < 0.5 and clear and drive.crossings.escaping == null,
			"A caught car never escapes into the neighbouring closed gate (%v, onward %.1f)" % [car.position, onward])
		for record in _world._roads.rail_crossings: record.feature.approaching = false
		drive.crossings.update(1.0, car.position, _world._traffic)


func _connected_ramp_entry() -> void:
	await _stream_bridge_world()
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = Vector2(200, 300)
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: a car beside the ramp")
	var x := 120.0
	while x < 500.0 and drive.obstacles.infrastructure.road_height(0, x - 100.0) < 0.055: x += 1.0
	# Slanting in over the side of the ramp where it is already partway up.
	_place_driven(drive, Vector2(x, 419), -0.6)
	drive.gas_held = true
	var attached := false
	for i in 120:
		drive.step(1.0 / 60.0)
		attached = attached or drive.support != null
	_check(not attached, "Slanting onto the low side of a ramp never picks the car up (%v)" % car.position)

	# Left on the foot of the ramp, taken over there: it drives on up.
	drive.gas_held = false
	_world.request_free_drive_stop()
	car.road = -1
	car.stopped = true
	car.position = Vector2(x, 413)
	car.rotation = 0.0
	car.support_road = -1
	_check(_world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: taken over on the foot of the ramp")
	drive.gas_held = true
	var peak := 0.0
	for i in 400:
		drive.step(1.0 / 60.0)
		if drive.support != null: peak = maxf(peak, drive.support.height)
		if car.position.x > 500: break
	_check(peak > 0.4, "A car taken over on a ramp foot drives up onto the deck (%v, %.2f)" % [car.position, peak])


func _connected_bridge_history() -> void:
	# Over the water, and on the dry part of the deck where the car need not move.
	for x in [500.0, 440.0]:
		await _stream_bridge_world()
		var car := _junction_car(-1, 0, 1)
		car.stopped = true
		car.position = Vector2(x, 413)
		car.rotation = 0.0
		var parked := Vector2(x, 413)
		_world.recover_free_drive_parking()
		_check(car.position == parked and car.live_support(), "Stage 3 fixture: a car parked on the bridge at %d" % int(x))

		# A step that keeps only the poses of the cars it touched.
		var roads: Array = _world._roads.paths.duplicate()
		var cells: Dictionary = _world._landscape.cells.duplicate()
		_world._roads.replace([])
		_world._traffic.adopt_network()
		_world._push_history({"kind": "landscape", "before": cells, "after": cells.duplicate()})
		var dropped := car.position
		_check(car.support_road == -1, "Removing the bridge takes the deck from the parked car")
		_world._roads.replace(roads)
		_world._traffic.adopt_network()
		_world._undo_last_track()
		_check(car.position == parked and car.live_support(), "Undo puts the parked car back on its deck (%d)" % int(x))
		_world._roads.replace([])
		_world._traffic.adopt_network()
		_world._redo_last_action()
		_check(car.position == dropped and car.support_road == -1, "Redo drops it again (%d)" % int(x))

		# The same through a whole world snapshot, as the object tools do.
		await _stream_bridge_world()
		car = _junction_car(-1, 0, 1)
		car.stopped = true
		car.position = parked
		car.rotation = 0.0
		_world.recover_free_drive_parking()
		_world._action_before = _world._capture_history_state()
		_world._roads.replace([])
		_world._traffic.adopt_network()
		_world._commit_object_action(Main.ObstacleEdit.GEOMETRY)
		_world._undo_last_track()
		_check(car.position == parked and car.live_support(), "Undo of a world snapshot restores the deck (%d)" % int(x))


func _connected_restore_strip() -> void:
	await _stream_bridge_world()
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = Vector2(200, 300)
	var data: Dictionary = Main.WorldStore.capture(_world)
	data.cars[0].merge({"support_road": 0, "support_offset": 400.0, "support_at": [200.0, 300.0]}, true)
	data = JSON.parse_string(JSON.stringify(data))
	await _fresh()
	Main.WorldStore.restore(_world, data)
	var loaded: Node2D = _world._cars[0]
	_check(loaded.support_road == -1 and loaded.support_offset == 0.0 and loaded.support_at == Vector2.INF and not loaded.live_support(),
		"Extra keys in a world file cannot put a car on a deck")


func _drive_deck_reload() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	# A long bridge beside water has dry ground directly below it.
	_world._streams.replace([PackedVector2Array([Vector2(300, 360), Vector2(700, 360)])])
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	_world._traffic.adopt_network()
	var drive := _world._free_drive
	drive.ensure_obstacles(true)
	var at := Vector2(500, 413)
	for x in range(420, 580):
		at.x = x
		if drive.obstacles.pose_clear(at, 0.0): break
	var deck = drive.obstacles.bridges.support_at(at)
	_check(deck != null and drive.obstacles.pose_clear(at, 0.0), "Dry bridge fixture has room underneath")
	if deck == null: return
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = at
	drive._carry(car, deck)
	var data: Dictionary = JSON.parse_string(JSON.stringify(Main.WorldStore.capture(_world)))
	await _fresh()
	Main.WorldStore.restore(_world, data)
	car = _world._cars[0]
	_check(car.live_support() and car.support_road == 0 and absf(car.support_offset - deck.offset) < 1 and car.position == at,
		"Reload keeps the parked car on the high, dry deck")
	for hint in [null, {"road": 0, "offset": 22}, {"road": 20, "offset": deck.offset}, "bad"]:
		if hint == null: data.cars[0].erase("deck")
		else: data.cars[0].deck = hint
		await _fresh()
		Main.WorldStore.restore(_world, data)
		car = _world._cars[0]
		_check(not car.live_support() and car.position == at, "Without a valid deck reference the car stays underneath")


func _drive_crossing_clearance() -> void:
	var fixture: Dictionary = await _connected_rail_world()
	var drive = fixture.drive
	var at := Vector2(587, 150)
	_place_driven(drive, at, PI * 0.5)
	var data: Dictionary = JSON.parse_string(JSON.stringify(Main.WorldStore.capture(_world)))
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(_world._tracks[0], Color.RED, 0)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.park_at(145.0)
	train.set_process(false)
	_check(_world._traffic.train_crossing_limit(train) == 0.0, "An active driver on the rails holds an approaching train")
	_world.request_free_drive_stop()
	_check(fixture.car.road == -1 and absf(fixture.car.position.y - at.y) > 34.0 and _world._traffic.train_crossing_limit(train) < 0,
		"Blocked handback parks clear of the track and releases the train")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._cars[0].road == -1 and absf(_world._cars[0].position.y - at.y) > 34.0,
		"A car saved mid-crossing loads clear of the rails")


func _drive_switch_opening() -> void:
	var fixture: Dictionary = await _connected_rail_world()
	var main: Node2D = _world._tracks[0]
	var fork := Vector2(612, 150)
	var branch := Main.Track.new()
	branch.points = PackedVector2Array([fork, Vector2(845, 220)])
	branch.finalize(false)
	_world.add_child(branch)
	_world._tracks.append(branch)
	_world._create_junction({"track": main, "position": fork, "offset": 262.0}, branch, 0, 1)
	_world._network.refresh()
	_world.invalidate_free_drive_obstacles()
	fixture.drive.ensure_obstacles(true)
	var grid = fixture.drive.obstacles
	_check(grid.pose_clear(Vector2(613, 150), PI * 0.5), "A branch starting inside the crossing leaves both lanes open")
	_check(not grid.pose_clear(Vector2(727, 185), PI * 0.5), "The branch closes again beyond the crossing")
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(branch, Color.RED, 0)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.park_at(36)
	train.set_stopped(true)
	train.set_process(false)
	fixture.drive.crossings.update(1.0, fork, _world._traffic)
	_check(not fixture.drive.crossings.gates.is_empty(), "A train on the branch also blocks the crossing")
	var gate: Node2D = fixture.record.feature
	var traffic := _world._traffic
	# Keep the arms unanimated first. The train body must block even before
	# the feature gets a process tick, on the lane nearest the branch.
	var ai := _junction_car(0, 425.0, -1)
	traffic.bind_car(ai)
	ai.pose()
	_check(traffic._train_spans(train, fixture.record) and traffic.crossing_blocked(fixture.record),
		"AI and Free Drive both see the branch occupant before the arms animate")
	var closest := INF
	for i in 300:
		traffic.step(1.0 / 60.0)
		closest = minf(closest, ai.position.y)
	_check(closest > 185.0 and closest < 300.0, "A near-lane AI car waits clear of the branch train (%.1f)" % closest)
	gate._process(0.5)
	_check(gate.approaching and gate.barrier == 1.0 and _world.world_state.read_crossings()[0].barrier == 1.0,
		"The visible arms and 3D crossing pose close over the branch")
	train.park_at(165)
	gate._process(0.5)
	_check(not gate.approaching and gate.barrier == 0.0, "A parked train well up the branch leaves the gate open")
	train._dir = -1.0
	train.set_stopped(false)
	_check(traffic.crossing_blocked(fixture.record), "A branch approach is detected before its first gate animation")
	gate._process(0.5)
	_check(gate.approaching and gate.barrier == 1.0, "The same branch approach lowers the visible arms")
	_world._switches[0].selected = 2
	# The near lane projects onto the main track one pixel beyond the fork.
	# Neither direction through the selected branch visits that projection.
	for from_branch in [true, false]:
		var approach := "from the branch" if from_branch else "onto the branch"
		ai.offset = 250.0
		traffic.bind_car(ai)
		ai.pose()
		_check(ai.position.is_equal_approx(Vector2(613, 150)) and traffic._occupies(ai, fixture.record),
			"The near lane is already occupied for the approach " + approach)
		var start := 65.0 if from_branch else 197.0
		train.rebind_track(branch if from_branch else main, start, false)
		train._dir = 1.0 if from_branch else -1.0
		train.set_stopped(false)
		_check(traffic.train_crossing_limit(train) < 0.0, "A train heading away has no hold behind it " + approach)
		train._dir = -train._dir
		for indexed in [false, true]:
			traffic.idx_crossings = indexed
			var limit: float = traffic.train_crossing_limit(train)
			_check(is_zero_approx(limit), "Occupied lane stops a train %s (index %s, limit %.2f)" % [approach, indexed, limit])
		for i in 30: train._process(1.0 / 60.0)
		_check(is_equal_approx(train._head, start), "The train waits for the car " + approach)
		for i in 180:
			traffic.step(1.0 / 60.0)
			if ai.position.y < 70.0: break
		for indexed in [false, true]:
			traffic.idx_crossings = indexed
			_check(ai.position.y < 70.0 and traffic.train_crossing_limit(train) < 0.0,
				"The car clears and releases the train %s (index %s)" % [approach, indexed])
		var target := main if from_branch else branch
		for i in 150:
			train._process(1.0 / 60.0)
			if train.track == target: break
		_check(train.track == target, "The freed locomotive travels " + approach)
	train.set_stopped(true)
	train.park_at(36)
	_world._switches[0].active = false
	_world.invalidate_free_drive_obstacles()
	fixture.drive.ensure_obstacles(true)
	_check(not grid.pose_clear(Vector2(613, 150), PI * 0.5), "An unrelated endpoint inside the road remains solid")
	gate._process(0.5)
	_check(not gate.approaching and not traffic.crossing_blocked(fixture.record), "Disconnecting the branch releases the gate")
	_world._switches[0].active = true
	train.park_at(165)
	_world.request_free_drive_stop()
	_world.invalidate_free_drive_obstacles()
	fixture.drive.ensure_obstacles(true)
	_tool(Action.ERASE)
	_tap_world(fork)
	fixture.drive.ensure_obstacles(true)
	_check(_world._switches.is_empty() and _world._tracks.size() == 2, "Erasing a free switch leaves both tracks")
	_check(not grid.pose_clear(Vector2(613, 150), PI * 0.5),
		"Erasing just the switch closes the previous branch opening")
	_world._undo_last_track()
	fixture.drive.ensure_obstacles(true)
	_check(_world._switches.size() == 1 and grid.pose_clear(Vector2(613, 150), PI * 0.5),
		"Undoing switch removal restores the branch opening")


func _flatbed() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(2200, 400)])])
	_world._traffic.adopt_network()
	await Support.select_tool(self, _world, Action.TRUCK, true)
	_tap_world(Vector2(420, 413), true)
	_check(_world._cars.size() == 1 and _world._cars[0].kind == Main.RoadKind.TRUCK, "Silnice places a truck")
	if _world._cars.size() != 1: return
	var truck := _world._cars[0]
	var cab: Vector2 = truck.to_global(Vector2(18, 0))
	_tap_world(cab)
	_check(truck.stopped and truck.seats.size() == 2 and truck.body_half_length() > Main.RoadCar.HALF_LENGTH, "Tap the long truck cab to stop for two crates")
	_check(not _world._person_placement(truck.position).valid, "A truck has no passenger seats")
	for i in 3:
		var crate := Main.Cargo.new()
		_world._cargo_layer.add_child(crate)
		crate.place(_world._cargo_layer, Vector2(310 + i * 120, 550), false)
		_world._cargo.append(crate)
		if i == 0:
			var beside: Vector2 = truck.seats[0].global_position + Vector2(0, 32)
			crate.place(_world._cargo_layer, beside, false)
			_tap_world(beside, true)
			Support.settle_animations(self)
			_check(crate.get_parent() == _world._cargo_layer and crate.position.is_equal_approx(beside) and truck.seats[0].load_item == null, "Tapping a crate within snap range does not load it")
		_stroke([crate.position, truck.seats[i % 2].global_position])
		Support.settle_animations(self)
	var first := _world._cargo[0]
	var second := _world._cargo[1]
	var third := _world._cargo[2]
	_check(truck.seats[0].load_item == first and truck.seats[1].load_item == second and third.get_parent() == _world._cargo_layer and third.position == Vector2(550, 550), "Only two crates fit, the third returns")
	_mouse(true, _screen(first.global_position))
	_motion_world(Vector2(800, 550))
	_check(truck.loading_holds == 1 and truck.seats[0].load_item == null, "Picking up a crate holds the truck")
	_world._cancel_interaction()
	Support.settle_animations(self)
	_check(truck.loading_holds == 0 and truck.seats[0].load_item == first and first.get_parent() == truck.seats[0], "Cancelling returns the exact crate and releases the hold")
	_stroke([second.global_position, Vector2(800, 550)])
	Support.settle_animations(self)
	_check(second.get_parent() == _world._cargo_layer and truck.seats[1].load_item == null, "Drag a crate off a stopped truck")
	_world._undo_last_track()
	_check(truck.seats[1].load_item == second and second.get_parent() == truck.seats[1], "Undo unload restores ownership")
	_world._redo_last_action()
	_check(truck.seats[1].load_item == null and second.get_parent() == _world._cargo_layer, "Redo unload releases the slot")
	_world._undo_last_track()
	_mouse(true, _screen(cab))
	_motion_world(Vector2(740, 410))
	_check(_world._dragged_car == truck and first.get_parent() == truck.seats[0], "The cab carries the whole loaded truck")
	_world._cancel_interaction()
	_check(truck.to_global(Vector2(18, 0)).is_equal_approx(cab) and second.get_parent() == truck.seats[1], "Cancelling a truck drag preserves its cargo")
	var bin := _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_stroke([cab, Vector2(750, 413), bin])
	_check(_world._cars.is_empty() and _world._cargo.size() == 1 and third in _world._cargo, "Deleting a loaded truck takes only its crates")
	_world._undo_last_track()
	_check(truck in _world._cars and _world._cargo.size() == 3 and truck.seats[0].load_item == first and truck.seats[1].load_item == second, "Undo brings back truck and both crates")
	truck.stopped = false
	_advance_cars(2.0)
	_check(truck.position.x > 490 and is_equal_approx(truck.speed, Main.RoadKind.TRUCK_SPEED) and truck.speed < Main.RoadCar.MAX_SPEED and first.global_position.is_equal_approx(truck.seats[0].global_position), "AI carries the load at truck speed")
	_check(_world._cargo_at(first.global_position) == null, "Moving cargo cannot be picked up")
	# Leave a slot open so motion alone prevents loading.
	truck.seats[0].load_item = null
	first.place(_world._cargo_layer, Vector2(940, 550), false)
	_stroke([third.position, truck.seats[0].global_position])
	Support.settle_animations(self)
	_check(third.position == Vector2(550, 550) and truck.seats[0].load_item == null, "A moving truck refuses loading")
	var leader := _spawn_road_car("car", truck.offset + 120.0, 1, 0.5)
	var safe := true
	for i in 420:
		_world._traffic.step(1.0 / 60.0)
		safe = safe and truck.pass_phase == 0 and truck.position.x + truck.body_half_length() + leader.body_half_length() <= leader.position.x
	_check(safe and truck.position.x > 750, "A truck follows a slower car at body distance without overtaking")
	_tool(Action.PARKING)
	_stroke([Vector2(650, 485)])
	_check(_world._features.size() == 1, "Parking lot for the stall check")
	if not _world._features.is_empty():
		var stall: Vector2 = _world._features[0].to_global(Main.ParkingLot.stall_center(1))
		_check(not _world._stall_for(stall, leader).is_empty() and _world._stall_for(stall, truck).is_empty(), "The same stall takes a car but refuses the truck")
	for i in range(2, Main.RoadTraffic.MAX_CARS): _junction_car(-1, 0, 1)
	_world._select_tool(Action.TRUCK)
	_check(_world._car_placement(Vector2(300, 413)).reason == "limit_world", "Truck shares the 32-vehicle cap")


func _truck_gate_queue() -> void:
	for state in ["queued", "stopped", "clearing", "merged"]:
		await _fresh()
		_world._traffic.set_process(false)
		_tool(Action.TRACK)
		_stroke([Vector2(350, 150), Vector2(850, 150)])
		var rail := 350 if state == "merged" else 150
		if state == "merged": _stroke([Vector2(350, rail), Vector2(850, rail)])
		_world._roads.replace([PackedVector2Array([Vector2(600, -100), Vector2(600, 550)]),
			PackedVector2Array([Vector2(100, 600), Vector2(1100, 600)])])
		var gate: Node2D
		for crossing in _world._roads.rail_crossings:
			if is_equal_approx(crossing.position.y, rail): gate = crossing.feature
		gate.approaching = true
		var direction := -1 if state == "stopped" else 1
		var car := _spawn_road_car("car", 250 if state == "clearing" else 250 - direction * 150, direction)
		if state != "clearing":
			_advance_cars(5.0)
			_check(car.waiting and not _world._traffic.on_crossing(car) and is_equal_approx(absf(car.position.y - rail), 67), "%s car reaches the original gate" % state)
		else:
			_check(_world._traffic.on_crossing(car), "The clearing car starts on the rails")
		car.stopped = state in ["stopped", "clearing"]
		var before: Vector2 = car.position
		_world._select_tool(Action.TRUCK)
		_world._place_car(Vector2(400, 613))
		_check(_world._cars.size() == 2 and _world._cars.back().kind == Main.RoadKind.TRUCK, "First truck placed on a distant road")
		if state == "merged": _check(_world._traffic._blocks.size() == 1, "The first truck joins the two gates into one block")
		_advance_cars(2.0)
		if state == "clearing":
			_check(car.position.y > 210 and not _world._traffic.on_crossing(car) and car.stopped, "A stop request still lets a car already on the rails clear the gate")
		else:
			_check(car.position.is_equal_approx(before) and not _world._traffic.on_crossing(car), "First truck keeps the %s car outside the closed gate (%v to %v)" % [state, before, car.position])
			gate.approaching = false
			_advance_cars(2.0)
			_check(car.position.is_equal_approx(before) if state == "stopped" else car.position.y > rail, "Opening the gate releases only the queued car (%s)" % state)


func _warehouse_play() -> void:
	await _fresh()
	_world.record_object_history = true
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1200, 400)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	# Place warehouse via real stroke action (spawns 2 starter crates, records Undo).
	_world._select_tool(Action.WAREHOUSE)
	_stroke([Vector2(560, 450)])
	_check(_world._features.size() == 1 and _world._features[0].kind == "warehouse", "Warehouse tool places a warehouse beside the road")
	var wh: Node2D = _world._features[0]
	_check(wh.road == 0 and _world._cargo.size() == 2 and _world._cargo.all(func(c): return c.get_parent() == wh and c.character_kind.is_empty()), "New warehouse spawns 2 starter crates on its ramp")
	_check(wh.kind not in Main.FeatureKinds.BUS_STOPS and _world.riding_bus_stops().is_empty(), "Warehouse is never treated as a bus stop")
	# Undo removes warehouse and crates; Redo restores them.
	_world._undo_last_track()
	_check(_world._features.is_empty() and _world._cargo.is_empty(), "Undo removes newly placed warehouse and its crates")
	_world._redo_last_action()
	_check(_world._features.size() == 1 and _world._cargo.size() == 2, "Redo restores warehouse and its crates")
	wh = _world._features[0]
	# Also place a bus stop further down the same road.
	_world._select_tool(Action.BUS_STOP)
	_world._begin_feature(Vector2(920, 440))
	_world._finish_feature()
	var stop: Node2D = _world._features.filter(func(f): return f.kind == "bus_stop")[0]
	_world._traffic.adopt_network()
	# AI truck stops at warehouse and loads 2 starter crates.
	var truck := _spawn_road_car(Main.RoadKind.TRUCK, 260, 1)
	for _i in 360:
		_world._traffic.step(1.0 / 60.0)
		_world._helpers._process(1.0 / 60.0)
		if truck.waiting_stop == wh: break
	_check(truck.waiting_stop == wh and truck.dwell_remaining > 0.0, "Empty truck stops at the warehouse ramp")
	# Advance helper visits until both crates finish loading.
	for _i in 240:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
		if truck.seats[0].load_item != null and truck.seats[1].load_item != null: break
	_check(truck.seats[0].load_item != null and truck.seats[1].load_item != null, "Empty truck loads both crates from the warehouse ramp")
	# Drive truck past the bus stop; it must genuinely pass without dwelling.
	var truck_stopped_at_bus_stop := false
	for _i in 1200:
		_world._traffic.step(1.0 / 60.0)
		_world._helpers._process(1.0 / 60.0)
		if truck.waiting_stop == stop: truck_stopped_at_bus_stop = true
		if truck.position.x > stop.position.x + 60: break
	_check(not truck_stopped_at_bus_stop and truck.position.x > stop.position.x + 60, "Truck genuinely drives past bus stop without stopping")
	# Run a bus on a clear road past the warehouse (no dwelling truck blocking it).
	var bus := _spawn_road_car("bus", 260, 1)
	var bus_stopped_at_wh := false
	for _i in 720:
		_world._traffic.step(1.0 / 60.0)
		_world._helpers._process(1.0 / 60.0)
		if bus.waiting_stop == wh: bus_stopped_at_wh = true
		if bus.position.x > wh.position.x + 80: break
	_check(not bus_stopped_at_wh and bus.position.x > wh.position.x + 80, "Bus genuinely drives past warehouse without stopping")
	# Full truck arriving back at an empty warehouse ramp unloads both crates onto distinct slots.
	truck.direction = 1
	truck.road = wh.road
	truck.offset = wh.dock_offset
	truck.pose()
	truck.waiting_stop = wh
	truck.dwell_remaining = truck.STOP_SECONDS
	truck.speed = 0.0
	_world._helpers.arrive_truck(truck, wh)
	for _i in 240:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
		if truck.seats[0].load_item == null and truck.seats[1].load_item == null: break
	var ramp_crates: Array = _world._cargo.filter(func(c): return c.get_parent() == wh)
	_check(truck.seats[0].load_item == null and truck.seats[1].load_item == null and ramp_crates.size() == 2, "Full truck unloads both crates onto empty warehouse ramp")
	_check(ramp_crates[0].saved_position().distance_to(ramp_crates[1].saved_position()) >= 14.0, "Unloaded crates occupy distinct ramp slots")
	# Test dragging a crate from a stopped docked truck onto a warehouse ramp slot at zoom 1.0.
	_world._camera.zoom = Vector2.ONE
	_world._camera.force_update_scroll()
	var drag_crate: Node2D = ramp_crates[0]
	var slot_2_world: Vector2 = wh.to_global(wh.SLOTS[2])
	truck.seats[0].load_item = drag_crate
	drag_crate.place(truck.seats[0], Vector2.ZERO, false)
	truck.stopped = true
	_world._select_tool(Action.HAND)
	_stroke([truck.seats[0].global_position, slot_2_world])
	_check(drag_crate.get_parent() == wh and drag_crate.saved_position().distance_to(wh.SLOTS[2]) < 1.0 and truck.seats[0].load_item == null, "Dragging a crate from stopped truck onto ramp at zoom 1.0 lands on ramp")
	# Blocking regression: lifting a truck's crate while dwelling with ramp crates must not duplicate a seat.
	_world._helpers.cancel_station_visits(wh)
	truck.stopped = false
	truck.waiting_stop = wh
	truck.dwell_remaining = truck.STOP_SECONDS
	truck.seats[0].load_item = drag_crate
	drag_crate.place(truck.seats[0], Vector2.ZERO, false)
	_world._pick_up_cargo(drag_crate, drag_crate.global_position)
	_world._helpers.arrive_truck(truck, wh)
	for _i in 150:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_world._cancel_interaction()
	_check(truck.seats[0].load_item == drag_crate and truck.seats[1].load_item != null and truck.seats[1].load_item != drag_crate and Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Cancelling held truck crate never duplicates a seat and keeps save valid")
	# Important regression: Undo and touch-cancel mid-slide keep the crate on the ramp (never in the road).
	_world._helpers.cancel_station_visits(wh)
	for seat in truck.seats:
		if seat.load_item != null:
			var item: Node2D = seat.load_item
			seat.load_item = null
			item.place(wh, wh.SLOTS[0] if item == ramp_crates[0] else wh.SLOTS[1], false)
	truck.waiting_stop = wh
	truck.stopped = false
	truck.dwell_remaining = truck.STOP_SECONDS
	_world._helpers.arrive_truck(truck, wh)
	var sliding: Node2D = null
	for _i in 80:
		_world._helpers._process(1.0 / 60.0)
		for c in ramp_crates:
			if c.is_moving():
				sliding = c
				break
		if sliding != null: break
	_check(sliding != null, "Crate starts sliding from ramp toward truck")
	if sliding != null:
		var home_slot: Vector2 = _world._helpers.platform_position(sliding)
		var snap := Main.HistoryState.capture(_world)
		var rec: Dictionary = snap.cargo.filter(func(r): return r.node == sliding)[0]
		_check(rec.parent == wh and rec.position.distance_to(home_slot) < 0.1, "History snapshot mid-slide records the ramp position, not truck bed")
		_world._pick_up_cargo(sliding, sliding.global_position)
		_world._cancel_interaction()
		_check(sliding.get_parent() == wh and sliding.saved_position().distance_to(home_slot) < 0.1, "Touch-cancel mid-slide returns crate to its ramp slot")
	# Cancel visit checks: each starts from a live loading hold (loading_holds > 0) and clears to 0.
	var reset_for_cancel := func() -> void:
		_world._helpers.cancel_station_visits(wh)
		for seat in truck.seats:
			if seat.load_item != null:
				var item: Node2D = seat.load_item
				seat.load_item = null
				item.place(wh, wh.SLOTS[0] if item == ramp_crates[0] else wh.SLOTS[1], false)
		for i in ramp_crates.size():
			ramp_crates[i].place(wh, wh.SLOTS[i], false)
		truck.stopped = false
		truck.waiting_stop = wh
		truck.dwell_remaining = truck.STOP_SECONDS
		_world._helpers.arrive_truck(truck, wh)
		for _i in 90:
			_world._helpers._process(1.0 / 60.0)
			if truck.loading_holds > 0: break
	reset_for_cancel.call()
	_check(truck.loading_holds > 0, "Truck holds during active load before stop cancel")
	truck.stopped = true
	_world._helpers._process(1.0 / 60.0)
	_check(truck.loading_holds == 0, "Stopping truck cancels visit and clears loading_holds")
	reset_for_cancel.call()
	_check(truck.loading_holds > 0, "Truck holds during active load before warehouse cancel")
	_world._helpers.cancel_station_visits(wh)
	_check(truck.loading_holds == 0, "Cancelling warehouse visit clears loading_holds")
	reset_for_cancel.call()
	_check(truck.loading_holds > 0, "Truck holds during active load before Free Drive cancel")
	_world.request_free_drive_start(truck.get_instance_id())
	_check(truck.loading_holds == 0, "Entering Free Drive cancels truck visit and clears loading_holds")
	_world.request_free_drive_stop()


func _transship_play() -> void:
	await _fresh()
	_world.record_object_history = true
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._takers.set_process(false)
	# Straight horizontal track above a straight horizontal road.
	_tool(Action.TRACK)
	_stroke([Vector2(120, 320), Vector2(1180, 320)])
	_world._roads.replace([PackedVector2Array([Vector2(120, 560), Vector2(1180, 560)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	var track: Node2D = _world._tracks[0]
	var station := Main.Station.new()
	station.small = true
	station.snap_to(track, track.length() * 0.5, false)
	station.automatic_departure = true
	station.helpers = false
	_world.add_child(station)
	_world._stations.append(station)
	_world._station = station
	_world._refresh_station_stops()
	# Place a road-bound warehouse within TRANSSHIP_REACH (280) of the station.
	var wh := Main.Warehouse.new()
	wh.world = _world
	_check(wh.place_near(Vector2(650, 515)), "Transship warehouse snaps beside road near station")
	_world.add_child(wh)
	_world._features.append(wh)
	_world._refresh_station_stops()
	var dist_st_wh: float = station.global_position.distance_to(wh.global_position)
	_check(dist_st_wh <= Main.StationHelpers.TRANSSHIP_REACH, "Station and warehouse are within TRANSSHIP_REACH (%.1f)" % dist_st_wh)
	_check(_world._helpers.linked_warehouse(station) == wh and _world._helpers.linked_station(wh) == station, "Proximity helpers link station and warehouse symmetrically")
	_check(wh.linked_station(), "Placed warehouse caches linked_station visual cue")
	# Prefer a road-bound warehouse over a slightly closer unbound one.
	var unbound := Main.Warehouse.new()
	unbound.world = _world
	unbound.position = station.global_position + Vector2(0, 90)
	unbound.road = -1
	_world.add_child(unbound)
	_world._features.append(unbound)
	_check(_world._helpers.linked_warehouse(station) == wh, "linked_warehouse prefers road-bound warehouse over closer unbound one")
	_world._features.erase(unbound)
	unbound.queue_free()
	# Far warehouse beyond TRANSSHIP_REACH is not linked.
	var far_wh := Main.Warehouse.new()
	far_wh.world = _world
	far_wh.position = station.global_position + Vector2(Main.StationHelpers.TRANSSHIP_REACH + 40.0, 0)
	far_wh.road = 0
	_world.add_child(far_wh)
	_world._features.append(far_wh)
	far_wh.refresh()
	_check(_world._helpers.linked_station(far_wh) == null and not far_wh.linked_station(), "Warehouse beyond TRANSSHIP_REACH is not linked")
	_world._features.erase(far_wh)
	far_wh.queue_free()
	# Spawn a train with 2 empty wagons and stop it at the station.
	_tool(Action.TRAIN)
	_tap_world(track.to_global(track.curve.sample_baked(260)))
	var train: Node2D = _world._trains[0]
	train.set_process(false)
	while train.cars.size() < 3:
		_tool(Action.WAGON)
		_tap_world(track.to_global(track.curve.sample_baked(220)))
	_world._refresh_station_stops()
	# Add one crate on wagon 1 (no passengers!).
	var crate_out := Main.Cargo.new()
	crate_out.produce = "carrot"
	train.cars[1].add_child(crate_out)
	crate_out.place(train.cars[1], Vector2.ZERO, false)
	train.cars[1].load_item = crate_out
	_world._cargo.append(crate_out)
	# Helpers OFF: a real non-full passenger visit starts, the passenger boards, and crates STILL do not move.
	var station_b := Main.Station.new()
	station_b.small = true
	station_b.snap_to(track, track.length() * 0.85, false)
	_world.add_child(station_b)
	_world._stations.append(station_b)
	_world._refresh_station_stops()
	var trip_pax := Main.Cargo.new()
	trip_pax.character_kind = "person"
	station.add_child(trip_pax)
	trip_pax.place(station, station.helper_spots()[0], false)
	trip_pax.trip_to = station_b
	_world._cargo.append(trip_pax)
	var stop_off: float = station.stop_offset_for(train)
	train.restore_parked(stop_off, 1.0, 1.0, train._car_spacing)
	train.stopped = true
	train._waiting_station = station
	_world._helpers.arrive(train, station)
	_check(_world._helpers._visits.size() == 1, "Helpers-off station starts a real non-full visit for a waiting trip passenger")
	for _i in 180:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_check(trip_pax.get_parent() == train.cars[2], "Trip passenger boards the empty wagon during the non-full visit")
	_check(train.cars[1].load_item == crate_out and _world._cargo.filter(func(c): return c.get_parent() == wh).is_empty(), "Station with helpers=false does not auto-transship crates during a real visit")
	# Remove temporary trip passenger and second station synchronously so they don't affect later visits.
	train.cars[2].load_item = null
	_world._cargo.erase(trip_pax)
	trip_pax.get_parent().remove_child(trip_pax)
	trip_pax.free()
	_world._stations.erase(station_b)
	_world.remove_child(station_b)
	station_b.free()
	_world._refresh_station_stops()
	# Helpers ON + automatic departure: train carrying ONLY crates starts visit, unloads onto warehouse ramp, and does NOT ping-pong it back!
	station.helpers = true
	_world._refresh_station_stops()
	_world._helpers.arrive(train, station)
	_check(_world._helpers._visits.size() == 1, "Helpers-on station starts visit even when train carries only crates")
	for _i in 240:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_check(crate_out.get_parent() == wh and train.cars[1].load_item == null, "Train unloads crate onto warehouse ramp and does NOT ping-pong it back in the same visit")
	_check(train._loading_holds == 0, "Train loading hold is released after crate unload completes")
	# Check produce_takers ignores a crate sitting on the warehouse ramp (even with a figure on the station platform).
	var platform_fig := Main.Cargo.new()
	platform_fig.character_kind = "person"
	station.add_child(platform_fig)
	platform_fig.place(station, station.helper_spots()[0], false)
	_world._cargo.append(platform_fig)
	_check(_world._takers._nearest_figure(crate_out) == null, "Station platform figure never eats a crate owned by the warehouse")
	_world._cargo.erase(platform_fig)
	station.remove_child(platform_fig)
	platform_fig.free()
	# Forward leg completion: flatbed truck picks up the crate unloaded by the train!
	var truck := _spawn_road_car(Main.RoadKind.TRUCK, wh.dock_offset, wh.direction)
	truck.waiting_stop = wh
	truck.dwell_remaining = truck.STOP_SECONDS
	truck.speed = 0.0
	_world._helpers.arrive_truck(truck, wh)
	for _i in 200:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_check(crate_out.get_parent() in truck.seats, "Flatbed truck picks up the crate unloaded by the train")
	# Reverse leg: truck unloads crate onto warehouse ramp, then next train visit loads it!
	truck.waiting_stop = wh
	truck.dwell_remaining = truck.STOP_SECONDS
	truck.speed = 0.0
	_world._helpers.arrive_truck(truck, wh)
	for _i in 200:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_check(crate_out.get_parent() == wh, "Truck unloads crate back onto warehouse ramp")
	_world._helpers.arrive(train, station)
	for _i in 240:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_check(crate_out.get_parent() in train.cars.slice(1), "Next train visit loads the crate left by the truck")
	_check(train._loading_holds == 0, "Train loading hold is released after crate load completes")
	# Simultaneous train + truck at the same warehouse: both take >= 1 crate, zero duplicate claims/seats, valid save, holds clear!
	var crate_b := Main.Cargo.new()
	var crate_c := Main.Cargo.new()
	for idx_c in [[crate_out, wh.SLOTS[0]], [crate_b, wh.SLOTS[1]], [crate_c, wh.SLOTS[2]]]:
		var cr: Node2D = idx_c[0]
		if cr.get_parent() == null: wh.add_child(cr)
		if cr not in _world._cargo: _world._cargo.append(cr)
		var p_old = cr.get_parent()
		if p_old != null and "load_item" in p_old and p_old.load_item == cr: p_old.load_item = null
		cr.place(wh, idx_c[1], false)
	for car in train.cars.slice(1): car.load_item = null
	for seat in truck.seats: seat.load_item = null
	truck.stopped = false
	truck.waiting_stop = wh
	truck.dwell_remaining = truck.STOP_SECONDS
	_world._helpers.arrive(train, station)
	_world._helpers.arrive_truck(truck, wh)
	for _i in 300:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(0.2)
	var all_owners: Dictionary = {}
	var dup_owner := false
	var train_taken := 0
	var truck_taken := 0
	var backlinks_ok := true
	var ramp_left: Array = []
	for cr in [crate_out, crate_b, crate_c]:
		var parent = cr.get_parent()
		if parent == wh:
			ramp_left.append(cr)
		else:
			if all_owners.has(parent): dup_owner = true
			all_owners[parent] = cr
			if not ("load_item" in parent and parent.load_item == cr): backlinks_ok = false
			if parent in train.cars.slice(1): train_taken += 1
			elif parent in truck.seats: truck_taken += 1
	var ramp_distinct := true
	for i in ramp_left.size():
		for j in range(i + 1, ramp_left.size()):
			if ramp_left[i].saved_position().distance_to(ramp_left[j].saved_position()) < 14.0:
				ramp_distinct = false
	_check(train_taken >= 1 and truck_taken >= 1, "Simultaneous train and truck both claim at least one crate (train=%d truck=%d)" % [train_taken, truck_taken])
	_check(not dup_owner and backlinks_ok and ramp_distinct, "Simultaneous train and truck keep unique seats, valid load_item backlinks and distinct ramp slots")
	_check(train._loading_holds == 0 and truck.loading_holds == 0 and Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Simultaneous train and truck release all loading holds and keep save valid")
	# Regression: holding a wagon's crate while train is at transshipment station never duplicates a wagon slot!
	_world._helpers.cancel_all_visits()
	for car in train.cars.slice(1): car.load_item = null
	for seat in truck.seats: seat.load_item = null
	crate_out.place(wh, wh.SLOTS[0], false)
	crate_b.place(wh, wh.SLOTS[1], false)
	train.cars[1].load_item = crate_c
	crate_c.place(train.cars[1], Vector2.ZERO, false)
	_world._pick_up_cargo(crate_c, crate_c.global_position)
	_world._helpers.arrive(train, station)
	for _i in 240:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_world._cancel_interaction()
	_check(train.cars[1].load_item == crate_c and train.cars[2].load_item != crate_c and Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Holding a wagon's crate during transshipment never duplicates the wagon slot")
	# Regression: mid-slide drag-cancel, plain tap, z-order & unrelated Undo!
	var reset_transship_slide := func() -> Node2D:
		_world._helpers.cancel_all_visits()
		for car in train.cars.slice(1): car.load_item = null
		crate_out.place(wh, wh.SLOTS[0], false)
		crate_b.place(wh, wh.SLOTS[1], false)
		crate_c.place(wh, wh.SLOTS[2], false)
		train.stopped = true
		train._waiting_station = station
		station.helpers = true
		if wh not in _world._features:
			wh.show()
			_world._features.append(wh)
		_world._helpers.arrive(train, station)
		for _i in 120:
			_world._helpers._process(1.0 / 60.0)
			if train._loading_holds > 0:
				for cr in [crate_out, crate_b, crate_c]:
					if cr.is_moving(): return cr
		return null
	var sliding_crate: Node2D = reset_transship_slide.call()
	_check(sliding_crate != null and train._loading_holds > 0, "Crate starts sliding from warehouse ramp to train wagon")
	_check(sliding_crate != null and sliding_crate.z_index > train.z_index, "Sliding crate renders above train z_index in 2D")
	var ramp_home: Vector2 = _world._helpers.platform_position(sliding_crate)
	var h_snap := Main.HistoryState.capture(_world)
	var h_rec: Dictionary = h_snap.cargo.filter(func(r): return r.node == sliding_crate)[0]
	_check(h_rec.parent == wh and h_rec.position.distance_to(ramp_home) < 0.1, "History snapshot mid-transship slide records warehouse ramp slot, not wagon")
	# Plain tap (dragged=false) on a sliding crate returns it cleanly to its ramp slot instead of dropping on meadow/platform.
	sliding_crate._settle.custom_step(0.5)
	_world._pick_up_cargo(sliding_crate, sliding_crate.global_position)
	_world._drop_cargo(false)
	_check(sliding_crate.get_parent() == wh and sliding_crate.saved_position().distance_to(ramp_home) < 0.1, "Plain tap on a sliding crate returns it to its ramp slot")
	# Drag-cancel mid-slide returns crate to ramp slot.
	sliding_crate = reset_transship_slide.call()
	_check(sliding_crate != null, "Crate starts sliding before drag-cancel check")
	ramp_home = _world._helpers.platform_position(sliding_crate)
	_world._pick_up_cargo(sliding_crate, sliding_crate.global_position)
	_world._cancel_interaction()
	_check(sliding_crate.get_parent() == wh and sliding_crate.saved_position().distance_to(ramp_home) < 0.1, "Drag-cancel mid-transship slide returns crate to its ramp slot")
	# Unrelated Undo mid-slide resets pending boarding safely while keeping the active visit alive to finish!
	sliding_crate = reset_transship_slide.call()
	_check(sliding_crate != null, "Crate starts sliding before unrelated Undo check")
	ramp_home = _world._helpers.platform_position(sliding_crate)
	var before_unrelated := Main.HistoryState.capture(_world)
	var unrelated_rock := Main.RockCluster.new()
	unrelated_rock.world = _world
	unrelated_rock.position = Vector2(200, 120)
	_world.add_child(unrelated_rock)
	_world._features.append(unrelated_rock)
	Main.HistoryState.apply(_world, before_unrelated)
	_check(unrelated_rock not in _world._features, "Unrelated rock edit is undone by HistoryState.apply")
	_check(train._loading_holds == 0 and _world._helpers._visits.size() == 1, "Unrelated Undo resets loading_holds while keeping active visit alive")
	_check(sliding_crate.get_parent() == wh and sliding_crate.saved_position().distance_to(ramp_home) < 0.1, "Unrelated Undo mid-transship slide returns crate to its ramp slot")
	for _i in 240:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_check(_world._helpers._visits.is_empty() and train._loading_holds == 0, "Visit kept across unrelated Undo completes cleanly with zero holds")
	_check([crate_out, crate_b, crate_c].any(func(cr): return cr.get_parent() in train.cars.slice(1)), "Resumed visit after unrelated Undo finishes loading crates")
	# Cancel visit checks: departing train, helpers switched off, warehouse detached/deleted mid-slide.
	sliding_crate = reset_transship_slide.call()
	_check(sliding_crate != null and train._loading_holds > 0, "Train holds while crate slides before departure cancel")
	ramp_home = _world._helpers.platform_position(sliding_crate)
	train.stopped = false
	_world._helpers._process(1.0 / 60.0)
	_check(train._loading_holds == 0 and _world._helpers._visits.is_empty(), "Train departing mid-slide cancels visit and clears loading_holds")
	_check(sliding_crate.get_parent() == wh and sliding_crate.saved_position().distance_to(ramp_home) < 0.1, "Train departing mid-slide returns crate to its warehouse ramp slot")
	sliding_crate = reset_transship_slide.call()
	_check(sliding_crate != null and train._loading_holds > 0, "Train holds while crate slides before helpers-off cancel")
	station.helpers = false
	_world._helpers._process(1.0 / 60.0)
	_check(train._loading_holds == 0 and _world._helpers._visits.is_empty(), "Switching helpers off mid-slide cancels visit and clears loading_holds")
	# Moving/deleting a linked warehouse detaches the crate part and clears holds while keeping the station's passenger visit alive!
	sliding_crate = reset_transship_slide.call()
	_check(sliding_crate != null and train._loading_holds > 0, "Train holds while crate slides before warehouse-detach cancel")
	ramp_home = _world._helpers.platform_position(sliding_crate)
	var keep_pax := Main.Cargo.new()
	keep_pax.character_kind = "person"
	station.add_child(keep_pax)
	keep_pax.place(station, station.helper_spots()[0], false)
	_world._cargo.append(keep_pax)
	_world._helpers.cancel_station_visits(wh)
	_world._features.erase(wh)
	_world._refresh_station_stops()
	_check(train._loading_holds == 0 and sliding_crate.get_parent() == wh and sliding_crate.saved_position().distance_to(ramp_home) < 0.1, "Detaching warehouse mid-slide releases hold and returns crate to ramp")
	_check(_world._helpers._visits.size() == 1 and _world._helpers._visits[0].get("warehouse") == null, "Detaching warehouse keeps the station visit alive with warehouse=null")
	for _i in 240:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_check(keep_pax.get_parent() in train.cars.slice(1) and _world._helpers._visits.is_empty() and train._loading_holds == 0, "Station passenger still boards cleanly after linked warehouse is detached")
	# Regression: Undo that removes the train or truck ends its visit without boarding figures or crates onto the hidden removed vehicle.
	if wh not in _world._features:
		wh.show()
		_world._features.append(wh)
	_world._refresh_station_stops()
	for car in train.cars.slice(1): car.load_item = null
	keep_pax.place(station, station.helper_spots()[0], false)
	crate_out.place(wh, wh.SLOTS[0], false)
	crate_b.place(wh, wh.SLOTS[1], false)
	crate_c.place(wh, wh.SLOTS[2], false)
	_world._trains.erase(train)
	train.hide()
	_world._cars.erase(truck)
	truck.hide()
	var before_vehicles := Main.HistoryState.capture(_world)
	# Restore train, start a visit, then undo back to before the train existed.
	_world._trains.append(train)
	train.show()
	train.stopped = true
	train._waiting_station = station
	station.helpers = true
	_world._helpers.arrive(train, station)
	_check(_world._helpers._visits.size() == 1, "Train visit starts before Undo removes train")
	Main.HistoryState.apply(_world, before_vehicles)
	_check(train not in _world._trains and not train.visible and train._waiting_station == station, "Undo hides removed train and leaves _waiting_station set")
	for _i in 240:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_check(_world._helpers._visits.is_empty(), "Visit ends when Undo removes its train")
	_check(keep_pax.get_parent() == station and crate_out.get_parent() == wh and Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Removed train receives neither platform figures nor ramp crates and save stays valid")
	# Same check for a truck visit whose truck is removed by Undo.
	_world._cars.append(truck)
	truck.show()
	truck.stopped = false
	truck.waiting_stop = wh
	truck.dwell_remaining = truck.STOP_SECONDS
	truck.speed = 0.0
	_world._helpers.arrive_truck(truck, wh)
	_check(_world._helpers._visits.size() == 1, "Truck visit starts before Undo removes truck")
	Main.HistoryState.apply(_world, before_vehicles)
	_check(truck not in _world._cars and not truck.visible and truck.waiting_stop == wh, "Undo hides removed truck and leaves waiting_stop set")
	for _i in 240:
		_world._helpers._process(1.0 / 60.0)
		for c in _world._cargo:
			if c.is_moving(): c._settle.custom_step(1.0)
	_check(_world._helpers._visits.is_empty(), "Visit ends when Undo removes its truck")
	_check(crate_out.get_parent() == wh and Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Removed truck receives no ramp crates and save stays valid")


func _drive_truck() -> void:
	await _truck_gate_queue()
	await _stream_bridge_world()
	var truck := _spawn_road_car(Main.RoadKind.TRUCK, 100, 1)
	for slot in truck.seats:
		var crate := Main.Cargo.new()
		slot.add_child(crate)
		slot.load_item = crate
		_world._cargo.append(crate)
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(truck.get_instance_id()) and not _world.request_bus_doors(), "Truck has steering but no bus doors")
	drive.gas_held = true
	_fd_steps(drive, 254)
	_check(truck.live_support() and truck.position.x > 480 and drive.drive_speed < drive.MAX_FORWARD_SPEED, "A loaded truck climbs the bridge at reduced speed")
	_fd_steps(drive, 190)
	_check(not truck.live_support() and truck.position.x > 700, "The loaded truck leaves the other ramp")
	_world.request_free_drive_stop()
	_check(truck.road == 0 and not truck.free_drive and not truck.stopped and truck.seats[1].load_item == _world._cargo[1], "Loaded handback rejoins the lane")
	_advance_cars(6.0)
	_check(truck.direction == -1 and truck.position.x < 800 and _world._cargo[0].global_position.is_equal_approx(truck.to_global(Vector2(Main.RoadKind.BED_SLOTS[0], 0))), "AI turns the bed and its crates at the road end")
	var fixture: Dictionary = await _connected_rail_world()
	_world.request_free_drive_stop()
	fixture.record.feature.approaching = true
	_world._select_tool(Action.TRUCK)
	_check(_world._traffic.crossing_blocked(fixture.record) and not _world._car_placement(Vector2(587, 81)).valid and _world._car_placement(Vector2(587, 69)).valid, "First truck respects closed gate at 69 units and fits at 81")
	_world._select_tool(Action.CAR)
	_check(_world._car_placement(Vector2(587, 81)).valid, "Checking the long prototype leaves the car clearance unchanged")
	truck = _junction_car(-1, 0, 1, Main.RoadKind.TRUCK)
	truck.stopped = true
	truck.position = Vector2(587, 30)
	truck.rotation = PI * 0.5
	_world.request_free_drive_start(truck.get_instance_id())
	drive = _world._free_drive
	fixture.record.feature.approaching = true
	drive.gas_held = true
	_fd_steps(drive, 150)
	_check(truck.position.y > 70 and truck.position.y < 79, "A closed crossing holds the truck by its long nose")
	fixture.record.feature.approaching = false
	_fd_steps(drive, 210)
	_check(truck.position.y > 220, "The truck clears the reopened crossing")
	_world.request_free_drive_stop()


func _drive_bus_motion() -> void:
	await _stream_bridge_world()
	var bus := _junction_car(0, 100, 1, "bus")
	_world._traffic.adopt_network()
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(bus.get_instance_id()), "The bus can be driven by hand")
	if not drive.active: return
	drive.gas_held = true
	var peak := 0.0
	for i in 300:
		drive.step(1.0 / 60.0)
		if drive.support != null: peak = maxf(peak, drive.support.height)
		if bus.position.x >= 500: break
	_check(bus.position.x >= 500 and peak > 0.4 and bus.live_support(), "The longer bus climbs the ramp in its lane (%v, %.2f)" % [bus.position, peak])
	drive.steer_input = 1.0
	_fd_steps(drive, 20)
	_check(bus.live_support() and bus.position.y < 415, "The bus stays inside the deck rails")
	drive.steer_input = 0.0
	bus.position = Vector2(500, 413)
	bus.rotation = 0.0
	_fd_steps(drive, 220)
	_check(bus.position.x > 700 and drive.support == null, "The whole bus comes down the other ramp")
	_place_driven(drive, Vector2(300, 180), 0)
	drive.steer_input = 1.0
	_fd_steps(drive, 60)
	var bus_turn: float = bus.rotation
	_place_driven(drive, Vector2(300, 180), 0)
	drive.steer_input = 1.0
	drive.long_body = false
	_fd_steps(drive, 60)
	_check(bus_turn > 0.1 and bus_turn < bus.rotation * 0.8, "The bus makes a wider turn than a car (%.2f against %.2f)" % [bus_turn, bus.rotation])
	drive.long_body = true
	_place_driven(drive, Vector2(300, 160), 0)
	drive.obstacles._box(Transform2D.IDENTITY, Rect2(360, 100, 20, 120), Vector2(0, 1))
	_fd_steps(drive, 100)
	_check(bus.position.x > 320 and bus.position.x < 332, "A wall stops the nose of the longer bus")
	_world.request_free_drive_stop()
	_check(bus.road < 0 and _world.vehicle_drive_action(bus.get_instance_id()) == "depart"
		and _world.request_road_vehicle_action(bus.get_instance_id(), "depart") and bus.road == 0,
		"Play returns a parked bus to AI traffic")
	var fixture: Dictionary = await _connected_rail_world()
	_world.request_free_drive_stop()
	bus = _junction_car(-1, 0, 1, "bus")
	bus.stopped = true
	bus.position = Vector2(587, 30)
	bus.rotation = PI * 0.5
	_world.request_free_drive_start(bus.get_instance_id())
	drive = _world._free_drive
	fixture.record.feature.approaching = true
	drive.gas_held = true
	_fd_steps(drive, 150)
	_check(bus.position.y > 70 and bus.position.y < 79, "A closed crossing stops the bus by its nose")
	fixture.record.feature.approaching = false
	_fd_steps(drive, 160)
	_check(bus.position.y > 220, "The bus fits through the open crossing (%v)" % bus.position)
	_place_driven(drive, Vector2(587, 172), PI * 0.5)
	_world.request_free_drive_stop()
	_check(bus.road < 0 and absf(bus.position.y - 150) > 47, "Parking clears even the tail of a bus from the track")


func _drive_bus_doors() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(120, 360), Vector2(850, 360)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(330, 410)])
	_tool(Action.BUS_TERMINAL)
	_stroke([Vector2(850, 360)])
	var stop = _world._features.filter(func(f): return f.kind == "bus_stop")[0]
	var terminal = _world._features.filter(func(f): return f.kind == "bus_terminal")[0]
	var bus := _junction_car(0, 120, 1, "bus")
	_world._traffic.adopt_network()
	_world._refresh_wishes()
	var waiting: Array = stop.get_children().filter(func(child): return "character_kind" in child)
	var count: int = _world._cargo.size()
	var id := bus.get_instance_id()
	var drive = _world._free_drive
	_check(_world.request_free_drive_start(id), "Free Drive accepts a bus with waiting passengers")
	if not drive.active: return
	_world._refresh_wishes()
	_check(waiting.size() == 2 and waiting.all(func(item): return item.trip_to == terminal), "The only bus still serves its stops during Free Drive")
	drive.gas_held = true
	_fd_steps(drive, 120)
	_check(bus.position.x > 330 and bus.waiting_stop == null and not _world.request_bus_doors(), "No auto-stop or door opening on the move")
	drive.clear_inputs()
	var at: Vector2 = stop.to_global(Vector2(0, -Main.BusStop.SIDE))
	_place_driven(drive, at, PI)
	bus.speed = 0.0
	_check(_world.request_bus_doors() and bus.waiting_stop == stop, "A bus pulled up close from the other direction still serves the stop")
	_world.request_bus_doors()
	_place_driven(drive, at, 0)
	_check(_world.request_bus_doors() and bus.waiting_stop == stop, "Opening beside a platform starts a visit")
	drive.gas_held = true
	_fd_steps(drive, 8)
	_check(bus.position == at and drive.drive_speed == 0.0 and drive.doors_open, "A short brush of Gas neither moves an open bus nor shuts its doors")
	drive.clear_inputs()
	_fd_steps(drive, 1)
	_world._helpers._process(0.8)
	_world._helpers._process(1.0)
	_check(waiting.any(func(item): return item.is_moving()) and not _world.request_bus_doors(), "Doors stay open for a boarding passenger")
	var snapshot := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(snapshot) and snapshot.cargo.size() == count, "Saving during boarding preserves all passengers")
	drive.gas_held = true
	_fd_steps(drive, 40)
	_check(drive.doors_open and drive._close_when_boarded and bus.position == at, "Held Gas waits for the passenger who is walking")
	drive.gas_held = false
	_fd_steps(drive, 1)
	_check(drive.doors_open and not drive._close_when_boarded, "Letting go of Gas keeps the doors open after all")
	_world.request_free_drive_stop()
	Support.advance_animations(self, 2.0)
	_check(bus.road == 0 and bus.loading_holds == 0 and bus.waiting_stop == null and waiting.all(func(item): return item.get_parent() == stop and stop.platform_hit_test(item.global_position)), "Handback returns pending walkers to the platform without late boarding")
	# Take over an AI visit after a helper has already acquired its hold.
	bus.waiting_stop = stop
	bus.dwell_remaining = 4.0
	_world._helpers.arrive_bus(bus, stop)
	for dt in [0.8, 1.0, 0.1]: _world._helpers._process(dt)
	_check(bus.loading_holds > 0, "AI visit is boarding before takeover")
	_world.request_free_drive_start(id)
	Support.advance_animations(self, 2.0)
	_check(bus.loading_holds == 0 and bus.waiting_stop == null and bus.seats.all(func(seat): return seat.load_item == null),
		"Taking over cancels pending AI boarding and releases its hold")
	_place_driven(drive, at, 0)
	_world.request_bus_doors()
	_world._helpers._process(0.8)
	_world._helpers._process(1.0)
	var manual_visit: int = _world._helpers._visits[0].id
	var ai := _junction_car(0, stop.dock_offset - 12.0, 1, "bus")
	_world._traffic.bind_car(ai)
	ai.pose()
	for i in 90:
		_world._traffic.step(1.0 / 60)
		if ai.waiting_stop == stop: break
	_check(ai.waiting_stop == stop and waiting.any(func(item): return item.is_moving())
		and _world._helpers._visits.any(func(visit): return visit.id == manual_visit and visit.train == bus),
		"An AI arrival preserves the open bus's visit and its walking passenger")
	_run_helpers()
	_check(ai.seats.all(func(seat): return seat.load_item == null) and waiting.all(func(item): return item.get_parent() in bus.seats),
		"Both passengers board only the manual bus despite the second arrival")
	_check(bus.seats.all(func(seat): return seat.load_item in waiting) and _world.request_bus_doors(), "Both passengers board and the doors close")
	var occupied := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(occupied) and occupied.cargo.filter(func(item): return item.parent == "bus").size() == 2,
		"Seated passengers save on the detached bus")
	_place_driven(drive, terminal.to_global(Vector2(210, 0)), -PI * 0.5)
	_check(_world.request_bus_doors() and bus.waiting_stop == terminal, "A manual bus serves the terminal bay")
	_run_helpers()
	_check(waiting.all(func(item): return item.get_parent() == terminal and item.arrived) and _world._cargo.size() == count, "The same passengers alight once at their destination")
	_world.request_free_drive_stop()
	await _fresh()
	Main.WorldStore.restore(_world, JSON.parse_string(JSON.stringify(snapshot)))
	var restored: Node2D = _world._cars[0]
	_check(_world._cargo.size() == count and restored.seats.all(func(seat): return seat.load_item == null) and _world._cargo.all(func(item): return item.get_parent().platform_hit_test(item.global_position)), "Reload during boarding keeps people on their original platforms")


## Bus stops of Free Drive: how far off a child may stop, and rides without any
## connected destination.
func _manual_bus_rides() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1100, 400)]), PackedVector2Array([Vector2(100, 900), Vector2(1100, 900)])])
	_world._roads.prepare_network()
	var stop := _placed_stop(Vector2(500, 450))
	var bus := _junction_car(0, 200.0, 1, "bus")
	_world._traffic.adopt_network()
	var riders: Array = []
	for spot in [stop.SEATS[0], stop.SEATS[1]]: riders.append(_standing_person(stop, spot))
	# One more just outside the shelter, on the grass; another too far away.
	var beside := _standing_person(_world._cargo_layer, stop.to_global(Vector2(-46, 10)))
	var away := _standing_person(_world._cargo_layer, stop.to_global(Vector2(-90, 10)))
	_world._refresh_wishes()
	_check(not _world._helpers._has_trip_business(bus, stop) and riders.all(func(item): return item.trip_to == null), "An AI bus finds no business at a lone stop")
	_world._helpers.arrive_bus(bus, stop)
	_check(_world._helpers._visits.is_empty(), "An AI bus starts no visit at a lone stop")
	_world.request_free_drive_start(bus.get_instance_id())
	var drive = _world._free_drive
	var bay := stop.to_global(Vector2(0, -stop.SIDE))
	for sample in [[Vector2(59, 0), 0.0, true], [Vector2(-59, 0), 0.0, true], [Vector2(61, 0), 0.0, false], [Vector2(0, 33), 0.0, true], [Vector2(0, -33), 0.0, true], [Vector2(0, -35), 0.0, false],
			[Vector2.ZERO, 0.94, true], [Vector2.ZERO, -0.94, true], [Vector2.ZERO, 0.97, false], [Vector2(47, -27), PI, true], [Vector2(50, 0), PI, false], [Vector2(0, -29), PI, false], [Vector2.ZERO, PI - 0.84, true], [Vector2.ZERO, PI - 0.87, false]]:
		_place_driven(drive, bay + sample[0], sample[1])
		_check((drive.platform() == stop) == sample[2], "Bus stop box at %s, %.2f rad: %s" % [sample[0], sample[1], sample[2]])
	_place_driven(drive, bay, 0.0)
	drive.drive_speed = 12.0
	bus.speed = 12.0
	_check(drive.platform() == null and drive.platform(true) == stop, "Only a tap accepts a creeping bus")
	drive.drive_speed = 18.5
	_check(drive.platform(true) == null and not _world.request_bus_doors(), "Faster than creeping, the doors stay shut")
	_place_driven(drive, bay - Vector2(150, 0), 0.0)
	bus.speed = 0.0
	drive._refresh_bay()
	_check(drive.active_bay_feature == stop and not drive.active_bay_ready, "An approached stop is shown but not ready")
	_place_driven(drive, bay - Vector2(170, 0), 0.0)
	drive._refresh_bay()
	_check(drive.active_bay_feature == null and _world.world_state.read_service_bay() == null, "Farther away nothing is shown")
	_place_driven(drive, bay + Vector2(-40, -6), 0.2)
	drive.drive_speed = 17.0
	bus.speed = 17.0
	_check(_world.request_bus_doors() and drive.drive_speed == 0.0 and bus.speed == 0.0 and not drive._reverse_armed and bus.waiting_stop == stop, "A Door tap stops a creeping bus and opens")
	_run_helpers()
	var aboard: Array = bus.seats.map(func(seat): return seat.load_item)
	_check(aboard.all(func(item): return item != null and item.trip_to == null and item.get_meta("boarded_stop", null) == stop), "Figures at a lone stop come along for a ride")
	_check(away.get_parent() == _world._cargo_layer, "A figure farther away stays where it is")
	_world.request_bus_doors()
	_world.request_bus_doors()
	_run_helpers()
	_check(aboard.all(func(item): return item.get_parent() in bus.seats), "Opening again at the same stop keeps the riders")
	# Gas: the doors shut by themselves after a moment and the bus rolls on.
	drive.gas_held = true
	_fd_steps(drive, 8)
	var brushed: bool = drive.doors_open
	_fd_steps(drive, 12)
	_check(brushed and not drive.doors_open and not bus.manual_doors_open and bus.waiting_stop == null and drive.drive_speed > 0.0, "Held Gas shuts the doors and drives on")
	drive.clear_inputs()
	# The other stop is on a road that nothing connects to the first one.
	var other := _placed_stop(Vector2(700, 950))
	_world._traffic.adopt_network()
	_check(not _world._traffic.stops_connected(stop, other), "Fixture: the second stop is on another road")
	_place_driven(drive, other.to_global(Vector2(0, -other.SIDE)), 0.0)
	bus.speed = 0.0
	_check(_world.request_bus_doors(), "The doors open at the disconnected stop")
	_run_helpers()
	_check(aboard.all(func(item): return item.get_parent() == other and item.arrived and not item.has_meta("boarded_stop") and other.platform_hit_test(item.global_position)), "Riders get off at another stop, even a disconnected one")
	_check(bus.seats.all(func(seat): return seat.load_item == null), "Those who just got off do not board again")
	# The remaining person beside the first shelter, interrupted while walking.
	_world.request_bus_doors()
	_place_driven(drive, bay, 0.0)
	var left: Array = (riders + [beside]).filter(func(item): return item not in aboard)
	_world.request_bus_doors()
	for i in 6:
		_world._helpers._process(0.4)
		if left[0].is_moving(): break
	_check(left.size() == 1 and left[0].is_moving() and _world._helpers.bus_walking(bus), "The last figure sets off to the bus")
	drive.gas_held = true
	_fd_steps(drive, 30)
	_check(drive.doors_open and bus.position == bay, "Gas does not leave a walking figure behind")
	Support.advance_animations(self, 3.0)
	Support.settle_animations(self) # The short seat snap follows the walk.
	_fd_steps(drive, 20)
	_check(not drive.doors_open and drive.drive_speed > 0.0 and left[0].get_parent() in bus.seats, "Once aboard, the doors shut and the bus leaves by itself")
	drive.clear_inputs()
	_world.request_free_drive_stop()
	_check(drive.active_bay_feature == null and not drive.active_bay_ready and _world.world_state.read_service_bay() == null, "Ending the drive hides the bay")
	# Two stops facing each other: the one on the bus's own side wins.
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1100, 400)])])
	_world._roads.prepare_network()
	var facing := _placed_stop(Vector2(500, 350))
	_world._traffic.adopt_network()
	_world.request_free_drive_start(bus.get_instance_id())
	_place_driven(drive, bay + Vector2(0, -12), 0.0)
	var own: bool = drive.platform() == stop
	_place_driven(drive, facing.to_global(Vector2(0, -facing.SIDE)) + Vector2(0, 12), PI)
	_check(facing.direction == -stop.direction and own and drive.platform() == facing, "Of two facing stops the bus serves the one on its side")
	_world.request_free_drive_stop()


## Who may board the child's bus: anybody without a goal or bound for another bus
## stop, but nobody bound for a train station or for this very stop.
func _manual_bus_destinations() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1100, 400)]), PackedVector2Array([Vector2(100, 900), Vector2(1100, 900)])])
	_world._roads.prepare_network()
	var stop := _placed_stop(Vector2(500, 450))
	var other := _placed_stop(Vector2(700, 950))
	var bus := _junction_car(0, 200.0, 1, "bus")
	_world._traffic.adopt_network()
	var station := Main.Station.new()
	_world.add_child(station)
	var to_train := _standing_person(stop, stop.SEATS[0])
	var to_here := _standing_person(stop, stop.SEATS[1])
	var across := _standing_person(stop, Vector2.ZERO)
	_check(not _world._traffic.stops_connected(stop, other), "Fixture: no road joins the two stops")
	_world.request_free_drive_start(bus.get_instance_id())
	var drive = _world._free_drive
	_place_driven(drive, stop.to_global(Vector2(0, -stop.SIDE)), 0.0)
	_check(_world.request_bus_doors(), "The doors open for three different wishes")
	# Set only now: opening refreshes the wishes and drops those without a road there.
	to_train.trip_to = station
	to_here.trip_to = stop
	across.trip_to = other
	_check(not _world._helpers._trip_ready(to_train, bus, stop), "A trip to a train station is no business for a bus")
	_run_helpers()
	_check(to_train.get_parent() == stop and to_train.trip_to == station and to_here.get_parent() == stop, "Figures bound for a train station or for this stop stay")
	_check(across.get_parent() in bus.seats and across.trip_to == other and not across.has_meta("boarded_stop"), "A figure bound for a disconnected bus stop boards")
	# Brake wins over Gas also with the doors open.
	drive.gas_held = true
	drive.brake_held = true
	_fd_steps(drive, 30)
	_check(drive.doors_open, "Gas together with the brake keeps the doors open")
	drive.clear_inputs()
	_world.request_bus_doors()
	_place_driven(drive, other.to_global(Vector2(0, -other.SIDE)), 0.0)
	_world.request_bus_doors()
	_run_helpers()
	_check(across.get_parent() == other and across.arrived and across.trip_to == null and bus.seats.all(func(seat): return seat.load_item == null), "It gets off at the stop it wished for")
	# An interrupted walk leaves no trace of a ride.
	across.arrived = false
	_world.request_bus_doors()
	_place_driven(drive, stop.to_global(Vector2(0, -stop.SIDE)), 0.0)
	_world.request_bus_doors()
	to_train.trip_to = station
	for i in 12:
		_world._helpers._process(0.2)
		if to_here.is_moving(): break
	Support.advance_animations(self, 0.2)
	_check(to_here.is_moving(), "A figure without a goal sets off")
	_world.request_free_drive_stop()
	_check(to_here.get_parent() == stop and not to_here.is_moving() and not to_here.has_meta("boarded_stop"), "An interrupted boarding leaves no place of boarding behind")
	# The edges of a platform survive the way there and back at any rotation.
	for angle in [0.0, 0.4, 1.9, -2.6]:
		stop.rotation = angle
		for corner in [Vector2(-999, -999), Vector2(999, -999), Vector2(999, 999), Vector2(-999, 999)]:
			_check(stop.platform_hit_test(stop.to_global(stop.clamp_to_platform(corner))), "A clamped figure stands on the platform at %.1f rad" % angle)


## The Driving Assistant (Free Drive II, Stage D), driven through real steps.
func _free_drive_assist_checks() -> void:
	var parts := {"roads": _assist_roads, "corner": _assist_tight_corner, "lanes": _lane_through_corner, "sharp": _lane_through_sharp_corner, "reversal": _assist_reversal, "authority": _assist_authority, "junction": _assist_junction, "obstacles": _assist_obstacles,
		"signals": _assist_signals, "traffic": _assist_traffic, "bays": _assist_bays, "levels": _assist_levels, "memory": _assist_memory}
	for part in parts:
		if not _assist_only.is_empty() and part != _assist_only: continue
		await parts[part].call()


## A fresh world with these roads and one driven vehicle, the assistant on.
func _assist_world(paths: Array, kind := "car", offset := 100.0) -> Node2D:
	await _fresh()
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._roads.replace(paths)
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	return _assist_vehicle(kind, offset)


func _assist_vehicle(kind := "car", offset := 100.0) -> Node2D:
	var car := _junction_car(0, offset, 1, kind)
	_world._traffic.adopt_network()
	_world.request_free_drive_assist(true)
	_check(_world.request_free_drive_start(car.get_instance_id()) and _world._free_drive.assist_enabled, "Assistant fixture: a driven %s" % kind)
	return car


## Distance from the middle of the nearest road.
func _assist_off_road(at: Vector2) -> float:
	var best := INF
	for curve in _world._roads.network.curves: best = minf(best, at.distance_to(curve.get_closest_point(at)))
	return best


static func _assist_arc(center: Vector2, radius: float, from: float, to: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := maxi(2, ceili(absf(to - from) * radius / 12.0))
	for i in steps + 1: points.append(center + Vector2.from_angle(lerpf(from, to, float(i) / steps)) * radius)
	return points


func _assist_roads() -> void:
	# Straight: no weaving in the lane, and back to it from the wrong side.
	var car := await _assist_world([PackedVector2Array([Vector2(0, 400), Vector2(2600, 400)])])
	var drive = _world._free_drive
	drive.gas_held = true
	var steered := 0.0
	for i in 300:
		drive.step(1.0 / 60.0)
		steered = maxf(steered, absf(drive.assist.steer_nudge))
	_check(steered == 0.0 and is_equal_approx(car.position.y, 413.0) and is_equal_approx(drive.drive_speed, drive.MAX_FORWARD_SPEED), "Centred on a straight road the assistant leaves the wheel and the speed alone (%.3f, %.1f)" % [steered, car.position.y])
	_check(drive.cue_state == drive.Assist.Cue.LANE, "Following a road shows the lane cue")
	_place_driven(drive, Vector2(300, 389), 0.12)
	drive.assist.reset()
	var crossings := 0
	var last := -1.0
	var largest := 0.0
	var twitch := 0.0
	var before := 0.0
	for i in 600:
		drive.step(1.0 / 60.0)
		largest = maxf(largest, absf(drive.assist.steer_nudge))
		twitch = maxf(twitch, absf(drive.assist.steer_nudge - before))
		before = drive.assist.steer_nudge
		var side := signf(car.position.y - 413.0) if absf(car.position.y - 413.0) > 3.5 else 0.0
		if side != 0.0 and side != last:
			crossings += 1
			last = side
	_check(absf(car.position.y - 413.0) < 3.5 and absf(car.rotation) < 0.06 and crossings <= 1, "From the other lane it eases into the right-hand one without weaving (%.1f, %d swings)" % [car.position.y, crossings])
	_check(largest <= drive.Assist.MAX_ASSIST_STEER and twitch <= drive.Assist.STEER_SLEW / 60.0 + 0.0001, "The nudge keeps its bound and its slew rate (%.2f, %.3f)" % [largest, twitch])

	# A closed loop, both ways round, hands off the wheel.
	var loop := _assist_arc(Vector2(700, 700), 260.0, 0.0, TAU)
	loop[-1] = loop[0]
	for kind in ["car", "bus", Main.RoadKind.TRUCK]:
		for direction in [1, -1]:
			await _assist_world([loop], kind)
			car = _world._cars[0]
			drive = _world._free_drive
			_world.request_free_drive_stop()
			car.direction = direction
			car.offset = 400.0
			_world._traffic.bind_car(car)
			car.pose()
			_world.request_free_drive_start(car.get_instance_id())
			drive.gas_held = true
			var worst := 0.0
			var turned := 0.0
			var previous := (car.position - Vector2(700, 700)).angle()
			for i in 1800:
				drive.step(1.0 / 60.0)
				worst = maxf(worst, _assist_off_road(car.position))
				var now := (car.position - Vector2(700, 700)).angle()
				turned += absf(angle_difference(previous, now))
				previous = now
			_check(worst < 26.0 and turned > TAU and drive.assist.engaged, "A %s follows a round road by itself, direction %d (%.1f off the middle, %.1f turns)" % [kind, direction, worst, turned / TAU])

	# A hairpin of radius 110 between two straights.
	var hairpin := PackedVector2Array([Vector2(0, 300), Vector2(900, 300)])
	hairpin.append_array(_assist_arc(Vector2(900, 410), 110.0, -PI * 0.5, PI * 0.5))
	hairpin.append(Vector2(0, 520))
	car = await _assist_world([hairpin], "car", 200.0)
	drive = _world._free_drive
	drive.gas_held = true
	var slowest := INF
	var widest := 0.0
	for i in 1500:
		drive.step(1.0 / 60.0)
		if car.position.x > 900: slowest = minf(slowest, drive.drive_speed)
		widest = maxf(widest, _assist_off_road(car.position))
		if car.position.y > 480 and car.position.x < 600: break
	_check(car.position.y > 480 and car.position.x <= 600 and widest < 30.0, "A hairpin is driven through hands-light (%v, %.1f off the middle)" % [car.position, widest])
	_check(slowest < drive.MAX_FORWARD_SPEED * 0.66 and slowest > 25.0 and drive.drive_speed > 100.0, "It is taken slower and the speed comes back after it (%.0f, then %.0f)" % [slowest, drive.drive_speed])
	_check(drive.cue_state == drive.Assist.Cue.LANE, "Slowing for a bend is no yielding")


## A right-angled bend as sharp as children draw them (34 units in the middle of the road),
## both lanes, hands off the wheel and with full gas.
func _tight_corner() -> PackedVector2Array:
	var corner := PackedVector2Array([Vector2(0, 300)])
	corner.append_array(_assist_arc(Vector2(700, 334), 34.0, -PI * 0.5, 0.0))
	corner.append(Vector2(734, 1100))
	return corner


func _assist_tight_corner() -> void:
	for kind in ["car", "bus"]:
		for direction in [1, -1]:
			var car := await _assist_world([_tight_corner()], kind)
			var drive = _world._free_drive
			_world.request_free_drive_stop()
			car.direction = direction
			car.offset = 400.0 if direction > 0 else 1100.0
			_world._traffic.bind_car(car)
			car.pose()
			_world.request_free_drive_start(car.get_instance_id())
			drive.gas_held = true
			var off := 0
			var lost := 0
			var widest := 0.0
			var slowest := INF
			var goal := Vector2(734, 700) if direction > 0 else Vector2(350, 300)
			for i in 900:
				drive.step(1.0 / 60.0)
				off += int(not drive.on_road())
				lost += int(not drive.assist.engaged)
				widest = maxf(widest, _assist_off_road(car.position))
				if i > 60: slowest = minf(slowest, drive.drive_speed)
				if car.position.distance_to(goal) < 30.0: break
			_check(car.position.distance_to(goal) < 30.0 and off == 0 and lost == 0 and widest < 26.0 and slowest > 20.0, "A %s holds a tight right angle by itself, %s lane (%d steps off the road, %d lost, %.1f off the middle, slowest %.0f)" % [kind, "inner" if direction > 0 else "outer", off, lost, widest, slowest])


## Vehicles run through the corners of the drawn line without a jerk or a step back.
func _lane_through_corner() -> void:
	var loop := _assist_arc(Vector2(1500, 700), 40.0, 0.0, TAU)
	loop[-1] = loop[0]
	await _assist_world([_tight_corner(), loop])
	_world.request_free_drive_stop()
	var network = _world._roads.network
	var backward := 0
	var sharpest := 0.0
	for edge in network.edges.size():
		for direction in [1, -1]:
			var before: Transform2D = network.lane_frame(edge, direction, 0.0)
			var at := 0.5
			while at <= network.edges[edge].length:
				var frame: Transform2D = network.lane_frame(edge, direction, at)
				if (frame.origin - before.origin).dot(before.x) <= 0.0: backward += 1
				sharpest = maxf(sharpest, absf(before.x.angle_to(frame.x)) / 0.5)
				before = frame
				at += 0.5
	_check(backward == 0 and sharpest < deg_to_rad(3.0), "Lanes never run backwards and turn gradually in a tight bend (%d steps back, %.1f degrees a unit)" % [backward, rad_to_deg(sharpest)])
	var length: float = network.edges[1].length
	var seam: float = absf(network.lane_frame(1, 1, length).x.angle_to(network.lane_frame(1, 1, 0.0).x))
	_check(network.edges.size() == 2 and seam < 0.001, "The heading runs on over the seam of a closed road (%.4f)" % seam)
	for direction in [1, -1]:
		var car := _junction_car(0, 550.0 if direction > 0 else 900.0, direction)
		car.stopped = false
		_world._traffic.adopt_network()
		var steps_back := 0
		var most := 0.0
		for i in 600:
			var from := car.transform
			_world._traffic.step(1.0 / 60.0)
			if from.origin.distance_to(car.position) > 0.01 and (car.position - from.origin).dot(from.x) < 0.0: steps_back += 1
			most = maxf(most, absf(angle_difference(from.get_rotation(), car.rotation)))
			if (car.position.y > 480.0) if direction > 0 else (car.position.x < 550.0): break
		_check(((car.position.y > 480.0) if direction > 0 else (car.position.x < 550.0)) and steps_back == 0 and most < deg_to_rad(4.0), "Traffic drives through a tight bend smoothly, direction %d (%d steps back, %.1f degrees a frame)" % [direction, steps_back, rad_to_deg(most)])
	# The turn into a short stub: its lanes cross just before the end.
	var from := Vector2.ZERO
	var to := Vector2(39, 9)
	var leaving := Vector2.from_angle(deg_to_rad(81.0))
	var usual := Vector2(22, 7.4)
	var traffic = _world._traffic
	var rounded: Vector2 = traffic._round_handles(from, Vector2.RIGHT, to, leaving, usual)
	var radius: float = traffic._least_radius(from, from + Vector2.RIGHT * rounded.x, to - leaving * rounded.y, to)
	_check(radius > 10.0 and radius > traffic._least_radius(from, from + Vector2.RIGHT * usual.x, to - leaving * usual.y, to) * 1.5, "A turn into a short stub is rounded off (radius %.1f)" % radius)
	var tight := PackedVector2Array([Vector2.ZERO, Vector2(8, 0), Vector2(20, 12), Vector2(20, 20)])
	var paced := _junction_car(0, 300.0, 1)
	paced.turn = {"distance": 0.0, "points": tight}
	paced.turn_curve = paced.curve_from(tight)
	var entered: float = traffic._turn_speed(paced)
	var known: PackedFloat32Array = paced.turn_paces
	paced.turn.distance = paced.turn_curve.get_baked_length()
	var left: float = traffic._turn_speed(paced)
	_check(entered <= traffic._plan_pace(tight) * 1.15 and left < INF and paced.turn_paces == known and paced.turn_paces_of == paced.turn_curve, "The limits of a turn are worked out once for its curve (%.0f in, %.0f out)" % [entered, left])
	paced.turn_curve = paced.curve_from(PackedVector2Array([Vector2.ZERO, Vector2(40, 0), Vector2(80, 0), Vector2(120, 0)]))
	paced.turn.distance = 0.0
	_check(traffic._turn_speed(paced) == INF, "Another curve gets its own limits")
	paced.turn = {}
	_check(traffic._plan_pace(PackedVector2Array([Vector2.ZERO, Vector2(8, 0), Vector2(20, 12), Vector2(20, 20)])) < traffic._plan_pace(PackedVector2Array([Vector2.ZERO, Vector2(22, 0), Vector2(40, 18), Vector2(40, 40)])), "The sharper turn is entered slower")


## Two straight pieces of road meeting in one sharp point: also there the inner lane only moves
## on. Where a road turns back onto itself the drawn heading holds, and lanes change sides.
func _lane_through_sharp_corner() -> void:
	for angle in [45.0, 60.0, 90.0]:
		for turn in [1.0, -1.0]:
			var bend := Vector2.from_angle(deg_to_rad(angle) * turn)
			await _assist_world([PackedVector2Array([Vector2(0, 600), Vector2(700, 600), Vector2(700, 600) + bend * 500.0])])
			_world.request_free_drive_stop()
			var network = _world._roads.network
			var least := INF
			var sharpest := 0.0
			for direction in [1, -1]:
				var before: Transform2D = network.lane_frame(0, direction, 0.0)
				var at := 0.25
				while at <= network.edges[0].length:
					var frame: Transform2D = network.lane_frame(0, direction, at)
					least = minf(least, (frame.origin - before.origin).dot(before.x))
					sharpest = maxf(sharpest, absf(before.x.angle_to(frame.x)) / 0.25)
					before = frame
					at += 0.25
			_check(network.folds[0].is_empty() and least > 0.0 and sharpest < deg_to_rad(3.5), "Both lanes move on through a sharp corner of %.0f degrees, side %.0f (least %.3f of 0.25, %.1f degrees a unit)" % [angle, turn, least, rad_to_deg(sharpest)])
			for kind in ["car", "bus"]:
				for direction in [1, -1]:
					var car := _junction_car(0, 560.0 if direction > 0 else 840.0, direction, kind)
					car.stopped = false
					_world._traffic.adopt_network()
					var steps_back := 0
					var most := 0.0
					for i in 900:
						var from := car.transform
						_world._traffic.step(1.0 / 60.0)
						if (car.position - from.origin).dot(from.x) < -0.0001: steps_back += 1
						most = maxf(most, absf(angle_difference(from.get_rotation(), car.rotation)))
						if (car.offset - 700.0) * direction > 120.0: break
					_check((car.offset - 700.0) * direction > 120.0 and steps_back == 0 and most < deg_to_rad(4.0), "A %s drives through it smoothly, direction %d (%d steps back, %.1f degrees a frame)" % [kind, direction, steps_back, rad_to_deg(most)])
					_world._cars.erase(car)
					car.queue_free()
	await _assist_world([PackedVector2Array([Vector2(0, 600), Vector2(700, 600), Vector2(0, 640)])])
	var there: Transform2D = _world._roads.network.lane_frame(0, 1, 690.0)
	_check(_world._roads.network.folds[0].size() == 1 and there.x.is_equal_approx(Vector2.RIGHT), "A road that turns back onto itself keeps its drawn heading up to the turn (%s)" % there.x)


## What the assistant remembers between steps never outlives its reason.
func _assist_memory() -> void:
	var straight := PackedVector2Array([Vector2(0, 400), Vector2(2000, 400)])
	var car := await _assist_world([straight])
	var drive = _world._free_drive
	var assist = drive.assist
	drive.gas_held = true
	_fd_steps(drive, 30)
	# The roads are rebuilt under the wheels, with everything still remembered.
	assist._held_signal = 0
	assist._corner = car.position
	assist._outward = 0.2
	assist._held = 0.7
	assist._waiting = true
	assist._clear = 5.0
	assist._line = 3.0
	assist._bend_ahead = 1.2
	assist._bay_shift = 2.5
	assist._look = 0.09
	_world._roads.replace([PackedVector2Array([Vector2(0, 100), Vector2(900, 100)]), straight])
	_world._roads.prepare_network()
	_fd_steps(drive, 1)
	_check(assist.engaged and assist._held_signal == -1 and not assist._corner.is_finite() and assist._outward == 0.0 and assist._held == 0.0 and not assist._waiting, "Rebuilt roads forget the light, the corner and the child's push")
	_check(assist._clear == INF and assist._line == INF and assist._bend_ahead == 0.0 and assist._bay_shift == 0.0 and assist._look == assist.LOOK_SECONDS and assist.speed_cap == INF and drive.cue_state == assist.Cue.LANE, "Rebuilt roads are measured afresh in the same step")
	# Backing up drops what was seen ahead.
	assist._clear = 1.0
	assist._line = 1.0
	assist._waiting = true
	drive.gas_held = false
	drive.drive_speed = -20.0
	_fd_steps(drive, 1)
	_check(assist._clear == INF and assist._line == INF and not assist._waiting and assist.steer_nudge == 0.0, "Reversing forgets the obstacle and the line ahead")
	drive.drive_speed = 0.0
	drive.gas_held = true
	_fd_steps(drive, 1)
	_check(assist.speed_cap == INF and drive.cue_state == assist.Cue.LANE and drive.drive_speed > 0.0, "Driving on after reversing is not held back")
	# Out over the start of the road backwards: let go once, not again and again.
	_place_driven(drive, Vector2(12, 413), 0.0)
	assist.reset()
	drive.gas_held = false
	_fd_steps(drive, 1)
	var taken := 0
	var was: bool = assist.engaged
	_check(was, "Fixture: the start of the road is followed")
	for i in 60:
		drive.drive_speed = -30.0
		drive.step(1.0 / 60.0)
		if assist.engaged and not was: taken += 1
		was = assist.engaged
	_check(car.position.x < -10.0 and taken == 0 and not was, "Backing off the end of a road lets go of it once (%d)" % taken)
	# Rolling out above the limit: the stronger deceleration, not the sum.
	for case in [[20.0, 79.0], [79.9, 80.0 - drive.COAST_DECEL / 60.0], [INF, 80.0 - drive.COAST_DECEL / 60.0]]:
		drive.drive_speed = 80.0
		assist.speed_cap = case[0]
		assist.cap_decel = 60.0
		drive._step_speed(1.0 / 60.0)
		_check(is_equal_approx(drive.drive_speed, case[1]), "Coasting above a limit of %s slows to %.3f (%.3f)" % [case[0], case[1], drive.drive_speed])
	# A junction beyond a corner of two roads keeps its picked way; a road without one has none.
	car = await _assist_world([PackedVector2Array([Vector2(0, 400), Vector2(520, 400)]), PackedVector2Array([Vector2(520, 400), Vector2(520, 1400)]), PackedVector2Array([Vector2(200, 500), Vector2(900, 500)])])
	drive = _world._free_drive
	assist = drive.assist
	_place_driven(drive, Vector2(490, 413), 0.0)
	assist.reset()
	_fd_steps(drive, 1)
	var picked: int = assist._picked
	var first: int = assist.hint_edge
	_check(assist._edges.size() == 3 and picked != -1, "The way at a junction behind a corner is remembered (%s)" % assist._edges)
	drive.gas_held = true
	var kept := true
	for i in 120:
		drive.step(1.0 / 60.0)
		kept = kept and assist._picked == picked
		if assist.hint_edge != first: break
	_check(assist.engaged and assist.hint_edge != first and kept, "Also over the corner (%d of %d)" % [assist._picked, picked])
	drive.gas_held = false
	_place_driven(drive, Vector2(520 - 13, 900), PI * 0.5)
	_fd_steps(drive, 1)
	assist._picked = 3
	_fd_steps(drive, 1)
	_check(assist.engaged and assist._picked == -1, "Without a junction ahead no way is remembered")
	# A light left behind no longer counts as the one waited for.
	await _fresh()
	_world._traffic.set_process(false)
	var node := _tl_crossroads()
	_tl_signalize(node)
	_assist_vehicle("car", 60.0)
	drive = _world._free_drive
	assist = drive.assist
	_place_driven(drive, Vector2(800, 373), 0.0)
	assist.reset()
	_fd_steps(drive, 3)
	assist._held_signal = node
	_fd_steps(drive, 3)
	_check(assist.engaged and assist._held_signal == -1, "A light behind the vehicle is not waited for any more")
	# A straight road: the shift to the kerb is really driven.
	car = await _assist_world([straight], "bus", 300.0)
	drive = _world._free_drive
	_placed_stop(Vector2(800, 450))
	drive.invalidate_obstacles()
	drive.gas_held = true
	var before := 0.0
	var closest := 0.0
	for i in 600:
		drive.step(1.0 / 60.0)
		if car.position.x < 680.0: before = maxf(before, absf(car.position.y - 413.0))
		elif car.position.x < 800.0: closest = maxf(closest, car.position.y - 413.0)
		else: break
	_check(before < 0.01 and closest > 1.5 and closest < 4.0, "A bus in its lane pulls over to the stop (%.2f, before it %.2f)" % [closest, before])


func _assist_authority() -> void:
	# Off: the assistant is never asked and nothing changes.
	var bend := PackedVector2Array([Vector2(0, 400), Vector2(500, 400)])
	bend.append_array(_assist_arc(Vector2(500, 700), 300.0, -PI * 0.5, 0.0))
	var results: Array = []
	for used in [false, true]:
		await _assist_world([bend])
		var drive = _world._free_drive
		if used:
			_fd_steps(drive, 1)
			drive.assist.speed_cap = 0.0
			drive.assist.steer_nudge = 0.4
		_world.request_free_drive_assist(false)
		_check(drive.assist.speed_cap == INF and drive.assist.steer_nudge == 0.0 and not drive.assist.engaged and drive.cue_state == drive.Assist.Cue.IDLE, "Switching off forgets everything live")
		drive.assist.speed_cap = 0.0
		drive.assist.steer_nudge = 0.4
		drive.gas_held = true
		for i in 240:
			drive.steer_input = 0.3 if i > 120 else 0.0
			drive.step(1.0 / 60.0)
		_check(drive.assist.hint_edge == -1 and drive.assist.speed_cap == 0.0, "Switched off, the assistant is not even asked")
		results.append([_world._cars[0].position, _world._cars[0].rotation, drive.drive_speed])
	_check(results[0] == results[1] and results[0][2] > 80.0 and results[0][0].x > 400.0, "Driving with the assistant off is the manual driving (%s)" % [results[0]])

	var car := await _assist_world([PackedVector2Array([Vector2(0, 400), Vector2(2600, 400)])])
	var drive = _world._free_drive
	_fd_steps(drive, 120)
	_check(drive.drive_speed == 0.0 and is_equal_approx(car.position.x, 100.0), "Without Gas the assistant never sets off")
	drive.drive_speed = 80.0
	var faster := false
	for i in 400:
		var was: float = drive.drive_speed
		drive.step(1.0 / 60.0)
		faster = faster or drive.drive_speed > was
	_check(not faster and drive.drive_speed == 0.0, "Rolling out only ever gets slower")
	# Brake and reverse belong to the child alone.
	drive.drive_speed = 100.0
	drive.brake_held = true
	drive.step(1.0 / 60.0)
	_check(is_equal_approx(drive.drive_speed, 100.0 - drive.BRAKE_DECEL / 60.0), "Braking is as strong as without the assistant")
	_fd_steps(drive, 60)
	drive.brake_held = false
	_fd_steps(drive, 2)
	drive.brake_held = true
	drive.reverse_held = true
	car.rotation = 0.3
	_fd_steps(drive, 60)
	_check(is_equal_approx(drive.drive_speed, -drive.MAX_REVERSE_SPEED) and drive.assist.steer_nudge == 0.0 and drive.assist.speed_cap == INF and is_equal_approx(car.rotation, 0.3), "Reversing is neither steered nor slowed")
	drive.clear_inputs()

	# The override curve.
	var share := func(own: float, nudge: float) -> float: return drive.Assist.nudge_share(own, nudge)
	_check(share.call(0.0, 0.4) == 1.0 and share.call(-0.1, 0.4) < 0.95 and share.call(-0.2, 0.4) < 0.5 and share.call(-0.32, 0.4) == 0.0 and share.call(-1.0, 0.4) == 0.0, "Steering against the nudge fades it out from the first touch, completely from a third")
	var rising := true
	for nudge in [0.1, 0.48, drive.Assist.MAX_ASSIST_STEER]:
		for side in [1.0, -1.0]:
			var before := 0.0
			for i in 101:
				var own: float = drive.curved_steer(i / 100.0) * side
				var total: float = (own + side * nudge * share.call(own, side * nudge)) * side
				rising = rising and total >= nudge - 0.0001 and total <= 1.0001 and total >= before - 0.0001 and (i < 10 or total > before)
				before = total
	_check(rising, "Steering with the nudge always turns more, never less than the nudge alone")

	# Deliberately off the road: no resistance and no pull back.
	for side in [1.0, -1.0]:
		for input in [0.6, 1.0]:
			_place_driven(drive, Vector2(300, 413), 0.0)
			drive.assist.reset()
			drive.gas_held = true
			_fd_steps(drive, 60)
			var resisted := 0.0
			drive.steer_input = side * input
			for i in 45:
				drive.step(1.0 / 60.0)
				if absf(drive.curved_steer(drive.steer_input)) >= 0.55: resisted = maxf(resisted, absf(drive.assist.steer_nudge))
			drive.steer_input = 0.0
			var heading: float = car.rotation
			var pulled := 0.0
			for i in 90:
				drive.step(1.0 / 60.0)
				pulled = maxf(pulled, absf(angle_difference(heading, car.rotation)))
			_check(_assist_off_road(car.position) > 60.0 and pulled < 0.02 and resisted < 0.001 and not drive.assist.engaged, "Steering %.1f leaves for the meadow for good (%.0f off, pulled %.3f, resisted %.3f)" % [side * input, _assist_off_road(car.position), pulled, resisted])
			_check(drive.assist.steer_nudge == 0.0 and drive.cue_state == drive.Assist.Cue.IDLE, "On the meadow the assistant has nothing to steer")
	# A short firm steer released at a shallow angle must not snap back either.
	_place_driven(drive, Vector2(300, 413), 0.0)
	drive.assist.reset()
	_fd_steps(drive, 60)
	drive.steer_input = 1.0
	_fd_steps(drive, 20)
	drive.steer_input = 0.0
	var released: float = car.rotation
	_fd_steps(drive, 60)
	_check(released > 0.2 and is_equal_approx(car.rotation, released), "A short firm turn off the road is respected after the wheel is released (%.2f)" % released)
	# Coming back at an ordinary angle takes the road up again.
	_place_driven(drive, Vector2(300, 520), -0.5)
	_fd_steps(drive, 400)
	_check(drive.assist.engaged and absf(car.position.y - 413.0) < 4.0, "Driving back onto the road is followed again (%.1f)" % car.position.y)
	# Hysteresis: between the two bands nothing changes.
	for held in [true, false]:
		_place_driven(drive, Vector2(300, 413 if held else 440), 0.0)
		drive.assist.reset()
		drive.gas_held = false
		_fd_steps(drive, 12)
		car.position.y = 438.0
		_fd_steps(drive, 12)
		_check(drive.assist.engaged == held, "Between the bands the road %s" % ("is kept" if held else "is not taken up"))
	car.position.y = 450.0
	_fd_steps(drive, 1)
	_check(not drive.assist.engaged, "Beyond the wider band the road is let go")
	# Toggling mid-drive.
	_place_driven(drive, Vector2(300, 405), 0.0)
	drive.gas_held = true
	drive.gas_throttle = 0.7
	_fd_steps(drive, 60)
	var kept: float = drive.drive_speed
	_world.request_free_drive_assist(false)
	_world.request_free_drive_assist(true)
	_check(drive.active and drive.gas_held and drive.gas_throttle == 0.7 and drive.drive_speed == kept, "The toggle keeps the drive, the pedal and the speed")
	drive.step(1.0 / 60.0)
	_check(absf(drive.assist.steer_nudge) <= drive.Assist.STEER_SLEW / 60.0 + 0.0001 and absf(drive.drive_speed - kept) < 2.0, "Switching on starts gently")
	_world.request_free_drive_stop()
	_check(drive.assist_enabled and not drive.assist.engaged and drive.cue_state == drive.Assist.Cue.IDLE, "Ending the drive keeps only the preference")
	# Editing the roads under the wheels.
	_world.request_free_drive_start(car.get_instance_id())
	_place_driven(drive, Vector2(500, 413), 0.0)
	drive.gas_held = true
	_fd_steps(drive, 5)
	_world._roads.replace([PackedVector2Array([Vector2(0, 100), Vector2(900, 100)]), PackedVector2Array([Vector2(0, 400), Vector2(2600, 400)])])
	_world._roads.prepare_network()
	_fd_steps(drive, 1)
	_check(drive.assist.engaged and _world._roads.network.edges[drive.assist.hint_edge].road == 1, "A renumbered road is found again at once")
	_world._roads.replace([])
	_world._roads.prepare_network()
	_fd_steps(drive, 5)
	_check(not drive.assist.engaged, "A removed road is let go")
	# A dead end leads out onto the meadow.
	_world._roads.replace([PackedVector2Array([Vector2(0, 400), Vector2(900, 400)])])
	_world._roads.prepare_network()
	_place_driven(drive, Vector2(700, 413), 0.0)
	_fd_steps(drive, 240)
	_check(car.position.x > 1000 and absf(car.rotation) < 0.01 and not drive.assist.engaged, "Past a dead end the vehicle rolls straight on (%v)" % car.position)


func _assist_junction() -> void:
	# A crossroads: straight on hands-light, a slight lean picks a side.
	var cross := [PackedVector2Array([Vector2(0, 600), Vector2(1200, 600)]), PackedVector2Array([Vector2(600, 0), Vector2(600, 1200)])]
	await _assist_world(cross)
	var drive = _world._free_drive
	var car: Node2D = _world._cars[0]
	for lean in [0.0, 0.3, -0.3]:
		_place_driven(drive, Vector2(300, 613), 0.0)
		drive.assist.reset()
		drive.gas_held = true
		drive.gas_throttle = 0.6
		var nearest := 0.0
		for i in 700:
			# The child leans before the junction and lets go behind it.
			drive.steer_input = lean if car.position.x > 510 and absf(car.rotation) < 1.2 else 0.0
			drive.step(1.0 / 60.0)
			nearest = maxf(nearest, _assist_off_road(car.position))
			if car.position.distance_to(Vector2(600, 600)) > 330 and i > 100: break
		var expected := Vector2.RIGHT if lean == 0.0 else Vector2.DOWN * signf(lean)
		_check(Vector2.from_angle(car.rotation).dot(expected) > 0.97 and (car.position - Vector2(600, 600)).dot(expected) > 250.0 and drive.assist.engaged, "Leaning %.1f before a crossroads goes %s (%v, %.2f)" % [lean, expected, car.position, car.rotation])
		_check(nearest < 40.0, "The way through the junction stays near the roads (%.0f)" % nearest)
	# However firmly the wheel is held towards a side road, it picks that road and stays on it.
	for kind in ["car", "bus"]:
		for lean in [1.0, -1.0]:
			car = await _assist_world(cross, kind)
			drive = _world._free_drive
			_place_driven(drive, Vector2(300, 613), 0.0)
			drive.gas_held = true
			var off := 0
			var lost := 0
			for i in 700:
				drive.steer_input = lean if car.position.x > 500 and absf(car.rotation) < 1.3 else 0.0
				drive.step(1.0 / 60.0)
				off += int(not drive.on_road())
				lost += int(not drive.assist.engaged)
				if car.position.distance_to(Vector2(600, 600)) > 330 and i > 100: break
			_check((car.position - Vector2(600, 600)).dot(Vector2.DOWN * lean) > 250.0 and off == 0 and lost == 0, "A firmly held wheel turns a %s into the side road, %.0f (%v, %d steps off the road, %d lost)" % [kind, lean, car.position, off, lost])
	# A road drawn in two pieces, meeting end to end in a slight bend.
	car = await _assist_world([PackedVector2Array([Vector2(0, 400), Vector2(600, 400)]), PackedVector2Array([Vector2(600, 400), Vector2(1400, 480)])])
	drive = _world._free_drive
	drive.gas_held = true
	var worst := 0.0
	for i in 720:
		drive.step(1.0 / 60.0)
		worst = maxf(worst, absf(_assist_off_road(car.position) - 13.0))
		if car.position.x > 1250: break
	_check(car.position.x > 1250 and worst < 6.0, "The seam of two roads is driven over smoothly (%.1f)" % worst)
	# The end of a side road: right, which crosses nobody.
	car = await _assist_world([PackedVector2Array([Vector2(600, 0), Vector2(600, 600)]), PackedVector2Array([Vector2(0, 600), Vector2(1200, 600)])])
	drive = _world._free_drive
	drive.gas_held = true
	for i in 900:
		drive.step(1.0 / 60.0)
		if car.position.x < 380: break
	_check(car.position.x < 380 and absf(_assist_off_road(car.position)) < 26.0, "A T junction ends in one of its roads (%v)" % car.position)


## In the middle of a turn the assistant steers, the child turns the wheel the other way: from
## that very step the wheel is the child's, and neither help nor blinker holds on to the turn.
func _assist_reversal() -> void:
	var cross := [PackedVector2Array([Vector2(0, 600), Vector2(1200, 600)]), PackedVector2Array([Vector2(600, 0), Vector2(600, 1200)])]
	for kind in ["car", "bus"]:
		for lean in [1.0, -1.0]:
			for back in [1.0, 0.5]:
				var car := await _assist_world(cross, kind)
				var drive = _world._free_drive
				_place_driven(drive, Vector2(300, 613), 0.0)
				drive.gas_held = true
				for i in 700:
					drive.steer_input = lean if car.position.x > 500 else 0.0
					drive.step(1.0 / 60.0)
					if car.rotation * lean > 0.5: break
				_check(car.rotation * lean > 0.5 and drive.assist._choice > 0.0 and drive.assist.turn_side == int(lean) and car.signal_side == int(lean), "Fixture: the assistant is turning a %s, %.0f" % [kind, lean])
				var most: float = car.rotation * lean
				var against := 0.0
				drive.steer_input = -lean * back
				var led := false
				var lit := 0
				for i in 30:
					drive.step(1.0 / 60.0)
					# From the next step on it may help the child into the road on the other side.
					if i == 0:
						led = drive.assist.leads(drive.curved_steer(drive.steer_input))
						lit = car.signal_side
					against = maxf(against, drive.assist.steer_nudge * lean)
					most = maxf(most, car.rotation * lean)
				_check(against <= 0.0001 and not led, "Steering back at %.1f the wheel is the child's at once (%s, %.0f: %.3f against it, still led %s)" % [back, kind, lean, against, led])
				_check(lit != int(lean), "The blinker of the turn goes out in the first step of steering back at %.1f (%s, %.0f: %d)" % [back, kind, lean, lit])
				_check(most < 0.56 and car.rotation * lean < most - 0.1 and car.signal_side != int(lean), "The %s turns back right away and stops signalling the turn (%.0f: %.2f, at most %.2f, blinker %d)" % [kind, lean, car.rotation * lean, most, car.signal_side])
	# Without the assistant as well, though the wheels still point into the turn.
	var car := await _assist_world(cross)
	var drive = _world._free_drive
	_world.request_free_drive_assist(false)
	for lean in [1.0, -1.0]:
		_place_driven(drive, Vector2(420, 613), 0.0)
		drive.signals.reset()
		car.steer_visual = 0.0
		drive.drive_speed = 60.0
		drive.gas_held = true
		for i in 300:
			drive.steer_input = lean if car.position.x > 530 else 0.0
			drive.step(1.0 / 60.0)
			if car.rotation * lean > 0.5: break
		var before: int = car.signal_side
		var again := 0
		drive.steer_input = -lean
		for i in 10:
			drive.step(1.0 / 60.0)
			if i == 0: _check(before == int(lean) and car.signal_side != int(lean) and car.steer_visual * lean > drive.signals.STEER_ON, "Steering back by hand puts the blinker out in the first step (%.0f: %d, then %d, wheels %.2f)" % [lean, before, car.signal_side, car.steer_visual])
			again += int(car.signal_side == int(lean))
		_check(again == 0, "The wheels turning after the hand do not light it again (%.0f: %d steps)" % [lean, again])
	drive.clear_inputs()
	_world.request_free_drive_assist(true)
	# Letting go is no change of mind: the turn is finished.
	car = await _assist_world(cross)
	drive = _world._free_drive
	_place_driven(drive, Vector2(300, 613), 0.0)
	drive.gas_held = true
	var let_go := false
	for i in 700:
		let_go = let_go or car.rotation > 0.5
		drive.steer_input = 1.0 if car.position.x > 500 and not let_go else 0.0
		drive.step(1.0 / 60.0)
		if car.position.y > 850: break
	_check(let_go and car.position.y > 850 and absf(car.position.x - 587.0) < 6.0 and drive.assist.engaged, "A hand that lets go in the turn leaves it to the assistant (%v)" % car.position)


func _assist_obstacles() -> void:
	var car := await _assist_world([PackedVector2Array([Vector2(0, 100), Vector2(1200, 100)])])
	var drive = _world._free_drive
	# A wall on the open meadow.
	_place_driven(drive, Vector2(300, 600), 0.0)
	drive.obstacles._box(Transform2D.IDENTITY, Rect2(700, 400, 40, 400), Vector2(0, 1))
	drive.gas_held = true
	var hardest := 0.0
	for i in 400:
		var was: float = drive.drive_speed
		drive.step(1.0 / 60.0)
		hardest = maxf(hardest, was - drive.drive_speed)
	var gap: float = 700.0 - car.position.x - Obstacles.BODY_HALF_SPINE - Obstacles.BODY_RADIUS
	_check(drive.drive_speed < 1.0 and gap > 6.0 and gap < 20.0 and hardest <= drive.Assist.HARD_DECEL / 60.0 + 0.01, "The car eases to a soft stop before a wall (%.1f away, %.2f a step)" % [gap, hardest])
	_check(drive.cue_state == drive.Assist.Cue.YIELD and not drive.assist.engaged, "Easing off shows on the meadow as well")
	drive.steer_input = 1.0
	_fd_steps(drive, 240)
	_check(car.position.distance_to(Vector2(700 - gap, 600)) > 60.0, "Steering away from the wall drives on (%v)" % car.position)
	drive.steer_input = 0.0
	# A gap beside the wall is no reason to slow down.
	_place_driven(drive, Vector2(300, 850), 0.0)
	_fd_steps(drive, 200)
	_check(drive.drive_speed > 85.0 and car.position.x > 500, "A free way past the wall is not slowed")
	# Backing out of a tight corner.
	_place_driven(drive, Vector2(683, 600), 0.0)
	drive.gas_held = false
	_fd_steps(drive, 2)
	drive.brake_held = true
	drive.reverse_held = true
	_fd_steps(drive, 120)
	_check(car.position.x < 650, "The child backs away from the wall (%.0f)" % car.position.x)
	drive.clear_inputs()

	# A closed railway gate, approached at full speed.
	for kind in ["car", "bus"]:
		var fixture: Dictionary = await _connected_rail_world()
		_world.request_free_drive_stop()
		_world._roads.replace([PackedVector2Array([Vector2(600, -500), Vector2(600, 700)])])
		_world._roads.prepare_network()
		_world._traffic.adopt_network()
		var gate: Node2D = _world._roads.rail_crossings[0].feature
		car = _assist_vehicle(kind, 60.0)
		drive = _world._free_drive
		gate.approaching = true
		drive.gas_held = true
		hardest = 0.0
		var top := 0.0
		for i in 500:
			var was: float = drive.drive_speed
			drive.step(1.0 / 60.0)
			top = maxf(top, was)
			hardest = maxf(hardest, was - drive.drive_speed)
		_check(top > 105.0 and drive.drive_speed < 1.0 and car.position.y < 100.0 and car.position.y > 20.0 and hardest <= drive.Assist.HARD_DECEL / 60.0 + 0.01, "A %s eases to a stop before a closed gate (%.0f, %.2f a step)" % [kind, car.position.y, hardest])
		_check(drive.crossings.escaping == null and drive.cue_state == drive.Assist.Cue.YIELD, "It waits clear of the gate")
		gate.approaching = false
		_fd_steps(drive, 200)
		_check(car.position.y > 230, "The opened gate lets it go on by itself (%.0f)" % car.position.y)


func _assist_signals() -> void:
	for kind in ["car", "bus"]:
		await _fresh()
		_world._traffic.set_process(false)
		var node := _tl_crossroads()
		_tl_signalize(node)
		var west: int = _world._roads.signal_nodes[node].arm_group[_tl_arm_of_edge(node, _junction_arms(Vector2(640, 360))["west_0"])]
		_tl_force_green(node, 1 - west)
		var car := _assist_vehicle(kind, 60.0)
		var drive = _world._free_drive
		drive.gas_held = true
		var hardest := 0.0
		for i in 500:
			var was: float = drive.drive_speed
			drive.step(1.0 / 60.0)
			hardest = maxf(hardest, was - drive.drive_speed)
		var line: float = 640.0 - _world._traffic.stop_line_trim(_junction_arms(Vector2(640, 360))["west_0"], node)
		_check(drive.drive_speed < 1.0 and car.position.x <= line + 0.5 and car.position.x > line - 8.0 and hardest <= drive.Assist.HARD_DECEL / 60.0 + 0.01, "A %s stops softly at the line on red (%.1f of %.1f)" % [kind, car.position.x, line])
		_check(car.position.x + car.body_half_length() <= 640.0 - 26.0, "The nose of a %s stays off the crossing road (%.1f)" % [kind, car.position.x + car.body_half_length()])
		_check(drive.cue_state == drive.Assist.Cue.YIELD, "Waiting at a red light shows on the button")
		var st: Dictionary = _world._traffic._signal_states[node]
		st.state = TrafficLights.STATE_RED_YELLOW
		st.next_phase = west
		_fd_steps(drive, 20)
		_check(car.position.x <= line + 0.5, "Red with yellow still waits")
		_tl_force_green(node, west)
		_fd_steps(drive, 240)
		_check(car.position.x > 760 and drive.cue_state == drive.Assist.Cue.LANE, "Green lets it drive on (%.0f)" % car.position.x)
		# Red with the wheel turned firmly away: the meadow is free.
		_tl_force_green(node, 1 - west)
		_place_driven(drive, Vector2(line - 2.0, 373), 0.0)
		drive.assist.reset()
		_fd_steps(drive, 60)
		var stood: float = car.position.x
		drive.steer_input = 1.0
		_fd_steps(drive, 150)
		_check(stood < line + 0.5 and car.position.distance_to(Vector2(stood, 373)) > 25.0, "Turning away from a red light drives off")
		# Yellow: far away it waits, close by it goes.
		st.state = TrafficLights.STATE_YELLOW
		st.phase = west
		for case in [[60.0, true], [25.0, false]]:
			_place_driven(drive, Vector2(line - case[0], 373), 0.0)
			drive.assist.reset()
			drive.drive_speed = 40.0
			drive.steer_input = 0.0
			_fd_steps(drive, 150)
			_check((car.position.x <= line + 0.5) == case[1], "Yellow %.0f before the line %s" % [case[0], "stops" if case[1] else "goes"])

	# A walker on a zebra away from any light.
	await _tl_ped_scene(false)
	_tl_ped_west_zebra()
	var walker := _tl_ped_walking_figure(Vector2(540, 360), Vector2(540, 470))
	_check(_world._walkways.occupied_road_crossings().size() == 1, "Fixture: somebody walks over the zebra")
	var car := _assist_vehicle("car", 60.0)
	var drive = _world._free_drive
	drive.gas_held = true
	_fd_steps(drive, 400)
	_check(drive.drive_speed < 1.0 and car.position.x + car.body_half_length() < 540 and car.position.x > 440 and drive.cue_state == drive.Assist.Cue.YIELD, "The car waits before a walker on the zebra (%.0f)" % car.position.x)
	walker.place(_world._cargo_layer, Vector2(540, 560), false)
	_fd_steps(drive, 200)
	_check(car.position.x > 600, "The free zebra lets it go on (%.0f)" % car.position.x)


func _assist_traffic() -> void:
	var car := await _assist_world([PackedVector2Array([Vector2(0, 400), Vector2(3000, 400)])])
	var drive = _world._free_drive
	var leader := _junction_car(0, 700.0, 1)
	var oncoming := _junction_car(0, 400.0, -1)
	_world._traffic.adopt_network()
	leader.stopped = true
	oncoming.stopped = true
	var state := [leader.position, leader.speed, leader.waiting, leader.wait_seconds, leader.held]
	drive.gas_held = true
	var top := 0.0
	for i in 500:
		drive.step(1.0 / 60.0)
		top = maxf(top, drive.drive_speed)
	var gap: float = leader.position.x - car.position.x - leader.body_half_length() - car.body_half_length()
	_check(top > 105.0 and drive.drive_speed < 1.0 and gap > 8.0 and gap < 24.0 and drive.cue_state == drive.Assist.Cue.YIELD, "The car queues behind a standing one and ignores the oncoming lane (gap %.1f)" % gap)
	_check(state == [leader.position, leader.speed, leader.waiting, leader.wait_seconds, leader.held] and drive.car.road == -1, "The other vehicle is only looked at")
	leader.stopped = false
	var closest := INF
	for i in 600:
		_world._traffic.step(1.0 / 60.0)
		drive.step(1.0 / 60.0)
		closest = minf(closest, leader.position.distance_to(car.position))
	_check(closest > 32.0 and absf(drive.drive_speed - leader.speed) < 6.0 and leader.speed > 60.0, "Then it follows at the leader's pace (%.0f and %.0f, %.0f apart)" % [drive.drive_speed, leader.speed, closest])
	leader.free_drive = true
	_fd_steps(drive, 60)
	_check(drive.drive_speed > 100.0, "A detached vehicle is no leader")
	leader.free_drive = false
	# Pulling out round a standing vehicle.
	leader.stopped = true
	leader.speed = 0.0
	_place_driven(drive, leader.position - Vector2(50, 0), 0.0)
	drive.assist.reset()
	_fd_steps(drive, 60)
	var waited: bool = drive.drive_speed < 1.0
	drive.steer_input = -1.0
	_fd_steps(drive, 50)
	_check(waited and car.position.distance_to(leader.position - Vector2(50, 0)) > 15.0, "The child can still pull out round it")


func _assist_bays() -> void:
	var road := [PackedVector2Array([Vector2(0, 400), Vector2(2000, 400)])]
	for kind in ["bus", Main.RoadKind.TRUCK]:
		var car := await _assist_world(road, kind, 100.0)
		var drive = _world._free_drive
		var place: Node2D = _placed_stop(Vector2(800, 450)) if kind == "bus" else _stocked_ramp(Vector2(800, 450))
		drive.invalidate_obstacles()
		drive.gas_held = true
		var fastest_far := 0.0
		var at_bay := 0.0
		var kept := true
		for i in 900:
			drive.step(1.0 / 60.0)
			if car.position.x < 680: fastest_far = maxf(fastest_far, drive.drive_speed)
			if car.position.x < 800: at_bay = drive.drive_speed
			kept = kept and absf(car.position.y - 413.0) < 6.0
			if car.position.x > 1000: break
		_check(fastest_far > 80.0 and absf(at_bay - 42.0) < 3.0 and kept, "A %s eases towards its bay (%.0f, then %.0f)" % [kind, fastest_far, at_bay])
		_check(car.position.x > 1000 and drive.drive_speed > 80.0, "Past the bay it is free again (%.0f)" % drive.drive_speed)
		_check(drive.assist.last_departed == null, "Well away the bay counts as new again")
		# Stop there, serve, and leave without being held.
		_place_driven(drive, Vector2(790, 413), 0.0)
		drive.assist.reset()
		drive.gas_held = false
		_fd_steps(drive, 40)
		if kind == "bus": _check(_world.request_bus_doors() and _world.request_bus_doors() and not drive.doors_open, "The bus served its stop")
		else: _check(car.waiting_stop == place, "The truck stands at the ramp")
		drive.gas_held = true
		_fd_steps(drive, 1)
		_check(drive.assist.last_departed == place, "Leaving the bay is remembered (%s)" % kind)
		_fd_steps(drive, 55)
		_check(drive.drive_speed > 55.0 and car.position.x < 860.0, "The %s leaves briskly (%.0f at %.0f)" % [kind, drive.drive_speed, car.position.x])
		# From the other side only a truck is served.
		_place_driven(drive, Vector2(1000, 387), PI)
		drive.assist.reset()
		at_bay = 0.0
		for i in 400:
			drive.step(1.0 / 60.0)
			if car.position.x > 805: at_bay = drive.drive_speed
		_check((absf(at_bay - 42.0) < 3.0) == (kind != "bus"), "From the opposite direction a %s passes at %.0f" % [kind, at_bay])
		# Steering away lets go at once.
		_place_driven(drive, Vector2(700, 413), 0.0)
		drive.assist.reset()
		drive.drive_speed = 42.0
		drive.steer_input = -0.8
		_fd_steps(drive, 30)
		_check(drive.drive_speed > 60.0, "Steering away from the bay is not slowed (%s)" % kind)
	# A car has no business at a stop.
	var car := await _assist_world(road, "car", 500.0)
	_placed_stop(Vector2(800, 450))
	_world._free_drive.gas_held = true
	_fd_steps(_world._free_drive, 200)
	_check(car.position.x > 760 and _world._free_drive.drive_speed > 105.0, "A car passes a bus stop at full speed")
	# The terminal: slow through the loop, free once past the stand.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(0, 400), Vector2(900, 400)])])
	_world._roads.prepare_network()
	var terminal := Main.BusTerminal.new()
	terminal.world = _world
	_world.add_child(terminal)
	_check(terminal.place_near(Vector2(900, 400)), "Fixture places a terminal")
	_world._features.append(terminal)
	var bus := _assist_vehicle("bus", 300.0)
	var drive = _world._free_drive
	drive.gas_held = true
	for i in 600:
		drive.step(1.0 / 60.0)
		if bus.position.x > 880: break
	_check(drive.drive_speed < 48.0, "A bus eases towards the end of the road with its terminal (%.0f)" % drive.drive_speed)
	var bay: Transform2D = drive.bay_pose(terminal)
	_place_driven(drive, bay.origin - bay.x * 50.0, bay.get_rotation())
	_fd_steps(drive, 60)
	_check(drive.drive_speed < 48.0, "And within the loop (%.0f)" % drive.drive_speed)
	_fd_steps(drive, 45)
	_check(drive.assist.last_departed == terminal and drive.assist._terminal == null, "Past the stand it lets go")


func _assist_levels() -> void:
	# Over the bridge and down again, the ramps are no obstacle.
	for kind in ["car", "bus"]:
		await _stream_bridge_world()
		var car := _assist_vehicle(kind, 60.0)
		var drive = _world._free_drive
		drive.gas_held = true
		var peak := 0.0
		var slowest := INF
		for i in 700:
			drive.step(1.0 / 60.0)
			if drive.support != null: peak = maxf(peak, drive.support.height)
			if car.position.x > 250: slowest = minf(slowest, drive.drive_speed)
			if car.position.x > 760: break
		_check(peak > 0.4 and car.position.x > 760 and slowest > 100.0 and absf(car.position.y - 413.0) < 3.0, "A %s crosses the bridge at full speed (%.2f high, %.0f)" % [kind, peak, slowest])
	# Dry ground under a deck: the road above is not this vehicle's road.
	await _fresh()
	_world._traffic.set_process(false)
	_world._streams.replace([PackedVector2Array([Vector2(300, 360), Vector2(700, 360)])])
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	var car := _assist_vehicle("car", 60.0)
	var drive = _world._free_drive
	var leader := _junction_car(0, 420.0, 1)
	_world._traffic.adopt_network()
	leader.stopped = true
	_place_driven(drive, Vector2(440, 413), 0.0)
	drive.assist.reset()
	_fd_steps(drive, 2)
	_check(drive.support == null and not drive.assist.engaged, "Under the bridge the road above is not followed")
	drive.assist._left_road = true
	drive.assist._seek = 0.0
	_fd_steps(drive, 1)
	_check(not drive.assist._left_road, "A road overhead does not count as the road just left")
	_check(drive.assist._leader_cap(drive, 0.0, 0.0) == INF, "Nor does a car on the deck stop one below")
	var deck = drive.obstacles.bridges.support_at(car.position)
	drive.support = deck
	drive._carry(car, deck)
	drive.assist.reset()
	_fd_steps(drive, 2)
	_check(drive.support != null and drive.assist.engaged and drive.assist._leader_cap(drive, 0.0, 0.0) < 110.0, "On the deck both count")


## Moving or removing the stop or warehouse under a waiting vehicle.
func _service_bay_edits() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)])])
	_world._roads.prepare_network()
	var stop := _placed_stop(Vector2(500, 450))
	var ramp := _stocked_ramp(Vector2(900, 450))
	var bus := _junction_car(0, 200.0, 1, "bus")
	var truck := _junction_car(0, 300.0, 1, Main.RoadKind.TRUCK)
	_world._traffic.adopt_network()
	for spot in stop.SEATS: _standing_person(stop, spot)
	var drive = _world._free_drive
	var state = _world.world_state
	for paused in [false, true]:
		for vehicle in [bus, truck]:
			var place: Node2D = stop if vehicle == bus else ramp
			var label := "%s, paused %s" % [vehicle.kind, paused]
			var update := func() -> void:
				if paused: _world._process(1.0 / 60.0)
				else: drive.step(1.0 / 60.0)
			_world.request_free_drive_start(vehicle.get_instance_id())
			_place_driven(drive, place.to_global(Vector2(0, -place.SIDE)), 0.0)
			_fd_steps(drive, 2)
			if vehicle == bus: _check(_world.request_bus_doors(), "The bus opens (%s)" % label)
			_check(vehicle.can_board() and vehicle.waiting_stop == place, "Fixture: standing in the bay (%s)" % label)
			_world.simulation_paused = paused
			var revision: int = state.service_bay_revision
			for i in 5: update.call()
			_check(state.service_bay_revision == revision, "An unchanged bay is not published again (%s)" % label)
			# A small move keeps the vehicle inside: the glow follows.
			place.position.x += 20.0
			place.dock_offset += 20.0
			update.call()
			var glow = state.read_service_bay()
			_check(state.service_bay_revision == revision + 1 and glow != null and glow.transform.origin.is_equal_approx(place.to_global(Vector2(0, -place.SIDE))) and is_equal_approx(glow.road_offset, place.dock_offset),
				"The glow follows a moved bay (%s)" % label)
			_check(vehicle.waiting_stop == place, "A small move keeps the vehicle there (%s)" % label)
			_world._features.erase(place)
			update.call()
			_check(state.read_service_bay() == null and drive.active_bay_feature == null and not drive.active_bay_ready, "A removed bay stops glowing (%s)" % label)
			_check(vehicle.waiting_stop == null and not vehicle.can_board() and not _world._helpers.vehicle_visit_active(vehicle) and (vehicle != bus or drive.service_road == -1), "Nothing is served at a removed bay (%s)" % label)
			_world.simulation_paused = false
			_world._features.append(place)
			place.position.x -= 20.0
			place.dock_offset -= 20.0
			_world.request_free_drive_stop()


func _stocked_ramp(at: Vector2) -> Node2D:
	var ramp := Main.Warehouse.new()
	ramp.world = _world
	_world.add_child(ramp)
	_check(ramp.place_near(at), "Fixture places a warehouse at %s" % at)
	_world._features.append(ramp)
	for i in 2:
		var crate := Main.Cargo.new()
		ramp.add_child(crate)
		crate.place(ramp, ramp.SLOTS[i], false)
		_world._cargo.append(crate)
	return ramp


## What keeps a truck's exchange from starting, and a crate from getting lost.
func _manual_truck_guards() -> void:
	# A ramp right behind a level crossing: standing across the rails serves nothing.
	var fixture: Dictionary = await _connected_rail_world()
	_world.request_free_drive_stop()
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	var ramp := _stocked_ramp(Vector2(640, 254))
	var truck := _junction_car(0, 40.0, 1, Main.RoadKind.TRUCK)
	_world._traffic.adopt_network()
	var drive = _world._free_drive
	var helpers = _world._helpers
	_world.request_free_drive_start(truck.get_instance_id())
	var bay := ramp.to_global(Vector2(0, -ramp.SIDE))
	var on_rails := Vector2(bay.x, bay.y - 62.0)
	_place_driven(drive, on_rails, PI * 0.5)
	_check(not drive.obstacles.pose_clear(on_rails, PI * 0.5, null, drive.obstacles.crossing_rails, true) and drive._bay_fit(ramp) < INF, "Fixture: inside the bay but across the rails")
	_fd_steps(drive, 60)
	_check(drive.active_bay_feature == ramp and not drive.active_bay_ready and helpers._visits.is_empty() and not truck.can_board() and not _world.request_truck_cargo(), "A truck across the rails exchanges nothing")
	truck.waiting_stop = ramp
	_check(not truck.can_board(), "Nor does it take crates by hand there")
	truck.waiting_stop = null
	_place_driven(drive, bay, PI * 0.5)
	_fd_steps(drive, 1)
	_check(drive.active_bay_ready and _world.request_truck_cargo(), "Clear of the rails the same ramp works")
	_run_helpers()
	_check(_bed_crates(truck) == 2, "Both crates are loaded beside the crossing")
	# The truck is deleted while a crate slides off it.
	_check(_world.request_truck_cargo(), "Unloading starts")
	for i in 12:
		helpers._process(0.2)
		if _world._cargo.any(func(item): return item.is_moving()): break
	var sliding: Node2D = _world._cargo.filter(func(item): return item.is_moving())[0]
	_world._cars.erase(truck)
	for seat in truck.seats: _world._cargo.erase(seat.load_item)
	truck.queue_free()
	helpers.cancel_vehicle_visit(truck)
	_check(sliding.get_parent() == ramp and not sliding.is_moving() and ramp.SLOTS.any(func(slot): return slot.distance_to(sliding.position) < 0.1), "A crate sliding off a deleted truck stays on the ramp")
	drive.stop()
	await process_frame
	_check(is_instance_valid(sliding), "The crate outlives the deleted truck")
	# Nothing to move: the tap leaves a creeping truck alone.
	await _fresh()
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)])])
	_world._roads.prepare_network()
	ramp = _stocked_ramp(Vector2(600, 450))
	truck = _junction_car(0, 200.0, 1, Main.RoadKind.TRUCK)
	_world._traffic.adopt_network()
	drive = _world._free_drive
	helpers = _world._helpers
	_world.request_free_drive_start(truck.get_instance_id())
	bay = ramp.to_global(Vector2(0, -ramp.SIDE))
	var crates: Array = _world._cargo.filter(func(item): return item.get_parent() == ramp)
	for crate in crates: ramp.remove_child(crate)
	_place_driven(drive, bay, 0.0)
	drive.drive_speed = 12.0
	truck.speed = 12.0
	_check(not _world.request_truck_cargo() and drive.drive_speed == 12.0 and truck.waiting_stop == null and drive._warehouse_served_once == null, "With no crate anywhere Cargo does not stop the truck")
	for crate in crates: ramp.add_child(crate)
	drive.reverse_held = true
	_check(not _world.request_truck_cargo(), "Cargo waits for a released reverse")
	drive.reverse_held = false
	# Crates moved by hand are not followed by an automatic exchange.
	_place_driven(drive, bay, 0.0)
	truck.speed = 0.0
	_fd_steps(drive, 2)
	_world._dragged_cargo = crates[0]
	_fd_steps(drive, 2)
	_world._dragged_cargo = null
	_fd_steps(drive, 90)
	_check(helpers._visits.is_empty(), "After a crate was moved by hand the truck waits for Cargo")
	_check(_world.request_truck_cargo() and helpers._visits.size() == 1, "Cargo still starts it")
	_world.request_free_drive_stop()


func _placed_stop(at: Vector2) -> Node2D:
	var stop := Main.BusStop.new()
	stop.world = _world
	_world.add_child(stop)
	_check(stop.place_near(at), "Fixture places a bus stop at %s" % at)
	_world._features.append(stop)
	return stop


func _standing_person(parent: Node2D, at: Vector2) -> Node2D:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	parent.add_child(item)
	item.place(parent, at, false)
	_world._cargo.append(item)
	return item


func _ramp_crates(ramp: Node2D) -> int:
	return ramp.get_children().filter(func(child): return "character_kind" in child).size()


func _bed_crates(truck: Node2D) -> int:
	return truck.seats.filter(func(seat): return seat.load_item != null and seat.load_item.get_parent() == seat).size()


## The truck and the warehouse ramp in Free Drive.
func _manual_truck_cargo() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)])])
	_world._roads.prepare_network()
	var ramp := Main.Warehouse.new()
	ramp.world = _world
	_world.add_child(ramp)
	_check(ramp.place_near(Vector2(600, 450)), "Fixture places a warehouse")
	_world._features.append(ramp)
	for i in 2:
		var crate := Main.Cargo.new()
		ramp.add_child(crate)
		crate.place(ramp, ramp.SLOTS[i], false)
		_world._cargo.append(crate)
	var truck := _junction_car(0, 200.0, 1, Main.RoadKind.TRUCK)
	_world._traffic.adopt_network()
	var helpers = _world._helpers
	var drive = _world._free_drive
	_world.request_free_drive_start(truck.get_instance_id())
	var bay := ramp.to_global(Vector2(0, -ramp.SIDE))
	for sample in [[Vector2(63, 0), 0.0, true], [Vector2(65, 0), 0.0, false], [Vector2(0, -37), 0.0, true], [Vector2(0, -39), 0.0, false], [Vector2.ZERO, 0.94, true], [Vector2.ZERO, 0.97, false], [Vector2(-63, 0), PI, true], [Vector2.ZERO, PI - 0.94, true], [Vector2.ZERO, PI * 0.5, false]]:
		_place_driven(drive, bay + sample[0], sample[1])
		_check((drive.warehouse() == ramp) == sample[2], "Warehouse box at %s, %.2f rad: %s" % [sample[0], sample[1], sample[2]])
	_check(drive.platform() == null and not _world.request_bus_doors() and not truck.can_board(), "A truck has no platform, and no hand loading before it stands at the ramp")
	# Arriving: standing for a moment starts one exchange.
	_place_driven(drive, bay, 0.0)
	_fd_steps(drive, 25)
	_check(helpers._visits.is_empty() and truck.waiting_stop == ramp and truck.can_board(), "A truck standing at the ramp takes crates by hand at once")
	_fd_steps(drive, 4)
	_check(helpers._visits.size() == 1 and helpers._visits[0].action == "load", "After 0.45 s the loading starts by itself")
	_check(not _world.request_truck_cargo() and helpers._visits.size() == 1, "A tap leaves a running exchange alone")
	var ai := _junction_car(0, ramp.dock_offset, 1, Main.RoadKind.TRUCK)
	_check(helpers.arrive_truck(ai, ramp).is_empty() and helpers._visits.size() == 1 and helpers._visits[0].train == truck, "An AI truck never takes over the child's exchange")
	_world._cars.erase(ai)
	ai.queue_free()
	_run_helpers()
	_check(_bed_crates(truck) == 2 and _ramp_crates(ramp) == 0 and truck.loading_holds == 0, "Both crates end up on the bed")
	_fd_steps(drive, 200)
	_check(helpers._visits.is_empty() and _bed_crates(truck) == 2, "Standing on does not start another exchange")
	# Cargo button: the other way, and back again.
	_check(_world.request_truck_cargo() and helpers._visits[0].action == "unload", "The Cargo button unloads after loading")
	_run_helpers()
	_check(_bed_crates(truck) == 0 and _ramp_crates(ramp) == 2, "Both crates are back on the ramp")
	_check(_world.request_truck_cargo() and helpers._visits[0].action == "load", "Another tap loads again")
	# Driving off in the middle of a slide, both ways.
	for direction in ["load", "unload"]:
		var before := [_bed_crates(truck), _ramp_crates(ramp)]
		var sliding: Array = []
		for i in 12:
			helpers._process(0.2)
			sliding = _world._cargo.filter(func(item): return item.is_moving())
			if not sliding.is_empty(): break
		helpers._process(0.0)
		Support.advance_animations(self, 0.3)
		_check(helpers._visits[0].action == direction and sliding.size() == 1 and sliding[0].get_parent() == ramp and truck.loading_holds == 1, "A crate slides during %s" % direction)
		drive.gas_held = true
		_fd_steps(drive, 2)
		_check(helpers._visits.is_empty() and truck.waiting_stop == null and truck.loading_holds == 0 and [_bed_crates(truck), _ramp_crates(ramp)] == before
			and not sliding[0].is_moving() and _world._cargo.size() == 2, "Driving off during %s returns the crate to where it came from" % direction)
		_check(not truck.can_board(), "A moving truck takes no crates by hand")
		drive.clear_inputs()
		_place_driven(drive, bay, 0.0)
		truck.speed = 0.0
		_fd_steps(drive, 60)
		_check(helpers._visits.is_empty(), "A short hop does not start another exchange (%s)" % direction)
		if direction == "load":
			# The interrupted load may be repeated; a full bed then unloads.
			_check(_world.request_truck_cargo(), "Cargo works again after an interrupted load")
			_run_helpers()
			if _bed_crates(truck) == 0:
				_world.request_truck_cargo()
				_run_helpers()
			_check(_bed_crates(truck) == 2 and _world.request_truck_cargo(), "The loaded truck starts unloading")
	_check(_bed_crates(truck) == 2, "The interrupted unload keeps both crates on the bed")
	# Creeping tap from the other direction, then handing back mid-slide.
	_place_driven(drive, bay + Vector2(120, 0), PI)
	_fd_steps(drive, 1)
	_check(drive._warehouse_served_once == null and drive.active_bay_feature == ramp and not drive.active_bay_ready, "Leaving the ramp allows the next automatic exchange")
	_place_driven(drive, bay + Vector2(20, -8), PI)
	drive.drive_speed = -16.0
	truck.speed = 16.0
	_check(_world.request_truck_cargo() and drive.drive_speed == 0.0 and truck.speed == 0.0 and helpers._visits[0].action == "unload", "A Cargo tap stops a creeping truck facing the other way")
	for i in 12:
		helpers._process(0.2)
		if _world._cargo.any(func(item): return item.is_moving()): break
	_world.request_free_drive_stop()
	_check(helpers._visits.is_empty() and truck.waiting_stop == null and truck.loading_holds == 0 and _bed_crates(truck) == 2 and _ramp_crates(ramp) == 0, "Handing back during a slide loses no crate")
	_check(truck.last_stop == ramp, "The traffic does not undo the exchange right after handback")
	# A hand-dragged crate goes straight onto the bed of the standing truck.
	_world._helpers.cancel_all_visits()
	_world.request_free_drive_start(truck.get_instance_id())
	_place_driven(drive, bay, 0.0)
	_fd_steps(drive, 2)
	var carried: Node2D = truck.seats[0].load_item
	_world._select_tool(Action.HAND)
	_world._pick_up_cargo(carried, carried.global_position)
	carried.global_position = truck.seats[0].global_position
	_world._drop_cargo()
	Support.settle_animations(self)
	_check(carried.get_parent() == truck.seats[0] and truck.seats[0].load_item == carried and _world._cargo.size() == 2, "A crate dropped by hand lands on the bed at the ramp")
	_world.request_free_drive_stop()
	var car := _junction_car(0, 300.0, 1)
	_world._traffic.adopt_network()
	_world.request_free_drive_start(car.get_instance_id())
	_place_driven(drive, bay, 0.0)
	_fd_steps(drive, 60)
	_check(drive.active_bay_feature == null and not _world.request_truck_cargo() and helpers._visits.is_empty(), "A car has no bay and no cargo")
	_world.request_free_drive_stop()


func _connected_rail_headroom() -> void:
	var state := Main.WorldState.Geometry.new()
	var track := Main.WorldState.TrackData.new()
	track.id = 7
	track.curve = Curve2D.new()
	track.curve.add_point(Vector2.ZERO)
	track.curve.add_point(Vector2(1200, 0))
	state.tracks.append(track)
	# Short of ramp room by the open end, the first deck stays low; the second is high.
	for center in [204.0, 700.0]:
		var feature := Main.WorldState.FeatureData.new()
		feature.kind = "bridge"
		feature.track_id = 7
		feature.offset = center
		feature.half_length = 150.0
		feature.transform = Transform2D(0.0, Vector2(center, 0))
		state.features.append(feature)
	var grid := Obstacles.new()
	grid.build(state, [], 1, 2)
	var crosses := func(x: float) -> bool:
		for y in range(-60, 61, 2):
			if not grid.pose_clear(Vector2(x, y), PI * 0.5): return false
		return true
	var low: float = grid.infrastructure.rail_height(7, 212.0)
	var high: float = grid.infrastructure.rail_height(7, 708.0)
	_check(low > 0.42 and low < 0.46 and high > 0.5, "Stage 3 fixture: one low and one high rail deck (%.2f, %.2f)" % [low, high])
	_check(not crosses.call(212.0), "A deck whose beam hangs below the car roof keeps the way closed (%.2f)" % low)
	_check(crosses.call(708.0), "A high enough deck lets the car under (%.2f)" % high)
	_check(not grid.pose_clear(Vector2(708, 0), PI * 0.5, null, [], true), "The bus roof cannot clear that rail beam")


func _connected_shallow_gate() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.TRACK)
	_stroke([Vector2(100, 300), Vector2(1500, 300)])
	var along := Vector2.from_angle(deg_to_rad(5))
	var middle := Vector2(800, 300)
	_world._roads.replace([PackedVector2Array([middle - along * 500, middle + along * 500])])
	_world._traffic.adopt_network()
	_check(_world._roads.rail_crossings.size() == 1, "Stage 3 fixture: a road meets the railway at five degrees")
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = Vector2(400, 500)
	var drive := _world._free_drive
	_check(_world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: a car near the very shallow crossing")
	_world._roads.rail_crossings[0].feature.approaching = true
	var zones: Array = drive.crossings.crossings[0].zones
	_place_driven(drive, middle - along * 375, along.angle())
	drive.crossings.update(1.0, car.position, _world._traffic)
	_check(not drive.crossings.gates.is_empty() and drive.obstacles.pose_clear(car.position, car.rotation, null, zones),
		"A very shallow gate closes before the car can reach it")
	drive.crossings.reset()
	_place_driven(drive, middle - along * 430, along.angle())
	drive.gas_held = true
	var entered := 0
	var lowest := car.position.y
	for i in 420:
		drive.step(1.0 / 60.0)
		if not drive.obstacles.pose_clear(car.position, car.rotation, null, zones): entered += 1
		lowest = maxf(lowest, car.position.y)
	_check(entered == 0 and lowest < 280.0 and car.position.x > middle.x - 340.0,
		"Driving up to a very shallow closed gate never gets into it (%d steps inside, %v)" % [entered, car.position])


## Two roads meeting on the rails, and two roads crossing them side by side:
## either way one crossing to a car caught with something behind it.
func _connected_merged_crossing() -> void:
	var straight := PackedVector2Array([Vector2(600, -100), Vector2(600, 500)])
	for other in [[PackedVector2Array([Vector2(450, 0), Vector2(750, 300)]), 1],
			[PackedVector2Array([Vector2(620, -100), Vector2(620, 500)]), 2]]:
		await _fresh()
		_world._traffic.set_process(false)
		_tool(Action.TRACK)
		_stroke([Vector2(350, 150), Vector2(850, 150)])
		_world._roads.replace([straight, other[0]])
		_world._traffic.adopt_network()
		var records: Array = _world._roads.rail_crossings
		_check(records.size() == other[1] and records[0].feature.road_directions.size() == (2 if other[1] == 1 else 1),
			"Stage 3 fixture: a crossing shared by two roads (%d)" % records.size())
		var car := _junction_car(-1, 0, 1)
		car.stopped = true
		car.position = Vector2(450, 60)
		var drive := _world._free_drive
		_check(_world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: a car at the shared crossing")
		drive.obstacles._box(Transform2D.IDENTITY, Rect2(560, 70, 90, 23.5), Vector2(0, 1))
		_place_driven(drive, Vector2(590, 110), PI * 0.5)
		for record in records: record.feature.approaching = true
		drive.crossings.update(1.0, car.position, _world._traffic)
		var back := 0.0
		for i in 240:
			drive.step(1.0 / 60.0)
			back = maxf(back, 110.0 - car.position.y)
		_check(car.position.y > 205.0 and back < 0.5 and drive.crossings.escaping == null,
			"With the way back blocked a caught car leaves across a shared crossing (%d, %v)" % [other[1], car.position])


## A closed oval whose legs run 60 apart, starting on the upper leg at `seam`.
func _connected_oval(seam: float, roads: Array) -> Dictionary:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.TRACK)
	_stroke([Vector2(350, 150), Vector2(850, 150)])
	var bend := 30.0 * 0.5523
	var curve := Curve2D.new()
	curve.add_point(Vector2(seam, 150))
	curve.add_point(Vector2(850, 150), Vector2.ZERO, Vector2(bend, 0))
	curve.add_point(Vector2(880, 180), Vector2(0, -bend), Vector2(0, bend))
	curve.add_point(Vector2(850, 210), Vector2(bend, 0))
	curve.add_point(Vector2(350, 210), Vector2.ZERO, Vector2(-bend, 0))
	curve.add_point(Vector2(320, 180), Vector2(0, bend), Vector2(0, -bend))
	curve.add_point(Vector2(350, 150), Vector2(-bend, 0))
	curve.add_point(Vector2(seam, 150))
	_world._tracks[0].use_curve(curve, true)
	_world._roads.replace(roads)
	_world._traffic.adopt_network()
	var car := _junction_car(-1, 0, 1)
	car.stopped = true
	car.position = Vector2(450, 60)
	var drive := _world._free_drive
	_check(_world._tracks.size() == 1 and _world.request_free_drive_start(car.get_instance_id()), "Stage 3 fixture: an oval railway")
	return {"car": car, "drive": drive}


func _escape_between_loop_legs(road_x: float) -> void:
	var fixture: Dictionary = await _connected_oval(400.0, [PackedVector2Array([Vector2(road_x, -100), Vector2(road_x, 500)])])
	var car: Node2D = fixture.car
	var drive = fixture.drive
	var records: Array = _world._roads.rail_crossings
	_check(records.size() == 2 and records[0].track == records[1].track, "Stage 3 fixture: the road crosses the oval twice")
	for start in [[165.0, PI * 0.5, 1.0], [195.0, -PI * 0.5, -1.0]]:
		_place_driven(drive, Vector2(road_x - 10.0, start[0]), start[1])
		for record in records: record.feature.approaching = true
		drive.crossings.update(1.0, car.position, _world._traffic)
		var onward := 0.0
		for i in 240:
			drive.step(1.0 / 60.0)
			onward = maxf(onward, (car.position.y - start[0]) * start[2])
		var clear: bool = car.position.y < 95.0 if start[2] > 0 else car.position.y > 262.0
		_check(onward < 0.5 and clear and drive.crossings.escaping == null,
			"A caught car never escapes across the other closed leg of a loop (road x=%.0f, %v, onward %.1f)" % [road_x, car.position, onward])
		for record in records: record.feature.approaching = false
		drive.crossings.update(1.0, car.position, _world._traffic)


func _connected_loop_gates() -> void:
	await _escape_between_loop_legs(600.0)
	# At the tip the cuts overlap even along the rail, but the legs oppose each other.
	await _escape_between_loop_legs(860.0)

	# Two roads either side of the loop's start still share one crossing.
	var fixture: Dictionary = await _connected_oval(600.0, [PackedVector2Array([Vector2(590, -100), Vector2(590, 500)]),
		PackedVector2Array([Vector2(610, -100), Vector2(610, 500)])])
	var car: Node2D = fixture.car
	var drive = fixture.drive
	var records: Array = _world._roads.rail_crossings.filter(func(record): return record.position.y < 180.0)
	_check(records.size() == 2 and absf(records[0].track_offset - records[1].track_offset) > 500.0,
		"Stage 3 fixture: the two crossings lie either side of the seam")
	drive.obstacles._box(Transform2D.IDENTITY, Rect2(560, 70, 90, 23.5), Vector2(0, 1))
	_place_driven(drive, Vector2(590, 110), PI * 0.5)
	for record in records: record.feature.approaching = true
	drive.crossings.update(1.0, car.position, _world._traffic)
	var back := 0.0
	for i in 240:
		drive.step(1.0 / 60.0)
		back = maxf(back, 110.0 - car.position.y)
	_check(car.position.y > 205.0 and back < 0.5 and drive.crossings.escaping == null,
		"A crossing shared across the seam is left across it (%v)" % car.position)


# --- Driving feel (Free Drive II, Stage E) ----------------------------------------

## Wheels and springs of the driven vehicle: bounded, live only while driving, and
## never part of a save or of the history.
func _driving_feel() -> void:
	for kind in ["car", "bus", Main.RoadKind.TRUCK]:
		var car := await _assist_world([PackedVector2Array([Vector2(-1500, 400), Vector2(3000, 400)])], kind, 1600.0)
		_world.request_free_drive_assist(false)
		var drive = _world._free_drive
		var most := deg_to_rad(3.8 if kind != "car" else 2.5) + 0.0001
		var bounded := true
		var squat := 0.0
		var dive := 0.0
		_place_driven(drive, Vector2(200, 600), 0.0)
		drive.gas_held = true
		for i in 90:
			drive.step(1.0 / 60.0)
			squat = maxf(squat, car.susp_pitch)
		for side in [1.0, -1.0]:
			var peak := 0.0
			drive.steer_input = 0.0
			car.position = Vector2(200, 600)
			car.rotation = 0.0
			_fd_steps(drive, 90)
			drive.steer_input = side
			for i in 60:
				drive.step(1.0 / 60.0)
				peak = maxf(peak, car.susp_roll * side)
				bounded = bounded and absf(car.susp_roll) <= most and absf(car.steer_visual) <= 0.4401 and car.susp_bounce <= 0.0201 and car.susp_bounce >= -0.0051
			_check(car.steer_visual * side > 0.4 and peak > most * 0.8 and car.susp_roll * side > 0.0, "A driven %s turns its wheels and leans outwards (%.0f: %.2f, %.3f at %.0f)" % [kind, side, car.steer_visual, peak, drive.drive_speed])
		var pose = _world.world_state.read_vehicles().filter(func(item): return item.id == car.get_instance_id())[0]
		_check(pose.driven and pose.steer_visual == car.steer_visual and pose.susp_roll == car.susp_roll and pose.surface_kind == car.surface_kind, "The pose carries the feel of the driven %s" % kind)
		var written := str(car.capture_motion()) + str(preload("res://scripts/world_store.gd").capture(_world)) + str(preload("res://scripts/history_state.gd").capture(_world))
		_check(not written.contains("susp_") and not written.contains("steer_visual") and not written.contains("surface_kind"), "Nothing of it is saved or kept in the history (%s)" % kind)
		drive.steer_input = 0.0
		drive.gas_held = false
		drive.brake_held = true
		for i in 40:
			drive.step(1.0 / 60.0)
			dive = minf(dive, car.susp_pitch)
		drive.brake_held = false
		for i in 240: drive.step(1.0 / 60.0)
		_check(bounded and squat > deg_to_rad(0.8) and squat <= deg_to_rad(2.2) + 0.0001 and dive < -deg_to_rad(1.0) and dive >= -deg_to_rad(3.2) - 0.0001, "The %s squats, dives and leans within its limits (%.1f, %.1f)" % [kind, rad_to_deg(squat), rad_to_deg(dive)])
		_check(car.steer_visual == 0.0 and car.susp_pitch == 0.0 and car.susp_roll == 0.0 and absf(car.susp_bounce) < 0.0001, "A standing %s settles level with straight wheels" % kind)
		# A long frame must not blow the springs up.
		drive.gas_held = true
		drive.steer_input = 1.0
		for i in 60: drive.step(0.1)
		_check(is_finite(car.susp_roll) and absf(car.susp_roll) <= most, "Slow frames keep the springs calm (%s)" % kind)
		_world.request_free_drive_stop()
		_check(car.steer_visual == 0.0 and car.susp_pitch == 0.0 and car.susp_roll == 0.0 and car.susp_bounce == 0.0 and car.surface_kind == &"asphalt" and car.blinker_lit() == 0, "Leaving the %s clears its feel" % kind)
		pose = _world.world_state.read_vehicles().filter(func(item): return item.id == car.get_instance_id())[0]
		_check(not pose.driven and pose.steer_visual == 0.0 and pose.susp_roll == 0.0, "And its pose is plain again (%s)" % kind)


func _driving_feel_grounds() -> void:
	var car := await _assist_world([PackedVector2Array([Vector2(100, 400), Vector2(1500, 400)]), PackedVector2Array([Vector2(100, 800), Vector2(1500, 800)])])
	_world.request_free_drive_assist(false)
	var drive = _world._free_drive
	_world._roads.set_forest([PackedVector2Array([Vector2(100, 800), Vector2(1500, 800)])])
	_world._landscape.cells[Vector2i((Vector2(900, 1200) / _world._landscape.CELL).floor())] = "field"
	for season in ["summer", "winter"]:
		_world.request_free_drive_stop()
		_world._set_season(season)
		_world.request_free_drive_start(car.get_instance_id())
		var seen: Array = []
		for at in [Vector2(600, 408), Vector2(600, 808), Vector2(900, 1200), Vector2(300, 1200)]:
			_place_driven(drive, at, 0.0)
			drive.step(1.0 / 60.0)
			seen.append(car.surface_kind)
		_check(seen == ([&"asphalt", &"forest", &"field", &"meadow"] if season == "summer" else [&"asphalt", &"snow", &"snow", &"snow"]), "The ground under the wheels in %s: %s" % [season, seen])
	_world._set_season("summer")
	await _stream_bridge_world()
	car = _junction_car(0, 100.0, 1)
	_world._traffic.adopt_network()
	_world.request_free_drive_start(car.get_instance_id())
	drive = _world._free_drive
	drive.gas_held = true
	var order: Array = []
	for i in 600:
		drive.step(1.0 / 60.0)
		if order.is_empty() or order[-1] != car.surface_kind: order.append(car.surface_kind)
		if car.position.x > 860: break
	_check(order == [&"asphalt", &"bridge", &"asphalt"], "A deck is felt once on the way over: %s" % [order])
	_world.request_free_drive_stop()
	var fixture: Dictionary = await _connected_rail_world()
	car = fixture.car
	drive = fixture.drive
	_place_driven(drive, Vector2(587, 0), PI * 0.5)
	drive.gas_held = true
	order.clear()
	var hop := 0.0
	for i in 400:
		drive.step(1.0 / 60.0)
		if order.is_empty() or order[-1] != car.surface_kind: order.append(car.surface_kind)
		hop = maxf(hop, car.susp_bounce)
		if car.position.y > 300: break
	_check(order == [&"asphalt", &"crossing", &"asphalt"] and hop > 0.002 and hop <= 0.02, "Rails are felt once with one small hop: %s, %.4f" % [order, hop])
	_place_driven(drive, Vector2(587, 120), PI * 0.5)
	drive._rails_left = 0.0
	drive.step(1.0 / 60.0)
	_check(not drive._rails_near.is_empty() and drive._rails_left > 0.0, "Fixture: the rails near the car are remembered")
	drive.obstacles.ready = false
	drive.ensure_obstacles(true)
	_check(drive._rails_near.is_empty() and drive._rails_left == 0.0, "A rebuilt obstacle grid forgets the old rails")
	drive.gas_held = true
	_fd_steps(drive, 10)
	var felt := [car.susp_pitch, car.susp_roll, car.susp_bounce, car.steer_visual, drive.accel_feel]
	drive._felt_speed = 0.0
	drive._step_feel(0.0, 0.0)
	_check([car.susp_pitch, car.susp_roll, car.susp_bounce, car.steer_visual, drive.accel_feel] == felt and felt.all(func(value): return is_finite(value)), "A step without time changes nothing: %s" % [felt])
	_world.request_free_drive_stop()


## Every step's blinker while `steer` (step -> steering) drives, as the sides seen in
## turn without repeats; 0 is left out only at the start and the end.
func _signals_while(drive, steps: int, steer: Callable, done := Callable()) -> Array:
	var seen: Array = []
	for i in steps:
		drive.steer_input = steer.call(i)
		drive.step(1.0 / 60.0)
		var lit: int = drive.car.blinker_lit()
		if (seen.is_empty() and lit != 0) or (not seen.is_empty() and seen[-1] != lit): seen.append(lit)
		if done.is_valid() and done.call(): break
	if not seen.is_empty() and seen[-1] == 0: seen.pop_back()
	return seen


## A driver who keeps to the lane of road 0, `right` of its middle.
func _lane_steer(drive, right := 13.0) -> float:
	var curve: Curve2D = _world._roads.network.curves[0]
	var at := curve.sample_baked_with_rotation(minf(curve.get_closest_offset(drive.car.position) + 34.0, curve.get_baked_length()))
	return clampf(angle_difference(drive.car.rotation, (at.origin + at.y * signf(at.x.cross(at.y)) * right - drive.car.position).angle()) * 2.2, -1.0, 1.0)


## The blinker belongs to the road and its manoeuvres (free_drive_signals.gd).
func _driving_feel_signals() -> void:
	await _signals_off_road()
	await _signals_in_bends()
	await _signals_at_junctions()
	await _signals_at_bays()
	await _signals_at_places()
	await _signals_at_curb()
	await _signals_in_the_lane()
	await _signals_past_a_side_road()
	await _signals_on_their_level()


func _signals_off_road() -> void:
	var track := PackedVector2Array([Vector2(100, 700), Vector2(1500, 700)])
	var car := await _assist_world([PackedVector2Array([Vector2(100, 100), Vector2(1500, 100)]), track])
	_world.request_free_drive_assist(false)
	var drive = _world._free_drive
	_world._roads.set_forest([track])
	for x in range(2, 10): _world._landscape.cells[Vector2i((Vector2(x * 100, 500) / _world._landscape.CELL).floor())] = "field"
	for spot in [Vector2(300, 300), Vector2(300, 500), Vector2(300, 700)]:
		for way in [1.0, -1.0]:
			_place_driven(drive, spot, 0.0)
			drive.gas_held = true
			var grounds := {}
			var seen: Array = _signals_while(drive, 60, func(i):
				if i > 1: grounds[car.surface_kind] = true
				return way if i > 20 else 0.0)
			_check(seen.is_empty() and car.steer_visual * way > 0.4 and not grounds.has(&"asphalt"), "Off the road hard steering does not blink (%v, %s: %s)" % [spot, grounds.keys(), seen])
	_world.request_free_drive_stop()


func _signals_in_bends() -> void:
	for radius in [70.0, 130.0]:
		# A bend to the right and one to the left, with straights between them.
		var bend := PackedVector2Array([Vector2(0, 300)])
		bend.append_array(_assist_arc(Vector2(400, 300 + radius), radius, -PI * 0.5, 0.0))
		bend.append_array(_assist_arc(Vector2(400 + radius * 2.0, 420 + radius), radius, PI, PI * 0.5))
		bend.append(Vector2(1300, 420 + radius * 2.0))
		for kind in ["car", "bus"]:
			var car := await _assist_world([bend], kind)
			var drive = _world._free_drive
			for assisted in [false, true]:
				_world.request_free_drive_assist(assisted)
				for throttle in [0.25, 0.6]:
					_place_driven(drive, Vector2(120, 313), 0.0)
					drive.assist.reset()
					drive.gas_held = true
					drive.gas_throttle = throttle
					var most := [0.0]
					var seen: Array = _signals_while(drive, 3000, func(_i):
						most[0] = maxf(most[0], absf(car.steer_visual))
						return _lane_steer(drive), func(): return car.position.x > 1000.0)
					_check(seen.is_empty() and car.position.x > 1000.0 and most[0] > 0.1, "Following a bend does not blink (%s, radius %.0f, %.2f, assistant %s: %s, wheels to %.2f, %v)" % [kind, radius, throttle, assisted, seen, most[0], car.position])
			_world.request_free_drive_stop()


func _signals_at_junctions() -> void:
	var cross := [PackedVector2Array([Vector2(0, 600), Vector2(1200, 600)]), PackedVector2Array([Vector2(600, 0), Vector2(600, 1200)])]
	var car := await _assist_world(cross)
	var drive = _world._free_drive
	_world.request_free_drive_assist(false)
	for way in [0, 1, -1]:
		_place_driven(drive, Vector2(300, 613), 0.0)
		drive.gas_held = true
		drive.gas_throttle = 0.4
		var turn_at := 545.0 if way > 0 else 570.0
		var seen: Array = _signals_while(drive, 700, func(_i):
			if way == 0 or car.position.x < turn_at: return 0.0
			return clampf((way * PI * 0.5 - car.rotation) * 2.0, -1.0, 1.0), func(): return car.position.distance_to(Vector2(600, 600)) > 330.0 and car.position.x > 300.0 and (way == 0) == (car.position.x > 900.0))
		_check(seen == ([] if way == 0 else [way]), "Turning by hand at a junction blinks to that side only, once (%d: %s, %v)" % [way, seen, car.position])
	# Turning off the road onto the grass beside a junction ends the signal at once.
	_place_driven(drive, Vector2(480, 613), 0.0)
	drive.gas_held = true
	var on_grass := [0]
	_signals_while(drive, 120, func(i):
		if car.position.y > 640.0 and car.blinker_lit() != 0: on_grass[0] += 1
		return 1.0 if i > 5 else 0.0)
	_check(car.position.y > 650.0 and on_grass[0] == 0, "On the grass beside a junction it stops (%d, %v)" % [on_grass[0], car.position])
	drive.gas_held = false
	drive.brake_held = true
	_fd_steps(drive, 200)
	_place_driven(drive, Vector2(560, 613), 0.0)
	drive.steer_input = 1.0
	_fd_steps(drive, 30)
	_check(car.steer_visual > 0.4 and car.blinker_lit() == 0, "Standing at a junction does not blink")
	drive.brake_held = false
	drive.steer_input = 0.0
	_fd_steps(drive, 60)
	_world.request_free_drive_assist(true)
	for lean in [0.0, 0.3, -0.3]:
		_place_driven(drive, Vector2(300, 613), 0.0)
		drive.assist.reset()
		drive.gas_held = true
		drive.gas_throttle = 0.6
		var seen: Array = _signals_while(drive, 700, func(_i): return lean if car.position.x > 510 and absf(car.rotation) < 1.2 else 0.0, func(): return car.position.distance_to(Vector2(600, 600)) > 330.0 and car.position.x > 310.0)
		_check(seen == ([] if lean == 0.0 else [int(signf(lean))]) and car.blinker_lit() == 0, "The assistant blinks once for its turn at the junction, and stops behind it (%.1f: %s)" % [lean, seen])
	# The remembered junctions follow the roads.
	_world.request_free_drive_assist(false)
	_place_driven(drive, Vector2(560, 613), 0.0)
	drive.steer_input = 1.0
	drive.gas_held = true
	_fd_steps(drive, 20)
	_check(not drive.signals._junctions.is_empty(), "Fixture: a junction is remembered")
	drive.obstacles.ready = false
	drive.ensure_obstacles(true)
	_check(drive.signals._junctions.is_empty(), "A rebuilt grid forgets it")
	_world.request_free_drive_stop()


func _signals_at_bays() -> void:
	var road := [PackedVector2Array([Vector2(0, 400), Vector2(2000, 400)])]
	for kind in ["bus", Main.RoadKind.TRUCK]:
		var car := await _assist_world(road, kind, 100.0)
		_world.request_free_drive_assist(false)
		var drive = _world._free_drive
		if kind == "bus": _placed_stop(Vector2(800, 450))
		else: _stocked_ramp(Vector2(800, 450))
		drive.invalidate_obstacles()
		for way in ([1] if kind == "bus" else [1, -1]):
			_place_driven(drive, Vector2(800 - 400 * way, 400 + 13 * way), 0.0 if way > 0 else PI)
			drive.gas_held = true
			drive.gas_throttle = 0.6
			var stopped := [false]
			var from := [0.0]
			var seen: Array = _signals_while(drive, 900, func(_i):
				if from[0] == 0.0 and car.blinker_lit() != 0: from[0] = (800.0 - car.position.x) * way
				if (car.position.x - 800.0) * way > -30.0:
					drive.gas_held = false
					drive.brake_held = true
				if drive.drive_speed == 0.0 and drive.brake_held: stopped[0] = true
				return 0.0, func(): return stopped[0])
			_check(seen == [way] and from[0] > 80.0 and car.blinker_lit() == 0 and drive.active_bay_ready, "A %s signals towards its bay until it stands there (%d: %s from %.0f at %v)" % [kind, way, seen, from[0], car.position])
			drive.brake_held = false
			drive.gas_held = true
			seen = _signals_while(drive, 200, func(_i): return 0.0)
			_check(seen.is_empty(), "Leaving the bay it does not signal an arrival (%s, %s)" % [kind, seen])
		# Passing without a stop.
		_place_driven(drive, Vector2(500, 413), 0.0)
		var last := [0.0]
		var passed: Array = _signals_while(drive, 600, func(_i):
			if car.blinker_lit() != 0: last[0] = car.position.x
			return 0.0, func(): return car.position.x > 1100.0)
		_check(passed == [1] and last[0] < 860.0, "Past the bay the blinker goes out (%s, %.0f)" % [kind, last[0]])
		_world.request_free_drive_stop()


func _signals_at_places() -> void:
	for lot in [Main.ParkingLot, Main.FuelStation]:
		var car := await _assist_world([PackedVector2Array([Vector2(0, 400), Vector2(2000, 400)])])
		_world.request_free_drive_assist(false)
		var drive = _world._free_drive
		var place: Node2D = lot.new()
		place.world = _world
		_world.add_child(place)
		_check(place.place_near(Vector2(800, 450)), "Fixture places a %s" % place.kind)
		_world._features.append(place)
		drive.invalidate_obstacles()
		for way in [1, 0, -1]:
			_place_driven(drive, Vector2(500, 413), 0.0)
			drive.gas_held = true
			drive.gas_throttle = 0.8
			var seen: Array = _signals_while(drive, 400, func(_i): return 0.5 * way if car.position.x > 720.0 else 0.0, func(): return car.position.x > 1000.0 or absf(car.position.y - 400.0) > 30.0)
			_check(seen == ([1] if way == 1 else []), "Only turning in to a %s blinks (%d: %s, %v)" % [place.kind, way, seen, car.position])
		_world.request_free_drive_stop()


func _signals_at_curb() -> void:
	var car := await _assist_world([PackedVector2Array([Vector2(0, 400), Vector2(2000, 400)])])
	_world.request_free_drive_assist(false)
	var drive = _world._free_drive
	for way in [1, -1]:
		for pull in [true, false]:
			_place_driven(drive, Vector2(400, 400 + 13 * way), 0.0)
			drive.gas_held = true
			drive.gas_throttle = 1.0
			_fd_steps(drive, 60)
			drive.gas_held = false
			drive.brake_held = not pull
			var seen: Array = _signals_while(drive, 240, _to_the_kerb.bind(drive, 400.0, way if pull else 0), func(): return drive.drive_speed == 0.0)
			drive.brake_held = false
			_check(seen == ([way] if pull else []) and car.blinker_lit() == 0 and absf(car.position.y - 400.0) < 28.0, "Braking blinks only when pulling over, until the car stands (%d, %s: %s, %v)" % [way, pull, seen, car.position])
	# At a border of the road grid, whichever side of it the lane is on.
	_world._roads.replace([PackedVector2Array([Vector2(0, 384), Vector2(2000, 384)])])
	_world._traffic.adopt_network()
	for way in [1, -1]:
		_place_driven(drive, Vector2(490, 384 + 13 * way), 0.0)
		drive.drive_speed = 70.0
		var seen: Array = _signals_while(drive, 240, _to_the_kerb.bind(drive, 384.0, way), func(): return drive.drive_speed == 0.0)
		drive.brake_held = false
		_check(seen == [way] and absf(car.position.y - 384.0) < 28.0, "Pulling over blinks across the borders of the road grid (%d: %s, %v)" % [way, seen, car.position])
	_world._roads.replace([PackedVector2Array([Vector2(0, 400), Vector2(2000, 400)])])
	_world._traffic.adopt_network()
	# Braking hard towards the kerb: from high speed it is no stop yet, below the limit it is.
	for way in [1, -1]:
		for speed in [80.0, 108.0]:
			_place_driven(drive, Vector2(400, 400 + 19.5 * way), 0.17 * way)
			drive.signals.reset()
			car.steer_visual = 0.0
			drive.drive_speed = speed
			drive.brake_held = true
			var first := 0.0
			for i in 60:
				drive.steer_input = 0.4 * way
				drive.step(1.0 / 60.0)
				if car.signal_side != 0:
					first = drive.drive_speed
					break
			_check(car.signal_side == way and first > drive.signals.CURB_SPEED and first < drive.signals.CURB_EASING_SPEED and first > minf(speed, 85.0) - 25.0, "Braking to the kerb from %.0f blinks only below %.0f (%d: from %.0f)" % [speed, drive.signals.CURB_EASING_SPEED, way, first])
			drive.clear_inputs()
	# Everything else about pulling over already holds, so that the speed alone decides.
	for way in [1, -1]:
		for speed in [85.0, 82.0]:
			_place_driven(drive, Vector2(400, 400 + 22 * way), 0.2 * way)
			drive.signals.reset()
			car.steer_visual = 0.2 * way
			drive.accel_feel = -1.0
			drive.brake_held = true
			drive.steer_input = 0.5 * way
			drive.drive_speed = speed + drive.BRAKE_DECEL / 60.0
			drive.step(1.0 / 60.0)
			_check(is_equal_approx(drive.drive_speed, speed) and car.signal_side == (way if speed < drive.signals.CURB_EASING_SPEED else 0), "Braking at the kerb at %.0f %s (%d: %d at %.2f)" % [speed, "blinks" if speed < drive.signals.CURB_EASING_SPEED else "does not blink yet", way, car.signal_side, drive.drive_speed])
			drive.clear_inputs()
	# At full speed the same little swerve is no stop.
	_place_driven(drive, Vector2(400, 407), 0.0)
	drive.gas_held = true
	_fd_steps(drive, 120)
	var swerve: Array = _signals_while(drive, 30, func(i): return 0.3 if i < 10 else -0.3)
	_check(swerve.is_empty(), "A swerve at speed does not blink: %s" % [swerve])
	_world.request_free_drive_stop()


## Steering out to the kerb of a level road, braking once there; `way` 0 stays in the lane.
func _to_the_kerb(_step: int, drive, middle: float, way: int) -> float:
	if way == 0: return 0.0
	if absf(drive.car.position.y - middle) > 20.0: drive.brake_held = true
	return 0.0 if drive.brake_held else 0.5 * way


## Small corrections within the lane of a straight road, by any pedal, are no manoeuvre.
func _signals_in_the_lane() -> void:
	var car := await _assist_world([PackedVector2Array([Vector2(0, 400), Vector2(2400, 400)])])
	_world.request_free_drive_assist(false)
	var drive = _world._free_drive
	var lit := 0
	var cases := 0
	for speed in [30.0, 41.0, 50.0, 75.0, 105.0]:
		for pedal in ["gas", "coast", "brake"]:
			for way in [1.0, -1.0]:
				_place_driven(drive, Vector2(400, 413), 0.0)
				drive.signals.reset()
				drive.drive_speed = speed
				drive.gas_held = pedal == "gas"
				drive.gas_throttle = pow(clampf((speed / drive.MAX_FORWARD_SPEED - drive.MIN_THROTTLE_SHARE) / (1.0 - drive.MIN_THROTTLE_SHARE), 0.0, 1.0), 1.0 / drive.THROTTLE_CURVE)
				drive.brake_held = pedal == "brake"
				cases += 1
				# A tap on the arrow, then the other one to straighten up again.
				for i in 90:
					drive.steer_input = 0.45 * way if i < 15 else -0.45 * way if i >= 30 and i < 45 else 0.0
					drive.step(1.0 / 60.0)
					lit += int(car.signal_side != 0)
	drive.clear_inputs()
	_check(cases == 30 and lit == 0, "Keeping to the lane of a straight road never blinks (%d steps of %d drives)" % [lit, cases])
	_world.request_free_drive_stop()


## A tight bend with a side road leaving it outwards: staying on the bend is no turn, though
## the wheels are turned as far as for one; driving into the side road is.
func _signals_past_a_side_road() -> void:
	for way in [1.0, -1.0]:
		# The slower the car, the tighter it can turn, and the tighter the bend that needs it.
		for bend_case in [[40.0, 0.25], [55.0, 0.6], [70.0, 1.0]]:
			var radius: float = bend_case[0]
			var throttle: float = bend_case[1]
			var bend := PackedVector2Array([Vector2(0, 0)])
			bend.append_array(_assist_arc(Vector2(400, radius), radius, -PI * 0.5, 0.0))
			bend.append(Vector2(400 + radius, 500))
			var fork := Vector2(400, radius) + Vector2(1, -1) * radius * sqrt(0.5)
			var side := PackedVector2Array([fork, fork + Vector2(350, -350)])
			var place := Transform2D(Vector2.RIGHT, Vector2(0, way), Vector2(0, 600))
			var car := await _assist_world([place * bend, place * side])
			var drive = _world._free_drive
			var branch: Curve2D = _world._roads.network.curves[1]
			_check(_world._roads.network.nodes.any(func(node): return node.ports.size() == 3), "Fixture: the side road joins the bend")
			for assisted in [false, true]:
				_world.request_free_drive_assist(assisted)
				for turning in [false, true]:
					_place_driven(drive, Vector2(150, 613), 0.0)
					drive.assist.reset()
					drive.signals.reset()
					car.steer_visual = 0.0
					drive.gas_held = true
					drive.gas_throttle = throttle
					var most := [0.0]
					var seen: Array = _signals_while(drive, 2000, func(_i):
						# As the detector sees it: the fork near enough, and not yet behind.
						var at: Vector2 = (place * fork - car.position).rotated(-car.rotation)
						if at.length() < drive.signals.JUNCTION_REACH and at.x > -drive.signals.JUNCTION_PAST: most[0] = maxf(most[0], absf(car.steer_visual))
						if turning and at.length() < (60.0 if assisted else 24.0) or branch.get_closest_offset(car.position) > 20.0 and turning:
							var goal := branch.sample_baked_with_rotation(minf(branch.get_closest_offset(car.position) + 45.0, branch.get_baked_length()))
							var lane: Vector2 = goal.origin + Vector2(-goal.x.y, goal.x.x) * 13.0
							return clampf(angle_difference(car.rotation, (lane - car.position).angle()) * 2.2, -1.0, 1.0)
						return 0.0 if assisted else _lane_steer(drive), func(): return car.position.distance_to(place * fork) > 220.0 and car.position.x > 390.0)
					var described := "(side %.0f, throttle %.2f, assistant %s: %s, wheels to %.2f, %v)" % [way, throttle, assisted, seen, most[0], car.position]
					if turning: _check(seen == [int(-way)] and branch.get_closest_point(car.position).distance_to(car.position) < 26.0, "Turning into the side road blinks to its side " + described)
					else: _check(seen.is_empty() and absf(car.position.y - 600.0) > 200.0 and most[0] >= drive.signals.STEER_ON, "Passing a side road in a bend does not blink, though the wheels are turned as for a turn " + described)
			_world.request_free_drive_stop()


## Neither the road overhead nor the car park below the bridge concerns the vehicle.
func _signals_on_their_level() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._streams.replace([PackedVector2Array([Vector2(300, 360), Vector2(700, 360)])])
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	var car := _assist_vehicle("car", 60.0)
	_world.request_free_drive_assist(false)
	var drive = _world._free_drive
	_place_driven(drive, Vector2(420, 413), 0.0)
	drive.drive_speed = 100.0
	drive.brake_held = true
	var seen: Array = _signals_while(drive, 40, func(_i): return 0.5)
	_check(drive.support == null and seen.is_empty(), "Under a bridge there is no kerb to pull over to: %s" % [seen])
	drive.brake_held = false
	_place_driven(drive, Vector2(420, 413), 0.0)
	_fd_steps(drive, 1)
	car.steer_visual = 0.4
	drive.signals._look_around(drive)
	drive.signals._places = PackedVector2Array([car.position + Vector2(40, 40)])
	drive.signals._find_road(drive)
	_check(drive.signals._road < 0 and not drive.signals._at_place(drive, 1, 0.4), "The road overhead leads to no car park down here")
	var deck = drive.obstacles.bridges.support_at(car.position)
	drive.support = deck
	drive._carry(car, deck)
	drive.signals._find_road(drive)
	_check(deck != null and drive.signals._road == 0 and not drive.signals._at_place(drive, 1, 0.4), "Up on the deck the road is found, but no car park below it")
	drive.signals._look_around(drive)
	_check(drive.signals._places.is_empty(), "Going up looks around again at once")
	_world.request_free_drive_stop()


## The joined pieces of the track, by ground, and the places they pass.
func _track_pieces(tracks) -> Array:
	var pieces: Array = []
	for serial in range(tracks.first, tracks.next):
		if tracks.joined(serial): pieces.append([tracks.ground(serial), tracks.at[(serial - 1) % tracks.CAPACITY], tracks.at[serial % tracks.CAPACITY]])
	return pieces


## What a driven vehicle leaves on the ground: where it starts, ends and breaks, and what
## later goes with the world around it.
func _driving_tracks() -> void:
	var road := PackedVector2Array([Vector2(100, 400), Vector2(1900, 400)])
	var rough := PackedVector2Array([Vector2(100, 1300), Vector2(1900, 1300)])
	var car := await _assist_world([road, rough])
	_world.request_free_drive_assist(false)
	_world._roads.set_forest([rough])
	var field := Rect2(816, 672, 288, 288)
	for x in range(17, 23):
		for y in range(14, 20): _world._landscape.cells[Vector2i(x, y)] = "field"
	var drive = _world._free_drive
	var tracks = _world._drive_tracks
	var steps: int = _world._history.size()
	var written := str(preload("res://scripts/world_store.gd").capture(_world)).length()
	_fd_steps(drive, 60)
	_check(tracks.is_empty(), "A standing vehicle leaves nothing")
	# From the meadow over the asphalt and through the field onto the forest road.
	_place_driven(drive, Vector2(960, 200), PI * 0.5)
	drive.gas_held = true
	for i in 1500:
		drive.step(1.0 / 60.0)
		if car.position.y > 1300.0: break
	var pieces := _track_pieces(tracks)
	var asphalt := pieces.filter(func(piece): return absf(piece[2].y - 400.0) < 11.0 or absf(piece[1].y - 400.0) < 11.0)
	var forest := pieces.filter(func(piece): return piece[2].y > 1291.0)
	var pressed := pieces.filter(func(piece): return piece[0] == tracks.FIELD)
	_check(car.position.y > 1290.0 and asphalt.is_empty() and forest.is_empty(), "No tracks on asphalt or on a forest road (%d, %d, to %v)" % [asphalt.size(), forest.size(), car.position])
	_check(pressed.all(func(piece): return field.grow(3.0).has_point(piece[1]) and field.grow(3.0).has_point(piece[2])) and absf(pressed[0][1].y - field.position.y) < 3.0 and absf(pressed[-1][2].y - field.end.y) < 3.0,
		"A path is pressed across the whole field and nowhere else (%v to %v)" % [pressed[0][1], pressed[-1][2]])
	var gaps := 0
	for i in range(1, pieces.size()): gaps += int(pieces[i][1] != pieces[i - 1][2])
	_check(gaps == 1 and pieces.all(func(piece): return piece[1].distance_to(piece[2]) <= tracks.SPACING + 3.0), "The line breaks only at the road, in short pieces (%d)" % gaps)
	# A jump, backing up and the end of the drive end a line.
	var before: int = pieces.size()
	_place_driven(drive, Vector2(300, 700), 0.0)
	_fd_steps(drive, 60)
	drive.recover_car(car)
	var jumped := _track_pieces(tracks).slice(before)
	_check(not jumped.is_empty() and jumped.all(func(piece): return piece[1].x >= 300.0 and piece[1].distance_to(piece[2]) < 15.0), "A vehicle put elsewhere draws no line there")
	drive.gas_held = false
	drive.brake_held = true
	_fd_steps(drive, 60)
	drive.brake_held = false
	_fd_steps(drive, 5)
	drive.reverse_held = true
	before = tracks.next
	_fd_steps(drive, 300)
	var straight := true
	for serial in range(before + 1, tracks.next):
		var slot: int = serial % tracks.CAPACITY
		if tracks.joined(serial): straight = straight and (tracks.at[slot] - tracks.at[slot - 1]).rotated(PI * 0.5).dot(tracks.across[slot]) > 0.0
	_check(drive.drive_speed < 0.0 and tracks.next > before + 2 and straight, "Backing up draws on, with its sides the right way round (%.1f, %d, %s)" % [drive.drive_speed, tracks.next - before, straight])
	drive.reverse_held = false
	var kept: int = tracks.next
	_world.request_free_drive_stop()
	_check(tracks.first == 0 and tracks.next >= kept and not tracks._down, "The tracks stay when the drive ends")
	_world.request_free_drive_start(car.get_instance_id())
	_check(tracks.first == 0 and tracks.next >= kept, "And when the next one begins")
	# Never saved, never a step of the history.
	var saved := str(preload("res://scripts/world_store.gd").capture(_world)) + str(preload("res://scripts/history_state.gd").capture(_world))
	_check(not saved.contains("track_marks") and not saved.contains("drive_tracks") and absi(str(preload("res://scripts/world_store.gd").capture(_world)).length() - written) < 400 and _world._history.size() == steps, "Tracks are neither saved nor undone")
	# Built over, or on other ground: those parts go, the rest stays.
	tracks.clear()
	_world.request_free_drive_start(car.get_instance_id())
	_place_driven(drive, Vector2(300, 700), 0.0)
	drive.gas_held = true
	for i in 900:
		drive.step(1.0 / 60.0)
		if car.position.x > 1300.0: break
	_world.request_free_drive_stop()
	var settle := func():
		for i in 40: tracks.step(0.0, _world._season, _world.world_state.generation)
	settle.call()
	var all: int = _track_pieces(tracks).size()
	_world.world_state.notify_edited()
	_check(tracks._check == -1, "An edit that builds nothing looks at no track")
	_world.invalidate_free_drive_obstacles()
	settle.call()
	_check(all > 60 and _track_pieces(tracks).size() == all and tracks.cuts == 0, "An edit elsewhere takes no track away (%d)" % all)
	_world._roads.replace([road, rough, PackedVector2Array([Vector2(500, 420), Vector2(500, 1280)])])
	_world.invalidate_free_drive_obstacles()
	settle.call()
	var left := _track_pieces(tracks)
	_check(left.size() < all and tracks.cuts == 1 and left.all(func(piece): return absf(piece[1].x - 500.0) > 9.0 and absf(piece[2].x - 500.0) > 9.0) and left.any(func(piece): return piece[1].x < 480.0) and left.any(func(piece): return piece[1].x > 520.0), "A road built over a track takes that part of it")
	# A footpath beside the track covers a side of it: the track stays, below the path.
	_world._walkways.replace([PackedVector2Array([Vector2(860, 700 + _world._walkways.WIDTH * 0.5 + 4.0), Vector2(1060, 700 + _world._walkways.WIDTH * 0.5 + 4.0)])])
	_world.invalidate_free_drive_obstacles()
	settle.call()
	_check(_world._walkways.near_walkway(Vector2(960, 700), tracks.PATH_HALF[0]) and _track_pieces(tracks) == left and _world._drive_tracks_2d.z_index + 1 < _world._walkways.z_index and _world._drive_tracks_2d.z_index + 1 < _world._streams.z_index and _world._drive_tracks_2d.z_index + 1 < _world._roads.z_index, "A footpath that covers one side of a track lies above it")
	_world._walkways.replace([])
	_world._streams.lakes.append(PackedVector2Array([Vector2(640, 640), Vector2(740, 640), Vector2(740, 760), Vector2(640, 760)]))
	_world._streams.replace(_world._streams.paths)
	_world.invalidate_free_drive_obstacles()
	settle.call()
	_check(tracks.cuts == 2 and _track_pieces(tracks).all(func(piece): return piece[1].x < 640.0 or piece[1].x > 740.0), "So does water")
	_world._landscape.cells.erase(Vector2i(18, 14))
	_world._landscape.cells[Vector2i(24, 14)] = "forest"
	_world.invalidate_free_drive_obstacles()
	settle.call()
	_check(_track_pieces(tracks).all(func(piece): return (piece[2].x < 864.0 or piece[2].x > 912.0) and (piece[2].x < 1152.0 or piece[2].x > 1200.0)), "So does other ground painted over it")
	# A pool widens a stream over a track that lay clear of it.
	_world._streams.lakes.clear()
	_world._roads.replace([road, rough])
	_world._streams.replace([PackedVector2Array([Vector2(200, 745), Vector2(1400, 745)])])
	tracks.clear()
	for i in 80: tracks.drive(Vector2(540 + i * 6.0, 700), Vector2.RIGHT, tracks.MEADOW, false)
	tracks.lift()
	_world.invalidate_free_drive_obstacles()
	settle.call()
	all = _track_pieces(tracks).size()
	_world._streams.pools = [Vector2(780, 745)]
	_world.invalidate_free_drive_obstacles()
	settle.call()
	left = _track_pieces(tracks)
	_check(all == tracks.next - tracks.first - 1 and _world._streams.pond_banks().size() == 1 and left.size() < all and left.all(func(piece): return absf(piece[2].x - 780.0) > 15.0) and left.any(func(piece): return piece[2].x < 700.0), "So does a pool of a stream beside it (%d of %d left)" % [left.size(), all])
	_world._streams.pools = []
	_world._streams.replace([])


## Tracks age only in play, fade, keep to their cap and go with their season and world.
func _driving_tracks_lifetime() -> void:
	await _fresh()
	var tracks = _world._drive_tracks
	var generation: int = _world.world_state.generation
	var draw := func(count: int):
		for i in count: tracks.drive(Vector2(4000 + (i % 4000) * 6.0, 4000 + (i / 4000) * 400.0), Vector2.RIGHT, tracks.MEADOW, false)
	tracks.step(5.0, "summer", generation)
	_check(tracks.is_empty() and tracks.at.is_empty(), "Without a track nothing is allocated")
	draw.call(100)
	tracks.lift()
	var count: int = tracks.next
	var begun: float = tracks.clock
	tracks.step(tracks.HOLD_SECONDS, "summer", generation)
	var texture = preload("res://scripts/drive_track_art.gd")
	var column := func(): return roundi(tracks.freshness(tracks.first) * (texture.AGES - 1))
	_check(tracks.first == 0 and count > 40 and texture.strength(column.call()) > 0.95, "A track stays as it is for three minutes")
	for i in 100: tracks.step(0.0, "summer", generation)
	_check(tracks.clock == begun + tracks.HOLD_SECONDS, "A pause stops its ageing")
	var last := 1.1
	var gentle := true
	for i in 38:
		tracks.step(1.0, "summer", generation)
		var now: float = texture.strength(column.call())
		gentle = gentle and now <= last and (i == 0 or last - now < 0.08)
		last = now
	_check(gentle and last < 0.05 and not tracks.is_empty(), "Then it fades in small steps (%.2f)" % last)
	tracks.step(3.0, "summer", generation)
	_check(tracks.is_empty(), "And it is gone")
	draw.call(6000)
	_check(tracks.next - tracks.first == tracks.CAPACITY and tracks.at.size() == tracks.CAPACITY and not tracks.joined(tracks.first) and tracks.joined(tracks.first + 1), "At the cap the oldest go first")
	tracks.step(0.1, "winter", generation)
	_check(tracks.is_empty(), "Another season takes the tracks away")
	tracks.lift()
	draw.call(50)
	tracks.step(0.1, "winter", generation + 1)
	_check(tracks.is_empty(), "So does another world")
	# The same through the game: its pause, its season and a new world.
	_world._process(0.0)
	tracks.lift()
	draw.call(50)
	_world.set_simulation_paused(true)
	_world._process(0.1)
	var held: float = tracks.clock
	_world.set_simulation_paused(false)
	_world._process(0.05)
	_check(not tracks.is_empty() and tracks.clock > held and _world._drive_tracks_2d.paints > 0 and not _world._drive_tracks_2d._parts.is_empty(), "The game ages and draws them, but not in a pause")
	var paints: int = _world._drive_tracks_2d.paints
	for i in 20: _world._process(0.01)
	_check(_world._drive_tracks_2d.paints == paints, "Unchanged tracks are not painted again on the map")
	_world._set_season("autumn" if _world._season != "autumn" else "spring")
	_world._process(0.01)
	_check(tracks.is_empty() and _world._drive_tracks_2d._parts.is_empty(), "A season change clears the map")
	tracks.lift()
	draw.call(50)
	_world._reset_world()
	_world._process(0.01)
	_check(tracks.is_empty(), "A new world begins without tracks")
	tracks.lift()
	draw.call(50)
	_world._undo_last_track()
	_check(tracks.is_empty(), "And so does the old one brought back by Undo")


## Steps the piles as the game does, with `car` driven or null; no frame of the world runs.
func _pile_steps(car: Node2D, seconds: float, season := "autumn") -> void:
	for i in roundi(seconds * 20.0): _world._drive_piles.step(0.05, season, _world.world_state.generation, car)


func _whole_piles() -> Array:
	return _world._drive_piles.piles.filter(func(pile): return pile.state == _world._drive_piles.WHOLE)


## Distance from `point` to the middle of the nearest landscape cell of `kind`, measured
## here in the test; INF when none lies within 100.
func _nearest_kind_dist(point: Vector2, kind: String) -> float:
	var cell_size: float = _world._landscape.CELL
	var low := Vector2i(((point - Vector2.ONE * 100.0) / cell_size).floor())
	var high := Vector2i(((point + Vector2.ONE * 100.0) / cell_size).floor())
	var nearest := INF
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var cell := Vector2i(x, y)
			if _world._landscape.cells.get(cell) != kind: continue
			var centre := (Vector2(cell) + Vector2.ONE * 0.5) * cell_size
			nearest = minf(nearest, centre.distance_to(point))
	return nearest


## The shared placement rules for every season: free on open meadow (also clear of the
## road and rails of this fixture), out of the picture, in reach, spaced from the other
## piles alive now, and — with a `kind` — within 100 of that kind's nearest cell middle.
func _pile_ok(pile, car: Node2D, kind := "") -> bool:
	var piles = _world._drive_piles
	var away: float = pile.at.distance_to(car.position)
	var ok: bool = piles.open_meadow(pile.at) and (absf(pile.at.y - 400.0) > 26.0 + pile.radius or pile.at.x < 100.0 or pile.at.x > 3900.0) and (absf(pile.at.x - 1000.0) > 19.0 + pile.radius or pile.at.y < 100.0 or pile.at.y > 1900.0) \
		and not _world._visible_world_rect().has_point(pile.at) and away >= piles.NEAREST and away <= piles.FARTHEST and pile.radius >= piles.RADIUS.x and pile.radius <= piles.RADIUS.y \
		and _whole_piles().all(func(other): return other == pile or other.at.distance_to(pile.at) >= piles.APART)
	if kind != "": ok = ok and _nearest_kind_dist(pile.at, kind) <= 100.0
	return ok


## Drives the pile search for `seconds` with the camera following the car, as on the map.
## Piles stay alive together as they come (cleared only when full, as in the main loop);
## reports how many distinct whole piles appeared, the most alive at once, their places,
## and whether every one satisfied `_pile_ok` for `kind`.
func _piles_beside(car: Node2D, season: String, kind: String, seconds: float, spots: Array = []) -> Dictionary:
	var piles = _world._drive_piles
	piles.step(0.0, season, _world.world_state.generation, car)
	piles.clear()
	piles.rng.seed = 7
	var seen := {}
	var good := true
	var most := 0
	var spot := 0
	for i in roundi(seconds * 4.0):
		# With several spots around a wood or field, look from the next side every 15 s;
		# piles already lying stay and keep their spacing rules.
		if not spots.is_empty() and i > 0 and i % 60 == 0:
			spot = (spot + 1) % spots.size()
			_place_driven(_world._free_drive, spots[spot][0], spots[spot][1])
		_world._camera.position = car.position - _world.get_viewport_rect().size * 0.5 / _world._camera.zoom
		_world._camera.force_update_scroll()
		_pile_steps(car, 0.25, season)
		most = maxi(most, piles.count)
		for pile in _whole_piles():
			if seen.has(pile.at): continue
			seen[pile.at] = true
			good = good and _pile_ok(pile, car, kind)
		if piles.count == piles.MOST: piles.clear()
	return {"checked": seen.size(), "most": most, "good": good, "spots": seen.keys()}


## Where piles appear: only on open meadow, out of the picture, a few at a time. The general
## rules are checked in winter, when snow needs neither wood nor field; leaves and hay get
## their own beside-a-wood / beside-a-field checks below.
func _piles_places() -> void:
	var road := PackedVector2Array([Vector2(100, 400), Vector2(3900, 400)])
	var car := await _assist_world([road])
	_world.request_free_drive_assist(false)
	_world.set_process(false)
	var piles = _world._drive_piles
	piles.rng.seed = 5
	var rails := Main.Track.new()
	rails.add_point(Vector2(1000, 100))
	rails.add_point(Vector2(1000, 1900))
	rails.finalize()
	_world._track_layer.add_child(rails)
	_world._tracks.append(rails)
	_world._walkways.replace([PackedVector2Array([Vector2(1300, 900), Vector2(1900, 900)])])
	_world._streams.lakes.append(PackedVector2Array([Vector2(1300, 1200), Vector2(1700, 1200), Vector2(1700, 1500), Vector2(1300, 1500)]))
	_world._streams.replace([PackedVector2Array([Vector2(2000, 800), Vector2(2000, 1800)])])
	for x in range(2, 15):
		for y in range(27, 40): _world._landscape.cells[Vector2i(x, y)] = "field"
		for y in range(12, 25): _world._landscape.cells[Vector2i(x, y)] = "forest"
	var house: Node2D = preload("res://scripts/rail_feature.gd").new()
	house.world = _world
	house.kind = "farm"
	house.position = Vector2(2500, 900)
	_world.add_child(house)
	_world._features.append(house)
	_world._landscape.invalidate_clearance()
	for spot in [["a road", Vector2(700, 400)], ["the edge of a road", Vector2(700, 450)], ["a level crossing", Vector2(1000, 400)], ["rails", Vector2(1000, 900)], ["beside rails", Vector2(1045, 900)],
			["a footpath", Vector2(1500, 900)], ["a lake", Vector2(1500, 1350)], ["a shore", Vector2(1300, 1350)], ["a stream", Vector2(2000, 1200)], ["a field", Vector2(400, 1580)], ["the edge of a field", Vector2(60, 1608)], ["a forest", Vector2(400, 840)], ["a building", Vector2(2500, 900)]]:
		_check(not piles.open_meadow(spot[1]), "No pile on %s" % spot[0])
	_check(piles.open_meadow(Vector2(1500, 700)) and piles.open_meadow(Vector2(50000, -40000)), "Open meadow takes one, also far beyond the layout")
	# A single cell of a field, reached only between the corners and the middle of the pile.
	var beside := Vector2(-5, 24)
	var free: bool = piles.open_meadow(beside)
	_world._landscape.cells[Vector2i.ZERO] = "field"
	_check(free and not piles.open_meadow(beside) and not piles.open_meadow(beside, 18.0) and piles.open_meadow(Vector2(-41, 24)), "No pile reaches into a single cell of a field")
	_world._landscape.cells.erase(Vector2i.ZERO)
	_world._streams.pools = [Vector2(2000, 1500)]
	var bank: Rect2 = _world._streams.pond_banks()[0].bounds
	_check(not piles.open_meadow(Vector2(2000, 1500)) and not piles.open_meadow(Vector2(bank.end.x + 30.0, 1500)) and piles.open_meadow(Vector2(bank.end.x + 80.0, 1500)), "No pile on a pool or its bank")
	_world._streams.pools = []
	_check(_world.out_of_sight(_world._visible_world_rect().end + Vector2(300, 0), 25.0) and not _world.out_of_sight(_world._visible_world_rect().get_center(), 25.0) and not _world.out_of_sight(_world._visible_world_rect().get_center(), 25.0, 0.0), "On the map nothing appears in the picture, however far")
	_place_driven(_world._free_drive, Vector2(1500, 700), 0.0)
	var seen := {}
	var good := true
	var most := 0
	var first := -1.0
	var in_reach := true
	var lasting := true
	for round in 1600:
		# The map looks at the car, so a good part of the reach is in the picture.
		_world._camera.position = car.position - _world.get_viewport_rect().size * 0.5 / _world._camera.zoom
		_world._camera.force_update_scroll()
		in_reach = in_reach and _world._visible_world_rect().grow(-piles.NEAREST).has_point(car.position)
		_pile_steps(car, 0.25, "winter")
		var there: int = piles.count
		piles.recheck()
		piles.step(0.0, piles.season, _world.world_state.generation, car)
		lasting = lasting and piles.count == there
		most = maxi(most, piles.count)
		for pile in _whole_piles():
			if seen.has(pile.at): continue
			if first < 0.0: first = piles.clock
			seen[pile.at] = true
			good = good and _pile_ok(pile, car)
		# Another place to look from, so that many of them are tried.
		if piles.count == piles.MOST:
			piles.clear()
			car.position = Vector2(400 + (round * 97) % 2600, 600 + (round * 61) % 1200)
	_check(in_reach and seen.size() > 60 and good, "Every pile that appears lies free on the meadow and out of sight (%d)" % seen.size())
	_check(lasting, "None of them is taken away by an edit elsewhere")
	_check(most == piles.MOST and most <= 5 and first >= piles.FIRST_SECONDS, "There are never more than %d, the first one after a moment (%.1f s)" % [most, first])
	piles.clear()
	_pile_steps(car, 60.0, "spring")
	var spring: float = piles.clock
	_pile_steps(car, 1.0, "spring")
	_check(piles.is_empty() and piles.clock == spring, "Nothing appears in spring, and nothing is counted")
	_pile_steps(car, 60.0, "winter")
	_check(piles.count > 0, "Piles appear in winter")
	# Leaves only beside the wood (x 96..720, y 576..1200), hay only beside the field
	# (x 96..720, y 1296..1920): the car stands west of each, facing it, so it is in reach ahead.
	_place_driven(_world._free_drive, Vector2(-350, 888), 0.0)
	var leaves: Dictionary = _piles_beside(car, "autumn", "forest", 60.0, [[Vector2(-350, 888), 0.0], [Vector2(408, 120), PI * 0.5], [Vector2(1150, 888), PI], [Vector2(408, 1650), -PI * 0.5]])
	_check(leaves.checked >= 8 and leaves.good and leaves.most >= 3 and leaves.most <= piles.MOST, "Every leaf pile lies beside a forest, by the shared rules (%d checked, %d at once)" % [leaves.checked, leaves.most])
	_place_driven(_world._free_drive, Vector2(-350, 1608), 0.0)
	var hay: Dictionary = _piles_beside(car, "summer", "field", 60.0, [[Vector2(-350, 1608), 0.0], [Vector2(408, 850), PI * 0.5], [Vector2(1150, 1608), PI], [Vector2(408, 2370), -PI * 0.5]])
	_check(hay.checked >= 8 and hay.good and hay.most >= 3 and hay.most <= piles.MOST, "Every hay pile lies beside a field, by the shared rules (%d checked, %d at once)" % [hay.checked, hay.most])
	# Without that kind in the landscape none appears, even with the other kind in reach;
	# winter needs neither. The erased cells are put back afterwards.
	for erased in [["forest", "autumn", Vector2(-350, 1608)], ["field", "summer", Vector2(-350, 888)]]:
		var kind: String = erased[0]
		var taken: Array = []
		for cell in _world._landscape.cells.keys():
			if _world._landscape.cells[cell] == kind:
				taken.append(cell)
				_world._landscape.cells.erase(cell)
		_world._landscape.invalidate_clearance()
		_place_driven(_world._free_drive, erased[2], 0.0)
		_pile_steps(car, 20.0, erased[1])
		_check(piles.is_empty(), "No piles in %s without a %s in reach (%d erased)" % [erased[1], kind, taken.size()])
		for cell in taken: _world._landscape.cells[cell] = kind
		_world._landscape.invalidate_clearance()
	for cell in _world._landscape.cells.keys():
		if _world._landscape.cells[cell] in ["forest", "field"]: _world._landscape.cells.erase(cell)
	_world._landscape.invalidate_clearance()
	piles.clear()
	_place_driven(_world._free_drive, Vector2(1500, 700), 0.0)
	_world._camera.position = car.position - _world.get_viewport_rect().size * 0.5 / _world._camera.zoom
	_world._camera.force_update_scroll()
	_pile_steps(car, 20.0, "winter")
	_check(piles.count > 0, "Winter piles appear with no wood or field anywhere")
	# A wood with a field cell at its east end (x 4944..4992), the car south of it facing
	# north: an eastward walk must end at the field, not lay leaves on its far side. On
	# the old walk they landed there, 120-140 from the wood's nearest cell.
	for cx in range(100, 103): _world._landscape.cells[Vector2i(cx, 100)] = "forest"
	_world._landscape.cells[Vector2i(103, 100)] = "field"
	_world._landscape.invalidate_clearance()
	_place_driven(_world._free_drive, Vector2(4872, 5600), -PI * 0.5)
	var strip: Dictionary = _piles_beside(car, "autumn", "forest", 90.0)
	_check(strip.checked >= 1 and strip.good and strip.spots.all(func(at): return absf(at.y - 4824.0) >= 24.0 or at.x <= 4992.0), "No leaves beyond the field cell at the wood's east end (%d checked)" % strip.checked)
	# A single forest cell 245 ahead of the car: nearer than a pile may be (320), yet a
	# pile appears north of it, seen with the camera zoomed in so that place is out of sight.
	_world._landscape.cells[Vector2i(90, 170)] = "forest"
	_world._landscape.invalidate_clearance()
	_place_driven(_world._free_drive, Vector2(4344, 8453), -PI * 0.5)
	_world._camera.zoom = Vector2.ONE * 2.0
	var single: Dictionary = _piles_beside(car, "autumn", "forest", 120.0)
	_world._camera.zoom = Vector2.ONE
	_check(single.checked >= 1 and single.good, "A pile appears beside a lone forest cell 245 ahead (%d checked)" % single.checked)
	# On an endless meadow a pile left behind finds a new place within reach.
	car.position = Vector2(60000, -50000)
	_pile_steps(car, 60.0, "winter")
	_check(piles.count == piles.MOST and _whole_piles().all(func(pile): return pile.at.distance_to(car.position) <= piles.FARTHEST), "Far out on the meadow they come along")
	_world.set_process(true)


## A hit: once, softly, larger when faster, and without any effect on the drive.
func _piles_hits() -> void:
	var car := await _assist_world([PackedVector2Array([Vector2(100, 400), Vector2(1900, 400)])])
	_world.request_free_drive_assist(false)
	_world.set_process(false)
	var drive = _world._free_drive
	var piles = _world._drive_piles
	var art = preload("res://scripts/drive_pile_art.gd")
	var season: String = "autumn"
	var ways: Array = []
	var bounces: Array = []
	for with_pile in [false, true]:
		piles.step(0.0, season, _world.world_state.generation, car)
		piles.clear()
		_place_driven(drive, Vector2(300, 800), 0.0)
		drive._reset_feel()
		drive._speed_factor = drive.MEADOW_SPEED_FACTOR
		drive.gas_held = true
		drive.steer_input = 0.12
		if with_pile: piles.place(ways[0][300] + Vector2(0, 6), 22.0)
		var way := PackedVector2Array()
		var bounce := PackedFloat32Array()
		for i in 300:
			piles.step(1.0 / 60.0, season, _world.world_state.generation, car)
			drive.step(1.0 / 60.0)
			way.append(car.position)
			way.append(Vector2(car.rotation, drive.drive_speed))
			bounce.append(car.susp_bounce)
		ways.append(way)
		bounces.append(bounce)
	_check(piles.hits == 1 and piles.piles.any(func(pile): return pile.state == piles.BURST), "A pile in the way bursts once (%d)" % piles.hits)
	_check(ways[0] == ways[1] and ways[1][-1].y > 60.0 and ways[1].size() == 600, "The hit changes neither the way nor the speed")
	var rock := 0.0
	for i in bounces[0].size(): rock = maxf(rock, absf(bounces[1][i] - bounces[0][i]))
	_check(rock > 0.001 and rock < 0.01, "The body rocks very slightly (%.4f)" % rock)
	var forces: Array = []
	for speed in [4.0, 40.0, 88.0, -20.0]:
		piles.clear()
		var pile = piles.place(Vector2(600, 800), 20.0)
		_check(piles.drive(Vector2(600 - signf(speed) * 60.0, 800), 0.0, speed, false) == 0.0 and pile.state == piles.WHOLE, "A vehicle beside it leaves it whole (%.0f)" % speed)
		forces.append(piles.drive(Vector2(600 - signf(speed) * 26.0, 800), 0.0, speed, false))
		_check(pile.way.x == signf(speed) and piles.drive(Vector2(600, 800), 0.0, speed, false) == 0.0, "It bursts the way the vehicle goes, and only once (%.0f)" % speed)
	_check(forces[0] > 0.0 and forces[0] < 0.1 and forces[0] < forces[3] and forces[3] < forces[1] and forces[1] < forces[2] and forces[2] == 1.0, "The faster, the harder (%s)" % str(forces))
	piles.clear()
	piles.place(Vector2(600, 800), 20.0)
	_check(piles.drive(Vector2(600 - 42.0, 800), 0.0, 50.0, false) == 0.0 and piles.drive(Vector2(600 - 42.0, 800), 0.0, 50.0, true) > 0.0, "A bus reaches it with its longer nose")
	piles.clear()
	piles.place(Vector2(600, 800), 20.0)
	_check(piles.drive(Vector2(600, 800), 0.0, 0.0, false) == 0.0, "A standing vehicle does nothing to it")
	for look in art.LOOKS:
		var heights: Array = []
		var reaches: Array = []
		var still := true
		for force in [0.05, 1.0]:
			var pile = piles.piles[0]
			pile.force = force
			pile.way = Vector2.RIGHT
			var high := 0.0
			var reach := 0.0
			for piece in art.pieces(look):
				for i in 21: high = maxf(high, art.place(piece, look, pile, i / 20.0).y)
				var rest: Vector3 = art.place(piece, look, pile, 1.0)
				reach = maxf(reach, rest.x)
				still = still and absf(rest.y) < 0.001 and art.progress(piece, look, force, art.flight(look, force)) == 1.0
			heights.append(high)
			reaches.append(reach)
		_check(still and heights[0] < 22.0 and heights[1] > heights[0] * 2.0 and reaches[1] > reaches[0] * 3.0, "%s flies higher and farther when hit fast and ends on the ground (%s, %s)" % [look, str(heights), str(reaches)])
		_check(art.heap(0.0, 1.0) == 1.0 and art.heap(0.4, 1.0) == 0.0 and art.heap(0.4, 0.0) > 0.5, "The heap gives way gently at a creep (%s)" % look)
	_world.set_process(true)


## Piles live only in play, and go with their season, their world, the ground and the drive.
func _piles_lifetime() -> void:
	var car := await _assist_world([PackedVector2Array([Vector2(100, 400), Vector2(1900, 400)])])
	_world.request_free_drive_assist(false)
	_world.set_process(false)
	var piles = _world._drive_piles
	var generation: int = _world.world_state.generation
	var far: Vector2 = _world._visible_world_rect().end + Vector2(600, 600)
	_place_driven(_world._free_drive, far - Vector2(400, 0), 0.0)
	var store := preload("res://scripts/world_store.gd")
	var steps: int = _world._history.size()
	var written := str(store.capture(_world))
	piles.step(0.0, "autumn", generation, car)
	piles.place(far, 20.0)
	piles.place(far + Vector2(400, 0), 20.0)
	piles.drive(far, 0.0, 80.0, false)
	_check(str(store.capture(_world)) == written and _world._history.size() == steps and not str(preload("res://scripts/history_state.gd").capture(_world)).contains("pile"), "Piles are neither saved nor undone")
	_world.request_free_drive_start(car.get_instance_id())
	_place_driven(_world._free_drive, far - Vector2(400, 0), 0.0)
	for pile in piles.piles: pile.wait = INF
	var burst = piles.piles[0]
	var held: float = piles.clock
	for i in 100: piles.step(0.0, "autumn", generation, car)
	_check(piles.clock == held and piles.count == 2, "A pause holds them")
	_pile_steps(car, piles.REST_SECONDS - 0.5)
	_check(piles.share(burst) == 1.0, "What is left lies for a while")
	_pile_steps(car, piles.FADE_SECONDS * 0.5)
	var half: float = piles.share(burst)
	_check(half > 0.3 and half < 0.7, "Then it goes slowly (%.2f)" % half)
	_pile_steps(car, piles.FADE_SECONDS)
	_check(burst.state == piles.NONE and burst.wait > 0.0 and piles.count == 1, "And another one may come after some time (%.1f s)" % burst.wait)
	# The end of the drive: nothing new, what is out of sight goes at once, the rest slowly.
	piles.place(_world._visible_world_rect().get_center(), 20.0)
	for pile in piles.piles: pile.wait = 0.0
	_pile_steps(null, 1.0)
	_check(piles.count == 1 and _whole_piles().size() == 1 and _whole_piles()[0].leaves_at == INF, "After the drive only a pile in sight stays")
	_pile_steps(null, piles.LINGER_SECONDS)
	_check(piles.count == 1 and _whole_piles()[0].leaves_at < INF, "For a while")
	_pile_steps(null, piles.LEAVE_SECONDS + 1.0)
	_check(piles.is_empty(), "Then it leaves, and none comes")
	held = piles.clock
	_pile_steps(null, 5.0)
	_check(piles.clock == held, "Without a drive and a pile nothing is done")
	# Something built, or the ground painted.
	piles.place(Vector2(800, 800), 20.0)
	piles.place(Vector2(1300, 800), 20.0)
	piles.place(Vector2(1300, 1200), 20.0)
	piles.drive(Vector2(1300, 1200), 0.0, 80.0, false)
	_world.invalidate_free_drive_obstacles()
	piles.step(0.0, "autumn", generation, null, true)
	piles.step(0.0, "autumn", generation)
	_check(piles.count == 3, "An edit elsewhere takes none away")
	_world._roads.replace([PackedVector2Array([Vector2(800, 500), Vector2(800, 1100)])])
	_world._landscape.cells[Vector2i(27, 25)] = "field"
	_world.invalidate_free_drive_obstacles()
	piles.step(0.0, "autumn", generation, null, true)
	_check(piles.count == 3, "While the finger draws nothing changes yet")
	piles.step(0.0, "autumn", generation)
	_check(piles.count == 1 and _whole_piles().size() == 1 and _whole_piles()[0].at == Vector2(1300, 800), "A road built over a pile and a field over a rest take them away, also in a pause")
	# The pile reaches from y 780 to 820, the cell begins at 816, the other one at x 1344.
	_world._landscape.cells[Vector2i(28, 16)] = "field"
	_world.invalidate_free_drive_obstacles()
	piles.step(0.0, "autumn", generation)
	_check(piles.count == 1, "A field beside a pile leaves it")
	_world._landscape.cells[Vector2i(27, 17)] = "field"
	_world.invalidate_free_drive_obstacles()
	piles.step(0.0, "autumn", generation)
	_check(piles.is_empty(), "A field under its edge takes it away")
	for cell in [Vector2i(28, 16), Vector2i(27, 17)]: _world._landscape.cells.erase(cell)
	piles.place(Vector2(1300, 800), 20.0)
	piles.step(0.0, "winter", generation)
	_check(piles.is_empty(), "Another season takes them away")
	piles.place(Vector2(1300, 800), 20.0)
	piles.step(0.0, "winter", generation + 1)
	_check(piles.is_empty(), "So does another world")
	# The same through the game.
	_world._set_season("autumn")
	_world._process(0.01)
	_check(_world.world_state.drive_piles == piles and _world._free_drive.piles == piles, "One model for the game, the drive and the views")
	piles.place(_world._visible_world_rect().get_center(), 20.0)
	_world.set_simulation_paused(true)
	held = piles.clock
	_world._process(0.1)
	_check(piles.clock == held and _world._drive_piles_2d.paints == 0 and _world._drive_piles_2d._items[0].visible, "The game stops them in a pause and shows them on the map")
	_world.set_simulation_paused(false)
	_world._process(0.1)
	_check(piles.clock > held and piles.count == 1, "And lets them live in play")
	_world._set_season("spring")
	_world._process(0.01)
	_check(piles.is_empty() and not _world._drive_piles_2d._items[0].visible, "A season change clears the map")
	_world._set_season("winter")
	_world._process(0.01)
	piles.place(Vector2(1300, 800), 20.0)
	_world._reset_world()
	_world._process(0.01)
	_check(piles.is_empty(), "A new world begins without piles")
	piles.place(Vector2(1300, 800), 20.0)
	_world._undo_last_track()
	_check(piles.is_empty(), "And so does the old one brought back by Undo")
	_world.set_process(true)


## The sound of a hit: quiet, one voice, under Zvuky okolí and the game sound volume.
func _piles_sounds() -> void:
	var car := await _assist_world([PackedVector2Array([Vector2(100, 400), Vector2(1900, 400)])])
	_world.request_free_drive_assist(false)
	_world.set_process(false)
	var drive = _world._free_drive
	var piles = _world._drive_piles
	var sound = _world._free_drive_audio
	var hit := func(speed: float):
		piles.clear()
		piles.place(Vector2(600, 800), 20.0)
		piles.drive(Vector2(600, 800), 0.0, speed, false)
	var tick := func(count: int, vehicle := true, ambient := true, audible := true):
		for i in count: sound.update(drive, 1.0 / 60.0, audible, vehicle, ambient)
	piles.step(0.0, "autumn", _world.world_state.generation, car)
	tick.call(2)
	sound._collect(true)
	for season in sound.PILE_SOUNDS:
		var name: StringName = sound.PILE_SOUNDS[season]
		var stream: AudioStreamWAV = sound.make(name)
		_check(sound._streams.has(name) and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED and stream.get_length() < 1.5, "%s has its sound, made with the engine and short" % season)
		piles.step(0.0, season, _world.world_state.generation, car)
		tick.call(40)
		sound.pile.stop()
		hit.call(80.0)
		tick.call(1)
		_check(sound.pile.playing and sound.pile.stream == sound._streams[name] and sound.pile.bus == &"Ambient" and sound.pile.volume_db < -14.0, "A hit is heard softly (%s, %.1f dB)" % [season, sound.pile.volume_db])
	var loud: float = sound.pile.volume_db
	var before: float = sound._pile_wait
	hit.call(80.0)
	tick.call(1)
	_check(sound._pile_wait < before and sound.pile.max_polyphony == 1, "A second hit right after it adds nothing")
	tick.call(40)
	hit.call(5.0)
	tick.call(1)
	_check(sound.pile.playing and sound.pile.volume_db < loud - 6.0, "A creep only whispers (%.1f dB)" % sound.pile.volume_db)
	tick.call(1, true, false)
	_check(not sound.pile.playing, "Zvuky okolí off ends it at once")
	tick.call(40, true, false)
	hit.call(80.0)
	tick.call(1, true, false)
	_check(not sound.pile.playing, "A hit while they are off is silent")
	tick.call(40)
	_check(not sound.pile.playing, "A hit while they were off is not heard later")
	hit.call(80.0)
	tick.call(1, false, true)
	_check(sound.pile.playing and not sound.engine.playing, "Zvuky jízdy off leaves it alone")
	tick.call(1, true, true, false)
	_check(not sound.pile.playing, "A pause ends it")
	tick.call(40, true, true, false)
	hit.call(80.0)
	tick.call(1, true, true, false)
	tick.call(40)
	_check(not sound.pile.playing, "And nothing comes after it")
	var bus := AudioServer.get_bus_index(&"SFX")
	var level := AudioServer.get_bus_volume_db(bus)
	hit.call(80.0)
	tick.call(1)
	var full: float = sound.pile.volume_db
	AudioServer.set_bus_volume_db(bus, level - 6.0)
	tick.call(1)
	_check(sound.pile.playing and full > loud - 0.1 and sound.pile.volume_db <= loud - 5.0, "A lower Herní zvuky lowers it, also while it sounds")
	tick.call(40)
	hit.call(80.0)
	tick.call(1)
	_check(sound.pile.playing and sound.pile.volume_db <= loud - 5.0, "And the next one")
	AudioServer.set_bus_volume_db(bus, level)
	_world.request_free_drive_stop()
	tick.call(1)
	_check(not sound.pile.playing, "Leaving the vehicle ends it")
	_world.set_process(true)


## Zvuky jízdy and Zvuky okolí in a field: the rustle takes the place of the grass, and
## without it the field is no louder than before.
func _field_sounds() -> void:
	var car := await _assist_world([PackedVector2Array([Vector2(100, 400), Vector2(1900, 400)])])
	_world.request_free_drive_assist(false)
	_world.set_process(false)
	var drive = _world._free_drive
	var sound = _world._free_drive_audio
	for x in range(0, 60):
		for y in range(12, 24): _world._landscape.cells[Vector2i(x, y)] = "field"
	sound.update(drive, 1.0 / 60.0, true)
	sound._collect(true)
	_check(sound._streams.has(&"rustle") and sound.rustle.bus == &"Ambient", "The rustle is made with the other sounds, for the Ambient bus")
	var run := func(steps: int, vehicle: bool, ambient: bool) -> Array:
		_place_driven(drive, Vector2(200, 800), 0.0)
		drive.gas_held = true
		for i in steps:
			drive.step(1.0 / 60.0)
			sound.update(drive, 1.0 / 60.0, true, vehicle, ambient)
		return [sound.engine.playing, sound.surface.playing, sound.rustle.playing]
	for combination in [[true, true, [true, false, true]], [true, false, [true, true, false]], [false, true, [false, false, true]], [false, false, [false, false, false]]]:
		sound.silence()
		var heard: Array = run.call(180, combination[0], combination[1])
		_check(car.surface_kind == &"field" and heard == combination[2], "In a field with Zvuky jízdy %s and Zvuky okolí %s: engine, grass, rustle %s" % [combination[0], combination[1], heard])
	sound.silence()
	run.call(180, true, false)
	var grass: float = sound.surface.volume_db
	_check(grass <= sound.SURFACE_DB[&"grass"] + 0.01 and sound._voice == &"grass", "Without the rustle a field sounds like the meadow (%.1f dB)" % grass)
	sound.silence()
	var levels: Array = []
	_place_driven(drive, Vector2(200, 800), 0.0)
	for i in 180:
		drive.step(1.0 / 60.0)
		sound.update(drive, 1.0 / 60.0, true)
		levels.append(sound.rustle.volume_db if sound.rustle.playing else sound.SILENT_DB)
	var steepest := 0.0
	for i in range(1, levels.size()): steepest = maxf(steepest, db_to_linear(levels[i]) - db_to_linear(levels[i - 1]))
	_check(steepest < db_to_linear(sound.RUSTLE_DB) * 0.1 and levels.max() <= sound.RUSTLE_DB and levels.max() < grass and levels[30] < levels[90], "The rustle swells slowly and stays below the grass (%.4f a step, %.1f dB)" % [steepest, levels.max()])
	# From the meadow into the field at full speed and back: they change places evenly loud.
	var power := func() -> float:
		var sum := 0.0
		for player in [sound.surface, sound.rustle]:
			if player.playing: sum += pow(db_to_linear(player.volume_db), 2.0)
		return sum
	run.call(180, true, true)
	var inside: float = power.call()
	for x in range(0, 60):
		for y in range(12, 24): _world._landscape.cells.erase(Vector2i(x, y))
	var least := [INF]
	var cross := func(steps: int):
		for i in steps:
			car.position = Vector2(400, 800)
			drive.step(1.0 / 60.0)
			sound.update(drive, 1.0 / 60.0, true)
			least[0] = minf(least[0], power.call())
	cross.call(120)
	_check(car.surface_kind == &"meadow" and sound.surface.playing and not sound.rustle.playing, "Out of the field the grass is back")
	for x in range(0, 60):
		for y in range(12, 24): _world._landscape.cells[Vector2i(x, y)] = "field"
	# Until the rustle is made, the grass goes on.
	var made: AudioStream = sound._streams[&"rustle"]
	sound._streams.erase(&"rustle")
	sound._task = 0
	for i in 60:
		drive.step(1.0 / 60.0)
		sound._step_rustle(drive, 1.0 / 60.0, true)
		sound._step_surface(drive, 1.0 / 60.0)
	_check(car.surface_kind == &"field" and sound.surface.playing and sound._field == 0.0, "Without a finished rustle the grass sounds on")
	sound._task = -1
	sound._streams[&"rustle"] = made
	cross.call(120)
	_check(sound.rustle.playing and not sound.surface.playing and sound._field == 1.0, "Then the rustle takes over")
	_check(inside > 0.0 and least[0] >= inside * 0.8, "On the way in and out the ground is never quieter than in the field (%.2f)" % (least[0] / inside))
	drive.gas_held = false
	drive.brake_held = true
	for i in 180:
		drive.step(1.0 / 60.0)
		sound.update(drive, 1.0 / 60.0, true)
	drive.brake_held = false
	_check(drive.drive_speed == 0.0 and not sound.rustle.playing, "A standing vehicle rustles no more")
	run.call(120, true, true)
	sound.update(drive, 1.0 / 60.0, false)
	_check(not sound.rustle.playing and not sound.engine.playing, "A pause silences the field at once")
	run.call(120, true, true)
	var bus := AudioServer.get_bus_index(&"SFX")
	var level := AudioServer.get_bus_volume_db(bus)
	AudioServer.set_bus_volume_db(bus, -80.0)
	sound.update(drive, 1.0 / 60.0, true)
	_check(not sound.rustle.playing, "Herní zvuky at nothing silence the rustle too")
	AudioServer.set_bus_volume_db(bus, level - 6.0)
	run.call(400, true, true)
	_check(sound.rustle.playing and sound.rustle.volume_db <= sound.RUSTLE_DB - 5.0, "A lower Herní zvuky lowers it")
	AudioServer.set_bus_volume_db(bus, level)
	# The switches of the panel act at once, while driving.
	run.call(120, true, true)
	_world._open_audio_settings()
	var before: float = power.call()
	_world._audio_panel.press("ambient_sounds_toggle")
	_check(not sound.rustle.playing and sound.engine.playing and not _world._audio.values.ambient_sounds_enabled and _world._audio.values.drive_sounds_enabled, "Zvuky okolí off ends the rustle at once and leaves the engine")
	least[0] = INF
	for i in 60:
		_world._process(1.0 / 60.0)
		least[0] = minf(least[0], power.call())
	_check(sound.surface.playing and before > 0.0 and least[0] >= before * 0.8, "The grass takes its place without a dip (%.2f)" % (least[0] / before))
	_world._audio_panel.press("ambient_sounds_toggle")
	for i in 60: _world._process(1.0 / 60.0)
	_world._audio_panel.press("drive_sounds_toggle")
	_check(sound.rustle.playing and not sound.engine.playing and not sound.surface.playing, "Zvuky jízdy off leaves the rustle alone")
	_world._audio_panel.press("drive_sounds_toggle")
	_world._audio_panel.close()
	# Snow muffles a field.
	_world._set_season("winter")
	_world.request_free_drive_start(car.get_instance_id())
	var winter: Array = run.call(180, true, true)
	_check(car.surface_kind == &"snow" and winter == [true, true, false] and sound._voice == &"snow", "A field in winter sounds of snow")
	var stream: AudioStreamWAV = sound.make(&"rustle")
	_check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.data.size() < 65536, "The rustle loop is short")
	_world.request_free_drive_stop()
	_check(not sound.rustle.playing, "Leaving the vehicle ends the rustle")
	_world.set_process(true)


func _driving_sounds() -> void:
	var car := await _assist_world([PackedVector2Array([Vector2(100, 400), Vector2(1500, 400)])], Main.RoadKind.TRUCK)
	_world.request_free_drive_assist(false)
	var drive = _world._free_drive
	var sound = _world._free_drive_audio
	_world.set_process(false)
	drive.gas_held = true
	drive.step(1.0 / 60.0)
	sound.update(drive, 1.0 / 60.0, true)
	sound._collect(true)
	var tick := func(count: int, audible := true):
		for i in count:
			drive.step(1.0 / 60.0)
			sound.update(drive, 1.0 / 60.0, audible)
	tick.call(60)
	_check(sound.is_running() and sound.engine.playing and sound.surface.playing, "Driving hums and rustles")
	_check([sound.engine, sound.surface, sound.one_shot].all(func(player): return player.bus == &"SFX") and maxf(sound.engine.volume_db, sound.surface.volume_db) < -10.0, "Every driving sound is quiet and obeys the sound effects")
	var streams: Array = [sound.engine.stream, sound.surface.stream]
	tick.call(1, false)
	_check(not sound.is_running() and not sound.engine.playing and not sound.surface.playing, "A pause or the background is silence at once")
	tick.call(60)
	_check(sound.engine.playing and sound.engine.stream == streams[0] and sound.surface.stream == streams[1], "Afterwards the same finished sounds go on")
	var bus := AudioServer.get_bus_index(&"SFX")
	var muted := AudioServer.is_bus_mute(bus)
	AudioServer.set_bus_mute(bus, true)
	tick.call(1)
	_check(not sound.is_running(), "Muted sound effects do not even play")
	AudioServer.set_bus_mute(bus, muted)
	# Zvuky jízdy in Zvuk: off silences the driven vehicle at once, horns stay.
	tick.call(60)
	var was_on: bool = _world._audio.values.drive_sounds_enabled
	_world._open_audio_settings()
	_world._audio_panel.press("drive_sounds_toggle")
	_check(not sound.is_running() and [sound.engine, sound.surface, sound.one_shot].all(func(player): return not player.playing), "Turning Zvuky jízdy off mid-drive is silence at once")
	_world._audio_panel.close()
	drive.gas_held = true
	for i in 30: _world._process(1.0 / 60.0)
	_check(drive.active and drive.drive_speed > 0.0 and not sound.is_running() and not sound.engine.playing and not sound.surface.playing, "Driving on stays silent while Zvuky jízdy are off")
	car._horn.stop()
	car.honk()
	var rails := Main.Track.new()
	rails.add_point(Vector2(100, 800))
	rails.add_point(Vector2(700, 800))
	rails.finalize()
	_world._track_layer.add_child(rails)
	var train = Main.Train.new()
	train.network = _world._network
	train.setup(rails, Color.RED, 0)
	_world._train_layer.add_child(train)
	train.set_process(false)
	train.honk()
	_check(car._horn.playing and train._horn.playing and car._horn.bus == &"SFX" and train._horn.bus == &"SFX" and not AudioServer.is_bus_mute(bus), "Car horns and train whistles still sound with Zvuky jízdy off")
	car._horn.stop()
	train.free()
	rails.free()
	_world._open_audio_settings()
	_world._audio_panel.press("drive_sounds_toggle")
	_world._audio_panel.close()
	_world._process(1.0 / 60.0)
	_check(was_on and sound.is_running(), "Turning Zvuky jízdy on again lets the drive be heard")
	_place_driven(drive, Vector2(700, 900), 0.0)
	drive.gas_held = false
	drive.brake_held = true
	tick.call(120)
	drive.brake_held = false
	tick.call(5)
	drive.reverse_held = true
	var before: int = sound.shots
	tick.call(240)
	_check(drive.drive_speed < -2.0 and sound.last_shot == &"chime" and sound.shots > before, "A backing truck chimes")
	drive.reverse_held = false
	tick.call(400)
	_check(drive.drive_speed == 0.0 and not sound.engine.playing and not sound.surface.playing and sound.is_running(), "A vehicle left standing falls quiet")
	# Stopped in the middle of a change of ground: the old voice must not start again.
	sound._voice = &"grass"
	sound._surface_db = -54.5
	car.surface_kind = &"asphalt"
	sound._step_surface(drive, 1.0 / 60.0)
	_check(not sound.surface.playing and sound._surface_db == sound.SILENT_DB, "A ground faded out while stopping stays silent")
	car.surface_kind = &"moon"
	sound._step_surface(drive, 1.0 / 60.0)
	_check(sound._voice == &"asphalt" and sound.make(&"moon") == null and sound.horn("car") == null and sound.horn("moon") == null, "Unknown grounds, sounds and vehicles are harmless")
	sound._streams.erase(&"chime")
	sound._prepare(Main.RoadKind.TRUCK)
	var made := false
	for i in 500:
		made = WorkerThreadPool.is_task_completed(sound._task)
		if made: break
		OS.delay_msec(10)
	sound.update(drive, 1.0 / 60.0, false)
	_check(made and sound._task == -1 and sound._streams.has(&"chime"), "Sounds finished during a pause are taken over at once")
	drive.gas_held = true
	tick.call(60)
	_check(sound.engine.pitch_scale >= 0.5 and sound.engine.pitch_scale <= 1.8, "The engine note stays in its range")
	_world.request_free_drive_stop()
	_check(not sound.is_running() and not sound.engine.playing, "Leaving the vehicle ends its sounds")
	sound.update(drive, 1.0 / 60.0, true)
	_check(not sound.is_running(), "Without a driven vehicle nothing sounds")
	for name in ["engine_car", "engine_bus", "engine_" + Main.RoadKind.TRUCK, "asphalt", "grass", "dirt", "snow"]:
		var stream: AudioStreamWAV = sound.make(name)
		_check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.data.size() < 65536 and stream.mix_rate == 22050, "The %s loop is short" % name)
	_world.set_process(true)


## A crossroads-like world for a lift: a road from left to right with a side road down from
## its middle, a playground by the side road, a figure standing by the first half and the
## driven car at the left end.
func _lift_world(kind := "car", with_place := true) -> Dictionary:
	var car := await _assist_world([PackedVector2Array([Vector2(100, 400), Vector2(2100, 400)]), PackedVector2Array([Vector2(1100, 400), Vector2(1100, 1500)])], kind)
	_world.request_free_drive_assist(false)
	_world.set_process(false)
	_world._lifts.rng.seed = 7
	var place: Node2D = null
	if with_place: place = _lift_place(Main.Playground.new(), Vector2(1300, 1000))
	var figure := _standing_person(_world._cargo_layer, Vector2(700, 460))
	return {"car": car, "place": place, "figure": figure}


func _lift_place(place: Node2D, at: Vector2) -> Node2D:
	place.world = _world
	place.position = at
	_world.add_child(place)
	_world._features.append(place)
	return place


## Frames of driving as Main runs them, with the walks of the figures.
func _lift_steps(seconds: float) -> void:
	for i in roundi(seconds * 30.0):
		if _world.is_free_drive_active(): _world._free_drive.step(1.0 / 30.0)
		_world._lifts.step(1.0 / 30.0)
		Support.advance_animations(self, 1.0 / 30.0)


## Loads into a new world, as the game does.
func _lift_load(saved: Dictionary) -> void:
	await _fresh()
	for node in [_world, _world._traffic, _world._helpers]: node.set_process(false)
	preload("res://scripts/world_store.gd").restore(_world, saved)


## Lets the next invitation come now.
func _lift_invite() -> void:
	_world._lifts.step(0.001)
	_world._lifts._quiet = 0.0
	_lift_steps(1.0)


func _lift_stop_in_circle() -> void:
	_place_driven(_world._free_drive, _world.world_state.lift_circle.position + Vector2(10, 12), 0.0)


## Boards the figure of `_lift_world`, so that the ride can be checked.
func _lift_board() -> void:
	_lift_invite()
	_lift_stop_in_circle()
	_lift_steps(3.0)
	_check(_world._lifts.passenger != null, "Lift fixture: the figure rides along")


func _lift_invitation() -> void:
	var scene := await _lift_world()
	var lifts = _world._lifts
	var state = _world.world_state
	var figure = scene.figure
	_lift_steps(lifts.FIRST_SECONDS - 1.0)
	_check(lifts.waiting == null and state.lift_circle == null and lifts._way.searches == 0, "Nobody asks for a lift right after the start, and nothing is searched")
	_lift_steps(3.0)
	_check(lifts.waiting == figure and figure.wish == "car>playground", "Then the figure by the road wishes to go by car to the playground (%s)" % figure.wish)
	var circle = state.lift_circle
	_check(circle != null and not circle.goal and absf(circle.position.y - 400.0) < 0.1 and circle.position.distance_to(Vector2(700, 400)) < 30.0, "The amber circle lies on the road beside it")
	_check(figure.wave_left > 0.0 and state.lift_way == null and state.lift_passenger == null, "It waves; there is no arrow and no portrait yet")
	_world._refresh_wishes()
	_check(figure.wish == "car>playground" and not _world._walks._can_start(figure), "It keeps the wish and does not walk away")
	_check(lifts._way.searches == 1, "One search of the roads was enough (%d)" % lifts._way.searches)
	# Driving slowly through the circle, or standing beside it, takes nobody.
	_place_driven(_world._free_drive, circle.position + Vector2(-30, 12), 0.0)
	_world._free_drive.drive_speed = 40.0
	_world._free_drive.gas_held = true
	_lift_steps(0.8)
	_world._free_drive.gas_held = false
	_check(lifts.waiting == figure and not lifts.boarding, "A car driving through does not take it")
	_place_driven(_world._free_drive, circle.position + Vector2(130, 12), 0.0)
	_lift_steps(1.5)
	_check(lifts.waiting == figure and not lifts.boarding and figure.position.distance_to(Vector2(700, 460)) < 0.1, "Nor one standing outside the circle")
	# The car leaves while the figure comes to it.
	_lift_stop_in_circle()
	_lift_steps(0.25)
	_check(lifts.boarding and figure.is_moving(), "In the circle the figure comes to the standing car")
	var store := preload("res://scripts/world_store.gd")
	_check(Vector2(store.capture(_world).cargo[0].position[0], store.capture(_world).cargo[0].position[1]).distance_to(Vector2(700, 460)) < 0.1, "A save made meanwhile leaves it by the road")
	_world._free_drive.gas_held = true
	_lift_steps(1.5)
	_world._free_drive.gas_held = false
	_check(lifts.waiting == figure and figure.get_parent() == _world._cargo_layer and figure.position.distance_to(Vector2(700, 460)) < 1.0, "When the car drives off it goes back and waits on")
	# Nobody takes it: quiet again, without any sign of a loss.
	_place_driven(_world._free_drive, Vector2(1500, 413), 0.0)
	_lift_steps(lifts.INVITE_SECONDS + 1.0)
	_check(lifts.waiting == null and state.lift_circle == null and lifts._quiet > 30.0 and not figure.wish.begins_with("car"), "An invitation nobody took ends and a longer quiet follows")
	_world._refresh_wishes()
	_check(figure.wish == "playground" and _world._walks._can_start(figure), "The figure lives on as before (%s)" % figure.wish)
	# Who never asks.
	for kind in ["bus", Main.RoadKind.TRUCK]:
		await _lift_world(kind)
		_lift_invite()
		_lift_steps(8.0)
		_check(_world._lifts.waiting == null and _world._lifts._way.searches == 0, "Nobody asks a %s for a lift" % kind)
	await _lift_world("car", false)
	_lift_place(Main.Playground.new(), Vector2(1300, 2600))
	_world._roads.replace(_world._roads.paths + [PackedVector2Array([Vector2(1100, 2300), Vector2(1100, 3200)])])
	_world._roads.prepare_network()
	_lift_invite()
	_lift_steps(8.0)
	_check(_world._lifts.waiting == null and _world._lifts._way.searches >= 1, "Without a goal the roads lead to nobody asks")
	scene = await _lift_world("car", false)
	_lift_place(Main.Playground.new(), Vector2(700, 160))
	_lift_invite()
	_lift_steps(8.0)
	_check(_world._lifts.waiting == null, "Nor for a goal just across the road")
	scene = await _lift_world()
	for seat in scene.car.seats:
		var rider := _standing_person(seat, Vector2.ZERO)
		seat.load_item = rider
	_lift_invite()
	_check(_world._lifts.waiting == null and _world._lifts.passenger != null, "A full car is not asked; who sits in it already rides along")


func _lift_ride() -> void:
	var scene := await _lift_world()
	var lifts = _world._lifts
	var state = _world.world_state
	var figure = scene.figure
	var car: Node2D = scene.car
	var steps: int = _world._history.size()
	_lift_board()
	_check(figure.get_parent() in car.seats and figure.get_parent().load_item == figure and lifts.passenger == figure, "The figure sits in a free seat")
	_check(state.lift_passenger != null and state.lift_passenger.kind == "person" and state.lift_passenger.goal == "playground", "The portrait shows it and its goal")
	_check(state.lift_circle != null and state.lift_circle.goal and absf(state.lift_circle.position.x - 1100.0) < 0.1, "A green circle lies by the playground (%s)" % str(state.lift_circle.position))
	_check(state.lift_way != null and _world.is_free_drive_active() and _world._history.size() == steps, "The arrow shows the way; the drive goes on without an undo step")
	# A stop anywhere else, like before a red light.
	_place_driven(_world._free_drive, Vector2(1040, 413), 0.0)
	_lift_steps(6.0)
	_check(lifts.passenger == figure, "It never gets out at just any stop")
	_place_driven(_world._free_drive, state.lift_circle.position + Vector2(-12, -45), PI * 0.5)
	_world._free_drive.drive_speed = 60.0
	_world._free_drive.gas_held = true
	_lift_steps(0.5)
	_world._free_drive.gas_held = false
	_check(lifts.passenger == figure, "Nor while the car drives through the circle")
	_lift_stop_in_circle()
	_lift_steps(0.6)
	_check(lifts.passenger == null and figure.get_parent() == _world._cargo_layer and car.seats.all(func(seat): return seat.load_item == null), "Standing in the green circle lets it out")
	_check(state.lift_way == null and state.lift_circle == null and state.lift_passenger == null, "The arrow, the circle and the portrait are gone")
	_lift_steps(8.0)
	_check(figure.get_parent() == scene.place and not figure.play_slot.is_empty(), "And it goes in through the gate to play (%s)" % figure.play_slot)
	_check(_world.is_free_drive_active() and _world._history.size() == steps, "Its arrival does not end the drive")
	_check(lifts._quiet > 30.0, "A longer quiet follows")
	# Every kind of goal lets the figure go on by the rules of that place.
	for kind in ["garden", "cottage", "bus_stop", "station"]:
		scene = await _lift_world("car", false)
		figure = scene.figure
		var place: Node2D
		if kind == "bus_stop":
			_world._roads.replace(_world._roads.paths + [PackedVector2Array([Vector2(1100, 1500), Vector2(1100, 2500)])])
			_world._roads.prepare_network()
			place = _placed_stop(Vector2(1140, 1300))
			_placed_stop(Vector2(1140, 2200))
			_junction_car(1, 700.0, 1, "bus")
			_world._assign_flags()
		elif kind == "station":
			# A train that calls at two stations; the nearer platform is by the side road.
			_world.request_free_drive_stop(false)
			_tool(Action.TRACK)
			_stroke([Vector2(1160, 1150), Vector2(2250, 1150)])
			for x in [1300, 2050]:
				_tool(Action.STATION)
				_stroke([Vector2(x, 1250)])
			_tool(Action.TRAIN)
			_tap_world(Vector2(1700, 1150))
			_tool(Action.HAND)
			_world._assign_flags()
			place = _world._all_stations()[0]
			_check(_world.riding_stations().size() == 2, "Lift fixture: a train calls at two stations (%d)" % _world.riding_stations().size())
			_check(_world.request_free_drive_start(scene.car.get_instance_id()), "Lift fixture: the drive goes on")
		elif kind == "garden": place = _lift_place(Main.Garden.new(), Vector2(1300, 1000))
		else:
			place = Main.RailFeature.new()
			place.kind = kind
			_lift_place(place, Vector2(1240, 1000))
		_current_scenario = "_lift_ride " + kind
		_lift_board()
		lifts = _world._lifts
		if lifts.passenger == null: continue
		var goal: Node2D = lifts.goal
		_lift_stop_in_circle()
		_lift_steps(9.0)
		_check(figure.get_parent() == goal and (kind in ["bus_stop", "station"] or goal == place) and _world.is_free_drive_active(), "The lift to the %s ends there (%s)" % [kind, str(figure.get_parent())])
		_check(figure.inside() == (kind == "cottage"), "Who went home is inside, nobody else")
		if kind == "station":
			_check(goal.platform_hit_test(figure.global_position), "It waits on the platform")


func _lift_out() -> void:
	var scene := await _lift_world()
	var figure = scene.figure
	var drive := _world._free_drive
	_lift_board()
	drive.drive_speed = 60.0
	_check(not _world.request_passenger_out() and _world._lifts.passenger == figure, "A tap on the portrait of a driving car: it stays seated")
	_place_driven(drive, Vector2(1100, 413), 0.0)
	_check(not _world.request_passenger_out() and figure.react_time > 0.0, "Nor on a junction, only a friendly answer")
	_place_driven(drive, Vector2(1700, 413), 0.0)
	_world.set_simulation_paused(true)
	_check(not _world.request_passenger_out() and _world._lifts.passenger == figure, "Nor during a pause")
	_world.set_simulation_paused(false)
	_check(_world.request_passenger_out() and _world._lifts.passenger == null, "By a safe roadside it gets out")
	_lift_steps(3.0)
	_check(figure.get_parent() == _world._cargo_layer and not _world._roads.near_road(figure.global_position) and figure.global_position.distance_to(Vector2(1700, 413)) < 130.0, "Beside the road (%s)" % str(figure.global_position))
	_check(_world.is_free_drive_active() and _world.world_state.lift_way == null, "The drive goes on without an arrow")
	_world._refresh_wishes()
	_check(figure.wish == "playground", "And it wishes as before")
	# In the meadow too; never into water.
	scene = await _lift_world()
	_lift_board()
	drive = _world._free_drive
	_place_driven(drive, Vector2(1700, 700), 0.0)
	_check(_world.request_passenger_out(), "In the meadow it gets out as well")
	scene = await _lift_world()
	_lift_board()
	drive = _world._free_drive
	_world._streams.replace([PackedVector2Array([Vector2(1700, 150), Vector2(1700, 650)])])
	drive.invalidate_obstacles()
	drive.ensure_obstacles(true)
	_place_driven(drive, Vector2(1700, 413), 0.0)
	drive.support = drive.obstacles.bridges.support_at(Vector2(1700, 413))
	_check(drive.support != null and not _world.request_passenger_out() and _world._lifts.passenger == scene.figure and scene.figure.get_parent() in scene.car.seats, "On a bridge there is no safe place: it stays seated")


func _lift_release() -> void:
	var releases := {
		"the end of the drive": func(scene): _world.request_free_drive_stop(false),
		"another vehicle": func(scene):
			var other := _junction_car(0, 1500.0, 1)
			_world.request_free_drive_start(other.get_instance_id()),
		"an edit": func(scene): _world._capture_history_state(),
		"a reset": func(scene): _world._reset_world(),
		"the finger": func(scene):
			_world._capture_history_state()
			scene.figure.lift()
			_world._dragged_cargo = scene.figure,
		"its removal": func(scene):
			_world._cargo.erase(scene.figure)
			scene.figure.queue_free(),
		"a new road network": func(scene):
			_world._roads.replace([_world._roads.paths[0]])
			_world._roads.prepare_network(),
	}
	for label in releases:
		for boarding in [false, true]:
			var scene := await _lift_world()
			_lift_invite()
			_check(_world._lifts.waiting == scene.figure, "Release fixture: the figure waits")
			if boarding:
				_lift_stop_in_circle()
				_lift_steps(0.25)
				_check(_world._lifts.boarding, "Release fixture: it is on its way to the car")
			releases[label].call(scene)
			_world._lifts.step(1.0 / 30.0)
			_check(_world._lifts.waiting == null and _world.world_state.lift_circle == null and not _world._lifts.boarding, "%s releases the waiting figure (boarding %s)" % [label.capitalize(), boarding])
			_world._dragged_cargo = null
			if label in ["the end of the drive", "another vehicle", "an edit"]:
				_lift_steps(3.0)
				_check(scene.figure.position.distance_to(Vector2(700, 460)) < 1.0 and not scene.figure.wish.begins_with("car"), "It stands where it stood")
	# Picking a season is an edit, and that ends the drive; one that comes by itself does not.
	var scene := await _lift_world()
	_lift_invite()
	_world._set_season("winter")
	_check(not _world.is_free_drive_active() and _world._lifts.waiting == null and _world.world_state.lift_circle == null, "A season picked by the child ends the drive and the invitation with it")
	scene = await _lift_world()
	_world._set_season_auto(true)
	_check(_world.request_free_drive_start(scene.car.get_instance_id()), "The drive starts again after the season switch")
	_lift_invite()
	var season: String = _world._season
	_world.advance_season_cycle(_world.season_auto_interval_seconds())
	_lift_steps(0.5)
	_check(_world._season != season and _world.is_free_drive_active() and _world._lifts.waiting == scene.figure and _world.world_state.lift_circle != null, "A season that changes by itself lets the drive and the invitation go on")
	# The pause: the walk to the car is held, and the circle stays.
	scene = await _lift_world()
	_lift_invite()
	_lift_stop_in_circle()
	_lift_steps(0.25)
	_world.set_simulation_paused(true)
	var at: Vector2 = scene.figure.position
	Support.advance_animations(self, 1.0)
	_check(scene.figure.position == at and _world._lifts.boarding and _world.world_state.lift_circle != null, "A pause holds the figure on its way to the car")
	_world.set_simulation_paused(false)
	_lift_steps(3.0)
	_check(_world._lifts.passenger == scene.figure, "And play lets it finish")
	# The goal goes away under way.
	_world._features.erase(scene.place)
	scene.place.queue_free()
	_lift_steps(1.5)
	_check(_world._lifts.passenger == scene.figure and _world._lifts.goal == null and _world.world_state.lift_way == null and _world.world_state.lift_passenger.goal == "", "Without its goal the passenger just rides along")
	var garden := _lift_place(Main.Garden.new(), Vector2(1300, 1000))
	_place_driven(_world._free_drive, Vector2(400, 413), 0.0)
	_lift_steps(8.0)
	_check(_world._lifts.goal == garden and _world.world_state.lift_passenger.goal == "garden", "Until there is another one")


func _lift_way() -> void:
	var scene := await _lift_world()
	_lift_board()
	var lifts = _world._lifts
	var drive := _world._free_drive
	var state = _world.world_state
	var searches: int = lifts._way.searches
	var heading := func(at: Vector2, angle: float) -> float:
		_place_driven(drive, at, angle)
		_lift_steps(0.2)
		return state.lift_way.heading
	_check(absf(heading.call(Vector2(750, 413), 0.0)) < 0.02, "Far from the junction the arrow points along the road")
	_check(heading.call(Vector2(980, 413), 0.0) > 0.45, "It turns towards the side road in good time (%.2f at 120 units)" % heading.call(Vector2(980, 413), 0.0))
	_check(heading.call(Vector2(1040, 413), 0.0) > 1.0, "And more so near the junction (%.2f)" % heading.call(Vector2(1040, 413), 0.0))
	_check(absf(heading.call(Vector2(1087, 600), PI * 0.5) - PI * 0.5) < 0.02, "Down the side road it points along it again")
	_check(absf(absf(heading.call(Vector2(1500, 413), 0.0)) - PI) < 0.02, "After driving past, it calmly shows the way back")
	_check(absf(absf(heading.call(Vector2(1500, 387), PI)) - PI) < 0.02, "And keeps to it once the car has turned round")
	var goal: Vector2 = state.lift_circle.position
	var meadow := Vector2(1700, 800)
	_check(absf(angle_difference(heading.call(meadow, 2.0), (goal - meadow).angle())) < 0.02, "In the meadow it points straight at the goal")
	_check(state.lift_way.distance > 500.0 and lifts._way.searches == searches, "All that without another search (%d)" % (lifts._way.searches - searches))
	heading.call(goal + Vector2(-13, -80), PI * 0.5)
	_check(state.lift_way.distance < 90.0 and lifts.passenger != null, "Near the circle it knows how near it is")
	# A longer way round is taken only when there is no other: the shorter of two ways.
	_world._roads.replace(_world._roads.paths + [PackedVector2Array([Vector2(300, 400), Vector2(300, 1450), Vector2(1100, 1450)])])
	_world._roads.prepare_network()
	_place_driven(drive, Vector2(420, 413), 0.0)
	_lift_steps(1.5)
	_check(lifts._way.searches == searches + 1 and absf(state.lift_way.heading) < 0.02, "A changed network is searched once, and the shorter way is shown")


## Ways that have to be driven round: turning on the road is possible only where the car is.
func _lift_ways_round() -> void:
	var ring := func(middle: Vector2, radius: float, from: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in 25: points.append(middle + Vector2.from_angle(from + TAU * (i % 24) / 24.0) * radius)
		return points
	var straight := PackedVector2Array([Vector2(100, 400), Vector2(1100, 400)])
	var way = preload("res://scripts/road_way.gd").new()
	var look := func(paths: Array, goal: float, at: float, heading: Vector2) -> Vector2:
		_world._roads.replace(paths)
		_world._roads.prepare_network()
		way.search(_world._roads.network, 0, goal)
		return way.ahead(0, at, heading, 50.0)
	await _fresh()
	_world._traffic.set_process(false)
	_check(look.call([straight], 100.0, 900.0, Vector2.RIGHT).x < -5.0 and is_equal_approx(way.distance_at(0, 900.0), 800.0), "Before the end of a road with the goal behind, the arrow points back")
	_check(look.call([straight], 900.0, 100.0, Vector2.LEFT).x > 5.0, "So it does at the other end")
	var spur := PackedVector2Array([Vector2(1100, 400), Vector2(1100, 440)])
	_check(look.call([straight, spur], 100.0, 940.0, Vector2.RIGHT).x < -5.0, "And with another dead end behind the bend")
	# Round the loop: 60 + 176 + 900 is less than turning (300) and 840 back.
	_check(look.call([straight, ring.call(Vector2(1128, 400), 28.0, PI)], 100.0, 940.0, Vector2.RIGHT).x > 5.0, "Round a small loop at the end of the road going on is right")
	_check(look.call([straight, ring.call(Vector2(1300, 400), 200.0, PI)], 100.0, 940.0, Vector2.RIGHT).x < -5.0, "Round a big one it is not")
	# A road that is one closed loop: over its seam in both directions.
	var loop: PackedVector2Array = ring.call(Vector2(900, 700), 300.0, 0.0)
	look.call([loop], 100.0, 500.0, Vector2.RIGHT)
	var network = _world._roads.network
	var length: float = network.curves[0].get_baked_length()
	_check(network.edges.size() == 1 and network.edges[0].from == network.edges[0].to, "Loop fixture: one edge that begins where it ends")
	for forwards in [true, false]:
		var at := length - 100.0 if forwards else 100.0
		var goal := 100.0 if forwards else length - 100.0
		var along: Vector2 = network.curves[0].sample_baked_with_rotation(at).x * (1.0 if forwards else -1.0)
		var shown: Vector2 = look.call([loop], goal, at, along)
		_check(shown.dot(along) > 5.0 and absf(way.distance_at(0, at) - 200.0) < 1.0, "Over the seam of a loop the shorter way is found (forwards %s, %.0f)" % [forwards, way.distance_at(0, at)])
		# Just before the seam the arrow already looks past it.
		at = length - 31.0 if forwards else 31.0
		along = network.curves[0].sample_baked_with_rotation(at).x * (1.0 if forwards else -1.0)
		_check(look.call([loop], goal, at, along).dot(along) > 10.0, "The way goes on past the seam (forwards %s)" % forwards)


## Somebody else takes the last place at the goal while the figure waits for the car.
func _lift_taken_goal() -> void:
	for moment in ["waiting", "at the car's stop", "on its way to the car"]:
		var scene := await _lift_world("car", false)
		var place := Main.RailFeature.new()
		place.kind = "cottage"
		_lift_place(place, Vector2(1240, 1000))
		_lift_invite()
		var lifts = _world._lifts
		_check(lifts.waiting == scene.figure and scene.figure.wish == "car>house", "Lift fixture: the figure wishes for the house (%s)" % scene.figure.wish)
		if moment != "waiting":
			lifts._goal_clock = 10.0  # Not the look of every second.
			_lift_stop_in_circle()
			lifts._stood = 0.0
			_lift_steps(0.25 if moment == "at the car's stop" else 0.5)
			lifts._goal_clock = 10.0
			_check(lifts.boarding == (moment == "on its way to the car") and lifts.waiting == scene.figure, "Lift fixture: the car stands in the circle, the figure is %s" % moment)
		var other := _standing_person(_world._cargo_layer, Vector2(1700, 900))
		place.enter(other, false)
		_check(place.resident() == other, "Lift fixture: somebody lives there now")
		var searches: int = lifts._way.searches
		_lift_steps(1.2 if moment == "waiting" else 0.2 if moment == "at the car's stop" else 3.0)
		_check(lifts.waiting == null and lifts.passenger == null and not lifts.boarding and _world.world_state.lift_circle == null, "The invitation ends when its goal is taken (%s)" % moment)
		_check(lifts._quiet > 30.0 and lifts._way.searches == searches and _world.is_free_drive_active(), "Quietly, without looking for another goal")
		_lift_steps(3.0)
		_check(scene.figure.get_parent() == _world._cargo_layer and scene.figure.position.distance_to(Vector2(700, 460)) < 1.0 and not scene.figure.wish.begins_with("car"), "The figure lives on where it stood")


## Undo and Redo put whole worlds back; an arrival during a drive makes no step of its own,
## but nobody may be lost, doubled or hold two places after them.
func _lift_undo() -> void:
	for kind in ["playground", "cottage"]:
		var scene := await _lift_world("car", kind == "playground")
		var place: Node2D = scene.place
		if place == null:
			place = Main.RailFeature.new()
			place.kind = kind
			_lift_place(place, Vector2(1240, 1000))
		var figure = scene.figure
		_world.record_object_history = true
		_world._action_before = _world._capture_history_state()
		var lamp := Main.Lamp.new()
		_lift_place(lamp, Vector2(300, 700))
		_world._commit_object_action()
		_world._action_before = {}
		var steps: int = _world._history.size()
		_check(steps == 1 and _world.request_free_drive_start(scene.car.get_instance_id()), "Undo fixture: a lamp is placed and the car driven")
		var whole := func(label: String) -> void:
			var here := _world.find_children("*", "Node2D", true, false).filter(func(node): return "character_kind" in node and not node.character_kind.is_empty() and not node.is_queued_for_deletion())
			_check(_world._cargo == [figure] and here == [figure], "%s: exactly one figure (%s)" % [label, kind])
			var parent = figure.get_parent()
			_check(parent == _world._cargo_layer or parent in _world._features or parent in scene.car.seats, "%s: it is somewhere real" % label)
			_check(figure.play_slot.is_empty() == (parent != place) and (figure.play_slot == Main.Cargo.HOME) == (parent == place and kind == "cottage"), "%s: its place to play belongs to where it is" % label)
			_check(figure.visible != figure.inside(), "%s: only who is at home is hidden" % label)
			for seat in scene.car.seats: _check((seat.load_item == figure) == (parent == seat) and (seat.load_item == null or parent == seat), "%s: no ghost in a seat" % label)
			var other := _standing_person(_world._cargo_layer, Vector2(1900, 900))
			var taken := _world.play_spots(other, []).filter(func(spot): return not spot.free).map(func(spot): return spot.slot)
			_check(taken == ([figure.play_slot] if parent == place and kind == "playground" else []), "%s: no place is held by a ghost (%s)" % [label, str(taken)])
			if kind == "cottage": _check(place.resident() == (figure if parent == place else null), "%s: the house knows who is at home" % label)
			_world._cargo.erase(other)
			other.free()
		_lift_board()
		_lift_stop_in_circle()
		_lift_steps(9.0)
		_check(figure.get_parent() == place and _world.is_free_drive_active() and _world._history.size() == steps, "Undo fixture: it arrived by itself during the drive")
		whole.call("After the arrival")
		for repeat in 2:
			_world._undo_last_track()
			_check(lamp not in _world._features and not _world.is_free_drive_active(), "Undo takes the lamp back")
			whole.call("After Undo")
			_world._redo_last_action()
			_check(lamp in _world._features, "Redo returns it")
			whole.call("After Redo")
		# The same in the middle of a ride.
		_check(_world.request_free_drive_start(scene.car.get_instance_id()), "The car can be driven again")
		_lift_invite()
		if _world._lifts.waiting == figure:
			_lift_stop_in_circle()
			_lift_steps(3.0)
			_check(_world._lifts.passenger == figure, "Undo fixture: it rides again")
			whole.call("During a ride")
			_world._undo_last_track()
			whole.call("After Undo during a ride")
			_world._redo_last_action()
			whole.call("After Redo during a ride")
		else: _check(false, "Undo fixture: it asks for a lift again")
		_world.record_object_history = false


## A save made in the moment the figure gets out of the car.
func _lift_saving_out() -> void:
	var store := preload("res://scripts/world_store.gd")
	for at_goal in [true, false]:
		var scene := await _lift_world()
		_lift_board()
		if at_goal:
			_lift_stop_in_circle()
			for i in 60:
				_lift_steps(1.0 / 30.0)
				if _world._lifts.passenger == null: break
		else:
			_place_driven(_world._free_drive, Vector2(1700, 413), 0.0)
			_check(_world.request_passenger_out(), "A tap lets it out")
		_lift_steps(0.1)
		var label := "At the goal" if at_goal else "By a tap"
		_check(_world._lifts.passenger == null and scene.figure.is_moving(), "%s: it is just getting out" % label)
		var saved: Dictionary = JSON.parse_string(JSON.stringify(store.capture(_world)))
		_check(int(saved.version) == store.VERSION and saved.cargo.size() == 1 and not str(saved).contains("lift"), "%s: saved once, without a new field" % label)
		_world.request_free_drive_stop(false)
		await _lift_load(saved)
		_check(_world._cargo.size() == 1 and _world._cars.size() == 1 and _world._cars[0].seats.all(func(seat): return seat.load_item == null), "%s: loaded once, outside the car" % label)
		var figure = _world._cargo[0]
		_check(figure.get_parent() == _world._cargo_layer and figure.visible, "%s: it stands on the ground" % label)
		Support.advance_animations(self, 12.0)
		if at_goal: _check(figure.get_parent() == _world._features[0] and not figure.play_slot.is_empty(), "%s: the loaded figure goes on to play (%s)" % [label, str(figure.global_position)])
		else: _check(not _world._roads.near_road(figure.global_position) and figure.global_position.distance_to(Vector2(1700, 413)) < 130.0, "%s: the loaded figure stands beside the road (%s)" % [label, str(figure.global_position)])


func _lift_saving() -> void:
	var scene := await _lift_world()
	var store := preload("res://scripts/world_store.gd")
	_lift_invite()
	var waiting := str(store.capture(_world))
	_check(not waiting.contains("lift") and not waiting.contains("car>"), "An invitation is not saved")
	_lift_stop_in_circle()
	_lift_steps(3.0)
	# The end of the drive: the passenger stays seated, without a circle and an arrow.
	var goal: Node2D = _world._lifts.goal
	_place_driven(_world._free_drive, Vector2(800, 413), 0.0)
	_world.request_free_drive_stop(false)
	_check(scene.figure.get_parent() in scene.car.seats and _world.world_state.lift_circle == null and _world.world_state.lift_way == null and _world.world_state.lift_passenger == null, "After the drive the passenger stays in its seat")
	_check(_world.request_free_drive_start(scene.car.get_instance_id()), "The child drives the car again")
	_lift_steps(0.3)
	_check(_world._lifts.passenger == scene.figure and _world._lifts.goal == goal and _world.world_state.lift_way != null, "And the ride goes on to the same goal")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(store.capture(_world)))
	_check(int(saved.version) == store.VERSION and not str(saved).contains("lift"), "A ride needs no saved field")
	_world.request_free_drive_stop(false)
	await _lift_load(saved)
	_check(_world._lifts.passenger == null and not _world.is_free_drive_active(), "Nobody drives a loaded world")
	var car: Node2D = _world._cars[0]
	_check(car.seats.any(func(seat): return seat.load_item != null), "The passenger sits in the loaded car")
	_check(_world.request_free_drive_start(car.get_instance_id()), "The loaded car can be driven")
	_place_driven(_world._free_drive, Vector2(500, 413), 0.0)
	_lift_steps(3.0)
	_check(_world._lifts.passenger != null and _world._lifts.goal != null and _world.world_state.lift_way != null, "It has a goal again")


## `_lift_world` after dark with an observatory as its only goal.
func _lift_tower_world(kind := "car", turn := 0.0) -> Dictionary:
	var scene := await _lift_world(kind, false)
	scene.place = _lift_place(Main.Observatory.new(), Vector2(1260, 1000))
	scene.place.rotation = turn
	_world._walks.set_process(false)
	_lift_phase(scene, "night")
	return scene


## Picking a phase of the day by hand ends the drive, so it starts again.
func _lift_phase(scene: Dictionary, phase: String) -> void:
	_world._set_day_phase(phase)
	if not _world.is_free_drive_active(): _check(_world.request_free_drive_start(scene.car.get_instance_id()), "Tower fixture: the car is driven")


func _lift_tower_ride() -> void:
	for turn in [0.0, PI * 0.5, PI]:
		for inside in [false, true]:
			var label := "%s, turned %d" % ["inside" if inside else "outside", roundi(rad_to_deg(turn))]
			var scene := await _lift_tower_world("car", turn)
			var lifts = _world._lifts
			var state = _world.world_state
			var gazing = _world._walks.gazing
			var figure = scene.figure
			var tower: Node2D = scene.place
			gazing.inside_share = 1.0 if inside else 0.0
			_lift_invite()
			_check(lifts.waiting == figure and figure.wish == "car>observatory", "The figure wishes to go by car to the observatory (%s, %s)" % [figure.wish, label])
			_lift_stop_in_circle()
			_lift_steps(3.0)
			_check(lifts.passenger == figure and lifts.goal == tower and state.lift_passenger.goal == "observatory", "It rides and the portrait shows the observatory (%s)" % label)
			if lifts.goal == null: continue
			_check(state.lift_way != null and state.lift_circle.goal and absf(state.lift_circle.position.x - 1100.0) < 0.1 and state.lift_circle.position.distance_to(tower.door_global()) < lifts.GOAL_REACH, "The arrow and the green circle lead to it (%s)" % label)
			# The day breaks by itself during the ride.
			_world._day_phase = "day"
			_lift_steps(2.5)
			_check(lifts.goal == tower, "Daybreak does not end the ride (%s)" % label)
			_lift_stop_in_circle()
			var through := false
			var asked := false
			for i in 360:
				_lift_steps(1.0 / 30.0)
				if lifts.passenger != null: continue
				if figure.get_parent() == _world._cargo_layer and tower.placement_footprint().has_point(tower.to_local(figure.global_position)) and tower.to_local(figure.global_position).y < tower.door_local().y - 1.0: through = true
				asked = asked or lifts._can_ask(figure)
			_check(not through and not asked, "It walks round the tower and nobody invites it meanwhile (%s)" % label)
			_check(figure.inside() and figure.get_parent() == tower and not figure.visible if inside else gazing.looking(figure), "The lift ends with the visit (%s, at %s)" % [label, str(tower.to_local(figure.global_position))])
			_check(_world.is_free_drive_active() and lifts._quiet > 30.0 and state.lift_circle == null and state.lift_passenger == null, "The drive goes on quietly (%s)" % label)
			if inside: continue
			gazing.step(gazing.LOOK_MAX + 1.0)
			_lift_steps(5.0)
			_check(figure.visible and figure.get_parent() == _world._cargo_layer and not gazing.holds(figure) and lifts._can_ask(figure), "After the visit it lives on as before (%s)" % label)
	# With its back to the road and no open ground round it, it is nobody's goal.
	await _lift_tower_world("car", -PI * 0.5)
	_lift_invite()
	_lift_steps(5.0)
	_check(_world._lifts.waiting == null and _world._lifts._way.searches >= 1, "Nobody is taken where the way would lead through the tower")
	for kind in ["bus", Main.RoadKind.TRUCK]:
		await _lift_tower_world(kind)
		_lift_invite()
		_lift_steps(5.0)
		_check(_world._lifts.waiting == null, "Nobody asks a %s for a lift to the observatory" % kind)


## After dark the observatories are one goal among the others, by day none.
func _lift_tower_choice() -> void:
	var scene := await _lift_world()
	_lift_place(Main.Garden.new(), Vector2(1700, 1000))
	var house := Main.RailFeature.new()
	house.kind = "cottage"
	_lift_place(house, Vector2(1240, 1400))
	for x in [1400, 1700, 2000]: _lift_place(Main.Observatory.new(), Vector2(x, 1400))
	var lifts = _world._lifts
	for phase in ["day", "evening", "night"]:
		_lift_phase(scene, phase)
		var first := {}
		var complete := true
		for i in 400:
			var places: Array = lifts._places(scene.figure, Vector2(700, 400))
			complete = complete and places.size() == (3 if phase == "day" else 6)
			var icon: String = lifts._icon_of(places[0])
			first[icon] = first.get(icon, 0) + 1
		var share: int = first.get("observatory", 0)
		_check(complete and (share == 0 if phase == "day" else share > 65 and share < 135), "Three observatories are drawn as often as one other goal (%s: %s)" % [phase, str(first)])
		_check(["playground", "garden", "house"].all(func(icon): return first.get(icon, 0) > 65), "The other goals keep their turn (%s)" % phase)
	# A figure the child puts into the car gets it as a goal after dark, and none by day.
	for phase in ["night", "day"]:
		scene = await _lift_tower_world()
		_lift_phase(scene, phase)
		var seat: Node2D = scene.car.seats[0]
		seat.load_item = scene.figure
		scene.figure.place(seat, Vector2.ZERO, false)
		_place_driven(_world._free_drive, Vector2(300, 413), 0.0)
		_lift_steps(7.0)
		_check(_world._lifts.passenger == scene.figure and _world._lifts.goal == (scene.place if phase == "night" else null), "Put in by hand it rides along, with the observatory as its goal only after dark (%s)" % phase)


## The observatory changes during the ride: another way there or none, and nobody is lost.
func _lift_tower_troubles() -> void:
	var fill := func(scene) -> void:
		for i in 8:
			var other := _standing_person(_world._cargo_layer, Vector2(1900, 800 + i * 40))
			var goals: Array = _world._walks.gazing.goals(other)
			if goals[0].slot != "enter": other.place(_world._cargo_layer, goals[0].point, false)
			_world._walks.gazing.take_dropped(other, goals[0])
		_lift_steps(0.6)
	var remove := func(scene) -> void:
		_world._walks.gazing.leave_behind(scene.place)
		_world._features.erase(scene.place)
		scene.place.queue_free()
		_world.world_state.notify_edited()
	var close_off := func(_scene) -> void:
		_world._streams.replace([PackedVector2Array([Vector2(1180, 600), Vector2(1180, 1480), Vector2(1700, 1480)])])
	var troubles := {
		"full": [fill, false],
		"deleted": [remove, false],
		"closed off": [close_off, false],
		"moved": [func(scene): scene.place.position = Vector2(1260, 1350), true],
		"moved out of reach": [func(scene): scene.place.position = Vector2(2000, 1350), false],
		"turned": [func(scene): scene.place.rotation = PI, true],
	}
	for label in troubles:
		for stopped in [false, true]:
			var scene := await _lift_tower_world()
			var lifts = _world._lifts
			_lift_board()
			# The child's edit ends the drive first; a change by itself does not.
			if stopped: _world.request_free_drive_stop(false)
			troubles[label][0].call(scene)
			if stopped: _check(_world.request_free_drive_start(scene.car.get_instance_id()), "Trouble fixture: the drive goes on")
			_lift_steps(1.5)
			var name := "%s (new drive %s)" % [label, stopped]
			_check(lifts.passenger == scene.figure and scene.figure.get_parent() in scene.car.seats, "It stays in its seat: %s" % name)
			if troubles[label][1]:
				_check(lifts.goal == scene.place and lifts.goal_circle.position.distance_to(scene.place.door_global()) < lifts.GOAL_REACH, "The way leads to where the observatory is now: %s" % name)
				_lift_stop_in_circle()
				_lift_steps(12.0)
				_check(_world._walks.gazing.looking(scene.figure) or scene.figure.inside(), "And the ride ends with the visit: %s" % name)
			else:
				_check(lifts.goal == null and _world.world_state.lift_way == null and _world.world_state.lift_circle == null and _world.world_state.lift_passenger.goal == "", "Without the goal it just rides along: %s" % name)
				_place_driven(_world._free_drive, Vector2(1700, 413), 0.0)
				_check(_world.request_passenger_out(), "And gets out on a tap: %s" % name)
				_lift_steps(3.0)
				_check(scene.figure.get_parent() == _world._cargo_layer and scene.figure.visible, "It stands by the road: %s" % name)
	# The last places are taken, or the tower goes, while it walks there from the car.
	for label in ["full", "deleted"]:
		var scene := await _lift_tower_world()
		_lift_board()
		_lift_stop_in_circle()
		for i in 60:
			_lift_steps(1.0 / 30.0)
			if _world._lifts.passenger == null: break
		_check(_world._walks.gazing.heading(scene.figure), "Trouble fixture: it walks to the observatory")
		if label == "full":
			for i in 7:
				var other := _standing_person(_world._cargo_layer, Vector2(1900, 800 + i * 40))
				var goals: Array = _world._walks.gazing.goals(other)
				if goals[0].slot != "enter": other.place(_world._cargo_layer, goals[0].point, false)
				_world._walks.gazing.take_dropped(other, goals[0])
			_check(not _world._walks.gazing.can_visit(_standing_person(_world._cargo_layer, Vector2(1900, 1200))), "Its place counts as taken on the way")
		else: remove.call(scene)
		_lift_steps(12.0)
		var figure = scene.figure
		_check(figure.walk_goal.is_empty() and not figure.is_moving() and (_world._walks.gazing.looking(figure) or figure.inside() if label == "full" else figure.get_parent() == _world._cargo_layer and figure.visible), "On its way the observatory is %s: it still ends somewhere real" % label)


## Saving, loading, Undo and Redo during the ride and after it.
func _lift_tower_kept() -> void:
	var store := preload("res://scripts/world_store.gd")
	var scene := await _lift_tower_world()
	_lift_invite()
	var waiting := str(store.capture(_world))
	_check(not waiting.contains("lift") and not waiting.contains("car>"), "An invitation to the observatory is not saved")
	_lift_stop_in_circle()
	_lift_steps(3.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(store.capture(_world)))
	_check(int(saved.version) == store.VERSION and store.validate(saved) and not str(saved).contains("lift"), "A ride to the observatory needs no saved field")
	_world.request_free_drive_stop(false)
	await _lift_load(saved)
	var car: Node2D = _world._cars[0]
	_check(_world.request_free_drive_start(car.get_instance_id()), "The loaded car can be driven")
	_place_driven(_world._free_drive, Vector2(500, 413), 0.0)
	_lift_steps(3.0)
	_check(_world._lifts.passenger != null and _world._lifts.goal == _world._features[0] and _world.world_state.lift_passenger.goal == "observatory", "After loading it rides to the observatory again")
	# Saved while it walks from the car: along a footpath it goes on to the tower after loading; without
	# one it stands by the road, as on the way to a house.
	for footpath in [true, false]:
		scene = await _lift_tower_world()
		if footpath: _world._walkways.replace([PackedVector2Array([Vector2(1136, 900), Vector2(1136, 1180)])])
		_lift_board()
		_lift_stop_in_circle()
		for i in 60:
			_lift_steps(1.0 / 30.0)
			if _world._lifts.passenger == null: break
		_lift_steps(0.1)
		saved = JSON.parse_string(JSON.stringify(store.capture(_world)))
		_check(store.validate(saved) and saved.cargo.size() == 1, "Getting out is saved once")
		_world.request_free_drive_stop(false)
		await _lift_load(saved)
		_lift_steps(15.0)
		var loaded = _world._cargo[0]
		_check(_world._cargo.size() == 1 and _world._cars[0].seats.all(func(seat): return seat.load_item == null), "The loaded figure is there once, outside the car")
		if footpath: _check(_world._walks.gazing.looking(loaded) or loaded.inside(), "Along the footpath it goes on to the observatory (%s)" % str(loaded.global_position))
		else: _check(loaded.visible and loaded.get_parent() == _world._cargo_layer and not _world._roads.near_road(loaded.global_position) and not loaded.is_moving(), "Without a footpath it stands safely by the road")
	for inside in [false, true]:
		scene = await _lift_tower_world()
		var figure = scene.figure
		var tower: Node2D = scene.place
		_world._walks.gazing.inside_share = 1.0 if inside else 0.0
		_world.record_object_history = true
		_world._action_before = _world._capture_history_state()
		var lamp := Main.Lamp.new()
		_lift_place(lamp, Vector2(300, 700))
		_world._commit_object_action()
		_world._action_before = {}
		var steps: int = _world._history.size()
		_check(_world.request_free_drive_start(scene.car.get_instance_id()), "Undo fixture: the car is driven")
		for moment in ["the ride", "the visit"]:
			if moment == "the ride": _lift_board()
			else:
				_check(_world.request_free_drive_start(scene.car.get_instance_id()), "Undo fixture: the ride goes on")
				if _world._lifts.passenger == null and scene.figure.get_parent() == _world._cargo_layer: _lift_board()
				_lift_steps(1.5)
				_lift_stop_in_circle()
				_lift_steps(12.0)
				_check(figure.inside() if inside else _world._walks.gazing.looking(figure), "Undo fixture: the visit (inside %s)" % inside)
			_check(_world._history.size() == steps, "No undo step of its own: %s" % moment)
			for action in ["Undo", "Redo"]:
				if action == "Undo": _world._undo_last_track()
				else: _world._redo_last_action()
				var parent = figure.get_parent()
				_check((lamp in _world._features) == (action == "Redo") and _world._cargo == [figure], "%s during %s changes only the lamp" % [action, moment])
				_check((parent == _world._cargo_layer or parent == tower or parent in scene.car.seats) and figure.visible != figure.inside() and figure.inside() == (parent == tower), "%s during %s leaves it somewhere real (inside %s)" % [action, moment, inside])
				for seat in scene.car.seats: _check((seat.load_item == figure) == (parent == seat), "%s during %s: no ghost in a seat" % [action, moment])
				_check(_world._walks.gazing.inside_count(tower) == (1 if parent == tower else 0), "%s during %s: no ghost inside" % [action, moment])
		_world.record_object_history = false


## A driven vehicle, a road and a filling station beside it, stepped by hand.
func _wash_world(kind := "car") -> Dictionary:
	var car := await _assist_world([PackedVector2Array([Vector2(100, 400), Vector2(1900, 400)])], kind)
	_world.request_free_drive_assist(false)
	for node in [_world, _world._parking]: node.set_process(false)
	var station := Main.FuelStation.new()
	station.world = _world
	_world.add_child(station)
	_check(station.place_near(Vector2(1000, 440)), "Wash fixture: a station beside the road")
	_world._features.append(station)
	_world.invalidate_free_drive_obstacles()
	return {"car": car, "station": station, "wash": _world._car_wash}


func _wash_steps(seconds: float, driven: Node2D = null) -> void:
	for i in roundi(seconds * 20.0): _world._car_wash.step(0.05, driven)


func _wash_park(scene: Dictionary, at := Vector2(22, 0)) -> void:
	_place_driven(_world._free_drive, scene.station.to_global(at), scene.station.rotation)


## Mud comes with the distance driven off the road, only on the driven vehicle, and rain
## takes most of it off again.
func _wash_dirt() -> void:
	var scene := await _wash_world()
	var car = scene.car
	var wash = scene.wash
	var other := _junction_car(0, 900.0, 1)
	var go := func(ground: StringName, distance: float, mover: Node2D):
		mover.surface_kind = ground
		for i in roundi(distance / 4.0):
			mover.position.y += 4.0 if i % 2 == 0 else -4.0
			wash.step(0.05, car)
	for ground in [&"asphalt", &"bridge", &"crossing"]: go.call(ground, 2000.0, car)
	_check(car.mud == 0.0 and car.mud_step() == 0, "The road, a bridge and a crossing keep a vehicle clean")
	for ground in [&"meadow", &"field", &"forest", &"snow"]:
		car.mud = 0.0
		wash.step(0.05, car)
		go.call(ground, wash.FULL_DISTANCE * 0.5, car)
		_check(absf(car.mud - 0.5) < 0.02, "Half the way makes half the mud on %s (%.2f)" % [ground, car.mud])
	var held: float = car.mud
	_wash_steps(30.0, car)
	_check(car.mud == held, "Standing on soft ground adds nothing")
	car.position += Vector2(300, 0)
	wash.step(0.05, car)
	_check(car.mud == held, "Nor does a jump")
	go.call(&"meadow", wash.FULL_DISTANCE, car)
	_check(car.mud == 1.0 and car.mud_step() == car.MUD_STEPS, "It never gets past full")
	go.call(&"meadow", 2000.0, other)
	_check(other.mud == 0.0, "A vehicle nobody drives stays clean")
	# Really driven: about a minute of gas on a meadow.
	car.mud = 0.0
	_place_driven(_world._free_drive, Vector2(300, 900), 0.0)
	_world._free_drive.gas_held = true
	var seconds := 0.0
	while car.mud < 1.0 and seconds < 150.0:
		# Round and round, away from everything.
		_world._free_drive.steer_input = 0.4
		_world._free_drive.step(1.0 / 30.0)
		wash.step(1.0 / 30.0, car)
		seconds += 1.0 / 30.0
	_check(seconds > 35.0 and seconds < 100.0, "A meadow makes it properly muddy in about a minute (%.0f s)" % seconds)
	_world._free_drive.gas_held = false
	# Rain, on every vehicle.
	car.mud = 1.0
	other.mud = 0.1
	_wash_steps(30.0)
	_check(car.mud == 1.0, "Dry weather leaves the mud")
	_world._weather = "rain"
	_wash_steps(30.0)
	_check(car.mud < 0.95 and car.mud > 0.7, "Rain washes it off slowly (%.2f)" % car.mud)
	_wash_steps(300.0)
	_check(is_equal_approx(car.mud, wash.RAIN_LEAVES) and is_equal_approx(other.mud, 0.1), "But never quite, and it adds none")
	_world._weather = "clear"


## The wash itself: under the roof, standing, dirty; left halfway; paused.
func _wash_foam() -> void:
	for kind in ["car", "bus", "truck"]:
		var scene := await _wash_world(kind)
		var car = scene.car
		_wash_park(scene)
		_wash_steps(3.0, car)
		_check(car.foam == 0.0 and scene.wash.washes.is_empty(), "A clean %s is not washed" % kind)
		car.mud = 1.0
		var steps := 0
		while car.mud > 0.0 and steps < 400:
			scene.wash.step(0.05, car)
			steps += 1
		_check(steps * 0.05 > 5.0 and steps * 0.05 < 8.5, "Full mud goes in some six seconds (%s, %.1f s)" % [kind, steps * 0.05])
		_check(car.foam == 1.0 and car.shine == 0.0, "Under thick foam, still without the glint")
		_wash_steps(scene.wash.FOAM_DOWN_SECONDS + 0.1, car)
		_check(car.foam == 0.0 and car.shine > 0.8, "The foam goes and a glint follows")
		_wash_steps(scene.wash.SHINE_SECONDS + 0.1, car)
		_check(car.shine == 0.0 and scene.wash.washes.is_empty(), "And nothing is left")
	var scene := await _wash_world()
	var car = scene.car
	var wash = scene.wash
	for at in [Vector2(-70, -18), Vector2(44, 5), Vector2(-10, 10)]:
		car.mud = 0.5
		_wash_park(scene, at)
		_wash_steps(2.0, car)
		_check(car.foam > 0.9 and car.mud < 0.5, "Anywhere under the roof will do (%s)" % at)
		wash.clear()
	for at in [Vector2(22, -35), Vector2(50, 0), Vector2(-74, 0), Vector2(100, 0), Vector2(22, 60)]:
		car.mud = 0.5
		_wash_park(scene, at)
		_wash_steps(2.0, car)
		_check(car.foam == 0.0 and car.mud == 0.5, "The lane and the surroundings do not wash (%s)" % at)
	for i in 60:
		_wash_park(scene, Vector2(-30 + i * 0.8, -5))
		wash.step(0.05, car)
	_check(car.foam == 0.0 and wash.washes.is_empty(), "Nor does driving through")
	# A pause: Main does not step it, and a step of no time does nothing.
	car.mud = 1.0
	_wash_park(scene)
	_wash_steps(3.0, car)
	var half := [car.mud, car.foam, car.wash_clock]
	_check(half[0] > 0.1 and half[0] < 0.9 and half[1] == 1.0, "Wash fixture: in the middle of it")
	_world.simulation_paused = true
	_world._weather = "rain"
	for i in 30: _world._process(0.1)
	_check([car.mud, car.foam, car.wash_clock] == half, "A pause holds mud, foam and bubbles")
	_world.simulation_paused = false
	_world._weather = "clear"
	# Away before the end.
	_wash_park(scene, Vector2(140, -35))
	wash.step(0.05, car)
	var left: float = car.mud
	_check(car.foam > 0.9 and car.foam < 1.0, "Leaving does not blow the foam away at once")
	_wash_steps(3.0, car)
	_check(car.foam == 0.0 and car.mud == left and car.shine == 0.0 and wash.washes.is_empty(), "It stays as clean as it got, the foam ends calmly")
	_wash_park(scene)
	_wash_steps(8.0, car)
	_check(car.mud == 0.0, "And it can come back for the rest")
	# A vehicle nobody drives, put there by hand.
	_world.request_free_drive_stop(false)
	car.mud = 0.4
	car.position = scene.station.stall_pose(0).position
	_world._dragged_car = car
	_wash_steps(2.0)
	_check(car.foam == 0.0, "Not while the finger holds it")
	_world._dragged_car = null
	_wash_steps(8.0)
	_check(car.mud == 0.0, "Then it is washed as well")


## Whatever happens in the middle of a wash ends it cleanly; mud is saved and undone.
func _wash_edits() -> void:
	var store := preload("res://scripts/world_store.gd")
	var scene := await _wash_world()
	var car = scene.car
	var wash = scene.wash
	var begin := func(label: String):
		# A season picked by hand and every undo step end the drive, as before.
		if not _world.is_free_drive_active(): _world.request_free_drive_start(car.get_instance_id())
		car.mud = 1.0
		_wash_park(scene)
		_wash_steps(3.0, car)
		_check(car.foam == 1.0 and wash.washes.size() == 1, "%s: washing" % label)
	var ended := func(label: String):
		_wash_steps(3.0, car)
		_check(car.foam == 0.0 and wash.washes.is_empty() and car.mud > 0.0, "%s ends the wash and keeps the rest of the mud" % label)
	begin.call("Station moved")
	scene.station.position += Vector2(400, 0)
	ended.call("A moved station")
	scene.station.position -= Vector2(400, 0)
	begin.call("Station erased")
	_world._features.erase(scene.station)
	ended.call("An erased station")
	_world._features.append(scene.station)
	begin.call("Station carried")
	_world._feature_original = scene.station
	ended.call("A station carried away in the preview")
	_world._feature_original = null
	_check(not scene.station.covers(scene.station.to_global(Vector2(22, 0))), "The roof hides no lights and no steam, as a tunnel does")
	begin.call("Season")
	_world._set_season("winter")
	ended.call("A new season")
	_world._set_season("summer")
	begin.call("Dragged")
	_world._dragged_car = car
	ended.call("A finger")
	_world._dragged_car = null
	# Undo and redo carry the mud, and washing or getting dirty is no step.
	_world.record_object_history = true
	_world.request_free_drive_start(car.get_instance_id())
	car.mud = 0.3
	_wash_park(scene, Vector2(0, 300))
	_world._action_before = _world._capture_history_state()
	var lamp := Main.Lamp.new()
	_lift_place(lamp, Vector2(300, 700))
	_world._commit_object_action()
	_world._action_before = {}
	var steps: int = _world._history.size()
	begin.call("Undo")
	_check(_world._history.size() == steps, "Neither mud nor a wash makes an undo step")
	_world._undo_last_track()
	_check(car.foam == 0.0 and wash.washes.is_empty() and is_equal_approx(car.mud, 0.3) and not _world.is_free_drive_active(), "Undo ends the wash and returns the mud (%.2f)" % car.mud)
	_world._redo_last_action()
	_check(is_equal_approx(car.mud, 0.3) and car.foam == 0.0, "And redo keeps it")
	_world.record_object_history = false
	# Taken away in the middle and brought back: no foam stays on it.
	begin.call("Removed")
	_world._cars.erase(car)
	_wash_steps(0.1)
	_world._cars.append(car)
	_check(car.foam == 0.0 and wash.washes.is_empty(), "A vehicle taken away leaves its foam behind")
	begin.call("Saved")
	var left: float = car.mud
	var saved: Dictionary = JSON.parse_string(JSON.stringify(store.capture(_world)))
	_check(store.validate(saved) and not str(saved).contains("foam") and not str(saved).contains("shine"), "Foam is not saved")
	_world.request_free_drive_stop(false)
	await _lift_load(saved)
	_check(_world._cars.size() == 1 and absf(_world._cars[0].mud - left) < 0.0001 and _world._cars[0].foam == 0.0 and _world._car_wash.washes.is_empty(), "Loading brings the mud and no foam")
	_world._reset_world()
	_wash_steps(1.0)
	_check(_world._car_wash.washes.is_empty(), "A new world has no wash")


## The camera moves into the cab under the roof and back, unless the child chose otherwise.
func _wash_camera() -> void:
	var scene := await _wash_world()
	var car = scene.car
	var under := func():
		_wash_park(scene)
		_world._sync_wash_camera()
	var away := func():
		_wash_park(scene, Vector2(200, -35))
		_world._sync_wash_camera()
	var path := OS.get_temp_dir().path_join("vlacky-wash-chase-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_msec()])
	_check(Main.GraphicsSettings.save_chase(path, false) == OK, "Camera fixture writes the saved preference")
	var usual: String = _world.graphics_settings_path
	var usual_language: String = _world.language_settings_path
	_world.graphics_settings_path = path
	_world.language_settings_path = path.get_base_dir().path_join("vlacky-wash-language-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_msec()])
	_world.persistence_enabled = true
	_check(_world.chase_camera, "Camera fixture: a drive begins from behind")
	under.call()
	_check(not _world.chase_camera, "Under the roof the view moves into the cab, also of a clean car")
	away.call()
	_check(_world.chase_camera, "And back behind it after leaving")
	_world.set_chase_camera(false)
	under.call()
	_check(not _world.chase_camera, "A child in the cab stays there")
	away.call()
	_check(not _world.chase_camera, "Also after leaving")
	_world.set_chase_camera(true)
	under.call()
	_world.set_chase_camera(true)
	for i in 5: _world._sync_wash_camera()
	_check(_world.chase_camera, "A view from behind chosen under the roof stays")
	away.call()
	_check(_world.chase_camera, "And after leaving")
	under.call()
	_world.set_chase_camera(true)
	_world.set_chase_camera(false)
	away.call()
	_check(not _world.chase_camera, "The cab chosen under the roof stays after leaving")
	_world.set_chase_camera(true)
	under.call()
	_wash_park(scene, Vector2(50, -2))
	_world._sync_wash_camera()
	_check(not _world.chase_camera, "The edge of the roof does not flicker")
	_check(Main.GraphicsSettings.load_chase(path) == false, "The preference on disk is untouched")
	_world.request_free_drive_stop(false)
	_check(not _world.chase_camera and not _world._wash_cab and not _world._under_wash, "The end of the drive gives back the view from before it")
	_check(_world.request_free_drive_start(car.get_instance_id()) and _world.chase_camera, "The next drive begins from behind")
	_world._sync_wash_camera()
	_world.request_free_drive_stop(false)
	_world.persistence_enabled = false
	_world.graphics_settings_path = usual
	_world.language_settings_path = usual_language
	DirAccess.remove_absolute(path)


## All three vehicles drive in along the lane, stand and drive out without a touch.
func _wash_room() -> void:
	for kind in ["car", "bus", "truck"]:
		var scene := await _wash_world(kind)
		var drive = _world._free_drive
		drive.ensure_obstacles()
		var long: bool = kind != "car"
		var worst := ""
		for slot in 2:
			# The way of the vehicles that drive by themselves; a long one keeps two units
			# to the road, where a child stops without looking for the exact place.
			var stall: Vector2 = scene.station.stall_center(slot) + (Vector2(0, -3) if long else Vector2.ZERO)
			for side in [-1.0, 1.0]:
				var lane := Vector2(stall.x + side * 130.0, -35)
				var curve := Curve2D.new()
				curve.add_point(lane, Vector2.ZERO, Vector2(-side * 58.0, 0))
				curve.add_point(stall, Vector2(side * 58.0, 0))
				for i in 60:
					var at := curve.sample_baked_with_rotation(curve.get_baked_length() * i / 59.0)
					var angle: float = scene.station.rotation + at.get_rotation() + (0.0 if side < 0.0 else PI)
					if not drive.obstacles.pose_clear(scene.station.to_global(at.origin), angle, null, [], long): worst = "%s, bay %d, %v" % [kind, slot, at.origin]
		_check(worst.is_empty(), "A %s clears the pumps, the posts and the booth (%s)" % [kind, worst])
		# And really driven: in from the lane, a stop under the roof, out again.
		_place_driven(drive, scene.station.to_global(Vector2(-150, -35)), scene.station.rotation)
		scene.car.mud = 0.5
		var hits := 0
		var stood := 0.0
		for i in 1500:
			var here: Vector2 = scene.station.to_local(scene.car.position)
			var goal := Vector2(minf(here.x + 45.0, 22.0), -6.0) if stood < 8.0 else Vector2(here.x + 45.0, -36.0)
			var turn := angle_difference(scene.car.rotation - scene.station.rotation, (goal - here).angle()) if here.x < 12.0 or stood >= 8.0 else 0.0
			var stop: bool = stood < 8.0 and here.x > 0.0
			drive.steer_input = clampf(turn * 2.0, -1.0, 1.0)
			drive.gas_held = not stop and drive.drive_speed < 30.0
			drive.brake_held = stop and drive.drive_speed > 0.5
			drive.step(1.0 / 60.0)
			scene.wash.step(1.0 / 60.0, scene.car)
			if stop and drive.drive_speed < 0.5: stood += 1.0 / 60.0
			if not drive.obstacles.pose_clear(scene.car.position, scene.car.rotation, null, [], long): hits += 1
			if here.x > 170.0: break
		_check(hits == 0 and stood >= 8.0 and scene.station.to_local(scene.car.position).x > 150.0, "A driven %s gets in, stands and gets out (%d touches, stood %.1f s, ended at %v)" % [kind, hits, stood, scene.station.to_local(scene.car.position)])
		_check(scene.car.mud < 0.02, "And leaves clean (%.2f)" % scene.car.mud)


## A figure given a lift stays seated through a wash, and its way goes on; a switch to
## another vehicle keeps the mud of both.
func _wash_passenger() -> void:
	var scene := await _lift_world()
	var car = scene.car
	var station := Main.FuelStation.new()
	station.world = _world
	_world.add_child(station)
	_check(station.place_near(Vector2(400, 440)), "Wash fixture: a station by the road of the lift")
	_world._features.append(station)
	_world.invalidate_free_drive_obstacles()
	_lift_board()
	var lifts = _world._lifts
	var figure = lifts.passenger
	var goal = lifts.goal
	car.mud = 1.0
	_place_driven(_world._free_drive, station.to_global(Vector2(22, 0)), station.rotation)
	for i in 100:
		_lift_steps(0.1)
		_wash_steps(0.1, car)
	_check(car.mud == 0.0 and lifts.passenger == figure and lifts.goal == goal and figure.get_parent() != _world._cargo_layer, "The passenger sits through the wash and keeps its goal")
	_place_driven(_world._free_drive, Vector2(900, 413), 0.0)
	_lift_steps(0.5)
	_check(_world.world_state.lift_way != null and lifts.passenger == figure, "And the arrow shows the way on")
	var other := _spawn_road_car("bus", 1500.0, 1)
	car.mud = 0.7
	other.mud = 0.2
	_world.request_free_drive_stop(false)
	_check(_world.request_free_drive_start(other.get_instance_id()), "Wash fixture: another vehicle is driven")
	_wash_steps(0.5, other)
	_check(is_equal_approx(car.mud, 0.7) and is_equal_approx(other.mud, 0.2), "Parking and switching keep the mud of both")


## Quiet bubbles while the driven vehicle has foam on it, under Zvuky okolí.
func _wash_sound() -> void:
	var scene := await _wash_world()
	var sound = _world._free_drive_audio
	var drive = _world._free_drive
	var tick := func(count: int, vehicle := true, ambient := true, audible := true):
		for i in count: sound.update(drive, 1.0 / 60.0, audible, vehicle, ambient)
	tick.call(2)
	sound._collect(true)
	var stream: AudioStreamWAV = sound.make(&"bubbles")
	_check(sound._streams.has(&"bubbles") and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "The bubbles are made with the engine and loop")
	tick.call(60)
	_check(not sound.bubbles.playing, "Without foam they are silent")
	scene.car.foam = 1.0
	tick.call(90)
	_check(sound.bubbles.playing and sound.bubbles.bus == &"Ambient" and sound.bubbles.volume_db < -24.0, "Foam bubbles quietly (%.1f dB)" % sound.bubbles.volume_db)
	tick.call(5, true, false)
	_check(not sound.bubbles.playing, "Zvuky okolí off silences them")
	tick.call(90, false, true)
	_check(sound.bubbles.playing and not sound.engine.playing, "Zvuky jízdy off leaves them alone")
	tick.call(1, true, true, false)
	_check(not sound.bubbles.playing, "A pause ends them")
	tick.call(60)
	scene.car.foam = 0.0
	tick.call(5)
	_check(not sound.bubbles.playing, "And so does the end of the foam")
