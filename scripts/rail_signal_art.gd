extends RefCounted
## The mechanical railway signal in 2D ('Návěstidlo'): a slim mast with
## white and red stripes, a red arm with one white stripe at the top
## and a small round lamp at the pivot. Arm horizontal + red lamp =
## stop, arm raised about 45 degrees + green lamp = go. Snow in
## winter; the lamp glows in the evening and at night. This module
## only draws (and measures the arm animation); the live aspect comes
## from rail_signals.gd through WorldState.rail_signal_aspects.
const POST_H := 46.0
const ARM_LEN := 34.0
const ARM_W := 7.0
const LAMP_R := 5.2
const ARM_SECONDS := 0.4
const SNOW := Color("f7f9f6")
const INK := Color("4a4640")
const RED := Color("c73e2e")
const RED_DARK := Color("9e2f23")
const WHITE := Color("f5efe2")
const STEEL := Color("6e6a61")
const LIT_RED := Color("ff3b30")
const LIT_GREEN := Color("2fd158")


## The arm position 0..1 (0 = horizontal/stop, 1 = raised/go) of a
## live aspect entry at simulation time `now`: eased over ARM_SECONDS
## from the aspect it replaced.
static func arm_t(live: Dictionary, now: float) -> float:
	var from := 1.0 if bool(live.get("from_green", false)) else 0.0
	var to := 1.0 if bool(live.get("green", false)) else 0.0
	if from == to: return to
	var p := clampf((now - float(live.get("changed_at", -10.0))) / ARM_SECONDS, 0.0, 1.0)
	p = p * p * (3.0 - 2.0 * p)
	return lerpf(from, to, p)


## Toolbar pictogram: the mast with a raised green arm, centred.
static func draw_icon(canvas, center: Vector2, scale := 1.0) -> void:
	var base := center + Vector2(0, 20.0 * scale)
	var heading := Vector2.RIGHT
	var left := heading.rotated(-PI / 2.0)
	var pivot := base + Vector2(0, -POST_H * scale)
	var tip := pivot + left.rotated(-PI * 0.25) * ARM_LEN * scale + Vector2(ARM_LEN * 0.35, -2.0) * scale
	canvas.draw_line(base, pivot, STEEL, 3.5 * scale, true)
	canvas.draw_line(pivot, tip, RED, 7.0 * scale, true)
	canvas.draw_line(pivot + (tip - pivot) * 0.55, pivot + (tip - pivot) * 0.8, WHITE, 7.0 * scale, true)
	canvas.draw_circle(pivot, LAMP_R * scale, LIT_GREEN)
	canvas.draw_arc(pivot, LAMP_R * scale, 0, TAU, 20, INK, 1.6 * scale, true)


## The placement preview: the signal at the proposed post and an
## arrow along the direction it would be valid for. An invalid place
## draws the signal with a warm-red ring and cross (the usual red).
static func draw_preview(canvas, plan: Dictionary, winter := false, night := false, alpha := 0.75) -> void:
	if plan.is_empty() or not plan.has("post"): return
	var post: Vector2 = plan.post
	var heading: Vector2 = plan.get("heading", Vector2.RIGHT)
	var valid: bool = bool(plan.get("valid", false))
	var mark := {"position": post, "heading": heading}
	draw_signal(canvas, mark, 0.0, winter, night, alpha)
	var centre: Vector2 = plan.get("centre", post)
	var from := centre + heading * 14.0
	var to := centre + heading * 58.0
	var ink := Color("2f7d4f") if valid else Color("c75b47")
	canvas.draw_line(from, to, Color(ink, alpha), 4.0, true)
	var head := heading.rotated(0.5)
	canvas.draw_line(to, to - head * 13.0, Color(ink, alpha), 4.0, true)
	canvas.draw_line(to, to - heading.rotated(-0.5) * 13.0, Color(ink, alpha), 4.0, true)
	if not valid:
		canvas.draw_arc(post + Vector2(0, -POST_H * 0.5), 30.0, 0, TAU, 36, Color("e0654f", 0.9 * alpha), 4.0, true)


