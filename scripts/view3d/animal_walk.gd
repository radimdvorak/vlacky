extends RefCounted
## Rendering techniques for the animal walk (Character Art VI-C): the
## shader driver and the rigid-parts driver drawn by the shared
## `PersonWalk` state (phase, strength ramps, slots and the LOD gate
## stay there; these classes only pose one animal from
## `phase_steps` + `strength` through `AnimalRig`). They mirror the
## person techniques in `person_walk.gd` method for method
## (`attach` / `apply_animal` / `release` / `destroy` / `is_rendered`)
## over the helper's state object, with two instance uniforms
## (`animal_phase`, `animal_strength`) instead of one swing, because
## the four legs run at different phase offsets.
##
## Shader: one opaque mesh gets the per-species walk material
## (`AnimalRig.shader_code`, the same fragment path as the person
## walk shader: vertex colour, roughness 0.95, baked specular). The
## vertex shader rotates each UV2-tagged part about its rig pivot and
## lifts the whole animal by the rig's ground-contact lift; at
## strength 0 every vertex stays in place and cast shadows follow the
## limbs. Releasing swaps in a fresh plain instance, freeing the
## instance-uniform slot, exactly like the person shader.
##
## Rigid: the template mesh is split once per source mesh by majority
## part code (see `split_animal_mesh`) into the body plus one submesh
## per rigid code (legs, and the tail where present; head and ears
## stay with the body, mirroring the person's static arms). Pivot
## nodes pose the parts with the same `AnimalRig.limb_transform` and
## ground lift the shader computes, on the plain `vertex_material()`,
## so no shader is ever created on this path. Releasing removes the
## pivots and restores the single template mesh on the same instance.
## Submeshes share the one bounded cache in `PersonWalk`
## (`animal_parts_for`, family-tagged entries under the shared limit)
## and are held directly by the state, so a cache drop can never
## strand a live animal. No mesh is generated per frame.

const Rig := preload("res://scripts/view3d/animal_rig.gd")


## Free every animal pivot hanging directly under the model.
static func clear_pivots(model: Node3D) -> void:
	if model == null:
		return
	for i in range(model.get_child_count() - 1, -1, -1):
		var child := model.get_child(i)
		if child.has_meta("animal_part"):
			model.remove_child(child)
			child.free()


