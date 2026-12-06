extends RefCounted
## The Village profile: a village built only through the real toolbar and viewport gestures, with the
## construction aids (grid, magnet, sidewalks), a stream crossed by a road with footpaths (footbridges),
## a rail line with a station and a train, bus stops, cars, houses, a playground, a garden and a lamp row.
## Its operations (Generator) change the village while it lives: the aids, new and erased streets and
## footpaths, places placed with the magnet, hand moves, lamp rows, undo, saves, Christmas, music and views.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Gesture := preload("res://tests/simulation/play_gesture.gd")
const Build := preload("res://tests/simulation/play_build.gd")
const Ops := preload("res://tests/simulation/play_ops.gd")
const Action := Main.Toolbar.Action
const WalkCrossings := preload("res://scripts/walkway_crossings.gd")
const JITTER := 4.0


## Builds the village and returns counts of what really stands in the world.
static func build(tree: SceneTree, world, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# The stream first: a road laid across it is bridged, and the footpaths on its sides cross on footbridges.
	await _stroke(tree, world, rng, Action.STREAM, [Vector2(880, 60), Vector2(892, 200), Vector2(872, 340), Vector2(888, 480), Vector2(878, 620), Vector2(892, 760), Vector2(880, 900)])
	# Rail on the west side of the stream: a station beside the line and a train.
	await _stroke(tree, world, rng, Action.TRACK, [Vector2(120, 860), Vector2(780, 860)])
	await _stroke(tree, world, rng, Action.STATION, [Vector2(620, 750)])
	await _stroke(tree, world, rng, Action.TRAIN, [Vector2(300, 860)])
	# Regular streets with the grid: the main street has footpaths on both sides and crosses the stream.
	await _stroke(tree, world, rng, Action.ROAD, [Vector2(120, 430), Vector2(1150, 430)], {"grid": true, "sidewalk": 2})
	await _stroke(tree, world, rng, Action.ROAD, [Vector2(500, 150), Vector2(500, 480), Vector2(500, 600)], {"grid": true, "sidewalk": 1})
	# An irregular street without the grid, with a footpath on one side; its end meets the main street.
	await _stroke(tree, world, rng, Action.ROAD, [Vector2(1000, 150), Vector2(1040, 230), Vector2(1090, 300), Vector2(1120, 380)], {"grid": false, "sidewalk": 1})
	await _stroke(tree, world, rng, Action.BUS_STOP, [Vector2(380, 490)])
	await _stroke(tree, world, rng, Action.BUS_STOP, [Vector2(760, 370)])
	await _stroke(tree, world, rng, Action.BUS, [Vector2(300, 430)])
	await _stroke(tree, world, rng, Action.CAR, [Vector2(640, 430)])
	await _stroke(tree, world, rng, Action.CAR, [Vector2(500, 300)])
	# Houses and places placed with the magnet: their entrance footpaths join the footpaths beside the streets.
	await _stroke(tree, world, rng, Action.COTTAGE, [Vector2(300, 355)], {"grid": true, "magnet": true})
	await _stroke(tree, world, rng, Action.TOWNHOUSE, [Vector2(700, 355)], {"grid": true, "magnet": true})
	await _stroke(tree, world, rng, Action.PLAYGROUND, [Vector2(220, 690)], {"grid": false, "magnet": false})
	await _stroke(tree, world, rng, Action.GARDEN, [Vector2(1080, 780)], {"grid": true, "magnet": true})
	# A row of lamps along the main street, drawn as one stroke.
	await _stroke(tree, world, rng, Action.LAMP, [Vector2(560, 540), Vector2(650, 540), Vector2(740, 540), Vector2(830, 540)], {"grid": false, "magnet": false})
	# A footpath away from the streets, and a footpath that crosses the main street.
	await _stroke(tree, world, rng, Action.WALKWAY, [Vector2(150, 330), Vector2(150, 180), Vector2(260, 180)], {"grid": false})
	await _stroke(tree, world, rng, Action.WALKWAY, [Vector2(560, 300), Vector2(560, 540)], {"grid": false})
	# Four people: at the bus stop, by the cottage, by the townhouse and by the garden.
	for point in [Vector2(330, 470), Vector2(620, 350), Vector2(760, 500), Vector2(1080, 720)]:
		await _stroke(tree, world, rng, Action.PERSON, [point])
	# The train leaves its platform as a child would start it.
	if not world._trains.is_empty(): world._trains[0].honk()
	return _counts(world)


## One gesture as a child makes it. `aids` sets the construction aids first, by real taps, and only the
## aids that the operation names change.
static func _stroke(tree: SceneTree, world, rng: RandomNumberGenerator, action: int, points: Array, aids := {}) -> void:
	var jittered: Array = []
	for point in points: jittered.append(Vector2(point.x + rng.randf_range(-JITTER, JITTER), point.y + rng.randf_range(-JITTER, JITTER)))
	if not aids.is_empty(): await Gesture.aids(tree, world, action, aids)
	await Gesture.select(tree, world, action)
	var op := {"points": Gesture.encode(jittered), "input": "mouse", "zoom": 1.0}
	op["view"] = Gesture.view_for(op.points, 1.0)
	Gesture.frame(world, op)
	Gesture.gesture(tree, world, op)
	Support.settle_animations(tree)
	await Gesture.idle(tree)


## Where the parts stand, written to the report so that a missing part is easy to read.
static func layout(world) -> Dictionary:
	var result := Build.layout(world)
	result["footbridges"] = world._walkways.crossings.bridges.size()
	return result


## Counts of the village parts. `footpaths` counts every footpath piece, the sidewalks included.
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
		"trains": world._trains.size(),
		"road_cars": world._cars.size(),
		"bus_stops": int(kinds.get("bus_stop", 0)),
		"houses": world._features.filter(func(feature): return is_instance_valid(feature) and feature.is_house()).size(),
		"playgrounds": int(kinds.get("playground", 0)),
		"gardens": int(kinds.get("garden", 0)),
		"lamps": int(kinds.get("lamp", 0)),
		"footpaths": world._walkways.paths.size(),
		"footbridges": world._walkways.crossings.bridges.size(),
		"walkway_road_crossings": world._walkways.crossings.roads.size(),
		"junctions": junctions,
		"figures": figures,
	}


