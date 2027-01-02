extends SceneTree
## Stavění přes skutečné události viewportu: lišta, dotyk, umístění a zpět.

const Main := preload("res://scripts/main.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const TestSupport := preload("res://tests/test_support.gd")
const CheckManifest := preload("res://tests/check_manifest.gd")
const Action := Main.Toolbar.Action
const RoadArt := preload("res://scripts/road_art.gd")
const DrawBatch := preload("res://scripts/draw_batch.gd")
const StreamsScript := preload("res://scripts/streams.gd")
const RoadNetwork := preload("res://scripts/road_network.gd")
const RoadSidewalks := preload("res://scripts/road_sidewalks.gd")
const BuildingAids := preload("res://scripts/building_aids.gd")
const Walkways := preload("res://scripts/walkways.gd")
const WalkCrossings := preload("res://scripts/walkway_crossings.gd")
const Christmas := preload("res://tests/christmas_checks.gd")

var _world: Main
var _checks := 0
var _failures := 0
var _manifest := CheckManifest.new()


## Counts engine and script errors: a script error only aborts the failing call.
class ErrorCounter extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, _error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		count += 1


func _station_tool_feature_guard() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	var pos := Vector2(321, 267)
	_world._select_tool(Action.LAMP)
	_world._begin_feature(pos)
	var lamp = _world._feature_preview
	_check(lamp != null and lamp.kind == "lamp", "Feature tool still creates a preview through _begin_feature")
	_world._finish_feature()
	_check(_world._features.has(lamp) and _world._feature_preview == null, "Feature tool still places its feature")
	_world._clear_press()
	_world._select_tool(Action.STATION)
	var before := JSON.stringify(Main.WorldStore.capture(_world))
	var previews: int = _world._preview_layer.get_child_count()
	var history: int = _world._history.size()
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	_world._begin_feature(pos)
	OS.remove_logger(errors)
	_check(errors.count == 0, "Station tool in _begin_feature raises no error")
	_check(_world._feature_preview == null and _world._feature_original == null and _world._preview_layer.get_child_count() == previews, "Station tool in _begin_feature creates no preview or feature")
	_check(JSON.stringify(Main.WorldStore.capture(_world)) == before and _world._history.size() == history and lamp.modulate == Color.WHITE, "Station tool in _begin_feature leaves the world unchanged")


func _building_aids() -> void:
	var toolbar = _world._toolbar
	_check(not toolbar.grid_enabled and not toolbar.magnet_enabled, "Building aids start off independently")
	_world._select_tool(Action.ROAD)
	await process_frame
	_check(toolbar._buttons[Action.GRID_AID].is_visible_in_tree() and not toolbar._buttons[Action.MAGNET_AID].is_visible_in_tree(), "Only supported aid appears for roads")
	var pos: Vector2 = toolbar._buttons[Action.GRID_AID].get_global_rect().get_center()
	_touch(0, true, pos)
	_touch(0, false, pos)
	_check(toolbar.grid_enabled and not toolbar.magnet_enabled and not _world._road_drawing, "Touch toggles grid without drawing")
	var points := PackedVector2Array([Vector2(120, 120)])
	_world._grid_append(points, Vector2(480, 360))
	_check(points.size() == 3 and points[1] == Vector2(480, 120), "Sparse diagonal input creates an orthogonal corner")
	_world._grid_append(points, Vector2(480, 480))
	_check(points.size() == 3 and points[-1] == Vector2(480, 480), "Straight continuation stays compact")
	var retraced := PackedVector2Array([Vector2(120, 120), Vector2(480, 120)])
	_world._grid_append(retraced, Vector2(360, 120))
	_check(retraced == PackedVector2Array([Vector2(120, 120), Vector2(360, 120)]), "Reversing along a segment trims the retraced portion")
	_world._grid_append(retraced, Vector2(120, 120))
	_check(retraced == PackedVector2Array([Vector2(120, 120)]), "Returning to previous corner removes the segment")
	_world._grid_append(retraced, Vector2(120, 360))
	_check(retraced == PackedVector2Array([Vector2(120, 120), Vector2(120, 360)]), "Drawing after a retrace keeps the new direction")
	var joining := PackedVector2Array([Vector2(120, 120), Vector2(480, 120)])
	_world._grid_connect_end(joining, Vector2(450, 155))
	_check(joining[-1] == Vector2(450, 155) and joining.size() == 3 and joining[1] == Vector2(450, 120), "Off-grid connection does not double back from rounded tip")
	toolbar.activate(Action.ROADS)
	_check(not toolbar._buttons[Action.GRID_AID].visible, "Picker hides contextual aid")
	toolbar.close_menus()
	toolbar.set_view(1)
	_check(not toolbar._buttons[Action.GRID_AID].visible, "3D view hides contextual aid")
	toolbar.set_view(0)
	toolbar.activate(Action.GRID_AID)
	_world._select_tool(Action.TRACK)


func _grid_houses() -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	for entry in [[Action.COTTAGE, Vector2(321, 267)], [Action.TOWNHOUSE, Vector2(561, 267)], [Action.FARM, Vector2(801, 267)]]:
		var action: int = entry[0]
		var raw: Vector2 = entry[1]
		_world._select_tool(action)
		_world._toolbar.grid_enabled = true
		_world._toolbar.set_tool(action)
		_check(_world._toolbar._buttons[Action.GRID_AID].visible, "Grid button appears for each house tool")
		_world._begin_feature(raw)
		var preview = _world._feature_preview
		var expected: Vector2 = _world._grid_point(raw)
		_check(preview.is_house() and preview.position == expected and is_zero_approx(preview.rotation) and _world._feature_valid, "House grid preview uses a valid node and base orientation")
		_world._finish_feature()
		_check(_world._features.has(preview) and preview.position == expected, "House commit keeps preview transform")
		_world._clear_press()
	var house = _world._features[0]
	house.rotation = 0.9
	_world._select_tool(Action.COTTAGE)
	_world._begin_feature(house.position, house)
	_world._update_feature(Vector2(350, 410))
	var moved: Transform2D = _world._feature_preview.transform
	_check(is_equal_approx(moved.get_rotation(), PI * 0.5) and moved.origin == Vector2(360, 360) and _world._feature_valid, "House move rounds to quarter turn and grid")
	_world._finish_feature()
	_check(house.transform.is_equal_approx(moved), "Moved house commits the preview transform")
	_world._clear_press()
	var handle = _world._house_rotation
	handle.select_house(house)
	var grip: Vector2 = house.position + Vector2(0, -100)
	handle.begin(grip)
	handle.finish(grip)
	_check(is_equal_approx(house.rotation, 3.0 * PI / 4.0), "Rotation handle still turns a grid-placed house by 45 degrees")
	handle.begin(grip)
	handle.finish(house.position + Vector2(0, -100).rotated(0.3))
	_check(is_equal_approx(house.rotation, 3.0 * PI / 4.0 + 0.3), "Rotation handle still allows a free angle")
	_world._select_tool(Action.FARM)
	_world._begin_feature(Vector2(385, 365))
	_check(_world._feature_preview.position == house.position and not _world._feature_valid, "Occupied node shows invalid house preview")
	var count: int = _world._features.size()
	_world._finish_feature()
	_check(_world._features.size() == count, "Occupied node cannot be committed")
	_world._clear_press()
	_world._toolbar.grid_enabled = false
	_world._select_tool(Action.FARM)
	_world._begin_feature(Vector2(385, 365))
	_check(_world._feature_preview.position == Vector2(385, 365) and _world._feature_valid, "Free placement keeps position and existing overlap behavior")
	_world._clear_press()
	_world._toolbar.grid_enabled = true
	_world._select_tool(Action.HAND)
	_world._begin_feature(house.position, house)
	_world._update_feature(Vector2(407, 419))
	_check(_world._feature_preview.position == Vector2(407, 419) and is_equal_approx(_world._feature_preview.rotation, house.rotation), "Hand move ignores grid")
	_world._clear_press()
	_world._select_tool(Action.GARDEN)
	_world._begin_feature(Vector2(905, 420))
	_check(not _world._feature_preview.is_house() and _world._feature_preview.position == _world._grid_point(Vector2(905, 420)), "Garden with Grid snaps its centre to the world grid node")
	_world._clear_press()


func _magnet_houses() -> void:
	# 1. Toolbar visibility & independence + off-grid rotated footprint overlap in Grid-only.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._select_tool(Action.COTTAGE)
	await process_frame
	var toolbar = _world._toolbar
	_check(toolbar._buttons[Action.GRID_AID].is_visible_in_tree() and toolbar._buttons[Action.MAGNET_AID].is_visible_in_tree(), "Both Grid and Magnet buttons appear for house tools")
	_check(not toolbar.grid_enabled and not toolbar.magnet_enabled, "Both aids start off")
	var mag_pos: Vector2 = toolbar._buttons[Action.MAGNET_AID].get_global_rect().get_center()
	_touch(0, true, mag_pos)
	_touch(0, false, mag_pos)
	_check(toolbar.magnet_enabled and not toolbar.grid_enabled and _world._features.is_empty(), "Touch toggles Magnet independently without placing a house")
	toolbar.activate(Action.PLACES)
	_check(not toolbar._buttons[Action.MAGNET_AID].visible, "Picker hides Magnet button")
	toolbar.close_menus()
	toolbar.set_view(1)
	_check(not toolbar._buttons[Action.MAGNET_AID].visible, "3D view hides Magnet button")
	toolbar.set_view(0)
	toolbar.activate(Action.MAGNET_AID)
	_check(not toolbar.magnet_enabled, "Magnet toggles off cleanly")
	_world._select_tool(Action.HAND)
	_check(not toolbar._buttons[Action.MAGNET_AID].visible, "Hand tool hides Magnet button in stage C")

	# Off-grid rotated house whose physical footprint clips (360, 240) without covering its centre.
	var offgrid := Main.RailFeature.new()
	offgrid.kind = "cottage"
	offgrid.position = Vector2(305, 250)
	offgrid.rotation = 0.4
	offgrid.world = _world
	_world.add_child(offgrid)
	_world._features.append(offgrid)
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = false
	_world._select_tool(Action.FARM)
	_world._begin_feature(Vector2(360, 240))
	_check(_world._feature_preview.position == Vector2(360, 240) and not _world._feature_valid, "Grid-only rejects off-grid rotated footprint overlap even when snapped centre misses existing footprint")
	_world._clear_press()
	_world._toolbar.grid_enabled = false
	_world._select_tool(Action.FARM)
	_world._begin_feature(Vector2(360, 240))
	_check(_world._feature_valid, "Both aids disabled keep legacy overlap behavior unchanged")
	_world._clear_press()

	# 2. All 4 combinations + 3 surface types (asphalt road, real forest road, walkway) + both sides + door facing.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	var asphalt := PackedVector2Array([Vector2(180, 400), Vector2(540, 400), Vector2(900, 400)])
	var forest := PackedVector2Array([Vector2(200, 160), Vector2(560, 220)])
	_world._roads.replace([asphalt, forest])
	_world._roads.add_forest(forest)
	_world._roads.refresh()
	_world._walkways.replace([PackedVector2Array([Vector2(200, 560), Vector2(880, 560)])])
	_check(_world._roads.rough_at(Vector2(380, 190)), "Fixture includes a real forest road in the road graph")

	# (grid=false, magnet=true): asphalt north & south sides, real forest road, walkway.
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = true
	_world._select_tool(Action.COTTAGE)
	_world._begin_feature(Vector2(330, 355))
	var preview = _world._feature_preview
	var expected_road_margin: float = Main.Roads.Art.WIDTH * 0.5 + Main.Toolbar.HouseArt.footprint("cottage").end.y + Main.BuildingAids.GAP
	_check(_world._feature_valid and preview.position.is_equal_approx(Vector2(330, 400.0 - expected_road_margin)), "Magnet-only snaps north of asphalt road at exact offset")
	_check(is_equal_approx(preview.rotation, 0.0) and preview.door_global().y > preview.position.y, "North-side house door (+Y) faces south toward road")
	_check(not _world._aid_magnet_snap.is_empty() and _world._aid_magnet_snap.anchor.is_equal_approx(Vector2(330, 400)), "Magnet snap records visible road-edge marker")
	var commit_xform: Transform2D = preview.transform
	_world._finish_feature()
	_check(_world._features.size() == 1 and _world._features[0].transform.is_equal_approx(commit_xform) and _world._aid_magnet_snap.is_empty(), "Commit matches preview transform and clears marker")
	_world._clear_press()

	_world._select_tool(Action.TOWNHOUSE)
	_world._begin_feature(Vector2(460, 445))
	_check(_world._feature_valid and _world._feature_preview.position.is_equal_approx(Vector2(460, 400.0 + expected_road_margin)) and is_equal_approx(absf(_world._feature_preview.rotation), PI), "Magnet snaps south side of road with door facing north")
	_world._finish_feature()
	_world._clear_press()

	_world._select_tool(Action.FARM)
	_world._begin_feature(Vector2(380, 140))
	var forest_dir := (forest[1] - forest[0]).normalized()
	var forest_normal := Vector2(-forest_dir.y, forest_dir.x)
	var forest_side := 1.0 if forest_normal.dot(Vector2(380, 140) - forest[0]) >= 0.0 else -1.0
	var door_dir := Vector2.from_angle(_world._feature_preview.rotation + PI * 0.5)
	_check(_world._feature_valid and door_dir.dot(-forest_normal * forest_side) > 0.99, "Forest road rotates farm door (+Y) toward road normal")
	_check(absf(Geometry2D.get_closest_point_to_segment(_world._feature_preview.position, forest[0], forest[1]).distance_to(_world._feature_preview.position) - expected_road_margin) < 0.1, "Forest road uses 52-wide surface offset")
	_world._finish_feature()
	_world._clear_press()

	var expected_walk_margin: float = Main.Walkways.WIDTH * 0.5 + Main.Toolbar.HouseArt.footprint("cottage").end.y + Main.BuildingAids.GAP
	_world._select_tool(Action.COTTAGE)
	_world._begin_feature(Vector2(420, 595))
	_check(_world._feature_valid and _world._feature_preview.position.is_equal_approx(Vector2(420, 560.0 + expected_walk_margin)), "Walkway uses narrower 20-wide surface offset")
	_world._clear_press()

	# (grid=true, magnet=true): regular spacing along axis, then continuous fallback on same side when regular spot is blocked.
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = true
	_world._select_tool(Action.COTTAGE)
	_world._begin_feature(Vector2(685, 355))
	# arc_offset on asphalt is 685 - 180 = 505 -> round(505/120)*120 = 480 -> x = 180 + 480 = 660.
	_check(_world._feature_valid and _world._feature_preview.position.is_equal_approx(Vector2(660, 400.0 - expected_road_margin)), "Grid+Magnet snaps at regular grid_step intervals along road axis")
	_world._clear_press()
	var blocker := Main.RailFeature.new()
	blocker.kind = "cottage"
	blocker.position = Vector2(640, 400.0 - expected_road_margin)
	blocker.world = _world
	_world.add_child(blocker)
	_world._features.append(blocker)
	_world._select_tool(Action.COTTAGE)
	_world._begin_feature(Vector2(715, 355))
	_check(_world._feature_valid and _world._feature_preview.position.is_equal_approx(Vector2(715, 400.0 - expected_road_margin)), "Grid+Magnet falls back to continuous position on same side when regular point is blocked")
	_world._clear_press()

	# 3. Segment boundary smooth switch + bend hysteresis + tangential end-overshoot rejection.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	var bent := PackedVector2Array([Vector2(200, 400), Vector2(500, 400), Vector2(500, 700)])
	_world._roads.replace([bent])
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = true
	_world._select_tool(Action.COTTAGE)
	_world._begin_feature(Vector2(470, 340))
	_check(_world._feature_valid and is_equal_approx(_world._feature_preview.rotation, 0.0), "Before corner, house aligns with first segment")
	# Right on the 45-degree outer corner bisector (500+30, 400-30), locked segment hysteresis holds seg 0 against 1px wobble.
	_world._update_feature(Vector2(530, 370))
	var at_bisector_rot: float = _world._feature_preview.rotation
	_world._update_feature(Vector2(531, 370))
	_check(is_equal_approx(_world._feature_preview.rotation, at_bisector_rot), "Bend segment hysteresis prevents 1px corner flicker")
	# Moving clearly around the corner switches smoothly to second segment on the same side.
	_world._update_feature(Vector2(560, 440))
	_check(_world._feature_valid and is_equal_approx(_world._feature_preview.rotation, PI * 0.5) and _world._feature_preview.position.is_equal_approx(Vector2(560, 440)), "Around bend, candidate switches smoothly to second segment on same side")
	# Pulling past ACQUIRE (96) within RELEASE (128) keeps lock; pulling past RELEASE (128) releases and restores base rotation.
	_world._update_feature(Vector2(612, 440))
	_check(not _world._aid_magnet_snap.is_empty() and _world._feature_preview.position.is_equal_approx(Vector2(560, 440)), "Hysteresis holds lock between acquire (96) and release (128)")
	_world._update_feature(Vector2(638, 440))
	_check(_world._aid_magnet_snap.is_empty() and _world._feature_preview.position.is_equal_approx(Vector2(638, 440)) and is_zero_approx(_world._feature_preview.rotation), "Pulling past release reach frees house and restores base orientation")
	# Far past the open start end along the tangent must not snap back onto the road.
	_world._update_feature(Vector2(130, 340))
	_check(_world._aid_magnet_snap.is_empty() and _world._feature_preview.position.is_equal_approx(Vector2(130, 340)), "Tangential overshoot past open road end does not snap")
	_world._clear_press()

	# Side hysteresis & no crossing to opposite bank when finger's side is blocked.
	_world._begin_feature(Vector2(330, 355))
	_world._update_feature(Vector2(330, 412))
	_check(_world._feature_preview.position.y < 400.0, "Small overshoot across centerline keeps locked side")
	_world._update_feature(Vector2(330, 435))
	_check(_world._feature_preview.position.y > 400.0, "Deliberate move across road switches to opposite side")
	_world._clear_press()
	var north_block := Main.RailFeature.new()
	north_block.kind = "cottage"
	north_block.position = Vector2(330, 340)
	north_block.world = _world
	_world.add_child(north_block)
	_world._features.append(north_block)
	_world._begin_feature(Vector2(330, 385))
	_check(_world._aid_magnet_snap.is_empty() and _world._feature_preview.position.y < 400.0 and not _world._feature_valid, "Blocked north side does not jump across road to free south side")
	_world._clear_press()

	# 4. Parallel road + walkway, walkway preference at comparable distance, and obstacle blocks (water, track, station).
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([PackedVector2Array([Vector2(150, 400), Vector2(1100, 400)])])
	_world._walkways.replace([
		PackedVector2Array([Vector2(150, 455), Vector2(750, 455)]),
		PackedVector2Array([Vector2(780, 265), Vector2(1060, 265)]),
	])
	_world._streams.replace([PackedVector2Array([Vector2(520, 260), Vector2(520, 520)])])
	var track := Main.Track.new()
	track.add_point(Vector2(180, 320))
	track.add_point(Vector2(420, 320))
	track.finalize()
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	var station := Main.Station.new()
	_world.add_child(station)
	station.snap_to(track, 120.0, false)
	_world._stations.append(station)
	_world._station = station
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = true
	_world._select_tool(Action.COTTAGE)

	# Between parallel road (400) and walkway (455): neither candidate is accepted (would overlap the parallel route).
	_world._begin_feature(Vector2(320, 430))
	_check(_world._aid_magnet_snap.is_empty() and not _world._feature_valid, "Tight gap between parallel road and walkway rejects invalid overlap on parallel surface")
	_world._clear_press()
	# South of parallel walkway (455): valid snap to walkway.
	_world._begin_feature(Vector2(320, 490))
	_check(_world._feature_valid and not _world._aid_magnet_snap.is_empty() and _world._aid_magnet_snap.kind == "walkway" and _world._feature_preview.position.is_equal_approx(Vector2(320, 499)), "South side of parallel walkway snaps cleanly")
	_world._clear_press()
	# Comparable distance near walkway (y=265) and road (y=400): walkway preferred even slightly farther.
	_world._begin_feature(Vector2(900, 336))
	_check(_world._feature_valid and not _world._aid_magnet_snap.is_empty() and _world._aid_magnet_snap.kind == "walkway" and _world._feature_preview.position.is_equal_approx(Vector2(900, 309)), "Walkway is preferred over road at comparable distance")
	_world._clear_press()
	# Water, track and station obstacles reject overlapping magnet candidates.
	_world._begin_feature(Vector2(520, 345))
	_check(not _world._feature_valid, "Stream across road blocks magnet house")
	_world._clear_press()
	_world._begin_feature(Vector2(240, 345))
	_check(not _world._feature_valid, "Track and station block overlapping magnet house")
	_world._clear_press()

	# 5. Real viewport drag, preview-vs-commit parity, Grid+Magnet fallback to world grid, and Undo/Redo.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([PackedVector2Array([Vector2(240, 240), Vector2(720, 240)])])
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = true
	_world._select_tool(Action.COTTAGE)
	_mouse(true, _screen(Vector2(355, 290)))
	_motion(_screen(Vector2(375, 290)))
	var dragged_preview: Transform2D = _world._feature_preview.transform
	_check(_world._feature_valid and dragged_preview.origin.is_equal_approx(Vector2(360, 300)), "Real viewport drag previews Grid+Magnet house on south side")
	_mouse(false, _screen(Vector2(375, 290)))
	_check(_world._features.size() == 1 and _world._features[0].transform.is_equal_approx(dragged_preview), "Real viewport release commits exact preview transform")
	var placed_house = _world._features[0]
	# Move existing house with COTTAGE tool + grab offset via real viewport input and undo/redo.
	_world._select_tool(Action.COTTAGE)
	_mouse(true, _screen(placed_house.position + Vector2(5, 5)))
	_motion(_screen(Vector2(485, 295)))
	var moved_xform: Transform2D = _world._feature_preview.transform
	_check(_world._feature_valid and moved_xform.origin.is_equal_approx(Vector2(480, 300)) and placed_house.transform.is_equal_approx(dragged_preview), "Moving house with house tool applies grab offset to preview without mutating original")
	_mouse(false, _screen(Vector2(485, 295)))
	_check(placed_house.transform.is_equal_approx(moved_xform), "Committed move adopts exact preview transform")
	_world._undo_last_track()
	_check(placed_house.transform.is_equal_approx(dragged_preview), "Undo restores house before magnet move")
	_world._undo_last_track()
	_check(_world._features.is_empty(), "Second undo removes magnet-placed house")
	_world._redo_last_action()
	_check(_world._features.size() == 1 and _world._features[0].transform.is_equal_approx(dragged_preview), "Redo restores magnet-placed house")
	# Fallback to world grid when out of magnet reach.
	_world._select_tool(Action.TOWNHOUSE)
	_world._begin_feature(Vector2(605, 485))
	_check(_world._feature_valid and _world._aid_magnet_snap.is_empty() and _world._feature_preview.position.is_equal_approx(Vector2(600, 480)) and is_zero_approx(_world._feature_preview.rotation), "Out of reach with Grid+Magnet falls back to valid world grid")
	_world._clear_press()


	# 6. Stationary tap on a curved road: press and release at the same point
	# must commit the ghost that was shown. The release used to re-solve with
	# the lock the press acquired and land several pixels away from it
	# (building simulation seed 730007: ghost 4.6 px from the placed cottage).
	_world = await TestSupport.fresh_world(self, _world, true, true)
	var arc := PackedVector2Array()
	var arc_angle := 130.0
	while arc_angle <= 300.0:
		arc.append(Vector2(600, 400) + Vector2.from_angle(deg_to_rad(arc_angle)) * 210.0)
		arc_angle += 6.0
	_world._roads.replace([arc])
	_world._roads.refresh()
	_world._walkways.replace([])
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = true
	_world._select_tool(Action.COTTAGE)
	var tap_pos: Vector2 = Vector2(600, 400) + Vector2.from_angle(deg_to_rad(184.0)) * 232.5
	_mouse(true, _screen(tap_pos))
	var ghost: Transform2D = _world._feature_preview.transform if _world._feature_preview != null else Transform2D.IDENTITY
	_check(_world._feature_preview != null and _world._feature_valid, "Stationary tap shows a valid magnet ghost beside the curved road")
	_mouse(false, _screen(tap_pos))
	_check(_world._features.size() == 1 and _world._features[0].transform.is_equal_approx(ghost), "Stationary tap commits the displayed ghost instead of re-solving with the acquired magnet lock")
	_world._clear_press()


	# 7. The stationary commit also revalidates the cached entrance strip:
	# a footpath drawn across it while the press is held must refuse the
	# placement instead of committing the cottage with a stale strip.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([PackedVector2Array([Vector2(150, 400), Vector2(850, 400)])])
	_world._roads.refresh()
	_world._walkways.replace([PackedVector2Array([Vector2(150, 455), Vector2(850, 455)])])
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = true
	_world._select_tool(Action.COTTAGE)
	_mouse(true, _screen(Vector2(365, 455)))
	_check(_world._feature_preview != null and _world._feature_valid and not _world._aid_entrance_walkway.is_empty(), "Stationary press shows a valid ghost with its entrance strip (precondition)")
	var strip_mid: Vector2 = _world._aid_entrance_walkway[0].lerp(_world._aid_entrance_walkway[1], 0.5)
	_world._walkways.paths.append(PackedVector2Array([strip_mid + Vector2(-30, 0), strip_mid + Vector2(30, 0)]))
	_world._walkways.refresh()
	_check(BuildingAids.entrance_walkway_path(_world, _world._feature_preview, _world._aid_magnet_snap).is_empty(), "The crossing footpath invalidates the cached entrance strip (precondition)")
	_mouse(false, _screen(Vector2(365, 455)))
	_check(_world._features.is_empty() and _world._walkways.paths.size() == 2, "Stationary release refuses the pose whose entrance strip went stale")
	_world._clear_press()


func _hand_magnet_houses() -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	root.size = Vector2i(1280, 720)
	await process_frame
	_world._roads.replace([PackedVector2Array([Vector2(180, 400), Vector2(900, 400)])])
	_world._streams.replace([PackedVector2Array([Vector2(760, 260), Vector2(760, 520)])])
	var house := Main.RailFeature.new()
	house.kind = "cottage"
	house.position = Vector2(330, 325)
	house.rotation = 0.37
	house.world = _world
	_world.add_child(house)
	_world._features.append(house)
	var start_xform := house.transform
	var toolbar = _world._toolbar

	# Choose both Grid and Magnet in Místa -> Chalupa, then switch to Hand.
	_world._select_tool(Action.COTTAGE)
	toolbar.activate(Action.GRID_AID)
	toolbar.activate(Action.MAGNET_AID)
	_check(toolbar.grid_enabled and toolbar.magnet_enabled, "House tools remember Grid and Magnet choices")
	_world._select_tool(Action.HAND)
	await process_frame
	_check(not toolbar._buttons[Action.GRID_AID].visible and not toolbar._buttons[Action.MAGNET_AID].visible, "Hand hides Grid and hides Magnet until a house drag starts")

	# 1. Press and tap on uninhabited house near road: never moves/rotates or records history.
	_touch(0, true, _screen(house.position + Vector2(8, 6)))
	_check(_world._feature_preview != null and _world._feature_preview.transform.is_equal_approx(start_xform), "Press on uninhabited house keeps exact original transform")
	_check(_world._aid_magnet_snap.is_empty() and not toolbar._buttons[Action.MAGNET_AID].visible, "Press does not snap or reveal Magnet before real drag")
	_touch(0, false, _screen(house.position + Vector2(10, 8)))
	_check(house.transform.is_equal_approx(start_xform) and _world._history.is_empty() and house.modulate == Color.WHITE, "Tap on uninhabited house leaves transform, modulate and history unchanged")
	_world._house_rotation.clear_selection()

	# 2. Pause guard: touch during pause resumes simulation without moving house or toggling Magnet.
	_world.set_simulation_paused(true)
	_touch(0, true, _screen(house.position))
	_touch(0, false, _screen(house.position))
	_check(not _world.simulation_paused and _world._feature_preview == null and house.transform.is_equal_approx(start_xform), "Tap during pause only resumes game")

	# 3. Inhabited house: tap releases resident, drag past TAP_SLOP moves with grab offset & Magnet (ignoring Grid).
	var person := Main.Cargo.new()
	person.character_kind = "person"
	person.play_slot = "home"
	person.home = house
	person.visible = false
	house.add_child(person)
	_world._cargo.append(person)
	_touch(0, true, _screen(house.position))
	_touch(0, false, _screen(house.position))
	_check(house.resident() == null and house.transform.is_equal_approx(start_xform), "Tap on inhabited house releases resident without moving house")
	_world._undo_last_track()
	_check(house.resident() == person, "Undo restores resident indoors")
	_world._history.clear()
	_world._redo_stack.clear()

	# Drag inhabited house from grab offset (10, -8) past TAP_SLOP.
	var grab := Vector2(10, -8)
	_touch(0, true, _screen(house.position + grab))
	_check(_world._pressed_house == house and not toolbar._buttons[Action.MAGNET_AID].visible, "Press on inhabited house waits for drag slop")
	_touch_drag(0, _screen(Vector2(455, 355))) # raw = (445, 363), off-grid X=445
	_check(_world._feature_preview != null and toolbar._buttons[Action.MAGNET_AID].is_visible_in_tree() and not toolbar._buttons[Action.GRID_AID].visible, "Real drag reveals Magnet only while Grid stays hidden in Hand")
	var expected_y: float = 400.0 - (Main.Roads.Art.WIDTH * 0.5 + Main.Toolbar.HouseArt.footprint("cottage").end.y + Main.BuildingAids.GAP)
	_check(_world._feature_preview.position.is_equal_approx(Vector2(445, expected_y)) and is_zero_approx(_world._feature_preview.rotation), "Hand drag snaps continuously (ignoring Grid) with grab offset and rotates door to road")
	_check(not _world._aid_magnet_snap.is_empty(), "Hand drag shows magnet edge marker")

	# Out of magnet reach restores original rotation while preserving grab offset.
	_touch_drag(0, _screen(Vector2(445, 220)))
	_check(_world._aid_magnet_snap.is_empty() and _world._feature_preview.position.is_equal_approx(Vector2(435, 228)) and is_equal_approx(_world._feature_preview.rotation, 0.37), "Leaving reach restores original house angle and keeps grab offset")

	# Back into reach, compare preview vs committed transform, and Undo/Redo.
	_touch_drag(0, _screen(Vector2(600, 350)))
	var preview_xform: Transform2D = _world._feature_preview.transform
	_check(_world._feature_valid and preview_xform.origin.is_equal_approx(Vector2(590, expected_y)) and is_zero_approx(preview_xform.get_rotation()), "Re-entering reach snaps to continuous position before commit")
	_touch(0, false, _screen(Vector2(600, 350)))
	_check(house.transform.is_equal_approx(preview_xform) and house.modulate == Color.WHITE and not toolbar._buttons[Action.MAGNET_AID].visible, "Release commits exact preview transform and hides Magnet")
	_world._undo_last_track()
	_check(house.transform.is_equal_approx(start_xform), "Undo restores house before Hand magnet move")
	_world._redo_last_action()
	_check(house.transform.is_equal_approx(preview_xform), "Redo restores Hand magnet move")

	# 4. Isolated second touch on Magnet button toggles ON/OFF without canceling hold or zooming/panning; second touch elsewhere cancels.
	_touch(0, true, _screen(house.position))
	_touch_drag(0, _screen(Vector2(450, 350)))
	var mag_btn: Vector2 = _button_center(Action.MAGNET_AID)
	var cam_pos_before: Vector2 = _world._camera.position
	var cam_zoom_before: float = _world._camera.zoom.x
	_check(not _world._aid_magnet_snap.is_empty(), "Magnet marker is visible before the second-touch toggle")
	# Let redraws queued by the drag finish first, so only the toggle's own redraw is counted.
	await process_frame
	var hint_draws := [0]
	var count_hint := func(): hint_draws[0] += 1
	_world._snap_hints.draw.connect(count_hint)
	_touch(1, true, mag_btn)
	_touch(1, false, mag_btn)
	await process_frame
	_world._snap_hints.draw.disconnect(count_hint)
	_check(hint_draws[0] > 0, "Toggling Magnet off with the marker showing redraws the hint layer")
	_check(not toolbar.magnet_enabled and _world._feature_preview != null and not _world._touch_panning, "Second touch on Magnet toggles it off without canceling carry or starting pinch")
	_check(_world._camera.position.is_equal_approx(cam_pos_before) and is_equal_approx(_world._camera.zoom.x, cam_zoom_before), "Second touch on Magnet leaves camera unchanged")
	_check(_world._aid_magnet_snap.is_empty() and _world._feature_preview.position.is_equal_approx(Vector2(450, 350)) and is_equal_approx(_world._feature_preview.rotation, 0.0), "Toggling Magnet off mid-drag restores base orientation and free position")
	_touch(1, true, mag_btn)
	_touch(1, false, mag_btn)
	_check(toolbar.magnet_enabled and not _world._aid_magnet_snap.is_empty() and _world._feature_preview.position.is_equal_approx(Vector2(450, expected_y)), "Toggling Magnet back on mid-drag immediately re-acquires road")
	# Second touch elsewhere on meadow cancels carry and starts touch panning.
	_touch(1, true, _screen(Vector2(200, 200)))
	_check(_world._feature_preview == null and house.modulate == Color.WHITE and house.transform.is_equal_approx(preview_xform) and not toolbar._buttons[Action.MAGNET_AID].visible, "Second touch outside Magnet cancels carry and restores original appearance")
	_touch(1, false, _screen(Vector2(200, 200)))
	_touch(0, false, _screen(Vector2(450, 350)))

	# 5. Escape, view mode switch, invalid release, trash bin, and non-house object (garden).
	_touch(0, true, _screen(house.position))
	_touch_drag(0, _screen(Vector2(450, 350)))
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc, true)
	_check(_world._feature_preview == null and house.modulate == Color.WHITE and not toolbar._buttons[Action.MAGNET_AID].visible, "Escape cancels Hand magnet carry and restores original appearance")
	_touch(0, false, _screen(Vector2(450, 350)))

	_touch(0, true, _screen(house.position))
	_touch_drag(0, _screen(Vector2(450, 350)))
	_world.set_view_mode(1)
	_check(_world._feature_preview == null and house.modulate == Color.WHITE and not toolbar._buttons[Action.MAGNET_AID].visible, "3D view transition cancels Hand magnet carry")
	while _world.view_mode != null and _world.view_mode.preparing:
		await process_frame
	_world.set_view_mode(0)
	for i in 4:
		await process_frame
	_touch(0, false, _screen(Vector2(450, 350)))

	# Invalid release over stream leaves original transform and history unchanged.
	var depth_before: int = _world._history.size()
	_touch(0, true, _screen(house.position))
	_touch_drag(0, _screen(Vector2(760, 350)))
	_check(_world._feature_preview != null and not _world._feature_valid, "Dragging onto stream shows invalid preview")
	_touch(0, false, _screen(Vector2(760, 350)))
	_check(house.transform.is_equal_approx(preview_xform) and house.modulate == Color.WHITE and _world._history.size() == depth_before, "Invalid release leaves house and history unchanged")

	# Garden in Hand reveals Magnet after a real drag; with Magnet off it follows the pointer without a snap.
	var garden := Main.Garden.new()
	garden.position = Vector2(330, 520)
	garden.world = _world
	_world.add_child(garden)
	_world._features.append(garden)
	var magnet_before: bool = toolbar.magnet_enabled
	toolbar.magnet_enabled = false
	_touch(0, true, _screen(garden.position))
	_check(not toolbar._buttons[Action.MAGNET_AID].visible, "Garden press in Hand waits for drag before revealing Magnet")
	_touch_drag(0, _screen(Vector2(360, 445)))
	_check(toolbar._buttons[Action.MAGNET_AID].is_visible_in_tree() and _world._aid_magnet_snap.is_empty() and _world._feature_preview.position.is_equal_approx(Vector2(360, 445)), "Garden in Hand reveals Magnet after drag and follows the pointer while Magnet is off")
	_touch(0, false, _screen(Vector2(360, 445)))
	toolbar.magnet_enabled = magnet_before

	# WorldStore save/load roundtrip preserves assisted geometry without storing aid toggles.
	var snapshot := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(snapshot) and not snapshot.has("grid_enabled") and not snapshot.has("magnet_enabled"), "WorldStore snapshot validates without storing aid toggle state")
	_world = await TestSupport.fresh_world(self, _world, true, true)
	Main.WorldStore.restore(_world, snapshot)
	_check(_world._features.size() == 2 and _world._features[0].transform.is_equal_approx(preview_xform) and Main.WorldStore.capture(_world).features == snapshot.features, "WorldStore roundtrip preserves Hand magnet-moved house geometry")

	# Trash bin still deletes a house carried in Hand, and Undo restores it.
	_world._select_tool(Action.HAND)
	house = _world._features[0]
	_touch(0, true, _screen(house.position))
	_touch_drag(0, _screen(Vector2(450, 350)))
	var trash: Vector2 = _world._toolbar._remove.get_global_rect().get_center()
	_touch_drag(0, trash)
	_touch(0, false, trash)
	_check(_world._features.size() == 1 and not _world._features.has(house), "Trash bin removes carried house in Hand")
	_world._undo_last_track()
	_check(_world._features.size() == 2, "Undo restores trashed house")


