extends SceneTree
## Ruční stanice: náhled, přesouvání, vazba na trať a zachování nákladu.

const Main := preload("res://scripts/main.gd")
const TestSupport := preload("res://tests/test_support.gd")
const CheckManifest := preload("res://tests/check_manifest.gd")
const PersonLooks := preload("res://scripts/person_looks.gd")
const Action := Main.Toolbar.Action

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
	await process_frame  # dokončit odložené rozložení lišty i v headless běhu
	_manifest.fixture("suite-start", CheckManifest.fixture_signature(_world))
	_draw_route(340)
	_draw_route(560)  # Obě koleje jsou nad lištou se všemi nástroji.
	for y in [340, 560]:
		await _click_tool(Action.TRAIN)
		_mouse(true, _screen(Vector2(450, y)))
		_mouse(false, _screen(Vector2(450, y)))
	_check(_world._trains.size() == 2 and _world._station == null, "Neither drawing nor trains create automatic station")
	if _world._trains.size() != 2:
		quit(1)
		return
	var first = _world._trains[0]
	var second = _world._trains[1]
	first.set_process(false)
	second.set_process(false)

	_touch(0, true, _button_center(Action.RAIL_TOOLS))
	_touch(0, false, _button_center(Action.RAIL_TOOLS))
	await process_frame
	_touch(0, true, _button_center(Action.STATION))
	_touch(0, false, _button_center(Action.STATION))
	_check(_world._tool == Action.STATION, "Touch selects station tool")
	_mouse(true, _screen(Vector2(1240, 120)))
	_check(_world._station_preview != null and not _world._station_preview_valid, "Invalid location has visible unsnapped preview")
	_mouse(false, _screen(Vector2(1240, 120)))
	_check(_world._station == null and _world._cargo.is_empty(), "Release far from rails creates no station or cargo")
	_check(_world._tool == Action.STATION and _world._station_preview == null, "Invalid placement keeps tool and clears preview")
	_mouse(true, _screen(Vector2(650, 230)))
	_check(_world._station_preview_valid and _world._station == null, "Valid preview does not commit on press")
	_check(_world._station_preview.global_position.is_equal_approx(Vector2(650, 340)), "Preview snaps platform to rails")
	var mouse_preview = _world._station_preview
	_touch(0, true, Vector2(1100, 100))
	_check(_world._station_preview != mouse_preview and not _world._station_preview_valid, "Touch takeover discards old mouse preview")
	_touch(0, false, Vector2(1100, 100))
	# Zrušená smíšená interakce nic nevytvoří; znovu umístíme čistým dotykem.
	_touch(0, true, _screen(Vector2(650, 230)))
	_touch(0, false, _screen(Vector2(650, 230)))
	var station = _world._station
	_check(station != null and _world._cargo.size() == 5, "Manual release creates station with three crates and two passengers")
	var station_people = _world._cargo.filter(func(item): return item.is_person)
	_check(station_people.size() == 2
		and station_people[0].look == PersonLooks.look_for_seed_v1(0)
		and station_people[1].look == PersonLooks.look_for_seed_v1(1)
		and _world.look_counter == 2,
		"Station passengers take the first two deterministic looks; crates consume no seed")
	if station == null:
		quit(1)
		return
	_check(station.attached_track == first.track, "Station binds to selected nearest track")
	_check(_world._tool == Action.HAND and _world._station_preview == null, "Station placement returns to hand mode")
	_world._select_tool(Action.TRACK)
	_check(first.station_offset > 0.0 and second.station_offset < 0.0, "Only train on attached track receives stop")
	_check(_world._cargo.all(func(item): return item.get_parent() == station), "Initial supplies belong to platform")
	first.honk()
	_advance_until_stopped(first)
	_check(first.stopped and is_equal_approx(first._head, first.station_offset), "Existing train stops at manually placed station")

	_world._select_tool(Action.HAND)
	var loaded = _world._cargo[0]
	var ground = _world._cargo[1]
	var platform = _world._cargo[2]
	_drag_mouse(loaded.global_position, first.cars[1].global_position)
	_drag_mouse(ground.global_position, Vector2(1050, 480))
	_check(loaded.get_parent() == first.cars[1], "Cargo loads from manual platform")
	_check(ground.get_parent() == _world._cargo_layer, "Unloaded ground crate is independent")
	var loaded_before: Vector2 = loaded.global_position
	var ground_before: Vector2 = ground.global_position
	var platform_local: Vector2 = platform.position
	var origin: Vector2 = station.global_position
	_mouse(true, _screen(station.to_global(Main.Station.BUILDING_CENTER)))
	_motion(_screen(Vector2(650, 510)))
	_check(station.global_position.is_equal_approx(origin), "Dragging previews without moving real cargo or stop yet")
	_check(_world._station_preview.attached_track == second.track, "Drag preview can snap to another track")
	_mouse(false, _screen(Vector2(650, 510)))
	_check(_world._station == station and _world._cargo.size() == 5, "Moving reuses station and finite cargo")
	_check(station.attached_track == second.track and station.global_position.is_equal_approx(Vector2(650, 560)), "Release commits station onto new track")
	_check(first.station_offset < 0.0 and second.station_offset > 0.0, "Moving station updates both train routes")
	_check(platform.global_position.is_equal_approx(station.to_global(platform_local)), "Platform cargo moves with station")
	_check(loaded.global_position.is_equal_approx(loaded_before), "Moving station leaves transported cargo with train")
	_check(ground.global_position.is_equal_approx(ground_before), "Moving station leaves ground cargo in world")
	second.honk()
	_advance_until_stopped(second)
	_check(second.stopped and is_equal_approx(second._head, second.station_offset), "New route serves relocated station")
	TestSupport.settle_animations(self)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--screenshot="):
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(argument.trim_prefix("--screenshot=")) == OK, "Save manual station screenshot")

	origin = station.global_position
	var roof: Vector2 = station.to_global(Main.Station.BUILDING_CENTER)
	_touch(0, true, _screen(roof))
	_touch_drag(0, _screen(Vector2(650, 230)))
	_touch(1, true, Vector2(1100, 100))
	_check(_world._station_preview == null and is_equal_approx(station.modulate.a, 1.0), "Second finger cancels drag and restores original appearance")
	_touch(1, false, Vector2(1100, 100))
	_touch(0, false, _screen(Vector2(650, 230)))
	_check(station.global_position.is_equal_approx(origin) and station.attached_track == second.track, "Canceled touch preserves station and binding")
	_mouse(true, _screen(roof))
	_motion(_screen(Vector2(650, 230)))
	_mouse(true, Vector2(1000, 300), MOUSE_BUTTON_RIGHT)
	_mouse(false, Vector2(1000, 300), MOUSE_BUTTON_RIGHT)
	_mouse(false, _screen(Vector2(650, 230)))
	_check(_world._station_preview == null and station.global_position.is_equal_approx(origin), "Mouse panning cancels station drag")
	_mouse(true, _screen(roof))
	_motion(_screen(Vector2(650, 230)))
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(_world._station_preview == null and station.global_position.is_equal_approx(origin), "Focus loss cancels station drag")
	_mouse(true, _screen(roof))
	_motion(_screen(Vector2(1500, 1000)))
	_mouse(false, _screen(Vector2(1500, 1000)))
	_check(station.global_position.is_equal_approx(origin) and is_equal_approx(station.modulate.a, 1.0), "Invalid drop keeps original station and cargo")

	# Posun kamery i opačná strana trati musí pracovat ve světových souřadnicích.
	_world._pan_world(Vector2(70, -180))
	_mouse(true, _screen(roof))
	_motion(_screen(Vector2(650, 730)))
	_mouse(false, _screen(Vector2(650, 730)))
	_check(station.global_position.is_equal_approx(Vector2(650, 560)), "Panned placement preserves snapped rail position")
	_check(station.to_global(Main.Station.BUILDING_CENTER).y > station.global_position.y, "Station flips toward selected side of track")
	_check(platform.global_position.is_equal_approx(station.to_global(platform_local)), "Platform cargo follows rotation as well as translation")
	_drag_mouse(loaded.global_position, station.to_global(Main.Station.CARGO_SPOTS[0]))
	_check(loaded.get_parent() == station and first.cars[1].load_item == null, "Cargo can unload back onto moved platform")
	TestSupport.settle_animations(self)
	_drag_mouse(station.to_global(Main.Station.BUILDING_CENTER), Vector2(650, 230))
	_check(station.attached_track == first.track, "Station can return to original route")
	first.honk()
	var head: float = first._head
	first._process(0.1)
	_check(first._head > head and not first.stopped, "Restored station under waiting train permits departure")
	first.set_stopped(true)
	# Keep the next drop in the world, below the top controls after the earlier pan.
	_world._pan_world(Vector2(0, 180))
	_drag_mouse(station.to_global(Main.Station.BUILDING_CENTER), Vector2(850, 230))
	_check(absf(station.dock_offset - (850.0 - first.track.points[0].x)) < 1.0, "Horizontal station movement updates persistent dock offset")
	_check(first.station_offset > 0.0, "Moved dock remains a usable stop on same track")

	_world._undo_last_track()
	_world._undo_last_track()
	_check(_world._station == station and station.attached_track == null, "Deleting attached rails leaves station unbound and intact")
	_check(loaded.get_parent() == station and platform.get_parent() == station, "Deleting rails preserves platform goods")
	_check(ground.global_position.is_equal_approx(ground_before), "Deleting rails does not move ground cargo")
	_world._select_tool(Action.TRACK)
	_draw_route(340)
	_drag_mouse(station.to_global(Main.Station.BUILDING_CENTER), Vector2(650, 230))
	_check(station.attached_track == _world._tracks[0], "Existing station can reattach to newly built rails")
	_check(_world._cargo.size() == 5, "Repeated placement never duplicates crates")

	# A person placed by the real tool continues the same world counter; a crate
	# or a moved figure never consumes another seed.
	_world._select_tool(Action.PERSON)
	_world._place_person(Vector2(1050, 500))
	var extra_person = _world._cargo[-1]
	_check(extra_person.is_person and extra_person.look == PersonLooks.look_for_seed_v1(2) and _world.look_counter == 3,
		"A newly placed person continues the deterministic look sequence")
	extra_person.person_color = Color("d45a3c")
	extra_person.place(_world._cargo_layer, Vector2(1100, 520), false)
	_check(extra_person.look == PersonLooks.look_for_seed_v1(2) and _world.look_counter == 3,
		"Colour and position changes keep the look and do not consume a new seed")

	# A bus stop creates its waiting people through the same deterministic counter.
	var people_before := _world._cargo.filter(func(item): return item.is_person).size()
	var counter_before: int = _world.look_counter
	_world._roads.replace([_world._roads.shape(PackedVector2Array([Vector2(800, 650), Vector2(1200, 650)]))])
	_world._roads.refresh()
	_world._select_tool(Action.BUS_STOP)
	_world._begin_feature(Vector2(1010, 650))
	_world._finish_feature()
	TestSupport.settle_animations(self)
	_world._cancel_feature()
	var waiting := _world._cargo.filter(func(item): return item.is_person)
	var added: int = waiting.size() - people_before
	var bus_looks_ok := added > 0
	for i in added:
		if waiting[people_before + i].look != PersonLooks.look_for_seed_v1(counter_before + i): bus_looks_ok = false
	_check(bus_looks_ok and _world.look_counter == counter_before + added,
		"A bus stop assigns deterministic looks to its waiting people (%d people)" % added)

	for player in _world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	await create_timer(0.1).timeout
	_world.queue_free()
	await process_frame
	# Let the audio mixer release the destroyed players' playback references.
	await create_timer(0.1).timeout
	_manifest.finish()
	print("Manual station: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _advance_until_stopped(train: Node2D) -> void:
	for i in 1200:
		train._process(1.0 / 60.0)
		if train.stopped:
			return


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
	_drag_mouse(Vector2(420, y), Vector2(1150, y))


func _drag_mouse(from: Vector2, to: Vector2) -> void:
	_mouse(true, _screen(from))
	_motion(_screen(to))
	_mouse(false, _screen(to))


func _mouse(pressed: bool, pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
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