## A preview of a place kind, placed in the world, so that the game's own placement rules can be asked about it.
static func _preview(world, kind: String):
	var probe
	match kind:
		"lamp": probe = Main.Lamp.new()
		"snowman": probe = Main.Snowman.new()
		"garden": probe = Main.Garden.new()
		"playground": probe = Main.Playground.new()
		_: probe = Main.RailFeature.new()
	probe.kind = kind
	probe.world = world
	probe.preview = true
	world.add_child(probe)
	return probe


## Whether the game accepts a drop of the preview at `at`: the rules of the drop in main.gd, with the magnet when it is on.
static func _drop_accepts(world, probe, at: Vector2, magnet: bool, grid: int) -> bool:
	probe.position = at
	if probe.kind in ["lamp", "snowman"]: return probe.place_near(at, magnet, {}, grid)
	if probe.kind in ["garden", "playground"]:
		if magnet: return Main.BuildingAids.solve_plot_magnet(world, probe, at, grid > 0, world.grid_step, probe.rotation, {}).valid
		return Main.BuildingAids.plot_placement_valid(world, probe) if grid > 0 else probe.can_place()
	if magnet: return Main.BuildingAids.solve_house_magnet(world, probe, at, grid > 0, world.grid_step, probe.rotation, {}).valid
	if grid > 0: return Main.BuildingAids.house_placement_valid(world, probe, true)
	return not world._streams.footprint_wet(probe, probe.placement_footprint()) and not world._roads.footprint_blocked(probe, probe.placement_footprint())


## The piece of a kind that stands at a point, the one a hand drag starts from.
static func _feature_at(world, point: Vector2, kind: String):
	for feature in world._features:
		if is_instance_valid(feature) and feature.kind == kind and feature.position.distance_to(point) < 1.0: return feature
	return null


## The drop of a placed or moved piece: the operation's candidate spots are asked of the game in their order, and the
## first one the game accepts is the drop. The probes change the game's preview state, so they run here, at the
## operation, in a run and in its replay alike; the chosen spot is then written into the operation.
static func resolve_drop(world, op: Dictionary) -> void:
	var kind: String = str(op.kind)
	var origin := Vector2.INF
	var magnet := true
	var grid: int = Gesture.grid_mode(op.get("grid", 0))
	var feature = null
	if op.has("origin"):
		origin = Vector2(float(op.origin[0]), float(op.origin[1]))
		feature = _feature_at(world, origin, kind)
		magnet = bool(world._toolbar.magnet_enabled)
		grid = 0
	var probe = _preview(world, kind)
	if feature != null: probe.rotation = feature.rotation
	var chosen := Vector2.INF
	for candidate in op.candidates:
		var at := Vector2(float(candidate[0]), float(candidate[1]))
		if _drop_accepts(world, probe, at, magnet, grid):
			chosen = at
			break
	probe.free()
	if chosen == Vector2.INF:
		# Nothing accepted: a hand drag stays where it was, and a placement keeps its first candidate.
		chosen = origin if origin != Vector2.INF else Vector2(float(op.candidates[0][0]), float(op.candidates[0][1]))
	var points: Array = [origin, chosen] if origin != Vector2.INF else [chosen]
	op["points"] = Gesture.encode(points)
	op["view"] = Gesture.view_for(op.points, 1.0)


