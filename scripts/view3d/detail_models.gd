extends RefCounted
## Shared toy meshes for the game, galleries and A/B diagnostics.
const TILE := 128
const STYLES := ["plain", "wood", "bark", "paint", "glass", "rubber", "leaves", "car_side"]
var _materials := {}
## Baked LOD 0 and 1 cars leave the cabin glass out: the game adds a transparent one.
var separate_glass := false
const CABIN := [Vector2(-0.53, 0.46), Vector2(-0.33, 0.77), Vector2(0.17, 0.77), Vector2(0.43, 0.46)]
var _live := false
var _live_kind := ""
var _live_color := Color.WHITE
var _packer: Node3D
var _atlas_material: StandardMaterial3D
var _atlas_image: Image

func _init(renderer: Node3D) -> void:
	_packer = renderer

func build(kind: String, lod: int, textured := false) -> Node3D:
	var model := Node3D.new()
	match kind:
		"car": _car(model, lod, false)
		"bus": _car(model, lod, true)
		"locomotive": _locomotive(model, lod)
		"wagon": _wagon(model, lod)
		"tree": _tree(model, lod)
		"person": _person(model, lod)
	if textured:
		if _atlas_material == null: _make_atlas()
		_texture_and_pack(model, kind)
	else: _packer.pack_meshes(model)
	return model

func build_live(kind: String, lod: int, color: Color) -> Node3D:
	_live = true
	_live_kind = kind
	_live_color = color
	_materials.clear()
	var model := build(kind, lod, true)
	_live = false
	_materials.clear()
	return model

func _material(hex: String) -> StandardMaterial3D:
	if not _materials.has(hex):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(hex)
		if _live:
			if (_live_kind == "car" and hex == "d66b4e") or (_live_kind == "wagon" and hex == "c39a68"):
				material.albedo_color = _live_color
			elif _live_kind == "tree" and hex != "927658":
				var shade: float = {"749766": 0.86, "84a56e": 0.94, "8caf76": 1.0, "81a06d": 0.95}.get(hex, 1.0)
				material.albedo_color = Color(shade, shade, shade)
		material.roughness = 0.95
		material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[hex] = material
	return _materials[hex]

func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, color: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.set_meta("source_color", Color(color))
	node.position = at
	node.material_override = _material(color)
	parent.add_child(node)
	return node

func _box(parent: Node3D, at: Vector3, size: Vector3, color: String, lod: int, rounded := true) -> MeshInstance3D:
	if lod == 2 or not rounded:
		var box := BoxMesh.new()
		box.size = size
		return _mesh(parent, box, at, color)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := size * 0.5
	var radius := minf(size.x, minf(size.y, size.z)) * 0.27
	var inner := half - Vector3.ONE * radius
	var steps := 4 if lod == 0 else 2
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side in [-1, 1]:
			for row in steps:
				for column in steps:
					var points: Array[Vector3] = []
					for offset in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
						var point := Vector3.ZERO
						point[axis] = half[axis] * side
						point[u] = lerpf(-half[u], half[u], (column + offset.x) / steps)
						point[v] = lerpf(-half[v], half[v], (row + offset.y) / steps)
						points.append(point)
					for index in ([0, 2, 1, 0, 3, 2] if side > 0 else [0, 1, 2, 0, 2, 3]):
						var point: Vector3 = points[index]
						var closest := point.clamp(-inner, inner)
						var normal := (point - closest).normalized()
						surface.set_normal(normal)
						surface.add_vertex(closest + normal * radius)
	return _mesh(parent, surface.commit(), at, color)

func _sphere(parent: Node3D, at: Vector3, size: Vector3, color: String, lod: int) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1
	sphere.radial_segments = [16, 10, 6][lod]
	sphere.rings = [8, 4, 2][lod]
	var node := _mesh(parent, sphere, at, color)
	node.scale = size
	return node

