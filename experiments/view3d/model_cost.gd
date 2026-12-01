extends RefCounted
## Cosmetic, fixed-LOD replacement inside the isolated benchmark only.
const Prototypes := preload("res://experiments/view3d/model_prototypes.gd")
const EXPECTED_TRIANGLES := {"car":2316,"wagon":2280,"tree":1152}

static func install(view, variant: String) -> Dictionary:
	var builder := Prototypes.new(view)
	var templates := {}
	var stats := {"cars":0,"wagons":0,"trees":0,"lod":0}
	if variant != "current":
		for kind in ["car", "wagon", "tree"]:
			var model := builder.build(kind, 0, variant == "textured")
			if model.get_child_count() != 1 or builder._triangles(model) != EXPECTED_TRIANGLES[kind]:
				push_error("Model prototype has missing or unexpected geometry: " + kind)
				model.free()
				return {}
			templates[kind] = {"mesh":model.get_child(0).mesh,"material":model.get_child(0).material_override}
			model.free()
	for id in view.models:
		var model: Node3D = view.models[id]
		var kind: String = model.get_meta("kind", "")
		if kind not in ["car", "wagon"]: continue
		stats["cars" if kind == "car" else "wagons"] += 1
		if variant == "current": continue
		var bounds: AABB = model.get_child(0).mesh.get_aabb()
		for child in model.get_children():
			model.remove_child(child)
			child.queue_free()
		var part := MeshInstance3D.new()
		part.mesh = templates[kind].mesh
		part.material_override = templates[kind].material
		var shape: AABB = part.mesh.get_aabb()
		part.scale = bounds.size / shape.size
		part.position = bounds.position - shape.position * part.scale
		model.add_child(part)
	# Replace broadleaf crowns in the existing spatial batches. Old trunks stay
	# in every variant (same baseline cost); the prototype trunk encloses them.
	# Conifers, bushes, contact shadows and all other scenery remain unchanged.
	var crown: Mesh = view.scenery._mesh("crown")
	for child in view.static_root.get_children():
		if not child is MultiMeshInstance3D or child.multimesh.mesh != crown: continue
		var source: MultiMesh = child.multimesh
		stats.trees += source.instance_count
		if variant == "current": continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = templates.tree.mesh
		multi.instance_count = source.instance_count
		for i in source.instance_count:
			var pose := source.get_instance_transform(i)
			var size := pose.basis.get_scale()
			var scale := Vector3(size.x / 1.78, (pose.origin.y + size.y * 0.5) / 2.67, size.z / 1.35)
			multi.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(scale), Vector3(pose.origin.x,0,pose.origin.z)))
		child.multimesh = multi
		child.material_override = templates.tree.material
	view._apply_subject()
	if stats.cars <= 0 or stats.wagons <= 0 or stats.trees <= 0:
		push_error("Model fixture has no target cars, wagons or broadleaf trees")
		return {}
	return stats

