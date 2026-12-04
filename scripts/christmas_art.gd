extends RefCounted
## Vánoční kresba ve 2D: ozdobený smrk, teplý světelný řetěz, věneček a mašle na bedýnce.
## Jen tvar a barva; kdy se kreslí, říká stav světa (`christmas_active`). Všechno je deterministické,
## aby se prvky při překreslení nehýbaly. Volá se s plátnem `CanvasItem` nebo `BatchCanvas`.

const GREEN := Color("2f6b4a")
const GREEN_LIGHT := Color("41805a")
const GREEN_DARK := Color("235a3c")
const BAUBLES := [Color("d9534f"), Color("f2c14e"), Color("5b9bd5"), Color("f6f0e6"), Color("e07a5f")]
const BULBS := [Color("f6c35b"), Color("e8664f"), Color("fff0b3")]
const GLOW := Color(1.0, 0.86, 0.45, 0.22)
const RIBBON := Color("c94a3e")
const STAR := Color("f5c451")


## Button icon: a star on a soft halo. Off it is calm and muted; on it glows warm.
static func draw_button_icon(canvas, center: Vector2, on: bool, dark := false) -> void:
	if on:
		canvas.draw_circle(center, 26.0, Color(1.0, 0.84, 0.4, 0.32))
		canvas.draw_circle(center, 20.0, Color(1.0, 0.9, 0.55, 0.45))
	var points := PackedVector2Array()
	for i in 10:
		var radius := 17.0 if i % 2 == 0 else 7.5
		var angle := -PI * 0.5 + i * TAU / 10.0
		points.append(center + Vector2.from_angle(angle) * radius)
	var fill := STAR if on else (Color("8f9d86") if dark else Color("a9b89c"))
	canvas.draw_colored_polygon(points, fill)
	var outline := points.duplicate()
	outline.append(points[0])
	canvas.draw_polyline(outline, Color("9a6b1f") if on else Color(0.3, 0.36, 0.28, 0.6), 1.5, true)


## A decorated spruce standing on `base`, `height` tall. `seed` fixes its baubles.
## Lit in the evening: the baubles and the star glow.
static func spruce(canvas, base: Vector2, height: float, seed: int, lit := false) -> void:
	var h := height
	canvas.draw_rect(Rect2(base + Vector2(-0.05 * h, -0.14 * h), Vector2(0.1 * h, 0.14 * h)), Color("7a5a3f"))
	# Three overlapping tiers, the lowest widest.
	var tiers := [[-0.12, -0.42, 0.36], [-0.34, -0.66, 0.27], [-0.56, -0.92, 0.19]]
	for tier in tiers:
		var outer: PackedVector2Array = PackedVector2Array([base + Vector2(-tier[2] * h, tier[0] * h), base + Vector2(0, tier[1] * h), base + Vector2(tier[2] * h, tier[0] * h)])
		canvas.draw_colored_polygon(outer, GREEN)
		# A darker shadow on the right half, so the tiers read as boughs.
		canvas.draw_colored_polygon(PackedVector2Array([base + Vector2(0, tier[1] * h), base + Vector2(tier[2] * h, tier[0] * h), base + Vector2(0.02 * h, tier[0] * h)]), GREEN_DARK)
		canvas.draw_colored_polygon(PackedVector2Array([base + Vector2(-tier[2] * h * 0.7, tier[0] * h - 0.02 * h), base + Vector2(-0.05 * h, tier[1] * h * 0.92 + tier[0] * h * 0.08), base + Vector2(-0.02 * h, tier[0] * h - 0.02 * h)]), GREEN_LIGHT)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in 9:
		var tier: Array = tiers[i % 3]
		var y: float = lerpf(tier[1], tier[0], 0.25 + 0.6 * rng.randf()) * h
		var half: float = tier[2] * h * (1.0 - (y - tier[1] * h) / maxf(1.0, (tier[0] - tier[1]) * h) * 0.4) * 0.72
		var x: float = lerpf(-half, half, rng.randf())
		var at := base + Vector2(x, y)
		var radius := 0.035 * h
		if lit: canvas.draw_circle(at, radius * 2.6, Color(1.0, 0.9, 0.55, 0.22))
		canvas.draw_circle(at, radius, BAUBLES[i % BAUBLES.size()])
	var top := base + Vector2(0, -0.98 * h)
	if lit: canvas.draw_circle(top, 0.16 * h, Color(1.0, 0.9, 0.5, 0.25))
	var star := PackedVector2Array()
	for i in 10:
		var radius := 0.062 * h if i % 2 == 0 else 0.026 * h
		star.append(top + Vector2.from_angle(-PI * 0.5 + i * TAU / 10.0) * radius)
	canvas.draw_colored_polygon(star, STAR)


## A thin warm string of little bulbs hung from `a` to `b`, sagging by `sag`.
static func garland(canvas, a: Vector2, b: Vector2, sag: float, count: int, lit := false) -> void:
	var cord := PackedVector2Array()
	for i in 17:
		var t := i / 16.0
		cord.append(a.lerp(b, t) + Vector2(0, sag * 4.0 * t * (1.0 - t)))
	canvas.draw_polyline(cord, Color(0.25, 0.3, 0.26, 0.7), 1.0, true)
	for i in count:
		var t := (i + 0.5) / count
		var at := a.lerp(b, t) + Vector2(0, sag * 4.0 * t * (1.0 - t) + 2.0)
		if lit: canvas.draw_circle(at, 6.5, GLOW)
		canvas.draw_circle(at, 2.2, BULBS[i % BULBS.size()])


