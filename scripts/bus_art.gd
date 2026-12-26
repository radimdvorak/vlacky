extends RefCounted
## Road toys use the same warm, slightly elevated view as cars and stations.
const CarArt := preload("res://scripts/road_car_art.gd")


static func draw_bus(canvas, color: Color, braking := false, lights := false, steer := 0.0) -> void:
	CarArt.box(canvas, Rect2(-29, -11, 60, 26), Color(0, 0, 0, 0.16), 7)
	for x in [-20, 20]:
		for y in [-13, 10]: CarArt.tyre(canvas, Rect2(x - 4, y, 8, 5), Color("4e5351"), 2, steer if x > 0 else 0.0)
	CarArt.box(canvas, Rect2(-29, -13, 58, 26), color, 6)
	CarArt.box(canvas, Rect2(-22, -10, 39, 20), color.lightened(0.25), 4)
	CarArt.box(canvas, Rect2(18, -10, 7, 20), Color("9bc4ca"), 3)
	for x in [-16, 0]:
		for y in [-11, 8]: CarArt.box(canvas, Rect2(x, y, 11, 3), Color("648f9c"), 1)
	CarArt.box(canvas, Rect2(-30, -10, 4, 20), color.darkened(0.22), 2)
	for y in [-8, 8]:
		canvas.draw_circle(Vector2(28, y), 2, Color("fff0a8") if lights else Color("e8d6a0"))
		if braking: CarArt.draw_brake_lamp(canvas, Vector2(-28.5, y), 1.3)
		else: CarArt.box(canvas, Rect2(-30, y - 2, 3, 4), Color("ff5543") if lights else Color("b35545"), 1)


const Flags := preload("res://scripts/station_flags.gd")

static func draw_stop(canvas, winter := false, bound := true, flag := -1) -> void:
	CarArt.box(canvas, Rect2(-36, -8, 72, 42), Color("d9dfd2") if winter else Color("d4c8ae"), 7)
	CarArt.box(canvas, Rect2(-28, 4, 43, 8), Color("ab8056"), 2)
	for x in [-23, 9]: canvas.draw_line(Vector2(x, 10), Vector2(x, 16), Color("796b52"), 3, true)
	canvas.draw_line(Vector2(-29, -15), Vector2(-29, 2), Color("786e5b"), 4, true)
	canvas.draw_line(Vector2(19, -15), Vector2(19, 2), Color("786e5b"), 4, true)
	CarArt.box(canvas, Rect2(-34, -23, 60, 16), Color("e9eee6") if winter else Color("71919a"), 4)
	Flags.draw_pennant(canvas, Vector2(-30, -22), flag, 20.0)
	canvas.draw_line(Vector2(31, 4), Vector2(31, -19), Color("7b7667"), 3, true)
	canvas.draw_circle(Vector2(31, -20), 10, Color("447d9d") if bound else Color("aaa99d"))
	CarArt.box(canvas, Rect2(25, -24, 12, 7), Color("fff6df"), 2)
	for x in [27, 34]: canvas.draw_circle(Vector2(x, -16), 1.5, Color("fff6df"))
