extends RefCounted
## Small toy passengers. All LODs share the same feet, facing (+X) and dimensions.
const CharacterArt := preload("res://scripts/view3d/character_art.gd")
var view
var _segments := 12
var _rings := 6


## `christmas` gives a person a red cap with a white pom-pom. O builds it at LOD 0 and 1;
## A-C also keep a cheap box cap at LOD 2. All parts merge into the same mesh.
## `style` selects a person variant: 0 = original, 1 = A, 2 = B, 3 = C (rabbit/snowman ignore it).
func build(renderer, kind: String, color: Color, lod: int, christmas := false, style := 0) -> Node3D:
	view = renderer
	_segments = [12, 8, 6][lod]
	_rings = [6, 4, 2][lod]
	var model := Node3D.new()
	view.payload_root.add_child(model)
	if kind == "person":
		var art: int = clampi(style, 0, 3)
		if art > 0: CharacterArt.new().build(self, model, art, color, lod, christmas)
		else: _person(model, color, lod, christmas)
	elif kind == "snowman": _snowman(model, lod)
	else: _rabbit(model, lod)
	return model


func _round(parent: Node3D, at: Vector3, size: Vector3, color: Color, segments := -1, rings := -1) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = segments if segments > 0 else _segments
	mesh.rings = rings if rings > 0 else _rings
	part.mesh = mesh
	part.position = at
	part.scale = size
	part.material_override = view.material(color, true)
	parent.add_child(part)
	return part


func _person(model: Node3D, color: Color, lod: int, christmas := false) -> void:
	var skin := Color("efc695")
	var shoes := Color("626d70")
	if lod < 2:
		for z in [-0.065, 0.065]:
			_round(model, Vector3(0.02, 0.055, z), Vector3(0.14, 0.11, 0.08), shoes)
		_round(model, Vector3(0, 0.25, 0), Vector3(0.215, 0.28, 0.24), color)
		for z in [-0.14, 0.14]:
			if lod == 0:
				_round(model, Vector3(0, 0.26, z), Vector3(0.065, 0.20, 0.07), color)
				_round(model, Vector3(0.005, 0.17, z), Vector3(0.06, 0.06, 0.06), skin)
			else: view.box(model, Vector3(0.06, 0.20, 0.06), Vector3(0, 0.25, z), color)
	else:
		view.box(model, Vector3(0.15, 0.10, 0.19), Vector3(0.015, 0.05, 0), shoes)
		view.box(model, Vector3(0.20, 0.27, 0.24), Vector3(0, 0.25, 0), color)
	_round(model, Vector3(0, 0.43, 0), Vector3(0.235, 0.24, 0.225), skin)
	if lod < 2:
		_hair(model, lod)
		if christmas: _cap(model)
	if lod == 0:
		_round(model, Vector3(0.115, 0.425, 0), Vector3(0.035, 0.04, 0.035), skin)
		for z in [-0.045, 0.045]:
			_round(model, Vector3(0.107, 0.455, z), Vector3.ONE * 0.019, Color("39494d"))


func _hair(model: Node3D, lod: int) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 4 if lod == 0 else 2
	var radius := Vector3(0.120, 0.124, 0.116)
	for row in rows:
		for segment in _segments:
			for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var angle: float = TAU * (segment + corner.x) / _segments
				# Higher at the forehead, lower at the back: a fitted hairline.
				var end := lerpf(1.25, 0.9, (cos(angle) + 1.0) * 0.5)
				var theta: float = end * (row + corner.y) / rows
				var normal := Vector3(cos(angle) * sin(theta), cos(theta), sin(angle) * sin(theta))
				surface.set_normal((normal / radius).normalized())
				surface.add_vertex(Vector3(-0.002, 0.43, 0) + normal * radius)
	var part := MeshInstance3D.new()
	part.mesh = surface.commit()
	part.material_override = view.material(Color("715443"))
	model.add_child(part)


## Sněhošlápek: two short legs on the ground (the same feet as a person), a round snow body and head
## facing +X, chestnut eyes, a carrot nose, a red scarf, red mittens and a blue knitted cap with a white band
## and a red pom-pom. Stays about as tall as a person (cap included), so he sits in the same seats.
func _snowman(model: Node3D, lod: int) -> void:
	var snow := Color("f3f8fb")
	var boots := Color("6b4a33")
	var red := Color("d8453a")
	for z in [-0.075, 0.075]:
		if lod < 2: _round(model, Vector3(0.02, 0.05, z), Vector3(0.13, 0.10, 0.09), boots)
		else: view.box(model, Vector3(0.13, 0.10, 0.09), Vector3(0.02, 0.05, z), boots)
	_round(model, Vector3(0, 0.215, 0), Vector3(0.28, 0.28, 0.28), snow)
	_round(model, Vector3(0, 0.44, 0), Vector3(0.22, 0.22, 0.22), snow)
	# The scarf: a collar round the neck and a tail hanging down the front.
	_round(model, Vector3(0, 0.335, 0), Vector3(0.20, 0.05, 0.20), red)
	_round(model, Vector3(0.13, 0.27, 0.03), Vector3(0.05, 0.12, 0.05), red)
	if lod < 2:
		for z in [-0.165, 0.165]: _round(model, Vector3(0.0, 0.27, z), Vector3.ONE * 0.085, red)
	# The cap: a knitted dome, a white band round the forehead and a pom-pom on top.
	_round(model, Vector3(0, 0.515, 0), Vector3(0.235, 0.13, 0.235), Color("3f7fc4"))
	_round(model, Vector3(0, 0.475, 0), Vector3(0.245, 0.04, 0.245), Color("f4f1ea"))
	_round(model, Vector3(-0.005, 0.60, 0), Vector3.ONE * 0.08, red)
	if lod == 0:
		for z in [-0.05, 0.05]: _round(model, Vector3(0.1, 0.425, z), Vector3.ONE * 0.03, Color("8b4a26"))
		for z in [-0.03, 0.0, 0.03]: _round(model, Vector3(0.11, 0.395, z), Vector3.ONE * 0.012, Color("6b3b2a"))
	if lod < 2: _round(model, Vector3(0.15, 0.43, 0), Vector3(0.10, 0.03, 0.03), Color("f08a2c"))


