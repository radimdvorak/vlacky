extends RefCounted
const RoadKind := preload("res://scripts/road_kind.gd")
## Elevated top view, shared by the toy and its menu miniature; front is +X.
const BODY_BOUNDS := Rect2(-16, -9, 32, 19)
## Road vehicles and train cars whose 2D drawing was skipped while the map was hidden;
## the view calls `redraw_after_cull` on them when the map is shown again.
const CULLED_DRAWS := "vehicle_culled_draws"
## Benchmark A/B and test counters for the drawing of the vehicles on the map.
static var skip_culled_draws := true
static var skipped_draws := 0
static var drawn := 0


static func box(canvas, rect: Rect2, color: Color, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	canvas.draw_style_box(style, rect)


## One tyre seen from above. A steered front one turns about its own middle under
## the body (positive to the right, like the vehicle's rotation); it is drawn a bit
## larger, so its toe and heel show beside the body.
static func tyre(canvas, rect: Rect2, color: Color, radius: int, steer := 0.0) -> void:
	if steer == 0.0:
		box(canvas, rect, color, radius)
		return
	var size := rect.size + TURNED_TYRE
	canvas.draw_set_transform(rect.get_center() + Vector2(0, signf(rect.get_center().y)), steer)
	box(canvas, Rect2(-size * 0.5, size), color, radius)
	canvas.draw_set_transform(Vector2.ZERO)


const TURNED_TYRE := Vector2(2.5, 1.0)


static func draw_car(canvas, color: Color, braking := false, lights := false, beams := true, steer := 0.0) -> void:
	box(canvas, Rect2(-15, -5, 33, 17), Color(0, 0, 0, 0.15), 6)
	for x in [-10, 10]:
		for y in [-9, 7]: tyre(canvas, Rect2(x - 3, y, 6, 3), Color("4e5351"), 1, steer if x > 0 else 0.0)
	box(canvas, Rect2(-16, -8, 32, 16), color.darkened(0.15), 5)
	box(canvas, Rect2(-15, -9, 31, 14), color.lightened(0.12), 5)
	box(canvas, Rect2(-8, -7, 18, 11), Color("48676d"), 3)
	box(canvas, Rect2(-5, -7, 11, 11), color.lightened(0.32), 3)
	canvas.draw_line(Vector2(9, -5), Vector2(9, 1), Color("b5d6d6"), 2, true)
	canvas.draw_line(Vector2(-8, -5), Vector2(-8, 1), Color("9fbec2"), 1.5, true)
	canvas.draw_line(Vector2(-13, -6), Vector2(-10, -6), color.lightened(0.48), 1.5, true)
	for y in [-5, 3]:
		canvas.draw_line(Vector2(14, y - 1), Vector2(14, y + 1), Color("fff0c7"), 2, true)
		if braking: draw_brake_lamp(canvas, Vector2(-15, y), 1.0)
		else: canvas.draw_line(Vector2(-15, y - 1), Vector2(-15, y + 1), Color("ed5149") if lights else Color("a75944"), 2, true)
	if lights and beams: draw_beams(canvas)


static func draw_truck(canvas, color: Color, winter := false, braking := false, lights := false, steer := 0.0) -> void:
	box(canvas, Rect2(-27, -8, 58, 24), Color(0, 0, 0, 0.16), 5)
	for x in [-19, 19]:
		for y in [-13, 9]: tyre(canvas, Rect2(x - 5, y, 10, 4), Color("414d50"), 2, steer if x > 0 else 0.0)
	var trim := color.darkened(0.25)
	box(canvas, Rect2(-29, -12, 58, 24), trim, 4)
	# Planked bed and low painted rails. Real crates draw as children.
	box(canvas, Rect2(-27, -10, 34, 20), Color("ce9b68"), 1)
	for y in [-5, 0, 5]:
		canvas.draw_line(Vector2(-27, y), Vector2(7, y), Color("ad794d"), 1, true)
	for y in [-12, 9]:
		box(canvas, Rect2(-29, y, 37, 3), color.lightened(0.15), 1)
		for x in [-27, -11, 5]: box(canvas, Rect2(x, y, 2, 3), trim, 1)
	box(canvas, Rect2(8, -12, 21, 23), color, 4)
	box(canvas, Rect2(10, -11, 15, 20), Color("426373"), 3)
	box(canvas, Rect2(9, -9, 12, 16), color.lightened(0.2), 3)
	canvas.draw_line(Vector2(23, -8), Vector2(23, 3), Color("adcfd4"), 2, true)
	if winter: box(canvas, Rect2(9, -9, 12, 15), Color("f5fcff"), 3)
	for y in [-8, 8]:
		box(canvas, Rect2(26, y - 2, 3, 4), Color("fff0bc"), 1)
		if braking: draw_brake_lamp(canvas, Vector2(-28, y), 1.0)
		else: box(canvas, Rect2(-29, y - 2, 2, 4), Color("ff5345") if lights else Color("ac4733"), 1)


static func draw_truck_icon(canvas, color: Color) -> void:
	draw_truck(canvas, color)
	for x in RoadKind.BED_SLOTS:
		box(canvas, Rect2(x - 7, -7, 14, 14), Color("f2ce86"), 2)
		for side in [-1, 1]:
			canvas.draw_line(Vector2(x - 5, -5 * side), Vector2(x + 5, 5 * side), Color("af773e"), 2, true)


## A lit brake lamp readable in daylight: a bright red block with a soft red glow
## and a light core. Drawn into the vehicle atlas (braking is part of its key).
static func draw_brake_lamp(canvas, at: Vector2, size: float) -> void:
	canvas.draw_circle(at + Vector2(0.5, 0), 3.6 * size, Color(1, 0.16, 0.08, 0.32))
	box(canvas, Rect2(at + Vector2(-2, -2.5) * size, Vector2(4, 5) * size), Color("ff2f1f"), 1)
	canvas.draw_line(at + Vector2(-1, -1.2) * size, at + Vector2(-1, 1.2) * size, Color("ffb4a0"), size, true)

static func draw_beams(canvas, premultiplied := false) -> void:
	var ink := Color(1, 0.86, 0.53, 0.12)
	if premultiplied: ink = Color(ink.r * ink.a, ink.g * ink.a, ink.b * ink.a, ink.a)
	for y in [-5, 3]:
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(15, y), Vector2(65, y - 12), Vector2(65, y + 12)]), ink)


## Amber blinker lamps at the front and rear corner of the side the vehicle turns
## to (-1 left, 1 right; front is +X, so left is -Y). Premultiplied over the atlas.
static func draw_blinker(canvas, side: int, bus := false, premultiplied := false) -> void:
	var glow := Color(1, 0.68, 0.1, 0.42)
	if premultiplied: glow = Color(glow.r * glow.a, glow.g * glow.a, glow.b * glow.a, glow.a)
	var scale := 1.3 if bus else 1.0
	var y: float = (-12.0 if side < 0 else 12.0) if bus else (-8.5 if side < 0 else 4.5)
	for x in ([28.0, -28.5] if bus else [14.0, -14.5]):
		var at := Vector2(x, y)
		canvas.draw_circle(at, 6.5 * scale, glow)
		canvas.draw_circle(at, 3.4 * scale, Color("c77700"))
		canvas.draw_circle(at, 2.7 * scale, Color("ffb21f"))
		canvas.draw_circle(at + Vector2(-0.6, -0.6) * scale, 1.1 * scale, Color("fff1c2"))
