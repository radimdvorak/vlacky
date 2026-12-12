extends RefCounted
const Rig := preload("res://scripts/view3d/person_rig.gd")
const AnimalRig := preload("res://scripts/view3d/animal_rig.gd")
const AnimalWalk := preload("res://scripts/view3d/animal_walk.gd")
## Character Art VI-A (pilot, default off): view-only walk cycle for person
## payloads. The gait phase comes from the pose DTO (`PayloadPose.walk_phase`,
## the cargo route phase in steps, itself derived from travelled distance),
## so it is exact, continuous across route segments and independent of frame
## rate. The strength ramps up over ~0.33 s of walking and back down over
## ~0.22 s when the walk ends, so the limbs settle to neutral and stop.
## Nothing here reads or writes simulation state beyond the pose DTO, and the
## pose itself is never modified.
##
## Deformation lives in one shared spatial shader: each vertex carries its
## body part and blend weight in UV2 (baked by `person_model.gd` only while
## a walk request is on), and the vertex shader rotates legs and arms
## around the hip/shoulder pivots by the single per-instance uniform
## `walk_swing` (= strength * cos(phase * PI), so the body bob peaks while
## the legs pass under it, matching the existing 2D/3D bounce).
##
## This helper owns the animation state per figure (phase, strength and
## its ramps, cap/hold/decay bookkeeping, LOD gate) and outputs only the
## swing; how a swing is drawn belongs to a small rendering technique
## (`Technique` below: shader today, rigid parts as the VI-A2 fallback, a
## future Skeleton3D technique can join without touching this state).
## `pick_technique(requested, powervr_required)` is the one place mapping
## the requested technique (RenderOptions) plus device capability to the
## technique that actually runs: requested -> unsafe on this device ->
## rigid parts -> otherwise static. Simulation and the pose DTO never
## learn which technique drew a figure.
##
## The walk material is put on an instance only while it walks or settles
## (and only in LOD 0/1, only for the nearest walkers up to the effective
## animated limit, at most `MAX_ANIMATED_LIMIT`): in Compatibility every
## instance carrying instance
## uniforms reserves a 16-slot block in a capped global uniform buffer, so a
## standing crowd must not hold walk materials. Templates always carry the
## plain vertex material; the helper restores it as soon as the swing
## settles to exactly zero.
##
## Slot lifetime (measured on Godot 4.7.2, `opengl3`): the 16-slot block is
## allocated per GeometryInstance RID (`material_storage.cpp`,
## `global_shader_parameters_instance_allocate`) and is NOT freed by swapping
## the material back — only destroying the instance frees it (probe: 400 walk
## instances overfilled the 4096-item desktop buffer with 144 errors;
## stripping 300 materials freed nothing, destroying them freed all; 400
## sequential walk-then-settle cycles with instance replacement: 0 errors).
## Settling therefore replaces the figure's MeshInstance3D with a fresh
## plain one (same mesh, material, layers, child index), which genuinely
## releases the slot, so the simultaneous cap is the only bound needed and
## an unbounded number of distinct figures can walk over a session.
##
## VI-A2 rigid-parts variant (default off, request "rigid"/"auto"):
## the same strength/phase/slot logic drives three rigid submeshes instead
## of the shader — body (everything else, arms included, static), left leg
## and right leg, derived once from the cached UV2 template mesh and shared
## by every instance of that variant. Legs rotate on hip-pivot `Node3D`s,
## the body and pivots take the same `body_drop(swing)` shift, and the
## material is the plain `vertex_material()` (UV2 ignored), so no shader is
## created and the PowerVR gate does not apply. A holder is still capped
## (draw calls now, not uniform slots: +2 per animated figure), and
## releasing a rigid figure just removes the pivots and restores the single
## template mesh — no instance swap is needed to free a uniform slot.
##
## VI-C animals: the same state machine (ramps, slots, cap, LOD gate)
## also drives the five toy animals when `RenderOptions.animal_walk_request`
## is on (default off, decided by the same `pick_technique`). Only the
## application diverges: animals get phase + strength (their four legs
## run at different offsets, `animal_rig.gd`) and their own shader /
## rigid drivers (`animal_walk.gd`), jointly capped with the persons at
## the one shared effective limit — there is no second pool. Person poses never reach
## the animal drivers and vice versa.

## Hard ceiling on simultaneously animated figures (16 slots each against
## ~1024 slots in a 16 KB mobile UBO leaves half the buffer for the scene
## and any other instance-uniform users). The requested limit
## (`RenderOptions.person_walk_max_animated`, default 32) is normalized
## onto the supported steps; 0 disables the walk entirely (technique
## NONE, equivalent to the request being off).
const MAX_ANIMATED_LIMIT := 32
const ANIMATED_LIMIT_STEPS := [0, 8, 16, 32]


## Normalize a requested animated limit onto the supported steps:
## unsupported values round down to the nearest smaller step, values
## above the hard ceiling clamp to it, negatives clamp to 0.
static func normalize_animated_limit(requested: int) -> int:
	var normalized := 0
	for step in ANIMATED_LIMIT_STEPS:
		if requested >= int(step):
			normalized = int(step)
	return normalized
## The DTO route stride in metres (`cargo.WALK_STRIDE` 22 world units *
## `WorldScale.SCALE`): one phase step per this much ground travel. Kept for
## the capture tool's shorter-step variant scaling.
const STEP_LENGTH := 0.44
## Limb stride of the 3D animation in metres (user decision, VI-A closing):
## shorter than the 2D bounce stride above, so the 3D gait cadence differs
## from the 2D bob rhythm — ground contact stays exact because the view
## compensates the (0.44-rhythm) bob and the shader drop follows the limbs.
const STRIDE_3D := 0.35
## Leg swing amplitude and hip pivot geometry come from the rig single
## source (`person_rig.gd`); the view substitutes them into `SHADER_CODE`
## and the ground-contact maths in tests reads them here.
const LEG_AMPLITUDE := Rig.LEG_AMPLITUDE
const HIP_HEIGHT := Rig.HIP_HEIGHT
const HIP_Z := Rig.HIP_Z
## Walk requests (`RenderOptions.person_walk_request`) and the techniques
## `pick_technique` can return. "auto" prefers the shader and falls back
## to rigid parts where the shader is unsafe; a future skeleton technique
## would slot into `pick_technique` as the new preferred safe technique.
const REQUEST_OFF := "off"
const REQUEST_AUTO := "auto"
const REQUEST_SHADER := "shader"
const REQUEST_RIGID := "rigid"
const TECHNIQUE_NONE := 0
const TECHNIQUE_SHADER := 1
const TECHNIQUE_RIGID := 2


## The one capability decision: requested technique -> unsafe here ->
## rigid parts -> static (NONE). The walk shader is unsafe on
## PowerVR-workaround devices while no variant is device-verified
## (`POWERVR_VARIANT_VERIFIED`, VLACKY-5); rigid parts need no shader and
## are safe there. Unknown/off requests stay static.
static func pick_technique(requested: String, powervr_required: bool) -> int:
	match requested:
		REQUEST_RIGID:
			return TECHNIQUE_RIGID
		REQUEST_SHADER, REQUEST_AUTO:
			if powervr_required and not POWERVR_VARIANT_VERIFIED:
				return TECHNIQUE_RIGID
			return TECHNIQUE_SHADER
	return TECHNIQUE_NONE
