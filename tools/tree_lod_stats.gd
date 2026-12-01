extends SceneTree
## Measures the crown models of the three tree levels (assets/models/painted/tree-lod*.res):
## extent and centre, the area of the outline seen from above and from four sides, the
## height range, surface area, and what scale would match the outline of level 0.
## No window needed.
##   godot --headless --path . --script res://tools/tree_lod_stats.gd


func _hull_area(points: PackedVector2Array) -> float:
	var hull := Geometry2D.convex_hull(points)
	var area := 0.0
	for i in hull.size():
		var a := hull[i]
		var b := hull[(i + 1) % hull.size()]
		area += a.x * b.y - b.x * a.y
	return absf(area) * 0.5


func _initialize() -> void:
	var stats: Array = []
	for lod in 3:
		var mesh: ArrayMesh = load("res://assets/models/painted/tree-lod%d.res" % lod)
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var top := PackedVector2Array()
		var sides: Array = []
		for angle in [0.0, 45.0, 90.0, 135.0]: sides.append(PackedVector2Array())
		var radius_sum := 0.0
		for v in vertices:
			top.append(Vector2(v.x, v.z))
			radius_sum += Vector2(v.x, v.z).length()
			for k in 4:
				var direction := Vector2.from_angle(deg_to_rad(45.0 * k))
				sides[k].append(Vector2(Vector2(v.x, v.z).dot(direction), v.y))
		var surface := 0.0
		for i in range(0, indices.size(), 3):
			surface += (vertices[indices[i + 1]] - vertices[indices[i]]).cross(vertices[indices[i + 2]] - vertices[indices[i]]).length() * 0.5
		var box := mesh.get_aabb()
		var side_areas: Array = sides.map(func(s): return _hull_area(s))
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var upward := 0.0
		for n in normals: upward += n.y
		stats.append({"lod": lod, "vertices": vertices.size(), "tris": indices.size() / 3, "box": box, "centre_xz": Vector2(box.get_center().x, box.get_center().z), "top_area": _hull_area(top), "side_areas": side_areas, "mean_radius": radius_sum / vertices.size(), "surface": surface, "mean_normal_y": upward / normals.size()})
	for s in stats:
		print("TREELOD lod%d vertices=%d tris=%d size=(%.3f, %.3f, %.3f) base_y=%.3f centre_xz=%s top_hull_area=%.3f side_hull_areas=%s mean_radius=%.3f surface=%.3f mean_normal_y=%.3f" % [s.lod, s.vertices, s.tris, s.box.size.x, s.box.size.y, s.box.size.z, s.box.position.y, s.centre_xz, s.top_area, s.side_areas.map(func(a): return snappedf(a, 0.001)), s.mean_radius, s.surface, s.mean_normal_y])
	for lod in [1, 2]:
		var s: Dictionary = stats[lod]
		var z: Dictionary = stats[0]
		print("TREEFIT lod%d to lod0: by top outline %.3f, by width x %.3f, by depth z %.3f, by mean radius %.3f, by side outlines %s (scale about x and z)" % [lod, sqrt(z.top_area / s.top_area), z.box.size.x / s.box.size.x, z.box.size.z / s.box.size.z, z.mean_radius / s.mean_radius, range(4).map(func(k): return snappedf(z.side_areas[k] / s.side_areas[k], 0.001))])
	quit()
