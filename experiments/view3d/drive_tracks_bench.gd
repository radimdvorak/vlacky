extends "res://experiments/view3d/comparison.gd"
## Cost of the tyre tracks and pressed crops of Free Drive on a device: one live world, a
## car really driven by `FreeDrive.step` along a winding line, on a summer field and on a
## snowy meadow beside the fixture, from the chase camera and from the cab.
## Variants of a case, everything else being the same drive:
##   on        the game as it is
##   nosample  `free_drive.tracks = null`: no samples, so no ribbon; the vehicle itself
##             still lays the crops below it down (view3d/drive_crops.gd)
##   off       the view gets no tracks either, so nothing is pressed
## The parts are timed by subclasses put in the place of the production objects; they add
## two clock reads to a call, in every variant alike.
##   kept      (returns from the map only) as `on`, but the hidden 3D view follows the
##             tracks on the map as well: a proposal, tried without production code
## The profile `drive_tracks_return` measures only `on` against `kept`.
## The profile `drive_piles` measures the piles run through instead, on an autumn and on a
## snowy meadow from the chase camera: `piles` puts one in the way every PILE_SECONDS and
## keeps all places taken, `nopiles` has no model at all. The first burst of each season
## comes first, in a short case of its own.
## The profile `drive_hitches` looks for single long frames instead: the drives of
## `drive_piles`, longer, three rounds in one world (see `_run_hitches`), every frame kept by
## hitch_recorder.gd (without probes) with the wall clock, to be matched with a system trace.
## `drive_sheets` draws the whole sheet of vehicle pictures again every second, as a new look
## does, while driving and with everything standing still: how long it takes, picture by picture.
## Its files start with the SETTLE_SECONDS that the other profiles leave out.
## The profile `drive_lift` measures giving a figure a lift: the same drive over the roads of
## the `regular` world with its live traffic, once with the lift (`lift`) and once without
## (`nolift`), with the same stops. Every frame belongs to a part of the drive; besides, the
## longest frame right after each single moment (looking for somebody, the invitation, the
## figure getting in, a junction, getting out ...) is given next to the frames around it.
## The first ride of the world is a case of its own (`cold`). The details of a case are too long
## for a line of the Android log, so they go to a file, as those of `drive_hitches` do.
## The profile `drive_wash` measures mud and the wash at the filling station: a drive along
## the road, a stop under the roof and on, once with every vehicle muddy and the driven one
## washed (`wash`), once with all of them clean (`clean`) and the same stop; from the cab, into
## which the game moves the camera by itself, and from behind, as a child may choose it. The
## first wash of the world is again a case of its own (`cold`), starting clean and dirtying
## all vehicles after settling so the first mud is measured too, and details go to files.
## `stress` measures the field only; `regular` also the full buffer and the way from the
## map to 3D with it. A discarded case comes first.
const Tracks := preload("res://scripts/drive_tracks.gd")
const Ribbon := preload("res://scripts/view3d/drive_track_ribbon.gd")
const DriveCrops := preload("res://scripts/view3d/drive_crops.gd")
const Piles := preload("res://scripts/drive_piles.gd")
const VehicleAtlas := preload("res://scripts/vehicle_atlas.gd")
const FreeDrive := preload("res://scripts/free_drive.gd")
const LiftWishes := preload("res://scripts/lift_wishes.gd")
const PileBatch := preload("res://scripts/view3d/drive_pile_batch.gd")
const CarWash := preload("res://scripts/car_wash.gd")
const WashFoam := preload("res://scripts/view3d/wash_foam.gd")
const VehicleMud := preload("res://scripts/view3d/vehicle_mud.gd")
const FuelStation := preload("res://scripts/fuel_station.gd")
const HITCH_PROFILES := ["drive_hitches", "drive_sheets"]
const PILE_PROFILES := ["drive_piles", "drive_hitches", "drive_sheets"]
const HITCH_MS := 50.0
const HITCH_SECONDS := 40.0
const SHEET_SECONDS := 1.0
const HITCH_FILES := "/sdcard/Android/data/cz.vlacky.hra.benchmark/files/"
const CENTER := Vector2(1248, 1840)
const FIELD := Rect2i(17, 35, 19, 8)
const START_SECONDS := 25.0  # Driven at once before a case, for a few hundred samples.
const SETTLE_SECONDS := 3.0
const STEP := 1.0 / 30.0
const PILE_SECONDS := 2.5
## The drive of `drive_lift`: corners of the lane, the place of the figure, where the look
## around begins, and the time spent standing at the pick-up and at the goal.
const LIFT_ROUTE := [Vector2(700, 403), Vector2(1885, 403), Vector2(1885, 1267), Vector2(2560, 1267)]
const LIFT_LOOK := Vector2(1100, 403)
const LIFT_FIGURE := Vector2(1580, 445)
const LIFT_HOUSE := Vector2(2028, 1304)
const LIFT_STAND_SECONDS := 4.0
const LIFT_AFTER_SECONDS := 4.0
const LIFT_LIMIT_SECONDS := 80.0
const LIFT_SLOW_FRAMES := 200
## The preset drive (`drive_preset`): about this many pixels along the settlement's roads, through
## at least this many junctions, from behind the car; the measured seconds are capped below.
const PRESET_ROUTE_LENGTH := 10000.0
const PRESET_ROUTE_JUNCTIONS := 3
const PRESET_DRIVE_SECONDS := 75.0
## The parts of the drive, one after the other.
const LIFT_PARTS := ["cruise", "invited", "pickup", "ride", "goal", "after"]
## The drive of `drive_wash`: where the station may stand, its corners from there, and the
## seconds spent under the roof and after it.
const WASH_PLACES := [Vector2(1500, 440), Vector2(1400, 440), Vector2(1600, 440), Vector2(1300, 440), Vector2(1200, 440), Vector2(1700, 440), Vector2(1100, 440)]
const WASH_ROUTE := [Vector2(-360, -35), Vector2(-85, -35), Vector2(-30, -3), Vector2(30, -3), Vector2(105, -35), Vector2(420, -35)]
const WASH_STAND_SECONDS := 10.0
const WASH_AFTER_SECONDS := 3.0
const WASH_MUD_FRAME := 30
const WASH_PARTS := ["cruise", "stand", "after"]
## A moment is judged by this many frames after it, against the ones around them.
const MOMENT_FRAMES := 10
const MOMENT_AROUND := 20
## A burst is judged by its first frames against as many as these around them.
const BURST_FRAMES := 4
const AROUND_FRAMES := 12

## Microseconds of the parts in the running frame.
class Parts:
	static var spent := {"step": 0, "drive": 0, "ribbon": 0, "crops": 0, "piles": 0, "batch": 0, "lift": 0, "wash": 0, "foam": 0, "mud": 0}

class TimedTracks extends Tracks:
	func step(delta: float, season: String, generation: int, editing := false) -> void:
		var from := Time.get_ticks_usec()
		super(delta, season, generation, editing)
		Parts.spent.step += Time.get_ticks_usec() - from
	func drive(position: Vector2, heading: Vector2, kind: int, long_body: bool) -> void:
		var from := Time.get_ticks_usec()
		super(position, heading, kind, long_body)
		Parts.spent.drive += Time.get_ticks_usec() - from

class TimedRibbon extends Ribbon:
	func sync(tracks: Tracks, season: String) -> void:
		var from := Time.get_ticks_usec()
		super(tracks, season)
		Parts.spent.ribbon += Time.get_ticks_usec() - from

class TimedCrops extends DriveCrops:
	func sync(crops, tracks: Tracks, driven: State.VehiclePose) -> void:
		var from := Time.get_ticks_usec()
		super(crops, tracks, driven)
		Parts.spent.crops += Time.get_ticks_usec() - from
	func done() -> bool:
		return _cursor <= maxi(_done, _tracks.first) and _done == _tracks.next

class TimedPiles extends Piles:
	func step(delta: float, for_season: String, generation: int, vehicle: Node2D = null, editing := false) -> void:
		var from := Time.get_ticks_usec()
		super(delta, for_season, generation, vehicle, editing)
		Parts.spent.piles += Time.get_ticks_usec() - from
	func drive(position: Vector2, rotation: float, speed: float, long_body: bool) -> float:
		var from := Time.get_ticks_usec()
		var force := super(position, rotation, speed, long_body)
		Parts.spent.piles += Time.get_ticks_usec() - from
		return force

