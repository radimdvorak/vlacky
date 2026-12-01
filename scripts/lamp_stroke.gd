extends RefCounted
const Lamp := preload("res://scripts/lamp.gd")
var world
var route: Dictionary
var side := 1.0
var nodes: Array = []

func _init(owner, point: Vector2, first: Node2D) -> void:
	world = owner
	route = Lamp.nearest_route(world, point)
	if route.is_empty(): return
	var at: Transform2D = route.curve.sample_baked_with_rotation(route.offset)
	side = -1.0 if Vector2(-at.x.y, at.x.x).dot(point - at.origin) < -2.0 else 1.0
	nodes.append(first)

func update(point: Vector2) -> void:
	var end: float = route.curve.get_closest_offset(point)
	var direction := 1.0 if end >= route.offset else -1.0
	var count := clampi(floori(absf(end - route.offset) / Lamp.SPACING) + 1, 1, Lamp.MAX_COUNT)
	count = mini(count, maxi(1, Lamp.MAX_COUNT - world._features.filter(func(f): return f.kind == "lamp").size()))
	while nodes.size() < count:
		var lamp := Lamp.new()
		lamp.world = world
		lamp.preview = true
		world.add_child(lamp)
		nodes.append(lamp)
	while nodes.size() > count: nodes.pop_back().queue_free()
	world._feature_valid = false
	for i in nodes.size():
		var at: Transform2D = route.curve.sample_baked_with_rotation(route.offset + i * Lamp.SPACING * direction)
		var outward := Vector2(-at.x.y, at.x.x) * side
		var lamp: Node2D = nodes[i]
		lamp.position = at.origin + outward * route.margin
		lamp.rotation = (-outward).angle()
		var valid: bool = lamp.can_place()
		for previous in nodes.slice(0, i):
			if previous.position.distance_to(lamp.position) < 30: valid = false
		lamp.set_meta("place_valid", valid)
		lamp.modulate = Color(1, 1, 1, 0.65) if valid else Color(1, 0.4, 0.3, 0.5)
		lamp.refresh()
		world._feature_valid = world._feature_valid or valid

func commit() -> void:
	var last
	for lamp in nodes:
		if not lamp.get_meta("place_valid", false): lamp.queue_free(); continue
		lamp.preview = false
		lamp.modulate = Color.WHITE
		world._features.append(lamp)
		last = lamp
	nodes.clear()
	world._feature_preview = null
	world._commit_object_action()
	world._landscape.invalidate_clearance()
	world._return_to_hand()
	if is_instance_valid(last): world._house_rotation.select_house(last)

func cancel() -> void:
	for node in nodes.slice(1): node.queue_free()
	nodes.clear()