## Bounded rigid-submesh cache: one entry per source template mesh
## (persons: body + two legs; animals: body + part codes), shared by all
## instances of that variant and by both families together in the one
## cache, entries tagged with their family so a one-family reset never
## drops the other's entries. FIFO eviction of unpinned entries keeps
## the bound; `clear()` drops the whole cache (world reset).
const RIGID_CACHE_LIMIT := 64


## VI-B: every look x seasonal dress is rigid-eligible. The VI-A2 pilot
## gate (look 0 plain, look 2 skirt, look 0 winter coat) is gone: part
## tagging in `person_model.gd` is uniform across the catalogue (legs,
## arms, skirt/coat hem by side; everything else body), so eligibility is
## decided only by the mesh itself — `split_rigid_mesh` must find both leg
## buckets in the UV2-tagged template. Skirt and coat stay with the body
## in this technique (legs swing underneath their wide hems); the shader
## instead follows the hem at weight <= 0.45 by height.
## Effective forward lever (model metres from the hip pivot) of the lowest
## sole vertices, fitted on the LOD 0 mesh: rotating a leg by `a` moves its
## lowest point by `HIP_HEIGHT*(1-cos a) - FOOT_TOE_LEVER*|sin a|` (the
## back foot's toe dips below neutral at every swing angle except 0, the
## front foot's heel rises less), which is exactly the shader body shift.
const FOOT_TOE_LEVER := 0.067
## Mirrors `cargo.WALK_HOP_HEIGHT`: the walk-bob amplitude the view
## compensates in 3D while limbs animate (the 2D drawing keeps its bob).
const WALK_HOP_HEIGHT := 0.04
## Whether a walk-shader variant is verified to compile and render on the
## PowerVR BXM shader compiler. The branch-selected pivot+angle formulation
## deterministically crashes `GLSLCompileToUniflex` on Moto G73 (VLACKY-5:
## native SIGSEGV in the GL thread at the first walk-material draw,
## 2026-12-11; isolated on device: variable pivot and variable angle
## together in one rotation crash the compiler, each alone is fine). The
## mix formulation (`DEFORM_MIX`: four constant-pivot rotations blended by
## part) compiles in isolation, but the full production shader (with the
## fragment) still crashes on G73 — the remaining suspect is the fragment
## (every passing isolation variant had its fragment cut off by the vertex
## replacement). Until the fragment bisect verifies a full production
## variant on device this stays false and `pick_technique` falls back to
## rigid parts on workaround devices (static only when rigid is not
## wanted either).
const POWERVR_VARIANT_VERIFIED := false


## Vertical shift of the whole body that keeps the lowest foot point at its
## neutral height for a given swing (negative = the body rises a little at
## stride extremes, toe-off geometry). The shader applies the same shift.
static func body_drop(swing: float) -> float:
	var a := LEG_AMPLITUDE * swing
	return (1.0 - cos(a)) * HIP_HEIGHT - FOOT_TOE_LEVER * absf(sin(a))
## Strength ramps: about 0.33 s up, 0.22 s down to neutral.
const RAMP_UP := 3.0
const RAMP_DOWN := 4.5
## An evicted holder (cap or hysteresis) decays to neutral over the same
## ~0.22 s instead of snapping to the plain material; a replacement gets
## its slot only after the decay releases it. Immediate release stays for
## LOD 2 (far away, so the snap is invisible), first-person hiding and
## removal, where waiting would only strand the material.
## Minimum time a holder keeps its slot before the cap selection may evict
## it, so a camera orbit cannot flap slots back and forth.
const MIN_HOLD_SECONDS := 1.0
## Swing writes below this delta are skipped; the settle swap destroys the
## instance, so no exact-zero write is needed before it goes.
const SEND_EPSILON := 0.0005

## VI-A3 gait-shape profiles (`RenderOptions.person_gait_profile`):
## "baseline" is the plain cosine; "flat" saturates toward the stride
## extremes (dwell at touchdown/toe-off, steeper passing slope);
## "cubic" sharpens the sine (1.5u-0.5u^3: zero slope at the extremes,
## 1.5x slope at passing). Both keep amplitude 1 and the same passing
## slope factor, so `body_drop(swing)` and ground contact are
## unchanged by construction — only the time course changes. The
## shaped swing value feeds both techniques, so the shader needs no
## GLSL change for the profile. Default (user-approved after VI-A3)
## is "cubic"; "baseline"/"flat" stay available as switches.
const GAIT_BASELINE := "baseline"
const GAIT_FLAT := "flat"
const GAIT_CUBIC := "cubic"

## The swing sent for one DTO phase (in steps, 0..2) at a given strength:
## stride extremes at phase 0/1, legs passing under the body at 0.5/1.5.
static func swing_for(phase_steps: float, strength: float, profile: String = GAIT_CUBIC) -> float:
	var u := cos(phase_steps * PI)
	var shaped := u
	match profile:
		GAIT_FLAT:
			shaped = u * 1.5 / (1.0 + 0.5 * absf(u))
		GAIT_CUBIC:
			shaped = u * (1.5 - 0.5 * u * u)
	return strength * shaped


## The swing for a travelled route distance in metres at the 3D limb
## stride: the distance is continuous across route segments (unlike the
## wrapping 2D phase), so the gait never jumps at segment boundaries.
static func swing_for_distance(distance_m: float, strength: float, profile: String = GAIT_CUBIC) -> float:
	return swing_for(distance_m / STRIDE_3D, strength, profile)


class State extends RefCounted:
	var strength := 0.0
	var sent_swing := INF
	## Slot holder in either mode: shader material on the instance, or the
	## rigid leg pivots applied. The cap counts both the same way.
	var has_walk_material := false
	## Which application path currently drives the figure: "" (none),
	## "shader" or "rigid". Set on apply, cleared on release.
	var applied_mode := ""
	## The rendering technique currently driving this figure (draws the
	## swing; owns no gait state). Null while not a holder.
	var technique = null
	## Rigid path: the full template mesh the submeshes were split from
	## (restored on release), the split parts held directly (body/legs stay
	## valid even if the derived cache evicts this source — the cache must
	## never be the only reference a live figure depends on), and the live
	## hip-pivot nodes.
	var rigid_applied := false
	var rigid_source_mesh: Mesh = null
	var rigid_parts := {}
	var rigid_pivots: Array = []
	## Animal path (VI-C): same state machine and slot bookkeeping, own
	## application fields. `animal_kind` is restamped from the pose on
	## every apply (the still-character path carries no kind metadata).
	var animal_kind := ""
	var animal_applied := false
	var animal_source_mesh: Mesh = null
	var animal_parts := {}
	var animal_pivots: Array = []
	var animal_pivot_count := 0
	var animal_body_base := Transform3D()
	var animal_body_base_valid := false
	var animal_sent_phase := INF
	var animal_sent_strength := -1.0
	## Body instance local transform captured at attach; the VI-A3
	## torso sway composes onto this base every apply (never onto the
	## previous frame's pitched transform, which would accumulate).
	var rigid_body_base := Transform3D()
	var rigid_body_base_valid := false
	## Sway value last written by rigid apply (part of the write
	## epsilon: a sway change must re-pose even at a steady swing).
	var rigid_sent_sway := 0.0
	## Seconds accumulated while actually holding the walk material (the
	## cap selection's minimum-hold gate).
	var held_time := 0.0
	## Evicted while still walking: fading to neutral on the decaying
	## path, still occupying a slot until the fade releases it.
	var decaying := false


