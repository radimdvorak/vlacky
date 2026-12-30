extends RefCounted
const Art := preload("res://scripts/playground_art.gd")

static func vector(p: Vector3, scale: float) -> Vector3: return Vector3(p.x, p.z, p.y) * scale

static func beam(view, parent: Node3D, a: Vector3, b: Vector3, width: float, depth: float, color: Color) -> void:
	var p := vector(a, view.SCALE)
	var q := vector(b, view.SCALE)
	var node: MeshInstance3D = view.box(parent, Vector3(width * view.SCALE, depth * view.SCALE, p.distance_to(q)), (p + q) * 0.5, color)
	node.basis = Basis.looking_at(q - p, Vector3.UP)

static func build(view, feature, season: String) -> Dictionary:
	var root := Node3D.new()
	view.static_root.add_child(root)
	root.position = view.point(feature.transform.origin)
	root.rotation.y = -feature.transform.get_rotation()
	var fine := Node3D.new()
	view.static_root.add_child(fine)
	fine.transform = root.transform
	for part in Art.parts(season):
		var parent := fine if part.fine else root
		if part.get("slide", false):
			beam(view, parent, part.a, part.b, part.width, 3, part.color)
			for side in [-1, 1]: beam(view, parent, part.a + Vector3(side * part.width * 0.5, 0, 3), part.b + Vector3(side * part.width * 0.5, 0, 3), 2, 5, part.color.lightened(0.12))
		elif part.get("roof", false):
			var at: Vector3 = part.at
			var size: Vector3 = part.size
			var corners := [at + Vector3(-size.x / 2, -size.y / 2, 0), at + Vector3(size.x / 2, -size.y / 2, 0), at + Vector3(size.x / 2, size.y / 2, 0), at + Vector3(-size.x / 2, size.y / 2, 0)]
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in 4:
				for p in [corners[i], corners[(i + 1) % 4], at + Vector3(0, 0, size.z)]: surface.add_vertex(vector(p, view.SCALE))
			surface.generate_normals()
			var mesh := MeshInstance3D.new()
			mesh.mesh = surface.commit()
			mesh.material_override = view.material(part.color)
			parent.add_child(mesh)
		elif part.get("disc", false):
			view.cylinder(parent, part.size.x * view.SCALE * 0.5, part.size.z * view.SCALE, vector(part.at, view.SCALE), part.color)
		else: view.box(parent, vector(part.size, view.SCALE), vector(part.at, view.SCALE), part.color)
	view.pack_meshes(root)
	root.set_meta("playground_static", feature.id)
	view.pack_meshes(fine)
	for child in fine.get_children():
		child.reparent(view.static_root)
		child.set_meta("unmerged", true)
		child.visibility_range_end = view.detail_range
		child.visibility_range_end_margin = 3
		child.set_meta("distance_detail", true)
	fine.get_parent().remove_child(fine)
	fine.queue_free()
	# Only the suspended ropes and seat move; the structure stays merged.
	var pivot := Node3D.new()
	pivot.set_meta("animated", true)
	root.add_child(pivot)
	pivot.position = vector(Art.SWING_PIVOT, view.SCALE)
	for x in Art.SWING_ROPES: view.box(pivot, Vector3(2, Art.SWING_LENGTH, 2) * view.SCALE, Vector3(x, -Art.SWING_LENGTH * 0.5, 0) * view.SCALE, Color("e6d8af"))
	view.box(pivot, vector(Art.SWING_SEAT, view.SCALE), Vector3(0, -Art.SWING_LENGTH, 0) * view.SCALE, Color("bd7053"))
	view.pack_meshes(pivot)
	# The seat of the carousel turns with it; the platform and the pole stay.
	var carousel := Node3D.new()
	carousel.set_meta("animated", true)
	root.add_child(carousel)
	carousel.position = vector(Vector3(Art.CAROUSEL.x, Art.CAROUSEL.y, 0), view.SCALE)
	var seat := Art.carousel_seat(0.0)
	view.box(carousel, Art.CAROUSEL_SEAT * view.SCALE, vector(seat - Vector3(Art.CAROUSEL.x, Art.CAROUSEL.y, 0), view.SCALE), Art.CAROUSEL_SEAT_COLOR)
	view.pack_meshes(carousel)
	return {"swing": pivot, "carousel": carousel}
