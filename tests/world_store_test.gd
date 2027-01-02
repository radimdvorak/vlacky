extends SceneTree
## Ukládání používá výhradně vlastní dočasný adresář, nikdy skutečný user:// svět.

const Main := preload("res://scripts/main.gd")
const TestSupport := preload("res://tests/test_support.gd")
const CheckManifest := preload("res://tests/check_manifest.gd")
const Store := Main.WorldStore
const Action := Main.Toolbar.Action
const AudioSettings := preload("res://scripts/audio_settings.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const PersonLooks := preload("res://scripts/person_looks.gd")

var _world: Main
var _directory: String
var _checks := 0
var _failures := 0
var _manifest := CheckManifest.new()


func _initialize() -> void:
	_run.call_deferred()


## Uploaders and updaters that entered the tree, in any world of this suite.
var _online_nodes := 0


func _run() -> void:
	node_added.connect(func(node: Node):
		if node.get_script() in [Main.WorldUploader, Main.Updater]: _online_nodes += 1)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--close-probe="):
			await _close_probe(argument.trim_prefix("--close-probe="))
			return
	_directory = OS.get_temp_dir().path_join("vlacky-save-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(_directory) != OK:
		push_error("Cannot create isolated save test directory")
		quit(1)
		return
	if "--service-bays-only" in OS.get_cmdline_user_args():
		await _manual_bus_autosave()
		await _service_bay_saves()
		await _finish()
		return
	var path := _directory.path_join("world.json")
	_check(Store.load_world(path).status == "missing", "Missing save starts fresh")
	await _rail_signal_saves()
	await _fresh_world(path)
	_line(Vector2(200, 430), Vector2(750, 430))
	_line(Vector2(900, 430), Vector2(1150, 430))
	await _place_train(Vector2(550, 430))
	await _place_train(Vector2(1120, 430))
	await _click_tool(Action.TRACK)
	_line(Vector2(750, 430), Vector2(900, 430))
	var loop: Array = []
	for i in 33:
		loop.append(Vector2(650, 200) + Vector2.from_angle(i * TAU / 32) * 100)
	_stroke(loop)
	var loop_track = _world._tracks[-1]
	await _place_train(loop_track.curve.sample_baked(25))
	_world._trains[-1]._dir = -1.0
	await TestSupport.select_station(self, _world)
	_stroke([Vector2(400, 320)])
	TestSupport.settle_animations(self)
	if not _check(_world._trains.size() == 3 and _world._station != null and _world._cargo.size() == 5, "Build connected routes, wrapped loop train and station"):
		await _finish()
		return
	var first = _world._trains[0]
	_stroke([_world._cargo[0].global_position, first.cars[1].global_position])
	_check(first.cars[1].load_item == _world._cargo[0], "Load wagon before save")
	_check(_world._cargo[0].saved_position().is_zero_approx(), "Cargo snapshot uses destination during snap animation")
	_stroke([_world._cargo[1].global_position, Vector2(850, 550)])
	first.rebind_track(first.track, first._head, true)
	var short_curve := Curve2D.new()
	short_curve.bake_interval = 4
	short_curve.add_point(Vector2(100, 100))
	short_curve.add_point(Vector2(220, 100))
	var short_track = _add_curve(short_curve)
	var compressed := Main.Train.new()
	compressed.setup(short_track, Color("8e5ea2"), 3)
	compressed.restore_parked(0, -1, 1, 40)
	_world._train_layer.add_child(compressed)
	_world._trains.append(compressed)
	compressed.set_process(false)
	_world._color_i += 1
	var bezier := Curve2D.new()
	bezier.bake_interval = 4
	bezier.add_point(Vector2(900, 150), Vector2.ZERO, Vector2(40, -80))
	bezier.add_point(Vector2(1100, 250), Vector2(-40, -90))
	_add_curve(bezier)
	_world._pan_world(Vector2(111, -65))
	_world._zoom_at(Vector2(680, 300), 1.45)
	_world._station.automatic_departure = true
	_world._set_season("autumn")
	_world._set_weather("rain")
	_world._set_evening(true)
	_world._set_appearance("dark")
	_world._set_music_volume(0.23)
	_world._set_music(false)
	_world._toolbar.activate(Action.BATTERY)
	_check(_world.battery_saver and Engine.max_fps == 30 and _world._toolbar._buttons[Action.BATTERY].selected, "Battery saver button caps frames at 30 and shows as selected")
	_world._toolbar.activate(Action.BATTERY)
	_check(not _world.battery_saver and Engine.max_fps == 0 and not _world._toolbar._buttons[Action.BATTERY].selected, "Battery saver turns off again")
	_world._toolbar.activate(Action.BATTERY)
	_world._roads.paths = [PackedVector2Array([Vector2(200, -150), Vector2(1000, -150)]), PackedVector2Array([Vector2(600, -250), Vector2(600, -50)])]
	_world._roads.refresh()
	_world._traffic.set_process(false)
	_world._place_car(Vector2(400, -137))
	var saved_car = _world._cars[0]
	for i in 360:
		_world._traffic.step(1.0 / 60)
		if not saved_car.turn.is_empty() and saved_car.turn.distance > 8: break
	var expected := Store.capture(_world)
	expected.landscape = [[-4, 5, "forest"], [7, -9, "field"]]
	_world._landscape.cells = {Vector2i(-4, 5): "forest", Vector2i(7, -9): "field"}
	_check(Store.validate(expected), "Complex completed world validates")
	_check(expected.evening and expected.day_phase == "evening", "Saved world carries both the evening bool and day_phase")
	var v41_evening := expected.duplicate(true)
	v41_evening.version = 41
	v41_evening.erase("day_phase")
	v41_evening = Store._upgrade(v41_evening)
	_check(Store.validate(v41_evening) and v41_evening.day_phase == "evening", "Version-41 evening world migrates to day_phase evening")
	var v41_day := expected.duplicate(true)
	v41_day.version = 41
	v41_day.evening = false
	v41_day.erase("day_phase")
	v41_day = Store._upgrade(v41_day)
	_check(Store.validate(v41_day) and v41_day.day_phase == "day", "Version-41 day world migrates to day_phase day")
	var bad_phase := expected.duplicate(true)
	bad_phase.day_phase = "midnight"
	_check(not Store.validate(bad_phase), "Invalid day_phase is rejected")
	var inconsistent_phase := expected.duplicate(true)
	inconsistent_phase.day_phase = "night"
	inconsistent_phase.evening = false
	_check(not Store.validate(inconsistent_phase), "day_phase contradicting the evening bool is rejected")
	var evening_snapshot := Main.HistoryState.capture(_world)
	_world._set_day_phase("night")
	_check(_world._day_phase == "night" and _world._evening and Store.capture(_world).day_phase == "night", "Night phase saves while the evening bool stays true for old readers")
	var night_snapshot := Main.HistoryState.capture(_world)
	Main.HistoryState.apply(_world, evening_snapshot)
	_check(_world._day_phase == "evening", "Undo snapshot restores the evening phase")
	Main.HistoryState.apply(_world, night_snapshot)
	_check(_world._day_phase == "night", "Redo snapshot restores the night phase")
	_world._set_day_phase("evening")
	_check(expected.tracks.size() == 4 and _world._track_layer.get_child_count() > 4, "Snapshot excludes hidden history paths")
	_check(expected.cargo[0].parent == "wagon" and expected.cargo[1].parent == "ground" and expected.cargo[2].parent == "station", "Snapshot retains all cargo parent types")
	_check(_world._save_world() == OK and FileAccess.file_exists(path), "Save creates primary JSON file")
	_check(Store.load_world(path).status == "loaded", "Written JSON can be read and validated")
	var pose := _poses()
	TestSupport.settle_animations(self)
	await _screenshot("before")
	await _fresh_world(path)
	var actual := Store.capture(_world)
	_check(not actual.has("music_enabled") and not actual.has("music_volume") and not actual.has("playlist_id"), "The shared world snapshot carries no audio settings")
	_check(not _world._soundscape.enabled and _world._toolbar._music.icon_action == Action.MUSIC_OFF, "Actual JSON restart keeps music off from audio.cfg and shows the crossed-out note")
	_check(is_equal_approx(_world._soundscape.volume, 0.23) and is_equal_approx(float(_world._audio.values.music_volume), 0.23), "Actual JSON restart restores the independent music volume from audio.cfg")
	# Night through a real disk round trip + undo/redo traversal in the
	# reloaded world (beyond the in-memory HistoryState checks above).
	_check(_world._day_phase == "evening", "Reloaded world keeps the saved evening phase")
	_world.record_object_history = true
	_world._set_day_phase("night")
	_check(_world._day_phase == "night" and _world._evening, "Loaded world switches to night (evening bool stays true)")
	_check(_world._save_world() == OK, "Night world saves to disk")
	_check(Store.load_world(path).data.day_phase == "night", "Night phase survives the JSON round trip")
	_world._undo_last_track()
	_check(_world._day_phase == "evening", "Undo in the loaded world returns to evening")
	_world._redo_last_action()
	_check(_world._day_phase == "night", "Redo in the loaded world returns to night")
	_world._set_day_phase("evening")
	_check(_world._save_world() == OK, "Evening restored and saved again for the checks below")
	# II-C: Morning phase, v43 day fields, migration and validation.
	_world._set_day_phase("morning")
	_check(_world._day_phase == "morning" and _world._evening and _world.world_state.lights_on, "Manual Morning keeps lamps burning like Evening")
	_check(not _world._day_auto, "Manual Morning leaves automatic mode off")
	var morning_saved := Store.capture(_world)
	_check(int(morning_saved.version) == Store.VERSION and morning_saved.day_phase == "morning" and morning_saved.evening == true
		and morning_saved.day_auto == false and int(morning_saved.day_auto_minutes) == 20 and morning_saved.has("day_progress"), "Current snapshot carries the day choice fields and day_progress")
	var history_snapshot := Main.HistoryState.capture(_world)
	_check(not history_snapshot.has("day_progress"), "Undo snapshots never carry day_progress")
	var v42_world := morning_saved.duplicate(true)
	v42_world.version = 42
	v42_world.erase("day_auto")
	v42_world.erase("day_auto_minutes")
	v42_world.erase("day_progress")
	v42_world = Store._upgrade(v42_world)
	_check(Store.validate(v42_world) and int(v42_world.version) == Store.VERSION and v42_world.day_auto == false
		and int(v42_world.day_auto_minutes) == 20 and is_equal_approx(float(v42_world.day_progress), 0.176), "Version-42 Morning migrates to v43 defaults with the phase anchor progress")
	var v42_night := morning_saved.duplicate(true)
	v42_night.version = 42
	v42_night.day_phase = "night"
	v42_night.erase("day_auto")
	v42_night.erase("day_auto_minutes")
	v42_night.erase("day_progress")
	v42_night = Store._upgrade(v42_night)
	_check(Store.validate(v42_night) and is_equal_approx(float(v42_night.day_progress), 0.943), "Version-42 Night migrates with the night anchor progress")
	var v42_day := morning_saved.duplicate(true)
	v42_day.version = 42
	v42_day.day_phase = "day"
	v42_day.evening = false
	v42_day.erase("day_auto")
	v42_day.erase("day_auto_minutes")
	v42_day.erase("day_progress")
	v42_day = Store._upgrade(v42_day)
	_check(Store.validate(v42_day) and is_equal_approx(float(v42_day.day_progress), 0.36), "Version-42 Day migrates with the day anchor progress")
	var v42_evening := morning_saved.duplicate(true)
	v42_evening.version = 42
	v42_evening.day_phase = "evening"
	v42_evening.evening = true
	v42_evening.erase("day_auto")
	v42_evening.erase("day_auto_minutes")
	v42_evening.erase("day_progress")
	v42_evening = Store._upgrade(v42_evening)
	_check(Store.validate(v42_evening) and is_equal_approx(float(v42_evening.day_progress), 0.716), "Version-42 Evening migrates with the evening anchor progress")
	for change in [["day_auto", "yes"], ["day_auto_minutes", 15], ["day_auto_minutes", 20.5], ["day_progress", 1.0], ["day_progress", -0.1], ["day_progress", "soon"], ["day_progress", NAN]]:
		var broken_day: Dictionary = morning_saved.duplicate(true)
		broken_day[change[0]] = change[1]
		_check(not Store.validate(broken_day), "Malformed day-cycle value is rejected: %s=%s" % [change[0], str(change[1])])
	var inconsistent_morning: Dictionary = morning_saved.duplicate(true)
	inconsistent_morning.evening = false
	_check(not Store.validate(inconsistent_morning), "Morning contradicting the saved evening bool is rejected")
	# Automatic mode: progress advances, but minutes of it create no
	# history steps and no save requests; an undo of another step keeps
	# the derived phase, while explicit day choices stay undoable.
	_world._set_day_phase("day")
	_world.set_day_auto(true, 20)
	_check(_world._day_auto and _world._day_auto_minutes == 20, "Automatic day mode switches on at twenty minutes")
	var progress_before := _world._day_progress
	_world._history.clear()
	_world._redo_stack.clear()
	_world._save_dirty = false
	_world.advance_day_clock(300.0)
	_check(absf(_world._day_progress - fposmod(progress_before + 0.25, 1.0)) < 0.000001, "Automatic clock advances day_progress by elapsed day share")
	_check(_world._history.is_empty(), "Minutes of automatic day create no history steps")
	_check(not _world._save_dirty, "Minutes of automatic day request no save")
	_world.advance_day_clock(300.0)
	var phase_after_auto := _world._day_phase
	_world._set_weather("rain")
	_world.advance_day_clock(240.0)
	var live_phase := _world._day_phase
	_world._undo_last_track()
	_check(_world._day_phase == live_phase and _world._day_auto, "Undo of a non-day step keeps the live automatic phase (was %s, live %s)" % [phase_after_auto, live_phase])
	_world._set_day_phase("night")
	_check(not _world._day_auto and _world._day_phase == "night", "Picking a phase by hand leaves automatic mode")
	_world._undo_last_track()
	_check(_world._day_auto and _world._day_phase == live_phase, "Undo restores the automatic choice and its phase")
	_world._redo_last_action()
	_check(not _world._day_auto and _world._day_phase == "night", "Redo restores the manual night choice")
	_world.set_day_auto(true, 40)
	_world.advance_day_clock(120.0)
	var auto_progress := _world._day_progress
	var auto_phase := _world._day_phase
	_check(_world._save_world() == OK, "Automatic day world saves to disk")
	await _fresh_world(path)
	_check(_world._day_auto and _world._day_auto_minutes == 40 and absf(_world._day_progress - auto_progress) < 0.01, "Reloaded world keeps automatic mode, speed and day_progress (live clock may drift a frame or two)")
	_world._refresh_day_light(true)
	var reload_floor: Array = _world.sky_state.time._cycle_floor
	var reload_base: Array = _world.sky_state.time._base_civil_date(_world._season, _world._season_auto, _world._season_progress_for_sky())
	_check(_world._day_phase == auto_phase and reload_floor == reload_base, "Reloaded automatic world keeps its phase and re-derives the cycle floor from the seasonal date (%s vs %s, floor %s)" % [_world._day_phase, auto_phase, str(reload_floor)])
	_world.record_object_history = true
	_world._set_day_phase("evening")
	_check(_world._save_world() == OK, "Manual evening after the automatic checks saves again")
	_world.record_object_history = false
	_world._history.clear()
	_world._redo_stack.clear()
	_world._update_history_buttons()
	var old_volume := expected.duplicate(true)
	old_volume.version = 21
	old_volume.erase("music_volume")
	old_volume = Store._upgrade(old_volume)
	_check(Store.validate(old_volume) and old_volume.music_volume == Main.Soundscape.DEFAULT_VOLUME, "Older saves retain previous listening level through default volume")
	for value in [-0.1, 1.1, "loud"]:
		var invalid_volume := expected.duplicate(true)
		invalid_volume.music_volume = value
		_check(not Store.validate(invalid_volume), "Out-of-range or malformed music volume is rejected")
	_check(actual.battery_saver and _world.battery_saver and Engine.max_fps == 30 and _world._toolbar._buttons[Action.BATTERY].selected, "Actual JSON restart keeps the battery saver")
	var old_battery := expected.duplicate(true)
	old_battery.erase("battery_saver")
	_check(Store.validate(old_battery), "Saves without the battery saver remain valid")
	var invalid_battery := expected.duplicate(true)
	invalid_battery.battery_saver = "yes"
	_check(not Store.validate(invalid_battery), "Battery saver rejects non-boolean save values")
	Engine.max_fps = 0  # Remaining checks need not wait for capped frames.
	var old_music := expected.duplicate(true)
	old_music.version = 16
	old_music.erase("music_enabled")
	old_music = Store._upgrade(old_music)
	_check(Store.validate(old_music) and old_music.music_enabled, "Version-sixteen save receives default music preference without changing scene")
	var invalid_music := expected.duplicate(true)
	invalid_music.music_enabled = "on"
	_check(not Store.validate(invalid_music), "Music preference rejects non-boolean save values")
	_check(_world._cars.size() == 1 and _world._cars[0].position.distance_to(Vector2(expected.cars[0].position[0], expected.cars[0].position[1])) < 0.01 and not _world._cars[0].turn.is_empty(), "Actual restart restores car at exact position midway through junction turn")
	var parked_car: Vector2 = _world._cars[0].position
	_world._traffic.step(0.25)
	_check(_world._cars[0].stopped and _world._cars[0].position == parked_car, "Loaded cars wait for tap without losing pending turn")
	_check(_same(actual.roads, expected.roads) and _world._roads.network.nodes.any(func(node): return node.ports.size() == 4), "Actual restart restores roads and rebuilds connected two-way junction graph")
	_check(_world._tracks.size() == 4 and _world._trains.size() == 4 and _world._cargo.size() == 5, "Restart restores all active objects")
	_check(Store.encode(actual.tracks) == Store.encode(expected.tracks), "Restart preserves exact curves, handles and closed flags without smoothing")
	_check(_same(actual.trains, expected.trains), "Restart preserves wagon counts, spacing, orientation, direction, head and colors")
	_check(_same(actual.stations, expected.stations) and _same(actual.cargo, expected.cargo), "Restart restores station binding and local cargo positions")
	_check(_world._station.automatic_departure, "Restart preserves automatic station mode while keeping loaded trains parked")
	var old_station_sizes := expected.duplicate(true)
	old_station_sizes.version = 12
	for record in old_station_sizes.stations: record.erase("small")
	old_station_sizes = Store._upgrade(old_station_sizes)
	_check(Store.validate(old_station_sizes) and old_station_sizes.stations.all(func(record): return record.small == false), "Version-twelve stations migrate to original large size")
	var small_station_data := expected.duplicate(true)
	small_station_data.stations[0].small = true
	var station_sizes_path := _directory.path_join("small-station.json")
	_check(Store.save_world(station_sizes_path, small_station_data) == OK and Store.load_world(station_sizes_path).data.stations[0].small, "Actual JSON preserves small station size")
	small_station_data.stations[0].small = "small"
	_check(not Store.validate(small_station_data), "Station size flag rejects invalid type")
	var house_data := expected.duplicate(true)
	var road_data := expected.duplicate(true)
	var old_cars := expected.duplicate(true)
	old_cars.version = 15
	old_cars.erase("cars")
	old_cars = Store._upgrade(old_cars)
	_check(Store.validate(old_cars) and old_cars.cars.is_empty() and _same(old_cars.roads, expected.roads), "Version-fifteen worlds keep roads and gain no cars during migration")
	for random_seed in [100000001, 2147483646, 2147483647]:
		var seeded_car := expected.duplicate(true)
		seeded_car.cars[0].choice = random_seed
		var seed_path := _directory.path_join("car-seed.json")
		var saved := Store.save_world(seed_path, seeded_car) == OK
		var restored := Store.load_world(seed_path)
		_check(saved and restored.status == "loaded" and restored.data.cars[0].choice == random_seed, "Actual JSON round trip preserves full-range car random seed")
	for bad_car in [{"road": 999}, {"offset": 999999}, {"direction": 0}, {"color": [2, 0, 0, 1]}, {"turn": {"distance": 2}}, {"position": ["bad", 2]}, {"choice": -1}, {"choice": 1.5}, {"choice": 2147483648}]:
		var invalid_car := expected.duplicate(true)
		invalid_car.cars[0].merge(bad_car, true)
		_check(not Store.validate(invalid_car), "Malformed car state and dangling road references are rejected")
	road_data.roads = [[[200, 300], [1100, 300]], [[600, 150], [600, 550]]]
	var road_path := _directory.path_join("roads.json")
	_check(Store.save_world(road_path, road_data) == OK and _same(Store.load_world(road_path).data.roads, road_data.roads), "Actual JSON round trip preserves intersecting roads without graph proxies")
	var old_roads := expected.duplicate(true)
	old_roads.version = 14
	old_roads.erase("roads")
	old_roads = Store._upgrade(old_roads)
	_check(Store.validate(old_roads) and old_roads.roads.is_empty(), "Version-fourteen worlds gain no roads during migration")
	for invalid_roads in [null, [[[0, 0]]], [[[0, 0], ["bad", 2]]], [[[0, 0], [300000, 0]]], [[[0, 0], [0, 0]]]]:
		road_data.roads = invalid_roads
		_check(not Store.validate(road_data), "Malformed, degenerate or oversized road geometry is rejected")
	var water_data := expected.duplicate(true)
	water_data.streams = [[[700, -150], [700, 230], [720, 560]]]
	var water_path := _directory.path_join("streams.json")
	_check(Store.save_world(water_path, water_data) == OK and _same(Store.load_world(water_path).data.streams, water_data.streams), "Actual JSON round trip preserves stream geometry")
	var old_water := expected.duplicate(true)
	old_water.version = 13
	old_water.erase("streams")
	old_water = Store._upgrade(old_water)
	_check(Store.validate(old_water) and old_water.streams.is_empty(), "Version-thirteen worlds acquire no new water during migration")
	water_data.streams = [[[0, 0]]]
	_check(not Store.validate(water_data), "Single-point water path is rejected")
	water_data.streams = [[[0, 0], ["bad", 10]]]
	_check(not Store.validate(water_data), "Malformed water coordinates are rejected")
	water_data.streams = [[[0, 0], [300000, 0]]]
	_check(not Store.validate(water_data), "Water geometry has a bounded total length")
	for kind in Main.RailFeature.HouseArt.KINDS:
		house_data.features.append({"kind": kind, "position": [-345, 230], "rotation": 0.63, "track": -1, "offset": 0, "length": 80})
	var house_path := _directory.path_join("houses.json")
	_check(Store.save_world(house_path, house_data) == OK, "House variants write to isolated JSON file")
	var houses_reload := Store.load_world(house_path)
	_check(is_equal_approx(houses_reload.data.features[-1].rotation, 0.63), "Actual JSON round trip preserves house rotation")
	_check(houses_reload.status == "loaded" and houses_reload.data.features.slice(-3).map(func(record): return record.kind) == ["cottage", "townhouse", "farm"] and _same(houses_reload.data.features[-1].position, [-345, 230]), "Actual JSON round trip preserves house variants and signed coordinates")
	var legacy_houses := expected.duplicate(true)
	legacy_houses.version = 11
	legacy_houses = Store._upgrade(legacy_houses)
	_check(Store.validate(legacy_houses) and _same(legacy_houses.features, expected.features), "Version-eleven worlds upgrade without adding or changing scenery")
	house_data.features[-1].kind = "unknown-building"
	_check(not Store.validate(house_data), "Unknown house or scenery type is rejected")
	_check(_world._season == "autumn" and _world._evening and _world._appearance.mode == "dark", "Actual JSON restart preserves season, evening and appearance override")
	var old_environment := expected.duplicate(true)
	old_environment.version = 10
	old_environment.erase("season")
	old_environment.erase("appearance")
	old_environment = Store._upgrade(old_environment)
	_check(Store.validate(old_environment) and old_environment.season == "summer" and old_environment.appearance == "auto" and old_environment.evening, "Version-ten worlds migrate to summer and automatic appearance without changing evening")
	_check(_world._weather == "rain" and _world._weather_effects.kind == "rain", "Actual JSON restart restores weather renderer and selected weather")
	var old_weather := expected.duplicate(true)
	old_weather.version = 19
	old_weather.erase("weather")
	old_weather = Store._upgrade(old_weather)
	_check(Store.validate(old_weather) and old_weather.weather == "clear" and _same(old_weather.cars, expected.cars), "Version-nineteen worlds gain clear weather without changing road vehicles")
	var dry_bridge := expected.duplicate(true)
	dry_bridge.features.append({"kind": "bridge", "position": [600, 430], "rotation": 0, "track": 0, "offset": 400, "length": 120, "creates_water": false})
	var bridge_path := _directory.path_join("dry-bridge.json")
	_check(Store.save_world(bridge_path, dry_bridge) == OK and Store.load_world(bridge_path).data.features[-1].creates_water == false, "Actual JSON preserves dry bridge span without inventing legacy water")
	var old_bridge := dry_bridge.duplicate(true)
	old_bridge.version = 20
	old_bridge.features[-1].erase("creates_water")
	old_bridge = Store._upgrade(old_bridge)
	_check(Store.validate(old_bridge) and old_bridge.features[-1].creates_water == true, "Version-twenty bridge migration preserves its original decorative stream")
	dry_bridge.features[-1].creates_water = "no"
	_check(not Store.validate(dry_bridge), "Malformed bridge water policy is rejected")
	for key in ["season", "appearance", "weather"]:
		var invalid_environment := expected.duplicate(true)
		invalid_environment[key] = "unknown"
		_check(not Store.validate(invalid_environment), "Unknown environment preference is rejected: " + key)
	var legacy := expected.duplicate(true)
	_check(_world._landscape.cells == {Vector2i(-4, 5): "forest", Vector2i(7, -9): "field"}, "Actual restart restores signed landscape coordinates and types")
	var old_landscape := expected.duplicate(true)
	old_landscape.version = 9
	old_landscape.erase("landscape")
	old_landscape = Store._upgrade(old_landscape)
	_check(Store.validate(old_landscape) and old_landscape.landscape.is_empty(), "Version-nine worlds migrate to original meadow")
	for invalid_cells in [[[0.5, 0, "forest"]], [[0, 0, "ocean"]], [[0, 0, "forest"], [0, 0, "field"]], [[0, 0]], [[INF, 0, "field"]]]:
		var invalid_terrain := expected.duplicate(true)
		invalid_terrain.landscape = invalid_cells
		_check(not Store.validate(invalid_terrain), "Malformed or duplicate landscape cells are rejected before restore")
	legacy.version = 5
	legacy.stations[0].erase("automatic_departure")
	var upgraded := Store._upgrade(legacy)
	_check(Store.validate(upgraded) and not upgraded.stations[0].automatic_departure, "Version-five saves migrate to manual station mode")
	var invalid_mode := expected.duplicate(true)
	invalid_mode.stations[0].automatic_departure = "true"
	_check(not Store.validate(invalid_mode), "Save validation rejects a nonboolean station mode")
	var old_colors := expected.duplicate(true)
	old_colors.version = 6
	for record in old_colors.cargo: record.erase("color")
	old_colors = Store._upgrade(old_colors)
	_check(Store.validate(old_colors) and Color(old_colors.cargo[0].color[0], old_colors.cargo[0].color[1], old_colors.cargo[0].color[2]) == Color("648fc0"), "Version-six cargo migrates with original blue passenger color")
	var invalid_color := expected.duplicate(true)
	invalid_color.cargo[0].color = [0.5, 0.5, 2.0, 1.0]
	_check(not Store.validate(invalid_color), "Save validation rejects passenger color components outside range")
	var legacy_people := expected.duplicate(true)
	legacy_people.version = 7
	legacy_people.cargo.append({"parent": "ground", "position": [700, 140], "person": true, "color": [0.2, 0.7, 0.3, 1.0]})
	for record in legacy_people.cargo: record.erase("character")
	legacy_people = Store._upgrade(legacy_people)
	_check(Store.validate(legacy_people) and legacy_people.cargo[-1].character == "person" and legacy_people.cargo[-1].color == [0.2, 0.7, 0.3, 1.0] and legacy_people.cargo[0].character == "", "Version-seven saves migrate people and crates without changing clothing color")
	var animals := expected.duplicate(true)
	for kind in ["person", "cat", "dog", "turtle", "deer", "rabbit", "snowman"]:
		animals.cargo.append({"parent": "ground", "position": [700, 140], "person": kind == "person", "character": kind, "color": [0.2, 0.7, 0.3, 1.0]})
	var animal_path := _directory.path_join("characters.json")
	_check(Store.save_world(animal_path, animals) == OK, "Animal passenger snapshot writes to isolated save directory")
	var animal_reload := Store.load_world(animal_path)
	_check(animal_reload.status == "loaded" and animal_reload.data.cargo.slice(-7).map(func(record): return record.character) == ["person", "cat", "dog", "turtle", "deer", "rabbit", "snowman"], "Actual JSON round trip preserves all passenger species, Sněhošlápek included")
	var old_rabbit := expected.duplicate(true)
	old_rabbit.version = 8
	old_rabbit.features.append({"kind": "animal", "position": [345, 230], "rotation": 0.0, "track": -1, "offset": 0.0, "length": 80.0})
	var rabbit_path := _directory.path_join("legacy-rabbit.json")
	_write_text(rabbit_path, JSON.stringify(old_rabbit))
	var rabbit_reload := Store.load_world(rabbit_path)
	_check(rabbit_reload.status == "loaded" and _same(rabbit_reload.data.features, expected.features) and rabbit_reload.data.cargo[-1].character == "rabbit" and _same(rabbit_reload.data.cargo[-1].position, [345, 230]) and rabbit_reload.data.cargo[-1].parent == "ground", "Loading version-eight scenery rabbit migrates it to passenger at original position")
	var invalid_character := expected.duplicate(true)
	invalid_character.cargo[0].character = "unknown-animal"
	_check(not Store.validate(invalid_character), "Unknown passenger kind is rejected safely")
	invalid_character.cargo[0].character = "cat"
	invalid_character.cargo[0].person = true
	_check(not Store.validate(invalid_character), "Conflicting person flag and animal kind are rejected")
	_check(_same(actual.camera, expected.camera) and actual.color_index == expected.color_index, "Restart restores camera, zoom and next train color")
	_check(_world._history.is_empty() and _world._toolbar._buttons[Action.UNDO].disabled, "Restart begins with empty disabled undo history")
	_check(_poses_match(pose), "Restart does not shift cars, including reversed, wrapped and compressed formations")
	var all_parked := true
	for train in _world._trains:
		all_parked = all_parked and train.stopped and not train.editing
		train._process(10)
	_check(all_parked and _poses_match(pose), "Loaded trains stay parked until child starts them")
	_check(_world._trains[0].cars[1].load_item == _world._cargo[0], "Restored wagon owns its actual cargo node")
	_check(_world._trains[0].station_offset >= 0 and _world._trains[2].station_offset < 0, "Restart rebuilds station stops only on attached route")
	TestSupport.settle_animations(self)
	await _screenshot("after")
	var saved_text := FileAccess.get_file_as_string(path)
	_mouse(true, _screen(_world._cargo[0].global_position))
	_motion(_screen(Vector2(900, 500)))
	_check(_world._save_world() == ERR_BUSY and FileAccess.get_file_as_string(path) == saved_text, "Active cargo drag cannot enter save")
	_world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(_world._dragged_cargo == null and _world._cargo[0].get_parent() == _world._trains[0].cars[1], "Backgrounding cancels drag back into wagon")
	_check(_same(Store.load_world(path).data.cargo, expected.cargo), "Background save retains committed cargo placement")
	var bad := expected.duplicate(true)
	bad.trains[0].track = 999
	_check(not Store.validate(bad) and Store.save_world(path, bad) == ERR_INVALID_DATA, "Dangling track reference is rejected before writing")
	_check(FileAccess.get_file_as_string(path) == saved_text, "Invalid snapshot cannot overwrite valid save")
	bad = expected.duplicate(true)
	bad.cargo.append(bad.cargo[0].duplicate(true))
	_check(not Store.validate(bad), "Duplicate wagon occupancy is rejected")
	bad = expected.duplicate(true)
	bad.cargo[0].wagon = 0
	_check(not Store.validate(bad), "Locomotive cannot own restored cargo")
	bad = expected.duplicate(true)
	bad.trains[3].spacing = 64
	_check(not Store.validate(bad), "Formation that does not fit open path is rejected")
	_check(Store.validate(_tail_fit_document(expected, [120.0], 128.0)), "Tail exactly at the end behind one switch fits")
	_check(Store.validate(_tail_fit_document(expected, [80.0, 40.0], 128.0)), "Tail exactly at the end behind two switches fits")
	_check(not Store.validate(_tail_fit_document(expected, [120.0], 127.99)), "Tail 0.01 beyond the end behind one switch is rejected")
	_check(Store.validate(_tail_fit_document(expected, [8.0, 48.0], 0.0, -1.0)), "Tail exactly at the end behind two switches fits facing -1")
	_check(Store.validate(_tail_fit_review_document(expected)), "Tail needing 0.0015 after a switch near a dead end fits")
	bad = expected.duplicate(true)
	bad.camera.position[0] = NAN
	_check(not Store.validate(bad), "Nonfinite camera position is rejected")
	bad = expected.duplicate(true)
	bad.tracks[0].closed = true
	_check(not Store.validate(bad), "Nonclosing curve cannot claim to be a loop")
	bad = expected.duplicate(true)
	bad.stations = []
	_check(not Store.validate(bad), "Station cargo cannot reference absent station")
	bad = expected.duplicate(true)
	bad.tracks[0].points[0] = [1, 2]
	_check(not Store.validate(bad), "Malformed curve point is rejected safely")
	bad = expected.duplicate(true)
	bad.trains[0].head = -100
	_check(not Store.validate(bad), "Train head outside curve is rejected")
	bad = expected.duplicate(true)
	bad.tracks[0].points[1][0] = 100000000.0
	_check(not Store.validate(bad), "Huge corrupt segment is rejected before expensive native curve baking")

	# Platná předchozí verze se zachová a porušený primární soubor ji nezničí.
	var backup_path := _directory.path_join("backup.json")
	_check(Store.save_world(backup_path, expected) == OK, "Initial atomic save succeeds")
	var next := expected.duplicate(true)
	next.camera.zoom = 0.8
	_check(Store.save_world(backup_path, next) == OK, "Replacement atomic save succeeds on existing file")
	_check(Store.load_world(backup_path).data.camera.zoom == 0.8, "Primary contains latest successful snapshot")
	_check(_same(Store.load_world(backup_path + ".bak").data, expected), "Backup contains previous valid snapshot")
	_write_text(backup_path, "{truncated")
	var recovered := Store.load_world(backup_path)
	_check(recovered.status == "loaded" and recovered.recovered and _same(recovered.data, expected), "Corrupt primary falls back to complete validated backup")
	await _fresh_world(backup_path)
	_check(_world._tracks.size() == 4 and not _world._save_blocked, "Game restores usable backup automatically")
	_check(_world._save_world() == OK and not Store.load_world(backup_path).recovered, "Next save repairs primary after recovery")
	_check(_same(Store.load_world(backup_path + ".bak").data, expected), "Recovery never rotates corrupt primary into backup")
	_write_text(backup_path + ".tmp", "incomplete")
	_check(Store.load_world(backup_path).status == "loaded", "Incomplete temporary write is ignored on restart")
	var unsupported := next.duplicate(true)
	unsupported.version = Store.VERSION + 1
	_write_text(backup_path, JSON.stringify(unsupported))
	_check(Store.load_world(backup_path).status == "unsupported", "Newer format is not silently replaced with older backup")
	await _fresh_world(backup_path)
	_check(_world._save_blocked and _world._save_world() == ERR_FILE_CORRUPT and JSON.parse_string(FileAccess.get_file_as_string(backup_path)).version == Store.VERSION + 1, "Unsupported save is preserved without overwrite")
	_check(_world._toolbar._save_notice.visible, "Unreadable save visibly explains that new changes are not saving")
	var broken_path := _directory.path_join("broken.json")
	_write_text(broken_path, "invalid")
	_write_text(broken_path + ".bak", "also invalid")
	await _fresh_world(broken_path)
	_check(_world._tracks.is_empty() and _world._save_blocked, "Unreadable files do not partially restore objects")
	_check(_world._save_world() == ERR_FILE_CORRUPT and FileAccess.get_file_as_string(broken_path) == "invalid", "Unreadable original remains available for recovery")
	_check(_world.has_method("save_blocked_reason") and _world.save_blocked_reason() == "unreadable", "Unreadable world reports permanently blocked saving")
	var midrun_path := _directory.path_join("midrun.json")
	await _fresh_world(midrun_path)
	_check(_world._save_world() == OK and FileAccess.file_exists(midrun_path), "Mid-run check world saves normally")
	_world._pan_world(Vector2(10, 5))
	_check(_world._save_world() == OK and FileAccess.file_exists(midrun_path + ".bak"), "Second save creates backup for mid-run checks")
	_check(_world.has_method("save_blocked_reason") and _world.save_blocked_reason() == "", "Normal world does not report permanently blocked saving")
	_world._pan_world(Vector2(20, 10))
	_world._autosave_world()
	_check(_world._save_job.active(), "Autosave worker is in flight before the join")
	_check(_world.has_method("finish_save_job"), "World exposes finish_save_job for the updater join")
	if _world.has_method("finish_save_job"):
		_world.finish_save_job()
	_check(not _world._save_job.active() and Store.load_world(midrun_path).status == "loaded", "finish_save_job joins the in-flight autosave")
	var midrun_backup := FileAccess.get_file_as_bytes(midrun_path + ".bak")
	var future_text := "{\"version\":%d}" % (Store.VERSION + 1)
	_write_text(midrun_path, future_text)
	_check(_world.has_method("save_blocked_reason") and _world.save_blocked_reason() == "newer_format", "Newer format appearing during play permanently blocks saving")
	_world._pan_world(Vector2(10, 5))
	_check(_world._save_world() == ERR_UNAVAILABLE, "Newer format on disk refuses overwrite with ERR_UNAVAILABLE")
	_check(FileAccess.get_file_as_string(midrun_path) == future_text and FileAccess.get_file_as_bytes(midrun_path + ".bak") == midrun_backup, "Refused save leaves newer primary and backup untouched")
	var store_probe = Store.new()
	for scenario in ["missing", "corrupt", "valid"]:
		var bak_path := _directory.path_join("future-bak-%s.json" % scenario)
		var future_bak := "{\"version\":%d,\"marker\":\"backup\"}" % (Store.VERSION + 1)
		if scenario != "missing":
			_write_text(bak_path, "invalid")
		_write_text(bak_path + ".bak", future_bak if scenario != "valid" else Store.encode(expected))
		var expected_reason := "" if scenario == "valid" else "newer_format"
		_check(store_probe.has_method("blocked_save_reason") and str(store_probe.call("blocked_save_reason", bak_path)) == expected_reason, "Backup precedence with %s primary reports %s" % [scenario, expected_reason])
		var bak_save_error := Store.save_world(bak_path, expected)
		if scenario == "valid":
			_check(bak_save_error == OK and Store.load_world(bak_path).status == "loaded", "Valid same-format backup still allows the recovery save")
		else:
			_check(bak_save_error == ERR_UNAVAILABLE and FileAccess.get_file_as_string(bak_path + ".bak") == future_bak, "Newer backup refuses the save and stays untouched")
			_check(FileAccess.file_exists(bak_path) == (scenario == "corrupt"), "Refused save over newer backup creates no fresh primary")
	_check(Store.save_world(_directory.path_join("missing/world.json"), expected) != OK, "Write failure reports error instead of success")
	_check(Store.load_world(path).status == "loaded", "Failure elsewhere cannot damage existing world")

	# Běžné ukládání po akci, pohyb kamery a zrušení nedokončených náhledů.
	var auto_path := _directory.path_join("auto.json")
	await _fresh_world(auto_path)
	_check(not _world._toolbar._save_notice.visible, "Normal fresh world has no save warning")
	_line(Vector2(200, 350), Vector2(800, 350))
	var first_saved: bool = await _await_saved_snapshot(auto_path, func(data): return data.get("tracks", []).size() == 1)
	_check(first_saved, "Completed input automatically saves without explicit save call")
	_world._pan_world(Vector2(130, -40))
	_world._zoom_at(Vector2(600, 300), 1.3)
	var expected_camera: Dictionary = Store.capture(_world).camera
	_world._checkpoint_timer.wait_time = 0.1
	_world._checkpoint_timer.start()
	var camera_saved: bool = await _await_saved_snapshot(auto_path, func(data): return _same(data.get("camera"), expected_camera))
	_world._checkpoint_timer.stop()
	_check(camera_saved, "Camera-only changes use the periodic checkpoint")
	saved_text = FileAccess.get_file_as_string(auto_path)
	_mouse(true, _screen(Vector2(300, 200)))
	_motion(_screen(Vector2(750, 200)))
	_check(_world._save_world() == ERR_BUSY and FileAccess.get_file_as_string(auto_path) == saved_text, "Unfinished drawing is never saved")
	_world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var pause_data: Dictionary = Store.load_world(auto_path).get("data", {})
	_check(_world._drawing == null and pause_data.get("tracks", []).size() == 1, "Android pause cancels drawing before final save")
	await _click_tool(Action.ERASE)
	_mouse(true, _screen(Vector2(600, 350)))
	_motion(_screen(Vector2(700, 350)))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	var focus_tracks: Array = Store.load_world(auto_path).get("data", {}).get("tracks", [])
	var live_tracks: Array = Store.capture(_world).tracks
	_check(not _world._erasing and focus_tracks.size() == 1 and not live_tracks.is_empty() and _same(focus_tracks[0], live_tracks[0]), "Focus loss cancels entire erase preview before saving")
	_world.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_world.set_simulation_paused(false)
	await _place_train(Vector2(500, 350))
	var live_train = _world._trains[0] if not _world._trains.is_empty() else null
	var train_created: bool = live_train != null
	var train_baseline_saved := false
	var placed_head := 0.0
	if train_created:
		# Let the placement edit's own debounce save land first, so the
		# only writer that can persist the manual motion below is the
		# periodic checkpoint.
		train_baseline_saved = await _await_saved_snapshot(auto_path, func(data): return data.get("trains", []).size() == 1)
		placed_head = float(live_train._head)
	var train_moved := false
	var expected_head := placed_head
	if train_created and train_baseline_saved:
		live_train.honk()
		live_train._process(0.5)
		expected_head = float(live_train._head)
		train_moved = absf(expected_head - placed_head) > 0.001
	var train_checkpoint_saved := false
	if train_moved:
		_world._checkpoint_timer.wait_time = 0.1
		_world._checkpoint_timer.start()
		train_checkpoint_saved = await _await_saved_snapshot(auto_path, func(data): return data.get("trains", []).size() == 1 and absf(float(data.trains[0].get("head", 0.0)) - expected_head) < 0.001)
		_world._checkpoint_timer.stop()
	_check(train_created and train_baseline_saved and train_moved and train_checkpoint_saved, "Periodic checkpoint captures train progress even without input")
	await _click_tool(Action.TRACK)
	_world._undo_last_track()
	_check(_world._save_world() == OK and Store.load_world(auto_path).data.tracks.is_empty(), "Deleting last railway saves a valid empty world")
	await _fresh_world(auto_path)
	_check(_world._tracks.is_empty() and _world._trains.is_empty(), "Valid empty primary does not resurrect older backup")
	_world.save_path = _directory.path_join("missing/retry.json")
	_check(_world._save_world() != OK and _world._toolbar._save_notice.visible, "Runtime save failure is visible and leaves game open")
	_world.save_path = auto_path
	_check(_world._save_world() == OK and not _world._toolbar._save_notice.visible, "Successful retry clears save failure notice")
	var detached := expected.duplicate(true)
	detached.stations[0].track = -1
	var detached_path := _directory.path_join("detached.json")
	_check(Store.save_world(detached_path, detached) == OK, "Unbound station snapshot remains valid")
	await _fresh_world(detached_path)
	_check(_world._station.attached_track == null and _world._cargo.size() == 5, "Unbound station and its cargo restore without recreating rails")
	await _click_tool(Action.TRACK)
	_world._pan_world(Vector2(-1500, 0))
	_line(Vector2(1500, 300), Vector2(1900, 300))
	_check(_world._save_world() == OK and Store.load_world(detached_path).data.tracks.size() == 5, "Building and saving continue after restore")

	# Samostatný proces skutečně projde signálem zavření okna a teprve pak skončí.
	var close_path := _directory.path_join("close.json")
	var output: Array = []
	var exit_code := OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", _directory.path_join("close.log"), "--script", "res://tests/world_store_test.gd", "--", "--close-probe=" + close_path]), output, true)
	_check(exit_code == 0 and FileAccess.file_exists(close_path), "Window close saves before separate process exits")
	var closed := Store.load_world(close_path)
	_check(closed.status == "loaded" and closed.data.tracks.size() == 1 and closed.data.camera.zoom > 1.4, "Closed process leaves complete world and camera for next launch")

	var reset_path := _directory.path_join("reset.json")
	await _fresh_world(reset_path)
	_line(Vector2(200, 350), Vector2(900, 350))
	await _place_train(Vector2(600, 350))
	_world._save_world()
	await _click_tool(Action.RESET)
	await process_frame
	await process_frame
	await _click_tool(Action.CONFIRM_RESET)
	await _await_autosaves()
	var reset_data := Store.load_world(reset_path)
	_check(reset_data.status == "loaded" and reset_data.data.tracks.is_empty() and reset_data.data.trains.is_empty(), "Confirmed reset autosaves an empty world")
	_world._undo_last_track()
	await _await_autosaves()
	_check(Store.load_world(reset_path).data.trains.size() == 1, "Undo reset autosaves restored railway")
	await _click_tool(Action.RESET)
	await process_frame
	await _click_tool(Action.CONFIRM_RESET)
	await create_timer(0.4).timeout
	await _fresh_world(reset_path)
	_check(_world._tracks.is_empty() and _world._trains.is_empty() and _world._camera.position == Vector2.ZERO, "Restart after reset stays empty despite previous world backup")
	var generated_path := _directory.path_join("generated.json")
	await _fresh_world(generated_path)
	_world._reset_world(true)
	var generated := Store.capture(_world)
	_check(_world._save_world() == OK and generated.version == Store.VERSION and generated.generated_ground and not generated.lakes.is_empty(), "Generated landscape and lakes save to isolated real JSON")
	await _fresh_world(generated_path)
	var restarted := Store.capture(_world)
	_check(_same(generated.landscape, restarted.landscape) and _same(generated.streams, restarted.streams) and _same(generated.lakes, restarted.lakes) and restarted.generated_ground, "Actual restart preserves exact generated terrain and water without regeneration")
	var legacy_ground := generated.duplicate(true)
	legacy_ground.version = 17
	legacy_ground.erase("lakes")
	legacy_ground.erase("generated_ground")
	legacy_ground = Store._upgrade(legacy_ground)
	_check(Store.validate(legacy_ground) and legacy_ground.lakes.is_empty() and not legacy_ground.generated_ground and legacy_ground.tracks == generated.tracks, "Version seventeen migrates without adding lakes or replacing existing world")
	for malformed in [null, [], [[0, 0], [1, 1]], [[0, 0], [100, 100], [0, 100], [100, 0]], [[0, 0], [9000, 0], [0, 9000]]]:
		var invalid := generated.duplicate(true)
		invalid.lakes = [malformed]
		_check(not Store.validate(invalid), "Malformed, crossing or oversized lake shores are rejected before restore")
	var invalid_generated := generated.duplicate(true)
	invalid_generated.generated_ground = "yes"
	_check(not Store.validate(invalid_generated), "Generated-ground metadata rejects invalid type")
	var import_source := _directory.path_join("adb-import.json")
	var import_target := _directory.path_join("adb-world.json")
	Store.save_world(import_source, generated)
	await _fresh_world(import_target)
	_world._import_android_world(import_source)
	var imported := Store.load_world(import_target)
	_check(imported.status == "loaded" and _same(imported.data.lakes, generated.lakes), "ADB migration imports validated backup into missing world")
	_check(FileAccess.file_exists(import_source + ".imported") and not FileAccess.file_exists(import_source), "Successful migration retains source as imported backup")
	await _fresh_world(import_target)
	_check(_world._landscape.generated and _world._streams.lakes.size() == generated.lakes.size(), "Restart loads migrated landscape through ordinary persistence")
	var unchanged := FileAccess.get_file_as_string(import_target)
	Store.save_world(import_source, generated)
	_world._import_android_world(import_source)
	_check(FileAccess.get_file_as_string(import_target) == unchanged and FileAccess.file_exists(import_source), "Pending import never overwrites existing world")
	var bad_import := _directory.path_join("bad-adb-import.json")
	var bad_file := FileAccess.open(bad_import, FileAccess.WRITE)
	bad_file.store_string('{"version":999}')
	bad_file.close()
	var failed_target := _directory.path_join("failed-adb-world.json")
	await _fresh_world(failed_target)
	_world._import_android_world(bad_import)
	_check(_world._save_blocked and _world._save_world() == ERR_FILE_CORRUPT and not FileAccess.file_exists(failed_target), "Failed migration blocks empty-world autosave instead of hiding recoverable backup")
	_check(FileAccess.file_exists(bad_import), "Failed migration keeps original backup untouched")
	await _background_saves()
	await _background_saves_last_edit()
	await _autosave_frequency()
	await _shortened_switch_save()
	await _tail_exact_live_save()
	await _bus_save()
	await _manual_bus_autosave()
	await _service_bay_saves()
	await _flatbed_save()
	await _warehouse_save()
	await _terminal_save()
	await _playground_save()
	await _christmas_save()
	await _season_auto_save()
	await _walk_goal_capture()
	await _garden_save()
	await _save_history_parity()
	await _train_transfer_save()
	await _canonical_road_save()
	await _road_sign_save()
	await _traffic_light_save()
	await _mud_save()
	await _bridge_post_save()
	await _road_count_restore()
	await _audio_config_checks()
	await _audio_recovery_checks()
	await _building_aids_config_checks()
	await _import_order_checks()
	await _look_save_checks()
	await _finish()


## Hudba v audio.cfg: jednorázový přenos z world.json, přednost souboru, poškozený soubor a atomický zápis.
func _audio_config_checks() -> void:
	var source := _directory.path_join("music-source.json")
	await _fresh_world(source, true, _directory.path_join("music-source.cfg"))
	_check(_world._save_world() == OK, "A world saves for the audio migration checks")
	var legacy := _directory.path_join("music-legacy.json")
	DirAccess.copy_absolute(source, legacy)
	_patch_world(legacy, {"version": 38, "music_enabled": false, "music_volume": 0.0})
	var legacy_audio := _directory.path_join("music-legacy.cfg")
	await _fresh_world(legacy, true, legacy_audio)
	_check(not _world._soundscape.enabled and is_equal_approx(_world._soundscape.volume, 0.0) and _world._audio.values.music_enabled == false and is_equal_approx(float(_world._audio.values.music_volume), 0.0), "Without audio.cfg the old world.json music settings move once, keeping off and zero")
	_check(FileAccess.file_exists(legacy_audio), "The migration writes audio.cfg beside the world")
	_world._set_music(true)
	_world._set_audio_playlist("winter")
	var config := ConfigFile.new()
	_check(config.load(legacy_audio) == OK and config.get_value("audio", "music_enabled", false) == true and config.get_value("audio", "playlist_id", "") == "winter" and not FileAccess.file_exists(legacy_audio + ".tmp"), "Changes are saved atomically into the audio section without a leftover temporary file")
	var prior := _directory.path_join("music-prior.json")
	DirAccess.copy_absolute(source, prior)
	_patch_world(prior, {"version": 38, "music_enabled": false, "music_volume": 0.9})
	var prior_audio := _directory.path_join("music-prior.cfg")
	_write_text(prior_audio, "[audio]\nmusic_enabled=true\nmusic_volume=0.4\nmusic_last_volume=0.4\n")
	await _fresh_world(prior, true, prior_audio)
	_check(_world._soundscape.enabled and is_equal_approx(_world._soundscape.volume, 0.4), "An existing audio.cfg outranks the music fields still left in world.json")
	var damaged := _directory.path_join("music-damaged.json")
	DirAccess.copy_absolute(source, damaged)
	_patch_world(damaged, {"version": 38, "music_enabled": false})
	var damaged_audio := _directory.path_join("music-damaged.cfg")
	# Wrong value types keep the file readable, so no engine parse error is logged; unreadable files fall back the same way.
	var garbage := "[audio]\nmusic_enabled=\"maybe\"\nmusic_volume=\"loud\"\nplaylist_id=42\n"
	_write_text(damaged_audio, garbage)
	await _fresh_world(damaged, true, damaged_audio)
	_check(_world._soundscape.enabled and is_equal_approx(_world._soundscape.volume, 0.5) and _world._audio.values.music_enabled == true and _world._soundscape.playlist_id == "auto", "A damaged audio.cfg falls back to the defaults and ignores the old world.json fields")
	_check(FileAccess.get_file_as_string(damaged_audio) == garbage, "A damaged audio.cfg is left as found until the player changes a setting")
	# The switch ends its own gesture: the file is written while Zvuk is still open.
	var driving_audio := _directory.path_join("driving-sounds.cfg")
	_write_text(driving_audio, "[audio]\ndrive_sounds_enabled=true\n")
	await _fresh_world(damaged, true, driving_audio)
	_world._open_audio_settings()
	_world._audio_panel.press("drive_sounds_toggle")
	var written := ConfigFile.new()
	_check(_world._audio_panel.opened and written.load(driving_audio) == OK and written.get_value("audio", "drive_sounds_enabled", true) == false,
		"Turning Zvuky jízdy off is saved to audio.cfg before the panel closes")
	_world._audio_panel.press("ambient_sounds_toggle")
	_check(written.load(driving_audio) == OK and written.get_value("audio", "ambient_sounds_enabled", true) == false and written.get_value("audio", "drive_sounds_enabled", true) == false,
		"So is Zvuky okolí, beside it")
	_world._audio_panel.close()


## The settings file survives an interrupted or failed write: the last valid copy stays on disk or comes back.
func _audio_recovery_checks() -> void:
	var base := _directory.path_join("recovery-audio.cfg")
	var backup := base + ".bak"
	var temporary := base + ".tmp"
	for path in [base, backup, temporary]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	_write_text(base, "[audio]\nmusic_enabled=true\nmusic_volume=0.3\nplaylist_id=\"spring\"\n")
	var settings := AudioSettings.new()
	settings.load_file(base)
	settings.set_value("music_volume", 0.7)
	_check(settings.flush() == OK and is_equal_approx(_audio_float(base, "music_volume"), 0.7) and not FileAccess.file_exists(temporary), "A saved change replaces the main file once its copy is checked, without a leftover temporary file")
	_check(is_equal_approx(_audio_float(backup, "music_volume"), 0.3), "The previous valid file is kept as the backup")
	# An empty main file is what a crash leaves after cutting the old settings short: it is damaged, so the backup is used.
	_write_text(base, "")
	var emptied := AudioSettings.new()
	_check(emptied.load_file(base) and is_equal_approx(float(emptied.values.music_volume), 0.3) and emptied.values.playlist_id == "spring", "A cut-short audio.cfg is recovered from the backup")
	# A write interrupted after its copy was verified leaves that copy behind; it is used while the main file is missing.
	DirAccess.remove_absolute(base)
	_write_text(temporary, "[audio]\nmusic_volume=0.9\n")
	var interrupted := AudioSettings.new()
	_check(interrupted.load_file(base) and is_equal_approx(float(interrupted.values.music_volume), 0.9), "A missing main file is recovered from the verified temporary copy")
	DirAccess.remove_absolute(temporary)
	# A failed write reports its error and keeps the last valid file in place.
	_write_text(base, "[audio]\nmusic_volume=0.5\n")
	DirAccess.make_dir_recursive_absolute(temporary)  # a directory in the way: the copy cannot be written
	var blocked := AudioSettings.new()
	blocked.load_file(base)
	blocked.set_value("music_volume", 0.2)
	var error := blocked.flush()
	DirAccess.remove_absolute(temporary)
	_check(error != OK and blocked.dirty and is_equal_approx(_audio_float(base, "music_volume"), 0.5), "A failed write reports its error and leaves the last valid file in place")
	for key in ["drive_sounds_enabled", "ambient_sounds_enabled"]: _switch_recovery_checks(base, key)


## Sounds of the drive and of the landscape: on unless the file says otherwise with a real boolean.
func _switch_recovery_checks(base: String, key: String) -> void:
	_write_text(base, "[audio]\nmusic_volume=0.5\n")
	var driving := AudioSettings.new()
	driving.load_file(base)
	_check(driving.values[key] == true, "%s is on when audio.cfg does not mention it" % key)
	for stored in [false, true]:
		driving.set_value(key, stored)
		var reread := AudioSettings.new()
		_check(driving.flush() == OK and reread.load_file(base) and reread.values[key] == stored, "%s %s survives a save and a load" % [key, stored])
	for broken in ["0", "\"false\"", "[]"]:
		_write_text(base, "[audio]\n%s=%s\n" % [key, broken])
		var sanitized := AudioSettings.new()
		_check(sanitized.load_file(base) and sanitized.values[key] == true, "An invalid %s value %s falls back to on" % [key, broken])


## A world imported from elsewhere never supplies this device's audio settings: they are settled before the import runs.
func _import_order_checks() -> void:
	var source := _directory.path_join("import-source.json")
	await _fresh_world(source, true, _directory.path_join("import-source.cfg"))
	_check(_world._save_world() == OK, "A world saves for the import order checks")
	var foreign := _directory.path_join("import-foreign.json")
	DirAccess.copy_absolute(source, foreign)
	_patch_world(foreign, {"version": 38, "music_enabled": false, "music_volume": 0.9})
	var device := _directory.path_join("import-device.json")
	var device_audio := _directory.path_join("import-device.cfg")
	for path in [device, device_audio, foreign + ".imported"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	await _fresh_world(device, true, device_audio, foreign)
	var values: Dictionary = _world._audio.values
	_check(FileAccess.file_exists(device) and not FileAccess.file_exists(foreign) and FileAccess.file_exists(foreign + ".imported"), "The pending world is imported into an empty device, and its source is kept as .imported")
	_check(values.music_enabled == true and is_equal_approx(float(values.music_volume), 0.5) and FileAccess.file_exists(device_audio), "An imported world's music fields never become this device's audio settings")
	_check(_world._soundscape.enabled and is_equal_approx(_world._soundscape.volume, 0.5), "The player hears the device's own defaults after an import")


func _audio_float(path: String, key: String) -> float:
	var config := ConfigFile.new()
	return float(config.get_value("audio", key, -1.0)) if config.load(path) == OK else -1.0


func _canonical_road_save() -> void:
	var path := _directory.path_join("canonical-roads.json")
	await _fresh_world(path)
	var data := Store.capture(_world)
	data.roads = [[[200, 350], [1100, 350]], [[400, 350], [1000, 350]], [[650, 150], [650, 349.4]]]
	data.cars = [
		{"kind": "car", "road": 1, "offset": 100.0, "direction": 1, "choice": 13, "stopped": true,
			"position": [500, 363], "rotation": 0.0, "color": [0.2, 0.5, 0.7, 1.0], "turn": {}},
		{"kind": "bus", "road": 0, "offset": 600.0, "direction": -1, "choice": 42, "stopped": false,
			"position": [800, 337], "rotation": PI, "color": [0.7, 0.3, 0.2, 1.0], "turn": {}}]
	data.features = [
		{"kind": "bus_stop", "position": [500, 397], "rotation": 0.0, "track": -1, "offset": 0.0, "length": 80.0},
		{"kind": "bus_terminal", "position": [650, 150], "rotation": -PI * 0.5, "track": -1, "offset": 0.0, "length": 80.0}]
	_check(Store.save_world(path, data) == OK, "Legacy retrace and almost joined endpoint are valid input for automatic road migration")
	await _fresh_world(path)
	var roads = _world._roads
	_check(roads.paths.size() == 2 and roads.network.edges.size() == 3 and roads.paths.all(func(points): return points.has(Vector2(650, 350))),
		"Loading merges a retrace and stores an identical exact junction in every centreline")
	_check(_world._cars[0].road == 0 and _world._cars[0].position.distance_to(Vector2(500, 363)) < 0.01
		and _world._cars[1].kind == "bus" and _world._cars[1].position.distance_to(Vector2(800, 337)) < 0.01,
		"Road migration preserves car and bus lane positions while changing source road indexes")
	_check(_world._features[0].road >= 0 and _world._features[1].road >= 0 and _world._features[0].position == Vector2(500, 397),
		"Bus stop and terminal rebind to the canonical network without moving their buildings")
	_check(_world._save_dirty and not _world._save_timer.is_stopped(), "Automatic road migration schedules a durable save after loading")
	# The load scheduled the normal two-second delay before the fixture
	# enabled fast autosaving. Re-arm that real timer at its test duration.
	_world._schedule_save()
	await create_timer(0.4).timeout
	_world._poll_save_job()
	var encoded := Store.load_world(path)
	var canonical := Store.capture(_world)
	_check(encoded.status == "loaded" and _same(encoded.data.roads, canonical.roads) and Store.validate(encoded.data),
		"Loading automatically persists repaired geometry through ordinary saving")
	await _fresh_world(path)
	_check(_same(Store.capture(_world).roads, canonical.roads) and _world._cars[0].position.distance_to(Vector2(500, 363)) < 0.01,
		"Second restart leaves canonical roads and vehicle poses unchanged")


## Junction signs survive saving and loading by place and arm directions; worlds
## without them still load, and malformed signs are rejected.
func _road_sign_save() -> void:
	var path := _directory.path_join("road-signs.json")
	await _fresh_world(path)
	var roads = _world._roads
	roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 650)]),
		PackedVector2Array([Vector2(200, 600), Vector2(1100, 600)]), PackedVector2Array([Vector2(400, 600), Vector2(400, 800)])])
	var cross: int = roads.Signs.junction_at(roads.network, Vector2(650, 350), 5)
	var tee: int = roads.Signs.junction_at(roads.network, Vector2(400, 600), 5)
	roads.apply_sign(cross, "main")
	roads.apply_sign(cross, "main")
	roads.apply_sign(cross, "main")  # A bent main road.
	roads.apply_sign(tee, "stop")
	var signs: Array = roads.signs.duplicate(true)
	var marks: Array = _world.world_state.road_sign_marks.duplicate(true)
	var data := Store.capture(_world)
	_check(Store.validate(data) and data.road_signs.size() == 2, "Junction signs are saved and validate")
	_check(Store.save_world(path, data) == OK, "A world with junction signs is written")
	await _fresh_world(path)
	_check(_same(_world._roads.signs, signs) and _same(_world.world_state.road_sign_marks, marks) and _world._roads.sign_nodes.size() == 2,
		"Loading restores the bent main road and the STOP junction at the same places")
	var damaged := data.duplicate(true)
	damaged.road_signs = [{"at": [650, 350], "main": [[0, 2], [0, -3]], "stop": false}, {"at": [400, 600], "main": [[0, 0], [1, 0]], "stop": true}]
	_check(Store.validate(damaged) and Store.save_world(path, damaged) == OK, "A world with damaged sign directions is still written")
	await _fresh_world(path)
	var restored: Array = _world._roads.signs
	_check(restored.size() == 1 and restored[0].main[0].is_equal_approx(Vector2(0, 1)) and restored[0].main[1].is_equal_approx(Vector2(0, -1)) and _world._roads.sign_nodes.size() == 1,
		"Loading normalises a stretched sign direction and drops one without length")
	var old := data.duplicate(true)
	old.erase("road_signs")
	_check(Store.validate(old), "A world saved before junction signs still validates")
	_check(Store.save_world(path, old) == OK, "An older world without signs is written")
	await _fresh_world(path)
	_check(_world._roads.signs.is_empty() and _world._roads.sign_nodes.is_empty() and _world._roads.network.nodes.size() > 0, "An older world loads with its junctions unsigned")
	for bad in [null, [{}], [{"at": [650, 350], "main": [[1, 0]], "stop": false}], [{"at": [650, 350], "main": [[1, 0], [-1, 0]], "stop": 1}], [{"at": ["x", 0], "main": [[1, 0], [-1, 0]], "stop": false}]]:
		var broken := data.duplicate(true)
		broken.road_signs = bad
		_check(not Store.validate(broken), "Malformed junction signs are rejected")
	var many := data.duplicate(true)
	many.road_signs = []
	for i in Main.Roads.Signs.MAX_SIGNS + 1: many.road_signs.append({"at": [i, 0], "main": [[1, 0], [-1, 0]], "stop": false})
	_check(not Store.validate(many), "The number of saved junction signs is bounded")


