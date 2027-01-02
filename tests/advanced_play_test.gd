extends "res://tests/play_suite_base.gd"
## Jádro přehrávání: vlaky, stanice, náklad, postavičky, nabídky, zvuk a hudba, upload a obnovení světa. Quick spouští jen smoke průřez (--smoke).
const UploadProbe := preload("res://tools/upload_probe.gd")
const MusicCatalog := preload("res://scripts/music_catalog.gd")
const RailSignalArt := preload("res://scripts/rail_signal_art.gd")

func _run() -> void:
	# The audio buses belong to the process, not to a world: they are put back however the run ends.
	_saved_buses = _bus_levels()
	_suite_label = "Advanced play"
	await _fresh()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sky-ui-screenshot="):
			await _sky_ui_screenshots(arg.trim_prefix("--sky-ui-screenshot="))
			await _finish()
			return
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
	# Quick runs only the smoke route; Full and Play also run the play_*_test.gd suites.
	var scenarios := [
		_shared_world_state, _directional_driving, _multiple_stations, _station_departure_modes, _station_sizes, _consists_and_people,
		_characters_and_menu, _world_upload, _upload_probe, _upload_probe_profile, _hand_mode, _selection_timeout, _hand_carry_camera, _sound_and_music, _sky_voice,
		_music_catalog, _seasonal_music, _music_playlists, _music_transitions, _music_loader, _music_widget, _audio_settings_panel, _audio_panel_narrow,
		_menu_touch_scroll, _train_in_hand, _train_transfer_safety, _train_capacity, _switch_motion_refresh, _short_network_approach, _pause_play,
		_switch_join_undo, _switch_end_reversal, _branch_network, _living_world, _traffic_regressions, _world_reset, _train_switch_choices, _train_switch_round2, _train_switch_round3, _train_switch_routes, _train_switch_stations, _train_signals, _day_controls, _sky_panel_checks
	]
	if "--smoke" in OS.get_cmdline_user_args():
		scenarios = [_multiple_stations, _consists_and_people, _branch_network, _world_reset]
	if "--switches-only" in OS.get_cmdline_user_args(): scenarios = [_train_switch_choices, _train_switch_round2, _train_switch_round3, _train_switch_routes, _train_switch_stations]
	if "--signals-only" in OS.get_cmdline_user_args(): scenarios = [_train_signals]
	if "--upload-only" in OS.get_cmdline_user_args(): scenarios = [_world_upload, _upload_probe, _upload_probe_profile]
	await _run_scenarios(scenarios)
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

## II-F simple day controls: the five-button row (Ráno, Den, Večer, Noc,
## Automaticky) by real touch taps, manual highlight vs. soft automatic
## glow, Zpět/Znovu around the auto switch, no history from the automatic
## flow itself, and the tight narrow fit.
## --- Railway signals ('Návěstidlo', rail_signals.gd) --------------------
## Every drive steps the trains by hand and the signal evaluator with
## them (the 10x/s tick runs inside step, like Main's process does).


func _sig_drive(trains: Array, seconds: float, extra: Array = []) -> void:
	# 30 Hz is plenty for the stopping checks and keeps the suite inside
	# its time limit (the long waits are simulated, not real-time).
	for i in int(seconds * 30.0):
		for train in trains: train._process(1.0 / 30.0)
		for node in extra: node._process(1.0 / 30.0)
		_world._rail_signals.step(1.0 / 30.0)


func _sig_train(track: Node2D, head: float, color: Color, wagons := 1) -> Main.Train:
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(track, color, wagons)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	train.park_at(head)
	train._speed = 0.0
	return train


func _sig_straight(y := 350.0) -> Node2D:
	_stroke([Vector2(150, y), Vector2(1150, y)])
	return _world._tracks[0]


func _sig_tap(point: Vector2) -> void:
	_tool(Action.TRAIN_SIGNAL)
	_stroke([point])


func _sig_uid(index := 0) -> int:
	var marks: Array = _world.world_state.rail_signal_marks
	return int(marks[index].uid) if marks.size() > index else -1


## Signal, blocker in the section and a runner held at the red.
func _sig_held_setup() -> Array:
	var track := _sig_straight()
	var blocker := _sig_train(track, 800.0, Color("2e86ab"), 2)
	var runner := _sig_train(track, 300.0, Color("c73e2e"), 2)
	_sig_tap(Vector2(700, 392))
	runner.set_stopped(false)
	_sig_drive([runner], 8.0)
	return [track, blocker, runner]


