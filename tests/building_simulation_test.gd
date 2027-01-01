extends SceneTree
## Exploratory, seeded construction through the real viewport input path.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Actions := preload("res://tests/simulation/actions.gd")
const Audit := preload("res://tests/simulation/audit.gd")
const Walkways := preload("res://scripts/walkways.gd")
const TOOLS := {"rail": Main.Toolbar.Action.TRACK, "road": Main.Toolbar.Action.ROAD, "forest_road": Main.Toolbar.Action.FOREST_ROAD, "rail_erase": Main.Toolbar.Action.ERASE, "road_erase": Main.Toolbar.Action.ROAD_ERASE, "repair": Main.Toolbar.Action.REPAIR, "walkway": Main.Toolbar.Action.WALKWAY, "walkway_erase": Main.Toolbar.Action.WALKWAY_ERASE, "stream": Main.Toolbar.Action.STREAM, "cottage": Main.Toolbar.Action.COTTAGE, "townhouse": Main.Toolbar.Action.TOWNHOUSE, "farm": Main.Toolbar.Action.FARM, "garden": Main.Toolbar.Action.GARDEN, "playground": Main.Toolbar.Action.PLAYGROUND, "lamp": Main.Toolbar.Action.LAMP, "hand": Main.Toolbar.Action.HAND}
## Placements that drop one object; their entrance footpath counts as created by the placement.
const PLACEMENT_TOOLS := ["cottage", "townhouse", "farm", "garden", "playground"]
const ENTRANCE_TOOLS := ["cottage", "townhouse", "farm", "garden", "playground", "hand"]
## Harness behaviour format of a replay, as in the live-play simulation: 1 is the original
## behaviour, 2 adds the modelled return after a focus-lost cancel (focus-in plus a resume tap,
## see `_gesture`). New recordings carry the current format.
const REPLAY_FORMAT := 2
var _world
var _seeds: Array = [731, 2026, 42]
var _steps := 24
var _total_steps := 0
var _output := ""
var _replay: Dictionary = {}
var _format := REPLAY_FORMAT
var _self_test := false
var _checks := 0
var _failures := 0
var _trace: Dictionary = {}
## Schema 2 adds coverage outcomes, aid combinations, created counts and the checks listed in `history` and `preview_checks`.
var _report := {"schema": 2, "status": "running", "seeds": [], "findings": [], "coverage": {}, "aid_toggles": {}, "aid_combinations": {}, "created": {"sidewalks": 0, "footbridges": 0, "entrance_walkways": 0, "walkway_joins": 0, "lamp_rows": 0, "hand_moves": 0}, "history": {"undo_checks": 0, "redo_checks": 0, "atomic": {}}, "round_trips": {"checks": 0, "failures": 0}, "preview_checks": {"checks": 0, "failures": 0}, "operations": 0, "inputs": {}, "cancel_modes": {}, "zoom_min": 2.5, "zoom_max": 0.4}
var _seen: Dictionary = {}
var _seed := 0
var _last_before: Dictionary = {}
var _last_after: Dictionary = {}
var _last_depth := -1
var _last_category := ""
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
			var replay_format: int = _replay_format(parsed)
			if replay_format < 1:
				push_error("Invalid construction replay")
				quit(2)
				return
			_replay = parsed
			_format = replay_format
		elif arg == "--self-test": _self_test = true
		elif arg.begins_with("--revision="): _report["source_revision"] = arg.trim_prefix("--revision=")
		elif arg == "--dirty": _report["source_dirty"] = true
	if _output.is_empty():
		_output = OS.get_temp_dir().path_join("vlacky-building-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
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
			_last_category = ""
			_trace = {"schema": 1, "format": _format, "seed": _seed, "steps": [], "viewport": [1280, 720]}
			var generator := Actions.new(_seed)
			# Replays without `initial_aids` predate the aid states: they start from the game defaults and touch nothing.
			var initial: Dictionary = {}
			if _replay.is_empty(): initial = generator.initial_aids()
			elif _replay.get("initial_aids") is Dictionary: initial = _replay.initial_aids
			if not initial.is_empty():
				_trace["initial_aids"] = initial.duplicate(true)
				await _set_aids(initial, false, [])
			_trace["initial_aids"] = _current_aids()
			var count: int = _replay.steps.size() if not _replay.is_empty() else _steps
			_total_steps = count
			var completed := true
			for step in count:
				var op: Dictionary = _replay.steps[step].duplicate(true) if not _replay.is_empty() else generator.next(_world, step)
				_trace.steps.append(op)
				# Flush BEFORE executing: a crash or timeout still leaves its input prefix.
				_write("seed-%s-progress.json" % _seed, _trace)
				if not await _step(op):
					completed = false
					break
				if step == 29 and step < count - 1: await _round_trip("step-%s" % step)
			if completed: await _round_trip("final")
			_report.seeds.append({"seed": _seed, "steps": _trace.steps.size(), "findings": _seen.size(), "initial_aids": _trace.initial_aids})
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
	var live := _live()
	var depth: int = _world._history.size()
	var issues: Array = []
	var start := Time.get_ticks_usec()
	var kind: String = op.kind
	var pattern: String = op.get("pattern", kind)
	var touch: bool = op.get("input", "mouse") == "touch"
	var aids_before := _current_aids()
	var snap: Dictionary = {}
	if op.has("aids"):
		var changes: Array = []
		await _set_aids(op.aids, touch, changes)
		op["aid_changes"] = changes
	var aids := _current_aids()
	live["aids"] = aids
	if kind == "history":
		if depth > 0:
			Support.tap_button(self, _world, Main.Toolbar.Action.UNDO)
			Support.settle_animations(self)
			if depth == _last_depth and _same(before.stable, _last_after):
				_checks += 1
				_report.history.undo_checks += 1
				var undone := _state()
				var restored := _same(undone.stable, _last_before)
				if not restored: issues.append({"code": "undo_state", "detail": "Undo did not restore the state before the last accepted stroke", "observed": undone.stable, "expected": _last_before})
				_bump_atomic(_last_category, restored)
			Support.tap_button(self, _world, Main.Toolbar.Action.REDO)
			Support.settle_animations(self)
			_checks += 1
			_report.history.redo_checks += 1
			if not _same(_state().stable, before.stable): issues.append({"code": "redo_state", "detail": "Undo followed by redo changed the constructed world"})
	elif kind == "aid":
		# Replays read JSON numbers as floats, so the target is compared key by key.
		_checks += 1
		for key in ["grid", "magnet", "sidewalk"]:
			if op.aids.has(key) and aids[key] != int(op.aids[key]): issues.append({"code": "aid_state", "detail": "Toolbar %s aid differs from the operation's target" % key})
	else:
		if not (op.tool == "hand" and _world._tool == Main.Toolbar.Action.HAND):
			await Support.select_tool(self, _world, TOOLS[op.tool], touch)
		_frame(op)
		_report.inputs[op.input] = _report.inputs.get(op.input, 0) + 1
		_report.zoom_min = minf(_report.zoom_min, _world._camera.zoom.x)
		_report.zoom_max = maxf(_report.zoom_max, _world._camera.zoom.x)
		if op.cancel != "": _report.cancel_modes[op.cancel] = _report.cancel_modes.get(op.cancel, 0) + 1
		start = Time.get_ticks_usec()
		snap = await _gesture(op)
	Support.settle_animations(self)
	await process_frame
	var elapsed := (Time.get_ticks_usec() - start) / 1000.0
	var structural: Array = Audit.inspect(_world, _trace.steps.size() % 8 == 0 or _trace.steps.size() == _total_steps)
	if structural.any(func(issue): return issue.get("fatal", false)):
		for issue in structural: await _finding(issue, before.data, {"capture": "unsafe after structural failure"})
		return false
	var after := _state()
	var changed: bool = not _same(after.stable, before.stable)
	var gesture := kind == "stroke"
	var category := ""
	if gesture and op.cancel != "":
		_checks += 1
		if changed: issues.append({"code": "cancel_state", "detail": "%s failed to cancel %s" % [op.cancel, op.tool]})
		elif _world._history.size() != depth: issues.append({"code": "cancel_history", "detail": "Cancelled stroke added an undo entry"})
	elif _world._history.size() > depth:
		_last_before = before.stable
		_last_after = after.stable
		_last_depth = _world._history.size()
	if gesture:
		var added := _added_paths(live.walk, _world._walkways.paths)
		category = _count_created(op, live, added, issues)
		issues.append_array(_check_preview(op, snap, live, added))
		if op.get("magnet_hidden", false): issues.append({"code": "touch_magnet_hidden", "detail": "The Magnet button was hidden during a carried touch drag"})
		if _world._history.size() > depth: _last_category = category if not category.is_empty() else "stroke"
	_checks += 1
	issues.append_array(structural)
	_checks += 1
	if not Main.WorldStore.validate(after.data): issues.append({"code": "world_document", "detail": "Constructed world does not pass save-format validation"})
	if kind == "aid":
		var toggle: Dictionary = _report.aid_toggles.get(pattern, {"attempts": 0, "changed": 0})
		toggle.attempts += 1
		if aids != aids_before: toggle.changed += 1
		_report.aid_toggles[pattern] = toggle
	else:
		var outcome := "changed" if changed else ("cancelled" if op.get("cancel", "") != "" else "rejected")
		if kind == "history": outcome = "changed" if depth > 0 else "rejected"
		_record_coverage(pattern, outcome, elapsed)
	if gesture: _record_combo(aids, changed)
	_report.operations += 1
	var fatal := false
	for issue in issues:
		fatal = fatal or issue.get("fatal", false)
		await _finding(issue, before.data, after.data)
	_write("seed-%s-progress.json" % _seed, _trace)
	_write("report.json", _report)
	return not fatal


## Created counts are measured as the difference of the real world around the step, never from attempts.
func _count_created(op: Dictionary, before: Dictionary, added: Array, issues: Array) -> String:
	var category := ""
	var tool: String = op.tool
	issues.append_array(_duplicate_issues(added, before.walk))
	if tool == "road" and before.aids.sidewalk > 0 and not added.is_empty():
		_report.created.sidewalks += added.size()
		category = "road_sidewalk"
	if ENTRANCE_TOOLS.has(tool) and not added.is_empty():
		_report.created.entrance_walkways += added.size()
		if category.is_empty(): category = "house_entrance"
	for path in added:
		for end in [path[0], path[path.size() - 1]]:
			if _touches(end, before.walk): _report.created.walkway_joins += 1
	var bridges: int = _world._walkways.crossings.bridges.size()
	if bridges > before.bridges: _report.created.footbridges += bridges - before.bridges
	var new_features: Array = _world._features.filter(func(feature): return not before.features.has(feature))
	if tool == "lamp" and new_features.filter(func(feature): return feature.kind == "lamp").size() >= 2:
		_report.created.lamp_rows += 1
	if tool == "hand":
		var moved := 0
		for i in before.features.size():
			var feature = before.features[i]
			if is_instance_valid(feature) and _world._features.has(feature) and not feature.transform.is_equal_approx(before.transforms[i]): moved += 1
		_report.created.hand_moves += moved
	return category


## Matching the preview to the committed result, for footpaths and placements that a gesture finished with its release.
func _check_preview(op: Dictionary, snap: Dictionary, before: Dictionary, added: Array) -> Array:
	var issues: Array = []
	if op.cancel != "" or snap.is_empty(): return issues
	var tool: String = op.tool
	if tool == "walkway":
		var preview: PackedVector2Array = snap.walk_preview
		if preview.size() < 2: return issues
		var commit: bool = snap.walk_valid and Walkways.length(preview) >= Walkways.MIN_LENGTH
		_checks += 1
		_report.preview_checks.checks += 1
		var matches: bool = added.size() == (1 if commit else 0) and (not commit or _same_path(added[0], preview))
		if not matches:
			_report.preview_checks.failures += 1
			issues.append({"code": "preview_commit", "detail": "Footpath preview was %s but %d footpaths were laid" % ["valid" if commit else "refused", added.size()]})
	elif PLACEMENT_TOOLS.has(tool):
		if not snap.feature_position.is_finite(): return issues
		var new_features: Array = _world._features.filter(func(feature): return not before.features.has(feature))
		_checks += 1
		_report.preview_checks.checks += 1
		var matches: bool = new_features.is_empty()
		if snap.feature_valid: matches = new_features.size() == 1 and new_features[0].position.distance_to(snap.feature_position) < 0.5
		if not matches:
			_report.preview_checks.failures += 1
			issues.append({"code": "preview_commit", "detail": "Placement preview was %s but %d objects were added" % ["valid" if snap.feature_valid else "refused", new_features.size()]})
	elif tool == "hand" and snap.original != null and is_instance_valid(snap.original):
		var original = snap.original
		_checks += 1
		_report.preview_checks.checks += 1
		if op.has("release_screen"):
			# A drop on the remove target takes the carried object away; Undo brings it back.
			if _world._features.has(original):
				_report.preview_checks.failures += 1
				issues.append({"code": "remove_drop", "detail": "Object dropped on the remove target stayed in the world"})
		else:
			var expected: Vector2 = snap.feature_position if snap.feature_valid and snap.feature_position.is_finite() else snap.original_position
			if original.position.distance_to(expected) > 0.5:
				_report.preview_checks.failures += 1
				issues.append({"code": "preview_commit", "detail": "Carried object ended at %s; its preview was %s" % [original.position, expected]})
	return issues


func _state() -> Dictionary:
	var data: Dictionary = Main.WorldStore.capture(_world)
	return {"data": data, "stable": _stable(data)}


func _stable(data: Dictionary) -> Dictionary:
	var stable := data.duplicate(true)
	stable.erase("camera")
	# Tapping a switch is live play, not a construction-history edit.
	for junction in stable.switches: junction.erase("selected")
	return stable


## Footpaths and features before a step, to measure what the step created or moved.
func _live() -> Dictionary:
	var features: Array = _world._features.duplicate()
	var transforms: Array = []
	for feature in features: transforms.append(feature.transform)
	return {"walk": _world._walkways.paths.duplicate(), "features": features, "transforms": transforms, "bridges": _world._walkways.crossings.bridges.size(), "aids": {}}


func _snapshot() -> Dictionary:
	var preview = _world._feature_preview
	var original = _world._feature_original
	return {
		"walk_preview": _world._walkways.preview.duplicate(),
		"walk_valid": _world._walkways.preview_valid,
		"feature_valid": _world._feature_valid,
		"feature_position": preview.position if is_instance_valid(preview) else Vector2.INF,
		"original": original,
		"original_position": original.position if is_instance_valid(original) else Vector2.INF,
	}


## Scalar fields that WorldStore.capture() writes in radians. Only those compare modulo TAU;
## a full turn in a position, offset or length is a real difference.
const ANGLE_KEYS := {"rotation": true, "carousel": true}


func _same(a, b, key := "") -> bool:
	if (a is float or a is int) and (b is float or b is int):
		if ANGLE_KEYS.has(key): return absf(angle_difference(float(a), float(b))) <= 0.01
		return absf(float(a) - float(b)) <= 0.01
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for i in a.size():
			if not _same(a[i], b[i]): return false
		return true
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size(): return false
		for field in a:
			if not b.has(field) or not _same(a[field], b[field], field): return false
		return true
	return a == b


## Two footpaths are the same when their points match in either direction.
func _same_path(a, b) -> bool:
	if a.size() != b.size(): return false
	var forward := true
	var backward := true
	for i in a.size():
		if a[i].distance_to(b[i]) > 0.01: forward = false
		if a[i].distance_to(b[b.size() - 1 - i]) > 0.01: backward = false
		if not forward and not backward: return false
	return true


func _added_paths(before: Array, after: Array) -> Array:
	var added: Array = []
	for path in after:
		var found := false
		for old in before:
			if _same_path(path, old):
				found = true
				break
		if not found: added.append(path)
	return added


## Newly laid footpaths are compared with the existing ones and with each other, never the whole old world.
func _duplicate_issues(added: Array, existing: Array) -> Array:
	var issues: Array = []
	for i in added.size():
		_checks += 1
		var duplicate := false
		for old in existing:
			if _same_path(added[i], old): duplicate = true
		for j in i:
			if _same_path(added[i], added[j]): duplicate = true
		if duplicate: issues.append({"code": "walkway_duplicate", "detail": "A newly laid footpath repeats an existing or newly laid one"})
	return issues


func _touches(point: Vector2, paths: Array) -> bool:
	for path in paths:
		for other in path:
			if other.distance_to(point) < 0.5: return true
	return false


func _current_aids() -> Dictionary:
	var toolbar = _world._toolbar
	return {"grid": int(toolbar.grid_mode), "magnet": 1 if toolbar.magnet_enabled else 0, "sidewalk": int(toolbar.sidewalk_mode)}


## Reaches the target aids with real toolbar taps. Each aid is tapped from a tool whose toolbar shows it.
func _set_aids(target: Dictionary, touch: bool, changes: Array) -> void:
	var now := _current_aids()
	if target.has("grid"):
		# One tap moves 0 → 1 → 2 → 0 (off, right angles, 45°).
		for i in posmod(int(target.grid) - int(now.grid), 3):
			await Support.select_tool(self, _world, Main.Toolbar.Action.ROAD, touch)
			await _tap_aid(Main.Toolbar.Action.GRID_AID, "grid", touch, changes)
	if target.has("magnet") and now.magnet != int(target.magnet):
		await Support.select_tool(self, _world, Main.Toolbar.Action.COTTAGE, touch)
		await _tap_aid(Main.Toolbar.Action.MAGNET_AID, "magnet", touch, changes)
	if target.has("sidewalk"):
		# One tap moves 0 → 1 → 2 → 0.
		for i in posmod(int(target.sidewalk) - int(now.sidewalk), 3):
			await Support.select_tool(self, _world, Main.Toolbar.Action.ROAD, touch)
			await _tap_aid(Main.Toolbar.Action.SIDEWALK_AID, "sidewalk", touch, changes)
	var after := _current_aids()
	for key in ["grid", "magnet", "sidewalk"]:
		if target.has(key) and after[key] != int(target[key]):
			await _finding({"code": "aid_state", "detail": "The %s aid is %s after taps; the operation expects %s" % [key, after[key], target[key]]}, {}, {})


func _tap_aid(action: int, aid_name: String, touch: bool, changes: Array) -> void:
	var button: Button = _world._toolbar._buttons[action]
	if not button.is_visible_in_tree():
		await _finding({"code": "aid_unreachable", "detail": "The %s aid button is hidden for the tool in use" % aid_name}, {}, {})
		return
	var was: int = _current_aids()[aid_name]
	Support.tap_button(self, _world, action, touch)
	Support.settle_animations(self)
	await process_frame
	changes.append("%s %d>%d" % [aid_name, was, _current_aids()[aid_name]])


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


## Plays one gesture. Returns the preview as it was just before the release, for the preview checks.
func _gesture(op: Dictionary) -> Dictionary:
	var points: Array[Vector2] = []
	for point in op.points: points.append(Vector2(point[0], point[1]))
	var touch: bool = op.input == "touch"
	var release_at := Vector2.INF
	if op.has("release_screen"): release_at = Vector2(op.release_screen[0], op.release_screen[1])
	_pointer(points[0], true, touch)
	for i in range(1, points.size()):
		var steps := maxi(1, ceili(points[i - 1].distance_to(points[i]) * _world._camera.zoom.x / 24))
		for part in range(1, steps + 1):
			_motion(points[i - 1].lerp(points[i], float(part) / steps), touch)
			if not _headless: await process_frame
	if release_at.is_finite():
		# The remove target is in the toolbar: the last movement goes to its screen position, not to a world point.
		var current: Vector2 = _world.get_canvas_transform() * points[-1]
		var drop_steps := maxi(1, ceili(current.distance_to(release_at) / 24))
		for part in range(1, drop_steps + 1):
			_motion_screen(current.lerp(release_at, float(part) / drop_steps), touch)
			if not _headless: await process_frame
	if op.get("second_magnet", false) and touch: await _second_finger_magnet(op)
	if not release_at.is_finite():
		# The release re-solves the placement at the release point with the magnet lock the
		# press acquired; a tap has no motion update between press and release, so without
		# this the snapshot would hold the press-time preview the release supersedes (730007:
		# ghost 4.6 px from the placed cottage). One motion update at the final point puts
		# the snapshot on the same solve the release will commit.
		_motion(points[-1], touch)
		if not _headless: await process_frame
	var snap := _snapshot()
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
	if release_at.is_finite(): _pointer_screen(release_at, false, touch)
	else: _pointer(points[-1], false, touch)
	if op.cancel == "focus" and not _legacy():
		# Format 2 models the player returning to the app; format 1 recordings replay the original
		# behaviour above (the focus-out and the release only). First prove the cancellation left
		# no gesture or pending state behind, so the return cannot hide a survivor: after the
		# focus-out reset and the release above, no pointer may be active, held or resuming.
		var leftovers: Dictionary = _world.input_state_snapshot()
		_gesture_expect(leftovers.active_index == -1 and leftovers.touches.is_empty() and leftovers.resume_pointers.is_empty(), "focus_cancel_leftovers", "the focus-lost cancel left input state behind: %s" % [leftovers])
		_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
		if _world.simulation_paused:
			# The returning player's first tap lands on the map: the pause-resume path in Main
			# swallows it and unpauses, so it must resume the game and apply no map action.
			# Without this modelling the next operation's first tap is eaten the same way and
			# its aid or tool selection silently does nothing (aid_unreachable/aid_state after
			# every focus cancel). On Windows the focus-out does not pause, so no resume tap is
			# sent there.
			var before_resume: Dictionary = _state().stable
			_pointer_screen(Vector2(640, 360), true, touch)
			_pointer_screen(Vector2(640, 360), false, touch)
			Support.settle_animations(self)
			await process_frame
			_gesture_expect(not _world.simulation_paused, "focus_resume_failed", "the tap after returning to the app did not resume the game")
			_gesture_expect(_same(_state().stable, before_resume), "focus_resume_acted", "the resume tap changed the constructed world")
			# And the next tap is a real tap again: a press begins an interaction. The probe is
			# cancelled before its release, so it builds nothing itself.
			_pointer_screen(Vector2(640, 360), true, touch)
			_gesture_expect(_world.input_state_snapshot().active_index != -1, "focus_next_tap_ignored", "the tap after the resume tap began no interaction")
			_world._cancel_interaction()
			_pointer_screen(Vector2(640, 360), false, touch)
			Support.settle_animations(self)
			await process_frame
	return snap


## A second finger on the Magnet button while a carried object is dragged: the touch way to switch the magnet.
func _second_finger_magnet(op: Dictionary) -> void:
	# The touch magnet exists only for a carried object that has really moved (a press on empty ground pans instead).
	if _world._feature_preview == null or not _world._aid_hand_moved:
		op["magnet_skipped"] = true
		return
	var button: Button = _world._toolbar._buttons[Main.Toolbar.Action.MAGNET_AID]
	if not button.is_visible_in_tree():
		op["magnet_hidden"] = true
		return
	var at := button.get_global_rect().get_center()
	var down := InputEventScreenTouch.new()
	down.index = 1
	down.position = at
	down.pressed = true
	root.push_input(down, true)
	var up := InputEventScreenTouch.new()
	up.index = 1
	up.position = at
	up.pressed = false
	root.push_input(up, true)
	op["magnet_after_second_finger"] = _current_aids()


func _pointer(point: Vector2, pressed: bool, touch: bool) -> void:
	_pointer_screen(_world.get_canvas_transform() * point, pressed, touch)


func _pointer_screen(screen: Vector2, pressed: bool, touch: bool) -> void:
	var event: InputEvent = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
	event.position = screen
	event.pressed = pressed
	if touch: event.index = 0
	else: event.button_index = MOUSE_BUTTON_LEFT
	root.push_input(event, true)


func _motion(point: Vector2, touch: bool) -> void:
	_motion_screen(_world.get_canvas_transform() * point, touch)


func _motion_screen(screen: Vector2, touch: bool) -> void:
	var event: InputEvent = InputEventScreenDrag.new() if touch else InputEventMouseMotion.new()
	event.position = screen
	if touch: event.index = 0
	root.push_input(event, true)


func _record_coverage(pattern: String, outcome: String, elapsed: float) -> void:
	var entry: Dictionary = _report.coverage.get(pattern, {"attempts": 0, "changed": 0, "rejected": 0, "cancelled": 0, "max_ms": 0.0})
	entry.attempts += 1
	entry[outcome] += 1
	entry.max_ms = maxf(entry.max_ms, elapsed)
	_report.coverage[pattern] = entry


func _record_combo(aids: Dictionary, changed: bool) -> void:
	var key := "grid=%d,magnet=%d,sidewalk=%d" % [aids.grid, aids.magnet, aids.sidewalk]
	var entry: Dictionary = _report.aid_combinations.get(key, {"attempts": 0, "changed": 0})
	entry.attempts += 1
	if changed: entry.changed += 1
	_report.aid_combinations[key] = entry


func _bump_atomic(category: String, ok: bool) -> void:
	var entry: Dictionary = _report.history.atomic.get(category, {"checks": 0, "failures": 0})
	entry.checks += 1
	if not ok: entry.failures += 1
	_report.history.atomic[category] = entry


## Saves the constructed world, loads it back and restores it into a fresh world; the two states must match.
func _round_trip(label: String) -> void:
	var data: Dictionary = Main.WorldStore.capture(_world)
	var path := _output.path_join("seed-%s-%s.roundtrip.json" % [_seed, label])
	var saved: Error = Main.WorldStore.save_world(path, data)
	var loaded: Dictionary = Main.WorldStore.load_world(path) if saved == OK else {"status": "unsaved"}
	var copy = await Support.fresh_world(self, null, true, true)
	if loaded.get("status") == "loaded": Main.WorldStore.restore(copy, loaded.data)
	Support.settle_animations(self)
	await process_frame
	var again: Dictionary = Main.WorldStore.capture(copy)
	await _discard(copy)
	_checks += 1
	_report.round_trips.checks += 1
	var same: bool = loaded.get("status") == "loaded" and _same(_stable(data), _stable(again))
	if not same:
		_report.round_trips.failures += 1
		await _finding({"code": "save_round_trip", "detail": "Saved and reloaded world differs from the constructed one (status %s)" % loaded.get("status", "")}, data, again)


func _discard(world) -> void:
	world.process_mode = Node.PROCESS_MODE_DISABLED
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.05).timeout
	world.queue_free()
	await process_frame


