extends RefCounted
## Geometry of the ballast bed: the outer corner of a bend must be covered, the bed must
## keep its width and rail-profile height, and its world-space gravel UVs must stay
## continuous. Also checks that the lamp light keeps the bed texture tiling.
const View := preload("res://scripts/view3d/world_view.gd")
const SurfaceDetails := preload("res://scripts/view3d/surface_details.gd")
const LampLight := preload("res://scripts/view3d/static_lamp_light.gd")


static func run(tree: SceneTree, check: Callable) -> void:
	var half := 19.0 * View.SCALE
	var straight := _bed(PackedVector2Array([Vector2(-100, 0), Vector2(100, 0)]))
	var vertices: PackedVector3Array = straight[Mesh.ARRAY_VERTEX]
	var low := INF
	var high := -INF
	for v in vertices:
		low = minf(low, v.z)
		high = maxf(high, v.z)
	check.call(is_equal_approx(low, -half) and is_equal_approx(high, half), "Straight ballast bed keeps its width (%.3f..%.3f)" % [low, high])
	check.call(_covered(straight, Vector2(0, -half * 0.95)) and _covered(straight, Vector2(0, half * 0.95)), "Straight ballast bed covers both edges")
	check.call(_faces_up(straight) and _degenerate(straight) == 0, "Straight ballast bed has upward faces and no degenerate triangles")

	for angle in [-179.0, -120.0, -90.0, -20.0, 20.0, 90.0, 120.0, 179.0, 180.0]:
		var turn := deg_to_rad(angle)
		var path := PackedVector2Array([Vector2(-100, 0), Vector2.ZERO, Vector2(cos(turn), sin(turn)) * 100.0])
		var mesh := _bed(path)
		var covered := _outer_covered(mesh, path, 1, half)
		check.call(covered and _faces_up(mesh) and _degenerate(mesh) == 0, "Ballast bed fills the outer bend at %.0f degrees" % angle)

	var s_path := PackedVector2Array([Vector2(-200, 0), Vector2.ZERO, Vector2(100, 100), Vector2(200, 0)])
	var s_mesh := _bed(s_path)
	var s_covered := _outer_covered(s_mesh, s_path, 1, half) and _outer_covered(s_mesh, s_path, 2, half)
	check.call(s_covered and _faces_up(s_mesh) and _degenerate(s_mesh) == 0, "S-curve covers the outer corner of both turns")

	var loop_path := PackedVector2Array([Vector2.ZERO, Vector2(300, 0), Vector2(300, 300), Vector2(0, 300), Vector2.ZERO])
	var loop_mesh := _bed(loop_path)
	var loop_covered := true
	for joint in [1, 2, 3]:
		loop_covered = loop_covered and _outer_covered(loop_mesh, loop_path, joint, half)
	# The closing join is the same corner as the first point and the repeated last point
	# is dropped; the fan must still fill the outer wedge there.
	var closing := Vector2(0, -half * 0.9).rotated(deg_to_rad(45))
	loop_covered = loop_covered and _covered(loop_mesh, closing)
	check.call(loop_covered and _faces_up(loop_mesh) and _degenerate(loop_mesh) == 0, "Closed loop joins its first and final segment without a gap")

	var repeated := _bed(PackedVector2Array([Vector2(-100, 0), Vector2.ZERO, Vector2.ZERO, Vector2(0, 100)]))
	check.call(_covered(repeated, Vector2(0.6 * half, -0.6 * half)) and _degenerate(repeated) == 0, "Duplicate points leave a finite covered corner")

	var ramp := _bed(PackedVector2Array([Vector2(-100, 0), Vector2.ZERO, Vector2(100, 0)]), 0.0, PackedFloat32Array([0.0, 0.5, 0.8]))
	var ramp_vertices: PackedVector3Array = ramp[Mesh.ARRAY_VERTEX]
	var heights_match := true
	for i in range(12, ramp_vertices.size()): heights_match = heights_match and is_equal_approx(ramp_vertices[i].y, 0.52)
	check.call(heights_match and _covered(ramp, Vector2(0, -half * 0.95)) and _faces_up(ramp), "Bridge ramp join keeps the shared bed height and still covers the bend")

	_uv_checks(check)
	_lamp_repeat_checks(tree, check)


static func _bed(path: PackedVector2Array, height := 0.02, heights := PackedFloat32Array()) -> Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	View.bed_strip(surface, path, 19.0 * View.SCALE, height, heights)
	return surface.commit_to_arrays()


static func _outer_covered(mesh: Array, path: PackedVector2Array, joint: int, half: float) -> bool:
	var before := (path[joint] - path[joint - 1]).normalized()
	var after := (path[joint + 1] - path[joint]).normalized()
	var turn := atan2(before.cross(after), before.dot(after))
	if absf(turn) < 0.001: return true
	var outside := Vector2(0, -signf(turn)) * half / View.SCALE * 0.9
	var covered := true
	for i in 5:
		covered = covered and _covered(mesh, (path[joint] + outside.rotated(turn * i / 4.0)) * View.SCALE)
	return covered


static func _uv_checks(check: Callable) -> void:
	var path := PackedVector2Array([Vector2(-100, 0), Vector2.ZERO, Vector2(100, 100)])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	View.bed_strip(surface, path, 19.0 * View.SCALE, 0.02)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface.commit_to_arrays())
	var fallback := SurfaceDetails.gravel_style
	for style in [0, 1]:
		SurfaceDetails.gravel_style = style
		var textured := MeshInstance3D.new()
		textured.mesh = mesh.duplicate()
		textured.material_override = StandardMaterial3D.new()
		SurfaceDetails.apply(textured, StandardMaterial3D.new(), "gravel")
		var arrays: Array = textured.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var factor := 3.0 if style == 0 else 1.8
		var continuous := true
		for i in vertices.size(): continuous = continuous and uvs[i].is_equal_approx(Vector2(vertices[i].x, vertices[i].z) * factor)
		check.call(continuous, "Gravel UVs stay continuous in style %d and tile by world position" % style)
		textured.free()
	SurfaceDetails.gravel_style = fallback


static func _lamp_repeat_checks(tree: SceneTree, check: Callable) -> void:
	var lamp = LampLight.new()
	lamp.field = ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGB8))
	lamp.bounds = Rect2(-1, -1, 2, 2)
	lamp.size = Vector2i(2, 2)
	lamp.image_height = 2
	lamp.pitch = 0.125
	var root := Node3D.new()
	var tiled := _lamp_mesh(true)
	var plain := _lamp_mesh(false)
	root.add_child(tiled)
	root.add_child(plain)
	tree.root.add_child(root)
	# The bake itself needs a lamp; this unit check only exercises the material copy.
	lamp.lamps = [{"head": Vector3.ZERO}]
	lamp._visit(root)
	var tiled_material = tiled.mesh.surface_get_material(0)
	var plain_material = plain.mesh.surface_get_material(0)
	check.call(tiled_material is StandardMaterial3D and tiled_material.texture_repeat, "A lamp keeps the gravel texture repeating on the tiled bed")
	check.call(plain_material is StandardMaterial3D and not plain_material.texture_repeat, "A lamp still reads an untiled material inside 0..1")
	tree.root.remove_child(root)
	root.free()
	lamp.free()


static func _lamp_mesh(tiled: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.albedo_texture = SurfaceDetails.GRAVEL
	material.texture_repeat = tiled
	if tiled: material.set_meta("tiled", true)
	node.material_override = material
	return node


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
