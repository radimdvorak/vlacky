extends "res://tests/play_suite_base.gd"
## Svět: krajina, vodní toky a mosty, stavby, zahrady, hřiště, domy, chodníky a pěší. Silnice a křižovatky jsou v play_roads_test.gd.
const BoatSupport := preload("res://tests/boat_test_support.gd")
const Walkways := preload("res://scripts/walkways.gd")
const WorldPresets := preload("res://scripts/world_presets/world_presets.gd")
const WorldPlan := preload("res://scripts/world_presets/plan.gd")
const BuildingAids := preload("res://scripts/building_aids.gd")
const CrossingRules := preload("res://scripts/walkway_crossings.gd")

func _run() -> void:
	_saved_buses = _bus_levels()
	_suite_label = "Play world"
	await _fresh()
	var scenarios := [
		_landscape_painting, _landscape_clearance_index, _streams_and_bridges, _manual_road_bridges, _generated_world, _finished_worlds, _lake_building,
		_roads_and_junctions, _road_crossings, _road_protection, _gardens, _playgrounds, _house_doors, _observatory_visits, _walkways, _walkway_anchors, _walkway_geometry,
		_walkway_graph_regressions, _walkway_goal_preference, _walkway_limits, _walkway_cell_walks, _walkway_erase_laziness, _walkway_clearance, _walkway_road_crossings, _walkway_rail_crossings,
		_walkway_footbridges, _walkway_lake_guard, _walkway_crossing_budgets, _walkway_zebra_priority, _walking_presentation, _walking_trips,
		_transit_journeys, _transit_interchange, _full_transfer_preserves_journey, _walking_figures, _symmetric_reach_and_step_off, _play_waits_for_footpath_home, _walk_retry_backoff, _bus_fingerprint_stability, _fingerprint_availability, _session_isolation, _fences_follow_edits, _yard_entrance_walks, _walking_arrival_safety, _undo_home_link, _wish_open_places_parity, _walk_saved, _pause_holds_figures, _pause_keeps_child_actions, _produce_takers, _automatic_events_keep_history,
		_platform_to_garden, _crossing_road_connections, _road_corridor_regressions, _road_single_layer, _road_contact_regressions,
		_crossing_cache_regressions, _building_under_vehicles, _environment_and_appearance, _season_auto_ui, _season_auto_boat, _structures_and_houses, _rotating_houses, _rock_clusters,
		_tunnel_resize_input, _crate_wishes_checks
	]
	if "--streams-only" in OS.get_cmdline_user_args(): scenarios = [_streams_and_bridges]
	if "--finished-worlds-only" in OS.get_cmdline_user_args(): scenarios = [_finished_worlds]
	if "--garden-only" in OS.get_cmdline_user_args(): scenarios = [_gardens]
	if "--playground-only" in OS.get_cmdline_user_args(): scenarios = [_playgrounds]
	if "--house-doors-only" in OS.get_cmdline_user_args(): scenarios = [_house_doors]
	if "--observatory-only" in OS.get_cmdline_user_args(): scenarios = [_observatory_visits]
	if "--transit-only" in OS.get_cmdline_user_args(): scenarios = [_transit_journeys]
	if "--walkway-crossings-only" in OS.get_cmdline_user_args(): scenarios = [_walkway_road_crossings, _walkway_rail_crossings, _walkway_footbridges, _walkway_lake_guard, _walkway_crossing_budgets, _walkway_zebra_priority]
	if "--pause-only" in OS.get_cmdline_user_args(): scenarios = [_pause_holds_figures, _pause_keeps_child_actions]
	if "--history-only" in OS.get_cmdline_user_args(): scenarios = [_walking_figures, _produce_takers, _automatic_events_keep_history]
	if "--fences-only" in OS.get_cmdline_user_args(): scenarios = [_session_isolation, _fences_follow_edits, _yard_entrance_walks]
	if "--limits-only" in OS.get_cmdline_user_args(): scenarios = [_walkway_limits, _walkway_crossing_budgets]
	await _run_scenarios(scenarios)
	await _finish()

func _landscape_painting() -> void:
	await _fresh()
	var toolbar = _world._toolbar
	_control_tap(Action.LANDSCAPE)
	await process_frame
	_check(toolbar.group_menu_open(Action.LANDSCAPE) and toolbar._buttons[Action.FOREST].is_visible_in_tree(), "Landscape button opens forest, field and meadow picker")
	_control_tap(Action.FOREST, true)
	_check(_world._tool == Action.FOREST and not toolbar.picker_open(), "Touch chooses forest and closes picker")
	var history: int = _world._history.size()
	_stroke([Vector2(240, 260), Vector2(740, 260)])
	var forest: Dictionary = _world._landscape.cells.duplicate()
	_check(not forest.is_empty() and _world._history.size() == history + 1 and _world._tool == Action.FOREST, "A long forest stroke makes one undo step and keeps brush selected")
	var continuous := true
	for x in range(5, 15): continuous = continuous and forest.get(Vector2i(x, 5)) == "forest"
	_check(continuous, "Sparse pointer motion paints a continuous band without gaps")
	_world._undo_last_track()
	_check(_world._landscape.cells.is_empty(), "One undo removes entire landscape stroke")
	_world._redo_last_action()
	_check(_world._landscape.cells == forest, "Redo restores deterministic landscape cells")
	_tool(Action.FIELD)
	_stroke([Vector2(650, 260), Vector2(950, 260)])
	_check(_world._landscape.cells.get(Vector2i(14, 5)) == "field" and _world._landscape.cells.get(Vector2i(6, 5)) == "forest", "Field brush replaces forest only within its stroke")
	var mixed: Dictionary = _world._landscape.cells.duplicate()
	_tool(Action.MEADOW)
	_stroke([Vector2(480, 260)])
	_check(not _world._landscape.cells.has(Vector2i(10, 5)), "Meadow restores original empty ground")
	_world._undo_last_track()
	_check(_world._landscape.cells == mixed, "Undo meadow restores previous forest and field")
	_tool(Action.FOREST)
	history = _world._history.size()
	_stroke([Vector2(300, 260)])
	_check(_world._history.size() == history, "Painting identical terrain adds no empty undo step")
	_touch_world(0, true, Vector2(350, 500))
	_check(_world._painting and _world._landscape.cells != mixed, "Touch brush paints a live preview")
	_touch_world(1, true, Vector2(900, 480))
	_touch_world(1, false, Vector2(900, 480))
	_touch_world(0, false, Vector2(350, 500))
	_check(not _world._painting and _world._landscape.cells == mixed and _world._history.size() == history, "Second finger rolls back unfinished paint before navigation")
	_world._camera.position = Vector2.ZERO
	_world._camera.zoom = Vector2.ONE
	_world._camera.force_update_scroll()
	_mouse(true, _screen(Vector2(350, 500)))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(350, 500)))
	_check(_world._landscape.cells == mixed, "Focus loss cancels unfinished landscape stroke")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_tool(Action.TRACK)
	_stroke([Vector2(200, 260), Vector2(1100, 260)])
	_check(_world._tracks.size() == 1 and _world._landscape.cells == mixed, "Railway can be built through forest and field without changing painted ground")
	_check(not _world._landscape.decoration_clear(Vector2(500, 260), 27) and _world._landscape.decoration_clear(Vector2(500, 150), 27), "Tree clearance protects track while preserving nearby forest")
	_tool(Action.TRAIN)
	_stroke([Vector2(600, 260)])
	var train = _world._trains[0]
	train.set_process(false)
	_tool(Action.FIELD)
	_stroke([Vector2(600, 260), Vector2(900, 260)])
	_check(train.stopped and _world._trains.size() == 1 and _world._switches.is_empty(), "Painting across a locomotive leaves trains and junctions untouched")
	_tool(Action.STATION)
	_stroke([Vector2(950, 150)])
	Support.settle_animations(self)
	var station = _world._station
	_check(not _world._landscape.decoration_clear(station.to_global(Main.Station.BOUNDS.get_center()), 27), "Vegetation yields to station building and platform")
	_tool(Action.FOREST)
	_stroke([Vector2(300, 260)])
	_check(not _world._landscape.decoration_clear(Vector2(300, 260), 27), "Painting over existing rails applies same clearing rule")
	_tool(Action.ERASE)
	_stroke([Vector2(280, 260), Vector2(320, 260)])
	_check(_world._landscape.decoration_clear(Vector2(300, 260), 27) and _world._landscape.cells.get(Vector2i(6, 5)) == "forest", "Removing railway reveals original forest again")
	_world._undo_last_track()
	_check(not _world._landscape.decoration_clear(Vector2(300, 260), 27), "Undo rail erasing restores forest clearing")
	var landscape: Dictionary = _world._landscape.cells.duplicate()
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data), "Painted railway snapshot validates")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._landscape.cells == landscape, "Reload preserves every painted cell and type")
	_world._reset_world()
	_check(_world._landscape.cells.is_empty(), "Reset clears painted landscape")
	_world._undo_last_track()
	_check(_world._landscape.cells == landscape, "Undo reset restores all painted landscape")
	toolbar = _world._toolbar
	_control_tap(Action.LANDSCAPE)
	_control_tap(Action.PASSENGERS)
	_check(toolbar.group_menu_open(Action.PASSENGERS) and not toolbar.group_menu_open(Action.LANDSCAPE), "Passenger and landscape menus are mutually exclusive")
	_control_tap(Action.LANDSCAPE)
	var before: Dictionary = _world._landscape.cells.duplicate()
	_stroke([Vector2(200, 120), Vector2(500, 120)])
	_check(not toolbar.picker_open() and _world._landscape.cells == before, "Outside gesture closes landscape picker without painting")
	root.size = Vector2i(320, 420)
	await process_frame
	await process_frame
	_control_tap(Action.LANDSCAPE, true)
	await process_frame
	var picker: Rect2 = toolbar._group_panels[Action.LANDSCAPE].get_global_rect()
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(picker) and not picker.intersects(toolbar._panel.get_global_rect()) and not picker.intersects(toolbar._home.get_global_rect()), "Landscape menu fits narrow screen without covering other controls")
	_control_tap(Action.MEADOW, true)
	_check(_world._tool == Action.MEADOW and not toolbar.picker_open(), "Narrow touch menu selects meadow brush")


func _landscape_clearance_index() -> void:
	await _fresh()
	var curve := Curve2D.new()
	for i in 101: curve.add_point(Vector2(-400 + i * 20, 240 + sin(i * 0.1) * 150))
	var track := Main.Track.new()
	track.use_curve(curve, false)
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._refresh_station_stops()
	for radius in [12.0, 27.0, 90.0]:
		var matches := true
		for y in range(0, 500, 29):
			for x in range(-450, 1650, 31):
				var point := Vector2(x, y)
				var expected: bool = curve.get_closest_point(point).distance_to(point) >= Main.Track.BED_HALF + radius + 8
				matches = matches and _world._landscape.decoration_clear(point, radius) == expected
		_check(matches, "Spatial index matches full curved-track search including negative coordinates: " + str(radius))
	var field_matches := true
	for y in range(-2, 10):
		for x in range(-2, 15):
			var cell := Vector2i(x, y)
			var expected := 0
			for row in 3:
				for column in 3:
					var point := Vector2(cell) * 48 + Vector2(9 + column * 15, 11 + row * 14)
					if curve.get_closest_point(point).distance_to(point) >= Main.Track.BED_HALF + 20: expected += 1
			field_matches = field_matches and _world._landscape._decorations(cell, "field").size() == expected
	_check(field_matches, "Whole-field clearance shortcut preserves every ear beside curved rails and at cell boundaries")
	var at := Vector2(200, 240 + sin(30 * 0.1) * 150)
	var far := Vector2i(80, 80)
	_world._landscape._decorations(far, "forest")
	_world._landscape._decorations(Vector2i(4, 5), "forest")
	_world._tracks.clear()
	track.hide()
	_world._refresh_station_stops()
	_check(not _world._landscape._decor_cache.has(Vector2i(4, 5)) and _world._landscape.decoration_clear(at, 27), "Removing railway invalidates nearby decorations and track index")
	_check(_world._landscape._decor_cache.has(far), "Local geometry edits preserve distant forest decorations")
	var terrain := _world._landscape
	terrain._decorations(Vector2i(4, 5), "forest")
	terrain.cells = {}
	_check(terrain._decor_cache.is_empty(), "Replacing terrain through history cannot reuse stale decoration cache")
	for y in range(-8, 24):
		for x in range(-8, 48): terrain.cells[Vector2i(x, y)] = "field"
	terrain._sync_chunks(Rect2(-100, -100, 1600, 800))
	terrain._prepare_pending()
	_check(terrain.preparation_pending(), "Cold terrain leaves work for later frames rather than building the entire field at once")
	# Replacing a partly prepared world must discard its remaining old decoration work.
	terrain.cells = {Vector2i(1, 1): "forest"}
	for i in 200:
		if not terrain.preparation_pending(): break
		terrain._prepare_pending()
	_check(not terrain.preparation_pending() and terrain._decor_cache.size() == 1 and terrain._decor_cache[Vector2i(1, 1)].kind == "forest", "Queued terrain completes with current data after replacing a partially prepared world")
	var cell := Vector2i(1, 1)
	var before: Array = terrain._decor_cache[cell].items.duplicate(true)
	_world._roads.set_preview([PackedVector2Array([Vector2(-100, 72), Vector2(300, 72)])])
	_check(not terrain._decor_cache.has(cell) and terrain._decorations(cell, "forest").is_empty(), "Road preview clears cached trees in its corridor")
	_world._roads.set_preview([])
	_check(not terrain._decor_cache.has(cell) and terrain._decorations(cell, "forest") == before, "Cancelling road preview restores the original forest decorations")


func _environment_and_appearance() -> void:
	await _fresh()
	_world._set_appearance("light")
	_tool(Action.FOREST)
	_stroke([Vector2(240, 230), Vector2(520, 230)])
	_tool(Action.FIELD)
	_stroke([Vector2(780, 230), Vector2(1000, 230)])
	_tool(Action.TRACK)
	_stroke([Vector2(200, 420), Vector2(1100, 420)])
	_tool(Action.TRAIN)
	_stroke([Vector2(600, 420)])
	_world._trains[0].set_process(false)
	_tool(Action.STATION)
	_stroke([Vector2(900, 310)])
	Support.settle_animations(self)
	var before := Main.WorldStore.capture(_world)
	var toolbar = _world._toolbar
	_control_tap(Action.ENVIRONMENT)
	await process_frame
	_check(toolbar.environment_menu_open() and Action.EVENING not in Main.Toolbar.TOOLS and toolbar._buttons[Action.EVENING].is_visible_in_tree(), "Environment menu groups seasons and evening without separate evening toolbar button")
	var actions := [Action.SPRING, Action.SUMMER, Action.AUTUMN, Action.WINTER]
	for i in actions.size():
		var history: int = _world._history.size()
		_control_tap(actions[i], i % 2 == 0)
		var season: String = Main.Toolbar.SEASON_ACTIONS[actions[i]]
		_check(_world._season == season and toolbar.environment_menu_open() and toolbar._buttons[actions[i]].selected, "Mouse or touch selects season and keeps environment menu available: " + season)
		var data := Main.WorldStore.capture(_world)
		var unchanged := true
		for key in ["tracks", "trains", "stations", "cargo", "landscape", "switches", "features", "camera"]: unchanged = unchanged and before[key] == data[key]
		_check(unchanged and Main.WorldStore.validate(data) and _world._history.size() == history + 1, "Season changes only appearance and makes one undo step: " + season)
	var history: int = _world._history.size()
	_control_tap(Action.WINTER)
	_check(_world._history.size() == history, "Selecting active season adds no empty history step")
	_world._undo_last_track()
	_check(_world._season == "autumn", "Undo restores previous season")
	_world._redo_last_action()
	_check(_world._season == "winter", "Redo restores winter without moving scenery")
	_control_tap(Action.ENVIRONMENT, true)
	_control_tap(Action.EVENING, true)
	_check(_world._evening and _world._season == "winter", "Evening combines with selected season")
	toolbar.close_menus()
	_control_tap(Action.WORLD)
	await process_frame
	_control_tap(Action.DARK_APPEARANCE)
	_check(_world._appearance.mode == "dark" and _world._appearance.dark and toolbar._dark and toolbar._zoom_control.dark and toolbar._remove.dark, "Dark game appearance is chosen in the main menu and reaches toolbar, zoom and carried-object target")
	_check(toolbar.group_menu_open(Action.WORLD) and toolbar._buttons[Action.DARK_APPEARANCE].selected, "Main menu stays open and shows the chosen appearance")
	_check(not toolbar._environment_rows.any(func(row): return row.is_ancestor_of(toolbar._buttons[Action.DARK_APPEARANCE])), "Appearance is no longer part of the environment menu")
	toolbar.close_menus()
	_control_tap(Action.ENVIRONMENT)
	await process_frame
	_control_tap(Action.DAY)
	_check(not _world._evening and _world._appearance.dark, "Scene daylight remains independent of dark game appearance")
	await process_frame
	var shade: Node = _world.get_children().filter(func(node): return node.get_script() == Main.Atmosphere)[0]
	_check(not shade.visible, "Dark game appearance does not dim the daytime 2D scene")
	_world._set_evening(true)
	await process_frame
	_check(shade.visible, "Evening dims the 2D scene under dark game appearance")
	_world._set_evening(false)
	_world._undo_last_track()
	_check(_world._evening and _world._appearance.mode == "dark", "Undo scene light preserves device appearance preference")
	var night := Main.WorldStore.capture(_world)
	await _fresh()
	Main.WorldStore.restore(_world, night)
	_check(_world._season == "winter" and _world._evening and _world._appearance.mode == "dark" and _world._toolbar._dark, "Reload restores season, scene light and game appearance")
	_world._reset_world()
	_check(_world._season == "summer" and not _world._evening and _world._appearance.mode == "dark", "Reset restores summer daylight while retaining game appearance preference")
	_world._undo_last_track()
	_check(_world._season == "winter" and _world._evening, "Undo reset restores seasonal scene")
	toolbar = _world._toolbar
	toolbar.close_menus()
	_control_tap(Action.WORLD)
	await process_frame
	_control_tap(Action.LIGHT_APPEARANCE, true)
	_check(not _world._appearance.dark and not toolbar._dark and _world._evening, "Light override changes controls without cancelling evening scene")
	_control_tap(Action.AUTO_APPEARANCE)
	_check(_world._appearance.mode == "auto" and toolbar._buttons[Action.AUTO_APPEARANCE].selected, "Auto appearance can be restored through menu")
	var snapshot := Main.HistoryState.capture(_world)
	_stroke([Vector2(160, 120), Vector2(450, 120)])
	_check(not toolbar.picker_open() and without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(snapshot), "Outside environment gesture dismisses menu without editing world")
	_control_tap(Action.ENVIRONMENT)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_check(not toolbar.environment_menu_open(), "Escape dismisses environment menu")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.ENVIRONMENT, true)
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(toolbar._environment_panel.get_global_rect()), "All environment choices fit narrow window")
	_control_tap(Action.SPRING, true)
	_control_tap(Action.DAY, true)
	_check(_world._season == "spring" and not _world._evening, "Every environment row remains usable by touch on narrow screen")
	toolbar.close_menus()
	_control_tap(Action.WORLD, true)
	await process_frame
	var narrow_panel: PanelContainer = toolbar._group_panels[Action.WORLD]
	var narrow_scroll: ScrollContainer = toolbar._settings_scroll
	var narrow_caption: Label = narrow_scroll.get_child(0).get_child(0).get_child(0)
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(narrow_panel.get_global_rect()), "Main menu with appearance fits narrow window")
	_check(toolbar._version_label != null and toolbar._version_label.is_visible_in_tree() and toolbar._version_label.size.x > 10.0 and toolbar._version_label.size.y > 6.0 and narrow_scroll.get_global_rect().encloses(toolbar._version_label.get_global_rect()) and not toolbar._version_label.get_global_rect().intersects(narrow_caption.get_global_rect()), "Version label remains visible without overlap inside narrow world menu")
	_control_tap(Action.DARK_APPEARANCE, true)
	_check(_world._appearance.dark, "Appearance is usable by touch in the main menu on narrow screen")
	toolbar.close_menus()
	_control_tap(Action.ENVIRONMENT, true)
	await process_frame
	await _weather_play()
	for hour in [0, 6, 7, 18, 19, 23]:
		_check(Main.Appearance.resolve("auto", false, false, hour) == (hour < 7 or hour >= 19), "Unsupported system theme falls back to local hour: " + str(hour))
	_check(Main.Appearance.resolve("auto", true, true, 12) and not Main.Appearance.resolve("auto", true, false, 23), "Supported device theme takes precedence over local time")
	_check(Main.Appearance.resolve("dark", true, false, 12) and not Main.Appearance.resolve("light", true, true, 23), "Explicit appearance overrides both device and clock")


## Automatic seasons in the environment menu: Auto lights up together with the
## running season, speeds appear only while it runs, and the open menu still
## fits a narrow window with touchable targets.
func _season_auto_ui() -> void:
	await _fresh()
	var toolbar = _world._toolbar
	_control_tap(Action.ENVIRONMENT)
	await process_frame
	_check(toolbar.environment_menu_open() and toolbar._buttons[Action.SEASON_AUTO].is_visible_in_tree() and not _world._season_auto and not toolbar._buttons[Action.SEASON_AUTO].selected, "Environment menu offers the Auto cycle switch, off at first")
	_check(not toolbar._season_speed_row.visible and not toolbar._buttons[Action.SEASON_FAST].is_visible_in_tree(), "Speed choices are hidden while Auto is off")
	_control_tap(Action.SEASON_AUTO)
	await process_frame
	_check(_world._season_auto and toolbar._buttons[Action.SEASON_AUTO].selected and toolbar._season_speed_row.visible and toolbar._buttons[Action.SEASON_NORMAL].selected and not toolbar._buttons[Action.SEASON_FAST].selected, "Auto on shows the speeds with ten minutes normal selected")
	_check(toolbar._buttons[Action.SUMMER].selected, "The running season stays marked while Auto runs")
	_world.advance_season_cycle(600.0)
	await process_frame
	_check(_world._season == "autumn" and toolbar._buttons[Action.AUTUMN].selected and not toolbar._buttons[Action.SUMMER].selected, "An automatic switch moves the season mark")
	_control_tap(Action.SEASON_FAST, true)
	_check(_world._season_auto_minutes == 5 and is_equal_approx(_world._season_auto_remaining, 300.0) and toolbar._buttons[Action.SEASON_FAST].selected and not toolbar._buttons[Action.SEASON_NORMAL].selected, "Touch chooses the fast five minutes and restarts the interval")
	_control_tap(Action.SEASON_SLOW)
	_check(_world._season_auto_minutes == 20 and is_equal_approx(_world._season_auto_remaining, 1200.0) and toolbar._buttons[Action.SEASON_SLOW].selected, "Choosing slow twenty minutes restarts the interval again")
	_control_tap(Action.AUTUMN)
	_check(not _world._season_auto and _world._season == "autumn" and not toolbar._buttons[Action.SEASON_AUTO].selected and not toolbar._season_speed_row.visible, "Choosing the running season switches Auto off and hides the speeds")
	_control_tap(Action.SEASON_AUTO)
	await process_frame
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(toolbar._environment_panel.get_global_rect()), "Environment menu with Auto and speeds fits a narrow window")
	var targets_ok := true
	for action in [Action.SEASON_AUTO, Action.SEASON_FAST, Action.SEASON_NORMAL, Action.SEASON_SLOW, Action.SPRING, Action.WINTER]:
		var button: Control = toolbar._buttons[action]
		targets_ok = targets_ok and button.size.x >= 40.0 and button.size.y >= 40.0 and button.is_visible_in_tree()
	_check(targets_ok, "Season and speed buttons keep touchable sizes on a narrow window")
	root.size = Vector2i(1000, 520)
	await process_frame
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(toolbar._environment_panel.get_global_rect()) and not toolbar._environment_panel.get_global_rect().intersects(toolbar._panel.get_global_rect()), "Environment menu with Auto fits a short 1000x520 window above the bottom toolbar")
	root.size = Vector2i(640, 360)
	await process_frame
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(toolbar._environment_panel.get_global_rect()) and not toolbar._environment_panel.get_global_rect().intersects(toolbar._panel.get_global_rect()), "Environment menu with Auto fits a compact 640x360 window above the bottom toolbar")
	toolbar.close_menus()
	root.size = Vector2i(1280, 720)
	await process_frame


## Automatic cycling across the lake: the boat freezes when the cycle reaches
## winter and floats again when it wraps back to spring.
func _season_auto_boat() -> void:
	await _fresh()
	BoatSupport.lake(self)
	var boat = BoatSupport.boat_on(self, BoatSupport.WATER)
	_check(boat != null and _world._boats.size() == 1, "A boat floats on the test lake")
	if boat == null: return
	boat.set_process(false)
	_world._set_season("spring")
	_world._set_season_auto(true)
	boat._process(0.1)
	_check(not boat.frozen, "The boat floats in the running spring")
	_world.advance_season_cycle(1800.0)
	boat._process(0.1)
	_check(_world._season == "winter" and boat.frozen, "Automatic winter freezes the boat")
	_world.advance_season_cycle(600.0)
	boat._process(0.1)
	_check(_world._season == "spring" and not boat.frozen, "Automatic spring thaws the boat again")
	_world._set_season_auto(false)


func _weather_play() -> void:
	# Continue with the real narrow-screen settings menu, not a separate harness.
	var fx = _world._weather_effects
	var toolbar = _world._toolbar
	var history: int = _world._history.size()
	_control_tap(Action.RAIN, true)
	_check(_world._weather == "rain" and toolbar._buttons[Action.RAIN].selected and toolbar.environment_menu_open(), "Touch selects rain and retains settings menu")
	fx._process(0.4)
	_check(fx.weights.x > 0 and fx.weights.x < 1 and fx.visible, "Weather fades in gradually")
	fx._process(0.4)
	_check(fx.weights == Vector3(1, 0, 0) and _world._history.size() == history + 1, "Rain selection makes exactly one undo step")
	_control_tap(Action.RAIN, true)
	_check(_world._history.size() == history + 1, "Reselecting active weather creates no empty undo step")
	_control_tap(Action.SNOW, true)
	fx._process(0.4)
	_check(fx.weights.x > 0 and fx.weights.y > 0, "Changing weather crossfades rain and snow")
	fx._process(0.4)
	_check(fx.weights == Vector3(0, 1, 0) and _world._season == "spring" and not _world._evening, "Snow is independent of season and daylight")
	_world._undo_last_track()
	_check(_world._weather == "rain" and fx.kind == "rain", "Undo restores previous weather effect and selection")
	_world._redo_last_action()
	_check(_world._weather == "snow" and toolbar._buttons[Action.SNOW].selected, "Redo restores snow")
	_world.set_simulation_paused(true)
	fx._process(0.8)
	var clock: float = fx.clock
	var pose: Transform2D = fx._snow.multimesh.get_instance_transform_2d(0)
	fx._process(0.2)
	_check(fx.clock == clock and fx._snow.multimesh.get_instance_transform_2d(0) == pose, "Pause freezes weather motion")
	_world._set_weather("fog")
	fx._process(0.8)
	_check(fx.weights == Vector3(0, 0, 1) and fx.clock == clock, "Weather can still change smoothly while game is paused")
	_world.set_simulation_paused(false)
	fx._process(0.1)
	_check(fx.clock > clock, "Weather animation resumes with traffic")
	var count: int = fx.get_child_count()
	_world._camera.zoom = Vector2.ONE * 0.4
	_world._pan_world(Vector2(10000, -10000))
	fx._process(0.1)
	_check(fx.get_child_count() == count and fx._rain.multimesh.instance_count == Main.Weather.RAIN_COUNT and fx._snow.multimesh.instance_count == Main.Weather.SNOW_COUNT, "Weather particle budget stays fixed when zooming or travelling across large worlds")
	var snapshot := Main.WorldStore.capture(_world)
	_check(snapshot.weather == "fog" and not snapshot.has("particles") and Main.WorldStore.validate(snapshot), "Only weather choice enters persisted world")
	_world._reset_world()
	_check(_world._weather == "clear", "New world starts without precipitation")
	_world._undo_last_track()
	_check(_world._weather == "fog", "Undo world reset restores weather")
	_world._set_weather("clear")
	fx._process(0.8)
	_check(not fx.visible and not fx.is_processing(), "Clear weather stops rendering and processing entirely")
	_world._set_weather("unknown")
	_check(_world._weather == "clear", "Unknown weather is ignored")


func _streams_and_bridges() -> void:
	await _fresh()
	_control_tap(Action.WATER, true)
	await process_frame
	_control_tap(Action.STREAM, true)
	_check(_world._tool == Action.STREAM and not _world._toolbar.picker_open(), "Water picker offers native touch stream tool")
	_stroke([Vector2(600, 150), Vector2(600, 550)])
	_check(_world._streams.paths.size() == 1 and _world._streams.bridges.is_empty() and _world._tool == Action.STREAM, "Stream can be drawn before rails and remains selected")
	var water: Array = _world._streams.paths.duplicate()
	_tool(Action.TRACK)
	_stroke([Vector2(180, 350), Vector2(1150, 350)])
	_check(_world._streams.bridges.size() == 1 and _world._streams.bridges[0].automatic_bridge, "Drawing rail over existing stream adds derived bridge")
	var bridge = _world._streams.bridges[0]
	_check(absf(bridge.position.x - 600) < 1 and bridge.half_length >= 60 and bridge.half_length < 80, "Bridge span includes real banks, ballast and dry approaches")
	_world._undo_last_track()
	_check(_world._tracks.is_empty() and _world._streams.bridges.is_empty() and _world._streams.paths == water, "Undoing railway keeps stream and removes its derived bridge")
	_world._redo_last_action()
	_check(_world._streams.bridges.size() == 1, "Redoing rail rebuilds bridge")
	_tool(Action.ERASE)
	_stroke([Vector2(560, 350), Vector2(640, 350)])
	_check(_world._streams.paths == water and _world._streams.bridges.is_empty(), "Erasing railway through stream leaves water and no floating bridge")
	_world._undo_last_track()
	_check(_world._streams.bridges.size() == 1, "Undo rail erasing restores bridge from geometry")
	await _fresh()
	_stroke([Vector2(160, 330), Vector2(1160, 330)])
	_stroke([Vector2(160, 470), Vector2(1160, 470)])
	_tool(Action.FOREST)
	_stroke([Vector2(580, 230), Vector2(580, 550)])
	var ground: Dictionary = _world._landscape.cells.duplicate()
	_tool(Action.STREAM)
	var history: int = _world._history.size()
	_stroke([Vector2(580, 160), Vector2(580, 560)])
	_check(_world._streams.bridges.size() == 2 and _world._history.size() == history + 1, "Stream across two existing rails creates both bridges in one undo step")
	_check(_world._landscape.cells == ground and not _world._landscape.decoration_clear(Vector2(580, 250), 27) and _world._landscape.decoration_clear(Vector2(680, 250), 27), "Water clears forest corridor without repainting underlying forest")
	_tool(Action.FIELD)
	_stroke([Vector2(580, 160), Vector2(580, 560)])
	_check(not _world._landscape.decoration_clear(Vector2(580, 250), 12), "Painting field over water also leaves its banks clear")
	_tool(Action.STREAM)
	_stroke([Vector2(800, 250), Vector2(580, 250)])
	_check(_world._streams.paths.size() == 2 and _world._streams.near_water(Vector2(580, 250)), "Tributary joins an existing stream centreline")
	_tool(Action.STREAM_ERASE)
	_stroke([Vector2(550, 330), Vector2(610, 330)])
	_check(_world._streams.bridges.size() == 1 and not _world._streams.near_water(Vector2(580, 330)), "Water eraser removes local crossing and its bridge while retaining other crossing")
	_world._undo_last_track()
	_check(_world._streams.bridges.size() == 2, "Undo water erasing restores both crossings")
	_world._redo_last_action()
	_check(_world._streams.bridges.size() == 1, "Redo water erasing updates bridge count again")
	_world._undo_last_track()
	var before := Main.HistoryState.capture(_world)
	_tool(Action.STREAM_ERASE)
	_touch_world(0, true, Vector2(580, 330))
	_touch_world(1, true, Vector2(780, 330))
	_touch_world(1, false, Vector2(780, 330))
	_touch_world(0, false, Vector2(580, 330))
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(before) and _world._streams.bridges.size() == 2, "Second finger rolls back preview erasing and all bridges atomically")
	_tool(Action.STREAM)
	_mouse(true, _screen(Vector2(900, 150)))
	_motion_world(Vector2(900, 550))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(900, 550)))
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(before) and _world._streams.preview.is_empty(), "Focus loss cancels new stream and preview bridges")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.features.is_empty() and data.streams.size() == 2, "Save stores waterways without serializing derived bridges as manual features")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._streams.paths.size() == 2 and _world._streams.bridges.size() == 2, "Reload reconstructs crossings over all restored rails")
	_tool(Action.BRIDGE)
	_stroke([Vector2(580, 330)])
	var manual = _world._features[-1]
	_check(manual.stream_managed and _world._streams.bridges.size() == 2, "Manual bridge at crossing shares one deck and no extra decorative river")
	var track = manual.attached_track
	_tool(Action.TRAIN)
	_stroke([Vector2(470, 330)])
	var train = _world._trains[-1]
	train.set_process(false)
	train.honk()
	for i in 180: train._process(1.0 / 60.0)
	_check(train.cars[0].position.x > 650 and train.track == track, "Train traverses automatic bridge normally")
	var all_bounds: Rect2 = _world._scene_bounds()
	_check(all_bounds.grow(0.01).has_point(Vector2(580, 150)), "Home bounds include stream away from tracks")
	_world._reset_world()
	_check(_world._streams.paths.is_empty() and _world._streams.bridges.is_empty(), "Reset removes waterways and derived decks")
	_world._undo_last_track()
	_check(_world._streams.paths.size() == 2 and _world._streams.bridges.size() == 2, "Undo reset restores waterways and bridges")
	await _fresh()
	_tool(Action.COTTAGE)
	_stroke([Vector2(600, 330)])
	_tool(Action.STREAM)
	_stroke([Vector2(600, 150), Vector2(600, 550)])
	_check(_world._streams.paths.is_empty() and _world._toolbar._play_notice.visible, "Stream cannot overwrite existing house footprint")
	_stroke([Vector2(700, 150), Vector2(700, 550)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(700, 330)])
	_check(_world._features.size() == 1, "House placement over existing water is also rejected")
	_tool(Action.TRACK)
	_stroke([Vector2(180, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(700, 320)])
	_check(_world._stations.is_empty(), "Station placement cannot put platform in water")
	# Past the gentle ramp of the stream bridge.
	_stroke([Vector2(1050, 320)])
	_tool(Action.STREAM)
	_stroke([Vector2(1050, 150), Vector2(1050, 550)])
	_check(_world._streams.paths.size() == 1 and _world._stations.size() == 1, "Drawing water cannot overwrite an existing station")
	_tool(Action.TUNNEL)
	_stroke([Vector2(700, 430)])
	_check(_world._features.size() == 1, "Tunnel placement cannot bury a waterway")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.WATER, true)
	await process_frame
	var panel: Rect2 = _world._toolbar._group_panels[Action.WATER].get_global_rect()
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel), "Water options fit narrow viewport")
	_control_tap(Action.STREAM_ERASE, true)
	_check(_world._tool == Action.STREAM_ERASE, "Narrow touch menu offers water-specific eraser")
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(450, 250), Vector2(730, 320), Vector2(1100, 430)])
	_tool(Action.STREAM)
	_stroke([Vector2(600, 140), Vector2(600, 560)])
	bridge = _world._streams.bridges[0]
	var curve = _world._tracks[0]
	var mid: Transform2D = bridge._bridge_sample(bridge.dock_offset)
	_check(bridge.to_global(mid.origin).distance_to(curve.curve.sample_baked(bridge.dock_offset)) < 0.01, "Automatic bridge follows actual curved rail transform")
	await _fresh()
	var loop = Main.Track.new()
	for i in 33: loop.add_point(Vector2(600, 340) + Vector2.from_angle(TAU * i / 32.0) * 180)
	loop.finalize()
	_world._track_layer.add_child(loop)
	_world._tracks.append(loop)
	_tool(Action.STREAM)
	_stroke([Vector2(600, 200), Vector2(1000, 200)])
	_stroke([Vector2(700, 340), Vector2(1000, 340)])
	_check(_world._streams.bridges.size() == 2, "Loop crossings include a single joined bridge across baked seam")
	await _fresh()
	_stroke([Vector2(180, 430), Vector2(1150, 430)])
	for x in [350, 500]:
		_tool(Action.BRIDGE)
		_stroke([Vector2(x, 430)])
		_world._features[-1].creates_water = true  # Explicit old-save compatibility fixture.
		_world._streams.refresh()
	_tool(Action.STREAM)
	_stroke([Vector2(580, 150), Vector2(580, 550)])
	_check(_world._features.all(func(feature): return feature.stream_managed) and _world._streams.bridges.size() == 1, "Overlapping manual bridge chain merges independently of insertion order")
	_tool(Action.STREAM_ERASE)
	_stroke([Vector2(580, 430)])
	_check(_world._streams.bridges.is_empty() and _world._features.all(func(feature): return not feature.stream_managed), "Removing crossing water restores editable standalone manual bridges")
	manual = _world._features[0]
	_check(not _world._landscape.decoration_clear(manual.to_global(Vector2(0, 100)), 12), "Narrow legacy bridge water also clears field and forest")
	_tool(Action.TRACK)
	_stroke([Vector2(180, 550), Vector2(1150, 550)])
	_check(_world._streams.bridges.size() == 2, "Legacy bridge water also adds missing bridges on neighbouring rails")
	await _fresh()
	_stroke([Vector2(180, 430), Vector2(1150, 430)])
	for x in [350, 500, 1000]:
		_tool(Action.BRIDGE)
		_stroke([Vector2(x, 430)])
		_world._features[-1].creates_water = true
		_world._streams.refresh()
	_tool(Action.STREAM)
	_stroke([Vector2(580, 150), Vector2(580, 550)])
	_check(_world._features[0].stream_managed and _world._features[1].stream_managed and not _world._features[2].stream_managed and _world._streams.bridges.size() == 1, "Separate legacy crossing keeps its deck without duplicating a mixed crossing elsewhere on same track")
	var lone: Node2D = _world._features[2]
	var river_end: Vector2 = lone.to_global(lone.bridge_water_points()[0])
	_world._streams.paths.append(PackedVector2Array([river_end + Vector2(-9, -130), river_end + Vector2(-9, -13)]))
	_world._streams.refresh()
	var before_paths: int = _world._streams.paths.size()
	_world._streams.absorb_legacy_water()
	var anchor: Vector2 = _world._streams.paths[before_paths - 1][-1]
	var absorbed: PackedVector2Array = _world._streams.paths[-1]
	_check(not lone.creates_water and _world._streams.paths.size() > before_paths and (absorbed[0] == anchor or absorbed[-1] == anchor), "Loading a legacy bridge turns its private river into a stream sharing the exact end of the stream it meets")
	var absorbed_count: int = _world._streams.paths.size()
	_world._streams.absorb_legacy_water()
	_check(_world._streams.paths.size() == absorbed_count, "Absorbing legacy bridge water twice adds nothing")
	await _fresh()
	_tool(Action.STREAM)
	_stroke([Vector2(800, 150), Vector2(800, 550)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(860, 330)])
	var house = _world._features[0]
	history = _world._history.size()
	_tap_world(_world._house_rotation.handle_position())
	_check(is_zero_approx(house.rotation) and _world._history.size() == history, "Rotating a house cannot push its footprint into water or add empty history")
	await _fresh()
	_stroke([Vector2(180, 430), Vector2(1150, 430)])
	_stroke([Vector2(600, 430), Vector2(750, 300), Vector2(1000, 200)])
	_tool(Action.STREAM)
	_stroke([Vector2(850, 130), Vector2(850, 550)])
	_check(_world._streams.bridges.size() == 2 and _world._switches.size() == 1, "Water crossings preserve branching railway graph and bridge both routes")
	_world._undo_last_track()
	_check(_world._tracks.size() == 2 and _world._streams.bridges.is_empty(), "Undoing water preserves branch geometry")
	_world._redo_last_action()
	_check(_world._streams.bridges.size() == 2, "Redo water restores branch crossings")


func _roads_and_junctions() -> void:
	await _fresh()
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.ROAD, true)
	_check(_world._tool == Action.ROAD and not _world._toolbar.picker_open(), "Native road picker selects independent road tool")
	_stroke([Vector2(200, 450), Vector2(1100, 450)])
	var roads = _world._roads
	_check(roads.paths.size() == 1 and roads.network.edges.size() == 1 and roads.network.nodes.size() == 2 and _world._tool == Action.ROAD, "First road has two dead ends and keeps drawing tool selected")
	_stroke([Vector2(600, 460), Vector2(600, 180)])
	_check(roads.paths.size() == 2 and roads.network.edges.size() == 3 and roads.network.nodes.any(func(node): return node.ports.size() == 3), "Snapped endpoint creates T junction without cutting stored source road")
	_stroke([Vector2(850, 150), Vector2(850, 550)])
	_check(roads.network.nodes.any(func(node): return node.ports.size() == 4), "Crossed roads create connected four-way junction")
	var edge: Dictionary = roads.network.edges[0]
	var forward: Dictionary = roads.network.sample_lane(0, 1, 30)
	var backward: Dictionary = roads.network.sample_lane(0, -1, edge.length - 30)
	_check(absf(forward.position.distance_to(backward.position) - 26) < 0.1 and forward.direction.dot(backward.direction) < -0.99, "Opposite travel directions have distinct right-hand lanes")
	var junction: int = forward.node
	_check(roads.network.outgoing(junction, 0).size() == 2, "Future vehicles can choose two continuations at T junction without immediate reversal")
	_stroke([Vector2(1107, 450), Vector2(1200, 450)])
	_check(roads.paths.size() == 3 and roads.paths.any(func(path): return path[0].distance_to(Vector2(200, 450)) < 1 and path[-1].distance_to(Vector2(1200, 450)) < 1) and not roads.network.nodes.any(func(node): return node.position.distance_to(Vector2(1100, 450)) < 1), "Endpoint extension merges into the same road without a seam node")
	await process_frame
	_check(roads.ends_shown and roads.free_ends.size() == 5, "Road tool highlights every committed dead end")
	_stroke([Vector2(1235, 420), Vector2(1300, 300), Vector2(1400, 200)])
	var extended: Array = roads.paths.filter(func(path): return path[0].distance_to(Vector2(200, 450)) < 1)
	var seam: Transform2D = Transform2D.IDENTITY
	if extended.size() == 1:
		var curve := Curve2D.new()
		for point in extended[0]: curve.add_point(point)
		seam = curve.sample_baked_with_rotation(curve.get_closest_offset(Vector2(1200, 450)) + 12)
	_check(roads.paths.size() == 3 and extended.size() == 1 and extended[0][-1].distance_to(Vector2(1400, 200)) < 12 and seam.x.dot(Vector2.RIGHT) > 0.95, "Stroke started near a dead end continues it smoothly in its own direction")
	var before_join: Array = roads.paths.duplicate()
	var join_history: int = _world._history.size()
	_stroke([Vector2(610, 170), Vector2(700, 90), Vector2(820, 110), Vector2(830, 140)])
	_check(roads.paths.size() == 2 and _world._history.size() == join_history + 1 and roads.free_ends.size() == 3 and not roads.network.nodes.any(func(node): return node.ports.size() == 2), "Stroke between two dead ends merges both roads into one continuous road")
	_world._undo_last_track()
	_check(roads.paths == before_join, "Undo restores both roads before dead-end merge")
	_world._redo_last_action()
	_check(roads.paths.size() == 2, "Redo repeats dead-end merge")
	var count: int = roads.paths.size()
	var history: int = _world._history.size()
	_stroke([Vector2(250, 450), Vector2(450, 450)])
	_check(roads.paths.size() == count and _world._history.size() == history, "Retracing existing road only rides it without duplicate graph or undo entry")
	_stroke([Vector2(250, 490), Vector2(450, 490)])
	_check(roads.paths.size() == count, "Closely parallel stroke stays on the existing carriageway")
	_stroke([Vector2(200, 180), Vector2(400, 180), Vector2(200, 180)])
	_check(roads.paths.size() == count, "Folded self-overlap cannot create duplicate opposing road edges")
	var before: Array = roads.paths.duplicate()
	_tool(Action.ROAD_ERASE)
	_stroke([Vector2(600, 450)])
	_check(not roads.near_road(Vector2(600, 450)) and roads.paths != before and _world._tracks.is_empty(), "Road eraser removes junction locally and leaves unrelated layer alone")
	_world._undo_last_track()
	_check(roads.paths == before and roads.network.nodes.any(func(node): return node.ports.size() == 3), "Undo restores road junction graph")
	_world._redo_last_action()
	_check(not roads.near_road(Vector2(600, 450)), "Redo removes junction again")
	_world._undo_last_track()
	_tool(Action.ROAD_ERASE)
	_touch_world(0, true, Vector2(850, 450))
	_touch_world(1, true, Vector2(1000, 200))
	_touch_world(1, false, Vector2(1000, 200))
	_touch_world(0, false, Vector2(850, 450))
	_check(roads.paths == before and not _world._road_drawing, "Second finger cancels live road erasing and restores graph")
	_tool(Action.ROAD)
	_mouse(true, _screen(Vector2(300, 300)))
	_motion_world(Vector2(1000, 300))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(1000, 300)))
	_check(roads.paths == before and roads.preview.is_empty(), "Focus loss discards uncommitted road and derived junctions")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.roads.size() == before.size() and data.features.is_empty(), "Save records road paths without derived graph and crossing nodes")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._roads.paths == before and _world._roads.network.nodes.any(func(node): return node.ports.size() == 4), "Reload reconstructs four-way and T junctions")
	_check(_world._scene_bounds().has_point(Vector2(1200, 450)), "Home bounds include distant road without any railway")
	_world._reset_world()
	_check(_world._roads.paths.is_empty() and _world._roads.network.edges.is_empty(), "Reset clears road geometry and graph")
	_world._undo_last_track()
	_check(_world._roads.paths == before, "Undo reset restores road network")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.ROADS, true)
	await process_frame
	var panel: Rect2 = _world._toolbar._group_panels[Action.ROADS].get_global_rect()
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel) and not panel.intersects(_world._toolbar._panel.get_global_rect()), "Road picker fits narrow window without covering toolbar")
	_control_tap(Action.ROAD_ERASE, true)
	_check(_world._tool == Action.ROAD_ERASE, "Narrow touch menu selects road-specific eraser")
	await _fresh()
	_tool(Action.ROAD)
	var loop: Array = []
	for i in 25: loop.append(Vector2(600, 340) + Vector2.from_angle(TAU * i / 24.0) * 160)
	_stroke(loop)
	_check(_world._roads.paths.size() == 1 and _world._roads.network.edges.size() == 1 and _world._roads.network.nodes[0].ports.size() == 2, "Closed road has two directed loop ports instead of disconnected ends")
	_stroke([Vector2(600, 340), Vector2(1000, 340)])
	_check(_world._roads.network.nodes.any(func(node): return node.ports.size() == 4), "Road across loop seam forms one four-way junction")
	await _fresh()
	_tool(Action.ROAD)
	_stroke([Vector2(300, 300), Vector2(300, 500), Vector2(600, 500), Vector2(600, 300)])
	_stroke([Vector2(305, 290), Vector2(450, 180), Vector2(592, 292)])
	var ring: Array = _world._roads.paths
	_check(ring.size() == 1 and ring[0][0].is_equal_approx(ring[0][-1]) and _world._roads.free_ends.is_empty() and _world._roads.network.nodes[0].ports.size() == 2, "Joining both dead ends of one road closes it into a loop")
	var index := Main.Roads.Network.new()
	index.rebuild([PackedVector2Array([Vector2(-500, -128), Vector2(500, -128)]), PackedVector2Array([Vector2(-128, -500), Vector2(-128, 500)]), PackedVector2Array([Vector2(-400, -400), Vector2(400, 400)])])
	var covered := true
	for x in range(-384, 385, 64):
		var a := Vector2(x, -300)
		var b := Vector2(x + 2, 300)
		var candidates: Dictionary = index.candidates(a, b)
		for id in index.segments.size():
			var segment: Dictionary = index.segments[id]
			if Geometry2D.segment_intersects_segment(a, b, segment.a, segment.b) != null: covered = covered and candidates.has(id)
	_check(covered, "Tighter road queries preserve crossings on negative coordinates, bucket edges and long segments")
	var point := Vector2(-200, -20)
	var closest := point
	var distance := 180.0
	for segment in index.segments:
		var at := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
		if point.distance_to(at) < distance:
			distance = point.distance_to(at)
			closest = at
	_check(index.snap(point, 180).is_equal_approx(closest), "Wide magnetic road query matches exact nearest segment search")
	var base := [PackedVector2Array([Vector2(-300, 100), Vector2(500, 100)]), PackedVector2Array([Vector2(100, -300), Vector2(100, 500)])]
	var graph_matches := true
	for paths in [base, base + [PackedVector2Array([Vector2(-200, -100), Vector2(400, 300)])], base + [PackedVector2Array([Vector2(-200, 200), Vector2(400, -100)])], [base[1], base[0]], base, []]:
		index.rebuild(paths)
		var fresh := Main.Roads.Network.new()
		fresh.rebuild(paths)
		graph_matches = graph_matches and index.nodes.size() == fresh.nodes.size() and index.edges.size() == fresh.edges.size()
		for cached_edge in index.edges:
			graph_matches = graph_matches and fresh.edges.any(func(other): return cached_edge.road == other.road and absf(cached_edge.start - other.start) < 0.01 and absf(cached_edge.end - other.end) < 0.01 and index.nodes[cached_edge.from].position.distance_to(fresh.nodes[other.from].position) < 0.01 and index.nodes[cached_edge.to].position.distance_to(fresh.nodes[other.to].position) < 0.01)
	_check(graph_matches, "Reused road contacts match fresh graphs after branch moves, reorder, cancellation and complete erasing")
	await _fresh()
	var replay: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/construction/road-middle-join.json"))
	for op in replay.steps:
		_tool(Action.ROAD)
		_world._camera.position = Vector2(op.view.position[0], op.view.position[1])
		_world._camera.zoom = Vector2.ONE * op.view.zoom
		_world._camera.force_update_scroll()
		_stroke(op.points.map(func(p): return Vector2(p[0], p[1])))
	var warm = _world._roads.network
	var cold := Main.Roads.Network.new()
	cold.rebuild(_world._roads.paths)
	_check(warm.edges.size() == 6 and warm.edges.size() == cold.edges.size(), "Fractional endpoint T and X joins keep all six road edges in the incremental graph")
	var t_node: int = warm._node_at(Vector2(250.5809479, 24.1273632))
	_check(warm.nodes[t_node].ports.size() == 3 and warm.outgoing(t_node, warm.nodes[t_node].ports[0].edge).size() == 2, "A car entering the fractional T has both exits available")


func _road_crossings() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.CROSSING)
	_stroke([Vector2(600, 430)])
	var manual = _world._features[0]
	_tool(Action.ROAD)
	_stroke([Vector2(600, 150), Vector2(600, 550)])
	var roads = _world._roads
	_check(roads.crossings.size() == 1 and roads.crossings[0].feature == manual and manual.road_connected, "Road through legacy crossing reuses its barriers and removes decorative road stub")
	_world._streams.set_preview(PackedVector2Array([Vector2(500, 430), Vector2(700, 430)]))
	_check(roads.crossings.is_empty(), "Cached road intersection rechecks water and becomes a bridge during stream preview")
	_world._streams.set_preview(PackedVector2Array())
	_check(roads.crossings.size() == 1 and roads.crossings[0].feature == manual, "Cancelling water preview restores barriers using the same intersection geometry")
	_tool(Action.TRACK)
	# Far enough from the later stream for the gentle road ramp.
	_stroke([Vector2(200, 180), Vector2(1100, 180)])
	_check(roads.crossings.size() == 2 and _world._features.size() == 1, "Rail built across existing road derives an additional crossing")
	_tool(Action.TRAIN)
	_stroke([Vector2(600, 180)])
	var train = _world._trains[0]
	train.set_process(false)
	var feature = roads.crossings.filter(func(crossing): return crossing.feature != manual)[0].feature
	feature._process(1)
	_check(feature.approaching and feature.barrier > 0.99, "Derived crossing closes barriers for occupied railway")
	train.park_at(80)
	feature._process(1)
	_check(not feature.approaching and feature.barrier < 0.01, "Crossing opens after train clears road")
	_tool(Action.STREAM)
	_stroke([Vector2(400, 430), Vector2(800, 430)])
	_check(roads.bridges.size() == 1 and _world._streams.bridges.size() == 1 and roads.crossings.size() == 1 and manual.crossing_suppressed, "Water drawn after road builds both bridges and replaces grade crossing with railway above road")
	_world._undo_last_track()
	_check(roads.bridges.is_empty() and roads.crossings.size() == 2 and manual.road_connected and not manual.crossing_suppressed, "Undo water restores grade crossings and keeps manual crossing identity")
	_world._redo_last_action()
	_check(roads.bridges.size() == 1 and roads.crossings.size() == 1, "Redo water restores road bridge and grade separation")
	_tool(Action.ROAD_ERASE)
	_stroke([Vector2(600, 430)])
	_check(roads.bridges.is_empty() and _world._streams.paths.size() == 1 and _world._tracks.size() == 2, "Erasing road bridge keeps river and railway")
	_world._undo_last_track()
	_check(roads.bridges.size() == 1, "Undo road eraser restores bridge")
	var data := Main.WorldStore.capture(_world)
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._roads.bridges.size() == 1 and _world._roads.crossings.size() == 1 and _world._features.size() == 1, "Reload reconstructs bridges and crossings without persisting proxies")
	await _fresh()
	_tool(Action.STREAM)
	_stroke([Vector2(200, 250), Vector2(1100, 250)])
	_tool(Action.ROAD)
	_stroke([Vector2(600, 150), Vector2(600, 550)])
	_check(_world._roads.bridges.size() == 1 and _world._roads.network.edges.size() == 1, "Road built across existing stream gets bridge without splitting travel graph")
	_tool(Action.STREAM_ERASE)
	_stroke([Vector2(600, 250)])
	_check(_world._roads.bridges.is_empty() and _world._roads.paths.size() == 1, "Removing water converts road bridge to ordinary road")
	_world._undo_last_track()
	# The level crossings stay past the gentle road ramps of the stream bridges.
	_tool(Action.TRACK)
	_stroke([Vector2(200, 510), Vector2(1100, 510)])
	_tool(Action.ROAD)
	_stroke([Vector2(850, 150), Vector2(850, 550)])
	_check(_world._roads.crossings.size() == 2 and _world._roads.bridges.size() == 2, "Multiple roads cross both water and railway independently")
	_tool(Action.ERASE)
	_stroke([Vector2(600, 510)])
	_check(_world._roads.crossings.size() == 1 and _world._roads.paths.size() == 2, "Railway eraser removes affected crossing but retains road graph")
	_world._undo_last_track()
	_check(_world._roads.crossings.size() == 2, "Undo rail erase restores both road crossings")
	_tool(Action.ROAD)
	var count: int = _world._roads.paths.size()
	_stroke([Vector2(300, 510), Vector2(500, 510)])
	_check(_world._roads.paths.size() == count, "Road cannot be drawn lengthwise on railway")
	await _fresh()
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.TRACK)
	_stroke([Vector2(300, 350), Vector2(900, 350)])
	_check(_world._tracks.is_empty(), "Railway cannot be drawn lengthwise on road either")
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.ROAD)
	_stroke([Vector2(600, 150), Vector2(600, 550)])
	# Cross both road centrelines at an exact shared railway location.
	_stroke([Vector2(350, 180), Vector2(600, 430)])
	var shared: Array = _world._roads.crossings.filter(func(crossing): return crossing.position.distance_to(Vector2(600, 430)) < 1)
	_check(shared.size() == 1 and shared[0].roads.size() == 2 and shared[0].feature.road_directions.size() == 2, "Road junction at railway shares barriers and records every road approach for future traffic")
	_tool(Action.CROSSING)
	_stroke([Vector2(600, 430)])
	_check(_world._features.size() == 1 and _world._roads.crossings[0].feature == _world._features[0], "Manual crossing placed after road replaces derived barriers without duplication")
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.BRIDGE)
	_stroke([Vector2(600, 430)])
	_world._features[-1].creates_water = true
	_world._streams.refresh()
	_tool(Action.ROAD)
	_stroke([Vector2(200, 300), Vector2(1100, 300)])
	_check(_world._roads.bridges.size() == 1 and _world._roads.crossings.is_empty(), "Road bridge also spans narrow legacy water below manually placed railway bridge")
	# A valid very long road keeps the 8-unit water sampling: a perpendicular
	# stream in the middle still creates its bridge instead of falling between
	# coarse samples.
	await _fresh()
	_world._roads.replace([PackedVector2Array([Vector2(-20000, 400), Vector2(20000, 400)])])
	_world._streams.replace([PackedVector2Array([Vector2(0, 300), Vector2(0, 500)])])
	_check(_world._roads.bridges.size() == 1, "A perpendicular stream still bridges a 40000-unit road")


func _manual_road_bridges() -> void:
	await _fresh()
	_stroke([Vector2(180, 430), Vector2(1150, 430)])
	_tool(Action.ROAD)
	_stroke([Vector2(600, 150), Vector2(600, 580)])
	_check(_world._roads.crossings.size() == 1, "Ordinary road across rail starts with a level crossing")
	_tool(Action.BRIDGE)
	_stroke([Vector2(600, 430)])
	var bridge = _world._features[0]
	_check(bridge.kind == "bridge" and not bridge.creates_water and not _world._streams.near_water(bridge.position)
		and _world._roads.bridges.is_empty() and _world._roads.crossings.is_empty() and _world._traffic._blocks.is_empty(), "Bridge over an existing road creates grade separation without inventing water or road bridge")
	_tool(Action.TRAIN)
	_stroke([Vector2(640, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	_world._place_car(Vector2(587, 280))
	_world._traffic.set_process(false)
	var car = _world._cars[0]
	car.stopped = false
	for i in 240: _world._traffic.step(1.0 / 60)
	_check(car.position.y > 490 and _world._traffic.train_crossing_limit(train) < 0, "Car passes below a train on a dry bridge without barriers or a mutual wait")
	var fixed: Vector2 = bridge.mouth(-1).position
	var before: float = bridge.half_length
	_tool(Action.BRIDGE)
	_stroke([bridge.mouth(1).position, bridge.mouth(1).position + Vector2(140, 0)])
	_check(bridge.half_length > before + 60 and bridge.mouth(-1).position.distance_to(fixed) < 1, "Dragging bridge end extends deck along rail while opposite end stays fixed")
	var extended: float = bridge.half_length
	_world._undo_last_track()
	_check(is_equal_approx(bridge.half_length, before) and not bridge.creates_water, "Undo bridge resize restores length and dry bridge identity")
	_world._redo_last_action()
	_check(is_equal_approx(bridge.half_length, extended) and _world._roads.crossings.is_empty(), "Redo bridge resize restores deck and grade separation")
	_tool(Action.CROSSING)
	_stroke([bridge.position])
	_check(_world._features.size() == 1 and _world._features[0].kind == "crossing" and _world._features[0].road_connected
		and _world._features[0].position.distance_to(Vector2(600, 430)) < 1 and _world._roads.crossings.size() == 1, "Choosing crossing and tapping bridge replaces it at the actual road intersection and restores barriers")
	_world._undo_last_track()
	_check(bridge in _world._features and _world._roads.crossings.is_empty(), "Undo conversion restores original bridge and removes crossing block")
	_world._redo_last_action()
	var crossing = _world._features[0]
	_tool(Action.BRIDGE)
	_stroke([crossing.position])
	bridge = _world._features[0]
	_check(bridge.kind == "bridge" and _world._features.size() == 1 and _world._roads.crossings.is_empty(), "Choosing bridge and tapping manual crossing replaces rather than duplicates it")
	_tool(Action.STREAM)
	_stroke([Vector2(600, 160), Vector2(600, 580)])
	_check(bridge.stream_managed and _world._streams.bridges.size() == 1 and _world._roads.crossings.is_empty(), "Real stream merges with a manual bridge and keeps road below the railway")
	_tool(Action.CROSSING)
	_stroke([bridge.position])
	_check(bridge in _world._features and _world._features[0].kind == "bridge", "Conversion to a level crossing is rejected above water")
	await _fresh()
	_stroke([Vector2(180, 430), Vector2(1150, 430)])
	_tool(Action.BRIDGE)
	_stroke([Vector2(400, 430), Vector2(800, 430)])
	bridge = _world._features[0]
	_check(is_equal_approx(bridge.half_length, 200) and bridge.mouth(-1).position.distance_to(Vector2(400, 430)) < 1
		and bridge.mouth(1).position.distance_to(Vector2(800, 430)) < 1, "A new bridge can be drawn from one fixed endpoint to the other")
	_tool(Action.ROAD)
	_stroke([Vector2(600, 150), Vector2(600, 580)])
	_check(_world._roads.paths.size() == 1 and _world._roads.crossings.is_empty(), "Road drawn later under bridge also stays at ground level")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.features[0].creates_water == false and data.streams.is_empty(), "Saved dry bridge records span and water policy explicitly")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	bridge = _world._features[0]
	_check(not bridge.creates_water and is_equal_approx(bridge.half_length, 200) and _world._roads.crossings.is_empty()
		and not _world._streams.near_water(bridge.position), "Reload rebuilds the dry overpass without introducing water or barriers")
	_tool(Action.HAND)
	_stroke([bridge.mouth(1).position, Vector2(1130, 430)])
	_check(bridge.mouth(1).position.x <= 1150.1 and bridge.mouth(-1).position.distance_to(Vector2(400, 430)) < 1, "Bridge endpoint resize preserves the fixed end near a track boundary")
	var saved_span: float = bridge.half_length
	_tool(Action.BRIDGE)
	_stroke([bridge.mouth(1).position, bridge.mouth(1).position + Vector2(0, -150)])
	_check(is_equal_approx(bridge.half_length, saved_span), "Dropping a bridge endpoint far off its railway cancels the resize")
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(450, 250), Vector2(730, 320), Vector2(1100, 430)])
	var track = _world._tracks[0]
	_tool(Action.BRIDGE)
	_stroke([track.curve.sample_baked(160), track.curve.sample_baked(540)])
	bridge = _world._features[0]
	_check(absf(bridge.half_length - 190) < 2 and bridge.spine().size() > 20 and absf(bridge.spine()[0].y) > 10, "Drawn bridge follows a curved track throughout its span")
	_tool(Action.TUNNEL)
	_stroke([bridge.position])
	_check(_world._features.size() == 1, "Tunnel cannot bury an existing bridge")
	await _fresh()
	var loop := Main.Track.new()
	for i in 33: loop.add_point(Vector2(650, 330) + Vector2.from_angle(TAU * i / 32.0) * 180)
	loop.finalize()
	_world._track_layer.add_child(loop)
	_world._tracks.append(loop)
	var start := loop.curve.sample_baked(loop.length() - 90)
	var end := loop.curve.sample_baked(90)
	_tool(Action.BRIDGE)
	_stroke([start, end])
	bridge = _world._features[0]
	_check(absf(bridge.half_length - 90) < 2 and bridge.mouth(-1).position.distance_to(start) < 2 and bridge.mouth(1).position.distance_to(end) < 2,
		"Bridge drawn across a loop seam takes the short continuous arc")


func _crossing_road_connections() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.CROSSING)
	_stroke([Vector2(600, 430)])
	var manual = _world._features[0]
	_check(manual._floor != null and manual._floor.z_index < 0 and not manual.road_connected, "Standalone crossing road and markings sit below rails")
	_check(_world._scene_bounds().has_point(Vector2(600, 570)), "Home includes full legacy crossing approaches")
	_tool(Action.ROAD)
	_mouse(true, _screen(Vector2(602, 285)))
	_motion_world(Vector2(650, 200))
	var first_preview: bool = _world._roads.near_road(Vector2(600, 550))
	_motion_world(Vector2(750, 180))
	_check(first_preview and _world._roads.near_road(Vector2(600, 550)), "Repeated road preview preserves connected crossing and both approaches")
	_mouse(false, _screen(Vector2(850, 140)))
	_check(_world._roads.paths.size() == 1 and manual.road_connected and _world._roads.crossings.size() == 1, "Starting at crossing approach creates one driveable road through crossing")
	_check(_world._roads.network.near(Vector2(600, 550), 1) and _world._roads.network.near(Vector2(600, 430), 1), "Connection contains opposite approach and railway passage in real road graph")
	_tool(Action.CAR)
	_stroke([Vector2(613, 530)])
	var car = _world._cars[0]
	_advance_cars(3)
	_check(car.position.y < 380 and car.road == 0, "Car drives through road connected to legacy crossing")
	_world._undo_last_track()
	_world._undo_last_track()
	_check(_world._roads.paths.is_empty() and not manual.road_connected, "One road undo restores standalone crossing without deleting it")
	_world._redo_last_action()
	_check(manual.road_connected and _world._roads.paths.size() == 1, "Redo restores crossing connection")
	var data := Main.WorldStore.capture(_world)
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._features[0].road_connected and _world._roads.crossings.size() == 1, "Reload retains connected crossing without duplicate road patches")
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.CROSSING)
	_stroke([Vector2(600, 430)])
	_tool(Action.ROAD)
	_stroke([Vector2(950, 150), Vector2(650, 200), Vector2(602, 290)])
	_check(_world._features[0].road_connected and _world._roads.network.near(Vector2(600, 550), 1), "Ending road at crossing also fills opposite approach")
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.CROSSING)
	_stroke([Vector2(600, 430)])
	_tool(Action.ROAD)
	_stroke([Vector2(600, 290), Vector2(400, 200), Vector2(300, 450), Vector2(500, 600), Vector2(600, 570)])
	_check(_world._roads.paths.size() == 1 and _world._roads.paths[0][0].is_equal_approx(_world._roads.paths[0][-1]) and _world._features[0].road_connected, "Loop joins both crossing approaches without retracing connector twice")
	await _fresh()
	_stroke([Vector2(200, 200), Vector2(600, 200)])
	_tool(Action.CROSSING)
	_stroke([Vector2(600, 200)])
	manual = _world._features[0]
	_tool(Action.ROAD)
	_stroke([Vector2(400, 222), Vector2(800, 222)])
	# Road is nearly parallel to rail here: use a genuinely transverse road.
	_check(not manual.road_connected, "Nearby parallel road is not mistaken for connected level crossing")
	_stroke([Vector2(620, 120), Vector2(620, 500)])
	_check(manual.road_connected and _world._roads.crossings.size() == 1 and manual.road_origin.length() > 1, "Road touching rail-end footprint reuses offset manual crossing and removes overpaint")


func _road_corridor_regressions() -> void:
	await _fresh()
	_tool(Action.ROAD)
	_stroke([Vector2(180, 330), Vector2(420, 300), Vector2(730, 340), Vector2(1100, 360)])
	var paths: Array = _world._roads.paths.duplicate()
	var history: int = _world._history.size()
	_stroke([Vector2(220, 350), Vector2(440, 325), Vector2(730, 365), Vector2(1080, 385)])
	_check(_world._roads.paths == paths and _world._history.size() == history, "Slightly different curved retrace rides the original road without altering original road or history")
	_stroke([Vector2(200, 380), Vector2(1100, 420)])
	_check(_world._roads.paths == paths, "Long shallow overlapping corridor cannot create a second roadway")
	var source := PackedVector2Array([Vector2(200, 300), Vector2(400, 310), Vector2(600, 300), Vector2(800, 310), Vector2(1100, 300)])
	var retrace := PackedVector2Array([Vector2(200, 310), Vector2(400, 300), Vector2(600, 310), Vector2(800, 300), Vector2(1100, 310)])
	_world._roads.replace([source, retrace])
	_check(_world._roads.paths.size() == 1 and _world._roads.free_ends.size() == 2 and _world._roads.network.junctions.is_empty(), "Old near-parallel retraces become one road without false wide junctions")
	var data := Main.WorldStore.capture(_world)
	_check(data.roads.size() == 1 and Main.WorldStore.validate(data), "Saved geometry contains the unified road rather than two hidden overlapping roadways")


func _road_single_layer() -> void:
	await _fresh()
	_tool(Action.ROAD)
	var roads = _world._roads
	_stroke([Vector2(100, 500), Vector2(1200, 500)])
	var junction_ports := func(at: Vector2, ports: int) -> bool:
		return _world._roads.network.nodes.any(func(node): return node.ports.size() == ports and node.position.distance_to(at) < 12)
	_stroke([Vector2(300, 500), Vector2(500, 503), Vector2(600, 480), Vector2(700, 330), Vector2(760, 220)])
	var branch: PackedVector2Array = roads.paths[-1] if roads.paths.size() == 2 else PackedVector2Array()
	var stays_off := true
	for point in branch.slice(12): if absf(point.y - 500) < 60: stays_off = false
	_check(roads.paths.size() == 2 and absf(branch[0].y - 500) < 1 and branch[0].x > 450 and branch[0].x < 650 and stays_off, "Stroke along a road and away becomes a branch where it leaves, without a second carriageway")
	await _fresh()
	_tool(Action.ROAD)
	roads = _world._roads
	_stroke([Vector2(100, 500), Vector2(1200, 500)])
	_stroke([Vector2(300, 500), Vector2(400, 500), Vector2(400, 300), Vector2(800, 300), Vector2(800, 500), Vector2(900, 500)])
	_check(roads.paths.size() == 2 and junction_ports.call(Vector2(400, 500), 3) and junction_ports.call(Vector2(800, 500), 3) and not roads.network.nodes.any(func(node): return node.ports.size() == 2), "One stroke leaving and rejoining a road creates both junctions")
	_stroke([Vector2(450, 720), Vector2(435, 600), Vector2(430, 515)])
	_check(roads.paths.size() == 3 and junction_ports.call(Vector2(400, 500), 4), "Connection beside an existing junction joins it instead of a second close node")
	_mouse(true, _screen(Vector2(1000, 250)))
	_motion_world(Vector2(1000, 400))
	_motion_world(Vector2(990, 470))
	var marks: Array = roads.join_marks.duplicate()
	var tip: Vector2 = roads.preview[0][-1] if roads.preview.size() == 1 else Vector2.ZERO
	_mouse(false, _screen(Vector2(990, 470)))
	_check(marks.size() == 1 and absf(tip.y - 500) < 1 and roads.paths.size() == 4 and junction_ports.call(tip, 3), "Preview already snaps into the road side and marks the new junction")
	var history: int = _world._history.size()
	_world._undo_last_track()
	_check(roads.paths.size() == 3 and _world._history.size() == history - 1, "Undo removes the snapped branch in one step")


func _crossing_cache_regressions() -> void:
	await _fresh()
	_stroke([Vector2(200, 300), Vector2(1100, 300)])
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	var roads = _world._roads
	var base := [PackedVector2Array([Vector2(450, 150), Vector2(450, 550)]), PackedVector2Array([Vector2(800, 150), Vector2(800, 550)])]
	roads.replace(base)
	for mode in ["initial", "preview", "moved_preview", "invalid_preview", "cancel", "reorder", "rail_edit", "rail_transform", "empty"]:
		match mode:
			"preview": roads.set_preview([PackedVector2Array([Vector2(600, 150), Vector2(600, 550)])])
			"moved_preview": roads.set_preview([PackedVector2Array([Vector2(650, 150), Vector2(650, 550)])])
			"invalid_preview": roads.set_preview([PackedVector2Array([Vector2(650, 150), Vector2(650, 550)])], false)
			"cancel": roads.set_preview([])
			"reorder": roads.replace([base[1], base[0]])
			"rail_edit":
				var curve := Curve2D.new()
				curve.add_point(Vector2(200, 250))
				curve.add_point(Vector2(1100, 350))
				_world._tracks[0].use_curve(curve, false)
				roads.refresh()
			"rail_transform":
				_world._tracks[0].position.y += 25
				roads.refresh()
			"empty": roads.replace([])
		var cold := Main.Roads.new()
		cold.world = _world
		cold.network.rebuild(roads.paths + (roads.preview if roads.preview_valid else []))
		var encode := func(contact): return JSON.stringify([_world._tracks.find(contact.track), contact.rail_at, contact.road, contact.road_at, contact.position, contact.tangent])
		var actual: Array = roads._crossing_contacts().map(encode)
		var expected: Array = cold._crossing_contacts().map(encode)
		actual.sort()
		expected.sort()
		_check(actual == expected, "Per-road crossing cache matches a cold rebuild with exact multiplicities: " + mode)
		cold.free()


func _road_contact_regressions() -> void:
	await _fresh()
	preload("res://tests/road_geometry_checks.gd").run(_check)
	await _spur_return_refused()
	await _canonical_turn_editing()
	# Geometry is repaired before routing; the routing graph never bridges gaps.
	for reverse_end in [false, true]:
		var graph := preload("res://scripts/road_network.gd").new()
		var branch := PackedVector2Array([Vector2(650, 150), Vector2(650, 349.4)])
		if reverse_end: branch.reverse()
		var paths := [PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), branch]
		graph.rebuild(paths)
		_check(graph.edges.size() == 2 and graph.junctions.is_empty(), "Raw routing graph refuses a fractional gap in either direction")
		paths = Main.Roads.Geometry.normalize(paths)
		graph.rebuild(paths)
		_check(graph.edges.size() == 3 and graph.nodes.any(func(node): return node.ports.size() == 3), "Canonical road endpoints form an exact transverse T in either direction")
		graph.rebuild(paths)
		paths.append(PackedVector2Array([Vector2(50, 50), Vector2(100, 50)]))
		graph.rebuild(paths)
		var cold := preload("res://scripts/road_network.gd").new()
		cold.rebuild(paths)
		_check(graph.edges == cold.edges and graph.nodes == cold.nodes, "Incremental rebuild retains near-endpoint contacts identically to a cold graph")
	var separate := preload("res://scripts/road_network.gd").new()
	separate.rebuild([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350.6), Vector2(950, 350.6)])])
	_check(separate.edges.size() == 2 and separate.junctions.is_empty(), "Endpoint tolerance never joins parallel road lanes")
	separate.rebuild([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 150), Vector2(650, 348)])])
	_check(separate.edges.size() == 2 and separate.junctions.is_empty(), "A real gap beyond node tolerance remains a dead end")
	await _fresh()
	_tool(Action.ROAD)
	var roads = _world._roads
	var base: PackedVector2Array = roads.shape(PackedVector2Array([Vector2(560, 80), Vector2(640, 230), Vector2(660, 400), Vector2(600, 650)]))
	roads.replace([base])
	var at: Vector2 = roads.network.curves[0].get_closest_point(Vector2(650, 350))
	var left := at - Vector2(60, 0)
	var right := at + Vector2(60, 0)
	roads.replace([base, PackedVector2Array([at - Vector2(440, 0), left]), PackedVector2Array([right, at + Vector2(440, 0)])])
	var before: Array = roads.paths.duplicate()
	var raw := PackedVector2Array([left, at, right])
	var start: Dictionary = roads.free_end(left, 1)
	var end: Dictionary = roads.free_end(right, 1)
	var pieces: Array = roads.plan(raw, start, end, false)
	_check(not pieces.is_empty() and roads.can_plan(pieces), "Short stroke between opposing stubs crosses curved road even when every point is inside road corridors")
	roads.set_preview(pieces.map(func(piece): return piece.points), true)
	_check(roads.plan(raw, start, end, false) == pieces, "Existing preview cannot change the next connection plan")
	roads.preview = []
	roads.refresh()
	_tool(Action.CAR)
	_stroke([left - Vector2(150, -13)])
	_check(_world._cars.size() == 1, "Car can wait on the road that will be extended through junction")
	var car = _world._cars[0]
	car.set_process(false)
	var position: Vector2 = car.position
	_tool(Action.ROAD)
	_stroke([left, at, right])
	_check(roads.paths.size() == 2 and roads.network.nodes.any(func(node): return node.ports.size() == 4 and node.position.distance_to(at) < 2), "Opposing stubs join through a real four-way junction instead of leaving round caps")
	_check(car.road >= 0 and car.position.distance_to(position) < 1, "Joining roads preserves existing car position and road membership")
	var entering: int = car.edge
	var traversed := false
	for i in 600:
		_world._traffic.step(1.0 / 60)
		if car.edge != entering: traversed = true
	_check(traversed and not car.stopped, "Car actually drives through the newly connected junction")
	var after: Array = roads.paths.duplicate()
	_world._undo_last_track()
	_check(roads.paths == before, "One undo restores original road and both stubs")
	_world._redo_last_action()
	_check(roads.paths == after and roads.network.nodes.any(func(node): return node.ports.size() == 4), "Redo restores traversable crossing graph")
	# A nearby foreign dead end must not steal a touch aimed at the road itself.
	roads.replace([PackedVector2Array([Vector2(650, 100), Vector2(650, 650)]), PackedVector2Array([Vector2(700, 350), Vector2(1100, 350)])])
	_check(roads.free_end(Vector2(650, 350), 56).is_empty(), "Touch on main road prefers it to nearby dead end on another road")
	roads.replace([PackedVector2Array([Vector2(650, 100), Vector2(650, 650)]), PackedVector2Array([Vector2(150, 350), Vector2(590, 350)])])
	_stroke([Vector2(590, 350), Vector2(650, 350)])
	_check(roads.network.nodes.any(func(node): return node.ports.size() == 3 and node.position.distance_to(Vector2(650, 350)) < 1), "Sixty-unit gap to main road makes a connected T junction instead of disappearing inside corridor")
	roads.replace([PackedVector2Array([Vector2(650, 100), Vector2(650, 650)]), PackedVector2Array([Vector2(150, 350), Vector2(620, 350)])])
	_stroke([Vector2(620, 350), Vector2(650, 350)])
	_check(roads.network.nodes.any(func(node): return node.ports.size() == 3 and node.position.distance_to(Vector2(650, 350)) < 1), "Gap shorter than minimum standalone road length still connects to main road")
	roads.replace([PackedVector2Array([Vector2(150, 350), Vector2(620, 350)]), PackedVector2Array([Vector2(640, 350), Vector2(1100, 350)])])
	_stroke([Vector2(620, 350), Vector2(640, 350)])
	_check(roads.paths.size() == 1 and roads.free_ends.size() == 2, "Almost touching collinear tips merge even when no stroke sample leaves their corridors")
	await _fresh()
	_tool(Action.ROAD)
	roads = _world._roads
	roads.replace([PackedVector2Array([Vector2(300, 350), Vector2(400, 350)])])
	var history: int = _world._history.size()
	_stroke([Vector2(300, 350), Vector2(400, 350)])
	_check(roads.paths.size() == 1 and _world._history.size() == history, "Riding a short road between its own ends never closes a duplicate loop")
	await _fresh()
	_tool(Action.ROAD)
	roads = _world._roads
	_stroke([Vector2(150, 500), Vector2(1150, 500)])
	_stroke([Vector2(400, 500), Vector2(400, 150), Vector2(800, 150), Vector2(800, 500), Vector2(400, 500)])
	_check(roads.paths.size() == 2 and roads.network.nodes.filter(func(node): return node.ports.size() == 3).size() == 2, "Closed gesture rides existing closing side and builds only the three new sides")
	var count: int = roads.paths.size()
	_stroke([Vector2(1000, 500), Vector2(950, 300), Vector2(1100, 200), Vector2(1000, 500)])
	_check(roads.paths.size() == count + 1 and roads.paths[-1][0].is_equal_approx(roads.paths[-1][-1]) and Main.Streams.length(roads.paths[-1]) > 300 and roads.network.nodes.any(func(node): return node.ports.size() == 4 and node.position.distance_to(Vector2(1000, 500)) < 1), "Long loop stays exactly attached to its junction instead of collapsing or floating beside the road")
	before = roads.paths.duplicate()
	_stroke([Vector2(420, 580), Vector2(430, 300)])
	_check(roads.network.nodes.any(func(node): return node.ports.size() == 4 and node.position.distance_to(Vector2(400, 500)) < 12) and not roads.network.nodes.any(func(node): return node.ports.size() >= 3 and node.position.distance_to(Vector2(430, 500)) < 12), "Through stroke near existing junction uses that same junction")
	_world._undo_last_track()
	_check(roads.paths == before, "Undo restores geometry before pinned crossing")
	var hairpin := PackedVector2Array([Vector2(200, 300), Vector2(300, 300), Vector2(300, 320), Vector2(270, 340), Vector2(250, 310), Vector2(350, 350)])
	roads.replace([])
	# Smoothing irons a tiny scribble into a thin curve; it must never stay a self-crossing knot.
	var scribble: Array = roads.plan(hairpin, {}, {}, false)
	var knotted := false
	for piece in scribble:
		var line: PackedVector2Array = piece.points
		for i in line.size() - 1:
			for j in range(i + 2, line.size() - 1):
				if Geometry2D.segment_intersects_segment(line[i], line[i + 1], line[j], line[j + 1]) != null: knotted = true
	_check(not knotted, "Tiny self-crossing scribble cannot become a solid asphalt knot")
	# Wobbly strokes become straight; bendy ones are calmer than the finger but stay near it.
	var wobble := PackedVector2Array([Vector2(200, 300), Vector2(260, 312), Vector2(330, 292), Vector2(400, 310), Vector2(470, 293), Vector2(540, 305), Vector2(600, 300)])
	var calm: Array = roads.plan(wobble, {}, {}, false)
	var straight := calm.size() == 1
	if straight:
		for point in calm[0].points: straight = straight and absf(point.y - 300) < 0.5
	_check(straight, "A nearly straight road stroke becomes a straight road")
	var bend := PackedVector2Array([Vector2(200, 300), Vector2(300, 300), Vector2(330, 330), Vector2(360, 420), Vector2(450, 450), Vector2(550, 450)])
	var bent: Array = roads.plan(bend, {}, {}, false)
	var stray := 0.0
	var turn := 0.0
	if bent.size() == 1:
		var line: PackedVector2Array = bent[0].points
		for point in line:
			var nearest := INF
			for k in bend.size() - 1: nearest = minf(nearest, Geometry2D.get_closest_point_to_segment(point, bend[k], bend[k + 1]).distance_to(point))
			stray = maxf(stray, nearest)
		for i in range(1, line.size() - 1): turn = maxf(turn, absf((line[i] - line[i - 1]).angle_to(line[i + 1] - line[i])))
	_check(bent.size() == 1 and stray < 40.0 and turn < 0.5, "A bendy road stroke is rounded into a gentle curve that stays near the finger")
	var parallel := [{"points": PackedVector2Array([Vector2(200, 300), Vector2(900, 300)])}, {"points": PackedVector2Array([Vector2(200, 340), Vector2(900, 340)])}]
	_check(not roads.can_plan(parallel), "Different pieces from the same gesture cannot bypass overlap validation")
	var cross := [{"points": PackedVector2Array([Vector2(200, 300), Vector2(900, 300)])}, {"points": PackedVector2Array([Vector2(600, 100), Vector2(600, 600)])}]
	_check(roads.can_plan(cross), "Independent new pieces may cross transversely as a proper junction")
	# A house and a road need the same clearance whichever comes first, even exactly at the limit.
	await _fresh()
	_tool(Action.ROAD)
	_stroke([Vector2(200, 300), Vector2(1100, 300)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(650, 244)])
	var house_after_road: bool = _world._features.size() == 1
	await _fresh()
	_tool(Action.COTTAGE)
	_stroke([Vector2(650, 244)])
	_tool(Action.ROAD)
	_stroke([Vector2(200, 300), Vector2(1100, 300)])
	_check(not house_after_road and _world._roads.paths.is_empty(), "House and road keep the same clearance in either order, also exactly at the limit")
	var lit: Array = _world._roads.blockers
	_check(lit.size() == 1 and Geometry2D.is_point_in_polygon(_world._features[0].global_position + Vector2(0, 10), lit[0]) and _world._toolbar._play_notice.visible, "A rejected road lights up the house that stands in its way")
	_stroke([Vector2(200, 500), Vector2(1100, 500)])
	_check(_world._roads.paths.size() == 1 and not _world._roads.has_blockers(), "A valid road clears the obstacle highlight")
	# A bus turnaround and a car park keep clear of other roads exactly as roads keep clear of them.
	for kind in [Action.BUS_TERMINAL, Action.PARKING]:
		var spot := Vector2(720, 300) if kind == Action.BUS_TERMINAL else Vector2(450, 340)
		var x0 := 560 if kind == Action.BUS_TERMINAL else 400
		await _fresh()
		_tool(Action.ROAD)
		_stroke([Vector2(200, 300), Vector2(700, 300)])
		_tool(kind)
		_stroke([spot])
		var placed: bool = _world._features.size() == 1
		_tool(Action.ROAD)
		_stroke([Vector2(x0, 400), Vector2(x0 + 260, 400)])
		var road_after_object: bool = _world._roads.paths.size() > 1
		await _fresh()
		_tool(Action.ROAD)
		_stroke([Vector2(200, 300), Vector2(700, 300)])
		_stroke([Vector2(x0, 400), Vector2(x0 + 260, 400)])
		_tool(kind)
		_stroke([spot])
		_check(placed and not road_after_object and _world._features.is_empty(), "Terminal and car park refuse a place where another road already runs, as a road refuses theirs (kind %d)" % kind)
	# Beside a bus stop: a side road may leave the road past the stop's manoeuvre but not inside it, and the culprit lights up.
	await _fresh()
	_tool(Action.ROAD)
	_stroke([Vector2(100, 300), Vector2(800, 300)])
	_tool(Action.BUS_STOP)
	_stroke([Vector2(450, 340)])
	_tool(Action.ROAD)
	_stroke([Vector2(450, 300), Vector2(450, 100)])
	var crowded: bool = _world._roads.paths.size() == 1 and _world._roads.has_blockers()
	_stroke([Vector2(570, 300), Vector2(570, 100)])
	_check(crowded and _world._roads.paths.size() >= 2 and not _world._roads.has_blockers(), "A side road may leave just beyond a bus stop's manoeuvre, not within it, and the junction lights up when refused")


## RoadsStress seed 202612051: a return stroke from the free end of an 18 px spur onto the main road
## must not fold the spur back onto itself (36 px, ends 0.11 px apart on the main road).


## RoadsStress seed 202612051: a return stroke from the free end of an 18 px spur onto the main road
## must not fold the spur back onto itself (36 px, ends 0.11 px apart on the main road).
func _spur_return_refused() -> void:
	await _fresh()
	var roads = _world._roads
	roads.paths = [PackedVector2Array([Vector2(200, 598.3), Vector2(900, 598.3)]), PackedVector2Array([Vector2(600.11, 598.3), Vector2(600.05, 616.33)])]
	roads._canonical_paths = roads.paths.duplicate()
	roads.refresh()
	var start_end: Dictionary = roads.free_end(Vector2(600.05, 616.33), 4.0)
	_check(not start_end.is_empty(), "Spur's free end is a dead end that a return stroke can continue")
	var refused := true
	for bulge in [0.0, 6.0, 12.0]:
		var raw := PackedVector2Array([Vector2(600.05, 616.33), Vector2(600.05 + bulge, 607.3), Vector2(600.0, 598.3)])
		for piece in roads.plan(raw, start_end, {}, false):
			refused = refused and not roads.can_plan([piece])
	_check(refused and roads.paths.size() == 2, "A return stroke onto the main road never folds the spur into a 36 px stub")


func _canonical_turn_editing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 150)])])
	_world._place_car(Vector2(550, 363))
	var car = _world._cars[0]
	car.offset = 410
	_world._traffic.adopt_network()
	var edge: Dictionary = _world._roads.network.edges[car.edge]
	var ports: Array = _world._roads.network.nodes[edge.to].ports.filter(func(port): return port.edge != car.edge or port.direction != -car.direction)
	for i in ports.size():
		if _world._roads.network.edges[ports[i].edge].road != 1: continue
		car.turn = _world._traffic._plan(car, edge.to, 40, i)
		car.turn.erase("angle")
		car.turn_curve = Main.RoadCar.curve_from(car.turn.points)
		car.turn.distance = car.turn_curve.get_baked_length() * 0.5
		car.pose()
	var position: Vector2 = car.position
	var roads: Array = _world._roads.paths.duplicate()
	_world._roads.replace(roads + [roads[0]])
	_world._traffic.reconcile()
	_check(not car.turn.is_empty() and car.position.distance_to(position) < 0.01, "Merging an unrelated retrace preserves a car's active turn and physical position")
	_world._roads.replace([roads[0], PackedVector2Array([Vector2(650, 250), Vector2(650, 150)]), roads[0]])
	_world._traffic.reconcile()
	_check(car.turn.is_empty() and car.position.distance_to(position) < 0.01 and Main.WorldStore.validate(Main.WorldStore.capture(_world)),
		"Erasing a turning car's exit during canonicalisation parks it in place instead of moving it to another road")


func _building_under_vehicles() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(700, 430)])
	_tool(Action.TRAIN)
	_stroke([Vector2(650, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	train.park_at(train._length)
	var origin: Vector2 = train.cars[0].global_position
	_tool(Action.TRACK)
	_mouse(true, _screen(origin))
	_motion_world(Vector2(900, 430))
	_check(_world._drawing != null and _world._dragged_train == null, "Rail tool builds from occupied buffer stop instead of carrying locomotive")
	_mouse(false, _screen(Vector2(900, 430)))
	_check(_world._tracks.size() == 1 and _world._tracks[0].length() > 690 and train.cars[0].global_position.distance_to(origin) < 0.1, "Extending rails beneath a train preserves its position")
	_world._undo_last_track()
	_check(_world._tracks[0].length() < 501 and train.cars[0].global_position.distance_to(origin) < 0.1, "Undo extension restores rails and parked formation")
	_world._redo_last_action()
	var wagon = train.cars[1]
	var passenger := Main.Cargo.new()
	passenger.character_kind = "person"
	wagon.add_child(passenger)
	wagon.load_item = passenger
	_world._cargo.append(passenger)
	var start: Vector2 = wagon.global_position
	_mouse(true, _screen(start))
	_motion_world(start + Vector2(60, -80))
	_motion_world(start + Vector2(140, -190))
	_check(_world._drawing != null and _world._dragged_cargo == null and passenger.get_parent() == wagon, "Passenger on a wagon cannot steal a rail-building stroke")
	_mouse(false, _screen(start + Vector2(140, -190)))
	_check(_world._tracks.size() == 2 and _world._switches.size() == 1 and wagon.load_item == passenger, "Branch can be built beneath loaded wagon without unloading it")
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	_mouse(true, _screen(train.cars[0].global_position))
	_world._selection_hint.refresh()
	_check(_world._selection_hint.entries.size() == train.cars.size(), "Selecting locomotive highlights whole formation")
	_motion_world(train.cars[0].global_position + Vector2(-50, 0))
	_world._selection_hint.refresh()
	_check(_world._dragged_train == train and _world._selection_hint.valid, "Hand still moves train while keeping whole formation highlighted")
	_motion_world(Vector2(500, 100))
	_world._selection_hint.refresh()
	_check(not _world._selection_hint.valid, "Invalid train drop is distinguished in selection outline")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(500, 100)))
	_world._selection_hint.refresh()
	_check(_world._selection_hint.entries.is_empty() and not _world._selection_hint.is_processing(), "Cancelled manipulation clears outline and stops its idle processing")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_mouse(true, _screen(passenger.global_position))
	_world._selection_hint.refresh()
	_check(_world._dragged_cargo == passenger and _world._selection_hint.entries.size() == 1 and _world._selection_hint.entries[0].node == passenger, "Hand highlights picked passenger instead of entire train")
	_world._cancel_interaction()
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(650, 130), Vector2(650, 550)])
	_tool(Action.CAR)
	_stroke([Vector2(637, 350)])
	var car = _world._cars[0]
	origin = car.position
	_tool(Action.TRACK)
	_stroke([origin, Vector2(950, 350)])
	_check(_world._tracks.size() == 1 and car.position.distance_to(origin) < 0.1 and _world._dragged_car == null, "Rails can start beneath car without dragging or honking it")
	_check(not car._horn.playing and Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Building under car leaves valid world without tap sound")
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	_mouse(true, _screen(car.position))
	_motion_world(Vector2(637, 470))
	_world._selection_hint.refresh()
	_check(_world._dragged_car == car and _world._selection_hint.entries[0].node == car, "Hand keeps car movable and highlights carried car")
	_world._cancel_interaction()
	_mouse(false, _screen(Vector2(637, 470)))
	await _fresh()
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.TRAIN)
	_stroke([Vector2(600, 350)])
	train = _world._trains[0]
	train.set_process(false)
	origin = train.cars[0].global_position
	_tool(Action.ROAD)
	_stroke([origin, Vector2(600, 550)])
	_check(_world._roads.paths.size() == 1 and train.cars[0].global_position == origin, "Road tool can begin under train and preserves its formation")
	_check(Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Rail and road building beneath vehicles remains saveable")


func _generated_world() -> void:
	await _fresh()
	var sample := Main.WorldGenerator.generate(1729)
	var repeat := Main.WorldGenerator.generate(1729)
	_check(sample == repeat and sample != Main.WorldGenerator.generate(1730), "Seeded generator is repeatable and different seeds produce different terrain")
	_check(sample.landscape.values().count("forest") > 500 and sample.landscape.values().count("field") > 100 and sample.lakes.size() in [1, 2], "Large generated area contains coherent forest, fields, lakes and open meadow")
	_check(sample.landscape.values().count("forest") == 3884 and sample.landscape.values().count("field") == 891 and sample.lakes[0][0].round() == Vector2(-906, 1186) and sample.streams[0][5].round() == Vector2(-2768, 1033), "The random country of a seed stays as it was before the finished worlds shared it")
	var woods_options := {"forest": WorldPlan.FOREST_FROM, "forest_frequency": WorldPlan.FOREST_FREQUENCY}
	var woods := Main.WorldGenerator.generate(1729, woods_options)
	var fine := Main.WorldGenerator.generate(1729, {"forest": WorldPlan.FOREST_FROM})
	_check(woods == Main.WorldGenerator.generate(1729, woods_options) and woods.landscape != fine.landscape, "The forest frequency of the finished worlds gives another forest, the same one every time")
	_check(_interior_share(woods.landscape) > 0.5 and _interior_share(woods.landscape) > _interior_share(fine.landscape) + 0.08, "The forest frequency of the finished worlds gathers the trees into coherent woods (%.2f against %.2f)" % [_interior_share(woods.landscape), _interior_share(fine.landscape)])
	var grown: int = woods.landscape.values().count("forest")
	var former: int = Main.WorldGenerator.generate(1729, {"forest": 0.28}).landscape.values().count("forest")
	_check(grown > former * 1.15 and grown < sample.landscape.values().count("forest"), "The woods of the finished worlds are clearly larger than before (%d against %d cells) and still smaller than in the plain country" % [grown, former])
	var clear := true
	for cell in sample.landscape:
		if ((Vector2(cell) + Vector2.ONE * 0.5) * Main.Landscape.CELL).length() < 550: clear = false
	_check(clear and sample.streams[0][0].x < -3072 and sample.streams[0][-1].x > 3072, "Generator leaves central building clearing and stream outlets continue beyond generated area")
	await _fresh()
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	var original := Main.HistoryState.capture(_world)
	var old_view: Vector2 = _world._camera.position
	_control_tap(Action.NEW_WORLD, true)
	await process_frame
	_check(_world._toolbar.group_menu_open(Action.NEW_WORLD) and not _world._toolbar.reset_pending, "Top-right New World opens dropdown without replacing scene")
	_control_tap(Action.GENERATE, true)
	_check(_world._toolbar.reset_pending and without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(original), "Generated terrain asks before replacing existing railway")
	_control_tap(Action.CANCEL_RESET)
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(original), "Cancelling generation leaves whole scene untouched")
	_control_tap(Action.NEW_WORLD)
	await process_frame
	_control_tap(Action.GENERATE)
	_control_tap(Action.CONFIRM_RESET)
	_check(_world._landscape.generated and _world._tracks.is_empty() and not _world._streams.lakes.is_empty() and _world._camera.zoom == Vector2.ONE, "Confirmed generated world replaces railway and starts at full-size clearing")
	var generated := Main.HistoryState.capture(_world)
	_check(Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Generated world validates for ordinary save format")
	_world._undo_last_track()
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(original) and _world._camera.position == old_view, "One undo of generation restores previous world and camera")
	_world._redo_last_action()
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(generated), "Redo restores exact materialized terrain instead of rerolling")
	_world._set_view_anchor(Vector2.ZERO, Vector2(640, 340), 1)
	_tool(Action.TRACK)
	_stroke([Vector2(-300, 0), Vector2(300, 0)])
	_world._return_to_railway()
	_check(_world._camera.zoom.x > 0.8 and _world._visible_world_rect().has_point(Vector2.ZERO), "Home focuses built railway instead of fitting all generated nature")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.NEW_WORLD, true)
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(_world._toolbar._group_panels[Action.NEW_WORLD].get_global_rect()), "New World dropdown fits narrow touch viewport")
	_control_tap(Action.GENERATE, true)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(not _world._toolbar.reset_pending and _world._tracks.size() == 1, "Focus loss cancels pending generated world without losing railway")


## Share of forest cells with forest on at least six of their eight sides.
func _interior_share(cells: Dictionary) -> float:
	var forest := 0
	var inside := 0
	for cell in cells:
		if cells[cell] != "forest": continue
		forest += 1
		var around := 0
		for y in range(-1, 2):
			for x in range(-1, 2):
				if (x != 0 or y != 0) and cells.get(cell + Vector2i(x, y)) == "forest": around += 1
		if around >= 6: inside += 1
	return float(inside) / maxi(1, forest)


## What a finished world must have; everything else depends on the seed.
const FINISHED_SEEDS := 5


## Seeds of every finished world: complete, valid for saving, nothing overlaps and everybody has a way.
func _finished_worlds() -> void:
	await _fresh()
	_world._reset_world()
	var empty := Main.HistoryState.capture(_world)
	for kind in WorldPresets.LAYOUTS:
		var encoded := {}
		var drawings := {}
		var ring_drawings := {}
		for seed_value in range(1, FINISHED_SEEDS + 1):
			var built = WorldPresets.build(_world, kind, seed_value, empty)
			var faults: Array = built.failed + _finished_world_faults(kind)
			if _world._cars.any(func(car): return car.stopped) or _world._trains.any(func(train): return train.stopped): faults.append("something stands still")
			var data := Main.WorldStore.capture(_world)
			if not Main.WorldStore.validate(data): faults.append("the save format refuses it")
			encoded[Main.WorldStore.encode(data).md5_text()] = true
			drawings[built.plan.drawing] = true
			if kind == "town" and WorldPresets.Checklist.counts(_world).get("forest ring", 0) == 1: ring_drawings[built.plan.drawing] = true
			_check(faults.is_empty(), "%s of seed %d is a complete, sound world %s" % [kind, seed_value, faults])
			var tower_faults := _observatory_faults(kind)
			_check(tower_faults.is_empty(), "%s of seed %d has its observatory as it should %s" % [kind, seed_value, tower_faults])
			if seed_value > 1: continue
			_check(_interior_share(_world._landscape.cells) > 0.5, "%s stands among coherent woods (%.2f)" % [kind, _interior_share(_world._landscape.cells)])
			var saved := Main.WorldStore.encode(data)
			await _fresh()
			Main.WorldStore.restore(_world, JSON.parse_string(saved))
			var loaded := Main.WorldStore.capture(_world)
			for car in loaded.cars: car.stopped = false  # Every loaded world waits for the first tap.
			_check(_observatory_faults(kind).is_empty(), "The observatory of %s is the same after saving and loading %s" % [kind, _observatory_faults(kind)])
			_check(_finished_world_faults(kind).is_empty() and JSON.stringify(JSON.parse_string(Main.WorldStore.encode(loaded)), "", true) == JSON.stringify(JSON.parse_string(saved), "", true), "%s is the same world after saving and loading" % kind)
			WorldPresets.build(_world, kind, seed_value, empty)
			_check(Main.WorldStore.encode(Main.WorldStore.capture(_world)) == saved, "%s of one seed is built the same twice" % kind)
		_check(encoded.size() == FINISHED_SEEDS, "Every seed of %s gives another world" % kind)
		_check(drawings.size() == 2, "The seeds of %s use both of its street plans" % kind)
		if kind == "town": _check(ring_drawings.size() == 2, "The forest track goes around the town in both street plans")
		# Without any attempt left, the fixed world of the kind stands there, whole.
		var fallback = WorldPresets.build(_world, kind, 99, empty, 0)
		var standing := Main.WorldStore.encode(Main.WorldStore.capture(_world))
		_check(encoded.has(standing.md5_text()) and fallback.failed.is_empty() and _finished_world_faults(kind).is_empty(), "The fallback of %s is a complete world %s" % [kind, fallback.failed])
		if kind == "village":
			for tower in _world._features.filter(func(feature): return feature.kind == "observatory"):
				_world._features.erase(tower)
				_check(WorldPresets.Checklist.missing(_world, kind) == ["0 of 1 observatory"], "A village without its observatory is not complete")
				_world._features.append(tower)
				var lamp = _world._features.filter(func(feature): return feature.kind == "lamp")[0]
				var at: Vector2 = lamp.position
				lamp.position = tower.position + Vector2(90, 0)
				_check(WorldPresets.Checklist.missing(_world, kind) == ["observatory in lamp light"], "A village with a lamp by its observatory is not complete")
				lamp.position = at
		if kind == "town":
			await _bus_line()
			_world._roads.set("traffic_lights", [])
			_check(WorldPresets.Checklist.missing(_world, kind) == ["0 of 1 traffic lights"], "A town without its traffic lights is not complete")
			await _town_variants(empty)
	await _village_saved_without_observatory()
	await _finished_world_menu()


## Only the village has an observatory: exactly one, validly placed, out of the street lamps'
## light and off the forest and fields, with a way from a house to a spot and to the door, and a
## whole ride there in the child's car for a figure standing by a road.
func _observatory_faults(kind: String) -> Array[String]:
	var faults: Array[String] = []
	var towers: Array = _world._features.filter(func(feature): return feature.kind == "observatory")
	if towers.size() != (1 if kind == "village" else 0): faults.append("%d observatories" % towers.size())
	if kind != "village" or towers.is_empty(): return faults
	var tower = towers[0]
	if not tower.can_place(): faults.append("it does not fit")
	# The drawn pool at night reaches about 83 from a point in front of the lamp; the tower keeps well beyond it.
	for lamp in _world._features:
		if lamp.kind == "lamp" and lamp.to_global(Vector2(18, 0)).distance_to(tower.position) < 200.0: faults.append("a lamp at %s" % lamp.position.round())
	if _on_grown_cells(tower): faults.append("it stands in a forest or a field")
	if not _ride_to(tower): faults.append("no figure can be given a ride there")
	var builder := WorldPresets.Builder.new(_world, null)
	var walks = _world._walks
	var reached := {}
	for house in _world._features.filter(func(feature): return feature.is_house()):
		var item = builder._item("person", _world._cargo_layer, _world._cargo_layer.to_local(house.door_global()))
		for goal in walks.gazing.goals(item):
			var way: String = "door" if goal.slot == "enter" else "spot"
			if not reached.has(way) and not walks._plan_route(item, goal, item.global_position, walks.REACH_APPROACH, tower, {}).is_empty(): reached[way] = true
		_world._cargo.erase(item)
		item.free()
		if reached.size() == 2: break
	for way in ["spot", "door"]:
		if not reached.has(way): faults.append("no way from a house to the %s" % way)
	return faults


## Whether the ground under the tower shares any area with a forest or field cell.
func _on_grown_cells(tower: Node2D) -> bool:
	var footprint: Rect2 = tower.placement_footprint()
	var ground := PackedVector2Array()
	for corner in [footprint.position, Vector2(footprint.end.x, footprint.position.y), footprint.end, Vector2(footprint.position.x, footprint.end.y)]:
		ground.append(tower.to_global(corner))
	var size: float = _world._landscape.CELL
	for cell in _world._landscape.cells:
		if _world._landscape.cells[cell] not in ["forest", "field"]: continue
		var low: Vector2 = Vector2(cell) * size
		var square := PackedVector2Array([low, low + Vector2(size, 0), low + Vector2.ONE * size, low + Vector2(0, size)])
		if not Geometry2D.intersect_polygons(ground, square).is_empty(): return true
	return false


## The lift planner's own steps, from the invitation by the road to a circle at the tower: after
## dark, some figure of the village can wait at a kerb and be driven the whole way.
func _ride_to(tower: Node2D) -> bool:
	var lifts = _world._lifts
	var phase: String = _world._day_phase
	# Only the phase itself: switching it as the child does would move the saved day progress.
	_world._day_phase = "night"
	var found := false
	for item in _world._cargo:
		if not lifts._can_ask(item) or not _world._roads.network.near(item.global_position, lifts.PICKUP_REACH) or _world._roads.near_road(item.global_position): continue
		var circle = lifts.circle_near(item, item.global_position, lifts.PICKUP_REACH)
		if circle == null: continue
		lifts._search(circle)
		if tower in lifts._places(item, circle.position) and lifts._worth_a_ride(item, tower):
			found = true
			break
	_world._day_phase = phase
	return found


## A village saved before it had an observatory stays as it was: loading adds nothing.
func _village_saved_without_observatory() -> void:
	await _fresh()
	_world._reset_world()
	var empty := Main.HistoryState.capture(_world)
	var plan = WorldPresets.LAYOUTS.village.plan(1)
	plan.plots = plan.plots.filter(func(record): return record.kind != "observatory")
	Main.HistoryState.apply(_world, empty.merged(plan.ground, true))
	WorldPresets.Builder.new(_world, plan).build()
	var saved := Main.WorldStore.encode(Main.WorldStore.capture(_world))
	await _fresh()
	Main.WorldStore.restore(_world, JSON.parse_string(saved))
	var loaded := Main.WorldStore.capture(_world)
	for car in loaded.cars: car.stopped = false
	_check(not _world._features.any(func(feature): return feature.kind == "observatory") and JSON.stringify(JSON.parse_string(Main.WorldStore.encode(loaded)), "", true) == JSON.stringify(JSON.parse_string(saved), "", true), "A village saved without an observatory loads unchanged")


## Twenty-four town seeds: how many variants they need, and that the fallback is (almost) never used.
func _town_variants(empty: Dictionary) -> void:
	var fallbacks := 0
	var variants := {}
	for seed_value in range(1, 25):
		var built = WorldPresets.build(_world, "town", seed_value, empty)
		var fallback: bool = built.plan.variant == 0 and not built.discarded.is_empty()
		if fallback: fallbacks += 1
		else: variants[built.plan.variant] = int(variants.get(built.plan.variant, 0)) + 1
		_check(built.failed.is_empty() and WorldPresets.Checklist.counts(_world).get("forest ring", 0) == 1, "Town of seed %d stands complete with its forest ring" % seed_value)
	_check(fallbacks <= 1, "At most about one of twenty-four town seeds needs the fallback (variants %s, fallbacks %d)" % [str(variants), fallbacks])


## The bus of the town just built comes to its stop, and from the street of the terminal to the terminal.
func _bus_line() -> void:
	var bus = _world._cars.filter(func(car): return car.kind == "bus")[0]
	var seconds := _drive_until(func(): return bus.dwell_remaining > 0.0 and bus.last_stop.kind == "bus_stop")
	_check(seconds < 60.0, "The bus of the new town serves a stop after %d s" % seconds)
	var terminal = _world._features.filter(func(feature): return feature.kind == "bus_terminal")[0]
	var found := {}
	for point in _world._roads.paths[terminal.road]:
		for side in range(0, 360, 15):
			var spot: Dictionary = _world._traffic.place(point + Vector2.from_angle(deg_to_rad(side)) * 13.0, 60.0, bus)
			if not spot.is_empty() and spot.road == terminal.road and _world._traffic.terminal_for(spot.road, spot.direction) == terminal: found = spot
	_check(not found.is_empty(), "The street of the terminal has room for a bus on its way there")
	if found.is_empty(): return
	bus.road = found.road
	bus.offset = found.offset
	bus.direction = found.direction
	bus.dwell_remaining = 0.0
	_world._traffic.adopt_network()
	seconds = _drive_until(func(): return bus.dwell_remaining > 0.0 and bus.turn.get("terminal", false) and bus.turn.served)
	_check(seconds < 60.0, "The bus of the new town serves the terminal after %d s" % seconds)


func _drive_until(done: Callable) -> float:
	var seconds := 0.0
	while seconds < 60.0 and not done.call():
		_world._traffic.step(1.0 / 30.0)
		seconds += 1.0 / 30.0
	return seconds


func _finished_world_faults(kind: String) -> Array[String]:
	var faults := WorldPresets.Checklist.missing(_world, kind)
	# One road network and one railway, without a dead end but the bus terminal's.
	var network = _world._roads.network
	var links := {}
	for id in network.nodes.size():
		for port in network.nodes[id].ports: links.get_or_add(port.edge, []).append(id)
	var known := {0: true}
	var queue := [0]
	while not queue.is_empty():
		for port in network.nodes[queue.pop_back()].ports:
			for other in links[port.edge]:
				if not known.has(other):
					known[other] = true
					queue.append(other)
	if known.size() != network.nodes.size(): faults.append("roads in pieces")
	var ends: int = network.nodes.filter(func(node): return node.ports.size() == 1).size()
	if ends != (1 if kind == "town" else 0): faults.append("%d road ends" % ends)
	if _world._switches.size() != _world._tracks.size() - 1: faults.append("railway in pieces")
	# Buildings stay clear of each other, the water and the roads by the rules of the game.
	var boxes: Array = []
	for feature in _world._features:
		if feature.is_house() or feature.kind in ["garden", "playground"]:
			_world._feature_original = feature
			if not BuildingAids.house_placement_valid(_world, feature, false, feature.kind in ["garden", "playground"]): faults.append("%s does not fit" % feature.kind)
			_world._feature_original = null
			boxes.append([feature, feature.placement_footprint()])
		elif feature.kind in ["fuel", "parking", "warehouse", "bus_terminal", "depot"]: boxes.append([feature, feature.BOUNDS])
	for station in _world._stations: boxes.append([station, station.bounds_rect()])
	for i in boxes.size():
		if _world._streams.footprint_wet(boxes[i][0], boxes[i][1]): faults.append("a building in the water")
		for j in i:
			if BuildingAids._obbs_overlap(BuildingAids._rect_obb(boxes[i][0].global_transform, boxes[i][1]), BuildingAids._rect_obb(boxes[j][0].global_transform, boxes[j][1])): faults.append("two buildings overlap")
	# Everybody on the ground, every house, every stop and the pier join the footpaths of the playground.
	var walks = _world._walkways
	var playground = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var middle: Array[int] = walks.components_near(BuildingAids._gate(playground), 30.0)
	var joined := func(at: Vector2, reach: float) -> bool: return walks.components_near(at, reach).any(func(part): return part in middle)
	for item in _world._cargo:
		if item.get_parent() == _world._cargo_layer and not item.character_kind.is_empty() and not joined.call(item.global_position, 48.0): faults.append("%s without a way at %s" % [item.character_kind, item.global_position.round()])
	for feature in _world._features:
		if feature.is_house() and not joined.call(feature.to_global(Vector2(0, 45)), 48.0): faults.append("%s without a way at %s" % [feature.kind, feature.position.round()])
		if feature.kind == "garden" and not joined.call(BuildingAids._gate(feature), 30.0): faults.append("garden without a way")
	# The second halt of the town lies in the country beyond the railway, one gets there by train.
	var hubs: Array = _world._stations.slice(0, 1 if kind == "town" else 2) + _world._features.filter(func(feature): return feature.kind in ["bus_stop", "bus_terminal", "pier"])
	for hub in hubs:
		if not joined.call(_world._walks._hub_point(hub), _world._walks._hub_reach(hub)): faults.append("a stop, station or pier without a way at %s" % hub.position.round())
	return faults


## The three choices beside the empty meadow and the random country: question, one step of Undo and Redo, view.
func _finished_world_menu() -> void:
	for action in Main.Toolbar.PRESET_ACTIONS:
		var kind: String = Main.Toolbar.PRESET_ACTIONS[action]
		await _fresh()
		_stroke([Vector2(200, 350), Vector2(1100, 350)])
		var original := Main.HistoryState.capture(_world)
		_control_tap(Action.NEW_WORLD, true)
		await process_frame
		_control_tap(action, true)
		await process_frame
		_check(not quit_on_go_back, "Android Back belongs to the open question")
		_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		_check(not quit_on_go_back and not _world._toolbar.reset_pending and _world._tracks.size() == 1, "Android Back closes the question and keeps the world")
		await process_frame
		_check(not Support.press_back(_world) and _world._tracks.size() == 1 and not _world._toolbar.reset_pending, "The next Back does nothing on the map")
		_control_tap(Action.NEW_WORLD, true)
		await process_frame
		_control_tap(action, true)
		_check(_world._toolbar.reset_pending and _world._tracks.size() == 1 and _world._toolbar._reset_message.text.begins_with(Main.Toolbar.PRESET_QUESTIONS[kind]), "%s asks before replacing the world" % kind)
		_control_tap(Action.CONFIRM_RESET)
		_check(_world._toolbar._building_picture.is_visible_in_tree() and not _world._toolbar._buttons[Action.CONFIRM_RESET].is_visible_in_tree() and _world._tracks.size() == 1, "The picture of %s is painted before it is built" % kind)
		for i in 2: await process_frame
		_check(not _world._toolbar.reset_pending and _finished_world_faults(kind).is_empty() and _world._tool == Action.HAND, "%s stands finished after one confirmation" % kind)
		_check(_world._crash_reports.generation_preset == kind and _world._crash_reports.generation_seed >= 0, "Crash reports know the seed and the kind of a finished world")
		var middle: Vector2 = _world.get_canvas_transform() * WorldPresets.LAYOUTS[kind].plan(_world._crash_reports.generation_seed).view.get_center()
		_check(_world._toolbar.safe_view_rect().has_point(middle) and _world._camera.zoom.x >= Main.PRESET_MIN_ZOOM, "%s opens on its middle between the controls" % kind)
		var finished := Main.HistoryState.capture(_world)
		_world._undo_last_track()
		_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(original), "One undo brings the world before %s back" % kind)
		_world._redo_last_action()
		_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(finished) and _finished_world_faults(kind).is_empty(), "Redo builds the same %s again" % kind)
	for size in [Vector2i(320, 640), Vector2i(640, 320), Vector2i(1280, 800), Vector2i(800, 1280)]:
		root.size = size
		await process_frame
		await process_frame
		_control_tap(Action.NEW_WORLD, true)
		await process_frame
		var panel: Rect2 = _world._toolbar._group_panels[Action.NEW_WORLD].get_global_rect()
		_check(Main.Toolbar.NEW_WORLD_ACTIONS.all(func(action): return panel.encloses(_world._toolbar._buttons[action].get_global_rect())) and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel), "All five new worlds are in reach on a %s screen" % size)
		for action in Main.Toolbar.PRESET_ACTIONS:
			if not _world._toolbar.group_menu_open(Action.NEW_WORLD): _control_tap(Action.NEW_WORLD, true)
			await process_frame
			_control_tap(action, true)
			_check(_world._toolbar.reset_pending and _world._preset_pending == Main.Toolbar.PRESET_ACTIONS[action], "A tap reaches %s on a %s screen" % [Main.Toolbar.PRESET_ACTIONS[action], size])
			_world._toolbar.cancel_reset()
		_world._toolbar.close_menus()
	await _preset_restore_checks()
	root.size = Vector2i(1280, 720)


## From a populated world: a preset that even the fallback cannot build leaves the old world exactly
## as it was (no history record, no generation change, no leftover nodes) with a calm notice; the
## normal path lands a whole town and one Undo brings the populated world back; a replace that is
## cancelled or replaced during its waiting frames does nothing.
func _preset_restore_checks() -> void:
	await _fresh()
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_world._set_season("winter")
	_world._set_day_phase("evening")
	_world._camera.position = Vector2(123, 456)
	_world._camera.zoom = Vector2.ONE * 0.8
	var original := Main.HistoryState.capture(_world)
	var generation: int = _world.world_state.generation
	var depth: int = _world._history.size()
	var node_count: int = WorldPresets._nodes(_world).size()
	var lamps: int = WorldPresets.Checklist.REQUIRED["town"]["lamps"]
	WorldPresets.Checklist.REQUIRED["town"]["lamps"] = 9999
	_world._reset_world(true, "town")
	WorldPresets.Checklist.REQUIRED["town"]["lamps"] = lamps
	for i in 3: await process_frame
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(original), "A preset that cannot be built leaves the old world as it was")
	_check(_world.world_state.generation == generation and _world._history.size() == depth, "The refused preset leaves no history record and no generation change")
	_check(WorldPresets._nodes(_world).size() == node_count, "The refused preset leaves no nodes behind")
	_check(_world._toolbar._play_notice.text == "Nový svět se nepovedlo postavit. Tvůj svět zůstal, jak byl.", "The refused preset shows the calm notice")
	_world._reset_world(true, "town")
	var town_faults := _finished_world_faults("town")
	_check(WorldPresets.Checklist.missing(_world, "town").is_empty() and town_faults.is_empty(), "A complete town stands after a reset from the populated world: missing %s, faults %s" % [str(WorldPresets.Checklist.missing(_world, "town")), str(town_faults)])
	_world._undo_last_track()
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(original), "One Undo brings the populated world back exactly")
	_world._request_world_reset(false, "town")
	# Not awaited: the request changes during its waiting frames.
	_world._replace_world()
	_world._toolbar.cancel_reset()
	for i in 3: await process_frame
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(original), "A replace cancelled during its waiting frames keeps the world")
	_world._request_world_reset(false, "town")
	# Not awaited: the request changes during its waiting frames.
	_world._replace_world()
	_world._preset_pending = "village"
	for i in 3: await process_frame
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(original), "A replace replaced during its waiting frames does nothing")


func _lake_building() -> void:
	await _fresh()
	var shore: Array[Vector2] = []
	for i in 41:
		var angle := -PI / 2.0 + (TAU - 0.34) * i / 40.0
		shore.append(Vector2(620, 365) + Vector2.from_angle(angle) * Vector2(140, 105))
	_control_tap(Action.WATER, true)
	await process_frame
	_control_tap(Action.LAKE, true)
	_check(_world._tool == Action.LAKE and not _world._toolbar.picker_open(), "Water offers a dedicated lake tool for touch")
	_stroke(shore.slice(0, 24))
	_check(_world._streams.lakes.is_empty(), "A shore with a wide opening is left open")
	_stroke([Vector2(460, 240), Vector2(780, 490), Vector2(490, 510), Vector2(780, 230), Vector2(480, 225)])
	_check(_world._streams.lakes.is_empty(), "A shore crossing itself stays open")
	_tool(Action.COTTAGE)
	_stroke([Vector2(620, 365)])
	_tool(Action.LAKE)
	_touch_world(0, true, shore[0])
	for point in shore.slice(1): _touch_move(0, point)
	_check(not _world._streams.lake_blocker.is_empty() and _world._streams.lake_preview.is_empty(), "Preview highlights a house fully inside the lake")
	_touch_world(0, false, shore[-1])
	_check(_world._streams.lakes.is_empty() and _world._features.size() == 1, "Lake does not flood an existing house")
	_world._undo_last_track()
	_touch_world(0, true, shore[0])
	for point in shore.slice(1): _touch_move(0, point)
	_check(not _world._streams.lake_preview.is_empty() and _world._streams.lakes.is_empty(), "A nearly closed lake previews without editing the world")
	var lake: PackedVector2Array = _world._streams.lake_preview
	var gap_midpoint := shore[-1].lerp(shore[0], 0.5)
	_check(Array(lake).any(func(point): return absf(point.x - gap_midpoint.x) < 3.0 and point.y < gap_midpoint.y - 0.5), "The join continues the curved shore across the gap")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_touch_world(0, false, shore[-1])
	_check(_world._streams.lake_preview.is_empty() and _world._streams.lakes.is_empty(), "Focus loss clears an unfinished lake and its preview")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_stroke(shore)
	_check(_world._streams.lakes == [lake], "Releasing the pointer commits the exact preview shore")
	var saved := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(saved) and saved.lakes.size() == 1, "Hand-drawn lake uses the existing save format")
	_world._undo_last_track()
	_check(_world._streams.lakes.is_empty(), "Lake creation is one undo step")
	_world._redo_last_action()
	_check(_world._streams.lakes == [lake], "Redo restores the exact hand-drawn shore")
	await _fresh()
	Main.WorldStore.restore(_world, saved)
	_check(_world._streams.lakes == [lake], "Loading restores the exact hand-drawn shore")
	_check(_world._streams.near_water(Vector2(600, 350)) and not _world._landscape.decoration_clear(Vector2(600, 350), 12), "Lake interior is real water and clears landscape decorations")
	_tool(Action.COTTAGE)
	_stroke([Vector2(600, 350)])
	_check(_world._features.is_empty(), "House cannot place its ground footprint in lake")
	_tool(Action.TRACK)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_check(_world._streams.bridges.size() == 1 and _world._streams.bridges[0].half_length > 100, "Railway over lake builds continuous bridge across actual lake extent")
	_tool(Action.ROAD)
	_stroke([Vector2(300, 420), Vector2(1050, 420)])
	_check(_world._roads.bridges.size() == 1 and _world._roads.crossings.is_empty(), "Road over lake gets bridge and stays grade-separated from rail bridge")
	_tool(Action.STREAM)
	_stroke([Vector2(610, 470), Vector2(620, 600)])
	_check(_world._streams.paths.size() == 1 and _world._streams.near_water(Vector2(615, 520)), "Drawn stream joins existing lake without a dry seam")
	_tool(Action.STREAM_ERASE)
	_mouse(true, _screen(Vector2(580, 340)))
	_motion_world(Vector2(610, 350))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(610, 350)))
	_check(_world._streams.lakes == [lake], "Cancelling water eraser restores complete lake")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_stroke([Vector2(600, 350)])
	_check(_world._streams.lakes.is_empty() and _world._streams.bridges.is_empty() and _world._streams.paths.size() == 1, "Water eraser removes lake as whole object without deleting attached stream or railway")
	_world._undo_last_track()
	_check(_world._streams.lakes == [lake] and _world._streams.bridges.size() == 1, "Undo lake removal restores exact shore and derived bridge")


func _road_protection() -> void:
	await _fresh()
	_tool(Action.FOREST)
	_stroke([Vector2(300, 300), Vector2(900, 300)])
	var terrain: Dictionary = _world._landscape.cells.duplicate()
	_tool(Action.ROAD)
	_stroke([Vector2(200, 300), Vector2(1100, 300)])
	_check(_world._landscape.cells == terrain and not _world._landscape.decoration_clear(Vector2(600, 300), 12), "Road through forest hides trees without destroying saved surface")
	_tool(Action.FIELD)
	_stroke([Vector2(600, 300)])
	_check(not _world._landscape.decoration_clear(Vector2(600, 300), 12), "Painting field after road leaves carriageway clear")
	_tool(Action.COTTAGE)
	_stroke([Vector2(600, 300)])
	_check(_world._features.is_empty(), "House placement on road is rejected")
	_stroke([Vector2(600, 440)])
	_tool(Action.ROAD)
	_stroke([Vector2(200, 440), Vector2(1100, 440)])
	_check(_world._roads.paths.size() == 1, "Road cannot overwrite existing house")
	_tool(Action.COTTAGE)
	_stroke([Vector2(800, 335)])
	_check(_world._features.size() == 2 and _world._features[-1].position == Vector2(800, 335), "House ground footprint fits next to road even when roof extends over its verge")
	var house = _world._features[-1]
	var angle: float = house.rotation
	_tap_world(_world._house_rotation.handle_position())
	_check(is_equal_approx(house.rotation, angle), "House rotation cannot push building into road")
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(900, 320)])
	_tool(Action.ROAD)
	_stroke([Vector2(900, 150), Vector2(900, 550)])
	_check(_world._roads.paths.is_empty(), "Road protects existing station and platform")
	_stroke([Vector2(600, 150), Vector2(600, 550)])
	_tool(Action.STATION)
	_stroke([Vector2(600, 320)])
	_check(_world._stations.size() == 1, "Station cannot be placed on road")
	_tool(Action.TUNNEL)
	_stroke([Vector2(600, 430)])
	_check(_world._features.is_empty(), "Tunnel cannot bury existing road")
	_stroke([Vector2(350, 430)])
	_tool(Action.ROAD)
	_stroke([Vector2(350, 150), Vector2(350, 550)])
	_check(_world._roads.paths.size() == 1, "Road cannot overwrite existing tunnel")
	var tunnel = _world._features[0]
	var half_length: float = tunnel.half_length
	_tool(Action.TRACK)
	_stroke([tunnel.mouth(1).position, Vector2(700, 430)])
	_check(is_equal_approx(tunnel.half_length, half_length), "Extending tunnel cannot bury road that was clear of original tunnel")


func _rock_clusters() -> void:
	await _fresh()
	_control_tap(Action.LANDSCAPE, true)
	await process_frame
	_control_tap(Action.ROCKS, true)
	_stroke([Vector2(450, 350)])
	for point in [Vector2(730, 350), Vector2(1010, 350)]:
		_tool(Action.ROCKS)
		_stroke([point])
	_check(_world._features.size() == 3, "Landscape menu places three rock clusters")
	if _world._features.size() != 3: return
	_check(_world._features.map(func(feature): return feature.variant) == [0, 1, 2] and _world._tool == Action.HAND, "Rock placement cycles three saved shapes and returns to Hand")
	var rock = _world._features[-1]
	var handle = _world._house_rotation
	_check(handle.available() and handle.house == rock, "Rocks share the house rotation handle")
	_tap_world(handle.handle_position(), true)
	_check(is_equal_approx(rock.rotation, PI / 4), "Rock rotation handle turns 45 degrees")
	_world._undo_last_track()
	_check(is_zero_approx(rock.rotation), "Undo restores rock orientation")
	_world._redo_last_action()
	_check(is_equal_approx(rock.rotation, PI / 4), "Redo restores rock orientation")
	rock = _world._features[0]
	_stroke([rock.position, Vector2(450, 500)])
	_check(rock.position.distance_to(Vector2(450, 500)) < 1 and rock.variant == 0, "Hand moves rocks without changing their shape")
	var saved := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(saved), "Rock variants and transforms form a valid saved world")
	var broken := saved.duplicate(true)
	broken.features[0].variant = 3
	_check(not Main.WorldStore.validate(broken), "Save validator rejects unknown rock variants")
	_world._reset_world()
	Main.WorldStore.restore(_world, saved)
	rock = _world._features[0]
	_check(rock is Main.RockCluster and rock.position == Vector2(450, 500) and _world._features.map(func(feature): return feature.variant) == [0, 1, 2], "Loading restores rock class, position and all three variants")
	_check(is_equal_approx(_world._features[-1].rotation, PI / 4), "Loading preserves rotated rocks")
	_check(rock.visible_stones().size() == 3, "Clear meadow shows all boulders")
	_tool(Action.ROAD)
	_stroke([Vector2(250, 500), Vector2(650, 500)])
	_check(not _world._roads.paths.is_empty() and rock.visible_stones().is_empty(), "Road construction succeeds and hides overlapping rocks")
	_world._undo_last_track()
	_check(rock.visible_stones().size() == 3, "Removing the road restores the same rocks")
	_world._redo_last_action()
	_check(rock.visible_stones().is_empty(), "Redo hides rocks again without deleting them")
	_tool(Action.TRACK)
	_stroke([Vector2(580, 350), Vector2(880, 350)])
	_check(not _world._tracks.is_empty() and _world._features[1].visible_stones().is_empty(), "Rocks also yield to newly built railway")
	_tool(Action.COTTAGE)
	_stroke([_world._features[2].position])
	_check(_world._features.size() == 4 and _world._features[2].visible_stones().size() < 3, "Building placement hides covered boulders")
	_tool(Action.ROCKS)
	_stroke([Vector2(450, 500)])
	_check(_world._features.size() == 4, "A fully blocked rock preview cannot be placed")
	_tool(Action.ROCKS)
	_stroke([Vector2(250, 350)])
	rock = _world._features[-1]
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	Support.settle_animations(self)
	_world._camera.position = rock.position - Vector2(600, 300)
	_world._camera.zoom = Vector2.ONE
	_world._camera.force_update_scroll()
	var bin: Vector2 = _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_stroke([rock.position, rock.position + Vector2(0, -80), bin])
	_check(not rock in _world._features, "Rock cluster can be thrown away")
	_world._cancel_interaction()
	_world._undo_last_track()
	_check(rock in _world._features, "Undo restores removed rocks")
	_tool(Action.STREAM)
	_stroke([rock.position - Vector2(140, 0), rock.position + Vector2(140, 0)])
	_check(rock.visible_stones().is_empty(), "New water also hides overlapping boulders")
	_world._undo_last_track()
	_check(rock.visible_stones().size() == 3, "Removing the water restores the original boulders")


func _walkways() -> void:
	await _fresh()
	_tool(Action.WALKWAY)
	_check(_world._tool == Action.WALKWAY and _world._toolbar._group_last[Action.WALKWAYS] == Action.WALKWAY, "The footpath tool is selected from its own menu")
	_stroke([Vector2(200, 300), Vector2(500, 300), Vector2(800, 320)])
	_check(_world._walkways.paths.size() == 1 and _world._walkways.paths[0].size() >= 3, "Drawing a stroke lays a footpath")
	_world._walkways.set_process(false)
	var route: PackedVector2Array = _world._walkways.route(Vector2(210, 300), Vector2(790, 318), 40.0, 40.0)
	_check(route.size() >= 5 and route[0].distance_to(Vector2(200, 300)) < 40.0, "A route follows the footpath from one end to the other")
	_check(_world._walkways.route(Vector2(210, 300), Vector2(500, 560), 40.0, 40.0).is_empty(), "No route leads to a place away from the footpath")
	_tool(Action.WALKWAY)
	_stroke([Vector2(500, 200), Vector2(500, 420)])
	_check(_world._walkways.paths.size() == 2 and not _world._walkways.route(Vector2(210, 300), Vector2(500, 410), 40.0, 40.0).is_empty(), "A crossing footpath joins the first one")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.walkways.size() == 2, "The footpaths are saved")
	var broken: Dictionary = data.duplicate(true)
	broken.walkways[0] = [[1, 1]]
	_check(not Main.WorldStore.validate(broken), "A broken footpath in a save is refused")
	var old: Dictionary = data.duplicate(true)
	old.erase("walkways")
	_check(Main.WorldStore.validate(old), "A save without footpaths still loads")
	_tool(Action.WALKWAY_ERASE)
	_stroke([Vector2(350, 300)])
	_check(_world._walkways.paths.size() == 3 and _world._walkways.route(Vector2(210, 300), Vector2(790, 318), 40.0, 40.0).is_empty(), "The eraser cuts a footpath in two")
	_world._undo_last_track()
	_check(_world._walkways.paths.size() == 2 and not _world._walkways.route(Vector2(210, 300), Vector2(790, 318), 40.0, 40.0).is_empty(), "Undo puts the erased piece back")
	_world._reset_world()
	_check(_world._walkways.paths.is_empty(), "A new world has no footpaths")


func _walking_figures() -> void:
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(300, 400)])
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.global_position = house.door_global() + Vector2(0, 40)
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(house.door_global() + Vector2(0, 40)), false)
	_world._cargo.append(person)
	_world._refresh_wishes()
	_check(person.wish == "playground", "A figure standing at a door wishes for the playground")
	var walks = _world._walks
	walks.set_process(false)
	_check(not walks.start(person), "Without a footpath the figure does not walk away")
	var spot: Dictionary = _world.play_spots(person).filter(func(entry): return entry.feature == park.get_instance_id() and entry.slot != "door" and entry.free)[0]
	_check(spot.point.distance_to(park.to_global(park.Art.project(park.slot_pose(spot.slot)))) < 0.01, "The place of a slot is where the figure really stands")
	var from: Vector2 = person.global_position
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([from + Vector2(-20, 0), Vector2(from.x + 200, from.y), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	_walk_clock(walks, 1.0)
	_check(not person.is_moving() and person.play_slot.is_empty(), "The figure waits a little before it sets off")
	_walk_clock(walks, 4.0)
	_check(person.is_moving() or not person.play_slot.is_empty(), "With a footpath to the playground the figure sets off by itself")
	_world._set_weather("rain")
	_world._undo_last_track()
	var steps: int = _world._history.size()
	_check(_world._redo_stack.size() == 1, "Arrival fixture: one action waits for Redo")
	for i in 200:
		Support.advance_animations(self, 0.5)
		if not person.play_slot.is_empty(): break
	_check(person.get_parent() == park and not person.play_slot.is_empty(), "It walks along the footpath and starts playing")
	_check(_world._history.size() == steps and _world._redo_stack.size() == 1, "An arrival by itself is no undo step and keeps Redo")
	_world._set_weather("rain")
	_world._undo_last_track()
	_check(person.get_parent() == park and not person.play_slot.is_empty() and person.visible and _world._cargo.count(person) == 1, "Undo of the next action leaves the figure playing")
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(560, 270)])
	_tool(Action.GARDEN)
	_stroke([Vector2(1040, 520)])
	var gardens: Array = _world._features.filter(func(feature): return feature.kind == "garden")
	_check(gardens.size() == 2, "Two gardens can be placed for a walking route")
	if gardens.size() != 2: return
	person = Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, Vector2(200, 270), false)
	_world._cargo.append(person)
	person.set_wish("garden")
	walks = _world._walks
	walks.set_process(false)
	var inside_garden: Vector2 = gardens[0].global_position
	_check(walks._approach_clear(inside_garden + Vector2(0, 200), inside_garden, person, gardens[0]), "A longer approach ends inside its destination garden through the gate")
	_check(not walks._approach_clear(inside_garden + Vector2(-200, 0), inside_garden, person, gardens[0]), "An approach through the side fence of its destination garden is refused")
	_check(not walks._approach_clear(inside_garden + Vector2(-200, 0), inside_garden, person), "The same garden blocks a walk to another destination")
	_check(not walks._approach_clear(gardens[0].to_global(Vector2(29, 170)), gardens[0].to_global(Vector2(29, 40)), person, gardens[0]), "An approach through a garden gate post is refused")
	_check(walks._approach_clear(gardens[0].to_global(Vector2(0, 170)), gardens[0].to_global(Vector2(0, 40)), person, gardens[0]), "An approach through the middle of the gate is allowed")
	_check(not walks._approach_clear(gardens[0].to_global(Vector2(28, 106)), gardens[0].to_global(Vector2(32, 106)), person, gardens[0]), "A step across a garden gate post body is refused")
	_check(not walks._approach_clear(gardens[0].to_global(Vector2(-155, 0)), gardens[0].to_global(Vector2(-135, 0)), person), "A short step through a foreign garden fence is refused")
	var goals: Array = walks._goals(person)
	_check(goals.size() > 4 and goals[3].feature == gardens[0].get_instance_id(), "The nearer garden has at least four places")
	var distant: Dictionary = goals.filter(func(entry): return entry.feature == gardens[1].get_instance_id())[0]
	_world._walkways.paths.append(PackedVector2Array([person.global_position, Vector2(200, 650), Vector2(1040, 650), gardens[1].to_global(Vector2(0, 104.0))]))
	_world._walkways.refresh()
	_check(walks.start(person) and person.walk_goal.get("node") == gardens[1], "The figure finds a connected garden after all places in a disconnected garden")
	for i in 180:
		Support.advance_animations(self, 0.5)
		if person.get_parent() == gardens[1]: break
	_check(person.get_parent() == gardens[1], "The figure reaches the farther garden along the long path")
	person.place(_world._cargo_layer, Vector2(200, 270), false)
	var doors := [{"point": Vector2(400, 270)}, {"point": Vector2(800, 270)}]
	_check(walks._doors(person, doors).size() == 2, "A figure without a home can try another free door")
	walks._step(person, distant, [Vector2(550, 270)], 0)
	Support.advance_animations(self, 4.0)
	_check(person.is_moving() and person.position.x < 500.0, "A long step keeps the normal walking speed")
	Support.settle_animations(self)
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(1000, 380)])
	park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	person = Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, Vector2(200, 320), false)
	_world._cargo.append(person)
	person.set_wish("playground")
	walks = _world._walks
	walks.set_process(false)
	gate = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([Vector2(220, 330), Vector2(310, 330)]))
	_world._walkways.paths.append(PackedVector2Array([Vector2(200, 500), Vector2(800, 500), Vector2(700, 675), gate]))
	_world._walkways.refresh()
	_check(walks.start(person) and person.walk_goal.get("node") == park, "A figure finds a connected footpath beyond a closer disconnected path")
	var walking_save := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(walking_save), "An extended approach can be saved")
	for i in 180:
		Support.advance_animations(self, 0.5)
		if person.get_parent() == park: break
	_check(person.get_parent() == park, "The figure walks across the meadow and reaches the playground")
	person.place(_world._cargo_layer, Vector2(200, 320), false)
	_world._streams.replace([PackedVector2Array([Vector2(100, 410), Vector2(320, 410)])])
	_check(not walks.start(person), "A stream blocks the extended approach to the footpath")
	await _fresh()
	Main.WorldStore.restore(_world, walking_save)
	person = _world._cargo[0]
	park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	_check(person.is_moving() and person.walk_goal.get("node") == park, "Loading during a long approach resumes the original walk")
	for i in 180:
		Support.advance_animations(self, 0.5)
		if person.get_parent() == park: break
	_check(person.get_parent() == park, "The restored long approach reaches its destination")
	var missing_path := walking_save.duplicate(true)
	missing_path.walkways = []
	await _fresh()
	Main.WorldStore.restore(_world, missing_path)
	person = _world._cargo[0]
	_check(not person.is_moving() and person.walk_goal.is_empty(), "A restored figure stays where it is if its saved route no longer exists")
	walks = _world._walks
	walks.set_process(false)
	_world._walkways.replace([PackedVector2Array([Vector2(100, 100), Vector2(200, 100)])])
	person.set_wish("playground")
	for i in 7:
		var waiting := Main.Cargo.new()
		waiting.character_kind = "person"
		_world._cargo_layer.add_child(waiting)
		waiting.place(_world._cargo_layer, Vector2(200 + i * 5, 320), false)
		waiting.set_wish("playground")
		_world._cargo.append(waiting)
	walks._process(3.0)
	_check(walks._ready_to_walk.size() == 7, "A crowd spreads its first route searches across frames")
	walks._process(1.0 / 60.0)
	_check(walks._ready_to_walk.size() == 6, "The next waiting figure is checked in the next frame")


## A figure that plays and wishes to go home keeps its bench until a footpath leads
## home: a free place in the same playground is not a way home, so it never gets up
## only to sit down again.


## A figure that plays and wishes to go home keeps its bench until a footpath leads
## home: a free place in the same playground is not a way home, so it never gets up
## only to sit down again.
## Reach is symmetric: leaving a house reaches 240 px to a footpath, so coming
## home does too (but the goal link still checks the ground), and a figure
## dropped on a road or rail can step off to a nearby footpath.
func _symmetric_reach_and_step_off() -> void:
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(300, 400)])
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	var door: Vector2 = house.door_global()
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	var door_end := door + Vector2(0, 140)
	_world._walkways.paths.append(PackedVector2Array([door_end, gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	var walks = _world._walks
	walks.set_process(false)
	_check(walks._reach_goal({"slot": "door", "feature": house.get_instance_id()}) == walks.REACH_APPROACH, "A house door uses the leaving reach on the way home")
	var homer = _walker_at(park.position + Vector2(0, 40))
	homer.place(park, Vector2(0, 40), false)
	homer.home = house
	homer.set_wish("house")
	_check(walks.start(homer), "A figure walks home to a door 140 px from the footpath end")
	var home_samples := _walk_samples(homer, func() -> bool: return homer.inside())
	_check(homer.inside() and homer.get_parent() == house, "The figure reaches its house door from the far footpath end")
	# The platform shortcut must not bless a goal link: the same 100 px to the
	# door across a road is a fine start link from a platform, but no goal link.
	await _fresh()
	_stroke([Vector2(200, 300), Vector2(1100, 300)])
	_tool(Action.STATION)
	_stroke([Vector2(380, 200)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(700, 140)])
	var station = _world._station
	var home = _world._features.filter(func(feature): return feature.is_house())[0]
	var rider = station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())[0]
	var home_door: Vector2 = home.door_global()
	_world._roads.replace([PackedVector2Array([home_door + Vector2(-220, 50), home_door + Vector2(220, 50)])])
	_world._traffic.adopt_network()
	walks = _world._walks
	walks.set_process(false)
	var goal_from := home_door + Vector2(0, 100)
	_check(walks._approach_clear(goal_from, home_door, rider, home), "A short link of a platform figure keeps its shortcut past a road")
	_check(not walks._goal_link_clear(goal_from, home_door, rider, {}, home), "A goal link to a door still checks the road between, platform or not")
	# Dropped on a road: stepping off to the nearby footpath is allowed, walking
	# along the road and a goal link from the road are not.
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(720, 400)])])
	_world._traffic.adopt_network()
	gate = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([Vector2(400, 470), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	var stranded = _walker_at(Vector2(400, 400))
	stranded.set_wish("playground")
	walks = _world._walks
	walks.set_process(false)
	_check(walks._approach_clear(Vector2(400, 400), Vector2(400, 470), stranded, park), "A figure on a road may step off to a nearby footpath")
	_check(not walks._approach_clear(Vector2(400, 400), Vector2(620, 400), stranded, park), "A figure on a road may not walk along it to a point on the road")
	_check(not walks._approach_clear(Vector2(400, 429), Vector2(400, 360), stranded, park), "A figure near one road edge may not cross the whole road to the other side")
	_check(not walks._approach_clear(Vector2(400, 400), Vector2(520, 470), stranded, park), "A figure on a road may not leave it lengthwise at a shallow angle")
	_check(walks._approach_clear(Vector2(400, 400), Vector2(430, 460), stranded, park), "A figure on a road may step off it diagonally to the nearest side")
	_check(not walks._goal_link_clear(Vector2(400, 400), Vector2(400, 470), stranded, {}, park), "A goal link from a road stays strict")
	_check(walks.start(stranded), "A figure dropped on the road sets off along the nearby footpath")
	var road_samples := _walk_samples(stranded, func() -> bool: return stranded.get_parent() == park)
	_check(stranded.get_parent() == park, "The figure steps off the road and reaches the playground")
	# The same step off a rail, and along it.
	await _fresh()
	_stroke([Vector2(200, 400), Vector2(1100, 400)])
	var on_rail = _walker_at(Vector2(400, 400))
	walks = _world._walks
	walks.set_process(false)
	_check(walks._approach_clear(Vector2(400, 400), Vector2(400, 470), on_rail), "A figure on a rail may step off to nearby ground")
	_check(not walks._approach_clear(Vector2(400, 400), Vector2(620, 400), on_rail), "A figure on a rail may not walk along it to a point on the rail")
	_check(not walks._approach_clear(Vector2(400, 418), Vector2(400, 355), on_rail), "A figure near one rail edge may not cross the whole rail bed")


func _play_waits_for_footpath_home() -> void:
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(300, 400)])
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	var door: Vector2 = house.door_global()
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(door + Vector2(0, 40)), false)
	_world._cargo.append(person)
	_world._refresh_wishes()
	_check(person.wish == "playground", "A figure at the door wishes for the playground")
	var walks = _world._walks
	walks.set_process(false)
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([door + Vector2(0, 40), Vector2(600, 340), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	_walk_clock(walks, 5.0)
	for i in 80:
		Support.advance_animations(self, 0.5)
		if not person.play_slot.is_empty(): break
	_check(person.get_parent() == park and not person.play_slot.is_empty(), "The figure walks to the playground and sits down to play")
	person.play_time = Main.PLAY_WISH_SECONDS + 5.0
	_world._refresh_wishes()
	_check(person.wish == "house", "After playing the figure wishes to go home")
	# The footpath that led to the bench also leads back to the door. Now only a footpath to
	# another free place of the same playground exists: it must not take the figure there.
	var elsewhere: Dictionary = _world.play_spots(person).filter(func(entry): return entry.feature == park.get_instance_id() and entry.slot != "bench" and entry.slot != "door" and entry.free)[0]
	_world._walkways.paths.clear()
	_world._walkways.paths.append(PackedVector2Array([person.global_position, elsewhere.point]))
	_world._walkways.refresh()
	_check(not walks.start(person), "Without a footpath home the playing figure does not set off for another place in the playground")
	_check(person.wish == "house" and person.get_parent() == park and not person.play_slot.is_empty() and not person.is_moving(), "It keeps its bench and its wish to go home")
	_world._walkways.paths.append(PackedVector2Array([person.global_position, gate, gate + Vector2(-260, 140), Vector2(600, 320), door + Vector2(0, 40), door]))
	_world._walkways.refresh()
	_check(walks.start(person) and person.wish == "house", "With a footpath home the playing figure sets off for its house")
	for i in 120:
		Support.advance_animations(self, 0.5)
		if person.inside(): break
	_check(person.inside() and person.get_parent() == house, "The figure walks home from the playground and goes inside")


## The route pick is the admissible goal nearest the target, even on a
## straight path that passes it: the search stops there instead of walking
## on to a farther goal it happened to finish evaluating first.
func _walkway_goal_preference() -> void:
	await _fresh()
	_world._walkways.paths = [PackedVector2Array([Vector2(100, 0), Vector2(200, 0), Vector2(300, 0), Vector2(400, 0)])]
	_world._walkways.refresh()
	var route: PackedVector2Array = _world._walkways.route(Vector2(100, 0), Vector2(300, 30), 48.0, 240.0)
	_check(not route.is_empty() and route[-1].distance_squared_to(Vector2(300, 0)) < 1.0, "The route ends at the goal node nearest the target, not past it")


## A figure whose wish cannot be reached does not re-run the whole search
## every few seconds on an unchanged world: failures back off exponentially,
## and any change its route depends on (the footpath graph, the wish) wakes
## it at once instead.
func _walk_retry_backoff() -> void:
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var person = _walker_at(Vector2(300, 400))
	person.wish = "playground"
	var walks = _world._walks
	walks.set_process(false)
	var start_at: Vector2 = person.global_position
	_world._walkways.paths.append(PackedVector2Array([start_at, start_at + Vector2(240, 0)]))
	_world._walkways.refresh()
	var id: int = person.get_instance_id()
	_walk_clock(walks, 4.0)
	_check(int(walks._fail_count.get(id, 0)) == 1 and float(walks._retry.get(id, 0.0)) <= walks.RETRY_AFTER and float(walks._retry.get(id, 0.0)) > walks.RETRY_AFTER - 1.5, "The first failed search retries after the base wait")
	_walk_clock(walks, 3.0)
	_check(int(walks._fail_count.get(id, 0)) == 2 and float(walks._retry.get(id, 0.0)) <= walks.RETRY_AFTER * 2.0 and float(walks._retry.get(id, 0.0)) > walks.RETRY_AFTER * 2.0 - 1.5, "On an unchanged world the retry wait doubles instead of searching again every few seconds")
	_walk_clock(walks, 3.0)
	_check(int(walks._fail_count.get(id, 0)) == 2, "No new search runs while the backoff runs")
	person.wish = "garden"
	_walk_clock(walks, 0.5)
	_check(int(walks._fail_count.get(id, 0)) == 1, "A changed wish wakes the figure inside its backoff")
	person.wish = "playground"
	_walk_clock(walks, 0.5)
	_check(int(walks._fail_count.get(id, 0)) == 1, "Changing the wish back re-plans and fails again")
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([start_at + Vector2(240, 0), Vector2(600, 340), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	_walk_clock(walks, 1.0)
	_check(walks._walkers.has(person) and int(walks._fail_count.get(id, 0)) == 0, "A changed footpath graph alone (same wish) wakes the figure at once and starting clears the backoff")


## The buses' live state in the retry fingerprint: driving on to the next
## segment of the same road network changes nothing, while a bus entering
## Free Drive (its service road lives on the free-drive controller, not on
## the car) wakes a backed-off figure once, without crashing the poll.
func _bus_fingerprint_stability() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._walks.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_stroke([Vector2(650, 350), Vector2(650, 620)])
	_tool(Action.BUS)
	_mouse(true, _screen(Vector2(260, 363)))
	_mouse(false, _screen(Vector2(260, 363)))
	var bus = _world._cars[0]
	_check(bus.kind == "bus", "Bus test created a bus")
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 560)])
	var person = _walker_at(Vector2(300, 560))
	person.wish = "playground"
	var walks = _world._walks
	var start_at: Vector2 = person.global_position
	_world._walkways.paths.append(PackedVector2Array([start_at, start_at + Vector2(240, 0)]))
	_world._walkways.refresh()
	var id: int = person.get_instance_id()
	_walk_clock(walks, 4.0)
	_check(int(walks._fail_count.get(id, 0)) == 1, "The figure's search failed once")
	_check(_world._roads.network.segments.size() >= 2, "The junction made several road segments")
	bus.road = 0 if bus.road != 0 else 1
	var retry_before := float(walks._retry.get(id, 0.0))
	_walk_clock(walks, 0.5)
	_check(int(walks._fail_count.get(id, 0)) == 1 and is_equal_approx(float(walks._retry.get(id, 0.0)), retry_before - 0.5), "A bus moving between segments of the same network does not reset the backoff")
	_check(_world.request_free_drive_start(bus.get_instance_id()) and bus.free_drive, "The bus enters Free Drive")
	_walk_clock(walks, 0.5)
	_check(int(walks._fail_count.get(id, 0)) == 1 and float(walks._retry.get(id, 0.0)) > 2.5, "Free Drive state wakes the figure once, without crashing")
	_world.request_free_drive_stop(false)


## Availability-only retry fingerprints: ordinary boarding or alighting at a
## partially-empty bus stop does not reset a backed-off figure's retry timer,
## while a full station platform freeing a spot wakes a backed-off trip figure
## immediately without any walkway edit.
func _fingerprint_availability() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._walks.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 260), Vector2(1000, 260)])
	_tool(Action.BUS_STOP)
	_stroke([Vector2(500, 210)])
	var stop = _world._features.filter(func(f): return f.kind == "bus_stop")[0]
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(1050, 620)])
	var person = _walker_at(Vector2(260, 620))
	person.wish = "playground"
	var walks = _world._walks
	_world._walkways.paths.append(PackedVector2Array([person.global_position, person.global_position + Vector2(200, 0)]))
	_world._walkways.refresh()
	var id: int = person.get_instance_id()
	_walk_clock(walks, 4.0)
	_check(int(walks._fail_count.get(id, 0)) == 1, "Playground figure fails once and enters backoff")
	var bystander := Main.Cargo.new()
	bystander.character_kind = "person"
	stop.add_child(bystander)
	bystander.place(stop, stop.helper_spots()[0], false)
	_world._cargo.append(bystander)
	_check(_world._helpers.free_spot(stop) != null, "Bus stop remains partially empty with a passenger present")
	var retry_before := float(walks._retry.get(id, 0.0))
	_walk_clock(walks, 0.5)
	_check(int(walks._fail_count.get(id, 0)) == 1 and is_equal_approx(float(walks._retry.get(id, 0.0)), retry_before - 0.5), "A passenger arriving at a partially-empty bus stop does not reset backoff")
	retry_before = float(walks._retry.get(id, 0.0))
	bystander.place(_world._cargo_layer, _world._cargo_layer.to_local(Vector2(520, 120)), false)
	_walk_clock(walks, 0.5)
	_check(int(walks._fail_count.get(id, 0)) == 1 and is_equal_approx(float(walks._retry.get(id, 0.0)), retry_before - 0.5), "A passenger leaving a partially-empty bus stop does not reset backoff")

	# Full station platform freeing a spot wakes a backed-off trip figure.
	await _fresh()
	_world._traffic.set_process(false)
	_world._walks.set_process(false)
	walks = _world._walks
	_tool(Action.TRACK)
	_stroke([Vector2(200, 480), Vector2(1000, 480)])
	_tool(Action.STATION)
	_stroke([Vector2(360, 380)])
	_tool(Action.STATION)
	_stroke([Vector2(760, 380)])
	var dest_station = _world._stations[1]
	dest_station.flag = 1
	var fillers: Array = []
	while true:
		var free_pt = _world._helpers.free_spot(dest_station)
		if free_pt == null or fillers.size() >= 64: break
		var filler := Main.Cargo.new()
		filler.character_kind = "person"
		dest_station.add_child(filler)
		filler.place(dest_station, free_pt, false)
		_world._cargo.append(filler)
		fillers.append(filler)
	_check(_world._helpers.free_spot(dest_station) == null, "Target station platform is completely full")
	var tripper = _walker_at(Vector2(360, 560))
	tripper.wish = "trip1"
	tripper.trip_to = dest_station
	_world._walkways.paths.append(PackedVector2Array([tripper.global_position, dest_station.to_global(dest_station.helper_spots()[0])]))
	_world._walkways.refresh()
	var tid: int = tripper.get_instance_id()
	_walk_clock(walks, 8.5)
	_check(int(walks._fail_count.get(tid, 0)) == 1 and float(walks._retry.get(tid, 0.0)) > 0.0, "Trip figure fails once while target station is full")
	var removed = fillers.pop_back()
	removed.place(_world._cargo_layer, _world._cargo_layer.to_local(Vector2(900, 560)), false)
	_check(_world._helpers.free_spot(dest_station) != null, "Freeing one occupant makes a spot available on the station platform")
	_walk_clock(walks, 0.5)
	_check(walks._walkers.has(tripper) and int(walks._fail_count.get(tid, 0)) == 0, "Freeing a spot on a full station platform wakes the backed-off trip figure at once")


## What yard fences do to the footpaths is kept between searches: every edit that
## changes it must show in the next one.
func _fences_follow_edits() -> void:
	await _fresh()
	_world._walks.set_process(false)
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var yard = _world._features[0]
	var across := PackedVector2Array([Vector2(200, 350), Vector2(1000, 350)])
	_world._walkways.paths.append(across)
	_world._walkways.paths.append(PackedVector2Array([Vector2(600, 700), Vector2(600, 400)]))
	_world._walkways.refresh()
	var joined := func(a: Vector2, b: Vector2) -> bool:
		var kept: Dictionary = _world._walks._fences()
		var fresh := Main.FigureWalks.new()
		fresh.world = _world
		var rebuilt: Dictionary = fresh._fences()
		_check(kept.blocked == rebuilt.blocked and kept.areas == rebuilt.areas, "The kept fence areas match the world as it stands")
		fresh.free()
		return kept.areas[_world._walkways.nearest_node(a, 20.0)] == kept.areas[_world._walkways.nearest_node(b, 20.0)]
	var west := Vector2(200, 350)
	var east := Vector2(1000, 350)
	var south := Vector2(600, 700)
	var inside := Vector2(600, 400)
	_check(not joined.call(west, east) and joined.call(south, inside), "A garden fence cuts the footpath across it, not the one through its gate")
	yard.rotation = PI / 2
	_check(not joined.call(south, inside), "Turning the garden puts its fence across the footpath to the old gate")
	yard.rotation = 0.0
	yard.position.y += 900.0
	_check(joined.call(west, east), "Moving the garden away frees the footpath")
	yard.position.y -= 900.0
	_check(not joined.call(west, east), "Moving it back cuts the footpath again")
	_world._walkways.paths.append(PackedVector2Array([Vector2(210, 350), Vector2(210, 750), Vector2(990, 750), Vector2(990, 350)]))
	_world._walkways.refresh()
	_check(joined.call(west, east), "A new footpath around the garden joins both sides")
	_world._walkways.paths.pop_back()
	_world._walkways.refresh()
	_check(not joined.call(west, east), "Without it the sides are apart again")
	_world._undo_last_track()
	_check(yard not in _world._features, "Undo takes the garden away")
	if _world._walkways.paths.is_empty(): _world._walkways.replace([across])
	_check(joined.call(west, east), "Without the garden the footpath is whole")
	_world._redo_last_action()
	_check(_world._features.size() == 1, "Redo puts the garden back")
	if _world._walkways.paths.is_empty(): _world._walkways.replace([across])
	_check(not joined.call(west, east), "The garden put back cuts the footpath again")


## Non-vacuous I2 regression: a nested planning call for figure B (different
## parent, reach and obstacle exclusion) inside figure A's active session
## keeps figure A's approach cache isolated and yields exact results for both.
func _session_isolation() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._walks.set_process(false)
	_stroke([Vector2(200, 400), Vector2(1000, 400)])
	_tool(Action.STATION)
	_stroke([Vector2(500, 300)])
	var station = _world._stations[0]
	var spot_local: Vector2 = station.helper_spots()[0]
	var fig_a := Main.Cargo.new()
	fig_a.character_kind = "person"
	station.add_child(fig_a)
	fig_a.place(station, spot_local, false)
	_world._cargo.append(fig_a)
	var fig_b = _walker_at(fig_a.global_position)
	var target: Vector2 = fig_a.global_position + Vector2(96, 0)
	_check(station.bounds_rect().has_point(station.to_local(target)) or fig_a.global_position.distance_to(target) > 48.0, "Probe point lies beyond REACH_START within platform reach")
	var walks = _world._walks
	walks._begin_session_for(fig_a.get_instance_id())
	var a_approaches: Dictionary = walks._session["approaches"]
	var a_clear: bool = walks._cached_approach(fig_a.global_position, target, fig_a, a_approaches, null)
	_check(a_clear, "Figure A on the station platform clears the platform-reach approach")
	var a_snapshot: Dictionary = a_approaches.duplicate(true)
	var a_size := a_approaches.size()
	# Add a playground and footpath so nested plan_transit()/start() for figure B
	# genuinely execute route/approach checks and populate B's own cache.
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 120)])
	var park = _world._features.filter(func(f): return f.kind == "playground")[0]
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	var b_start: Vector2 = fig_a.global_position + Vector2(0, -130)
	_world._walkways.paths.append(PackedVector2Array([b_start, Vector2(b_start.x, gate.y), gate]))
	_world._walkways.refresh()
	# Nested session for figure B at the same coordinates, standing on cargo_layer.
	walks._begin_session_for(fig_b.get_instance_id())
	var b_approaches: Dictionary = walks._session["approaches"]
	_check(b_approaches.is_empty(), "Nested session for figure B starts with an empty approach cache")
	var b_clear: bool = walks._cached_approach(fig_a.global_position, target, fig_b, b_approaches, null)
	_check(not b_clear, "Figure B on the cargo layer is blocked across the station at the same coordinates")
	walks._end_session_for(fig_b.get_instance_id())
	# Move figure B onto open grass by the footpath with a live wish and run
	# nested plan_transit()/start() so B populates its own session cache.
	fig_b.place(_world._cargo_layer, _world._cargo_layer.to_local(b_start), false)
	fig_b.wish = "playground"
	walks.plan_transit(fig_b, "playground")
	var b_started: bool = walks.start(fig_b)
	_check(b_started and walks._walkers.has(fig_b), "Nested start() for figure B genuinely runs and sets off along the footpath")
	_check(int(walks._session.get("item_id", 0)) == fig_a.get_instance_id(), "Figure A's active session is restored after nested calls for figure B")
	_check(walks._session["approaches"].size() == a_size and walks._session["approaches"] == a_snapshot, "Figure A's approach cache size and entries are completely unchanged")
	_check(walks._cached_approach(fig_a.global_position, target, fig_a, walks._session["approaches"], null), "Figure A's cached clear verdict stays isolated and intact")
	walks._end_session_for(fig_a.get_instance_id())
	_check(walks._session.is_empty(), "Session stack is clean after closing figure A's session")


## A temporarily full transfer platform must not make `plan_transit` drop a
## figure's `journey_wish`: the figure keeps its `walk_hub` goal until a spot
## opens up on that transfer station.
func _full_transfer_preserves_journey() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._walks.set_process(false)
	_tool(Action.TRACK)
	_stroke([Vector2(180, 180), Vector2(720, 180)])
	_tool(Action.STATION)
	_stroke([Vector2(280, 100)])
	_tool(Action.STATION)
	_stroke([Vector2(620, 100)])
	_tool(Action.TRAIN)
	_stroke([Vector2(240, 180)])
	_world._trains[0].set_process(false)
	_tool(Action.TRACK)
	_stroke([Vector2(200, 420), Vector2(1150, 420)])
	_tool(Action.STATION)
	_stroke([Vector2(360, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(880, 320)])
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 420)])
	_world._trains[1].set_process(false)
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(880, 600)])
	var upper_a = _world._stations[0]
	var upper_b = _world._stations[1]
	var station_a = _world._stations[2]
	var station_b = _world._stations[3]
	# Split into two independent lines so the only way from upper_a to the
	# playground is walking to station_a and riding to station_b.
	_world._trains[0]._stations = [upper_a, upper_b]
	_world._trains[1]._stations = [station_a, station_b]
	var park = _world._features.filter(func(f): return f.kind == "playground")[0]
	var u_pt: Vector2 = upper_a.to_global(upper_a.helper_spots()[0])
	var st_a_pt: Vector2 = station_a.to_global(station_a.helper_spots()[0])
	var st_b_pt: Vector2 = station_b.to_global(station_b.helper_spots()[0])
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([u_pt, st_a_pt]))
	_world._walkways.paths.append(PackedVector2Array([st_b_pt + Vector2(0, 20), Vector2(park.global_position.x + 210, st_b_pt.y + 40), Vector2(park.global_position.x + 210, gate.y + 10), gate]))
	_world._walkways.refresh()
	# Fill every spot on the transfer station so `_hub_walk_spot` returns empty.
	var fillers: Array = []
	while true:
		var free_pt = _world._helpers.free_spot(station_a)
		if free_pt == null or fillers.size() >= 64: break
		var filler := Main.Cargo.new()
		filler.character_kind = "person"
		station_a.add_child(filler)
		filler.place(station_a, free_pt, false)
		_world._cargo.append(filler)
		fillers.append(filler)
	_check(_world._helpers.free_spot(station_a) == null, "Transfer station platform is completely full")
	var person := Main.Cargo.new()
	person.character_kind = "person"
	upper_a.add_child(person)
	person.place(upper_a, upper_a.helper_spots()[0], false)
	person.journey_wish = "playground"
	person.arrived = false
	_world._cargo.append(person)
	var walks = _world._walks
	var plan: Dictionary = walks.plan_transit(person, "playground")
	_check(plan.get("action", "") == "walk_hub" and plan.get("hub") == station_a, "plan_transit still returns walk_hub through a full transfer station")
	var wished: String = _world._journey_wish_for(person, ["playground"], [], "trip")
	_check(wished == "playground" and person.journey_wish == "playground", "_journey_wish_for keeps journey_wish while the transfer station is full")
	person.journey_wish = ""
	var plan_fresh: Dictionary = walks.plan_transit(person, "playground")
	_check(plan_fresh.get("action", "") == "walk_hub" and plan_fresh.get("hub") == station_a, "plan_transit without an active journey_wish still routes through a full transfer station")


## A figure that arrived at a hub mid-journey (the arrived flag is also set
## on intermediate hubs) may still ride on from there: the rule against
## riding straight back after arriving applies only without a journey goal.
func _transit_interchange() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._walks.set_process(false)
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(400, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(850, 320)])
	var first = _world._stations[0]
	var second = _world._stations[1]
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	_world._trains[0].set_process(false)
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(850, 600)])
	var park = _world._features.filter(func(f): return f.kind == "playground")[0]
	var spot: Vector2 = second.to_global(_world._helpers.free_spot(second))
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([spot + Vector2(0, 20), (spot + gate) * 0.5 + Vector2(0, 60), gate]))
	_world._walkways.refresh()
	_world._refresh_wishes()
	var people: Array = first.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	var person = people[0]
	var walks = _world._walks
	person.arrived = true
	person.journey_wish = "playground"
	var plan: Dictionary = walks.plan_transit(person, "playground")
	_check(plan.get("action", "") == "ride", "A mid-journey interchange rides on from the arrival station")
	person.journey_wish = ""
	plan = walks.plan_transit(person, "playground")
	_check(plan.get("action", "") != "ride", "Without a journey goal an arrived figure does not ride straight back")


func _walker_at(at: Vector2):
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(at), false)
	_world._cargo.append(person)
	return person


## Samples the figure's ground position while it walks, until `done` or the limit.
func _walk_samples(person, done: Callable, limit := 400) -> Array:
	var samples: Array = [person.global_position]
	for i in limit:
		Support.advance_animations(self, 0.1)
		samples.append(person.global_position)
		if done.call(): break
	return samples


## Whether the walked segments between `samples` ever meet fence piece `c`-`d`,
## including a collinear run along the fence.
func _fence_crossed(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	if Geometry2D.segment_intersects_segment(a, b, c, d) != null: return true
	var axis := d - c
	var span := axis.length_squared()
	if span < 0.000001: return false
	var length := sqrt(span)
	if absf(axis.cross(a - c)) / length > 0.01 or absf(axis.cross(b - c)) / length > 0.01: return false
	var t0 := (a - c).dot(axis) / span
	var t1 := (b - c).dot(axis) / span
	return minf(1.0, maxf(t0, t1)) - maxf(0.0, minf(t0, t1)) > 0.001


## Whether segment `a`-`b` enters `rect` (touching its border counts).
func _rect_crossed(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	if rect.has_point(a) or rect.has_point(b): return true
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for e in corners.size():
		if _fence_crossed(a, b, corners[e], corners[(e + 1) % corners.size()]): return true
	return false


## Whether every crossing of the yard fence in `samples` happens through the
## gate opening, checked against the fence pieces themselves (and, for a garden,
## the gate post bodies on its front line).
func _yard_crossings_at_gate(yard, samples: Array) -> bool:
	var fence: Array = yard.Art.FENCE
	for i in range(1, samples.size()):
		var a: Vector2 = yard.to_local(samples[i - 1])
		var b: Vector2 = yard.to_local(samples[i])
		for e in fence.size() - 1:
			if _fence_crossed(a, b, fence[e], fence[e + 1]): return false
		if yard.kind == "garden":
			for post in [Rect2(27.5, 101.5, 5, 5), Rect2(-32.5, 101.5, 5, 5)]:
				if _rect_crossed(a, b, post): return false
	return true


func _passed_near(point: Vector2, samples: Array, reach: float) -> bool:
	for at in samples:
		if (at as Vector2).distance_to(point) <= reach: return true
	return false


## A figure walking to or from a garden or playground must use the entrance in
## the front fence, never cut across the fence from the nearest footpath point.
func _yard_entrance_walks() -> void:
	# Arrival along a footpath in front of the yard, also turned: the figure goes
	# to the gate first and only then to its place inside.
	var cases := [
		["garden", 0.0, Vector2(-300, 170), Vector2(-320, 170), Vector2(280, 170), "garden"],
		["playground", PI, Vector2(-300, -150), Vector2(-320, -150), Vector2(280, -150), "playground"],
		["playground", PI / 2.0, Vector2(-200, -100), Vector2(-200, -170), Vector2(-200, 190), "playground"],
	]
	for entry in cases:
		var kind: String = entry[0]
		await _fresh()
		_tool(Action.GARDEN if kind == "garden" else Action.PLAYGROUND)
		_stroke([Vector2(600, 350)])
		var yard = _world._features.filter(func(feature): return feature.kind == kind)[0]
		if float(entry[1]) != 0.0:
			yard.rotation = float(entry[1])
			yard.refresh()
		var origin: Vector2 = yard.position
		_world._walkways.paths.append(PackedVector2Array([origin + entry[3], origin + entry[4]]))
		_world._walkways.refresh()
		var gate: Vector2 = yard.to_global(Vector2(0, 104.0 if kind == "garden" else 115.0))
		var person = _walker_at(origin + entry[2])
		person.set_wish(entry[5])
		var walks = _world._walks
		walks.set_process(false)
		_check(walks.start(person), "A figure sets off along the footpath to the %s entrance" % kind)
		var samples := _walk_samples(person, func() -> bool: return person.get_parent() == yard)
		_check(person.get_parent() == yard, "The figure reaches the %s" % kind)
		_check(_passed_near(gate, samples, 20.0), "The figure walks through the %s entrance" % kind)
		_check(_yard_crossings_at_gate(yard, samples), "The figure never crosses the %s fence away from the entrance" % kind)
	# A footpath that only passes behind the garden never sends the figure through its back fence.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var garden = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.paths.append(PackedVector2Array([garden.position + Vector2(-320, -120), garden.position + Vector2(280, -120)]))
	_world._walkways.refresh()
	var behind = _walker_at(garden.position + Vector2(-300, -120))
	behind.set_wish("garden")
	_world._walks.set_process(false)
	_check(not _world._walks.start(behind) and not behind.is_moving() and behind.get_parent() == _world._cargo_layer, "A footpath behind the garden does not send the figure through the back fence")
	# Leaving: a footpath behind the yard is no way out; the figure stays inside.
	for kind2 in ["garden", "playground"]:
		await _fresh()
		_tool(Action.COTTAGE)
		_stroke([Vector2(220, 520)])
		_tool(Action.GARDEN if kind2 == "garden" else Action.PLAYGROUND)
		_stroke([Vector2(600, 350)])
		var house = _world._features.filter(func(feature): return feature.is_house())[0]
		var yard2 = _world._features.filter(func(feature): return feature.kind == kind2)[0]
		var door: Vector2 = house.door_global()
		_world._walkways.paths.append(PackedVector2Array([yard2.position + Vector2(20, -170), yard2.position + Vector2(-150, -140), door + Vector2(0, 40)]))
		_world._walkways.refresh()
		var insider = _walker_at(yard2.position + Vector2(0, 40))
		insider.place(yard2, yard2.to_local(yard2.position + Vector2(0, 40)), false)
		insider.home = house
		insider.set_wish("house")
		_world._walks.set_process(false)
		_check(not _world._walks.start(insider) and insider.get_parent() == yard2 and not insider.is_moving(), "A figure inside the %s does not leave through its back fence" % kind2)
	# Leaving through the entrance when the footpath runs in front of the yard.
	await _fresh()
	_tool(Action.COTTAGE)
	_stroke([Vector2(220, 520)])
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var home = _world._features.filter(func(feature): return feature.is_house())[0]
	var plot = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	var home_door: Vector2 = home.door_global()
	_world._walkways.paths.append(PackedVector2Array([plot.position + Vector2(0, 120), Vector2(450, 540), home_door + Vector2(0, 40)]))
	_world._walkways.refresh()
	var leaver = _walker_at(plot.position + Vector2(0, 40))
	leaver.place(plot, plot.to_local(plot.position + Vector2(0, 40)), false)
	leaver.home = home
	leaver.set_wish("house")
	_world._walks.set_process(false)
	_check(_world._walks.start(leaver), "A figure inside the garden sets off home along the front footpath")
	var exit_samples := _walk_samples(leaver, func() -> bool: return leaver.inside())
	_check(leaver.inside() and leaver.get_parent() == home, "The figure leaves the garden and goes inside its house")
	_check(_yard_crossings_at_gate(plot, exit_samples), "The figure leaves the garden through its entrance, not the fence")
	# Erasing the footpath under a figure walking to the garden stops it outside.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var target = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.paths.append(PackedVector2Array([target.position + Vector2(-320, 170), target.position + Vector2(280, 170)]))
	_world._walkways.refresh()
	var walker = _walker_at(target.position + Vector2(-300, 170))
	walker.set_wish("garden")
	_world._walks.set_process(false)
	_check(_world._walks.start(walker), "The figure sets off to the garden before the path is erased")
	Support.advance_animations(self, 1.0)
	_world._walkways.replace([])
	_world._walks.reroute_all()
	Support.settle_animations(self)
	_check(not walker.is_moving() and walker.get_parent() == _world._cargo_layer, "Erasing the footpath stops the figure outside the garden")
	# A figure already inside moves to another place inside without going out.
	var mover = _walker_at(target.position + Vector2(-300, 170))
	target.attach(mover, "bench")
	_check(_world.request_figure_move(mover.get_instance_id(), target.get_instance_id(), "bed_a") and mover.get_parent() == target and mover.play_slot == "bed_a", "A figure inside the garden moves to another place inside")
	# A footpath drawn through the side fence does not lead through it: with no
	# other way in, the figure stays outside.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var fenced = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.paths.append(PackedVector2Array([fenced.position + Vector2(-320, 0), fenced.position + Vector2(280, 0)]))
	_world._walkways.refresh()
	var through = _walker_at(fenced.position + Vector2(-300, 0))
	through.set_wish("garden")
	_world._walks.set_process(false)
	_check(not _world._walks.start(through) and not through.is_moving() and through.get_parent() == _world._cargo_layer, "A footpath drawn through the garden fence does not send the figure through it")
	# Leaving from inside, off the gate axis, to a path past the gate: the figure
	# goes out through the gate opening.
	await _fresh()
	_tool(Action.COTTAGE)
	_stroke([Vector2(220, 520)])
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var home2 = _world._features.filter(func(feature): return feature.is_house())[0]
	var plot2 = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	var door2: Vector2 = home2.door_global()
	_world._walkways.paths.append(PackedVector2Array([plot2.position + Vector2(360, 170), plot2.position + Vector2(160, 170), Vector2(450, 540), door2 + Vector2(0, 40)]))
	_world._walkways.refresh()
	var leaver2 = _walker_at(plot2.position + Vector2(0, 40))
	leaver2.place(plot2, plot2.to_local(plot2.position + Vector2(0, 40)), false)
	leaver2.home = home2
	leaver2.set_wish("house")
	_world._walks.set_process(false)
	_check(_world._walks.start(leaver2), "A figure inside the garden sets off home via the gate to the offset path")
	var out_samples := _walk_samples(leaver2, func() -> bool: return leaver2.inside())
	_check(leaver2.inside() and leaver2.get_parent() == home2, "The figure leaves through the gate and goes inside its house")
	_check(_passed_near(plot2.to_global(Vector2(0, 104.0)), out_samples, 30.0), "The figure leaves the garden through its gate")
	_check(_yard_crossings_at_gate(plot2, out_samples), "The figure does not leave the garden through its fence")
	# The same arrival at 45 degrees: the gate faces the diagonal.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var tilted = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	tilted.rotation = PI / 4.0
	tilted.refresh()
	var tilt_gate: Vector2 = tilted.to_global(Vector2(0, 104.0))
	var tilt_front: Vector2 = (tilt_gate - tilted.position).normalized()
	var tilt_side: Vector2 = tilt_front.orthogonal()
	_world._walkways.paths.append(PackedVector2Array([tilt_gate + tilt_front * 90.0 - tilt_side * 300.0, tilt_gate + tilt_front * 90.0 + tilt_side * 300.0]))
	_world._walkways.refresh()
	var diag = _walker_at(tilt_gate + tilt_front * 90.0 - tilt_side * 280.0)
	diag.set_wish("garden")
	_world._walks.set_process(false)
	_check(_world._walks.start(diag), "A figure sets off along the diagonal front path")
	var diag_samples := _walk_samples(diag, func() -> bool: return diag.get_parent() == tilted)
	_check(diag.get_parent() == tilted, "The figure reaches the tilted garden")
	_check(_passed_near(tilt_gate, diag_samples, 20.0), "The figure walks through the tilted garden gate")
	_check(_yard_crossings_at_gate(tilted, diag_samples), "The figure does not cross the tilted fence")
	# A figure standing inside the garden in the cargo layer (as after a halted
	# walk) goes straight to its place inside, without going out and back in.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var inner = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.paths.append(PackedVector2Array([inner.position + Vector2(-320, 170), inner.position + Vector2(280, 170)]))
	_world._walkways.refresh()
	var inside_fig = _walker_at(inner.position + Vector2(0, 40))
	inside_fig.set_wish("garden")
	_world._walks.set_process(false)
	_check(_world._walks.start(inside_fig), "A figure inside the garden sets off to a place inside")
	var inside_samples := _walk_samples(inside_fig, func() -> bool: return inside_fig.get_parent() == inner)
	_check(inside_fig.get_parent() == inner and not inside_fig.play_slot.is_empty(), "The figure reaches its place inside the garden")
	var stayed_inside := true
	for at in inside_samples:
		if not Geometry2D.is_point_in_polygon(inner.to_local(at), PackedVector2Array(inner.Art.FENCE)): stayed_inside = false
	_check(stayed_inside, "The figure never leaves the garden on its way to the place inside")
	# The garden is carried elsewhere mid-walk: the figure is sent anew to its
	# new gate instead of following stale points.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var carried = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.paths.append(PackedVector2Array([carried.position + Vector2(-320, 170), carried.position + Vector2(280, 170)]))
	_world._walkways.refresh()
	var mover2 = _walker_at(carried.position + Vector2(-300, 170))
	mover2.set_wish("garden")
	_world._walks.set_process(false)
	_check(_world._walks.start(mover2), "The figure sets off to the garden before it is carried away")
	Support.advance_animations(self, 1.5)
	_stroke([carried.to_global(Vector2(-105, 59)), carried.to_global(Vector2(-105, 59)) + Vector2(180, -60)])
	Support.settle_animations(self)
	_check(carried.position.distance_to(Vector2(780, 290)) < 0.01, "The garden really moved under the walking figure")
	var moved_gate: Vector2 = carried.to_global(Vector2(0, 104.0))
	var carried_samples := _walk_samples(mover2, func() -> bool: return mover2.get_parent() == carried)
	_check(mover2.get_parent() == carried and not mover2.play_slot.is_empty(), "The figure reaches the carried garden at its new place")
	_check(_passed_near(moved_gate, carried_samples, 25.0), "The figure walks through the new gate after the move")
	_check(_yard_crossings_at_gate(carried, carried_samples), "The figure does not cross the moved fence")
	# The garden is turned mid-walk: the figure is sent anew through the turned gate.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var rotated = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.paths.append(PackedVector2Array([rotated.position + Vector2(-320, 170), rotated.position + Vector2(280, 170)]))
	_world._walkways.refresh()
	var turner = _walker_at(rotated.position + Vector2(-300, 170))
	turner.set_wish("garden")
	_world._walks.set_process(false)
	_check(_world._walks.start(turner), "The figure sets off to the garden before it is turned")
	Support.advance_animations(self, 1.0)
	_world._house_rotation.select_house(rotated)
	_stroke([_world._house_rotation.handle_position()])
	Support.settle_animations(self)
	_check(is_equal_approx(rotated.rotation, PI / 4.0), "The garden really turned under the walking figure")
	var turned_gate: Vector2 = rotated.to_global(Vector2(0, 104.0))
	var turned_samples := _walk_samples(turner, func() -> bool: return turner.get_parent() == rotated)
	_check(turner.get_parent() == rotated and not turner.play_slot.is_empty(), "The figure reaches the turned garden")
	_check(_passed_near(turned_gate, turned_samples, 25.0), "The figure walks through the turned gate")
	_check(_yard_crossings_at_gate(rotated, turned_samples), "The figure does not cross the turned fence")
	# The garden is deleted mid-walk: the figure stops where it stands.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var doomed = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.paths.append(PackedVector2Array([doomed.position + Vector2(-320, 170), doomed.position + Vector2(280, 170)]))
	_world._walkways.refresh()
	var walker2 = _walker_at(doomed.position + Vector2(-300, 170))
	walker2.set_wish("garden")
	_world._walks.set_process(false)
	_check(_world._walks.start(walker2), "The figure sets off to the garden before it is deleted")
	Support.advance_animations(self, 1.0)
	var bin: Vector2 = _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_stroke([doomed.to_global(Vector2(-105, -60)), bin])
	Support.settle_animations(self)
	_check(not walker2.is_moving() and walker2.get_parent() == _world._cargo_layer and walker2.walk_goal.is_empty(), "Deleting the garden stops the walking figure where it stands")
	# The nearest goal nodes sit behind the fence-filtered edges of the through-fence
	# path: the search falls back to the front path and the figure still arrives.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var stranded = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.paths.append(PackedVector2Array([stranded.position + Vector2(-360, 0), stranded.position + Vector2(100, 0)]))
	_world._walkways.paths.append(PackedVector2Array([stranded.position + Vector2(-360, 170), stranded.position + Vector2(280, 170)]))
	_world._walkways.refresh()
	var fallback = _walker_at(stranded.position + Vector2(-320, 0))
	fallback.set_wish("garden")
	_world._walks.set_process(false)

	_check(_world._walks.start(fallback), "The figure sets off via the front path when the through-fence path is stranded")
	var fallback_samples := _walk_samples(fallback, func() -> bool: return fallback.get_parent() == stranded)
	_check(fallback.get_parent() == stranded, "The figure reaches the garden via the front path")
	_check(_passed_near(stranded.to_global(Vector2(0, 104.0)), fallback_samples, 25.0), "The figure walks through the gate on the fallback route")
	_check(_yard_crossings_at_gate(stranded, fallback_samples), "The figure does not cross the fence on the fallback route")
	# The garden is carried away while the figure is leaving it for home: the
	# leaving walk is replanned through the moved gate.
	await _fresh()
	_tool(Action.COTTAGE)
	_stroke([Vector2(220, 520)])
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var home3 = _world._features.filter(func(feature): return feature.is_house())[0]
	var plot3 = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	var door3: Vector2 = home3.door_global()
	var gate3: Vector2 = plot3.to_global(Vector2(0, 104.0))
	_world._walkways.paths.append(PackedVector2Array([plot3.position + Vector2(0, 40), gate3, gate3 + Vector2(-260, 140), Vector2(450, 540), door3 + Vector2(0, 40)]))
	_world._walkways.refresh()
	var leaver3 = _walker_at(plot3.position + Vector2(0, 40))
	leaver3.place(plot3, Vector2(0, 40), false)
	leaver3.home = home3
	leaver3.set_wish("house")
	_world._walks.set_process(false)
	_check(_world._walks.start(leaver3), "The figure sets off home from the garden before it is carried away")
	Support.advance_animations(self, 1.0)
	# Carried only a little: the moved fence must not cross the footpath the
	# figure leaves by (that placement is now refused), so its gate stays on
	# the leaving walk's line and the figure still exits through it.
	_stroke([plot3.to_global(Vector2(-105, 59)), plot3.to_global(Vector2(-105, 59)) + Vector2(-30, 10)])
	Support.settle_animations(self)
	_check(plot3.position.distance_to(Vector2(570, 360)) < 0.01, "The garden really moved under the leaving figure")
	var new_gate3: Vector2 = plot3.to_global(Vector2(0, 104.0))
	var leaving_samples := _walk_samples(leaver3, func() -> bool: return leaver3.inside())
	_check(leaver3.inside() and leaver3.get_parent() == home3, "The figure leaves through the moved gate and goes inside its house")
	_check(_passed_near(new_gate3, leaving_samples, 25.0), "The figure leaves through the moved gate")
	_check(_yard_crossings_at_gate(plot3, leaving_samples), "The figure does not cross the moved fence on its way out")
	# A station deleted under a figure walking to its platform: the figure stops.
	await _fresh()
	_stroke([Vector2(200, 300), Vector2(1100, 300)])
	_tool(Action.STATION)
	_stroke([Vector2(380, 200)])
	var stop = _world._station
	var platform_local: Vector2 = stop.helper_spots()[0]
	var platform_spot := {"feature": stop.get_instance_id(), "slot": "platform", "point": stop.to_global(platform_local), "dest": stop, "local": platform_local, "free": true}
	var arriving = _walker_at(Vector2(680, 248))
	_world._walkways.paths.append(PackedVector2Array([Vector2(680, 248), Vector2(380, 200)]))
	_world._walkways.refresh()
	var platform_route: PackedVector2Array = _world._walkways.route(arriving.global_position, platform_spot.point, 240.0, 140.0)
	_check(not platform_route.is_empty(), "A route to the station platform exists")
	_world._walks.set_process(false)
	_world._walks._set_off(arriving, platform_spot, platform_route)
	_check(arriving.is_moving(), "The figure walks to the station platform")
	Support.advance_animations(self, 1.0)
	var bin2: Vector2 = _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_stroke([Vector2(380, 200), bin2])
	Support.settle_animations(self)
	_check(not arriving.is_moving() and arriving.get_parent() == _world._cargo_layer and arriving.walk_goal.is_empty(), "Deleting the station stops the figure walking to it")
	# One footpath component whose nearest goal node is stranded behind filtered
	# fence edges: the search falls back to a farther reachable goal node.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var looped = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.paths.append(PackedVector2Array([Vector2(600, 700), Vector2(600, 454), Vector2(500, 350), Vector2(300, 350), Vector2(600, 200), Vector2(642, 320)]))
	_world._walkways.refresh()
	var looper = _walker_at(Vector2(600, 700))
	var tree_pt: Vector2 = looped.to_global(looped.Art.project(looped.Art.slot_pose("tree_b")))
	var found: PackedVector2Array = _world._walkways.route(looper.global_position, tree_pt, 240.0, 150.0, Callable(), Callable(_world._walks, "_goal_link_clear").bind(tree_pt, looper, {}, looped), _world._walks._fences())
	_check(not found.is_empty(), "The search falls back to a farther reachable goal node in the same component")
	var found_samples: Array = Array(found)
	found_samples.append(tree_pt)
	_check(_passed_near(looped.to_global(Vector2(0, 104.0)), found_samples, 20.0), "The fallback route passes through the gate")
	_check(_yard_crossings_at_gate(looped, found_samples), "The fallback route does not cross the fence")
	# Drawing: a footpath across the side fence is refused with a notice (the
	# walk graph would silently sever it), one through the gate is laid.
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	_tool(Action.WALKWAY)
	_stroke([Vector2(350, 350), Vector2(600, 350)])
	_check(_world._walkways.paths.is_empty() and _world._toolbar._play_notice.text.contains("plot"), "A footpath drawn across the side fence is refused with a notice")
	_stroke([Vector2(600, 520), Vector2(600, 350)])
	_check(_world._walkways.paths.size() == 1, "A footpath drawn through the gate into the yard is laid")
	# Free placement: a yard whose fence would cross an existing footpath is
	# refused, through the gate is not; turning a placed yard across a footpath
	# is refused too. The through-fence footpath here is appended directly,
	# like an older saved world the runtime invariant still protects.
	await _fresh()
	_world._walkways.replace([PackedVector2Array([Vector2(300, 350), Vector2(900, 350)])])
	var probe := Main.Garden.new()
	probe.world = _world
	probe.position = Vector2(600, 350)
	_world.add_child(probe)
	_check(not probe.can_place(), "A garden whose fence crosses a footpath cannot be placed there")
	_world._walkways.replace([PackedVector2Array([Vector2(600, 620), Vector2(600, 350)])])
	_check(probe.can_place(), "A garden a footpath enters through its gate can be placed there")
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var placed_yard = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.paths.append(PackedVector2Array([Vector2(600, 620), Vector2(600, 350)]))
	_world._walkways.refresh()
	_check(placed_yard.can_place(), "A placed garden with a footpath through its gate stands valid")
	placed_yard.rotation = PI / 2.0
	_check(not placed_yard.can_place(), "Turning a garden so its fence crosses a footpath is refused")
	# Turning sheds no footpath, so none is skipped: a footpath along the new
	# front fence is refused even though it starts right at the new gate
	# (where a laying stem of the turned yard would start).
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(600, 350)])
	var turned_yard = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	turned_yard.rotation = PI / 4.0
	_world._walkways.paths.append(PackedVector2Array([turned_yard.to_global(Vector2(0, 104)), turned_yard.to_global(Vector2(40, 104))]))
	_world._walkways.refresh()
	_check(not turned_yard.can_place(), "Turning a garden across a footpath along its new front fence is refused, even starting at the new gate")
	# The gate posts overhang the fence line: a footpath across a post just
	# past the bucket edge beyond the fence must still be found.
	await _fresh()
	_world._walkways.replace([PackedVector2Array([Vector2(600, 129), Vector2(660, 129)])])
	var post_probe := Main.Garden.new()
	post_probe.world = _world
	post_probe.position = Vector2(600, 23)
	_world.add_child(post_probe)
	_check(not post_probe.can_place(), "A footpath across the overhanging gate post just past a bucket edge is refused")


func _walking_arrival_safety() -> void:
	await _fresh()
	_tool(Action.GARDEN)
	_stroke([Vector2(400, 330)])
	_tool(Action.GARDEN)
	_stroke([Vector2(1050, 500)])
	var gardens: Array = _world._features.filter(func(feature): return feature.kind == "garden")
	if gardens.size() != 2:
		_check(false, "Two gardens are available for arrival checks")
		return
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, Vector2(300, 330), false)
	_world._cargo.append(person)
	person.set_wish("garden")
	var spots: Array = _world.play_spots(person).filter(func(spot): return spot.feature == gardens[0].get_instance_id())
	var occupied := Main.Cargo.new()
	occupied.character_kind = "person"
	_world._cargo_layer.add_child(occupied)
	_world._cargo.append(occupied)
	gardens[0].attach(occupied, spots[0].slot)
	_world._walks._arrive(person, spots[0])
	_check(person.get_parent() == gardens[0], "A figure can take another place in the same garden")
	person.place(_world._cargo_layer, Vector2(300, 330), false)
	person.set_wish("garden")
	for spot in spots.slice(1):
		var occupant := Main.Cargo.new()
		occupant.character_kind = "person"
		_world._cargo_layer.add_child(occupant)
		_world._cargo.append(occupant)
		gardens[0].attach(occupant, spot.slot)
	_world._walks._arrive(person, spots[0])
	Support.settle_animations(self)
	_check(person.get_parent() == _world._cargo_layer and person.global_position.distance_to(Vector2(300, 330)) < 120, "A full garden never moves a figure to a different garden")
	await _fresh()
	_tool(Action.COTTAGE)
	_stroke([Vector2(400, 330)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(1050, 500)])
	var houses: Array = _world._features.filter(func(feature): return feature.is_house())
	if houses.size() != 2:
		_check(false, "Two houses are available for arrival checks")
		return
	person = Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, Vector2(150, 330), false)
	person.home = houses[0]
	person.set_wish("house")
	_world._cargo.append(person)
	_world._walks.set_process(false)
	_world._walkways.replace([PackedVector2Array([person.global_position, houses[0].door_global()])])
	_check(_world._walks.start(person), "A figure sets off towards its own free door")
	var occupant := Main.Cargo.new()
	occupant.character_kind = "person"
	_world._cargo_layer.add_child(occupant)
	_world._cargo.append(occupant)
	houses[0].enter(occupant)
	for i in 100:
		Support.advance_animations(self, 0.5)
		if person.walk_goal.is_empty(): break
	Support.settle_animations(self)
	_check(person.get_parent() == _world._cargo_layer and houses[1].resident() == null and person.global_position.distance_to(houses[0].door_global()) < 50, "A figure blocked at its own door stays there and does not appear in another house")


## Undo of a house that a figure has taken for its home: the figure lets go of it, since the restored state had no home.


## Undo of a house that a figure has taken for its home: the figure lets go of it, since the restored state had no home.
func _undo_home_link() -> void:
	await _fresh()
	_tool(Action.PERSON)
	_stroke([Vector2(900, 600)])
	var person = _world._cargo[-1]
	_tool(Action.COTTAGE)
	_stroke([Vector2(320, 300)])
	var house = _world._features[-1]
	person.global_position = house.exit_global()
	_world._refresh_wishes()
	_check(person.home == house, "A figure at the door of a new house takes it for its home")
	_control_tap(Action.UNDO, true)
	await process_frame
	_check(_world._features.is_empty(), "Undo takes the new house away")
	_check(person.home == null, "After Undo the figure does not keep the house it took for home")


## Reference oracle for _open_places(): the original play_spots()-based
## filtering, kept only here in the test. The production query must return
## the same kinds in the same (_features) order, with and without a pass
## context, including full yards, own-slot relief, undo/redo and reset.
func _expected_open_places(item, places: Array[String], piers: Array) -> Array[String]:
	var open: Array[String] = []
	for spot in _world.play_spots(item, piers):
		if not spot.free or spot.slot == "door": continue
		var feature = instance_from_id(spot.feature)
		if feature == null: continue
		var kind: String = "boat" if feature.kind == "pier" else feature.kind
		if kind not in places or kind in open: continue
		open.append(kind)
	return open


func _wish_open_places_parity() -> void:
	await _fresh()
	# Garden placed before the playground: open kinds follow _features order,
	# not the fixed ["playground", "garden"] order of the places list. The
	# playground is placed last so one Undo below removes exactly it.
	_tool(Action.GARDEN)
	_stroke([Vector2(560, 270)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(300, 400)])
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	var gardens: Array = _world._features.filter(func(feature): return feature.kind == "garden")
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	_check(gardens.size() == 1, "Parity fixture places one garden")
	var garden = gardens[0]
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	_world._cargo.append(person)
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(house.door_global() + Vector2(0, 40)), false)
	var places: Array[String] = ["playground", "garden"]
	var expected := _expected_open_places(person, places, [])
	_check(expected == ["garden", "playground"], "Oracle order follows _features (garden first)")
	_check(_world._open_places(person, places, []) == expected, "Legacy open places without a pass context match the oracle")
	_check(_world._open_places(person, places, [], _world._wish_pass_context()) == expected, "Open places with a pass context match the oracle")
	person.wish_turn = 0
	_world._refresh_wishes()
	_check(person.wish == "garden", "A figure at the door wishes by feature order at turn 0")
	_check(person.home == house, "A figure at the door takes the free house as its home")
	var door_ctx: Dictionary = _world._wish_pass_context()
	_check(_world._house_in_front_of(person, door_ctx["houses"]) == house and _world._house_in_front_of(person) == house, "Precomputed house list matches the live scan at the door")
	var away := Main.Cargo.new()
	away.character_kind = "person"
	_world._cargo_layer.add_child(away)
	_world._cargo.append(away)
	away.place(_world._cargo_layer, Vector2(200, 600), false)
	_check(_world._house_in_front_of(away, door_ctx["houses"]) == null and _world._house_in_front_of(away) == null, "Precomputed house list matches the live scan away from doors")
	# Fill every garden slot: the garden drops out, the playground remains.
	var occupants: Array = []
	for spot in _world.play_spots(person).filter(func(entry): return entry.feature == garden.get_instance_id() and entry.slot != "door"):
		var occ := Main.Cargo.new()
		occ.character_kind = "person"
		_world._cargo_layer.add_child(occ)
		_world._cargo.append(occ)
		garden.attach(occ, spot.slot)
		occupants.append(occ)
	_check(_world._open_places(person, places, []) == ["playground"], "A full garden drops out (legacy query)")
	_check(_world._open_places(person, places, [], _world._wish_pass_context()) == ["playground"], "A full garden drops out (pass context)")
	# The figure never blocks its own slot, but blocks it for everyone else.
	var own_slot: String = occupants[0].play_slot
	occupants[0].place(_world._cargo_layer, Vector2(200, 600), false)
	garden.attach(person, own_slot)
	_check(_world._open_places(person, places, [], _world._wish_pass_context()) == expected, "Own yard slot stays free for its holder (pass context)")
	_check(_world._open_places(person, places, []) == expected, "Own yard slot stays free for its holder (legacy query)")
	var bystander := Main.Cargo.new()
	bystander.character_kind = "person"
	_world._cargo_layer.add_child(bystander)
	_world._cargo.append(bystander)
	bystander.place(_world._cargo_layer, _world._cargo_layer.to_local(house.door_global() + Vector2(0, 40)), false)
	_check(_world._open_places(bystander, places, [], _world._wish_pass_context()) == ["playground"], "A slot held by another figure is not free (pass context)")
	_check(_world._open_places(bystander, places, []) == _expected_open_places(bystander, places, []), "Legacy query matches the oracle for a bystander")
	# Undoing the playground placement closes it; redo brings it back. The
	# probe figures above were created after that placement and are not part
	# of either history snapshot, so each check uses a fresh probe figure.
	_world._undo_last_track()
	_world._refresh_wishes()
	_check(_world._features.filter(func(feature): return feature.kind == "playground").is_empty(), "Undo removes the playground")
	var probe := Main.Cargo.new()
	probe.character_kind = "person"
	_world._cargo_layer.add_child(probe)
	_world._cargo.append(probe)
	probe.place(_world._cargo_layer, Vector2(200, 600), false)
	_check(_world._open_places(probe, places, []) == _expected_open_places(probe, places, []), "After undo the open kinds match the oracle (no playground)")
	_world._redo_last_action()
	_world._refresh_wishes()
	_check(not _world._features.filter(func(feature): return feature.kind == "playground").is_empty(), "Redo brings the playground back")
	var probe2 := Main.Cargo.new()
	probe2.character_kind = "person"
	_world._cargo_layer.add_child(probe2)
	_world._cargo.append(probe2)
	probe2.place(_world._cargo_layer, Vector2(200, 600), false)
	_check(_world._open_places(probe2, places, []) == _expected_open_places(probe2, places, []), "After redo the open kinds match the oracle (playground back)")
	_check("playground" in _world._open_places(probe2, places, []), "The restored playground is open again")
	# The precomputed house list follows moves and rotation (fresh context per
	# pass, to_local exact), and overlapping doors keep _features order.
	var door_house = _world._features.filter(func(feature): return feature.is_house())[0]
	var stand_at_door := func(target) -> void:
		var spot_global: Vector2 = target.to_global(_world._door_area(target).get_center())
		probe2.place(_world._cargo_layer, _world._cargo_layer.to_local(spot_global), false)
	stand_at_door.call(door_house)
	_check(_world._house_in_front_of(probe2, _world._wish_pass_context()["houses"]) == door_house and _world._house_in_front_of(probe2) == door_house, "House list matches the live scan after redo")
	door_house.rotation = PI / 2.0
	stand_at_door.call(door_house)
	_check(_world._house_in_front_of(probe2, _world._wish_pass_context()["houses"]) == door_house and _world._house_in_front_of(probe2) == door_house, "House list matches the live scan for a rotated house")
	door_house.rotation = 0.0
	door_house.position += Vector2(37, 11)
	stand_at_door.call(door_house)
	_check(_world._house_in_front_of(probe2, _world._wish_pass_context()["houses"]) == door_house and _world._house_in_front_of(probe2) == door_house, "House list matches the live scan after moving the house")
	_tool(Action.COTTAGE)
	_stroke([Vector2(300, 700)])
	var second_house = _world._features.filter(func(feature): return feature.is_house())[-1]
	_check(second_house != door_house, "A second house was placed for the overlap check")
	second_house.position = door_house.position + Vector2(10, 0)
	stand_at_door.call(door_house)
	_check(_world._door_area(second_house).has_point(second_house.to_local(probe2.global_position)), "Both door areas contain the figure")
	_check(_world._house_in_front_of(probe2, _world._wish_pass_context()["houses"]) == door_house and _world._house_in_front_of(probe2) == door_house, "Overlapping doors keep _features order in both scans")
	# A fresh world has no features or cargo, and a wish pass stays harmless.
	_world._reset_world()
	_check(_world._features.is_empty() and _world._cargo.is_empty(), "Reset clears features and cargo")
	_world._refresh_wishes()
	var person_valid := is_instance_valid(person)
	_check(not person_valid or _world._open_places(person, places, []) == [], "A wish pass after reset finds no open places")
	# A rebuilt world behaves again: a new playground and figure compare
	# against the oracle, a preview yard never counts, and a slot held by
	# two figures is blocked for both of them.
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	var fresh := Main.Cargo.new()
	fresh.character_kind = "person"
	_world._cargo_layer.add_child(fresh)
	_world._cargo.append(fresh)
	fresh.place(_world._cargo_layer, Vector2(200, 300), false)
	var fresh_places: Array[String] = ["playground"]
	_check(_world._open_places(fresh, fresh_places, []) == ["playground"], "A new playground after reset is open (legacy query)")
	_check(_world._open_places(fresh, fresh_places, [], _world._wish_pass_context()) == ["playground"], "A new playground after reset is open (pass context)")
	_world._refresh_wishes()
	_check(fresh.wish == "playground", "A figure wishes for the new playground after reset")
	var fresh_park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	fresh_park.preview = true
	_check(_world._open_places(fresh, fresh_places, []) == _expected_open_places(fresh, fresh_places, []), "A preview playground matches the oracle (legacy query)")
	_check(_world._open_places(fresh, fresh_places, [], _world._wish_pass_context()) == [], "A preview playground is not open (pass context)")
	fresh_park.preview = false
	var holder := Main.Cargo.new()
	holder.character_kind = "person"
	_world._cargo_layer.add_child(holder)
	_world._cargo.append(holder)
	var twin := Main.Cargo.new()
	twin.character_kind = "person"
	_world._cargo_layer.add_child(twin)
	_world._cargo.append(twin)
	fresh_park.attach(holder, "tower")
	fresh_park.attach(twin, "tower")
	fresh_park.attach(fresh, "swing")
	_check(_world._open_places(holder, fresh_places, [], _world._wish_pass_context()) == ["playground"], "A holder keeps the yard through a differently held slot")
	for slot in fresh_park.Art.SLOTS:
		if slot != "swing" and slot != "tower":
			var filler := Main.Cargo.new()
			filler.character_kind = "person"
			_world._cargo_layer.add_child(filler)
			_world._cargo.append(filler)
			fresh_park.attach(filler, slot)
	_check(_world._open_places(fresh, fresh_places, [], _world._wish_pass_context()) == ["playground"], "The sole holder of the last free slot keeps the yard (pass context)")
	_check(_world._open_places(holder, fresh_places, [], _world._wish_pass_context()) == [], "A doubly held slot blocks even its first holder (pass context)")
	_check(_world._open_places(holder, fresh_places, []) == _expected_open_places(holder, fresh_places, []), "Double occupancy matches the oracle (legacy query)")


func _walk_saved() -> void:
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(300, 400)])
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	var start: Vector2 = house.door_global() + Vector2(0, 40)
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(start), false)
	_world._cargo.append(person)
	_world._refresh_wishes()
	var walks = _world._walks
	walks.set_process(false)
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([start + Vector2(-20, 0), Vector2(start.x + 200, start.y), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	_check(walks.start(person) and person.is_moving() and not person.walk_goal.is_empty(), "A walking figure knows where it goes")
	Support.advance_animations(self, 1.0)
	# Saved halfway: the goal is in the saved world, and the world stays valid.
	var data := Main.WorldStore.capture(_world)
	var records: Array = data.cargo.filter(func(record): return record.has("walk_slot"))
	_check(records.size() == 1 and Main.WorldStore.validate(data), "The goal of a walk is saved")
	var state := Main.HistoryState.capture(_world)
	await _fresh()
	Main.WorldStore.restore(_world, data)
	var again = _world._cargo[0]
	var new_park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	_check(again.is_moving() and again.walk_goal.get("node") == new_park, "After loading the figure sets off again towards the same place")
	for i in 60:
		Support.advance_animations(self, 0.5)
		if not again.play_slot.is_empty(): break
	_check(again.get_parent() == new_park and not again.play_slot.is_empty() and again.walk_goal.is_empty(), "It finishes the walk and starts playing")
	# A figure carried away by hand forgets its goal.
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	walker.walk_goal = {"node": park, "slot": "swing"}
	walker.lift()
	_check(walker.walk_goal.is_empty(), "Lifting a figure ends its walk")
	walker.free()
	# A save from before this change has no goal and loads as it did.
	for record in data.cargo: record.erase("walk_slot")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._cargo[0].walk_goal.is_empty() and not _world._cargo[0].is_moving(), "An older save without a goal loads as before")
	_check(state.cargo.size() == 1, "The history state of a walking figure is recorded")


## The pause button holds figures already on their way; see Cargo.sync_pause().
func _pause_holds_figures() -> void:
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var person := _loose_figure(Vector2(300, 470))
	_world._refresh_wishes()
	var walks = _world._walks
	walks.set_process(false)
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([Vector2(280, 470), Vector2(500, 470), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	_check(walks.start(person), "A figure sets off towards the playground")
	Support.advance_animations(self, 1.0)
	# An edit made mid-walk, to be undone while paused.
	_tool(Action.TRACK)
	_stroke([Vector2(200, 150), Vector2(700, 150)])
	var bystander := _loose_figure(Vector2(600, 620))
	bystander.hop()
	bystander._process(0.1)
	var hop_left: float = bystander.hop_left
	var waver := _loose_figure(Vector2(700, 620))
	waver.wave()
	waver._process(0.1)
	var wave_left: float = waver.wave_left
	var crate := _loose_figure(Vector2(800, 620), "")
	var landed := [false]
	crate.slide_to(Vector2(900, 620), 1.0, func() -> void: landed[0] = true, 0.63, 0.32)
	Support.advance_animations(self, 0.4)
	Support.tap_button(self, _world, Action.PAUSE)
	_check(_world.simulation_paused, "The pause button pauses")
	var held_at: Vector2 = person.position
	var held_hop: float = person.hop_height()
	var goal: Dictionary = person.walk_goal.duplicate()
	var crate_at: Vector2 = crate.position
	var crate_height: float = crate.slide_height_now()
	for i in 60:
		Support.advance_animations(self, 0.5)
		bystander._process(0.5)
		waver._process(0.5)
	for i in 5: await process_frame
	_check(person.position == held_at and person.hop_height() == held_hop and person.walk_goal == goal and person.play_slot.is_empty(), "A walking figure stands where pause found it and keeps its destination")
	_check(person.is_moving() and person.is_walking_route(), "A held figure still counts as being on its way")
	_check(crate.position == crate_at and crate.slide_height_now() == crate_height and not landed[0], "A sliding crate is held in mid-air of its ramp")
	_check(bystander.hop_left == hop_left and waver.wave_left == wave_left, "A hop and a wave already under way are held")
	# Putting something down still settles: that is the child's own action, not the simulation.
	bystander.place(_world._cargo_layer, Vector2(620, 600))
	Support.advance_animations(self, 0.3)
	_check(bystander.position == Vector2(620, 600), "A placed figure still settles during pause")
	# The 3D view reads the same held pose.
	_world.set_view_mode(1)
	var view = _world.view_mode.view
	var id: int = person.get_instance_id()
	# Entering 3D builds the scenery over a varying number of frames.
	for i in 600:
		await process_frame
		if not _world.view_mode.preparing and view.payloads.has(id): break
	view.sync()
	_check(view.payloads.has(id), "The 3D view shows the walking figure")
	if not view.payloads.has(id): return
	var model_at: Vector3 = view.payloads[id].global_position
	for i in 6:
		Support.advance_animations(self, 0.5)
		await process_frame
		view.sync()
	_check(_world.simulation_paused and view.payloads[id].global_position.is_equal_approx(model_at), "The 3D model of a walking figure stands still during pause")
	Support.tap_button(self, _world, Action.PAUSE)
	Support.advance_animations(self, 0.3)
	view.sync()
	_check(not _world.simulation_paused and person.position != held_at and not view.payloads[id].global_position.is_equal_approx(model_at), "Play lets the figure walk on in 3D")
	_world.set_view_mode(0)
	bystander._process(0.1)
	waver._process(0.1)
	Support.advance_animations(self, 1.0)
	_check(landed[0] and crate.position == Vector2(900, 620), "Play lets the crate finish its slide")
	_check(waver.wave_left < wave_left, "Play lets a wave finish")
	# Undo while paused replaces the walk; the new one must wait for play too.
	Support.tap_button(self, _world, Action.PAUSE)
	_world._undo_last_track()
	var again = _world._cargo.filter(func(item): return not item.walk_goal.is_empty())
	_check(_world.simulation_paused and again.size() == 1 and again[0].is_moving(), "Undo during pause keeps the figure on its way")
	if again.size() != 1: return
	person = again[0]
	held_at = person.position
	for i in 20: Support.advance_animations(self, 0.5)
	_check(person.position == held_at and person.play_slot.is_empty(), "A walk begun during pause waits for play")
	Support.tap_button(self, _world, Action.PAUSE)
	park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	for i in 80:
		Support.advance_animations(self, 0.5)
		if not person.play_slot.is_empty(): break
	_check(person.get_parent() == park and not person.play_slot.is_empty(), "After play the figure reaches the playground")
	await _pause_holds_boarding()


func _pause_holds_boarding() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(400, 320)])
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	var station = _world._stations[0]
	var train = _world._trains[0]
	train.set_process(false)
	_world._walks.set_process(false)
	_world._helpers.set_process(false)
	for child in station.get_children().duplicate():
		if "character_kind" in child:
			_world._cargo.erase(child)
			child.free()
	var passenger := Main.Cargo.new()
	passenger.character_kind = "person"
	station.add_child(passenger)
	passenger.place(station, station.helper_spots()[0], false)
	_world._cargo.append(passenger)
	station.helpers = true
	station.automatic_departure = true
	train.restore_parked(station.stop_offset_for(train), 1.0, 1.0, train._car_spacing)
	train.stopped = true
	train._waiting_station = station
	_world._helpers.arrive(train, station)
	for i in 400:
		_world._helpers._process(1.0 / 60.0)
		if passenger.is_moving(): break
	_check(passenger.is_moving(), "A passenger walks to a wagon")
	Support.advance_animations(self, 0.2)
	Support.tap_button(self, _world, Action.PAUSE)
	var held_at: Vector2 = passenger.position
	for i in 20:
		Support.advance_animations(self, 0.5)
		_world._helpers._process(0.5)
	_check(passenger.get_parent() == station and passenger.position == held_at, "Nobody boards during pause")
	Support.tap_button(self, _world, Action.PAUSE)
	for i in 400:
		Support.advance_animations(self, 0.1)
		_world._helpers._process(1.0 / 60.0)
		if passenger.get_parent() != station: break
	_check(passenger.get_parent() in train.cars, "After play the passenger boards")


## Pause holds the world, never the answer to what the child has just done.
func _pause_keeps_child_actions() -> void:
	await _fresh()
	_tool(Action.COTTAGE)
	_stroke([Vector2(600, 300)])
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	_tool(Action.HAND)
	var outside: Vector2 = house.exit_global()
	var inside_at: Vector2 = house.door_local()
	var person := _loose_figure(Vector2(350, 500))
	# Put the tool menu away, or it takes the first press.
	_world._toolbar.close_menus()
	# Carried to the house and dropped there; pause pressed right after. (A pause
	# pressed while the finger is still down swallows its release, so no walk can
	# start during pause.)
	_mouse(true, _screen(person.global_position))
	var motion := InputEventMouseMotion.new()
	motion.position = _screen(house.global_position)
	root.push_input(motion, true)
	_mouse(false, _screen(house.global_position))
	Support.tap_button(self, _world, Action.PAUSE)
	_check(_world.simulation_paused and person.get_parent() == house and person.visible, "A figure is dropped at a house and pause follows at once")
	Support.advance_animations(self, 1.0)
	_check(person.inside() and not person.visible and person.position == inside_at, "A dropped figure walks in although paused")
	Support.tap_button(self, _world, Action.PAUSE)
	# A tap lets it out again.
	_tap_world(house.global_position)
	Support.tap_button(self, _world, Action.PAUSE)
	_check(_world.simulation_paused and person.visible and not person.inside() and person.is_moving(), "A tap lets the resident out and pause follows at once")
	Support.advance_animations(self, 1.2)
	Support.advance_animations(self, 0.3)
	_check(person.global_position.distance_to(outside) < 0.5 and not person.is_moving() and person.hop_height() == 0.0, "A released figure reaches the doorstep although paused")
	Support.tap_button(self, _world, Action.PAUSE)
	# The 3D ring sends a figure through the door: the child's action too.
	_check(_world.request_figure_move(person.get_instance_id(), house.get_instance_id(), "door", true), "The 3D ring sends a figure to the door")
	Support.tap_button(self, _world, Action.PAUSE)
	Support.advance_animations(self, 1.0)
	_check(person.inside() and not person.visible, "A figure sent in from 3D walks in although paused")
	Support.tap_button(self, _world, Action.PAUSE)
	house.release_resident(false)
	# A figure that walked home by itself is part of the world: it waits.
	_world._walks.set_process(false)
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(outside), false)
	_world._walks._arrive(person, {"feature": house.get_instance_id(), "slot": "door"})
	Support.advance_animations(self, 0.2)
	Support.tap_button(self, _world, Action.PAUSE)
	var held_at: Vector2 = person.position
	Support.advance_animations(self, 1.0)
	_check(person.visible and person.is_moving() and person.position == held_at, "A figure coming home by itself waits at the door during pause")
	Support.tap_button(self, _world, Action.PAUSE)
	Support.advance_animations(self, 1.0)
	_check(person.inside() and not person.visible, "Play lets it go in")
	# The little answer to a touch finishes; a reaction of the world waits.
	var touched := _loose_figure(Vector2(250, 560))
	var rabbit := _loose_figure(Vector2(400, 560), "rabbit")
	var tapped_3d := _loose_figure(Vector2(550, 560))
	var cheering := _loose_figure(Vector2(700, 560))
	_tap_world(touched.global_position)
	_tap_world(rabbit.global_position)
	_check(_world.request_play_tap("cargo", tapped_3d.get_instance_id()), "A 3D tap starts a hop")
	cheering.react()
	_check(touched.react_time > 0.0 and rabbit.react_time > 0.0 and rabbit.reaction > 0.0 and tapped_3d.hop_left > 0.0, "The touches are answered")
	Support.tap_button(self, _world, Action.PAUSE)
	var cheer_left: float = cheering.react_time
	for figure in [touched, rabbit, tapped_3d, cheering]:
		figure._process(2.0)
	_check(touched.react_time == 0.0 and rabbit.react_time == 0.0 and rabbit.reaction == 0.0, "The answer to picking up a figure finishes during pause")
	_check(tapped_3d.hop_left == 0.0, "The hop after a 3D tap finishes during pause")
	_check(cheering.react_time == cheer_left, "A reaction the child did not touch off waits for play")


func _loose_figure(at: Vector2, figure_kind := "person") -> Node2D:
	var figure := Main.Cargo.new()
	figure.character_kind = figure_kind
	_world._cargo_layer.add_child(figure)
	figure.place(_world._cargo_layer, _world._cargo_layer.to_local(at), false)
	_world._cargo.append(figure)
	return figure


func _walk_clock(walks, seconds: float) -> void:
	for i in roundi(seconds / 0.5): walks._process(0.5)


func _walking_trips() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(400, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(850, 320)])
	var first = _world._stations[0]
	var second = _world._stations[1]
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	_world._trains[0].set_process(false)
	_world._refresh_wishes()
	var people: Array = first.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	var person = people[0]
	var walks = _world._walks
	walks.set_process(false)
	_check(person.trip_to == second and not walks.start(person), "Without a footpath nobody walks to the other station")
	var from: Vector2 = person.global_position
	var spot: Vector2 = second.to_global(_world._helpers.free_spot(second))
	_world._walkways.paths.append(PackedVector2Array([from + Vector2(0, 20), Vector2(from.x + 150, from.y + 40), Vector2(spot.x - 150, spot.y + 40), spot + Vector2(0, 20)]))
	_world._walkways.refresh()
	_check(walks.start(person), "With a footpath between the two platforms the figure sets off on foot")
	var occupied := Main.Cargo.new()
	occupied.character_kind = "person"
	second.add_child(occupied)
	occupied.place(second, second.to_local(spot), false)
	_world._cargo.append(occupied)
	for i in 80:
		Support.advance_animations(self, 0.5)
		if person.get_parent() == second: break
	_check(person.get_parent() == second and person.arrived and person.trip_to == null, "It arrives on the platform of the other station")
	_check(person.position.distance_to(occupied.position) >= 18.0, "A platform arrival uses a place that remained free")
	_check(person.position.distance_to(second.helper_spots()[0]) < 200.0, "It stands on that platform")
	# The same for a bus stop reached on foot is the same code; here the wait is longer than for places.
	_check(walks.PATIENCE_TRIP > walks.PATIENCE, "A trip on foot waits longer than a walk to a playground, so a train may come first")
	# A new passenger on the ground first walks to a station and then asks for a train.
	await _loose_to_hub(first, "trip")


func _loose_to_hub(hub, wish: String) -> void:
	var place: Vector2 = hub.to_global(_world._helpers.free_spot(hub))
	var loose := Main.Cargo.new()
	loose.character_kind = "person"
	_world._cargo_layer.add_child(loose)
	loose.place(_world._cargo_layer, _world._cargo_layer.to_local(place + Vector2(0, 100)), false)
	_world._cargo.append(loose)
	_world._refresh_wishes()
	_check(loose.wish == wish and loose.wish_badge() == "", "A loose figure wishes for a ride without a destination badge")
	_check(not _world._walks._is_trip(loose), "A general ride wish uses normal walking patience")
	loose.wish = wish + "1"
	_check(_world._walks._is_trip(loose), "A numbered ride uses the longer trip patience")
	loose.wish = wish
	_world._walkways.paths.append(PackedVector2Array([loose.global_position, place]))
	_world._walkways.refresh()
	_check(_world._walks.start(loose), "A loose figure starts walking to a transport hub")
	var saved_goal: Dictionary = _world._walks.goal_record(loose)
	_check(saved_goal.get("walk_slot") == "boarding" and _world._walks._spot_of(loose, loose.walk_goal).get("boarding", false), "A resumed walk retains the boarding intent")
	for i in 80:
		Support.advance_animations(self, 0.5)
		if loose.get_parent() == hub: break
	_check(loose.get_parent() == hub and not loose.arrived and loose.trip_to != null and loose.wish.begins_with(wish) and loose.wish != wish, "At the hub the new passenger chooses a destination")
	_world._cargo.erase(loose)
	loose.queue_free()
	_world._walkways.paths.clear()
	_world._walkways.refresh()


func _transit_journeys() -> void:
	# 1. House -> footpath -> bus stop -> bus -> bus stop -> footpath -> garden -> back home by bus.
	await _fresh()
	_world._traffic.set_process(false)
	_world._walks.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(380, 410)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(900, 410)])
	var stops: Array = _world._features.filter(func(f): return f.kind == "bus_stop")
	if stops.size() != 2:
		_check(false, "Transit test created two bus stops")
		return
	# Clear default waiting people so seats stay free for our traveller.
	for stop in stops:
		for child in stop.get_children().duplicate():
			if "character_kind" in child:
				_world._cargo.erase(child)
				child.queue_free()
	_tool(Action.BUS)
	_mouse(true, _screen(Vector2(260, 363)))
	_mouse(false, _screen(Vector2(260, 363)))
	var bus = _world._cars[0]
	await _loose_to_hub(stops[0], "bus")
	_tool(Action.COTTAGE)
	_stroke([Vector2(240, 560)])
	_tool(Action.GARDEN)
	_stroke([Vector2(1040, 580)])
	var house = _world._features.filter(func(f): return f.is_house())[0]
	var garden = _world._features.filter(func(f): return f.kind == "garden")[0]
	# Two separate footpath islands: house <-> stop 0, and stop 1 <-> garden.
	var stop0_pt: Vector2 = stops[0].to_global(stops[0].helper_spots()[0])
	var stop1_pt: Vector2 = stops[1].to_global(stops[1].helper_spots()[0])
	var garden_gate: Vector2 = garden.to_global(Vector2(0, 104.0))
	_world._walkways.paths.append(PackedVector2Array([house.door_global() + Vector2(0, 30), Vector2(310, 520), stop0_pt + Vector2(0, 10)]))
	_world._walkways.paths.append(PackedVector2Array([stop1_pt + Vector2(0, 10), Vector2(880, 700), garden_gate]))
	_world._walkways.refresh()
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(house.door_global() + Vector2(0, 35)), false)
	_world._cargo.append(person)
	_world._refresh_wishes()
	_check(person.home == house and person.wish == "garden", "Figure at house wishes for the distant garden")
	_check(_world._walks.start(person), "Figure sets off to the bus stop for its garden journey")
	_check(person.journey_wish == "garden", "Figure remembers garden as its journey goal")
	var saved := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(saved), "World with journey_wish validates cleanly")
	for i in 80:
		Support.advance_animations(self, 0.5)
		if person.get_parent() == stops[0]: break
	_check(person.get_parent() == stops[0] and not person.arrived and person.trip_to == stops[1] and person.wish == "bus%d" % stops[1].flag, "At the boarding stop the figure waits for the bus to the garden stop")
	for i in 1200:
		_world._traffic.step(1.0 / 60)
		if bus.waiting_stop == stops[0]: break
	_run_helpers()
	_check(bus.seats.any(func(seat): return seat.load_item == person), "Figure boards the bus towards the garden")
	for i in 3000:
		_world._traffic.step(1.0 / 60)
		_world._helpers._process(1.0 / 60)
		if bus.waiting_stop == stops[1]: break
	_run_helpers()
	_world._refresh_wishes()
	_check(person.get_parent() == stops[1] and person.wish == "garden" and person.trip_to == null, "After alighting near the garden the figure wishes to walk there")
	_check(_world._walks.start(person), "Figure walks from the bus stop into the garden")
	for i in 80:
		Support.advance_animations(self, 0.5)
		if person.get_parent() == garden: break
	_check(person.get_parent() == garden and person.journey_wish == "", "Figure reaches the garden and clears its journey goal")
	# Now play long enough to wish for home and take the bus back.
	person.play_time = Main.PLAY_WISH_SECONDS + 5.0
	_world._refresh_wishes()
	_check(person.wish == "house", "After playing in the garden the figure wishes to go home")
	_check(_world._walks.start(person) and person.journey_wish == "house", "Figure leaves the garden for the bus stop to go home")
	for i in 80:
		Support.advance_animations(self, 0.5)
		if person.get_parent() == stops[1]: break
	_check(person.get_parent() == stops[1] and person.trip_to == stops[0] and person.wish == "bus%d" % stops[0].flag, "At the garden stop the figure waits for the bus back home")
	# Simulate bus arrival at home stop and walking indoors.
	person.place(stops[0], stops[0].helper_spots()[0], false)
	person.arrived = true
	person.trip_to = null
	_world._refresh_wishes()
	_check(person.wish == "house", "After arriving at the home bus stop the figure still wishes to go home")
	_check(_world._walks.start(person), "Figure walks from the home bus stop to its house")
	for i in 80:
		Support.advance_animations(self, 0.5)
		if person.inside(): break
	_check(person.inside() and house.resident() == person and person.journey_wish == "", "Figure enters its house and finishes the journey")

	# 2. Lost passenger in a bus without trip_to alights at the next stop.
	var stray := Main.Cargo.new()
	stray.character_kind = "person"
	bus.seats[0].add_child(stray)
	bus.seats[0].load_item = stray
	stray.place(bus.seats[0], Vector2.ZERO, false)
	stray.trip_to = null
	_world._cargo.append(stray)
	# With a rail station in the world the station list is typed, and looking a bus
	# stop up in it printed an engine error on every step of the visit.
	_tool(Action.TRACK)
	_stroke([Vector2(200, 150), Vector2(1100, 150)])
	_tool(Action.STATION)
	_stroke([Vector2(600, 90)])
	_check(not _world._stations.is_empty(), "The bus stop visit is checked next to a rail station")
	bus.waiting_stop = stops[0]
	_world._helpers.arrive_bus(bus, stops[0])
	_run_helpers()
	_check(stray.get_parent() == stops[0] and stray.arrived and bus.seats[0].load_item == null, "A bus passenger without a destination alights at the next stop")

	# 3. Multi-hop transfer plan: house -> bus -> walk transfer -> train -> playground.
	await _fresh()
	_world._traffic.set_process(false)
	_world._walks.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 200), Vector2(700, 200)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(260, 260)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(560, 260)])
	_tool(Action.BUS)
	_mouse(true, _screen(Vector2(200, 213)))
	_mouse(false, _screen(Vector2(200, 213)))
	_tool(Action.TRACK)
	_stroke([Vector2(350, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(560, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(940, 320)])
	_tool(Action.TRAIN)
	_stroke([Vector2(760, 430)])
	_world._trains[0].set_process(false)
	_tool(Action.COTTAGE)
	_stroke([Vector2(180, 390)])
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(860, 600)])
	var m_stops: Array = _world._features.filter(func(f): return f.kind == "bus_stop")
	var m_stations: Array = _world._all_stations()
	var m_house = _world._features.filter(func(f): return f.is_house())[0]
	var m_park = _world._features.filter(func(f): return f.kind == "playground")[0]
	var s0_pt: Vector2 = m_stops[0].to_global(m_stops[0].helper_spots()[0])
	var s1_pt: Vector2 = m_stops[1].to_global(m_stops[1].helper_spots()[0])
	var st0_pt: Vector2 = m_stations[0].to_global(m_stations[0].helper_spots()[0])
	var st1_pt: Vector2 = m_stations[1].to_global(m_stations[1].helper_spots()[0])
	var m_gate: Vector2 = m_park.to_global(Vector2(0, 115.0))
	# Three islands: (house + bus stop 0), (bus stop 1 + train station 0), (train station 1 + playground).
	_world._walkways.paths.append(PackedVector2Array([m_house.door_global() + Vector2(0, 30), s0_pt + Vector2(0, 10)]))
	_world._walkways.paths.append(PackedVector2Array([s1_pt + Vector2(0, 10), st0_pt + Vector2(0, 10)]))
	_world._walkways.paths.append(PackedVector2Array([st1_pt + Vector2(0, 10), Vector2(1150, 500), m_gate + Vector2(260, 180), m_gate]))
	_world._walkways.refresh()
	var hopper := Main.Cargo.new()
	hopper.character_kind = "person"
	_world._cargo_layer.add_child(hopper)
	hopper.place(_world._cargo_layer, _world._cargo_layer.to_local(m_house.door_global() + Vector2(0, 30)), false)
	_world._cargo.append(hopper)
	_world._refresh_wishes()
	var p1: Dictionary = _world._walks.plan_transit(hopper, "playground")
	_check(p1.get("action") == "walk_hub" and p1.get("hub") == m_stops[0], "Multi-hop step 1 walks from house to bus stop 0")
	hopper.place(m_stops[0], m_stops[0].helper_spots()[0], false)
	var p2: Dictionary = _world._walks.plan_transit(hopper, "playground")
	_check(_world._walks.plan_transit(hopper, "playground", _world.sailing_piers()) == p2, "Transit planning with precomputed piers keeps the ride")
	_check(p2.get("action") == "ride" and p2.get("hub") == m_stops[1], "Multi-hop step 2 rides bus from stop 0 to stop 1")
	hopper.place(m_stops[1], m_stops[1].helper_spots()[0], false)
	var p3: Dictionary = _world._walks.plan_transit(hopper, "playground")
	_check(p3.get("action") == "walk_hub" and p3.get("hub") == m_stations[0], "Multi-hop step 3 transfers on foot from bus stop 1 to train station 0")
	hopper.place(m_stations[0], m_stations[0].helper_spots()[0], false)
	var p4: Dictionary = _world._walks.plan_transit(hopper, "playground")
	_check(p4.get("action") == "ride" and p4.get("hub") == m_stations[1], "Multi-hop step 4 rides train from station 0 to station 1")
	hopper.place(m_stations[1], m_stations[1].helper_spots()[0], false)
	var p5: Dictionary = _world._walks.plan_transit(hopper, "playground")
	_check(p5.get("action") == "walk_goal", "Multi-hop step 5 walks from train station 1 to the playground")


## What the world does by itself is no step of Zpět and keeps Znovu: figures that
## arrive in a finished world must not trap Undo of the world before it.
func _automatic_events_keep_history() -> void:
	for kind in ["village", "town", "waterside"]:
		await _fresh()
		_stroke([Vector2(200, 350), Vector2(1100, 350)])
		var original := Main.HistoryState.capture(_world)
		_world._walks.set_process(false)
		_control_tap(Action.NEW_WORLD, true)
		await process_frame
		_control_tap(Main.Toolbar.PRESET_ACTIONS.find_key(kind), true)
		_control_tap(Action.CONFIRM_RESET)
		for i in 2: await process_frame
		_check(_world._history.size() == 2, "%s is one undo step" % kind)
		var finished := Main.HistoryState.capture(_world)
		_check(_arrivals(3) == 3, "%s: three figures arrive by themselves" % kind)
		_check(_world._history.size() == 2, "%s: arrivals add no undo step" % kind)
		_control_tap(Action.UNDO)
		_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(original), "One Undo after the arrivals brings the world before %s back" % kind)
		_control_tap(Action.REDO)
		_check(_world._history.size() == 2 and _same_figures(finished), "Redo returns %s with every figure once" % kind)
		# The step over an action after the new world: nobody is doubled or lost.
		_world._set_weather("rain")
		_world._set_weather("fog")
		_world._undo_last_track()
		_arrivals(2)
		_check(_world._redo_stack.size() == 1 and not _world._toolbar._buttons[Action.REDO].disabled, "%s: arrivals keep Redo" % kind)
		_world._redo_last_action()
		_check(_world._weather == "fog" and _same_figures(finished), "%s: Redo after arrivals works and keeps every figure once" % kind)
	# Every kind of place, also while the child holds an action of its own.
	await _fresh()
	_tool(Action.COTTAGE)
	_stroke([Vector2(300, 400)])
	var house = _world._features.back()
	var person = _walker_at(house.door_global() + Vector2(0, 40))
	_world._walks.set_process(false)
	var depth: int = _world._history.size()
	var marker := {"marker": true}
	_world._action_before = marker
	_check(_world.request_figure_move(person.get_instance_id(), house.get_instance_id(), "door") and person.inside(), "A figure goes home by itself")
	_check(_world._history.size() == depth and _world._action_before == marker, "Going home is no undo step and leaves an unfinished action alone")
	_world._action_before = {}


## Lets free figures take a place to play by themselves; returns how many did.
func _arrivals(count: int) -> int:
	var arrived := 0
	for item in _world._cargo.duplicate():
		if arrived == count: break
		if item.character_kind.is_empty() or item.inside() or not item.play_slot.is_empty(): continue
		var spots: Array = _world.play_spots(item).filter(func(spot): return spot.free and spot.slot not in ["door", "pier_entry"])
		if not spots.is_empty() and _world.request_figure_move(item.get_instance_id(), spots[0].feature, spots[0].slot): arrived += 1
	return arrived


## The figures and crates of a snapshot, each in the world exactly once and in a real place.
func _same_figures(state: Dictionary) -> bool:
	var nodes: Array = state.cargo.map(func(record): return record.node)
	return nodes.size() == _world._cargo.size() and nodes.all(func(item): return _world._cargo.count(item) == 1 and item.visible != item.inside() and item.get_parent() != null)


func _produce_takers() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(600, 320)])
	var station = _world._station
	var takers = _world._takers
	takers.set_process(false)
	# The crate belongs to the world, so that Undo can bring it back.
	_world._action_before = Main.HistoryState.capture(_world)
	var crate := Main.Cargo.new()
	crate.produce = "apple"
	station.add_child(crate)
	crate.place(station, Vector2(-100, -52), false)
	_world._cargo.append(crate)
	_world._commit_object_action()
	_world._action_before = {}
	# Later actions: one to undo after the crate is gone, one that waits for Redo.
	_world._set_weather("rain")
	_world._set_weather("fog")
	_world._undo_last_track()
	var steps: int = _world._history.size()
	var people: Array = station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(not people.is_empty(), "There is somebody on the platform")
	var plain := Main.Cargo.new()
	station.add_child(plain)
	plain.place(station, Vector2(-60, -52), false)
	_world._cargo.append(plain)
	var count: int = _world._cargo.size()
	for i in 2: takers._process(0.5)
	_check(crate.visible and crate in _world._cargo, "A crate that has just been laid down is not taken at once")
	for i in 6: takers._process(0.5)
	Support.advance_animations(self, 4.0)
	_check(not crate.visible and crate not in _world._cargo and _world._cargo.size() == count - 1, "A person on the platform takes the crate of apples")
	_check(plain.visible and plain in _world._cargo, "An ordinary crate stays where it is")
	_check(_world._history.size() == steps and _world._redo_stack.size() == 1, "Taking a crate is no undo step and keeps Redo")
	_world._undo_last_track()
	_check(_world._cargo.count(crate) == 1 and crate.get_parent() == station and crate.visible, "Undo of an earlier action brings the crate of apples back to the platform")
	_world._undo_last_track()
	_check(crate not in _world._cargo and not crate.visible, "Undo of laying the crate takes it away, it does not stay behind")
	_world._redo_last_action()
	_check(_world._cargo.count(crate) == 1 and crate.get_parent() == station and crate.visible, "Redo lays the same crate down once")
	# A crate on a vehicle or carried by hand is never taken.
	var carried := Main.Cargo.new()
	carried.produce = "carrot"
	station.add_child(carried)
	carried.place(station, Vector2(-100, -52), false)
	_world._cargo.append(carried)
	_world._dragged_cargo = carried
	for i in 12: takers._process(0.5)
	_check(carried.visible and carried in _world._cargo, "A crate in the hand is not taken")
	_world._dragged_cargo = null
	# The child begins something while the figure walks to the crate: the crate waits
	# and the history of that action stays as it was.
	var marker := {"marker": true}
	_world._action_before = marker
	_world._road_drawing = true
	takers._take(people[0], carried)
	_check(carried.visible and carried in _world._cargo and _world._action_before == marker, "A crate is left alone while the child is busy")
	_world._road_drawing = false
	_world._action_before = {}
	# Two figures that arrive at one taken place do not stand inside each other.
	var first := Main.Cargo.new()
	first.character_kind = "person"
	_world._cargo_layer.add_child(first)
	first.place(_world._cargo_layer, Vector2(100, 700), false)
	var second := Main.Cargo.new()
	second.character_kind = "person"
	_world._cargo_layer.add_child(second)
	second.place(_world._cargo_layer, Vector2(100, 700), false)
	_world._cargo.append_array([first, second])
	_world._walks._step_aside(second)
	Support.advance_animations(self, 1.0)
	_check(second.position.distance_to(first.position) >= 18.0, "A figure that finds its place taken steps aside")
	# A figure already walking to the step-aside spot owns it: the next figure
	# must not step onto the same place (the crowd overlap at the house door).
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	_world._cargo_layer.add_child(walker)
	walker.place(_world._cargo_layer, Vector2(300, 700), false)
	walker.walk_to(Vector2(322, 700), 2.0)
	var late := Main.Cargo.new()
	late.character_kind = "person"
	_world._cargo_layer.add_child(late)
	late.place(_world._cargo_layer, Vector2(300, 700), false)
	_world._cargo.append_array([walker, late])
	Support.advance_animations(self, 0.05)
	_world._walks._step_aside(late)
	Support.advance_animations(self, 2.0)
	_check(walker.position.distance_to(Vector2(322, 700)) < 1.0 and late.position.distance_to(Vector2(322, 700)) >= 18.0, "A figure stepping aside does not take a spot another figure is already walking to")
	# Stepping aside at a house door must land outside the house footprint, or
	# every later walk from there is blocked by the house and the figure stands.
	_tool(Action.COTTAGE)
	_stroke([Vector2(250, 540)])
	var cottages := _world._features.filter(func(feature): return feature.kind == "cottage")
	var cottage = cottages.back() if not cottages.is_empty() else null
	_check(cottage != null, "The step-aside footprint check places a cottage")
	if cottage != null:
		var stranded := Main.Cargo.new()
		stranded.character_kind = "person"
		_world._cargo_layer.add_child(stranded)
		stranded.place(_world._cargo_layer, _world._cargo_layer.to_local(cottage.door_global()), false)
		_world._cargo.append(stranded)
		_world._walks._step_aside(stranded)
		Support.advance_animations(self, 1.0)
		_check(not cottage.HouseArt.footprint(cottage.kind).has_point(cottage.to_local(stranded.global_position)), "A figure stepping aside at the door lands outside the house footprint")
		# With a road parallel to the facade, straight steps hit the road and
		# only a diagonal step out of the door footprint remains: the full
		# check must let the figure walk out of the footprint it starts in.
		stranded.visible = false
		_tool(Action.ROAD)
		_stroke([Vector2(50, 610), Vector2(450, 610)])
		var door_side := Main.Cargo.new()
		door_side.character_kind = "person"
		_world._cargo_layer.add_child(door_side)
		door_side.place(_world._cargo_layer, _world._cargo_layer.to_local(cottage.door_global()), false)
		_world._cargo.append(door_side)
		_world._walks._step_aside(door_side)
		Support.advance_animations(self, 1.0)
		var door_local: Vector2 = cottage.to_local(door_side.global_position)
		_check(door_side.global_position.distance_to(cottage.door_global()) >= 18.0 and not cottage.HouseArt.footprint(cottage.kind).has_point(door_local) and absf(door_local.x - 0.5) > 5.0, "A figure at a door beside a parallel road steps aside diagonally out of the house footprint")
	# The spot a walking figure stands on now counts as taken too, not only
	# the target it is walking to (its walk may be cancelled there).
	var leaver := Main.Cargo.new()
	leaver.character_kind = "person"
	_world._cargo_layer.add_child(leaver)
	leaver.place(_world._cargo_layer, Vector2(500, 700), false)
	leaver.walk_to(Vector2(700, 700), 2.0)
	var beside := Main.Cargo.new()
	beside.character_kind = "person"
	_world._cargo_layer.add_child(beside)
	beside.place(_world._cargo_layer, Vector2(478, 700), false)
	_world._cargo.append_array([leaver, beside])
	Support.advance_animations(self, 0.05)
	_world._walks._step_aside(beside)
	Support.advance_animations(self, 2.0)
	_check(beside.position.distance_to(Vector2(500, 700)) >= 10.0, "A step-aside spot also avoids where a walking figure stands right now")
	# Every candidate taken: the step-aside stays pending and retries once a
	# spot frees, instead of leaving the figures standing inside each other.
	var surrounded := Main.Cargo.new()
	surrounded.character_kind = "person"
	_world._cargo_layer.add_child(surrounded)
	surrounded.place(_world._cargo_layer, Vector2(450, 700), false)
	_world._cargo.append(surrounded)
	var blockers: Array = []
	for ring in range(1, 6):
		for k in 8:
			var blocker := Main.Cargo.new()
			blocker.character_kind = "person"
			_world._cargo_layer.add_child(blocker)
			blocker.place(_world._cargo_layer, Vector2(450, 700) + Vector2.from_angle(k * TAU / 8.0) * 22.0 * ring, false)
			_world._cargo.append(blocker)
			blockers.append(blocker)
	var on_top := Main.Cargo.new()
	on_top.character_kind = "person"
	_world._cargo_layer.add_child(on_top)
	on_top.place(_world._cargo_layer, Vector2(450, 700), false)
	_world._cargo.append(on_top)
	# Every spot taken at 0 px: the fallback must not step onto somebody, so
	# the figure stays put (its next wish carries it away later).
	_world._walks._step_aside(surrounded)
	Support.advance_animations(self, 1.0)
	_check(surrounded.position.distance_to(Vector2(450, 700)) < 1.0, "A surrounded figure stays put when every step-aside spot is occupied at zero distance")
	# One spot at 12 px from its neighbour: below the free distance but above
	# the overlap limit, so the fallback takes exactly that spot.
	blockers[0].visible = false
	var near := Main.Cargo.new()
	near.character_kind = "person"
	_world._cargo_layer.add_child(near)
	near.place(_world._cargo_layer, Vector2(460, 700), false)
	_world._cargo.append(near)
	_world._walks._step_aside(surrounded)
	Support.advance_animations(self, 1.0)
	_check(surrounded.position.distance_to(Vector2(472, 700)) < 2.0, "A surrounded figure falls back to the least crowded spot when it clears ten pixels")
	# The step itself must not cross the yard fence.
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(700, 580)])
	var parks := _world._features.filter(func(feature): return feature.kind == "playground")
	var park = parks.back() if not parks.is_empty() else null
	_check(park != null, "The step-aside fence check places a playground")
	if park != null:
		var fence_blocker := Main.Cargo.new()
		fence_blocker.character_kind = "person"
		park.add_child(fence_blocker)
		fence_blocker.place(park, Vector2(-78, 100), false)
		var fenced := Main.Cargo.new()
		fenced.character_kind = "person"
		park.add_child(fenced)
		fenced.place(park, Vector2(-100, 100), false)
		_world._cargo.append_array([fence_blocker, fenced])
		_world._walks._step_aside(fenced)
		Support.advance_animations(self, 1.0)
		_check(fenced.position.y < 115.0, "A step-aside inside a yard does not cross the fence")
		# A figure arriving at the taken tower slot stands in the cargo layer
		# while the sitter is a child of the yard: the step-aside compares in
		# world coordinates, so the yard's own bounds do not block every spot.
		var sitter := Main.Cargo.new()
		sitter.character_kind = "person"
		park.add_child(sitter)
		park.attach(sitter, "tower")
		var latecomer := Main.Cargo.new()
		latecomer.character_kind = "person"
		_world._cargo_layer.add_child(latecomer)
		latecomer.place(_world._cargo_layer, _world._cargo_layer.to_local(sitter.global_position), false)
		_world._cargo.append_array([sitter, latecomer])
		_world._walks._step_aside(latecomer)
		Support.advance_animations(self, 1.0)
		_check(latecomer.global_position.distance_to(sitter.global_position) >= 18.0, "A figure arriving at a taken tower slot steps aside, yard figures included")


func _platform_to_garden() -> void:
	await _fresh()
	_stroke([Vector2(200, 300), Vector2(1100, 300)])
	_tool(Action.STATION)
	_stroke([Vector2(380, 200)])
	_tool(Action.GARDEN)
	_stroke([Vector2(640, 520)])
	var station = _world._station
	var garden = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	var person = station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())[0]
	var platform_pos: Vector2 = person.position
	person.arrived = true
	_world._refresh_wishes()
	_check(person.wish == "garden", "A figure on a platform that has arrived wishes for the garden")
	var walks = _world._walks
	walks.set_process(false)
	var gate: Vector2 = garden.to_global(Vector2(0, 118))
	var end: Vector2 = station.to_global(Vector2(150, 40))
	_world._walkways.paths.append(PackedVector2Array([end, gate + Vector2(-300, 180), gate]))
	_world._walkways.refresh()
	_check(person.global_position.distance_to(end) > 60.0, "The footpath starts a good way from the figure, at the end of the platform")
	_check(walks.start(person), "A footpath from the platform to the gate is enough for the figure to set off")
	for i in 120:
		Support.advance_animations(self, 0.5)
		if person.get_parent() == garden: break
	_check(person.get_parent() == garden and not person.play_slot.is_empty(), "It crosses the platform, follows the footpath and starts playing in the garden")
	person.place(station, platform_pos, false)
	person.arrived = true
	_world._refresh_wishes()
	var approach := Vector2.INF
	for i in 16:
		var candidate: Vector2 = person.global_position + Vector2.from_angle(i * TAU / 16.0) * 200.0
		if walks._approach_clear(person.global_position, candidate, person):
			approach = candidate
			break
	_check(approach != Vector2.INF, "There is open ground beside the platform")
	if approach != Vector2.INF:
		_world._walkways.replace([PackedVector2Array([approach, Vector2(180, 760), gate])])
		var started: bool = walks.start(person)
		_check(started, "A figure on a platform can reach a nearby footpath across open ground")


func _walkway_anchors() -> void:
	await _fresh()
	_stroke([Vector2(200, 300), Vector2(1100, 300)])
	_tool(Action.STATION)
	_stroke([Vector2(380, 200)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(700, 140)])
	_tool(Action.GARDEN)
	_stroke([Vector2(800, 450)])
	var station = _world._station
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	var garden = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	_world._walkways.set_anchors([])
	_check(_world._walkways.anchors.is_empty(), "No anchors are shown while no footpath is being drawn")
	_tool(Action.WALKWAY)
	_world._walk_anchor_clock = 1.0
	_world._process(0.0)
	var anchors: Array = _world._walkways.anchors
	_check(anchors.size() >= 5, "While the footpath tool is chosen the places to tie it to are shown (%d)" % anchors.size())
	var door: Vector2 = house.exit_global()
	var gate: Vector2 = garden.to_global(Vector2(0, garden.art_bounds().end.y - 4.0))
	_check(anchors.any(func(point: Vector2) -> bool: return point.distance_to(door) < 1.0) and anchors.any(func(point: Vector2) -> bool: return point.distance_to(gate) < 1.0), "The door of the house and the gate of the garden are among them")
	# A stroke that starts and ends near them is tied to them exactly.
	# Around the garden's west side to its gate anchor: a stroke through its
	# back fence would now be refused.
	_stroke([door + Vector2(12, 10), Vector2(560, 300), Vector2(500, 450), Vector2(560, 590), Vector2(700, 590), gate + Vector2(-14, -9)])
	var path: PackedVector2Array = _world._walkways.paths[0]
	_check(path[0].distance_to(door) < 1.5 and path[path.size() - 1].distance_to(gate) < 1.5, "The footpath begins at the door and ends at the gate")
	_world._process(0.0)
	_world._walk_anchor_clock = 1.0
	_world._process(0.0)
	_check(_world._walkways.anchors.any(func(point: Vector2) -> bool: return point.distance_to(gate) < 1.5), "The end of a footpath is an anchor for the next one")
	# A new stroke may also end on the course of an older one, not only on its ends.
	var course: Vector2 = path[path.size() / 2].lerp(path[path.size() / 2 + 1], 0.5)
	var course_side: Vector2 = (path[path.size() / 2 + 1] - path[path.size() / 2]).normalized().orthogonal()
	var on_course: Vector2 = _world._walk_snap(course + course_side * 10.0)
	_check(on_course.distance_to(course) < 3.0, "A footpath can be tied to the course of another one (T join)")
	var exact_info: Dictionary = _world._walk_snap_info(course)
	var exact_point: Vector2 = exact_info["point"]
	_check(exact_info["snapped"] and exact_point.distance_to(course) < 0.01, "The snap ring stays active when the finger is exactly on the course")
	var path_end: Vector2 = path[path.size() - 1]
	_check(_world._walk_snap(path_end + Vector2(8, -12)).distance_to(path_end) < 0.01, "A fixed anchor wins over a nearby footpath course")
	# Far from every anchor the stroke stays where it was drawn.
	_stroke([Vector2(100, 560), Vector2(250, 600)])
	var free: PackedVector2Array = _world._walkways.paths[_world._walkways.paths.size() - 1]
	_check(free[0].distance_to(Vector2(100, 560)) < 3.0, "Away from every anchor a footpath is not tied")
	_tool(Action.HAND)
	_world._process(0.0)
	_check(_world._walkways.anchors.is_empty(), "The anchors disappear with the tool")


func _walkway_geometry() -> void:
	await _fresh()
	var walks = _world._walkways
	walks.set_process(false)
	walks.replace([
		PackedVector2Array([Vector2(200, 300), Vector2(800, 300)]),
		PackedVector2Array([Vector2(437, 180), Vector2(437, 420)]),
		PackedVector2Array([Vector2(300, 560), Vector2(700, 560), Vector2(700, 700), Vector2(500, 700), Vector2(500, 430)]),
		PackedVector2Array([Vector2(525, 520), Vector2(525, 300)]),
	])
	var crossing := Vector2(437, 300)
	_check(Array(walks._nodes).any(func(node: Vector2) -> bool: return node.distance_to(crossing) < 0.05), "A crossing gets an exact graph node even between two STEP samples")
	_check(not walks.route(Vector2(210, 300), Vector2(437, 410), 30.0, 30.0).is_empty(), "A route crosses from one stroke to a perpendicular one")
	var loop_hit := Vector2(500, 560)
	_check(Array(walks._nodes).any(func(node: Vector2) -> bool: return node.distance_to(loop_hit) < 0.05), "A stroke crossing itself gets an exact node away from its neighbouring segments")
	var tee_hit := Vector2(525, 300)
	_check(Array(walks._nodes).any(func(node: Vector2) -> bool: return node.distance_to(tee_hit) < 0.05), "An end resting on another stroke gets its exact projection node")
	_check(not walks.route(Vector2(525, 520), Vector2(700, 300), 30.0, 30.0).is_empty(), "The T-joined end leads into the other stroke")


func _walkway_graph_regressions() -> void:
	await _fresh()
	var walks = _world._walkways
	walks.set_process(false)
	walks.replace([
		PackedVector2Array([Vector2(200, 300), Vector2(600, 300)]),
		PackedVector2Array([Vector2(400, 300), Vector2(800, 300)]),
	])
	_check(not walks.route(Vector2(210, 300), Vector2(790, 300), 40.0, 40.0).is_empty(), "Collinear overlapping strokes connect at their overlap ends")
	walks.replace([
		PackedVector2Array([Vector2(200, 500), Vector2(600, 500)]),
		PackedVector2Array([Vector2(200, 514), Vector2(600, 514)]),
	])
	_check(walks.route(Vector2(210, 500), Vector2(590, 514), 10.0, 10.0).is_empty(), "Two parallel strokes 14 units apart do not short-cut the gap")
	walks.replace([
		PackedVector2Array([Vector2(200, 800), Vector2(800, 800)]),
		PackedVector2Array([Vector2(400, 800.02), Vector2(1200, 810)]),
	])
	_check(walks.route(Vector2(210, 800), Vector2(1190, 810), 10.0, 10.0).is_empty(), "Slightly diverging nearly-collinear strokes do not get a false join")
	walks.replace([
		PackedVector2Array([Vector2(200, 600), Vector2(800, 600)]),
		PackedVector2Array([Vector2(500, 700), Vector2(500, 600)]),
	])
	_check(not walks.route(Vector2(210, 600), Vector2(500, 690), 20.0, 20.0).is_empty(), "An exact T join reaches the other stroke")
	walks.replace([
		PackedVector2Array([Vector2(200, 700), Vector2(400, 700)]),
		PackedVector2Array([Vector2(410, 700), Vector2(600, 700)]),
	])
	_check(not walks.route(Vector2(210, 700), Vector2(590, 700), 20.0, 20.0).is_empty(), "Two ends within the link distance still join")
	# An end stopping a ribbon's width short of another stroke is a T join the
	# finger meant: it projects onto that segment and connects there.
	walks.replace([
		PackedVector2Array([Vector2(200, 300), Vector2(800, 300)]),
		PackedVector2Array([Vector2(500, 308), Vector2(500, 500)]),
	])
	_check(Array(walks._nodes).any(func(node: Vector2) -> bool: return node.distance_to(Vector2(500, 300)) < 0.05), "A near-miss T end gets its exact projection node on the other stroke")
	_check(not walks.route(Vector2(210, 300), Vector2(500, 490), 20.0, 20.0).is_empty(), "A near-miss T end leads into the other stroke")
	# The same end a little farther away stays apart: no grass short-cut.
	walks.replace([
		PackedVector2Array([Vector2(200, 300), Vector2(800, 300)]),
		PackedVector2Array([Vector2(500, 314), Vector2(500, 500)]),
	])
	_check(walks.route(Vector2(210, 300), Vector2(500, 490), 20.0, 20.0).is_empty(), "An end farther than a ribbon width from another stroke does not join it")
	# Angled ends that visually touch join at any bend; a wider bent gap does not.
	walks.replace([
		PackedVector2Array([Vector2(200, 600), Vector2(400, 600)]),
		PackedVector2Array([Vector2(408, 606), Vector2(600, 680)]),
	])
	_check(not walks.route(Vector2(210, 600), Vector2(590, 680), 20.0, 20.0).is_empty(), "Angled ends within a ribbon width join")
	walks.replace([
		PackedVector2Array([Vector2(200, 600), Vector2(400, 600)]),
		PackedVector2Array([Vector2(413, 600), Vector2(600, 660)]),
	])
	_check(walks.route(Vector2(210, 600), Vector2(590, 660), 20.0, 20.0).is_empty(), "Ends wider than a ribbon width apart join only when both run on towards each other")
	# A closer parallel neighbour the end merely passes must not suppress the
	# real T join beyond it: eligibility is judged before distance.
	walks.replace([
		PackedVector2Array([Vector2(200, 300), Vector2(800, 300)]),
		PackedVector2Array([Vector2(500, 308), Vector2(500, 500)]),
		PackedVector2Array([Vector2(504, 200), Vector2(504, 460)]),
	])
	_check(Array(walks._nodes).any(func(node: Vector2) -> bool: return node.distance_to(Vector2(500, 300)) < 0.05), "A T end joins the perpendicular stroke beyond a closer parallel neighbour")
	_check(not walks.route(Vector2(500, 490), Vector2(210, 300), 20.0, 20.0).is_empty(), "The branch reaches the horizontal stroke past the parallel neighbour")
	# A dense row of near-miss T ends joins within the reported budget.
	var dense_paths: Array = [PackedVector2Array([Vector2(100, 300), Vector2(1200, 300)])]
	for i in 60:
		var stub_x := 140.0 + i * 18.0
		dense_paths.append(PackedVector2Array([Vector2(stub_x, 292), Vector2(stub_x, 200)]))
	walks.replace(dense_paths)
	_check(walks.graph_intersection_checks <= Walkways.MAX_INTERSECTION_CHECKS and not walks.route(Vector2(140, 210), Vector2(1100, 300), 20.0, 20.0).is_empty(), "A dense row of near-miss T ends joins within the reported intersection budget")


func _walkway_limits() -> void:
	await _fresh()
	var saved := Main.WorldStore.capture(_world)
	saved.walkways = [[[0, 0], [100000000, 0]]]
	var started := Time.get_ticks_msec()
	var valid := Main.WorldStore.validate(saved)
	_check(valid and Time.get_ticks_msec() - started < 2000, "An older long saved footpath still validates without a total-length rejection")
	var walks = _world._walkways
	walks.set_process(false)
	var dda_cells: Array = walks._segment_cells(Vector2(1, 65), Vector2(64, 64))
	_check(dda_cells.size() <= 4 and Vector2i(0, 1) in dda_cells and Vector2i(1, 1) in dda_cells, "DDA reaches the end cell at a cell corner without exhausting its budget")
	_check(not walks.can_add(PackedVector2Array([Vector2(0, 0), Vector2(Walkways.MAX_TOTAL_LENGTH + 1.0, 0)])), "A new footpath over the total-length limit is refused")
	started = Time.get_ticks_msec()
	walks.replace([PackedVector2Array([Vector2(0, 0), Vector2(100000000, 0)])])
	_check(walks._nodes.size() <= Walkways.MAX_GRAPH_NODES and Time.get_ticks_msec() - started < 3000, "An extreme live footpath keeps its index and graph bounded")
	var dense: Array = []
	for path_index in Walkways.MAX_PATHS:
		var points := PackedVector2Array()
		for i in 64: points.append(Vector2(300 + i * 0.1, 300))
		dense.append(points)
	started = Time.get_ticks_msec()
	walks.replace(dense)
	_check(Time.get_ticks_msec() - started < 3000 and walks._nodes.size() <= Walkways.MAX_GRAPH_NODES, "A dense pile of overlapping strokes hits the intersection budget quickly")
	_check(walks.graph_intersection_checks <= Walkways.MAX_INTERSECTION_CHECKS + 1, "The T-join scan adds no checks past the exhausted intersection budget on a dense pile")


## Exact cell walks of the footpath (Walkways) and crossing (CrossingRules) DDA: order,
## corner side cells, end cell, negative coordinates, no repeats, and the walk caps.
func _walkway_cell_walks() -> void:
	var walks := Walkways.new()
	_check(walks._segment_cells(Vector2(0, 0), Vector2(128, 128)) == [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 2)], "A footpath on an exact 45 degree corner walks both side cells before the diagonal")
	_check(walks._segment_cells(Vector2(64, 64), Vector2(64, 64)) == [Vector2i(1, 1)], "A zero-length footpath stays in its one cell")
	_check(walks._segment_cells(Vector2(0, 0), Vector2(64, 0)) == [Vector2i(0, 0), Vector2i(1, 0)], "A footpath ending exactly on a cell edge reaches the cell it touches")
	_check(walks._segment_cells(Vector2(-200, -30), Vector2(-10, -400)) == [Vector2i(-4, -1), Vector2i(-3, -1), Vector2i(-3, -2), Vector2i(-3, -3), Vector2i(-2, -3), Vector2i(-2, -4), Vector2i(-2, -5), Vector2i(-1, -5), Vector2i(-1, -6), Vector2i(-1, -7)], "A footpath in negative coordinates walks the same cells in order")
	_check(CrossingRules._dda_cells(Vector2(0, 0), Vector2(128, 128), 128.0) == [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)], "A crossing walk on an exact 45 degree corner keeps its corner order and end cell")
	_check(CrossingRules._dda_cells(Vector2(-200, -30), Vector2(-10, -400), 128.0) == [Vector2i(-2, -1), Vector2i(-2, -2), Vector2i(-1, -2), Vector2i(-1, -3), Vector2i(-1, -4)], "A crossing walk in negative coordinates keeps its order")
	_check(CrossingRules._dda_cells(Vector2(0, 0), Vector2(64, 0), 128.0) == [Vector2i(0, 0)], "A crossing walk ending inside its first cell is that one cell")
	var diagonal := Vector2(60000.0 / sqrt(2.0), 60000.0 / sqrt(2.0))
	_check(not _has_repeated_cell(walks._segment_cells(Vector2.ZERO, diagonal)) and not _has_repeated_cell(CrossingRules._dda_cells(Vector2.ZERO, diagonal, 128.0)), "A long diagonal walk lists each cell once")
	var walk_beyond := Vector2((Walkways.MAX_SEGMENT_CELLS + 10) * Walkways.BUCKET, (Walkways.MAX_SEGMENT_CELLS + 10) * Walkways.BUCKET)
	var capped: Array = walks._segment_cells(Vector2.ZERO, walk_beyond)
	_check(capped.size() == 3 * Walkways.MAX_SEGMENT_CELLS + 2 and capped[-2] == Vector2i(Walkways.MAX_SEGMENT_CELLS, Walkways.MAX_SEGMENT_CELLS) and capped.back() == Vector2i(Walkways.MAX_SEGMENT_CELLS + 10, Walkways.MAX_SEGMENT_CELLS + 10), "An extreme footpath walk hits its cell budget and jumps to its end cell")
	var crossing_beyond := Vector2((CrossingRules.MAX_QUERY_CELLS + 10) * 128.0, (CrossingRules.MAX_QUERY_CELLS + 10) * 128.0)
	var capped_crossing: Array = CrossingRules._dda_cells(Vector2.ZERO, crossing_beyond, 128.0)
	_check(capped_crossing.size() == 3 * CrossingRules.MAX_QUERY_CELLS + 2 and capped_crossing[-2] == Vector2i(CrossingRules.MAX_QUERY_CELLS, CrossingRules.MAX_QUERY_CELLS) and capped_crossing.back() == Vector2i(CrossingRules.MAX_QUERY_CELLS + 10, CrossingRules.MAX_QUERY_CELLS + 10), "An extreme crossing walk hits its query budget and jumps to its end cell")
	walks.free()


func _has_repeated_cell(cells: Array) -> bool:
	var seen: Dictionary = {}
	for cell in cells:
		if seen.has(cell): return true
		seen[cell] = true
	return false


func _walkway_erase_laziness() -> void:
	await _fresh()
	var walks = _world._walkways
	walks.set_process(false)
	walks.replace([PackedVector2Array([Vector2(200, 300), Vector2(600, 300)])])
	var nodes_before: int = walks._nodes.size()
	var outside: bool = walks.erase(Vector2(200, 500), Vector2(200, 500), 30.0, false)
	_check(not outside and walks._nodes.size() == nodes_before and walks.paths.size() == 1, "The eraser outside a footpath rebuilds nothing")
	var nodes_unchanged: int = walks._nodes.size()
	var inside: bool = walks.erase(Vector2(400, 300), Vector2(400, 300), 30.0, false)
	_check(inside and walks.paths.size() == 2 and walks._nodes.size() == nodes_unchanged, "A dragged eraser updates the picture and postpones the graph")
	walks.refresh()
	_check(walks.route(Vector2(210, 300), Vector2(590, 300), 20.0, 20.0).is_empty(), "The released eraser rebuilds the split graph")
	walks.set_preview(PackedVector2Array([Vector2(100, 100), Vector2(200, 100)]))
	_world._walking_draw = true
	_world._walks_before = walks.paths.duplicate()
	_world._walk_erase_changed = false
	var nodes_after: int = walks._nodes.size()
	_world._cancel_interaction()
	_check(not _world._walking_draw and walks.preview.is_empty() and walks._nodes.size() == nodes_after, "Cancelling an unchanged eraser clears its preview without rebuilding")
	_world._tool = Action.WALKWAY
	_world._walking_draw = true
	_world._walk_points = PackedVector2Array([Vector2(700, 200)])
	_world._walk_tied = Vector2(700, 200)
	_world._walks_before = walks.paths.duplicate()
	walks.set_preview(PackedVector2Array([Vector2(700, 200), Vector2(710, 200)]))
	var count_before: int = walks.paths.size()
	_world._finish_walkway()
	_check(not _world._walking_draw and walks.preview.is_empty() and walks.paths.size() == count_before, "A rejected short stroke clears the preview")


func _walkway_clearance() -> void:
	await _fresh()
	var point := Vector2(400, 600)
	_check(_world._landscape.decoration_clear(point, 10.0), "Open meadow may carry decoration")
	_world._walkways.replace([PackedVector2Array([Vector2(300, 600), Vector2(500, 600)])])
	_check(not _world._landscape.decoration_clear(point, 10.0), "Vegetation keeps clear of a footpath in 2D")
	_check(_world._walkways.near_walkway(point, 4.0) and not _world._walkways.near_walkway(Vector2(400, 630), 4.0), "The footpath index answers around its course only")
	var cached := Vector2i(8, 12)
	_world._landscape._decor_cache[cached] = {"kind": "meadow", "items": []}
	_world._walkways.erase(Vector2(400, 600), Vector2(400, 600), 40.0)
	_check(not _world._landscape._decor_cache.has(cached) and _world._landscape._railside_dirty, "Removing a footpath invalidates cached meadow decorations")


## B1a: a footpath across asphalt gets a zebra; neither a forest track, a road
## bridge nor a junction does. A walking figure stops the approaching car.


## B1a: a footpath across asphalt gets a zebra; neither a forest track, a road
## bridge nor a junction does. A walking figure stops the approaching car.
func _walkway_road_crossings() -> void:
	await _fresh()
	var road := PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])
	_world._roads.replace([road])
	_world._traffic.adopt_network()
	_world._walkways.replace([PackedVector2Array([Vector2(640, 320), Vector2(640, 480)])])
	_check(_world._walkways.crossings.roads.size() == 1, "A footpath across asphalt gets one zebra crossing")
	_check(not _world._walkways._zebra_buckets.is_empty(), "Zebra points are hashed for the walking figures")
	if _world._walkways.crossings.roads.size() != 1: return
	var zebra: Dictionary = _world._walkways.crossings.roads[0]
	_check(zebra.point.distance_to(Vector2(640, 400)) < 1.0 and absf(zebra.offset - 440.0) < 1.0, "The zebra sits exactly where the courses meet on the road")
	var data := Main.WorldStore.capture(_world)
	_check(not data.has("walkway_road_crossings") and not data.has("crossings") and data.walkways.size() == 1, "Derived zebra crossings are never saved")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._walkways.crossings.roads.size() == 1, "A loaded footpath finds its zebra again")
	# A preview stroke is not worth a full crossing rebuild on every finger move.
	var rebuilds: int = _world._walkways.crossing_rebuilds
	_world._streams.set_preview(PackedVector2Array([Vector2(500, 500), Vector2(600, 500)]))
	_check(_world._walkways.crossing_rebuilds == rebuilds, "A stream preview does not rebuild footpath crossings")
	_world._roads.set_preview([PackedVector2Array([Vector2(500, 520), Vector2(700, 520)])])
	_check(_world._walkways.crossing_rebuilds == rebuilds, "A road preview does not rebuild footpath crossings")
	_world._streams.set_preview(PackedVector2Array())
	_world._roads.set_preview([])
	# A season switch must repaint the derived crossing layer (winter bars).
	var redraws: int = _world._walkways.crossing_redraws
	_world._set_season("winter")
	_check(_world._walkways.crossing_redraws > redraws, "A season switch repaints the derived crossings")
	_world._set_season("summer")
	_world._roads.add_forest(PackedVector2Array([Vector2(500, 400), Vector2(800, 400)]))
	_world._roads.refresh()
	_check(_world._walkways.crossings.roads.is_empty(), "A forest track without asphalt gets no zebra")
	_world._roads.set_forest([])
	_world._roads.replace([road, PackedVector2Array([Vector2(660, 400), Vector2(660, 300)])])
	_world._roads.refresh()
	_check(_world._walkways.crossings.roads.is_empty(), "No zebra right at a junction")
	_world._roads.replace([road])
	_world._streams.replace([PackedVector2Array([Vector2(640, 300), Vector2(640, 500)])])
	_check(_world._walkways.crossings.roads.is_empty(), "No zebra on a road bridge over water")
	_world._streams.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(500, 404), Vector2(800, 396)])])
	_check(_world._walkways.crossings.roads.is_empty(), "A footpath running along a road is not a crossing")
	# A car approaching a zebra with a figure on it stops outside the stripes and
	# drives on as soon as the walker has left.
	_world._walkways.replace([PackedVector2Array([Vector2(640, 320), Vector2(640, 480)])])
	_world._roads.replace([road])
	_world._traffic.adopt_network()
	_world._place_car(Vector2(520, 413))
	_check(_world._cars.size() == 1, "A car stands on the road for the zebra check")
	if _world._cars.is_empty(): return
	var car = _world._cars[0]
	car.stopped = false
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	_world._cargo_layer.add_child(walker)
	walker.place(_world._cargo_layer, Vector2(640, 372), false)
	_world._cargo.append(walker)
	walker.walk_goal = {"node": null, "slot": "door"}
	walker.walk_to(Vector2(640, 470), 20.0)
	_world._walks._walkers.append(walker)
	_check(_world._walkways.occupied_road_crossings().size() == 1, "A walking figure marks the zebra as occupied")
	for i in 300: _world._traffic.step(1.0 / 60.0)
	_check(car.position.x < 628.0 and car.speed < 2.0, "The car brakes and waits before the zebra")
	var waiting_at: float = car.position.x
	for i in 120: _world._traffic.step(1.0 / 60.0)
	_check(absf(car.position.x - waiting_at) < 1.0, "A waiting car never creeps onto the stripes")
	walker.place(_world._cargo_layer, Vector2(640, 560), false)
	_check(_world._walkways.occupied_road_crossings().is_empty(), "The zebra is free after the figure has passed")
	for i in 300: _world._traffic.step(1.0 / 60.0)
	_check(car.position.x > 670.0, "Once nobody crosses, the car drives on without a delay")
	# An oblique footpath steps the zebra bars along the road and stops cars
	# before the staggered outer bar, even when the walker is on the shifted end.
	_world._walkways.replace([PackedVector2Array([Vector2(560, 320), Vector2(720, 480)])])
	_check(_world._walkways.crossings.roads.size() == 1, "An oblique footpath across asphalt gets one stepped zebra")
	if _world._walkways.crossings.roads.size() == 1:
		var oblique: Dictionary = _world._walkways.crossings.roads[0]
		_check(absf(oblique.shift + 1.0) < 0.05 and oblique.half > Walkways.WIDTH * 0.65 and oblique.stop_half > oblique.half + 15.0, "An oblique zebra records its step shift and widened stop footprint")
		walker.place(_world._cargo_layer, Vector2(612, 372), false)
		walker.walk_goal = {"node": null, "slot": "door"}
		walker.walk_to(Vector2(700, 460), 20.0)
		_check(_world._walkways.occupied_road_crossings().size() == 1, "A walker on the shifted approach of an oblique zebra occupies it")
		_world._place_car(Vector2(440, 413))
		var oblique_car = _world._cars[-1]
		oblique_car.stopped = false
		for i in 300: _world._traffic.step(1.0 / 60.0)
		_check(oblique_car.position.x + oblique_car.body_half_length() <= oblique.point.x - oblique.stop_half + 2.0 and oblique_car.speed < 2.0, "A car stops before the staggered outer stripe of an oblique zebra")


## B1b: board crossing over a ground rail, never under a bridge, in a tunnel or
## beside a gated road crossing. A figure waits for a train and then crosses.


## B1b: board crossing over a ground rail, never under a bridge, in a tunnel or
## beside a gated road crossing. A figure waits for a train and then crosses.
func _walkway_rail_crossings() -> void:
	await _fresh()
	_stroke([Vector2(200, 400), Vector2(1100, 400)])
	_world._walkways.replace([PackedVector2Array([Vector2(640, 320), Vector2(640, 480)])])
	_check(_world._walkways.crossings.rails.size() == 1, "A footpath across a ground rail gets one board crossing")
	if _world._walkways.crossings.rails.size() != 1: return
	var first_board: Dictionary = _world._walkways.crossings.rails[0]
	_check(first_board.point.distance_to(Vector2(640, 400)) < 1.0 and first_board.deck_half > Main.Track.BED_HALF, "The board deck spans the rail bed")
	_world._roads.replace([PackedVector2Array([Vector2(640, 260), Vector2(640, 540)])])
	_world._roads.refresh()
	_check(_world._walkways.crossings.rails.is_empty(), "A board crossing gives way to a gated road crossing")
	_world._roads.replace([])
	_world._roads.refresh()
	_world._streams.replace([PackedVector2Array([Vector2(640, 280), Vector2(640, 520)])])
	_check(_world._walkways.crossings.rails.is_empty(), "No board crossing under a railway bridge over a stream")
	_world._streams.replace([])
	_tool(Action.TUNNEL)
	_stroke([Vector2(640, 400)])
	_check(not _world._features.filter(func(feature): return feature.kind == "tunnel").is_empty(), "The tunnel fixture stands on the rail")
	_world._walkways.refresh_crossings()
	_check(_world._walkways.crossings.rails.is_empty(), "No board crossing inside a tunnel")
	# Waiting for a train: the figure stands before the rails and goes on after it.
	await _fresh()
	_stroke([Vector2(200, 400), Vector2(1100, 400)])
	_world._walkways.replace([PackedVector2Array([Vector2(640, 320), Vector2(640, 480)])])
	_tool(Action.TRAIN)
	_stroke([Vector2(420, 400)])
	var train = _world._trains[0]
	train.set_process(false)
	train.park_at(300)
	train.honk()
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, Vector2(640, 340), false)
	_world._cargo.append(person)
	person.walk_goal = {"node": null, "slot": "door"}
	var walks = _world._walks
	walks.set_process(false)
	var board: Dictionary = _world._walkways.crossings.rails[0]
	_check(_world._walkways.rail_wait(Vector2(640, 340), Vector2(640, 460)), "A nearing train holds the figure before the boards")
	_check(_world._walkways.rail_wait(Vector2(640, 310), Vector2(640, 470)), "A long step crossing the boards is checked as a whole")
	# A stopped train physically standing on the crossing still blocks; one
	# stopped well before it does not. A figure already on the boards goes on.
	train.set_stopped(true)
	train.park_at(board.track_offset)
	_check(_world._walkways.rail_wait(Vector2(640, 340), Vector2(640, 460)), "A stopped train straddling the boards holds the figure")
	_check(_world._walkways.rail_wait(Vector2(640, 320), Vector2(640, 540)), "A step from -80 to +140 still tests the stopped train")
	var one_before: Vector2 = board.point - board.direction * (board.deck_half + 1.0)
	_check(_world._walkways.rail_wait(one_before, board.point + board.direction * 20.0), "A figure one unit before the deck still waits")
	_check(not _world._walkways.rail_wait(board.point + board.axis.orthogonal() * 5.0, board.point + board.axis.orthogonal() * 40.0), "A figure already on the boards finishes its crossing")
	train.park_at(board.track_offset - 300.0)
	_check(not _world._walkways.rail_wait(Vector2(640, 340), Vector2(640, 460)), "A stopped train short of the boards does not hold the figure")
	train.park_at(300)
	train.honk()
	walks._step(person, {}, [Vector2(640, 460)], 0)
	Support.advance_animations(self, 0.3)
	_check(person.position.y < 344.0, "The waiting figure stays calmly outside the rails")
	_world._trains.erase(train)
	train.queue_free()
	Support.advance_animations(self, 0.3)
	await process_frame
	Support.advance_animations(self, 0.3)
	_check(person.position.y > 346.0, "With the rail clear the figure walks on to its goal")
	# A raised bridge ramp is not a place for boards, while a level rail farther
	# from the ramp still gets them.
	await _fresh()
	_stroke([Vector2(200, 400), Vector2(1100, 400)])
	_world._streams.replace([PackedVector2Array([Vector2(640, 280), Vector2(640, 520)])])
	_world._walkways.replace([PackedVector2Array([Vector2(740, 320), Vector2(740, 480)])])
	_check(_world._walkways.crossings.rails.is_empty(), "No board crossing on a raised railway bridge ramp")
	_world._streams.replace([])
	_world._walkways.replace([PackedVector2Array([Vector2(950, 320), Vector2(950, 480)])])
	_check(_world._walkways.crossings.rails.size() == 1, "A rail far from the bridge ramp keeps its board crossing")
	# An oblique crossing needs longer boards along the rail so the walker stays
	# on them for the whole width of the footpath.
	await _fresh()
	_stroke([Vector2(640, 300), Vector2(640, 500)])
	var thirty := Vector2(0.5, 0.8660254)
	_world._walkways.replace([PackedVector2Array([Vector2(640, 400) - thirty * 100.0, Vector2(640, 400) + thirty * 100.0])])
	_check(_world._walkways.crossings.rails.size() == 1, "An oblique footpath still gets one board crossing")
	var oblique: Dictionary = _world._walkways.crossings.rails[0]
	var oblique_sine: float = absf(oblique.axis.cross(oblique.direction))
	var edge: Vector2 = oblique.point + oblique.direction * (oblique.deck_half / oblique_sine)
	_check(absf(oblique.shift) > 1.0 and _world._walkways.crossing_height_at(edge) > 0.03, "The sheared board footprint covers the walkway at the rail edge")
	_tool(Action.TRAIN)
	_stroke([Vector2(640, 400)])
	var oblique_train = _world._trains[0]
	oblique_train.set_process(false)
	oblique_train.set_stopped(true)
	oblique_train.park_at(oblique.track_offset)
	_check(_world._walkways.rail_wait(oblique.point - oblique.direction * 80.0, oblique.point + oblique.direction * 140.0), "An oblique crossing still waits for a train")


## B2: a plank footbridge over a stream, with a height for the walking figure;
## a deep lake is not bridged.


## B2: a plank footbridge over a stream, with a height for the walking figure;
## a deep lake is not bridged.
func _walkway_footbridges() -> void:
	await _fresh()
	_world._streams.replace([PackedVector2Array([Vector2(640, 300), Vector2(640, 500)])])
	_world._walkways.replace([PackedVector2Array([Vector2(500, 400), Vector2(780, 400)])])
	_check(_world._walkways.crossings.bridges.size() == 1, "A footpath over a stream gets one wooden footbridge")
	if _world._walkways.crossings.bridges.size() != 1: return
	var bridge: Dictionary = _world._walkways.crossings.bridges[0]
	var heights: PackedFloat32Array = bridge.heights
	_check(heights[heights.size() / 2] > 0.04 and heights[0] < 0.01, "The footbridge rises over the water and meets both banks")
	_check(_world._walkways.crossing_height_at(Vector2(640, 400)) > 0.04, "A figure on the planks is lifted to the deck")
	_check(_world._walkways.crossing_height_at(Vector2(520, 400)) < 0.0, "Off the bridge the figure walks on the ground")
	var lake := PackedVector2Array([Vector2(590, 350), Vector2(690, 350), Vector2(690, 450), Vector2(590, 450)])
	_world._streams.lakes = [lake]
	_world._streams.refresh()
	_world._walkways.replace([PackedVector2Array([Vector2(500, 400), Vector2(780, 400)])])
	_check(_world._walkways.crossings.bridges.is_empty(), "A deep lake is not crossed by a wooden footbridge")
	_check(_world._walkways.route(Vector2(500, 400), Vector2(780, 400), 40.0, 40.0).is_empty(), "The walk graph has no edge across deep lake water")
	# A walkway running along a stream must not become a kilometre of planks.
	await _fresh()
	_world._streams.replace([PackedVector2Array([Vector2(0, 400), Vector2(20000, 400)])])
	_world._walkways.replace([PackedVector2Array([Vector2(0, 400), Vector2(20000, 400)])])
	_check(_world._walkways.crossings.bridges.is_empty(), "A long parallel stream does not create an endless footbridge")
	# Eight shallow ~196-unit decks fit the total length and plank/post budgets;
	# every accepted bridge keeps its whole deck.
	await _fresh()
	_world._streams.replace([PackedVector2Array([Vector2(1000, 0), Vector2(1000, 20000)])])
	var shallow := Vector2(sin(deg_to_rad(36.0)), cos(deg_to_rad(36.0)))
	var shallow_paths: Array = []
	for index in 8:
		var center := Vector2(1000, 1000 + index * 2000)
		shallow_paths.append(PackedVector2Array([center - shallow * 120.0, center + shallow * 120.0]))
	_world._walkways.replace(shallow_paths)
	var planks := 0
	var posts := 0
	for each_bridge in _world._walkways.crossings.bridges:
		planks += CrossingRules.bridge_planks(each_bridge)
		posts += CrossingRules.bridge_posts(each_bridge)
	_check(_world._walkways.crossings.bridges.size() == 8 and planks <= CrossingRules.MAX_DRAW_PLANKS and posts <= CrossingRules.MAX_DRAW_POSTS, "Eight shallow footbridges are accepted whole within the plank and post budgets")


## B2 lake guard: the tool refuses a path over a lake with a quiet Czech notice,
## an older saved path still loads, and a pier entry on the shore keeps working.


## B2 lake guard: the tool refuses a path over a lake with a quiet Czech notice,
## an older saved path still loads, and a pier entry on the shore keeps working.
func _walkway_lake_guard() -> void:
	await _fresh()
	var shore := PackedVector2Array([Vector2(350, 210), Vector2(930, 210), Vector2(930, 550), Vector2(350, 550)])
	_world._streams.lakes = [shore]
	_world._streams.refresh()
	_tool(Action.WALKWAY)
	_stroke([Vector2(300, 380), Vector2(1000, 380)])
	_check(_world._walkways.paths.is_empty() and _world._toolbar._play_notice.visible and _world._toolbar._play_notice.text.contains("jezero"), "Drawing over a deep lake is refused with a quiet notice")
	_check(_world._walkways.crosses_lake(PackedVector2Array([Vector2(300, 380), Vector2(1000, 380)])), "The lake guard recognises the deep water under the stroke")
	# An older save with such a path stays loadable; only its walk graph and 3D
	# surface omit the water part.
	var data := Main.WorldStore.capture(_world)
	data.walkways = [[[300, 380], [1000, 380]]]
	_check(Main.WorldStore.validate(data), "An older saved footpath across a lake still validates")
	await _fresh()
	_world._streams.lakes = [shore]
	Main.WorldStore.restore(_world, data)
	_check(_world._walkways.paths.size() == 1, "The old footpath across the lake loads instead of refusing the world")
	_check(_world._walkways.route(Vector2(300, 380), Vector2(1000, 380), 40.0, 40.0).is_empty(), "Walking never leads across the deep water of an old save")
	_check(not _world._walkways.route(Vector2(300, 380), Vector2(340, 380), 40.0, 40.0).is_empty(), "The dry west shore of an old lake path stays walkable")
	_check(not _world._walkways.route(Vector2(960, 380), Vector2(1000, 380), 40.0, 40.0).is_empty(), "The dry east shore of an old lake path stays walkable")
	_world._streams.erase(Vector2(640, 380), Vector2(640, 380), 420.0)
	_check(_world._streams.lakes.is_empty(), "The water eraser removes the whole lake")
	_check(not _world._walkways.route(Vector2(300, 380), Vector2(1000, 380), 40.0, 40.0).is_empty(), "Erasing the lake makes the same footpath walkable again")
	# A tiny lake notch on a very long segment is measured in map units, not by a
	# dimensionless ratio that would swallow it.
	await _fresh()
	var notch := PackedVector2Array([Vector2(100000, 390), Vector2(100015, 390), Vector2(100015, 410), Vector2(100000, 410)])
	_world._streams.lakes = [notch]
	_world._streams.refresh()
	_world._walkways.replace([PackedVector2Array([Vector2(0, 400), Vector2(200000, 400)])])
	_check(_world._walkways.route(Vector2(0, 400), Vector2(200000, 400), 40.0, 40.0).is_empty(), "A 15-unit lake notch cuts a 200000-unit footpath segment")
	# Even an approximate join of two path ends must not bridge a narrow lake.
	await _fresh()
	var narrow := PackedVector2Array([Vector2(598, 300), Vector2(602, 300), Vector2(602, 500), Vector2(598, 500)])
	_world._streams.lakes = [narrow]
	_world._streams.refresh()
	_world._walkways.replace([PackedVector2Array([Vector2(500, 400), Vector2(596, 400)]), PackedVector2Array([Vector2(604, 400), Vector2(700, 400)])])
	_check(_world._walkways.route(Vector2(500, 400), Vector2(700, 400), 10.0, 10.0).is_empty(), "Approximate path ends never join across a lake")
	# A pier stands on the shore and its entry stays reachable by foot.
	await _fresh()
	_world._streams.lakes = [shore]
	_world._streams.refresh()
	_tool(Action.PIER)
	_stroke([Vector2(350, 350)])
	var piers: Array = _world._features.filter(func(feature): return feature.kind == "pier")
	_check(piers.size() == 1, "A pier stands on the lake shore")
	if piers.is_empty(): return
	var entry: Vector2 = piers[0].entry_point()
	_world._walkways.replace([PackedVector2Array([Vector2(200, 350), entry])])
	_check(not _world._walkways.crosses_lake(PackedVector2Array([Vector2(200, 350), entry])), "The shore and the pier entry are not deep water")
	_check(not _world._walkways.route(Vector2(200, 350), entry, 40.0, 30.0).is_empty(), "A footpath to the pier entry stays walkable")
	# A new lake under an active walk interrupts it before the figure enters water.
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	var park: Array = _world._features.filter(func(feature): return feature.kind == "playground")
	if park.is_empty(): return
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, Vector2(300, 400), false)
	_world._cargo.append(person)
	person.wish = "playground"
	_world._walkways.replace([PackedVector2Array([Vector2(300, 400), Vector2(620, 600), park[0].to_global(Vector2(0, 115.0))])])
	var walks = _world._walks
	walks.set_process(false)
	_check(walks.start(person), "The figure sets off across the dry footpath")
	var new_lake := PackedVector2Array([Vector2(400, 460), Vector2(520, 460), Vector2(520, 580), Vector2(400, 580)])
	_world._streams.lakes = [new_lake]
	_world._streams.refresh()
	_world._walkways.refresh()
	walks.reroute_all()
	_check(person.walk_goal.is_empty() and not person.is_moving(), "A lake under an active route stops the figure instead of walking into water")
	# Cancelling a water eraser brings the lake back and must also restore the
	# blocked graph and reroute the figure.
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	var park2: Array = _world._features.filter(func(feature): return feature.kind == "playground")
	if park2.is_empty(): return
	var cancelled_walker := Main.Cargo.new()
	cancelled_walker.character_kind = "person"
	_world._cargo_layer.add_child(cancelled_walker)
	cancelled_walker.place(_world._cargo_layer, Vector2(300, 400), false)
	_world._cargo.append(cancelled_walker)
	cancelled_walker.wish = "playground"
	_world._walkways.replace([PackedVector2Array([Vector2(300, 400), Vector2(620, 600), park2[0].to_global(Vector2(0, 115.0))])])
	var cancel_walks = _world._walks
	cancel_walks.set_process(false)
	_check(cancel_walks.start(cancelled_walker), "The figure sets off before the water eraser is cancelled")
	_world._streaming = true
	_world._streams_before = _world._streams.paths.duplicate()
	_world._lakes_before = [PackedVector2Array([Vector2(400, 460), Vector2(520, 460), Vector2(520, 580), Vector2(400, 580)])]
	_world._streams.lakes = []
	_world._streams.refresh()
	_world._walkways.refresh()
	_world._cancel_interaction()
	_check(_world._streams.lakes.size() == 1, "Cancelling the water eraser restores the erased lake")
	_check(cancelled_walker.walk_goal.is_empty() and not cancelled_walker.is_moving(), "Cancelling the water eraser reroutes the figure away from the restored water")
	# Erasing the footpath under a walking figure: the figure stops at the gap and does not walk across the erased place
	# over the grass (the far footpath lies beyond REACH_START).
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	var park3 = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var erased_walker := Main.Cargo.new()
	erased_walker.character_kind = "person"
	_world._cargo_layer.add_child(erased_walker)
	erased_walker.place(_world._cargo_layer, Vector2(430, 481), false)
	_world._cargo.append(erased_walker)
	erased_walker.wish = "playground"
	_world._walkways.replace([PackedVector2Array([Vector2(300, 400), Vector2(620, 600), park3.to_global(Vector2(0, 115.0))])])
	var erase_walks = _world._walks
	erase_walks.set_process(false)
	_check(erase_walks.start(erased_walker), "The figure sets off along the footpath before it is erased")
	_tool(Action.WALKWAY_ERASE)
	_stroke([Vector2(440, 480), Vector2(480, 520)])
	_check(_world._walkways.paths.size() == 2, "The eraser cuts the footpath in two")
	_check(erased_walker.walk_goal.is_empty() and not erased_walker.is_moving(), "Erasing the footpath under a walking figure stops it at the gap")


## P1: an old saved world with a 100-million-unit stroke must find its crossings
## and footbridges immediately, not scan the whole stroke. The first rebuild is
## guarded by counts of its work, which do not depend on the speed of the machine.


## P1: an old saved world with a 100-million-unit stroke must find its crossings
## and footbridges immediately, not scan the whole stroke. The first rebuild is
## guarded by counts of its work, which do not depend on the speed of the machine.
func _walkway_crossing_budgets() -> void:
	await _fresh()
	_world._roads.replace([PackedVector2Array([Vector2(100, -100), Vector2(100, 200)])])
	_world._traffic.adopt_network()
	_stroke([Vector2(200, 0), Vector2(200, 300)])
	_world._streams.replace([PackedVector2Array([Vector2(300, 0), Vector2(300, 400)])])
	_replace_within_budget("extreme saved footpath", Vector2.ZERO, Vector2.ONE * 100000000.0, 25000, 16400)
	var crossings: Dictionary = _world._walkways.crossings
	_check(crossings.roads.size() == 1, "The extreme path finds its near zebra")
	_check(crossings.rails.size() == 1, "The extreme path finds its near board deck")
	_check(crossings.bridges.size() == 1, "The extreme path finds its near footbridge")
	_check(crossings.roads.size() <= 64 and crossings.rails.size() <= 64 and crossings.bridges.size() <= 32, "Crossing outputs stay under their fixed caps")
	# A long diagonal must reach a crossing at its far end, not exhaust the
	# rectangular cell budget halfway.
	await _fresh()
	_world._roads.replace([PackedVector2Array([Vector2(100000, 99900), Vector2(100000, 100100)])])
	_world._traffic.adopt_network()
	_replace_within_budget("long diagonal", Vector2.ZERO, Vector2(100000, 100000), 4800, 9000)
	_check(_world._walkways.crossings.roads.size() == 1, "A long diagonal finds the crossing at its far end")


## Replaces the footpaths by one stroke and checks the work of that first rebuild:
## index steps and cells, graph nodes, cuts and intersection checks, and the part
## of the stroke searched for crossings (a few cells around roads, rails and
## water; a scan of the whole stroke would be thousands of times more).
## The time limit is only a coarse backstop, far above any machine's normal time.


## Replaces the footpaths by one stroke and checks the work of that first rebuild:
## index steps and cells, graph nodes, cuts and intersection checks, and the part
## of the stroke searched for crossings (a few cells around roads, rails and
## water; a scan of the whole stroke would be thousands of times more).
## The time limit is only a coarse backstop, far above any machine's normal time.
func _replace_within_budget(subject: String, from: Vector2, to: Vector2, index_budget: int, node_budget: int) -> void:
	var walks = _world._walkways
	var started := Time.get_ticks_msec()
	walks.replace([PackedVector2Array([from, to])])
	var elapsed := Time.get_ticks_msec() - started
	var steps := 0
	for cells in walks._segment_cells_list: steps += cells.size()
	_check(steps <= index_budget and walks._index_cells <= index_budget, "The index of the %s stays within its budget (%d steps, %d cells)" % [subject, steps, walks._index_cells])
	_check(walks._nodes.size() <= node_budget and walks.graph_cuts <= node_budget and walks.graph_intersection_checks <= 100, "The graph of the %s stays within its budget (%d nodes, %d cuts, %d checks)" % [subject, walks._nodes.size(), walks.graph_cuts, walks.graph_intersection_checks])
	_check(Walkways.Crossings.searched_cells <= 64 and Walkways.Crossings.searched_water <= 600.0, "Crossings of the %s are searched only near their obstacles (%d cells, %d units of water)" % [subject, Walkways.Crossings.searched_cells, Walkways.Crossings.searched_water])
	_check(elapsed < 10000, "The first rebuild of the %s finishes (%d ms)" % [subject, elapsed])


## P2: a bus stop just behind a zebra must not pull the bus onto the stripes, and
## a vehicle already on the zebra is allowed to clear it.


## P2: a bus stop just behind a zebra must not pull the bus onto the stripes, and
## a vehicle already on the zebra is allowed to clear it.
func _walkway_zebra_priority() -> void:
	await _fresh()
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)])])
	_world._traffic.adopt_network()
	_world._walkways.replace([PackedVector2Array([Vector2(640, 320), Vector2(640, 480)])])
	_tool(Action.BUS_STOP)
	_stroke([Vector2(730, 413)])
	_tool(Action.BUS_STOP)
	_stroke([Vector2(550, 387)])
	var stops: Array = _world._features.filter(func(feature): return feature.kind == "bus_stop")
	_check(stops.size() == 2, "Two bus stops stand behind the zebra in both directions")
	var buses: Array = []
	for stop in stops:
		var bus := Main.RoadCar.new()
		bus.kind = "bus"
		bus.world = _world
		bus.road = stop.road
		bus.offset = stop.dock_offset - stop.direction * 180.0
		bus.direction = stop.direction
		bus.color = Color("2e86ab")
		_world.add_child(bus)
		_world._cars.append(bus)
		buses.append(bus)
	_world._traffic.adopt_network()
	for bus in buses: bus.stopped = false
	var zebra: Dictionary = _world._walkways.crossings.roads[0]
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	_world._cargo_layer.add_child(walker)
	walker.place(_world._cargo_layer, Vector2(640, 372), false)
	_world._cargo.append(walker)
	walker.walk_goal = {"node": null, "slot": "door"}
	walker.walk_to(Vector2(640, 470), 20.0)
	_world._walks._walkers.append(walker)
	for i in 420: _world._traffic.step(1.0 / 60.0)
	var outside := true
	for bus in buses:
		if bus.direction > 0: outside = outside and bus.position.x + bus.body_half_length() <= zebra.point.x - zebra.half + 2.0
		else: outside = outside and bus.position.x - bus.body_half_length() >= zebra.point.x + zebra.half - 2.0
	_check(outside and buses.all(func(bus): return bus.speed < 2.0), "Buses stop with their noses before the zebra even with a stop behind it")
	walker.place(_world._cargo_layer, Vector2(640, 560), false)
	for i in 360: _world._traffic.step(1.0 / 60.0)
	var cleared := true
	for bus in buses:
		if bus.direction > 0: cleared = cleared and bus.position.x > zebra.point.x + 20.0
		else: cleared = cleared and bus.position.x < zebra.point.x - 20.0
	_check(cleared, "After the figure leaves, both buses drive on to their stops")
	# A car already on the stripes keeps going instead of stopping on them.
	var car := Main.RoadCar.new()
	car.kind = "car"
	car.world = _world
	car.road = 0
	car.offset = zebra.offset
	car.direction = 1
	car.color = Color("2e86ab")
	_world.add_child(car)
	_world._cars.append(car)
	_world._traffic.adopt_network()
	car.stopped = false
	var returning := Main.Cargo.new()
	returning.character_kind = "person"
	_world._cargo_layer.add_child(returning)
	returning.place(_world._cargo_layer, Vector2(640, 372), false)
	_world._cargo.append(returning)
	returning.walk_goal = {"node": null, "slot": "door"}
	returning.walk_to(Vector2(640, 470), 20.0)
	_world._walks._walkers.append(returning)
	for i in 240: _world._traffic.step(1.0 / 60.0)
	_check(car.position.x > zebra.point.x + 40.0, "A vehicle already on the zebra clears it without stopping")
	# Two short roads far apart must be found without walking the empty distance.
	await _fresh()
	_world._roads.replace([PackedVector2Array([Vector2(100, 200), Vector2(100, 400)]), PackedVector2Array([Vector2(600000, 200), Vector2(600000, 400)])])
	_world._traffic.adopt_network()
	_replace_within_budget("path between two distant roads", Vector2(0, 300), Vector2(600100, 300), 8300, 16400)
	_check(_world._walkways.crossings.roads.size() == 2, "Two short roads far apart are both found")
	# A bridge crossing the loop seam also has to hide a zebra at offset zero.
	await _fresh()
	var loop := PackedVector2Array([Vector2(300, 300), Vector2(900, 300), Vector2(900, 600), Vector2(300, 600), Vector2(300, 300)])
	_world._roads.replace([loop])
	_world._traffic.adopt_network()
	_world._walkways.replace([PackedVector2Array([Vector2(240, 300), Vector2(360, 300)])])
	var loop_length: float = _world._roads.network.curves[0].get_baked_length()
	_world._roads.bridges = [{"road": 0, "interval": Vector2(loop_length - 40.0, loop_length + 40.0)}]
	_world._walkways.refresh_crossings()
	_check(_world._walkways.crossings.roads.is_empty(), "A bridge across the loop seam hides the zebra at offset zero")


func _walking_presentation() -> void:
	await _fresh()
	var figure := Main.Cargo.new()
	figure.character_kind = "person"
	_world._cargo_layer.add_child(figure)
	figure.place(_world._cargo_layer, Vector2(200, 300), false)
	_world._cargo.append(figure)
	figure.walk_to(Vector2(400, 300), 2.0)
	Support.advance_animations(self, 1.0)
	_check(absf(figure.position.y - 300.0) < 0.01 and figure.position.x > 250.0 and figure.position.x < 360.0, "A walk moves the figure smoothly along the route without a vertical offset")
	_check(figure.hop_height() > 0.01, "The step bounce becomes 3D height")
	_check(absf(figure.rotation) < 0.001, "The 2D figure stays upright while walking")
	_check(absf(figure.walk_heading()) < 0.01, "Walking east keeps the heading east")
	var pose = _world.world_state.read_payloads().filter(func(item): return item.id == figure.get_instance_id())[0]
	_check(pose.hop > 0.01 and is_equal_approx(pose.heading, 0.0), "The 3D pose gets the walking height and direction")
	Support.settle_animations(self)
	Support.advance_animations(self, 0.05)
	Support.advance_animations(self, 0.2)
	_check(figure.position.distance_to(Vector2(400, 300)) < 0.01 and figure.hop_height() < 0.001, "The walk ends exactly on the target without a leftover bounce")
	_check(is_nan(figure.walk_heading()), "A stopped figure returns to its resting heading")
	var stopped_pose = _world.world_state.read_payloads().filter(func(item): return item.id == figure.get_instance_id())[0]
	_check(is_nan(stopped_pose.heading), "The rest pose lets the 3D model use its resting rotation")
	var turn := (Vector2(300, 200) - figure.position).angle()
	figure.walk_to(Vector2(300, 200), 2.0)
	Support.advance_animations(self, 0.5)
	_check(absf(angle_difference(figure.walk_heading(), turn)) < 0.01 and absf(figure.rotation) < 0.001, "A new direction turns the heading but never the 2D drawing")
	Support.settle_animations(self)
	# A rotated platform must give a world heading while the 2D figure stays upright;
	# a later place (boarding) clears it consistently with saving and loading.
	var holder := Node2D.new()
	holder.rotation = PI * 0.5
	_world._cargo_layer.add_child(holder)
	figure.place(holder, Vector2.ZERO, false)
	figure.rotation = -holder.global_rotation
	figure.walk_to(Vector2(0, 100), 1.0)
	Support.advance_animations(self, 0.2)
	_check(absf(angle_difference(figure.walk_heading(), PI)) < 0.01 and absf(figure.global_rotation) < 0.001, "A walk on a rotated parent keeps a world heading and an upright 2D figure")
	figure.place(_world._cargo_layer, Vector2(200, 300), false)
	_check(is_nan(figure.walk_heading()), "Placing the figure clears the walk heading")
	holder.queue_free()
	# The step phase carries over from one route segment to the next instead of
	# restarting its bounce at every node.
	var chained := Main.Cargo.new()
	chained.character_kind = "person"
	_world._cargo_layer.add_child(chained)
	chained.place(_world._cargo_layer, Vector2(200, 400), false)
	_world._cargo.append(chained)
	chained.walk_to(Vector2(350, 400), 1.0, func() -> void: chained.walk_to(Vector2(500, 400), 1.0))
	Support.advance_animations(self, 1.05)
	_check(chained.is_moving() and absf(chained._walk_phase_start) > 0.01, "The step phase continues across short route segments")
	Support.settle_animations(self)


func _gardens() -> void:
	await _fresh()
	await preload("res://tests/garden_checks.gd").run(self)


func _playgrounds() -> void:
	await _fresh()
	await preload("res://tests/playground_checks.gd").run(self)


func _observatory_visits() -> void:
	await preload("res://tests/observatory_figures_checks.gd").run(self)


func _house_doors() -> void:
	await _fresh()
	await preload("res://tests/house_door_checks.gd").run(self)


func _structures_and_houses() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	var toolbar = _world._toolbar
	var options := [Action.CROSSING, Action.TUNNEL, Action.BRIDGE]
	for i in options.size():
		_control_tap(Action.RAIL_TOOLS, i % 2 == 0)
		await process_frame
		_check(toolbar.group_menu_open(Action.RAIL_TOOLS) and options[i] not in Main.Toolbar.TOOLS, "Structures live in dropdown rather than separate main buttons")
		_control_tap(options[i], i % 2 == 0)
		_check(_world._tool == options[i] and not toolbar.picker_open() and toolbar._buttons[Action.RAIL_TOOLS].icon_action == Main.Toolbar.GROUP_ICONS[Action.RAIL_TOOLS], "Mouse or touch chooses and remembers structure tool")
		_stroke([Vector2(350 + i * 300, 430)])
	_check(_world._features.map(func(feature): return feature.kind) == ["crossing", "tunnel", "bridge"], "Grouped structure tools retain original placement behavior")
	await _fresh()
	toolbar = _world._toolbar
	var house_actions := [Action.COTTAGE, Action.TOWNHOUSE, Action.FARM]
	for i in house_actions.size():
		_control_tap(Action.PLACES, i % 2 == 1)
		await process_frame
		_control_tap(house_actions[i], i % 2 == 1)
		_check(_world._tool == house_actions[i] and not toolbar.picker_open(), "House dropdown chooses distinct building type")
		_stroke([Vector2(250 + i * 240, 240)])
		_check(_world._features[-1].is_house() and _world._features[-1].attached_track == null and _world._tool == Action.HAND, "Place house freely without needing a railway")
	_check(_world._features.map(func(feature): return feature.kind) == ["cottage", "townhouse", "farm"], "All three house styles coexist")
	var cottage = _world._features[0]
	var origin: Vector2 = cottage.position
	_stroke([origin + Vector2(8, -15), origin + Vector2(98, 25)])
	_check(cottage.position.is_equal_approx(origin + Vector2(90, 40)) and _world._features.size() == 3, "Normal track tool moves existing house and preserves grabbed spot")
	_world._undo_last_track()
	_check(cottage.position == origin, "Undo restores original house position")
	_world._redo_last_action()
	_check(cottage.position.is_equal_approx(origin + Vector2(90, 40)), "Redo restores moved house without duplication")
	var committed: Vector2 = cottage.position
	_mouse(true, _screen(committed))
	var motion := InputEventMouseMotion.new()
	motion.position = _screen(Vector2(480, 510))
	root.push_input(motion, true)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(480, 510)))
	_check(cottage.position == committed and cottage.modulate == Color.WHITE and _world._feature_preview == null, "Focus loss cancels house drag back to original position")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_tool(Action.FOREST)
	_stroke([committed + Vector2(-70, 0), committed + Vector2(70, 0)])
	_check(not _world._landscape.decoration_clear(committed, 27), "Forest leaves room around a house")
	_tool(Action.TRACK)
	var bin := _world._screen_to_world(toolbar._remove.get_global_rect().get_center())
	_stroke([committed, committed + Vector2(0, -90), bin])
	_check(cottage not in _world._features and not cottage.is_visible_in_tree() and _world._landscape.decoration_clear(committed, 27), "Remove target deletes house and reveals underlying forest")
	_world._undo_last_track()
	_check(cottage in _world._features and cottage.is_visible_in_tree() and cottage.position == committed, "Undo removal restores exact house and position")
	_tool(Action.FARM)
	var count: int = _world._features.size()
	_touch_world(0, true, Vector2(1000, 460))
	_touch_world(1, true, Vector2(1080, 480))
	_touch_world(1, false, Vector2(1080, 480))
	_touch_world(0, false, Vector2(1000, 460))
	_check(_world._features.size() == count and _world._feature_preview == null, "Second finger cancels unfinished house creation")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data), "World with house styles validates")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._features.map(func(feature): return feature.kind) == ["cottage", "townhouse", "farm"] and _world._features[0].position.is_equal_approx(committed), "Reload preserves house styles and moved position")
	_world._set_season("winter")
	_world._set_evening(true)
	var before_reset := Main.HistoryState.capture(_world)
	_world._reset_world()
	_check(_world._features.is_empty(), "World reset removes all houses")
	_world._undo_last_track()
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(before_reset), "Undo reset restores seasonal houses along with world")
	toolbar = _world._toolbar
	_control_tap(Action.PLACES)
	_control_tap(Action.RAIL_TOOLS)
	_check(toolbar.group_menu_open(Action.RAIL_TOOLS) and not toolbar.group_menu_open(Action.PLACES), "House and structure pickers are mutually exclusive")
	var snapshot := Main.HistoryState.capture(_world)
	_stroke([Vector2(120, 140), Vector2(400, 140)])
	_check(not toolbar.picker_open() and without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(snapshot), "Outside gesture dismisses structure picker without drawing")
	root.size = Vector2i(320, 420)
	await process_frame
	await process_frame
	for group in [Action.RAIL_TOOLS, Action.PLACES]:
		_control_tap(group, true)
		await process_frame
		var panel: Rect2 = toolbar._group_panels[group].get_global_rect()
		_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel) and not panel.intersects(toolbar._panel.get_global_rect()) and not panel.intersects(toolbar._home.get_global_rect()), "New dropdown fits narrow viewport without covering toolbar")
		_control_tap(Action.BRIDGE if group == Action.RAIL_TOOLS else Action.COTTAGE, true)
		_check(not toolbar.picker_open(), "Narrow touch picker selects structure or house")


func _rotating_houses() -> void:
	await _fresh()
	_tool(Action.COTTAGE)
	_stroke([Vector2(570, 330)])
	var house = _world._features[0]
	var handle = _world._house_rotation
	_check(handle.available() and handle.house == house, "Placed house exposes rotation handle")
	var count: int = _world._history.size()
	var clearance_probe: Vector2 = house.position + Vector2(65, 0)
	_check(_world._landscape.decoration_clear(clearance_probe, 0), "Unrotated house leaves distant point clear")
	_tap_world(handle.handle_position(), true)
	_check(is_equal_approx(house.rotation, PI / 4) and _world._history.size() == count + 1 and _world._tracks.is_empty(), "Touching rotation handle turns house 45 degrees as one edit")
	_check(not _world._landscape.decoration_clear(clearance_probe, 0), "Rotation refreshes forest clearance around rotated footprint")
	_world._undo_last_track()
	_check(is_zero_approx(house.rotation), "Undo restores house orientation")
	_world._redo_last_action()
	_check(is_equal_approx(house.rotation, PI / 4), "Redo restores house orientation")
	var start: Vector2 = handle.handle_position()
	var end: Vector2 = house.position + (start - house.position).rotated(0.37)
	_touch_world(0, true, start)
	_touch_move(0, end)
	_touch_world(0, false, end)
	_check(is_equal_approx(house.rotation, PI / 4 + 0.37) and house.position == Vector2(570, 330), "Touch drag sets arbitrary angle without moving house")
	var angle: float = house.rotation
	var before := Main.HistoryState.capture(_world)
	start = handle.handle_position()
	end = house.position + (start - house.position).rotated(-0.8)
	_touch_world(0, true, start)
	_touch_move(0, end)
	_touch_world(1, true, end + Vector2(70, 0))
	_touch_world(1, false, end + Vector2(70, 0))
	_touch_world(0, false, end)
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(before) and not handle.rotating, "Second finger cancels rotation without adding history")
	_mouse(true, _screen(handle.handle_position()))
	var motion := InputEventMouseMotion.new()
	motion.position = _screen(end)
	root.push_input(motion, true)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(end))
	_check(is_equal_approx(house.rotation, angle) and not handle.rotating, "Focus loss restores unfinished house rotation")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_mouse(true, _screen(handle.handle_position()))
	_motion_world(end)
	_world._undo_last_track()
	_mouse(false, _screen(end))
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(before), "Undo during rotation cancels preview before undoing a committed edit")
	_mouse(true, _screen(handle.handle_position()))
	_motion_world(end)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_mouse(false, _screen(end))
	_check(is_equal_approx(house.rotation, angle) and not handle.available(), "Escape cancels rotation and dismisses handle")
	var local_grab := Vector2(-18, -10)
	var grabbed: Vector2 = house.to_global(local_grab)
	_stroke([grabbed, grabbed + Vector2(120, 40)])
	_check(house.position.is_equal_approx(Vector2(690, 370)) and is_equal_approx(house.rotation, angle) and _world._features.size() == 1, "Rotated house remains draggable at its rotated footprint")
	var corners: PackedVector2Array = handle.corners()
	var scene: Rect2 = _world._scene_bounds().grow(0.01)
	_check(Array(corners).all(func(point): return scene.has_point(point)), "Scene bounds include all corners of rotated house")
	for zoom in [0.4, 2.5]:
		_world._camera.zoom = Vector2.ONE * zoom
		_world._camera.position = house.position - Vector2(640, 330) / zoom
		_world._camera.force_update_scroll()
		var center: Vector2 = handle.handle_position()
		_check(handle.hit_test(center + Vector2(23 / zoom, 0)) and not handle.hit_test(center + Vector2(25 / zoom, 0)), "Handle keeps 48-pixel touch target across zoom range")
		_tap_world(center)
	_check(is_equal_approx(house.rotation, angle + PI / 2), "Mouse handle taps work at minimum and maximum zoom")
	var saved_angle: float = house.rotation
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data), "Rotated house save validates")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	house = _world._features[0]
	_check(is_equal_approx(house.rotation, saved_angle), "Reload preserves arbitrary house orientation")
	_world._camera.position = Vector2.ZERO
	_world._camera.zoom = Vector2.ONE
	_world._camera.force_update_scroll()
	_tap_world(house.position, true)
	_check(_world._house_rotation.available() and is_equal_approx(house.rotation, saved_angle), "Tapping existing house selects handle without rotating")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_world._return_to_railway()
	_world._toolbar._zoom_control.dismiss()
	var handle_screen: Vector2 = _screen(_world._house_rotation.handle_position())
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(-24 * _world._toolbar._ui_scale).has_point(handle_screen) and not _world._toolbar.contains(handle_screen), "Rotation handle remains accessible inside narrow playable viewport")
	var physical_unit: float = _world._toolbar._ui_scale / _world._camera.zoom.x
	_check(_world._house_rotation.hit_test(_world._house_rotation.handle_position() + Vector2(23 * physical_unit, 0)) and not _world._house_rotation.hit_test(_world._house_rotation.handle_position() + Vector2(25 * physical_unit, 0)), "Narrow window stretch preserves physical size of rotation target")
	_tap_world(_world._house_rotation.handle_position(), true)
	_check(is_equal_approx(house.rotation, wrapf(saved_angle + PI / 4, -PI, PI)), "Narrow viewport supports touch rotation")
	_tool(Action.FOREST)
	_check(not _world._house_rotation.available(), "Changing tools dismisses house rotation selection")


func _tunnel_resize_input() -> void:
	for tool in [Action.HAND, Action.TUNNEL]:
		for side in [-1, 1]:
			await _fresh()
			_stroke([Vector2(180, 430), Vector2(1150, 430)])
			_tool(Action.TUNNEL)
			_stroke([Vector2(650, 430)])
			var tunnel = _world._features[0]
			_tool(Action.TRAIN)
			_stroke([tunnel.mouth(side).position])
			var train = _world._trains[0]
			train.set_process(false)
			var motion := train.capture_motion()
			_world._select_tool(tool)
			_world._toolbar.close_menus()
			var fixed: Vector2 = tunnel.mouth(-side).position
			var moving: Dictionary = tunnel.mouth(side)
			_mouse(true, _screen(moving.position))
			_check(_world._feature_original == tunnel and _world._feature_resize_side == side and _world._pressed_train == null,
				"Tunnel portal keeps input over the train beneath it: tool %s, side %s" % [tool, side])
			_motion_world(moving.position + moving.direction * 100)
			_mouse(false, _screen(moving.position + moving.direction * 100))
			_check(is_equal_approx(tunnel.half_length, 130) and tunnel.mouth(-side).position.distance_to(fixed) < 1
				and train.capture_motion() == motion, "Resizing either occupied portal preserves other end and train motion")
			_world._undo_last_track()
			_check(is_equal_approx(tunnel.half_length, 80), "Occupied tunnel resize remains one undo step")
	await _fresh()
	_stroke([Vector2(180, 430), Vector2(1150, 430)])
	_tool(Action.TUNNEL)
	_stroke([Vector2(650, 430)])
	var tunnel = _world._features[0]
	tunnel.half_length = 50
	_world._set_view_anchor(Vector2(650, 430), Vector2(640, 360), 0.4)
	_world._select_tool(Action.HAND)
	var fixed: Vector2 = tunnel.mouth(1).position
	var moving: Vector2 = tunnel.mouth(-1).position
	_mouse(true, _screen(moving + Vector2(20, 0)))
	_check(_world._feature_resize_side == -1, "Overlapping screen-sized portal targets choose nearest end when zoomed out")
	_motion_world(moving - Vector2(100, 0))
	_mouse(false, _screen(moving - Vector2(100, 0)))
	_check(tunnel.mouth(-1).position.distance_to(moving - Vector2(100, 0)) < 1 and tunnel.mouth(1).position.distance_to(fixed) < 1,
		"Short tunnel grows from the selected end at forty-percent zoom")
	await _fresh()
	_stroke([Vector2(180, 430), Vector2(1150, 430)])
	_tool(Action.TUNNEL)
	_stroke([Vector2(650, 430)])
	tunnel = _world._features[0]
	_tool(Action.TRAIN)
	_stroke([Vector2(650, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	_tool(Action.PERSON)
	_stroke([train.cars[1].global_position])
	Support.settle_animations(self)
	_world._select_tool(Action.HAND)
	var passenger = train.cars[1].load_item
	_mouse(true, _screen(passenger.global_position))
	_check(_world._feature_original == tunnel and _world._dragged_cargo == null, "Passenger hidden under tunnel roof does not steal its portal gesture")
	_world._cancel_interaction()
	_mouse(false, _screen(passenger.global_position))
	_stroke([tunnel.position, tunnel.position + Vector2(100, 0)])
	_check(tunnel.position.distance_to(Vector2(750, 430)) < 1 and train.cars[0].global_position.distance_to(Vector2(650, 430)) < 1,
		"Visible tunnel roof can move above its hidden train and passenger")
	train.park_at(680)  # Locomotive centre at 860, outside new right portal at 830.
	_mouse(true, _screen(train.cars[0].global_position))
	_check(_world._pressed_train == train and _world._feature_preview == null, "Visible locomotive outside a portal retains its normal hand controls")
	_world._cancel_interaction()
	_mouse(false, _screen(train.cars[0].global_position))
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(450, 250), Vector2(730, 320), Vector2(1100, 430)])
	var track = _world._tracks[0]
	_tool(Action.TUNNEL)
	_stroke([track.curve.sample_baked(400)])
	tunnel = _world._features[0]
	fixed = tunnel.mouth(-1).position
	_world._select_tool(Action.HAND)
	var destination: Vector2 = track.curve.sample_baked(tunnel.dock_offset + 180)
	_touch_world(0, true, tunnel.mouth(1).position)
	_check(_world._feature_resize_side == 1, "Tablet touch captures curved tunnel portal in hand mode")
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = _screen(destination)
	root.push_input(drag, true)
	_touch_world(0, false, destination)
	_check(absf(tunnel.half_length - 130) < 2 and tunnel.mouth(-1).position.distance_to(fixed) < 2, "Hand resize follows a curved railway and preserves opposite portal")


func _crate_wishes_checks() -> void:
	await _fresh()
	var cw = _world._crate_wishes
	_check(cw != null, "CrateWishes controller is mounted on Main")
	cw.set_process(false)
	cw.reset()
	_tool(Action.COTTAGE)
	_stroke([Vector2(360, 320)])
	_tool(Action.GARDEN)
	_stroke([Vector2(760, 320)])
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(1160, 320)])
	var cottage: Node2D = _world._features[0]
	var garden: Node2D = _world._features[1]
	var playground: Node2D = _world._features[2]
	_check(cottage.is_house() and garden.kind == "garden" and playground.kind == "playground", "Fixture places house, garden and playground")
	# No crates -> no wish even after a long wait.
	cw.step(10.0)
	_check(cw.active_place() == null and _world.world_state.read_crate_wishes().is_empty(), "No crate wish appears when there are no crates in the world")
	# Add a crate far away from all three places and clear of the toolbar.
	var crate := Main.Cargo.new()
	_world._cargo_layer.add_child(crate)
	crate.place(_world._cargo_layer, Vector2(560, 520), false)
	_world._cargo.append(crate)
	cw.step(1.0)
	_check(cw.active_place() == null, "Crate wish waits calmly during initial lead-in")
	# Pause during INITIAL_DELAY freezes spawn completely; unpausing lets it appear.
	_world.simulation_paused = true
	cw.step(30.0, true)
	_check(cw.active_place() == null, "Pause during initial lead-in never spawns a crate wish")
	_world.simulation_paused = false
	cw.step(4.0)
	var first_place: Node2D = cw.active_place()
	_check(first_place != null and cw.active_spec() == "crate" and _world.world_state.read_crate_wishes().size() == 1, "At most one crate wish appears when a crate exists")
	# Christmas (winter + December) switches spec to crate_gift.
	var prev_month: int = _world.world_state.calendar_month
	_world.world_state.calendar_month = 12
	_world._set_season("winter")
	_world._set_christmas(true)
	cw.step(0.05)
	_check(cw.active_spec() == "crate_gift" and _world.world_state.read_crate_wishes()[0].spec == "crate_gift", "Christmas mode switches crate wish bubble to crate_gift")
	_world._set_christmas(false)
	_world._set_season("summer")
	_world.world_state.calendar_month = prev_month
	cw.step(0.05)
	_check(cw.active_spec() == "crate", "Turning Christmas off switches crate wish bubble back to crate")
	# Add 4 nearby figures at cottage to verify audio cap (at most 1 react(), max 3 cheered).
	var figures: Array = []
	for i in 4:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		_world._cargo_layer.add_child(person)
		person.place(_world._cargo_layer, cottage.to_global(cottage.door_local() + Vector2(-45 + i * 30, 56)), false)
		_world._cargo.append(person)
		figures.append(person)
	# Ensure active wish is on the cottage for fulfillment test.
	if cw.active_place() != cottage:
		cw.reset()
		cw.step(5.0)
	_check(cw.active_place() == cottage, "First eligible place selected is the cottage")
	# A crate resting on a station platform (not ground) must NOT fulfill the cottage wish.
	var fake_station := Main.Station.new()
	_world.add_child(fake_station)
	crate.place(fake_station, cottage.to_global(cottage.door_local() + Vector2(0, 22.0)), false)
	cw.step(0.5)
	_check(cw.active_place() == cottage and not cw.has_celebration(), "Crate on a station platform does not fulfill a house wish")
	crate.place(_world._cargo_layer, Vector2(560, 520), false)
	fake_station.queue_free()
	# Plain tap on a crate already resting inside house bounds must NOT relocate it.
	var tap_crate := Main.Cargo.new()
	_world._cargo_layer.add_child(tap_crate)
	var tap_pos: Vector2 = cottage.global_position + Vector2(10, -10)
	tap_crate.place(_world._cargo_layer, tap_pos, false)
	_world._cargo.append(tap_crate)
	_world._select_tool(Action.HAND)
	_mouse(true, _screen(tap_pos))
	_mouse(false, _screen(tap_pos))
	Support.settle_animations(self)
	_check(tap_crate.global_position.distance_to(tap_pos) < 1.5, "Plain tap on a crate inside house bounds leaves it in place")
	_world._cargo.erase(tap_crate)
	tap_crate.queue_free()
	# Editing guard with an UNRELATED preview (not dragging the crate itself).
	crate.place(_world._cargo_layer, cottage.to_global(cottage.door_local() + Vector2(0, 22.0)), false)
	_world._tool = Action.TRACK
	_world._erasing = true
	_check(_world.is_editing(), "Active unrelated track edit marks world as editing")
	cw.step(0.5)
	_check(cw.active_place() == cottage and not cw.has_celebration(), "Resting crate does not fulfill wish while an unrelated edit is active")
	_world._erasing = false
	_world._tool = Action.HAND
	# Free Drive calm guard: wish stays quiet mid-drive, fulfills after handback.
	_world._free_drive.active = true
	cw.step(0.5)
	_check(cw.active_place() == cottage and not cw.has_celebration(), "Free Drive keeps existing crate wish quiet without fulfilling mid-drive")
	_world._free_drive.active = false
	# Move crate back away and test real drag-drop snap onto the house (including 2nd non-overlapping crate).
	crate.place(_world._cargo_layer, Vector2(560, 520), false)
	var history_before: int = _world._history.size()
	_world._select_tool(Action.HAND)
	_mouse(true, _screen(crate.global_position))
	_motion_world(cottage.global_position + Vector2(0, -18))
	_mouse(false, _screen(cottage.global_position + Vector2(0, -18)))
	Support.settle_animations(self)
	var expected_door_spot: Vector2 = cottage.to_global(cottage.door_local() + Vector2(0, 22.0))
	_check(crate.global_position.distance_to(expected_door_spot) < 1.5, "Dropping a crate on a house snaps it neatly in front of the door (got %s vs %s)" % [str(crate.global_position), str(expected_door_spot)])
	var crate2 := Main.Cargo.new()
	_world._cargo_layer.add_child(crate2)
	crate2.place(_world._cargo_layer, Vector2(620, 520), false)
	_world._cargo.append(crate2)
	_mouse(true, _screen(crate2.global_position))
	_motion_world(cottage.global_position + Vector2(0, -18))
	_mouse(false, _screen(cottage.global_position + Vector2(0, -18)))
	Support.settle_animations(self)
	_check(crate2.global_position.distance_to(crate.global_position) >= 26.0 and crate2.global_position.distance_to(cottage.to_global(cottage.door_local())) < 75.0,
		"Dropping a second crate onto the same house places it at a distinct non-overlapping door spot")
	var history_after_drop: int = _world._history.size()
	_check(history_after_drop == history_before + 2, "Dropping two crates records one Undo entry per drop")
	cw.step(0.25)
	_check(cw.active_place() == null and cw.has_celebration(), "Resting crate by the wishing door fulfills the wish and starts gentle celebration")
	_check(crate.visible and crate in _world._cargo, "Fulfilled crate stays visible in the world")
	_check(_world._history.size() == history_after_drop, "Crate wish fulfillment never pollutes the Undo stack")
	var reacted := 0
	var hopped := 0
	for fig in figures:
		if fig.react_time > 0.0: reacted += 1
		if fig.hop_left > 0.0 or fig.wave_left > 0.0: hopped += 1
	_check(reacted == 1 and hopped == 3, "At most one nearby figure plays react() audio while up to three cheer silently (reacted=%d hopped=%d)" % [reacted, hopped])
	_check(Main.WorldStore.validate(Main.WorldStore.capture(_world)), "World with live crate wish celebration validates for saving")
	# Pause during active celebration freezes it; unpausing lets it finish.
	_world.simulation_paused = true
	cw.step(30.0, true)
	_check(cw.has_celebration(), "Pause freezes an active crate wish celebration")
	_world.simulation_paused = false
	cw.step(2.5, true)
	_check(not cw.has_celebration(), "Crate wish celebration clears after its duration once unpaused")
	# Fair rotation across 3 eligible places with NO nearby crates and NO cooldowns blocking the first one.
	crate.place(_world._cargo_layer, Vector2(560, 560), false)
	crate2.place(_world._cargo_layer, Vector2(610, 560), false)
	cw.reset()
	var seen_places: Array = []
	for step_i in 3:
		cw.step(20.0)
		var p: Node2D = cw.active_place()
		_check(p != null and p not in seen_places, "Fair rotation picks distinct eligible place #%d" % (step_i + 1))
		if p != null: seen_places.append(p)
		cw._cooldowns.clear()
		cw._clear_active()
	_check(seen_places.size() == 3, "Fair rotation visits cottage, garden and playground without repeating")
	# Garden wish must NOT self-fulfill from a produce crate (carrot/apple), only from a plain crate.
	cw.reset()
	cw._visit_order[cottage.get_instance_id()] = 10
	cw._visit_order[playground.get_instance_id()] = 10
	cw.step(5.0)
	_check(cw.active_place() == garden, "Garden can be selected for crate wish")
	var carrot := Main.Cargo.new()
	carrot.produce = "carrot"
	_world._cargo_layer.add_child(carrot)
	carrot.place(_world._cargo_layer, garden.global_position, false)
	_world._cargo.append(carrot)
	cw.step(0.5)
	_check(cw.active_place() == garden and not cw.has_celebration(), "Produce crate inside garden does not self-fulfill the garden wish")
	crate.place(_world._cargo_layer, garden.to_global(Vector2(0, 118.0)), false)
	cw.step(0.5)
	_check(cw.active_place() == null and cw.has_celebration(), "Plain crate at garden gate fulfills the garden wish")
	# Active garden wish clears when the last plain crate is removed (leaving only harvest crates).
	crate.place(_world._cargo_layer, Vector2(560, 560), false)
	cw.reset()
	cw._visit_order[cottage.get_instance_id()] = 10
	cw._visit_order[playground.get_instance_id()] = 10
	cw.step(5.0)
	_check(cw.active_place() == garden, "Garden wish active before hiding last plain crates")
	crate.hide()
	crate2.hide()
	cw.step(0.25)
	_check(cw.active_place() == null, "Garden wish clears immediately when only harvest crates remain")
	# Harvest-only world: garden must NOT receive a wish, while cottage DOES.
	cw.reset()
	cw._visit_order[cottage.get_instance_id()] = 10
	cw._visit_order[playground.get_instance_id()] = 10
	cw.step(5.0)
	_check(cw.active_place() != null and cw.active_place() != garden, "Harvest-only world skips garden and invites a house or playground instead")
	crate.show()
	crate2.show()
	_world._cargo.erase(carrot)
	carrot.queue_free()
	# Activate a live wish, then remove its place -> clears cleanly with no freed-instance errors.
	cw.reset()
	cw.step(5.0)
	var active_before_remove: Node2D = cw.active_place()
	_check(active_before_remove != null, "Live wish active before place removal test")
	active_before_remove.hide()
	_world._features.erase(active_before_remove)
	cw.step(0.25)
	_check(cw.active_place() == null, "Removing the wishing place clears the active crate wish cleanly")
	# Activate a live wish BEFORE Undo -> Undo must clear it via HistoryState.apply -> reset().
	cw.reset()
	cw.step(5.0)
	_check(cw.active_place() != null and not _world.world_state.read_crate_wishes().is_empty(), "Live wish active before Undo test")
	_world._undo_last_track()
	_check(cw.active_place() == null and not cw.has_celebration() and _world.world_state.read_crate_wishes().is_empty(), "Undo clears an active crate wish cleanly")
	# Activate a live wish BEFORE _reset_world() -> reset must clear it cleanly.
	cw.reset()
	cw.step(5.0)
	_check(cw.active_place() != null and not _world.world_state.read_crate_wishes().is_empty(), "Live wish active before world reset test")
	_world._reset_world()
	_check(cw.active_place() == null and not cw.has_celebration() and _world.world_state.read_crate_wishes().is_empty(), "Reset world clears an active crate wish and celebrations")
	cw.set_process(true)


func _touch_move(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _screen(point)
	root.push_input(event, true)