## Random operations of the village. Each category comes once in a seeded order before random picks; the
## shared categories come from play_ops.gd (strokes, erasing, environment, undo, saves), the rest here.
class Generator:
	extends RefCounted
	const CATEGORIES := ["sidewalk_road", "sidewalk_ride", "stream_road", "walkway_aided", "place_magnet", "lamp_row", "hand_move", "tap_crossing", "walkway_add", "walkway_erase", "road_extend", "road_branch", "road_erase", "rail_extend", "rail_erase", "erase_character_place", "snowman", "snowman_tap", "snowman_trash", "christmas", "music", "view_switch", "cancel_stroke", "season_change", "environment_toggle", "pause_resume", "undo_redo", "save_reload", "toggle_vehicle", "person", "animal"]
	const MAGNET_PLACES := [Action.COTTAGE, Action.TOWNHOUSE, Action.GARDEN, Action.PLAYGROUND]
	const KIND_OF := {Action.COTTAGE: "cottage", Action.TOWNHOUSE: "townhouse", Action.GARDEN: "garden", Action.PLAYGROUND: "playground"}
	## Candidate spots recorded with a drop; the game takes the first one it accepts (see resolve_drop).
	const CANDIDATES := 16
	var _rng := RandomNumberGenerator.new()
	var _ops
	var _order: Array = []


	func _init(seed_value: int) -> void:
		_rng.seed = seed_value
		_ops = Ops.new(seed_value)
		_order = CATEGORIES.duplicate()
		for i in range(_order.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var held = _order[i]
			_order[i] = _order[j]
			_order[j] = held


	## The operation for one step. `advance` is the simulated time that follows it.
	func next(world, step: int) -> Dictionary:
		var category: String = _order[step] if step < _order.size() else CATEGORIES[_rng.randi_range(0, CATEGORIES.size() - 1)]
		var op: Dictionary = _make(category, world)
		if not op.has("op"): op["op"] = category
		op["advance"] = snappedf(_rng.randf_range(3.0, 6.0), 0.01)
		return op


	## A point 70 to 92 px beside a footpath, inside the reach of the magnet (96 px from the footpath's axis).
	func _footpath_spot(world) -> Vector2:
		var paths: Array = world._walkways.paths.filter(func(path): return path.size() >= 2)
		if paths.is_empty(): return _ops._free_point(world)
		var path: PackedVector2Array = paths[_rng.randi_range(0, paths.size() - 1)]
		var k := _rng.randi_range(0, path.size() - 2)
		var at: Vector2 = path[k].lerp(path[k + 1], _rng.randf_range(0.2, 0.8))
		var side := 1.0 if _rng.randf() > 0.5 else -1.0
		return at + (path[k + 1] - path[k]).orthogonal().normalized() * _rng.randf_range(70.0, 92.0) * side


	## A point that no building, lamp or place stands within 110 px of: a street or a lamp row that starts inside a footprint
	## is refused by the game, so the start is kept clear.
	func _clear_point(world) -> Vector2:
		var at: Vector2 = _ops._free_point(world)
		for _try in 40:
			var clear := true
			for feature in world._features:
				if is_instance_valid(feature) and feature.position.distance_to(at) < 110.0:
					clear = false
					break
			if clear: return at
			at = _ops._free_point(world)
		return at


	## A hand drag of a house, garden, playground or lamp. Its candidate spots are recorded with it; the game
	## decides the drop when the operation runs (see resolve_drop).
	func _drag_feature(world) -> Dictionary:
		var movable: Array = world._features.filter(func(feature): return is_instance_valid(feature) and (feature.is_house() or feature.kind in ["lamp", "garden", "playground", "snowman"]))
		if movable.is_empty(): return _ops._stroke(Action.HAND, [_ops._free_point(world)])
		var feature = movable[_rng.randi_range(0, movable.size() - 1)]
		var from: Vector2 = feature.position
		var candidates: Array = []
		for _try in CANDIDATES: candidates.append(from + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(70.0, 170.0))
		var op: Dictionary = _ops._stroke(Action.HAND, [from, from])
		op["op"] = "hand_move"
		op["label"] = feature.kind
		op["kind"] = feature.kind
		op["origin"] = [from.x, from.y]
		op["candidates"] = Gesture.encode(candidates)
		return op


	func _make(category: String, world) -> Dictionary:
		match category:
			"sidewalk_road":
				# A road drawn with the sidewalk aid (and sometimes the grid) as a child sets it: one or two footpath sides.
				var road: Dictionary = _ops._road_stroke(world, _clear_point(world))
				road["op"] = category
				road["aids"] = {"grid": _rng.randi_range(0, 2), "sidewalk": _rng.randi_range(1, 2)}
				return road
			"sidewalk_ride":
				# The shared builder of play_ops.gd: the same candidates, aids and skip rule as the Play profile.
				return _ops._make(category, world)
			"walkway_aided":
				var path: Dictionary = _ops._stroke(Action.WALKWAY, _ops._row_points(world))
				path["op"] = category
				path["aids"] = {"grid": _rng.randi_range(0, 2)}
				return path
			"stream_road":
				# A street across the stream: its footpaths cross on footbridges when they are drawn with the sidewalk aid.
				var streams: Array = world._streams.paths
				if streams.is_empty(): return _ops._road_stroke(world)
				var stream: PackedVector2Array = streams[_rng.randi_range(0, streams.size() - 1)]
				var at: Vector2 = stream[_rng.randi_range(0, stream.size() - 1)]
				var half := _rng.randf_range(180.0, 260.0)
				var crossing: Dictionary = _ops._stroke(Action.ROAD, [at + Vector2(-half, 0.0), at + Vector2(half, 0.0)])
				crossing["op"] = category
				crossing["aids"] = {"grid": _rng.randi_range(0, 2), "sidewalk": _rng.randi_range(1, 2)}
				return crossing
			"place_magnet":
				# A house or a place a short distance from a footpath: the magnet joins it with an entrance footpath.
				# Its candidate spots are recorded; the game takes the first one the magnet accepts (see resolve_drop).
				var action: int = MAGNET_PLACES[_rng.randi_range(0, MAGNET_PLACES.size() - 1)]
				var grid := _rng.randi_range(0, 2)
				var candidates: Array = []
				for _try in CANDIDATES: candidates.append(_footpath_spot(world))
				var placed: Dictionary = _ops._stroke(action, [candidates[0]])
				placed["op"] = category
				placed["kind"] = KIND_OF[action]
				placed["candidates"] = Gesture.encode(candidates)
				placed["grid"] = grid
				placed["magnet"] = true
				placed["aids"] = {"grid": grid, "magnet": true}
				return placed
			"lamp_row":
				var row: Dictionary = _ops._stroke(Action.LAMP, _ops._row_points(world, _clear_point(world)))
				row["op"] = category
				row["label"] = "ROW"
				row["aids"] = {"grid": _rng.randi_range(0, 2), "magnet": _rng.randf() > 0.5}
				return row
			"hand_move":
				return _drag_feature(world)
			"tap_crossing":
				# One tap with the footpath tool on a street: a crossing appears when the game finds a good place, else nothing.
				# Looks for a street point where a crossing really fits, so the village builds some; else any road point.
				var spot: Vector2 = _ops._road_point(world)
				for _try in 40:
					var candidate: Vector2 = _ops._road_point(world)
					if not WalkCrossings.plan_auto_crossing(world, candidate).is_empty():
						spot = candidate
						break
				var tap: Dictionary = _ops._stroke(Action.WALKWAY, [spot])
				tap["op"] = category
				return tap
			"rail_erase", "rail_extend", "road_extend", "road_branch", "road_erase":
				return _ops._make(category, world)
			"christmas", "music", "view_switch", "cancel_stroke", "season_change", "environment_toggle", "pause_resume", "undo_redo", "save_reload", "toggle_vehicle", "person", "animal", "erase_character_place", "snowman", "snowman_tap", "snowman_trash", "walkway_add", "walkway_erase":
				return _ops._make(category, world)
		return {"input": "mouse"}
