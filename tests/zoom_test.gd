extends SceneTree
## Zoom a práce se světem přes skutečný vstup, na obou mezích přiblížení.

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
	await _zoom_control()
	await _fresh_world()
	var cursor := Vector2(600, 300)
	var anchor := _world._screen_to_world(cursor)
	var toolbar_rect := _world._toolbar._panel.get_global_rect()
	_wheel(MOUSE_BUTTON_WHEEL_UP, cursor, 0.5)
	_check(is_equal_approx(_world._camera.zoom.x, sqrt(Main.WHEEL_ZOOM_FACTOR)), "Fractional wheel zoom")
	_check(_world._screen_to_world(cursor).distance_to(anchor) < 0.001, "Wheel preserves point under cursor")
	_wheel(MOUSE_BUTTON_WHEEL_UP, cursor, 100.0)
	_check(is_equal_approx(_world._camera.zoom.x, 2.5), "Wheel clamps at 250 percent")
	_check(_world._screen_to_world(cursor).distance_to(anchor) < 0.001, "Upper limit preserves cursor anchor")
	var before := _world._camera.position
	_wheel(MOUSE_BUTTON_WHEEL_UP, cursor)
	_check(_world._camera.position.is_equal_approx(before), "Repeated wheel at limit never moves camera")
	_mouse(true, cursor, MOUSE_BUTTON_RIGHT)
	_motion(cursor + Vector2(120, 70), Vector2(120, 70))
	_mouse(false, cursor + Vector2(120, 70), MOUSE_BUTTON_RIGHT)
	_check((_screen(anchor) - cursor).distance_to(Vector2(120, 70)) < 0.001, "Mouse pan follows screen distance at 250 percent")
	anchor = _world._screen_to_world(cursor)
	_wheel(MOUSE_BUTTON_WHEEL_DOWN, cursor, 100.0)
	_check(is_equal_approx(_world._camera.zoom.x, 0.4), "Wheel clamps at 40 percent")
	_check(_world._screen_to_world(cursor).distance_to(anchor) < 0.001, "Lower limit preserves cursor anchor")
	_check(_world._toolbar._panel.get_global_rect() == toolbar_rect, "Zoom leaves toolbar size and position unchanged")
	_world._pan_world(Vector2(2000, 1200))
	var visible := _world._visible_world_rect()
	_check(visible.size.distance_to(Vector2(1280, 720) / 0.4) < 0.001, "Meadow covers full zoomed-out viewport")
	_check(visible.position.x < 0 and visible.position.y < 0 and visible.end.distance_to(_world._screen_to_world(Vector2(1280, 720))) < 0.001, "Meadow covers negative world coordinates and far corner")
	_world._return_to_railway()
	_check(_world._camera.zoom == Vector2.ONE and _world._camera.position == Vector2.ZERO, "Return with empty world restores initial view")
	_check(_world._tracks.is_empty() and _world._history.is_empty(), "Navigation adds no tracks or undo entries")

	# Postupné události obou prstů nesmí způsobit drift po dosažení meze zoomu.
	_touch(0, true, Vector2(500, 250))
	_drag(0, Vector2(520, 250))
	_touch(1, true, Vector2(700, 250))
	_check(_world._drawing == null, "Second finger cancels drawing before pinch")
	anchor = _world._screen_to_world(Vector2(610, 250))
	_drag(0, Vector2(290, 280))
	_drag(1, Vector2(930, 320))
	_check(is_equal_approx(_world._camera.zoom.x, 2.5), "Pinch clamps upper zoom")
	_check(_world._screen_to_world(Vector2(610, 300)).distance_to(anchor) < 0.001, "Pinch and centroid pan preserve original world anchor")
	_drag(0, Vector2(510, 290))
	_drag(1, Vector2(710, 310))
	_check(absf(_world._camera.zoom.x - Vector2(200, 20).length() / 180.0) < 0.001, "Pinch returns from limit without accumulating drift")
	before = _world._camera.position
	var zoom := _world._camera.zoom.x
	_touch(2, true, Vector2(900, 350))
	_check(_world._camera.position.is_equal_approx(before), "Third finger causes no jump")
	_drag(2, Vector2(930, 350))
	_check(is_equal_approx(_world._camera.zoom.x, zoom) and _world._camera.position.distance_to(before - Vector2(10, 0) / zoom) < 0.001, "Three fingers pan without changing zoom")
	before = _world._camera.position
	_touch(2, false, Vector2(930, 350))
	_check(_world._camera.position.is_equal_approx(before), "Returning to two fingers causes no jump")
	_drag(0, Vector2(600, 300))
	_drag(1, Vector2(620, 300))
	_check(is_equal_approx(_world._camera.zoom.x, 0.4), "Pinch clamps lower zoom")
	_touch(1, false, Vector2(620, 300))
	before = _world._camera.position
	_drag(0, Vector2(800, 400))
	_check(_world._camera.position.is_equal_approx(before) and _world._drawing == null, "Remaining finger cannot draw or move view")
	_touch(0, false, Vector2(800, 400))
	_check(not _world._touch_panning and _world._tracks.is_empty(), "All fingers lifted unlocks input without phantom track")
	_touch(0, true, Vector2(600, 300))
	_touch(1, true, Vector2(600, 300))
	_drag(0, Vector2(590, 300))
	_drag(1, Vector2(610, 300))
	_drag(1, Vector2(650, 300))
	_check(_world._camera.position.is_finite() and _world._camera.zoom.x >= 0.3999 and _world._camera.zoom.x <= 2.5001, "Overlapping fingers safely establish a new pinch baseline")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(_world._touches.is_empty() and not _world._touch_panning, "Focus loss clears pinch state")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)

	_world._return_to_railway()
	_mouse(true, Vector2(200, 300))
	_motion(Vector2(800, 300))
	_wheel(MOUSE_BUTTON_WHEEL_UP, Vector2(800, 300))
	_mouse(false, Vector2(800, 300))
	_check(_world._tracks.is_empty() and _world._drawing == null, "Wheel cancels unfinished stroke")

	for level in [Main.MIN_ZOOM, Main.MAX_ZOOM]:
		await _exercise_world(level)

	# Návrat je nyní viditelný spolu s ostatním ovládáním, i v malém okně.
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	var home: Rect2 = _world._toolbar._home.get_global_rect()
	_check(_world._toolbar._home.is_visible_in_tree(), "Home remains visible in narrow window")
	_check(_world._toolbar.action_at(home.get_center()) == Action.HOME, "Visible home has its own input target")
	await _screenshot("narrow")
	await _finish()


