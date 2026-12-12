extends RefCounted
## Sailboats on streams: the mouth into a lake, dead ends, junctions, meetings and
## followers on one stream, the dead branch held by one boat, lake to stream, saving,
## erasing under a boat and winter. Routes are planned through the network; a few
## checks hand a boat a planned route directly to test how it drives that route.

const Main := preload("res://scripts/main.gd")
const Boat := preload("res://scripts/boat.gd")
const Art := preload("res://scripts/boat_art.gd")
const PondArt := preload("res://scripts/pond_art.gd")
const BoatSupport := preload("res://tests/boat_test_support.gd")
const StreamNetwork := preload("res://scripts/stream_network.gd")
const BoatModels := preload("res://scripts/view3d/boat_models.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const WalkCrossings := preload("res://scripts/walkway_crossings.gd")
const WorldStore := Main.WorldStore
const Action := Main.Toolbar.Action
const STEP := 0.1
const TURN_TOLERANCE := 0.011


static func run(t) -> void:
	await _decks(t)
	await _lake_deck(t)
	await _skew_deck(t)
	await _nearby_footbridges(t)
	await _ground_walkway_at_mouth(t)
	await _pond_decks(t)
	await _deck_history(t)
	await _rail_ramp_crossing(t)
	await _ground_beside_stream(t)
	await _later_edits(t)
	await _ramp_buildings(t)
	await _ponds(t)
	await _passing(t)
	await _curved_pool(t)
	await _waiting(t)
	await _wait_indicator(t)
	await _three_in_a_pool(t)
	await _mouth(t)
	await _stale_mouth(t)
	await _dead_end(t)
	await _junction(t)
	await _crossing(t)
	await _meeting(t)
	await _stationary_ahead(t)
	await _anchored_junction(t)
	await _partitioned_convoy(t)
	await _confined_turn(t)
	await _dead_branch(t)
	await _dragged_convoy(t, 2)
	await _dragged_convoy(t, 3)
	await _lake_to_stream(t)
	await _saving(t)
	await _pool_restore(t, 22.0)
	await _pool_restore(t, Boat.POOL_LANE)
	await _pool_spacing(t)
	await _edited_lane(t, false)
	await _edited_lane(t, true)
	await _lake_cycle(t)
	await _eight_boats(t)
	await _erasing(t)
	await _winter(t)


static func _draw(t, lines: Array) -> void:
	for line in lines:
		t._tool(Action.STREAM)
		t._stroke(line)


## A boat set on the water at `point` with its bow turned to `heading`.
static func _place(t, point: Vector2, heading: float) -> Boat:
	var boat: Boat = BoatSupport.boat_on(t, point)
	boat.set_process(false)
	boat.rotation = heading
	# A real frame refreshes the new boat's water; a test frame does the same once.
	boat._process(0.0)
	return boat


## Plans a route through the network from the boat's place to a point on the water,
## and hands its legs to the boat. Returns false when no route exists.
static func _route_ok(t, boat: Boat, point: Vector2) -> bool:
	return _route_to(t, boat, point)


static func _hull(boat: Boat) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for point: Vector2 in Art.OUTLINE:
		polygon.append(boat.position + (point * Art.SCALE).rotated(boat.rotation))
	return polygon


static func _hulls_clear(boats: Array) -> bool:
	for i in boats.size():
		for j in range(i + 1, boats.size()):
			if boats[i].position.distance_to(boats[j].position) >= Art.HULL_RADIUS * 2.0: continue
			if not Geometry2D.intersect_polygons(_hull(boats[i]), _hull(boats[j])).is_empty(): return false
	return true


static func _edge_gap(points: PackedVector2Array, outline: PackedVector2Array) -> float:
	var squared := INF
	for point in points:
		for i in outline.size():
			var closest := Geometry2D.get_closest_point_to_segment(point, outline[i], outline[(i + 1) % outline.size()])
			squared = minf(squared, closest.distance_squared_to(point))
	return sqrt(squared)


static func _hull_gap(first: Boat, second: Boat) -> float:
	var a := _hull(first)
	var b := _hull(second)
	if not Geometry2D.intersect_polygons(a, b).is_empty(): return 0.0
	return minf(_edge_gap(a, b), _edge_gap(b, a))


static func _run_traffic(boats: Array, steps: int, late_start: int) -> Dictionary:
	var clear := _hulls_clear(boats)
	var unique_lakes := true
	var distances := PackedFloat32Array()
	distances.resize(boats.size())
	for step in steps:
		for i in boats.size():
			var before: Vector2 = boats[i].position
			boats[i]._process(STEP)
			clear = clear and _hulls_clear(boats)
			if step >= late_start:
				distances[i] += before.distance_to(boats[i].position)
			var taken := 0
			for boat in boats:
				var lake: int = boat.lake_index()
				if lake < 0 or not boat.autonomous: continue
				var bit := 1 << lake
				unique_lakes = unique_lakes and (taken & bit) == 0
				taken |= bit
	return {"clear": clear, "distances": distances, "unique_lakes": unique_lakes}


static func _route_to(t, boat: Boat, point: Vector2, free := false) -> bool:
	if boat.sailing() == false: boat.toggle_mode()
	boat._process(0.0)
	var net: StreamNetwork = t._world.stream_network()
	var found: Dictionary = net.locate(point, 2.0)
	if found.is_empty(): return false
	var goal := {"kind": "stream", "segment": net.segment_at(int(found.path), float(found.u)), "path": int(found.path), "u": float(found.u), "pos": found.pos}
	var traffic = t._world.stream_traffic()
	# A test may plan through boats that stand in the way: the drive still keeps them apart.
	var blocked := func(segment: int, dir: int) -> bool: return not free and traffic.segment_blocked(segment, dir, boat)
	var busy := func(lake: int) -> bool: return not free and traffic.lake_blocked(lake, boat)
	var legs: Array = net.plan(boat._plan_start(), goal, blocked, busy)
	if legs.is_empty(): return false
	boat._net_route = legs
	boat._net_leg = 0
	boat._net_goal = goal
	boat._leg_walking = false
	return true


static func _count_kind(net: StreamNetwork, kind: String) -> int:
	var count := 0
	for node in net.nodes:
		if node.kind == kind: count += 1
	return count


static func _path_from(net: StreamNetwork, point: Vector2) -> int:
	for index in net.paths.size():
		var path: PackedVector2Array = net.paths[index]
		if path[0].distance_to(point) < 1.0 or path[-1].distance_to(point) < 1.0: return index
	return -1


## Where a boat stands on the water: its stream arc (or -1) and the lake it sails.
static func _on_stream(boat: Boat) -> bool:
	return boat.on_stream and boat.part < 0 and boat.lake_index() < 0


static func _mouth(t) -> void:
	await t._fresh()
	await BoatSupport.lake(t)
	_draw(t, [[Vector2(640, 40), Vector2(640, 120), Vector2(640, 200), Vector2(640, 300)]])
	var net: StreamNetwork = t._world.stream_network()
	t._check(_count_kind(net, "mouth") == 1 and net.lake_navs.has(0), "A stream that ends in a lake has one mouth on the lake's safe water")
	var mouth_ok := false
	for node in net.nodes:
		if node.kind == "mouth": mouth_ok = net.lake_navs[0].part_at(node.pos) >= 0
	t._check(mouth_ok, "The mouth lies on the safe water of its lake part")
	var boat := _place(t, Vector2(640, 140), PI * 0.5)
	boat.toggle_mode()
	var was_on_stream := false
	var entered := false
	var on_water := true
	var smooth := true
	var fastest := 0.0
	var last_heading := boat.rotation
	for _step in 300:
		boat._process(STEP)
		on_water = on_water and (boat.on_stream or boat.part >= 0)
		if boat.on_stream:
			was_on_stream = true
			fastest = maxf(fastest, boat.speed)
		elif was_on_stream and boat.lake_index() >= 0:
			entered = true
		smooth = smooth and absf(wrapf(boat.rotation - last_heading, -PI, PI)) <= Boat.TURN_RATE * STEP + TURN_TOLERANCE
		last_heading = boat.rotation
	t._check(entered, "A boat sails from the stream into the lake through the mouth")
	t._check(on_water, "The whole way through the mouth the boat stays on water")
	t._check(fastest <= Boat.STREAM_SPEED + 0.01, "On a stream the boat keeps to the stream speed")
	t._check(smooth, "The bow turns at the limited rate at the mouth, never in a jump")


static func _stale_mouth(t) -> void:
	await t._fresh()
	await BoatSupport.lake(t)
	_draw(t, [[Vector2(640, 40), Vector2(640, 120), Vector2(640, 200), Vector2(640, 300)]])
	var net: StreamNetwork = t._world.stream_network()
	var mouth := Vector2.INF
	var part := -1
	for node in net.nodes:
		if node.kind != "mouth": continue
		mouth = node.pos
		part = node.part
	var arriving := _place(t, Vector2(640, 125), PI * 0.5)
	arriving.toggle_mode()
	var goal := {"kind": "lake", "lake": 0, "part": part, "pos": Vector2(640, 420)}
	arriving._net_route = net.plan(arriving._plan_start(), goal, func(_id, _dir): return false, func(_lake): return false)
	arriving._net_goal = goal
	t._check(not arriving._net_route.is_empty() and arriving._net_route[-1].t == "l", "The lake leg is planned before the mouth is occupied")
	var blocker := _place(t, Vector2(747, 395), -PI * 0.5)
	var clear := true
	var held := true
	for _step in 140:
		arriving._process(STEP)
		blocker._process(STEP)
		clear = clear and _hulls_clear([arriving, blocker])
		held = held and arriving.on_stream
	t._check(held and clear, "The lake's autonomous boat blocks a previously planned arrival even away from the mouth")
	t._check(_route_to(t, blocker, Vector2(640, 100), true), "The lake's boat plans a departure through the same mouth")
	var departed := false
	var exclusive := true
	var before := blocker.position
	var sailed := 0.0
	var retreat := 0.0
	for _step in 1000:
		var approach_before := arriving.position
		blocker._process(STEP)
		arriving._process(STEP)
		sailed += before.distance_to(blocker.position)
		before = blocker.position
		if departed: retreat += approach_before.distance_to(arriving.position)
		clear = clear and _hulls_clear([arriving, blocker])
		departed = departed or blocker.on_stream
		exclusive = exclusive and not (blocker.lake_index() == 0 and arriving.lake_index() == 0)
	t._check(exclusive, "The lake slot has at most one holder")
	t._check(clear and departed and retreat > 100.0 and sailed > 100.0, "The lake's boat can leave through the waiting boat's mouth and the boats continue")


static func _dead_end(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(200, 300), Vector2(560, 300)]])
	var net: StreamNetwork = t._world.stream_network()
	t._check(_count_kind(net, "end") == 2, "A stream with nothing at its ends has two dead ends")
	var boat := _place(t, Vector2(500, 300), 0.0)
	t._check(_route_to(t, boat, Vector2(260, 300)), "A route turns round at the dead end to reach a point behind")
	var turned := false
	var reached := false
	var furthest := 0.0
	var calm := true
	var last_heading := boat.rotation
	var last_position := boat.position
	for _step in 300:
		boat._process(STEP)
		if boat._s_dir < 0: turned = true
		if turned and boat._s_u <= 60.0 + 1.0: reached = true
		furthest = maxf(furthest, boat._s_u)
		var bow := maxf(Boat.TURN_IN_PLACE, Boat.TURN_RATE) * STEP + TURN_TOLERANCE
		calm = calm and absf(wrapf(boat.rotation - last_heading, -PI, PI)) <= bow
		calm = calm and boat.position.distance_to(last_position) <= Boat.STREAM_SPEED * STEP + TURN_TOLERANCE
		last_heading = boat.rotation
		last_position = boat.position
	t._check(turned, "The boat turns round on the spot at the dead end")
	t._check(reached, "After the turn it sails back to the point behind it")
	t._check(furthest <= 360.0 - StreamNetwork.TURN_BACK + 0.5, "The turn starts short of the dead end, the bow stays in water")
	t._check(calm, "The turn at the dead end is calm: no jump of position or bow")
	t._check(_on_stream(boat) and boat.position.distance_to(net.point_at(boat._s_path, boat._s_u)) < 0.01, "The boat stays on the stream centre line")


