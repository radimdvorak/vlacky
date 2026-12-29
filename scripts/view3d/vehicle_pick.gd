extends RefCounted
const RoadKind := preload("res://scripts/road_kind.gd")
## Physics-free picking of the displayed meshes, only when a tap ends.

## Capture cheap transforms on press, not triangle hits: a moving car must
## not escape from under the finger before a short tap has been released.
static func capture(view, screen: Vector2) -> Dictionary:
	var frames := {}
	var shapes := {}
	for id in view.models:
		frames[id] = view.models[id].global_transform
		shapes[id] = []
		for child in view.models[id].get_children():
			if child is MeshInstance3D and child.visible and child.mesh != null:
				shapes[id].append({"mesh": child.mesh, "transform": child.transform})
	for id in view._boats:
		var model: Node3D = view._boats[id]
		if not is_instance_valid(model) or not model.visible: continue
		var hull: MeshInstance3D = model.get_meta("hull")
		if hull.mesh == null: continue
		frames[id] = model.global_transform
		# Only the hull is tapped, not the wake or the pennant; the rocking pivot is part of its place.
		shapes[id] = [{"mesh": hull.mesh, "transform": (model.get_meta("pivot") as Node3D).transform * hull.transform}]
	return {"origin": view.camera.project_ray_origin(screen), "direction": view.camera.project_ray_normal(screen), "frames": frames, "shapes": shapes}


static func pick(view, screen: Vector2, snapshot: Dictionary = {}) -> int:
	var origin: Vector3 = view.camera.project_ray_origin(screen)
	var direction: Vector3 = view.camera.project_ray_normal(screen)
	if not snapshot.is_empty():
		origin = snapshot.origin
		direction = snapshot.direction
	var nearest := INF
	var selected := 0
	var poses = view.source.read_vehicles()
	for pose in poses:
		if not view.models.has(pose.id): continue
		var shift := Transform3D.IDENTITY
		if not snapshot.is_empty():
			if not snapshot.frames.has(pose.id): continue
			shift = snapshot.frames[pose.id] * view.models[pose.id].global_transform.affine_inverse()
		var distance := nearest
		if snapshot.has("shapes") and snapshot.shapes.has(pose.id):
			# Hold the visible mesh too: a LOD change must not move its silhouette
			# out from under the finger between press and release.
			for shape in snapshot.shapes[pose.id]:
				distance = minf(distance, _mesh_hit(shape.mesh, snapshot.frames[pose.id] * shape.transform, origin, direction, distance))
		else: distance = _hit(view.models[pose.id], origin, direction, nearest, shift)
		if distance >= nearest: continue
		nearest = distance
		selected = pose.id if pose.kind in ["locomotive", "car", "bus", RoadKind.TRUCK] else 0
		if pose.kind == "wagon" and pose.owner_id != 0:
			for head in poses:
				if head.kind == "locomotive" and head.owner_id == pose.owner_id: selected = head.id
	# Sailing boats are not in read_vehicles(); a held boat is carried, not driven, so it is not picked.
	for boat in view.source.read_boats():
		if boat.held or not view._boats.has(boat.id): continue
		var model: Node3D = view._boats[boat.id]
		if not is_instance_valid(model) or not model.visible: continue
		var distance := nearest
		if snapshot.is_empty():
			distance = _hit(model.get_meta("hull"), origin, direction, nearest)
		else:
			if not snapshot.shapes.has(boat.id): continue
			for shape in snapshot.shapes[boat.id]:
				distance = minf(distance, _mesh_hit(shape.mesh, snapshot.frames[boat.id] * shape.transform, origin, direction, distance))
		if distance >= nearest: continue
		nearest = distance
		selected = boat.id
	if selected != 0 and _hit(view.static_root, origin, direction, nearest - 0.001) < nearest - 0.001: return 0
	return selected


