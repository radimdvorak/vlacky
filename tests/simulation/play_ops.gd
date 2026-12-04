extends RefCounted
## Deterministic live-play operations. Every op is plain JSON data, so a progress trace replays exactly.
## Each category comes once in a seeded order before random picks, so every seed exercises them all.
const Actions := preload("res://tests/simulation/actions.gd")
const Gesture := preload("res://tests/simulation/play_gesture.gd")
const Main := preload("res://scripts/main.gd")
const Action := Main.Toolbar.Action
const CATEGORIES := ["rail_extend", "road_extend", "road_branch", "rail_erase", "road_erase", "walkway_add", "walkway_erase", "place_feature", "junction_sign", "toggle_switch", "toggle_vehicle", "season_change", "environment_toggle", "pause_resume", "undo_redo", "save_reload", "TUNNEL", "BRIDGE", "CROSSING", "DEPOT", "SMALL_STATION", "TRAIN", "wagon", "STREAM", "POND", "water_erase", "person", "animal", "boat", "pier", "erase_character_place", "FOREST", "FIELD", "MEADOW", "ROCKS", "PARKING", "FUEL", "BUS_TERMINAL", "forest_road", "TOWNHOUSE", "FARM"]
const RAIL_FEATURES := {"TUNNEL": Action.TUNNEL, "BRIDGE": Action.BRIDGE, "CROSSING": Action.CROSSING, "DEPOT": Action.DEPOT, "SMALL_STATION": Action.SMALL_STATION}
const TERRAIN := {"FOREST": Action.FOREST, "FIELD": Action.FIELD, "MEADOW": Action.MEADOW}
const ROAD_PLACES := {"PARKING": Action.PARKING, "FUEL": Action.FUEL, "BUS_TERMINAL": Action.BUS_TERMINAL}
## Construction categories reuse the building generator's proven patterns.
const CONSTRUCTION := {"rail_extend": "rail_extend", "road_extend": "road_extend", "road_branch": "road_t", "rail_erase": "rail_erase", "road_erase": "road_erase"}
const TOOLS := {"rail": Action.TRACK, "road": Action.ROAD, "rail_erase": Action.ERASE, "road_erase": Action.ROAD_ERASE}
const PLACES := {"COTTAGE": Action.COTTAGE, "PLAYGROUND": Action.PLAYGROUND, "GARDEN": Action.GARDEN, "LAMP": Action.LAMP, "STATION": Action.STATION}
const SIGNS := {"SIGN_MAIN": Action.SIGN_MAIN, "SIGN_STOP": Action.SIGN_STOP, "SIGN_ERASE": Action.SIGN_ERASE}
const SEASONS := {"SPRING": Action.SPRING, "SUMMER": Action.SUMMER, "AUTUMN": Action.AUTUMN, "WINTER": Action.WINTER}
const ENVIRONMENT := {
	"DAY": {"action": Action.DAY, "expect": ["evening", false]},
	"EVENING": {"action": Action.EVENING, "expect": ["evening", true]},
	"WEATHER_CLEAR": {"action": Action.WEATHER_CLEAR, "expect": ["weather", "clear"]},
	"RAIN": {"action": Action.RAIN, "expect": ["weather", "rain"]},
	"SNOW": {"action": Action.SNOW, "expect": ["weather", "snow"]},
	"FOG": {"action": Action.FOG, "expect": ["weather", "fog"]},
}
## Above the train's stop-hold threshold (0.45 s), so the press toggles its stop.
const HOLD_SECONDS := 0.6
const FREE_AREA := Rect2(120, 60, 1060, 640)

var _rng := RandomNumberGenerator.new()
var _actions
var _order: Array = []
var _season_ops := 0


func _init(seed_value: int) -> void:
	_rng.seed = seed_value
	_actions = Actions.new(seed_value)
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


