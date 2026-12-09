extends Node
## Isolated PC/tablet experiment. The original world owns all gameplay and never writes saves.
const Main := preload("res://scripts/main.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
var render_profile := "tablet" if OS.get_name() == "Android" else "original"
var render_options: RefCounted = null
var manual_simulation := false
var fixture_name := ""
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const OVERLAY_BIT := ViewMode.OVERLAY_BIT
var controller: ViewMode
var world
var diagnostic_experiment := false
var state: Main.WorldState
var initial_snapshot: Dictionary = {}
var probe_crop_batches := false
## Diagnostics may start in 2D without the initial 3D build, so the plain 2D map
## can be measured before the first entry (VI-C).
var skip_initial_3d := false
var view: Node3D
var viewport_3d: SubViewport
var container_3d: SubViewportContainer
var mode: int:
	get: return controller.mode if controller != null else 0
var _focus: Vector3:
	get: return controller._focus
	set(value): controller._focus = value
var _distance: float:
	get: return controller._distance
	set(value): controller._distance = value
var ready_for_play := false
var selected_train_id := 0
var selected_road_id := 0
var _catalog: Array = []
var _reverse: Button
var _road_stop: Button
var _ui: CanvasLayer
var _mode_buttons: Array[Button] = []
var _train_picker: OptionButton
var _status: Label
var _pause: Button
var _last_members: Array = []
var _status_clock := 0.0
var last_sync_ms := 0.0
var _notice := ""


func _ready() -> void:
	get_window().title = "Vláčky · 3D experiment"
	if OS.get_name() != "Android": get_window().size = Vector2i(1280, 720)
	process_priority = 100
	# Manual 3D experiment: -ReferencePeople / -CharacterVariant C or D (display only).
	if not PersonLookAssign.apply_cli(OS.get_cmdline_user_args()):
		push_error("Unknown --character-variant; use C or D")
		# Stop without a world: no frame may run the experiment half set up.
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)
		get_tree().quit(1)
		return
	world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	world.diagnostic_experiment = diagnostic_experiment
	world.automatic_updates_enabled = false
	world.record_object_history = true
	world.multiple_stations_enabled = true
	add_child(world)
	state = world.world_state
	controller = ViewMode.new(world)
	controller.overlay_layer = 90
	if render_options != null:
		controller.render_options = render_options.copy()
	else:
		controller.render_profile = render_profile
	controller.synchronous_preparation = true
	controller.allow_paused_navigation = true
	controller.show_game_toolbar = false
	controller.input_blocker = _over_view_ui
	controller.subject_provider = func():
		var pose = current_vehicle()
		return pose.id if pose != null else 0
	add_child(controller)
	world.view_mode = controller
	# Benchmarks and fixed-step smoke drive exactly one shared update themselves.
	controller.set_process(false)
	controller.set_process_input(false)
	view = controller.view
	view.scenery.probe_crop_batches = probe_crop_batches
	viewport_3d = controller.viewport
	container_3d = controller.container
	await get_tree().process_frame
	await get_tree().process_frame
	world._soundscape.set_enabled(false)
	world._set_appearance("light")
	world._set_evening(false)
	world._set_weather("clear")
	var snapshot := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--world="): snapshot = arg.trim_prefix("--world=")
		elif arg.begins_with("--fixture=") and fixture_name.is_empty(): fixture_name = arg.trim_prefix("--fixture=")
	if fixture_name.is_empty(): fixture_name = "demo"
	if not initial_snapshot.is_empty():
		Main.WorldStore.restore(world, initial_snapshot)
		world._set_appearance("light")
		world._set_evening(false)
		world._set_weather("clear")
		world._soundscape.set_enabled(false)
		for train in world._trains: train.set_stopped(false)
	elif snapshot.is_empty():
		if fixture_name == "demo": _demo()
		else: Fixtures.populate(world, fixture_name)
	else:
		var stored := Main.WorldStore.load_world(snapshot)
		if stored.status != "loaded":
			push_error("Nelze načíst kopii světa: " + stored.status)
			get_tree().quit(1)
			return
		Main.WorldStore.restore(world, stored.data)
		world._set_appearance("light")
		world._set_evening(false)
		world._set_weather("clear")
		world._soundscape.set_enabled(false)
		for train in world._trains: train.set_stopped(false)
	if manual_simulation:
		world._traffic.set_process(false)
		for train in world._trains: train.set_process(false)
		for feature in state.features + state.road_crossings + state.rail_bridges:
			if feature.is_processing():
				feature.set_meta("benchmark_manual_tick", true)
				feature.set_process(false)
	# Finish entry scale tweens; these are presentation, not simulation clocks.
	for tween in get_tree().get_processed_tweens():
		if tween.is_valid(): tween.custom_step(1.0)
	world._return_to_railway()
	# The experiment owns its own 3D views; hide the game's quick view buttons.
	world._toolbar._view_map.hide()
	world._toolbar._view_3d.hide()
	_build_ui()
	_mark_overlay(_ui)
	controller.changed.connect(_on_view_changed)
	ready_for_play = true
	_refresh_trains()
	if not skip_initial_3d: set_mode(1)
	print("3D experiment ready: tracks=%d, switches=%d, trains=%d; persistence=false" % [world._tracks.size(), world._switches.size(), world._trains.size()])