## Nearest standing figure (not one riding a vehicle), playground swing, ripe
## carrot or railway signal arm under the tap: {"kind":
## "cargo"|"swing"|"carrot"|"signal", "id": int}, empty when there is
## none. A figure behind a building is not picked; the swing is part
## of the scenery.
static func pick_play(view, screen: Vector2) -> Dictionary:
	var origin: Vector3 = view.camera.project_ray_origin(screen)
	var direction: Vector3 = view.camera.project_ray_normal(screen)
	var nearest := INF
	var result := {}
	for id in view.payloads:
		var model: Node3D = view.payloads[id]
		if not is_instance_valid(model) or not model.visible or view._payload_owners.get(id, 0) != 0: continue
		var distance := _hit(model, origin, direction, nearest)
		if distance >= nearest: continue
		nearest = distance
		result = {"kind": "cargo", "id": id}
	if not result.is_empty() and _hit(view.static_root, origin, direction, nearest - 0.001) < nearest - 0.001:
		result = {}
		nearest = INF
	for id in view.scenery._playground_swings:
		var pivot: Node3D = view.scenery._playground_swings[id]
		if not is_instance_valid(pivot): continue
		var distance := _hit(pivot, origin, direction, nearest)
		if distance < nearest:
			nearest = distance
			result = {"kind": "swing", "id": id}
	for entry in view._rail_signal_rig.get("entries", []):
		var pivot: Node3D = entry.get("pivot")
		if pivot == null or not is_instance_valid(pivot): continue
		var distance := _hit(pivot, origin, direction, nearest)
		if distance < nearest:
			nearest = distance
			result = {"kind": "signal", "id": int(entry.index)}
	for id in view.scenery._garden_carrots:
		var beds = view.scenery._garden_carrots[id]
		for bed in beds.keys():
			var carrots: Node3D = beds[bed]
			if not is_instance_valid(carrots) or not carrots.visible: continue
			var distance := _hit(carrots, origin, direction, nearest)
			if distance >= nearest: continue
			# Something in front of the carrot hides it; its own plot does not.
			var blocked := _hit(view.static_root, origin, direction, distance - 0.001, Transform3D.IDENTITY, view.scenery._garden_roots.get(id))
			if blocked < distance - 0.001: continue
			nearest = distance
			result = {"kind": "carrot", "id": id, "bed": bed}
	return result


## Sky Explorer occlusion probe (Etapa IV-C): does the static scenery
## (terrain plate, buildings, trees - everything under view.static_root)
## cross this ray before `limit` metres? One tap costs a handful of
## rays over the same AABB-culled triangle tests the vehicle tap uses,
## never a per-frame cost. Moving vehicles do not count: a train
## crossing the Moon hides it in the picture, but the tap still means
## the Moon behind the train - the same convention pick_play uses for
## scenery in front of a figure.
static func occludes(view, origin: Vector3, direction: Vector3, limit: float) -> bool:
	return _hit(view.static_root, origin, direction, limit) < limit


## Nearest static-scenery hit distance along a ray (INF-ish limit
## when nothing is hit): the balloon's tapped-landscape target.
static func ray_static(view, origin: Vector3, direction: Vector3, limit: float) -> float:
	if view == null or view.static_root == null:
		return limit
	return _hit(view.static_root, origin, direction, limit)


static func _hit(node: Node3D, origin: Vector3, direction: Vector3, limit: float, shift := Transform3D.IDENTITY, skip: Node3D = null) -> float:
	if node == skip: return limit
	if node.get_meta("ignore_pick", false): return limit
	# Invisible geometry never answers a ray (review P3-8): a
	# hidden subtree is pruned by the parent's visible check
	# below, and shadow-only casters (tunnel shadow shells) are
	# not scenery a tap can land the balloon on.
	if not node.visible: return limit
	if node is GeometryInstance3D and (node as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: return limit
	var nearest := limit
	if node is MeshInstance3D and node.mesh != null:
		nearest = _mesh_hit(node.mesh, shift * node.global_transform, origin, direction, nearest)
	elif node is MultiMeshInstance3D and node.multimesh != null:
		var multi: MultiMesh = node.multimesh
		var frame := shift * node.global_transform
		var inverse := frame.affine_inverse()
		if node.get_aabb().intersects_ray(inverse * origin, inverse.basis * direction) != null:
			var count := multi.instance_count if multi.visible_instance_count < 0 else multi.visible_instance_count
			for i in count:
				nearest = minf(nearest, _mesh_hit(multi.mesh, frame * multi.get_instance_transform(i), origin, direction, nearest))
	for child in node.get_children():
		if child is Node3D and child.visible: nearest = minf(nearest, _hit(child, origin, direction, nearest, shift, skip))
	return nearest


static func _mesh_hit(mesh: Mesh, transform: Transform3D, origin: Vector3, direction: Vector3, limit: float) -> float:
	var inverse := transform.affine_inverse()
	var local_origin := inverse * origin
	var local_direction := inverse.basis * direction
	if mesh.get_aabb().intersects_ray(local_origin, local_direction) == null: return limit
	# The cache belongs to the mesh, so a rebuilt/deleted mesh frees it too.
	if not mesh.has_meta("view3d_pick"): mesh.set_meta("view3d_pick", mesh.generate_triangle_mesh())
	var triangles: TriangleMesh = mesh.get_meta("view3d_pick")
	var hit := triangles.intersect_ray(local_origin, local_direction)
	if hit.is_empty(): return limit
	return minf(limit, origin.distance_to(transform * hit.position))
