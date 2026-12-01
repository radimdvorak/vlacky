extends RefCounted
## A local halo identifies the actual receiving route, even beneath a finger.


static func draw(canvas: CanvasItem, curve: Curve2D, offset: float, unit: float, dark: bool, transform := Transform2D.IDENTITY, valid := true) -> void:
	var length := curve.get_baked_length()
	if length < 1: return
	var points := PackedVector2Array()
	var closed := curve.get_point_position(0).distance_to(curve.get_point_position(curve.point_count - 1)) < 1
	for i in 25:
		var at := offset + (float(i) / 24 - 0.5) * 150 * unit
		at = fposmod(at, length) if closed else clampf(at, 0, length)
		points.append(transform * curve.sample_baked(at))
	var centre := transform * curve.sample_baked(offset)
	var ink := (Color("c5e6a8") if dark else Color("538565")) if valid else Color("d98a65")
	canvas.draw_polyline(points, Color(ink, 0.22), 50 + 8 * unit, true)
	canvas.draw_arc(centre, 27 * unit, 0, TAU, 40, ink, 3 * unit, true)
	var badge := centre + Vector2(0, -53 * unit)
	canvas.draw_circle(badge, 18 * unit, Color("303d3d") if dark else Color("fff6df"))
	# Two touching rings mean join, not a plain geometric crossing.
	for side in [-1, 1]: canvas.draw_arc(badge + Vector2(side * 6 * unit, 0), 8 * unit, 0, TAU, 24, ink, 2 * unit, true)
	if not valid: canvas.draw_line(badge + Vector2(-12, 12) * unit, badge + Vector2(12, -12) * unit, ink, 3 * unit, true)
