extends RefCounted
## Top-down look of the approved sailboat, shared by the map and the placement
## preview. Local +X is the bow, as in the 3D model. Sizes are map units.
## Benchmark A/B and test counters live here, in a plain RefCounted script: static
## state on the Node script kept its script graph alive at exit in the headless
## view suite (same reason as PlaygroundArt).
static var skip_culled_draws := true
static var skipped_draws := 0
static var drawn := 0

const LENGTH := 79.0
const HALF_WIDTH := 18.0
## Radius of the whole hull, used to keep it clear of the bank.
const HULL_RADIUS := 43.5
const HULL := Color("9d4c3c")
const HULL_DARK := Color("793c30")
const RIM := Color("cda371")
const DECK := Color("bc8d5e")
const SAIL := Color("fff0ca")
const SAIL_SHADE := Color("e8d4aa")
const SAIL_EDGE := Color("fff3d4")
const SNOW := Color("ebf1ed")
const INK := Color("3c4a49")
const BADGE := Color("fff6df")

# Outline of the hull in world units, the same one the 3D model extrudes.
const OUTLINE := [
	Vector2(-0.73, -0.23), Vector2(-0.60, -0.32), Vector2(-0.28, -0.36),
	Vector2(0.10, -0.35), Vector2(0.36, -0.30), Vector2(0.61, -0.19),
	Vector2(0.78, -0.066), Vector2(0.85, 0), Vector2(0.78, 0.066),
	Vector2(0.61, 0.19), Vector2(0.36, 0.30), Vector2(0.10, 0.35),
	Vector2(-0.28, 0.36), Vector2(-0.60, 0.32), Vector2(-0.73, 0.23)
]
const SCALE := 50.0


## Separating axes of the convex hull drawn below. The broad phase avoids the
## projection work for boats that could not touch in any orientation.
static func hulls_overlap(a: Vector2, heading_a: float, b: Vector2, heading_b: float) -> bool:
	if a.distance_squared_to(b) >= 4.0 * HULL_RADIUS * HULL_RADIUS: return false
	return not _separated(a, heading_a, b, heading_b) and not _separated(b, heading_b, a, heading_a)


static func _separated(a: Vector2, heading_a: float, b: Vector2, heading_b: float) -> bool:
	var offset := (b - a).rotated(-heading_a) / SCALE
	var forward := Vector2.from_angle(heading_b - heading_a)
	var side := Vector2(-forward.y, forward.x)
	for i in OUTLINE.size():
		var start: Vector2 = OUTLINE[i]
		var edge: Vector2 = OUTLINE[(i + 1) % OUTLINE.size()] - start
		var normal := Vector2(edge.y, -edge.x)
		var outer := start.dot(normal)
		var projected_offset := offset.dot(normal)
		var axis := Vector2(forward.dot(normal), side.dot(normal))
		var outside := true
		for vertex: Vector2 in OUTLINE:
			if vertex.dot(axis) + projected_offset < outer:
				outside = false
				break
		if outside: return true
	return false


## The boat itself; the caller has already turned the canvas to its heading.
static func draw_hull(canvas: CanvasItem, winter := false) -> void:
	var hull := PackedVector2Array()
	var rim := PackedVector2Array()
	for point in OUTLINE:
		hull.append(point * SCALE)
		rim.append(point * SCALE * 0.88)
	canvas.draw_colored_polygon(hull, HULL if not winter else HULL.lightened(0.08))
	canvas.draw_polyline(_closed(hull), RIM if not winter else SNOW, 2.2, true)
	canvas.draw_colored_polygon(rim, DECK if not winter else SNOW)
	# The bench across the stern, where a passenger sits in 3D.
	canvas.draw_rect(Rect2(-21, -10, 12, 20), RIM if not winter else SNOW)
	canvas.draw_rect(Rect2(-19.5, -8.5, 9, 17), DECK.lightened(0.18) if not winter else SNOW.darkened(0.03))
	# The sail is a foresail: a pale triangle in front of the mast, over the bow.
	var sail := PackedVector2Array([Vector2(33, 1), Vector2(2, -17), Vector2(6, 15)])
	canvas.draw_colored_polygon(sail, SAIL if not winter else SNOW)
	var edge := PackedVector2Array([Vector2(6, 15), Vector2(-6, 15), Vector2(2, -17)])
	canvas.draw_colored_polygon(edge, SAIL_SHADE if not winter else SNOW.darkened(0.06))
	canvas.draw_polyline(_closed(sail), SAIL_EDGE if not winter else SNOW.darkened(0.1), 1.6, true)
	# The mast, a small dark step where the sail is lashed.
	canvas.draw_circle(Vector2(4, 0), 3.4, HULL_DARK)
	canvas.draw_circle(Vector2(4, 0), 2.0, RIM)


## Anchor for waiting, two short waves for sailing, hourglass while waiting in traffic.
## Drawn upright above the boat.
static func draw_mode(canvas: CanvasItem, mode: String, alpha := 1.0) -> void:
	var centre := Vector2(0, -34)
	canvas.draw_circle(centre, 13, Color(BADGE, alpha * 0.95))
	canvas.draw_circle(centre, 13, Color(INK, alpha * 0.25))
	var ink := Color(INK, alpha)
	if mode == "sail":
		for row in [-3.5, 3.5]:
			var line := PackedVector2Array()
			for step in 9:
				var x := -6.0 + step * 1.5
				line.append(centre + Vector2(x, row + sin(step * 1.4) * 1.4))
			canvas.draw_polyline(line, ink, 1.9, true)
		return
	if mode == "hourglass":
		# Hourglass: top and bottom caps, tapered waist and settled sand.
		canvas.draw_line(centre + Vector2(-5.5, -6.5), centre + Vector2(5.5, -6.5), ink, 2.0, true)
		canvas.draw_line(centre + Vector2(-5.5, 6.5), centre + Vector2(5.5, 6.5), ink, 2.0, true)
		for side in [-1.0, 1.0]:
			canvas.draw_line(centre + Vector2(side * 4.2, -6.5), centre + Vector2(side * 4.2, -4.0), ink, 1.8, true)
			canvas.draw_line(centre + Vector2(side * 4.2, -4.0), centre + Vector2(side * 0.7, 0.0), ink, 1.8, true)
			canvas.draw_line(centre + Vector2(side * 0.7, 0.0), centre + Vector2(side * 4.2, 4.0), ink, 1.8, true)
			canvas.draw_line(centre + Vector2(side * 4.2, 4.0), centre + Vector2(side * 4.2, 6.5), ink, 1.8, true)
		canvas.draw_line(centre + Vector2(-2.6, 5.2), centre + Vector2(2.6, 5.2), ink, 1.9, true)
		canvas.draw_line(centre + Vector2(-1.4, 3.8), centre + Vector2(1.4, 3.8), ink, 1.7, true)
		canvas.draw_line(centre + Vector2(-1.8, -4.2), centre + Vector2(1.8, -4.2), ink, 1.6, true)
		return
	# Anchor: a stock, a shank and a curved crown.
	canvas.draw_line(centre + Vector2(-5, -4), centre + Vector2(5, -4), ink, 1.9, true)
	canvas.draw_line(centre + Vector2(0, -7), centre + Vector2(0, 4), ink, 2.1, true)
	var crown := PackedVector2Array()
	for step in 11:
		var angle := PI * 0.15 + PI * 0.7 * step / 10.0
		crown.append(centre + Vector2(cos(angle) * 6.0, sin(angle) * 6.0 + 3.0))
	canvas.draw_polyline(crown, ink, 1.9, true)


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := points.duplicate()
	result.append(points[0])
	return result