func _train_signals() -> void:
	# Placement: the tapped side decides the valid direction (the
	# post stands on the right hand of a train it is valid for).
	await _fresh()
	var track := _sig_straight()
	_sig_tap(Vector2(700, 392))
	_sig_tap(Vector2(900, 308))
	var marks: Array = _world.world_state.rail_signal_marks
	_check(_world._train_signals.size() == 2 and marks.size() == 2, "Signals place beside the track on both sides")
	_check(marks[0].heading.is_equal_approx(Vector2.RIGHT) and marks[0].position.distance_to(Vector2(700, 384)) < 2.0, "South tap is valid eastbound, post on the right")
	_check(marks[1].heading.is_equal_approx(Vector2.LEFT) and marks[1].position.distance_to(Vector2(900, 316)) < 2.0, "North tap is valid westbound, post on the right")
	_sig_tap(Vector2(700, 392))
	_check(_world._train_signals.size() == 2, "A second signal on the same post is refused")
	_check(not _world._rail_signals.proposal(Vector2(700, 600)).valid, "A tap far from any track places nothing")
	# A train travelling the other way ignores the signal entirely.
	var west := _sig_train(track, 950.0, Color("2e86ab"), 1)
	west._dir = -1.0
	west.set_stopped(false)
	var west_held := false
	for i in 12:
		_sig_drive([west], 0.5)
		west_held = west_held or west.signal_held
	_check(not west_held and west._head < 300.0, "Westbound train passes an eastbound signal freely")
	# Refusals: on a road/crossing, at a tunnel, on a building, in water.
	_tool(Action.ROAD)
	_stroke([Vector2(980, 220), Vector2(980, 480)])
	var road_plan: Dictionary = _world._rail_signals.proposal(Vector2(980, 392))
	_check(not road_plan.valid and str(road_plan.reason) in ["road", "crossing"], "No signal on a road or at its crossing")
	_tool(Action.TUNNEL)
	_stroke([Vector2(500, 350)])
	_check(_world._features.any(func(f): return f.kind == "tunnel"), "Tunnel fixture stands on the track")
	var tunnel_plan: Dictionary = _world._rail_signals.proposal(Vector2(500, 392))
	_check(not tunnel_plan.valid and str(tunnel_plan.reason) == "tunnel", "No signal in a tunnel")
	_world._streams.lakes.append([Vector2(560, 405), Vector2(840, 405), Vector2(840, 475), Vector2(560, 475)])
	var water_plan: Dictionary = _world._rail_signals.proposal(Vector2(700, 392))
	_check(not water_plan.valid and str(water_plan.reason) == "water", "No signal in water")
	_world._streams.lakes.pop_back()
	_tool(Action.COTTAGE)
	_stroke([Vector2(700, 440)])
	var building_plan: Dictionary = _world._rail_signals.proposal(Vector2(700, 392))
	_check(not building_plan.valid and str(building_plan.reason) == "building", "No signal on a building: %s" % str(building_plan.reason))
	_check(_world._train_signals.size() == 2, "Refused places place nothing")
	# Automatic aspect: red while another train is in the section, a
	# smooth stop 14 units before it, and a release by itself.
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	var blocker := _sig_train(track, 800.0, Color("2e86ab"), 2)
	var runner := _sig_train(track, 300.0, Color("c73e2e"), 2)
	runner.set_stopped(false)
	_sig_drive([runner], 8.0)
	_check(runner.signal_held and not runner.stopped and absf(runner._head - 536.0) < 2.0, "Train holds 14 units before the red signal, not as a child stop")
	_check(not _world._rail_signals.shown_green(_sig_uid()), "Signal shows red while the section is occupied")
	blocker.park_at(200.0)
	_sig_drive([runner], 2.0)
	_check(not runner.signal_held and runner._head > 545.0, "Held train starts by itself once the section clears")
	# The child's tap beats the automatic aspect and is no Undo step.
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	blocker = _sig_train(track, 800.0, Color("2e86ab"), 2)
	runner = _sig_train(track, 300.0, Color("c73e2e"), 2)
	runner.set_stopped(false)
	_sig_drive([runner], 8.0)
	var history_before: int = _world._history.size()
	_check(_world.request_rail_signal_toggle(0) and _world._rail_signals.mode_of(_sig_uid()) == 2, "Tap on a red signal: green by hand")
	_check(_world.request_rail_signal_toggle(0) and _world._rail_signals.mode_of(_sig_uid()) == 1, "Tap on the green signal: red by hand")
	_sig_drive([runner], 3.0)
	_check(runner.signal_held and absf(runner._head - 536.0) < 2.0, "Red by hand holds the train")
	_check(_world._history.size() == history_before, "Signal taps are no Undo steps")
	_check(_world.request_rail_signal_toggle(0), "Tap again: green by hand")
	_sig_drive([runner], 4.0)
	_check(runner._head > 560.0 and _world._rail_signals.mode_of(_sig_uid()) == 0, "Green by hand lets one train pass, then automatic again")
	# Nothing jams for good: 20 s in front of an automatic red lets
	# the train through once; a hand red has no such limit (above).
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	blocker = _sig_train(track, 800.0, Color("2e86ab"), 2)
	runner = _sig_train(track, 300.0, Color("c73e2e"), 2)
	runner.set_stopped(false)
	_sig_drive([runner], 8.0)
	_sig_drive([runner], 10.0)
	_check(runner.signal_held and absf(runner._head - 536.0) < 2.0, "Automatic red still holds before 20 s")
	_sig_drive([runner], 16.0)
	_check(not runner.signal_held and runner._head > 560.0 and is_equal_approx(blocker._head, 800.0), "After 20 s the held train is let through once")
	# The fastest speed step still stops smoothly (look-ahead at 2x),
	# and pause freezes the evaluation entirely.
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	blocker = _sig_train(track, 800.0, Color("2e86ab"), 2)
	runner = _sig_train(track, 150.0, Color("c73e2e"), 2)
	runner.speed_scale = 2.0
	runner.set_stopped(false)
	_sig_drive([runner], 10.0)
	_check(runner.signal_held and absf(runner._head - 536.0) < 3.0, "A 2x train stops smoothly at the red signal")
	runner.set_process(true)
	_world.set_simulation_paused(true)
	var frozen_at: float = _world._rail_signals.sim_time
	var frozen_head: float = runner._head
	for i in 6: await process_frame
	_check(is_equal_approx(_world._rail_signals.sim_time, frozen_at) and is_equal_approx(runner._head, frozen_head) and runner.signal_held, "Pause freezes signal evaluation and the held train")
	_world.set_simulation_paused(false)
	runner.set_process(false)
	# Queue: a train behind a held train stops right behind it.
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	blocker = _sig_train(track, 900.0, Color("2e86ab"), 2)
	runner = _sig_train(track, 200.0, Color("c73e2e"), 2)
	runner.set_stopped(false)
	_sig_drive([runner], 8.0)
	var follower := _sig_train(track, 250.0, Color("2e8b57"), 1)
	follower.set_stopped(false)
	_sig_drive([runner, follower], 6.0)
	_check(runner.signal_held and follower.signal_held, "Both trains wait at the red signal")
	_check(absf(follower._head - 344.0) < 3.0, "The follower stops one coupling gap behind the held train")
	blocker.park_at(150.0)
	_sig_drive([runner, follower], 10.0)
	_check(not runner.signal_held and runner._head > 560.0, "The held leader goes first once the section clears")
	_check(follower.signal_held and absf(follower._head - 536.0) < 3.0, "The follower then holds at the signal itself")
	# The queued time does not count: the follower's own 20 s at the
	# signal starts only once it stands there itself.
	_sig_drive([runner, follower], 12.0)
	_check(follower.signal_held and absf(follower._head - 536.0) < 3.0, "Queued time buys no early pass at the signal")
	_sig_drive([runner, follower], 8.0)
	_check(not follower.signal_held and follower._head > 560.0, "After its own 20 s at the signal the follower is let through")
	# Wagons first: the leading vehicle is what stops 14 units ahead.
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(500, 308))
	_sig_train(track, 250.0, Color("2e86ab"), 2)
	var wagons_first := _sig_train(track, 700.0, Color("c73e2e"), 2)
	wagons_first._dir = -1.0
	wagons_first.set_stopped(false)
	_sig_drive([wagons_first], 8.0)
	_check(wagons_first.signal_held and absf(wagons_first._head - 492.0) < 3.0, "A wagons-first train stops by its leading wagon")
	# A closed loop with one signal and one train never stops itself.
	await _fresh()
	var loop_points: Array = []
	for i in 33:
		loop_points.append(Vector2(650, 400) + Vector2(cos(TAU * float(i) / 32.0) * 450.0, sin(TAU * float(i) / 32.0) * 200.0))
	_stroke(loop_points)
	track = _world._tracks[0]
	_check(track.closed, "Loop fixture is a closed track")
	_sig_tap(Vector2(700, 242))
	var looper := _sig_train(track, 300.0, Color("c73e2e"), 2)
	looper.set_stopped(false)
	var loop_held := false
	for i in 72:
		_sig_drive([looper], 0.5)
		loop_held = loop_held or looper.signal_held
	_check(not loop_held, "One train on a closed loop never stops at its own signal")
	# Two signals facing each other, and the section cut at the next
	# signal for the same direction.
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(400, 392))
	_sig_tap(Vector2(600, 392))
	_sig_tap(Vector2(700, 308))
	_check(_world._train_signals.size() == 3, "Three signals stand on the straight")
	_sig_train(track, 680.0, Color("2e86ab"), 1)
	var east := _sig_train(track, 150.0, Color("c73e2e"), 1)
	east.set_stopped(false)
	_sig_drive([east], 3.0)
	_check(not east.signal_held and east._head > 260.0, "The first signal stays green: its section ends at the next signal")
	_sig_drive([east], 5.0)
	_check(east.signal_held and absf(east._head - 436.0) < 3.0, "The second signal holds for the train in its section")
	# A switch inside the section: the section follows its live route.
	await _fresh()
	track = _sig_straight(430.0)
	_stroke([Vector2(800, 430), Vector2(950, 560), Vector2(1150, 660)])
	_check(_world._switches.size() == 1, "Switch fixture stands on the stem")
	_sig_tap(Vector2(500, 472))
	_check(not _world._rail_signals.proposal(Vector2(790, 472)).valid and str(_world._rail_signals.proposal(Vector2(790, 472)).reason) == "switch", "No signal right at the points of a switch")
	_sig_train(track, 900.0, Color("2e86ab"), 1)
	runner = _sig_train(track, 180.0, Color("c73e2e"), 1)
	runner.set_stopped(false)
	_sig_drive([runner], 6.0)
	_check(runner.signal_held and absf(runner._head - 336.0) < 3.0, "Red while a train stands in the section past the switch")
	_world._switches[0].selected = 2
	_sig_drive([runner], 3.0)
	_check(not runner.signal_held and (runner._head > 350.0 or runner.track != track), "Flipping the switch empties the section and the train goes")
	# A signal before a station: hold first, station stop after.
	await _fresh()
	track = _sig_straight()
	_tool(Action.STATION)
	_stroke([Vector2(950, 240)])
	_sig_tap(Vector2(700, 392))
	blocker = _sig_train(track, 850.0, Color("2e86ab"), 2)
	runner = _sig_train(track, 300.0, Color("c73e2e"), 2)
	runner.set_stopped(false)
	_sig_drive([runner], 8.0)
	_check(runner.signal_held and not runner.stopped and runner._waiting_station == null, "The train waits at the signal before the station")
	blocker.park_at(200.0)
	_sig_drive([runner], 12.0)
	_check(runner.stopped and not runner.signal_held, "After the signal the train takes its station stop")
	# A signal before a road crossing: the held train does not keep
	# the gates closed, and a car on the crossing still stops it.
	await _fresh()
	track = _sig_straight()
	_tool(Action.ROAD)
	_stroke([Vector2(800, 180), Vector2(800, 520)])
	_check(not _world._roads.rail_crossings.is_empty(), "Road fixture crosses the track")
	var crossing_feature = _world._roads.rail_crossings[0].feature
	crossing_feature.set_process(false)
	_sig_tap(Vector2(620, 392))
	blocker = _sig_train(track, 850.0, Color("2e86ab"), 2)
	runner = _sig_train(track, 250.0, Color("c73e2e"), 2)
	runner.set_stopped(false)
	_sig_drive([runner], 8.0, [crossing_feature])
	_check(runner.signal_held and absf(runner._head - 456.0) < 3.0, "The train holds at the signal before the crossing")
	_sig_drive([runner], 2.0, [crossing_feature])
	_check(crossing_feature.barrier < 0.3 and not runner.approaches_road_crossing(crossing_feature, track, 650.0), "The gates open for the wait at the signal")
	_tool(Action.CAR)
	_stroke([Vector2(800, 470)])
	_check(not _world._cars.is_empty(), "Car fixture stands on the road")
	var road_car = _world._cars[-1]
	road_car.set_process(false)
	road_car.stopped = true
	road_car.position = Vector2(800, 350)
	blocker.park_at(200.0)
	_sig_drive([runner], 6.0, [crossing_feature])
	_check(runner._head < 620.0 and runner._speed < 5.0, "The departing train waits for the car on the crossing")
	road_car.position = Vector2(800, 520)
	var gates_closed := false
	for i in 12:
		_sig_drive([runner], 0.5, [crossing_feature])
		await process_frame
		gates_closed = gates_closed or crossing_feature.barrier > 0.7
	_check(gates_closed and runner._head > 700.0, "The gates close again in time when the held train departs")
	# Erasing: with the Guma, with its track, and back with Undo/Redo.
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	_check(_world._train_signals.size() == 1, "Signal for the erase checks")
	_tool(Action.ERASE)
	_stroke([Vector2(700, 384)])
	_check(_world._train_signals.is_empty() and _world.world_state.rail_signal_marks.is_empty(), "The Guma erases the signal")
	_world._undo_last_track()
	_check(_world._train_signals.size() == 1, "Undo brings the erased signal back")
	_world._redo_last_action()
	_check(_world._train_signals.is_empty(), "Redo erases it again")
	_world._undo_last_track()
	_tool(Action.ERASE)
	_stroke([Vector2(700, 335), Vector2(700, 365)])
	_world._rail_signals.resolve_if_needed()
	_check(_world._train_signals.is_empty(), "Erasing the track erases its signal")
	_world._undo_last_track()
	_world._rail_signals.resolve_if_needed()
	_check(_world._train_signals.size() == 1 and _world.world_state.rail_signal_marks.size() == 1, "Undo of the track erase brings the signal back")
	_world._redo_last_action()
	_world._rail_signals.resolve_if_needed()
	_check(_world.world_state.rail_signal_marks.is_empty(), "Redo of the track erase takes the signal again")
	_world._undo_last_track()
	_tool(Action.ERASE)
	_stroke([Vector2(300, 335), Vector2(300, 365)])
	_world._rail_signals.resolve_if_needed()
	_check(_world.world_state.rail_signal_marks.size() == 1, "Erasing a span elsewhere keeps the signal on the remaining rail")
	_world._undo_last_track()
	# Loose wagons and trains inside a shed do not hold a section.
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	var loose := Main.Train.Car.new()
	loose.color = Color("2e86ab")
	_world._cargo_layer.add_child(loose)
	loose.loose_track = track
	loose.loose_offset = 700.0
	loose.position = track.curve.sample_baked(700.0)
	_world._loose_wagons.append(loose)
	runner = _sig_train(track, 300.0, Color("c73e2e"), 2)
	runner.set_stopped(false)
	_sig_drive([runner], 8.0)
	_check(not runner.signal_held and runner._head > 560.0, "A loose wagon in the section does not make the signal red")
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	_tool(Action.DEPOT)
	_stroke([Vector2(900, 350)])
	var shed = _world._features.filter(func(f): return f.kind == "depot")
	if shed.is_empty():
		# The tool tap needs room the fixture track lacks; stand the
		# shed directly, as a restored save would (insider.garage is
		# what the evaluator reads either way).
		var depot := Main.Depot.new()
		depot.kind = "depot"
		depot.world = _world
		depot.attached_track = track
		depot.dock_offset = 700.0
		depot.position = track.curve.sample_baked(700.0)
		_world.add_child(depot)
		_world._features.append(depot)
		shed = [depot]
	_check(not shed.is_empty(), "Shed fixture stands on the track")
	var insider := _sig_train(track, 850.0, Color("2e86ab"), 2)
	insider.garage = shed[0]
	runner = _sig_train(track, 300.0, Color("c73e2e"), 2)
	runner.set_stopped(false)
	_sig_drive([runner], 8.0)
	_check(not runner.signal_held and runner._head > 560.0, "A train inside the shed does not make the signal red")
	# The drawn foot is what must stand clear: a road under the drawn
	# foot (the logical post itself clear of it) refuses the place.
	await _fresh()
	track = _sig_straight()
	_tool(Action.ROAD)
	_stroke([Vector2(600, 452), Vector2(820, 452)])
	var drawn_plan: Dictionary = _world._rail_signals.proposal(Vector2(700, 392))
	_check(not drawn_plan.valid and str(drawn_plan.reason) == "road", "A road under the drawn foot refuses the place")
	# The whole drawn picture is tappable; the track centre is not.
	_sig_tap(Vector2(500, 392))
	marks = _world.world_state.rail_signal_marks
	var segs := RailSignalArt.segments(marks[0], 0.0)
	_check(not _world._rail_signals.hit_at(segs[2], 26.0).is_empty(), "A tap on the drawn arm reaches the signal")
	_check(not _world._rail_signals.hit_at(segs[1], 26.0).is_empty(), "A tap on the lamp reaches the signal")
	_check(_world._rail_signals.hit_at(marks[0].centre, 26.0).is_empty(), "A tap on the track by the signal still reaches a train")
	# At minimum zoom the padded signal hit must not steal a tap meant
	# for the locomotive held at the signal; the post itself still wins.
	await _fresh()
	var held_parts2: Array = _sig_held_setup()
	track = held_parts2[0]
	runner = held_parts2[2]
	_world._camera.zoom = Vector2.ONE * 0.4
	var loco_point: Vector2 = track.curve.sample_baked(runner._head - 30.0)
	_tool(Action.HAND)
	_stroke([loco_point])
	_check(_world._rail_signals.mode_of(_sig_uid()) == 0, "At min zoom a tap on the held locomotive reaches the train, not the padded signal")
	var pivot_now: Vector2 = RailSignalArt.segments(_world._rail_signals.at_index(0), 0.0)[1]
	_stroke([pivot_now])
	_check(_world._rail_signals.mode_of(_sig_uid()) != 0, "A tap on the post itself flips the signal")
	_tool(Action.ERASE)
	_stroke([loco_point])
	_check(_world._train_signals.size() == 1, "At min zoom the eraser on the held locomotive does not take the padded signal")
	_world._camera.zoom = Vector2.ONE
	# Trains deleted while held or dismissed leave no trace that
	# later ticks trip over.
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	blocker = _sig_train(track, 800.0, Color("2e86ab"), 2)
	runner = _sig_train(track, 300.0, Color("c73e2e"), 2)
	runner.set_stopped(false)
	_sig_drive([runner], 8.0)
	_check(runner.signal_held, "Held train for the deletion check")
	_world._trains.erase(runner)
	runner.queue_free()
	await process_frame
	await process_frame
	_sig_drive([blocker], 2.0)
	_check(_world._rail_signals._held_seconds.is_empty() and _world._rail_signals._decisions.is_empty(), "A deleted held train leaves no timers or decisions")
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	runner = _sig_train(track, 430.0, Color("c73e2e"), 1)
	runner._speed = 300.0
	runner.set_stopped(false)
	runner._speed = 300.0
	_world._rail_signals.step(0.3)
	_world._rail_signals.tap_index(0)
	_check(not _world._rail_signals._dismissed.is_empty(), "A too-close train is dismissed for this approach")
	_sig_drive([runner], 1.0)
	_check(runner._head > 560.0, "The dismissed train goes through the red")
	_world._trains.erase(runner)
	runner.queue_free()
	await process_frame
	await process_frame
	_sig_drive([], 1.0)
	_check(_world._rail_signals._dismissed.is_empty(), "A deleted dismissed train is forgotten")
	# A signal that goes away frees the train held at it, whichever
	# way it goes: Undo of the placement, the eraser, the track
	# erase, a load, a new world.
	await _fresh()
	var held_parts := _sig_held_setup()
	runner = held_parts[2]
	_check(runner.signal_held, "Held train for the Undo check")
	_world._undo_last_track()
	_check(_world._train_signals.is_empty() and not runner.signal_held, "Undo of the placement frees the held train")
	runner.set_stopped(false)
	_sig_drive([runner], 2.0)
	_check(runner._head > 540.0, "The freed train drives on by itself")
	await _fresh()
	held_parts = _sig_held_setup()
	runner = held_parts[2]
	_tool(Action.ERASE)
	_stroke([Vector2(700, 410)])
	_check(_world._train_signals.is_empty() and not runner.signal_held, "Erasing the signal frees the held train")
	await _fresh()
	held_parts = _sig_held_setup()
	runner = held_parts[2]
	track = held_parts[0]
	var pieces: Array = []
	for range_data in [[0.0, 460.0], [640.0, 360.0]]:
		var piece: Dictionary = _world.Erasing.make_piece(track.curve, range_data[0], range_data[1], track.closed)
		var piece_track := Main.Track.new()
		_world._track_layer.add_child(piece_track)
		piece_track.use_curve(piece.curve, false)
		piece_track.sources = [track] + track.sources
		piece["track"] = piece_track
		pieces.append(piece)
	var plans: Array = []
	for train in _world._trains:
		var mapped: Dictionary = _world._erased_offset(pieces, train._head)
		if not mapped.is_empty():
			plans.append({"train": train, "track": mapped.track, "offset": mapped.offset})
	var track_index: int = _world._tracks.find(track)
	_world._tracks.remove_at(track_index)
	for i in pieces.size():
		_world._tracks.insert(track_index + i, pieces[i].track)
	track.visible = false
	for plan in plans:
		plan.train.rebind_track(plan.track, plan.offset, false)
	_world._refresh_station_stops()
	_check(_world._train_signals.is_empty() and not runner.signal_held, "Erasing the track frees the held train")
	await _fresh()
	held_parts = _sig_held_setup()
	runner = held_parts[2]
	_world._train_signals = []
	_world._rail_signals.reset_live()
	_check(not runner.signal_held and _world._rail_signals._decisions.is_empty(), "A load or new world frees and forgets the held train")
	# A parked train just past the signal on a short loop must not
	# spend the green by hand: only a real crossing counts.
	await _fresh()
	var short_points: Array = []
	for i in 25:
		short_points.append(Vector2(640, 380) + Vector2(cos(TAU * float(i) / 24.0) * 220.0, sin(TAU * float(i) / 24.0) * 130.0))
	_stroke(short_points)
	track = _world._tracks[0]
	_sig_tap(Vector2(640, 292))
	var parked_offset: float = float(_world.world_state.rail_signal_marks[0].offset)
	runner = _sig_train(track, parked_offset + 6.0, Color("c73e2e"), 1)
	_world._rail_signals.step(0.3)
	_world._rail_signals.tap_index(0)
	_world._rail_signals.tap_index(0)
	_check(_world._rail_signals.mode_of(_sig_uid()) == 2, "Green by hand with the train parked past the signal")
	_sig_drive([runner], 2.0)
	_check(_world._rail_signals.mode_of(_sig_uid()) == 2, "Standing past the signal spends no green by hand")
	runner.set_stopped(false)
	for i in 40:
		_sig_drive([runner], 0.5)
		if _world._rail_signals.mode_of(_sig_uid()) == 0: break
	_check(_world._rail_signals.mode_of(_sig_uid()) == 0, "A real crossing spends the green by hand, then automatic again")
	# A shallow crossing refuses a signal within its clearance.
	await _fresh()
	track = _sig_straight()
	_tool(Action.ROAD)
	_stroke([Vector2(300, 450), Vector2(1000, 195)])
	_check(not _world._roads.rail_crossings.is_empty(), "Shallow crossing fixture crosses the track")
	var shallow_plan: Dictionary = _world._rail_signals.proposal(Vector2(700, 392))
	_check(not shallow_plan.valid and str(shallow_plan.reason) == "crossing", "No signal within a shallow crossing's clearance")
	# A train leaving a shed obeys a red just outside the door once
	# its leading vehicle is out.
	await _fresh()
	track = _sig_straight()
	var depot := Main.Depot.new()
	depot.kind = "depot"
	depot.world = _world
	depot.attached_track = track
	depot.dock_offset = 800.0
	depot.door_offset = 800.0
	depot.position = track.curve.sample_baked(800.0)
	_world.add_child(depot)
	_world._features.append(depot)
	depot.rebind(_world._tracks)
	_world._refresh_station_stops()
	_sig_tap(Vector2(700, 308))
	_check(_world._train_signals.size() == 1, "Signal west of the shed door stands")
	var leaver := _sig_train(track, 300.0, Color("c73e2e"), 2)
	leaver.enter_garage(depot)
	_world._rail_signals.step(0.3)
	_world._rail_signals.tap_index(0)
	_check(_world._rail_signals.mode_of(_sig_uid()) == 1, "Red by hand outside the shed door")
	depot.tap()
	_sig_drive([leaver], 8.0, [depot])
	var leaver_front: Dictionary = leaver.car_locations()[-1]
	_check(leaver.signal_held and depot.depth_of(float(leaver_front.offset)) < 0.0 and float(leaver_front.offset) > 562.0 and float(leaver_front.offset) < 800.0, "The leaving train holds at the red with its front outside the shed")
	# Regression (speed-up): the route of a leaving train must be
	# built from its front vehicle even while it is a subject only,
	# with a long train whose tail is still inside when the front
	# reaches the red 100 units from the door.
	await _fresh()
	track = _sig_straight()
	var depot2 := Main.Depot.new()
	depot2.kind = "depot"
	depot2.world = _world
	depot2.attached_track = track
	depot2.dock_offset = 800.0
	depot2.door_offset = 800.0
	depot2.position = track.curve.sample_baked(800.0)
	_world.add_child(depot2)
	_world._features.append(depot2)
	depot2.rebind(_world._tracks)
	_world._refresh_station_stops()
	_sig_tap(Vector2(850, 308))
	_check(_world._train_signals.size() == 1, "Signal 100 from the shed door stands")
	var long_leaver := _sig_train(track, 300.0, Color("c73e2e"), 3)
	long_leaver.enter_garage(depot2)
	_world._rail_signals.step(0.3)
	_world._rail_signals.tap_index(0)
	depot2.tap()
	_sig_drive([long_leaver], 10.0, [depot2])
	var long_front: Dictionary = long_leaver.car_locations()[-1]
	_check(long_leaver.signal_held and float(long_front.offset) > 710.0 and float(long_front.offset) < 790.0, "A long leaving train holds at the red before its tail exits")
	# live_distance must not stop a train for a wrong-direction visit
	# of the stop point (the loop pass-through case).
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	_world._rail_signals.step(0.3)
	_world._rail_signals.tap_index(0)
	var wrong_way := _sig_train(track, 700.0, Color("2e86ab"), 1)
	wrong_way._dir = -1.0
	var live_decision := {"track": track, "offset": 536.0, "backoff": 14.0, "signal_uid": _sig_uid(), "queue": false, "dir": 1.0}
	_check(_world._rail_signals.live_distance(wrong_way, live_decision) < 0.0, "live_distance ignores the wrong-direction visit")
	var queue_decision := {"track": track, "offset": 536.0, "backoff": 14.0, "signal_uid": _sig_uid(), "queue": true, "dir": 1.0}
	_check(_world._rail_signals.live_distance(wrong_way, queue_decision) < 0.0, "live_distance ignores the wrong-direction visit for a queue stop too")
	var right_way := _sig_train(track, 300.0, Color("c73e2e"), 1)
	_check(is_equal_approx(_world._rail_signals.live_distance(right_way, live_decision), 222.0), "live_distance still measures the valid approach")
	# The train passes the red from behind, turns, and then stops
	# when it arrives from the valid side.
	await _fresh()
	track = _sig_straight()
	_sig_tap(Vector2(700, 392))
	_world._rail_signals.step(0.3)
	_world._rail_signals.tap_index(0)
	var loop_train := _sig_train(track, 700.0, Color("c73e2e"), 2)
	loop_train._dir = -1.0
	loop_train.set_stopped(false)
	_sig_drive([loop_train], 4.0)
	_check(not loop_train.signal_held and loop_train._head < 530.0, "The train passes the red from behind without stopping")
	loop_train.turn_around()
	loop_train.set_stopped(false)
	_sig_drive([loop_train], 8.0)
	_check(loop_train.signal_held and loop_train._head > 430.0 and loop_train._head < 537.0, "After turning, the train stops at the red from the valid side")
	# Queue behind a held train whose tail stands on the previous
	# track, whose offsets run against the signal's track: the queue
	# stop is measured in the travel direction at the tail.
	await _fresh()
	var first_track := Main.Track.new()
	_world._track_layer.add_child(first_track)
	first_track.points = PackedVector2Array([Vector2(150, 350), Vector2(650, 350)])
	first_track.finalize(false)
	_world._tracks.append(first_track)
	var second_track := Main.Track.new()
	_world._track_layer.add_child(second_track)
	second_track.points = PackedVector2Array([Vector2(1150, 350), Vector2(650, 350)])
	second_track.finalize(false)
	_world._tracks.append(second_track)
	_world._create_junction({"track": first_track, "offset": 500.0, "position": Vector2(650, 350)}, second_track, second_track.length(), -1.0)
	_world._refresh_station_stops()
	_sig_tap(Vector2(710, 392))
	_check(_world._train_signals.size() == 1, "Signal past the join stands")
	_world._rail_signals.step(0.3)
	_world._rail_signals.tap_index(0)
	var train_a := _sig_train(first_track, 300.0, Color("c73e2e"), 2)
	train_a.set_stopped(false)
	_sig_drive([train_a], 10.0)
	_check(train_a.signal_held, "Train A holds at the red past the join")
	var a_tail: Dictionary = train_a.car_locations()[train_a.cars.size() - 1]
	_check(a_tail.track == first_track, "Train A's tail stands on the first track")
	var train_b := _sig_train(first_track, 120.0, Color("2e86ab"), 2)
	train_b.set_stopped(false)
	_sig_drive([train_b], 12.0)
	var b_front: Dictionary = train_b.car_locations()[0]
	_check(train_b.signal_held and b_front.track == first_track and float(b_front.offset) < float(a_tail.offset) and float(b_front.offset) > float(a_tail.offset) - 90.0, "Train B queues behind A's tail on the first track")
	# A long train backing out of a shed at the track end stops at the
	# red by the door without the end clamp jumping it forward; with
	# and without a switch elsewhere in the world.
	for with_switch in [false, true]:
		await _fresh()
		track = _sig_straight()
		if with_switch:
			var spur := Main.Track.new()
			_world._track_layer.add_child(spur)
			spur.points = PackedVector2Array([Vector2(450, 350), Vector2(450, 550)])
			spur.finalize(false)
			_world._tracks.append(spur)
			_world._create_junction({"track": track, "offset": 300.0, "position": Vector2(450, 350)}, spur, spur.length(), -1.0)
		var end_depot := Main.Depot.new()
		end_depot.kind = "depot"
		end_depot.world = _world
		end_depot.attached_track = track
		end_depot.end_at_max = true
		end_depot.dock_offset = track.length()
		end_depot.door_offset = track.length() - Main.Depot.LENGTH
		end_depot.position = track.curve.sample_baked(track.length())
		_world.add_child(end_depot)
		_world._features.append(end_depot)
		end_depot.rebind(_world._tracks)
		_world._refresh_station_stops()
		_sig_tap(Vector2(980, 308))
		_check(_world._train_signals.size() == 1, "Signal by the shed door at the track end stands")
		_world._rail_signals.step(0.3)
		_world._rail_signals.tap_index(0)
		var end_train := _sig_train(track, 300.0, Color("c73e2e"), 3)
		end_train.enter_garage(end_depot)
		end_depot.tap()
		var max_jump := 0.0
		var prev_front := INF
		for i in int(12.0 * 30.0):
			end_train._process(1.0 / 30.0)
			end_depot._process(1.0 / 30.0)
			_world._rail_signals.step(1.0 / 30.0)
			var front_now: float = float(end_train.car_locations()[-1].offset)
			if prev_front < INF: max_jump = maxf(max_jump, absf(front_now - prev_front))
			prev_front = front_now
			if end_train.signal_held and i > 30: break
		var end_front: Dictionary = end_train.car_locations()[-1]
		var end_loco: Dictionary = end_train.car_locations()[0]
		_check(end_train.signal_held and float(end_front.offset) > 842.0 and float(end_front.offset) < 847.0, "The leaving train stops at the usual distance before the red by the door")
		_check(max_jump <= 7.0, "No vehicle jumps more than one frame's travel at the stop")
		_check(float(end_loco.offset) > end_depot.door_offset and end_train.garage == end_depot, "Half-out at the red, the locomotive is still inside the shed")
		_world._rail_signals.tap_index(0)
		_sig_drive([end_train], 10.0, [end_depot])
		_check(end_train.garage == null and float(end_train.car_locations()[-1].offset) < 830.0, "After green the held half-out train leaves the shed")