func _zoom_control() -> void:
	await _fresh_world()
	var hud = _world._toolbar._zoom_control
	_check(not hud.visible, "Zoom HUD starts hidden")
	_world._pan_world(Vector2(100, 40))
	_check(not hud.visible, "Panning alone does not show zoom HUD")
	_wheel(MOUSE_BUTTON_WHEEL_UP, Vector2(600, 300))
	_check(hud.visible and is_equal_approx(hud.value, _world._camera.zoom.x), "Mouse wheel shows accurate zoom HUD")
	var reset: Vector2 = hud.global_position + hud.reset_rect().get_center()
	var center := Vector2(root.get_visible_rect().size) * 0.5
	var anchor := _world._screen_to_world(center)
	_mouse(true, reset)
	_check(_world._camera.zoom.x > 1, "Reset to 100 percent waits for button release")
	_mouse(false, reset)
	_check(_world._camera.zoom == Vector2.ONE and _world._screen_to_world(center).distance_to(anchor) < 0.001, "Reset to 100 percent preserves world point in centre of view")
	_check(_world._tracks.is_empty() and _world._history.is_empty() and _world._tool == Action.TRACK, "Zoom controls create neither rails nor undo entries and preserve tool")
	var rail: Rect2 = hud.slider_rect()
	var left: Vector2 = hud.global_position + Vector2(rail.position.x, rail.get_center().y)
	var right: Vector2 = hud.global_position + Vector2(rail.end.x, rail.get_center().y)
	anchor = _world._screen_to_world(center)
	_mouse(true, left)
	_check(is_equal_approx(_world._camera.zoom.x, Main.MIN_ZOOM), "Slider left edge selects 40 percent")
	_motion(right)
	_mouse(false, right)
	_check(is_equal_approx(_world._camera.zoom.x, Main.MAX_ZOOM) and _world._screen_to_world(center).distance_to(anchor) < 0.001, "Slider reaches 250 percent without shifting central world point")
	_touch(0, true, reset)
	_touch(0, false, reset)
	_check(_world._camera.zoom == Vector2.ONE and _world._active_index == -1, "Touch can reset zoom without emulated mouse events")
	_wheel(MOUSE_BUTTON_WHEEL_UP, Vector2(600, 300))
	var zoom := _world._camera.zoom.x
	_mouse(true, reset)
	_motion(reset + Vector2(100, 0))
	_mouse(false, reset)
	_check(is_equal_approx(_world._camera.zoom.x, zoom), "Dragging off reset cancels its click")
	_mouse(true, right)
	_check(is_equal_approx(_world._camera.zoom.x, Main.MAX_ZOOM), "Rightmost slider thumb remains clickable at its exact end position")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(not _world._zoom_interacting and not hud._pressed, "Focus loss releases slider input")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_mouse(true, Vector2(500, 300))
	_check(not hud.visible, "World interaction immediately dismisses zoom HUD so it cannot cover carried objects or remove target")
	_mouse(false, Vector2(500, 300))
	_touch(0, true, Vector2(500, 300))
	_touch(1, true, Vector2(700, 300))
	_drag(1, Vector2(800, 300))
	_check(hud.visible and hud._gesture_active, "Pinching beyond the zoom limit still shows HUD and keeps it active")
	await create_timer(3.1).timeout
	_check(hud.visible and hud.modulate.a == 1, "Zoom HUD stays visible while pinch fingers remain down")
	_touch(1, false, Vector2(800, 300))
	_touch(0, false, Vector2(500, 300))
	await create_timer(3.35).timeout
	_check(not hud.visible and not _world._toolbar.contains(hud.get_global_rect().get_center()), "After real idle timeout and fade, hidden HUD no longer blocks the world")
	_wheel(MOUSE_BUTTON_WHEEL_DOWN, Vector2(600, 300))
	hud._fade_out()
	TestSupport.advance_animations(self, 0.1)
	_wheel(MOUSE_BUTTON_WHEEL_UP, Vector2(600, 300))
	TestSupport.advance_animations(self, 0.2)
	_check(hud.visible and hud.modulate.a == 1, "New zoom cancels fade-out and fully restores HUD")
	_wheel(MOUSE_BUTTON_WHEEL_UP, Vector2(600, 300), 100)
	_check(hud.visible and is_equal_approx(hud.value, Main.MAX_ZOOM), "Zoom HUD reports clamped upper limit")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(hud.get_global_rect()), "Zoom HUD stays inside narrow viewport")
	_check(not hud.get_global_rect().intersects(_world._toolbar._home.get_global_rect()) and not hud.get_global_rect().intersects(_world._toolbar._reset.get_global_rect()), "Narrow zoom HUD leaves home and world-reset buttons accessible")
	await _screenshot("controls")