## For the other profiles: none ever appears, so none is hit or drawn either.
class NoPiles extends Piles:
	func step(_delta: float, _season: String, _generation: int, _vehicle: Node2D = null, _editing := false) -> void: pass

class TimedBatch extends PileBatch:
	func sync(piles: Piles, season: String) -> void:
		var from := Time.get_ticks_usec()
		super(piles, season)
		Parts.spent.batch += Time.get_ticks_usec() - from

## One figure and one house, so that every drive is the same; `off` asks nobody.
class BenchLifts extends LiftWishes:
	var off := false
	var target: Node2D
	func step(delta: float) -> void:
		if off: return
		var from := Time.get_ticks_usec()
		super(delta)
		Parts.spent.lift += Time.get_ticks_usec() - from
	func _places(item, from: Vector2) -> Array:
		super(item, from)
		return [target]

class TimedWash extends CarWash:
	func step(delta: float, driven: Node2D) -> void:
		var from := Time.get_ticks_usec()
		super(delta, driven)
		Parts.spent.wash += Time.get_ticks_usec() - from

class TimedFoam extends WashFoam:
	func sync(view, washed: Array) -> void:
		var from := Time.get_ticks_usec()
		super(view, washed)
		Parts.spent.foam += Time.get_ticks_usec() - from

class TimedMud extends VehicleMud:
	func sync(model: Node3D, pose, winter: bool, phase := "day") -> void:
		var from := Time.get_ticks_usec()
		super(model, pose, winter, phase)
		Parts.spent.mud += Time.get_ticks_usec() - from

## Where the time of a frame's update goes, and what was made for the first time in it.
class Phases:
	## [name, microseconds] of the marks of the running frame.
	static var at := []
	static var sheet_us := 0
	static var paint_us := 0
	## Microseconds of each picture on the sheet.
	static var pictures := []
	static var added := []
	static func reset() -> void:
		at.clear()
		added.clear()
		pictures = []
		sheet_us = 0
		paint_us = 0

## Marks the moment at which the nodes of lower priority have been processed.
class PhaseMark extends Node:
	func _init(mark: String, priority: int) -> void:
		name = mark
		process_priority = priority
	func _process(_delta: float) -> void:
		Phases.at.append([String(name), Time.get_ticks_usec()])

class TimedPicture extends VehicleAtlas.Picture:
	func _draw() -> void:
		var from := Time.get_ticks_usec()
		super()
		var spent := Time.get_ticks_usec() - from
		Phases.pictures.append(spent)
		Phases.sheet_us += spent

class TimedSheet extends VehicleAtlas.Sheet:
	func picture() -> VehicleAtlas.Picture:
		return TimedPicture.new()

class TimedAtlas extends VehicleAtlas:
	func paint(canvas: CanvasItem, kind: String, color: Color, braking := false, lights := false, winter := false) -> bool:
		var from := Time.get_ticks_usec()
		var done := super(canvas, kind, color, braking, lights, winter)
		Phases.paint_us += Time.get_ticks_usec() - from
		return done
	func _new_page() -> void:
		super()
		var page: Dictionary = _pages.back()
		page.art.free()
		page.art = TimedSheet.new()
		page.art.scale = Vector2.ONE * SCALE
		page.viewport.add_child(page.art)

## Names of the parts to run, for trying the benchmark on a PC; empty means all.
var only := ""
var drive_seconds := HITCH_SECONDS
var hitch_rounds := [1, 2, 3]
var _sheet_every := 0.0
## The car and the whole simulation stand still; the picture is drawn as before.
var _standing := false
## The hidden view follows on the map; the longest its two parts took there in a frame.
var _keeping := false
var _kept_longest := {"ribbon": 0.0, "crops": 0.0}
## The cases of `drive_lift`; a PC tries two of them.
var lift_order := ["cold", "lift", "nolift", "nolift", "lift", "lift", "nolift", "nolift", "lift"]
## The cases of `drive_wash`: variant and camera.
var wash_order := [["cold", "cab"], ["wash", "cab"], ["clean", "cab"], ["clean", "cab"], ["wash", "cab"], ["wash", "behind"], ["clean", "behind"], ["clean", "behind"], ["wash", "behind"]]
## Frames as long as this are described in the file of `drive_lift`.
var slow_ms := HITCH_MS
var _lifts: BenchLifts
var _figure: Node2D
var _experiment
var _world
var _view
var _drive
var _car: Node2D
var _tracks: TimedTracks
var _piles: TimedPiles
var _next_pile := INF
var _recorded := 0
var _line := PackedVector2Array()
var _goal := 0
## Full lock all the time: only that fills the buffer before its beginning fades.
var _circling := false
var _side := 1.0
var _circled := 0.0
var _heading := 0.0
## Junctions on the preset drive route, for its report.
var _preset_junctions := 0


func _run_inner() -> Dictionary:
	if DisplayServer.get_name() == "headless":
		push_error("Real rendering is required for the drive track benchmark.")
		return {}
	profile = ""
	game_ui = true
	clock = "realtime"
	_experiment = await spawn({})
	if _experiment == null: return {}
	_world = _experiment.world
	_view = _experiment.view
	_drive = _world._free_drive
	_experiment.controller.frame_guard_enabled = false  # One picture size for all.
	_install()
	_line = _winding()
	for car in _world._cars:
		if car.kind == "car":
			_car = car
			break
	var results: Array = []
	if profile_label == "drive_preset": return await _run_preset_drive(results)
	if profile_label == "drive_lift": return await _run_lift(results)
	if profile_label == "drive_wash": return await _run_wash(results)
	if profile_label == "drive_piles": return await _run_piles(results)
	if profile_label == "drive_hitches": return await _run_hitches(results)
	if profile_label == "drive_sheets": return await _run_sheets(results)
	await _scene("field")
	if profile_label == "drive_tracks_return": only = "return"
	await _case("discarded", "chase", "on", START_SECONDS, 5.0)
	for camera in ["chase", "cab"]:
		if only not in ["", "field"]: break
		var order := ["on", "nosample", "off", "off", "nosample", "on"]
		for i in order.size(): results.append(await _case("field", camera, order[i], START_SECONDS, measure_seconds, 1 + i / 3))
	if fixture != "stress":
		if only in ["", "cap"]: for variant in ["on", "off"]: results.append(await _case("fieldcap", "chase", variant, 0.0, measure_seconds))
		if only in ["", "cap"]: for kind in ["same", "edited", "late"]:
			for i in 4: results.append(await _return(kind, ["on", "off", "off", "on"][i], 1 + i / 2))
		if only == "return":
			for kind in ["same", "late"]:
				for i in 4: results.append(await _return(kind, ["on", "kept", "kept", "on"][i], 1 + i / 2))
			return await _finish(results)
		await _scene("snow")
		for camera in ["chase", "cab"]:
			var order := ["on", "off", "off", "on"]
			for i in order.size(): results.append(await _case("snow", camera, order[i], START_SECONDS, measure_seconds, 1 + i / 2))
		for variant in ["on", "off"]: results.append(await _case("snowcap", "chase", variant, 0.0, measure_seconds))
	return await _finish(results)


func _run_piles(results: Array) -> Dictionary:
	for scene in ["autumn", "snow"]:
		await _scene(scene)
		await _case("discarded", "chase", "nopiles", START_SECONDS, 5.0)
		results.append(await _case(scene, "chase", "firstpile", 0.1, 8.0))
		var order := ["piles", "nopiles", "nopiles", "piles"]
		for i in order.size(): results.append(await _case(scene, "chase", order[i], START_SECONDS, measure_seconds, 1 + i / 2))
	return await _finish(results)


## The preset drive: a car driven by hand from behind through the finished world, along its roads
## and over several junctions, under live traffic. The route is walked on the road network from the
## longest edge (see `_preset_route`), so it fits every kind and seed; the same drive on the tablet.
func _run_preset_drive(results: Array) -> Dictionary:
	_measure_frames()
	_line = _preset_route()
	if _line.size() < 100:
		push_error("The preset world has no drivable route of %d px" % int(PRESET_ROUTE_LENGTH))
		return {}
	await _scene("summer")
	results.append(await _preset_case(1))
	return await _finish(results)