## Drags the selected building's rotation handle by `angle` through the
## real press path (which captures the history frame).
func _drag_rotate(tower: Node2D, angle: float) -> void:
	var handle = _world._house_rotation
	var grip: Vector2 = handle.handle_position()
	var target: Vector2 = tower.position + (grip - tower.position).rotated(angle)
	_touch(0, true, _screen(grip))
	_touch_drag(0, _screen(target))
	_touch(0, false, _screen(target))


## Taps the rotation handle: one eighth turn.
func _tap_rotate() -> void:
	var grip: Vector2 = _world._house_rotation.handle_position()
	_touch(0, true, _screen(grip))
	_touch(0, false, _screen(grip))


func _observatory() -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_check(Main.Toolbar.FEATURE_ACTIONS.get(Action.OBSERVATORY) == "observatory", "Observatory action maps to the observatory kind")
	_world._select_tool(Action.OBSERVATORY)
	await process_frame
	var toolbar = _world._toolbar
	_check(toolbar._buttons[Action.GRID_AID].is_visible_in_tree() and toolbar._buttons[Action.MAGNET_AID].is_visible_in_tree(), "Both Grid and Magnet buttons appear for the observatory tool")
	# Free placement on the meadow through the ordinary feature path.
	_world._begin_feature(Vector2(400, 300))
	_world._update_feature(Vector2(400, 300))
	var preview = _world._feature_preview
	_check(preview != null and preview.kind == "observatory" and _world._feature_valid, "Observatory preview is valid on free meadow")
	_world._finish_feature()
	var obs: Node2D = _world._features[-1] if not _world._features.is_empty() else null
	_check(obs != null and obs.kind == "observatory" and _world._feature_preview == null, "Observatory finishes placement like other buildings")
	if obs != null:
		var obstacle_entry: Array = []
		for entry in _world._walks._build_obstacles():
			if entry[0] == obs: obstacle_entry = entry
		_check(obstacle_entry.size() == 5 and obstacle_entry[1] == obs.placement_footprint(), "Figures route around the tower's ground footprint, not its artwork bounds")
	if obs == null: return
	_world._cancel_feature()
	# Collisions: roads, rails, water, footpaths and other buildings refuse it.
	_world._roads.replace([PackedVector2Array([Vector2(150, 520), Vector2(1050, 520)])])
	_world._streams.replace([PackedVector2Array([Vector2(700, 180), Vector2(700, 480)])])
	_world._walkways.replace([PackedVector2Array([Vector2(150, 640), Vector2(1050, 640)])])
	var rail := Main.Track.new()
	rail.add_point(Vector2(150, 180))
	rail.add_point(Vector2(1050, 180))
	rail.finalize()
	_world._track_layer.add_child(rail)
	_world._tracks.append(rail)
	var cottage := Main.RailFeature.new()
	cottage.kind = "cottage"
	cottage.world = _world
	cottage.position = Vector2(950, 320)
	_world.add_child(cottage)
	_world._features.append(cottage)
	for spot in [Vector2(400, 520), Vector2(400, 180), Vector2(700, 320), Vector2(400, 640), Vector2(950, 320), Vector2(400, 300)]:
		var probe := Main.Observatory.new()
		probe.world = _world
		probe.position = spot
		_check(not probe.can_place(), "Observatory placement refused at %s" % str(spot))
		probe.free()
	# Move by Hand to a new free spot.
	_world._select_tool(Action.HAND)
	_world._begin_feature(obs.position, obs)
	_world._update_feature(Vector2(420, 360))
	_world._finish_feature()
	_check(obs.position.is_equal_approx(Vector2(420, 360)) and _world._features.count(obs) == 1, "Hand moves the observatory")
	# The dome is live state: it slides, turns only at night and stops on pause.
	obs.set_dome_open(1.0)
	obs.step(0.1)
	_check(obs.dome_open > 0.0 and obs.dome_open < 1.0, "Dome shutter slides slowly toward open")
	obs.step(2.0)
	_check(is_equal_approx(obs.dome_open, 1.0), "Dome reaches fully open")
	var turn_day: float = obs.dome_turn
	obs.step(30.0)
	_check(is_equal_approx(obs.dome_turn, turn_day), "Dome does not turn by day")
	_world._set_day_phase("night")
	obs.step(10.0)
	_check(not is_equal_approx(obs.dome_turn, turn_day), "Dome turns very slowly at night")
	_world._set_day_phase("day")
	_world.set_simulation_paused(true)
	var turn_paused: float = obs.dome_turn
	obs.set_dome_open(0.0)
	obs.step(5.0)
	_check(is_equal_approx(obs.dome_open, 1.0) and is_equal_approx(obs.dome_turn, turn_paused), "Pause freezes the dome shutter and turn")
	_world.set_simulation_paused(false)
	# Through the real placement path and the frame loop (no direct step):
	# the promoted preview node's processing must run, or the dome would
	# stay still until a reload.
	_world._set_day_phase("night")
	var turn_before_frames: float = obs.dome_turn
	for i in 90: await process_frame
	_check(obs.dome_turn > turn_before_frames + 0.005, "A placed observatory's dome turns at night through the frame loop")
	_world._set_day_phase("day")
	# Live dome state never enters the 3D rebuild signature.
	var signature_before: Array = WorldView.signature(_world.world_state.read_geometry(), _world.world_state.read_crossings())
	obs.set_dome_open(0.0)
	obs.step(5.0)
	_world._set_day_phase("night")
	obs.step(30.0)
	_world._set_day_phase("day")
	_check(WorldView.signature(_world.world_state.read_geometry(), _world.world_state.read_crossings()) == signature_before, "Dome opening and turning do not change the 3D rebuild signature")
	_check(is_equal_approx(obs.dome_open, 0.0), "Dome closes again")
	# Strokes through standing buildings, measured against the cottage:
	# houses have no footprint gate for manual footpaths or track strokes,
	# so the tower matches them there; only the rail-overlap gate (the
	# plot features' blocks_segment) refuses the tower, like a garden.
	var walks_before: int = _world._walkways.paths.size()
	_world._select_tool(Action.WALKWAY)
	_trace([Vector2(860, 320), Vector2(1040, 320)])
	_check(_world._walkways.paths.size() == walks_before + 1, "A manual footpath may cross a cottage (houses have no footprint gate)")
	var tracks_before: int = _world._tracks.size()
	_world._select_tool(Action.TRACK)
	_trace([Vector2(860, 320), Vector2(1040, 320)])
	_check(_world._tracks.size() == tracks_before + 1, "A track stroke may cross a cottage (houses have no blocks_segment gate)")
	_world._select_tool(Action.WALKWAY)
	_trace([Vector2(330, 360), Vector2(510, 360)])
	_check(_world._walkways.paths.size() == walks_before + 2, "A manual footpath may cross the observatory like a house")
	var tracks_before_obs: int = _world._tracks.size()
	_world._select_tool(Action.TRACK)
	_trace([Vector2(330, 360), Vector2(510, 360)])
	_check(_world._tracks.size() == tracks_before_obs, "A track stroke may not cross the observatory")
	_check(_world._roads.rail_overlaps(PackedVector2Array([Vector2(330, 360), Vector2(510, 360)])), "Rails may not cross the standing observatory")
	# Erase like other buildings: carry it to the trash bin in Hand, then Undo and Redo.
	_world._select_tool(Action.HAND)
	_touch(0, true, _screen(obs.position))
	_touch_drag(0, _screen(Vector2(450, 350)))
	var trash: Vector2 = _world._toolbar._remove.get_global_rect().get_center()
	_touch_drag(0, trash)
	_touch(0, false, trash)
	_check(not _world._features.has(obs), "Trash bin removes the carried observatory")
	await _click_tool(Action.UNDO)
	_check(_world._features.has(obs) and obs.position.is_equal_approx(Vector2(420, 360)), "Undo restores the erased observatory where it stood")
	await _click_tool(Action.REDO)
	_check(not _world._features.has(obs), "Redo erases the observatory again")
	# The toolbar label is translated.
	TranslationServer.set_locale("en")
	_check(tr("Hvězdárna") == "Observatory", "Observatory label translates to English")
	TranslationServer.set_locale("cs")
	_check(tr("Hvězdárna") == "Hvězdárna", "Observatory label stays Czech in Czech")
	# No tapped crossing through a standing tower, like through a house.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])])
	_world._walkways.replace([PackedVector2Array([Vector2(560, 315), Vector2(720, 315)]), PackedVector2Array([Vector2(560, 485), Vector2(720, 485)])])
	var blocker := Main.Observatory.new()
	blocker.world = _world
	blocker.position = Vector2(640, 340)
	_world.add_child(blocker)
	_world._features.append(blocker)
	_check(WalkCrossings.plan_auto_crossing(_world, Vector2(640, 400)).is_empty(), "No tapped crossing through the observatory")
	_world._features.erase(blocker)
	_check(not WalkCrossings.plan_auto_crossing(_world, Vector2(640, 400)).is_empty(), "The crossing appears once the observatory is gone")
	# Magnet placement lays the entrance footpath, and the rotation handle
	# turns the tower past its own entrance in one history step, like a house.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	await process_frame
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = true
	_drag_place(Action.OBSERVATORY, Vector2(330, 340))
	var tower: Node2D = _world._features[-1] if not _world._features.is_empty() else null
	_check(tower != null and tower.kind == "observatory" and _world._walkways.paths.size() == 2, "Magnet observatory on a footpath lays its entrance footpath with the tower")
	if tower != null:
		_check(tower.can_place(), "The tower's own entrance footpath does not block its placement")
		var handle = _world._house_rotation
		handle.select_house(tower)
		var before_rotation: float = tower.rotation
		var history_before: int = _world._history.size()
		# Small turns both ways, then eighth-turn taps in a row: the entrance
		# path captured at turn start must survive every live-rotated step.
		_drag_rotate(tower, deg_to_rad(5.0))
		_check(absf(angle_difference(tower.rotation, before_rotation + deg_to_rad(5.0))) < 0.03, "A 5 degree turn works past the tower's own entrance footpath")
		_drag_rotate(tower, deg_to_rad(-5.0))
		_check(absf(angle_difference(tower.rotation, before_rotation)) < 0.03 and tower.can_place(), "A 5 degree turn back works past the entrance footpath")
		_drag_rotate(tower, deg_to_rad(10.0))
		_check(absf(angle_difference(tower.rotation, before_rotation + deg_to_rad(10.0))) < 0.03, "A 10 degree turn works past the entrance footpath")
		_drag_rotate(tower, deg_to_rad(-10.0))
		_check(absf(angle_difference(tower.rotation, before_rotation)) < 0.03 and tower.can_place(), "A 10 degree turn back works past the entrance footpath")
		_tap_rotate()
		_tap_rotate()
		_check(absf(angle_difference(tower.rotation, before_rotation + PI / 2.0)) < 0.03, "Two eighth-turn taps in a row work past the entrance footpath")
		_check(_world._history.size() == history_before + 6, "Each finished turn is one history step like a house")
		# A cancelled drag restores the heading and adds no history step.
		var grip_now: Vector2 = handle.handle_position()
		_touch(0, true, _screen(grip_now))
		_touch_drag(0, _screen(tower.position + (grip_now - tower.position).rotated(deg_to_rad(10.0))))
		_world._house_rotation.cancel()
		_touch(0, false, _screen(tower.position + Vector2(0, -120).rotated(deg_to_rad(10.0))))
		_check(absf(angle_difference(tower.rotation, before_rotation + PI / 2.0)) < 0.03, "Cancelling a turn restores the heading")
		_check(_world._history.size() == history_before + 6, "A cancelled turn adds no history step")
		await _click_tool(Action.UNDO)
		_check(absf(angle_difference(tower.rotation, before_rotation + PI / 4.0)) < 0.03, "Undo restores the pre-tap heading")
		await _click_tool(Action.REDO)
		_check(absf(angle_difference(tower.rotation, before_rotation + PI / 2.0)) < 0.03, "Redo rotates the observatory again")
	await _observatory_turns()


## A Magnet tower facing the footpath y = 400, with its own entrance footpath, selected for turning.
func _turning_tower() -> Node2D:
	await _walkway_world()
	_drag_place(Action.OBSERVATORY, Vector2(330, 340))
	var tower: Node2D = _world._features[-1]
	_world._house_rotation.select_house(tower)
	return tower


func _turned(tower: Node2D, from: float, angle: float) -> bool:
	return absf(angle_difference(tower.rotation, from + angle)) < 0.03


func _carry(tower: Node2D, to: Vector2, magnet := false) -> void:
	_world._select_tool(Action.HAND)
	_world._toolbar.magnet_enabled = magnet
	_world._begin_feature(tower.position, tower)
	_world._update_feature(to)
	_world._finish_feature()


## A footpath drawn by hand near the tower is never removed or taken for its entrance.
func _observatory_hand_drawn_paths() -> void:
	for side in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP]:
		var tower := await _turning_tower()
		var drawn := PackedVector2Array([tower.position + side * 31.0, tower.position + side * 61.0])
		_world._walkways.replace(_world._walkways.paths + [drawn])
		var start: float = tower.rotation
		for degrees in [45.0, 90.0, -90.0, 180.0]:
			_world._house_rotation.select_house(tower)
			_drag_rotate(tower, deg_to_rad(degrees))
			_check(_turned(tower, start, 0.0) and drawn in _world._walkways.paths, "The tower does not turn over a short footpath drawn at its %s" % str(side))
		_carry(tower, Vector2(600, 200))
		_check(tower.position.is_equal_approx(Vector2(600, 200)) and drawn in _world._walkways.paths, "Carrying the tower keeps the footpath drawn at its %s" % str(side))
	# A turned tower can be carried a short way, still over its old entrance, which stays as a turned house's does.
	for magnet in [false, true]:
		var turned := await _turning_tower()
		_drag_rotate(turned, deg_to_rad(45.0))
		var laid: Array = _world._walkways.paths.duplicate(true)
		var from: Vector2 = turned.position
		_carry(turned, from + Vector2(30, 0), magnet)
		_check(absf(turned.position.x - from.x - 30.0) < 1.0 and absf(turned.position.y - from.y) < 1.0 and _world._walkways.paths.slice(0, 2) == laid, "A turned tower is carried a short way and leaves its old entrance footpath (magnet %s)" % str(magnet))


## Only the tower's own entrance footpath is exempt while the rotation handle turns it.
func _observatory_turns() -> void:
	var tower := await _turning_tower()
	var start: float = tower.rotation
	var laid: Array = _world._walkways.paths.duplicate(true)
	_check(laid.size() == 2 and BuildingAids.own_entrance_paths(_world, tower).keys() == [1], "The Magnet tower owns exactly its entrance footpath")
	for degrees in [5.0, 10.0, 45.0, 180.0]:
		for side in [1.0, -1.0]:
			var angle: float = deg_to_rad(degrees * side)
			var history: int = _world._history.size()
			_drag_rotate(tower, angle)
			_check(_turned(tower, start, angle) and tower.can_place(), "The tower turns by %d degrees past its own entrance footpath" % int(degrees * side))
			_check(_world._history.size() == history + 1 and _world._walkways.paths == laid, "A turn by %d degrees is one step and leaves the entrance footpath like a house" % int(degrees * side))
			_drag_rotate(tower, -angle)
			_check(_turned(tower, start, 0.0), "The tower turns back by %d degrees" % int(degrees * side))
	# Every heading in a row, each from the previous one.
	for i in 24:
		_drag_rotate(tower, deg_to_rad(15.0))
		_check(_turned(tower, start, deg_to_rad(15.0 * (i + 1))), "Turn %d of 24 in a row works" % (i + 1))
	_tap_rotate()
	_drag_rotate(tower, deg_to_rad(20.0))
	_check(_turned(tower, start, deg_to_rad(65.0)), "A tap and a drag in a row work")
	await _click_tool(Action.UNDO)
	_check(_turned(tower, start, deg_to_rad(45.0)) and _world._walkways.paths == laid, "One Undo takes back one turn")
	_world._select_tool(Action.HAND)
	_world._house_rotation.select_house(tower)
	_drag_rotate(tower, deg_to_rad(10.0))
	_check(_turned(tower, start, deg_to_rad(55.0)), "The tower turns on after Undo")
	await _click_tool(Action.UNDO)
	await _click_tool(Action.REDO)
	_check(_turned(tower, start, deg_to_rad(55.0)), "Redo restores the turn")
	_world._select_tool(Action.HAND)
	_world._house_rotation.select_house(tower)
	_drag_rotate(tower, deg_to_rad(-10.0))
	_check(_turned(tower, start, deg_to_rad(45.0)), "The tower turns on after Redo")
	# Cancel restores the heading, the footpaths, the colour and the history.
	var history: int = _world._history.size()
	var handle = _world._house_rotation
	var grip: Vector2 = handle.handle_position()
	_touch(0, true, _screen(grip))
	_touch_drag(0, _screen(tower.position + (grip - tower.position).rotated(deg_to_rad(30.0))))
	_check(_turned(tower, start, deg_to_rad(75.0)), "The tower follows the drag before the cancel (precondition)")
	handle.cancel()
	_touch(0, false, _screen(grip))
	_check(_turned(tower, start, deg_to_rad(45.0)) and tower.modulate == Color.WHITE and handle.entrance_skip_paths().is_empty(), "Cancel restores the tower")
	_check(_world._history.size() == history and _world._walkways.paths == laid, "Cancel leaves history and footpaths alone")
	# A saved and loaded world has the turned tower, whose door no longer meets its footpath.
	await _walkway_world_from(JSON.parse_string(Main.WorldStore.encode(Main.WorldStore.capture(_world))))
	tower = _world._features[-1]
	_world._select_tool(Action.HAND)
	_world._house_rotation.select_house(tower)
	_check(_turned(tower, start, deg_to_rad(45.0)) and BuildingAids.unblocking_entrance_paths(_world, tower).keys() == [1], "A loaded turned tower still knows its entrance footpath")
	_drag_rotate(tower, deg_to_rad(10.0))
	_check(_turned(tower, start, deg_to_rad(55.0)), "A loaded tower turns past its entrance footpath")
	# The Hand takes the turned tower along the footpath: like a turned house it leaves the old entrance and gets a new one.
	_world._toolbar.magnet_enabled = true
	_touch(0, true, _screen(tower.position))
	_touch_drag(0, _screen(Vector2(560, 340)))
	_touch(0, false, _screen(Vector2(560, 340)))
	_check(tower.position.distance_to(Vector2(560, 321.5)) < 2.0 and _world._walkways.paths.size() == 3 and _world._walkways.paths.slice(0, 2) == laid and BuildingAids.own_entrance_paths(_world, tower).keys() == [2], "A carried turned tower leaves its old entrance footpath and gets a new one")
	_world._house_rotation.select_house(tower)
	var carried: float = tower.rotation
	_drag_rotate(tower, deg_to_rad(45.0))
	_check(_turned(tower, carried, deg_to_rad(45.0)), "A carried tower turns past its new entrance footpath")
	# Unrelated footpaths: across the side and behind the tower, and a short one that starts under it.
	for case in [
		["beside", Vector2(58, -60), Vector2(58, 50), -90.0],
		["beside", Vector2(-58, -60), Vector2(-58, 50), 90.0],
		["behind", Vector2(-90, -40), Vector2(90, -40), 180.0],
		["short behind", Vector2(0, -40), Vector2(0, -80), 180.0]]:
		tower = await _turning_tower()
		start = tower.rotation
		_world._walkways.replace(_world._walkways.paths + [PackedVector2Array([tower.position + case[1], tower.position + case[2]])])
		_check(tower.can_place(), "The footpath %s is clear of the tower as placed (precondition)" % case[0])
		history = _world._history.size()
		_drag_rotate(tower, deg_to_rad(case[3]))
		_check(_turned(tower, start, 0.0) and _world._history.size() == history and tower.modulate == Color.WHITE, "An unrelated footpath %s the tower refuses the turn" % case[0])
		_drag_rotate(tower, deg_to_rad(-5.0 * signf(case[3])))
		_check(_turned(tower, start, deg_to_rad(-5.0 * signf(case[3]))), "A turn clear of the footpath %s still works" % case[0])
	await _observatory_hand_drawn_paths()
	# Houses keep turning over any footpath, and their turned door no longer owns the entrance footpath.
	await _walkway_world()
	_drag_place(Action.COTTAGE, Vector2(330, 340))
	var house: Node2D = _world._features[-1]
	start = house.rotation
	laid = _world._walkways.paths.duplicate(true)
	_world._house_rotation.select_house(house)
	_drag_rotate(house, deg_to_rad(45.0))
	_check(laid.size() == 2 and _turned(house, start, deg_to_rad(45.0)) and _world._walkways.paths == laid and BuildingAids.own_entrance_paths(_world, house).is_empty(), "A turned house leaves its entrance footpath in place")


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
	await process_frame
	_manifest.record_suite_fixture(_world)
	_check(_world._tool == Action.HAND and _world._toolbar._buttons[Action.HAND].selected, "Hand mode is the initial tool")
	_world._select_tool(Action.TRACK)
	_check(_world._toolbar._buttons[Action.UNDO].disabled, "Empty history disables undo")
	await _click_tool(Action.UNDO)
	_check(_world._drawing == null and _world._tracks.is_empty(), "Disabled undo creates no world stroke")
	await _building_aids()
	await _grouped_toolbar()
	await _toolbar_layout()
	await _traffic_light_toolbar()
	await _compact_aid_slots()

	await _click_tool(Action.RAIL_TOOLS)
	_check(_world._toolbar.group_menu_open(Action.RAIL_TOOLS), "Train button opens dropdown before choosing a tool")
	var train_button := _button_center(Action.TRAIN)
	_mouse(true, train_button)
	_check(_world._tool == Action.TRACK, "Tool is selected on release, not press")
	_mouse(false, train_button)
	_check(_world._tool == Action.TRAIN, "Mouse selects train tool")
	_mouse(true, Vector2(600, 400))
	_mouse(false, Vector2(600, 400))
	_check(_world._trains.is_empty() and _world._tracks.is_empty(), "Train tool in empty space cannot draw or spawn")
	_check(_world._tool == Action.TRAIN, "Invalid placement retains train tool")
	await _click_tool(Action.TRACK)
	train_button = _button_center(Action.RAIL_TOOLS)
	_mouse(true, train_button)
	_motion(Vector2(500, 570))
	_mouse(false, Vector2(500, 570))
	_check(_world._tool == Action.TRACK and _world._drawing == null, "Dragging out of toolbar cancels action")
	var padding := _world._toolbar._panel.get_global_rect().position + Vector2(2, 2)
	_mouse(true, padding)
	_mouse(false, padding)
	_check(_world._drawing == null, "Toolbar padding cannot start rails")

	for y in [250, 350, 450, 550]:
		_draw_route(y)
	_check(_world._tracks.size() == 4, "Four separate tracks remain in world")
	_check(_world._trains.is_empty() and _world._station == null, "Building alone creates no train or station")
	var oldest = _world._tracks[0]
	var last = _world._tracks[3]
	_check(not _world._toolbar._buttons[Action.UNDO].disabled, "Finished stroke enables undo")
	await _click_tool(Action.UNDO)
	_check(_world._tracks.size() == 3 and _world._tracks[0] == oldest, "Undo removes only latest stroke")
	await process_frame
	_check(is_instance_valid(oldest) and not is_instance_valid(last), "Undo frees latest track and preserves oldest")
	_draw_route(550)

	# Dotykové tlačítko musí fungovat i bez emulace myši z dotyku.
	await _click_tool(Action.RAIL_TOOLS)
	_touch(0, true, _button_center(Action.TRAIN))
	_touch(0, false, _button_center(Action.TRAIN))
	_check(_world._tool == Action.TRAIN, "Touch selects train tool without mouse emulation")
	_touch(0, true, _screen(Vector2(700, 250)))
	_check(_world._trains.is_empty(), "Train placement waits for release")
	_touch_drag(0, _screen(Vector2(760, 250)))
	_touch(0, false, _screen(Vector2(760, 250)))
	_check(_world._trains.size() == 1, "Release places train on nearest rails")
	if _world._trains.is_empty():
		quit(1)
		return
	var first = _world._trains[0]
	_check(first.track == oldest and first.stopped, "New train belongs to selected track and starts stopped")
	_check(first.cars[0].global_position.is_equal_approx(Vector2(760, 250)), "Train snaps to release location")
	var head: float = first._head
	first._process(10.0)
	_check(is_equal_approx(first._head, head), "Placed train waits indefinitely for child")
	_check(_world._tool == Action.HAND and _world._toolbar._buttons[Action.HAND].selected and not _world._toolbar._buttons[Action.RAIL_TOOLS].selected, "Placement returns to visibly selected hand mode")
	_world._select_tool(Action.TRACK)
	_check(_world._station == null and _world._cargo.is_empty(), "Train placement creates no automatic station")
	await TestSupport.select_station(self, _world)
	_mouse(true, _screen(Vector2(750, 140)))
	_mouse(false, _screen(Vector2(750, 140)))
	_check(_world._station != null and _world._cargo.size() == 5, "Manual station supplies cargo")
	# Vlak nově stojí už při vstupní animaci: nakládání musí fungovat i v prvním snímku.
	var early_crate = _world._cargo[0]
	var early_wagon = first.cars[1]
	_mouse(true, _screen(early_crate.global_position))
	_motion(_screen(early_wagon.global_position))
	_mouse(false, _screen(early_wagon.global_position))
	_check(early_crate.get_parent() == early_wagon, "Cargo can load during train entrance animation")
	TestSupport.settle_animations(self)
	_check(early_crate.global_position.is_finite() and early_crate.position.is_equal_approx(Vector2.ZERO), "Early cargo settles without singular transforms")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(argument.trim_prefix("--screenshot=")) == OK, "Save building screenshot")
	_mouse(true, _screen(early_crate.global_position))
	_motion(_screen(Vector2(1000, 600)))
	_mouse(false, _screen(Vector2(1000, 600)))
	_check(early_crate.get_parent() == _world._cargo_layer, "Early cargo can unload normally")

	await _click_tool(Action.TRAIN)
	_mouse(true, _screen(Vector2(870, 250)))
	_mouse(false, _screen(Vector2(870, 250)))
	_check(_world._trains.size() == 1, "Whole new formation must fit beside existing train")
	_check(_world._tool == Action.TRAIN, "Rejected overlapping placement leaves tool available")
	# Vložení přesně u konce trati musí po rozjetí rovnou couvat dovnitř trati.
	first.park_at(first._length)
	first.honk()
	var end_head: float = first._head
	first._process(0.1)
	_check(first._head < end_head and not first.stopped, "Departure from endpoint immediately moves inward")
	first.park_at(first.station_offset)
	first.honk()
	var station_head: float = first._head
	first._process(0.1)
	_check(first._head > station_head and not first.stopped, "Train placed at station can depart without stopping again")
	first.set_stopped(true)
	_touch(0, true, _screen(Vector2(700, 350)))
	_touch(1, true, Vector2(1000, 600))
	_touch(1, false, Vector2(1000, 600))
	_touch(0, false, _screen(Vector2(700, 350)))
	_check(_world._trains.size() == 1 and _world._active_index == -1, "Second finger cancels pending placement")
	_touch(0, true, _screen(Vector2(700, 350)))
	_touch(1, true, _button_center(Action.UNDO))
	_touch(1, false, _button_center(Action.UNDO))
	_touch(0, false, _screen(Vector2(700, 350)))
	_check(_world._tracks.size() == 4, "Second finger on toolbar does not accidentally undo")
	_mouse(true, _screen(Vector2(700, 350)))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(700, 350)))
	_check(_world._trains.size() == 1, "Focus loss cancels pending placement")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)

	var button_before := _button_center(Action.TRAIN)
	_world._pan_world(Vector2(80, 30))
	_check(_button_center(Action.TRAIN).is_equal_approx(button_before), "Toolbar stays fixed while world pans")
	_mouse(true, _screen(Vector2(700, 350)))
	_mouse(false, _screen(Vector2(700, 350)))
	_check(_world._trains.size() == 2, "Mouse places another train after panning")
	if _world._trains.size() > 1:
		var second = _world._trains[1]
		_check(second.track == _world._tracks[1] and second.stopped, "Panned placement uses correct world track")
		_check(second.station_offset < 0.0, "Distant track does not acquire unrelated station stop")
		_check(second.cars[0].global_position.is_equal_approx(Vector2(700, 350)), "Panned placement stays under pointer")

	# Přetažení ze světa přes lištu zruší rozpracovaný tah a neaktivuje tlačítko.
	_world._select_tool(Action.TRACK)
	_mouse(true, Vector2(310, 580))
	_motion(_button_center(Action.TRAIN))
	_mouse(false, _button_center(Action.TRAIN))
	_check(_world._tracks.size() == 4 and _world._drawing == null, "World stroke cannot draw beneath toolbar")
	_check(_world._tool == Action.TRACK, "Entering toolbar during a stroke cannot select tool")

	_touch(0, true, _button_center(Action.UNDO))
	_touch(0, false, _button_center(Action.UNDO))
	_check(_world._tracks.size() == 3 and _world._trains.size() == 2, "Touch undo removes latest empty track only")
	await _click_tool(Action.UNDO)
	await _click_tool(Action.UNDO)
	_check(_world._tracks.size() == 1 and _world._trains.size() == 1, "Undo removes train belonging to deleted track")
	_check(_world._trains[0] == first and first.track == oldest, "Undo preserves unrelated train and track")
	await _click_tool(Action.UNDO)
	_check(_world._tracks.is_empty() and _world._trains.is_empty(), "Undo can clear all construction")
	_check(_world._toolbar._buttons[Action.UNDO].disabled, "Undo disables after last stroke")
	await _click_tool(Action.UNDO)
	_check(_world._drawing == null and _world._active_index == -1, "Repeated empty undo leaves input ready")

	await _placement_previews()
	root.size = Vector2i(640, 360)
	await process_frame
	var panel := _world._toolbar._panel.get_global_rect()
	var viewport_size := _world.get_viewport_rect().size
	_check(panel.position.x >= 0 and panel.position.y >= 0 and panel.end.x <= viewport_size.x and panel.end.y <= viewport_size.y, "Toolbar stays inside smaller viewport")
	await _click_tool(Action.RAIL_TOOLS)
	_touch(0, true, _button_center(Action.TRAIN))
	_touch(0, false, _button_center(Action.TRAIN))
	_check(_world._tool == Action.TRAIN, "Toolbar touch targets follow resize")
	await preload("res://tests/lamp_checks.gd").building(self, _check)
	await preload("res://tests/snowman_checks.gd").building(self, _check)
	await preload("res://tests/snowman_checks.gd").christmas_overlap(self, _check)
	await _station_tool_feature_guard()
	await _observatory()
	await _grid_houses()
	await _magnet_houses()
	await _hand_magnet_houses()
	await _entrance_walkways()
	await _hand_entrance_walkways()
	await _plot_lamp_aids()
	await _plot_review_fixes()
	_road_preview_bridge_cache()
	_road_art_cache_matches_drawing()
	await _road_obstacles_match_reference()
	await _road_can_add_matches_reference()
	_road_network_reuses_curves()
	await _road_preview_clearance()
	await _sidewalk_aids()
	await _sidewalk_network()
	await _sidewalk_streams()
	await _sidewalks_on_existing_roads()
	await _ride_regressions()
	await _grid_diagonals()
	await _grid_junction_regressions()
	await _tap_crossings()
	await TestSupport.dispose_world(self, _world)
	_manifest.finish()
	print("Building: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


## Places a new object by a real press, a short drag and a release; returns the footpath preview seen while dragging.
func _drag_place(tool: int, press: Vector2) -> PackedVector2Array:
	_world._select_tool(tool)
	_mouse(true, _screen(press))
	_motion(_screen(press + Vector2(2, 2)))
	var during: PackedVector2Array = _world._walkways.preview.duplicate()
	_mouse(false, _screen(press + Vector2(2, 2)))
	return during


func _walkway_world() -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	await process_frame
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = true


func _entrance_walkways() -> void:
	# A new house, garden or playground placed with Magnet on a footpath lays a short footpath from its entrance.
	await _walkway_world()
	var during := _drag_place(Action.COTTAGE, Vector2(330, 340))
	_check(_world._features.size() == 1 and _world._walkways.paths.size() == 2, "Magnet house on a footpath lays its entrance footpath with the house")
	var house: Node2D = _world._features[-1]
	_check(during.size() == 2 and during[0].is_equal_approx(house.door_global()) and during[1].is_equal_approx(Vector2(house.position.x, 400.0)), "The entrance preview runs from the door to the footpath while dragging")
	_check(_world._walkways.paths[1] == during and _world._walkways.preview.is_empty(), "The committed entrance matches the preview and the preview clears")
	_world._undo_last_track()
	_check(_world._features.is_empty() and _world._walkways.paths.size() == 1, "One Undo removes the house and its entrance footpath together")
	_world._redo_last_action()
	_check(_world._features.size() == 1 and _world._walkways.paths.size() == 2 and _world._walkways.paths[1] == during, "One Redo restores the house and its entrance footpath together")
	# The house, its entrance and the footpath survive a save and a load.
	var data := Main.WorldStore.capture(_world)
	var parsed = JSON.parse_string(Main.WorldStore.encode(data))
	_check(Main.WorldStore.validate(data) and parsed != null and Main.WorldStore.validate(parsed), "The saved world with an entrance footpath validates")
	await _walkway_world_from(parsed)
	_check(_world._features.size() == 1 and _world._walkways.paths.size() == 2 and _world._walkways.paths[1][0].is_equal_approx(during[0]), "Loading keeps the house and its entrance footpath")
	_check(_world._walkways.erase(Vector2(332, 378), Vector2(332, 395), 3.0) and _world._walkways.paths.size() == 1 and _world._features.size() == 1, "The eraser removes an entrance footpath and leaves the house")

	# A garden on a footpath: the gate opens onto it, and the garden is the same kind of entrance.
	await _walkway_world()
	during = _drag_place(Action.GARDEN, Vector2(400, 330))
	var garden: Node2D = _world._features[-1] if not _world._features.is_empty() else null
	_check(garden != null and garden.kind == "garden" and _world._walkways.paths.size() == 2 and during.size() == 2 and during[0].is_equal_approx(garden.position + Vector2(0, Main.BuildingAids.GARDEN_GATE_Y)) and during[1].is_equal_approx(Vector2(garden.position.x, 400.0)), "A garden on a footpath lays its gate footpath with the garden")
	_world._undo_last_track()
	_check(_world._features.is_empty() and _world._walkways.paths.size() == 1, "One Undo removes the garden and its gate footpath together")
	_world._redo_last_action()
	_check(_world._features.size() == 1 and _world._walkways.paths.size() == 2 and _world._walkways.paths[1] == during, "One Redo restores the garden and its gate footpath together")

	# A playground on a footpath opens its front the same way.
	await _walkway_world()
	during = _drag_place(Action.PLAYGROUND, Vector2(500, 330))
	var yard: Node2D = _world._features[-1] if not _world._features.is_empty() else null
	_check(yard != null and yard.kind == "playground" and _world._walkways.paths.size() == 2 and during.size() == 2 and during[0].is_equal_approx(yard.position + Vector2(0, Main.BuildingAids.PLAYGROUND_GATE_Y)) and during[1].is_equal_approx(Vector2(yard.position.x, 400.0)), "A playground on a footpath lays its front footpath with the playground")
	_world._undo_last_track()
	_check(_world._features.is_empty() and _world._walkways.paths.size() == 1, "One Undo removes the playground and its footpath together")
	_world._redo_last_action()
	_check(_world._features.size() == 1 and _world._walkways.paths.size() == 2 and _world._walkways.paths[1] == during, "One Redo restores the playground and its footpath together")

	# A garden beside a house that stands on a footpath: the gate runs to the footpath in front of it.
	await _walkway_world()
	var roadside := Main.RailFeature.new()
	roadside.kind = "cottage"
	roadside.position = Vector2(600, 356)
	roadside.world = _world
	_world.add_child(roadside)
	_world._features.append(roadside)
	var left_side := Vector2(600 + roadside.art_bounds().position.x - Main.BuildingAids.GAP - Main.Garden.BLOCK.end.x, 356 + roadside.placement_footprint().end.y - Main.Garden.BLOCK.end.y)
	during = _drag_place(Action.GARDEN, left_side + Vector2(-8, 8))
	var side_garden: Node2D = _world._features[-1]
	_check(side_garden.kind == "garden" and side_garden.position.is_equal_approx(left_side) and _world._walkways.paths.size() == 2 and during.size() == 2 and during[0].is_equal_approx(left_side + Vector2(0, Main.BuildingAids.GARDEN_GATE_Y)) and during[1].is_equal_approx(Vector2(left_side.x, 400.0)), "A garden beside a footpath house gets its own gate footpath to the footpath")
	_world._undo_last_track()
	_check(_world._features.size() == 1 and _world._walkways.paths.size() == 1, "One Undo removes the side garden and its gate footpath, keeping the house")
	_world._redo_last_action()
	_check(_world._features.size() == 2 and _world._walkways.paths.size() == 2, "One Redo restores the side garden and its gate footpath")

	# Moving an object by Hand with Magnet lays the footpath of its new entrance, and only that one.
	await _walkway_world()
	var moved := Main.RailFeature.new()
	moved.kind = "cottage"
	moved.position = Vector2(600, 356)
	moved.world = _world
	_world.add_child(moved)
	_world._features.append(moved)
	_world._select_tool(Action.HAND)
	_world._begin_feature(Vector2(605, 361), moved)
	_world._update_feature(Vector2(305, 361))
	_world._finish_feature()
	_check(moved.position.is_equal_approx(Vector2(300, 356)) and _world._walkways.paths.size() == 2 and _world._walkways.paths[1][0].is_equal_approx(moved.door_global()), "Moving a house by Hand with Magnet snaps it and lays a footpath from its new entrance")

	# A house with its own entrance footpath still moves along the same footpath: its own footpath is no obstacle.
	await _walkway_world()
	_drag_place(Action.COTTAGE, Vector2(330, 340))
	var owner: Node2D = _world._features[-1]
	_world._select_tool(Action.HAND)
	_world._begin_feature(owner.position + Vector2(5, 5), owner)
	# 30 units along the footpath: past the tap slop, and still over the footpath the house left at its door.
	_world._update_feature(owner.position + Vector2(35, 5))
	var owner_valid := _world._feature_valid
	_world._finish_feature()
	_check(owner_valid and owner.position.is_equal_approx(Vector2(362, 356)) and _world._walkways.paths.size() == 2, "A house moves along its own entrance footpath")

	# A house by a road gets no footpath, even with Magnet.
	await _walkway_world()
	_world._roads.replace([PackedVector2Array([Vector2(180, 400), Vector2(900, 400)])])
	_world._walkways.replace([])
	_world._select_tool(Action.COTTAGE)
	_world._begin_feature(Vector2(330, 355))
	_check(_world._feature_valid and not _world._aid_magnet_snap.is_empty() and _world._aid_magnet_snap.get("kind") == "road", "A house snapped to a road is valid")
	_check(_world._walkways.preview.is_empty(), "A house by a road shows no entrance footpath")
	_world._finish_feature()
	_check(_world._features.size() == 1 and _world._walkways.paths.is_empty(), "A house by a road lays no footpath")

	# An entrance that already has a footpath at its door gets no second one.
	await _walkway_world()
	_world._select_tool(Action.COTTAGE)
	_world._begin_feature(Vector2(330, 340))
	var probe: Node2D = _world._feature_preview
	var marker: Dictionary = _world._aid_magnet_snap
	_check(Main.BuildingAids.entrance_walkway_path(_world, probe, marker).size() == 2, "The entrance of a magnet house is computed for an empty door")
	_world._walkways.paths.append(PackedVector2Array([probe.door_global(), probe.door_global() + Vector2(0, 6)]))
	_world._walkways.refresh()
	_check(Main.BuildingAids.entrance_walkway_path(_world, probe, marker).is_empty(), "A footpath already at the door prevents a duplicate entrance")
	_world._cancel_feature()
	_world._clear_press()

	# Cancelling the placement clears its footpath preview and lays nothing.
	await _walkway_world()
	_world._select_tool(Action.COTTAGE)
	_mouse(true, _screen(Vector2(330, 340)))
	_motion(_screen(Vector2(332, 344)))
	_check(_world._walkways.preview.size() == 2, "The entrance footpath is previewed while the house is dragged")
	_world._cancel_interaction()
	_check(_world._walkways.preview.is_empty() and _world._aid_entrance_walkway.is_empty(), "Cancelling a drag clears the footpath preview")
	_world._cancel_feature()
	_world._clear_press()
	_check(_world._features.is_empty() and _world._walkways.paths.size() == 1, "A cancelled placement lays no footpath")

	# A house and a playground placed by Magnet right beside the footpath of a road (40 px from its axis) lay their own
	# entrance footpaths: the footpath beside the road is not refused as an obstacle of the entrance.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = true
	_world._toolbar.sidewalk_mode = 1
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(200, 350)))
	_motion(_screen(Vector2(650, 350)))
	_motion(_screen(Vector2(1100, 350)))
	_mouse(false, _screen(Vector2(1100, 350)))
	var sidewalk_count: int = _world._walkways.paths.size()
	_check(sidewalk_count == 1, "The road lays its footpath beside it")
	_drag_place(Action.COTTAGE, Vector2(430, 470))
	var cottage: Node2D = _world._features[-1] if not _world._features.is_empty() else null
	_check(cottage != null and cottage.is_house() and _world._walkways.paths.size() == sidewalk_count + 1 and not Main.BuildingAids.own_entrance_paths(_world, cottage).is_empty(), "A house by Magnet beside the road's footpath lays its own entrance footpath")
	_drag_place(Action.PLAYGROUND, Vector2(860, 470))
	var roadside_yard: Node2D = _world._features[-1] if _world._features.size() == 2 else null
	_check(roadside_yard != null and roadside_yard.kind == "playground" and _world._walkways.paths.size() == sidewalk_count + 2 and not Main.BuildingAids.own_entrance_paths(_world, roadside_yard).is_empty(), "A playground by Magnet beside the road's footpath lays its own entrance footpath")


