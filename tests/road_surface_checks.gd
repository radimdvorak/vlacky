extends RefCounted
const Surface := preload("res://scripts/view3d/road_surface.gd")


static func run(check: Callable) -> void:
	var straight := _mesh(PackedVector3Array([Vector3(-2, 0, 0), Vector3(2, 0, 0)]))
	check.call(straight[Mesh.ARRAY_VERTEX].size() == 6 and _covered(straight, Vector2(0, 0.95)), "Straight road keeps its width and two original triangles")
	for angle in [-179.0, -120.0, -90.0, -20.0, 20.0, 90.0, 120.0, 179.0, 180.0]:
		var turn := deg_to_rad(angle)
		var mesh := _mesh(PackedVector3Array([Vector3(-2, 0, 0), Vector3.ZERO, Vector3(cos(turn), 0, sin(turn)) * 2]))
		var start := Vector2(0, -signf(turn))
		var covered := true
		for i in 13:
			covered = covered and _covered(mesh, start.rotated(turn * i / 12.0) * 0.95)
		check.call(covered and _faces_up(mesh), "Road fills the outer bend without reversed faces at %.0f degrees" % angle)
	var loop := _mesh(PackedVector3Array([Vector3.ZERO, Vector3(3, 0, 0), Vector3(3, 0, 3), Vector3(0, 0, 3), Vector3.ZERO]))
	check.call(_covered(loop, Vector2(-0.6, -0.6)) and _faces_up(loop), "Closed road also joins the first and final segments")
	var repeated := _mesh(PackedVector3Array([Vector3(-2, 0, 0), Vector3.ZERO, Vector3.ZERO, Vector3(0, 0, 2)]))
	check.call(_covered(repeated, Vector2(0.6, -0.6)) and _faces_up(repeated), "Duplicate stroke points leave a finite covered corner")
	var empty := _mesh(PackedVector3Array([Vector3.ZERO, Vector3.ZERO]))
	check.call(empty[Mesh.ARRAY_VERTEX] == null or empty[Mesh.ARRAY_VERTEX].is_empty(), "Collapsed road stroke creates no invalid triangles")
	var raised := _mesh(PackedVector3Array([Vector3(-2, 0, 0), Vector3(0, 1, 0), Vector3(0, 2, 2)]))
	var heights_match := true
	var vertices: PackedVector3Array = raised[Mesh.ARRAY_VERTEX]
	# Two decks, then the joint: every joint vertex has the shared ramp height.
	for i in range(12, vertices.size()): heights_match = heights_match and is_equal_approx(vertices[i].y, 1.0)
	check.call(heights_match and _faces_up(raised), "Bridge ramp joints meet their decks at the original shared height")
	# A climbing bend: the two decks take 12 vertices, the rest is the join.
	var climb := PackedVector3Array([Vector3(-2, 0, 0), Vector3(0, 1, 0), Vector3(0, 1.5, 2)])
	var flat := PackedVector3Array([Vector3(-2, 0, 0), Vector3.ZERO, Vector3(0, 0, 2)])
	var tapered := SurfaceTool.new()
	tapered.begin(Mesh.PRIMITIVE_TRIANGLES)
	Surface.append_tapered(tapered, climb, PackedFloat32Array([1.0, 0.8, 0.6]))
	for sloped in [["append", _mesh(climb)], ["append_tapered", tapered.commit_to_arrays()]]:
		var normals: PackedVector3Array = sloped[1][Mesh.ARRAY_NORMAL]
		var average := (normals[0] + normals[6]).normalized()
		var follows := normals.size() > 12
		for i in range(12, normals.size()):
			follows = follows and normals[i].y > 0.0 and normals[i].distance_to(average) < 0.01 \
				and normals[i].distance_to(Vector3.UP) > 0.1
		check.call(follows and _faces_up(sloped[1]), "A join on a curved ramp takes the average slope normal (%s)" % sloped[0])
	var level: PackedVector3Array = _mesh(flat)[Mesh.ARRAY_NORMAL]
	var upright := level.size() > 12
	for normal in level: upright = upright and normal.distance_to(Vector3.UP) < 0.001
	check.call(upright, "A join on a flat bend keeps the upward normal")
	for junction in ["T", "X"]:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		Surface.append(surface, PackedVector3Array([Vector3(-3, 0, 0), Vector3(3, 0, 0)]), 1.0)
		Surface.append(surface, PackedVector3Array([Vector3(0, 0, -3 if junction == "X" else 0), Vector3(0, 0, 3)]), 1.0)
		var joined := surface.commit_to_arrays()
		check.call(_covered(joined, Vector2.ZERO) and _covered(joined, Vector2(-0.9, 0.9)) and _covered(joined, Vector2(0.9, 0.9)) and _faces_up(joined), junction + " junction road decks overlap without a hole")


static func _mesh(path: PackedVector3Array) -> Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	Surface.append(surface, path, 1.0)
	return surface.commit_to_arrays()


static func _covered(mesh: Array, point: Vector2) -> bool:
	var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	for i in range(0, vertices.size(), 3):
		var a := Vector2(vertices[i].x, vertices[i].z)
		var b := Vector2(vertices[i + 1].x, vertices[i + 1].z)
		var c := Vector2(vertices[i + 2].x, vertices[i + 2].z)
		if (b - a).cross(c - a) <= 0.000001: continue
		if (b - a).cross(point - a) >= -0.00001 and (c - b).cross(point - b) >= -0.00001 and (a - c).cross(point - c) >= -0.00001: return true
	return false


static func _faces_up(mesh: Array) -> bool:
	var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = mesh[Mesh.ARRAY_NORMAL]
	for i in range(0, vertices.size(), 3):
		if not vertices[i].is_finite() or not normals[i].is_finite(): return false
		if (vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i]).y <= 0.000001: return false
		if normals[i].y <= 0.0: return false
	return true
