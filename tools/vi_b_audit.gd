extends SceneTree
## Character Art VI-B stage A audit (temporary probe, headless):
## for every look x normalized dress x LOD builds the real person shape with
## the walk attribute on and reports part membership, budgets, determinism,
## rigid-split completeness, ground contact for both techniques and a
## numeric leg-vs-torso cross-section pierce delta. Prints VI_B_AUDIT lines.

const CharacterModels := preload("res://scripts/view3d/character_models.gd")
const PersonWalk := preload("res://scripts/view3d/person_walk.gd")
const Rig := preload("res://scripts/view3d/person_rig.gd")
const Outfits := preload("res://scripts/person_outfits.gd")
const Looks := preload("res://scripts/person_looks.gd")


class StubView extends RefCounted:
	func _walk_mode_effective() -> String:
		return "shader"


func _rotate_z(p: Vector3, pivot: Vector3, angle: float) -> Vector3:
	var c := cos(angle)
	var s := sin(angle)
	var d := p - pivot
	return pivot + Vector3(d.x * c - d.y * s, d.x * s + d.y * c, d.z)


func _run() -> void:
	var stub = StubView.new()
	var problems: Array = []
	var max_tris := [0, 0, 0]
	var combos := 0
	for look in Looks.count():
		var dresses := {}
		for d in [0, 1, 2, 3, 4, 5, 6]:
			dresses[Outfits.normalize_dress(look, d)] = true
		var dress_list: Array = dresses.keys()
		dress_list.sort()
		for dress in dress_list:
			for lod in 3:
				combos += 1
				var shape = CharacterModels.new().person_shape(stub, lod, dress, look)
				var verts: PackedVector3Array = shape.vertices
				var walk: PackedVector2Array = shape.walk
				var tris: int = shape.triangles()
				max_tris[lod] = maxi(max_tris[lod], tris)
				var budget: int = [2500, 500, 100][lod]
				var flags: Array = []
				if tris > budget:
					flags.append("budget %d>%d" % [tris, budget])
				if lod < 2:
					if walk.size() != verts.size():
						flags.append("walk size %d != verts %d" % [walk.size(), verts.size()])
					# Determinism: a second build must be identical.
					var shape2 = CharacterModels.new().person_shape(stub, lod, dress, look)
					if shape2.vertices != verts or shape2.walk != walk or shape2.indices != shape.indices:
						flags.append("nondeterministic build")
					# Part membership and side correctness.
					var counts := {}
					var low_body := 0
					var side_bad := 0
					for i in verts.size():
						var code := int(round(walk[i].x))
						counts[code] = int(counts.get(code, 0)) + 1
						if code < 0 or code > 6:
							flags.append("bad code %d" % code)
							break
						var p := verts[i]
						if code == 0 and p.y < 0.085:
							low_body += 1
						if code == 1 and p.z < 0.0: side_bad += 1
						if code == 2 and p.z > 0.0: side_bad += 1
						if code == 3 and p.z < 0.0: side_bad += 1
						if code == 4 and p.z > 0.0: side_bad += 1
						if code == 5 and p.z < 0.0: side_bad += 1
						if code == 6 and p.z > 0.0: side_bad += 1
					if low_body > 0:
						flags.append("low body verts %d" % low_body)
					if side_bad > 0:
						flags.append("side-crossing verts %d" % side_bad)
					for needed in [1, 2, 3, 4]:
						if not counts.has(needed):
							flags.append("missing part %d" % needed)
					# Rigid split completeness on the coloured variant.
					var variant: ArrayMesh = shape.variant(Color.WHITE, true)
					var parts: Dictionary = PersonWalk.split_rigid_mesh(variant)
					if parts.is_empty():
						flags.append("rigid split empty")
					else:
						var split_tris := 0
						for key in ["body", "leg_pos", "leg_neg"]:
							var m: Mesh = parts[key]
							split_tris += (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
						if split_tris != tris:
							flags.append("split tris %d != %d" % [split_tris, tris])
					# Ground contact + pierce delta over the swing range.
					var contact := _contact_probe(verts, walk, parts)
					if not contact.is_empty():
						flags.append(contact)
					var pierce := _pierce_probe(verts, walk)
					if not pierce.is_empty():
						flags.append(pierce)
					print("VI_B_AUDIT look=%d dress=%d lod=%d tris=%d counts=%s flags=%s" % [
						look, dress, lod, tris, str(counts), str(flags)])
				else:
					# Determinism covers LOD 2 as well (static shape builds).
					var shape2 = CharacterModels.new().person_shape(stub, lod, dress, look)
					if shape2.vertices != verts or shape2.indices != shape.indices:
						flags.append("nondeterministic build")
					if not walk.is_empty():
						flags.append("LOD2 walk baked")
					print("VI_B_AUDIT look=%d dress=%d lod=2 tris=%d flags=%s" % [look, dress, tris, str(flags)])
				if not flags.is_empty():
					problems.append("look %d dress %d lod %d: %s" % [look, dress, lod, str(flags)])
	print("VI_B_AUDIT_SUMMARY combos=%d max_tris_lod0=%d lod1=%d lod2=%d problems=%d" % [
		combos, max_tris[0], max_tris[1], max_tris[2], problems.size()])
	for problem in problems:
		print("VI_B_PROBLEM ", problem)
	quit(1 if problems.size() > 0 else 0)


## Lowest deformed point for the reference shader deformation
## (angle*weight, CPU recomputation mirroring the GLSL formulas; it does
## not prove GLSL signs/uniforms) and for the production rigid pose
## computed from the split submeshes under the production pivot
## transforms, sampled over swing; neutral lowest point must be 0.
func _contact_probe(verts: PackedVector3Array, walk: PackedVector2Array, parts: Dictionary) -> String:
	var neutral_min := INF
	for p in verts:
		neutral_min = minf(neutral_min, p.y)
	var worst_shader := 0.0
	var worst_rigid := 0.0
	for swing in [-1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0]:
		var drop: float = PersonWalk.body_drop(swing)
		var min_shader := INF
		for i in verts.size():
			var code := int(round(walk[i].x))
			var w := clampf(walk[i].y, 0.0, 1.0)
			var p := verts[i]
			var pivot := Rig.pivot_for(code)
			var angle_full := Rig.limb_angle(code, swing)
			var ps := _rotate_z(p, pivot, angle_full * w) if w > 0.001 and code != 0 else p
			min_shader = minf(min_shader, ps.y - drop)
		var min_rigid := _rigid_min(parts, swing)
		worst_shader = maxf(worst_shader, absf(min_shader - neutral_min))
		worst_rigid = maxf(worst_rigid, absf(min_rigid - neutral_min))
		if min_shader < neutral_min - 0.0015 or min_rigid < neutral_min - 0.0015:
			return "penetration swing=%s shader_min=%.4f rigid_min=%.4f neutral=%.4f" % [
				str(swing), min_shader, min_rigid, neutral_min]
	if worst_shader > 0.004 or worst_rigid > 0.004:
		return "contact drift shader=%.4f rigid=%.4f neutral=%.4f" % [worst_shader, worst_rigid, neutral_min]
	return ""


## Production rigid minimum from the split submeshes: body verts take the
## instance drop, leg verts ride their pivot transform exactly as
## `RigidTechnique.apply` poses them.
func _rigid_min(parts: Dictionary, swing: float) -> float:
	var drop_y: float = -PersonWalk.body_drop(swing)
	var best := INF
	var body_mesh: Mesh = parts.get("body")
	if body_mesh != null:
		for v in (body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			best = minf(best, v.y + drop_y)
	for key in ["leg_pos", "leg_neg"]:
		var code: int = Rig.PART_LEG_ZPOS if key == "leg_pos" else Rig.PART_LEG_ZNEG
		var leg_mesh: Mesh = parts.get(key)
		if leg_mesh == null:
			continue
		var pivot_pos: Vector3 = Rig.pivot_for(code)
		var limb: Transform3D = Rig.limb_transform(code, swing)
		var pivot_tf := Transform3D(limb.basis, pivot_pos + Vector3(0.0, drop_y, 0.0))
		for v in (leg_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			best = minf(best, (pivot_tf * (v - pivot_pos)).y)
	return best


## Leg vertices versus the torso cross-section ellipse per 1 cm height bin.
## Reports only swing-induced worsening over the neutral pose.
func _pierce_probe(verts: PackedVector3Array, walk: PackedVector2Array) -> String:
	var bins := {}
	for i in verts.size():
		var code := int(round(walk[i].x))
		if code == 1 or code == 2:
			continue
		var p := verts[i]
		if p.y < 0.09 or p.y > 0.17:
			continue
		var b := int(floor(p.y / 0.01))
		var cur: Array = bins.get(b, [0.0, 0.0])
		cur[0] = maxf(float(cur[0]), absf(p.x))
		cur[1] = maxf(float(cur[1]), absf(p.z))
		bins[b] = cur
	if bins.is_empty():
		return ""
	var worst := 0.0
	var worst_neutral := 0.0
	for swing in [-1.0, 1.0]:
		for i in verts.size():
			var code := int(round(walk[i].x))
			if code != 1 and code != 2:
				continue
			var pivot := Rig.pivot_for(code)
			var angle := Rig.limb_angle(code, swing)
			var p := verts[i]
			var pr := _rotate_z(p, pivot, angle)
			for pair in [[p, false], [pr, true]]:
				var q: Vector3 = pair[0]
				var b := int(floor(q.y / 0.01))
				if not bins.has(b):
					continue
				var ab: Array = bins[b]
				var a := float(ab[0])
				var bb := float(ab[1])
				if a < 0.01 or bb < 0.01:
					continue
				var v := (q.x * q.x) / (a * a) + (q.z * q.z) / (bb * bb)
				if pair[1]:
					worst = maxf(worst, v)
				else:
					worst_neutral = maxf(worst_neutral, v)
	if worst > 1.35 and worst > worst_neutral + 0.30:
		return "leg pierce swing_v=%.2f neutral_v=%.2f" % [worst, worst_neutral]
	return ""


func _initialize() -> void:
	_run.call_deferred()
