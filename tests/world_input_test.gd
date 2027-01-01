extends SceneTree
## Regrese skutečného vstupu přes viewport, včetně souřadnic po posunu kamery.

const Main := preload("res://scripts/main.gd")
const CheckManifest := preload("res://tests/check_manifest.gd")

var _world: Main
var _failures := 0
var _checks := 0
var _manifest := CheckManifest.new()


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


## Escape must cancel every pending press, not only the ones its
## condition happened to list: a switch/sign/signal tap, a pressed
## feature or station, and a signal placement in progress all wait in
## state set at press time and act at release. Each state is exercised
## ALONE (one at a time, so no case can pass by riding on another
## state's presence in the Escape condition): set it the way its press
## does, then Escape and release must clear it without touching the
## world or its history.
func _escape_pending_presses() -> void:
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	var before := Main.WorldStore.capture(_world)
	var depth := _world._history.size()
	var feature := Main.RailFeature.new()
	feature.kind = "cottage"
	var fuel := Main.FuelStation.new()
	var station := Main.Station.new()
	var cases: Array = [
		["pending switch", func() -> void: _world._pending_switch = feature, func() -> bool: return _world._pending_switch == null],
		["pending sign", func() -> void: _world._pending_sign = true, func() -> bool: return not _world._pending_sign],
		["pending signal tap", func() -> void: _world._pending_signal = {"uid": 424242}, func() -> bool: return _world._pending_signal.is_empty()],
		["pending signal erase", func() -> void: _world._pending_signal_erase = true, func() -> bool: return not _world._pending_signal_erase],
		["pending feature", func() -> void: _world._pending_feature = feature, func() -> bool: return _world._pending_feature == null],
		["placing signal", func() -> void: _world._placing_signal = true, func() -> bool: return not _world._placing_signal],
		["pressed station", func() -> void: _world._pressed_station = station, func() -> bool: return _world._pressed_station == null],
		["pressed house", func() -> void: _world._pressed_house = feature, func() -> bool: return _world._pressed_house == null],
		["pressed snowman", func() -> void: _world._pressed_snowman = feature, func() -> bool: return _world._pressed_snowman == null],
		["pressed garden", func() -> void: _world._pressed_garden = feature, func() -> bool: return _world._pressed_garden == null],
		["pressed fuel station", func() -> void: _world._pressed_fuel = fuel, func() -> bool: return _world._pressed_fuel == null],
		["pressed depot", func() -> void: _world._pressed_depot = feature, func() -> bool: return _world._pressed_depot == null],
	]
	for entry in cases:
		_world._clear_press()
		_world._active_index = Main.MOUSE_POINTER
		_world._press_origin = Vector2(300, 300)
		entry[1].call()
		_check(not entry[2].call(), "Precondition: %s is pending before Escape" % entry[0])
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = true
		root.push_input(key, true)
		_check(entry[2].call(), "Escape itself clears %s, before any release" % entry[0])
		_mouse(MOUSE_BUTTON_LEFT, false, Vector2(300, 300))
		_check(entry[2].call() and Main.WorldStore.capture(_world) == before and _world._history.size() == depth and _world._active_index == -1, "Escape on %s and the following release leave world, history and input unchanged" % entry[0])
	# A real press with the signal tool in progress cancels the same way.
	_world._select_tool(Main.Toolbar.Action.TRAIN_SIGNAL)
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(500, 300))
	_check(_world._placing_signal, "Signal placement begins on press")
	var key2 := InputEventKey.new()
	key2.keycode = KEY_ESCAPE
	key2.pressed = true
	root.push_input(key2, true)
	_check(not _world._placing_signal and _world._signal_preview.is_empty(), "Escape itself stops the signal placement, before any release")
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(500, 300))
	_check(not _world._placing_signal and _world._signal_preview.is_empty() and _world._active_index == -1, "Escape cancels a signal placement in progress")
	feature.free()
	fuel.free()
	station.free()


## The Chodník tool: a touch tap on a street between footpaths lays a crossing; a second finger cancels it.
func _tap_crossing_input() -> void:
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([])
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])])
	_world._walkways.replace([PackedVector2Array([Vector2(260, 360), Vector2(1020, 360)]), PackedVector2Array([Vector2(260, 440), Vector2(1020, 440)])])
	_world._select_tool(Main.Toolbar.Action.WALKWAY)
	var spot: Vector2 = _world.get_canvas_transform() * Vector2(640, 405)
	var depth: int = _world._history.size()
	_check(not _world.is_editing() and not _world.is_pointer_busy(), "No finger down: no edit and the road traffic may drive")
	_touch(0, true, spot)
	_check(not _world._walkways.preview_crossing.is_empty() and _world._walkways.paths.size() == 2, "A finger on the street shows the zebra preview and builds nothing")
	_check(_world.is_editing() and _world.is_pointer_busy(), "A finger on the street is an edit and holds the road traffic")
	_touch(1, true, spot + Vector2(120, 0))
	await process_frame
	_check(_world._walk_crossing_plan.is_empty() and _world._walkways.preview_crossing.is_empty() and _world._walkways.paths.size() == 2, "A second finger cancels the crossing preview")
	_check(_world.is_pointer_busy() and not _world.is_editing(), "Two fingers pan: the traffic waits, but saving and figures are not held as for an edit")
	_touch(1, false, spot + Vector2(120, 0))
	_touch(0, false, spot)
	await process_frame
	_check(_world._walkways.paths.size() == 2 and _world._history.size() == depth, "Lifting after the cancel adds no crossing")
	_touch(0, true, spot)
	_drag(0, spot + Vector2(4, 3))
	_touch(0, false, spot + Vector2(4, 3))
	await process_frame
	_check(_world._walkways.paths.size() == 3 and _world._walkways.crossings.roads.size() == 1 and _world._history.size() == depth + 1, "A touch tap with a small tremor lays one crossing in one undo step")
	_crossings_aliases()
	_world._select_tool(Main.Toolbar.Action.WALKWAY)
	_touch(0, true, spot + Vector2(40, 0))
	_check(_world._walkways.preview_crossing.is_empty(), "No preview where a zebra already stands close by")
	_touch(0, false, spot + Vector2(40, 0))