## A house carried by Hand takes its entrance footpath along: the old short one goes, the new one comes with the move.
func _hand_entrance_walkways() -> void:
	# A magnet house dragged along the footpath: the preview shows the new entrance, one step replaces the old one.
	await _walkway_world()
	_drag_place(Action.COTTAGE, Vector2(330, 340))
	var house: Node2D = _world._features[-1]
	var old_at := house.position
	var old_door: Vector2 = house.door_global()
	var old_stub: PackedVector2Array = _world._walkways.paths[1]
	# A real touch carry, so that the move is recorded in the history like any Hand move.
	_world._select_tool(Action.HAND)
	await process_frame
	_touch(0, true, _screen(old_at))
	_touch_drag(0, _screen(old_at + Vector2(155, 0)))
	var preview_entrance: PackedVector2Array = _world._walkways.preview.duplicate()
	var carried_at: Vector2 = _world._feature_preview.position
	_check(preview_entrance.size() == 2 and preview_entrance[0].is_equal_approx(_world._feature_preview.door_global()) and not preview_entrance[0].is_equal_approx(old_door), "Carrying a house by Hand along a footpath previews its new entrance")
	_touch(0, false, _screen(old_at + Vector2(155, 0)))
	var new_entrance: PackedVector2Array = _world._walkways.paths[1]
	_check(house.position.is_equal_approx(carried_at) and _world._walkways.paths.size() == 2 and new_entrance == preview_entrance and _world._walkways.preview.is_empty(), "Releasing the house leaves one entrance footpath, at its new door")
	_check(not _world._walkways.paths.any(func(points): return points.size() == 2 and points[0].is_equal_approx(old_door)), "The old entrance footpath is gone after the Hand move")
	_world._undo_last_track()
	house = _world._features[-1]
	_check(house.position.is_equal_approx(old_at) and _world._walkways.paths.size() == 2 and _world._walkways.paths[1] == old_stub, "One Undo restores the old place and the old entrance footpath")
	_world._redo_last_action()
	house = _world._features[-1]
	_check(house.position.is_equal_approx(carried_at) and _world._walkways.paths.size() == 2 and _world._walkways.paths[1] == new_entrance, "One Redo restores the new place and the new entrance footpath")

	# A shift of a few units keeps the old entrance within reach of the new door: the move must ignore that footpath.
	await _walkway_world()
	_drag_place(Action.COTTAGE, Vector2(330, 340))
	house = _world._features[-1]
	var probe := Main.RailFeature.new()
	probe.kind = "cottage"
	probe.position = house.position + Vector2(5, 0)
	probe.world = _world
	_world.add_child(probe)
	_world._feature_original = house
	var near_entrance := Main.BuildingAids.entrance_walkway_path(_world, probe, {"kind": "walkway", "anchor": Vector2(probe.door_global().x, 400.0)})
	_world._feature_original = null
	_check(near_entrance.size() == 2 and near_entrance[0].is_equal_approx(probe.door_global()), "A 5-unit move lays its new entrance past its own old footpath")
	probe.queue_free()

	# A garden slid parallel along its footpath: the replacement stem starts on
	# the old garden's front fence line, which the move leaves behind.
	await _walkway_world()
	_drag_place(Action.GARDEN, Vector2(330, 340))
	var yard: Node2D = _world._features[-1]
	var yard_probe := Main.Garden.new()
	yard_probe.world = _world
	yard_probe.position = yard.position + Vector2(60, 0)
	_world.add_child(yard_probe)
	_world._feature_original = yard
	var slid_gate: Vector2 = yard_probe.to_global(Vector2(0, Main.BuildingAids.GARDEN_GATE_Y))
	var slid_entrance := Main.BuildingAids.entrance_walkway_path(_world, yard_probe, {"kind": "walkway", "anchor": Vector2(slid_gate.x, 400.0)})
	_world._feature_original = null
	_check(slid_entrance.size() == 2 and slid_entrance[0].is_equal_approx(slid_gate), "A garden slid parallel along its footpath lays its new entrance")
	yard_probe.queue_free()

	# A small shift along the footpath overlaps the old place: the new entrance is not blocked by the house's own old one.
	await _walkway_world()
	_drag_place(Action.COTTAGE, Vector2(330, 340))
	house = _world._features[-1]
	old_at = house.position
	_world._select_tool(Action.HAND)
	_world._begin_feature(house.position + Vector2(5, 5), house)
	# 30 units along the footpath: past the tap slop, and still over the place the house left.
	_world._update_feature(old_at + Vector2(35, 5))
	var shift_valid := _world._feature_valid
	var shift_entrance: PackedVector2Array = _world._walkways.preview.duplicate()
	_world._finish_feature()
	_check(shift_valid and shift_entrance.size() == 2 and _world._walkways.paths.size() == 2 and _world._walkways.paths[1] == shift_entrance and _world._walkways.paths[1][0].is_equal_approx(house.door_global()), "A small shift along the footpath lays the new entrance, not blocked by the old one")

	# Moved away onto the meadow, with and without Magnet: the old short footpath goes and no new one appears.
	for magnet in [true, false]:
		await _walkway_world()
		_drag_place(Action.COTTAGE, Vector2(330, 340))
		house = _world._features[-1]
		old_door = house.door_global()
		_world._toolbar.magnet_enabled = magnet
		_world._select_tool(Action.HAND)
		_world._begin_feature(house.position + Vector2(5, 5), house)
		_world._update_feature(Vector2(605, 155))
		var meadow_valid := _world._feature_valid
		var meadow_preview: PackedVector2Array = _world._walkways.preview.duplicate()
		_world._finish_feature()
		_check(meadow_valid and meadow_preview.is_empty() and house.position.distance_to(Vector2(330, 340)) > 100.0 and _world._walkways.paths.size() == 1, "Moving a house onto the meadow %s leaves no footpath there and removes the old one" % ("with Magnet" if magnet else "without Magnet"))

	# A hand-drawn footpath from the door, longer than an entrance, is never removed by a move.
	await _walkway_world()
	_drag_place(Action.COTTAGE, Vector2(330, 340))
	house = _world._features[-1]
	var door: Vector2 = house.door_global()
	var long_path := PackedVector2Array([door, door + Vector2(0, 60)])
	_world._walkways.paths[1] = long_path
	_world._walkways.refresh()
	_check(Main.BuildingAids.own_entrance_paths(_world, house).is_empty(), "A footpath longer than an entrance is not counted as the house's own")
	_world._select_tool(Action.HAND)
	_world._begin_feature(house.position + Vector2(5, 5), house)
	_world._update_feature(house.position + Vector2(155, 5))
	_world._finish_feature()
	_check(_world._walkways.paths.has(long_path), "A longer hand-drawn footpath from the door survives a move")

	# A cancelled move, a tap and an invalid drop keep the house and its entrance footpath where they were.
	await _walkway_world()
	_drag_place(Action.COTTAGE, Vector2(330, 340))
	house = _world._features[-1]
	old_at = house.position
	old_stub = _world._walkways.paths[1]
	_world._select_tool(Action.HAND)
	_world._begin_feature(house.position + Vector2(5, 5), house)
	_world._update_feature(old_at + Vector2(155, 5))
	_world._cancel_feature()
	_world._clear_press()
	_check(house.position.is_equal_approx(old_at) and _world._walkways.paths.size() == 2 and _world._walkways.paths[1] == old_stub and _world._walkways.preview.is_empty(), "A cancelled Hand move keeps the house and its entrance footpath")
	_world._select_tool(Action.HAND)
	_world._begin_feature(house.position + Vector2(5, 5), house)
	_world._finish_feature()
	_check(house.position.is_equal_approx(old_at) and _world._walkways.paths.size() == 2 and _world._walkways.paths[1] == old_stub, "A tap on the house without a move keeps its entrance footpath")
	var blocker := Main.RailFeature.new()
	blocker.kind = "cottage"
	blocker.position = old_at + Vector2(155, 0)
	blocker.world = _world
	_world.add_child(blocker)
	_world._features.append(blocker)
	_world._select_tool(Action.HAND)
	_world._begin_feature(house.position + Vector2(5, 5), house)
	_world._update_feature(blocker.position + Vector2(5, 5))
	var blocked_valid := _world._feature_valid
	_world._finish_feature()
	_check(not blocked_valid and house.position.is_equal_approx(old_at) and _world._walkways.paths.size() == 2 and _world._walkways.paths[1] == old_stub, "An invalid Hand drop keeps the house and its entrance footpath")


## Loads a saved world dictionary into a fresh world, as a restart does.
func _walkway_world_from(data: Dictionary) -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	Main.WorldStore.restore(_world, data)
	await process_frame


func _plot_lamp_aids() -> void:
	# Gardens, playgrounds and lamps: Grid and Magnet buttons, footpath and house snaps, lamp rows.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	await process_frame
	var toolbar = _world._toolbar
	for action in [Action.GARDEN, Action.PLAYGROUND, Action.LAMP]:
		_world._select_tool(action)
		await process_frame
		_check(toolbar._buttons[Action.GRID_AID].is_visible_in_tree() and toolbar._buttons[Action.MAGNET_AID].is_visible_in_tree(), "Grid and Magnet appear for plot and lamp tool %d" % action)
	_world._select_tool(Action.HAND)
	await process_frame
	_check(not toolbar._buttons[Action.GRID_AID].visible and not toolbar._buttons[Action.MAGNET_AID].visible, "Hand hides both aids until a carried plot or lamp moves")

	# Garden magnet on a footpath: its front (+y) faces the footpath, GAP away, centred on the nearest point.
	toolbar.grid_enabled = false
	toolbar.magnet_enabled = true
	_world._select_tool(Action.GARDEN)
	_world._begin_feature(Vector2(300, 330))
	var plot: Node2D = _world._feature_preview
	var garden_front: float = plot.placement_footprint().end.y
	var gap: float = Main.BuildingAids.GAP
	_check(plot.position.is_equal_approx(Vector2(300, 400 - 10 - garden_front - gap)) and is_zero_approx(plot.rotation) and _world._feature_valid and not _world._aid_magnet_snap.is_empty(), "Garden magnet faces its front to the footpath with a gap")
	_check(_world._aid_magnet_snap.get("kind") == "walkway", "Garden magnet marks the footpath edge")

	# Grid with Magnet keeps the centre on a 120 step along the footpath (240 from its start).
	toolbar.grid_enabled = true
	_world._cancel_feature()
	_world._begin_feature(Vector2(300, 330))
	plot = _world._feature_preview
	_check(plot.position.is_equal_approx(Vector2(340, 400 - 10 - garden_front - gap)) and is_zero_approx(plot.rotation), "Grid with Magnet aligns the garden centre to the footpath grid step")

	# Hysteresis: a held snap survives 100 units (beyond acquire, inside release); a fresh press does not.
	toolbar.grid_enabled = false
	_world._cancel_feature()
	_world._begin_feature(Vector2(300, 330))
	_world._update_feature(Vector2(300, 300))
	_check(not _world._aid_magnet_snap.is_empty() and _world._feature_preview.position.is_equal_approx(Vector2(300, 400 - 10 - garden_front - gap)), "A held footpath snap survives the release reach")
	_world._cancel_feature()
	_world._begin_feature(Vector2(300, 300))
	_check(_world._aid_magnet_snap.is_empty() and _world._feature_preview.position.is_equal_approx(Vector2(300, 300)), "A fresh press 100 units away does not acquire the footpath")

	# A parallel footpath crossing the footprint refuses the snap.
	_world._cancel_feature()
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)]), PackedVector2Array([Vector2(100, 200), Vector2(900, 200)])])
	_world._begin_feature(Vector2(300, 330))
	_check(not _world._feature_valid and _world._aid_magnet_snap.is_empty(), "Garden snap is refused while a parallel footpath crosses its footprint")
	_world._cancel_feature()
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])

	# Commit, then carry the garden in Hand along the footpath: Undo and Redo restore both places.
	_world._begin_feature(Vector2(300, 330))
	_world._finish_feature()
	var placed: Node2D = _world._features[-1]
	_check(placed.kind == "garden" and placed.position.is_equal_approx(Vector2(300, 400 - 10 - garden_front - gap)), "Magnet-snapped garden commits its snapped position")
	var placed_at: Vector2 = placed.position
	_world._select_tool(Action.HAND)
	await process_frame
	_touch(0, true, _screen(placed.position))
	_touch_drag(0, _screen(Vector2(500, 330)))
	_check(toolbar._buttons[Action.MAGNET_AID].is_visible_in_tree() and _world._feature_preview.position.is_equal_approx(Vector2(500, 400 - 10 - garden_front - gap)), "Hand carries a garden onto the footpath with Magnet revealed")
	_touch(0, false, _screen(Vector2(500, 330)))
	var carried_at: Vector2 = placed.position
	_check(carried_at.is_equal_approx(Vector2(500, 400 - 10 - garden_front - gap)), "Releasing the Hand commits the magnet-snapped garden")
	_world._undo_last_track()
	_check(placed.position.is_equal_approx(placed_at), "Undo restores the garden before the Hand move")
	_world._redo_last_action()
	_check(placed.position.is_equal_approx(carried_at), "Redo restores the garden after the Hand move")

	# The Hand move carries the garden's footpath along: the old one at the old gate is gone, the new one lies at the moved gate.
	var gate_now := placed.position + Vector2(0, Main.BuildingAids.GARDEN_GATE_Y)
	_check(_world._walkways.paths.size() == 2 and _world._walkways.paths[1][0].is_equal_approx(gate_now) and not _world._walkways.paths.any(func(points): return points[0].is_equal_approx(placed_at + Vector2(0, Main.BuildingAids.GARDEN_GATE_Y))), "A Hand move replaces the garden's entrance footpath at its new gate")
	_check(_world._walkways.erase(Vector2(500, 372), Vector2(500, 392), 3.0) and _world._walkways.paths.size() == 1, "The eraser removes the entrance footpath a moved garden laid at its new gate")
	# Playground: the same footpath rule with its own front depth (125). It stands left of the garden.
	_world._select_tool(Action.PLAYGROUND)
	toolbar.grid_enabled = false
	_world._begin_feature(Vector2(120, 330))
	plot = _world._feature_preview
	var yard_front: float = plot.placement_footprint().end.y
	_check(plot.kind == "playground" and plot.position.is_equal_approx(Vector2(120, 400 - 10 - yard_front - gap)) and _world._feature_valid, "Playground magnet faces its front to the footpath with a gap")
	_world._cancel_feature()

	# Garden beside a house: behind and both sides, never in front; the second house blocks the spot.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([])
	var house := Main.RailFeature.new()
	house.kind = "cottage"
	house.position = Vector2(600, 300)
	house.world = _world
	_world.add_child(house)
	_world._features.append(house)
	var probe = Main.Garden.new()
	var garden_fp: Rect2 = probe.placement_footprint()
	probe.free()
	var house_fp: Rect2 = house.placement_footprint()
	toolbar = _world._toolbar
	toolbar.grid_enabled = false
	toolbar.magnet_enabled = true
	# Behind clears the roof (art bounds); the sides clear the walls and share the house front line.
	var house_art: Rect2 = house.art_bounds()
	var back_origin := Vector2(600 + house_fp.get_center().x - garden_fp.get_center().x, 300 + house_art.position.y - gap - garden_fp.end.y)
	var left_origin := Vector2(600 + house_art.position.x - gap - garden_fp.end.x, 300 + house_fp.end.y - garden_fp.end.y)
	var right_origin := Vector2(600 + house_art.end.x + gap - garden_fp.position.x, 300 + house_fp.end.y - garden_fp.end.y)
	var front_origin := Vector2(600 + house_fp.get_center().x - garden_fp.get_center().x, 300 + house_fp.end.y + gap - garden_fp.position.y)
	_world._select_tool(Action.GARDEN)
	_world._begin_feature(back_origin + Vector2(8, 8))
	plot = _world._feature_preview
	_check(plot.position.is_equal_approx(back_origin) and is_equal_approx(plot.rotation, house.rotation) and _world._feature_valid and not _world._aid_magnet_snap.is_empty(), "Garden magnet takes the place behind a house with a gap")
	_check(_world._aid_magnet_snap.get("kind") == "house", "House garden snap marks the shared edge")
	_world._cancel_feature()
	_world._begin_feature(left_origin + Vector2(-8, 8))
	plot = _world._feature_preview
	_check(plot.position.is_equal_approx(left_origin) and is_equal_approx(plot.rotation, house.rotation) and _world._feature_valid, "Garden magnet takes the left side of a house")
	_world._cancel_feature()
	_world._begin_feature(right_origin + Vector2(8, -8))
	plot = _world._feature_preview
	_check(plot.position.is_equal_approx(right_origin) and is_equal_approx(plot.rotation, house.rotation) and _world._feature_valid, "Garden magnet takes the right side of a house")
	_world._cancel_feature()
	_world._begin_feature(front_origin)
	plot = _world._feature_preview
	_check(_world._aid_magnet_snap.is_empty() and plot.position.is_equal_approx(front_origin), "Garden never snaps in front of a house door")
	_world._cancel_feature()
	var blocker := Main.RailFeature.new()
	blocker.kind = "cottage"
	blocker.position = back_origin
	blocker.world = _world
	_world.add_child(blocker)
	_world._features.append(blocker)
	_world._begin_feature(back_origin + Vector2(8, 8))
	_check(not _world._feature_valid, "A second house on the garden spot keeps the garden invalid")
	_world._cancel_feature()
	_world._features.erase(blocker)
	blocker.queue_free()

	# Lamp by a footpath: a single lamp snaps, a pulled row keeps Lamp.SPACING, and Grid keeps the row on 120 steps.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	toolbar = _world._toolbar
	toolbar.grid_enabled = false
	toolbar.magnet_enabled = false
	_world._select_tool(Action.LAMP)
	_world._begin_feature(Vector2(300, 380))
	var stroke = _world._lamp_stroke
	_check(stroke != null and stroke.route.kind == "walkway" and _world._feature_preview.position.is_equal_approx(Vector2(300, 380)), "Lamp pressed beside a footpath snaps to its edge")
	_world._update_feature(Vector2(500, 380))
	_check(stroke.nodes.size() == 2 and stroke.nodes[1].position.is_equal_approx(Vector2(420, 380)), "A lamp row along a footpath keeps the spacing")
	_world._finish_feature()
	_check(_world._features.filter(func(f): return f.kind == "lamp").size() == 2 and _world._lamp_stroke == null, "A lamp row along a footpath commits both lamps")

	# A press on a free spot: the row starts at the grid multiple (480 along the footpath, x = 580) and keeps 120 steps.
	toolbar.grid_enabled = true
	_world._select_tool(Action.LAMP)
	_world._begin_feature(Vector2(630, 380))
	stroke = _world._lamp_stroke
	_world._update_feature(Vector2(780, 380))
	_check(stroke != null and stroke.nodes.size() == 2 and stroke.nodes[0].position.is_equal_approx(Vector2(580, 380)) and stroke.nodes[1].position.is_equal_approx(Vector2(700, 380)), "Grid starts a footpath lamp row on a 120 step")
	_world._cancel_feature()

	# No footpath near: a grid row runs along the world grid, one lamp per 120 units.
	_world._walkways.replace([])
	_world._begin_feature(Vector2(305, 605))
	stroke = _world._lamp_stroke
	_world._update_feature(Vector2(600, 620))
	_check(stroke != null and stroke.row and stroke.nodes.size() == 3 and stroke.nodes[2].position.is_equal_approx(Vector2(600, 600)), "A lamp pulled away from routes runs a grid row")
	_world._cancel_feature()
	toolbar.grid_enabled = false

	# A footpath with a corner: the row keeps its offsets along the bend (segment search and closest point).
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(500, 400), Vector2(500, 700)])])
	toolbar = _world._toolbar
	toolbar.grid_enabled = false
	toolbar.magnet_enabled = false
	_world._select_tool(Action.LAMP)
	_world._begin_feature(Vector2(300, 380))
	stroke = _world._lamp_stroke
	_world._update_feature(Vector2(520, 600))
	_check(stroke != null and stroke.nodes.size() == 4 and stroke.nodes[2].position.is_equal_approx(Vector2(520, 440)) and stroke.nodes[3].position.is_equal_approx(Vector2(520, 560)), "A lamp row follows a footpath around its corner")
	_world._cancel_feature()

	# Magnet: a lamp carried in Hand snaps to the footpath, reveals Magnet, and Undo restores it.
	# A fresh world keeps the lamps of the rows above out of the way.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	toolbar = _world._toolbar
	var lamp := Main.Lamp.new()
	lamp.world = _world
	_world.add_child(lamp)
	_check(lamp.place_near(Vector2(300, 350)) and lamp.position.is_equal_approx(Vector2(300, 380)), "Lamp placed by the footpath stands at its edge")
	_world._features.append(lamp)
	_world._select_tool(Action.HAND)
	await process_frame
	toolbar.magnet_enabled = true
	_touch(0, true, _screen(lamp.position))
	_touch_drag(0, _screen(Vector2(700, 320)))
	_check(toolbar._buttons[Action.MAGNET_AID].is_visible_in_tree() and _world._feature_preview.position.is_equal_approx(Vector2(700, 380)) and not _world._aid_magnet_snap.is_empty(), "Hand carries a lamp onto the footpath with Magnet")
	_touch(0, false, _screen(Vector2(700, 320)))
	_check(lamp.position.is_equal_approx(Vector2(700, 380)), "Releasing the Hand commits the magnet-snapped lamp")
	_world._undo_last_track()
	_check(lamp.position.is_equal_approx(Vector2(300, 380)), "Undo restores the lamp moved by Hand")

	# Free lamp placement keeps the old reach without Magnet; Magnet widens it; a socket still wins.
	var yard := Main.Playground.new()
	yard.position = Vector2(700, 600)
	yard.world = _world
	_world.add_child(yard)
	_world._features.append(yard)
	var free_lamp := Main.Lamp.new()
	free_lamp.world = _world
	_world.add_child(free_lamp)
	# The footpath runs at y = 400 here; the lamp carried above rests at x = 300, so these spots stay clear.
	free_lamp.place_near(Vector2(500, 320), false, {})
	_check(free_lamp.position.is_equal_approx(Vector2(500, 320)) and free_lamp.aid_lock.is_empty(), "Without Magnet a lamp 80 units off a footpath keeps its free spot")
	_check(free_lamp.place_near(Vector2(500, 350), false, {}) and free_lamp.position.is_equal_approx(Vector2(500, 380)) and free_lamp.aid_lock.is_empty(), "Without Magnet a lamp 50 units off a footpath snaps")
	free_lamp.place_near(Vector2(500, 300), true, {})
	_check(free_lamp.position.is_equal_approx(Vector2(500, 300)) and free_lamp.aid_lock.is_empty(), "With Magnet a fresh press 100 units away still stays free")
	_check(free_lamp.place_near(Vector2(500, 310), true, {}) and free_lamp.position.is_equal_approx(Vector2(500, 380)) and not free_lamp.aid_lock.is_empty(), "With Magnet a lamp 90 units off snaps and keeps a lock")
	var socket_at: Vector2 = yard.socket_transform(0).origin
	_check(free_lamp.place_near(socket_at + Vector2(3, 0), true, {}) and free_lamp.host == yard and free_lamp.socket == 0, "A playground socket still takes the lamp with Magnet on")
	_check(free_lamp.place_near(socket_at + Vector2(-4, 2), false, {}, true) and free_lamp.host == yard, "A playground socket keeps priority over the Grid node")
	free_lamp.place_near(Vector2(505, 505), false, {}, true)
	_check(free_lamp.host == null and free_lamp.position.is_equal_approx(Vector2(480, 480)) and is_zero_approx(free_lamp.rotation), "A lamp away from routes lands on a world grid node")