## A small wreath, a ring of green with three red berries.
static func wreath(canvas, centre: Vector2, radius: float, lit := false) -> void:
	for i in 12:
		var at := centre + Vector2.from_angle(i * TAU / 12.0) * radius
		canvas.draw_circle(at, radius * 0.32, GREEN_LIGHT if i % 2 == 0 else GREEN)
	if lit: canvas.draw_circle(centre, radius * 1.6, Color(1.0, 0.86, 0.45, 0.14))
	for i in 3:
		canvas.draw_circle(centre + Vector2.from_angle(PI * 0.6 + i * 0.7) * radius * 0.6, radius * 0.2, RIBBON)


## A gift ribbon and bow over a crate: a band each way and two loops on top.
static func gift_bow(canvas, rect: Rect2, ribbon := RIBBON) -> void:
	var band := rect.size.x * 0.16
	var mid := rect.get_center()
	canvas.draw_rect(Rect2(Vector2(mid.x - band * 0.5, rect.position.y), Vector2(band, rect.size.y)), ribbon)
	canvas.draw_rect(Rect2(Vector2(rect.position.x, mid.y - band * 0.5), Vector2(rect.size.x, band)), ribbon)
	var knot := Vector2(mid.x, rect.position.y)
	for side in [-1.0, 1.0]:
		var loop := PackedVector2Array()
		for i in 12:
			var angle := i * TAU / 12.0
			loop.append(knot + Vector2(side * rect.size.x * 0.22 + cos(angle) * rect.size.x * 0.16, -rect.size.y * 0.14 + sin(angle) * rect.size.y * 0.12))
		canvas.draw_colored_polygon(loop, ribbon)
	canvas.draw_circle(knot, band * 0.6, ribbon.darkened(0.2))


## Size of the 2D snowman against its full drawing (about 69 px to the top of the hat).
const SCALE := 0.55

## A snowman standing on `base`, about 38 px tall with the hat. `sway` leans the whole body around its
## feet (radians) and `hop` lifts the hat; both are live values set by a tap.
static func snowman(canvas, base: Vector2, sway := 0.0, hop := 0.0) -> void:
	var snow := Color("f4f8fb")
	var shade := Color("d3dfe8")
	var coal := Color("3b4248")
	var hat := Color("2d3440")
	# Every measure below is drawn at SCALE: the whole figure, hat included, is about 38 px tall.
	var k := SCALE
	var at := func(local: Vector2) -> Vector2: return base + (local * k).rotated(sway)
	var lift := Vector2(0, -hop * k)
	_ellipse(canvas, base + Vector2(1, 2) * k, Vector2(16, 4.5) * k, Color(0, 0, 0, 0.14))
	_ellipse(canvas, at.call(Vector2(0, -12)), Vector2(12.5, 12.5) * k, snow)
	_ellipse(canvas, at.call(Vector2(-4, -15)), Vector2(4.5, 3.2) * k, Color(1, 1, 1, 0.55))
	_ellipse(canvas, at.call(Vector2(0, -32)), Vector2(9.5, 9.5) * k, snow)
	_ellipse(canvas, at.call(Vector2(0, -49)), Vector2(7.8, 7.8) * k, snow)
	_ellipse(canvas, at.call(Vector2(3, -42)), Vector2(5.2, 4.5) * k, shade)
	# Scarf with a little bell, buttons and coal eyes.
	canvas.draw_polyline(PackedVector2Array([at.call(Vector2(-7, -40)), at.call(Vector2(0, -38)), at.call(Vector2(7, -40))]), RIBBON, maxf(2.0, 3.2 * k), true)
	canvas.draw_line(at.call(Vector2(3, -38)), at.call(Vector2(4.5, -33)), RIBBON, maxf(1.5, 2.4 * k), true)
	canvas.draw_circle(at.call(Vector2(4.8, -32)), maxf(1.2, 2.2 * k), BULBS[0])
	for y in [-28.0, -21.0]: canvas.draw_circle(at.call(Vector2(0, y)), maxf(0.9, 1.3 * k), coal)
	for x in [-3.0, 3.0]: canvas.draw_circle(at.call(Vector2(x, -51)), maxf(0.8, 1.2 * k), coal)
	# Carrot nose.
	canvas.draw_colored_polygon(PackedVector2Array([at.call(Vector2(0.5, -50)), at.call(Vector2(9, -48.5)), at.call(Vector2(0.5, -47.2))]), Color("e8833a"))
	# Top hat: a brim and a tall crown, lifted by `hop`.
	_ellipse(canvas, at.call(Vector2(0, -57)) + lift, Vector2(10, 2.6) * k, hat)
	canvas.draw_colored_polygon(PackedVector2Array([at.call(Vector2(-6, -57)) + lift, at.call(Vector2(-5, -69)) + lift, at.call(Vector2(5, -69)) + lift, at.call(Vector2(6, -57)) + lift]), hat)
	canvas.draw_line(at.call(Vector2(-5.5, -61)) + lift, at.call(Vector2(5.5, -61)) + lift, RIBBON, maxf(1.5, 2.2 * k), true)


## The same ellipse helper as the characters use (24 points).
static func _ellipse(canvas, center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 24: points.append(center + Vector2.from_angle(i * TAU / 24) * radius)
	canvas.draw_colored_polygon(points, color)
