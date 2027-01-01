extends RefCounted
## Společná příprava testů; časovače skutečného ovládání a ukládání se nepřeskakují.


static func settle_animations(tree: SceneTree) -> void:
	advance_animations(tree, 1.0)


static func advance_animations(tree: SceneTree, seconds: float) -> void:
	# Dokončit krátké Tween animace přímo místo čekání 0,2–0,4 s v každé scéně.
	for tween in tree.get_processed_tweens():
		if tween.is_valid():
			tween.custom_step(seconds)


static func stop_world_audio(world: Node) -> void:
	if not is_instance_valid(world): return
	if world.get("_soundscape") != null: world._soundscape.set_process(false)
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null


static func dispose_world(tree: SceneTree, world: Node, settle_seconds := 0.15) -> void:
	if not is_instance_valid(world): return
	stop_world_audio(world)
	world.queue_free()
	for i in 2: await tree.process_frame
	# Let Godot's audio mixer thread release stopped Ogg/WAV playbacks before exit.
	if settle_seconds > 0.0:
		await tree.create_timer(settle_seconds).timeout


static func fresh_world(tree: SceneTree, previous, object_history := false, multiple_stations := false):
	# Saving owns its separate fixture and isolated temporary directory.
	tree.root.size = Vector2i(1280, 720)
	if is_instance_valid(previous):
		# Real audio release cannot be replaced by advancing animation tweens.
		await dispose_world(tree, previous, 0.05)
	var world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	# Pin the Czech source language: suites assert Czech texts and CI
	# machines may run with an English or C locale.
	world.language_choice = "cs"
	world.parent_gate_msec = 0  # Tests tap instantly; the held gesture has its own check.
	world.record_object_history = object_history
	world.multiple_stations_enabled = multiple_stations
	tree.root.add_child(world)
	# Native containers need their deferred layout before input is dispatched.
	await tree.process_frame
	await tree.process_frame
	# The game starts in hand mode; scenarios build rails right away.
	world._select_tool(world.Toolbar.Action.TRACK)
	return world


static func select_station(tree: SceneTree, world, small := false) -> void:
	var actions: Dictionary = world.Toolbar.Action
	await select_tool(tree, world, actions.SMALL_STATION if small else actions.STATION)


## The picker group that lists an action, or -1 when it is a main toolbar button.
static func group_of_action(world, action: int) -> int:
	for group in world.Toolbar.group_keys():
		if world.Toolbar.group_options(group).has(action): return group
	return -1


static func button_center(world, action: int) -> Vector2:
	var button: Button = world._toolbar._buttons[action]
	if not button.is_visible_in_tree():
		var group := group_of_action(world, action)
		if group != -1: button = world._toolbar._buttons[group]
	return button.get_global_rect().get_center()


static func select_tool(tree: SceneTree, world, action: int, touch := false) -> void:
	var group := group_of_action(world, action)
	if group != -1 and not world._toolbar.group_menu_open(group):
		tap_button(tree, world, group, touch)
		await tree.process_frame
	if group == world.Toolbar.Action.WORLD and world._toolbar.group_menu_open(group):
		# On short windows the lower sections sit below the fold; scroll
		# like a finger would so the tap lands on the visible button.
		var panel: PanelContainer = world._toolbar._group_panels[group]
		var target: Button = world._toolbar._buttons[action]
		for attempt in 3:
			if panel.get_global_rect().encloses(target.get_global_rect()): break
			var delta := target.get_global_rect().get_center().y - panel.get_global_rect().get_center().y
			if absf(delta) < 1.0: break
			world._toolbar.scroll_menu_by(delta)
			await tree.process_frame
	tap_button(tree, world, action, touch)
	if world.Toolbar.group_keys().has(action):
		await tree.process_frame


static func tap_button(tree: SceneTree, world, action: int, touch := false) -> void:
	var point := button_center(world, action)
	for pressed in [true, false]:
		var event: InputEvent = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
		if touch: event.index = 0
		else: event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		tree.root.push_input(event, true)
