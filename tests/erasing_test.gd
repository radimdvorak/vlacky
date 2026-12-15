extends SceneTree
## Guma přes skutečný viewport: řezy, ochrana souprav, historie a dotyky.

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
	_line(Vector2(200, 350), Vector2(1100, 350))
	var source = _world._tracks[0]
	var curve = source.curve
	await _click_tool(Action.ERASE)
	_check(_world._tool == Action.ERASE, "Toolbar selects eraser")
	_mouse(true, _screen(Vector2(650, 350)))
	_check(_world._erase_overlay.visible and not _world._erase_blocked, "Press shows removable short span")
	_check(source.curve == curve and _world._history.size() == 1, "Preview never changes geometry or history")
	_check(_world._erase_span.strokes[0][0].distance_to(Vector2(606, 350)) < 0.1 and _world._erase_span.strokes[0][-1].distance_to(Vector2(694, 350)) < 0.1, "Preview shows precise cut boundaries")
	_mouse(false, _screen(Vector2(650, 350)))
	if not _check(_world._tracks.size() == 2, "Middle cut splits open route into two pieces"):
		await _finish()
		return
	_check(not source.visible and _world._history.size() == 2, "Erase keeps exact hidden undo source")
	_check(_world._tracks[0].points[-1].distance_to(Vector2(606, 350)) < 0.1 and _world._tracks[1].points[0].distance_to(Vector2(694, 350)) < 0.1, "Surviving rails stop at visible gap")
	_check(_world._tool == Action.ERASE and not _world._erase_overlay.visible, "Eraser stays selected and clears completed preview")
	await _place_train(Vector2(500, 350))
	var train = _world._trains[0]
	train.honk()
	var contained := true
	var waited := false
	for i in 900:
		train._process(1.0 / 60.0)
		contained = contained and train.cars[0].global_position.x <= 606.01
		waited = waited or train.stopped
	_check(contained and waited, "Train parks at cut end and cannot jump gap")
	var positions := _car_positions(train)
	await _undo()
	_check(_world._tracks.size() == 1 and _world._tracks[0] == source and source.curve == curve, "Undo restores exact original route and identity")
	_check(train.track == source and train.stopped and _positions_match(train, positions), "Late-added train survives undo without teleport")
	await _undo()
	_check(_world._tracks.is_empty() and _world._trains.is_empty(), "Earlier draw undo still works after erase undo")

	await _fresh_world()
	_line(Vector2(200, 350), Vector2(1100, 350))
	source = _world._tracks[0]
	curve = source.curve
	await _erase(Vector2(650, 350))
	await _click_tool(Action.TRACK)
	_stroke([Vector2(606, 350), Vector2(640, 290), Vector2(670, 290), Vector2(694, 350)])
	_check(_world._tracks.size() == 1, "Cut ends immediately accept drawn replacement bridge")
	await _undo()
	_check(_world._tracks.size() == 2, "Undo repair restores erased gap")
	await _undo()
	_check(_world._tracks.size() == 1 and source.curve == curve, "Undo erase after repair restores exact original geometry")
	await _erase(Vector2(204, 350))
	_check(_world._tracks.size() == 1 and _world._tracks[0].points[0].distance_to(Vector2(248, 350)) < 0.1, "Beginning cut shortens route")
	await _undo()
	await _erase(Vector2(1096, 350))
	_check(_world._tracks.size() == 1 and _world._tracks[0].points[-1].distance_to(Vector2(1052, 350)) < 0.1, "Ending cut shortens route")
	await _undo()
	_check(source.curve == curve, "Endpoint erases each restore original resource")

	await _fresh_world()
	_line(Vector2(200, 350), Vector2(360, 350))
	source = _world._tracks[0]
	await _erase(Vector2(240, 350))
	_check(_world._tracks.size() == 1 and _world._tracks[0].length() < 88.0, "Short surviving fragment remains editable")
	await _erase(Vector2(322, 350))
	_check(_world._tracks.is_empty(), "Whole short fragment can be erased")
	await _undo()
	await _undo()
	_check(_world._tracks.size() == 1 and _world._tracks[0] == source and is_equal_approx(source.length(), 160.0), "Repeated undo restores entirely erased construction")

	await _fresh_world()
	_line(Vector2(200, 430), Vector2(1150, 430))
	source = _world._tracks[0]
	curve = source.curve
	await _place_train(Vector2(650, 430))
	train = _world._trains[0]
	train.honk()
	await _click_tool(Action.ERASE)
	var head: float = train._head
	_mouse(true, _screen(train.cars[0].global_position))
	_check(_world._erase_blocked and train.editing, "Locomotive protects rail and preview holds train")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--protected-screenshot="):
			TestSupport.settle_animations(self)
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(argument.trim_prefix("--protected-screenshot=")) == OK, "Save protected erase preview")
	train._process(2.0)
	_check(is_equal_approx(train._head, head), "Preview cannot let moving train enter selected cut")
	_mouse(false, _screen(train.cars[0].global_position))
	_check(source.curve == curve and _world._history.size() == 1, "Protected cut changes neither rails nor history")
	_check(not train.stopped and not train.editing, "Rejected cut restores previous running state")
	await _erase(train.cars[-1].global_position)
	_check(_world._history.size() == 1, "Last wagon also protects rail")
	await _erase((train.cars[1].global_position + train.cars[2].global_position) * 0.5)
	_check(_world._history.size() == 1, "Coupling gap within formation is protected")
	train.rebind_track(source, 200.0, true)
	await _erase(train.cars[-1].global_position)
	_check(_world._history.size() == 1, "Reversed formation protects correct side of head")

	await _fresh_world()
	_line(Vector2(200, 430), Vector2(1150, 430))
	source = _world._tracks[0]
	await _place_train(Vector2(650, 430))
	train = _world._trains[0]
	await TestSupport.select_station(self, _world)
	_mouse(true, _screen(Vector2(275, 320)))
	_mouse(false, _screen(Vector2(275, 320)))
	var station = _world._station
	var crate = _world._cargo[0]
	_line(crate.global_position, train.cars[1].global_position)
	_check(crate.get_parent() == train.cars[1], "Load crate before erasing attached railway")
	positions = _car_positions(train)
	var station_pos: Vector2 = station.global_position
	await _erase(Vector2(900, 430))
	_check(_positions_match(train, positions) and train.stopped, "Valid cut preserves all car positions and parks train")
	_check(crate.get_parent() == train.cars[1] and _world._cargo.size() == 5, "Cut preserves payload and all supplies")
	_check(station.attached_track == train.track and station.global_position.is_equal_approx(station_pos), "Station follows surviving component without moving")
	await _undo()
	await _erase(Vector2(275, 430))
	_check(station.attached_track == null and station.global_position.is_equal_approx(station_pos), "Removing station berth leaves building unbound and intact")
	_check(crate.get_parent() == train.cars[1] and _positions_match(train, positions), "Cut before formation does not move loaded train")
	await _undo()
	_check(station.attached_track == source and absf(station.dock_offset - 75.0) < 0.1, "Undo restores removed station berth and offset")
	await _erase(Vector2(275, 430))
	await TestSupport.select_station(self, _world)
	_mouse(true, _screen(Vector2(900, 320)))
	_mouse(false, _screen(Vector2(900, 320)))
	await _undo()
	_check(station.global_position.distance_to(Vector2(900, 430)) < 1.0 and absf(station.dock_offset - 700.0) < 1.0, "Undo maps subsequently moved station without restoring old position")

	await _fresh_world()
	_line(Vector2(200, 300), Vector2(500, 300))
	_line(Vector2(900, 300), Vector2(1200, 300))
	await _place_train(Vector2(400, 300))
	await _place_train(Vector2(1100, 300))
	_line(Vector2(500, 300), Vector2(900, 300))
	var first = _world._trains[0]
	var second = _world._trains[1]
	var first_positions := _car_positions(first)
	var second_positions := _car_positions(second)
	await _erase(Vector2(700, 300))
	_check(_world._tracks.size() == 2 and first.track != second.track, "Cut separates two trains onto their surviving components")
	_check(_positions_match(first, first_positions) and _positions_match(second, second_positions), "Split preserves both formations")
	await _undo()
	_check(first.track == second.track, "Undo cut restores previously joined route")
	await _undo()
	_check(_world._tracks.size() == 2 and first.track != second.track, "Earlier join undo works after erase undo")

	await _fresh_world()
	_loop()
	source = _world._tracks[0]
	curve = source.curve
	await _place_train(curve.sample_baked(40.0))
	train = _world._trains[0]
	positions = _car_positions(train)
	await _erase(curve.sample_baked(source.length() - 20.0))
	_check(_world._history.size() == 1 and source.closed, "Formation wrapped across loop seam protects trailing wagons")
	await _erase(curve.sample_baked(source.length() * 0.5))
	_check(_world._tracks.size() == 1 and not _world._tracks[0].closed, "Cut loop becomes one open route")
	_check(_positions_match(train, positions), "Opening loop preserves wrapped formation in world")
	await _undo()
	_check(source.closed and source.curve == curve and _positions_match(train, positions), "Undo loop opening restores exact loop and formation")
	# Střih přímo přes původní spoj okruhu bez vlaku.
	await _fresh_world()
	_loop()
	source = _world._tracks[0]
	curve = source.curve
	await _erase(curve.sample_baked(0.0))
	_check(_world._tracks.size() == 1 and not _world._tracks[0].closed, "Seam cut also opens loop correctly")
	_check(_world._tracks[0].points[0].distance_to(curve.sample_baked(44.0)) < 0.1 and _world._tracks[0].points[-1].distance_to(curve.sample_baked(source.length() - 44.0)) < 0.1, "Seam cut removes exact wrapped span")

	await _fresh_world()
	_line(Vector2(200, 350), Vector2(1100, 350))
	source = _world._tracks[0]
	_line(Vector2(650, 150), Vector2(650, 550))
	var crossing = _world._tracks[1]
	var crossing_curve = crossing.curve
	await _click_tool(Action.ERASE)
	_mouse(true, _screen(Vector2(650, 350)))
	_check(_world._erase_track == source, "Crossing preview selects one unambiguous path")
	_motion(_screen(Vector2(650, 390)))
	_check(not _world._erase_span.is_empty() and _world._erase_track == source, "Moving off selected path preserves accumulated preview without switching route")
	_mouse(false, _screen(Vector2(650, 390)))
	_check(_world._tracks.size() == 3 and crossing.curve == crossing_curve, "Off-path release commits only accumulated selected-path trail")
	await _undo()
	await _erase(Vector2(650, 350))
	_check(_world._tracks.size() == 3 and crossing.curve == crossing_curve, "Crossing erase splits only chosen path")
	await _undo()
	_world._pan_world(Vector2(80, -40))
	await _click_tool(Action.RAIL_TOOLS)
	_touch(0, true, _button_center(Action.ERASE))
	_touch(0, false, _button_center(Action.ERASE))
	_touch(0, true, _screen(Vector2(700, 350)))
	_touch_drag(0, _screen(Vector2(750, 350)))
	_check(_world._history.size() == 2, "Touch movement only updates preview before release")
	_touch(0, false, _screen(Vector2(750, 350)))
	_check(_world._tracks.size() == 3 and crossing.curve == crossing_curve, "Touch erase after camera pan uses world coordinates")
	await _undo()

	# Rušení náhledu nesmí ponechat zablokovaný vlak ani smazat koleje.
	await _fresh_world()
	_line(Vector2(200, 350), Vector2(1100, 350))
	source = _world._tracks[0]
	curve = source.curve
	await _place_train(Vector2(450, 350))
	train = _world._trains[0]
	train.honk()
	await _click_tool(Action.ERASE)
	_touch(0, true, _screen(Vector2(800, 350)))
	_touch(1, true, Vector2(1100, 100))
	_touch(1, false, Vector2(1100, 100))
	_touch(0, false, _screen(Vector2(800, 350)))
	_check(source.curve == curve and not train.editing and not train.stopped, "Second finger restores original running state")
	_mouse(true, _screen(Vector2(800, 350)))
	_mouse(true, Vector2(900, 400), MOUSE_BUTTON_RIGHT)
	_mouse(false, Vector2(900, 400), MOUSE_BUTTON_RIGHT)
	_mouse(false, _screen(Vector2(800, 350)))
	_check(source.curve == curve and not train.editing and not _world._erase_overlay.visible, "Mouse panning cancels erase preview")
	_mouse(true, _screen(Vector2(800, 350)))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(source.curve == curve and not train.editing and not _world._erasing, "Focus loss cancels erase preview")
	_mouse(true, _screen(Vector2(800, 350)))
	_world._undo_last_track()
	_check(source.curve == curve and _world._history.size() == 1, "Undo during preview cancels gesture without undoing previous construction")
	_mouse(true, _screen(Vector2(800, 350)))
	_motion(_button_center(Action.TRACK))
	_mouse(false, _button_center(Action.TRACK))
	_check(source.curve == curve and _world._tool == Action.ERASE, "Dragging preview into toolbar cancels without selecting another action")

	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	var bounds := _world._toolbar._panel.get_global_rect()
	_check(bounds.position.x >= 0 and bounds.end.x <= _world.get_viewport_rect().size.x and bounds.position.y >= 0, "Expanded toolbar fits narrow viewport")
	var button_size: Vector2 = _world._toolbar._buttons[Action.ERASE].size / _world._toolbar._ui_scale
	# Six buttons in one picker row narrow to 44 px only on this 320 px window; the rows never wrap.
	_check(button_size.x >= 44 and button_size.y >= 52, "Compact dropdown keeps usable touch targets")
	_check(_world._toolbar._grid.columns == 6 and Main.Toolbar.TOOLS.size() == 12, "The twelve main tools fit a narrow window in two rows of six")
	var every_tool_fits := true
	for action in Main.Toolbar.TOOLS:
		var button: Button = _world._toolbar._buttons[action]
		every_tool_fits = every_tool_fits and button.is_visible_in_tree() and bounds.encloses(button.get_global_rect())
	_check(every_tool_fits, "All tools stay visible inside narrow toolbar")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--narrow-screenshot="):
			print("Toolbar layout: window %s, viewport %s, columns %d" % [root.size, _world.get_viewport_rect().size, _world._toolbar._grid.columns])
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(argument.trim_prefix("--narrow-screenshot=")) == OK, "Save narrow toolbar screenshot")
	await _click_tool(Action.TRACK)
	_check(_world._tool == Action.TRACK, "Wrapped toolbar remains interactive")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	_check(_world._toolbar._grid.columns == Main.Toolbar.TOOLS.size() + 3 and _world._toolbar._tool_spacers.all(func(spacer): return spacer.visible), "Wide viewport restores every tool in a single row with gaps around hand, transport and undo")

	# Přehledná scéna pro skutečný render: vymazaná mezera a vlak na zbývající části.
	await _fresh_world()
	_line(Vector2(200, 430), Vector2(1120, 430))
	await _place_train(Vector2(510, 430))
	await TestSupport.select_station(self, _world)
	_mouse(true, _screen(Vector2(350, 320)))
	_mouse(false, _screen(Vector2(350, 320)))
	await _click_tool(Action.ERASE)
	_mouse(true, _screen(Vector2(790, 430)))
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--preview-screenshot="):
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(argument.trim_prefix("--preview-screenshot=")) == OK, "Save removable erase preview")
	_mouse(false, _screen(Vector2(790, 430)))
	TestSupport.settle_animations(self)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(argument.trim_prefix("--screenshot=")) == OK, "Save erased track screenshot")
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
	print("Erasing: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> bool:
	_manifest.record(condition, label)
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)
	return condition