func _plot_review_fixes() -> void:
	# Review of e646bf0: plot and bus terminal collisions, a tunnel under a large footprint, a grid step
	# beside a footpath, the marker at a house edge, and a lamp lock that holds only inside release reach.
	var gap: float = Main.BuildingAids.GAP
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([])
	await process_frame
	var toolbar = _world._toolbar
	toolbar.magnet_enabled = false
	toolbar.grid_enabled = true

	# Gardens and playgrounds on grid nodes refuse each other in both directions. Each press starts on clear
	# ground (a press on a yard would pick that yard up), and the pointer then moves onto the clash.
	_world._select_tool(Action.GARDEN)
	_world._begin_feature(Vector2(600, 600))
	_world._finish_feature()
	_check(_world._features[-1].kind == "garden" and _world._features[-1].position.is_equal_approx(Vector2(600, 600)), "A garden commits on its grid node")
	_world._select_tool(Action.GARDEN)
	_world._begin_feature(Vector2(1400, 600))
	_world._update_feature(Vector2(720, 600))
	_check(not _world._feature_valid, "A grid garden overlapping another garden is refused")
	_world._cancel_feature()
	_world._select_tool(Action.PLAYGROUND)
	_world._begin_feature(Vector2(1400, 900))
	_world._update_feature(Vector2(720, 600))
	_check(not _world._feature_valid, "A grid playground overlapping a garden is refused")
	_world._update_feature(Vector2(960, 600))
	_check(_world._feature_valid, "A grid playground clear of the garden is accepted")
	_world._finish_feature()
	_check(_world._features[-1].kind == "playground" and _world._features[-1].position.is_equal_approx(Vector2(960, 600)), "A playground commits clear of the garden")
	_world._select_tool(Action.GARDEN)
	_world._begin_feature(Vector2(1400, 900))
	_world._update_feature(Vector2(1080, 600))
	_check(not _world._feature_valid, "A grid garden overlapping a playground is refused")
	_world._cancel_feature()

	# A bus terminal stand blocks a garden and a house that overlap it; clear spots stay valid.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([])
	await process_frame
	var terminal := Main.BusTerminal.new()
	terminal.world = _world
	terminal.position = Vector2(600, 600)
	_world.add_child(terminal)
	_world._features.append(terminal)
	var yard := Main.Garden.new()
	yard.world = _world
	_world.add_child(yard)
	yard.position = Vector2(700, 600)
	_check(not Main.BuildingAids.plot_placement_valid(_world, yard), "A garden overlapping a bus terminal stand is refused")
	yard.position = Vector2(1100, 600)
	_check(Main.BuildingAids.plot_placement_valid(_world, yard), "A garden clear of the bus terminal stand is accepted")
	var cottage := Main.RailFeature.new()
	cottage.kind = "cottage"
	cottage.world = _world
	_world.add_child(cottage)
	cottage.position = Vector2(600, 600)
	_check(not Main.BuildingAids.house_placement_valid(_world, cottage), "A house overlapping a bus terminal stand is refused")
	cottage.position = Vector2(1100, 600)
	_check(Main.BuildingAids.house_placement_valid(_world, cottage), "A house clear of the bus terminal stand is accepted")

	# A tunnel under a garden corner that lies beyond the old house reach from the garden's origin.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([])
	await process_frame
	var tunnel := Main.RailFeature.new()
	tunnel.kind = "tunnel"
	tunnel.world = _world
	tunnel.position = Vector2(600, 600)
	_world.add_child(tunnel)
	_world._features.append(tunnel)
	var under := Main.Garden.new()
	under.world = _world
	_world.add_child(under)
	under.position = Vector2(380, 500)
	var corner: Vector2 = under.placement_footprint().end
	_check(under.position.distance_to(tunnel.position) > 220.0 and tunnel.covers(under.to_global(corner)), "The tunnel covers a garden corner beyond the old reach from the garden origin")
	_check(not Main.BuildingAids.plot_placement_valid(_world, under), "A tunnel under a garden corner refuses the garden")
	tunnel.position = Vector2(1400, 1400)
	_check(Main.BuildingAids.plot_placement_valid(_world, under), "The same garden is accepted once the tunnel moves away")

	# Grid with Magnet beside a footpath: a finger 20 units off its centre line keeps the grid step along it.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	await process_frame
	toolbar = _world._toolbar
	toolbar.grid_enabled = true
	toolbar.magnet_enabled = true
	_world._select_tool(Action.GARDEN)
	_world._begin_feature(Vector2(330, 380))
	_check(_world._feature_preview.position.is_equal_approx(Vector2(340, 268)) and _world._aid_magnet_snap.get("kind") == "walkway", "Grid with Magnet keeps its footpath step with the finger 20 units off the footpath")
	_world._cancel_feature()

	# Garden beside a house: the marker runs a short line from the house wall to the garden's own edge.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([])
	await process_frame
	toolbar = _world._toolbar
	toolbar.grid_enabled = false
	toolbar.magnet_enabled = true
	var cottage_at := Main.RailFeature.new()
	cottage_at.kind = "cottage"
	cottage_at.position = Vector2(600, 300)
	cottage_at.world = _world
	_world.add_child(cottage_at)
	_world._features.append(cottage_at)
	var probe := Main.Garden.new()
	var garden_fp: Rect2 = probe.placement_footprint()
	probe.free()
	var house_fp: Rect2 = cottage_at.placement_footprint()
	var cottage_at_art: Rect2 = cottage_at.art_bounds()
	var beside := [
		Vector2(600 + house_fp.get_center().x - garden_fp.get_center().x, 300 + cottage_at_art.position.y - gap - garden_fp.end.y),
		Vector2(600 + cottage_at_art.position.x - gap - garden_fp.end.x, 300 + house_fp.end.y - garden_fp.end.y),
		Vector2(600 + cottage_at_art.end.x + gap - garden_fp.position.x, 300 + house_fp.end.y - garden_fp.end.y),
	]
	for origin: Vector2 in beside:
		_world._select_tool(Action.GARDEN)
		_world._begin_feature(origin + Vector2(8, 8))
		var marker: Dictionary = _world._aid_magnet_snap
		_check(not marker.is_empty() and marker.door.is_equal_approx(marker.edge + marker.outward * gap) and absf(marker.edge.distance_to(marker.door) - gap) < 0.01, "A garden beside a house marks a gap line from the wall to its own edge")
		_world._cancel_feature()

	# A house on a footpath's near side (its front GAP from the path): its garden at the side stays clear of the path.
	# The front line is shared, so the garden's front stops GAP short of the path; a garden centred on the house
	# depth would cross the path.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	await process_frame
	toolbar = _world._toolbar
	toolbar.grid_enabled = false
	toolbar.magnet_enabled = true
	var roadside := Main.RailFeature.new()
	roadside.kind = "cottage"
	roadside.position = Vector2(600, 356)
	roadside.world = _world
	_world.add_child(roadside)
	_world._features.append(roadside)
	var roadside_fp: Rect2 = roadside.placement_footprint()
	var roadside_art: Rect2 = roadside.art_bounds()
	_check(Main.BuildingAids.house_placement_valid(_world, roadside), "A house with its front GAP from a footpath is accepted")
	var left_side := Vector2(600 + roadside_art.position.x - gap - garden_fp.end.x, 356 + roadside_fp.end.y - garden_fp.end.y)
	var right_side := Vector2(600 + roadside_art.end.x + gap - garden_fp.position.x, 356 + roadside_fp.end.y - garden_fp.end.y)
	var path_edge := 400.0 - Main.Walkways.WIDTH * 0.5
	var centred := Main.Garden.new()
	centred.world = _world
	_world.add_child(centred)
	centred.position = Vector2(left_side.x, 356 + roadside_fp.get_center().y - garden_fp.get_center().y)
	_check(not Main.BuildingAids.plot_placement_valid(_world, centred), "A garden centred on the house depth would cross the footpath")
	_world.remove_child(centred)
	centred.free()
	_world._select_tool(Action.GARDEN)
	_world._begin_feature(left_side + Vector2(-8, 8))
	var side_plot: Node2D = _world._feature_preview
	_check(side_plot.position.is_equal_approx(left_side) and _world._feature_valid and _world._aid_magnet_snap.get("kind") == "house", "A garden beside a footpath house snaps level with the house front and stays valid")
	_check(side_plot.to_global(Vector2(0, garden_fp.end.y)).y <= path_edge - gap + 0.01, "The garden beside the footpath house stops GAP short of the path")
	_world._cancel_feature()
	_world._select_tool(Action.GARDEN)
	_world._begin_feature(right_side + Vector2(8, -8))
	side_plot = _world._feature_preview
	_check(side_plot.position.is_equal_approx(right_side) and _world._feature_valid and _world._aid_magnet_snap.get("kind") == "house", "The garden on the other side of the footpath house is valid too")
	_world._cancel_feature()

	# A lamp lock holds only inside release reach: a free footpath needs acquire reach, a held one keeps its side.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(100, 700), Vector2(900, 700)]), PackedVector2Array([Vector2(100, 200), Vector2(900, 200)])])
	await process_frame
	_check(Main.Lamp.snap_route(_world, Vector2(500, 305), true, {"kind": "walkway", "id": 0, "side": -1.0}).is_empty(), "A lamp lock on a distant footpath does not take a free footpath 105 units away")
	_world._walkways.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)]), PackedVector2Array([Vector2(100, 200), Vector2(900, 200)])])
	var held: Dictionary = Main.Lamp.snap_route(_world, Vector2(500, 290), true, {"kind": "walkway", "id": 0, "side": -1.0})
	_check(held.get("id") == 0 and held.get("locked") == true, "A locked footpath inside release reach wins over a nearer free footpath")
	var crossed: Dictionary = Main.Lamp.snap_route(_world, Vector2(500, 290), true, {"kind": "walkway", "id": 0, "side": 1.0})
	_check(crossed.get("id") == 1 and crossed.get("locked") == false, "A lock is lost once the finger crosses to the other side of its footpath")


func _grouped_toolbar() -> void:
	var toolbar = _world._toolbar
	for touch in [false, true]:
		root.size = Vector2i(320, 360) if touch else Vector2i(1280, 720)
		await process_frame
		await process_frame
		# The merged and new pickers; each group button keeps its fixed category icon.
		for group in [Action.RAIL_TOOLS, Action.WATER, Action.PLACES, Action.SIGNS, Action.LANDSCAPE]:
			var options: Array = Main.Toolbar.group_options(group)
			_check(options.all(func(option): return option not in Main.Toolbar.TOOLS), "Grouped tools have no duplicate buttons in main toolbar")
			# The winter-only snowman is hidden outside winter, so only the shown options are tapped.
			for option in options.filter(func(action): return toolbar._buttons[action].visible):
				var previous: int = _world._tool
				await TestSupport.select_tool(self, _world, group, touch)
				var panel: Rect2 = toolbar._group_panels[group].get_global_rect()
				_check(toolbar.group_menu_open(group) and _world._tool == previous and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel) and not panel.intersects(toolbar._panel.get_global_rect()) and not panel.intersects(toolbar._home.get_global_rect()), "Mouse/touch opens dropdown within playable viewport without changing tool")
				TestSupport.tap_button(self, _world, option, touch)
				_check(_world._tool == option and not toolbar.picker_open() and toolbar._buttons[group].selected and toolbar._buttons[group].icon_action == Main.Toolbar.GROUP_ICONS[group], "Choosing grouped tool closes picker and keeps the fixed group icon")
			await TestSupport.select_tool(self, _world, group, touch)
			var last: int = toolbar._group_last[group]
			_check(toolbar._buttons[last].selected, "Reopened dropdown highlights last chosen tool")
			TestSupport.tap_button(self, _world, group, touch)
			_check(not toolbar.picker_open(), "Tapping group again closes dropdown")
		await TestSupport.select_tool(self, _world, Action.ROADS, touch)
		await TestSupport.select_tool(self, _world, Action.RAIL_TOOLS, touch)
		_check(toolbar.group_menu_open(Action.RAIL_TOOLS) and not toolbar.group_menu_open(Action.ROADS), "Only one grouped picker stays open")
		var before := Main.HistoryState.capture(_world)
		for pressed in [true, false]:
			if touch: _touch(0, pressed, Vector2(20, 400))
			else: _mouse(pressed, Vector2(20, 150))
		_check(not toolbar.picker_open() and Main.HistoryState.capture(_world) == before, "Outside tap dismisses grouped picker without editing world")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	await _click_tool(Action.RAIL_TOOLS)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_check(not toolbar.picker_open(), "Escape dismisses train picker")
	await _click_tool(Action.RAIL_TOOLS)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(not toolbar.picker_open(), "Focus loss dismisses railway picker")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	await TestSupport.select_tool(self, _world, Action.RAIL_TOOLS, true)
	var previous_tool: int = _world._tool
	var train_option := _button_center(Action.TRAIN)
	_touch(0, true, train_option)
	_touch(1, true, Vector2(400, 180))
	_touch(1, false, Vector2(400, 180))
	_touch(0, false, train_option)
	_check(not toolbar.picker_open() and _world._tool == previous_tool and _world._tracks.is_empty() and _world._trains.is_empty(), "Second finger cancels a pending dropdown selection without placing objects")
	await _click_tool(Action.TRACK)


## Layout contract: twelve main buttons in their blocks, fixed group icons, and every
## picker opens above the bar inside the playable area in a normal and a compact window.
func _toolbar_layout() -> void:
	var toolbar = _world._toolbar
	_check(Main.Toolbar.TOOLS.size() == 12, "The main toolbar lists twelve buttons")
	for window in [Vector2i(1280, 720), Vector2i(560, 420)]:
		root.size = window
		await process_frame
		await process_frame
		var playable := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		var bar: Rect2 = toolbar._panel.get_global_rect()
		var main_rects: Array[Rect2] = []
		for action in Main.Toolbar.TOOLS:
			var rect: Rect2 = toolbar._buttons[action].get_global_rect()
			main_rects.append(rect)
			_check(bar.encloses(rect) and playable.encloses(rect), "Main button %d fits the bar at %s" % [action, window])
		_check(_no_overlaps(main_rects), "Main buttons do not overlap at %s" % [window])
		# Top row groups keep the original gaps: [2D, 3D, home] wide
		# [pause] wide [music, new world, ☰] — small within a group,
		# wide between groups, never evened out.
		var top_rects: Array[Rect2] = []
		for top_action in [Action.VIEW_MAP, Action.VIEW_3D, Action.HOME, Action.PAUSE, Action.MUSIC, Action.NEW_WORLD, Action.WORLD]: top_rects.append(toolbar._buttons[top_action].get_global_rect())
		var top_gaps: Array = []
		for i in top_rects.size() - 1: top_gaps.append(top_rects[i + 1].position.x - top_rects[i].end.x)
		var small_gaps := [top_gaps[0], top_gaps[1], top_gaps[4], top_gaps[5]]
		var wide_gaps := [top_gaps[2], top_gaps[3]]
		_check(small_gaps.all(func(gap): return is_equal_approx(gap, small_gaps[0])) and wide_gaps.all(func(gap): return is_equal_approx(gap, wide_gaps[0])) and wide_gaps[0] > small_gaps[0] + 0.5 * toolbar._ui_scale and _no_overlaps(top_rects) and top_rects.all(func(rect): return playable.encloses(rect)), "Top row keeps small within-group and larger between-group gaps at %s (%s)" % [window, top_gaps])
		# One row keeps the gaps and the transport plate; a narrow window wraps the buttons into two even rows.
		var single_row: bool = window.x >= 1000
		_check(toolbar._transport_band == single_row and toolbar._tool_spacers.size() == 3, "Transport plate and three gaps appear only in a single row at %s" % [window])
		for group in Main.Toolbar.GROUP_ROWS:
			_check(toolbar._buttons[group].icon_action == Main.Toolbar.GROUP_ICONS[group], "Group button keeps its fixed icon at %s" % [window])
			await TestSupport.select_tool(self, _world, group)
			var panel: Rect2 = toolbar._group_panels[group].get_global_rect()
			var option_rects: Array[Rect2] = []
			var rows := {}
			for action in Main.Toolbar.group_options(group):
				# Winter-only buttons (snowman, Sněhošlápek) are hidden outside winter: only shown buttons are laid out.
				if not toolbar._buttons[action].visible: continue
				var rect: Rect2 = toolbar._buttons[action].get_global_rect()
				option_rects.append(rect)
				rows[roundi(rect.position.y)] = true
			var shown_rows := 0
			for row in Main.Toolbar.GROUP_ROWS[group]:
				if row.any(func(action): return toolbar._buttons[action].visible): shown_rows += 1
			_check(toolbar.group_menu_open(group) and playable.encloses(panel), "Picker %d opens inside the playable area at %s" % [group, window])
			_check(not panel.intersects(bar) and panel.end.y <= bar.position.y, "Picker %d floats above the bar at %s" % [group, window])
			_check(_no_overlaps(option_rects) and option_rects.all(func(rect): return panel.encloses(rect)), "Picker %d buttons sit inside it without overlap at %s" % [group, window])
			_check(rows.size() == shown_rows, "Picker %d shows %d rows at %s" % [group, shown_rows, window])
			TestSupport.tap_button(self, _world, group)
			await process_frame
			_check(not toolbar.picker_open(), "Tapping the group button closes picker %d at %s" % [group, window])


	# At 320x360 the row still fits on screen: both gaps shrink together
	# (the wide gap staying wider) before the buttons themselves shrink.
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	var tiny_rects: Array[Rect2] = []
	for top_action in [Action.VIEW_MAP, Action.VIEW_3D, Action.HOME, Action.PAUSE, Action.MUSIC, Action.NEW_WORLD, Action.WORLD]: tiny_rects.append(toolbar._buttons[top_action].get_global_rect())
	var tiny_gaps: Array = []
	for i in tiny_rects.size() - 1: tiny_gaps.append(tiny_rects[i + 1].position.x - tiny_rects[i].end.x)
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(tiny_rects[0].merge(tiny_rects.back())) and _no_overlaps(tiny_rects) and tiny_gaps[2] > tiny_gaps[0] and tiny_gaps[3] > tiny_gaps[4], "Top row fits 320x360 with the wide gap still wider than the small one (%s)" % [tiny_gaps])
	_check(not toolbar._zoom_control.get_global_rect().intersects(tiny_rects[0]), "Top row does not overlap the zoom control at 320x360")
	# The FPS readout sits clear of the map button at this width too.
	toolbar.set_performance_text("60 FPS")
	toolbar.set_performance_info(true)
	await process_frame
	_check(toolbar._performance_label.visible and not toolbar._performance_label.get_global_rect().intersects(tiny_rects[0]), "FPS readout does not overlap the map button at 320x360")
	toolbar.set_performance_info(false)
	toolbar.set_performance_text("")
	toolbar.set_performance_text("60 FPS")
	toolbar.set_performance_info(true)
	await process_frame
	toolbar.activate(Action.WORLD)
	await process_frame
	_check(not toolbar._performance_label.visible, "FPS readout hides while a panel is open at 320x360")
	toolbar.set_performance_text("61 FPS")
	_check(not toolbar._performance_label.visible, "Fresh FPS text does not show the readout again under an open panel")
	toolbar.close_menus()
	await process_frame
	_check(toolbar._performance_label.visible, "FPS readout returns under the top row after the panel closes")
	toolbar.set_performance_info(false)
	toolbar.set_performance_text("")
	# With the Christmas button offered, all eight top-row buttons are
	# sized together and still fit on screen without overlapping.
	toolbar.set_christmas(true, false)
	await create_timer(2.2).timeout
	await process_frame
	var eight_rects: Array[Rect2] = []
	for top_action in [Action.CHRISTMAS, Action.VIEW_MAP, Action.VIEW_3D, Action.HOME, Action.PAUSE, Action.MUSIC, Action.NEW_WORLD, Action.WORLD]: eight_rects.append(toolbar._buttons[top_action].get_global_rect())
	var eight_min: float = eight_rects[0].size.x
	for rect in eight_rects: eight_min = minf(eight_min, rect.size.x)
	_check(_no_overlaps(eight_rects) and eight_rects.all(func(rect): return Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(rect)) and eight_min >= 33.0 * toolbar._ui_scale and eight_rects.all(func(rect): return is_equal_approx(rect.size.x, eight_rects[0].size.x)), "All eight top buttons fit 320x360 together at one size (%s px)" % [eight_rects[0].size.x])
	toolbar.set_christmas(false, false)
	await process_frame
	root.size = Vector2i(1280, 720)
	await process_frame


## The Semafor tool sits in the Doprava row between STOP and the eraser;
## choosing it lights the junctions for signals (not for signs).
func _traffic_light_toolbar() -> void:
	var toolbar = _world._toolbar
	_check(Main.Toolbar.GROUP_ROWS[Action.SIGNS] == [[Action.SIGN_MAIN, Action.SIGN_STOP, Action.TRAFFIC_LIGHT, Action.SIGN_ERASE]], "Doprava row holds the traffic light between STOP and the eraser")
	_check(Main.Toolbar.SIGN_ACTIONS.get(Action.TRAFFIC_LIGHT) == "traffic_light", "The traffic light tool maps to its sign action name")
	await TestSupport.select_tool(self, _world, Action.SIGNS)
	TestSupport.tap_button(self, _world, Action.TRAFFIC_LIGHT)
	await process_frame
	_check(_world._tool == Action.TRAFFIC_LIGHT and toolbar._buttons[Action.SIGNS].selected and toolbar._buttons[Action.SIGNS].icon_action == Action.SIGNS, "Choosing Semafor from Doprava selects the traffic light tool and keeps the group icon")
	_check(_world._roads.traffic_lights_shown and not _world._roads.signs_shown, "With Semafor chosen the junctions light for signals, not for signs")
	_world._select_tool(Action.SIGN_MAIN)
	await process_frame
	_check(_world._roads.signs_shown and not _world._roads.traffic_lights_shown, "Choosing a sign tool again lights the junctions for signs only")


func _compact_aid_slots() -> void:
	var toolbar = _world._toolbar
	var old_size := root.size
	for window in [Vector2i(1280, 720), Vector2i(568, 320), Vector2i(360, 270)]:
		root.size = window
		await process_frame
		await process_frame
		_world._select_tool(Action.COTTAGE)
		var grid: Rect2 = toolbar._buttons[Action.GRID_AID].get_global_rect()
		var magnet: Rect2 = toolbar._buttons[Action.MAGNET_AID].get_global_rect()
		var menu: Rect2 = toolbar._reset.get_global_rect()
		var bar: Rect2 = toolbar._panel.get_global_rect()
		var panel: Rect2 = toolbar._aid_panel.get_global_rect()
		var history: Rect2 = toolbar._buttons[Action.UNDO].get_global_rect().merge(toolbar._buttons[Action.REDO].get_global_rect())
		var area := root.get_visible_rect()
		_check(area.encloses(panel) and panel.encloses(grid) and panel.encloses(magnet) and _no_overlaps([panel, menu, bar]), "Aid panel fits without overlapping the toolbars: %s" % [window])
		_check(grid.end.x < magnet.position.x and is_equal_approx(grid.position.y, magnet.position.y) and is_equal_approx(panel.get_center().x, history.get_center().x) and panel.end.y < bar.position.y, "Aid row is centered above Undo and Redo")
		_check(toolbar.action_at(grid.get_center()) == Action.GRID_AID and toolbar.action_at(magnet.get_center()) == Action.MAGNET_AID, "Both aid slots receive their own input")
		var gap := grid.get_center().lerp(magnet.get_center(), 0.5)
		_check(toolbar.contains(gap) and toolbar.action_at(gap) == Action.BLOCKED, "A tap between the visible aids stays in the panel")
		_world._select_tool(Action.ROAD)
		var side: Rect2 = toolbar._buttons[Action.SIDEWALK_AID].get_global_rect()
		_check(toolbar._buttons[Action.GRID_AID].get_global_rect() == grid and toolbar._buttons[Action.SIDEWALK_AID].is_visible_in_tree() and not toolbar._buttons[Action.MAGNET_AID].is_visible_in_tree(), "Grid slot stays fixed and the hidden Magnet leaves no gap for the Sidewalk aid")
		_check(side.position.y == grid.position.y and is_equal_approx(side.position.x, grid.end.x + 4.0 * toolbar._ui_scale), "The Sidewalk aid takes the slot right after Grid")
		if window == Vector2i(568, 320):
			toolbar._zoom_control.present(0.8)
			_check(not toolbar._aid_panel.is_visible_in_tree() and toolbar._zoom_control.contains(grid.get_center()), "Zoom briefly takes precedence when it overlaps the aid panel")
			toolbar._zoom_control.dismiss()
			_check(toolbar._aid_panel.is_visible_in_tree() and toolbar._buttons[Action.GRID_AID].get_global_rect() == grid, "Aid panel returns to the same slot after zoom")
		if window == Vector2i(360, 270):
			_world._select_tool(Action.HAND)
			toolbar.set_hand_magnet_visible(true)
			toolbar.update_remove(true, Vector2.ZERO)
			var carried_panel: Rect2 = toolbar._aid_panel.get_global_rect()
			_check(area.encloses(carried_panel) and not carried_panel.intersects(toolbar._remove.get_global_rect()) and not toolbar.remove_contains(carried_panel.get_center()), "The Magnet and drop target fit together while carrying a house")
			toolbar.update_remove(false, Vector2.ZERO)
			toolbar.set_hand_magnet_visible(false)
	root.size = old_size
	await process_frame
	await process_frame
	_world._select_tool(Action.TRACK)

func _no_overlaps(rects: Array[Rect2]) -> bool:
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if rects[i].intersects(rects[j]): return false
	return true


func _placement_previews() -> void:
	for touch in [false, true]:
		for action in [Action.TRAIN, Action.CAR, Action.CAT]:
			_world = await TestSupport.fresh_world(self, _world, true, true)
			_draw_route(430)
			_world._roads.replace([PackedVector2Array([Vector2(200, 560), Vector2(1100, 560)])])
			if Main.Toolbar.CHARACTER_ACTIONS.has(action): await _click_tool(Action.PASSENGERS)
			await _click_tool(action)
			var point := Vector2(700, 430) if action == Action.TRAIN else (Vector2(700, 573) if action == Action.CAR else Vector2(700, 250))
			var before := Main.WorldStore.capture(_world)
			var depth := _world._history.size()
			if touch: _touch(0, true, _screen(point))
			else: _mouse(true, _screen(point))
			var preview = _world._placement_preview
			_check(not preview.plan.is_empty() and preview.plan.valid and Main.WorldStore.capture(_world) == before and _world._history.size() == depth, "Placement preview leaves world, save and history untouched: %s / touch=%s" % [action, touch])
			if preview.plan.is_empty():
				_world._cancel_interaction()
				continue
			point.x += 30
			if touch: _touch_drag(0, _screen(point))
			else: _motion(_screen(point))
			var destination: Vector2 = preview.plan.poses[0].position
			if action == Action.TRAIN: _check(preview.plan.poses.size() == 4, "Train preview includes the entire formation")
			if touch: _touch(0, false, _screen(point))
			else: _mouse(false, _screen(point))
			var placed: Vector2 = _world._trains[0].cars[0].global_position if action == Action.TRAIN else (_world._cars[0].position if action == Action.CAR else _world._cargo[-1].global_position)
			_check(placed.distance_to(destination) < 0.01 and preview.plan.is_empty(), "Mouse/touch release places exactly at the preview and removes the ghost")
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_draw_route(430)
	await _click_tool(Action.TRAIN)
	_mouse(true, Vector2(700, 150))
	_check(not _world._placement_preview.plan.valid and _world._placement_preview.plan.reason == "missing", "Missing rail shows a required-track picture before release")
	_mouse(false, Vector2(700, 150))
	_check(_world._trains.is_empty() and not _world._placement_preview.plan.is_empty(), "Rejected placement leaves a brief world-space explanation")
	_world._placement_preview._process(1)
	_check(_world._placement_preview.plan.is_empty() and not _world._placement_preview.is_processing(), "Rejection feedback expires and stops processing")
	_mouse(true, Vector2(700, 430))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(_world._placement_preview.plan.is_empty(), "Focus loss removes pending placement artwork")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_world._place_train(Vector2(600, 430))
	TestSupport.settle_animations(self)
	await _click_tool(Action.TRAIN)
	_mouse(true, Vector2(710, 430))
	_check(not _world._placement_preview.plan.valid and _world._placement_preview.plan.reason == "occupied" and not _world._placement_preview.plan.blockers.is_empty(), "Whole-formation overlap highlights the existing obstruction before release")
	_world._cancel_interaction()
	await _click_tool(Action.PASSENGERS)
	await _click_tool(Action.DOG)
	var wagon = _world._trains[0].cars[1]
	_mouse(true, wagon.global_position)
	_check(_world._placement_preview.plan.valid and _world._placement_preview.plan.poses[0].position.is_equal_approx(wagon.global_position), "Passenger preview snaps to the actual empty wagon seat")
	_mouse(false, wagon.global_position)
	_check(_world._cargo[-1].get_parent() == wagon, "Passenger release uses the preview's destination")
	await _click_tool(Action.TRAIN)
	_mouse(true, Vector2(710, 430))
	_check(not _world._placement_preview.plan.valid, "Stationary placement pointer starts above an occupied train span")
	var train = _world._trains[0]
	train.park_at(train._length)
	_world._process(0.11)
	_check(_world._placement_preview.plan.valid and _world._trains.size() == 1, "Held preview refreshes when another train frees the route without moving the pointer")
	_world._cancel_interaction()
	for action in [Action.TRAIN, Action.CAT]:
		if Main.Toolbar.CHARACTER_ACTIONS.has(action): await _click_tool(Action.PASSENGERS)
		await _click_tool(action)
		var before := Main.WorldStore.capture(_world)
		var depth := _world._history.size()
		var point := Vector2(710, 430) if action == Action.TRAIN else Vector2(710, 250)
		_touch(0, true, point)
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = true
		root.push_input(key, true)
		_touch(0, false, point)
		_check(_world._placement_preview.plan.is_empty() and Main.WorldStore.capture(_world) == before and _world._history.size() == depth, "Escape cancels placement artwork and release without changing the world")


func _assert_preview_bridges_match_fresh(pieces: Array, label: String, valid := true) -> void:
	_world._roads.set_preview(pieces, valid)
	var cached: Array = _world._roads.bridges.duplicate(true)
	_world._roads.refresh(true, false)
	var fresh: Array = _world._roads.bridges.duplicate(true)
	_check(cached == fresh, label)


func _road_preview_bridge_cache() -> void:
	_world._select_tool(Action.ROAD)
	_world._roads.replace([])
	_world._streams.replace([])
	_world._streams.lakes = []
	_world._streams.pools = []
	var r_wet := PackedVector2Array([Vector2(180, 320), Vector2(540, 320)])
	var r_dry := PackedVector2Array([Vector2(180, 560), Vector2(540, 560)])
	var stream_a := PackedVector2Array([Vector2(360, 200), Vector2(360, 440)])
	var stream_b := PackedVector2Array([Vector2(360, 480), Vector2(360, 680)])
	var preview_piece := PackedVector2Array([Vector2(700, 220), Vector2(960, 220)])
	var crossing_preview := PackedVector2Array([Vector2(240, 250), Vector2(480, 250)])
	_world._streams.replace([stream_a])
	_world._roads.replace([r_wet, r_dry])
	var before_water := Main.HistoryState.capture(_world)
	_world._roads.set_preview([preview_piece])
	var committed_bridge: Array = _world._roads.bridges.duplicate(true)
	_check(committed_bridge.size() == 1 and committed_bridge[0].road == 0, "Road preview keeps bridge on crossing road with cache primed")
	_assert_preview_bridges_match_fresh([PackedVector2Array([Vector2(700, 220), Vector2(980, 220)])], "Repeated road preview matches fresh bridge intervals")
	# Extending the last preview piece across water adds only the preview bridge; invalid or cleared preview removes only that bridge.
	_world._roads.set_preview([crossing_preview], true)
	var preview_bridges: Array = _world._roads.bridges.duplicate(true)
	_check(preview_bridges.size() == 2 and preview_bridges[0] == committed_bridge[0] and preview_bridges[1].road == 2, "Preview crossing stream adds only the drawn preview bridge")
	_assert_preview_bridges_match_fresh([crossing_preview], "Crossing preview bridge matches fresh calculation")
	_world._roads.set_preview([crossing_preview], false)
	_check(_world._roads.bridges == committed_bridge, "Invalid preview removes only the drawn preview bridge")
	_assert_preview_bridges_match_fresh([crossing_preview], "Invalid preview matches fresh calculation", false)
	_world._roads.set_preview([crossing_preview], true)
	_world._roads.set_preview([])
	_check(_world._roads.bridges == committed_bridge, "Cancelling road preview removes only the drawn preview bridge")
	# Water preview updates bridges and invalidates cached entries.
	_world._streams.set_preview(stream_b)
	_assert_preview_bridges_match_fresh([preview_piece], "Stream preview invalidates road bridge preview cache")
	_world._streams.set_preview(PackedVector2Array())
	_assert_preview_bridges_match_fresh([preview_piece], "Clearing stream preview drops preview bridge from road preview")
	# Lazy ensure_index() when lakes change directly without calling streams.refresh().
	_world._roads.set_preview([preview_piece])
	_world._streams.lakes = [PackedVector2Array([Vector2(310, 520), Vector2(410, 520), Vector2(410, 600), Vector2(310, 600)])]
	_assert_preview_bridges_match_fresh([preview_piece], "Lazy water index rebuild invalidates bridge cache consistently across all curves")
	_world._streams.lakes = []
	_world._streams.refresh()
	# Swapping road order and modifying interior road geometry must recompute road indices and spans.
	_world._roads.set_preview([preview_piece])
	_world._roads.paths = [r_dry, r_wet]
	_assert_preview_bridges_match_fresh([preview_piece], "Swapped road order updates bridge road indices cleanly")
	_world._roads.replace([r_dry, r_wet])
	_assert_preview_bridges_match_fresh([preview_piece], "Replaced road order matches fresh bridge calculation")
	_world._roads.paths = [PackedVector2Array([Vector2(180, 560), Vector2(360, 320), Vector2(540, 560)]), r_wet]
	_assert_preview_bridges_match_fresh([preview_piece], "Changed interior road vertex misses bridge cache")
	# Erasing part of a crossing road and Undo restore exact bridge state.
	_world._roads.replace([r_wet, r_dry])
	_world._roads.set_preview([preview_piece])
	_world._roads.erase(Vector2(360, 320), Vector2(360, 320), 64)
	_assert_preview_bridges_match_fresh([preview_piece], "Erasing road segment over stream invalidates bridge preview cache")
	_world._roads.set_preview([preview_piece])
	Main.HistoryState.apply(_world, before_water)
	_assert_preview_bridges_match_fresh([preview_piece], "Undo restore keeps road preview bridge cache coherent")
	_world._roads.set_preview([])


## Records every call of a drawing, so two drawings can be compared call by call.
class CallRecorder extends RefCounted:
	var calls: Array = []

	func draw_polyline(points: PackedVector2Array, color: Color, width := -1.0, antialiased := false) -> void:
		calls.append(["polyline", points, color, width, antialiased])

	func draw_circle(center: Vector2, radius: float, color: Color, filled := true, width := -1.0, antialiased := false) -> void:
		calls.append(["circle", center, radius, color, filled, width, antialiased])

	func draw_multiline(points: PackedVector2Array, color: Color, width := -1.0, antialiased := false) -> void:
		calls.append(["multiline", points, color, width, antialiased])

	func add_triangles(indices: PackedInt32Array, points: PackedVector2Array, colors: PackedColorArray) -> void:
		calls.append(["triangles", indices, points, colors])


## The road drawing as it was before the cached geometry: every road, bridge and marking is worked out from the network.
func _reference_road_draw(canvas, network, bridges: Array, winter: bool) -> void:
	var shoulder := Color("d7ded4") if winter else Color("c6bea4")
	var pavement := Color("aaaeb0") if winter else Color("a8a397")
	var outlines: Array = network.curves.map(func(curve): return DrawBatch.simplify(curve.get_baked_points()))
	for points in outlines: RoadArt.Stroke.ribbon(canvas, points, RoadArt.SHOULDER, shoulder)
	for bridge in bridges:
		var curve: Curve2D = network.curves[bridge.road]
		RoadArt.Stroke.ribbon(canvas, RoadArt._piece(curve, bridge.interval), 72, Color("ad8f65"))
		var length := curve.get_baked_length()
		var at: float = bridge.interval.x
		var planks := PackedVector2Array()
		while at <= bridge.interval.y:
			var sample := curve.sample_baked_with_rotation(fposmod(at, length) if at > length else at)
			planks.append_array(PackedVector2Array([sample.origin - sample.y * 34, sample.origin + sample.y * 34]))
			at += 16
		if not planks.is_empty(): canvas.draw_multiline(planks, Color("d6bd8d"), 3, true)
	for points in outlines: RoadArt.Stroke.ribbon(canvas, points, RoadArt.WIDTH, pavement)
	var junctions: Array = network.junctions
	var markings := PackedVector2Array()
	for road in network.curves.size():
		var curve: Curve2D = network.curves[road]
		var length: float = curve.get_baked_length()
		var start := 24.0
		while start + 20 < length - 12:
			var a: Vector2 = curve.sample_baked(start)
			var b: Vector2 = curve.sample_baked(start + 20)
			var covered := false
			for id in network.candidates(a, b):
				var segment: Dictionary = network.segments[id]
				if segment.road >= road or absf((b - a).normalized().dot((segment.b - segment.a).normalized())) < 0.866: continue
				if Geometry2D.get_closest_point_to_segment((a + b) * 0.5, segment.a, segment.b).distance_to((a + b) * 0.5) < RoadArt.WIDTH * 0.5:
					covered = true
					break
			if not covered and not junctions.any(func(point): return Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point) < 42):
				markings.append(a)
				markings.append(b)
			start += 48
	if not markings.is_empty(): canvas.draw_multiline(markings, Color("eee7d5"), 2, true)
	for bridge in bridges:
		var curve: Curve2D = network.curves[bridge.road]
		var length := curve.get_baked_length()
		var sides := [PackedVector2Array(), PackedVector2Array()]
		var steps := maxi(1, ceili((bridge.interval.y - bridge.interval.x) / 8))
		for i in steps + 1:
			var at := lerpf(bridge.interval.x, bridge.interval.y, float(i) / steps)
			var sample := curve.sample_baked_with_rotation(fposmod(at, length) if at > length else at)
			var taper := smoothstep(0, 18, minf(at - bridge.interval.x, bridge.interval.y - at))
			for side in 2: sides[side].append(sample.origin + sample.y * (-1 if side == 0 else 1) * lerpf(29, 35, taper))
		for points in sides:
			var railing := PackedVector2Array()
			for i in points.size() - 1:
				var mid: Vector2 = (points[i] + points[i + 1]) * 0.5
				if junctions.any(func(point): return point.distance_to(mid) < 42) or network.near(mid, RoadArt.WIDTH * 0.5 + 3, bridge.road): continue
				railing.append(points[i])
				railing.append(points[i + 1])
			if not railing.is_empty(): canvas.draw_multiline(railing, Color("cbb080"), 4, true)
			var posts := DrawBatch.new()
			for i in range(2, points.size() - 2, 3):
				if junctions.any(func(point): return point.distance_to(points[i]) < 42) or network.near(points[i], RoadArt.WIDTH * 0.5 + 3, bridge.road): continue
				posts.circle(points[i], 3.5, Color("927b5b"))
				posts.circle(points[i] - Vector2.ONE, 2, Color("ead5a7"))
			posts.paint(canvas)