func _make(category: String, world) -> Dictionary:
	if RAIL_FEATURES.has(category):
		var point := _track_point(world, category == "DEPOT")
		if category == "SMALL_STATION": point = _station_point(world)
		return _named("rail_feature", category, RAIL_FEATURES[category], [point])
	if category == "TRAIN": return _named("rail_vehicle", category, Action.TRAIN, [_track_point(world)])
	if TERRAIN.has(category):
		var point := _free_point(world)
		return _named("landscape", category, TERRAIN[category], [point, point + Vector2(100, 40)])
	if ROAD_PLACES.has(category): return _named("road_place", category, ROAD_PLACES[category], [_road_point(world) + Vector2(0, 60)])
	if category in ["TOWNHOUSE", "FARM", "ROCKS"]:
		return _named("road_place", category, {"TOWNHOUSE": Action.TOWNHOUSE, "FARM": Action.FARM, "ROCKS": Action.ROCKS}[category], [_free_point(world)])
	match category:
		"wagon":
			var trains: Array = world._trains.filter(func(train): return is_instance_valid(train) and train.cars.size() > 1)
			if trains.is_empty(): return _stroke(Action.WAGON, [_track_point(world)])
			var train = trains[_rng.randi_range(0, trains.size() - 1)]
			return _stroke(Action.WAGON, [train.cars[-1].position, _track_point(world)])
		"STREAM":
			var point := _free_point(world)
			return _named("water_draw", category, Action.STREAM, [point, point + Vector2(250, 80)])
		"POND": return _named("water_draw", category, Action.POND, [_stream_point(world)])
		"water_erase":
			var paths: Array = world._streams.paths
			if paths.is_empty(): return _stroke(Action.STREAM_ERASE, [_free_point(world)])
			var path = paths[_rng.randi_range(0, paths.size() - 1)]
			var point: Vector2 = path[path.size() / 2]
			return _stroke(Action.STREAM_ERASE, [point - Vector2(40, 40), point + Vector2(40, 40)])
		"boat": return _stroke(Action.BOAT, [_boat_point(world)])
		"pier": return _stroke(Action.PIER, [_lake_point(world, true)])
		"person": return _stroke(Action.PERSON, [_free_point(world)])
		"animal":
			var animals := {"CAT": Action.CAT, "DOG": Action.DOG, "TURTLE": Action.TURTLE, "DEER": Action.DEER, "ANIMAL": Action.ANIMAL}
			var label: String = animals.keys()[_rng.randi_range(0, animals.size() - 1)]
			return _named("animal", label, animals[label], [_free_point(world)])
		"forest_road":
			var point := _road_point(world)
			return _stroke(Action.FOREST_ROAD, [point, point + Vector2(200, 150)])
		"erase_character_place":
			var figures: Array = world._cargo.filter(func(item): return is_instance_valid(item) and "character_kind" in item and not item.character_kind.is_empty())
			var point: Vector2 = figures[_rng.randi_range(0, figures.size() - 1)].position if not figures.is_empty() else _free_point(world)
			return _stroke(Action.ERASE, [point - Vector2(45, 0), point + Vector2(45, 0)])
		"rail_extend", "road_extend", "road_branch", "rail_erase", "road_erase":
			return _construction(category, world)
		"walkway_add":
			var anchor := _anchor(world)
			var heading := _rng.randf() * TAU
			var points: Array = [anchor]
			var at := anchor
			for i in 2:
				at += Vector2.from_angle(heading + _rng.randf_range(-0.6, 0.6)) * _rng.randf_range(120.0, 220.0)
				points.append(at)
			return _stroke(Action.WALKWAY, points)
		"walkway_erase":
			return _walkway_erase(world)
		"place_feature":
			var place_label: String = PLACES.keys()[_rng.randi_range(0, PLACES.size() - 1)]
			var spot := _free_point(world)
			if place_label == "STATION": spot = _station_point(world)
			var placed := _stroke(PLACES[place_label], [spot])
			placed["label"] = place_label
			return placed
		"junction_sign":
			var nodes: Array = world._roads.network.nodes
			var sign_spot := _free_point(world)
			if not nodes.is_empty():
				var busy: Array = nodes.filter(func(node): return node.ports.size() >= 3)
				var pool: Array = busy if not busy.is_empty() else nodes
				sign_spot = pool[_rng.randi_range(0, pool.size() - 1)].position
			var sign_label: String = SIGNS.keys()[_rng.randi_range(0, SIGNS.size() - 1)]
			var sign_op := _stroke(SIGNS[sign_label], [sign_spot])
			sign_op["label"] = sign_label
			return sign_op
		"toggle_switch":
			var junctions: Array = world._switches.filter(func(junction): return is_instance_valid(junction) and junction.active and junction.is_switch())
			if junctions.is_empty(): return _stroke(Action.HAND, [_free_point(world)])
			var junction = junctions[_rng.randi_range(0, junctions.size() - 1)]
			return _stroke(Action.HAND, [junction.position])
		"toggle_vehicle":
			return _vehicle(world)
		"season_change":
			_season_ops += 1
			# The first two changes go to winter and back, so the lake freezes and thaws in every run.
			var season_label: String = "WINTER" if _season_ops == 1 else ("SPRING" if _season_ops == 2 else SEASONS.keys()[_rng.randi_range(0, SEASONS.size() - 1)])
			return {"action": SEASONS[season_label], "label": season_label, "input": _input()}
		"environment_toggle":
			var env_label: String = ENVIRONMENT.keys()[_rng.randi_range(0, ENVIRONMENT.size() - 1)]
			return {"action": ENVIRONMENT[env_label].action, "label": env_label, "expect": ENVIRONMENT[env_label].expect, "input": _input()}
		_:
			return {"input": _input()}


