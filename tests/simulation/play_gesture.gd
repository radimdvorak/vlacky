extends RefCounted
## Real input for the live-play simulation: toolbar taps and viewport pointer or touch events.
## Points are world coordinates; the viewport transform turns them into event positions.
const Support := preload("res://tests/test_support.gd")
const Main := preload("res://scripts/main.gd")
const Action := Main.Toolbar.Action
## How far the second finger lands from the stroke, in world pixels; a cancelled stroke only needs it to be on screen.
const SECOND_FINGER_OFFSET := Vector2(60, 0)
## The longest wait for the 3D view to be built after its button; a view that is still not ready is a finding.
const VIEW_FRAMES_LIMIT := 1800


## World points as JSON-ready pairs, rounded so that a replay reads the same numbers.
static func encode(points: Array) -> Array:
	var encoded: Array = []
	for point in points: encoded.append([snappedf(point.x, 0.01), snappedf(point.y, 0.01)])
	return encoded


## The camera a finger would use: the stroke fits the view and the zoom never exceeds the request.
static func view_for(points: Array, zoom: float) -> Dictionary:
	var first := Vector2(float(points[0][0]), float(points[0][1]))
	var bounds := Rect2(first, Vector2.ONE)
	for point in points: bounds = bounds.expand(Vector2(float(point[0]), float(point[1])))
	var fit := clampf(minf(zoom, minf(960.0 / maxf(bounds.size.x, 1.0), 310.0 / maxf(bounds.size.y, 1.0))), 0.4, 2.5)
	var center := bounds.get_center() - Vector2(625, 350) / fit
	return {"zoom": snappedf(fit, 0.001), "position": [snappedf(center.x, 0.01), snappedf(center.y, 0.01)]}


## Moves the camera to the op's recorded view.
static func frame(world, op: Dictionary) -> void:
	world._camera.zoom = Vector2.ONE * float(op.view.zoom)
	world._camera.position = Vector2(float(op.view.position[0]), float(op.view.position[1]))
	world._camera.force_update_scroll()
	world.queue_redraw()


## Stops the engine time and returns the time scale it had, for `restore_time`: every frozen wait goes
## back to the scale it found, not to a fixed 1.0 that would end an enclosing freeze.
static func freeze_time() -> float:
	var previous := Engine.time_scale
	Engine.time_scale = 0.0
	return previous


static func restore_time(previous: float) -> void:
	Engine.time_scale = previous


## One engine frame in which the world's tweens do not move with the wall clock: they advance
## only through their custom steps, so a replay reaches the same positions.
static func idle(tree: SceneTree) -> void:
	var time := freeze_time()
	await tree.process_frame
	restore_time(time)


## Picks a tool through the real toolbar. A group menu opens first and its rows settle before
## the tap, as they do for a finger.
static func select(tree: SceneTree, world, action: int, touch := false) -> void:
	var group: int = Support.group_of_action(world, action)
	if group != -1 and not world._toolbar.group_menu_open(group):
		await button(tree, world, group, touch)
		await idle(tree)
		Support.settle_animations(tree)
		await idle(tree)
	await button(tree, world, action, touch)
	await idle(tree)
	Support.settle_animations(tree)


## A toolbar tap outside the environment menu. While that menu is open, the first tap elsewhere only
## closes it (the toolbar answers NONE), so the menu is closed with its own button first, as a child would.
static func button(tree: SceneTree, world, action: int, touch := false) -> void:
	if action != Action.ENVIRONMENT and world._toolbar.environment_menu_open():
		Support.tap_button(tree, world, Action.ENVIRONMENT, touch)
		await idle(tree)
		Support.settle_animations(tree)
		await idle(tree)
	Support.tap_button(tree, world, action, touch)


## Season, weather and day-or-evening live in the environment menu, which is not a tool group:
## it must be opened first, and each choice keeps it open, as a child would see it.
static func environment(tree: SceneTree, world, action: int, touch := false) -> void:
	if not world._toolbar.environment_menu_open():
		Support.tap_button(tree, world, Action.ENVIRONMENT, touch)
		await idle(tree)
		Support.settle_animations(tree)
		await idle(tree)
	Support.tap_button(tree, world, action, touch)
	await idle(tree)
	Support.settle_animations(tree)


## A grid aid value as a mode: 0 off, 1 right angles, 2 with 45° diagonals. Older replays name it as a bool or as 0/1
## (JSON reads numbers as floats).
static func grid_mode(value) -> int:
	if value is bool: return 1 if value else 0
	return clampi(int(value), 0, 2)