## Experimental LOD only; no per-tree nodes or changes to the game renderer.
class Adaptive extends RefCounted:
	var view
	var controller
	var templates := {}
	var vehicles: Array = []
	var groves: Array = []
	var stats := {"cars":0,"wagons":0,"trees":0,"lod":"adaptive","levels":[0,0,0],"changes":0}
	var next_update := 0
	var medium_threshold := 25.0
	var near_threshold := 100.0

	func _init(renderer, camera_controller) -> void:
		view = renderer
		controller = camera_controller
		medium_threshold = 40.0 if view.weak_gpu else 25.0
		stats.policy = "logical-px-v2"
		# The Moto G73 at 2000 x 900 pays 3-7 ms of P95 for the 100 / 25 px policy
		# (near view 37-39 ms against 33.3), so its hero mesh starts later.
		if OS.get_name() == "Android" and not view.weak_gpu:
			near_threshold = 160.0
			medium_threshold = 40.0
			stats.policy = "logical-px-v3-phone"
		stats.thresholds = [near_threshold, medium_threshold]

	func install() -> Dictionary:
		var builder := Prototypes.new(view)
		for kind in ["car", "wagon", "tree"]:
			templates[kind] = []
			for lod in 3:
				var model := builder.build(kind, lod, true)
				if model.get_child_count() != 1 or builder._triangles(model) <= 0:
					push_error("Adaptive prototype has no geometry")
					model.free()
					return {}
				templates[kind].append({"mesh":model.get_child(0).mesh,"material":model.get_child(0).material_override})
				model.free()
		for id in view.models:
			var model: Node3D = view.models[id]
			var kind: String = model.get_meta("kind", "")
			if kind not in ["car", "wagon"]: continue
			stats["cars" if kind == "car" else "wagons"] += 1
			var bounds: AABB = model.get_child(0).mesh.get_aabb()
			for child in model.get_children():
				model.remove_child(child)
				child.queue_free()
			var part := MeshInstance3D.new()
			model.add_child(part)
			vehicles.append({"part":part,"kind":kind,"bounds":bounds,"lod":-1})
		var crown: Mesh = view.scenery._mesh("crown")
		for child in view.static_root.get_children():
			if not child is MultiMeshInstance3D or child.multimesh.mesh != crown: continue
			var source: MultiMesh = child.multimesh
			var entries: Array = []
			for i in source.instance_count:
				var pose := source.get_instance_transform(i)
				var size := pose.basis.get_scale()
				var scale := Vector3(size.x / 1.78, (pose.origin.y + size.y * 0.5) / 2.67, size.z / 1.35)
				entries.append({"pose":Transform3D(Basis.IDENTITY.scaled(scale),Vector3(pose.origin.x,0,pose.origin.z)),"height":scale.y*2.67,"lod":-1})
			var batches: Array = []
			for lod in 3:
				var multi := MultiMesh.new()
				multi.transform_format = MultiMesh.TRANSFORM_3D
				multi.mesh = templates.tree[lod].mesh
				multi.instance_count = entries.size()
				multi.visible_instance_count = 0
				var batch := MultiMeshInstance3D.new()
				batch.multimesh = multi
				batch.material_override = templates.tree[lod].material
				batch.cast_shadow = child.cast_shadow
				batch.visible = false
				view.static_root.add_child(batch)
				batches.append(batch)
			child.hide()
			groves.append({"entries":entries,"batches":batches})
			stats.trees += entries.size()
		if stats.cars == 0 or stats.wagons == 0 or stats.trees == 0:
			push_error("Adaptive fixture has no target objects")
			return {}
		update(true)
		view._apply_subject()
		return stats

	func _level(center: Vector3, extent: float, previous: int) -> int:
		# Logical pixels are independent of render_factor and the frame guard.
		# Keep a cheap silhouette for shadows behind the camera, not a hero mesh.
		if view.camera.is_position_behind(center): return 2
		var height: float = view.camera.get_viewport().get_visible_rect().size.y / controller.current_render_factor()
		var distance := maxf(0.1, view.camera.global_position.distance_to(center))
		var pixels := extent * height / (2 * distance * tan(deg_to_rad(view.camera.fov) * 0.5))
		if previous == 0 and pixels >= near_threshold * 0.85: return 0
		if previous == 1 and pixels >= medium_threshold * 0.85 and pixels <= near_threshold * 1.15: return 1
		if previous == 2 and pixels <= medium_threshold * 1.15: return 2
		return 0 if pixels > near_threshold else (1 if pixels > medium_threshold else 2)

	func update(force := false) -> void:
		var now := Time.get_ticks_msec()
		if not force and now < next_update: return
		next_update = now + 250
		var levels := [0,0,0]
		for entry in vehicles:
			var bounds: AABB = entry.bounds
			var center: Vector3 = entry.part.get_parent().global_transform * bounds.get_center()
			var lod := _level(center,bounds.size[bounds.size.max_axis_index()],entry.lod)
			levels[lod] += 1
			if lod == entry.lod: continue
			if entry.lod >= 0: stats.changes += 1
			entry.lod = lod
			var part: MeshInstance3D = entry.part
			part.mesh = templates[entry.kind][lod].mesh
			part.material_override = templates[entry.kind][lod].material
			var shape := part.mesh.get_aabb()
			part.scale = bounds.size / shape.size
			part.position = bounds.position - shape.position * part.scale
		for grove in groves:
			var groups := [[],[],[]]
			var changed := force
			for entry in grove.entries:
				var lod := _level(entry.pose.origin + Vector3.UP * entry.height * 0.5,entry.height,entry.lod)
				levels[lod] += 1
				groups[lod].append(entry.pose)
				if lod != entry.lod:
					if entry.lod >= 0: stats.changes += 1
					changed = true
					entry.lod = lod
			if not changed: continue
			for lod in 3:
				var batch: MultiMeshInstance3D = grove.batches[lod]
				for i in groups[lod].size(): batch.multimesh.set_instance_transform(i,groups[lod][i])
				batch.multimesh.visible_instance_count = groups[lod].size()
				batch.visible = not groups[lod].is_empty()
		stats.levels = levels
