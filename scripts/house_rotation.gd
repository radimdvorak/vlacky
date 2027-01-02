extends Node2D
## A screen-sized handle: tap for an eighth turn, or drag for any angle.
const HouseArt := preload("res://scripts/house_art.gd")
const BuildingAids := preload("res://scripts/building_aids.gd")
const Icons := preload("res://scripts/ui/icons.gd")
const SELECTION_SECONDS := 5.0
var world: Node2D
var house: Node2D
var rotating := false
var _before := 0.0
var _grab_angle := 0.0
var _origin := Vector2.ZERO
var _pointer := Vector2.ZERO
var _travel := 0.0
var _last_view: Array = []
var _remaining := 0.0
## The selected object's own entrance footpaths, captured when a turn starts:
## ownership is looked up from the door, which this handle rotates live, so
## the lookup must happen before the first move or the path is lost.
var _entrance_skip: Dictionary = {}


func _ready() -> void: set_process(false)


func select_house(value: Node2D) -> void:
	house = value
	_remaining = SELECTION_SECONDS
	set_process(true)
	queue_redraw()


func clear_selection() -> void:
	cancel()
	house = null
	_remaining = 0
	set_process(false)
	queue_redraw()


func available() -> bool:
	return is_instance_valid(house) and house in world._features and house.is_visible_in_tree() and world._tool in [world.Toolbar.Action.TRACK, world.Toolbar.Action.HAND] and world._feature_preview == null


func corners() -> PackedVector2Array:
	var box: Rect2 = house.art_bounds().grow(6)
	return PackedVector2Array([house.to_global(box.position), house.to_global(Vector2(box.end.x, box.position.y)), house.to_global(box.end), house.to_global(Vector2(box.position.x, box.end.y)), house.to_global(box.position)])


func _unit() -> float:
	# Canvas Items can shrink the world independently of touch-sized controls.
	return world._screen_radius(world._toolbar.ui_scale())


func handle_position() -> Vector2:
	if rotating: return _pointer
	var top := INF
	for point in corners(): top = minf(top, point.y)
	var view: Transform2D = world.get_canvas_transform()
	var point: Vector2 = view * Vector2(house.position.x, top - 28 * _unit())
	var size: Vector2 = get_viewport_rect().size
	var margin: float = 26 * world._toolbar.ui_scale()
	point.x = clampf(point.x, margin, size.x - margin)
	point.y = clampf(point.y, margin, world._toolbar.panel_rect().position.y - margin)
	for rect in world._toolbar.top_button_rects():
		if rect.grow(margin).has_point(point): point.y = rect.end.y + margin
	return view.affine_inverse() * point


func hit_test(point: Vector2) -> bool:
	return available() and point.distance_to(handle_position()) <= 24 * _unit()


## Entrance footpaths captured at turn start, for the object's placement
## checks while it turns (empty outside a turn).
func entrance_skip_paths() -> Dictionary: return _entrance_skip


func begin(point: Vector2) -> void:
	rotating = true
	_remaining = SELECTION_SECONDS
	_before = house.rotation
	_entrance_skip = BuildingAids.own_entrance_paths(world, house) if house != null else {}
	_grab_angle = (point - house.position).angle()
	_origin = point
	_pointer = point
	_travel = 0
	queue_redraw()


func move(point: Vector2) -> void:
	_pointer = point
	_travel = maxf(_travel, point.distance_to(_origin) / _unit())
	if _travel > 6 and point.distance_to(house.position) > 16 * _unit():
		house.rotation = _before + angle_difference(_grab_angle, (point - house.position).angle())
	house.modulate = Color(1, 0.5, 0.4, 0.5) if _blocked() else Color.WHITE
	if house.kind in ["playground", "garden"]: house.refresh()
	queue_redraw()


func finish(point: Vector2) -> void:
	move(point)
	if _travel <= 6: house.rotation = _before + PI / 4.0
	house.rotation = wrapf(house.rotation, -PI, PI)
	if _blocked(): house.rotation = _before
	house.modulate = Color.WHITE
	if house.kind in ["playground", "garden"]: house.refresh()
	rotating = false
	_remaining = SELECTION_SECONDS
	world._landscape.invalidate_clearance()
	world._commit_object_action(world.ObstacleEdit.GEOMETRY)
	# Figures walking to the turned object keep stale world points; send them anew.
	if world._walks != null and absf(angle_difference(house.rotation, _before)) > 0.001:
		world._walks.reroute_feature(house)
	_entrance_skip = {}
	queue_redraw()


func cancel() -> void:
	if rotating and is_instance_valid(house):
		house.rotation = _before
		house.modulate = Color.WHITE
		if house.kind in ["playground", "garden"]: house.refresh()
	rotating = false
	_entrance_skip = {}
	queue_redraw()


func _blocked() -> bool:
	if house.kind in ["rocks", "playground", "lamp", "garden", "snowman", "observatory"]: return not house.can_place()
	return world._streams.footprint_wet(house, house.placement_footprint()) or world._roads.footprint_blocked(house, house.placement_footprint())


func _process(delta: float) -> void:
	if rotating: _remaining = SELECTION_SECONDS
	else: _remaining = maxf(0, _remaining - delta)
	if _remaining <= 0:
		clear_selection()
		return
	var shown := available()
	var view := [shown, house.global_transform if shown else Transform2D.IDENTITY, world.get_canvas_transform(), get_viewport_rect().size, world._appearance.dark]
	if view != _last_view:
		_last_view = view
		queue_redraw()


func _draw() -> void:
	if not available(): return
	draw_set_transform_matrix(world.get_canvas_transform())
	var unit := _unit()
	var center := handle_position()
	var ink := Color("e1e4c4") if world._appearance.dark else Color("506547")
	draw_polyline(corners(), Color(ink, 0.5), unit, true)
	draw_line(house.position, center, Color(ink, 0.5), 1.5 * unit, true)
	draw_circle(center, 24 * unit, Color("354737") if world._appearance.dark else Color("fff6df"))
	draw_arc(center, 24 * unit, 0, TAU, 48, ink, 1.5 * unit, true)
	Icons.draw_icon(self, Icons.RESET, Rect2(center - Vector2.ONE * 13 * unit, Vector2.ONE * 26 * unit), ink)