func _day_controls() -> void:
	await _fresh()
	var toolbar = _world._toolbar
	_control_tap(Action.ENVIRONMENT, true)
	await process_frame
	_check(toolbar.environment_menu_open() and toolbar._environment_rows.size() == 3, "Environment opens with three rows")
	_check(toolbar._buttons[Action.MORNING].is_visible_in_tree() and toolbar._buttons[Action.DAY_AUTO].is_visible_in_tree(), "Morning and Automaticky buttons are visible")
	_check(toolbar._day_phase_grid.columns == 5, "Day row holds five buttons")
	for pair in [[Action.MORNING, "morning"], [Action.DAY, "day"], [Action.EVENING, "evening"], [Action.NIGHT, "night"]]:
		_control_tap(pair[0], true)
		await process_frame
		_check(_world._day_phase == pair[1] and not _world._day_auto, "Tap sets phase %s and leaves automatic mode" % pair[1])
		_check(toolbar._buttons[pair[0]].selected and not toolbar._buttons[pair[0]].soft_selected, "Manual phase %s is fully highlighted" % pair[1])
		_check(toolbar.environment_menu_open(), "Environment menu stays open after the %s tap" % pair[1])
	_control_tap(Action.DAY_AUTO, true)
	await process_frame
	_check(_world._day_auto and toolbar._buttons[Action.DAY_AUTO].selected, "Automaticky tap enables the day cycle")
	_world.advance_day_clock(600.0)
	var soft_action: int = {Action.MORNING: Action.MORNING, "morning": Action.MORNING, "day": Action.DAY, "evening": Action.EVENING, "night": Action.NIGHT}[_world._day_phase]
	_check(toolbar._buttons[soft_action].soft_selected and not toolbar._buttons[soft_action].selected, "In automatic mode the current phase (%s) glows softly" % _world._day_phase)
	_control_tap(Action.NIGHT, true)
	await process_frame
	_check(not _world._day_auto and _world._day_phase == "night", "Phase tap in automatic mode leaves the cycle")
	_world._undo_last_track()
	_check(_world._day_auto, "Undo of the manual phase restores automatic mode")
	_world._redo_last_action()
	_check(not _world._day_auto and _world._day_phase == "night", "Redo restores the manual night")
	_world.set_day_auto(true, 20)
	var history_size := _world._history.size()
	_world.advance_day_clock(5000.0)
	_check(_world._history.size() == history_size, "Automatic flow adds no history steps")
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	if not toolbar.environment_menu_open(): _control_tap(Action.ENVIRONMENT, true)
	await process_frame
	var panel: Rect2 = toolbar._environment_panel.get_global_rect()
	var gap: float = panel.end.y - toolbar._buttons[Action.DAY].get_global_rect().end.y
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel) and toolbar._environment_rows.size() == 3 and gap >= 0.0 and gap <= 12.0 * toolbar._ui_scale, "Environment fits the narrow viewport tightly")
	toolbar.close_menus()
	await _fresh()


## II-F advanced sky panel (☰ → Obloha) in the 2D map: every control by
## its target name, status data, world choices through the II-C API,
## preferences persisted to a temp GraphicsSettings file, and the II-B
## moon-style button harmless while the field does not exist yet.
func _sky_panel_checks() -> void:
	await _fresh()
	var toolbar = _world._toolbar
	var panel = _world._sky_panel
	var state = _world.sky_state
	_control_tap(Action.WORLD, true)
	await process_frame
	_check(toolbar.group_menu_open(Action.WORLD) and toolbar._buttons[Action.PARENTS_MENU].is_visible_in_tree() and not toolbar._buttons[Action.SKY_SETTINGS].is_visible_in_tree(), "Game menu offers the padlock row to the parents subpage where Obloha lives")
	await _reveal_world_button(Action.SKY_SETTINGS)
	_control_tap(Action.SKY_SETTINGS, true)
	await process_frame
	_check(panel.opened and not toolbar.picker_open(), "Obloha button opens the advanced sky panel")
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(panel._panel), "Sky panel fits the viewport")
	_check(panel.target_names().has("sky_mode") and panel.target_names().has("preset_norway") and panel.target_names().has("custom_day_plus") and panel.target_names().has("moon_style") and panel.target_names().has("milky_way") and panel.target_names().has("planets"), "Sky panel exposes sky, place, custom-time, Moon, Milky Way and planet targets")
	_check(not panel.target_names().has("phase_morning") and not panel.target_names().has("night_hour_21") and not panel.target_names().has("night_plus"), "Sky panel has no phase or night-hour controls")
	var status: Dictionary = _world.sky_panel_status()
	_check(str(status["date"]).contains(".") and str(status["time"]).contains(":") and str(status["sunrise"]).contains(":") and int(status["moon_percent"]) >= 0 and int(status["moon_percent"]) <= 100, "Sky status reports date, sunrise and Moon percent (%s)" % str(status))
	var sky_point: Vector2 = panel.target_rect("sky_mode").get_center()
	_mouse(true, sky_point)
	_mouse(false, sky_point)
	_check(state.sky_mode == "classic" and not toolbar._sky_astronomical, "Real tap on the panel switches to the classic sky")
	panel.press("sky_mode")
	_check(state.sky_mode == "astronomical" and toolbar._sky_astronomical, "Panel switches back to the astronomical sky")
	panel.press("style_subtle")
	_check(state.style_preset == "subtle", "Panel sets the subtle star style")
	panel.press("twinkle")
	_check(not state.twinkle_enabled, "Panel switches twinkle off")
	panel.press("time_real")
	_check(state.time_mode == "real", "Panel selects the real time source")
	state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 60)
	panel.press("custom_day_plus")
	_check(state.custom_day == 16 and state.time_mode == "custom", "Custom day step rolls the date and selects the custom source")
	panel.press("custom_day_minus")
	_check(state.custom_day == 15, "Custom day step goes back")
	panel.press("custom_month_plus")
	_check(state.custom_month == 8, "Custom month step advances")
	panel.press("custom_hour_minus")
	_check(state.custom_hour == 21, "Custom hour step goes back")
	panel.press("custom_hour_plus")
	_check(state.custom_hour == 22, "Custom hour step advances")
	state.time_mode = "game"
	panel.press("day_minutes_40")
	_check(_world._day_auto_minutes == 40, "Day length choice reaches the world cycle")
	panel.press("day_auto_toggle")
	_check(_world._day_auto, "Panel toggles the automatic day on")
	_world._undo_last_track()
	_check(not _world._day_auto, "Undo reverses the panel automatic-day toggle")
	panel.press("seasonal_length")
	_check(state.seasonal_day_length, "Panel enables the seasonal day length")
	panel.press("preset_norway")
	_check(is_equal_approx(state.latitude_deg, 69.6) and is_equal_approx(state.longitude_deg, 16.0), "Panel preset selects northern Norway")
	panel.press("lat_plus")
	_check(is_equal_approx(state.latitude_deg, 70.6), "Latitude step moves by one degree")
	panel.press("lat_minus")
	_check(is_equal_approx(state.latitude_deg, 69.6), "Latitude step goes back")
	state.latitude_deg = 89.5
	panel.press("lat_plus")
	_check(is_equal_approx(state.latitude_deg, 90.0), "Latitude step clamps at the pole")
	panel.press("preset_europe")
	_check(is_equal_approx(state.latitude_deg, 49.0) and is_equal_approx(state.longitude_deg, 16.0), "Panel preset restores central Europe")
	panel.press("season_winter")
	_check(_world._season == "winter", "Panel season comparison changes the world season")
	panel.press("sky_pause")
	_check(state.time_paused, "Panel pauses the sky time")
	var progress_before := _world._day_progress
	_world.advance_day_clock(600.0)
	_check(is_equal_approx(_world._day_progress, progress_before), "Paused sky time freezes the day clock")
	panel.press("sky_pause")
	# Etapa III toggles: real tap on the shared Milky Way/Planets row,
	# then press() both ways; the targets stay inside the scrolling
	# body at phone and tablet viewport sizes.
	state.milky_way_enabled = true
	state.planets_enabled = true
	_check(panel._body_rect.encloses(panel.target_rect("milky_way")) and panel._body_rect.encloses(panel.target_rect("planets")), "Milky Way and Planets targets sit enclosed in the panel body")
	var milky_point: Vector2 = panel.target_rect("milky_way").get_center()
	_mouse(true, milky_point)
	_mouse(false, milky_point)
	_check(panel.opened and not state.milky_way_enabled, "Real tap on Mléčná dráha switches the band off")
	panel.press("milky_way")
	_check(state.milky_way_enabled, "Milky Way toggle switches the band back on")
	panel.press("planets")
	_check(not state.planets_enabled, "Planets toggle switches planets off")
	panel.press("planets")
	_check(state.planets_enabled, "Planets toggle switches planets back on")
	var panel_viewport_size := root.size
	for panel_size in [Vector2i(2400, 1080), Vector2i(2000, 1200), Vector2i(1280, 720)]:
		root.size = panel_size
		await process_frame
		panel._relayout()
		_check(panel._body_rect.encloses(panel.target_rect("milky_way")) and panel._body_rect.encloses(panel.target_rect("planets")) and panel._body_rect.encloses(panel.target_rect("moon_style")), "Sky panel targets are reachable at %dx%d" % [panel_size.x, panel_size.y])
	root.size = panel_viewport_size
	await process_frame
	panel._relayout()
	var moon_before := str(state.moon_style)
	panel.press("moon_style")
	_check(panel.opened and str(state.moon_style) != moon_before and str(state.moon_style) in ["A", "B", "C"], "Moon style button cycles the II-B moon_style field (%s -> %s)" % [moon_before, str(state.moon_style)])
	var directory := OS.get_cache_dir().path_join("vlacky-ii-f-checks-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("graphics.cfg")
	var old_path := _world.graphics_settings_path
	var old_language_path := _world.language_settings_path
	var old_save := _world.save_path
	_world.graphics_settings_path = path
	_world.language_settings_path = directory.path_join("language.cfg")
	_world.save_path = directory.path_join("world.json")
	_world.persistence_enabled = true
	state.milky_way_enabled = false
	state.planets_enabled = true
	panel.press("style_vivid")
	panel.press("preset_south")
	panel.press("moon_style")
	panel.press("milky_way")
	panel.press("planets")
	_world.persistence_enabled = false
	_world.graphics_settings_path = old_path
	_world.language_settings_path = old_language_path
	_world.save_path = old_save
	var stored := Main.GraphicsSettings.load_sky(path)
	_check(stored.get("style_preset") == "vivid" and is_equal_approx(float(stored.get("latitude_deg", 0.0)), -35.0), "Panel preferences persist to a temp GraphicsSettings file")
	_check(str(stored.get("moon_style", "")) == str(state.moon_style) and str(state.moon_style) in ["A", "B", "C"], "Moon style choice survives the GraphicsSettings round-trip (%s)" % str(stored.get("moon_style", "?")))
	_check(stored.get("milky_way_enabled") == true and stored.get("planets_enabled") == false and state.milky_way_enabled and not state.planets_enabled, "Milky Way and Planets toggles survive the GraphicsSettings round-trip")
	state.milky_way_enabled = true
	state.planets_enabled = true
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory.path_join("world.json"))
	DirAccess.remove_absolute(directory)
	panel.press("close")
	_check(not panel.opened, "Close button closes the sky panel")
	await _fresh()


## II-F render captures (windowed run, not headless): the Environment
## menu open in Day, Night and automatic mode, plus the advanced panel,
## at the `--sky-shot-size=WxH` size. Files land next to the base name as
## `<base>-a-day.png` and siblings.
func _sky_ui_screenshots(base: String) -> void:
	var size := Vector2i(2400, 1080)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sky-shot-size="):
			var parts := arg.trim_prefix("--sky-shot-size=").split("x")
			size = Vector2i(parts[0].to_int(), parts[1].to_int())
	root.size = size
	await process_frame
	await process_frame
	var toolbar = _world._toolbar
	_world._set_day_phase("day")
	if not toolbar.environment_menu_open(): _control_tap(Action.ENVIRONMENT, true)
	await process_frame
	var env_rect: Rect2 = toolbar._environment_panel.get_global_rect()
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(env_rect), "Environment menu fits at %s" % str(size))
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-a-day.png"))
	_world._set_day_phase("night")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-a-night.png"))
	_world.set_day_auto(true, 20)
	_world.advance_day_clock(840.0)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-a-auto.png"))
	toolbar.close_menus()
	_world._set_day_phase("night")
	_world._open_sky_settings()
	await process_frame
	await process_frame
	_check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(_world._sky_panel._panel), "Sky panel fits %s" % str(size))
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-panel.png"))
	_world._sky_panel.scroll_body(760.0)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-panel-scrolled.png"))
	_world._sky_panel.close()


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
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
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
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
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
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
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
			_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
			_world.set_simulation_paused(false)
		elif mode == "off_road":
			_mouse(false, motion.position)
			_check(car.capture_motion() == pose, "Invalid car drop restores its original motion")
		else:
			_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
			_world.set_simulation_paused(false)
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
	_check(Main.Toolbar.PARENT_ACTIONS.has(Main.Toolbar.Action.UPLOAD) and Main.Toolbar.PARENT_ACTIONS.has(Main.Toolbar.Action.UPDATE) and Main.Toolbar.PARENT_ACTIONS.has(Main.Toolbar.Action.SKY_SETTINGS) and Main.Toolbar.PARENT_ACTIONS.has(Main.Toolbar.Action.AUDIO) and Main.Toolbar.PARENT_ACTIONS.has(Main.Toolbar.Action.DIAGNOSTICS), "Updates, reports, uploads, sound and Obloha are parent actions")
	var requested := [0]
	_world._toolbar.upload_requested.connect(func(_value): requested[0] += 1)
	_world.parent_gate_msec = 1500
	_control_tap(Action.WORLD, true)
	await process_frame
	await _reveal_world_button(Action.UPLOAD)
	_control_tap(Action.UPLOAD, true)
	_check(requested[0] == 0, "A quick tap on a parent button does not act")
	_world.parent_gate_msec = 0
	_control_tap(Action.UPLOAD, true)
	_check(requested[0] == 1, "A held parent button acts")


## The probe tool (tools/upload_probe.gd) keeps its uploader in its own folders. These checks use a mock
## transport and folders the probe makes itself; the real game's user:// profile is never read or written here.


## The probe tool (tools/upload_probe.gd) keeps its uploader in its own folders. These checks use a mock
## transport and folders the probe makes itself; the real game's user:// profile is never read or written here.
func _upload_probe() -> void:
	await _fresh()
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
	# A link is refused wherever it sits on the path: as the probe folder itself, or as a parent of it.
	if OS.get_name() == "Windows":
		var target := DirAccess.create_temp("vlacky-upload-test-link-target", true).get_current_dir()
		_write_text(target.path_join("keep.txt"), "KEEP")
		_write_text(target.path_join("vlacky-upload-probe-inside/keep.txt"), "KEEP")
		var suffix := "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
		var final_link := folder.get_base_dir().path_join("vlacky-upload-probe-link-final-" + suffix)
		var parent_link := folder.get_base_dir().path_join("vlacky-upload-probe-link-parent-" + suffix)
		var final_output: Array = []
		var parent_output: Array = []
		var made_final := OS.execute("cmd", PackedStringArray(["/c", "mklink", "/J", final_link.replace("/", "\\"), target.replace("/", "\\")]), final_output, true) == 0
		var made_parent := OS.execute("cmd", PackedStringArray(["/c", "mklink", "/J", parent_link.replace("/", "\\"), target.replace("/", "\\")]), parent_output, true) == 0
		var through_parent := parent_link.path_join("vlacky-upload-probe-inside")
		_check(made_final and made_parent and DirAccess.dir_exists_absolute(final_link) and DirAccess.dir_exists_absolute(through_parent), "The test junctions exist before the link checks run")
		_check(not UploadProbe.is_probe_folder(final_link) and UploadProbe.build_isolated_uploader(final_link) == null and not UploadProbe.remove_probe_folder(final_link) and DirAccess.dir_exists_absolute(final_link) and FileAccess.get_file_as_string(target.path_join("keep.txt")) == "KEEP", "A junction as the probe folder itself is refused, and removal leaves it and its target alone")
		_check(not UploadProbe.is_probe_folder(through_parent) and UploadProbe.build_isolated_uploader(through_parent) == null and not UploadProbe.remove_probe_folder(through_parent) and FileAccess.get_file_as_string(target.path_join("vlacky-upload-probe-inside/keep.txt")) == "KEEP", "A folder reached through a junction in its parent path is refused and its target survives")
		# Remove only the links; the target folder is then removed by its own path.
		DirAccess.remove_absolute(final_link)
		DirAccess.remove_absolute(parent_link)
		_remove_test_folder(target)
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
	await _fresh()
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
	for line in output: text += str(line) + "\n"
	# The child prints one JSON line; paths with spaces survive it, unlike a text pattern.
	var report = null
	for line in text.split("\n"):
		var clean := line.strip_edges()
		if clean.begins_with("UPLOAD_PROBE_CHILD_JSON "): report = JSON.parse_string(clean.trim_prefix("UPLOAD_PROBE_CHILD_JSON "))
	var fields: Dictionary = report if report is Dictionary else {}
	_check(exit_code == 0 and not fields.is_empty() and fields.get("ok") == true, "The probe child process runs to the end and reports success as JSON")
	_check(not fields.is_empty() and UploadProbe.normalize_folder(str(fields.get("user_dir", ""))).to_lower() == UploadProbe.normalize_folder(profile).to_lower(), "The child really runs with the throwaway profile")
	_check(int(fields.get("game_files", -1)) == 1, "The fake game queue holds exactly one file inside the child's profile")
	_check(int(fields.get("sent", -1)) == 1, "The probe sends exactly one request: its own test world")
	_check(int(fields.get("game_sent", -1)) == 0, "No fake game queue file is sent")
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
	# The next piece loads on a thread and may arrive well after the old one has ended.
	await _wait_until(func(): return sound.player != ending)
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