## One hand drive along the route, from behind the car (chase camera), about a minute measured.
func _preset_case(repeat: int) -> Dictionary:
	_experiment.controller.set_mode(2, _car.get_instance_id())
	if not _world.request_free_drive_start(_car.get_instance_id()):
		push_error("Free Drive did not start")
		return {}
	_drive.assist_enabled = false
	_world.set_chase_camera(true)
	_place()
	_car.support_road = -1
	_drive.support = null
	await _wipe()
	var times: Array[float] = []
	var builds: int = _view.geometry_builds
	var measured := 0.0
	var sync := 0.0
	var draws := 0.0
	var primitives := 0.0
	var driven := 0.0
	var traffic := 0.0
	var trains := 0.0
	var slow: Array = []
	var sizes := {}
	_first_uses(sizes)
	Phases.reset()
	var started := Time.get_ticks_usec()
	var previous := started
	while true:
		await get_tree().process_frame
		var update_from := Time.get_ticks_usec()
		_steer()
		# Brake calmly for the end of the route, as in the lift drive.
		var left: float = float(_line.size() - 8 - _goal) * 6.0
		if _drive.drive_speed * _drive.drive_speed >= 2.0 * FreeDrive.BRAKE_DECEL * 0.45 * maxf(left, 0.0):
			_drive.gas_held = false
			_drive.brake_held = _drive.drive_speed > 6.0
		else: _drive.brake_held = false
		if _world._wash_cab: _world.set_chase_camera(true)
		for name in Parts.spent: Parts.spent[name] = 0
		var at := _car.position
		var cars: Array = _world._cars.map(func(car): return car.position)
		var heads: Array = _world._trains.map(func(train): return train.cars[0].global_position)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var ms := (now - previous) / 1000.0
		var settling := (now - started) / 1000000.0 < SETTLE_SECONDS
		var made := _first_uses(sizes)
		if ms >= slow_ms and slow.size() < LIFT_SLOW_FRAMES:
			var facts := _slow_frame(previous, update_from, now, made)
			facts.merge({"part": "settle" if settling else "drive", "index": -1 if settling else times.size(), "second": (now - started) / 1000000.0, "after": ""})
			slow.append(facts)
		Phases.reset()
		previous = now
		if (now - started) / 1000000.0 > LIFT_LIMIT_SECONDS + PRESET_DRIVE_SECONDS:
			push_error("The preset drive did not finish at %s" % str(_car.position))
			return {}
		if settling: continue
		times.append(ms)
		measured += ms / 1000.0
		sync += _experiment.controller.last_sync_ms
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		driven += at.distance_to(_car.position)
		for i in cars.size():
			if _world._cars[i] != _car: traffic += cars[i].distance_to(_world._cars[i].position)
		for i in heads.size(): trains += heads[i].distance_to(_world._trains[i].cars[0].global_position)
		if _goal >= _line.size() - 8 or measured >= PRESET_DRIVE_SECONDS: break
	_world.request_free_drive_stop(false)
	var line := {"mode": "preset_chase_%d" % repeat, "builds": _view.geometry_builds - builds, "view_sync_ms": snappedf(sync / times.size(), 0.001), "route_points": _line.size(), "route_junctions": _preset_junctions}
	var details := {"mode": line.mode, "parts": {"drive": [times.size(), snappedf(_spread(_sorted(times))[1], 0.1), snappedf(_spread(_sorted(times))[2], 0.1)]}, "slow": slow, "frames": times}
	_save_file("preset_%d" % repeat, details)
	return _report("preset", "chase", "preset", repeat, times, line, {"driven": snappedf(driven, 0.1), "car_distance_world": snappedf(traffic, 0.1), "train_distance_world": snappedf(trains, 0.1), "route_points": _line.size(), "route_junctions": _preset_junctions, "draw_calls_mean": snappedf(draws / times.size(), 0.1), "primitives_mean": roundi(primitives / times.size())})


## A fixed route along the settlement's road lanes: from the longest edge, at every junction on to
## the next port in turn (deterministically rotated by the junctions already passed), over a dead
## end back along the same edge. Points every 12 px from `lane_frame`, as `_steer` expects.
func _preset_route() -> PackedVector2Array:
	var network = _world._roads.network
	var line := PackedVector2Array()
	_preset_junctions = 0
	if network.edges.is_empty(): return line
	var edge_id := 0
	for i in network.edges.size():
		if float(network.edges[i].length) > float(network.edges[edge_id].length): edge_id = i
	var direction := 1
	var length := 0.0
	var guard := 0
	while (length < PRESET_ROUTE_LENGTH or _preset_junctions < PRESET_ROUTE_JUNCTIONS) and guard < 80:
		guard += 1
		var edge: Dictionary = network.edges[edge_id]
		var step := 12.0
		var at := 0.0
		while at <= float(edge.length):
			var point: Vector2 = network.lane_frame(edge_id, direction, at).origin
			if line.is_empty() or point.distance_squared_to(line[-1]) > 1.0: line.append(point)
			at += step
		var tail: Vector2 = network.lane_frame(edge_id, direction, float(edge.length)).origin
		if tail.distance_squared_to(line[-1]) > 1.0: line.append(tail)
		length += float(edge.length)
		var node: int = edge.to if direction > 0 else edge.from
		if network.nodes[node].ports.size() >= 3: _preset_junctions += 1
		var options: Array = network.nodes[node].ports.filter(func(port): return port.edge != edge_id)
		if options.is_empty():
			direction = -direction
			continue
		var port: Dictionary = options[_preset_junctions % options.size()]
		edge_id = int(port.edge)
		direction = int(port.direction)
	return line


func _run_lift(results: Array) -> Dictionary:
	_measure_frames()
	_line = _rounded(LIFT_ROUTE, 56.0)
	_lifts = BenchLifts.new()
	_lifts.world = _world
	_world._lifts = _lifts
	for feature in _world._features:
		if feature.is_house() and feature.position.distance_to(LIFT_HOUSE) < 1.0: _lifts.target = feature
	_figure = preload("res://scripts/cargo.gd").new()
	_figure.character_kind = "person"
	_figure.look = 3
	_world._cargo_layer.add_child(_figure)
	_world._cargo.append(_figure)
	_world.world_state.notify_edited()
	_lift_reset()
	await _scene("summer")
	_drive.start(_car)
	var pickup = _lifts.circle_near(_figure, _figure.global_position, LiftWishes.PICKUP_REACH)
	var goal = _lifts.goal_circle_of(_figure, _lifts.target) if _lifts.target != null else null
	_drive.stop()
	if pickup == null or goal == null:
		push_error("The world has no place for the lift")
		return {}
	var stops := [_nearest_on_line(pickup.position), _nearest_on_line(goal.position)]
	var repeats := {"cold": 0, "lift": 0, "nolift": 0}
	for variant in lift_order:
		repeats[variant] += 1
		var result := await _lift_case(variant, stops, repeats[variant])
		if result.is_empty():
			await _finish(results)
			return {}
		results.append(result)
	return await _finish(results)


func _run_wash(results: Array) -> Dictionary:
	_measure_frames()
	var wash := TimedWash.new()
	wash.world = _world
	_world._car_wash = wash
	var station := FuelStation.new()
	station.world = _world
	_world.add_child(station)
	if not WASH_PLACES.any(func(place): return station.place_near(place)):
		push_error("The world has no place for the station")
		return {}
	_world._features.append(station)
	_world.world_state.notify_edited()
	_world.invalidate_free_drive_obstacles()
	_line = _rounded(WASH_ROUTE.map(func(corner): return station.to_global(corner)), 24.0)
	# The view is built anew with the timed parts, so that they are prepared as in the game.
	_view.wash_foam.queue_free()
	_view.wash_foam = TimedFoam.new()
	_view.add_child(_view.wash_foam)
	_view.vehicle_mud = TimedMud.new()
	await _scene("summer")
	var stop := _nearest_on_line(station.to_global(Vector2(15, -3)))
	var repeats := {}
	for entry in wash_order:
		var name := "%s_%s" % entry
		repeats[name] = repeats.get(name, 0) + 1
		var result := await _wash_case(station, entry[0], entry[1], stop, 0 if entry[0] == "cold" else repeats[name])
		if result.is_empty():
			await _finish(results)
			return {}
		results.append(result)
	return await _finish(results)


