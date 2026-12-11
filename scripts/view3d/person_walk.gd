extends RefCounted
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
## the `person_walk_animation` option is on), and the vertex shader rotates
## legs and arms around the hip/shoulder pivots by the single per-instance
## uniform `walk_swing` (= strength * cos(phase * PI), so the body bob peaks
## while the legs pass under it, matching the existing 2D/3D bounce).
##
## The walk material is put on an instance only while it walks or settles
## (and only in LOD 0/1, only for the nearest walkers up to
## `MAX_ANIMATED`): in Compatibility every instance carrying instance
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

## Hard cap on simultaneously walking instances (16 slots each against
## ~1024 slots in a 16 KB mobile UBO leaves half the buffer for the scene
## and any other instance-uniform users).
const MAX_ANIMATED := 32
## The DTO route stride in metres (`cargo.WALK_STRIDE` 22 world units *
## `WorldScale.SCALE`): one phase step per this much ground travel. Kept for
## the capture tool's shorter-step variant scaling.
const STEP_LENGTH := 0.44
## Limb stride of the 3D animation in metres (user decision, VI-A closing):
## shorter than the 2D bounce stride above, so the 3D gait cadence differs
## from the 2D bob rhythm — ground contact stays exact because the view
## compensates the (0.44-rhythm) bob and the shader drop follows the limbs.
const STRIDE_3D := 0.35
## Leg swing amplitude (radians at full swing) and hip pivot height in model
## metres; single source for the shader constants (the view substitutes
## them into `SHADER_CODE`) and for the ground-contact maths in tests.
const LEG_AMPLITUDE := 0.52
const HIP_HEIGHT := 0.145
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
## variant on device this stays false and the view blocks the animation
## entirely on workaround devices (see `WorldView._walk_animation_effective`).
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

## The swing sent for one DTO phase (in steps, 0..2) at a given strength:
## stride extremes at phase 0/1, legs passing under the body at 0.5/1.5.
static func swing_for(phase_steps: float, strength: float) -> float:
	return strength * cos(phase_steps * PI)


## The swing for a travelled route distance in metres at the 3D limb
## stride: the distance is continuous across route segments (unlike the
## wrapping 2D phase), so the gait never jumps at segment boundaries.
static func swing_for_distance(distance_m: float, strength: float) -> float:
	return swing_for(distance_m / STRIDE_3D, strength)


class State extends RefCounted:
	var strength := 0.0
	var sent_swing := INF
	var has_walk_material := false
	## Seconds accumulated while actually holding the walk material (the
	## cap selection's minimum-hold gate).
	var held_time := 0.0
	## Evicted while still walking: fading to neutral on the decaying
	## path, still occupying a slot until the fade releases it.
	var decaying := false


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
	for st in _states.values():
		if st.has_walk_material:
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
	for id in _states.keys():
		if (_states[id] as State).has_walk_material:
			ids.append(id)
	return ids


## Destroy the figure's held walk instance right now, freeing its uniform
## slot with it. For models about to be freed themselves (removal, style
## swap, toggle, rebuild): `forget()` alone would drop the bookkeeping
## while the queued-free instance still holds its slot until frame end,
## letting a same-sync refresh hand the slot to a second figure on top.
func destroy_held_instance(id: int, model: Node3D) -> void:
	var st: State = _states.get(id)
	if st == null or not st.has_walk_material or model == null:
		return
	var instance := _mesh_instance(model)
	if instance != null:
		instance.free()
		slot_releases += 1
		destroyed_instances += 1
	st.has_walk_material = false


func forget(id: int) -> void:
	_states.erase(id)


func clear() -> void:
	_states.clear()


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
func update(pose, model: Node3D, dt: float, animate_ok: bool, walk_material: Material, plain_material: Material, immediate := false) -> void:
	if model == null or not is_instance_valid(model) or pose.kind != "person":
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
			_apply_and_send(st, pose, model, walk_material, step)
			return
		# Reached exact neutral (natural stop): release and erase below.
	elif st.has_walk_material:
		# Evicted holder: fade to neutral keeping the material, so the
		# limbs settle instead of snapping; the slot frees at strength 0.
		st.decaying = walking
		st.strength = move_toward(st.strength, 0.0, RAMP_DOWN * step)
		if st.strength > 0.0:
			_apply_and_send(st, pose, model, walk_material, step)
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
	# Settled at exact zero: swap in a fresh plain instance, which destroys
	# the old one and so genuinely releases its uniform slot (see header).
	_release_material(st, model, plain_material)
	_states.erase(pose.id)


## Put the walk material on the instance (counting a genuinely new holder
## separately from a restore after a LOD template swap overwrote it) and
## send the swing when it changed. Accumulates the hold time while held.
func _apply_and_send(st: State, pose, model: Node3D, walk_material: Material, step: float) -> void:
	var instance := _mesh_instance(model)
	if instance == null:
		return
	if not st.has_walk_material:
		instance.material_override = walk_material
		st.has_walk_material = true
		st.held_time = 0.0
		new_holders += 1
		material_applies += 1
		st.sent_swing = INF
	elif instance.material_override != walk_material:
		# The flag alone is not trusted: the LOD assignment swaps the plain
		# template material under us, so re-apply whenever the instance does
		# not currently carry it — on the same instance (no new slot).
		instance.material_override = walk_material
		material_restores += 1
		material_applies += 1
		st.sent_swing = INF
	st.held_time += step
	var swing := swing_for_distance(pose.walk_distance, st.strength)
	if absf(swing - st.sent_swing) > SEND_EPSILON:
		instance.set_instance_shader_parameter("walk_swing", swing)
		param_writes += 1
		st.sent_swing = swing


## Swap in a fresh plain instance (destroying the walk one, which frees
## its uniform slot) when the figure currently holds the walk material.
func _release_material(st: State, model: Node3D, plain_material: Material) -> void:
	if not st.has_walk_material:
		return
	var instance := _mesh_instance(model)
	if instance != null:
		_swap_plain_instance(model, instance, plain_material)
	st.has_walk_material = false
	st.sent_swing = INF
	st.decaying = false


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
const float ARM_AMPLITUDE = 0.36;
const vec3 HIP_ZPOS = vec3(0.0, 0.145, 0.054);
const vec3 HIP_ZNEG = vec3(0.0, 0.145, -0.054);
const vec3 SHOULDER_ZPOS = vec3(0.0, 0.30, 0.085);
const vec3 SHOULDER_ZNEG = vec3(0.0, 0.30, -0.085);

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