## A rendering technique: draws one swing on one figure. Small on
## purpose — `attach` puts the figure into the technique (material on /
## parts built), `apply` poses the given swing, `release` returns the
## figure to its single plain template mesh, `is_rendered` reports
## whether this technique really draws right now (ground-contact checks
## follow it, e.g. after a LOD template swap overwrote the body mesh).
## Techniques own no gait state: phase, strength, ramps, cap selection
## and LOD rules all stay in `PersonWalk`/`WorldView`; the only input is
## the swing. A future Skeleton3D technique implements the same four
## methods (attach builds the Skeleton3D/Skin, apply sets bone poses
## from `Rig.limb_transform`, release restores the plain mesh).
class Technique extends RefCounted:
	var kind := ""
	## Weak back-reference to the owning `PersonWalk`: the helper caches
	## its techniques while a technique needs the helper's counters and
	## cache, and a strong cycle would leak the helper (and its walk
	## materials' RIDs) at exit.
	var _helper_ref = null
	var helper:
		get:
			return _helper_ref.get_ref() if _helper_ref != null else null
		set(value):
			_helper_ref = weakref(value) if value != null else null

	func _init(h = null) -> void:
		helper = h

	func attach(_st, _model: Node3D, _plain_material: Material) -> bool:
		return false

	func apply(_st, _model: Node3D, _swing: float) -> void:
		pass

	## Animal path (VI-C): pose from gait phase + strength instead of a
	## single swing (the four legs run at different phase offsets).
	func apply_animal(_st, _model: Node3D, _phase_steps: float, _strength: float) -> void:
		pass

	func release(_st, _model: Node3D, _plain_material: Material) -> void:
		pass

	## Teardown just before the model itself is freed: like `release`, but
	## the shader technique destroys its instance directly instead of
	## allocating a fresh plain one for a model that is going away.
	func destroy(st, model: Node3D) -> void:
		release(st, model, null)

	func is_rendered(_st, _model: Node3D) -> bool:
		return false


## Shader technique (VI-A, behavior unchanged): the shared walk material
## plus the per-instance `walk_swing` uniform. Releasing swaps in a fresh
## plain instance, which destroys the walk instance and genuinely frees
## its 16-slot uniform block (see the slot-lifetime note at the top).
class ShaderTechnique extends Technique:
	var walk_material: Material = null
	## Last plain material seen at attach; a teardown release may not
	## carry one (e.g. `destroy_held_instance`).
	var plain_material: Material = null

	func _init(h, mat: Material) -> void:
		helper = h
		kind = "shader"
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
			st.sent_swing = INF
		elif instance.material_override != walk_material:
			# The flag alone is not trusted: the LOD assignment swaps the
			# plain template material under us, so re-apply whenever the
			# instance does not currently carry it — on the same instance
			# (no new slot).
			instance.material_override = walk_material
			helper._register_physical_shader_instance(instance)
			helper.material_restores += 1
			helper.material_applies += 1
			st.sent_swing = INF
		return true

	func apply(st, model: Node3D, swing: float) -> void:
		if absf(swing - st.sent_swing) <= helper.SEND_EPSILON:
			return
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance == null:
			return
		instance.set_instance_shader_parameter("walk_swing", swing)
		helper.param_writes += 1
		st.sent_swing = swing

	func release(st, model: Node3D, plain_mat: Material) -> void:
		var effective: Material = plain_mat if plain_mat != null else plain_material
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance != null:
			helper._swap_plain_instance(model, instance, effective)
		st.has_walk_material = false
		st.applied_mode = ""
		st.technique = null
		st.sent_swing = INF
		st.decaying = false

	func destroy(st, model: Node3D) -> void:
		# Direct destruction (the pre-technique behavior): freeing the walk
		# instance frees its uniform slot; no fresh plain instance is
		# allocated for a model that is about to be freed anyway.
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