func _cylinder(parent: Node3D, at: Vector3, radius: float, height: float, color: String, lod: int, rotation := Vector3.ZERO) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = [16, 10, 6][lod]
	cylinder.rings = 1
	var node := _mesh(parent, cylinder, at, color)
	node.rotation = rotation
	return node

## Signed 2D area (shoelace sum) of a prism profile; negative for a clockwise profile.
static func _signed_area2(profile: PackedVector2Array) -> float:
	var area := 0.0
	for i in profile.size():
		var a := profile[i]
		var b := profile[(i + 1) % profile.size()]
		area += a.x * b.y - b.x * a.y
	return area


## Cabin glass of a car as one closed prism, for a transparent material.
static func glass_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := PackedVector2Array(CABIN)
	var width := 0.64
	var cw := _signed_area2(profile) < 0.0
	for side in [-1, 1]:
		for i in range(1, profile.size() - 1):
			for index in ([0, i, i + 1] if (side > 0) == cw else [0, i + 1, i]):
				surface.add_vertex(Vector3(profile[index].x, profile[index].y, width * 0.5 * side))
	for i in profile.size():
		var a := profile[i]
		var b := profile[(i + 1) % profile.size()]
		var points := [Vector3(a.x, a.y, -width * 0.5), Vector3(b.x, b.y, -width * 0.5), Vector3(b.x, b.y, width * 0.5), Vector3(a.x, a.y, -width * 0.5), Vector3(b.x, b.y, width * 0.5), Vector3(a.x, a.y, width * 0.5)] if cw else [Vector3(a.x, a.y, -width * 0.5), Vector3(a.x, a.y, width * 0.5), Vector3(b.x, b.y, width * 0.5), Vector3(a.x, a.y, -width * 0.5), Vector3(b.x, b.y, width * 0.5), Vector3(b.x, b.y, -width * 0.5)]
		for point in points: surface.add_vertex(point)
	surface.generate_normals()
	return surface.commit()

func _prism(parent: Node3D, profile: PackedVector2Array, width: float, color: String) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cw := _signed_area2(profile) < 0.0
	for side in [-1, 1]:
		for i in range(1, profile.size() - 1):
			for index in ([0, i, i + 1] if (side > 0) == cw else [0, i + 1, i]):
				var point := profile[index]
				surface.add_vertex(Vector3(point.x, point.y, width * 0.5 * side))
	for i in profile.size():
		var a := profile[i]
		var b := profile[(i + 1) % profile.size()]
		var points := [Vector3(a.x, a.y, -width * 0.5), Vector3(b.x, b.y, -width * 0.5), Vector3(b.x, b.y, width * 0.5), Vector3(a.x, a.y, -width * 0.5), Vector3(b.x, b.y, width * 0.5), Vector3(a.x, a.y, width * 0.5)] if cw else [Vector3(a.x, a.y, -width * 0.5), Vector3(a.x, a.y, width * 0.5), Vector3(b.x, b.y, width * 0.5), Vector3(a.x, a.y, -width * 0.5), Vector3(b.x, b.y, width * 0.5), Vector3(b.x, b.y, -width * 0.5)]
		for point in points: surface.add_vertex(point)
	surface.generate_normals()
	_mesh(parent, surface.commit(), Vector3.ZERO, color)

func _wheels(parent: Node3D, positions: Array, across: float, radius: float, lod: int) -> void:
	for x in positions:
		for side in [-1, 1]:
			_cylinder(parent, Vector3(x, radius, across * side), radius, 0.12, "43514e", lod, Vector3(PI * 0.5, 0, 0))
			if lod < 2: _cylinder(parent, Vector3(x, radius, (across + 0.012) * side), radius * 0.5, 0.13, "c8ccbc", lod, Vector3(PI * 0.5, 0, 0))

