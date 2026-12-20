extends Node2D
## Screen-sized contextual follow control; tapping the toy never moves the view.
const Icons := preload("res://scripts/ui/icons.gd")
const Train := preload("res://scripts/train.gd")
const SELECTION_SECONDS := 5.0
var world: Node2D
var target: Node2D
var held: Node2D
var progress := 0.0
var _remaining := 0.0
var _signature: Array = []


func _ready() -> void: set_process(false)


func select_vehicle(value: Node2D) -> void:
	target = value
	renew()
	set_process(true)
	queue_redraw()


func renew() -> void:
	_remaining = SELECTION_SECONDS


func show_hold(value: Node2D, fraction: float) -> void:
	held = value
	progress = clampf(fraction, 0, 1)
	set_process(true)
	queue_redraw()


func end_hold() -> void:
	held = null
	progress = 0
	set_process(is_instance_valid(target))
	queue_redraw()


func clear() -> void:
	target = null
	_remaining = 0
	end_hold()


func available() -> bool:
	if _remaining <= 0 or not is_instance_valid(target) or not target.is_visible_in_tree(): return false
	if target not in world._cars and target.get_parent() not in world._trains: return false
	if target in world._cars and target.road < 0: return false
	return world._tool == world.Toolbar.Action.HAND and not world._cinema and not world._toolbar.picker_open()


func button_rect() -> Rect2:
	if not available(): return Rect2()
	var scale: float = world._toolbar.ui_scale()
	var side := 48 * scale
	var hand: Rect2 = world._toolbar.action_rect(world.Toolbar.Action.HAND)
	var point := Vector2(hand.get_center().x, world._toolbar.panel_rect().position.y - 8 * scale - side * 0.5)
	var bounds := Rect2(Vector2.ONE * 8 * scale, get_viewport_rect().size - Vector2.ONE * 16 * scale)
	point = point.clamp(bounds.position + Vector2.ONE * side * 0.5, bounds.end - Vector2.ONE * side * 0.5)
	var rect := Rect2(point - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	return rect if _rect_clear(rect, scale) else Rect2()


## Slower (-1) and faster (+1) buttons: the eye, then slower, then faster, to its right.
func speed_rect(direction: int) -> Rect2:
	return _slot_rect(1 if direction < 0 else 2)


## The switch for driving by itself, last in the row; only trains have it.
func auto_rect() -> Rect2:
	if world.vehicle_auto_state(speed_vehicle_id()) < 0: return Rect2()
	return _slot_rect(3)


func _slot_rect(slot: int) -> Rect2:
	var rect := button_rect()
	if not rect.has_area(): return Rect2()
	var scale: float = world._toolbar.ui_scale()
	rect.position.x += slot * (rect.size.x + 8 * scale)
	var bounds := Rect2(Vector2.ONE * 8 * scale, get_viewport_rect().size - Vector2.ONE * 16 * scale)
	if not bounds.encloses(rect): return Rect2()
	return rect if _rect_clear(rect, scale) else Rect2()


func _rect_clear(rect: Rect2, scale: float) -> bool:
	return not world._toolbar.avoid_rects().any(func(area: Rect2) -> bool: return rect.intersects(area.grow(4 * scale)))


## "follow", "slower", "faster" or "" for what lies under the point.
func action_at(point: Vector2) -> String:
	if button_rect().has_point(point): return "follow"
	if speed_rect(-1).has_point(point): return "slower"
	if speed_rect(1).has_point(point): return "faster"
	if auto_rect().has_point(point): return "auto"
	return ""


## The vehicle whose pace the buttons change: the engine of a train or the road vehicle.
func speed_vehicle_id() -> int:
	if not is_instance_valid(target): return 0
	return target.get_instance_id()


func hit_test(point: Vector2) -> bool:
	return not action_at(point).is_empty()


func _process(delta: float) -> void:
	if is_instance_valid(target):
		# Touching the eye keeps its target alive until the finger is released.
		if world._follow_press: renew()
		else: _remaining = maxf(0, _remaining - delta)
		if _remaining <= 0:
			# Expiring this UI selection must not interrupt an already followed ride.
			clear()
	if not is_instance_valid(target) and not is_instance_valid(held):
		clear()
		return
	var signature := [button_rect(), speed_rect(-1), speed_rect(1), auto_rect(), world.vehicle_auto_state(speed_vehicle_id()), world.vehicle_speed_level(speed_vehicle_id()), held.global_position if is_instance_valid(held) else Vector2.ZERO, world.get_canvas_transform(), get_viewport_rect().size, world._appearance.dark, world._follow == target]
	if signature != _signature:
		_signature = signature
		queue_redraw()


func _draw() -> void:
	var scale: float = world._toolbar.ui_scale()
	var dark: bool = world._appearance.dark
	var ink := Color("c5e6a8") if dark else Color("538565")
	if is_instance_valid(held) and progress > 0.05:
		var at: Vector2 = world.get_canvas_transform() * held.global_position
		draw_arc(at, 34 * scale, 0, TAU, 40, Color(ink, 0.2), 4 * scale, true)
		draw_arc(at, 34 * scale, -PI * 0.5, -PI * 0.5 + maxf(0.01, progress * TAU), 40, ink, 4 * scale, true)
	var rect := button_rect()
	if not rect.has_area(): return
	_plate(rect, Icons.FOLLOW, ink, dark, scale, 3 if world._follow == target else 1)
	var level: int = world.vehicle_speed_level(speed_vehicle_id())
	for direction in [-1, 1]:
		var side := speed_rect(direction)
		if not side.has_area(): continue
		# A button at the end of its range fades, the middle pace shows no mark.
		var at_end: bool = level >= 0 and ((direction < 0 and level == 0) or (direction > 0 and level == Train.SPEED_STEPS.size() - 1))
		_plate(side, Icons.SLOWER if direction < 0 else Icons.FASTER, Color(ink, 0.45 if at_end else 1.0), dark, scale, 1)
		if level >= 0 and level != 2 and (level < 2) == (direction < 0):
			draw_circle(side.position + Vector2(side.size.x - 7 * scale, 7 * scale), 4 * scale, ink)


	var auto := auto_rect()
	if auto.has_area():
		# Thick border while the train drives by itself.
		_plate(auto, Icons.AUTO_DRIVE, ink, dark, scale, 3 if world.vehicle_auto_state(speed_vehicle_id()) == 1 else 1)


func _plate(rect: Rect2, icon: String, ink: Color, dark: bool, scale: float, border: int) -> void:
	var plate := StyleBoxFlat.new()
	plate.set_corner_radius_all(roundi(24 * scale))
	plate.bg_color = Color("303d3d") if dark else Color("fff6df")
	plate.set_border_width_all(roundi(border * scale))
	plate.border_color = ink
	draw_style_box(plate, rect)
	# Variant B storybook pair, consistent with the 3D HUD buttons;
	# the ink alpha carries the at-the-limit fade.
	match icon:
		Icons.SLOWER: Icons.draw_turtle_icon(self, rect.get_center(), rect.size.x * 0.34, ink, dark, ink.a)
		Icons.FASTER: Icons.draw_hare_icon(self, rect.get_center(), rect.size.x * 0.34, ink, dark, ink.a)
		Icons.AUTO_DRIVE: Icons.draw_auto_loop_icon(self, rect.get_center(), rect.size.x * 0.34, ink, border >= 3, dark, ink.a)
		_: Icons.draw_icon(self, icon, rect.grow(-10 * scale), ink)
