extends RefCounted
## Společná příprava testů; časovače skutečného ovládání a ukládání se nepřeskakují.


static func settle_animations(tree: SceneTree) -> void:
	advance_animations(tree, 1.0)


static func advance_animations(tree: SceneTree, seconds: float) -> void:
	# Dokončit krátké Tween animace přímo místo čekání 0,2–0,4 s v každé scéně.
	for tween in tree.get_processed_tweens():
		if tween.is_valid():
			tween.custom_step(seconds)


static func fresh_world(tree: SceneTree, previous, object_history := false, multiple_stations := false):
	# Saving owns its separate fixture and isolated temporary directory.
	tree.root.size = Vector2i(1280, 720)
	if is_instance_valid(previous):
		if previous.get("_soundscape") != null: previous._soundscape.set_process(false)
		for player in previous.find_children("*", "AudioStreamPlayer", true, false): player.stop()
		# Real audio release cannot be replaced by advancing animation tweens.
		await tree.create_timer(0.05).timeout
		previous.queue_free()
		await tree.process_frame
	var world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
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
