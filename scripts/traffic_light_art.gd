extends RefCounted
## Automatic traffic lights in the warm road-toy view (see
## work/traffic-lights.md): a slim post with an upright charcoal housing and
## three stacked lenses, readable the same way from every road. The live
## aspect comes from RoadTraffic; this module only draws.
const TrafficLights := preload("res://scripts/traffic_lights.gd")
const POST := 15.0
const HOUSING_W := 15.0
const HOUSING_H := 30.0
const LENS_R := 4.3
const LENS_DY := 8.8
const SNOW := Color("f7f9f6")
const INK := Color("4a4640")
const HOUSING := Color("37332e")
const POST_COLOR := Color("7b7667")
const LIT_RED := Color("ff3b30")
const LIT_YELLOW := Color("ffbe24")
const LIT_GREEN := Color("2fd158")
const UNLIT_RED := Color("63322d")
const UNLIT_YELLOW := Color("6b5a26")
const UNLIT_GREEN := Color("2c4a34")
## Pedestrian signal: a shorter slim post and a compact two-lens housing
## (red standing figure over green walking figure).
const PED_POST := 10.0
const PED_HOUSING_W := 13.0
const PED_HOUSING_H := 21.0
const PED_LENS_R := 4.1
const PED_LENS_DY := 5.6


## Toolbar pictogram: all three lenses lit, centred at `center`.
static func draw_icon(canvas, center: Vector2, scale := 1.0) -> void:
	_signal_at(canvas, center + Vector2(0, 18.0 * scale), true, true, true, false, false, 1.0, scale)


## A junction that can take traffic lights while the tool is chosen: a warm
## lit ring; false draws the soft warm-red ring of an unsupported junction.
static func draw_spot(canvas, at: Vector2, valid := true, hovered := false) -> void:
	if valid:
		canvas.draw_circle(at, 34.0 if hovered else 30.0, Color(1.0, 0.85, 0.4, 0.34 if hovered else 0.16))
		canvas.draw_arc(at, 30.0, 0, TAU, 40, Color("fffaf0", 1.0 if hovered else 0.9), 6.0 if hovered else 4.0, true)
		canvas.draw_circle(at, 9.0 if hovered else 7.0, Color("ffd76a"))
	else:
		canvas.draw_circle(at, 30.0, Color(1.0, 0.45, 0.35, 0.18))
		canvas.draw_arc(at, 30.0, 0, TAU, 40, Color("e0654f", 0.9), 4.0, true)
		canvas.draw_circle(at, 6.0, Color("c75b47", 0.85))


## Translucent posts at a targeted junction's arms before placement.
static func draw_preview(canvas, marks: Array, valid := true, winter := false) -> void:
	if not valid:
		for mark in marks: draw_spot(canvas, mark.get("junction", mark.get("position", Vector2.ZERO)), false, true)
		return
	for mark in marks:
		_signal_at(canvas, mark.get("position", Vector2.ZERO), false, false, false, winter, false, 0.55, 1.0)


## A brief warm-red rejection pulse on an invalid tap; `alpha` fades 1 to 0
## while the ring grows, so the pulse reads as one soft outward breath.
static func draw_rejection(canvas, at: Vector2, alpha: float) -> void:
	var a := clampf(alpha, 0.0, 1.0)
	if a <= 0.0: return
	var radius := 22.0 + (1.0 - a) * 10.0
	canvas.draw_arc(at, radius, 0, TAU, 40, Color(0.88, 0.35, 0.28, a), 5.0, true)
	var arm := 11.0
	var tint := Color(0.8, 0.3, 0.24, a)
	canvas.draw_line(at + Vector2(-arm, -arm), at + Vector2(arm, arm), tint, 4.0, true)
	canvas.draw_line(at + Vector2(arm, -arm), at + Vector2(-arm, arm), tint, 4.0, true)
	canvas.draw_circle(at, 4.0, Color(0.8, 0.3, 0.24, a * 0.85))


## One signal post of a placed junction: shadow, post and housing with the
## lenses its aspect lights. The aspect defaults to red when unknown.
static func draw_signal(canvas, mark: Dictionary, aspect: int, winter := false, night := false) -> void:
	var red := aspect == TrafficLights.ASPECT_RED or aspect == TrafficLights.ASPECT_RED_YELLOW
	var yellow := aspect == TrafficLights.ASPECT_YELLOW or aspect == TrafficLights.ASPECT_RED_YELLOW
	var green := aspect == TrafficLights.ASPECT_GREEN
	_signal_at(canvas, mark.get("position", Vector2.ZERO), red, yellow, green, winter, night, 1.0, 1.0)


