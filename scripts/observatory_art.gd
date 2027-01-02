extends RefCounted
## Elevated view of the round white observatory tower with its squat blue-grey
## dome (about as wide as the tower plus its ring, half as tall as wide, like
## the 3D model). Local frame: origin at the tower centre on the ground, +Y
## toward the viewer (the door faces +Y, like a house front). The dome slit
## follows `dome_turn`; the shutter slides sideways off it by `dome_open`.
const ChristmasArt := preload("res://scripts/christmas_art.gd")
## Shared ground dimensions (the one source placement, walking, Free Drive,
## trees and the 3D model all read): the 3D wall radius and step reach in
## metres, and where the tower axis meets the ground in this drawing. Map
## units are WorldScale pixels (50 per metre); the footprint runs from the
## wall's back edge through the ground centre to the step's front edge.
const PX_PER_M := 50.0
const WALL_R_M := 0.66
const STEP_FRONT_M := 0.93
const GROUND_CENTER := Vector2(0, 16)
## Where the drawn step's front edge sits in this drawing (local y); the
## door anchor for magnet entrances, so the path meets the drawn step.
const STEP_FRONT_PX := 31.0
## Half the ground width of the step (the 3D step is 0.46 m wide).
const STEP_HALF_PX := 12.0
const FOOTPRINT := Rect2(-36, -17, 72, 79.5)
const BOUNDS := Rect2(-44, -86, 88, 150)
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
## Dome radius in the drawing, and the dome rim/top heights.
const RADIUS := 34.0
const RIM_Y := -40.0
const TOP_Y := -74.0
## Half width of the dome slit, in radians of dome azimuth.
const SLIT := 0.27
## How far the shutter slides aside, in radians, when the dome is fully open.
const SHUTTER_SLIDE := 0.65
## Elevation of the winter snow line, the same across dome and shutter.
const SNOW_E := 0.60
## PROTOTYPE SWITCH (choose occupancy sign variant for visual comparison):
## "none" | "door_window" | "dome_band" | "visitor_pips"
static var occupancy_variant := "door_window"
## Shared azimuths (rad from front +Y/+Z) for the 6 visitor indicator pips.
const PIP_ANGLES := [-0.95, -0.57, -0.19, 0.19, 0.57, 0.95]
const OCCUPANCY_WARM := Color("ffd162")
const OCCUPANCY_UNLIT := Color("3b515e")


static func _ellipse_points(center: Vector2, radius: Vector2, from_a := 0.0, to_a := TAU, steps := 24) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(from_a, to_a, float(i) / float(steps))
		points.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	return points


## One meridian of the dome in the drawing between elevations `e0`..`e1`:
## `azimuth` 0 faces the viewer (+Y), elevation 0 is the rim, PI/2 the top.
static func _meridian(azimuth: float, rim_y := RIM_Y, top_y := TOP_Y, radius := RADIUS, e0 := 0.0, e1 := PI * 0.5) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 9:
		var e := lerpf(e0, e1, float(i) / 8.0)
		points.append(Vector2(radius * sin(azimuth) * cos(e), lerpf(rim_y, top_y, sin(e))))
	return points


## The dome surface band between two azimuths (the slit or the shutter patch).
static func _band(a0: float, a1: float, radius := RADIUS, rim_y := RIM_Y, top_y := TOP_Y, e0 := 0.0, e1 := PI * 0.5) -> PackedVector2Array:
	var points := PackedVector2Array()
	var left := _meridian(a0, rim_y, top_y, radius, e0, e1)
	var right := _meridian(a1, rim_y, top_y, radius, e0, e1)
	for i in left.size(): points.append(left[i])
	for i in range(right.size() - 1, -1, -1): points.append(right[i])
	return points


