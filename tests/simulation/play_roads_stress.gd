extends RefCounted
## RoadsStress profile of the live-play simulation: a road-only network (no rail, no water) built
## through real toolbar gestures. It has a straight main road with a circuit, a parallel road that
## merges at a sharp angle, a tight hairpin and dense traffic. Operations are plain JSON data drawn
## from the seed, so a progress trace replays exactly.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Gesture := preload("res://tests/simulation/play_gesture.gd")
const Action := Main.Toolbar.Action
const JITTER := 4.0
const ROAD_Y := 600.0
## The circuit crosses the main road at about 57 degrees, so it meets the road in two sharp junctions.
## A circle whose bottom touches the road would be tangent to it (0 degrees), and the lanes would overlap.
const LOOP_CENTER := Vector2(1000, 540)
const LOOP_RADIUS := 110.0
## Road vehicles on the network at most; an add beyond it changes nothing and is recorded as unchanged.
const VEHICLE_CAP := 10
const CATEGORIES := ["sharp_merge", "hairpin_branch", "junction_sign", "add_vehicle", "road_erase", "undo_redo", "save_reload", "traffic_soak"]
const SIGNS := {"SIGN_MAIN": Action.SIGN_MAIN, "SIGN_STOP": Action.SIGN_STOP, "SIGN_ERASE": Action.SIGN_ERASE}
const FREE_AREA := Rect2(120, 60, 1060, 640)
const WINDOW_RANGE := Vector2(6.0, 10.0)
const SOAK_RANGE := Vector2(10.0, 12.0)

var _rng := RandomNumberGenerator.new()
var _order: Array = []