## The construction aids (grid, magnet, sidewalk) sit in the aid panel, which shows only for the tools that
## use them: the tool is picked first. Each aid that differs from `target` gets its real taps; the grid and
## the sidewalk aid cycle 0, 1, 2, 0 with one tap each. Keys that the target does not name stay as they are.
static func aids(tree: SceneTree, world, tool: int, target: Dictionary, touch := false) -> void:
	var toolbar = world._toolbar
	var wanted_grid: int = grid_mode(target.get("grid", toolbar.grid_mode))
	var wanted_magnet: bool = bool(target.get("magnet", toolbar.magnet_enabled))
	var wanted_sidewalk: int = int(target.get("sidewalk", toolbar.sidewalk_mode))
	var grid_taps: int = (wanted_grid - toolbar.grid_mode + 3) % 3
	var magnet_tap: bool = toolbar.magnet_enabled != wanted_magnet
	var sidewalk_taps: int = (wanted_sidewalk - toolbar.sidewalk_mode + 3) % 3
	if not (grid_taps > 0 or magnet_tap or sidewalk_taps > 0): return
	await select(tree, world, tool, touch)
	for _tap in grid_taps:
		await button(tree, world, Action.GRID_AID, touch)
		await idle(tree)
		Support.settle_animations(tree)
	if magnet_tap:
		await button(tree, world, Action.MAGNET_AID, touch)
		await idle(tree)
		Support.settle_animations(tree)
	for _tap in sidewalk_taps:
		await button(tree, world, Action.SIDEWALK_AID, touch)
		await idle(tree)
		Support.settle_animations(tree)


## The Christmas mode button shows only in winter and December. The calendar month is fixed by the
## fixture (world.set_calendar_month), so a replay does not depend on the day it runs.
static func christmas(tree: SceneTree, world, touch := false) -> void:
	await button(tree, world, Action.CHRISTMAS, touch)
	await idle(tree)
	Support.settle_animations(tree)


## Music on or off through the music panel: the Music button opens it, and its mute button ("Ztišit" or
## "Zapnout") changes the sound. The mute button is tapped only when the panel does not show the wanted
## state already, and the panel is closed again with the Music button, as a child would do.
static func music(tree: SceneTree, world, on: bool, touch := false) -> void:
	await button(tree, world, Action.MUSIC, touch)
	await idle(tree)
	Support.settle_animations(tree)
	var controls = world._toolbar._music_controls
	var model = controls.model
	var sounding: bool = bool(model.enabled) and float(model.volume) > 0.0
	if sounding != on:
		var center: Vector2 = controls.get_global_rect().position + controls.button_rect(false).get_center()
		screen_tap(tree, center, touch)
		await idle(tree)
		Support.settle_animations(tree)
	await button(tree, world, Action.MUSIC, touch)
	await idle(tree)
	Support.settle_animations(tree)


## A tap on a point of the screen itself (panels are not in the world): press and release.
static func screen_tap(tree: SceneTree, point: Vector2, touch: bool) -> void:
	for pressed in [true, false]:
		var event: InputEvent = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
		if touch: event.index = 0
		else: event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		tree.root.push_input(event, true)


## The nodes of the 2D simulation that the engine calls each frame. `extended` (replay format 3)
## adds the nodes the fixed step also advances from format 3 on: the automatic crossing gates
## (the roads' own nodes, not world features), the parking manoeuvres and the crate wishes, so
## they cannot keep processing on engine frames while the simulation is held.
static func simulation_nodes(world, extended := false) -> Array:
	var nodes: Array = [world, world._traffic, world._helpers, world._walks, world._takers, world._invitations]
	for group in [world._trains, world._boats, world._features]:
		for node in group: if is_instance_valid(node): nodes.append(node)
	if extended:
		for node in world._roads._crossing_nodes:
			if is_instance_valid(node) and not (node in nodes): nodes.append(node)
		nodes.append(world._crate_wishes)
		nodes.append(world._parking)
	return nodes


## Stops the engine's own calls of the 2D simulation, which the harness then steps itself (`_simulate`)
## or holds still while it waits for something else. Returns the nodes that were processing and are now
## stopped; `release_simulation` restarts only those, so a node that was idle on its own (a lamp, a pier,
## a train held by a drag) stays idle.
static func hold_simulation(world, extended := false) -> Array:
	var held: Array = []
	for node in simulation_nodes(world, extended):
		if node.is_processing():
			node.set_process(false)
			held.append(node)
	return held