static func draw(canvas, season := "summer", evening := false, christmas := false, dome_open := 0.0, dome_turn := 0.0, inside_count := 0) -> void:
	var winter := season == "winter"
	var open_amount := clampf(dome_open, 0.0, 1.0)
	var occupied := inside_count > 0
	# Painted ground shadow and the pale apron the tower stands on.
	canvas.draw_colored_polygon(_ellipse_points(Vector2(5, 20), Vector2(43, 15)), Color(0, 0, 0, 0.13))
	canvas.draw_colored_polygon(_ellipse_points(Vector2(0, 16), Vector2(38, 13)), SNOW if winter else Color("cbc2aa"))
	# Stone base band and the wide white round wall (right side shaded).
	var base_top := 2.0
	var wall_bottom := 18.0
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-33, base_top), Vector2(33, base_top), Vector2(33, wall_bottom), Vector2(-33, wall_bottom)]), STONE)
	canvas.draw_colored_polygon(_ellipse_points(Vector2(0, wall_bottom), Vector2(33, 7), 0.0, PI, 16), STONE.darkened(0.08))
	var wall_poly := PackedVector2Array([Vector2(-31, RIM_Y + 4), Vector2(31, RIM_Y + 4), Vector2(33, wall_bottom), Vector2(-33, wall_bottom)])
	canvas.draw_colored_polygon(wall_poly, WALL)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(18, RIM_Y + 4), Vector2(31, RIM_Y + 4), Vector2(33, wall_bottom), Vector2(19, wall_bottom)]), WALL.darkened(0.10))
	canvas.draw_line(Vector2(-31, RIM_Y + 5), Vector2(31, RIM_Y + 5), WALL.darkened(0.14), 2.5, true)
	# Cornice ring under the dome.
	canvas.draw_colored_polygon(_ellipse_points(Vector2(0, RIM_Y), Vector2(36, 10)), CORNICE)
	canvas.draw_colored_polygon(_ellipse_points(Vector2(0, RIM_Y + 2), Vector2(36, 9), 0.0, PI, 20), CORNICE.darkened(0.12))
	if occupancy_variant == "dome_band" and occupied:
		_draw_dome_band(canvas, evening)
	_draw_dome(canvas, winter, evening, open_amount, dome_turn)
	if occupancy_variant == "visitor_pips":
		_draw_visitor_pips(canvas, evening, inside_count)
	# Step in front of the door.
	var step_color := SNOW if winter else STONE
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-15, 20), Vector2(15, 20), Vector2(19, 31), Vector2(-19, 31)]), step_color)
	if winter:
		canvas.draw_line(Vector2(-19, 31), Vector2(19, 31), Color.WHITE, 2.0, true)
	if occupancy_variant == "door_window" and occupied:
		var spill_alpha := 0.34 if evening else 0.20
		canvas.draw_colored_polygon(_ellipse_points(Vector2(0, 23.0), Vector2(13.5, 4.5), 0.0, TAU, 16), Color(1.0, 0.78, 0.32, spill_alpha))
	_draw_door(canvas, evening, christmas, occupancy_variant == "door_window", occupied)
	# Portholes glow in the house-window colour after dark.
	for side in [-1.0, 1.0]:
		var at := Vector2(side * 19.0, -24.0)
		if evening:
			canvas.draw_circle(at, 11.0, Color(1.0, 0.82, 0.42, 0.12))
		canvas.draw_circle(at, 6.2, CREAM)
		canvas.draw_circle(at, 4.4, LIT if evening else GLASS)


static func _draw_dome(canvas, winter: bool, evening: bool, dome_open: float, dome_turn: float) -> void:
	canvas.draw_colored_polygon(_band(-PI * 0.5, PI * 0.5), DOME)
	# Gentle right-hand shading following the dome curve.
	canvas.draw_colored_polygon(_band(0.55, PI * 0.5), DOME.darkened(0.13))
	# Winter snow lies on the whole upper dome down to one clean latitude.
	if winter:
		canvas.draw_colored_polygon(_band(-PI * 0.5, PI * 0.5, RADIUS, RIM_Y, TOP_Y, SNOW_E), SNOW)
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
	# The shutter slides sideways off the slit as the dome opens; in winter
	# only its part above the same snow line is white, like the dome beside it.
	var shutter_a := slit_a + dome_open * SHUTTER_SLIDE
	canvas.draw_colored_polygon(_band(shutter_a - SLIT, shutter_a + SLIT, RADIUS * 1.03), DOME.lightened(0.14))
	if winter:
		canvas.draw_colored_polygon(_band(shutter_a - SLIT, shutter_a + SLIT, RADIUS * 1.04, RIM_Y, TOP_Y, SNOW_E), SNOW)
	for side in [-1.0, 1.0]:
		var edge := _meridian(shutter_a + side * SLIT, RIM_Y, TOP_Y, RADIUS * 1.03)
		canvas.draw_polyline(edge, DOME.darkened(0.20), 1.6, true)
	# Slit rails.
	for side in [-1.0, 1.0]:
		var rail := _meridian(slit_a + side * SLIT, RIM_Y, TOP_Y, RADIUS * 1.02)
		canvas.draw_polyline(rail, DOME.lightened(0.28) if not winter else Color("dfe8e2"), 2.2, true)
	# The telescope shows through the opening.
	if dome_open > 0.02:
		var base := Vector2(RADIUS * 0.99 * sin(slit_a) * 0.55, -58.0)
		var tip := base + Vector2(12.0, -14.0)
		var alpha := dome_open
		canvas.draw_line(base - Vector2(6.0, 7.0), tip, Color(CREAM, alpha), 5.0, true)
		canvas.draw_line(base + Vector2(4.0, -5.0), tip, Color(BRASS, alpha), 2.0, true)
		canvas.draw_circle(tip, 2.6, Color(BRASS, alpha))