## Compares the current drawing with the original one, uncached and cached, in summer and winter.
func _check_road_drawing(label: String) -> void:
	var roads = _world._roads
	for winter in [false, true]:
		var season := "winter" if winter else "summer"
		var reference := CallRecorder.new()
		_reference_road_draw(reference, roads.network, roads.bridges, winter)
		var live := CallRecorder.new()
		RoadArt.draw_roads(live, roads.network, roads.bridges, winter)
		var cached := CallRecorder.new()
		RoadArt.draw_roads(cached, roads.network, roads.bridges, winter, roads.road_art_cache())
		_check(not reference.calls.is_empty() and live.calls == reference.calls, "%s: uncached drawing matches the original (%s)" % [label, season])
		_check(cached.calls == reference.calls, "%s: cached drawing matches the original (%s)" % [label, season])


func _road_art_cache_matches_drawing() -> void:
	# Two committed roads cross two streams (bridges); a third road crosses both.
	_world._select_tool(Action.ROAD)
	_world._roads.replace([])
	_world._streams.replace([])
	_world._streams.lakes = []
	_world._streams.pools = []
	_world._streams.replace([PackedVector2Array([Vector2(360, 200), Vector2(360, 440)]), PackedVector2Array([Vector2(360, 480), Vector2(360, 680)])])
	var wet := PackedVector2Array([Vector2(180, 320), Vector2(540, 320)])
	var dry := PackedVector2Array([Vector2(180, 560), Vector2(540, 560)])
	var cross := PackedVector2Array([Vector2(250, 200), Vector2(250, 700)])
	_world._roads.replace([wet, dry, cross])
	_check_road_drawing("Committed roads with bridges")
	var cache = _world._roads.road_art_cache()
	_world._roads.set_preview([PackedVector2Array([Vector2(700, 220), Vector2(960, 220)])])
	_check(_world._roads.road_art_cache() == cache, "A preview keeps the committed drawing cache")
	_check_road_drawing("Preview far from bridges")
	_world._roads.set_preview([PackedVector2Array([Vector2(420, 480), Vector2(420, 640)])])
	_check_road_drawing("Preview crossing a committed road beside bridges")
	_world._roads.set_preview([PackedVector2Array([Vector2(330, 260), Vector2(330, 380)])])
	_check_road_drawing("Preview crossing a bridge road beside its deck")
	_world._roads.set_preview([PackedVector2Array([Vector2(340, 300), Vector2(380, 300)])])
	_check_road_drawing("Preview running beside a bridge railing")
	_world._roads.set_preview([PackedVector2Array([Vector2(330, 260), Vector2(330, 380)])], false)
	_check_road_drawing("Invalid preview crossing a bridge road")
	_world._roads.set_preview([])
	_check_road_drawing("Cancelled preview")
	# A cache first built while a preview crosses a road is still the committed one.
	_world._roads.replace([wet, dry])
	_world._roads.set_preview([PackedVector2Array([Vector2(330, 260), Vector2(330, 380)])])
	_check_road_drawing("Cache built during a preview crossing a bridge road")
	_check(_world._roads.road_art_cache().count == 2, "The cache counts only the committed roads")
	_world._roads.set_preview([])
	# Moving a stream changes the bridges of the committed roads, not the roads themselves.
	_world._streams.replace([PackedVector2Array([Vector2(300, 200), Vector2(300, 440)]), PackedVector2Array([Vector2(360, 480), Vector2(360, 680)])])
	_check_road_drawing("Moved stream changes the committed bridges")
	_world._streams.replace([PackedVector2Array([Vector2(360, 200), Vector2(360, 440)]), PackedVector2Array([Vector2(360, 480), Vector2(360, 680)])])
	# Committed changes and history restore drop the cache and draw the new roads.
	var before_cross := Main.HistoryState.capture(_world)
	_world._roads.replace([wet, dry, cross])
	_check(_world._roads.road_art_cache() != cache, "Committed roads changed: the cache is rebuilt")
	_check_road_drawing("Committed roads with a bridge after the change")
	_world._roads.replace([wet])
	_check_road_drawing("Committed roads reduced to one bridge road")
	Main.HistoryState.apply(_world, before_cross)
	_check_road_drawing("Undo restores the drawing of the committed roads")
	_world._roads.replace([wet, dry, cross])
	_world._roads.set_preview([PackedVector2Array([Vector2(330, 260), Vector2(330, 380)])])
	_check_road_drawing("Preview after the committed change still matches")
	_world._roads.set_preview([])


## Original `can_add`: every station and feature is tested at every point of the stroke.
func _reference_can_add(roads, points: PackedVector2Array) -> bool:
	var total := points.size()
	var length := StreamsScript.length(points)
	for path in roads.paths:
		total += path.size()
		length += StreamsScript.length(path)
	if roads.paths.size() >= Main.Roads.MAX_PATHS or points.size() > Main.Roads.MAX_POINTS or total > Main.Roads.MAX_TOTAL_POINTS or length > Main.Roads.MAX_LENGTH: return false
	var joins: Dictionary = {}
	if points.size() >= 2:
		for side in 2:
			var point := points[0] if side == 0 else points[-1]
			for id in roads.network.candidates(point, point):
				var segment: Dictionary = roads.network.segments[id]
				if segment.road >= roads.paths.size() or Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b).distance_to(point) > 1: continue
				if not joins.has(segment.road): joins[segment.road] = [false, false]
				joins[segment.road][side] = true
	var leaves_corridor := false
	for point in points:
		if not roads.network.near(point, RoadArt.SHOULDER, -1, roads.paths.size()):
			leaves_corridor = true
			break
	var self_buckets: Dictionary = {}
	var offsets: Array[float] = [0.0]
	for i in points.size() - 1: offsets.append(offsets[-1] + points[i].distance_to(points[i + 1]))
	var closed := points.size() > 2 and points[0].is_equal_approx(points[-1])
	if closed and offsets[-1] < PI * RoadArt.SHOULDER: return false
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		for id in roads.network.candidates(a, b):
			var segment: Dictionary = roads.network.segments[id]
			if segment.road < roads.paths.size() and Main.Roads.overlaps(a, b, segment.a, segment.b, RoadArt.WIDTH): return false
			if segment.road < roads.paths.size() and Main.Roads.shares_corridor(a, b, segment.a, segment.b, RoadArt.SHOULDER):
				var along := (offsets[i] + offsets[i + 1]) * 0.5
				var ends: Array = joins.get(segment.road, [false, false])
				if not leaves_corridor or not ((ends[0] and along <= Main.Roads.BLEND * 1.5) or (ends[1] and offsets[-1] - along <= Main.Roads.BLEND * 1.5)): return false
		var own_candidates: Dictionary = {}
		var cells := RoadNetwork.cells(a, b)
		for cell in cells:
			for j in self_buckets.get(cell, []): own_candidates[j] = true
		for j in own_candidates:
			if Main.Roads.overlaps(a, b, points[j], points[j + 1], RoadArt.WIDTH): return false
			var separation: float = offsets[i] - offsets[j + 1]
			if closed: separation = minf(separation, offsets[-1] - separation)
			if separation > RoadArt.SHOULDER and Main.Roads.shares_corridor(a, b, points[j], points[j + 1], RoadArt.SHOULDER): return false
			var crossing = Geometry2D.segment_intersects_segment(a, b, points[j], points[j + 1])
			if crossing != null:
				var loop: float = offsets[i] + a.distance_to(crossing) - offsets[j] - points[j].distance_to(crossing)
				if closed: loop = minf(loop, offsets[-1] - loop)
				if loop > 1 and loop < PI * RoadArt.SHOULDER: return false
		for cell in cells:
			if not self_buckets.has(cell): self_buckets[cell] = []
			self_buckets[cell].append(i)
		var steps := maxi(1, ceili(a.distance_to(b) / 8))
		for step in steps + 1:
			var point := a.lerp(b, float(step) / steps)
			for station in roads.world._all_stations():
				if station.bounds_rect().grow(RoadArt.SHOULDER * 0.5).has_point(station.to_local(point)): return false
			for feature in roads.world._features:
				var zone: Rect2 = Main.Roads.blocking_rect(feature)
				if zone.has_area() and Main.Roads._in_blocking_zone(feature, point, zone): return false
				if feature.kind == "tunnel" and feature._spine_distance(feature.to_local(point)) < Main.RailFeature.HILL_HALF_WIDTH + RoadArt.SHOULDER * 0.5: return false
	return not roads.conflicts_rail(points)


## Original `find_blockers`: every station and feature is tested at every point of every piece.
func _reference_find_blockers(roads, pieces: Array) -> Dictionary:
	var zones: Dictionary = {}
	var spots: Array[Vector2] = []
	for piece in pieces:
		var points: PackedVector2Array = piece.points
		for anchor in [piece.get("start", {}), piece.get("end", {})]:
			if roads._crowds_stop(anchor): spots.append(anchor.position)
		for i in points.size() - 1:
			var steps := maxi(1, ceili(points[i].distance_to(points[i + 1]) / 8))
			for step in steps + 1:
				var point := points[i].lerp(points[i + 1], float(step) / steps)
				for station in roads.world._all_stations():
					var area: Rect2 = station.bounds_rect().grow(RoadArt.SHOULDER * 0.5)
					if area.has_point(station.to_local(point)): zones[station] = Main.Roads._zone_polygon(station, area)
				for feature in roads.world._features:
					var zone: Rect2 = Main.Roads.blocking_rect(feature)
					if zone.has_area() and Main.Roads._in_blocking_zone(feature, point, zone): zones[feature] = Main.Roads._zone_polygon(feature, zone)
					elif feature.kind == "tunnel" and feature._spine_distance(feature.to_local(point)) < Main.RailFeature.HILL_HALF_WIDTH + RoadArt.SHOULDER * 0.5:
						if spots.is_empty() or spots[-1].distance_to(point) > 24: spots.append(point)
			for spot in roads.rail_conflicts(points):
				if spots.is_empty() or spots[-1].distance_to(spot) > 24: spots.append(spot)
	return {"zones": zones.values(), "spots": spots}


## Places an obstacle in the test world; stations and features are both checked by the road tools.
func _place_obstacle(node, at: Vector2, turn: float, station := false) -> void:
	if not station: node.world = _world
	_world.add_child(node)
	node.position = at
	node.rotation = turn
	if station: _world._stations.append(node)
	else: _world._features.append(node)


func _road_obstacles_match_reference() -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_world._roads.replace([PackedVector2Array([Vector2(120, 600), Vector2(1200, 600)])])
	_world._streams.replace([])
	await process_frame
	var roads = _world._roads
	var cottage := Main.RailFeature.new()
	cottage.kind = "cottage"
	_place_obstacle(cottage, Vector2(330, 325), 0.37)
	var tower := Main.RailFeature.new()
	tower.kind = "cottage"
	_place_obstacle(tower, Vector2(900, 200), 1.1)
	var tunnel := Main.RailFeature.new()
	tunnel.kind = "tunnel"
	_place_obstacle(tunnel, Vector2(600, 500), 0.5)
	var lamp := Main.Lamp.new()
	_place_obstacle(lamp, Vector2(300, 380), 0.0)
	var yard := Main.Garden.new()
	_place_obstacle(yard, Vector2(1000, 450), 0.2)
	var play := Main.Playground.new()
	_place_obstacle(play, Vector2(700, 150), 0.0)
	var terminal := Main.BusTerminal.new()
	_place_obstacle(terminal, Vector2(1100, 250), 0.0)
	var stop := Main.BusStop.new()
	_place_obstacle(stop, Vector2(450, 250), 0.3)
	var station := Main.Station.new()
	_place_obstacle(station, Vector2(820, 420), 0.5, true)
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261205
	var centers := [Vector2(330, 325), Vector2(900, 200), Vector2(600, 500), Vector2(300, 380), Vector2(1000, 450), Vector2(700, 150), Vector2(1100, 250), Vector2(450, 250), Vector2(820, 420), Vector2(640, 640)]
	var mismatches := 0
	var blocked := 0
	var clear := 0
	var zone_hits := 0
	var spot_hits := 0
	# Wide strokes around the obstacles, tight ones that graze their edges, then strokes in open ground.
	for spread in [220.0, 45.0, 90.0]:
		for _trial in 160:
			var center: Vector2 = centers[rng.randi() % centers.size()] if spread < 90.0 else Vector2(rng.randf_range(40, 1240), rng.randf_range(40, 680))
			var points := PackedVector2Array()
			for _corner in rng.randi_range(2, 4):
				points.append(center + Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread)))
			var ours: bool = roads.can_add(points)
			if ours != _reference_can_add(roads, points): mismatches += 1
			if ours: clear += 1
			else: blocked += 1
			var pieces := [{"points": points}]
			var found: Dictionary = roads.find_blockers(pieces)
			var expected := _reference_find_blockers(roads, pieces)
			if found.zones != expected.zones or found.spots != expected.spots: mismatches += 1
			if not expected.zones.is_empty(): zone_hits += 1
			if not expected.spots.is_empty(): spot_hits += 1
	_check(mismatches == 0, "Stroke checks with stations, houses, tunnels, lamps, gardens and terminals match the original can_add and find_blockers")
	_check(blocked > 60 and clear > 60 and zone_hits > 60 and spot_hits > 10, "The random strokes cover blocked and clear strokes, zones and tunnel spots (%d blocked, %d clear, %d zones, %d spots)" % [blocked, clear, zone_hits, spot_hits])


## A road stroke being drawn changes the clearance only where it lies: the rail index and the railside
## stay built, the trees under the stroke go and come back, and a committed road takes the full update.
func _road_preview_clearance() -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	var roads = _world._roads
	var landscape = _world._landscape
	roads.replace([])
	_world._streams.replace([])
	_world._streams.lakes = []
	_world._streams.pools = []
	var track := Main.Track.new()
	track.add_point(Vector2(180, 700))
	track.add_point(Vector2(1100, 700))
	track.finalize()
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	# A manual crossing on the track: the stroke below crosses it, so the crossing's flags change during the preview.
	var crossing := Main.RailFeature.new()
	crossing.world = _world
	crossing.kind = "crossing"
	crossing.attached_track = track
	crossing.dock_offset = 420.0
	crossing.transform = track.global_transform * track.curve.sample_baked_with_rotation(420.0)
	_world.add_child(crossing)
	_world._features.append(crossing)
	landscape.paint_segment(Vector2(60, 400), Vector2(1220, 400), "forest")
	landscape.paint_segment(Vector2(60, 560), Vector2(1220, 560), "forest")
	var cells: Array = []
	for y in range(3, 16):
		for x in range(0, 26):
			if landscape.cells.has(Vector2i(x, y)): cells.append(Vector2i(x, y))
	var decor := func() -> Array:
		var result: Array = []
		for cell in cells: result.append(landscape._decorations(cell, landscape.cells[cell]).duplicate(true))
		return result
	var fresh := func() -> Array:
		landscape._decor_cache.clear()
		return decor.call()
	var trees := func(items: Array) -> int:
		var total := 0
		for cell_items in items: total += cell_items.size()
		return total
	landscape.invalidate_clearance()
	landscape._build_clearance_index()
	landscape._start_railside()
	while not landscape._railside_builder.run(2000): pass
	landscape._finish_railside()
	var baseline: Array = fresh.call()
	_check(trees.call(baseline) > 0 and not landscape._index_dirty and not landscape._railside_dirty, "Preview check starts with a built rail index and railside (%d trees)" % trees.call(baseline))

	var stroke := PackedVector2Array([Vector2(600, 300), Vector2(600, 900)])
	roads.set_preview([stroke])
	var under_stroke: Array = decor.call()
	_check(not landscape._index_dirty and not landscape._railside_dirty, "Drawing a road keeps the rail index and the railside")
	_check(under_stroke == fresh.call(), "Trees under a preview road match a fresh clearance")
	_check(trees.call(under_stroke) < trees.call(baseline), "The preview road clears the trees beside it (%d -> %d)" % [trees.call(baseline), trees.call(under_stroke)])
	_check(landscape._clearance_shapes == landscape._capture_clearance_shapes(), "The preview update leaves the same shapes as a full capture")

	roads.set_preview([PackedVector2Array([Vector2(900, 300), Vector2(900, 900)])])
	_check(not landscape._index_dirty and not landscape._railside_dirty and decor.call() == fresh.call(), "Moving the preview updates its new surroundings only")
	roads.set_preview([stroke], false)
	_check(not landscape._index_dirty and decor.call() == baseline, "An invalid preview leaves the world as it was")
	roads.set_preview([])
	_check(not landscape._index_dirty and not landscape._railside_dirty and decor.call() == baseline, "Cancelling the preview brings the trees back")
	_check(landscape._clearance_shapes == landscape._capture_clearance_shapes(), "Cancelling the preview leaves the same shapes as a full capture")

	roads.set_preview([stroke])
	roads.commit(stroke, {}, {})
	roads.preview = []
	roads.refresh()
	_check(landscape._index_dirty and landscape._railside_dirty, "A committed road takes the full clearance update")
	_check(decor.call() == fresh.call() and trees.call(decor.call()) < trees.call(baseline), "A committed road keeps the trees cleared")

	# Committed paths changed without a refresh: the quick update must not trust its old shapes.
	landscape._index_dirty = false
	landscape._railside_dirty = false
	roads.paths = [PackedVector2Array([Vector2(100, 200), Vector2(1200, 200)])]
	landscape.invalidate_road_preview()
	_check(landscape._index_dirty and landscape._railside_dirty, "Committed paths that changed without a refresh still get the full update")


## Unchanged roads keep their Curve2D through a rebuild, and the network matches a fresh build.
func _road_network_reuses_curves() -> void:
	var first_road := PackedVector2Array([Vector2(0, 0), Vector2(300, 0), Vector2(300, 200)])
	var second_road := PackedVector2Array([Vector2(0, 100), Vector2(300, 100)])
	var third_road := PackedVector2Array([Vector2(100, -200), Vector2(100, 400)])
	var moved_second := PackedVector2Array([Vector2(0, 100), Vector2(300, 140)])
	var network := RoadNetwork.new()
	network.rebuild([first_road, second_road])
	var kept: Curve2D = network.curves[0]
	var replaced: Curve2D = network.curves[1]
	network.rebuild([first_road, moved_second, third_road])
	_check(is_same(network.curves[0], kept), "An unchanged road keeps the same Curve2D across a rebuild")
	_check(not is_same(network.curves[1], replaced) and network.curves[1].get_point_position(1) == Vector2(300, 140), "A changed road gets a new Curve2D with its new points")
	_check(network.curves[2].point_count == 2 and network.curves[2].get_point_position(0) == Vector2(100, -200), "An added road gets its own Curve2D")
	var fresh := RoadNetwork.new()
	fresh.rebuild([first_road, moved_second, third_road])
	var same := _same_geometry(network, fresh) and network.segments == fresh.segments
	var baked := true
	for road in fresh.curves.size(): baked = baked and network.curves[road].get_baked_points() == fresh.curves[road].get_baked_points()
	_check(same and baked, "The reused network is the same as a fresh one (nodes, edges, junctions, baked curves)")
	network.rebuild([third_road])
	_check(network.curves.size() == 1 and network.curves[0].get_point_position(0) == Vector2(100, -200) and not is_same(network.curves[0], kept), "A road that moves to a new index gets a new Curve2D")


## The same edges (with their end positions and lengths) and junctions, whatever order the nodes were numbered in.
func _same_geometry(a, b) -> bool:
	var edges_a: Array = a.edges.map(func(edge): return [edge.road, edge.start, edge.end, edge.length, a.nodes[edge.from].position, a.nodes[edge.to].position])
	var edges_b: Array = b.edges.map(func(edge): return [edge.road, edge.start, edge.end, edge.length, b.nodes[edge.from].position, b.nodes[edge.to].position])
	var same_edges: bool = edges_a.size() == edges_b.size() and edges_a.all(func(row): return edges_b.has(row))
	var same_junctions: bool = a.junctions.size() == b.junctions.size() and a.junctions.all(func(point): return b.junctions.has(point))
	return same_edges and same_junctions and a.road_lengths == b.road_lengths


## can_add and find_blockers keep the cached road totals, the empty-stretch skip and the reference answers
## on long committed roads, loops, hairpins, zigzags and strokes beside obstacles.
func _road_can_add_matches_reference() -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	var roads = _world._roads
	var long_roads: Array = []
	for row in 30: long_roads.append(PackedVector2Array([Vector2(60, 200 + row * 150), Vector2(8060, 200 + row * 150)]))
	roads.replace(long_roads)
	_world._streams.replace([])
	await process_frame
	var cottage := Main.RailFeature.new()
	cottage.kind = "cottage"
	_place_obstacle(cottage, Vector2(3150, 6000), 0.3)
	var lamp := Main.Lamp.new()
	_place_obstacle(lamp, Vector2(5000, 5800), 0.0)
	var station := Main.Station.new()
	_place_obstacle(station, Vector2(7000, 6600), 0.5, true)
	await process_frame
	var loop := PackedVector2Array()
	for k in 25: loop.append(Vector2(4500, 6600) + Vector2.from_angle(TAU * k / 24.0) * 150.0)
	var strokes: Array = [
		PackedVector2Array([Vector2(100, 5000), Vector2(9000, 5000)]),
		PackedVector2Array([Vector2(100, 5000), Vector2(29000, 5000)]),
		PackedVector2Array([Vector2(100, 5300), Vector2(9800, 5300), Vector2(9800, 5600), Vector2(100, 5600)]),
		PackedVector2Array([Vector2(3000, 5800), Vector2(3400, 5800), Vector2(3000, 5800)]),
		PackedVector2Array([Vector2(3000, 6000), Vector2(3300, 6060), Vector2(3000, 6120), Vector2(3300, 6180)]),
		PackedVector2Array([Vector2(3000, 6000), Vector2(3300, 6000), Vector2(3300, 6330), Vector2(3000, 6330)]),
		loop,
		PackedVector2Array([Vector2(100, 200), Vector2(9000, 200)]),
		PackedVector2Array([Vector2(4000, 180), Vector2(4000, 300)]),
		PackedVector2Array([Vector2(2900, 5950), Vector2(3200, 6050)]),
		PackedVector2Array([Vector2(4900, 5750), Vector2(5100, 5850)]),
	]
	var compare := func(stroke_points: PackedVector2Array) -> Array:
		var ours: bool = roads.can_add(stroke_points)
		var reference: bool = _reference_can_add(roads, stroke_points)
		var found: Dictionary = roads.find_blockers([{"points": stroke_points}])
		var expected := _reference_find_blockers(roads, [{"points": stroke_points}])
		return [ours == reference and found.zones == expected.zones and found.spots == expected.spots, ours]
	var sums := 0
	var length := 0.0
	for path in roads.paths:
		sums += path.size()
		length += StreamsScript.length(path)
	roads.can_add(strokes[0])
	_check(roads._extent_points == sums and is_equal_approx(roads._extent_length, length), "The cached totals of committed roads match the direct sums (%d points, %.0f px)" % [sums, length])
	var mismatches := 0
	var accepted := 0
	var refused := 0
	for stroke in strokes:
		var result: Array = compare.call(stroke)
		if not result[0]: mismatches += 1
		if result[1]: accepted += 1
		else: refused += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261206
	for _trial in 160:
		var center := Vector2(rng.randf_range(60, 9000), rng.randf_range(5000, 6700))
		var points := PackedVector2Array()
		for _corner in rng.randi_range(2, 6): points.append(center + Vector2(rng.randf_range(-400, 400), rng.randf_range(-400, 400)))
		var result: Array = compare.call(points)
		if not result[0]: mismatches += 1
		if result[1]: accepted += 1
		else: refused += 1
	# Paths changed directly, without a refresh: the cached totals follow the paths they describe.
	roads.paths = long_roads.slice(0, 10)
	var short_sums := 0
	for path in roads.paths: short_sums += path.size()
	var stale: Array = compare.call(strokes[0])
	_check(stale[0] and roads._extent_points == short_sums, "Changed committed paths refresh the cached totals before a stroke is judged")
	_check(mismatches == 0, "Strokes on long roads, loops, hairpins, zigzags and beside obstacles match the reference can_add and find_blockers")
	_check(accepted > 20 and refused > 20, "The strokes are both accepted and refused (%d accepted, %d refused)" % [accepted, refused])


## Sidewalk aid (Action.SIDEWALK_AID): toolbar state, planner geometry and obstacles, and a real stroke with its undo.
func _sidewalk_aids() -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	var toolbar = _world._toolbar
	_world._select_tool(Action.ROAD)
	await process_frame
	var button = toolbar._buttons[Action.SIDEWALK_AID]
	_check(button.is_visible_in_tree() and not button.selected and toolbar.sidewalk_mode == 0, "Sidewalk aid shows for the road tool and starts off")
	var history_size: int = _world._history.size()
	TestSupport.tap_button(self, _world, Action.SIDEWALK_AID)
	await process_frame
	_check(toolbar.sidewalk_mode == 1 and button.selected, "A tap on the sidewalk aid lays footpaths on the right first")
	toolbar.activate(Action.SIDEWALK_AID)
	var two := [toolbar.sidewalk_mode, button.selected]
	toolbar.activate(Action.SIDEWALK_AID)
	var off := [toolbar.sidewalk_mode, button.selected]
	_check(two == [2, true] and off == [0, false], "Sidewalk aid cycles right, both sides, off")
	_check(_world._history.size() == history_size, "Changing the sidewalk aid is not an undo step")
	_world._select_tool(Action.FOREST_ROAD)
	await process_frame
	_check(not button.is_visible_in_tree(), "Sidewalk aid stays hidden for forest roads")
	_world._select_tool(Action.TRACK)
	await process_frame
	_check(not button.is_visible_in_tree(), "Sidewalk aid stays hidden for rails")

	# Planner: the right side of an eastbound road lies 40 units south of its axis, the left side 40 north.
	var straight := {"points": PackedVector2Array([Vector2(200, 300), Vector2(800, 300)])}
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var right: Array = RoadSidewalks.plan(_world, [straight], 1)
	_check(right.size() == 1 and _all_at_y(right[0], 340.0) and right[0][0].is_equal_approx(Vector2(200, 340)) and right[0][-1].is_equal_approx(Vector2(800, 340)), "One side lays one footpath on the right of an eastbound road")
	var both: Array = RoadSidewalks.plan(_world, [straight], 2)
	_check(both.size() == 2 and _all_at_y(both[0], 340.0) and _all_at_y(both[1], 260.0), "Both sides lay a footpath on each side of the road")
	_check(RoadSidewalks.plan(_world, [straight], 0).is_empty(), "Mode 0 lays no footpath")

	# A gentle curve keeps a constant distance; a sharp corner never runs into its own road.
	var curved := PackedVector2Array()
	for i in 61:
		var angle := PI + PI * 0.5 * i / 60.0
		curved.append(Vector2(500, 600) + Vector2(cos(angle), sin(angle)) * 300.0)
	var bend: Array = RoadSidewalks.plan(_world, [{"points": curved}], 2)
	var bend_ok := bend.size() == 2
	for path in bend:
		for point in path:
			if absf(_distance_to_polyline(point, curved) - 40.0) > 1.5: bend_ok = false
	_check(bend_ok and bend[0].size() > 20, "Footpaths follow a gentle curve at a constant distance")
	var corner := PackedVector2Array([Vector2(200, 300), Vector2(600, 300), Vector2(600, 500)])
	var sharp: Array = RoadSidewalks.plan(_world, [{"points": corner}], 2)
	var sharp_clear := not sharp.is_empty()
	for path in sharp:
		for point in path:
			if _distance_to_polyline(point, corner) < 36.0: sharp_clear = false
	_check(sharp_clear, "A footpath never runs into its own road at a sharp corner")

	# Obstacles: a crossing road, water, a rail bed and an existing footpath on the same line.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([PackedVector2Array([Vector2(500, 100), Vector2(500, 500)])])
	var across: Array = RoadSidewalks.plan(_world, [straight], 1)
	var across_ok := across.size() == 2
	for path in across:
		for point in path:
			if absf(point.x - 500.0) < 42.0: across_ok = false
	_check(across_ok, "A footpath stops short of a crossing road and never crosses it")
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._streams.replace([PackedVector2Array([Vector2(500, 150), Vector2(500, 550)])])
	# Where the road bridges the stream, the footpath is pushed out past the bridge railing and crosses on a footbridge.
	var wet: Array = RoadSidewalks.plan(_world, [straight], 1)
	var wet_ok := wet.size() == 1
	for path in wet:
		for point in path:
			if absf(point.x - 500.0) < 52.0 and absf(point.y - 300.0) < 53.0: wet_ok = false
	_check(wet_ok, "A footpath beside a road bridge over a stream is pushed out past the railing")
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var rail := Main.Track.new()
	rail.add_point(Vector2(150, 372))
	rail.add_point(Vector2(850, 372))
	rail.finalize()
	_world._track_layer.add_child(rail)
	_world._tracks.append(rail)
	_check(RoadSidewalks.plan(_world, [straight], 1).is_empty(), "A footpath keeps off the rail bed")
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._walkways.replace([PackedVector2Array([Vector2(200, 340), Vector2(800, 340)])])
	_check(RoadSidewalks.plan(_world, [straight], 1).is_empty(), "A footpath already on the same line is not laid twice")
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var yard := Main.Garden.new()
	yard.world = _world
	yard.position = Vector2(500, 250)
	_world.add_child(yard)
	# Without the yard in the world the plan does lay a footpath across its
	# fence line, so the guarded plan below cannot pass on an empty result.
	var baseline: Array = RoadSidewalks.plan(_world, [straight], 2)
	var baseline_crosses := false
	for path in baseline:
		if Main.FigureWalks.path_crosses_yard_fence(path, yard): baseline_crosses = true
	_check(baseline_crosses, "Without the yard a generated footpath would cross its fence line")
	_world._features.append(yard)
	var fenced_plan: Array = RoadSidewalks.plan(_world, [straight], 2)
	var fence_ok := true
	for path in fenced_plan:
		if Main.FigureWalks.path_crosses_yard_fence(path, yard): fence_ok = false
	_check(fence_ok, "A generated footpath never crosses a garden fence outside its gate")

	# An end within reach of a footpath joins it; a footpath beyond a crossing road is not reached.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._walkways.replace([PackedVector2Array([Vector2(815, 200), Vector2(815, 400)])])
	var joined: Array = RoadSidewalks.plan(_world, [straight], 1)
	# The join runs a few units past the footpath, so the walking graph cuts it there.
	_check(joined.size() == 1 and joined[0][-1].distance_to(Vector2(815, 340)) <= 4.0, "A footpath end joins a footpath within reach")

	# The network limits: a full footpath count lays no new footpath, but the road itself is still laid.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var many: Array = []
	for i in Walkways.MAX_PATHS:
		many.append(PackedVector2Array([Vector2(-900, -900 - 30 * i), Vector2(-880, -900 - 30 * i)]))
	_world._walkways.replace(many)
	_check(RoadSidewalks.plan(_world, [straight], 1).is_empty(), "The footpath count limit stops new footpaths")

	# Input: a real stroke lays the road and its footpaths in one step; one Undo and one Redo take and bring back all of them.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	_world._select_tool(Action.ROAD)
	await process_frame
	var roads_before: int = _world._roads.paths.size()
	_mouse(true, _screen(Vector2(200, 300)))
	_motion(_screen(Vector2(500, 300)))
	_motion(_screen(Vector2(800, 300)))
	var previewed: int = _world._walkways.preview_paths.size()
	var laid_during: int = _world._walkways.paths.size()
	_mouse(false, _screen(Vector2(800, 300)))
	_check(previewed == 2 and laid_during == 0, "Both footpaths preview while the road is drawn and none is laid yet")
	_check(_world._roads.paths.size() == roads_before + 1 and _world._walkways.paths.size() == 2 and _world._walkways.preview_paths.is_empty(), "Release lays the road and both footpaths")
	_check(_world._walkways.crossings.roads.is_empty(), "Footpaths beside a road show no zebra crossing")
	await _click_tool(Action.UNDO)
	_check(_world._roads.paths.size() == roads_before and _world._walkways.paths.is_empty(), "One Undo takes away the road and both footpaths")
	await _click_tool(Action.REDO)
	_check(_world._roads.paths.size() == roads_before + 1 and _world._walkways.paths.size() == 2, "One Redo brings back the road and both footpaths")

	# A cancelled stroke clears its preview and lays nothing.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.sidewalk_mode = 1
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(200, 300)))
	_motion(_screen(Vector2(800, 300)))
	_check(_world._walkways.preview_paths.size() == 1, "A single footpath previews beside the dragged road")
	_world._cancel_interaction()
	_check(_world._walkways.preview_paths.is_empty() and _world._walkways.paths.is_empty() and _world._roads.paths.is_empty(), "A cancelled stroke clears the footpath preview and lays nothing")

	# The network limit on the whole stroke: the road is laid, no footpath fits.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._walkways.replace(many)
	_world._toolbar.sidewalk_mode = 2
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(200, 300)))
	_motion(_screen(Vector2(800, 300)))
	_mouse(false, _screen(Vector2(800, 300)))
	_check(_world._roads.paths.size() == 1 and _world._walkways.paths.size() == Walkways.MAX_PATHS, "A road is laid even when no footpath fits the network limit")

	# An existing footpath stays as it was when a new road crosses it.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var existing := PackedVector2Array([Vector2(200, 420), Vector2(800, 420)])
	_world._walkways.replace([existing])
	_world._toolbar.sidewalk_mode = 2
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(500, 150)))
	_motion(_screen(Vector2(500, 400)))
	_motion(_screen(Vector2(500, 600)))
	_mouse(false, _screen(Vector2(500, 600)))
	_check(not _world._walkways.paths.is_empty() and _world._walkways.paths[0] == existing, "An existing footpath stays unchanged when a new road crosses it")
	# The new footpaths meet the existing one only where they join it: near their ends, never running along it.
	var kept_off := true
	for path in _world._walkways.paths.slice(1):
		for i in path.size():
			if absf(path[i].y - 420.0) >= 13.9: continue
			if path[i].distance_to(path[0]) > 24.0 and path[i].distance_to(path[-1]) > 24.0: kept_off = false
	_check(kept_off, "New footpaths beside a crossing road meet the existing footpath only at their joins")

	# A house beside the road keeps its entrance clear; a footpath beside it is not taken for the house's entrance footpath.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = false
	_drag_place(Action.COTTAGE, Vector2(500, 372))
	_check(_world._features.size() == 1, "A house is placed beside the road for the footpath check")
	var house = _world._features[-1]
	var door: Vector2 = BuildingAids.entrance_start(house)
	var beside: Array = RoadSidewalks.plan(_world, [straight], 1)
	var clear_of_door := true
	for path in beside:
		for point in path:
			if point.distance_to(door) < 16.0: clear_of_door = false
	_check(clear_of_door, "A footpath beside a house keeps clear of its entrance")
	_world._walkways.replace(beside + [PackedVector2Array([Vector2(480, 340), Vector2(500, 340)])])
	_check(BuildingAids.own_entrance_paths(_world, house).is_empty(), "Moving a house by Hand leaves the footpath beside it alone")