## Signs and signals beside water and on a deck keep their records through
## Save and Load, which derive the same post places again.
func _bridge_post_save() -> void:
	var path := _directory.path_join("bridge-posts.json")
	await _fresh_world(path)
	var roads = _world._roads
	roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1240, 360)]), PackedVector2Array([Vector2(500, 100), Vector2(500, 660)]), PackedVector2Array([Vector2(900, 100), Vector2(900, 660)])])
	roads.apply_sign(roads.Signs.junction_at(roads.network, Vector2(500, 360), 5), "stop")
	roads.apply_traffic_light(roads.TrafficLights.junction_at(roads.network, Vector2(900, 360), 5))
	var dry: Array = (_world.world_state.road_sign_marks + _world.world_state.traffic_light_marks).map(func(mark): return mark.position)
	_world._streams.replace([PackedVector2Array([Vector2(534, 100), Vector2(534, 660)]), PackedVector2Array([Vector2(900, 100), Vector2(900, 660)])])
	var signs: Array = roads.signs.duplicate(true)
	var lights: Array = roads.traffic_lights.duplicate(true)
	var sign_marks: Array = _world.world_state.road_sign_marks.duplicate(true)
	var light_marks: Array = _world.world_state.traffic_light_marks.duplicate(true)
	_check((sign_marks + light_marks).map(func(mark): return mark.position) != dry and light_marks.any(func(mark): return mark.on_bridge), "Water moves posts and carries a junction's signals on a deck")
	_check(Store.save_world(path, Store.capture(_world)) == OK, "A world with controls beside water is written")
	await _fresh_world(path)
	_check(_same(_world._roads.signs, signs) and _same(_world._roads.traffic_lights, lights), "Loading keeps the sign and signal records beside water")
	# Network indices of the loaded roads are the same, so every mark is too.
	_check(_same(_world.world_state.road_sign_marks, sign_marks) and _same(_world.world_state.traffic_light_marks, light_marks), "Loading derives the same bridge-aware post places")


