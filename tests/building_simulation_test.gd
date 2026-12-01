extends SceneTree
## Exploratory, seeded construction through the real viewport input path.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Actions := preload("res://tests/simulation/actions.gd")
const Audit := preload("res://tests/simulation/audit.gd")
const TOOLS := {"rail": Main.Toolbar.Action.TRACK, "road": Main.Toolbar.Action.ROAD, "rail_erase": Main.Toolbar.Action.ERASE, "road_erase": Main.Toolbar.Action.ROAD_ERASE, "repair": Main.Toolbar.Action.REPAIR}
var _world
var _seeds: Array = [731, 2026, 42]
var _steps := 24
var _total_steps := 0
var _output := ""
var _replay: Dictionary = {}
var _self_test := false
var _checks := 0
var _failures := 0
var _trace: Dictionary = {}
var _report := {"schema": 1, "status": "running", "seeds": [], "findings": [], "coverage": {}, "operations": 0, "inputs": {}, "cancel_modes": {}, "zoom_min": 2.5, "zoom_max": 0.4}
var _seen: Dictionary = {}
var _seed := 0
var _last_before: Dictionary = {}
var _last_after: Dictionary = {}
var _last_depth := -1
var _headless := true


func _initialize() -> void: _run.call_deferred()


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	_headless = DisplayServer.get_name() == "headless"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="): _seeds = Array(arg.trim_prefix("--seeds=").split(",")).map(func(value): return int(value))
		elif arg.begins_with("--steps="): _steps = clampi(int(arg.trim_prefix("--steps=")), 2, 1000)
		elif arg.begins_with("--output="): _output = arg.trim_prefix("--output=")
		elif arg.begins_with("--replay="):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--replay=")))
			if not parsed is Dictionary or parsed.get("schema") != 1 or not parsed.get("steps") is Array:
				push_error("Invalid construction replay")
				quit(2)
				return
			_replay = parsed
		elif arg == "--self-test": _self_test = true
		elif arg.begins_with("--revision="): _report["source_revision"] = arg.trim_prefix("--revision=")
		elif arg == "--dirty": _report["source_dirty"] = true
	if _output.is_empty():
		_output = OS.get_environment("TEMP").path_join("vlacky-building-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(_output) != OK:
		push_error("Cannot create simulation output: " + _output)
		quit(2)
		return
	_write("engine-pid.json", {"pid": OS.get_process_id()})
	print("SIMULATION_OUTPUT ", _output)
	_report["engine"] = Engine.get_version_info().string
	_report["game_version"] = ProjectSettings.get_setting("application/config/version")
	_report["rendered"] = not _headless
	_report["timing"] = "gesture wall time including event dispatch and final frame; not tablet/GPU timing"
	if _self_test:
		await _verify_harness()
	else:
		if not _replay.is_empty(): _seeds = [int(_replay.get("seed", 0))]
		for seed_value in _seeds:
			_seed = int(seed_value)
			_world = await Support.fresh_world(self, _world, true, true)
			_seen.clear()
			_last_depth = -1
			_trace = {"schema": 1, "seed": _seed, "steps": [], "viewport": [1280, 720]}
			var generator := Actions.new(_seed)
			var count: int = _replay.steps.size() if not _replay.is_empty() else _steps
			_total_steps = count
			for step in count:
				var op: Dictionary = _replay.steps[step].duplicate(true) if not _replay.is_empty() else generator.next(_world, step)
				_trace.steps.append(op)
				# Flush BEFORE executing: a crash or timeout still leaves its input prefix.
				_write("seed-%s-progress.json" % _seed, _trace)
				if not await _step(op): break
			_report.seeds.append({"seed": _seed, "steps": _trace.steps.size(), "findings": _seen.size()})
			_write("report.json", _report)
	if is_instance_valid(_world):
		_world.process_mode = Node.PROCESS_MODE_DISABLED
		for tween in get_processed_tweens(): tween.kill()
		for player in _world.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
		await create_timer(0.1).timeout
		_world.queue_free()
		await process_frame
	_report["checks"] = _checks
	_report["failures"] = _failures
	_report.status = "passed" if _failures == 0 else "findings"
	_write("report.json", _report)
	print("Building simulation: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _step(op: Dictionary) -> bool:
	var before := _state()
	var depth: int = _world._history.size()
	var issues: Array = []
	var start := Time.get_ticks_usec()
	if op.kind == "history":
		if depth > 0:
			Support.tap_button(self, _world, Main.Toolbar.Action.UNDO)
			Support.settle_animations(self)
			if depth == _last_depth and _same(before.stable, _last_after):
				_checks += 1
				var undone := _state()
				if not _same(undone.stable, _last_before): issues.append({"code": "undo_state", "detail": "Undo did not restore the state before the last accepted stroke", "observed": undone.stable, "expected": _last_before})
			Support.tap_button(self, _world, Main.Toolbar.Action.REDO)
			Support.settle_animations(self)
			_checks += 1
			if not _same(_state().stable, before.stable): issues.append({"code": "redo_state", "detail": "Undo followed by redo changed the constructed world"})
	else:
		await Support.select_tool(self, _world, TOOLS[op.tool], op.input == "touch")
		_frame(op)
		_report.inputs[op.input] = _report.inputs.get(op.input, 0) + 1
		_report.zoom_min = minf(_report.zoom_min, _world._camera.zoom.x)
		_report.zoom_max = maxf(_report.zoom_max, _world._camera.zoom.x)
		if op.cancel != "": _report.cancel_modes[op.cancel] = _report.cancel_modes.get(op.cancel, 0) + 1
		start = Time.get_ticks_usec()
		await _gesture(op)
	Support.settle_animations(self)
	await process_frame
	var elapsed := (Time.get_ticks_usec() - start) / 1000.0
	var structural: Array = Audit.inspect(_world, _trace.steps.size() % 8 == 0 or _trace.steps.size() == _total_steps)
	if structural.any(func(issue): return issue.get("fatal", false)):
		for issue in structural: await _finding(issue, before.data, {"capture": "unsafe after structural failure"})
		return false
	var after := _state()
	var changed: bool = not _same(after.stable, before.stable)
	if op.get("cancel", "") != "":
		_checks += 1
		if changed: issues.append({"code": "cancel_state", "detail": "%s failed to cancel %s" % [op.cancel, op.tool]})
		elif _world._history.size() != depth: issues.append({"code": "cancel_history", "detail": "Cancelled stroke added an undo entry"})
	elif _world._history.size() > depth:
		_last_before = before.stable
		_last_after = after.stable
		_last_depth = _world._history.size()
	_checks += 1
	issues.append_array(structural)
	_checks += 1
	if not Main.WorldStore.validate(after.data): issues.append({"code": "world_document", "detail": "Constructed world does not pass save-format validation"})
	var pattern: String = op.pattern
	if not _report.coverage.has(pattern): _report.coverage[pattern] = {"attempts": 0, "changed": 0, "unchanged": 0, "max_ms": 0.0}
	var coverage: Dictionary = _report.coverage[pattern]
	coverage.attempts += 1
	coverage["changed" if changed else "unchanged"] += 1
	coverage.max_ms = maxf(coverage.max_ms, elapsed)
	_report.operations += 1
	var fatal := false
	for issue in issues:
		fatal = fatal or issue.get("fatal", false)
		await _finding(issue, before.data, after.data)
	_write("seed-%s-progress.json" % _seed, _trace)
	_write("report.json", _report)
	return not fatal


func _state() -> Dictionary:
	var data: Dictionary = Main.WorldStore.capture(_world)
	var stable := data.duplicate(true)
	stable.erase("camera")
	# Tapping a switch is live play, not a construction-history edit.
	for junction in stable.switches: junction.erase("selected")
	return {"data": data, "stable": stable}


func _same(a, b) -> bool:
	if (a is float or a is int) and (b is float or b is int): return absf(float(a) - float(b)) <= 0.01
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for i in a.size():
			if not _same(a[i], b[i]): return false
		return true
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size(): return false
		for key in a:
			if not b.has(key) or not _same(a[key], b[key]): return false
		return true
	return a == b


func _frame(op: Dictionary) -> void:
	var first := Vector2(op.points[0][0], op.points[0][1])
	var bounds := Rect2(first, Vector2.ONE)
	for point in op.points: bounds = bounds.expand(Vector2(point[0], point[1]))
	if not op.has("view"):
		var zoom := clampf(minf(float(op.zoom), minf(960 / maxf(bounds.size.x, 1), 310 / maxf(bounds.size.y, 1))), 0.4, 2.5)
		var position := bounds.get_center() - Vector2(625, 350) / zoom
		op["view"] = {"zoom": zoom, "position": [position.x, position.y]}
	_world._camera.zoom = Vector2.ONE * op.view.zoom
	_world._camera.position = Vector2(op.view.position[0], op.view.position[1])
	_world._camera.force_update_scroll()
	_world.queue_redraw()


func _gesture(op: Dictionary) -> void:
	var points: Array[Vector2] = []
	for point in op.points: points.append(Vector2(point[0], point[1]))
	var touch: bool = op.input == "touch"
	_pointer(points[0], true, touch)
	for i in range(1, points.size()):
		var steps := maxi(1, ceili(points[i - 1].distance_to(points[i]) * _world._camera.zoom.x / 24))
		for part in range(1, steps + 1):
			_motion(points[i - 1].lerp(points[i], float(part) / steps), touch)
			if not _headless: await process_frame
	if op.cancel == "escape":
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.pressed = true
		root.push_input(event, true)
		event = InputEventKey.new()
		event.keycode = KEY_ESCAPE
		root.push_input(event, true)
	elif op.cancel == "second_finger":
		# A real second finger applies only to a touch gesture.
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = Vector2(1100, 400)
		event.pressed = true
		root.push_input(event, true)
		event = InputEventScreenTouch.new()
		event.index = 1
		event.position = Vector2(1100, 400)
		root.push_input(event, true)
	elif op.cancel == "focus":
		_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_pointer(points[-1], false, touch)


func _pointer(point: Vector2, pressed: bool, touch: bool) -> void:
	var event: InputEvent = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
	event.position = _world.get_canvas_transform() * point
	event.pressed = pressed
	if touch: event.index = 0
	else: event.button_index = MOUSE_BUTTON_LEFT
	root.push_input(event, true)


func _motion(point: Vector2, touch: bool) -> void:
	var event: InputEvent = InputEventScreenDrag.new() if touch else InputEventMouseMotion.new()
	event.position = _world.get_canvas_transform() * point
	if touch: event.index = 0
	root.push_input(event, true)


func _finding(issue: Dictionary, before: Dictionary, after: Dictionary) -> void:
	if _seen.has(issue.code): return
	_seen[issue.code] = true
	_failures += 1
	var prefix := "seed-%s-step-%s-%s" % [_seed, _trace.steps.size(), issue.code]
	_write(prefix + ".replay.json", _trace)
	_write(prefix + ".before.json", before)
	_write(prefix + ".after.json", after)
	if issue.has("observed"):
		_write(prefix + ".observed.json", issue.observed)
		_write(prefix + ".expected.json", issue.expected)
	var record := {"seed": _seed, "step": _trace.steps.size(), "code": issue.code, "detail": issue.detail, "replay": prefix + ".replay.json"}
	_report.findings.append(record)
	print("FINDING ", JSON.stringify(record))
	if not _headless:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_output.path_join(prefix + ".png"))
	_write("report.json", _report)


func _write(name: String, data) -> void:
	var file := FileAccess.open(_output.path_join(name), FileAccess.WRITE)
	if file == null:
		push_error("Cannot write simulation evidence: " + _output.path_join(name))
		quit(2)
		return
	file.store_string(JSON.stringify(data, "\t", true, true))
	if file.get_error() != OK: push_error("Failed to write simulation evidence: " + name)


func _verify_harness() -> void:
	_world = await Support.fresh_world(self, null, true, true)
	var op := {"points": [[100, 200], [800, 200]], "tool": "road", "input": "mouse", "zoom": 1.0, "cancel": ""}
	await Support.select_tool(self, _world, TOOLS.road)
	_frame(op)
	await _gesture(op)
	_checks += 1
	if not Audit.inspect(_world, true).is_empty(): _failures += 1
	_checks += 2
	if not _same({"point": [12.0]}, {"point": [12.005]}): _failures += 1
	if _same({"point": [12.0]}, {"point": [12.5]}): _failures += 1
	_checks += 1
	if _world._roads.network.edges.is_empty():
		_failures += 1
		return
	var edge: Dictionary = _world._roads.network.edges[0]
	var old: int = edge.to
	edge.to = 999999
	_checks += 1
	if not Audit.inspect(_world).any(func(issue): return issue.code == "road_reference"): _failures += 1
	edge.to = old
	_checks += 1
	if not Audit.inspect(_world, true).is_empty(): _failures += 1