## Rigid-parts technique (VI-A2): body submesh on the figure's own mesh
## instance (child 0, so wish bubbles and LOD swaps keep working) plus
## two leg meshes on hip-pivot nodes, posed by `Rig.limb_transform` and
## the shared `body_drop`. Plain `vertex_material()` only — no shader is
## created. Releasing frees the pivots and restores the single mesh on
## the same instance (no uniform slot exists to free).
class RigidTechnique extends Technique:
	func _init(h) -> void:
		helper = h
		kind = "rigid"

	func attach(st, model: Node3D, plain_mat: Material) -> bool:
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance == null:
			return false
		var was_holder: bool = st.has_walk_material
		var swapped_source: Mesh = null
		if st.rigid_applied:
			# Completeness is judged against the parts this state itself
			# holds, never through the derived cache: an evicted cache
			# entry must not strand a live figure on its body submesh.
			var intact: bool = not st.rigid_parts.is_empty() and instance.mesh == st.rigid_parts.get("body") \
				and st.rigid_pivots.size() == 2 \
				and is_instance_valid(st.rigid_pivots[0]) and is_instance_valid(st.rigid_pivots[1])
			if not intact:
				# A LOD template swap overwrote the body mesh (or pivots
				# died): tear the old pivots down and re-split below.
				helper._clear_rigid_pivots(model)
				st.rigid_pivots.clear()
				st.rigid_applied = false
				st.has_walk_material = false
				st.applied_mode = ""
				st.technique = null
				swapped_source = st.rigid_source_mesh
				st.rigid_source_mesh = null
				# Detach by reference replacement: the shared parts dict
				# belongs to the cache and every other holder of the old
				# source; clearing it would strand them all. The pending
				# release for the swapped-away source completes below
				# (fresh attach succeeded or not).
				st.rigid_parts = {}
		if not st.rigid_applied:
			var source := instance.mesh
			if source == null:
				helper._rigid_maybe_release_pending(swapped_source)
				return false
			var parts: Dictionary = helper.rigid_parts_for(source)
			if parts.is_empty():
				helper._rigid_maybe_release_pending(swapped_source)
				return false
			st.rigid_parts = parts
			for side in [1, -1]:
				var code: int = helper.Rig.PART_LEG_ZPOS if side > 0 else helper.Rig.PART_LEG_ZNEG
				var pivot_pos: Vector3 = helper.Rig.pivot_for(code)
				var pivot := Node3D.new()
				pivot.name = "RigidLegZpos" if side > 0 else "RigidLegZneg"
				pivot.position = pivot_pos
				pivot.set_meta("rigid_leg", side)
				var leg := MeshInstance3D.new()
				leg.mesh = parts["leg_pos"] if side > 0 else parts["leg_neg"]
				leg.material_override = plain_mat
				leg.cast_shadow = instance.cast_shadow if helper.rigid_leg_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				leg.layers = instance.layers
				leg.position = -pivot_pos
				pivot.add_child(leg)
				model.add_child(pivot)
				st.rigid_pivots.append(pivot)
			instance.mesh = parts["body"]
			instance.material_override = plain_mat
			st.rigid_source_mesh = source
			st.rigid_applied = true
			if not st.rigid_body_base_valid:
				# Capture the base once per node lifetime: a LOD 0<->1
				# re-attach on the same instance must not adopt the
				# already sway-pitched transform as the new base
				# (the rotation would accumulate across swaps).
				st.rigid_body_base = instance.transform
				st.rigid_body_base_valid = true
			st.sent_swing = INF
			helper.rigid_applies += 1
			helper.material_applies += 1
			if was_holder:
				st.has_walk_material = true
				helper.material_restores += 1
			else:
				st.has_walk_material = true
				st.held_time = 0.0
				helper.new_holders += 1
			helper._rigid_maybe_release_pending(swapped_source)
		return true

	func apply(st, model: Node3D, swing: float) -> void:
		if absf(swing - st.sent_swing) <= helper.SEND_EPSILON \
				and helper.torso_sway_deg == st.rigid_sent_sway:
			return
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance == null:
			return
		var drop_y: float = -helper.body_drop(swing)
		var body_t: Transform3D = st.rigid_body_base if st.rigid_body_base_valid else instance.transform
		body_t.origin.y = drop_y
		if helper.torso_sway_deg != 0.0:
			# VI-A3 rigid-only torso sway: pitch the whole body mesh
			# (head/arms included, same mesh) about the hip pivot by
			# sway*swing, composed onto the preserved local transform
			# so the hip point stays at hip height + body_drop.
			var rot := Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(helper.torso_sway_deg) * swing)
			var hip := Vector3(0.0, HIP_HEIGHT, 0.0)
			var origin: Vector3 = body_t.basis * (hip + Vector3(0.0, drop_y, 0.0) - rot * hip)
			origin.x += body_t.origin.x
			origin.z += body_t.origin.z
			body_t = Transform3D(body_t.basis * rot, origin)
		instance.transform = body_t
		for pivot in st.rigid_pivots:
			var side := int(pivot.get_meta("rigid_leg", 1))
			var code: int = helper.Rig.PART_LEG_ZPOS if side > 0 else helper.Rig.PART_LEG_ZNEG
			var limb: Transform3D = helper.Rig.limb_transform(code, swing)
			var pivot_pos: Vector3 = helper.Rig.pivot_for(code)
			pivot.transform = Transform3D(limb.basis, pivot_pos + Vector3(0.0, drop_y, 0.0))
		st.sent_swing = swing
		st.rigid_sent_sway = helper.torso_sway_deg
		helper.rigid_writes += 1

	func release(st, model: Node3D, plain_mat: Material) -> void:
		var detached_source: Mesh = st.rigid_source_mesh
		for pivot in st.rigid_pivots:
			if is_instance_valid(pivot) and pivot.get_parent() == model:
				model.remove_child(pivot)
				pivot.free()
		st.rigid_pivots.clear()
		helper._clear_rigid_pivots(model)
		var instance: MeshInstance3D = helper._mesh_instance(model)
		var had_body_base: bool = st.rigid_body_base_valid
		st.rigid_body_base_valid = false
		if instance != null:
			# Restore from what this state holds (never via the cache, so
			# an evicted entry cannot strand the body submesh).
			if st.rigid_source_mesh != null and instance.mesh == st.rigid_parts.get("body"):
				instance.mesh = st.rigid_source_mesh
			if had_body_base:
				# Restore the whole pre-attach local transform (basis
				# and origin): resetting only Y would strand the X
				# shift the hip-pivot sway rotation leaves behind.
				instance.transform = st.rigid_body_base
			else:
				var body_t := instance.transform
				body_t.origin.y = 0.0
				instance.transform = body_t
			if plain_mat != null:
				instance.material_override = plain_mat
		st.rigid_applied = false
		st.rigid_source_mesh = null
		# Detach from the shared parts dict by reference replacement (the
		# dict itself belongs to the cache and every other holder).
		st.rigid_parts = {}
		st.applied_mode = ""
		st.technique = null
		st.has_walk_material = false
		st.sent_swing = INF
		st.rigid_sent_sway = 0.0
		st.decaying = false
		helper.rigid_releases += 1
		helper.slot_releases += 1
		helper._rigid_maybe_release_pending(detached_source)

	func is_rendered(st, model: Node3D) -> bool:
		# Rendered only while the body submesh this state holds and both
		# leg pivots are really in place: a LOD template swap overwrites
		# the body mesh (the pivots still hang from the old level until
		# re-attach).
		var instance: MeshInstance3D = helper._mesh_instance(model)
		if instance == null or instance.mesh == null or st.rigid_parts.is_empty():
			return false
		if instance.mesh != st.rigid_parts.get("body") or st.rigid_pivots.size() != 2:
			return false
		for pivot in st.rigid_pivots:
			if not is_instance_valid(pivot):
				return false
		return true


var _states := {}
## Diagnostics: instance-parameter writes and material applications (tests
## and measurement). `material_applies` counts every application (new
## holders plus restores) for compatibility; the split counters below rate
## assignment churn on device benchmarks: `new_holders` are genuinely new
## slot assignments, `material_restores` put the walk material back on the
## same instance after a LOD template swap overwrote it with the plain
## template material (`model_lod._set_mesh`), and `destroyed_instances`
## are walk instances destroyed by a settle/eviction swap or immediately
## before a model teardown — each destruction frees one uniform slot.
var param_writes := 0
var material_applies := 0
var new_holders := 0
var material_restores := 0
var destroyed_instances := 0
## Slot destructions (alias of `destroyed_instances`).
var slot_releases := 0
## Rigid-path diagnostics: submesh sets built, first applications, releases
## (pivot teardown + single-mesh restore) and pose writes (transform sets
## past the swing epsilon). `slot_releases` counts rigid releases too, so
## benchmark snapshots stay comparable across modes.
var rigid_mesh_builds := 0
var rigid_applies := 0
var rigid_releases := 0
var rigid_writes := 0
## Animal rigid-path diagnostics (VI-C), counted separately so person
## benchmark snapshots stay comparable when animals are off.
var animal_rigid_builds := 0
var animal_rigid_applies := 0
var animal_rigid_releases := 0
var animal_rigid_writes := 0
## Whether rigid leg pivots cast shadows. Default true (unchanged
## appearance); a measurement-only switch (`false` saves the legs' shadow
## draw calls) — the appearance call stays with the user.
var rigid_leg_shadow := true
## VI-A3 switches, fed from RenderOptions by the view each sync
## (defaults: cubic profile, no sway): gait shape profile for
## `swing_for_distance`, and rigid-only whole-body pitch sway in
## degrees at full swing (0 = off; the shader path ignores it).
var gait_profile: String = GAIT_CUBIC
var torso_sway_deg := 0.0
var _rigid_cache := {}
## Family tag per cached source ("person" / "animal"): the one shared
## cache holds both families under the single `RIGID_CACHE_LIMIT`, and
## a one-family reset (`clear_person_rigid_cache`, the animal template
## drop) removes only its own family's entries.
var _rigid_cache_group := {}
## Sources whose variant lifetime ended while a live figure still drew
## from them (`release_rigid_source` refused): released automatically when
## the last holder detaches (release, destroy, forget, or LOD source swap).
var _rigid_pending_release := {}
## Physical shader-instance ledger (diagnostic): instance ids of every
## MeshInstance3D that ever received a walk ShaderMaterial (persons or
## animals), mapped to a weak reference so `physical_shader_instances()`
## can count the still-living ones. Registration is O(1) at attach and
## the ledger stays bounded during play (eager unregister on our free
## paths plus an amortized dead sweep in registration past twice the
## hard limit; see `_register_physical_shader_instance`); nothing here
## runs per frame. The uniform block of a
## walk instance is freed only when the instance itself is destroyed —
## swapping its material back to plain does not free it — so this count
## (not the holder count) is what must stay within the animated limit.
var _physical_shader_ids := {}
## Technique instances: one rigid driver, one shader driver per walk
## material (matte/PowerVR variants are distinct materials).
var _rigid_technique = null
var _shader_techniques := {}
## Animal techniques (VI-C): one rigid driver plus one shader driver
## per species material. Their derived submeshes live in the one shared
## `_rigid_cache` above (family-tagged "animal", same bound and pinning
## as the persons); live states hold their parts directly, so a cache
## drop can never strand a live animal, and a detach only completes a
## deferred (pending) release — entries otherwise leave at template
## invalidation, FIFO eviction or reset, never at the last detach.
var _animal_rigid_technique = null
var _animal_shader_techniques := {}