## One drive to the station, the stop under its roof and a little of the way on.
func _wash_case(station: Node2D, variant: String, camera: String, stop: int, repeat: int) -> Dictionary:
	var cold := variant == "cold"
	var dirty := variant != "clean"
	_experiment.controller.set_mode(2, _car.get_instance_id())
	if not _world.request_free_drive_start(_car.get_instance_id()):
		push_error("Free Drive did not start")
		return {}
	_drive.assist_enabled = false
	_world.set_chase_camera(true)
	_world._car_wash.clear()
	_car.support_road = -1
	_drive.support = null
	for car in _world._cars:
		car.mud = 1.0 if dirty and not cold else 0.0
		car.foam = 0.0
		car.shine = 0.0
	await _wipe()
	# The first drive waits for the prepared 3D view, or a part of the way would be driven before it.
	while _experiment.controller.preparing: await get_tree().process_frame
	_place()
	var times: Array[float] = []
	var parts: Array[int] = []
	var own := {"wash": [], "foam": [], "mud": []}
	var moments := {}
	var part := 0
	var stood := 0.0
	var part_seconds := 0.0
	var builds: int = _view.geometry_builds
	var sync := 0.0
	var draws := 0.0
	var primitives := 0.0
	var driven := 0.0
	var traffic := 0.0
	var trains := 0.0
	var slow: Array = []
	var sizes := {}
	_first_uses(sizes)
	Phases.reset()
	var started := Time.get_ticks_usec()
	var previous := started
	while part < WASH_PARTS.size():
		await get_tree().process_frame
		var update_from := Time.get_ticks_usec()
		_steer()
		if part == 0:
			var left: float = (stop - _goal) * 6.0
			if _drive.drive_speed * _drive.drive_speed >= 2.0 * FreeDrive.BRAKE_DECEL * 0.45 * maxf(left, 0.0):
				_drive.gas_held = false
				_drive.brake_held = _drive.drive_speed > 6.0
			else: _drive.brake_held = false
		elif part == 1:
			_drive.clear_inputs()
			_drive.brake_held = _drive.drive_speed > 0.5
		if camera == "behind" and _world._wash_cab: _world.set_chase_camera(true)
		if cold and not moments.has("mud") and times.size() >= WASH_MUD_FRAME:
			for car in _world._cars: car.mud = 1.0
			moments.mud = times.size()
		for name in Parts.spent: Parts.spent[name] = 0
		var at := _car.position
		var cars: Array = _world._cars.map(func(car): return car.position)
		var heads: Array = _world._trains.map(func(train): return train.cars[0].global_position)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var ms := (now - previous) / 1000.0
		var index := times.size()
		var settling := (now - started) / 1000000.0 < SETTLE_SECONDS
		var made := _first_uses(sizes)
		if ms >= slow_ms and slow.size() < LIFT_SLOW_FRAMES:
			var facts := _slow_frame(previous, update_from, now, made)
			facts.merge({"part": "settle" if settling else WASH_PARTS[part], "index": -1 if settling else index, "second": (now - started) / 1000000.0, "after": "" if moments.is_empty() else moments.keys()[-1]})
			slow.append(facts)
		Phases.reset()
		previous = now
		if (now - started) / 1000000.0 > LIFT_LIMIT_SECONDS:
			push_error("The drive got stuck in the part %s at %s" % [WASH_PARTS[part], str(station.to_local(_car.position))])
			return {}
		if settling: continue
		times.append(ms)
		parts.append(part)
		for name in own: own[name].append(Parts.spent[name] / 1000.0)
		part_seconds += ms / 1000.0
		sync += _experiment.controller.last_sync_ms
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		driven += at.distance_to(_car.position)
		for i in cars.size():
			if _world._cars[i] != _car: traffic += cars[i].distance_to(_world._cars[i].position)
		for i in heads.size(): trains += heads[i].distance_to(_world._trains[i].cars[0].global_position)
		if part == 1 and absf(_drive.drive_speed) < 0.5: stood += ms / 1000.0
		# What has just been drawn for the first time; without mud the same moments by the clock.
		if _world._under_wash and not moments.has("roof"): moments.roof = index
		if part == 1:
			if (_car.foam > 0.0 if dirty else stood >= 0.4) and not moments.has("foam"): moments.foam = index
			if (_car.shine > 0.0 if dirty else stood >= 8.4) and not moments.has("glint"): moments.glint = index
		if part == 2 and not _world._under_wash and not moments.has("away"): moments.away = index
		var done := false
		match part:
			0: done = _goal >= stop - 4 and _drive.drive_speed < 8.0
			1: done = stood >= WASH_STAND_SECONDS
			2: done = part_seconds >= WASH_AFTER_SECONDS
		if not done: continue
		if part == 1 and dirty and _car.mud > 0.0:
			push_error("The car was not washed at %s (%.2f)" % [str(station.to_local(_car.position)), _car.mud])
			return {}
		part += 1
		part_seconds = 0.0
	_world.request_free_drive_stop(false)
	var line := {"mode": "road_%s_%s_%d" % [camera, variant, repeat], "builds": _view.geometry_builds - builds, "view_sync_ms": snappedf(sync / times.size(), 0.001)}
	for name in own: line[name + "_ms"] = _spread(_sorted(own[name]))
	var details := {"mode": line.mode, "parts": {}, "moments": {}, "slow": slow, "frames": times, "frame_parts": parts}
	for i in WASH_PARTS.size():
		var spread := _spread(_sorted(range(times.size()).filter(func(at): return parts[at] == i).map(func(at): return times[at])))
		# Frames, P95, the longest.
		details.parts[WASH_PARTS[i]] = [parts.count(i), snappedf(spread[1], 0.1), snappedf(spread[2], 0.1)]
	for name in moments:
		var from: int = moments[name]
		var around: Array = _sorted(times.slice(maxi(0, from - MOMENT_AROUND), from) + times.slice(from + MOMENT_FRAMES, from + MOMENT_FRAMES + MOMENT_AROUND))
		# The longest of its first frames, the median and the longest of those around.
		if not around.is_empty(): details.moments[name] = [snappedf(times.slice(from, from + MOMENT_FRAMES).max(), 0.1), snappedf(around[around.size() / 2], 0.1), snappedf(around[-1], 0.1)]
	line.parts = details.parts
	if cold:
		if details.moments.has("mud"): line.first_mud_ms = details.moments.mud[0]
		if details.moments.has("foam"): line.first_foam_ms = details.moments.foam[0]
	_save_file("%s_%s_%d" % [camera, variant, repeat], details)
	return _report("road", camera, variant, repeat, times, line, {"driven": snappedf(driven, 0.1), "car_distance_world": snappedf(traffic, 0.1), "train_distance_world": snappedf(trains, 0.1), "draw_calls_mean": snappedf(draws / times.size(), 0.1), "primitives_mean": roundi(primitives / times.size())})


## The figure stands by the road again, as before the first ride.
func _lift_reset() -> void:
	_figure.place(_world._cargo_layer, _world._cargo_layer.to_local(LIFT_FIGURE), false)
	_figure.home = null
	_figure.show()
	_world._refresh_wishes()


func _nearest_on_line(point: Vector2) -> int:
	var best := 0
	for i in _line.size():
		if _line[i].distance_squared_to(point) < _line[best].distance_squared_to(point): best = i
	return best


## A way along `corners` with rounded turns, in steps of about 6 units as in `_winding`.
static func _rounded(corners: Array, radius: float) -> PackedVector2Array:
	var curve := Curve2D.new()
	for i in corners.size():
		if i == 0 or i == corners.size() - 1:
			curve.add_point(corners[i])
			continue
		var before: Vector2 = (corners[i - 1] - corners[i]).normalized()
		var after: Vector2 = (corners[i + 1] - corners[i]).normalized()
		curve.add_point(corners[i] + before * radius, Vector2.ZERO, before * -radius * 0.55)
		curve.add_point(corners[i] + after * radius, after * -radius * 0.55, Vector2.ZERO)
	var line := PackedVector2Array()
	for i in int(curve.get_baked_length() / 6.0): line.append(curve.sample_baked(i * 6.0))
	return line