## Undo, redo and loading may bring back more roads than the current network
## holds, beside a road bridge it still remembers. Footpath crossings must wait
## for the restored network: a premature rebuild indexes past its curves.
func _road_count_restore() -> void:
	var path := _directory.path_join("road-restore.json")
	var river := PackedVector2Array([Vector2(400, 100), Vector2(400, 660)])
	var bridged := PackedVector2Array([Vector2(250, 200), Vector2(560, 200)])
	var crossroads: Array = [bridged, PackedVector2Array([Vector2(650, 450), Vector2(1150, 450)]),
		PackedVector2Array([Vector2(850, 300), Vector2(850, 620)])]
	var walk := PackedVector2Array([Vector2(1000, 390), Vector2(1000, 510)])
	var walkways
	var dense_data := {}
	for walks in [[], [walk]]:
		var zebras: int = walks.size()
		var kind := "with a footpath" if zebras > 0 else "without footpaths"
		await _fresh_world(path)
		_world.record_object_history = true
		_world._streams.replace([river])
		_world._roads.replace([bridged])
		var sparse := Main.HistoryState.capture(_world)
		_world._roads.replace(crossroads)
		_world._walkways.replace(walks.duplicate())
		var dense := Main.HistoryState.capture(_world)
		dense_data = Store.capture(_world)
		walkways = _world._walkways
		_check(_world._roads.bridges.size() == 1 and _world._roads.network.junctions.size() == 1 and walkways.pedestrian_crossings.roads.size() == zebras,
			"A road bridge, a crossroads and its zebra are built " + kind)
		Main.HistoryState.apply(_world, sparse)
		_world._history.clear()
		_world._redo_stack.clear()
		_world._push_history({"kind": "state", "before": sparse, "after": dense})
		_world._undo_last_track()
		var version: int = walkways.graph_version
		_world._redo_last_action()
		_check(_world._roads.paths == dense.roads and _world._roads.bridges.size() == 1 and walkways.paths == walks
			and walkways.pedestrian_crossings.roads.size() == zebras and walkways.graph_version == version + 1,
			"Redo restores more roads and rebuilds the footpaths once " + kind)
		_world._history.clear()
		_world._redo_stack.clear()
		Main.HistoryState.apply(_world, sparse)
		_world._push_history({"kind": "state", "before": dense, "after": sparse})
		version = walkways.graph_version
		_world._undo_last_track()
		_check(_world._roads.paths == dense.roads and walkways.pedestrian_crossings.roads.size() == zebras and walkways.graph_version == version + 1,
			"Undo restores more roads and rebuilds the footpaths once " + kind)
	_check(Store.validate(dense_data) and dense_data.roads.size() == 3 and dense_data.walkways.size() == 1, "The crossroads world is a valid save")
	# The game loads into a new world only; a world that already has its own road
	# bridge elsewhere pins the order inside the restore itself.
	await _fresh_world(path)
	_world._streams.replace([PackedVector2Array([Vector2(150, 520), Vector2(150, 700)])])
	_world._roads.replace([PackedVector2Array([Vector2(60, 620), Vector2(260, 620)])])
	walkways = _world._walkways
	var loaded_version: int = walkways.graph_version
	_check(_world._roads.bridges.size() == 1 and _world._roads.network.curves.size() == 1, "The world to load over has one road on a bridge")
	Store.restore(_world, dense_data)
	_check(_world._roads.paths.size() == 4 and _world._roads.bridges.size() == 2 and walkways.pedestrian_crossings.roads.size() == 1
		and walkways.graph_version == loaded_version + 1, "Loading more roads rebuilds the footpaths once, after the road network")