func _car(parent: Node3D, lod: int, bus: bool) -> void:
	var length := 2.3 if bus else 1.8
	var color := "d89b55" if bus else "d66b4e"
	_wheels(parent, [-length * 0.32, length * 0.32], 0.38, 0.17, lod)
	_box(parent, Vector3(0, 0.36, 0), Vector3(length, 0.32, 0.8), color, lod)
	if bus:
		_box(parent, Vector3(0, 0.78, 0), Vector3(length * 0.97, 0.73, 0.78), color, lod)
		for side in [-1, 1]:
			_box(parent, Vector3(0, 0.87, side * 0.395), Vector3(length * 0.86, 0.36, 0.018), "799eaa", lod)
			if lod < 2:
				for x in [-0.68, -0.18, 0.32, 0.8]: _box(parent, Vector3(x, 0.87, side * 0.414), Vector3(0.045, 0.39, 0.024), color, lod, false)
		_box(parent, Vector3(length * 0.49, 0.85, 0), Vector3(0.045, 0.43, 0.66), "799eaa", lod)
		_box(parent, Vector3(0, 1.17, 0), Vector3(length, 0.09, 0.84), "eee7cb", lod)
	else:
		if not (separate_glass and lod < 2): _prism(parent, PackedVector2Array(CABIN), 0.65, "799eaa")
		_box(parent, Vector3(-0.08, 0.78, 0), Vector3(0.66, 0.075, 0.7), color, lod)
		_box(parent, Vector3(0.57, 0.49, 0), Vector3(0.5, 0.09, 0.74), color, lod)
		if lod < 2:
			for side in [-1, 1]: _box(parent, Vector3(-0.16, 0.61, side * 0.333), Vector3(0.04, 0.29, 0.025), color, lod, false)
	if lod < 2:
		for side in [-1, 1]:
			_box(parent, Vector3(length * 0.51, 0.38, 0.25 * side), Vector3(0.045, 0.11, 0.18), "fff0bd", lod)
			_box(parent, Vector3(-length * 0.51, 0.38, 0.27 * side), Vector3(0.045, 0.1, 0.12), "b94e40", lod)
	if lod == 0:
		_box(parent, Vector3(length * 0.51, 0.24, 0), Vector3(0.08, 0.065, 0.65), "d9d5bd", 1)
		for side in [-1, 1]:
			_box(parent, Vector3(0.38, 0.67, 0.47 * side), Vector3(0.11, 0.08, 0.1), color, 1)
			_box(parent, Vector3(-0.4, 0.43, 0.405 * side), Vector3(0.13, 0.025, 0.025), "eee7cb", 1, false)

func _locomotive(parent: Node3D, lod: int) -> void:
	_wheels(parent, [-0.8, -0.22, 0.4], 0.4, 0.24, lod)
	_box(parent, Vector3(0, 0.43, 0), Vector3(2.25, 0.16, 0.83), "415c6a", lod)
	_cylinder(parent, Vector3(0.25, 0.94, 0), 0.36, 1.35, "6397ad", lod, Vector3(0, 0, PI * 0.5))
	_box(parent, Vector3(-0.8, 1.0, 0), Vector3(0.68, 0.94, 0.8), "6397ad", lod)
	_box(parent, Vector3(-0.8, 1.51, 0), Vector3(0.92, 0.14, 1.0), "4c696b", lod)
	for side in [-1, 1]: _box(parent, Vector3(-0.8, 1.14, 0.41 * side), Vector3(0.4, 0.38, 0.022), "e0dfbb", lod)
	_cylinder(parent, Vector3(0.68, 1.42, 0), 0.105, 0.5, "4c696b", lod)
	_box(parent, Vector3(1.11, 0.48, 0), Vector3(0.1, 0.17, 0.88), "c4674f", lod)
	if lod < 2:
		_cylinder(parent, Vector3(0.68, 1.68, 0), 0.15, 0.08, "4c696b", lod)
		_sphere(parent, Vector3(0.13, 1.28, 0), Vector3(0.3, 0.24, 0.3), "e1bd71", lod)
		_cylinder(parent, Vector3(0.97, 1.04, 0), 0.1, 0.11, "ffedb8", lod, Vector3(0, 0, PI * 0.5))
	if lod == 0:
		for side in [-1, 1]:
			_box(parent, Vector3(-0.18, 0.26, side * 0.49), Vector3(1.3, 0.055, 0.035), "d9d5bd", 1)
			_box(parent, Vector3(0.27, 0.88, side * 0.37), Vector3(0.82, 0.035, 0.035), "dfcf9d", 1)