func _mark_overlay(node: Node) -> void:
	if node is CanvasItem: node.visibility_layer |= OVERLAY_BIT
	for child in node.get_children(): _mark_overlay(child)


func _demo() -> void:
	var loop := PackedVector2Array()
	for i in 49:
		var angle := PI + i * TAU / 48
		loop.append(Vector2(640, 400) + Vector2(cos(angle) * 420, sin(angle) * 180))
	_stroke(Main.Toolbar.Action.TRACK, loop)
	_stroke(Main.Toolbar.Action.TRACK, PackedVector2Array([Vector2(640, 220), Vector2(820, 165), Vector2(1040, 105)]))
	world._place_train(Vector2(430, 550))
	if not world._trains.is_empty(): world._trains[0].set_stopped(false)
	world._select_tool(Main.Toolbar.Action.SMALL_STATION)
	world._begin_station_placement(Vector2(370, 220))
	world._finish_station_placement()
	if world._station != null: world._station.automatic_departure = true
	for x in range(4, 10):
		for y in range(6, 12): state.landscape_cells[Vector2i(x, y)] = "forest"
	for x in range(14, 20):
		for y in range(7, 11): state.landscape_cells[Vector2i(x, y)] = "field"
	state.stream_paths.append(PackedVector2Array([Vector2(1130, 100), Vector2(1160, 350), Vector2(1120, 650)]))
	state.lakes.append(PackedVector2Array([Vector2(520, 640), Vector2(710, 625), Vector2(780, 690), Vector2(620, 750), Vector2(500, 710)]))
	world._streams.refresh()
	for placement in [[Main.Toolbar.Action.COTTAGE, Vector2(780, 440)], [Main.Toolbar.Action.FARM, Vector2(500, 300)], [Main.Toolbar.Action.TOWNHOUSE, Vector2(850, 510)]]:
		world._select_tool(placement[0])
		world._begin_feature(placement[1])
		world._finish_feature()
	world._roads.replace([PackedVector2Array([Vector2(120, 390), Vector2(1200, 390)]), PackedVector2Array([Vector2(650, 390), Vector2(650, 820)])])
	world._select_tool(Main.Toolbar.Action.CAR)
	world._place_car(Vector2(390, 403))
	world._select_tool(Main.Toolbar.Action.BUS)
	world._place_car(Vector2(920, 377))
	world._select_tool(Main.Toolbar.Action.BUS_STOP)
	world._begin_feature(Vector2(920, 350))
	world._finish_feature()
	for car in world._cars: world.request_road_vehicle_action(car.get_instance_id(), "depart")
	if not world._trains.is_empty() and not world._cargo.is_empty():
		var crate = world._cargo[0]
		var wagon = world._trains[0].cars[1]
		crate.place(wagon, Vector2.ZERO, false)
		wagon.load_item = crate
	for car in world._cars:
		if car.kind != "bus": continue
		for item in world._cargo:
			if item.is_person and item.get_parent().get("kind") == "bus_stop":
				item.place(car.seats[0], Vector2.ZERO, false)
				car.seats[0].load_item = item
				break
	for placement in [[Main.Toolbar.Action.BRIDGE, Vector2(1040, 390)], [Main.Toolbar.Action.TUNNEL, Vector2(900, 140)]]:
		world._select_tool(placement[0])
		world._begin_feature(placement[1])
		world._finish_feature()
	world._landscape.invalidate_clearance()
	world._landscape.queue_redraw()
	state.notify_edited()
	world._select_tool(Main.Toolbar.Action.HAND)


