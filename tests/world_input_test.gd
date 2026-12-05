extends SceneTree
## Regrese skutečného vstupu přes viewport, včetně souřadnic po posunu kamery.

const Main := preload("res://scripts/main.gd")

var _world: Main
var _failures := 0
var _checks := 0


func _escape_construction() -> void:
	for touch in [false, true]:
		for mode in ["new", "branch", "repair", "erase"]:
			_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
			_mouse(MOUSE_BUTTON_LEFT, true, Vector2(200, 350))
			_motion(Vector2(1100, 350), Vector2(900, 0))
			_mouse(MOUSE_BUTTON_LEFT, false, Vector2(1100, 350))
			var tool := Main.Toolbar.Action.REPAIR if mode == "repair" else (Main.Toolbar.Action.ERASE if mode == "erase" else Main.Toolbar.Action.TRACK)
			_world._select_tool(tool)
			var before := Main.WorldStore.capture(_world)
			var depth := _world._history.size()
			var start := Vector2(450, 150) if mode == "new" else Vector2(450, 350)
			if touch:
				_touch(0, true, start)
				_drag(0, Vector2(750, 220))
			else:
				_mouse(MOUSE_BUTTON_LEFT, true, start)
				_motion(Vector2(750, 220), Vector2(300, -130))
			_check(_world._drawing != null or _world._erasing, "Escape regression begins an actual " + mode + " gesture")
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.pressed = true
			root.push_input(key, true)
			if touch: _touch(0, false, Vector2(750, 220))
			else: _mouse(MOUSE_BUTTON_LEFT, false, Vector2(750, 220))
			_check(Main.WorldStore.capture(_world) == before and _world._history.size() == depth and _world._drawing == null and not _world._erasing and _world._active_index == -1, "Escape and subsequent release leave geometry, history and input unchanged: " + mode)


func _grid_strokes() -> void:
	var Action = Main.Toolbar.Action
	for tool in [Action.ROAD, Action.FOREST_ROAD, Action.WALKWAY]:
		_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
		_world._select_tool(tool)
		_world._toolbar.grid_enabled = true
		_mouse(MOUSE_BUTTON_LEFT, true, Vector2(240, 240))
		_world._toolbar.activate(Action.GRID_AID)
		_check(_world._aid_stroke_grid and not _world._toolbar.grid_enabled, "Grid mode stays fixed for the active gesture")
		_motion(Vector2(720, 240), Vector2(480, 0))
		_motion(Vector2(720, 480), Vector2(0, 240))
		_motion(Vector2(240, 480), Vector2(-480, 0))
		_motion(Vector2(240, 240), Vector2(0, -240))
		var points: PackedVector2Array = _world._walk_points if tool == Action.WALKWAY else _world._road_points
		_check(points.size() == 5 and points[0] == points[-1], "Grid input retains all corners and closes a loop")
		_mouse(MOUSE_BUTTON_LEFT, false, Vector2(240, 240))
		var paths: Array = _world._walkways.paths if tool == Action.WALKWAY else _world._roads.paths
		_check(not paths.is_empty(), "Grid loop passes the existing planner")
		if tool == Action.FOREST_ROAD:
			_check(not _world._roads.forest.is_empty(), "Grid forest road keeps its surface")
	# The entire movement can round to one grid node even though the raw end touches a path.
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._walkways.paths = [PackedVector2Array([Vector2(415, 150), Vector2(415, 500)])]
	_world._walkways.refresh()
	_world._select_tool(Action.WALKWAY)
	_world._toolbar.grid_enabled = true
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(360, 300))
	_motion(Vector2(400, 300), Vector2(40, 0))
	_check(_world._walk_points.size() == 1 and _world._walk_tied.distance_to(Vector2(415, 300)) < 0.1, "Raw join survives movement within one grid cell")
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(400, 300))
	_check(_world._walkways.paths.size() == 2 and _world._walkways.paths[-1][-1].distance_to(Vector2(415, 300)) < 0.1, "Short path joins existing path within one cell")

	# The finger starts away from a grid node, and returns to its raw start.
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(Action.ROAD)
	_world._toolbar.grid_enabled = true
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(265, 240))
	_motion(Vector2(720, 240), Vector2(455, 0))
	_motion(Vector2(720, 480), Vector2(0, 240))
	_motion(Vector2(240, 480), Vector2(-480, 0))
	_motion(Vector2(265, 240), Vector2(25, -240))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(265, 240))
	_check(not _world._roads.paths.is_empty() and _world._roads.paths[0][0].distance_to(_world._roads.paths[0][-1]) < 0.1, "Loop returns to raw start away from grid node")

	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(Action.WALKWAY)
	_world._toolbar.grid_enabled = true
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(240, 240))
	_motion(Vector2(720, 240), Vector2(480, 0))
	_motion(Vector2(720, 480), Vector2(0, 240))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(720, 480))
	var walk: PackedVector2Array = _world._walkways.paths[0] if not _world._walkways.paths.is_empty() else PackedVector2Array()
	_check(walk.size() > 3 and Array(walk).any(func(p): return p.x > 300 and p.x < 600 and absf(p.y - 240) < 1.0) and Array(walk).any(func(p): return p.y > 300 and p.y < 420 and absf(p.x - 720) < 1.0), "Grid footpath retains straight branches after smoothing")