## The old names `crossings` on roads and footpaths are the same containers as the new
## ones, for reading, in-place changes and assignment alike.
func _crossings_aliases() -> void:
	var walks = _world._walkways
	var zebras: Dictionary = walks.pedestrian_crossings
	_check(is_same(walks.crossings, zebras) and is_same(walks.crossings.roads, zebras.roads) and zebras.roads.size() == 1, "Walkways.crossings is the very dictionary of pedestrian_crossings")
	var replacement := {"roads": [], "rails": [], "bridges": []}
	walks.crossings = replacement
	_check(is_same(walks.pedestrian_crossings, replacement), "Assigning Walkways.crossings replaces pedestrian_crossings")
	walks.crossings = zebras
	var roads = _world._roads
	var gates: Array = roads.rail_crossings
	_check(is_same(roads.crossings, gates), "Roads.crossings is the very array of rail_crossings")
	var count := gates.size()
	roads.crossings.append({})
	_check(gates.size() == count + 1 and roads.rail_crossings.size() == count + 1, "Appending through Roads.crossings changes rail_crossings in place")
	roads.crossings.pop_back()
	var other: Array = []
	roads.crossings = other
	_check(is_same(roads.rail_crossings, other), "Assigning Roads.crossings replaces rail_crossings")
	roads.crossings = gates
	_check(is_same(roads.rail_crossings, gates) and gates.size() == count and is_same(walks.pedestrian_crossings, zebras), "The test leaves both containers as it found them")