static func _junction(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(560, 300)], [Vector2(330, 80), Vector2(330, 300)]])
	var net: StreamNetwork = t._world.stream_network()
	t._check(_count_kind(net, "junction") == 1, "A stream that ends on another makes one junction")
	var branch := _path_from(net, Vector2(330, 80))
	var boat := _place(t, Vector2(150, 300), 0.0)
	t._check(branch >= 0 and _route_to(t, boat, Vector2(330, 150)), "A route through the junction takes the branch")
	var in_branch := false
	for _step in 400:
		boat._process(STEP)
		if _on_stream(boat) and boat._s_path == branch:
			in_branch = true
			break
	t._check(in_branch, "At the junction the boat turns into the branch it was routed to")


static func _crossing(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(120, 300), Vector2(620, 300)]])
	var old_graph: StreamNetwork = t._world.stream_network()
	_draw(t, [[Vector2(360, 70), Vector2(360, 530)]])
	var net: StreamNetwork = t._world.stream_network()
	t._check(net != old_graph and _count_kind(net, "junction") == 1 and net.segments.size() == 4,
		"Two crossing stream interiors share one four-way junction")
	var boat := _place(t, Vector2(180, 300), 0.0)
	t._check(_route_to(t, boat, Vector2(360, 140)), "The boat can plan a turn across the crossing")
	t._world.world_state.notify_edited() # Also used by honking and other play actions.
	t._check(t._world.stream_network() == net, "A world edit without a geometry change keeps the stream graph")
	t._tool(Action.WALKWAY)
	t._stroke([Vector2(130, 590), Vector2(600, 590)])
	t._check(t._world._walkways.paths.size() == 1 and t._world.stream_network() == net,
		"A new walkway away from water keeps the stream graph")
	var second := _place(t, Vector2(360, 465), -PI * 0.5)
	t._check(_route_to(t, second, Vector2(360, 140), true), "A second boat approaches the same outlet from another tributary")
	var clear := true
	var through := false
	var travelled := Vector2.ZERO
	for step in 900:
		var before := boat.position
		var second_before := second.position
		boat._process(STEP)
		clear = clear and _hulls_clear([boat, second])
		second._process(STEP)
		clear = clear and _hulls_clear([boat, second])
		through = through or boat.position.y < 200.0 or second.position.y < 200.0
		if step > 400:
			travelled += Vector2(before.distance_to(boat.position), second_before.distance_to(second.position))
	t._check(clear and through and travelled.x > 80.0 and travelled.y > 80.0,
		"Two boats approaching a shared branch from different tributaries clear the crossing safely")


## Two boats meet head-on on one stream: the lower rank turns round, so they never pass.
static func _meeting(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	var east := _place(t, Vector2(300, 300), 0.0)
	var west := _place(t, Vector2(400, 300), PI)
	east.toggle_mode()
	west.toggle_mode()
	# Both are set on the same stretch facing each other, as a child may leave them.
	var net: StreamNetwork = t._world.stream_network()
	var segment := net.segment_at(0, 200.0)
	east._process(0.0)
	west._process(0.0)
	east._s_dir = 1
	west._s_dir = -1
	east._net_route = [{"t": "s", "p": 0, "a": east._s_u, "b": 390.0, "segment": segment, "dir": 1}]
	west._net_route = [{"t": "s", "p": 0, "a": west._s_u, "b": 0.0, "segment": segment, "dir": -1}]
	var passed := false
	var turned := false
	var clear := true
	var later := Vector2.ZERO
	for step in 300:
		var first := east.position
		var second := west.position
		east._process(STEP)
		clear = clear and _hulls_clear([east, west])
		west._process(STEP)
		clear = clear and _hulls_clear([east, west])
		if step >= 150: later += Vector2(first.distance_to(east.position), second.distance_to(west.position))
		if east._s_u > west._s_u + TURN_TOLERANCE and east._s_dir != west._s_dir: passed = true
		turned = turned or east._s_dir < 0 or west._s_dir > 0
	t._check(turned, "Two boats facing each other on one stream: one of them turns round")
	t._check(not passed and clear, "No hull passes through the other on the stream")
	t._check(later.x > 50.0 and later.y > 50.0, "Both boats sail again after meeting head-on")


## A boat sailing into a stationary boat on the same stream turns round before it.
static func _stationary_ahead(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	var parked := _place(t, Vector2(450, 300), 0.0)
	var sailor := _place(t, Vector2(250, 300), 0.0)
	sailor.toggle_mode()
	var net: StreamNetwork = t._world.stream_network()
	sailor._process(0.0)
	sailor._net_route = [{"t": "s", "p": 0, "a": sailor._s_u, "b": 540.0, "segment": net.segment_at(0, sailor._s_u), "dir": 1}]
	sailor._net_leg = 0
	var result := _run_traffic([parked, sailor], 340, 170)
	t._check(result.clear and result.distances[0] < 0.01, "The parked hull stays still without an overlap")
	t._check(result.distances[1] > 60.0, "The sailor moves away from the parked hull and keeps sailing")


static func _anchored_junction(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(70, 330), Vector2(1010, 330)], [Vector2(680, 90), Vector2(680, 330)]])
	var anchored := _place(t, Vector2(680, 273), PI * 0.5)
	var first := _place(t, Vector2(245, 330), 0.0)
	var second := _place(t, Vector2(445, 330), 0.0)
	first.toggle_mode()
	second.toggle_mode()
	first._process(0.0)
	second._process(0.0)
	var net: StreamNetwork = t._world.stream_network()
	var node: int = net.segments[first.stream_segment()].to
	t._check(t._world.stream_traffic().passage_blocked(node, first), "The anchored boat reserves the shared junction before any claim")
	var result := _run_traffic([anchored, first, second], 1100, 550)
	t._check(result.clear and result.distances[0] < 0.01, "The convoy never overlaps the anchored boat at the junction")
	t._check(result.distances[1] > 120.0 and result.distances[2] > 120.0, "The whole convoy turns away from the occupied junction")


