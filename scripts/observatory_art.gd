extends RefCounted
## Elevated view of the round white observatory tower with its blue-grey dome.
## Local frame: origin at the tower centre on the ground, +Y toward the viewer
## (the door faces +Y, like a house front). The dome slit follows `dome_turn`;
## the shutter slides sideways off it by `dome_open` (0 closed, 1 open).
const ChristmasArt := preload("res://scripts/christmas_art.gd")
const FOOTPRINT := Rect2(-34, -12, 68, 42)
const BOUNDS := Rect2(-42, -112, 84, 150)
const BLOCK := FOOTPRINT
const FENCE: Array = []
const WALL := Color("eee6d3")
const STONE := Color("b3aa98")
const CORNICE := Color("d8c9a8")
const DOME := Color("6f93a3")
const DOOR := Color("80644f")
const CREAM := Color("f4ecd8")
const BRASS := Color("c99a4b")
const SNOW := Color("f0f3eb")
const LIT := Color("f2ce7c")
const GLASS := Color("86b8c1")
## Tower radius in the drawing, and the dome rim/top heights.
const RADIUS := 30.0
const RIM_Y := -52.0
const TOP_Y := -102.0
## Half width of the dome slit, in radians of dome azimuth.
const SLIT := 0.27
## How far the shutter slides aside, in radians, when the dome is fully open.
const SHUTTER_SLIDE := 0.65


static func _ellipse_points(center: Vector2, radius: Vector2, from_a := 0.0, to_a := TAU, steps := 24) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(from_a, to_a, float(i) / float(steps))
		points.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	return points


## One meridian of the dome in the drawing: `azimuth` 0 faces the viewer (+Y).
static func _meridian(azimuth: float, rim_y := RIM_Y, top_y := TOP_Y, radius := RADIUS) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 9:
		var e := (float(i) / 8.0) * PI * 0.5
		points.append(Vector2(radius * sin(azimuth) * cos(e), lerpf(rim_y, top_y, sin(e))))
	return points


## The dome surface band between two azimuths (the slit or the shutter patch).
static func _band(a0: float, a1: float, radius := RADIUS, rim_y := RIM_Y, top_y := TOP_Y) -> PackedVector2Array:
	var points := PackedVector2Array()
	var left := _meridian(a0, rim_y, top_y, radius)
	var right := _meridian(a1, rim_y, top_y, radius)
	for i in left.size(): points.append(left[i])
	for i in range(right.size() - 1, -1, -1): points.append(right[i])
	return points


static func draw(canvas, season := "summer", evening := false, christmas := false, dome_open := 0.0, dome_turn := 0.0) -> void:
	var winter := season == "winter"
	var open_amount := clampf(dome_open, 0.0, 1.0)
	# Painted ground shadow and the pale apron the tower stands on.
	canvas.draw_colored_polygon(_ellipse_points(Vector2(5, 18), Vector2(40, 15)), Color(0, 0, 0, 0.13))
	canvas.draw_colored_polygon(_ellipse_points(Vector2(0, 14), Vector2(35, 13)), SNOW if winter else Color("cbc2aa"))
	# Stone base band and the white round wall (right side shaded).
	var base_top := 0.0
	var wall_bottom := 16.0
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-30, base_top), Vector2(30, base_top), Vector2(30, wall_bottom), Vector2(-30, wall_bottom)]), STONE)
	canvas.draw_colored_polygon(_ellipse_points(Vector2(0, wall_bottom), Vector2(30, 7), 0.0, PI, 16), STONE.darkened(0.08))
	var wall_poly := PackedVector2Array([Vector2(-28, RIM_Y + 4), Vector2(28, RIM_Y + 4), Vector2(30, wall_bottom), Vector2(-30, wall_bottom)])
	canvas.draw_colored_polygon(wall_poly, WALL)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(16, RIM_Y + 4), Vector2(28, RIM_Y + 4), Vector2(30, wall_bottom), Vector2(17, wall_bottom)]), WALL.darkened(0.10))
	canvas.draw_line(Vector2(-28, RIM_Y + 5), Vector2(28, RIM_Y + 5), WALL.darkened(0.14), 2.5, true)
	# Cornice ring under the dome.
	canvas.draw_colored_polygon(_ellipse_points(Vector2(0, RIM_Y), Vector2(32, 10)), CORNICE)
	canvas.draw_colored_polygon(_ellipse_points(Vector2(0, RIM_Y + 2), Vector2(32, 9), 0.0, PI, 20), CORNICE.darkened(0.12))
	_draw_dome(canvas, winter, evening, open_amount, dome_turn)
	# Step in front of the door.
	var step_color := SNOW if winter else STONE
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-13, 22), Vector2(13, 22), Vector2(17, 32), Vector2(-17, 32)]), step_color)
	if winter:
		canvas.draw_line(Vector2(-17, 32), Vector2(17, 32), Color.WHITE, 2.0, true)
	_draw_door(canvas, evening, christmas)
	# Portholes glow in the house-window colour after dark.
	for side in [-1.0, 1.0]:
		var at := Vector2(side * 17.0, -32.0)
		if evening:
			canvas.draw_circle(at, 11.0, Color(1.0, 0.82, 0.42, 0.12))
		canvas.draw_circle(at, 6.2, CREAM)
		canvas.draw_circle(at, 4.4, LIT if evening else GLASS)