func state_count() -> int:
	return _states.size()


func has_state(id: int) -> bool:
	return _states.has(id)


func strength_of(id: int) -> float:
	var st: State = _states.get(id)
	return st.strength if st != null else 0.0


## Instances currently carrying the walk material (diagnostics and tests;
## bounded by the caller's simultaneous cap).
func slot_count() -> int:
	var holders := 0
	for id in _states:
		if (_states[id] as State).has_walk_material:
			holders += 1
	return holders


## Whether the figure currently carries the walk material (holds a slot).
func is_holder(id: int) -> bool:
	var st: State = _states.get(id)
	return st != null and st.has_walk_material


## Strength the instance actually renders right now: the tracked strength
## only while its mesh instance really carries a walk shader material.
## After a LOD template swap overwrote the material, at LOD 2 or hidden,
## or for a figure that never won a slot this is 0 — the view's ground
## contact compensation must follow this, not the tracked strength, or a
## plain-material figure would stand sunken by the uncompensated lift.
## Any walk variant counts (the template material is a plain
## StandardMaterial3D, never a ShaderMaterial).
func rendered_strength(id: int, model: Node3D) -> float:
	var st: State = _states.get(id)
	if st == null or not st.has_walk_material or st.strength <= 0.0 or model == null:
		return 0.0
	if st.technique != null:
		return st.strength if st.technique.is_rendered(st, model) else 0.0
	var instance := _mesh_instance(model)
	if instance == null or not (instance.material_override is ShaderMaterial):
		return 0.0
	return st.strength


## Seconds the figure has continuously held its slot (0 without a state).
func hold_time_of(id: int) -> float:
	var st: State = _states.get(id)
	return st.held_time if st != null else 0.0


## Whether the figure is an evicted holder fading to neutral (it still
## occupies its slot until the fade finishes).
func is_decaying(id: int) -> bool:
	var st: State = _states.get(id)
	return st != null and st.decaying


## Ids of all current slot holders (the view's cap selection enumerates
## them to release figures that fell out of candidacy).
func holder_ids() -> PackedInt64Array:
	var ids := PackedInt64Array()
	for id in _states:
		if (_states[id] as State).has_walk_material:
			ids.append(id)
	return ids


## Register one physical instance that just received a walk
## ShaderMaterial (either family), O(1) at attach time. Re-registering
## the same instance (a restore after a LOD template swap) just
## refreshes its weak reference (an instance id may be reused after
## the original dies). The ledger stays bounded without per-frame
## work: our own free paths unregister eagerly (see
## `_unregister_physical_shader_instance`), and past twice the hard
## animated limit a registration amortizes one dead-entry sweep —
## production never calls `physical_shader_instances()`, so pruning
## only there would grow the ledger without bound during play.
func _register_physical_shader_instance(instance: MeshInstance3D) -> void:
	if instance == null:
		return
	_physical_shader_ids[instance.get_instance_id()] = weakref(instance)
	if _physical_shader_ids.size() > 2 * MAX_ANIMATED_LIMIT:
		_prune_physical_shader_ids()


## Drop one instance from the ledger (its uniform block is about to be
## freed with it, so the id must be read before the free).
func _unregister_physical_shader_instance(instance: MeshInstance3D) -> void:
	if instance != null:
		_physical_shader_ids.erase(instance.get_instance_id())


## Prune dead entries from the ledger; returns how many registered
## instances are still alive.
func _prune_physical_shader_ids() -> int:
	var alive := 0
	for id in _physical_shader_ids.keys():
		var ref = _physical_shader_ids[id]
		var obj = ref.get_ref() if ref != null else null
		if obj != null and is_instance_valid(obj):
			alive += 1
		else:
			_physical_shader_ids.erase(id)
	return alive


## How many instances that ever carried a walk ShaderMaterial are still
## alive (their uniform blocks still allocated), pruning the dead from
## the ledger. Invariant at the end of every sync and LOD pass:
## physical <= shader holders <= effective animated limit.
func physical_shader_instances() -> int:
	return _prune_physical_shader_ids()


## Destroy the figure's held walk instance right now, freeing its uniform
## slot with it. For models about to be freed themselves (removal, style
## swap, toggle, rebuild): `forget()` alone would drop the bookkeeping
## while the queued-free instance still holds its slot until frame end,
## letting a same-sync refresh hand the slot to a second figure on top.
func destroy_held_instance(id: int, model: Node3D) -> void:
	var st: State = _states.get(id)
	if st == null or not st.has_walk_material or model == null:
		return
	if st.technique != null:
		# Teardown destroy (shader: direct instance free, no replacement
		# allocation; rigid: pivots down, single mesh back) — the model
		# goes away right after anyway.
		st.technique.destroy(st, model)
		return
	var instance := _mesh_instance(model)
	if instance != null:
		_unregister_physical_shader_instance(instance)
		instance.free()
		slot_releases += 1
		destroyed_instances += 1
	st.has_walk_material = false
	st.applied_mode = ""


func forget(id: int) -> void:
	var st: State = _states.get(id)
	_states.erase(id)
	# Detaching the last holder never drops a derived entry by itself
	# (that would re-split the same mesh on the next walk): it only
	# completes a deferred release when the template already ended.
	# Entries otherwise leave at template invalidation, FIFO eviction
	# or reset.
	if st != null and st.rigid_source_mesh != null:
		_rigid_maybe_release_pending(st.rigid_source_mesh)
	if st != null and st.animal_source_mesh != null:
		_rigid_maybe_release_pending(st.animal_source_mesh)


## Keep the original rigid cache reset when the person request
## changes, independently of any active animal models or templates:
## only the person-tagged entries of the shared cache go.
func clear_person_rigid_cache() -> void:
	for source in _rigid_cache.keys():
		if _rigid_cache_group.get(source, "person") == "person":
			_rigid_cache.erase(source)
			_rigid_cache_group.erase(source)
			_rigid_pending_release.erase(source)


func clear() -> void:
	_states.clear()
	_rigid_cache.clear()
	_rigid_cache_group.clear()
	_rigid_pending_release.clear()