func _init(seed_value: int) -> void:
	_rng.seed = seed_value
	_order = CATEGORIES.duplicate()
	for i in range(_order.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var held = _order[i]
		_order[i] = _order[j]
		_order[j] = held


## Builds the network and returns counts plus the sharpest turn of any road, in metres of the world.
static func build(tree: SceneTree, world, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var gap := rng.randf_range(90.0, 140.0)
	var angle := deg_to_rad(rng.randf_range(20.0, 35.0))
	var radius := rng.randf_range(38.0, 55.0)
	var merge_x := rng.randf_range(380.0, 440.0)
	var hairpin_x := rng.randf_range(560.0, 640.0)
	var upper := ROAD_Y - gap
	var reach := gap / tan(angle)
	# Skeleton: a straight main road and a circuit that starts and ends on it.
	await _stroke(tree, world, rng, Action.ROAD, [Vector2(200, ROAD_Y), Vector2(1120, ROAD_Y)])
	# The arc over the top, from one crossing with the road to the other.
	var half_chord := sqrt(LOOP_RADIUS * LOOP_RADIUS - pow(ROAD_Y - LOOP_CENTER.y, 2.0))
	var start_angle := atan2(ROAD_Y - LOOP_CENTER.y, -half_chord)
	var end_angle := TAU + atan2(ROAD_Y - LOOP_CENTER.y, half_chord)
	var circuit: Array = []
	for i in 25: circuit.append(LOOP_CENTER + Vector2.from_angle(lerpf(start_angle, end_angle, i / 24.0)) * LOOP_RADIUS)
	await _stroke(tree, world, rng, Action.ROAD, circuit)
	# Two bus stops on the upper side and one below the road.
	await _stroke(tree, world, rng, Action.BUS_STOP, [Vector2(250, ROAD_Y - 60)])
	await _stroke(tree, world, rng, Action.BUS_STOP, [Vector2(420, ROAD_Y + 60)])
	await _stroke(tree, world, rng, Action.BUS_STOP, [Vector2(900, ROAD_Y + 60)])
	# A parallel road at a small gap, then the sharp merge into the main road at `angle`.
	var merge_start := Vector2(merge_x + reach, upper)
	await _stroke(tree, world, rng, Action.ROAD, [Vector2(340, upper), merge_start])
	await _stroke(tree, world, rng, Action.ROAD, [merge_start, Vector2(merge_x, ROAD_Y)])
	# A tight hairpin below the main road: a 180 degree turn of `radius`, both arms on the road side.
	await _stroke(tree, world, rng, Action.ROAD, hairpin_points(Vector2(hairpin_x, ROAD_Y), Vector2.RIGHT, Vector2.DOWN, radius, 150.0))
	# Dense traffic: five cars and two buses where the merge, the hairpin and the circuit meet.
	var cars := [Vector2(300, ROAD_Y), Vector2(760, ROAD_Y), Vector2(LOOP_CENTER.x, LOOP_CENTER.y - LOOP_RADIUS), Vector2(420, upper), Vector2(hairpin_x + radius, ROAD_Y + 150.0 + radius)]
	for point in cars: await _stroke(tree, world, rng, Action.CAR, [point])
	await _stroke(tree, world, rng, Action.BUS, [Vector2(450, ROAD_Y)])
	await _stroke(tree, world, rng, Action.BUS, [Vector2(950, ROAD_Y)])
	var counts := _counts(world)
	var turn := min_turn_radius(world)
	# -1 marks a network without any measurable turn; JSON has no infinity.
	counts["min_turn_radius"] = snappedf(turn, 0.1) if is_finite(turn) else -1.0
	counts["merge_angle_deg"] = snappedf(rad_to_deg(angle), 0.1)
	counts["hairpin_radius"] = snappedf(radius, 0.1)
	counts["merge_gap"] = snappedf(gap, 0.1)
	return counts


## Points of a U-turn: `start` lies on the road, `along` is the road direction, `side` points away from it.
## Both arms are `arm` long and the turn has `radius`; the right arm stops short of the road.
static func hairpin_points(start: Vector2, along: Vector2, side: Vector2, radius: float, arm: float) -> Array:
	var points: Array = [start]
	var centre := start + side * arm + along * radius
	for i in 9:
		var a := PI * i / 8.0
		points.append(centre + (-along * cos(a) + side * sin(a)) * radius)
	points.append(start + along * (2.0 * radius) + side * arm * 0.5)
	return points


## The smallest radius of any curve in the network, from three consecutive baked points.
static func min_turn_radius(world) -> float:
	var smallest := INF
	for curve in world._roads.network.curves:
		var baked: PackedVector2Array = curve.get_baked_points()
		for i in range(1, baked.size() - 1):
			var a := baked[i - 1]
			var b := baked[i]
			var c := baked[i + 1]
			var doubled_area := absf((b - a).cross(c - a))
			if doubled_area < 1.0e-6: continue
			smallest = minf(smallest, (a.distance_to(b) * b.distance_to(c) * c.distance_to(a)) / (2.0 * doubled_area))
	return smallest


static func _counts(world) -> Dictionary:
	var junctions := 0
	for node in world._roads.network.nodes:
		if node.ports.size() >= 3: junctions += 1
	var kinds := {}
	for feature in world._features:
		if is_instance_valid(feature): kinds[feature.kind] = int(kinds.get(feature.kind, 0)) + 1
	return {
		"junctions": junctions,
		"road_cars": world._cars.filter(func(car): return is_instance_valid(car)).size(),
		"bus_stops": int(kinds.get("bus_stop", 0)),
		"roads": world._roads.paths.size(),
	}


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


## The operation for one step. `advance` is the simulated time that follows it.
func next(world, step: int) -> Dictionary:
	var category: String = _order[step] if step < _order.size() else CATEGORIES[_rng.randi_range(0, CATEGORIES.size() - 1)]
	var op: Dictionary = _make(category, world)
	op["op"] = category
	var window := SOAK_RANGE if category == "traffic_soak" else WINDOW_RANGE
	op["advance"] = snappedf(_rng.randf_range(window.x, window.y), 0.01)
	return op


func _make(category: String, world) -> Dictionary:
	match category:
		"sharp_merge":
			# A parallel stretch at a 90–140 px gap runs along the road, then turns in at 20–35 degrees.
			var merge_frame := _frame(world)
			var gap := _rng.randf_range(90.0, 140.0)
			var angle := deg_to_rad(_rng.randf_range(20.0, 35.0))
			var merge_side: Vector2 = merge_frame.side * (1.0 if _rng.randf() > 0.5 else -1.0)
			var reach: float = gap / tan(angle)
			var join: Vector2 = merge_frame.at
			var parallel: Vector2 = join + merge_frame.along * reach + merge_side * gap
			var far: Vector2 = join + merge_frame.along * (reach + _rng.randf_range(120.0, 200.0)) + merge_side * gap
			return _stroke_op(Action.ROAD, [far, parallel, join])
		"hairpin_branch":
			var hairpin_frame := _frame(world)
			var hairpin_side: Vector2 = hairpin_frame.side * (1.0 if _rng.randf() > 0.5 else -1.0)
			var radius := _rng.randf_range(38.0, 55.0)
			var arm := _rng.randf_range(110.0, 170.0)
			return _stroke_op(Action.ROAD, hairpin_points(hairpin_frame.at, hairpin_frame.along, hairpin_side, radius, arm))
		"junction_sign":
			var nodes: Array = world._roads.network.nodes
			var spot := _free_point()
			if not nodes.is_empty():
				var busy: Array = nodes.filter(func(node): return node.ports.size() >= 3)
				var pool: Array = busy if not busy.is_empty() else nodes
				spot = pool[_rng.randi_range(0, pool.size() - 1)].position
			var label: String = SIGNS.keys()[_rng.randi_range(0, SIGNS.size() - 1)]
			var sign_op := _stroke_op(SIGNS[label], [spot])
			sign_op["label"] = label
			return sign_op
		"add_vehicle":
			var bus := _rng.randf() < 0.3
			var vehicle := _stroke_op(Action.BUS if bus else Action.CAR, [_road_spot_clear_of_cars(world)])
			vehicle["vehicle"] = "bus" if bus else "car"
			return vehicle
		"road_erase":
			# A side road: the shortest curves, so that the main road is left alone.
			var erase_frame := _frame(world, true)
			return _stroke_op(Action.ROAD_ERASE, [erase_frame.at - erase_frame.side * 55.0, erase_frame.at + erase_frame.side * 55.0])
		_:
			return {"input": _input()}


## A road point with no vehicle within 40 px. A tap on a vehicle stops it instead of adding one,
## and a stopped car would hold the traffic behind it, which is not what this profile is testing.
func _road_spot_clear_of_cars(world) -> Vector2:
	var spot := Vector2.ZERO
	for attempt in 12:
		var frame: Dictionary = _frame(world)
		spot = frame.at
		var clear := true
		for car in world._cars:
			if is_instance_valid(car) and car.position.distance_to(spot) < 40.0:
				clear = false
				break
		if clear: break
	return spot


## A random point on the road with its unit tangent and normal. The shortest curves are used when `side_road` is set.
func _frame(world, side_road := false) -> Dictionary:
	var curves: Array = world._roads.network.curves.filter(func(curve): return curve.get_baked_length() > 1.0)
	if side_road and curves.size() > 1:
		curves.sort_custom(func(a, b): return a.get_baked_length() < b.get_baked_length())
		curves = curves.slice(0, maxi(1, curves.size() - 1))
	if curves.is_empty(): return {"at": _free_point(), "along": Vector2.RIGHT, "side": Vector2.DOWN}
	var curve: Curve2D = curves[_rng.randi_range(0, curves.size() - 1)]
	var at: Transform2D = curve.sample_baked_with_rotation(curve.get_baked_length() * _rng.randf_range(0.25, 0.75))
	return {"at": at.origin, "along": at.x, "side": at.y}


func _stroke_op(action: int, points: Array) -> Dictionary:
	var encoded := Gesture.encode(points)
	return {"action": action, "points": encoded, "input": _input(), "zoom": 1.0, "cancel": "", "view": Gesture.view_for(encoded, 1.0)}


func _input() -> String:
	return "touch" if _rng.randf() > 0.5 else "mouse"


func _free_point() -> Vector2:
	return Vector2(_rng.randf_range(FREE_AREA.position.x, FREE_AREA.end.x), _rng.randf_range(FREE_AREA.position.y, FREE_AREA.end.y))