## One drive along the route with its two stops. The parts and the moments without a lift
## are those of the same places and times.
func _lift_case(variant: String, stops: Array, repeat: int) -> Dictionary:
	var with_lift := variant != "nolift"
	_experiment.controller.set_mode(2, _car.get_instance_id())
	_lift_reset()
	_lifts.off = not with_lift
	_lifts.rng.seed = 7
	if not _world.request_free_drive_start(_car.get_instance_id()):
		push_error("Free Drive did not start")
		return {}
	_drive.assist_enabled = false
	_world.set_chase_camera(true)
	_place()
	_car.support_road = -1  # The last drive ended on the ramp of a bridge.
	_drive.support = null
	await _wipe()
	_lifts._quiet = INF
	var look_at := _nearest_on_line(LIFT_LOOK)
	var junctions: Array = _world._roads.network.junctions
	var times: Array[float] = []
	var parts: Array[int] = []
	var lift_us: Array[int] = []
	var moments := {}  # Name: index of its first frame.
	var part := 0
	var stood := 0.0
	var part_seconds := 0.0
	var near_junction := false
	var builds: int = _view.geometry_builds
	var measured := 0.0
	var sync := 0.0
	var draws := 0.0
	var primitives := 0.0
	var driven := 0.0
	var traffic := 0.0
	var trains := 0.0
	var slow: Array = []
	var sizes := {}
	_first_uses(sizes)
	Phases.reset()
	var lod_changes: int = _view.model_lod.changes
	var last_builds := builds
	var started := Time.get_ticks_usec()
	var previous := started
	while part < LIFT_PARTS.size():
		await get_tree().process_frame
		var update_from := Time.get_ticks_usec()
		_steer()
		if part in [0, 1, 3]:
			# Brakes calmly to stand in the next circle.
			var left: float = (stops[0 if part < 3 else 1] - _goal) * 6.0
			if _drive.drive_speed * _drive.drive_speed >= 2.0 * FreeDrive.BRAKE_DECEL * 0.45 * maxf(left, 0.0):
				_drive.gas_held = false
				_drive.brake_held = _drive.drive_speed > 6.0
			else: _drive.brake_held = false
		elif part in [2, 4]:
			_drive.clear_inputs()
			_drive.brake_held = _drive.drive_speed > 6.0
		for name in Parts.spent: Parts.spent[name] = 0
		var at := _car.position
		var cars: Array = _world._cars.map(func(car): return car.position)
		var heads: Array = _world._trains.map(func(train): return train.cars[0].global_position)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var ms := (now - previous) / 1000.0
		var index := times.size()
		var settling := (now - started) / 1000000.0 < SETTLE_SECONDS
		var made := _first_uses(sizes)
		if ms >= slow_ms and slow.size() < LIFT_SLOW_FRAMES:
			var facts := _slow_frame(previous, update_from, now, made)
			facts.merge({"part": "settle" if settling else LIFT_PARTS[part], "index": -1 if settling else index, "second": (now - started) / 1000000.0, "after": "" if moments.is_empty() else moments.keys()[-1], "lod_changes": _view.model_lod.changes - lod_changes, "builds": _view.geometry_builds - last_builds})
			slow.append(facts)
		Phases.reset()
		lod_changes = _view.model_lod.changes
		last_builds = _view.geometry_builds
		previous = now
		if (now - started) / 1000000.0 > LIFT_LIMIT_SECONDS:
			push_error("The drive got stuck in the part %s at %s" % [LIFT_PARTS[part], str(_car.position)])
			return {}
		if settling: continue
		times.append(ms)
		parts.append(part)
		lift_us.append(Parts.spent.lift)
		measured += ms / 1000.0
		part_seconds += ms / 1000.0
		sync += _experiment.controller.last_sync_ms
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		driven += at.distance_to(_car.position)
		for i in cars.size():
			if _world._cars[i] != _car: traffic += cars[i].distance_to(_world._cars[i].position)
		for i in heads.size(): trains += heads[i].distance_to(_world._trains[i].cars[0].global_position)
		# What has just been drawn for the first time.
		if with_lift:
			if part == 1 and _lifts.waiting != null and not moments.has("invitation"): moments.invitation = index
			if part == 2 and _lifts.boarding and not moments.has("boarding"): moments.boarding = index
			if part == 2 and _lifts.passenger != null and not moments.has("seated"): moments.seated = index
			if part == 4 and _lifts.passenger == null and not moments.has("out"): moments.out = index
			if part >= 4 and not _figure.visible and not moments.has("home"): moments.home = index
		var close := junctions.any(func(junction): return junction.distance_to(_car.position) < 130.0)
		if part == 3 and close and not near_junction: moments["junction_%d" % (2 if moments.has("junction_1") else 1)] = index
		near_junction = close
		# On to the next part.
		if part in [2, 4]: stood = stood + ms / 1000.0 if absf(_drive.drive_speed) < 0.5 else 0.0
		var done := false
		match part:
			0: done = _goal >= look_at
			1: done = _goal >= stops[0] - 6 and _drive.drive_speed < 8.0
			3: done = _goal >= stops[1] - 6 and _drive.drive_speed < 8.0
			2, 4: done = stood >= LIFT_STAND_SECONDS
			5: done = part_seconds >= LIFT_AFTER_SECONDS
		if not with_lift:
			# The same moments by the clock.
			if part == 2:
				if stood >= 0.35 and not moments.has("boarding"): moments.boarding = index
				if stood >= 0.95 and not moments.has("seated"): moments.seated = index
			if part == 4:
				if stood >= 0.35 and not moments.has("out"): moments.out = index
				if stood >= 3.0 and not moments.has("home"): moments.home = index
		if not done: continue
		if part == 0:
			_lifts._quiet = 0.0
			moments.search = index + 1
			if not with_lift: moments.invitation = index + 4
		if with_lift and ((part == 2 and _lifts.passenger != _figure) or (part == 4 and _lifts.passenger != null)):
			push_error("The figure did not %s" % ("get in" if part == 2 else "get out"))
			return {}
		part += 1
		part_seconds = 0.0
		stood = 0.0
	_world.request_free_drive_stop(false)
	var line := {"mode": "roads_chase_%s_%d" % [variant, repeat], "builds": _view.geometry_builds - builds, "view_sync_ms": snappedf(sync / times.size(), 0.001)}
	var details := {"parts": {}, "moments": {}, "slow": slow, "frames": times, "frame_parts": parts, "lift_us": lift_us}
	for i in LIFT_PARTS.size():
		var own: Array = range(times.size()).filter(func(at): return parts[at] == i).map(func(at): return times[at])
		var spread := _spread(_sorted(own))
		var longest := 0
		for at in times.size(): if parts[at] == i: longest = maxi(longest, lift_us[at])
		# Frames, P95, the longest, frames of 50 ms and more, the longest step of the lift.
		details.parts[LIFT_PARTS[i]] = [own.size(), snappedf(spread[1], 0.1), snappedf(spread[2], 0.1), own.filter(func(ms): return ms >= HITCH_MS).size(), snappedf(longest / 1000.0, 0.01)]
	for name in moments:
		var from: int = moments[name]
		var around: Array = _sorted(times.slice(maxi(0, from - MOMENT_AROUND), from) + times.slice(from + MOMENT_FRAMES, from + MOMENT_FRAMES + MOMENT_AROUND))
		var first := times.slice(from, from + MOMENT_FRAMES)
		if first.is_empty() or around.is_empty(): continue
		# The longest of its first frames, the median and the longest of those around, its step.
		details.moments[name] = [snappedf(first.max(), 0.1), snappedf(around[around.size() / 2], 0.1), snappedf(around[-1], 0.1), snappedf(lift_us.slice(from, from + MOMENT_FRAMES).max() / 1000.0, 0.01)]
	details.mode = line.mode
	_save_file("%s_%d" % [variant, repeat], details)
	return _report("roads", "chase", variant, repeat, times, line, {"driven": snappedf(driven, 0.1), "car_distance_world": snappedf(traffic, 0.1), "train_distance_world": snappedf(trains, 0.1), "draw_calls_mean": snappedf(draws / times.size(), 0.1), "primitives_mean": roundi(primitives / times.size())})


## What ran in a long frame: before the update of the nodes (input, the system), in the update
## by its parts, and in drawing, which includes the driver and the wait for the screen.
func _slow_frame(previous: int, update_from: int, now: int, made: Dictionary) -> Dictionary:
	var viewport: RID = _experiment.viewport_3d.get_viewport_rid()
	var nodes: Array = Phases.added.filter(func(node): return is_instance_valid(node)).slice(0, 20).map(func(node): return "%s %s" % [node.get_class(), node.get_script().resource_path.get_file() if node.get_script() != null else ""])
	return {"ms": (now - previous) / 1000.0, "before_ms": (update_from - previous) / 1000.0, "update_ms": (_pre_draw_usec - update_from) / 1000.0, "draw_ms": (now - _pre_draw_usec) / 1000.0,
		"wall_ms": Time.get_unix_time_from_system() * 1000.0, "split": _phases(update_from), "parts_us": Parts.spent.duplicate(), "pictures_us": Phases.pictures, "made": made, "nodes": nodes,
		"sync_ms": _experiment.controller.last_sync_ms, "sound_task": _world._free_drive_audio._task, "process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, "physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"setup_ms": RenderingServer.get_frame_setup_time_cpu(), "viewport_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(viewport), "viewport_gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(viewport),
		"focused": DisplayServer.window_is_focused(), "car": [roundi(_car.position.x), roundi(_car.position.y)]}


