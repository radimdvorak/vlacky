extends SceneTree
## Map, 3D landscape and cab views from the top toolbar over one simulation.

const Main := preload("res://scripts/main.gd")
const TestSupport := preload("res://tests/test_support.gd")
const CheckManifest := preload("res://tests/check_manifest.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const SkyExplorer := preload("res://scripts/view3d/sky_explorer.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
const PlanetDisc := preload("res://scripts/astronomy/planet_disc.gd")
const JupiterMoons := preload("res://scripts/astronomy/jupiter_moons.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const State := preload("res://scripts/world_state.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const RailsideBlockers := preload("res://scripts/railside_blockers.gd")
const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const AnimalModel := preload("res://scripts/view3d/animal_model.gd")
const Train := preload("res://scripts/train.gd")
const Probe := preload("res://scripts/cpu_probe.gd")

var _world: Main
var _failures := 0
var _checks := 0
var _manifest := CheckManifest.new()
var _timing_enabled := false
var _timing_running := false
var _timing_current := "_run"
var _timing_span_start := 0
var _timing_span_checks := 0
var _timing_order: Array = []
var _timing_ms: Dictionary = {}
var _timing_checks_by_group: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_timing_enabled = ("--timing" in OS.get_cmdline_user_args()) or OS.get_environment("VLACKY_VIEW_TIMING") == "1"
	var figure_output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--figure-renders="): figure_output = arg.trim_prefix("--figure-renders=")
	if not figure_output.is_empty():
		await _figure_render_only(figure_output)
		await _finish()
		return
	if "--cull-only" in OS.get_cmdline_user_args():
		var cull_checks = load("res://tests/cull_render_checks.gd")
		var cull_output := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--cull-renders="): cull_output = arg.trim_prefix("--cull-renders=")
		await cull_checks.run(self, cull_output)
		await cull_checks.cleanup(self)
		await _finish()
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--b1-visual="):
			if DisplayServer.get_name() == "headless":
				push_error("The VI-B1 visual board needs a real window (run without --headless).")
				quit(1)
				return
			await preload("res://tests/b1_visual_checks.gd").run(self, arg.trim_prefix("--b1-visual="))
			await _finish()
			return
	if "--garden-only" in OS.get_cmdline_user_args():
		await preload("res://tests/garden_view_checks.gd").run(self)
		await _finish()
		return
	if "--playground-only" in OS.get_cmdline_user_args():
		await preload("res://tests/playground_view_checks.gd").run(self)
		await _finish()
		return
	if "--boats-only" in OS.get_cmdline_user_args():
		await preload("res://tests/boat_view_checks.gd").run(self)
		await _finish()
		return
	if "--forest-only" in OS.get_cmdline_user_args():
		await preload("res://tests/forest_view_checks.gd").run(self)
		await _finish()
		return
	if "--christmas-only" in OS.get_cmdline_user_args():
		await preload("res://tests/christmas_view_checks.gd").run(self)
		await _finish()
		return
	if "--snowman-only" in OS.get_cmdline_user_args():
		await preload("res://tests/snowman_checks.gd").view(self, _check)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--snowman-renders="): await preload("res://tests/snowman_checks.gd").renders(self, arg.trim_prefix("--snowman-renders="))
		await _finish()
		return
	if "--walkway-crossings-only" in OS.get_cmdline_user_args():
		var output := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
		await preload("res://tests/walkway_crossing_view_checks.gd").run(self, output)
		await _finish()
		return
	if "--water-only" in OS.get_cmdline_user_args():
		await preload("res://tests/water_view_checks.gd").run(self)
		await _finish()
		return
	if "--terminal-only" in OS.get_cmdline_user_args():
		await preload("res://tests/bus_terminal_view_checks.gd").run(self)
		await _finish()
		return
	if "--bridges-only" in OS.get_cmdline_user_args():
		var output := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--bridge-renders="): output = arg.trim_prefix("--bridge-renders=")
		await preload("res://tests/bridge_height_view_checks.gd").run(self, output)
		await _finish()
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sky-ui-3d-screenshot="):
			if DisplayServer.get_name() == "headless":
				push_error("The 3D sky UI captures need a real window (run without --headless).")
				quit(1)
				return
			await _env_3d_screenshots(arg.trim_prefix("--sky-ui-3d-screenshot="))
			await _finish()
			return
	_timing_begin_run()
	_group_begin("bridge_height_view_checks.run_quick")
	await preload("res://tests/bridge_height_view_checks.gd").run_quick(self)
	_group_end()
	_world = await TestSupport.fresh_world(self, _world)
	_manifest.fixture("suite-start", CheckManifest.fixture_signature(_world))
	_manifest.set_group("_run")
	var Action = Main.Toolbar.Action
	var toolbar = _world._toolbar
	_check(toolbar._view_map.is_visible_in_tree() and toolbar._view_3d.is_visible_in_tree() and not toolbar._view_3d.selected and toolbar._view_map.selected and _world.view_mode == null, "2D and 3D buttons are ready; no 3D view exists before first use")
	_group_begin("_graphics_settings_checks")
	_graphics_settings_checks()
	_group_end()
	_group_begin("_shared_constant_checks")
	_shared_constant_checks()
	_group_end()
	_group_begin("road_surface_checks.run")
	preload("res://tests/road_surface_checks.gd").run(_check)
	_group_end()
	_group_begin("ballast_bed_checks.run")
	preload("res://tests/ballast_bed_checks.gd").run(self, _check)
	_group_end()
	_group_begin("rail_strip_checks.run")
	preload("res://tests/rail_strip_checks.gd").run(_check)
	_group_end()
	_group_begin("astronomy_checks.run")
	preload("res://tests/astronomy_checks.gd").run(_check)
	_group_end()
	_group_begin("sun_moon_checks.run")
	preload("res://tests/sun_moon_checks.gd").run(_check)
	_group_end()
	_group_begin("milky_way_checks.run")
	preload("res://tests/milky_way_checks.gd").run(_check)
	_group_end()
	_group_begin("planet_checks.run")
	preload("res://tests/planet_checks.gd").run(_check)
	_group_end()
	_group_begin("deep_sky_integration_checks.run")
	preload("res://tests/deep_sky_integration_checks.gd").run(_check)
	_group_end()
	_group_begin("deep_sky_integration_checks.run_in_tree")
	await preload("res://tests/deep_sky_integration_checks.gd").run_in_tree(self, _check)
	_group_end()
	_group_begin("constellation_checks.run")
	preload("res://tests/constellation_checks.gd").run(_check)
	_group_end()
	_group_begin("constellation_checks.run_in_tree")
	await preload("res://tests/constellation_checks.gd").run_in_tree(self, _check)
	_group_end()
	_group_begin("visibility_checks.run")
	preload("res://tests/visibility_checks.gd").run(_check)
	_group_end()
	_group_begin("_day_clock_checks")
	_day_clock_checks(toolbar)
	_group_end()
	_group_begin("_palette_layer_checks")
	_palette_layer_checks()
	_group_end()
	_group_begin("_finished_feature_veil_checks")
	await _finished_feature_veil_checks()
	_group_end()
	_group_begin("_grove_cache_checks")
	_grove_cache_checks()
	_group_end()
	toolbar.activate(Action.WORLD)
	await process_frame
	var shadows_button: Control = toolbar._buttons[Action.SHADOWS_3D]
	_check(shadows_button.is_visible_in_tree() and shadows_button.selected, "Game menu exposes enabled 3D shadows before the first 3D view")
	_tap(shadows_button.get_global_rect().get_center())
	_check(not _world.shadows_3d and not shadows_button.selected and _world.view_mode == null, "Menu tap disables shadows without constructing a 3D view")
	toolbar.activate(Action.WORLD)
	await process_frame
	var readout_button: Control = toolbar._buttons[Action.PERFORMANCE_INFO]
	_check(readout_button.is_visible_in_tree() and not readout_button.selected and not toolbar._performance_label.visible, "The FPS readout is off by default and has a menu switch")
	_tap(readout_button.get_global_rect().get_center())
	_check(_world.performance_info and readout_button.selected and toolbar._performance_label.visible and toolbar._performance_label.text.ends_with("FPS"), "Switching the readout on shows the frames per second in the map")
	toolbar.activate(Action.WORLD)
	await process_frame
	_tap(readout_button.get_global_rect().get_center())
	_check(not _world.performance_info and not toolbar._performance_label.visible, "The readout can be switched off again")
	await process_frame
	_check(not toolbar.cab_available, "Cab view is unavailable without vehicles")
	toolbar.activate(Action.VIEW_3D)
	_check(_world.view_mode != null and _world.view_mode.preparing and _world.view_mode._notice.visible and _world.view_mode._notice_progress.visible and not _world.in_3d(), "First 3D entry shows a preparation notice with a progress bar over the map")
	await _settle()
	_check(_world.view_mode.mode == ViewMode.LANDSCAPE and not _world.view_mode._notice.visible and _world.view_mode._notice_progress.value >= 0.99, "The first 3D entry fills the progress bar and opens the landscape once prepared")
	_world.set_performance_info(true, false)
	_world._refresh_performance_text()
	var readout: String = toolbar._performance_label.text
	_check(readout.contains(" FPS · 3D ") and readout.ends_with(" %") and int(readout.split("3D ")[1]) in range(1, 101), "In 3D the readout adds the picture size as a share of the screen")
	_world.set_performance_info(false, false)
	_check(not _world.view_mode._cab_button.modulate.a > 0.9 and _world.view_mode._bird_button.chosen and _world.view_mode._bird_button.visible, "Bottom switch shows the bird's-eye view chosen and the cab faded without vehicles")
	_check(not _world.view_mode._cab_picker.has_drive(), "An empty 3D landscape has no drive button")
	toolbar.activate(Action.HOME)
	_check(_world.in_3d() and _world.view_mode._focus.is_finite() and is_finite(_world.view_mode._distance), "Focusing an empty landscape stays in 3D with a usable camera")
	_check(not _world.view_mode.view.sun.shadow_enabled, "First 3D entry respects disabled shadows before its warm-up frames")
	_group_begin("_day_clock_3d_checks")
	await _day_clock_3d_checks(toolbar)
	_group_end()
	_group_begin("_sky_panel_3d_checks")
	await _sky_panel_3d_checks()
	_group_end()
	_group_begin("_sky_explorer_checks")
	await _sky_explorer_checks()
	_group_end()
	_group_begin("_telescope_checks")
	await _telescope_checks()
	_group_end()
	_group_begin("_standard_renderer_tree_checks")
	await _standard_renderer_tree_checks(toolbar)
	_group_end()
	toolbar.activate(Action.VIEW_MAP)
	_check(not _world.in_3d() and root.canvas_cull_mask == ViewMode.ALL_LAYERS and toolbar._panel.visible, "Map restores 2D drawing and the building tools")

	# Build a looping railway with a train, then look at it in 3D.
	_world._select_tool(Action.TRACK)
	var loop := PackedVector2Array()
	for i in 33: loop.append(Vector2(640, 360) + Vector2.from_angle(TAU * i / 32) * Vector2(360, 190))
	_stroke(loop)
	_world._select_tool(Action.TRAIN)
	_tap(Vector2(1000, 360))
	_check(_world._trains.size() == 1, "Fixture places a train on the loop")
	await process_frame
	_check(toolbar.cab_available, "Cab view becomes available with a vehicle")
	_group_begin("shadow_compatibility_checks.run")
	await preload("res://tests/shadow_compatibility_checks.gd").run(self, _world.world_state, _check)
	_group_end()
	_world._roads.replace([PackedVector2Array([Vector2(70, 620), Vector2(1210, 620)])])
	_world._select_tool(Action.CAR)
	_world._place_car(Vector2(400, 633))
	_world._select_tool(Action.BUS)
	_world._place_car(Vector2(900, 607))
	_world._vehicle_controls.clear()
	_check(_world._cars.size() == 2, "Cab fixture has a car and bus on a separate road")
	_world._walkways.replace([PackedVector2Array([Vector2(200, 680), Vector2(520, 680)])])
	# One passenger for the cached payload projection: seated figures follow
	# their car and become visible through the windows.
	_world._select_tool(Action.PERSON)
	_world._place_person(_world._cars[0].seats[0].global_position)
	_world._select_tool(Action.TRACK)
	_world._camera.position = Vector2(40, 30)
	_world._camera.zoom = Vector2.ONE * 0.8
	_world._camera.force_update_scroll()
	var before := Main.WorldStore.capture(_world)
	var tracks := _world._tracks.size()
	_world._select_tool(Action.TRACK)
	toolbar.activate(Action.VIEW_3D)
	await _settle()
	var view: ViewMode = _world.view_mode
	_check(_world.in_3d() and view.view.geometry_builds > 0 and view.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Landscape builds and renders the 3D view")
	var bed := _ballast_bed(view.view)
	_check(bed != null, "The 3D view draws the ballast bed as its own gravel mesh")
	if bed != null:
		var bed_arrays: Array = bed.mesh.surface_get_arrays(0)
		var segments := 0
		for track in view.view.scenery.geometry.tracks: segments += maxi(1, ceili(track.length() / 10.0))
		var triangles: int = bed_arrays[Mesh.ARRAY_VERTEX].size() / 3
		_check(triangles > segments * 2, "The built ballast bed adds join triangles at its bends (%d triangles for %d segments)" % [triangles, segments])
	_check(not view.view.scenery.clear_at(Vector2(360, 680)), "3D vegetation keeps clear of a drawn footpath")
	_check(is_equal_approx(WorldView.WALKWAY_HEIGHT, 0.002) and is_equal_approx(WorldView.ROAD_SHOULDER_HEIGHT, 0.004) and is_equal_approx(WorldView.ROAD_ASPHALT_HEIGHT, 0.008) and is_equal_approx(WorldView.ROAD_MARK_HEIGHT, 0.012) and is_equal_approx(WorldView.FOREST_ROAD_HEIGHT, 0.014) and is_equal_approx(WorldView.RAIL_BED_HEIGHT, 0.020), "3D ground layers keep their original heights with footpaths just above the terrain")
	_check(WorldView.WALKWAY_HEIGHT < WorldView.ROAD_SHOULDER_HEIGHT, "Footpaths stay below the road shoulder")
	_group_begin("_sync_cache_checks")
	await _sync_cache_checks(view)
	_group_end()
	var fake_geometry := State.Geometry.new()
	fake_geometry.walkways = [
		PackedVector2Array([Vector2(400, 620), Vector2(880, 620)]),
		PackedVector2Array([Vector2(640, 560), Vector2(640, 720)]),
		PackedVector2Array([Vector2(500, 560), Vector2(780, 700)]),
		PackedVector2Array([Vector2(500, 700), Vector2(780, 560)]),
	]
	var pieces: Array = view.view._walkway_polygons(fake_geometry)
	var triangulated := not pieces.is_empty()
	for polygon in pieces:
		if Geometry2D.triangulate_polygon(polygon).is_empty(): triangulated = false
	_check(triangulated, "Four crossing footpaths become simple triangulable pieces")
	_check(not pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(640, 620), polygon)), "A footpath is cut away under the ground road")
	_check(pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(640, 680), polygon)), "The footpath remains beside the road")
	var loop_geometry := State.Geometry.new()
	loop_geometry.walkways = [PackedVector2Array([Vector2(200, 300), Vector2(500, 300), Vector2(500, 500), Vector2(200, 500), Vector2(200, 300)])]
	var loop_pieces: Array = view.view._walkway_polygons(loop_geometry)
	var loop_triangulated := not loop_pieces.is_empty()
	for polygon in loop_pieces:
		if Geometry2D.triangulate_polygon(polygon).is_empty(): loop_triangulated = false
	_check(loop_triangulated and loop_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(210, 400), polygon)) and not loop_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(350, 400), polygon)), "A closed loop keeps its grass hole instead of filling it")
	var two_loops := State.Geometry.new()
	two_loops.walkways = [
		PackedVector2Array([Vector2(300, 300), Vector2(450, 300), Vector2(450, 450), Vector2(300, 450), Vector2(300, 300)]),
		PackedVector2Array([Vector2(450, 300), Vector2(600, 300), Vector2(600, 450), Vector2(450, 450), Vector2(450, 300)]),
	]
	var two_pieces: Array = view.view._walkway_polygons(two_loops)
	var two_triangulated := not two_pieces.is_empty()
	for polygon in two_pieces:
		if Geometry2D.triangulate_polygon(polygon).is_empty(): two_triangulated = false
	_check(two_triangulated and not two_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(375, 375), polygon)) and not two_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(525, 375), polygon)) and two_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(375, 310), polygon)), "Two adjoining loops keep both grass holes and valid triangles")
	var multi_loop := State.Geometry.new()
	var dense_path := PackedVector2Array()
	for idx in 4:
		var cx := 200.0 + idx * 170.0
		for step in 150:
			var a := PI + (TAU + PI) * float(step) / 149.0
			dense_path.append(Vector2(cx + cos(a) * 80.0, 400.0 + sin(a) * 65.0))
	multi_loop.walkways = [dense_path]
	var multi_started := Time.get_ticks_msec()
	var multi_pieces: Array = view.view._walkway_polygons(multi_loop)
	var multi_ms := Time.get_ticks_msec() - multi_started
	var multi_triangulated := not multi_pieces.is_empty()
	for polygon in multi_pieces:
		if Geometry2D.triangulate_polygon(polygon).is_empty(): multi_triangulated = false
	var holes_open := true
	for idx in 4:
		if multi_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(200.0 + idx * 170.0, 400.0), polygon)):
			holes_open = false
	_check(multi_triangulated and holes_open and multi_ms < 1000, "A dense multi-loop footpath splits all holes quickly (%d ms) into triangulable pieces" % multi_ms)
	var inside_loop := _world.world_state.read_geometry()
	inside_loop.walkways = [PackedVector2Array([Vector2(500, 350), Vector2(780, 350)])]
	var inside_pieces: Array = view.view._walkway_polygons(inside_loop)
	_check(inside_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(640, 350), polygon)), "A footpath inside a closed rail loop is not covered by the loop")
	var long_started := Time.get_ticks_msec()
	var scenery_probe = Scenery.new()
	scenery_probe._index(Vector2(1, 65), Vector2(100000000, 64), 26.0)
	var blockers_probe = RailsideBlockers.new(State.Geometry.new())
	blockers_probe._index(Vector2(1, 65), Vector2(100000000, 64), "walkway")
	_check(scenery_probe._index_cells <= Scenery.MAX_INDEX_CELLS and blockers_probe._index_cells <= RailsideBlockers.MAX_INDEX_CELLS and Time.get_ticks_msec() - long_started < 2000, "Long footpaths in 3D and railside indexes stop at their cell budget")
	_check(root.canvas_cull_mask == ViewMode.OVERLAY_BIT and not toolbar._panel.visible and toolbar._view_3d.visible, "3D hides the 2D map and building tools but keeps the top buttons")
	_check(toolbar._view_3d.selected and not toolbar._view_map.selected, "The 3D button is highlighted while in 3D")
	var warm_builds: int = view.view.geometry_builds
	_world._walkways.paths.append(PackedVector2Array([Vector2(200, 100), Vector2(500, 100)]))
	_world.world_state.notify_edited()
	await view.view.ensure_built(_world.world_state, true)
	_check(view.view.geometry_builds > warm_builds, "A footpath edit rebuilds the static 3D world")
	_group_begin("_infrastructure_cache_checks")
	_infrastructure_cache_checks(view.view)
	_group_end()
	_group_begin("_landscape_bridge_cache_checks")
	await _landscape_bridge_cache_checks(view.view)
	_group_end()
	_group_begin("_cold_rebuild_cache_checks")
	await _cold_rebuild_cache_checks(view.view)
	_group_end()
	var builds: int = view.view.geometry_builds
	toolbar.activate(Action.WORLD)
	await process_frame
	_tap(shadows_button.get_global_rect().get_center())
	_check(_world.shadows_3d and view.view.sun.shadow_enabled and shadows_button.selected and view.view.geometry_builds == builds, "Shadows can be enabled in 3D without rebuilding the world")
	toolbar.activate(Action.WORLD)
	await process_frame
	_tap(shadows_button.get_global_rect().get_center())
	_check(not _world.shadows_3d and not view.view.sun.shadow_enabled, "Shadows can be disabled again in the existing 3D view")
	var focus: Vector3 = view._focus
	_touch(0, true, Vector2(640, 380))
	_drag(0, Vector2(720, 420), Vector2(80, 40))
	_touch(0, false, Vector2(720, 420))
	_check(view._focus != focus and _world._tracks.size() == tracks and _world._drawing == null and _world._active_index == -1, "A drag in 3D moves the camera and never builds in the hidden map")
	var distance: float = view._distance
	_mouse(MOUSE_BUTTON_WHEEL_UP, true, Vector2(640, 380))
	_check(view._distance < distance and _world._camera.zoom == Vector2.ONE * 0.8, "Wheel zooms the 3D camera, not the hidden map")
	_group_begin("_overview_focus_checks")
	await _overview_focus_checks(view)
	_group_end()
	_tap(toolbar._pause.get_global_rect().get_center())
	_check(_world.simulation_paused, "Top toolbar still works in 3D")
	_tap(Vector2(640, 380))
	_check(not _world.simulation_paused and _world.in_3d(), "A tap in 3D resumes a paused game like on the map")
	_group_begin("_picking_checks")
	_picking_checks(view)
	_group_end()
	_group_begin("_guard_checks")
	_guard_checks(view)
	_group_end()
	_group_begin("_house_variant_checks")
	_house_variant_checks()
	_group_end()
	_group_begin("_moving_car_checks")
	_moving_car_checks(view)
	_group_end()
	_group_begin("_cab_heading_checks")
	_cab_heading_checks(view)
	_group_end()

	view._cab_button.pressed.emit()
	var locomotive: int = _world._trains[0].cars[0].get_instance_id()
	# A followed wagon, not a whole train: the cab must pick its locomotive without
	# the engine logging "Attempted to find an object into a TypedArray" (VLACKY-6/7).
	var wagon = _world._trains[0].cars[-1]
	_world._follow = wagon
	_check(_world.cab_subject_id() == locomotive, "The cab of a followed wagon belongs to its locomotive")
	_world._follow = null
	_check(view.mode == ViewMode.CAB and view.subject_id == locomotive and view._look_reset.visible, "Cab follows the locomotive with a forward button")
	view._bird_button.pressed.emit()
	_check(view.mode == ViewMode.LANDSCAPE and view._bird_button.chosen and not view._cab_button.chosen, "The bottom bird's-eye button leaves the cab")
	view._cab_button.pressed.emit()
	_check(view.mode == ViewMode.CAB and view._cab_button.chosen, "The bottom cab button returns to the cab")
	_group_begin("_env_panel_3d_checks")
	await _env_panel_3d_checks()
	_group_end()
	_group_begin("_modal_input_lock_checks")
	await _modal_input_lock_checks(view)
	_group_end()
	_group_begin("_sky_explorer_cab_checks")
	await _sky_explorer_cab_checks(view)
	_group_end()
	_group_begin("_hud_touch_checks")
	await _hud_touch_checks(view)
	_group_end()
	_group_begin("_pointer_stick_checks")
	await _pointer_stick_checks(view)
	_group_end()
	toolbar.activate(Action.VIEW_MAP)
	toolbar.activate(Action.VIEW_3D)
	_check(view.mode == ViewMode.CAB and toolbar._view_3d.selected, "The 3D button reopens the last used 3D view")
	var frame: Transform3D = view.view.pose_frame(view.current_vehicle())
	_check(view.view.camera.position.distance_to(frame.origin + Vector3.UP * 1.25) < 0.01, "Cab camera sits in the actual locomotive")
	_touch(0, true, Vector2(640, 380))
	_drag(0, Vector2(760, 380), Vector2(120, 0))
	_touch(0, false, Vector2(760, 380))
	_check(view._look_yaw > 0.1, "Dragging in the cab looks around")
	view.reset_look()
	_check(view._look_yaw == 0.0, "Forward button looks ahead again")
	_group_begin("_vehicle_drive_checks")
	await _vehicle_drive_checks(view)
	_group_end()
	_group_begin("_lamp_lod_checks")
	await _lamp_lod_checks()
	_group_end()
	_group_begin("_cab_picker_checks")
	await _cab_picker_checks(view)
	_group_end()
	_group_begin("_chase_and_turn_checks")
	await _chase_and_turn_checks(view)
	_group_end()
	_group_begin("_figure_camera_checks")
	_figure_camera_checks(view)
	_group_end()
	_world._return_to_railway()
	_check(not _world.in_3d(), "The target in a cab still returns to the map")
	view.set_mode(ViewMode.CAB, locomotive)
	_world._set_weather("rain")
	_world._weather_effects._process(1)
	view.view.sync()
	_check(_world._weather_effects.spatial_view and _world._weather_effects._rain.visibility_layer == ViewMode.OVERLAY_BIT and _world._weather_effects.layer > view._layer.layer, "Game weather renders above 3D and below the toolbar")
	_group_begin("_snow_motion_checks")
	_snow_motion_checks(view)
	_group_end()
	_group_begin("painted_view_checks.run")
	await preload("res://tests/painted_view_checks.gd").run(self, _world, _check)
	_group_end()
	var geometry_builds: int = view.view.geometry_builds
	_world._set_evening(true)
	view.view.sync()
	var atmosphere = _world.get_children().filter(func(node): return node.get_script() == Main.Atmosphere)[0]
	atmosphere._process(0)
	_check(not atmosphere.visible, "3D evening skips hidden 2D lamp and occlusion work")
	_check(view.view.geometry_builds == geometry_builds and view.view._sun_energy < 0.4, "Evening updates the in-game light without geometry work")
	_world._set_weather("clear")
	_world._set_evening(false)
	view.view.sync()
	_check(is_equal_approx(view.view._sun_energy, 0.27) and is_equal_approx(view.view.environment.ambient_light_energy, 0.49) and not view.view.environment.fog_enabled, "Clear daylight is softer without enabling the experimental haze")

	# Like dropping the train on the remove target.
	var train = _world._trains[0]
	_world._trains.erase(train)
	train.queue_free()
	for i in 4: await process_frame
	_check(view.mode != ViewMode.CAB, "Losing the followed vehicle leaves the cab")

	toolbar.activate(Action.VIEW_MAP)
	_check(not _world.in_3d() and toolbar._panel.visible, "The map view restores building after leaving the overview")
	_check(not _world._weather_effects.spatial_view and _world._weather_effects.layer == 14 and _world._weather_effects._rain.visibility_layer == 1, "Returning to the map restores the original weather layer")
	_world._set_evening(true)
	atmosphere._process(0)
	_check(atmosphere.visible, "Map evening restores its original light decoration")
	_check(Main.Atmosphere.rear_light_offsets("bus") == [Vector2(-28.5, -8), Vector2(-28.5, 8)] and Main.Atmosphere.rear_light_offsets("car") == [Vector2(-15, -5), Vector2(-15, 3)], "Evening rear-light glow matches bus and car taillight positions")
	_world._set_evening(false)
	_world._camera.position = Vector2(-60, 25)
	_world._camera.zoom = Vector2.ONE * 1.2
	toolbar.activate(Action.VIEW_3D)
	_check(not view.preparing and _world.in_3d(), "Unchanged world re-enters 3D at once")
	toolbar.activate(Action.VIEW_MAP)
	_check(_world._camera.position == Vector2(-60, 25) and _world._camera.zoom == Vector2.ONE * 1.2, "Map view returns to the same 2D camera")
	var after := Main.WorldStore.capture(_world)
	_check(after.tracks == before.tracks and after.roads == before.roads, "Switching views never edits the railway")
	_group_begin("_culled_figure_checks")
	await _culled_figure_checks(toolbar)
	_group_end()
	_group_begin("_season_auto_view_checks")
	await _season_auto_view_checks(toolbar)
	_group_end()
	_group_begin("_crossing_gate_checks")
	await _crossing_gate_checks()
	_group_end()
	var cull_checks = load("res://tests/cull_render_checks.gd")
	var perf_fixes = load("res://experiments/view3d/perf_fixes.gd")
	perf_fixes.reset()
	var production_fixes: String = perf_fixes.label()
	_group_begin("cull_render_checks.run")
	await cull_checks.run(self)
	_group_end()
	# Checked before any extra cleanup: run() itself must leave the map and production fixes behind.
	_check(root.canvas_cull_mask == ViewMode.ALL_LAYERS and perf_fixes.label() == production_fixes,
		"The cull checks leave the map visible with every production fix on")
	_group_begin("cull_render_checks.cleanup")
	await cull_checks.cleanup(self)
	_group_end()
	_group_begin("character_lod_checks.run")
	await preload("res://tests/character_lod_checks.gd").run(self, _check)
	_group_end()
	_group_begin("bus_terminal_view_checks.run")
	await preload("res://tests/bus_terminal_view_checks.gd").run(self)
	_group_end()
	_group_begin("garden_view_checks.run")
	await preload("res://tests/garden_view_checks.gd").run(self)
	_group_end()
	_group_begin("playground_view_checks.run")
	await preload("res://tests/playground_view_checks.gd").run(self)
	_group_end()
	_group_begin("boat_view_checks.run")
	await preload("res://tests/boat_view_checks.gd").run(self)
	_group_end()

	_group_begin("lamp_checks.view")
	await preload("res://tests/lamp_checks.gd").view(self, _check)
	_group_end()
	_group_begin("snowman_checks.view")
	await preload("res://tests/snowman_checks.gd").view(self, _check)
	_group_end()
	_group_begin("walkway_crossing_view_checks.run")
	await preload("res://tests/walkway_crossing_view_checks.gd").run(self)
	_group_end()
	_group_begin("christmas_view_checks.run")
	await preload("res://tests/christmas_view_checks.gd").run(self)
	_group_end()
	_group_begin("smoke_variants_checks.run")
	await preload("res://tests/smoke_variants_checks.gd").run(self)
	_group_end()
	_group_begin("_render_options_checks")
	await _render_options_checks()
	_group_end()
	_group_begin("_time_sky_fix_checks")
	await _time_sky_fix_checks()
	_group_end()
	_group_begin("_dst_panel_modes_checks")
	await _dst_panel_modes_checks()
	_group_end()
	_group_begin("_auto_off_window_edge_checks")
	await _auto_off_window_edge_checks()
	_group_end()
	_group_begin("_day_events_prefetch_checks")
	await _day_events_prefetch_checks()
	_group_end()
	_group_begin("_input_stress_checks")
	await _input_stress_checks(_world.view_mode)
	_group_end()
	await _finish()


func _timing_begin_run() -> void:
	_timing_running = _timing_enabled
	_timing_current = "_run"
	_timing_span_start = Time.get_ticks_usec()
	_timing_span_checks = _checks


func _timing_close_span() -> void:
	if not _timing_running:
		return
	var now := Time.get_ticks_usec()
	var elapsed_ms := float(now - _timing_span_start) / 1000.0
	var delta_checks := _checks - _timing_span_checks
	if not _timing_ms.has(_timing_current):
		_timing_order.append(_timing_current)
		_timing_ms[_timing_current] = 0.0
		_timing_checks_by_group[_timing_current] = 0
	_timing_ms[_timing_current] += elapsed_ms
	_timing_checks_by_group[_timing_current] += delta_checks
	_timing_span_start = now
	_timing_span_checks = _checks


func _group_begin(group_name: String) -> void:
	if _timing_running:
		_timing_close_span()
	_timing_current = group_name
	_manifest.set_group(group_name)
	if _manifest.enabled():
		_manifest.fixture("group-start", CheckManifest.fixture_signature(_world))
	if _timing_running:
		_timing_span_start = Time.get_ticks_usec()
		_timing_span_checks = _checks


func _group_end() -> void:
	if _timing_running:
		_timing_close_span()
	if _manifest.enabled():
		_manifest.fixture("group-end", CheckManifest.fixture_signature(_world))
	_manifest.set_group("_run")
	_timing_current = "_run"
	if _timing_running:
		_timing_span_start = Time.get_ticks_usec()
		_timing_span_checks = _checks


func _timing_report() -> void:
	if not _timing_running:
		return
	_timing_close_span()
	_timing_running = false
	print("VIEW_TIMING suite\tgroup\tms\tchecks")
	for group_name in _timing_order:
		print("VIEW_TIMING view\t%s\t%.1f\t%d" % [group_name, float(_timing_ms[group_name]), int(_timing_checks_by_group[group_name])])


func _finish() -> void:
	if _timing_running:
		_timing_report()
	for player in _world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	await create_timer(0.05).timeout
	_world.queue_free()
	await process_frame
	# The audio mixer may still own WAV playback after the players are freed.
	# Headless process frames alone need not give its real thread a full cycle.
	await create_timer(0.1).timeout
	_manifest.finish()
	print("Views: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


## The 2D world keeps simulating in 3D but is culled: figures skip their costly
## 2D drawing there and draw their current look and colour once the map returns.
func _culled_figure_checks(toolbar) -> void:
	var figure := Main.Cargo.new()
	figure.character_kind = "person"
	figure.person_color = Color("cf825b")
	figure.look = 2
	_world._cargo_layer.add_child(figure)
	figure.position = Vector2(-60, 25)
	_world._cargo.append(figure)
	for i in 2: await process_frame
	_check(figure._drawn_look == 2 and figure._drawn_color == Color("cf825b"), "A figure is drawn in the 2D map")
	toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	Probe.reset()
	Probe.enabled = true
	figure.look = 6
	figure.person_color = Color("3f6f8a")
	figure.wave()
	for i in 4: await process_frame
	var calls: int = Probe.snapshot().probes.get("cargo.draw_character", {}).get("calls", 0)
	_check(_world.in_3d() and calls == 0 and figure._drawn_look == 2 and figure.is_in_group(Main.Cargo.CULLED_FIGURES), "In 3D no 2D figure is drawn, even after a look change or a wave")
	toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	await process_frame
	calls = Probe.snapshot().probes.get("cargo.draw_character", {}).get("calls", 0)
	Probe.enabled = false
	_check(calls >= 1 and figure._drawn_look == 6 and figure._drawn_color == Color("3f6f8a") and not figure.is_in_group(Main.Cargo.CULLED_FIGURES), "Back in 2D the figure draws its current look and colour at once")
	# Christmas, undo and a new figure while in 3D: each must reach the figure (it is
	# skipped and remembered) and the map must show the current state afterwards.
	var season: String = _world._season
	var month: int = _world.world_state.calendar_month
	var recording: bool = _world.record_object_history
	_world.record_object_history = true
	_world._set_season("winter")
	_world.set_calendar_month(12)
	_world._set_christmas(false)
	for i in 2: await process_frame
	_check(not figure._drawn_christmas, "The figure is drawn without the Christmas cap before 3D")
	await _enter_prepared_3d(toolbar)
	figure.remove_from_group(Main.Cargo.CULLED_FIGURES)
	_world._set_christmas(true)
	for i in 2: await process_frame
	var reached := figure.is_in_group(Main.Cargo.CULLED_FIGURES)
	await _leave_to_map(toolbar)
	_check(_world.christmas_active() and reached and figure._drawn_christmas, "Christmas switched on in 3D reaches the figure and the map shows its cap (reached %s, active %s, drawn %s, 3d %s, preparing %s)" % [reached, _world.christmas_active(), figure._drawn_christmas, _world.in_3d(), _world.view_mode.preparing])
	await _enter_prepared_3d(toolbar)
	figure.remove_from_group(Main.Cargo.CULLED_FIGURES)
	_world._undo_last_track()
	for i in 2: await process_frame
	reached = figure.is_in_group(Main.Cargo.CULLED_FIGURES)
	var late := Main.Cargo.new()
	late.character_kind = "person"
	late.person_color = Color("7aa35c")
	late.look = 9
	_world._cargo_layer.add_child(late)
	late.position = Vector2(-20, 25)
	_world._cargo.append(late)
	for i in 2: await process_frame
	var late_skipped: bool = late._drawn_look == -1 and late.is_in_group(Main.Cargo.CULLED_FIGURES)
	await _leave_to_map(toolbar)
	_check(not _world.christmas_active() and reached and not figure._drawn_christmas, "Undo in 3D reaches the figure and the map shows it without the cap (reached %s, active %s, drawn %s, valid %s)" % [reached, _world.christmas_active(), figure._drawn_christmas, is_instance_valid(figure)])
	_check(late_skipped and late._drawn_look == 9 and late._drawn_color == Color("7aa35c"), "A figure added in 3D is drawn on the map once it returns (skipped %s, look %d, colour %s)" % [late_skipped, late._drawn_look, late._drawn_color])
	# Redo the undo while in 3D: the restored state must reach the map once it returns.
	await _enter_prepared_3d(toolbar)
	figure.remove_from_group(Main.Cargo.CULLED_FIGURES)
	_world._redo_last_action()
	for i in 2: await process_frame
	var redone := figure.is_in_group(Main.Cargo.CULLED_FIGURES)
	await _leave_to_map(toolbar)
	await process_frame
	_check(redone and _world.christmas_active() and figure._drawn_christmas, "Redo in 3D reaches the figure and the map shows its cap again (reached %s, active %s, drawn %s)" % [redone, _world.christmas_active(), figure._drawn_christmas])
	# Undo and redo on the map are drawn immediately, without a 3D round trip.
	_world._undo_last_track()
	for i in 2: await process_frame
	var undone_map := not figure._drawn_christmas
	_world._redo_last_action()
	for i in 2: await process_frame
	_check(undone_map and figure._drawn_christmas, "Undo and redo on the map redraw the figure at once (undone %s, redone %s)" % [undone_map, figure._drawn_christmas])
	# Five 2D/3D cycles: every look, colour and cap changed during 3D is drawn once
	# the map returns, and the culled figure keeps its previous drawing meanwhile.
	_world._set_christmas(false)
	for i in 2: await process_frame
	_check(not figure._drawn_christmas, "Christmas switched off on the map removes the cap at once")
	var colours := [Color("3f6f8a"), Color("a45c3c"), Color("6b8e4e"), Color("8e5ea2"), Color("2f7f8f")]
	var wanted_looks := [1, 4, 7, 10, 13]
	for cycle in 5:
		await _enter_prepared_3d(toolbar)
		figure.remove_from_group(Main.Cargo.CULLED_FIGURES)
		figure.look = wanted_looks[cycle]
		figure.person_color = colours[cycle]
		if cycle % 2 == 1: _world._set_christmas(not _world.christmas_active())
		figure.queue_redraw()
		for i in 2: await process_frame
		var skipped: bool = figure.is_in_group(Main.Cargo.CULLED_FIGURES) and figure._drawn_look != wanted_looks[cycle]
		await _leave_to_map(toolbar)
		await process_frame
		_check(skipped and figure._drawn_look == wanted_looks[cycle] and figure._drawn_color == colours[cycle] and figure._drawn_christmas == _world.christmas_active(),
			"2D/3D cycle %d draws the look, colour and cap changed during 3D (skipped %s, look %d/%d, colour %s, cap %s/%s)" % [cycle + 1, skipped, figure._drawn_look, wanted_looks[cycle], figure._drawn_color, figure._drawn_christmas, _world.christmas_active()])
	_world.record_object_history = recording
	_world._set_christmas(false)
	_world.set_calendar_month(month)
	_world._set_season(season)
	for node in [figure, late]:
		_world._cargo.erase(node)
		node.queue_free()
	await process_frame


## II-C day clock in the live Main: manual anchors follow the Sun
## events, automatic mode traverses a whole day in order without
## flicker or shadow-set thrash, auto<->manual switches do not jump,
## pause/speed/season_auto compose, the clock flows in 2D and 3D, polar
## latitudes stay finite and CLI overrides parse session-only.
func _day_clock_checks(toolbar) -> void:
	var SunMoon = preload("res://scripts/astronomy/sun_moon.gd")
	var SkyMath = preload("res://scripts/astronomy/sky_math.gd")
	var time = _world.sky_state.time
	_world.sky_state.time_mode = "game"
	_world.sky_state.latitude_deg = 49.0
	_world.sky_state.longitude_deg = 16.0
	_world.sky_state.seasonal_day_length = false
	_world._set_season("summer")
	_world._set_day_phase("morning")
	_check(_world._day_phase == "morning" and _world._evening and _world.world_state.lights_on, "Manual Morning in Main burns lamps")
	var date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var events: Dictionary = SunMoon.sun_events(int(date[0]), int(date[1]), int(date[2]), 49.0, 16.0, time.clock_offset_minutes(_world._season, _world._season_auto, _world._season_progress_for_sky()), time.clock_use_eu_dst())
	var jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((jd - float(events["sunrise_jd_utc"])) * 86400.0 + 600.0) < 3.0, "Main manual Morning sits at sunrise minus ten minutes")
	_world._set_day_phase("night")
	jd = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((jd - float(events["solar_midnight_jd_utc"])) * 86400.0 + 5400.0) < 3.0, "Main manual Night sits ninety minutes before solar midnight")
	# Manual window: time flows 1x, then stops at the window edge.
	_world._set_day_phase("evening")
	var start_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.advance_day_clock(60.0)
	var flowed_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((flowed_jd - start_jd) * 86400.0 - 60.0) < 0.5, "Manual Evening time flows at 1x")
	_world.advance_day_clock(100000.0)
	var capped_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(capped_jd > flowed_jd and absf((capped_jd - start_jd) * 86400.0 - time.manual_window_seconds()) < 0.5, "Manual Evening stops at its window edge")
	# Manual -> automatic starts at the anchor progress (no jump).
	_world._set_day_phase("day")
	var manual_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.set_day_auto(true, 10)
	var auto_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((auto_jd - manual_jd) * 86400.0) < 1.0, "Manual to automatic keeps the same instant (under one second)")
	# Night anchor sits before the cycle midnight: enabling automatic
	# from it must invert into the previous cycle, not clip to 0.
	_world._set_day_phase("night")
	manual_jd = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.set_day_auto(true, 10)
	auto_jd = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((auto_jd - manual_jd) * 86400.0) < 1.0, "Manual Night to automatic keeps the instant (no 90-minute clip)")
	# First sample after a jump derives direction locally: at an
	# evening instant with no previous sample it must not assume rising.
	_world._sun_alt_prev = NAN
	_world._day_last_jd = NAN
	time.set_clock_progress(0.75)
	_world._day_progress = 0.75
	_world._refresh_day_light(true)
	_check(_world._day_phase == "evening" and bool(_world.world_state.day_light_sample.get("time_jump", false)), "First sample at evening derives Evening locally and flags the jump")
	time.day_date_offset = 0
	time.set_clock_progress(0.0)
	_world._day_progress = 0.0
	_world._day_events_key = ""
	_world._refresh_day_light()
	var visits: Array = []
	var phase_now := ""
	var shadow_prev: bool = bool(_world.world_state.day_light_sample.get("shadow_low", false))
	var shadow_switches := 0
	for step in 200:
		_world.advance_day_clock(3.0)
		if _world._day_phase != phase_now:
			phase_now = _world._day_phase
			visits.append(phase_now)
		var low_now: bool = bool(_world.world_state.day_light_sample.get("shadow_low", false))
		if low_now != shadow_prev:
			shadow_switches += 1
			shadow_prev = low_now
	_check(visits == ["night", "morning", "day", "evening", "night"], "Automatic traversal visits phases in order without flicker (got %s)" % str(visits))
	_check(shadow_switches <= 2, "Automatic day switches the shadow mask set at most twice (got %d)" % shadow_switches)
	_check(_world._day_progress < 0.01, "Automatic traversal of one day wraps back to its start")
	# Automatic -> manual keeps the derived phase (and its anchor).
	var derived_phase := _world._day_phase
	_world._set_day_phase(derived_phase)
	_check(not _world._day_auto and _world._day_phase == derived_phase, "Automatic to manual keeps the derived phase")
	# Pause freezes the clock in both modes.
	_world.set_day_auto(true, 10)
	var paused_progress := _world._day_progress
	_world.set_simulation_paused(true)
	_world.advance_day_clock(600.0)
	_check(is_equal_approx(_world._day_progress, paused_progress), "Paused simulation freezes the automatic clock")
	_world.set_simulation_paused(false)
	# Speed change keeps the progress; the new speed applies at once.
	var speed_progress := _world._day_progress
	_world.set_day_auto(true, 20)
	_check(is_equal_approx(_world._day_progress, speed_progress), "Changing automatic speed keeps day_progress")
	_world.advance_day_clock(120.0)
	_check(absf(_world._day_progress - fposmod(speed_progress + 0.1, 1.0)) < 0.000001, "New automatic speed advances at the new rate")
	# II-F: the sky pause (Etapa I) freezes the automatic progress too, not
	# only the resolved JD — otherwise unpausing jumps the clock forward.
	var sky_progress := _world._day_progress
	_world.sky_state.time_paused = true
	_world.advance_day_clock(600.0)
	_check(is_equal_approx(_world._day_progress, sky_progress), "Paused sky time freezes the automatic clock")
	_world.sky_state.time_paused = false
	_world._set_day_phase("day")
	var manual_jd_paused: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.sky_state.time_paused = true
	_world.advance_day_clock(600.0)
	var manual_jd_after: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(is_equal_approx(manual_jd_paused, manual_jd_after), "Paused sky time freezes manual flow too")
	_world.sky_state.time_paused = false
	_world.set_day_auto(true, 20)
	# Season auto runs beside the day clock.
	_world._set_season_auto(true)
	var season_progress_before := _world._day_progress
	_world.advance_season_cycle(30.0)
	_world.advance_day_clock(30.0)
	_check(_world._day_auto and not is_equal_approx(_world._day_progress, season_progress_before), "Season auto and day auto advance together")
	_world._set_season_auto(false)
	# Manual season change keeps the phase on the new date's anchor.
	_world._set_day_phase("morning")
	_world._set_season("winter")
	var winter_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var winter_events: Dictionary = SunMoon.sun_events(int(winter_date[0]), int(winter_date[1]), int(winter_date[2]), 49.0, 16.0, time.clock_offset_minutes(_world._season, _world._season_auto, _world._season_progress_for_sky()), time.clock_use_eu_dst())
	jd = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world._day_phase == "morning" and absf((jd - float(winter_events["sunrise_jd_utc"])) * 86400.0 + 600.0) < 3.0, "Manual season change re-anchors Morning on the new date")
	_world._set_season("summer")
	# Polar latitude: every manual anchor and the automatic JD stay finite.
	_world.sky_state.latitude_deg = 78.0
	_world._day_events_key = ""
	var polar_ok := true
	for phase in ["morning", "day", "evening", "night"]:
		_world._set_day_phase(phase)
		polar_ok = polar_ok and time.manual_anchor_jd() > 0.0 and is_finite(_world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky()))
	_world.set_day_auto(true, 10)
	_world.advance_day_clock(60.0)
	polar_ok = polar_ok and is_finite(_world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky()))
	_check(polar_ok, "Polar latitude keeps day-clock anchors and automatic time finite")
	_world.sky_state.latitude_deg = 49.0
	_world._day_events_key = ""
	_world._set_day_phase("day")
	# The clock flows in the map and in 3D alike (Main owns it).
	_world.set_day_auto(true, 10)
	var map_progress := _world._day_progress
	for i in 20:
		await process_frame
	_check(_world._day_progress != map_progress, "Automatic clock advances on the 2D map")
	# Paused simulation freezes the automatic clock in the `real`
	# source too (injected system time across the CET/CEST fall-back):
	# no sampling, no phase/lamp flips, panel status stays frozen.
	var fake_holder := {"unix": float(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 10, "day": 25, "hour": 0, "minute": 30, "second": 0}))}
	_world.sky_state.time_mode = "real"
	_world.sky_state.time.real_now_provider = func(): return float(fake_holder["unix"])
	_world.set_day_auto(true, 10)
	_world._refresh_day_light(true)
	var real_jd0: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var real_phase0: String = _world._day_phase
	var real_progress0: float = _world._day_progress
	var paused_status: Dictionary = _world.sky_panel_status()
	_world.set_simulation_paused(true)
	fake_holder["unix"] = float(fake_holder["unix"]) + 7200.0
	var paused_refreshed: bool = _world._refresh_day_light()
	var paused_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var paused_status2: Dictionary = _world.sky_panel_status()
	_check(not paused_refreshed and _world._day_phase == real_phase0 and is_equal_approx(_world._day_progress, real_progress0)
		and absf((paused_jd - real_jd0) * 86400.0) < 0.01, "Paused simulation freezes the real-source clock (no sampling ahead)")
	_check(paused_status2["date"] == paused_status["date"] and paused_status2["time"] == paused_status["time"], "Panel status derives from the frozen JD while paused (%s %s)" % [paused_status2["date"], paused_status2["time"]])
	_world.set_simulation_paused(false)
	_world._refresh_day_light(true)
	var unpaused_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((unpaused_jd - real_jd0) * 86400.0 - 7200.0) < 2.0, "Unpaused real clock follows the injected time across the DST fall-back")
	_world.sky_state.time.real_now_provider = Callable()
	_world.sky_state.time_mode = "game"
	_world._set_day_phase("day")
	# Both automatics together: JD never runs backwards across the
	# season transition (one calendar authority under season_auto).
	_world._set_season("winter")
	_world._set_season_auto(true)
	_world.set_day_auto(true, 10)
	_world._season_auto_remaining = 30.0
	var season0: String = _world._season
	var mono_prev := -INF
	var mono_ok := true
	var crossed := false
	var after_cross := 0
	for i in 400:
		_world.advance_season_cycle(0.5)
		_world.advance_day_clock(0.5)
		var jd_now: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		if jd_now < mono_prev - 1e-7:
			mono_ok = false
			break
		mono_prev = jd_now
		if _world._season != season0:
			crossed = true
			after_cross += 1
			if after_cross >= 10:
				break
	_check(mono_ok and crossed, "JD stays monotonic across the winter->spring transition with both automatics")
	_world._set_season_auto(false)
	# Determinism at Main level: ten days in variable steps.
	_world.set_day_auto(true, 20)
	time.day_date_offset = 0
	time.set_clock_progress(0.37)
	_world._day_progress = 0.37
	var steps: Array = []
	var step_total := 0.0
	for w in [7.3, 61.9, 0.4, 333.3, 12.0, 99.9, 3.3, 250.0, 41.0, 8.8]:
		steps.append(w)
		step_total += w
	for i in 40:
		var w := 5.0 + float((i * 37) % 23)
		steps.append(w)
		step_total += w
	var ten_base: Array = time._base_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var ten_base_noon := SkyMath.julian_date(int(ten_base[0]), int(ten_base[1]), int(ten_base[2]), 12, 0, 0.0, 0)
	var ten_expect_fields := SkyMath.calendar_from_julian_date(ten_base_noon + 10.0)
	var ten_expect := [int(ten_expect_fields["year"]), int(ten_expect_fields["month"]), int(ten_expect_fields["day"])]
	for w in steps:
		_world.advance_day_clock(float(w) / step_total * 12000.0)
	_check(absf(_world._day_progress - 0.37) < 0.001 and time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky()) == ten_expect, "Main automatic clock over ten variable days ends where it started (progress %f, date %s)" % [_world._day_progress, str(time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky()))])
	# Next-date Sun events prefetch in the background (midnight rollover
	# must not pay the computation inside the frame).
	_world._ensure_day_events()
	var prefetched_key: String = _world._day_prefetch_key
	var prefetch_done := false
	for i in 300:
		if _world._day_prefetch_task != 0 and WorkerThreadPool.is_task_completed(_world._day_prefetch_task):
			prefetch_done = true
			break
		await process_frame
	_check(prefetch_done and prefetched_key != "", "Day-after-next civil date events prefetch completes in the background")
	# The captured key can still name the just-finished prefetch when
	# its task was running at capture time (`_start_day_prefetch`
	# keeps a running task's key): re-ensure now that it completed so
	# the rollover below compares against the day-after-next prefetch.
	_world._ensure_day_events()
	prefetched_key = _world._day_prefetch_key
	_world.sky_state.time.set_clock_progress(0.999)
	_world._day_progress = 0.999
	_world._day_events_key = ""
	_world._refresh_day_light()
	var date_before_roll: Array = _world.sky_state.time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var roll_shifted := SkyMath.calendar_from_julian_date(SkyMath.julian_date(int(date_before_roll[0]), int(date_before_roll[1]), int(date_before_roll[2]), 12, 0, 0.0, 0) + 1.0)
	var expect_roll_date := [int(roll_shifted["year"]), int(roll_shifted["month"]), int(roll_shifted["day"])]
	_world.advance_day_clock(120.0)
	_check(_world.sky_state.time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky()) == expect_roll_date and _world._day_events_key == _world._day_key_for_date(expect_roll_date) and prefetched_key == _world._day_key_for_date(_world._shift_date(expect_roll_date, 1)), "Midnight rollover lands on cached events with the next neighbour prefetched (date %s vs %s, key %s, prefetched %s)" % [str(_world.sky_state.time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())), str(expect_roll_date), _world._day_events_key, prefetched_key])
	# Session-only CLI overrides apply and reject garbage quietly.
	_world._apply_day_cli(PackedStringArray(["--day-phase=morning", "--day-auto-minutes=40", "--day-progress=0.5", "--seasonal-day-length=1"]))
	_check(_world._day_phase == "morning" and not _world._day_auto and _world._day_auto_minutes == 40 and is_equal_approx(_world._day_progress, 0.5) and _world.sky_state.seasonal_day_length, "Day CLI overrides apply to the session")
	_world._apply_day_cli(PackedStringArray(["--day-phase=bogus", "--day-auto-minutes=15", "--day-progress=abc"]))
	_check(_world._day_phase == "morning" and _world._day_auto_minutes == 40 and is_equal_approx(_world._day_progress, 0.5), "Invalid day CLI values are ignored")
	# Restore a plain summer day for the checks that follow.
	_world.sky_state.seasonal_day_length = false
	time.day_date_offset = 0
	_world._set_day_phase("day")
	_world._set_season("summer")


## II-F: the advanced sky panel opens over the 3D view, fits the viewport
## and drives the same SkyState preferences there (presets, custom time).
## Review P1: on the shader-unsafe (standard) renderer the 3D tree must
## contain no ShaderMaterial from the Etapa II sky shaders (horizon,
## glint, discs, starfield) — the horizon falls back to a lit
## StandardMaterial ring and the glint mesh is never collected or built.
func _standard_renderer_tree_checks(toolbar) -> void:
	await _leave_to_map(toolbar)
	# A second fresh world: the shared fixture's sky node was already
	# resolved to the shader kind, so only a fresh build under the
	# forced request proves nothing shader-based is created (the same
	# pick path a PowerVR adapter takes).
	var world2 = await TestSupport.fresh_world(self, null)
	world2.set_simulation_paused(true)
	world2.sky_state.sky_renderer_request = "standard"
	var lake := PackedVector2Array()
	for i in 20:
		var angle := TAU * float(i) / 20.0
		lake.append(Vector2(900, 400) + Vector2(cos(angle) * 70.0, sin(angle) * 45.0))
	world2._streams.lakes.append(lake)
	world2._streams.refresh()
	world2.world_state.notify_edited()
	world2.set_view_mode(1)
	for i in 300:
		await process_frame
		if world2.view_mode.active() and not world2.view_mode.preparing:
			break
	var view = world2.view_mode.view
	_check(view != null and view.astronomical_sky != null and view.astronomical_sky.renderer_kind == "standard", "Forced standard renderer resolves on the sky node")
	var offenders: Array = []
	if view != null:
		for node in world2.find_children("*", "MeshInstance3D", true, false):
			var mat = node.material_override
			if mat is ShaderMaterial:
				var shader: Shader = mat.shader
				var path := shader.resource_path if shader != null else ""
				var code := shader.code if shader != null else ""
				if path.contains("moon_glint") or path.contains("moon_disc") or path.contains("sun_disc") or path.contains("starfield") or code.contains("plate_linear"):
					offenders.append(node.name)
	_check(offenders.is_empty(), "Standard renderer builds no Etapa II ShaderMaterial in the 3D tree (%s)" % str(offenders))
	if view != null:
		_check(view._glint_instance == null and view._glint_arrays.is_empty(), "Standard renderer collects and builds no glint mesh")
		_check(view._horizon_ring.material_override is StandardMaterial3D, "Standard renderer horizon uses a StandardMaterial3D")
	world2.set_view_mode(0)
	await process_frame
	world2.queue_free()
	await process_frame
	await process_frame
	await _leave_to_map(toolbar)


func _sky_panel_3d_checks() -> void:
	var panel = _world._sky_panel
	var state = _world.sky_state
	var lat_before: float = state.latitude_deg
	var lon_before: float = state.longitude_deg
	var mode_before: String = state.time_mode
	_world._open_sky_settings()
	await process_frame
	_check(panel.opened, "Advanced sky panel opens in 3D")
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel._panel), "Sky panel fits the 3D viewport")
	panel.press("preset_south")
	_check(is_equal_approx(state.latitude_deg, -35.0) and is_equal_approx(state.longitude_deg, 16.0), "Sky panel preset works in 3D")
	panel.press("time_custom")
	var hour_before: int = state.custom_hour
	panel.press("custom_hour_plus")
	_check(state.time_mode == "custom" and state.custom_hour == posmod(hour_before + 1, 24), "Sky panel custom hour step works in 3D")
	panel.press("close")
	_check(not panel.opened, "Sky panel closes in 3D")
	state.latitude_deg = lat_before
	state.longitude_deg = lon_before
	state.time_mode = mode_before
	_world._apply_sky_preference()


## Sky Explorer (Etapa IV-C): the entry star's visibility rules
## (night yes, classic/Day no), entry/exit with full state restore,
## mouse drag + wheel and touch pinch, the zenith and horizon
## limits, centre-tap picking of Moon/planet/star on the
## deterministic custom night, empty-sky clearing, no building
## during observing, and the compass north tap + toggle.
func _sky_explorer_checks() -> void:
	var view = _world.view_mode
	var explorer = view._explorer
	var sky = view.view.astronomical_sky
	var state = _world.sky_state
	var phase_before: String = str(_world._day_phase)
	var time_before: String = state.time_mode
	var compass_before: bool = state.compass
	var names_before: bool = state.names_enabled
	var voice_before: bool = state.voice_enabled
	var auto_before: bool = _world._day_auto
	var auto_minutes_before: int = _world._day_auto_minutes
	# The day-clock checks leave the world on the map; observing
	# starts from the landscape (the sky panel above ran in 2D too).
	var mode_before: int = view.mode
	if mode_before == ViewMode.MAP:
		_world.set_view_mode(ViewMode.LANDSCAPE)
		await _settle()
	# Deterministic night as the stage checks do it: the custom
	# source in automatic mode is the fixed instant itself (the
	# manual Night anchor from the checks' leftover clock state
	# lands on the wrong morning). 
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._apply_sky_preference()
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 180:
		await process_frame
		if sky.explorer_available() and _world._day_phase == "night":
			break
	_check(sky.explorer_available(), "Deterministic night offers the Sky Explorer entry")
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Entry star shows over the landscape at night")
	state.sky_mode = "classic"
	_world._apply_sky_preference()
	await process_frame
	await process_frame
	_check(not explorer.entry_shown(), "Classic sky hides the entry star (no entry in classic mode)")
	state.sky_mode = "astronomical"
	_world._apply_sky_preference()
	await process_frame
	_world._set_day_phase("day")
	await process_frame
	await process_frame
	_check(not explorer.entry_shown(), "Manual Day hides the entry star")
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Night brings the entry star back")
	# P1 #3: the entry star must never steal taps from open menus.
	var tb = _world._toolbar
	var group0: int = int(tb.group_keys()[0])
	tb._group_panels[group0].show()
	explorer.refresh_entry()
	_check(not explorer.entry_shown() and explorer._popovers_open(), "Entry star hides while a toolbar menu is open")
	tb.close_menus()
	explorer.refresh_entry()
	_check(explorer.entry_shown(), "Entry star returns when the menu closes")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	explorer.refresh_entry()
	_check(not explorer.entry_shown() and view._env_open, "Entry star hides while the Environment popover is open")
	_escape_key()
	await process_frame
	explorer.refresh_entry()
	_check(explorer.entry_shown() and not view._env_open, "Entry star returns after the popover closes")
	view._cab_picker.opened = true  # open() needs cab choices; only the flag matters here
	explorer.refresh_entry()
	_check(not explorer.entry_shown() and view._cab_picker.opened, "Entry star hides while the cab picker is open")
	view._cab_picker.close()
	_world._start_cinema()
	explorer.refresh_entry()
	_check(not explorer.entry_shown() and _world._cinema, "Entry star hides during cinema")
	_world._stop_cinema()
	explorer.refresh_entry()
	_check(explorer.entry_shown(), "Entry star returns after cinema")
	tb._group_panels[group0].show()
	_check(explorer.enter() and not tb.picker_open(), "Entering observation closes open menus")
	_escape_key()
	await process_frame
	_check(not explorer.active, "Escape leaves after the menu-closing entry")
	_world.set_simulation_paused(true)
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(not explorer.active, "Entry tap while paused does not open the mode (the 3D camera stands still too)")
	_world.set_simulation_paused(false)
	await process_frame
	var focus0: Vector3 = view._focus
	var dist0: float = view._distance
	var yaw0: float = view._yaw
	var tool0: int = int(_world._toolbar._tool)
	var history0: int = _world._history.size()
	var trains0: int = _world._trains.size()
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view.mode == ViewMode.LANDSCAPE, "Entry star opens observation inside the landscape view")
	# P2 #12: while active the explorer consumes every event kind.
	var key_probe := InputEventKey.new()
	key_probe.physical_keycode = KEY_A
	key_probe.pressed = true
	_check(explorer.handle_input(key_probe), "Explorer consumes key events while active")
	var motion_probe := InputEventMouseMotion.new()
	motion_probe.position = Vector2(640, 360)
	_check(explorer.handle_input(motion_probe), "Explorer consumes pointer motion while active")
	var emu_probe := InputEventMouseButton.new()
	emu_probe.device = InputEvent.DEVICE_ID_EMULATION
	emu_probe.button_index = MOUSE_BUTTON_LEFT
	emu_probe.position = Vector2(640, 360)
	_check(explorer.handle_input(emu_probe) and explorer._touches.is_empty() and not explorer._mouse_drag, "Emulated events are consumed while active without touching gestures")
	_check(not _world._toolbar.visible and not view._env_button.visible and not view._bird_button.visible and not view._cab_button.visible, "Building toolbar and 3D HUD hide while observing")
	explorer.fov_deg = 30.0
	explorer.update_camera(0.0)
	_check(is_equal_approx(view.view.camera.fov, 30.0), "Observation FOV reaches the camera")
	var eye: Vector3 = view.view.camera.position
	_check(is_equal_approx(eye.x, focus0.x) and is_equal_approx(eye.z, focus0.z) and is_equal_approx(eye.y, focus0.y + 1.6), "Overview observer stands on the ground at the view centre at child eye height")
	var az0: float = explorer.az_deg
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 400))
	_motion(Vector2(740, 400), Vector2(100, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(740, 400))
	await process_frame
	_check(absf(wrapf(explorer.az_deg - az0 + 180.0, 0.0, 360.0) - 180.0) > 5.0, "Mouse drag looks around (azimuth turns)")
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 400))
	_motion(Vector2(640, 300), Vector2(0, -5000))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(640, 300))
	_check(is_equal_approx(explorer.el_deg, 90.0), "Drag upward reaches the zenith exactly")
	var zenith_basis: Basis = SkyExplorer.basis_of(explorer.az_deg, explorer.el_deg)
	_check(is_equal_approx(absf(zenith_basis.determinant()), 1.0) and is_equal_approx(zenith_basis.x.length(), 1.0) and is_equal_approx(zenith_basis.z.length(), 1.0), "Zenith basis stays orthonormal (no gimbal flip)")
	_check((-zenith_basis.z).distance_to(Vector3.UP) < 0.001, "Zenith forward is straight up")
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 400))
	_motion(Vector2(640, 500), Vector2(0, 5000))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(640, 500))
	_check(is_equal_approx(explorer.el_deg, -15.0), "Drag downward stops just below the horizon")
	explorer.fov_deg = 60.0
	for i in 12:
		_mouse(MOUSE_BUTTON_WHEEL_UP, true, Vector2(640, 360))
	_check(is_equal_approx(explorer.fov_deg, 25.0), "Wheel zoom stops at the 25 degree limit")
	for i in 30:
		_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, Vector2(640, 360))
	_check(is_equal_approx(explorer.fov_deg, 75.0), "Wheel zoom stops at the 75 degree limit")
	explorer.fov_deg = 60.0
	_touch(41, true, Vector2(540, 360))
	_touch(42, true, Vector2(740, 360))
	_drag(42, Vector2(800, 360), Vector2(60, 0))
	_touch(42, false, Vector2(800, 360))
	_touch(41, false, Vector2(540, 360))
	_check(absf(explorer.fov_deg - 60.0 * 200.0 / 260.0) < 1.5, "Two-finger pinch zooms the field of view")
	# P3: a third finger joins nothing and cannot break the pinch.
	explorer.fov_deg = 60.0
	_touch(61, true, Vector2(540, 360))
	_touch(62, true, Vector2(740, 360))
	_touch(63, true, Vector2(900, 360))
	_check(explorer._touches.size() == 2, "Third finger is not tracked")
	_drag(62, Vector2(800, 360), Vector2(60, 0))
	var fov_after_pinch: float = explorer.fov_deg
	_touch(63, false, Vector2(900, 360))
	_drag(62, Vector2(860, 360), Vector2(60, 0))
	_check(absf(explorer.fov_deg - fov_after_pinch) > 1.0, "Pinch keeps working after the third finger lifts")
	_touch(62, false, Vector2(860, 360))
	_touch(61, false, Vector2(540, 360))
	explorer.fov_deg = 60.0
	# Constellations (IV-A/B merged): entering stages the observation
	# defaults, the slots cycle the layer modes, and a tap inside a
	# candidate's radius selects it below every point object.
	_check(state.constellation_lines_mode == "all" and state.constellation_art_mode == "selected" and state.constellation_scope == "kids" and state.constellation_selected == "", "Entering stages kids lines-all and art-selected")
	for i in 90:
		await process_frame
		if sky.constellation_layer != null:
			break
	_check(sky.constellation_layer != null, "Constellation layer materializes on the first enabled frame")
	_touch_tap(48, (explorer._rects["lines"] as Rect2).get_center())
	_check(state.constellation_lines_mode == "off", "Lines icon toggles all -> off")
	_touch_tap(49, (explorer._rects["lines"] as Rect2).get_center())
	_check(state.constellation_lines_mode == "all", "Lines icon toggles off -> all")
	_touch_tap(51, (explorer._rects["pictures"] as Rect2).get_center())
	_check(state.constellation_art_mode == "all", "Pictures icon shows all artwork")
	_touch_tap(52, (explorer._rects["pictures"] as Rect2).get_center())
	_check(state.constellation_art_mode == "selected", "Pictures icon returns to selected only")
	# P1 #1: slot icon alpha follows the live layer modes.
	sky.set_constellation_lines_mode("off")
	_check(is_equal_approx(explorer._mode_alpha("lines"), 0.38), "Lines icon dims in the off mode")
	sky.set_constellation_lines_mode("all")
	_check(is_equal_approx(explorer._mode_alpha("lines"), 1.0), "Lines icon is full in the all mode")
	_check(is_equal_approx(explorer._mode_alpha("art"), 0.65), "Pictures icon dims in the selected mode")
	sky.set_constellation_art_mode("off")
	_check(is_equal_approx(explorer._mode_alpha("art"), 0.38), "Pictures icon dims in the off mode")
	sky.set_constellation_art_mode("selected")
	var sky_objects: Array = sky.visible_sky_objects(true, 3.0)
	var constellation: Dictionary = {}
	var point_objects: Array = []
	for entry in sky_objects:
		var found: Dictionary = entry
		var found_kind := str(found.get("kind", ""))
		if found_kind == "constellation" and float(found.get("radius_deg", 0.0)) > 0.0:
			if constellation.is_empty():
				constellation = found
		elif found_kind in ["moon", "planet", "star"]:
			point_objects.append(found)
	if not constellation.is_empty():
		# Prefer Leo or Orion (children's favourites, both up on this
		# January night) when one sits clear of point objects beyond
		# the tap tolerance; otherwise any far kids constellation.
		var chosen_preferred := false
		for wanted in ["Leo", "Ori"]:  # catalog id is Ori, not Orion (review P3)
			for entry in sky_objects:
				var found: Dictionary = entry
				if str(found.get("kind", "")) != "constellation" or str(found.get("body_key", "")) != wanted or float(found.get("radius_deg", 0.0)) <= 0.0:
					continue
				var far_from_points := true
				for point in point_objects:
					if (found["dir"] as Vector3).angle_to(point["dir"] as Vector3) < deg_to_rad(5.0):
						far_from_points = false
						break
				if far_from_points:
					constellation = found
					chosen_preferred = true
					break
			if chosen_preferred:
				break
		if not chosen_preferred:
			for entry in sky_objects:
				var found: Dictionary = entry
				if str(found.get("kind", "")) != "constellation" or float(found.get("radius_deg", 0.0)) <= 0.0:
					continue
				var far_from_points := true
				for point in point_objects:
					if (found["dir"] as Vector3).angle_to(point["dir"] as Vector3) < deg_to_rad(7.0):
						far_from_points = false
						break
				if far_from_points:
					constellation = found
					break
	_check(not constellation.is_empty(), "Kids constellations are offered to the picker at night")
	if not constellation.is_empty():
		var constellation_dir: Vector3 = constellation["dir"]
		explorer.az_deg = fposmod(rad_to_deg(atan2(constellation_dir.x, -constellation_dir.z)), 360.0)
		explorer.el_deg = float(constellation["alt_deg"])
		explorer.fov_deg = 45.0
		explorer.update_camera(0.0)
		var constellation_pick: Dictionary = explorer.tap_at(root.get_visible_rect().size * 0.5)
		_check(str(constellation_pick.get("id", "")) == str(constellation["id"]) and str(constellation_pick.get("kind", "")) == "constellation", "Tap inside the constellation radius picks it below point objects")
		_check(state.constellation_selected == str(constellation.get("body_key", "")), "Constellation selection reaches the layer state")
		_check(state.constellation_style == "C", "Constellation pick reveals style C artwork")
		_check(state.constellation_art_mode != "off", "Artwork is on for the selected constellation")
		_check(explorer.selection_ring().is_empty(), "No selection ring around a picked constellation (artwork is the feedback)")
		_check(not explorer.selection_label_geometry().is_empty(), "Constellation keeps its name-label anchor without the ring")
		# Back to all-available artwork: the gentle saved style, not
		# the style-C reveal the pick just forced.
		_touch_tap(54, (explorer._rects["pictures"] as Rect2).get_center())
		_check(state.constellation_art_mode == "all" and state.constellation_style == "B", "Pictures icon shows all artwork in the gentle saved style")
		_touch_tap(55, (explorer._rects["pictures"] as Rect2).get_center())
		_check(state.constellation_art_mode == "selected", "Pictures icon returns to selected only after a pick")
		# P2 #6: in all-artwork mode a constellation pick must not
		# force the global style C; clearing restores nothing.
		sky.set_constellation_art_mode("all")
		sky.set_constellation_style("B")
		explorer.selected = constellation.duplicate()
		explorer._sync_constellation_selection("", "")
		_check(state.constellation_style == "B", "Style C is not forced while all artwork shows")
		_check(state.constellation_selected == str(constellation.get("body_key", "")), "Constellation still selects in all-artwork mode")
		explorer.selected = {}
		explorer._sync_constellation_selection("constellation")
		_check(state.constellation_style == "B" and state.constellation_selected == "", "Clearing in all-artwork mode hides the pick and keeps the style")
		sky.set_constellation_art_mode("selected")
	# A bright star inside a constellation wins the tap, and its
	# constellation is gently marked in the layer behind it.
	var inside_star: Dictionary = {}
	var inside_constellation := ""
	for entry in sky_objects:
		var star_found: Dictionary = entry
		if str(star_found.get("kind", "")) != "star":
			continue
		for centry in sky_objects:
			var c_found: Dictionary = centry
			if str(c_found.get("kind", "")) != "constellation" or float(c_found.get("radius_deg", 0.0)) <= 0.0:
				continue
			if rad_to_deg((star_found["dir"] as Vector3).angle_to(c_found["dir"] as Vector3)) > float(c_found["radius_deg"]):
				continue
			var clear_of_bodies := true
			for bentry in sky_objects:
				var b_found: Dictionary = bentry
				if str(b_found.get("kind", "")) in ["moon", "planet"] and (star_found["dir"] as Vector3).angle_to(b_found["dir"] as Vector3) < deg_to_rad(6.0):
					clear_of_bodies = false
					break
			if clear_of_bodies:
				inside_star = star_found
				inside_constellation = str(c_found.get("body_key", ""))
				break
		if not inside_star.is_empty():
			break
	_check(not inside_star.is_empty(), "A bright star sits inside a kids constellation at night")
	if not inside_star.is_empty():
		var inside_dir: Vector3 = inside_star["dir"]
		explorer.az_deg = fposmod(rad_to_deg(atan2(inside_dir.x, -inside_dir.z)), 360.0)
		explorer.el_deg = float(inside_star["alt_deg"])
		explorer.fov_deg = 45.0
		explorer.update_camera(0.0)
		var inside_pick: Dictionary = explorer.tap_at(root.get_visible_rect().size * 0.5)
		_check(str(inside_pick.get("id", "")) == str(inside_star["id"]) and str(inside_pick.get("kind", "")) == "star", "Star inside a constellation wins the tap over the area")
		_check(explorer._highlighted == inside_constellation, "Star inside a constellation highlights its lines only")
		_check(state.constellation_selected == "", "Star pick shows no constellation artwork")
		_check(sky.constellation_highlighted == inside_constellation, "Sky stores the line highlight for the star pick")
		await process_frame
		await process_frame
		_check(sky.constellation_layer != null and sky.constellation_layer.highlighted_id == inside_constellation, "Layer keeps the highlight across frames (highlighted_id)")
	# Centre-tap picking on the deterministic night (2025-01-16:
	# Mars/Jupiter high, Moon low in the east).
	var objects: Array = sky.visible_sky_objects(true, 3.0)
	var moon: Dictionary = {}
	var planet: Dictionary = {}
	var star: Dictionary = {}
	var planets: Array = []
	for entry in objects:
		var found: Dictionary = entry
		match str(found.get("kind", "")):
			"moon":
				if moon.is_empty():
					moon = found
			"planet":
				planets.append(found)
	if not moon.is_empty():
		for entry in planets:
			var candidate: Dictionary = entry
			if (candidate["dir"] as Vector3).angle_to(moon["dir"] as Vector3) > deg_to_rad(8.0):
				planet = candidate
				break
	if not moon.is_empty() and not planet.is_empty():
		for entry in objects:
			var candidate: Dictionary = entry
			if str(candidate.get("kind", "")) == "star" \
					and (candidate["dir"] as Vector3).angle_to(moon["dir"] as Vector3) > deg_to_rad(8.0) \
					and (candidate["dir"] as Vector3).angle_to(planet["dir"] as Vector3) > deg_to_rad(8.0):
				star = candidate
				break
	_check(not moon.is_empty() and not planet.is_empty() and not star.is_empty(), "Deterministic night offers Moon, a planet and a bright star kept apart")
	var seen: Array = []
	var cleared := [false]
	explorer.sky_object_selected.connect(func(d: Dictionary) -> void: seen.append(str(d.get("id", ""))))
	explorer.sky_selection_cleared.connect(func() -> void: cleared[0] = true)
	for target in [moon, planet, star]:
		var dir: Vector3 = target["dir"]
		explorer.az_deg = fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)
		explorer.el_deg = float(target["alt_deg"])
		explorer.fov_deg = 60.0
		explorer.update_camera(0.0)
		var picked: Dictionary = explorer.tap_at(root.get_visible_rect().size * 0.5)
		_check(str(picked.get("id", "")) == str(target["id"]), "Centre tap picks the %s under the finger" % str(target["kind"]))
	_check(seen.size() >= 3 and str(seen[0]) == str(moon["id"]), "Selection signal reports each picked object")
	# Spoken names (IV-D): default off loads nothing; on, a pick
	# starts its sentence and a fast re-pick replaces it.
	_check(explorer.voice_node() == null, "Voice preference off: picks create no voice node")
	state.voice_enabled = true
	var planet_dir: Vector3 = planet["dir"]
	explorer.az_deg = fposmod(rad_to_deg(atan2(planet_dir.x, -planet_dir.z)), 360.0)
	explorer.el_deg = float(planet["alt_deg"])
	explorer.fov_deg = 60.0
	explorer.update_camera(0.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	var voice_now = explorer.voice_node()
	_check(voice_now != null and str(voice_now.wanted_key()) == "planet." + str(planet.get("name_key", planet.get("body_key", ""))), "Voice on: a planet pick requests its spoken name")
	voice_now.finish_pending()
	_check(int(voice_now.get("_started")) >= 1, "Voice on: the loaded name of the pick is spoken")
	_check(str(voice_now.get("_last_key")) == "planet." + str(planet.get("name_key", planet.get("body_key", ""))), "Spoken key follows the planet mapping")
	var moon_dir: Vector3 = moon["dir"]
	explorer.az_deg = fposmod(rad_to_deg(atan2(moon_dir.x, -moon_dir.z)), 360.0)
	explorer.el_deg = float(moon["alt_deg"])
	explorer.update_camera(0.0)
	var started_before_moon: int = int(voice_now.get("_started"))
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	voice_now.finish_pending()
	_check(int(voice_now.get("_started")) == started_before_moon + 1 and str(voice_now.get("_last_key")) == "moon", "Fast re-pick replaces the sentence (no pile-up)")
	# Review P2 #2: deselecting (or a pick with the voice off) cancels
	# a sentence that is still loading -- it never speaks afterwards.
	voice_now._cache.clear()
	voice_now._cache_order.clear()
	var started_before_clear: int = int(voice_now.get("_started"))
	explorer._clear_selection()  # no tap cycling: the tap picks the Moon again
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	var moon_waiting: bool = str(voice_now.wanted_key()) == "moon"
	explorer._clear_selection()
	voice_now.finish_pending()
	var cleared_silent: bool = voice_now.wanted_key() == "" and int(voice_now.get("_started")) == started_before_clear
	voice_now._cache.clear()
	voice_now._cache_order.clear()
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	state.voice_enabled = false
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	voice_now.finish_pending()
	_check(moon_waiting and cleared_silent and voice_now.wanted_key() == "" and int(voice_now.get("_started")) == started_before_clear,
		"Deselecting or picking with the voice off cancels a sentence still loading")
	state.voice_enabled = voice_before
	explorer._stop_voice()
	# Live selection (P2 #8): the pick tracks its object as JD flows.
	var star_dir2: Vector3 = star["dir"]
	explorer.az_deg = fposmod(rad_to_deg(atan2(star_dir2.x, -star_dir2.z)), 360.0)
	explorer.el_deg = float(star["alt_deg"])
	explorer.update_camera(0.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	var star_dir_before: Vector3 = explorer.selected["dir"]
	state.set_custom_datetime(2025, 1, 16, 21, 20, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	explorer._selected_refresh_msec = 0
	explorer.refresh_selection_dir()
	_check(str(explorer.selected.get("id", "")) == str(star["id"]) and rad_to_deg(star_dir_before.angle_to(explorer.selected["dir"] as Vector3)) > 1.0, "Live selection tracks the star as time flows")
	var ring_now: Dictionary = explorer.selection_ring()
	var expected_center: Vector2 = explorer._to_logical_point(view.view.camera.unproject_position(explorer._eye + (explorer.selected["dir"] as Vector3).normalized() * 100.0))
	_check(not ring_now.is_empty() and (ring_now["center"] as Vector2).distance_to(expected_center) < 1.5, "Selection ring centre is the exact inverse projection")
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	explorer._selected_refresh_msec = 0
	explorer.refresh_selection_dir()
	var star_containing := ""
	for entry in sky_objects:
		var c_found: Dictionary = entry
		if str(c_found.get("kind", "")) == "constellation" and float(c_found.get("radius_deg", 0.0)) > 0.0 and rad_to_deg((star["dir"] as Vector3).angle_to(c_found["dir"] as Vector3)) <= float(c_found["radius_deg"]):
			star_containing = str(c_found.get("body_key", ""))
			break
	if star_containing.is_empty():
		_check(state.constellation_selected == "" and explorer._highlighted == "", "Point picks away from constellations hide the highlight")
	else:
		_check(explorer._highlighted == star_containing and state.constellation_selected == "", "Star inside a constellation keeps only the gentle highlight")
	var empty_found := false
	for az_step in 12:
		if empty_found:
			break
		for el_value in [-15.0, 5.0, 25.0, 50.0, 75.0, 90.0]:
			explorer.az_deg = float(az_step * 30)
			explorer.el_deg = el_value
			explorer.fov_deg = 25.0
			explorer.update_camera(0.0)
			if explorer.tap_at(root.get_visible_rect().size * 0.5).is_empty():
				empty_found = true
				break
	_check(empty_found and explorer.selected.is_empty(), "Tap on empty sky clears the selection")
	_check(bool(cleared[0]), "Cleared signal fires when the selection empties")
	# Live selection clears itself when the object is gone (day).
	explorer.az_deg = fposmod(rad_to_deg(atan2(star_dir2.x, -star_dir2.z)), 360.0)
	explorer.el_deg = float(star["alt_deg"])
	explorer.fov_deg = 60.0
	explorer.update_camera(0.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	state.set_custom_datetime(2025, 1, 17, 9, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	explorer._selected_refresh_msec = 0
	explorer.refresh_selection_dir()
	_check(explorer.selected.is_empty(), "Live selection clears when the object sets into the day")
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	_check(state.constellation_selected == "", "Empty-sky tap also hides the constellation highlight")
	_check(_world._history.size() == history0 and _world._trains.size() == trains0, "Observing taps and drags build nothing (undo history and entities unchanged)")
	# Compass: the disc geometry, the north tap, the toggle icon.
	_check(SkyExplorer.compass_point(0.0, 0.0, Vector2(100, 100), 50.0).y < 100.0, "Compass: north is up when looking north (-Z)")
	_check(SkyExplorer.compass_point(90.0, 90.0, Vector2(100, 100), 50.0).y < 100.0, "Compass: east is up when looking east (+X)")
	explorer.az_deg = 120.0
	explorer.el_deg = 30.0
	explorer.update_camera(0.0)
	var compass: Rect2 = explorer.compass_rect()
	var north_point := SkyExplorer.compass_point(0.0, 120.0, compass.get_center(), compass.size.x * 0.5)
	_touch_tap(43, north_point)
	for i in 80:
		explorer.update_camera(0.1)
	_check(absf(wrapf(explorer.az_deg + 180.0, 0.0, 360.0) - 180.0) < 1.0, "Tap on north glides the view onto the Polaris azimuth")
	var toggle_before: bool = state.compass
	_touch_tap(44, (explorer._rects["compass_toggle"] as Rect2).get_center())
	_check(state.compass != toggle_before, "Compass icon toggles the compass preference")
	_touch_tap(45, (explorer._rects["compass_toggle"] as Rect2).get_center())
	_touch_tap(46, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	_check(not explorer.active, "Return button leaves the observation mode")
	_check(view._focus == focus0 and is_equal_approx(view._distance, dist0) and is_equal_approx(view._yaw, yaw0), "Return restores focus, zoom distance and yaw")
	_check(int(_world._toolbar._tool) == tool0, "Return restores the active building tool")
	_check(_world._toolbar.visible and view._bird_button.visible, "Toolbar and view buttons are back after return")
	_check(not view._look_reset.visible, "Forward-look button stays hidden in the landscape after return")
	await process_frame
	_check(view._env_button.visible, "Environment button is back after the landscape return")
	_check(explorer.entry_shown(), "Entry star is back after returning")
	# VIII-C0: a pan finger held on the landscape camera when a second
	# finger taps the entry star stays tracked in ViewMode (its release
	# inside the planetarium is consumed by the explorer); the takeover
	# must drop it so the next touch starts from a clean gesture.
	_touch(30, true, Vector2(640, 380))
	_touch_tap(31, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view._touches.is_empty(), "Landscape entry drops the held pan finger from ViewMode")
	_touch(30, false, Vector2(640, 380))
	_touch_tap(32, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.LANDSCAPE and view._touches.is_empty(), "Landscape return leaves no stuck ViewMode finger")
	_touch(33, true, Vector2(640, 380))
	_check(view._touches.size() == 1 and view._touches.has(33), "First landscape touch after return is the only tracked finger")
	_touch(33, false, Vector2(640, 380))
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Entry star reopens the mode")
	_escape_key()
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.LANDSCAPE, "Escape returns from observing to the saved view")
	_check(state.constellation_lines_mode == "off" and state.constellation_art_mode == "off" and state.constellation_selected == "", "Leaving restores the constellation modes from before entry")
	# P2 #5: Android Back leaves observation instead of quitting.
	# Production setup (Main): auto_accept_quit stays false forever;
	# only quit_on_go_back flips for the explorer session.
	_world.get_tree().auto_accept_quit = false
	var go_back_before: bool = _world.get_tree().quit_on_go_back
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Re-entry for the Back-button check")
	_check(not _world.get_tree().quit_on_go_back, "quit_on_go_back is off while observing")
	_check(not _world.get_tree().auto_accept_quit, "auto_accept_quit stays false at entry (Main owns it)")
	view._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not explorer.active, "Android Back leaves observation instead of quitting")
	_check(not _world.get_tree().auto_accept_quit, "auto_accept_quit stays false after Back")
	_check(_world.get_tree().quit_on_go_back == go_back_before, "quit_on_go_back is restored after Back")
	# P2 #13: classic sky or manual Day end the mode by themselves.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_tap(explorer.entry_rect().get_center())
	await process_frame
	state.sky_mode = "classic"
	_world._apply_sky_preference()
	explorer.refresh_entry()
	_check(not explorer.active, "Switching to the classic sky ends observation")
	state.sky_mode = "astronomical"
	_world._apply_sky_preference()
	sky.refresh(_world.world_state, 0.0, true)
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Re-entry for the manual-Day check")
	_world._set_day_phase("day")
	explorer.refresh_entry()
	_check(not explorer.active, "Manual Day ends observation (the sky is empty)")
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	_check_input_clean(view, "after Sky Explorer checks")
	state.time_mode = time_before
	state.compass = compass_before
	state.names_enabled = names_before
	state.voice_enabled = voice_before
	_world._apply_sky_preference()
	_world._set_day_phase(phase_before)
	if auto_before:
		_world.set_day_auto(true, auto_minutes_before)
	if mode_before == ViewMode.MAP:
		_world.set_view_mode(ViewMode.MAP)
		await _settle()


## Sky Explorer from the cab (IV-C): the observer rides at the
## locomotive eye, drags turn the heading, and the return button
## restores subject, look and FOV.
func _sky_explorer_cab_checks(view: ViewMode) -> void:
	var explorer = view._explorer
	var sky = view.view.astronomical_sky
	var state = _world.sky_state
	var phase_before: String = str(_world._day_phase)
	var time_before: String = state.time_mode
	var auto_before: bool = _world._day_auto
	var auto_minutes_before: int = _world._day_auto_minutes
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._apply_sky_preference()
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 180:
		await process_frame
		if sky.explorer_available() and _world._day_phase == "night":
			break
	view.reset_look()
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Entry star shows in the cab at night")
	var subject0: int = view.subject_id
	var fov0: float = view.view.camera.fov
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view.mode == ViewMode.CAB, "Entry star opens observing from the cab")
	_check(state.constellation_lines_mode == "all" and state.constellation_art_mode == "selected", "Cab entry stages the same constellation defaults")
	explorer.update_camera(0.0)
	var vehicle = view.current_vehicle()
	var frame: Transform3D = view.view.pose_frame(vehicle)
	_check(view.view.camera.position.distance_to(frame.origin + Vector3.UP * 1.25) < 0.05, "Cab observer rides at the locomotive eye")
	var az0: float = explorer.az_deg
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 400))
	_motion(Vector2(760, 400), Vector2(120, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(760, 400))
	await process_frame
	_check(absf(wrapf(explorer.az_deg - az0 + 180.0, 0.0, 360.0) - 180.0) > 5.0, "Cab drag turns the observation heading")
	_touch_tap(47, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0 and is_equal_approx(view._look_yaw, 0.0), "Cab return restores subject and look")
	_check(state.constellation_lines_mode == "off" and state.constellation_art_mode == "off", "Cab return restores constellation modes")
	_check(is_equal_approx(view.view.camera.fov, fov0), "Cab return restores the camera FOV")
	# VIII-C0 bug 1: _explorer_started hides the whole HUD row, but only
	# set_mode re-shows the forward-look button; the plain planetarium
	# return (mode restored directly) must bring it back too.
	await process_frame
	_check(view._look_reset.visible and view._look_reset.is_visible_in_tree(), "Forward-look button is back after the cab return")
	_check(view._chase_button.visible and view._turn_button.visible and view._slower_button.visible and view._faster_button.visible and view._auto_button.visible and view._bird_button.visible and view._cab_button.visible and view._env_button.visible and view._cab_picker.visible and _world._toolbar.visible, "Cab HUD row, picker and toolbar are back after the cab return")
	view._look_yaw = 0.5
	_touch_tap(5, view._look_reset.get_global_rect().get_center())
	await process_frame
	_check(is_equal_approx(view._look_yaw, 0.0), "Forward-look button works after the cab return")
	# VIII-C0 bug 2: a finger held on the cab camera when a second finger
	# taps the entry star; the held finger's release inside the
	# planetarium never reaches ViewMode._gesture, so the stale entry
	# must not survive into the returned cab (it blocks the next touch
	# pressed with a different index: _gesture CAB branch).
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(0, true, Vector2(640, 380))
	_drag(0, Vector2(700, 380), Vector2(60, 0))
	_touch_tap(1, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view.mode == ViewMode.CAB, "Held cab finger plus entry tap opens observing")
	_check(view._touches.is_empty(), "Cab entry drops the held camera finger from ViewMode")
	_touch(0, false, Vector2(700, 380))
	_touch(2, true, Vector2(540, 360))
	_touch(3, true, Vector2(740, 360))
	_drag(3, Vector2(800, 360), Vector2(60, 0))
	_touch(3, false, Vector2(800, 360))
	_touch(2, false, Vector2(540, 360))
	_check(explorer._touches.is_empty(), "Planetarium pinch fingers release cleanly")
	_touch_tap(4, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0, "Held-finger return restores the cab subject")
	_check(view._touches.is_empty(), "No stuck ViewMode finger after the held-finger cab return")
	_check(view._look_reset.visible, "Forward-look button is back after the held-finger return")
	_check(is_equal_approx(view.view.camera.fov, fov0), "Held-finger return restores the camera FOV")
	var yaw_after_return: float = view._look_yaw
	_touch(7, true, Vector2(640, 380))
	_check(view._touches.size() == 1 and view._touches.has(7), "First cab touch after return is tracked under its own index")
	_drag(7, Vector2(760, 380), Vector2(120, 0))
	_touch(7, false, Vector2(760, 380))
	_check(absf(view._look_yaw - yaw_after_return) > 0.05, "First cab touch after return turns the view")
	# Same held-finger entry, but the way back goes through the telescope
	# (own _touches) and Android Back, one level at a time.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(8, true, Vector2(640, 380))
	_touch_tap(9, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view._touches.is_empty(), "Second held-finger entry drops the ViewMode finger (telescope leg)")
	_touch(8, false, Vector2(640, 380))
	_touch_tap(10, (explorer._rects["telescope"] as Rect2).get_center())
	await process_frame
	await process_frame
	var tel = explorer.telescope()
	_check(tel != null and tel.active, "Telescope opens over the held-finger session")
	_touch(11, true, Vector2(640, 360))
	_drag(11, Vector2(700, 360), Vector2(60, 0))
	_touch(11, false, Vector2(700, 360))
	_check(tel._touches.is_empty(), "Telescope finger releases cleanly")
	view._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(explorer.active and not tel.active, "Android Back leaves the telescope one level")
	view._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0, "Android Back returns from observing to the cab")
	_check(view._touches.is_empty() and view._look_reset.visible, "Clean cab state after telescope and Android Back return")
	_check(is_equal_approx(view.view.camera.fov, fov0), "Telescope leg restores the camera FOV")
	var yaw_after_back: float = view._look_yaw
	_touch(12, true, Vector2(640, 380))
	_drag(12, Vector2(760, 380), Vector2(120, 0))
	_touch(12, false, Vector2(760, 380))
	_check(absf(view._look_yaw - yaw_after_back) > 0.05, "Touch turns the cab view after the Android Back return")
	# Review (VIII-C0): the entry star must take only the release of the
	# finger that pressed it. Here the camera finger lifts FIRST and
	# outside the star while the star finger is still down: the foreign
	# release must neither cancel the entry press nor stick in ViewMode.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(20, true, Vector2(640, 380))
	_touch(21, true, explorer.entry_rect().get_center())
	_touch(20, false, Vector2(640, 380))
	_check(view._touches.is_empty(), "Foreign finger release reaches ViewMode and does not cancel the entry press")
	_touch(21, false, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Star finger release opens the planetarium after the foreign finger lifted")
	_check(view._touches.is_empty(), "No ViewMode finger survives the reverse-release entry")
	_touch_tap(22, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0 and view._look_reset.visible, "Reverse-release return restores the cab with its HUD")
	var yaw_after_reverse: float = view._look_yaw
	_touch(23, true, Vector2(640, 380))
	_drag(23, Vector2(760, 380), Vector2(120, 0))
	_touch(23, false, Vector2(760, 380))
	_check(absf(view._look_yaw - yaw_after_reverse) > 0.05, "Touch turns the cab after the reverse-release return")
	# The star finger itself releasing outside the star aborts the
	# entry without opening, and the held camera finger must then
	# release normally instead of sticking.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(24, true, Vector2(640, 380))
	_touch(25, true, explorer.entry_rect().get_center())
	_touch(25, false, Vector2(640, 380))
	await process_frame
	_check(not explorer.active, "Star finger released outside the star does not open the planetarium")
	_check(view._touches.has(24), "Camera finger stays tracked after the aborted entry")
	_touch(24, false, Vector2(640, 380))
	_check(view._touches.is_empty(), "Camera finger releases normally after the aborted entry")
	# A finger held down across the whole planetarium visit and the
	# Android Back return: its late drag and release are ignored.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(26, true, Vector2(640, 380))
	_touch_tap(27, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and view._touches.is_empty(), "Held-across-Back entry drops the ViewMode finger")
	view._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB, "Android Back returns with the finger still down")
	var yaw_held: float = view._look_yaw
	_drag(26, Vector2(760, 380), Vector2(120, 0))
	_touch(26, false, Vector2(760, 380))
	_check(is_equal_approx(view._look_yaw, yaw_held) and view._touches.is_empty(), "Late drag and release of the held finger are ignored after the return")
	var yaw_after_held: float = view._look_yaw
	_touch(28, true, Vector2(640, 380))
	_drag(28, Vector2(760, 380), Vector2(120, 0))
	_touch(28, false, Vector2(760, 380))
	_check(absf(view._look_yaw - yaw_after_held) > 0.05, "Camera touch works after the held finger lifts")
	# Review round 2: a star press armed while a second finger hides the
	# star (Environment popover) must be forgotten; otherwise the next
	# press of the same index on the cab camera gets its release eaten
	# by the star and sticks in ViewMode.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(30, true, explorer.entry_rect().get_center())
	_touch_tap(31, view._env_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	explorer.refresh_entry()
	_check(view._env_open and not explorer.entry_shown(), "Environment popover hides the star during its press")
	_touch(30, false, explorer.entry_rect().get_center())
	_escape_key()
	await process_frame
	await process_frame
	explorer.refresh_entry()
	_check(not view._env_open and explorer.entry_shown(), "Star returns after the Environment popover closes")
	var yaw_after_hidden: float = view._look_yaw
	_touch(30, true, Vector2(640, 380))
	_drag(30, Vector2(760, 380), Vector2(120, 0))
	_touch(30, false, Vector2(760, 380))
	await process_frame
	_check(not explorer.active, "Camera touch after the hidden-star episode does not open the planetarium")
	_check(view._touches.is_empty(), "No stuck ViewMode finger after the hidden-star episode")
	_check(absf(view._look_yaw - yaw_after_hidden) > 0.05, "Camera touch turns the cab after the hidden-star episode")
	view.reset_look()
	var yaw_after_hidden2: float = view._look_yaw
	_touch(32, true, Vector2(640, 380))
	_drag(32, Vector2(760, 380), Vector2(120, 0))
	_touch(32, false, Vector2(760, 380))
	_check(absf(view._look_yaw - yaw_after_hidden2) > 0.05, "Next camera touch still turns after the hidden-star episode")
	# A canceled release of the star finger must not open the mode.
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_touch(33, true, explorer.entry_rect().get_center())
	_touch(33, false, explorer.entry_rect().get_center(), true)
	await process_frame
	_check(not explorer.active, "Canceled star release does not open the planetarium")
	_touch_tap(33, explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Normal star tap still opens after the canceled release")
	_touch_tap(34, (explorer._rects["back"] as Rect2).get_center())
	await process_frame
	await process_frame
	_check(not explorer.active and view.mode == ViewMode.CAB and view.subject_id == subject0 and view._touches.is_empty(), "Clean cab return after the canceled-release leg")
	_check_input_clean(view, "after cab Sky Explorer checks")
	state.time_mode = time_before
	_world._apply_sky_preference()
	_world._set_day_phase(phase_before)
	if auto_before:
		_world.set_day_auto(true, auto_minutes_before)


## Telescope (IV-E2): lazy build, slot open, tracking by id, zoom
## limits into the stylized detail, parallactic orientation,
## Galilean moon sides, Saturn ring orientation, constant-pixel
## stars, the Sun iris block, horizon stop, a planet setting while
## its detail is open, pause and view-mode switch with the detail
## open, classic-sky exit and texture release on close.
func _telescope_checks() -> void:
	var view = _world.view_mode
	var explorer = view._explorer
	var sky = view.view.astronomical_sky
	var state = _world.sky_state
	var phase_before: String = str(_world._day_phase)
	var time_before: String = state.time_mode
	var auto_before: bool = _world._day_auto
	var auto_minutes_before: int = _world._day_auto_minutes
	var mode_before: int = view.mode
	if mode_before == ViewMode.MAP:
		_world.set_view_mode(ViewMode.LANDSCAPE)
		await _settle()
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._apply_sky_preference()
	_world.set_day_auto(true, 20)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 180:
		await process_frame
		if sky.explorer_available() and _world._day_phase == "night":
			break
	for i in 60:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.telescope() == null, "Telescope node does not exist before first open (lazy)")
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Observing active for the telescope checks")
	sky.refresh(_world.world_state, 0.0, true)
	var _mw_before: bool = sky.milky_way_layer != null and sky.milky_way_layer.visible
	var jupiter: Dictionary = {}
	var bright_star: Dictionary = {}
	var moon_desc: Dictionary = {}
	for entry in sky.visible_sky_objects(true, 3.0):
		var found: Dictionary = entry
		if str(found.get("kind", "")) == "planet" and str(found.get("body_key", "")) == "jupiter":
			jupiter = found
		elif str(found.get("kind", "")) == "star" and bright_star.is_empty() \
				and float(found.get("alt_deg", -90.0)) > 25.0 and float(found.get("alt_deg", -90.0)) < 55.0 \
				and float(found.get("az_deg", 0.0)) > 180.0 and float(found.get("az_deg", 0.0)) < 330.0:
			bright_star = found  # a western star that sets within hours
		elif str(found.get("kind", "")) == "moon" and moon_desc.is_empty():
			moon_desc = found
	_check(not jupiter.is_empty() and not bright_star.is_empty(), "Deterministic night offers Jupiter and a bright star (telescope stage)")
	if jupiter.is_empty():
		return
	var jdir: Vector3 = jupiter["dir"]
	explorer.az_deg = fposmod(rad_to_deg(atan2(jdir.x, -jdir.z)), 360.0)
	explorer.el_deg = float(jupiter["alt_deg"])
	explorer.update_camera(0.0)
	explorer.tap_at(root.get_visible_rect().size * 0.5)
	_check(str(explorer.selected.get("id", "")) == "planet:jupiter", "Centre tap picks Jupiter before the telescope")
	var fov_before: float = explorer.fov_deg
	_touch_tap(71, (explorer._rects["telescope"] as Rect2).get_center())
	await process_frame
	var tel = explorer.telescope()
	_check(tel != null and tel.active, "Telescope slot opens the telescope")
	_check(tel != null and tel.first_open_msec >= 0, "First (cold) telescope open is measured")
	_check(tel != null and tel.target_id == "planet:jupiter", "Telescope locks onto the picked planet")
	_check(sky.sun_suppressed, "Sun disc suppressed while the telescope is up")
	_check(sky.planets_suppressed and sky.constellation_art_suppressed, "Stylized planet points and constellation art suppressed in the telescope")
	sky.refresh(_world.world_state, 0.0, true)
	_check(sky.planet_layer != null and not sky.planet_layer.visible and not sky.planet_layer.mesh_instance.visible, "Planet glow quads hidden in the telescope (no white blowout at tiny FOV)")
	var _tel_jupiter_seen := false
	for _entry in sky.visible_sky_objects(true, 3.0):
		var _ed: Dictionary = _entry
		if str(_ed.get("body_key")) == "jupiter":
			_tel_jupiter_seen = true
	_check(_tel_jupiter_seen, "Planet descriptors stay live for telescope discs while glow quads are suppressed")
	if sky.moon_material != null:
		var moon_param = sky.moon_material.get_shader_parameter("surface_texture")
		_check(moon_param != null and not str((moon_param as Texture2D).resource_path).ends_with("moon_surface_512.png"), "Moon disc uses the lazy 2K telescope texture (dimmed runtime copy)")
	else:
		_check(sky._moon_hires_on, "Moon hi-res swap armed (standard fallback keeps the baked phase texture)")
	_check(absf(sky.moon_angular_radius_rad() - AstronomicalSky.MOON_REAL_RADIUS_RAD) < 0.00001, "Telescope Moon shows its TRUE angular size (storybook style scale cancelled)")
	_check(absf(sky.moon_size_multiplier * AstronomicalSky.moon_style_scale(str(sky.state.moon_style)) - 1.0) < 0.00001, "Moon size multiplier cancels the style scale exactly")
	explorer.update_camera(0.0)
	_check(absf(explorer.el_deg - float(jupiter["alt_deg"])) < 0.6, "Telescope aims at the followed planet")
	_check(absf(explorer.fov_deg - tel.vfov_for_field(tel.field_deg)) < 0.01, "Camera FOV follows the true eyepiece field")
	# Real view must actually DRAW Jupiter + Galilean moons in the
	# SubViewport (regression: discs parented in the main tree
	# rendered for the wrong camera and the eyepiece stayed empty).
	_check(tel.get_viewport() == explorer._vm.viewport, "Telescope 3D nodes live inside the SubViewport world")
	var _jup_disc: MeshInstance3D = tel._discs["jupiter"]
	_check(_jup_disc.visible and _jup_disc.is_inside_tree(), "Jupiter true-size disc is shown in the real view")
	var _moons_shown := 0
	for _dot in tel._moon_dots:
		if (_dot as MeshInstance3D).visible:
			_moons_shown += 1
	_check(_moons_shown >= 3, "At least 3 Galilean moon points shown in the real view (%d)" % _moons_shown)
	# Constellation lines carry angular width: inside the eyepiece
	# one segment fills the field as a bar, so the telescope turns
	# them off (the preference itself is untouched). Dance: close,
	# turn lines on (layer materializes), reopen, refresh.
	var _lines_before := str(sky.state.constellation_lines_mode)
	tel.close()
	sky.set_constellation_lines_mode("all")
	sky.refresh(_world.world_state, 0.0, true)
	_check(sky.constellation_layer != null and sky.constellation_layer.lines_mode == "all", "Stage check: constellation layer exists with lines on before the telescope")
	explorer.open_telescope()
	sky.refresh(_world.world_state, 0.0, true)
	# Both modes suppressed => _update_constellations hides the
	# whole layer instead of re-moding it (lines_mode stays stale),
	# so the observable contract is: layer + line mesh not drawn.
	_check(sky.constellation_lines_suppressed and sky.constellation_layer != null and not sky.constellation_layer.visible, "Constellation lines forced off inside the telescope")
	_check(sky.constellation_layer.lines_instance == null or not sky.constellation_layer.lines_instance.visible, "Constellation line mesh hidden inside the telescope")
	sky.set_constellation_lines_mode(_lines_before)
	sky.refresh(_world.world_state, 0.0, true)
	# Real-view screen offsets of the Galilean moons from Jupiter
	# (the projection the detail must reproduce).
	explorer.update_camera(0.0)
	var _jup_px: Vector2 = tel.screen_point((tel._discs["jupiter"] as Node3D).global_position)
	var _real_moon_px: Dictionary = {}
	var _eph_moons: Array = tel._eph_jup.get("moons", [])
	var _behind_ok := true
	for i in tel._moon_dots.size():
		var _md: MeshInstance3D = tel._moon_dots[i]
		if i < _eph_moons.size() and bool((_eph_moons[i] as Dictionary).get("behind_disc", false)) and _md.visible:
			_behind_ok = false
		if _md.visible:
			_real_moon_px[i] = tel.screen_point(_md.global_position) - _jup_px
	_check(_behind_ok, "Moons hidden behind Jupiter are not drawn in the real view")
	# Zoom to the real-view limit, then one more pinch into detail.
	tel.field_deg = tel.FIELD_MIN_DEG
	tel._zoom_by(0.9)
	_check(tel.detail_active and tel.detail_body == "jupiter", "Zoom past the real limit flows into the Jupiter detail")
	explorer.update_camera(0.0)
	_check(not sky.stars_suppressed, "The stylized detail keeps the sky's starfield as its backdrop")
	var _full_r: float = minf(explorer._size.x, explorer._size.y) * 0.4
	_check(absf(float(tel.eyepiece_geometry()["radius"]) - _full_r) < 0.5, "Detail keeps the full eyepiece circle after zooming to 0.4 deg (%.1f vs %.1f)" % [float(tel.eyepiece_geometry()["radius"]), _full_r])
	explorer.update_camera(0.0)
	var jd_now: float = sky.telescope_jd()
	var ds_jup: Dictionary = PlanetDisc.disc_state("jupiter", jd_now, float(state.latitude_deg), float(state.longitude_deg))
	var basis_now := SkyMath.j2000_to_world_basis(jd_now, float(state.latitude_deg), float(state.longitude_deg), true)
	var pole_world: Vector3 = (basis_now * (ds_jup["pole_dir_j2000"] as Vector3)).normalized()
	var expected_roll: float = tel.north_screen_angle_deg(jdir, pole_world)
	var got_roll: float = tel.detail_screen_angle_deg()
	_check(absf(wrapf(got_roll - expected_roll + 180.0, 0.0, 360.0) - 180.0) < 2.0, "Detail orientation follows celestial north (parallactic, +-2 deg)")
	# Each moon must sit in the detail in the same screen direction
	# as in the real view (sky east is LEFT when north is up).
	var _det_center: Vector2 = tel.screen_point(tel._detail_disc.global_position)
	var moon_side_ok := true
	var _moons_compared := 0
	var _worst_deg := 0.0
	for i in _real_moon_px:
		var _real_off: Vector2 = _real_moon_px[i]
		if _real_off.length() < 2.0:
			continue
		var _dm: MeshInstance3D = tel._detail_moons[i]
		if not _dm.visible:
			moon_side_ok = false
			continue
		var _det_off: Vector2 = tel.screen_point(_dm.global_position) - _det_center
		var _err := absf(rad_to_deg(_real_off.angle_to(_det_off)))
		_worst_deg = maxf(_worst_deg, _err)
		if _err > 5.0:
			moon_side_ok = false
		_moons_compared += 1
	_check(moon_side_ok and _moons_compared >= 2, "Galilean moons in detail lie where the real view shows them (%d compared, worst %.1f deg)" % [_moons_compared, _worst_deg])
	var _behind_detail_ok := true
	for i in mini(_eph_moons.size(), tel._detail_moons.size()):
		if bool((_eph_moons[i] as Dictionary).get("behind_disc", false)) and (tel._detail_moons[i] as MeshInstance3D).visible:
			_behind_detail_ok = false
	_check(_behind_detail_ok, "Moons hidden behind Jupiter are not drawn in the detail")
	# Tap off the disc returns to the real view.
	var geo: Dictionary = tel.eyepiece_geometry()
	tel._tap((geo["center"] as Vector2) + Vector2(float(geo["radius"]) * 0.92, 0.0))
	_check(not tel.detail_active, "Tap off the detail disc returns to the real view")
	# Saturn detail: rings aligned with the pole. Staged at 20:00,
	# when Saturn is still above the horizon (it sets by 21:30 --
	# see the setting-planet checks at the end of this function).
	state.set_custom_datetime(2025, 1, 16, 20, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	_check(tel.enter_detail("saturn"), "Saturn detail opens")
	explorer.update_camera(0.0)
	var jd_sat: float = sky.telescope_jd()
	var ds_sat: Dictionary = PlanetDisc.disc_state("saturn", jd_sat, float(state.latitude_deg), float(state.longitude_deg))
	var basis_sat := SkyMath.j2000_to_world_basis(jd_sat, float(state.latitude_deg), float(state.longitude_deg), true)
	var pole_sat: Vector3 = (basis_sat * (ds_sat["pole_dir_j2000"] as Vector3)).normalized()
	var ring_z: Vector3 = (tel._detail_ring_far as Node3D).global_transform.basis.z.normalized()
	var ring_err := rad_to_deg(ring_z.angle_to(pole_sat))
	ring_err = minf(ring_err, rad_to_deg(ring_z.angle_to(-pole_sat)))
	var ring_local_z: Vector3 = (tel._detail_ring_far as Node3D).transform.basis.z.normalized()
	var cam_basis_now: Basis = explorer.basis_of(explorer.az_deg, explorer.el_deg)
	var local_expected: Vector3 = (cam_basis_now.inverse() * pole_sat).normalized()
	_check(ring_err < 3.0, "Saturn detail rings lie in the equatorial plane (normal along the pole; err %.2f deg ring_z=%s pole=%s local_z=%s local_exp=%s)" % [ring_err, str(ring_z), str(pole_sat), str(ring_local_z), str(local_expected)])
	_check((tel._detail_ring_far as MeshInstance3D).visible, "Saturn detail shows its rings")
	var _fit_ok := true
	var _fit_max := 0.0
	for _frac in [tel.DETAIL_FRAC_DEFAULT, 0.80]:
		tel.detail_frac = _frac
		explorer.update_camera(0.0)
		var _geo_s: Dictionary = tel.eyepiece_geometry()
		var _c_s: Vector2 = _geo_s["center"]
		var _r_s: float = _geo_s["radius"]
		var _max_px := 0.0
		for _ring in [tel._detail_ring_far, tel._detail_ring_near]:
			var _gt: Transform3D = (_ring as Node3D).global_transform
			var _sign := 1.0 if _ring == tel._detail_ring_far else -1.0
			for k in 25:
				var _a := PI * float(k) / 24.0 * _sign
				var _p := _gt * Vector3(cos(_a) * tel.RING_OUTER_RATIO, sin(_a) * tel.RING_OUTER_RATIO, 0.0)
				_max_px = maxf(_max_px, tel.screen_point(_p).distance_to(_c_s))
		_fit_max = maxf(_fit_max, _max_px / maxf(_r_s, 1.0))
		if _max_px > _r_s * 0.86 or _max_px < _r_s * 0.5:
			_fit_ok = false
	tel.detail_frac = tel.DETAIL_FRAC_DEFAULT
	_check(_fit_ok, "Saturn rings fit inside the eyepiece at the default and the max pinch (outer edge %.3f of the radius)" % _fit_max)
	tel.exit_detail()
	# Tracking follows the planet as JD flows.
	var az_before: float = explorer.az_deg
	state.set_custom_datetime(2025, 1, 16, 21, 40, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	explorer._selected_refresh_msec = 0
	explorer.update_camera(0.0)
	_check(absf(wrapf(explorer.az_deg - az_before + 180.0, 0.0, 360.0) - 180.0) > 0.3, "Telescope tracking follows Jupiter as time flows")
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	explorer.update_camera(0.0)
	# Standard (shader-free) fallback: opaque textured spheres turned
	# to the planet pole, never flat equirectangular squares.
	var _kind_before: String = str(sky.renderer_kind)
	sky.set_renderer_kind("standard")
	sky.refresh(_world.world_state, 0.0, true)
	explorer.update_camera(0.0)
	var _std_disc: MeshInstance3D = tel._discs["jupiter"]
	_check(_std_disc.mesh is SphereMesh and _std_disc.visible and _std_disc.material_override is StandardMaterial3D \
		and (_std_disc.material_override as StandardMaterial3D).albedo_texture != null, "Standard fallback draws Jupiter as a textured sphere, not a quad")
	_check(tel.enter_detail("jupiter"), "Standard fallback opens the Jupiter detail")
	explorer.update_camera(0.0)
	_check(tel._detail_disc.mesh is SphereMesh and tel._detail_disc.visible, "Standard detail disc is a sphere")
	var _std_expected: float = tel.north_screen_angle_deg(jdir, pole_world)
	var _std_got: float = tel.detail_screen_angle_deg()
	_check(absf(wrapf(_std_got - _std_expected + 180.0, 0.0, 360.0) - 180.0) < 2.0, "Standard detail sphere pole follows the sky (+-2 deg)")
	state.set_custom_datetime(2025, 1, 16, 20, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	tel.enter_detail("saturn")
	explorer.update_camera(0.0)
	_check(tel._detail_disc.mesh is SphereMesh and (tel._detail_ring_far as MeshInstance3D).visible, "Standard Saturn detail: sphere with rings")
	tel.exit_detail()
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	# Entering the constant-pixel mode is a hard standard rebuild,
	# never throttled behind the 250 ms movement window.
	tel.close()
	sky.refresh(_world.world_state, 0.0, true)
	explorer.open_telescope()
	sky.refresh(_world.world_state, 0.016, false)
	_check(sky._std_px_mode_built, "Standard starfield rebuilds in pixel mode on the first telescope frame")
	# Shared ephemeris: forced refresh ticks at one JD reuse it.
	var _eph_before: int = tel.eph_computations
	for i in 5:
		tel._refresh_msec = 0
		explorer.update_camera(0.0)
	_check(tel.eph_computations == _eph_before, "Telescope refresh ticks at one instant reuse the shared ephemeris (%d -> %d)" % [_eph_before, tel.eph_computations])
	sky.set_renderer_kind(_kind_before)
	sky.refresh(_world.world_state, 0.0, true)
	explorer.update_camera(0.0)
	_check(str(tel.snapshot().get("renderer", "")) == _kind_before and (_kind_before != "shader" or not ((tel._discs["jupiter"] as MeshInstance3D).mesh is SphereMesh)), "Renderer switch back rebuilds the telescope for the shader path")
	# Back steps exactly one level (Android Back, Esc, back arrow).
	tel.enter_detail("jupiter")
	view.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(explorer.active and tel.active and not tel.detail_active, "Android Back in detail returns to the real view, not the landscape")
	tel.enter_detail("jupiter")
	var _esc := InputEventKey.new()
	_esc.keycode = KEY_ESCAPE
	_esc.physical_keycode = KEY_ESCAPE
	_esc.pressed = true
	explorer.handle_input(_esc)
	_check(tel.active and not tel.detail_active, "Esc in detail returns to the real view")
	tel.enter_detail("jupiter")
	_touch_tap(73, tel.back_rect().get_center())
	await process_frame
	_check(tel.active and not tel.detail_active, "Back arrow in detail returns to the real view")
	view.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(explorer.active and not tel.active, "Android Back in the real view returns to observing")
	_check(not quit_on_go_back, "quit_on_go_back stays off while observing continues")
	# Every open starts at the default field and detail size.
	explorer.open_telescope()
	tel.field_deg = tel.FIELD_MIN_DEG
	tel.detail_frac = 0.8
	tel.close()
	explorer.open_telescope()
	_check(is_equal_approx(tel.field_deg, tel.FIELD_DEFAULT_DEG) and is_equal_approx(tel.detail_frac, tel.DETAIL_FRAC_DEFAULT), "Reopening resets the field and the detail size")
	explorer.update_camera(0.0)
	# Pointer cancel and cancelled releases trigger nothing.
	var _geo_c: Dictionary = tel.eyepiece_geometry()
	var _press := InputEventScreenTouch.new()
	_press.index = 9
	_press.pressed = true
	_press.position = _geo_c["center"]
	explorer.handle_input(_press)
	_check(tel._touches.size() == 1 and tel._dragging, "Stage: a finger is down inside the eyepiece")
	explorer.cancel_pointer()
	_check(tel._touches.is_empty() and not tel._dragging and not tel._tap_possible, "SkyExplorer.cancel_pointer clears the telescope gesture too")
	var _rel := InputEventScreenTouch.new()
	_rel.index = 9
	_rel.position = _geo_c["center"]
	explorer.handle_input(_rel)
	_check(tel.active and not tel.detail_active, "A release after cancel_pointer does not tap (no detail on the centred planet)")
	var _bp := InputEventScreenTouch.new()
	_bp.index = 10
	_bp.pressed = true
	_bp.position = tel.back_rect().get_center()
	explorer.handle_input(_bp)
	var _br := InputEventScreenTouch.new()
	_br.index = 10
	_br.canceled = true
	_br.position = tel.back_rect().get_center()
	explorer.handle_input(_br)
	_check(tel.active and tel._touches.is_empty(), "A cancelled release on the back arrow does not leave the telescope")
	var _cp := InputEventScreenTouch.new()
	_cp.index = 11
	_cp.pressed = true
	_cp.position = _geo_c["center"]
	explorer.handle_input(_cp)
	var _cr := InputEventScreenTouch.new()
	_cr.index = 11
	_cr.canceled = true
	_cr.position = _geo_c["center"]
	explorer.handle_input(_cr)
	_check(not tel.detail_active, "A cancelled release on the centred planet does not open its detail")
	var _sel_before := str(explorer.selected.get("id", ""))
	var _target_before: String = tel.target_id
	var _outside: Vector2 = (_geo_c["center"] as Vector2) + Vector2(float(_geo_c["radius"]) * 1.15, 0.0)
	tel._tap(_outside)
	_check(not tel.detail_active and str(explorer.selected.get("id", "")) == _sel_before and tel.target_id == _target_before, "A tap outside the eyepiece circle picks nothing")
	# Constant-pixel stars: standard mesh quads at two FOVs project
	# to the same pixel size; the shader uniform follows the mode.
	var mesh_wide: ArrayMesh = sky.build_standard_mesh(basis_now, 180.0, 1.0, 6.5, 1.0, 1.0, 0.52, true, 1200.0, 60.0)
	var mesh_narrow: ArrayMesh = sky.build_standard_mesh(basis_now, 180.0, 1.0, 6.5, 1.0, 1.0, 0.52, true, 1200.0, 3.0)
	_check(mesh_wide != null and mesh_narrow != null and mesh_wide.get_surface_count() > 0, "Pixel-standard star meshes build at both FOVs")
	if mesh_wide != null and mesh_narrow != null and mesh_wide.get_surface_count() > 0:
		var vw: PackedVector3Array = mesh_wide.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var vn: PackedVector3Array = mesh_narrow.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var px_wide := (vw[1] - vw[0]).length() / 180.0 * (1.0 / tan(deg_to_rad(30.0))) * 600.0
		var px_narrow := (vn[1] - vn[0]).length() / 180.0 * (1.0 / tan(deg_to_rad(1.5))) * 600.0
		_check(absf(px_wide - px_narrow) / maxf(px_wide, 0.001) < 0.02, "Standard star quads keep constant pixel size across FOV (%.2f vs %.2f px)" % [px_wide, px_narrow])
	if sky.material != null:
		_check(is_equal_approx(float(sky.material.get_shader_parameter("pixel_mode")), 1.0), "Starfield shader runs in constant-pixel mode during the telescope")
	# Back arrow returns to observing, textures released, every
	# suppressed layer really drawn again.
	sky.set_constellation_lines_mode("all")
	sky.refresh(_world.world_state, 0.0, true)
	_touch_tap(72, tel.back_rect().get_center())
	await process_frame
	_check(not tel.active and explorer.active, "Back arrow returns to observing in the same direction")
	sky.refresh(_world.world_state, 0.0, true)
	_check(sky.planet_layer != null and sky.planet_layer.visible and sky.planet_layer.mesh_instance.visible, "Planet glow layer really shows again after the telescope")
	_check(sky.constellation_layer != null and sky.constellation_layer.visible and sky.constellation_layer.lines_instance != null and sky.constellation_layer.lines_instance.visible, "Constellation lines really show again after the telescope")
	_check((sky.milky_way_layer != null and sky.milky_way_layer.visible) == _mw_before, "Milky Way layer visibility restored after the telescope (before: %s)" % str(_mw_before))
	sky.set_constellation_lines_mode(_lines_before)
	sky.refresh(_world.world_state, 0.0, true)
	_check(not sky.sun_suppressed, "Sun suppression lifts on telescope close")
	_check(not sky.planets_suppressed and not sky.constellation_art_suppressed and not sky.constellation_lines_suppressed and not sky.milkyway_suppressed, "Planet/art/lines/Milky Way suppression lifts on telescope close")
	# Pleiades cone (J2000 RA 56.75, Dec +24.12): the bright catalog
	# alone must offer the cluster's bright members, and the lazy
	# faint catalog adds the mag 6.5-8 background (telescope cone).
	var _pleiades_dir := Vector3(cos(deg_to_rad(24.12)) * cos(deg_to_rad(56.75)), cos(deg_to_rad(24.12)) * sin(deg_to_rad(56.75)), sin(deg_to_rad(24.12))).normalized()
	var _pleiades_bright: int = sky.catalog.stars_in_cone(_pleiades_dir, 3.3, 8.0).size() if sky.catalog != null else 0
	_check(_pleiades_bright >= 6, "Pleiades cone holds at least 6 bright members (%d)" % _pleiades_bright)
	var _faint_cat = tel._faint_catalog
	_check(_faint_cat != null and _faint_cat.loaded, "Telescope faint catalog (hyg_faint_stars.bin) loaded lazily")
	var _pleiades_faint: int = _faint_cat.stars_in_cone(_pleiades_dir, 3.3, 8.0).size() if _faint_cat != null else 0
	_check(_pleiades_faint >= 10, "Pleiades cone holds at least 10 faint (mag 6.5-8) stars (%d)" % _pleiades_faint)
	# Telescope aimed at the Pleiades draws the faint cone.
	explorer._clear_selection()
	var _pl_world: Vector3 = (sky._last_basis * _pleiades_dir).normalized()
	_check(_pl_world.y > 0.3, "Stage: the Pleiades stand high on the test night")
	explorer.az_deg = fposmod(rad_to_deg(atan2(_pl_world.x, -_pl_world.z)), 360.0)
	explorer.el_deg = rad_to_deg(asin(clampf(_pl_world.y, -1.0, 1.0)))
	explorer.update_camera(0.0)
	explorer.open_telescope()
	tel.field_deg = 3.0
	tel._refresh(true)
	explorer.update_camera(0.0)
	var _fm: Mesh = tel._faint_instance.mesh
	var _fq := 0
	if _fm != null and _fm.get_surface_count() > 0:
		_fq = (_fm.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 4
	_check(_fq >= 10 and tel._faint_instance.visible, "Telescope on the Pleiades draws a non-empty faint-star mesh (%d stars)" % _fq)
	_check(tel._faint_descriptors.size() >= 10, "Pleiades faint stars are pickable in the telescope (%d)" % tel._faint_descriptors.size())
	print("TELCHK moons_compared=%d worst_deg=%.2f saturn_fit=%.3f pleiades_quads=%d pleiades_pickable=%d faint_main_stars=%.0f star_limit=%.2f mw_before=%s" % [
		_moons_compared, _worst_deg, _fit_max, _fq, tel._faint_descriptors.size(), float(tel.faint_main_stars), float(sky._star_mag_limit), str(_mw_before)])
	_check(sky.stars_suppressed and not sky.visible and tel.faint_main_stars >= 6, "Real view draws every star once: starfield hidden, the cone holds the bright members (%d)" % tel.faint_main_stars)
	var _body_r: float = float(sky._bodies_radius)
	var _fr: float = tel._faint_instance.global_transform.basis.x.length()
	_check(_fr > _body_r * 0.98 + 0.5 and _fr < _body_r, "Faint stars sit between the Moon and the star sphere (%.1f, Moon %.1f, sphere %.1f)" % [_fr, _body_r * 0.98, _body_r])
	var _ff: float = (tel._faint_instance.material_override as StandardMaterial3D).albedo_color.r
	_check(absf(_ff - clampf(float(sky._visibility) * float(sky._star_weather_att), 0.0, 1.0)) < 0.01, "Faint stars follow the live star visibility and weather (%.3f)" % _ff)
	if not tel._faint_descriptors.is_empty():
		var _faint0: Dictionary = tel._faint_descriptors[0]
		explorer.selected = tel._fresh_faint(_faint0)
		explorer._selected_refresh_msec = 0
		explorer.refresh_selection_dir()
		_check(str(explorer.selected.get("id", "")) == str(_faint0["id"]), "A selected faint star survives the explorer's selection refresh")
		explorer._clear_selection()
	# A fast drag past the cone margin rebuilds in the same frame,
	# even inside the refresh throttle; a small move waits for it.
	var _rb0: int = tel.faint_rebuilds
	tel._refresh_msec = Time.get_ticks_msec()
	explorer.el_deg -= 0.5
	explorer.update_camera(0.0)
	_check(tel.faint_rebuilds == _rb0, "A small drag inside the cone margin waits for the refresh tick")
	var _margin: float = tel.field_deg * 0.30 + 0.60
	tel._refresh_msec = Time.get_ticks_msec()
	explorer.el_deg -= _margin + 0.3
	explorer.update_camera(0.0)
	var _aim_now := SkyExplorer.basis_of(explorer.az_deg, explorer.el_deg) * Vector3.FORWARD
	_check(tel.faint_rebuilds == _rb0 + 1 and rad_to_deg(tel._faint_built_aim.angle_to(_aim_now)) < 0.01, "A drag past the cone margin rebuilds the star cone in the same frame")
	tel.close()
	# Low live limit (twilight, rain, fog): the brightest star the
	# explorer still shows must stay in the telescope.
	sky.refresh(_world.world_state, 0.0, true)
	sky._star_mag_limit = 0.5
	var _brightest: Dictionary = {}
	for _entry in sky.visible_sky_objects(true, 3.0):
		var _bd: Dictionary = _entry
		if str(_bd.get("kind", "")) == "star" and (_brightest.is_empty() or float(_bd["vmag"]) < float(_brightest["vmag"])):
			_brightest = _bd
	_check(not _brightest.is_empty(), "Stage: a bright star stays visible to the explorer at a 0.5 mag limit")
	if not _brightest.is_empty():
		var _bdir: Vector3 = _brightest["dir"]
		explorer.az_deg = fposmod(rad_to_deg(atan2(_bdir.x, -_bdir.z)), 360.0)
		explorer.el_deg = rad_to_deg(asin(clampf(_bdir.y, -1.0, 1.0)))
		explorer.update_camera(0.0)
		explorer.open_telescope()
		_check(tel._faint_instance.mesh != null and tel.faint_main_stars >= 1 and tel._faint_instance.visible, "At a low limit the telescope still shows the bright star the explorer shows (%s, %.2f mag)" % [str(_brightest.get("id", "")), float(_brightest["vmag"])])
		tel.close()
	sky.refresh(_world.world_state, 0.0, true)
	sky.refresh(_world.world_state, 0.0, true)
	_check(not sky.stars_suppressed and sky.visible, "The starfield shows again after the telescope closes")
	_check(is_equal_approx(explorer.fov_deg, fov_before), "Pre-telescope FOV restored on close")
	if sky.moon_material != null:
		var moon_back = sky.moon_material.get_shader_parameter("surface_texture")
		_check(moon_back != null and str((moon_back as Texture2D).resource_path).ends_with("moon_surface_512.png"), "Moon texture restored after the telescope")
	if sky.renderer_kind == "shader":
		_check((tel._disc_mats["jupiter"] as ShaderMaterial).get_shader_parameter("albedo_texture") == null, "Planet textures released on telescope close")
	# Sun block on a summer evening: scan for the twilight minute
	# where the Sun is still up AND the explorer stays available
	# (synchronous, so no frame runs the auto-exit meanwhile).
	var sun_stage_ok := false
	for minute in range(15 * 60 + 50, 17 * 60 + 10, 5):
		state.set_custom_datetime(2025, 1, 31, minute / 60, float(minute % 60), 0.0, 60)
		_world._refresh_day_light(true)
		sky.refresh(_world.world_state, 0.0, true)
		if sky.sun_dir.y > 0.0 and sky.explorer_available() and str(_world._day_phase) != "day":
			sun_stage_ok = true
			break
	_check(sun_stage_ok, "Stage check: a twilight minute with the Sun up and the explorer available")
	# Moon style A keeps the size multiplier unchanged, so nothing
	# but the suppression itself may hide the Sun (regression).
	var _style_before := str(state.moon_style)
	state.moon_style = "A"
	_world._apply_sky_preference()
	sky.refresh(_world.world_state, 0.0, true)
	_check(sky.sun_instance.visible, "Stage: the twilight Sun disc is drawn before the telescope (moon style A)")
	explorer._clear_selection()
	explorer.az_deg = fposmod(rad_to_deg(atan2(sky.sun_dir.x, -sky.sun_dir.z)), 360.0)
	explorer.el_deg = rad_to_deg(asin(clampf(sky.sun_dir.y, -1.0, 1.0)))
	explorer.update_camera(0.0)
	_check(explorer.open_telescope(), "Telescope reopens aimed at the Sun")
	_check(not sky.sun_instance.visible, "The Sun disc hides the moment the telescope opens (style A, no snap)")
	_check(tel._sun_blocked, "Eyepiece centre on the Sun closes the iris at once")
	for i in 3:
		sky.refresh(_world.world_state, 0.016, false)
	_check(not sky.sun_instance.visible, "The Sun disc stays hidden on regular sky frames in the telescope")
	var _sun_az: float = explorer.az_deg
	explorer.az_deg = wrapf(_sun_az + 30.0, 0.0, 360.0)
	explorer.update_camera(0.0)
	_check(not tel._sun_blocked, "The iris opens away from the Sun")
	tel._refresh_msec = Time.get_ticks_msec()
	explorer.az_deg = _sun_az
	explorer.update_camera(0.0)
	_check(tel._sun_blocked, "The iris closes on the very frame the aim reaches the Sun (no refresh tick)")
	tel.close()
	_check(sky.sun_instance.visible, "The Sun disc returns after the telescope closes")
	state.moon_style = _style_before
	_world._apply_sky_preference()
	# Between -2 and 0 degrees the sky still draws the Sun: block.
	var _low_aim := SkyMath.horizontal_to_world_dir(deg_to_rad(1.0), deg_to_rad(250.0))
	_check(tel.sun_blocks_aim(_low_aim, SkyMath.horizontal_to_world_dir(deg_to_rad(-1.0), deg_to_rad(250.0))), "A Sun 1 deg below the horizon (still drawn) closes the iris")
	_check(not tel.sun_blocks_aim(_low_aim, SkyMath.horizontal_to_world_dir(deg_to_rad(-3.0), deg_to_rad(250.0))), "A Sun 3 deg below the horizon (no longer drawn) does not")
	# Horizon stop: follow a bright star down to the horizon.
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	explorer.selected = bright_star.duplicate()
	explorer.open_telescope()
	tel._refresh(true)
	explorer.update_camera(0.0)
	var el_start: float = explorer.el_deg
	state.set_custom_datetime(2025, 1, 17, 3, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	explorer._selected_refresh_msec = 0
	for i in 8:
		tel.prepare_aim(0.5)
	_check(tel.active and explorer.el_deg >= 0.0 and explorer.el_deg < el_start, "Tracking stops at the horizon when the star sets (no error, landscape shows)")
	tel.close()
	# A planet that sets while its enlarged detail is open (Saturn,
	# 2025-01-16: alt ~+7 deg at 20:00, ~-7 deg at 21:30, lat/lon
	# defaults): sky time flows the same way the game flows it
	# (custom sky time + day-light refresh + sky refresh), and the
	# detail must hand back to the real telescope view on its own --
	# the child stays in the telescope and in the observation.
	for _kind in ["shader", "standard"]:
		sky.set_renderer_kind(_kind)
		state.set_custom_datetime(2025, 1, 16, 20, 0, 0.0, 60)
		_world._refresh_day_light(true)
		sky.refresh(_world.world_state, 0.0, true)
		explorer.open_telescope()
		tel._refresh(true)
		var _sat_up: Vector3 = tel._planet_dir("saturn")
		_check(_sat_up.y > 0.03, "Stage: Saturn is above the horizon before its detail (%s, alt %.1f deg)" % [_kind, rad_to_deg(asin(clampf(_sat_up.y, -1.0, 1.0)))])
		_check(tel.enter_detail("saturn") and tel.detail_active, "Saturn detail opens above the horizon (%s)" % _kind)
		explorer.update_camera(0.0)
		_check(tel._detail_disc.visible, "Saturn detail disc is drawn above the horizon (%s)" % _kind)
		state.set_custom_datetime(2025, 1, 16, 21, 30, 0.0, 60)
		_world._refresh_day_light(true)
		sky.refresh(_world.world_state, 0.0, true)
		tel._refresh(true)
		explorer._selected_refresh_msec = 0
		explorer.update_camera(0.0)
		var _sat_down: Vector3 = tel._planet_dir("saturn")
		_check(_sat_down.y < -0.03, "Stage: Saturn has set by 21:30 (%s, alt %.1f deg)" % [_kind, rad_to_deg(asin(clampf(_sat_down.y, -1.0, 1.0)))])
		_check(not tel.detail_active and tel.active and explorer.active, "Detail of a setting planet returns to the real telescope view, telescope and observation stay up (%s)" % _kind)
		_check(not tel._detail_root.visible, "The setting planet's enlarged detail is no longer drawn (%s)" % _kind)
		tel.close()
	sky.set_renderer_kind(_kind_before)
	sky.refresh(_world.world_state, 0.0, true)
	# Classic sky ends telescope and observing together.
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	explorer.open_telescope()
	state.sky_mode = "classic"
	_world._apply_sky_preference()
	explorer.refresh_entry()
	_check(not explorer.active and not tel.active, "Classic sky ends the telescope and observing together")
	state.sky_mode = "astronomical"
	_world._apply_sky_preference()
	sky.refresh(_world.world_state, 0.0, true)
	# Pause and view-mode switch with the detail open: pausing holds
	# the tracked detail still (and resuming tracks again), leaving
	# 3D for the 2D map ends observing and telescope cleanly, and
	# returning to the 3D overhead reopens nothing on its own.
	state.set_custom_datetime(2025, 1, 16, 21, 0, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	for i in 180:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Stage: entry star shows again for the pause and mode-switch checks")
	var _fov_pre_mode_switch: float = view.view.camera.fov
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active, "Stage: observing reopened for the pause and mode-switch checks")
	explorer.open_telescope()
	tel._refresh(true)
	_check(tel.enter_detail("jupiter") and tel.detail_active, "Stage: Jupiter detail opens at 21:00")
	explorer.update_camera(0.0)
	var _az_pause: float = explorer.az_deg
	var _el_pause: float = explorer.el_deg
	_world.set_simulation_paused(true)
	_world.advance_day_clock(600.0)
	tel._refresh(true)
	explorer.update_camera(0.0)
	_check(tel.detail_active and absf(explorer.az_deg - _az_pause) < 0.01 and absf(explorer.el_deg - _el_pause) < 0.01, "Paused simulation holds the tracked detail still")
	_world.set_simulation_paused(false)
	state.set_custom_datetime(2025, 1, 16, 21, 40, 0.0, 60)
	_world._refresh_day_light(true)
	sky.refresh(_world.world_state, 0.0, true)
	tel._refresh(true)
	explorer.update_camera(0.0)
	_check(tel.detail_active and absf(wrapf(explorer.az_deg - _az_pause + 180.0, 0.0, 360.0) - 180.0) > 0.3, "Resumed sky time tracks the planet in the detail again")
	view.set_mode(ViewMode.MAP)
	_check(not explorer.active and not tel.active and not tel.detail_active, "Switching to the 2D map ends observing and the telescope detail together")
	sky.refresh(_world.world_state, 0.0, true)
	_check(not sky.sun_suppressed, "The mode switch lifts the telescope Sun suppression")
	_world.set_view_mode(ViewMode.LANDSCAPE)
	await _settle()
	_check(not explorer.active and not tel.active, "Back in the 3D overhead nothing reopens on its own")
	# Regression: switching out of an open telescope through
	# ViewMode.set_mode ends the explorer with exit(false); the
	# eyepiece FOV (~2 deg) must not survive into the landscape.
	_check(absf(view.view.camera.fov - _fov_pre_mode_switch) < 0.01, "Camera FOV is restored after switching back from the map with the telescope detail open (camera %.2f deg, before %.2f)" % [view.view.camera.fov, _fov_pre_mode_switch])
	# Same switch out of plain observing (no telescope), pinch
	# zoomed to the limit: the narrowed FOV must not survive either.
	for i in 180:
		await process_frame
		if explorer.entry_shown():
			break
	_check(explorer.entry_shown(), "Stage: entry star shows again for the observing-only FOV check")
	_tap(explorer.entry_rect().get_center())
	await process_frame
	_check(explorer.active and not tel.active, "Stage: observing reopened without the telescope")
	explorer.fov_deg = explorer.FOV_MIN_DEG
	explorer.update_camera(0.0)
	_check(absf(view.view.camera.fov - explorer.FOV_MIN_DEG) < 0.01, "Stage: observing pinch zoom narrows the camera FOV")
	view.set_mode(ViewMode.MAP)
	_world.set_view_mode(ViewMode.LANDSCAPE)
	await _settle()
	_check(absf(view.view.camera.fov - _fov_pre_mode_switch) < 0.01, "Camera FOV is restored after switching back from the map with zoomed observing open (camera %.2f deg, before %.2f)" % [view.view.camera.fov, _fov_pre_mode_switch])
	_check_input_clean(view, "after telescope checks")
	state.time_mode = time_before
	_world._apply_sky_preference()
	_world._set_day_phase(phase_before)
	if auto_before:
		_world.set_day_auto(true, auto_minutes_before)
	if mode_before == ViewMode.MAP:
		_world.set_view_mode(ViewMode.MAP)
		await _settle()


## Regression: modal panels opened over 3D must own their input. ViewMode used
## to run its `_input` before the panels, so a click inside a panel started a
## camera gesture and the panel never saw the release; Escape left 3D instead
## of closing the panel, and a panel overlapping the cab picker opened it
## behind the panel.
func _modal_input_lock_checks(view: ViewMode) -> void:
	var Action = Main.Toolbar.Action
	var tb = _world._toolbar
	var real_fetcher = _world._updater.fetcher
	_world._updater.fetcher = func(_url): return OK
	_check(view.get_index() == tb.get_index() + 1, "ViewMode sits right behind the toolbar in tree order, ahead of the modals")
	var yaw0: float = view._look_yaw
	var focus0: Vector3 = view._focus
	# Zvuk: mouse inside, drag over the dimmed background, Escape, reopen, Zavřít.
	await _open_world_action(Action.AUDIO)
	_check(_world._audio_panel.opened and view.mode == ViewMode.CAB, "Audio panel opens over 3D from the world menu")
	var music_on: bool = _world._audio_panel._music_on()
	_tap(_world._audio_panel.target_rect("music_toggle").get_center())
	await process_frame
	_check(_world._audio_panel.opened and _world._audio_panel._music_on() != music_on and not view._cab_picker.opened, "Mouse click inside the Audio panel works in 3D and changes its switch")
	_check_input_clean(view, "Audio panel mouse click")
	_tap(tb._view_3d.get_global_rect().get_center())
	await process_frame
	_check(_world._audio_panel.opened and _world.in_3d() and view.mode == ViewMode.CAB, "Toolbar tap behind the open Audio panel does not leak anywhere")
	_drag_dimmed_bg(view, "Audio")
	_escape_key()
	await process_frame
	_check(not _world._audio_panel.opened and _world.in_3d() and view.mode == ViewMode.CAB, "Escape closes the Audio panel and stays in 3D")
	await _open_world_action(Action.AUDIO)
	_tap(_world._audio_panel.target_rect("close").get_center())
	await process_frame
	_check(not _world._audio_panel.opened, "Audio Zavřít button closes the panel in 3D")
	_check_toolbar_pulse(view, "after Audio panel")
	# Obloha: mouse and touch inside, overlap with the cab picker selector.
	await _open_world_action(Action.SKY_SETTINGS)
	var sky = _world._sky_panel
	var state = _world.sky_state
	_check(sky.opened and view.mode == ViewMode.CAB, "Sky panel opens over 3D from the world menu")
	var selector_rect: Rect2 = view._cab_picker._selector.get_global_rect()
	var overlap: Rect2 = sky._panel.intersection(selector_rect)
	_check(overlap.has_area(), "Sky panel overlaps the cab picker selector at 1280x720")
	var twinkle_before: bool = state.twinkle_enabled
	_tap(sky.target_rect("twinkle").get_center())
	await process_frame
	_check(sky.opened and state.twinkle_enabled != twinkle_before and not view._cab_picker.opened, "Mouse click inside the Sky panel works in 3D")
	# Namluvené názvy row (IV-D): toggles the voice preference.
	sky.scroll_body(10000.0)
	await process_frame
	var voice_panel_before: bool = state.voice_enabled
	_tap(sky.target_rect("voice").get_center())
	await process_frame
	_check(state.voice_enabled != voice_panel_before, "Namluvené názvy row toggles the voice preference")
	_tap(sky.target_rect("voice").get_center())
	await process_frame
	_check(state.voice_enabled == voice_panel_before, "Namluvené názvy row toggles back")
	_touch_tap(31, overlap.get_center())
	await process_frame
	_check(sky.opened and not view._cab_picker.opened, "Mouse/touch over the selector overlap stays with the Sky panel, picker stays closed")
	_check_input_clean(view, "Sky panel overlap tap")
	var yaw_sky: float = view._look_yaw
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(20, 300))
	_motion(Vector2(140, 300), Vector2(120, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(140, 300))
	_check(is_equal_approx(view._look_yaw, yaw_sky) and sky.opened, "Mouse drag over the Sky backdrop does not turn the cab")
	_drag_dimmed_bg(view, "Sky")
	_escape_key()
	await process_frame
	_check(not sky.opened and _world.in_3d() and view.mode == ViewMode.CAB, "Escape closes the Sky panel and stays in the cab")
	await _open_world_action(Action.SKY_SETTINGS)
	_touch_tap(32, sky.target_rect("close").get_center())
	await process_frame
	_check(not sky.opened, "Touch on Sky Zavřít closes the panel in 3D")
	_check_toolbar_pulse(view, "after Sky panel")
	# Aktualizace and Hlášení chyb share the update panel.
	for spec in [[Action.UPDATE, _world._updater.panel, "Update"], [Action.DIAGNOSTICS, _world._crash_reports.panel, "Crash reports"]]:
		var panel = spec[1]
		await _open_world_action(spec[0])
		await process_frame
		_check(panel.opened and view.mode == ViewMode.CAB, "%s panel opens over 3D from the world menu" % spec[2])
		_tap(panel._panel.get_global_rect().get_center())
		await process_frame
		_check(panel.opened and not view._cab_picker.opened, "Click inside the %s panel keeps it open in 3D" % spec[2])
		_check_input_clean(view, spec[2] + " panel click")
		_drag_dimmed_bg(view, spec[2])
		_escape_key()
		await process_frame
		_check(not panel.opened and _world.in_3d() and view.mode == ViewMode.CAB, "Escape closes the %s panel and stays in 3D" % spec[2])
		await _open_world_action(spec[0])
		await process_frame
		_tap(panel._close.get_global_rect().get_center())
		await process_frame
		_check(not panel.opened, "%s Zavřít closes the panel in 3D" % spec[2])
		_check_toolbar_pulse(view, "after " + spec[2] + " panel")
	# At a small window the Sky close button sits over the cab controls;
	# the panel must still own that tap.
	root.size = Vector2i(900, 560)
	await process_frame
	await process_frame
	await _open_world_action(Action.SKY_SETTINGS)
	var small_sky = _world._sky_panel
	_check(small_sky.opened, "Sky panel opens at 900x560")
	_tap(small_sky.target_rect("close").get_center())
	await process_frame
	_check(not small_sky.opened and not view._cab_picker.opened and view.mode == ViewMode.CAB, "Sky Zavřít at 900x560 closes the panel, not the cab controls")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	_world._updater.fetcher = real_fetcher
	_check(is_equal_approx(view._look_yaw, yaw0) and view._focus == focus0, "Modal checks never move the 3D camera")


func _open_world_action(action: int) -> void:
	var tb = _world._toolbar
	if not tb.group_menu_open(Main.Toolbar.Action.WORLD):
		_tap(tb._buttons[Main.Toolbar.Action.WORLD].get_global_rect().get_center())
		await process_frame
		await process_frame
	var button: Control = tb._buttons[action]
	if button != null and not Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(button.get_global_rect()):
		tb.scroll_menu_by(400.0)
		await process_frame
	_tap(button.get_global_rect().get_center())
	await process_frame
	await process_frame


func _drag_dimmed_bg(view: ViewMode, label: String) -> void:
	var yaw: float = view._look_yaw
	var focus: Vector3 = view._focus
	_touch(33, true, Vector2(60, 360))
	_drag(33, Vector2(220, 440), Vector2(160, 80))
	_touch(33, false, Vector2(220, 440))
	_check(is_equal_approx(view._look_yaw, yaw) and view._focus == focus, "Drag over the dimmed background does not move the camera (%s open)" % label)


func _escape_key() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event, true)


func _touch_tap(index: int, pos: Vector2) -> void:
	_touch(index, true, pos)
	_touch(index, false, pos)


func _check_toolbar_pulse(view: ViewMode, label: String) -> void:
	var pause_c: Vector2 = _world._toolbar._pause.get_global_rect().get_center()
	_tap(pause_c)
	_check(_world.simulation_paused, "Toolbar pause reacts at once %s" % label)
	_tap(pause_c)
	_check(not _world.simulation_paused, "Toolbar resume reacts at once %s" % label)
	_check_input_clean(view, "toolbar pulse " + label)


func _check_input_clean(view: ViewMode, label: String) -> void:
	if _world.has_method("input_state_snapshot"):
		var snap: Dictionary = _world.call("input_state_snapshot")
		var vm: Dictionary = snap.get("view_mode", {})
		_check(snap.get("active_index", -99) == -1 and (snap.get("touches", {1: 1}) as Dictionary).is_empty() and not snap.get("touch_panning", true) and int(snap.get("mouse_pan_buttons", -1)) == 0 and (snap.get("resume_pointers", [1]) as Array).is_empty() and not vm.is_empty() and (vm.get("touches", {1: 1}) as Dictionary).is_empty() and int(vm.get("drag_mouse", -1)) == MOUSE_BUTTON_NONE and int(vm.get("cab_pointer", -1)) == -2 and int(vm.get("hud_pointer", -1)) == -2, "No stuck input %s (snapshot %s)" % [label, str(snap)])
		return
	_check(_world._active_index == -1 and _world._touches.is_empty() and not _world._touch_panning and _world._mouse_pan_buttons == 0 and _world._resume_pointers.is_empty() and view._touches.is_empty() and view._drag_mouse == MOUSE_BUTTON_NONE and view._cab_picker._pointer == -2, "No stuck input %s" % label)


## II-F follow-up: the always-visible 3D Environment button and its
## popover (day phases + seasons, the toolbar's own ToolButtons). Taps go
## through the same Main API as 2D (history steps included), a tap outside
## closes the popover without reaching the camera, and the state reads
## back the same in the 2D Environment menu after returning to the map.
func _env_panel_3d_checks() -> void:
	var view = _world.view_mode
	var toolbar = _world._toolbar
	var recording: bool = _world.record_object_history
	_world.record_object_history = true
	await _settle()
	_check(view.mode == ViewMode.CAB and view._env_button.visible and view._env_phase_buttons.size() == 5 and view._env_season_buttons.size() == 5, "3D Environment button is visible in the cab with both rows ready")
	_check(view.get_property_list().filter(func(prop): return prop.get("name") == "_sky_toggle").is_empty(), "The Etapa I star panel is gone")
	var yaw_before: float = view._look_yaw
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(view._env_open and view._env_panel.visible and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(view._env_panel.get_global_rect()), "Environment button opens a popover inside the viewport")
	var day_button = view._env_phase_buttons[Main.Toolbar.Action.DAY]
	var summer_button = view._env_season_buttons[Main.Toolbar.Action.SUMMER]
	_check(day_button.selected and summer_button.selected, "Popover highlights match the current day phase and season")
	_tap(view._env_phase_buttons[Main.Toolbar.Action.NIGHT].get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "night" and view.mode == ViewMode.CAB and is_equal_approx(view._look_yaw, yaw_before), "Night tap in 3D sets the phase without moving the camera")
	_check(view._env_phase_buttons[Main.Toolbar.Action.NIGHT].selected and view._env_open, "Night stays highlighted and the popover stays open")
	var distance_before: float = view._distance
	_mouse(MOUSE_BUTTON_WHEEL_UP, true, view._env_panel.get_global_rect().get_center())
	_check(is_equal_approx(view._distance, distance_before), "Wheel over the popover does not zoom the camera")
	_tap(Vector2(80, 120))
	await process_frame
	_check(not view._env_open and not view._env_panel.visible and view.mode == ViewMode.CAB and is_equal_approx(view._look_yaw, yaw_before), "Tap outside closes the popover and never reaches the camera")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_tap(view._env_phase_buttons[Main.Toolbar.Action.MORNING].get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "morning" and not _world._day_auto, "Morning tap in 3D sets the phase by hand")
	_tap(view._env_phase_buttons[Main.Toolbar.Action.EVENING].get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "evening" and not _world._day_auto, "Evening tap in 3D sets the phase by hand")
	_tap(view._env_phase_buttons[Main.Toolbar.Action.DAY_AUTO].get_global_rect().get_center())
	await process_frame
	_check(_world._day_auto and view._env_phase_buttons[Main.Toolbar.Action.DAY_AUTO].selected, "Automaticky tap in 3D enables the day cycle")
	_world.advance_day_clock(600.0)
	await process_frame
	var soft_button = view._env_phase_buttons[{Main.Toolbar.Action.MORNING: Main.Toolbar.Action.MORNING, "morning": Main.Toolbar.Action.MORNING, "day": Main.Toolbar.Action.DAY, "evening": Main.Toolbar.Action.EVENING, "night": Main.Toolbar.Action.NIGHT}[_world._day_phase]]
	_check(soft_button.soft_selected and not soft_button.selected, "In automatic mode the current 3D phase (%s) glows softly" % _world._day_phase)
	_tap(view._env_season_buttons[Main.Toolbar.Action.WINTER].get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world._season == "winter" and not view.preparing and not view.view.needs_build(_world.world_state): break
	_check(_world._season == "winter", "Winter tap in 3D changes the season")
	# The rebuild after the season change keeps the popover (same mode).
	_check(view._env_open, "Environment popover stays open across the season rebuild")
	_tap(view._env_season_buttons[Main.Toolbar.Action.SEASON_AUTO].get_global_rect().get_center())
	await process_frame
	_check(_world._season_auto and view._env_season_buttons[Main.Toolbar.Action.SEASON_AUTO].selected, "Season Auto tap in 3D enables the season cycle")
	if _world._season_auto:
		_world._undo_last_track()
		_check(not _world._season_auto, "Undo reverses the 3D season-auto tap")
		_world._redo_last_action()
		_check(_world._season_auto, "Redo restores the 3D season-auto tap")
	else:
		_check(false, "Undo reverses the 3D season-auto tap")
		_check(false, "Redo restores the 3D season-auto tap")
	view._bird_button.pressed.emit()
	await _settle()
	_check(view.mode == ViewMode.LANDSCAPE and view._env_button.visible, "Environment button stays visible in the bird's-eye view")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_tap(view._env_phase_buttons[Main.Toolbar.Action.DAY].get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "day" and not _world._day_auto and view._env_phase_buttons[Main.Toolbar.Action.DAY].selected, "Day tap in the bird's-eye view sets the phase by hand")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_check(not view._env_open, "Re-tapping the Environment button closes the popover")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_tap(view._env_season_buttons[Main.Toolbar.Action.SPRING].get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world._season == "spring" and not view.preparing and not view.view.needs_build(_world.world_state): break
	_check(_world._season == "spring", "Spring tap in 3D changes the season")
	for shot_size in [Vector2i(2400, 1080), Vector2i(2000, 1200), Vector2i(1280, 720)]:
		root.size = shot_size
		await process_frame
		await process_frame
		_check(view._env_button.visible and view._env_panel.get_global_rect().end.x <= float(shot_size.x) and view._env_panel.get_global_rect().position.x >= 0.0, "3D Environment popover fits %s" % str(shot_size))
	toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	for i in 600:
		await process_frame
		if not _world.in_3d(): break
	await process_frame
	_check(not view._env_button.visible and _world._day_phase == "day" and _world._season == "spring", "Back in 2D the button hides and the phase/season choices remain")
	_tap(toolbar._buttons[Main.Toolbar.Action.ENVIRONMENT].get_global_rect().get_center())
	await process_frame
	_check(toolbar._buttons[Main.Toolbar.Action.DAY].selected and toolbar._buttons[Main.Toolbar.Action.SPRING].selected, "2D Environment menu highlights the phase and season chosen in 3D")
	toolbar.close_menus()
	# Restore the state the following checks expect: summer, no season
	# cycle, and the cab as the last used 3D view.
	_world._set_season_auto(false)
	_world._set_season("summer")
	toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	view._cab_button.pressed.emit()
	await _settle()
	_check(view.mode == ViewMode.CAB, "Back in the cab for the following checks")
	_world.record_object_history = recording


## Regression: the 3D HUD buttons are STOP Controls; with touch-to-mouse
## emulation off they never fired on a real touch and the touch leaked into
## the hidden 2D map. The Environment button also sat under the open world
## menu and swallowed its taps.
func _hud_touch_checks(view: ViewMode) -> void:
	var Action = Main.Toolbar.Action
	var tb = _world._toolbar
	var tracks_before: int = _world._tracks.size()
	_check(view.mode == ViewMode.CAB, "HUD touch checks start in the cab")
	for hud_button in [view._look_reset, view._chase_button, view._turn_button, view._slower_button, view._faster_button, view._auto_button, view._bird_button, view._cab_button, view._env_button]:
		_check(hud_button.mouse_filter == Control.MOUSE_FILTER_IGNORE, "No STOP HUD button can eat a chord release (%s)" % hud_button.name)
	for env_button in view._env_phase_buttons.values():
		_check(env_button.mouse_filter == Control.MOUSE_FILTER_IGNORE, "No STOP popover button can eat a chord release (%s)" % env_button.name)
	_touch_tap(41, view._env_button.get_global_rect().get_center())
	await process_frame
	_check(view._env_open and view.mode == ViewMode.CAB, "Touch on the 3D Environment button opens its popover")
	_check(view._hud_buttons()[0] == view._env_phase_buttons[Action.MORNING], "Popover buttons route before the HUD row they cover")
	var panel_corner: Vector2 = view._env_panel.get_global_rect().position + Vector2(6, 6)
	_check(view._hud_button_at(panel_corner) == null and view._hud_button_at(view._env_button.get_global_rect().get_center()) == view._env_button, "Empty popover area routes nowhere, the toggle button still hits")
	_check_input_clean(view, "env touch open")
	_touch_tap(42, view._env_phase_buttons[Action.NIGHT].get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "night" and view._env_open, "Touch on a popover phase button sets the phase")
	_touch_tap(43, view._env_phase_buttons[Action.DAY].get_global_rect().get_center())
	await process_frame
	_touch_tap(44, view._env_button.get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "day" and not view._env_open, "Touch toggles the Environment popover closed again")
	_touch_tap(45, view._bird_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.LANDSCAPE, "Touch on the bird's-eye button leaves the cab")
	_touch_tap(46, view._cab_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.CAB, "Touch on the cab button returns to the cab")
	var chase_before: bool = _world.chase_camera
	_touch_tap(47, view._chase_button.get_global_rect().get_center())
	await process_frame
	view._process(0.0)
	_check(_world.chase_camera != chase_before, "Touch on the chase button toggles the camera")
	_touch_tap(48, view._chase_button.get_global_rect().get_center())
	await process_frame
	view._process(0.0)
	_check(_world.chase_camera == chase_before, "Touch on the chase button toggles back")
	view._look_yaw = 0.5
	_touch_tap(49, view._look_reset.get_global_rect().get_center())
	await process_frame
	_check(is_equal_approx(view._look_yaw, 0.0), "Touch on the look-reset button looks ahead again")
	_check(_world._tracks.size() == tracks_before and _world._drawing == null, "HUD touches never leak into the hidden 2D map")
	_check_input_clean(view, "HUD touch taps")
	# Opening the world menu while the Environment popover is up closes the
	# popover; the music controls popover toggles by mouse and by touch.
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
	await process_frame
	_check(tb.group_menu_open(Action.WORLD) and not view._env_open, "World menu tap closes the Environment popover")
	tb.close_menus()
	var music_c: Vector2 = tb._music.get_global_rect().get_center()
	_tap(music_c)
	await process_frame
	_check(tb.music_controls().opened, "Mouse tap opens the music controls in 3D")
	_tap(music_c)
	await process_frame
	_check(not tb.music_controls().opened, "Mouse tap closes the music controls in 3D")
	_touch_tap(54, music_c)
	await process_frame
	_check(tb.music_controls().opened, "Touch tap opens the music controls in 3D")
	_touch_tap(55, music_c)
	await process_frame
	_check(not tb.music_controls().opened, "Touch tap closes the music controls in 3D")
	# The top-right corner of the open world menu owns its taps, not the
	# Environment button underneath it.
	tb.activate(Action.WORLD)
	await process_frame
	_check(tb.group_menu_open(Action.WORLD) and view._env_button.is_visible_in_tree(), "World menu opens over the Environment button")
	var shadows_button: Control = tb._buttons[Action.SHADOWS_3D]
	if not Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(shadows_button.get_global_rect()):
		tb.scroll_menu_by(400.0)
		await process_frame
	var shadows_before: bool = _world.shadows_3d
	_tap(shadows_button.get_global_rect().get_center())
	await process_frame
	_check(_world.shadows_3d != shadows_before, "World menu button inside the open menu works in 3D")
	tb.activate(Action.SHADOWS_3D)
	await process_frame
	if not tb.group_menu_open(Action.WORLD):
		tb.activate(Action.WORLD)
		await process_frame
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_check(not view._env_open and view.mode == ViewMode.CAB, "Mouse on the open menu corner hits the menu, not the Environment popover")
	if not tb.group_menu_open(Action.WORLD):
		tb.activate(Action.WORLD)
		await process_frame
	if tb.group_menu_open(Action.WORLD):
		_touch_tap(50, view._env_button.get_global_rect().get_center())
		await process_frame
		_check(not view._env_open and view.mode == ViewMode.CAB, "Touch on the open menu corner hits the menu, not the Environment popover")
	tb.close_menus()
	_check_input_clean(view, "menu corner taps")


## Regression: interrupted gestures must not stick. A foreign touch release
## used to be consumed by the cab picker while a toolbar finger was down, a
## mouse chord over a STOP HUD button ate the toolbar release, and focus
## loss / a season rebuild mid-press left pointers behind.
func _pointer_stick_checks(view: ViewMode) -> void:
	var tb = _world._toolbar
	var pause_c: Vector2 = tb._pause.get_global_rect().get_center()
	var selector_c: Vector2 = view._cab_picker._selector.get_global_rect().get_center()
	_touch_tap(0, selector_c)
	await process_frame
	_check(view._cab_picker.opened, "Picker opens for the multitouch stick check")
	_touch(1, true, pause_c)
	_touch(0, true, selector_c)
	_touch(0, false, selector_c)
	var paused_before: bool = _world.simulation_paused
	_touch(1, false, pause_c)
	await process_frame
	_check(_world._touches.is_empty() and _world._active_index == -1, "Foreign picker release does not stick the toolbar finger in Main")
	_check(_world.simulation_paused != paused_before, "Toolbar finger still toggles pause after its release reaches Main")
	if _world.simulation_paused:
		_tap(pause_c)
		await process_frame
	if view._cab_picker.opened:
		view._cab_picker.close()
	_check_input_clean(view, "multitouch picker stick")
	# Review 1: finger 0 turns, finger 1 presses look-reset, finger 0 opens
	# the cab picker; opening clears the HUD claim (opened_changed), so
	# finger 1's release under the picker and later taps stay harmless.
	var look_c: Vector2 = view._look_reset.get_global_rect().get_center()
	_touch(0, true, Vector2(640, 380))
	_drag(0, Vector2(700, 380), Vector2(60, 0))
	view._look_yaw = 0.5
	_touch(1, true, look_c)
	_check(view._hud_pointer == 1, "Second finger claims the look-reset button")
	_touch(0, false, Vector2(700, 380))
	_touch(0, true, selector_c)
	_touch(0, false, selector_c)
	await process_frame
	_check(view._cab_picker.opened, "First finger opens the picker over the held HUD finger")
	_touch(1, false, look_c)
	_check(view._hud_pointer == -2, "HUD release completes even while the picker is open")
	_touch_tap(0, Vector2(8, 220))
	await process_frame
	_check(not view._cab_picker.opened, "Outside tap closes the picker after the HUD claim")
	_touch_tap(0, look_c)
	await process_frame
	_check(is_equal_approx(view._look_yaw, 0.0), "Recycled finger 0 activates the HUD button after the picker opened under finger 1")
	# Review 2: a stale toolbar touch in 3D (release lost) must be cleaned
	# when the same finger presses again on the canvas (ViewMode path here;
	# the Main guard path is covered during _prepare just below).
	_touch(1, true, pause_c)
	_check(_world._touches.has(1) and _world._active_index == 1, "Toolbar finger tracked in 3D")
	_touch(1, true, Vector2(640, 360))
	_check(_world._touches.is_empty() and _world._active_index == -1, "Canvas re-press cleans the stale 3D toolbar touch")
	_touch(1, false, Vector2(640, 360))
	_check_toolbar_pulse(view, "after stale touch cleanup")
	# Same stale touch, but the re-press lands while _prepare bypasses
	# ViewMode._input, so only Main's 3D guard can clean it.
	_touch(1, true, pause_c)
	_check(_world._touches.has(1), "Toolbar finger tracked again for the guard path")
	view._prepare(ViewMode.CAB, view.subject_id)
	_touch(1, true, Vector2(200, 300))
	_check(_world._touches.is_empty() and _world._active_index == -1, "Guard path cleans the stale touch during prepare")
	_touch(1, false, Vector2(200, 300))
	for i in 900:
		await process_frame
		if not view.preparing: break
	_check_toolbar_pulse(view, "after guard-path cleanup")
	# Review 4: while finger 0 holds the selector, finger 1 must still pan
	# in landscape, and a picker hidden mid-hold must drop its pointer.
	_tap(view._bird_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.LANDSCAPE, "Landscape for the picker foreign-press check")
	selector_c = view._cab_picker._selector.get_global_rect().get_center()
	var focus_before: Vector3 = view._focus
	_touch(0, true, selector_c)
	_touch(1, true, Vector2(640, 360))
	_drag(1, Vector2(760, 420), Vector2(120, 60))
	_touch(1, false, Vector2(760, 420))
	_check(view._focus != focus_before, "Second finger pans while the first holds the selector")
	_touch(0, false, selector_c)
	await process_frame
	_check(view._cab_picker.opened, "Held selector finger opens the picker on release")
	_touch_tap(0, Vector2(8, 220))
	await process_frame
	_touch(0, true, selector_c)
	view._cab_picker.visible = false
	_touch(0, false, selector_c)
	_check(view._cab_picker._pointer == -2, "Picker hidden mid-hold drops its pointer")
	view._cab_picker.visible = true
	_touch_tap(1, selector_c)
	await process_frame
	_check(view._cab_picker.opened, "Picker tap works after the hidden hold")
	_touch_tap(1, Vector2(8, 220))
	await process_frame
	_touch_tap(0, view._cab_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.CAB, "Back in the cab after the picker checks")
	# Mouse chord: left on the toolbar pause, right and releases over the
	# Environment button. No pointer may be left behind.
	var env_c: Vector2 = view._env_button.get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, pause_c)
	_mouse(MOUSE_BUTTON_RIGHT, true, env_c)
	_mouse(MOUSE_BUTTON_LEFT, false, env_c)
	_mouse(MOUSE_BUTTON_RIGHT, false, env_c)
	await process_frame
	_check(_world._active_index == -1 and _world._mouse_pan_buttons == 0, "Mouse chord over a HUD button leaves no stuck pointer")
	_check_input_clean(view, "mouse chord")
	_check_toolbar_pulse(view, "after mouse chord")
	# Focus loss in the middle of a cab gesture and a picker press.
	_touch(53, true, Vector2(640, 380))
	_drag(53, Vector2(700, 380), Vector2(60, 0))
	view.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(view._touches.is_empty() and view._drag_mouse == MOUSE_BUTTON_NONE and view._cab_picker._pointer == -2, "Focus loss clears the 3D gesture and picker pointer")
	_touch(53, false, Vector2(700, 380))
	_touch(53, true, view._cab_picker._selector.get_global_rect().get_center())
	view.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_touch(53, false, view._cab_picker._selector.get_global_rect().get_center())
	_check_input_clean(view, "focus loss mid-press")
	_touch_tap(53, view._cab_picker._selector.get_global_rect().get_center())
	await process_frame
	_check(view._cab_picker.opened, "Picker accepts a fresh touch after focus loss")
	if view._cab_picker.opened:
		view._cab_picker.close()
	# A season rebuild (`_prepare`) in the middle of a touch: the release
	# after it is foreign everywhere and must stick nowhere.
	_touch(54, true, Vector2(640, 380))
	_world._set_season("winter")
	for i in 600:
		await process_frame
		if not view.preparing and view.view.season == "winter": break
	_touch(54, false, Vector2(640, 380))
	await process_frame
	_check_input_clean(view, "season rebuild mid-press")
	var yaw_before: float = view._look_yaw
	_touch(54, true, Vector2(640, 380))
	_drag(54, Vector2(740, 380), Vector2(100, 0))
	_touch(54, false, Vector2(740, 380))
	_check(not is_equal_approx(view._look_yaw, yaw_before), "Fresh drag works right after the mid-press rebuild")
	_world._set_season("summer")
	for i in 600:
		await process_frame
		if not view.preparing and not view.view.needs_build(_world.world_state): break
	# Review 7: a rebuild landing in the same mode/subject must keep the
	# Environment popover; only a real mode/subject change closes it.
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_check(view._env_open, "Environment popover open for the rebuild check")
	view._prepare(ViewMode.CAB, view.subject_id)
	_check(view.preparing and view._env_open, "Rebuild drops pointers but keeps the popover during the rebuild")
	await process_frame
	_check(view.preparing and view._env_open, "Popover flag survives the rebuild frames")
	for i in 900:
		await process_frame
		if not view.preparing: break
	_check(view._env_open and view.mode == ViewMode.CAB, "Popover stays open when the rebuild lands in the same cab")
	_tap(view._bird_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.CAB and not view._env_open, "Tap outside the popover closes it instead of switching")
	_tap(view._bird_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.LANDSCAPE and not view._env_open, "Mode change to landscape closes the popover")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_check(view._env_open, "Environment popover open in landscape")
	view._prepare(ViewMode.LANDSCAPE, 0)
	for i in 900:
		await process_frame
		if not view.preparing: break
	_check(view._env_open and view.mode == ViewMode.LANDSCAPE, "Popover stays open when the rebuild lands in the same landscape")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_touch_tap(0, view._cab_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.CAB and not view._env_open, "Back in the cab with the popover closed")
	# Press on a toolbar button, release over a 3D control: the press is
	# cancelled there and nothing may stick anywhere.
	var world_c: Vector2 = tb._buttons[Main.Toolbar.Action.WORLD].get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, world_c)
	_mouse(MOUSE_BUTTON_LEFT, false, view._env_button.get_global_rect().get_center())
	_check_input_clean(view, "press WORLD release on env button")
	_mouse(MOUSE_BUTTON_LEFT, true, world_c)
	_mouse(MOUSE_BUTTON_LEFT, false, view._cab_picker._selector.get_global_rect().get_center())
	_check_input_clean(view, "press WORLD release on cab selector")
	_mouse(MOUSE_BUTTON_LEFT, true, pause_c)
	_mouse(MOUSE_BUTTON_LEFT, false, view._bird_button.get_global_rect().get_center())
	_check_input_clean(view, "press pause release on bird button")
	_mouse(MOUSE_BUTTON_RIGHT, true, world_c)
	_mouse(MOUSE_BUTTON_RIGHT, false, Vector2(300, 300))
	_check_input_clean(view, "right press on WORLD release on canvas")
	_mouse(MOUSE_BUTTON_MIDDLE, true, Vector2(640, 380))
	_motion(Vector2(720, 380), Vector2(80, 0))
	_mouse(MOUSE_BUTTON_MIDDLE, false, Vector2(720, 380))
	_check_input_clean(view, "middle-button drag in the cab")
	# Multitouch: one finger held on WORLD, a second taps the cab selector
	# open; the held finger's own release must still reach Main.
	_touch(56, true, world_c)
	_touch_tap(57, view._cab_picker._selector.get_global_rect().get_center())
	await process_frame
	_check(view._cab_picker.opened, "Second finger opens the cab picker while WORLD is held")
	_touch(56, false, world_c)
	await process_frame
	_check(_world._touches.is_empty() and _world._active_index == -1 and tb.group_menu_open(Main.Toolbar.Action.WORLD), "Held WORLD finger releases cleanly under the open picker")
	_tap(Vector2(100, 100))
	await process_frame
	_check(not view._cab_picker.opened, "Mouse tap outside closes the picker after multitouch")
	_tap(tb._view_map.get_global_rect().get_center())
	await process_frame
	_check(not _world.in_3d(), "Mouse tap on VIEW_MAP leaves 3D after multitouch")
	_tap(tb._view_3d.get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world.in_3d() and not view.preparing: break
	if view.mode != ViewMode.CAB:
		_touch_tap(58, view._cab_button.get_global_rect().get_center())
		await process_frame
	_check(view.mode == ViewMode.CAB, "Back in the cab after the multitouch round trip")
	# Resume: paused, press on the canvas resumes, release over the
	# Environment button must not toggle it or stick the resume pointer.
	_tap(pause_c)
	await process_frame
	_check(_world.simulation_paused, "Paused for the resume-to-env check")
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(322, 300))
	_check(not _world.simulation_paused and _world._resume_pointers.has(Main.MOUSE_POINTER), "Canvas press resumes from pause in 3D")
	_mouse(MOUSE_BUTTON_LEFT, false, view._env_button.get_global_rect().get_center())
	await process_frame
	_check(_world._resume_pointers.is_empty() and not view._env_open, "Resume release over the Environment button drains cleanly")
	_check_input_clean(view, "resume to env button")
	# Touch drag that starts on the bird button: press+drag+release over it
	# activates it and never leaks into the hidden 2D map.
	var cam2d_before: Vector2 = _world._camera.position
	var bird_c: Vector2 = view._bird_button.get_global_rect().get_center()
	_touch(59, true, bird_c)
	_drag(59, bird_c + Vector2(30, 0), Vector2(30, 0))
	_touch(59, false, bird_c + Vector2(30, 0))
	await process_frame
	_check(view.mode == ViewMode.LANDSCAPE and _world._camera.position == cam2d_before, "Touch drag from the bird button switches view without moving the 2D camera")
	_touch_tap(60, view._cab_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.CAB, "Touch cab button returns after the bird drag")
	# Sky panel: focus loss while a press is down discards it; the panel and
	# a season change from inside it keep working through the rebuild.
	_world._open_sky_settings()
	await process_frame
	var twinkle_before: bool = _world.sky_state.twinkle_enabled
	_touch(61, true, _world._sky_panel.target_rect("twinkle").get_center())
	_world.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_touch(61, false, _world._sky_panel.target_rect("twinkle").get_center())
	_check(_world.sky_state.twinkle_enabled == twinkle_before and _world._sky_panel._pointer == -2, "Sky press discarded by propagated focus-out")
	_world._sky_panel.scroll_body(800.0)
	await process_frame
	_tap(_world._sky_panel.target_rect("season_winter").get_center())
	await process_frame
	_check(_world._season == "winter", "Season tap inside the Sky panel applies in 3D")
	for i in 900:
		await process_frame
		if not view.preparing: break
	_check(_world._sky_panel.opened, "Sky panel stays open across the season rebuild")
	_tap(_world._sky_panel.target_rect("close").get_center())
	await process_frame
	_check(not _world._sky_panel.opened, "Sky Zavřít works right after the rebuild")
	_world._set_season("summer")
	for i in 900:
		await process_frame
		if not view.preparing: break
	# Wheel: zooms the landscape camera, but never over the open world menu.
	_tap(view._bird_button.get_global_rect().get_center())
	await process_frame
	var dist_before: float = view._distance
	_mouse(MOUSE_BUTTON_WHEEL_UP, true, Vector2(640, 360))
	await process_frame
	_check(view._distance != dist_before, "Wheel over the 3D canvas zooms the camera")
	dist_before = view._distance
	tb.activate(Main.Toolbar.Action.WORLD)
	await process_frame
	_mouse(MOUSE_BUTTON_WHEEL_UP, true, tb._group_panels[Main.Toolbar.Action.WORLD].get_global_rect().get_center())
	await process_frame
	_check(view._distance == dist_before, "Wheel over the open world menu does not zoom the camera")
	tb.close_menus()
	_touch_tap(62, view._cab_button.get_global_rect().get_center())
	await process_frame
	# Short window: press WORLD, release on the menu scrollbar; the next
	# tap must work at once (self-heal) and the menu must scroll by touch.
	root.size = Vector2i(1280, 500)
	await process_frame
	await process_frame
	tb.activate(Main.Toolbar.Action.WORLD)
	await process_frame
	var world_scroll: ScrollContainer = tb._group_panels[Main.Toolbar.Action.WORLD].get_child(0)
	var vbar: VScrollBar = world_scroll.get_v_scroll_bar()
	var world_c500: Vector2 = tb._buttons[Main.Toolbar.Action.WORLD].get_global_rect().get_center()
	var pause_c500: Vector2 = tb._pause.get_global_rect().get_center()
	if vbar.is_visible_in_tree():
		_mouse(MOUSE_BUTTON_LEFT, true, world_c500)
		_mouse(MOUSE_BUTTON_LEFT, false, vbar.get_global_rect().get_center())
		await process_frame
		var paused_now: bool = _world.simulation_paused
		_tap(pause_c500)
		await process_frame
		_check(_world.simulation_paused != paused_now, "Tap works at once after a release on the menu scrollbar")
		if _world.simulation_paused: _world.set_simulation_paused(false)
	if not tb.group_menu_open(Main.Toolbar.Action.WORLD):
		tb.activate(Main.Toolbar.Action.WORLD)
		await process_frame
	var scroll_before: int = world_scroll.scroll_vertical
	var panel_c: Vector2 = tb._group_panels[Main.Toolbar.Action.WORLD].get_global_rect().get_center()
	_touch(63, true, panel_c + Vector2(0, 120))
	for step in 6:
		_drag(63, panel_c + Vector2(0, 120 - 20.0 * (step + 1)), Vector2(0, -20))
	_touch(63, false, panel_c + Vector2(0, 0))
	await process_frame
	_check(world_scroll.scroll_vertical != scroll_before, "Touch drag scrolls the world menu at a short window in 3D")
	tb.close_menus()
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	if view.mode != ViewMode.CAB:
		view.set_mode(ViewMode.CAB)
	_check_input_clean(view, "pointer stick checks")


## Deterministic stress: 260 mixed real-input actions (seed 314159) across
## 2D and 3D, menus, modals, picker, pause and interrupted gestures. Every
## tenth action the whole input state must be clean, and at the end real
## mouse and touch taps on the view switch, world menu, Environment button
## and cab picker must still change the UI.
func _input_stress_checks(view: ViewMode) -> void:
	var Action = Main.Toolbar.Action
	var tb = _world._toolbar
	if _world._cars.is_empty() and _world._trains.is_empty():
		_stress_place_car()
		for i in 900:
			await process_frame
			if _world.view_mode == null or not _world.view_mode.preparing: break
	if view == null or not _world.in_3d():
		_tap(tb._view_3d.get_global_rect().get_center())
		for i in 900:
			await process_frame
			if _world.in_3d() and not _world.view_mode.preparing: break
		view = _world.view_mode
	var rng := RandomNumberGenerator.new()
	rng.seed = 314159
	for step in 260:
		var roll: int = rng.randi_range(0, 12)
		match roll:
			0:
				var a := Vector2(rng.randi_range(180, 950), rng.randi_range(180, 520))
				var was_3d: bool = _world.in_3d() and not _world.simulation_paused
				var cam_before: Array = [view._look_yaw, view._focus, view._distance]
				if rng.randi_range(0, 1) == 0:
					_mouse(MOUSE_BUTTON_LEFT, true, a)
					_motion(a + Vector2(60, 30), Vector2(60, 30))
					_mouse(MOUSE_BUTTON_LEFT, false, a + Vector2(60, 30))
				else:
					var idx: int = rng.randi_range(0, 1)
					_touch(idx, true, a)
					_drag(idx, a + Vector2(50, 20), Vector2(50, 20))
					_touch(idx, false, a + Vector2(50, 20))
				if was_3d and _world.in_3d():
					_check([view._look_yaw, view._focus, view._distance] != cam_before, "stress step %d: canvas drag moves the 3D camera" % step)
			1:
				var cam_before_pair: Array = [view._look_yaw, view._focus, view._distance]
				var was_paused_pair: bool = _world.simulation_paused
				_touch(0, true, Vector2(400, 350))
				_touch(1, true, Vector2(620, 350))
				_drag(0, Vector2(450, 390), Vector2(50, 40))
				_touch(1, false, Vector2(620, 350))
				_touch(0, false, Vector2(450, 390))
				if _world.in_3d() and not was_paused_pair:
					_check([view._look_yaw, view._focus, view._distance] != cam_before_pair, "stress step %d: two-finger drag moves the 3D camera" % step)
			2:
				var spots: Array = [tb._pause.get_global_rect().get_center(), tb._view_map.get_global_rect().get_center(), tb._view_3d.get_global_rect().get_center(), tb._home.get_global_rect().get_center(), tb._music.get_global_rect().get_center()]
				var spot: Vector2 = spots[rng.randi_range(0, spots.size() - 1)]
				if rng.randi_range(0, 1) == 0:
					_tap(spot)
				else:
					_touch_tap(rng.randi_range(0, 1), spot)
				await process_frame
			3:
				_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
				await process_frame
				if _world.in_3d() and rng.randi_range(0, 1) == 0:
					_tap(view._env_button.get_global_rect().get_center())
					await process_frame
				elif tb.group_menu_open(Action.WORLD):
					_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
					await process_frame
				if tb.picker_open():
					_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
					await process_frame
					_check(not tb.picker_open(), "stress step %d: world menu closes by a real tap" % step)
			4:
				await _ensure_3d(view)
				if view._env_button.is_visible_in_tree():
					_tap(view._env_button.get_global_rect().get_center())
					await process_frame
					if view._env_open:
						var phase_button: Control = view._env_phase_buttons[[Action.DAY, Action.NIGHT, Action.MORNING][rng.randi_range(0, 2)]]
						_tap(phase_button.get_global_rect().get_center())
						await process_frame
						var season_button: Control = view._env_season_buttons[[Action.SPRING, Action.SUMMER][rng.randi_range(0, 1)]]
						if season_button.is_visible_in_tree():
							_tap(season_button.get_global_rect().get_center())
							await process_frame
							for i in 900:
								await process_frame
								if not view.preparing: break
						if view._env_open:
							_tap(view._env_button.get_global_rect().get_center())
							await process_frame
			5:
				if rng.randi_range(0, 1) == 0:
					_world._open_sky_settings()
				else:
					_world._open_audio_settings()
				await process_frame
				var panel = _world._sky_panel if _world._sky_panel.opened else _world._audio_panel
				_touch(0, true, Vector2(60, 360))
				_drag(0, Vector2(180, 420), Vector2(120, 60))
				_touch(0, false, Vector2(180, 420))
				_escape_key()
				await process_frame
				if panel.opened:
					_check(false, "stress step %d: Escape did not close the modal" % step)
					_tap(panel.target_rect("close").get_center())
					await process_frame
					_check(not panel.opened, "stress step %d: modal closes by its real close tap" % step)
			6:
				await _ensure_3d(view)
				if view.mode != ViewMode.CAB:
					_tap(view._cab_button.get_global_rect().get_center())
					await process_frame
				_touch_tap(0, view._cab_picker._selector.get_global_rect().get_center())
				await process_frame
				if view._cab_picker.opened:
					if rng.randi_range(0, 1) == 0:
						_touch_tap(0, Vector2(8, 220))
					else:
						_escape_key()
					await process_frame
			7:
				var a := Vector2(rng.randi_range(200, 800), rng.randi_range(250, 450))
				if rng.randi_range(0, 1) == 0:
					_mouse(MOUSE_BUTTON_LEFT, true, a)
					_mouse(MOUSE_BUTTON_LEFT, true, a + Vector2(80, 40))
					_motion(a + Vector2(160, 60), Vector2(80, 20))
					_mouse(MOUSE_BUTTON_LEFT, false, a + Vector2(160, 60))
				else:
					_touch(1, true, a)
					_touch(1, true, a + Vector2(80, 40))
					_drag(1, a + Vector2(160, 60), Vector2(80, 20))
					_touch(1, false, a + Vector2(160, 60))
			8:
				var a := Vector2(rng.randi_range(200, 800), rng.randi_range(250, 450))
				_touch(0, true, a)
				_drag(0, a + Vector2(90, 30), Vector2(90, 30))
				_touch(0, false, a + Vector2(90, 30), true)
			9:
				var a := Vector2(rng.randi_range(250, 750), rng.randi_range(250, 450))
				_touch(1, true, a)
				_drag(1, a + Vector2(70, 20), Vector2(70, 20))
				view.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
				_world.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
				_touch(1, false, a + Vector2(70, 20))
			10:
				_world.set_simulation_paused(true)
				_touch_tap(0, Vector2(640, 380))
				await process_frame
				_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 380))
				_motion(Vector2(700, 400), Vector2(60, 20))
				_mouse(MOUSE_BUTTON_LEFT, false, Vector2(700, 400))
			11:
				_world._undo_last_track()
				_world._redo_last_action()
				_world._set_day_phase(["day", "evening", "morning"][rng.randi_range(0, 2)])
			12:
				_mouse(MOUSE_BUTTON_WHEEL_UP if rng.randi_range(0, 1) == 0 else MOUSE_BUTTON_WHEEL_DOWN, true, Vector2(rng.randi_range(200, 1100), rng.randi_range(150, 550)))
		if tb.reset_pending:
			_tap(tb._buttons[Action.CANCEL_RESET].get_global_rect().get_center())
			await process_frame
		if view.preparing:
			for i in 900:
				await process_frame
				if not view.preparing: break
		_check_input_clean(view, "stress step %d" % step)
	_check_input_clean(view, "after stress loop")
	# Final proof with real taps: view switch by mouse and by touch.
	_tap(tb._view_map.get_global_rect().get_center())
	await process_frame
	_check(not _world.in_3d(), "Stress final: mouse tap returns to the map")
	_touch_tap(0, tb._view_3d.get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world.in_3d() and not view.preparing: break
	_check(_world.in_3d(), "Stress final: touch tap enters 3D")
	_touch_tap(1, tb._view_map.get_global_rect().get_center())
	await process_frame
	_check(not _world.in_3d(), "Stress final: touch tap returns to the map")
	_tap(tb._view_3d.get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world.in_3d() and not view.preparing: break
	_check(_world.in_3d(), "Stress final: mouse tap re-enters 3D")
	if _world.simulation_paused:
		_touch_tap(0, Vector2(640, 380))
		await process_frame
		_check(not _world.simulation_paused, "Stress final setup: canvas tap resumes")
	if view._cab_picker.opened:
		_touch_tap(0, Vector2(8, 220))
		await process_frame
		_check(not view._cab_picker.opened, "Stress final setup: picker closes by a real outside tap")
	if view._env_open:
		_tap(view._env_button.get_global_rect().get_center())
		await process_frame
		_check(not view._env_open, "Stress final setup: popover closes by a real tap")
	if _world._cars.is_empty() and _world._trains.is_empty():
		_stress_place_car()
		for i in 900:
			await process_frame
			if not view.preparing: break
	if view.mode != ViewMode.CAB:
		_touch_tap(0, view._cab_button.get_global_rect().get_center())
		await process_frame
	_check(view.mode == ViewMode.CAB, "Stress final: touch tap on the cab button follows in the cab (mode %d, choices %s)" % [view.mode, view._cab_picker.has_choices()])
	view.reset_look()
	if view._env_open:
		_tap(view._env_button.get_global_rect().get_center())
		await process_frame
		_check(not view._env_open, "Stress final setup: popover closes by a real tap before the env taps")
	_touch_tap(1, view._env_button.get_global_rect().get_center())
	await process_frame
	_check(view._env_open, "Stress final: touch tap opens the Environment popover")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_check(not view._env_open, "Stress final: mouse tap closes the Environment popover")
	_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
	await process_frame
	_check(tb.group_menu_open(Action.WORLD), "Stress final: mouse tap opens the world menu")
	_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
	await process_frame
	_check(not tb.group_menu_open(Action.WORLD), "Stress final: mouse tap closes the world menu")
	_touch_tap(0, view._cab_picker._selector.get_global_rect().get_center())
	await process_frame
	_check(view._cab_picker.opened, "Stress final: touch tap opens the cab picker")
	_touch_tap(0, Vector2(8, 220))
	await process_frame
	_check(not view._cab_picker.opened, "Stress final: outside touch closes the cab picker")
	if _world.simulation_paused:
		_touch_tap(0, Vector2(640, 380))
		await process_frame
		_check(not _world.simulation_paused, "Stress final: canvas tap resumes")
	_world._set_day_phase("day")
	_world._set_season("summer")
	for i in 600:
		await process_frame
		if not view.preparing and not view.view.needs_build(_world.world_state): break
	_check_input_clean(view, "stress final")


func _stress_place_car() -> void:
	_world._roads.replace([PackedVector2Array([Vector2(70, 620), Vector2(1210, 620)])])
	_world._select_tool(Main.Toolbar.Action.CAR)
	_world._place_car(Vector2(400, 633))
	_world._vehicle_controls.clear()


func _ensure_3d(view: ViewMode) -> void:
	if _world.in_3d() and not view.preparing: return
	_tap(_world._toolbar._view_3d.get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world.in_3d() and not view.preparing: break


## II-C: the automatic clock keeps flowing while the 3D view shows (it
## lives in Main, not in a view), and the horizon ring is not rebuilt
## for every sampled light change.
func _day_clock_3d_checks(toolbar) -> void:
	_world.set_day_auto(true, 10)
	var before := _world._day_progress
	for i in 20:
		await process_frame
	_check(_world.in_3d() and _world._day_progress != before, "Automatic clock advances while 3D is showing")
	var view = _world.view_mode.view
	# Window pane images bake on worker threads from the 3D build:
	# wait (test-side only) for adoption so every window material
	# check below is deterministic; production never blocks on it.
	view._start_window_bake()
	for i in 900:
		view._poll_window_bake()
		if view._window_worker_bakes >= 21:
			break
		await process_frame
	_check(view._window_worker_bakes == 21, "Window pane images finish on worker threads (got %d/21)" % view._window_worker_bakes)
	# Revision fast path: re-syncing without a new sample applies nothing.
	view._sync_environment()
	var applies_before: int = view.env_applies
	for i in 30:
		view._sync_environment()
	_check(view.env_applies == applies_before, "Environment sync without a new sample revision applies nothing (%d extra)" % (view.env_applies - applies_before))
	# A full automatic day (20 min at 5 s steps, throttle bypassed):
	# the ring geometry never rebuilds (colors ride on uniforms; the
	# pre-rework threshold build measured 50 builds/day on PC).
	_world.set_day_auto(true, 20)
	_world.sky_state.time.day_date_offset = 0
	_world.sky_state.time.set_clock_progress(0.0)
	_world._day_progress = 0.0
	_world._refresh_day_light()
	var builds_before: int = view.horizon_builds
	var full_before: int = _world.full_environment_applies
	for i in 240:
		_world.advance_day_clock(5.0)
		view._env_last_apply_msec = 0
		view._sync_environment()
	_check(view.horizon_builds - builds_before <= 2, "Horizon ring geometry builds at most twice per automatic day (%d)" % (view.horizon_builds - builds_before))
	_check(_world.full_environment_applies == full_before, "Automatic day in 3D never runs the full environment apply (%d extra)" % (_world.full_environment_applies - full_before))
	_check(_world._light_dirty_2d, "Automatic transitions in 3D defer the 2D redraws behind the dirty flag")
	# Live Main twilight (review P2): stepping Main's automatic clock
	# through the evening drives the star sphere's SkyVisibility
	# outputs (single source for stars/planets/Milky Way) smoothly
	# from day to full night.
	var live_sky = view.astronomical_sky
	var live_ok := live_sky != null
	var live_prev := -1.0
	var live_first := -1.0
	var live_last := -1.0
	if live_ok:
		for progress_step in 16:
			var progress_value := 0.70 + float(progress_step) * 0.02
			_world.sky_state.time.set_clock_progress(progress_value)
			_world._day_progress = progress_value
			_world._refresh_day_light()
			live_sky.refresh(_world.world_state, 0.0, true)
			var star_value := float(live_sky._sky_vis.get("star_visibility", -1.0))
			if live_first < 0.0:
				live_first = star_value
			live_last = star_value
			if star_value < live_prev - 1e-9:
				live_ok = false
			live_prev = star_value
	# (The midnight ceiling here is the summer solstice minimum Sun
	# altitude modulated by whatever moon the game date carries, so
	# the assertion is deepening past civil twilight, not a hard 0.9.)
	_check(live_ok and live_last > live_first + 0.3 and live_last > 0.65,
		"Live Main automatic twilight deepens star visibility (%.2f -> %.2f)" % [live_first, live_last])
	# Etapa III automatic stages through Main (review 2): pin Main's
	# automatic clock to the scanned sunset instants (Sun 0 / -6 / -12 /
	# -18 deg on 2026-07-13) and read the star sphere's single
	# SkyVisibility evaluation: Venus-first at sunset, first bright
	# stars at civil end, clear constellations at nautical end
	# (~5.5 mag, ~0.82), full night at astronomical nightfall. Main's
	# time state is restored afterwards for the checks below.
	var StageSunMoon = preload("res://scripts/astronomy/sun_moon.gd")
	var StageSkyMath = preload("res://scripts/astronomy/sky_math.gd")
	var saved_mode := str(_world.sky_state.time_mode)
	var saved_progress: float = _world._day_progress
	var saved_auto := bool(_world.world_state.day_auto)
	var saved_custom := [_world.sky_state.custom_year, _world.sky_state.custom_month,
		_world.sky_state.custom_day, _world.sky_state.custom_hour,
		_world.sky_state.custom_minute, _world.sky_state.custom_second,
		_world.sky_state.utc_offset_minutes]
	var stage_vis: Array = []
	var stage_lim: Array = []
	var stage_mw: Array = []
	for target_alt in [0.0, -6.0, -12.0, -18.0]:
		var scan_jd := StageSkyMath.julian_date(2026, 7, 13, 15, 0, 0.0, 120)
		var found_jd := 0.0
		for scan_step in 400:
			if float(StageSunMoon.sun_state(scan_jd, 49.0, 16.0)["alt_deg"]) <= target_alt:
				found_jd = scan_jd
				break
			scan_jd += 3.0 / 1440.0
		if found_jd > 0.0 and live_sky != null:
			var cal: Dictionary = StageSkyMath.calendar_from_julian_date(found_jd + 120.0 / 1440.0)
			_world.sky_state.set_custom_datetime(int(cal["year"]), int(cal["month"]), int(cal["day"]), int(cal["hour"]), int(cal["minute"]), 0.0, 120)
			_world.set_day_auto(true)
			_world._refresh_day_light(true)
			live_sky.refresh(_world.world_state, 0.0, true)
			stage_vis.append(float(live_sky._sky_vis.get("star_visibility", -1.0)))
			stage_lim.append(float(live_sky._sky_vis.get("star_mag_limit", -99.0)))
			stage_mw.append(float(live_sky._sky_vis.get("milky_way_visibility", -1.0)))
		else:
			stage_vis.append(-1.0)
			stage_lim.append(-99.0)
			stage_mw.append(-1.0)
	_check(stage_vis.size() == 4 and stage_vis[0] < 0.10 and stage_vis[1] > 0.25 and stage_vis[1] < 0.50
		and stage_vis[2] > 0.65 and stage_vis[2] < 0.92 and stage_vis[3] > 0.85
		and stage_lim[1] > 2.2 and stage_lim[1] < 3.3 and stage_lim[2] > 4.8 and stage_lim[2] < 6.0 and stage_lim[3] > 6.2
		and stage_mw[3] > 0.85,
		"Live Main automatic stages 0/-6/-12/-18 deg deepen stars and Milky Way (vis %s, limit %s, MW %s)" % [str(stage_vis), str(stage_lim), str(stage_mw)])
	_world.sky_state.set_custom_datetime(int(saved_custom[0]), int(saved_custom[1]), int(saved_custom[2]), int(saved_custom[3]), int(saved_custom[4]), float(saved_custom[5]), int(saved_custom[6]))
	_world.sky_state.time_mode = saved_mode
	_world._day_progress = saved_progress
	_world.set_day_auto(saved_auto)
	_world._refresh_day_light(true)
	if live_sky != null:
		live_sky.refresh(_world.world_state, 0.0, true)
	# A manual player choice still takes the full apply (and clears the deferral).
	_world._set_day_phase("evening")
	_check(_world.full_environment_applies == full_before + 1 and not _world._light_dirty_2d, "Manual phase choice in 3D runs one full apply")
	_world.set_day_auto(true, 20)
	var revision_before: int = _world.world_state.day_light_revision
	_world.advance_day_clock(300.0)
	_check(_world.world_state.day_light_revision > revision_before, "Automatic progress bumps the sample revision on real light change")
	_world._refresh_day_light()
	var revision_settled: int = _world.world_state.day_light_revision
	_world._refresh_day_light()
	_check(_world.world_state.day_light_revision == revision_settled, "Re-sampling the same instant keeps the sample revision")
	# Shadow restyle gating: color flow alone never restyles the masks;
	# only a set switch or a quantized strength step does. Both mask
	# sets are built with the view (review P2), so refresh() is a pure
	# restyle even on a switch — no _built=false cheat needed.
	var was_painted: bool = view.painted_shadows
	view.painted_shadows = true
	# Force a non-empty scene with both mask sets built (review P2): the
	# checks below must never skip silently when no masks were built.
	_world.world_state.landscape_cells[Vector2i(18, 12)] = "forest"
	_world.world_state.landscape_cells[Vector2i(19, 12)] = "forest"
	_world.world_state.landscape_cells[Vector2i(18, 13)] = "forest"
	_world._select_tool(Main.Toolbar.Action.COTTAGE)
	_world._begin_feature(Vector2(100, 180))
	_world._finish_feature()
	_world.world_state.notify_edited()
	await view.rebuild(_world.world_state)
	for i in 900:
		if not view.ground_shadows_deferred and not view.ground_shadows.pending:
			break
		await process_frame
	var gs_built = view.ground_shadows
	if not (gs_built._built_high and gs_built._built_low and not gs_built.nodes.is_empty()):
		await gs_built.build(view)
	_check(gs_built._built_high and gs_built._built_low and not gs_built.nodes.is_empty(), "Both painted shadow mask sets are built for the counter checks")
	var has_high_set := false
	var has_low_set := false
	for node in gs_built.nodes:
		has_high_set = has_high_set or not bool(node.get_meta("shadow_dusk"))
		has_low_set = has_low_set or bool(node.get_meta("shadow_dusk"))
	_check(has_high_set and has_low_set, "Both shadow mask sets have tiles (%d nodes)" % gs_built.nodes.size())
	gs_built.refresh(view)
	_world._set_day_phase("day")
	view._env_last_apply_msec = 0
	view._sync_environment()
	var refreshes_before: int = view.env_shadow_refreshes
	for i in 10:
		_world.advance_day_clock(6.0)
		view._env_last_apply_msec = 0
		view._sync_environment()
	_check(view.env_shadow_refreshes == refreshes_before, "Manual day flow without strength change never restyles shadows (%d extra)" % (view.env_shadow_refreshes - refreshes_before))
	_world._set_day_phase("evening")
	view._env_last_apply_msec = 0
	view._sync_environment()
	_check(view.env_shadow_refreshes > refreshes_before, "Switching to the low shadow set restyles the masks once")
	# Real automatic day against the built masks (review P2): switches
	# restyle visibility only — no tile is created or rasterized again,
	# and steady restyles write no uniform twice.
	var gs = view.ground_shadows
	# A pure set switch (only shadow_low flips in the sample) may change
	# tile visibility and nothing else: no tile creation, rasterization,
	# texture upload or shader-parameter write (review P2). The fixture
	# left 3D shadows off, which would hide both sets at once, so the
	# switch checks run with shadows enabled and restore after.
	var pure_shadows_before: bool = view.shadows_enabled
	view.shadows_enabled = true
	_world._set_day_phase("day")
	view._env_last_apply_msec = 0
	view._sync_environment()
	gs.refresh(view)
	var pure_counters := [gs.tiles_created, gs.rasterizations, gs.texture_uploads, gs.material_writes]
	var pure_visible := {}
	for node in gs.nodes:
		pure_visible[node.get_instance_id()] = node.visible
	var pure_sample: Dictionary = _world.world_state.day_light_sample.duplicate()
	pure_sample["shadow_low"] = true
	_world.world_state.day_light_sample = pure_sample
	gs.refresh(view)
	_check([gs.tiles_created, gs.rasterizations, gs.texture_uploads, gs.material_writes] == pure_counters, "Switching the built shadow set writes no tile, raster, upload or uniform (%s -> %s)" % [pure_counters, [gs.tiles_created, gs.rasterizations, gs.texture_uploads, gs.material_writes]])
	var pure_flipped: bool = not gs.nodes.is_empty()
	for node in gs.nodes:
		pure_flipped = pure_flipped and node.visible != bool(pure_visible[node.get_instance_id()])
	_world.world_state.day_light_sample = _world.world_state.day_light_sample.duplicate()
	_world.world_state.day_light_sample["shadow_low"] = false
	gs.refresh(view)
	var pure_restored := true
	for node in gs.nodes:
		pure_restored = pure_restored and node.visible == pure_visible[node.get_instance_id()]
	_check(pure_flipped and pure_restored, "Switching the shadow set changes only tile visibility")
	_world.set_day_auto(true, 10)
	var gs_switches_before: int = gs.shadow_set_switches
	var gs_tiles_before: int = gs.tiles_created
	var gs_raster_before: int = gs.rasterizations
	var gs_uploads_before: int = gs.texture_uploads
	var gs_writes_before: int = gs.material_writes
	for i in 200:
		_world.advance_day_clock(3.0)
		view._env_last_apply_msec = 0
		view._sync_environment()
	_check(gs.shadow_set_switches - gs_switches_before <= 2, "Real automatic day switches shadow sets at most twice (%d)" % (gs.shadow_set_switches - gs_switches_before))
	_check(gs.tiles_created == gs_tiles_before, "Shadow set switches create no tiles over a real day (%d extra)" % (gs.tiles_created - gs_tiles_before))
	_check(gs.rasterizations == gs_raster_before, "Shadow set switches rasterize nothing over a real day (%d extra)" % (gs.rasterizations - gs_raster_before))
	_check(gs.texture_uploads == gs_uploads_before, "Shadow set switches upload no textures over a real day (%d extra)" % (gs.texture_uploads - gs_uploads_before))
	# Strength follows the sample in 0.02 quanta across the whole day
	# (about 17 writes per node observed), so the bound is per strength
	# step, not per restyle; duplicate writes stay impossible via metas.
	_check(gs.material_writes - gs_writes_before <= 40 * maxi(gs.nodes.size(), 1), "Real-day shadow restyles stay bounded (%d writes for %d nodes)" % [gs.material_writes - gs_writes_before, gs.nodes.size()])
	view.shadows_enabled = pure_shadows_before
	gs.refresh(view)
	# Windows follow the sample lights_on, not the phase weight (review
	# P2): a morning sample with lamps already off keeps day glass.
	_world._set_day_phase("morning")
	_check(view._windows_intensity() > 0.9, "Manual morning windows start warm with lights on (got %.2f)" % view._windows_intensity())
	_world.world_state.day_light_sample = {"phase": "morning", "phase_blend": {"morning": 1.0}, "lights_on": false}
	view._sync_night_windows()
	_check(view._windows_intensity() == 0.0, "Morning windows go dark when the sample turns lights off (got %.2f)" % view._windows_intensity())
	if view._night_windows != null:
		_check(view._night_windows.material_override == view._window_day_material(), "Dark morning windows use the exact day glass material")
	_world.world_state.day_light_sample = {"phase": "night", "phase_blend": {"night": 1.0}, "lights_on": true}
	view._sync_night_windows()
	if view._night_windows != null:
		_check(view._night_windows.material_override == view._window_night_material(), "Night windows use the warm material at full intensity")
	# The DayLight sample's continuous window_warmth (II-C) scales the
	# Morning+Night weight; manual Evening keeps the legacy glass.
	_world.world_state.day_light_sample = {"phase": "morning", "phase_blend": {"morning": 1.0}, "lights_on": true, "window_warmth": 0.5}
	_check(is_equal_approx(view._windows_intensity(), 0.5), "Morning windows follow the sample window_warmth (got %.2f)" % view._windows_intensity())
	_world._set_day_phase("evening")
	_check(_world.world_state.day_light_sample.has("window_warmth") and view._windows_intensity() == 0.0, "Manual Evening keeps the legacy window glass despite lit lamps (got %.2f)" % view._windows_intensity())
	# Warm-window continuity (review P3 + polish): the exact legacy
	# day glass at zero (manual Day/Evening); every intermediate step
	# uses the one shaded warm material whose albedo crossfades from
	# the day colour to the dark night tint by warmth 0.5 while the
	# emission grows, so no step jumps or dips dark.
	_check(view._window_material_for(0.0) == view._window_day_material() and view._window_material_for(0.02) == view._window_day_material(), "Zero warm intensity keeps the exact day glass")
	_check(view._window_material_for(1.0) == view._window_night_material() and view._window_material_for(0.98) == view._window_night_material(), "Full warm intensity keeps the exact night amber")
	var warmth_steps_ok := true
	var warmth_prev_energy := 0.0
	var warmth_prev_lum := -1.0
	for step in range(1, 20):
		var t := float(step) / 20.0
		var blend: StandardMaterial3D = view._window_material_for(t)
		var lum := 0.2126 * blend.albedo_color.r + 0.7152 * blend.albedo_color.g + 0.0722 * blend.albedo_color.b
		var energy: float = blend.emission_energy_multiplier if blend.emission_enabled else 0.0
		var expected_albedo: Color = view._window_day_material().albedo_color * lerpf(1.18, 0.14, smoothstep(0.0, 0.5, t))
		warmth_steps_ok = warmth_steps_ok and blend.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and blend.emission_enabled \
			and blend.albedo_color.is_equal_approx(expected_albedo) \
			and is_equal_approx(energy, t) and energy >= warmth_prev_energy \
			and (warmth_prev_lum < 0.0 or lum <= warmth_prev_lum + 0.001)
		warmth_prev_energy = energy
		warmth_prev_lum = lum
	_check(warmth_steps_ok, "Intermediate warm windows crossfade albedo day to dark night tint by warmth 0.5 with emission growing in 1/20 steps")
	await _window_warmth_polish_checks(view)
	view.painted_shadows = was_painted
	_world._set_day_phase("day")
	_world.set_day_auto(false)
	# Deferred 2D redraws flush exactly once on the way back to the map.
	_world.set_day_auto(true, 20)
	_world.advance_day_clock(600.0)
	_check(_world._light_dirty_2d, "Automatic advance in 3D leaves the 2D redraws deferred")
	var full_at_leave: int = _world.full_environment_applies
	await _leave_to_map(toolbar)
	await process_frame
	await process_frame
	_check(not _world._light_dirty_2d and _world.full_environment_applies == full_at_leave + 1, "Returning to the 2D map flushes the deferred redraws with one full apply")
	var atmosphere = _world.get_children().filter(func(node): return node.get_script() == Main.Atmosphere)[0]
	var params: Dictionary = atmosphere.params()
	_check(float(params.get("lights", 0.0)) > 0.01, "2D lamp glow follows the flushed light state")
	# Restore the manual day the function found (the sky-panel checks
	# after this one run fine from the map, as they did before II-C).
	_world._set_day_phase("day")
	_world.set_day_auto(false)
	# 0.38.0 anchor (pixel-diff task): manual Day and Evening must apply
	# exactly the 0.38.0 environment and light constants through BOTH
	# paths (DayLight sample with soft daylight on, legacy branch with
	# it off), including the ground-light estimates the horizon ring
	# divides by. Evening ignores the soft toggle in both revs.
	_world._set_weather("clear")
	var anchor_cases := [
		["day", true, Color("c5d0df"), 0.49, Color("fff0db"), 0.27, Color("86b6e4"), Color("dcebf0"), Color(1.10, 1.14, 1.09), Color(1.69, 1.85, 1.43), -55.0],
		["day", false, Color("b9c9e6"), 0.41, Color("ffeccc"), 0.36, Color("86b6e4"), Color("dcebf0"), Color(1.15, 1.18, 1.08), Color(1.77, 1.92, 1.41), -55.0],
		["evening", true, Color("b6bfd7"), 0.32, Color("efbb94"), 0.28, Color("46598c"), Color("c99f9d"), Color(0.59, 0.48, 0.47), Color(0.80, 0.70, 0.59), -22.0],
		["evening", false, Color("b6bfd7"), 0.32, Color("efbb94"), 0.28, Color("46598c"), Color("c99f9d"), Color(0.59, 0.48, 0.47), Color(0.80, 0.70, 0.59), -22.0],
	]
	# Force one clean apply of the manual sample before the anchor: the
	# quantized env key ignores alpha, and an automatic sample's colors
	# carry alpha 2 (DayLight blends onto an alpha-1 base color), so a
	# hot-path skip could leave those alphas in the environment.
	view._environment_set = false
	view._env_last_key = []
	view._env_last_revision = -1
	view._env_pending_key = []
	view._sync_environment()
	for ac in anchor_cases:
		view.soft_daylight = bool(ac[1])
		_world._set_day_phase(ac[0])
		view._env_last_apply_msec = 0
		view._sync_environment()
		var env: Environment = view.environment
		var tag := "%s soft=%s" % [ac[0], ac[1]]
		_check(env.ambient_light_color == ac[2] and is_equal_approx(env.ambient_light_energy, ac[3]), "0.38.0 anchor %s ambient (%s/%.2f, got %s/%.2f)" % [tag, ac[2], ac[3], env.ambient_light_color, env.ambient_light_energy])
		_check(view.sun.light_color == ac[4] and is_equal_approx(view._sun_energy, ac[5]), "0.38.0 anchor %s sun (%s/%.2f, got %s/%.2f)" % [tag, ac[4], ac[5], view.sun.light_color, view._sun_energy])
		_check(is_equal_approx(view.sun.rotation_degrees.x, ac[10]), "0.38.0 anchor %s sun pitch (got %.1f)" % [tag, view.sun.rotation_degrees.x])
		_check(view._ground_lit == ac[8] and view._ground_far_lit == ac[9], "0.38.0 anchor %s ground light estimates (got %s/%s)" % [tag, view._ground_lit, view._ground_far_lit])
		_check(view._horizon_color == ac[7] and env.background_color == ac[7], "0.38.0 anchor %s horizon color (got %s)" % [tag, view._horizon_color])
		_check(view._sky_material.sky_top_color == ac[6] and view._sky_material.sky_horizon_color == ac[7], "0.38.0 anchor %s sky colors (got %s/%s)" % [tag, view._sky_material.sky_top_color, view._sky_material.sky_horizon_color])
	view.soft_daylight = true
	_world._set_day_phase("day")
	view._env_last_apply_msec = 0
	view._sync_environment()
	# Horizon gradient texture (review P2): the material never wraps the
	# gradient, a light change reuses the one image/texture through
	# update() (zero new allocations), and a far-light-only change still
	# rewrites the gradient (every input is in the cache key).
	_check(view._horizon_std_material != null and not view._horizon_std_material.texture_repeat, "Horizon gradient texture does not wrap (repeat disabled)")
	var hz_creates: int = view.horizon_texture_creates
	var hz_updates: int = view.horizon_texture_updates
	var hz_texture = view._horizon_std_material.albedo_texture
	_world._set_day_phase("evening")
	view._env_last_apply_msec = 0
	view._sync_environment()
	_check(view.horizon_texture_creates == hz_creates and view.horizon_texture_updates > hz_updates and view._horizon_std_material.albedo_texture == hz_texture, "Light change updates the horizon texture in place (%d creates, %d updates)" % [view.horizon_texture_creates, view.horizon_texture_updates])
	hz_updates = view.horizon_texture_updates
	var hz_far_before: Color = view._ground_far_lit
	view._ground_far_lit = hz_far_before * 0.9
	view._build_horizon()
	_check(view.horizon_texture_updates > hz_updates and view.horizon_texture_creates == hz_creates, "Far-light-only change rewrites the horizon gradient")
	view._ground_far_lit = hz_far_before
	_world._set_day_phase("day")
	view._env_last_apply_msec = 0
	view._sync_environment()


## Polish pass, warm windows: one shaded glass with growing warm
## emission across the whole 0..1 warmth range (full Night included),
## softer and less saturated than the legacy unshaded amber, with a
## mullion/gradient texture; the Day endpoint stays the exact 0.38.0
## glass. Representative brightness uses the EFFECTIVE albedo
## (albedo colour x sampled albedo-texture average, so the dark
## tint of the first polish iteration shows up here) at a fixed
## ambient weight plus effective emission x energy: the pane must
## never dip below half the day-glass brightness at any warmth
## (the low-warmth near-black regression) and never drop between
## adjacent sampled steps (0, 0.02, 0.05 .. 1).
func _window_warmth_polish_checks(view) -> void:
	var day_mat: StandardMaterial3D = view._window_material_for(0.0)
	_check(day_mat == view._window_day_material() and day_mat.albedo_color == Color("86b8c1") and not day_mat.emission_enabled and day_mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED, "Warmth 0 keeps the exact 0.38.0 day window glass")
	var tex_avg := func(tex) -> float:
		if tex == null:
			return 1.0
		var img: Image = tex.get_image()
		var sum := 0.0
		var n := 0
		for yy in range(0, img.get_height(), 4):
			for xx in range(0, img.get_width(), 4):
				var px := img.get_pixel(xx, yy)
				sum += 0.2126 * px.r + 0.7152 * px.g + 0.0722 * px.b
				n += 1
		return sum / float(maxi(n, 1))
	var continuous := true
	var same_mat := true
	var warm_ref: Material = null
	var prev_total := -1.0
	var day_total := -1.0
	var min_total := 1e9
	var monotonic_all := true
	var max_step := 0.0
	var samples: Array = [0.0, 0.02]
	for step in range(1, 21):
		samples.append(float(step) / 20.0)
	for idx in samples.size():
		var t: float = samples[idx]
		var mat: StandardMaterial3D = view._window_material_for(t)
		var total := (0.2126 * mat.albedo_color.r + 0.7152 * mat.albedo_color.g + 0.0722 * mat.albedo_color.b) * float(tex_avg.call(mat.albedo_texture)) * 0.35
		if mat.emission_enabled:
			total += (0.2126 * mat.emission.r + 0.7152 * mat.emission.g + 0.0722 * mat.emission.b) * float(tex_avg.call(mat.emission_texture)) * mat.emission_energy_multiplier
		if idx == 0:
			day_total = total
		min_total = minf(min_total, total)
		if prev_total >= 0.0:
			max_step = maxf(max_step, absf(total - prev_total))
			continuous = continuous and absf(total - prev_total) <= 0.09
			monotonic_all = monotonic_all and total >= prev_total - 0.001
		prev_total = total
		if t > 0.02:
			if warm_ref == null:
				warm_ref = mat
			same_mat = same_mat and mat == warm_ref
			continuous = continuous and mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and mat.emission_enabled and is_equal_approx(mat.emission_energy_multiplier, t)
	_check(continuous and monotonic_all, "Window warmth effective brightness never drops between adjacent samples (0, 0.02, 0.05..1) and stays continuous (max step %.3f)" % max_step)
	_check(min_total >= day_total * 0.5, "Window warmth never dips below half the day-glass brightness at any warmth (min %.3f vs day %.3f; low-warmth regression guard)" % [min_total, day_total])
	_check(same_mat and view._window_material_for(1.0) == view._window_night_material(), "Every warmth above 0.02 (full Night included) uses the one warm window material")
	# Per-texel first-step continuity (review P2 round 3): glass and
	# mullion brightness separately (not the texture average) must not
	# jump between warmth 0, 0.02, 0.05, 0.1, 0.2, and neither may dip
	# below half the day glass. The full-pattern texture previously
	# dropped the mullion to ~half day brightness in the first step.
	var texel_lum := func(mat, px, py) -> float:
		if mat.albedo_texture == null:
			return 1.0
		var img: Image = mat.albedo_texture.get_image()
		var p := img.get_pixel(px, py)
		return 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b
	var eff_of := func(mat, texel) -> float:
		var tot: float = (0.2126 * mat.albedo_color.r + 0.7152 * mat.albedo_color.g + 0.0722 * mat.albedo_color.b) * texel * 0.35
		if mat.emission_enabled:
			tot += (0.2126 * mat.emission.r + 0.7152 * mat.emission.g + 0.0722 * mat.emission.b) * texel * mat.emission_energy_multiplier
		return tot
	var glass_px := Vector2i(int(0.25 * 96), int(0.125 * 96))
	var mull_px := Vector2i(int((1.0 / 6.0) * 96), int(0.125 * 96))
	var prev_glass := -1.0
	var prev_mull := -1.0
	var day_glass := -1.0
	var jump_glass := 0.0
	var jump_mull := 0.0
	var min_glass := 1e9
	var min_mull := 1e9
	for t in [0.0, 0.02, 0.05, 0.1, 0.2]:
		var m: StandardMaterial3D = view._window_material_for(t)
		var eg := float(eff_of.call(m, float(texel_lum.call(m, glass_px.x, glass_px.y))))
		var em := float(eff_of.call(m, float(texel_lum.call(m, mull_px.x, mull_px.y))))
		if day_glass < 0.0:
			day_glass = eg
		if prev_glass >= 0.0:
			jump_glass = maxf(jump_glass, absf(eg - prev_glass))
			jump_mull = maxf(jump_mull, absf(em - prev_mull))
		prev_glass = eg
		prev_mull = em
		min_glass = minf(min_glass, eg)
		min_mull = minf(min_mull, em)
	_check(jump_glass <= 0.05 and jump_mull <= 0.05, "Window glass and mullion texels separately show no step over 0.05 between warmth 0, 0.02, 0.05, 0.1, 0.2 (glass %.3f mullion %.3f)" % [jump_glass, jump_mull])
	_check(min_glass >= day_glass * 0.5 and min_mull >= day_glass * 0.5, "Window glass and mullion texels never dip below half the day glass in the first warmth steps (min glass %.3f mullion %.3f vs day %.3f)" % [min_glass, min_mull, day_glass])
	# Worker-bake lifecycle (review P2 round 5): discarding the tasks
	# (3D close path) leaves none pending; a sweep BEFORE the worker
	# finishes falls back without crash and without main-thread pixel
	# baking (uploads only ever happen for adopted worker images, so
	# main uploads never exceed adopted images); after completion the
	# sweep there and back creates nothing new on either thread.
	view._discard_window_bake_tasks()
	_check(view._window_pending_tasks() == 0, "Discarding window bake tasks on 3D close leaves none pending (got %d)" % view._window_pending_tasks())
	view._start_window_bake()
	var pre_ok := true
	for step in range(0, 21):
		var pm: StandardMaterial3D = view._window_material_for(float(step) / 20.0)
		pre_ok = pre_ok and pm != null
	_check(pre_ok and view._window_main_bakes <= view._window_worker_bakes, "Pre-completion sweep falls back without crash and without main-thread pixel baking (main uploads %d, worker images %d)" % [view._window_main_bakes, view._window_worker_bakes])
	for i in 900:
		view._poll_window_bake()
		if view._window_worker_bakes >= 21:
			break
		await process_frame
	_check(view._window_worker_bakes == 21, "Window pane images all finish on worker threads after restart (got %d/21)" % view._window_worker_bakes)
	var refs_ok := true
	for step in range(0, 21):
		var mm: StandardMaterial3D = view._window_material_for(float(step) / 20.0)
		if step >= 1:
			refs_ok = refs_ok and mm.albedo_texture != null and mm.albedo_texture == mm.emission_texture
	_check(refs_ok, "Every warm step shares one pane texture for albedo and emission (worker-baked step images)")
	var main_after_first_sweep: int = view._window_main_bakes
	for step in range(20, -1, -1):
		view._window_material_for(float(step) / 20.0)
	_check(view._window_main_bakes == main_after_first_sweep and view._window_worker_bakes == 21, "Post-completion sweep there and back creates nothing new on either thread (main uploads %d, worker images %d)" % [view._window_main_bakes, view._window_worker_bakes])
	# Build-time exact texture (review P3 round 7), deterministic via
	# the hold switch: a fresh 3D build at warmth 0.05 and at full
	# Night synchronously bakes ONLY the current step, so through the
	# real `_sync_night_windows` path the batch carries the exact
	# step texture with the worker held back, and worker delivery
	# afterwards changes no texture reference and no brightness.
	# Stepping UP with the worker held reuses the lower finished
	# step (never higher) within the 0.05 continuity bound.
	var saved_sample = _world.world_state.day_light_sample
	for spec in [[0.05, 1, "morning"], [1.0, 20, "night"]]:
		var inten: float = spec[0]
		var step_i: int = spec[1]
		var phase_name: String = spec[2]
		view._discard_window_bake_tasks()
		view._window_hold_steps = []
		for hs in 21:
			view._window_hold_steps.append(hs)
		_world.world_state.day_light_sample = {"phase": phase_name, "phase_blend": {phase_name: 1.0}, "lights_on": true, "window_warmth": inten}
		view._build_window_batch()
		view._sync_night_windows()
		_world.world_state.day_light_sample = saved_sample
		var bmat: StandardMaterial3D = view._night_windows.material_override if view._night_windows != null else null
		var btex = bmat.albedo_texture if bmat != null else null
		var bg := float(eff_of.call(bmat, float(texel_lum.call(bmat, glass_px.x, glass_px.y)))) if bmat != null else -1.0
		var bm := float(eff_of.call(bmat, float(texel_lum.call(bmat, mull_px.x, mull_px.y)))) if bmat != null else -1.0
		_check(view._window_build_bakes == (1 if step_i == 1 else 2), "3D build synchronously bakes step 1 plus the current step only (build bakes %d at warmth %.2f)" % [view._window_build_bakes, inten])
		_check(bmat != null and btex != null and btex == view._window_texture_for_step(step_i), "Right after build at warmth %.2f the batch carries the exact step texture with the worker held back" % inten)
		view._window_hold_steps = []
		for i in 900:
			view._poll_window_bake()
			if view._window_worker_bakes >= 21:
				break
			await process_frame
		_world.world_state.day_light_sample = {"phase": phase_name, "phase_blend": {phase_name: 1.0}, "lights_on": true, "window_warmth": inten}
		view._sync_night_windows()
		_world.world_state.day_light_sample = saved_sample
		var amat: StandardMaterial3D = view._night_windows.material_override if view._night_windows != null else null
		var ag := float(eff_of.call(amat, float(texel_lum.call(amat, glass_px.x, glass_px.y)))) if amat != null else -1.0
		var am := float(eff_of.call(amat, float(texel_lum.call(amat, mull_px.x, mull_px.y)))) if amat != null else -1.0
		_check(amat != null and amat.albedo_texture == btex, "Worker delivery at warmth %.2f changes no texture reference" % inten)
		_check(absf(ag - bg) <= 0.001 and absf(am - bm) <= 0.001, "Worker delivery at warmth %.2f changes no glass or mullion brightness (glass %.3f->%.3f mullion %.3f->%.3f)" % [inten, bg, ag, bm, am])
	# Step up 0.05 -> 0.1 with the worker held: lower step stands in.
	view._discard_window_bake_tasks()
	view._window_hold_steps = []
	for hs in 21:
		view._window_hold_steps.append(hs)
	_world.world_state.day_light_sample = {"phase": "morning", "phase_blend": {"morning": 1.0}, "lights_on": true, "window_warmth": 0.05}
	view._build_window_batch()
	view._sync_night_windows()
	_world.world_state.day_light_sample = saved_sample
	var low_mat: StandardMaterial3D = view._night_windows.material_override if view._night_windows != null else null
	var low_tex = low_mat.albedo_texture if low_mat != null else null
	_world.world_state.day_light_sample = {"phase": "morning", "phase_blend": {"morning": 1.0}, "lights_on": true, "window_warmth": 0.1}
	view._sync_night_windows()
	_world.world_state.day_light_sample = saved_sample
	var up_mat: StandardMaterial3D = view._night_windows.material_override if view._night_windows != null else null
	var up_g := float(eff_of.call(up_mat, float(texel_lum.call(up_mat, glass_px.x, glass_px.y)))) if up_mat != null else -1.0
	var up_m := float(eff_of.call(up_mat, float(texel_lum.call(up_mat, mull_px.x, mull_px.y)))) if up_mat != null else -1.0
	_check(up_mat != null and up_mat.albedo_texture == low_tex and low_tex != null, "Step-up with worker held reuses the lower finished step's texture, never a higher one")
	view._window_hold_steps = []
	for i in 900:
		view._poll_window_bake()
		if view._window_worker_bakes >= 21:
			break
		await process_frame
	var exact2: StandardMaterial3D = view._window_material_for(0.1)
	var ex_g := float(eff_of.call(exact2, float(texel_lum.call(exact2, glass_px.x, glass_px.y))))
	var ex_m := float(eff_of.call(exact2, float(texel_lum.call(exact2, mull_px.x, mull_px.y))))
	_check(absf(up_g - ex_g) <= 0.05 and absf(up_m - ex_m) <= 0.05, "Step-up glass and mullion brightness jump vs the exact step is at most 0.05 (glass %.3f mullion %.3f)" % [absf(up_g - ex_g), absf(up_m - ex_m)])
	# Day build -> first warm step (review P3 round 8): with steps
	# >= 2 held back, a build at intensity 0 still sync-bakes step 1,
	# so jumping straight to 0.05 glows immediately on step 1's
	# texture at the requested emission — no day-glass wait.
	view._discard_window_bake_tasks()
	view._window_hold_steps = []
	for hs in range(2, 21):
		view._window_hold_steps.append(hs)
	_world.world_state.day_light_sample = {"phase": "day", "lights_on": true}
	view._build_window_batch()
	_world.world_state.day_light_sample = saved_sample
	_check(view._window_build_bakes == 1, "Day build synchronously bakes only step 1 (got %d)" % view._window_build_bakes)
	_world.world_state.day_light_sample = {"phase": "morning", "phase_blend": {"morning": 1.0}, "lights_on": true, "window_warmth": 0.05}
	view._sync_night_windows()
	_world.world_state.day_light_sample = saved_sample
	var jump_mat: StandardMaterial3D = view._night_windows.material_override if view._night_windows != null else null
	_check(jump_mat != null and jump_mat == view._window_night_material() and jump_mat.emission_enabled and jump_mat.emission_energy_multiplier > 0.0, "Day->0.05 jump with steps >=2 held glows immediately (warm material, no day-glass wait)")
	_check(jump_mat != null and jump_mat.albedo_texture != null and jump_mat.albedo_texture == view._window_texture_for_step(1), "Day->0.05 jump uses the always-ready step 1 texture")
	view._window_hold_steps = []
	for i in 900:
		view._poll_window_bake()
		if view._window_worker_bakes >= 21:
			break
		await process_frame
	var warm: StandardMaterial3D = view._window_material_for(1.0)
	var legacy := Scenery.window_night_color()
	var sat_of := func(c: Color) -> float:
		var hi := maxf(c.r, maxf(c.g, c.b))
		return (hi - minf(c.r, minf(c.g, c.b))) / hi if hi > 0.0 else 0.0
	# Compare in rendered space: the Compatibility renderer outputs
	# linear emission x pane texture (~0.9) directly (MULTIPLY
	# operator), and the legacy amber renders clipped at
	# (1.0, 0.92, 0.44).
	var warm_rendered := Color(warm.emission.r * 0.9, warm.emission.g * 0.9, warm.emission.b * 0.9)
	var legacy_rendered := Color(minf(legacy.r, 1.0), minf(legacy.g, 1.0), legacy.b)
	_check(warm_rendered.get_luminance() < legacy_rendered.get_luminance() and warm_rendered.get_luminance() > 0.35 and sat_of.call(warm_rendered) < sat_of.call(legacy_rendered), "Warm window emission renders softer and less saturated than the legacy amber but still bright (lum %.2f vs %.2f)" % [warm_rendered.get_luminance(), legacy_rendered.get_luminance()])
	var tex_ok := warm.albedo_texture != null and warm.emission_texture != null
	var bar_dark := false
	if tex_ok:
		var img := warm.emission_texture.get_image()
		var corner := img.get_pixel(4, 4).r
		var bar := img.get_pixel(img.get_width() / 2, img.get_height() / 4).r
		bar_dark = corner > 0.5 and bar < corner * 0.8
	_check(tex_ok and bar_dark, "Warm window glass carries the mullion/gradient texture (no extra draw calls)")


## Automatic seasons across views: the countdown alone never rebuilds the
## 3D world, switching 2D/3D neither resets nor hurries it, and crossing into
## a new season rebuilds the 3D world in that season while 3D is showing.
func _season_auto_view_checks(toolbar) -> void:
	var saved_season: String = _world._season
	_world._set_season("spring")
	_world._set_season_auto(true)
	await _enter_prepared_3d(toolbar)
	var view = _world.view_mode.view
	_check(_world.in_3d() and view.season == "spring" and not view.needs_build(_world.world_state), "3D starts built in the running season")
	_world._season_auto_remaining = 30.0
	_world.advance_season_cycle(29.5)
	_check(_world._season == "spring" and not view.needs_build(_world.world_state), "Counting down alone does not rebuild the 3D world")
	await _leave_to_map(toolbar)
	_check(_world._season == "spring" and _world._season_auto and _world._season_auto_remaining > 0.0 and _world._season_auto_remaining < 1.0, "Returning to the map keeps the countdown where it was")
	await _enter_prepared_3d(toolbar)
	_check(_world._season == "spring" and _world._season_auto_remaining > 0.0 and _world._season_auto_remaining < 1.0 and view.season == "spring", "Re-entering 3D neither resets nor hurries the countdown")
	_world._season_auto_remaining = 0.5
	_world.advance_season_cycle(0.5)
	for i in 600:
		if view.season == "summer" and not view.needs_build(_world.world_state): break
		await process_frame
	_check(_world._season == "summer" and view.season == "summer" and not view.needs_build(_world.world_state), "Crossing into summer rebuilds the showing 3D world in summer")
	await _leave_to_map(toolbar)
	_world._set_season(saved_season)


## Switches to 3D and waits until a rebuild (e.g. after a season change) has finished,
## so a later map request is not left pending behind the preparation.
func _enter_prepared_3d(toolbar) -> void:
	toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	for i in 600:
		if _world.in_3d() and not _world.view_mode.preparing: break
		await process_frame
	await _settle()


## Back to the map; a request made during a 3D preparation waits for it to finish.
func _leave_to_map(toolbar) -> void:
	toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	for i in 600:
		await process_frame
		if not _world.in_3d(): break
	await process_frame


func _crossing_gate_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	var center := Vector2(640, 360)
	var rail := Vector2.from_angle(0.63)
	var track := Main.Track.new()
	track.add_point(center - rail * 500)
	track.add_point(center + rail * 500)
	track.finalize()
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._network.refresh()
	var roads: Array[PackedVector2Array] = []
	for i in 2:
		var at := center + rail * (i * 400 - 200)
		var axis := rail.rotated(0.5 if i == 0 else -0.8)
		roads.append(PackedVector2Array([at - axis * 200, at + axis * 200]))
	_world._roads.replace(roads)
	for crossing in _world._roads.crossings:
		crossing.feature.set_process(false)
		crossing.feature.barrier = 1
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	var view = _world.view_mode.view
	_check(view.infrastructure.gates.size() == 2, "3D fixture builds both oblique crossings")
	for crossing in _world._roads.crossings:
		var feature = crossing.feature
		var pivots: Array = view.infrastructure.gates[feature.get_instance_id()]
		for i in 2:
			var pivot: Node3D = pivots[i]
			var side := -1 if i == 0 else 1
			var post: Vector2 = feature.to_global(feature.crossing_post(side))
			var tip: Vector2 = feature.to_global(feature.crossing_post(side) + feature.barrier_arm(side))
			var rendered_tip := pivot.to_global(Vector3(1.24, 0, 0))
			_check(pivot.global_position.distance_to(view.point(post) + Vector3.UP * 0.54) < 0.001
				and rendered_tip.distance_to(view.point(tip) + Vector3.UP * 0.54) < 0.001,
				"3D gate posts and full-length closed arms match the rail-parallel 2D geometry")
		feature.barrier = 0
		view.infrastructure.sync_gates()
		_check(pivots.all(func(pivot): return pivot.global_basis.x.normalized().y > 0.99), "Both oblique 3D gates rise vertically")
		for i in 3: view.infrastructure.sync_gates()
		# An unchanged input must not rewrite the arm. Nudge both arms off the
		# vertical and sync idle: a gate that wrote every frame would snap them
		# back to PI/2, a cached gate leaves the nudged transform alone.
		for pivot in pivots: pivot.rotation.z = 0.3
		view.infrastructure.sync_gates()
		_check(pivots.all(func(p): return is_equal_approx(p.rotation.z, 0.3)), "Idle syncs leave an unchanged open gate unwritten")
		feature.barrier = 1
		view.infrastructure.sync_gates()
		_check(pivots.all(func(pivot): return absf(pivot.global_basis.x.normalized().y) < 0.01), "A closed gate after idle syncs still lowers its arm")
		feature.barrier = 1
	view.infrastructure.sync_gates()
	# A rebuild while a barrier is open bakes that non-zero arm angle into the
	# freshly created pivots, before any live sync runs.
	for crossing in _world._roads.crossings:
		crossing.feature.barrier = 0
	var gate_builds: int = view.geometry_builds
	await view.rebuild(_world.world_state)
	_check(view.geometry_builds > gate_builds, "An open barrier rebuilds the 3D world")
	for crossing in _world._roads.crossings:
		var feature = crossing.feature
		var rebuilt: Array = view.infrastructure.gates[feature.get_instance_id()]
		_check(rebuilt.size() == 2 and rebuilt.all(func(p): return p.global_basis.x.normalized().y > 0.99),
			"A rebuild with an open gate creates arms already raised")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--gate-screenshot="):
			_world._return_to_railway()
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--gate-screenshot="))


## Parity oracle for _refresh_wish_crowding(): the original O(N^2) algorithm
## (86/108 hysteresis, first-cargo component owners, first-nearest wins)
## recomputed from a snapshot here in the test. Production must match it
## field for field over the whole _cargo list, for two consecutive passes.
func _crowding_parity_checks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261212
	var added: Array = []
	var base := Vector2(1500, 1500)
	var wishes := ["playground", "garden", "house", "trip", "bus1", "boat2", "playground", "garden", "house", "trip", "bus1", "garden"]
	for i in 12:
		var fig := Main.Cargo.new()
		fig.character_kind = "person"
		_world._cargo_layer.add_child(fig)
		_world._cargo.append(fig)
		var pos := base + Vector2(rng.randf_range(-260.0, 260.0), rng.randf_range(-260.0, 260.0))
		fig.place(_world._cargo_layer, _world._cargo_layer.to_local(pos), false)
		fig.set_wish(wishes[i])
		if fig.wish == "bus1": fig.journey_wish = "garden"
		if fig.wish == "boat2": fig.journey_wish = "house"
		added.append(fig)
	# Exact hysteresis boundaries: 86 enters only from above, 108 always exits.
	var spot := base + Vector2(1000, 0)
	added[0].place(_world._cargo_layer, _world._cargo_layer.to_local(spot), false)
	added[1].place(_world._cargo_layer, _world._cargo_layer.to_local(spot + Vector2(86, 0)), false)
	added[2].place(_world._cargo_layer, _world._cargo_layer.to_local(spot + Vector2(186, 0)), false)
	added[3].place(_world._cargo_layer, _world._cargo_layer.to_local(spot + Vector2(294, 0)), false)
	# Equidistant neighbors for the first-nearest tie-break, different wishes
	# so neither is hidden; prior compact/side state feeds the hysteresis.
	var center := base + Vector2(1000, 500)
	added[4].place(_world._cargo_layer, _world._cargo_layer.to_local(center), false)
	added[5].place(_world._cargo_layer, _world._cargo_layer.to_local(center + Vector2(40, 0)), false)
	added[6].place(_world._cargo_layer, _world._cargo_layer.to_local(center + Vector2(-40, 0)), false)
	added[4].set_wish("house")
	added[5].set_wish("garden")
	added[6].set_wish("playground")
	added[5].wish_compact = true
	added[5].wish_neighbor_id = added[4].get_instance_id()
	added[6].wish_side = "r"
	added[6].wish_neighbor_id = added[4].get_instance_id()
	# Inactive figures must reset: no wish, invisible, and indoors.
	added[7].set_wish("")
	added[7].wish_compact = true
	added[7].wish_side = "l"
	added[7].wish_hidden = true
	added[7].wish_neighbor_id = 12345
	added[8].visible = false
	added[8].wish_compact = true
	added[9].play_slot = "home"
	added[9].wish_hidden = true
	# A non-finite position never pairs, exactly as with distance < limit.
	added[10].position = Vector2(NAN, 0)
	# Preseed the retained band pair (100 px) and the exited pair (108 px).
	for pair in [[1, 2], [2, 3]]:
		var ids := [added[pair[0]].get_instance_id(), added[pair[1]].get_instance_id()]
		ids.sort()
		_world._wish_near_pairs["%s:%s" % ids] = true
	# A chain of three with one wish: the middle links the ends (100 px apart,
	# never paired directly), so both ends but the first are hidden together.
	var chain_base := base + Vector2(-1000, 800)
	var chain: Array = []
	for i in 3:
		var link := Main.Cargo.new()
		link.character_kind = "person"
		_world._cargo_layer.add_child(link)
		_world._cargo.append(link)
		link.place(_world._cargo_layer, _world._cargo_layer.to_local(chain_base + Vector2(i * 50, 0)), false)
		link.set_wish("garden")
		chain.append(link)
		added.append(link)
	# Close bus1 figures: different journey badges never hide each other;
	# the third repeats the first badge and is hidden by it.
	var badge_base := base + Vector2(-1000, 1000)
	var badge_journeys := ["garden", "house", "garden"]
	var badge_figs: Array = []
	for i in 3:
		var rider := Main.Cargo.new()
		rider.character_kind = "person"
		_world._cargo_layer.add_child(rider)
		_world._cargo.append(rider)
		rider.place(_world._cargo_layer, _world._cargo_layer.to_local(badge_base + Vector2(i * 40, 0)), false)
		rider.set_wish("bus1")
		rider.journey_wish = badge_journeys[i]
		badge_figs.append(rider)
		added.append(rider)
	# A vertical pair with different wishes: representatives lean sideways.
	var vert_base := base + Vector2(-1000, 1200)
	var vert: Array = []
	for i in 2:
		var stander := Main.Cargo.new()
		stander.character_kind = "person"
		_world._cargo_layer.add_child(stander)
		_world._cargo.append(stander)
		stander.place(_world._cargo_layer, _world._cargo_layer.to_local(vert_base + Vector2(0, i * 40)), false)
		stander.set_wish("house" if i == 0 else "garden")
		vert.append(stander)
		added.append(stander)
	for round_no in 2:
		var items: Array = _world._cargo.duplicate()
		var snap_pos: Array = []
		var snap_wish: Array = []
		var snap_badge: Array = []
		var snap_active: Array = []
		var snap_before: Array = []
		var snap_ids: Array = []
		for it in items:
			var valid := is_instance_valid(it)
			snap_ids.append(it.get_instance_id() if valid else 0)
			snap_pos.append(it.global_position if valid else Vector2.ZERO)
			snap_wish.append(String(it.wish) if valid else "")
			snap_badge.append(it.wish_badge() if valid else "")
			snap_active.append(valid and not it.wish.is_empty() and it.visible and not it.inside())
			snap_before.append([it.wish_compact, it.wish_side, it.wish_neighbor_id] if valid else [false, "", 0])
		var before_pairs: Dictionary = _world._wish_near_pairs.duplicate()
		var exp_hidden: Array = []
		var exp_compact: Array = []
		var exp_side: Array = []
		var exp_neighbor: Array = []
		for k in items.size():
			exp_hidden.append(false)
			exp_compact.append(false)
			exp_side.append("")
			exp_neighbor.append(0)
		var neighbors := {}
		var active_idx: Array = []
		for k in items.size():
			if snap_active[k]:
				active_idx.append(k)
				neighbors[k] = []
		var exp_pairs := {}
		for ii in active_idx.size():
			for jj in range(ii + 1, active_idx.size()):
				var a_idx: int = active_idx[ii]
				var b_idx: int = active_idx[jj]
				var pair_ids := [snap_ids[a_idx], snap_ids[b_idx]]
				pair_ids.sort()
				var key := "%s:%s" % pair_ids
				var limit := 108.0 if before_pairs.has(key) else 86.0
				if snap_pos[a_idx].distance_squared_to(snap_pos[b_idx]) < limit * limit:
					exp_pairs[key] = true
					neighbors[a_idx].append(b_idx)
					neighbors[b_idx].append(a_idx)
		var visited := {}
		for root in active_idx:
			if visited.has(root): continue
			var pending := [root]
			visited[root] = true
			while not pending.is_empty():
				var current: int = pending.pop_back()
				for other in neighbors[current]:
					if visited.has(other) or snap_wish[other] != snap_wish[root] or snap_badge[other] != snap_badge[root]: continue
					visited[other] = true
					exp_hidden[other] = true
					pending.append(other)
		for root in active_idx:
			if exp_hidden[root]: continue
			var nearest := -1
			var nearest_sq := INF
			for other in neighbors[root]:
				if exp_hidden[other]: continue
				var distance: float = snap_pos[root].distance_squared_to(snap_pos[other])
				if distance < nearest_sq:
					nearest = other
					nearest_sq = distance
			if nearest < 0: continue
			var delta: Vector2 = snap_pos[nearest] - snap_pos[root]
			var before: Array = snap_before[root]
			var same_neighbor: bool = int(before[2]) == int(snap_ids[nearest])
			var horizontal := absf(delta.x) >= absf(delta.y)
			if same_neighbor and bool(before[0]):
				horizontal = absf(delta.y) <= 1.3 * absf(delta.x)
			elif same_neighbor and not String(before[1]).is_empty():
				horizontal = absf(delta.x) > 1.3 * absf(delta.y)
			if horizontal:
				exp_side[root] = ""
				exp_compact[root] = true
			else:
				exp_side[root] = String(before[1]) if same_neighbor and not String(before[1]).is_empty() else ("l" if delta.y > 0 else "r")
				exp_compact[root] = false
			exp_neighbor[root] = int(snap_ids[nearest])
		_world._refresh_wish_crowding()
		var fields_ok := _world._wish_near_pairs == exp_pairs
		var mismatch := ""
		for k in items.size():
			var it = items[k]
			if not is_instance_valid(it): continue
			if it.wish_hidden != exp_hidden[k] or it.wish_compact != exp_compact[k] or it.wish_side != exp_side[k] or it.wish_neighbor_id != exp_neighbor[k]:
				fields_ok = false
				mismatch = " item %d id=%s got hidden=%s compact=%s side=%s neighbor=%s want hidden=%s compact=%s side=%s neighbor=%s" % [k, snap_ids[k], it.wish_hidden, it.wish_compact, it.wish_side, it.wish_neighbor_id, exp_hidden[k], exp_compact[k], exp_side[k], exp_neighbor[k]]
				break
		_check(fields_ok, "Crowding matches the reference oracle in pass %d%s" % [round_no + 1, mismatch])
		if round_no == 0:
			# Real moves between passes: 86 entry (1 joins 0), beyond-108 exit
			# (2 leaves 1's band), and a horizontal-to-vertical swing past the
			# 1.3 directional hysteresis (6 under 4). Pass 2 snapshots all of it.
			added[1].place(_world._cargo_layer, _world._cargo_layer.to_local(spot + Vector2(50, 0)), false)
			added[2].place(_world._cargo_layer, _world._cargo_layer.to_local(spot + Vector2(170, 0)), false)
			added[6].place(_world._cargo_layer, _world._cargo_layer.to_local(center + Vector2(0, 40)), false)
	_check(not chain[0].wish_hidden and chain[1].wish_hidden and chain[2].wish_hidden, "A three-chain hides both followers behind the first figure")
	_check(not badge_figs[0].wish_hidden and not badge_figs[1].wish_hidden and badge_figs[2].wish_hidden, "Close bus1 figures hide only behind an equal journey badge")
	_check(vert[0].wish_side == "l" and vert[1].wish_side == "r" and not vert[0].wish_compact and not vert[1].wish_compact, "A vertical pair leans sideways in opposite directions")
	for fig in added:
		_world._cargo.erase(fig)
		fig.queue_free()
	_world._refresh_wish_crowding()


func _sync_cache_checks(view: ViewMode) -> void:
	var world_view = view.view
	var car = _world._cars[0]
	var rider = car.seats[0].load_item
	_check(rider != null, "3D sync fixture seats one passenger in a car")
	if rider == null: return
	world_view.sync()
	var car_model: Node3D = world_view.models.get(car.get_instance_id())
	var rider_model: Node3D = world_view.payloads.get(rider.get_instance_id())
	_check(car_model != null and rider_model != null, "The 3D view projects the car and its seated passenger")
	if car_model == null or rider_model == null: return
	var car_before: Transform3D = car_model.transform
	var rider_before: Transform3D = rider_model.transform
	for i in 3: world_view.sync()
	_check(car_model.transform == car_before and rider_model.transform == rider_before, "Repeated sync at rest keeps vehicle and passenger transforms")
	car.position += Vector2(12, 0)
	car.rotation += 0.05
	world_view.sync()
	_check(car_model.transform != car_before and rider_model.transform != rider_before, "A moved car and its seated passenger reach the 3D view")
	var glass: MeshInstance3D = car_model.get_meta("glass")
	glass.visible = false
	world_view.sync()
	_check(not rider_model.visible, "A hidden car window hides its passenger")
	for i in 2: world_view.sync()
	glass.visible = true
	world_view.sync()
	_check(rider_model.visible, "A restored car window shows its passenger after idle frames")
	# A wish bubble appears, fades while walking and clears again; idle frames
	# in between must not freeze the last state.
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	walker.person_color = Main.TRAIN_COLORS[0]
	_world._cargo_layer.add_child(walker)
	_world._cargo.append(walker)
	walker.position = Vector2(330, 680)
	walker.set_wish("house")
	walker.walk_to(Vector2(430, 680), 10.0)
	world_view.sync()
	var walker_model: Node3D = world_view.payloads.get(walker.get_instance_id())
	_check(walker_model != null and is_equal_approx(_bubble_transparency(walker_model), WorldView.WISH_WALK_TRANSPARENCY), "A walking figure has a faded wish bubble")
	for i in 2: world_view.sync()
	walker.place(_world._cargo_layer, walker.position, false)
	world_view.sync()
	_check(is_equal_approx(_bubble_transparency(walker_model), 0.0), "A figure that stopped walking gets a full wish bubble after idle frames")
	for i in 2: world_view.sync()
	walker.walk_to(Vector2(330, 680), 10.0)
	world_view.sync()
	_check(is_equal_approx(_bubble_transparency(walker_model), WorldView.WISH_WALK_TRANSPARENCY), "Walking again fades the same bubble after idle frames")
	walker.place(_world._cargo_layer, walker.position, false)
	world_view.sync()
	var bubble_sprite: Sprite3D = null
	for child in walker_model.get_children():
		if child.get_meta("wish_bubble", false) and child is Sprite3D:
			bubble_sprite = child
	_check(bubble_sprite != null and bubble_sprite.billboard == BaseMaterial3D.BILLBOARD_ENABLED and bubble_sprite.region_enabled, "3D wish bubble is a camera-facing billboard sprite from the shared atlas")
	walker.set_wish("bus1")
	walker.journey_wish = "garden"
	world_view.sync()
	var badged_model: Node3D = world_view.payloads.get(walker.get_instance_id())
	_check(walker.wish_spec() == "bus1>garden" and world_view._wish_slots.has("bus1>garden") and badged_model != null, "A transit wish with a final destination gets its own badged billboard slot")
	walker.wish_compact = true
	world_view.sync()
	_check(walker.wish_spec() == "bus1>garden|c" and world_view._wish_slots.has("bus1>garden|c"), "Crowded figures switch to the compact vertical billboard slot")
	var neighbor := Main.Cargo.new()
	neighbor.character_kind = "person"
	_world._cargo_layer.add_child(neighbor)
	_world._cargo.append(neighbor)
	neighbor.position = walker.position + Vector2(0, 20)
	neighbor.set_wish("bus1")
	neighbor.journey_wish = "garden"
	_world._refresh_wish_crowding()
	world_view.sync()
	var neighbor_model: Node3D = world_view.payloads.get(neighbor.get_instance_id())
	_check(not walker.wish_hidden and neighbor.wish_hidden and neighbor.wish == "bus1" and neighbor.wish_spec().is_empty() and _bubble_transparency(neighbor_model) < 0.0, "Equal nearby wishes share one bubble without changing the wish or creating a 3D billboard")
	neighbor.position = walker.position + Vector2(0, 100)
	_world._refresh_wish_crowding()
	_check(neighbor.wish_hidden, "Equal wish grouping remains stable within the exit distance")
	neighbor.position = walker.position + Vector2(0, 109)
	_world._refresh_wish_crowding()
	_check(not neighbor.wish_hidden, "Equal wishes separate beyond the exit distance")
	neighbor.position = walker.position + Vector2(0, 100)
	_world._refresh_wish_crowding()
	_check(not neighbor.wish_hidden, "Equal wishes stay separate outside the entry distance")
	neighbor.set_wish("house")
	neighbor.position = walker.position + Vector2(30, 0)
	_world._refresh_wish_crowding()
	_check(walker.wish_spec().ends_with("|c") and neighbor.wish_spec().ends_with("|c"), "Different wishes side by side use compact clouds")
	neighbor.position = walker.position + Vector2(0, 20)
	_world._refresh_wish_crowding()
	world_view.sync()
	var left_spec := walker.wish_spec()
	var right_spec := neighbor.wish_spec()
	var slot_count: int = world_view._wish_slots.size()
	_check(left_spec.ends_with("|l") and right_spec.ends_with("|r") and world_view._wish_slot(left_spec) == world_view._wish_slot("bus1>garden|r") and world_view._wish_slot(right_spec) == world_view._wish_slot("house|l") and world_view._wish_slots.size() == slot_count, "Both leaning directions reuse one dotless atlas slot per wish")
	var left_model: Node3D = world_view.payloads.get(walker.get_instance_id())
	var right_model: Node3D = world_view.payloads.get(neighbor.get_instance_id())
	var left_offset := 0.0
	var right_offset := 0.0
	for child in left_model.get_children():
		if child.get_meta("wish_bubble", false) and not child.get_meta("wish_dots", false) and child is Sprite3D: left_offset = child.offset.x
	for child in right_model.get_children():
		if child.get_meta("wish_bubble", false) and not child.get_meta("wish_dots", false) and child is Sprite3D: right_offset = child.offset.x
	_check(left_offset < 0.0 and right_offset > 0.0 and WorldView.WISH_ATLAS_W == 216, "Leaning billboards move in opposite directions with the original atlas width")
	var left_dots: Sprite3D = null
	var right_dots: Sprite3D = null
	for child in left_model.get_children():
		if child.get_meta("wish_dots", false): left_dots = child
	for child in right_model.get_children():
		if child.get_meta("wish_dots", false): right_dots = child
	_check(left_dots != null and right_dots != null and left_dots.flip_h and not right_dots.flip_h and left_dots.offset.x == 0.0 and right_dots.offset.x == 0.0 and left_dots.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "Separate thought dots remain anchored over each head and point to the correct side")
	walker.walk_to(walker.position + Vector2(100, 0), 10.0)
	world_view.sync()
	_check(is_equal_approx(left_dots.transparency, WorldView.WISH_WALK_TRANSPARENCY) and is_equal_approx(_bubble_transparency(left_model), left_dots.transparency), "Walking fades the separate thought dots with their cloud")
	walker.place(_world._cargo_layer, walker.position, false)

	neighbor.position = walker.position + Vector2(24, 20)
	_world._refresh_wish_crowding()
	_check(walker.wish_side == "l" and neighbor.wish_side == "r", "Sideways layout stays stable within the directional hysteresis band")
	neighbor.position = walker.position + Vector2(27, 20)
	_world._refresh_wish_crowding()
	_check(walker.wish_compact and neighbor.wish_compact, "A clearly horizontal neighbor selects compact layout")
	neighbor.position = walker.position + Vector2(20, 24)
	_world._refresh_wish_crowding()
	_check(walker.wish_compact and neighbor.wish_compact, "Compact layout stays stable within the directional hysteresis band")
	neighbor.position = walker.position + Vector2(20, 27)
	_world._refresh_wish_crowding()
	_check(walker.wish_side == "l" and neighbor.wish_side == "r", "A clearly vertical neighbor selects sideways layout")
	neighbor.position = walker.position + Vector2(0, -20)
	_world._refresh_wish_crowding()
	_check(walker.wish_side == "l" and neighbor.wish_side == "r", "The same neighbor keeps the chosen sides across a vertical crossing")
	_world._cargo.erase(neighbor)
	neighbor.queue_free()
	walker.wish_side = ""
	walker.wish_compact = false
	walker.journey_wish = ""
	walker.set_wish("")
	world_view.sync()
	_crowding_parity_checks()
	var train = _world._trains[0]
	train.set_stopped(true)
	var locomotive = train.cars[0]
	var locomotive_model: Node3D = world_view.models.get(locomotive.get_instance_id())
	var locomotive_before: Transform3D = locomotive_model.transform
	for i in 2: world_view.sync()
	_check(locomotive_model.transform == locomotive_before, "A standing train keeps its 3D transform on idle syncs")
	train._head += 6.0
	train._place_cars()
	world_view.sync()
	_check(locomotive_model.transform != locomotive_before, "A moved locomotive reaches the 3D view after idle syncs")
	# Leave no seated figure behind: a later scenario frees this car.
	car.seats[0].load_item = null
	rider.get_parent().remove_child(rider)
	_world._cargo.erase(rider)
	rider.queue_free()
	world_view.sync()


func _bubble_transparency(model: Node3D) -> float:
	for child in model.get_children():
		if child.get_meta("wish_bubble", false) and child is GeometryInstance3D:
			return child.transparency
	return -1.0


func _overview_focus_checks(view: ViewMode) -> void:
	var map_position: Vector2 = _world._camera.position
	var map_zoom: Vector2 = _world._camera.zoom
	var original_generated: bool = _world._landscape.generated
	var original_cells: Dictionary = _world._landscape.cells.duplicate()
	_world._landscape.generated = true
	_world._landscape.cells[Vector2i(5000, -4000)] = "forest"
	var bounds: Rect2 = _world._scene_bounds(false)
	var snapshot := Main.WorldStore.capture(_world)
	view._focus = Vector3(500, 0, -300)
	view._distance = 7
	view._yaw = 0.73
	var home: Vector2 = _world._toolbar._home.get_global_rect().get_center()
	_touch(9, true, home)
	_touch(9, false, home)
	_check(view.mode == ViewMode.LANDSCAPE and is_equal_approx(view._yaw, 0.73) and Vector2(view._focus.x, view._focus.z).distance_to(bounds.get_center() * ViewMode.View.SCALE) < 0.01, "Native touch on the target centres construction in 3D, retaining yaw and excluding generated distant forest")
	_check(_overview_fits(view, bounds), "Perspective fit includes the ground and roofs outside the toolbar and vehicle selector")
	var fitted: float = view._distance
	_tap(home)
	_check(is_equal_approx(view._distance, fitted), "Repeated target clicks keep a stable overview")
	_check(_world._camera.position == map_position and _world._camera.zoom == map_zoom and Main.WorldStore.capture(_world) == snapshot, "3D focus changes neither the map camera nor the saved construction")
	var original_size := root.size
	root.size = Vector2i(480, 800)
	await process_frame
	await process_frame
	view._yaw = -1.2
	_world._return_to_railway()
	_check(_overview_fits(view, bounds), "A rotated construction also fits a portrait viewport")
	root.size = original_size
	await process_frame
	await process_frame
	_world._landscape.generated = original_generated
	_world._landscape.cells = original_cells
	# The fit may exceed the ordinary gesture limit in a genuinely large world.
	var original_roads: Array = _world._roads.paths.duplicate()
	_world._roads.paths.append(PackedVector2Array([Vector2(-12000, -4000), Vector2(14000, 5000)]))
	_world._return_to_railway()
	_check(view._distance > 150 and _overview_fits(view, _world._scene_bounds(not original_generated)), "A large built world fits beyond the ordinary zoom range and far plane")
	var large_distance: float = view._distance
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, Vector2(640, 380))
	_check(is_equal_approx(view._distance, large_distance / 0.9), "Zooming out after a large fit continues smoothly without snapping to the old limit")
	_world._roads.paths.assign(original_roads)
	_world._return_to_railway()


func _overview_fits(view: ViewMode, bounds: Rect2) -> bool:
	var size := root.get_visible_rect().size
	var top: float = _world._toolbar._home.get_global_rect().end.y
	var bottom: float = view._cab_picker._selector.get_global_rect().position.y
	var free := Rect2(0, top, size.x, bottom - top)
	for x in [bounds.position.x, bounds.end.x]:
		for z in [bounds.position.y, bounds.end.y]:
			for height in [0.0, 4.5]:
				var point := ViewMode.View.point(Vector2(x, z), height)
				if not view.view.camera.is_position_in_frustum(point): return false
				var screen: Vector2 = view.view.camera.unproject_position(point) * size / Vector2(view.viewport.size)
				if not free.has_point(screen): return false
	return true


## Brake lights and blinkers on the shared LOD models the game draws (the boxes
## above are the fallback look): on every level they sit at the rear corners and
## the body's sides, stay lit while the level changes and hide with the model from
## its own cab.
func _lamp_lod_checks() -> void:
	var car = _world._cars[0]
	var bus = _world._cars[1]
	var lod_view := WorldView.new()
	lod_view.model_lod_enabled = true
	_world.add_child(lod_view)
	await lod_view.rebuild(_world.world_state)
	var kept := [car.stopped, bus.stopped]
	for vehicle in [car, bus]:
		vehicle.stopped = false
		vehicle.junction_held = true
		vehicle.signal_side = -1 if vehicle == car else 1
	_world._traffic._sim_time = 0.0
	lod_view.sync()
	var placed := true
	var lit := true
	var levels := true
	for vehicle in [car, bus]:
		var model: Node3D = lod_view.models[vehicle.get_instance_id()]
		var lamps: Node3D = model.get_meta("lamps")
		var part: MeshInstance3D = model.get_child(0)
		for lod in 3:
			lod_view.camera.position = model.position + Vector3(0, 0.6, ([2.5, 7.0, 60.0] if vehicle == bus else [2.0, 4.5, 40.0])[lod])
			lod_view.camera.look_at(model.position + Vector3(0, 0.2, 0))
			lod_view.model_lod.update(720, true)
			levels = levels and model.get_meta("lod_level") == lod
			var body: AABB = part.transform * part.mesh.get_aabb()
			for lamp in lamps.get_child(0).get_children():
				var size: Vector3 = lamp.mesh.size
				placed = placed and absf(lamp.position.x - body.position.x) < 0.04 and absf(lamp.position.z) + size.z * 0.5 <= body.end.z + 0.01 and absf(lamp.position.z) > size.z * 0.5 and lamp.position.y > body.position.y and lamp.position.y < body.end.y
			var side: Node3D = lamps.get_child(1 if vehicle == car else 2)
			for lamp in side.get_children():
				placed = placed and absf(absf(lamp.position.x) - body.end.x) < 0.06 and absf(absf(lamp.position.z) - body.end.z) < 0.08 and signf(lamp.position.z) == (-1.0 if vehicle == car else 1.0)
			lit = lit and lamps.get_children().map(func(group): return group.visible) == ([true, true, false] if vehicle == car else [true, false, true])
	_check(model_lod_ok(lod_view, [car, bus]) and levels, "Cars and buses use the shared LOD models, checked at levels 0, 1 and 2")
	_check(placed, "On the LOD models the brake lamps sit at the rear corners and the blinkers on the turning side, at every level")
	_check(lit, "The lamps of the LOD models stay lit while the level changes")
	lod_view.set_cab_subject(car.get_instance_id())
	var hidden: bool = (lod_view.models[car.get_instance_id()].get_meta("lamps").get_child(0).get_children() + lod_view.models[car.get_instance_id()].get_meta("lamps").get_child(1).get_children()).all(func(lamp): return lamp.layers == 2)
	var others: bool = lod_view.models[bus.get_instance_id()].get_meta("lamps").get_child(0).get_children().all(func(lamp): return lamp.layers == 1)
	lod_view.set_cab_subject(0)
	_check(hidden and others, "The lamps hide with the model from its own cab, other vehicles keep theirs")
	for i in 2:
		[car, bus][i].junction_held = false
		[car, bus][i].signal_side = 0
		[car, bus][i].stopped = kept[i]
	lod_view.queue_free()
	await process_frame


func model_lod_ok(lod_view, vehicles: Array) -> bool:
	return vehicles.all(func(vehicle): return lod_view.models[vehicle.get_instance_id()].has_meta("lod_level"))


func _vehicle_drive_checks(view: ViewMode) -> void:
	var picker = view._cab_picker
	var train = _world._trains[0]
	var head: int = train.cars[0].get_instance_id()
	var car = _world._cars[0]
	var bus = _world._cars[1]
	train.set_stopped(true)
	view.set_mode(ViewMode.CAB, head)
	var direction: float = train._dir
	var target: Vector2 = picker._drive.get_global_rect().get_center()
	_check(picker.has_drive() and picker._drive.icon_name == "play", "A parked train exposes the triangle action in its cab")
	_check(not picker._selector.get_global_rect().intersects(picker._drive.get_global_rect()) and not picker._drive.get_global_rect().intersects(view._look_reset.get_global_rect()), "Vehicle picture, drive button and forward view occupy separate targets")
	_touch(12, true, target)
	_touch(12, false, target)
	_check(not train.stopped and train._dir == direction and picker._drive.icon_name == "stop", "Touch starts the selected train in its existing direction and exposes the square")
	var before_head: float = train._head
	train._process(0.2)
	_check(not is_equal_approx(train._head, before_head), "The started train really moves in the shared simulation")
	_tap(target)
	before_head = train._head
	train._process(0.2)
	_check(train.stopped and is_equal_approx(train._head, before_head) and _world.world_state.read_train(train.get_instance_id()).stopped, "The square stops the train in the shared state without stopping the world")
	view.set_mode(ViewMode.LANDSCAPE)
	_tap(picker._drive.get_global_rect().get_center())
	_check(not train.stopped and view.mode == ViewMode.LANDSCAPE, "The same drive control works in the overview without entering a cab")
	for vehicle in [car, bus]:
		var id: int = vehicle.get_instance_id()
		vehicle.stopped = true
		view.set_mode(ViewMode.CAB, id)
		_touch(13, true, picker._drive.get_global_rect().get_center())
		_touch(13, false, picker._drive.get_global_rect().get_center())
		_check(not vehicle.stopped and picker._drive.icon_name == "stop" and view.subject_id == id, "The triangle starts the selected %s" % vehicle.kind)
		_tap(picker._drive.get_global_rect().get_center())
		_check(vehicle.stopped and not train.stopped and not _world.simulation_paused, "The square parks only the selected %s" % vehicle.kind)
	bus.stopped = false
	bus.dwell_remaining = 3.0
	view._process(0)
	_check(picker._drive.icon_name == "play", "A bus waiting at its stop offers departure")
	_tap(picker._drive.get_global_rect().get_center())
	_check(not bus.stopped and bus.dwell_remaining == 0 and bus.waiting_stop == null, "Bus departure uses the shared command and clears its station wait")
	# A car held at a junction lights its brake lamps and the blinker of its turn;
	# lamps of every vehicle share the same two materials and only change visibility.
	for vehicle in [car, bus]:
		vehicle.stopped = false
		vehicle.junction_held = true
		vehicle.signal_side = -1 if vehicle == car else 1
	_world._traffic._sim_time = 0.0
	view.view.sync()
	var car_lamps: Node3D = view.view.models[car.get_instance_id()].get_meta("lamps")
	var bus_lamps: Node3D = view.view.models[bus.get_instance_id()].get_meta("lamps")
	var lit := func(lamps: Node3D): return lamps.get_children().map(func(group): return group.visible)
	var shared: bool = car_lamps.get_child(0).get_child(0).material_override == bus_lamps.get_child(0).get_child(0).material_override and car_lamps.get_child(1).get_child(0).material_override == bus_lamps.get_child(2).get_child(0).material_override
	_check(lit.call(car_lamps) == [true, true, false] and lit.call(bus_lamps) == [true, false, true] and shared, "Waiting at a junction lights the brake lamps and the blinker of the turn, from shared materials")
	_world._traffic._sim_time = car.BLINK_PERIOD * 0.8
	view.view.sync()
	_check(lit.call(car_lamps) == [true, false, false], "The blinker blinks while the brake lamps stay lit")
	for vehicle in [car, bus]:
		vehicle.junction_held = false
		vehicle.signal_side = 0
	view.view.sync()
	_check(lit.call(car_lamps) == [car.braking(), false, false] and lit.call(bus_lamps) == [bus.braking(), false, false], "Lamps go out when the car no longer waits at the junction")
	car.stopped = false
	car.waiting = true
	car.speed = 0
	view.set_mode(ViewMode.CAB, car.get_instance_id())
	_check(picker._drive.icon_name == "stop", "A car blocked by traffic still offers a manual stop, not forced departure")
	_tap(picker._drive.get_global_rect().get_center())
	_check(car.stopped and car.waiting, "Manual stop does not clear traffic's waiting decision")
	car.waiting = false
	# Snapshot the requested action, not a toggle of the state at release time.
	target = picker._drive.get_global_rect().get_center()
	_touch(14, true, target)
	car.stopped = false
	view._process(0)
	_touch(14, false, target)
	_check(not car.stopped, "A captured departure never becomes a stop when state changes under the finger")
	car.stopped = true
	view._process(0)
	var look: float = view._look_yaw
	_touch(14, true, target)
	_drag(14, target + Vector2(30, 0), Vector2(30, 0))
	_touch(14, false, target + Vector2(30, 0))
	_check(car.stopped and view._look_yaw == look, "Dragging away cancels the drive action without steering behind the button")
	_touch(14, true, target)
	_touch(15, true, Vector2(10, 220))
	_touch(15, false, Vector2(10, 220))
	_touch(14, false, target)
	_check(car.stopped, "A second finger anywhere cancels a held drive action")
	_world.set_simulation_paused(true)
	_touch(14, true, target)
	_touch(14, false, target)
	_check(not _world.simulation_paused and car.stopped, "The first paused touch only resumes the game, never the vehicle")
	bus.stopped = true
	_touch(14, true, target)
	view.set_mode(ViewMode.CAB, bus.get_instance_id())
	_touch(14, false, picker._drive.get_global_rect().get_center())
	_check(car.stopped and bus.stopped, "Changing the selected cab cancels the old vehicle's held action")
	view.set_mode(ViewMode.CAB, car.get_instance_id())
	target = picker._drive.get_global_rect().get_center()
	_touch(14, true, target)
	_world._cars.erase(car)
	_touch(14, false, target)
	_check(car.stopped and not picker.has_drive(), "A removed vehicle cannot receive a stale drive request")
	_world._cars.insert(0, car)
	train.set_stopped(false)
	view.set_mode(ViewMode.CAB, head)
	await process_frame


func _chase_and_turn_checks(view: ViewMode) -> void:
	var train = _world._trains[0]
	var id: int = train.cars[0].get_instance_id()
	view.set_mode(ViewMode.CAB, id)
	await process_frame
	await process_frame
	_check(view._chase_button.is_visible_in_tree() and view._turn_button.is_visible_in_tree() and not view._turn_button.get_global_rect().intersects(view._chase_button.get_global_rect()) and not view._chase_button.get_global_rect().intersects(view._look_reset.get_global_rect()), "Cab bar shows separate turn, camera and look-reset buttons")
	_check(not _world.chase_camera and view._chase_button.icon_name == "view_chase", "The camera button first leads behind the vehicle")
	_tap(view._chase_button.get_global_rect().get_center())
	view._process(0.3)
	var frame: Transform3D = view.view.pose_frame(view.current_vehicle())
	_check(_world.chase_camera and view._chase_button.icon_name == "view_cab" and view.view.camera.position.distance_to(frame.origin) > 2.0, "Third person puts the camera behind the vehicle")
	_check(view.view.models.has(id) and view.view.models[id].get_children().all(func(part): return not part is VisualInstance3D or part.layers == 1), "The own vehicle is visible from behind")
	_chase_bridge_checks(view)
	var direction: float = train._dir
	_tap(view._turn_button.get_global_rect().get_center())
	_check(train._dir == -direction and train._speed == 0.0, "The turn button reverses the train")
	_tap(view._chase_button.get_global_rect().get_center())
	view._process(0.3)
	_check(not _world.chase_camera and view.view.camera.position.distance_to(view.view.pose_frame(view.current_vehicle()).origin) < 2.0, "The camera button returns to the cab")


func _chase_bridge_checks(view: ViewMode) -> void:
	var train = _world._trains[0]
	var motion: Dictionary = train.capture_motion()
	var infrastructure = view.view.infrastructure
	var saved_spans: Dictionary = infrastructure.rail_spans
	var saved_profiles: Dictionary = infrastructure._profiles
	var track_id: int = train.track.get_instance_id()
	var length: float = train.track.length()
	# Use the real rail envelope and moving-vehicle poses, without changing the
	# saved world or rebuilding the presentation just to exercise the camera.
	infrastructure.rail_spans = saved_spans.duplicate()
	infrastructure.rail_spans[track_id] = [{"center": length * 0.5, "half": length * 0.08, "height": infrastructure.RAIL_HEIGHT, "ramp": infrastructure.RAIL_RAMP}]
	infrastructure._profiles = saved_profiles.duplicate()
	infrastructure._profiles.erase([true, track_id])
	view.chase_turn_rate = 0.0  # Geometry is checked rigidly; smoothing has its own check below.
	var expected_position := Vector3.ZERO
	var expected_direction := Vector3.ZERO
	var slopes := Vector2i.ZERO
	for facing in [1.0, -1.0]:
		var stable := true
		for fraction in [0.05, 0.2, 0.35, 0.45, 0.5, 0.55, 0.65, 0.8, 0.95]:
			train.restore_parked(length * fraction, facing, facing, train._car_spacing)
			view._snap = fraction == 0.05
			view._update_camera(1.0 / 60)
			var frame: Transform3D = view.view.pose_frame(view.current_vehicle())
			var position: Vector3 = frame.affine_inverse() * view.view.camera.position
			var direction: Vector3 = frame.basis.inverse() * -view.view.camera.basis.z
			if fraction == 0.05 and facing == 1.0:
				expected_position = position
				expected_direction = direction
			stable = stable and position.distance_to(expected_position) < 0.005 and direction.dot(expected_direction) > 0.999
			if frame.basis.x.y > 0.01: slopes.x += 1
			if frame.basis.x.y < -0.01: slopes.y += 1
		_check(stable, "Chase camera keeps its locomotive-relative position and viewing direction across both bridge ramps, facing " + str(facing))
	_check(slopes.x > 0 and slopes.y > 0 and expected_position.x < -2.0 and expected_position.y > 2.5 and expected_direction.x > 0.9, "Bridge camera fixture covers climbing and descending, looking ahead with clearance above following wagons")
	view._look_yaw = 0.6
	view._look_pitch = 0.25
	var orbit_stable := true
	for fraction in [0.05, 0.35, 0.65]:
		train.restore_parked(length * fraction, 1, 1, train._car_spacing)
		view._update_camera(1.0 / 60)
		var frame: Transform3D = view.view.pose_frame(view.current_vehicle())
		var position: Vector3 = frame.affine_inverse() * view.view.camera.position
		var direction: Vector3 = frame.basis.inverse() * -view.view.camera.basis.z
		if fraction == 0.05:
			expected_position = position
			expected_direction = direction
		orbit_stable = orbit_stable and position.distance_to(expected_position) < 0.005 and direction.dot(expected_direction) > 0.999
	_check(orbit_stable and view._look_yaw == 0.6 and view._look_pitch == 0.25, "Looking around remains relative to the locomotive while crossing bridge ramps")
	view._look_yaw = 0.0
	view._look_pitch = 0.0
	# Smoothing: after the vehicle's heading jumps, the view swings round over several frames.
	view.chase_turn_rate = 3.0
	train.restore_parked(length * 0.05, 1, 1, train._car_spacing)
	view._snap = true
	view._update_camera(1.0 / 60)
	var before: Vector3 = -view.view.camera.basis.z
	train.restore_parked(length * 0.05, -1, -1, train._car_spacing)
	view._update_camera(1.0 / 60)
	var first: Vector3 = -view.view.camera.basis.z
	for i in 120: view._update_camera(1.0 / 60)
	var settled: Vector3 = -view.view.camera.basis.z
	var turned: Vector3 = view.view.pose_frame(view.current_vehicle()).basis.x
	_check(first.dot(before) > 0.9 and settled.dot(before) < 0.0 and settled.dot(turned) > 0.9, "The chase camera swings round gradually after the vehicle turns, then settles behind it")
	infrastructure.rail_spans = saved_spans
	infrastructure._profiles = saved_profiles
	train.restore_motion(motion)
	view._snap = true
	view.reset_look()


## Render-only path for the figure camera: three real pictures into a temp folder.
## Windowed captures of the 3D Environment popover: bird's-eye and cab,
## open in Night and in Day, at the `--sky-shot-size=WxH` size. Files land
## next to the base name as `<base>-landscape-night.png` and siblings.
func _env_3d_screenshots(base: String) -> void:
	_world = await TestSupport.fresh_world(self, _world)
	var Action = Main.Toolbar.Action
	_world._roads.replace([PackedVector2Array([Vector2(70, 620), Vector2(1210, 620)])])
	_world._select_tool(Action.TRACK)
	var loop := PackedVector2Array()
	for i in 33: loop.append(Vector2(640, 360) + Vector2.from_angle(TAU * i / 32) * Vector2(360, 190))
	_stroke(loop)
	_world._select_tool(Action.TRAIN)
	_tap(Vector2(1000, 360))
	var size := Vector2i(2400, 1080)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sky-shot-size="):
			var parts := arg.trim_prefix("--sky-shot-size=").split("x")
			size = Vector2i(parts[0].to_int(), parts[1].to_int())
	root.size = size
	await process_frame
	await process_frame
	_world._toolbar.activate(Action.VIEW_3D)
	await _settle()
	var view: ViewMode = _world.view_mode
	view.set_mode(ViewMode.LANDSCAPE)
	await _settle()
	_world._set_day_phase("night")
	for i in 3: await process_frame
	_tap(view._env_button.get_global_rect().get_center())
	for i in 3: await process_frame
	_check(view._env_open and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(view._env_panel.get_global_rect()), "3D Environment popover fits %s" % str(size))
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-landscape-night.png"))
	_tap(view._env_phase_buttons[Action.DAY].get_global_rect().get_center())
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-landscape-day.png"))
	view._cab_button.pressed.emit()
	await _settle()
	_check(view.mode == ViewMode.CAB and view._env_button.visible, "3D screenshot cab entered")
	_tap(view._env_button.get_global_rect().get_center())
	for i in 3: await process_frame
	_tap(view._env_phase_buttons[Action.NIGHT].get_global_rect().get_center())
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-cab-night.png"))
	_tap(view._env_phase_buttons[Action.DAY].get_global_rect().get_center())
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-cab-day.png"))


func _figure_render_only(output: String) -> void:
	_world = await TestSupport.fresh_world(self, _world)
	var Action = Main.Toolbar.Action
	_world._roads.replace([PackedVector2Array([Vector2(70, 620), Vector2(1210, 620)])])
	_world._select_tool(Action.CAR)
	_world._place_car(Vector2(430, 633))
	_world._select_tool(Action.BUS)
	_world._place_car(Vector2(900, 607))
	_world._select_tool(Action.TRACK)
	var loop := PackedVector2Array()
	for i in 33: loop.append(Vector2(640, 360) + Vector2.from_angle(TAU * i / 32) * Vector2(360, 190))
	_stroke(loop)
	_world._select_tool(Action.TRAIN)
	_tap(Vector2(1000, 360))
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	walker.person_color = Color("648fc0")
	_world._cargo_layer.add_child(walker)
	_world._cargo.append(walker)
	walker.position = Vector2(700, 680)
	walker.set_wish("house")
	var cat := Main.Cargo.new()
	cat.character_kind = "cat"
	_world._cargo_layer.add_child(cat)
	_world._cargo.append(cat)
	cat.position = Vector2(620, 680)
	var bus = _world._cars.filter(func(car): return car.kind == "bus")[0]
	bus.stopped = true
	var rider := Main.Cargo.new()
	rider.character_kind = "person"
	rider.person_color = Color("c06464")
	_world._cargo_layer.add_child(rider)
	rider.place(bus.seats[0], Vector2.ZERO, false)
	bus.seats[0].load_item = rider
	_world._cargo.append(rider)
	_world._toolbar.activate(Action.VIEW_3D)
	await _settle()
	var view: ViewMode = _world.view_mode
	view.view.model_lod_enabled = true
	view.view.sync()
	_check(view.view.model_lod_enabled, "The figure camera render uses the real LOD models")
	DirAccess.make_dir_recursive_absolute(output)
	_world.set_chase_camera(true)
	view.set_mode(ViewMode.CAB, walker.get_instance_id())
	view._snap = true
	view._update_camera(0)
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join("figure-camera-third.png")) == OK, "Saved the third-person figure render")
	_world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, walker.get_instance_id())
	view._snap = true
	view._update_camera(0)
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join("figure-camera-first.png")) == OK, "Saved the first-person figure render")
	view.set_mode(ViewMode.LANDSCAPE)
	view._refresh_cab_picker()
	view._cab_picker.open()
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join("figure-camera-picker.png")) == OK, "Saved the vehicle and figure picker render")
	_world.set_chase_camera(true)
	print("Figure camera renders: ", output)


func _figure_camera_checks(view: ViewMode) -> void:
	var world = _world
	world.set_simulation_paused(false)
	view.set_mode(ViewMode.LANDSCAPE)
	world.set_chase_camera(false)

	# Three figures: a standing person, a cat and a passenger riding the bus.
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	walker.person_color = Color("648fc0")
	world._cargo_layer.add_child(walker)
	world._cargo.append(walker)
	walker.position = Vector2(760, 700)
	walker.set_wish("house")
	var cat := Main.Cargo.new()
	cat.character_kind = "cat"
	world._cargo_layer.add_child(cat)
	world._cargo.append(cat)
	cat.position = Vector2(700, 700)
	var bus = world._cars.filter(func(car): return car.kind == "bus")[0]
	bus.stopped = true
	var seat = bus.seats.filter(func(candidate): return candidate.load_item == null)[0]
	var rider := Main.Cargo.new()
	rider.character_kind = "person"
	rider.person_color = Color("c06464")
	world._cargo_layer.add_child(rider)
	rider.place(seat, Vector2.ZERO, false)
	seat.load_item = rider
	world._cargo.append(rider)
	var wagon = null
	for car in world._trains[0].cars:
		if car.load_item == null: wagon = car
	_check(wagon != null, "The fixture has an empty wagon for a riding figure")
	if wagon == null:
		wagon = world._trains[0].cars[-1]
	var train_rider := Main.Cargo.new()
	train_rider.character_kind = "rabbit"
	world._cargo_layer.add_child(train_rider)
	train_rider.place(wagon, Vector2.ZERO, false)
	wagon.load_item = train_rider
	world._cargo.append(train_rider)
	view.view.sync()
	view._refresh_cab_picker()
	var walker_id := walker.get_instance_id()
	var cat_id := cat.get_instance_id()
	var rider_id := rider.get_instance_id()
	var train_rider_id := train_rider.get_instance_id()

	# The picker lists figures after vehicles and boats, with a portrait and the current preview.
	var order: Array = view._cab_picker._buttons.keys()
	var last_vehicle := -1
	var first_figure := order.size()
	for i in order.size():
		var kind: String = view._cab_picker._buttons[order[i]].vehicle_kind
		if kind in ViewMode.VEHICLE_KINDS: last_vehicle = i
		elif first_figure == order.size(): first_figure = i
	var picker_ok: bool = view._cab_picker._buttons.has(walker_id) and view._cab_picker._buttons.has(cat_id) and view._cab_picker._buttons.has(rider_id)
	picker_ok = picker_ok and view._cab_picker._buttons[walker_id].is_figure and view._cab_picker._buttons[walker_id].tooltip_text == "Postavička"
	picker_ok = picker_ok and view._cab_picker._buttons[cat_id].is_figure and view._cab_picker._buttons[cat_id].tooltip_text == "Kočka"
	picker_ok = picker_ok and view._cab_picker._buttons[rider_id].is_figure
	_check(picker_ok and first_figure > last_vehicle and view._cab_picker._buttons[walker_id].vehicle_color == walker.person_color, "Picker offers standing and riding figures after the vehicles, with portraits and names")
	view._select_cab(walker_id)
	_check(view.mode == ViewMode.CAB and view.subject_id == walker_id and view._cab_picker._selector.vehicle_kind == "person" and view._cab_picker._selector.is_figure, "The chosen figure is previewed as its portrait")
	view.set_mode(ViewMode.LANDSCAPE)
	view.figure_move.select(walker_id)
	view._cab_button.pressed.emit()
	_check(view.mode == ViewMode.CAB and view.subject_id == walker_id and view.figure_move.selected == 0, "The bottom button follows the figure picked in the landscape")
	view.set_mode(ViewMode.LANDSCAPE)

	# A tap on the figure still picks it for moving; the same selection opens its camera.
	view._focus = ViewMode.View.point(walker.position)
	view._distance = 8.0
	view._yaw = 0.0
	view._snap = true
	view._update_camera(0)
	view.view.sync()
	var model: Node3D = view.view.payloads.get(walker_id)
	var at: Vector2 = view.view.camera.unproject_position(model.global_position + Vector3(0, 0.3, 0))
	view._pick_cab(view.container.position + at * view.container.scale)
	_check(view.mode == ViewMode.LANDSCAPE and view.figure_move.selected == walker_id, "A tap in the landscape still picks the figure for moving")
	view._cab_button.pressed.emit()
	_check(view.mode == ViewMode.CAB and view.subject_id == walker_id, "The picked figure can then be followed from the bottom button")

	# Third person: close and low behind the figure, looking at it, with smooth look-around.
	world.set_chase_camera(true)
	view.set_mode(ViewMode.CAB, walker_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(walker_id))
	var pose = view.view.pose_for(walker_id)
	var frame: Transform3D = view.view.figure_frame(pose)
	var camera_position: Vector3 = view.view.camera.position
	var behind: Vector3 = camera_position - frame.origin
	_check(_finite_transform(view.view.camera.transform) and behind.y > 0.5 and behind.y < 1.0 and Vector3(behind.x, 0, behind.z).length() > 1.2 and Vector3(behind.x, 0, behind.z).length() < 1.7 and behind.dot(frame.basis.x) < -1.0, "Third person stands close, low and behind the figure")
	_check(view.view.camera.is_position_in_frustum(frame.origin + Vector3.UP * ViewMode.FIGURE_CHASE_AIM_HEIGHT), "The figure stays in the third-person picture")
	var look_yaw: float = view._look_yaw
	view._turn(Vector2(60, 0))
	_check(view._look_yaw != look_yaw and view.view.camera.position != camera_position, "Dragging behind a figure looks around it")
	view.reset_look()
	view._snap = true
	view._update_camera(0, view.view.pose_for(walker_id))
	_check(is_zero_approx(view._look_yaw) and is_zero_approx(view._look_pitch), "The look reset returns behind the figure")
	view._refresh_cab_picker()
	_check(view._chase_button.visible and view._look_reset.visible and not view._turn_button.visible and not view._slower_button.visible and not view._faster_button.visible and not view._auto_button.visible and not view._cab_picker.has_drive(), "A figure keeps the camera and look-reset buttons and hides the driving controls")
	_check(view._chase_button.tooltip_text == "Pohled postavičky", "The camera button leads from behind the figure to its eyes")

	# First person: eyes at the kind's height, own visuals and thought bubble hidden.
	world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, walker_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(walker_id))
	pose = view.view.pose_for(walker_id)
	frame = view.view.figure_frame(pose)
	var eye: Vector3 = frame.origin + Vector3.UP * 0.46
	_check(_finite_transform(view.view.camera.transform) and view.view.camera.position.distance_to(eye) < 0.001, "First person sits at a person's eye height")
	_check((-view.view.camera.basis.z).dot(frame.basis.x) > 0.99, "First person looks where the figure faces")
	var visuals: Array = view.view.payloads[walker_id].find_children("*", "VisualInstance3D", true, false)
	_check(not visuals.is_empty() and visuals.all(func(mesh): return mesh.layers == 2), "First person hides every part of the figure")
	var bubble: Sprite3D = null
	for mesh in visuals:
		if mesh.get_meta("wish_bubble", false): bubble = mesh
	_check(bubble != null and bubble.layers == 2 and view.view.payloads[cat_id].find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 1), "The thought bubble hides with the figure; other figures stay drawn")
	world.set_chase_camera(true)
	view._snap = true
	view._update_camera(0, view.view.pose_for(walker_id))
	_check(view.view.payloads[walker_id].find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 1) and bubble.layers == 1, "Third person shows the figure and its bubble again")

	# Kind-specific eyes and a standing figure with NAN heading never leak NAN.
	world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, cat_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(cat_id))
	# Every animal species uses the eye centre of its C model and hides its own body,
	# even after the camera LOD swaps the mesh.
	var eye_friends: Array = [cat]
	for kind in ["rabbit", "dog", "turtle", "deer"]:
		var friend := Main.Cargo.new()
		friend.character_kind = kind
		world._cargo_layer.add_child(friend)
		world._cargo.append(friend)
		friend.position = Vector2(640 + eye_friends.size() * 38, 760)
		eye_friends.append(friend)
	view.view.sync()
	for friend in eye_friends:
		var kind: String = friend.character_kind
		var friend_id: int = friend.get_instance_id()
		var friend_pose = view.view.pose_for(friend_id)
		view.set_mode(ViewMode.CAB, friend_id)
		view._snap = true
		view._update_camera(0, friend_pose)
		var friend_frame: Transform3D = view.view.figure_frame(friend_pose)
		var own: Node3D = view.view.payloads[friend_id]
		_check(view.view.camera.position.distance_to(_model_eye(own, kind)) < 0.001 and (-view.view.camera.basis.z).dot(friend_frame.basis.x) > 0.99,
			"%s camera looks forward from the painted eyes of its C model" % kind)
		if own.has_meta("character_kind"):
			view.view.model_lod.set_character_lod(own, 2)
			_check(own.find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 2),
				"%s hides its own LOD model from the eye camera" % kind)
			view.view.model_lod.set_character_lod(own, 0)
	view.set_mode(ViewMode.CAB, walker_id)
	world.set_chase_camera(false)
	pose = view.view.pose_for(walker_id)
	var nan_heading: bool = is_nan(pose.heading)
	view._snap = true
	view._update_camera(0, pose)
	_check(nan_heading and _finite_transform(view.view.camera.transform) and _finite_transform(view.view.figure_frame(pose)), "A standing figure without a walk heading keeps a finite camera")

	# The step hop animates only the model, never the camera.
	var still_frame: Transform3D = view.view.figure_frame(pose)
	view._snap = true
	view._update_camera(0, pose)
	var still_camera: Transform3D = view.view.camera.transform
	pose.hop = 0.16
	view._snap = true
	view._update_camera(0, pose)
	_check(view.view.figure_frame(pose).is_equal_approx(still_frame) and view.view.camera.transform.is_equal_approx(still_camera), "The tap hop never moves the first-person camera")
	world.set_chase_camera(true)
	view._snap = true
	view._update_camera(0, pose)
	var chase_camera: Transform3D = view.view.camera.transform
	pose.hop = 0.0
	view._snap = true
	view._update_camera(0, pose)
	_check(view.view.camera.transform.is_equal_approx(chase_camera), "The tap hop never shakes the third-person camera")

	# Walking keeps a finite heading and a steady camera; a turn swings smoothly.
	walker.walk_to(walker.position + Vector2(80, 0), 10.0)
	walker._walk_progress = 0.25
	walker._last_bob = Main.Cargo.WALK_BOB
	walker._walk_heading = 0.0
	view.view.sync()
	pose = view.view.pose_for(walker_id)
	view._snap = true
	view._update_camera(0, pose)
	_check(pose.moving and not is_nan(pose.heading) and pose.hop > 0.0 and _finite_transform(view.view.camera.transform), "A walking figure reports its heading and a finite camera")
	var walking_frame: Transform3D = view.view.figure_frame(pose)
	_check(walking_frame.origin.y == still_frame.origin.y, "The walking step does not lift the camera frame")
	view.chase_turn_rate = 3.0
	view._snap = true
	view._update_camera(1.0 / 60.0)
	var before: Vector3 = -view.view.camera.basis.z
	walker._walk_heading = PI * 0.8
	view.view.sync()
	view._update_camera(1.0 / 60.0)
	var first: Vector3 = -view.view.camera.basis.z
	for i in 120: view._update_camera(1.0 / 60.0)
	var settled: Vector3 = -view.view.camera.basis.z
	var turned: Vector3 = view.view.figure_frame(view.view.pose_for(walker_id)).basis.x
	_check(first.dot(before) > 0.9 and settled.dot(before) < 0.0 and settled.dot(turned) > 0.9, "The figure's chase camera swings round gradually, then settles behind it")
	walker.place(world._cargo_layer, walker.position, false)

	# Riding: the frame sits on the real seat and follows the vehicle.
	world.set_chase_camera(true)
	view.set_mode(ViewMode.CAB, rider_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(rider_id))
	var bus_frame: Transform3D = view.view.figure_frame(view.view.pose_for(rider_id))
	var bus_model: Node3D = view.view.models.get(bus.get_instance_id())
	var on_bus: Vector3 = bus_model.transform.affine_inverse() * bus_frame.origin
	_check(on_bus.y > 0.3 and on_bus.y < 0.5 and absf(on_bus.z) < 0.2, "A riding figure's camera frame sits on its bus seat")
	var bus_camera: Vector3 = view.view.camera.position
	var bus_origin: Vector3 = bus_frame.origin
	var bus_position: Vector2 = bus.position
	bus.position += Vector2(10, 0)
	view.view.sync()
	view._snap = true
	view._update_camera(0, view.view.pose_for(rider_id))
	_check(view.view.figure_frame(view.view.pose_for(rider_id)).origin.distance_to(bus_origin + Vector3(10 * ViewMode.View.SCALE, 0, 0)) < 0.01 and view.view.camera.position.distance_to(bus_camera + Vector3(10 * ViewMode.View.SCALE, 0, 0)) < 0.01, "The camera follows a figure riding a moving bus")
	bus.position = bus_position
	view.view.sync()
	world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, rider_id)
	var bus_visuals: Array = bus_model.find_children("*", "VisualInstance3D", true, false)
	_check(bus_visuals.all(func(mesh): return mesh.layers == 2) and view.view.payloads[rider_id].find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 2), "First person inside a bus hides the rider and the bus body")

	# A car seat uses the same frame with tighter cabin offsets and a lower seat.
	world.set_chase_camera(true)
	world._select_tool(Main.Toolbar.Action.CAR)
	world._place_car(Vector2(300, 633))
	var car = world._cars[-1]
	car.stopped = true
	var car_seat = car.seats[0]
	var car_rider := Main.Cargo.new()
	car_rider.character_kind = "person"
	world._cargo_layer.add_child(car_rider)
	car_rider.place(car_seat, Vector2.ZERO, false)
	car_seat.load_item = car_rider
	world._cargo.append(car_rider)
	var car_rider_id := car_rider.get_instance_id()
	view.view.sync()
	view.set_mode(ViewMode.CAB, car_rider_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(car_rider_id))
	var car_model: Node3D = view.view.models.get(car.get_instance_id())
	var on_car: Vector3 = car_model.transform.affine_inverse() * view.view.figure_frame(view.view.pose_for(car_rider_id)).origin
	_check(on_car.y > 0.09 and on_car.y < 0.12 and absf(on_car.z) < 0.2 and absf(on_car.x) > 0.02, "A passenger in a car follows its real seat height and cabin offset")
	world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, car_rider_id)
	_check(car_model.find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 2) and view.view.payloads[car_rider_id].find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 2), "First person inside a car hides the rider and the car body")
	_animal_road_camera_checks(view, cat, car, car.seats[1])
	_animal_road_camera_checks(view, cat, bus, bus.seats[1 - bus.seats.find(seat)])

	world.set_chase_camera(true)
	view.set_mode(ViewMode.CAB, train_rider_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(train_rider_id))
	var wagon_model: Node3D = view.view.models.get(wagon.get_instance_id())
	var on_wagon: Vector3 = wagon_model.transform.affine_inverse() * view.view.figure_frame(view.view.pose_for(train_rider_id)).origin
	_check(on_wagon.y > 0.55 and on_wagon.y < 0.7, "A passenger in a wagon follows its real seat height")

	# The rabbit rides the wagon in the first person; its eye camera follows the moving train.
	world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, train_rider_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(train_rider_id))
	var rabbit_model: Node3D = view.view.payloads[train_rider_id]
	var rabbit_eye := _model_eye(rabbit_model, "rabbit")
	_check(view.view.camera.position.distance_to(rabbit_eye) < 0.001, "A rabbit riding the wagon looks from its own eyes")
	var train: Train = world._trains[0]
	var motion: Dictionary = train.capture_motion()
	var before_ride: Vector3 = view.view.camera.position
	world.request_train_action(train.get_instance_id(), "depart")
	train._process(0.2)
	view.view.sync()
	view._snap = true
	view._update_camera(0, view.view.pose_for(train_rider_id))
	rabbit_eye = _model_eye(rabbit_model, "rabbit")
	_check(view.view.camera.position.distance_to(rabbit_eye) < 0.001 and view.view.camera.position.distance_to(before_ride) > 0.001,
		"The eye camera follows a rabbit riding a moving wagon")
	world.request_train_action(train.get_instance_id(), "stop")
	train.restore_motion(motion, true)
	view.view.sync()

	# The figure goes home: its pose and picker choice disappear, the view returns to the landscape.
	view.set_mode(ViewMode.CAB, walker_id)
	walker.play_slot = Main.Cargo.HOME
	view.view.sync()
	view._refresh_cab_picker()
	_check(view.view.pose_for(walker_id) == null and not view._cab_picker._buttons.has(walker_id), "A figure inside its home leaves the pose list and the picker")
	view._update_camera(0)
	_check(view.mode == ViewMode.LANDSCAPE and _finite_transform(view.view.camera.transform), "A followed figure entering its home returns the camera smoothly to the landscape")

	# Clean up the fixtures, keeping the earlier walker from the cache checks.
	if seat.load_item == rider: seat.load_item = null
	if wagon.load_item == train_rider: wagon.load_item = null
	if car_seat.load_item == car_rider: car_seat.load_item = null
	for item in [walker, cat, rider, train_rider, car_rider] + eye_friends.slice(1):
		world._cargo.erase(item)
		if is_instance_valid(item):
			if item.get_parent() != null: item.get_parent().remove_child(item)
			item.queue_free()
	world._cars.erase(car)
	car.queue_free()
	view.set_mode(ViewMode.LANDSCAPE)
	view.view.sync()
	# Leave the cab as the rest of the suite expects before it opens the map.
	view.set_mode(ViewMode.CAB, world._trains[0].cars[0].get_instance_id())


func _animal_road_camera_checks(mode: ViewMode, cat: Main.Cargo, vehicle, seat) -> void:
	var view := mode.view
	var id := cat.get_instance_id()
	var previous_parent := cat.get_parent()
	var previous_position := cat.position
	var previous_seat_item = seat.load_item
	cat.place(seat, Vector2.ZERO, false)
	seat.load_item = cat
	view.sync()
	mode.set_mode(ViewMode.CAB, id)
	mode._snap = true
	mode._update_camera(0, view.pose_for(id))
	var seated: Node3D = view.payloads[id]
	var before := view.camera.position
	_check(seated.scale.y < 0.8 and before.distance_to(_model_eye(seated, "cat")) < 0.001,
		"A cat in a %s looks from the scaled model eyes" % vehicle.kind)
	var old_position: Vector2 = vehicle.position
	vehicle.position += Vector2(18, 0)
	view.sync()
	var owner: Node3D = view.models[vehicle.get_instance_id()]
	var flat := owner.transform
	owner.rotate_object_local(Vector3.FORWARD, 0.18)
	view._sync_payloads()
	mode._snap = true
	mode._update_camera(0, view.pose_for(id))
	var all_hidden := [seated, owner].all(func(model): return model.find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 2))
	_check(not owner.basis.is_equal_approx(flat.basis) and view.camera.position.distance_to(before) > 0.1
		and view.camera.position.distance_to(_model_eye(seated, "cat")) < 0.001 and all_hidden,
		"The eye camera follows the cat in a moving, pitched %s with both the rider and vehicle hidden" % vehicle.kind)
	vehicle.position = old_position
	cat.place(previous_parent, previous_position, false)
	seat.load_item = previous_seat_item
	view.sync()


func _model_eye(model: Node3D, kind: String) -> Vector3:
	var eye := AnimalModel.eye_positions(kind)
	return model.transform * Vector3(eye.x, eye.y, 0)


func _cab_picker_checks(view: ViewMode) -> void:
	var picker = view._cab_picker
	var head: int = _world._trains[0].cars[0].get_instance_id()
	var car = _world._cars[0]
	var bus = _world._cars[1]
	var car_id: int = car.get_instance_id()
	var bus_id: int = bus.get_instance_id()
	_touch(4, true, picker._selector.get_global_rect().get_center())
	_touch(4, false, picker._selector.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(picker.opened and view.subject_id == head and not _world.simulation_paused, "A touch opens vehicle pictures directly in the cab without pausing traffic")
	var figures: Array = _world.world_state.read_payloads().filter(func(pose): return pose.kind != "crate" and not pose.kind in ["car", "bus", "locomotive", "wagon", "boat"])
	var figure_ok := false
	if not figures.is_empty():
		var figure = figures[0]
		figure_ok = picker._buttons.has(figure.id) and picker._buttons[figure.id].vehicle_kind == figure.kind and picker._buttons[figure.id].is_figure and picker._buttons[figure.id].tooltip_text == "Postavička"
	_check(figure_ok and picker._buttons.size() == 3 + figures.size() and picker._buttons[car_id].vehicle_color == car.color and picker._buttons[bus_id].vehicle_kind == "bus" and picker._buttons[head].chosen, "Picker shows real colours, vehicle types, the current cab and figures, excluding wagons")
	var buttons: Array = picker._buttons.values().map(func(button): return button.get_instance_id())
	_world._traffic.step(0.25)
	view._process(0.3)
	_check(picker._buttons.values().map(func(button): return button.get_instance_id()) == buttons, "Driving refreshes neither the picture buttons nor their stable order")
	var snapshot := Main.WorldStore.capture(_world)
	var point: Vector2 = picker._buttons[car_id].get_global_rect().get_center()
	_touch(4, true, point)
	_touch(4, false, point)
	_check(view.mode == ViewMode.CAB and view.subject_id == car_id and not picker.opened and picker._selector.vehicle_color == car.color, "A picture switches directly from the locomotive to that car")
	_check(Main.WorldStore.capture(_world) == snapshot, "Choosing a cab changes neither traffic nor the saved world")
	_tap(picker._selector.get_global_rect().get_center())
	await process_frame
	await process_frame
	_tap(picker._buttons[bus_id].get_global_rect().get_center())
	_check(view.subject_id == bus_id and not picker.opened and view._subject_kind == "bus", "Mouse selection switches directly from a car to the bus")
	_tap(picker._selector.get_global_rect().get_center())
	var look: float = view._look_yaw
	_touch(5, true, Vector2(8, 220))
	_touch(5, false, Vector2(8, 220))
	_check(not picker.opened and view.subject_id == bus_id and view._look_yaw == look, "Outside dismissal never turns the camera or changes vehicles")
	_tap(picker._selector.get_global_rect().get_center())
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	root.push_input(escape, true)
	_check(not picker.opened and view.mode == ViewMode.CAB, "Escape closes the picker before leaving 3D")
	_tap(picker._selector.get_global_rect().get_center())
	_tap(_world._toolbar._pause.get_global_rect().get_center())
	_check(_world.simulation_paused and not picker.opened, "The game pause button still acts on the first click while the picker is open")
	_touch(5, true, picker._selector.get_global_rect().get_center())
	_touch(5, false, picker._selector.get_global_rect().get_center())
	_check(not _world.simulation_paused and not picker.opened, "The first touch on a paused picker button only resumes play")
	_touch(8, true, picker._selector.get_global_rect().get_center())
	view._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(picker._pointer == -2 and view._touches.is_empty(), "Losing focus cancels a held selector even before the popover opens")
	_touch(8, true, picker._selector.get_global_rect().get_center())
	_touch(8, false, picker._selector.get_global_rect().get_center())
	_check(picker.opened, "The selector accepts a fresh touch after focus loss")
	picker.close()
	# The stale button may emit before the next membership refresh.
	_tap(picker._selector.get_global_rect().get_center())
	_world._cars.erase(car)
	car.queue_free()
	picker._choose(car_id)
	_check(view.subject_id == bus_id and picker.opened and not picker._buttons.has(car_id), "A removed vehicle cannot be entered through a stale choice")
	picker.close()
	# Exercise a full road fleet without constructing extra simulation vehicles.
	var fleet: Array = []
	for i in 31:
		var pose := Main.WorldState.VehiclePose.new()
		pose.id = 1000 + i
		pose.kind = "car"
		pose.color = Color.from_hsv(float(i) / 31, 0.5, 0.8)
		fleet.append(pose)
	for pose in _world.world_state.read_vehicles():
		if pose.kind in ["bus", "locomotive"]: fleet.append(pose)
	view.set_process(false)
	picker.sync(fleet, bus_id, false)
	picker.open()
	await process_frame
	await process_frame
	picker._scroll.scroll_vertical = 0
	await process_frame
	var first: Vector2 = picker._buttons[1000].get_global_rect().get_center()
	_touch(6, true, first)
	_drag(6, first - Vector2(0, 100), Vector2(0, -100))
	_touch(6, false, first - Vector2(0, 100))
	_check(picker.opened and picker._scroll.scroll_vertical > 0 and view.subject_id == bus_id and view._touches.is_empty(), "Dragging the fleet scrolls its pictures without choosing a cab or steering behind it")
	picker.layout(Vector2(320, 360), Rect2(46, 292, 96, 48), 1)
	await process_frame
	await process_frame
	_check(Rect2(0, 0, 320, 360).encloses(picker._panel.get_global_rect()) and picker._grid.columns == 2, "A full fleet remains inside a narrow screen with scrolling rows")
	picker.close()
	view.set_process(true)
	view.set_mode(ViewMode.CAB, head)
	view.view.sync()


func _moving_car_checks(view: ViewMode) -> void:
	view.set_mode(ViewMode.LANDSCAPE)
	var car = _world._cars[0]
	var id: int = car.get_instance_id()
	var center: Vector3 = view.view.models[id].position + Vector3.UP * 0.5
	view.view.camera.position = center + Vector3(0, 7, 0.01)
	view.view.camera.look_at(center)
	var screen: Vector2 = view.view.camera.unproject_position(center)
	screen = screen * (view.container.size * view.container.scale) / Vector2(view.viewport.size)
	_touch(7, true, screen)
	var old: Vector2 = car.position
	for i in 4: _world._traffic.step(0.25)
	view.view.sync()
	_check(car.position.distance_to(old) > 35, "Moving selection fixture really drives away while the finger is down")
	_touch(7, false, screen)
	_check(view.mode == ViewMode.CAB and view.subject_id == id, "A short touch enters the car originally under the finger even after it moved away")
	view.set_mode(ViewMode.LANDSCAPE)
	center = view.view.models[id].position + Vector3.UP * 0.5
	view.view.camera.position = center + Vector3(0, 7, 0.01)
	view.view.camera.look_at(center)
	screen = view.view.camera.unproject_position(center) * (view.container.size * view.container.scale) / Vector2(view.viewport.size)
	_mouse(MOUSE_BUTTON_LEFT, true, screen)
	for i in 3: _world._traffic.step(0.25)
	view.view.sync()
	_mouse(MOUSE_BUTTON_LEFT, false, screen)
	_check(view.mode == ViewMode.CAB and view.subject_id == id, "Mouse clicks also retain the intended moving vehicle")


## Cab heading: a road vehicle reports where it will point shortly, and the
## camera spring eases toward it instead of snapping.
func _cab_heading_checks(view: ViewMode) -> void:
	var state = _world.world_state
	var car = _world._cars[0]
	var id: int = car.get_instance_id()
	_check(is_nan(state.read_heading_ahead(_world._trains[0].cars[0].get_instance_id(), 0.4)) and is_nan(state.read_heading_ahead(-1, 0.4)), "Rail vehicles and unknown ids report no look-ahead heading")
	var old_turn: Dictionary = car.turn
	var old_curve = car.turn_curve
	var old_speed: float = car.speed
	# A quarter turn of radius 40 turning right (screen clockwise), 1 unit apart.
	var curve := Curve2D.new()
	curve.bake_interval = 1
	var center: Vector2 = car.position + Vector2(0, 40)
	for i in 13: curve.add_point(center + Vector2.from_angle(-PI * 0.5 + PI * 0.5 * i / 12.0) * 40.0)
	car.turn_curve = curve
	car.turn = {"distance": 0.0, "road": car.road}
	var parent_turn: float = car.global_rotation - car.rotation
	var start: float = curve.sample_baked_with_rotation(0.0).get_rotation() + parent_turn
	var finish: float = curve.sample_baked_with_rotation(curve.get_baked_length()).get_rotation() + parent_turn
	_check(is_equal_approx(car.heading_ahead(0.0), car.global_rotation), "No distance ahead is the car's own heading")
	var short: float = car.heading_ahead(10.0)
	var long: float = car.heading_ahead(30.0)
	_check(absf(angle_difference(start, short)) > 0.05 and absf(angle_difference(start, long)) > absf(angle_difference(start, short)), "Inside a turn the heading ahead swings progressively toward the exit")
	_check(absf(angle_difference(finish, car.heading_ahead(500.0))) < 0.02, "Far ahead the heading is the one the turn leaves with")
	car.turn = {"distance": curve.get_baked_length() - 3.0, "road": car.road}
	_check(absf(angle_difference(finish, car.heading_ahead(20.0))) < 0.02, "Past the end of the turn the heading stays at the exit heading")
	car.speed = 40.0
	car.turn = {"distance": 5.0, "road": car.road}
	_check(is_finite(state.read_heading_ahead(id, 0.4)) and absf(angle_difference(car.heading_ahead(16.0), state.read_heading_ahead(id, 0.4))) < 1e-6, "The world state reads the heading a given driving time ahead")
	car.turn = old_turn
	car.turn_curve = old_curve
	car.speed = old_speed
	# The spring: smooth start, no overshoot, short way round, any step length.
	var response: float = view.cab_look_ahead_response
	var rest: Vector2 = view._spring(0.0, 1.0, 0.0, 1.0 / 60.0, true, response)
	_check(rest.x > 0.0 and rest.y < 0.5, "A jump in the target starts a gentle swing instead of snapping")
	var spring := Vector2(0.0, 0.0)
	var overshoot := false
	for i in 240:
		spring = view._spring(spring.x, 1.2, spring.y, 1.0 / 60.0, true, response)
		overshoot = overshoot or spring.x > 1.2 + 1e-6
	_check(absf(spring.x - 1.2) < 0.01 and not overshoot, "The spring settles on the target without overshooting")
	var across: Vector2 = view._spring(3.0, -3.0, 0.0, 1.0 / 60.0, true, response)
	_check(absf(angle_difference(3.0, across.x)) < 0.3 and across.x > 2.99, "The spring turns the short way across the half-turn")
	var coarse: Vector2 = view._spring(0.0, 1.0, 0.0, 0.1, true, response)
	var fine := Vector2(0.0, 0.0)
	for i in 10: fine = view._spring(fine.x, 1.0, fine.y, 0.01, true, response)
	_check(absf(coarse.x - fine.x) < 0.01 and absf(coarse.y - fine.y) < 0.05, "The spring gives the same result for one long and many short steps")
	var still: Vector2 = view._spring(0.4, 1.0, 0.2, 0.0, true, response)
	_check(still == Vector2(0.4, 0.2), "A zero-length step changes nothing")


func _snow_motion_checks(view: ViewMode) -> void:
	var fx = _world._weather_effects
	_world._set_weather("snow")
	fx._process(1)
	view._update_camera(0)
	var snow = fx._spatial_snow
	_check(is_instance_valid(snow) and snow.visible and not fx._snow.visible and snow.multimesh.instance_count == Main.Weather.SNOW_COUNT, "3D snow replaces the flat overlay with the same fixed flake budget")
	var camera: Camera3D = view.view.camera
	var original: Transform3D = camera.global_transform
	var points: PackedVector3Array = snow._points.duplicate()
	camera.global_position += Vector3(0.1, 0, 0)
	fx.sync_spatial_snow(camera, 0)
	var checked := 0
	var anchored := true
	for i in points.size():
		if (points[i] - camera.global_position).abs().x < snow.EXTENT.x - 0.1:
			checked += 1
			anchored = anchored and snow._points[i].is_equal_approx(points[i])
	_check(checked > 0 and anchored, "Driving past flakes does not drag world positions along with the vehicle")
	points = snow._points.duplicate()
	var screen_before := camera.unproject_position(points[0])
	camera.rotate_y(0.3)
	fx.sync_spatial_snow(camera, 0)
	_check(snow._points == points and not camera.unproject_position(points[0]).is_equal_approx(screen_before), "Looking sideways changes flake projection while their world positions stay fixed")
	fx.sync_spatial_snow(camera, 0.05)
	_check(snow._points[0] != points[0], "Unpaused snow falls independently of camera movement")
	_world.set_simulation_paused(true)
	points = snow._points.duplicate()
	fx._process(0.1)
	fx.sync_spatial_snow(camera, 0.1)
	_check(snow._points == points, "Pause freezes world-space flakes")
	_world.set_simulation_paused(false)
	camera.global_position += Vector3(12000, -500, 3000)
	fx.sync_spatial_snow(camera, 0)
	var bounded := true
	for point in snow._points: bounded = bounded and snow.multimesh.custom_aabb.has_point(point)
	_check(bounded and snow.multimesh.instance_count == Main.Weather.SNOW_COUNT, "A distant cab jump recycles the same bounded flakes without growing the effect")
	camera.global_transform = original
	var subject := view.subject_id
	view.set_mode(ViewMode.MAP)
	_check(fx._snow.visible and not snow.visible, "Returning to the map restores 2D snow and hides spatial flakes")
	view.set_mode(ViewMode.CAB, subject)
	_world._set_weather("clear")
	fx._process(1)
	_check(not snow.visible and not fx.visible, "Clear weather stops drawing both kinds of snow")


func _picking_checks(view: ViewMode) -> void:
	var train = _world._trains[0]
	var head: int = train.cars[0].get_instance_id()
	var center: Vector3 = view.view.models[head].position + Vector3.UP * 0.7
	var screen: Vector2 = view.view.camera.unproject_position(center)
	_check(ViewMode.VehiclePick.pick(view.view, screen) == head, "Ray picking finds the displayed locomotive")
	_touch(0, true, screen)
	_touch(0, false, screen)
	_check(view.mode == ViewMode.CAB and view.subject_id == head, "A touch tap on the train enters its cab")
	view.set_mode(ViewMode.LANDSCAPE)
	var wagon: int = train.cars[1].get_instance_id()
	var wagon_screen: Vector2 = view.view.camera.unproject_position(view.view.models[wagon].position + Vector3.UP * 0.75)
	_tap(wagon_screen)
	_check(view.mode == ViewMode.CAB and view.subject_id == head, "A mouse tap on a coupled wagon chooses its locomotive")
	view.set_mode(ViewMode.LANDSCAPE)
	var barrier: MeshInstance3D = view.view.box(view.view.static_root, Vector3(3, 3, 3), view.view.camera.position.lerp(center, 0.5), Color.WHITE)
	_check(ViewMode.VehiclePick.pick(view.view, screen) == 0, "A building or tunnel in front of the train blocks selection through its mesh")
	barrier.get_parent().remove_child(barrier)
	barrier.queue_free()
	_touch(0, true, screen)
	_drag(0, screen + Vector2(60, 0), Vector2(60, 0))
	_touch(0, false, screen + Vector2(60, 0))
	_check(view.mode == ViewMode.LANDSCAPE, "Dragging from a vehicle pans instead of entering its cab")
	_touch(0, true, screen)
	_touch(1, true, screen + Vector2(20, 0))
	_touch(1, false, screen + Vector2(20, 0))
	_touch(0, false, screen)
	_check(view.mode == ViewMode.LANDSCAPE, "A two-finger gesture never selects a cab")
	_tap(Vector2(10, 220))
	_check(view.mode == ViewMode.LANDSCAPE, "Tapping empty sky leaves the landscape view unchanged")


## II-D2D layering: the evening veil (Atmosphere, layer 15) tints only the
## world canvas (0). Building previews/hints live on the preview layer
## above it, selection brackets and house controls above those, and the
## toolbar above everything, so none of them ever darken at night.
func _palette_layer_checks() -> void:
	var atmosphere: CanvasLayer = null
	for node in _world.find_children("*", "CanvasLayer", true, false):
		var script: Script = node.get_script()
		if script != null and script.resource_path == "res://scripts/atmosphere.gd":
			atmosphere = node
	_check(atmosphere != null and atmosphere.layer == 15, "Evening veil stays on CanvasLayer 15")
	_check(_world._preview_layer.layer > atmosphere.layer and _world._preview_layer.follow_viewport_enabled, "Building previews live on a follow-viewport layer above the veil")
	_check(_world._placement_preview.get_parent() == _world._preview_layer and _world._snap_hints.get_parent() == _world._preview_layer and _world._erase_overlay.get_parent() == _world._preview_layer, "Placement preview, snap hints and erase overlay sit above the veil")
	_check(_world._selection_hint.get_parent() is CanvasLayer and (_world._selection_hint.get_parent() as CanvasLayer).layer > atmosphere.layer, "Selection brackets stay above the veil with the house controls")
	_check(_world._toolbar.layer > atmosphere.layer, "Toolbar (UI) is never darkened by the veil")
	_check(_world._weather_effects.layer < atmosphere.layer, "Weather stays below the veil as in 0.38.0")
	_world._select_tool(Main.Toolbar.Action.LAMP)
	_world._begin_feature(Vector2(300, 300))
	_check(_world._feature_preview != null and _world._feature_preview.get_parent() == _world._preview_layer, "Feature building preview sits above the veil")
	_world._cancel_feature()
	_world._select_tool(Main.Toolbar.Action.HAND)


## Polish fix, 2D Evening regression (review P2): a finished
## placement keeps its placement-preview node, which lives on the
## preview CanvasLayer above the Atmosphere veil — placed houses
## then drew at day colours through Evening/Night while the ground
## stayed veiled. Adoption now happens in `_finish_feature_placement`
## / `_finish_station_placement` (main.gd `_adopt_finished`, before
## the history commit), not per frame in Atmosphere. Exercise the
## real placement paths: cottage and station must stand in the world
## canvas right after confirmation, and again after Undo/Redo.
func _finished_feature_veil_checks() -> void:
	# Isolated throwaway world: placements write history frames that
	# reference the test track, so they must not pollute the shared
	# fixture world the later checks rely on.
	var world = await TestSupport.fresh_world(self, null)
	world.set_simulation_paused(true)
	world.record_object_history = true
	var base_features: int = world._features.size()
	var cottage = null
	var cottage_spot := Vector2.ZERO
	for spot in [Vector2(300, 300), Vector2(420, 300), Vector2(300, 430), Vector2(460, 430), Vector2(560, 300)]:
		world._select_tool(Main.Toolbar.Action.COTTAGE)
		world._begin_feature(spot)
		world._finish_feature()
		if world._features.size() == base_features + 1:
			cottage = world._features.back()
			cottage_spot = spot
			break
		if world._feature_preview != null:
			world._cancel_feature()
	_check(cottage != null and cottage.get_parent() == world, "Finished house stands in the world canvas below the veil right after confirmation (got parent %s)" % (str(cottage.get_parent()) if cottage != null else "none"))
	# Station on a fresh straight track, through the real finish path.
	var track = Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(250, 640))
	curve.add_point(Vector2(1750, 640))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._select_tool(Main.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(1120, 640))
	world._update_station_preview(Vector2(1120, 640))
	world._finish_station_placement()
	var station = world._station
	_check(station != null and station.get_parent() == world, "Finished station stands in the world canvas below the veil right after confirmation (got parent %s)" % (str(station.get_parent()) if station != null else "none"))
	# Undo both placements, then Redo: restored objects are rebuilt by
	# HistoryState.apply and must also land in the world canvas.
	world._undo_last_track()
	world._undo_last_track()
	world._redo_last_action()
	world._redo_last_action()
	var cottage_back = null
	for feature in world._features:
		if feature.kind == "cottage" and feature.position.distance_to(cottage_spot) < 2.0:
			cottage_back = feature
	var station_back = world._stations.back() if not world._stations.is_empty() else null
	_check(cottage_back != null and cottage_back.get_parent() == world, "House restored by Redo stands in the world canvas below the veil (got parent %s)" % (str(cottage_back.get_parent()) if cottage_back != null else "none"))
	_check(station_back != null and station_back.get_parent() == world, "Station restored by Redo stands in the world canvas below the veil (got parent %s)" % (str(station_back.get_parent()) if station_back != null else "none"))
	world.queue_free()
	await process_frame


func _graphics_settings_checks() -> void:
	var settings := Main.GraphicsSettings
	var directory := OS.get_environment("TEMP").path_join("vlacky-graphics-check-" + str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("graphics.cfg")
	_check(settings.load_shadows(path), "A missing graphics preference keeps shadows enabled")
	_check(settings.save_shadows(path, false) == OK and not settings.load_shadows(path), "Disabled shadows survive a settings reload independently of the world")
	_check(settings.save_shadows(path, true) == OK and settings.load_shadows(path), "Re-enabling shadows replaces the existing saved preference")
	var invalid := ConfigFile.new()
	invalid.set_value("graphics", "shadows_3d", "false")
	invalid.save(path)
	_check(settings.load_shadows(path), "Invalid graphics preference types keep the default")
	_check(settings.save_shadows(directory.path_join("missing/graphics.cfg"), false) != OK, "Settings report an unwritable destination")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory)


## DeviceProfile keeps the decisions of the former per-file GPU rules; shared kind
## lists, icon keys and cloudy weather stay in sync with their users.
func _shared_constant_checks() -> void:
	var profile := preload("res://scripts/device_profile.gd")
	var details := WorldView.SurfaceDetails
	var shadows := preload("res://scripts/view3d/shadow_compatibility.gd")
	var adapters := ["PowerVR B-Series BXM-8-256", "PowerVR BXM-8-256", "IMG bxm 8 256", "Adreno (TM) 610", "Adreno 610", "adreno (tm) 610",
		"Adreno (TM) 620", "PowerVR Rogue GE8320", "Mali-G57", "", "NVIDIA GeForce RTX 3060", "AMD Radeon(TM) Graphics", "Intel(R) UHD Graphics 620"]
	var same := true
	for adapter in adapters:
		var compact: String = adapter.to_upper().replace("-", "").replace(" ", "")
		var plain: String = adapter.to_upper().replace("(TM)", "").replace("-", "").replace(" ", "")
		var factor := 1.25 if compact.contains("BXM8256") else 1.0
		var still := 1.25 if compact.contains("ADRENO(TM)610") else (1.5 if compact.contains("BXM8256") else 1.0)
		same = same and profile.normalize_gpu(adapter) == plain and ViewMode.android_factor(adapter) == factor and ViewMode.android_still_factor(adapter) == still
		for platform in ["Android", "Windows"]:
			same = same and details.weak(platform, adapter) == (platform == "Android" and not compact.contains("BXM8256"))
			same = same and details.painted_ground(platform, adapter) == (platform == "Android" and (plain == "ADRENO610" or plain.contains("BXM8256")))
			for renderer in ["gl_compatibility", "mobile"]:
				same = same and shadows.required(platform, renderer, adapter) == (platform == "Android" and renderer == "gl_compatibility" and compact.contains("BXM8256"))
	_check(same, "DeviceProfile keeps every former GPU decision for known, unknown and empty adapter names")
	_check(ViewMode.android_still_factor("Adreno (TM) 610") == 1.25 and ViewMode.android_still_factor("Adreno 610") == 1.0 and details.painted_ground("Android", "Adreno 610")
		and ViewMode.ANDROID_GPU_FACTORS == {"BXM8256": 1.25} and ViewMode.ANDROID_STILL_FACTORS == {"ADRENO(TM)610": 1.25, "BXM8256": 1.5},
		"The Adreno (TM) spelling keeps its still factor and the view keeps its public factor tables")
	var kinds := preload("res://scripts/feature_kinds.gd")
	_check(kinds.ROAD_BUILDINGS == ["parking", "fuel", "depot", "bus_stop", "bus_terminal"] and kinds.BUS_STOPS == ["bus_stop", "bus_terminal"]
		and kinds.LANDSCAPE_BUILDINGS == kinds.ROAD_BUILDINGS + ["playground", "garden"] and preload("res://scripts/road_sidewalks.gd").BUILDING_KINDS == kinds.ROAD_BUILDINGS,
		"Shared feature kind groups keep their members")
	var icons := preload("res://scripts/ui/icons.gd")
	var named := {}
	var icon_script: Script = load("res://scripts/ui/icons.gd")
	var constants: Dictionary = icon_script.get_script_constant_map()
	for key in constants:
		if constants[key] is String: named[constants[key]] = key
	var icons_match: bool = named.size() == icons.TEXTURES.size()
	for key in icons.TEXTURES: icons_match = icons_match and named.get(key, "") == key.to_upper()
	for key in Main.Toolbar.ICON_ACTIONS.values(): icons_match = icons_match and icons.TEXTURES.has(key)
	_check(icons_match, "Every icon constant names a texture, every texture has its constant and toolbar icons exist")
	var weather := preload("res://scripts/weather.gd")
	_check(weather.CLOUDY_KINDS == ["rain", "snow", "fog"] and not weather.is_cloudy("clear") and weather.is_cloudy("rain") and weather.is_cloudy("snow") and weather.is_cloudy("fog") and not weather.is_cloudy(""),
		"Rain, snow and fog count as cloudy weather, clear sky does not")


func _render_options_checks() -> void:
	# Profile parity: real gameplay vs. legacy diagnostic "tablet" and other diagnostic profiles.
	var gp := RenderOptions.gameplay()
	var empty_gp := RenderOptions.from_profile("")
	var named_gp := RenderOptions.from_profile(RenderOptions.PROFILE_GAMEPLAY)
	_check(gp.is_gameplay() and empty_gp.is_gameplay() and named_gp.is_gameplay()
		and gp.profile == RenderOptions.PROFILE_GAMEPLAY
		and gp.uses_model_lod() and empty_gp.uses_model_lod() and named_gp.uses_model_lod()
		and gp.allows_shadows() and is_zero_approx(gp.scale_cap()) and gp.msaa_override() == -1
		and gp.uses_compact_shadows("Android") and not gp.uses_compact_shadows("Windows")
		and gp.uses_painted_ground("Android", "Adreno (TM) 610")
		and gp.uses_painted_ground("Android", "PowerVR B-Series BXM-8-256")
		and not gp.uses_painted_ground("Windows", "Adreno (TM) 610"),
		"RenderOptions.gameplay() and from_profile('')/('gameplay') enable real gameplay LOD, Android compact shadows and measured painted ground masks")

	var tablet := RenderOptions.diagnostic(RenderOptions.PROFILE_LEGACY_TABLET)
	var tablet_from := RenderOptions.from_profile("tablet")
	_check(not tablet.is_gameplay() and not tablet_from.is_gameplay()
		and tablet.profile == RenderOptions.PROFILE_LEGACY_TABLET
		and not tablet.uses_model_lod() and not tablet_from.uses_model_lod()
		and not tablet.uses_painted_ground("Android", "Adreno (TM) 610")
		and tablet.uses_compact_shadows("Windows") and tablet.uses_compact_shadows("Android")
		and tablet.allows_shadows() and is_zero_approx(tablet.scale_cap()) and tablet.msaa_override() == -1,
		"Historical diagnostic 'tablet' profile preserves no-LOD, no-painted-ground and forced compact shadows distinct from gameplay")

	var orig := RenderOptions.diagnostic("original")
	_check(not orig.is_gameplay() and not orig.uses_model_lod()
		and not orig.uses_painted_ground("Android", "Adreno (TM) 610")
		and not orig.uses_compact_shadows("Android")
		and orig.allows_shadows() and is_zero_approx(orig.scale_cap()) and orig.msaa_override() == Viewport.MSAA_2X,
		"Diagnostic 'original' profile keeps 2x MSAA, shadows and no ModelLOD")

	var no_msaa := RenderOptions.diagnostic("no_msaa")
	var no_shadows := RenderOptions.diagnostic("no_shadows")
	var balanced := RenderOptions.diagnostic("balanced")
	_check(not no_msaa.is_gameplay() and no_msaa.allows_shadows() and is_zero_approx(no_msaa.scale_cap()) and no_msaa.msaa_override() == Viewport.MSAA_DISABLED
		and not no_shadows.is_gameplay() and not no_shadows.allows_shadows() and is_zero_approx(no_shadows.scale_cap()) and no_shadows.msaa_override() == Viewport.MSAA_DISABLED
		and not balanced.is_gameplay() and not balanced.allows_shadows() and is_equal_approx(balanced.scale_cap(), 0.5) and balanced.msaa_override() == Viewport.MSAA_DISABLED,
		"Diagnostic profiles no_msaa, no_shadows and balanced preserve their shadow, MSAA and scale-cap policies")

	# Two WorldView instances (created before and after mutating view_a) stay isolated.
	_world = await TestSupport.fresh_world(self, _world, false, true)
	var track := Main.Track.new()
	track.add_point(Vector2(200, 360))
	track.add_point(Vector2(900, 360))
	track.finalize()
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._network.refresh()
	_world._roads.replace([PackedVector2Array([Vector2(200, 520), Vector2(900, 520)])])
	for x in range(10, 14):
		for y in range(4, 8):
			_world.world_state.landscape_cells[Vector2i(x, y)] = "forest"
	_world.set_calendar_month(12)
	_world._set_season("winter")
	_world._set_christmas(true)
	_world._select_tool(Main.Toolbar.Action.STATION)
	_world._begin_station_placement(Vector2(500, 360))
	_world._finish_station_placement()

	var view_b_before := WorldView.new()
	var view_a := WorldView.new()
	view_a.options.trunk_style = 0
	view_a.options.far_thin = 0.0
	view_a.options.road_style = 2
	view_a.options.gravel_style = 0
	view_a.options.meadow_style = 0
	view_a.options.silhouette = 0.0
	view_a.options.water_layer_heights[2] = 0.05
	var view_b_after := WorldView.new()

	for candidate in [view_b_before, view_b_after]:
		_check(candidate.options.trunk_style == RenderOptions.DEFAULT_TRUNK_STYLE
			and is_equal_approx(candidate.options.far_thin, RenderOptions.DEFAULT_FAR_THIN)
			and candidate.options.road_style == RenderOptions.DEFAULT_ROAD_STYLE
			and candidate.options.gravel_style == RenderOptions.DEFAULT_GRAVEL_STYLE
			and candidate.options.meadow_style == RenderOptions.DEFAULT_MEADOW_STYLE
			and is_equal_approx(candidate.options.silhouette, RenderOptions.DEFAULT_SILHOUETTE)
			and candidate.options.water_layer_heights == RenderOptions.DEFAULT_WATER_LAYER_HEIGHTS,
			"Mutating view_a.options leaves WorldView instances created before and after untouched")

	view_a.model_lod_enabled = true
	view_b_after.model_lod_enabled = true
	_world.add_child(view_a)
	_world.add_child(view_b_after)
	_world._set_evening(false)
	await view_b_after.rebuild(_world.world_state)
	view_b_after.sync()
	_world._set_evening(true)
	await view_a.rebuild(_world.world_state)
	view_a.sync()

	var width_a: float = view_a.model_lod.mesh("tree", Color.WHITE, 2).mesh.get_aabb().size.x
	var width_b: float = view_b_after.model_lod.mesh("tree", Color.WHITE, 2).mesh.get_aabb().size.x
	_check(view_a._ballast_style == 0 and view_b_after._ballast_style == 1
		and view_a.scenery._meshes.has("flatdisc") and not view_a.scenery._meshes.has("wash2")
		and view_b_after.scenery._meshes.has("wash2")
		and width_b > width_a + 0.1,
		"Two WorldView instances build isolated ballast materials, meadow meshes and LOD tree silhouettes")
	_check(not view_a.needs_build(_world.world_state) and not view_b_after.needs_build(_world.world_state),
		"Both isolated views match their built signatures")
	view_a.options.road_style = 0
	_check(view_a.needs_build(_world.world_state) and not view_b_after.needs_build(_world.world_state),
		"Changing view_a.options invalidates only view_a's rebuild signature")

	# A replaced options object is picked up at the next build; Scenery's typed
	# `_opts` cache must never keep the previous view.options.
	view_a.options = RenderOptions.gameplay()
	view_a.options.meadow_style = 1
	await view_a.rebuild(_world.world_state)
	view_a.sync()
	_check(view_a.scenery._meshes.has("wash1") and not view_a.scenery._meshes.has("wash2")
		and view_b_after.scenery._meshes.has("wash2") and not view_b_after.scenery._meshes.has("wash1"),
		"A replaced view.options is refreshed by the next build and stays isolated")

	var christmas_checks := preload("res://tests/christmas_view_checks.gd")
	var emit_a: Array = christmas_checks._emission(christmas_checks._decor(view_a))
	var emit_b: Array = christmas_checks._emission(christmas_checks._decor(view_b_after))
	_check(not emit_a.is_empty() and emit_a.any(func(v): return v > 0.0)
		and not emit_b.is_empty() and emit_b.all(func(v): return is_zero_approx(v)),
		"Evening Christmas lights stay isolated per WorldView without static _evening leakage")

	# ViewMode isolation: gameplay vs. diagnostic "tablet" controller instances.
	var mode_a := ViewMode.new(_world)
	mode_a.render_profile = "tablet"
	var mode_b := ViewMode.new(_world)
	mode_b.render_profile = ""
	_world.add_child(mode_a)
	_world.add_child(mode_b)
	_check(mode_a.render_profile == "tablet" and mode_b.render_profile == ""
		and not mode_a.view.model_lod_enabled and mode_b.view.model_lod_enabled
		and mode_a.view.compact_shadows
		and mode_a.view.options != mode_b.view.options,
		"Two ViewMode controllers maintain isolated RenderOptions and profile policies")
	mode_a.view.options.trunk_style = 0
	mode_a.view.options.water_layer_heights[2] = 0.09
	_check(mode_b.view.options.trunk_style == RenderOptions.DEFAULT_TRUNK_STYLE and is_equal_approx(mode_b.view.options.water_layer_heights[2], 0.019),
		"Mutating one ViewMode's view.options does not affect another ViewMode")

	_world._set_evening(false)
	_world._set_christmas(false)
	_world.set_calendar_month(0)
	_world.add_child(view_b_before)
	mode_a.queue_free()
	mode_b.queue_free()
	view_a.queue_free()
	view_b_after.queue_free()
	view_b_before.queue_free()
	await process_frame


func _settle() -> void:
	for i in 30:
		if _world.view_mode == null or not _world.view_mode.preparing: break
		await process_frame
	for i in 4: await process_frame


func _stroke(points: PackedVector2Array) -> void:
	_mouse(MOUSE_BUTTON_LEFT, true, points[0])
	for i in range(1, points.size()): _motion(points[i], points[i] - points[i - 1])
	_mouse(MOUSE_BUTTON_LEFT, false, points[-1])


func _tap(pos: Vector2) -> void:
	_mouse(MOUSE_BUTTON_LEFT, true, pos)
	_mouse(MOUSE_BUTTON_LEFT, false, pos)


func _check(condition: bool, label: String) -> void:
	_manifest.record(condition, label)
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)


func _finite_transform(transform: Transform3D) -> bool:
	var basis := transform.basis
	return is_finite(transform.origin.x) and is_finite(transform.origin.y) and is_finite(transform.origin.z) and is_finite(basis.x.x) and is_finite(basis.x.y) and is_finite(basis.x.z) and is_finite(basis.y.x) and is_finite(basis.y.y) and is_finite(basis.y.z) and is_finite(basis.z.x) and is_finite(basis.z.y) and is_finite(basis.z.z)


func _mouse(button: MouseButton, pressed: bool, pos := Vector2.ZERO) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = pos
	root.push_input(event, true)


func _motion(pos: Vector2, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


func _touch(index: int, pressed: bool, pos: Vector2, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = pos
	event.canceled = canceled
	root.push_input(event, true)


func _drag(index: int, pos: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	event.relative = relative
	root.push_input(event, true)


## Runs a guard through `seconds` of frames of `frame_ms` each; returns the end time.
func _run_guard(guard, frame_ms: float, seconds: float, start_msec: int) -> int:
	var now := start_msec
	var end := start_msec + int(seconds * 1000.0)
	while now < end:
		guard.feed(frame_ms, now)
		now += maxi(1, roundi(frame_ms))
	return now


func _guard_checks(view: ViewMode) -> void:
	var Guard = view.FrameGuard
	var guard = Guard.new()
	guard.restart(0)
	var now := _run_guard(guard, 16.0, 20.0, 0)
	_check(guard.level == 0 and guard.changes == 0, "Calm frame times leave the 3D resolution alone")
	var steady = Guard.new()
	steady.restart(0)
	var hitches := 0
	var t := 4000
	for i in 600:
		steady.feed(220.0 if i % 40 == 0 else 16.0, t)
		t += 16
		hitches += 1
	_check(steady.level == 0, "A few hitches never lower the 3D resolution")
	var borderline = Guard.new()
	borderline.restart(0)
	for i in Guard.WINDOW:
		borderline.feed(40.0 if i < 5 else 20.0, 4000 + i * 20)
	_check(borderline.level == 1, "Five over-budget frames out of ninety violate P95 and lower resolution")
	var almost_calm = Guard.new()
	almost_calm.level = 1
	almost_calm.restart(0)
	now = _run_guard(almost_calm, 26.0, 25.0, 0)
	_check(almost_calm.level == 1, "Calm low-resolution frames do not trigger a raise whose projected pixel cost exceeds budget")
	now = _run_guard(almost_calm, 20.0, 25.0, now)
	_check(almost_calm.level == 0, "Enough headroom for the next pixel count restores full resolution")
	var probe = Guard.new()
	probe.level = 1
	probe.restart(0)
	now = _run_guard(probe, 26.0, 40.0, 0)
	_check(probe.level == 0, "Long calm permits a delayed real-cost trial when fixed CPU work makes the pixel estimate too conservative")
	now = _run_guard(probe, 40.0, 8.0, now)
	_check(probe.level >= 1 and probe._wait_msec > Guard.CALM_MSEC, "A failed real-cost trial rolls back and waits longer before retrying")
	var capped = Guard.new()
	capped.level = 2
	capped.budget_ms = 1000.0 / 30 * 1.3
	capped.frame_floor_ms = 1000.0 / 30
	capped.restart(0)
	_run_guard(capped, 1000.0 / 30, 60.0, 0)
	_check(capped.level == 0, "FPS pacing alone does not prevent recovering from both reduced-resolution levels")
	var slow = Guard.new()
	slow.restart(0)
	now = _run_guard(slow, 45.0, 8.0, 0)
	_check(slow.level >= 1 and is_equal_approx(slow.scale(), Guard.SCALES[slow.level]), "Frame times over budget lower the 3D resolution")
	now = _run_guard(slow, 45.0, 30.0, now)
	_check(slow.level == Guard.SCALES.size() - 1 and slow.changes == slow.level, "The guard stops at the lowest step")
	var before: int = slow.changes
	now = _run_guard(slow, 14.0, 70.0, now)
	_check(slow.level == 0 and slow.changes > before, "A long calm stretch gives the resolution back step by step")
	var flapping = Guard.new()
	flapping.restart(0)
	now = _run_guard(flapping, 45.0, 10.0, 0)
	flapping.defer(now)
	now = _run_guard(flapping, 14.0, 24.0, now)
	var raised: int = flapping.level
	flapping.defer(now)
	now = _run_guard(flapping, 45.0, 12.0, now)
	_check(raised == 0 and flapping.level >= 1 and flapping._wait_msec > Guard.CALM_MSEC, "Dropping again soon after a raise makes the next raise wait longer")
	var frame_cap: int = Engine.max_fps
	Engine.max_fps = 30
	var capped_budget: float = view.guard_budget()
	_check(capped_budget > 40.0 and capped_budget < 42.0, "The battery saver's 30 FPS cap is not mistaken for overload and still leaves only a small margin")
	Engine.max_fps = frame_cap
	view.guard_budget_override = 21.0
	_check(is_equal_approx(view.guard_budget(), 21.0), "A diagnostic budget replaces the device budget")
	view.guard_budget_override = 0.0
	var base: float = view._automatic_factor()
	view.frame_guard.level = 1
	_check(is_equal_approx(view.current_render_factor(), maxf(0.5, base * Guard.SCALES[1])), "The guard's step scales the automatic render factor")
	view.frame_guard.level = 0
	view.frame_guard_enabled = false
	view.frame_guard.level = 2
	_check(is_equal_approx(view.current_render_factor(), maxf(0.5, base)), "A disabled guard leaves the render factor alone")
	view.frame_guard.level = 0
	view.frame_guard_enabled = true
	_overview_share_checks(view, Guard)


## Galaxy Tab A7 draws the landscape overview at 80 % and the cabs at 100 %; the
## guard stops at 70 % of the original resolution instead of multiplying both.
func _overview_share_checks(view, guard: GDScript) -> void:
	var Profile := preload("res://scripts/device_profile.gd")
	_check(is_equal_approx(Profile.overview_share("Android", "Adreno (TM) 610"), 0.8) and
		is_equal_approx(Profile.overview_share("Android", "Adreno 610"), 0.8),
		"Galaxy Tab A7 draws the landscape overview at 80 %")
	_check(Profile.overview_share("Android", "PowerVR B-Series BXM-8-256") == 1.0 and
		Profile.overview_share("Android", "Adreno (TM) 619") == 1.0 and
		Profile.overview_share("Windows", "Adreno (TM) 610") == 1.0,
		"Other devices keep the whole overview resolution")
	var mode_before: int = view.mode
	var level_before: int = view.frame_guard.level
	view.overview_share_override = 0.8
	var base: float = view._automatic_factor()
	for case in [[view.LANDSCAPE, [0.8, 0.7, 0.7]], [view.CAB, guard.SCALES]]:
		view.mode = case[0]
		for level in 3:
			view.frame_guard.level = level
			var wanted: float = base * case[1][level]
			_check(is_equal_approx(view.current_render_factor(), maxf(0.5, wanted)),
				"View %d at guard step %d draws %.2f of the original" % [case[0], level, case[1][level]])
			_check(is_equal_approx(view.original_render_factor(), maxf(0.5, base * guard.SCALES[level])),
				"The original resolution ignores the overview share")
	view.overview_share_override = 0.0
	view.mode = mode_before
	view.frame_guard.level = level_before


func _grove_cache_checks() -> void:
	var scenery = load("res://scripts/view3d/scenery.gd").new()
	scenery.geometry = {"landscape": {}, "lakes": []}
	var initial: Array = scenery._cell_signature(Vector2i.ZERO)
	scenery.geometry.landscape[Vector2i(18, 8)] = "forest"
	var neighbour: Array = scenery._cell_signature(Vector2i.ZERO)
	_check(initial != neighbour, "Painting a nearby grove anchor invalidates the neighbouring terrain chunk")
	scenery.geometry.landscape[Vector2i(30, 8)] = "forest"
	_check(neighbour == scenery._cell_signature(Vector2i.ZERO), "A distant forest edit leaves the terrain chunk cached")
	for y in range(-4, 8):
		for x in range(-4, 8): scenery.geometry.landscape[Vector2i(x, y)] = "forest"
	var at := Vector2(60, 60)
	var candidate: Vector2 = scenery._grove_position(at)
	_check(candidate != at and candidate == scenery._grove_position(at), "Grove placement is deterministic for an unchanged forest")
	scenery._areas.append({"transform": Transform2D.IDENTITY, "rect": Rect2(candidate - Vector2.ONE, Vector2.ONE * 2)})
	_check(scenery._grove_position(at) == at, "A blocked grove target preserves the original clear tree position")


func _house_variant_checks() -> void:
	var HouseArt = load("res://scripts/house_art.gd")
	var seen := {}
	var stable := true
	for i in 40:
		var at := Vector2(i * 37.0, 400.0 - i * 11.0)
		var value: int = HouseArt.variant(at)
		seen[value] = true
		stable = stable and value == HouseArt.variant(at) and value >= 0 and value < HouseArt.PALETTES["cottage"].size()
	_check(stable and seen.size() >= 3, "House colour variants follow the position and spread over the palette")
	var identity := true
	for kind in HouseArt.KINDS:
		var shift: Dictionary = HouseArt.shift(kind, 0)
		identity = identity and is_equal_approx(shift.wall.r, 1.0) and is_equal_approx(shift.roof.b, 1.0)
		identity = identity and HouseArt.PALETTES[kind].size() == HouseArt.PALETTES["cottage"].size()
	_check(identity and HouseArt.colors("cottage", 0).roof == Color("bd7053"), "Variant 0 keeps the original house colours")
	_check(HouseArt.colors("cottage", 2).roof != HouseArt.colors("cottage", 0).roof and HouseArt.colors("farm", 5) == HouseArt.colors("farm", 1), "Other variants change the colours and indices wrap around")


## A small world with a rail bridge over a road bridge: enough for every input of
## Infrastructure.configure() to be changed and its heights checked.
func _cache_geometry() -> State.Geometry:
	var geometry := State.Geometry.new()
	var track := State.TrackData.new()
	track.id = 7
	var curve := Curve2D.new()
	curve.bake_interval = 4.0
	for x in [0.0, 400.0, 800.0]: curve.add_point(Vector2(x, 0))
	track.curve = curve
	geometry.tracks.append(track)
	geometry.roads = [PackedVector2Array([Vector2(0, 260), Vector2(800, 260)])]
	geometry.walkways = [PackedVector2Array([Vector2(100, 500), Vector2(500, 500)])]
	geometry.road_bridges = [{"road": 0, "interval": Vector2(320, 380)}]
	var bridge := State.FeatureData.new()
	bridge.kind = "bridge"
	bridge.track_id = 7
	bridge.offset = 400.0
	bridge.half_length = 60.0
	geometry.features.append(bridge)
	return geometry


## A crossing at the fixture's road under the rail bridge.
func _cache_crossing(id: int, direction: Vector2) -> State.FeatureData:
	var crossing := State.FeatureData.new()
	crossing.id = id
	crossing.kind = "crossing"
	crossing.track_id = 7
	crossing.offset = 400.0
	crossing.road_origin = Vector2(400, 260)
	crossing.road_direction = direction
	return crossing


## Warms the shared fixture, then changes exactly one configure input. The changed
## input must miss the cache; the caller checks the recomputed height afterwards.
func _cache_change_miss(infra, renderer, base, base_crossings: Array,
		changed, changed_crossings: Array, label: String) -> void:
	infra.configure(renderer, base, base_crossings)
	var misses: int = infra.configure_cache_misses
	infra.configure(renderer, changed, changed_crossings)
	_check(infra.configure_cache_misses == misses + 1, label)


## A change of only landscape, season or houses must reuse every derived rail,
## road and water height; any real change of those inputs must recompute them.
func _infrastructure_cache_checks(renderer) -> void:
	var infra = Infrastructure.new()
	infra.configure(renderer, _cache_geometry(), [])
	_check(infra.configure_cache_misses == 1 and infra.configure_cache_hits == 0, "The first infrastructure configure is a cache miss")
	var rail_before: float = infra.rail_height(7, 400.0)
	var road_before: float = infra.road_height(0, 350.0)
	_check(rail_before > 0.5 and is_equal_approx(road_before, Infrastructure.ROAD_HEIGHT), "The cache fixture builds a rail bridge and a road bridge")

	infra.configure(renderer, _cache_geometry(), [])
	_check(infra.configure_cache_hits == 1 and infra.configure_cache_misses == 1, "Identical geometry reuses the cached infrastructure")

	var scenery := _cache_geometry()
	scenery.landscape = {Vector2i(3, 3): "forest"}
	scenery.season = "winter"
	var house := State.FeatureData.new()
	house.kind = "house"
	house.transform = Transform2D(0.0, Vector2(200, 200))
	scenery.features.append(house)
	infra.configure(renderer, scenery, [])
	_check(infra.configure_cache_hits == 2 and infra.configure_cache_misses == 1, "A landscape, season or house change reuses the infrastructure")
	_check(is_equal_approx(infra.rail_height(7, 400.0), rail_before), "A clean scenery edit keeps the same bridge height")

	# The gate id and arm direction only belong to build(); the heights must survive.
	var crossing := _cache_crossing(99, Vector2.RIGHT)
	var other_crossing := _cache_crossing(100, Vector2.DOWN)
	infra.configure(renderer, _cache_geometry(), [crossing])
	var tight: float = infra.rail_height(7, 340.0)
	var hits: int = infra.configure_cache_hits
	infra.configure(renderer, _cache_geometry(), [other_crossing])
	_check(infra.configure_cache_hits == hits + 1 and infra.crossings[0] == other_crossing and is_equal_approx(infra.rail_height(7, 340.0), tight), "A crossing id or gate direction change reuses the heights and refreshes crossings")

	var base := _cache_geometry()
	infra.configure(renderer, base, [])
	var road_plain: float = infra.road_height(0, 350.0)
	var without_bridge := _cache_geometry()
	without_bridge.road_bridges.clear()
	_cache_change_miss(infra, renderer, base, [], without_bridge, [], "Removing a road bridge misses the cache")
	_check(is_equal_approx(road_plain, Infrastructure.ROAD_HEIGHT) and is_zero_approx(infra.road_height(0, 350.0)), "Removing a road bridge drops the road deck")

	base = _cache_geometry()
	var with_lake := _cache_geometry()
	with_lake.lakes = [PackedVector2Array([Vector2(300, 230), Vector2(410, 230), Vector2(410, 290), Vector2(300, 290)])]
	infra.configure(renderer, base, [])
	road_plain = infra.road_height(0, 350.0)
	_cache_change_miss(infra, renderer, base, [], with_lake, [], "Adding a lake under the road bridge misses the cache")
	_check(infra.road_height(0, 350.0) > road_plain + 0.5, "A lake under the road bridge raises the deck")

	base = _cache_geometry()
	var with_walkway := _cache_geometry()
	with_walkway.walkways = [PackedVector2Array([Vector2(300, 0), Vector2(500, 0)])]
	infra.configure(renderer, base, [])
	rail_before = infra.rail_height(7, 400.0)
	_cache_change_miss(infra, renderer, base, [], with_walkway, [], "Adding a footpath under the rail bridge misses the cache")
	_check(infra.rail_height(7, 400.0) > rail_before + 0.3, "A footpath under the rail bridge raises the deck")

	base = _cache_geometry()
	var moved_road := _cache_geometry()
	moved_road.roads = [PackedVector2Array([Vector2(0, 0), Vector2(800, 0)])]
	infra.configure(renderer, base, [])
	rail_before = infra.rail_height(7, 400.0)
	_cache_change_miss(infra, renderer, base, [], moved_road, [], "Moving a road under the rail bridge misses the cache")
	_check(infra.rail_height(7, 400.0) > rail_before + 0.5, "Moving a road under the rail bridge raises the deck")

	base = _cache_geometry()
	var moved_track := _cache_geometry()
	var moved_curve := Curve2D.new()
	moved_curve.bake_interval = 4.0
	for x in [0.0, 400.0, 800.0]: moved_curve.add_point(Vector2(x, 260))
	moved_track.tracks[0].curve = moved_curve
	infra.configure(renderer, base, [])
	rail_before = infra.rail_height(7, 400.0)
	_cache_change_miss(infra, renderer, base, [], moved_track, [], "Moving the track onto a road misses the cache")
	_check(infra.rail_height(7, 400.0) > rail_before + 0.5, "Moving the track onto a road raises its bridge")

	base = _cache_geometry()
	var moved_bridge := _cache_geometry()
	moved_bridge.features[0].offset = 700.0
	infra.configure(renderer, base, [])
	rail_before = infra.rail_height(7, 400.0)
	_cache_change_miss(infra, renderer, base, [], moved_bridge, [], "Moving a rail bridge feature misses the cache")
	_check(infra.rail_height(7, 400.0) < rail_before - 0.1 and infra.rail_height(7, 700.0) > 0.3, "Moving the rail bridge moves its deck")

	base = _cache_geometry()
	var longer_bridge := _cache_geometry()
	longer_bridge.features[0].half_length = 120.0
	infra.configure(renderer, base, [])
	var old_edge: float = infra.rail_height(7, 290.0)
	_cache_change_miss(infra, renderer, base, [], longer_bridge, [], "Extending a rail bridge misses the cache")
	_check(infra.rail_height(7, 290.0) > old_edge + 0.3, "Extending the rail bridge raises the deck at its old edge")

	base = _cache_geometry()
	var with_crossing := _cache_geometry()
	var new_crossing := _cache_crossing(99, Vector2.RIGHT)
	infra.configure(renderer, base, [])
	rail_before = infra.rail_height(7, 340.0)
	_cache_change_miss(infra, renderer, base, [], with_crossing, [new_crossing], "Adding a crossing misses the cache")
	_check(not infra.road_levels.is_empty() and infra.rail_height(7, 340.0) < rail_before, "A new crossing tightens the rail bridge")

	infra.configure(renderer, base, [])
	var bridge_height: float = infra.rail_height(7, 400.0)
	infra.clear_cache()
	var cold_misses: int = infra.configure_cache_misses
	infra.configure(renderer, base, [])
	_check(infra.configure_cache_misses == cold_misses + 1 and is_equal_approx(infra.rail_height(7, 400.0), bridge_height), "clear_cache() recomputes unchanged data with the same bridge height")

	var alias := _cache_geometry()
	infra.configure(renderer, alias, [])
	var misses_now: int = infra.configure_cache_misses
	var road_points: PackedVector2Array = alias.roads[0]
	road_points[0] = Vector2(-50, 260)
	alias.roads[0] = road_points
	infra.configure(renderer, alias, [])
	_check(infra.configure_cache_misses == misses_now + 1, "Mutating a road path after configure() cannot fake a cache hit")

	var lake_alias := _cache_geometry()
	lake_alias.lakes = [PackedVector2Array([Vector2(300, 230), Vector2(410, 230), Vector2(410, 290), Vector2(300, 290)])]
	infra.configure(renderer, lake_alias, [])
	misses_now = infra.configure_cache_misses
	var lake_points: PackedVector2Array = lake_alias.lakes[0]
	lake_points[1] = lake_points[1] + Vector2(20, 0)
	lake_alias.lakes[0] = lake_points
	infra.configure(renderer, lake_alias, [])
	_check(infra.configure_cache_misses == misses_now + 1, "Mutating a lake path after configure() cannot fake a cache hit")

	var track_alias := _cache_geometry()
	infra.configure(renderer, track_alias, [])
	misses_now = infra.configure_cache_misses
	track_alias.tracks[0].curve.set_point_position(1, Vector2(400, 40))
	infra.configure(renderer, track_alias, [])
	_check(infra.configure_cache_misses == misses_now + 1, "Mutating a track curve after configure() cannot fake a cache hit")


## A one-cell landscape edit through WorldView must reuse a real bridge deck.
func _landscape_bridge_cache_checks(view) -> void:
	var state = _world.world_state
	var original_bridges: Array = state.road_bridges.duplicate(true)
	var cells: Dictionary = state.landscape_cells
	var cell := Vector2i(14, 11)
	var had_cell: bool = cells.has(cell)
	var original_kind: String = cells.get(cell, "")
	state.road_bridges.append({"road": 0, "interval": Vector2(640, 760)})
	state.notify_edited()
	await view.ensure_built(state, true)
	var infra = view.infrastructure
	var deck: float = infra.road_height(0, 700.0)
	_check(is_equal_approx(deck, Infrastructure.ROAD_HEIGHT), "The landscape fixture builds a road bridge deck")
	var hits: int = infra.configure_cache_hits
	var misses: int = infra.configure_cache_misses
	cells[cell] = "field" if original_kind == "forest" else "forest"
	state.notify_edited()
	await view.ensure_built(state, true)
	_check(infra.configure_cache_hits > hits and infra.configure_cache_misses == misses, "A one-cell landscape edit reuses the infrastructure")
	_check(is_equal_approx(infra.road_height(0, 700.0), deck), "A one-cell landscape edit keeps the bridge deck height")
	state.road_bridges.clear()
	for bridge in original_bridges: state.road_bridges.append(bridge)
	if had_cell: cells[cell] = original_kind
	else: cells.erase(cell)
	state.notify_edited()
	await view.ensure_built(state, true)


## A world with no cached scenery regions (no landscape cells, no meadow) stays
## warm: only an explicit cold rebuild may clear the infrastructure cache.
func _cold_rebuild_cache_checks(view) -> void:
	var infra = view.infrastructure
	var original_meadow: bool = view.meadow_enabled
	var original_cells: Dictionary = _world.world_state.landscape_cells.duplicate()
	var original_season: String = _world.world_state.season
	# The benchmark's cold signal: an externally cleared region cache.
	_check(not view.scenery._chunk_cache.is_empty(), "The warm world has cached scenery regions")
	var external_misses: int = infra.configure_cache_misses
	view.scenery._chunk_cache.clear()
	await view.rebuild(_world.world_state)
	_check(infra.configure_cache_misses == external_misses + 1, "An external region clear recomputes the infrastructure once")
	var warm_hits: int = infra.configure_cache_hits
	await view.rebuild(_world.world_state)
	_check(infra.configure_cache_hits == warm_hits + 1 and infra.configure_cache_misses == external_misses + 1, "A normal rebuild after an external cold start reuses the infrastructure")
	view.meadow_enabled = false
	_world.world_state.landscape_cells.clear()
	_world.world_state.notify_edited()
	var cold_misses: int = infra.configure_cache_misses
	await view.rebuild(_world.world_state, true)
	_check(infra.configure_cache_misses == cold_misses + 1, "An explicit cold rebuild recomputes the infrastructure once")
	_check(view.scenery._chunk_cache.is_empty(), "A world without landscape regions leaves the scenery cache empty")
	warm_hits = infra.configure_cache_hits
	await view.rebuild(_world.world_state)
	_check(infra.configure_cache_hits == warm_hits + 1 and infra.configure_cache_misses == cold_misses + 1, "A normal rebuild after an explicit cold start reuses the infrastructure")
	var cache_hits: int = infra.configure_cache_hits
	var cache_misses: int = infra.configure_cache_misses
	var track = infra.geometry.tracks[0]
	var rail_height: float = infra.rail_height(track.id, track.length() * 0.5)
	_world.world_state.season = "winter" if original_season != "winter" else "summer"
	_world.world_state.notify_edited()
	await view.ensure_built(_world.world_state, true)
	_check(infra.configure_cache_hits > cache_hits and infra.configure_cache_misses == cache_misses, "A season-only rebuild without landscape regions reuses the infrastructure")
	_check(is_equal_approx(infra.rail_height(track.id, track.length() * 0.5), rail_height), "A season-only rebuild keeps the same heights")
	view.meadow_enabled = original_meadow
	_world.world_state.landscape_cells.clear()
	for cell in original_cells: _world.world_state.landscape_cells[cell] = original_cells[cell]
	_world.world_state.season = original_season
	_world.world_state.notify_edited()
	await view.ensure_built(_world.world_state, true)


## The unmerged gravel bed of the built world, or null.
func _ballast_bed(view) -> MeshInstance3D:
	for node in view.static_root.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or node.mesh.get_surface_count() == 0: continue
		var material = node.get_active_material(0)
		if material is StandardMaterial3D and material.albedo_texture != null and material.albedo_texture.resource_path.contains("ballast"): return node
	return null


## Review regressions for the time/sky fixes (findings 1–4), appended
## as one new function for an easy merge: (1) a day wrap under a held
## seasonal date rolls the civil date and keeps the JD monotonic with
## `season_auto` on and off; (2) the sky panel formats sunrise/sunset
## with the offset of the event instant on both 2026 DST days;
## (4) a 150 s real-clock leap (past the unified 120 s threshold,
## below the former 180 s JD threshold) flags exactly one jump.
func _time_sky_fix_checks() -> void:
	var SunMoon = preload("res://scripts/astronomy/sun_moon.gd")
	var SkyMath = preload("res://scripts/astronomy/sky_math.gd")
	var SkyTime = preload("res://scripts/astronomy/sky_time.gd")
	var time = _world.sky_state.time
	_world.sky_state.time_mode = "game"
	_world.sky_state.latitude_deg = 49.0
	_world.sky_state.longitude_deg = 16.0
	_world.sky_state.seasonal_day_length = false
	_world._set_season("summer")
	_world.set_day_auto(true, 10)
	# (1) Wrap with season_auto held at a fixed fraction (the seasonal
	# date does not move during the wrap): JD must cross monotonically.
	_world._set_season_auto(true)
	_world._season_auto_remaining = _world.season_auto_interval_seconds() * 0.5
	time.day_date_offset = 0
	_world._day_events_key = ""
	_world._day_progress = 0.999
	time.set_clock_progress(0.999)
	_world._refresh_day_light(true)
	var jd_before: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var date_before: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.advance_day_clock(6.0)
	var jd_after: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var date_after: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var shifted_fields := SkyMath.calendar_from_julian_date(SkyMath.julian_date(int(date_before[0]), int(date_before[1]), int(date_before[2]), 12, 0, 0.0, 0) + 1.0)
	var expect_next := [int(shifted_fields["year"]), int(shifted_fields["month"]), int(shifted_fields["day"])]
	_check(jd_after > jd_before and (jd_after - jd_before) * 86400.0 < 7200.0 and date_after == expect_next and time.day_date_offset == 0,
		"Day wrap under held season_auto rolls the date and keeps the JD monotonic (step %.1f s, offset %d)" % [(jd_after - jd_before) * 86400.0, time.day_date_offset])
	# Same wrap without season_auto (the control case of the same rule).
	_world._set_season_auto(false)
	time.day_date_offset = 0
	_world._day_events_key = ""
	_world._day_progress = 0.999
	time.set_clock_progress(0.999)
	_world._refresh_day_light(true)
	jd_before = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.advance_day_clock(6.0)
	jd_after = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(jd_after > jd_before and (jd_after - jd_before) * 86400.0 < 7200.0 and time.day_date_offset == 0,
		"Day wrap without season_auto rolls the date and keeps the JD monotonic (step %.1f s)" % ((jd_after - jd_before) * 86400.0))
	# (1b) Review fix3 P1: the FIRST NORMAL frame (`_process`, not the
	# forced `advance_day_clock`) after a wrap must already resolve
	# against the new date's events. The sample timer is held below
	# the 250 ms sampling gate, so no `_refresh_day_light` runs in
	# this frame: if the wrap only published progress+date and left
	# the events for the next sample, this frame would resolve the
	# new ~0 progress against the old boundaries and land almost a
	# day in the past.
	_world._set_season_auto(false)
	time.day_date_offset = 0
	_world._day_events_key = ""
	_world._day_progress = 0.99
	time.set_clock_progress(0.99)
	_world._refresh_day_light(true)
	_world._day_progress = 0.9999
	time.set_clock_progress(0.9999)
	var frame_before: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_sample_timer = 0.0
	_world._day_snap = false
	_world._process(0.1)
	var frame_after: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(frame_after > frame_before and (frame_after - frame_before) * 86400.0 < 600.0 and time.day_date_offset == 0,
		"First normal _process frame after the wrap publishes new events atomically (step %.1f s, offset %d)" % [(frame_after - frame_before) * 86400.0, time.day_date_offset])
	# (2b) Review fix3 P1: several whole seasons with the automatic
	# day at 10 min — the JD never runs backwards and the civil date
	# stays inside the running season's window ± 1 day at every
	# sample (the former cumulative wrap offset drifted out of the
	# window across season transitions). The preview override
	# shortens one season to 120 s so the run covers many seasons
	# and day wraps; the production ratio is wider still (slowest
	# season 20 min vs fastest day 10 min ≈ 45 seasonal days per
	# day cycle).
	var saved_override: float = _world.season_cycle_override_seconds
	var saved_cycle_year: int = time._cycle_year
	var saved_last_season: String = time._last_season
	_world.season_cycle_override_seconds = 120.0
	_world._set_season("spring")
	_world._set_season_auto(true)
	_world.set_day_auto(true, 10)
	time.day_date_offset = 0
	_world._day_events_key = ""
	_world._refresh_day_light(true)
	var drift_prev := -INF
	var drift_ok := true
	var drift_detail := ""
	var drift_seasons: Dictionary = {}
	var drift_wraps := 0
	var drift_prev_progress: float = _world._day_progress
	for step in 60:
		_world.advance_season_cycle(60.0)
		_world.advance_day_clock(60.0)
		if _world._day_progress < drift_prev_progress - 0.5:
			drift_wraps += 1
		drift_prev_progress = _world._day_progress
		drift_seasons[_world._season] = true
		var drift_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		if drift_jd < drift_prev - 1e-7:
			drift_ok = false
			drift_detail = "JD backwards at step %d" % step
			break
		drift_prev = drift_jd
		var drift_window: Dictionary = time._season_window_jd(_world._season, time.anchor_year + time._cycle_year)
		var drift_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
		var drift_noon := SkyMath.julian_date(int(drift_date[0]), int(drift_date[1]), int(drift_date[2]), 12, 0, 0.0, 0)
		var drift_base: Array = time._base_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
		var drift_dev := drift_noon - SkyMath.julian_date(int(drift_base[0]), int(drift_base[1]), int(drift_base[2]), 12, 0, 0.0, 0)
		if drift_dev > 1.0 + 1e-6 or drift_dev < -1e-6:
			drift_ok = false
			drift_detail = "used date %.1f days from seasonal date at step %d (drift)" % [drift_dev, step]
			break
		if drift_noon < float(drift_window["start"]) - 1.0 or drift_noon > float(drift_window["end"]) + 1.0:
			drift_ok = false
			drift_detail = "date %s outside %s window +/-1 day at step %d" % [str(drift_date), _world._season, step]
			break
	_check(drift_ok and drift_seasons.size() == 4 and drift_wraps >= 4,
		"Season-auto drift: monotonic JD and date in window over several seasons at 10-min day (seasons %d, wraps %d, %s)" % [drift_seasons.size(), drift_wraps, drift_detail])
	_world.season_cycle_override_seconds = saved_override
	_world._set_season_auto(false)
	# The drift run legitimately advanced the season-cycle year
	# (winter -> spring wraps in SkyTime); restore it so the DST
	# panel cases below stay in 2026 as they set up to be.
	time._cycle_year = saved_cycle_year
	time._last_season = saved_last_season
	# (1c) Review fix3 corrected rule at Main level: the SECOND and
	# THIRD wraps under season_auto (20-min summer, 10-min day) on
	# adjacent NORMAL `_process` frames (sample timer held below the
	# sampling gate). Between stages the seasonal remaining jumps
	# forward to simulate the seasonal date advancing during the
	# cycle; the former wrap-assigned pin rewound the used date at
	# wrap 2 and sent the JD back almost a day. Each stage: remaining
	# -> seasonal date, expected used date after the wrap frame.
	_world._set_season("summer")
	_world._set_season_auto(true)
	_world._set_season_auto_minutes(20)
	_world.set_day_auto(true, 10)
	time.day_date_offset = 0
	_world._day_events_key = ""
	var floor_ok := true
	var floor_detail := ""
	var floor_stages := [
		[900.0, [2026, 6, 25]],
		[285.0, [2026, 8, 11]],
		[156.0, [2026, 8, 21]],
	]
	for stage in floor_stages:
		_world._season_auto_remaining = float(stage[0])
		_world._day_progress = 0.9999
		time.set_clock_progress(0.9999)
		_world._day_events_key = ""
		_world._refresh_day_light(true)
		var floor_jd_before: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_world._day_sample_timer = 0.0
		_world._day_snap = false
		_world._process(0.1)
		var floor_jd_after: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		var floor_date_now: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
		if not (floor_jd_after > floor_jd_before and (floor_jd_after - floor_jd_before) * 86400.0 < 600.0 and floor_date_now == stage[1]):
			floor_ok = false
			floor_detail = "remaining %s: step %.1f s, date %s (want %s)" % [str(stage[0]), (floor_jd_after - floor_jd_before) * 86400.0, str(floor_date_now), str(stage[1])]
			break
	_check(floor_ok, "Second/third wraps under season_auto stay monotonic on normal frames (20-min summer, 10-min day; %s)" % floor_detail)
	# (2c) Turning season_auto OFF mid-summer is a season-date source
	# change: the cycle floor resets to the new (mid-season) date, so
	# the next wrap lands one day past mid-season instead of jumping
	# weeks forward from the flowing seasonal date. A manual season
	# pick resets the same way (used date = new seasonal base).
	_world._set_season("summer")
	_world._set_season_auto(true)
	_world._season_auto_remaining = 240.0
	_world._day_events_key = ""
	_world._day_progress = 0.9999
	time.set_clock_progress(0.9999)
	_world._refresh_day_light(true)
	_world._day_sample_timer = 0.0
	_world._day_snap = false
	_world._process(0.1)
	var reset_date_auto: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._set_season_auto(false)
	_world._day_events_key = ""
	_world._day_progress = 0.9999
	time.set_clock_progress(0.9999)
	_world._refresh_day_light(true)
	var reset_jd_before: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_sample_timer = 0.0
	_world._day_snap = false
	_world._process(0.1)
	var reset_jd_after: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var reset_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(reset_date_auto == [2026, 8, 14] and reset_date == [2026, 7, 18] and reset_jd_after > reset_jd_before and (reset_jd_after - reset_jd_before) * 86400.0 < 600.0,
		"Turning season_auto off resets the cycle floor (auto date %s, after off+wrap %s, step %.1f s)" % [str(reset_date_auto), str(reset_date), (reset_jd_after - reset_jd_before) * 86400.0])
	_world._set_season("winter")
	var pick_base: Array = time._base_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var pick_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(pick_date == pick_base, "Manual season pick resets the used date to the new seasonal base (%s vs %s)" % [str(pick_date), str(pick_base)])
	# Back to summer so the season-cycle tracking state matches the
	# pre-block state the DST panel cases below set up from (a winter
	# -> spring pick there would advance the cycle year).
	_world._set_season("summer")
	_world._set_season_auto_minutes(10)
	# (1d) Review fix3 point 1: the cycle floor governs only the game
	# source. A winter floor far in the future (2027-02-27)
	# must not pull a custom summer date back to winter events —
	# neither directly after switching the source fields, nor after
	# the preference funnel resets the floor.
	_world._set_season("winter")
	_world._set_day_phase("day")
	time.day_date_offset = 0
	time._cycle_floor = [2027, 2, 27]
	_world.sky_state.set_custom_datetime(2026, 6, 21, 12, 0, 0, 120)
	_world._day_events_key = ""
	# Through Morning and back: re-picking the same "day" phase alone
	# would not recompute the manual anchor.
	_world._set_day_phase("morning")
	_world._set_day_phase("day")
	var summer_events: Dictionary = SunMoon.sun_events(2026, 6, 21, 49.0, 16.0, 120, true)
	var custom_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((custom_jd - float(summer_events["transit_jd_utc"])) * 86400.0 + 7200.0) < 3.0, "Custom summer date anchors Day at summer transit despite winter floor")
	_world._apply_sky_preference()
	_world._set_day_phase("day")
	custom_jd = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((custom_jd - float(summer_events["transit_jd_utc"])) * 86400.0 + 7200.0) < 3.0, "Preference funnel keeps Day anchored at custom summer transit")
	_world.sky_state.time_mode = "game"
	_world._apply_sky_preference()
	var game_date1: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var game_base1: Array = time._base_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(game_date1 == game_base1, "Returning to game source starts from its seasonal date (floor reset at source change)")
	# (2d) Review fix3 point 2: undo that re-enables season_auto must
	# publish the FINAL state's Sun events before the first normal
	# frame. EntityState samples during apply with the pre-restart
	# countdown; the forced ensure+resample after the final floor
	# reset makes the stored events key match the final used date
	# immediately on undo return, and the next `_process` frame
	# across a wrap steps only minutes.
	var world2 = await TestSupport.fresh_world(self, null, true)
	world2.sky_state.time_mode = "game"
	world2.sky_state.latitude_deg = 49.0
	world2.sky_state.longitude_deg = 16.0
	world2._set_season("summer")
	world2._set_season_auto(true)
	world2._set_season_auto_minutes(20)
	world2._season_auto_remaining = 300.0
	world2.set_day_auto(true, 10)
	world2._refresh_day_light(true)
	world2._set_season_auto(false)
	var undo_pre_ok: bool = world2._season_auto == false
	world2._undo_last_track()
	var undo_date: Array = world2.sky_state.time.clock_civil_date(world2._season, world2._season_auto, world2._season_progress_for_sky())
	var undo_key: String = world2._day_key_for_date(undo_date)
	_check(undo_pre_ok and world2._season_auto and world2._day_events_key == undo_key, "Undo re-enabling season_auto publishes final events immediately (key %s vs %s, date %s)" % [world2._day_events_key, undo_key, str(undo_date)])
	world2._day_progress = 0.9999
	world2.sky_state.time.set_clock_progress(0.9999)
	var undo_jd_before: float = world2.sky_state.resolve_jd_utc(world2._season, world2._season_auto, world2._season_progress_for_sky())
	world2._day_sample_timer = 0.0
	world2._day_snap = false
	world2._process(0.1)
	var undo_jd_after: float = world2.sky_state.resolve_jd_utc(world2._season, world2._season_auto, world2._season_progress_for_sky())
	_check(undo_jd_after > undo_jd_before and (undo_jd_after - undo_jd_before) * 86400.0 < 600.0, "First normal frame after undo uses the new boundaries (step %.1f s)" % ((undo_jd_after - undo_jd_before) * 86400.0))
	world2.queue_free()
	await process_frame
	await process_frame
	_world._set_season("summer")
	# (2) Panel DST formatting: spring-forward morning (displayed CET,
	# sunrise already CEST) and fall-back day (displayed early CEST,
	# sunset already CET). Expected texts are computed independently
	# from the events with the EU offset at the event instant.
	for dst_case in [
		["spring", 0.3098, 0.03, 2026, 3, 29, "sunrise_jd_utc", "sunrise"],
		["autumn", 0.599, 0.01, 2026, 10, 25, "sunset_jd_utc", "sunset"],
	]:
		_world._set_season(dst_case[0])
		_world._set_season_auto(true)
		_world._season_auto_remaining = _world.season_auto_interval_seconds() * (1.0 - float(dst_case[1]))
		time.day_date_offset = 0
		_world._day_events_key = ""
		_world._day_progress = float(dst_case[2])
		time.set_clock_progress(float(dst_case[2]))
		_world._refresh_day_light(true)
		var status: Dictionary = _world.sky_panel_status()
		var dst_events: Dictionary = SunMoon.sun_events(int(dst_case[3]), int(dst_case[4]), int(dst_case[5]), 49.0, 16.0, 60, true)
		var event_jd := float(dst_events[dst_case[6]])
		var event_offset: int = SkyTime.eu_dst_offset_minutes_at_jd(event_jd)
		var event_fields := SkyMath.calendar_from_julian_date(event_jd + float(event_offset) / 1440.0)
		var expect_text := "%02d:%02d" % [int(event_fields["hour"]), int(event_fields["minute"])]
		_check(int(event_fields["day"]) == int(dst_case[5]) and String(status[dst_case[7]]) == expect_text,
			"Panel %s on the %s DST day uses the event offset (%s, expect %s)" % [dst_case[7], dst_case[0], str(status[dst_case[7]]), expect_text])
	# (4) Unified jump threshold: a 150 s leap of the injected real
	# clock is past 120 s (the shared threshold) but below the former
	# 180 s JD threshold — the sample must flag exactly one new jump.
	_world._set_season_auto(false)
	_world.sky_state.time_mode = "real"
	var leap_holder := {"unix": float(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 7, "day": 15, "hour": 12, "minute": 0, "second": 0}))}
	_world.sky_state.time.real_now_provider = func(): return float(leap_holder["unix"])
	_world.set_day_auto(true, 10)
	_world._day_last_real_unix = 0.0
	_world._day_snap = false
	_world.advance_day_clock(1.0)
	var jump_id0: int = _world._day_jump_id
	leap_holder["unix"] = float(leap_holder["unix"]) + 150.0
	_world.advance_day_clock(1.0)
	_check(bool(_world.world_state.day_light_sample.get("time_jump", false)) and _world._day_jump_id == jump_id0 + 1 and not _world._day_snap,
		"150 s real leap flags one unified time jump (id %d -> %d)" % [jump_id0, _world._day_jump_id])
	_world.sky_state.time.real_now_provider = Callable()
	_world.sky_state.time_mode = "game"
	_world._set_day_phase("day")
	_world._set_season("summer")


## Panel DST in every time source (regression): the Obloha status
## formats sunrise/sunset with the offset valid at the EVENT instant
## on both 2026 transition days, for the real (injected now + EU
## system zone, no per-instant offset provider) and hybrid
## sources — the game source is covered in `_time_sky_fix_checks`.
## A custom source with an explicit offset formats verbatim with
## the entered offset instead (review P2).
## Also: a hybrid day wrap at Main level rolls the date and
## publishes the new events in the same step, and switching the
## automatic day off lands in manual mode at the same instant.
func _dst_panel_modes_checks() -> void:
	var SunMoon = preload("res://scripts/astronomy/sun_moon.gd")
	var SkyMath = preload("res://scripts/astronomy/sky_math.gd")
	var SkyTime = preload("res://scripts/astronomy/sky_time.gd")
	var time = _world.sky_state.time
	_world.sky_state.latitude_deg = 49.0
	_world.sky_state.longitude_deg = 16.0
	_world.sky_state.seasonal_day_length = false
	_world._set_season("summer")
	_world._set_season_auto(false)
	time.system_zone_provider = func() -> Dictionary: return {"bias": 60, "name": "Central Europe Standard Time"}
	var event_text := func(events: Dictionary, key: String) -> String:
		var event_jd := float(events[key])
		var fields := SkyMath.calendar_from_julian_date(event_jd + float(SkyTime.eu_dst_offset_minutes_at_jd(event_jd)) / 1440.0)
		return "%02d:%02d" % [int(fields["hour"]), int(fields["minute"])]
	# Custom source with an explicit offset (review P2): the entered
	# offset applies verbatim — spring sunrise reads +01:00 and
	# autumn sunset reads +02:00, never the EU-rule counterpart.
	var fixed_text := func(events: Dictionary, key: String, offset_minutes: int) -> String:
		var event_jd := float(events[key])
		var fields := SkyMath.calendar_from_julian_date(event_jd + float(offset_minutes) / 1440.0)
		return "%02d:%02d" % [int(fields["hour"]), int(fields["minute"])]
	_world.sky_state.set_custom_datetime(2026, 3, 29, 0, 30, 0.0, 60)
	_world._set_day_phase("day")
	var custom_spring: Dictionary = _world.sky_panel_status()
	var spring_events: Dictionary = SunMoon.sun_events(2026, 3, 29, 49.0, 16.0, 60, false)
	_check(String(custom_spring["date"]) == "29. 3. 2026" and String(custom_spring["sunrise"]) == fixed_text.call(spring_events, "sunrise_jd_utc", 60),
		"Panel explicit custom spring: sunrise at the entered +01:00 (%s, expect %s)" % [str(custom_spring), fixed_text.call(spring_events, "sunrise_jd_utc", 60)])
	_world.sky_state.set_custom_datetime(2026, 10, 25, 0, 30, 0.0, 120)
	_world._set_day_phase("evening")
	var custom_autumn: Dictionary = _world.sky_panel_status()
	var autumn_events: Dictionary = SunMoon.sun_events(2026, 10, 25, 49.0, 16.0, 120, false)
	_check(String(custom_autumn["date"]) == "25. 10. 2026" and String(custom_autumn["sunset"]) == fixed_text.call(autumn_events, "sunset_jd_utc", 120),
		"Panel explicit custom autumn: sunset at the entered +02:00 (%s, expect %s)" % [str(custom_autumn), fixed_text.call(autumn_events, "sunset_jd_utc", 120)])
	# Explicit custom in automatic mode shows the entered civil
	# hour itself (22:30 at +01:00 in summer), not the EU reading.
	_world.sky_state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 60)
	_world.set_day_auto(true, 10)
	_world._refresh_day_light(true)
	var custom_summer: Dictionary = _world.sky_panel_status()
	_check(String(custom_summer["date"]) == "15. 7. 2026" and String(custom_summer["time"]) == "22:30",
		"Panel explicit custom summer auto: entered 22:30 at +01:00 (%s)" % str(custom_summer))
	# Implicit custom (review P2 round 2): fields entered without
	# an explicit offset — fresh-install defaults switched to
	# Vlastní untouched. Conversion and formatting share the EU
	# rule, so the entered hour shows as entered in summer AND
	# winter; the panel steppers then make it explicit.
	_world.sky_state.time.custom_offset_explicit = false
	_world.sky_state.utc_offset_minutes = 60
	_world.sky_state.custom_year = 2026
	_world.sky_state.custom_month = 7
	_world.sky_state.custom_day = 15
	_world.sky_state.custom_hour = 22
	_world.sky_state.custom_minute = 30
	_world.sky_state.custom_second = 0.0
	_world._refresh_day_light(true)
	var implicit_summer: Dictionary = _world.sky_panel_status()
	_check(String(implicit_summer["date"]) == "15. 7. 2026" and String(implicit_summer["time"]) == "22:30",
		"Panel implicit custom summer: entered 22:30 shows 22:30 (%s)" % str(implicit_summer))
	_world.sky_state.custom_month = 1
	_world._refresh_day_light(true)
	var implicit_winter: Dictionary = _world.sky_panel_status()
	_check(String(implicit_winter["date"]) == "15. 1. 2026" and String(implicit_winter["time"]) == "22:30",
		"Panel implicit custom winter: entered 22:30 shows 22:30 (%s)" % str(implicit_winter))
	_world.sky_state.custom_month = 3
	_world.sky_state.custom_day = 28
	_world._refresh_day_light(true)
	_world._sky_panel.open(_world)
	_world._sky_panel.press("custom_day_plus")
	var stepped_day: Dictionary = _world.sky_panel_status()
	_check(String(stepped_day["date"]) == "29. 3. 2026" and String(stepped_day["time"]) == "22:30" and _world.sky_state.time.custom_offset_explicit,
		"Panel custom day step across spring DST: explicit entered 22:30 on 29. 3. (%s)" % str(stepped_day))
	_world._sky_panel.press("custom_hour_plus")
	var stepped_hour: Dictionary = _world.sky_panel_status()
	_check(String(stepped_hour["time"]) == "23:30",
		"Panel custom hour step: entered 23:30 shows 23:30 (%s)" % str(stepped_hour))
	_world._sky_panel.close()
	# Real source with injected now (no offset provider): the live
	# system bias must not rewrite the event across the transition.
	var real_holder := {"unix": SkyMath.unix_from_calendar(2026, 3, 29, 0, 30, 0.0, 0)}
	_world.sky_state.time_mode = "real"
	time.real_now_provider = func() -> float: return float(real_holder["unix"])
	_world.set_day_auto(true, 10)
	_world._refresh_day_light(true)
	var real_spring: Dictionary = _world.sky_panel_status()
	_check(real_spring["time"] == "01:30" and String(real_spring["sunrise"]) == event_text.call(spring_events, "sunrise_jd_utc"),
		"Panel real spring before the jump: CET display, CEST sunrise (%s, expect %s)" % [str(real_spring), event_text.call(spring_events, "sunrise_jd_utc")])
	real_holder["unix"] = SkyMath.unix_from_calendar(2026, 10, 25, 0, 30, 0.0, 0)
	_world._refresh_day_light(true)
	var real_autumn: Dictionary = _world.sky_panel_status()
	_check(real_autumn["time"] == "02:30" and String(real_autumn["sunset"]) == event_text.call(autumn_events, "sunset_jd_utc"),
		"Panel real autumn before the fall-back: CEST display, CET sunset (%s, expect %s)" % [str(real_autumn), event_text.call(autumn_events, "sunset_jd_utc")])
	# Hybrid source on both transition days.
	_world.sky_state.time_mode = "real_date_game_time"
	real_holder["unix"] = SkyMath.unix_from_calendar(2026, 3, 29, 12, 0, 0.0, 0)
	time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_events_key = ""
	_world._day_progress = 0.03
	time.set_clock_progress(0.03)
	_world._refresh_day_light(true)
	var hybrid_spring: Dictionary = _world.sky_panel_status()
	_check(String(hybrid_spring["date"]) == "29. 3. 2026" and String(hybrid_spring["sunrise"]) == event_text.call(spring_events, "sunrise_jd_utc"),
		"Panel hybrid spring: CEST sunrise on 29. 3. (%s, expect %s)" % [str(hybrid_spring), event_text.call(spring_events, "sunrise_jd_utc")])
	real_holder["unix"] = SkyMath.unix_from_calendar(2026, 10, 25, 12, 0, 0.0, 0)
	time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_events_key = ""
	_world._day_progress = 0.5
	time.set_clock_progress(0.5)
	_world._refresh_day_light(true)
	var hybrid_autumn: Dictionary = _world.sky_panel_status()
	_check(String(hybrid_autumn["date"]) == "25. 10. 2026" and String(hybrid_autumn["sunset"]) == event_text.call(autumn_events, "sunset_jd_utc"),
		"Panel hybrid autumn: CET sunset on 25. 10. (%s, expect %s)" % [str(hybrid_autumn), event_text.call(autumn_events, "sunset_jd_utc")])
	# Hybrid wrap at Main level: the date rolls and the new date's
	# events publish in the same step (no stale-boundary frame).
	real_holder["unix"] = SkyMath.unix_from_calendar(2026, 6, 19, 12, 0, 0.0, 0)
	time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_events_key = ""
	_world._day_progress = 0.999
	time.set_clock_progress(0.999)
	_world._refresh_day_light(true)
	var hybrid_date0: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var hybrid_jd0: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.advance_day_clock(6.0)
	var hybrid_jd1: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var hybrid_date1: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var hybrid_next_fields := SkyMath.calendar_from_julian_date(SkyMath.julian_date(int(hybrid_date0[0]), int(hybrid_date0[1]), int(hybrid_date0[2]), 12, 0, 0.0, 0) + 1.0)
	var hybrid_expect := [int(hybrid_next_fields["year"]), int(hybrid_next_fields["month"]), int(hybrid_next_fields["day"])]
	_check(hybrid_date1 == hybrid_expect and hybrid_jd1 > hybrid_jd0 and (hybrid_jd1 - hybrid_jd0) * 86400.0 < 7200.0
		and _world._day_events_key == _world._day_key_for_date(hybrid_date1),
		"Hybrid wrap at Main level rolls the date and publishes its events (step %.1f s)" % ((hybrid_jd1 - hybrid_jd0) * 86400.0))
	time.real_now_provider = Callable()
	time.system_zone_provider = Callable()
	# Automatic off: manual mode continues at the same instant.
	_world.sky_state.time_mode = "game"
	_world._set_season("summer")
	_world._set_day_phase("evening")
	_world._set_day_phase("day")
	_world.set_day_auto(true, 10)
	_world.advance_day_clock(120.0)
	var auto_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world.set_day_auto(false)
	var manual_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(not _world._day_auto and absf((manual_jd - auto_jd) * 86400.0) < 1.0,
		"Automatic off keeps the instant (step %.1f s)" % ((manual_jd - auto_jd) * 86400.0))
	_world.advance_day_clock(60.0)
	var flowed_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(absf((flowed_jd - manual_jd) * 86400.0 - 60.0) < 0.5, "Manual flow continues at 1x after automatic off")
	# Picking the derived phase by hand also only leaves automatic
	# mode — including the Night tail before solar midnight, where
	# the anchor used to land almost a day in the past.
	for keep_phase in ["day", "night"]:
		_world._set_day_phase("evening")
		_world._set_day_phase(keep_phase)
		_world.set_day_auto(true, 10)
		_world.advance_day_clock(30.0)
		var keep_jd0: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		var derived_phase: String = _world._day_phase
		_world._set_day_phase(derived_phase)
		var keep_jd1: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(derived_phase == keep_phase and not _world._day_auto and absf((keep_jd1 - keep_jd0) * 86400.0) < 1.0,
			"Picking the derived %s phase keeps the instant (step %.1f s)" % [keep_phase, (keep_jd1 - keep_jd0) * 86400.0])
	_world._set_day_phase("day")


## Review P1/P2 regressions: leaving automatic mode at the edges
## of the manual phase windows (deep winter Night past the window
## end, summer/winter phase edges) preserves the instant within
## one second — by cycle boundaries, not by window clamp; and the
## real/hybrid sources build 23/25 h civil windows on the 2026 DST
## transition days like formatting does.
func _auto_off_window_edge_checks() -> void:
	var SkyMath = preload("res://scripts/astronomy/sky_math.gd")
	var time = _world.sky_state.time
	_world.sky_state.time_mode = "game"
	_world.sky_state.latitude_deg = 49.0
	_world.sky_state.longitude_deg = 16.0
	_world.sky_state.seasonal_day_length = false
	time.real_now_provider = Callable()
	time.system_zone_provider = Callable()
	var place_auto_at := func(target_jd: float) -> float:
		var progress := time.progress_for_jd(target_jd)
		_world._day_progress = progress
		time.set_clock_progress(progress)
		_world._refresh_day_light(true)
		return _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	# [season, phase, offset seconds, expected derived phase] —
	# offset >= 0 lands that far past the manual window end,
	# < 0 that far before the anchor. The placement asserts below
	# prove the helper really reached the target JD in the
	# expected derived phase before each landing is measured.
	for edge in [
		["winter", "night", 5400.0, "night"],
		["winter", "night", 12600.0, "night"],
		["winter", "night", -1800.0, "night"],
		["summer", "morning", 120.0, "morning"],
		["summer", "morning", -900.0, "morning"],
		["summer", "day", 900.0, "evening"],
		["winter", "day", -900.0, "day"],
		["summer", "evening", 900.0, "evening"],
		["winter", "evening", -900.0, "evening"],
	]:
		_world._set_season_auto(false)
		_world._set_season(String(edge[0]))
		time.day_date_offset = 0
		_world._day_events_key = ""
		_world._set_day_phase("day" if String(edge[1]) == "evening" else "evening")
		_world._set_day_phase(String(edge[1]))
		var anchor: float = time.manual_anchor_jd()
		var window: float = time.manual_window_seconds()
		var offset_seconds := float(edge[2])
		var target_jd := anchor + ((window + offset_seconds) if offset_seconds >= 0.0 else offset_seconds) / 86400.0
		_world.set_day_auto(true, 10)
		# Normalize the cycle-date state to the anchor's own date
		# (enabling from the Night anchor leaves it shifted into
		# the previous cycle): placement and landing then share
		# the cycle containing the target. The one exception is
		# the Night before-anchor target, which lives in that
		# shifted previous cycle by construction.
		if not (String(edge[1]) == "night" and offset_seconds < 0.0):
			time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
			_world._day_events_key = ""
			_world._refresh_day_light(true)
		var placed_jd: float = place_auto_at.call(target_jd)
		_check(absf((placed_jd - target_jd) * 86400.0) < 2.0 and _world._day_phase == String(edge[3]),
			"Edge helper reached %s %s target (placed %.1f s off, derived %s, expect %s)" % [String(edge[0]), String(edge[1]), (placed_jd - target_jd) * 86400.0, _world._day_phase, String(edge[3])])
		_world.set_day_auto(false)
		var off_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(absf((off_jd - placed_jd) * 86400.0) < 1.0,
			"Auto off at %s %s edge keeps the instant (step %.1f s)" % [String(edge[0]), String(edge[1]), (off_jd - placed_jd) * 86400.0])
		_world.set_day_auto(true, 10)
		if not (String(edge[1]) == "night" and offset_seconds < 0.0):
			time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
			_world._day_events_key = ""
			_world._refresh_day_light(true)
		placed_jd = place_auto_at.call(target_jd)
		_check(absf((placed_jd - target_jd) * 86400.0) < 2.0 and _world._day_phase == String(edge[3]),
			"Edge helper reached %s %s target again (placed %.1f s off, derived %s, expect %s)" % [String(edge[0]), String(edge[1]), (placed_jd - target_jd) * 86400.0, _world._day_phase, String(edge[3])])
		_world._set_day_phase(_world._day_phase)
		var pick_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(not _world._day_auto and absf((pick_jd - placed_jd) * 86400.0) < 1.0,
			"Derived-phase pick at %s %s edge keeps the instant (step %.1f s)" % [String(edge[0]), String(edge[1]), (pick_jd - placed_jd) * 86400.0])
	# P1 (review round 2): picking the derived phase keeps the
	# automatic progress too — undo returns to automatic mode at
	# the same day_progress and instant (not the phase anchor),
	# redo lands back in manual at the same instant.
	_world.sky_state.time_mode = "game"
	_world._set_season_auto(false)
	_world._set_season("summer")
	time.day_date_offset = 0
	_world._day_events_key = ""
	_world._set_day_phase("evening")
	_world._set_day_phase("day")
	var day_anchor: float = time.manual_anchor_jd()
	_world.record_object_history = true
	_world.set_day_auto(true, 10)
	time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._day_events_key = ""
	_world._refresh_day_light(true)
	var progress_jd: float = place_auto_at.call(day_anchor + 14400.0 / 86400.0)
	var progress0: float = _world._day_progress
	_check(_world._day_phase == "day" and absf((progress_jd - day_anchor) * 86400.0 - 14400.0) < 2.0,
		"Progress helper reached late Day (derived %s)" % _world._day_phase)
	_world._set_day_phase(_world._day_phase)
	var picked_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(not _world._day_auto and absf((_world._day_progress - progress0)) < 0.000001 and absf((picked_jd - progress_jd) * 86400.0) < 1.0,
		"Derived-phase pick keeps day_progress %.6f and the instant (progress %f, step %.2f s)" % [progress0, _world._day_progress, (picked_jd - progress_jd) * 86400.0])
	_world._undo_last_track()
	var undo_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world._day_auto and absf((_world._day_progress - progress0)) < 0.000001 and absf((undo_jd - progress_jd) * 86400.0) < 1.0,
		"Undo of the derived-phase pick restores automatic progress and instant (progress %f, step %.2f s)" % [_world._day_progress, (undo_jd - progress_jd) * 86400.0])
	_world._redo_last_action()
	var redo_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(not _world._day_auto and absf((redo_jd - progress_jd) * 86400.0) < 1.0,
		"Redo of the derived-phase pick lands manual at the same instant (step %.2f s)" % ((redo_jd - progress_jd) * 86400.0))
	_world.record_object_history = false
	# P1 (review round 3): with `seasonal_day_length` the automatic
	# cycle spans exactly [midnight, midnight + 1 day), which can
	# run past the next solar midnight on dates whose midnight
	# span is shorter than a day (31 Aug: −18 s, 28 Feb: −11 s).
	# Picking the derived Night there must not roll the cycle
	# date: undo must resume automatic mode at the same JD.
	for cycle_case in [
		["summer", 91.0 / 92.0, true],
		["summer", 91.0 / 92.0, false],
		["winter", 89.0 / 90.0, true],
		["winter", 89.0 / 90.0, false],
	]:
		var cycle_season: String = String(cycle_case[0])
		var cycle_seasonal := bool(cycle_case[2])
		_world.sky_state.seasonal_day_length = cycle_seasonal
		_world.sky_state.time_mode = "game"
		time.day_date_offset = 0
		_world._set_season(cycle_season)
		_world._set_season_auto(true)
		# Remaining counts real seconds of the cycle interval.
		_world._season_auto_remaining = _world.season_auto_interval_seconds() * (1.0 - float(cycle_case[1]))
		_world._day_events_key = ""
		_world._set_day_phase("evening")
		_world._set_day_phase("night")
		_world.record_object_history = true
		_world.set_day_auto(true, 10)
		time.reset_cycle_floor(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_world._day_events_key = ""
		_world._refresh_day_light(true)
		var cycle_bounds: Array = time._current_boundaries()
		_check(not cycle_bounds.is_empty(), "Cycle-end case %s has boundaries" % cycle_season)
		var cycle_target := float(cycle_bounds[0]) + 1.0 - 5.0 / 86400.0 if cycle_seasonal else float(cycle_bounds[cycle_bounds.size() - 1]) - 300.0 / 86400.0
		var cycle_placed: float = place_auto_at.call(cycle_target)
		_check(absf((cycle_placed - cycle_target) * 86400.0) < 2.0 and _world._day_phase == "night",
			"Cycle-end helper reached %s target (seasonal=%s, placed %.1f s off, derived %s)" % [cycle_season, str(cycle_seasonal), (cycle_placed - cycle_target) * 86400.0, _world._day_phase])
		_world._set_day_phase(_world._day_phase)
		_world._undo_last_track()
		var cycle_undo_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(_world._day_auto and absf((cycle_undo_jd - cycle_placed) * 86400.0) < 1.0,
			"Undo at cycle end (%s, seasonal=%s) restores the same JD (step %.2f s)" % [cycle_season, str(cycle_seasonal), (cycle_undo_jd - cycle_placed) * 86400.0])
		_world._redo_last_action()
		var cycle_redo_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(not _world._day_auto and absf((cycle_redo_jd - cycle_placed) * 86400.0) < 1.0,
			"Redo at cycle end (%s, seasonal=%s) lands at the same JD (step %.2f s)" % [cycle_season, str(cycle_seasonal), (cycle_redo_jd - cycle_placed) * 86400.0])
		_world.record_object_history = false
	_world.sky_state.seasonal_day_length = false
	# EU civil windows for real and hybrid on both transition days.
	# The same _events_for_date cache serves explicit fixed-offset
	# custom and EU-rule sources back and forth: the window-rule
	# tag in the key must keep 24 h fixed windows apart from the
	# 23/25 h EU ones in BOTH directions.
	time.system_zone_provider = func() -> Dictionary: return {"bias": 60, "name": "Central Europe Standard Time"}
	var window_holder := {"unix": SkyMath.unix_from_calendar(2026, 3, 29, 12, 0, 0.0, 0)}
	time.real_now_provider = func() -> float: return float(window_holder["unix"])
	for day_case in [[2026, 3, 29, 120, 23.0], [2026, 10, 25, 60, 25.0]]:
		var case_date := [int(day_case[0]), int(day_case[1]), int(day_case[2])]
		window_holder["unix"] = SkyMath.unix_from_calendar(int(day_case[0]), int(day_case[1]), int(day_case[2]), 12, 0, 0.0, 0)
		# Fixed explicit custom first: seeds the shared cache with
		# a 24 h window at the same date+offset the EU sources key.
		_world.sky_state.set_custom_datetime(int(day_case[0]), int(day_case[1]), int(day_case[2]), 12, 0, 0.0, int(day_case[3]))
		var fixed_key: String = _world._day_key_for_date(case_date)
		var fixed_events: Dictionary = _world._events_for_date(case_date)
		var fixed_span := (float(fixed_events["day_end_jd_utc"]) - float(fixed_events["day_start_jd_utc"])) * 24.0
		_check(absf(fixed_span - 24.0) < 0.05,
			"Explicit custom civil day %d-%02d-%02d spans %.1f h (expect 24)" % [int(day_case[0]), int(day_case[1]), int(day_case[2]), fixed_span])
		for window_mode in ["real_date_game_time", "real"]:
			_world.sky_state.time_mode = window_mode
			var eu_key: String = _world._day_key_for_date(case_date)
			var day_events: Dictionary = _world._events_for_date(case_date)
			var span_hours := (float(day_events["day_end_jd_utc"]) - float(day_events["day_start_jd_utc"])) * 24.0
			_check(eu_key != fixed_key and absf(span_hours - float(day_case[4])) < 0.05,
				"%s civil day %d-%02d-%02d spans %.1f h (expect %.0f, key %s vs fixed %s)" % [window_mode, int(day_case[0]), int(day_case[1]), int(day_case[2]), span_hours, float(day_case[4]), eu_key, fixed_key])
		# Back to the fixed source: the EU entry must not shadow it.
		_world.sky_state.set_custom_datetime(int(day_case[0]), int(day_case[1]), int(day_case[2]), 12, 0, 0.0, int(day_case[3]))
		var back_events: Dictionary = _world._events_for_date(case_date)
		var back_span := (float(back_events["day_end_jd_utc"]) - float(back_events["day_start_jd_utc"])) * 24.0
		_check(absf(back_span - 24.0) < 0.05 and _world._day_key_for_date(case_date) == fixed_key,
			"Back to explicit custom civil day %d-%02d-%02d spans %.1f h (expect 24)" % [int(day_case[0]), int(day_case[1]), int(day_case[2]), back_span])
	time.real_now_provider = Callable()
	time.system_zone_provider = Callable()
	_world.sky_state.time_mode = "game"
	_world._set_season("summer")
	_world._set_day_phase("day")


## Performance regression (A7 measurement): a one-day season-date
## step under `season_auto` must never compute SunMoon events
## synchronously on the main thread after warm-up. The
## day-after-next prefetch keeps both neighbours of the new date
## ready: the current date from cache, the next neighbour from
## the finished worker task. Synchronous computation remains for
## multi-day jumps only (counted by `_day_events_sync_count`).
func _day_events_prefetch_checks() -> void:
	var time = _world.sky_state.time
	_world.sky_state.time_mode = "game"
	_world.sky_state.seasonal_day_length = false
	_world.sky_state.latitude_deg = 49.0
	_world.sky_state.longitude_deg = 16.0
	time.real_now_provider = Callable()
	time.real_offset_provider = Callable()
	time.system_zone_provider = Callable()
	_world.set_day_auto(false)
	_world._set_season("summer")
	_world._set_season_auto(true)
	var previous_override: float = _world.season_cycle_override_seconds
	_world.season_cycle_override_seconds = 1.0e9
	# Remaining counts real seconds of the cycle interval (with
	# the huge override the per-frame flow is negligible here).
	var interval_seconds := _world.season_auto_interval_seconds()
	_world._season_auto_remaining = interval_seconds * (1.0 - 10.5 / 92.0)
	_world._day_events_key = ""
	_world._refresh_day_light(true)
	# Warm-up: the first ensure may compute synchronously; wait
	# for the lookahead prefetch to finish, then count from zero.
	var wait_frames := 0
	while _world._day_prefetch_task != 0 and not WorkerThreadPool.is_task_completed(_world._day_prefetch_task) and wait_frames < 600:
		await process_frame
		wait_frames += 1
	_check(wait_frames < 600, "Warm-up day-after-next prefetch completes")
	var sync_after_warmup: int = _world._day_events_sync_count
	var date0: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(date0 == _world._shift_date(date0, 0), "Warm-up landed on a civil date")
	# Not-ready neighbour (deterministic via the hold): step the
	# season date by one day while the lookahead result is held
	# back — exactly one synchronous computation, the correct new
	# date publishes immediately, JD moves forward (never deferred,
	# so no date can be skipped by a following step).
	_world._day_prefetch_hold = true
	var sync_key0: String = _world._day_events_key
	var sync_jd0: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_world._season_auto_remaining -= interval_seconds / 92.0
	_world._refresh_day_light(true)
	var sync_jd1: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var sync_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world._day_events_sync_count == sync_after_warmup + 1 and _world._day_events_key == _world._day_key_for_date(sync_date) and _world._day_events_key != sync_key0 and sync_jd1 > sync_jd0,
		"Held prefetch at a one-day step: one synchronous computation, correct new date, JD forward (count %d, step %.1f s)" % [_world._day_events_sync_count, (sync_jd1 - sync_jd0) * 86400.0])
	_world._day_prefetch_hold = false
	_world._refresh_day_light(true)
	wait_frames = 0
	while _world._day_prefetch_task != 0 and not WorkerThreadPool.is_task_completed(_world._day_prefetch_task) and wait_frames < 600:
		await process_frame
		wait_frames += 1
	sync_after_warmup = _world._day_events_sync_count
	date0 = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	for step in 10:
		_world._season_auto_remaining -= interval_seconds / 92.0
		_world._refresh_day_light(true)
		var date_now: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
		_check(date_now == _world._shift_date(date0, step + 1) and _world._day_events_sync_count == sync_after_warmup,
			"One-day season step %d: date %s with no synchronous sun_events (sync count %d, warm-up %d)" % [step + 1, str(date_now), _world._day_events_sync_count, sync_after_warmup])
		wait_frames = 0
		while _world._day_prefetch_task != 0 and not WorkerThreadPool.is_task_completed(_world._day_prefetch_task) and wait_frames < 600:
			await process_frame
			wait_frames += 1
		# Second sample after completion (the production cadence):
		# publishes a date deferred in this step and starts the
		# following lookahead, which the next step then finds ready.
		_world._refresh_day_light(true)
		wait_frames = 0
		while _world._day_prefetch_task != 0 and not WorkerThreadPool.is_task_completed(_world._day_prefetch_task) and wait_frames < 600:
			await process_frame
			wait_frames += 1
	_check(wait_frames < 600, "Steady-state lookahead prefetch completes each step")
	# Fast key change (position) while a worker task still runs:
	# the last desired prefetch starts right after the old task
	# completes (desired key remembered, probed non-blockingly).
	_world.sky_state.latitude_deg = 48.25
	_world._refresh_day_light(true)
	var old_task: int = _world._day_prefetch_task
	_check(old_task != 0 and not WorkerThreadPool.is_task_completed(old_task), "Lookahead task is running at the new place for the position-change case")
	if old_task != 0 and not WorkerThreadPool.is_task_completed(old_task):
		_world.sky_state.latitude_deg = 49.0
		_world._refresh_day_light(true)
		var desired_key: String = _world._day_key_for_date(_world._shift_date(time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky()), 2))
		var pump_frames := 0
		while _world._day_prefetch_key != desired_key and pump_frames < 600:
			_world._refresh_day_light(true)
			await process_frame
			pump_frames += 1
		_check(_world._day_prefetch_key == desired_key and _world._day_prefetch_task != 0 and _world._day_prefetch_task != old_task,
			"Desired prefetch starts right after the old task completes (%d frames)" % pump_frames)
		_world._day_events_key = ""
		_world._refresh_day_light(true)
	# Manual phase pick and day rollover while the lookahead is
	# held back: both publish the correct date in the same step
	# (synchronous neighbour), JD monotonic, no skipped date.
	_world._day_prefetch_hold = true
	_world._season_auto_remaining -= interval_seconds / 92.0
	var pick_sync0: int = _world._day_events_sync_count
	_world._set_day_phase("night")
	var pick_date: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var pick_events: Dictionary = _world._events_for_date(pick_date)
	var pick_bounds: Array = time.cycle_boundaries(_world._events_for_date(_world._shift_date(pick_date, -1)), pick_events, _world._events_for_date(_world._shift_date(pick_date, 1)))
	var pick_jd: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world._day_events_key == _world._day_key_for_date(pick_date) and _world._day_events_sync_count == pick_sync0 + 1
		and not pick_bounds.is_empty() and absf((pick_jd - (float(pick_bounds[0]) - 5400.0 / 86400.0)) * 86400.0) < 1.0,
		"Manual Night pick with held prefetch publishes the new date at its anchor (sync +%d, key %s vs %s)" % [_world._day_events_sync_count - pick_sync0, _world._day_events_key, _world._day_key_for_date(pick_date)])
	_world.set_day_auto(true, 10)
	_world._day_progress = 0.999
	time.set_clock_progress(0.999)
	_world._refresh_day_light(true)
	var roll_date0: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var roll_jd0: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var roll_sync0: int = _world._day_events_sync_count
	_world.advance_day_clock(6.0)
	var roll_date1: Array = time.clock_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	var roll_jd1: float = _world.sky_state.resolve_jd_utc(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(roll_date1 == _world._shift_date(roll_date0, 1) and _world._day_events_key == _world._day_key_for_date(roll_date1)
		and _world._day_events_sync_count == roll_sync0 + 1 and roll_jd1 > roll_jd0 and (roll_jd1 - roll_jd0) * 86400.0 < 7200.0,
		"Day rollover with held prefetch publishes the next date atomically (sync +%d, step %.1f s)" % [_world._day_events_sync_count - roll_sync0, (roll_jd1 - roll_jd0) * 86400.0])
	_world._day_prefetch_hold = false
	_world.set_day_auto(false)
	_world.season_cycle_override_seconds = previous_override
	_world._set_season_auto(false)
	_world._set_season("summer")
	_world._day_events_key = ""
	_world._refresh_day_light(true)
