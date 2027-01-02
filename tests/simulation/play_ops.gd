extends RefCounted
## Deterministic live-play operations. Every op is plain JSON data, so a progress trace replays exactly.
## Each category comes once in a seeded order before random picks, so every seed exercises them all.
const Actions := preload("res://tests/simulation/actions.gd")
const Gesture := preload("res://tests/simulation/play_gesture.gd")
const Main := preload("res://scripts/main.gd")
const RoadSidewalks := preload("res://scripts/road_sidewalks.gd")
const Action := Main.Toolbar.Action
## Candidate strokes tried for a ride along a road: the first that would really add a footpath is taken.
const RIDE_CANDIDATES := 12
const CATEGORIES := ["rail_extend", "road_extend", "road_branch", "rail_erase", "road_erase", "walkway_add", "walkway_erase", "place_feature", "snowman", "snowman_tap", "snowman_trash", "junction_sign", "toggle_switch", "toggle_vehicle", "season_change", "environment_toggle", "pause_resume", "undo_redo", "save_reload", "TUNNEL", "BRIDGE", "CROSSING", "DEPOT", "SMALL_STATION", "TRAIN", "wagon", "STREAM", "POND", "water_erase", "person", "animal", "boat", "pier", "erase_character_place", "FOREST", "FIELD", "MEADOW", "ROCKS", "PARKING", "FUEL", "BUS_TERMINAL", "forest_road", "TOWNHOUSE", "FARM", "sidewalk_road", "sidewalk_ride", "lamp_row", "hand_move", "christmas", "music", "view_switch", "cancel_stroke"]
const RAIL_FEATURES := {"TUNNEL": Action.TUNNEL, "BRIDGE": Action.BRIDGE, "CROSSING": Action.CROSSING, "DEPOT": Action.DEPOT, "SMALL_STATION": Action.SMALL_STATION}
const TERRAIN := {"FOREST": Action.FOREST, "FIELD": Action.FIELD, "MEADOW": Action.MEADOW}
const ROAD_PLACES := {"PARKING": Action.PARKING, "FUEL": Action.FUEL, "BUS_TERMINAL": Action.BUS_TERMINAL}
## Construction categories reuse the building generator's proven patterns.
const CONSTRUCTION := {"rail_extend": "rail_extend", "road_extend": "road_extend", "road_branch": "road_t", "rail_erase": "rail_erase", "road_erase": "road_erase"}
const TOOLS := {"rail": Action.TRACK, "road": Action.ROAD, "rail_erase": Action.ERASE, "road_erase": Action.ROAD_ERASE}
const PLACES := {"COTTAGE": Action.COTTAGE, "PLAYGROUND": Action.PLAYGROUND, "GARDEN": Action.GARDEN, "LAMP": Action.LAMP, "STATION": Action.STATION, "SNOWMAN": Action.SNOWMAN}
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
		var point := _depot_point(world) if category == "DEPOT" else (_tunnel_point(world) if category == "TUNNEL" else _track_point(world))
		if category == "SMALL_STATION": point = _station_point(world)
		return _named("rail_feature", category, RAIL_FEATURES[category], [point])
	if category == "TRAIN": return _named("rail_vehicle", category, Action.TRAIN, [_track_point(world)])
	if TERRAIN.has(category):
		var point := _free_point(world)
		return _named("landscape", category, TERRAIN[category], [point, point + Vector2(100, 40)])
	if ROAD_PLACES.has(category): return _named("road_place", category, ROAD_PLACES[category], [_road_place_point(world, category)])
	if category in ["TOWNHOUSE", "FARM", "ROCKS"]:
		return _named("road_place", category, {"TOWNHOUSE": Action.TOWNHOUSE, "FARM": Action.FARM, "ROCKS": Action.ROCKS}[category], [_free_point(world)])
	match category:
		"wagon":
			var trains: Array = world._trains.filter(func(train): return is_instance_valid(train) and train.cars.size() > 1)
			if trains.is_empty(): return _stroke(Action.WAGON, [_track_point(world)])
			var train = trains[_rng.randi_range(0, trains.size() - 1)]
			return _stroke(Action.WAGON, [train.cars[-1].position, _track_point(world)])
		"STREAM":
			return _named("water_draw", category, Action.STREAM, _stream_stroke(world))
		"POND": return _named("water_draw", category, Action.POND, [_stream_point(world)])
		"water_erase":
			var paths: Array = world._streams.paths
			if paths.is_empty(): return _stroke(Action.STREAM_ERASE, [_free_point(world)])
			var path = paths[_rng.randi_range(0, paths.size() - 1)]
			var point: Vector2 = path[path.size() / 2]
			return _stroke(Action.STREAM_ERASE, [point - Vector2(40, 40), point + Vector2(40, 40)])
		"boat": return _stroke(Action.BOAT, [_boat_point(world)])
		"pier": return _stroke(Action.PIER, [_pier_point(world)])
		"person":
			# Sněhošlápek is a winter passenger: outside winter only the usual people are offered.
			var people := {"PERSON": Action.PERSON}
			if world._season == "winter": people["SNOWMAN_CHARACTER"] = Action.SNOWMAN_CHARACTER
			var person_label: String = people.keys()[_rng.randi_range(0, people.size() - 1)]
			return _named("person", person_label, people[person_label], [_free_point(world)])
		"snowman":
			# A snowman is offered in the places menu in winter only. Outside winter this step first
			# brings winter with a real tap, so the next visit can build through the menu.
			if world._season != "winter":
				return {"op": "season_change", "action": Action.WINTER, "label": "WINTER", "input": _input()}
			var snowman_place := _stroke(Action.SNOWMAN, [_snowman_point(world)])
			snowman_place["label"] = "SNOWMAN"
			return snowman_place
		"snowman_tap":
			# A tap on a standing snowman leans it and rings its soft chime; it must not carry it.
			var snowmen := _standing_snowmen(world)
			if snowmen.is_empty(): return {"input": _input()}
			var tapped = snowmen[_rng.randi_range(0, snowmen.size() - 1)]
			var tap_point := _clear_snowman_point(world, tapped)
			if tap_point == Vector2.INF: return {"input": _input()}
			var tap := _stroke(Action.HAND, [tap_point])
			tap["label"] = "SNOWMAN"
			tap["eligible"] = true
			return tap
		"snowman_trash":
			# The Hand carries a snowman into the trash, like a lamp; one undo step brings it back.
			var snowmen := _standing_snowmen(world)
			if snowmen.is_empty(): return {"input": _input()}
			var trashed = snowmen[_rng.randi_range(0, snowmen.size() - 1)]
			if not snowman_tap_clear(world, trashed.position, trashed): return {"input": _input()}
			var drag := _stroke(Action.HAND, [trashed.position, trashed.position])
			drag["label"] = "SNOWMAN"
			drag["eligible"] = true
			return drag
		"animal":
			var animals := {"CAT": Action.CAT, "DOG": Action.DOG, "TURTLE": Action.TURTLE, "DEER": Action.DEER, "ANIMAL": Action.ANIMAL}
			var label: String = animals.keys()[_rng.randi_range(0, animals.size() - 1)]
			return _named("animal", label, animals[label], [_free_point(world)])
		"forest_road":
			var point := _road_point(world)
			return _stroke(Action.FOREST_ROAD, [point, point + Vector2(200, 150)])
		"erase_character_place":
			var houses: Array = world._features.filter(func(feature): return is_instance_valid(feature) and feature.is_house())
			var figures: Array = world._cargo.filter(func(item): return is_instance_valid(item) and "character_kind" in item and not item.character_kind.is_empty())
			var nearby: Array = houses.filter(func(house): return figures.any(func(person): return person.global_position.distance_to(house.global_position) < 400.0))
			var point: Vector2 = nearby[_rng.randi_range(0, nearby.size() - 1)].position if not nearby.is_empty() else _free_point(world)
			var removal := _stroke(Action.HAND, [point])
			removal["eligible"] = not nearby.is_empty()
			return removal
		"rail_extend", "road_extend", "road_branch", "rail_erase", "road_erase":
			return _construction(category, world)
		"sidewalk_road":
			# A road drawn with the sidewalk aid (and sometimes the grid) as a child sets it: one or two footpath sides.
			var road := _road_stroke(world)
			road["op"] = category
			road["aids"] = {"grid": _rng.randi_range(0, 2), "sidewalk": _rng.randi_range(1, 2)}
			return road
		"sidewalk_ride":
			# A stroke along a road already built, with the sidewalk aid on: the road stays, only its footpaths can be new.
			# The grid is decided before the candidate, so the candidate is drawn for the same operation it is recorded with.
			var grid: int = _rng.randi_range(0, 2)
			var points := _ride_points(world)
			# An empty network has no road to ride: the operation is skipped, not replaced by a new road.
			if points.is_empty(): return {"op": category, "skipped": true, "input": _input()}
			var ride := _stroke(Action.ROAD, points)
			ride["op"] = category
			# Both sides: a road built with one side only still gets its missing footpath.
			ride["aids"] = {"grid": grid, "sidewalk": 2}
			return ride
		"lamp_row":
			var row := _stroke(Action.LAMP, _row_points(world))
			row["op"] = category
			row["label"] = "ROW"
			row["aids"] = {"grid": _rng.randi_range(0, 2), "magnet": _rng.randf() > 0.5}
			return row
		"hand_move":
			return _hand_move(world)
		"christmas":
			return {"op": category, "label": "CHRISTMAS", "input": _input()}
		"music":
			var on := _rng.randf() > 0.5
			return {"op": category, "action": Action.MUSIC_ON if on else Action.MUSIC_OFF, "label": "ON" if on else "OFF", "input": _input()}
		"view_switch":
			# Now and then the 3D step follows an outdoor figure from behind and from its eyes.
			var follow := _rng.randf() > 0.35
			return {"op": category, "action": Action.VIEW_3D, "label": "3D", "input": _input(), "follow": follow}
		"cancel_stroke":
			# Escape or a second finger ends the drawing halfway; the stroke must leave nothing behind.
			var cancelled := _road_stroke(world) if _rng.randf() > 0.5 else _stroke(Action.WALKWAY, _row_points(world))
			cancelled["op"] = category
			cancelled["cancel"] = "escape" if _rng.randf() > 0.5 else "second_finger"
			if cancelled.cancel == "second_finger": cancelled.input = "touch"
			return cancelled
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
			# The snowman is a winter-only place: outside winter it is not in the menu to pick.
			var labels: Array = PLACES.keys()
			if world._season != "winter": labels.erase("SNOWMAN")
			var place_label: String = labels[_rng.randi_range(0, labels.size() - 1)]
			var spot := _free_point(world)
			if place_label == "STATION": spot = _station_point(world)
			elif place_label == "SNOWMAN": spot = _snowman_point(world)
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