## The mud of a vehicle is an optional field: worlds without it load clean, and a value
## that makes no sense is refused.
func _mud_save() -> void:
	var path := _directory.path_join("mud.json")
	await _fresh_world(path)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	for i in 2:
		var car := Main.RoadCar.new()
		car.world = _world
		car.kind = ["car", "truck"][i]
		car.color = Color("d66b4e")
		car.road = 0
		car.offset = 200.0 + 200.0 * i
		_world.add_child(car)
		_world._cars.append(car)
	_world._traffic.adopt_network()
	_world._cars[0].mud = 0.625
	var data := Store.capture(_world)
	_check(Store.validate(data) and int(data.version) == Store.VERSION and data.cars[0].mud == 0.625 and not data.cars[1].has("mud"), "Mud is saved with its vehicle, a clean one writes nothing")
	_check(Store.save_world(path, data) == OK, "A world with a muddy car is written")
	await _fresh_world(path)
	_check(_world._cars.size() == 2 and _world._cars[0].mud == 0.625 and _world._cars[1].mud == 0.0 and _world._cars[0].foam == 0.0, "Loading brings the mud back")
	var old := data.duplicate(true)
	old.cars[0].erase("mud")
	_check(Store.validate(old) and Store.save_world(path, old) == OK, "A world from before the mud validates")
	await _fresh_world(path)
	_check(_world._cars.size() == 2 and _world._cars.all(func(car): return car.mud == 0.0), "And loads with clean vehicles")
	for bad in [null, "0.5", -0.1, 1.5, NAN, [0.5], true]:
		var broken := data.duplicate(true)
		broken.cars[0].mud = bad
		_check(not Store.validate(broken), "Mud of %s is refused" % str(bad))


## Traffic lights survive saving and loading by junction place; worlds
## without them still load, malformed lists are rejected, and tap editing
## keeps one undo step per change (placement, replacement, erasure, roads).
func _traffic_light_save() -> void:
	var path := _directory.path_join("traffic-lights.json")
	await _fresh_world(path)
	var roads = _world._roads
	roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 100), Vector2(650, 650)]),
		PackedVector2Array([Vector2(200, 600), Vector2(1100, 600)]), PackedVector2Array([Vector2(400, 600), Vector2(400, 800)])])
	var cross: int = roads.TrafficLights.junction_at(roads.network, Vector2(650, 350), 5)
	var tee: int = roads.TrafficLights.junction_at(roads.network, Vector2(400, 600), 5)
	_check(cross >= 0 and tee >= 0, "Both the X and the T junction are found for traffic lights")
	roads.apply_traffic_light(cross)
	roads.apply_traffic_light(tee)
	var lights: Array = roads.traffic_lights.duplicate(true)
	var marks: Array = _world.world_state.traffic_light_marks.duplicate(true)
	var data := Store.capture(_world)
	_check(Store.validate(data) and data.traffic_lights.size() == 2, "Traffic lights are saved and validate")
	_check(Store.save_world(path, data) == OK, "A world with traffic lights is written")
	await _fresh_world(path)
	_check(_same(_world._roads.traffic_lights, lights) and _world._roads.signal_nodes.size() == 2 and _same(_world.world_state.traffic_light_marks, marks),
		"Loading restores the three-arm and four-arm signals with their post marks")
	var old := data.duplicate(true)
	old.erase("traffic_lights")
	_check(Store.validate(old), "A world saved before traffic lights still validates")
	_check(Store.save_world(path, old) == OK, "An older world without traffic lights is written")
	await _fresh_world(path)
	_check(_world._roads.traffic_lights.is_empty() and _world._roads.signal_nodes.is_empty() and _world.world_state.traffic_light_marks.is_empty(),
		"An older world loads with its junctions unsignalized")
	for bad in [null, 5, [{}], [{"at": ["x", 0]}], [{"at": [650]}], [[650, 350]], [{"at": [650, 350]}, null]]:
		var broken := data.duplicate(true)
		broken.traffic_lights = bad
		_check(not Store.validate(broken), "Malformed traffic lights are rejected")
	var many := data.duplicate(true)
	many.traffic_lights = []
	for i in Main.Roads.TrafficLights.MAX_TRAFFIC_LIGHTS + 1: many.traffic_lights.append({"at": [i, 0]})
	_check(not Store.validate(many), "The number of saved traffic lights is bounded")
	# Undo/redo parity through real taps: place, sign replacement both ways,
	# the sign eraser, and a road eraser stroke through the junction.
	await _fresh_world(path)
	_world.record_object_history = true
	_world._history.clear()
	_world._redo_stack.clear()
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)]), PackedVector2Array([Vector2(650, 350), Vector2(650, 650)])])
	_world._select_tool(Action.TRAFFIC_LIGHT)
	_stroke([Vector2(650, 350)])
	_check(_world._roads.traffic_lights.size() == 1 and _world._roads.signal_nodes.size() == 1 and _world._history.size() == 1, "A traffic light tap places the signals as one undo step")
	_stroke([Vector2(650, 350)])
	_check(_world._roads.traffic_lights.size() == 1 and _world._history.size() == 1 and _world._roads._rejection_active, "A second tap on the signalized junction is rejected without a step")
	_world._undo_last_track()
	_check(_world._roads.traffic_lights.is_empty() and _world.world_state.traffic_light_marks.is_empty(), "Undo removes the signals")
	_world._redo_last_action()
	_check(_world._roads.signal_nodes.size() == 1, "Redo lays the signals again")
	_world._select_tool(Action.SIGN_MAIN)
	_stroke([Vector2(650, 350)])
	_check(_world._roads.sign_nodes.size() == 1 and _world._roads.traffic_lights.is_empty() and _world._history.size() == 2, "A sign replaces the signals in one step")
	_world._undo_last_track()
	_check(_world._roads.signal_nodes.size() == 1 and _world._roads.sign_nodes.is_empty(), "Undo brings the signals back instead of the sign")
	_world._redo_last_action()
	_world._select_tool(Action.TRAFFIC_LIGHT)
	_stroke([Vector2(650, 350)])
	_check(_world._roads.signal_nodes.size() == 1 and _world._roads.sign_nodes.is_empty(), "A traffic light tap replaces the sign")
	_world._select_tool(Action.SIGN_ERASE)
	_stroke([Vector2(650, 350)])
	_check(_world._roads.traffic_lights.is_empty() and _world._roads.signal_nodes.is_empty(), "The sign eraser removes the traffic lights")
	_world._undo_last_track()
	_check(_world._roads.signal_nodes.size() == 1, "Undo of the eraser returns the signals")
	_world._select_tool(Action.ROAD_ERASE)
	var depth: int = _world._history.size()
	_stroke([Vector2(600, 395), Vector2(700, 395)])
	_check(_world._roads.traffic_lights.is_empty() and _world._roads.signal_nodes.is_empty() and _world._history.size() == depth + 1, "Erasing the stem drops the junction and its signals in one step")
	_world._undo_last_track()
	_check(_world._roads.signal_nodes.size() == 1 and _world._roads.traffic_lights.size() == 1, "Undo returns the road with its signals")


func _train_transfer_save() -> void:
	var path := _directory.path_join("train-transfer.json")
	await _fresh_world(path)
	_line(Vector2(200, 430), Vector2(1100, 430))
	_line(Vector2(200, 250), Vector2(1100, 250))
	await _place_train(Vector2(600, 430))
	TestSupport.settle_animations(self)
	var train = _world._trains[0]
	var passenger := Main.Cargo.new()
	passenger.character_kind = "dog"
	train.cars[1].add_child(passenger)
	train.cars[1].load_item = passenger
	_world._cargo.append(passenger)
	_stroke([train.cars[0].global_position, Vector2(800, 250)])
	var snapshot := Store.capture(_world)
	_check(train.track == _world._tracks[1] and _world._save_world() == OK, "Transferred occupied train saves to isolated real JSON")
	await _fresh_world(path)
	train = _world._trains[0]
	_check(train.track == _world._tracks[1] and train.stopped and _same(Store.capture(_world).trains, snapshot.trains), "Actual restart restores transferred route, head and complete formation")
	_check(train.cars[1].load_item == _world._cargo[0] and _world._cargo[0].character_kind == "dog", "Actual restart restores passenger inside transferred train")
	_world._select_tool(Action.HAND)
	var state := train.capture_motion()
	_mouse(true, _screen(train.cars[0].global_position))
	_motion(_screen(Vector2(750, 500)))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(_world._dragged_train == null and train.capture_motion() == state, "Backgrounding cancels airborne train before persistence")
	await _fresh_world(path)
	_check(_same(Store.capture(_world).trains, snapshot.trains) and _world._cargo.size() == 1, "Restart after cancelled lift never saves a floating preview")
	train = _world._trains[0]
	_world._select_tool(Action.HAND)
	var bin: Vector2 = _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_stroke([train.cars[0].global_position, Vector2(750, 500), bin])
	_check(_world._trains.is_empty() and _world._cargo.is_empty() and _world._save_world() == OK, "Deleted whole train and passenger save without orphaned references")
	await _fresh_world(path)
	_check(_world._trains.is_empty() and _world._cargo.is_empty(), "Actual restart keeps removed train and passenger deleted")


func _flatbed_save() -> void:
	var path := _directory.path_join("flatbed.json")
	await _fresh_world(path)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 350), Vector2(1100, 350)])])
	var before := Store.capture(_world)
	before.version = 43
	_world._tool = Action.TRUCK
	_world._place_car(Vector2(400, 363))
	var truck := _world._cars[0]
	truck.stopped = true
	for i in 2:
		var crate := Main.Cargo.new()
		crate.produce = ["apple", "carrot"][i]
		_world._cargo_layer.add_child(crate)
		crate.place(_world._cargo_layer, Vector2(300 + i * 150, 500), false)
		_world._cargo.append(crate)
		_stroke([crate.position, truck.seats[i].global_position])
	if not _check(_world._save_world() == OK, "Save immediately after loading the second crate"): return
	var snapshot: Dictionary = Store.load_world(path).data
	# A v43 reader must see a newer primary before it considers recovery
	# from a valid, pre-truck backup. Older readers reject the truck kind.
	_write_text(path + ".bak", Store.encode(before))
	var migrated := Store.load_world(path + ".bak")
	_check(migrated.status == "loaded" and migrated.data.version == Store.VERSION and _same(migrated.data.roads, before.roads) and migrated.data.cars.is_empty(), "A v43 backup migrates without changing the layout")
	_check(snapshot.version > before.version and snapshot.cars[0].kind == Main.RoadKind.TRUCK and not Store.load_world(path).recovered, "The truck primary is explicitly newer than its valid v43 backup")
	_check(snapshot.cargo.size() == 2 and snapshot.cargo.all(func(item): return item.parent == "bus" and item.car == 0 and item.position == [0.0, 0.0]), "Truck uses the two existing road slots even during snap")
	var invalid := snapshot.duplicate(true)
	invalid.cargo[1].seat = invalid.cargo[0].seat
	_check(not Store.validate(invalid), "Reject two crates in one truck slot")
	invalid.cargo[1].seat = 2
	_check(not Store.validate(invalid), "Reject a third truck slot")
	invalid = snapshot.duplicate(true)
	invalid.cargo[1].character = "cat"
	invalid.cargo[1].produce = ""
	_check(not Store.validate(invalid), "Reject a passenger in a truck")
	invalid = snapshot.duplicate(true)
	invalid.cars[0].kind = "bus"
	_check(not Store.validate(invalid), "Reject crates in passenger seats")
	await _fresh_world(path)
	truck = _world._cars[0]
	_check(truck.kind == Main.RoadKind.TRUCK and truck.stopped and truck.seats[0].load_item == _world._cargo[0] and truck.seats[1].load_item == _world._cargo[1] and _world._cargo[0].produce == "apple" and _world._cargo[1].produce == "carrot", "Reload restores both harvests to the stopped truck")
	_world.record_object_history = true
	_world._select_tool(Action.HAND)
	var cab: Vector2 = truck.to_global(Vector2(18, 0))
	var bin := _world._screen_to_world(_world._toolbar._remove.get_global_rect().get_center())
	_stroke([cab, Vector2(650, 400), bin])
	_world._undo_last_track()
	_check(_world._cars.size() == 1 and _world._cargo.size() == 2, "Undo before testing deletion persistence")
	_world._redo_last_action()
	var deleted := _directory.path_join("deleted-truck.json")
	_check(_world._cars.is_empty() and _world._cargo.is_empty() and Store.save_world(deleted, Store.capture(_world)) == OK, "Redo deletes the loaded truck and both crates")
	await _fresh_world(deleted)
	_check(_world._cars.is_empty() and _world._cargo.is_empty() and not _world._save_blocked, "Reload after Redo leaves neither truck nor orphan crates")
	await _fresh_world(path)
	truck = _world._cars[0]
	_world.request_free_drive_start(truck.get_instance_id())
	_world._free_drive.gas_held = true
	for i in 80: _world._free_drive.step(1.0 / 60.0)
	var pos: Vector2 = truck.position
	_check(pos.x > 430 and _world._save_world() == OK, "Save a driving loaded truck")
	await _fresh_world(path)
	truck = _world._cars[0]
	_check(truck.stopped and truck.road == -1 and truck.position.distance_to(pos) < 0.1 and truck.seats[1].load_item == _world._cargo[1] and _world.return_car_to_road(truck.get_instance_id()), "Detached truck reloads parked and rejoins with its cargo")


func _warehouse_save() -> void:
	var path := _directory.path_join("warehouse.json")
	await _fresh_world(path)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 350), Vector2(1100, 350)])])
	_line(Vector2(150, 620), Vector2(950, 620))
	await TestSupport.select_station(self, _world)
	_stroke([Vector2(500, 560)])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	# Build a rich v44 world before adding a warehouse: road, track, station,
	# bus stop, car, truck, ground crate, and truck crate.
	var stop := Main.BusStop.new()
	stop.world = _world
	_check(stop.place_near(Vector2(280, 384)), "Bus stop placed for rich v44 fixture")
	_world.add_child(stop)
	_world._features.append(stop)
	_world._tool = Action.CAR
	_world._place_car(Vector2(760, 363))
	_world._tool = Action.TRUCK
	_world._place_car(Vector2(220, 363))
	var truck := _world._cars[1]
	truck.stopped = true
	var bed_crate := Main.Cargo.new()
	bed_crate.produce = "carrot"
	truck.seats[0].add_child(bed_crate)
	bed_crate.place(truck.seats[0], Vector2.ZERO, false)
	truck.seats[0].load_item = bed_crate
	_world._cargo.append(bed_crate)
	var ground_crate := Main.Cargo.new()
	ground_crate.produce = "apple"
	_world._cargo_layer.add_child(ground_crate)
	ground_crate.place(_world._cargo_layer, Vector2(620, 480), false)
	_world._cargo.append(ground_crate)
	var before := Store.capture(_world)
	before.version = 44
	var before_cars: int = before.cars.size()
	var before_features: int = before.features.size()
	var before_cargo: int = before.cargo.size()
	var before_tracks: int = before.tracks.size()
	var before_stations: int = before.stations.size()
	_write_text(path + ".bak", Store.encode(before))
	var migrated := Store.load_world(path + ".bak")
	_check(migrated.status == "loaded" and migrated.data.version == Store.VERSION and Store.validate(migrated.data), "Rich v44 backup migrates cleanly to the current version")
	_check(migrated.data.cars.size() == before_cars and migrated.data.features.size() == before_features and migrated.data.cargo.size() == before_cargo and migrated.data.tracks.size() == before_tracks and migrated.data.stations.size() == before_stations, "Rich v44 migration preserves vehicles, features, cargo, tracks, and stations")
	var warehouse := Main.Warehouse.new()
	warehouse.world = _world
	if not _check(warehouse.place_near(Vector2(560, 398)), "Warehouse snaps beside road for save test"): return
	_world.add_child(warehouse)
	_world._features.append(warehouse)
	for i in 2:
		var crate := Main.Cargo.new()
		crate.produce = ["apple", "carrot"][i]
		warehouse.add_child(crate)
		crate.place(warehouse, warehouse.SLOTS[i], false)
		_world._cargo.append(crate)
	if not _check(_world._save_world() == OK, "Save world with warehouse and ramp crates"): return
	var snapshot: Dictionary = Store.load_world(path).data
	var wh_index: int = snapshot.features.find(snapshot.features.filter(func(f): return f.kind == "warehouse")[0])
	_check(snapshot.version == Store.VERSION and wh_index >= 0, "Warehouse saves at the current world version")
	var wh_crates: Array = snapshot.cargo.filter(func(item): return item.parent == "warehouse")
	_check(wh_crates.size() == 2 and wh_crates.all(func(item): return int(item.feature) == wh_index), "Warehouse crates save with warehouse parent record")
	var invalid := snapshot.duplicate(true)
	for item in invalid.cargo:
		if item.parent == "warehouse":
			item.character = "person"
			item.person = true
			item.produce = ""
			break
	_check(not Store.validate(invalid), "Reject character parented to a warehouse")
	invalid = snapshot.duplicate(true)
	for item in invalid.cargo:
		if item.parent == "warehouse":
			item.feature = 99
			break
	_check(not Store.validate(invalid), "Reject warehouse crate pointing to missing feature")
	invalid = snapshot.duplicate(true)
	invalid.features[wh_index].kind = "bus_stop"
	_check(not Store.validate(invalid), "Reject warehouse crate pointing to a bus stop")
	await _fresh_world(path)
	var loaded_wh: Array = _world._features.filter(func(f): return f.kind == "warehouse")
	var loaded_crates: Array = _world._cargo.filter(func(c): return not loaded_wh.is_empty() and c.get_parent() == loaded_wh[0])
	_check(loaded_wh.size() == 1 and loaded_crates.size() == 2, "Reload restores warehouse and its ramp crates")
	_check(loaded_crates.any(func(c): return c.produce == "apple") and loaded_crates.any(func(c): return c.produce == "carrot"), "Reload preserves produce on warehouse crates")
	# The observatory saves like other buildings; its dome state stays live only.
	var obs := Main.Observatory.new()
	obs.world = _world
	obs.position = Vector2(300, 700)
	obs.rotation = 0.7
	obs.dome_open = 1.0
	obs.dome_turn = 2.0
	_world.add_child(obs)
	_world._features.append(obs)
	if not _check(_world._save_world() == OK, "Save world with observatory"): return
	var obs_snapshot: Dictionary = Store.load_world(path).data
	var obs_records: Array = obs_snapshot.features.filter(func(f): return f.kind == "observatory")
	_check(int(obs_snapshot.version) == 46 and obs_records.size() == 1, "Observatory saves at version 46")
	_check(obs_records.size() == 1 and not obs_records[0].has("dome_open") and not obs_records[0].has("dome_turn") and not obs_records[0].has("open"), "Live dome state is never saved")
	var old45 := obs_snapshot.duplicate(true)
	old45["version"] = 45
	old45["features"] = old45.features.filter(func(f): return f.kind != "observatory")
	_write_text(path + ".v45", Store.encode(old45))
	var old_loaded := Store.load_world(path + ".v45")
	_check(old_loaded.status == "loaded" and int(old_loaded.data.version) == 46 and Store.validate(old_loaded.data), "A v45 world without observatories migrates cleanly")
	var v45obs := obs_snapshot.duplicate(true)
	v45obs["version"] = 45
	_write_text(path + ".v45obs", Store.encode(v45obs))
	var v45_loaded := Store.load_world(path + ".v45obs")
	_check(v45_loaded.status == "loaded" and int(v45_loaded.data.version) == 46 and v45_loaded.data.features.any(func(f): return f.kind == "observatory"), "A v45-shaped file with an observatory upgrades to v46")
	_check(obs_records.size() == 1 and is_equal_approx(float(obs_records[0].rotation), 0.7), "The saved observatory record carries its rotation")
	var bad := obs_snapshot.duplicate(true)
	for record in bad.features:
		if record.get("kind") == "observatory":
			record["rotation"] = "broken"
	_check(not Store.validate(bad), "A malformed observatory record is rejected")
	await _fresh_world(path)
	var restored_obs: Array = _world._features.filter(func(f): return f.kind == "observatory")
	_check(restored_obs.size() == 1 and is_equal_approx(float(restored_obs[0].rotation), 0.7) and restored_obs[0].position.is_equal_approx(Vector2(300, 700)), "Restored observatory keeps its rotated placement")
	_check(restored_obs.size() == 1 and is_equal_approx(restored_obs[0].dome_open, 0.0) and is_equal_approx(restored_obs[0].dome_turn, 0.0), "Restored observatory starts with a closed dome")


func _manual_bus_autosave() -> void:
	var path := _directory.path_join("bus-transfers.json")
	await _fresh_world(path)
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._checkpoint_timer.stop()
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	for x in [450, 850]:
		_world._tool = Action.BUS_STOP
		_world._begin_feature(Vector2(x, 410))
		_world._finish_feature()
		_world._cancel_feature()
	_world._tool = Action.BUS
	_world._place_car(Vector2(450, 363))
	var bus: Node2D = _world._cars[0]
	if not _check(_world.request_free_drive_start(bus.get_instance_id()) and _world.request_bus_doors()
			and bus.waiting_stop == _world._features[0], "Manual autosave fixture opens at its first platform"): return
	_world._helpers._process(0.8)
	_world._helpers._process(1.0)
	_world._autosave_world()
	_world.finish_save_job()
	var before := Store.load_world(path)
	_check(not _world._save_dirty and _world._helpers.bus_walking(bus)
		and before.data.cargo.all(func(item): return item.parent == "bus_stop"), "An in-flight boarding save still belongs to the platform")
	TestSupport.advance_animations(self, 2.0)
	_check(_world._save_dirty and not _world._save_timer.is_stopped() and _world._free_drive.doors_open and bus.speed == 0.0,
		"Completed boarding schedules a new save while the doors stay open")
	_world._scheduled_autosave()
	_world.finish_save_job()
	var boarded := Store.load_world(path)
	_check(boarded.data.cargo.filter(func(item): return item.parent == "bus").size() == 1, "The next autosave records the occupied seat")
	TestSupport.settle_animations(self) # The short seat snap follows the walk.
	_check(_world.request_bus_doors(), "The first transfer completes before driving on")
	bus.position = _world._features[1].to_global(Vector2(0, -Main.BusStop.SIDE))
	_check(_world.request_bus_doors() and bus.waiting_stop == _world._features[1], "The parked bus opens at the destination")
	_world._autosave_world()
	_world.finish_save_job()
	_world._helpers._process(0.8)
	TestSupport.advance_animations(self, 2.0)
	_check(_world._save_dirty and not _world._save_timer.is_stopped(), "Alighting schedules a save with no further driving")
	_world._scheduled_autosave()
	_world.finish_save_job()
	var arrived := Store.load_world(path)
	_check(arrived.data.cargo.filter(func(item): return item.parent == "bus_stop" and item.feature == 1).size() == 3,
		"The destination autosave includes the passenger who got off")