func _grid_road_preview() -> void:
	var Action = Main.Toolbar.Action
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(Action.WALKWAY)
	_world._toolbar.grid_enabled = true
	_world._begin_interaction(0, Vector2(327.5, 412.5))
	for phase in range(1, 29):
		_world._update_walkway(Vector2(327.5 + phase * 15.0, 412.5 + 30.0 * sin(phase * 0.17)))
	_check(_world._walk_points.size() == 2 and _world._walk_points[0].y == 360 and _world._walk_points[-1].y == 360, "Footpath stays on one row around a grid boundary")
	_world._update_walkway(Vector2(747.5, 490))
	_check(_world._walk_points.size() == 3 and _world._walk_points[-1].y == 480, "Footpath can still turn to the next row")
	_world._cancel_interaction()
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(Action.ROAD)
	_world._toolbar.grid_enabled = true
	_world._begin_interaction(0, Vector2(327.5, 412.5))
	for phase in range(1, 29):
		_world._update_road(Vector2(327.5 + phase * 15.0, 412.5 + 30.0 * sin(phase * 0.17)))
	_check(_world._road_points.size() == 2 and _world._road_points[0].y == 360 and _world._road_points[-1].y == 360, "Shallow movement around a grid boundary stays on one row")
	_world._update_road(Vector2(747.5, 490))
	_check(_world._road_points.size() == 3 and _world._road_points[-1].y == 480, "Intentional perpendicular turn still reaches the next row")
	_check(_world._roads.preview_valid and not _world._roads.preview.is_empty(), "Turn has a valid preview")
	var preview: PackedVector2Array = _world._roads.preview[0].duplicate()
	_world._finish_road_stroke()
	var max_error := 0.0
	if _world._roads.paths.is_empty(): max_error = INF
	else:
		var committed: PackedVector2Array = _world._roads.paths[0]
		for point in preview:
			var nearest := INF
			for i in committed.size() - 1:
				nearest = minf(nearest, point.distance_to(Geometry2D.get_closest_point_to_segment(point, committed[i], committed[i + 1])))
			max_error = maxf(max_error, nearest)
	_check(max_error < 0.002, "Turn commit retains preview geometry within road coordinate rounding")
	_world._clear_press()

	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(Action.ROAD)
	_world._toolbar.grid_enabled = true
	_world._begin_interaction(0, Vector2(240, 240))
	_world._update_road(Vector2(720, 240))
	_world._update_road(Vector2(720, 240))
	_check(_world._roads.preview_valid, "Repeated road preview starts valid")
	var building = Main.RailFeature.new()
	building.kind = "cottage"
	building.world = _world
	building.position = Vector2(480, 240)
	_world.add_child(building)
	_world._features.append(building)
	_world._update_road(Vector2(720, 240))
	_check(not _world._roads.preview_valid and not _world._roads.blockers.is_empty(), "New obstacle invalidates the unchanged road preview")
	building.position = Vector2(480, 500)
	_world._update_road(Vector2(720, 240))
	_check(_world._roads.preview_valid and _world._roads.blockers.is_empty(), "Moving an obstacle clears the invalid preview")
	_world._cancel_interaction()

	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._roads.replace([PackedVector2Array([Vector2(720, 100), Vector2(720, 500)])])
	_world._select_tool(Action.ROAD)
	_world._toolbar.grid_enabled = true
	_world._begin_interaction(0, Vector2(360, 240))
	_world._update_road(Vector2(700, 260))
	var first: Array = _world._roads.join_marks.duplicate()
	_world._update_road(Vector2(700, 280))
	var second: Array = _world._roads.join_marks.duplicate()
	_check(not first.is_empty() and not second.is_empty() and not first[0].is_equal_approx(second[0]), "Raw motion along a road updates the exact join inside a grid cell")
	_world._cancel_interaction()


