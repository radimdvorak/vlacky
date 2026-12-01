extends RefCounted
## Geometry of one rail: the shifted centre line must keep the track gauge and the rail
## width through left and right bends, S-curves and a closed loop, and the joins must
## cover the rail edges at every corner. Heights follow the rail profile.
const View := preload("res://scripts/view3d/world_view.gd")
const HALF := 1.7 * View.SCALE
const GAUGE := 9.0 * View.SCALE


static func run(check: Callable) -> void:
	var straight := PackedVector2Array([Vector2(-100, 0), Vector2(100, 0)])
	for side in [-1.0, 1.0]:
		var mesh := _rail(straight, side)
		var center := View.rail_points(straight, 0.145, side * GAUGE)
		var low := INF
		var high := -INF
		for vertex in mesh[Mesh.ARRAY_VERTEX]:
			low = minf(low, vertex.z)
			high = maxf(high, vertex.z)
		var expected: float = side * GAUGE
		check.call(is_equal_approx(low, expected - HALF) and is_equal_approx(high, expected + HALF), "Straight rail keeps its gauge and width on side %.0f" % side)
		check.call(_covered(mesh, Vector2(center[0].x, center[0].z)) and _covered(mesh, Vector2(center[1].x, center[1].z)), "Straight rail covers its centre line")
		check.call(_faces_up(mesh) and _degenerate(mesh) == 0, "Straight rail has upward faces and no degenerate triangles")

	for angle in [-90.0, -45.0, -20.0, 20.0, 45.0, 90.0]:
		var turn := deg_to_rad(angle)
		var path := PackedVector2Array([Vector2(-100, 0), Vector2.ZERO, Vector2(cos(turn), sin(turn)) * 100.0])
		for side in [-1.0, 1.0]:
			var mesh := _rail(path, side)
			var centers := View.rail_points(path, 0.145, side * GAUGE)
			var covered := true
			for center in centers: covered = covered and _covered(mesh, Vector2(center.x, center.z))
			var edges := true
			for i in centers.size():
				var normal := _normal(centers, i)
				edges = edges and _covered(mesh, Vector2(centers[i].x, centers[i].z) + normal * HALF * 0.85)
				edges = edges and _covered(mesh, Vector2(centers[i].x, centers[i].z) - normal * HALF * 0.85)
			check.call(covered and edges and _faces_up(mesh) and _degenerate(mesh) == 0, "Rail at %.0f degrees covers both edges on side %.0f" % [angle, side])
			var gauge_ok := true
			var scaled := PackedVector2Array()
			for p in path: scaled.append(p * View.SCALE)
			for center in centers:
				var at := Vector2(center.x, center.z)
				gauge_ok = gauge_ok and absf(_distance_to_lines(at, scaled) - GAUGE) < 0.002
			check.call(gauge_ok, "Rail at %.0f degrees keeps the gauge on side %.0f" % [angle, side])

	var s_path := PackedVector2Array([Vector2(-200, 0), Vector2.ZERO, Vector2(100, 100), Vector2(200, 0)])
	for side in [-1.0, 1.0]:
		var mesh := _rail(s_path, side)
		var centers := View.rail_points(s_path, 0.145, side * GAUGE)
		var covered := true
		for center in centers: covered = covered and _covered(mesh, Vector2(center.x, center.z))
		check.call(covered and _faces_up(mesh) and _degenerate(mesh) == 0, "S-curve rail is continuous on side %.0f" % side)

	var loop := PackedVector2Array([Vector2.ZERO, Vector2(300, 0), Vector2(300, 300), Vector2(0, 300), Vector2.ZERO])
	for side in [-1.0, 1.0]:
		var centers := View.rail_points(loop, 0.145, side * GAUGE)
		var mesh := _rail(loop, side)
		check.call(centers[0].is_equal_approx(centers[-1]) and _covered(mesh, Vector2(centers[0].x, centers[0].z)), "Closed rail joins its first and final section on side %.0f" % side)

	var ramp_path := PackedVector2Array([Vector2(-100, 0), Vector2.ZERO, Vector2(100, 0)])
	var ramp := _rail(ramp_path, 1.0, 0.145, PackedFloat32Array([0.0, 0.5, 0.8]))
	var ramp_vertices: PackedVector3Array = ramp[Mesh.ARRAY_VERTEX]
	var heights_match := true
	for i in range(12, ramp_vertices.size()): heights_match = heights_match and is_equal_approx(ramp_vertices[i].y, 0.645)
	var ramp_center := View.rail_points(ramp_path, 0.145, GAUGE)[1]
	check.call(heights_match and _covered(ramp, Vector2(ramp_center.x, ramp_center.z)), "Rail join on a ramp keeps the shared height")

	var repeated_path := PackedVector2Array([Vector2(-100, 0), Vector2.ZERO, Vector2.ZERO, Vector2(0, 100)])
	var repeated := _rail(repeated_path, 1.0)
	var repeated_center := View.rail_points(repeated_path, 0.145, GAUGE)[1]
	check.call(_degenerate(repeated) == 0 and _covered(repeated, Vector2(repeated_center.x, repeated_center.z)), "Duplicate rail points leave a finite covered corner")


static func _rail(path: PackedVector2Array, side: float, height := 0.145, heights := PackedFloat32Array()) -> Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	View.rail_strip(surface, path, HALF, height, side * GAUGE, heights)
	return surface.commit_to_arrays()


static func _normal(centers: PackedVector3Array, i: int) -> Vector2:
	var before: Vector2
	var after: Vector2
	if i == 0:
		before = Vector2(centers[0].x, centers[0].z)
		after = Vector2(centers[1].x, centers[1].z)
	elif i == centers.size() - 1:
		before = Vector2(centers[i - 1].x, centers[i - 1].z)
		after = Vector2(centers[i].x, centers[i].z)
	else:
		before = Vector2(centers[i - 1].x, centers[i - 1].z)
		after = Vector2(centers[i + 1].x, centers[i + 1].z)
	var along := (after - before).normalized()
	return Vector2(-along.y, along.x)


static func _distance_to_lines(point: Vector2, path: PackedVector2Array) -> float:
	var best := INF
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var length := a.distance_to(b)
		if length <= 0.000001: continue
		best = minf(best, absf((b - a).cross(point - a)) / length)
	return best


static func _covered(mesh: Array, point: Vector2) -> bool:
	var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	for i in range(0, vertices.size(), 3):
		var a := Vector2(vertices[i].x, vertices[i].z)
		var b := Vector2(vertices[i + 1].x, vertices[i + 1].z)
		var c := Vector2(vertices[i + 2].x, vertices[i + 2].z)
		if (b - a).cross(c - a) <= 0.000001: continue
		if (b - a).cross(point - a) >= -0.00001 and (c - b).cross(point - b) >= -0.00001 and (a - c).cross(point - c) >= -0.00001: return true
	return false


static func _degenerate(mesh: Array) -> int:
	var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var count := 0
	for i in range(0, vertices.size(), 3):
		if (vertices[i + 1] - vertices[i]).cross(vertices[i + 2] - vertices[i]).length_squared() <= 0.000000000001: count += 1
	return count


static func _faces_up(mesh: Array) -> bool:
	var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = mesh[Mesh.ARRAY_NORMAL]
	for i in range(0, vertices.size(), 3):
		if not vertices[i].is_finite() or not normals[i].is_finite(): return false
		if (vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i]).y <= 0.000001: return false
		if normals[i].y <= 0.0: return false
	return true
