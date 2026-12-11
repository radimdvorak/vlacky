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
## stripping 300 materials freed nothing, destroying them freed all). The
## simultaneous cap therefore needs a lifetime partner: `MAX_DISTINCT`
## bounds how many distinct instances may ever take the walk material while
## alive (released when the helper forgets a figure, whose instance the
## view frees with it), so a long session on a 16 KB mobile UBO (~64
## instances) can never overflow into allocation errors.

## Hard cap on simultaneously walking instances (16 slots each against
## ~1024 slots in a 16 KB mobile UBO leaves half the buffer for the scene
## and any other instance-uniform users).
const MAX_ANIMATED := 32
## Hard cap on distinct instances holding a walk-material slot while alive
## (48 of the ~64 a 16 KB mobile UBO allows, with margin for frees still in
## flight and other users).
const MAX_DISTINCT := 48
## The DTO route stride in metres (`cargo.WALK_STRIDE` 22 world units *
## `WorldScale.SCALE`): one phase step per this much ground travel. Kept for
## the capture tool's shorter-step variant scaling.
const STEP_LENGTH := 0.44
## Strength ramps: about 0.33 s up, 0.22 s down to neutral.
const RAMP_UP := 3.0
const RAMP_DOWN := 4.5
## Swing writes below this delta are skipped; settling always forces an
## exact 0.0 before the plain material is restored.
const SEND_EPSILON := 0.0005

## The swing sent for one DTO phase (in steps, 0..2) at a given strength:
## stride extremes at phase 0/1, legs passing under the body at 0.5/1.5.
static func swing_for(phase_steps: float, strength: float) -> float:
	return strength * cos(phase_steps * PI)


class State extends RefCounted:
	var strength := 0.0
	var sent_swing := INF
	var has_walk_material := false
	var slot_instance: MeshInstance3D = null


var _states := {}
## Instances that have taken the walk material, mapped to the pose id that
## owns them. Entries outlive the per-figure state (a settled figure keeps
## its slot until the view destroys the instance) and are released by
## `forget()`/`clear()`, which the view calls exactly when it frees them.
var _slot_rids := {}
## Diagnostics: instance-parameter writes and material applications (tests
## and measurement).
var param_writes := 0
var material_applies := 0


func state_count() -> int:
	return _states.size()


func has_state(id: int) -> bool:
	return _states.has(id)


func strength_of(id: int) -> float:
	var st: State = _states.get(id)
	return st.strength if st != null else 0.0


## Distinct instances currently holding a walk-material slot (diagnostics
## and tests; bounded by `MAX_DISTINCT`).
func slot_count() -> int:
	return _slot_rids.size()


func forget(id: int) -> void:
	for instance in _slot_rids.keys():
		if int(_slot_rids[instance]) == id:
			_slot_rids.erase(instance)
	_states.erase(id)


func clear() -> void:
	_states.clear()
	_slot_rids.clear()


## One sync step for one person pose. `walking` and the phase come straight
## from the DTO; `animate_ok` is the view's verdict for this sync (inside
## the animated cap, not hidden in first person, right LOD). State is only
## created for walking figures and erased once settled with the plain
## material restored, so standing figures cost one dictionary lookup in the
## caller and nothing here. `dt` is the sync delta supplied once per sync by
## the caller; tests drive it directly.
func update(pose, model: Node3D, dt: float, animate_ok: bool, walk_material: Material, plain_material: Material) -> void:
	if model == null or not is_instance_valid(model) or pose.kind != "person":
		return
	var walking: bool = pose.walking
	var st: State = _states.get(pose.id)
	if st == null:
		if not walking:
			return
		st = State.new()
		_states[pose.id] = st
	var target := 1.0 if walking else 0.0
	var rate := RAMP_UP if target > st.strength else RAMP_DOWN
	st.strength = move_toward(st.strength, target, rate * maxf(dt, 0.0))
	var lod: int = int(model.get_meta("lod_level", 0))
	if animate_ok and lod < 2 and st.strength > 0.0:
		var instance := _mesh_instance(model)
		if instance == null:
			return
		# The flag alone is not trusted: the LOD assignment swaps the plain
		# template material under us, so re-apply whenever the instance does
		# not currently carry the walk material.
		if not st.has_walk_material or instance.material_override != walk_material:
			# Lifetime slot budget: a first-time instance joins only while
			# distinct slots remain; beyond that the figure walks plain
			# (no allocation, no error) until a slot frees.
			if not (st.slot_instance == instance and _slot_rids.has(instance)):
				if _slot_rids.size() >= MAX_DISTINCT:
					return
				if st.slot_instance != null and st.slot_instance != instance and int(_slot_rids.get(st.slot_instance, -1)) == pose.id:
					_slot_rids.erase(st.slot_instance)
				_slot_rids[instance] = pose.id
				st.slot_instance = instance
			instance.material_override = walk_material
			st.has_walk_material = true
			material_applies += 1
			st.sent_swing = INF
		var swing := swing_for(pose.walk_phase, st.strength)
		if absf(swing - st.sent_swing) > SEND_EPSILON:
			instance.set_instance_shader_parameter("walk_swing", swing)
			param_writes += 1
			st.sent_swing = swing
		return
	# Not animating this sync (LOD 2, over the cap, hidden, or settled):
	# force the exact neutral swing, then give the instance-uniform slot
	# back by restoring the plain material.
	if st.has_walk_material:
		var instance := _mesh_instance(model)
		if instance != null:
			if is_finite(st.sent_swing) and st.sent_swing != 0.0:
				instance.set_instance_shader_parameter("walk_swing", 0.0)
				param_writes += 1
			instance.material_override = plain_material
		st.has_walk_material = false
		st.sent_swing = INF
	if st.strength <= 0.0:
		_states.erase(pose.id)


func _mesh_instance(model: Node3D) -> MeshInstance3D:
	if model.get_child_count() == 0:
		return null
	var child := model.get_child(0)
	return child if child is MeshInstance3D else null


## The shared walk shader. The fragment side mirrors `vertex_material()`
## (vertex colour albedo, roughness 0.95; the specular amount is baked per
## material variant by the view, matte or not). `%SPECULAR%` is replaced by
## the view when the material is created. The vertex side rotates each
## tagged part around its hip/shoulder pivot by `walk_swing`; at swing 0
## every vertex stays exactly in place and the same vertex shader also runs
## in the shadow depth pass, so cast shadows follow the limbs.
const SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled;

instance uniform float walk_swing = 0.0;

const float LEG_AMPLITUDE = 0.52;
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
	float part = UV2.x;
	float w = clamp(UV2.y, 0.0, 1.0);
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
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = %SPECULAR%;
	METALLIC = 0.0;
}
"""
