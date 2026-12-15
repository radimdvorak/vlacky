extends SceneTree
## Společná báze rozdělených view sad: svět, soupis kontrol, manifest a časování.

const Main := preload("res://scripts/main.gd")
const TestSupport := preload("res://tests/test_support.gd")
const CheckManifest := preload("res://tests/check_manifest.gd")

var _world: Main
var _failures := 0
var _checks := 0
var _manifest := CheckManifest.new()
var _suite_label := "View"
var _timing_enabled := false
var _timing_running := false
var _timing_current := "_run"
var _timing_span_start := 0
var _timing_span_checks := 0
var _timing_order: Array = []
var _timing_ms: Dictionary = {}
var _timing_checks_by_group: Dictionary = {}


func _run() -> void:
	pass


func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	_manifest.record(condition, label)
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)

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
	if _world != null and is_instance_valid(_world):
		for player in _world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
		await create_timer(0.05).timeout
		_world.queue_free()
		await process_frame
	# The audio mixer may still own WAV playback after the players are freed.
	# Headless process frames alone need not give its real thread a full cycle.
	await create_timer(0.1).timeout
	_manifest.finish()
	print("%s: %d checks, %d failures" % [_suite_label, _checks, _failures])
	quit(0 if _failures == 0 else 1)


## The 2D world keeps simulating in 3D but is culled: figures skip their costly
## 2D drawing there and draw their current look and colour once the map returns.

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

func _touch_tap(index: int, pos: Vector2) -> void:
	_touch(index, true, pos)
	_touch(index, false, pos)

func _check_input_clean(view, label: String) -> void:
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

func _escape_key() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event, true)

# ---- fixture preparation (reuses the original _run() setup without checks) ----

func _start_suite(title: String) -> void:
	_suite_label = title
	_timing_enabled = ("--timing" in OS.get_cmdline_user_args()) or OS.get_environment("VLACKY_VIEW_TIMING") == "1"
	_timing_begin_run()
	_manifest.set_group("_run")


func _record_suite_fixture() -> void:
	_manifest.fixture("suite-start", CheckManifest.fixture_signature(_world))


func _tap_menu_button(action: int) -> void:
	var toolbar = _world._toolbar
	toolbar.activate(Main.Toolbar.Action.WORLD)
	await process_frame
	var button: Control = toolbar._buttons[action]
	_tap(button.get_global_rect().get_center())


func _run_initial_ui_actions_3d() -> void:
	var toolbar = _world._toolbar
	toolbar.activate(Main.Toolbar.Action.WORLD)
	await process_frame
	var shadows_button: Control = toolbar._buttons[Main.Toolbar.Action.SHADOWS_3D]
	_tap(shadows_button.get_global_rect().get_center())
	toolbar.activate(Main.Toolbar.Action.WORLD)
	await process_frame
	var readout_button: Control = toolbar._buttons[Main.Toolbar.Action.PERFORMANCE_INFO]
	_tap(readout_button.get_global_rect().get_center())
	toolbar.activate(Main.Toolbar.Action.WORLD)
	await process_frame
	_tap(readout_button.get_global_rect().get_center())
	await process_frame
	toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	_world.set_performance_info(true, false)
	_world._refresh_performance_text()
	_world.set_performance_info(false, false)
	toolbar.activate(Main.Toolbar.Action.HOME)


func _detach_rider_from_car() -> void:
	for car in _world._cars:
		for seat in car.seats:
			if seat.load_item != null:
				var rider = seat.load_item
				seat.load_item = null
				if rider.get_parent() != null:
					rider.get_parent().remove_child(rider)
				_world._cargo_layer.add_child(rider)
				rider.position = car.position


func _prepare_fixture_s0_hand() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._select_tool(Main.Toolbar.Action.HAND)


func _prepare_fixture_s1() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._select_tool(Main.Toolbar.Action.HAND)
	await _run_initial_ui_actions_3d()


func _prepare_fixture_s1_in_place() -> void:
	_world._select_tool(Main.Toolbar.Action.HAND)
	await _run_initial_ui_actions_3d()


