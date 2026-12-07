extends SceneTree
const Main := preload("res://scripts/main.gd")
const UploadProbe := preload("res://tools/upload_probe.gd")
const Support := preload("res://tests/test_support.gd")
const Walkways := preload("res://scripts/walkways.gd")
const MusicCatalog := preload("res://scripts/music_catalog.gd")
const CrossingRules := preload("res://scripts/walkway_crossings.gd")
const Action := Main.Toolbar.Action
var _world: Main
var _checks := 0
var _failures := 0
var _saved_buses: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# The audio buses belong to the process, not to a world: they are put back however the run ends.
	_saved_buses = _bus_levels()
	await _fresh()
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	var track = _world._tracks[0]
	var original = track.curve
	_tool(Action.REPAIR)
	_stroke([Vector2(450, 350), Vector2(520, 230), Vector2(700, 230), Vector2(800, 350)])
	_check(track.curve != original and _world._tracks.size() == 1, "Repair replaces middle of one route")
	_check(track.curve.sample_baked(100).distance_to(Vector2(300, 350)) < 0.1, "Repair preserves distant route geometry")
	var repaired = track.curve
	_world._undo_last_track()
	_check(track.curve == original, "Undo repair restores original resource")
	_world._redo_last_action()
	_check(track.curve == repaired, "Redo restores repaired curve")
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 350)])
	_check(_world._trains.size() == 1, "Place train after repair")
	_world._undo_last_track()
	_check(_world._trains.is_empty(), "Undo now removes train placement")
	_world._redo_last_action()
	_check(_world._trains.size() == 1 and _world._trains[0].stopped, "Redo restores parked train")
	_world._trains[0].set_process(false)
	_tool(Action.STATION)
	_stroke([Vector2(950, 240)])
	_check(_world._station != null and _world._cargo.size() == 5, "Station placement supplies cargo")
	var station = _world._station
	_world._undo_last_track()
	_check(_world._station == null and _world._cargo.is_empty(), "Undo removes placed station and its supplies")
	_world._redo_last_action()
	_check(_world._station == station and _world._cargo.size() == 5, "Redo restores station identity and cargo")
	Support.settle_animations(self)
	var crate = _world._cargo[0]
	var parent = crate.get_parent()
	_stroke([crate.global_position, Vector2(900, 520)])
	_check(crate.get_parent() == _world._cargo_layer, "Move cargo to meadow")
	_world._undo_last_track()
	_check(crate.get_parent() == parent, "Undo restores cargo parent")
	_world._redo_last_action()
	_check(crate.get_parent() == _world._cargo_layer and crate.position.distance_to(Vector2(900, 520)) < 0.01, "Redo restores cargo destination")
	_world._undo_last_track()
	_tool(Action.TRACK)
	_stroke([Vector2(200, 120), Vector2(600, 120)])
	_check(_world._redo_stack.is_empty(), "New edit discards redo branch")
	# Quick reuses a small integration route; Full/Play retain every scenario.
	var scenarios := [_shared_world_state, _directional_driving, _multiple_stations, _station_departure_modes,
		_station_sizes, _consists_and_people, _characters_and_menu, _landscape_painting,
		_landscape_clearance_index, _streams_and_bridges, _manual_road_bridges, _generated_world, _lake_building, _roads_and_junctions, _road_crossings, _road_protection,
		_personal_cars, _buses_and_stops, _bus_terminals, _gardens, _boats, _playgrounds, _house_doors, _parking_lots, _engine_depot, _car_passengers, _vehicle_turning, _forest_roads, _forest_junctions_and_bridges, _auto_trains, _station_helpers, _station_trips, _bus_trips, _terminal_trips, _auto_parking, _parking_backout_yields, _pulled_out_close_ahead, _detached_cars_are_not_obstacles, _turn_separating_then_closing, _turn_safe_clearance, _fuel_station, _walkways, _walkway_anchors, _walkway_geometry, _walkway_graph_regressions, _walkway_limits, _walkway_erase_laziness, _walkway_clearance, _walkway_road_crossings, _walkway_rail_crossings, _walkway_footbridges, _walkway_lake_guard, _walkway_crossing_budgets, _walkway_zebra_priority, _walking_presentation, _walking_trips, _transit_journeys, _walking_figures, _play_waits_for_footpath_home, _walking_arrival_safety, _undo_home_link, _walk_saved,_produce_takers, _platform_to_garden, _waiting_wave, _following_bends_and_passing, _traffic_with_overtaking, _tangent_loop_junction_traffic, _corner_dead_end_traffic, _world_upload, _upload_probe, _upload_probe_profile, _bus_traffic, _car_traffic, _slow_frame_traffic, _traffic_index_equivalence, _leader_reach_boundary, _presence_cache_external_changes, _lane_frame_equivalence, _crossing_gate_alignment, _close_crossing_traffic, _short_junction_gridlock, _junction_yield_recovery, _junction_right_of_way, _junction_signs, _junction_queue_regressions, _junction_left_turns, _junction_snapshot_races, _junction_round3, _junction_final, _junction_sign_editing, _junction_sign_review, _near_endpoint_gridlock, _parallel_road_traffic, _car_route_choices, _car_editing, _crossing_road_connections, _road_corridor_regressions, _road_single_layer, _road_contact_regressions, _crossing_cache_regressions, _building_under_vehicles, _hand_mode, _selection_timeout, _hand_carry_camera,
		_traffic_broadphase, _sound_and_music, _music_catalog, _seasonal_music, _music_playlists, _music_transitions, _music_loader, _music_widget, _audio_settings_panel, _audio_panel_narrow, _menu_touch_scroll, _environment_and_appearance, _structures_and_houses,
		_rotating_houses, _rock_clusters, _tunnel_resize_input, _train_in_hand, _train_transfer_safety, _train_capacity, _switch_motion_refresh, _short_network_approach,
		_pause_play, _switch_join_undo, _branch_network, _living_world, _traffic_regressions, _world_reset]
	if "--smoke" in OS.get_cmdline_user_args():
		scenarios = [_multiple_stations, _consists_and_people, _branch_network, _world_reset]
	if "--presence-only" in OS.get_cmdline_user_args(): scenarios = [_presence_cache_external_changes]
	if "--lane-only" in OS.get_cmdline_user_args(): scenarios = [_lane_frame_equivalence]
	if "--leader-only" in OS.get_cmdline_user_args(): scenarios = [_leader_reach_boundary]
	if "--junctions-only" in OS.get_cmdline_user_args(): scenarios = [_short_junction_gridlock, _junction_yield_recovery, _junction_right_of_way, _junction_signs, _junction_queue_regressions, _junction_left_turns, _junction_snapshot_races, _junction_round3, _junction_final, _junction_sign_editing, _junction_sign_review, _near_endpoint_gridlock]
	if "--signs-only" in OS.get_cmdline_user_args(): scenarios = [_junction_signs, _junction_sign_editing, _junction_sign_review]
	if "--left-turns-only" in OS.get_cmdline_user_args(): scenarios = [_junction_left_turns, _junction_snapshot_races, _junction_round3, _junction_final]
	if "--walkway-crossings-only" in OS.get_cmdline_user_args(): scenarios = [_walkway_road_crossings, _walkway_rail_crossings, _walkway_footbridges, _walkway_lake_guard, _walkway_crossing_budgets, _walkway_zebra_priority]
	if "--limits-only" in OS.get_cmdline_user_args(): scenarios = [_walkway_limits, _walkway_crossing_budgets]
	if "--streams-only" in OS.get_cmdline_user_args(): scenarios = [_streams_and_bridges]
	if "--terminal-only" in OS.get_cmdline_user_args(): scenarios = [_bus_terminals]
	if "--upload-only" in OS.get_cmdline_user_args(): scenarios = [_world_upload, _upload_probe, _upload_probe_profile]
	if "--playground-only" in OS.get_cmdline_user_args(): scenarios = [_playgrounds]
	if "--house-doors-only" in OS.get_cmdline_user_args(): scenarios = [_house_doors]
	if "--garden-only" in OS.get_cmdline_user_args(): scenarios = [_gardens]
	if "--boats-only" in OS.get_cmdline_user_args(): scenarios = [_boats]
	if "--transit-only" in OS.get_cmdline_user_args(): scenarios = [_transit_journeys]
	if "--vehicles-only" in OS.get_cmdline_user_args(): scenarios = [_vehicle_turning, _forest_roads, _forest_junctions_and_bridges, _auto_trains, _station_helpers, _station_trips, _waiting_wave, _following_bends_and_passing, _traffic_with_overtaking]
	if "--tangent-only" in OS.get_cmdline_user_args(): scenarios = [_tangent_loop_junction_traffic]
	if "--corner-only" in OS.get_cmdline_user_args(): scenarios = [_corner_dead_end_traffic]
	for scenario in scenarios: await scenario.call()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			Support.settle_animations(self)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--screenshot="))
		elif arg.begins_with("--tools-screenshot="):
			_tool(Action.REPAIR)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--tools-screenshot="))
		elif arg.begins_with("--narrow-screenshot="):
			root.size = Vector2i(320, 360)
			_tool(Action.ANIMAL)
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--narrow-screenshot="))
		elif arg.begins_with("--reset-screenshot="):
			_world._toolbar.activate(Action.RESET)
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var confirm_rect: Rect2 = _world._toolbar._buttons[Action.CONFIRM_RESET].get_global_rect()
			_check(Rect2(Vector2.ZERO, _world.get_viewport_rect().size).encloses(confirm_rect), "Reset choice fits rendered viewport")
			root.get_texture().get_image().save_png(arg.trim_prefix("--reset-screenshot="))
			_world._toolbar.cancel_reset()
		elif arg.begins_with("--wish-screenshot="):
			await _fresh()
			var base := arg.trim_prefix("--wish-screenshot=")
			_world._evening = false
			_tool(Action.COTTAGE)
			_stroke([Vector2(380, 330)])
			var cottage = _world._features[0]
			_tool(Action.PERSON)
			_stroke([cottage.exit_global()])
			_tool(Action.PERSON)
			_stroke([cottage.exit_global() + Vector2(46, 8)])
			_tool(Action.GARDEN)
			_stroke([Vector2(820, 330)])
			var plot = _world._features[1]
			var gardener = _world._cargo[1]
			var bed: Vector2 = plot.to_global(plot.Art.project(Vector3(plot.Art.BEDS[1].x, plot.Art.BEDS[1].y, 0)))
			_stroke([gardener.global_position, bed])
			plot.set_process(false)
			plot.step(2.2)
			_world._refresh_wishes()
			_world._set_view_anchor(Vector2(600, 330), Vector2(640, 330), 1.1)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(base.replace(".png", "-garden.png"))
			_world._features.erase(plot)
			plot.release_passengers()
			plot.hide()
			_tool(Action.PLAYGROUND)
			_stroke([Vector2(860, 330)])
			_world._refresh_wishes()
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(base.replace(".png", "-playground.png"))
		elif arg.begins_with("--wish-zoom-screenshot="):
			await _fresh()
			var base := arg.trim_prefix("--wish-zoom-screenshot=")
			_world._evening = false
			_tool(Action.COTTAGE)
			_stroke([Vector2(380, 330)])
			var cottage = _world._features[0]
			_tool(Action.PERSON)
			_stroke([cottage.exit_global()])
			_tool(Action.GARDEN)
			_stroke([Vector2(820, 330)])
			var plot = _world._features[1]
			_tool(Action.PERSON)
			var bed: Vector2 = plot.to_global(plot.Art.project(Vector3(plot.Art.BEDS[0].x, plot.Art.BEDS[0].y, 0)))
			_stroke([bed])
			plot.set_process(false)
			plot.step(2.5)
			_world._season = "winter"
			_world._apply_environment()
			_world.queue_redraw()
			for zoom in [1.0, 0.4]:
				_world._zoom_at(Vector2(640, 360), zoom)
				_world._set_view_anchor(Vector2(600, 330), Vector2(640, 330), zoom)
				_world._process(0.0)
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(base.replace(".png", "-%d.png" % int(zoom * 100)))
		elif arg.begins_with("--house-door-screenshot="):
			await _fresh()
			var target := arg.trim_prefix("--house-door-screenshot=")
			_world._evening = false
			_tool(Action.COTTAGE)
			_stroke([Vector2(520, 330)])
			_tool(Action.TOWNHOUSE)
			_stroke([Vector2(860, 330)])
			for spot in [Vector2(520, 500), Vector2(860, 520)]:
				_tool(Action.PERSON)
				_stroke([spot])
			var home = _world._features[0]
			var guest = _world._cargo[0]
			var visitor = _world._cargo[1]
			_stroke([guest.global_position, home.to_global(Vector2(0, -10))])
			Support.settle_animations(self)
			_world._set_view_anchor(Vector2(690, 380), Vector2(640, 330), 1.7)
			# A resident indoors, and a visitor carried towards the free house.
			var carry := Vector2(860, 400)
			_mouse(true, _screen(visitor.global_position))
			var motion := InputEventMouseMotion.new()
			motion.position = _screen(carry)
			root.push_input(motion, true)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(target.replace(".png", "-hint.png"))
			var over := InputEventMouseMotion.new()
			over.position = _screen(_world._features[1].to_global(Vector2(0, -10)))
			root.push_input(over, true)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(target.replace(".png", "-over.png"))
			_world._cancel_interaction()
			_tap_world(home.to_global(Vector2(0, -15)))
			for tween in get_processed_tweens(): tween.custom_step(0.45)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(target.replace(".png", "-walk.png"))
		elif arg.begins_with("--home-screenshot="):
			_world._evening = false
			_world._toolbar.set_evening(false)
			# A distant second line makes the fitted view clearly wider than the default.
			_world._pan_world(Vector2(-900, 200))
			var far := _world._screen_to_world(Vector2(300, 300))
			_tool(Action.TRACK)
			_stroke([far, far + Vector2(500, 120)])
			_world._return_to_railway()
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--home-screenshot="))
		elif arg.begins_with("--remove-screenshot="):
			var shown_station = _world._all_stations()[0]
			_world._evening = false
			_world._set_view_anchor(shown_station.global_position, Vector2(420, 380), 1.0)
			await process_frame
			var target := arg.trim_prefix("--remove-screenshot=")
			var grab: Vector2 = shown_station.to_global(Main.Station.BUILDING_CENTER)
			_mouse(true, _screen(grab))
			var bin_screen: Vector2 = _world._toolbar._remove.get_global_rect().get_center()
			for step in [[Vector2(-60, 140), "-carry.png"], [Vector2(0, 0), "-over.png"]]:
				var motion := InputEventMouseMotion.new()
				motion.position = bin_screen + step[0]
				root.push_input(motion, true)
				for i in 30: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(target.replace(".png", step[1]))
			_world._cancel_interaction()
		elif arg.begins_with("--joining-screenshot="):
			await _fresh()
			_stroke([Vector2(150, 470), Vector2(1100, 470)])
			_stroke([Vector2(250, 170), Vector2(600, 170)])
			_world._set_view_anchor(Vector2(640, 330), Vector2(640, 330), 1.0)
			# Mid-stroke: free ends pulse and the joinable rail shows the coming switch.
			_mouse(true, _screen(Vector2(600, 170)))
			for point in [Vector2(680, 200), Vector2(760, 280), Vector2(800, 380), Vector2(830, 465)]:
				var motion := InputEventMouseMotion.new()
				motion.position = _screen(point)
				root.push_input(motion, true)
			await process_frame
			await RenderingServer.frame_post_draw
			var target := arg.trim_prefix("--joining-screenshot=")
			root.get_texture().get_image().save_png(target.replace(".png", "-drawing.png"))
			_mouse(false, _screen(Vector2(830, 465)))
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(target.replace(".png", "-joined.png"))
		elif arg.begins_with("--crossing-screenshot="):
			await _fresh()
			_stroke([Vector2(200, 330), Vector2(1000, 330)])
			_stroke([Vector2(450, 120), Vector2(560, 330), Vector2(700, 540)])
			_world._crossings._process(0.0)
			_world._set_view_anchor(Vector2(560, 330), Vector2(640, 330), 1.7)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--crossing-screenshot="))
		elif arg.begins_with("--switch-screenshot="):
			var junction = _world._switches[0]
			_world._trains[0].park_at(60)
			_world._evening = false
			_world._toolbar.set_evening(false)
			_world._set_view_anchor(junction.global_position, Vector2(640, 330), 1.7)
			# Both switch positions side by side: straight first, then the branch.
			for selected in [1, 2]:
				junction.selected = selected
				junction._process(1.0)
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(arg.trim_prefix("--switch-screenshot=").replace(".png", "-%d.png" % selected))
		elif arg.begins_with("--tunnel-screenshot="):
			var tunnel = _world._features[2]
			var train = _world._trains[0]
			_world._evening = false
			_world._toolbar.set_evening(false)
			train.park_at(tunnel.dock_offset - 86)
			# A second, longer hill follows the curved branch.
			var branch = _world._tracks[-1]
			var curved = Main.RailFeature.new()
			curved.kind = "tunnel"
			curved.world = _world
			curved.attached_track = branch
			curved.dock_offset = 260.0
			curved.half_length = 140.0
			curved.position = branch.curve.sample_baked(260.0)
			curved.rotation = branch.curve.sample_baked_with_rotation(260.0).get_rotation()
			_world.add_child(curved)
			_world._features.append(curved)
			_world._set_view_anchor(tunnel.global_position, Vector2(780, 420), 1.2)
			_world._smoke._puffs.clear()
			train.honk()
			_world._smoke.add_puff(tunnel.to_global(Vector2(-125, -7)))
			# A previously emitted puff blown onto the roof must also stay occluded.
			_world._smoke._puffs.append({"pos": tunnel.global_position, "age": 0.3, "size": 12.0})
			Support.settle_animations(self)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--tunnel-screenshot="))
	await _finish()


func _directional_driving() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(500, 430), Vector2(700, 250), Vector2(1000, 340), Vector2(1100, 450)])
	_tool(Action.TRAIN)
	_stroke([Vector2(700, 250)])
	var train = _world._trains[0]
	train.set_process(false)
	var loco = train.cars[0]
	# První dotyk proběhne ještě při nulové velikosti ve vstupní animaci.
	for orientation in [1.0, -1.0]:
		train.restore_parked(train._length * 0.55, orientation, -orientation, Main.Train.CAR_SPACING)
		for zoom in [Main.MIN_ZOOM, Main.MAX_ZOOM]:
			_world._set_view_anchor(loco.global_position, Vector2(640, 330), zoom)
			for side in [1.0, -1.0]:
				var point: Vector2 = loco.global_position + Vector2.RIGHT.rotated(loco.rotation) * side * 20
				var head: float = train._head
				_tap_world(point, side < 0)
				var chosen: bool = train._dir == orientation * side and not train.stopped and train._speed == 0
				train._process(0.25)
				_check(chosen and (train._head - head) * orientation * side > 0, "Locomotive half selects travel at facing %s, zoom %s, side %s" % [orientation, zoom, side])
	Support.settle_animations(self)
	var direction: float = train._dir
	_tap_world(loco.global_position)
	_check(train._dir == direction, "Exact center tap preserves direction")
	_tap_world(train.cars[-1].global_position)
	_check(train._dir == direction, "Wagon tap does not choose a locomotive half")
	train.set_stopped(true)
	var rear: Vector2 = _screen(loco.global_position - Vector2.RIGHT.rotated(loco.rotation) * 20)
	_mouse(true, rear)
	_world._process(Main.HOLD_TIME * 0.5)
	_check(train.stopped and _world._vehicle_controls.progress > 0.4 and _world._vehicle_controls.progress < 0.6, "Hold shows partial progress before toggling the train")
	_world._process(Main.HOLD_TIME * 0.5 + 0.01)
	_mouse(false, rear)
	_check(_world._vehicle_controls.progress == 0 and _world._vehicle_controls.held == null, "Releasing the hold clears progress artwork")
	_check(not train.stopped and train._dir == direction, "Hold still toggles running without choosing direction")
	_world._return_to_railway()
	train.restore_parked(train._length, 1, 1, Main.Train.CAR_SPACING)
	_tap_world(loco.global_position + Vector2.RIGHT.rotated(loco.rotation) * 20)
	train._process(0.5)
	_check(train.stopped and is_equal_approx(train._head, train._length), "Front tap cannot drive beyond the rail end")
	_tap_world(loco.global_position - Vector2.RIGHT.rotated(loco.rotation) * 20, true)
	train._process(0.5)
	_check(not train.stopped and train._head < train._length, "Rear touch departs backward from end")
	train.restore_parked(train.car_span(), 1, -1, Main.Train.CAR_SPACING)
	_tap_world(loco.global_position - Vector2.RIGHT.rotated(loco.rotation) * 20)
	train._process(0.5)
	_check(train.stopped and is_equal_approx(train._head, train._min_head), "Rear tap cannot push trailing wagons beyond start")
	_tap_world(loco.global_position + Vector2.RIGHT.rotated(loco.rotation) * 20)
	train._process(0.5)
	_check(not train.stopped and train._head > train._min_head, "Front tap departs inward from start")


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


func _multiple_stations() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	var source = _world._tracks[0]
	_tool(Action.STATION)
	_stroke([Vector2(400, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(850, 320)])
	_check(_world._stations.size() == 2 and _world._cargo.size() == 10, "Station tool adds independent stations and supplies")
	var first = _world._stations[0]
	var second = _world._stations[1]
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	_check(train.station_offsets.size() == 2, "Train registers all stops on attached route")
	train.honk()
	_advance_to_stop(train)
	_check(absf(train._head - first.stop_offset_for(train)) < 0.1, "Train stops at first station")
	train.honk()
	_advance_to_stop(train)
	_check(absf(train._head - second.stop_offset_for(train)) < 0.1, "Departed train proceeds to second station")
	train.honk()
	_advance_to_stop(train)
	_check(train.stopped and absf(train._head - train._max_head) < 0.1, "Endpoint waits for child instead of automatic reversal")
	var end_head: float = train._head
	train._process(10)
	_check(is_equal_approx(train._head, end_head), "Endpoint has no automatic departure timeout")
	train.honk()
	_advance_to_stop(train)
	_check(train._dir < 0 and absf(train._head - second.stop_offset_for(train)) < 0.1, "Return journey stops at second station again")
	train.honk()
	_advance_to_stop(train)
	_check(absf(train._head - first.stop_offset_for(train)) < 0.1, "Return journey also serves first station")
	Support.settle_animations(self)
	var crate = _world._cargo[0]
	_stroke([crate.global_position, second.to_global(Vector2(0, -60))])
	_check(crate.get_parent() == second and _world._cargo.size() == 10, "Cargo can be placed on another station without duplication")
	_world._undo_last_track()
	_check(crate.get_parent() == first, "Undo transfer restores original station")
	_stroke([second.to_global(Main.Station.BUILDING_CENTER), Vector2(1000, 320)])
	_check(_world._stations.size() == 2 and absf(second.position.x - 1000) < 0.1, "Dragging one building moves only that station")
	_world._undo_last_track()
	_check(absf(second.position.x - 850) < 0.1 and absf(first.position.x - 400) < 0.1, "Undo station move preserves other station")
	_tool(Action.ERASE)
	_stroke([Vector2(700, 430)])
	_check(first.attached_track != second.attached_track and first.attached_track != null and second.attached_track != null, "Erase maps each station to its surviving route")
	_world._undo_last_track()
	_check(first.attached_track == source and second.attached_track == source, "Undo erase restores both station bindings")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.stations.size() == 2, "Multiple-station save validates")
	var legacy := data.duplicate(true)
	legacy.version = 1
	legacy["station"] = legacy.stations[0]
	legacy.erase("stations")
	legacy.cargo = legacy.cargo.slice(0, 3)
	for item in legacy.cargo: item.erase("station")
	_check(Main.WorldStore.validate(Main.WorldStore._upgrade(legacy)), "Original single-station save upgrades automatically")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._stations.size() == 2 and _world._cargo.size() == 10 and _world._trains[0].station_offsets.size() == 2, "Reload restores all station stops and supplies")


func _advance_to_stop(train) -> void:
	for i in 1800:
		train._process(1.0 / 60.0)
		if train.stopped: break


func _station_sizes() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	var toolbar = _world._toolbar
	_control_tap(Action.RAIL_TOOLS, true)
	await process_frame
	_check(toolbar.group_menu_open(Action.RAIL_TOOLS) and toolbar._buttons[Action.SMALL_STATION].is_visible_in_tree(), "Station button opens small and large station choices")
	_control_tap(Action.SMALL_STATION, true)
	_stroke([Vector2(450, 320)])
	var small = _world._station
	var small_supplies: Array = _world._cargo.duplicate()
	_check(small_supplies.filter(func(item): return item.is_person).size() == 1 and small_supplies[0].position.y == small_supplies[1].position.y and small_supplies[0].position.x < small_supplies[1].position.x and small_supplies[1].position.x < 0 and small_supplies[2].position.x > 0, "Small stop keeps two separate crates on the left and one passenger on the right")
	_check(_world._cargo_at(small_supplies[0].global_position) == small_supplies[0] and _world._cargo_at(small_supplies[1].global_position) == small_supplies[1], "Each small-stop crate can be picked independently")
	_check(small.small and _world._cargo.size() == 3 and _world._tool == Action.HAND, "Small station supplies two crates and one passenger and returns to hand mode")
	_check(small.platform_hit_test(small.to_global(small.cargo_spots()[0])) and not small.platform_hit_test(small.to_global(Vector2(130, -52))), "Small station platform hit area matches shorter platform")
	_control_tap(Action.RAIL_TOOLS)
	await process_frame
	_control_tap(Action.STATION)
	_stroke([Vector2(950, 320)])
	var large = _world._station
	var supplies: Array = _world._cargo.filter(func(item): return item.get_parent() == large)
	_check(supplies.size() == 5 and supplies.filter(func(item): return item.is_person).size() == 2 and supplies[3].position.x > 0 and supplies[4].position.x > 0 and supplies[3].person_color != supplies[4].person_color, "Large station has two differently dressed passengers opposite its cargo")
	_check(supplies[0].position.x == (supplies[1].position.x + supplies[2].position.x) * 0.5 and supplies[1].position.x < supplies[2].position.x and supplies[0].position.y < supplies[1].position.y and supplies[1].position.y == supplies[2].position.y and supplies[0].z_index > supplies[1].z_index and supplies[0].z_index > supplies[2].z_index, "Large station stacks one centered crate on two side-by-side crates")
	_check(_world._cargo_at(supplies[2].global_position) == supplies[0], "Tapping the base of the pile selects its top crate")
	_mouse(true, _screen(supplies[2].global_position))
	_check(_world._dragged_cargo == supplies[0], "Actual hand input lifts the top crate from the pile")
	_world._cancel_interaction()
	Support.settle_animations(self)
	_check(supplies[0].get_parent() == large and supplies[0].position == large.cargo_spots()[0] and supplies[0].z_index > supplies[1].z_index, "Cancelling the lift restores the pile position and front layer")
	_stroke([supplies[2].global_position, Vector2(1100, 180)])
	_check(supplies[0].get_parent() == _world._cargo_layer and _world._cargo_at(supplies[1].global_position) == supplies[1] and _world._cargo_at(supplies[2].global_position) == supplies[2], "Removing the top crate makes both bottom crates independently available")
	_world._undo_last_track()
	_check(supplies[0].get_parent() == large and supplies[0].z_index > supplies[1].z_index, "Undo restores the complete layered pile")
	_check(not large.small and _world._all_stations().size() == 2 and _world._cargo.size() == 8, "Large station retains three stacked crates and two passengers")
	_check(small.bounds_rect().size.x < large.bounds_rect().size.x, "Station variants have different actual world footprints")
	var original: Transform2D = small.transform
	_stroke([small.to_global(small.building_center()), Vector2(550, 320)])
	_check(small.small and not small.transform.is_equal_approx(original), "Dragging a small station preserves its variant")
	_world._undo_last_track()
	_check(small.small and small.transform.is_equal_approx(original), "Undo preserves small station and its original binding")
	_world._redo_last_action()
	Support.settle_animations(self)
	_stroke([small.to_global(small.building_center())])
	_check(small.automatic_departure, "Small station toggles automatic departure through its actual building")
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	train.park_at(small.stop_offset_for(train))
	train._arrive_at_station()
	_check(train._waiting_station == small and train._departure_remaining == 10, "Small station starts same per-train ten-second timer")
	train._process(10.1)
	_check(not train.stopped, "Small station timer releases its waiting train")
	train.park_at(small.stop_offset_for(train))
	_stroke([small_supplies[2].global_position, train.cars[1].global_position])
	_check(train.cars[1].load_item == small_supplies[2], "New station passenger can board a stopped train like any other person")
	_world._undo_last_track()
	_check(small_supplies[2].get_parent() == small and small_supplies[2].position == small.passenger_spots()[0], "Undo boarding restores passenger to the small stop")
	var data := Main.WorldStore.capture(_world)
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._all_stations().map(func(station): return station.small) == [true, false], "Reload preserves both station variants")
	var restored_large = _world._all_stations()[1]
	var restored_supplies: Array = _world._cargo.filter(func(item): return item.get_parent() == restored_large)
	_check(restored_supplies.size() == 5 and restored_supplies[0].position == restored_large.cargo_spots()[0] and restored_supplies[0].z_index > restored_supplies[1].z_index and restored_supplies[0].z_index > restored_supplies[2].z_index and Main.WorldStore.capture(_world).cargo == data.cargo, "Reload preserves pile layering and passenger clothing without refilling supplies")
	_check(_world._cargo.filter(func(item): return item.get_parent() == _world._all_stations()[0]).size() == 3, "Reload keeps small station's crates and passenger")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	toolbar = _world._toolbar
	_control_tap(Action.RAIL_TOOLS, true)
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(toolbar._group_panels[Action.RAIL_TOOLS].get_global_rect()), "Station picker fits narrow viewport")
	_control_tap(Action.SMALL_STATION, true)
	_check(_world._tool == Action.SMALL_STATION and not toolbar.picker_open(), "Narrow touch picker chooses small station")
	# Old worlds retain their actual supplies and arbitrary platform positions.
	data.cargo = data.cargo.filter(func(record): return record.character.is_empty())
	data.cargo[2].position = [-80, -60]
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._cargo.size() == 5 and _world._cargo.all(func(item): return not item.is_person) and _world._cargo[2].position == Vector2(-80, -60), "Loading a station without passengers preserves its original cargo and adds nothing")


func _station_departure_modes() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(550, 320)])
	var station = _world._station
	var roof: Vector2 = station.to_global(Main.Station.BUILDING_CENTER)
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	train.honk()
	_advance_to_stop(train)
	_check(not station.automatic_departure and train._waiting_station == station, "New station waits manually and shows sleep indication")
	train._process(20)
	_check(train.stopped and train._departure_remaining < 0, "Manual station never starts an automatic timeout")
	var transform: Transform2D = station.transform
	_tap_world(roof)
	_check(station.automatic_departure and station.transform == transform and train._departure_remaining == 10, "Mouse tap toggles mode without moving building and starts waiting train's countdown")
	train._process(4)
	_world._refresh_station_stops()
	_check(is_equal_approx(train._departure_remaining, 6), "Refreshing station bindings preserves elapsed waiting time")
	_world._undo_last_track()
	_check(not station.automatic_departure and train._departure_remaining < 0, "Undo station mode cancels its waiting train's countdown")
	_world._redo_last_action()
	_check(station.automatic_departure and train._departure_remaining == 10, "Redo station mode starts a fresh countdown")
	# A cancelled touch must not toggle; dragging must preserve the chosen mode.
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.pressed = true
	touch.position = _screen(roof)
	root.push_input(touch, true)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	touch = touch.duplicate()
	touch.pressed = false
	root.push_input(touch, true)
	_check(station.automatic_departure, "Focus loss cancels station tap without switching mode")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_tap_world(roof, true)
	_check(not station.automatic_departure, "Touch tap switches station back to manual")
	_tap_world(roof, true)
	train._process(9)
	# Two arrivals at one station have independent clocks, even on the same track.
	var other := Main.Train.new()
	other.setup(train.track, Color("528b80"), 0)
	_world._train_layer.add_child(other)
	_world._trains.append(other)
	other.set_process(false)
	other.park_at(station.stop_offset_for(other) - 80)
	_world._refresh_station_stops()
	other.honk()
	_advance_to_stop(other)
	other._process(3)
	_check(is_equal_approx(train._departure_remaining, 1) and is_equal_approx(other._departure_remaining, 7), "Each train at the same station owns its own ten-second countdown")
	train.hold_for_edit(true)
	train._process(5)
	train.hold_for_edit(false)
	train.hold_for_loading()
	train._process(5)
	train.release_loading()
	_check(train.stopped and is_equal_approx(train._departure_remaining, 1), "Editing and loading pause the automatic departure clock")
	train._process(0.999)
	_check(train.stopped, "Automatic train stays stopped just before ten seconds")
	train._process(0.002)
	_check(not train.stopped and train._waiting_station == null, "Automatic train departs after ten seconds and clears its timer")
	var head: float = train._head
	train._process(0.1)
	_check(train._head > head and not train.stopped, "Automatic departure continues in the original direction without stopping again at same station")
	other.honk(-1)
	_check(not other.stopped and other._departure_remaining < 0 and other._dir < 0, "Manual early departure cancels countdown and respects chosen reverse direction")
	_advance_to_stop(other)
	_check(other.stopped and other._waiting_station == null, "Stopping at an endpoint does not inherit the old station timer")
	other.honk()
	_advance_to_stop(other)
	_check(other._waiting_station == station and other._departure_remaining == 10, "Returning to automatic station starts a new ten-second countdown")
	_tap_world(roof)
	other._process(20)
	_check(other.stopped and other._departure_remaining < 0, "Switching back to manual prevents pending automatic departure")
	_tap_world(roof)
	_stroke([roof, roof + Vector2(350, 0)])
	_check(station.automatic_departure and absf(station.position.x - 900) < 0.1 and other._waiting_station == null, "Dragging preserves station mode and cancels a wait at the former location")
	_tool(Action.ERASE)
	_stroke([station.position])
	_check(station.attached_track == null and station.automatic_departure, "Disconnected station retains its departure mode")


func _consists_and_people() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.TRAIN)
	_stroke([Vector2(600, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	var wagon = train.cars[-1]
	_tool(Action.WAGON)
	_stroke([wagon.global_position, Vector2(1000, 430)])
	_check(train.cars.size() == 3 and _world._loose_wagons.size() == 1, "Wagon drag detaches one wagon")
	_check(wagon.loose_track == train.track and wagon.position.distance_to(Vector2(1000, 430)) < 0.1, "Detached wagon snaps onto rails")
	_tool(Action.PERSON)
	_stroke([wagon.position])
	_check(wagon.load_item != null and wagon.load_item.is_person, "Person tool seats passenger in detached wagon")
	var person = wagon.load_item
	_check(person.person_color == Main.TRAIN_COLORS[0], "First passenger uses the train palette")
	_tool(Action.WAGON)
	var tail: Vector2 = train.track.curve.sample_baked(train._head - train.cars.size() * train._car_spacing)
	_stroke([wagon.global_position, tail])
	_check(train.cars.size() == 4 and _world._loose_wagons.is_empty(), "Magnetic tail reconnects wagon")
	_check(person.get_parent() == wagon and wagon.load_item == person, "Passenger travels with reconnected wagon")
	_world._undo_last_track()
	_check(train.cars.size() == 3 and _world._loose_wagons.size() == 1 and person.get_parent() == wagon, "Undo coupling restores detached loaded wagon")
	_world._redo_last_action()
	_check(train.cars.size() == 4 and person.get_parent() == wagon, "Redo coupling restores formation and passenger")
	_tool(Action.WAGON)
	_mouse(true, _screen(wagon.global_position))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(train.cars.size() == 4 and _world._loose_wagons.is_empty(), "Canceled detach restores whole formation")
	_stroke([Vector2(1050, 430)])
	_check(_world._loose_wagons.size() == 1, "Wagon tool can add a standalone wagon")
	_tool(Action.STATION)
	_stroke([Vector2(950, 320)])
	Support.settle_animations(self)
	_stroke([person.global_position, Vector2(950, 370)])
	_check(person.get_parent() == _world._station and wagon.load_item == null, "Passenger can be unloaded onto platform")
	_tool(Action.PERSON)
	_stroke([train.cars[1].global_position])
	_check(train.cars[1].load_item != null and train.cars[1].load_item.is_person, "Passenger can board stopped train")
	_check(train.cars[1].load_item.person_color == Main.TRAIN_COLORS[3], "Next passenger has a different clothing color")
	for i in range(2, 6):
		_tool(Action.PERSON)
		_stroke([Vector2(200 + i * 70, 180)])
		_check(_world._cargo[-1].person_color == Main.TRAIN_COLORS[(i + 2) % Main.TRAIN_COLORS.size()], "Passenger palette cycles through all train colors")
	Support.settle_animations(self)
	_stroke([_world._cargo[1].global_position, _world._loose_wagons[0].position])
	_check(_world._loose_wagons[0].load_item != null, "Loose wagon also accepts cargo")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.loose_wagons.size() == 1, "Consist and passenger save validates")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._loose_wagons.size() == 1 and _world._loose_wagons[0].load_item != null, "Reload restores loose wagon and its cargo")
	_check(_world._trains[0].cars[1].load_item.is_person, "Reload restores seated passenger")
	_check(_world._trains[0].cars[1].load_item.person_color == Main.TRAIN_COLORS[3], "Reload preserves passenger clothing color")


func _characters_and_menu() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.TRAIN)
	_stroke([Vector2(600, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	_tool(Action.STATION)
	_stroke([Vector2(900, 320)])
	_tool(Action.WAGON)
	_stroke([Vector2(1100, 430)])
	var loose = _world._loose_wagons[0]
	var toolbar = _world._toolbar
	var button: Vector2 = toolbar._buttons[Action.PASSENGERS].get_global_rect().get_center()
	_mouse(true, button)
	_check(not toolbar.group_menu_open(Action.PASSENGERS), "Passenger menu waits for toolbar button release")
	_mouse(false, button)
	_check(toolbar.group_menu_open(Action.PASSENGERS) and toolbar._buttons[Action.PERSON].is_visible_in_tree(), "One toolbar button opens passenger and animal picker")
	_control_tap(Action.PASSENGERS)
	_check(not toolbar.group_menu_open(Action.PASSENGERS), "Passenger menu button can close its picker")
	var characters: Array = []
	_check(Action.ANIMAL not in Main.Toolbar.TOOLS and toolbar._group_panels[Action.PASSENGERS].is_ancestor_of(toolbar._buttons[Action.ANIMAL]), "Rabbit belongs only to passenger picker, not main toolbar")
	var actions := [Action.PERSON, Action.CAT, Action.DOG, Action.TURTLE, Action.DEER, Action.ANIMAL]
	for i in actions.size():
		var action: int = actions[i]
		var kind: String = Main.Toolbar.CHARACTER_ACTIONS[action]
		var history: int = _world._history.size()
		_control_tap(Action.PASSENGERS, i % 2 == 1)
		await process_frame  # Let the newly visible native container place its buttons.
		_control_tap(action, i % 2 == 1)
		_check(_world._tool == action and not toolbar.group_menu_open(Action.PASSENGERS) and _world._history.size() == history, "Mouse or touch selects passenger kind without editing world: " + kind)
		var meadow := Vector2(260 + i * 90, 200)
		_stroke([meadow])
		var character = _world._cargo[-1]
		characters.append(character)
		_check(character.character_kind == kind and character.get_parent() == _world._cargo_layer and _world._tool == Action.HAND, "Place selected character on meadow: " + kind)
		_stroke([character.global_position, train.cars[1].global_position])
		_check(train.cars[1].load_item == character and character.get_parent() == train.cars[1], "Character can board stopped train: " + kind)
		Support.settle_animations(self)
		_stroke([character.global_position, _world._station.to_global(Vector2(115, -60))])
		_check(character.get_parent() == _world._station and train.cars[1].load_item == null, "Character can leave train for platform: " + kind)
		Support.settle_animations(self)
		_stroke([character.global_position, loose.global_position])
		_check(loose.load_item == character and character.get_parent() == loose, "Character can also board loose wagon: " + kind)
		Support.settle_animations(self)
		_stroke([character.global_position, meadow])
		Support.settle_animations(self)
	_check(characters.map(func(item): return item.character_kind) == ["person", "cat", "dog", "turtle", "deer", "rabbit"], "All requested characters coexist as distinct passenger kinds")
	_check(loose.load_item == null, "Unloading a standalone wagon frees its seat for the next passenger")
	var dog = characters[2]
	_stroke([dog.global_position, loose.global_position])
	Support.settle_animations(self)
	_mouse(true, _screen(dog.global_position))
	_motion_world(Vector2(800, 200))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(loose.load_item == dog and dog.get_parent() == loose, "Cancelling standalone-wagon unloading restores seat ownership")
	_mouse(false, _screen(dog.global_position))
	_stroke([dog.global_position, Vector2(440, 200)])
	Support.settle_animations(self)
	var cat = characters[1]
	_stroke([cat.global_position, train.cars[1].global_position])
	Support.settle_animations(self)
	_mouse(true, _screen(cat.global_position))
	_motion_world(Vector2(800, 200))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(cat.get_parent() == train.cars[1] and train.cars[1].load_item == cat and train._loading_holds == 0, "Cancelled animal unloading restores its wagon and releases loading hold")
	_mouse(false, _screen(cat.global_position))
	_world._undo_last_track()
	_check(cat.get_parent() == _world._cargo_layer and cat.character_kind == "cat", "Undo animal boarding restores species and meadow location")
	_world._redo_last_action()
	_check(cat.get_parent() == train.cars[1] and cat.character_kind == "cat", "Redo animal boarding restores actual cat to wagon")
	train.honk()
	_tool(Action.DOG)
	var count: int = _world._cargo.size()
	_stroke([train.cars[2].global_position])
	_check(_world._cargo.size() == count, "Animal cannot be inserted into moving train")
	train.set_stopped(true)
	_tool(Action.HAND)
	var bin: Vector2 = _world._screen_to_world(toolbar._remove.get_global_rect().get_center())
	_stroke([cat.global_position, cat.global_position + Vector2(0, -80), bin])
	_check(cat not in _world._cargo and train.cars[1].load_item == null, "Animal can be removed through the same carry target as cargo")
	_world._undo_last_track()
	_check(cat in _world._cargo and cat.character_kind == "cat" and train.cars[1].load_item == cat, "Undo animal removal restores species and wagon ownership")
	_control_tap(Action.PASSENGERS)
	var history: int = _world._history.size()
	_stroke([Vector2(150, 140), Vector2(400, 140)])
	_check(not toolbar.group_menu_open(Action.PASSENGERS) and _world._tracks.size() == 1 and _world._history.size() == history, "Outside gesture closes menu without drawing underneath")
	_control_tap(Action.PASSENGERS, true)
	var option: Vector2 = toolbar._buttons[Action.CAT].get_global_rect().get_center()
	_touch_world(0, true, _world._screen_to_world(option))
	_touch_world(1, true, Vector2(1100, 120))
	_touch_world(1, false, Vector2(1100, 120))
	_touch_world(0, false, _world._screen_to_world(option))
	_check(not toolbar.group_menu_open(Action.PASSENGERS) and _world._cargo.size() == count, "Second finger cancels menu choice without creating an animal")
	_control_tap(Action.PASSENGERS)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_check(not toolbar.group_menu_open(Action.PASSENGERS), "Escape dismisses passenger picker")
	_control_tap(Action.PASSENGERS)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(not toolbar.group_menu_open(Action.PASSENGERS), "Focus loss dismisses passenger picker")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data), "World with animal passengers validates for saving")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._cargo.filter(func(item): return not item.character_kind.is_empty()).map(func(item): return item.character_kind) == data.cargo.filter(func(record): return not record.character.is_empty()).map(func(record): return record.character), "Reload preserves every passenger species")
	_check(_world._trains[0].cars[1].load_item.character_kind == "cat", "Reload restores cat in the correct wagon")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.PASSENGERS, true)
	toolbar = _world._toolbar
	await process_frame
	var picker: Rect2 = toolbar._group_panels[Action.PASSENGERS].get_global_rect()
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(picker), "Passenger picker fits narrow viewport")
	_check(not picker.intersects(toolbar._panel.get_global_rect()) and not picker.intersects(toolbar._home.get_global_rect()), "Narrow passenger picker covers neither main toolbar nor home button")
	_control_tap(Action.ANIMAL, true)
	_check(_world._tool == Action.ANIMAL and not toolbar.group_menu_open(Action.PASSENGERS), "Narrow touch picker can select rabbit")
	# Sněhošlápek is a winter passenger: his button shows only in winter, and a placed one stays when the season changes.
	var season_before: String = _world._season
	_world._set_season("winter")
	_check(toolbar._buttons[Action.SNOWMAN_CHARACTER].visible and Action.SNOWMAN_CHARACTER in Main.Toolbar.group_options(Action.PASSENGERS), "Sněhošlápek is offered in the passenger picker in winter")
	_world._select_tool(Action.SNOWMAN_CHARACTER)
	_check(toolbar._group_last[Action.PASSENGERS] == Action.SNOWMAN_CHARACTER, "Winter remembers Sněhošlápek as the passenger choice")
	var before_snowman := Main.HistoryState.capture(_world)
	var snowman := Main.Cargo.new()
	snowman.character_kind = "snowman"
	_world._cargo_layer.add_child(snowman)
	snowman.position = Vector2(300, 300)
	_world._cargo.append(snowman)
	var with_snowman := Main.HistoryState.capture(_world)
	Main.HistoryState.apply(_world, before_snowman)
	_check(not _world._cargo.any(func(item): return item.character_kind == "snowman"), "Undo removes a placed Sněhošlápek")
	Main.HistoryState.apply(_world, with_snowman)
	_check(_world._cargo.any(func(item): return item.character_kind == "snowman"), "Redo brings a placed Sněhošlápek back")
	_world._set_season("summer")
	_check(not toolbar._buttons[Action.SNOWMAN_CHARACTER].visible, "Leaving winter hides Sněhošlápek's button")
	_check(_world._tool == Action.HAND, "Leaving winter returns the tool from Sněhošlápek to the hand (world tool %d)" % _world._tool)
	_check(toolbar._group_last[Action.PASSENGERS] == Action.PERSON, "Leaving winter forgets Sněhošlápek as the passenger choice")
	_check(_world._cargo.any(func(item): return item.character_kind == "snowman" and item.get_parent() == _world._cargo_layer), "A placed Sněhošlápek stays on the map when the season changes")
	Main.HistoryState.apply(_world, before_snowman)
	_world._set_season(season_before)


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
	var shade: Node = _world.get_children().filter(func(node): return "_paint" in node and node != _world._audio_panel)[0]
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
	_check(not toolbar.picker_open() and Main.HistoryState.capture(_world) == snapshot, "Outside environment gesture dismisses menu without editing world")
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
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(toolbar._group_panels[Action.WORLD].get_global_rect()), "Main menu with appearance fits narrow window")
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
	_check(Main.HistoryState.capture(_world) == before and _world._streams.bridges.size() == 2, "Second finger rolls back preview erasing and all bridges atomically")
	_tool(Action.STREAM)
	_mouse(true, _screen(Vector2(900, 150)))
	_motion_world(Vector2(900, 550))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(900, 550)))
	_check(Main.HistoryState.capture(_world) == before and _world._streams.preview.is_empty(), "Focus loss cancels new stream and preview bridges")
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


func _hand_mode() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.TRAIN)
	_stroke([Vector2(600, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	_check(_world._tool == Action.HAND and _world._toolbar._buttons[Action.HAND].selected, "Train placement returns to the selected hand mode")
	var camera: Vector2 = _world._camera.position
	var start := _screen(Vector2(400, 250))
	_touch_world(0, true, Vector2(400, 250))
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = start + Vector2(-100, -50)
	root.push_input(drag, true)
	var touch_end := InputEventScreenTouch.new()
	touch_end.index = 0
	touch_end.position = drag.position
	root.push_input(touch_end, true)
	_check(_world._camera.position.is_equal_approx(camera + Vector2(100, 50)) and _world._tracks.size() == 1 and _world._drawing == null, "One finger on empty ground moves the view without building")
	camera = _world._camera.position
	_mouse(true, start)
	var motion := InputEventMouseMotion.new()
	motion.position = start + Vector2(60, 0)
	root.push_input(motion, true)
	_mouse(false, start + Vector2(60, 0))
	_check(_world._camera.position.is_equal_approx(camera - Vector2(60, 0)) and _world._tracks.size() == 1, "Mouse drag in hand mode pans as well")
	var loco = train.cars[0]
	camera = _world._camera.position
	_stroke([loco.global_position])
	_check(_world._follow == null and _world._camera.position == camera and _world._vehicle_controls.target == loco, "Tapping a train selects a follow option without moving the camera")
	var follow_rect: Rect2 = _world._vehicle_controls.button_rect()
	train._process(0.2)
	_check(_world._vehicle_controls.button_rect() == follow_rect, "Moving toy leaves the follow button at a stable tap location")
	_check(follow_rect.size.x >= 48 and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(follow_rect), "Follow option has a full-size on-screen hit target")
	_mouse(true, follow_rect.get_center())
	var cancelled := InputEventMouseMotion.new()
	cancelled.position = follow_rect.get_center() + Vector2(100, 0)
	root.push_input(cancelled, true)
	_mouse(false, cancelled.position)
	_check(_world._follow == null and _world._camera.position == camera, "Dragging off the follow control cannot trigger following or pan the world")
	_tap_follow(true)
	_check(_world._follow == loco, "Explicit touch on the eye starts following the selected train")
	var middle: Vector2 = _world._toolbar.safe_view_rect().get_center()
	var gap_before: float = _world._screen_to_world(middle).distance_to(loco.global_position)
	for i in 40: _world._process(1.0 / 30.0)
	var gap_after: float = _world._screen_to_world(middle).distance_to(loco.global_position)
	_check(gap_after < 5.0 and gap_before > gap_after, "Camera eases the followed train into the middle of the free view")
	_world._pan_world(Vector2(20, 0))
	_check(_world._follow == null, "Panning ends following")
	train.set_stopped(true)
	var wagon = train.cars[-1]
	_stroke([wagon.global_position, Vector2(1000, 430)])
	_check(train.cars.size() == 3 and _world._loose_wagons.size() == 1, "Hand pulls a wagon off a standing train")
	_tool(Action.COTTAGE)
	_stroke([Vector2(700, 250)])
	var house = _world._features[-1]
	var placed: Vector2 = house.position
	_stroke([placed, placed + Vector2(100, -30)])
	_check(house.position.is_equal_approx(placed + Vector2(100, -30)) and _world._tool == Action.HAND, "Hand moves a house without choosing a tool")
	_world._undo_last_track()
	_check(house.position.is_equal_approx(placed), "Undo returns the moved house")
	_tool(Action.HAND)
	await process_frame
	_check(_world._toolbar.hand_menu_open() and _world._tool == Action.HAND, "Second tap on the hand opens its extras")
	var features: int = _world._features.size()
	_control_tap(Action.CINEMA)
	_check(_world._cinema and not _world._toolbar.visible and not _world._toolbar.hand_menu_open(), "Cinema hides the toolbar")
	_world._process(1.0)
	_mouse(true, _screen(Vector2(300, 300)))
	_mouse(false, _screen(Vector2(300, 300)))
	_check(not _world._cinema and _world._toolbar.visible and _world._features.size() == features and _world._tracks.size() == 1, "A touch ends cinema without building anything")


func _selection_timeout() -> void:
	await _fresh()
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.TRAIN)
	_stroke([Vector2(600, 350)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	var loco = train.cars[0]
	var controls = _world._vehicle_controls
	_tap_world(loco.global_position)
	_world._selection_hint.refresh()
	_check(controls.available() and _world._selection_hint.entries.size() == train.cars.size(), "Vehicle tap selects follow control and whole formation")
	controls._process(4.9)
	_check(controls.available(), "Selection remains available just before five-second timeout")
	controls._process(0.2)
	_world._selection_hint.refresh()
	_check(controls.target == null and not controls.button_rect().has_area() and _world._selection_hint.entries.is_empty(), "Five seconds clears follow button and vehicle outline together")
	for size in [Vector2i(1280, 720), Vector2i(320, 360)]:
		root.size = size
		await process_frame
		await process_frame
		_tap_world(loco.global_position)
		var rect: Rect2 = controls.button_rect()
		var hand: Rect2 = _world._toolbar._buttons[Action.HAND].get_global_rect()
		_check(rect.has_area() and absf(rect.get_center().x - hand.get_center().x) < 0.1 and rect.end.y < _world._toolbar._panel.get_global_rect().position.y, "Eye sits above hand instead of the vehicle at " + str(size))
		_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(rect) and rect.size.x >= 48 * _world._toolbar._ui_scale and not rect.intersects(_world._toolbar._panel.get_global_rect()), "Anchored eye keeps a full-size nonoverlapping hit target at " + str(size))
	controls._process(4.9)
	_mouse(true, controls.button_rect().get_center())
	controls._process(6)
	_check(controls.available() and _world._follow_press, "Holding eye cannot expire its selection before release")
	_mouse(false, controls.button_rect().get_center())
	_check(_world._follow == loco, "Releasing held eye still starts following")
	controls._process(4.9)
	_check(controls.available(), "Using eye renews selection for another five seconds")
	controls._process(0.2)
	_world._selection_hint.refresh()
	_check(_world._follow == loco and controls.target == null and _world._selection_hint.entries.is_empty(), "UI timeout hides eye and outline without interrupting camera follow")
	_world._pan_world(Vector2(10, 0))
	_check(_world._follow == null, "Manual pan still stops following after eye has disappeared")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	_mouse(true, _screen(loco.global_position))
	_motion_world(loco.global_position + Vector2(80, 90))
	controls._process(6)
	_world._selection_hint.refresh()
	_check(_world._dragged_train == train and _world._selection_hint.entries.size() == train.cars.size(), "Active train carry keeps its outline beyond five seconds")
	_world._cancel_interaction()
	_mouse(false, _screen(loco.global_position))
	_tool(Action.COTTAGE)
	_stroke([Vector2(850, 250)])
	var house = _world._features[-1]
	var rotation = _world._house_rotation
	rotation._process(4.9)
	_check(rotation.available(), "House selection remains briefly available after placement")
	rotation._process(0.2)
	_check(rotation.house == null and not rotation.available() and not rotation.is_processing(), "House outline and rotation handle also expire after five seconds")
	_stroke([house.position])
	_check(rotation.house == house and rotation.available(), "Touching house renews expired selection")
	_mouse(true, _screen(rotation.handle_position()))
	rotation._process(6)
	_check(rotation.rotating and rotation.available(), "Active rotation remains visible beyond timeout")
	_mouse(false, _screen(rotation.handle_position()))
	rotation._process(4.9)
	_check(rotation.available(), "Finished rotation renews selection")
	rotation._process(0.2)
	_check(not rotation.available(), "Renewed house selection still expires")
	controls.select_vehicle(loco)
	_world.set_simulation_paused(true)
	controls._process(5.1)
	_check(controls.target == null and _world.simulation_paused, "Transient selection expires even when vehicle simulation is paused")


func _hand_carry_camera() -> void:
	for mode in ["mouse_remove", "touch_remove", "focus", "second_finger", "off_road", "train", "cargo", "house", "station", "wagon"]:
		await _fresh()
		_world.set_process(false)
		_world._traffic.set_process(false)
		_stroke([Vector2(200, 430), Vector2(1100, 430)])
		_world._roads.replace([PackedVector2Array([Vector2(200, 560), Vector2(1100, 560)])])
		_world._place_car(Vector2(350, 573))
		var car = _world._cars[0]
		var grab: Vector2 = car.position
		match mode:
			"train":
				_tool(Action.TRAIN)
				_stroke([Vector2(700, 430)])
				_world._trains[0].set_process(false)
				grab = _world._trains[0].cars[0].global_position
			"cargo":
				_tool(Action.PERSON)
				_stroke([Vector2(700, 250)])
				grab = _world._cargo[-1].global_position
			"house":
				_tool(Action.COTTAGE)
				_stroke([Vector2(700, 250)])
				grab = _world._features[-1].position
			"station":
				_tool(Action.STATION)
				_stroke([Vector2(900, 300)])
				grab = _world._station.to_global(Main.Station.BUILDING_CENTER)
			"wagon":
				_tool(Action.WAGON)
				_stroke([Vector2(700, 430)])
				grab = _world._loose_wagons[-1].position
		Support.settle_animations(self)
		_world._select_tool(Action.HAND)
		_tap_world(grab if mode == "train" else car.position)
		_check(_world._follow == null, "Tapping a vehicle never starts following implicitly: " + mode)
		_tap_follow()
		_check(_world._follow != null, "Camera regression starts with an explicitly followed vehicle: " + mode)
		var camera: Vector2 = _world._camera.position
		var pose: Dictionary = car.capture_motion()
		var touch: bool = mode in ["touch_remove", "second_finger"]
		var press: InputEvent = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
		if touch: press.index = 0
		else: press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.position = _screen(grab)
		root.push_input(press, true)
		_world._process(0.1)
		_check(_world._follow == null and _world._camera.position.is_equal_approx(camera), "Grabbing takes camera control before the first drag event: " + mode)
		var motion: InputEvent = InputEventScreenDrag.new() if touch else InputEventMouseMotion.new()
		if touch: motion.index = 0
		motion.position = press.position + Vector2(80, -80)
		root.push_input(motion, true)
		_check(_world._carried_object() != null or _world._dragged_train != null, "Hand captures the intended object: " + mode)
		var bin: Vector2 = _world._toolbar._remove.get_global_rect().get_center()
		if mode.ends_with("remove"):
			motion.position = bin
			root.push_input(motion, true)
		for i in 6: _world._process(1.0 / 60.0)
		_check(_world._camera.position.is_equal_approx(camera), "Camera stays still while carrying or hovering over trash: " + mode)
		if mode.ends_with("remove"):
			press.pressed = false
			press.position = bin
			root.push_input(press, true)
			_check(_world._cars.is_empty(), "Followed car can be removed without chasing the finger: " + mode)
			_world._undo_last_track()
			_check(_world._cars.size() == 1 and car.position == pose.position, "Undo restores car at its original road position: " + mode)
		elif mode == "second_finger":
			_touch_world(1, true, Vector2(950, 250))
			_check(_world._dragged_car == null and car.capture_motion() == pose, "Second finger restores carried car before camera gestures")
			_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		elif mode == "off_road":
			_mouse(false, motion.position)
			_check(car.capture_motion() == pose, "Invalid car drop restores its original motion")
		else:
			_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		_world._process(0.1)
		_check(_world._follow == null and _world._camera.position.is_equal_approx(camera), "Release or cancellation does not restart automatic camera movement: " + mode)
		var empty := _screen(Vector2(450, 180))
		_mouse(true, empty)
		var pan := InputEventMouseMotion.new()
		pan.position = empty + Vector2(20, 15)
		root.push_input(pan, true)
		_mouse(false, pan.position)
		_check(_world._camera.position.is_equal_approx(camera - Vector2(20, 15)), "Empty ground pans normally after carrying: " + mode)
	# Manual zoom must not be pulled back towards the previously followed car.
	for navigation in ["wheel", "zoom_reset", "home", "right", "middle"]:
		_world._follow = _world._cars[0]
		var button := InputEventMouseButton.new()
		button.pressed = true
		button.position = Vector2(500, 300)
		match navigation:
			"wheel":
				button.button_index = MOUSE_BUTTON_WHEEL_UP
				root.push_input(button, true)
			"zoom_reset":
				var zoom_control = _world._toolbar._zoom_control
				zoom_control.present(_world._camera.zoom.x)
				var reset: Vector2 = zoom_control.global_position + zoom_control.reset_rect().get_center()
				_mouse(true, reset)
				_mouse(false, reset)
			"home": _world._return_to_railway()
			"right", "middle":
				button.button_index = MOUSE_BUTTON_RIGHT if navigation == "right" else MOUSE_BUTTON_MIDDLE
				root.push_input(button, true)
		var chosen: Vector2 = _world._camera.position
		_world._process(0.1)
		_check(_world._follow == null and _world._camera.position.is_equal_approx(chosen), "Manual navigation keeps camera control after following: " + navigation)
		if navigation in ["right", "middle"]:
			button.pressed = false
			root.push_input(button, true)


func _generated_world() -> void:
	var sample := Main.WorldGenerator.generate(1729)
	var repeat := Main.WorldGenerator.generate(1729)
	_check(sample == repeat and sample != Main.WorldGenerator.generate(1730), "Seeded generator is repeatable and different seeds produce different terrain")
	_check(sample.landscape.values().count("forest") > 500 and sample.landscape.values().count("field") > 100 and sample.lakes.size() in [1, 2], "Large generated area contains coherent forest, fields, lakes and open meadow")
	var clear := true
	for cell in sample.landscape:
		if ((Vector2(cell) + Vector2.ONE * 0.5) * Main.Landscape.CELL).length() < 550: clear = false
	_check(clear and sample.streams[0][0].x < -3072 and sample.streams[0][-1].x > 3072, "Generator leaves central building clearing and stream outlets continue beyond generated area")
	await _fresh()
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	var original := Main.HistoryState.capture(_world)
	var old_view: Vector2 = _world._camera.position
	_control_tap(Action.WORLD, true)
	await process_frame
	_check(_world._toolbar.group_menu_open(Action.WORLD) and not _world._toolbar.reset_pending, "Top-right New World opens dropdown without replacing scene")
	_control_tap(Action.GENERATE, true)
	_check(_world._toolbar.reset_pending and Main.HistoryState.capture(_world) == original, "Generated terrain asks before replacing existing railway")
	_control_tap(Action.CANCEL_RESET)
	_check(Main.HistoryState.capture(_world) == original, "Cancelling generation leaves whole scene untouched")
	_control_tap(Action.WORLD)
	await process_frame
	_control_tap(Action.GENERATE)
	_control_tap(Action.CONFIRM_RESET)
	_check(_world._landscape.generated and _world._tracks.is_empty() and not _world._streams.lakes.is_empty() and _world._camera.zoom == Vector2.ONE, "Confirmed generated world replaces railway and starts at full-size clearing")
	var generated := Main.HistoryState.capture(_world)
	_check(Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Generated world validates for ordinary save format")
	_world._undo_last_track()
	_check(Main.HistoryState.capture(_world) == original and _world._camera.position == old_view, "One undo of generation restores previous world and camera")
	_world._redo_last_action()
	_check(Main.HistoryState.capture(_world) == generated, "Redo restores exact materialized terrain instead of rerolling")
	_world._set_view_anchor(Vector2.ZERO, Vector2(640, 340), 1)
	_tool(Action.TRACK)
	_stroke([Vector2(-300, 0), Vector2(300, 0)])
	_world._return_to_railway()
	_check(_world._camera.zoom.x > 0.8 and _world._visible_world_rect().has_point(Vector2.ZERO), "Home focuses built railway instead of fitting all generated nature")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.WORLD, true)
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(_world._toolbar._group_panels[Action.WORLD].get_global_rect()), "New World dropdown fits narrow touch viewport")
	_control_tap(Action.GENERATE, true)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(not _world._toolbar.reset_pending and _world._tracks.size() == 1, "Focus loss cancels pending generated world without losing railway")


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


func _advance_cars(seconds: float) -> bool:
	var safe := true
	for i in roundi(seconds * 60):
		_world._traffic.step(1.0 / 60)
		for car in _world._cars: safe = safe and _world._traffic.clear_pose(car, car.position, car.rotation)
	return safe


func _personal_cars() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.CAR, true)
	_stroke([Vector2(500, 443)])
	_check(_world._cars.size() == 1 and _world._tool == Action.HAND, "Native road menu places personal car and returns to hand mode")
	var car = _world._cars[0]
	_check(car.direction == 1 and car.position.distance_to(Vector2(500, 443)) < 0.1, "Car snaps to right-hand lane on tapped side of road")
	_advance_cars(1)
	_check(car.position.x > 520 and not car.stopped, "New car accelerates and drives without another tap")
	_tap_world(car.position, true)
	var parked: Vector2 = car.position
	_advance_cars(1)
	_check(car.stopped and car.position == parked, "Touch tap parks car without movement")
	_tap_world(car.position)
	var turning := false
	var safe := true
	var largest_step := 0.0
	for i in 600:
		var previous: Vector2 = car.position
		safe = _advance_cars(1.0 / 60) and safe
		largest_step = maxf(largest_step, previous.distance_to(car.position))
		turning = turning or not car.turn.is_empty()
	_check(turning and car.direction == -1 and car.position.y < 430 and not car.stopped, "Dead end turns car smoothly onto opposite lane and keeps it driving")
	_check(safe and largest_step < 2, "Turning does not teleport car across road or other vehicles")
	_tool(Action.CAR)
	_stroke([Vector2(400, 443)])
	_check(_world._cars.size() == 2 and _world._cars[1].color != car.color, "Additional personal cars use different train-palette colors")
	_world._undo_last_track()
	_check(_world._cars.size() == 1, "Undo removes placed car")
	_world._redo_last_action()
	_check(_world._cars.size() == 2, "Redo restores car with its lane and color")
	_tool(Action.CAR)
	_stroke([Vector2(400, 470)])
	_check(_world._cars.size() == 2 and _world._tool == Action.CAR, "Occupied lane refuses another car with a placement notice")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.ROADS, true)
	await process_frame
	var panel: Rect2 = _world._toolbar._group_panels[Action.ROADS].get_global_rect()
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel), "Three road options including car fit narrow screen")
	_control_tap(Action.CAR, true)
	_check(_world._tool == Action.CAR and not _world._toolbar.picker_open(), "Narrow native touch picker selects car")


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

func _parking_lots() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.PARKING, true)
	_stroke([Vector2(600, 430)])
	if _world._features.is_empty():
		_check(false, "Road menu places a parking lot")
		return
	var lot = _world._features[0]
	_check(lot.kind == "parking" and _world._cargo.is_empty() and not lot.occupied(), "Road menu places an empty parking lot beside the road")
	var road_gap: float = absf(lot.to_local(Vector2(600, 350)).y - Main.ParkingLot.SIDE)
	_check(road_gap < 2 and absf(lot.to_local(Vector2(600, 350)).x) < 20, "Parking lot snaps beside the lane and faces the road")
	_world._place_car(Vector2(400, 363))
	_world._place_car(Vector2(800, 363))
	var first = _world._cars[0]
	var second = _world._cars[1]
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	var stall: Vector2 = lot.to_global(Main.ParkingLot.stall_center(1))
	_stroke([first.position, stall])
	_check(first.parked_lot == lot and first.parked_slot == 1 and first.road < 0 and first.position.distance_to(stall) < 1, "Dropped car stands on the stall")
	_check(absf(angle_difference(first.rotation, lot.rotation - PI * 0.5)) < 0.01, "Parked car faces the hedge")
	_world._undo_last_track()
	_check(_world._cars[0].parked_lot == null and _world._cars[0].road >= 0, "Undo takes the car off the stall")
	_world._redo_last_action()
	lot = _world._features[0]
	first = _world._cars[0]
	_check(first.parked_lot == lot and first.parked_slot == 1, "Redo parks the car again")
	second = _world._cars[1]
	_stroke([second.position, stall])
	_check(second.parked_lot == null and second.road >= 0, "Occupied stall refuses another car")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.cars[0].has("parked") and not data.cars[1].has("parked"), "Parked car is saved with its stall")
	var broken := data.duplicate(true)
	broken.cars[1]["parked"] = {"lot": 0, "slot": 1}
	broken.cars[1].road = -1
	broken.cars[1].stopped = true
	_check(not Main.WorldStore.validate(broken), "Two cars cannot share a saved stall")
	_world._reset_world()
	Main.WorldStore.restore(_world, data)
	lot = _world._features[0]
	first = _world._cars[0]
	_check(first.parked_lot == lot and first.parked_slot == 1 and first.stopped, "Loading restores the parked car")
	_stroke([first.position, Vector2(500, 363)])
	_check(first.parked_lot == null and first.road >= 0, "Parked car can be carried back onto the road")
	_stroke([first.position, lot.to_global(Main.ParkingLot.stall_center(2))])
	_tool(Action.PARKING)
	_stroke([lot.position, lot.position + Vector2(200, 0)])
	var moved = _world._features[0]
	first = _world._cars[0]
	_check(moved.position.x > 700 and first.parked_lot == moved and first.position.distance_to(moved.to_global(Main.ParkingLot.stall_center(2))) < 1, "Moving the lot moves its parked car")
	_world._begin_feature(moved.position, moved)
	_world._remove_carried()
	_check(moved in _world._features and first.parked_lot == moved, "Occupied lot returns when thrown away")
	_world._cancel_interaction()
	_world._cars.erase(first)
	first.hide()
	_world._begin_feature(moved.position, moved)
	_world._remove_carried()
	_check(not (moved in _world._features), "Empty lot can be removed")


func _engine_depot() -> void:
	await _fresh()
	_stroke([Vector2(200, 300), Vector2(900, 300)])
	_tool(Action.DEPOT)
	_stroke([Vector2(880, 330)])
	if _world._features.is_empty() or _world._features[0].kind != "depot":
		_check(false, "Structures menu places an engine shed")
		return
	var depot = _world._features[0]
	_check(depot.track == _world._tracks[0] and depot.end_at_max and depot.position.distance_to(Vector2(900, 300)) < 2 and absf(depot.rotation) < 0.05 and not depot.door_open, "Shed snaps to the track end with a closed door")
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 300)])
	var train = _world._trains[0]
	train.set_process(false)
	train.set_stopped(false)
	_check(train.cars.size() == 4, "Whole train with wagons is used for the shed")
	for i in 4000:
		train._process(1.0 / 60)
		if train.is_stopped(): break
	_check(train.is_stopped() and train.garage == null and absf(train.front_offset() - (depot.door_offset - Main.Depot.FRONT_STOP)) < 0.5, "Closed door stops the whole train before the shed")
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	_stroke([depot.to_global(Vector2(-30, 0))])
	_check(depot.door_open, "Tapping the shed opens its door")
	for i in 20: depot._process(0.1)
	_check(depot.barrier > 0.99 and not train.is_stopped(), "Open door sets the waiting train off")
	var sizes: Array = []
	for i in 4000:
		train._process(1.0 / 60)
		if train.garage != null and sizes.is_empty(): sizes.append(train.cars.filter(func(car): return car.visible).size())
		if train.is_stopped(): break
	_check(train.is_stopped() and train.garage == depot and depot.occupied() and train.cars.all(func(car): return not car.visible), "Whole train drives in and is hidden inside")
	_check(not sizes.is_empty() and sizes[0] >= 1, "Train disappears gradually through the door")
	_check(_world._trains[0].hit_test(depot.global_position, 80.0) == false and train.hit_test(Vector2(-9999, 0), 5.0) == false, "Hidden train cannot be picked")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.trains[0].garage == 0 and data.features[0].open == true, "Train inside the shed and open door are saved")
	_world._begin_feature(depot.position, depot)
	_world._remove_carried()
	_check(depot in _world._features, "Shed with a train inside cannot be removed")
	_world._cancel_interaction()
	_world._reset_world()
	Main.WorldStore.restore(_world, data)
	depot = _world._features[0]
	train = _world._trains[0]
	train.set_process(false)
	_check(train.garage == depot and train.cars.all(func(car): return not car.visible) and train.is_stopped(), "Loading restores the hidden train inside")
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	_stroke([depot.to_global(Vector2(-30, 0))])
	_check(not train.is_stopped() and train.garage == depot, "Tapping the shed sends the train out")
	for i in 4000:
		train._process(1.0 / 60)
		if train.garage == null: break
	_check(train.garage == null and train.cars.all(func(car): return car.visible) and depot.depth_of(train.rear_offset()) < 0.0, "Whole train drives out and shows again")
	for i in 300: train._process(1.0 / 60)
	_stroke([depot.to_global(Vector2(-30, 0))])
	for i in 20: depot._process(0.1)
	_check(not depot.door_open and depot.barrier < 0.01, "Tapping an empty shed closes its door")
	_world._undo_last_track()
	_check(depot.door_open, "Undo restores the open door")
	_world._redo_last_action()
	_check(not depot.door_open, "Redo closes the door again")
	_tool(Action.TRACK)
	_stroke([Vector2(200, 500), Vector2(300, 500)])
	_tool(Action.DEPOT)
	_stroke([Vector2(290, 510)])
	_check(_world._features.size() == 1, "A short track cannot hold a shed")


func _car_passengers() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_world._place_car(Vector2(500, 363))
	var car = _world._cars[0]
	_check(car.kind == "car" and car.seats.size() == 2, "A car has two passenger seats")
	car.stopped = true
	_tool(Action.PERSON)
	_world._place_person(car.seats[0].global_position)
	_world._place_person(car.seats[1].global_position)
	_check(car.seats.all(func(seat): return seat.load_item != null) and _world._cargo.size() == 2, "Passengers sit in a standing car")
	_check(not _world._person_placement(car.position).valid, "Full car refuses another passenger")
	_check(absf(car.seats[0].rotation + car.rotation) < 0.001, "Passengers stay upright")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.version == Main.WorldStore.VERSION and data.cargo.filter(func(item): return item.parent == "bus").size() == 2, "Car passengers are saved with their seats")
	_world._reset_world()
	Main.WorldStore.restore(_world, data)
	car = _world._cars[0]
	_check(car.seats.all(func(seat): return seat.load_item != null and seat.load_item.get_parent() == seat), "Loading seats the passengers again")
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	var rider = car.seats[0].load_item
	_stroke([rider.global_position, Vector2(520, 470)])
	Support.settle_animations(self)
	_check(car.seats[0].load_item == null and rider.get_parent() != car.seats[0], "Passenger can be carried out of a car")
	_world._undo_last_track()
	car = _world._cars[0]
	_check(car.seats[0].load_item != null, "Undo seats the passenger again")
	car.stopped = false
	car.speed = 40.0
	_check(not car.can_board(), "A moving car is not boarded")


func _world_upload() -> void:
	await _fresh()
	_stroke([Vector2(200, 300), Vector2(900, 300)])
	var folder := DirAccess.create_temp("vlacky-upload-test")
	var base: String = folder.get_current_dir()
	var uploader := Main.WorldUploader.new()
	uploader.config_path = base + "/upload.cfg"
	uploader.settings_path = base + "/upload.json"
	uploader.legacy_credentials_path = base + "/legacy.json"
	uploader.queue_directory = base + "/queue"
	uploader.use_environment = false
	var rsa := Crypto.new().generate_rsa(2048)
	var Crypto_open := func(envelope: Dictionary, key: CryptoKey) -> String: return load("res://scripts/world_crypto.gd").open(envelope, key)
	var write := func(path: String, text: String) -> void:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	var calls: Array = []
	var replies: Array = []
	var send := func(url: String, headers: PackedStringArray, body: String, gate: Callable) -> Dictionary:
		if gate.call(func() -> Error: return OK) == ERR_UNAVAILABLE: return {"status": Main.WorldUploader.STATUS_CANCELLED}
		calls.append([url, headers, body])
		var reply = replies.pop_front() if not replies.is_empty() else 201
		return reply if reply is Dictionary else {"status": reply}
	uploader.transport = send
	var queued_name := RegEx.create_from_string("^[0-9]{10}-reset-[0-9a-f]{6}\\.json$")
	uploader._load()
	_check(not uploader.available() and not uploader.set_enabled(true) and not uploader.enabled, "Uploading cannot be switched on without an upload server")
	write.call(uploader.settings_path, JSON.stringify({"endpoint": ""}))
	write.call(uploader.legacy_credentials_path, JSON.stringify({"token": "old"}))
	var public_key := CryptoKey.new()
	public_key.load_from_string(rsa.save_to_string(true), true)
	uploader.public_key = public_key
	uploader._load()
	_check(not uploader.available() and not FileAccess.file_exists(uploader.legacy_credentials_path), "The empty placeholder address sends nothing and an old token is removed from the device")
	_check(Main.WorldUploader.split_url("http://example.com/v1/worlds").is_empty() and Main.WorldUploader.split_url("https://bad host/v1").is_empty() and Main.WorldUploader.split_url("https://upload.example:8443/v1/worlds").port == 8443
		and Main.WorldUploader.split_url("https://upload.example/v1/worlds").path == "/v1/worlds" and not Main.WorldUploader.split_url("http://localhost:8787/v1/worlds").is_empty(), "Only https addresses or a local test server are used")
	write.call(uploader.settings_path, JSON.stringify({"endpoint": "https://upload.example/v1/worlds"}))
	uploader._load()
	_check(uploader.available() and uploader.device_id.length() == 16 and not uploader.enabled, "Uploading stays off until a parent switches it on")
	_check(not uploader.submit(Main.WorldStore.capture(_world), "reset"), "A disabled uploader sends nothing")
	_check(uploader.set_enabled(true), "A parent can switch uploading on")
	_check(not uploader.submit({"tracks": [], "roads": []}, "reset"), "An empty world is not sent")
	var world := Main.WorldStore.capture(_world, true)
	_check(uploader.submit(world, "reset"), "A finished world is queued")
	uploader.wait_idle()
	var headers := Array(calls[0][1]) if calls.size() > 0 else []
	_check(calls.size() == 1 and uploader.queued_count() == 0 and calls[0][0] == "https://upload.example/v1/worlds" and headers.has("X-Vlacky-Device: " + uploader.device_id)
		and headers.has("Content-Type: application/json") and headers.any(func(h): return h.begins_with("X-Vlacky-Name: ") and queued_name.search(h.trim_prefix("X-Vlacky-Name: ")) != null), "A background thread sends it to the upload server and clears the queue")
	var uploaded: String = calls[0][2]
	var envelope = JSON.parse_string(uploaded)
	var opened = JSON.parse_string(Crypto_open.call(envelope, rsa))
	_check(not uploaded.contains("tracks") and not str(headers).contains("token") and opened is Dictionary and opened.world.tracks.size() == world.tracks.size() and opened.has("app_version"), "Only the sealed world leaves the device, never readable content")
	var altered: Dictionary = envelope.duplicate()
	altered["data"] = Marshalls.raw_to_base64(Marshalls.base64_to_raw(altered.data).slice(0, -16) + PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]))
	_check(Crypto_open.call(altered, rsa) == "", "An altered envelope reveals nothing")
	_check(not uploader.submit(world, "reset"), "The same world is not sent twice")
	_stroke([Vector2(200, 500), Vector2(900, 500)])
	replies.assign([{"status": 429, "retry_after": 120}])
	_check(uploader.submit(Main.WorldStore.capture(_world, true), "reset"), "A changed world is queued again")
	while uploader._thread != null and uploader._thread.is_alive(): OS.delay_msec(5)
	uploader._process(31.0)  # the periodic check runs after the thread ended but before it was joined
	uploader.wait_idle()
	_check(calls.size() == 2 and uploader.queued_count() == 1 and uploader.last_error == "HTTP 429" and uploader.seconds_until_retry() > 100.0
		and uploader.seconds_until_retry() <= 120.0, "A rate-limited upload waits for the server's Retry-After, which the periodic check neither skips nor replaces")
	_check(uploader.submit({"tracks": [1]}, "reset") and uploader.submit({"tracks": [2]}, "reset"), "Worlds are still queued while the server asks to wait")
	uploader.wait_idle()
	var names: Array = uploader._queued()
	_check(calls.size() == 2 and names.size() == 3 and names.all(func(n): return queued_name.search(n) != null), "Nothing is sent before Retry-After and worlds queued in the same second get their own names")
	replies.assign([{"status": 429, "retry_after": 7200}])
	uploader.drain()
	_check(calls.size() == 3 and uploader.seconds_until_retry() > 3500.0 and uploader.seconds_until_retry() <= 3600.0, "A long Retry-After is capped at one hour")
	replies.assign([503])
	uploader.drain()
	_check(calls.size() == 4 and absf(uploader.seconds_until_retry() - Main.WorldUploader.RETRY_SECONDS) < 5.0, "Without Retry-After the usual retry delay applies")
	var posts := [0]
	var start_post := func() -> Error:
		posts[0] += 1
		return OK
	uploader.transport = func(_url: String, _headers: PackedStringArray, _body: String, gate: Callable) -> Dictionary:
		uploader.set_enabled(false)  # the parent switches off while DNS and TLS are still connecting
		return {"status": Main.WorldUploader.STATUS_CANCELLED} if gate.call(start_post) == ERR_UNAVAILABLE else {"status": 201}
	uploader.drain()
	_check(posts[0] == 0 and calls.size() == 4 and uploader.queued_count() == 3 and not uploader.enabled, "Switching uploading off while connecting starts no request and keeps the queue")
	uploader.transport = send
	uploader._defer(600.0)
	uploader.set_enabled(true)
	uploader.wait_idle()
	_check(calls.size() == 4, "Switching back on still waits for a pending retry")
	uploader.transport = func(url: String, headers: PackedStringArray, body: String, gate: Callable) -> Dictionary:
		var reply: Dictionary = send.call(url, headers, body, gate)
		uploader.set_enabled(false)
		return reply
	uploader.drain()
	_check(calls.size() == 5 and uploader.queued_count() == 2 and not uploader.enabled, "Switching uploading off after a request stops sending before the next file")
	uploader.transport = send
	uploader._defer(600.0)
	uploader.set_enabled(true)
	write.call(uploader.queue_directory + "/0000000001-reset.json", uploaded)
	replies.assign([400, 201, 201])
	uploader.drain()
	_check(uploader.queued_count() == 0 and calls.size() == 8 and uploader.last_error == "", "A file the server refuses as invalid is dropped and the rest of the queue is sent")
	write.call(uploader.queue_directory + "/0000000002-reset.json", uploaded)
	replies.assign([409])
	uploader.drain()
	_check(uploader.queued_count() == 0 and calls.size() == 9 and uploader.last_error == "", "A world the server already has counts as sent")
	var suffixes: Array = []
	uploader.name_suffix = func() -> String: return suffixes.pop_front()
	var now := int(Time.get_unix_time_from_system())
	for second in [now, now + 1]: write.call(uploader.queue_directory + "/%010d-reset-aaaaaa.json" % second, "older")
	suffixes.assign(["aaaaaa", "aaaaaa", "bbbbbb"])
	uploader._defer(600.0)
	_check(uploader.submit({"tracks": [3]}, "reset"), "A world is queued even when its first name is taken")
	var queued: Array = uploader._queued()
	_check(queued.size() == 3 and queued.filter(func(n): return n.ends_with("-reset-bbbbbb.json")).size() == 1
		and queued.filter(func(n): return n.ends_with("-aaaaaa.json")).all(func(n): return FileAccess.get_file_as_string(uploader.queue_directory + "/" + n) == "older"), "A queued world never overwrites an older one with the same name")
	uploader.free()
	_check(Main.Toolbar.PARENT_ACTIONS.has(Main.Toolbar.Action.UPLOAD) and Main.Toolbar.PARENT_ACTIONS.has(Main.Toolbar.Action.UPDATE), "Updates, reports and uploads are parent actions")
	var requested := [0]
	_world._toolbar.upload_requested.connect(func(_value): requested[0] += 1)
	_world.parent_gate_msec = 1500
	_control_tap(Action.WORLD, true)
	await process_frame
	_control_tap(Action.UPLOAD, true)
	_check(requested[0] == 0, "A quick tap on a parent button does not act")
	_world.parent_gate_msec = 0
	_control_tap(Action.UPLOAD, true)
	_check(requested[0] == 1, "A held parent button acts")


## The probe tool (tools/upload_probe.gd) keeps its uploader in its own folders. These checks use a mock
## transport and folders the probe makes itself; the real game's user:// profile is never read or written here.
func _upload_probe() -> void:
	var folder := UploadProbe.make_probe_folder()
	_check(UploadProbe.is_probe_folder(folder) and DirAccess.dir_exists_absolute(folder), "The probe gets its own folder outside user://")
	var isolated := UploadProbe.build_isolated_uploader(folder)
	_check(isolated != null and not isolated.is_inside_tree() and isolated.config_path == folder.path_join("upload.cfg") and isolated.queue_directory == folder.path_join("upload_queue")
		and isolated.legacy_credentials_path == folder.path_join("legacy_upload.json") and not isolated.use_environment, "Before entering the tree the uploader points only at the probe folder")
	var game_defaults := [Main.WorldUploader.CONFIG_FILE, Main.WorldUploader.QUEUE_DIRECTORY, Main.WorldUploader.LEGACY_CREDENTIALS]
	_check(isolated != null and [isolated.config_path, isolated.queue_directory, isolated.legacy_credentials_path].all(func(path: String) -> bool: return not path.begins_with("user://") and not game_defaults.has(path)), "No uploader path is a user:// default of the game")
	if isolated != null: isolated.free()
	var base := UploadProbe.normalize_folder(folder)
	var game_root := UploadProbe.normalize_folder(ProjectSettings.globalize_path("user://"))
	var code_root := UploadProbe.normalize_folder(ProjectSettings.globalize_path("res://"))
	_check(UploadProbe.is_probe_folder(base + "/") and UploadProbe.is_probe_folder(base.replace("/", "\\")), "A trailing separator or backslashes name the same probe folder")
	_check(not UploadProbe.is_probe_folder("vlacky-upload-probe-rel") and not UploadProbe.is_probe_folder("user://vlacky-upload-probe-x") and not UploadProbe.is_probe_folder("res://vlacky-upload-probe-x") and not UploadProbe.is_probe_folder(""), "Relative and Godot virtual paths are refused")
	_check(not UploadProbe.is_probe_folder(base + "/../vlacky-upload-probe-x") and not UploadProbe.is_probe_folder(base + "/./vlacky-upload-probe-x") and not UploadProbe.is_probe_folder(base + "/x/../../vlacky-upload-probe-x"), "Paths with . or .. segments are refused")
	_check(not UploadProbe.is_probe_folder(game_root.path_join("vlacky-upload-probe-x")) and not UploadProbe.is_probe_folder(game_root.to_upper().path_join("vlacky-upload-probe-x")) and not UploadProbe.is_probe_folder(code_root.path_join("vlacky-upload-probe-x")), "Folders inside the game's user:// or res:// are refused, whatever the case")
	_check(UploadProbe.is_probe_folder(game_root + "2/vlacky-upload-probe-x"), "A sibling folder with a similar name is not refused")
	# A junction inside a probe folder is removed as a link: its target and the files in it survive.
	var outside := DirAccess.create_temp("vlacky-upload-test-outside", true).get_current_dir()
	_write_text(outside.path_join("keep.txt"), "KEEP")
	if OS.get_name() == "Windows":
		var link := folder.path_join("linked")
		var output: Array = []
		var linked := OS.execute("cmd", PackedStringArray(["/c", "mklink", "/J", link.replace("/", "\\"), outside.replace("/", "\\")]), output, true) == 0 and DirAccess.dir_exists_absolute(link)
		_check(linked and UploadProbe.remove_probe_folder(folder) and not DirAccess.dir_exists_absolute(folder) and FileAccess.get_file_as_string(outside.path_join("keep.txt")) == "KEEP", "Removal deletes a junction as a link and leaves its target untouched")
	else:
		UploadProbe.remove_probe_folder(folder)
	_remove_test_folder(outside)
	# Mock runs: every probe run stays in its own folder; the mock always sees the folder of the newest probe.
	var probes: Array = []
	var sent: Array = []
	var queued_at_send: Array = []
	var queued_text: Array = []
	var mock := func(url: String, headers: PackedStringArray, body: String, gate: Callable) -> Dictionary:
		if gate.call(func() -> Error: return OK) == ERR_UNAVAILABLE: return {"status": Main.WorldUploader.STATUS_CANCELLED}
		var queue: String = probes.back().run_folder.path_join("upload_queue")
		sent.append([url, headers, body])
		queued_at_send.append(DirAccess.get_files_at(queue).size())
		var name := ""
		for header in headers:
			if header.begins_with("X-Vlacky-Name: "): name = header.trim_prefix("X-Vlacky-Name: ")
		queued_text.append(FileAccess.get_file_as_string(queue.path_join(name)))
		return {"status": 201, "retry_after": 0}
	var probe := UploadProbe.new()
	probes.append(probe)
	probe.transport = mock
	var results: Array = []
	probe.finished.connect(func(ok: bool) -> void: results.append(ok))
	root.add_child(probe)
	var frames := 0
	while results.is_empty() and frames < 1200:
		await process_frame
		frames += 1
	var run_folder: String = probe.run_folder
	probe.queue_free()
	await process_frame
	var headers := PackedStringArray(sent[0][1]) if sent.size() == 1 else PackedStringArray()
	_check(results == [true] and sent.size() == 1 and headers.has("X-Vlacky-Device: 00000000000000fe") and queued_at_send == [1],
		"The probe sends its test world once, from its own folder, under its fixed device id")
	_check(sent.size() == 1 and sent[0][2] == queued_text[0] and not str(sent[0][2]).is_empty(), "The body sent is the very file the probe queued in its own folder")
	_check(UploadProbe.is_probe_folder(run_folder) and not DirAccess.dir_exists_absolute(run_folder), "The probe removes its own folder after the run")
	# Without an address the probe reports a failure and sends nothing.
	var sends_before := sent.size()
	var unavailable := UploadProbe.new()
	probes.append(unavailable)
	unavailable.transport = mock
	unavailable.settings_path = folder.path_join("missing-settings.json")
	var unavailable_results: Array = []
	unavailable.finished.connect(func(ok: bool) -> void: unavailable_results.append(ok))
	root.add_child(unavailable)
	var unavailable_folder: String = unavailable.run_folder
	root.remove_child(unavailable)
	unavailable.free()
	_check(unavailable_results == [false] and sent.size() == sends_before and not DirAccess.dir_exists_absolute(unavailable_folder), "A probe without a server address reports failure, sends nothing and cleans up")
	# Freeing the probe before its run ends stops the uploader and removes its folder.
	var early := UploadProbe.new()
	probes.append(early)
	early.transport = mock
	root.add_child(early)
	var early_folder: String = early.run_folder
	var early_existed := DirAccess.dir_exists_absolute(early_folder)
	root.remove_child(early)
	early.free()
	_check(early_existed and not DirAccess.dir_exists_absolute(early_folder) and UploadProbe.is_probe_folder(early_folder), "Freeing the probe mid-run removes its own folder")
	UploadProbe.remove_probe_folder(folder)


## The probe run in its own Godot process, whose user:// is a throwaway folder holding fake game upload files.
## The child is a copy of the probe with the bundled settings; the real user:// profile is never opened.
func _upload_probe_profile() -> void:
	var profile_name := "vlacky-upload-test-profile-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var profile := OS.get_data_dir().path_join(profile_name)
	var project := DirAccess.create_temp("vlacky-upload-test-project", true).get_current_dir()
	_write_text(project.path_join("project.godot"), "config_version=5\n\n[application]\n\nconfig/name=\"VlackyUploadProbeTest\"\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name=\"%s\"\n" % profile_name)
	for path in ["res://tools/upload_probe.gd", "res://scripts/world_uploader.gd", "res://scripts/world_crypto.gd", "res://diagnostics/upload.json", "res://diagnostics/worlds-public.pem", "res://tests/upload_probe_child.gd"]:
		_write_text(project.path_join(path.trim_prefix("res://")), FileAccess.get_file_as_string(path))
	var rsa := Crypto.new().generate_rsa(2048)
	var key := CryptoKey.new()
	key.load_from_string(rsa.save_to_string(true), true)
	var sealed: Dictionary = load("res://scripts/world_crypto.gd").seal(JSON.stringify({"app_version": "fake", "world": {"tracks": [{"note": "FAKE-GAME-WORLD"}]}}), key)
	_write_text(profile.path_join("upload.cfg"), "[upload]\n\nenabled=true\ndevice=\"00000000000000aa\"\nlast_hash=\"fake\"\n")
	_write_text(profile.path_join("upload.json"), JSON.stringify({"token": "FAKE-GAME-TOKEN"}))
	_write_text(profile.path_join("world.json"), JSON.stringify({"tracks": [{"note": "FAKE-GAME-SAVE"}]}))
	_write_text(profile.path_join("upload_queue/0000000001-reset-aaaaaa.json"), JSON.stringify(sealed))
	var before := _folder_digests(profile)
	var output: Array = []
	var exit_code := OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", project, "--log-file", project.path_join("child.log"), "--script", "res://tests/upload_probe_child.gd"]), output, true)
	var text := ""
	for line in output: text += str(line)
	var match := RegEx.create_from_string("PROFILE_CHILD user_dir=(\\S+) ok=(true|false) sent=(\\d+) game_files=(\\d+) game_bodies_sent=(\\d+)").search(text)
	_check(exit_code == 0 and match != null, "The probe child process runs to the end")
	if match != null:
		_check(UploadProbe.normalize_folder(match.get_string(1)).to_lower() == UploadProbe.normalize_folder(profile).to_lower(), "The child really runs with the throwaway profile")
		_check(match.get_string(2) == "true" and match.get_string(3) == "1" and match.get_string(5) == "0", "The probe sends only its own world; no fake game queue file is sent")
	_check(_folder_digests(profile) == before, "The fake game profile keeps every file unchanged")
	_remove_test_folder(profile)
	_remove_test_folder(project)


## Hashes of every file under path (or of path itself when it is a file); empty when nothing is there.
func _folder_digests(path: String) -> Dictionary:
	var digests := {}
	if FileAccess.file_exists(path):
		digests[path] = FileAccess.get_sha256(path)
		return digests
	var dir := DirAccess.open(path)
	if dir == null: return digests
	for sub in dir.get_directories(): digests.merge(_folder_digests(path.path_join(sub)))
	for file in dir.get_files(): digests[path.path_join(file)] = FileAccess.get_sha256(path.path_join(file))
	return digests


func _write_text(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove_test_folder(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub in dir.get_directories():
		if dir.is_link(sub): DirAccess.remove_absolute(path.path_join(sub))
		else: _remove_test_folder(path.path_join(sub))
	for file in dir.get_files(): DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _vehicle_turning() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_world._place_car(Vector2(500, 363))
	var car = _world._cars[0]
	var before: Vector2 = car.position
	var heading: int = car.direction
	_check(_world.request_vehicle_turn(car.get_instance_id()) and car.direction == -heading and car.position.y < 350 and absf(angle_difference(car.rotation, PI)) < 0.05 + (0.0 if heading > 0 else PI), "A car swings into the opposite lane and faces the other way")
	_world._undo_last_track()
	car = _world._cars[0]
	_check(car.direction == heading and car.position.distance_to(before) < 0.1, "Undo turns the car back")
	var blocker := Main.RoadCar.new()
	blocker.world = _world
	blocker.road = car.road
	blocker.offset = car.offset
	blocker.direction = -car.direction
	_world.add_child(blocker)
	_world._cars.append(blocker)
	_world._traffic.adopt_network()
	_check(not _world.request_vehicle_turn(car.get_instance_id()) and car.direction == heading, "A car cannot turn into an occupied lane")
	_world._cars.erase(blocker)
	blocker.queue_free()
	_world._traffic.adopt_network()
	await _speed_levels()


func _forest_roads() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(600, 350)])
	_tool(Action.FOREST_ROAD)
	_stroke([Vector2(600, 350), Vector2(1000, 350)])
	_check(_world._roads.paths.size() == 1 and _world._roads.forest.size() == 1, "A forest track continues the road and is kept as its own stroke")
	_check(_world._roads.rough_at(Vector2(800, 350)) and not _world._roads.rough_at(Vector2(400, 350)) and not _world._roads.rough_at(Vector2(800, 450)), "Only the forest part of the road is rough")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.forest_roads.size() == 1, "Forest tracks are saved and validate")
	_world._place_car(Vector2(800, 363))
	var rough_car = _world._cars[0]
	_world._place_car(Vector2(300, 363))
	var smooth_car = _world._cars[1]
	for car in [rough_car, smooth_car]:
		car.stopped = false
		car.speed = 70.0
	_world._traffic.adopt_network()
	for i in 20: _world._traffic.step(0.05)
	_check(rough_car.speed < Main.RoadCar.MAX_SPEED * 0.55 and smooth_car.speed > Main.RoadCar.MAX_SPEED * 0.8, "A car slows down on the forest track and not on the road")
	_tool(Action.ROAD_ERASE)
	_stroke([Vector2(800, 330), Vector2(800, 380)])
	_check(_world._roads.forest.size() == 2 and not _world._roads.rough_at(Vector2(800, 350)), "Erasing cuts the forest track together with the road")
	_world._undo_last_track()
	_check(_world._roads.forest.size() == 1 and _world._roads.rough_at(Vector2(800, 350)), "Undo brings the forest track back")
	_world._undo_last_track()
	_check(_world._roads.forest.is_empty() and not _world._roads.rough_at(Vector2(800, 350)), "Undoing the stroke removes the forest track")


func _forest_junctions_and_bridges() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1000, 350)])
	_tool(Action.FOREST_ROAD)
	_stroke([Vector2(600, 150), Vector2(600, 550)])
	var forest: Array = _world._roads.forest
	_check(forest.size() == 1, "A forest track can cross an asphalt road")
	_check(_world._roads.rough_at(Vector2(600, 250)) and _world._roads.rough_at(Vector2(600, 460)), "Both arms of the forest track are rough")
	_check(not _world._roads.rough_at(Vector2(600, 350)), "The asphalt junction itself stays plain road")
	_check(_world._roads.model.road_forest_active.size() == 2, "The drawn track is cut in two at the junction")
	var data := Main.WorldStore.capture(_world)
	_check(data.forest_roads.size() == 1, "The saved stroke is the whole one, not the cut pieces")
	# A stream across a forest road: the planks of the bridge are no forest.
	_tool(Action.FOREST_ROAD)
	_stroke([Vector2(700, 600), Vector2(1100, 600)])
	_tool(Action.STREAM)
	_stroke([Vector2(900, 480), Vector2(900, 720)])
	_check(_world._roads.bridges.size() >= 1, "A stream under the forest road makes a bridge")
	_check(not _world._roads.rough_at(Vector2(900, 600)) and _world._roads.rough_at(Vector2(760, 600)), "The bridge deck is not rough but the road before it is")


func _auto_trains() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	var id: int = train.cars[0].get_instance_id()
	_check(_world.vehicle_auto_state(id) == 0 and train.stopped, "A new train waits and does not drive by itself")
	_check(_world.request_train_auto(id) and train.auto_drive and not train.stopped and _world.vehicle_auto_state(id) == 1, "Switching driving by itself on sends the train off")
	_advance_to_stop(train)
	_check(train.stopped and train._end_waiting and is_equal_approx(train._departure_remaining, 10.0), "At the end of the track it rests ten seconds")
	train._process(9.0)
	_check(train.stopped, "It is still resting before the ten seconds pass")
	_world.set_simulation_paused(true)
	train._process(5.0)
	_check(train.stopped and is_equal_approx(train._departure_remaining, 1.0), "A paused game does not count the rest down")
	_world.set_simulation_paused(false)
	train._process(1.2)
	_check(not train.stopped and train.auto_drive, "After ten seconds it turns back by itself")
	_advance_to_stop(train)
	_check(train.stopped and train._end_waiting, "It rests again at the other end")
	_world.request_train_auto(id)
	train._process(30.0)
	_check(not train.auto_drive and train.stopped and not train._end_waiting and train._departure_remaining < 0.0, "Switching off ends the automatic rest and the train stays")
	_world.request_train_auto(id)
	_check(not train.stopped, "Switching on again sends it off again")
	train.set_stopped(true)
	train._process(60.0)
	_check(train.stopped and train.auto_drive, "A stop by hand stays stopped for good, even though the switch is on")
	train.honk()
	_check(not train.stopped, "A tap sends it off again")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.trains[0].auto_drive == true, "The switch is saved with the train")
	var broken: Dictionary = data.duplicate(true)
	broken.trains[0].auto_drive = "yes"
	_check(not Main.WorldStore.validate(broken), "A save with a broken switch is refused")
	var old: Dictionary = data.duplicate(true)
	old.trains[0].erase("auto_drive")
	_check(Main.WorldStore.validate(old), "A save without the switch still loads")
	# A station that waits for the child does not hold an automatic train for good.
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(550, 320)])
	var station = _world._station
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	train = _world._trains[0]
	train.set_process(false)
	_world.request_train_auto(train.cars[0].get_instance_id())
	_advance_to_stop(train)
	_check(not station.automatic_departure and train._waiting_station == station and is_equal_approx(train._departure_remaining, 10.0), "An automatic train waits ten seconds even at a manual station")
	train._process(10.2)
	_check(not train.stopped, "and then drives on")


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
func _run_traffic(seconds: float, first = null, second = null) -> float:
	var smallest := INF
	for i in roundi(seconds * 60.0):
		_world._traffic.step(1.0 / 60.0)
		if first != null: smallest = minf(smallest, _world._traffic._car_gap(first.position, first.rotation, second, first))
	return smallest


func _following_bends_and_passing() -> void:
	# Behind a slower bus a car takes its pace and keeps its distance.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 360), Vector2(1200, 360)])
	var bus := _spawn_road_car("bus", 400.0, 1)
	var car := _spawn_road_car("car", 300.0, 1)
	# A parked oncoming car far ahead keeps the oncoming lane closed: no overtaking here.
	var oncoming := _spawn_road_car("car", 700.0, -1)
	oncoming.stopped = true
	var smallest := _run_traffic(8.0, car, bus)
	_check(absf(car.speed - bus.speed) < 4.0 and car.speed < Main.RoadCar.MAX_SPEED * 0.9, "A car behind a bus slows to the speed of the bus")
	_check(smallest >= 18.0 and car.pass_phase == 0, "It follows at a safe distance and does not overtake into a closed lane")
	# The same road, nothing in the oncoming lane: the car overtakes the slow bus.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 360), Vector2(1200, 360)])
	bus = _spawn_road_car("bus", 400.0, 1, 0.5)
	car = _spawn_road_car("car", 200.0, 1)
	var seen_out := false
	var reserved := false
	var lowest_mix := 1.0
	var gap := INF
	for i in 60 * 22:
		_world._traffic.step(1.0 / 60.0)
		gap = minf(gap, _world._traffic._car_gap(car.position, car.rotation, bus, car))
		if car.pass_phase > 0:
			seen_out = true
			reserved = reserved or _world._traffic._passers.get(car.edge) == car
		lowest_mix = minf(lowest_mix, car.lane_mix)
		if seen_out and car.pass_phase == 0: break
	_check(seen_out and lowest_mix < -0.95, "A car pulls out into the oncoming lane behind a slow bus on a straight road")
	_check(reserved, "While it is out, the oncoming lane is reserved on that stretch of road")
	_check(car.pass_phase == 0 and is_equal_approx(car.lane_mix, 1.0) and car.progress > bus.progress and _world._traffic._passers.is_empty(), "It ends up in front of the bus, back in its own lane, with the reservation released")
	_check(gap >= 10.0, "The bodies never touch while overtaking")
	# An oncoming car in the way: no overtaking, the car stays behind the bus.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 360), Vector2(1200, 360)])
	bus = _spawn_road_car("bus", 400.0, 1, 0.5)
	car = _spawn_road_car("car", 200.0, 1)
	oncoming = _spawn_road_car("car", 800.0, -1)
	var started := false
	for i in 60 * 3:
		_world._traffic.step(1.0 / 60.0)
		started = started or car.pass_phase > 0
	_check(not started and car.progress < bus.progress, "No overtaking while a car comes the other way")
	# Too little straight road left: the car waits behind the bus.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 360), Vector2(560, 360)])
	bus = _spawn_road_car("bus", 250.0, 1, 0.5)
	car = _spawn_road_car("car", 130.0, 1)
	started = false
	for i in 60 * 4:
		_world._traffic.step(1.0 / 60.0)
		started = started or car.pass_phase > 0
	_check(not started, "No overtaking on a road too short for it")
	# A tight bend takes the speed down, a straight road does not.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 200), Vector2(1100, 200)])
	var straight := _spawn_road_car("car", 150.0, 1)
	var fastest := 0.0
	for i in 60 * 6:
		_world._traffic.step(1.0 / 60.0)
		fastest = maxf(fastest, straight.speed)
	_check(fastest > Main.RoadCar.MAX_SPEED * 0.95, "On a straight road a car reaches its full speed")
	var traffic = _world._traffic
	_check(traffic._corner_speed(0.01, 50.0) == INF and traffic._corner_speed(0.5, 50.0) > traffic._corner_speed(1.2, 50.0) and traffic._corner_speed(2.0, 20.0) >= Main.RoadTraffic.MIN_CORNER_SPEED, "A sharper bend gives a lower comfortable speed, never below the minimum")
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(100, 300), Vector2(500, 300), Vector2(560, 330), Vector2(560, 390), Vector2(500, 420), Vector2(100, 420)])
	var bendy := _spawn_road_car("car", 150.0, 1)
	var slowest := INF
	var reached := false
	for i in 60 * 14:
		_world._traffic.step(1.0 / 60.0)
		if bendy.speed > 70.0: reached = true
		if reached and i > 200: slowest = minf(slowest, bendy.speed)
		if bendy.road < 0: break
	_check(reached and slowest < Main.RoadCar.MAX_SPEED * 0.75, "A car slows down in a sharp bend")


func _traffic_with_overtaking() -> void:
	# A busy loop with a crossing road, slow buses and fast cars: nothing overlaps and
	# nothing gets stuck, whatever the overtaking decides.
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 150), Vector2(1100, 150), Vector2(1100, 600), Vector2(150, 600), Vector2(150, 150)])
	_stroke([Vector2(620, 100), Vector2(620, 650)])
	var cars: Array = []
	var length: float = _world._roads.network.curves[0].get_baked_length()
	for i in 12:
		var kind := "bus" if i % 5 == 2 else "car"
		var car := _spawn_road_car(kind, fposmod(120.0 + i * (length / 12.0), length), 1 if i % 3 != 1 else -1, 0.5 if kind == "bus" else 1.0)
		car.choice = 1000 + i * 37
		cars.append(car)
	var smallest := INF
	var passes := 0
	var was_passing: Dictionary = {}
	for i in 60 * 70:
		_world._traffic.step(1.0 / 60.0)
		if i % 6 != 0: continue
		for a in cars.size():
			if cars[a].pass_phase > 0 and not was_passing.get(a, false): passes += 1
			was_passing[a] = cars[a].pass_phase > 0
			for b in range(a + 1, cars.size()):
				var one: Node2D = cars[a]
				var two: Node2D = cars[b]
				if one.road < 0 or two.road < 0 or not one.turn.is_empty() or not two.turn.is_empty(): continue
				if one.edge == two.edge and one.direction != two.direction and one.lane_mix > 0.9 and two.lane_mix > 0.9: continue
				smallest = minf(smallest, _world._traffic._car_gap(one.position, one.rotation, two, one))
	var moving := 0
	for car in cars: if car.speed > 5.0: moving += 1
	_check(smallest > 0.5, "No two bodies overlap in busy traffic with overtaking (smallest gap %.1f)" % smallest)
	_check(moving >= 4, "Traffic keeps moving (%d of 12 vehicles moving, %d overtakes)" % [moving, passes])
	_check(cars.all(func(car): return car.lane_mix == 1.0 or car.pass_phase > 0), "Every vehicle is in its own lane or visibly overtaking")


## A loop touching a straight road at a 0° tangent (the layout of seed 202612043): its
## first and last lanes run alongside the road's lanes, so cars driving towards each
## other there used to stop nose to nose. The trim of such an arm must grow beyond 40 px.
func _tangent_loop_junction_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 600), Vector2(1120, 600)]), _ring_road(Vector2(1000, 490), 110.0, 24)])
	_world._traffic.adopt_network()
	var arms := _junction_arms(Vector2(1000, 600))
	var tangent_trim: float = _world._traffic._trim(arms["east_0"], arms["node"])
	_check(tangent_trim > Main.RoadTraffic.JUNCTION_APPROACH + 1.0 and _world._traffic._trim(arms["east_1"], arms["node"]) > Main.RoadTraffic.JUNCTION_APPROACH + 1.0, "Tangent arms of a road and a loop keep a longer junction trim (%.0f px)" % tangent_trim)
	# A right-angled T junction keeps the usual trim exactly.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 600), Vector2(1120, 600)]), PackedVector2Array([Vector2(1000, 600), Vector2(1000, 380)])])
	_world._traffic.adopt_network()
	arms = _junction_arms(Vector2(1000, 600))
	_check(_world._traffic._trim(arms["north_1"], arms["node"]) == Main.RoadTraffic.JUNCTION_APPROACH, "A right-angled junction keeps the usual 40 px trim")
	# Cars on the straight road and on the loop, a bus turning back at the blind end.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 600), Vector2(1120, 600)]), _ring_road(Vector2(1000, 490), 110.0, 24)])
	_world._traffic.adopt_network()
	var ring_length: float = _world._roads.network.curves[1].get_baked_length()
	# Every car starts clear of the others and before its own waiting line.
	var cars: Array = [
		_spawn_road_car("bus", 855.0, 1, 1.0, 0),
		_spawn_road_car("car", 905.0, -1, 1.0, 0),
		_spawn_road_car("car", 90.0, 1, 1.0, 1),
		_spawn_road_car("car", 300.0, -1, 1.0, 1),
		_spawn_road_car("car", ring_length - 150.0, 1, 1.0, 1),
	]
	var last := {}
	var travelled := {}
	var passed := {}
	var longest_wait := 0.0
	for car in cars:
		last[car] = car.position
		travelled[car] = 0.0
		passed[car] = false
	for i in 60 * 60:
		_world._traffic.step(1.0 / 60.0)
		for car in cars:
			travelled[car] += car.position.distance_to(last[car])
			last[car] = car.position
			# Turns across the junction pass its centre at up to the usual trim away.
			passed[car] = passed[car] or car.position.distance_to(Vector2(1000, 600)) < Main.RoadTraffic.JUNCTION_APPROACH
			longest_wait = maxf(longest_wait, car.wait_seconds)
	var least_travelled := INF
	for car in cars: least_travelled = minf(least_travelled, travelled[car])
	# The old deadlock held a car still for the whole minute; a queue here clears within seconds.
	_check(longest_wait < 20.0, "No car waits long at a tangent junction (longest wait %.1f s)" % longest_wait)
	_check(least_travelled > 250.0, "Every car drives on past the tangent junction (least %.0f px in 60 s)" % least_travelled)
	_check(cars.all(func(car): return passed[car]), "Every car passes through the tangent junction")


## An L-shaped corner: a long street and a short blind arm meet at a right angle, so the
## corner has only two ports. A bus comes back out of the blind arm to turn onto the street,
## a car drives in along the street and a car goes down the arm to its dead end and back.
## The car waiting on the street stopped inside the bus's turn, and the bus waited for it
## while the car in the arm waited for the bus: all three froze for the whole run.
func _corner_dead_end_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(620, 600), Vector2(1100, 600)]), PackedVector2Array([Vector2(620, 600), Vector2(620, 690)])])
	_world._traffic.adopt_network()
	var corner := Vector2(620, 600)
	var cars: Array = [
		_spawn_road_car("bus", 80.0, -1, 1.0, 1),
		_spawn_road_car("car", 110.0, -1, 1.0, 0),
		_spawn_road_car("car", 63.0, 1, 1.0, 1),
	]
	var last := {}
	var travelled := {}
	for car in cars:
		last[car] = car.position
		travelled[car] = 0.0
	var longest_wait := 0.0
	var bus_on_street := false
	for i in 40 * 60:
		_world._traffic.step(1.0 / 60.0)
		for car in cars:
			travelled[car] += car.position.distance_to(last[car])
			last[car] = car.position
			longest_wait = maxf(longest_wait, car.wait_seconds)
		bus_on_street = bus_on_street or cars[0].position.x > corner.x + 60.0
	var least_travelled := INF
	for car in cars: least_travelled = minf(least_travelled, travelled[car])
	# The deadlock held all three still for the whole run; a clear corner lets each car move on.
	_check(longest_wait < 20.0, "No car waits long at an L-shaped corner with a blind arm (longest wait %.1f s)" % longest_wait)
	_check(least_travelled > 150.0, "Every car keeps moving at the L-shaped corner (least %.0f px in 40 s)" % least_travelled)
	_check(bus_on_street, "The bus turns out of the blind arm onto the street past the corner")


## A closed circle of `sides` straight pieces, starting and ending at its bottom point.
func _ring_road(center: Vector2, radius: float, sides: int) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in sides + 1:
		var angle := PI * 0.5 + TAU * i / sides
		ring.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return ring


## The junction at `point`: its node and the edge of each arm, keyed by compass side and road ("east_0").
func _junction_arms(point: Vector2) -> Dictionary:
	var network = _world._roads.network
	var found := {}
	for node in network.nodes.size():
		if network.nodes[node].position.distance_to(point) > 0.5: continue
		found["node"] = node
		var arms: Dictionary = _world._traffic._arms(node)
		for i in network.nodes[node].ports.size():
			var port: Dictionary = network.nodes[node].ports[i]
			var axis: Vector2 = arms.axes[i]
			var side := "east" if axis.x > 0.5 else "west" if axis.x < -0.5 else "south" if axis.y > 0.0 else "north"
			found["%s_%d" % [side, network.edges[port.edge].road]] = port.edge
	return found


## Runs the helpers' clock and the walking animations until the visit is over.
func _run_helpers(seconds := 40.0) -> void:
	for i in roundi(seconds / 0.5):
		_world._helpers._process(0.5)
		Support.advance_animations(self, 0.5)
		if _world._helpers._visits.is_empty(): break


func _station_helpers() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(550, 320)])
	var station = _world._station
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	var roof: Vector2 = station.to_global(Main.Station.BUILDING_CENTER)
	var badge: Vector2 = station.to_global(station.helper_badge())
	_check(not station.helper_hit(badge), "The helper badge is not there while the station is manual")
	_tap_world(roof)
	_check(station.automatic_departure and not station.helpers and station.helper_hit(badge), "With the automatic departure on the helper badge appears")
	_tap_world(badge)
	_check(station.helpers and station.automatic_departure, "Tapping the badge switches the helpers on")
	_tap_world(badge)
	_check(not station.helpers and station.automatic_departure, "Tapping it again switches them off")
	_tap_world(badge)
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.stations[0].helpers == true, "The helpers are saved with the station")
	var broken: Dictionary = data.duplicate(true)
	broken.stations[0].helpers = "yes"
	_check(not Main.WorldStore.validate(broken), "A save with a broken helpers value is refused")
	var old: Dictionary = data.duplicate(true)
	old.stations[0].erase("helpers")
	_check(Main.WorldStore.validate(old), "A save without the helpers value still loads")
	# The train comes in: the two people standing on the platform board two wagons.
	var people := station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(people.size() == 2 and train.cars.size() >= 3, "A new station has two people on the platform and the train has wagons")
	train.honk()
	_advance_to_stop(train)
	_check(train._waiting_station == station and _world._helpers._visits.size() == 1, "A train arriving at a station with helpers starts a visit")
	_run_helpers()
	var aboard := 0
	for i in range(1, train.cars.size()):
		if train.cars[i].load_item != null and train.cars[i].load_item.get_parent() == train.cars[i]: aboard += 1
	_check(aboard == 2 and station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty()).is_empty(), "The people on the platform board the empty wagons")
	_check(train._loading_holds == 0 and train.stopped, "The train is released again and still waits for its departure")
	# At the next stop they get off first and stay off for this visit.
	_world._helpers.arrive(train, station)
	_run_helpers()
	aboard = 0
	for i in range(1, train.cars.size()):
		if train.cars[i].load_item != null: aboard += 1
	var standing := station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty() and child.visible)
	_check(aboard == 0 and standing.size() == 2, "Passengers get off onto the platform and do not board the same train again")
	_check(train._loading_holds == 0, "The train is not held when everyone is off")
	# An animal on the platform boards too.
	var rabbit := Main.Cargo.new()
	rabbit.character_kind = "rabbit"
	station.add_child(rabbit)
	rabbit.place(station, Vector2(20, -52), false)
	_world._cargo.append(rabbit)
	_world._helpers.arrive(train, station)
	_run_helpers()
	_check(rabbit.get_parent() != station and rabbit.get_parent() in train.cars, "An animal on the platform boards a wagon as well")
	# A stop by hand ends the visit; helpers off means no visit at all.
	_world._helpers.arrive(train, station)
	train.set_stopped(true)
	_world._helpers._process(0.5)
	_check(_world._helpers._visits.is_empty(), "Stopping the train by hand cancels the helpers' visit")
	station.helpers = false
	_world._helpers.arrive(train, station)
	_check(_world._helpers._visits.is_empty(), "A station with the helpers off starts no visit")
	_check(train._loading_holds == 0, "The train is never left on hold")


func _waiting_wave() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(700, 320)])
	var station = _world._station
	_tool(Action.TRAIN)
	_stroke([Vector2(250, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	var people := station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(not people.is_empty(), "A new station has someone waiting on the platform")
	var figure = people[0]
	var invitations = _world._invitations
	_world.set_simulation_paused(false)
	train.set_stopped(false)
	train.cars[0].global_position = figure.global_position + Vector2(-200, 0)
	invitations._quiet = 0.0
	_check(invitations._waiting_figure() in people, "A figure on the platform is found when a train comes by")
	invitations._quiet = 100.0
	invitations._process(1.0)
	var waving := people.filter(func(person): return person.wave_left > 0.0)
	if not waving.is_empty(): figure = waving[0]
	_check(figure.wave_left > 0.0 and invitations._quiet == 0.0, "A person waves at the approaching train")
	_check(figure.hop_height() >= 0.0 and figure.react_transform() != Transform2D.IDENTITY, "The wave moves the figure in 2D and 3D")
	invitations._process(1.0)
	_check(invitations._quiet < 3.0, "Right after a wave the world stays quiet for a longer while")
	for i in 6: figure._process(0.5)
	_check(figure.wave_left == 0.0 and figure.hop_height() == 0.0, "The wave ends by itself")
	# A rabbit on the ground and an empty wagon standing by answer as well.
	var rabbit := Main.Cargo.new()
	rabbit.character_kind = "rabbit"
	_world._cargo_layer.add_child(rabbit)
	rabbit.global_position = figure.global_position + Vector2(0, -120)
	_world._cargo.append(rabbit)
	_world.set_simulation_paused(true)
	invitations._quiet = 100.0
	invitations._process(1.0)
	_check(figure.wave_left == 0.0 and rabbit.wave_left == 0.0, "Nobody waves while the game is paused")
	_world.set_simulation_paused(false)
	invitations._quiet = 100.0
	var wavers := {}
	for i in 30:
		var thing = invitations._waiting_figure()
		if thing != null: wavers[thing] = true
	_check(wavers.has(rabbit), "A rabbit standing in the open can lift its head for a train")
	var other = _world._trains[0]
	var wagon = other.cars[1]
	_check(wagon.load_item == null and not wagon.wave() == false, "An empty wagon starts to sway")
	for i in 10: wagon._process(0.5)
	_check(wagon.sway_left == 0.0, "The sway of the wagon ends by itself")
	_world.set_simulation_paused(false)
	train.set_stopped(true)
	invitations._process(1.0)
	_check(figure.wave_left == 0.0, "Nobody waves at a stopped train")


func _station_trips() -> void:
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
	var train = _world._trains[0]
	train.set_process(false)
	_world._refresh_wishes()
	_check(first.flag >= 0 and second.flag >= 0 and first.flag != second.flag, "Every station gets its own pennant colour")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.stations[0].flag == first.flag, "The pennant colour is saved with the station")
	var old: Dictionary = data.duplicate(true)
	old.stations[0].erase("flag")
	_check(Main.WorldStore.validate(old), "A save without a pennant colour still loads")
	var people := first.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	var traveller = people[0]
	_check(traveller.wish == "trip%d" % second.flag and traveller.trip_to == second, "A figure on a platform wishes to ride to the other station")
	_check(people.all(func(person): return person.wish == "trip%d" % second.flag), "Everyone on the platform has that wish")
	# The train stops at the first station: the figures board without any helpers.
	_check(not first.helpers, "The helpers are off")
	train.honk()
	_advance_to_stop(train)
	_check(train._waiting_station == first and _world._helpers._visits.size() == 1, "A train stopping where somebody wishes to ride starts a visit even without helpers")
	_run_helpers()
	var aboard: Array = []
	for i in range(1, train.cars.size()):
		if train.cars[i].load_item != null: aboard.append(train.cars[i].load_item)
	_check(aboard.size() == 2 and aboard.all(func(item): return item.trip_to == second), "The wishing figures board and remember their goal")
	_check(train._loading_holds == 0, "The train is not left on hold")
	var boarded := Main.WorldStore.capture(_world)
	_check(boarded.cargo.filter(func(record): return record.get("trip", -1) == 1).size() == 2, "The goals of the passengers are saved")
	# At the goal they get off; at a station that is not the goal they stay aboard.
	train._waiting_station = first
	_world._helpers.arrive(train, first)
	_check(_world._helpers._visits.is_empty() or aboard.all(func(item): return item.get_parent() in train.cars), "Passengers stay aboard at a station that is not their goal")
	_world._helpers._visits.clear()
	train.set_stopped(true)
	train._waiting_station = second
	_world._helpers.arrive(train, second)
	_run_helpers()
	_check(aboard.all(func(item): return item.get_parent() == second and item.trip_to == null), "At the goal the passengers get off onto the platform")
	_check(train._loading_holds == 0, "The train is released at the goal")
	_check(aboard.all(func(item): return item.arrived), "Whoever got off at the goal has arrived")
	_world._refresh_wishes()
	# With nowhere to play it rests; it does not wish to ride straight back.
	_check(aboard.all(func(item): return item.wish == ""), "A figure that arrived with nowhere to play rests instead of riding back")
	# With a playground in the world the arrived figures wish to play there.
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(600, 600)])
	_world._refresh_wishes()
	_check(aboard.all(func(item): return item.wish == "playground"), "A figure that has arrived wishes for the playground, to be carried there")
	# A full playground is not wished for after arrival either.
	var arrival_park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var fillers: Array = []
	for slot in arrival_park.Art.SLOTS:
		var filler := Main.Cargo.new()
		filler.character_kind = "person"
		filler.person_color = Main.TRAIN_COLORS[_world._cargo.size() % Main.TRAIN_COLORS.size()]
		_world._cargo_layer.add_child(filler)
		_world._cargo.append(filler)
		arrival_park.attach(filler, slot)
		fillers.append(filler)
	_world._refresh_wishes()
	_check(aboard.all(func(item): return item.wish == ""), "A full playground is not wished for after arrival")
	var bench_filler = fillers.filter(func(filler): return filler.play_slot == "bench")[0]
	bench_filler.place(_world._cargo_layer, Vector2(200, 700), false)
	_world._refresh_wishes()
	_check(aboard.all(func(item): return item.wish == "playground"), "A freed place brings the arrived figure's wish back")
	for filler in fillers:
		filler.visible = false
		_world._cargo.erase(filler)
		filler.queue_free()
	var saved := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(saved), "A world with trip goals is still valid")
	var again: Dictionary = saved.duplicate(true)
	again.cargo[0].trip = "x"
	_check(not Main.WorldStore.validate(again), "A broken trip goal is refused")

	# A full platform still lets the passenger off: it stands where there is room.
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(450, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(880, 320)])
	var home_station = _world._stations[0]
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	var arriving = _world._trains[0]
	var rider := Main.Cargo.new()
	rider.character_kind = "person"
	arriving.cars[1].add_child(rider)
	arriving.cars[1].load_item = rider
	rider.place(arriving.cars[1], Vector2.ZERO, false)
	rider.trip_to = home_station
	_world._cargo.append(rider)
	# Every place on the platform is taken.
	for i in 4:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		home_station.add_child(person)
		person.place(home_station, home_station.helper_spots()[i + 2], false)
		_world._cargo.append(person)
	arriving.honk()
	_advance_to_stop(arriving)
	_run_helpers()
	_check(rider.get_parent() == home_station and rider.arrived, "A passenger gets off even when the platform is full")


func _bus_trips() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(450, 410)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(850, 410)])
	var stops: Array = _world._features.filter(func(feature): return feature.kind == "bus_stop")
	if stops.size() != 2:
		_check(false, "Two bus stops stand by the road")
		return
	_tool(Action.BUS)
	_mouse(true, _screen(Vector2(300, 363)))
	_mouse(false, _screen(Vector2(300, 363)))
	var bus = _world._cars[0]
	_world._refresh_wishes()
	_check(stops[0].flag >= 0 and stops[1].flag >= 0 and stops[0].flag != stops[1].flag, "Bus stops get their own pennant colours")
	var waiting: Array = stops[0].get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(waiting.size() == 2 and waiting.all(func(person): return person.wish == "bus%d" % stops[1].flag and person.trip_to == stops[1]), "People at a bus stop wish to ride to the other stop")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.features.filter(func(record): return record.get("flag", -1) >= 0).size() == 2, "The stop pennants are saved")
	var history := Main.HistoryState.capture(_world)
	_check(history.cargo.any(func(record): return record.node in waiting and record.trip == -1 and record.trip_stop >= 0), "Undo captures a passenger's bus destination without looking it up as a railway station")
	for i in 1200:
		_world._traffic.step(1.0 / 60)
		if bus.waiting_stop == stops[0]: break
	_check(bus.waiting_stop == stops[0] and _world._helpers._visits.size() == 1, "A bus stopping where somebody wishes to ride starts a visit")
	_run_helpers()
	_check(bus.seats.all(func(seat): return seat.load_item != null and seat.load_item.trip_to == stops[1]), "The waiting people board the bus and remember their goal")
	_check(bus.loading_holds == 0, "The bus is not left on hold")
	for i in 3000:
		_world._traffic.step(1.0 / 60)
		_world._helpers._process(1.0 / 60)
		if bus.waiting_stop == stops[1]: break
	_check(bus.waiting_stop == stops[1], "The bus drives on to the second stop")
	_run_helpers()
	var got_off: bool = waiting.all(func(person): return person.get_parent() == stops[1] and person.arrived and person.trip_to == null)
	_check(got_off, "At the goal the passengers get off onto the platform")
	_check(bus.loading_holds == 0, "The bus is released at the goal")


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
	_world._walkways.paths.append(PackedVector2Array([from + Vector2(-20, 0), Vector2(from.x + 200, from.y), Vector2(spot.point.x - 150, spot.point.y), spot.point + Vector2(20, 0)]))
	_world._walkways.refresh()
	_walk_clock(walks, 1.0)
	_check(not person.is_moving() and person.play_slot.is_empty(), "The figure waits a little before it sets off")
	_walk_clock(walks, 4.0)
	_check(person.is_moving() or not person.play_slot.is_empty(), "With a footpath to the playground the figure sets off by itself")
	for i in 40:
		Support.advance_animations(self, 0.5)
		if not person.play_slot.is_empty(): break
	_check(person.get_parent() == park and not person.play_slot.is_empty(), "It walks along the footpath and starts playing")
	_world._undo_last_track()
	_check(person.get_parent() != park or person.play_slot.is_empty(), "Undo takes the arrival back")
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
	_check(walks._approach_clear(inside_garden + Vector2(-200, 0), inside_garden, person, gardens[0]), "A longer approach can end inside its own destination garden")
	_check(not walks._approach_clear(inside_garden + Vector2(-200, 0), inside_garden, person), "The same garden blocks a walk to another destination")
	var goals: Array = walks._goals(person)
	_check(goals.size() > 4 and goals[3].feature == gardens[0].get_instance_id(), "The nearer garden has at least four places")
	var distant: Dictionary = goals.filter(func(entry): return entry.feature == gardens[1].get_instance_id())[0]
	_world._walkways.paths.append(PackedVector2Array([person.global_position, Vector2(200, 650), Vector2(1040, 650), distant.point]))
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
	spot = _world.play_spots(person).filter(func(entry): return entry.feature == park.get_instance_id() and entry.free)[0]
	_world._walkways.paths.append(PackedVector2Array([Vector2(220, 330), Vector2(310, 330)]))
	_world._walkways.paths.append(PackedVector2Array([Vector2(200, 500), Vector2(800, 500), spot.point]))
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
	var bench: Dictionary = _world.play_spots(person).filter(func(entry): return entry.feature == park.get_instance_id() and entry.slot == "bench" and entry.free)[0]
	_world._walkways.paths.append(PackedVector2Array([door + Vector2(0, 40), Vector2(600, 340), bench.point + Vector2(-40, 0), bench.point]))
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
	_world._walkways.paths.append(PackedVector2Array([person.global_position, Vector2(600, 320), door + Vector2(0, 40), door]))
	_world._walkways.refresh()
	_check(walks.start(person) and person.wish == "house", "With a footpath home the playing figure sets off for its house")
	for i in 120:
		Support.advance_animations(self, 0.5)
		if person.inside(): break
	_check(person.inside() and person.get_parent() == house, "The figure walks home from the playground and goes inside")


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
	var spot: Dictionary = _world.play_spots(person).filter(func(entry): return entry.feature == park.get_instance_id() and entry.slot != "door" and entry.free)[0]
	_world._walkways.paths.append(PackedVector2Array([start + Vector2(-20, 0), Vector2(start.x + 200, start.y), Vector2(spot.point.x - 150, spot.point.y), spot.point + Vector2(20, 0)]))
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


func _walk_clock(walks, seconds: float) -> void:
	for i in roundi(seconds / 0.5): walks._process(0.5)


func _terminal_trips() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(120, 360), Vector2(700, 360)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(330, 410)])
	_tool(Action.BUS_TERMINAL)
	_stroke([Vector2(700, 360)])
	var stop = _world._features.filter(func(feature): return feature.kind == "bus_stop")[0]
	var terminal = _world._features.filter(func(feature): return feature.kind == "bus_terminal")[0]
	_tool(Action.BUS)
	_stroke([Vector2(170, 373)])
	var bus = _world._cars[0]
	_world._refresh_wishes()
	_check(stop.flag >= 0 and terminal.flag >= 0 and stop.flag != terminal.flag, "The terminal has its own pennant colour too")
	var waiting: Array = stop.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(waiting.size() == 2 and waiting.all(func(person): return person.trip_to == terminal and person.wish == "bus%d" % terminal.flag), "People at the stop wish to ride to the terminal")
	var data := Main.WorldStore.capture(_world)
	_check(data.features.filter(func(record): return record.get("flag", -1) >= 0).size() == 2, "Both pennant colours are saved")
	for i in 3000:
		_world._traffic.step(1.0 / 60)
		if bus.waiting_stop == stop: break
	_run_helpers()
	_check(bus.seats.all(func(seat): return seat.load_item != null and seat.load_item.trip_to == terminal), "The waiting people board the bus")
	for i in 4000:
		_world._traffic.step(1.0 / 60)
		_world._helpers._process(1.0 / 60)
		if bus.waiting_stop == terminal: break
	_check(bus.waiting_stop == terminal and _world._helpers._visits.size() == 1, "A bus at the terminal starts a visit")
	var terminal_people: Array = terminal.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty() and child not in waiting)
	_run_helpers()
	_check(waiting.all(func(person): return person.get_parent() == terminal and person.arrived), "At the terminal the passengers get off")
	_check(bus.loading_holds == 0, "The bus is released at the terminal")
	_check(terminal_people.all(func(person): return is_instance_valid(person)), "The people of the terminal stay valid")


func _auto_parking() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	seed(7)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250), Vector2(1100, 600), Vector2(150, 600), Vector2(150, 250)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.PARKING, true)
	_stroke([Vector2(600, 340)])
	var lots: Array = _world._features.filter(func(feature): return feature.kind == "parking")
	if lots.size() != 1:
		_check(false, "A parking lot stands beside the road")
		return
	var lot = lots[0]
	_tool(Action.CAR)
	_stroke([Vector2(300, 263)])
	var car = _world._cars[0]
	var parked_at := -1.0
	var left_at := -1.0
	var saw_drive := false
	var smallest := INF
	for i in 60 * 400:
		_world._traffic.step(1.0 / 60.0)
		_world._parking._process(1.0 / 60.0)
		if car.parked_lot != null and parked_at < 0.0 and not _world._parking._stays.is_empty(): parked_at = i / 60.0
		if car.parked_lot != null and car.road < 0 and not _world._parking._drives.is_empty(): saw_drive = true
		if parked_at >= 0.0 and car.parked_lot == null and car.road >= 0:
			left_at = i / 60.0
			break
	_check(parked_at >= 0.0 and saw_drive, "A passing car turns into the parking lot by itself (after %.0f s)" % parked_at)
	_check(left_at > parked_at + 9.0, "It stays a while and then pulls out (left after %.0f s)" % left_at)
	_check(car.road >= 0 and car.parked_lot == null and not car.auto_parked and not car.stopped, "Back on the road it drives on")
	_check(not lot.occupied(), "A car that parked itself does not keep the lot from being moved")
	# A car that parked by itself is saved as parked and leaves again after loading.
	for i in 60 * 400:
		_world._traffic.step(1.0 / 60.0)
		_world._parking._process(1.0 / 60.0)
		if car.parked_lot != null and car.road < 0 and _world._parking._drives.is_empty(): break
	var data := Main.WorldStore.capture(_world)
	var records: Array = data.cars.filter(func(record): return record.has("parked"))
	_check(not records.is_empty() and records[0].parked.auto == true and Main.WorldStore.validate(data), "A car parked by itself is saved as such")
	Main.WorldStore.restore(_world, data)
	var again = _world._cars[0]
	_check(again.auto_parked and again.parked_lot != null and _world._parking._stays.has(again), "After loading it sits on its stall and will leave again")
	# A hand wins: carrying it away cancels the plan.
	_world._parking._stays[again] = 0.0
	_world._dragged_car = again
	_world._parking._tidy()
	_world._dragged_car = null
	_check(not _world._parking._stays.has(again), "A car taken by hand drops out of the parking plans")



## A car backing out of a lot that sees a vehicle coming returns to its stall and
## tries again later instead of ending up right in front of it.
func _parking_backout_yields() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.PARKING, true)
	_stroke([Vector2(600, 340)])
	var lots: Array = _world._features.filter(func(feature): return feature.kind == "parking")
	if lots.size() != 1:
		_check(false, "A parking lot stands beside the road for backing out")
		return
	var lot = lots[0]
	var entry: Dictionary = _world._parking.entry_of(lot)
	var car := _spawn_road_car("car", entry.offset - entry.direction * 150.0, entry.direction)
	car.direction = entry.direction
	_world._parking._start_in(car, lot, 0)
	for i in 60 * 10:
		if _world._parking._drives.is_empty(): break
		_world._parking._move(1.0 / 60.0)
	_world._parking._stays[car] = 0.0
	_world._parking._leave(0.1)
	_check(_world._parking._drives.size() == 1 and not _world._parking._drives[0].forward, "A parked car starts backing out onto a free lane")
	_world._parking._move(0.2)
	var coming := _spawn_road_car("bus", entry.offset + entry.direction * 42.0, entry.direction)
	coming.stopped = true
	for i in 300: _world._parking._move(1.0 / 60.0)
	_check(car.parked_lot == lot and car.road < 0 and _world._parking._drives.is_empty() and _world._parking._stays.get(car, INF) <= _world._parking.RETRY_MAX,
		"A bus 42 units ahead during backing out sends the car back onto its stall")
	coming.stopped = false
	var left := false
	for i in 60 * 20:
		_world._traffic.step(1.0 / 60.0)
		_world._parking._process(1.0 / 60.0)
		if car.parked_lot == null and car.road >= 0:
			left = true
			break
	_check(left and _world._traffic._car_gap(car.position, car.rotation, coming, car) >= _world._traffic.TURN_GAP, "Once the lane is free the car pulls out with room to spare")


## A car that ended up closer than physical clearance in front of a waiting bus
## (an old save) drives away; the bus does not close in until the gap is restored.
func _pulled_out_close_ahead() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	var bus := _spawn_road_car("bus", 260.0, 1)
	var car := _spawn_road_car("car", 260.0 + 21.0 + 8.0 + 12.0, 1)
	bus.stopped = false
	bus.speed = 30.0
	var car_offset: float = car.offset
	var bus_offset: float = bus.offset
	var start_gap: float = _world._traffic._car_gap(car.position, car.rotation, bus, car)
	var close: Vector2 = bus.position + Vector2.from_angle(bus.rotation) * 0.5
	_check(not _world._traffic.clear_pose(bus, close, bus.rotation, bus.position, bus.rotation, false, true), "A bus cannot close an already unsafe gap")
	var saved: Vector2 = car.position
	car.position = bus.position
	var drop: Dictionary = _world._traffic.place(saved, 8.0, car)
	_check(drop.is_empty(), "A dragged car cannot be dropped too close to a bus even if its preview overlaps")
	car.position = saved
	var start: Vector2 = car.position
	var bus_start: Vector2 = bus.position
	var smallest := start_gap
	for i in 120:
		_world._traffic.step(1.0 / 60.0)
		smallest = minf(smallest, _world._traffic._car_gap(car.position, car.rotation, bus, car))
	_check(start_gap < _world._traffic.TURN_GAP and car.position.distance_to(start) > 40.0, "A car pressed against the bus behind it drives away (gap was %.1f)" % start_gap)
	_check(smallest >= start_gap - 0.001, "The bus behind never closes in on the car while it pulls away")
	_check(bus.position.distance_to(bus_start) > 1.0, "The bus follows once the gap opens")
	car.position = start
	bus.position = bus_start
	for i in 10: _spawn_road_car("car", 500.0 + i * 35.0, 1)
	car.position = start
	bus.position = bus_start
	_world._traffic._build_spacing_grid()
	_check(_world._traffic._using_spacing_grid, "Spacing grid is active with twelve vehicles")
	var ahead: Vector2 = car.position + Vector2.from_angle(car.rotation)
	var towards: Vector2 = bus.position + Vector2.from_angle(bus.rotation)
	_check(_world._traffic.clear_pose(car, ahead, car.rotation, car.position, car.rotation, false, true), "Grid allows an unsafe gap to grow during driving")
	_check(not _world._traffic.clear_pose(bus, towards, bus.rotation, bus.position, bus.rotation, false, true), "Grid rejects a shrinking unsafe gap")
	var saved_position: Vector2 = car.position
	car.position = bus.position
	_check(_world._traffic.place(saved_position, 8.0, car).is_empty(), "Grid rejects a dragged car dropped too close")
	car.position = saved_position
	_world._traffic._clear_spacing_grid()
	car.offset = car_offset
	bus.offset = bus_offset
	_world._traffic._bind(car)
	_world._traffic._bind(bus)
	car.pose()
	bus.pose()
	car.speed = 0.0
	bus.speed = 30.0
	var grid_start: Vector2 = car.position
	var grid_gap: float = _world._traffic._car_gap(car.position, car.rotation, bus, car)
	var grid_smallest := grid_gap
	for i in 120:
		_world._traffic.step(1.0 / 60.0)
		grid_smallest = minf(grid_smallest, _world._traffic._car_gap(car.position, car.rotation, bus, car))
	_check(car.position.distance_to(grid_start) > 40.0 and grid_smallest >= grid_gap - 0.001, "With twelve vehicles the car escapes and the bus does not close the unsafe gap")


## A road car that a road erase left off the road (road < 0, no parking lot) is no obstacle for the cars
## still driving: they drive past it in the list and in the grid mode. A car parked in or leaving a lot
## (parked_lot set) still holds back the traffic behind it.
func _detached_cars_are_not_obstacles() -> void:
	for grid in [false, true]:
		for parked in [false, true]:
			var mode := "grid" if grid else "list"
			await _fresh()
			_world._traffic.set_process(false)
			_world._parking.set_process(false)
			_tool(Action.ROAD)
			_stroke([Vector2(150, 250), Vector2(1100, 250)])
			var driver := _spawn_road_car("car", 300.0, 1)
			var left := _spawn_road_car("car", 420.0, 1)
			driver.speed = 30.0
			var lot := Node2D.new()
			left.road = -1
			left.edge = -1
			left.turn = {}
			left.stopped = true
			left.speed = 0.0
			if parked: left.parked_lot = lot
			if grid: _world._traffic._build_spacing_grid()
			else: _world._traffic._clear_spacing_grid()
			var furthest: float = driver.offset
			for i in 360:
				_world._traffic.step(1.0 / 60.0)
				furthest = maxf(furthest, driver.offset)
			if parked:
				_check(furthest < 420.0 - 2.0, "%s: a car parked or leaving a lot still holds back the traffic behind it (furthest %.1f)" % [mode, furthest])
			else:
				_check(furthest > 420.0 + 40.0 and driver.wait_seconds < 1.0, "%s: a car drives past a road car that a road erase left off the road (furthest %.1f)" % [mode, furthest])
			left.parked_lot = null
			lot.free()


func _turn_separating_then_closing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	var car := _spawn_road_car("car", 300.0, 1)
	var other := _spawn_road_car("bus", 500.0, 1)
	other.stopped = true
	var origin: Vector2 = car.position
	var plan := {"points": PackedVector2Array([origin + Vector2(5, 0), origin + Vector2(40, 0), origin + Vector2(70, 10), origin + Vector2(0, 10)])}
	var curve = car.curve_from(plan.points)
	var length: float = curve.get_baked_length()
	var steps := ceili(length / 4.0)
	var found := false
	for x in range(-40, 81, 4):
		if found: break
		for y in range(-40, 101, 4):
			other.position = origin + Vector2(x, y)
			other.rotation = 0.0
			var initial: float = _world._traffic._car_gap(origin, car.rotation, other, car)
			if initial >= _world._traffic.TURN_GAP: continue
			var before := initial
			var all_above := true
			var closes := false
			for i in steps + 1:
				var pose: Transform2D = curve.sample_baked_with_rotation(length * i / steps)
				var gap: float = _world._traffic._car_gap(pose.origin, pose.get_rotation(), other, car)
				if gap <= initial + 0.0001: all_above = false
				if gap < _world._traffic.TURN_GAP and gap <= before + 0.0001: closes = true
				before = gap
			if all_above and closes:
				found = true
				break
	_check(found, "Turn fixture grows then shrinks an unsafe gap while staying above the initial gap")
	if found: _check(not _world._traffic._maneuver_clear(car, plan), "Turn planning rejects a closing step that driving would refuse")


func _turn_safe_clearance() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	var car := _spawn_road_car("car", 300.0, 1)
	var other := _spawn_road_car("bus", 500.0, 1)
	other.stopped = true
	var origin: Vector2 = car.position
	var plan := {"points": PackedVector2Array([origin + Vector2(5, 0), origin + Vector2(40, 0), origin + Vector2(70, 10), origin + Vector2(0, 10)])}
	var curve = car.curve_from(plan.points)
	var length: float = curve.get_baked_length()
	var steps := ceili(length / 4.0)
	other.position = origin + Vector2(-48, 4)
	other.rotation = 0.0
	var initial: float = _world._traffic._car_gap(origin, car.rotation, other, car)
	var before := initial
	var safe := true
	var closes := false
	var driving_clear := true
	var previous: Vector2 = car.position
	var previous_angle: float = car.rotation
	car.turn = {"distance": 0.0}
	for i in steps + 1:
		var pose: Transform2D = curve.sample_baked_with_rotation(length * i / steps)
		var gap: float = _world._traffic._car_gap(pose.origin, pose.get_rotation(), other, car)
		if not _world._traffic.clear_pose(car, pose.origin, pose.get_rotation(), previous, previous_angle, false, true): driving_clear = false
		previous = pose.origin
		previous_angle = pose.get_rotation()
		if gap < _world._traffic.TURN_GAP or (gap < _world._traffic.TURN_GAP + 1 and gap < initial - 0.0001): safe = false
		if gap >= _world._traffic.TURN_GAP and gap < _world._traffic.TURN_GAP + 1 and gap < before - 0.0001: closes = true
		before = gap
	car.turn = {}
	_check(initial >= 19.0 and initial < 20.0 and safe and closes and driving_clear, "Turn stays driveable while its gap decreases in the 19 to 20 band")
	_check(_world._traffic._maneuver_clear(car, plan), "Turn planning accepts a safe decrease above physical clearance")


func _fuel_station() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._parking.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1100, 250)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.FUEL, true)
	_stroke([Vector2(600, 600)])
	_check(_world._features.filter(func(feature): return feature.kind == "fuel").is_empty(), "A filling station far from any road is not placed")
	_stroke([Vector2(600, 285)])
	var stations: Array = _world._features.filter(func(feature): return feature.kind == "fuel")
	if stations.size() != 1:
		_check(false, "A filling station stands beside the road")
		return
	var station = stations[0]
	var entry: Dictionary = _world._parking.entry_of(station)
	_check(not entry.is_empty() and station.global_position.distance_to(entry.position) > 30.0 and station.global_position.distance_to(entry.position) < 40.0, "It stands beside the nearest lane")
	_check(absf(angle_difference(station.rotation, entry.rotation)) < 0.05, "Its bays face the way that lane drives")
	var road_edge: float = Main.Roads.Art.SHOULDER * 0.5 - station.RoadNetwork.LANE_OFFSET - station.SIDE
	var heading: float = station.rotation
	for turn in [0.0, PI * 0.25, PI * 0.5, PI]:
		station.rotation = heading + turn
		var projected_edge: float = station.map_canopy().position.y + minf(0.0, station._up(station.CANOPY_HEIGHT + station.CANOPY_THICKNESS).y)
		_check(projected_edge > road_edge, "The map canopy clears the road shoulder at heading %.2f" % station.rotation)
	station.rotation = heading
	for slot in station.STALL_COUNT:
		_tap_world(station.to_global(station.pump_base(slot) + station._up(station.PUMP_HEIGHT * 0.5)), true)
		_check(station._reacting_pump == slot, "Tapping pump %d starts its own hose animation (active: %d)" % [slot, station._reacting_pump])
	Support.settle_animations(self)
	_check(station._reacting_pump == -1, "The pump and attendant return to rest")
	# The far bay is used first, the near one only behind a car in the far bay.
	var park = _world._parking
	_check(park._free_stall(station) == 0, "A car first drives to the far bay")
	_tool(Action.CAR)
	_stroke([Vector2(300, 263)])
	_tool(Action.CAR)
	_stroke([Vector2(420, 263)])
	var first = _world._cars[0]
	var second = _world._cars[1]
	_world._parking._start_in(first, station, 0)
	_check(park._free_stall(station) == 1, "The next car goes to the near bay")
	_world._parking._start_in(second, station, 1)
	_check(park._free_stall(station) == -1, "With both bays taken nobody drives in")
	for i in 60 * 20: park._move(1.0 / 60.0)
	_check(first.global_position.distance_to(station.stall_pose(0).position) < 1.0 and second.global_position.distance_to(station.stall_pose(1).position) < 1.0, "Both cars stand in their bays")
	_check(park._stays.has(first) and park._stays.has(second) and park._stays[first] >= park.FUEL_STAY_MIN - 0.01 and park._stays[first] <= park.FUEL_STAY_MAX + 0.01, "A stop at a pump is short")
	var exposed_pump: Vector2 = station.to_global(station.pump_base(0) + station._up(2.0))
	_tap_world(exposed_pump, true)
	_check(station._reacting_pump == 0, "Touching the visible part of a pump beside a car animates the hose")
	Support.settle_animations(self)
	_tap_world(first.global_position, true)
	_check(station._reacting_pump == -1 and park._stays.has(first), "Touching the car keeps its own tap and planned departure")
	_check(not _world._toolbar._play_notice.visible, "A car that will leave itself gives no instruction to carry it back")
	_check(not station.occupied(), "Cars that stopped by themselves do not keep the station from being moved")
	# The car in the near bay waits for the one in front of it.
	park._stays[second] = 0.0
	park._leave(0.5)
	_check(park._stays.has(second) and park._drives.is_empty(), "The near car waits while the far bay is taken")
	# The far car drives on along the lane, ahead of the station.
	park._stays[first] = 0.0
	park._leave(0.5)
	_check(park._drives.size() == 1 and park._drives[0].get("leave", false), "The far car pulls out")
	for i in 60 * 12: park._move(1.0 / 60.0)
	_check(first.parked_lot == null and first.road >= 0 and first.direction == entry.direction and (first.offset - entry.offset) * entry.direction > 20.0, "It drives on ahead of the station the same way")
	# Saved and loaded: the station and the car in it.
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.features.any(func(record): return record.kind == "fuel"), "A world with a filling station is saved and valid")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	var loaded: Array = _world._features.filter(func(feature): return feature.kind == "fuel")
	_check(loaded.size() == 1 and loaded[0].has_method("stall_pose"), "The station comes back after loading")
	var stalled: Array = _world._cars.filter(func(car): return car.parked_lot != null)
	_check(stalled.size() == 1 and stalled[0].auto_parked and _world._parking._stays.has(stalled[0]), "A car at a pump is back in its bay and will drive on")
	# Carried by hand: a car can be put to a pump and stays there.
	var spare = _world._cars.filter(func(car): return car.parked_lot == null)
	if not spare.is_empty():
		var pose: Dictionary = _world._stall_for(loaded[0].stall_pose(0).position, spare[0])
		_check(not pose.is_empty() and pose.lot == loaded[0], "A carried car is offered the bay of the station")
	# The old preview and the tool menu know the new kind.
	_check(Main.Toolbar.FEATURE_ACTIONS.get(Action.FUEL) == "fuel" and (Main.Toolbar.group_of(Action.FUEL) == Action.ROADS), "The road menu offers the filling station")
	await _fresh()
	_tool(Action.TRACK)
	_stroke([Vector2(530, 150), Vector2(530, 530)])
	_stroke([Vector2(720, 327), Vector2(1080, 327)])
	_tool(Action.ROAD)
	_stroke([Vector2(150, 250), Vector2(1130, 250)])
	_check(_world._roads.crossings.size() == 1, "The road crosses the first track")
	for at in [Vector2(415, 285), Vector2(655, 218), Vector2(875, 288)]:
		_tool(Action.FUEL)
		_stroke([at])
	_check(_world._features.all(func(feature): return feature.kind != "fuel"), "A crossing in the driveway and a parallel track under the station block placement")
	_tool(Action.FUEL)
	_stroke([Vector2(875, 218)])
	_check(_world._features.any(func(feature): return feature.kind == "fuel"), "The opposite roadside is available once the station clears the crossing")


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
	var spot: Vector2 = second.to_global(_world._helpers._free_spot(second))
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
	var place: Vector2 = hub.to_global(_world._helpers._free_spot(hub))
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
	var garden_slot: String = garden.Art.SLOTS.keys()[0] if garden.Art.SLOTS is Dictionary else garden.Art.SLOTS[0]
	var garden_pt: Vector2 = garden.to_global(garden.Art.project(garden.Art.slot_pose(garden_slot)))
	_world._walkways.paths.append(PackedVector2Array([house.door_global() + Vector2(0, 30), Vector2(310, 520), stop0_pt + Vector2(0, 10)]))
	_world._walkways.paths.append(PackedVector2Array([stop1_pt + Vector2(0, 10), Vector2(970, 520), garden_pt]))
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
	var park_slot: String = m_park.Art.SLOTS.keys()[0] if m_park.Art.SLOTS is Dictionary else m_park.Art.SLOTS[0]
	var park_pt: Vector2 = m_park.to_global(m_park.Art.project(m_park.slot_pose(park_slot)))
	# Three islands: (house + bus stop 0), (bus stop 1 + train station 0), (train station 1 + playground).
	_world._walkways.paths.append(PackedVector2Array([m_house.door_global() + Vector2(0, 30), s0_pt + Vector2(0, 10)]))
	_world._walkways.paths.append(PackedVector2Array([s1_pt + Vector2(0, 10), st0_pt + Vector2(0, 10)]))
	_world._walkways.paths.append(PackedVector2Array([st1_pt + Vector2(0, 10), park_pt]))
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
	_world._undo_last_track()
	_check(crate in _world._cargo and crate.get_parent() == station and crate.visible, "Undo brings the crate of apples back to the platform")
	_check(_world._cargo.size() >= 1, "Undo still works after a crate was taken")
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
	_world._walkways.paths.append(PackedVector2Array([end, Vector2(end.x + 30, (end.y + gate.y) * 0.5), gate + Vector2(0, 20), gate]))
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
		_world._walkways.replace([PackedVector2Array([approach, gate])])
		_check(walks.start(person), "A figure on a platform can reach a nearby footpath across open ground")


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
	_stroke([door + Vector2(12, 10), door + Vector2(100, 120), gate + Vector2(-14, -9)])
	var path: PackedVector2Array = _world._walkways.paths[0]
	_check(path[0].distance_to(door) < 1.5 and path[path.size() - 1].distance_to(gate) < 1.5, "The footpath begins at the door and ends at the gate")
	_world._process(0.0)
	_world._walk_anchor_clock = 1.0
	_world._process(0.0)
	_check(_world._walkways.anchors.any(func(point: Vector2) -> bool: return point.distance_to(gate) < 1.5), "The end of a footpath is an anchor for the next one")
	# A new stroke may also end on the course of an older one, not only on its ends.
	var course: Vector2 = path[path.size() / 2]
	var course_side: Vector2 = (path[path.size() / 2 + 1] - path[path.size() / 2 - 1]).normalized().orthogonal()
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
	_world._walkways.replace([PackedVector2Array([Vector2(300, 400), Vector2(900, 400)])])
	var walks = _world._walks
	walks.set_process(false)
	_check(walks.start(person), "The figure sets off across the dry footpath")
	var new_lake := PackedVector2Array([Vector2(560, 350), Vector2(680, 350), Vector2(680, 450), Vector2(560, 450)])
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
	_world._walkways.replace([PackedVector2Array([Vector2(300, 400), Vector2(900, 400)])])
	var cancel_walks = _world._walks
	cancel_walks.set_process(false)
	_check(cancel_walks.start(cancelled_walker), "The figure sets off before the water eraser is cancelled")
	_world._streaming = true
	_world._streams_before = _world._streams.paths.duplicate()
	_world._lakes_before = [PackedVector2Array([Vector2(560, 350), Vector2(680, 350), Vector2(680, 450), Vector2(560, 450)])]
	_world._streams.lakes = []
	_world._streams.refresh()
	_world._walkways.refresh()
	_world._cancel_interaction()
	_check(_world._streams.lakes.size() == 1, "Cancelling the water eraser restores the erased lake")
	_check(cancelled_walker.walk_goal.is_empty() and not cancelled_walker.is_moving(), "Cancelling the water eraser reroutes the figure away from the restored water")
	# Erasing the footpath under a walking figure: the figure stops at the gap and does not walk across the erased place
	# over the grass (the far footpath lies 136 px away, beyond REACH_START).
	await _fresh()
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 400)])
	var erased_walker := Main.Cargo.new()
	erased_walker.character_kind = "person"
	_world._cargo_layer.add_child(erased_walker)
	erased_walker.place(_world._cargo_layer, Vector2(480, 400), false)
	_world._cargo.append(erased_walker)
	erased_walker.wish = "playground"
	_world._walkways.replace([PackedVector2Array([Vector2(300, 400), Vector2(900, 400)])])
	var erase_walks = _world._walks
	erase_walks.set_process(false)
	_check(erase_walks.start(erased_walker), "The figure sets off along the footpath before it is erased")
	_tool(Action.WALKWAY_ERASE)
	_stroke([Vector2(600, 360), Vector2(600, 440)])
	_check(_world._walkways.paths.size() == 2, "The eraser cuts the footpath in two")
	_check(erased_walker.walk_goal.is_empty() and not erased_walker.is_moving(), "Erasing the footpath under a walking figure stops it at the gap")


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


func _speed_levels() -> void:
	_world._traffic.set_process(false)
	var car = _world._cars[0]
	var id: int = car.get_instance_id()
	_check(_world.vehicle_speed_level(id) == 2 and car.speed_scale == 1.0, "A vehicle starts at the normal pace")
	_check(_world.request_vehicle_speed(id, 1) and _world.vehicle_speed_level(id) == 3 and is_equal_approx(car.speed_scale, 1.5), "A vehicle can be made faster one step")
	_check(_world.request_vehicle_speed(id, 1) and not _world.request_vehicle_speed(id, 1) and _world.vehicle_speed_level(id) == 4, "The fastest pace is the end of the range")
	car.stopped = false
	car.speed = 0.0
	for i in 120: _world._traffic.step(0.05)
	var fast: float = car.speed
	_check(fast > Main.RoadCar.MAX_SPEED * 1.5, "The faster car really exceeds the original top speed")
	for i in 4: _world.request_vehicle_speed(id, -1)
	_check(_world.vehicle_speed_level(id) == 0, "Four steps down reach the slowest pace")
	for i in 120: _world._traffic.step(0.05)
	_check(car.speed < Main.RoadCar.MAX_SPEED * 0.6, "The slowed car settles below the original top speed")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and is_equal_approx(float(data.cars[0].speed_scale), 0.5), "The chosen pace is saved with the car")
	_world.request_vehicle_speed(id, 1)
	Main.WorldStore.restore(_world, data)
	_check(is_equal_approx(_world._cars[-1].speed_scale, 0.5) and is_equal_approx(_world._cars[0].speed_scale, 0.75), "The saved pace returns after loading")


func _bus_terminals() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(120, 360), Vector2(700, 360)])
	_tool(Action.BUS_TERMINAL)
	_stroke([Vector2(400, 360)])
	_check(_world._features.is_empty(), "Terminal refuses middle of road")
	_stroke([Vector2(700, 360)])
	_check(_world._features.size() == 1, "Road tool places terminal at free end")
	if _world._features.size() != 1: return
	var terminal = _world._features[0]
	_check(terminal.kind == "bus_terminal" and terminal.road == 0 and terminal.direction == 1 and _world._cargo.size() == 2, "Terminal binds to road and supplies two passengers")
	var roads: Array = _world._roads.paths.duplicate()
	_tool(Action.ROAD)
	_stroke([Vector2(700, 360), Vector2(1080, 360)])
	_check(_world._roads.paths == roads, "Road cannot extend through terminal")
	_tool(Action.ROAD)
	_stroke([Vector2(560, 120), Vector2(640, 250), Vector2(695, 358)])
	var joined := false
	for path in _world._roads.paths:
		if path.size() > 2 and absf(path[-1].y - 360) < 2.0 and path[-1].x < 700 - 80 and path[-1].x > 500: joined = true
	_check(joined and _world._roads.paths.size() == roads.size() + 1 and terminal.road == 0, "Road drawn to the terminal joins the approach before it and leaves the terminal free")
	_world._roads.replace(roads)
	_world._roads.erase(Vector2(100, 360), Vector2(560, 360), 64)
	_tool(Action.ROAD)
	_stroke([Vector2(450, 150), Vector2(560, 300), Vector2(626, 360)])
	var reconnected := false
	for path in _world._roads.paths:
		if path.size() > 2 and (path[-1].distance_to(Vector2(700, 360)) < 2.0 or path[0].distance_to(Vector2(700, 360)) < 2.0) and Main.Streams.length(path) > 300.0: reconnected = true
	_check(reconnected, "Road joins the short stub left of a terminal without turning it red")
	_world._roads.replace(roads)
	_tool(Action.TRACK)
	_stroke([Vector2(820, 160), Vector2(820, 560)])
	_check(_world._tracks.is_empty(), "Railway cannot cut through terminal loop")
	_tool(Action.BUS)
	_stroke([Vector2(350, 373)])
	_check(_world._cars.size() == 1, "Bus is placed for terminal journey")
	if _world._cars.size() != 1: return
	var bus = _world._cars[0]
	for i in 1500:
		_world._traffic.step(1.0 / 60)
		if bus.dwell_remaining > 0: break
	_check(bus.dwell_remaining > 0 and bus.waiting_stop == terminal and bus.turn.get("terminal", false) and bus.position.distance_to(terminal.to_global(Vector2(210, 0))) < 1, "Bus follows loop and stops at outer shelter")
	_check(bus.can_board() and terminal.occupied(), "Loop berth accepts boarding and keeps terminal occupied")
	var clear_portraits := true
	var portrait := Rect2(-14, -23, 30, 45)  # Person art, hair and shadow, always upright.
	for angle in range(0, 360, 15):
		var frame := Transform2D(deg_to_rad(angle), Vector2.ZERO)
		var body := PackedVector2Array()
		for point in [Vector2(-30, -16), Vector2(32, -16), Vector2(32, 16), Vector2(-30, 16)]:
			body.append(frame * (Vector2(210, 0) + point.rotated(-PI * 0.5)))
		var portraits: Array[Rect2] = []
		for spot in terminal.SEATS:
			var bounds := Rect2(frame * spot + portrait.position, portrait.size)
			var outline := PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)])
			clear_portraits = clear_portraits and Geometry2D.intersect_polygons(body, outline).is_empty() and terminal.platform_hit_test(terminal.to_global(spot))
			portraits.append(bounds)
		clear_portraits = clear_portraits and not portraits[0].intersects(portraits[1])
	_check(clear_portraits, "Waiting portraits clear bus and each other on platform at every terminal heading")
	_world._cargo[0].position = terminal.LEGACY_SEATS[0]
	_world._cargo[1].position = terminal.LEGACY_SEATS[1]
	terminal.rebind([])
	_check(_world._cargo[0].position == terminal.SEATS[0] and _world._cargo[1].position == terminal.SEATS[1], "Legacy waiting positions move away from bus")
	var hand_position: Vector2 = terminal.SEATS[1] + Vector2(3, 4)
	_world._cargo[1].position = hand_position
	terminal.rebind([])
	_check(_world._cargo[1].position == hand_position, "Rebinding preserves hand-placed passengers")
	var before: Transform2D = terminal.transform
	_tool(Action.HAND)
	_stroke([terminal.to_global(Vector2(126, 0)), Vector2(120, 360)])
	_check(terminal.transform == before, "Occupied terminal cannot move away from bus")
	_stroke([terminal.to_global(Vector2(126, 0)), _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())])
	_check(terminal in _world._features and _world._active_index == -1, "Occupied terminal refuses trash drop and releases pointer")
	_world._roads.erase(Vector2(600, 360), Vector2(600, 360), 64)
	_check(_world._roads.paths == roads, "Occupied loop protects its return road")
	var person = _world._cargo[0]
	_stroke([person.global_position, bus.seats[0].global_position])
	Support.settle_animations(self)
	_check(bus.seats[0].load_item == person, "Passenger boards at loop berth")
	var saved := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(saved), "Save validates a loaded bus midway through multi-segment loop")
	var invalid: Dictionary = saved.duplicate(true)
	invalid.cars[0].turn.stop_at = -10
	_check(not Main.WorldStore.validate(invalid), "Invalid terminal stop offset is rejected")
	await _fresh()
	Main.WorldStore.restore(_world, saved)
	_world._traffic.set_process(false)
	bus = _world._cars[0]
	terminal = _world._features[0]
	_check(bus.stopped and terminal.occupied() and bus.seats[0].load_item != null and bus.position.distance_to(terminal.to_global(Vector2(210, 0))) < 1, "Reload preserves loop pose and passengers parked")
	bus.stopped = false
	var released := false
	for i in 900:
		_world._traffic.step(1.0 / 60)
		if bus.turn.is_empty() and bus.direction == -1 and bus.position.x < 610:
			released = true
			break
	_check(released and bus.road == 0 and absf(bus.position.y - 347) < 1, "Bus returns to correct opposite lane without teleporting")
	bus.stopped = true
	_tool(Action.BUS_TERMINAL)
	_stroke([terminal.to_global(Vector2(126, 0)), Vector2(120, 360)])
	_check(terminal.position.distance_to(Vector2(120, 360)) < 1 and terminal.direction == -1, "Empty terminal moves to opposite road end and rotates with it")
	_world._undo_last_track()
	_check(terminal.position.distance_to(Vector2(700, 360)) < 1 and terminal.road == 0, "Undo restores terminal road binding")
	_world._redo_last_action()
	_check(terminal.direction == -1, "Redo restores reversed terminal")
	_world._roads.erase(Vector2(120, 360), Vector2(120, 360), 70)
	if _world._traffic.dirty: _world._traffic.reconcile()
	_check(terminal.road == -1 and _world._cars.size() == 1 and bus.seats[0].load_item != null, "Removed idle approach leaves detached terminal and keeps passengers")
	var old := Main.WorldStore.capture(_world)
	old.version = 26
	old.features = []
	old.cargo = old.cargo.filter(func(item): return item.parent != "bus_stop")
	_check(Main.WorldStore.validate(Main.WorldStore._upgrade(old)), "Previous save version still migrates")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(120, 360), Vector2(700, 360)])])
	_world._traffic.reconcile()
	terminal = Main.BusTerminal.new()
	terminal.world = _world
	_world.add_child(terminal)
	terminal.place_near(Vector2(700, 360))
	_world._features.append(terminal)
	_world._traffic.adopt_network()
	_tool(Action.BUS)
	_world._place_car(Vector2(580, 373))
	_world._place_car(Vector2(390, 373))
	var returned := {}
	var smooth := true
	var separated := true
	for i in 3600:
		var positions: Array = _world._cars.map(func(car): return car.position)
		_world._traffic.step(1.0 / 60)
		for j in _world._cars.size():
			var car = _world._cars[j]
			smooth = smooth and car.position.distance_to(positions[j]) < 3
			if car.direction == -1 and car.turn.is_empty() and car.position.x < 610: returned[car] = true
		if _world._cars.size() == 2: separated = separated and _world._traffic._car_gap(_world._cars[0].position, _world._cars[0].rotation, _world._cars[1], _world._cars[0]) >= 17.9
		if returned.size() == 2: break
	_check(returned.size() == 2 and smooth and separated, "Two buses queue, stop and return smoothly without overlap or deadlock")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(120, 360), Vector2(700, 360)])])
	_world._traffic.reconcile()
	terminal = Main.BusTerminal.new()
	terminal.world = _world
	_world.add_child(terminal)
	terminal.place_near(Vector2(700, 360))
	_world._features.append(terminal)
	_world._traffic.adopt_network()
	_tool(Action.BUS)
	_world._place_car(Vector2(560, 373))
	_tool(Action.CAR)
	_world._place_car(Vector2(380, 373))
	var waiting_bus = _world._cars[0]
	var following_car = _world._cars[1]
	var entered_behind := false
	var car_left := false
	var apart := true
	for i in 3600:
		_world._traffic.step(1.0 / 60)
		if waiting_bus.dwell_remaining > 0 and following_car.turn.get("terminal", false): entered_behind = true
		apart = apart and _world._traffic._car_gap(waiting_bus.position, waiting_bus.rotation, following_car, waiting_bus) >= 17.9
		if following_car.direction == -1 and following_car.turn.is_empty() and following_car.position.x < 610:
			car_left = true
			break
	_check(entered_behind and car_left and apart, "Car drives into the terminal loop and waits behind the loading bus instead of outside")
	await _fresh()
	_world._traffic.set_process(false)
	var hairpin := PackedVector2Array([Vector2(100, 300), Vector2(400, 300)])
	for i in range(1, 24):
		var turn_angle := -PI * 0.5 + PI * i / 24.0
		hairpin.append(Vector2(400, 340) + Vector2(cos(turn_angle), sin(turn_angle)) * 40.0)
	hairpin.append_array([Vector2(400, 380), Vector2(100, 380)])
	_world._roads.replace([hairpin])
	_world._traffic.reconcile()
	_tool(Action.BUS)
	_world._place_car(Vector2(330, 313))
	_tool(Action.CAR)
	_world._place_car(Vector2(330, 367))
	for vehicle in _world._cars: vehicle.stopped = false
	var longest_wait := 0.0
	for i in 1800:
		_world._traffic.step(1.0 / 60)
		for vehicle in _world._cars: longest_wait = maxf(longest_wait, vehicle.wait_seconds)
	_check(longest_wait < 3.0, "Oncoming bus and car pass in a tight bend without stopping each other")
	# A junction in the bend splits it into several sections; the rule follows the road, not the section.
	var first = _world._cars[0]
	var second = _world._cars[1]
	var pose_before := [first.road, first.edge, first.offset, first.direction, second.road, second.edge, second.offset, second.direction]
	first.road = 0
	second.road = 0
	first.edge = 0
	second.edge = 1
	first.offset = 200.0
	second.offset = 260.0
	first.direction = 1
	second.direction = -1
	var across: bool = _world._traffic._oncoming(first, second)
	second.offset = 600.0
	var far: bool = _world._traffic._oncoming(first, second)
	second.offset = 260.0
	second.road = 1
	var other_road: bool = _world._traffic._oncoming(first, second)
	_check(across and not far and not other_road, "Opposite vehicles ignore each other across sections of one road but not far apart or on another road")
	first.road = pose_before[0]; first.edge = pose_before[1]; first.offset = pose_before[2]; first.direction = pose_before[3]
	second.road = pose_before[4]; second.edge = pose_before[5]; second.offset = pose_before[6]; second.direction = pose_before[7]
	await _terminal_exit_queue()


func _terminal_exit_queue() -> void:
	# Reduce the Town and Generated stalls to just one road, its terminal and the
	# cars at the exit. Preserve the slight lane/loop angle and the map coordinates.
	var cases := [
		{"name": "Town", "incoming": -1, "front_progress": 38.49861, "turn_distances": [584.00278, 535.15226],
			"path": PackedVector2Array([Vector2(-30.4, 676.12), Vector2(-19.438, 669.785), Vector2(-8.358, 663.387),
			Vector2(2.923, 656.886), Vector2(14.445, 650.284), Vector2(26.202, 643.63), Vector2(38.168, 637.022),
			Vector2(50.32, 630.605), Vector2(62.656, 624.561), Vector2(90, 613), Vector2(200, 602), Vector2(650, 601)])},
		{"name": "Generated", "incoming": 1, "front_progress": 34.83056, "turn_distances": [580.32778],
			"path": PackedVector2Array([Vector2(1938.02, -2574.139), Vector2(1378.02, -2573.803), Vector2(1364.02, -2573.795),
			Vector2(1350.02, -2573.786), Vector2(1339.31, -2573.78)])},
	]
	# Cars and buses just past the exit on the curving Town road, the turning pair still in the terminal.
	for past in [["bus", 28.0], ["car", 28.0], ["car", 34.0], ["bus", 34.0]]:
		cases.append({"name": "Town %s %.0f px past the exit" % [past[0], past[1] - 26.0], "incoming": -1, "front_kind": past[0], "front_progress": past[1], "turn_distances": [584.00278, 535.15226], "path": cases[0].path})
	for fixture in cases:
		await _fresh()
		var traffic := _world._traffic
		traffic.set_process(false)
		var path: PackedVector2Array = fixture.path
		_world._roads.replace([path])
		var terminal := Main.BusTerminal.new()
		terminal.world = _world
		_world.add_child(terminal)
		var incoming: int = fixture.incoming
		var placed := terminal.place_near(path[0] if incoming < 0 else path[-1])
		_check(placed, "%s terminal fits the exit queue fixture" % fixture.name)
		if not placed: continue
		_world._features.append(terminal)
		var length: float = _world._roads.network.edges[0].length
		var merge := 26.0 if incoming < 0 else length - 26.0
		var front_offset: float = fixture.front_progress if incoming < 0 else length - fixture.front_progress
		var front := _junction_car(0, front_offset, -incoming, fixture.get("front_kind", "car"))
		var turning := _junction_car(0, merge, incoming)
		var cars := [front, turning]
		if fixture.turn_distances.size() > 1: cars.append(_junction_car(0, merge, incoming, "bus"))
		traffic.adopt_network()
		var end_edge: Dictionary = _world._roads.network.edges[turning.edge]
		var plan: Dictionary = traffic._plan(turning, end_edge.from if incoming < 0 else end_edge.to, 26.0)
		for i in range(1, cars.size()):
			var car: Node2D = cars[i]
			car.turn = plan.duplicate(true)
			car.turn.distance = fixture.turn_distances[i - 1]
			car.turn.served = i == 2
			car.turn_curve = Main.RoadCar.curve_from(plan.points)
		traffic.adopt_network()
		# A vehicle being placed beside a car turning in the terminal is refused, not a crash or a bypassed check.
		var placed_beside: bool = not traffic._clear_cars(null, turning.position, turning.rotation, traffic.TURN_GAP, turning.position, turning.rotation, true, true, true)
		_check(placed_beside, "%s new vehicle placed on a car turning in the terminal is refused without a null car" % fixture.name)
		var cleared := {}
		var smallest_gap := INF
		var largest_step := 0.0
		# Cars may start closer than the clearance; they must never close in further.
		var start_gap := INF
		for i in cars.size():
			for j in range(i + 1, cars.size()):
				start_gap = minf(start_gap, traffic._car_gap(cars[i].position, cars[i].rotation, cars[j], cars[i]))
		for frame in 360:
			var before := cars.map(func(car): return car.position)
			traffic.step(1.0 / 60)
			for i in cars.size():
				var car: Node2D = cars[i]
				largest_step = maxf(largest_step, car.position.distance_to(before[i]))
				if car.turn.is_empty() and car.direction == -incoming and (car.offset - merge) * car.direction > 100.0:
					if not cleared.has(car): cleared[car] = frame
				for j in range(i + 1, cars.size()):
					smallest_gap = minf(smallest_gap, traffic._car_gap(car.position, car.rotation, cars[j], car))
			if cleared.size() == cars.size(): break
		_check(cleared.keys() == cars and _world._cars.size() == cars.size() and smallest_gap >= minf(traffic.TURN_GAP, start_gap) - 0.01 and largest_step < 3.0,
			"%s terminal exit empties in order with full clearance and continuous motion (cleared %d/%d, gap %.2f from start %.2f, step %.2f)" % [fixture.name, cleared.size(), cars.size(), smallest_gap, start_gap, largest_step])


func _gardens() -> void:
	await preload("res://tests/garden_checks.gd").run(self)


func _boats() -> void:
	await preload("res://tests/boat_checks.gd").run(self)


func _playgrounds() -> void:
	await preload("res://tests/playground_checks.gd").run(self)


func _house_doors() -> void:
	await preload("res://tests/house_door_checks.gd").run(self)


func _buses_and_stops() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(600, 410)])
	if _world._features.is_empty():
		_check(false, "Road menu places a roadside bus stop")
		return
	var stop = _world._features[0]
	_check(stop.kind == "bus_stop" and stop.road == 0 and stop.direction == 1 and _world._cargo.size() == 2, "Road menu places bound bus stop with two waiting people")
	_tool(Action.BUS)
	_mouse(true, _screen(Vector2(300, 363)))
	_check(_world._placement_preview.kind == "bus" and _world._placement_preview.plan.valid, "Held bus tool previews whole bus on the lane")
	_mouse(false, _screen(Vector2(300, 363)))
	if _world._cars.is_empty():
		_check(false, "Bus can be placed on road")
		return
	var bus = _world._cars[0]
	_check(bus.kind == "bus" and bus.seats.size() == 2 and _world._tool == Action.HAND, "Bus has two passenger places and returns to hand mode")
	for i in 400:
		_world._traffic.step(1.0 / 60)
		if bus.dwell_remaining > 0: break
	_check(bus.dwell_remaining > 9.9 and absf(bus.offset - stop.dock_offset) < 0.1 and bus.can_board(), "Bus brakes at a stop on its side and starts ten-second wait")
	var parked: Vector2 = bus.position
	_world._traffic.step(0.25)
	_check(bus.position == parked and bus.dwell_remaining < 10, "Stop timer runs without moving bus")
	_world.simulation_paused = true
	var timer: float = bus.dwell_remaining
	_world._traffic.step(0.25)
	_check(bus.dwell_remaining == timer, "Game pause freezes bus stop timer")
	_world.simulation_paused = false
	var person = _world._cargo[0]
	_stroke([person.global_position, bus.seats[0].global_position])
	Support.settle_animations(self)
	_check(bus.seats[0].load_item == person and person.get_parent() == bus.seats[0], "Waiting passenger can be carried into bus")
	_world._undo_last_track()
	_check(person.get_parent() == stop and bus.seats[0].load_item == null and bus.dwell_remaining == timer, "Undo boarding restores waiting passenger and remaining bus wait")
	_world._redo_last_action()
	_check(bus.seats[0].load_item == person, "Redo boarding restores same passenger and bus seat")
	bus.stopped = true
	person = _world._cargo[1]
	_stroke([person.global_position, bus.seats[1].global_position])
	Support.settle_animations(self)
	_check(bus.seats.all(func(seat): return seat.load_item != null), "Second passenger fills bus")
	_check(not _world._person_placement(bus.position).valid, "Full bus refuses another passenger instead of leaving one on its roof")
	_mouse(true, _screen(person.global_position))
	_check(bus.loading_holds == 1, "Picking up bus passenger holds vehicle for loading")
	_motion_world(Vector2(850, 500))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(850, 500)))
	Support.settle_animations(self)
	_check(bus.loading_holds == 0 and bus.seats[1].load_item == person, "Cancelled passenger drag restores seat and releases loading hold")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_mouse(true, _screen(person.global_position))
	_motion_world(stop.to_global(Main.BusStop.SEATS[0]))
	_mouse(false, _screen(stop.to_global(Main.BusStop.SEATS[0])))
	Support.settle_animations(self)
	_check(person.get_parent() == stop and bus.seats[1].load_item == null and bus.loading_holds == 0, "Passenger can be returned to bus stop platform")
	_tool(Action.TRACK)
	_stroke([Vector2(200, 150), Vector2(1000, 150)])
	_tool(Action.TRAIN)
	_stroke([Vector2(450, 150)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	var traveller = bus.seats[0].load_item
	_stroke([traveller.global_position, train.cars[1].global_position])
	Support.settle_animations(self)
	_check(train.cars[1].load_item == traveller and bus.seats[0].load_item == null and bus.loading_holds == 0, "Passenger transfers freely from bus to a train wagon")
	_world._undo_last_track()
	_check(bus.seats[0].load_item == traveller and train.cars[1].load_item == null, "Undo transfer restores bus seat and clears train wagon")
	bus.stopped = false
	bus.dwell_remaining = 0.15
	bus.waiting_stop = stop
	bus.last_stop = stop
	_advance_cars(1)
	_check(bus.position.x > parked.x + 10 and bus.dwell_remaining == 0, "Bus automatically leaves after stop timer expires")
	var opposite_passed := false
	var safe := true
	for i in 1600:
		safe = _advance_cars(1.0 / 60) and safe
		if bus.direction == -1 and bus.position.x < 570:
			opposite_passed = bus.dwell_remaining == 0
			break
	_check(safe and opposite_passed, "Bus makes smooth dead-end turn and ignores stop on opposite side")
	_tool(Action.BUS_STOP)
	_stroke([Vector2(790, 290)])
	_check(_world._features.size() == 2 and _world._features[1].direction == -1, "Opposite roadside creates a stop for the other direction")
	_tool(Action.BUS_STOP)
	_stroke([Vector2(215, 410)])
	_check(_world._features.size() == 2, "Bus stop cannot obstruct a dead-end turn")
	_tool(Action.HAND)
	_stroke([stop.position + Vector2(0, -16), Vector2(690, 397)])
	_check(absf(stop.dock_offset - 490) < 2 and stop.road == 0, "Hand moves bus stop along road without losing its binding")
	_world._undo_last_track()
	_check(absf(stop.dock_offset - 400) < 0.1, "Undo restores moved bus stop and road anchor")
	var remaining = bus.seats[0].load_item
	bus.stopped = true
	_world._toolbar.close_menus()
	var bin: Vector2 = _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_mouse(true, _screen(bus.to_global(Vector2(22, 0))))
	_motion_world(bus.position + Vector2(0, -80))
	_motion_world(bin)
	_mouse(false, _screen(bin))
	_check(_world._cars.is_empty() and remaining not in _world._cargo, "Bus windshield stays grabbable when occupied and trash removes carried passengers")
	_world._undo_last_track()
	_check(bus in _world._cars and remaining in _world._cargo and bus.seats[0].load_item == remaining, "Undo bus removal restores passengers and seat ownership")
	_tool(Action.ROAD_ERASE)
	_stroke([stop.position - Vector2(0, 47)])
	_check(stop.road == -1, "Erasing road unbinds its bus stop")
	_world._undo_last_track()
	_check(stop.road == 0, "Undo road erasure rebinds bus stop")
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	_mouse(true, _screen(stop.to_global(Vector2(-25, -15))))
	_motion_world(stop.position + Vector2(0, -80))
	_motion_world(bin)
	_mouse(false, _screen(bin))
	_check(stop not in _world._features and person not in _world._cargo, "Trash removes bus stop and its waiting passengers")
	_world._undo_last_track()
	_check(stop in _world._features and person in _world._cargo and person.get_parent() == stop, "Undo stop removal restores its waiting passengers")
	_check(Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Bus world stays valid through moves, boarding, trash and road edits")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.ROADS, true)
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(_world._toolbar._group_panels[Action.ROADS].get_global_rect()), "Five road choices including buses and stops fit narrow viewport")


func _bus_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(180, 350), Vector2(1120, 350)])
	_stroke([Vector2(650, 130), Vector2(650, 560)])
	_tool(Action.BUS_STOP)
	_stroke([Vector2(400, 410)])
	for spawn in [[Action.BUS, Vector2(300, 363)], [Action.CAR, Vector2(900, 337)], [Action.BUS, Vector2(637, 220)], [Action.CAR, Vector2(500, 363)]]:
		_tool(spawn[0])
		_stroke([spawn[1]])
	_check(_world._cars.size() == 4, "Buses and cars can share both lanes and intersecting roads")
	var moved := {}
	var travelled := {}
	for i in _world._cars.size():
		var car = _world._cars[i]
		car.choice = i
		moved[car] = car.position
		travelled[car] = 0.0
	var safe := true
	var crossed := false
	for i in 2400:
		safe = _advance_cars(1.0 / 60) and safe
		for car in _world._cars:
			travelled[car] += car.position.distance_to(moved[car])
			moved[car] = car.position
		crossed = crossed or _world._cars.any(func(car): return car.kind == "bus" and not car.turn.is_empty() and car.turn.road != car.road)
	_check(safe and crossed and travelled.values().all(func(distance): return distance > 80), "Mixed bus traffic keeps body clearance through stops, junctions and dead-end turns")
	var bus = _world._cars[0]
	bus.stopped = true
	bus.turn = {}
	bus.road = 0
	bus.offset = 150
	bus.direction = 1
	_world._traffic.adopt_network()
	_tool(Action.BUS)
	_check(not _world._car_placement(bus.position + Vector2(-45, 0)).valid, "Bus placement checks its full length behind another bus")
	_tool(Action.BUS_STOP)
	_stroke([Vector2(650, 410)])
	_check(_world._features.size() == 1, "Bus stop cannot obstruct a road intersection")
	var stop = _world._features[0]
	bus.offset = stop.dock_offset
	bus.direction = stop.direction
	bus.stopped = false
	bus.dwell_remaining = 0
	bus.last_stop = null
	_world._traffic.adopt_network()
	_world._traffic.step(1.0 / 60)
	_tool(Action.HAND)
	_world._toolbar.close_menus()
	_tap_world(bus.to_global(Vector2(23, 0)))
	_check(bus.dwell_remaining == 0 and not bus.stopped, "Tap on bus windshield departs early from stop")
	bus.dwell_remaining = 8
	bus.waiting_stop = stop
	_world._tool = Action.BUS_STOP
	_world._begin_feature(stop.position, stop)
	_world._update_feature(Vector2(500, 397))
	_world._finish_feature()
	_world._cancel_feature()
	_world._traffic.step(1.0 / 60)
	_check(bus.dwell_remaining == 0, "Moving bus stop releases bus waiting at its old position")
	_check(not _world._streams.can_add(PackedVector2Array([stop.position - Vector2(100, 0), stop.position + Vector2(100, 0)])), "Stream drawing protects bus stop platform")
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.ROAD)
	_stroke([Vector2(650, 130), Vector2(650, 560)])
	_tool(Action.BUS)
	_stroke([Vector2(637, 180)])
	bus = _world._cars[0]
	_tool(Action.TRAIN)
	_stroke([Vector2(500, 350)])
	var train = _world._trains[0]
	train.set_process(false)
	train.honk()
	var gate = _world._roads.crossings[0].feature
	gate._process(1)
	_advance_cars(3)
	_check(bus.position.y < 275 and bus.waiting and not bus.can_board(), "Long bus waits fully outside a closed railway crossing")
	var through := false
	for i in 600:
		train._process(1.0 / 60)
		gate._process(1.0 / 60)
		_world._traffic.step(1.0 / 60)
		through = through or bus.position.y > 430
	_check(through, "Bus resumes through crossing after whole train clears")
	_tool(Action.BUS_STOP)
	_stroke([Vector2(700, 350)])
	_check(_world._features.is_empty(), "Bus stop cannot be placed in railway crossing approach")
	await _fresh()
	_world._traffic.set_process(false)
	var ring := PackedVector2Array()
	for i in 32: ring.append(Vector2(650, 350) + Vector2.from_angle(TAU * i / 32) * 170)
	ring.append(ring[0])
	_world._roads.replace([ring])
	var at: Dictionary = _world._roads.network.sample_lane(0, 1, 230)
	_world._tool = Action.BUS_STOP
	_world._begin_feature(at.position + Vector2(-at.direction.y, at.direction.x) * 34)
	_world._finish_feature()
	_world._cancel_feature()
	stop = _world._features[0]
	at = _world._roads.network.sample_lane(0, stop.direction, 100)
	_world._tool = Action.BUS
	_world._place_car(at.position)
	bus = _world._cars[0]
	var arrivals := 0
	var was_waiting := false
	for i in 2400:
		_world._traffic.step(1.0 / 60)
		var waiting: bool = bus.dwell_remaining > 0
		if waiting and not was_waiting: arrivals += 1
		was_waiting = waiting
	_check(arrivals >= 2 and bus.road == 0, "Closed-road bus returns to same stop on later laps without sticking or skipping it")


## Slow frames (25 FPS) advance the traffic in one longer step. Cars must still
## keep their spacing, keep moving and not flicker in heading.
func _slow_frame_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(180, 350), Vector2(1100, 350)])
	_stroke([Vector2(650, 130), Vector2(650, 550)])
	for point in [Vector2(350, 363), Vector2(637, 220), Vector2(950, 337), Vector2(800, 337), Vector2(660, 480)]:
		_tool(Action.CAR)
		_stroke([point])
	var cars: Array = _world._cars
	for lengths in [[0.04], [0.05], [0.028, 0.052, 0.04, 0.036]]:
		var traveled := 0.0
		var min_gap := INF
		var largest_turn := 0.0
		var before: Array = cars.map(func(car): return car.position)
		var angles: Array = cars.map(func(car): return car.rotation)
		for i in 500:
			_world._traffic.run_frame(lengths[i % lengths.size()])
			for k in cars.size():
				traveled += cars[k].position.distance_to(before[k])
				before[k] = cars[k].position
				largest_turn = maxf(largest_turn, absf(angle_difference(angles[k], cars[k].rotation)))
				angles[k] = cars[k].rotation
				for j in range(k + 1, cars.size()): min_gap = minf(min_gap, _world._traffic._car_gap(cars[k].position, cars[k].rotation, cars[j], cars[k]))
		_check(traveled > 300.0 * cars.size() * 0.2, "Slow frames keep cars driving (%s: %.0f units)" % [lengths, traveled])
		_check(min_gap > 1.0, "Slow frames never overlap two cars (%s: closest %.1f)" % [lengths, min_gap])
		_check(largest_turn < 0.5, "Slow frames turn a car smoothly, not in jumps (%s: %.2f rad per frame)" % [lengths, largest_turn])


## The search structures of the road traffic (crossings by road, car in front by
## edge, spacing candidates, one grid per step) must change nothing but speed:
## two identical worlds, one with them and one without, driven by the same
## frames, end in exactly the same state.
func _traffic_index_equivalence() -> void:
	var results: Array = []
	for indexed in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._traffic.idx_crossings = indexed
		_world._traffic.idx_leader = indexed
		_world._traffic.idx_candidates = indexed
		_world._traffic.idx_grid_once = indexed
		for y in [300, 520]: _stroke([Vector2(150, y), Vector2(1150, y)])
		_world._roads.replace([PackedVector2Array([Vector2(300, 100), Vector2(300, 620)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 620)]), PackedVector2Array([Vector2(1000, 100), Vector2(1000, 620)]), PackedVector2Array([Vector2(150, 420), Vector2(1150, 420)])])
		seed(77)
		for i in 14:
			var car = Main.RoadCar.new()
			car.kind = "bus" if i == 5 else "car"
			car.world = _world
			car.road = i % 3
			car.offset = 40.0 + float(i / 3) * 90.0
			car.direction = 1 if (i / 3) % 2 == 0 else -1
			car.choice = 100 + i * 7919
			_world.add_child(car)
			_world._cars.append(car)
		_world._traffic.adopt_network()
		for car in _world._cars: _world.request_road_vehicle_action(car.get_instance_id(), "depart")
		var train = Main.Train.new()
		train.network = _world._network
		train.setup(_world._tracks[0], Color.RED, 0)
		_world._train_layer.add_child(train)
		_world._trains.append(train)
		train.park_at(300)
		train.set_stopped(false)
		train.set_process(false)
		for gate in _world._roads.crossings.map(func(c): return c.feature): gate.set_process(false)
		var lengths := [0.0167, 0.04, 0.025, 0.05, 0.033, 0.06, 0.04]
		for i in 700:
			var delta: float = lengths[i % lengths.size()]
			train._process(delta)
			for gate in _world._roads.crossings.map(func(c): return c.feature): gate._process(delta)
			_world._traffic.run_frame(delta)
		var state: Array = _world._cars.map(func(car): return [car.position, car.rotation, car.speed, car.road, car.offset, car.direction, car.turn.get("distance", -1.0), car.wait_seconds, car.choice])
		state.append(train.get("_head"))
		state.append(_world._roads.crossings.map(func(c): return c.feature.barrier))
		results.append(state)
	_check(results[0].size() >= 12 + 2, "Index equivalence world holds enough cars for the spacing grid, a train and its crossings (%d entries)" % results[0].size())
	_check(results[0] == results[1], "Crossing, leader and candidate indexes leave the traffic state exactly as the full scans do")


## The leader search treats a vehicle at exactly LEAD_REACH as out of reach in
## both the full scan and the by-edge index; only a strictly shorter gap counts.
func _leader_reach_boundary() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1150, 350)])])
	var car = Main.RoadCar.new()
	var other = Main.RoadCar.new()
	for node in [car, other]:
		node.world = _world
		node.road = 0
		node.direction = 1
		_world.add_child(node)
		_world._cars.append(node)
	car.offset = 300.0
	other.offset = 440.0
	traffic._bind(car)
	traffic._bind(other)
	other.edge = car.edge
	var probe := func(distance: float) -> Array:
		other.progress = car.progress + distance
		traffic.idx_leader = false
		traffic._clear_lead_index()
		var scanned: Dictionary = traffic._leader(car)
		var scanned_found := not scanned.is_empty()
		traffic.idx_leader = true
		traffic._build_lead_index()
		var indexed: Dictionary = traffic._leader(car)
		var indexed_found := not indexed.is_empty()
		traffic._clear_lead_index()
		return [scanned_found, indexed_found]
	var exact: Array = probe.call(traffic.LEAD_REACH)
	var below: Array = probe.call(traffic.LEAD_REACH - 0.5)
	var above: Array = probe.call(traffic.LEAD_REACH + 0.5)
	_check(exact == [false, false], "A leader at exactly LEAD_REACH is ignored by the scan and the index")
	_check(below == [true, true], "A leader just inside LEAD_REACH is found by the scan and the index")
	_check(above == [false, false], "A leader just beyond LEAD_REACH is ignored by the scan and the index")


## A car moved, parked, added or removed from outside the traffic step, in the same
## frame as an earlier crossing query, must be seen by the next one: the indexed
## answer equals the full scan in every case.
func _presence_cache_external_changes() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.ROAD)
	_stroke([Vector2(650, 130), Vector2(650, 550)])
	_tool(Action.CAR)
	_stroke([Vector2(637, 190)])
	_tool(Action.CAR)
	_stroke([Vector2(660, 520)])
	_tool(Action.TRAIN)
	_stroke([Vector2(420, 350)])
	var train = _world._trains[0]
	train.set_process(false)
	var traffic = _world._traffic
	var cars: Array = _world._cars
	_check(cars.size() == 2 and not _world._roads.crossings.is_empty(), "Presence cache world holds two cars and a crossing")
	var gate = _world._roads.crossings[0].feature
	var crossing_position: Vector2 = _world._roads.crossings[0].position
	var seen := {"mismatches": 0, "held": false}
	var probe := func(label: String) -> void:
		traffic.idx_crossings = true
		var fast: float = traffic.train_crossing_limit(train)
		traffic.idx_crossings = false
		var scan: float = traffic.train_crossing_limit(train)
		traffic.idx_crossings = true
		if not is_equal_approx(fast, scan):
			seen.mismatches += 1
			push_error("Presence cache differs after %s: indexed %s, scan %s" % [label, fast, scan])
		seen.held = seen.held or scan >= 0.0
	probe.call("start")
	var saved: Vector2 = cars[0].position
	cars[0].position = crossing_position
	probe.call("moving a car onto the crossing")
	var held_on: bool = seen.held
	cars[0].position = Vector2(637, 190)
	probe.call("moving it away")
	cars[0].position = crossing_position
	probe.call("moving it back")
	var other = cars[1]
	cars.erase(other)
	probe.call("removing the second car")
	cars.append(other)
	probe.call("adding it again")
	other.position = crossing_position + Vector2(6, 0)
	other.road = cars[0].road
	probe.call("a different car on the crossing with the same car count")
	var kept = cars[0]
	cars[0] = other
	cars[1] = kept
	probe.call("swapping the cars in the list")
	var save := Main.WorldStore.capture(_world)
	Main.WorldStore.restore(_world, save)
	train = _world._trains[0]
	probe.call("restoring a saved world")
	_check(seen.mismatches == 0, "Crossing presence answers match the full scan after external changes (%d differences)" % seen.mismatches)
	_check(held_on, "Presence test places a car on the crossing so the train is held back (not a vacuous comparison)")


## RoadNetwork.lane_frame is the allocation-free twin of sample_lane: the same
## position and heading, bit for bit, on every edge in both directions, at both
## ends, beyond them (clamped), on a closed road, in sharp bends and at joints.
func _lane_frame_equivalence() -> void:
	await _fresh()
	_world._roads.replace([
		PackedVector2Array([Vector2(150, 200), Vector2(1100, 200)]),
		PackedVector2Array([Vector2(600, 100), Vector2(600, 600)]),
		PackedVector2Array([Vector2(200, 400), Vector2(400, 400), Vector2(450, 470), Vector2(380, 520), Vector2(300, 460), Vector2(200, 400)]),
		PackedVector2Array([Vector2(700, 300), Vector2(800, 320), Vector2(805, 330), Vector2(900, 500), Vector2(1100, 520)])])
	var network = _world._roads.network
	var compared := 0
	var identical := true
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for edge in network.edges.size():
		var length: float = network.edges[edge].length
		var distances: Array = [-5.0, 0.0, 0.001, length * 0.5, length - 0.001, length, length + 7.0]
		for i in 20: distances.append(rng.randf_range(0.0, length))
		for direction in [1, -1]:
			for distance in distances:
				var old: Dictionary = network.sample_lane(edge, direction, distance)
				var frame: Transform2D = network.lane_frame(edge, direction, distance)
				compared += 1
				if frame.origin != old.position or frame.x != old.direction: identical = false
	_check(compared > 200 and network.edges.size() >= 6, "Lane frame comparison covers many edges, both directions and the closed road (%d samples on %d edges)" % [compared, network.edges.size()])
	_check(identical, "lane_frame gives exactly the position and heading of sample_lane")


func _car_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	for point in [Vector2(360, 443), Vector2(520, 443), Vector2(800, 417), Vector2(960, 417)]:
		_tool(Action.CAR)
		_stroke([point])
	_check(_world._cars.size() == 4, "Both road directions accept multiple personal cars")
	_check(_advance_cars(18), "Opposing cars pass and queue safely through repeated dead-end turns")
	var leader = _world._cars[0]
	leader.stopped = true
	_check(_advance_cars(5), "Following cars stop behind parked traffic instead of overlapping")
	var queued_positions: Array = _world._cars.map(func(car): return car.position)
	var queued_save := Main.WorldStore.capture(_world)
	await _fresh()
	Main.WorldStore.restore(_world, queued_save)
	var stable_queue := true
	for i in queued_positions.size(): stable_queue = stable_queue and _world._cars[i].position.distance_to(queued_positions[i]) < 0.01
	_check(stable_queue, "Reload preserves exact queued car positions after collision rollback instead of advancing saved lane offsets")
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(180, 350), Vector2(1100, 350)])
	_stroke([Vector2(650, 130), Vector2(650, 550)])
	for point in [Vector2(350, 363), Vector2(637, 220), Vector2(950, 337)]:
		_tool(Action.CAR)
		_stroke([point])
	for i in _world._cars.size(): _world._cars[i].choice = i
	var changed_road := false
	var safe := true
	for i in 720:
		safe = _advance_cars(1.0 / 60) and safe
		changed_road = changed_road or _world._cars.any(func(car): return not car.turn.is_empty() and car.turn.road != car.road)
	_check(changed_road and safe, "Cars choose connected junction exits and turn without crossing each other")
	_check(_world._cars.all(func(car): return car.road >= 0), "Junctions keep all cars attached to road network")
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.ROAD)
	_stroke([Vector2(650, 130), Vector2(650, 550)])
	_tool(Action.CAR)
	_stroke([Vector2(637, 190)])
	var car = _world._cars[0]
	_tool(Action.TRAIN)
	_stroke([Vector2(500, 350)])
	var train = _world._trains[0]
	train.set_process(false)
	train.honk()
	var gate = _world._roads.crossings[0].feature
	gate._process(1)
	_advance_cars(3)
	_check(car.position.y <= 283.1 and car.waiting and gate.approaching, "Car stops before approaching train and lowered barrier")
	var crossed := false
	for i in 600:
		train._process(1.0 / 60)
		gate._process(1.0 / 60)
		_world._traffic.step(1.0 / 60)
		crossed = crossed or car.position.y > 400
	_check(crossed, "Car resumes after whole train clears and barrier opens")
	train.park_at(590 - train.track.points[0].x)
	car.road = 0
	car.offset = 220
	car.direction = 1
	car.turn = {}
	car.stopped = true
	_world._traffic.adopt_network()
	train.honk()
	var waited := false
	for i in 240:
		train._process(1.0 / 60)
		gate._process(1.0 / 60)
		_world._traffic.step(1.0 / 60)
		waited = waited or train._speed < 0.01 and not train.stopped
	_check(waited and car.stopped and car.position.distance_to(_world._roads.crossings[0].position) >= 42 and train.cars[0].position.x > 700, "Car stopped on crossing clears railway before parking and train waits safely")
	train.park_at(590 - train.track.points[0].x)
	car.road = 0
	car.offset = 220
	car.direction = 1
	car.turn = {}
	car.stopped = true
	_world._traffic.adopt_network()
	_tool(Action.ROAD_ERASE)
	_stroke([car.position])
	train.honk()
	var head: float = train._head
	train._process(0.25)
	_check(car.road == -1 and train._head > head, "Erasing the road and its crossing releases train even with a detached car left on railway")
	_tool(Action.CAR)
	_stroke([car.position, Vector2(637, 500)])
	train._process(1)
	_check(car.road >= 0 and train._head > head, "Detached car can return to remaining road while train continues")
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_tool(Action.ROAD)
	_stroke([Vector2(300, 200), Vector2(1000, 480)])
	_world._place_car(Vector2(500, 292))
	car = _world._cars[0]
	car.offset = _world._roads.network.curves[0].get_closest_offset(Vector2(675, 350) + Vector2(700, 280).normalized() * 80)
	car.stopped = true
	_world._traffic.adopt_network()
	var occupied: bool = _world._traffic._on_crossing(car)
	var before: Vector2 = car.position
	_world._traffic.step(0.25)
	_check(occupied and before.distance_to(Vector2(675, 350)) > 42 and car.position.distance_to(before) > 0.1, "Shallow crossing protects car body along actual rails beyond a circular intersection marker")
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	var loop: Array = []
	for i in 25: loop.append(Vector2(600, 340) + Vector2.from_angle(TAU * i / 24.0) * 160)
	_stroke(loop)
	_world._place_car(Vector2(760, 353))
	var loop_car = _world._cars[0]
	_check(_advance_cars(16) and loop_car.direction != 0 and not loop_car.stopped and loop_car.road == 0, "Closed road loops continue across seam in same traffic direction")


func _crossing_gate_alignment() -> void:
	for angles in [Vector2(0, 0.35), Vector2(0.7, 0.8), Vector2(-0.9, -0.35), Vector2(0.4, PI * 0.5)]:
		await _fresh()
		_world._traffic.set_process(false)
		var center := Vector2(640, 360)
		var rail := Vector2.from_angle(angles.x)
		var axis := Vector2.from_angle(angles.x + angles.y)
		var track := Main.Track.new()
		track.add_point(center - rail * 1000)
		track.add_point(center + rail * 1000)
		track.finalize()
		_world._track_layer.add_child(track)
		_world._tracks.append(track)
		_world._roads.replace([PackedVector2Array([center - axis * 650, center + axis * 650])])
		var gate = _world._roads.crossings[0].feature
		gate.set_process(false)
		gate.barrier = 1
		var aligned := true
		for side in [-1, 1]:
			var post: Vector2 = gate.crossing_post(side)
			var arm: Vector2 = gate.barrier_arm(side)
			var normal: Vector2 = gate.road_direction.orthogonal()
			aligned = aligned and absf(arm.y) < 0.01 and absf(post.y) > Main.Track.BED_HALF
			# A lowered arm must span both shoulders, even on an oblique road.
			aligned = aligned and absf(absf((post - gate.road_origin).dot(normal)) - 31) < 0.1
			aligned = aligned and absf(absf((post + arm - gate.road_origin).dot(normal)) - 31) < 0.1
		_check(aligned, "Closed gates follow rotated rails and span the full road at " + str(angles))
		for kind in ["car", "bus"]:
			for direction in [-1, 1]:
				var car := Main.RoadCar.new()
				car.world = _world
				car.kind = kind
				car.road = 0
				car.direction = direction
				car.offset = 650 - direction * 450
				_world.add_child(car)
				_world._cars.append(car)
			_world._traffic.adopt_network()
			gate.barrier = 1
			_advance_cars(7)
			for car in _world._cars:
				var side: int = -car.direction
				var post: Vector2 = gate.crossing_post(side)
				var position: Vector2 = gate.to_local(car.position)
				var forward := Vector2.from_angle(car.rotation - gate.global_rotation)
				var body_reach: float = car.body_half_length() * absf(forward.y) + 9 * absf(forward.x)
				var gap: float = (position.y - post.y) * signf(side * gate.road_direction.y) - body_reach
				_check(car.waiting and gap > 0, "Both directions stop the entire " + kind + " behind the oblique gate at " + str(angles))
			gate.barrier = 0
			_advance_cars(7)
			for car in _world._cars:
				_check((car.offset - 650) * car.direction > 100, kind + " resumes through the open crossing at " + str(angles))
				car.queue_free()
			_world._cars.clear()


func _close_crossing_traffic() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	for y in [300, 400]: _stroke([Vector2(200, y), Vector2(1100, y)])
	_world._roads.replace([PackedVector2Array([Vector2(600, 100), Vector2(600, 600)])])
	_world._place_car(Vector2(587, 180))
	var car = _world._cars[0]
	var gates: Array = _world._roads.crossings.map(func(c): return c.feature)
	for gate in gates: gate.set_process(false)
	gates[1].barrier = 1
	_check(_world._traffic._blocks.size() == 1, "Nearby crossings share one protected road block")
	_advance_cars(2)
	_check(car.waiting and car.position.y < 234, "Closed second crossing holds incoming car before first railway")
	car.offset = 420
	car.direction = -1
	_world._traffic.adopt_network()
	gates[1].barrier = 0
	gates[0].barrier = 1
	_advance_cars(2)
	_check(car.waiting and car.position.y > 466, "Shared crossing block protects opposite traffic direction too")
	for gate in gates: gate.barrier = 0
	car.offset = 233
	car.direction = 1
	car.stopped = true
	_world._traffic.adopt_network()
	for i in 2:
		var train = Main.Train.new()
		train.network = _world._network
		train.setup(_world._tracks[i], Color.RED, 0)
		_world._train_layer.add_child(train)
		_world._trains.append(train)
		train.park_at(340 + i * 10)
		train.set_stopped(false)
		train.set_process(false)
	for gate in gates: gate._process(1)
	var safe := true
	var largest_step := 0.0
	for i in 240:
		for train in _world._trains: train._process(1.0 / 60)
		for gate in gates: gate._process(1.0 / 60)
		var previous: Vector2 = car.position
		_world._traffic.step(1.0 / 60)
		largest_step = maxf(largest_step, previous.distance_to(car.position))
		safe = safe and _world._traffic.clear_pose(car, car.position, car.rotation)
	_check(safe and largest_step < 2, "Trapped car clears nearby crossings continuously without driving through either train")
	_check(car.stopped and car.position.y > 455 and _world._trains.all(func(train): return train.cars[0].position.x > 800), "Existing mutual wait resolves and pause request applies only after whole crossing block clears")
	var parked: Vector2 = car.position
	_advance_cars(1)
	_check(car.position == parked, "Car keeps requested pause after leaving grouped crossings")
	# A parked exit queue must not draw another car into the railway block.
	for train in _world._trains:
		train.park_at(850)
		train.set_stopped(true)
	for gate in gates:
		gate.approaching = false
		gate.barrier = 0
	car.offset = 367
	_world._traffic.adopt_network()
	_world._place_car(Vector2(587, 180))
	var follower = _world._cars[-1]
	_advance_cars(3)
	_check(follower != car and follower.waiting and follower.position.y < 234, "Occupied far exit holds cars outside both crossings")
	await _fresh()
	_world._traffic.set_process(false)
	for x in [500, 600]: _stroke([Vector2(x, 150), Vector2(x, 500)])
	var loop := PackedVector2Array([Vector2(550, 300), Vector2(1000, 300), Vector2(1000, 650), Vector2(100, 650), Vector2(100, 300), Vector2(550, 300)])
	_world._roads.replace([loop])
	_world._place_car(Vector2(750, 287))
	car = _world._cars[0]
	for crossing in _world._roads.crossings:
		crossing.feature.set_process(false)
		crossing.feature.barrier = 1
	_check(_world._traffic._blocks.size() == 1 and _world._traffic._blocks[0].end > _world._roads.network.curves[0].get_baked_length(), "Crossing block merges across closed road seam")
	var forward_limit: float = _world._traffic._crossing_limit(car)
	car.offset = _world._roads.network.curves[0].get_baked_length() - 200
	car.direction = 1
	_world._traffic.adopt_network()
	var reverse_limit: float = _world._traffic._crossing_limit(car)
	_check(forward_limit > 0 and forward_limit < 100 and reverse_limit > 0 and reverse_limit < 100, "Loop-seam block stops either lane at correct outer approach")
	# Derived traffic repair leaves stored road geometry and car binding intact.
	var expected_roads: Array = _world._roads.paths.duplicate()
	var data := Main.WorldStore.capture(_world)
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._roads.paths == expected_roads and _world._cars[0].road == 0 and _world._traffic._blocks.size() == 1, "Reload rebuilds crossing groups without changing canonical road paths or schema")
	await _crossing_turn_retreat()


func _crossing_turn_retreat() -> void:
	await _fresh()
	var traffic = _world._traffic
	traffic.set_process(false)
	var track := Main.Track.new()
	track.add_point(Vector2(640, 100))
	track.add_point(Vector2(640, 660))
	track.finalize()
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._roads.replace([PackedVector2Array([Vector2(340, 400), Vector2(920, 400)]),
		PackedVector2Array([Vector2(630, 400), Vector2(630, 170)])])
	var gate = _world._roads.crossings[0].feature
	gate.set_process(false)
	var bus := Main.RoadCar.new()
	bus.world = _world
	bus.kind = "bus"
	bus.road = 0
	bus.offset = 250
	bus.choice = 2  # Select the straight exit through the junction after retreating.
	_world.add_child(bus)
	_world._cars.append(bus)
	traffic.adopt_network()
	var node: int = _world._roads.network.edges[bus.edge].to
	bus.turn = traffic._plan(bus, node, traffic._trim(bus.edge, node))
	bus.turn.distance = 10.0
	bus.turn_curve = Main.RoadCar.curve_from(bus.turn.points)
	bus.pose()
	_world._place_car(Vector2(540, 413))
	var behind = _world._cars[-1]
	behind.stopped = true
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(_world._tracks[0], Color.RED, 0)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.park_at(275)
	train.set_stopped(false)
	train.set_process(false)
	_check(traffic.train_crossing_limit(train) == 0, "Bus part way through a turn holds an approaching locomotive")
	var left_turn := false
	var safe := true
	var farthest_back := bus.position.x
	var dt := 1.0 / 60
	for i in 720:
		if i == 240:
			_check(behind != bus and bus.crossing_retreat and absf(bus.position.x - 590) < 1, "Bus leaves room for the car behind it while backing away")
			_world._cars.erase(behind)
			behind.queue_free()
		var previous := bus.position
		train._process(dt)
		gate._process(dt)
		traffic.step(dt)
		farthest_back = minf(farthest_back, bus.position.x)
		left_turn = left_turn or (bus.position.x < 590 and bus.turn.is_empty())
		safe = safe and traffic._crossing_body_clear(bus.position, bus.rotation, train, bus) and previous.distance_to(bus.position) < 2.0
	_check(left_turn and farthest_back < 580, "Bus safely backs out of the turn and along its own lane until the crossing block is clear")
	_check(safe and train.cars[0].position.y > 470 and bus.position.x > 690, "Train passes the waiting bus and the bus then crosses without overlap or a jump")


func _short_junction_gridlock() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/short_bridge_junction.json"))
	var roads: Array = []
	for path in fixture.roads:
		var points := PackedVector2Array()
		for point in path: points.append(Vector2(point[0], point[1]))
		roads.append(points)
	_world._streams.replace([PackedVector2Array([Vector2(650, 180), Vector2(650, 320)])])
	_world._roads.replace(roads)
	_check(_world._roads.network.nodes.filter(func(node): return node.ports.size() == 3).size() == 2 and not _world._roads.bridges.is_empty(), "Bridge-junction fixture retains two nearby T junctions and automatic road bridge")
	for record in fixture.cars:
		var car = Main.RoadCar.new()
		car.world = _world
		_world.add_child(car)
		var state: Dictionary = record.duplicate(true)
		state.merge({"position": Vector2.ZERO, "rotation": 0.0, "stopped": false, "color": Main.TRAIN_COLORS[_world._cars.size() % Main.TRAIN_COLORS.size()]})
		if not state.turn.is_empty():
			var points := PackedVector2Array()
			for point in state.turn.points: points.append(Vector2(point[0], point[1]))
			state.turn.points = points
		car.restore_motion(state)
		_world._cars.append(car)
	_world._traffic.adopt_network()
	var traveled: Array = []
	for car in _world._cars: traveled.append(0.0)
	var safe := true
	var largest_step := 0.0
	for frame in 720:
		var previous: Array = _world._cars.map(func(car): return car.position)
		var step_safe := _advance_cars(1.0 / 60)
		safe = step_safe and safe
		for i in _world._cars.size():
			var step: float = previous[i].distance_to(_world._cars[i].position)
			traveled[i] += step
			largest_step = maxf(largest_step, step)
	_check(traveled.all(func(distance): return distance > 80), "All six cars escape reported short-connector gridlock instead of waiting on each other")
	# Outer lanes travel farther than their centreline on curved approaches.
	_check(safe and largest_step < 3, "Dense turning traffic keeps physical clearance and moves continuously without teleporting")
	var saved := Main.WorldStore.capture(_world)
	var positions: Array = _world._cars.map(func(car): return car.position)
	await _fresh()
	Main.WorldStore.restore(_world, saved)
	var stable := Main.WorldStore.validate(saved)
	for i in positions.size(): stable = stable and _world._cars[i].position.distance_to(positions[i]) < 0.01
	_check(stable, "Restart preserves six-car poses and pending turns without serializing temporary waiting state")
	_world._traffic.set_process(false)
	for car in _world._cars: car.stopped = false
	traveled.fill(0.0)
	safe = true
	for frame in 720:
		var previous: Array = _world._cars.map(func(car): return car.position)
		safe = _advance_cars(1.0 / 60) and safe
		for i in _world._cars.size(): traveled[i] += previous[i].distance_to(_world._cars[i].position)
	_check(safe and traveled.all(func(distance): return distance > 80), "Restored dense traffic continues safely through repeated junction and dead-end turns")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 150)])])
	_world._place_car(Vector2(663, 290))
	var parked = _world._cars[0]
	parked.stopped = true
	var parked_at: Vector2 = parked.position
	_world._place_car(Vector2(550, 363))
	var arriving = _world._cars[1]
	arriving.choice = 0  # Preferred branch is blocked; straight exit stays clear.
	var safe_exit := _advance_cars(5)
	_check(safe_exit and arriving.position.x > 750 and parked.position == parked_at and parked.stopped, "Waiting driver selects free junction exit while respecting deliberately parked car")


func _near_endpoint_gridlock() -> void:
	# Reduced from the two cars stuck in the player's saved world. The last
	# point of this returning road misses its own centreline by 0.64 units.
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/near_endpoint_gridlock.json"))
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		var paths: Array = []
		for path in fixture.roads:
			var points := PackedVector2Array()
			for point in path: points.append(Vector2(point[0], point[1]))
			paths.append(points)
		_world._roads.replace(paths)
		var records: Array = fixture.cars.duplicate(true)
		if reverse_order: records.reverse()
		for record in records:
			var car := Main.RoadCar.new()
			car.world = _world
			_world.add_child(car)
			record.merge({"position": Vector2.ZERO, "rotation": 0.0, "stopped": false, "color": Color.RED, "turn": {}})
			car.restore_motion(record)
			_world._cars.append(car)
		_world._traffic.adopt_network()
		var saved := Main.WorldStore.capture(_world)
		var positions: Array = _world._cars.map(func(car): return car.position)
		await _fresh()
		Main.WorldStore.restore(_world, saved)
		_world._traffic.set_process(false)
		var stable := true
		for i in 2:
			stable = stable and _world._cars[i].position.distance_to(positions[i]) < 0.01
			_world._cars[i].stopped = false
		var network = _world._roads.network
		_check(stable and network.edges.size() == 2 and network.nodes.any(func(node): return node.ports.size() == 3), "Saved returning road reconnects at its nearly touching end without a tiny extra loop")
		var traveled := [0.0, 0.0]
		var smallest_gap := INF
		var largest_step := 0.0
		for frame in 600:
			var before: Array = _world._cars.map(func(car): return car.position)
			_world._traffic.step(1.0 / 60)
			for i in 2:
				var distance: float = before[i].distance_to(_world._cars[i].position)
				traveled[i] += distance
				largest_step = maxf(largest_step, distance)
			var first = _world._cars[0]
			smallest_gap = minf(smallest_gap, _world._traffic._car_gap(first.position, first.rotation, _world._cars[1], first))
			if traveled.all(func(distance): return distance > 100): break
		_check(traveled.all(func(distance): return distance > 100), "Both reported cars escape the near-endpoint junction in either processing order")
		_check(smallest_gap >= _world._traffic.TURN_GAP - 0.01 and largest_step < 3, "Tighter recovery turns retain full physical clearance and continuous motion")


func _stalled_reservation(reverse_order := false) -> Dictionary:
	await _fresh()
	_world._traffic.set_process(false)
	# Minimal geometry from the reported scene: a 6.6-unit seam ends at a T.
	var original_roads := [
		PackedVector2Array([Vector2(500, 300), Vector2(487.059, 305.182), Vector2(473.846, 309.631), Vector2(460.393, 313.411), Vector2(220, 360)]),
		PackedVector2Array([Vector2(500, 300), Vector2(512.109, 293.962), Vector2(524.507, 291.088), Vector2(537.193, 292.812), Vector2(900, 440)]),
		PackedVector2Array([Vector2(505.912, 297.052), Vector2(507.181, 310.704), Vector2(506.570, 324.415), Vector2(504.290, 338.137), Vector2(450, 580)])]
	_world._roads.replace(original_roads)
	var records := [{"road": 1, "offset": 4.6245, "direction": 1, "choice": 123}, {"road": 2, "offset": 40.0, "direction": -1, "choice": 2}]
	if reverse_order: records.reverse()
	for record in records:
		record.merge(Main.Roads.Geometry.remap(_world._roads.paths, original_roads, record.road, record.offset, record.direction), true)
		var car = Main.RoadCar.new()
		car.world = _world
		_world.add_child(car)
		record.merge({"position": Vector2.ZERO, "rotation": 0.0, "stopped": false, "color": Color.RED, "turn": {}})
		car.restore_motion(record)
		_world._cars.append(car)
	_world._traffic.adopt_network()
	var inside = _world._cars[1 if reverse_order else 0]
	var owner = _world._cars[0 if reverse_order else 1]
	var edge: Dictionary = _world._roads.network.edges[inside.edge]
	var node: int = edge.to if inside.direction > 0 else edge.from
	_world._traffic._owners[node] = owner
	return {"inside": inside, "owner": owner, "node": node}


func _junction_yield_recovery() -> void:
	for reverse_order in [false, true]:
		var state := await _stalled_reservation(reverse_order)
		var poses: Array = _world._cars.map(func(car): return car.position)
		_world.set_simulation_paused(true)
		_world._traffic.step(10)
		_check(_world._cars.all(func(car): return car.wait_seconds == 0), "Paused traffic cannot age a stall or transfer a reservation")
		_world.set_simulation_paused(false)
		_advance_cars(0.75)
		_check(_world._traffic._owners[state.node] == state.owner and _world._cars[0].position.distance_to(poses[0]) < 0.01,
			"Recovery preserves ordinary short waits before attempting a yield")
		var traveled := [0.0, 0.0]
		var safe := true
		var largest_step := 0.0
		for frame in 600:
			var previous: Array = _world._cars.map(func(car): return car.position)
			safe = _advance_cars(1.0 / 60) and safe
			for i in 2:
				var distance: float = _world._cars[i].position.distance_to(previous[i])
				traveled[i] += distance
				largest_step = maxf(largest_step, distance)
		_check(traveled.all(func(distance): return distance > 100), "Both cars escape short-seam reservation deadlock regardless of vehicle iteration order")
		_check(safe and largest_step < 3, "Yielding recovery keeps collision clearance and continuous motion instead of teleporting")
	var state := await _stalled_reservation()
	state.owner.stopped = true
	var parked: Vector2 = state.owner.position
	_advance_cars(4)
	_check(state.owner.position == parked and state.owner.stopped and not _world._traffic._owners.values().has(state.owner),
		"A reservation holder stopped by a tap stays parked but gives the junction back")
	state.owner.stopped = false
	_advance_cars(8)
	_check(state.owner.position.distance_to(parked) > 80 and not state.inside.waiting, "Traffic recovers normally after manually stopped owner is released")
	state.inside.wait_seconds = 10
	state.inside.waiting = true
	_world._traffic.adopt_network()
	_check(state.inside.wait_seconds == 0 and not state.inside.waiting, "Rebuilding the road network discards stale stall age with old reservations")
	# Acute junction with a gentle bend on the leaving road: a waiting bus on the
	# side approach stops at GAP against the leaving bus's flank, whose forward
	# arc dips slightly below GAP (still above TURN_GAP) before clearing.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([
			PackedVector2Array([Vector2(460, 48), Vector2(350, 30), Vector2(284, 44), Vector2(240, 92), Vector2(234, 352)]),
			PackedVector2Array([Vector2(240, 92), Vector2(241, 45), Vector2(243.5, 22), Vector2(242, -30), Vector2(240, -240)])])
		var records := [
			{"kind": "bus", "road": 1, "offset": 52.0, "direction": 1, "choice": 7, "stopped": true},
			{"kind": "bus", "road": 0, "offset": 120.0, "direction": 1, "choice": 11, "stopped": false}]
		if reverse_order: records.reverse()
		for record in records:
			var bus := Main.RoadCar.new()
			bus.world = _world
			_world.add_child(bus)
			record.merge({"position": Vector2.ZERO, "rotation": 0.0, "color": Color.ORANGE, "turn": {}})
			bus.restore_motion(record)
			_world._cars.append(bus)
		_world._traffic.adopt_network()
		var leaving = _world._cars[1 if reverse_order else 0]
		var waiting_bus = _world._cars[0 if reverse_order else 1]
		# Let the approaching bus pull all the way up to the stopped leaving bus.
		_advance_cars(2.0)
		var grazed_gap: float = _world._traffic._car_gap(leaving.position, leaving.rotation, waiting_bus, leaving)
		leaving.stopped = false
		var traveled := [0.0, 0.0]
		var smallest_gap := INF
		var safe := true
		var largest_step := 0.0
		var saw_narrow_pass := false
		for frame in 360:
			var before: Array = _world._cars.map(func(car): return car.position)
			var before_rot: float = leaving.rotation
			var before_gap: float = _world._traffic._car_gap(leaving.position, leaving.rotation, waiting_bus, leaving)
			safe = _advance_cars(1.0 / 60) and safe
			for i in 2:
				var d: float = before[i].distance_to(_world._cars[i].position)
				traveled[i] += d
				largest_step = maxf(largest_step, d)
			var after_gap: float = _world._traffic._car_gap(leaving.position, leaving.rotation, waiting_bus, leaving)
			if not saw_narrow_pass and after_gap < _world._traffic.GAP and after_gap < before_gap - 0.0001 and leaving.position.distance_to(before[1 if reverse_order else 0]) > 0.01:
				var prev_pos: Vector2 = before[1 if reverse_order else 0]
				var list_rejects: bool = not _world._traffic.clear_pose(leaving, leaving.position, leaving.rotation, prev_pos, before_rot, false)
				var list_allows: bool = _world._traffic.clear_pose(leaving, leaving.position, leaving.rotation, prev_pos, before_rot, true)
				_world._traffic._build_spacing_grid()
				var grid_rejects: bool = not _world._traffic.clear_pose(leaving, leaving.position, leaving.rotation, prev_pos, before_rot, false)
				var grid_allows: bool = _world._traffic.clear_pose(leaving, leaving.position, leaving.rotation, prev_pos, before_rot, true)
				_world._traffic._clear_spacing_grid()
				saw_narrow_pass = list_rejects and list_allows and grid_rejects and grid_allows
			smallest_gap = minf(smallest_gap, after_gap)
		_check(saw_narrow_pass and grazed_gap < _world._traffic.GAP + 1.0 and smallest_gap < _world._traffic.GAP and traveled.all(func(distance): return distance > 100) and safe and smallest_gap >= _world._traffic.TURN_GAP - 0.01 and largest_step < 3,
			"Leaving bus clears a side-grazing waiting bus on a gently curved acute junction without deadlocking (list and grid)")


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
func _junction_order(cars: Array, seconds: float, frame := 1.0 / 60) -> Dictionary:
	var order: Array = []
	var safe := true
	var largest_step := 0.0
	var harshest_brake := 0.0
	var steps: Array = cars.map(func(_car): return 0.0)
	var giving_way := -1.0
	var standoff := INF
	var claimed := INF
	for i in roundi(seconds / frame):
		var before: Array = cars.map(func(car): return car.position)
		if frame > 1.5 / 60: _world._traffic.run_frame(frame)
		else: _world._traffic.step(frame)
		for car in _world._cars: safe = safe and _world._traffic.clear_pose(car, car.position, car.rotation)
		if giving_way < 0.0 and cars.any(func(car): return car.priority_since >= 0.0): giving_way = i * frame
		if giving_way >= 0.0 and claimed == INF and _world._traffic._owners.values().any(func(owner): return owner in cars): claimed = (i + 1) * frame - giving_way
		for c in cars.size():
			var step: float = before[c].distance_to(cars[c].position)
			largest_step = maxf(largest_step, step)
			if cars[c] in order: continue
			# The step that enters the turn ends at the stop line; skip it.
			if not cars[c].turn.is_empty():
				order.append(cars[c])
				if order.size() == 1 and giving_way >= 0.0: standoff = (i + 1) * frame - giving_way
			else: harshest_brake = maxf(harshest_brake, steps[c] - step)
			steps[c] = step
		if order.size() == cars.size(): break
	return {"order": order, "safe": safe, "largest_step": largest_step, "harshest_brake": harshest_brake, "standoff": standoff, "claimed": claimed}


func _junction_right_of_way() -> void:
	# Each arm's car starts 150 units before the junction: they arrive together.
	var layouts := {
		"T": [PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])],
		"X": [PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 650)])]}
	for layout in layouts:
		var south_offset := 150.0 if layout == "T" else 400.0
		for variant in ["cars", "reversed", "bus"]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(layouts[layout])
			# From the west heading east, the south arm is on the right.
			var west: Node2D
			var south: Node2D
			if variant == "reversed":
				south = _junction_car(1, south_offset, -1)
				west = _junction_car(0, 300.0, 1)
			else:
				west = _junction_car(0, 300.0, 1)
				south = _junction_car(1, south_offset, -1, "bus" if variant == "bus" else "car")
			_world._traffic.adopt_network()
			var result := _junction_order([west, south], 8.0)
			_check(result.order == [south, west], "%s junction (%s): the vehicle from the right goes first" % [layout, variant])
			_check(result.safe and result.largest_step < 3 and result.harshest_brake < 0.1,
				"%s junction (%s): the car giving way brakes smoothly and keeps clearance" % [layout, variant])
	# All four arms taken: everyone has someone on the right, so the longest
	# waiting car goes after a short pause and the rest follow without a stall.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(layouts.X)
		var records := [[0, 300.0, 1], [0, 600.0, -1], [1, 100.0, 1], [1, 400.0, -1]]
		if reverse_order: records.reverse()
		var cars: Array = []
		for i in records.size(): cars.append(_junction_car(records[i][0], records[i][1], records[i][2], "bus" if i == 2 else "car", 3 + i * 17))
		_world._traffic.adopt_network()
		var started := _junction_order(cars, 4.0)
		var result := _junction_order(cars.filter(func(car): return car not in started.order), 10.0)
		_check(started.order.size() >= 1, "Four-way standoff: one vehicle starts within a few seconds")
		_check(started.order.size() + result.order.size() == 4 and started.safe and result.safe and maxf(started.largest_step, result.largest_step) < 3,
			"Four-way standoff: all four vehicles cross one at a time and traffic does not freeze")
	# One arm arrives a step or a few steps before the others, at full and at slow
	# frame steps: the patience rule must still pick one driver, not wait for the
	# 4.5 s give-up while processing order makes the waits leapfrog.
	var all_prompt := true
	var all_safe := true
	for frame in [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]:
		for early in [1.3, 6.0]:
			for shifted in 4:
				await _fresh()
				_world._traffic.set_process(false)
				_world._roads.replace(layouts.X)
				var records := [[0, 300.0, 1], [0, 600.0, -1], [1, 100.0, 1], [1, 400.0, -1]]
				var cars: Array = []
				for i in records.size():
					var offset: float = records[i][1] + early * records[i][2] * (1 if i == shifted else 0)
					cars.append(_junction_car(records[i][0], offset, records[i][2], "car", 3 + i * 17))
				_world._traffic.adopt_network()
				var started := _junction_order(cars, 5.0, frame)
				var rest := _junction_order(cars.filter(func(car): return car not in started.order), 10.0, frame)
				all_prompt = all_prompt and started.order.size() >= 1 and started.claimed < 2.0 and started.standoff < 3.0
				all_safe = all_safe and started.safe and rest.safe and started.order.size() + rest.order.size() == 4
	_check(all_prompt, "Four-way standoff with one arm a step or a few steps early: one driver takes the junction within 2 s and starts within 3 s at fine and slow frame steps")
	_check(all_safe, "Staggered four-way standoffs clear every arm safely at fine and slow frame steps")
	# A car from the right that the child stopped by tapping does not hold anyone.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(layouts.T)
	var stopped_right := _junction_car(1, 70.0, -1)
	var through := _junction_car(0, 300.0, 1)
	_world._traffic.adopt_network()
	stopped_right.stopped = true
	stopped_right.priority_since = 0.0  # A stale wait from before the tap is dropped.
	var parked_at: Vector2 = stopped_right.position
	var passed := _junction_order([through], 3.0)
	_check(passed.order == [through] and stopped_right.position == parked_at and stopped_right.priority_since < 0.0,
		"A car stopped by a tap on the right does not make others wait and forgets its old wait")
	# A skewed Y junction: from the west, the branch leaving down-left is on the right.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(450, 600)])])
		var west: Node2D
		var branch: Node2D
		if reverse_order:
			branch = _junction_car(1, 150.0, -1)
			west = _junction_car(0, 300.0, 1)
		else:
			west = _junction_car(0, 300.0, 1)
			branch = _junction_car(1, 150.0, -1)
		_world._traffic.adopt_network()
		var result := _junction_order([west, branch], 8.0)
		_check(result.order == [branch, west] and result.safe, "Skewed Y junction: the car from the slanted arm on the right goes first (%s)" % ("reversed" if reverse_order else "listed"))
	# The pair rule also holds when the game runs at the slow-frame step.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(layouts.X)
	var slow_west := _junction_car(0, 300.0, 1)
	var slow_south := _junction_car(1, 400.0, -1)
	_world._traffic.adopt_network()
	var slow := _junction_order([slow_west, slow_south], 8.0, _world._traffic.SLOW_FRAME_STEP)
	_check(slow.order == [slow_south, slow_west] and slow.safe, "X junction at the slow-frame step: the vehicle from the right goes first")


const SIGN_WEST := Vector2(-1, 0)
const SIGN_EAST := Vector2(1, 0)
const SIGN_NORTH := Vector2(0, -1)
const SIGN_SOUTH := Vector2(0, 1)


func _sign_layout(layout: String) -> Array:
	var cross := PackedVector2Array([Vector2(650, 100), Vector2(650, 650)])
	return [PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), cross if layout == "X" else PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])]


func _sign_node() -> int:
	return Main.Roads.Signs.junction_at(_world._roads.network, Vector2(650, 350), 8)


## Whether the main road of the junction runs between arms pointing along a and b.
func _main_is(node: int, a: Vector2, b: Vector2) -> bool:
	var sign = _world._roads.sign_nodes.get(node)
	if sign == null: return false
	var axes: PackedVector2Array = Main.Roads.Signs.arms(_world._roads.network, node)
	var first: Vector2 = axes[sign.main[0]]
	var second: Vector2 = axes[sign.main[1]]
	return (first.dot(a) > 0.9 and second.dot(b) > 0.9) or (first.dot(b) > 0.9 and second.dot(a) > 0.9)


## Taps the main-road sign until it runs between a and b.
func _choose_main(node: int, a: Vector2, b: Vector2) -> bool:
	for i in 7:
		_world._roads.apply_sign(node, "main")
		if _main_is(node, a, b): return true
	return false


func _sign_step(frame: float) -> void:
	if frame > 1.5 / 60: _world._traffic.run_frame(frame)
	else: _world._traffic.step(frame)


func _junction_signs() -> void:
	var Signs = Main.Roads.Signs
	# Choosing signs: only the main pair cycles, the others are always minor.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var node := _sign_node()
	_check(node >= 0 and Signs.junction_at(_world._roads.network, Vector2(400, 350), 40) < 0, "Only the point of a junction takes a sign, not a plain road")
	_world._roads.apply_sign(node, "main")
	_check(_main_is(node, SIGN_WEST, SIGN_EAST), "T junction: the first main road is the straight one")
	var kinds: Array = _world.world_state.road_sign_marks.map(func(mark): return mark.kind)
	_check(kinds.count("main") == 2 and kinds.count("yield") == 1 and kinds.size() == 3, "T junction: two main signs and one give-way sign on the side road")
	_world._roads.apply_sign(node, "main")
	var second := _main_is(node, SIGN_WEST, SIGN_SOUTH) or _main_is(node, SIGN_EAST, SIGN_SOUTH)
	var second_pair: Array = _world._roads.sign_nodes[node].main.duplicate()
	_world._roads.apply_sign(node, "main")
	var third := _main_is(node, SIGN_WEST, SIGN_SOUTH) or _main_is(node, SIGN_EAST, SIGN_SOUTH)
	var both_bent: bool = second and third and _world._roads.sign_nodes[node].main != second_pair
	_world._roads.apply_sign(node, "main")
	_check(both_bent and _main_is(node, SIGN_WEST, SIGN_EAST) and _world._roads.signs.size() == 1, "T junction: further taps visit both bent main roads and return to the straight one")
	_world._roads.apply_sign(node, "stop")
	kinds = _world.world_state.road_sign_marks.map(func(mark): return mark.kind)
	_check(kinds.count("stop") == 1 and kinds.count("main") == 2 and _main_is(node, SIGN_WEST, SIGN_EAST), "STOP replaces give way on the side road and keeps the main road")
	_world._roads.apply_sign(node, "stop")
	_check(_world.world_state.road_sign_marks.any(func(mark): return mark.kind == "yield"), "A second STOP tap returns the side road to give way")
	_world._roads.apply_sign(node, "erase")
	_check(_world._roads.signs.is_empty() and _world.world_state.road_sign_marks.is_empty() and not _world._roads.apply_sign(node, "erase"), "The sign eraser removes every sign of the junction")
	_world._roads.apply_sign(node, "stop")
	_check(_main_is(node, SIGN_WEST, SIGN_EAST) and _world._roads.sign_nodes[node].stop, "STOP on an unsigned junction also lays the straightest main road")
	await _fresh()
	_world._roads.replace(_sign_layout("X"))
	node = _sign_node()
	_world._roads.apply_sign(node, "main")
	var first_straight := _main_is(node, SIGN_WEST, SIGN_EAST) or _main_is(node, SIGN_NORTH, SIGN_SOUTH)
	_world._roads.apply_sign(node, "main")
	var second_straight := _main_is(node, SIGN_WEST, SIGN_EAST) or _main_is(node, SIGN_NORTH, SIGN_SOUTH)
	_world._roads.apply_sign(node, "main")
	var then_bent := not (_main_is(node, SIGN_WEST, SIGN_EAST) or _main_is(node, SIGN_NORTH, SIGN_SOUTH))
	_check(first_straight and second_straight and then_bent, "X junction: both straight main roads come first, then the bent ones")
	var pairs := {}
	for i in 6:
		var sign = _world._roads.sign_nodes[node]
		pairs[[mini(sign.main[0], sign.main[1]), maxi(sign.main[0], sign.main[1])]] = true
		_world._roads.apply_sign(node, "main")
	_check(pairs.size() == 6 and _world.world_state.road_sign_marks.filter(func(mark): return mark.kind == "main").size() == 2, "X junction: six taps visit all six main roads, always exactly two main arms")
	# A side road gives way to the main road even when that comes from its left.
	# West starts nearer: at 300 a bus hits the straight car's reserved path
	# before its stop line even on the unchanged baseline.
	for frame in [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]:
		for variant in ["cars", "reversed", "bus"]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("T"))
			_world._roads.apply_sign(_sign_node(), "main")
			var west: Node2D
			var south: Node2D
			if variant == "reversed":
				south = _junction_car(1, 150.0, -1)
				west = _junction_car(0, 390.0, 1)
			else:
				west = _junction_car(0, 390.0, 1)
				south = _junction_car(1, 150.0, -1, "bus" if variant == "bus" else "car")
			_world._traffic.adopt_network()
			_check(_aim(west, SIGN_EAST) and _aim(south, SIGN_WEST), "Both vehicles are directed to their intended roads")
			var result := _junction_order([west, south], 8.0, frame)
			_check(result.order == [west, south] and result.safe and result.harshest_brake < 0.15 * frame * 60,
				"Main road (%s, %.3f s step): the side road gives way to the main road from its left, braking smoothly" % [variant, frame])
	# Among side roads the right-hand rule stays: main road west-north, both
	# others minor; the car from the south has the east arm on its right.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("X"))
		_check(_choose_main(_sign_node(), SIGN_WEST, SIGN_NORTH), "A bent main road can be chosen")
		var east: Node2D
		var south: Node2D
		if reverse_order:
			south = _junction_car(1, 400.0, -1)
			east = _junction_car(0, 600.0, -1)
		else:
			east = _junction_car(0, 600.0, -1)
			south = _junction_car(1, 400.0, -1)
		_world._traffic.adopt_network()
		var result := _junction_order([east, south], 8.0)
		_check(result.order == [east, south] and result.safe, "Two side roads: the one with the other on its right gives way (%s)" % ("reversed" if reverse_order else "listed"))
	# Two cars on the main road do not apply the right-hand rule to each other:
	# from the west, the main road's south arm is on the right. Neither turns
	# left here (that rule has its own scenario).
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	_choose_main(_sign_node(), SIGN_WEST, SIGN_SOUTH)
	var main_west := _junction_car(0, 330.0, 1)
	var main_south := _junction_car(1, 400.0, -1)
	_world._traffic.adopt_network()
	_check(_aim(main_west, SIGN_EAST) and _aim(main_south, SIGN_EAST), "Bent main road: the cars can be sent straight on and right")
	var never_yielded := true
	for i in 90:
		_world._traffic.step(1.0 / 60)
		never_yielded = never_yielded and main_west.priority_since < 0.0 and main_south.priority_since < 0.0
	var crossed := _junction_order([main_west, main_south].filter(func(car): return car.turn.is_empty() and car.edge >= 0), 8.0)
	_check(never_yielded and crossed.safe, "On a bent main road neither car gives way to the other from the right")
	# STOP: a side car stops fully at the line for about a second even with no
	# traffic, braking smoothly, at fine and slow steps.
	for frame in [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("T"))
		_world._roads.apply_sign(_sign_node(), "stop")
		var alone := _junction_car(1, 250.0, -1)
		_world._traffic.adopt_network()
		var stood := -1.0
		var went := -1.0
		var harshest := 0.0
		var previous := 0.0
		var line: float = _world._roads.network.edges[alone.edge].length - _world._traffic._trim(alone.edge, _sign_node())
		for i in roundi(8.0 / frame):
			var before: Vector2 = alone.position
			_sign_step(frame)
			var moved: float = before.distance_to(alone.position)
			if alone.turn.is_empty(): harshest = maxf(harshest, previous - moved)
			previous = moved
			if stood < 0.0 and moved < 0.001 and alone.progress >= line - 0.6: stood = i * frame
			if went < 0.0 and not alone.turn.is_empty(): went = i * frame
			if went >= 0.0: break
		_check(stood > 0.0 and went - stood >= 0.95 - frame and went - stood <= 1.3 + frame and harshest < 0.15 * frame * 60,
			"STOP with no traffic: the car stands at the line about a second before it turns (%.3f s step: stood %.2f, went %.2f, brake %.2f)" % [frame, stood, went, harshest])
	# A steady stream on the main road: the side car waits, then takes its turn
	# after SIGN_GIVE_UP while main cars are still coming; nothing freezes. The
	# time does not depend on the order of cars or on the step.
	var starts: Array = []
	var all_safe := true
	var stream_left := true
	for setup in [[1.0 / 60, false], [1.0 / 60, true], [_world._traffic.SLOW_FRAME_STEP, false]]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(-1100, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])])
		_world._roads.apply_sign(_sign_node(), "main")
		var side := _junction_car(1, 150.0, -1)
		var stream: Array = []
		for i in 22: stream.append(_junction_car(0, 1700.0 - 52.0 * i, 1, "car", 5 + i * 7))
		if setup[1]: _world._cars.reverse()
		_world._traffic.adopt_network()
		for car in stream: _aim(car, SIGN_EAST)
		var started := -1.0
		var waiting_from := -1.0
		var frame: float = setup[0]
		for i in roundi(16.0 / frame):
			_sign_step(frame)
			for car in _world._cars: all_safe = all_safe and _world._traffic.clear_pose(car, car.position, car.rotation)
			if waiting_from < 0.0 and side.priority_since >= 0.0: waiting_from = side.priority_since
			if not side.turn.is_empty():
				started = _world._traffic._sim_time - waiting_from
				stream_left = stream_left and stream.any(func(car): return car.road == 0 and car.direction == 1 and car.turn.is_empty() and car.position.x < 560)
				break
		starts.append(started)
	_check(starts.all(func(t): return t >= _world._traffic.SIGN_GIVE_UP - 0.05 and t <= _world._traffic.SIGN_GIVE_UP + 3.0) and stream_left,
		"Steady main stream: the side car goes after waiting about %.0f s while main cars keep coming (%s)" % [_world._traffic.SIGN_GIVE_UP, str(starts)])
	_check(all_safe and absf(starts[0] - starts[1]) <= 0.1 and absf(starts[0] - starts[2]) <= 0.25, "The side car's turn does not depend on the order of cars or the step, and spacing stays safe (%s)" % str(starts))


## The junction node at the end of the car's lane.
func _node_ahead(car: Node2D) -> int:
	var edge: Dictionary = _world._roads.network.edges[car.edge]
	return edge.to if car.direction > 0 else edge.from


## Gives a car (bound to its road) a route draw that leaves the junction ahead by
## the road pointing along `toward` (a map direction, not a turn side).
func _aim(car: Node2D, toward: Vector2) -> bool:
	var node := _node_ahead(car)
	var axes: PackedVector2Array = Main.Roads.Signs.arms(_world._roads.network, node)
	for seed in range(1, 500):
		car.choice = seed
		var exit: int = _world._traffic._exit_arm(car, node)
		if exit >= 0 and axes[exit].dot(toward) > 0.9: return true
	return false


## Cars as [road, offset, direction, exit direction, expected turn side], listed in
## this order or reversed. Also checks that the traffic names each turn as expected.
func _left_turn_cars(records: Array, reversed: bool) -> Array:
	var cars: Array = []
	for record in records: cars.append(_junction_car(record[0], record[1], record[2]))
	_world._traffic.adopt_network()
	var aimed := true
	var named := true
	for i in records.size():
		aimed = _aim(cars[i], records[i][3]) and aimed
		var node := _node_ahead(cars[i])
		named = named and _world._traffic._turn_side(cars[i], node, _world._traffic._arms(node)) == records[i][4]
	_check(aimed and named, "Left turns: every car can be sent its way and the turn is named left, straight or right correctly")
	if reversed: _world._cars.reverse()
	return cars


## Moves a car to the stop line of the junction ahead.
func _to_line(car: Node2D) -> void:
	var node := _node_ahead(car)
	var trim: float = _world._traffic._trim(car.edge, node)
	car.progress = _world._roads.network.edges[car.edge].length - trim
	car.pose()
	car.plan = _world._traffic._plan(car, node, trim)


## The traffic pose of `car` for the 3D view.
func _vehicle_pose(car: Node2D):
	return _world.world_state.read_vehicles().filter(func(item): return item.id == car.get_instance_id())[0]


func _test_maneuver_samples(car: Node2D, plan: Dictionary, stride: float) -> bool:
	var curve = car.curve_from(plan.points)
	var length: float = curve.get_baked_length()
	var steps := maxi(1, ceili(length / stride))
	var previous: Vector2 = car.position
	var previous_angle: float = car.rotation
	for i in steps + 1:
		var pose: Transform2D = curve.sample_baked_with_rotation(length * i / steps)
		if i == 0 and pose.origin.distance_squared_to(previous) < 0.000001 and absf(angle_difference(pose.get_rotation(), previous_angle)) < 0.0001: continue
		if not _world._traffic._clear_cars(car, pose.origin, pose.get_rotation(), _world._traffic.TURN_GAP + 1, car.position, car.rotation, false, false, true, previous, previous_angle): return false
		previous = pose.origin
		previous_angle = pose.get_rotation()
	return true


func _junction_queue_regressions() -> void:
	# A tight reversal immediately after the start has safe coarse endpoints,
	# but its first interval swings the car into a stationary obstacle.
	await _fresh()
	_world._traffic.set_process(false)
	var sharp_car := _junction_car(0, 0, 1)
	var sharp_obstacle := _junction_car(0, 0, 1)
	var sharp_plan := {"points": PackedVector2Array([Vector2(908.3034, 289.0615), Vector2(907.7418, 289.9931), Vector2(890.0391, 276.3604), Vector2(906.2302, 278.3828), Vector2(922.4213, 280.4055), Vector2(955, 285), Vector2(985, 289)])}
	var sharp_curve: Curve2D = sharp_car.curve_from(sharp_plan.points)
	var sharp_start := sharp_curve.sample_baked_with_rotation(0.0)
	sharp_car.position = sharp_start.origin
	sharp_car.rotation = sharp_start.get_rotation()
	sharp_obstacle.position = Vector2(930, 310)
	sharp_obstacle.rotation = 0.0
	_check(_test_maneuver_samples(sharp_car, sharp_plan, 4.0) and not _test_maneuver_samples(sharp_car, sharp_plan, 0.25), "Sharp entry fixture hides a collision between coarse samples")
	_check(not _world._traffic._maneuver_clear(sharp_car, sharp_plan), "Sharp entry rejects an obstruction between its first two samples")

	# The same hook in the other direction must reserve its sharply turning end.
	sharp_car.turn = {"distance": 0.0}
	sharp_car.turn_curve = sharp_car.curve_from(PackedVector2Array([Vector2(906.2302, 278.3828), Vector2(890.0391, 276.3604), Vector2(907.7418, 289.9931), Vector2(908.3034, 289.0615)]))
	sharp_car.position = sharp_car.turn_curve.sample_baked(0.0)
	var sharp_length: float = sharp_car.turn_curve.get_baked_length()
	var sharp_steps := ceili(sharp_length / 2.0)
	var coarse_gap := INF
	for i in sharp_steps + 1:
		var sample: Transform2D = sharp_car.turn_curve.sample_baked_with_rotation(sharp_length * i / sharp_steps)
		coarse_gap = minf(coarse_gap, _world._traffic._capsule_gap(Vector2(880, 256), 0.0, sample.origin, sample.get_rotation()) - 1.0)
	_check(coarse_gap >= _world._traffic.TURN_GAP and _world._traffic._remaining_gap(Vector2(880, 256), 0.0, sharp_car) < _world._traffic.TURN_GAP, "Sharp end reserves clearance missed between two-unit samples")

	# The approach bends back before the junction, as in the reported world.
	# Exercise both update orders with the opposing car close to its stop line.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([
			PackedVector2Array([Vector2(1013.603, 378.148), Vector2(1017.605, 388.415), Vector2(1022.404, 399.694), Vector2(1027.581, 411.458), Vector2(1032.717, 423.172), Vector2(1037.394, 434.303), Vector2(1041.193, 444.318), Vector2(1043.696, 452.684), Vector2(1044.485, 458.868), Vector2(1043.140, 462.338), Vector2(1039.243, 462.560), Vector2(1032.376, 459.001), Vector2(1022.561, 452.080), Vector2(1016.857, 448.538), Vector2(1012.5, 445.9), Vector2(1002.1, 440.9), Vector2(950, 435)]),
			PackedVector2Array([Vector2(1016.857, 448.538), Vector2(1016.6, 457.9), Vector2(1016.1, 466.1), Vector2(1015.6, 473.5), Vector2(1015.0, 480.2), Vector2(1014.4, 486.5), Vector2(1013.9, 492.6), Vector2(1013.6, 505.6), Vector2(1015.6, 530.3), Vector2(1030, 650)])])
		var entering := _junction_car(0, 60.0, 1)
		var opposing := _junction_car(1, 40.0, -1)
		_world._traffic.adopt_network()
		_to_line(entering)
		_to_line(opposing)
		while opposing.progress > 0 and _world._traffic._car_gap(entering.position, entering.rotation, opposing, entering) < 21.0:
			opposing.progress -= 0.1
			opposing.pose()
		entering.plan = {}
		opposing.plan = {}
		var aimed_entry := _aim(entering, Vector2.DOWN)
		var aimed_opposing := _aim(opposing, Vector2.RIGHT)
		var aimed := aimed_entry and aimed_opposing
		entering.plan = {}
		opposing.plan = {}
		if reverse_order: _world._cars.reverse()
		var traveled := [0.0, 0.0]
		var turns_checked := [false, false]
		var curves_clear := true
		var handles_valid := true
		var worst_turn := 0.0
		var minimum: float = _world._traffic._car_gap(entering.position, entering.rotation, opposing, entering)
		for frame in 1800:
			var before := [entering.position, opposing.position]
			_world._traffic.step(1.0 / 60.0)
			for i in 2:
				var current = [entering, opposing][i]
				if turns_checked[i] or current.turn.is_empty(): continue
				turns_checked[i] = true
				var points: PackedVector2Array = current.turn.points
				handles_valid = handles_valid and points[0].distance_to(points[1]) >= 1.999 and points[3].distance_to(points[2]) >= 1.999
				curves_clear = curves_clear and _test_maneuver_samples(current, current.turn, 0.25)
				var curve: Curve2D = current.turn_curve
				var curve_length: float = curve.get_baked_length()
				var sample_count := maxi(1, ceili(curve_length / 0.5))
				var prev_angle: float = curve.sample_baked_with_rotation(0.0).get_rotation()
				for k in range(1, sample_count + 1):
					var angle: float = curve.sample_baked_with_rotation(curve_length * k / sample_count).get_rotation()
					worst_turn = maxf(worst_turn, absf(angle_difference(prev_angle, angle)) * sample_count / curve_length)
					prev_angle = angle
			traveled[0] += before[0].distance_to(entering.position)
			traveled[1] += before[1].distance_to(opposing.position)
			minimum = minf(minimum, _world._traffic._car_gap(entering.position, entering.rotation, opposing, entering))
			if traveled[0] > 100 and traveled[1] > 100: break
		_check(aimed and minimum >= _world._traffic.TURN_GAP - 0.01 and traveled[0] > 100 and traveled[1] > 100 and turns_checked[0] and turns_checked[1] and handles_valid and curves_clear, "Bent approach clears safely in both car orders (gap %.2f, distance %s, turn %.3f rad/unit)" % [minimum, str(traveled), worst_turn])

	# A moving follower behind the car cannot prevent its safe departure.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	var leading := _junction_car(0, 400.0, 1)
	var following := _junction_car(0, 360.0, 1)
	_world._traffic.adopt_network()
	following.progress = leading.progress - 40.0
	following.pose()
	var gap: float = _world._traffic._car_gap(leading.position, leading.rotation, following, leading)
	following.progress += gap - 19.1
	following.pose()
	following.speed = 1.0
	gap = _world._traffic._car_gap(leading.position, leading.rotation, following, leading)
	_check(gap >= 19.0 and gap < 19.25 and _world._traffic._clears_along_lane(leading, following, 21.0), "Moving follower behind allows a safe separation at gap %.3f" % gap)

	# A moving vehicle ahead remains a blocker, even on the same lane.
	following.progress = leading.progress + 40.0
	following.pose()
	_check(not _world._traffic._clears_along_lane(leading, following, 21.0), "A moving vehicle ahead cannot be treated as a separating follower")

	# A follower must reserve the turning car's remaining path before closing in.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	leading = _junction_car(0, 400.0, 1)
	following = _junction_car(0, 360.0, 1)
	_world._traffic.adopt_network()
	var start: Vector2 = leading.position
	leading.turn = {"distance": 0.0}
	leading.turn_curve = leading.curve_from(PackedVector2Array([start, start + Vector2(10, 0), start + Vector2(20, 0), start + Vector2(30, 0)]))
	gap = _world._traffic._car_gap(following.position, following.rotation, leading, following)
	following.position.x += gap - 21.5
	var before: Vector2 = following.position
	var closer := before + Vector2(1.0, 0.0)
	var farther := before - Vector2(1.0, 0.0)
	var list_rejects: bool = not _world._traffic.clear_pose(following, closer, following.rotation, before, following.rotation)
	var list_separates: bool = _world._traffic.clear_pose(following, farther, following.rotation, before, following.rotation)
	_world._traffic._build_spacing_grid()
	var grid_rejects: bool = not _world._traffic.clear_pose(following, closer, following.rotation, before, following.rotation)
	var grid_separates: bool = _world._traffic.clear_pose(following, farther, following.rotation, before, following.rotation)
	_world._traffic._clear_spacing_grid()
	_check(list_rejects and grid_rejects and list_separates and grid_separates, "Following a turning car reserves its path while allowing separation (list and grid)")

	# The turning junction holder is a speed-only leader for its follower;
	# it stays out of the incoming-lane index and keeps the reservation.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	leading = _junction_car(0, 410.0, 1)
	following = _junction_car(0, 370.0, 1)
	_world._traffic.adopt_network()
	var follow_node := _node_ahead(following)
	start = leading.position
	leading.turn = {"distance": 0.0}
	leading.turn_curve = leading.curve_from(PackedVector2Array([start, start + Vector2(10, 0), start + Vector2(20, 0), start + Vector2(30, 0)]))
	leading.speed = 0.0
	_world._traffic._owners[follow_node] = leading
	following.speed = 50.0
	var empty_lane: bool = _world._traffic._leader(following).is_empty()
	_world._traffic._advance(following, 1.0 / 60)
	_check(empty_lane and following.speed < 50.0 and _world._traffic._owners.get(follow_node) == leading, "A following car brakes for its turning owner without claiming priority")

	# Dead-end turnarounds retain enough room for a bus to turn.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	var turning := _junction_car(0, 850.0, 1)
	_world._traffic.adopt_network()
	var end_node := _node_ahead(turning)
	var plan: Dictionary = _world._traffic._plan(turning, end_node, _world._traffic._trim(turning.edge, end_node))
	var chord: float = plan.points[0].distance_to(plan.points[3])
	var handle: float = plan.points[0].distance_to(plan.points[1])
	_check(chord < 33.0 and absf(handle - 18.0) < 0.01, "Short dead-end turn retains the original handle (chord %.2f, handle %.2f)" % [chord, handle])

	# Find a narrow obstruction between four-unit samples on a short bend.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	var turning_car := _junction_car(0, 300.0, 1)
	var obstacle := _junction_car(0, 500.0, 1)
	_world._traffic.adopt_network()
	obstacle.stopped = true
	var origin: Vector2 = turning_car.position
	var short_plan := {"points": PackedVector2Array([origin, origin + Vector2(8, 0), origin + Vector2(12, 12), origin + Vector2(20, 12)])}
	var found_narrow := false
	for x in range(-40, 71):
		if found_narrow: break
		for y in range(-40, 71):
			obstacle.position = origin + Vector2(x, y)
			obstacle.rotation = 0.0
			if _test_maneuver_samples(turning_car, short_plan, 4.0) and not _test_maneuver_samples(turning_car, short_plan, 2.0):
				found_narrow = true
				break
	_check(found_narrow, "Short bend fixture contains an obstruction missed by coarse samples")
	if found_narrow: _check(not _world._traffic._maneuver_clear(turning_car, short_plan), "Turn planner rejects a narrow obstruction between coarse samples")

	# A reservation holder stopped just short of the line must plan from its
	# actual pose, even inside the normal half-unit stopping tolerance.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var near_line := _junction_car(0, 410.0, 1)
	_world._traffic.adopt_network()
	var near_node := _node_ahead(near_line)
	_to_line(near_line)
	near_line.progress -= 0.43
	near_line.pose()
	near_line.waiting = true
	near_line.wait_seconds = 1.0
	near_line.plan = {}
	_world._traffic._owners[near_node] = near_line
	_world._traffic._free_exit(near_line)
	var near_ready: Dictionary = near_line.plan.duplicate(true)
	_check(near_line.plan.has("start_progress") and absf(near_line.plan.get("start_progress", -100.0) - near_line.progress) < 0.001 and near_line.plan.points[0].distance_to(near_line.position) < 0.01, "A waiting holder 0.43 before the line plans a continuous escape from its current pose")
	var near_zebra_offset: float = near_line.offset + near_line.direction * (near_line.body_half_length() + 2.3)
	_world._traffic._pedestrian_by_road[near_line.road] = [{"offset": near_zebra_offset, "half": 0.0, "road": near_line.road, "closed": false}]
	near_line.plan = {}
	_world._traffic._free_exit(near_line)
	_check(near_line.plan.is_empty(), "A pedestrian blocks recovery 0.43 before the line")
	_world._traffic._pedestrian_by_road.clear()
	near_line.plan = near_ready
	var near_start: Vector2 = near_line.position
	_world._traffic._advance(near_line, 1.0 / 60.0)
	var near_started: bool = not near_line.turn.is_empty() and near_line.position.distance_to(near_start) < 0.1
	var near_continuous := true
	for i in 600:
		var previous: Vector2 = near_line.position
		_world._traffic.step(1.0 / 60.0)
		near_continuous = near_continuous and near_line.position.distance_to(previous) < 3.0
		if near_line.turn.is_empty(): break
	_check(near_started and near_continuous and near_line.turn.is_empty() and near_line.position.distance_to(near_start) > 5.0, "A near-line recovery starts after one second and completes continuously")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	near_line = _junction_car(0, 410.0, 1)
	var near_side := _junction_car(1, 250.0, -1)
	_world._traffic.adopt_network()
	near_node = _node_ahead(near_line)
	_to_line(near_side)
	near_side.progress -= 0.43
	near_side.pose()
	near_side.waiting = true
	near_side.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	near_side.stop_done = false
	near_side.plan = {}
	near_line.waiting = true
	near_line.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	near_line.plan = {"points": PackedVector2Array([Vector2(50, 50), Vector2(60, 50), Vector2(70, 50), Vector2(80, 50)])}
	_world._traffic._owners[near_node] = near_line
	_world._roads.sign_nodes[near_node] = {"keys": {}, "main": [], "stop": true}
	var near_blocks: bool = _world._traffic._blocks_plan(near_line, near_side)
	_world._traffic._free_exit(near_side)
	_check(_node_ahead(near_side) == near_node and not near_blocks and near_side.plan.is_empty() and _world._traffic._owners.get(near_node) == near_line, "A nonblocking side car 0.43 before the line cannot bypass STOP")

	# A waiting leader just before the line may request a continuous recovery.
	var recovery := await _stalled_reservation()
	var inside: Node2D = recovery.inside
	var holder: Node2D = recovery.owner
	var network = _world._roads.network
	var length: float = network.edges[inside.edge].length
	var stop: float = length - _world._traffic._trim(inside.edge, recovery.node)
	inside.progress = maxf(0.0, stop - 3.0)
	inside.pose()
	inside.waiting = true
	inside.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	holder.waiting = true
	holder.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	inside.plan = {}
	_world._traffic._free_exit(inside)
	_check(not inside.plan.is_empty() and inside.plan.points[0].distance_to(inside.position) < 0.01, "Recovery plans from the current position before the stop line")

	# A planned early escape actually starts continuously and completes.
	_world._cars.erase(holder)
	holder.road = -1
	var planned_at: Vector2 = inside.position
	_world._traffic._advance(inside, 1.0 / 60)
	var started: bool = not inside.turn.is_empty()
	var no_saved_marker: bool = started and not inside.turn.has("start_progress")
	var continuous: bool = inside.position.distance_to(planned_at) < 0.1
	var initial_road: int = inside.road
	var safe := true
	for i in 600:
		safe = _advance_cars(1.0 / 60) and safe
		if inside.turn.is_empty() and inside.road != initial_road: break
	_check(started and no_saved_marker and continuous and safe and inside.turn.is_empty() and inside.road != initial_road, "Early recovery starts without teleport or stored marker and completes safely")

	# Refused early plans are dropped so the car can approach its normal line.
	recovery = await _stalled_reservation()
	inside = recovery.inside
	holder = recovery.owner
	network = _world._roads.network
	length = network.edges[inside.edge].length
	stop = length - _world._traffic._trim(inside.edge, recovery.node)
	inside.progress = maxf(0.0, stop - 3.0)
	inside.pose()
	inside.waiting = true
	inside.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	holder.waiting = true
	holder.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	inside.plan = {}
	_world._traffic._free_exit(inside)
	var made_early: bool = inside.plan.has("start_progress")
	if made_early:
		holder.position = inside.plan.points[3]
		_world._traffic._advance(inside, 1.0 / 60)
	var discarded: bool = inside.plan.is_empty()
	_world._cars.erase(holder)
	holder.road = -1
	var reached_turn := false
	for i in 360:
		_world._traffic.step(1.0 / 60)
		if not inside.turn.is_empty():
			reached_turn = true
			break
	_check(made_early and discarded and reached_turn, "A refused early plan is cleared, then the car reaches its line and turns")

	# Pedestrian occupancy blocks both creating and starting an early escape.
	recovery = await _stalled_reservation()
	inside = recovery.inside
	holder = recovery.owner
	network = _world._roads.network
	length = network.edges[inside.edge].length
	stop = length - _world._traffic._trim(inside.edge, recovery.node)
	inside.progress = maxf(0.0, stop - 3.0)
	inside.pose()
	inside.waiting = true
	inside.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	holder.waiting = true
	holder.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	inside.plan = {}
	_world._traffic._free_exit(inside)
	var ready_plan: Dictionary = inside.plan.duplicate(true)
	_world._cars.erase(holder)
	holder.road = -1
	var zebra_offset: float = inside.offset + inside.direction * (inside.body_half_length() + 2.0)
	_world._traffic._pedestrian_by_road[inside.road] = [{"offset": zebra_offset, "half": 0.0, "road": inside.road, "closed": false}]
	inside.plan = {}
	_world._traffic._free_exit(inside)
	var did_not_plan: bool = inside.plan.is_empty()
	inside.plan = ready_plan
	_world._traffic._advance(inside, 1.0 / 60)
	_check(not ready_plan.is_empty() and did_not_plan and inside.turn.is_empty(), "A waiting pedestrian blocks early recovery planning and starting")
	_world._traffic._pedestrian_by_road.clear()

	# A side road cannot take over early before completing its STOP, even if it
	# physically obstructs the holder's planned path.
	recovery = await _stalled_reservation()
	inside = recovery.inside
	holder = recovery.owner
	network = _world._roads.network
	length = network.edges[inside.edge].length
	stop = length - _world._traffic._trim(inside.edge, recovery.node)
	inside.progress = maxf(0.0, stop - 3.0)
	inside.pose()
	inside.waiting = true
	inside.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	inside.stop_done = false
	inside.plan = {}
	holder.waiting = true
	holder.wait_seconds = _world._traffic.YIELD_AFTER + 1.0
	var spot: Vector2 = inside.position
	holder.plan = {"points": PackedVector2Array([spot + Vector2(-30, 0), spot + Vector2(-10, 0), spot + Vector2(10, 0), spot + Vector2(30, 0)])}
	_world._roads.sign_nodes[recovery.node] = {"keys": {}, "main": [], "stop": true}
	var blocks_holder: bool = _world._traffic._blocks_plan(holder, inside)
	_world._traffic._free_exit(inside)
	_check(blocks_holder and _world._traffic._owners.get(recovery.node) == holder and inside.plan.is_empty(), "Early recovery cannot bypass STOP even while blocking the owner")

	# A stopped leader masks the queued car behind it when judging priority.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("T"))
		var node := _sign_node()
		_world._roads.apply_sign(node, "main")
		var front := _junction_car(0, 410.0, 1)
		var rear := _junction_car(0, 360.0, 1)
		var side := _junction_car(1, 250.0, -1)
		if reverse_order: _world._cars.reverse()
		_world._traffic.adopt_network()
		front.stopped = true
		_check(_world._traffic._right_of_way(side, node) == 0, "Stopped main-road leader masks the queued follower (%s)" % reverse_order)
		front.stopped = false
		front.wait_seconds = _world._traffic.PRIORITY_PATIENCE + 1.0
		front.junction_held = false
		_check(_world._traffic._right_of_way(side, node) == 0, "Stalled main-road leader masks the queued follower (%s)" % reverse_order)

	# The rear vehicle may neither acquire nor retain an approach reservation.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var node := _sign_node()
	var front := _junction_car(0, 410.0, 1)
	var rear := _junction_car(0, 390.0, 1)
	_world._traffic.adopt_network()
	front.stopped = true
	_world._traffic.step(1.0 / 60)
	_check(_world._traffic._owners.get(node) != rear, "A follower does not acquire the junction behind a stopped leader")
	_world._traffic._owners[node] = rear
	rear.held_node = node
	_world._traffic.step(1.0 / 60)
	_check(_world._traffic._owners.get(node) != rear and rear.held_node == -1, "A follower releases an existing junction reservation")

	# A right turn from main and a right turn from minor do not cross.
	for layout in ["T", "X"]:
		for reverse_order in [false, true]:
			for frame in [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]:
				await _fresh()
				_world._traffic.set_process(false)
				_world._roads.replace(_sign_layout(layout))
				node = _sign_node()
				_choose_main(node, SIGN_WEST, SIGN_EAST)
				var west := _junction_car(0, 400.0, 1)
				var south_offset := 250.0 if layout == "T" else 500.0
				var south := _junction_car(1, south_offset, -1)
				if reverse_order: _world._cars.reverse()
				_world._traffic.adopt_network()
				var aimed := _aim(west, SIGN_SOUTH) and _aim(south, SIGN_EAST)
				_sign_step(frame)
				_check(aimed and _world._traffic._right_of_way(south, node) == 0, "Nonconflicting main and minor right turns (%s, %s, %.3f)" % [layout, reverse_order, frame])
				south.plan = {}
				_aim(south, SIGN_WEST)
				south.plan = {}
				west.plan = {}
				_aim(south, SIGN_EAST)
				_aim(west, SIGN_EAST)
				_check(_world._traffic._right_of_way(south, node) == 1, "Straight main traffic retains priority (%s, %s, %.3f)" % [layout, reverse_order, frame])

	# A main-road vehicle from the east turning toward the minor south arm
	# crosses the south vehicle's route to the west, on both T and X layouts.
	for layout in ["T", "X"]:
		for reverse_order in [false, true]:
			for frame in [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]:
				await _fresh()
				_world._traffic.set_process(false)
				_world._roads.replace(_sign_layout(layout))
				node = _sign_node()
				_choose_main(node, SIGN_WEST, SIGN_EAST)
				var east := _junction_car(0, 500.0, -1)
				var side_offset := 250.0 if layout == "T" else 500.0
				var side := _junction_car(1, side_offset, -1)
				if reverse_order: _world._cars.reverse()
				_world._traffic.adopt_network()
				var aimed := _aim(east, SIGN_SOUTH) and _aim(side, SIGN_WEST)
				_sign_step(frame)
				_check(aimed and _world._traffic._right_of_way(side, node) == 1, "Crossing turn from main retains priority (%s, %s, %.3f)" % [layout, reverse_order, frame])

	# At X, both routes may also merge into the same outgoing arm.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	node = _sign_node()
	_choose_main(node, SIGN_WEST, SIGN_EAST)
	var west := _junction_car(0, 400.0, 1)
	var south := _junction_car(1, 500.0, -1)
	_world._traffic.adopt_network()
	_check(_aim(west, SIGN_NORTH) and _aim(south, SIGN_NORTH) and _world._traffic._right_of_way(south, node) == 1, "Merging routes give priority to the main road")


func _junction_left_turns() -> void:
	var traffic = _world._traffic
	# X junction without signs: from the west turning left (north), the car from the
	# east comes straight on or turns right, so it goes first. Opposite arms are
	# not ordered by the right-hand rule.
	var unsigned_ok := true
	var signals_ok := true
	var plan_matches := true
	var pose_lit := false
	for frame in [1.0 / 60, traffic.SLOW_FRAME_STEP]:
		for oncoming_side in [0, 1]:
			for reversed in [false, true]:
				await _fresh()
				traffic = _world._traffic
				_world._traffic.set_process(false)
				_world._roads.replace(_sign_layout("X"))
				var cars := _left_turn_cars([[0, 300.0, 1, SIGN_NORTH, -1], [0, 600.0, -1, SIGN_WEST if oncoming_side == 0 else SIGN_NORTH, oncoming_side]], reversed)
				var left: Node2D = cars[0]
				var oncoming: Node2D = cars[1]
				var node := _sign_node()
				var predicted: int = traffic._exit_arm(left, node)
				# Signals: none before the car has to wait; brake lights and the left
				# blinker (on and off) while it waits; nothing once it drives off. The
				# oncoming car with the way free never blinks.
				var quiet_before: bool = not left.braking() and left.blinker_lit() == 0
				var saw_lit := false
				var saw_dark := false
				var saw_brake := false
				var oncoming_blinked := false
				var after_ok := true
				var order: Array = []
				for i in roundi(8.0 / frame):
					var was: Vector2 = left.position
					_sign_step(frame)
					if not left.plan.is_empty() and left.turn.is_empty(): plan_matches = plan_matches and traffic._exit_arm(left, node) == predicted and (left.plan.points[3] - left.plan.points[2]).normalized().dot(SIGN_NORTH) > 0.9
					oncoming_blinked = oncoming_blinked or oncoming.blinker_lit() != 0
					if left.turn.is_empty() and left.junction_held:
						saw_brake = saw_brake or left.braking()
						if left.blinker_lit() == -1:
							saw_lit = true
							if not pose_lit:
								var pose = _vehicle_pose(left)
								pose_lit = pose.brake and pose.blinker == -1
						elif saw_lit and left.blinker_lit() == 0: saw_dark = true
					for car in cars:
						if car not in order and not car.turn.is_empty(): order.append(car)
					# Driving off: moving on in its turn (not the step that starts it).
					if left in order and left.position.distance_to(was) > 0.1: after_ok = after_ok and not left.braking() and left.blinker_lit() == 0 and left.signal_side == 0
					if order.size() == 2: break
				var pose = _vehicle_pose(left)
				after_ok = after_ok and pose.brake == left.braking() and pose.blinker == 0
				unsigned_ok = unsigned_ok and order == [oncoming, left]
				signals_ok = signals_ok and quiet_before and saw_lit and saw_dark and saw_brake and after_ok and not oncoming_blinked
	_check(unsigned_ok, "No signs: a car turning left gives way to the oncoming car going straight on or right (both orders, fine and slow steps)")
	_check(plan_matches, "The exit predicted for a car without a plan is the turn it then plans")
	_check(signals_ok, "A car waiting to turn left shows brake lights and a blinking left blinker, a car with the way free shows none, and both go out once it drives off")
	_check(pose_lit, "The 3D pose of a waiting left-turning car carries its brake lights and left blinker")
	# Main road: on a T with the main road west-east, from the east turning left
	# into the side road gives way to the car from the west going straight on or
	# turning right. On a bent main road (west-south) the car from the south
	# follows it by turning left and gives way to the one from the west.
	var main_ok := true
	var bent_ok := true
	for frame in [1.0 / 60, traffic.SLOW_FRAME_STEP]:
		for reversed in [false, true]:
			for oncoming_side in [0, 1]:
				await _fresh()
				traffic = _world._traffic
				_world._traffic.set_process(false)
				_world._roads.replace(_sign_layout("T"))
				_world._roads.apply_sign(_sign_node(), "main")
				var cars := _left_turn_cars([[0, 600.0, -1, SIGN_SOUTH, -1], [0, 300.0, 1, SIGN_EAST if oncoming_side == 0 else SIGN_SOUTH, oncoming_side]], reversed)
				var result := _junction_order(cars, 8.0, frame)
				main_ok = main_ok and result.order == [cars[1], cars[0]] and result.safe
			await _fresh()
			traffic = _world._traffic
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			_choose_main(_sign_node(), SIGN_WEST, SIGN_SOUTH)
			var bent := _left_turn_cars([[1, 400.0, -1, SIGN_WEST, -1], [0, 300.0, 1, SIGN_SOUTH, 1]], reversed)
			var result := _junction_order(bent, 8.0, frame)
			bent_ok = bent_ok and result.order == [bent[1], bent[0]] and result.safe
	_check(main_ok, "Main road: a car turning left gives way to the oncoming main car going straight on or right (both orders, fine and slow steps)")
	_check(bent_ok, "Bent main road: the car following it to the left gives way to the one from the other main arm")
	# Two side roads facing each other (main road west-east): turning left gives way
	# to the one opposite going straight on.
	var minor_ok := true
	for reversed in [false, true]:
		await _fresh()
		traffic = _world._traffic
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("X"))
		_choose_main(_sign_node(), SIGN_WEST, SIGN_EAST)
		var cars := _left_turn_cars([[1, 400.0, -1, SIGN_WEST, -1], [1, 100.0, 1, SIGN_SOUTH, 0]], reversed)
		var result := _junction_order(cars, 8.0)
		minor_ok = minor_ok and result.order == [cars[1], cars[0]] and result.safe
	_check(minor_ok, "Two side roads facing each other: the car turning left gives way to the one going straight on")
	# Two oncoming cars both turning left do not wait for each other.
	var both_ok := true
	for frame in [1.0 / 60, traffic.SLOW_FRAME_STEP]:
		for signed in [false, true]:
			for reversed in [false, true]:
				await _fresh()
				traffic = _world._traffic
				_world._traffic.set_process(false)
				_world._roads.replace(_sign_layout("X"))
				if signed: _choose_main(_sign_node(), SIGN_WEST, SIGN_EAST)
				var cars := _left_turn_cars([[0, 300.0, 1, SIGN_NORTH, -1], [0, 600.0, -1, SIGN_SOUTH, -1]], reversed)
				var gave_way := false
				var order: Array = []
				for i in roundi(6.0 / frame):
					_sign_step(frame)
					gave_way = gave_way or cars.any(func(car): return car.priority_since >= 0.0)
					for car in cars:
						if car not in order and not car.turn.is_empty(): order.append(car)
					if order.size() == 2: break
				both_ok = both_ok and order.size() == 2 and not gave_way
	_check(both_ok, "Two oncoming cars both turning left do not give way to each other and both cross (with and without signs)")
	# A circle of waits: from the south straight on (gives way to the east on its
	# right), from the east turning left (gives way to the west coming straight on),
	# from the west straight on (gives way to the south on its right). Patience
	# lets one go and all three cross, in either order of cars and at either step.
	var circle_ok := true
	var circle_prompt := true
	for frame in [1.0 / 60, traffic.SLOW_FRAME_STEP]:
		for reversed in [false, true]:
			await _fresh()
			traffic = _world._traffic
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			var cars := _left_turn_cars([[1, 400.0, -1, SIGN_NORTH, 0], [0, 600.0, -1, SIGN_SOUTH, -1], [0, 300.0, 1, SIGN_EAST, 0]], reversed)
			var circled := false
			for i in roundi(3.0 / frame):
				_sign_step(frame)
				circled = cars.all(func(car): return car.priority_since >= 0.0)
				if circled: break
			var started := _junction_order(cars, 5.0, frame)
			var rest := _junction_order(cars.filter(func(car): return car not in started.order), 10.0, frame)
			circle_prompt = circle_prompt and circled and started.order.size() >= 1
			circle_ok = circle_ok and started.safe and rest.safe and started.order.size() + rest.order.size() == 3
	_check(circle_prompt and circle_ok, "Right-hand and left-turn waits in a circle: all three wait, one goes, all three cross safely")
	# A steady oncoming stream on the main road: the car turning left waits, then
	# goes after the patience while main cars still come, whatever the order of
	# cars or the step.
	var starts: Array = []
	var stream_safe := true
	var stream_left := true
	for setup in [[1.0 / 60, false], [1.0 / 60, true], [traffic.SLOW_FRAME_STEP, false], [traffic.SLOW_FRAME_STEP, true]]:
		await _fresh()
		traffic = _world._traffic
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(-1100, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])])
		_world._roads.apply_sign(_sign_node(), "main")
		var turner := _junction_car(0, 1920.0, -1)
		var stream: Array = []
		for i in 22: stream.append(_junction_car(0, 1600.0 - 52.0 * i, 1, "car", 5 + i * 7))
		_world._traffic.adopt_network()
		_check(_aim(turner, SIGN_SOUTH), "Stream: the car from the east can be sent left into the side road")
		if setup[1]: _world._cars.reverse()
		var started := -1.0
		var waiting_from := -1.0
		var frame: float = setup[0]
		for i in roundi(12.0 / frame):
			_sign_step(frame)
			for car in _world._cars: stream_safe = stream_safe and traffic.clear_pose(car, car.position, car.rotation)
			if waiting_from < 0.0 and turner.priority_since >= 0.0: waiting_from = turner.priority_since
			if not turner.turn.is_empty():
				started = traffic._sim_time - waiting_from if waiting_from >= 0.0 else -1.0
				stream_left = stream_left and stream.any(func(car): return car.road == 0 and car.direction == 1 and car.turn.is_empty() and car.position.x < 560)
				break
		starts.append(started)
	_check(starts.all(func(t): return t >= traffic.PRIORITY_PATIENCE - 0.05 and t <= traffic.PRIORITY_PATIENCE + 2.0) and stream_left,
		"Oncoming stream: the car turning left waits, then goes after its patience while main cars still come (%s)" % str(starts))
	_check(stream_safe and absf(starts[0] - starts[1]) <= 0.1 and absf(starts[2] - starts[3]) <= 0.1 and absf(starts[0] - starts[2]) <= 0.25,
		"The left turn in a stream does not depend on the order of cars or the step, and spacing stays safe (%s)" % str(starts))

	# The oncoming road waits only for a left turner that may really go: one that
	# also gives way to an older car on its right is not let through, and on a STOP
	# road it must have stood at the line first. Both drivers read the same winner.
	await _fresh()
	traffic = _world._traffic
	_world._roads.replace(_sign_layout("X"))
	var race := _left_turn_cars([[0, 300.0, 1, SIGN_NORTH, -1], [0, 600.0, -1, SIGN_WEST, 0], [1, 400.0, -1, SIGN_NORTH, 0]], false)
	for car in race:
		_to_line(car)
		car.junction_held = true
	traffic._sim_time = 3.0
	race[0].priority_since = 0.5
	race[2].priority_since = 0.0
	var turner_yields: bool = traffic._right_of_way(race[0], _sign_node()) == 1
	var oncoming_free: bool = traffic._right_of_way(race[1], _sign_node()) == 0
	race[2].stopped = true
	var oncoming_waits: bool = traffic._right_of_way(race[1], _sign_node()) == 1 and traffic._right_of_way(race[0], _sign_node()) == 2
	_check(turner_yields and oncoming_free and oncoming_waits, "The oncoming car does not wait for a left turner that still gives way to an older car on its right; once that one is gone, both agree the left turner goes")
	await _fresh()
	traffic = _world._traffic
	_world._roads.replace(_sign_layout("X"))
	_choose_main(_sign_node(), SIGN_WEST, SIGN_EAST)
	_world._roads.apply_sign(_sign_node(), "stop")
	var stop_pair := _left_turn_cars([[1, 400.0, -1, SIGN_WEST, -1], [1, 100.0, 1, SIGN_SOUTH, 0]], false)
	for car in stop_pair:
		_to_line(car)
		car.junction_held = true
	traffic._sim_time = 3.0
	stop_pair[0].priority_since = 0.0
	var before_stop: bool = traffic._right_of_way(stop_pair[1], _sign_node()) == 0
	stop_pair[0].stop_done = true
	var after_stop: bool = traffic._right_of_way(stop_pair[1], _sign_node()) == 1
	_check(_world._roads.sign_nodes[_sign_node()].stop and before_stop and after_stop, "At a STOP the opposite side road waits for the left turner only after it has stood at the line")
	# A main car turning left that has long given way to oncoming traffic does not
	# jump ahead of the side-road winner once that one may go.
	await _fresh()
	traffic = _world._traffic
	_world._roads.replace(_sign_layout("T"))
	_world._roads.apply_sign(_sign_node(), "main")
	var side_and_main := _left_turn_cars([[1, 150.0, -1, SIGN_EAST, 1], [0, 600.0, -1, SIGN_SOUTH, -1]], false)
	for car in side_and_main:
		_to_line(car)
		car.junction_held = true
		car.priority_since = 0.0
	traffic._sim_time = traffic.SIGN_GIVE_UP + 1.0
	var main_waits: bool = traffic._give_up_winner(_sign_node()) == side_and_main[0] and traffic._right_of_way(side_and_main[1], _sign_node()) == 1
	side_and_main[0].won_since = traffic._sim_time
	traffic._sim_time += traffic.PRIORITY_GIVE_UP + 0.05
	var main_back: bool = traffic._right_of_way(side_and_main[1], _sign_node()) == 0
	_check(main_waits and main_back, "A main car with a long wait for oncoming traffic still lets the side-road winner go first; after the winner's own protection the ordinary main-road rules apply again")
	# A car holding the junction whose way straight on is blocked does not swing
	# left in front of the oncoming car turning right: that one takes the junction
	# over and goes first, then the blocked car turns left.
	var reroute_ok := true
	for reversed in [false, true]:
		await _fresh()
		traffic = _world._traffic
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("X"))
		var owner := _junction_car(0, 300.0, 1)
		var oncoming := _junction_car(0, 530.0, -1)
		var block_east := _junction_car(0, 520.0, 1)
		var block_south := _junction_car(1, 300.0, 1)
		_world._traffic.adopt_network()
		_check(_aim(owner, SIGN_EAST) and _aim(oncoming, SIGN_NORTH), "Reroute: the holder can be sent straight on and the oncoming car right")
		_to_line(owner)
		for blocker in [block_east, block_south]: blocker.stopped = true
		if reversed: _world._cars.reverse()
		var order: Array = []
		for i in roundi(12.0 / (1.0 / 60)):
			_sign_step(1.0 / 60)
			for car in [owner, oncoming]:
				if car not in order and not car.turn.is_empty(): order.append(car)
			if order.size() == 2: break
		reroute_ok = reroute_ok and order == [oncoming, owner] and _world._cars.all(func(car): return traffic.clear_pose(car, car.position, car.rotation))
	_check(reroute_ok, "A blocked junction holder is not rerouted left in front of an oncoming car; the oncoming car goes first (both orders)")
	# A car carried to another road forgets its plan, and a plan made for another
	# junction never decides the turn or the blinker at this one.
	await _fresh()
	traffic = _world._traffic
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 650)]), PackedVector2Array([Vector2(950, 100), Vector2(950, 650)])])
	var carried := _junction_car(0, 400.0, 1)
	_world._traffic.adopt_network()
	for i in 120:
		_sign_step(1.0 / 60)
		if not carried.plan.is_empty(): break
	var first_node := _node_ahead(carried)
	var old_plan: Dictionary = carried.plan.duplicate(true)
	carried.offset = 650.0
	_world._traffic.adopt_network()
	var second_node := _node_ahead(carried)
	var forgot: bool = not old_plan.is_empty() and old_plan.node == first_node and carried.plan.is_empty() and second_node != first_node
	var predicted: int = traffic._exit_arm(carried, second_node)
	carried.plan = old_plan
	var ignored: bool = traffic._exit_arm(carried, second_node) == predicted and predicted >= 0
	carried.plan = {}
	_check(forgot and ignored, "A carried car forgets its plan, and a plan for another junction does not decide its turn")


## Drives `frame` steps until every car in `cars` has started its junction turn or
## `seconds` pass; returns the cars in the order they started, whether spacing
## stayed safe, and whether any of `watched` gave way (priority_since set).
func _turn_order(cars: Array, seconds: float, frame: float, watched: Array = [], at := {}) -> Dictionary:
	var order: Array = []
	var safe := true
	var gave_way := false
	for i in roundi(seconds / frame):
		if at.has(i): at[i].call()
		_sign_step(frame)
		for car in _world._cars: safe = safe and _world._traffic.clear_pose(car, car.position, car.rotation)
		gave_way = gave_way or watched.any(func(car): return car.priority_since >= 0.0)
		for car in cars:
			if car not in order and not car.turn.is_empty(): order.append(car)
		if order.size() == cars.size(): break
	return {"order": order, "safe": safe, "gave_way": gave_way}


## The review races, each in both orders of cars and at fine and slow steps.
func _junction_snapshot_races() -> void:
	var steps := [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]
	# 1. A holder whose way straight on is blocked, with a car from its right and an
	# oncoming car turning right: it is not rerouted left in front of the oncoming
	# car, even though the car on its right holds it as well.
	var reroute_ok := true
	for frame in steps:
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			var owner := _junction_car(0, 300.0, 1)
			var oncoming := _junction_car(0, 530.0, -1)
			var from_right := _junction_car(1, 430.0, -1)
			var block_east := _junction_car(0, 520.0, 1)
			var block_south := _junction_car(1, 300.0, 1)
			_world._traffic.adopt_network()
			_check(_aim(owner, SIGN_EAST) and _aim(oncoming, SIGN_NORTH) and _aim(from_right, SIGN_NORTH), "Race 1: the cars can be sent their ways")
			_to_line(owner)
			for blocker in [block_east, block_south]: blocker.stopped = true
			if reversed: _world._cars.reverse()
			var result := _turn_order([owner, oncoming], 14.0, frame)
			reroute_ok = reroute_ok and result.order.size() == 2 and result.order[0] == oncoming and result.safe
	_check(reroute_ok, "A blocked holder with a car on its right is still not rerouted left in front of the oncoming car (both orders, fine and slow steps)")
	# 2. Two side roads facing each other, both with STOP, arriving together: the
	# left turner finishes its STOP in the same substep the oncoming car may go.
	# The outcome does not depend on which of them moves first.
	var stop_ok := true
	for frame in steps:
		var firsts: Array = []
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			_choose_main(_sign_node(), SIGN_WEST, SIGN_EAST)
			_world._roads.apply_sign(_sign_node(), "stop")
			var cars := _left_turn_cars([[1, 400.0, -1, SIGN_WEST, -1], [1, 100.0, 1, SIGN_SOUTH, 0]], reversed)
			var result := _turn_order(cars, 10.0, frame)
			stop_ok = stop_ok and result.order.size() == 2 and result.safe
			firsts.append(cars.find(result.order[0]) if not result.order.is_empty() else -1)
		stop_ok = stop_ok and firsts[0] == firsts[1] and firsts[0] == 1
	_check(stop_ok, "STOP on both side roads: the oncoming car goes first whichever of the two moves first in a step (fine and slow steps)")
	# 3. A left turner whose planned exit has a closed crossing never wins: the
	# oncoming cars do not wait for a car that cannot turn.
	var closed_exit_ok := true
	for frame in steps:
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_stroke([Vector2(200, 285), Vector2(1100, 285)])
			_world._roads.replace(_sign_layout("X"))
			var gates: Array = _world._roads.crossings.map(func(c): return c.feature)
			for gate in gates:
				gate.set_process(false)
				gate.barrier = 1
			var cars := _left_turn_cars([[0, 300.0, 1, SIGN_NORTH, -1], [0, 560.0, -1, SIGN_WEST, 0], [0, 612.0, -1, SIGN_WEST, 0], [0, 664.0, -1, SIGN_WEST, 0]], reversed)
			var blocked: bool = not gates.is_empty() and _world._traffic._turn_blocked(cars[0], _world._traffic._plan(cars[0], _sign_node(), _world._traffic._trim(cars[0].edge, _sign_node())))
			var result := _turn_order(cars.slice(1), 10.0, frame, cars.slice(1))
			closed_exit_ok = closed_exit_ok and blocked and result.order.size() == 3 and not result.gave_way and result.safe and cars[0].turn.is_empty()
	_check(closed_exit_ok, "A left turner with a closed crossing on its exit does not make the oncoming cars wait (both orders, fine and slow steps)")
	# 4. A side car that first stands ready as the winner only after it has waited
	# longer than the old give-up time (as after a long hold at a closed crossing):
	# its protection starts only then, so the main road still lets it go.
	var starts: Array = []
	var late_ok := true
	for frame in steps:
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace([PackedVector2Array([Vector2(-1100, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])])
			_world._roads.apply_sign(_sign_node(), "main")
			var side := _junction_car(1, 200.0, -1)
			var stream: Array = []
			for i in 26: stream.append(_junction_car(0, 1600.0 - 52.0 * i, 1, "car", 5 + i * 7))
			_world._traffic.adopt_network()
			_check(_aim(side, SIGN_EAST), "Late winner: the side car can be sent right")
			_to_line(side)
			# Held by the child until the main road is near, so it has to wait. The
			# clock starts late enough to age the wait without going below zero.
			side.stopped = true
			_world._traffic._sim_time = 30.0
			if reversed: _world._cars.reverse()
			var aged := -1.0
			var started := -1.0
			for i in roundi(12.0 / frame):
				if side.stopped and _world._traffic._sim_time >= 31.8: side.stopped = false
				if aged < 0.0 and side.priority_since >= 0.0 and _world._traffic._sim_time - side.priority_since > 0.5:
					side.priority_since -= _world._traffic.SIGN_GIVE_UP + _world._traffic.PRIORITY_GIVE_UP + 0.5
					aged = _world._traffic._sim_time
				_sign_step(frame)
				late_ok = late_ok and _world._cars.all(func(car): return _world._traffic.clear_pose(car, car.position, car.rotation))
				if not side.turn.is_empty():
					started = _world._traffic._sim_time - aged if aged >= 0.0 else -1.0
					late_ok = late_ok and stream.any(func(car): return car.road == 0 and car.direction == 1 and car.turn.is_empty() and car.position.x < 560)
					break
			starts.append(started)
	_check(late_ok and starts.all(func(t): return t > 0.0 and t <= 3.0), "A side car that stands ready only after a long wait still gets its turn while the main road keeps coming (%s)" % str(starts))


## The snapshot of one junction as the next substep would take it (outside a step).
func _snapshot_of(node: int) -> Dictionary:
	var traffic = _world._traffic
	traffic._active_nodes[node] = true
	traffic._take_snapshot()
	var entry: Dictionary = traffic._snapshot.get(node, {"give_up": null, "left": null}).duplicate()
	traffic._snapshot = null
	return entry


## Third review: arrivals across the reach, the winner's protection, a holder
## stopped by a tap.
func _junction_round3() -> void:
	var steps := [1.0 / 60, _world._traffic.SLOW_FRAME_STEP]
	# 1. A left turner at its line while the oncoming car crosses the reach in the
	# same substep: whichever moves first, both see where the oncoming car stood
	# when the substep began.
	var reach_ok := true
	for frame in steps:
		var firsts: Array = []
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			var cars := _left_turn_cars([[0, 300.0, 1, SIGN_NORTH, -1], [0, 600.0, -1, SIGN_WEST, 0]], reversed)
			_to_line(cars[0])
			var oncoming: Node2D = cars[1]
			oncoming.progress = _world._roads.network.edges[oncoming.edge].length - _world._traffic.PRIORITY_REACH - 0.3
			oncoming.pose()
			oncoming.speed = 40.0
			var result := _turn_order(cars, 8.0, frame)
			reach_ok = reach_ok and result.order.size() == 2 and result.safe
			firsts.append(cars.find(result.order[0]) if not result.order.is_empty() else -1)
		reach_ok = reach_ok and firsts[0] == firsts[1]
	_check(reach_ok, "An oncoming car crossing the reach in a substep counts the same for the left turner whichever moves first (fine and slow steps)")
	# 2. The side-road winner's protection starts at its first real chance and
	# starts afresh after a crossing on its way closed and opened again.
	await _fresh()
	var traffic = _world._traffic
	_world._traffic.set_process(false)
	_stroke([Vector2(700, 100), Vector2(700, 600)])
	_world._roads.replace(_sign_layout("T"))
	_world._roads.apply_sign(_sign_node(), "main")
	var gates: Array = _world._roads.crossings.map(func(c): return c.feature)
	for gate in gates: gate.set_process(false)
	var pair := _left_turn_cars([[1, 150.0, -1, SIGN_EAST, 1], [0, 300.0, 1, SIGN_EAST, 0]], false)
	var side: Node2D = pair[0]
	var main_car: Node2D = pair[1]
	for car in pair: _to_line(car)
	var node := _sign_node()
	side.priority_since = 1.0
	traffic._sim_time = 10.0
	traffic._owners[node] = main_car
	var held: bool = _snapshot_of(node).give_up == side and side.won_since < 0.0
	traffic._owners.erase(node)
	traffic._sim_time = 10.5
	var started: bool = _snapshot_of(node).give_up == side and side.won_since == 10.5
	for gate in gates: gate.barrier = 1
	traffic._sim_time = 11.0
	var lost: bool = _snapshot_of(node).give_up == null and side.won_since < 0.0
	for gate in gates: gate.barrier = 0
	traffic._sim_time = 12.0
	var again: bool = _snapshot_of(node).give_up == side and side.won_since == 12.0
	traffic._sim_time = 12.0 + traffic.PRIORITY_GIVE_UP - 0.1
	var protected: bool = traffic._right_of_way(main_car, node) == 1
	traffic._sim_time = 12.0 + traffic.PRIORITY_GIVE_UP + 0.1
	var expired: bool = traffic._right_of_way(main_car, node) == 0
	_check(not gates.is_empty() and held and started and lost and again, "The winner's protection waits for a free junction and starts afresh after its way closed and opened again")
	_check(protected and expired, "The main road waits for the winner while protected and drives on its own rules after")
	_world._roads.apply_sign(node, "erase")
	_check(side.won_since < 0.0, "Changing the signs drops the winner's protection too")
	# 3. A winner that cannot leave (a parked car on its way out) does not hold the
	# main road for good: the main car crosses once the protection has run out.
	var expiry_ok := true
	for reversed in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("T"))
		_world._roads.apply_sign(_sign_node(), "main")
		var cars := _left_turn_cars([[1, 150.0, -1, SIGN_EAST, 1], [0, 750.0, -1, SIGN_WEST, 0]], false)
		var blocker := _junction_car(0, 520.0, 1)
		_world._traffic.adopt_network()
		_check(_aim(cars[0], SIGN_EAST) and _aim(cars[1], SIGN_WEST), "Expiry: the cars can be sent their ways")
		blocker.stopped = true
		_to_line(cars[0])
		cars[0].stopped = true
		_world._traffic._sim_time = 30.0
		if reversed: _world._cars.reverse()
		var aged := false
		var crossed := false
		for i in roundi(14.0 / (1.0 / 60)):
			if cars[0].stopped and _world._roads.network.edges[cars[1].edge].length - cars[1].progress < 100.0: cars[0].stopped = false
			if not aged and cars[0].priority_since >= 0.0:
				cars[0].priority_since -= _world._traffic.SIGN_GIVE_UP + 0.5
				aged = true
			_sign_step(1.0 / 60)
			if not cars[1].turn.is_empty():
				crossed = true
				break
		expiry_ok = expiry_ok and aged and crossed and cars[0].turn.is_empty()
	_check(expiry_ok, "A side winner that cannot leave does not hold the main road for good (both orders)")
	# 4. A car stopped by a tap after it reserved the junction gives it back: the
	# car from the side crosses while it stays parked.
	var tap_ok := true
	for frame in steps:
		for reversed in [false, true]:
			await _fresh()
			_world._traffic.set_process(false)
			_world._roads.replace(_sign_layout("X"))
			var cars := _left_turn_cars([[0, 300.0, 1, SIGN_EAST, 0], [1, 400.0, -1, SIGN_NORTH, 0]], reversed)
			var holder: Node2D = cars[0]
			_to_line(holder)
			holder.stopped = true
			var node_x := _sign_node()
			_world._traffic._owners[node_x] = holder
			var parked: Vector2 = holder.position
			var result := _turn_order([cars[1]], 6.0, frame)
			tap_ok = tap_ok and result.order == [cars[1]] and holder.position == parked and holder.turn.is_empty() and result.safe
	_check(tap_ok, "A holder stopped by a tap before its turn gives the junction back; the other car crosses and it stays parked (fine and slow steps)")


## Final review: a tapped holder on a level crossing, a car turned round at a dead
## end, a side winner whose way out is parked up.
func _junction_final() -> void:
	# 1. Stopped by a tap while standing on a level crossing before its turn: it
	# keeps the reservation, so it can still clear the crossing.
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(600, 100), Vector2(600, 600)])
	_world._roads.replace(_sign_layout("T"))
	# The oncoming car moves first in each step, so it would take a freed junction.
	var oncoming := _junction_car(0, 600.0, -1)
	var holder := _junction_car(0, 300.0, 1)
	_world._traffic.adopt_network()
	_check(_aim(holder, SIGN_EAST) and _aim(oncoming, SIGN_WEST), "Crossing holder: the cars can be sent straight on")
	_to_line(holder)
	_to_line(oncoming)
	var node := _sign_node()
	var on_crossing: bool = _world._traffic._on_crossing(holder)
	_world._traffic._owners[node] = holder
	holder.stopped = true
	_sign_step(1.0 / 60)
	_check(not _world._roads.crossings.is_empty() and on_crossing and _world._traffic._owners.get(node) == holder, "A holder stopped by a tap while on a level crossing keeps the junction, so it can clear the crossing")
	# 2. A car that turned round at a dead end keeps its edge but runs the other
	# way: where it stood before counts only on the same lane.
	await _fresh()
	var traffic = _world._traffic
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	var car := _junction_car(0, 300.0, 1)
	_world._traffic.adopt_network()
	traffic._substep_serial = 7
	car.step_serial = 7
	car.step_from = 5.0
	car.step_lane = car.edge * 2
	var turned: bool = traffic._start_progress(car) == car.progress and car.progress != 5.0
	car.step_lane = car.edge * 2 + 1
	var same: bool = traffic._start_progress(car) == 5.0
	_check(turned and same, "Where a car stood at the start of the substep counts only while it is on the same lane, not after turning round")
	# 3. A side winner whose way out is blocked by a parked car has no real chance:
	# its protection starts only once the way is clear, and starts afresh after.
	await _fresh()
	traffic = _world._traffic
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	_world._roads.apply_sign(_sign_node(), "main")
	var side := _junction_car(1, 150.0, -1)
	var blocker := _junction_car(0, 520.0, 1)
	_world._traffic.adopt_network()
	_check(_aim(side, SIGN_EAST), "Parked exit: the side car can be sent right")
	_to_line(side)
	blocker.stopped = true
	node = _sign_node()
	side.priority_since = 1.0
	traffic._sim_time = 10.0
	var waits: bool = _snapshot_of(node).give_up == side and side.won_since < 0.0
	blocker.progress += 300.0
	blocker.pose()
	traffic._sim_time = 10.5
	var starts: bool = _snapshot_of(node).give_up == side and side.won_since == 10.5
	blocker.progress -= 300.0
	blocker.pose()
	traffic._sim_time = 11.0
	var lost: bool = _snapshot_of(node).give_up == side and side.won_since < 0.0
	_check(waits and starts and lost, "A side winner's protection starts only when its turn is clear of a parked car, and starts afresh when it is blocked again")


func _junction_sign_editing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	_world._history.clear()
	_tool(Action.SIGNS)
	_check(_world._toolbar.group_menu_open(Action.SIGNS), "The Značky button opens its menu")
	_tool(Action.SIGN_MAIN)
	await process_frame
	_check(_world._roads.signs_shown and _world._toolbar._buttons[Action.SIGNS].icon_action == Action.SIGNS, "With a sign tool the junctions are lit and the button keeps its sign icon")
	_tap_world(Vector2(420, 350))
	_check(_world._roads.signs.is_empty() and _world._history.is_empty() and _world._toolbar._play_notice.visible, "A tap beside a junction lays no sign and hints at the junction")
	_tap_world(Vector2(650, 350), true)
	_check(_world._roads.signs.size() == 1 and _world._history.size() == 1 and _main_is(_sign_node(), SIGN_WEST, SIGN_EAST), "A touch on the junction lays the straight main road as one step")
	_tap_world(Vector2(655, 348))
	_check(_world._history.size() == 2 and not _main_is(_sign_node(), SIGN_WEST, SIGN_EAST), "A second tap turns the main road, as another step")
	_world._undo_last_track()
	_check(_main_is(_sign_node(), SIGN_WEST, SIGN_EAST), "Undo returns the previous main road")
	_world._undo_last_track()
	_check(_world._roads.signs.is_empty() and _world.world_state.road_sign_marks.is_empty(), "Undo removes the signs")
	_world._redo_last_action()
	_check(_main_is(_sign_node(), SIGN_WEST, SIGN_EAST), "Redo lays them again")
	_tool(Action.SIGNS)
	_tool(Action.SIGN_STOP)
	_tap_world(Vector2(650, 350))
	_check(_world._roads.sign_nodes[_sign_node()].stop, "The STOP tool switches the side road to STOP")
	_tool(Action.SIGNS)
	_tool(Action.SIGN_ERASE)
	_tap_world(Vector2(650, 350))
	_check(_world._roads.signs.is_empty() and _world._history.size() == 3, "The sign eraser clears the junction in one step")
	_world._undo_last_track()
	_check(_world._roads.sign_nodes.has(_sign_node()) and _world._roads.sign_nodes[_sign_node()].stop, "Undo of the eraser brings the STOP junction back")
	# The road eraser cuts the side road away: the junction and its signs go,
	# undo brings both; a cancelled eraser stroke keeps them.
	_tool(Action.ROADS)
	_tool(Action.ROAD_ERASE)
	var depth: int = _world._history.size()
	_mouse(true, _screen(Vector2(600, 395)))
	var motion := InputEventMouseMotion.new()
	motion.position = _screen(Vector2(700, 395))
	root.push_input(motion, true)
	_check(_world._roads.signs.is_empty(), "Erasing the side road at the junction drops its signs at once")
	_world._cancel_interaction()
	_world._clear_press()
	_check(_world._roads.signs.size() == 1 and _world._roads.sign_nodes.has(_sign_node()), "A cancelled eraser stroke keeps the junction and its signs")
	_stroke([Vector2(600, 395), Vector2(700, 395)])
	_check(_world._roads.signs.is_empty() and _sign_node() < 0 and _world._history.size() == depth + 1, "The road eraser removes the junction with its signs in one step")
	_world._undo_last_track()
	_check(_sign_node() >= 0 and _world._roads.sign_nodes.has(_sign_node()) and _world._roads.sign_nodes[_sign_node()].stop, "Undo returns the side road with its STOP sign")
	# Rebuilding the junction: a new arm drawn into it becomes a side road; a
	# slightly moved junction keeps its signs; a lost main arm drops them.
	_tool(Action.ROADS)
	_tool(Action.ROAD)
	_stroke([Vector2(650, 120), Vector2(650, 220), Vector2(650, 350)])
	var node := _sign_node()
	var kinds: Array = _world.world_state.road_sign_marks.map(func(mark): return mark.kind)
	_check(node >= 0 and _world._roads.network.nodes[node].ports.size() == 4 and _main_is(node, SIGN_WEST, SIGN_EAST) and kinds.count("main") == 2 and kinds.count("stop") == 2,
		"A road drawn into the junction becomes another side road with the same sign (%s)" % str(kinds))
	_world._undo_last_track()
	_check(_sign_node() >= 0 and _world._roads.network.nodes[_sign_node()].ports.size() == 3 and _world.world_state.road_sign_marks.size() == 3, "Undo of the new arm returns the T junction with its signs")
	_world._roads.replace([PackedVector2Array([Vector2(200, 356), Vector2(1100, 356)]), PackedVector2Array([Vector2(656, 356), Vector2(656, 650)])])
	_check(_world._roads.signs.size() == 1 and _world._roads.sign_nodes.size() == 1, "A junction rebuilt a few units away keeps its signs")
	_world._roads.replace([PackedVector2Array([Vector2(650, 356), Vector2(1100, 356)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 650)])])
	_check(_world._roads.signs.is_empty(), "A junction that lost a main arm drops its signs; the rest is never left as only side roads")
	# A new world starts without signs; undo brings them back.
	_world._roads.replace(_sign_layout("T"))
	_world._roads.apply_sign(_sign_node(), "main")
	_world._reset_world()
	_check(_world._roads.signs.is_empty() and _world.world_state.road_sign_marks.is_empty(), "A new world has no signs")
	_world._undo_last_track()
	_check(_world._roads.signs.size() == 1, "Undo of the new world returns the signs")


func _junction_sign_review() -> void:
	var Signs = Main.Roads.Signs
	# Two side roads reach the give-up in the same step: exactly one goes, the
	# first in the car list, whatever order they are listed in.
	for reverse_order in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace([PackedVector2Array([Vector2(-1100, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 650)])])
		_world._roads.apply_sign(_sign_node(), "main")
		_choose_main(_sign_node(), SIGN_WEST, SIGN_EAST)
		var north := _junction_car(1, 100.0, 1)
		var south := _junction_car(1, 400.0, -1)
		var stream: Array = []
		for i in 22: stream.append(_junction_car(0, 1700.0 - 52.0 * i, 1, "car", 5 + i * 7))
		if reverse_order:
			_world._cars.erase(north)
			_world._cars.append(north)
		_world._traffic.adopt_network()
		for car in stream: _aim(car, SIGN_EAST)
		var first: Node2D = null
		var both := false
		var same_start := false
		var started_at := -1.0
		for i in roundi(16.0 / (1.0 / 60)):
			_world._traffic.step(1.0 / 60)
			if first == null and north.priority_since >= 0.0 and south.priority_since >= 0.0:
				same_start = north.priority_since == south.priority_since
				started_at = north.priority_since
			if first == null:
				if not north.turn.is_empty(): first = north
				elif not south.turn.is_empty(): first = south
			if first != null:
				both = not north.turn.is_empty() and not south.turn.is_empty() and north.turn.distance < 1.0 and south.turn.distance < 1.0
				break
		var expected: Node2D = north if _world._cars.find(north) < _world._cars.find(south) else south
		_check(same_start and first == expected and not both and _world._traffic._sim_time - started_at >= _world._traffic.SIGN_GIVE_UP - 0.05, "Two side roads giving up in one step: only the first in the car list goes (%s)" % ("reversed" if reverse_order else "listed"))
	# The main road waits only for a side car really ready at its line, not for
	# one held further back (by a closed crossing or a car in front).
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	var node := _sign_node()
	_world._roads.apply_sign(node, "main")
	var side := _junction_car(1, 80.0, -1)
	var main_car := _junction_car(0, 330.0, 1)
	_world._traffic.adopt_network()
	_world._traffic._sim_time = 20.0
	side.priority_since = 10.0
	side.speed = 0.0
	var arms: Dictionary = _world._traffic._arms(node)
	var sign: Dictionary = _world._roads.sign_nodes[node]
	var held_back: bool = _world._traffic._give_up_winner(node, arms, sign) == null and _world._traffic._right_of_way(main_car, node) == 0
	var line: float = _world._roads.network.edges[side.edge].length - _world._traffic._trim(side.edge, node)
	side.offset = 300.0 - line - 0.3
	_world._traffic._bind(side)
	side.priority_since = 10.0
	side.pose()
	side.plan = _world._traffic._plan(side, node, _world._traffic._trim(side.edge, node))
	var at_line: bool = _world._traffic._give_up_winner(node, arms, sign) == side and _world._traffic._right_of_way(main_car, node) == 1
	_check(held_back and at_line, "The main road waits for a side car that gave up only once it stands at its line")
	_world._roads.apply_sign(node, "stop")
	side.priority_since = 10.0
	_check(_world._traffic._give_up_winner(node, arms, _world._roads.sign_nodes[node]) == null, "A side car that has not stood at its STOP does not stop the main road")
	# A STOP laid while a car already holds the junction: it still stands first.
	for keep_reservation in [false, true]:
		await _fresh()
		_world._traffic.set_process(false)
		_world._roads.replace(_sign_layout("T"))
		node = _sign_node()
		var car := _junction_car(1, 150.0, -1)
		_world._traffic.adopt_network()
		for i in 180:
			_world._traffic.step(1.0 / 60)
			if _world._traffic._owners.get(node) == car: break
		var reserved: bool = _world._traffic._owners.get(node) == car and car.turn.is_empty()
		_world._roads.apply_sign(node, "stop")
		if keep_reservation: _world._traffic._owners[node] = car
		var stood := -1.0
		var went := -1.0
		for i in 360:
			var before: Vector2 = car.position
			_world._traffic.step(1.0 / 60)
			if stood < 0.0 and before.distance_to(car.position) < 0.001 and car.turn.is_empty(): stood = i / 60.0
			if not car.turn.is_empty():
				went = i / 60.0
				break
		_check(reserved and stood >= 0.0 and went - stood >= 0.95, "STOP laid after the car reserved the junction (%s): it still stands at the line first" % ("kept" if keep_reservation else "released"))
	# _free_exit: a side car does not take the junction over from a stalled main
	# holder while main traffic comes, or before its STOP; only when it is itself
	# what blocks the holder's turn.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	node = _sign_node()
	_world._roads.apply_sign(node, "main")
	_choose_main(node, SIGN_WEST, SIGN_EAST)
	var holder := _junction_car(0, 300.0 - _world._traffic.JUNCTION_APPROACH + 150.0, 1)
	var waiting_side := _junction_car(1, 400.0 - 150.0 + _world._traffic.JUNCTION_APPROACH, -1)
	var coming := _junction_car(0, 540.0, -1)
	_world._traffic.adopt_network()
	_world._traffic._owners[node] = holder
	for exit in 3:
		holder.plan = _world._traffic._plan(holder, node, _world._traffic._trim(holder.edge, node), exit)
		if holder.plan.points[3].x > 700.0: break  # Straight on to the east.
	for car in [holder, waiting_side]:
		car.waiting = true
		car.wait_seconds = 3.0
	_world._traffic._free_exit(waiting_side)
	var kept_main: bool = _world._traffic._owners.get(node) == holder
	coming.offset = 2000.0
	coming.road = -1
	_world._cars.erase(coming)
	_world._traffic._free_exit(waiting_side)
	var took_free: bool = _world._traffic._owners.get(node) == waiting_side
	_check(kept_main and took_free, "A stalled main holder is passed by a side car only when no main traffic comes")
	_check(not _world._traffic._blocks_plan(holder, waiting_side), "The side car at its own line does not block the holder's straight turn")
	# Signs and rebuilt junctions: a nearer new junction without the main arms
	# does not hide the old one; merged junctions keep the better fitting sign;
	# the main arms are chosen together, not one after the other.
	# On the bare network (no road clean-up in between): the junction moved 20
	# units, a new one 12 units away has no east arm.
	var network = Main.Roads.Network.new()
	network.rebuild([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(670, 350), Vector2(670, 650)]),
		PackedVector2Array([Vector2(600, 412), Vector2(648, 362), Vector2(560, 380)]), PackedVector2Array([Vector2(648, 362), Vector2(648, 378)])])
	var found: Dictionary = Signs.resolve(network, [{"at": Vector2(650, 350), "main": PackedVector2Array([SIGN_WEST, SIGN_EAST]), "stop": false}])
	var near_foreign: int = Signs.junction_at(network, Vector2(648, 362), 3)
	var moved: int = Signs.junction_at(network, Vector2(670, 350), 3)
	_check(near_foreign >= 0 and moved >= 0 and found.nodes.has(moved) and found.records.size() == 1 and found.records[0].at == Vector2(670, 350), "A shifted junction keeps its sign although a nearer new junction lacks the main arms")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("X"))
	_world._roads.signs = [{"at": Vector2(670, 350), "main": PackedVector2Array([SIGN_NORTH, SIGN_SOUTH]), "stop": true}, {"at": Vector2(652, 350), "main": PackedVector2Array([SIGN_WEST, SIGN_EAST]), "stop": false}]
	_world._roads.resolve_signs()
	_check(_world._roads.signs.size() == 1 and _main_is(_sign_node(), SIGN_WEST, SIGN_EAST) and not _world._roads.sign_nodes[_sign_node()].stop, "Two signs on one merged junction: the closer fit keeps it, not the first listed")
	var up := Vector2.from_angle(-PI / 6.0)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 350) + up * 400.0])])
	_world._roads.signs = [{"at": Vector2(650, 350), "main": PackedVector2Array([Vector2.from_angle(-deg_to_rad(12.0)), Vector2.from_angle(deg_to_rad(15.0))]), "stop": false}]
	_world._roads.resolve_signs()
	var tilted := Signs.junction_at(_world._roads.network, Vector2(650, 350), 5)
	_check(_world._roads.signs.size() == 1 and _main_is(tilted, up, SIGN_EAST), "Both main arms are matched together, so the first direction does not take the only arm the second fits")
	# A drag away from the junction and back is no tap.
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace(_sign_layout("T"))
	_world._history.clear()
	_tool(Action.SIGNS)
	_tool(Action.SIGN_MAIN)
	_stroke([Vector2(650, 350), Vector2(800, 350), Vector2(650, 350)])
	_check(_world._roads.signs.is_empty() and _world._history.is_empty(), "Dragging off the junction and back lays no sign")
	# 3D batches are split by cell, so the visibility range holds near the camera.
	var parent := Node3D.new()
	var marks: Array = []
	for at in [Vector2(0, 0), Vector2(30, 0), Vector2(9000, 0), Vector2(9030, 0)]: marks.append({"position": at, "facing": Vector2.RIGHT, "kind": "main"})
	var batches: Array = preload("res://scripts/view3d/sign_models.gd").build(parent, marks, false, null, {})
	var spread := 0.0
	for batch in batches:
		for i in batch.multimesh.instance_count:
			spread = maxf(spread, batch.multimesh.get_instance_transform(i).origin.distance_to(batch.multimesh.get_instance_transform(0).origin))
	_check(batches.size() == 2 and spread <= 4.0 * 1.5, "Distant junction signs go to separate 3D batches")
	parent.free()


func _parallel_road_traffic() -> void:
	for folded in [true, false]:
		await _fresh()
		_world._traffic.set_process(false)
		_stroke([Vector2(200, 350), Vector2(1100, 350)])
		if folded:
			_world._roads.replace([PackedVector2Array([Vector2(600, 100), Vector2(600, 389), Vector2(1100, 389)])])
		else:
			_world._roads.replace([PackedVector2Array([Vector2(600, 100), Vector2(600, 600)]), PackedVector2Array([Vector2(600, 389), Vector2(1100, 389)])])
		_world._place_car(Vector2(680, 376))
		var car = _world._cars[0]
		var train = Main.Train.new()
		train.network = _world._network
		train.setup(_world._tracks[0], Color.RED, 3)
		_world._train_layer.add_child(train)
		_world._trains.append(train)
		train.set_process(false)
		var crossing: Dictionary = _world._roads.crossings[0]
		crossing.feature.set_process(false)
		if folded:
			car.road = 0
			car.offset = 304  # Parallel lane just beyond the bend, still near crossing's stop line.
			car.direction = -1
			_world._traffic.adopt_network()
			train.restore_parked(355, 1, 1, 64)
			train.set_stopped(false)
			_check(not _world._traffic._occupies(car, crossing) and _world._traffic.train_crossing_limit(train) < 0, "Parallel car near same road's crossing approach is clear when real body fits beside railway")
		for direction in [1, -1]:
			car.road = 0 if folded else 1
			car.offset = 369 if folded else 80
			car.direction = -1
			car.stopped = true
			car.turn = {}
			_world._traffic.adopt_network()
			train.restore_parked(420 if direction > 0 else 540, direction, direction, 64)
			train.set_stopped(false)
			crossing.feature._process(1)
			_check(not _world._traffic._on_crossing(car) and _world._traffic.train_crossing_limit(train) < 0, "Nearby parallel lane outside crossing does not reserve or obstruct railway, including folded road and either train direction")
			var parked: Vector2 = car.position
			var passed := false
			var safe := true
			for frame in 300:
				train._process(1.0 / 60)
				crossing.feature._process(1.0 / 60)
				_world._traffic.step(1.0 / 60)
				safe = safe and _world._traffic.clear_pose(car, car.position, car.rotation)
				var beyond: bool = train.cars[0].position.x > 850 if direction > 0 else train.cars[0].position.x < 500
				passed = passed or beyond
			_check(passed and safe and car.stopped and car.position == parked, "Train passes parked car on parallel road without collision, forced car departure or mutual waiting")
	# A source road can turn into the actual crossing: retain that protection.
	var car = _world._cars[0]
	var train = _world._trains[0]
	var crossing: Dictionary = _world._roads.crossings[0]
	car.road = 1
	car.offset = 26
	car.direction = -1
	car.choice = 2
	car.stopped = false
	_world._traffic.adopt_network()
	var node: int = _world._roads.network.edges[car.edge].from
	car.plan = _world._traffic._plan(car, node, 26)
	car.turn = car.plan.duplicate(true)
	car.turn.erase("angle")
	car.turn_curve = Main.RoadCar.curve_from(car.turn.points)
	car.turn.distance = car.turn_curve.get_baked_length() - 0.01
	car.pose()
	train.restore_parked(car.position.x - 200 - 60, 1, 1, 64)
	train.set_stopped(false)
	_check(car.turn.road == 0 and _world._traffic._occupies(car, crossing) and _world._traffic.train_crossing_limit(train) == 0, "Car actually turning from another road onto crossing still stops approaching train")
	car.turn = {}
	car.road = -1
	car.stopped = true
	car.position = Vector2(680, 385)
	car.rotation = 0
	train.restore_parked(420, 1, 1, 64)
	train.set_stopped(false)
	var beside: float = _world._traffic.train_crossing_limit(train)
	car.position.y = 350
	_check(beside < 0 and _world._traffic.train_crossing_limit(train) < 0, "Detached car never reserves a crossing or stops a train, even when placed directly on rails")
	_check(_world._traffic.clear_pose(car, train.cars[0].global_position, 0), "Detached car has no general body collision against a nearby train")
	# Legacy worlds can have a road so close that vehicle drawings overlap.
	# Without a real crossing, neither driver should wait for the other.
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_world._roads.replace([PackedVector2Array([Vector2(200, 330), Vector2(1100, 330)])])
	_world._place_car(Vector2(500, 343))
	car = _world._cars[0]
	_tool(Action.TRAIN)
	_stroke([Vector2(500, 350)])
	train = _world._trains[0]
	train.set_process(false)
	train.honk()
	_check(_world._roads.crossings.is_empty() and _world._traffic.clear_pose(car, car.position, car.rotation) and _world._traffic.train_crossing_limit(train) < 0, "Overlapping vehicle drawings on a parallel road do not create an implicit crossing")
	var head: float = train._head
	var start: Vector2 = car.position
	train._process(0.25)
	_world._traffic.step(0.25)
	_check(train._head > head and car.position.distance_to(start) > 0.1, "Train and moving car continue independently on close parallel routes")


func _car_route_choices() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)]), PackedVector2Array([Vector2(650, 150), Vector2(650, 650)])])
	_world._place_car(Vector2(550, 413))
	var approaching = _world._cars[0]
	approaching.choice = 0  # Repeatable random sequence; production cars get independent seeds.
	var directions := [0, 0, 0]  # Left, straight, right from the same approach.
	var valid := true
	for visit in 48:
		approaching.road = 0
		approaching.offset = 350
		approaching.direction = 1
		approaching.turn = {}
		approaching.speed = 0
		_world._traffic.adopt_network()
		for frame in 180:
			_world._traffic.step(1.0 / 60)
			if not approaching.turn.is_empty(): break
		if approaching.turn.is_empty():
			valid = false
			continue
		var angle: float = approaching.plan.angle
		valid = valid and absf(angle) < PI - 0.1
		directions[1 if absf(angle) < 0.1 else (0 if angle < 0 else 2)] += 1
	_check(valid and directions.min() >= 8 and directions.max() <= 30, "Repeated arrivals from same approach randomly use left, straight and right without strong direction bias")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)]), PackedVector2Array([Vector2(650, 400), Vector2(650, 150)])])
	_world._place_car(Vector2(663, 250))
	var car = _world._cars[0]
	car.choice = 0
	var left := false
	var right := false
	var branch := false
	var safe := true
	for i in 7200:
		safe = _advance_cars(1.0 / 60) and safe
		left = left or car.position.x < 400
		right = right or car.position.x > 900
		branch = branch or (i > 1200 and car.road == 1)
	_check(left and right and branch and safe, "Repeated dead-end returns explore both junction exits instead of cycling between same two roads")
	var node: int = _world._roads.network.edges[car.edge].to if car.direction > 0 else _world._roads.network.edges[car.edge].from
	var choice: int = car.choice
	var plan: Dictionary = _world._traffic._plan(car, node, 26)
	_check(car.choice == choice and plan == _world._traffic._plan(car, node, 26), "Planning remains deterministic and does not consume saved route-choice state")
	await _fresh()
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 400), Vector2(1100, 400)]),
		PackedVector2Array([Vector2(640, 400), Vector2(640, 150)]), PackedVector2Array([Vector2(720, 400), Vector2(720, 600)])])
	for point in [Vector2(570, 413), Vector2(790, 387)]: _world._place_car(point)
	var east = _world._cars[0]
	var west = _world._cars[1]
	east.choice = 2
	west.choice = 2
	var east_passed := false
	var west_passed := false
	safe = true
	for i in 720:
		safe = _advance_cars(1.0 / 60) and safe
		east_passed = east_passed or east.position.x > 800 or east.road == 2
		west_passed = west_passed or west.position.x < 550 or west.road == 1
	_check(east_passed and west_passed and safe, "Opposing cars clear two close junctions without retaining each other's previous reservation")


func _car_editing() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.CAR)
	_stroke([Vector2(500, 443)])
	var car = _world._cars[0]
	var before: Dictionary = car.capture_motion()
	_mouse(true, _screen(car.position))
	_motion_world(Vector2(750, 300))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(Vector2(750, 300)))
	_check(car.capture_motion() == before and _world._dragged_car == null, "Cancelled car drag restores exact lane, motion intent and position")
	_stroke([car.position, Vector2(750, 443)])
	_check(car.road == 0 and car.stopped and car.position.distance_to(Vector2(750, 443)) < 0.1, "Dragging car repositions it on free lane and parks it")
	_world._undo_last_track()
	_check(car.position == before.position and not car.stopped, "Undo car drag restores original pose and driving intent")
	_world._redo_last_action()
	var pose: Vector2 = car.position
	_tool(Action.ROAD)
	_mouse(true, _screen(Vector2(300, 200)))
	_motion_world(Vector2(1000, 200))
	_world._traffic._process(0.2)
	_check(car.position == pose, "Drawing preview pauses cars before replacing derived graph")
	_mouse(false, _screen(Vector2(1000, 200)))
	_check(car.road == 0 and car.position == pose, "Unrelated new road preserves car lane and position")
	_tool(Action.ROAD_ERASE)
	_stroke([car.position])
	_check(car.road == -1 and car.stopped and car.position == pose, "Erasing road below car parks it in place without teleporting or deleting it")
	_tool(Action.TRACK)
	_tap_world(car.position)
	_check(car.stopped and Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Tapping detached car keeps valid parked save and explains how to return it to road")
	_world._undo_last_track()
	_check(car.road == 0 and car.position == pose, "Undo road eraser restores car binding with road")
	_tool(Action.HAND)
	var bin: Vector2 = _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_stroke([car.position, car.position + Vector2(0, -80), bin])
	_check(_world._cars.is_empty(), "Car can be carried to shared trash target")
	_world._undo_last_track()
	_check(_world._cars.size() == 1 and car.position == pose, "Undo restores removed car")
	_world._reset_world()
	_check(_world._cars.is_empty(), "Reset clears personal cars")
	_world._undo_last_track()
	_check(_world._cars.size() == 1 and car.road == 0, "Undo reset restores car and road graph")


func _traffic_broadphase() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	var other := Main.RoadCar.new()
	other.world = _world
	other.road = 0  # On the road: a car with no road and no lot is detached and not an obstacle.
	other.position = Vector2(900, 500)
	_world.add_child(other)
	_world._cars.append(other)
	_world._traffic._build_spacing_grid()
	var equivalent := true
	for angle in [0.0, PI / 6, PI / 2, PI]:
		other.rotation = angle
		for radius in [18.0, 20.99, 21.01, 35.0, 36.99, 37.01, 90.0]:
			for i in 24:
				var point: Vector2 = other.position + Vector2.from_angle(TAU * i / 24.0) * radius
				var heading: float = TAU * i / 17.0
				var exact: bool = _world._traffic._car_gap(point, heading, other) >= _world._traffic.GAP
				equivalent = equivalent and _world._traffic._clear_cars(null, point, heading, _world._traffic.GAP, point, heading) == exact
	_check(equivalent, "Broad-phase car clearance matches exact capsule distances at spacing boundaries and angles")
	other.turn = {"distance": 0.0}
	other.turn_curve = Main.RoadCar.curve_from(PackedVector2Array([Vector2(900, 500), Vector2(750, 500), Vector2(650, 500), Vector2(500, 500)]))
	_world._traffic._index_spacing_car(other)
	_check(not _world._traffic._clear_cars(null, Vector2(600, 500), 0, 21, Vector2(600, 500), 0), "A distant turning car still reserves the path it will drive through")
	other.turn = {}
	other.kind = "bus"
	other.position = Vector2(-96.1, -0.1)
	_world._traffic._index_spacing_car(other)
	var bus_clearance := true
	for x in [-160.0, -120.0, -96.0, -72.0, -48.0, -0.01, 0.01]:
		var point := Vector2(x, -0.1)
		bus_clearance = bus_clearance and _world._traffic._clear_cars(null, point, 0, 21, point, 0) == (_world._traffic._car_gap(point, 0, other) >= 21)
	_check(bus_clearance and other not in _world._traffic._spacing_grid.get(Vector2i(9, 5), []), "Grid updates moved buses across negative cells and removes their old position")
	_world._traffic._clear_spacing_grid()
	_check(not _world._traffic._using_spacing_grid, "Placement and hand movement outside a simulation step use live poses")


func _sound_and_music() -> void:
	await _fresh()
	var sound = _world._soundscape
	_check(sound.enabled and not sound.player.playing, "Music waits for first genuine input instead of autoplaying on load")
	_control_tap(Action.MUSIC, true)
	await process_frame
	_check(sound.player.playing and not sound.player.stream_paused, "Native first touch unlocks background music")
	_check(sound.player.stream is AudioStreamOggVorbis and not sound.player.stream.loop and sound.player.stream.get_length() > 40, "Every recording is an Ogg that plays once before the next track")
	_tap_music_control(false, true)
	Support.advance_animations(self, 2)
	_check(not sound.enabled and sound.player.stream_paused and _world._toolbar._music.icon_action == Action.MUSIC_OFF, "Music off fades independently of effects and shows crossed-out note")
	var history: int = _world._history.size()
	_tap_music_control(false)
	Support.advance_animations(self, 2)
	_check(sound.enabled and sound.player.playing and not sound.player.stream_paused and _world._history.size() == history, "Music resumes without adding scene undo entry")
	_world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var position: float = sound.player.get_playback_position()
	await create_timer(0.08).timeout
	_check(sound.player.stream_paused and absf(sound.player.get_playback_position() - position) < 0.03, "Backgrounding pauses actual playback at its position")
	_world.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_check(_world.simulation_paused and sound.player.stream_paused and sound.enabled, "Foreground keeps game and enabled music paused until explicit play")
	_world.set_simulation_paused(false)
	_check(not sound.player.stream_paused, "Explicit play resumes previously enabled music")
	_world.set_simulation_paused(true)
	_world._set_music(false)
	_world.set_simulation_paused(false)
	_check(not sound.enabled and sound.player.stream_paused, "Resuming play respects music disabled while paused")
	_world.set_simulation_paused(true)
	_world._set_music(true)
	_check(sound.enabled and sound.player.stream_paused, "Enabling music during pause keeps playback silent")
	_world.set_simulation_paused(false)
	_world._set_evening(true)
	await create_timer(1.4).timeout
	_check(is_equal_approx(sound._level, -18.0), "Music level is independent of scene light")
	var ending = sound.player
	sound.player.play(sound.player.stream.get_length() - 0.04)
	await create_timer(0.14).timeout
	_check(sound.player != ending and sound.player.playing and sound.player.get_playback_position() < 0.5, "Actual playback completion advances instead of looping even when clock was bypassed")
	_world._reset_world()
	_check(sound.enabled and sound.player.playing, "Reset preserves music preference and playback")
	_world._set_music(false)
	_world._undo_last_track()
	_check(not sound.enabled, "Scene undo preserves independent music preference")
	_control_tap(Action.ENVIRONMENT, true)
	await process_frame
	var wide_panel: Rect2 = _world._toolbar._environment_panel.get_global_rect()
	var wide_gap: float = wide_panel.end.y - _world._toolbar._buttons[Action.DAY].get_global_rect().end.y
	_check(wide_gap >= 0.0 and wide_gap <= 12.0 * _world._toolbar._ui_scale, "Environment menu has no trailing empty row at desktop size")
	_world._toolbar.close_menus()
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	_control_tap(Action.ENVIRONMENT, true)
	await process_frame
	var panel: Rect2 = _world._toolbar._environment_panel.get_global_rect()
	var compact_gap: float = panel.end.y - _world._toolbar._buttons[Action.DAY].get_global_rect().end.y
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel) and _world._toolbar._environment_rows.size() == 3 and compact_gap >= 0.0 and compact_gap <= 12.0 * _world._toolbar._ui_scale, "Environment fits narrow viewport tightly with music moved to upper HUD")
	_world._toolbar.close_menus()
	_control_tap(Action.MUSIC, true)
	_tap_music_control(false, true)
	_check(sound.enabled and _world._toolbar._music_controls.opened, "Narrow native touch toggles music in its dedicated panel")
	await _fresh()
	_world._traffic.set_process(false)
	_tool(Action.ROAD)
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_tool(Action.CAR)
	_stroke([Vector2(500, 443)])
	var car = _world._cars[0]
	_mouse(true, _screen(car.position))
	_check(not car._horn.playing, "Car horn waits for confirmed tap release")
	_mouse(false, _screen(car.position))
	_check(car._horn.playing and car.stopped and car._horn.stream != _world._pop.stream, "Car tap plays distinct short horn while retaining stop toggle")
	await create_timer(0.08).timeout
	position = car._horn.get_playback_position()
	car.honk()
	_check(car._horn.get_playback_position() >= position - 0.01, "Rapid taps do not restart or stack overlapping car horns")
	car._horn.stop()
	_stroke([car.position, Vector2(800, 443)])
	_check(not car._horn.playing and car.position.distance_to(Vector2(800, 443)) < 0.1, "Car drag remains silent and still places on free lane")
	_mouse(true, _screen(car.position))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(car.position))
	_check(not car._horn.playing, "Cancelled car tap does not sound horn")


func _seasonal_music() -> void:
	# Každé roční období začíná svou skladbou; samostatný Soundscape s pevným datem nezávisí na světě.
	var pinned := {"year": 2026, "month": 1, "day": 15}
	for pair in [["winter", "snow-bells"], ["spring", "blossom-morning"], ["summer", "sunny-branch"], ["autumn", "golden-leaves"]]:
		var sound = Main.Soundscape.new()
		sound.set_clock(func(): return pinned)
		sound.set_season(pair[0])
		root.add_child(sound)
		_check(sound.current_track_id() == pair[1] and sound.resolved_playlist_id() == pair[0], "Season %s opens with its own piece %s" % [pair[0], pair[1]])
		sound.queue_free()
	var changing = Main.Soundscape.new()
	changing.set_clock(func(): return pinned)
	changing.set_season("spring")
	root.add_child(changing)
	changing.unlock()
	Support.settle_animations(self)
	changing.set_season("autumn")
	# The new piece is loaded on a thread first; the spring piece keeps sounding until then.
	var turned := await _pump_music(changing, func(): return changing.current_track_id() == "golden-leaves")
	_check(turned and is_instance_valid(changing._transition), "Autumn changes to its own piece with a crossfade")
	Support.advance_animations(self, 3)
	var kept: String = changing.current_track_id()
	changing.set_season("autumn")
	_check(changing.current_track_id() == kept and not is_instance_valid(changing._transition), "The same season does not restart the music")
	changing.queue_free()


func _music_catalog() -> void:
	var catalog = MusicCatalog
	var ids := {}
	var titled := true
	var files := true
	var credited := true
	var loop_off := true
	for entry in catalog.TRACKS:
		ids[entry.id] = true
		titled = titled and not String(entry.get("title", "")).is_empty()
		files = files and ResourceLoader.exists(catalog.path_of(entry.id))
		credited = credited and entry.has("author") and entry.has("license")
		if entry.has("source_url"):
			credited = credited and entry.has("license_url") and entry.has("original_title")
		var config := ConfigFile.new()
		loop_off = loop_off and config.load("res://sounds/music/%s.ogg.import" % entry.id) == OK and config.get_value("params", "loop", true) == false
	_check(titled, "Every catalogued track has a Czech title")
	_check(files, "Every catalogued track has its Ogg file in sounds/music")
	_check(credited, "Every track names its author and licence; new ones also link the licence and the source")
	_check(loop_off, "Every Ogg track is imported without looping, so each piece plays once")
	var references := true
	for list_id in catalog.playlist_ids():
		var entry: Dictionary = catalog.playlist(list_id)
		var used: Array = []
		if entry.has("groups"):
			for group in entry.groups: used.append_array(group.tracks)
		else:
			used.append_array(entry.get("tracks", []))
			used.append_array(entry.get("boost", []))
		for id in used: references = references and ids.has(id)
	_check(references, "Every playlist refers only to catalogued tracks")
	var advent: Dictionary = catalog.playlist("advent")
	_check(advent.groups.size() == 2 and advent.groups[0].per_cycle == 7 and advent.groups[1].per_cycle == 3, "Advent keeps seven atmosphere pieces and three carols in every cycle")
	var seasonal := true
	for season in catalog.SEASONS:
		seasonal = seasonal and catalog.has_playlist(season) and not catalog.playlist(season).get("boost", []).is_empty()
	_check(seasonal and catalog.season_playlist("autumn") == "autumn" and catalog.season_playlist("unknown") == "all_year", "Each season has a list with its own boosted piece; unknown seasons use the all-year list")


func _music_playlists() -> void:
	await _fresh()
	var world_sound = _world._soundscape
	var date := {"year": 2026, "month": 12, "day": 5}
	world_sound.set_clock(func(): return date)
	_world._set_season("winter")
	_check(world_sound.resolved_playlist_id() == "advent", "Winter in December plays the advent list in the game")
	_world._set_season("spring")
	_check(world_sound.resolved_playlist_id() == "spring", "Other seasons keep their own list in December")
	_world._set_season("winter")
	date["month"] = 1
	world_sound.refresh_clock()
	_check(world_sound.resolved_playlist_id() == "winter", "Winter in January plays the ordinary winter list")
	var catalog = MusicCatalog
	_check(catalog.resolve_playlist("spring", "winter", date) == "spring" and catalog.resolve_playlist("all_year", "winter", date) == "all_year", "An explicit list always wins over the season and the date")
	# December boundaries: advent from 1 December to 31 December, ordinary winter on 30 November and 1 January.
	var edges: Array = [[11, 30, "winter"], [12, 1, "advent"], [12, 31, "advent"], [1, 1, "winter"]]
	var sound = Main.Soundscape.new()
	sound.set_clock(func(): return date)
	root.add_child(sound)
	sound.set_season("winter")
	var boundaries := true
	for edge in edges:
		date["month"] = edge[0]
		date["day"] = edge[1]
		sound.refresh_clock()
		boundaries = boundaries and sound.resolved_playlist_id() == edge[2]
	_check(boundaries, "December 1 to 31 is advent and 30 November or 1 January is ordinary winter")
	date["month"] = 12
	date["day"] = 5
	sound.refresh_clock()
	# Advent: every cycle of ten picks holds seven atmosphere pieces and three carols.
	var atmosphere: Array = catalog.playlist("advent").groups[0].tracks
	var cycles := true
	for i in 20:
		var cycle: Array = sound._build_cycle("advent")
		var atmo := 0
		for id in cycle:
			if atmosphere.has(id): atmo += 1
		cycles = cycles and cycle.size() == 10 and atmo == 7
	_check(cycles, "Every advent cycle of ten holds seven atmosphere pieces and three carols")
	var picked_atmo := 0
	var repeats := 0
	var previous := ""
	for i in 100:
		var id: String = sound._choose_next()
		if atmosphere.has(id): picked_atmo += 1
		if id == previous: repeats += 1
		previous = id
		# The no-repeat rule compares with the piece that started, so each pick is treated as started here.
		sound._last = id
	_check(absi(picked_atmo - 70) <= 4 and repeats == 0, "Advent plays about 70 %% atmosphere and never the same piece twice in a row (%d of 100)" % picked_atmo)
	var winter_cycle: Array = sound._build_cycle("winter")
	_check(winter_cycle.size() == 7 and winter_cycle.count("snow-bells") == 2, "The season piece plays twice in every cycle of its list")
	# Every list runs without a back-to-back repeat, and a switch always lands on a piece of the new list.
	var back_to_back := false
	var contained := true
	for list_id in catalog.playlist_ids():
		if list_id == "auto": continue
		sound.set_playlist(list_id)
		await _pump_music(sound, func(): return catalog.playlist_contains(sound.resolved_playlist_id(), sound.current_track_id()))
		Support.advance_animations(self, 3)
		contained = contained and catalog.playlist_contains(sound.resolved_playlist_id(), sound.current_track_id())
		var last := ""
		for i in 30:
			var id: String = sound._choose_next()
			back_to_back = back_to_back or id == last
			last = id
			sound._last = id
	_check(not back_to_back and contained, "No list repeats a piece back to back, and a switch always lands on a piece of the chosen list")
	sound.queue_free()
	# Without a season piece, a shuffled list plays each of its eight pieces once before any repeat.
	var shuffle = Main.Soundscape.new()
	shuffle.set_clock(func(): return date)
	shuffle.set_playlist("all_year")
	root.add_child(shuffle)
	var seen := {shuffle.current_track_id(): true}
	for i in 7:
		seen[shuffle._choose_next()] = true
	_check(seen.size() == 8, "A shuffled list plays each of its pieces once before any repeats")
	shuffle.queue_free()


func _music_transitions() -> void:
	await _fresh()
	var sound = _world._soundscape
	sound.set_process(false)  # The test advances time by hand; real audio and crossfades keep running.
	sound.unlock()
	Support.settle_animations(self)
	sound.set_clock(func(): return {"year": 2026, "month": 1, "day": 15})
	sound.set_playlist("all_year")
	Support.advance_animations(self, 3)
	var outgoing = sound.player
	var length: float = outgoing.stream.get_length()
	var first: String = sound.current_track_id()
	outgoing.seek(length - 5.0)
	await create_timer(0.1).timeout
	sound._process(0.0)
	_check(sound._pending != "" and sound._transition == null and sound.player == outgoing and sound._last == first, "A piece five seconds from its end is staged in the background before any crossfade, and the playing piece is still the last one")
	outgoing.seek(length - 1.8)
	await create_timer(0.1).timeout
	# The staged piece starts once the thread has delivered it; until then the outgoing piece keeps playing.
	await _pump_music(sound, func(): return is_instance_valid(sound._transition))
	var incoming = sound.player
	_check(incoming != outgoing and outgoing.playing and incoming.playing and is_instance_valid(sound._transition) and sound.current_track_id() != first and sound._last == sound.current_track_id(), "The crossfade begins 2.4 s before the end and the outgoing piece keeps sounding")
	Support.advance_animations(self, 1.2)
	var blend: float = sound._mix
	_check(blend > 0.2 and blend < 0.8 and incoming.volume_db > -50 and outgoing.volume_db > -50, "The crossfade blends two audible recordings instead of cutting or leaving silence")
	_world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var incoming_position: float = incoming.get_playback_position()
	var outgoing_position: float = outgoing.get_playback_position()
	sound._process(600)
	await create_timer(0.08).timeout
	_check(incoming.stream_paused and outgoing.stream_paused and sound._mix == blend and absf(incoming.get_playback_position() - incoming_position) < 0.03 and absf(outgoing.get_playback_position() - outgoing_position) < 0.03, "Background pauses both real tracks and freezes the crossfade")
	_world.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_check(incoming.stream_paused and outgoing.stream_paused, "Foreground leaves both sides of an interrupted crossfade paused until play")
	_world.set_simulation_paused(false)
	_check(not incoming.stream_paused and not outgoing.stream_paused, "Explicit play resumes both sides of the crossfade")
	await create_timer(0.15).timeout
	_check(incoming.get_playback_position() > incoming_position + 0.05 and outgoing.get_playback_position() > outgoing_position + 0.05, "Resuming continues both pieces from where they paused instead of starting over")
	_world.set_simulation_paused(true)
	blend = sound._mix
	incoming_position = incoming.get_playback_position()
	outgoing_position = outgoing.get_playback_position()
	sound._process(600)
	await create_timer(0.08).timeout
	_check(incoming.stream_paused and outgoing.stream_paused and sound._mix == blend and absf(incoming.get_playback_position() - incoming_position) < 0.03 and absf(outgoing.get_playback_position() - outgoing_position) < 0.03, "Manual pause freezes actual music playback, the crossfade and the playlist clock")
	_world.set_simulation_paused(false)
	_world._set_music(false)
	blend = sound._mix
	sound._process(600)
	await create_timer(0.32).timeout
	_check(incoming.stream_paused and outgoing.stream_paused and sound._mix == blend, "Music off fades both pieces out and then freezes the crossfade")
	_world._set_music(true)
	_world._reset_world()
	_check(incoming.playing and outgoing.playing and not incoming.stream_paused and not outgoing.stream_paused, "A world reset keeps both music players during a transition")
	Support.advance_animations(self, 3)
	_check(sound.player.playing and not outgoing.playing and outgoing.stream == null and sound._transition == null, "A completed crossfade stops and releases the previous recording")
	# Rapid skips merge into one new piece: the taps only ask for it, and it starts once it is loaded.
	var before_skips: String = sound.current_track_id()
	sound.next_track()
	sound.next_track()
	sound.next_track()
	var skipped := await _pump_music(sound, func(): return sound.current_track_id() != before_skips and is_instance_valid(sound._transition))
	Support.advance_animations(self, 3)
	_check(skipped and sound._transition == null and not sound._queued and sound.player.playing and not sound.player.stream_paused and sound.current_track_id() != before_skips, "Rapid skips merge into one new piece that leaves one piece playing")
	# Skipping while muted picks a new piece but keeps both recordings silent and paused.
	sound.set_enabled(false)
	Support.advance_animations(self, 1)
	var before: String = sound.current_track_id()
	sound.next_track()
	await _pump_music(sound, func(): return sound.current_track_id() != before)
	await create_timer(0.4).timeout
	_check(sound.current_track_id() != before and not sound.enabled and sound.player.stream_paused and sound._standby.stream_paused and sound._mix == 0, "Skipping muted music selects a new piece and keeps both recordings paused")
	# Windows keeps the music through Alt+Tab but pauses it while the window is minimised.
	sound.set_enabled(true)
	Support.advance_animations(self, 1.5)
	sound.set_window_probe(func(): return true)
	_check(not sound.audible() and sound.player.stream_paused, "A minimised Windows window pauses the music")
	sound.set_window_probe(func(): return false)
	_check(sound.audible() and not sound.player.stream_paused, "Restoring the window resumes the same music")


## Lets a soundscape run the way the game runs it, a frame at a time, until the condition holds: the threaded
## loader answers in its own time. A soundscape that processes itself is only waited on.
func _pump_music(sound, done: Callable, frames := 300) -> bool:
	for frame in frames:
		if not sound.is_processing(): sound._process(0.0)
		if done.call(): return true
		await process_frame
	return done.call()


## Stands in for the threaded loader: a request can be held back for some polls or reported as failed.
## Every hand-back is recorded, so a test sees whether the request's token was released.
class FakeLoader extends RefCounted:
	var requested: Array = []
	var collected: Array = []
	var holds: Dictionary = {}
	var failing: Dictionary = {}

	func request(path: String) -> int:
		requested.append(path)
		return ResourceLoader.load_threaded_request(path, "AudioStreamOggVorbis", false, ResourceLoader.CACHE_MODE_REUSE)

	func status(path: String) -> int:
		if holds.get(path, 0) > 0:
			holds[path] -= 1
			return ResourceLoader.THREAD_LOAD_IN_PROGRESS
		if failing.has(path): return ResourceLoader.THREAD_LOAD_FAILED
		return ResourceLoader.load_threaded_get_status(path)

	func get_resource(path: String) -> Resource:
		collected.append(path)
		var resource := ResourceLoader.load_threaded_get(path)
		return null if failing.has(path) else resource


func _music_loader() -> void:
	await _fresh()
	var sound = _world._soundscape
	sound.set_process(false)  # The test advances time by hand, as in the transitions test.
	sound.unlock()
	Support.settle_animations(self)
	sound.set_clock(func(): return {"year": 2026, "month": 1, "day": 15})
	sound.set_playlist("all_year")
	Support.advance_animations(self, 3)
	var fake := FakeLoader.new()
	sound.set_loader(fake)
	# A delayed load: the playing piece keeps sounding until the staged one arrives, then the crossfade starts.
	var outgoing = sound.player
	var first: String = sound.current_track_id()
	var length: float = outgoing.stream.get_length()
	outgoing.seek(length - 5.0)
	await create_timer(0.1).timeout
	sound._process(0.0)
	var staged: String = sound._pending
	var staged_path := MusicCatalog.path_of(staged)
	_check(fake.requested.has(staged_path) and sound._last == first, "The next piece is requested from the loader five seconds before its end, and the playing piece still counts as the last one")
	fake.holds[staged_path] = 4
	outgoing.seek(length - 1.8)
	await create_timer(0.1).timeout
	sound._process(0.0)
	_check(sound.current_track_id() == first and outgoing.playing and sound._transition == null, "A piece still loading does not cut the current one: it keeps sounding")
	var started := await _pump_music(sound, func(): return is_instance_valid(sound._transition))
	_check(started and sound.current_track_id() == staged and sound._last == staged and fake.collected.count(staged_path) == 1, "The delayed piece starts when it arrives, and its request is handed back exactly once")
	# A failed load: the piece is marked broken, its token is handed back, and another piece takes its place.
	Support.advance_animations(self, 3)
	var failing_outgoing = sound.player
	var failing_length: float = failing_outgoing.stream.get_length()
	failing_outgoing.seek(failing_length - 5.0)
	await create_timer(0.1).timeout
	sound._process(0.0)
	var broken: String = sound._pending
	var broken_path := MusicCatalog.path_of(broken)
	fake.failing[broken_path] = true
	failing_outgoing.seek(failing_length - 1.8)
	await create_timer(0.1).timeout
	sound._process(0.0)
	_check(sound._broken.has(broken) and fake.collected.has(broken_path), "A failed load marks its piece broken and hands its token back")
	var swapped := await _pump_music(sound, func(): return is_instance_valid(sound._transition))
	_check(swapped and sound.current_track_id() != broken and not sound._broken.has(sound.current_track_id()), "Another piece takes the failed one's place, and the broken piece never plays")
	# A playlist change while a request is under way: the waiting piece is dropped, but its request stays open
	# until the loader hands it back, and that piece never plays.
	Support.advance_animations(self, 3)
	var holding = sound.player
	var holding_length: float = holding.stream.get_length()
	holding.seek(holding_length - 5.0)
	await create_timer(0.1).timeout
	sound._process(0.0)
	var orphan: String = sound._pending
	var orphan_path := MusicCatalog.path_of(orphan)
	fake.holds[orphan_path] = 30
	sound.set_playlist("winter")
	_check(sound._pending != orphan and sound._requests.has(orphan_path), "A playlist change drops the waiting piece, but its request stays open")
	var orphan_done := await _pump_music(sound, func(): return not sound._requests.has(orphan_path), 200)
	_check(orphan_done and fake.collected.has(orphan_path) and sound.current_track_id() != orphan and sound._last == sound.current_track_id(), "The dropped piece is handed back to the loader and never plays")
	# A piece queued from the old list does not survive a change of list.
	Support.advance_animations(self, 3)
	sound._queued = true
	sound._queued_id = "blossom-morning"
	sound.set_playlist("summer")
	_check(sound._queued_id == "", "A piece queued from the old list is dropped when the list changes")
	sound._queued = false
	# Leaving the tree hands back every open request, including one the loader is still working on.
	var leaving = Main.Soundscape.new()
	leaving.set_loader(fake)
	leaving.set_process(false)
	root.add_child(leaving)
	leaving.unlock()
	leaving.next_track()
	var open: Array = leaving._requests.duplicate()
	for path in open: fake.holds[path] = 1000
	root.remove_child(leaving)
	leaving.free()
	_check(open.size() == 1 and fake.collected.has(open[0]), "Leaving the tree hands back the request that is still open")
	# With the engine loader a finished request is handed back and leaves no token behind.
	var real = Main.Soundscape.new()
	root.add_child(real)
	real.set_process(false)
	real.unlock()
	real.next_track()
	var real_path: String = real._requests[0] if not real._requests.is_empty() else ""
	var finished := await _wait_frames(func(): return not real_path.is_empty() and ResourceLoader.load_threaded_get_status(real_path) == ResourceLoader.THREAD_LOAD_LOADED, 300)
	real._process(0.0)
	_check(finished and not real._requests.has(real_path) and ResourceLoader.load_threaded_get_status(real_path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "With the engine loader a finished request is handed back, which releases its token")
	root.remove_child(real)
	real.free()


func _wait_frames(done: Callable, frames: int) -> bool:
	for frame in frames:
		if done.call(): return true
		await process_frame
	return done.call()


func _panel_touch(index: int, pressed: bool, point: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = point
	root.push_input(event, true)


func _panel_drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	root.push_input(event, true)


## The parental Zvuk panel on a short window: a finger drag scrolls its sections, and Zavřít stays on screen.
func _audio_panel_narrow() -> void:
	await _fresh()
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	var panel = _world._audio_panel
	_world._open_audio_settings()
	await process_frame
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var body: Rect2 = panel._body_rect
	var close: Rect2 = panel.target_rect("close")
	_check(panel.opened and screen.encloses(close) and not body.intersects(close), "On a 320 by 360 window Zavřít stays on screen below the scrolling sections")
	_check(not body.encloses(panel.target_rect("credits")), "Hudba a licence starts below the visible part until the sections scroll")
	var start := Vector2(body.get_center().x, body.end.y - 20)
	_panel_touch(0, true, start)
	# The window is 320 px wide, so the design is drawn at 4x: the sections need a long finger drag to reach the credits.
	var steps := 0
	while steps < 80 and not panel._body_rect.encloses(panel.target_rect("credits")):
		steps += 1
		_panel_drag(0, start + Vector2(0, -20.0 * steps))
	_panel_touch(0, false, start + Vector2(0, -20.0 * steps))
	_check(panel._scroll > 0 and panel._body_rect.encloses(panel.target_rect("credits")), "A finger drag over the sections scrolls them until Hudba a licence is reachable")
	var credits: Vector2 = panel.target_rect("credits").get_center()
	_panel_touch(0, true, credits)
	_panel_touch(0, false, credits)
	_check(panel.showing_credits(), "A tap on Hudba a licence still opens the credits after a drag")
	var area: Rect2 = panel.target_rect("credits_area")
	var before_credits: float = panel._scroll
	_panel_touch(0, true, area.get_center() + Vector2(0, 40))
	for step in 4: _panel_drag(0, area.get_center() + Vector2(0, 40 - 20.0 * (step + 1)))
	_panel_touch(0, false, area.get_center() + Vector2(0, -40))
	_check(panel._scroll > before_credits and screen.encloses(panel.target_rect("back")), "The credits scroll with a finger, and Zpět stays on screen")
	var back: Vector2 = panel.target_rect("back").get_center()
	_panel_touch(0, true, back)
	_panel_touch(0, false, back)
	_check(not panel.showing_credits(), "Zpět returns to the sections")
	var close_center: Vector2 = panel.target_rect("close").get_center()
	_panel_touch(0, true, close_center)
	_panel_touch(0, false, close_center)
	_check(not panel.opened, "A tap on Zavřít on a short window closes the panel")
	root.size = Vector2i(1280, 720)
	await process_frame


## The world menu on a short window: a finger drag over its sections scrolls them without a tap, without panning
## the world, and a tap on a button afterwards still works.
func _menu_touch_scroll() -> void:
	await _fresh()
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	var toolbar = _world._toolbar
	toolbar.activate(Action.WORLD)
	await process_frame
	await process_frame
	var panel: PanelContainer = toolbar._group_panels[Action.WORLD]
	var scroll: ScrollContainer = panel.get_child(0)
	var reach: float = scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page
	_check(toolbar.group_menu_open(Action.WORLD) and reach > 40, "On a 320 by 360 window the world menu holds more than fits and scrolls")
	var camera: Vector2 = _world._camera.position
	var start := Vector2(panel.get_global_rect().get_center().x, panel.get_global_rect().end.y - 30)
	_panel_touch(0, true, start)
	for step in 6: _panel_drag(0, start + Vector2(0, -20.0 * (step + 1)))
	_panel_touch(0, false, start + Vector2(0, -120))
	_check(scroll.scroll_vertical > 0 and toolbar.group_menu_open(Action.WORLD) and _world._camera.position == camera, "A finger drag over the world menu scrolls its sections, and the world stays where it was")
	# Dragging to the end and then tapping: the tap still opens the parental Zvuk panel.
	var to_end := start + Vector2(0, -200)
	_panel_touch(0, true, start)
	for step in 12: _panel_drag(0, start + Vector2(0, -20.0 * (step + 1)))
	_panel_touch(0, false, to_end)
	_check(absf(scroll.scroll_vertical - reach) < 2.0, "The menu scroll stops at the end of its sections")
	var audio_center := Support.button_center(_world, Action.AUDIO)
	_panel_touch(0, true, audio_center)
	_panel_touch(0, false, audio_center)
	_check(_world._audio_panel.opened, "After scrolling, a tap on Pro rodiče → Zvuk still opens the panel")
	_world._audio_panel.close()
	toolbar.close_menus()
	root.size = Vector2i(1280, 720)
	await process_frame


func _tap_music_control(next: bool, touch := false) -> void:
	var widget = _world._toolbar._music_controls
	_tap_world(_world._screen_to_world(widget.global_position + widget.button_rect(next).get_center()), touch)


func _music_widget() -> void:
	await _fresh()
	var sound = _world._soundscape
	var toolbar = _world._toolbar
	var widget = toolbar._music_controls
	var history: int = _world._history.size()
	_check(toolbar._music.icon_action == Action.MUSIC_OFF, "Crossed-out note also indicates music not yet unlocked by touch")
	for size in [Vector2i(1280, 720), Vector2i(320, 360)]:
		root.size = size
		await process_frame
		await process_frame
		_control_tap(Action.MUSIC, true)
		var rect: Rect2 = toolbar._music.get_global_rect()
		_check(widget.opened and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(widget.get_global_rect())
			and rect.size.x >= 48 * toolbar._ui_scale and not rect.intersects(toolbar._reset.get_global_rect())
			and not rect.intersects(toolbar._home.get_global_rect()), "Music panel and distinct upper hit target fit " + str(size))
		_check(toolbar._music.icon_action == Action.MUSIC_ON, "First touch unlocks music and changes the note to playing")
		var rail: Rect2 = widget.slider_rect()
		var start: Vector2 = widget.global_position + rail.position + Vector2(rail.size.x * 0.25, rail.size.y * 0.5)
		_touch_world(0, true, _world._screen_to_world(start))
		_check(_world._music_interacting and widget._hide_timer.is_stopped() and is_equal_approx(sound.volume, 0.25), "Tablet slider changes volume while holding the hide timer")
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = widget.global_position + Vector2(rail.end.x + 40, rail.get_center().y)
		root.push_input(drag, true)
		_touch_world(0, false, _world._screen_to_world(drag.position))
		_check(sound.volume == 1 and widget._hide_timer.time_left > 4.8 and _world._active_index == -1, "Slider clamps outside its rail and restarts auto-hide after release")
		# A crossfade from the previous tap still runs; let it finish so this tap starts the next piece at once.
		Support.advance_animations(self, 3)
		var old_track: String = sound.current_track_id()
		_tap_music_control(true, true)
		# The next piece is loaded on a thread, so the title changes a few frames after the tap.
		await _pump_music(sound, func(): return sound.current_track_id() != old_track)
		_check(sound.current_track_id() != old_track and _world._history.size() == history, "Next piece updates the title live without adding railway history")
		_tap_music_control(false, true)
		_check(not sound.enabled and toolbar._music.icon_action == Action.MUSIC_OFF, "Mute immediately shows crossed-out note")
		_tap_music_control(false)
		_check(sound.enabled and toolbar._music.icon_action == Action.MUSIC_ON, "Music resumes from the same panel with a normal note")
		toolbar.close_menus()
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	_world._set_music_volume(0.25)
	Support.settle_animations(self)
	var music_bus := AudioServer.get_bus_index(&"Music")
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(music_bus), Main.Soundscape.bus_db(0.25)) and is_equal_approx(AudioServer.get_bus_volume_db(sfx_bus), 0.0) and _world._pop.volume_db == -6, "Music gain sits on the Music bus while game sound effects keep their own bus")
	_check(not sound.current_title().is_empty() and sound.current_title() == MusicCatalog.title_of(sound.current_track_id()), "The popover reads the title from the catalogue and shows no position counter")
	_world._set_music_volume(0)
	_check(not sound.audible() and sound.player.stream_paused and toolbar._music.icon_action == Action.MUSIC_OFF, "Zero volume freezes playback and shows crossed-out note")
	_world._set_music(true)
	_check(sound.volume == 0.25 and sound.audible(), "Enabling zero-volume music restores last audible level")
	_world.set_simulation_paused(true)
	_check(toolbar._music.icon_action == Action.MUSIC_OFF, "Game pause shows that music is currently silent")
	_world.set_simulation_paused(false)
	_check(toolbar._music.icon_action == Action.MUSIC_ON, "Resuming game restores playing note")
	var hover := InputEventMouseMotion.new()
	hover.position = toolbar._music.get_global_rect().get_center()
	root.push_input(hover, true)
	await create_timer(0.52).timeout
	_check(widget._tip and widget.is_visible_in_tree() and not widget.opened, "Real mouse hover reveals the temporary track title without opening volume controls")
	_control_tap(Action.MUSIC)
	var snapshot := Main.WorldStore.capture(_world)
	_stroke([Vector2(400, 250), Vector2(800, 250)])
	_check(not widget.opened and Main.WorldStore.capture(_world) == snapshot, "Outside click dismisses music without drawing behind it")
	_control_tap(Action.MUSIC, true)
	var slider_point: Vector2 = widget.global_position + widget.slider_rect().get_center()
	_touch_world(0, true, _world._screen_to_world(slider_point))
	_touch_world(1, true, Vector2(400, 250))
	_check(not widget.opened and not _world._music_interacting, "Second finger ends slider ownership and dismisses music before camera gestures")
	_touch_world(1, false, Vector2(400, 250))
	_touch_world(0, false, _world._screen_to_world(slider_point))
	_control_tap(Action.MUSIC)
	_mouse(true, widget.global_position + widget.slider_rect().get_center())
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(not widget.opened and _world._active_index == -1, "Focus loss cancels slider ownership and closes music popover")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_control_tap(Action.MUSIC)
	await create_timer(5.15).timeout
	_check(not widget.opened and not widget.is_visible_in_tree(), "Real five-second inactivity timer hides music panel")


## Parental panel Zvuk: opened from Pro rodiče, changes go to the same model and the bus levels.
func _audio_settings_panel() -> void:
	await _fresh()
	var sound = _world._soundscape
	var panel = _world._audio_panel
	var music_bus := AudioServer.get_bus_index(&"Music")
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	_check(music_bus >= 0 and sfx_bus >= 0, "The Music and SFX buses exist in the default layout")
	var saved_music := AudioServer.get_bus_volume_db(music_bus)
	var saved_sfx := AudioServer.get_bus_volume_db(sfx_bus)
	sound.set_process(false)
	sound.unlock()
	Support.settle_animations(self)
	await Support.select_tool(self, _world, Action.AUDIO, true)
	_check(panel.opened and not _world._toolbar._music_controls.opened, "Zvuk opens as a parental modal from Pro rodiče")
	var names: Array = panel.target_names()
	var listed := true
	for id in MusicCatalog.playlist_ids(): listed = listed and names.has("playlist_%s" % id)
	_check(names.has("music_toggle") and names.has("music_slider") and names.has("sfx_slider") and names.has("credits") and listed and not names.has("ambient_slider"), "Zvuk offers music on or off, two sliders, every playlist and the credits, and no nature-sounds slider")
	panel.press("music_toggle")
	_check(not sound.enabled and not _world._audio.values.music_enabled, "The Hudba switch turns music off from the parental panel")
	panel.press("music_toggle")
	_check(sound.enabled, "The Hudba switch turns music back on")
	panel.set_slider("music_slider", 0.8)
	_check(is_equal_approx(sound.volume, 0.8) and is_equal_approx(AudioServer.get_bus_volume_db(music_bus), Main.Soundscape.bus_db(0.8)), "The Hudba slider sets the Music bus level")
	panel.set_slider("sfx_slider", 0.5)
	_check(is_equal_approx(float(_world._audio.values.sfx_volume), 0.5) and is_equal_approx(AudioServer.get_bus_volume_db(sfx_bus), linear_to_db(0.5)) and is_equal_approx(sound.volume, 0.8), "The Herní zvuky slider changes only the SFX bus")
	panel.press("playlist_winter")
	_check(sound.playlist_id == "winter" and sound.resolved_playlist_id() == "winter" and _world._audio.values.playlist_id == "winter", "A chosen playlist applies at once and is kept for the next start")
	panel.press("credits")
	_check(panel.showing_credits(), "Hudba a licence opens the credits view")
	var flat: String = panel.credit_text().replace("\n", " ")
	var urls: String = panel.credit_text().replace("\n", "")
	var credited := true
	for entry in MusicCatalog.TRACKS:
		if entry.has("source_url"):
			credited = credited and urls.contains(entry.source_url) and flat.contains(entry.author) and flat.contains(entry.license)
	_check(credited and flat.contains("projekt Vláčky") and flat.contains("CC BY 4.0") and flat.contains("CC0 1.0"), "Credits list every new track with its author, licence and source link")
	panel.press("back")
	_check(not panel.showing_credits(), "Zpět returns to the parental Zvuk view")
	panel.press("close")
	_check(not panel.opened, "Zavřít closes the parental panel")
	_world._set_sfx_volume(1.0)
	_world._set_music_volume(0.5)
	_check(is_equal_approx(AudioServer.get_bus_volume_db(music_bus), 0.0) and is_equal_approx(AudioServer.get_bus_volume_db(sfx_bus), 0.0), "Bus levels return to their defaults after the panel test")
	AudioServer.set_bus_volume_db(music_bus, saved_music)
	AudioServer.set_bus_volume_db(sfx_bus, saved_sfx)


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
	_check(Main.HistoryState.capture(_world) == before_reset, "Undo reset restores seasonal houses along with world")
	toolbar = _world._toolbar
	_control_tap(Action.PLACES)
	_control_tap(Action.RAIL_TOOLS)
	_check(toolbar.group_menu_open(Action.RAIL_TOOLS) and not toolbar.group_menu_open(Action.PLACES), "House and structure pickers are mutually exclusive")
	var snapshot := Main.HistoryState.capture(_world)
	_stroke([Vector2(120, 140), Vector2(400, 140)])
	_check(not toolbar.picker_open() and Main.HistoryState.capture(_world) == snapshot, "Outside gesture dismisses structure picker without drawing")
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
	_check(Main.HistoryState.capture(_world) == before and not handle.rotating, "Second finger cancels rotation without adding history")
	_mouse(true, _screen(handle.handle_position()))
	var motion := InputEventMouseMotion.new()
	motion.position = _screen(end)
	root.push_input(motion, true)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_mouse(false, _screen(end))
	_check(is_equal_approx(house.rotation, angle) and not handle.rotating, "Focus loss restores unfinished house rotation")
	_mouse(true, _screen(handle.handle_position()))
	_motion_world(end)
	_world._undo_last_track()
	_mouse(false, _screen(end))
	_check(Main.HistoryState.capture(_world) == before, "Undo during rotation cancels preview before undoing a committed edit")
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


func _train_in_hand() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_stroke([Vector2(200, 350), Vector2(1150, 350)])
	_tool(Action.TRAIN)
	_stroke([Vector2(700, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	_tool(Action.PERSON)
	_stroke([train.cars[1].global_position])
	var passenger = train.cars[1].load_item
	Support.settle_animations(self)
	var before: float = train._head
	var history: int = _world._history.size()
	_stroke([train.cars[0].global_position, Vector2(850, 430)])
	_check(train.stopped and train.cars[0].position.distance_to(Vector2(850, 430)) < 1, "Dragging locomotive moves whole train along its rail and parks on release")
	_check(passenger.get_parent() == train.cars[1] and passenger.position.is_zero_approx(), "Passenger and its clothing color travel with the dragged wagon")
	_check(_world._history.size() == history + 1 and _world._history[-1].kind == "train_move", "One train drag creates one undo action")
	_world._undo_last_track()
	_check(is_equal_approx(train._head, before) and train.stopped, "Undo train drag restores previous position and parks train")
	_world._redo_last_action()
	_check(train.cars[0].position.distance_to(Vector2(850, 430)) < 1 and train.stopped, "Redo train drag restores destination")
	_stroke([train.cars[0].global_position, Vector2(650, 430)])
	_check(train._dir < 0 and train.facing > 0 and train.cars[0].position.distance_to(Vector2(650, 430)) < 1, "Hand can back the train up without turning the locomotive around")
	var parked := train.capture_motion()
	_stroke([train.cars[0].global_position, Vector2(650, 350)])
	_check(train.track != parked.track and train.cars[0].global_position.distance_to(Vector2(650, 350)) < 1 and train.cars[1].load_item == passenger, "Hand transfers same loaded formation to disconnected parallel rail")
	_world._undo_last_track()
	_check(train.track == parked.track and is_equal_approx(train._head, parked.head), "Undo disconnected transfer restores original route")
	# A cancelled preview restores motion and elapsed automatic station wait exactly.
	for mode in ["focus", "pan", "zoom", "undo", "escape", "off_rails"]:
		train.honk()
		train._process(0.1)
		var state := train.capture_motion()
		history = _world._history.size()
		_mouse(true, _screen(train.cars[0].global_position))
		_motion_world(train.cars[0].global_position + Vector2(80, 0))
		_check(_world._dragged_train == train and train.stopped, "Hand takes control of a running train")
		match mode:
			"focus": _world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			"pan":
				var pan := InputEventMouseButton.new()
				pan.button_index = MOUSE_BUTTON_RIGHT
				pan.pressed = true
				pan.position = _screen(Vector2(500, 200))
				root.push_input(pan, true)
				pan = pan.duplicate()
				pan.pressed = false
				root.push_input(pan, true)
			"zoom":
				var wheel := InputEventMouseButton.new()
				wheel.button_index = MOUSE_BUTTON_WHEEL_UP
				wheel.pressed = true
				wheel.position = _screen(Vector2(500, 300))
				root.push_input(wheel, true)
			"undo": _world._undo_last_track()
			"escape":
				var escape := InputEventKey.new()
				escape.pressed = true
				escape.keycode = KEY_ESCAPE
				root.push_input(escape, true)
			"off_rails": _mouse(false, _screen(Vector2(600, 150)))
		_check(_world._dragged_train == null and train.track == state.track and is_equal_approx(train._head, state.head) and not train.stopped and is_equal_approx(train._speed, state.speed), "Cancelled hand gesture restores position and running speed: " + mode)
		_check(_world._history.size() == history, "Cancelled hand gesture leaves history unchanged: " + mode)
		_mouse(false, _screen(train.cars[0].global_position))
		if mode == "focus":
			_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
			_world.set_simulation_paused(false)
	train.set_stopped(true)
	_world._set_view_anchor(Vector2(640, 360), Vector2(640, 360), 1.0)
	# Touch pulling from an endpoint inward must not start an extension stroke.
	train.park_at(train._length)
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.pressed = true
	touch.position = _screen(train.cars[0].global_position)
	root.push_input(touch, true)
	var motion := InputEventScreenDrag.new()
	motion.index = 0
	motion.position = _screen(Vector2(950, 430))
	root.push_input(motion, true)
	touch = touch.duplicate()
	touch.pressed = false
	touch.position = motion.position
	root.push_input(touch, true)
	_check(train.cars[0].position.distance_to(Vector2(950, 430)) < 1 and _world._tracks.size() == 2, "Touch pulls train inward from buffer stop without extending track")
	_tool(Action.STATION)
	_stroke([Vector2(700, 540)])
	var station = _world._station
	station.automatic_departure = true
	_world._refresh_station_stops()
	var stop: float = station.stop_offset_for(train)
	_stroke([train.cars[0].global_position, train.track.curve.sample_baked(stop + 8)])
	_check(is_equal_approx(train._head, stop) and train._waiting_station == station and train._departure_remaining == 10, "Gentle backing into automatic station snaps to platform and starts its wait")
	train._process(4)
	_mouse(true, _screen(train.cars[0].global_position))
	_motion_world(train.cars[0].global_position + Vector2(80, 0))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(train._waiting_station == station and is_equal_approx(train._departure_remaining, 6), "Cancelling hand gesture restores station's partially elapsed countdown")
	_mouse(false, _screen(train.cars[0].global_position))
	var grab: Vector2 = train.cars[0].global_position
	_touch_world(0, true, grab)
	var dragging := InputEventScreenDrag.new()
	dragging.index = 0
	dragging.position = _screen(grab + Vector2(80, 0))
	root.push_input(dragging, true)
	_touch_world(1, true, Vector2(1000, 120))
	_check(_world._dragged_train == null and train.cars[0].position.distance_to(grab) < 0.1 and train._departure_remaining == 6, "Second finger cancels train drag and restores station countdown before panning")
	_touch_world(1, false, Vector2(1000, 120))
	_touch_world(0, false, grab + Vector2(80, 0))
	_tool(Action.ERASE)
	_stroke([Vector2(1050, 430)])
	_tool(Action.HAND)
	grab = train.cars[0].global_position
	_stroke([grab, Vector2(1120, 430)])
	_check(train.cars[0].position.distance_to(grab) < 0.1, "Short detached end cannot fit a lifted whole train")
	# Curved destinations, loop seams and switches use whole-consist placement.
	await _fresh()
	var loop: Array = []
	for i in 49: loop.append(Vector2(650, 340) + Vector2.from_angle(i * TAU / 48) * 180)
	_stroke(loop)
	_tool(Action.TRAIN)
	_stroke([loop[2]])
	train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	train.park_at(30)
	var destination: Vector2 = train.track.curve.sample_baked(train._length - 50)
	_stroke([train.cars[0].global_position, destination])
	_check(train.stopped and train.cars[0].position.distance_to(destination) < 1 and train._dir < 0, "Hand follows curve backwards across closed-loop seam")
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_stroke([Vector2(700, 430), Vector2(850, 300), Vector2(1100, 200)])
	_tool(Action.TRAIN)
	_stroke([Vector2(600, 430)])
	train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	_world._switches[0].selected = 2
	var branch = _world._tracks[1]
	_stroke([train.cars[0].global_position, Vector2(680, 430), branch.curve.sample_baked(100), branch.curve.sample_baked(220)])
	_check(train.track == branch and train.stopped and absf(train._head - 220) < 2, "Whole formation can be placed on branch while preserving its wagon spread")
	_check(train.cars[-1].position.distance_to(train.cars[0].position) > 100, "Dragged formation stays spread out while crossing a switch")
	_check(Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Train dragged through switch has valid persistent route and formation")
	var state := train.capture_motion()
	_mouse(true, _screen(train.cars[0].global_position))
	_motion_world(branch.curve.sample_baked(300))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(train.track == state.track and is_equal_approx(train._head, state.head) and train._route_choices == state.choices, "Cancelling network drag restores formation route choices")
	_mouse(false, _screen(train.cars[0].global_position))


func _motion_world(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _screen(point)
	root.push_input(event, true)


func _touch_move(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _screen(point)
	root.push_input(event, true)


func _touch_world(index: int, pressed: bool, point: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = _screen(point)
	root.push_input(event, true)


func _train_transfer_safety() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1100, 430)])
	_stroke([Vector2(200, 250), Vector2(1100, 250)])
	_stroke([Vector2(200, 120), Vector2(380, 120)])
	_tool(Action.TRAIN)
	_stroke([Vector2(550, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	var wagons: Array = train.cars.duplicate()
	for i in [1, 2]:
		var item := Main.Cargo.new()
		item.character_kind = "cat" if i == 1 else ""
		train.cars[i].add_child(item)
		train.cars[i].load_item = item
		_world._cargo.append(item)
	var cargo: Array = _world._cargo.duplicate()
	var before := train.capture_motion()
	var color: int = _world._color_i
	var history: int = _world._history.size()
	_mouse(true, _screen(train.cars[0].global_position))
	_motion_world(Vector2(700, 520))
	_check(_world._dragged_train == train and _world._carried_object() == train and _world._toolbar._remove.active, "Lifted train is a whole removable object")
	_check(train.cars[0].global_position.distance_to(Vector2(700, 520)) < 0.1 and not _world._train_drag_valid and train._head == before.head, "Train follows finger off rails while its saved route stays untouched")
	_check(_world._placement_preview.plan.poses.size() == wagons.size() and not _world._placement_preview.plan.draw_art, "Carried formation uses placement feedback without duplicating bodies or payloads")
	_mouse(false, _screen(Vector2(700, 520)))
	_check(train.capture_motion() == before and _world._history.size() == history and train.z_index == 5, "Invalid meadow drop restores exact source motion without history entry")
	_mouse(true, _screen(train.cars[0].global_position))
	_motion_world(Vector2(320, 120))
	_check(not _world._train_drag_valid and _world._train_drag_plan.reason == "short", "Short rail refuses complete train without dropping or compressing wagons")
	_mouse(false, _screen(Vector2(320, 120)))
	_check(train.cars == wagons and train._car_spacing == Main.Train.CAR_SPACING and train.cars[1].load_item == cargo[0], "Refused short placement preserves actual wagons and their contents")
	_stroke([train.cars[0].global_position, Vector2(700, 250)])
	_check(train.track == _world._tracks[1] and train.stopped and train.cars == wagons and _world._color_i == color, "Whole train transfers to disconnected track without replacing it or advancing colour palette")
	_check(train.cars[1].load_item == cargo[0] and train.cars[2].load_item == cargo[1] and cargo[0].get_parent() == wagons[1], "Transfer keeps exact passenger, crate and seat ownership")
	_world._undo_last_track()
	_check(train.track == before.track and train._head == before.head and train.cars == wagons, "Undo whole-train transfer restores source and wagon identities")
	_world._redo_last_action()
	_check(train.track == _world._tracks[1] and Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Redo transferred consist stays saveable")
	var bin: Vector2 = _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_mouse(true, _screen(train.cars[0].global_position))
	_motion_world(Vector2(700, 500))
	_motion_world(bin)
	_world._process(0.11)
	_check(_world._placement_preview.plan.is_empty() and _world._toolbar._remove.hot, "Trash hover replaces rail-placement badge and remains stable with held pointer")
	_mouse(false, _screen(bin))
	_check(_world._trains.is_empty() and _world._cargo.is_empty() and not train.visible and not train.is_processing(), "Trash removes entire train together with passengers and crates")
	_check(Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Deleted loaded train leaves no dangling saved cargo")
	_world._undo_last_track()
	_check(train in _world._trains and train.cars == wagons and _world._cargo == cargo and cargo[1].is_visible_in_tree() and train.cars[2].load_item == cargo[1], "Undo train deletion restores all original vehicles and payloads")
	_world._redo_last_action()
	_check(_world._trains.is_empty() and _world._cargo.is_empty(), "Redo train deletion removes restored payloads again")
	_world._undo_last_track()
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	var other = _world._trains[1]
	other.set_process(false)
	Support.settle_animations(self)
	_mouse(true, _screen(train.cars[0].global_position))
	_motion_world(Vector2(700, 430))
	_check(_world._train_drag_valid, "Unoccupied destination accepts original consist")
	other.park_at(500)
	_world._process(0.11)
	_check(not _world._train_drag_valid, "Held train preview notices another train entering its destination")
	_mouse(false, _screen(Vector2(700, 430)))
	_check(train.track == _world._tracks[1], "Occupied destination returns train to previous track")
	_tool(Action.TRAIN)
	_stroke([Vector2(1000, 430)])
	_world._trains[-1].set_process(false)
	Support.settle_animations(self)
	_mouse(true, _screen(train.cars[0].global_position))
	_motion_world(Vector2(700, 430))
	_check(not _world._train_drag_valid, "Wagon footprint cannot overlap another parked formation")
	_world._cancel_interaction()
	_mouse(false, _screen(Vector2(700, 430)))
	# Transfer at the global limit excludes the lifted train from its own count.
	await _fresh()
	for y in [430, 250, 120]: _stroke([Vector2(140, y), Vector2(1220, y)])
	for x in [400, 740, 1080]:
		_tool(Action.TRAIN)
		_stroke([Vector2(x, 430)])
		_world._trains[-1].set_process(false)
	for x in [400, 800]:
		_tool(Action.TRAIN)
		_stroke([Vector2(x, 250)])
		_world._trains[-1].set_process(false)
	Support.settle_animations(self)
	train = _world._trains[-1]
	_stroke([train.cars[0].global_position, Vector2(850, 120)])
	_check(_world._trains.size() == 5 and train.track == _world._tracks[2], "Five-train world still permits moving an existing train to another track")
	_mouse(true, _screen(train.cars[0].global_position))
	_motion_world(Vector2(650, 430))
	_check(not _world._train_drag_valid and _world._train_drag_plan.reason == "limit_track", "Destination track capacity is checked before existing train can be dropped")
	_world._cancel_interaction()
	_mouse(false, _screen(Vector2(650, 430)))
	_stroke([train.cars[0].global_position, Vector2(400, 120)])
	_check(train.track == _world._tracks[2] and _world._trains.size() == 5, "Moving within its own track does not count train twice")


func _train_capacity() -> void:
	await _fresh()
	for y in [430, 200, 550]:
		_stroke([Vector2(140, y), Vector2(1220, y)])
	for x in [400, 740, 1080]:
		_tool(Action.TRAIN)
		_stroke([Vector2(x, 430)])
		_world._trains[-1].set_process(false)
	_check(_world._trains.size() == 3 and _world._trains.all(func(train): return train.track == _world._tracks[0] and train.stopped), "Three separated trains can be placed on one track")
	var history: int = _world._history.size()
	var color: int = _world._color_i
	_tool(Action.TRAIN)
	_stroke([Vector2(814, 430)])
	_check(_world._trains.size() == 3 and _world._tool == Action.TRAIN and _world._toolbar._play_notice.text.contains("3"), "Fourth train on same track is refused with a visible reason")
	_check(_world._history.size() == history and _world._color_i == color, "Refused placement changes neither undo history nor next color")
	_world._undo_last_track()
	_stroke([Vector2(1080, 430)])
	_check(_world._trains.size() == 3 and not _world._toolbar._play_notice.visible, "Undo frees track capacity and successful placement clears reason")
	for x in [400, 800]:
		_tool(Action.TRAIN)
		_stroke([Vector2(x, 200)])
		_world._trains[-1].set_process(false)
	_check(_world._trains.size() == 5, "Five trains can be distributed across multiple tracks")
	_tool(Action.TRAIN)
	_stroke([Vector2(600, 550)])
	_check(_world._trains.size() == 5 and _world._toolbar._play_notice.visible and _world._toolbar._play_notice.text.contains("5"), "Sixth train is refused even on an empty track")
	await create_timer(3.05).timeout
	_check(not _world._toolbar._play_notice.visible, "Placement reason disappears after its real three-second timeout")
	_world._undo_last_track()
	_stroke([Vector2(600, 550)])
	_check(_world._trains.size() == 5 and _world._trains[-1].track == _world._tracks[2], "Undo frees global capacity for another track")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data), "World with five trains and shared track validates for saving")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._trains.size() == 5 and _world._trains.all(func(train): return train.stopped), "Reload preserves all five trains and keeps them parked")
	_tool(Action.TRAIN)
	_stroke([Vector2(1080, 200)])
	_check(_world._trains.size() == 5, "Restored trains count towards global capacity")
	# The whole new train matters, not just the tapped locomotive position.
	await _fresh()
	_stroke([Vector2(140, 430), Vector2(1220, 430)])
	_tool(Action.TRAIN)
	_stroke([Vector2(650, 430)])
	_world._trains[0].set_process(false)
	_tool(Action.TRAIN)
	_stroke([Vector2(850, 430)])
	_check(_world._trains.size() == 1 and _world._toolbar._play_notice.text.contains("soupravu"), "Clear locomotive spot is rejected when its wagons overlap existing train")
	_stroke([Vector2(1000, 430)])
	_check(_world._trains.size() == 2, "Same occupied track accepts another complete train when sufficient space exists")
	# Track joining preserves trains even if the resulting route exceeds three.
	await _fresh()
	_stroke([Vector2(140, 430), Vector2(620, 430)])
	_stroke([Vector2(780, 430), Vector2(1260, 430)])
	for x in [340, 620, 980, 1260]:
		_tool(Action.TRAIN)
		_stroke([Vector2(x, 430)])
		_world._trains[-1].set_process(false)
	_check(_world._trains.size() == 4, "Two separate tracks can each hold two complete trains")
	_tool(Action.TRACK)
	_stroke([Vector2(620, 430), Vector2(780, 430)])
	_check(_world._tracks.size() == 1 and _world._trains.size() == 4, "Joining occupied tracks preserves all four existing trains")
	_tool(Action.TRAIN)
	_stroke([Vector2(704, 430)])
	_check(_world._trains.size() == 4 and _world._toolbar._play_notice.text.contains("3"), "Joined over-capacity track refuses additional placement without deleting trains")
	data = Main.WorldStore.capture(_world)
	data.trains.append(data.trains[0].duplicate(true))
	data.trains.append(data.trains[1].duplicate(true))
	_check(Main.WorldStore.validate(data), "Older worlds above new limits remain loadable")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_tool(Action.TRAIN)
	_stroke([Vector2(704, 430)])
	_check(_world._trains.size() == 6, "Reload never deletes existing over-limit trains and refuses further additions")
	# A parked wagon and trains spanning a switch also occupy the rail.
	await _fresh()
	_stroke([Vector2(140, 430), Vector2(1220, 430)])
	_tool(Action.WAGON)
	_stroke([Vector2(600, 430)])
	_tool(Action.TRAIN)
	_stroke([Vector2(760, 430)])
	_check(_world._trains.is_empty() and _world._loose_wagons.size() == 1, "New train cannot cover a loose wagon with its own wagons")
	_tool(Action.TRACK)
	_stroke([Vector2(700, 430), Vector2(850, 300), Vector2(1100, 200)])
	var branch = _world._tracks[1]
	var spanning := Main.Train.new()
	spanning.network = _world._network
	spanning.setup(branch, Color("528b80"), 3)
	_world._train_layer.add_child(spanning)
	_world._trains.append(spanning)
	spanning.park_at(80)
	spanning.set_process(false)
	_world._refresh_station_stops()
	_check(_world._train_occupancy(spanning).has(_world._tracks[0]), "Capacity accounts for train tail on the previous switch edge")
	_tool(Action.TRAIN)
	_stroke([Vector2(800, 430)])
	_check(_world._trains.size() == 1, "New train cannot overlap wagons trailing from another switch edge")
	# Around a loop, clearance must also be checked over the closing seam.
	await _fresh()
	var loop: Array = []
	for i in 49: loop.append(Vector2(650, 340) + Vector2.from_angle(i * TAU / 48) * 180)
	_stroke(loop)
	_tool(Action.TRAIN)
	_stroke([loop[2]])
	var train = _world._trains[0]
	train.set_process(false)
	train.park_at(30)
	_tool(Action.TRAIN)
	_stroke([train.track.curve.sample_baked(180)])
	_check(_world._trains.size() == 1 and _world._toolbar._play_notice.text.contains("soupravu"), "Loop seam cannot hide an overlap between two formations")


func _branch_network() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	var stem = _world._tracks[0]
	var original = stem.curve
	_tool(Action.TRACK)
	_stroke([Vector2(700, 430), Vector2(850, 300), Vector2(1100, 200)])
	_check(_world._tracks.size() == 2 and _world._switches.size() == 1 and Action.SWITCH not in Main.Toolbar.TOOLS, "Track stroke from a rail's middle builds a branch without a separate tool")
	_check(stem.curve == original and _world._switches[0].ports.size() == 3, "Branch preserves stem geometry and has three directed ports")
	var branch = _world._tracks[1]
	var junction = _world._switches[0]
	var leaving: Vector2 = branch.curve.sample_baked_with_rotation(0.0).x
	_check(leaving.dot(Vector2.RIGHT) > 0.99 and branch.curve.sample_baked(branch.length()).distance_to(Vector2(1100, 200)) < 2, "Branch leaves alongside the rail, then bends into the drawn stroke")
	var sharpest := 1.0
	for at in range(8, int(branch.length()) - 8, 8):
		sharpest = minf(sharpest, branch.curve.sample_baked_with_rotation(at - 8).x.dot(branch.curve.sample_baked_with_rotation(at).x))
	_check(sharpest > 0.95, "Branch has no sharp kink near the fork")
	_tool(Action.HAND)
	var far_on_branch: Vector2 = junction.to_global(junction._route(junction.ports[2], 90.0)[-1])
	_stroke([far_on_branch])
	_check(junction.selected == 2, "Tapping far along the branch rail flips the switch")
	_stroke([far_on_branch])
	_tool(Action.ERASE)
	_stroke([junction.position])
	_check(_world._switches.is_empty() and _world._tracks.size() == 2, "Eraser removes only the switch and keeps its rails")
	_world._undo_last_track()
	_check(_world._switches.size() == 1 and _world._switches[0] == junction, "Undo brings the erased switch back")
	_tool(Action.TRAIN)
	_stroke([Vector2(450, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	_stroke([junction.position])
	_check(junction.selected == 2, "Tapping the fork selects branch while train is clear")
	_stroke([junction.position + Vector2(0, 30)])
	_check(junction.selected == 1, "Generous fork target flips the route back")
	_stroke([junction.position])
	junction._process(1.0)
	_check(junction.selected == 2 and is_equal_approx(junction.shown, 1.0), "Switch blades follow the selected route")
	train.honk()
	for i in 900:
		train._process(1.0 / 60)
		if train.track == branch and train._head > 35: break
	_check(train.track == branch and train._head < 100, "Locomotive enters selected edge")
	_check(absf(train.cars[-1].position.y - 430) < 0.1 and train.cars[0].position.y < 425, "Trailing wagons remain on stem until they reach junction")
	_stroke([junction.position])
	_check(junction.selected == 2, "Fork under a formation keeps its route; the tap belongs to the train")
	_stroke([junction.position + Vector2(-60, 70)])
	_check(junction.selected == 2, "Taps beside the fork leave the switch alone")
	train.set_stopped(true)
	_tool(Action.WAGON)
	var wagon = train.cars[-1]
	_stroke([wagon.position, Vector2(1100, 430)])
	_check(_world._loose_wagons.size() == 1, "Wagon can detach from stopped split formation")
	var tail: Dictionary = _world._network.walk(train.track, train._head, -train.cars.size() * train._car_spacing * train.facing, train._route_choices)
	_stroke([wagon.position, tail.position])
	_check(train.cars.size() == 4 and _world._loose_wagons.is_empty(), "Coupling finds tail on previous graph edge")
	_tool(Action.ERASE)
	_stroke([train.cars[-1].position])
	_check(stem.curve == original and _world._tracks.size() == 2, "Network-aware eraser protects trailing wagons on another edge")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data), "In-transit graph snapshot validates")
	var car_positions: Array = []
	for car in train.cars: car_positions.append(car.position)
	await _fresh()
	Main.WorldStore.restore(_world, data)
	train = _world._trains[0]
	train.set_process(false)
	stem = _world._tracks[0]
	branch = _world._tracks[1]
	junction = _world._switches[0]
	var same := true
	for i in train.cars.size(): same = same and train.cars[i].position.distance_to(car_positions[i]) < 0.1
	_check(same and train.stopped and junction.selected == 2, "Reload restores route memory and split formation parked in place")
	train.honk()
	for i in 900:
		train._process(1.0 / 60)
		if train.track == branch and train._head > 140: break
	_tool(Action.TRACK)
	var loco = train.cars[0]
	_tap_world(loco.global_position - Vector2.RIGHT.rotated(loco.rotation) * 20, true)
	for i in 900:
		train._process(1.0 / 60)
		if train.track == stem and train._head < 400: break
	_check(train.track == stem and train._dir < 0, "Rear locomotive touch reverses split formation through junction")
	_tap_world(loco.global_position + Vector2.RIGHT.rotated(loco.rotation) * 20)
	for i in 900:
		train._process(1.0 / 60)
		if train.track == branch and train._head > 140: break
	_check(train.track == branch and train._dir > 0, "Front locomotive tap drives formation forward through junction again")
	train.honk()
	for i in 2400:
		train._process(1.0 / 60)
		if train.stopped and train.track == branch: train.honk()
		if train.track == stem and train._dir < 0 and train._head < 450: break
	_check(train.track == stem and train._dir < 0, "Formation returns from branch after child restarts it")
	train.park_at(250)
	train._dir = 1
	train._route_choices.clear()
	_tool(Action.TRACK)
	_stroke([junction.position])
	_check(junction.selected == 1, "Fork can select straight route once formation clears")
	train.honk()
	for i in 900:
		train._process(1.0 / 60)
		if train.track == stem and train._head > 650: break
	_check(train.track == stem and train._head > 650 and absf(train.cars[-1].position.y - 430) < 0.1, "Straight setting keeps whole train on main edge")
	train.park_at(250)
	_tool(Action.ERASE)
	_stroke([Vector2(700, 430), Vector2(760, 430)])
	_check(not junction.active, "Removing junction rails disables broken graph instead of linking unrelated edge")
	_check(Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Detached switch ports remain valid for saving after rail erasing")
	_world._undo_last_track()
	_check(junction.active and stem in _world._tracks, "Undo track erase reconnects original graph ports")


func _switch_motion_refresh() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_stroke([Vector2(700, 430), Vector2(850, 300), Vector2(1100, 200)])
	var stem = _world._tracks[0]
	var branch = _world._tracks[1]
	_world._switches[0].selected = 2
	var station := Main.Station.new()
	_world.add_child(station)
	station.snap_to(branch, 220, false)
	_world._stations.append(station)
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(stem, Color.RED, 0)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	train.park_at(450)
	_world._refresh_station_stops()
	var cell := Vector2i(20, 20)
	_world._landscape.cells[cell] = "forest"
	_world._landscape._decorations(cell, "forest")
	_world._landscape.decoration_clear(Vector2.ZERO, 1)
	var cached: Array = _world._landscape._decor_cache[cell].items.duplicate(true)
	train.set_stopped(false)
	train._speed = Main.Train.MAX_SPEED
	train._process(1.0)
	_check(train.track == branch and train.station_offsets.size() == 1 and is_equal_approx(train.station_offsets[0], 220), "Crossing a switch refreshes the moving train's stops on its new edge")
	_check(not _world._landscape._index_dirty and _world._landscape._decor_cache.has(cell) and _world._landscape._decor_cache[cell].items == cached, "Switch traversal preserves the world's clearance index and decoration cache")
	for i in 600:
		train._process(1.0 / 60)
		if train.stopped: break
	_check(train.stopped and train._waiting_station == station and absf(train._head - 220) < 0.1, "Train still stops and loads at a station after changing graph edge")
	train._dir = -1
	train.set_stopped(false)
	train._speed = Main.Train.MAX_SPEED
	for i in 600:
		train._process(1.0 / 60)
		if train.track == stem: break
	_check(train.track == stem and train.station_offsets.is_empty(), "Returning through switch removes stops belonging to the departed edge")
	_check(not _world._landscape._index_dirty and _world._landscape._decor_cache.has(cell), "Reverse switch traversal also leaves terrain caches intact")
	_world.multiple_stations_enabled = false
	_world._station = station
	train.park_at(450)
	train.set_stopped(false)
	train._speed = Main.Train.MAX_SPEED
	train._process(1.0)
	_check(train.track == branch and is_equal_approx(train.station_offset, 220), "Single-station mode also discovers its stop after traversing a switch")


func _short_network_approach() -> void:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(700, 430)])
	_tool(Action.TRACK)
	_stroke([Vector2(250, 430), Vector2(500, 230), Vector2(900, 230)])
	_tool(Action.TRAIN)
	_stroke([Vector2(320, 360)])
	var train = _world._trains[0]
	train.set_process(false)
	_check(train._head > 130, "New formation shifts far enough to fit short approach before junction")
	var separated := true
	for i in range(1, train.cars.size()): separated = separated and train.cars[i].position.distance_to(train.cars[i - 1].position) > 40
	_check(separated, "New wagons do not pile up at connected track boundary")
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1000, 430)])
	_tool(Action.TRACK)
	_stroke([Vector2(800, 430), Vector2(650, 330), Vector2(400, 250)])
	var backward = _world._switches[0]
	_check(backward.ports[0].tangent.dot(Vector2.RIGHT) > 0.99 and backward.ports[2].tangent.dot(Vector2.LEFT) > 0.99, "Branch drawn backwards gets its stem on the opposite side")
	_tool(Action.TRACK)
	_stroke([Vector2(300, 250), Vector2(300, 400), Vector2(300, 560)])
	_world._crossings._process(0.0)
	_check(_world._crossings.marks.size() == 1 and _world._crossings.marks[0].point.distance_to(Vector2(300, 430)) < 3, "Plain crossing is drawn as a diamond, the fork is not")
	_world._undo_last_track()
	_world._crossings._process(0.0)
	_check(_world._crossings.marks.is_empty(), "Undo removes the crossing diamond")
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1000, 430)])
	_stroke([Vector2(300, 150), Vector2(600, 150)])
	var side_track = _world._tracks[1]
	_world._crossings._process(0.0)
	_check(_world._crossings.ends.size() == 4, "Every free end gets a buffer stop")
	_stroke([Vector2(600, 150), Vector2(700, 200), Vector2(780, 330), Vector2(800, 430)])
	_check(_world._tracks.size() == 2 and _world._switches.size() == 1 and _world._switches[0].ports.size() == 3, "Extending a free end onto another rail's middle builds a switch")
	var arriving: Vector2 = side_track.curve.sample_baked_with_rotation(side_track.length()).x
	_check(_world._switches[0].ports[2].track == side_track and absf(arriving.dot(Vector2.RIGHT)) > 0.99, "Joined path arrives alongside the rail")
	_world._crossings._process(0.0)
	_check(_world._crossings.ends.size() == 3, "Joined end loses its buffer stop")
	_world._undo_last_track()
	_check(_world._switches.is_empty() and absf(side_track.length() - 300) < 10, "One undo removes the extension and its switch")
	_stroke([Vector2(500, 250), Vector2(650, 430)])
	_check(_world._switches.size() == 1 and _world._tracks.size() == 3, "A fresh stroke ending on a rail also joins it through a switch")


func _living_world() -> void:
	_tool(Action.CROSSING)
	_stroke([Vector2(450, 430)])
	_tool(Action.BRIDGE)
	_stroke([Vector2(600, 430)])
	_tool(Action.TUNNEL)
	_stroke([Vector2(900, 430)])
	_tool(Action.ANIMAL)
	_stroke([Vector2(350, 230)])
	_check(_world._features.size() == 3 and _world._cargo[-1].character_kind == "rabbit", "Scenery tools place crossing, bridge and tunnel while rabbit is a passenger")
	var crossing = _world._features[0]
	var bridge = _world._features[1]
	var tunnel = _world._features[2]
	var animal = _world._cargo[-1]
	var train = _world._trains[0]
	train.set_process(false)
	crossing._process(0.5)
	_check(crossing.approaching and crossing.barrier > 0.9, "Crossing closes barriers for nearby train")
	train.park_at(900)
	crossing._process(0.5)
	_check(not crossing.approaching and crossing.barrier < 0.1, "Crossing opens once formation clears")
	train.park_at(250)
	_tool(Action.TRACK)
	_stroke([train.cars[0].position])
	_check(animal.reaction > 0, "Real horn interaction makes nearby animal hop")
	train.park_at(675)
	_stroke([train.cars[0].position])
	Support.settle_animations(self)
	_check(tunnel.reaction > 0 and tunnel._sound.playing, "Tunnel answers nearby horn with delayed echo")
	bridge._process(0.3)
	_check(bridge.approaching and bridge._sound_clock > 0, "Moving wagons trigger bridge clatter")
	_world._toolbar.activate(Action.EVENING)
	_check(_world._evening, "Evening tool toggles lighting")
	_world._undo_last_track()
	_check(not _world._evening, "Undo restores daylight")
	_world._redo_last_action()
	_check(_world._evening, "Redo restores evening")
	_tool(Action.CROSSING)
	_stroke([crossing.position, Vector2(500, 430)])
	_check(_world._features.size() == 3 and absf(crossing.position.x - 500) < 0.1, "Scenery can move with same tool without duplication")
	_world._undo_last_track()
	_check(absf(crossing.position.x - 450) < 0.1, "Undo restores scenery placement")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.features.size() == 3 and data.evening, "Living-world snapshot validates")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	_check(_world._features.size() == 3 and _world._evening and _world._switches.size() == 1, "Reload restores scenery, lighting and railway graph together")
	for loaded in _world._trains: loaded.set_process(false)
	_tool(Action.STATION)
	_stroke([Vector2(350, 320)])
	_tool(Action.PERSON)
	Support.settle_animations(self)
	_stroke([_world._trains[0].cars[1].position])
	_tool(Action.ANIMAL)


func _traffic_regressions() -> void:
	var before := Main.HistoryState.capture(_world)
	var train = _world._trains[0]
	var crossing = _world._features[0]
	var bridge = _world._features[1]
	var tunnel = _world._features[2]
	var junction = _world._switches[0]
	train.park_at(900)
	_tool(Action.TRACK)
	_stroke([Vector2(200, 510), Vector2(1150, 510)])
	_tool(Action.TRAIN)
	_stroke([Vector2(450, 510)])
	var neighbor = _world._trains[-1]
	neighbor.set_process(false)
	neighbor.honk()
	crossing._process(0.5)
	_check(not crossing.approaching and crossing.barrier < 0.1, "Parallel rail traffic does not close crossing")
	train.park_at(600)
	train._dir = 1
	train.honk()
	crossing._process(0.5)
	_check(not crossing.approaching, "Cleared formation moving away does not retrigger crossing")
	crossing.position = Vector2(800, 430)
	crossing.dock_offset = 600
	train.park_at(450)
	train.honk()
	junction.selected = 2
	crossing._process(0.5)
	_check(not crossing.approaching, "Selected branch bypasses crossing on straight edge")
	junction.selected = 1
	crossing._process(0.5)
	_check(crossing.approaching and crossing.barrier > 0.9, "Selected connected route warns before train reaches crossing edge")
	train.park_at(600)
	crossing._process(0.5)
	_check(crossing.approaching, "Stopped train occupying road keeps barriers closed")
	train.park_at(900)
	train._dir = 1
	train.honk()
	crossing._process(0.5)
	_check(not crossing.approaching, "Crossing opens after final wagon clears road")
	train._dir = -1
	crossing._process(0.5)
	_check(crossing.approaching, "Reversing formation is detected from its leading wagon")
	train.set_stopped(true)
	train.park_at(900)
	neighbor.park_at(400)
	neighbor.honk()
	bridge._process(0.3)
	_check(not bridge.approaching, "Bridge also ignores neighboring rail")
	crossing.barrier = 0
	crossing.rotation = 0.7
	var both_up := true
	for side in [-1, 1]:
		var arm: Vector2 = crossing.barrier_arm(side).rotated(crossing.global_rotation)
		both_up = both_up and arm.y < -80 and absf(arm.x) < 0.1
	_check(both_up, "Both barriers rise screen-up on rotated track")
	Main.HistoryState.apply(_world, before)
	train.park_at(675)
	_tool(Action.WAGON)
	_stroke([Vector2(900, 430)])
	var loose = _world._loose_wagons[-1]
	_tool(Action.TRACK)
	var crate = _world._cargo[0]
	Support.settle_animations(self)
	_stroke([crate.global_position, loose.position])
	Support.settle_animations(self)
	_check(loose.load_item == crate and tunnel.z_index > 6 + loose.z_index + crate.z_index, "Tunnel roof occludes loaded loose wagon and payload layer")
	_check(tunnel.covers(train.cars[0].to_global(Vector2(28, 0))), "Tunnel also occludes evening locomotive glow")
	_world._smoke._puffs.clear()
	train.honk()
	_check(_world._smoke._puffs.is_empty(), "Locomotive horn inside tunnel does not emit escaping steam")
	var tunnel_rotation: float = tunnel.rotation
	tunnel.rotation = 0.55
	_world._smoke.add_puff(tunnel.to_global(Vector2(0, 0)))
	_world._smoke.add_puff(tunnel.to_global(Vector2(-120, 0)))
	_check(_world._smoke._puffs.size() == 1 and tunnel.z_index > _world._smoke.z_index, "Rotated tunnel filters inside steam and occludes older drifting puffs")
	tunnel.preview = true
	_world._smoke.add_puff(tunnel.global_position)
	tunnel.preview = false
	tunnel.hide()
	_world._smoke.add_puff(tunnel.global_position)
	tunnel.show()
	_check(_world._smoke._puffs.size() == 3, "Uncommitted or hidden tunnels do not suppress outdoor steam")
	tunnel.rotation = tunnel_rotation
	var start_mouth: Vector2 = tunnel.mouth(-1).position
	var end_mouth: Dictionary = tunnel.mouth(1)
	_tool(Action.TUNNEL)
	_stroke([end_mouth.position, end_mouth.position + end_mouth.direction * 60])
	_check(_world._features.size() == 3 and absf(tunnel.half_length - 110) < 4 and tunnel.mouth(-1).position.distance_to(start_mouth) < 4, "Dragging a tunnel portal lengthens the hill and keeps the other mouth")
	_check(tunnel.covers(end_mouth.position + end_mouth.direction * 40) and not tunnel.covers(end_mouth.position + end_mouth.direction * 80), "Longer tunnel hides trains along its whole length")
	_check(absf(Main.WorldStore.capture(_world).features[2].length - tunnel.half_length) < 0.01, "Tunnel length is saved")
	_world._undo_last_track()
	_check(absf(tunnel.half_length - 80) < 0.01, "Undo restores tunnel length")
	var tunnel_spot: Vector2 = tunnel.global_position
	_tool(Action.TUNNEL)
	_stroke([tunnel_spot, tunnel_spot + Vector2(0, -220)])
	_check(_world._features.size() == 3 and tunnel.is_visible_in_tree() and tunnel.global_position.distance_to(tunnel_spot) < 0.1, "Tunnel dropped beside the track stays where it was")
	var bin := _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_tool(Action.TUNNEL)
	_stroke([tunnel_spot, tunnel_spot + Vector2(0, -120), bin])
	_check(_world._features.size() == 2 and not tunnel.is_visible_in_tree() and not _world._toolbar._remove.active, "Tunnel dropped on the remove target disappears")
	_world._undo_last_track()
	_check(_world._features.size() == 3 and tunnel.is_visible_in_tree(), "Undo brings removed tunnel back")
	var crates := _world._cargo.size()
	var spare = null
	for item in _world._cargo:
		if item.get_parent() == _world._cargo_layer or item.get_parent() is Main.Station: spare = item
	_tool(Action.TRACK)
	_stroke([spare.global_position, spare.global_position + Vector2(0, -80), bin])
	_check(_world._cargo.size() == crates - 1 and not spare.is_visible_in_tree(), "Crate dropped on the remove target disappears")
	_world._undo_last_track()
	_check(_world._cargo.size() == crates and spare.is_visible_in_tree(), "Undo returns the removed crate")
	var wagons := _world._loose_wagons.size()
	_tool(Action.WAGON)
	_stroke([loose.position, loose.position + Vector2(0, -80), bin])
	_check(_world._loose_wagons.size() == wagons - 1 and _world._cargo.size() == crates - 1, "Removing a wagon also removes its load")
	_world._undo_last_track()
	_check(_world._loose_wagons.size() == wagons and loose.load_item == crate and _world._cargo.size() == crates, "Undo returns wagon together with its load")
	var stations: int = _world._all_stations().size()
	var station = _world._all_stations()[0]
	_tool(Action.TRACK)
	_stroke([station.to_global(Main.Station.BUILDING_CENTER), station.to_global(Main.Station.BUILDING_CENTER) + Vector2(0, -80), bin])
	_check(_world._all_stations().size() == stations - 1 and not station.is_visible_in_tree(), "Station dropped on the remove target disappears with its crates")
	_world._undo_last_track()
	_check(_world._all_stations().size() == stations and station.is_visible_in_tree(), "Undo returns the station")
	_tool(Action.ANIMAL)


func _world_reset() -> void:
	Support.settle_animations(self)
	var toolbar = _world._toolbar
	var all_visible := true
	for action in Main.Toolbar.TOOLS:
		var button: Button = toolbar._buttons[action]
		all_visible = all_visible and button.is_visible_in_tree() and toolbar.action_at(button.get_global_rect().get_center()) == (Action.BLOCKED if button.disabled else action)
	_check(all_visible, "Every tool is visible and directly reachable without changing pages")
	var before := Main.HistoryState.capture(_world)
	_world._pan_world(Vector2(80, -50))
	_world._zoom_at(Vector2(640, 300), 1.3)
	var old_position: Vector2 = _world._camera.position
	var old_zoom: Vector2 = _world._camera.zoom
	_control_tap(Action.WORLD)
	await process_frame
	_control_tap(Action.RESET)
	await process_frame
	await process_frame
	_check(toolbar.reset_pending and Main.HistoryState.capture(_world) == before, "Reset first asks and preserves entire world")
	_control_tap(Action.TRACK)
	_stroke([Vector2(100, 200), Vector2(500, 200)])
	_world._pan_world(Vector2(500, 200))
	_world._zoom_at(Vector2(640, 300), 0.8)
	_check(Main.HistoryState.capture(_world) == before and _world._camera.position == old_position and _world._camera.zoom == old_zoom, "Confirmation blocks world editing and navigation")
	var confirm: Vector2 = toolbar._buttons[Action.CONFIRM_RESET].get_global_rect().get_center()
	_mouse(true, confirm)
	var outside := Vector2(20, 120)
	var motion := InputEventMouseMotion.new()
	motion.position = outside
	root.push_input(motion, true)
	_mouse(false, outside)
	_check(toolbar.reset_pending and not _world._tracks.is_empty(), "Dragging off confirmation does not reset")
	_control_tap(Action.CANCEL_RESET, true)
	_check(not toolbar.reset_pending and Main.HistoryState.capture(_world) == before, "Touch cancel preserves the world")
	_control_tap(Action.WORLD)
	await process_frame
	_control_tap(Action.RESET)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(not toolbar.reset_pending, "Focus loss dismisses pending reset")
	_control_tap(Action.WORLD, true)
	await process_frame
	_control_tap(Action.RESET, true)
	await process_frame
	_control_tap(Action.CONFIRM_RESET, true)
	_check(not toolbar.reset_pending and _world._tracks.is_empty() and _world._trains.is_empty() and _world._cargo.is_empty() and _world._all_stations().is_empty(), "Confirmed touch reset clears railway, trains, stations and cargo")
	_check(_world._switches.is_empty() and _world._features.is_empty() and _world._loose_wagons.is_empty() and not _world._evening, "Reset also clears junctions, scenery, loose wagons and evening")
	_check(_world._camera.position == Vector2.ZERO and _world._camera.zoom == Vector2.ONE and _world._tool == Action.HAND and _world._color_i == 0 and _world._smoke._puffs.is_empty(), "Reset starts at fresh view, tool, colors and smoke")
	_control_tap(Action.UNDO)
	_check(Main.HistoryState.capture(_world) == before, "One undo restores all reset objects and loaded wagon identities")
	_check(_world._camera.position == old_position and _world._camera.zoom == old_zoom, "Undo reset also restores previous view")
	_control_tap(Action.REDO)
	_check(_world._tracks.is_empty() and _world._camera.position == Vector2.ZERO, "Redo reapplies reset and fresh view")
	_control_tap(Action.UNDO)
	_world._camera.position = Vector2.ZERO
	_world._camera.zoom = Vector2.ONE
	_world._camera.force_update_scroll()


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


func _tap_follow(touch := false) -> void:
	var point: Vector2 = _world._vehicle_controls.button_rect().get_center()
	for pressed in [true, false]:
		var event: InputEvent = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
		if touch: event.index = 0
		else: event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)


func _pause_play() -> void:
	await _fresh()
	_world._traffic.set_process(false)
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(550, 320)])
	var station = _world._station
	station.automatic_departure = true
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	var waiting = _world._trains[0]
	waiting.set_process(false)
	waiting.honk()
	_advance_to_stop(waiting)
	waiting._process(3)
	var remaining: float = waiting._departure_remaining
	_tool(Action.TRAIN)
	_stroke([Vector2(950, 430)])
	var moving = _world._trains[-1]
	moving.set_process(false)
	moving.set_stopped(false)
	moving._process(0.1)
	_world._roads.replace([PackedVector2Array([Vector2(200, 560), Vector2(1100, 560)])])
	_world._place_car(Vector2(400, 573))
	var car = _world._cars[0]
	car.stopped = false
	_world._traffic.step(0.1)
	var train_head: float = moving._head
	var train_speed: float = moving._speed
	var car_motion: Dictionary = car.capture_motion()
	var tool: int = _world._tool
	var depth := _world._history.size()
	Support.tap_button(self, _world, Action.PAUSE)
	_check(_world.simulation_paused and _world._tool == tool and _world._history.size() == depth and _world._toolbar._pause.selected, "Top pause button changes simulation state without selecting a tool or adding history")
	for i in 12:
		waiting._process(1)
		moving._process(1)
		_world._traffic.step(1)
	_check(waiting.stopped and remaining > 0 and waiting._departure_remaining == remaining, "Pause freezes the remaining automatic station departure timer")
	_check(moving._head == train_head and moving._speed == train_speed and not moving.stopped and car.capture_motion() == car_motion, "Pause preserves moving vehicle positions, speeds, routes and individual stop states")
	_world._smoke.add_puff(Vector2(200, 200))
	var puffs: Array = _world._smoke._puffs.duplicate(true)
	_world._smoke._process(3)
	_check(_world._smoke._puffs == puffs, "Steam freezes alongside paused vehicles")
	var feature := Main.RailFeature.new()
	feature.world = _world
	feature.kind = "crossing"
	_world.add_child(feature)
	feature.barrier = 0.5
	feature._process(2)
	_check(feature.barrier == 0.5 and feature._clock == 0, "Pause freezes crossing animation and simulation clocks")
	feature.queue_free()
	var before_resume := Main.WorldStore.capture(_world)
	_stroke([Vector2(200, 150), Vector2(1000, 150)])
	_check(not _world.simulation_paused and _world._tool == tool and Main.WorldStore.capture(_world) == before_resume and _world._drawing == null, "First click-drag during pause only resumes without building or moving a toy")
	_tool(Action.TRACK)
	_stroke([Vector2(200, 150), Vector2(1000, 150)])
	_check(_world._tracks.size() == 2 and not _world.simulation_paused, "Next gesture builds normally after click-to-resume")
	_world.set_simulation_paused(true)
	_world._undo_last_track()
	_check(_world._tracks.size() == 1 and _world.simulation_paused, "Undo construction preserves pause")
	_world._pan_world(Vector2(30, 20))
	_world._zoom_at(Vector2(640, 360), 1.2)
	_check(is_equal_approx(_world._camera.zoom.x, 1.2) and _world.simulation_paused, "Camera navigation works while paused")
	var paused_data := Main.WorldStore.capture(_world)
	Support.tap_button(self, _world, Action.PAUSE, true)
	_check(not _world.simulation_paused and not _world._toolbar._pause.selected and Main.WorldStore.capture(_world) == paused_data, "Touch resumes without changing the saved world or individual vehicle states")
	_world._application_platform = "Android"
	for pair in [[Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_APPLICATION_RESUMED],
		[Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_FOCUS_IN],
		[Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_IN]]:
		_world.notification(pair[0])
		_world.notification(pair[0])
		waiting._process(30)
		moving._process(30)
		_world._traffic.step(30)
		_check(_world.simulation_paused and _world._toolbar._pause.selected and waiting._departure_remaining == remaining
			and moving._head == train_head and car.capture_motion() == car_motion, "Leaving game pauses vehicles and station timers without changing individual states: " + str(pair[0]))
		_world.notification(pair[1])
		_world.notification(pair[1])
		_check(_world.simulation_paused and not _world._in_background, "Returning to game preserves pause until explicit play: " + str(pair[1]))
		Support.tap_button(self, _world, Action.PAUSE)
		_check(not _world.simulation_paused, "Play resumes after lifecycle pause: " + str(pair[0]))
	_world._application_platform = "Windows"
	_world._soundscape.unlock()
	for pair in [[Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_FOCUS_IN],
		[Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_IN]]:
		_world.notification(pair[0])
		_check(not _world.simulation_paused and not _world._soundscape.player.stream_paused, "Windows focus loss keeps game and music running")
		_world.notification(pair[1])
		_world.set_simulation_paused(true)
		_world.notification(pair[0])
		_world.notification(pair[1])
		_check(_world.simulation_paused, "Windows focus changes preserve a manual pause")
		var view := _world._camera.position
		_touch_world(0, true, moving.cars[0].global_position)
		_touch_world(1, true, Vector2(900, 180))
		_touch_world(1, false, Vector2(900, 180))
		_touch_world(0, false, moving.cars[0].global_position)
		_check(not _world.simulation_paused and _world._pressed_train == null and _world._active_index == -1 and _world._camera.position == view and _world._touches.is_empty(), "Resume touch consumes the whole multi-finger gesture without grabbing a train or panning")
	# Native probes exercise the actual platform API, unsupported when headless.
	if DisplayServer.get_name() != "headless":
		_world.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		_check(DisplayServer.screen_is_kept_on(), "Active running game inhibits screen sleep")
		_world.set_simulation_paused(true)
		_check(not DisplayServer.screen_is_kept_on(), "Pause releases platform screen-sleep inhibition")
		_world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		_world.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		_check(_world.simulation_paused and not DisplayServer.screen_is_kept_on(), "Returning to paused game keeps normal screen timeout enabled")
		_world.set_simulation_paused(false)
		_check(DisplayServer.screen_is_kept_on(), "Resuming play restores screen-sleep inhibition")
		_world.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		_check(not DisplayServer.screen_is_kept_on(), "Background running game releases platform screen-sleep inhibition")
		_world.set_simulation_paused(false)
		_check(not DisplayServer.screen_is_kept_on(), "Changing pause state in background cannot keep screen awake")
		_world.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		_check(DisplayServer.screen_is_kept_on(), "Foreground running game restores screen-sleep inhibition")
	waiting._process(1)
	moving._process(0.1)
	_world._traffic.step(0.1)
	_check(waiting._departure_remaining == remaining - 1 and moving._head != train_head and car.capture_motion() != car_motion, "Resume advances from preserved timers and positions without catching up paused time")
	for size in [Vector2i(1280, 720), Vector2i(320, 360)]:
		root.size = size
		await process_frame
		await process_frame
		var toolbar = _world._toolbar
		var pause_rect: Rect2 = toolbar._pause.get_global_rect()
		toolbar._zoom_control.present(1.2)
		_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(pause_rect) and not pause_rect.intersects(toolbar._panel.get_global_rect()) and not pause_rect.intersects(toolbar._home.get_global_rect()) and not pause_rect.intersects(toolbar._reset.get_global_rect()) and not pause_rect.intersects(toolbar._zoom_control.get_global_rect()), "Pause has a separate top hit target at " + str(size))
		_check(not toolbar._remove.get_global_rect().intersects(pause_rect), "Carrying to the bin cannot hit pause at " + str(size))


func _switch_join_undo() -> void:
	await _fresh()
	var base := Main.Track.new()
	_world.add_child(base)
	base.points = PackedVector2Array([Vector2(300, 200), Vector2(300, 500)])
	base.finalize(false)
	var branch := Main.Track.new()
	_world.add_child(branch)
	branch.points = PackedVector2Array([Vector2(300, 350), Vector2(700, 350)])
	branch.finalize(false)
	_world._tracks.assign([base, branch])
	var junction = preload("res://scripts/rail_junction.gd").new()
	junction.position = Vector2(300, 350)
	junction.ports = [{"track": base, "offset": 150.0, "direction": -1.0, "tangent": Vector2.UP, "origin": base}, {"track": branch, "offset": 0.0, "direction": 1.0, "tangent": Vector2.RIGHT, "origin": branch}]
	_world.add_child(junction)
	_world._switches.append(junction)
	var stroke := Main.Track.new()
	_world.add_child(stroke)
	stroke.points = PackedVector2Array([Vector2(300, 500), Vector2(700, 500), Vector2(700, 350)])
	stroke.finalize(false)
	_world._snap_start = {"track": base, "at_start": false}
	_world._snap_end = {"track": branch, "at_start": false}
	_world._connect_tracks(stroke)
	_check(junction.ports[1].track == base and branch in base.sources, "Joining tracks rebinds the old branch port to the merged track")
	for iteration in 2:
		_world._undo_last_track()
		_check(junction.ports[0].track == base and junction.ports[1].track == branch and base.sources.is_empty(), "Undo join restores exact switch bindings and rail lineage despite overlapping rails")
		_world._redo_last_action()
		_check(junction.ports[1].track == base and branch in base.sources, "Redo join restores switch bindings and lineage consistently")


func _fresh() -> void:
	_world = await Support.fresh_world(self, _world, true, true)
	# Headless runs report a minimised window; music rules are checked against a visible one.
	_world._soundscape.set_window_probe(func(): return false)


## Levels of the audio buses the game and the tests touch; the run puts them back at its end.
func _bus_levels() -> Dictionary:
	var levels := {}
	for bus in [&"Music", &"SFX", &"Ambient"]:
		var index := AudioServer.get_bus_index(bus)
		if index >= 0: levels[bus] = AudioServer.get_bus_volume_db(index)
	return levels


func _finish() -> void:
	if _world._soundscape != null: _world._soundscape.set_process(false)
	for player in _world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	await create_timer(0.1).timeout
	_world.queue_free()
	await process_frame
	for bus in _saved_buses: AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), _saved_buses[bus])
	print("Advanced play: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(label)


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


func _shared_world_state() -> void:
	await _fresh()
	var state = _world.world_state
	_check(state is RefCounted and state.read_geometry().tracks.is_empty(), "Shared state exists before world geometry and has no rendering dependency")
	var notifications := [0]
	state.edited.connect(func(_revision): notifications[0] += 1)
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_stroke([Vector2(700, 430), Vector2(850, 300), Vector2(1100, 200)])
	_tool(Action.TRAIN)
	_stroke([Vector2(450, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	_check(is_same(_world._tracks, state.tracks) and is_same(_world._trains, state.trains), "Legacy interaction and shared state use the same entity collections")
	_check(is_same(_world._roads.paths, state.road_paths) and is_same(_world._streams.paths, state.stream_paths) and is_same(_world._landscape.cells, state.landscape_cells), "Terrain and route nodes share model storage without duplicate collections")
	var geometry = state.read_geometry()
	_check(geometry.tracks.size() == 2 and geometry.switches.size() == 1 and notifications[0] > 0, "Data-only geometry and edit notifications reflect ordinary building")
	var original: Vector2 = _world._tracks[0].curve.get_point_position(0)
	geometry.tracks[0].curve.set_point_position(0, Vector2(-999, -999))
	geometry.roads.append(PackedVector2Array([Vector2.ZERO, Vector2.ONE]))
	geometry.landscape[Vector2i.ZERO] = "forest"
	_check(_world._tracks[0].curve.get_point_position(0) == original and state.road_paths.is_empty() and state.landscape_cells.is_empty(), "Mutating returned geometry never changes simulation data")
	var track = _world._tracks[0]
	track.transform = Transform2D(0.2, Vector2(17, -9))
	var transformed = state.read_geometry().tracks[0]
	_check(transformed.sample(100).is_equal_approx(track.global_transform * track.curve.sample_baked_with_rotation(100)), "Track data samples in world coordinates without exposing a scene node")
	track.transform = Transform2D.IDENTITY
	var trains = state.read_trains()
	var id: int = trains[0].id
	_check(trains.size() == 1 and trains[0].vehicles.size() == train.cars.size() and trains[0].locomotive.id == train.cars[0].get_instance_id(), "Typed train data groups actual car poses under a stable session ID")
	var position: Vector2 = train.cars[0].global_position
	trains[0].locomotive.transform.origin = Vector2(-999, -999)
	_check(train.cars[0].global_position == position, "Detached vehicle poses cannot move actual trains")
	var direction: float = train._dir
	_check(_world.request_train_action(id, "reverse") and train._dir == -direction and train.cars[0].global_position == position, "Public train command changes the authoritative simulation, not its presentation")
	_check(not _world.request_train_action(-1, "honk") and not _world.request_train_action(id, "unknown"), "Commands reject stale IDs and unknown actions")
	var revision: int = state.revision
	train._process(0.5)
	var poses = state.read_vehicles()
	_check(poses[0].transform == train.cars[0].global_transform and state.revision == revision, "Moving poses are read live without JSON captures or geometry edit events")
	var junction = _world._switches[0]
	train.set_stopped(true)
	var selected: int = junction.selected
	_check(_world.request_switch_toggle(junction.get_instance_id()) and state.read_switches()[0].selected != selected, "Switch command and data reader use the same railway junction")
	_world._undo_last_track()
	_check(state.read_switches()[0].selected == selected, "Shared command keeps switch changes undoable")
	_world._redo_last_action()
	_check(state.read_switches()[0].selected != selected, "Redo updates the same shared state")
	state.road_paths = [PackedVector2Array([Vector2(200, 600), Vector2(1100, 600)])]
	_world._roads.refresh()
	_world._place_car(Vector2(400, 613))
	_world._traffic.set_process(false)
	_check(state.read_vehicles().any(func(pose): return pose.kind == "car" and pose.transform == _world._cars[0].global_transform), "Road vehicles use the same presentation-neutral pose API")
	var rail_pose = state.read_trains()[0].locomotive
	_check(rail_pose.track_id == train.track.get_instance_id() and is_equal_approx(rail_pose.track_offset, train._head), "Pose identifies the actual rail and offset without changing route choices")
	var car = _world._cars[0]
	_check(_world.request_road_vehicle_action(car.get_instance_id(), "depart") and not car.stopped, "Road command departs the authoritative vehicle")
	_check(_world.request_road_vehicle_action(car.get_instance_id(), "toggle_stop") and car.stopped and not _world.request_road_vehicle_action(-1, "depart"), "Road command stops vehicles and rejects stale IDs")
	var item := Main.Cargo.new()
	train.cars[1].add_child(item)
	train.cars[1].load_item = item
	_world._cargo.append(item)
	var payload = state.read_payloads()[0]
	_check(payload.kind == "crate" and payload.owner_id == train.cars[1].get_instance_id() and payload.transform == item.global_transform, "Payload data keeps real container identity and pose")
	_world._streams.paths.append(PackedVector2Array([Vector2(1000, 350), Vector2(1000, 700)]))
	_world._streams.refresh()
	var bridges = state.read_geometry()
	_check(not bridges.road_bridges.is_empty() and bridges.features.any(func(feature): return feature.kind == "bridge" and feature.automatic), "Derived road and rail bridges are available without serializing their nodes")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data) and data.version == Main.WorldStore.VERSION and not data.has("world_state") and not data.has("view3d"), "State separation keeps the existing single JSON format")
	_world._reset_world()
	_check(_world.world_state == state and state.read_geometry().tracks.is_empty() and state.read_vehicles().is_empty() and state.read_train(id) == null, "Reset clears the shared model while keeping subscriptions valid")
	Main.WorldStore.restore(_world, data)
	_check(_world.world_state == state and state.tracks.size() == data.tracks.size() and state.road_paths.size() == data.roads.size(), "Loading populates the same shared state and geometry sources")
	_check(state.read_trains()[0].id != id and not _world.request_train_action(id, "honk"), "Reload uses fresh runtime IDs and rejects obsolete view commands")