static func _sorted(values: Array) -> Array:
	var result := values.duplicate()
	result.sort()
	return result


func _measure_frames() -> void:
	RenderingServer.viewport_set_measure_render_time(_experiment.viewport_3d.get_viewport_rid(), true)
	for mark in [["first", -4096], ["game", 99], ["view", 101], ["last", 4096]]: add_child(PhaseMark.new(mark[0], mark[1]))
	get_tree().node_added.connect(func(node: Node): Phases.added.append(node))
	_fresh_atlas()


func _run_sheets(results: Array) -> Dictionary:
	_measure_frames()
	await _scene("autumn")
	await _case("discarded", "chase", "nopiles", START_SECONDS, 5.0)
	_sheet_every = SHEET_SECONDS
	for standing in [false, true]:
		_standing = standing
		results.append(await _case("autumn", "chase", "nopiles", START_SECONDS, drive_seconds, 2 if standing else 1))
	return await _finish(results)


## Rounds 1 and 2 are the same; before round 3 the 2D pictures of the vehicles are thrown
## away, so that each look is drawn for the first time once more. Everything else stays.
func _run_hitches(results: Array) -> Dictionary:
	_measure_frames()
	for repeat in hitch_rounds:
		if repeat == 3: _fresh_atlas()
		for scene in ["autumn", "snow"]:
			await _scene(scene)
			await _case("discarded", "chase", "nopiles", START_SECONDS, 5.0, repeat)
			for variant in ["nopiles", "piles"]: results.append(await _case(scene, "chase", variant, START_SECONDS, drive_seconds, repeat))
	return await _finish(results)


func _fresh_atlas() -> void:
	var old: Node = _world.get_meta("vehicle_atlas")
	var atlas := TimedAtlas.new()
	_world.set_meta("vehicle_atlas", atlas)
	_world.add_child(atlas)
	old.queue_free()
	for car in _world._cars: car.queue_redraw()
	for train in _world._trains:
		for car in train.cars: car.queue_redraw()


## The keys of everything made on first use and kept: 2D pictures and 3D models.
func _kept_keys() -> Dictionary:
	return {"atlas": _world.get_meta("vehicle_atlas")._slots, "lod": _view.model_lod.templates, "shapes": _view.model_lod.shapes, "animals": _view.model_lod.animal_templates, "models": _view._model_meshes, "looks": _view._templates, "clouds": _view._wish_slots}


## What a frame made on first use, or nothing. `sizes` keeps the counts between the frames.
func _first_uses(sizes: Dictionary) -> Dictionary:
	var made := {}
	var kept := _kept_keys()
	for cache in kept:
		var count: int = kept[cache].size()
		if count > sizes.get(cache, 0): made[cache] = kept[cache].keys().slice(sizes.get(cache, 0)).map(func(key): return str(key))
		sizes[cache] = count
	return made


## The parts of the update in milliseconds, from one mark to the next.
func _phases(from: int) -> Dictionary:
	var split := {"sheet": Phases.sheet_us / 1000.0, "paint": Phases.paint_us / 1000.0}
	for mark in Phases.at:
		split[mark[0]] = (mark[1] - from) / 1000.0
		from = mark[1]
	split.flush = (_pre_draw_usec - from) / 1000.0
	return split


## Writes all frames of a case; for the long ones also where the car was and what was going on.
func _save_hitches(recorder: HitchRecorder, name: String, marks: Array, goals: Array, first_uses: Array, splits: Array) -> void:
	var report := recorder.result()
	report.merge({"settle_seconds": SETTLE_SECONDS, "marks": marks, "goals": goals, "first_uses": first_uses, "splits": splits})
	_save_file(name, report)


## One file for each case; the launcher pulls them (`Pull-HitchFiles`).
func _save_file(name: String, report: Dictionary) -> void:
	_recorded += 1
	report.merge({"case": name, "order": _recorded})
	var folder := HITCH_FILES if OS.get_name() == "Android" else OS.get_environment("TEMP") + "/vlacky-hitch-"
	var file := FileAccess.open("%shitch-%02d_%s.json" % [folder, _recorded, name], FileAccess.WRITE)
	if file == null: push_error("The hitch file could not be written")
	else: file.store_string(JSON.stringify(report))


## Puts a pile on the line ahead of the car, in a free place or in that of the oldest one.
func _pile_ahead() -> void:
	var slot = null
	for pile in _piles.piles:
		if pile.state == Piles.NONE:
			slot = pile
			break
		if slot == null or pile.born < slot.born: slot = pile
	if slot.state != Piles.NONE: _piles._remove(slot)
	_piles.place(_line[mini(_goal + 32, _line.size() - 1)], 22.0)


## How much longer the first frames of each burst are than the ones around it.
func _bursts(times: Array[float], at: Array[int]) -> Array:
	var bursts: Array = []
	for frame in at:
		if frame < AROUND_FRAMES or frame + BURST_FRAMES + AROUND_FRAMES > times.size(): continue
		var around := times.slice(frame - AROUND_FRAMES, frame) + times.slice(frame + BURST_FRAMES, frame + BURST_FRAMES + AROUND_FRAMES)
		around.sort()
		var longest: float = times.slice(frame, frame + BURST_FRAMES).max()
		bursts.append([snappedf(longest, 0.1), snappedf(around[around.size() / 2], 0.1), snappedf(around[-1], 0.1)])
	return bursts


func _finish(results: Array) -> Dictionary:
	var size: Vector2 = _world._scene_bounds(false).size
	var stats := {"world_size": [roundi(size.x), roundi(size.y)] if fixture in PRESET_FIXTURES else [2496, 1728], "field_cells": FIELD.get_area(), "trains": _world._trains.size(), "cars": _world._cars.size()}
	await dispose(_experiment)
	if results.any(func(result): return result.is_empty()): return {}
	return {"device": RenderingServer.get_video_adapter_name(), "os": OS.get_name(), "model": OS.get_model_name(), "renderer": renderer_description(), "profile": profile_label, "clock": clock, "measure_seconds": measure_seconds, "fixture": fixture, "fixture_stats": stats, "cases": results.size(), "frame_guard": "off", "method_revision": "drive-tracks-v1", "method": "One live world; FreeDrive steps along a fixed line, some of them in advance, then real frames; variants in A/B/B/A order", "results": results}


func _install() -> void:
	_tracks = TimedTracks.new()
	_tracks.world = _world
	_world._drive_tracks = _tracks
	_world._drive_tracks_2d.tracks = _tracks
	_world.world_state.drive_tracks = _tracks
	_drive.tracks = _tracks
	_view.drive_ribbon.queue_free()
	_view.drive_ribbon = TimedRibbon.new()
	_view.add_child(_view.drive_ribbon)
	_view._drive_crops = TimedCrops.new()
	var model: Piles = TimedPiles.new() if profile_label in PILE_PROFILES else NoPiles.new()
	model.world = _world
	_world._drive_piles = model
	_world._drive_piles_2d.piles = model
	_world.world_state.drive_piles = model
	_drive.piles = model
	if profile_label not in PILE_PROFILES: return
	_piles = model
	_piles.rng.seed = 7
	_view.drive_piles.queue_free()
	_view.drive_piles = TimedBatch.new()
	_view.add_child(_view.drive_piles)


## Loops that wander over the whole place.
static func _winding() -> PackedVector2Array:
	const radius := 60.0
	const pace := 8.0
	var line := PackedVector2Array()
	for i in 6000:
		var t := i * 0.1 / pace
		line.append(CENTER + Vector2(290.0 * sin(t), 75.0 * sin(1.37 * t + 0.4)) + radius * Vector2.from_angle(pace * t))
	return line


