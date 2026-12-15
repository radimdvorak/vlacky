extends SceneTree
## Skutečné tahy přes viewport: přichycení, průjezd, orientace a zpět.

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
	root.size = Vector2i(1280, 720)
	await _fresh_world()
	_stroke([Vector2(200, 300), Vector2(600, 300)])
	var original = _world._tracks[0]
	var original_curve = original.curve
	_mouse(true, Vector2(630, 305))
	_check(not _world._snap_start.is_empty(), "Start snaps generously to existing endpoint")
	_check(_world._drawing.points[0].is_equal_approx(Vector2(600, 300)), "Stroke starts exactly on rail endpoint")
	_mouse(false, Vector2(630, 305))
	_check(original.curve == original_curve and _world._history.size() == 1, "Tap near endpoint cannot accidentally extend track")
	_stroke([Vector2(610, 307), Vector2(720, 300), Vector2(850, 360), Vector2(1000, 380)])
	if not _check(_world._tracks.size() == 1, "Extension becomes one continuous track"):
		await _finish()
		return
	_check(original.length() > 750.0, "Extension adds usable travel distance")
	_check(original.curve.sample_baked(100).distance_to(Vector2(300, 300)) < 1.0, "Distant existing geometry stays unchanged")
	_check(_smooth(original), "Extension has no sharp local rail kink")
	await _undo()
	_check(original.curve == original_curve and is_equal_approx(original.length(), 400.0), "Undo restores exact original curve")
	await _undo()
	_check(_world._tracks.is_empty() and _world._history.is_empty(), "Original draw can be undone after extension")

	await _fresh_world()
	_stroke([Vector2(200, 300), Vector2(500, 300)])
	_stroke([Vector2(600, 320), Vector2(1000, 320)])
	var a = _world._tracks[0]
	var b = _world._tracks[1]
	var curve_a = a.curve
	var curve_b = b.curve
	_stroke([Vector2(508, 307), Vector2(592, 317)])
	if not _check(_world._tracks.size() == 1, "Short bridge joins two separate tracks"):
		await _finish()
		return
	_check(a == _world._tracks[0] and not b.visible, "Joined track preserves base identity and hides undo source")
	_check(a.points[0].distance_to(Vector2(200, 300)) < 0.1 and a.points[-1].distance_to(Vector2(1000, 320)) < 0.1, "Joined outer endpoints remain exact")
	_check(_smooth(a), "Short bridge smoothly matches both tangents")
	await _undo()
	_check(_world._tracks.size() == 2 and _world._tracks[0] == a and _world._tracks[1] == b, "Undo restores source identities and order")
	_check(a.curve == curve_a and b.curve == curve_b and b.visible, "Undo restores exact source resources and visibility")
	_stroke([Vector2(500, 300), Vector2(600, 320)])
	var joined_curve = a.curve
	_stroke([Vector2(1000, 320), Vector2(1220, 360)])
	_check(_world._history.size() == 4 and _world._tracks.size() == 1, "Several joins form independent history steps")
	_check(a.curve != joined_curve, "Second edit produces separate immutable geometry")
	await _undo()
	_check(a.curve == joined_curve and _world._tracks.size() == 1, "First undo restores intermediate joined route")
	await _undo()
	_check(a.curve == curve_a and b.curve == curve_b and _world._tracks.size() == 2, "Second undo restores both original routes")

	await _fresh_world()
	_stroke([Vector2(500, 300), Vector2(1000, 300)])
	a = _world._tracks[0]
	await _place_train(Vector2(800, 300))
	var prepend_positions := _car_positions(_world._trains[0])
	_stroke([Vector2(200, 230), Vector2(492, 305)])
	_check(_world._tracks.size() == 1 and _world._tracks[0] == a, "Unattached stroke can connect only at its ending")
	_check(a.points[0].distance_to(Vector2(200, 230)) < 0.1 and a.points[-1].distance_to(Vector2(1000, 300)) < 0.1, "Prepending preserves new and old outer endpoints")
	_check(_positions_match(_world._trains[0], prepend_positions), "Prepending preserves existing formation in world")
	await _undo()
	_check(is_equal_approx(a.length(), 500.0), "Undo prepending restores source geometry")

	# Všechny čtyři kombinace konců, s oběma původními soupravami.
	for start_at_start in [false, true]:
		for end_at_start in [true, false]:
			await _fresh_world()
			_stroke([Vector2(200, 300), Vector2(500, 300)])
			_stroke([Vector2(800, 400), Vector2(1100, 400)])
			a = _world._tracks[0]
			b = _world._tracks[1]
			await _place_train(Vector2(400, 300))
			await _place_train(Vector2(1000, 400))
			if not _check(_world._trains.size() == 2, "Place both original trains"):
				await _finish()
				return
			var first = _world._trains[0]
			var second = _world._trains[1]
			var positions_a := _car_positions(first)
			var positions_b := _car_positions(second)
			var rotation_a: float = first.cars[0].rotation
			var rotation_b: float = second.cars[0].rotation
			var station_on_b: Node2D = null
			if start_at_start and not end_at_start:
				await TestSupport.select_station(self, _world)
				_mouse(true, _screen(Vector2(950, 290)))
				_mouse(false, _screen(Vector2(950, 290)))
				station_on_b = _world._station
				_world._select_tool(Action.TRACK)
			first.honk()
			var start := Vector2(200 if start_at_start else 500, 300)
			var end := Vector2(800 if end_at_start else 1100, 400)
			_mouse(true, _screen(start))
			_check(first.editing, "Attached moving train is held during drawing")
			first._process(1.0)
			_check(_positions_match(first, positions_a), "Drawing hold preserves train positions")
			_motion(_screen(start + Vector2(-120 if start_at_start else 120, -120)))
			_motion(_screen(Vector2((start.x + end.x) * 0.5, 120)))
			_motion(_screen(end + Vector2(-120 if end_at_start else 120, -120)))
			_motion(_screen(end))
			_mouse(false, _screen(end))
			if not _check(_world._tracks.size() == 1, "Join selected endpoint orientation"):
				await _finish()
				return
			_check(first.track == second.track and first.track == a, "Both trains now share joined route")
			_check(first.stopped and second.stopped and not first.editing, "Joined trains wait safely for child")
			_check(_positions_match(first, positions_a) and _positions_match(second, positions_b), "Reversal preserves every wagon location")
			_check(absf(angle_difference(first.cars[0].rotation, rotation_a)) < 0.02 and absf(angle_difference(second.cars[0].rotation, rotation_b)) < 0.02, "Reversal preserves locomotive facing")
			_check(first.facing == (-1.0 if start_at_start else 1.0), "First formation uses correct curve orientation")
			_check(second.facing == (1.0 if end_at_start else -1.0), "Second formation uses correct curve orientation")
			if station_on_b != null:
				_check(station_on_b.attached_track == a and station_on_b.global_position.distance_to(Vector2(950, 400)) < 1.0, "Station on reversed second source follows joined identity without moving")
			var frame = _world._history[-1]
			var boundary: float = frame.maps[0].new_to
			first.park_at(boundary - 60.0)
			first._dir = 1.0
			first.honk()
			for i in 180:
				first._process(1.0 / 60.0)
			_check(first._head > boundary + 100.0, "Locomotive crosses smoothed joint into connector")
			_check(first.cars.all(func(car): return car.global_position.is_finite()), "All wagons remain finite while traversing join")
			await _undo()
			_check(_world._tracks.size() == 2 and _world._trains.size() == 2, "Undo after running preserves both trains and source routes")
			_check(second.track == b and _positions_match(second, positions_b), "Untouched train returns to original curve without jump")
			if station_on_b != null:
				_check(station_on_b.attached_track == b and absf(station_on_b.dock_offset - 150.0) < 1.0, "Undo restores station binding to reversed second source")
			var restored_head: float = first._head
			first.honk()
			first._process(0.1)
			_check(absf(first._head - restored_head) > 0.001, "Restored formation departs immediately even when clamped to endpoint")

	await _fresh_world()
	_stroke([Vector2(200, 430), Vector2(800, 430)])
	a = _world._tracks[0]
	await _place_train(Vector2(600, 430))
	var train = _world._trains[0]
	await TestSupport.select_station(self, _world)
	_mouse(true, _screen(Vector2(500, 320)))
	_mouse(false, _screen(Vector2(500, 320)))
	var station = _world._station
	var crate = _world._cargo[0]
	_world._select_tool(Action.TRACK)
	_stroke([crate.global_position, train.cars[1].global_position])
	_check(crate.get_parent() == train.cars[1], "Load cargo before modifying route")
	var car_positions := _car_positions(train)
	var station_pos: Vector2 = station.global_position
	var dock_before: float = station.dock_offset
	_stroke([Vector2(805, 430), Vector2(1100, 500)])
	_check(crate.get_parent() == train.cars[1] and _world._cargo.size() == 5, "Extension preserves cargo object and all supplies")
	_check(_positions_match(train, car_positions), "Extension preserves loaded formation away from join")
	_check(station.global_position.is_equal_approx(station_pos) and station.attached_track == train.track, "Station keeps world position and follows route identity")
	await _undo()
	_check(crate.get_parent() == train.cars[1] and station.attached_track == a, "Undo preserves cargo and station binding")
	_check(absf(station.dock_offset - dock_before) < 1.0, "Undo restores dock location along source curve")

	# Druhý prst nebo fokus nesmí změnit kolej ani nechat vlak zamrzlý v editaci.
	train.honk()
	var before_curve = a.curve
	_touch(0, true, _screen(Vector2(800, 430)))
	_touch_drag(0, _screen(Vector2(1000, 460)))
	_touch(1, true, Vector2(1100, 650))
	_touch(1, false, Vector2(1100, 650))
	_touch(0, false, _screen(Vector2(1000, 460)))
	_check(a.curve == before_curve and not train.editing and not train.stopped, "Canceled touch restores original running state")
	_mouse(true, _screen(Vector2(800, 430)))
	_motion(_screen(Vector2(1000, 460)))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(a.curve == before_curve and not train.editing, "Focus loss cancels edit hold without changing route")
	train.set_stopped(true)
	train.park_at(train._max_head)
	var endpoint: Vector2 = train.cars[0].global_position
	_mouse(true, _screen(endpoint))
	_motion(_screen(endpoint + Vector2(200, 50)))
	_mouse(false, _screen(endpoint + Vector2(200, 50)))
	_check(a.length() > 750.0, "Dragging endpoint occupied by locomotive extends track instead of honking")
	await _undo()

	for reverse_loop in [false, true]:
		await _fresh_world()
		_stroke([Vector2(200, 400), Vector2(800, 400)])
		await _place_train(Vector2(500, 400))
		train = _world._trains[0]
		car_positions = _car_positions(train)
		var loop_points: Array = [Vector2(800, 400), Vector2(1000, 250), Vector2(800, 120), Vector2(300, 120), Vector2(100, 250), Vector2(200, 400)]
		if reverse_loop:
			loop_points.reverse()
		_stroke(loop_points)
		if not _check(_world._tracks.size() == 1 and _world._tracks[0].closed, "Joining opposite ends closes entire route into loop"):
			await _finish()
			return
		var loop = _world._tracks[0]
		_check(loop.points[0].distance_to(loop.points[-1]) < 0.001 and _smooth(loop), "Loop seam is closed and smooth")
		_check(_positions_match(train, car_positions), "Loop closure preserves formation positions")
		_check(train.facing == (-1.0 if reverse_loop else 1.0), "Loop keeps correct formation orientation")
		train.honk()
		for i in 1800:
			train._process(1.0 / 60.0)
		_check(not train.stopped, "Train repeatedly crosses loop seam without endpoint stops")
		await _undo()
		_check(not loop.closed and is_equal_approx(loop.length(), 600.0), "Undo closure restores open source track")

	await _fresh_world()
	_stroke([Vector2(200, 350), Vector2(700, 350)])
	_stroke([Vector2(450, 180), Vector2(450, 530)])
	_check(_world._tracks.size() == 2, "Crossing interiors cannot create accidental junction")
	_world._pan_world(Vector2(80, -40))
	_stroke([Vector2(710, 355), Vector2(1000, 400)])
	_check(_world._tracks.size() == 2 and _world._tracks[0].length() > 750.0, "Snapping and extension work after camera pan")

	await _fresh_world()
	_stroke([Vector2(200, 300), Vector2(600, 300)])
	var unchanged = _world._tracks[0].curve
	_stroke([Vector2(600, 300), Vector2(200, 300)])
	_check(_world._tracks.size() == 1 and _world._tracks[0].curve == unchanged, "Exact retrace cannot fold rails into zero-radius closed loop")
	_check(_world._history.size() == 1, "Rejected folded connection cannot pollute undo history")

	# Vlak vložený až po spojení se při zpět bezpečně vrátí na kratší zdroj.
	await _fresh_world()
	_stroke([Vector2(200, 300), Vector2(360, 300)])
	_stroke([Vector2(500, 300), Vector2(660, 300)])
	_stroke([Vector2(360, 300), Vector2(500, 300)])
	await _place_train(Vector2(450, 300))
	train = _world._trains[0]
	await _undo()
	_check(_world._tracks.size() == 2 and _world._trains.size() == 1 and train.stopped, "Late-added train survives undo onto short original route")
	_check(train.cars.all(func(car): return car.global_position.is_finite()), "Short restoration keeps all wagons valid")

	# Malá hotová scéna pro volitelnou vizuální kontrolu skutečného renderu.
	await _fresh_world()
	_stroke([Vector2(200, 480), Vector2(520, 480)])
	_stroke([Vector2(880, 280), Vector2(1120, 280)])
	_stroke([Vector2(525, 480), Vector2(650, 480), Vector2(780, 350), Vector2(875, 280)])
	var showcase = _world._tracks[0]
	await _place_train(showcase.curve.sample_baked(650))
	await TestSupport.select_station(self, _world)
	_mouse(true, _screen(Vector2(350, 370)))
	_mouse(false, _screen(Vector2(350, 370)))
	TestSupport.settle_animations(self)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(argument.trim_prefix("--screenshot=")) == OK, "Save joined track screenshot")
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
	print("Track connections: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _smooth(track: Node2D) -> bool:
	var points: PackedVector2Array = track.points
	for i in range(1, points.size() - 1):
		var a := (points[i] - points[i - 1]).normalized()
		var b := (points[i + 1] - points[i]).normalized()
		if a.dot(b) < 0.90:
			return false
	if track.closed:
		var a := (points[-1] - points[-2]).normalized()
		var b := (points[1] - points[0]).normalized()
		return a.dot(b) > 0.90
	return true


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


func _check(condition: bool, label: String) -> bool:
	_manifest.record(condition, label)
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)
	return condition


func _screen(world_pos: Vector2) -> Vector2:
	return _world.get_canvas_transform() * world_pos


func _click_tool(action: int) -> void:
	await TestSupport.select_tool(self, _world, action)


func _place_train(point: Vector2) -> void:
	await _click_tool(Action.TRAIN)
	_mouse(true, _screen(point))
	_mouse(false, _screen(point))
	if not _world._trains.is_empty():
		_world._trains[-1].set_process(false)
	# Placement returns to the hand; these scenarios keep building.
	_world._select_tool(Action.TRACK)


func _undo() -> void:
	await _click_tool(Action.UNDO)


func _stroke(points: Array) -> void:
	_mouse(true, _screen(points[0]))
	for point in points.slice(1):
		_motion(_screen(point))
	_mouse(false, _screen(points[-1]))


func _mouse(pressed: bool, pos: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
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