func _public_contracts_checks() -> void:
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(200, 350))
	_motion(Vector2(1100, 350), Vector2(900, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(1100, 350))
	var track: Main.Track = _world._tracks[0]
	var rail_point: Vector2 = track.to_global(track.curve.sample_baked(track.length() * 0.5))
	_check(_world._landscape.near_rail(rail_point, Main.Track.BED_HALF), "Landscape.near_rail detects a point on the railway bed")
	_check(not _world._landscape.near_rail(rail_point + Vector2(0, 500), Main.Track.BED_HALF), "Landscape.near_rail stays false far away from rails")
	var rail_segments: Array = _world._roads.rail_segments()
	var rail_buckets: Dictionary = _world._roads.rail_buckets()
	var rail_ids: Array = _world._roads.rail_segment_ids_at(rail_point)
	_check(not rail_segments.is_empty() and not rail_buckets.is_empty() and not rail_ids.is_empty() and rail_ids[0] >= 0 and rail_ids[0] < rail_segments.size(), "Roads exposes indexed rail segments and cell lookups")
	_check(_world._roads.crossing_snap(rail_point + Vector2(0, 500), 10.0).is_empty(), "Roads.crossing_snap is public and returns empty away from crossings")
	_world._walkways.replace([PackedVector2Array([Vector2(100, 100), Vector2(300, 100)])])
	_check(is_equal_approx(_world._walkways.path_length(0), 200.0) and is_equal_approx(_world._walkways.path_length(99), 0.0), "Walkways.path_length returns path length and 0 for out-of-range ids")
	var tb: Main.Toolbar = _world._toolbar
	_check(tb.ui_scale() > 0.0 and tb.panel_rect().has_area() and tb.home_rect().has_area() and tb.avoid_rects().size() >= 5 and tb.top_button_rects().size() == 4, "Toolbar exposes public layout queries")
	_check(tb.zoom_control() != null and tb.music_controls() != null and not tb.remove_hot(), "Toolbar exposes control handles and remove state")
	var station := Main.Station.new()
	_world.add_child(station)
	_check(_world._helpers.free_spot(station) != null, "StationHelpers.free_spot is public and finds a platform spot")
	station.queue_free()
	await process_frame
	_check(_world._traffic.blocks().is_empty() and is_equal_approx(_world._traffic.capsule_gap(Vector2.ZERO, 0.0, Vector2(100, 0), 0.0, 8.0, 8.0), 84.0), "RoadTraffic exposes public blocks and capsule_gap queries")


func _grid_strokes() -> void:
	var Action = Main.Toolbar.Action
	for tool in [Action.ROAD, Action.FOREST_ROAD, Action.WALKWAY]:
		_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
		_world._select_tool(tool)
		_world._toolbar.grid_enabled = true
		_mouse(MOUSE_BUTTON_LEFT, true, Vector2(240, 240))
		_world._toolbar.activate(Action.GRID_AID)
		_world._toolbar.activate(Action.GRID_AID)
		_check(_world._aid_stroke_grid and _world._aid_stroke_grid_mode == 1 and not _world._toolbar.grid_enabled and _world._toolbar.grid_mode == 0, "Grid mode stays fixed for the active gesture")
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
	# Inside a grid cell the join stays on the clean grid node where the grid line meets the road, instead of
	# sliding along the road to the finger's raw projection.
	_check(not first.is_empty() and not second.is_empty() and first[0].is_equal_approx(Vector2(720, 240)) and second[0].is_equal_approx(Vector2(720, 240)), "Raw motion along a road keeps the exact grid-node join inside a grid cell: %s then %s" % [first, second])
	var preview_end: Vector2 = _world._roads.preview[0][-1] if not _world._roads.preview.is_empty() else Vector2.ZERO
	_check(not _world._roads.preview.is_empty() and preview_end.is_equal_approx(Vector2(720, 240)), "Raw motion along a road keeps the preview endpoint on the grid node: %s" % [preview_end])
	_world._cancel_interaction()


## The finger's samples from `from` to `to`, one every `step` px, with `wiggle` px of sine across the way.
func _finger(from: Vector2, to: Vector2, step := 15.0, wiggle := 0.0) -> Array:
	var samples: Array = []
	var length := from.distance_to(to)
	var along := (to - from) / length
	var across := Vector2(-along.y, along.x)
	for i in range(1, int(length / step) + 1):
		samples.append(from + along * i * step + across * wiggle * sin(i * 0.9))
	samples.append(to)
	return samples


## Draws one stroke with the 45° grid and returns the points the tool laid down while the finger was still down.
func _diagonal_stroke(tool: int, samples: Array, mode := 2) -> PackedVector2Array:
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(tool)
	_world._toolbar.grid_mode = mode
	_world._begin_interaction(0, samples[0])
	for sample in samples.slice(1):
		if tool == Main.Toolbar.Action.WALKWAY: _world._update_walkway(sample)
		else: _world._update_road(sample)
	var points: PackedVector2Array = _world._walk_points.duplicate() if tool == Main.Toolbar.Action.WALKWAY else _world._road_points.duplicate()
	_world._cancel_interaction()
	return points


## Whether the path's end lies within a cell and a half of `goal`.
func _grid_trail_ends_at(points: PackedVector2Array, goal: Vector2) -> bool:
	return points[-1].distance_to(goal) <= 120.0 * 1.5


func _all_eight_ways(points: PackedVector2Array) -> bool:
	for i in points.size() - 1:
		var d := points[i + 1] - points[i]
		if not (absf(d.x) < 0.01 or absf(d.y) < 0.01 or absf(absf(d.x) - absf(d.y)) < 0.01): return false
	return true


func _grid_diagonals() -> void:
	var Action = Main.Toolbar.Action
	var Aids = Main.BuildingAids
	# The button cycles off, right angles, 45°, off.
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(Action.ROAD)
	var modes: Array = [_world._toolbar.grid_mode]
	for i in 3:
		_world._toolbar.activate(Action.GRID_AID)
		modes.append(_world._toolbar.grid_mode)
	_check(modes == [0, 1, 2, 0], "The Grid button cycles off, right angles, 45° and off")
	# Pure geometry: eight directions, merging, shortening, rotation.
	var line := PackedVector2Array([Vector2.ZERO])
	Aids.grid_append(line, Vector2(120, 0), 2)
	Aids.grid_append(line, Vector2(240, 0), 2)
	Aids.grid_append(line, Vector2(360, 120), 2)
	Aids.grid_append(line, Vector2(480, 240), 2)
	_check(line == PackedVector2Array([Vector2.ZERO, Vector2(240, 0), Vector2(480, 240)]), "Straight runs of cardinal and diagonal steps merge")
	Aids.grid_append(line, Vector2(360, 120), 2)
	_check(line == PackedVector2Array([Vector2.ZERO, Vector2(240, 0), Vector2(360, 120)]), "A return along a diagonal shortens it")
	var elbow := PackedVector2Array([Vector2.ZERO])
	Aids.grid_append(elbow, Vector2(240, 120), 2)
	_check(elbow == PackedVector2Array([Vector2.ZERO, Vector2(120, 0), Vector2(240, 120)]), "An off-axis target bends through a cardinal and a diagonal segment")
	var follow := PackedVector2Array([Vector2(-120, -120), Vector2.ZERO])
	Aids.grid_append(follow, Vector2(240, 120), 2)
	_check(follow == PackedVector2Array([Vector2(-120, -120), Vector2(120, 120), Vector2(240, 120)]), "The bend keeps the previous segment's direction first")
	var square := PackedVector2Array([Vector2.ZERO])
	Aids.grid_append(square, Vector2(240, 120), 1)
	_check(square == PackedVector2Array([Vector2.ZERO, Vector2(240, 0), Vector2(240, 120)]), "Right-angle mode still bends through an elbow")
	var off := PackedVector2Array([Vector2.ZERO, Vector2(120, 0)])
	Aids.grid_connect_end(off, Vector2(40, 60), 2)
	_check(off.size() >= 2 and off[-1] == Vector2(40, 60) and _all_eight_ways(off), "An off-grid connection leaves no double-back and stays eight-directional")
	_check(is_equal_approx(Aids.snap_rotation(0.3, 0), 0.3) and is_equal_approx(Aids.snap_rotation(0.9, 1), PI * 0.5) and is_equal_approx(Aids.snap_rotation(0.9, 2), PI * 0.25) and is_equal_approx(Aids.snap_rotation(0.9, true), PI * 0.5), "Rotation snaps to quarter or eighth turns")
	var trail := Aids.grid_trail_direction(PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(60, 0)]), Vector2(90, 0), 60.0)
	_check(trail.is_equal_approx(Vector2.RIGHT), "The finger trail points along the recent movement")
	# 45° strokes of every line tool.
	for tool in [Action.ROAD, Action.FOREST_ROAD, Action.WALKWAY]:
		var diagonal: PackedVector2Array = await _diagonal_stroke(tool, [Vector2(240, 240)] + _finger(Vector2(240, 240), Vector2(720, 720)))
		_check(diagonal == PackedVector2Array([Vector2(240, 240), Vector2(720, 720)]), "A 45° stroke is one straight diagonal segment: tool %d got %s" % [tool, diagonal])
		var anti: PackedVector2Array = await _diagonal_stroke(tool, [Vector2(720, 240)] + _finger(Vector2(720, 240), Vector2(240, 720)))
		_check(anti == PackedVector2Array([Vector2(720, 240), Vector2(240, 720)]), "The other diagonal works too: tool %d got %s" % [tool, anti])
	# A slow, unsteady diagonal never makes a right-angle step.
	var shaky: PackedVector2Array = await _diagonal_stroke(Action.ROAD, [Vector2(240, 240)] + _finger(Vector2(240, 240), Vector2(840, 840), 9.0, 12.0))
	_check(shaky.size() == 2 and _all_eight_ways(shaky) and absf(shaky[-1].x - shaky[-1].y) < 0.01, "An unsteady 45° stroke stays one diagonal without a right-angle step: %s" % [shaky])
	# A wavy horizontal stroke never jumps to a diagonal.
	var wave: Array = [Vector2(327.5, 412.5)]
	for phase in range(1, 29): wave.append(Vector2(327.5 + phase * 15.0, 412.5 + 30.0 * sin(phase * 0.17)))
	for tool in [Action.ROAD, Action.WALKWAY]:
		var wavy: PackedVector2Array = await _diagonal_stroke(tool, wave)
		_check(wavy.size() == 2 and wavy[0].y == 360 and wavy[-1].y == 360, "A shallow wave stays on one row with 45° steps: tool %d got %s" % [tool, wavy])
	# A turn from the diagonal into a horizontal run, and back along the diagonal.
	var turn: Array = [Vector2(240, 240)] + _finger(Vector2(240, 240), Vector2(600, 600)) + _finger(Vector2(600, 600), Vector2(960, 600))
	var bent: PackedVector2Array = await _diagonal_stroke(Action.ROAD, turn)
	_check(bent == PackedVector2Array([Vector2(240, 240), Vector2(600, 600), Vector2(960, 600)]), "A diagonal turns into a horizontal run: %s" % [bent])
	var back: Array = [Vector2(240, 240)] + _finger(Vector2(240, 240), Vector2(720, 720)) + _finger(Vector2(720, 720), Vector2(360, 360))
	var returned: PackedVector2Array = await _diagonal_stroke(Action.ROAD, back)
	_check(returned == PackedVector2Array([Vector2(240, 240), Vector2(360, 360)]), "Walking back along a diagonal shortens it: %s" % [returned])
	# A stroke that starts off the grid still reads its diagonal from the finger's own movement.
	var offgrid: PackedVector2Array = await _diagonal_stroke(Action.ROAD, [Vector2(265, 250)] + _finger(Vector2(265, 250), Vector2(745, 730)))
	_check(offgrid.size() >= 2 and _all_eight_ways(offgrid) and absf(offgrid[-1].x - offgrid[-1].y) < 60.0 and offgrid[-1].distance_to(Vector2(720, 720)) < 1.0, "An off-grid start follows the finger's diagonal: %s" % [offgrid])
	# A stroke whose start is an off-grid anchor (a joined road end) lays no stub back to the start's own node.
	for goal in [Vector2(740, 250), Vector2(740, 730), Vector2(260, 730)]:
		_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
		_world._select_tool(Action.ROAD)
		_world._toolbar.grid_mode = 2
		_world._begin_interaction(0, Vector2(240, 240))
		_world._road_points = PackedVector2Array([Vector2(260, 250)])
		_world._aid_raw_points = PackedVector2Array([Vector2(260, 250)])
		_world._update_road(Vector2(266, 254))
		_check(_world._road_points == PackedVector2Array([Vector2(260, 250)]), "A small first movement from an off-grid anchor lays nothing yet: %s" % [_world._road_points])
		for sample in _finger(Vector2(260, 250), goal): _world._update_road(sample)
		var anchored: PackedVector2Array = _world._road_points.duplicate()
		var hooked := false
		for i in anchored.size() - 2:
			if (anchored[i + 1] - anchored[i]).normalized().dot((anchored[i + 2] - anchored[i + 1]).normalized()) < 0.0: hooked = true
		_check(anchored.size() >= 2 and not hooked and anchored[0] == Vector2(260, 250) and _grid_trail_ends_at(anchored, goal), "An off-grid anchor goes on to %s without a stub back: %s" % [goal, anchored])
		_world._cancel_interaction()
	# Long smooth strokes at awkward angles: the cursor neither falls behind nor lags the finger on either axis.
	for degrees in [20.0, 25.0, 65.0, 68.0, 33.0, 80.0, 10.0]:
		var way := Vector2.from_angle(deg_to_rad(degrees))
		var from := Vector2(120, 120)
		var far := from + way * 900.0
		var long_path: PackedVector2Array = await _diagonal_stroke(Action.ROAD, [from] + _finger(from, far, 9.0))
		var gap := long_path[-1].distance_to(far) if long_path.size() >= 2 else INF
		var worst := 0.0
		for sample in _finger(from, far, 30.0):
			var near := INF
			for i in long_path.size() - 1: near = minf(near, sample.distance_to(Geometry2D.get_closest_point_to_segment(sample, long_path[i], long_path[i + 1])))
			worst = maxf(worst, near)
		_check(gap <= 120.0 * 1.2 and worst <= 120.0 * 1.2 and _all_eight_ways(long_path), "A long stroke at %.0f° keeps up with the finger: end %.0f px away, worst %.0f px off the path" % [degrees, gap, worst])
	# The aid is fixed for the stroke: right-angle strokes stay square, and a switch mid-stroke does not matter.
	var squared: PackedVector2Array = await _diagonal_stroke(Action.ROAD, [Vector2(240, 240)] + _finger(Vector2(240, 240), Vector2(720, 720)), 1)
	var axis_aligned := squared.size() >= 3
	for i in squared.size() - 1: axis_aligned = axis_aligned and (absf(squared[i + 1].x - squared[i].x) < 0.01 or absf(squared[i + 1].y - squared[i].y) < 0.01)
	_check(axis_aligned, "Right-angle strokes keep their elbows: %s" % [squared])
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._select_tool(Action.ROAD)
	_world._toolbar.grid_mode = 2
	_world._begin_interaction(0, Vector2(240, 240))
	_world._toolbar.activate(Action.GRID_AID)
	_check(_world._aid_stroke_grid_mode == 2 and _world._toolbar.grid_mode == 0, "A 45° stroke keeps its mode when the aid is switched off")
	for sample in _finger(Vector2(240, 240), Vector2(720, 720)): _world._update_road(sample)
	_check(_world._road_points == PackedVector2Array([Vector2(240, 240), Vector2(720, 720)]), "The switched-off stroke still lays its diagonal")
	_world._cancel_interaction()
	_world._toolbar.grid_mode = 1
	_world._begin_interaction(0, Vector2(240, 240))
	_world._toolbar.activate(Action.GRID_AID)
	_check(_world._aid_stroke_grid_mode == 1 and _world._toolbar.grid_mode == 2, "A right-angle stroke keeps its mode when the aid moves on to 45°")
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