## One pedestrian signal post of a linked zebra: a compact two-lens
## housing on a shorter post. Exactly one figure is lit (the red standing
## figure, or the green walking figure); the lit figure is a dark
## silhouette on its bright lens, the unlit one a pale shape on its dark
## lens, so both read at a glance. `green` is the crossing's live state.
static func draw_pedestrian_signal(canvas, mark: Dictionary, green: bool, winter := false, night := false) -> void:
	var base: Vector2 = mark.get("position", Vector2.ZERO)
	var s := 1.0
	var half_w := PED_HOUSING_W * 0.5 * s
	var half_h := PED_HOUSING_H * 0.5 * s
	var housing_center := Vector2(base.x, base.y - PED_POST * s - half_h + 3.0 * s)
	var rect := Rect2(housing_center - Vector2(half_w, half_h), Vector2(PED_HOUSING_W * s, PED_HOUSING_H * s))
	canvas.draw_colored_polygon(_ellipse(base + Vector2(2, 1) * s, Vector2(7, 2.6) * s), Color(0, 0, 0, 0.16))
	canvas.draw_line(base, Vector2(base.x, rect.end.y - 3.0 * s), POST_COLOR, 2.6 * s, true)
	canvas.draw_colored_polygon(_rounded(rect.grow(1.2 * s), 4.0 * s), INK)
	canvas.draw_colored_polygon(_rounded(rect, 3.5 * s), HOUSING)
	_ped_lens(canvas, housing_center + Vector2(0, -PED_LENS_DY * s), PED_LENS_R * s, LIT_RED, UNLIT_RED, not green, false, night, s)
	_ped_lens(canvas, housing_center + Vector2(0, PED_LENS_DY * s), PED_LENS_R * s, LIT_GREEN, UNLIT_GREEN, green, true, night, s)
	if winter:
		var top := rect.position.y
		var cap := PackedVector2Array([Vector2(rect.position.x - 1.0 * s, top + 1.0 * s), Vector2(rect.end.x + 1.0 * s, top + 1.0 * s)])
		canvas.draw_polyline(cap, SNOW, 4.0 * s, true)
		canvas.draw_circle(cap[0], 2.0 * s, SNOW)
		canvas.draw_circle(cap[1], 2.0 * s, SNOW)


## One pedestrian lens: a haloed bright disc with a dark standing (red) or
## striding (green) figure while lit, a muted disc with a pale figure
## while unlit.
static func _ped_lens(canvas, center: Vector2, radius: float, lit_color: Color, unlit_color: Color, lit: bool, walking: bool, night: bool, s: float) -> void:
	if lit:
		canvas.draw_circle(center, radius * (2.6 if night else 2.0), Color(lit_color, 0.6 if night else 0.2))
		canvas.draw_circle(center, radius, lit_color)
		_figure(canvas, center, walking, Color(0.16, 0.13, 0.11, 0.92), s)
	else:
		canvas.draw_circle(center, radius, unlit_color)
		canvas.draw_arc(center, radius, 0, TAU, 24, Color(0, 0, 0, 0.25), 1.2 * s, true)
		_figure(canvas, center, walking, Color(0.92, 0.88, 0.8, 0.55), s)


## A mini stick figure inside a lens of radius about 4.1 * s: a round head,
## a torso and arms; standing legs apart for red, a stride for green.
static func _figure(canvas, center: Vector2, walking: bool, color: Color, s: float) -> void:
	var width := 1.25 * s
	canvas.draw_circle(center + Vector2(0, -2.3) * s, 1.25 * s, color)
	var hip := center + Vector2(0.4 if walking else 0.0, 0.6) * s
	var shoulder := center + Vector2(0.0, -1.1) * s
	canvas.draw_line(shoulder, hip, color, width, true)
	if walking:
		canvas.draw_line(shoulder, center + Vector2(-1.7, 0.2) * s, color, width, true)
		canvas.draw_line(shoulder, center + Vector2(1.8, 0.4) * s, color, width, true)
		var knee_f := center + Vector2(1.7, 1.6) * s
		canvas.draw_line(hip, knee_f, color, width, true)
		canvas.draw_line(knee_f, center + Vector2(2.1, 3.0) * s, color, width, true)
		var knee_b := center + Vector2(-1.3, 1.7) * s
		canvas.draw_line(hip, knee_b, color, width, true)
		canvas.draw_line(knee_b, center + Vector2(-2.2, 2.8) * s, color, width, true)
	else:
		canvas.draw_line(shoulder, center + Vector2(-1.6, 0.6) * s, color, width, true)
		canvas.draw_line(shoulder, center + Vector2(1.6, 0.6) * s, color, width, true)
		canvas.draw_line(hip, center + Vector2(-1.3, 3.0) * s, color, width, true)
		canvas.draw_line(hip, center + Vector2(1.3, 3.0) * s, color, width, true)


