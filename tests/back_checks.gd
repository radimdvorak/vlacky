extends RefCounted
## One table of states for Android Back and Escape, run by the suites that own
## the fixtures: `view_ui` (map, menus, panels, cab, Free Drive) and
## `astronomy` (Planetarium). Each row stages a state and lists what is open
## before and after each request; "" is the bare map, "3d" the bare 3D view.
## Back never ends the game: on the bare map it does nothing.

const TestSupport := preload("res://tests/test_support.gd")


static func escape_key() -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	return event


## Everything Back can step out of, top first, with the view it lies over.
static func state_of(world) -> String:
	var open: Array[String] = []
	var tb = world._toolbar
	var Action = world.Toolbar.Action
	if world._updater.panel.opened: open.append("update")
	if world._crash_reports.panel.opened: open.append("crash")
	if world._sky_panel.opened: open.append("sky")
	if world._audio_panel.opened: open.append("credits" if world._audio_panel.showing_credits() else "audio")
	if tb.reset_pending: open.append("question")
	if tb.parents_page_open(): open.append("parents")
	elif tb.group_menu_open(Action.WORLD): open.append("settings")
	elif tb.group_menu_open(Action.NEW_WORLD): open.append("new_world")
	elif tb.picker_open(): open.append("menu")
	if world._cinema: open.append("cinema")
	var view = world.view_mode
	if view != null:
		if view._sky_date_bar_open(): open.append("date")
		if view._atlas_open(): open.append("atlas")
		if view._cab_picker.opened: open.append("fleet")
		if view._steer_open: open.append("steering")
		if view._env_open: open.append("environment")
		if view._explorer._telescope_on(): open.append("telescope")
		if view._explorer.active: open.append("planetarium")
		if world.is_free_drive_active(): open.append("drive")
		if world.in_3d(): open.append("3d")
	return " ".join(open)


static func clear(world) -> void:
	for panel in world.modal_panels():
		if panel.has_method("close"): panel.close()
		else: panel.hide_panel()
	world._updater.state = "idle"
	world.set_simulation_paused(false)
	world._cancel_interaction()
	world._toolbar.cancel_reset()
	if world._cinema: world._stop_cinema()
	if world.view_mode != null:
		world.view_mode.cancel_input(true)
		if world.view_mode._explorer.active: world.view_mode._explorer.exit()
	world.request_free_drive_stop(false)


## `rows`: [name, stage Callable, after one Back, after two]. Two Backs come
## with no frame between them and must be two steps. Escape walks the same
## rows: `escapes` overrides its expectations by name, otherwise they equal Back's.
static func run_table(tree: SceneTree, world, rows: Array, check: Callable, escapes := {}) -> void:
	for row in rows:
		var name: String = row[0]
		for count in [1, 2]:
			clear(world)
			await row[1].call()
			for i in 2: await tree.process_frame
			var start := state_of(world)
			var quits := 0
			for i in count: quits += int(TestSupport.press_back(world))
			var expected: String = row[1 + count]
			check.call(state_of(world) == expected and quits == 0, "%s: %d Back -> '%s' (got '%s', %d quits, from '%s')" % [name, count, expected, state_of(world), quits, start])
			for i in 2: await tree.process_frame
			check.call(state_of(world) == expected, "%s: nothing more happens in the frames after %d Back (got '%s')" % [name, count, state_of(world)])
		clear(world)
		await row[1].call()
		for i in 2: await tree.process_frame
		var wanted: Array = escapes.get(name, [row[2], row[3]])
		var before: int = world.get_meta("quit_requests", 0)
		for step in 2:
			tree.root.push_input(escape_key(), true)
			var want: String = wanted[step]
			check.call(state_of(world) == want, "%s: Escape %d -> '%s' (got '%s')" % [name, step + 1, want, state_of(world)])
		check.call(world.get_meta("quit_requests", 0) == before, "%s: Escape never leaves the game" % name)
	clear(world)


