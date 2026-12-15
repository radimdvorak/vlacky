extends SceneTree
## Souvislá guma: skutečná stopa ukazatele, více řezů, ochrana a atomická historie.

const Main := preload("res://scripts/main.gd")
const TestSupport := preload("res://tests/test_support.gd")
const CheckManifest := preload("res://tests/check_manifest.gd")
const Action := Main.Toolbar.Action

var _world: Main
var _checks := 0
var _failures := 0
var _manifest := CheckManifest.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _fresh_world()
	await _line(Vector2(200, 350), Vector2(1100, 350))
	var source = _world._tracks[0]
	var curve = source.curve
	await _click_tool(Action.ERASE)
	_mouse(true, _screen(Vector2(350, 350)))
	_motion(_screen(Vector2(950, 350)))
	_check(_world._history.size() == 1 and source.visible and source.curve == curve, "Long preview never changes rails or history")
	_check(_world._erase_span.strokes.size() == 1 and _world._erase_span.strokes[0][0].distance_to(Vector2(306, 350)) < 0.1 and _world._erase_span.strokes[0][-1].distance_to(Vector2(994, 350)) < 0.1, "Sparse mouse events create complete continuous trail")
	_motion(_screen(Vector2(650, 350)))
	_check(_world._erase_span.cuts.size() == 1 and _world._erase_span.strokes[0][-1].distance_to(Vector2(694, 350)) < 0.1, "Retracing shortens preview to current pointer")
	await _screenshot("retracted")
	_motion(_screen(Vector2(950, 350)))
	_check(_world._erase_span.strokes[0][-1].distance_to(Vector2(994, 350)) < 0.1, "Forward motion extends shortened preview again")
	_motion(_screen(Vector2(950, 500)))
	_check(_world._erase_overlay.visible, "Leaving rails keeps accumulated preview visible")
	_mouse(false, _screen(Vector2(950, 500)))
	if not _check(_world._tracks.size() == 2 and _world._history.size() == 2, "Long stroke commits as one erase action"):
		await _finish()
		return
	_check(_world._tracks[0].points[-1].distance_to(Vector2(306, 350)) < 0.1 and _world._tracks[1].points[0].distance_to(Vector2(994, 350)) < 0.1, "Fast drag leaves no untouched islands")
	await _click_tool(Action.TRACK)
	_stroke([Vector2(306, 350), Vector2(500, 230), Vector2(800, 230), Vector2(994, 350)])
	_check(_world._tracks.size() == 1 and _world._history[-1].kind == "join", "Long erased gap accepts a replacement arc")
	await _place_train(Vector2(220, 350))
	if _check(not _world._trains.is_empty(), "Place train on repaired railway"):
		var train = _world._trains[0]
		train.honk()
		var crossed := false
		for i in 1500:
			train._process(1.0 / 60.0)
			crossed = crossed or train.cars[0].global_position.x > 1000.0
		_check(crossed, "Train traverses replacement arc and reaches original far side")
	await _undo()
	_check(_world._tracks.size() == 2, "Undo repair restores entire long gap")
	await _undo()
	_check(_world._tracks.size() == 1 and _world._tracks[0] == source and source.curve == curve, "One undo restores exact pre-erase curve")

	# Dvě oddělená dotknutí téže cesty v jednom tahu nemažou nesledovanou okliku.
	await _fresh_world()
	await _line(Vector2(200, 350), Vector2(1100, 350))
	source = _world._tracks[0]
	curve = source.curve
	await _click_tool(Action.ERASE)
	_stroke([Vector2(350, 350), Vector2(350, 150), Vector2(950, 150), Vector2(950, 350), Vector2(1000, 350), Vector2(950, 350)])
	_check(_world._tracks.size() == 3 and _world._history.size() == 2, "Retracing latest disjoint cut preserves earlier selection")
	_check(_world._tracks[1].points[0].distance_to(Vector2(394, 350)) < 0.1 and _world._tracks[1].points[-1].distance_to(Vector2(906, 350)) < 0.1, "Unswept middle section survives")
	await _undo()
	_check(_world._tracks.size() == 1 and source.curve == curve, "One undo restores all disjoint cuts")
	await _click_tool(Action.ERASE)
	_stroke([Vector2(350, 350), Vector2(350, 150), Vector2(450, 150), Vector2(450, 350)])
	_check(_world._tracks.size() == 2 and _world._tracks[1].points[0].distance_to(Vector2(494, 350)) < 0.1, "Tiny island between nearby cuts is included in preview and removed")
	await _undo()
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_check(_world._tracks.is_empty() and _world._history.size() == 2, "Whole empty path can be erased in one sweep")
	await _undo()
	_check(_world._tracks.size() == 1 and source.curve == curve, "Full-path erase retains exact undo source")
	await _click_tool(Action.ERASE)
	_stroke([Vector2(650, 150), Vector2(650, 350)])
	_check(_world._history.size() == 1 and source.visible, "Starting away from rails cannot acquire a path midway")

	# Cizí kolej na křížení zůstává i při dlouhém svislém pokračování.
	await _line(Vector2(650, 150), Vector2(650, 550), Action.TRACK)
	var crossing = _world._tracks[1]
	var crossing_curve = crossing.curve
	await _click_tool(Action.ERASE)
	_stroke([Vector2(400, 350), Vector2(650, 350), Vector2(650, 540)])
	_check(_world._tracks.size() == 3 and crossing.visible and crossing.curve == crossing_curve, "Continuous stroke stays locked to initial route at crossing")
	await _undo()
	_check(_world._tracks[0] == source and crossing.curve == crossing_curve, "Crossing undo preserves both original identities")

	await _fresh_world()
	_loop()
	source = _world._tracks[0]
	curve = source.curve
	await _click_tool(Action.ERASE)
	_stroke([curve.sample_baked(0), curve.sample_baked(source.length() * 0.5)])
	var surviving := 0.0
	for track in _world._tracks:
		surviving += track.length()
	_check(_world._tracks.size() == 2 and surviving > source.length() * 0.65, "Chord through loop interior erases touched ends without erasing half-loop by offset")
	await _undo()
	_check(source.closed and source.curve == curve, "Undo disjoint loop cuts restores original seam")
	await _click_tool(Action.ERASE)
	_sweep_curve(curve, source.length() - 100, source.length() + 100, true)
	_check(_world._tracks.size() == 1 and not _world._tracks[0].closed, "Continuous seam crossing opens one surviving arc")
	_check(absf(_world._tracks[0].length() - (source.length() - 288.0)) < 2.0, "Seam brush removes exact accumulated arc instead of its complement")
	await _undo()
	await _click_tool(Action.ERASE)
	_mouse(true, _screen(curve.sample_baked(source.length() - 100)))
	_move_on_curve(curve, source.length() - 100, source.length() + 100)
	_move_on_curve(curve, source.length() + 100, source.length() - 20)
	_check(_world._erase_span.pieces.size() == 1 and absf(_world._erase_span.pieces[0].length - (source.length() - 168.0)) < 2.0, "Retracing across loop seam shrinks correct arc without flipping to complement")
	_mouse(false, _screen(curve.sample_baked(source.length() - 20)))
	_check(_world._tracks.size() == 1 and absf(_world._tracks[0].length() - (source.length() - 168.0)) < 2.0, "Release commits only shortened seam selection")
	await _undo()
	_check(source.visible and source.closed and source.curve == curve, "One undo restores original loop after seam retracing")
	await _click_tool(Action.ERASE)
	_sweep_curve(curve, 0, source.length(), true)
	_check(_world._tracks.is_empty(), "Following entire loop erases it completely")
	await _undo()
	_check(source.visible and source.closed and source.curve == curve, "Undo full-loop sweep restores exact closed geometry")
	await _click_tool(Action.ERASE)
	_mouse(true, _screen(curve.sample_baked(0)))
	_move_on_curve(curve, 0, source.length())
	_move_on_curve(curve, source.length(), source.length() - 220)
	_check(_world._erase_span.pieces.size() == 1 and absf(_world._erase_span.pieces[0].length - 132.0) < 2.0, "Retracing full-loop preview reopens surviving arc")
	_mouse(false, _screen(curve.sample_baked(source.length() - 220)))
	_check(_world._tracks.size() == 1 and absf(_world._tracks[0].length() - 132.0) < 2.0, "Full-loop retrace preserves restored rails after release")
	await _undo()
	_check(source.closed and source.curve == curve, "Undo after retracting full loop remains exact")

	# Náklad a stanice při průchodu gumy přes soupravu. Poslední místo je chráněné,
	# ale dříve přijaté červené části se při uvolnění potvrzují.
	await _fresh_world()
	await _line(Vector2(200, 430), Vector2(1150, 430))
	source = _world._tracks[0]
	curve = source.curve
	await _place_train(Vector2(650, 430))
	var train = _world._trains[0]
	await TestSupport.select_station(self, _world)
	_stroke([Vector2(300, 320)])
	var station = _world._station
	var crate = _world._cargo[0]
	TestSupport.settle_animations(self)
	_stroke([crate.global_position, train.cars[1].global_position])
	TestSupport.settle_animations(self)
	var positions := _car_positions(train)
	train.honk()
	await _click_tool(Action.ERASE)
	_mouse(true, _screen(Vector2(300, 430)))
	_motion(_screen(Vector2(1050, 430)))
	_motion(_screen(Vector2(650, 430)))
	_check(_world._erase_blocked and _world._erase_span.strokes.size() == 1, "Retracing into protected train removes trailing selection and keeps earlier red section")
	_check(train.editing and _positions_match(train, positions), "Preview holds whole formation during long sweep")
	await _screenshot("protected-preview")
	_mouse(false, _screen(Vector2(650, 430)))
	_check(_world._history.size() == 2 and not source.visible, "Releasing over protected train still commits accepted portions once")
	_check(train.stopped and not train.editing and _positions_match(train, positions), "Protected train stays intact and parks on surviving component")
	_check(crate.get_parent() == train.cars[1] and train.cars[1].load_item == crate, "Long sweep preserves loaded wagon")
	_check(station.attached_track == null and _world._cargo.size() == 5, "Erased berth unbinds station without removing cargo")
	await _screenshot("protected-result")
	await _undo()
	_check(train.track == source and source.curve == curve and _positions_match(train, positions), "One undo restores source and protected formation")
	_check(station.attached_track == source and crate.get_parent() == train.cars[1], "Undo restores station berth and keeps payload")
	train.honk()
	await _click_tool(Action.ERASE)
	_stroke([Vector2(650, 430), Vector2(1050, 430), Vector2(650, 430)])
	_check(source.visible and _world._history.size() == 1 and not train.editing and not train.stopped, "Returning to protected starting point clears accepted cuts and restores running state")

	# Dvě soupravy na spojené cestě jsou chráněné současně.
	await _fresh_world()
	await _line(Vector2(200, 300), Vector2(500, 300))
	await _line(Vector2(900, 300), Vector2(1200, 300))
	await _place_train(Vector2(400, 300))
	await _place_train(Vector2(1100, 300))
	await _line(Vector2(500, 300), Vector2(900, 300), Action.TRACK)
	var first = _world._trains[0]
	var second = _world._trains[1]
	var first_positions := _car_positions(first)
	var second_positions := _car_positions(second)
	await _click_tool(Action.ERASE)
	_stroke([Vector2(250, 300), Vector2(1150, 300)])
	_check(_world._tracks.size() == 2 and first.track != second.track, "Sweep protects both trains while removing unoccupied connection")
	_check(_positions_match(first, first_positions) and _positions_match(second, second_positions), "Both formations retain their world positions")
	await _undo()
	_check(first.track == second.track and _world._tracks.size() == 1, "One undo reunites two protected trains on original route")

	await _fresh_world()
	_loop()
	source = _world._tracks[0]
	curve = source.curve
	await _place_train(curve.sample_baked(40))
	train = _world._trains[0]
	positions = _car_positions(train)
	await _click_tool(Action.ERASE)
	_sweep_curve(curve, source.length() - 350, source.length() + 350, true)
	_check(_world._tracks.size() == 2 and not train.track.closed, "Sweep leaves protected wrapped formation across original loop seam")
	_check(_positions_match(train, positions), "Opening loop around wrapped train does not teleport cars")
	await _undo()
	_check(source.closed and train.track == source and _positions_match(train, positions), "Undo restores closed route and wrapped formation")

	# Každá cesta zrušení musí zahodit celou dosavadní stopu a uvolnit vlak.
	await _fresh_world()
	await _line(Vector2(200, 350), Vector2(1100, 350))
	source = _world._tracks[0]
	curve = source.curve
	await _place_train(Vector2(450, 350))
	train = _world._trains[0]
	train.honk()
	await _click_tool(Action.ERASE)
	for mode in ["touch", "canceled", "pan", "wheel", "focus", "undo", "toolbar"]:
		if mode in ["touch", "canceled"]:
			_touch(0, true, _screen(Vector2(800, 350)))
			_drag(0, _screen(Vector2(1000, 350)))
			if mode == "touch":
				_touch(1, true, Vector2(1100, 100))
				_touch(1, false, Vector2(1100, 100))
			_touch(0, false, _screen(Vector2(1000, 350)), mode == "canceled")
		else:
			_mouse(true, _screen(Vector2(800, 350)))
			_motion(_screen(Vector2(1000, 350)))
			match mode:
				"pan":
					_mouse(true, Vector2(900, 400), MOUSE_BUTTON_RIGHT)
					_mouse(false, Vector2(900, 400), MOUSE_BUTTON_RIGHT)
				"wheel":
					var event := InputEventMouseButton.new()
					event.button_index = MOUSE_BUTTON_WHEEL_UP
					event.pressed = true
					event.position = _screen(Vector2(1000, 350))
					root.push_input(event, true)
				"focus":
					_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
				"undo":
					_world._undo_last_track()
				"toolbar":
					_motion(TestSupport.button_center(_world, Action.RAIL_TOOLS))
			_mouse(false, _screen(Vector2(1000, 350)))
		_check(_world._tracks.size() == 1 and source.curve == curve and source.visible and _world._history.size() == 1, "Cancel %s discards entire stroke without history" % mode)
		_check(not train.editing and not train.stopped and _world._erase_span.is_empty() and not _world._erase_overlay.visible, "Cancel %s clears preview and restores running state" % mode)

	for zoom in [Main.MIN_ZOOM, Main.MAX_ZOOM]:
		await _fresh_world()
		_world._zoom_at(Vector2(640, 360), zoom)
		_world._pan_world(Vector2(90, -40))
		await _line(Vector2(300, 430), Vector2(850, 430))
		source = _world._tracks[0]
		curve = source.curve
		await _click_tool(Action.ERASE)
		_touch(0, true, _screen(Vector2(450, 430)))
		_drag(0, _screen(Vector2(700, 430)))
		_check(_world._erase_span.strokes.size() == 1 and _world._history.size() == 1, "Touch trail accumulates under combined pan and zoom %s" % zoom)
		_drag(0, _screen(Vector2(560, 430)))
		_check(_world._erase_span.strokes[0][-1].distance_to(Vector2(604, 430)) < 0.1, "Touch retracing shrinks selection at zoom %s" % zoom)
		await _screenshot("retracted-" + str(roundi(zoom * 100)))
		_drag(0, _screen(Vector2(450, 430)))
		_check(_world._erase_span.strokes[0][0].distance_to(Vector2(406, 430)) < 0.1 and _world._erase_span.strokes[0][-1].distance_to(Vector2(494, 430)) < 0.1, "Returning to origin restores initial brush at zoom %s" % zoom)
		_drag(0, _screen(Vector2(400, 430)))
		_check(_world._erase_span.strokes[0][0].distance_to(Vector2(356, 430)) < 0.1 and _world._erase_span.strokes[0][-1].distance_to(Vector2(494, 430)) < 0.1, "Passing origin grows selection in opposite direction at zoom %s" % zoom)
		_drag(0, _screen(Vector2(480, 430)))
		_check(_world._erase_span.strokes[0][0].distance_to(Vector2(406, 430)) < 0.1 and _world._erase_span.strokes[0][-1].distance_to(Vector2(524, 430)) < 0.1, "Changing direction again removes earlier opposite tail at zoom %s" % zoom)
		_drag(0, _screen(Vector2(700, 430)))
		await _screenshot(str(roundi(zoom * 100)))
		_touch(0, false, _screen(Vector2(700, 430)))
		_check(_world._tracks.size() == 2 and _world._tracks[0].points[-1].distance_to(Vector2(406, 430)) < 0.1 and _world._tracks[1].points[0].distance_to(Vector2(744, 430)) < 0.1, "Touch sweep retains exact world-sized brush at zoom %s" % zoom)
		await _undo()
		_check(_world._tracks.size() == 1 and source.curve == curve, "Touch sweep undo at zoom %s restores original curve" % zoom)
	await _finish()