## One sync step for one person pose. `walking` and the phase come straight
## from the DTO; `animate_ok` is the view's verdict for this sync (won a
## slot in the animated cap). Three verdicts, one parameter each:
## - animate: strength ramps toward the walking target, material on;
## - loser (`animate_ok` false, `immediate` false): a holder evicted by
##   the cap decays to neutral over ~0.22 s keeping the material (it still
##   occupies its slot, so a replacement is only assigned after the decay
##   releases it); a non-holder just tracks strength without material;
## - immediate (`immediate` true, or LOD 2): the material comes off now by
##   swapping in a fresh plain instance — for LOD 2 the snap is invisible
##   at that distance, and hidden or removed figures must not strand a
##   slot. Strength keeps tracking the target so re-assignment is instant.
## State is only created for walking figures and erased once settled with
## the plain material restored, so standing figures cost one dictionary
## lookup in the caller and nothing here. `dt` is the sync delta supplied
## once per sync by the caller; tests drive it directly.
## `technique` selects the rendering technique (`TECHNIQUE_SHADER` or
## `TECHNIQUE_RIGID`, from `pick_technique`); the strength/phase/slot
## logic above is shared and only the swing goes to the technique.
## `walk_material` may be null for rigid parts (no shader is created for
## it, e.g. on PowerVR).
func update(pose, model: Node3D, dt: float, animate_ok: bool, walk_material: Material, plain_material: Material, immediate := false, technique := TECHNIQUE_SHADER) -> void:
	# Persons keep the exact path below; animals (VI-C) share the same
	# strength/slot/LOD state machine and only diverge in `_apply_holder`
	# (phase + strength to the animal techniques instead of one swing).
	if model == null or not is_instance_valid(model) \
			or not (pose.kind == "person" or AnimalRig.is_animal_kind(pose.kind)):
		return
	var walking: bool = pose.walking
	var st: State = _states.get(pose.id)
	if st == null:
		if not walking:
			return
		st = State.new()
		_states[pose.id] = st
	var step := maxf(dt, 0.0)
	var lod: int = int(model.get_meta("lod_level", 0))
	if immediate or lod >= 2:
		var target := 1.0 if walking else 0.0
		var rate := RAMP_UP if target > st.strength else RAMP_DOWN
		st.strength = move_toward(st.strength, target, rate * step)
		st.decaying = false
		_release_material(st, model, plain_material)
		if not walking and st.strength <= 0.0:
			_states.erase(pose.id)
		return
	if animate_ok:
		var target := 1.0 if walking else 0.0
		var rate := RAMP_UP if target > st.strength else RAMP_DOWN
		st.strength = move_toward(st.strength, target, rate * step)
		st.decaying = false
		if st.strength > 0.0:
			_apply_holder(st, pose, model, walk_material, plain_material, step, technique)
			return
		# Reached exact neutral (natural stop): release and erase below.
	elif st.has_walk_material:
		# Evicted holder: fade to neutral keeping the material, so the
		# limbs settle instead of snapping; the slot frees at strength 0.
		st.decaying = walking
		st.strength = move_toward(st.strength, 0.0, RAMP_DOWN * step)
		if st.strength > 0.0:
			_apply_holder(st, pose, model, walk_material, plain_material, step, technique)
			return
	else:
		# Loser without a slot: track strength only, so a later assignment
		# starts from the ramped value instead of zero.
		var target := 1.0 if walking else 0.0
		var rate := RAMP_UP if target > st.strength else RAMP_DOWN
		st.strength = move_toward(st.strength, target, rate * step)
		if not walking and st.strength <= 0.0:
			_states.erase(pose.id)
		return
	# Settled at exact zero: release the holder (shader: swap in a fresh
	# plain instance, destroying the old one to free its uniform slot;
	# rigid: tear the pivots down and restore the single template mesh).
	_release_material(st, model, plain_material)
	_states.erase(pose.id)


## The technique instance for one technique id (shader drivers are cached
## per walk material, so the matte/PowerVR variants stay distinct).
## Animals (VI-C) get their own drivers from `animal_walk.gd`: one
## rigid driver plus one shader driver per species material.
func _technique_for(technique: int, walk_material: Material, is_animal := false):
	if is_animal:
		if technique == TECHNIQUE_RIGID:
			if _animal_rigid_technique == null:
				_animal_rigid_technique = AnimalWalk.AnimalRigidTechnique.new(self)
			return _animal_rigid_technique
		if walk_material == null:
			return null
		if not _animal_shader_techniques.has(walk_material):
			_animal_shader_techniques[walk_material] = AnimalWalk.AnimalShaderTechnique.new(self, walk_material)
		return _animal_shader_techniques[walk_material]
	if technique == TECHNIQUE_RIGID:
		if _rigid_technique == null:
			_rigid_technique = RigidTechnique.new(self)
		return _rigid_technique
	if walk_material == null:
		return null
	if not _shader_techniques.has(walk_material):
		_shader_techniques[walk_material] = ShaderTechnique.new(self, walk_material)
	return _shader_techniques[walk_material]


## Drive one holder figure through its technique: release a stale
## technique first (a live mode switch — the view normally recreates the
## models on a toggle, so this is the unit-level safety net), attach,
## then hand over only the swing. Hold time accumulates here, shared by
## both techniques.
func _apply_holder(st: State, pose, model: Node3D, walk_material: Material, plain_material: Material, step: float, technique: int) -> void:
	var is_animal := AnimalRig.is_animal_kind(pose.kind)
	var tech = _technique_for(technique, walk_material, is_animal)
	if tech == null:
		return
	if st.technique != null and st.technique.kind != tech.kind:
		st.technique.release(st, model, plain_material)
	if is_animal:
		st.animal_kind = pose.kind
	if not tech.attach(st, model, plain_material):
		return
	st.technique = tech
	st.applied_mode = tech.kind
	if is_animal:
		tech.apply_animal(st, model, AnimalRig.phase_steps_for(pose.kind, pose.walk_distance), st.strength)
	else:
		tech.apply(st, model, swing_for_distance(pose.walk_distance, st.strength, gait_profile))
	st.held_time += step


## Release a holder figure through its technique (shader: swap in a fresh
## plain instance, destroying the walk one to free its uniform slot;
## rigid: pivots down, single template mesh back on the same instance).
func _release_material(st: State, model: Node3D, plain_material: Material) -> void:
	if not st.has_walk_material:
		return
	if st.technique != null:
		st.technique.release(st, model, plain_material)
		return
	st.has_walk_material = false
	st.applied_mode = ""
	st.sent_swing = INF
	st.decaying = false


## The split submeshes for one source template mesh, from the bounded
## cache (built once per source mesh, shared by every instance of the
## variant). Returns {} when the mesh cannot be split (no UV2 attribute,
## not a single surface, or an empty body/leg bucket) — the caller then
## leaves the figure on its single static mesh.
func rigid_parts_for(source: Mesh) -> Dictionary:
	if source == null:
		return {}
	if _rigid_cache.has(source):
		return _rigid_cache[source]
	var parts := split_rigid_mesh(source)
	if parts.is_empty():
		return {}
	_cache_insert(source, parts, "person")
	rigid_mesh_builds += 1
	return parts


## Insert one derived entry into the one shared cache (either family,
## tagged in `_rigid_cache_group`), evicting oldest unpinned entries
## FIFO until the shared bound has room. Never evicts a source a live
## figure of either family is drawn from: its state holds the parts
## directly, but the shared entry stays for the next instance of the
## variant (and the bound is only exceeded transiently if literally
## every entry is pinned).
func _cache_insert(source: Mesh, parts: Dictionary, group: String) -> void:
	while _rigid_cache.size() >= RIGID_CACHE_LIMIT:
		var victim = null
		for key in _rigid_cache:
			if not _rigid_source_in_use(key):
				victim = key
				break
		if victim == null:
			break
		_drop_cache_entry(victim)
	_rigid_cache[source] = parts
	_rigid_cache_group[source] = group