## The shed needs an actually clear, straight free end, not just a point near a track.
func _depot_point(world) -> Vector2:
	var probe = Main.Depot.new()
	probe.world = world
	world.add_child(probe)
	var candidates: Array = []
	for track in world._tracks:
		if not is_instance_valid(track) or track.curve == null or track.closed: continue
		for offset in [0.0, track.length()]:
			var point: Vector2 = track.curve.sample_baked(offset)
			if probe.place_near(point): candidates.append(point)
	probe.free()
	return candidates[_rng.randi_range(0, candidates.size() - 1)] if not candidates.is_empty() else _track_point(world, true)


func _tunnel_point(world) -> Vector2:
	var candidates: Array = []
	var probe = Main.RailFeature.new()
	probe.kind = "tunnel"
	probe.world = world
	probe.preview = true
	world.add_child(probe)
	for track in world._tracks:
		if not is_instance_valid(track) or track.curve == null or track.length() < 200: continue
		for fraction in [0.2, 0.35, 0.5, 0.65, 0.8]:
			var offset: float = track.length() * fraction
			var at: Transform2D = track.curve.sample_baked_with_rotation(offset)
			var point := at.origin
			probe.position = point
			probe.rotation = at.get_rotation()
			probe.attached_track = track
			probe.dock_offset = offset
			var clear: bool = world._tunnel_clear(probe)
			for feature in world._features:
				if is_instance_valid(feature) and feature.kind == "tunnel" and feature.covers(point): clear = false
			if clear: candidates.append(point)
	probe.free()
	return candidates[_rng.randi_range(0, candidates.size() - 1)] if not candidates.is_empty() else _track_point(world)