func _fresh_world() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_manifest.fixture("suite-start", CheckManifest.fixture_signature(_world))


func _finish() -> void:
	for player in _world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	await create_timer(0.1).timeout
	_world.queue_free()
	await process_frame
	_manifest.finish()
	print("Continuous erasing: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _screenshot(suffix: String) -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot-prefix="):
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(argument.trim_prefix("--screenshot-prefix=") + "-" + suffix + ".png") == OK, "Save continuous erase screenshot " + suffix)


func _check(condition: bool, label: String) -> bool:
	_manifest.record(condition, label)
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)
	return condition


func _screen(point: Vector2) -> Vector2:
	return _world.get_canvas_transform() * point


func _click_tool(action: int) -> void:
	await TestSupport.select_tool(self, _world, action)


func _undo() -> void:
	await _click_tool(Action.UNDO)


func _line(from: Vector2, to: Vector2, tool := -1) -> void:
	if tool != -1:
		await _click_tool(tool)
	_stroke([from, to])


func _stroke(points: Array) -> void:
	_mouse(true, _screen(points[0]))
	for point in points.slice(1):
		_motion(_screen(point))
	_mouse(false, _screen(points[-1]))


func _loop() -> void:
	var points: Array = []
	for i in 33:
		points.append(Vector2(650, 350) + Vector2.from_angle(i * TAU / 32.0) * 220.0)
	_stroke(points)