static func _confined_turn(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 320), Vector2(880, 320)]])
	var anchored := _place(t, Vector2(300, 320), 0.0)
	var boat := _place(t, Vector2(430, 320), 0.0)
	boat.teleport(Vector2(380, 320))
	boat.toggle_mode()
	boat._process(0.0)
	boat._begin_turn(t._world.stream_traffic())
	var result := _run_traffic([anchored, boat], 500, 220)
	t._check(result.clear and result.distances[0] < 0.01, "A turn 80 units from an anchored hull stays clear of it")
	t._check(result.distances[1] > 60.0, "The boat makes space and continues after the confined turn")


static func _partitioned_convoy(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(70, 330), Vector2(1020, 330)]])
	var anchored := _place(t, Vector2(865, 330), 0.0)
	var first := _place(t, Vector2(220, 330), 0.0)
	var second := _place(t, Vector2(440, 330), PI)
	first.toggle_mode()
	second.toggle_mode()
	var result := _run_traffic([anchored, first, second], 950, 450)
	t._check(result.clear and result.distances[0] < 0.01, "The anchored hull partitions the dead segment without an overlap")
	t._check(result.distances[1] > 100.0 and result.distances[2] > 100.0, "The two sailing boats recover on their side of the partition")


## Three boats want the dead branch: one holds it at a time, and none is left stuck.
static func _dead_branch(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(40, 300), Vector2(620, 300)], [Vector2(330, 80), Vector2(330, 300)]])
	var net: StreamNetwork = t._world.stream_network()
	var branch := _path_from(net, Vector2(330, 80))
	var boats: Array = []
	# Boats are placed a hull apart (the overlap rule), each routed into the branch.
	for x in [90.0, 190.0, 285.0]:
		var boat := _place(t, Vector2(x, 300), 0.0)
		boats.append(boat)
		_route_to(t, boat, Vector2(330, 130))
	var crowded := false
	var together := false
	var travelled := [0.0, 0.0, 0.0]
	var last := []
	for boat in boats: last.append(boat.position)
	for step in 1200:
		for boat in boats: boat._process(STEP)
		var inside := 0
		for boat in boats:
			if _on_stream(boat) and boat._s_path == branch: inside += 1
		crowded = crowded or inside > 1
		together = together or not _hulls_clear(boats)
		# The second minute: each boat must cover real ground, not stand or spin in place.
		for i in boats.size():
			if step >= 600: travelled[i] += boats[i].position.distance_to(last[i])
			last[i] = boats[i].position
	var moving := 0
	for distance in travelled:
		if distance > 100.0: moving += 1
	t._check(not crowded, "The dead branch is held by one boat at a time")
	t._check(moving == boats.size(), "No boat is stuck in the dead branch: all three keep moving")
	t._check(not together, "The three hull polygons stay apart at the junction")


static func _dragged_convoy(t, count: int) -> void:
	await t._fresh()
	_draw(t, [[Vector2(90, 300), Vector2(840, 300)], [Vector2(280, 500), Vector2(875, 500)]])
	var boats: Array = [_place(t, Vector2(205, 300), 0.0)]
	var west := _place(t, Vector2(600, 500), PI)
	boats.append(west)
	if count == 3: boats.append(_place(t, Vector2(780, 500), 0.0))
	for i in range(1, count):
		var from: Vector2 = boats[i].position
		t._stroke([from, from - Vector2(0, 85), Vector2(from.x, 300)])
		boats[i]._process(0.0)
	t._check(boats.all(func(boat): return boat.on_stream and absf(boat.position.y - 300.0) < 0.1),
		"%d boats can be dragged onto the same dead branch" % count)
	t._check(west.stream_dir() == -1, "The carried boat starts facing the opposing traffic")
	for boat in boats: boat.toggle_mode()
	var clear := true
	var late_distance := PackedFloat32Array()
	late_distance.resize(count)
	for step in 1200:
		for i in count:
			var before: Vector2 = boats[i].position
			boats[i]._process(STEP)
			clear = clear and _hulls_clear(boats)
			if step >= 600: late_distance[i] += before.distance_to(boats[i].position)
	t._check(clear, "%d hulls stay apart throughout recovery" % count)
	var all_moving := true
	for distance in late_distance: all_moving = all_moving and distance > 120.0
	t._check(all_moving, "All %d boats resume motion after the dead branch conflict" % count)


static func _lake_to_stream(t) -> void:
	await t._fresh()
	await BoatSupport.lake(t)
	_draw(t, [[Vector2(640, 40), Vector2(640, 120), Vector2(640, 200), Vector2(640, 300)]])
	var boat := _place(t, BoatSupport.WATER, -PI * 0.5)
	boat.toggle_mode()
	boat._process(0.0)
	t._check(boat.lake_index() >= 0, "A boat placed on the lake sails the lake")
	var net: StreamNetwork = t._world.stream_network()
	var goal_point := Vector2(640, 150)
	t._check(_route_to(t, boat, goal_point), "A route leaves the lake through the mouth into the stream")
	boat._process(STEP)
	t._check(boat._leg_walking, "The boat starts walking its lake leg")
	boat.toggle_mode()
	t._check(boat._net_route.is_empty() and not boat._leg_walking and boat._path.is_empty(), "Switching mode clears both lake and network routes")
	boat.toggle_mode()
	t._check(_route_to(t, boat, goal_point), "A new route can be planned after switching modes")
	var reached := false
	for _step in 800:
		boat._process(STEP)
		if _on_stream(boat) and absf(boat._s_u - net.locate(goal_point, 2.0).u) < 2.0:
			reached = true
			break
	t._check(reached, "The boat sails from the lake up the stream to the point it was routed to")


static func _saving(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	var boat := _place(t, Vector2(300, 300), 0.0)
	boat.toggle_mode()
	boat._process(0.0)
	boat._net_route = []
	for _step in 40: boat._process(STEP)
	var state: Dictionary = boat.capture_state()
	var record: Dictionary = JSON.parse_string(JSON.stringify(state))
	t._check(WorldStore._valid_boats([record]), "A boat on a stream saves a record the store accepts")
	var at := boat.position
	var where := boat._s_u
	for _step in 30: boat._process(STEP)
	boat.restore_state(record)
	t._check(boat.position.distance_to(at) < 0.01 and absf(boat._s_u - where) < 0.01 and boat.on_stream, "A boat on a stream comes back to the same place after loading")
	t._check(boat._s_dir == 1 and boat.speed >= 0.0, "The loaded boat keeps its direction")
	var upgraded: Dictionary = WorldStore._upgrade({"version": 36, "boats": [{"position": [1.0, 2.0], "rotation": 0.0, "mode": "wait", "seed": 1}]})
	t._check(upgraded.version == WorldStore.VERSION and upgraded.boats[0].stream == null and WorldStore._valid_boats(upgraded.boats), "A version 36 boat migrates to version 37 without a stream")
	var broken := record.duplicate(true)
	broken.route = [{"t": "s", "p": 0, "a": where, "b": where + 60.0}]
	broken.leg = 0
	t._check(not WorldStore._valid_boats([broken]), "A v37 stream leg needs both its segment and direction")
	boat.restore_state(broken)
	boat._process(0.0)
	t._check(boat.on_stream and boat.position.distance_to(at) < 0.01 and boat._net_route.is_empty(),
		"A broken route leaves the hull on the stream at its saved position")
	broken.route[0]["segment"] = 900
	broken.route[0]["dir"] = 1
	t._check(WorldStore._valid_boats([broken]), "A structurally valid but stale leg can be decoded")
	boat.restore_state(broken)
	boat._process(0.0)
	var fresh_route := not boat._net_route.any(func(leg): return leg.get("segment") == 900)
	t._check(boat.on_stream and boat.position.distance_to(at) < 0.01 and fresh_route,
		"An old segment index is replaced without moving the valid saved hull")
	var snapshot: Dictionary = WorldStore.capture(t._world)
	snapshot.boats[0] = record
	snapshot.boats.append(record.duplicate(true))
	await t._fresh()
	WorldStore.restore(t._world, snapshot)
	var boats: Array = t._world._boats
	t._check(boats.size() == 2 and boats[0].position.distance_to(at) < 0.01 and _hulls_clear(boats),
		"Loading overlapping legacy boats keeps the first hull and finds a free pose for the second")


static func _pool_restore(t, saved_lane: float) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	t._tool(Action.POND)
	t._stroke([Vector2(400, 300)])
	var boat := _place(t, Vector2(300, 300), 0.0)
	_route_to(t, boat, Vector2(560, 300))
	for _step in 180:
		boat._process(STEP)
		if absf(boat._lateral) >= Boat.POOL_LANE - 0.01: break
	t._check(absf(boat._lateral) >= Boat.POOL_LANE - 0.01, "The restore fixture sails into the full pond lane")
	var lateral := signf(boat._lateral) * saved_lane
	var saved_pose := boat.position + Vector2(0.0, lateral - boat._lateral)
	var state: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(t._world)))
	state.boats[0].position = [saved_pose.x, saved_pose.y]
	state.boats[0].lateral = lateral
	t._check(WorldStore.validate(state), "A saved lane of %.0f units is valid in v37" % saved_lane)
	await t._fresh()
	WorldStore.restore(t._world, state)
	boat = t._world._boats[0]
	boat.set_process(false)
	boat._process(0.0)
	t._check(boat.on_stream and is_equal_approx(boat._lateral, lateral) and boat.position.is_equal_approx(saved_pose),
		"Restoring keeps the exact saved pose in the %.0f-unit lane" % saved_lane)
	t._world._return_to_hand()
	t._stroke([saved_pose])
	t._check(boat.mode == Boat.MODE_WAIT, "The restored boat can anchor in its lane")
	t._world._undo_last_track()
	boat._process(0.0)
	t._check(boat.on_stream and boat.mode == Boat.MODE_SAIL and boat.position.is_equal_approx(saved_pose),
		"Undo restores the same pose and sailing mode in the pond lane")
	t._world._set_season("winter")
	boat._process(STEP)
	t._check(boat.on_stream and boat.frozen and boat.position.is_equal_approx(saved_pose), "The hull stays in its pond lane when it freezes")
	t._world._set_season("summer")
	for _step in 45: boat._process(STEP)
	t._check(boat.sailing() and boat.position.distance_to(saved_pose) > 15.0, "The hull sails away from its lane after thaw")