func _wagon(parent: Node3D, lod: int) -> void:
	_wheels(parent, [-0.72, 0.72], 0.43, 0.2, lod)
	_box(parent, Vector3(0, 0.43, 0), Vector3(2.12, 0.16, 0.94), "5c6961", lod)
	_box(parent, Vector3(0, 0.55, 0), Vector3(1.98, 0.11, 0.84), "c39a68", lod)
	for side in [-1, 1]:
		_box(parent, Vector3(0, 0.77, side * 0.45), Vector3(2.0, 0.42, 0.065), "c39a68", lod)
		_box(parent, Vector3(side * 0.98, 0.77, 0), Vector3(0.065, 0.42, 0.84), "c39a68", lod)
		if lod < 2:
			for x in [-0.88, 0, 0.88]: _box(parent, Vector3(x, 0.77, side * 0.49), Vector3(0.045, 0.46, 0.04), "777b64", 2)
		if lod == 0:
			for y in [0.66, 0.79, 0.92]: _box(parent, Vector3(0, y, side * 0.488), Vector3(1.93, 0.016, 0.006), "9d7e58", 2)
	if _live: return  # The simulation supplies the real wagon cargo.
	_box(parent, Vector3(-0.3, 0.97, 0), Vector3(0.63, 0.64, 0.65), "d6b47c", lod)
	if lod == 0:
		for angle in [-0.65, 0.65]:
			var brace := _box(parent, Vector3(-0.3, 0.97, 0.335), Vector3(0.75, 0.045, 0.025), "a78351", 2)
			brace.rotation.z = angle

func _tree(parent: Node3D, lod: int) -> void:
	if not _live: _cylinder(parent, Vector3(0, 0.7, 0), 0.12, 1.4, "927658", lod)
	if lod == 0:
		if not _live:
			for side in [-1, 1]: _cylinder(parent, Vector3(side * 0.2, 1.13, 0), 0.065, 0.65, "927658", lod, Vector3(0, 0, side * -0.55))
		_sphere(parent, Vector3(-0.37, 1.65, 0), Vector3(1.15, 1.25, 1.2), "749766", lod)
		_sphere(parent, Vector3(0.36, 1.73, 0.1), Vector3(1.17, 1.33, 1.13), "84a56e", lod)
		_sphere(parent, Vector3(-0.02, 2.03, -0.08), Vector3(1.1, 1.28, 1.08), "8caf76", lod)
	elif lod == 1:
		_sphere(parent, Vector3(-0.2, 1.77, 0), Vector3(1.45, 1.45, 1.3), "749766", lod)
		_sphere(parent, Vector3(0.3, 1.97, 0), Vector3(1.12, 1.3, 1.15), "8caf76", lod)
	else:
		_sphere(parent, Vector3(0, 1.87, 0), Vector3(1.78, 1.68, 1.35), "81a06d", lod)

