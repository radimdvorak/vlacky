extends RefCounted
## A passing pool (tůňka) on a stream: a local widening of the water, where two sailboats
## pass each other, each on its own side. The water widens smoothly from the stream
## width at both ends to a pool wide enough for two hulls; lily pads and reeds sit at the
## bank. Shared by the 2D map (the streams draw it) and the placement preview.

const StreamNetwork := preload("res://scripts/stream_network.gd")
const WATER_HALF := 20.0
## Half the pool's water across at its middle: two hulls (36 each) with room between.
const POOL_HALF_WIDTH := 62.0
const SHOULDER_END := StreamNetwork.POOL_SHOULDER
const BANK_GROW := 6.0
const STEP := 4.0
const BANK := Color("b5bd96")
const BANK_WINTER := Color("d1ded5")
const WATER := Color("8fbcc5")
const DEEP := Color("6fa7b3")
const LILY := Color("7fae6b")
const LILY_DARK := Color("5b8f58")
const FLOWER := Color("f2b6c7")
const LEAF := Color("c98f4a")
const REED := Color("6f8a52")
const REED_TIP := Color("9a7b4b")
const ICE := Color("d3e8f1")


## Half the water across the stream at distance `s` along the pool from its centre.
static func half_width(s: float) -> float:
	var taper := smoothstep(StreamNetwork.POOL_HALF + 24.0, SHOULDER_END, absf(s))
	return lerpf(POOL_HALF_WIDTH, WATER_HALF, taper)


static func tangent_at(course: Dictionary, s: float) -> Vector2:
	return StreamNetwork.lane_tangent(course.points, course.arcs, float(course.u) + s)


static func point_at(course: Dictionary, s: float, width: float) -> Vector2:
	var tangent := tangent_at(course, s)
	var normal := Vector2(-tangent.y, tangent.x)
	return StreamNetwork.point_on(course.points, course.arcs, float(course.u) + s) + normal * width


## The banks and both water layers follow the same arc as the passing lanes.
static func outline(course: Dictionary, grow := 0.0) -> PackedVector2Array:
	if course.is_empty(): return PackedVector2Array()
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	var start := maxf(-SHOULDER_END, -float(course.u))
	var finish := minf(SHOULDER_END, float(course.arcs[-1]) - float(course.u))
	var divisions := maxi(1, ceili((finish - start) / STEP))
	for i in range(divisions + 1):
		var s := lerpf(start, finish, float(i) / divisions)
		var w := half_width(s) + grow
		upper.append(point_at(course, s, w))
		lower.append(point_at(course, s, -w))
	lower.reverse()
	upper.append_array(lower)
	if Geometry2D.triangulate_polygon(upper).is_empty():
		# Old saves can contain a pond on a bend tighter than its bank width.
		var hull := Geometry2D.convex_hull(upper)
		return hull.slice(0, hull.size() - 1)
	return upper


## The part of a deck over a pond includes its width and the footing below it.
static func deck_overlaps(bank: PackedVector2Array, points: PackedVector2Array, half_width: float) -> bool:
	if bank.is_empty() or points.size() < 2: return false
	if not _bounds(bank).grow(half_width).intersects(_bounds(points), true): return false
	for outline in Geometry2D.offset_polygon(bank, half_width):
		if not Geometry2D.intersect_polyline_with_polygon(points, outline).is_empty(): return true
	return false


static func _bounds(points: PackedVector2Array) -> Rect2:
	var rect := Rect2(points[0], Vector2.ZERO)
	for point in points: rect = rect.expand(point)
	return rect


## The pool's floor of water: a narrower shape inside the shallows.
static func deep_outline(course: Dictionary) -> PackedVector2Array:
	return outline(course, -7.0)


## Lily pads, flowers or fallen leaves on the water and reeds at the banks, all placed
## deterministically from the centre, so the same pool looks the same in 2D and 3D.
static func decorations(centre: Vector2) -> Array:
	var seed_value := int(absf(centre.x) * 7.0 + absf(centre.y) * 13.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pads: Array = []
	for i in 3:
		var s: float = lerpf(-34.0, 38.0, (i + 0.5) / 3.0) + rng.randf_range(-4.0, 4.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		pads.append({"s": s, "w": half_width(s) * rng.randf_range(0.85, 0.90) * side, "flower": i == 1})
	var reeds: Array = []
	for end: float in [-1.0, 1.0]:
		for k in 3:
			var s: float = end * (StreamNetwork.POOL_HALF - 6.0 - 4.0 * k)
			reeds.append({"s": s, "w": half_width(s) + 4.0 + k * 2.0, "lean": rng.randf_range(-3.0, 3.0), "height": rng.randf_range(16.0, 24.0)})
	return [pads, reeds]


## The pool in a 2D canvas. `season` decides the colours; `leaves` lays fallen leaves in autumn.
static func draw(canvas, course: Dictionary, centre: Vector2, season: String) -> void:
	var winter := season == "winter"
	canvas.draw_colored_polygon(outline(course, BANK_GROW), BANK_WINTER if winter else BANK)
	canvas.draw_colored_polygon(outline(course), ICE if winter else WATER)
	if not winter: canvas.draw_colored_polygon(deep_outline(course), DEEP)
	var decor := decorations(centre)
	for reed in decor[1]:
		var tangent := tangent_at(course, reed.s)
		var normal := Vector2(-tangent.y, tangent.x)
		var base := point_at(course, reed.s, reed.w)
		var top: Vector2 = base + Vector2(reed.lean, -reed.height * 0.5 * 1.0) + normal * reed.w * 0.05
		canvas.draw_line(base, top, REED_TIP if season == "autumn" else REED, 2.0, true)
		canvas.draw_line(base + tangent * 3.0, top + tangent * 2.0, REED, 1.6, true)
	if winter: return
	for pad in decor[0]:
		var tangent := tangent_at(course, pad.s)
		var normal := Vector2(-tangent.y, tangent.x)
		var at := point_at(course, pad.s, pad.w)
		if season == "autumn":
			canvas.draw_colored_polygon(_ellipse(at, Vector2(5.0, 3.0), tangent), LEAF)
			canvas.draw_colored_polygon(_ellipse(at + tangent * 7.0 - normal * 3.0, Vector2(3.5, 2.2), tangent), Color(LEAF, 0.85))
		else:
			canvas.draw_colored_polygon(_ellipse(at, Vector2(7.0, 4.6), tangent), LILY if season != "winter" else LILY_DARK)
			canvas.draw_line(at, at + tangent * 6.0, LILY_DARK, 1.0, true)
			if pad.flower: canvas.draw_circle(at + Vector2(1.5, -1.0), 2.4, FLOWER)


## An ellipse of `radius` lying along the tangent, as a polygon in world coordinates.
static func _ellipse(centre: Vector2, radius: Vector2, tangent: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var normal := Vector2(-tangent.y, tangent.x)
	for i in 14:
		var angle := TAU * i / 14.0
		points.append(centre + tangent * cos(angle) * radius.x + normal * sin(angle) * radius.y)
	return points