## Volitelný hlas oblohy (IV-D): výchozí vypnutí bez načtení, jedna stopa, tiché chybějící nahrávky.
func _sky_voice() -> void:
	await preload("res://tests/sky_voice_checks.gd").sky_voice(self, _check)


func _seasonal_music() -> void:
	await _fresh()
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
	await _fresh()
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
	var varied := true
	for season in ["spring", "summer", "autumn"]:
		varied = varied and catalog.playlist(season).tracks.size() >= 10
	_check(varied, "Spring, summer and autumn each offer at least ten pieces")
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
	# Without a season piece, a shuffled list plays each of its pieces once before any repeat.
	var shuffle = Main.Soundscape.new()
	shuffle.set_clock(func(): return date)
	shuffle.set_playlist("all_year")
	root.add_child(shuffle)
	var all_year: Array = catalog.playlist("all_year").tracks
	var seen := {shuffle.current_track_id(): true}
	for i in all_year.size() - 1:
		seen[shuffle._choose_next()] = true
	_check(seen.size() == all_year.size(), "A shuffled list plays each of its pieces once before any repeats")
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
	# Well into the incoming piece, so that a restart from its beginning cannot pass for a resume.
	incoming.seek(10.0)
	_check(await _wait_until(func(): return incoming.get_playback_position() >= 10.0), "The incoming piece reaches the place it was moved to")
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
	# The mixer may lag behind the clock: wait for both to move on, watching that
	# neither is ever heard from before the place where it paused.
	var behind := [false]
	var moved_on := await _wait_until(func():
		behind[0] = behind[0] or incoming.get_playback_position() < incoming_position - 0.03 or outgoing.get_playback_position() < outgoing_position - 0.03
		return incoming.get_playback_position() > incoming_position + 0.05 and outgoing.get_playback_position() > outgoing_position + 0.05)
	_check(moved_on and not behind[0], "Resuming continues both pieces from where they paused instead of starting over")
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
	# The fade pauses the players at its end; a long frame can expire a fixed wait first.
	await _wait_until(func(): return incoming.stream_paused and outgoing.stream_paused)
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


## Lets a soundscape run the way the game runs it, a frame at a time, until the condition holds: the threaded
## loader answers in its own time. A soundscape that processes itself is only waited on.
func _pump_music(sound, done: Callable, frames := 300) -> bool:
	for frame in frames:
		if not sound.is_processing(): sound._process(0.0)
		if done.call(): return true
		await process_frame
	return done.call()


## Frames until `done`, limited by real time: audio and threaded loads follow the clock,
## not the number of frames.
func _wait_until(done: Callable, msec := 10000) -> bool:
	var deadline := Time.get_ticks_msec() + msec
	while Time.get_ticks_msec() < deadline:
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
	# The waiting piece comes from the summer list, which shares no track with winter: the switch to winter
	# can never pick it again, whatever the shuffle of the cycle does.
	Support.advance_animations(self, 3)
	sound.set_playlist("summer")
	if not sound._requests.is_empty():
		await _pump_music(sound, func(): return sound._requests.is_empty())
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
	await _pump_music(sound, func(): return sound._requests.is_empty())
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


func _wait_frames(done: Callable, frames: int, max_msec := 5000) -> bool:
	var deadline := Time.get_ticks_msec() + max_msec
	var count := 0
	while count < frames or Time.get_ticks_msec() < deadline:
		if done.call(): return true
		await process_frame
		OS.delay_msec(5)
		count += 1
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
	panel._scroll_to(panel.target_rect("drive_sounds_toggle").position.y - body.position.y)
	_check(panel._body_rect.encloses(panel.target_rect("drive_sounds_toggle")), "On a short window the sections scroll to the Zvuky jízdy switch")
	var label: Rect2 = panel._switch_label_rect("drive_sounds_toggle")
	var switch: Rect2 = panel.target_rect("drive_sounds_toggle")
	_check(label.size.x > 0 and not label.intersects(switch) and panel._body_rect.encloses(label) and panel._body_rect.encloses(switch),
		"On a narrow window the Zvuky jízdy label and switch sit side by side inside the sections")
	panel._scroll_to(panel.target_rect("ambient_sounds_toggle").position.y - panel.target_rect("music_toggle").position.y)
	_check(panel._body_rect.encloses(panel.target_rect("ambient_sounds_toggle")) and panel._body_rect.encloses(panel._switch_label_rect("ambient_sounds_toggle"))
		and not panel._switch_label_rect("ambient_sounds_toggle").intersects(panel.target_rect("ambient_sounds_toggle")), "On a short window the Zvuky okolí row can be reached too")
	panel._scroll_to(0)
	label = panel._switch_label_rect("music_toggle")
	switch = panel.target_rect("music_toggle")
	_check(label.size.x > 0 and not label.intersects(switch) and panel._body_rect.encloses(label) and panel._body_rect.encloses(switch),
		"On a narrow window the Hudba label and switch sit side by side inside the sections")
	panel._scroll_to(0)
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


