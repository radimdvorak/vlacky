extends RefCounted
## Pure 2D wake geometry and conservative convex hulls shared by boat navigation
## and 3D wake mesh construction. Coordinates are in 3D world units (x = forward, y = beam).

var _hulls: Dictionary = {}


## All wake ripple strips for `phase` and `turn_radius` in world units.
## Each strip has `center`, `left`, `right` (`PackedVector2Array`) and
## `strengths` (`PackedFloat32Array` in 0..1).
static func strips(phase: int, turn_radius := 0.0) -> Array[Dictionary]:
	var drift := float(phase) * 0.08
	return [
		_ripple([Vector2(-0.72, 0.14), Vector2(-0.89, 0.21), Vector2(-1.16, 0.32),
			Vector2(-1.47, 0.38), Vector2(-1.72, 0.47), Vector2(-1.92, 0.49)],
			[0.012, 0.047, 0.068, 0.060, 0.042, 0.015], [0.0, 0.54, 0.42, 0.28, 0.12, 0.0], turn_radius),
		_ripple([Vector2(-0.77, -0.15), Vector2(-0.95, -0.20), Vector2(-1.17, -0.25),
			Vector2(-1.38, -0.36), Vector2(-1.61, -0.43), Vector2(-1.81, -0.47)],
			[0.012, 0.052, 0.058, 0.072, 0.038, 0.012], [0.0, 0.49, 0.38, 0.30, 0.11, 0.0], turn_radius),
		_ripple([Vector2(-1.15 - drift, 0.08), Vector2(-1.38 - drift, 0.13),
			Vector2(-1.54 - drift, 0.16), Vector2(-1.73 - drift, 0.15)],
			[0.012, 0.047, 0.037, 0.009], [0.0, 0.29, 0.14, 0.0], turn_radius),
		_ripple([Vector2(-1.29 - drift, -0.070), Vector2(-1.55 - drift, -0.10),
			Vector2(-1.70 - drift, -0.13), Vector2(-1.93 - drift, -0.19)],
			[0.012, 0.039, 0.031, 0.010], [0.0, 0.24, 0.13, 0.0], turn_radius),
	]


## Conservative 2D hull of the real drawn wake variant. The boat transforms and
## tests this envelope, so no mesh is rebuilt while sailing.
func wake_hull(phase: int, turn_radius := 0.0) -> PackedVector2Array:
	var key := ["wake", phase, turn_radius]
	if _hulls.has(key): return _hulls[key]
	var points := PackedVector2Array()
	for strip in strips(phase, turn_radius):
		for point in strip.center: points.append(point)
		for point in strip.left: points.append(point)
		for point in strip.right: points.append(point)
	var hull := Geometry2D.convex_hull(points) if points.size() >= 3 else PackedVector2Array()
	_hulls[key] = hull
	return hull


static func _ripple(path: Array[Vector2], widths: Array[float], strengths: Array[float], turn_radius: float) -> Dictionary:
	var center := PackedVector2Array()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in path.size():
		center.append(_wake_point(path[i], turn_radius))
		left.append(_wake_point(path[i] + Vector2(0.0, widths[i] * -1.0), turn_radius))
		right.append(_wake_point(path[i] + Vector2(0.0, widths[i] * 1.0), turn_radius))
	return {
		"center": center,
		"left": left,
		"right": right,
		"strengths": PackedFloat32Array(strengths),
	}


static func _wake_point(point: Vector2, turn_radius: float) -> Vector2:
	if is_zero_approx(turn_radius): return point
	var angle := point.x / turn_radius
	var radius := turn_radius + point.y
	return Vector2(sin(angle) * radius, cos(angle) * radius - turn_radius)
