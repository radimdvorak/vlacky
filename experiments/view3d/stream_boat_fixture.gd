extends RefCounted
## Deterministic test world for boats on streams with a lake mouth, two ponds,
## raised footbridge, road bridge and rail bridge with a moving train.
const Main := preload("res://scripts/main.gd")
const Boat := preload("res://scripts/boat.gd")
const StreamNetwork := preload("res://scripts/stream_network.gd")
const Store := preload("res://scripts/world_store.gd")
const Action := Main.Toolbar.Action

const OVERVIEW_FOCUS := Vector2(1260, 650)
const BRIDGE_FOCUS := Vector2(1660, 660)
const STERN_BOAT_INDEX := 2


static func create_snapshot(tree: SceneTree) -> Dictionary:
	var temp = load("res://main.tscn").instantiate()
	temp.persistence_enabled = false
	temp.record_object_history = false
	temp.multiple_stations_enabled = true
	tree.root.add_child(temp)
	await tree.process_frame
	await tree.process_frame
	populate(temp)
	var snapshot := Store.capture(temp)
	for player in temp.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	temp.queue_free()
	await tree.process_frame
	return snapshot


static func populate(world) -> Dictionary:
	seed(37511)
	var history: bool = world.record_object_history
	world.record_object_history = false
	world.multiple_stations_enabled = true

	# Surrounding forest and field patches, leaving the central waterway corridor clear.
	for x in 52:
		for y in 36:
			if x >= 2 and x <= 50 and y >= 4 and y <= 24:
				if y <= 7 and x >= 34: world.world_state.landscape_cells[Vector2i(x, y)] = "field"
				elif x <= 8 and y >= 18: world.world_state.landscape_cells[Vector2i(x, y)] = "forest"
				continue
			if (x + y) % 3 == 0 and y >= 22:
				world.world_state.landscape_cells[Vector2i(x, y)] = "field"
			elif x < 16 or x > 42 or y < 4:
				world.world_state.landscape_cells[Vector2i(x, y)] = "forest"

	# Lake at the eastern mouth of the main stream.
	var lake := PackedVector2Array([
		Vector2(1900, 600), Vector2(1960, 520), Vector2(2100, 510),
		Vector2(2230, 560), Vector2(2260, 660), Vector2(2230, 760),
		Vector2(2100, 810), Vector2(1960, 800), Vector2(1900, 720),
	])
	world._streams.lakes = [lake]

	# Main west-east stream entering the lake + northern tributary meeting at (920, 660).
	var main_stream := PackedVector2Array([
		Vector2(160, 660), Vector2(540, 660), Vector2(920, 660),
		Vector2(1380, 660), Vector2(1660, 660), Vector2(1960, 660),
	])
	var north_branch := PackedVector2Array([
		Vector2(920, 180), Vector2(920, 420), Vector2(920, 660),
	])
	world._streams.replace([main_stream, north_branch])

	# Two passing ponds well away from junctions, bridges and the lake.
	for pond_pos in [Vector2(440, 660), Vector2(1380, 660)]:
		world._select_tool(Action.POND)
		world._place_pond(pond_pos)
	assert(world._streams.pools.size() == 2, "Stream boat fixture requires 2 ponds")

	# Raised footbridge at x = 680.
	world._walkways.paths.append(PackedVector2Array([Vector2(680, 500), Vector2(680, 820)]))
	world._walkways.refresh()

	# Raised road bridge at x = 1120 with a moving bus.
	world._roads.replace([PackedVector2Array([Vector2(1120, 220), Vector2(1120, 1100)])])

	# Oval rail loop crossing the east stream perpendicularly at (1660, 660) and circling east of the lake.
	var loop := Main.Track.new()
	var curve := Curve2D.new()
	var loop_center := Vector2(2040, 660)
	for i in 17:
		var angle := PI + i * TAU / 16.0
		var p: Vector2 = loop_center + Vector2(cos(angle) * 380.0, sin(angle) * 380.0)
		var handle := Vector2(-sin(angle) * 380.0, cos(angle) * 380.0) * (4.0 / 3.0 * tan(TAU / 64.0))
		curve.add_point(p, -handle, handle)
	loop.use_curve(curve, true)
	world._track_layer.add_child(loop)
	world._tracks.append(loop)
	world._refresh_station_stops()

	# Station on the far eastern side of the loop, plus houses near the road.
	world._select_tool(Action.SMALL_STATION)
	world._begin_station_placement(Vector2(2420, 660))
	world._finish_station_placement()
	if world._station != null:
		world._station.automatic_departure = true
	for placement in [
		[Action.COTTAGE, Vector2(1010, 480)],
		[Action.TOWNHOUSE, Vector2(1220, 460)],
		[Action.FARM, Vector2(1000, 840)],
		[Action.BUS_STOP, Vector2(1165, 360)],
	]:
		world._select_tool(placement[0])
		world._begin_feature(placement[1])
		world._finish_feature()

	# Place the train just south of the rail bridge so it crosses the bridge during measurement.
	world._place_train(loop.curve.sample_baked(loop.length() * 0.90))
	for train in world._trains:
		train.set_stopped(false)
		train.set_auto_drive(true)

	# Place a bus on the road so road traffic crosses the road bridge.
	world._select_tool(Action.BUS)
	world._place_car(Vector2(1133, 440))
	for car in world._cars:
		world.request_road_vehicle_action(car.get_instance_id(), "depart")

	# Four sailing boats: 3 in the stream network + 1 in the lake.
	var boat_specs := [
		[Vector2(280, 660), 0.0],
		[Vector2(920, 300), PI * 0.5],
		[Vector2(1545, 660), 0.0],
		[Vector2(2090, 660), PI],
	]
	for spec in boat_specs:
		var plan: Dictionary = world._boat_placement(spec[0])
		assert(plan.valid, "Boat placement invalid at %s: %s" % [spec[0], plan.get("reason", "")])
		var boat := Boat.new()
		boat.world = world
		boat.position = plan.position
		boat.rotation = spec[1]
		world.add_child(boat)
		world._boats.append(boat)
		boat._process(0.0)
		boat.toggle_mode()
	world._settle_boats()
	route_boat_under_bridge(world, world._boats[STERN_BOAT_INDEX])

	world.record_object_history = history
	world._landscape.invalidate_clearance()
	world._landscape.queue_redraw()
	world.world_state.notify_edited()
	world._select_tool(Action.HAND)

	assert(world._streams.bridges.size() == 1, "Expected 1 rail stream bridge")
	assert(world._roads.bridges.size() == 1, "Expected 1 road stream bridge")
	assert(world._boats.size() == 4, "Expected 4 boats")
	return {
		"streams": world._streams.paths.size(),
		"ponds": world._streams.pools.size(),
		"lakes": world._streams.lakes.size(),
		"rail_bridges": world._streams.bridges.size(),
		"road_bridges": world._roads.bridges.size(),
		"boats": world._boats.size(),
		"trains": world._trains.size(),
		"cars": world._cars.size(),
	}


static func route_boat_under_bridge(world, boat: Boat) -> bool:
	if boat == null or not is_instance_valid(boat): return false
	boat._process(0.0)
	if boat.mode != Boat.MODE_SAIL: boat.toggle_mode()
	var net: StreamNetwork = world.stream_network()
	var found: Dictionary = net.locate(Vector2(1790, 660), 4.0)
	if found.is_empty(): return false
	var goal := {
		"kind": "stream",
		"segment": net.segment_at(int(found.path), float(found.u)),
		"path": int(found.path),
		"u": float(found.u),
		"pos": found.pos,
	}
	var traffic = world.stream_traffic()
	var blocked := func(segment: int, dir: int) -> bool: return traffic.segment_blocked(segment, dir, boat)
	var busy := func(lake: int) -> bool: return traffic.lake_blocked(lake, boat)
	var legs: Array = net.plan(boat._plan_start(), goal, blocked, busy)
	if legs.is_empty(): return false
	boat._net_route = legs
	boat._net_leg = 0
	boat._net_goal = goal
	boat._leg_walking = false
	return true