## Saving, reloading, Undo and Redo in the middle of a manual crate slide and of
## a ride without a destination: nothing gets lost, doubled or into the file.
func _service_bay_saves() -> void:
	var path := _directory.path_join("service-bays.json")
	await _fresh_world(path)
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._checkpoint_timer.stop()
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1200, 350)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	_world._tool = Action.BUS_STOP
	_world._begin_feature(Vector2(400, 410))
	_world._finish_feature()
	_world._cancel_feature()
	var stop: Node2D = _world._features[0]
	var ramp := Main.Warehouse.new()
	ramp.world = _world
	if not _check(ramp.place_near(Vector2(900, 398)), "Service fixture places a warehouse"): return
	_world.add_child(ramp)
	_world._features.append(ramp)
	for i in 2:
		var crate := Main.Cargo.new()
		crate.produce = ["apple", "carrot"][i]
		ramp.add_child(crate)
		crate.place(ramp, ramp.SLOTS[i], false)
		_world._cargo.append(crate)
	for kind in [Action.TRUCK, Action.BUS]:
		_world._tool = kind
		_world._place_car(Vector2(700 if kind == Action.TRUCK else 550, 363))
	var truck: Node2D = _world._cars[0]
	var bus: Node2D = _world._cars[1]
	# One ordinary step to undo and redo while an exchange is under way.
	_world.record_object_history = true
	_world._action_before = _world._capture_history_state()
	_world._place_person(Vector2(650, 600))
	_world._action_before = {}
	TestSupport.settle_animations(self)
	_check(_world._history.size() == 1, "Service fixture records one step")
	var people: int = _world._cargo.size() - 2
	var drive = _world._free_drive
	for round_name in ["load", "unload"]:
		_drive_to_bay(truck, ramp)
		for i in 30: drive.step(1.0 / 60.0)
		if round_name == "unload":
			for i in 8:
				_world._helpers._process(0.6)
				TestSupport.advance_animations(self, 1.0)
			_check(truck.seats.all(func(seat): return seat.load_item != null) and _world._save_dirty, "A finished manual load asks for a save")
			_check(_world.request_truck_cargo(), "Cargo starts unloading")
		for i in 12:
			_world._helpers._process(0.2)
			if _world._cargo.any(func(item): return item.is_moving()): break
		TestSupport.advance_animations(self, 0.3)
		_check(_world._cargo.filter(func(item): return item.is_moving()).size() == 1, "A crate is sliding (%s)" % round_name)
		_world._autosave_world()
		_world.finish_save_job()
		var saved := Store.load_world(path)
		var crates: Array = saved.data.cargo.filter(func(item): return item.character.is_empty())
		_check(saved.status == "loaded" and saved.data.version == Store.VERSION and crates.size() == 2 and saved.data.cargo.size() == people + 2, "A save during %s holds every crate once" % round_name)
		_check(crates.filter(func(item): return item.parent == "warehouse").size() == (2 if round_name == "load" else 1)
			and crates.filter(func(item): return item.parent == "warehouse").all(func(item): return ramp.SLOTS.any(func(slot): return slot.distance_to(Vector2(item.position[0], item.position[1])) < 0.1)),
			"A crate sliding during %s is saved on a ramp place" % round_name)
		_world._undo_last_track()
		_check(_crates_whole(truck, ramp, 2) and _world._cargo.size() == people + 1, "Undo during %s keeps both crates" % round_name)
		_world._redo_last_action()
		_check(_crates_whole(truck, ramp, 2) and _world._cargo.size() == people + 2, "Redo after %s keeps both crates" % round_name)
		_check(truck.loading_holds == 0 and not truck.free_drive and truck.waiting_stop == null, "Undo and Redo release the truck (%s)" % round_name)
	# History resets pending slides but keeps the visit: the crate goes back to its bed slot.
	_drive_to_bay(truck, ramp)
	if not truck.seats.all(func(seat): return seat.load_item != null):
		_world.request_truck_cargo()
		for i in 8:
			_world._helpers._process(0.6)
			TestSupport.advance_animations(self, 1.0)
	_check(_world.request_truck_cargo(), "Cargo starts one more unloading")
	for i in 12:
		_world._helpers._process(0.2)
		if _world._cargo.any(func(item): return item.is_moving()): break
	TestSupport.advance_animations(self, 0.3)
	_check(_world._cargo.any(func(item): return item.is_moving()), "A crate slides off the truck")
	_world._helpers.reset_pending_visits()
	_check(truck.seats.all(func(seat): return seat.load_item != null and seat.load_item.get_parent() == seat and seat.load_item.position == Vector2.ZERO) and not _world._cargo.any(func(item): return item.is_moving())
		and truck.loading_holds == 0 and _world._helpers.vehicle_visit_active(truck), "Resetting pending visits returns a sliding crate to the bed")
	_world.request_free_drive_stop()
	# The lone stop: a ride without any destination.
	var waiting: Array = stop.get_children().filter(func(child): return "character_kind" in child)
	_drive_to_bay(bus, stop)
	_check(waiting.size() == 2 and _world.request_bus_doors(), "The bus opens at a lone stop")
	for i in 12:
		_world._helpers._process(0.2)
		if _world._helpers.bus_walking(bus): break
	TestSupport.advance_animations(self, 0.2)
	_world._autosave_world()
	_world.finish_save_job()
	var walking := Store.load_world(path)
	_check(_world._helpers.bus_walking(bus) and walking.status == "loaded" and walking.data.cargo.filter(func(item): return item.parent == "bus_stop").size() == 2, "A save during a ride's boarding keeps both on the platform")
	_check(not FileAccess.get_file_as_string(path).contains("boarded_stop"), "The place of boarding never gets into the saved world")
	_world._undo_last_track()
	_check(waiting.all(func(item): return item.get_parent() == stop and stop.platform_hit_test(item.global_position)) and bus.seats.all(func(seat): return seat.load_item == null) and _world._cargo.size() == people + 1,
		"Undo during boarding puts the walker back on the platform")
	_world._redo_last_action()
	_check(waiting.all(func(item): return item.get_parent() == stop) and _world._cargo.size() == people + 2, "Redo after boarding keeps everybody")
	_drive_to_bay(bus, stop)
	_world.request_bus_doors()
	for i in 20:
		_world._helpers._process(0.6)
		TestSupport.advance_animations(self, 1.0)
	_check(waiting.all(func(item): return item.get_parent() in bus.seats and item.has_meta("boarded_stop")), "Both come along for a ride")
	_world._autosave_world()
	_world.finish_save_job()
	_check(not FileAccess.get_file_as_string(path).contains("boarded_stop"), "Riders are saved without their place of boarding")
	_world.request_free_drive_stop()
	await _fresh_world(path)
	_check(_world._cargo.size() == people + 2 and _world._cars[1].seats.all(func(seat): return seat.load_item != null and not seat.load_item.has_meta("boarded_stop")), "Riders reload on their seats")


func _drive_to_bay(vehicle: Node2D, place: Node2D) -> void:
	_check(_world.request_free_drive_start(vehicle.get_instance_id()), "The %s can be driven" % vehicle.kind)
	vehicle.position = place.to_global(Vector2(0, -place.SIDE))
	vehicle.rotation = place.rotation
	_world._free_drive.step(1.0 / 60.0)


## Every crate exists once, at rest, on the ramp or on the seat that knows it.
func _crates_whole(truck: Node2D, ramp: Node2D, count: int) -> bool:
	var crates: Array = _world._cargo.filter(func(item): return item.character_kind.is_empty())
	if crates.size() != count or not _world._helpers._visits.is_empty(): return false
	for seat in truck.seats:
		if seat.load_item != null and (seat.load_item not in crates or seat.load_item.get_parent() != seat): return false
	return crates.all(func(item): return item.visible and not item.is_moving() and (item.get_parent() == ramp or (item.get_parent() in truck.seats and item.get_parent().load_item == item)))


func _bus_save() -> void:
	var path := _directory.path_join("buses.json")
	await _fresh_world(path)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])])
	_world._tool = Action.BUS_STOP
	_world._begin_feature(Vector2(600, 410))
	_world._finish_feature()
	_world._cancel_feature()
	_world._tool = Action.BUS
	_world._place_car(Vector2(400, 363))
	var bus = _world._cars[0]
	bus.stopped = true
	for i in 2:
		var person = _world._cargo[i]
		person.character_kind = "cat" if i == 1 else "person"
		person.place(bus.seats[i], Vector2.ZERO, false)
		bus.seats[i].load_item = person
	var waiting := Main.Cargo.new()
	waiting.character_kind = "dog"
	_world._features[0].add_child(waiting)
	waiting.position = Main.BusStop.SEATS[0]
	_world._cargo.append(waiting)
	var data := Store.capture(_world)
	_check(Store.validate(data) and data.cargo[0].parent == "bus" and data.cargo[2].parent == "bus_stop", "Snapshot distinguishes bus seats from waiting passengers")
	_check(_world._save_world() == OK and Store.load_world(path).status == "loaded", "Bus world saves to real isolated JSON")
	await _fresh_world(path)
	bus = _world._cars[0]
	_check(bus.kind == "bus" and bus.seats.size() == 2 and bus.stopped, "Restart restores two-seat bus parked on its lane")
	_check(bus.seats[0].load_item == _world._cargo[0] and bus.seats[1].load_item.character_kind == "cat", "Restart restores people and animals in their bus seats")
	_check(_world._features[0].road == 0 and _world._cargo[2].get_parent() == _world._features[0], "Restart derives stop road binding and preserves waiting dog")
	_check(_same(Store.capture(_world).cargo, data.cargo), "Bus and stop cargo round trip keeps parents and local positions")
	for change in [{"seat": 2}, {"car": 100}, {"character": "", "person": false}]:
		var invalid := data.duplicate(true)
		invalid.cargo[0].merge(change, true)
		_check(not Store.validate(invalid), "Bus cargo rejects missing seat, missing bus and ordinary crate")
	var duplicate := data.duplicate(true)
	duplicate.cargo[1].seat = 0
	_check(not Store.validate(duplicate), "Save validation rejects two passengers occupying one bus seat")
	var invalid_stop := data.duplicate(true)
	invalid_stop.cargo[2].feature = 100
	_check(not Store.validate(invalid_stop), "Waiting cargo rejects missing bus stop")
	var old := data.duplicate(true)
	old.version = 18
	old.cars[0].erase("kind")
	old.features.clear()
	old.cargo.clear()
	old = Store._upgrade(old)
	_check(Store.validate(old) and old.cars[0].kind == "car", "Existing version-eighteen cars migrate as personal cars")
	_world._roads.replace([])
	_world._traffic.reconcile()
	_check(_world._save_world() == OK, "Detached bus and stop remain saveable after road removal")
	await _fresh_world(path)
	_check(_world._cars[0].road == -1 and _world._cars[0].stopped and _world._features[0].road == -1 and _world._cargo.size() == 3, "Detached stop and occupied bus survive restart")


func _shortened_switch_save() -> void:
	var path := _directory.path_join("shortened-switch.json")
	await _fresh_world(path)
	_line(Vector2(200, 300), Vector2(1000, 300))
	var track = _world._tracks[0]
	var junction := preload("res://scripts/rail_junction.gd").new()
	junction.position = Vector2(900, 300)
	for direction in [-1.0, 1.0]:
		junction.ports.append({"track": track, "origin": track, "offset": 700.0, "direction": direction, "tangent": Vector2.RIGHT * direction})
	_world.add_child(junction)
	_world._switches.append(junction)
	var curve := Curve2D.new()
	curve.add_point(Vector2(200, 300))
	curve.add_point(Vector2(600, 300))
	track.use_curve(curve, false)
	_world._refresh_station_stops()
	_check(not junction.active and junction.ports.all(func(port): return port.track == null and port.offset == 0), "Shortened track disconnects unreachable switch ports without stale offsets")
	_check(_world._save_world() == OK and Store.load_world(path).status == "loaded", "Detached switch round trips through a real isolated save")


func _background_saves() -> void:
	var path := _directory.path_join("background.json")
	await _fresh_world(path)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	for x in 80:
		for y in 64: _world._landscape.cells[Vector2i(x, y)] = "forest"
	var first := Store.capture(_world)
	_world._autosave_world()
	_check(_world._save_job.active(), "Autosave starts an independent snapshot writer")
	_world._landscape.cells[Vector2i(0, 0)] = "field"
	_world._camera.position += Vector2(120, 30)
	_world._camera.force_update_scroll()
	var latest := Store.capture(_world)
	_world._autosave_world()
	_check(_world._save_pending, "Edits while writing coalesce into a pending latest snapshot")
	_check(_world._save_world() == OK and not _world._save_job.active() and not _world._save_pending, "Forced save joins older writer before committing the newest state")
	_check(_same(Store.load_world(path).data, latest), "An older worker cannot overwrite the forced final snapshot")
	_check(_same(Store.load_world(path + ".bak").data, first), "Background snapshot owns its terrain and camera; backup contains the original snapshot")
	for i in 3: await process_frame
	_check(_same(Store.load_world(path).data, latest), "Completed worker has no delayed stale write after a synchronous flush")
	_world.save_path = _directory.path_join("missing/background.json")
	_world._autosave_world()
	var deadline := Time.get_ticks_msec() + 5000
	while _world._save_job.active() and Time.get_ticks_msec() < deadline: await process_frame
	_check(not _world._save_job.active() and _world._last_save_error != OK and _world._toolbar._save_notice.visible, "Background write failure reaches the visible save notice")
	_world.save_path = path
	_world.automatic_updates_enabled = false
	_world._autosave_world()
	deadline = Time.get_ticks_msec() + 5000
	while _world._save_job.active() and Time.get_ticks_msec() < deadline: await process_frame
	_check(not _world._save_job.active() and _world._last_save_error == OK and not _world._toolbar._save_notice.visible, "A successful background retry clears the error")
	# Pause must save the last edit even when a previous checkpoint is in flight.
	_world._autosave_world()
	_world._landscape.cells[Vector2i(-1, -1)] = "field"
	latest = Store.capture(_world)
	_world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(not _world._save_job.active() and _same(Store.load_world(path).data, latest), "Android pause flushes in-flight autosave and the latest completed edit")
	# Destruction must join a live worker; use its own path and no pending edits.
	_world.save_path = _directory.path_join("background-exit.json")
	_world._autosave_world()
	_world.free()
	_check(Store.load_world(_directory.path_join("background-exit.json")).status == "loaded", "Leaving the scene joins the writer instead of destroying an active thread")
	_world = null
	await _fresh_world(path)


## Waits until the scheduled autosave of the last edit has reached the disk.
func _await_autosaves() -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while (_world._save_dirty or _world._save_job.active()) and Time.get_ticks_msec() < deadline: await process_frame
	_check(not _world._save_dirty and not _world._save_job.active(), "The scheduled autosave finishes within its time limit")


func _autosave_frequency() -> void:
	var path := _directory.path_join("frequency.json")
	await _fresh_world(path, false)
	_check(_world._autosave_delay == 2 and _world._autosave_min_interval == 10 and _world._checkpoint_timer.wait_time == 30, "Production policy batches edits after two seconds, at most every ten; motion checkpoint is thirty seconds")
	# Exercise real timers at shorter intervals; no simulated clock or skipped I/O.
	_world._autosave_delay = 0.05
	_world._autosave_min_interval = 0.3
	_world._checkpoint_timer.stop()
	_world.record_object_history = true
	var edited := Time.get_ticks_msec()
	_line(Vector2(200, 350), Vector2(900, 350))
	# The quiet period is read from the timer: on a busy machine a fixed short wait can outlast it.
	_check(not _world._save_timer.is_stopped() and is_equal_approx(_world._save_timer.wait_time, 0.05) and not _world._save_job.active() and not FileAccess.file_exists(path), "Completed edit waits for a quiet period before saving")
	# The debounce starts a worker; wait for its atomic rename.
	var write_deadline := Time.get_ticks_msec() + 5000
	while (not FileAccess.file_exists(path) or _world._save_job.active()) and Time.get_ticks_msec() < write_deadline: await process_frame
	_check(Store.load_world(path).status == "loaded", "First batched edit is saved after the real debounce timer")
	var initial := FileAccess.get_file_as_string(path)
	_check(_world._last_autosave_msec >= edited and _world._last_autosave_msec <= Time.get_ticks_msec(), "The first autosave records when it started")
	# The minimum interval is measured from here, as if that snapshot had only just started.
	var first_start := Time.get_ticks_msec()
	_world._last_autosave_msec = first_start
	_world._set_evening(true)
	_world._set_season("autumn")
	write_deadline = first_start + 5000
	while _world._last_autosave_msec == first_start and Time.get_ticks_msec() < write_deadline: await process_frame
	_check(_world._last_autosave_msec - first_start >= 300, "Rapid edits cannot start a second snapshot before the minimum interval")
	while _world._save_job.active() and Time.get_ticks_msec() < write_deadline: await process_frame
	var saved := Store.load_world(path)
	_check(saved.status == "loaded" and saved.data.evening and saved.data.season == "autumn", "A burst of edits coalesces into the newest completed world")
	_check(_same(Store.load_world(path + ".bak").data, JSON.parse_string(initial)), "One edit burst produces a single replacement and preserves its previous backup")
	_world._checkpoint_timer.wait_time = 0.05
	_world._checkpoint_timer.start()
	var last_start: int = _world._last_autosave_msec
	await _click_tool(Action.HAND)
	_stroke([Vector2(500, 180)])
	await create_timer(0.35).timeout
	_check(_world._last_autosave_msec == last_start and not _world._save_job.active(), "Idle checkpoints and tool or empty-ground taps do not create snapshots")
	_world._checkpoint_timer.stop()
	_world._pan_world(Vector2(50, 20))
	await create_timer(0.1).timeout
	_check(_world._last_autosave_msec == last_start and _world._save_timer.is_stopped(), "Camera motion alone does not start the edit debounce")
	var checkpoint_camera: Dictionary = Store.capture(_world).camera
	_world._checkpoint_timer.start()
	var checkpoint_saved: bool = await _await_saved_snapshot(path, func(data): return _same(data.get("camera"), checkpoint_camera))
	_world._checkpoint_timer.stop()
	_check(checkpoint_saved, "Periodic checkpoint eventually saves the new view")
	await _place_train(Vector2(600, 350))
	_world._save_world()
	var train = _world._trains[0]
	train.honk()
	train._process(0.25)
	await process_frame
	train.set_stopped(true)
	_check(_world._motion_dirty, "Simulation remembers a moving train even after it has stopped")
	var motion_head := float(train._head)
	_world._checkpoint_timer.start()
	var motion_saved: bool = await _await_saved_snapshot(path, func(data): return data.get("trains", []).size() == 1 and absf(float(data.trains[0].get("head", 0.0)) - motion_head) < 0.001)
	_world._checkpoint_timer.stop()
	_check(motion_saved, "Motion checkpoint saves the final stopped pose without new input")
	_world._set_season("winter")
	_world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(Store.load_world(path).data.season == "winter" and _world._save_timer.is_stopped(), "Pause bypasses both debounce and minimum interval and clears queued timers")
	_world._undo_last_track()
	_check(_world._save_dirty and not _world._save_timer.is_stopped(), "Undo explicitly marks the restored world for saving")
	_world._save_world()
	_world._redo_last_action()
	_check(_world._save_dirty and not _world._save_timer.is_stopped(), "Redo explicitly marks the restored world for saving")
	_world._save_world()
	train.set_stopped(false)
	_world.set_simulation_paused(true)
	_world._save_world()
	var paused_save: int = _world._last_autosave_msec
	_world._process(1)
	_world._checkpoint_world()
	_check(not _world._motion_dirty and not _world._save_job.active() and _world._last_autosave_msec == paused_save, "Paused moving vehicles do not dirty the world or repeat unchanged checkpoints")
	_world._set_season("spring")
	_check(_world._save_dirty and _world._save_world() == OK and Store.load_world(path).data.season == "spring", "Construction and environment changes still save while simulation is paused")
	_world.set_simulation_paused(false)
	_world._process(0.1)
	_check(_world._motion_dirty, "Resuming simulation restores motion checkpoint tracking")


func _terminal_save() -> void:
	var path := _directory.path_join("terminal.json")
	await _fresh_world(path)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(120, 360), Vector2(700, 360)])])
	_world._traffic.reconcile()
	var terminal := Main.BusTerminal.new()
	terminal.world = _world
	_world.add_child(terminal)
	terminal.place_near(Vector2(700, 360))
	_world._features.append(terminal)
	_world._traffic.adopt_network()
	_world._select_tool(Action.BUS)
	_world._place_car(Vector2(600, 373))
	var bus = _world._cars[0]
	for i in 900:
		_world._traffic.step(1.0 / 60)
		if bus.dwell_remaining > 0: break
	var person := Main.Cargo.new()
	person.character_kind = "person"
	bus.seats[0].add_child(person)
	bus.seats[0].load_item = person
	_world._cargo.append(person)
	var pose: Vector2 = bus.position
	_check(bus.dwell_remaining > 0 and _world._save_world() == OK, "Loaded bus at terminal saves to isolated JSON")
	await _fresh_world(path)
	_world._traffic.set_process(false)
	bus = _world._cars[0]
	_check(_world._features[0].kind == "bus_terminal" and bus.turn.get("terminal", false) and bus.position.distance_to(pose) < 0.01 and bus.seats[0].load_item != null, "Actual restart restores terminal, precise loop pose and passenger")
	bus.stopped = false
	for i in 900:
		_world._traffic.step(1.0 / 60)
		if bus.direction == -1 and bus.turn.is_empty(): break
	_check(bus.direction == -1 and bus.turn.is_empty(), "Restarted bus finishes saved loop into correct return lane")


func _garden_save() -> void:
	var path := _directory.path_join("garden.json")
	await _fresh_world(path)
	_world._select_tool(Action.GARDEN)
	_world._begin_feature(Vector2(600,350))
	_world._finish_feature()
	_world._clear_press()
	_world._features[0].rotation = 0.4
	_world._set_season("autumn")
	_check(_world._save_world() == OK,"Garden saves to a private real disk file")
	await _fresh_world(path)
	_check(_world._features.size() == 1 and _world._features[0] is Main.Garden and is_equal_approx(_world._features[0].rotation,0.4) and _world._season == "autumn","Actual restart restores garden position, heading and season")
	_world._select_tool(Action.LAMP)
	_world._begin_feature(Vector2(1000,550))
	_world._finish_feature()
	_world._clear_press()
	_check(_world._features.size() == 2 and _world._save_world() == OK,"Garden and lamp save together in the combined world format")
	var together := Store.capture(_world)
	await _fresh_world(path)
	_check(_world._features.size() == 2 and _world._features.any(func(f): return f is Main.Garden) and _world._features.any(func(f): return f is Main.Lamp),"Actual restart keeps both garden and lamp types")
	var legacy: Dictionary = together.duplicate(true)
	legacy.version = 29
	legacy.features = legacy.features.filter(func(f): return f.kind == "lamp")
	legacy = Store._upgrade(legacy)
	_check(Store.validate(legacy) and legacy.features.size() == 1 and legacy.features[0].kind == "lamp","Version 29 lamp worlds migrate without losing lamps or adding gardens")
	var pier := Main.Pier.new()
	pier.world = _world
	pier.position = Vector2(400, 300)
	pier.rotation = 0.6
	pier.dock_offset = 1.0
	pier.flag = 0
	_world.add_child(pier)
	_world._features.append(pier)
	var rabbit := Main.Cargo.new()
	rabbit.character_kind = "rabbit"
	pier.add_child(rabbit)
	rabbit.place(pier, Vector2(-10, 0), false)
	_world._cargo.append(rabbit)
	_check(_world._save_world() == OK, "Rotated pier with rabbit saves to isolated JSON")
	await _fresh_world(path)
	var restored_pier = _world._features.filter(func(f): return f is Main.Pier)[0]
	var restored_rabbit = _world._cargo[0]
	_check(restored_rabbit.character_kind == "rabbit" and restored_rabbit.get_parent() == restored_pier
		and not is_zero_approx(restored_rabbit.rotation) and is_equal_approx(restored_rabbit.rotation, restored_rabbit._rest_rotation(restored_pier)),
		"Restart keeps animal rest rotation on rotated pier")


