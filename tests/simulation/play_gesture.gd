extends RefCounted
## Real input for the live-play simulation: toolbar taps and viewport pointer or touch events.
## Points are world coordinates; the viewport transform turns them into event positions.
const Support := preload("res://tests/test_support.gd")
const Main := preload("res://scripts/main.gd")
const Action := Main.Toolbar.Action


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


## One engine frame in which the world's tweens do not move with the wall clock: they advance
## only through their custom steps, so a replay reaches the same positions.
static func idle(tree: SceneTree) -> void:
	Engine.time_scale = 0.0
	await tree.process_frame
	Engine.time_scale = 1.0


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
static func gesture(tree: SceneTree, world, op: Dictionary) -> void:
	var points: Array[Vector2] = []
	for point in op.points: points.append(Vector2(float(point[0]), float(point[1])))
	var touch: bool = op.input == "touch"
	pointer(tree, world, points[0], true, touch)
	for i in range(1, points.size()):
		var parts := maxi(1, ceili(points[i - 1].distance_to(points[i]) * float(op.view.zoom) / 24.0))
		for part in range(1, parts + 1):
			motion(tree, world, points[i - 1].lerp(points[i], float(part) / float(parts)), touch)
	pointer(tree, world, points[-1], false, touch)