static func _draw_dome_band(canvas, evening: bool) -> void:
	var upper := _ellipse_points(Vector2(0, RIM_Y + 2.5), Vector2(35.8, 9.5), 0.0, PI, 20)
	var lower := _ellipse_points(Vector2(0, RIM_Y + 7.0), Vector2(35.2, 9.5), 0.0, PI, 20)
	if evening:
		canvas.draw_polyline(lower, Color(1.0, 0.78, 0.30, 0.30), 10.0, true)
	var band := PackedVector2Array()
	for i in upper.size(): band.append(upper[i])
	for i in range(lower.size() - 1, -1, -1): band.append(lower[i])
	canvas.draw_colored_polygon(band, OCCUPANCY_WARM if evening else Color("f3ba40"))
	canvas.draw_polyline(upper, Color("c48520"), 1.0, true)


static func _draw_visitor_pips(canvas, evening: bool, inside_count: int) -> void:
	var lit_n := clampi(inside_count, 0, PIP_ANGLES.size())
	for i in PIP_ANGLES.size():
		var a: float = PIP_ANGLES[i]
		var at := Vector2(33.5 * sin(a), RIM_Y + 1.0 + 8.8 * cos(a))
		var is_lit := i < lit_n
		if is_lit and evening:
			canvas.draw_circle(at, 5.8, Color(1.0, 0.80, 0.32, 0.28))
		canvas.draw_circle(at, 3.3, CREAM if is_lit else CORNICE.darkened(0.28))
		canvas.draw_circle(at, 2.3, (OCCUPANCY_WARM if evening else Color("f3b838")) if is_lit else OCCUPANCY_UNLIT)


static func _draw_door(canvas, evening: bool, christmas: bool, show_window := false, occupied := false) -> void:
	var frame := Rect2(-8, -14, 16, 31)
	var door := Rect2(-6, -12, 12, 29)
	var style := StyleBoxFlat.new()
	style.bg_color = CREAM
	style.set_corner_radius_all(3)
	style.anti_aliasing = true
	canvas.draw_style_box(style, frame)
	style.bg_color = DOOR
	canvas.draw_style_box(style, door)
	if show_window:
		var win_at := Vector2(0, -4.5)
		if occupied and evening:
			canvas.draw_circle(win_at, 8.2, Color(1.0, 0.80, 0.34, 0.26))
		canvas.draw_circle(win_at, 4.7, CREAM)
		if occupied:
			canvas.draw_circle(win_at, 3.6, OCCUPANCY_WARM if evening else Color("f6bf42"))
			# Tiny calm silhouette of a visitor peeking out.
			var sil := Color("4f3319")
			canvas.draw_circle(Vector2(0, -4.3), 1.4, sil)
			canvas.draw_colored_polygon(_ellipse_points(Vector2(0, -1.7), Vector2(2.4, 1.5), PI, TAU, 10), sil)
		else:
			canvas.draw_circle(win_at, 3.6, Color("293a45") if evening else OCCUPANCY_UNLIT)
	canvas.draw_circle(Vector2(3.5, 3), 1.5, BRASS)
	if christmas:
		ChristmasArt.wreath(canvas, Vector2(0, -21), 4.5, evening)


static func draw_icon(canvas) -> void:
	# A white round tower under a squat blue-grey dome with its slit, centred
	# on the origin so it stays inside its tile; readable blind.
	canvas.draw_colored_polygon(_ellipse_points(Vector2(2, 26), Vector2(26, 8)), Color(0, 0, 0, 0.13))
	canvas.draw_rect(Rect2(-22, 8, 44, 17), Color("b3aa98"))
	canvas.draw_rect(Rect2(-20, -16, 40, 27), WALL)
	canvas.draw_colored_polygon(_band(-PI * 0.5, PI * 0.5, 24.0, -16.0, -40.0), DOME)
	canvas.draw_colored_polygon(_band(-SLIT, SLIT, 24.0, -16.0, -40.0), Color("2e3d47"))
	canvas.draw_line(Vector2(-2, -30), Vector2(7, -41), CREAM, 4.0, true)
	canvas.draw_colored_polygon(_ellipse_points(Vector2(0, -16), Vector2(25, 7), 0.0, PI, 20), CORNICE.darkened(0.12))
	canvas.draw_rect(Rect2(-4.5, 2, 9, 15), DOOR)
	canvas.draw_circle(Vector2(-11, -6), 3.4, CREAM)
	canvas.draw_circle(Vector2(-11, -6), 2.4, GLASS)
	canvas.draw_circle(Vector2(11, -6), 3.4, CREAM)
	canvas.draw_circle(Vector2(11, -6), 2.4, GLASS)
