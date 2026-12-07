extends Control
const Icons := preload("res://scripts/ui/icons.gd")
## Drop target for removing a carried object, like the remove spot on a phone
## home screen. Appears only while an object is being carried.
const RADIUS := 38.0

var ui_scale := 1.0
var dark := false
var active := false     # an object is being carried
var hot := false        # the carried object hovers over the target
var _shown := 0.0
var _grow := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_shown = move_toward(_shown, 1.0 if active else 0.0, delta * 6.0)
	_grow = move_toward(_grow, 1.0 if hot and active else 0.0, delta * 8.0)
	visible = _shown > 0.0
	if visible: queue_redraw()


func center() -> Vector2:
	return size * 0.5


## Generous hit area so a child can drop objects without precise aiming.
func contains_point(screen_pos: Vector2) -> bool:
	return active and get_global_rect().get_center().distance_to(screen_pos) <= RADIUS * 1.6 * ui_scale


func _draw() -> void:
	var appear := _shown * _shown * (3.0 - 2.0 * _shown)
	var radius := RADIUS * ui_scale * (0.6 + 0.4 * appear) * (1.0 + 0.18 * _grow)
	var at := center() + Vector2(0, -16.0 * ui_scale * (1.0 - appear))
	var fill := (Color("303d3d") if dark else Color("f2e8ce")).lerp(Color("e25b43"), _grow)
	var ink := (Color("dce5d2") if dark else Color("536447")).lerp(Color.WHITE, _grow)
	draw_circle(at + Vector2(2, 4) * ui_scale, radius, Color(0, 0, 0, 0.16 * appear))
	draw_circle(at, radius, Color(fill, appear))
	draw_arc(at, radius, 0.0, TAU, 40, Color(ink, 0.35 * appear), 2.0 * ui_scale, true)
	var side := radius * 1.25
	var icon_rect := Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	if _grow < 0.001:
		Icons.draw_icon(self, Icons.TRASH, icon_rect, Color(ink, appear))
	else:
		Icons.draw_icon(self, Icons.TRASH_BODY, icon_rect, Color(ink, appear))
		# Lift the original Tabler lid around its left edge as the target turns red.
		var hinge := at + Vector2(-8, -5) * side / 24.0
		draw_set_transform(hinge, -0.42 * _grow)
		Icons.draw_icon(self, Icons.TRASH_LID, Rect2(icon_rect.position - hinge, icon_rect.size), Color(ink, appear))
