extends RefCounted
## The same narrow water and banks for drawn streams and legacy bridge water.
const WATER_WIDTH := 40.0
const BANK_WIDTH := 52.0


static func ribbon(canvas, points: PackedVector2Array, width: float, color: Color) -> void:
	if points.size() < 2: return
	canvas.draw_polyline(points, color, width, true)
	canvas.draw_circle(points[0], width * 0.5, color)
	canvas.draw_circle(points[-1], width * 0.5, color)


static func bank(canvas, points: PackedVector2Array, winter: bool, alpha := 1.0) -> void:
	ribbon(canvas, points, BANK_WIDTH, Color(Color("d1ded5") if winter else Color("b5bd96"), alpha))


## In winter the water is frozen: pale blue ice with a bright sheen and thin cracks.
const ICE := Color("d3e8f1")
const ICE_SHEEN := Color("f2fafd")
const ICE_CRACK := Color("9dbfd0")


## Short bright sheen and a dark crack, so a frozen surface reads as ice.
static func ice_marks(canvas, center: Vector2, direction: Vector2, alpha := 1.0) -> void:
	var side := direction.orthogonal()
	canvas.draw_line(center - direction * 9 + side * 4, center + direction * 12 + side * 4, Color(ICE_SHEEN, alpha), 3, true)
	var crack := PackedVector2Array([center - direction * 6 - side * 6, center - side * 1 + direction * 2, center + direction * 5 - side * 3, center + direction * 11 + side * 2])
	canvas.draw_polyline(crack, Color(ICE_CRACK, alpha * 0.8), 1.5, true)


static func water(canvas, points: PackedVector2Array, winter: bool, alpha := 1.0) -> void:
	ribbon(canvas, points, WATER_WIDTH, Color(ICE if winter else Color("8fbcc5"), alpha))
	var lines := PackedVector2Array()
	var gap := 80.0
	for i in points.size() - 1:
		var distance := points[i].distance_to(points[i + 1])
		if distance < 0.01: continue
		var direction := (points[i + 1] - points[i]) / distance
		while gap <= distance:
			var center := points[i] + direction * gap
			if winter: ice_marks(canvas, center, direction, alpha)
			else:
				lines.append(center - direction * 5)
				lines.append(center + direction * 7)
			gap += 110
		gap -= distance
	if not lines.is_empty(): canvas.draw_multiline(lines, Color(Color("bbd5d7"), alpha * 0.75), 2, true)