static func _erasing(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	var boat := _place(t, Vector2(300, 300), 0.0)
	boat.toggle_mode()
	for _step in 20: boat._process(STEP)
	t._check(boat.on_stream and boat.speed > 0.0, "A boat sails on the stream before the stream is erased")
	t._tool(Action.STREAM_ERASE)
	var cut := boat.position.x
	t._stroke([Vector2(cut, 240), Vector2(cut, 360)])
	boat._process(STEP)
	t._check(not boat.on_stream and boat.speed == 0.0 and boat._net_route.is_empty(), "Erasing the stream under the boat stops it at once and drops its route")
	for _step in 10: boat._process(STEP)
	t._check(not boat.sailing(), "A boat left off the water does not sail on")


static func _winter(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	var boat := _place(t, Vector2(300, 300), 0.0)
	var net: StreamNetwork = t._world.stream_network()
	var revision: int = t._world._streams.revision
	t._world._streams.set_preview(PackedVector2Array([Vector2(100, 100), Vector2(200, 100)]))
	t._check(t._world._streams.revision == revision and t._world.stream_network() == net, "A stream preview does not invalidate committed water or its network")
	boat.toggle_mode()
	boat._process(0.5)
	t._check(boat.sailing(), "The stream boat sails in summer")
	t._world._set_season("winter")
	boat._process(0.2)
	var frozen_at := boat.position
	for _step in 20: boat._process(STEP)
	t._check(boat.frozen and boat.position.distance_to(frozen_at) < 0.01, "On winter ice a stream boat stays put")
	t._world._set_season("summer")
	boat._process(0.2)
	for _step in 80: boat._process(STEP)
	t._check(boat.sailing() and boat.position.distance_to(frozen_at) > 20.0, "After the thaw the stream boat sails again")


static func _in_pool(t, boat: Boat) -> bool:
	if not boat.on_stream or boat._s_segment < 0: return false
	return t._world.stream_network().segments[boat._s_segment].pool


static func _pool_spacing(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(70, 325), Vector2(1010, 325)], [Vector2(680, 110), Vector2(680, 325)]])
	t._check(t._world._pond_placement(Vector2(520, 325)).reason == "junction",
		"The passing lane and shoulders cannot share a junction's clearance zone")
	t._check(t._world._pond_placement(Vector2(380, 325)).valid, "A pond beyond the shared junction clearance fits")
	await t._fresh()
	await BoatSupport.lake(t, Vector2(880, 418), Vector2(150, 108))
	_draw(t, [[Vector2(90, 418), Vector2(820, 418)]])
	t._check(t._world._pond_placement(Vector2(560, 418)).reason == "lake",
		"The passing lane and shoulders cannot share a lake mouth's clearance zone")


static func _edited_lane(t, occupied: bool) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 320), Vector2(840, 320)]])
	t._tool(Action.POND)
	t._stroke([Vector2(430, 320)])
	var boat := _place(t, Vector2(270, 320), 0.0)
	_route_to(t, boat, Vector2(650, 320))
	for _step in 180:
		boat._process(STEP)
		if absf(boat._lateral) >= Boat.POOL_LANE - 0.01: break
	boat.toggle_mode()
	boat.speed = 0.0
	var axis := Vector2(boat.position.x, 320.0)
	var parked := boat.position
	t._check(absf(boat._lateral) >= Boat.POOL_LANE - 0.01 and boat.on_stream, "The editing fixture anchors in a pond lane")
	var boats: Array = [boat]
	if occupied:
		var blocker := _place(t, Vector2(690, 320), 0.0)
		blocker.teleport(axis + Vector2(77.0, 0.0))
		boats.append(blocker)
		t._check(_hulls_clear(boats) and Art.hulls_overlap(axis, boat.rotation, blocker.position, blocker.rotation),
			"The second hull blocks only the prospective centre-line pose")
	t._world._streams.pools = []
	t._world._streams.refresh()
	boat._process(0.0)
	if occupied:
		t._check(not boat.on_stream and boat.position == parked and boat.capture_state().stream == null and _hulls_clear(boats),
			"A boat with an occupied centre line is detached at its safe pose")
		return
	t._check(boat.on_stream and boat.position.distance_to(axis) < 0.01 and is_zero_approx(boat._lateral),
		"Removing a pond seats its anchored boat on the free centre line")
	var reversed: PackedVector2Array = t._world._streams.paths[0].duplicate()
	reversed.reverse()
	boat._s_turning = true
	t._world._streams.replace([reversed])
	boat._process(0.0)
	t._check(boat.stream_dir() == -1 and not boat._s_turning and boat.position.distance_to(axis) < 0.01,
		"Reversing the edited stream rebinds heading without keeping an obsolete turn")


static func _water_cycle(t, channels: int) -> StreamNetwork:
	await t._fresh()
	await BoatSupport.lake(t, Vector2(230, 360), Vector2(173, 162))
	await BoatSupport.lake(t, Vector2(1020, 360), Vector2(173, 162))
	var paths: Array = [
		PackedVector2Array([Vector2(290, 290), Vector2(490, 175), Vector2(760, 175), Vector2(955, 290)]),
		PackedVector2Array([Vector2(290, 430), Vector2(490, 545), Vector2(760, 545), Vector2(955, 430)])
	]
	if channels > 2: paths.append(PackedVector2Array([Vector2(310, 360), Vector2(940, 360)]))
	t._world._streams.replace(paths)
	return t._world.stream_network()


static func _lake_cycle(t) -> void:
	var net := await _water_cycle(t, 2)
	t._check(_count_kind(net, "mouth") == 4, "Two streams make a cycle between two lakes")
	if _count_kind(net, "mouth") != 4: return
	var boat := _place(t, Vector2(240, 360), 0.0)
	var blocked_mouth: int = net.segments[net.path_segments[0][-1]].to
	var blocker := _place(t, net.point_at(0, net.length_of(0) - 68.0), 0.0)
	var traffic = t._world.stream_traffic()
	t._check(traffic.passage_blocked(blocked_mouth, boat) and not traffic.lake_blocked(1, boat),
		"One blocked mouth still leaves the destination lake slot free")
	boat.toggle_mode()
	var goal := {"kind": "lake", "lake": 1, "part": net.lake_navs[1].part_at(Vector2(1010, 360)), "pos": Vector2(1010, 360)}
	var route := net.plan(boat._plan_start(), goal,
		func(id, dir): return traffic.segment_blocked(id, dir, boat),
		func(lake): return traffic.lake_blocked(lake, boat),
		func(node): return traffic.passage_blocked(node, boat))
	t._check(route.any(func(leg): return leg.t == "s" and leg.p == 1)
		and not route.any(func(leg): return leg.t == "s" and leg.p == 0),
		"The planner chooses the other mouth of the same destination lake")
	boat._net_route = route
	var arrived := false
	var clear := true
	for _step in 900:
		boat._process(STEP)
		clear = clear and _hulls_clear([boat, blocker])
		if boat.lake_index() == 1:
			arrived = true
			break
	t._check(arrived and clear, "The alternate mouth brings the boat safely into the second lake")