func _person(parent: Node3D, lod: int) -> void:
	if lod == 2:
		_cylinder(parent, Vector3(0, 0.57, 0), 0.2, 0.5, "d78452", lod)
		_box(parent, Vector3(0, 0.2, 0), Vector3(0.26, 0.34, 0.23), "577174", lod)
	else:
		_box(parent, Vector3(0, 0.61, 0), Vector3(0.36, 0.47, 0.3), "d78452", lod)
		for side in [-1, 1]:
			_cylinder(parent, Vector3(side * 0.25, 0.6, 0), 0.07, 0.39, "d78452", lod, Vector3(0, 0, side * 0.15))
			_box(parent, Vector3(side * 0.11, 0.25, 0), Vector3(0.14, 0.35, 0.18), "577174", lod)
			_box(parent, Vector3(side * 0.11, 0.065, 0.05), Vector3(0.17, 0.11, 0.29), "635d50", lod)
	_sphere(parent, Vector3(0, 1.04, 0), Vector3(0.42, 0.45, 0.4), "edcaa0", lod)
	if lod < 2: _sphere(parent, Vector3(0, 1.2, -0.015), Vector3(0.44, 0.2, 0.42), "78614c", lod)
	if lod == 0:
		for side in [-1, 1]:
			_sphere(parent, Vector3(side * 0.075, 1.06, 0.189), Vector3.ONE * 0.04, "455448", 1)
			_sphere(parent, Vector3(side * 0.255, 0.39, 0), Vector3.ONE * 0.13, "edcaa0", 1)
		_sphere(parent, Vector3(0, 1.0, 0.208), Vector3(0.065, 0.06, 0.07), "e0b68c", 1)
		_box(parent, Vector3(0, 0.86, 0), Vector3(0.37, 0.07, 0.32), "b55b4d", 1)
		_box(parent, Vector3(0, 0.65, -0.21), Vector3(0.28, 0.33, 0.16), "7d9986", 0)