func _sweep_curve(curve: Curve2D, from: float, to: float, closed: bool) -> void:
	var points: Array = []
	var steps := ceili((to - from) / 16.0)
	for i in steps + 1:
		var offset := lerpf(from, to, float(i) / steps)
		points.append(curve.sample_baked(fposmod(offset, curve.get_baked_length()) if closed else offset))
	_stroke(points)


func _move_on_curve(curve: Curve2D, from: float, to: float) -> void:
	var steps := ceili(absf(to - from) / 16.0)
	for i in range(1, steps + 1):
		var offset := lerpf(from, to, float(i) / steps)
		_motion(_screen(curve.sample_baked(fposmod(offset, curve.get_baked_length()))))


func _place_train(point: Vector2) -> void:
	await _click_tool(Action.TRAIN)
	_stroke([point])
	if not _world._trains.is_empty():
		_world._trains[-1].set_process(false)


func _car_positions(train: Node2D) -> PackedVector2Array:
	var positions := PackedVector2Array()
	for car in train.cars:
		positions.append(car.global_position)
	return positions


func _positions_match(train: Node2D, positions: PackedVector2Array) -> bool:
	for i in train.cars.size():
		if train.cars[i].global_position.distance_to(positions[i]) > 1.0:
			return false
	return true


func _mouse(pressed: bool, point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = point
	root.push_input(event, true)


func _motion(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	root.push_input(event, true)


func _touch(index: int, pressed: bool, point: Vector2, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = point
	event.canceled = canceled
	root.push_input(event, true)


func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	root.push_input(event, true)
