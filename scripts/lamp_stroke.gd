extends RefCounted
## A row of lamps dragged along a road, track or footpath. With the grid on, the row starts on
## a grid multiple along its route. Pressed away from every route, a grid row runs over the world grid.
const Lamp := preload("res://scripts/lamp.gd")
var world: Node2D
var route: Dictionary = {}
var side := 1.0
var nodes: Array = []
var grid := false
## The grid mode the stroke was pressed in: 1 right angles, 2 with 45° diagonals.
var grid_mode := 0
var magnet := false
## Offset of the first lamp along `route`; snapped to the grid when the grid is on.
var start := 0.0
## Grid row without a route: the grid point of its first lamp.
var row := false
var start_point := Vector2.ZERO
## Snap marker of the last lamp while the magnet is on; empty otherwise.
var marker: Dictionary = {}

func _init(owner: Node2D, point: Vector2, first: Node2D, grid_on = 0, magnet_on := false) -> void:
	world = owner
	grid_mode = int(grid_on)
	grid = grid_mode > 0
	magnet = magnet_on
	route = Lamp.snap_route(world, point, magnet)
	if route.is_empty():
		if not grid: return
		row = true
		start_point = world._grid_point(point)
	else:
		side = route.side
		start = _grid_offset(route.offset) if grid else route.offset
	nodes.append(first)

## Whether the stroke places lamps along a route or over the grid.
func active() -> bool:
	return row or not route.is_empty()

## The nearest multiple of the grid step along the route, kept inside its length.
func _grid_offset(offset: float) -> float:
	var step: float = world.grid_step
	var snapped := roundf(offset / step) * step
	var length := Lamp.route_length(world, route)
	if snapped > length: snapped = floorf(length / step) * step
	return snapped

func update(point: Vector2) -> void:
	marker = {}
	if row: _update_row(point)
	else: _update_route(point)

func _update_route(point: Vector2) -> void:
	var step := _step()
	var end := Lamp.route_closest(world, route, point)
	var direction := 1.0 if end >= start else -1.0
	_fit_count(clampi(floori(absf(end - start) / step) + 1, 1, Lamp.MAX_COUNT))
	world._feature_valid = false
	for i in nodes.size():
		var at: Transform2D = Lamp.route_at(world, route, start + i * step * direction)
		var outward := Vector2(-at.x.y, at.x.x) * side
		var lamp: Node2D = nodes[i]
		lamp.position = at.origin + outward * route.margin
		lamp.rotation = (-outward).angle()
		_check(i, lamp)
		if magnet and i == nodes.size() - 1:
			marker = Lamp.marker_for(route.kind, at.origin, at.x, outward, lamp.position)

## Lamps follow the grid along one axis: the longer direction of the finger wins. With 45° diagonals the row may also run along
## a diagonal, one cell in each axis per lamp, and its lamps then turn square to the row.
func _update_row(point: Vector2) -> void:
	var step: float = world.grid_step
	var delta: Vector2 = world._grid_point(point) - start_point
	var axis := Vector2.RIGHT if absf(delta.x) >= absf(delta.y) else Vector2.DOWN
	var along := delta.dot(axis)
	var count := roundi(absf(along) / step) + 1
	var turn := 0.0
	var direction := axis * step * (1.0 if along >= 0.0 else -1.0)
	if grid_mode == 2:
		var across := absf(delta.x)
		var down := absf(delta.y)
		# The finger's own direction decides, not the rounded grid node: it must be clearly diagonal to start a diagonal row.
		var aim: Vector2 = point - start_point
		var diagonal: bool = absf(aim.x) > 0.0 and absf(aim.y) > 0.0 and minf(absf(aim.x), absf(aim.y)) / maxf(absf(aim.x), absf(aim.y)) > 0.55 and minf(across, down) > 0.0
		if diagonal:
			var cells := mini(roundi(across / step), roundi(down / step))
			var unit := Vector2(signf(delta.x), signf(delta.y))
			count = cells + 1
			direction = unit * step
			turn = unit.rotated(PI * 0.5).angle()
	_fit_count(clampi(count, 1, Lamp.MAX_COUNT))
	world._feature_valid = false
	for i in nodes.size():
		var lamp: Node2D = nodes[i]
		lamp.position = start_point + direction * i
		lamp.rotation = turn
		_check(i, lamp)

func _step() -> float:
	return world.grid_step if grid else Lamp.SPACING

func _fit_count(count: int) -> void:
	count = mini(count, maxi(1, Lamp.MAX_COUNT - world._features.filter(func(f): return f.kind == "lamp").size()))
	while nodes.size() < count:
		var lamp := Lamp.new()
		lamp.world = world
		lamp.preview = true
		world.add_child(lamp)
		nodes.append(lamp)
	while nodes.size() > count: nodes.pop_back().queue_free()

func _check(index: int, lamp: Node2D) -> void:
	var valid: bool = lamp.can_place()
	for previous in nodes.slice(0, index):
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
	marker = {}
	world._feature_preview = null
	world._commit_object_action(world.ObstacleEdit.GEOMETRY)
	world._landscape.invalidate_clearance()
	world._return_to_hand()
	if is_instance_valid(last): world._house_rotation.select_house(last)

func cancel() -> void:
	for node in nodes.slice(1): node.queue_free()
	nodes.clear()
	marker = {}