func _triangles(parent: Node3D) -> int:
	var total := 0
	for node in parent.get_children():
		if node is MeshInstance3D:
			for surface in node.mesh.get_surface_count():
				var arrays: Array = node.mesh.surface_get_arrays(surface)
				total += (arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return total

## Reproduce the checked-in atlas without random or external artwork.
static func generate_atlas() -> Image:
	var image := Image.create(TILE * 4, TILE * 2, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 4219
	noise.frequency = 0.08
	for tile in 8:
		for y in TILE:
			for x in TILE:
				# Eight-pixel gutters repeat the edge and protect the first mip levels.
				var u := clampf(float(x - 8) / (TILE - 16), 0, 1)
				var v := clampf(float(y - 8) / (TILE - 16), 0, 1)
				var n := noise.get_noise_2d(u * 180 + tile * 210, v * 180)
				var value := 1.0
				match STYLES[tile]:
					"wood":
						var knot := Vector2((u - 0.7) * 2.2, (v - 0.61) * 5.0).length()
						var grain := sin(v * 155 + sin(u * 15) * 1.6 + n * 2 + exp(-knot * 3) * 15)
						value = 0.97 + grain * 0.055 + n * 0.055
						var plank := fposmod(v * 4, 1)
						if plank < 0.035: value -= 0.15
						value -= exp(-knot * knot * 85) * 0.18
					"bark":
						var groove := pow(maxf(0, sin(u * 72 + sin(v * 17) * 0.8 + n * 1.8)), 5)
						value = 1.02 - groove * 0.27 + n * 0.11
					"paint", "car_side":
						value = 1.0 + n * 0.045 + sin(u * 15 + v * 9) * 0.018
						if STYLES[tile] == "car_side":
							if v > 0.08 and v < 0.86 and (absf(u - 0.32) < 0.004 or absf(u - 0.70) < 0.004): value -= 0.15
							if absf(v - 0.86) < 0.009 and u > 0.32 and u < 0.70: value -= 0.12
					"glass":
						value = 0.75 + (1 - v) * 0.23
						var streak := absf(u - 0.76 + v * 0.26)
						if streak < 0.065: value += 0.11
						if streak > 0.11 and streak < 0.125: value += 0.075
					"rubber": value = 0.98 + sin(u * 150) * 0.05 + n * 0.035
					"leaves": value = 1.0 + n * 0.13 + noise.get_noise_2d(u * 55, v * 55) * 0.06
				var color := Color(value, value, value).clamp()
				image.set_pixel((tile % 4) * TILE + x, (tile / 4) * TILE + y, color)
	image.generate_mipmaps()
	return image

func _make_atlas() -> void:
	_atlas_image = preload("res://assets/textures/model-details.png").get_image()
	_atlas_material = StandardMaterial3D.new()
	_atlas_material.albedo_texture = preload("res://assets/textures/model-details.png")
	_atlas_material.vertex_color_use_as_albedo = true
	_atlas_material.vertex_color_is_srgb = true
	_atlas_material.roughness = 0.95
	_atlas_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_atlas_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_atlas_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_atlas_material.texture_repeat = false
	if _packer.shadow_compatibility: _packer.ShadowCompatibility.configure_opaque(_atlas_material)

func _style(color: Color, kind: String) -> String:
	var hex := color.to_html(false)
	if kind == "wagon" and hex in ["c39a68", "d6b47c", "a78351"]: return "wood"
	if kind == "tree": return "bark" if hex == "927658" else "leaves"
	if hex == "d66b4e": return "paint"
	if hex == "799eaa": return "glass"
	if hex == "43514e": return "rubber"
	return "plain"

func _atlas_uv(style: String, uv: Vector2) -> Vector2:
	var index := STYLES.find(style)
	var origin := Vector2((index % 4) * TILE + 8, (index / 4) * TILE + 8)
	return (origin + uv.clamp(Vector2.ZERO, Vector2.ONE) * (TILE - 16)) / Vector2(TILE * 4, TILE * 2)

func _texture_and_pack(model: Node3D, kind: String) -> void:
	var merged = _packer._Merge.new()
	for child in model.get_children():
		var part: MeshInstance3D = child
		var color: Color = part.material_override.albedo_color
		var style := _style(part.get_meta("source_color", color), kind)
		var source: Array = part.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
		var source_indices: PackedInt32Array = source[Mesh.ARRAY_INDEX] if source[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var out_vertices := PackedVector3Array()
		var out_normals := PackedVector3Array()
		var out_colors := PackedColorArray()
		var out_uvs := PackedVector2Array()
		var count := source_indices.size() if not source_indices.is_empty() else vertices.size()
		var bounds := part.mesh.get_aabb()
		for triangle in count / 3:
			var ids: Array[int] = []
			for corner in 3: ids.append(source_indices[triangle * 3 + corner] if not source_indices.is_empty() else triangle * 3 + corner)
			# Planar projection is chosen per triangle, avoiding UV interpolation across faces.
			var face := (vertices[ids[1]] - vertices[ids[0]]).cross(vertices[ids[2]] - vertices[ids[0]]).abs()
			var axis := face.max_axis_index()
			for id in ids:
				var vertex := vertices[id]
				var at := (vertex - bounds.position) / bounds.size.max(Vector3.ONE * 0.00001)
				var uv := Vector2(at.x, 1 - at.y)
				if axis == Vector3.AXIS_Y: uv = Vector2(at.x, at.z)
				elif axis == Vector3.AXIS_X: uv = Vector2(at.z, 1 - at.y)
				if style in ["bark", "leaves", "rubber"] and source[Mesh.ARRAY_TEX_UV] != null: uv = source[Mesh.ARRAY_TEX_UV][id]
				var tile_style := "car_side" if style == "paint" and bounds.size.x > 1.5 and axis == Vector3.AXIS_Z else style
				out_vertices.append(vertex)
				out_normals.append(source[Mesh.ARRAY_NORMAL][id])
				out_colors.append(color)
				out_uvs.append(_atlas_uv(tile_style, uv))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = out_vertices
		arrays[Mesh.ARRAY_NORMAL] = out_normals
		arrays[Mesh.ARRAY_COLOR] = out_colors
		arrays[Mesh.ARRAY_TEX_UV] = out_uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var indexed := SurfaceTool.new()
		indexed.create_from(mesh, 0)
		indexed.index()
		part.mesh = indexed.commit()
		part.material_override = _atlas_material
		# Release exports omit assert expressions entirely: merging must always run.
		var added: bool = merged.add(part, part.transform, _packer, _atlas_material)
		if not added:
			push_error("Texture prototype could not merge a model part")
			return
		model.remove_child(part)
		part.queue_free()
	model.add_child(merged.instance(_atlas_material))