func _road_point(world) -> Vector2:
	var curves: Array = world._roads.network.curves
	if curves.is_empty(): return _free_point(world)
	var curve: Curve2D = curves[_rng.randi_range(0, curves.size() - 1)]
	return curve.sample_baked(curve.get_baked_length() * _rng.randf_range(0.25, 0.75))


## The terminus attaches to a free road end; parking and fuel stand beside a
## sufficiently clear stretch. Ask the same preview placement code as the game.
func _road_place_point(world, category: String) -> Vector2:
	var probe = Main.BusTerminal.new() if category == "BUS_TERMINAL" else (Main.ParkingLot.new() if category == "PARKING" else Main.FuelStation.new())
	probe.world = world
	probe.preview = true
	world.add_child(probe)
	var candidates: Array = []
	if category == "BUS_TERMINAL":
		for node in world._roads.network.nodes:
			if node.ports.size() == 1 and probe.place_near(node.position): candidates.append(node.position)
	else:
		for curve in world._roads.network.curves:
			for fraction in [0.2, 0.35, 0.5, 0.65, 0.8]:
				var at: Transform2D = curve.sample_baked_with_rotation(curve.get_baked_length() * fraction)
				for side in [-1, 1]:
					var point: Vector2 = at.origin + at.y * side * 65.0
					if probe.place_near(point): candidates.append(point)
	probe.free()
	return candidates[_rng.randi_range(0, candidates.size() - 1)] if not candidates.is_empty() else _road_point(world)


