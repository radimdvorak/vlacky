extends RefCounted
## Shared portraits for passengers in the world and in the character picker.

const KINDS := ["", "person", "cat", "dog", "turtle", "deer", "rabbit"]


## `christmas` puts a red cap with a white pom-pom on a person (animals stay as they are).
static func draw_character(canvas, kind: String, tint: Color, christmas := false) -> void:
	canvas.draw_circle(Vector2(2, 8), 14, Color(0, 0, 0, 0.14))
	match kind:
		"rabbit":
			var coat := Color("eee0c5")
			canvas.draw_circle(Vector2(12, 9), 5, Color("faf1df"))
			_ellipse(canvas, Vector2(0, 8), Vector2(13, 11), coat)
			for x in [-7, 7]:
				_ellipse(canvas, Vector2(x, -19), Vector2(4, 13), coat)
				_ellipse(canvas, Vector2(x, -20), Vector2(1.8, 9), Color("d5aaa1"))
				_ellipse(canvas, Vector2(x, 17), Vector2(6, 3), Color("faf1df"))
			canvas.draw_circle(Vector2(0, -4), 11, coat)
			_eyes(canvas, -6, 4)
			canvas.draw_circle(Vector2(0, -1), 2, Color("bf8e88"))
		"person":
			_box(canvas, Rect2(-12, -1, 24, 21), tint, 9)
			canvas.draw_circle(Vector2(0, -9), 11, Color("f2ca99"))
			canvas.draw_arc(Vector2(0, -10), 10, PI, TAU, 16, Color("80573c"), 5, true)
			_eyes(canvas, -9, 4)
			canvas.draw_arc(Vector2(0, -7), 3, 0, PI, 10, Color("a16c54"), 1.2, true)
			if christmas: _santa_cap(canvas)
		"cat":
			var coat := Color("c89462")
			canvas.draw_arc(Vector2(11, 7), 9, -PI * 0.7, PI * 0.65, 20, coat, 5, true)
			_box(canvas, Rect2(-10, 0, 21, 18), coat, 8)
			for x in [-6, 6]: canvas.draw_circle(Vector2(x, 17), 4, Color("ead0a1"))
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-12, -9), Vector2(-11, -23), Vector2(-1, -15)]), coat)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(12, -9), Vector2(11, -23), Vector2(1, -15)]), coat)
			canvas.draw_circle(Vector2(0, -6), 12, coat)
			for side in [-1, 1]:
				canvas.draw_colored_polygon(PackedVector2Array([Vector2(7 * side, -14), Vector2(10 * side, -20), Vector2(11 * side, -12)]), Color("dba9a0"))
				for y in [-3, 1]: canvas.draw_line(Vector2(6 * side, -3), Vector2(17 * side, y), Color("80634c"), 1, true)
			canvas.draw_circle(Vector2(0, -2), 5, Color("f1dfb9"))
			_eyes(canvas, -8, 4)
			canvas.draw_circle(Vector2(0, -4), 1.7, Color("a36e67"))
		"dog":
			var coat := Color("d4b184")
			canvas.draw_polyline(PackedVector2Array([Vector2(9, 9), Vector2(17, 5), Vector2(19, -1)]), coat, 5, true)
			_box(canvas, Rect2(-11, 0, 22, 18), coat, 8)
			for x in [-6, 6]: canvas.draw_circle(Vector2(x, 17), 4, Color("efd5aa"))
			canvas.draw_circle(Vector2(0, -7), 12, coat)
			for x in [-17, 9]: _box(canvas, Rect2(x, -17, 8, 19), Color("8e6b51"), 5)
			canvas.draw_circle(Vector2(0, -1), 7, Color("f1dfbf"))
			_eyes(canvas, -9, 4)
			canvas.draw_circle(Vector2(0, -4), 2.8, Color("56483e"))
			canvas.draw_arc(Vector2(0, 0), 3, 0, PI, 10, Color("967059"), 1.2, true)
		"turtle":
			for x in [-12, 12]:
				for y in [-6, 12]: canvas.draw_circle(Vector2(x, y), 4, Color("9cbf75"))
			canvas.draw_circle(Vector2(0, -15), 7, Color("b4d28c"))
			canvas.draw_circle(Vector2(0, 3), 14, Color("527b51"))
			canvas.draw_circle(Vector2(0, 3), 12, Color("80a967"))
			var shell := PackedVector2Array()
			for i in 7: shell.append(Vector2(0, 3) + Vector2.from_angle(i * TAU / 6) * 6)
			canvas.draw_polyline(shell, Color("527b51"), 1.8, true)
			for i in 6: canvas.draw_line(shell[i], Vector2(0, 3) + Vector2.from_angle(i * TAU / 6) * 11, Color("527b51"), 1.5, true)
			for x in [-2.5, 2.5]: canvas.draw_circle(Vector2(x, -17), 1.1, Color("4d423b"))
		"deer":
			var coat := Color("ba8b61")
			for x in [-8, 7]:
				canvas.draw_line(Vector2(x, 8), Vector2(x, 20), coat, 3.5, true)
				canvas.draw_circle(Vector2(x, 20), 2.4, Color("795f4d"))
			_ellipse(canvas, Vector2(0, 8), Vector2(14, 9), coat)
			canvas.draw_circle(Vector2(-13, 4), 4, Color("eed9b9"))
			canvas.draw_line(Vector2(7, 6), Vector2(7, -7), coat, 10, true)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(0, -10), Vector2(-8, -22), Vector2(-1, -24), Vector2(6, -10)]), coat)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(10, -10), Vector2(15, -25), Vector2(21, -22), Vector2(16, -8)]), coat)
			canvas.draw_line(Vector2(0, -15), Vector2(-3, -20), Color("d9b0a1"), 3, true)
			canvas.draw_line(Vector2(15, -15), Vector2(17, -21), Color("d9b0a1"), 3, true)
			canvas.draw_circle(Vector2(7, -7), 9, coat)
			_ellipse(canvas, Vector2(13, -2), Vector2(7, 5), Color("ead2ae"))
			canvas.draw_circle(Vector2(9, -10), 1.5, Color("4d423b"))
			canvas.draw_circle(Vector2(18, -3), 2, Color("604b3e"))
			for spot in [Vector2(-6, 6), Vector2(0, 4), Vector2(2, 10)]: canvas.draw_circle(spot, 2, Color("f3ddbb"))


## A red cap over the head (its dome covers the hair and stops above the eyes), with a
## white brim and a white pom-pom on top.
static func _santa_cap(canvas) -> void:
	var dome := PackedVector2Array()
	for i in 13: dome.append(Vector2(0, -10) + Vector2.from_angle(PI + i * PI / 12.0) * 11.8)
	canvas.draw_colored_polygon(dome, Color("c8322b"))
	_box(canvas, Rect2(-12.6, -14, 25.2, 3.4), Color("f7f3ee"), 2)
	canvas.draw_circle(Vector2(0, -22.5), 3.4, Color("ffffff"))


static func _eyes(canvas, y: float, spacing: float) -> void:
	for side in [-1, 1]: canvas.draw_circle(Vector2(spacing * side, y), 1.4, Color("4d423b"))


static func _box(canvas, rect: Rect2, color: Color, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	canvas.draw_style_box(style, rect)


static func _ellipse(canvas, center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 24: points.append(center + Vector2.from_angle(i * TAU / 24) * radius)
	canvas.draw_colored_polygon(points, color)
