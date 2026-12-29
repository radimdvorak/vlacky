extends RefCounted
## The mechanical railway signal in 2D ('Návěstidlo'), drawn as a
## front view like a picture of the real thing: the mast stands
## upright on the screen, the arm points horizontally to the side at
## STOP (red lamp) and rises about 45 degrees at GO (green lamp). The
## arm reaches away from the track — to the right when the track runs
## above or below the post. A post below the track would draw its
## mast up over the rails, so in 2D only, the drawn foot shifts out
## along the outward normal until the mast clears the bed (the 3D
## post and all rules keep the logical position). Snow in winter; the
## lamp glows in the evening and at night like the traffic lights.
const POST_H := 60.0
const ARM_LEN := 42.0
const ARM_W := 9.0
const LAMP_R := 7.0
const ARM_SECONDS := 0.4
## How far the drawn foot moves out when the post is below the track.
const DRAWN_EXTRA := 58.0
const SNOW := Color("f7f9f6")
const INK := Color("4a4640")
const RED := Color("c73e2e")
const RED_DARK := Color("9e2f23")
const WHITE := Color("f5efe2")
const STEEL := Color("6e6a61")
const LIT_RED := Color("ff3b30")
const LIT_GREEN := Color("2fd158")


## The foot as drawn in 2D: the logical post shifted out along the
## outward normal when the post stands below the track on screen
## (outward.y > 0), so the upright mast clears the ballast. One
## helper shared by drawing, the preview, the tap test and refusal.
static func drawn_foot(centre: Vector2, post: Vector2) -> Vector2:
	var outward := post - centre
	if outward.length_squared() < 0.000001: return post
	outward = outward.normalized()
	return post + outward * (DRAWN_EXTRA * maxf(outward.y, 0.0))


## The side the arm reaches to: away from the track. To the right
## when the track is above or below the post, left when the post is
## clearly west of it.
static func arm_side(centre: Vector2, post: Vector2) -> float:
	return -1.0 if post.x < centre.x - 2.0 else 1.0


## The arm tip from the pivot: horizontal at t = 0 (stop), raised
## about 45 degrees at t = 1 (go), always rising on the screen.
static func arm_tip(pivot: Vector2, side: float, t: float) -> Vector2:
	return pivot + Vector2(side, 0.0).rotated(-side * clampf(t, 0.0, 1.0) * PI * 0.25) * ARM_LEN


## The drawn mast segment (foot to pivot) and arm segment (pivot to
## tip) as local geometry from a mark's centre/post: the tap test
## (rail_signals.gd) shares this so the whole picture is hittable.
static func segments(mark: Dictionary, t: float) -> Array:
	var centre: Vector2 = mark.get("centre", mark.get("position", Vector2.ZERO))
	# Evaluator records carry "post", published marks carry "position".
	var post: Vector2 = mark.get("position", mark.get("post", centre))
	var foot := drawn_foot(centre, post)
	var pivot := foot + Vector2(0, -POST_H)
	return [foot, pivot, arm_tip(pivot, arm_side(centre, post), t)]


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


## Toolbar pictogram: the upright mast with a raised green arm.
static func draw_icon(canvas, center: Vector2, scale := 1.0) -> void:
	var base := center + Vector2(0, 22.0 * scale)
	var pivot := base + Vector2(0, -POST_H * 0.72 * scale)
	var tip := arm_tip(pivot, 1.0, 1.0) * 1.0
	tip = pivot + (tip - pivot) * scale
	canvas.draw_line(base, pivot, STEEL, 4.0 * scale, true)
	for i in 4:
		var y := lerpf(base.y - 5.0 * scale, pivot.y + 3.0 * scale, float(i) / 3.0)
		canvas.draw_line(Vector2(base.x - 3.4 * scale, y), Vector2(base.x + 3.4 * scale, y), Color(WHITE if i % 2 == 0 else RED), 6.0 * scale, true)
	canvas.draw_line(pivot, tip, RED, 8.0 * scale, true)
	canvas.draw_line(pivot + (tip - pivot) * 0.55, pivot + (tip - pivot) * 0.8, WHITE, 8.0 * scale, true)
	canvas.draw_circle(pivot, LAMP_R * 0.9 * scale, LIT_GREEN)
	canvas.draw_arc(pivot, LAMP_R * 0.9 * scale, 0, TAU, 20, INK, 1.8 * scale, true)