## Footpaths that join each other in the walking graph: road extensions, T and X corners, an oblique junction,
## an entrance footpath, a stroke drawn with its footpaths previewed, and the duplicate and limit protections.
func _sidewalk_network() -> void:
	# A road continued past its end: the new footpath runs on along its line and joins the footpath of the old road.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var old_road := PackedVector2Array([Vector2(200, 300), Vector2(480, 300)])
	var old_walks: Array = RoadSidewalks.plan(_world, [{"points": old_road}], 1)
	_world._walkways.replace(old_walks)
	_world._roads.replace([old_road])
	var extension: Array = RoadSidewalks.plan(_world, [{"points": PackedVector2Array([Vector2(500, 300), Vector2(800, 300)])}], 1)
	_check(extension.size() == 1 and extension[0][0].is_equal_approx(Vector2(480, 340)), "An extended footpath starts at the end of the footpath of the old road")
	_world._walkways.replace(old_walks + extension)
	_check(_routed(Vector2(300, 340), Vector2(700, 340)), "The extended footpath joins the old footpath in the walking graph")
	_check(_world._walkways.paths.slice(0, old_walks.size()) == old_walks, "The old footpath stays unchanged by the extension")

	# T junction: a branch to the north of the main road meets the main footpath on each of its sides, and no connector crosses the main road.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var main := PackedVector2Array([Vector2(200, 300), Vector2(800, 300)])
	var main_walks: Array = RoadSidewalks.plan(_world, [{"points": main}], 2)
	_world._walkways.replace(main_walks)
	_world._roads.replace([main])
	var branch := PackedVector2Array([Vector2(500, 300), Vector2(500, 100)])
	var branch_walks: Array = RoadSidewalks.plan(_world, [{"points": branch}], 2)
	_world._roads.replace([main, branch])
	_world._walkways.replace(main_walks + branch_walks)
	_check(branch_walks.size() == 2, "A branch lays one footpath on each side of its north part")
	_check(_routed(Vector2(540, 150), Vector2(700, 260)) and _routed(Vector2(460, 150), Vector2(300, 260)), "Both corners of the T join the main footpath on their own side")
	_check(not _routed(Vector2(540, 150), Vector2(300, 340)), "A T corner does not reach the main footpath on the far side of the main road")
	_check(not _crosses_roads(branch_walks, [main, branch]) and _world._walkways.crossings.roads.is_empty(), "A T junction lays no connector across a road and no zebra crossing")

	# X junction: the crossing road joins the four footpaths of the main road, one corner each.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var cross := PackedVector2Array([Vector2(500, 100), Vector2(500, 500)])
	_world._walkways.replace(main_walks)
	_world._roads.replace([main])
	var cross_walks: Array = RoadSidewalks.plan(_world, [{"points": cross}], 2)
	_world._roads.replace([main, cross])
	_world._walkways.replace(main_walks + cross_walks)
	_check(cross_walks.size() == 4, "An X junction lays four footpaths, one between each road end and the main road")
	_check(_routed(Vector2(540, 150), Vector2(700, 260)) and _routed(Vector2(460, 150), Vector2(300, 260)) and _routed(Vector2(540, 450), Vector2(700, 340)) and _routed(Vector2(460, 450), Vector2(300, 340)), "Each of the four corners of an X junction joins the main footpath on its side")
	_check(not _crosses_roads(cross_walks, [main, cross]) and _world._walkways.crossings.roads.is_empty(), "No footpath of an X junction crosses either road")

	# Oblique junction at 45 degrees: the branch's right-hand footpath meets the main north footpath at an angle.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var diagonal := PackedVector2Array([Vector2(600, 300), Vector2(450, 150)])
	_world._walkways.replace(main_walks)
	_world._roads.replace([main])
	var diagonal_walks: Array = RoadSidewalks.plan(_world, [{"points": diagonal}], 2)
	_world._roads.replace([main, diagonal])
	_world._walkways.replace(main_walks + diagonal_walks)
	_check(diagonal_walks.size() >= 1 and _routed(Vector2(522.2, 165.6), Vector2(700, 260)), "A footpath beside a 45-degree road joins the main footpath")
	_check(not _crosses_roads(diagonal_walks, [main, diagonal]), "A footpath beside an oblique junction crosses no road")

	# An entrance footpath that ends just short of the new road's footpath is joined by it.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var entrance := PackedVector2Array([Vector2(640, 420), Vector2(640, 350)])
	_world._walkways.replace([entrance])
	var beside_entrance: Array = RoadSidewalks.plan(_world, [{"points": main}], 1)
	_world._walkways.replace([entrance] + beside_entrance)
	_check(beside_entrance.size() >= 1 and _routed(Vector2(600, 340), Vector2(680, 340)), "A footpath beside a road joins an entrance footpath")
	_check(_world._walkways.paths[0] == entrance, "The entrance footpath stays unchanged")

	# A footpath drawn by hand, ending on the line of a new road, is joined by the new footpath beyond its end.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var hand := PackedVector2Array([Vector2(200, 340), Vector2(470, 340)])
	_world._walkways.replace([hand])
	var beside_hand: Array = RoadSidewalks.plan(_world, [{"points": main}], 1)
	_world._walkways.replace([hand] + beside_hand)
	_check(beside_hand.size() == 1 and _routed(Vector2(300, 340), Vector2(700, 340)), "A footpath beside a road joins a hand-drawn footpath that ends on its line")
	_check(_world._walkways.paths[0] == hand, "The hand-drawn footpath stays unchanged")

	# A stroke drawn over an existing T: the preview is exactly what the release lays, and the footpaths already there stay.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	# The walkways keep the array they are given, so the release appends to a copy, not to main_walks.
	_world._walkways.replace(main_walks.duplicate())
	_world._roads.replace([main])
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(500, 100)))
	_motion(_screen(Vector2(500, 200)))
	_motion(_screen(Vector2(500, 300)))
	var previewed: Array = _world._walkways.preview_paths.duplicate(true)
	_mouse(false, _screen(Vector2(500, 300)))
	var committed: Array = _world._walkways.paths.slice(main_walks.size())
	_check(not previewed.is_empty() and committed == previewed, "The preview of a stroke equals the footpaths that its release lays")
	_check(_world._walkways.paths.slice(0, main_walks.size()) == main_walks, "Footpaths already there stay unchanged when a stroke is laid beside them")

	# Duplicates: a stroke that is already footpathed lays no second footpath beside it.
	_check(RoadSidewalks.plan(_world, [{"points": branch}], 2).is_empty(), "A stroke already footpathed lays no duplicate footpath")

	# Limits: with only two footpaths of room left, a junction lays at most two of them.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var filler: Array = []
	for i in Walkways.MAX_PATHS - 4:
		filler.append(PackedVector2Array([Vector2(-900, -900 - 30 * i), Vector2(-880, -900 - 30 * i)]))
	_world._walkways.replace(main_walks + filler)
	_world._roads.replace([main])
	var limited: Array = RoadSidewalks.plan(_world, [{"points": cross}], 2)
	_check(limited.size() == 2 and _world._walkways.paths.size() + limited.size() <= Walkways.MAX_PATHS, "A junction lays no more footpaths than the network has room for")


## Footpaths beside a road that crosses a stream: pushed out past the road bridge's railing, they cross the stream on
## footbridges. A lake, a pond, a house or a stream running along them still stops them, and never on the water.
func _sidewalk_streams() -> void:
	var road := PackedVector2Array([Vector2(200, 300), Vector2(800, 300)])
	var stream := PackedVector2Array([Vector2(500, 100), Vector2(500, 600)])

	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._streams.replace([stream])
	var walks: Array = RoadSidewalks.plan(_world, [{"points": road}], 2)
	_world._walkways.replace(walks)
	_check(walks.size() == 2 and _world._walkways.crossings.bridges.size() == 2, "Both footpaths cross the stream on a footbridge each")
	var pushed := true
	for path in walks:
		for point in path:
			if absf(point.x - 500.0) < 40.0 and absf(absf(point.y - 300.0) - RoadSidewalks.STREAM_OFFSET) > 0.5: pushed = false
			if absf(point.x - 500.0) < 52.0 and absf(point.y - 300.0) < 53.0: pushed = false
	_check(pushed, "Over the stream the footpaths keep 54 from the road, past the road bridge's railing")
	_check(_routed(Vector2(400, 354), Vector2(600, 354)) and _routed(Vector2(400, 246), Vector2(600, 246)), "Each footpath stays connected across the stream")
	_check(not _routed(Vector2(500, 354), Vector2(500, 246)), "The footpaths on the two sides of the road stay apart")

	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._streams.replace([stream])
	var lake := PackedVector2Array([Vector2(470, 330), Vector2(530, 330), Vector2(530, 380), Vector2(470, 380)])
	_world._streams.lakes = [lake]
	var around_lake: Array = RoadSidewalks.plan(_world, [{"points": road}], 2)
	var in_lake := false
	for path in around_lake:
		if not Geometry2D.intersect_polyline_with_polygon(path, lake).is_empty(): in_lake = true
	_check(not around_lake.is_empty() and not in_lake, "A lake on the stream stops the footpath at its shore")

	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._streams.replace([stream])
	_world._streams.pools = [Vector2(500, 354)]
	var around_pond: Array = RoadSidewalks.plan(_world, [{"points": road}], 2)
	var in_pond := false
	for path in around_pond:
		if _world._deck_crosses_pond(path, "walk"): in_pond = true
	_check(_world._streams.pond_banks().size() == 1, "The pond is made on the stream for the footpath check")
	_check(not around_pond.is_empty() and not in_pond, "A pond on the stream stops the footpath at its bank")

	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = false
	_world._streams.replace([stream])
	_drag_place(Action.COTTAGE, Vector2(560, 372))
	_check(_world._features.size() == 1, "A house is placed beside the stream road")
	var house = _world._features[-1]
	var footprint: Rect2 = house.placement_footprint().grow(16.0)
	var around_house: Array = RoadSidewalks.plan(_world, [{"points": road}], 2)
	var inside_house := false
	for path in around_house:
		for point in path:
			if footprint.has_point(house.get_global_transform().affine_inverse() * point): inside_house = true
	_check(not around_house.is_empty() and not inside_house, "A footpath pushed out over the stream keeps clear of a house beside it")

	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._streams.replace([PackedVector2Array([Vector2(200, 340), Vector2(800, 340)])])
	var along_stream: Array = RoadSidewalks.plan(_world, [{"points": road}], 1)
	var in_water := false
	for path in along_stream:
		for point in path:
			if absf(point.y - 340.0) < 20.0: in_water = true
	_check(not in_water, "A footpath never runs through the water of a stream beside it")


## Footpaths beside an existing road (Stage E): a stroke that rides a road lays the footpaths it lacks, planned together with
## the stroke's new pieces; the road, its junctions, signs and history stay as they are when nothing new is laid.
## Each stroke is planned by the road planner itself (`Roads.plan_stroke`), so the preview and the release are the same plan.
func _sidewalks_on_existing_roads() -> void:
	var east := PackedVector2Array([Vector2(200, 300), Vector2(800, 300)])
	var ride_east := PackedVector2Array([Vector2(250, 300), Vector2(750, 300)])

	# One side of an existing road is the right of the stroke: eastbound south, westbound north; both sides lay both.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([east])
	var ride: Dictionary = _world._roads.plan_stroke(ride_east, {}, {}, false)
	_check(ride.pieces.is_empty() and ride.ridden.size() == 1, "A stroke along an existing road makes no new piece and rides the road once")
	var eastbound: Array = RoadSidewalks.plan(_world, ride.ridden, 1)
	_check(eastbound.size() == 1 and _all_at_y(eastbound[0], 340.0) and eastbound[0][0].is_equal_approx(Vector2(250, 340)) and eastbound[0][-1].is_equal_approx(Vector2(750, 340)), "An eastbound stroke lays the footpath on its right, south of the road, from start to end of the stroke")
	var back: Dictionary = _world._roads.plan_stroke(PackedVector2Array([Vector2(750, 300), Vector2(250, 300)]), {}, {}, false)
	var westbound: Array = RoadSidewalks.plan(_world, back.ridden, 1)
	_check(westbound.size() == 1 and _all_at_y(westbound[0], 260.0) and westbound[0][0].is_equal_approx(Vector2(750, 260)), "A westbound stroke lays the footpath on its right, north of the road")
	var both: Array = RoadSidewalks.plan(_world, ride.ridden, 2)
	_check(both.size() == 2 and _all_at_y(both[0], 340.0) and _all_at_y(both[1], 260.0), "The both-sides mode lays a footpath on each side of an existing road")

	# A side that already has a footpath is not laid twice; a partly footpathed side gets only its missing part.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([east])
	_world._walkways.replace([PackedVector2Array([Vector2(200, 340), Vector2(800, 340)])])
	var other_side: Array = RoadSidewalks.plan(_world, ride.ridden, 2)
	_check(other_side.size() == 1 and _all_at_y(other_side[0], 260.0), "Both sides lay only the side that has no footpath yet")
	_world._walkways.replace([PackedVector2Array([Vector2(200, 340), Vector2(450, 340)])])
	var missing: Array = RoadSidewalks.plan(_world, ride.ridden, 1)
	var only_missing: bool = missing.size() == 1 and _all_at_y(missing[0], 340.0) and missing[0][-1].is_equal_approx(Vector2(750, 340))
	for path in missing:
		for point in path:
			if point.x < 446.0: only_missing = false
	_check(only_missing, "A partly footpathed side lays only the missing part, without a duplicate")

	# A curve keeps its footpaths at a constant distance from the axis along the whole ridden stretch.
	var curved := PackedVector2Array()
	for i in 61:
		var angle := PI + PI * 0.5 * i / 60.0
		curved.append(Vector2(500, 600) + Vector2(cos(angle), sin(angle)) * 300.0)
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([curved])
	var around: Dictionary = _world._roads.plan_stroke(curved, {}, {}, false)
	var bend_walks: Array = RoadSidewalks.plan(_world, around.ridden, 2)
	var bend_ok: bool = bend_walks.size() == 2 and around.pieces.is_empty()
	for path in bend_walks:
		for point in path:
			if absf(_distance_to_polyline(point, curved) - 40.0) > 1.5: bend_ok = false
	_check(bend_ok and bend_walks[0].size() > 20, "A ridden curve keeps its footpaths 40 units from the axis all along the stretch")

	# A loop ridden all the way round gets one footpath round it, through its seam.
	var ring := PackedVector2Array()
	for i in 49:
		ring.append(Vector2(500, 500) + Vector2(cos(TAU * i / 48.0), sin(TAU * i / 48.0)) * 150.0)
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([ring])
	var loop_stroke: Dictionary = _world._roads.plan_stroke(ring, {}, {}, true)
	var loop_walks: Array = RoadSidewalks.plan(_world, loop_stroke.ridden, 1)
	var round_length := 0.0
	for path in loop_walks: round_length += Walkways.length(path)
	_check(loop_stroke.ridden.size() == 1 and loop_walks.size() == 1 and round_length > 0.9 * TAU * 110.0, "A loop ridden all the way round gets one footpath round it, through its seam")

	# A U-turn with its arms 60 apart: the far arm blocks the footpath between the arms, the outside stays laid.
	var u := PackedVector2Array([Vector2(200, 300), Vector2(600, 300), Vector2(600, 360), Vector2(200, 360)])
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([u])
	var u_ride: Dictionary = _world._roads.plan_stroke(PackedVector2Array([Vector2(200, 300), Vector2(600, 300)]), {}, {}, false)
	var u_walks: Array = RoadSidewalks.plan(_world, u_ride.ridden, 2)
	var between := false
	for path in u_walks:
		for point in path:
			if absf(point.y - 340.0) < 1.0 and point.x > 240.0 and point.x < 560.0: between = true
	_check(not between and _covers(u_walks, Vector2(300, 260)), "The far arm of a U-turn keeps a footpath out from between its arms")

	# T junction: the free side of the main road runs on past the branch; the branch side stops short of it.
	var branch := PackedVector2Array([Vector2(500, 300), Vector2(500, 100)])
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([east, branch])
	var through: Dictionary = _world._roads.plan_stroke(east, {}, {}, false)
	var t_walks: Array = RoadSidewalks.plan(_world, through.ridden, 2)
	_check(_covers(t_walks, Vector2(500, 340)) and _covers(t_walks, Vector2(420, 340)) and _covers(t_walks, Vector2(580, 340)), "The free side of a T junction runs on past the branch without a gap")
	_check(not _covers(t_walks, Vector2(500, 260)) and _covers(t_walks, Vector2(300, 260)) and _covers(t_walks, Vector2(700, 260)), "The branch side of a T junction stops short of the branch, with footpaths on both ends of the gap")

	# X junction: the crossing road cuts both sides; the stroke still rides the main road straight through the crossing.
	var cross := PackedVector2Array([Vector2(500, 100), Vector2(500, 500)])
	_world._roads.replace([east, cross])
	var straight: Dictionary = _world._roads.plan_stroke(east, {}, {}, false)
	var x_walks: Array = RoadSidewalks.plan(_world, straight.ridden, 2)
	_check(straight.pieces.is_empty() and straight.ridden.size() == 1 and straight.ridden[0].points[0].is_equal_approx(Vector2(200, 300)) and straight.ridden[0].points[-1].is_equal_approx(Vector2(800, 300)), "A stroke straight through an X junction rides the main road from end to end")
	_check(not _covers(x_walks, Vector2(500, 260)) and not _covers(x_walks, Vector2(500, 340)) and not _crosses_roads(x_walks, [east, cross]), "Both sides of an X junction stop at the crossing road, and no footpath crosses a road")

	# Turning from one existing road onto the other at a junction: both stretches end on the node and the corner joins.
	var short_east := PackedVector2Array([Vector2(200, 300), Vector2(500, 300)])
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([short_east, branch])
	var turn: Dictionary = _world._roads.plan_stroke(PackedVector2Array([Vector2(250, 300), Vector2(500, 300), Vector2(500, 150)]), {}, {}, false)
	_check(turn.pieces.is_empty() and turn.ridden.size() == 2 and turn.ridden[0].road != turn.ridden[1].road, "Turning from one existing road onto another rides both and makes no new piece")
	_check(turn.ridden[0].points[-1].distance_to(Vector2(500, 300)) < 1.0 and turn.ridden[1].points[0].distance_to(Vector2(500, 300)) < 1.0, "Both stretches of a turn end on the junction node")
	var turn_walks: Array = RoadSidewalks.plan(_world, turn.ridden, 1)
	_world._walkways.replace(turn_walks)
	_check(turn_walks.size() == 2 and _routed(Vector2(300, 340), Vector2(540, 200)), "The footpaths of a turn between two existing roads meet at the corner")

	# Hybrid: ride the road to its free end, then a new branch leaves it; the footpaths of both are planned in one plan and join.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([short_east])
	var hybrid: Dictionary = _world._roads.plan_stroke(PackedVector2Array([Vector2(300, 300), Vector2(500, 300), Vector2(500, 500)]), _world._roads.free_end(Vector2(500, 300), 40.0), {}, false)
	_check(hybrid.ridden.size() == 1 and hybrid.pieces.size() == 1, "A hybrid stroke rides the road and makes one new branch")
	var hybrid_walks: Array = RoadSidewalks.plan(_world, hybrid.pieces + hybrid.ridden, 1)
	_world._walkways.replace(hybrid_walks)
	_check(hybrid_walks.size() == 2 and _routed(Vector2(400, 340), Vector2(460, 420)), "A hybrid stroke's footpath beside the road joins the footpath beside its new branch")

	# Hybrid extension: the ridden road continues past its free end as new road; the footpath runs on without a gap.
	# The footpaths of the branch above are not there: the extension is planned on its own, as a fresh stroke.
	_world._walkways.replace([])
	var extended: Dictionary = _world._roads.plan_stroke(PackedVector2Array([Vector2(300, 300), Vector2(500, 300), Vector2(800, 300)]), _world._roads.free_end(Vector2(500, 300), 40.0), {}, false)
	var extension_walks: Array = RoadSidewalks.plan(_world, extended.pieces + extended.ridden, 1)
	_world._walkways.replace(extension_walks)
	_check(extended.ridden.size() == 1 and extended.pieces.size() == 1 and _routed(Vector2(300, 340), Vector2(780, 340)), "Extending a ridden road into new road keeps its footpath unbroken")

	# A stroke along a road between two obstacles keeps the footpath off them: a house with its entrance, a rail bed, water.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = false
	_world._roads.replace([east])
	_drag_place(Action.COTTAGE, Vector2(560, 372))
	var house = _world._features[-1]
	var footprint: Rect2 = house.placement_footprint().grow(16.0)
	var beside_house: Array = RoadSidewalks.plan(_world, ride.ridden, 1)
	var inside_house := false
	var at_door := false
	var door: Vector2 = BuildingAids.entrance_start(house)
	for path in beside_house:
		for point in path:
			if footprint.has_point(house.get_global_transform().affine_inverse() * point): inside_house = true
			if point.distance_to(door) < 16.0: at_door = true
	_check(not beside_house.is_empty() and not inside_house and not at_door, "A footpath beside a house on an existing road keeps clear of the house and its entrance")
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var rail := Main.Track.new()
	rail.add_point(Vector2(150, 372))
	rail.add_point(Vector2(850, 372))
	rail.finalize()
	_world._track_layer.add_child(rail)
	_world._tracks.append(rail)
	_world._roads.replace([east])
	_check(RoadSidewalks.plan(_world, ride.ridden, 1).is_empty(), "A footpath beside an existing road keeps off the rail bed")
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([east])
	_world._streams.lakes = [PackedVector2Array([Vector2(470, 330), Vector2(530, 330), Vector2(530, 380), Vector2(470, 380)])]
	var around_lake: Array = RoadSidewalks.plan(_world, ride.ridden, 1)
	var in_lake := false
	for path in around_lake:
		if not Geometry2D.intersect_polyline_with_polygon(path, _world._streams.lakes[0]).is_empty(): in_lake = true
	_check(not around_lake.is_empty() and not in_lake, "A lake beside an existing road stops the footpath at its shore")

	# A road bridge over a stream: the footpath is pushed out past the bridge railing and crosses on footbridges.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._streams.replace([PackedVector2Array([Vector2(500, 150), Vector2(500, 550)])])
	_world._roads.replace([east])
	var over_stream: Array = RoadSidewalks.plan(_world, _world._roads.plan_stroke(ride_east, {}, {}, false).ridden, 1)
	var pushed := over_stream.size() == 1
	for path in over_stream:
		for point in path:
			if absf(point.x - 500.0) < 40.0 and absf(absf(point.y - 300.0) - RoadSidewalks.STREAM_OFFSET) > 0.5: pushed = false
	_check(pushed, "A footpath beside an existing road bridge over a stream is pushed out to the footbridge")

	# Stroke input: the preview is what the release lays, one Undo removes it, one Redo brings it back, nothing is recorded for a tap.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	_world._roads.replace([east])
	_world._select_tool(Action.ROAD)
	await process_frame
	var roads_before: Array = _world._roads.paths.duplicate(true)
	var signs_before: Array = _world._roads.signs.duplicate(true)
	var history_before: int = _world._history.size()
	_mouse(true, _screen(Vector2(250, 300)))
	# The press itself rebuilds the network from an empty preview, as every road stroke does; the ride adds no rebuild after it.
	var serial_before: int = _world._roads.network.serial
	_motion(_screen(Vector2(500, 300)))
	_motion(_screen(Vector2(750, 300)))
	var previewed: Array = _world._walkways.preview_paths.duplicate(true)
	_check(previewed.size() == 2 and _world._roads.network.serial == serial_before and _world._roads.paths == roads_before, "Riding a road previews its footpaths without rebuilding the road network")
	_mouse(false, _screen(Vector2(750, 300)))
	_check(_world._roads.paths == roads_before and _world._roads.network.serial == serial_before and _world._roads.signs == signs_before, "Releasing a ride leaves the roads, the network and the signs unchanged")
	_check(_world._walkways.paths == previewed and _world._walkways.preview_paths.is_empty(), "The footpaths laid on release are exactly the preview")
	_check(_world._history.size() == history_before + 1, "The ride is one undo step")
	await _click_tool(Action.UNDO)
	_check(_world._walkways.paths.is_empty() and _world._roads.paths == roads_before, "One Undo takes the ride's footpaths away and leaves the road")
	await _click_tool(Action.REDO)
	_check(_world._walkways.paths == previewed, "One Redo brings the ride's footpaths back exactly")
	await _click_tool(Action.UNDO)
	_world._select_tool(Action.ROAD)
	await process_frame
	var history_size: int = _world._history.size()
	_mouse(true, _screen(Vector2(400, 300)))
	_mouse(false, _screen(Vector2(400, 300)))
	_check(_world._history.size() == history_size and _world._walkways.paths.is_empty(), "A tap on a road lays nothing and records no undo step")
	_mouse(true, _screen(Vector2(500, 100)))
	_motion(_screen(Vector2(500, 300)))
	_motion(_screen(Vector2(500, 500)))
	_mouse(false, _screen(Vector2(500, 500)))
	var stubs := false
	for path in _world._walkways.paths:
		for point in path:
			if absf(point.y - 340.0) < 1.0 or absf(point.y - 260.0) < 1.0: stubs = true
	_check(not stubs, "A road crossing the main road lays no footpath stub along the old road")

	# Limits: when the network has no room for a new piece, a hybrid stroke lays nothing; a ride that adds no piece still lays its footpaths.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 1
	var full: Array = [east]
	for i in Main.Roads.MAX_PATHS - 1: full.append(PackedVector2Array([Vector2(-900, -900 - 30 * i), Vector2(-880, -900 - 30 * i)]))
	_world._roads.replace(full)
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(250, 300)))
	_motion(_screen(Vector2(750, 300)))
	_motion(_screen(Vector2(750, 500)))
	_check(_world._walkways.preview_paths.is_empty(), "A hybrid stroke that no longer fits the road network previews no footpath")
	_mouse(false, _screen(Vector2(750, 500)))
	_check(_world._walkways.paths.is_empty() and _world._roads.paths.size() == Main.Roads.MAX_PATHS, "A hybrid stroke that does not fit lays no road and no footpath")
	_mouse(true, _screen(Vector2(250, 300)))
	_motion(_screen(Vector2(750, 300)))
	_mouse(false, _screen(Vector2(750, 300)))
	_check(_world._walkways.paths.size() == 1, "A ride along a full network still lays its footpath on the chosen side")

	# A cancelled ride clears its preview and lays nothing.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.sidewalk_mode = 1
	_world._roads.replace([east])
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(250, 300)))
	_motion(_screen(Vector2(750, 300)))
	_check(_world._walkways.preview_paths.size() == 1, "A ride previews one footpath while it is dragged")
	_world._cancel_interaction()
	_check(_world._walkways.preview_paths.is_empty() and _world._walkways.paths.is_empty(), "A cancelled ride clears its footpath preview and lays nothing")

	# Save and reload keep the footpaths laid along an existing road.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([east])
	_world._walkways.replace(RoadSidewalks.plan(_world, ride.ridden, 2))
	var saved_path := OS.get_temp_dir().path_join("vlacky-building-existing-sidewalks-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	var data: Dictionary = Main.WorldStore.capture(_world)
	var stored: Error = Main.WorldStore.save_world(saved_path, data)
	var loaded: Dictionary = Main.WorldStore.load_world(saved_path) if stored == OK else {}
	DirAccess.remove_absolute(saved_path)
	var copy = await TestSupport.fresh_world(self, null, true, true)
	if loaded.get("status") == "loaded": Main.WorldStore.restore(copy, loaded.data)
	await process_frame
	_check(stored == OK and copy._walkways.paths == _world._walkways.paths and copy._walkways.paths.size() == 2, "Footpaths laid beside an existing road survive a save and a reload")
	# The copy is a second world in the tree: root input reaches it too, so it is released with its audio before the next block.
	await TestSupport.dispose_world(self, copy, 0.0)


## Whether a footpath passes within `reach` of `point`.
## Regressions of the footpath aid along existing roads: slanted roads on the grid, the press that clears the preview,
## the forest road, loops and turns at junctions, and a footpath join beside a ridden stretch.
func _ride_regressions() -> void:
	var east := PackedVector2Array([Vector2(200, 300), Vector2(800, 300)])

	# A footpath beside a ridden stretch that starts past the road's start is judged along its own road, not converted twice.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([east])
	var late: Dictionary = _world._roads.plan_stroke(PackedVector2Array([Vector2(450, 300), Vector2(750, 300)]), {}, {}, false)
	var late_walks: Array = RoadSidewalks.plan(_world, late.ridden, 1)
	_check(late.pieces.is_empty() and late_walks.size() == 1 and _all_at_y(late_walks[0], 340.0) and late_walks[0][0].is_equal_approx(Vector2(450, 340)) and late_walks[0][-1].is_equal_approx(Vector2(750, 340)), "A ride that starts past the road's start lays its whole footpath beside the ridden stretch")
	var late_context := RoadSidewalks.Context.new(_world, late.ridden)
	_check(not late_context.blocked(Vector2(600, 340), 0, false), "A point beside a ride that starts past the road's start is not blocked by its own road")

	# A ride that stops short of a junction keeps its end; one that turns onto the branch meets the junction at its node on both roads.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var branch := PackedVector2Array([Vector2(500, 300), Vector2(500, 100)])
	_world._roads.replace([east, branch])
	var short: Dictionary = _world._roads.plan_stroke(PackedVector2Array([Vector2(250, 300), Vector2(450, 300)]), {}, {}, false)
	_check(short.ridden.size() == 1 and not short.ridden[0].junction_end and short.ridden[0].points[-1].is_equal_approx(Vector2(450, 300)), "A ride that stops short of a junction ends where the finger stopped")
	var turn: Dictionary = _world._roads.plan_stroke(PackedVector2Array([Vector2(250, 300), Vector2(500, 300), Vector2(500, 200)]), {}, {}, false)
	var on_east: Array = turn.ridden.filter(func(run): return run.road == 0)
	var on_branch: Array = turn.ridden.filter(func(run): return run.road == 1)
	_check(on_east.size() == 1 and on_east[0].junction_end and absf(on_east[0].end_offset - 300.0) < 0.5 and on_branch.size() == 1 and on_branch[0].junction_start and absf(on_branch[0].start_offset) < 0.5, "A ride that turns onto the branch meets the junction at its node on both roads")
	# A ride that turns back short of the junction on its own road never runs on to the junction node, out and back.
	var turn_back: Dictionary = _world._roads.plan_stroke(PackedVector2Array([Vector2(300, 300), Vector2(453, 300), Vector2(350, 300)]), {}, {}, false)
	var reaches_junction := false
	var flagged := false
	for run in turn_back.ridden:
		flagged = flagged or run.junction_start or run.junction_end
		for point in run.points: reaches_junction = reaches_junction or point.x > 453.5
	_check(turn_back.ridden.size() == 2 and not reaches_junction and not flagged, "A ride that turns back short of a junction on its own road ends at its turn, not at the junction node")

	# A ride that turns back along its own road is two runs, one per direction; each run's points match its offsets.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._roads.replace([east])
	var back_forth: Dictionary = _world._roads.plan_stroke(PackedVector2Array([Vector2(250, 300), Vector2(700, 300), Vector2(400, 300)]), {}, {}, false)
	var directions := {}
	var matched := true
	for run in back_forth.ridden:
		directions[run.reverse] = true
		matched = matched and _offsets_match(run)
	_check(back_forth.ridden.size() == 2 and directions.size() == 2 and matched, "A ride that turns back along its road splits into one run per direction, each with offsets that match its points")

	# A loop is ridden at most once round, however far the finger goes round it.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var ring := PackedVector2Array()
	for i in 49: ring.append(Vector2(500, 500) + Vector2(200, 0).rotated(TAU * i / 48.0))
	_world._roads.replace([ring])
	var lap := PackedVector2Array()
	for i in 73: lap.append(Vector2(500, 500) + Vector2(200, 0).rotated(3.0 * PI * i / 72.0))
	var around: Dictionary = _world._roads.plan_stroke(lap, {}, {}, false)
	var once: bool = not around.ridden.is_empty()
	for run in around.ridden:
		if _ride_length(run.points) > TAU * 200.0 + 1.0 or not _offsets_match(run): once = false
	_check(once, "A loop is ridden at most once round, however far the finger goes round it")

	# On the grid a stroke along a slanted road rides it: the road keeps its direction and only its footpath is previewed.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	var diagonal := PackedVector2Array([Vector2(240, 240), Vector2(720, 720)])
	_world._roads.replace([diagonal])
	_world._select_tool(Action.ROAD)
	await process_frame
	var diagonal_before: Array = _world._roads.paths.duplicate(true)
	_mouse(true, _screen(Vector2(300, 300)))
	for step in range(1, 13): _motion(_screen(Vector2(300, 300).lerp(Vector2(540, 540), step / 12.0)))
	var slanted: Dictionary = _world._road_plan(false)
	_check(slanted.pieces.is_empty() and not slanted.ridden.is_empty(), "A grid stroke along a slanted road rides it and makes no new piece")
	_check(_world._walkways.preview_paths.size() >= 1, "A grid stroke along a slanted road previews its footpath beside it")
	_mouse(false, _screen(Vector2(540, 540)))
	_check(_world._roads.paths == diagonal_before, "Releasing a grid stroke along a slanted road leaves the road unchanged")

	# On the grid a finger that walks back along the road it started on gives the road back: nothing is ridden where it no longer goes.
	var row := PackedVector2Array([Vector2(0, 360), Vector2(1000, 360)])
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	_world._roads.replace([row])
	_world._select_tool(Action.ROAD)
	await process_frame
	_grid_walk([240.0, 480.0, 240.0])
	var walked_back: Dictionary = _world._road_plan(false)
	_check(walked_back.pieces.is_empty() and walked_back.ridden.is_empty() and _world._walkways.preview_paths.is_empty(), "A grid stroke that walks back to its start rides nothing and previews no footpath")
	_world._cancel_interaction()

	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	_world._roads.replace([row])
	_world._select_tool(Action.ROAD)
	await process_frame
	_grid_walk([240.0, 480.0, 360.0])
	var part: Dictionary = _world._road_plan(false)
	var furthest := -INF
	for run in part.ridden:
		for point in run.points: furthest = maxf(furthest, point.x)
	_check(part.pieces.is_empty() and not part.ridden.is_empty() and furthest <= 360.5, "A grid stroke that walks back part way rides only as far as the road now ends")
	_world._cancel_interaction()

	# On the grid a stroke along a slanted road that then branches into free ground rides the road and lays the branch on the grid,
	# never a staircase along the road.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	# The road runs along y = x - 60, off the grid's own nodes, which all lie on y = x: a branch from a point of the road starts in
	# a cell that is not on the road.
	var slant := PackedVector2Array([Vector2(240, 180), Vector2(720, 660)])
	_world._roads.replace([slant])
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(300, 240)))
	for step in range(1, 13): _motion(_screen(Vector2(300, 240).lerp(Vector2(540, 480), step / 12.0)))
	for step in range(1, 13): _motion(_screen(Vector2(540, 480).lerp(Vector2(400, 600), step / 12.0)))
	var hybrid: Dictionary = _world._road_plan(false)
	var along_road := false
	for piece in hybrid.pieces:
		for point in piece.points:
			if _distance_to_polyline(point, slant) < 6.0 and point.distance_to(Vector2(540, 480)) > 6.0: along_road = true
	_check(not hybrid.ridden.is_empty() and not hybrid.pieces.is_empty() and not along_road, "A grid stroke that rides a slanted road and then branches keeps the road and lays its branch without running along the road")
	_mouse(false, _screen(Vector2(400, 600)))
	# The branch joins the road and may split it, so the check is on length: the road's own length plus the previewed branch, nothing laid twice.
	var committed := 0.0
	for path in _world._roads.paths: committed += _ride_length(path)
	var added := 0.0
	for piece in hybrid.pieces: added += _ride_length(piece.points)
	_check(_world._roads.paths.size() >= 2 and absf(committed - (_ride_length(slant) + added)) < 2.0, "Releasing a grid stroke that rides a slanted road and branches keeps the road once and adds the branch")

	# A short grid stroke from one free end to another joins them, with the sidewalk aid off and on: a short walk keeps its grid cell.
	for mode in [0, 2]:
		_world = await TestSupport.fresh_world(self, _world, true, true)
		_clear_network()
		_world._toolbar.grid_enabled = true
		_world._toolbar.magnet_enabled = false
		_world._toolbar.sidewalk_mode = mode
		_world._roads.replace([PackedVector2Array([Vector2(0, 360), Vector2(240, 360)]), PackedVector2Array([Vector2(310, 360), Vector2(1000, 360)])])
		_world._select_tool(Action.ROAD)
		await process_frame
		_mouse(true, _screen(Vector2(240, 360)))
		_motion(_screen(Vector2(310, 360)))
		var spur: Dictionary = _world._road_plan(false)
		var joined: bool = not spur.pieces.is_empty() and spur.pieces[0].points[0].distance_to(Vector2(240, 360)) < 1.0 and spur.pieces[0].points[-1].distance_to(Vector2(310, 360)) < 1.0
		_check(joined, "A short grid stroke between two free ends joins them (sidewalk aid %d)" % mode)
		_world._cancel_interaction()

	# A stroke that rides a road and runs on past its end lays the new part on the grid: released at x = 680 with the grid cell
	# at x = 600, its free end sits at 600, not where the finger was.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	_world._roads.replace([PackedVector2Array([Vector2(0, 360), Vector2(480, 360)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_grid_walk([300.0, 480.0, 680.0])
	var past: Dictionary = _world._road_plan(false)
	var past_furthest := -INF
	for piece in past.pieces:
		for point in piece.points: past_furthest = maxf(past_furthest, point.x)
	_check(not past.ridden.is_empty() and not past.pieces.is_empty() and absf(past.pieces[-1].points[-1].x - 600.0) < 0.5 and past_furthest <= 600.5, "A grid stroke that runs on past a road's end ends its new part on the grid cell the finger is in")
	_world._cancel_interaction()

	# A grid stroke that walks straight back along a slanted road to its start leaves no road, no loop and no footpath.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	_world._roads.replace([PackedVector2Array([Vector2(0, 0), Vector2(900, 900)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	var before_back: Array = _world._roads.paths.duplicate(true)
	_mouse(true, _screen(Vector2(240, 240)))
	for step in range(1, 13): _motion(_screen(Vector2(240, 240).lerp(Vector2(480, 480), step / 12.0)))
	for step in range(1, 13): _motion(_screen(Vector2(480, 480).lerp(Vector2(240, 240), step / 12.0)))
	var back: Dictionary = _world._road_plan(false)
	_check(back.pieces.is_empty() and back.ridden.is_empty() and _world._walkways.preview_paths.is_empty(), "A grid stroke that walks straight back along a slanted road to its start leaves no road, no loop and no footpath")
	_mouse(false, _screen(Vector2(240, 240)))
	_check(_world._roads.paths == before_back, "Releasing a grid stroke that walked straight back along a slanted road leaves the roads as they were")

	# A press that only rides a road does not rebuild the network, and a car on that road keeps its speed.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	_world._roads.replace([east])
	_world._place_car(Vector2(400, 300))
	_world._select_tool(Action.ROAD)
	await process_frame
	var car = _world._cars[0]
	car.speed = 30.0
	var serial_before: int = _world._roads.network.serial
	_mouse(true, _screen(Vector2(250, 300)))
	_motion(_screen(Vector2(500, 300)))
	_motion(_screen(Vector2(750, 300)))
	_mouse(false, _screen(Vector2(750, 300)))
	_check(_world._roads.network.serial == serial_before and is_equal_approx(car.speed, 30.0), "Riding a road with a car on it keeps the network unbuilt and the car's speed")

	# Cancelling a pure footpath ride must also keep the road network serial and the moving car's speed untouched.
	_world._walkways.replace([])
	car.speed = 30.0
	var cancel_serial: int = _world._roads.network.serial
	_mouse(true, _screen(Vector2(250, 300)))
	_motion(_screen(Vector2(500, 300)))
	_motion(_screen(Vector2(750, 300)))
	var cancel_preview: int = _world._walkways.preview_paths.size()
	_world._cancel_interaction()
	_check(cancel_preview == 2 and _world._roads.network.serial == cancel_serial and not _world._traffic.dirty and is_equal_approx(car.speed, 30.0) and _world._walkways.preview_paths.is_empty() and _world._walkways.paths.is_empty(), "Cancelling a pure ride keeps the road network serial and car speed untouched")

	# Cancelling a real road preview still removes the preview from the road network, and cancelling road erase restores roads and forest.
	var branch_roads_before: Array = _world._roads.paths.duplicate(true)
	_mouse(true, _screen(Vector2(500, 300)))
	_motion(_screen(Vector2(500, 140)))
	var had_road_preview: bool = not _world._roads.preview.is_empty()
	_world._cancel_interaction()
	_check(had_road_preview and _world._roads.preview.is_empty() and _world._roads.paths == branch_roads_before and _world._roads.network.curves.size() == branch_roads_before.size(), "Cancelling a real road preview clears the preview from the network")

	var forest_seg := PackedVector2Array([Vector2(200, 460), Vector2(600, 460)])
	_world._roads.replace([east, forest_seg])
	_world._roads.add_forest(forest_seg)
	var before_erase_roads: Array = _world._roads.paths.duplicate(true)
	var before_erase_forest: Array = _world._roads.forest.duplicate(true)
	_world._select_tool(Action.ROAD_ERASE)
	await process_frame
	_mouse(true, _screen(Vector2(400, 460)))
	_motion(_screen(Vector2(450, 460)))
	var erased_some: bool = _world._roads.paths != before_erase_roads or _world._roads.forest != before_erase_forest
	_world._cancel_interaction()
	_check(erased_some and _world._roads.paths == before_erase_roads and _world._roads.forest == before_erase_forest, "Cancelling road erase still restores roads and forest surface")

	# A forest road is built as it always was: it never rides an existing road, even with the sidewalk aid on.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	_world._roads.replace([east])
	_world._select_tool(Action.FOREST_ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(250, 300)))
	_motion(_screen(Vector2(500, 300)))
	_motion(_screen(Vector2(750, 300)))
	_check(_world._road_plan(false).ridden.is_empty(), "A forest road never rides an existing road, even with the sidewalk aid on")
	# The plan is what the release would lay; the stroke is cancelled, so no forest road is committed by the check.
	_world._cancel_interaction()

	# Walking back to the press spot on a slanted road whose start snapped to a nearby free end lays no road and no footpath.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	var slanted_end := PackedVector2Array([Vector2(240, 240), Vector2(600, 600)])
	_world._roads.replace([slanted_end])
	_world._toolbar.grid_enabled = true
	_world._toolbar.magnet_enabled = false
	_world._toolbar.sidewalk_mode = 2
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(270, 270)))
	for t in [0.25, 0.5, 0.75, 1.0]: _motion(_screen(Vector2(270, 270).lerp(Vector2(510, 510), t)))
	for t in [0.75, 0.5, 0.25, 0.0]: _motion(_screen(Vector2(270, 270).lerp(Vector2(510, 510), t)))
	var back_preview: int = _world._walkways.preview_paths.size()
	_mouse(false, _screen(Vector2(270, 270)))
	_check(back_preview == 0 and _world._walkways.paths.is_empty() and _world._roads.paths == [slanted_end], "Walking back to the press spot near a snapped free end lays no road and no footpath")

	# Road -> snowman placed beside it with Magnet -> riding the road must keep the footpath clear of the snowman.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._set_season("winter")
	_world._roads.replace([east])
	_world._toolbar.grid_enabled = false
	_world._toolbar.magnet_enabled = true
	_world._select_tool(Action.SNOWMAN)
	await process_frame
	_mouse(true, _screen(Vector2(500, 340)))
	_mouse(false, _screen(Vector2(500, 340)))
	var snowmen: Array = _world._features.filter(func(f): return f.kind == "snowman")
	_check(snowmen.size() == 1, "Snowman places beside the existing road with Magnet")
	if snowmen.size() == 1:
		var snowman = snowmen[0]
		for mode in [0, 1, 2]:
			snowman.place_near(Vector2(505, 333), false, {}, mode)
			var expected: Vector2 = _world._grid_point(Vector2(505, 333)) if mode > 0 else Vector2(505, 333)
			_check(snowman.position.is_equal_approx(expected), "A snowman placed with grid mode %d sits at %s" % [mode, expected])
		_world._toolbar.magnet_enabled = false
		_world._toolbar.sidewalk_mode = 1
		_world._select_tool(Action.ROAD)
		await process_frame
		_mouse(true, _screen(Vector2(220, 300)))
		_motion(_screen(Vector2(500, 300)))
		_motion(_screen(Vector2(780, 300)))
		_mouse(false, _screen(Vector2(780, 300)))
		_check(not _world._walkways.paths.is_empty() and not _world._walkways.footprint_blocked(snowman, snowman.FOOT), "Sidewalks added along an existing road stay clear of a snowman beside it")