func _aid_panel_overlap() -> void:
	var Action = Main.Toolbar.Action
	var release := Vector2(850, 550)
	# A real touch stroke released under the building aids panel (1280x720) still finishes on the map.
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(Action.ROAD)
	await process_frame
	var panel: Rect2 = _world._toolbar._aid_panel.get_global_rect()
	_check(_world._toolbar._aid_panel.is_visible_in_tree() and panel.has_point(release), "Road release point lies under the visible aids panel")
	var roads_before: int = _world._roads.paths.size()
	_touch(0, true, Vector2(450, 150))
	_drag(0, Vector2(850, 300))
	_drag(0, release)
	_touch(0, false, release)
	_check(_world._roads.paths.size() == roads_before + 1 and not _world._road_drawing and _world._active_index == -1, "Touch road stroke released under the aids panel is committed")
	var last: PackedVector2Array = _world._roads.paths[-1] if _world._roads.paths.size() > roads_before else PackedVector2Array()
	_check(not last.is_empty() and (last[-1].distance_to(release) < 2.0 or last[0].distance_to(release) < 2.0), "Committed touch road ends at the release point under the panel")

	# The same holds for a mouse stroke released under the panel.
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(Action.ROAD)
	await process_frame
	roads_before = _world._roads.paths.size()
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(450, 150))
	_motion(Vector2(850, 300), Vector2(400, 150))
	_motion(release, Vector2(0, 250))
	_mouse(MOUSE_BUTTON_LEFT, false, release)
	_check(_world._roads.paths.size() == roads_before + 1 and not _world._road_drawing, "Mouse road stroke released under the aids panel is committed")

	# A press that starts in the gap between aid buttons stays with the panel and never reaches the map.
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(Action.ROAD)
	await process_frame
	# Road tools show only Grid, so the empty space left of the button is the panel's gap.
	var gap := Vector2(panel.position.x + 3.0, panel.get_center().y)
	_check(panel.has_point(gap) and _world._toolbar.action_at(gap) == Action.BLOCKED, "Empty space inside the aids panel is blocked")
	roads_before = _world._roads.paths.size()
	_touch(0, true, gap)
	_drag(0, Vector2(850, 300))
	_drag(0, release)
	_touch(0, false, release)
	_check(_world._roads.paths.size() == roads_before and not _world._road_drawing and _world._active_index == -1, "Touch pressed in the aids gap draws nothing on the map")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_world = load("res://main.tscn").instantiate()
	_world.persistence_enabled = false
	_world.record_object_history = false
	_world.multiple_stations_enabled = false
	root.add_child(_world)
	await process_frame
	_world._select_tool(Main.Toolbar.Action.TRACK)
	_check(_world._screen_to_world(Vector2(200, 100)).is_equal_approx(Vector2(200, 100)), "Initial world origin")
	_check(not Input.emulate_touch_from_mouse and not Input.emulate_mouse_from_touch, "No duplicate emulated input")

	# Obě tlačítka posunu mohou být stisknutá současně; levé při posunu nekreslí.
	_mouse(MOUSE_BUTTON_RIGHT, true)
	_mouse(MOUSE_BUTTON_MIDDLE, true)
	_mouse(MOUSE_BUTTON_RIGHT, false)
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(200, 200))
	_motion(Vector2(320, 260), Vector2(120, 60))
	_mouse(MOUSE_BUTTON_LEFT, false)
	_mouse(MOUSE_BUTTON_MIDDLE, false)
	_check(_world._camera.position.is_equal_approx(Vector2(-120, -60)), "Middle drag survives releasing right button")
	_check(_world._drawing == null and _world._tracks.is_empty(), "Panning creates no track")

	# Nová trať po posunu vzniká pod ukazatelem, nikoli v souřadnicích obrazovky.
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(200, 260))
	_motion(Vector2(680, 260), Vector2(480, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(680, 260))
	_check(_world._tracks.size() == 1, "Native left mouse draws a track")
	_check(_world._trains.is_empty(), "Drawing a track does not spawn a train")
	if _world._tracks.size() == 1:
		var track = _world._tracks[0]
		_check(track.points[0].is_equal_approx(Vector2(80, 200)), "Track uses world coordinates after pan")
		_world._select_tool(Main.Toolbar.Action.TRAIN)
		_mouse(MOUSE_BUTTON_LEFT, true, Vector2(500, 260))
		_mouse(MOUSE_BUTTON_LEFT, false, Vector2(500, 260))
		if _world._trains.is_empty():
			_check(false, "Manual train placement")
			quit(1)
			return
		var train = _world._trains[0]
		var locomotive: Vector2 = train.cars[0].global_position
		var smoke_before: int = _world._smoke._puffs.size()
		var train_screen: Vector2 = _world.get_canvas_transform() * locomotive
		_mouse(MOUSE_BUTTON_LEFT, true, train_screen)
		_mouse(MOUSE_BUTTON_LEFT, false, train_screen)
		_check(_world._smoke._puffs.size() == smoke_before + 4, "Train hit testing after pan still honks")
		_mouse(MOUSE_BUTTON_RIGHT, true)
		_motion(Vector2(400, 300), Vector2(-40, 20))
		_mouse(MOUSE_BUTTON_RIGHT, false)
		_check(train.cars[0].global_position.is_equal_approx(locomotive), "Panning does not move train in world")
		_check(_world._smoke._puffs[-1]["pos"].distance_to(locomotive) < 30.0, "Steam stays with train in world")

	# Druhý prst ruší i dlouhou rozkreslenou čáru. Kamera sleduje střed prstů.
	_world._select_tool(Main.Toolbar.Action.TRACK)
	var before := _world._camera.position
	_touch(0, true, Vector2(200, 500))
	_drag(0, Vector2(600, 500))
	_touch(1, true, Vector2(800, 500))
	_check(_world._drawing == null, "Second finger cancels unfinished track")
	_check(_world._camera.position.is_equal_approx(before), "Second finger causes no camera jump")
	_drag(0, Vector2(700, 540))
	_drag(1, Vector2(900, 540))
	_check(_world._camera.position.is_equal_approx(before - Vector2(100, 40)), "Two-finger pan follows centroid")
	_touch(1, false, Vector2(900, 540))
	before = _world._camera.position
	_drag(0, Vector2(1000, 600))
	_check(_world._camera.position.is_equal_approx(before), "Remaining finger cannot pan or draw")
	_touch(0, false, Vector2(1000, 600))
	_check(_world._tracks.size() == 1, "Pan release creates no phantom track")
	_check(not _world._touch_panning, "Pan unlocks after all fingers lift")

	_touch(0, true, Vector2(100, 600))
	_drag(0, Vector2(600, 600))
	_touch(0, false, Vector2(600, 600))
	_check(_world._tracks.size() == 2, "Fresh single-finger stroke draws again")

	# Změny počtu prstů a pohyb prstů proti sobě neposouvají kameru skokem.
	_touch(3, true, Vector2(100, 100))
	_touch(7, true, Vector2(300, 100))
	before = _world._camera.position
	var pinch_anchor := _world._screen_to_world(Vector2(200, 100))
	_drag(3, Vector2(80, 100))
	_drag(7, Vector2(320, 100))
	_check(_world._screen_to_world(Vector2(200, 100)).is_equal_approx(pinch_anchor) and is_equal_approx(_world._camera.zoom.x, 1.2), "Pinch preserves world point under centroid")
	before = _world._camera.position
	_touch(9, true, Vector2(700, 100))
	_touch(3, false, Vector2(80, 100))
	_check(_world._camera.position.is_equal_approx(before), "Adding or removing fingers does not jump")
	_drag(7, Vector2(340, 100))
	_drag(9, Vector2(720, 100))
	_check(_world._camera.position.is_equal_approx(before - Vector2(20, 0) / 1.2), "Panning continues with remaining pair at current zoom")
	_touch(7, false, Vector2(340, 100))
	_touch(9, false, Vector2(720, 100))

	before = _world._camera.position
	var zoom_before := _world._camera.zoom.x
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, Vector2.ZERO, false, 0.5)
	_check(is_equal_approx(_world._camera.zoom.x, zoom_before / sqrt(Main.WHEEL_ZOOM_FACTOR)), "Wheel respects fractional zoom")
	_mouse(MOUSE_BUTTON_WHEEL_UP, true, Vector2.ZERO, true)
	_check(_world._camera.position.is_equal_approx(before - Vector2(80, 0) / _world._camera.zoom.x), "Shift wheel scrolls horizontally at current zoom")
	_mouse(MOUSE_BUTTON_WHEEL_RIGHT, true)
	_check(_world._camera.position.is_equal_approx(before), "Horizontal wheel scrolls horizontally at current zoom")
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(100, 100))
	_motion(Vector2(600, 100), Vector2(500, 0))
	_mouse(MOUSE_BUTTON_RIGHT, true)
	_mouse(MOUSE_BUTTON_RIGHT, false)
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(600, 100))
	_check(_world._drawing == null and _world._tracks.size() == 2, "Mouse pan cancels an active stroke")
	_motion(Vector2(800, 100), Vector2(200, 0))
	_check(_world._drawing == null, "Mouse release cannot resume canceled drawing")

	# Ztráta fokusu ani zrušený systémový dotyk nesmí dokončit trať nebo zablokovat vstup.
	_touch(0, true, Vector2(100, 400))
	_drag(0, Vector2(600, 400))
	_touch(0, false, Vector2(600, 400), true)
	_check(_world._tracks.size() == 2 and _world._drawing == null, "Canceled touch discards stroke")
	_mouse(MOUSE_BUTTON_RIGHT, true)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(_world._mouse_pan_buttons == 0 and _world._touches.is_empty(), "Focus loss clears navigation state")
	_touch(0, true, Vector2(100, 400))
	_drag(0, Vector2(600, 400))
	_world.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_world._drawing == null and _world._tracks.size() == 2, "Focus loss cancels unfinished stroke")
	_touch(0, true, Vector2(100, 400))
	_check(_world._drawing != null, "Input works again after focus loss")
	_touch(0, false, Vector2(100, 400), true)

	await _escape_construction()
	# Po změně velikosti okna zůstává převod souřadnic sladěný s kamerou.
	before = _world._camera.position
	root.size = Vector2i(960, 600)
	await process_frame
	_check(_world._screen_to_world(Vector2.ZERO).is_equal_approx(before), "Resize preserves world origin")
	await preload("res://tests/update_checks.gd").run(self, _world, _check)
	await preload("res://tests/crash_report_checks.gd").run(self, _world, _check)
	await preload("res://tests/christmas_checks.gd").run(self, _world, _check)

	# Audio běží ve vlastním vlákně; před rychlým ukončením testu necháme doběhnout stop.
	await _aid_panel_overlap()
	await _grid_strokes()
	await _grid_road_preview()
	for player in _world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	await create_timer(0.1).timeout
	_world.queue_free()
	await process_frame
	# Audio mixer also releases playback references after the players are freed.
	await create_timer(0.1).timeout
	print("World input: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)


func _mouse(button: MouseButton, pressed: bool, pos := Vector2.ZERO, shift := false, factor := 1.0) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = pos
	event.shift_pressed = shift
	event.factor = factor
	root.push_input(event, true)


func _motion(pos: Vector2, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.relative = relative
	root.push_input(event, true)


func _touch(index: int, pressed: bool, pos: Vector2, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = pos
	event.canceled = canceled
	root.push_input(event, true)


func _drag(index: int, pos: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	root.push_input(event, true)