func _screen(point: Vector2) -> Vector2:
	return _world.get_canvas_transform() * point


func _button_center(action: int) -> Vector2:
	return TestSupport.button_center(_world, action)


func _click_tool(action: int) -> void:
	await TestSupport.select_tool(self, _world, action)


func _place_train(point: Vector2) -> void:
	await _click_tool(Action.TRAIN)
	_line(point, point)
	if not _world._trains.is_empty():
		_world._trains[-1].set_process(false)
	# Placement returns to the hand; these scenarios keep building.
	_world._select_tool(Action.TRACK)


func _erase(point: Vector2) -> void:
	await _click_tool(Action.ERASE)
	_line(point, point)


func _undo() -> void:
	await _click_tool(Action.UNDO)


func _line(from: Vector2, to: Vector2) -> void:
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


func _car_positions(train: Node2D) -> PackedVector2Array:
	var result := PackedVector2Array()
	for car in train.cars:
		result.append(car.global_position)
	return result


func _positions_match(train: Node2D, positions: PackedVector2Array) -> bool:
	for i in train.cars.size():
		if train.cars[i].global_position.distance_to(positions[i]) > 1.0:
			return false
	return true


func _mouse(pressed: bool, pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = pos
	root.push_input(event, true)


func _motion(pos: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	root.push_input(event, true)


func _touch(index: int, pressed: bool, pos: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = pos
	root.push_input(event, true)


func _touch_drag(index: int, pos: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	root.push_input(event, true)