## With nothing open above it, one Back leaves the 3D view for the map, where
## the next does nothing. Then returns to the same view for the checks after it.
static func bare_view_leaves(world, settle: Callable) -> bool:
	var view = world.view_mode
	var mode: int = view.mode
	var subject: int = view.subject_id
	var left: bool = state_of(world) == "3d" and not TestSupport.press_back(world) and state_of(world) == ""
	left = not TestSupport.press_back(world) and state_of(world) == "" and left
	view.set_mode(mode, subject)
	await settle.call()
	return left


## The New World button held while Escape (or Back) comes: the request takes
## its one step and the release opens nothing.
static func held_press(tree: SceneTree, world, name: String, stage: Callable, after: String, check: Callable) -> void:
	for touch in [false, true]:
		for key in ["Escape", "Back"]:
			clear(world)
			await stage.call()
			for i in 2: await tree.process_frame
			var Action = world.Toolbar.Action
			var at: Vector2 = world._toolbar._buttons[Action.NEW_WORLD].get_global_rect().get_center()
			_press(tree, touch, true, at)
			check.call(world._ui_action == Action.NEW_WORLD, "%s: New World is held (precondition)" % name)
			if key == "Escape": tree.root.push_input(escape_key(), true)
			else: TestSupport.press_back(world)
			check.call(state_of(world) == after and world._ui_action == Action.NONE, "%s: %s with New World held -> '%s' (got '%s')" % [name, key, after, state_of(world)])
			_press(tree, touch, false, at)
			for i in 2: await tree.process_frame
			check.call(state_of(world) == after, "%s: the release after %s does nothing (got '%s')" % [name, key, state_of(world)])
	clear(world)


static func _press(tree: SceneTree, touch: bool, pressed: bool, at: Vector2) -> void:
	var event: InputEvent
	if touch:
		event = InputEventScreenTouch.new()
		event.index = 77
	else:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = pressed
	tree.root.push_input(event, true)


## Panels and menus over the map, the cab or Free Drive. `base` is the state
## that lies beneath, `after_base` what the next Back makes of it.
static func common_rows(world, stage_base: Callable, base: String, after_base: String) -> Array:
	var tb = world._toolbar
	var Action = world.Toolbar.Action
	var rows := [
		["audio", func(): world._open_audio_settings()],
		["sky", func(): world._open_sky_settings()],
		["crash reports", func(): world._crash_reports.show_settings()],
		["update", func(): world._updater.panel.show_status("Test")],
		["settings", func(): tb.activate(Action.WORLD)],
		["new world", func(): tb.activate(Action.NEW_WORLD)],
		["music menu", func(): tb.music_controls().present()],
	]
	rows.append(["update over audio", func(): world._open_audio_settings(); world._updater.panel.show_status("Test")])
	var out := []
	for row in rows:
		var open: Callable = row[1]
		var after: Array = [_join("audio", base), base] if row[0] == "update over audio" else [base, after_base]
		out.append([title(row[0], base), _staged(stage_base, open)] + after)
	out.append([title("audio credits", base), _staged(stage_base, func(): world._open_audio_settings(); world._audio_panel.press("credits")), _join("audio", base), base])
	# A running download stays: only its own button (or Escape) throws it away.
	out.append([title("download", base), _staged(stage_base, func(): world._updater.state = "download"; world._updater.panel.show_status("Test", "", "Zrušit")), _join("update", base), _join("update", base)])
	out.append([title("parents", base), _staged(stage_base, func(): tb.activate(Action.WORLD); tb.activate(Action.PARENTS_MENU)), _join("settings", base), base])
	return out


static func title(name: String, base: String) -> String:
	return name if base == "" else "%s over %s" % [name, base]


static func _staged(stage_base: Callable, open: Callable) -> Callable:
	return func():
		await stage_base.call()
		open.call()


static func _join(top: String, base: String) -> String:
	return (top + " " + base).strip_edges()