func _pier_point(world) -> Vector2:
	var probe = Main.Pier.new()
	probe.world = world
	probe.preview = true
	world.add_child(probe)
	var candidates: Array = []
	for lake in world._streams.lakes:
		for i in range(0, lake.size(), 4):
			if probe.place_near(lake[i]): candidates.append(lake[i])
	probe.free()
	return candidates[_rng.randi_range(0, candidates.size() - 1)] if not candidates.is_empty() else _lake_point(world, true)


func _stream_point(world) -> Vector2:
	if world._streams.paths.is_empty(): return _free_point(world)
	for path in world._streams.paths:
		for i in range(1, path.size() - 1):
			if world._pond_placement(path[i]).valid: return path[i]
	return world._streams.paths[0][0]


## A stream needs a clear strip: a random point among houses often makes the
## preview invalid. Look alongside existing tracks, away from their ramps.
func _stream_stroke(world) -> Array:
	var candidates: Array = []
	for track in world._tracks:
		if not is_instance_valid(track) or track.curve == null: continue
		var at: Transform2D = track.curve.sample_baked_with_rotation(track.length() * 0.5)
		for distance in [600.0, 900.0, 1200.0]:
			for side in [-1, 1]:
				var center: Vector2 = at.origin + at.y * distance * side
				var points := PackedVector2Array()
				for i in 13: points.append(center + at.x * (float(i) - 6.0) * 25.0)
				if world._streams.can_add(points): candidates.append([points[0], points[-1]])
	if not candidates.is_empty(): return candidates[_rng.randi_range(0, candidates.size() - 1)]
	var point := _free_point(world)
	return [point, point + Vector2(250, 80)]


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


func _free_point(world) -> Vector2:
	if not world._tracks.is_empty():
		var track = world._tracks[_rng.randi_range(0, world._tracks.size() - 1)]
		if is_instance_valid(track) and track.curve != null:
			var at: Transform2D = track.curve.sample_baked_with_rotation(track.length() * _rng.randf_range(0.1, 0.9))
			return at.origin + at.y * _rng.randf_range(-500, 500) + at.x * _rng.randf_range(-200, 200)
	if not world._roads.network.curves.is_empty(): return _road_point(world) + Vector2(_rng.randf_range(-400, 400), _rng.randf_range(-400, 400))
	if not world._streams.lakes.is_empty(): return _lake_point(world, true) + Vector2(_rng.randf_range(-400, 400), _rng.randf_range(-400, 400))
	return world._camera.position + Vector2(_rng.randf_range(200, 800), _rng.randf_range(150, 500))


## A point on the platform side of a rail: a station stands 110 px beside the line.
func _station_point(world) -> Vector2:
	var tracks: Array = world._tracks.filter(func(track): return is_instance_valid(track) and track.curve != null)
	if tracks.is_empty(): return _free_point(world)
	var track = tracks[_rng.randi_range(0, tracks.size() - 1)]
	var at: Transform2D = track.curve.sample_baked_with_rotation(track.length() * _rng.randf_range(0.25, 0.75))
	return at.origin + at.y * (110.0 if _rng.randf() > 0.5 else -110.0)


## A road of two or three segments from an anchor, so that it joins or runs beside the network.
func _road_stroke(world, anchor := Vector2.INF) -> Dictionary:
	var at := _anchor(world) if anchor == Vector2.INF else anchor
	var heading := _rng.randf() * TAU
	var points: Array = [at]
	for i in _rng.randi_range(1, 2):
		at += Vector2.from_angle(heading + _rng.randf_range(-0.5, 0.5)) * _rng.randf_range(160.0, 260.0)
		points.append(at)
	return _stroke(Action.ROAD, points)


## A stroke that only rides a road already built and gets a footpath: no new piece, at least one footpath. Empty when no
## candidate of the network does, so that a network without such a road skips the operation. The game plans a pure ride
## from the finger's own path with or without the grid, so a short ride within one grid cell stays valid.
func _ride_points(world) -> Array:
	var roads: Array = world._roads.paths.filter(func(path): return path.size() >= 2)
	if roads.is_empty(): return []
	for _try in RIDE_CANDIDATES:
		var candidate: Array = _ride_run(roads)
		var stroke: Dictionary = world._roads.plan_stroke(PackedVector2Array(candidate), {}, {}, false)
		if stroke.pieces.is_empty() and not RoadSidewalks.plan(world, stroke.ridden, 2).is_empty(): return candidate
	return []