func _named(kind: String, label: String, action: int, points: Array) -> Dictionary:
	var result := _stroke(action, points)
	result["op"] = kind
	result["label"] = label
	return result


func _track_point(world, endpoint := false) -> Vector2:
	var tracks: Array = world._tracks.filter(func(track): return is_instance_valid(track) and track.curve != null)
	if tracks.is_empty(): return _free_point(world)
	var track = tracks[_rng.randi_range(0, tracks.size() - 1)]
	return track.curve.sample_baked(track.length() * (0.98 if endpoint else _rng.randf_range(0.25, 0.75)))


func _road_point(world) -> Vector2:
	var curves: Array = world._roads.network.curves
	if curves.is_empty(): return _free_point(world)
	var curve: Curve2D = curves[_rng.randi_range(0, curves.size() - 1)]
	return curve.sample_baked(curve.get_baked_length() * _rng.randf_range(0.25, 0.75))


func _stream_point(world) -> Vector2:
	if world._streams.paths.is_empty(): return _free_point(world)
	for path in world._streams.paths:
		for i in range(1, path.size() - 1):
			if world._pond_placement(path[i]).valid: return path[i]
	return world._streams.paths[0][0]


func _boat_point(world) -> Vector2:
	for lake in world._streams.lakes:
		if lake.is_empty(): continue
		var center := Vector2.ZERO
		for point in lake: center += point
		center /= lake.size()
		if world._boat_placement(center).valid: return center
	for path in world._streams.paths:
		for point in path:
			if world._boat_placement(point).valid: return point
	return _free_point(world)


func _lake_point(world, shore: bool) -> Vector2:
	if world._streams.lakes.is_empty(): return _free_point(world)
	var lake: PackedVector2Array = world._streams.lakes[_rng.randi_range(0, world._streams.lakes.size() - 1)]
	if lake.is_empty(): return _free_point(world)
	if shore: return lake[_rng.randi_range(0, lake.size() - 1)]
	var center := Vector2.ZERO
	for point in lake: center += point
	return center / lake.size()


func _construction(category: String, world) -> Dictionary:
	var stroke: Dictionary = _actions.next(world, 2 + Actions.ORDER.find(CONSTRUCTION[category]))
	var op := stroke.duplicate(true)
	op["action"] = int(TOOLS[op.tool])
	op.erase("tool")
	op.erase("kind")
	op["view"] = Gesture.view_for(op.points, float(op.zoom))
	return op