## Whether a ridden run's offsets are the road arcs of its first and last points.
func _offsets_match(run: Dictionary) -> bool:
	var loop: float = _world._roads.loop_length(run.road)
	return _arc_gap(_world._roads._road_arc(run.road, run.points[0]), run.start_offset, loop) < 1.0 and _arc_gap(_world._roads._road_arc(run.road, run.points[-1]), run.end_offset, loop) < 1.0


## A finger walk along y = 360 through the x positions in `xs`, in steps of about 20 px; the press is at the first position.
func _grid_walk(xs: Array) -> void:
	_mouse(true, _screen(Vector2(xs[0], 360.0)))
	for i in range(1, xs.size()):
		var a: float = xs[i - 1]
		var b: float = xs[i]
		var steps := maxi(1, int(absf(b - a) / 20.0))
		for step in range(1, steps + 1): _motion(_screen(Vector2(lerpf(a, b, float(step) / steps), 360.0)))


func _arc_gap(a: float, b: float, loop: float) -> float:
	var distance := absf(a - b)
	return minf(distance, loop - distance) if loop > 0.0 else distance


func _ride_length(points: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, points.size()): total += points[i - 1].distance_to(points[i])
	return total


func _covers(walks: Array, point: Vector2, reach := 1.5) -> bool:
	for path in walks:
		for i in path.size() - 1:
			if Geometry2D.get_closest_point_to_segment(point, path[i], path[i + 1]).distance_to(point) <= reach: return true
	return false


func _routed(from: Vector2, to: Vector2) -> bool:
	return not _world._walkways.route(from, to, 12.0, 12.0).is_empty()


## Whether a footpath segment crosses a road axis.
func _crosses_roads(walks: Array, roads: Array) -> bool:
	return not _first_crossing(walks, roads).is_empty()


## The first footpath segment crossing a road axis, as "walk a->b over road c->d", or empty.
func _first_crossing(walks: Array, roads: Array) -> String:
	for path in walks:
		for i in path.size() - 1:
			for road in roads:
				for j in road.size() - 1:
					if Geometry2D.segment_intersects_segment(path[i], path[i + 1], road[j], road[j + 1]) != null:
						return "walk %s->%s over road %s->%s" % [path[i], path[i + 1], road[j], road[j + 1]]
	return ""


func _clear_network() -> void:
	_world._roads.replace([])
	_world._walkways.replace([])
	_world._streams.replace([])
	_world._streams.lakes = []
	_world._streams.pools = []


func _all_at_y(points: PackedVector2Array, y: float) -> bool:
	for point in points:
		if absf(point.y - y) > 0.01: return false
	return points.size() >= 2


func _distance_to_polyline(point: Vector2, points: PackedVector2Array) -> float:
	var best := INF
	for i in points.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1]).distance_to(point))
	return best


## The finger's samples along a polyline of world points, one every `step` px.
func _trace(points: Array, step := 15.0) -> void:
	_mouse(true, _screen(points[0]))
	var last: Vector2 = points[0]
	for k in range(1, points.size()):
		var target: Vector2 = points[k]
		var count := maxi(1, int(last.distance_to(target) / step))
		for i in range(1, count + 1): _motion(_screen(last.lerp(target, float(i) / count)))
		last = target
	_mouse(false, _screen(last))


## Whether every segment of `points` runs in one of the eight grid directions.
func _eight_ways(points: PackedVector2Array) -> bool:
	for i in points.size() - 1:
		var d := points[i + 1] - points[i]
		if not (absf(d.x) < 0.5 or absf(d.y) < 0.5 or absf(absf(d.x) - absf(d.y)) < 0.5): return false
	return true


## Whether a smoothed road or footpath keeps to the grid polyline `ideal`: no point strays from it, and it passes the sides' quarter points.
func _follows(path: PackedVector2Array, ideal: PackedVector2Array, tolerance: float) -> bool:
	if path.size() < 2: return false
	for point in path:
		if _distance_to_polyline(point, ideal) > tolerance: return false
	for i in ideal.size() - 1:
		for t in [0.25, 0.5, 0.75]:
			if _distance_to_polyline(ideal[i].lerp(ideal[i + 1], t), path) > tolerance: return false
	return true


## Whether every segment of `points` is a diagonal.
func _has_diagonal(points: PackedVector2Array) -> bool:
	for i in points.size() - 1:
		var d := points[i + 1] - points[i]
		if absf(d.x) > 1.0 and absf(absf(d.x) - absf(d.y)) < 0.5: return true
	return false


func _grid_mode_world(grid_mode: int, magnet := false, sidewalk := 0) -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_mode = grid_mode
	_world._toolbar.magnet_enabled = magnet
	_world._toolbar.sidewalk_mode = sidewalk


## How far a vehicle goes in `seconds` of the world's own traffic steps, the farthest it strays from `road` and the longest jump of one step.
func _drive(vehicle, road: PackedVector2Array, seconds: float) -> Dictionary:
	_world._traffic.set_process(false)
	var travelled := 0.0
	var stray := 0.0
	var jump := 0.0
	var last: Vector2 = vehicle.position
	var visited: Array = []
	for i in int(seconds * 30.0):
		_world._traffic.step(1.0 / 30.0, _world._traffic.FINE_STEP)
		jump = maxf(jump, last.distance_to(vehicle.position))
		travelled += last.distance_to(vehicle.position)
		last = vehicle.position
		stray = maxf(stray, _distance_to_polyline(vehicle.position, road))
		if i % 15 == 0: visited.append(vehicle.position)
	_world._traffic.set_process(true)
	return {"travelled": travelled, "stray": stray, "jump": jump, "visited": visited}


## An eight-sided road: cardinal sides of one cell and diagonal sides of one cell in each axis.
func _octagon(origin: Vector2) -> Array:
	var step := 120.0
	var offsets := [Vector2(0, 0), Vector2(1, 0), Vector2(2, 1), Vector2(2, 2), Vector2(1, 3), Vector2(0, 3), Vector2(-1, 2), Vector2(-1, 1), Vector2(0, 0)]
	return offsets.map(func(offset): return origin + offset * step)


## The sorted compass angles (degrees) of the committed arms leaving the junction node at `point`.
func _junction_angles_at(point: Vector2) -> Array:
	var angles: Array = []
	for node in _world._roads.network.nodes:
		var node_pos: Vector2 = node.position
		if node_pos.distance_to(point) > 0.5: continue
		var committed: Array = node.ports.filter(func(port): return _world._roads.network.edges[port.edge].road < _world._roads.paths.size())
		for port in committed:
			var edge: Dictionary = _world._roads.network.edges[port.edge]
			var at: float = edge.start if port.direction > 0 else edge.end
			var look: float = minf(48.0, edge.length * 0.5) * port.direction
			var curve: Curve2D = _world._roads.network.curves[edge.road]
			var axis: Vector2 = (curve.sample_baked(at + look) - node_pos).normalized()
			angles.append(fposmod(rad_to_deg(axis.angle()), 360.0))
	angles.sort()
	return angles


## Whether the junction at `point` sits within 0.5 px and its arms match `expected` angles within 1 degree.
func _junction_exact(point: Vector2, expected: Array) -> bool:
	var angles: Array = _junction_angles_at(point)
	if angles.size() != expected.size(): return false
	for i in expected.size():
		var diff: float = absf(fposmod(float(angles[i]) - float(expected[i]) + 180.0, 360.0) - 180.0)
		if diff > 1.0: return false
	return true