func _exercise_world(level: float) -> void:
	await _fresh_world()
	_world._zoom_at(Vector2(640, 360), level)
	_world._pan_world(Vector2(90, -40))
	_stroke([Vector2(300, 430), Vector2(650, 430)])
	if not _check(_world._tracks.size() == 1, "Draw route at zoom %s after pan" % level):
		return
	_check(_world._tracks[0].points[0].distance_to(Vector2(300, 430)) < 0.001, "Drawn rail remains under pointer")
	var start := _screen(Vector2(650, 430)) + Vector2(0, 30)
	_mouse(true, start)
	_check(not _world._snap_start.is_empty(), "Endpoint snaps within same screen radius at either zoom")
	_motion(_screen(Vector2(740, 410)))
	_mouse(false, _screen(Vector2(850, 430)))
	_check(_world._tracks.size() == 1 and _world._history[-1].kind == "join", "Extend existing route after zoom and pan")
	var source = _world._tracks[0]
	var curve = source.curve
	await _click_tool(Action.TRAIN)
	var point := _screen(Vector2(500, 430)) + Vector2(0, 30)
	_mouse(true, point)
	_mouse(false, point)
	if not _check(_world._trains.size() == 1, "Train placement uses screen-sized snap radius"):
		return
	var train = _world._trains[0]
	train.set_process(false)
	await TestSupport.select_station(self, _world)
	_stroke([Vector2(700, 320)])
	if not _check(_world._station != null and _world._cargo.size() == 5, "Station placement keeps building offset at either zoom"):
		return
	TestSupport.settle_animations(self)
	var crate = _world._cargo[0]
	var wagon = train.cars[1]
	var offset := Vector2(0, 20)
	_mouse(true, _screen(crate.global_position) + offset)
	_check(_world._dragged_cargo == crate, "Cargo picking keeps screen-sized target")
	_motion(_screen(wagon.global_position) + offset)
	_mouse(false, _screen(wagon.global_position) + offset)
	_check(wagon.load_item == crate and crate.get_parent() == wagon, "Cargo loads correctly after zoom and pan")
	TestSupport.settle_animations(self)
	var station = _world._station
	_stroke([station.to_global(Main.Station.BUILDING_CENTER), Vector2(780, 320)])
	_check(station == _world._station and absf(station.dock_offset - 480.0) < 30.0, "Station moves along transformed route")
	_check(crate.get_parent() == wagon and train.station_offset >= 0.0, "Station move preserves loaded cargo and train berth")
	var smoke_before: int = _world._smoke._puffs.size()
	_stroke([train.cars[0].global_position])
	_check(_world._smoke._puffs.size() == smoke_before + 4, "Train hit test honks after zoom and pan")
	train.set_stopped(true)
	await _click_tool(Action.ERASE)
	point = _screen(curve.sample_baked(curve.get_closest_offset(Vector2(620, 430)))) + Vector2(0, 20)
	_mouse(true, point)
	_check(_world._erase_overlay.visible and not _world._erase_blocked, "Eraser preview has screen-sized pick tolerance")
	await _screenshot(str(roundi(level * 100)))
	_mouse(false, point)
	_check(_world._tracks.size() == 2 and _world._history[-1].kind == "erase", "Erase actually splits route at either zoom")
	_check(crate.get_parent() == wagon and train.stopped, "Erase preserves stopped train and loaded cargo")
	await _click_tool(Action.TRACK)
	var left: Vector2 = _world._tracks[0].points[-1]
	var right: Vector2 = _world._tracks[1].points[0]
	_stroke([left, (left + right) * 0.5 + Vector2(0, -80), right])
	_check(_world._tracks.size() == 1 and _world._history[-1].kind == "join", "Draw repair across erased gap without resetting zoom")
	await _click_tool(Action.UNDO)
	_check(_world._tracks.size() == 2 and _world._history[-1].kind == "erase", "Undo repair restores gap at current zoom")
	await _click_tool(Action.ERASE)
	var history_size: int = _world._history.size()
	var tool: int = _world._tool
	_world._return_to_railway()
	var focus_track = _world._tracks[0]
	var focus: Vector2 = focus_track.curve.sample_baked(focus_track.length() * 0.5)
	var near_zoom: float = _world._camera.zoom.x
	_check(near_zoom >= 0.3999 and near_zoom <= 2.5001 and _scene_visible(), "Home fits the whole scene into the area free of controls")
	_check(_world._history.size() == history_size and _world._tool == tool, "Home preserves tool and undo history")
	await _click_tool(Action.UNDO)
	_check(_world._tracks.size() == 1 and source.curve == curve, "Undo after navigation restores exact route")
	_check(crate.get_parent() == wagon and train.track == source, "Undo after zoom preserves cargo and train binding")
	# Nová vzdálená cesta přebírá návrat; její odstranění vrátí cíl k původní.
	await _click_tool(Action.TRACK)
	_world._pan_world(Vector2(-2000, 0))
	var origin := _world._screen_to_world(Vector2(300, 300))
	_stroke([origin, origin + Vector2(400, 0)])
	_world._return_to_railway()
	_check(_world._camera.zoom.x < near_zoom and _scene_visible() and _screen(origin).y > 0, "Home zooms out to show a distant route together with the old one")
	await _click_tool(Action.UNDO)
	_world._return_to_railway()
	_check(is_equal_approx(_world._camera.zoom.x, near_zoom) and _scene_visible(), "Home ignores removed and hidden historical tracks")
	var safe: Rect2 = _world._toolbar.safe_view_rect()
	_check(safe.end.y <= _world._toolbar._panel.get_global_rect().position.y and safe.position.y >= _world._toolbar._home.get_global_rect().end.y, "Fitted area stays clear of bottom toolbar and top buttons")