## The placement preview: the signal as it would draw at the
## proposed post (drawn foot included) and an arrow along the
## direction it would be valid for. An invalid place adds the usual
## red ring and cross.
static func draw_preview(canvas, plan: Dictionary, winter := false, night := false, alpha := 0.78) -> void:
	if plan.is_empty() or not plan.has("post"): return
	var post: Vector2 = plan.post
	var heading: Vector2 = plan.get("heading", Vector2.RIGHT)
	var valid: bool = bool(plan.get("valid", false))
	var mark := {"position": post, "centre": plan.get("centre", post), "heading": heading}
	draw_signal(canvas, mark, 0.0, winter, night, alpha)
	var centre: Vector2 = plan.get("centre", post)
	var from := centre + heading * 14.0
	var to := centre + heading * 58.0
	var ink := Color("2f7d4f") if valid else Color("c75b47")
	canvas.draw_line(from, to, Color(ink, alpha), 4.5, true)
	var head := heading.rotated(0.5)
	canvas.draw_line(to, to - head * 13.0, Color(ink, alpha), 4.5, true)
	canvas.draw_line(to, to - heading.rotated(-0.5) * 13.0, Color(ink, alpha), 4.5, true)
	if not valid:
		var foot := drawn_foot(centre, post)
		canvas.draw_arc(foot + Vector2(0, -POST_H * 0.5), 34.0, 0, TAU, 36, Color("e0654f", 0.9 * alpha), 4.5, true)
		canvas.draw_line(foot + Vector2(-20, -POST_H - 14), foot + Vector2(20, -POST_H + 22), Color("e0654f", 0.9 * alpha), 4.0, true)


## One placed signal as a front view: `mark` carries "position" (the
## logical post foot, as in 3D), "centre" (the track point) and
## "heading". `green_t` is the arm position from arm_t: the lamp
## follows the aspect, the arm eases towards it.
static func draw_signal(canvas, mark: Dictionary, green_t: float, winter := false, night := false, alpha := 1.0) -> void:
	var segs := segments(mark, green_t)
	var foot: Vector2 = segs[0]
	var pivot: Vector2 = segs[1]
	var tip: Vector2 = segs[2]
	var green := green_t >= 0.5
	# Soft shadow at the foot, then the striped mast standing upright.
	canvas.draw_colored_polygon(_ellipse(foot + Vector2(3, 2), Vector2(10, 3.4)), Color(0, 0, 0, 0.16 * alpha))
	canvas.draw_line(foot + Vector2(0, 5), Vector2(foot.x - 4.0, foot.y - 9), Color(INK, alpha), 7.0, true)
	canvas.draw_line(foot, pivot, Color(STEEL, alpha), 5.0, true)
	for i in 6:
		var y := lerpf(foot.y - 7.0, pivot.y + 5.0, float(i) / 5.0)
		canvas.draw_line(Vector2(foot.x - 3.2, y), Vector2(foot.x + 3.2, y), Color(WHITE if i % 2 == 0 else RED, alpha), 6.4, true)
	# The arm reaches sideways away from the track, with its one
	# white stripe near the tip and a counterweight behind the pivot.
	var arm_dir := (tip - pivot).normalized()
	canvas.draw_line(pivot, tip, Color(RED_DARK, alpha), ARM_W + 2.6, true)
	canvas.draw_line(pivot, tip, Color(RED, alpha), ARM_W, true)
	canvas.draw_line(pivot + arm_dir * ARM_LEN * 0.58, pivot + arm_dir * ARM_LEN * 0.82, Color(WHITE, alpha), ARM_W, true)
	canvas.draw_circle(tip, ARM_W * 0.5, Color(RED, alpha))
	canvas.draw_line(pivot, pivot - arm_dir * 10.0, Color(INK, alpha), 4.4, true)
	canvas.draw_circle(pivot - arm_dir * 11.0, 3.6, Color(INK, alpha))
	# The lamp at the pivot, glowing like a traffic light lens after
	# dark so the night palette cannot dull it.
	var lamp := LIT_GREEN if green else LIT_RED
	if night:
		canvas.draw_circle(pivot, LAMP_R * 3.1, Color(lamp, 0.5 * alpha))
		canvas.draw_circle(pivot, LAMP_R * 2.0, Color(lamp, 0.65 * alpha))
	elif green_t > 0.02 and green_t < 0.98:
		canvas.draw_circle(pivot, LAMP_R * 1.8, Color(lamp, 0.25 * alpha))
	canvas.draw_circle(pivot, LAMP_R + 1.6, Color(INK, alpha))
	canvas.draw_circle(pivot, LAMP_R, Color(lamp, alpha))
	canvas.draw_circle(pivot + Vector2(-LAMP_R * 0.35, -LAMP_R * 0.35), LAMP_R * 0.34, Color(1, 1, 1, 0.9 * alpha))
	if winter:
		var top := pivot + Vector2(0, -LAMP_R - 3.0)
		canvas.draw_line(top + Vector2(-8, 0), top + Vector2(8, 0), Color(SNOW, alpha), 5.0, true)
		var up := arm_dir.rotated(-PI / 2.0)
		if up.y > 0.0: up = -up
		canvas.draw_line(pivot + up * (ARM_W * 0.5 + 1.5), tip + up * (ARM_W * 0.5 + 1.5), Color(SNOW, alpha * 0.8), 3.4, true)
		canvas.draw_line(Vector2(foot.x - 5.0, foot.y - 8.0), Vector2(foot.x + 5.0, foot.y - 8.0), Color(SNOW, alpha * 0.75), 3.6, true)


static func _ellipse(center: Vector2, radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 12: points.append(center + Vector2(cos(TAU * i / 12.0) * radii.x, sin(TAU * i / 12.0) * radii.y))
	return points