func _grid_junction_regressions() -> void:
	var row := PackedVector2Array([Vector2(120, 240), Vector2(600, 240)])
	# Starting on a grid road a little beside a grid node joins it at that node, at a right angle.
	for dx in [15.0, 25.0, 40.0]:
		await _grid_mode_world(1)
		_world._roads.replace([row])
		_world._select_tool(Action.ROAD)
		await process_frame
		_trace([Vector2(360 + dx, 245), Vector2(360, 480)])
		_check(_junction_exact(Vector2(360, 240), [0, 90, 180]), "Grid start beside the node (dx %.0f) makes an exact 90° T at (360, 240): %s" % [dx, _junction_angles_at(Vector2(360, 240))])
	# Ending on a grid road a little beside a grid node joins it at that node, at a right angle.
	for dx in [15.0, 25.0, 40.0]:
		await _grid_mode_world(1)
		_world._roads.replace([row])
		_world._select_tool(Action.ROAD)
		await process_frame
		_trace([Vector2(360, 120), Vector2(360 + dx, 240)])
		_check(_junction_exact(Vector2(360, 240), [0, 180, 270]), "Grid end beside the node (dx %.0f) makes an exact 90° T at (360, 240): %s" % [dx, _junction_angles_at(Vector2(360, 240))])
	# Extending a T to an X with an off-node press joins the node itself.
	await _grid_mode_world(1)
	_world._roads.replace([row, PackedVector2Array([Vector2(360, 240), Vector2(360, 480)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(380, 245), Vector2(360, 120)])
	_check(_junction_exact(Vector2(360, 240), [0, 90, 180, 270]), "Extending a T to an X beside the node makes an exact 4-way junction at (360, 240): %s" % [_junction_angles_at(Vector2(360, 240))])
	# On an off-grid road the start lands on its crossing with the grid line, at a right angle.
	await _grid_mode_world(1)
	_world._roads.replace([PackedVector2Array([Vector2(120, 250), Vector2(600, 250)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(380, 255), Vector2(360, 480)])
	_check(_junction_exact(Vector2(360, 250), [0, 90, 180]), "Grid start on an off-grid road (y = 250) makes an exact 90° T at (360, 250): %s" % [_junction_angles_at(Vector2(360, 250))])
	# A straight perpendicular crossing stays one through road.
	await _grid_mode_world(1)
	_world._roads.replace([row])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(360, 120), Vector2(360, 480)])
	_check(_world._roads.paths.size() == 2 and _junction_exact(Vector2(360, 240), [0, 90, 180, 270]), "A straight grid crossing stays one through road with an exact X at (360, 240): %d roads, %s" % [_world._roads.paths.size(), _junction_angles_at(Vector2(360, 240))])
	# Turning onto a road in one stroke branches at the corner itself.
	await _grid_mode_world(1)
	_world._roads.replace([PackedVector2Array([Vector2(120, 240), Vector2(720, 240)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(360, 120), Vector2(360, 240), Vector2(480, 240)])
	_check(_junction_exact(Vector2(360, 240), [0, 180, 270]), "Turning onto a grid road in one stroke branches exactly at (360, 240): %s" % [_junction_angles_at(Vector2(360, 240))])
	# Turning off a road in one stroke branches at the corner itself.
	await _grid_mode_world(1)
	_world._roads.replace([PackedVector2Array([Vector2(120, 240), Vector2(720, 240)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(240, 240), Vector2(360, 240), Vector2(360, 480)])
	_check(_junction_exact(Vector2(360, 240), [0, 90, 180]), "Turning off a grid road in one stroke branches exactly at (360, 240): %s" % [_junction_angles_at(Vector2(360, 240))])
	# A short nudge along the road before turning down still branches at the grid node (sidewalk aid on).
	await _grid_mode_world(1, false, 2)
	_world._roads.replace([PackedVector2Array([Vector2(120, 240), Vector2(720, 240)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(345, 240), Vector2(375, 242), Vector2(360, 480)])
	_check(_junction_exact(Vector2(360, 240), [0, 90, 180]), "A sidewalk-aid nudge along a grid road then down branches exactly at (360, 240): %s" % [_junction_angles_at(Vector2(360, 240))])
	# A perpendicular stroke starting at a free end makes a crisp corner, driven by car and bus alike.
	await _grid_mode_world(1)
	_world._roads.replace([PackedVector2Array([Vector2(120, 240), Vector2(360, 240)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(360, 240), Vector2(360, 480)])
	var corner_max_x := -INF
	for path in _world._roads.paths:
		for point in path: corner_max_x = maxf(corner_max_x, point.x)
	_check(_world._roads.paths.size() == 2 and corner_max_x <= 360.5 and _junction_exact(Vector2(360, 240), [90, 180]), "A perpendicular grid stroke at a free end makes a crisp 90° corner with no bulge: %d roads, max x %.1f, %s" % [_world._roads.paths.size(), corner_max_x, _junction_angles_at(Vector2(360, 240))])
	var corner_ideal := PackedVector2Array([Vector2(120, 240), Vector2(360, 240), Vector2(360, 480)])
	for kind in [Action.CAR, Action.BUS]:
		_world._select_tool(kind)
		_world._place_car(Vector2(240, 240))
		var corner_vehicle = _world._cars[-1]
		var corner_run: Dictionary = _drive(corner_vehicle, corner_ideal, 30.0)
		_check(corner_run.travelled > 250.0 and corner_run.stray < 28.0 and corner_run.jump < 15.0, "A %s drives through the crisp grid corner without jumps or stalls: travelled %.0f, strayed %.1f, longest step %.1f" % [corner_vehicle.kind, corner_run.travelled, corner_run.stray, corner_run.jump])
		_check(corner_run.visited.any(func(p): return p.y > 280.0), "A %s passes beyond the corner onto the south arm" % corner_vehicle.kind)
		_world._cars.erase(corner_vehicle)
		corner_vehicle.queue_free()
	# A third arm at that corner makes an exact T.
	_world._select_tool(Action.ROAD)
	_trace([Vector2(360, 240), Vector2(360, 120)])
	_check(_junction_exact(Vector2(360, 240), [90, 180, 270]), "A third arm at the crisp corner makes an exact 90° T at (360, 240): %s" % [_junction_angles_at(Vector2(360, 240))])
	# With automatic sidewalks the corner is crisp and no footpath crosses the asphalt.
	await _grid_mode_world(1, false, 2)
	_world._select_tool(Action.ROAD)
	_trace([Vector2(120, 240), Vector2(360, 240)])
	var walks_before: Array = _world._walkways.paths.duplicate(true)
	_trace([Vector2(360, 240), Vector2(360, 480)])
	var walk_max_x := -INF
	for path in _world._roads.paths:
		for point in path: walk_max_x = maxf(walk_max_x, point.x)
	var new_walks: Array = []
	for path in _world._walkways.paths:
		if not walks_before.has(path): new_walks.append(path)
	_check(_world._roads.paths.size() == 2 and walk_max_x <= 360.5 and _junction_exact(Vector2(360, 240), [90, 180]) and not new_walks.is_empty() and not _crosses_roads(new_walks, _world._roads.paths) and _covers(new_walks, Vector2(320, 360)) and _covers(new_walks, Vector2(400, 360)), "A perpendicular grid corner with sidewalks is crisp and its new footpaths stay off the asphalt: %d roads, max x %.1f, %s, crossing %s, %d new footpaths" % [_world._roads.paths.size(), walk_max_x, _junction_angles_at(Vector2(360, 240)), _first_crossing(new_walks, _world._roads.paths), new_walks.size()])
	# A perpendicular stroke ending at a free end makes the same crisp corner.
	await _grid_mode_world(1)
	_world._roads.replace([PackedVector2Array([Vector2(120, 240), Vector2(360, 240)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(360, 480), Vector2(360, 240)])
	var end_min_x := INF
	var end_max_x := -INF
	for path in _world._roads.paths:
		if path[0].distance_to(Vector2(360, 480)) < 1.0 or path[-1].distance_to(Vector2(360, 480)) < 1.0:
			for point in path:
				end_min_x = minf(end_min_x, point.x)
				end_max_x = maxf(end_max_x, point.x)
	_check(_world._roads.paths.size() == 2 and end_min_x >= 359.5 and end_max_x <= 360.5 and _junction_exact(Vector2(360, 240), [90, 180]), "A perpendicular grid stroke ending at a free end makes a crisp corner with no bulge: x %.1f..%.1f, %s" % [end_min_x, end_max_x, _junction_angles_at(Vector2(360, 240))])
	# Closing a block between two vertical free ends makes two crisp corners and no bulge.
	await _grid_mode_world(1)
	_world._roads.replace([PackedVector2Array([Vector2(360, 120), Vector2(360, 360)]), PackedVector2Array([Vector2(480, 360), Vector2(480, 600)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(360, 360), Vector2(480, 360)])
	var closing_ok: bool = _world._roads.paths.size() == 3
	for path in _world._roads.paths:
		if (path[0].is_equal_approx(Vector2(360, 360)) and path[-1].is_equal_approx(Vector2(480, 360))) or (path[0].is_equal_approx(Vector2(480, 360)) and path[-1].is_equal_approx(Vector2(360, 360))):
			for point in path:
				if point.y < 359.5 or point.y > 360.5 or point.x < 359.5 or point.x > 480.5: closing_ok = false
	_check(closing_ok and _junction_exact(Vector2(360, 360), [0, 270]) and _junction_exact(Vector2(480, 360), [90, 180]), "Closing a block between two free ends makes crisp corners with no bulge: %s and %s" % [_junction_angles_at(Vector2(360, 360)), _junction_angles_at(Vector2(480, 360))])
	# Zoomed out, a free end does not steal the neighbouring grid node's start, and an early release joins on the grid line.
	await _grid_mode_world(1)
	_world._roads.replace([PackedVector2Array([Vector2(120, 240), Vector2(360, 240)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_world._zoom_at(Vector2(640, 360), 0.5)
	await process_frame
	_mouse(true, _screen(Vector2(440, 240)))
	_check(_world._road_start_end.is_empty() and _world._road_points[0].is_equal_approx(Vector2(480, 240)), "Zoomed out, the neighbouring grid node starts its own stroke: start %s at %s" % [_world._road_start_end, _world._road_points[0]])
	_world._cancel_interaction()
	_world._roads.replace([row])
	await process_frame
	_trace([Vector2(360, 120), Vector2(378, 258)])
	_check(_junction_exact(Vector2(360, 240), [0, 180, 270]), "Zoomed out, an early release beside the node joins exactly at (360, 240): %s" % [_junction_angles_at(Vector2(360, 240))])
	_world._zoom_at(Vector2(640, 360), 1.0)
	await process_frame
	# 45° Grid: a diagonal continuation still merges smoothly into the free end.
	await _grid_mode_world(1)
	_world._select_tool(Action.ROAD)
	_trace([Vector2(240, 360), Vector2(600, 360)])
	_world._toolbar.grid_mode = 2
	_trace([Vector2(600, 360), Vector2(780, 540)])
	_check(_world._roads.paths.size() == 1 and _world._roads.paths[0][-1].distance_to(Vector2(720, 480)) < 1.0 and _has_diagonal(_world._roads.paths[0]), "A 45° Grid continuation still merges smoothly at a free end: %d roads to %s" % [_world._roads.paths.size(), _world._roads.paths[0][-1] if not _world._roads.paths.is_empty() else Vector2.ZERO])
	# 45° Grid: a perpendicular stroke at a free end still makes a crisp corner.
	await _grid_mode_world(2)
	_world._select_tool(Action.ROAD)
	_trace([Vector2(120, 240), Vector2(360, 240)])
	_trace([Vector2(360, 240), Vector2(360, 480)])
	var diag_max_x := -INF
	for path in _world._roads.paths:
		for point in path: diag_max_x = maxf(diag_max_x, point.x)
	_check(_world._roads.paths.size() == 2 and diag_max_x <= 360.5 and _junction_exact(Vector2(360, 240), [90, 180]), "A perpendicular 45° Grid stroke at a free end makes a crisp corner: %d roads, max x %.1f" % [_world._roads.paths.size(), diag_max_x])
	# 45° Grid: snapping onto a grid road beside the node is clean.
	await _grid_mode_world(2)
	_world._roads.replace([row])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(375, 245), Vector2(360, 480)])
	_check(_junction_exact(Vector2(360, 240), [0, 90, 180]), "A 45° Grid start beside the node makes an exact 90° T at (360, 240): %s" % [_junction_angles_at(Vector2(360, 240))])
	# Free mode is unchanged: a perpendicular stroke at a free end still blends smoothly into one road.
	await _grid_mode_world(0)
	_world._roads.replace([PackedVector2Array([Vector2(120, 240), Vector2(360, 240)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(360, 240), Vector2(360, 480)])
	var free_max_x := -INF
	for path in _world._roads.paths:
		for point in path: free_max_x = maxf(free_max_x, point.x)
	_check(_world._roads.paths.size() == 1 and free_max_x > 360.5, "Free mode still blends a perpendicular stroke at a free end into one road: %d roads, max x %.1f" % [_world._roads.paths.size(), free_max_x])
	# A single-stroke grid L-bend stays smoothly curved, not a sharp kink.
	await _grid_mode_world(1)
	_world._select_tool(Action.ROAD)
	_trace([Vector2(240, 240), Vector2(480, 240), Vector2(480, 480)])
	var bend: PackedVector2Array = _world._roads.paths[0] if _world._roads.paths.size() == 1 else PackedVector2Array()
	_check(_world._roads.paths.size() == 1 and _follows(bend, PackedVector2Array([Vector2(240, 240), Vector2(480, 240), Vector2(480, 480)]), 25.0) and _distance_to_polyline(Vector2(480, 240), bend) > 5.0 and _distance_to_polyline(Vector2(480, 240), bend) < 40.0, "A single-stroke grid L-bend stays one smoothly curved road: corner cut %.1f" % _distance_to_polyline(Vector2(480, 240), bend))
	# Dragging across a road and releasing past where the grid cursor advanced keeps the through road.
	await _grid_mode_world(1)
	_world._roads.replace([row])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(360, 120), Vector2(360, 326)])
	var through_ok := false
	for path in _world._roads.paths:
		if (path[0].is_equal_approx(Vector2(360, 120)) and path[-1].is_equal_approx(Vector2(360, 360))) or (path[0].is_equal_approx(Vector2(360, 360)) and path[-1].is_equal_approx(Vector2(360, 120))): through_ok = true
	_check(_world._roads.paths.size() == 2 and through_ok and _junction_exact(Vector2(360, 240), [0, 90, 180, 270]), "Releasing past the advanced grid cursor keeps the through road and its exact X at (360, 240): %s" % [_junction_angles_at(Vector2(360, 240))])
	# Releasing before the cursor advances still joins the crossed road at the clean node.
	await _grid_mode_world(1)
	_world._roads.replace([row])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(360, 120), Vector2(360, 290)])
	_check(_junction_exact(Vector2(360, 240), [0, 180, 270]), "Releasing before the grid cursor advances makes an exact T at (360, 240): %s" % [_junction_angles_at(Vector2(360, 240))])
	# A railway-crossing snap at the finger is never overridden by a road the grid tip happens to sit on.
	await _grid_mode_world(1)
	_world._roads.replace([row])
	var rail_track := Main.Track.new()
	rail_track.add_point(Vector2(360, 60))
	rail_track.add_point(Vector2(360, 600))
	rail_track.finalize()
	_world._track_layer.add_child(rail_track)
	_world._tracks.append(rail_track)
	var crossing := Main.RailFeature.new()
	crossing.world = _world
	crossing.kind = "crossing"
	crossing.attached_track = rail_track
	crossing.dock_offset = 260.0
	crossing.transform = rail_track.global_transform * rail_track.curve.sample_baked_with_rotation(260.0)
	_world.add_child(crossing)
	_world._features.append(crossing)
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(360, 120)))
	_motion(_screen(Vector2(360, 298)))
	_check(_world._road_points[-1].is_equal_approx(Vector2(360, 240)), "Crossing drag tip sits on the committed road at (360, 240) before release: %s" % [_world._road_points[-1]])
	var crossing_preview: PackedVector2Array = _world._roads.preview[0] if not _world._roads.preview.is_empty() else PackedVector2Array()
	var crossing_max_y := -INF
	for point in crossing_preview: crossing_max_y = maxf(crossing_max_y, point.y)
	var crossing_gap: float = _distance_to_polyline(Vector2(360, 320), crossing_preview) if not crossing_preview.is_empty() else INF
	_check(not crossing_preview.is_empty() and crossing_max_y >= 320.0 and crossing_gap < 25.0, "Dragging to a railway-crossing snap keeps the crossing end in the preview: max y %.1f, crossing gap %.1f" % [crossing_max_y, crossing_gap])
	_mouse(false, _screen(Vector2(360, 298)))
	# A corner join converted from a pressed dead end shows a join mark without a free-end ring on top.
	await _grid_mode_world(1)
	_world._roads.replace([PackedVector2Array([Vector2(120, 240), Vector2(360, 240)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(360, 240)))
	_motion(_screen(Vector2(360, 360)))
	var has_mark: bool = _world._roads.join_marks.any(func(m): return m.is_equal_approx(Vector2(360, 240)))
	var has_ring: bool = _world._roads.targeted_ends.any(func(e): return e.position.is_equal_approx(Vector2(360, 240)))
	_check(has_mark and not has_ring, "A converted corner join previews only its join mark: marks %s, targeted %s" % [_world._roads.join_marks, _world._roads.targeted_ends])
	_world._cancel_interaction()
	# Pressing between parallel roads stays on the road actually hit.
	await _grid_mode_world(1)
	_world._roads.replace([row, PackedVector2Array([Vector2(120, 310), Vector2(600, 310)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(360, 279)))
	_check(_world._road_points[0].is_equal_approx(Vector2(360, 310)), "Pressing between parallel roads starts on the nearer road y = 310: %s" % [_world._road_points[0]])
	_world._cancel_interaction()
	_trace([Vector2(360, 279), Vector2(360, 480)])
	_check(_junction_exact(Vector2(360, 310), [0, 90, 180]), "A branch from between parallel roads makes an exact T on y = 310: %s" % [_junction_angles_at(Vector2(360, 310))])
	# Snapping to an off-grid junction keeps the grid cursor in that junction's cell.
	await _grid_mode_world(1)
	_world._roads.replace([PackedVector2Array([Vector2(120, 240), Vector2(425, 240)]), PackedVector2Array([Vector2(425, 240), Vector2(425, 480)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(410, 240)))
	_check(_world._road_points[0].is_equal_approx(Vector2(425, 240)) and _world._aid_grid_cursor.is_equal_approx(Vector2(480, 240)), "Pressing near an off-grid junction starts there with the cursor in its cell: start %s, cursor %s" % [_world._road_points[0], _world._aid_grid_cursor])
	_world._cancel_interaction()
	_trace([Vector2(410, 240), Vector2(425, 120)])
	_check(_junction_exact(Vector2(425, 240), [90, 180, 270]), "Dragging from an off-grid junction makes an exact T there: %s" % [_junction_angles_at(Vector2(425, 240))])
	# Riding one diagonal road and branching off never anchors the branch to the neighbouring parallel road.
	await _grid_mode_world(2, false, 2)
	_world._roads.replace([PackedVector2Array([Vector2(240, 240), Vector2(720, 720)]), PackedVector2Array([Vector2(240, 326), Vector2(720, 806)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(300, 300)))
	for k in range(1, 9): _motion(_screen(Vector2(300, 300).lerp(Vector2(418, 418), float(k) / 8.0)))
	for k in range(1, 9): _motion(_screen(Vector2(418, 418).lerp(Vector2(540, 300), float(k) / 8.0)))
	var hybrid_plan: Dictionary = _world._road_plan(false)
	var anchor_starts: Array = []
	for piece in hybrid_plan.pieces:
		if not piece.start.is_empty(): anchor_starts.append(piece.start.position)
	var anchor_ok := false
	for anchor_pos in anchor_starts:
		if anchor_pos.is_equal_approx(Vector2(420, 420)): anchor_ok = true
	_check(anchor_ok, "A hybrid branch off a diagonal road stays anchored to that road at (420, 420): starts %s" % [anchor_starts])
	_world._cancel_interaction()
	# A diagonal-to-cardinal turn onto a road lands on the exact corner vertex.
	await _grid_mode_world(2)
	_world._roads.replace([PackedVector2Array([Vector2(120, 240), Vector2(720, 240)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(240, 120), Vector2(360, 240), Vector2(600, 240)])
	var diagonal_ends_ok := false
	for path in _world._roads.paths:
		if (path[0].is_equal_approx(Vector2(240, 120)) and path[-1].is_equal_approx(Vector2(360, 240))) or (path[0].is_equal_approx(Vector2(360, 240)) and path[-1].is_equal_approx(Vector2(240, 120))): diagonal_ends_ok = true
	_check(diagonal_ends_ok and _junction_exact(Vector2(360, 240), [0, 180, 225]), "A diagonal-to-cardinal turn lands exactly at (360, 240): %s" % [_junction_angles_at(Vector2(360, 240))])
	# The same turn at an existing multi-road node lands exactly there in either road order.
	for order in [0, 1]:
		await _grid_mode_world(2)
		var horiz_cross := PackedVector2Array([Vector2(120, 240), Vector2(720, 240)])
		var vert_cross := PackedVector2Array([Vector2(360, 120), Vector2(360, 480)])
		_world._roads.replace([horiz_cross, vert_cross] if order == 0 else [vert_cross, horiz_cross])
		_world._select_tool(Action.ROAD)
		await process_frame
		_trace([Vector2(240, 120), Vector2(360, 240), Vector2(600, 240)])
		_check(_junction_exact(Vector2(360, 240), [0, 90, 180, 225, 270]) and _junction_angles_at(Vector2(358, 240)).is_empty(), "A turn at a multi-road node lands exactly there (order %d): %s" % [order, _junction_angles_at(Vector2(360, 240))])
	# Riding a diagonal host through its T-junction and branching south keeps that one junction.
	await _grid_mode_world(1, false, 2)
	_world._roads.replace([PackedVector2Array([Vector2(240, 120), Vector2(600, 480)]), PackedVector2Array([Vector2(406, 286), Vector2(600, 286)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(300, 180), Vector2(406, 286), Vector2(406, 480)])
	var t_angles: Array = _junction_angles_at(Vector2(406, 286))
	_check(t_angles.size() == 4 and absf(float(t_angles[0])) < 1.0 and absf(float(t_angles[1]) - 45.0) < 1.0 and float(t_angles[2]) > 90.0 and float(t_angles[2]) < 120.0 and absf(float(t_angles[3]) - 225.0) < 1.0 and _junction_angles_at(Vector2(360, 240)).is_empty(), "Branching from a T on a diagonal host keeps a single 4-way junction at (406, 286): %s" % [t_angles])
	# A start projected onto a road across a cell boundary puts the grid cursor in the start point's cell.
	await _grid_mode_world(1)
	_world._roads.replace([PackedVector2Array([Vector2(425, 120), Vector2(425, 480)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_mouse(true, _screen(Vector2(410, 240)))
	_check(_world._road_points[0].is_equal_approx(Vector2(425, 240)) and _world._aid_grid_cursor.is_equal_approx(Vector2(480, 240)), "A cross-cell road projection starts at (425, 240) with the cursor in its cell (480, 240): start %s, cursor %s" % [_world._road_points[0], _world._aid_grid_cursor])
	_motion(_screen(Vector2(410, 480)))
	var stub_back := false
	for p in _world._road_points:
		if p.is_equal_approx(Vector2(360, 240)) or p.is_equal_approx(Vector2(360, 480)): stub_back = true
	_check(_world._road_points.size() >= 2 and _world._road_points[0].is_equal_approx(Vector2(425, 240)) and _world._road_points[1].distance_to(Vector2(425, 480)) < 1.0 and not stub_back, "Dragging down from a cross-cell projection stays south with no stub back to x = 360: %s" % [_world._road_points])
	_world._cancel_interaction()


func _grid_diagonals() -> void:
	# The Grid button cycles off, right angles and 45°; each state has its own button picture and tooltip.
	_world = await TestSupport.fresh_world(self, _world, true, true)
	var toolbar = _world._toolbar
	_world._select_tool(Action.ROAD)
	await process_frame
	var button = toolbar._buttons[Action.GRID_AID]
	var states: Array = [[toolbar.grid_mode, button.selected, button.grid_mode, button.tooltip_text]]
	var center := _button_center(Action.GRID_AID)
	for i in 3:
		_touch(0, true, center)
		_touch(0, false, center)
		states.append([toolbar.grid_mode, button.selected, button.grid_mode, button.tooltip_text])
	_check(states == [[0, false, 0, "Mřížka"], [1, true, 1, "Mřížka (90°)"], [2, true, 2, "Mřížka (45°)"], [0, false, 0, "Mřížka"]], "Three taps cycle the Grid button through right angles, 45° and off: %s" % [states])
	toolbar.grid_enabled = true
	_check(toolbar.grid_mode == 1 and toolbar.grid_enabled, "The old on/off Grid flag still means right angles")
	toolbar.grid_enabled = false
	_check(toolbar.grid_mode == 0 and not toolbar.grid_enabled, "The old on/off Grid flag switches the aid off")
	for action in [Action.FOREST_ROAD, Action.WALKWAY]:
		_world._select_tool(action)
		await process_frame
		_check(button.is_visible_in_tree(), "The Grid button stays for tool %d" % action)

	# A closed road of eight sides, drawn with 45° Grid, keeps its diagonals and is driven round by a car and a bus.
	await _grid_mode_world(2)
	var octagon := _octagon(Vector2(480, 240))
	_world._select_tool(Action.ROAD)
	_trace(octagon)
	var ring: PackedVector2Array = _world._roads.paths[0] if _world._roads.paths.size() == 1 else PackedVector2Array()
	_check(_world._roads.paths.size() == 1 and ring.size() >= 8 and ring[0].is_equal_approx(ring[-1]) and _follows(ring, PackedVector2Array(octagon), 25.0), "A 45° Grid octagon is one closed road that follows its cardinal and diagonal sides")
	_check(not _world._roads.network.curves.is_empty() and _world._roads.preview.is_empty(), "The octagon is built into the road network")
	for kind in [Action.CAR, Action.BUS]:
		_world._select_tool(kind)
		_world._place_car(Vector2(540, 240))
		var vehicle = _world._cars[-1]
		var run: Dictionary = _drive(vehicle, ring, 40.0)
		_check(run.travelled > 300.0 and run.stray < 28.0 and run.jump < 12.0, "A %s drives the 45° octagon: travelled %.0f, strayed %.1f, longest step %.1f" % [vehicle.kind, run.travelled, run.stray, run.jump])
		var through_diagonal: bool = run.visited.any(func(p): return absf(p.x - 660.0) < 40.0 and absf(p.y - 300.0) < 40.0)
		_check(through_diagonal, "The %s goes round through a diagonal side" % vehicle.kind)
		_world._cars.erase(vehicle)
		vehicle.queue_free()

	# The 2D grid lines thin out to every second one when zoomed out below 60%.
	_check(Main.BuildingAids.grid_visual_spacing(120.0, 1.0) == 120.0 and Main.BuildingAids.grid_visual_spacing(120.0, 0.6) == 120.0, "The grid keeps its spacing at normal zoom")
	_check(Main.BuildingAids.grid_visual_spacing(120.0, 0.59) == 240.0 and Main.BuildingAids.grid_visual_spacing(120.0, Main.MIN_ZOOM) == 240.0, "The grid doubles its spacing when zoomed out")

	# Undo and Redo of that road, and a cancelled one.
	var ring_paths: Array = _world._roads.paths.duplicate(true)
	_world._undo_last_track()
	_check(_world._roads.paths.is_empty(), "Undo removes the 45° road")
	_world._redo_last_action()
	_check(_world._roads.paths == ring_paths, "Redo brings the 45° road back exactly")
	var snapshot: Dictionary = Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(snapshot), "A world with a 45° road validates for saving")
	_world._select_tool(Action.ROAD)
	_mouse(true, _screen(Vector2(120, 600)))
	for i in range(1, 12): _motion(_screen(Vector2(120, 600) + Vector2(i * 15.0, -i * 15.0)))
	var drawn_before_cancel: bool = not _world._roads.preview.is_empty()
	_world._cancel_interaction()
	_check(drawn_before_cancel and _world._roads.preview.is_empty() and _world._roads.paths == ring_paths, "A cancelled 45° stroke leaves the roads as they were")
	await _grid_mode_world(0)
	Main.WorldStore.restore(_world, snapshot)
	_check(_world._roads.paths.size() == ring_paths.size() and _world._roads.paths[0].size() == ring_paths[0].size() and _world._roads.paths[0][2].distance_to(ring_paths[0][2]) < 0.01, "The saved 45° road restores with its exact points")

	# Forest road and footpath take the diagonals too.
	await _grid_mode_world(2)
	_world._select_tool(Action.FOREST_ROAD)
	_trace([Vector2(240, 240), Vector2(480, 240), Vector2(720, 480)])
	var forest: PackedVector2Array = _world._roads.paths[0] if not _world._roads.paths.is_empty() else PackedVector2Array()
	_check(not _world._roads.forest.is_empty() and _follows(forest, PackedVector2Array([Vector2(240, 240), Vector2(480, 240), Vector2(720, 480)]), 25.0) and forest[-1].distance_to(Vector2(720, 480)) < 1.0, "A 45° Grid forest road keeps its surface and its diagonal")
	_world._select_tool(Action.WALKWAY)
	_trace([Vector2(240, 480), Vector2(480, 480), Vector2(720, 240)])
	var walk: PackedVector2Array = _world._walkways.paths[0] if not _world._walkways.paths.is_empty() else PackedVector2Array()
	_check(_follows(walk, PackedVector2Array([Vector2(240, 480), Vector2(480, 480), Vector2(720, 240)]), 30.0), "A 45° Grid footpath follows its diagonal side")
	# A right-angle stroke after it still turns at right angles.
	await _grid_mode_world(1)
	_world._select_tool(Action.ROAD)
	_world._begin_interaction(0, Vector2(240, 240))
	for i in range(1, 33): _world._update_road(Vector2(240, 240) + Vector2(i, i) * 15.0)
	var squared: PackedVector2Array = _world._road_points.duplicate()
	_world._cancel_interaction()
	_check(squared.size() >= 3 and not _has_diagonal(squared) and _eight_ways(squared), "A right-angle Grid stroke never lays a diagonal side: %s" % [squared])

	# The two Grid modes join: a right-angle road continues into a diagonal one at its free end.
	await _grid_mode_world(1)
	_world._select_tool(Action.ROAD)
	_trace([Vector2(240, 360), Vector2(600, 360)])
	_world._toolbar.grid_mode = 2
	_trace([Vector2(600, 360), Vector2(780, 540)])
	var joined: Array = _world._roads.paths
	var total: int = _world._roads.network.curves.size()
	var meets := false
	for a in joined:
		for b in joined:
			if a != b and (a[-1].distance_to(b[0]) < 1.0 or a[0].distance_to(b[0]) < 1.0 or a[-1].distance_to(b[-1]) < 1.0): meets = true
	_check(joined.size() >= 1 and total >= 1 and (meets or joined.size() == 1), "A 45° stroke joins the free end of a right-angle road")
	_world._select_tool(Action.CAR)
	_world._place_car(Vector2(300, 360))
	var crossing_run: Dictionary = _drive(_world._cars[-1], joined[0], 30.0)
	_check(crossing_run.travelled > 150.0 and crossing_run.jump < 12.0, "A car passes from the right-angle road onto the diagonal one without a jump: %s" % [crossing_run])

	# Automatic footpaths follow a diagonal road, and a ride along an existing diagonal road lays them without touching the road.
	await _grid_mode_world(2, false, 2)
	_world._select_tool(Action.ROAD)
	_trace([Vector2(240, 240), Vector2(480, 240), Vector2(720, 480)])
	var street: PackedVector2Array = _world._roads.paths[0] if not _world._roads.paths.is_empty() else PackedVector2Array()
	_check(_follows(street, PackedVector2Array([Vector2(240, 240), Vector2(480, 240), Vector2(720, 480)]), 25.0) and _world._walkways.paths.size() >= 2, "A 45° street gets footpaths on both sides: %s paths" % _world._walkways.paths.size())
	var offsets_ok: bool = not _world._walkways.paths.is_empty()
	var samples := 0
	for path in _world._walkways.paths:
		for point in path:
			var gap := _distance_to_polyline(point, street)
			# Rounded ends and junction corners may lie nearer or further; the body of the footpath keeps its 40 units.
			if gap > 36.0 and gap < 44.0: samples += 1
			elif gap < 20.0: offsets_ok = false
	_check(offsets_ok and samples >= 6, "Footpaths keep their distance from a 45° street (%d samples)" % samples)
	var street_paths: Array = _world._roads.paths.duplicate(true)
	var walks_before: int = _world._walkways.paths.size()
	_world._undo_last_track()
	_check(_world._roads.paths.is_empty() and _world._walkways.paths.is_empty(), "Undo removes a 45° street with its footpaths together")
	_world._redo_last_action()
	_check(_world._roads.paths == street_paths and _world._walkways.paths.size() == walks_before, "Redo brings both back")

	await _grid_mode_world(2, false, 2)
	var diagonal := PackedVector2Array([Vector2(240, 120), Vector2(600, 480)])
	_world._roads.replace([diagonal])
	_world._select_tool(Action.ROAD)
	await process_frame
	var diagonal_before: Array = _world._roads.paths.duplicate(true)
	var serial: int = _world._roads.network.serial
	_trace([Vector2(300, 180), Vector2(540, 420)])
	_check(_world._roads.paths == diagonal_before and _world._roads.network.serial == serial and _world._walkways.paths.size() >= 2, "Riding a diagonal road with 45° Grid lays its footpaths and leaves the road alone (%d footpaths)" % _world._walkways.paths.size())
	# A hybrid stroke: along the diagonal road, then on as a new diagonal one.
	await _grid_mode_world(2, false, 2)
	_world._roads.replace([PackedVector2Array([Vector2(240, 120), Vector2(480, 360)])])
	_world._select_tool(Action.ROAD)
	await process_frame
	_trace([Vector2(300, 180), Vector2(480, 360), Vector2(600, 480)])
	var hybrid_roads: int = _world._roads.paths.size()
	var hybrid_ok: bool = hybrid_roads >= 1 and _world._roads.paths[0][-1].distance_to(Vector2(600, 480)) < 1.0
	_check(hybrid_ok and _world._walkways.paths.size() >= 2, "A stroke along a diagonal road and on as a new one extends the road and lays footpaths for both (%d roads, %d footpaths)" % [hybrid_roads, _world._walkways.paths.size()])
	_world._undo_last_track()
	_check(_world._roads.paths.size() == 1 and _world._walkways.paths.is_empty(), "One Undo takes back the new piece and the footpaths of the hybrid stroke")

	# Houses beside a 45° road with the magnet turn to it by an eighth of a turn; without it a new house stays square.
	await _grid_mode_world(2, true)
	_world._roads.replace([PackedVector2Array([Vector2(240, 240), Vector2(840, 840)])])
	_world._select_tool(Action.COTTAGE)
	_world._begin_feature(Vector2(600, 480))
	var house: Node2D = _world._feature_preview
	var eighth: float = absf(fposmod(house.rotation, PI * 0.5))
	_check(_world._feature_valid and not _world._aid_magnet_snap.is_empty() and absf(eighth - PI * 0.25) < 0.01, "A house with Magnet turns square to a 45° road (turn %.3f, valid %s)" % [house.rotation, _world._feature_valid])
	_world._finish_feature()
	_check(_world._features.size() == 1 and absf(fposmod(_world._features[0].rotation, PI * 0.5) - PI * 0.25) < 0.01, "The placed house keeps its 45° turn")
	_world._toolbar.magnet_enabled = false
	_world._select_tool(Action.TOWNHOUSE)
	_world._begin_feature(Vector2(1000, 400))
	_check(_world._aid_feature_grid_mode == 2 and is_zero_approx(_world._aid_base_rotation) and _world._feature_preview.position == Vector2(960, 360), "Without Magnet a new house stays square on a grid node")
	_world._cancel_feature()
	_world._toolbar.grid_mode = 1
	_world._select_tool(Action.TOWNHOUSE)
	_world._begin_feature(Vector2(1000, 400))
	_check(_world._aid_feature_grid_mode == 1, "A house keeps the right-angle mode it was pressed in")
	_world._cancel_feature()

	# A garden and a playground at a 45° footpath turn to it too, with the Magnet.
	await _grid_mode_world(2, true)
	_world._walkways.replace([PackedVector2Array([Vector2(240, 240), Vector2(840, 840)])])
	await process_frame
	for entry in [[Action.PLAYGROUND, Vector2(600, 480)], [Action.GARDEN, Vector2(330, 250)]]:
		_world._select_tool(entry[0])
		_world._begin_feature(entry[1])
		var plot: Node2D = _world._feature_preview
		_check(_world._feature_valid and not _world._aid_magnet_snap.is_empty() and absf(fposmod(plot.rotation, PI * 0.5) - PI * 0.25) < 0.01, "A %s with Magnet faces a 45° footpath (turn %.3f)" % [plot.kind, plot.rotation])
		var entrance: PackedVector2Array = _world._aid_entrance_walkway.duplicate()
		_check(entrance.size() == 2 and absf(fposmod((entrance[1] - entrance[0]).angle(), PI * 0.5) - PI * 0.25) < 0.1, "A %s on a 45° footpath gets its short entrance footpath, square to the route" % plot.kind)
		_world._finish_feature()
	_check(_world._features.size() == 2 and _world._walkways.paths.size() == 3, "Both plots were placed with their entrance footpaths (%d footpaths)" % _world._walkways.paths.size())

	# A lamp row over the 45° grid runs along a diagonal, its lamps turned square to it; right-angle rows stay as they were.
	await _grid_mode_world(2)
	_world._select_tool(Action.LAMP)
	_world._begin_feature(Vector2(480, 240))
	_world._update_feature(Vector2(720, 480))
	var diagonal_row: Array = _world._lamp_stroke.nodes if _world._lamp_stroke != null else []
	_check(diagonal_row.size() == 3 and diagonal_row[1].position.is_equal_approx(Vector2(600, 360)) and diagonal_row[2].position.is_equal_approx(Vector2(720, 480)), "A 45° Grid lamp row runs along a diagonal one cell in each axis per lamp")
	_check(diagonal_row.all(func(lamp): return absf(fposmod(lamp.rotation, PI * 0.5) - PI * 0.25) < 0.01), "Diagonal lamps are turned by eighths of a turn")
	_world._update_feature(Vector2(840, 240))
	var straight_row: Array = _world._lamp_stroke.nodes if _world._lamp_stroke != null else []
	_check(straight_row.size() == 4 and straight_row.all(func(lamp): return is_zero_approx(lamp.rotation) and is_equal_approx(lamp.position.y, 240.0)), "A flat finger path makes a flat row with straight lamps")
	_world._finish_feature()
	await _grid_mode_world(1)
	_world._select_tool(Action.LAMP)
	_world._begin_feature(Vector2(480, 240))
	_world._update_feature(Vector2(720, 480))
	var square_row: Array = _world._lamp_stroke.nodes if _world._lamp_stroke != null else []
	_check(square_row.size() == 3 and square_row.all(func(lamp): return is_zero_approx(lamp.rotation) and (is_equal_approx(lamp.position.x, 480.0) or is_equal_approx(lamp.position.y, 240.0))), "A right-angle lamp row still runs along one axis")
	_world._cancel_feature()
	# Lamps beside a 45° road with the Magnet.
	await _grid_mode_world(2, true)
	_world._roads.replace([PackedVector2Array([Vector2(240, 240), Vector2(840, 840)])])
	_world._select_tool(Action.LAMP)
	_world._begin_feature(Vector2(480, 520))
	_world._update_feature(Vector2(600, 640))
	var road_lamps: Array = _world._lamp_stroke.nodes if _world._lamp_stroke != null else []
	var beside: bool = not road_lamps.is_empty()
	for lamp in road_lamps: beside = beside and absf(_distance_to_polyline(lamp.position, PackedVector2Array([Vector2(240, 240), Vector2(840, 840)])) - 40.0) < 1.0
	_check(beside and _world._feature_valid, "Magnet lamps stand beside a 45° road at the usual distance")
	_world._cancel_feature()


## A street with a footpath on each side: the road along y = 400, footpaths 40 units off.
func _tap_street(road: PackedVector2Array, sides := [-40.0, 40.0], walk_from := 60.0, walk_to := 820.0) -> void:
	_world = await TestSupport.fresh_world(self, _world, true, true)
	_clear_network()
	_world._toolbar.grid_mode = 0
	_world._roads.replace([road])
	var axis := (road[1] - road[0]).normalized()
	var normal := axis.orthogonal()
	var walks: Array = []
	for side in sides:
		walks.append(PackedVector2Array([road[0] + axis * walk_from + normal * side, road[0] + axis * walk_to + normal * side]))
	_world._walkways.replace(walks)
	_world._traffic.adopt_network()
	_world._select_tool(Action.WALKWAY)
	await process_frame


func _tap_world(point: Vector2, touch := false) -> void:
	if touch:
		_touch(0, true, _screen(point))
		_touch(0, false, _screen(point))
	else:
		_mouse(true, _screen(point))
		_mouse(false, _screen(point))
	await process_frame


## Nothing may come of a tap: no footpath, no history step.
func _tap_does_nothing(point: Vector2, label: String) -> void:
	var walks: int = _world._walkways.paths.size()
	var history: int = _world._history.size()
	_check(WalkCrossings.plan_auto_crossing(_world, point).is_empty(), label + " (plan)")
	await _tap_world(point)
	_check(_world._walkways.paths.size() == walks and _world._history.size() == history and _world._walkways.preview_crossing.is_empty(), label)


func _tap_crossings() -> void:
	var road := PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])
	await _tap_street(road)
	var before_paths: int = _world._walkways.paths.size()
	var history: int = _world._history.size()
	var plan := WalkCrossings.plan_auto_crossing(_world, Vector2(640, 410))
	_check(not plan.is_empty() and plan.path.size() == 2 and absf(plan.path[0].x - 640.0) < 1.0 and absf(plan.path[1].x - 640.0) < 1.0, "A tap between two footpaths plans a straight crossing")
	if not plan.is_empty():
		_check(absf(plan.path[0].y - 360.0) <= 3.5 and absf(plan.path[1].y - 440.0) <= 3.5 and plan.crossing.point.distance_to(Vector2(640, 400)) < 1.0, "The plan reaches past both footpath axes and the zebra sits on the road centre")
	_check(not _routed(Vector2(640, 360), Vector2(640, 440)), "The two footpaths are not joined before the tap")
	# Mouse press: live preview of the footpath and zebra, nothing added yet.
	_mouse(true, _screen(Vector2(640, 410)))
	_check(_world._walkways.paths.size() == before_paths and not _world._walkways.preview_crossing.is_empty() and _world._walkways.preview.size() == 2, "A pressed finger on the street shows the crossing preview")
	_mouse(false, _screen(Vector2(640, 410)))
	await process_frame
	_check(_world._walkways.paths.size() == before_paths + 1 and _world._walkways.crossings.roads.size() == 1 and _world._walkways.preview_crossing.is_empty(), "Lifting the finger adds one footpath and one zebra")
	_check(_world._history.size() == history + 1, "The crossing is one undo step")
	_check(_routed(Vector2(640, 360), Vector2(640, 440)) and _routed(Vector2(300, 360), Vector2(900, 440)), "A figure can walk over the new crossing to the other footpath")
	await _click_tool(Action.UNDO)
	_check(_world._walkways.paths.size() == before_paths and _world._walkways.crossings.roads.is_empty(), "Undo takes the crossing away again")
	await _click_tool(Action.REDO)
	_check(_world._walkways.paths.size() == before_paths + 1 and _world._walkways.crossings.roads.size() == 1, "Redo brings it back")
	var saved := Main.WorldStore.capture(_world)
	_check(saved.walkways.size() == before_paths + 1 and not saved.has("walkway_road_crossings"), "The crossing is an ordinary saved footpath")
	# The eraser removes it like any footpath.
	_world._select_tool(Action.WALKWAY_ERASE)
	_world._walkways.erase(Vector2(640, 380), Vector2(640, 420), 20.0)
	_check(_world._walkways.crossings.roads.is_empty(), "The eraser removes the crossing")
	_world._select_tool(Action.WALKWAY)
	# A second tap too close to the first one does nothing; one farther along is fine.
	await _tap_street(road)
	await _tap_world(Vector2(640, 400))
	await _tap_does_nothing(Vector2(680, 400), "A tap next to an existing zebra adds nothing")
	await _tap_world(Vector2(820, 400), true)
	_check(_world._walkways.crossings.roads.size() == 2, "A touch tap farther along makes a second crossing")
	# The pointer slop: dragging away makes an ordinary stroke, returning does not make a crossing.
	await _tap_street(road)
	var paths: int = _world._walkways.paths.size()
	_mouse(true, _screen(Vector2(640, 410)))
	_motion(_screen(Vector2(700, 410)))
	_check(_world._walkways.preview_crossing.is_empty() and _world._walk_crossing_plan.is_empty(), "Dragging past the tap slop drops the crossing preview")
	_motion(_screen(Vector2(640, 410)))
	_mouse(false, _screen(Vector2(640, 410)))
	await process_frame
	_check(_world._walkways.crossings.roads.is_empty() and _world._walk_crossing_plan.is_empty(), "Pulling back to the start after a drag adds no crossing")
	await _tap_street(road)
	paths = _world._walkways.paths.size()
	_mouse(true, _screen(Vector2(640, 400)))
	_motion(_screen(Vector2(640, 400 + 120)))
	_mouse(false, _screen(Vector2(640, 400 + 120)))
	await process_frame
	_check(_world._walkways.paths.size() == paths + 1 and Walkways.length(_world._walkways.paths[-1]) > 100.0, "A drag from the street is an ordinary footpath stroke")
	await _tap_street(road)
	paths = _world._walkways.paths.size()
	_mouse(true, _screen(Vector2(640, 410)))
	_check(not _world._walk_crossing_plan.is_empty(), "A press plans the crossing")
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key, true)
	await process_frame
	_check(_world._walk_crossing_plan.is_empty() and _world._walkways.preview_crossing.is_empty() and _world._walkways.paths.size() == paths, "Escape clears the crossing preview and changes nothing")
	_mouse(false, _screen(Vector2(640, 410)))
	await process_frame
	_check(_world._walkways.paths.size() == paths, "The release after Escape adds nothing")
	# Grid modes keep the tap and the stroke apart.
	for mode in [1, 2]:
		await _tap_street(road)
		_world._toolbar.grid_mode = mode
		await _tap_world(Vector2(640, 410))
		_check(_world._walkways.crossings.roads.size() == 1, "A tap crosses the street with Grid mode %d" % mode)
	# An oblique street.
	var diagonal := PackedVector2Array([Vector2(240, 240), Vector2(840, 840)])
	await _tap_street(diagonal, [-40.0, 40.0], 120.0, 700.0)
	var diagonal_plan := WalkCrossings.plan_auto_crossing(_world, Vector2(540, 540))
	_check(not diagonal_plan.is_empty(), "A 45° street gets a crossing")
	await _tap_world(Vector2(540, 540))
	_check(_world._walkways.crossings.roads.size() == 1 and _routed(Vector2(540, 540) + Vector2(1, -1).normalized() * 40.0, Vector2(540, 540) - Vector2(1, -1).normalized() * 40.0), "The 45° crossing joins the footpaths on both sides")
	# A house door on the far side takes the place of a footpath.
	await _tap_street(road, [-40.0])
	var house = Christmas._place_feature(_world, Action.COTTAGE, Vector2(640, 280))
	_world._select_tool(Action.WALKWAY)
	_check(house != null, "A cottage stands north of the street")
	if house != null:
		var door: Vector2 = house.exit_global()
		var door_plan := WalkCrossings.plan_auto_crossing(_world, Vector2(door.x, 400))
		_check(not door_plan.is_empty() and (door_plan.path[0].distance_to(door) < 0.5 or door_plan.path[1].distance_to(door) < 0.5), "A door across the street is a crossing end: %s door %s" % [door_plan, door])
		await _tap_world(Vector2(door.x, 400))
		_check(_world._walkways.crossings.roads.size() == 1 and _routed(door, Vector2(door.x, 440)), "A figure walks from the door over the crossing")
	var garden = Christmas._place_feature(_world, Action.GARDEN, Vector2(900, 150))
	_world._select_tool(Action.WALKWAY)
	_check(garden != null, "A garden stands north of the street")
	if garden != null:
		# Bring the gate to 70 units from the street axis.
		garden.position.y += 330.0 - garden.to_global(Vector2(0, garden.art_bounds().end.y - 4.0)).y
		var gate: Vector2 = garden.to_global(Vector2(0, garden.art_bounds().end.y - 4.0))
		var gate_plan := WalkCrossings.plan_auto_crossing(_world, Vector2(gate.x, 400))
		_check(not gate_plan.is_empty() and (gate_plan.path[0].distance_to(gate) < 0.5 or gate_plan.path[1].distance_to(gate) < 0.5), "A garden gate across the street can be a crossing end")
	# A door nearer than the footpath behind the house is the end, not the footpath through the house.
	await _tap_street(road, [-40.0])
	var front = Christmas._place_feature(_world, Action.COTTAGE, Vector2(640, 293))
	_world._select_tool(Action.WALKWAY)
	_check(front != null, "A cottage stands close to the street with no footpath at its door")
	if front != null:
		var walks_now: Array = _world._walkways.paths.duplicate()
		walks_now.append(PackedVector2Array([Vector2(560, 315), Vector2(720, 315)]))
		_world._walkways.replace(walks_now)
		var front_door: Vector2 = front.exit_global()
		var front_plan := WalkCrossings.plan_auto_crossing(_world, Vector2(640, 400))
		_check(not front_plan.is_empty() and (front_plan.path[0].distance_to(front_door) < 0.5 or front_plan.path[1].distance_to(front_door) < 0.5), "A door in front of a footpath is chosen before the footpath behind the house")
	# Cases without a crossing.
	await _tap_street(road, [-40.0])
	await _tap_does_nothing(Vector2(640, 400), "A footpath on one side only gives no crossing")
	await _tap_street(road, [])
	await _tap_does_nothing(Vector2(640, 400), "A street without footpaths gives no crossing")
	await _tap_street(road)
	await _tap_does_nothing(Vector2(640, 600), "A tap on bare meadow gives no crossing")
	await _tap_does_nothing(Vector2(222, 400), "No crossing at a dead end of the street")
	await _tap_street(road)
	_world._roads.replace([road, PackedVector2Array([Vector2(640, 400), Vector2(640, 200)])])
	await _tap_does_nothing(Vector2(660, 400), "No crossing at a junction")
	await _tap_street(road)
	_world._roads.add_forest(PackedVector2Array([Vector2(500, 400), Vector2(800, 400)]))
	_world._roads.refresh()
	await _tap_does_nothing(Vector2(640, 400), "No crossing on a forest track")
	await _tap_street(road)
	_world._streams.replace([PackedVector2Array([Vector2(640, 260), Vector2(640, 540)])])
	await _tap_does_nothing(Vector2(640, 400), "No crossing on a bridge over a stream")
	await _tap_does_nothing(Vector2(700, 400), "No crossing at the ramp of a bridge over a stream")
	await _tap_street(road)
	_check(not WalkCrossings.plan_auto_crossing(_world, Vector2(700, 400)).is_empty(), "The street has a crossing at x = 700 while it is dry")
	_world._streams.replace([PackedVector2Array([Vector2(700, 200), Vector2(700, 350)])])
	await _tap_does_nothing(Vector2(700, 400), "A stream beside the footpath end stops the crossing")
	await _tap_street(road)
	var curve := Curve2D.new()
	for i in 29: curve.add_point(Vector2(640, 280 + i * 5))
	var track := Main.Track.new()
	track.use_curve(curve, false)
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	await _tap_does_nothing(Vector2(650, 400), "No crossing next to rails")
	var bend := PackedVector2Array([Vector2(200, 400), Vector2(640, 400), Vector2(640, 800)])
	await _tap_street(bend, [-40.0, 40.0], 100.0, 500.0)
	_check(not WalkCrossings.plan_auto_crossing(_world, Vector2(450, 400)).is_empty(), "The same street has a crossing on its straight part")
	await _tap_does_nothing(Vector2(620, 400), "No crossing in a sharp bend")
	await _tap_street(road)
	var stop = Christmas._place_feature(_world, Action.BUS_STOP, Vector2(640, 440))
	_world._select_tool(Action.WALKWAY)
	_check(stop != null, "A bus stop stands by the street")
	await _tap_does_nothing(Vector2(660, 400), "No crossing at a bus stop")
	await _tap_street(road, [80.0, -40.0])
	var blocker = Christmas._place_feature(_world, Action.COTTAGE, Vector2(640, 335))
	_world._select_tool(Action.WALKWAY)
	_check(blocker != null, "A cottage stands between the street and its north footpath")
	await _tap_does_nothing(Vector2(640, 400), "No crossing through a house")
	await _tap_street(road)
	_world._roads.replace([road, PackedVector2Array([Vector2(200, 470), Vector2(1100, 470)])])
	await _tap_does_nothing(Vector2(640, 400), "No crossing over a second street close by")
	# The tool is the Chodník tool only.
	await _tap_street(road)
	_world._select_tool(Action.HAND)
	await _tap_world(Vector2(640, 400))
	_check(_world._walkways.crossings.roads.is_empty(), "Other tools do not plan crossings")


func _check(condition: bool, label: String) -> void:
	_manifest.record(condition, label)
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)


func _screen(world_pos: Vector2) -> Vector2:
	return _world.get_canvas_transform() * world_pos


func _button_center(action: int) -> Vector2:
	return TestSupport.button_center(_world, action)


func _click_tool(action: int) -> void:
	await TestSupport.select_tool(self, _world, action)


func _draw_route(y: float) -> void:
	_mouse(true, _screen(Vector2(350, y)))
	_motion(_screen(Vector2(1150, y)))
	_mouse(false, _screen(Vector2(1150, y)))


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