func _fresh_world() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_manifest.record_suite_fixture(_world)


func _finish() -> void:
	await TestSupport.dispose_world(self, _world)
	_manifest.finish()
	print("Zoom: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _screenshot(suffix: String) -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot-prefix="):
			await RenderingServer.frame_post_draw
			var path := argument.trim_prefix("--screenshot-prefix=") + "-" + suffix + ".png"
			_check(root.get_texture().get_image().save_png(path) == OK, "Save zoom screenshot " + suffix)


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


func _stroke(points: Array) -> void:
	_mouse(true, _screen(points[0]))
	for point in points.slice(1):
		_motion(_screen(point))
	_mouse(false, _screen(points[-1]))


func _mouse(pressed: bool, point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = point
	root.push_input(event, true)


func _wheel(button: MouseButton, point: Vector2, factor := 1.0) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.position = point
	event.factor = factor
	root.push_input(event, true)


func _motion(point: Vector2, relative := Vector2.ZERO) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.relative = relative
	root.push_input(event, true)


func _touch(index: int, pressed: bool, point: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = point
	root.push_input(event, true)


func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	root.push_input(event, true)


## Every track point lies inside the screen area that no control covers.
func _scene_visible() -> bool:
	var safe: Rect2 = _world._toolbar.safe_view_rect().grow(1.0)
	for track in _world._tracks:
		for point in track.curve.get_baked_points():
			if not safe.has_point(_screen(track.to_global(point))): return false
	return true
