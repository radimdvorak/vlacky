extends RefCounted
## A road stroke: segment decks plus round outer joins, all in one mesh.
## Unlike unconnected rectangles, joins also cover short and reversing bends.
const JOIN_STEP := PI / 12.0


static func append(surface: SurfaceTool, samples: PackedVector3Array, half_width: float) -> void:
	var points := PackedVector3Array()
	for p in samples:
		if not points.is_empty() and Vector2(p.x - points[-1].x, p.z - points[-1].z).length_squared() < 0.00000001:
			points[-1] = p
		else: points.append(p)
	if points.size() < 2 or half_width <= 0.0: return
	var directions := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var direction := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		directions.append(direction)
		var across := Vector3(-direction.z, 0, direction.x)
		var side := across * half_width
		var normal := across.cross(b - a).normalized()
		normals.append(normal)
		for v in [a - side, b - side, b + side, a - side, b + side, a + side]:
			surface.set_normal(normal)
			surface.add_vertex(v)
	for i in range(1, points.size() - 1):
		_join(surface, points[i], directions[i - 1], directions[i], half_width, _join_normal(normals[i - 1], normals[i]))
	if points[0].is_equal_approx(points[-1]):
		_join(surface, points[0], directions[-1], directions[0], half_width, _join_normal(normals[-1], normals[0]))


## The same stroke with its own half width at every sample (a shoulder that narrows to
## nothing where the road rises onto a bridge): rectangles between neighbouring samples that
## taper from one width to the next, and the same round outer joins as `append` at the width of
## the sample they sit on, including the join that closes a loop.
static func append_tapered(surface: SurfaceTool, samples: PackedVector3Array, half_widths: PackedFloat32Array) -> void:
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in samples.size():
		var p := samples[i]
		if not points.is_empty() and Vector2(p.x - points[-1].x, p.z - points[-1].z).length_squared() < 0.00000001:
			points[-1] = p
			widths[-1] = half_widths[i]
		else:
			points.append(p)
			widths.append(half_widths[i])
	if points.size() < 2: return
	var directions := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var direction := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		directions.append(direction)
		var across := Vector3(-direction.z, 0, direction.x)
		var normal := across.cross(b - a).normalized()
		normals.append(normal)
		var wa := widths[i - 1]
		var wb := widths[i]
		for v in [a - across * wa, b - across * wb, b + across * wb, a - across * wa, b + across * wb, a + across * wa]:
			surface.set_normal(normal)
			surface.add_vertex(v)
	for i in range(1, points.size() - 1):
		_join(surface, points[i], directions[i - 1], directions[i], widths[i], _join_normal(normals[i - 1], normals[i]))
	if points[0].is_equal_approx(points[-1]):
		_join(surface, points[0], directions[-1], directions[0], widths[0], _join_normal(normals[-1], normals[0]))


## A join on a ramp shades like the decks it connects: their average normal.
static func _join_normal(incoming: Vector3, outgoing: Vector3) -> Vector3:
	var sum := incoming + outgoing
	return sum.normalized() if sum.length_squared() > 0.000001 else Vector3.UP


static func _join(surface: SurfaceTool, center: Vector3, incoming: Vector3, outgoing: Vector3, width: float,
		normal := Vector3.UP) -> void:
	var a := Vector2(incoming.x, incoming.z)
	var b := Vector2(outgoing.x, outgoing.z)
	var turn := a.angle_to(b)
	var rim := _rim(a, b, width)
	for i in rim.size() - 1:
		var first := center + Vector3(rim[i].x, 0, rim[i].y)
		var second := center + Vector3(rim[i + 1].x, 0, rim[i + 1].y)
		# Godot's upward-facing winding, also when the road turns right.
		for v in [center, first if turn > 0 else second, second if turn > 0 else first]:
			surface.set_normal(normal)
			surface.add_vertex(v)