## One placed signal: `mark` carries "position" (the post's foot) and
## "heading" (the direction of travel it is valid for); `green_t` is
## the arm position from arm_t (the lamp follows the aspect, the arm
## eases towards it).
static func draw_signal(canvas, mark: Dictionary, green_t: float, winter := false, night := false, alpha := 1.0) -> void:
	var base: Vector2 = mark.get("position", Vector2.ZERO)
	var heading: Vector2 = mark.get("heading", Vector2.RIGHT)
	if heading.length_squared() < 0.000001: heading = Vector2.RIGHT
	heading = heading.normalized()
	var green := green_t >= 0.5
	# Soft shadow clear of the ballast, then the striped mast.
	canvas.draw_colored_polygon(_ellipse(base + Vector2(3, 2), Vector2(9, 3.2)), Color(0, 0, 0, 0.16 * alpha))
	var pivot := base + Vector2(0, -POST_H)
	canvas.draw_line(base + Vector2(0, 6), Vector2(base.x - 3.0, base.y - 8), Color(INK, alpha), 6.0, true)
	canvas.draw_line(base, pivot, Color(STEEL, alpha), 4.2, true)
	for i in 4:
		var y := lerpf(base.y - 6.0, pivot.y + 4.0, float(i) / 3.0)
		canvas.draw_line(Vector2(base.x - 2.6, y), Vector2(base.x + 2.6, y), Color(WHITE if i % 2 == 0 else RED, alpha), 5.2, true)
	# The arm reaches from the pivot towards the track (the driver's
	# left) and raises about 45 degrees for go.
	var left := heading.rotated(-PI / 2.0)
	var arm_dir := left.rotated(-green_t * PI * 0.25)
	var tip := pivot + arm_dir * ARM_LEN
	canvas.draw_line(pivot, tip, Color(RED_DARK, alpha), ARM_W + 2.4, true)
	canvas.draw_line(pivot, tip, Color(RED, alpha), ARM_W, true)
	var stripe_a := pivot + arm_dir * ARM_LEN * 0.58
	var stripe_b := pivot + arm_dir * ARM_LEN * 0.82
	canvas.draw_line(stripe_a, stripe_b, Color(WHITE, alpha), ARM_W, true)
	canvas.draw_circle(tip, ARM_W * 0.5, Color(RED, alpha))
	# A small counterweight tail opposite the arm.
	canvas.draw_line(pivot, pivot - arm_dir * 9.0, Color(INK, alpha), 4.0, true)
	canvas.draw_circle(pivot - arm_dir * 10.0, 3.2, Color(INK, alpha))
	# The lamp at the pivot: red for stop, green for go, glowing after dark.
	var lamp := LIT_GREEN if green else LIT_RED
	if night:
		canvas.draw_circle(pivot, LAMP_R * (2.7 if green else 2.5), Color(lamp, 0.55 * alpha))
	elif green_t > 0.02 and green_t < 0.98:
		canvas.draw_circle(pivot, LAMP_R * 1.7, Color(lamp, 0.25 * alpha))
	canvas.draw_circle(pivot, LAMP_R, Color(lamp, alpha))
	canvas.draw_circle(pivot + Vector2(-LAMP_R * 0.35, -LAMP_R * 0.35), LAMP_R * 0.32, Color(1, 1, 1, 0.85 * alpha))
	canvas.draw_arc(pivot, LAMP_R, 0, TAU, 24, Color(INK, alpha), 1.6, true)
	if winter:
		var cap := PackedVector2Array([Vector2(base.x - 4.5, pivot.y - 3.5), Vector2(base.x + 4.5, pivot.y - 3.5)])
		canvas.draw_polyline(cap, Color(SNOW, alpha), 4.0, true)
		canvas.draw_circle(cap[0], 2.0, Color(SNOW, alpha))
		canvas.draw_circle(cap[1], 2.0, Color(SNOW, alpha))
		canvas.draw_line(pivot, tip, Color(SNOW, alpha * 0.55), 2.2, true)


static func _ellipse(center: Vector2, radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 12: points.append(center + Vector2(cos(TAU * i / 12.0) * radii.x, sin(TAU * i / 12.0) * radii.y))
	return points
