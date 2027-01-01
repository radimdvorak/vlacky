extends SceneTree
## Společný základ sad přehrávání: vlastní proces, stejné pomocníky a stejný tvar kontrol.
## Sady dědí z tohoto souboru a přepisují jen `_run`.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const CheckManifest := preload("res://tests/check_manifest.gd")
const Action := Main.Toolbar.Action
var _world: Main
var _checks := 0
var _failures := 0
var _manifest := CheckManifest.new()
var _saved_buses: Dictionary = {}
var _suite_label := "Play"
## Název scénáře, který právě běží; každé selhání kontroly ho uvede v hlášení.
var _current_scenario := "_run"

func _initialize() -> void:
	_run.call_deferred()


## Sada přepíše: nastaví `_suite_label`, spustí své scénáře přes `_run_scenarios` a ukončí se `_finish`.
func _run() -> void:
	pass


func _run_scenarios(scenarios: Array) -> void:
	for scenario in scenarios:
		_current_scenario = String(scenario.get_method())
		await scenario.call()


func _tap_world(point: Vector2, touch := false) -> void:
	for pressed in [true, false]:
		if touch:
			var event := InputEventScreenTouch.new()
			event.index = 0
			event.position = _screen(point)
			event.pressed = pressed
			root.push_input(event, true)
		else:
			_mouse(pressed, _screen(point))


func _advance_to_stop(train) -> void:
	for i in 1800:
		train._process(1.0 / 60.0)
		if train.stopped: break


func _advance_cars(seconds: float) -> bool:
	var safe := true
	for i in roundi(seconds * 60):
		_world._traffic.step(1.0 / 60)
		for car in _world._cars: safe = safe and _world._traffic.clear_pose(car, car.position, car.rotation)
	return safe


func _spawn_road_car(kind: String, offset: float, direction: int, scale := 1.0, road := 0) -> Node2D:
	var car := Main.RoadCar.new()
	car.kind = kind
	car.world = _world
	car.road = road
	car.offset = offset
	car.direction = direction
	car.speed_scale = scale
	car.color = Color("2e86ab")
	_world.add_child(car)
	_world._cars.append(car)
	_world._traffic.adopt_network()
	car.stopped = false
	return car


## Runs the traffic for `seconds`; returns the smallest gap between two bodies seen.


## Runs the helpers' clock and the walking animations until the visit is over.
func _run_helpers(seconds := 40.0) -> void:
	for i in roundi(seconds / 0.5):
		_world._helpers._process(0.5)
		Support.advance_animations(self, 0.5)
		if _world._helpers._visits.is_empty(): break


func _junction_car(road: int, offset: float, direction: int, kind := "car", choice := 1) -> Node2D:
	var car := Main.RoadCar.new()
	car.kind = kind
	car.world = _world
	car.road = road
	car.offset = offset
	car.direction = direction
	car.choice = choice
	car.color = Color.RED
	_world.add_child(car)
	_world._cars.append(car)
	return car


## Drives until every car has started its junction turn or `seconds` pass; returns
## the cars in the order they started turning, whether motion stayed safe,
## continuous and smoothly braked, and how long after any car began giving way
## one of them took the junction and started its turn. `frame` above 1/60 s drives through the slow-frame step.


func _motion_world(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _screen(point)
	root.push_input(event, true)


func _touch_world(index: int, pressed: bool, point: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = _screen(point)
	root.push_input(event, true)


## Scrolls the open world menu until the button is inside its viewport
## (the lower sections sit below the fold on short windows; a finger
## would scroll them into reach before tapping).
func _reveal_world_button(action: int) -> void:
	var toolbar = _world._toolbar
	if not toolbar.group_menu_open(Action.WORLD): return
	var panel: PanelContainer = toolbar._group_panels[Action.WORLD]
	var target: Button = toolbar._buttons[action]
	for attempt in 3:
		if panel.get_global_rect().encloses(target.get_global_rect()): break
		var delta := target.get_global_rect().get_center().y - panel.get_global_rect().get_center().y
		if absf(delta) < 1.0: break
		toolbar.scroll_menu_by(delta)
		await process_frame


func _control_tap(action: int, touch := false) -> void:
	var point: Vector2 = _world._toolbar._buttons[action].get_global_rect().get_center()
	for pressed in [true, false]:
		if touch:
			var event := InputEventScreenTouch.new()
			event.index = 0
			event.position = point
			event.pressed = pressed
			root.push_input(event, true)
		else:
			_mouse(pressed, point)


func _fresh() -> void:
	_world = await Support.fresh_world(self, _world, true, true)
	# Headless runs report a minimised window; music rules are checked against a visible one.
	_world._soundscape.set_window_probe(func(): return false)
	_manifest.record_suite_fixture(_world)


## Levels of the audio buses the game and the tests touch; the run puts them back at its end.


## Levels of the audio buses the game and the tests touch; the run puts them back at its end.
func _bus_levels() -> Dictionary:
	var levels := {}
	for bus in [&"Music", &"SFX", &"Ambient"]:
		var index := AudioServer.get_bus_index(bus)
		if index >= 0: levels[bus] = AudioServer.get_bus_volume_db(index)
	return levels


func _finish() -> void:
	await Support.dispose_world(self, _world)
	for bus in _saved_buses: AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), _saved_buses[bus])
	_manifest.finish()
	print("%s: %d checks, %d failures" % [_suite_label, _checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, label: String) -> void:
	_manifest.record(ok, label)
	_checks += 1
	if not ok:
		_failures += 1
		push_error("[%s] %s" % [_current_scenario, label])


## History captures carry the live day-clock position (history-only
## sky keys) for exact paused-undo restoration; that clock advances
## while nothing else changes, so scene-equality oracles compare
## captures with the two clock keys erased.
static func without_sky_clock(state: Dictionary) -> Dictionary:
	var copy := state.duplicate()
	copy.erase("sky_day_progress")
	copy.erase("sky_manual_elapsed")
	copy.erase("sky_cycle_floor")
	copy.erase("sky_day_date_offset")
	return copy


func _tool(action: int) -> void:
	_world._toolbar.activate(action)


func _stroke(points: Array) -> void:
	_mouse(true, _screen(points[0]))
	for point in points.slice(1):
		var event := InputEventMouseMotion.new()
		event.position = _screen(point)
		root.push_input(event, true)
	_mouse(false, _screen(points[-1]))


func _screen(point: Vector2) -> Vector2:
	return _world.get_canvas_transform() * point


func _mouse(pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = point
	root.push_input(event, true)