## A format 1 recording replays with the original harness behaviour; format 2 is the current one.
func _legacy() -> bool:
	return _format < 2


## The behaviour format of a parsed replay, or -1 for a file that is not a construction replay or
## names a format this harness does not know. JSON reads numbers as floats.
static func _replay_format(parsed) -> int:
	if not parsed is Dictionary or parsed.get("schema") != 1 or not parsed.get("steps") is Array: return -1
	var value = parsed.get("format", 1)
	if not (value is int or value is float) or float(value) != floorf(float(value)): return -1
	var format := int(value)
	return format if format >= 1 and format <= REPLAY_FORMAT else -1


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


func _expect(ok: bool, detail: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("SELF-TEST FAILED: ", detail)


## An assertion inside a gesture (the focus-lost return), counted like every other check and
## reported as a finding with a code, not as a self-test failure.
func _gesture_expect(ok: bool, code: String, detail: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FINDING ", JSON.stringify({"code": code, "detail": detail}))


func _has_code(issues: Array, code: String) -> bool:
	return issues.any(func(issue): return issue.code == code)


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
	# A rotation is an angle: the same orientation may be stored on either side of the ±π seam.
	_expect(_same({"rotation": PI}, {"rotation": -PI}), "a stored +π rotation equals -π")
	_expect(_same({"rotation": -PI + 1e-6}, {"rotation": PI - 1e-6}), "rotations just beside the ±π seam are equal")
	_expect(_same({"rotation": -PI + 1e-6}, {"rotation": PI + 1e-6}), "rotations just past the ±π seam are equal")
	_expect(_same({"rotation": 0.2}, {"rotation": 0.2 + TAU}), "a rotation and the same turn one full circle later are equal")
	_expect(_same({"rotation": 0.2}, {"rotation": 0.2 - TAU}), "a rotation and the same turn one full circle earlier are equal")
	_expect(_same({"carousel": PI}, {"carousel": -PI}), "the carousel angle also compares modulo a full turn")
	_expect(not _same({"rotation": 0.0}, {"rotation": 0.05}), "rotations 0.05 rad apart differ")
	_expect(not _same({"rotation": 0.0}, {"rotation": PI}), "opposite rotations differ")
	_expect(not _same({"offset": 1.0}, {"offset": 1.0 + TAU}), "a full turn in an offset is a real difference")
	_expect(not _same({"length": 1.0}, {"length": 1.0 + TAU}), "a full turn in a length is a real difference")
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
	await _verify_aids()
	await _verify_replay_formats()
	await _verify_walkway_audit()


## Real toolbar taps: each aid changes only its own state, and the sidewalk aid cycles 0 → 1 → 2 → 0.
func _verify_aids() -> void:
	var changes: Array = []
	await _set_aids({"grid": 1, "magnet": 0, "sidewalk": 0}, false, changes)
	_expect(_current_aids() == {"grid": 1, "magnet": 0, "sidewalk": 0}, "the grid tap switches only the grid")
	var grid_cycle: Array = []
	for i in 3:
		await Support.select_tool(self, _world, Main.Toolbar.Action.ROAD)
		await _tap_aid(Main.Toolbar.Action.GRID_AID, "grid", false, changes)
		grid_cycle.append(_current_aids().grid)
	_expect(grid_cycle == [2, 0, 1], "the grid aid cycles 1 → 2 → 0 → 1, got %s" % [grid_cycle])
	var cycle: Array = []
	for i in 3:
		await Support.select_tool(self, _world, Main.Toolbar.Action.ROAD)
		await _tap_aid(Main.Toolbar.Action.SIDEWALK_AID, "sidewalk", false, changes)
		cycle.append(_current_aids().sidewalk)
	_expect(cycle == [1, 2, 0], "the sidewalk aid cycles 0 → 1 → 2 → 0, got %s" % [cycle])
	await _set_aids({"grid": 0, "magnet": 1, "sidewalk": 0}, false, changes)
	_expect(_current_aids() == {"grid": 0, "magnet": 1, "sidewalk": 0}, "the magnet tap switches only the magnet")
	await _set_aids({"grid": 0, "magnet": 0, "sidewalk": 0}, false, changes)


## Replay formats: the parsing rules, and the behaviour of both formats on a focus-lost cancel.
## Format 2 (the recording default) models the player's return and resumes; format 1 keeps the
## original behaviour, where the focus-out pauses (except on Windows) and nothing resumes it.
func _verify_replay_formats() -> void:
	_expect(_replay_format(JSON.parse_string('{"schema": 1, "steps": []}')) == 1, "A building replay without a format reads as format 1")
	_expect(_replay_format(JSON.parse_string('{"schema": 1, "format": 1, "steps": []}')) == 1, "A format 1 building replay reads as format 1")
	_expect(_replay_format(JSON.parse_string('{"schema": 1, "format": 2, "steps": []}')) == 2, "A format 2 building replay reads as format 2")
	var refused: Array = ['{"schema": 1, "format": 3, "steps": []}', '{"schema": 1, "format": 1.5, "steps": []}', '{"schema": 1, "format": "2", "steps": []}', '{"schema": 2, "steps": []}', '{"schema": 1}']
	_expect(refused.all(func(text): return _replay_format(JSON.parse_string(text)) == -1), "Unknown building replay formats and schemas are refused")
	# Format 2's return, driven by hand here (the `_gesture` path asserts the same inside every
	# focus-cancelled operation of a run): press a cottage placement, lose focus, and check the
	# cleanup at once — before any frame or tween could tidy a survivor up — then the release,
	# the return, and two complete taps on the same spot: the first resumes and applies
	# nothing, the second places the cottage exactly once. (Where the focus-out does not pause
	# — Windows — the first tap already applies, exactly once.)
	var op := {"points": [[950, 450]], "tool": "cottage", "input": "mouse", "zoom": 1.0, "cancel": "focus"}
	await Support.select_tool(self, _world, Main.Toolbar.Action.COTTAGE)
	_frame(op)
	_pointer(Vector2(950, 450), true, false)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	var leftovers: Dictionary = _world.input_state_snapshot()
	_expect(leftovers.active_index == -1 and leftovers.touches.is_empty() and leftovers.resume_pointers.is_empty(), "format 2: the focus-lost cancel leaves no pointer behind, checked before any frame")
	_pointer(Vector2(950, 450), false, false)
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	var paused_on_return: bool = _world.simulation_paused
	var cottages_before: int = _world._features.filter(func(f): return f.kind == "cottage").size()
	var history_before: int = _world._history.size()
	_pointer(Vector2(950, 450), true, false)
	_pointer(Vector2(950, 450), false, false)
	Support.settle_animations(self)
	await process_frame
	if paused_on_return:
		_expect(not _world.simulation_paused, "format 2: the first tap after the return resumes the game")
		_expect(_world._features.filter(func(f): return f.kind == "cottage").size() == cottages_before and _world._history.size() == history_before, "format 2: the resume tap applies no map action")
		_pointer(Vector2(950, 450), true, false)
		_pointer(Vector2(950, 450), false, false)
		Support.settle_animations(self)
		await process_frame
		_expect(_world._features.filter(func(f): return f.kind == "cottage").size() == cottages_before + 1 and _world._history.size() == history_before + 1, "format 2: the next tap applies its map action exactly once")
	else:
		_expect(_world._features.filter(func(f): return f.kind == "cottage").size() == cottages_before + 1 and _world._history.size() == history_before + 1, "format 2: without a pause the tap after the return applies exactly once")
	_format = 1
	await Support.select_tool(self, _world, Main.Toolbar.Action.COTTAGE)
	_frame(op)
	await _gesture(op)
	_expect(_world.simulation_paused == (OS.get_name() != "Windows"), "format 1: a focus-lost cancel is not followed by a return, as recorded")
	_format = REPLAY_FORMAT
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	if _world.simulation_paused: _world.set_simulation_paused(false)


## One real footpath, then copies of it corrupted in place: the audit must name each fault.
func _verify_walkway_audit() -> void:
	var walk = _world._walkways
	await Support.select_tool(self, _world, Main.Toolbar.Action.WALKWAY)
	var op := {"points": [[300, 400], [700, 400], [700, 600]], "tool": "walkway", "input": "mouse", "zoom": 1.0, "cancel": ""}
	_frame(op)
	await _gesture(op)
	Support.settle_animations(self)
	await process_frame
	_expect(walk.paths.size() == 1, "a real footpath stroke lays one footpath")
	_expect(Audit.inspect(_world, true).is_empty(), "a committed footpath passes the full audit")
	var original: PackedVector2Array = walk.paths[0]
	var broken: PackedVector2Array = original.duplicate()
	broken[1] = Vector2(INF, 0.0)
	walk.paths[0] = broken
	_expect(_has_code(Audit.inspect(_world), "walkway_geometry"), "a non-finite footpath point is reported")
	walk.paths[0] = original
	walk.preview = PackedVector2Array([Vector2(0, 0), Vector2(20, 20)])
	_expect(_has_code(Audit.inspect(_world), "unfinished_walkway"), "a footpath preview left behind is reported")
	walk.preview = PackedVector2Array()
	var count: int = walk.paths.size()
	for i in Walkways.MAX_PATHS: walk.paths.append(original.duplicate())
	_expect(_has_code(Audit.inspect(_world), "walkway_limit"), "more footpaths than MAX_PATHS is reported")
	walk.paths.resize(count)
	walk.refresh()
	walk._nodes.append(Vector2(99999, 99999))
	_expect(_has_code(Audit.inspect(_world), "walkway_graph"), "a graph node without its link list is reported")
	walk._nodes.resize(walk._links.size())
	walk.refresh()
	walk.crossings.roads.append({"point": Vector2(5, 5)})
	_expect(_has_code(Audit.inspect(_world, true), "walkway_cache"), "a stale crossing cache is reported by compare_fresh")
	walk.refresh_crossings()
	_expect(Audit.inspect(_world, true).is_empty(), "the restored footpath state passes the audit")