## Parita ukládání a historie: reprezentativní entity, prostředí a vazby projdou
## stejným významem přes JSON, Zpět/Znovu i běžící simulaci.
func _save_history_parity() -> void:
	var path := _directory.path_join("parity.json")
	await _fresh_world(path, false)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	_world._traffic.set_process(false)
	_line(Vector2(200, 400), Vector2(1100, 400))
	await _place_train(Vector2(600, 400))
	await TestSupport.select_station(self, _world)
	_stroke([Vector2(400, 320)])
	TestSupport.settle_animations(self)
	if not _check(_world._tracks.size() == 1 and _world._all_stations().size() == 1 and _world._trains.size() == 1,
		"Parity fixture holds a track, a station and a train"):
		await _finish()
		return
	var track = _world._tracks[0]
	var station = _world._all_stations()[0]
	var train = _world._trains[0]
	var playground = _parity_feature(Main.Playground.new(), Vector2(760, 200))
	playground.swing_angle = 0.3
	playground.swing_speed = 1.1
	playground.carousel_angle = 1.0
	playground.carousel_speed = 0.4
	var garden = _parity_feature(Main.Garden.new(), Vector2(950, 230))
	garden.set_growth([0.2, 0.4, 0.6, 0.8])
	var lamp = _parity_feature(Main.Lamp.new(), Vector2(760, 260))
	lamp.host = playground
	lamp.socket = 1
	var cottage = Main.RailFeature.new()
	cottage.kind = "cottage"
	_parity_feature(cottage, Vector2(300, 560))
	var bridge = Main.RailFeature.new()
	bridge.kind = "bridge"
	bridge.attached_track = track
	bridge.dock_offset = 400.0
	bridge.half_length = 120.0
	bridge.creates_water = false
	_parity_feature(bridge, Vector2(600, 400))
	var depot = _parity_feature(Main.Depot.new(), Vector2(500, 560))
	depot.door_open = true
	var rocks = _parity_feature(Main.RockCluster.new(), Vector2(650, 560))
	rocks.variant = 2
	_parity_feature(Main.Snowman.new(), Vector2(720, 560))
	var stop = _parity_feature(Main.BusStop.new(), Vector2(350, 470))
	stop.flag = 3
	var pier = _parity_feature(Main.Pier.new(), Vector2(1000, 470))
	pier.flag = 1
	pier.dock_offset = 1.0
	var person := Main.Cargo.new()
	person.character_kind = "person"
	person.person_color = Color("648fc0")
	_world._cargo_layer.add_child(person)
	person.place(train.cars[1], Vector2.ZERO, false)
	train.cars[1].load_item = person
	person.produce = "carrot"
	person.journey_wish = "garden"
	person.arrived = true
	person.play_time = 12.5
	person.home = cottage
	person.trip_to = station
	_world._cargo.append(person)
	_world._set_evening(true)
	_world._set_season("winter")
	_world._set_christmas(true)
	_world._set_weather("snow")
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	var fixture := Store.capture(_world)
	if not _check(Store.validate(fixture), "Parity fixture with every representative entity validates"):
		await _finish()
		return
	_check(_world._save_world() == OK, "Parity fixture saves to its isolated JSON file")

	# 1. Starší svět bez novějších volitelných polí dostane původní výchozí hodnoty.
	var older := fixture.duplicate(true)
	for record in older.stations:
		record.erase("helpers")
		record.erase("flag")
	for record in older.features:
		match record.kind:
			"bridge": record.erase("creates_water")
			"depot": record.erase("open")
			"garden": record.erase("growth")
			"playground": record.erase("carousel")
			"bus_stop": record.erase("flag")
	for record in older.cargo:
		record.erase("journey")
		record.erase("arrived")
		record.erase("play_time")
		record.erase("produce")
	var older_path := _directory.path_join("parity-older.json")
	_check(Store.validate(older), "Older world without the newer optional entity fields stays valid")
	_check(Store.save_world(older_path, older) == OK, "Older world without optional fields is written")
	await _fresh_world(older_path, false, "", "", "", true)
	var old_features := _parity_features()
	var old_station = _world._all_stations()[0]
	var old_person = _world._cargo[-1]
	var old_cottage = old_features.cottage
	var old_station_node = old_station
	_check(not old_station.helpers and old_station.flag == 0, "Older station defaults to no helpers and the world gives it its first pennant")
	_check(not old_features.depot.door_open and not old_features.bridge.creates_water and _world._streams.paths.size() == 1,
		"Older depot door defaults shut and an older bridge keeps its legacy water as a shared stream")
	_check(old_features.garden.growth == [0.0, 0.0, 1.0, 1.0], "Older garden defaults to empty beds and ripe trees")
	_check(old_features.playground.carousel_angle == 0.0 and is_equal_approx(old_features.playground.swing_angle, 0.3),
		"Older playground keeps its swing and starts the carousel at rest")
	_check(old_features.bus_stop.flag == 0 and old_features.pier.flag == 1, "Older stop receives the first pennant while the pier keeps its saved one")
	_check(old_person.produce == "" and old_person.journey_wish == "" and not old_person.arrived and old_person.play_time == 0.0,
		"Older cargo defaults to an ordinary crate that has not played or arrived")
	_check(is_same(old_person.home, old_cottage) and is_same(old_person.trip_to, old_station_node) and old_station_node.helpers == false,
		"Older cargo keeps its house and station links")

	# 2. Změna vlastností, uložení a znovunačtení zachová význam všech polí.
	await _fresh_world(path, false, "", "", "", true)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	_world._traffic.set_process(false)
	var live_features := _parity_features()
	var live_station = _world._all_stations()[0]
	var live_person = _world._cargo[-1]
	live_station.automatic_departure = true
	live_station.helpers = true
	live_station.flag = 4
	live_station.small = true
	live_features.bridge.creates_water = false
	live_features.depot.door_open = false
	live_features.rocks.variant = 1
	live_features.bus_stop.flag = 2
	live_features.pier.flag = 3
	live_features.playground.swing_angle = -0.4
	live_features.playground.swing_speed = 2.2
	live_features.playground.carousel_angle = 2.5
	live_features.playground.carousel_speed = 0.9
	live_features.garden.set_growth([0.1, 0.3, 0.5, 0.7])
	live_features.lamp.socket = 2
	live_features.playground.sync_lamps(true)
	live_person.produce = "apple"
	live_person.play_time = 42.5
	live_person.journey_wish = "house"
	live_person.arrived = false
	live_person.home = live_features.cottage
	live_person.trip_to = live_station
	_world._set_evening(true)
	_world._set_season("winter")
	_world._set_christmas(true)
	_world._set_weather("snow")
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	var changed := Store.capture(_world)
	_check(Store.validate(changed), "Changed representative fields validate")
	_check(_world._save_world() == OK, "Changed representative fields save")
	await _fresh_world(path, false, "", "", "", true)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	var reloaded := Store.capture(_world)
	_check(_same(reloaded.stations, changed.stations), "Restart preserves station mode, helpers, pennant and size")
	_check(_same(reloaded.features, changed.features), "Restart preserves bridge, depot, rocks, playground, garden, lamp, stop and pier fields")
	_check(_same(reloaded.cargo, changed.cargo), "Restart preserves character, produce, play time, wish, arrival, home and trip")
	_check(reloaded.evening == true and reloaded.season == "winter" and reloaded.christmas == true and reloaded.weather == "snow",
		"Restart preserves evening, season, Christmas mode and weather")
	var saved_features := _parity_features()
	var saved_station = _world._all_stations()[0]
	var saved_person = _world._cargo[-1]
	_check(saved_features.garden.growth == [0.1, 0.3, 0.5, 0.7] and is_equal_approx(saved_features.playground.swing_angle, -0.4)
		and is_equal_approx(saved_features.playground.carousel_angle, 2.5) and saved_features.lamp.socket == 2,
		"Reloaded live nodes carry the changed garden, playground and lamp values")
	_check(is_same(saved_features.lamp.host, saved_features.playground) and is_same(saved_features.bridge.attached_track, _world._tracks[0])
		and is_same(saved_station.attached_track, _world._tracks[0]), "Reloaded socket lamp and buildings bind to the restored world")
	_check(is_same(saved_person.home, saved_features.cottage) and is_same(saved_person.trip_to, saved_station)
		and saved_person.play_time == 42.5 and saved_person.produce == "apple", "Reloaded cargo binds to the same restored house and station")

	# 3. Zpět a Znovu dají stejné hodnoty jako uložení; identita uzlů a vazeb zůstane.
	var undo_station = _world._all_stations()[0]
	var undo_features := _parity_features()
	var undo_person = _world._cargo[-1]
	undo_features.playground.set_process(false)
	undo_features.playground.carousel_speed = 0.9
	var before := Main.HistoryState.capture(_world)
	var before_json := Store.capture(_world)
	undo_person.play_time = 7.25
	undo_person.produce = ""
	undo_person.journey_wish = "garden"
	undo_person.arrived = true
	undo_features.depot.door_open = true
	undo_features.garden.set_growth([1.0, 1.0, 0.0, 0.0])
	undo_features.playground.carousel_angle = 0.0
	undo_features.playground.carousel_speed = 0.0
	undo_features.playground.swing_held = true
	undo_features.playground.carousel_held = true
	undo_station.helpers = false
	undo_station.flag = -1
	var after := Main.HistoryState.capture(_world)
	var after_json := Store.capture(_world)
	Main.HistoryState.apply(_world, before)
	var undone := Store.capture(_world)
	_check(_same(undone.features, before_json.features) and _same(undone.stations, before_json.stations) and _same(undone.cargo, before_json.cargo),
		"Undo restores exactly the values that saving restores")
	var undone_features := _parity_features()
	var undone_person = _world._cargo[-1]
	var undone_station = _world._all_stations()[0]
	_check(is_same(undone_features.depot, undo_features.depot) and is_same(undone_features.playground, undo_features.playground)
		and is_same(undone_person, undo_person) and is_same(undone_station, undo_station), "Undo keeps the original node identities")
	_check(is_equal_approx(undone_features.depot.barrier, 0.0) and is_equal_approx(undone_features.playground.carousel_speed, 0.9)
		and not undone_features.playground.swing_held and not undone_features.playground.carousel_held,
		"Undo updates depot barrier, carousel speed and clears playground drag state")
	_check(undone_person.play_time == 42.5 and undone_person.produce == "apple" and not undone_person.arrived
		and is_same(undone_person.home, undone_features.cottage) and is_same(undone_person.trip_to, undone_station),
		"Undo keeps cargo time, cargo links and the socket lamp host")
	_check(is_same(undone_features.lamp.host, undone_features.playground) and is_same(undone_features.bridge.attached_track, _world._tracks[0])
		and is_same(undone_station.attached_track, _world._tracks[0]), "Undo keeps building, lamp and station bindings")
	undone_features.playground.swing_held = true
	undone_features.playground.carousel_held = true
	Main.HistoryState.apply(_world, after)
	var redone := Store.capture(_world)
	_check(_same(redone.features, after_json.features) and _same(redone.stations, after_json.stations) and _same(redone.cargo, after_json.cargo),
		"Redo restores exactly the values of the changed world")
	_check(is_equal_approx(undo_features.depot.barrier, 1.0) and is_equal_approx(undo_features.playground.carousel_speed, 0.0)
		and not undo_features.playground.swing_held and not undo_features.playground.carousel_held,
		"Redo updates depot barrier, carousel speed and clears playground drag state")
	var without_refs := before.duplicate(true)
	without_refs.stations = []
	without_refs.features = []
	without_refs.trains[0].choices = {}
	Main.HistoryState.apply(_world, without_refs)
	_check(undone_person.home == null and undone_person.trip_to == null,
		"History apply clears stale home and trip_to links when house or station is absent")
	Main.HistoryState.apply(_world, before)
	_check(_world._save_world() == OK, "Undone world still saves")
	await _fresh_world(path, false, "", "", "", true)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	var undone_reload := Store.capture(_world)
	_check(_same(undone_reload.features, before_json.features) and _same(undone_reload.stations, before_json.stations)
		and _same(undone_reload.cargo, before_json.cargo), "Saving after undo matches the undo snapshot after restart")

	# 4. Běžící simulace: uložení ani Zpět nesmí rozbít vazby; časové hodnoty se neporovnávají bitově.
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	_world.set_simulation_paused(false)
	var running_features := _parity_features()
	var running_person = _world._cargo[-1]
	var running_station = _world._all_stations()[0]
	# The moving train is the live part here; let the playground come to rest so
	# the saved pose is a stable value and not a random point of its swing.
	running_features.playground.swing_angle = 0.0
	running_features.playground.swing_speed = 0.0
	running_features.playground.carousel_angle = 0.0
	running_features.playground.carousel_speed = 0.0
	running_features.playground.refresh()
	var running_train = _world._trains[0]
	running_train.set_process(false)
	running_train.set_stopped(false)
	for i in 12:
		running_train._process(1.0 / 30.0)
	var live_before := Main.HistoryState.capture(_world)
	var live_before_json := Store.capture(_world)
	for i in 12:
		running_train._process(1.0 / 30.0)
	var moved_head: float = running_train._head
	_check(absf(moved_head - float(live_before_json.trains[0].head)) > 0.01, "A running train really advances between snapshots")
	Main.HistoryState.apply(_world, live_before)
	var applied_head: float = _world._trains[0]._head
	_check(is_finite(applied_head) and is_same(_world._trains[0], running_train), "Undo keeps the running train node and a finite pose")
	_check(is_same(running_features.lamp.host, running_features.playground) and is_same(running_person.home, running_features.cottage)
		and is_same(running_person.trip_to, running_station) and is_same(running_station.attached_track, _world._tracks[0]),
		"Undo during simulation keeps every cargo and building link")
	var expected_head: float = _world._trains[0]._head
	var expected_swing: float = running_features.playground.swing_angle
	_check(_world._save_world() == OK, "Running world saves without breaking links")
	await _fresh_world(path, false, "", "", "", true)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	var restarted_features := _parity_features()
	var restarted_person = _world._cargo[-1]
	var restarted_station = _world._all_stations()[0]
	_check(absf(_world._trains[0]._head - expected_head) < 0.001, "Restart keeps the train where the running world was saved")
	_check(is_same(restarted_person.home, restarted_features.cottage) and is_same(restarted_person.trip_to, restarted_station)
		and is_same(restarted_features.lamp.host, restarted_features.playground) and is_same(restarted_station.attached_track, _world._tracks[0]),
		"Restart after live simulation rebinds cargo, lamp and station to the new nodes")
	_check(is_equal_approx(restarted_features.playground.swing_angle, expected_swing) and _world._cargo[-1].play_time == 42.5,
		"Restart keeps live playground and character values without a false time match")

	# 5. Neplatné druhové hodnoty se odmítnou ještě před zápisem.
	var valid := Store.capture(_world)
	var at: Dictionary = {}
	for i in valid.features.size():
		at[valid.features[i].kind] = i
	for change in [
		[["variant"], 99, "rocks"], [["variant"], 1, "snowman"],
		[["growth"], [0.0, 0.5, 0.5], "garden"], [["growth"], [0.0, 1.5, 0.0, 0.0], "garden"],
		[["growth"], [0.0, NAN, 0.0, 0.0], "garden"], [["growth"], "ripe", "garden"],
		[["swing"], [2.0, 0.0], "playground"], [["swing"], [0.0, 4.1], "playground"],
		[["swing"], [0.0, -4.1], "playground"], [["swing"], [NAN, 0.0], "playground"],
		[["swing"], [0.0, INF], "playground"], [["swing"], ["swing", 0.0], "playground"],
		[["carousel"], TAU + 1.0, "playground"], [["carousel"], NAN, "playground"],
		[["carousel"], "spin", "playground"], [["creates_water"], "no", "bridge"],
		[["open"], "yes", "depot"], [["flag"], "red", "bus_stop"],
		[["flag"], INF, "bus_stop"], [["flag"], -1, "pier"], [["flag"], 99, "pier"]]:
		var broken := valid.duplicate(true)
		broken.features[at[change[2]]][change[0][0]] = change[1]
		_check(not Store.validate(broken), "Malformed feature field is rejected: %s/%s" % [change[2], change[0][0]])
	var missing_swing := valid.duplicate(true)
	missing_swing.features[at.playground].erase("swing")
	_check(not Store.validate(missing_swing), "A playground without its swing state is rejected")
	for change in [["play_time", -1.0], ["play_time", NAN], ["play_time", INF], ["produce", "stone"], ["journey", "moon"], ["journey", 5], ["arrived", "yes"]]:
		var broken := valid.duplicate(true)
		broken.cargo[-1][change[0]] = change[1]
		_check(not Store.validate(broken), "Malformed cargo value is rejected: " + change[0])
	for change in [["automatic_departure", "yes"], ["small", 1], ["helpers", "yes"], ["flag", "red"]]:
		var broken := valid.duplicate(true)
		broken.stations[0][change[0]] = change[1]
		_check(not Store.validate(broken), "Malformed station value is rejected: " + change[0])
	for change in [["evening", "yes"], ["season", "monsoon"], ["christmas", 1], ["weather", "hail"]]:
		var broken := valid.duplicate(true)
		broken[change[0]] = change[1]
		_check(not Store.validate(broken), "Malformed environment value is rejected: " + change[0])
	var old_environment := valid.duplicate(true)
	old_environment.version = 10
	old_environment.erase("season")
	old_environment.erase("christmas")
	old_environment.erase("weather")
	old_environment = Store._upgrade(old_environment)
	_check(Store.validate(old_environment) and old_environment.season == "summer" and old_environment.christmas == false
		and old_environment.weather == "clear", "Version-ten environment migrates to the shared defaults")


## Přidá do světa entitu postavenou přímo, bez průchodu nástrojem.
func _parity_feature(feature, at: Vector2):
	feature.world = _world
	feature.position = at
	_world.add_child(feature)
	feature.set_process(false)
	_world._features.append(feature)
	return feature


func _parity_features() -> Dictionary:
	var result := {}
	for feature in _world._features:
		result[feature.kind] = feature
	return result



func _playground_save() -> void:
	var path := _directory.path_join("playground.json")
	await _fresh_world(path)
	_world._select_tool(Action.PLAYGROUND)
	_world._begin_feature(Vector2(600, 350))
	_world._finish_feature()
	_world._clear_press()
	var park = _world._features[0]
	_world._select_tool(Action.PERSON)
	_world._place_person(park.to_global(park.Art.project(park.slot_pose("slide"))))
	park.set_process(false)
	park.step(0.7)
	park.set_process(false)
	_check(_world._save_world() == OK, "Mid-slide playground saves to its private disk file")
	await _fresh_world(path)
	park = _world._features[0]
	park.set_process(false)
	_check(_world._cargo.size() == 1 and _world._cargo[0].get_parent() == park and _world._cargo[0].play_progress >= 0.25, "Real restart restores playground passenger and slide progress")
	park.step(3)
	_check(_world._cargo[0].play_slot.is_empty(), "Reloaded passenger completes slide without loss")


## The Christmas mode is a choice kept in a winter world: it survives a restart, follows the
## season and the month, undoes like the season, and is off in worlds saved before version 38.
func _christmas_save() -> void:
	var path := _directory.path_join("christmas.json")
	await _fresh_world(path)
	_world.set_calendar_month(12)
	_world._set_season("winter")
	_check(not _world._christmas and not _world.christmas_active(), "A new winter world starts without the Christmas mode")
	_world._set_christmas(true)
	_check(_world.christmas_active(), "The Christmas mode shows in December winter once switched on")
	_check(_world._save_world() == OK, "Christmas world saves to its private file")
	var saved := Store.load_world(path)
	_check(saved.status == "loaded" and saved.data.christmas == true, "The saved world records the Christmas mode")
	await _fresh_world(path)
	_world.set_calendar_month(12)
	_check(_world._season == "winter" and _world.christmas_active(), "Real restart in December restores the Christmas mode in winter")
	_world.set_calendar_month(1)
	_check(not _world.christmas_offered() and not _world.christmas_active() and _world._christmas, "In January the choice is kept but no Christmas world is shown")
	_world.set_calendar_month(12)
	_world._set_season("summer")
	_check(not _world.christmas_active() and _world._christmas, "Outside winter the Christmas mode is inactive and the choice stays")
	_world._set_season("winter")
	_check(_world.christmas_active(), "Back in December winter the kept choice shows again")
	_world.record_object_history = true
	_world._set_christmas(false)
	_world._undo_last_track()
	_check(_world._christmas, "Undo brings the Christmas mode back")
	_world._redo_last_action()
	_check(not _world._christmas and not _world.christmas_active(), "Redo switches the Christmas mode off again")
	_world.record_object_history = false
	_world.set_calendar_month(0)
	var old: Dictionary = saved.data.duplicate(true)
	old.version = 37
	old.erase("christmas")
	old = Store._upgrade(old)
	_check(Store.validate(old) and old.christmas == false, "Version 37 worlds migrate with the Christmas mode off")
	var broken: Dictionary = saved.data.duplicate(true)
	broken.christmas = "yes"
	_check(not Store.validate(broken), "A Christmas flag that is not a boolean is rejected")


## Automatic season cycling survives a restart from the saved remaining time
## (never from wall-clock catch-up), older worlds migrate to off at ten
## minutes, and malformed cycle values are rejected before writing.
func _season_auto_save() -> void:
	var path := _directory.path_join("season_auto.json")
	await _fresh_world(path)
	_check(not _world._season_auto and _world._season_auto_minutes == 10 and is_equal_approx(_world._season_auto_remaining, 600.0), "A new world starts with automatic seasons off at ten minutes")
	_world._set_season("spring")
	_world._set_season_auto(true)
	_world.advance_season_cycle(250.0)
	_check(_world._season == "spring" and is_equal_approx(_world._season_auto_remaining, 350.0), "The countdown runs inside the current season")
	_check(_world._save_world() == OK, "Season cycle world saves to its private file")
	var saved := Store.load_world(path)
	_check(saved.status == "loaded" and saved.data.season == "spring" and saved.data.season_auto == true and int(saved.data.season_auto_minutes) == 10 and is_equal_approx(float(saved.data.season_auto_remaining), 350.0), "The saved world records the cycle switch, interval and remaining seconds")
	await _fresh_world(path)
	_check(_world._season == "spring" and _world._season_auto and _world._season_auto_minutes == 10 and _world._season_auto_remaining > 349.0 and _world._season_auto_remaining <= 350.0, "A restart continues the countdown from the saved remaining time")
	_world.advance_season_cycle(50.0)
	_world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var paused_saved := Store.load_world(path)
	_check(_world.simulation_paused and paused_saved.status == "loaded" and float(paused_saved.data.season_auto_remaining) > 295.0 and float(paused_saved.data.season_auto_remaining) <= 300.0, "Application pause saves the elapsed countdown with no other edit")
	await _fresh_world(path)
	_check(_world._season_auto and _world._season_auto_remaining > 295.0 and _world._season_auto_remaining <= 300.0, "A restart after the pause continues from the paused remaining time")
	for change in [["season_auto", "yes"], ["season_auto_minutes", 7], ["season_auto_minutes", 0], ["season_auto_minutes", 30], ["season_auto_minutes", 10.5], ["season_auto_minutes", "10"], ["season_auto_remaining", -1.0], ["season_auto_remaining", 601.0], ["season_auto_remaining", "600"], ["season_auto_remaining", NAN]]:
		var broken: Dictionary = saved.data.duplicate(true)
		broken[change[0]] = change[1]
		_check(not Store.validate(broken), "Malformed season cycle value is rejected: %s=%s" % [change[0], str(change[1])])
	var whole: Dictionary = saved.data.duplicate(true)
	whole.season_auto_minutes = 20.0
	whole.season_auto_remaining = 1200.0
	_check(Store.validate(whole), "Integral float minutes from JSON validate at their own interval")
	var old: Dictionary = saved.data.duplicate(true)
	old.version = 40
	old.erase("season_auto")
	old.erase("season_auto_minutes")
	old.erase("season_auto_remaining")
	old = Store._upgrade(old)
	_check(Store.validate(old) and old.version == Store.VERSION and old.season == "spring" and old.season_auto == false and int(old.season_auto_minutes) == 10 and is_equal_approx(float(old.season_auto_remaining), 600.0), "Version 40 worlds migrate to the cycle off at ten minutes and keep their season")