## The upright signal standing at `base`, scaled by `s`: a soft ground
## shadow, a slim post and a rounded charcoal housing with warm ink border.
static func _signal_at(canvas, base: Vector2, red: bool, yellow: bool, green: bool, winter: bool, night: bool, alpha: float, s: float) -> void:
	var half_w := HOUSING_W * 0.5 * s
	var half_h := HOUSING_H * 0.5 * s
	var housing_center := Vector2(base.x, base.y - POST * s - half_h + 3.0 * s)
	var rect := Rect2(housing_center - Vector2(half_w, half_h), Vector2(HOUSING_W * s, HOUSING_H * s))
	canvas.draw_colored_polygon(_ellipse(base + Vector2(2, 1) * s, Vector2(8, 3) * s), Color(0, 0, 0, 0.16 * alpha))
	canvas.draw_line(base, Vector2(base.x, rect.end.y - 4.0 * s), Color(POST_COLOR, alpha), 3.0 * s, true)
	canvas.draw_colored_polygon(_rounded(rect.grow(1.2 * s), 4.5 * s), Color(INK, alpha))
	canvas.draw_colored_polygon(_rounded(rect, 4.0 * s), Color(HOUSING, alpha))
	_lens(canvas, housing_center + Vector2(0, -LENS_DY * s), LENS_R * s, LIT_RED, UNLIT_RED, red, night, alpha, s)
	_lens(canvas, housing_center, LENS_R * s, LIT_YELLOW, UNLIT_YELLOW, yellow, night, alpha, s)
	_lens(canvas, housing_center + Vector2(0, LENS_DY * s), LENS_R * s, LIT_GREEN, UNLIT_GREEN, green, night, alpha, s)
	if winter:
		var top := rect.position.y
		var cap := PackedVector2Array([Vector2(rect.position.x - 1.0 * s, top + 1.0 * s), Vector2(rect.end.x + 1.0 * s, top + 1.0 * s)])
		canvas.draw_polyline(cap, Color(SNOW, alpha), 4.5 * s, true)
		canvas.draw_circle(cap[0], 2.2 * s, Color(SNOW, alpha))
		canvas.draw_circle(cap[1], 2.2 * s, Color(SNOW, alpha))


## One lens: a muted dark disc while unlit, or a bright disc with a soft
## halo (stronger at night, so the signal reads crisply) and a specular dot.
static func _lens(canvas, center: Vector2, radius: float, lit_color: Color, unlit_color: Color, lit: bool, night: bool, alpha: float, s: float) -> void:
	if lit:
		canvas.draw_circle(center, radius * (2.8 if night else 2.2), Color(lit_color, (0.6 if night else 0.2) * alpha))
		canvas.draw_circle(center, radius, Color(lit_color, alpha))
		canvas.draw_circle(center + Vector2(-radius * 0.35, -radius * 0.35), radius * 0.32, Color(1, 1, 1, 0.85 * alpha))
	else:
		canvas.draw_circle(center, radius, Color(unlit_color, alpha))
		canvas.draw_arc(center, radius, 0, TAU, 24, Color(0, 0, 0, 0.25 * alpha), 1.2 * s, true)


static func _rounded(rect: Rect2, radius: float) -> PackedVector2Array:
	# Four corner arcs between the inset corners, one clockwise loop.
	var points := PackedVector2Array()
	var inset := [Vector2(rect.end.x - radius, rect.end.y - radius), Vector2(rect.position.x + radius, rect.end.y - radius), Vector2(rect.position.x + radius, rect.position.y + radius), Vector2(rect.end.x - radius, rect.position.y + radius)]
	var bases := [0.0, PI * 0.5, PI, PI * 1.5]
	for c in inset.size():
		for i in 4:
			points.append(inset[c] + Vector2.from_angle(bases[c] + PI * 0.5 * float(i) / 3.0) * radius)
	return points


static func _ellipse(center: Vector2, radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 12: points.append(center + Vector2(cos(TAU * i / 12.0) * radii.x, sin(TAU * i / 12.0) * radii.y))
	return points