## The outer edge of the round join between two directions, from the middle of
## the stroke; empty where the decks need none.
static func _rim(incoming: Vector2, outgoing: Vector2, width: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	var turn := incoming.angle_to(outgoing)
	if absf(turn) < 0.000001: return result
	# The inner rectangles already overlap. Only the outer wedge needs filling.
	var outside := Vector2(-incoming.y, incoming.x).normalized() * -signf(turn) * width
	var steps := maxi(1, ceili(absf(turn) / JOIN_STEP))
	for i in steps + 1: result.append(outside.rotated(turn * i / steps))
	return result


## The plan of the deck `append` makes from `a` to `b`, for what is laid on it or
## kept off it.
static func deck_plan(a: Vector2, b: Vector2, half_width: float) -> PackedVector2Array:
	var side := (b - a).orthogonal().normalized() * half_width
	return PackedVector2Array([a - side, b - side, b + side, a + side])


## The plan of the round join `append` makes at `center` between the decks running
## along `incoming` and `outgoing`; empty where it makes none.
static func join_plan(center: Vector2, incoming: Vector2, outgoing: Vector2, half_width: float) -> PackedVector2Array:
	var rim := _rim(incoming, outgoing, half_width)
	if rim.is_empty(): return rim
	var result := PackedVector2Array([center])
	for p in rim: result.append(center + p)
	return result


## The part of a convex polygon on the side of the line through `on` that
## `normal` points to; empty when nothing of it lies there.
static func clip(piece: PackedVector2Array, on: Vector2, normal: Vector2) -> PackedVector2Array:
	var inside := false
	var outside := false
	for p in piece:
		var side := (p - on).dot(normal)
		inside = inside or side > 0.01
		outside = outside or side < -0.01
	if not inside: return PackedVector2Array()
	if not outside: return piece
	var result := PackedVector2Array()
	for i in piece.size():
		var a := piece[i]
		var b := piece[(i + 1) % piece.size()]
		var from := (a - on).dot(normal)
		var to := (b - on).dot(normal)
		if from >= 0.0: result.append(a)
		if from * to < 0.0: result.append(a.lerp(b, from / (from - to)))
	return result


## The inward half-planes of a convex polygon, as [point, normal] pairs; work
## them out once for a polygon that cuts many others.
static func edges_of(plan: PackedVector2Array) -> PackedVector2Array:
	# The inward side follows from the winding, measured from a corner: the join
	# of a nearly straight way is thinner than 32-bit floats can place a centre in.
	var winding := 0.0
	for i in range(1, plan.size() - 1): winding += (plan[i] - plan[0]).cross(plan[i + 1] - plan[0])
	var result := PackedVector2Array()
	for i in plan.size():
		var a := plan[i]
		var along := plan[(i + 1) % plan.size()] - a
		if along == Vector2.ZERO: continue
		var inward := along.orthogonal().normalized()
		result.append(a)
		result.append(-inward if winding > 0.0 else inward)
	return result


## Whether all `points` lie beyond one edge, so that `split_edges` would leave
## anything within their hull whole.
static func misses(points: PackedVector2Array, edges: PackedVector2Array) -> bool:
	for i in range(0, edges.size(), 2):
		var on := edges[i]
		var inward := edges[i + 1]
		var reaches := false
		for p in points:
			if (p - on).dot(inward) > 0.01:
				reaches = true
				break
		if not reaches: return true
	return false


## A convex polygon cut by another: [the part inside `plan` (empty if they miss),
## the convex parts outside it]. One that misses comes back whole.
static func split(piece: PackedVector2Array, plan: PackedVector2Array) -> Array:
	return split_edges(piece, edges_of(plan))


static func split_edges(piece: PackedVector2Array, edges: PackedVector2Array) -> Array:
	var inside := piece
	var outside: Array = []
	for i in range(0, edges.size(), 2):
		var rest := clip(inside, edges[i], -edges[i + 1])
		if not rest.is_empty(): outside.append(rest)
		inside = clip(inside, edges[i], edges[i + 1])
		if inside.is_empty(): return [inside, [piece]]
	return [inside, outside]
