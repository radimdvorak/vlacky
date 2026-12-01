extends Node2D
## Přesný náhled odstranění nad kolejemi, s odlišnou značkou chráněné soupravy.

var _strokes: Array = []
var _blocked_points := PackedVector2Array()
var _center := Vector2.ZERO


func show_spans(strokes: Array, blocked_points: PackedVector2Array, center: Vector2) -> void:
	_strokes = strokes
	_blocked_points = blocked_points
	_center = center
	visible = not strokes.is_empty() or not blocked_points.is_empty()
	queue_redraw()


func _draw() -> void:
	for points: PackedVector2Array in _strokes:
		_draw_span(points, Color(0.89, 0.31, 0.23, 0.68))
	if not _blocked_points.is_empty():
		_draw_span(_blocked_points, Color(0.9, 0.65, 0.18, 0.6))
		draw_circle(_center, 18.0, Color("fff3d4"))
		var ink := Color("846834")
		draw_arc(_center + Vector2(0, -4), 6.0, PI, TAU, 16, ink, 3.0, true)
		draw_rect(Rect2(_center + Vector2(-9, -4), Vector2(18, 14)), ink, true)


func _draw_span(points: PackedVector2Array, color: Color) -> void:
	if points.size() < 2:
		return
	draw_polyline(points, color, 44.0, true)
	for point in [points[0], points[-1]]:
		draw_circle(point, 22.0, color)
