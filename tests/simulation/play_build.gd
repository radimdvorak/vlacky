extends RefCounted
## Phase A: a compact living town built only through the real toolbar and viewport gestures.
## Coordinates follow the proven story recipes; each point gets a small seeded offset.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Gesture := preload("res://tests/simulation/play_gesture.gd")
const Action := Main.Toolbar.Action
const JITTER := 4.0
const LAKE_CENTER := Vector2(300, 150)
const LAKE_RADII := Vector2(150, 80)


## Builds the town and returns counts of what really stands in the world.
static func build(tree: SceneTree, world, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# Rail: a straight line, a switch branching from its middle, two stations and a train.
	await _stroke(tree, world, rng, Action.TRACK, [Vector2(200, 430), Vector2(1150, 430)])
	await _stroke(tree, world, rng, Action.TRACK, [Vector2(620, 540), Vector2(620, 430)])
	await _stroke(tree, world, rng, Action.STATION, [Vector2(400, 320)])
	await _stroke(tree, world, rng, Action.STATION, [Vector2(850, 320)])
	await _stroke(tree, world, rng, Action.TRAIN, [Vector2(300, 430)])
	# Roads: a line, a T junction, two bus stops, a bus and two cars.
	await _stroke(tree, world, rng, Action.ROAD, [Vector2(200, 600), Vector2(1100, 600)])
	await _stroke(tree, world, rng, Action.ROAD, [Vector2(620, 600), Vector2(620, 690)])
	await _stroke(tree, world, rng, Action.BUS_STOP, [Vector2(450, 660)])
	await _stroke(tree, world, rng, Action.BUS_STOP, [Vector2(850, 660)])
	await _stroke(tree, world, rng, Action.BUS, [Vector2(300, 600)])
	await _stroke(tree, world, rng, Action.CAR, [Vector2(760, 600)])
	await _stroke(tree, world, rng, Action.CAR, [Vector2(980, 600)])
	# Lake with two piers and a boat.
	var shore: Array = []
	for i in 40: shore.append(LAKE_CENTER + Vector2.from_angle(TAU * i / 40.0) * LAKE_RADII)
	await _stroke(tree, world, rng, Action.LAKE, shore)
	await _pier(tree, world, rng, [Vector2(440, 150), Vector2(436, 118), Vector2(436, 182)])
	await _pier(tree, world, rng, [Vector2(160, 150), Vector2(164, 118), Vector2(164, 182)])
	await _stroke(tree, world, rng, Action.BOAT, [LAKE_CENTER])
	# Two houses, a playground, a garden and a lamp.
	await _stroke(tree, world, rng, Action.COTTAGE, [Vector2(600, 180)])
	await _stroke(tree, world, rng, Action.TOWNHOUSE, [Vector2(1000, 180)])
	# Playground and garden footprints are large (360 x 225 and 300 x 232), so they stand in the open ground below the road.
	await _stroke(tree, world, rng, Action.PLAYGROUND, [Vector2(380, 860)])
	await _stroke(tree, world, rng, Action.GARDEN, [Vector2(1000, 860)])
	await _stroke(tree, world, rng, Action.LAMP, [Vector2(1180, 520)])
	# Footpaths: one crosses the road and the rail, one leads from the townhouse towards the rail.
	await _stroke(tree, world, rng, Action.WALKWAY, [Vector2(600, 215), Vector2(520, 330), Vector2(520, 560), Vector2(520, 690)])
	await _stroke(tree, world, rng, Action.WALKWAY, [Vector2(1000, 215), Vector2(1110, 330)])
	# Four people, one of them on the road side of the bus stop.
	for point in [Vector2(480, 300), Vector2(620, 250), Vector2(1080, 260), Vector2(450, 700)]:
		await _stroke(tree, world, rng, Action.PERSON, [point])
	# The train leaves its platform as a child would start it.
	if not world._trains.is_empty(): world._trains[0].honk()
	return _counts(world)


static func _stroke(tree: SceneTree, world, rng: RandomNumberGenerator, action: int, points: Array) -> void:
	var jittered: Array = []
	for point in points: jittered.append(Vector2(point.x + rng.randf_range(-JITTER, JITTER), point.y + rng.randf_range(-JITTER, JITTER)))
	await Gesture.select(tree, world, action)
	var op := {"points": Gesture.encode(jittered), "input": "mouse", "zoom": 1.0}
	op["view"] = Gesture.view_for(op.points, 1.0)
	Gesture.frame(world, op)
	Gesture.gesture(tree, world, op)
	Support.settle_animations(tree)
	await Gesture.idle(tree)


## A pier needs a clear approach to the bank, and that depends on the jittered shoreline. As a child
## would, it tries the next spot along the bank until one stands; each try is a real gesture.
static func _pier(tree: SceneTree, world, rng: RandomNumberGenerator, spots: Array) -> void:
	var before: int = world._features.filter(func(feature): return is_instance_valid(feature) and feature.kind == "pier").size()
	for spot in spots:
		await _stroke(tree, world, rng, Action.PIER, [spot])
		if world._features.filter(func(feature): return is_instance_valid(feature) and feature.kind == "pier").size() > before: return


## Where the parts stand, written to the report so that a missing part is easy to read.
static func layout(world) -> Dictionary:
	var features: Array = []
	for feature in world._features:
		if is_instance_valid(feature): features.append([feature.kind, snappedf(feature.position.x, 1.0), snappedf(feature.position.y, 1.0)])
	var piers: Array = []
	for pier in world._features.filter(func(feature): return is_instance_valid(feature) and feature.kind == "pier"):
		if is_instance_valid(pier): piers.append([snappedf(pier.position.x, 1.0), snappedf(pier.position.y, 1.0)])
	var walkways: Array = []
	for path in world._walkways.paths: walkways.append([path.size(), _rounded(path[0]), _rounded(path[path.size() - 1])])
	var roads: Array = []
	for path in world._roads.paths: roads.append([path.size(), _rounded(path[0]), _rounded(path[path.size() - 1])])
	var rails: Array = []
	for track in world._tracks:
		if is_instance_valid(track) and track.curve != null: rails.append([_rounded(track.curve.sample_baked(0)), _rounded(track.curve.sample_baked(track.length()))])
	return {"features": features, "piers": piers, "walkways": walkways, "roads": roads, "rails": rails, "walkway_road_crossings": world._walkways.crossings.roads.size(), "walkway_rail_crossings": world._walkways.crossings.rails.size()}


static func _rounded(point: Vector2) -> Array:
	return [snappedf(point.x, 1.0), snappedf(point.y, 1.0)]


static func _counts(world) -> Dictionary:
	var kinds := {}
	for feature in world._features:
		if is_instance_valid(feature): kinds[feature.kind] = int(kinds.get(feature.kind, 0)) + 1
	var junctions := 0
	for node in world._roads.network.nodes:
		if node.ports.size() >= 3: junctions += 1
	var figures := 0
	for item in world._cargo:
		if is_instance_valid(item) and "character_kind" in item and not item.character_kind.is_empty(): figures += 1
	return {
		"stations": world._stations.size(),
		"active_switches": world._switches.filter(func(junction): return is_instance_valid(junction) and junction.active).size(),
		"trains": world._trains.size(),
		"road_cars": world._cars.size(),
		"boats": world._boats.size(),
		"piers": int(kinds.get("pier", 0)),
		"road_junctions": junctions,
		"bus_stops": int(kinds.get("bus_stop", 0)),
		"houses": world._features.filter(func(feature): return is_instance_valid(feature) and feature.is_house()).size(),
		"playgrounds": int(kinds.get("playground", 0)),
		"gardens": int(kinds.get("garden", 0)),
		"lamps": int(kinds.get("lamp", 0)),
		"walkways": world._walkways.paths.size(),
		"walkway_road_crossings": world._walkways.crossings.roads.size(),
		"figures": figures,
	}
