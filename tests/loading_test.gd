extends SceneTree
## Stanice, řízení vlaku a náklad: vstup prochází skutečným viewportem.

const Main := preload("res://scripts/main.gd")
const TestSupport := preload("res://tests/test_support.gd")
const CheckManifest := preload("res://tests/check_manifest.gd")

var _world: Main
var _checks := 0
var _failures := 0
var _manifest := CheckManifest.new()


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
	_manifest.fixture("suite-start", CheckManifest.fixture_signature(_world))
	_mouse(true, Vector2(200, 430))
	_motion(Vector2(1000, 430))
	_mouse(false, Vector2(1000, 430))
	_check(_world._tracks.size() == 1, "Draw a train route")
	if _world._tracks.is_empty():
		quit(1)
		return
	_check(_world._trains.is_empty(), "Tracks wait for manual train placement")
	_world._select_tool(Main.Toolbar.Action.STATION)
	_mouse(true, Vector2(600, 320))
	_mouse(false, Vector2(600, 320))
	_world._select_tool(Main.Toolbar.Action.TRAIN)
	_mouse(true, Vector2(400, 430))
	_mouse(false, Vector2(400, 430))
	_world._select_tool(Main.Toolbar.Action.TRACK)
	if _world._trains.is_empty():
		_check(false, "Place a train on the route")
		quit(1)
		return
	var train = _world._trains[0]
	train.set_process(false)
	_check(train.stopped, "Manually placed train waits for child")
	_check(_world._station != null and _world._cargo.size() == 5, "One station supplies three crates and two passengers")
	_check(train.cars.size() == 4 and train.cars[1].load_item == null, "Wagons start empty")
	_check(train.station_offset > train._min_head, "Station berth is ahead of starting train")
	train.honk()
	for i in 600:
		train._process(1.0 / 60.0)
		if train.stopped:
			break
	_check(train.stopped and is_equal_approx(train._head, train.station_offset), "Train brakes and stops at station")
	var docked_head: float = train._head
	train._process(10.0)
	_check(is_equal_approx(train._head, docked_head), "Station waits for child without timeout")
	# Nechat doběhnout vstupní animaci vozů před připojením nákladu.
	TestSupport.settle_animations(self)

	var crate = _world._cargo[0]
	var wagon = train.cars[1]
	var wagon_pos: Vector2 = wagon.global_position
	_mouse(true, _screen(crate.global_position))
	_check(_world._dragged_cargo == crate and _world._drawing == null, "Crate takes priority over drawing")
	_motion(_screen(wagon_pos))
	_mouse(false, _screen(wagon_pos))
	_check(crate.get_parent() == wagon and wagon.load_item == crate, "Crate snaps into empty stopped wagon")
	TestSupport.settle_animations(self)
	_check(crate.position.is_equal_approx(Vector2.ZERO), "Crate settles at wagon center")
	# Volitelný snímek skutečného renderu: -- --screenshot=C:/cesta/snimek.png
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			_check(picture.save_png(argument.trim_prefix("--screenshot=")) == OK, "Save rendered station screenshot")

	# Druhá bedýnka nepřepíše obsazený vagon ani se nepřipojí k lokomotivě.
	_world._select_tool(Main.Toolbar.Action.HAND)
	var second = _world._cargo[1]
	_drag_mouse(second.global_position, wagon_pos)
	_check(second.get_parent() == _world._station and wagon.load_item == crate, "Occupied wagon cannot be overwritten")
	TestSupport.settle_animations(self)
	_drag_mouse(second.global_position, train.cars[0].global_position)
	_check(second.get_parent() == _world._station, "Locomotive is not a cargo slot")
	TestSupport.settle_animations(self)

	# A passenger keeps the same face through boarding, a colour change and leaving;
	# transport never consumes another look seed or resets the saved index.
	var passenger = _world._cargo.filter(func(item): return item.is_person)[0]
	var passenger_look: int = passenger.look
	var passenger_spot: Vector2 = passenger.position
	var passenger_counter: int = _world.look_counter
	passenger.person_color = Color("d45a3c")
	_check(passenger.look == passenger_look and _world.look_counter == passenger_counter,
		"Changing a passenger's clothing colour keeps the look and the counter")
	_drag_mouse(passenger.global_position, train.cars[2].global_position)
	TestSupport.settle_animations(self)
	_check(passenger.get_parent() == train.cars[2] and passenger.look == passenger_look and _world.look_counter == passenger_counter,
		"Boarding a wagon keeps the passenger's look")
	_drag_mouse(passenger.global_position, _world._station.to_global(passenger_spot))
	TestSupport.settle_animations(self)
	_check(passenger.get_parent() == _world._station and passenger.look == passenger_look and _world.look_counter == passenger_counter,
		"Leaving the wagon onto the platform keeps the passenger's look")

	# Odvoz a opětovné zastavení: náklad následuje skutečný transform vagonu.
	var loco_screen := _screen(train.cars[0].global_position)
	var puffs_before: int = _world._smoke._puffs.size()
	_mouse(true, loco_screen)
	_check(train.stopped, "Press alone does not honk or resume")
	_mouse(false, loco_screen)
	_check(not train.stopped and _world._smoke._puffs.size() == puffs_before + 4, "Short tap honks and departs")
	train._process(0.5)
	_check(train._head > docked_head and not train.stopped, "Departure does not immediately retrigger station")
	_check(crate.global_position.is_equal_approx(wagon.global_position), "Cargo travels with wagon")
	var original_rotation: float = wagon.rotation
	wagon.rotation += 0.7
	_check(is_equal_approx(crate.global_rotation, wagon.global_rotation), "Cargo also rotates with wagon")
	wagon.rotation = original_rotation
	_check(train.empty_wagon_at(train.cars[2].global_position, 44.0) == null, "Moving train refuses new cargo")
	_check(_world._cargo_at(crate.global_position) != crate, "Moving cargo cannot be pulled out")

	loco_screen = _screen(train.cars[0].global_position)
	puffs_before = _world._smoke._puffs.size()
	_mouse(true, loco_screen)
	_world._process(Main.HOLD_TIME + 0.01)
	_check(train.stopped, "Holding locomotive stops train")
	_world._process(1.0)
	_check(train.stopped, "Long hold toggles only once")
	_mouse(false, loco_screen)
	_check(train.stopped and _world._smoke._puffs.size() == puffs_before, "Releasing hold does not honk or restart")

	# Panování zruší rozpracované přenášení a vrátí bednu do jejího původního místa.
	_world._select_tool(Main.Toolbar.Action.HAND)
	_touch(0, true, _screen(crate.global_position))
	_check(train._loading_holds == 1 and wagon.load_item == null, "Picking cargo holds source train")
	_touch_drag(0, _screen(crate.global_position + Vector2(80, 90)))
	_touch(1, true, Vector2(1100, 600))
	_check(_world._dragged_cargo == null and crate.get_parent() == wagon and wagon.load_item == crate, "Second finger restores cargo to wagon")
	_check(train._loading_holds == 0 and train.stopped, "Cancel releases temporary hold and preserves manual stop")
	_touch(1, false, Vector2(1100, 600))
	_touch(0, false, _screen(crate.global_position))
	TestSupport.settle_animations(self)

	# Změněná kamera nesmí změnit cíle nakládání nebo vykládání.
	_world._pan_world(Vector2(90, 40))
	var ground := Vector2(640, 520)  # Volná louka nad rozšířenou lištou i po posunu.
	_drag_mouse(crate.global_position, ground)
	_check(crate.get_parent() == _world._cargo_layer and wagon.load_item == null, "Unload to meadow after camera pan")
	_check(crate.global_position.is_equal_approx(ground), "Unloaded crate lands under pointer in world")
	_drag_mouse(crate.global_position, wagon.global_position)
	_check(crate.get_parent() == wagon and wagon.load_item == crate, "Reload after camera pan")
	TestSupport.settle_animations(self)

	_mouse(true, _screen(crate.global_position))
	_motion(_screen(ground))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(crate.get_parent() == wagon and wagon.load_item == crate, "Focus loss restores cargo")
	_check(_world._dragged_cargo == null and train._loading_holds == 0, "Focus loss leaves no stuck drag")
	TestSupport.settle_animations(self)

	# Dva prsty nad lokomotivou nesmí spustit čekající přidržení ani houkání.
	loco_screen = _screen(train.cars[0].global_position)
	puffs_before = _world._smoke._puffs.size()
	_touch(2, true, loco_screen)
	_touch(5, true, Vector2(1000, 650))
	_world._process(1.0)
	_touch(5, false, Vector2(1000, 650))
	_touch(2, false, loco_screen)
	_check(train.stopped and _world._smoke._puffs.size() == puffs_before, "Navigation cancels pending train interaction")

	# Ani pokyn k odjezdu na konci koleje nesmí přerušit vykládání.
	train.station_offset = -1.0
	train.park_at(train._max_head)
	_mouse(true, _screen(crate.global_position))
	var waiting_head: float = train._head
	train.honk()
	train._process(5.0)
	_check(is_equal_approx(train._head, waiting_head) and train._loading_holds > 0, "Endpoint departure waits until cargo drag finishes")
	_world._cancel_interaction()
	train._process(0.1)
	_check(train._loading_holds == 0 and train._head < waiting_head, "Canceled endpoint unloading releases requested departure")
	train.set_stopped(true)

	# Druhá trať nezakládá další stanici ani další zásobu beden.
	_world._select_tool(Main.Toolbar.Action.TRACK)
	var station = _world._station
	_mouse(true, _screen(Vector2(100, 700)))
	_motion(_screen(Vector2(1100, 700)))
	_mouse(false, _screen(Vector2(1100, 700)))
	_check(_world._station == station and _world._cargo.size() == 5, "Only one station and finite reusable cargo")
	_check(_world._trains.size() == 1, "Drawing another route creates no extra train")

	# Stanice funguje i při návratu po otevřené trati.
	train.station_offset = station.stop_offset_for(train)
	train._head = train._length
	train._dir = -1.0
	train._station_armed = true
	train.set_stopped(false)
	for i in 600:
		train._process(1.0 / 60.0)
		if train.stopped:
			break
	_check(train.stopped and is_equal_approx(train._head, train.station_offset), "Reverse arrival stops at same station")
	# Čtvrtá trať nic nemaže; náklad zůstává naložený, dokud dítě nepoužije zpět.
	_world._select_tool(Main.Toolbar.Action.TRACK)
	for y in [800, 900]:
		_mouse(true, _screen(Vector2(100, y)))
		_motion(_screen(Vector2(1100, y)))
		_mouse(false, _screen(Vector2(1100, y)))
	_check(_world._tracks.size() == 4 and crate.get_parent() == wagon, "Fourth track preserves train and loaded cargo")
	_check(_world._cargo.size() == 5, "Interactions neither duplicate nor lose supplies")
	for i in 4:
		_world._undo_last_track()
	_check(_world._tracks.is_empty() and _world._trains.is_empty(), "Undo removes tracks and their trains")
	_check(crate.get_parent() == _world._cargo_layer, "Undo leaves loaded cargo safely in world")
	_check(_world._station == station, "Undo preserves independent station")
	await process_frame
	_check(not is_instance_valid(train) and is_instance_valid(crate), "Cargo survives after undone train is freed")

	# Samostatný okruh pokrývá příjezd přes spojení konce a začátku křivky.
	var loop_track := Main.Track.new()
	_world._track_layer.add_child(loop_track)
	for i in 33:
		loop_track.add_point(Vector2(1500, 500) + Vector2.from_angle(i * TAU / 32.0) * 180.0)
	loop_track.finalize()
	var loop_train := Main.Train.new()
	loop_train.setup(loop_track, Color.BLUE)
	_world._train_layer.add_child(loop_train)
	loop_train.set_process(false)
	loop_train.station_offset = 20.0
	loop_train._head = loop_train._length - 10.0
	loop_train._place_cars()
	for i in 300:
		loop_train._process(1.0 / 60.0)
		if loop_train.stopped:
			break
	_check(loop_track.closed and loop_train.stopped, "Loop train stops after crossing curve seam")
	_check(is_equal_approx(loop_train._head, 20.0), "Loop arrival uses correct station offset")
	loop_train.honk()
	loop_train._process(0.5)
	_check(not loop_train.stopped, "Loop departure clears station berth")
	for i in 1200:
		loop_train._process(1.0 / 60.0)
		if loop_train.stopped:
			break
	_check(loop_train.stopped and is_equal_approx(loop_train._head, 20.0), "Station rearms for next full lap")

	for player in _world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	await create_timer(0.1).timeout
	_world.queue_free()
	await process_frame
	# Audio mixer releases playback references after their players are freed.
	await create_timer(0.1).timeout
	_manifest.finish()
	print("Station and loading: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_manifest.record(condition, label)
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)


func _screen(world_pos: Vector2) -> Vector2:
	return _world.get_canvas_transform() * world_pos


func _drag_mouse(from: Vector2, to: Vector2) -> void:
	_mouse(true, _screen(from))
	_motion(_screen(to))
	_mouse(false, _screen(to))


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