## A figure walking to a playground or to a station is saved with its goal. The station list is typed,
## so searching it for a playground once logged an engine error; any ERROR line fails this suite.
func _walk_goal_capture() -> void:
	await _fresh_world(_directory.path_join("walk_goal.json"))
	_world.multiple_stations_enabled = true
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	await _click_tool(Action.STATION)
	_stroke([Vector2(400, 320)])
	_world._select_tool(Action.PLAYGROUND)
	_world._begin_feature(Vector2(760, 150))
	_world._finish_feature()
	_world._clear_press()
	var park = _world._features[0]
	_world._select_tool(Action.PERSON)
	_world._place_person(Vector2(760, 330))
	# The station puts its own passengers on the platform; only the figure placed on the ground counts here.
	var ground := _world._cargo.filter(func(item): return "character_kind" in item and not item.character_kind.is_empty() and item.get_parent() == _world._cargo_layer)
	_check(ground.size() == 1 and _world._stations.size() == 1, "Town with a station and a playground holds one figure on the ground")
	var person = ground[0]
	person.walk_goal = {"node": park, "slot": "door"}
	var walking := _walking_records(Store.capture(_world))
	_check(walking.size() == 1 and walking[0].walk_feature == _world._features.find(park) and walking[0].walk_station == -1, "Figure walking to a playground keeps its playground index")
	person.walk_goal = {"node": _world._all_stations()[0], "slot": "platform"}
	walking = _walking_records(Store.capture(_world))
	_check(walking.size() == 1 and walking[0].walk_feature == -1 and walking[0].walk_station == 0, "Figure walking to a station keeps its station index")
	person.walk_goal = {}


func _walking_records(data: Dictionary) -> Array:
	return data.cargo.filter(func(record): return record.has("walk_feature"))


## Android Back never ends the game, so leaving it must save the last finished edit
## at once, also over a running autosave.
func _background_saves_last_edit() -> void:
	for variant in [[false, Node.NOTIFICATION_APPLICATION_PAUSED], [true, Node.NOTIFICATION_APPLICATION_PAUSED], [false, Node.NOTIFICATION_APPLICATION_FOCUS_OUT]]:
		var job_running: bool = variant[0]
		var what: int = variant[1]
		var label := "%s (notification %d)" % ["with a save running" if job_running else "before any autosave", what]
		var path := _directory.path_join("background-%s-%d.json" % [job_running, what])
		await _fresh_world(path)
		_world._save_timer.stop()
		_world._checkpoint_timer.stop()
		var quits := [0]
		_world.quit_game = func(): quits[0] += 1
		if job_running:
			for x in 80:
				for y in 64: _world._landscape.cells[Vector2i(x, y)] = "forest"
			_world._autosave_world()
		_line(Vector2(200, 350), Vector2(800, 350))
		_world._save_timer.stop()
		_check(_world._tracks.size() == 1 and _world._save_job.active() == job_running and (job_running or not FileAccess.file_exists(path)), "A finished track is not on disk yet %s (precondition)" % label)
		for i in 2: _world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		_check(quits[0] == 0 and _world._save_dirty, "Back on the map neither quits nor loses the unsaved edit %s" % label)
		# Home, the screen going off and recents all report the background first.
		# The file is read in the same call stack: nothing may run after it.
		_world.notification(what)
		var saved: Dictionary = Store.load_world(path)
		_check(saved.get("data", {}).get("tracks", []).size() == 1 and not _world._save_job.active() and not _world._save_dirty, "Going to the background saves the finished track at once %s" % label)
		_world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		for i in 3: await process_frame
		var again: Dictionary = Store.load_world(path)
		_check(quits[0] == 0 and _world._last_save_error == OK and not _world._save_job.active() and again.status == "loaded" and not again.recovered and _same(again.data.tracks, saved.get("data", {}).get("tracks", [])), "A second save from going to the background is harmless %s" % label)
		_world.set_simulation_paused(false)
		root.close_requested.emit()
		_check(quits[0] == 1, "Closing the window still ends the game %s" % label)


func _close_probe(path: String) -> void:
	await _fresh_world(path)
	_line(Vector2(200, 350), Vector2(900, 350))
	_world._zoom_at(Vector2(600, 300), 1.5)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	TestSupport.stop_world_audio(_world)
	await create_timer(0.1).timeout
	create_timer(2).timeout.connect(func(): quit(2))
	root.close_requested.emit()


func _building_aids_config_checks() -> void:
	var world_file := _directory.path_join("aids-world.json")
	var graphics := _directory.path_join("aids-graphics.cfg")
	await _fresh_world(world_file, true, "", "", graphics)
	_check(not _world._toolbar.grid_enabled and not _world._toolbar.magnet_enabled, "Missing graphics.cfg defaults both building aids to off")

	_write_text(graphics, "[graphics]\nshadows_3d=false\nperformance_info=true\nchase_camera=true\n[other]\nnote=\"keep\"\n")
	await _fresh_world(world_file, true, "", "", graphics)
	_check(not _world._toolbar.grid_enabled and not _world._toolbar.magnet_enabled and not _world.shadows_3d and _world.performance_info and _world.chase_camera, "Missing building_aids section defaults to off while preserving graphics settings")

	# Toggle Grid via real touch on GRID_AID with a house tool, keeping Magnet off.
	_world._select_tool(Action.COTTAGE)
	await process_frame
	var grid_btn: Vector2 = _world._toolbar._buttons[Action.GRID_AID].get_global_rect().get_center()
	_touch(0, true, grid_btn)
	_touch(0, false, grid_btn)
	_check(_world._toolbar.grid_enabled and not _world._toolbar.magnet_enabled and not FileAccess.file_exists(graphics + ".tmp"), "Toggling Grid saves immediately without leaving a temp file")
	var cfg := ConfigFile.new()
	_check(cfg.load(graphics) == OK and cfg.get_value("building_aids", "grid", false) is int and cfg.get_value("building_aids", "grid", false) == 1 and cfg.get_value("building_aids", "magnet", true) == false and cfg.get_value("graphics", "shadows_3d", true) == false and cfg.get_value("graphics", "performance_info", false) == true and cfg.get_value("graphics", "chase_camera", false) == true and cfg.get_value("other", "note", "") == "keep", "Saving building aids preserves all other sections and keys")

	# New persistent instance loads independent values (Grid on, Magnet off).
	await _fresh_world(world_file, true, "", "", graphics)
	_check(_world._toolbar.grid_enabled and not _world._toolbar.magnet_enabled, "Restarting loads independent Grid=true and Magnet=false")

	# Place a house, drag it in Hand, and toggle Magnet via isolated second touch on MAGNET_AID.
	_world._roads.replace([PackedVector2Array([Vector2(180, 400), Vector2(900, 400)])])
	var house := Main.RailFeature.new()
	house.kind = "cottage"
	house.position = Vector2(360, 325)
	house.world = _world
	_world.add_child(house)
	_world._features.append(house)
	_world._select_tool(Action.HAND)
	await process_frame
	_touch(0, true, _screen(house.position))
	_touch_drag(0, _screen(Vector2(450, 350)))
	var mag_btn: Vector2 = _world._toolbar._buttons[Action.MAGNET_AID].get_global_rect().get_center()
	_touch(1, true, mag_btn)
	_touch(1, false, mag_btn)
	_touch(0, false, _screen(Vector2(450, 350)))
	_check(_world._toolbar.magnet_enabled and _world._toolbar.grid_enabled and _world._save_world() == OK, "Second-finger Magnet toggle in Hand enables Magnet alongside Grid")

	# Restart loads both enabled aids while WorldStore omits aid toggle state.
	await _fresh_world(world_file, true, "", "", graphics)
	var captured := Store.capture(_world)
	_check(_world._toolbar.grid_enabled and _world._toolbar.magnet_enabled and Store.validate(captured) and not captured.has("grid_enabled") and not captured.has("magnet_enabled") and _world._features.size() == 1, "Restart restores both building aids independently of WorldStore")

	# Invalid value types fall back to false per key without discarding valid sibling key.
	_write_text(graphics, "[graphics]\nshadows_3d=false\n[building_aids]\ngrid=true\nmagnet=\"yes\"\n")
	await _fresh_world(world_file, true, "", "", graphics)
	_check(_world._toolbar.grid_enabled and not _world._toolbar.magnet_enabled and not _world.shadows_3d, "Invalid Magnet value falls back to false while valid Grid and graphics settings stay intact")
	_write_text(graphics, "[building_aids]\ngrid=\"yes\"\nmagnet=0\n")
	await _fresh_world(world_file, true, "", "", graphics)
	_check(not _world._toolbar.grid_enabled and not _world._toolbar.magnet_enabled, "Invalid grid and non-boolean magnet values fall back to off")
	_write_text(graphics, "[building_aids]\ngrid=2\n")
	await _fresh_world(world_file, true, "", "", graphics)
	_check(_world._toolbar.grid_mode == 2 and _world._toolbar.grid_enabled, "Restarting loads the 45° grid mode")

	# Unwritable destination reports notice in the existing style.
	_world.graphics_settings_path = _directory.path_join("missing/graphics.cfg")
	_world._toolbar.activate(Action.GRID_AID)
	_check(_world._toolbar._play_notice.visible, "Unwritable building aids path shows save error notice")

	# A corrupt graphics.cfg is never replaced: ConfigFile fails on the bad line, so the save must fail and keep the bytes.
	var corrupt := _directory.path_join("aids-corrupt-graphics.cfg")
	_write_text(corrupt, "[graphics]\nshadows_3d=false\n[building_aids]\ngrid=true\nbroken=???\n[other]\nnote=\"keep\"\n")
	var corrupt_bytes := FileAccess.get_file_as_bytes(corrupt)
	# Expected parse error is printed by Godot; silence only this single call.
	Engine.print_error_messages = false
	var parse_error := ConfigFile.new().load(corrupt)
	Engine.print_error_messages = true
	_check(parse_error == ERR_PARSE_ERROR, "Corrupt graphics.cfg fails to load with ERR_PARSE_ERROR")
	Engine.print_error_messages = false
	var corrupt_save := Main.GraphicsSettings.save_building_aids(corrupt, true, true)
	Engine.print_error_messages = true
	_check(corrupt_save != OK and FileAccess.get_file_as_bytes(corrupt) == corrupt_bytes and not FileAccess.file_exists(corrupt + ".tmp"), "Saving building aids over a corrupt graphics.cfg fails and keeps its bytes")

	# A missing graphics.cfg is created by the first save; the start without it keeps aids off.
	var missing := _directory.path_join("aids-missing-graphics.cfg")
	_check(Main.GraphicsSettings.save_building_aids(missing, true, false) == OK and Main.GraphicsSettings.load_building_aids(missing) == {"grid": 1, "magnet": false, "sidewalk": 0}, "Saving building aids creates a missing graphics.cfg")
	# The sidewalk aid is kept as 0, 1 or 2 beside the others; an older file without it reads as off and keeps its sections.
	var sidewalk_file := _directory.path_join("aids-sidewalk.cfg")
	_write_text(sidewalk_file, "[graphics]\nshadows_3d=false\n[building_aids]\ngrid=true\n")
	_check(Main.GraphicsSettings.load_building_aids(sidewalk_file) == {"grid": 1, "magnet": false, "sidewalk": 0}, "An older graphics.cfg without the sidewalk aid reads it as off")
	_check(Main.GraphicsSettings.save_building_aids(sidewalk_file, true, false, 2) == OK and Main.GraphicsSettings.load_building_aids(sidewalk_file).sidewalk == 2, "The sidewalk aid saves as both sides and reads back")
	var sidewalk_config := ConfigFile.new()
	sidewalk_config.load(sidewalk_file)
	_check(sidewalk_config.get_value("graphics", "shadows_3d", null) == false, "Saving the sidewalk aid keeps the other graphics settings")
	_check(Main.GraphicsSettings.save_building_aids(sidewalk_file, true, false, 7) == OK and Main.GraphicsSettings.load_building_aids(sidewalk_file).sidewalk == 2, "An out-of-range sidewalk aid is clamped to both sides on save")
	_write_text(sidewalk_file, "[building_aids]\nsidewalk=\"left\"\n")
	_check(Main.GraphicsSettings.load_building_aids(sidewalk_file).sidewalk == 0, "A non-integer sidewalk aid falls back to off")
	# The grid aid has three states: an older bool reads as 0 or 1, a number is clamped, anything else is off.
	var grid_file := _directory.path_join("aids-grid-modes.cfg")
	_write_text(grid_file, "[graphics]\nshadows_3d=false\n[building_aids]\ngrid=false\nmagnet=true\n")
	_check(Main.GraphicsSettings.load_building_aids(grid_file) == {"grid": 0, "magnet": true, "sidewalk": 0}, "An older grid=false reads as off")
	for case in [["true", 1], ["0", 0], ["1", 1], ["2", 2], ["7", 2], ["-3", 0], ["1.5", 0], ["\"2\"", 0], ["[1]", 0]]:
		_write_text(grid_file, "[building_aids]\ngrid=%s\n" % case[0])
		_check(Main.GraphicsSettings.load_building_aids(grid_file).grid == case[1], "Grid value %s reads as %d" % [case[0], case[1]])
	_write_text(grid_file, "[graphics]\nshadows_3d=false\n[other]\nnote=\"keep\"\n")
	for case in [[2, 2], [1, 1], [0, 0], [true, 1], [false, 0], [9, 2], [-4, 0]]:
		_check(Main.GraphicsSettings.save_building_aids(grid_file, case[0], false, 1) == OK and Main.GraphicsSettings.load_building_aids(grid_file).grid == case[1], "Saving grid %s reads back as %d" % [case[0], case[1]])
	var grid_config := ConfigFile.new()
	grid_config.load(grid_file)
	_check(grid_config.get_value("building_aids", "grid", null) is int and grid_config.get_value("graphics", "shadows_3d", null) == false and grid_config.get_value("other", "note", "") == "keep", "The grid mode is saved as an integer beside the other sections")
	var no_file := _directory.path_join("aids-start-without-file.cfg")
	await _fresh_world(world_file, true, "", "", no_file)
	_check(not FileAccess.file_exists(no_file) and not _world._toolbar.grid_enabled and not _world._toolbar.magnet_enabled, "Start without graphics.cfg keeps building aids off and writes nothing")
	_world._toolbar.activate(Action.GRID_AID)
	_check(FileAccess.file_exists(no_file) and Main.GraphicsSettings.load_building_aids(no_file).grid == 1, "First aid change after a start without graphics.cfg creates it")

	# With persistence_enabled=false, neither reads nor writes graphics_settings_path.
	_write_text(graphics, "[building_aids]\ngrid=true\nmagnet=true\n")
	var isolated = load("res://main.tscn").instantiate()
	isolated.persistence_enabled = false
	isolated.uploader_enabled = false
	isolated.updater_enabled = false
	isolated.graphics_settings_path = graphics
	root.add_child(isolated)
	await process_frame
	await process_frame
	_check(not isolated._toolbar.grid_enabled and not isolated._toolbar.magnet_enabled, "persistence_enabled=false skips loading building aids from config")
	isolated._toolbar.activate(Action.GRID_AID)
	var reloaded := Main.GraphicsSettings.load_building_aids(graphics)
	_check(reloaded.grid and reloaded.magnet, "persistence_enabled=false skips saving building aids to config")
	await TestSupport.dispose_world(self, isolated, 0.0)

	# Free Drive steering preference ([free_drive]): defaults, round-trip,
	# sanitization, corrupt-file preservation and Main wiring.
	var fd_missing := _directory.path_join("freedrive-missing.cfg")
	_check(Main.GraphicsSettings.load_free_drive(fd_missing) == {"steering_mode": "wheel", "tilt_sensitivity": 1.0, "assist_enabled": false}, "Missing graphics.cfg defaults Free Drive steering to the wheel at sensitivity 1")
	var fd_file := _directory.path_join("freedrive.cfg")
	_write_text(fd_file, "[graphics]\nshadows_3d=false\n[other]\nnote=\"keep\"\n")
	_check(Main.GraphicsSettings.save_free_drive(fd_file, {"steering_mode": "tilt", "tilt_sensitivity": 1.4}) == OK and Main.GraphicsSettings.load_free_drive(fd_file) == {"steering_mode": "tilt", "tilt_sensitivity": 1.4, "assist_enabled": false}, "Free Drive steering preference round-trips through graphics.cfg")
	var fd_config := ConfigFile.new()
	fd_config.load(fd_file)
	_check(fd_config.get_value("graphics", "shadows_3d", null) == false and fd_config.get_value("other", "note", "") == "keep", "Saving Free Drive steering keeps the other graphics settings")
	_check(Main.GraphicsSettings.save_free_drive(fd_file, {"steering_mode": "bogus", "tilt_sensitivity": 9.0}) == OK and Main.GraphicsSettings.load_free_drive(fd_file) == {"steering_mode": "wheel", "tilt_sensitivity": 1.6, "assist_enabled": false}, "An unknown steering mode sanitizes to the wheel and high sensitivity clamps to 1.6 on save")
	_check(Main.GraphicsSettings.save_free_drive(fd_file, {"steering_mode": "arrows", "tilt_sensitivity": 0.1}) == OK and Main.GraphicsSettings.load_free_drive(fd_file).tilt_sensitivity == 0.6, "Low tilt sensitivity clamps to 0.6 on save")
	_write_text(fd_file, "[free_drive]\nsteering_mode=\"tilt\"\ntilt_sensitivity=nan\n")
	_check(Main.GraphicsSettings.load_free_drive(fd_file) == {"steering_mode": "tilt", "tilt_sensitivity": 1.0, "assist_enabled": false}, "A nan tilt sensitivity in graphics.cfg falls back to 1.0 instead of poisoning steering")
	_write_text(fd_file, "[free_drive]\nsteering_mode=\"tilt\"\ntilt_sensitivity=inf\n")
	_check(Main.GraphicsSettings.load_free_drive(fd_file) == {"steering_mode": "tilt", "tilt_sensitivity": 1.0, "assist_enabled": false}, "An infinite tilt sensitivity in graphics.cfg falls back to 1.0")
	_check(Main.GraphicsSettings.save_free_drive(fd_file, {"steering_mode": "tilt", "tilt_sensitivity": NAN}) == OK and Main.GraphicsSettings.load_free_drive(fd_file).tilt_sensitivity == 1.0, "Saving a NaN tilt sensitivity sanitizes it to 1.0")
	_write_text(fd_file, "[free_drive]\nsteering_mode=\"arrows\"\ntilt_sensitivity=\"fast\"\n")
	_check(Main.GraphicsSettings.load_free_drive(fd_file) == {"steering_mode": "arrows", "tilt_sensitivity": 1.0, "assist_enabled": false}, "A non-numeric tilt sensitivity falls back to 1 while a valid mode survives")
	_write_text(fd_file, "[free_drive]\nsteering_mode=42\ntilt_sensitivity=1.25\n")
	_check(Main.GraphicsSettings.load_free_drive(fd_file) == {"steering_mode": "wheel", "tilt_sensitivity": 1.25, "assist_enabled": false}, "A non-string steering mode falls back to the wheel while a valid sensitivity survives")
	_check(Main.GraphicsSettings.save_free_drive(fd_file, {"steering_mode": "arrows", "tilt_sensitivity": 1.2, "assist_enabled": true}) == OK and Main.GraphicsSettings.load_free_drive(fd_file) == {"steering_mode": "arrows", "tilt_sensitivity": 1.2, "assist_enabled": true}, "The Driving Assistant preference round-trips beside the steering")
	for broken in ["1", "\"true\"", "nan", "[true]"]:
		_write_text(fd_file, "[free_drive]\nsteering_mode=\"tilt\"\nassist_enabled=%s\n" % broken)
		_check(Main.GraphicsSettings.load_free_drive(fd_file) == {"steering_mode": "tilt", "tilt_sensitivity": 1.0, "assist_enabled": false}, "A Driving Assistant value of %s falls back to off" % broken)
	var fd_corrupt := _directory.path_join("freedrive-corrupt.cfg")
	_write_text(fd_corrupt, "[free_drive]\nsteering_mode=\"tilt\"\nbroken=???\n")
	var fd_corrupt_bytes := FileAccess.get_file_as_bytes(fd_corrupt)
	Engine.print_error_messages = false
	var fd_corrupt_save := Main.GraphicsSettings.save_free_drive(fd_corrupt, {"steering_mode": "arrows", "tilt_sensitivity": 1.0})
	Engine.print_error_messages = true
	_check(fd_corrupt_save != OK and FileAccess.get_file_as_bytes(fd_corrupt) == fd_corrupt_bytes and not FileAccess.file_exists(fd_corrupt + ".tmp"), "Saving Free Drive steering over a corrupt graphics.cfg fails and keeps its bytes")
	_write_text(fd_file, "[free_drive]\nsteering_mode=\"arrows\"\ntilt_sensitivity=1.3\n")
	await _fresh_world(world_file, true, "", "", fd_file)
	_check(_world.free_drive_steering_mode == "arrows" and is_equal_approx(_world.free_drive_tilt_sensitivity, 1.3), "Restarting loads the saved Free Drive steering preference into Main")
	_world.request_free_drive_steering_mode("tilt")
	_check(_world.free_drive_steering_mode == "tilt" and Main.GraphicsSettings.load_free_drive(fd_file).steering_mode == "tilt", "Requesting a steering mode updates Main and persists it at once")
	_world.request_free_drive_steering_mode("bogus")
	_check(_world.free_drive_steering_mode == "wheel" and Main.GraphicsSettings.load_free_drive(fd_file).steering_mode == "wheel", "Requesting an unknown steering mode sanitizes to the wheel")
	_world.request_free_drive_steering_mode("wheel")
	_check(not _world._free_drive.assist_enabled, "A settings file without the Driving Assistant starts with it off")
	_world.request_free_drive_assist(true)
	_check(_world._free_drive.assist_enabled and Main.GraphicsSettings.load_free_drive(fd_file) == {"steering_mode": "wheel", "tilt_sensitivity": _world.free_drive_tilt_sensitivity, "assist_enabled": true}, "Switching the Driving Assistant on is saved at once and keeps the steering")
	_world.request_free_drive_steering_mode("arrows")
	_check(Main.GraphicsSettings.load_free_drive(fd_file).assist_enabled, "Changing the steering keeps the Driving Assistant")
	_check(not JSON.stringify(Store.capture(_world)).contains("assist"), "The Driving Assistant is never part of a saved world")
	await _fresh_world(world_file, true, "", "", fd_file)
	_check(_world._free_drive.assist_enabled and _world.free_drive_steering_mode == "arrows", "Restarting loads the Driving Assistant preference")
	_world.request_free_drive_assist(false)
	_world.request_free_drive_steering_mode("wheel")
	_check(not Main.GraphicsSettings.load_free_drive(fd_file).assist_enabled, "Switching it off is saved too")