static func _draw_dome(canvas, winter: bool, evening: bool, dome_open: float, dome_turn: float) -> void:
	canvas.draw_colored_polygon(_band(-PI * 0.5, PI * 0.5), DOME)
	# Gentle right-hand shading following the dome curve.
	canvas.draw_colored_polygon(_band(0.55, PI * 0.5), DOME.darkened(0.13))
	# Winter snow cap with a clean edge along one latitude.
	if winter:
		var cap_e := 0.85
		var cap := PackedVector2Array()
		for i in 25:
			var a := lerpf(-PI * 0.5, PI * 0.5, float(i) / 24.0)
			cap.append(Vector2(RADIUS * sin(a) * cos(cap_e), lerpf(RIM_Y, TOP_Y, sin(cap_e))))
		for side in [1.0, -1.0]:
			for i in range(1, 9):
				var e := lerpf(cap_e, PI * 0.5, float(i) / 8.0)
				cap.append(Vector2(side * RADIUS * cos(e), lerpf(RIM_Y, TOP_Y, sin(e))))
		canvas.draw_colored_polygon(cap, SNOW)
	# The slit the telescope looks through, turned with the dome.
	var slit_a := fposmod(dome_turn, TAU)
	if slit_a > PI: slit_a -= TAU
	var slit := _band(slit_a - SLIT, slit_a + SLIT, RADIUS * 0.99)
	var inner := Color("4a3a2c")
	if evening:
		inner = LIT.darkened(0.25)
	canvas.draw_colored_polygon(slit, inner)
	if evening and dome_open > 0.02:
		canvas.draw_colored_polygon(slit, Color(LIT, 0.35 * dome_open))
	# The shutter slides sideways off the slit as the dome opens.
	var shutter_a := slit_a + dome_open * SHUTTER_SLIDE
	var shutter_color := Color("eef2ea") if winter else DOME.lightened(0.14)
	canvas.draw_colored_polygon(_band(shutter_a - SLIT, shutter_a + SLIT, RADIUS * 1.03), shutter_color)
	for side in [-1.0, 1.0]:
		var edge := _meridian(shutter_a + side * SLIT, RIM_Y, TOP_Y, RADIUS * 1.03)
		canvas.draw_polyline(edge, Color("cdd8dc") if winter else DOME.darkened(0.22), 1.6, true)
	# Slit rails.
	for side in [-1.0, 1.0]:
		var rail := _meridian(slit_a + side * SLIT, RIM_Y, TOP_Y, RADIUS * 1.02)
		canvas.draw_polyline(rail, DOME.lightened(0.28) if not winter else Color("dfe8e2"), 2.2, true)
	# The telescope shows through the opening.
	if dome_open > 0.02:
		var base := Vector2(RADIUS * 0.99 * sin(slit_a) * 0.55, -76.0)
		var tip := base + Vector2(13.0, -17.0)
		var alpha := dome_open
		canvas.draw_line(base - Vector2(6.0, 8.0), tip, Color(CREAM, alpha), 5.0, true)
		canvas.draw_line(base + Vector2(5.0, -6.0), tip, Color(BRASS, alpha), 2.0, true)
		canvas.draw_circle(tip, 2.6, Color(BRASS, alpha))


static func _draw_door(canvas, evening: bool, christmas: bool) -> void:
	var frame := Rect2(-8, -12, 16, 30)
	var door := Rect2(-6, -10, 12, 28)
	var style := StyleBoxFlat.new()
	style.bg_color = CREAM
	style.set_corner_radius_all(3)
	style.anti_aliasing = true
	canvas.draw_style_box(style, frame)
	style.bg_color = DOOR
	canvas.draw_style_box(style, door)
	canvas.draw_circle(Vector2(3.5, 5), 1.5, BRASS)
	if christmas:
		ChristmasArt.wreath(canvas, Vector2(0, -19), 4.5, evening)


static func draw_icon(canvas) -> void:
	# A white round tower under a blue-grey dome with its slit; readable blind.
	var white := WALL
	canvas.draw_colored_polygon(_ellipse_points(Vector2(3, 22), Vector2(30, 9)), Color(0, 0, 0, 0.13))
	canvas.draw_rect(Rect2(-24, -6, 48, 24), Color("b3aa98"))
	canvas.draw_rect(Rect2(-21, -34, 42, 30), white)
	canvas.draw_colored_polygon(_band(-PI * 0.5, PI * 0.5, 26.0, -34.0, -68.0), DOME)
	canvas.draw_colored_polygon(_band(-SLIT, SLIT, 26.0, -34.0, -68.0), Color("2e3d47"))
	canvas.draw_line(Vector2(-3, -52), Vector2(9, -66), CREAM, 5.0, true)
	canvas.draw_colored_polygon(_ellipse_points(Vector2(0, -34), Vector2(27, 8), 0.0, PI, 20), CORNICE.darkened(0.12))
	canvas.draw_rect(Rect2(-5, -12, 10, 18), DOOR)
	canvas.draw_circle(Vector2(-12, -20), 4.0, CREAM)
	canvas.draw_circle(Vector2(-12, -20), 2.8, GLASS)
	canvas.draw_circle(Vector2(12, -20), 4.0, CREAM)
	canvas.draw_circle(Vector2(12, -20), 2.8, GLASS)