static func _eight_boats(t) -> void:
	var net := await _water_cycle(t, 3)
	t._check(_count_kind(net, "mouth") == 6, "The eight-boat network has three waterways between its two lakes")
	if _count_kind(net, "mouth") != 6: return
	var boats: Array = [_place(t, Vector2(230, 360), 0.0), _place(t, Vector2(1020, 360), PI)]
	for path in 3:
		var length := net.length_of(path)
		var heading := 0.0 if path != 1 else PI
		for fraction in [0.33, 0.67]:
			boats.append(_place(t, net.point_at(path, length * fraction), heading))
	t._check(t._world._boats.size() == 8, "The fixture places all eight boats through the game tool")
	if t._world._boats.size() != 8: return
	for boat in boats: boat.toggle_mode()
	var result := _run_traffic(boats, 1500, 850)
	t._check(result.clear, "All eight hulls stay apart between the two lakes")
	t._check(result.unique_lakes, "The two lake slots never have a second autonomous holder")
	t._check(Array(result.distances).all(func(distance): return distance > 65.0),
		"All eight boats keep sailing in the second half of the run")


static func _ponds(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	var fits: Dictionary = t._world._pond_placement(Vector2(400, 300))
	t._check(fits.valid, "A passing pool fits a straight stream away from its ends")
	var course := StreamNetwork.pool_course(fits.position, t._world._streams.paths)
	t._check(fits.pond_water == PondArt.outline(course) and fits.pond_bank == PondArt.outline(course, PondArt.BANK_GROW),
		"The placement preview uses the widened water and banks")
	t._check(t._world._pond_placement(Vector2(120, 300)).reason == "end", "A pool too close to the end of a stream is refused")
	t._check(t._world._pond_placement(Vector2(400, 380)).reason == "missing", "A pool is not put on the land beside the stream")
	t._tool(Action.POND)
	t._stroke([Vector2(400, 300)])
	t._check(t._world._streams.pools.size() == 1, "A tap places the pool on the stream")
	t._check(t._world._pond_placement(Vector2(430, 300)).reason == "overlap", "A second pool cannot overlap the first")
	t._world._undo_last_track()
	t._check(t._world._streams.pools.is_empty(), "Undo removes the pool")
	t._world._redo_last_action()
	t._check(t._world._streams.pools.size() == 1, "Redo puts the pool back")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(t._world)))
	t._check(WorldStore.validate(saved) and saved.pools.size() == 1, "A saved world keeps its passing pool")
	await t._fresh()
	WorldStore.restore(t._world, saved)
	t._check(t._world._streams.pools.size() == 1 and t._world._pond_placement(Vector2(400, 300)).reason == "overlap", "A loaded pool is back on its stream")
	var upgraded: Dictionary = WorldStore._upgrade({"version": 36, "boats": []})
	t._check(upgraded.pools is Array and upgraded.pools.is_empty(), "A version 36 world migrates to version 37 without pools")
	# The same limit applies to placement and save validation, including at the UI boundary.
	while t._world._streams.pools.size() < WorldStore.MAX_POOLS:
		t._world._streams.pools.append(Vector2(400, 300))
	t._check(t._world._pond_placement(Vector2(400, 300)).reason == "limit", "A seventeenth pool is refused before it can invalidate autosave")
	t._world._place_pond(Vector2(400, 300))
	t._check(t._world._streams.pools.size() == WorldStore.MAX_POOLS and WorldStore.validate(WorldStore.capture(t._world)), "Refused pool leaves a saveable world")
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	t._tool(Action.POND)
	t._stroke([Vector2(400, 300)])
	t._tool(Action.STREAM_ERASE)
	t._mouse(true, t._screen(Vector2(400, 300)))
	t._world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	t._mouse(false, t._screen(Vector2(400, 300)))
	t._check(t._world._streams.pools.size() == 1, "Cancelling water erasing restores the removed pool")
	t._stroke([Vector2(400, 230), Vector2(400, 370)])
	t._check(t._world._streams.pools.is_empty(), "Erasing the stream under a pool removes the pool")


static func _passing(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	t._tool(Action.POND)
	t._stroke([Vector2(400, 300)])
	var east := _place(t, Vector2(250, 300), 0.0)
	var west := _place(t, Vector2(550, 300), PI)
	t._check(_route_to(t, east, Vector2(560, 300), true) and _route_to(t, west, Vector2(240, 300), true), "Two boats on one stream are routed through the pool to each other's side")
	var gap := INF
	var bank_gap := INF
	var course := StreamNetwork.pool_course(t._world._streams.pools[0], t._world._streams.paths)
	var water := PondArt.outline(course)
	var lanes_apart := true
	var in_pool_together := false
	var passed := false
	var east_reached := false
	var west_reached := false
	for _step in 300:
		east._process(STEP)
		gap = minf(gap, _hull_gap(east, west))
		west._process(STEP)
		gap = minf(gap, _hull_gap(east, west))
		if absf(east.position.x - 400.0) < 15.0 and absf(west.position.x - 400.0) < 15.0:
			bank_gap = minf(bank_gap, minf(_edge_gap(_hull(east), water), _edge_gap(_hull(west), water)))
		if _in_pool(t, east) and _in_pool(t, west) and absf(east._lateral) >= Boat.POOL_LANE - 0.1 and absf(west._lateral) >= Boat.POOL_LANE - 0.1:
			in_pool_together = true
			lanes_apart = lanes_apart and east._lateral * west._lateral < 0.0
		if east.position.x > west.position.x: passed = true
		if passed and east.position.x > 540.0: east_reached = true
		if passed and west.position.x < 260.0: west_reached = true
		if east_reached and west_reached: break
	t._check(in_pool_together, "Two boats meet inside the pool")
	t._check(gap >= 23.5 and gap <= 25.0, "The closest hull edges on the entire straight pass are %.2f units apart" % gap)
	t._check(bank_gap >= 13.0 and bank_gap <= 15.0, "The passing hulls leave %.2f units to the bank in the middle" % bank_gap)
	t._check(lanes_apart, "Each boat keeps to its own side of the pool")
	t._check(passed and east_reached and west_reached, "Both boats pass each other and then reach the far side they were routed to")


static func _curved_pool(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 280), Vector2(260, 280), Vector2(380, 294),
		Vector2(515, 333), Vector2(665, 360), Vector2(820, 360)]])
	var net: StreamNetwork = t._world.stream_network()
	var middle := net.length_of(0) * 0.5
	var centre := net.point_at(0, middle)
	t._tool(Action.POND)
	t._stroke([centre])
	t._check(t._world._streams.pools.size() == 1, "A passing pond fits on a gentle curve")
	if t._world._streams.pools.is_empty(): return
	net = t._world.stream_network()
	var course := StreamNetwork.pool_course(t._world._streams.pools[0], t._world._streams.paths)
	var water := PondArt.outline(course)
	var first := net.point_at(0, middle - 150.0)
	var last := net.point_at(0, middle + 150.0)
	var east := _place(t, first, 0.0)
	var west := _place(t, last, PI)
	var valid := _route_to(t, east, last, true) and _route_to(t, west, first, true)
	t._check(valid, "The two boats can plan opposite lanes around the curve")
	var contained := true
	var gap := INF
	var together := false
	for _step in 180:
		for boat in [east, west]:
			boat._process(STEP)
			gap = minf(gap, _hull_gap(east, west))
			if absf(boat._s_u - middle) > StreamNetwork.POOL_HALF + StreamNetwork.POOL_BLEND: continue
			for vertex in _hull(boat):
				if not Geometry2D.is_point_in_polygon(vertex, water) and net.locate(vertex, 20.1).is_empty(): contained = false
		together = together or (_in_pool(t, east) and _in_pool(t, west))
	t._check(contained and together, "The curved water contains both hulls throughout the passing lanes and their approaches")
	t._check(gap >= 18.0 and east._s_u > west._s_u, "The closest hull edges on the curved pass are %.2f units apart" % gap)