func _rabbit(model: Node3D, lod: int) -> void:
	var coat := Color("eee0c5")
	_round(model, Vector3(0, 0.1725 if lod == 2 else 0.20, 0), Vector3(0.40, 0.345 if lod == 2 else 0.29, 0.25), coat.darkened(0.04))
	_round(model, Vector3(0.17, 0.36, 0), Vector3(0.24, 0.25, 0.23), coat)
	for z in [-0.066, 0.066]:
		if lod < 2:
			var ear := _round(model, Vector3(0.14, 0.54, z), Vector3(0.065, 0.26, 0.055), coat)
			ear.rotation.x = signf(z) * 0.13
			if lod == 0:
				var inside := _round(model, Vector3(0.166, 0.55, z), Vector3(0.012, 0.18, 0.032), Color("d8aaa5"))
				inside.rotation.x = ear.rotation.x
		else:
			var ear: MeshInstance3D = view.box(model, Vector3(0.06, 0.26, 0.05), Vector3(0.14, 0.54, z), coat)
			ear.rotation.x = signf(z) * 0.13
	if lod < 2:
		_round(model, Vector3(-0.23, 0.22, 0), Vector3.ONE * 0.13, coat.lightened(0.12))
		for z in [-0.09, 0.09]:
			_round(model, Vector3(0.06, 0.045, z), Vector3(0.18, 0.09, 0.09), coat)
	if lod == 0:
		_round(model, Vector3(0.285, 0.34, 0), Vector3(0.085, 0.07, 0.12), coat.lightened(0.05))
		_round(model, Vector3(0.325, 0.355, 0), Vector3(0.025, 0.025, 0.035), Color("c08e8a"))
		for z in [-0.065, 0.065]:
			_round(model, Vector3(0.274, 0.39, z), Vector3.ONE * 0.022, Color("39494d"))


## The Christmas cap: a white band round the head, a soft red cone above it that leans back, and a
## white pom-pom on the tip. The same parts at LOD 0 and 1 (the segments follow the LOD), merged later.
## The band centre and radii come from the head, so variants with a different head keep the cap on.
func _cap(model: Node3D, band := Vector3(-0.002, 0.49, 0), band_radius := Vector2(0.127, 0.123), pom_segments := -1, pom_rings := -1) -> void:
	# Scale the cone with the head; the default values reproduce the original cap exactly.
	var sx := band_radius.x / 0.127
	var sz := band_radius.y / 0.123
	var ring := SurfaceTool.new()
	ring.begin(Mesh.PRIMITIVE_TRIANGLES)
	_frustum(ring, band, band_radius, band + Vector3(0, 0.045, 0), band_radius)
	_add_part(model, ring, Color.WHITE)
	# Three short segments; each one moves back and narrows, so the cone bends backwards like a soft cap.
	var rings := [[band + Vector3(0, 0.04, 0), Vector2(0.122 * sx, 0.118 * sz)], [band + Vector3(-0.018, 0.085, 0), Vector2(0.1 * sx, 0.097 * sz)], [band + Vector3(-0.043, 0.125, 0), Vector2(0.065 * sx, 0.062 * sz)], [band + Vector3(-0.068, 0.155, 0), Vector2(0.025 * sx, 0.024 * sz)]]
	var cone := SurfaceTool.new()
	cone.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings.size() - 1: _frustum(cone, rings[i][0], rings[i][1], rings[i + 1][0], rings[i + 1][1])
	_add_part(model, cone, Color("c8322b"))
	_round(model, band + Vector3(-0.068, 0.165, 0), Vector3(0.085 * sx, 0.085, 0.085 * sz), Color.WHITE, pom_segments, pom_rings)


## A tapered tube of this LOD's segments between two elliptic rings (bottom and top), facing outwards.
func _frustum(surface: SurfaceTool, bottom: Vector3, bottom_radius: Vector2, top: Vector3, top_radius: Vector2) -> void:
	var middle := (bottom + top) * 0.5
	for i in _segments:
		var a0 := TAU * i / _segments
		var a1 := TAU * (i + 1) / _segments
		var b0 := bottom + Vector3(cos(a0) * bottom_radius.x, 0.0, sin(a0) * bottom_radius.y)
		var b1 := bottom + Vector3(cos(a1) * bottom_radius.x, 0.0, sin(a1) * bottom_radius.y)
		var t0 := top + Vector3(cos(a0) * top_radius.x, 0.0, sin(a0) * top_radius.y)
		var t1 := top + Vector3(cos(a1) * top_radius.x, 0.0, sin(a1) * top_radius.y)
		_outward(surface, b0, t0, t1, middle)
		_outward(surface, b0, t1, b1, middle)


## One triangle, wound so that its front faces away from the middle of the tube.
func _outward(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, middle: Vector3) -> void:
	var centre := (a + b + c) / 3.0
	if (b - a).cross(c - a).dot(centre - middle) < 0.0:
		var swap := b
		b = c
		c = swap
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


func _add_part(model: Node3D, surface: SurfaceTool, color: Color) -> void:
	surface.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = surface.commit()
	part.material_override = view.material(color)
	model.add_child(part)