## Drop one cache entry (and its family tag and any pending release).
func _drop_cache_entry(source: Mesh) -> void:
	_rigid_cache.erase(source)
	_rigid_cache_group.erase(source)
	_rigid_pending_release.erase(source)


## Whether any live state of either family currently draws rigid parts
## from this source mesh.
func _rigid_source_in_use(source: Mesh) -> bool:
	for id in _states:
		var st: State = _states[id]
		if st.rigid_applied and st.rigid_source_mesh == source:
			return true
		if st.animal_applied and st.animal_source_mesh == source:
			return true
	return false


## Drop one derived entry when its variant lifetime ended (LRU variant
## eviction, template drop, last figure forgotten). Pinned while a live
## figure draws from it — then the request is remembered in the pending
## set and completed automatically when the last holder detaches
## (release, destroy, forget or LOD source swap; see
## `_rigid_maybe_release_pending`). Returns whether the entry was dropped now.
func release_rigid_source(source: Mesh) -> bool:
	if source == null or not _rigid_cache.has(source):
		if source != null:
			_rigid_pending_release.erase(source)
		return false
	if _rigid_source_in_use(source):
		_rigid_pending_release[source] = true
		return false
	_drop_cache_entry(source)
	return true


## Complete a deferred release if nobody draws from the source any more.
## Called from every detach path (release/destroy via the technique,
## forget, LOD source swap in attach); a no-op for sources nobody asked
## to release, so it adds no per-frame work.
func _rigid_maybe_release_pending(source: Mesh) -> void:
	if source == null or not _rigid_pending_release.has(source):
		return
	if _rigid_source_in_use(source):
		return
	_drop_cache_entry(source)


## Source meshes the derived cache currently retains (diagnostics: the
## template cache may already have dropped some of them).
func rigid_cached_sources() -> Array:
	var sources: Array = []
	for key in _rigid_cache:
		sources.append(key)
	return sources


func rigid_cache_count() -> int:
	return _rigid_cache.size()


## The split submeshes for one animal template mesh (body + one entry
## per rigid part code), from the one shared bounded cache (tagged
## "animal"). Built once per source mesh and shared by every instance
## of that template; returns {} when the mesh cannot be split (no
## UV2) — the animal then stays on its single static mesh.
func animal_parts_for(source: Mesh, kind: String) -> Dictionary:
	if source == null or not AnimalRig.is_animal_kind(kind):
		return {}
	if _rigid_cache.has(source):
		return _rigid_cache[source]
	var parts := AnimalWalk.split_animal_mesh(source, AnimalRig.rigid_codes(kind))
	if parts.is_empty():
		return {}
	_cache_insert(source, parts, "animal")
	animal_rigid_builds += 1
	return parts


## Entries of the shared cache belonging to the animal family.
func animal_cache_count() -> int:
	var count := 0
	for source in _rigid_cache:
		if _rigid_cache_group.get(source) == "animal":
			count += 1
	return count


## Bytes of the cached rigid submeshes (no UV2), counting both entry
## shapes once: person entries (body + leg_pos + leg_neg) and animal
## entries (body + one mesh per part code) are both just their mesh
## values, and each distinct submesh is counted a single time.
func rigid_cache_bytes() -> int:
	var total := 0
	var counted := {}
	for parts in _rigid_cache.values():
		for key in parts:
			var mesh: Mesh = parts[key]
			if mesh == null or counted.has(mesh):
				continue
			counted[mesh] = true
			for surface in mesh.get_surface_count():
				var arrays: Array = mesh.surface_get_arrays(surface)
				total += arrays[Mesh.ARRAY_VERTEX].size() * 12
				if arrays[Mesh.ARRAY_NORMAL] != null: total += arrays[Mesh.ARRAY_NORMAL].size() * 12
				if arrays[Mesh.ARRAY_COLOR] != null: total += arrays[Mesh.ARRAY_COLOR].size() * 16
				if arrays[Mesh.ARRAY_INDEX] != null: total += arrays[Mesh.ARRAY_INDEX].size() * 4
	return total


## Split one UV2-tagged template mesh into body / leg-ZPOS / leg-ZNEG
## submeshes. A triangle belongs to a leg when at least two of its three
## vertices carry that leg's part code (1 = z+, 2 = z-); everything else —
## arms (3/4), skirt and coat hem (5/6), untagged body (0) and mixed-leg
## triangles — stays with the body, so the body surface never tears and
## the only possible loss is a sliver at the hip seam, hidden under the
## tunic. Vertices are remapped per bucket; UV2 is dropped (the plain
## material ignores it). Returns {} when any bucket would be empty.
static func split_rigid_mesh(source: Mesh) -> Dictionary:
	if source == null or source.get_surface_count() != 1:
		return {}
	var arrays: Array = source.surface_get_arrays(0)
	# Missing arrays read back as null; typed locals must never take null.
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
	# Packed arrays are values: grow three explicit sets (body, leg z+,
	# leg z-) instead of appending through container elements.
	var body_v := PackedVector3Array()
	var body_n := PackedVector3Array()
	var body_c := PackedColorArray()
	var body_i := PackedInt32Array()
	var pos_v := PackedVector3Array()
	var pos_n := PackedVector3Array()
	var pos_c := PackedColorArray()
	var pos_i := PackedInt32Array()
	var neg_v := PackedVector3Array()
	var neg_n := PackedVector3Array()
	var neg_c := PackedColorArray()
	var neg_i := PackedInt32Array()
	var remaps := [{}, {}, {}]
	for t in tri_count:
		var ia: int = idx[t * 3] if use_idx else t * 3
		var ib: int = idx[t * 3 + 1] if use_idx else t * 3 + 1
		var ic: int = idx[t * 3 + 2] if use_idx else t * 3 + 2
		var count_pos := 0
		var count_neg := 0
		for vi in [ia, ib, ic]:
			var code := int(round(uvs[vi].x))
			if code == 1: count_pos += 1
			elif code == 2: count_neg += 1
		var bucket := 0
		if count_pos >= 2: bucket = 1
		elif count_neg >= 2: bucket = 2
		var remap: Dictionary = remaps[bucket]
		for vi in [ia, ib, ic]:
			var at: int
			if remap.has(vi):
				at = int(remap[vi])
			else:
				match bucket:
					0:
						at = body_v.size()
						body_v.append(verts[vi])
						body_n.append(norms[vi])
						body_c.append(cols[vi])
					1:
						at = pos_v.size()
						pos_v.append(verts[vi])
						pos_n.append(norms[vi])
						pos_c.append(cols[vi])
					_:
						at = neg_v.size()
						neg_v.append(verts[vi])
						neg_n.append(norms[vi])
						neg_c.append(cols[vi])
				remap[vi] = at
			match bucket:
				0: body_i.append(at)
				1: pos_i.append(at)
				_: neg_i.append(at)
	if body_i.is_empty() or pos_i.is_empty() or neg_i.is_empty():
		return {}
	var meshes: Array = []
	for sets in [[body_v, body_n, body_c, body_i], [pos_v, pos_n, pos_c, pos_i], [neg_v, neg_n, neg_c, neg_i]]:
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = sets[0]
		out[Mesh.ARRAY_NORMAL] = sets[1]
		out[Mesh.ARRAY_COLOR] = sets[2]
		out[Mesh.ARRAY_INDEX] = sets[3]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		meshes.append(mesh)
	return {"body": meshes[0], "leg_pos": meshes[1], "leg_neg": meshes[2]}