## The same place as a field in summer or as a meadow under snow.
func _scene(kind: String) -> void:
	_world.request_free_drive_stop()
	for x in range(FIELD.position.x, FIELD.end.x):
		for y in range(FIELD.position.y, FIELD.end.y):
			if kind == "field": _world._landscape.cells[Vector2i(x, y)] = "field"
			else: _world._landscape.cells.erase(Vector2i(x, y))
	_world._landscape.invalidate_clearance()
	_world._set_season({"field": "summer", "snow": "winter"}.get(kind, kind))
	_world.world_state.notify_edited()
	_world.set_simulation_paused(false)
	if _experiment.controller.mode == 0: _experiment.controller.set_mode(1)
	await _view.rebuild(_world.world_state)
	for i in 10: await get_tree().process_frame


func _place() -> void:
	_drive.clear_inputs()
	_drive.drive_speed = 0.0
	_car.position = _line[0]
	_car.rotation = (_line[3] - _line[0]).angle()
	_goal = 0
	_circled = 0.0


func _steer() -> void:
	_drive.gas_held = true
	_drive.gas_throttle = 1.0
	if _circling:
		# After each whole circle the other side is taken when it leads to the next place.
		_circled += absf(angle_difference(_heading, _car.rotation))
		_heading = _car.rotation
		if _circled > TAU:
			_goal += 1
			_circled = 0.0
			var place := CENTER + Vector2(290.0 * sin(_goal * 0.25), 75.0 * sin(_goal * 0.34 + 0.4))
			var right := Vector2.from_angle(_car.rotation).orthogonal() * -50.0
			_side = 1.0 if place.distance_to(_car.position + right) < place.distance_to(_car.position - right) else -1.0
		_drive.steer_input = _side
		return
	# The nearest place of the line not far ahead, never back; a goal inside the turning
	# circle would be circled for ever.
	var nearest := _goal
	for i in range(_goal, mini(_goal + 30, _line.size())):
		if _line[i].distance_squared_to(_car.position) < _line[nearest].distance_squared_to(_car.position): nearest = i
	_goal = nearest
	_drive.steer_input = clampf(angle_difference(_car.rotation, (_line[mini(_goal + 5, _line.size() - 1)] - _car.position).angle()) * 2.5, -1.0, 1.0)


## Drives `seconds`, or until the buffer is full, a second of play in a frame.
func _ahead(seconds: float) -> void:
	var left := roundi((seconds if seconds > 0.0 else 260.0) / STEP)
	while left > 0 and (seconds > 0.0 or _drive.tracks == null or _tracks.next - _tracks.first < Tracks.CAPACITY):
		for i in mini(left, 30):
			_steer()
			_drive.step(STEP)
			_tracks.step(STEP, _world._season, _world.world_state.generation)
		left -= 30
		_steer()
		await _map_frame()


## A frame, in which the hidden view follows the tracks if that is tried.
func _map_frame() -> void:
	await get_tree().process_frame
	if not _keeping or _experiment.controller.mode != 0: return
	for part in _kept_longest: Parts.spent[part] = 0
	_view._sync_drive_tracks(null)
	for part in _kept_longest: _kept_longest[part] = maxf(_kept_longest[part], Parts.spent[part] / 1000.0)


func _wipe() -> void:
	_drive.tracks = _tracks
	_world.world_state.drive_tracks = _tracks
	_tracks.clear()
	for i in 3: await get_tree().process_frame  # The view takes the old picture away.
	_view.field_crops.clear()


func _choose(variant: String) -> void:
	if _piles != null:
		_piles.clear()
		var with_piles := variant in ["piles", "firstpile"]
		_drive.piles = _piles if with_piles else null
		_world.world_state.drive_piles = _piles if with_piles else null
		_view.drive_piles.visible = with_piles
		for pile in _piles.piles: pile.wait = 0.0 if variant == "piles" else INF
		_next_pile = 0.0 if with_piles else INF
		return
	if variant not in ["on", "kept"]: _drive.tracks = null
	if variant == "off": _world.world_state.drive_tracks = null


