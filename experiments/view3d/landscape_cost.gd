extends RefCounted
## Fixed-camera comparisons. Only whole batches beyond the near range are changed.
const NEAR_DEPTH := 24.0
const GROVES := ["crown", "cone", "trunk", "shrub", "blob"]
const FIELDS := ["fieldtile", "crop"]


static func apply(view, variant: String) -> int:
	var changed := 0
	var near_depth := NEAR_DEPTH
	if variant.begins_with("hide_"):
		near_depth = float(variant.trim_prefix("hide_"))
		variant = "no_groves"
	var keep := 1.0
	if variant.begins_with("density_"):
		keep = float(variant.trim_prefix("density_")) / 100.0
		variant = "density"
	var camera: Transform3D = view.camera.global_transform.affine_inverse()
	var cone: Mesh
	var crop: Mesh
	for node: MultiMeshInstance3D in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		var kind: String = node.get_meta("scenery_kind", "")
		if kind not in GROVES and kind not in FIELDS: continue
		var box := node.get_aabb()
		var center := camera * (node.global_transform * box.get_center())
		if -center.z - box.size.length() * 0.5 < near_depth: continue
		if (variant == "no_groves" and kind in GROVES) or (variant == "no_fields" and kind in FIELDS):
			# A camera mask keeps this diagnostic hidden even when the LOD updater
			# shows a new grove batch. Disable its shadow casting as well.
			node.layers = 0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif variant in ["unlit_far", "vertex_far", "lambert_far", "noshadow_far"] and kind in GROVES:
			# Diagnostics only: what the lighting of the distant foliage costs, and which cheaper
			# lighting keeps most of the look.
			var source: Material = node.material_override if node.material_override != null else node.multimesh.mesh.surface_get_material(0)
			var plain: StandardMaterial3D = source.duplicate()
			match variant:
				"unlit_far": plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				"vertex_far":
					plain.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
					plain.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
				"lambert_far": plain.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
				"noshadow_far": plain.disable_receive_shadows = true
			node.material_override = plain
		elif variant == "density" and kind in GROVES:
			if not thin(node, keep): continue
		elif kind == "cone" and variant in ["lean_groves", "lean_both"]:
			if cone == null: cone = cone_mesh(view.scenery)
			node.multimesh.mesh = cone
		elif kind == "crop" and variant in ["lean_fields", "lean_both"]:
			if crop == null: crop = crop_top(node.multimesh.mesh)
			node.multimesh.mesh = crop
		else:
			continue
		changed += 1
	return changed


## Keeps a fixed share of the instances of a batch, chosen by a hash of their index, so the
## trees that stay are spread over the whole grove. The batch must not be refreshed by the
## level-of-detail update afterwards (the caller freezes it).
static func thin(node: MultiMeshInstance3D, keep: float) -> bool:
	var multi := node.multimesh
	var count: int = multi.visible_instance_count if multi.visible_instance_count >= 0 else multi.instance_count
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for i in count:
		if float(posmod(i * 2654435761, 1000)) / 1000.0 >= keep: continue
		transforms.append(multi.get_instance_transform(i))
		colors.append(multi.get_instance_color(i))
	if transforms.size() == count: return false
	if multi.visible_instance_count >= 0:
		for i in transforms.size():
			multi.set_instance_transform(i, transforms[i])
			multi.set_instance_color(i, colors[i])
		multi.visible_instance_count = transforms.size()
	else:
		multi.instance_count = transforms.size()
		for i in transforms.size():
			multi.set_instance_transform(i, transforms[i])
			multi.set_instance_color(i, colors[i])
	return true


static func cone_mesh(scenery) -> ArrayMesh:
	# Retain the eight-sided outline, side normals and painted height gradient.
	# A cone's straight sides don't need the original extra horizontal ring.
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 8
	cone.rings = 0
	var mesh: ArrayMesh = scenery._two_tone(cone, 0.84, 1.0)
	mesh.surface_set_material(0, scenery._mesh("cone").surface_get_material(0))
	return mesh


static func crop_top(box: Mesh) -> ArrayMesh:
	# Keep the original top plane, position, normal, material and instance tint.
	# The sides of these thin crop segments are only meaningful from close up.
	var arrays := box.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var top := PackedInt32Array()
	for index in indices:
		if normals[index].y > 0.99: top.append(index)
	arrays[Mesh.ARRAY_INDEX] = top
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, box.surface_get_material(0))
	return mesh