## Free every rigid leg pivot hanging directly under the model (also used
## when the state's own pivot list is stale).
func _clear_rigid_pivots(model: Node3D) -> void:
	for i in range(model.get_child_count() - 1, -1, -1):
		var child := model.get_child(i)
		if child.has_meta("rigid_leg"):
			model.remove_child(child)
			child.free()


## Replace the model's mesh instance with a fresh plain-material one at the
## same child index, copying mesh, layers, shadow casting and transform
## (first-person layer 2 and LOD swaps keep working through `get_child(0)`),
## then destroy the old instance so its uniform slot is freed. The index
## must be restored with `move_child`: `add_child` alone lands at the end,
## behind e.g. a wish bubble sprite, and `get_child(0)` would then miss the
## mesh entirely.
func _swap_plain_instance(model: Node3D, old: MeshInstance3D, plain_material: Material) -> void:
	var fresh := MeshInstance3D.new()
	fresh.mesh = old.mesh
	fresh.material_override = plain_material
	fresh.layers = old.layers
	fresh.cast_shadow = old.cast_shadow
	fresh.transform = old.transform
	var index := old.get_index()
	model.remove_child(old)
	model.add_child(fresh)
	model.move_child(fresh, index)
	_physical_shader_ids.erase(old.get_instance_id())
	old.free()
	slot_releases += 1
	destroyed_instances += 1


func _mesh_instance(model: Node3D) -> MeshInstance3D:
	if model.get_child_count() == 0:
		return null
	var child := model.get_child(0)
	return child if child is MeshInstance3D else null


## The shared walk shader. The fragment side mirrors `vertex_material()`
## (vertex colour albedo, roughness 0.95; the specular amount is baked per
## material variant by the view, matte or not). `%SPECULAR%` is replaced by
## the view when the material is created, as is `%ALPHA_LINE%`: on the
## PowerVR workaround devices it holds the alpha-scissor selection
## (`ALPHA = 1.0; ALPHA_SCISSOR_THRESHOLD = 0.0;`, the same compiler path
## `ShadowCompatibility.configure_opaque` picks for the standard material,
## not a cutout), and is empty elsewhere. The vertex side rotates each
## tagged part around its hip/shoulder pivot by `walk_swing`; at swing 0
## every vertex stays exactly in place and the same vertex shader also runs
## in the shadow depth pass, so cast shadows follow the limbs.
const SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled%SPECULAR_MODE%;

instance uniform float walk_swing = 0.0;

const float LEG_AMPLITUDE = %LEG_AMP%;
const float HIP_HEIGHT = %HIP_H%;
const float FOOT_TOE_LEVER = %TOE_X%;
const float ARM_AMPLITUDE = %ARM_AMP%;
const vec3 HIP_ZPOS = %HIP_PIVOT_ZPOS%;
const vec3 HIP_ZNEG = %HIP_PIVOT_ZNEG%;
const vec3 SHOULDER_ZPOS = %SHOULDER_PIVOT_ZPOS%;
const vec3 SHOULDER_ZNEG = %SHOULDER_PIVOT_ZNEG%;

vec3 rotate_z(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x * c - p.y * s, p.x * s + p.y * c, p.z);
}

void vertex() {
	// Rigid leg rotation moves the lowest foot point by
	// (1 - cos a) * hip height - toe lever * |sin a| (the back foot's toe
	// dips below neutral, toe-off); shifting the whole body by the same
	// amount keeps a foot planted at every swing angle. Zero at swing 0,
	// so standing is untouched. (Mirrors PersonWalk.body_drop; applied
	// after the part rotation, exactly like the contact test replicates.)
	float leg_angle = LEG_AMPLITUDE * walk_swing;
	float part = UV2.x;
	float w = clamp(UV2.y, 0.0, 1.0);
	%DEFORM%
	VERTEX.y -= (1.0 - cos(leg_angle)) * HIP_HEIGHT - FOOT_TOE_LEVER * abs(sin(leg_angle));
}

void fragment() {
	%ALPHA_LINE%ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = %SPECULAR%;
	METALLIC = 0.0;
}
"""

## Vertex deform, branch formulation (used off PowerVR): select the part's
## pivot and angle by branch, rotate by angle*weight. Exact rigid rotation
## per part.
const DEFORM_BRANCH := """
	if (w >= 0.0015 && part >= 0.5 && walk_swing != 0.0) {
		float angle = 0.0;
		vec3 pivot = vec3(0.0);
		if (part < 1.5) {
			angle = LEG_AMPLITUDE * walk_swing;
			pivot = HIP_ZPOS;
		} else if (part < 2.5) {
			angle = -LEG_AMPLITUDE * walk_swing;
			pivot = HIP_ZNEG;
		} else if (part < 3.5) {
			angle = -ARM_AMPLITUDE * walk_swing;
			pivot = SHOULDER_ZPOS;
		} else if (part < 4.5) {
			angle = ARM_AMPLITUDE * walk_swing;
			pivot = SHOULDER_ZNEG;
		} else if (part < 5.5) {
			angle = LEG_AMPLITUDE * walk_swing;
			pivot = HIP_ZPOS;
		} else {
			angle = -LEG_AMPLITUDE * walk_swing;
			pivot = HIP_ZNEG;
		}
		float a = angle * w;
		VERTEX = pivot + rotate_z(VERTEX - pivot, a);
		NORMAL = rotate_z(NORMAL, a);
	}
"""

## Vertex deform, mix formulation (PowerVR path, device-verified): four
## constant-pivot rotations blended by part weights. No variable pivot and
## variable angle ever meet in one rotation, which is what crashes the
## PowerVR shader compiler (VLACKY-5). Blend-zone vertices follow the mix
## chord instead of a scaled-angle arc; feet (weight 1) are identical.
const DEFORM_MIX := """
	float leg = leg_angle * w;
	float arm = ARM_AMPLITUDE * walk_swing * w;
	vec3 r1 = HIP_ZPOS + rotate_z(VERTEX - HIP_ZPOS, leg);
	vec3 r2 = HIP_ZNEG + rotate_z(VERTEX - HIP_ZNEG, -leg);
	vec3 r3 = SHOULDER_ZPOS + rotate_z(VERTEX - SHOULDER_ZPOS, -arm);
	vec3 r4 = SHOULDER_ZNEG + rotate_z(VERTEX - SHOULDER_ZNEG, arm);
	vec3 n1 = rotate_z(NORMAL, leg);
	vec3 n2 = rotate_z(NORMAL, -leg);
	vec3 n3 = rotate_z(NORMAL, -arm);
	vec3 n4 = rotate_z(NORMAL, arm);
	float is1 = step(0.5, part) * (1.0 - step(1.5, part)) + step(4.5, part) * (1.0 - step(5.5, part));
	float is2 = step(1.5, part) * (1.0 - step(2.5, part)) + step(5.5, part);
	float is3 = step(2.5, part) * (1.0 - step(3.5, part));
	float is4 = step(3.5, part) * (1.0 - step(4.5, part));
	VERTEX = mix(VERTEX, r1 * is1 + r2 * is2 + r3 * is3 + r4 * is4, w);
	NORMAL = normalize(mix(NORMAL, n1 * is1 + n2 * is2 + n3 * is3 + n4 * is4, w));
"""