## Automatic season cycling: order and intervals, pause, the PC preview
## override, and the undo boundary — an automatic switch is never an undo
## step and never rewound by undoing someone else's step.
func _season_auto_cycle() -> void:
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_check(not _world._season_auto and _world._season_auto_minutes == 10 and is_equal_approx(_world._season_auto_remaining, 600.0), "Automatic seasons start off at ten minutes")
	_check(Main.parse_season_cycle_override(PackedStringArray(["--season-cycle-seconds=8"])) == 8.0 and Main.parse_season_cycle_override(PackedStringArray()) == 0.0 and Main.parse_season_cycle_override(PackedStringArray(["--season-cycle-seconds=0"])) == 0.0 and Main.parse_season_cycle_override(PackedStringArray(["--season-cycle-seconds=abc"])) == 0.0 and Main.parse_season_cycle_override(PackedStringArray(["--season-cycle-seconds=-3"])) == 0.0 and Main.parse_season_cycle_override(PackedStringArray(["--season-cycle-seconds=8abc"])) == 0.0, "The preview override parses seconds and ignores invalid values")
	_world._set_season("spring")
	_world._set_season_auto(true)
	for season in ["summer", "autumn", "winter", "spring"]:
		_world.advance_season_cycle(600.0)
		_check(_world._season == season and is_equal_approx(_world._season_auto_remaining, 600.0), "Automatic cycle reaches " + season)
	_world.advance_season_cycle(1230.0)
	_check(_world._season == "autumn" and is_equal_approx(_world._season_auto_remaining, 570.0), "One long step crosses two seasons and keeps the leftover time")
	var depth: int = _world._history.size()
	_world.advance_season_cycle(30.0)
	_check(_world._history.size() == depth and is_equal_approx(_world._season_auto_remaining, 540.0), "Counting down inside a season adds no undo step")
	for minutes in [5, 20, 10]:
		_world._set_season_auto_minutes(minutes)
		_check(_world._season_auto_minutes == minutes and _world._season == "autumn" and is_equal_approx(_world._season_auto_remaining, float(minutes) * 60.0), "Interval %d minutes starts a full interval in the running season" % minutes)
	_world._set_weather("rain")
	depth = _world._history.size()
	_world.advance_season_cycle(600.0)
	_check(_world._season == "winter" and _world._history.size() == depth, "An automatic switch adds no undo step")
	_world.advance_season_cycle(100.0)
	_world._undo_last_track()
	_check(_world._weather == "clear" and _world._season == "winter" and _world._season_auto and is_equal_approx(_world._season_auto_remaining, 500.0), "Undoing another step keeps the automatic season and the elapsed countdown")
	_world.advance_season_cycle(600.0)
	_world._redo_last_action()
	_check(_world._weather == "rain" and _world._season == "spring" and is_equal_approx(_world._season_auto_remaining, 500.0), "Redoing another step after an automatic switch keeps that season")
	_world._set_season_auto_minutes(20)
	_world._undo_last_track()
	_check(_world._season_auto_minutes == 10 and is_equal_approx(_world._season_auto_remaining, 600.0) and _world._season == "spring", "Undoing the interval choice restores ten minutes and a full interval")
	_world._redo_last_action()
	_check(_world._season_auto_minutes == 20 and is_equal_approx(_world._season_auto_remaining, 1200.0), "Redoing the interval choice restores twenty minutes")
	_world._select_tool(Main.Toolbar.Action.TRACK)
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(200, 350))
	_motion(Vector2(900, 350), Vector2(700, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(900, 350))
	_check(_world._tracks.size() == 1, "A plain track stroke is one undoable step")
	_world.advance_season_cycle(1200.0)
	_world._undo_last_track()
	_check(_world._tracks.is_empty() and _world._season == "summer", "Undoing the stroke keeps the automatic season")
	_world.advance_season_cycle(1200.0)
	_world._redo_last_action()
	_check(_world._tracks.size() == 1 and _world._season == "autumn" and _world._season_auto_minutes == 20, "Redoing the stroke after another automatic switch keeps the running season")
	_world._set_season_auto_minutes(10)
	depth = _world._history.size()
	_world._set_season(_world._season)
	_check(not _world._season_auto and _world._history.size() == depth + 1, "Choosing the running season switches Auto off as one undo step")
	_world._undo_last_track()
	_check(_world._season_auto and _world._season == "autumn" and is_equal_approx(_world._season_auto_remaining, 600.0), "Undoing that choice brings Auto back with a full interval")
	_world._redo_last_action()
	_check(not _world._season_auto, "Redoing that choice switches Auto off again")
	_world._set_season_auto(true)
	_world._set_season("winter")
	_world._undo_last_track()
	_check(_world._season_auto and _world._season == "autumn", "Undoing a manual season restores the running season and Auto")
	_world._set_season_auto(false)
	_world.advance_season_cycle(100000.0)
	_check(_world._season == "autumn", "Switching Auto off keeps the current season and stops the countdown")
	_world._set_season_auto(true)
	_world.set_simulation_paused(true)
	_world.advance_season_cycle(100000.0)
	_check(_world._season == "autumn" and is_equal_approx(_world._season_auto_remaining, 600.0), "A paused simulation does not count down")
	_world.set_simulation_paused(false)
	_world.advance_season_cycle(600.0)
	_check(_world._season == "winter", "Resuming the simulation continues the countdown")
	_world.season_cycle_override_seconds = 8.0
	_world._set_season_auto(false)
	_world._set_season_auto(true)
	_check(_world._season_auto_minutes == 10 and is_equal_approx(_world._season_auto_remaining, 8.0), "The preview override shortens the interval without changing the saved minutes")
	_world.advance_season_cycle(8.0)
	_check(_world._season == "spring", "The preview override cycles seasons in seconds")
	_world.season_cycle_override_seconds = 0.0
	_world._set_season_auto(false)
	_world._set_season_auto(true)
	_world.set_calendar_month(12)
	_world._set_christmas(true)
	_world._set_season("winter")
	_world._set_evening(true)
	_world._set_weather("snow")
	_world._select_tool(Main.Toolbar.Action.SNOWMAN)
	_check(_world._tool == Main.Toolbar.Action.SNOWMAN and _world.christmas_active(), "Snowman tool and Christmas mode are ready in December winter")
	_world._set_season_auto(true)
	_world.advance_season_cycle(600.0)
	_check(_world._season == "spring" and _world._christmas and not _world.christmas_active() and _world._evening and _world._weather == "snow", "An automatic switch keeps weather, evening and the Christmas choice")
	_check(_world._tool == Main.Toolbar.Action.HAND, "Leaving winter drops the snowman tool back to hand")
	_world.advance_season_cycle(1800.0)
	_check(_world._season == "winter" and _world.christmas_active(), "Cycling back to December winter shows Christmas again")
	_world._set_season_auto_minutes(20)
	_world._reset_world()
	_check(_world._season == "summer" and not _world._season_auto and _world._season_auto_minutes == 10 and is_equal_approx(_world._season_auto_remaining, 600.0), "A new world resets the season cycle to off at ten minutes")
	_world._undo_last_track()
	_check(_world._season == "winter" and _world._season_auto and _world._season_auto_minutes == 20 and is_equal_approx(_world._season_auto_remaining, 1200.0), "Undoing the reset restores the running season, Auto and its interval")
	_world._redo_last_action()
	_check(_world._season == "summer" and not _world._season_auto and _world._season_auto_minutes == 10, "Redoing the reset restores the new world environment again")
	_world._set_season_auto(false)
	_world.set_calendar_month(0)


## Regression: a lost release (stolen by a GUI control, a chord, focus loss)
## must not stick the pointer state forever. A fresh press of the same
## pointer heals it, focus loss discards the pending press in the modal
## panels, and `input_state_snapshot()` reports the whole state on demand.
func _input_self_heal_checks() -> void:
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_check(_world.has_method("input_state_snapshot"), "Main exposes input_state_snapshot")
	var snap: Dictionary = _snapshot()
	for key in ["active_index", "touches", "touch_panning", "mouse_pan_buttons", "resume_pointers", "modal_open", "modals", "toolbar_picker_open", "reset_pending", "in_3d"]:
		_check(snap.has(key), "Snapshot carries " + key)
	_check(snap.get("active_index", -99) == -1 and (snap.get("touches", {1: 1}) as Dictionary).is_empty() and not snap.get("touch_panning", true) and int(snap.get("mouse_pan_buttons", -1)) == 0 and (snap.get("resume_pointers", [1]) as Array).is_empty() and not snap.get("in_3d", true), "Fresh world snapshot is clean in 2D")
	_world._open_audio_settings()
	await process_frame
	snap = _snapshot()
	_check(snap.get("modal_open", false) and (snap.get("modals", {}) as Dictionary).get("audio", false), "Snapshot reports the open audio modal")
	_world._audio_panel.close()
	snap = _snapshot()
	_check(not snap.get("modal_open", true), "Snapshot reports no modal after close")
	# Lost mouse release: a second LEFT press starts a new interaction.
	_world._select_tool(Main.Toolbar.Action.TRACK)
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(200, 350))
	_motion(Vector2(600, 350), Vector2(400, 0))
	_check(_world._drawing != null and _world._active_index == Main.MOUSE_POINTER, "Mouse stroke begins")
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(300, 500))
	_check(_world._active_index == Main.MOUSE_POINTER and _world._press_origin == Vector2(300, 500), "Second LEFT press heals a lost mouse release")
	_motion(Vector2(700, 500), Vector2(400, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(700, 500))
	_check(_world._tracks.size() == 1 and _world._active_index == -1, "Healed mouse stroke commits once and clears")
	# Lost touch release: a second press of the same finger restarts cleanly.
	_touch(0, true, Vector2(200, 600))
	_drag(0, Vector2(600, 600))
	_touch(0, true, Vector2(300, 450))
	_check(_world._active_index == 0 and _world._press_origin == Vector2(300, 450), "Second touch press heals a lost touch release")
	_drag(0, Vector2(700, 450))
	_touch(0, false, Vector2(700, 450))
	_check(_world._tracks.size() == 2 and _world._active_index == -1 and _world._touches.is_empty(), "Healed touch stroke commits once and clears")
	# A resume pointer whose release was lost must not swallow every later
	# press while the game runs again.
	_world.set_simulation_paused(true)
	_touch(3, true, Vector2(200, 350))
	_check(not _world.simulation_paused and _world._resume_pointers.has(3), "First paused touch resumes and waits for its release")
	_touch(3, true, Vector2(300, 350))
	_check(_world._resume_pointers.is_empty() and _world._active_index == 3, "Repeated press heals a stuck resume pointer")
	_drag(3, Vector2(700, 350))
	_touch(3, false, Vector2(700, 350))
	_check(_world._tracks.size() == 3 and _world._touches.is_empty(), "Stroke after the resume heal commits")
	# Audio panel: focus loss discards the pending press; a repeated press
	# of the same pointer restarts it instead of sticking.
	_world = await preload("res://tests/test_support.gd").fresh_world(self, _world, true, true)
	_world._open_audio_settings()
	await process_frame
	var audio = _world._audio_panel
	var toggle_c: Vector2 = audio.target_rect("music_toggle").get_center()
	var music_on: bool = audio._music_on()
	_mouse(MOUSE_BUTTON_LEFT, true, toggle_c)
	audio.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_mouse(MOUSE_BUTTON_LEFT, false, toggle_c)
	_check(audio._music_on() == music_on and audio._pointer == -2, "Audio release after focus loss does not toggle")
	music_on = audio._music_on()
	_mouse(MOUSE_BUTTON_LEFT, true, toggle_c)
	_motion(toggle_c + Vector2(180, 0), Vector2(180, 0))
	_mouse(MOUSE_BUTTON_LEFT, true, toggle_c)
	_check(audio._pointer == -1 and not audio._moved, "Audio repeated press restarts the stuck press")
	_mouse(MOUSE_BUTTON_LEFT, false, toggle_c)
	_check(audio._music_on() != music_on, "Audio press after the heal toggles once")
	_mouse(MOUSE_BUTTON_LEFT, true, toggle_c)
	_mouse(MOUSE_BUTTON_LEFT, false, toggle_c)
	audio.close()
	# Sky panel: same contract on pause, also for touch.
	_world._open_sky_settings()
	await process_frame
	var sky = _world._sky_panel
	var twinkle_c: Vector2 = sky.target_rect("twinkle").get_center()
	var twinkle_before: bool = _world.sky_state.twinkle_enabled
	_touch(0, true, twinkle_c)
	sky.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_touch(0, false, twinkle_c)
	_check(_world.sky_state.twinkle_enabled == twinkle_before and sky._pointer == -2, "Sky release after pause does not toggle")
	twinkle_before = _world.sky_state.twinkle_enabled
	_touch(0, true, twinkle_c)
	_drag(0, twinkle_c + Vector2(200, 0))
	_touch(0, true, twinkle_c)
	_check(sky._pointer == 0 and not sky._moved, "Sky repeated press restarts the stuck press")
	_touch(0, false, twinkle_c)
	_check(_world.sky_state.twinkle_enabled != twinkle_before, "Sky press after the heal toggles once")
	sky.press("close")
	# Update panel: pause discards the press; a repeated press heals it.
	var panel = _world._updater.panel
	panel.show_status("Test")
	await process_frame
	var close_c: Vector2 = panel._close.get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, close_c)
	panel.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_mouse(MOUSE_BUTTON_LEFT, false, close_c)
	_check(panel.opened, "Update panel release after pause does not dismiss")
	panel.show_status("Test")
	await process_frame
	_mouse(MOUSE_BUTTON_LEFT, true, close_c)
	_mouse(MOUSE_BUTTON_LEFT, true, close_c)
	_mouse(MOUSE_BUTTON_LEFT, false, close_c)
	_check(not panel.opened, "Update panel press after the heal dismisses once")
	# Review 3: a panel opened programmatically (async update offer, direct
	# open) must reset pointer state without going through a Main wrapper.
	_world._select_tool(Main.Toolbar.Action.TRACK)
	_touch(0, true, Vector2(200, 350))
	_drag(0, Vector2(500, 350))
	_check(_world._touches.has(0) and _world._active_index == 0, "Stroke running before the programmatic panel open")
	panel.show_status("Test")
	await process_frame
	_check(_world._touches.is_empty() and _world._active_index == -1, "Programmatic update panel open resets the running touch")
	_touch(0, false, Vector2(500, 350))
	panel.show_status("Test")
	await process_frame
	_mouse(MOUSE_BUTTON_LEFT, true, panel._close.get_global_rect().get_center())
	_mouse(MOUSE_BUTTON_LEFT, false, panel._close.get_global_rect().get_center())
	_check(not panel.opened, "Update panel closes again after the programmatic open")
	_world._select_tool(Main.Toolbar.Action.TRACK)
	_touch(0, true, Vector2(200, 500))
	_drag(0, Vector2(500, 500))
	_world._sky_panel.open(_world, _world._toolbar.ui_scale())
	await process_frame
	_check(_world._touches.is_empty() and _world._active_index == -1, "Direct sky open resets the running touch")
	_touch(0, false, Vector2(500, 500))
	_world._sky_panel.press("close")
	_world._select_tool(Main.Toolbar.Action.TRACK)
	_touch(0, true, Vector2(200, 600))
	_drag(0, Vector2(500, 600))
	_world._crash_reports.show_settings()
	await process_frame
	_check(_world._touches.is_empty() and _world._active_index == -1, "Crash panel open resets the running touch")
	_touch(0, false, Vector2(500, 600))
	var crash_panel = _world._crash_reports.panel
	_mouse(MOUSE_BUTTON_LEFT, true, crash_panel._close.get_global_rect().get_center())
	_mouse(MOUSE_BUTTON_LEFT, false, crash_panel._close.get_global_rect().get_center())
	_check(not crash_panel.opened, "Crash panel closes after the programmatic open")
	# Review 6: emulated mouse events are consumed by the panels (so they
	# cannot fall through to the world) but never act.
	_world._open_audio_settings()
	await process_frame
	var emulated := InputEventMouseButton.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.pressed = true
	emulated.position = toggle_c
	root.push_input(emulated, true)
	_check(root.is_input_handled() and audio._music_on() == music_on and audio._pointer == -2 and _world._active_index == -1, "Emulated press is consumed by the audio panel without acting")
	emulated.pressed = false
	root.push_input(emulated, true)
	_check(root.is_input_handled() and _world._active_index == -1, "Emulated release is consumed by the audio panel")
	audio.close()
	panel.show_status("Test")
	await process_frame
	var emulated2 := InputEventMouseButton.new()
	emulated2.device = InputEvent.DEVICE_ID_EMULATION
	emulated2.button_index = MOUSE_BUTTON_LEFT
	emulated2.pressed = true
	emulated2.position = close_c
	root.push_input(emulated2, true)
	_check(root.is_input_handled() and panel.opened and panel._pointer == -2, "Emulated press is consumed by the update panel without acting")
	emulated2.pressed = false
	root.push_input(emulated2, true)
	_check(panel.opened, "Emulated release does not dismiss the update panel")
	panel.hide_panel()


func _snapshot() -> Dictionary:
	return _world.call("input_state_snapshot") if _world.has_method("input_state_snapshot") else {}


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
	_manifest.record_suite_fixture(_world)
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
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_touch(0, true, Vector2(100, 400))
	_drag(0, Vector2(600, 400))
	_world.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_world._drawing == null and _world._tracks.size() == 2, "Focus loss cancels unfinished stroke")
	_world.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_world.set_simulation_paused(false)
	_touch(0, true, Vector2(100, 400))
	_check(_world._drawing != null, "Input works again after focus loss")
	_touch(0, false, Vector2(100, 400), true)

	await _escape_construction()
	await _escape_pending_presses()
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
	await _grid_diagonals()
	await _tap_crossing_input()
	await _input_self_heal_checks()
	await _season_auto_cycle()
	await _public_contracts_checks()
	await preload("res://tests/test_support.gd").dispose_world(self, _world)
	_manifest.finish()
	print("World input: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_manifest.record(condition, label)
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
