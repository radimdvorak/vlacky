extends RefCounted
## Junction signs in the warm, slightly elevated view of the road toys: a short
## post with an upright plate, so the shape reads the same from every road.
const POST := 15.0
const PLATE := 11.0
const SNOW := Color("f7f9f6")
const INK := Color("4a4640")


## A junction that can take a sign while the sign tool is chosen.
static func draw_spot(canvas, at: Vector2) -> void:
	canvas.draw_circle(at, 30.0, Color(1.0, 0.98, 0.9, 0.22))
	canvas.draw_arc(at, 30.0, 0, TAU, 40, Color("fffaf0"), 4.0, true)
	canvas.draw_circle(at, 7.0, Color("ffd76a"))


static func draw_mark(canvas, mark: Dictionary, winter: bool) -> void:
	draw_sign(canvas, mark.position, mark.kind, winter)


## A sign standing at `base`: shadow, post and plate of the given kind.
static func draw_sign(canvas, base: Vector2, kind: String, winter := false, scale := 1.0) -> void:
	var top := base + Vector2(0, -POST * scale)
	canvas.draw_colored_polygon(_ellipse(base + Vector2(2, 1) * scale, Vector2(7, 3) * scale), Color(0, 0, 0, 0.16))
	canvas.draw_line(base, top, Color("7b7667"), 3.0 * scale, true)
	draw_plate(canvas, top + Vector2(0, -PLATE * 0.55 * scale), kind, PLATE * scale, winter)


## The plate alone, centred at `center` with outer radius `radius`.
static func draw_plate(canvas, center: Vector2, kind: String, radius: float, winter := false) -> void:
	match kind:
		"main":
			var outer := _polygon(center, radius * 1.08, 4, 0.0)
			canvas.draw_colored_polygon(_polygon(center, radius * 1.08 + 1.2, 4, 0.0), INK)
			canvas.draw_colored_polygon(outer, Color("fbf8ef"))
			canvas.draw_colored_polygon(_polygon(center, radius * 0.68, 4, 0.0), Color("f2c230"))
			if winter: _snow(canvas, PackedVector2Array([outer[0] + Vector2(-radius * 0.45, radius * 0.45), outer[0], outer[0] + Vector2(radius * 0.45, radius * 0.45)]), radius)
		"yield":
			# Point down; a white face inside a red rim.
			var rim := _polygon(center + Vector2(0, -radius * 0.12), radius * 1.12, 3, PI)
			canvas.draw_colored_polygon(_polygon(center + Vector2(0, -radius * 0.12), radius * 1.12 + 1.4, 3, PI), INK)
			canvas.draw_colored_polygon(rim, Color("d2473a"))
			canvas.draw_colored_polygon(_polygon(center + Vector2(0, -radius * 0.12), radius * 0.62, 3, PI), Color("fbf8ef"))
			if winter: _snow(canvas, PackedVector2Array([rim[1], rim[2]]), radius)
		"stop":
			# A real stop sign is larger than the others: room for the word.
			var big := radius * 1.15
			var face := _polygon(center, big, 8, PI / 8.0)
			canvas.draw_colored_polygon(_polygon(center, big + 1.2, 8, PI / 8.0), INK)
			canvas.draw_colored_polygon(face, Color("fbf8ef"))
			canvas.draw_colored_polygon(_polygon(center, big * 0.86, 8, PI / 8.0), Color("cf3b31"))
			var stroke := maxf(0.9, big * 0.085)
			for line in stop_word(big):
				var placed := PackedVector2Array()
				for point in line: placed.append(center + point)
				canvas.draw_polyline(placed, Color("fbf8ef"), stroke, true)
			if winter: _snow(canvas, PackedVector2Array([face[7], face[0]]), big)


## The word STOP as simple strokes around the plate centre (y down), shared by
## the 2D picture and the 3D plate, so it stays sharp at every zoom.
static func stop_word(radius: float) -> Array[PackedVector2Array]:
	const LETTERS := {
		"S": [[Vector2(1, 0.16), Vector2(0.8, 0), Vector2(0.2, 0), Vector2(0, 0.2), Vector2(0.15, 0.45), Vector2(0.85, 0.55), Vector2(1, 0.8), Vector2(0.8, 1), Vector2(0.2, 1), Vector2(0, 0.84)]],
		"T": [[Vector2(0, 0), Vector2(1, 0)], [Vector2(0.5, 0), Vector2(0.5, 1)]],
		"O": [[Vector2(0.25, 0), Vector2(0.75, 0), Vector2(1, 0.25), Vector2(1, 0.75), Vector2(0.75, 1), Vector2(0.25, 1), Vector2(0, 0.75), Vector2(0, 0.25), Vector2(0.25, 0)]],
		"P": [[Vector2(0, 1), Vector2(0, 0), Vector2(0.75, 0), Vector2(1, 0.2), Vector2(1, 0.38), Vector2(0.75, 0.56), Vector2(0, 0.56)]]}
	var height := radius * 0.42
	var width := radius * 0.27
	var gap := radius * 0.1
	var left := -(4.0 * width + 3.0 * gap) * 0.5
	var result: Array[PackedVector2Array] = []
	var index := 0
	for letter in ["S", "T", "O", "P"]:
		for line in LETTERS[letter]:
			var points := PackedVector2Array()
			for point in line: points.append(Vector2(left + index * (width + gap) + point.x * width, -height * 0.5 + point.y * height))
			result.append(points)
		index += 1
	return result


static func _polygon(center: Vector2, radius: float, sides: int, start: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	# Godot's y axis points down: angle -PI/2 is the top of the plate.
	for i in sides: points.append(center + Vector2.from_angle(start - PI * 0.5 + TAU * i / sides) * radius)
	return points


static func _ellipse(center: Vector2, radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 12: points.append(center + Vector2(cos(TAU * i / 12.0) * radii.x, sin(TAU * i / 12.0) * radii.y))
	return points


## A snow cap along the upper edge of a plate.
static func _snow(canvas, edge: PackedVector2Array, radius: float) -> void:
	var lifted := PackedVector2Array()
	for point in edge: lifted.append(point + Vector2(0, -radius * 0.08))
	canvas.draw_polyline(lifted, SNOW, maxf(2.0, radius * 0.32), true)