static func _waiting(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	t._tool(Action.POND)
	t._stroke([Vector2(300, 300)])
	var parked := _place(t, Vector2(480, 300), 0.0)
	var waiter := _place(t, Vector2(200, 300), 0.0)
	t._check(_route_to(t, waiter, Vector2(560, 300), true), "A boat sailing east is routed past the pool, to where the stationary boat stands")
	var turned := false
	# Ten seconds of waiting: the pool is the place to wait, and the boat keeps its goal.
	for _step in 100:
		waiter._process(STEP)
		turned = turned or waiter._s_turning or waiter._s_dir < 0
	t._check(_in_pool(t, waiter) and not turned and waiter._s_u > 180.0, "A boat with the way blocked waits in the pool and does not turn round")
	t._check(parked.position.distance_to(Vector2(480, 300)) < 0.01, "The stationary boat stays where it was put")
	t._check(_route_to(t, parked, Vector2(120, 300), true), "The stationary boat is sailed away west, through the pool")
	var passed := false
	for _step in 900:
		parked._process(STEP)
		waiter._process(STEP)
		if waiter.position.x > 420.0:
			passed = true
			break
	t._check(passed, "Once the oncoming boat has gone by, the waiting boat sails on")


static func _wait_indicator(t) -> void:
	# Short wait (< 3 s) never triggers the hourglass.
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)], [Vector2(500, 100), Vector2(500, 300)]])
	t._tool(Action.POND)
	t._stroke([Vector2(300, 300)])
	var parked := _place(t, Vector2(560, 300), 0.0)
	var waiter := _place(t, Vector2(200, 300), 0.0)
	t._check(_route_to(t, waiter, Vector2(620, 300), true), "Waiter is routed past the pool")
	for _step in 80:
		waiter._process(STEP)
		if _in_pool(t, waiter) and waiter.speed < 0.01: break
	var shown_early := waiter.waiting()
	for _step in 10:
		waiter._process(STEP)
		shown_early = shown_early or waiter.waiting()
	t._check(not shown_early and waiter.mode_icon() == "sail", "A short wait under 3 s keeps the sailing waves")
	parked.teleport(Vector2(500, 140))
	var sailed_on := false
	for _step in 120:
		waiter._process(STEP)
		shown_early = shown_early or waiter.waiting()
		if waiter.position.x > 420.0:
			sailed_on = true
			break
	t._check(sailed_on and not shown_early, "After a short stop the boat resumes sailing without flashing the hourglass")

	# Long wait (> 3 s) shows the hourglass, anchor still takes precedence, and moving restores waves.
	await t._fresh()
	_draw(t, [[Vector2(100, 300), Vector2(700, 300)]])
	t._tool(Action.POND)
	t._stroke([Vector2(300, 300)])
	parked = _place(t, Vector2(480, 300), 0.0)
	waiter = _place(t, Vector2(200, 300), 0.0)
	_route_to(t, waiter, Vector2(560, 300), true)
	for _step in 80:
		waiter._process(STEP)
		if _in_pool(t, waiter) and waiter.speed < 0.01: break
	for _step in 40:
		parked._process(STEP)
		waiter._process(STEP)
	t._check(waiter.waiting() and waiter.mode_icon() == "hourglass", "Waiting over 3 s in the pool shows the hourglass")
	t._check(not parked.waiting() and parked.mode_icon() == "wait", "An anchored boat keeps the anchor icon even after standing still")
	waiter.toggle_mode()
	t._check(not waiter.waiting() and waiter.mode_icon() == "wait", "Switching a waiting boat to anchor shows the anchor immediately")
	_route_to(t, waiter, Vector2(560, 300), true)
	for _step in 40:
		waiter._process(STEP)
	t._check(waiter.waiting() and waiter.mode_icon() == "hourglass", "Resuming sail while still blocked shows the hourglass again after 3 s")
	_route_to(t, parked, Vector2(120, 300), true)
	var restored_waves := false
	for _step in 400:
		parked._process(STEP)
		waiter._process(STEP)
		if waiter.speed > Boat.WAIT_MOVE_SPEED and not waiter.waiting() and waiter.mode_icon() == "sail":
			restored_waves = true
			break
	t._check(restored_waves, "As soon as the waiting boat moves on, the indicator returns to waves")


static func _three_in_a_pool(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(60, 300), Vector2(740, 300)]])
	t._tool(Action.POND)
	t._stroke([Vector2(400, 300)])
	var boats: Array = [_place(t, Vector2(120, 300), 0.0), _place(t, Vector2(250, 300), 0.0), _place(t, Vector2(600, 300), PI)]
	for boat in boats: boat.toggle_mode()
	var result := _run_traffic(boats, 1000, 500)
	var moving := 0
	for distance in result.distances:
		if distance > 60.0: moving += 1
	t._check(result.clear, "Three boats sharing a stream with one pool never overlap")
	t._check(moving == boats.size(), "Three boats with one pool never deadlock: each keeps moving")


## The ordinary construction tools use the same deck and ramp as the 3D view.
static func _decks(t) -> void:
	var hull_top: float = BoatModels.new().boat(0, 0).get_aabb().end.y
	var rig_top: float = BoatModels.MAST_FOOT_Y + (BoatModels.new().rig(0, 0).get_aabb().end.y - BoatModels.MAST_FOOT_Y) * BoatModels.LOW_SCALE
	t._check(absf(hull_top - StreamNetwork.BOAT_TOP) < 0.01 and rig_top <= hull_top, "The fully folded rig clears any deck that clears the raised bow")
	for fixture in [{"tool": Action.WALKWAY, "kind": "walk"}, {"tool": Action.ROAD, "kind": "road"}, {"tool": Action.TRACK, "kind": "rail"}]:
		await t._fresh()
		_draw(t, [[Vector2(100, 320), Vector2(770, 320)]])
		var boat := _place(t, Vector2(420, 320), 0.0)
		var kind: String = fixture.kind
		var world = t._world
		t._tool(fixture.tool)
		# Long enough for the gentle stream ramps on both sides.
		t._stroke([Vector2(420, 125), Vector2(420, 545)])
		var net: StreamNetwork = world.stream_network()
		t._check(net.barriers.is_empty() and net.deck_distance(0, 320.0) == 0.0,
			"The %s deck is detected above its channel without introducing a barrier" % kind)
		if kind != "walk":
			var low := StreamNetwork.new()
			var test_deck := {"kind": kind, "points": PackedVector2Array([Vector2(420, 250), Vector2(420, 390)]),
				"heights": PackedFloat32Array([0.35, 0.35])}
			low.build(world._streams.paths, [], Callable(), [], [test_deck])
			t._check(world._new_barrier_over_boat(net, low),
				"A genuinely low %s deck is caught by the same construction guard" % kind)
		t._check(boat.mast_fold() == 1.0, "Building the %s deck immediately folds the moored rig" % kind)
		world.set_simulation_paused(true)
		boat._process(0.0)
		t._check(boat.mast_fold() == 1.0 and boat.position.distance_to(Vector2(420, 320)) < 0.01,
			"The anchored boat stays folded under the %s deck even with simulation paused" % kind)
		world.set_simulation_paused(false)
		if kind == "walk":
			var h: float = world._walkways.crossing_height_at(Vector2(420, 320))
			t._check(is_equal_approx(h, BridgeProfile.STREAM_WALK_HEIGHT)
				and world._walkways.crossing_height_at(Vector2(420, 263)) > 0.002,
				"A walker follows the raised plank deck and slope")
		else:
			_check_raised_vehicle(t, kind, world)
		var old: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(world)))
		boat.teleport(Vector2(230, 320))
		t._check(_route_to(t, boat, Vector2(665, 320)), "A route runs through the %s deck" % kind)
		var folded := false
		var unsafe := false
		var raised := false
		for _step in 240:
			boat._process(STEP)
			if net.deck_distance(boat._s_path, boat._s_u) <= 0.0:
				folded = folded or boat.mast_fold() == 1.0
				unsafe = unsafe or boat.mast_fold() < 1.0
			if boat.position.x > 540.0 and boat.mast_fold() < 0.001: raised = true
			if boat.position.x > 650.0: break
		t._check(folded and not unsafe and raised and boat.position.x > 650.0,
			"The boat passes the %s deck with its mast down throughout the clearance zone, then raises it" % kind)
		if kind == "rail":
			old.version = 36
			await t._fresh()
			WorldStore.restore(t._world, WorldStore._upgrade(old))
			var restored := t._world._boats[0] as Boat
			restored._process(0.0)
			t._check(restored.mast_fold() == 1.0 and t._world.stream_network().barriers.is_empty(),
				"A version 36 world derives the raised rail deck on load")


## A low rail deck over a lake folds the rig of a boat sailing on the lake,
## in time and throughout the passage, like a stream deck does.
static func _lake_deck(t) -> void:
	await t._fresh()
	await BoatSupport.lake(t)
	var boat := _place(t, Vector2(640, 380), 0.0)
	t._tool(Action.TRACK)
	t._stroke([Vector2(640, 190), Vector2(640, 570)])
	var world = t._world
	var net: StreamNetwork = world.stream_network()
	t._check(not net.lake_deck_zones.is_empty() and net.barriers.is_empty(),
		"The low rail deck over the lake is a fold zone without a barrier")
	t._check(boat.mast_fold() == 1.0, "Building the lake deck immediately folds the moored rig")
	boat.teleport(Vector2(500, 380))
	if not boat.sailing(): boat.toggle_mode()
	boat._target = Vector2(790, 380)
	boat._path = PackedVector2Array()
	boat._waypoint = 0
	var folded := false
	var unsafe := false
	var raised := false
	var furthest := 0.0
	for _step in 300:
		boat._process(STEP)
		furthest = maxf(furthest, boat.position.x)
		if absf(boat.position.x - 640.0) < 24.0:
			folded = folded or boat.mast_fold() == 1.0
			unsafe = unsafe or boat.mast_fold() < 1.0
		if boat.position.x > 730.0 and boat.mast_fold() < 0.001: raised = true
		if raised or boat.position.x > 790.0: break
	t._check(folded and not unsafe and raised and furthest > 700.0,
		"A boat sails under the lake deck with its mast down throughout, then raises it (furthest %.1f)" % furthest)