func _stroke(tool: int, points: PackedVector2Array) -> void:
	world._select_tool(tool)
	world._toolbar.close_menus()
	world._begin_interaction(0, world.get_canvas_transform() * points[0])
	for p in points: world._move_interaction(0, world.get_canvas_transform() * p)
	world._end_interaction(0, world.get_canvas_transform() * points[-1])


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 100
	add_child(_ui)
	var margin := MarginContainer.new()
	_ui.add_child(margin)
	margin.position = Vector2(14, 12)
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 9)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.23, 0.21, 0.96)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	margin.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	column.add_child(row)
	for i in 3:
		var label: String = ["1 · Stavět 2D", "2 · 3D nadhled", "3 · Kabina"][i]
		var button := _button(row, label, set_mode.bind(i))
		button.toggle_mode = true
		_mode_buttons.append(button)
	_train_picker = OptionButton.new()
	_train_picker.custom_minimum_size = Vector2(118, 36)
	_train_picker.item_selected.connect(select_train)
	row.add_child(_train_picker)
	_pause = _button(row, "Pauza", toggle_pause)
	if diagnostic_experiment:
		world._crash_reports.panel.layer = 110
		_button(row, "Hlášení chyb", world._crash_reports.show_settings)
	_reverse = _button(row, "Couvat · R", reverse_train)
	_button(row, "Výhybka · V", toggle_switch)
	_button(row, "Zahoukat · H", honk)
	_road_stop = _button(row, "Jet/stop · J", toggle_vehicle_stop)
	_status = Label.new()
	_status.add_theme_color_override("font_color", Color("e3ecd8"))
	_status.add_theme_font_size_override("font_size", 14)
	column.add_child(_status)
	var hint := Label.new()
	hint.text = "Tablet experiment · bez ukládání · nadhled: prst posouvá, dva přibližují · kabina: tažení rozhlíží, Vpřed vrátí pohled" if OS.get_name() == "Android" else "PC experiment · bez ukládání · nadhled: levé posun, pravé otočení, kolečko zoom · kabina: tažení rozhlíží · F: vpřed"
	hint.add_theme_color_override("font_color", Color("b6c9b9"))
	hint.add_theme_font_size_override("font_size", 13)
	column.add_child(hint)



func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 36
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func current_train() -> Main.WorldState.TrainData:
	return state.read_train(selected_train_id) if selected_road_id == 0 else null


func current_vehicle() -> Main.WorldState.VehiclePose:
	if selected_road_id != 0:
		for pose in state.read_vehicles():
			if pose.id == selected_road_id: return pose
		return null
	var train = current_train()
	return train.locomotive if train != null else null


func select_train(index: int) -> void:
	if index < 0 or index >= _catalog.size(): return
	var entry: Dictionary = _catalog[index]
	selected_road_id = entry.id if entry.kind != "train" else 0
	selected_train_id = entry.id if entry.kind == "train" else 0
	_reverse.disabled = entry.kind != "train"
	_road_stop.disabled = entry.kind == "train"
	if mode == 2: controller.set_mode(2)


var _member_key: Array = []