## The world menu on a short window: a finger drag over its sections scrolls them without a tap, without panning
## the world, and a tap on a button afterwards still works.
func _menu_touch_scroll() -> void:
	await _fresh()
	# The settings page fits 320x360 whole; at 320x280 it scrolls.
	root.size = Vector2i(320, 280)
	await process_frame
	await process_frame
	var toolbar = _world._toolbar
	toolbar.activate(Action.WORLD)
	await process_frame
	await process_frame
	var panel: PanelContainer = toolbar._group_panels[Action.WORLD]
	var scroll: ScrollContainer = toolbar._settings_scroll
	var reach: float = scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page
	_check(toolbar.group_menu_open(Action.WORLD) and reach > 40, "On a 320 by 280 window the world menu holds more than fits and scrolls")
	var camera: Vector2 = _world._camera.position
	var start := Vector2(panel.get_global_rect().get_center().x, panel.get_global_rect().end.y - 30)
	_panel_touch(0, true, start)
	for step in 6: _panel_drag(0, start + Vector2(0, -20.0 * (step + 1)))
	_panel_touch(0, false, start + Vector2(0, -120))
	_check(scroll.scroll_vertical > 0 and toolbar.group_menu_open(Action.WORLD) and _world._camera.position == camera, "A finger drag over the world menu scrolls its sections, and the world stays where it was")
	# Dragging to the end reveals the padlock row; tapping it opens the
	# parents subpage, and a tap there still opens the parental Zvuk panel.
	var to_end := start + Vector2(0, -200)
	for swipe in 4:
		_panel_touch(0, true, start)
		for step in 12: _panel_drag(0, start + Vector2(0, -20.0 * (step + 1)))
		_panel_touch(0, false, to_end)
	_check(absf(scroll.scroll_vertical - reach) < 2.0, "The menu scroll stops at the end of its sections")
	await process_frame  # The container moves the buttons in its next layout.
	var parents_center: Vector2 = toolbar._buttons[Action.PARENTS_MENU].get_global_rect().get_center()
	_panel_touch(0, true, parents_center)
	_panel_touch(0, false, parents_center)
	await process_frame
	_check(toolbar.parents_page_open(), "After scrolling, a tap on the padlock row opens the parents subpage")
	var audio_center := Support.button_center(_world, Action.AUDIO)
	_panel_touch(0, true, audio_center)
	_panel_touch(0, false, audio_center)
	_check(_world._audio_panel.opened, "On the subpage, a tap on Zvuk still opens the panel")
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
		# At 320 px seven 48 px buttons plus the narrowest proportional
		# gaps (3/6) still exceed the width (7*48=336 > 308), so the top
		# row shrinks to 40 px buttons there only; from ~396 px up the
		# buttons are the usual 48 px again (see Toolbar._layout).
		var min_target: float = (40.0 if size.x <= 320 else 48.0) * toolbar._ui_scale
		_check(widget.opened and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(widget.get_global_rect())
			and rect.size.x >= min_target and not rect.intersects(toolbar._reset.get_global_rect())
			and not rect.intersects(toolbar._new_world.get_global_rect())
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
	_world.set_simulation_paused(false)
	_control_tap(Action.MUSIC)
	await create_timer(5.15).timeout
	_check(not widget.opened and not widget.is_visible_in_tree(), "Real five-second inactivity timer hides music panel")


## Parental panel Zvuk: opened from Pro rodiče, changes go to the same model and the bus levels.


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
	# Zvuky jízdy: its own row between the game sounds and the playlists.
	var rows: Array = panel.target_names().map(func(name): return panel.target_rect(name))
	var apart := true
	for i in rows.size():
		for j in range(i + 1, rows.size()): apart = apart and not rows[i].intersects(rows[j])
	var drive_row: Rect2 = panel.target_rect("drive_sounds_toggle")
	_check(apart and drive_row.position.y > panel.target_rect("sfx_slider").end.y and drive_row.end.y < panel.target_rect("playlist_auto").position.y
		and drive_row.size == panel.target_rect("music_toggle").size and panel._body_rect.encloses(panel.target_rect("credits")),
		"Zvuky jízdy sits below Herní zvuky, sized like the Hudba switch, without overlap or scrolling on a large window")
	var requested: Array = []
	var record := func(value): requested.append(value)
	panel.drive_sounds_requested.connect(record)
	var sfx_before := AudioServer.get_bus_volume_db(sfx_bus)
	_panel_touch(0, true, drive_row.get_center())
	_panel_touch(0, false, drive_row.get_center())
	_check(requested == [false] and not _world._audio.values.drive_sounds_enabled and sound.enabled and is_equal_approx(AudioServer.get_bus_volume_db(sfx_bus), sfx_before),
		"A tap turns only the driving sounds off, leaving music and the SFX bus alone")
	panel.press("close")
	_world._open_audio_settings()
	_check(not panel._drive_sounds, "The reopened panel still shows the driving sounds off")
	panel.press("drive_sounds_toggle")
	_check(requested == [false, true] and _world._audio.values.drive_sounds_enabled, "The next press turns the driving sounds back on")
	panel.drive_sounds_requested.disconnect(record)
	# Zvuky okolí: the same row right below, on its own.
	var ambient_row: Rect2 = panel.target_rect("ambient_sounds_toggle")
	_check(ambient_row.size == drive_row.size and ambient_row.position.x == drive_row.position.x and ambient_row.position.y > drive_row.end.y and ambient_row.end.y < panel.target_rect("playlist_auto").position.y, "Zvuky okolí sits right below Zvuky jízdy, in the same style")
	_panel_touch(0, true, ambient_row.get_center())
	_panel_touch(0, false, ambient_row.get_center())
	_check(not _world._audio.values.ambient_sounds_enabled and _world._audio.values.drive_sounds_enabled and sound.enabled and is_equal_approx(AudioServer.get_bus_volume_db(sfx_bus), sfx_before), "A tap turns only the sounds of the landscape off")
	panel.press("close")
	_world._open_audio_settings()
	_check(not panel._ambient_sounds and panel._drive_sounds, "The reopened panel still shows them off")
	panel.press("ambient_sounds_toggle")
	_check(_world._audio.values.ambient_sounds_enabled, "The next press turns them back on")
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
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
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


## A stem from the west with one real switch at x=800 (offset 600) and a
## branch bending up (mirror=false, a left turn heading east) or down
## (mirror=true, a right turn), and one train parked at the stem start.
## The train's process is off; scenarios step it by hand.
func _train_way_world(mirror: bool) -> Dictionary:
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	var stem = _world._tracks[0]
	_tool(Action.TRACK)
	if mirror:
		_stroke([Vector2(800, 430), Vector2(950, 560), Vector2(1150, 660)])
	else:
		_stroke([Vector2(800, 430), Vector2(950, 300), Vector2(1150, 200)])
	var branch = _world._tracks[1]
	var junction = _world._switches[0]
	_tool(Action.TRAIN)
	_stroke([Vector2(330, 430)])
	var train = _world._trains[0]
	train.set_process(false)
	Support.settle_animations(self)
	_tool(Action.TRACK)
	return {"stem": stem, "branch": branch, "junction": junction, "train": train}


## Parks the train at the stem start (head offset 192, well before
## the switch) and sets the switch scenario state directly.
func _train_way_reset(parts: Dictionary, selected: int, last_taken: int, by_hand: bool, auto := true) -> void:
	var train = parts.train
	var junction = parts.junction
	train.set_process(false)
	train.auto_drive = auto
	train.speed_scale = 1.0
	train._route_choices.clear()
	if train.track != parts.stem:
		train.rebind_track(parts.stem, 192.0, false)
	else:
		train.park_at(192.0)
	train._dir = 1.0
	train._speed = 0.0
	train._switch_clock = 0.0
	junction.selected = selected
	junction.last_taken = last_taken
	junction.by_hand = by_hand
	junction._process(1.0)


func _drive_until(train, frames: int, condition: Callable) -> bool:
	for i in frames:
		train._process(1.0 / 60.0)
		if condition.call(): return true
	return condition.call()


## The branch a train took, or 0 while it is still on the stem.
func _took_branch(parts: Dictionary) -> int:
	var train = parts.train
	if train.track == parts.branch: return 2
	return 1 if train._head > float(parts.junction.ports[0].offset) else 0


func _train_switch_choices() -> void:
	# Alternation over several passages of one self-driving train: the
	# first passage (unknown memory) goes where the switch points, the
	# next flips to the branch, the one after back to straight.
	var parts: Dictionary = await _train_way_world(false)
	var train = parts.train
	var junction = parts.junction
	var branch = parts.branch
	_train_way_reset(parts, 1, 0, false, true)
	train.honk()
	var first: bool = _drive_until(train, 1800, func(): return _took_branch(parts) != 0)
	_check(first and _took_branch(parts) == 1 and junction.last_taken == 1 and not junction.by_hand, "First stem passage keeps the setting and records it (took %d, last %d)" % [_took_branch(parts), junction.last_taken])
	var second: bool = _drive_until(train, 9000, func(): return train.track == branch)
	_check(second and junction.selected == 2 and junction.last_taken == 2, "Second stem passage flips to the branch by itself (selected %d)" % junction.selected)
	var third: bool = _drive_until(train, 9000, func(): return train.track == parts.stem and train._head > 650.0)
	_check(third and junction.selected == 1 and junction.last_taken == 1, "Third stem passage flips back to straight (selected %d)" % junction.selected)

	# The child's setting wins for the nearest train, then alternation
	# resumes: by_hand blocks the flip, the passage it forces clears
	# by_hand, and the next passage alternates again.
	_train_way_reset(parts, 1, 1, true, true)
	train.honk()
	var held: bool = _drive_until(train, 1800, func(): return _took_branch(parts) != 0)
	_check(held and _took_branch(parts) == 1 and junction.selected == 1 and junction.last_taken == 1 and not junction.by_hand, "Child-set straight wins over the alternation (took %d)" % _took_branch(parts))
	train._route_choices.clear()
	train.park_at(192.0)
	train._dir = 1.0
	train._speed = 0.0
	train._switch_clock = 0.0
	train.honk()
	var resumed: bool = _drive_until(train, 1800, func(): return _took_branch(parts) != 0)
	_check(resumed and _took_branch(parts) == 2 and junction.last_taken == 2, "Alternation resumes after the child's passage (took %d)" % _took_branch(parts))

	# A train without auto_drive never flips; a hand-stopped train does
	# not flip either, but its automatic timed wait does.
	_train_way_reset(parts, 1, 1, false, false)
	train.honk()
	var manual: bool = _drive_until(train, 1800, func(): return _took_branch(parts) != 0)
	_check(manual and _took_branch(parts) == 1 and junction.selected == 1, "Train without auto_drive never flips the switch (took %d)" % _took_branch(parts))
	_train_way_reset(parts, 1, 1, false, true)
	train.honk()
	train.set_stopped(true)
	for i in 120: train._process(1.0 / 60.0)
	_check(train.stopped and junction.selected == 1, "Hand-stopped auto train does not flip the switch")
	train._end_waiting = true
	train._departure_remaining = 10.0
	train._switch_clock = 0.0
	for i in 30: train._process(1.0 / 60.0)
	_check(junction.selected == 2 and not junction.by_hand, "Timed-waiting auto train flips without a child setting (selected %d)" % junction.selected)

	# Occupied switch: a second train standing at the junction locks it,
	# so the approaching auto train leaves the setting alone.
	_train_way_reset(parts, 1, 1, false, true)
	_tool(Action.TRAIN)
	_stroke([Vector2(1150, 200)])
	_tool(Action.TRACK)
	var blocker = _world._trains[-1]
	blocker.set_process(false)
	blocker.rebind_track(parts.stem, 600.0, false)
	train.honk()
	for i in 60: train._process(1.0 / 60.0)
	_check(junction.selected == 1 and _world._network.locked(junction), "Occupied switch is not flipped by the approaching train")
	blocker.set_stopped(true)
	_world._trains.erase(blocker)
	blocker.queue_free()

	# Wagons first: the distance is measured from the leading wagon, so
	# the flip still happens in time and the branch is taken.
	_train_way_reset(parts, 1, 1, false, true)
	train.restore_parked(0.0, -1.0, 1.0, Main.Train.CAR_SPACING)
	train._switch_clock = 0.0
	var lead_distance: float = _world._network.switch_ahead(train, 600.0).get("distance", -1.0)
	var lead_expected: float = float(junction.ports[0].offset) - train.car_span()
	_check(absf(lead_distance - lead_expected) < 2.0, "Wagons-first distance is measured from the leading wagon (got %.1f, want %.1f)" % [lead_distance, lead_expected])
	train.honk()
	var wagons_first: bool = _drive_until(train, 1800, func(): return train.track == branch)
	_check(wagons_first and junction.selected == 2 and junction.last_taken == 2, "Wagons-first train flips and takes the branch")

	# Entering from a branch is not a stem passage: no flip, no memory.
	_train_way_reset(parts, 1, 2, true, true)
	train.rebind_track(branch, 350.0, false)
	train.turn_around()
	train.honk()
	var from_branch: bool = _drive_until(train, 1800, func(): return train.track == parts.stem and train._head < 550.0)
	_check(from_branch and junction.selected == 1 and junction.last_taken == 2 and junction.by_hand, "Branch entry passes to the stem without flipping or recording (last %d)" % junction.last_taken)

	# A plain joint (two ports) between the train and the switch is
	# passed through: the query still finds the stem switch behind it.
	parts = await _train_way_world(false)
	train = parts.train
	junction = parts.junction
	branch = parts.branch
	var joint = preload("res://scripts/rail_junction.gd").new()
	joint.position = Vector2(500, 430)
	joint.ports = [
		{"track": parts.stem, "offset": 300.0, "direction": -1.0, "tangent": Vector2.LEFT, "origin": parts.stem},
		{"track": parts.stem, "offset": 300.0, "direction": 1.0, "tangent": Vector2.RIGHT, "origin": parts.stem}]
	_world.add_child(joint)
	_world._switches.append(joint)
	_world._network.refresh()
	_train_way_reset(parts, 1, 1, false, true)
	var joint_distance: float = _world._network.switch_ahead(train, 600.0).get("distance", -1.0)
	train.honk()
	var joint_passed: bool = _drive_until(train, 1800, func(): return train.track == branch)
	_check(joint_passed and absf(joint_distance - (float(junction.ports[0].offset) - 192.0)) < 2.0 and junction.selected == 2, "Plain joint is passed and the switch behind it flips (distance %.1f)" % joint_distance)
	_world._switches.erase(joint)
	joint.queue_free()
	_world._network.refresh()

	# Two trains in a row: only the nearer one flips the switch (and is
	# offered the arrows); the farther leaves it alone.
	parts = await _train_way_world(false)
	train = parts.train
	junction = parts.junction
	branch = parts.branch
	_tool(Action.TRAIN)
	_stroke([Vector2(1150, 200)])
	_tool(Action.TRACK)
	var near_train = _world._trains[-1]
	near_train.set_process(false)
	_train_way_reset(parts, 1, 1, false, true)
	train.park_at(192.0)
	near_train.auto_drive = true
	near_train._route_choices.clear()
	# Parked by hand onto the stem, 300 ahead of the far train's head:
	# the two formations overlap on paper, but trains do not react to
	# each other and only their distances to the switch matter here.
	near_train.rebind_track(parts.stem, 280.0, false)
	near_train._dir = 1.0
	near_train._switch_clock = 0.0
	train._switch_clock = 0.0
	_check(_world.vehicle_way(train.cars[0].get_instance_id()).is_empty() and not _world.vehicle_way(near_train.cars[0].get_instance_id()).is_empty(), "Only the nearer train is offered the switch arrows")
	train.honk()
	near_train.honk()
	for i in 30:
		near_train._process(1.0 / 60.0)
		train._process(1.0 / 60.0)
	_check(junction.selected == 2, "Near train flips once; the far train does not flip it back (selected %d)" % junction.selected)

	# A road crossing right behind the switch on the branch: the
	# automatic flip happens while the switch is still far ahead, so
	# the gates see the train coming on the branch in time.
	parts = await _train_way_world(false)
	train = parts.train
	junction = parts.junction
	branch = parts.branch
	var branch_route: PackedVector2Array = junction._route(junction.ports[2], 140.0)
	var crossing_point: Vector2 = junction.to_global(branch_route[-1])
	var branch_dir: Vector2 = (branch_route[-1] - branch_route[-4]).normalized()
	var road_dir: Vector2 = branch_dir.orthogonal()
	_world._roads.replace([PackedVector2Array([crossing_point - road_dir * 140.0, crossing_point + road_dir * 140.0])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	var crossing = null
	for node in _world._roads._crossing_nodes:
		if node.attached_track == branch: crossing = node
	_train_way_reset(parts, 1, 1, false, true)
	train.honk()
	var flip_distance := -1.0
	var gates_closed_ahead := false
	var reached_branch := false
	for i in 3600:
		var before_selected: int = junction.selected
		train._process(1.0 / 60.0)
		if crossing != null: crossing._process(1.0 / 60.0)
		if before_selected == 1 and junction.selected == 2 and flip_distance < 0.0:
			# The train head has not crossed yet, so the switch
			# distance at the flip is this far ahead of it.
			flip_distance = float(junction.ports[0].offset) - train._head
		if train.track == branch:
			reached_branch = true
			if crossing != null and crossing.barrier > 0.8 and train._head < crossing.dock_offset - 20.0:
				gates_closed_ahead = true
		if reached_branch and crossing != null and train._head > crossing.dock_offset + 120.0: break
		if reached_branch and crossing == null: break
	_check(crossing != null and flip_distance >= 260.0 and gates_closed_ahead, "Automatic flip ahead of the branch crossing closes its gates in time (flip at %.0f, barrier %.2f)" % [flip_distance, crossing.barrier if crossing != null else -1.0])

	# Undo/Redo and save/load after automatic flips: the flip itself is
	# no Undo step, a manual toggle after it undoes and redoes cleanly
	# on the automatic route, and the save format gains no new field.
	parts = await _train_way_world(false)
	train = parts.train
	junction = parts.junction
	branch = parts.branch
	_train_way_reset(parts, 1, 1, false, true)
	var history_before: int = _world._history.size()
	train.honk()
	var flipped: bool = _drive_until(train, 600, func(): return junction.selected == 2)
	_check(flipped and _world._history.size() == history_before, "Automatic flip makes no Undo step")
	var took_branch: bool = _drive_until(train, 1800, func(): return train.track == branch and train._head > 340.0)
	var saved := Main.WorldStore.capture(_world)
	_check(took_branch and junction.last_taken == 2 and Main.WorldStore.validate(saved) and int(saved.get("version", -1)) == Main.WorldStore.VERSION, "World saves after automatic flips with the same format version")
	_check(not (saved.switches[0] as Dictionary).has("last_taken") and not (saved.switches[0] as Dictionary).has("by_hand"), "No alternation memory is saved in the switch record")
	await _fresh()
	Main.WorldStore.restore(_world, saved)
	train = _world._trains[0]
	train.set_process(false)
	junction = _world._switches[0]
	_check(junction.selected == 2 and junction.last_taken == 0 and not junction.by_hand, "Reload restores the route with fresh alternation memory")
	_check(_world.request_switch_toggle(junction.get_instance_id()) and junction.selected == 1 and junction.by_hand, "Manual toggle after reload sets by hand")
	_world._undo_last_track()
	_check(junction.selected == 2 and train.track.get_instance_id() == _world._switches[0].ports[2].track.get_instance_id(), "Undo returns to the automatic route without moving the train onto the other one")
	_world._redo_last_action()
	_check(junction.selected == 1, "Redo reapplies the manual toggle")

	# The arrow offer for a train, in both mirror images: exits left to
	# right by angle, the branch up is left (negative) heading east and
	# the branch down is right (positive). A tap sets the switch by
	# hand; confirming the glowing route makes no Undo step.
	for mirror in [false, true]:
		parts = await _train_way_world(mirror)
		train = parts.train
		junction = parts.junction
		_train_way_reset(parts, 1, 0, false, false)
		var loco_id: int = train.cars[0].get_instance_id()
		var offer: Dictionary = _world.vehicle_way(loco_id)
		var exits: Array = offer.get("exits", [])
		var angles_ok: bool = exits.size() == 2 and float(exits[0]["angle"]) <= float(exits[1]["angle"])
		var straight_angle := 99.0
		var branch_angle := 99.0
		for entry in exits:
			if int(entry["exit"]) == 1: straight_angle = float(entry["angle"])
			if int(entry["exit"]) == 2: branch_angle = float(entry["angle"])
		var side_ok: bool = absf(straight_angle) < 0.35 and (branch_angle < -0.15 if not mirror else branch_angle > 0.15)
		_check(not offer.is_empty() and int(offer.get("node", -1)) == junction.get_instance_id() and int(offer.get("from", -1)) == 0 and angles_ok and side_ok and int(offer.get("intended", -1)) == 1 and int(offer.get("chosen", -2)) == -1 and absf(float(offer.get("seconds", 0.0)) - float(offer.get("distance", 0.0)) / 150.0) < 0.01, "Train offer lists straight and the %s branch left to right (exits %s)" % ["right" if mirror else "left", str(exits)])
		var history_at_offer: int = _world._history.size()
		var node_id: int = junction.get_instance_id()
		_check(_world.request_vehicle_way(loco_id, node_id, 0, 1) and junction.selected == 1 and junction.by_hand and _world._history.size() == history_at_offer, "Tapping the glowing straight arrow only notes the child's setting")
		_check(_world.request_vehicle_way(loco_id, node_id, 0, 2) and junction.selected == 2 and junction.by_hand and _world._history.size() == history_at_offer + 1, "Tapping the branch arrow flips the switch with an Undo step")
		var chosen_offer: Dictionary = _world.vehicle_way(loco_id)
		_check(int(chosen_offer.get("chosen", -1)) == 2 and int(chosen_offer.get("intended", -1)) == 2, "After the tap the branch is chosen and intended")
		_check(not _world.request_vehicle_way(loco_id, node_id, 1, 1) and not _world.request_vehicle_way(loco_id, node_id + 1, 0, 1), "Stale approach or junction choices are refused")
		# The child's branch now wins over the alternation (which would
		# want straight after a branch passage) until the passage.
		junction.last_taken = 2
		var held_offer: Dictionary = _world.vehicle_way(loco_id)
		_check(int(held_offer.get("intended", -1)) == 2 and int(held_offer.get("chosen", -1)) == 2, "By-hand branch stays intended against the alternation")
		# Locked: parked at the switch, a car stands within 80 units.
		train.park_at(560.0)
		var locked_offer: Dictionary = _world.vehicle_way(loco_id)
		_check(not locked_offer.is_empty() and bool(locked_offer.get("locked", false)) and not _world.request_vehicle_way(loco_id, node_id, 0, 1) and junction.selected == 2, "Locked switch offers but refuses the choice")
		train.park_at(192.0)
		# Reversing the train refreshes the offer onto the other side:
		# turned round at the stem start it now looks west, away from
		# the switch, so nothing is offered until it turns back.
		train.turn_around()
		_check(_world.vehicle_way(loco_id).is_empty(), "After turning round no switch ahead is offered")
		train.turn_around()
		_check(not _world.vehicle_way(loco_id).is_empty(), "Turning back brings the offer back")


## Per-frame formation guard for the wagons-first tests: every vehicle
## must stay about one spacing from its neighbour and must never
## teleport (a route jump at the points shows up as a teleport).
func _formation_guard(train) -> Dictionary:
	var previous: Array = []
	for car in train.cars: previous.append(car.global_position)
	return {"previous": previous, "teleports": 0, "spacing_bad": 0}


func _guard_step(train, guard: Dictionary) -> void:
	var previous: Array = guard.previous
	for i in train.cars.size():
		var at: Vector2 = train.cars[i].global_position
		if not previous.is_empty() and at.distance_to(previous[i]) > 12.0:
			guard.teleports = int(guard.teleports) + 1
		if i > 0:
			var spacing: float = at.distance_to(train.cars[i - 1].global_position)
			if spacing < 48.0 or spacing > 80.0:
				guard.spacing_bad = int(guard.spacing_bad) + 1
		if i < previous.size(): previous[i] = at
	guard.previous = previous


## Round-2 fixes: the leading vehicle's entry decides a wagons-first
## passage for the whole formation; Undo keeps switches it did not
## toggle; alternation works on short stems unless a crossing behind
## the points would be reached too late.
func _train_switch_round2() -> void:
	# Wagons-first shuttle over both routes, route memory never cleared
	# by the test: alternation flips the switch before each stem entry,
	# and the formation must follow that one decision without a jump.
	var parts: Dictionary = await _train_way_world(false)
	var train = parts.train
	var junction = parts.junction
	var branch = parts.branch
	_train_way_reset(parts, 1, 1, false, true)
	train.restore_parked(0.0, -1.0, 1.0, Main.Train.CAR_SPACING)
	train._switch_clock = 0.0
	train.honk()
	var guard := _formation_guard(train)
	var stem_passages := 0
	var frames := 0
	while stem_passages < 2 and frames < 14000:
		train._process(1.0 / 60.0)
		junction._process(1.0 / 60.0)
		_guard_step(train, guard)
		frames += 1
		if int(junction.last_taken) == 2 and stem_passages == 0 and train.track == branch:
			stem_passages = 1
		elif stem_passages == 1 and int(junction.last_taken) == 1 and train.track == parts.stem and train._head > float(junction.ports[0].offset) + 60.0:
			stem_passages = 2
	_check(stem_passages == 2 and int(guard.teleports) == 0 and int(guard.spacing_bad) == 0, "Wagons-first shuttle took both routes with one decision per passage (passages %d, teleports %d, spacing breaks %d)" % [stem_passages, int(guard.teleports), int(guard.spacing_bad)])

	# Turning back while only the wagons have passed: the leading entry
	# already recorded the passage, and the way back is continuous.
	_train_way_reset(parts, 2, 0, false, false)
	train.restore_parked(0.0, -1.0, 1.0, Main.Train.CAR_SPACING)
	train._route_choices[junction] = {0: 1, 1: 0}
	train._switch_clock = 0.0
	train.honk()
	guard = _formation_guard(train)
	var entered := false
	for i in 1500:
		train._process(1.0 / 60.0)
		_guard_step(train, guard)
		var lead: Dictionary = train.car_locations()[train.cars.size() - 1]
		if lead.track == branch or (lead.track == parts.stem and float(lead.offset) > float(junction.ports[0].offset)):
			entered = true
			break
	var took_branch_entry: bool = train.car_locations()[train.cars.size() - 1].track == branch
	train.turn_around()
	train.honk()
	var back := false
	for i in 2500:
		train._process(1.0 / 60.0)
		_guard_step(train, guard)
		if train.track == parts.stem and train._head < float(junction.ports[0].offset) - 260.0:
			back = true
			break
	_check(entered and took_branch_entry and int(junction.last_taken) == 2 and back and int(guard.teleports) == 0 and int(guard.spacing_bad) == 0, "Wagons-first turn-back records the entry and returns without a jump (entered %s, last %d, back %s, teleports %d)" % [str(entered), int(junction.last_taken), str(back), int(guard.teleports)])

	# Undo of an unrelated edit (a tap that honks the train) keeps an
	# automatic flip that landed after the edit: the tap goes, the
	# flip stays.
	parts = await _train_way_world(false)
	train = parts.train
	junction = parts.junction
	_train_way_reset(parts, 1, 1, false, true)
	_tool(Action.HAND)
	Support.settle_animations(self)
	var loco_point: Vector2 = _screen(train.cars[0].global_position)
	_mouse(true, loco_point)
	await process_frame
	await process_frame
	_mouse(false, loco_point)
	await process_frame
	await process_frame
	Support.settle_animations(self)
	var flipped_after: bool = _drive_until(train, 900, func(): return junction.selected == 2)
	_world._undo_last_track()
	_check(flipped_after and junction.selected == 2, "Undo of an unrelated edit keeps the later automatic flip (selected %d)" % junction.selected)

	# A switch tap held while the automatic flip lands: the tap's
	# before-state is taken directly before its toggle, so Undo of
	# the tap returns to the flipped route, not the pre-flip one.
	parts = await _train_way_world(false)
	train = parts.train
	junction = parts.junction
	_train_way_reset(parts, 1, 1, false, true)
	_tool(Action.HAND)
	Support.settle_animations(self)
	var switch_point: Vector2 = _screen(junction.position)
	_mouse(true, switch_point)
	await process_frame
	await process_frame
	train.honk()
	var flipped_during: bool = _drive_until(train, 900, func(): return junction.selected == 2)
	_mouse(false, switch_point)
	await process_frame
	await process_frame
	await process_frame
	Support.settle_animations(self)
	var toggled_back: bool = junction.selected == 1
	_world._undo_last_track()
	_check(flipped_during and toggled_back and junction.selected == 2, "Tap held over a flip undoes to the flipped route (selected %d)" % junction.selected)

	# Undo/Redo of a manual toggle still works, but never turns a
	# switch that is locked right now.
	parts = await _train_way_world(false)
	train = parts.train
	junction = parts.junction
	branch = parts.branch
	_tool(Action.TRAIN)
	_stroke([Vector2(1150, 200)])
	_tool(Action.TRACK)
	var blocker = _world._trains[-1]
	blocker.set_process(false)
	blocker.rebind_track(branch, 350.0, false)
	_train_way_reset(parts, 1, 1, false, false)
	_check(_world.request_switch_toggle(junction.get_instance_id()) and junction.selected == 2, "Manual toggle sets the branch")
	blocker.rebind_track(parts.stem, 600.0, false)
	_check(_world._network.locked(junction), "Blocker stands on the switch")
	_world._undo_last_track()
	_check(junction.selected == 2, "Undo does not turn a locked switch (selected %d)" % junction.selected)
	blocker.rebind_track(branch, 350.0, false)
	_world._redo_last_action()
	_check(junction.selected == 2, "Redo of the toggle keeps the branch (selected %d)" % junction.selected)
	_world._undo_last_track()
	_check(junction.selected == 1, "Undo of the toggle still works once unlocked (selected %d)" % junction.selected)
	_world._redo_last_action()
	_check(junction.selected == 2, "Redo reapplies the toggle once unlocked")

	# Short stem without any road: the switch is always closer than the
	# old 280 guard, yet the alternation still happens.
	await _fresh()
	_stroke([Vector2(500, 430), Vector2(1150, 430)])
	_tool(Action.TRACK)
	_stroke([Vector2(800, 430), Vector2(950, 300), Vector2(1150, 200)])
	parts = {"stem": _world._tracks[0], "branch": _world._tracks[1], "junction": _world._switches[0]}
	_tool(Action.TRAIN)
	_stroke([Vector2(560, 430)])
	_tool(Action.TRACK)
	parts.train = _world._trains[0]
	parts.train.set_process(false)
	Support.settle_animations(self)
	train = parts.train
	junction = parts.junction
	branch = parts.branch
	_train_way_reset(parts, 1, 1, false, true)
	var short_distance: float = _world._network.switch_ahead(train, 600.0).get("distance", -1.0)
	train.honk()
	var short_took: bool = _drive_until(train, 1200, func(): return train.track == branch)
	_check(short_distance < 280.0 and short_took and junction.selected == 2 and junction.last_taken == 2, "Short-stem shuttle alternates without a road (switch %.0f ahead)" % short_distance)

	# The same short stem with a crossing right behind the points: no
	# late flip onto the branch, and the gates stay correctly open for
	# the straight run.
	await _fresh()
	_stroke([Vector2(500, 430), Vector2(1150, 430)])
	_tool(Action.TRACK)
	_stroke([Vector2(800, 430), Vector2(950, 300), Vector2(1150, 200)])
	parts = {"stem": _world._tracks[0], "branch": _world._tracks[1], "junction": _world._switches[0]}
	_tool(Action.TRAIN)
	_stroke([Vector2(560, 430)])
	_tool(Action.TRACK)
	parts.train = _world._trains[0]
	parts.train.set_process(false)
	Support.settle_animations(self)
	train = parts.train
	junction = parts.junction
	branch = parts.branch
	var short_route: PackedVector2Array = junction._route(junction.ports[2], 140.0)
	var short_point: Vector2 = junction.to_global(short_route[-1])
	var short_dir: Vector2 = (short_route[-1] - short_route[-4]).normalized().orthogonal()
	_world._roads.replace([PackedVector2Array([short_point - short_dir * 140.0, short_point + short_dir * 140.0])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	var short_crossing = null
	for node in _world._roads._crossing_nodes:
		if node.attached_track == branch: short_crossing = node
	_train_way_reset(parts, 1, 1, false, true)
	train.honk()
	var straight_done := false
	for i in 1500:
		train._process(1.0 / 60.0)
		if short_crossing != null: short_crossing._process(1.0 / 60.0)
		if train.track == parts.stem and train._head > float(junction.ports[0].offset) + 120.0:
			straight_done = true
			break
	_check(short_crossing != null and straight_done and junction.selected == 1 and short_crossing.barrier < 0.5, "Crossing behind the points blocks the late flip and stays open (selected %d, barrier %.2f)" % [junction.selected, short_crossing.barrier if short_crossing != null else -1.0])

	# The normal early flip with a real car waiting at the crossing:
	# the flip lands while the switch is still far ahead, the gates
	# close, and the car never crosses the rails under the train.
	parts = await _train_way_world(false)
	train = parts.train
	junction = parts.junction
	branch = parts.branch
	var car_route: PackedVector2Array = junction._route(junction.ports[2], 140.0)
	var car_point: Vector2 = junction.to_global(car_route[-1])
	var car_dir: Vector2 = (car_route[-1] - car_route[-4]).normalized().orthogonal()
	_world._roads.replace([PackedVector2Array([car_point - car_dir * 260.0, car_point + car_dir * 260.0])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	var car_record: Dictionary = {}
	var car_crossing = null
	for record in _world._roads.rail_crossings:
		if record.track == branch and car_record.is_empty():
			car_record = record
			car_crossing = record.feature
	var road_at: float = float(car_record.get("roads", [{}])[0].get("offset", -1.0))
	_train_way_reset(parts, 1, 1, false, true)
	train.honk()
	var waiting_car = null
	var car_flip_distance := -1.0
	var car_gates_closed := false
	var car_cleared := false
	var car_min_body := 99999.0
	for i in 3600:
		var before_selected: int = junction.selected
		train._process(1.0 / 60.0)
		if car_crossing != null: car_crossing._process(1.0 / 60.0)
		_world._traffic._process(1.0 / 60.0)
		if waiting_car != null:
			for train_car in train.cars:
				car_min_body = minf(car_min_body, waiting_car.global_position.distance_to(train_car.global_position))
		if i == 210 and road_at > 0.0:
			# A car already waiting at the crossing line, released as
			# the gates finish closing: it must hold there, not drive
			# onto the rails in front of the train.
			waiting_car = preload("res://scripts/road_car.gd").new()
			waiting_car.kind = "car"
			waiting_car.color = Color("4e7fd6")
			waiting_car.world = _world
			waiting_car.road = 0
			waiting_car.offset = road_at - 45.0
			waiting_car.direction = 1
			waiting_car.stopped = true
			_world.add_child(waiting_car)
			_world._cars.append(waiting_car)
			_world._traffic.adopt_network()
		if i == 240 and waiting_car != null:
			waiting_car.stopped = false
		if before_selected == 1 and junction.selected == 2 and car_flip_distance < 0.0:
			car_flip_distance = float(junction.ports[0].offset) - train._head
		if train.track == branch and car_crossing != null and car_crossing.barrier > 0.8 and train._head < car_crossing.dock_offset - 20.0:
			car_gates_closed = true
		if train.track == branch and car_crossing != null and train._head > car_crossing.dock_offset + 150.0:
			car_cleared = true
			break
	_check(car_crossing != null and road_at > 0.0 and car_flip_distance >= 275.0 and car_gates_closed and car_cleared and waiting_car != null and car_min_body > 30.0, "Early flip with a waiting car at the crossing: gates close in time, bodies never overlap (flip at %.0f, min body distance %.0f)" % [car_flip_distance, car_min_body])


## Route memory over turning back, saving and loading, long frames and
## Undo; queries never change it. Regression first: points straight, loco-first from the branch onto
## a short stem, reversal at the stem end while the wagons are still
## on the branch — they must stay on the branch, never jump straight.
func _train_switch_round3() -> void:
	await _fresh()
	_stroke([Vector2(650, 430), Vector2(1150, 430)])
	_tool(Action.TRACK)
	_stroke([Vector2(800, 430), Vector2(950, 300), Vector2(1150, 200)])
	var short_stem = _world._tracks[0]
	var short_branch = _world._tracks[1]
	var short_junction = _world._switches[0]
	short_junction.selected = 1
	var shuttle := Main.Train.new()
	shuttle.network = _world._network
	shuttle.setup(short_branch, Color.RED, 3)
	_world._train_layer.add_child(shuttle)
	_world._trains.append(shuttle)
	shuttle.set_process(false)
	shuttle.restore_parked(240.0, -1.0, -1.0, Main.Train.CAR_SPACING)
	shuttle.auto_drive = true
	shuttle._switch_clock = 0.0
	shuttle.honk()
	var guard := _formation_guard(shuttle)
	var turned := false
	var back_on_branch := false
	for i in 7000:
		shuttle._process(1.0 / 60.0)
		_guard_step(shuttle, guard)
		if shuttle._end_waiting: turned = true
		if turned and shuttle.track == short_branch:
			back_on_branch = true
			break
	_check(back_on_branch and int(guard.teleports) == 0 and int(guard.spacing_bad) == 0 and short_junction.selected == 1 and int(short_junction.last_taken) == 0, "Branch wagons survive the short-stem reversal (teleports %d, spacing breaks %d, selected %d, last %d)" % [int(guard.teleports), int(guard.spacing_bad), short_junction.selected, int(short_junction.last_taken)])

	# The same formation saved mid-passage, loaded, and driven on: the
	# loaded route memory keeps the wagons on the branch, and pure
	# queries (placement, arrows, switch query) change nothing.
	await _fresh()
	_stroke([Vector2(650, 430), Vector2(1150, 430)])
	_tool(Action.TRACK)
	_stroke([Vector2(800, 430), Vector2(950, 300), Vector2(1150, 200)])
	short_stem = _world._tracks[0]
	short_branch = _world._tracks[1]
	short_junction = _world._switches[0]
	short_junction.selected = 1
	shuttle = Main.Train.new()
	shuttle.network = _world._network
	shuttle.setup(short_branch, Color.RED, 3)
	_world._train_layer.add_child(shuttle)
	_world._trains.append(shuttle)
	shuttle.set_process(false)
	shuttle.restore_parked(240.0, -1.0, -1.0, Main.Train.CAR_SPACING)
	shuttle.auto_drive = true
	shuttle.honk()
	var mid_passage := false
	for i in 3000:
		shuttle._process(1.0 / 60.0)
		if shuttle.track == short_stem and shuttle._head < float(short_junction.ports[0].offset) - 20.0 and shuttle.car_locations()[shuttle.cars.size() - 1].track == short_branch:
			mid_passage = true
			break
	shuttle.set_stopped(true)
	var saved_mid := Main.WorldStore.capture(_world)
	await _fresh()
	Main.WorldStore.restore(_world, saved_mid)
	shuttle = _world._trains[0]
	shuttle.set_process(false)
	short_junction = _world._switches[0]
	short_branch = short_junction.ports[2].track
	var restored_on_branch: bool = shuttle.car_locations()[shuttle.cars.size() - 1].track == short_branch
	shuttle.turn_around()
	var choices_before: Dictionary = shuttle._route_choices.duplicate(true)
	var loco_before: int = shuttle.cars[0].get_instance_id()
	shuttle.car_locations()
	_world.vehicle_way(loco_before)
	_world._network.switch_ahead(shuttle, 600.0)
	var queries_pure: bool = shuttle._route_choices == choices_before and int(short_junction.last_taken) == 0
	shuttle.honk()
	guard = _formation_guard(shuttle)
	back_on_branch = false
	for i in 4000:
		shuttle._process(1.0 / 60.0)
		_guard_step(shuttle, guard)
		if shuttle.track == short_branch and shuttle._dir > 0.0:
			back_on_branch = true
			break
	_check(mid_passage and restored_on_branch and queries_pure and back_on_branch and int(guard.teleports) == 0 and int(guard.spacing_bad) == 0, "Saved branch formation loads and drives back onto the branch untouched (restored %s, queries pure %s, teleports %d)" % [str(restored_on_branch), str(queries_pure), int(guard.teleports)])

	# Exactly one passage record per stem entry, wagons first: pure
	# queries before the drive change neither the seeded stale memory
	# nor the junction; the entry records once, and a hand setting
	# made after the formation cleared the points survives.
	var parts3: Dictionary = await _train_way_world(false)
	var train3 = parts3.train
	var junction3 = parts3.junction
	_train_way_reset(parts3, 2, 0, true, false)
	train3.restore_parked(0.0, -1.0, 1.0, Main.Train.CAR_SPACING)
	train3._route_choices[junction3] = {0: 1, 1: 0}
	var seeded: Dictionary = train3._route_choices.duplicate(true)
	train3.car_locations()
	_world.vehicle_way(train3.cars[0].get_instance_id())
	_world._network.switch_ahead(train3, 600.0)
	_check(train3._route_choices == seeded and int(junction3.last_taken) == 0 and junction3.by_hand, "Pure queries change neither route memory nor junction state")
	train3.honk()
	var cleared := false
	for i in 3000:
		train3._process(1.0 / 60.0)
		if train3.track == parts3.branch and train3._head > float(junction3.ports[2].offset) + 80.0:
			cleared = true
			break
	_check(cleared and int(junction3.last_taken) == 2 and not junction3.by_hand, "Wagons-first entry records the branch passage once (cleared %s, last %d, by_hand %s, head %.0f)" % [str(cleared), int(junction3.last_taken), str(junction3.by_hand), train3._head])
	for i in 900:
		if not _world._network.locked(junction3): break
		train3._process(1.0 / 60.0)
	_check(_world.request_switch_toggle(junction3.get_instance_id()) and junction3.selected == 1 and junction3.by_hand, "Hand setting after the passage applies")
	for i in 120:
		train3._process(1.0 / 60.0)
	train3.car_locations()
	_world.vehicle_way(train3.cars[0].get_instance_id())
	_check(junction3.by_hand and int(junction3.last_taken) == 2 and junction3.selected == 1, "Hand setting survives later movement and queries (no second record)")

	# Long frame on a short exit: the leading wagon passes the points
	# and reaches the end of the short branch within one _process;
	# the passage is still settled before the end reversal.
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.TRACK)
	_stroke([Vector2(800, 430), Vector2(870, 365), Vector2(925, 320)])
	var long_stem = _world._tracks[0]
	var long_junction = _world._switches[0]
	long_junction.selected = 2
	long_junction.last_taken = 0
	long_junction.by_hand = true
	var long_train := Main.Train.new()
	long_train.network = _world._network
	long_train.setup(long_stem, Color.RED, 3)
	_world._train_layer.add_child(long_train)
	_world._trains.append(long_train)
	long_train.set_process(false)
	long_train.restore_parked(0.0, -1.0, 1.0, Main.Train.CAR_SPACING)
	long_train.auto_drive = true
	long_train.honk()
	for i in 2000:
		long_train._process(1.0 / 60.0)
		var lead_long: Dictionary = long_train.car_locations()[long_train.cars.size() - 1]
		if lead_long.track == long_stem and float(lead_long.offset) > float(long_junction.ports[0].offset) - 80.0:
			break
	long_train._process(2.5)
	_check(int(long_junction.last_taken) == 2 and not long_junction.by_hand and long_train._end_waiting, "Long frame over a short exit records the passage before reversing (last %d, waiting %s)" % [int(long_junction.last_taken), str(long_train._end_waiting)])

	# A bare locomotive alternates and records in both directions of
	# travel, loco leading either way.
	var bare_parts: Dictionary = await _train_way_world(false)
	var bare := Main.Train.new()
	bare.network = _world._network
	bare.setup(bare_parts.stem, Color.BLUE, 0)
	_world._train_layer.add_child(bare)
	_world._trains.append(bare)
	bare.set_process(false)
	bare.restore_parked(192.0, 1.0, 1.0, Main.Train.CAR_SPACING)
	bare.auto_drive = true
	bare._switch_clock = 0.0
	var bare_junction = bare_parts.junction
	bare_junction.selected = 1
	bare_junction.last_taken = 1
	bare_junction.by_hand = false
	bare.honk()
	var bare_guard := _formation_guard(bare)
	var bare_seen := 0
	for i in 14000:
		bare._process(1.0 / 60.0)
		_guard_step(bare, bare_guard)
		if bare_seen == 0 and int(bare_junction.last_taken) == 2 and bare.track == bare_parts.branch:
			bare_seen = 1
		elif bare_seen == 1 and int(bare_junction.last_taken) == 1 and bare.track == bare_parts.stem and bare._head > float(bare_junction.ports[0].offset) + 60.0:
			bare_seen = 2
			break
	_check(bare_seen == 2 and int(bare_guard.teleports) == 0, "Bare locomotive alternates branch then straight (seen %d, teleports %d)" % [bare_seen, int(bare_guard.teleports)])

	# Undo of one switch's toggle touches only that switch: an
	# automatic flip of the other switch in between survives.
	await _fresh()
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.TRACK)
	_stroke([Vector2(700, 430), Vector2(820, 300), Vector2(980, 200)])
	_tool(Action.TRACK)
	_stroke([Vector2(950, 430), Vector2(1030, 560), Vector2(1150, 660)])
	var switch_a = _world._switches[0]
	var switch_b = _world._switches[1]
	switch_a.selected = 1
	switch_b.selected = 1
	switch_b.last_taken = 1
	switch_b.by_hand = false
	_check(_world.request_switch_toggle(switch_a.get_instance_id()) and switch_a.selected == 2, "Toggle of switch A sets its branch")
	var flipper := Main.Train.new()
	flipper.network = _world._network
	flipper.setup(_world._tracks[0], Color.GREEN, 1)
	_world._train_layer.add_child(flipper)
	_world._trains.append(flipper)
	flipper.set_process(false)
	flipper.restore_parked(560.0, 1.0, 1.0, Main.Train.CAR_SPACING)
	flipper.auto_drive = true
	flipper._switch_clock = 0.0
	flipper.honk()
	var flipped_b: bool = _drive_until(flipper, 900, func(): return switch_b.selected == 2)
	_drive_until(flipper, 900, func(): return flipper.track == _world._tracks[2] and flipper._head > 150.0)
	_world._undo_last_track()
	_check(flipped_b and switch_a.selected == 1 and switch_b.selected == 2, "Undo of A's toggle restores A only, B's flip stays (A %d B %d)" % [switch_a.selected, switch_b.selected])
	_world._redo_last_action()
	_check(switch_a.selected == 2 and switch_b.selected == 2, "Redo of A's toggle restores A only (A %d B %d)" % [switch_a.selected, switch_b.selected])


## Drives up to `frames` steps, checking the formation every step, and
## counts the passage events of every switch: `by_hand` is raised before
## each step and only an event clears it.
func _drive_events(train, frames: int, delta: float, done: Callable) -> Dictionary:
	var guard := _formation_guard(train)
	var events := {}
	for junction in _world._switches: events[junction] = 0
	var reached := false
	for i in frames:
		var hands: Array = _world._switches.map(func(junction): return junction.by_hand)
		for junction in _world._switches: junction.by_hand = true
		train._process(delta)
		for index in _world._switches.size():
			var junction = _world._switches[index]
			if junction.by_hand: junction.by_hand = hands[index]
			else: events[junction] += 1
		_guard_step(train, guard)
		if done.call():
			reached = true
			break
	return {"done": reached, "events": events, "teleports": int(guard.teleports), "spacing": int(guard.spacing_bad)}


func _steady(run: Dictionary) -> bool:
	return bool(run.done) and int(run.teleports) == 0 and int(run.spacing) == 0


## Tracks of the vehicles from the locomotive to the tail.
func _car_tracks(train) -> Array:
	return train.car_locations().map(func(at): return at.track)


func _add_switch(at: Vector2, ports: Array):
	var junction = preload("res://scripts/rail_junction.gd").new()
	junction.position = at
	for port in ports:
		var offset: float = port[0].curve.get_closest_offset(at)
		junction.ports.append({"track": port[0], "offset": offset, "direction": port[1], "origin": port[0],
			"tangent": port[0].curve.sample_baked_with_rotation(offset).x * port[1]})
	_world.add_child(junction)
	_world._switches.append(junction)
	return junction


## `ring` closes the curve even below the shortest loop a child can draw.
func _add_rail(points: PackedVector2Array, ring := false):
	var rail := Main.Track.new()
	_world.add_child(rail)
	rail.points = points
	rail.finalize(false)
	if ring: rail.use_curve(rail.curve, true)
	_world._tracks.append(rail)
	return rail


func _add_train(rail, wagons: int):
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(rail, Color.RED, wagons)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	return train


## Which way the vehicles of one train go through a switch: the leading
## vehicle decides once, everything behind it follows, and nothing already
## on or past the points is ever routed again.
func _train_switch_routes() -> void:
	const SPACING := Main.Train.CAR_SPACING
	# Two switches under one formation. The last wagons came over the branch
	# of the farther one, which points straight: turning back they return to
	# that branch, and since nothing enters from a stem, nothing is recorded.
	await _fresh()
	var stem = _add_rail(PackedVector2Array([Vector2(100, 430), Vector2(1200, 430)]))
	var up = _add_rail(PackedVector2Array([Vector2(500, 430), Vector2(650, 300), Vector2(1200, 200)]))
	var down = _add_rail(PackedVector2Array([Vector2(600, 430), Vector2(750, 560), Vector2(1200, 660)]))
	var near = _add_switch(Vector2(500, 430), [[stem, -1.0], [stem, 1.0], [up, 1.0]])
	var far = _add_switch(Vector2(600, 430), [[stem, -1.0], [stem, 1.0], [down, 1.0]])
	_world._network.refresh()
	var train = _add_train(stem, 3)
	train.rebind_track(down, 60.0, false)
	train.restore_parked(60.0, -1.0, -1.0, SPACING)
	train.honk()
	var run := _drive_events(train, 900, 1.0 / 60.0, func(): return train.track == stem and train._head < 325.0)
	var straddled: bool = _car_tracks(train) == [stem, stem, stem, down] and near.selected == 1 and far.selected == 1
	train.turn_around()
	train.honk()
	var back := _drive_events(train, 900, 1.0 / 60.0, func(): return train.track == down and train._head > 40.0)
	_check(_steady(run) and straddled and _steady(back) and back.events[near] == 0 and back.events[far] == 0, "Unselected branch of the second switch under the formation survives turning back (%s, %s, straddled %s)" % [run, back, straddled])
	# Wagons first over both with stale choices for the other routes.
	train.rebind_track(stem, 192.0, false)
	train.restore_parked(0.0, -1.0, 1.0, SPACING)
	train._route_choices = {near: {0: 2, 2: 0}, far: {0: 1, 1: 0}}
	far.selected = 2
	train.honk()
	run = _drive_events(train, 1200, 1.0 / 60.0, func(): return train.track == down and train._head > 40.0)
	_check(_steady(run) and run.events[near] == 1 and run.events[far] == 1 and near.last_taken == 1 and far.last_taken == 2, "Wagons first over two close switches: present settings, one passage each (%s)" % run)

	# The locomotive standing exactly at the points: wagons on the straight
	# rail with the branch selected stay there, whichever way it leaves.
	var parts: Dictionary = await _train_way_world(false)
	train = parts.train
	var junction = parts.junction
	var points: float = junction.ports[0].offset
	for direction in [-1.0, 1.0]:
		_train_way_reset(parts, 2, 0, true, false)
		train.restore_parked(points, -1.0, direction, SPACING)
		var stood: bool = _car_tracks(train) == [parts.stem, parts.stem, parts.stem, parts.stem] and train._head == points
		train.honk()
		run = _drive_events(train, 90, 1.0 / 60.0, func(): return absf(train._head - points) > 60.0)
		_check(stood and _steady(run) and _car_tracks(train) == [parts.stem, parts.stem, parts.stem, parts.stem] and run.events[junction] == 0 and junction.by_hand, "Leaving the exact points %s keeps the wagons on the straight rail (%s)" % ["with the engine leading" if direction < 0 else "wagons first", run])
	# From the stem side the same spot is still before the switch.
	_train_way_reset(parts, 2, 0, true, false)
	train.restore_parked(points, 1.0, 1.0, SPACING)
	train.honk()
	run = _drive_events(train, 90, 1.0 / 60.0, func(): return train.track == parts.branch and train._head > 40.0)
	_check(_steady(run) and run.events[junction] == 1 and junction.last_taken == 2, "A leading engine starting exactly at the points crosses them (%s)" % run)
	# Coming to rest a hair before the points: the crossing is not lost,
	# neither with the locomotive nor with the leading wagon there.
	for facing in [1.0, -1.0]:
		for hair in [0.0, 0.0005, 0.001, 0.0015, 0.002]:
			_train_way_reset(parts, 2, 0, true, false)
			var lead: float = train.car_span() if facing < 0 else 0.0
			train.restore_parked(points - lead - 60.0, facing, 1.0, SPACING)
			train._route_choices = {junction: {0: 1, 1: 0}}
			train.set_stopped(false)
			train._speed = 150.0
			train._process((60.0 - hair) / 150.0)
			var early := 0 if junction.by_hand else 1
			train._speed = 0.0
			run = _drive_events(train, 900, 1.0 / 60.0, func(): return train.track == parts.branch and train._head > 40.0)
			_check(_steady(run) and early + run.events[junction] == 1 and junction.last_taken == 2, "Resting %.4f before the points gives one passage (facing %.0f, early %d, %s)" % [hair, facing, early, run])
		# The locomotive behind its wagons, resting there while they are on the branch.
		if facing > 0: continue
		for hair in [0.0, 0.0005, 0.001, 0.0015]:
			_train_way_reset(parts, 2, 0, false, false)
			train.restore_parked(points - 250.0, -1.0, 1.0, SPACING)
			train.honk()
			run = _drive_events(train, 900, 1.0 / 60.0, func(): return train.track == parts.stem and train._head > points - 30.0)
			var speed: float = minf(150.0, train._speed + 90.0 / 60.0)
			train._speed = 150.0
			train._process((points - train._head - hair) / 150.0)
			var on_branch: bool = _car_tracks(train).slice(1) == [parts.branch, parts.branch, parts.branch]
			train._speed = speed
			back = _drive_events(train, 300, 1.0 / 60.0, func(): return train.track == parts.branch and train._head > 40.0)
			_check(_steady(run) and on_branch and _steady(back) and back.events[junction] == 0, "Engine resting %.4f before the points follows its wagons (on branch %s, %s)" % [hair, on_branch, back])

	# Placed across the points without any stored choice: standing with zero
	# movement is no passage, and the locomotive rolling over later is none.
	_train_way_reset(parts, 1, 0, true, false)
	train.restore_parked(points - 100.0, -1.0, 1.0, SPACING)
	train.set_stopped(false)
	for i in 30: train._process(0.0)
	_check(junction.by_hand and junction.last_taken == 0 and train._route_choices.is_empty(), "A formation placed across the points and held is no passage")
	run = _drive_events(train, 300, 1.0 / 60.0, func(): return train._head > points + 40.0)
	_check(_steady(run) and run.events[junction] == 0 and junction.by_hand, "The engine rolling over after its placed wagons records nothing (%s)" % run)

	# The whole formation passes within one long step, also ending with the
	# locomotive right behind the points: one event, everyone on the branch.
	for length in [250.0, 300.0]:
		_train_way_reset(parts, 2, 0, true, false)
		train.restore_parked(points - 250.0, -1.0, 1.0, SPACING)
		train._route_choices = {junction: {0: 1, 1: 0}}
		train.set_stopped(false)
		train._speed = 150.0
		train._process(length / 150.0)
		var recorded: bool = junction.last_taken == 2 and not junction.by_hand
		junction.by_hand = true
		for i in 20: train._process(1.0 / 60.0)
		_check(recorded and _car_tracks(train) == [parts.branch, parts.branch, parts.branch, parts.branch] and junction.by_hand, "One step of %.0f takes the whole formation over with one passage (recorded %s, still by hand %s)" % [length, recorded, junction.by_hand])

	# Only the wagons pass, then the train turns back. A setting made right
	# after the formation cleared the switch waits for the next passage.
	_train_way_reset(parts, 1, 0, false, false)
	train.restore_parked(points - 300.0, -1.0, 1.0, SPACING)
	train.honk()
	run = _drive_events(train, 900, 1.0 / 60.0, func(): return train._head > points - 40.0)
	train.turn_around()
	train.honk()
	back = _drive_events(train, 900, 1.0 / 60.0, func(): return not _world._network.locked(junction))
	_check(_steady(run) and run.events[junction] == 1 and junction.last_taken == 1 and _steady(back) and back.events[junction] == 0, "Wagons alone make the passage and come back (%s, %s)" % [run, back])
	_world.request_switch_toggle(junction.get_instance_id())
	run = _drive_events(train, 30, 1.0 / 60.0, func(): return false)
	_check(junction.selected == 2 and junction.by_hand and junction.last_taken == 1 and run.events[junction] == 0, "The child's setting right behind the cleared formation stays")
	train.turn_around()
	train.honk()
	run = _drive_events(train, 1200, 1.0 / 60.0, func(): return train.track == parts.branch and train._head > 40.0)
	_check(_steady(run) and run.events[junction] == 1 and junction.last_taken == 2, "The next passage takes the child's setting (%s)" % run)

	# The last bit of a station stop also carries the leading wagon over.
	_train_way_reset(parts, 2, 0, true, false)
	train.restore_parked(points - train.car_span() - 0.05, -1.0, 1.0, SPACING)
	train._route_choices = {junction: {0: 1, 1: 0}}
	train.station_offset = train._head + 0.1
	train._station_armed = true
	train.set_stopped(false)
	train._speed = 10.0
	train._process(1.0 / 60.0)
	_check(train.stopped and junction.last_taken == 2 and not junction.by_hand and _car_tracks(train)[3] == parts.branch, "A station stop with the leading wagon just past the points is a passage")
	train.station_offset = -1.0

	# A switch that lost its branch is plain rail for everybody.
	_train_way_reset(parts, 2, 0, true, false)
	_world._tracks.erase(parts.branch)
	_world._network.refresh()
	for facing in [-1.0, 1.0]:
		for direction in [-1.0, 1.0]:
			train.restore_parked(points, facing, direction, SPACING)
			train.honk()
			run = _drive_events(train, 90, 1.0 / 60.0, func(): return absf(train._head - points) > 60.0)
			_check(not junction.active and _steady(run) and run.events[junction] == 0 and train.track == parts.stem, "An inactive switch is never used (facing %.0f, direction %.0f, %s)" % [facing, direction, run])
	_world._tracks.append(parts.branch)
	_world._network.refresh()

	# A stale choice of a short dead end beyond the tail must not stop the
	# wagons that will take the long branch selected now, not even in one long
	# step reaching past that dead end. (This hand-made branch leaves at a
	# sharp angle, so the spacing is not checked.)
	var inner: Dictionary = await _inner_switch_world(false, true)
	train = inner.train
	train.restore_parked(inner.stem.length(), 1, -1, SPACING)
	train._route_choices = {inner.junction: {0: 1, 1: 0}}
	train.honk()
	run = _drive_events(train, 1800, 1.0 / 60.0, func(): return train._head < 356.0)
	var ahead: float = train._head - 200.0
	train._speed = 150.0
	train._process(200.0 / 150.0)
	_check(run.done and run.teleports == 0 and run.events[inner.junction] == 0 and not train.stopped and absf(train._head - ahead) < 0.01 and inner.junction.last_taken == 2, "A long step past a stale dead end drives on (%s, head %.2f, want %.2f)" % [run, train._head, ahead])
	run = _drive_events(train, 1800, 1.0 / 60.0, func(): return train.stopped)
	_check(run.done and run.teleports == 0 and train.track == inner.branch and absf(train._head - (inner.branch.length() - train.car_span())) < 1.0 and run.events[inner.junction] == 0, "A stale choice beyond the tail does not end the ride (%s, head %.0f)" % [run, train._head])

	# A turning loop shorter than the formation: the leading wagon is back at
	# the points before the locomotive reaches them. Nothing jumps, and each
	# run through the loop is one passage. (Spacing is not checked: chords of
	# such a tight circle are short.)
	await _fresh()
	stem = _add_rail(PackedVector2Array([Vector2(100, 430), Vector2(700, 430)]))
	var ring: Array = [Vector2(700, 430)]
	for i in range(1, 12): ring.append(Vector2(728, 430) + Vector2.from_angle(PI + TAU * i / 12.0) * 28.0)
	ring.append(Vector2(700, 430))
	var out = _add_rail(PackedVector2Array(ring.slice(0, 7)))
	var home = _add_rail(PackedVector2Array(ring.slice(6)))
	junction = _add_switch(Vector2(700, 430), [[stem, -1.0], [out, 1.0], [home, -1.0]])
	_add_switch(ring[6], [[out, -1.0], [home, 1.0]])
	_world._network.refresh()
	for facing in [-1.0, 1.0]:
		for route in [1, 2]:
			train = _add_train(stem, 3)
			train.restore_parked(200.0, facing, 1.0, SPACING)
			junction.selected = route
			train.honk()
			run = _drive_events(train, 1500, 1.0 / 60.0, func(): return train.track == stem and train._dir < 0.0 and train._head < 300.0)
			_check(out.length() + home.length() < train.car_span() and run.done and run.teleports == 0 and run.events[junction] == 1 and junction.last_taken == route, "Loop shorter than the train, facing %.0f over route %d: one passage, no jump (%s)" % [facing, route, run])
			_world._trains.erase(train)
			train.queue_free()

	# A closed ring shorter than the formation (nobody can draw one that
	# small), entered from its branch: it only has to keep running.
	await _fresh()
	var circle: Array = []
	for i in 25: circle.append(Vector2(700, 400) + Vector2.from_angle(0.3 + TAU * i / 24.0) * 28.0)
	var closed = _add_rail(PackedVector2Array(circle), true)
	var at: Vector2 = closed.curve.sample_baked(closed.length() * 0.5)
	var heading: Vector2 = closed.curve.sample_baked_with_rotation(closed.length() * 0.5).x
	var side = _add_rail(PackedVector2Array([at, at + heading * 150.0, at + heading * 450.0]))
	junction = _add_switch(at, [[closed, -1.0], [closed, 1.0], [side, 1.0]])
	_world._network.refresh()
	for facing in [-1.0, 1.0]:
		train = _add_train(side, 3)
		train.restore_parked(230.0, facing, -1.0, SPACING)
		train.honk()
		for i in 600: train._process(1.0 / 60.0 if i % 50 else 2.0)
		var sound: bool = train.cars.all(func(car): return car.position.is_finite())
		_check(closed.length() < train.car_span() and junction.active and sound, "A ring shorter than the train keeps running (facing %.0f)" % facing)
		_world._trains.erase(train)
		train.queue_free()
	# Circling there wagons first, the leading wagon meets the points while the
	# train still lies on them: it stays on the ring although the switch shows
	# the way out, so nobody in the middle is torn away.
	train = _add_train(side, 3)
	junction.selected = 1
	train.rebind_track(closed, 40.0, false)
	train.restore_parked(40.0, -1.0, -1.0, SPACING)
	train.honk()
	run = _drive_events(train, 240, 1.0 / 60.0, func(): return false)
	junction.selected = 2
	train.turn_around()
	train.honk()
	back = _drive_events(train, 400, 1.0 / 60.0, func(): return false)
	_check(run.teleports == 0 and back.teleports == 0 and back.events[junction] > 0 and junction.last_taken == 1 and _car_tracks(train) == [closed, closed, closed, closed], "A switch under the formation keeps its route when the leading wagon meets it again (%s, last %d)" % [back, junction.last_taken])


## Station stops that would put the locomotive on the points: beside a switch
## at the end of a branch, and on a through track. Three wagons drive in from
## both sides, stop, and go on through the switch.
func _train_switch_stations() -> void:
	const SPACING := Main.Train.CAR_SPACING
	for shape in ["branch starting at the switch", "branch ending at the switch", "through track"]:
		await _fresh()
		_world.multiple_stations_enabled = true
		var through: bool = shape == "through track"
		var stem = _add_rail(PackedVector2Array([Vector2(100, 430), Vector2(1200, 430)]))
		var bends := PackedVector2Array([Vector2(600, 430), Vector2(750, 300), Vector2(1200, 200)])
		var inward := 1.0
		if shape == "branch ending at the switch":
			bends.reverse()
			inward = -1.0
		var branch = _add_rail(bends)
		var junction = _add_switch(Vector2(600, 430), [[stem, -1.0], [stem, 1.0], [branch, inward]])
		_world._network.refresh()
		var rail = stem if through else branch
		var points: float = junction.ports[0 if through else 2].offset
		var train = _add_train(rail, 3)
		var station := Main.Station.new()
		_world.add_child(station)
		# The wagons lie on the inner side of the points; half a train further in
		# the stop of the through track falls exactly onto them.
		station.snap_to(rail, points + inward * (train.car_span() * 0.5 if through else 40.0), false)
		_world._stations.append(station)
		train.restore_parked(points + inward * 100.0, -inward, -inward, SPACING)
		var stop: float = station.stop_offset_for(train)
		_check(absf(stop - points) >= 0.01 and absf(stop - points) <= 0.05 and (stop - points) * inward > 0.0, "%s: the stop keeps clear of the points (%.4f)" % [shape, stop - points])

		# The locomotive leads towards the points, stops, and leaves over them.
		junction.selected = 2
		train.restore_parked(points + inward * 300.0, -inward, -inward, SPACING)
		train._route_choices.clear()
		_world._refresh_train_stations(train)
		train.honk()
		var run := _drive_events(train, 900, 1.0 / 60.0, func(): return train.stopped)
		var arrived: bool = train._waiting_station == station and is_equal_approx(train._head, stop) and train._last_station == stop
		_world._refresh_station_stops()
		var kept: bool = train._waiting_station == station
		train.honk()
		var on := _drive_events(train, 400, 1.0 / 60.0, func(): return train.track == stem and train._head < 350.0)
		_check(_steady(run) and arrived and kept and _steady(on) and run.events[junction] + on.events[junction] == 0, "%s: engine first stops and drives on over the points (arrived %s, kept %s, %s, %s)" % [shape, arrived, kept, run, on])

		# The same stop, but the train leaves again with its wagons first.
		train.rebind_track(rail, points + inward * 300.0, false)
		train.restore_parked(points + inward * 300.0, -inward, -inward, SPACING)
		_world._refresh_train_stations(train)
		train.honk()
		run = _drive_events(train, 900, 1.0 / 60.0, func(): return train.stopped)
		arrived = train._waiting_station == station
		train.honk(-train._dir)
		on = _drive_events(train, 400, 1.0 / 60.0, func(): return (train._head - points) * inward > 150.0)
		_check(_steady(run) and arrived and _steady(on) and train.track == rail and on.events[junction] == 0, "%s: leaving the stop wagons first stays on the rail (%s, %s)" % [shape, run, on])

		# Wagons first from the stem over either route: one passage, no jump.
		for route in [1, 2]:
			junction.selected = route
			train.rebind_track(stem, 100.0, train.facing > 0.0)
			train.restore_parked(100.0, -1.0, 1.0, SPACING)
			_world._refresh_train_stations(train)
			train.honk()
			var taken = stem if route == 1 else branch
			var beyond: Callable = func(): return train.track == taken and (train._head - float(junction.ports[route].offset)) * float(junction.ports[route].direction) > 40.0
			var guard := {"teleports": 0, "spacing": 0, "events": 0, "stops": 0}
			for leg in 3:
				run = _drive_events(train, 900, 1.0 / 60.0, func(): return train.stopped or beyond.call())
				guard.teleports += run.teleports
				guard.spacing += run.spacing
				guard.events += run.events[junction]
				if beyond.call(): break
				guard.stops += 1
				train.honk()
			_check(beyond.call() and guard.teleports == 0 and guard.spacing == 0 and guard.events == 1 and guard.stops <= 1 and junction.last_taken == route, "%s: wagons first over route %d (%s)" % [shape, route, guard])

		# With the locomotive on the far side of its wagons the stop is not at
		# the points; the wagons still pass them ahead of it.
		train.rebind_track(rail, points + inward * 350.0, train.facing != inward)
		train.restore_parked(points + inward * 350.0, inward, -inward, SPACING)
		_world._refresh_train_stations(train)
		train.honk()
		run = _drive_events(train, 900, 1.0 / 60.0, func(): return train.stopped)
		arrived = train._waiting_station == station and absf(train._head - station.stop_offset_for(train)) < 0.001
		train.honk()
		on = _drive_events(train, 700, 1.0 / 60.0, func(): return train.track == stem and train._head < float(junction.ports[0].offset) - 10.0)
		_check(_steady(run) and arrived and _steady(on) and on.events[junction] == 0, "%s: wagons first towards the points stops and drives on (arrived %s, %s, %s)" % [shape, arrived, run, on])

	# Closed loop: a switch at the seam with the station stop on the points.
	# Both directions keep the stop wrapped and non-negative, and stop there.
	await _fresh()
	_world.multiple_stations_enabled = true
	var circle := PackedVector2Array()
	for i in 37: circle.append(Vector2(700, 420) + Vector2.from_angle(TAU * i / 36.0) * 220.0)
	var loop = _add_rail(circle, true)
	var loop_len: float = loop.length()
	var seam_at: Vector2 = loop.curve.sample_baked(0.0)
	var seam_tan: Vector2 = loop.curve.sample_baked_with_rotation(0.0).x
	var seam_out := Vector2(seam_tan.y, -seam_tan.x)
	var seam_branch = _add_rail(PackedVector2Array([seam_at, seam_at + seam_tan * 150.0 + seam_out * 40.0, seam_at + seam_tan * 350.0 + seam_out * 180.0]))
	var seam_switch = _add_switch(seam_at, [[loop, -1.0], [loop, 1.0], [seam_branch, 1.0]])
	_world._network.refresh()
	var seam_points: float = seam_switch.ports[0].offset
	var seam_train = _add_train(loop, 3)
	var seam_station := Main.Station.new()
	_world.add_child(seam_station)
	_world._stations.append(seam_station)
	for facing in [1.0, -1.0]:
		var dock: float = fposmod(seam_points - seam_train.car_span() * 0.5 * facing, loop_len)
		seam_station.snap_to(loop, dock, false)
		var start: float = fposmod(seam_points - facing * 120.0, loop_len)
		seam_train.rebind_track(loop, start, facing > 0.0)
		seam_train.restore_parked(start, facing, facing, SPACING)
		seam_train._route_choices.clear()
		var stop: float = seam_station.stop_offset_for(seam_train)
		var gap := absf(stop - seam_points)
		gap = minf(gap, loop_len - gap)
		var shift := fposmod((seam_points - stop) * facing, loop_len)
		_check(stop >= 0.0 and stop < loop_len and gap >= 0.01 and gap <= 0.05 and shift > 0.0 and shift <= 0.05, "closed loop switch at seam (facing %.0f): stop wraps clear of points (stop %.4f, points %.4f, len %.2f)" % [facing, stop, seam_points, loop_len])
		var near_stop: float = _world._network.stop_clear_of_points(seam_train, fposmod(seam_points - 0.005, loop_len))
		var near_gap := absf(near_stop - seam_points)
		_check(near_stop >= 0.0 and near_stop < loop_len and minf(near_gap, loop_len - near_gap) >= 0.01, "closed loop switch at seam (facing %.0f): stop just across seam shifts clear of points (%.4f)" % [facing, near_stop])
		_world._refresh_train_stations(seam_train)
		seam_train.honk()
		var run := _drive_events(seam_train, 600, 1.0 / 60.0, func(): return seam_train.stopped)
		var stop_gap := absf(seam_train._head - stop)
		stop_gap = minf(stop_gap, loop_len - stop_gap)
		var arrived: bool = seam_train._waiting_station == seam_station and stop_gap < 0.001 and is_equal_approx(seam_train._last_station, stop)
		_check(_steady(run) and arrived, "closed loop switch at seam (facing %.0f): train stops at platform (arrived %s, head %.4f, stop %.4f, %s)" % [facing, arrived, seam_train._head, stop, run])

	# Closed loop: a switch just after the seam and the stop just behind it,
	# reached across the seam in one long step (straight stops, branch diverts).
	await _fresh()
	_world.multiple_stations_enabled = true
	var after_loop = _add_rail(circle, true)
	var after_len: float = after_loop.length()
	var sw_offset := 1.0
	var after_stop_target := 1.5
	var after_at: Vector2 = after_loop.curve.sample_baked(sw_offset)
	var after_tan: Vector2 = after_loop.curve.sample_baked_with_rotation(sw_offset).x
	var after_out := Vector2(after_tan.y, -after_tan.x)
	var after_branch = _add_rail(PackedVector2Array([after_at, after_at + after_tan * 150.0 + after_out * 40.0, after_at + after_tan * 350.0 + after_out * 180.0]))
	var after_switch = _add_switch(after_at, [[after_loop, -1.0], [after_loop, 1.0], [after_branch, 1.0]])
	_world._network.refresh()
	var after_train = _add_train(after_loop, 3)
	var after_station := Main.Station.new()
	_world.add_child(after_station)
	after_station.snap_to(after_loop, fposmod(after_stop_target - after_train.car_span() * 0.5, after_len), false)
	_world._stations.append(after_station)
	for route in [1, 2]:
		after_switch.selected = route
		after_train.rebind_track(after_loop, after_len - 0.5, true)
		after_train.restore_parked(after_len - 0.5, 1.0, 1.0, SPACING)
		after_train._route_choices.clear()
		_world._refresh_train_stations(after_train)
		var expected_stop: float = after_station.stop_offset_for(after_train)
		after_train.honk()
		after_train._station_armed = true
		after_train._speed = 100.0
		var run := _drive_events(after_train, 1, 0.1, func(): return false)
		if route == 1:
			var arrived: bool = after_train.stopped and after_train.track == after_loop and after_train._waiting_station == after_station and absf(after_train._head - expected_stop) < 0.001
			_check(run.teleports == 0 and run.spacing == 0 and arrived, "closed loop switch just after seam, straight: one long step stops on platform (arrived %s, head %.4f, stop %.4f, %s)" % [arrived, after_train._head, expected_stop, run])
		else:
			var diverted: bool = after_train.track == after_branch and not after_train.stopped and after_train._waiting_station == null
			_check(run.teleports == 0 and run.spacing == 0 and diverted, "closed loop switch just after seam, branch: one long step follows branch without jump (diverted %s, track %s, head %.4f, stopped %s, %s)" % [diverted, after_train.track == after_branch, after_train._head, after_train.stopped, run])

	# Closed loop: a plain station just past the seam with no junction near it.
	# Both directions stop on the platform and restart the wait only once.
	await _fresh()
	_world.multiple_stations_enabled = true
	var plain_loop = _add_rail(circle, true)
	var plain_len: float = plain_loop.length()
	var plain_train = _add_train(plain_loop, 3)
	var plain_station := Main.Station.new()
	_world.add_child(plain_station)
	plain_station.automatic_departure = true
	_world._stations.append(plain_station)
	for facing in [1.0, -1.0]:
		var target: float = 0.5 if facing > 0.0 else plain_len - 0.5
		plain_station.snap_to(plain_loop, fposmod(target - plain_train.car_span() * 0.5 * facing, plain_len), false)
		var start: float = fposmod(target - facing * 120.0, plain_len)
		plain_train.rebind_track(plain_loop, start, facing > 0.0)
		plain_train.restore_parked(start, facing, facing, SPACING)
		plain_train._clear_station_wait()
		plain_train._route_choices.clear()
		var stop: float = plain_station.stop_offset_for(plain_train)
		_world._refresh_train_stations(plain_train)
		plain_train.honk()
		var run := _drive_events(plain_train, 600, 1.0 / 60.0, func(): return plain_train.stopped)
		var stop_gap := absf(plain_train._head - stop)
		stop_gap = minf(stop_gap, plain_len - stop_gap)
		var arrived: bool = plain_train._waiting_station == plain_station and stop_gap < 0.001 and plain_train._departure_remaining > 0.0
		# Let the automatic wait finish and run past the seam: wait must not restart.
		var restarts := 0
		var was_stopped: bool = plain_train.stopped
		for i in 800:
			plain_train._process(1.0 / 60.0)
			if plain_train.stopped and not was_stopped: restarts += 1
			was_stopped = plain_train.stopped
		var left_clean: bool = not plain_train.stopped and restarts == 0
		_check(_steady(run) and arrived and left_clean, "closed loop plain station just past seam (facing %.0f): stops and restarts wait only once (arrived %s, restarts %d, head %.4f, stop %.4f, %s)" % [facing, arrived, restarts, plain_train._head, stop, run])
		# Also verify reaching the stop across the seam in one long step.
		var step_start: float = fposmod(-facing * 0.5, plain_len)
		plain_train.rebind_track(plain_loop, step_start, facing > 0.0)
		plain_train.restore_parked(step_start, facing, facing, SPACING)
		plain_train._clear_station_wait()
		plain_train._route_choices.clear()
		_world._refresh_train_stations(plain_train)
		plain_train.honk()
		plain_train._station_armed = true
		plain_train._speed = 100.0
		var step_run := _drive_events(plain_train, 1, 0.1, func(): return false)
		var step_gap := absf(plain_train._head - stop)
		step_gap = minf(step_gap, plain_len - step_gap)
		var step_arrived: bool = plain_train.stopped and plain_train._waiting_station == plain_station and step_gap < 0.001
		_check(step_run.teleports == 0 and step_run.spacing == 0 and step_arrived, "closed loop plain station just past seam (facing %.0f): long step stops at platform (arrived %s, head %.4f, stop %.4f, %s)" % [facing, step_arrived, plain_train._head, stop, step_run])


## Stem with an inner switch 114 px from one end: the long side is the stem
## port, the short piece beyond the fork is the straight route, and the
## branch is long. Built by hand so port directions match the nightly shape.
func _inner_switch_world(mirror: bool, branch_selected: bool) -> Dictionary:
	await _fresh()
	var stem := Main.Track.new()
	_world.add_child(stem)
	stem.points = PackedVector2Array([Vector2(200, 430), Vector2(1150, 430)])
	stem.finalize(false)
	var branch := Main.Track.new()
	_world.add_child(branch)
	if mirror:
		branch.points = PackedVector2Array([Vector2(1036, 430), Vector2(900, 300), Vector2(500, 250)])
	else:
		branch.points = PackedVector2Array([Vector2(314, 430), Vector2(450, 300), Vector2(900, 250)])
	branch.finalize(false)
	_world._tracks.assign([stem, branch])
	var junction = preload("res://scripts/rail_junction.gd").new()
	if mirror:
		junction.position = Vector2(1036, 430)
		junction.ports = [
			{"track": stem, "offset": 836.0, "direction": -1.0, "tangent": Vector2.LEFT, "origin": stem},
			{"track": stem, "offset": 836.0, "direction": 1.0, "tangent": Vector2.RIGHT, "origin": stem},
			{"track": branch, "offset": 0.0, "direction": 1.0, "tangent": Vector2(-136, -130).normalized(), "origin": branch}]
	else:
		junction.position = Vector2(314, 430)
		junction.ports = [
			{"track": stem, "offset": 114.0, "direction": 1.0, "tangent": Vector2.RIGHT, "origin": stem},
			{"track": stem, "offset": 114.0, "direction": -1.0, "tangent": Vector2.LEFT, "origin": stem},
			{"track": branch, "offset": 0.0, "direction": 1.0, "tangent": Vector2(136, -130).normalized(), "origin": branch}]
	_world.add_child(junction)
	_world._switches.append(junction)
	_world._network.refresh()
	if branch_selected: junction.selected = 2
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(stem, Color.RED, 3)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	return {"stem": stem, "branch": branch, "junction": junction, "train": train}


func _switch_end_reversal() -> void:
	# Inner switch near the start, straight route selected: the short straight
	# piece before the switch ends sooner than the formation's span, so the
	# trailing wagons reach the rail end while the head is still on the stem.
	var parts: Dictionary = await _inner_switch_world(false, false)
	var stem = parts.stem
	var train = parts.train
	_check(train.cars.size() == 4, "Inner-switch stem carries loco and three wagons")
	train.restore_parked(stem.length(), 1, -1, Main.Train.CAR_SPACING)
	train.honk()
	for i in 1800:
		train._process(1.0 / 60)
		if train.stopped or train._head < 0: break
	_check(train.stopped and train._head >= 0 and absf(train._head - train.car_span()) < 1.0, "Reversing past inner switch stops with tail at rail end, head never negative")
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data), "Formation stopped at rail end saves")
	var bad: Dictionary = data.duplicate(true)
	bad.trains[0].head = -1.0
	_check(not Main.WorldStore.validate(bad), "Validator still rejects a negative head offset")
	# Same inner switch onto the selected long branch: the tail already travels
	# on the branch, so the head may pass the nominal span limit across it.
	parts = await _inner_switch_world(false, true)
	stem = parts.stem
	var branch = parts.branch
	var junction = parts.junction
	train = parts.train
	train.restore_parked(stem.length(), 1, -1, Main.Train.CAR_SPACING)
	train.honk()
	for i in 1800:
		train._process(1.0 / 60)
		if train.track == stem and train._head < train.car_span() - 12: break
	train.set_stopped(true)
	_check(train.track == stem and train._head < train.car_span() and train._head > junction.ports[0].offset, "Selected long branch lets head pass nominal limit while tail straddles the switch")
	data = Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data), "Straddled formation past nominal limit validates")
	var car_positions: Array = []
	for car in train.cars: car_positions.append(car.position)
	var head_at_save: float = train._head
	await _fresh()
	Main.WorldStore.restore(_world, data)
	train = _world._trains[0]
	train.set_process(false)
	stem = _world._tracks[0]
	branch = _world._tracks[1]
	var same := true
	same = same and train.track == stem and is_equal_approx(train._head, head_at_save)
	for i in train.cars.size(): same = same and train.cars[i].position.distance_to(car_positions[i]) < 0.1
	_check(same, "Reload restores straddled formation in place past nominal limit")
	train.honk()
	for i in 1800:
		train._process(1.0 / 60)
		if train.stopped or train._head < 0: break
	_check(train.track == branch and train.stopped and absf(train._head - (branch.length() - train.car_span())) < 1.0, "Formation crosses onto selected long branch and stops with tail at its end")
	# Reversed orientation: inner switch near the far end, straight route.
	parts = await _inner_switch_world(true, false)
	stem = parts.stem
	train = parts.train
	train.restore_parked(0, -1, 1, Main.Train.CAR_SPACING)
	train.honk()
	for i in 1800:
		train._process(1.0 / 60)
		if train.stopped or train._head > stem.length(): break
	_check(train.stopped and train._head >= 0 and train._head <= stem.length() and absf(train._head - (stem.length() - train.car_span())) < 1.0, "Driving past far inner switch stops with tail at rail end, head never beyond rail")
	_check(Main.WorldStore.validate(Main.WorldStore.capture(_world)), "Reversed stopped formation saves")
	# Reversed orientation onto the selected long branch.
	parts = await _inner_switch_world(true, true)
	stem = parts.stem
	branch = parts.branch
	train = parts.train
	train.restore_parked(0, -1, 1, Main.Train.CAR_SPACING)
	train.honk()
	for i in 1800:
		train._process(1.0 / 60)
		if train.stopped or train._head < 0 or train._head > stem.length() + branch.length(): break
	_check(train.track == branch and train.stopped and absf(train._head - (branch.length() - train.car_span())) < 1.0, "Reversed formation crosses onto selected long branch and stops with tail at its end")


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


## Navazuje na svět z _branch_network (stejný soubor, stejné pořadí); samostatně neběží.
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


## Navazuje na svět z _living_world (stejný soubor, stejné pořadí); samostatně neběží.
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


## Běží za _traffic_regressions: reset se ověřuje na použitém světě, ne na čistém.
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
	_control_tap(Action.NEW_WORLD)
	await process_frame
	_control_tap(Action.RESET)
	await process_frame
	await process_frame
	_check(toolbar.reset_pending and without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(before), "Reset first asks and preserves entire world")
	_control_tap(Action.TRACK)
	_stroke([Vector2(100, 200), Vector2(500, 200)])
	_world._pan_world(Vector2(500, 200))
	_world._zoom_at(Vector2(640, 300), 0.8)
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(before) and _world._camera.position == old_position and _world._camera.zoom == old_zoom, "Confirmation blocks world editing and navigation")
	var confirm: Vector2 = toolbar._buttons[Action.CONFIRM_RESET].get_global_rect().get_center()
	_mouse(true, confirm)
	var outside := Vector2(20, 120)
	var motion := InputEventMouseMotion.new()
	motion.position = outside
	root.push_input(motion, true)
	_mouse(false, outside)
	_check(toolbar.reset_pending and not _world._tracks.is_empty(), "Dragging off confirmation does not reset")
	_control_tap(Action.CANCEL_RESET, true)
	_check(not toolbar.reset_pending and without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(before), "Touch cancel preserves the world")
	_control_tap(Action.NEW_WORLD)
	await process_frame
	_control_tap(Action.RESET)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(not toolbar.reset_pending, "Focus loss dismisses pending reset")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_control_tap(Action.NEW_WORLD, true)
	await process_frame
	_control_tap(Action.RESET, true)
	await process_frame
	_control_tap(Action.CONFIRM_RESET, true)
	_check(not toolbar.reset_pending and _world._tracks.is_empty() and _world._trains.is_empty() and _world._cargo.is_empty() and _world._all_stations().is_empty(), "Confirmed touch reset clears railway, trains, stations and cargo")
	_check(_world._switches.is_empty() and _world._features.is_empty() and _world._loose_wagons.is_empty() and not _world._evening, "Reset also clears junctions, scenery, loose wagons and evening")
	_check(_world._camera.position == Vector2.ZERO and _world._camera.zoom == Vector2.ONE and _world._tool == Action.HAND and _world._color_i == 0 and _world._smoke._puffs.is_empty(), "Reset starts at fresh view, tool, colors and smoke")
	_control_tap(Action.UNDO)
	_check(without_sky_clock(Main.HistoryState.capture(_world)) == without_sky_clock(before), "One undo restores all reset objects and loaded wagon identities")
	_check(_world._camera.position == old_position and _world._camera.zoom == old_zoom, "Undo reset also restores previous view")
	_control_tap(Action.REDO)
	_check(_world._tracks.is_empty() and _world._camera.position == Vector2.ZERO, "Redo reapplies reset and fresh view")
	_control_tap(Action.UNDO)
	_world._camera.position = Vector2.ZERO
	_world._camera.zoom = Vector2.ONE
	_world._camera.force_update_scroll()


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