## About 160 px of one road's vertices from a random one, in one direction or the other. Vertices of a road lie close
## together, so the length, not the count, decides.
func _ride_run(roads: Array) -> Array:
	var road: PackedVector2Array = roads[_rng.randi_range(0, roads.size() - 1)]
	var first := _rng.randi_range(0, road.size() - 2)
	var points: Array = [road[first]]
	var length := 0.0
	var i := first
	while i + 1 < road.size() and length < 160.0:
		length += road[i].distance_to(road[i + 1])
		i += 1
		points.append(road[i])
	if _rng.randf() > 0.5: points.reverse()
	return points


## Four lamp posts in a line: the lamp stroke places a row, and a tap would place a single lamp.
func _row_points(world, anchor := Vector2.INF) -> Array:
	var start := _anchor(world) if anchor == Vector2.INF else anchor
	var heading := _rng.randf() * TAU
	var points: Array = []
	for i in 4: points.append(start + Vector2.from_angle(heading) * 90.0 * i)
	return points


## Hand drag of an existing house, garden, playground, lamp or snowman to a spot 90 to 180 px away.
func _hand_move(world) -> Dictionary:
	var movable: Array = world._features.filter(func(feature): return is_instance_valid(feature) and (feature.is_house() or feature.kind in ["lamp", "garden", "playground", "snowman"]))
	if movable.is_empty(): return _stroke(Action.HAND, [_free_point(world)])
	var feature = movable[_rng.randi_range(0, movable.size() - 1)]
	var from: Vector2 = feature.position
	var to := from + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(90.0, 180.0)
	var op := _stroke(Action.HAND, [from, to])
	op["op"] = "hand_move"
	op["label"] = feature.kind
	return op


## Standing snowmen of a winter world, the only ones a tap or the trash can reach.
func _standing_snowmen(world) -> Array:
	if world._season != "winter": return []
	return world._features.filter(func(feature): return is_instance_valid(feature) and feature.kind == "snowman" and feature.has_snowman())


## A point of a snowman the game's own pick order leaves to the feature: the body first, then
## a little higher and lower, because a passing train or a standing passenger can take the tap.
func _clear_snowman_point(world, snowman) -> Vector2:
	for offset in [Vector2(0, -12), Vector2(0, 6), Vector2(0, 18), Vector2(-10, 0), Vector2(10, 0), Vector2(0, 30)]:
		var point: Vector2 = snowman.position + offset
		if snowman_tap_clear(world, point, snowman): return point
	return Vector2.INF


## Whether a tap at `point` reaches `snowman` instead of a train, a car, a passenger, a station, a
## switch or a rotation handle, which the game checks before a feature on the map.
static func snowman_tap_clear(world, point: Vector2, snowman) -> bool:
	if world._toolbar != null and world._toolbar.picker_open(): return false
	# The game takes a nearby animal before any feature on the map.
	for feature in world._features:
		if feature.kind == "animal" and feature.position.distance_to(point) < world._screen_radius(28):
			return false
	if world._house_rotation.hit_test(point): return false
	for junction in world._switches:
		if junction.area_hit(point, world._screen_radius(26.0), true) and world._train_at(point) == null: return false
	if world._train_at(point) != null or world._road_car_at(point) != null: return false
	# The Hand asks for a tunnel under the finger before any other place (main.gd `_begin_interaction`).
	if world._hand_tunnel_at(point) != null: return false
	if world._cargo_at(point) != null: return false
	for station in world._all_stations():
		if station.hit_test(point): return false
	return world._feature_at(point) == snowman


## A spot the game accepts for a snowman, asked of the same placement rules as a real tap.
## The open-ground ring is a fallback for worlds where random points keep landing near a rail.
func _snowman_point(world) -> Vector2:
	var probe = Main.Snowman.new()
	probe.world = world
	for _try in 80:
		var candidate := _free_point(world)
		probe.position = candidate
		if probe.can_place() and world._cargo_at(candidate) == null:
			probe.free()
			return candidate
	for radius in [250.0, 400.0, 600.0, 800.0]:
		for step in 12:
			var candidate: Vector2 = world._camera.position + Vector2.from_angle(TAU * step / 12.0) * radius
			probe.position = candidate
			if probe.can_place() and world._cargo_at(candidate) == null:
				probe.free()
				return candidate
	probe.free()
	return _free_point(world)