func _case(scene: String, camera: String, variant: String, ahead: float, seconds: float, repeat := 1) -> Dictionary:
	_experiment.controller.set_mode(2, _car.get_instance_id())
	if not _world.request_free_drive_start(_car.get_instance_id()):
		push_error("Free Drive did not start")
		return {}
	_drive.assist_enabled = false
	_world.set_chase_camera(camera == "chase")
	_circling = ahead == 0.0
	_place()
	await _wipe()
	_choose(variant)
	await _ahead(ahead)
	var parts := {"step": [], "drive": [], "ribbon": [], "crops": [], "piles": [], "batch": []}
	var burst_at: Array[int] = []
	var hits: int = _piles.hits if _piles != null else 0
	var times: Array[float] = []
	var sync := 0.0
	var draws := 0.0
	var primitives := 0.0
	var driven := 0.0
	var traffic := 0.0
	var trains := 0.0
	var off_ground := 0
	var box := Rect2(_car.position, Vector2.ZERO)
	var first_count := 0
	var first_serial := 0
	var writes := 0
	var from := 0
	var recorder: HitchRecorder = null
	var marks: Array = []
	var goals: Array = []
	var first_uses: Array = []
	var splits: Array = []
	var sizes := {}
	if profile_label in HITCH_PROFILES:
		recorder = HitchRecorder.new()
		recorder.threshold = HITCH_MS
		recorder.minor_threshold = HITCH_MS
		recorder.use_probes = false
		_first_uses(sizes)
		Phases.reset()
		recorder.start(_view.model_lod.changes, _view.geometry_builds)
	if _standing:
		_drive.clear_inputs()
		_world.set_simulation_paused(true)
	var previous := Time.get_ticks_usec()
	var started := previous
	var next_sheet := started + _sheet_every * 1000000.0 if _sheet_every > 0.0 else INF
	while from == 0 or Time.get_ticks_usec() - from < seconds * 1000000.0:
		await get_tree().process_frame
		var update_from := Time.get_ticks_usec()
		if not _standing: _steer()
		if update_from >= next_sheet:
			next_sheet += _sheet_every * 1000000.0
			var page: Dictionary = _world.get_meta("vehicle_atlas")._pages[0]
			for picture in page.art.get_children(): picture.queue_redraw()
			page.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		for part in Parts.spent: Parts.spent[part] = 0
		var at := _car.position
		var cars: Array = _world._cars.map(func(car): return car.position)
		var heads: Array = _world._trains.map(func(train): return train.cars[0].global_position)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if recorder != null:
			var viewport: RID = _experiment.viewport_3d.get_viewport_rid()
			var ms := (now - previous) / 1000.0
			var wall := Time.get_unix_time_from_system() * 1000.0
			var split := _phases(update_from)
			splits.append(["first", "game", "view", "last", "flush", "sheet", "paint"].map(func(part): return snappedf(split.get(part, 0.0), 0.01)))
			var made := _first_uses(sizes)
			if not made.is_empty() or ms >= HITCH_MS or Phases.sheet_us > 0 or split.flush > 5.0 or _piles.hits != hits:
				var nodes: Array = Phases.added.filter(func(node): return is_instance_valid(node)).map(func(node): return "%s %s < %s" % [node.get_class(), node.get_script().resource_path.get_file() if node.get_script() != null else "", node.get_parent().name if node.get_parent() != null else ""])
				first_uses.append({"index": goals.size(), "t": (now - started) / 1000000.0, "ms": ms, "made": made, "kept": _world.get_meta("vehicle_atlas")._slots.size(), "split": split, "pictures_us": Phases.pictures, "draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "hit": _piles.hits != hits, "nodes": nodes})
			Phases.reset()
			if ms >= HITCH_MS:
				marks.append({"frame": times.size() if from > 0 else -1, "index": goals.size(), "goal": _goal, "car": [roundi(at.x), roundi(at.y)], "sound_task": _world._free_drive_audio._task, "sync_ms": _experiment.controller.last_sync_ms, "parts_us": Parts.spent.duplicate(), "process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, "physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, "setup_ms": RenderingServer.get_frame_setup_time_cpu()})
			goals.append(_goal)
			recorder.record((now - started) / 1000000.0, ms, (_pre_draw_usec - update_from) / 1000.0, (now - _pre_draw_usec) / 1000.0, (update_from - previous) / 1000.0, _view.model_lod.changes, _view.geometry_builds, 0, _experiment.viewport_3d.size.x, Vector3(at.x, 0.0, at.y) * 0.02, 0.0, _car.rotation, 0.0, _world._traffic.get_process_delta_time() * 1000.0, goals.size() - 1, wall, RenderingServer.viewport_get_measured_render_time_cpu(viewport), RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		if now >= _next_pile and (from > 0 or variant != "firstpile"):
			_pile_ahead()
			_next_pile = INF if variant == "firstpile" else now + PILE_SECONDS * 1000000.0
		if _piles != null and _piles.hits != hits:
			hits = _piles.hits
			if from > 0: burst_at.append(times.size())
		if from > 0:
			times.append((now - previous) / 1000.0)
			for part in parts: parts[part].append(Parts.spent[part] / 1000.0)
			sync += _experiment.controller.last_sync_ms
			draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			driven += at.distance_to(_car.position)
			box = box.expand(_car.position)
			if _drive._ground != (&"field" if scene.begins_with("field") or scene == "discarded" else &"meadow"): off_ground += 1
			for i in cars.size():
				if _world._cars[i] != _car: traffic += cars[i].distance_to(_world._cars[i].position)
			for i in heads.size(): trains += heads[i].distance_to(_world._trains[i].cars[0].global_position)
		elif now - started >= SETTLE_SECONDS * 1000000.0:
			from = now
			box = Rect2(_car.position, Vector2.ZERO)
			first_count = _tracks.next - _tracks.first
			first_serial = _tracks.next
			writes = _view.drive_ribbon.writes
		previous = now
	if recorder != null: _save_hitches(recorder, "%s_%s_%d" % [scene, variant, repeat], marks, goals, first_uses, splits)
	var line := {"mode": "%s_%s_%s_%d" % [scene, camera, variant, repeat], "samples_from": first_count, "samples_to": _tracks.next - _tracks.first, "samples_new": _tracks.next - first_serial, "ribbon_writes": _view.drive_ribbon.writes - writes, "chunks": _view.drive_ribbon.chunks.filter(func(chunk): return chunk.visible).size(), "pressed": _view.field_crops.pressed_count(), "rising": _view.field_crops.rising_count(), "off_ground": off_ground, "line_at": _goal, "box": [roundi(box.size.x), roundi(box.size.y)], "view_sync_ms": snappedf(sync / times.size(), 0.001)}
	if not burst_at.is_empty():
		line.bursts = burst_at.size()
		line.burst_longest_median_max = _bursts(times, burst_at)
		if variant == "firstpile": line.first_burst_frames = times.slice(maxi(0, burst_at[0] - 15), burst_at[0] + 30).map(func(ms): return snappedf(ms, 0.1))
	for part in parts:
		parts[part].sort()
		line[part + "_ms"] = _spread(parts[part])
	return _report(scene, camera, variant, repeat, times, line, {"driven": snappedf(driven, 0.1), "car_distance_world": snappedf(traffic, 0.1), "train_distance_world": snappedf(trains, 0.1), "draw_calls_mean": snappedf(draws / times.size(), 0.1), "primitives_mean": roundi(primitives / times.size())})


## Mean, 95th percentile and the longest of sorted values.
func _spread(values: Array) -> Array:
	var total := 0.0
	for value in values: total += value
	return [snappedf(total / values.size(), 0.0001), snappedf(values[ceili(values.size() * 0.95) - 1], 0.001), snappedf(values[-1], 0.001)]


func _report(scene: String, camera: String, variant: String, repeat: int, times: Array[float], line: Dictionary, more: Dictionary) -> Dictionary:
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for ms in sorted: total += ms
	line.over = {}
	for limit in [33.34, 40.0, 50.0, 100.0]: line.over["over_%d" % int(limit)] = sorted.filter(func(ms): return ms > limit).size()
	var result := {"mode": line.mode, "profile": profile_label, "fixture": fixture, "scene": scene, "camera": camera, "variant": variant, "repeat": repeat, "frames": sorted.size(), "measured_seconds": snappedf(total / 1000.0, 0.01), "mean_ms": snappedf(total / sorted.size(), 0.01), "p50_ms": snappedf(sorted[sorted.size() / 2], 0.01), "p95_ms": snappedf(sorted[ceili(sorted.size() * 0.95) - 1], 0.01), "p99_ms": snappedf(sorted[ceili(sorted.size() * 0.99) - 1], 0.01), "max_ms": snappedf(sorted[-1], 0.01), "viewport_3d": [_experiment.viewport_3d.size.x, _experiment.viewport_3d.size.y], "hlod_distance": _experiment.view.options.hlod_distance}
	result.merge(more)
	if scene == "discarded": return result  # The launcher counts the printed cases.
	print("BENCH_FIELD ", JSON.stringify(line))
	print("BENCH_3D ", JSON.stringify(result))
	return result


## Back from the map to 3D as the game does it, with its preparation under the notice.
##   same    a full ring driven on the map, the world unchanged: no preparation
##   edited  the same, and something was painted meanwhile
##   late    driven in 3D, then 250 s on the map: all lying crops stand up at once
func _return(kind: String, variant: String, repeat: int) -> Dictionary:
	var controller = _experiment.controller
	var id := _car.get_instance_id()
	controller.set_mode(2 if kind == "late" else 0, id)
	_circling = kind != "late"
	await _wipe()
	var lying := 0
	if kind == "late": _world.request_free_drive_start(id)
	else: _drive.start(_car)
	_place()
	_choose(variant)
	_keeping = variant == "kept"
	_kept_longest = {"ribbon": 0.0, "crops": 0.0}
	if variant in ["on", "kept"]:
		await _ahead(215.0 if kind == "late" else 0.0)
		for i in 60: await _map_frame()
		lying = _view.field_crops.pressed_count()
	if kind == "late":
		_world.request_free_drive_stop()
		controller.set_mode(0)
	else: _drive.stop()
	for i in 20: await get_tree().process_frame
	var count := _tracks.next - _tracks.first
	if kind == "late":
		for i in 100:
			_tracks.step(2.5, _world._season, _world.world_state.generation)
			await _map_frame()
	if kind == "edited":
		var cell := Vector2i(FIELD.end.x + 2, FIELD.position.y)
		if _world._landscape.cells.has(cell): _world._landscape.cells.erase(cell)
		else: _world._landscape.cells[cell] = "field"
		_world._landscape.invalidate_clearance()
		_world.world_state.notify_edited()
	for i in 20: await _map_frame()
	_keeping = false
	var times: Array[float] = []
	var covered: Array[float] = []
	var shown: Array[float] = []
	var longest := {"ribbon": [0.0, 0.0, false], "crops": [0.0, 0.0, false]}  # Its time, that of its frame, notice.
	var taken := -1
	var after := 0
	controller.synchronous_preparation = false
	for part in Parts.spent: Parts.spent[part] = 0
	var previous := Time.get_ticks_usec()
	controller.set_mode(2, id)
	while after < 120:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var ms := (now - previous) / 1000.0
		previous = now
		var notice: bool = controller.preparing or controller._notice.visible
		times.append(ms)
		if notice: covered.append(ms)
		else: shown.append(ms)
		if not controller.preparing: after += 1
		for part in longest:
			var spent: float = Parts.spent[part] / 1000.0
			if spent > longest[part][0]: longest[part] = [snappedf(spent, 0.01), snappedf(ms, 0.1), notice]
			Parts.spent[part] = 0
		if taken < 0 and variant in ["on", "kept"] and controller.mode == 2 and _view._drive_crops.done(): taken = times.size()
	controller.synchronous_preparation = true
	var line := {"mode": "return_%s_%s_%d" % [kind, variant, repeat], "samples_to": count, "lying_before": lying, "pressed": _view.field_crops.pressed_count(), "first_ms": snappedf(times[0], 0.1), "covered_frames": covered.size(), "covered_max_ms": snappedf(covered.max(), 0.1) if not covered.is_empty() else 0.0, "shown_max_ms": snappedf(shown.max(), 0.1), "shown_first_ten_ms": shown.slice(0, 10).map(func(ms): return snappedf(ms, 0.1)), "later_max_ms": snappedf(shown.slice(1).max(), 0.1), "crops_done_frame": taken, "map_max_ms": [snappedf(_kept_longest.ribbon, 0.01), snappedf(_kept_longest.crops, 0.01)], "ribbon": longest.ribbon, "crops": longest.crops}
	return _report("return_" + kind, "chase", variant, repeat, times, line, {"draw_calls_mean": 0, "primitives_mean": 0})