static func release_simulation(held: Array) -> void:
	for node in held: if is_instance_valid(node): node.set_process(true)


## A wait of real seconds (the dummy audio driver releasing a world) in which the engine time stands still:
## the frames it takes follow the wall clock, and the clocks of a live world (wishes, parking, traffic)
## would otherwise carry that time into the run.
static func frozen_wait(tree: SceneTree, seconds: float) -> void:
	var time := freeze_time()
	await tree.create_timer(seconds, true, false, true).timeout
	restore_time(time)


## The 3D view and the map: the view buttons are plain taps. Building the 3D view takes frames (the map stays
## until then, as the notice shows), so the tap waits for the preparation to end, up to a limit of frames.
## The preparation runs as in the game, in time slices (`world_view.slice_usec`), so the number of frames
## follows the CPU load. The 2D world must not feel them: the engine time stands still and its simulation
## is held, as during `_simulate`, so per-frame work such as one waiting figure setting off per frame does
## not depend on that number. Returns the frames the preparation took. `hold` false is the behaviour of
## format 1 replays, recorded before the hold existed: only the time stands still.
static func view(tree: SceneTree, world, action: int, touch := false, hold := true, extended := false) -> int:
	await button(tree, world, action, touch)
	var frames := 0
	var time := freeze_time()
	var held: Array = hold_simulation(world, extended) if hold else []
	while world.view_mode != null and world.view_mode.preparing and frames < VIEW_FRAMES_LIMIT:
		await tree.process_frame
		frames += 1
	# One way out, whether the preparation ended or reached the frame limit.
	release_simulation(held)
	restore_time(time)
	await idle(tree)
	Support.settle_animations(tree)
	return frames


static func tap(tree: SceneTree, world, point: Vector2, touch := false) -> void:
	pointer(tree, world, point, true, touch)
	pointer(tree, world, point, false, touch)


static func pointer(tree: SceneTree, world, point: Vector2, pressed: bool, touch: bool) -> void:
	var event: InputEvent = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
	event.position = world.get_canvas_transform() * point
	event.pressed = pressed
	if touch: event.index = 0
	else: event.button_index = MOUSE_BUTTON_LEFT
	tree.root.push_input(event, true)


static func motion(tree: SceneTree, world, point: Vector2, touch: bool) -> void:
	var event: InputEvent = InputEventScreenDrag.new() if touch else InputEventMouseMotion.new()
	event.position = world.get_canvas_transform() * point
	if touch: event.index = 0
	tree.root.push_input(event, true)


## A stroke as a finger draws it: press, motion interpolated along the points, release.
## A cancelled stroke (`cancel` = "escape" or "second_finger") stops halfway: the key or the second
## finger ends the drawing, and the first finger lifts where it stands, as a child would leave it.
static func gesture(tree: SceneTree, world, op: Dictionary) -> void:
	var points: Array[Vector2] = []
	for point in op.points: points.append(Vector2(float(point[0]), float(point[1])))
	var touch: bool = op.input == "touch"
	var cancel := str(op.get("cancel", ""))
	var last := points.size() - 1
	if not cancel.is_empty() and points.size() >= 2: last = maxi(1, points.size() / 2)
	pointer(tree, world, points[0], true, touch)
	for i in range(1, last + 1):
		var parts := maxi(1, ceili(points[i - 1].distance_to(points[i]) * float(op.view.zoom) / 24.0))
		for part in range(1, parts + 1):
			motion(tree, world, points[i - 1].lerp(points[i], float(part) / float(parts)), touch)
	if not cancel.is_empty() and points.size() >= 2: cancel_stroke(tree, world, cancel, points[last])
	pointer(tree, world, points[last], false, touch)


## Ends a drawing in progress the way a child does: the Escape key, or a second finger that lands and lifts.
static func cancel_stroke(tree: SceneTree, world, cancel: String, at: Vector2) -> void:
	for pressed in [true, false]:
		if cancel == "second_finger":
			var finger := InputEventScreenTouch.new()
			finger.index = 1
			finger.position = world.get_canvas_transform() * (at + SECOND_FINGER_OFFSET)
			finger.pressed = pressed
			tree.root.push_input(finger, true)
		else:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.physical_keycode = KEY_ESCAPE
			key.pressed = pressed
			tree.root.push_input(key, true)