func _add_day_clock_3d_fixture() -> void:
	_world.world_state.landscape_cells[Vector2i(18, 12)] = "forest"
	_world.world_state.landscape_cells[Vector2i(19, 12)] = "forest"
	_world.world_state.landscape_cells[Vector2i(18, 13)] = "forest"
	_world._select_tool(Main.Toolbar.Action.COTTAGE)
	_world._begin_feature(Vector2(100, 180))
	_world._finish_feature()
	_world.world_state.notify_edited()
	if _world.view_mode != null and _world.view_mode.view != null:
		await _world.view_mode.view.rebuild(_world.world_state)
	await _leave_to_map(_world._toolbar)


func _build_loop_train_fixture() -> void:
	_world._select_tool(Main.Toolbar.Action.TRACK)
	var loop := PackedVector2Array()
	for i in 33: loop.append(Vector2(640, 360) + Vector2.from_angle(TAU * i / 32) * Vector2(360, 190))
	_stroke(loop)
	_world._select_tool(Main.Toolbar.Action.TRAIN)
	_tap(Vector2(1000, 360))
	await process_frame


func _prepare_fixture_s2_before_loop() -> void:
	await _prepare_fixture_s1()
	await _add_day_clock_3d_fixture()


func _prepare_fixture_s2() -> void:
	await _prepare_fixture_s2_before_loop()
	await _build_loop_train_fixture()


func _extend_fixture_s2_to_s3() -> void:
	_world._roads.replace([PackedVector2Array([Vector2(70, 620), Vector2(1210, 620)])])
	_world._select_tool(Main.Toolbar.Action.CAR)
	_world._place_car(Vector2(400, 633))
	_world._select_tool(Main.Toolbar.Action.BUS)
	_world._place_car(Vector2(900, 607))
	_world._vehicle_controls.clear()
	_world._walkways.replace([PackedVector2Array([Vector2(200, 680), Vector2(520, 680)])])
	_world._select_tool(Main.Toolbar.Action.PERSON)
	_world._place_person(_world._cars[0].seats[0].global_position)
	_world._select_tool(Main.Toolbar.Action.TRACK)
	_world._camera.position = Vector2(40, 30)
	_world._camera.zoom = Vector2.ONE * 0.8
	_world._camera.force_update_scroll()
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()


func _extend_fixture_s3_to_s4() -> void:
	_world._walkways.paths.append(PackedVector2Array([Vector2(200, 100), Vector2(500, 100)]))
	_world.world_state.notify_edited()
	await _world.view_mode.view.ensure_built(_world.world_state, true)


func _prepare_fixture_s3() -> void:
	await _prepare_fixture_s2()
	await _extend_fixture_s2_to_s3()


func _prepare_fixture_s4_from_s1() -> void:
	await _add_day_clock_3d_fixture()
	await _build_loop_train_fixture()
	await _extend_fixture_s2_to_s3()
	await _extend_fixture_s3_to_s4()


func _prepare_fixture_s4() -> void:
	await _prepare_fixture_s1()
	await _prepare_fixture_s4_from_s1()


func _prepare_fixture_s5() -> void:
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


func _prepare_fixture_s6() -> void:
	var cull_checks = load("res://tests/cull_render_checks.gd")
	await cull_checks._mixed_world(self)
	await _enter_prepared_3d(_world._toolbar)
	await _leave_to_map(_world._toolbar)
	await cull_checks.cleanup(self)


func _prepare_fixture_s7(season_value := "winter", day_phase := "day") -> void:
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
	_world._set_evening(false)
	_world._set_christmas(false)
	_world.set_calendar_month(0)
	if season_value != "winter":
		_world._set_season(season_value)
	if day_phase != "day":
		_world._set_day_phase(day_phase)
	if season_value == "summer":
		# Recreate the undoable day-clock history the original shared world
		# accumulated before the input stress checks: three summer and two
		# winter auto/manual pairs (10 state frames), then restore the final
		# summer phase without recording it.
		if _world._day_auto:
			_world._set_day_phase(day_phase)
		for pair in 3:
			_world.record_object_history = true
			_world.set_day_auto(true, 10)
			_world._set_day_phase(day_phase)
		_world.record_object_history = false
		_world._set_season("winter")
		for pair in 2:
			_world.record_object_history = true
			_world.set_day_auto(true, 10)
			_world._set_day_phase(day_phase)
		_world.record_object_history = false
		_world._set_season(season_value)
		if _world._day_phase != day_phase:
			_world._set_day_phase(day_phase)
