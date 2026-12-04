extends RefCounted
## Small toy passengers. All LODs share the same feet, facing (+X) and dimensions.
var view
var _segments := 12
var _rings := 6


## `christmas` gives a person a red cap with a white pom-pom (LOD 0 and 1; they merge into the same mesh).
func build(renderer, kind: String, color: Color, lod: int, christmas := false) -> Node3D:
	view = renderer
	_segments = [12, 8, 6][lod]
	_rings = [6, 4, 2][lod]
	var model := Node3D.new()
	view.payload_root.add_child(model)
	if kind == "person": _person(model, color, lod, christmas)
	else: _rabbit(model, lod)
	return model


func _round(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = _segments
	mesh.rings = _rings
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
		if christmas: _cap(model, lod)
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


## The Christmas cap: a dome over the hair (a little wider, stopping above the eyes), red, and a
## white pom-pom on its top. Its rows and sides follow the hair, so both LODs stay in step.
func _cap(model: Node3D, lod: int) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 4 if lod == 0 else 2
	var radius := Vector3(0.13, 0.135, 0.127)
	for row in rows:
		for segment in _segments:
			for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var angle: float = TAU * (segment + corner.x) / _segments
				var theta: float = 1.0 * (row + corner.y) / rows
				var normal := Vector3(cos(angle) * sin(theta), cos(theta), sin(angle) * sin(theta))
				surface.set_normal((normal / radius).normalized())
				surface.add_vertex(Vector3(-0.002, 0.43, 0) + normal * radius)
	var part := MeshInstance3D.new()
	part.mesh = surface.commit()
	part.material_override = view.material(Color("c8322b"))
	model.add_child(part)
	_round(model, Vector3(0, 0.578, 0), Vector3.ONE * 0.075, Color.WHITE)