static func _skew_deck(t) -> void:
	await t._fresh()
	var centre := Vector2(420, 320)
	_draw(t, [[Vector2(100, 320), Vector2(770, 320)]])
	var along := Vector2.from_angle(PI / 6.0)
	t._tool(Action.WALKWAY)
	t._stroke([centre - along * 145.0, centre + along * 145.0])
	var world = t._world
	var net: StreamNetwork = world.stream_network()
	t._check(world.world_state.walkway_footbridges.size() == 1 and net.barriers.is_empty(),
		"A footbridge at 30 degrees clears the whole strip used by the boat")
	var boat := _place(t, Vector2(225, 320), 0.0)
	var routed := _route_to(t, boat, Vector2(650, 320))
	var folded := false
	for _step in 225:
		boat._process(STEP)
		if absf(boat.position.x - centre.x) < 15.0 and boat.mast_fold() == 1.0: folded = true
		if boat.position.x >= 640.0: break
	t._check(routed and folded and boat.position.x >= 640.0, "A boat sails under the skew deck with the rig folded")
	for kind in ["walk", "road", "rail"]:
		var low := StreamNetwork.new()
		var deck := {"kind": kind, "points": PackedVector2Array([centre - along * 55.0, centre, centre + along * 55.0]),
			"heights": PackedFloat32Array([0.20, 0.56, 0.20])}
		low.build(world._streams.paths, [], Callable(), [], [deck])
		t._check(low.barriers.size() == 1, "The dipping %s edge blocks a boat despite adequate height at the stream axis" % kind)


static func _nearby_footbridges(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(100, 260), Vector2(750, 260)], [Vector2(100, 360), Vector2(750, 360)]])
	t._tool(Action.WALKWAY)
	t._stroke([Vector2(420, 140), Vector2(420, 490)])
	var world = t._world
	t._check(world.world_state.walkway_footbridges.size() == 2 and world.stream_network().barriers.is_empty(),
		"Two crossings separated by 60 units of dry land keep their own navigable decks")
	var person := Main.Cargo.new()
	person.character_kind = "person"
	world._cargo_layer.add_child(person)
	world._cargo.append(person)
	person.position = Vector2(420, 260)
	var poses: Array = world.world_state.read_payloads_run()
	t._check(not poses.is_empty() and not poses[-1].moving and poses[-1].height > 0.25,
		"A figure at rest stands on the raised footbridge")


static func _ground_walkway_at_mouth(t) -> void:
	await t._fresh()
	var world = t._world
	world._streams.lakes = [PackedVector2Array([Vector2(620, 200), Vector2(890, 200), Vector2(890, 480), Vector2(620, 480)])]
	world._streams.refresh()
	_draw(t, [[Vector2(100, 320), Vector2(620, 320)]])
	var boat := _place(t, Vector2(596, 320), 0.0)
	t._tool(Action.WALKWAY)
	t._stroke([Vector2(614, 190), Vector2(614, 490)])
	t._check(world._walkways.paths.is_empty() and world.stream_network().barriers.is_empty() and boat.on_stream,
		"A ground path at the mouth cannot be built over a moored hull")
	boat.teleport(Vector2(330, 320))
	boat._process(0.0)
	t._tool(Action.WALKWAY)
	t._stroke([Vector2(614, 190), Vector2(614, 490)])
	var net: StreamNetwork = world.stream_network()
	t._check(world._walkways.paths.size() == 1 and world.world_state.walkway_footbridges.is_empty() and net.barriers.size() == 1,
		"The mouth path needs a boat barrier even without a raised footbridge")
	t._check(not _route_to(t, boat, Vector2(745, 320), true), "A route to a lake may not cross the ground path")


static func _pond_decks(t) -> void:
	await t._fresh()
	var world = t._world
	_draw(t, [[Vector2(100, 320), Vector2(880, 320)]])
	var centre := Vector2(490, 320)
	t._tool(Action.POND)
	t._stroke([centre])
	t._check(world._streams.pools.size() == 1, "A pond exists before each construction attempt")
	for tool in [Action.TRACK, Action.ROAD, Action.WALKWAY]:
		t._tool(tool)
		t._stroke([Vector2(490, 165), Vector2(490, 475)])
	t._check(world._tracks.is_empty() and world._roads.paths.is_empty() and world._walkways.paths.is_empty(),
		"All three tools refuse a deck across the pond")
	t._tool(Action.ROAD)
	t._stroke([Vector2(368, 394), Vector2(612, 394)])
	t._check(world._roads.paths.is_empty() and world._toolbar._play_notice.text == world.ROAD_POND_NOTICE,
		"A road edge cannot overhang the pond bank, and the child hears why")
	t._tool(Action.ROAD)
	t._stroke([Vector2(368, 404), Vector2(612, 404)])
	t._check(world._roads.paths.is_empty(), "The 3D asphalt of a road 84 from the axis would reach the pond bank")
	t._tool(Action.ROAD)
	t._stroke([Vector2(368, 420), Vector2(612, 420)])
	t._check(world._roads.paths.size() == 1 and world.stream_network().barriers.is_empty(),
		"A road whose asphalt stays beside the pond bank is built without blocking the pond")
	world._undo_last_track()
	world._roads.replace([PackedVector2Array([Vector2(490, 165), Vector2(490, 475)])])
	var saved: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(world)))
	await t._fresh()
	world = t._world
	WorldStore.restore(world, saved)
	var net: StreamNetwork = world.stream_network()
	var boat := _place(t, Vector2(220, 320), 0.0)
	t._check(world._streams.pools.size() == 1 and world._roads.paths.size() == 1 and net.barriers.any(func(barrier): return barrier.kind == "pond"),
		"A saved road and pond are preserved and the conflict blocks the channel")
	t._check(not _route_ok(t, boat, Vector2(760, 320)), "A boat cannot plan a lane through a legacy deck in the pond")


static func _deck_history(t) -> void:
	await t._fresh()
	var world = t._world
	_draw(t, [[Vector2(100, 320), Vector2(770, 320)]])
	var boat := _place(t, Vector2(420, 320), 0.0)
	t._tool(Action.WALKWAY)
	t._stroke([Vector2(420, 175), Vector2(420, 455)])
	t._check(boat.mast_fold() == 1.0, "An active bridge folds the rig on the moored boat")
	world._undo_last_track()
	boat._process(0.0)
	t._check(world._walkways.paths.is_empty() and boat.mast_fold() == 0.0 and boat.on_stream, "Undo removes the deck above the boat")
	world._redo_last_action()
	boat._process(0.0)
	t._check(world._walkways.paths.size() == 1 and boat.mast_fold() == 1.0 and boat.on_stream, "Redo restores the passing deck above the boat")
	t._tool(Action.WALKWAY_ERASE)
	t._stroke([Vector2(350, 320), Vector2(470, 320)])
	for _step in 6: boat._process(STEP)
	t._check(world.stream_network().deck_arcs.is_empty() and boat.mast_fold() == 0.0 and boat.on_stream,
		"Erasing the bridge approach removes the deck while keeping the moored boat")


static func _rail_ramp_crossing(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(110, 320), Vector2(790, 320)]])
	var world = t._world
	var track := Main.Track.new()
	track.points = PackedVector2Array([Vector2(450, 145), Vector2(450, 660)])
	track.finalize()
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._refresh_station_stops()
	t._tool(Action.ROAD)
	t._stroke([Vector2(280, 394), Vector2(630, 394)])
	t._check(world._roads.paths.is_empty() and world._roads.crossings.is_empty(),
		"A new level crossing cannot cut the rail approach")
	t._tool(Action.ROAD)
	t._stroke([Vector2(280, 508), Vector2(630, 508)])
	t._check(world._roads.paths.is_empty() and world._toolbar._play_notice.text.contains("nájezdem"),
		"A crossing 120 units past the deck still lies on the long gentle stream ramp")
	t._tool(Action.ROAD)
	t._stroke([Vector2(280, 575), Vector2(630, 575)])
	t._check(world._roads.paths.size() == 1 and world._roads.crossings.size() == 1,
		"The same road can cross after the rail approach")
	# The road ramp of a stream road bridge is protected the same way.
	await t._fresh()
	_draw(t, [[Vector2(110, 320), Vector2(790, 320)]])
	world = t._world
	t._tool(Action.ROAD)
	t._stroke([Vector2(450, 120), Vector2(450, 600)])
	t._check(world._roads.paths.size() == 1 and not world._roads.bridges.is_empty(),
		"A road crosses the stream on its own bridge (roads %d, bridges %d)" % [world._roads.paths.size(), world._roads.bridges.size()])
	t._tool(Action.TRACK)
	t._stroke([Vector2(200, 386), Vector2(700, 386)])
	t._check(world._tracks.is_empty(), "A track cannot cross the road on its stream deck beyond the water")
	t._tool(Action.TRACK)
	t._stroke([Vector2(200, 430), Vector2(700, 430)])
	t._check(world._tracks.is_empty(), "A track cannot cross the road on its stream ramp")
	t._tool(Action.TRACK)
	t._stroke([Vector2(200, 575), Vector2(700, 575)])
	t._check(world._tracks.size() == 1 and world._roads.crossings.size() == 1, "The track crosses the road past its ramp")


