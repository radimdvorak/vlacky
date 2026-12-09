extends Node2D
## Non-interactive brackets above the world; idle scenes do no extra work.
const Probe := preload("res://scripts/cpu_probe.gd")
var world: Node2D
var entries: Array = []
var valid := true
var _signature: Array = []


func _ready() -> void: set_process(false)


func refresh() -> void:
	entries = _targets()
	valid = not world._toolbar.remove_hot()
	if world._dragged_train != null: valid = valid and world._train_drag_valid
	if world._dragged_car != null: valid = valid and not world._car_drag_pose.is_empty()
	if world._feature_preview != null: valid = valid and world._feature_valid
	if world._station_preview != null: valid = valid and world._station_preview_valid
	var signature: Array = [valid, world.get_canvas_transform(), world._evening, world._toolbar.ui_scale(), get_viewport_rect().size]
	for entry in entries: signature.append([entry.node, entry.node.global_transform, entry.bounds])
	if signature != _signature:
		_signature = signature
		Probe.q_count("selection_hint.gd")
		queue_redraw()
	set_process(not entries.is_empty())


func _process(_delta: float) -> void:
	Probe.d_begin("proc:selection_hint.gd")
	refresh()
	Probe.d_end()


func _targets() -> Array:
	if world._cinema or world._toolbar.picker_open(): return []
	var train = world._dragged_train if world._dragged_train != null else world._pressed_train
	if train != null:
		return train.cars.map(func(car): return {"node": car, "bounds": Rect2(-32, -22, 64, 44)})
	var node: Node2D = world._dragged_car if world._dragged_car != null else world._pressed_car
	if node != null: return [{"node": node, "bounds": Rect2(-node.body_half_length() - 4, -18, node.body_half_length() * 2 + 8, 36)}]
	if world._dragged_cargo != null: return [{"node": world._dragged_cargo, "bounds": Rect2(-22, -28, 44, 52)}]
	if world._wagon_drag != null: return [{"node": world._wagon_drag, "bounds": Rect2(-32, -22, 64, 44)}]
	node = world._station_preview if world._station_preview != null else world._pressed_station
	if node != null: return [{"node": node, "bounds": node.bounds_rect().grow(4)}]
	node = world._feature_preview
	if node != null:
		var bounds := Rect2(-42, -42, 84, 84)
		if node.is_house(): bounds = node.HouseArt.bounds(node.kind).grow(4)
		elif node.kind in ["bus_stop", "parking", "fuel", "depot", "bus_terminal", "playground", "garden", "pier"]: bounds = node.BOUNDS.grow(4)
		elif node.kind in ["bridge", "tunnel"]:
			bounds = Rect2(node.spine()[0], Vector2.ZERO)
			for point in node.spine(): bounds = bounds.expand(point)
			bounds = bounds.grow(74 if node.kind == "tunnel" else 32)
		return [{"node": node, "bounds": bounds}]
	if world._vehicle_controls.available():
		node = world._vehicle_controls.target
		if node in world._cars: return [{"node": node, "bounds": Rect2(-node.body_half_length() - 4, -18, node.body_half_length() * 2 + 8, 36)}]
		return node.get_parent().cars.map(func(car): return {"node": car, "bounds": Rect2(-32, -22, 64, 44)})
	return []


func _draw() -> void:
	Probe.d_begin("draw:selection_hint.gd")
	var scale: float = world._toolbar.ui_scale()
	var dim: bool = world._evening
	var ink := Color("c5e6a8") if dim else Color("538565")
	if not valid: ink = Color("f4b28d") if dim else Color("bb7256")
	for entry in entries:
		if not is_instance_valid(entry.node) or not entry.node.is_visible_in_tree(): continue
		var bounds: Rect2 = entry.bounds
		var transform: Transform2D = world.get_canvas_transform() * entry.node.global_transform
		var points := PackedVector2Array([transform * bounds.position, transform * Vector2(bounds.end.x, bounds.position.y), transform * bounds.end, transform * Vector2(bounds.position.x, bounds.end.y)])
		for i in 4:
			var a := points[(i + 3) % 4] - points[i]
			var b := points[(i + 1) % 4] - points[i]
			var corner := PackedVector2Array([points[i] + a.normalized() * minf(9 * scale, a.length() * 0.25), points[i], points[i] + b.normalized() * minf(9 * scale, b.length() * 0.25)])
			draw_polyline(corner, Color(ink, 0.13), 5 * scale, true)
			draw_polyline(corner, Color(ink, 0.8), 1.7 * scale, true)
	Probe.d_end()