## Character Art III: look is saved only with people, new looks come from the world
## counter, old records migrate from their saved content, and the A/B reference
## switch changes drawing only. The whole section uses its own temporary files.
func _look_save_checks() -> void:
	var path := _directory.path_join("looks.json")
	await _fresh_world(path, false)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	_check(_world.look_counter == 0, "A new world starts its look counter at zero")
	for i in 4:
		_world._select_tool(Action.PERSON)
		_world._place_person(Vector2(300 + i * 100, 500))
	_world._save_timer.stop()
	var people: Array = _world._cargo.filter(func(item): return item.is_person)
	if not _check(people.size() == 4 and _world.look_counter == 4, "Four real placements take four look seeds"):
		await _finish()
		return
	var expected_looks: Array = []
	for i in 4: expected_looks.append(PersonLooks.look_for_seed_v1(i))
	_check(people.map(func(item): return item.look) == expected_looks,
		"New people draw the frozen seed sequence, independent of colour and cargo order")
	var kept_look: int = people[0].look
	var saved_color: Color = people[0].person_color
	people[0].person_color = Color("d45a3c")
	_check(people[0].look == kept_look, "Changing the clothing colour never changes the look")
	people[0].place(_world._cargo_layer, Vector2(900, 560), false)
	_check(people[0].look == kept_look, "Moving a person across the ground never changes the look")
	people[0].person_color = saved_color
	var crate := Main.Cargo.new()
	_world._cargo_layer.add_child(crate)
	crate.position = Vector2(950, 560)
	_world._cargo.append(crate)
	_check(_world.look_counter == 4, "A crate does not consume a look seed")

	var snapshot := Store.capture(_world)
	var person_records: Array = snapshot.cargo.filter(func(record): return record.person == true)
	var crate_records: Array = snapshot.cargo.filter(func(record): return record.person != true)
	_check(person_records.size() == 4 and person_records.all(func(record): return record.has("look") and record.look is int),
		"The world snapshot stores an integer look for every person")
	_check(crate_records.all(func(record): return not record.has("look")),
		"Only people carry the look key in a saved world")
	_check(snapshot.has("look_counter") and snapshot.look_counter == 4 and snapshot.version == Store.VERSION,
		"The snapshot stores the counter and keeps world format version 41")
	_check(Store.validate(snapshot) and Store.save_world(path, snapshot) == OK,
		"A world with saved looks and the counter validates and writes")
	await _fresh_world(path, false)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	people = _world._cargo.filter(func(item): return item.is_person)
	_check(people.size() == 4 and people.map(func(item): return item.look) == expected_looks,
		"Actual restart preserves every saved look")
	_check(_world.look_counter == 4, "Actual restart preserves the saved look counter")
	_world._select_tool(Action.PERSON)
	_world._place_person(Vector2(300, 620))
	_world._save_timer.stop()
	var next_person = _world._cargo[-1]
	_check(next_person.look == PersonLooks.look_for_seed_v1(4) and _world.look_counter == 5,
		"A new person after loading continues the saved seed sequence")

	# A damaged value never rejects the world: it becomes look 0.
	var invalid := Store.capture(_world)
	var invalid_people: Array = invalid.cargo.filter(func(record): return record.person == true)
	for i in invalid_people.size():
		invalid_people[i].look = [-5, 999, "3", 1.5, true][i % 5]
	invalid.look_counter = -9
	_check(Store.validate(invalid), "Unknown look values and a damaged counter keep the world valid")
	var invalid_path := _directory.path_join("looks-invalid.json")
	_check(Store.save_world(invalid_path, invalid) == OK, "A world with damaged look values still writes")
	await _fresh_world(invalid_path, false)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	var damaged_people: Array = _world._cargo.filter(func(item): return item.is_person)
	_check(damaged_people.size() == invalid_people.size() and damaged_people.all(func(item): return item.look == 0),
		"Every unknown, negative or non-integer look safely becomes look 0")
	_check(_world.look_counter == invalid.cargo.size(),
		"A missing or damaged counter restarts at the number of saved cargo records")

	# JSON numbers are floats: range and integrality are checked before int().
	for nasty in [null, {}, [], 1e20, 1e300, "5", 2.5, true, -1e300]:
		_check(PersonLookAssign.saved_look(nasty) == 0,
			"Saved look %s safely becomes look 0" % str(nasty))
		_check(PersonLookAssign.restored_counter({"look_counter": nasty, "cargo": [1, 2, 3]}) == 3,
			"Saved look counter %s falls back to the cargo count" % str(nasty))
	_check(PersonLookAssign.saved_look(3) == 3 and PersonLookAssign.restored_counter({"look_counter": 4, "cargo": []}) == 4,
		"Valid look and counter values still survive the float-safe checks")
	var malformed := {"character": "person", "person": true, "color": [null, "bad", INF, {}],
		"position": ["x", {}], "parent": "ground"}
	var malformed_look := PersonLookAssign.migrate_look_v1(malformed, 0)
	_check(malformed_look >= 0 and malformed_look < PersonLooks.count(),
		"Malformed colour and position values still migrate to a valid look")

	# A huge JSON number must not overflow differently on PC and Android.
	var huge := Store.capture(_world)
	var huge_people: Array = huge.cargo.filter(func(record): return record.person == true)
	if not huge_people.is_empty(): huge_people[0].look = 1e20
	huge.look_counter = 1e300
	var huge_path := _directory.path_join("looks-huge.json")
	_check(Store.validate(huge) and Store.save_world(huge_path, huge) == OK,
		"A world with huge float look values still validates and writes")
	await _fresh_world(huge_path, false)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	_check(_world._cargo.filter(func(item): return item.is_person).all(func(item): return item.look == 0)
		and _world.look_counter == huge.cargo.size(),
		"Huge float look values load as look 0 and a safe cargo-count counter")

	# An old save without look migrates from the record content and its saved order.
	await _fresh_world(path, false)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	var legacy := Store.capture(_world)
	for record in legacy.cargo: record.erase("look")
	legacy.erase("look_counter")
	var legacy_expected := {}
	for i in legacy.cargo.size():
		if legacy.cargo[i].person == true:
			legacy_expected[i] = PersonLookAssign.migrate_look_v1(legacy.cargo[i], i)
	var reverse_expected := {}
	for i in range(legacy.cargo.size() - 1, -1, -1):
		if legacy.cargo[i].person == true:
			reverse_expected[i] = PersonLookAssign.migrate_look_v1(legacy.cargo[i], i)
	_check(legacy_expected == reverse_expected,
		"Migration gives the same look whichever order the records are visited in")
	_check(Store.validate(legacy) and Store.save_world(path, legacy) == OK,
		"An older world without looks or a counter still validates and writes")
	await _fresh_world(path, false)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	for i in legacy.cargo.size():
		if legacy.cargo[i].person == true:
			_check(_world._cargo[i].look == legacy_expected[i],
				"An older record migrates from its own saved content")
	_check(_world.look_counter == legacy.cargo.size(),
		"An older world without a counter starts new people above its cargo count")
	var migrated_snapshot := Store.capture(_world)
	_check(migrated_snapshot.cargo.filter(func(record): return record.person == true).all(func(record): return record.has("look")),
		"The first save after migration writes every migrated look")
	_check(Store.validate(migrated_snapshot) and Store.save_world(path, migrated_snapshot) == OK,
		"The migrated world writes again without changing its format")
	await _fresh_world(path, false)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	var remigrated := true
	for i in legacy.cargo.size():
		if legacy.cargo[i].person == true and _world._cargo[i].look != legacy_expected[i]: remigrated = false
	_check(remigrated, "A saved migrated look survives the next restart unchanged")

	# Otherwise identical records are kept apart by the cargo index, which is a
	# fixed property of the file. Without it, a whole wagon would share one look.
	var identical := {"character": "person", "person": true, "color": [0.2, 0.7, 0.3, 1.0],
		"position": [100.0, 200.0], "parent": "wagon", "train": 0, "wagon": 1}
	var forward: Array = []
	var backward := {}
	for i in 32:
		forward.append(PersonLookAssign.migrate_look_v1(identical, i))
	for i in range(31, -1, -1):
		backward[i] = PersonLookAssign.migrate_look_v1(identical, i)
	var same_in_reverse := true
	for i in 32:
		if forward[i] != backward[i]: same_in_reverse = false
	_check(same_in_reverse, "Identical old records keep their look regardless of the visiting order")
	var distinct := {}
	var adjacent_same := 0
	for i in 32:
		distinct[forward[i]] = true
		if i > 0 and forward[i] == forward[i - 1]: adjacent_same += 1
	_check(distinct.size() >= 10 and adjacent_same <= 8,
		"Identical old records spread over the catalogue instead of sharing one look")
	var sample := {"character": "person", "person": true, "color": [0.2, 0.7, 0.3, 1.0],
		"position": [100.0, 200.0], "parent": "station", "station": 0}
	_check(PersonLookAssign.migrate_look_v1(sample, 0) == 1
		and PersonLookAssign.migrate_look_v1(sample, 1) == 4
		and PersonLookAssign.migrate_look_v1(sample, 7) == 17
		and PersonLookAssign.migrate_look_v1(sample, 42) == 0,
		"The frozen migration vectors keep their exact looks")

	# Undo and redo keep both the person's look and the world counter.
	var before := Main.HistoryState.capture(_world)
	_check(before.has("look_counter") and before.cargo.filter(func(record): return record.get("character") == "person").all(func(record): return record.has("look")),
		"The in-memory undo snapshot carries looks and the counter")
	var live_person = _world._cargo.filter(func(item): return item.is_person)[0]
	var before_look: int = live_person.look
	var before_counter: int = _world.look_counter
	live_person.look = PersonLooks.normalize(before_look + 1)
	_world.look_counter = before_counter + 7
	Main.HistoryState.apply(_world, before)
	_check(live_person.look == before_look and _world.look_counter == before_counter,
		"Undo restores the look on the same node and the world counter")
	var changed_look := PersonLooks.normalize(before_look + 2)
	live_person.look = changed_look
	_world.look_counter = before_counter + 9
	var after := Main.HistoryState.capture(_world)
	Main.HistoryState.apply(_world, before)
	_check(live_person.look == before_look and _world.look_counter == before_counter,
		"Applying the old snapshot again returns to the original look and counter")
	Main.HistoryState.apply(_world, after)
	_check(live_person.look == changed_look and _world.look_counter == before_counter + 9,
		"Redo restores exactly the looks and counter captured before a change")

	# The reference switch maps drawing to look 0 in both views and saves nothing.
	# The previous switch state is restored afterwards, whatever it was.
	var before_reference := PersonLookAssign.reference_only
	PersonLookAssign.reference_only = false
	var stored_looks: Array = _world._cargo.filter(func(item): return item.is_person).map(func(item): return item.look)
	var pose_looks: Array = _world.world_state.read_payloads().filter(func(pose): return pose.kind == "person").map(func(pose): return pose.look)
	var reference_person = _world._cargo.filter(func(item): return item.is_person)[0]
	PersonLookAssign.reference_only = true
	_check(PersonLookAssign.display_look(7) == 0 and PersonLookAssign.display_look(-3) == 0 and reference_person.display_look() == 0,
		"The reference switch maps every catalogue look to look 0 for 2D and 3D drawing")
	_check(_world.world_state.read_payloads().filter(func(pose): return pose.kind == "person").all(func(pose): return pose.look == 0),
		"The reference switch reaches 3D payloads, including people away from the ground")
	_check(_world._cargo.filter(func(item): return item.is_person).map(func(item): return item.look) == stored_looks,
		"The reference switch never changes the stored looks")
	PersonLookAssign.reference_only = false
	_check(PersonLookAssign.display_look(stored_looks[0]) == PersonLooks.normalize(stored_looks[0])
		and _world.world_state.read_payloads().filter(func(pose): return pose.kind == "person").map(func(pose): return pose.look) == pose_looks,
		"Switching the reference mode off restores the real looks")
	PersonLookAssign.reference_only = before_reference

	# Import travels through the same capture/restore path in both formats.
	var import_new := Store.capture(_world)
	var import_new_source := _directory.path_join("looks-import-new.json")
	var import_new_target := _directory.path_join("looks-import-new-target.json")
	DirAccess.remove_absolute(import_new_target)
	_check(Store.save_world(import_new_source, import_new) == OK,
		"A new-format world with looks is ready for import")
	await _fresh_world(import_new_target, false, "", import_new_source)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	var imported_people: Array = _world._cargo.filter(func(item): return item.is_person)
	var stored_new: Array = import_new.cargo.filter(func(record): return record.person == true).map(func(record): return int(record.get("look", 0)))
	_check(imported_people.size() == stored_new.size() and imported_people.map(func(item): return item.look) == stored_new
		and _world.look_counter == int(import_new.look_counter),
		"An imported new-format world keeps every look and the counter")
	var import_old := import_new.duplicate(true)
	for record in import_old.cargo: record.erase("look")
	import_old.erase("look_counter")
	var old_expected := {}
	for i in import_old.cargo.size():
		if import_old.cargo[i].person == true:
			old_expected[i] = PersonLookAssign.migrate_look_v1(import_old.cargo[i], i)
	var import_old_source := _directory.path_join("looks-import-old.json")
	var import_old_target := _directory.path_join("looks-import-old-target.json")
	DirAccess.remove_absolute(import_old_target)
	_check(Store.save_world(import_old_source, import_old) == OK,
		"An old-format world without looks is ready for import")
	await _fresh_world(import_old_target, false, "", import_old_source)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	var migrated_import := true
	for i in import_old.cargo.size():
		if import_old.cargo[i].person == true and _world._cargo[i].look != old_expected[i]: migrated_import = false
	_check(migrated_import and _world.look_counter == import_old.cargo.size(),
		"An imported old-format world migrates looks and starts above the cargo count")

	# A confirmed new world starts a fresh seed run; Undo returns the old counter.
	var counter_before_reset: int = _world.look_counter
	_world._reset_world()
	_world._save_timer.stop()
	_check(_world.look_counter == 0 and _world._cargo.is_empty(),
		"A new world starts the look counter at zero")
	_world._undo_last_track()
	_world._save_timer.stop()
	_check(_world.look_counter == counter_before_reset and not _world._cargo.is_empty(),
		"Undo after a reset restores the look counter and the people")


func _fresh_world(path: String, fast_autosave := true, audio := "", import_source := "", graphics := "", paused := false) -> void:
	root.size = Vector2i(1280, 720)
	if is_instance_valid(_world):
		_world._save_timer.stop()
		_world._checkpoint_timer.stop()
		await TestSupport.dispose_world(self, _world, 0.05)
	_world = load("res://main.tscn").instantiate()
	_world.save_path = path
	# Both are on by default once saving is on: the uploader keeps its own files in user://, the updater goes online.
	_world.uploader_enabled = false
	_world.updater_enabled = false
	# Music, sound and graphics/aid settings live beside the test world, never in the real user:// folder.
	_world.audio_settings_path = audio if not audio.is_empty() else path.get_base_dir().path_join("audio.cfg")
	_world.graphics_settings_path = graphics if not graphics.is_empty() else path.get_base_dir().path_join("graphics.cfg")
	_world.language_settings_path = path.get_base_dir().path_join("language.cfg")
	# An Android import is started by the real persistence path; tests point it at a world file instead of the adb folder.
	_world.android_import_source = import_source
	_world.record_object_history = false
	_world.multiple_stations_enabled = false
	# A paused parity reload keeps playtime, swings and gardens as saved, not a random frame.
	_world.simulation_paused = paused
	root.add_child(_world)
	await process_frame
	await process_frame
	_world._select_tool(Main.Toolbar.Action.TRACK)
	if fast_autosave:
		_world._autosave_delay = 0.3
		_world._autosave_min_interval = 0
	for train in _world._trains:
		train.set_process(false)
	_manifest.record_suite_fixture(_world)


## Railway signals ride along as an optional positions-only key
## (like the traffic lights): hand state is never saved, an older
## save without the key loads unchanged, a broken one is rejected.
func _rail_signal_saves() -> void:
	var path := _directory.path_join("signals.json")
	await _fresh_world(path)
	_line(Vector2(200, 430), Vector2(1150, 430))
	await _click_tool(Action.TRAIN_SIGNAL)
	_stroke([Vector2(600, 472)])
	if not _check(_world._train_signals.size() == 1 and _world.world_state.rail_signal_marks.size() == 1, "Signal placement saves one record and resolves one mark"):
		return
	var saved: Dictionary = Store.capture(_world)
	_check(saved.get("train_signals", []).size() == 1 and Store.validate(saved), "Captured world carries the signal record and validates")
	var older: Dictionary = saved.duplicate(true)
	older.erase("train_signals")
	_check(Store.validate(older), "An older save without signals still validates (VERSION unchanged)")
	var broken: Dictionary = saved.duplicate(true)
	broken["train_signals"] = [{"at": [600, 430], "heading": [0, 0]}]
	_check(not Store.validate(broken), "A signal record without a heading is rejected")
	var many: Dictionary = saved.duplicate(true)
	many["train_signals"] = []
	for i in 21: many["train_signals"].append({"at": [float(i), 430], "heading": [1, 0]})
	_check(not Store.validate(many), "More signals than the world limit is rejected")
	# Red by hand before the save: a load must come back automatic.
	_world._rail_signals.tap_index(0)
	_check(_world._rail_signals.mode_of(int(_world.world_state.rail_signal_marks[0].uid)) == 1, "Tap puts the signal red by hand before saving")
	_check(_world._save_world() == OK, "World with a hand-red signal saves")
	await _fresh_world(path)
	_check(_world._train_signals.size() == 1 and _world.world_state.rail_signal_marks.size() == 1, "The signal survives the save round trip")
	_check(_world._rail_signals.mode_of(int(_world.world_state.rail_signal_marks[0].uid)) == 0, "After loading the signal is automatic again")
	var old_path := _directory.path_join("signals-old.json")
	var file := FileAccess.open(old_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(older))
	file.close()
	await _fresh_world(old_path)
	_check(_world._train_signals.is_empty(), "An older save loads with no signals")


func _finish() -> void:
	# The uploader reads and writes user:// only from its _ready, so never entering the tree is proof enough.
	_check(_online_nodes == 0, "No uploader or updater ever ran in this suite, so user:// stays untouched (%d)" % _online_nodes)
	_world._save_timer.stop()
	_world._checkpoint_timer.stop()
	await TestSupport.dispose_world(self, _world)
	# Odstraňovat jen vlastní soubory z právě vytvořeného dočasného adresáře.
	for name in DirAccess.get_files_at(_directory):
		DirAccess.remove_absolute(_directory.path_join(name))
	DirAccess.remove_absolute(_directory)
	_manifest.finish()
	print("World store: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _add_curve(curve: Curve2D):
	var track := Main.Track.new()
	_world._track_layer.add_child(track)
	track.use_curve(curve, false)
	_world._tracks.append(track)
	return track


func _poses() -> Array:
	var poses: Array = []
	for train in _world._trains:
		var cars: Array = []
		for car in train.cars:
			cars.append(car.position)
		poses.append(cars)
	return poses


func _poses_match(poses: Array) -> bool:
	for i in _world._trains.size():
		for j in _world._trains[i].cars.size():
			if _world._trains[i].cars[j].position.distance_to(poses[i][j]) > 0.01:
				return false
	return true


func _screenshot(suffix: String) -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot-prefix="):
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(argument.trim_prefix("--screenshot-prefix=") + "-" + suffix + ".png") == OK, "Save restored world screenshot " + suffix)


func _patch_world(path: String, fields: Dictionary) -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	for key in fields: data[key] = fields[key]
	_write_text(path, JSON.stringify(data))


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _same(a, b) -> bool:
	# JSON čte celá čísla jako float; porovnávat význam a nejvýše mikroskopické zaokrouhlení.
	if (a is int or a is float) and (b is int or b is float):
		return absf(float(a) - float(b)) < 0.000001
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for key in a:
			if not b.has(key) or not _same(a[key], b[key]):
				return false
		return true
	return a == b


## Waits, bounded, until the on-disk snapshot satisfies `matches`. The
## autosave worker writes asynchronously, so a fixed sleep can read the
## previous snapshot (or none) on a loaded machine; polling the loaded
## file succeeds only once the intended bytes are actually there.
## Returns true on a match, or false on timeout so the caller's _check
## fails cleanly instead of aborting the suite.
func _await_saved_snapshot(path: String, matches: Callable, timeout_msec := 10000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_msec
	while Time.get_ticks_msec() < deadline:
		var loaded := Store.load_world(path)
		if loaded.status == "loaded" and matches.call(loaded.get("data", {})):
			return true
		await process_frame
	var loaded := Store.load_world(path)
	return loaded.status == "loaded" and matches.call(loaded.get("data", {}))


## A small valid-based document: a 128-long straight track, a short branch
## track, straight-through switches on the main track at the given offsets,
## and one train (2 wagons, spacing 64) with its head at `head` and the given
## facing, so its tail walks backwards from the head towards the far end.
func _tail_fit_document(base: Dictionary, switch_offsets: Array, head: float, facing := 1.0) -> Dictionary:
	var doc: Dictionary = base.duplicate(true)
	doc.tracks = [
		{"closed": false, "bake": 4.0, "points": [[0, 0, 0, 0, 0, 0], [128, 0, 0, 0, 0, 0]]},
		{"closed": false, "bake": 4.0, "points": [[0, 100, 0, 0, 0, 0], [10, 100, 0, 0, 0, 0]]},
	]
	var switches: Array = []
	for switch_offset in switch_offsets:
		switches.append({"position": [float(switch_offset), 0], "selected": 1, "ports": [
			{"track": 0, "offset": float(switch_offset), "tangent": [facing, 0], "direction": facing},
			{"track": 0, "offset": float(switch_offset), "tangent": [-facing, 0], "direction": -facing},
			{"track": 1, "offset": 10.0, "tangent": [-1, 0], "direction": -1.0},
		]})
	doc.switches = switches
	doc.trains = [{"track": 0, "head": head, "facing": facing, "direction": facing, "wagons": 2, "spacing": 64.0, "color": [0.9, 0.3, 0.2, 1.0], "routes": [], "garage": -1}]
	doc.stations = []
	doc.cargo = []
	doc.cars = []
	doc.boats = []
	doc.features = []
	doc.loose_wagons = []
	for key in ["walkways", "road_signs", "traffic_lights", "forest_roads"]:
		doc.erase(key)
	return doc


## The review case: the head is at the very end of the 128 track facing 1.
## The only switch sits 0.0015 before the tail's target, and its outgoing
## port on the branch track lies 0.00025 before that track's dead end, so
## the clamped walk stops a hair short of the 128 span.
func _tail_fit_review_document(base: Dictionary) -> Dictionary:
	var doc := _tail_fit_document(base, [], 128.0)
	doc.switches = [{"position": [0.0015, 0], "selected": 1, "ports": [
		{"track": 0, "offset": 0.0015, "tangent": [1, 0], "direction": 1.0},
		{"track": 1, "offset": 0.00025, "tangent": [-1, 0], "direction": -1.0},
	]}]
	return doc


## A real live train parked with its tail exactly at the start of a 128
## track, behind a straight-through switch at offset 120, saves normally.
func _tail_exact_live_save() -> void:
	var path := _directory.path_join("tail-exact-live.json")
	await _fresh_world(path)
	var main_curve := Curve2D.new()
	main_curve.bake_interval = 4.0
	main_curve.add_point(Vector2(200, 300))
	main_curve.add_point(Vector2(328, 300))
	var main_track = _add_curve(main_curve)
	var branch_curve := Curve2D.new()
	branch_curve.bake_interval = 4.0
	branch_curve.add_point(Vector2(200, 400))
	branch_curve.add_point(Vector2(210, 400))
	var branch_track = _add_curve(branch_curve)
	var live_train := Main.Train.new()
	live_train.setup(main_track, Color("8e5ea2"), 2)
	live_train.restore_parked(128.0, 1.0, 1.0, 64.0)
	_world._train_layer.add_child(live_train)
	_world._trains.append(live_train)
	live_train.set_process(false)
	var junction := preload("res://scripts/rail_junction.gd").new()
	junction.position = Vector2(320, 300)
	junction.ports.append({"track": main_track, "origin": main_track, "offset": 120.0, "direction": 1.0, "tangent": Vector2.RIGHT})
	junction.ports.append({"track": main_track, "origin": main_track, "offset": 120.0, "direction": -1.0, "tangent": -Vector2.RIGHT})
	junction.ports.append({"track": branch_track, "origin": branch_track, "offset": 10.0, "direction": -1.0, "tangent": -Vector2.RIGHT})
	_world.add_child(junction)
	_world._switches.append(junction)
	_check(_world._save_world() == OK and Store.load_world(path).status == "loaded", "Live train with tail exactly at the end behind a switch saves")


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


func _place_train(point: Vector2) -> void:
	await _click_tool(Action.TRAIN)
	_stroke([point])
	if not _world._trains.is_empty():
		_world._trains[-1].set_process(false)


func _line(from: Vector2, to: Vector2) -> void:
	_stroke([from, to])


func _stroke(points: Array) -> void:
	_mouse(true, _screen(points[0]))
	for point in points.slice(1):
		_motion(_screen(point))
	_mouse(false, _screen(points[-1]))


func _mouse(pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = point
	root.push_input(event, true)


func _motion(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	root.push_input(event, true)


func _touch(index: int, pressed: bool, point: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = point
	root.push_input(event, true)


func _touch_drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	root.push_input(event, true)