## A branch or a stream drawn later obeys the same deck rules as a new track.
static func _later_edits(t) -> void:
	await t._fresh()
	var world = t._world
	_draw(t, [[Vector2(100, 320), Vector2(1100, 320)]])
	t._tool(Action.POND)
	t._stroke([Vector2(600, 320)])
	t._tool(Action.TRACK)
	t._stroke([Vector2(150, 560), Vector2(1150, 560)])
	t._check(world._streams.pools.size() == 1 and world._tracks.size() == 1, "A pond and a track below it are ready")
	t._tool(Action.TRACK)
	t._stroke([Vector2(600, 560), Vector2(600, 400), Vector2(600, 150)])
	t._check(world._tracks.size() == 1 and world._switches.is_empty() and world._toolbar._play_notice.text == world.POND_BRIDGE_NOTICE,
		"A branch across the pond is refused like any new track (tracks %d)" % world._tracks.size())
	# Water drawn later may not lift an existing station onto a ramp.
	await t._fresh()
	world = t._world
	t._tool(Action.TRACK)
	t._stroke([Vector2(150, 430), Vector2(1150, 430)])
	t._tool(Action.STATION)
	t._stroke([Vector2(900, 400)])
	var stations: int = world._all_stations().size()
	t._tool(Action.STREAM)
	t._stroke([Vector2(650, 180), Vector2(650, 580)])
	t._check(stations == 1 and world._streams.paths.is_empty() and world._toolbar._play_notice.text == world.WATER_RAMP_NOTICE,
		"A stream whose bridge ramp would reach the station is refused, and nothing is removed (stations %d, streams %d, bridges %d, dock %.0f, notice '%s')" % [world._all_stations().size(), world._streams.paths.size(), world._streams.bridges.size(), world._all_stations()[0].dock_offset if stations > 0 else -1.0, world._toolbar._play_notice.text])
	t._tool(Action.STREAM)
	t._stroke([Vector2(420, 180), Vector2(420, 580)])
	t._check(world._streams.paths.size() == 1 and world._all_stations().size() == 1, "The same stream fits further from the station")


## A road or a path along the stream, on the ground beside the water, is no low deck.
static func _ground_beside_stream(t) -> void:
	var stream := [PackedVector2Array([Vector2(100, 320), Vector2(770, 320)])]
	for fixture in [
			{"kind": "road", "offset": 52.0, "barrier": false},
			{"kind": "road", "offset": 44.0, "barrier": true},
			{"kind": "walk", "offset": 25.0, "barrier": false},
			{"kind": "walk", "offset": 12.0, "barrier": true}]:
		var y: float = 320.0 + float(fixture.offset)
		var deck := {"kind": fixture.kind, "points": PackedVector2Array([Vector2(150, y), Vector2(720, y)]), "heights": PackedFloat32Array([0.0, 0.0])}
		var net := StreamNetwork.new()
		net.build(stream, [], Callable(), [], [deck])
		t._check(net.barriers.is_empty() != bool(fixture.barrier),
			"A ground %s %.0f from the stream axis %s" % [fixture.kind, fixture.offset, "enters the water and blocks it" if fixture.barrier else "leaves the channel open"])
	var raised := StreamNetwork.new()
	raised.build(stream, [], Callable(), [], [{"kind": "road", "points": PackedVector2Array([Vector2(150, 364), Vector2(720, 364)]), "heights": PackedFloat32Array([0.2, 0.2])}])
	t._check(raised.barriers.size() == 1, "A low raised deck still counts with its full beam width")
	await t._fresh()
	_draw(t, [[Vector2(100, 320), Vector2(770, 320)]])
	var world = t._world
	var boat := _place(t, Vector2(420, 320), 0.0)
	t._tool(Action.ROAD)
	t._stroke([Vector2(150, 364), Vector2(720, 364)])
	# So close to the water the road runs on a raised deck along the bank; that deck clears the boat.
	t._check(world._roads.paths.size() == 1 and world.stream_network().barriers.is_empty() and boat.on_stream,
		"A road along the stream is built beside a moored boat without a barrier (roads %d, barriers %d, notice '%s')" % [world._roads.paths.size(), world.stream_network().barriers.size(), world._toolbar._play_notice.text])


## Platforms and engine sheds stand on the ground, never on a bridge ramp.
static func _ramp_buildings(t) -> void:
	await t._fresh()
	_draw(t, [[Vector2(300, 110), Vector2(300, 560)]])
	var world = t._world
	t._tool(Action.TRACK)
	t._stroke([Vector2(120, 360), Vector2(1150, 360)])
	t._check(world._tracks.size() == 1 and world._streams.bridges.size() == 1,
		"A track crosses the stream on a derived bridge (tracks %d, bridges %d)" % [world._tracks.size(), world._streams.bridges.size()])
	if world._tracks.size() != 1 or world._streams.bridges.size() != 1: return
	var track: Main.Track = world._tracks[0]
	var crossing: float = world._streams.bridges[0].dock_offset
	var x_near := track.to_global(track.curve.sample_baked(crossing + 300.0)).x
	var x_far := track.to_global(track.curve.sample_baked(crossing + 500.0)).x
	var stations: int = world._all_stations().size()
	t._tool(Action.STATION)
	t._stroke([Vector2(x_near, 330)])
	t._check(world._all_stations().size() == stations and world._toolbar._play_notice.text == world.RAMP_STATION_NOTICE,
		"A station on the stream ramp is refused with a short reason (%d stations, notice '%s')" % [world._all_stations().size(), world._toolbar._play_notice.text])
	t._tool(Action.STATION)
	t._stroke([Vector2(x_far, 330)])
	t._check(world._all_stations().size() == stations + 1, "The same station fits past the ramp")
	var depots: int = world._features.filter(func(feature): return feature.kind == "depot").size()
	var start: Vector2 = track.to_global(track.curve.sample_baked(0.0))
	t._tool(Action.DEPOT)
	t._stroke([start])
	t._check(world._features.filter(func(feature): return feature.kind == "depot").size() == depots and world._toolbar._play_notice.text == world.RAMP_DEPOT_NOTICE,
		"An engine shed at a track end on the stream ramp is refused with a short reason (notice '%s')" % world._toolbar._play_notice.text)


static func _check_raised_vehicle(t, kind: String, world) -> void:
	var view := Main.ViewMode.View.new()
	world.add_child(view)
	var infrastructure: Main.Infrastructure = view.infrastructure
	infrastructure.configure(view, world.world_state.read_geometry(), world.world_state.read_crossings())
	var pose := Main.WorldState.VehiclePose.new()
	var midpoint := 0.0
	var entry := 0.0
	var length := 0.0
	if kind == "rail":
		var track: Main.Track = world._tracks[0]
		pose.track_id = track.get_instance_id()
		var span: Dictionary = infrastructure.rail_spans[pose.track_id][0]
		midpoint = span.center
		entry = maxf(5.0, midpoint - float(span.half) - 20.0)
		length = track.length()
		pose.track_offset = midpoint
		pose.transform = infrastructure.sample(pose.track_id, midpoint)
	else:
		pose.road = 0
		var span: Dictionary = infrastructure.road_spans[0][0]
		var curve: Curve2D = infrastructure.road_curves[0]
		midpoint = span.center
		entry = maxf(5.0, midpoint - float(span.half) - 20.0)
		length = curve.get_baked_length()
		pose.road_offset = midpoint
		pose.transform = curve.sample_baked_with_rotation(midpoint)
	var deck := infrastructure.pose_frame(pose)
	pose.track_offset = entry
	pose.road_offset = entry
	pose.transform = infrastructure.sample(pose.track_id, entry) if kind == "rail" else infrastructure.road_curves[0].sample_baked_with_rotation(entry)
	var ramp := infrastructure.pose_frame(pose)
	pose.track_offset = length
	pose.road_offset = length
	var end := infrastructure.pose_frame(pose)
	t._check(StreamNetwork.deck_clears(kind, deck.origin.y) and absf(deck.basis.x.y) < 0.01,
		"A %s vehicle rides level on the raised deck" % kind)
	t._check(ramp.origin.y > 0.0 and ramp.origin.y < deck.origin.y and ramp.basis.x.y > 0.01 and absf(end.origin.y) < 0.01,
		"A %s vehicle follows the ramp pitch and returns to ground height" % kind)
	view.free()
