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
	var turn := atan2(a.cross(b), a.dot(b))
	if absf(turn) < 0.000001: return
	# The inner rectangles already overlap. Only the outer wedge needs filling.
	var outside := Vector2(-a.y, a.x) * -signf(turn) * width
	var steps := maxi(1, ceili(absf(turn) / JOIN_STEP))
	for i in steps:
		var left := outside.rotated(turn * i / steps)
		var right := outside.rotated(turn * (i + 1) / steps)
		var first := center + Vector3(left.x, 0, left.y)
		var second := center + Vector3(right.x, 0, right.y)
		# Godot's upward-facing winding, also when the road turns right.
		for v in [center, first if turn > 0 else second, second if turn > 0 else first]:
			surface.set_normal(normal)
			surface.add_vertex(v)