## Split one UV2-tagged animal template mesh into the body submesh
## plus one submesh per included part code. A triangle belongs to a
## part when at least two of its three vertices carry that part code;
## everything else (body, the static head/ears in rigid mode, and
## mixed triangles at a seam, which then stay with the body so the
## surface never tears) goes to the body. UV2 is dropped (the plain
## material ignores it). Returns {} when the mesh has no UV2, is not a
## single surface, or the body bucket would be empty — the caller
## then leaves the animal on its single static mesh.
static func split_animal_mesh(source: Mesh, include_codes: Array) -> Dictionary:
	if source == null or source.get_surface_count() != 1:
		return {}
	var arrays: Array = source.surface_get_arrays(0)
	var verts_var = arrays[Mesh.ARRAY_VERTEX]
	var uvs_var = arrays[Mesh.ARRAY_TEX_UV2]
	if verts_var == null or uvs_var == null:
		return {}
	var verts: PackedVector3Array = verts_var
	var uvs: PackedVector2Array = uvs_var
	if verts.is_empty() or uvs.size() != verts.size():
		return {}
	var norms_var = arrays[Mesh.ARRAY_NORMAL]
	var norms: PackedVector3Array = norms_var if norms_var != null and (norms_var as PackedVector3Array).size() == verts.size() else PackedVector3Array()
	if norms.is_empty():
		norms.resize(verts.size())
		norms.fill(Vector3.UP)
	var cols_var = arrays[Mesh.ARRAY_COLOR]
	var cols: PackedColorArray = cols_var if cols_var != null and (cols_var as PackedColorArray).size() == verts.size() else PackedColorArray()
	if cols.is_empty():
		cols.resize(verts.size())
		cols.fill(Color.WHITE)
	var idx_var = arrays[Mesh.ARRAY_INDEX]
	var idx: PackedInt32Array = idx_var if idx_var != null else PackedInt32Array()
	var use_idx := not idx.is_empty()
	var tri_count := (idx.size() / 3) if use_idx else (verts.size() / 3)
	# Buckets: 0 = body, then one per included code. Packed arrays are
	# values, so every append goes back into its bucket dictionary.
	var buckets := {0: {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}}
	for code in include_codes:
		buckets[int(code)] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	var remaps := {}
	for key in buckets:
		remaps[key] = {}
	for t in tri_count:
		var ia: int = idx[t * 3] if use_idx else t * 3
		var ib: int = idx[t * 3 + 1] if use_idx else t * 3 + 1
		var ic: int = idx[t * 3 + 2] if use_idx else t * 3 + 2
		var counts := {}
		for vi in [ia, ib, ic]:
			var code := int(round(uvs[vi].x))
			counts[code] = int(counts.get(code, 0)) + 1
		var bucket := 0
		for code in counts:
			if int(counts[code]) >= 2 and buckets.has(code):
				bucket = int(code)
				break
		var data: Dictionary = buckets[bucket]
		var remap: Dictionary = remaps[bucket]
		var bv: PackedVector3Array = data.v
		var bn: PackedVector3Array = data.n
		var bc: PackedColorArray = data.c
		var bi: PackedInt32Array = data.i
		for vi in [ia, ib, ic]:
			if remap.has(vi):
				bi.append(int(remap[vi]))
			else:
				var at := bv.size()
				remap[vi] = at
				bv.append(verts[vi])
				bn.append(norms[vi])
				bc.append(cols[vi])
				bi.append(at)
		data.v = bv
		data.n = bn
		data.c = bc
		data.i = bi
		buckets[bucket] = data
		remaps[bucket] = remap
	if (buckets[0].i as PackedInt32Array).is_empty():
		return {}
	var out := {}
	for key in buckets:
		var data: Dictionary = buckets[key]
		if (data.i as PackedInt32Array).is_empty():
			continue
		var sets := []
		sets.resize(Mesh.ARRAY_MAX)
		sets[Mesh.ARRAY_VERTEX] = data.v
		sets[Mesh.ARRAY_NORMAL] = data.n
		sets[Mesh.ARRAY_COLOR] = data.c
		sets[Mesh.ARRAY_INDEX] = data.i
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sets)
		out["body" if int(key) == 0 else int(key)] = mesh
	return out


## Shader technique (VI-C): the per-species walk material plus the
## `animal_phase` / `animal_strength` instance uniforms. Mirrors the
## person `ShaderTechnique`, including the plain-instance swap on
## release (the only way to genuinely free the uniform slot) and the
## direct instance destruction on teardown.
class AnimalShaderTechnique extends RefCounted:
	var kind := "animal_shader"
	var _helper_ref = null
	var helper:
		get:
			return _helper_ref.get_ref() if _helper_ref != null else null
		set(value):
			_helper_ref = weakref(value) if value != null else null
	var walk_material: Material = null
	var plain_material: Material = null

	func _init(h, mat: Material) -> void:
		helper = h
		walk_material = mat

	func attach(st, model: Node3D, plain_mat: Material) -> bool:
		plain_material = plain_mat
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance == null:
			return false
		if not st.has_walk_material:
			instance.material_override = walk_material
			helper._register_physical_shader_instance(instance)
			st.has_walk_material = true
			st.held_time = 0.0
			helper.new_holders += 1
			helper.material_applies += 1
			st.animal_sent_phase = INF
			st.animal_sent_strength = -1.0
		elif instance.material_override != walk_material:
			# A LOD template swap put the plain material back under us:
			# re-apply on the same instance (no new uniform slot).
			instance.material_override = walk_material
			helper._register_physical_shader_instance(instance)
			helper.material_restores += 1
			helper.material_applies += 1
			st.animal_sent_phase = INF
			st.animal_sent_strength = -1.0
		return true

	func apply_animal(st, model: Node3D, phase_steps: float, strength: float) -> void:
		if absf(phase_steps - st.animal_sent_phase) <= helper.SEND_EPSILON \
				and absf(strength - st.animal_sent_strength) <= helper.SEND_EPSILON:
			return
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance == null:
			return
		instance.set_instance_shader_parameter("animal_phase", phase_steps)
		instance.set_instance_shader_parameter("animal_strength", strength)
		helper.param_writes += 1
		st.animal_sent_phase = phase_steps
		st.animal_sent_strength = strength

	func release(st, model: Node3D, plain_mat: Material) -> void:
		var effective: Material = plain_mat if plain_mat != null else plain_material
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance != null:
			helper._swap_plain_instance(model, instance, effective)
		st.has_walk_material = false
		st.applied_mode = ""
		st.technique = null
		st.animal_sent_phase = INF
		st.animal_sent_strength = -1.0
		st.decaying = false

	func destroy(st, model: Node3D) -> void:
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance != null:
			helper._unregister_physical_shader_instance(instance)
			instance.free()
			helper.slot_releases += 1
			helper.destroyed_instances += 1
		st.has_walk_material = false
		st.applied_mode = ""
		st.technique = null

	func is_rendered(_st, model: Node3D) -> bool:
		var instance: MeshInstance3D = helper._mesh_instance(model)
		return instance != null and instance.material_override is ShaderMaterial