func _refresh_trains() -> void:
	# Membership changes rarely; avoid building vehicle poses every frame.
	var members: Array = state.trains.map(func(train): return train.get_instance_id()) + state.road_cars.map(func(car): return car.get_instance_id())
	if members == _member_key: return
	_member_key = members
	var entries: Array = []
	for train in state.read_trains(): entries.append({"id": train.id, "kind": "train", "text": "Vlak %d" % (entries.size() + 1)})
	for pose in state.read_vehicles():
		if pose.kind in ["car", "bus"]: entries.append({"id": pose.id, "kind": pose.kind, "text": ("Bus " if pose.kind == "bus" else "Auto ") + str(entries.size() + 1)})
	var ids: Array = entries.map(func(entry): return entry.id)
	if ids == _last_members: return
	var old: int = selected_road_id if selected_road_id != 0 else selected_train_id
	var lost := old != 0 and old not in ids
	_last_members = ids
	_catalog = entries
	_train_picker.clear()
	for entry in entries: _train_picker.add_item(entry.text)
	if not ids.is_empty():
		var index: int = ids.find(old) if old in ids else 0
		_train_picker.select(index)
		select_train(index)
	else:
		selected_train_id = 0
		selected_road_id = 0
	if mode == 2:
		if lost or current_vehicle() == null: set_mode(1)
		else: controller.set_mode(2)


func set_mode(value: int) -> void:
	if not ready_for_play: return
	controller.set_mode(value)


func _on_view_changed(value: int, subject: int) -> void:
	if OS.get_name() == "Android": Input.emulate_mouse_from_touch = value != 0
	for i in _mode_buttons.size(): _mode_buttons[i].set_pressed_no_signal(i == value)
	if value != 2: return
	for pose in state.read_vehicles():
		if pose.id != subject: continue
		for i in _catalog.size():
			if _catalog[i].id != pose.owner_id: continue
			var entry: Dictionary = _catalog[i]
			selected_train_id = entry.id if entry.kind == "train" else 0
			selected_road_id = entry.id if entry.kind != "train" else 0
			_reverse.disabled = entry.kind != "train"
			_road_stop.disabled = entry.kind == "train"
			_train_picker.select(i)
			return


func toggle_pause() -> void:
	world.set_simulation_paused(not world.simulation_paused)
	_pause.text = "Pokračovat" if world.simulation_paused else "Pauza"


func reverse_train() -> void:
	var train = current_train()
	if train != null: world.request_train_action(train.id, "reverse")


func honk() -> void:
	if selected_road_id != 0:
		world.request_road_vehicle_action(selected_road_id, "honk")
		return
	var train = current_train()
	if train != null: world.request_train_action(train.id, "honk")


func toggle_vehicle_stop() -> void:
	if selected_road_id != 0: world.request_road_vehicle_action(selected_road_id, "toggle_stop")



func toggle_switch() -> void:
	var switches := state.read_switches()
	if switches.is_empty(): return
	if not world.request_switch_toggle(switches[0].id):
		_notice = "Výhybku právě obsazuje vlak."
		return
	_notice = "Výhybka: odbočka" if state.read_switches()[0].selected == 2 else "Výhybka: rovně"


func _process(delta: float) -> void:
	if not ready_for_play: return
	_refresh_trains()
	if mode != 0:
		controller._process(delta)
		last_sync_ms = controller.last_sync_ms
	_status_clock -= delta
	if _status_clock <= 0:
		_status_clock = 0.2
		_pause.text = "Pokračovat" if world.simulation_paused else "Pauza"
		var train = current_vehicle()
		var motion_state := "pauza" if world.simulation_paused else ("bez vlaku" if train == null else ("stojí" if train.stopped else "jede"))
		var unsupported := "Krajina, vozidla, mosty a tunely · experiment bez ukládání."
		_status.text = "%d FPS · %d vozidel · %s · %s" % [Engine.get_frames_per_second(), _last_members.size(), motion_state, _notice if not _notice.is_empty() else unsupported]


func _update_camera(delta: float) -> void:
	controller._update_camera(delta)


func _input(event: InputEvent) -> void:
	if not ready_for_play: return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1, KEY_ESCAPE: set_mode(0)
			KEY_2: set_mode(1)
			KEY_3: set_mode(2)
			KEY_SPACE: toggle_pause()
			KEY_R: reverse_train()
			KEY_V: toggle_switch()
			KEY_H: honk()
			KEY_J: toggle_vehicle_stop()
			KEY_F: controller.reset_look()
			_: return
		get_viewport().set_input_as_handled()
		return
	controller._input(event)


func _over_view_ui(position: Vector2) -> bool:
	return _ui != null and (_ui.get_child(0).get_global_rect().has_point(position) or _train_picker.get_popup().visible)