## Hand taps: a train needs a hold to toggle its stop, a car honks on a tap, a boat is touched.
func _vehicle(world) -> Dictionary:
	var trains: Array = world._trains.filter(func(train): return is_instance_valid(train) and not train.cars.is_empty())
	var cars: Array = world._cars.filter(func(car): return is_instance_valid(car))
	var boats: Array = world._boats.filter(func(boat): return is_instance_valid(boat))
	var kinds: Array = []
	if not trains.is_empty(): kinds.append("train")
	if not cars.is_empty(): kinds.append("car")
	if not boats.is_empty(): kinds.append("boat")
	if kinds.is_empty():
		var empty := _stroke(Action.HAND, [_free_point(world)])
		empty["vehicle"] = "none"
		empty["hold"] = 0.0
		return empty
	var kind: String = kinds[_rng.randi_range(0, kinds.size() - 1)]
	var point: Vector2
	match kind:
		"train": point = trains[_rng.randi_range(0, trains.size() - 1)].cars[0].position
		"car": point = cars[_rng.randi_range(0, cars.size() - 1)].position
		_: point = boats[_rng.randi_range(0, boats.size() - 1)].position
	var op := _stroke(Action.HAND, [point])
	op["vehicle"] = kind
	op["hold"] = HOLD_SECONDS if kind == "train" else 0.0
	return op


func _walkway_erase(world) -> Dictionary:
	var paths: Array = world._walkways.paths
	if paths.is_empty(): return _stroke(Action.WALKWAY_ERASE, [_free_point(world)])
	var path = paths[_rng.randi_range(0, paths.size() - 1)]
	if path.size() < 2: return _stroke(Action.WALKWAY_ERASE, [_free_point(world)])
	var k := _rng.randi_range(0, path.size() - 2)
	var a: Vector2 = path[k]
	var b: Vector2 = path[k + 1]
	var mid := a.lerp(b, _rng.randf_range(0.2, 0.8))
	var normal := (b - a).orthogonal().normalized() if a.distance_to(b) > 1.0 else Vector2.RIGHT
	return _stroke(Action.WALKWAY_ERASE, [mid - normal * 55.0, mid + normal * 55.0])


## A tap or a stroke with its view recorded, so that replays frame the same region.
func _stroke(action: int, points: Array) -> Dictionary:
	var encoded := Gesture.encode(points)
	var op := {"action": action, "points": encoded, "input": _input(), "zoom": 1.0, "cancel": ""}
	op["view"] = Gesture.view_for(encoded, 1.0)
	return op


func _input() -> String:
	return "touch" if _rng.randf() > 0.5 else "mouse"


func _anchor(world) -> Vector2:
	var features: Array = world._features.filter(func(feature): return is_instance_valid(feature))
	if features.is_empty(): return _free_point(world)
	var feature = features[_rng.randi_range(0, features.size() - 1)]
	return feature.position + Vector2(_rng.randf_range(-40.0, 40.0), _rng.randf_range(-40.0, 40.0))


func _free_point(_world) -> Vector2:
	return Vector2(_rng.randf_range(FREE_AREA.position.x, FREE_AREA.end.x), _rng.randf_range(FREE_AREA.position.y, FREE_AREA.end.y))


## A point on the platform side of a rail: a station stands 110 px beside the line.
func _station_point(world) -> Vector2:
	var tracks: Array = world._tracks.filter(func(track): return is_instance_valid(track) and track.curve != null)
	if tracks.is_empty(): return _free_point(world)
	var track = tracks[_rng.randi_range(0, tracks.size() - 1)]
	var at: Transform2D = track.curve.sample_baked_with_rotation(track.length() * _rng.randf_range(0.25, 0.75))
	return at.origin + at.y * (110.0 if _rng.randf() > 0.5 else -110.0)