## Rigid-parts technique (VI-C): body submesh on the figure's own mesh
## instance (child 0) plus one pivot node per rigid part code, scrubbed
## by `Rig.limb_transform` + `Rig.ground_lift`. Plain
## `vertex_material()` only. Mirrors the person `RigidTechnique`
## bookkeeping, including judging completeness against the parts the
## state itself holds (never the cache).
class AnimalRigidTechnique extends RefCounted:
	var kind := "animal_rigid"
	var _helper_ref = null
	var helper:
		get:
			return _helper_ref.get_ref() if _helper_ref != null else null
		set(value):
			_helper_ref = weakref(value) if value != null else null

	func _init(h) -> void:
		helper = h

	## Inner classes cannot call the outer script's statics unqualified;
	## this mirrors `clear_pivots` above for the same sweep.
	static func _clear_pivots(model: Node3D) -> void:
		if model == null:
			return
		for i in range(model.get_child_count() - 1, -1, -1):
			var child := model.get_child(i)
			if child.has_meta("animal_part"):
				model.remove_child(child)
				child.free()

	func attach(st, model: Node3D, plain_mat: Material) -> bool:
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance == null:
			return false
		var was_holder: bool = st.has_walk_material
		var swapped_source: Mesh = null
		if st.animal_applied:
			var intact: bool = not st.animal_parts.is_empty() and instance.mesh == st.animal_parts.get("body") \
				and st.animal_pivots.size() == st.animal_pivot_count and st.animal_pivot_count > 0
			if intact:
				for pivot in st.animal_pivots:
					if not is_instance_valid(pivot) or pivot.get_parent() != model:
						intact = false
						break
			if not intact:
				# A LOD template swap overwrote the body mesh (or pivots
				# died): tear the old pivots down and re-split below.
				_clear_pivots(model)
				st.animal_pivots.clear()
				st.animal_pivot_count = 0
				st.animal_applied = false
				st.has_walk_material = false
				st.applied_mode = ""
				st.technique = null
				swapped_source = st.animal_source_mesh
				st.animal_source_mesh = null
				st.animal_parts = {}
		if not st.animal_applied:
			var source := instance.mesh
			if source == null:
				helper._rigid_maybe_release_pending(swapped_source)
				return false
			var parts: Dictionary = helper.animal_parts_for(source, st.animal_kind)
			if parts.is_empty() or not parts.has("body"):
				helper._rigid_maybe_release_pending(swapped_source)
				return false
			st.animal_parts = parts
			st.animal_pivots.clear()
			for code in Rig.rigid_codes(st.animal_kind):
				if not parts.has(code):
					continue
				var pivot_pos: Vector3 = Rig.pivot_for(st.animal_kind, int(code))
				var pivot := Node3D.new()
				pivot.name = "AnimalPart%d" % int(code)
				pivot.position = pivot_pos
				pivot.set_meta("animal_part", int(code))
				var part_instance := MeshInstance3D.new()
				part_instance.mesh = parts[code]
				part_instance.material_override = plain_mat
				part_instance.cast_shadow = instance.cast_shadow
				part_instance.layers = instance.layers
				part_instance.position = -pivot_pos
				pivot.add_child(part_instance)
				model.add_child(pivot)
				st.animal_pivots.append(pivot)
			st.animal_pivot_count = st.animal_pivots.size()
			if st.animal_pivot_count == 0:
				helper._rigid_maybe_release_pending(swapped_source)
				return false
			instance.mesh = parts["body"]
			instance.material_override = plain_mat
			st.animal_source_mesh = source
			st.animal_applied = true
			if not st.animal_body_base_valid:
				st.animal_body_base = instance.transform
				st.animal_body_base_valid = true
			st.animal_sent_phase = INF
			st.animal_sent_strength = -1.0
			helper.animal_rigid_applies += 1
			helper.material_applies += 1
			if was_holder:
				st.has_walk_material = true
				helper.material_restores += 1
			else:
				st.has_walk_material = true
				st.held_time = 0.0
				helper.new_holders += 1
			if swapped_source != null and swapped_source != source:
				helper._rigid_maybe_release_pending(swapped_source)
		return true

	func apply_animal(st, model: Node3D, phase_steps: float, strength: float) -> void:
		if absf(phase_steps - st.animal_sent_phase) <= helper.SEND_EPSILON \
				and absf(strength - st.animal_sent_strength) <= helper.SEND_EPSILON:
			return
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance == null:
			return
		var lift: float = Rig.ground_lift(st.animal_kind, phase_steps, strength)
		var body_t: Transform3D = st.animal_body_base if st.animal_body_base_valid else instance.transform
		body_t.origin.y += lift
		instance.transform = body_t
		for pivot in st.animal_pivots:
			var code := int(pivot.get_meta("animal_part", 0))
			var limb: Transform3D = Rig.limb_transform(st.animal_kind, code, phase_steps, strength)
			var pivot_pos: Vector3 = Rig.pivot_for(st.animal_kind, code)
			pivot.transform = Transform3D(limb.basis, pivot_pos + Vector3(0.0, lift, 0.0))
		st.animal_sent_phase = phase_steps
		st.animal_sent_strength = strength
		helper.animal_rigid_writes += 1

	func release(st, model: Node3D, plain_mat: Material) -> void:
		var detached_source: Mesh = st.animal_source_mesh
		for pivot in st.animal_pivots:
			if is_instance_valid(pivot) and pivot.get_parent() == model:
				model.remove_child(pivot)
				pivot.free()
		st.animal_pivots.clear()
		st.animal_pivot_count = 0
		_clear_pivots(model)
		var instance: MeshInstance3D = helper._mesh_instance(model)
		var had_body_base: bool = st.animal_body_base_valid
		st.animal_body_base_valid = false
		if instance != null:
			if st.animal_source_mesh != null and instance.mesh == st.animal_parts.get("body"):
				instance.mesh = st.animal_source_mesh
			if had_body_base:
				instance.transform = st.animal_body_base
			if plain_mat != null:
				instance.material_override = plain_mat
		st.animal_applied = false
		st.animal_source_mesh = null
		st.animal_parts = {}
		st.applied_mode = ""
		st.technique = null
		st.has_walk_material = false
		st.animal_sent_phase = INF
		st.animal_sent_strength = -1.0
		st.decaying = false
		helper.animal_rigid_releases += 1
		helper.slot_releases += 1
		# Detach completes only a deferred release: the entry itself
		# leaves at template invalidation, FIFO eviction or reset, so
		# the next animal on this template never re-splits it.
		helper._rigid_maybe_release_pending(detached_source)

	func destroy(st, model: Node3D) -> void:
		release(st, model, null)

	func is_rendered(st, model: Node3D) -> bool:
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance == null or instance.mesh == null or st.animal_parts.is_empty():
			return false
		if instance.mesh != st.animal_parts.get("body") or st.animal_pivots.size() != st.animal_pivot_count or st.animal_pivot_count == 0:
			return false
		for pivot in st.animal_pivots:
			if not is_instance_valid(pivot) or pivot.get_parent() != model:
				return false
		return true
