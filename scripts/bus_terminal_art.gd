extends RefCounted
## One geometry shared by the map, traffic and 3D. Local +x leaves the road end.
const Car := preload("res://scripts/road_car.gd")
const StopArt := preload("res://scripts/bus_art.gd")
const ChristmasArt := preload("res://scripts/christmas_art.gd")
const CENTER := Vector2(126, 0)
const ISLAND := 58.0
const STOP := Transform2D(PI * 0.5, Vector2(246, 0))
const BOUNDS := Rect2(-40, -114, 321, 228)
const FOLIAGE := {"spring": Color("80ae65"), "summer": Color("57835c"), "autumn": Color("c58d4d"), "winter": Color("aabcb0")}


static func outer() -> PackedVector2Array:
	var c := Curve2D.new()
	c.add_point(Vector2(-40, -26), Vector2.ZERO, Vector2(60, 0))
	c.add_point(Vector2(50, -80), Vector2(-30, 30), Vector2(22, -20))
	c.add_point(Vector2(126, -110), Vector2(-31, 0), Vector2(60.75, 0))
	c.add_point(Vector2(236, 0), Vector2(0, -60.75), Vector2(0, 60.75))
	c.add_point(Vector2(126, 110), Vector2(60.75, 0), Vector2(-31, 0))
	c.add_point(Vector2(50, 80), Vector2(22, 20), Vector2(-30, -30))
	c.add_point(Vector2(-40, 26), Vector2(60, 0))
	c.bake_interval = 5
	return c.get_baked_points()


static func island() -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 48: points.append(CENTER + Vector2.from_angle(i * TAU / 48) * ISLAND)
	return points


static func route(start: Vector2, end: Vector2) -> PackedVector2Array:
	return PackedVector2Array([start, Vector2(35, 13), Vector2(65, 84), Vector2(126, 84),
		Vector2(172.39, 84), Vector2(210, 46.39), Vector2(210, 0),
		Vector2(210, -46.39), Vector2(172.39, -84), Vector2(126, -84),
		Vector2(65, -84), Vector2(35, -13), end])


static func draw(canvas, season: String, flag := -1, christmas := false, lit := false) -> void:
	var winter := season == "winter"
	var edge := Color("dce3d8") if winter else Color("c6bea4")
	var pavement := Color("aaaeb0") if winter else Color("a8a397")
	var boundary := outer()
	canvas.draw_polyline(boundary, edge, 8, true)
	canvas.draw_colored_polygon(boundary, pavement)
	var grass := Color("e3eadf") if winter else (Color("c4d99c") if season == "spring" else (Color("c9ce90") if season == "autumn" else Color("b1ca8c")))
	canvas.draw_colored_polygon(island(), grass)
	var island_edge := island()
	island_edge.append(island_edge[0])
	canvas.draw_polyline(island_edge, edge, 5, true)
	for x in [-30, -5, 20]: canvas.draw_line(Vector2(x, 0), Vector2(x + 12, 0), Color("eee7d5"), 2, true)
	if christmas:
		# The island's tree is a decorated spruce at Christmas.
		ChristmasArt.spruce(canvas, CENTER + Vector2(0, 16), 62.0, 31, lit)
	else:
		canvas.draw_rect(Rect2(CENTER + Vector2(-3, -2), Vector2(6, 15)), Color("85694e"))
		canvas.draw_circle(CENTER + Vector2(0, -5), 28, FOLIAGE[season])
		canvas.draw_circle(CENTER + Vector2(-9, -13), 19, Color("edf1e8") if winter else FOLIAGE[season].lightened(0.15))
	canvas.draw_set_transform(STOP.origin, STOP.get_rotation())
	StopArt.draw_stop(canvas, winter, true, flag)
	canvas.draw_set_transform(Vector2.ZERO)


static func draw_icon(canvas) -> void:
	canvas.draw_arc(Vector2.ZERO, 39, -PI * 0.85, PI * 0.85, 32, Color("a8a397"), 24, true)
	canvas.draw_line(Vector2(-63, 0), Vector2(-25, 0), Color("a8a397"), 30, true)
	canvas.draw_circle(Vector2.ZERO, 17, FOLIAGE.summer)
	canvas.draw_circle(Vector2(6, -4), 12, Color("78a768"))
