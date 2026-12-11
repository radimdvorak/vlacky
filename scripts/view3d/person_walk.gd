extends RefCounted
## Character Art VI-A (pilot, default off): view-only walk cycle for person
## payloads. The phase advances with ground distance travelled between syncs
## (never with wall time alone); the strength ramps up with speed and settles
## back to zero at rest, so the limbs return to neutral and stop. Nothing here
## reads or writes simulation state beyond the pose DTO handed in by
## `WorldView._sync_payloads`, and the pose itself is never modified.
##
## Deformation lives in one shared spatial shader: each vertex carries its
## body part and blend weight in UV2 (baked by `person_model.gd` only while
## the `person_walk_animation` option is on), and the vertex shader rotates
## legs and arms around the hip/shoulder pivots by the per-instance uniforms
## `walk_phase` / `walk_strength`. At strength 0 the geometry is the original
## mesh, and the same vertex shader runs in the shadow depth pass.

const WorldScale := preload("res://scripts/world_scale.gd")

## Ground metres per step: the same stride the 2D walk bob already uses
## (`cargo.WALK_STRIDE` 22 world units = 0.44 m), so the limb swing and the
## whole-body bounce keep one rhythm in 3D. At the game walk speed that is
## about 3.2 steps/s; the short toy legs then cannot match ground travel
## without skating (quantified in `work/character-art-vi.md`).
const STEP_LENGTH := 0.44
## Walking speed in 3D metres per second: `figure_walks.WALK_SPEED` (70 world
## units/s) times the world scale.
const FULL_SPEED := 1.4
## Beyond these travel between two syncs the pose was teleported or carried,
## not walked: re-anchor without advancing the phase.
const TELEPORT_DISTANCE := 0.6
const TELEPORT_SPEED := 4.2
## Strength ramps: about 0.33 s up, 0.22 s down to neutral.
const RAMP_UP := 3.0
const RAMP_DOWN := 4.5
## Writes below these deltas are skipped, so a settled standing figure costs
## no instance-parameter traffic.
const SEND_EPSILON := 0.002

## One shared material for every walking person. The fragment side mirrors
## `WorldView.vertex_material()` (vertex colour albedo, roughness 0.95,
## specular 0.15 unless matte lighting); the vertex side adds the limb swing.
## `specular_amount` is a material-level parameter set by the view.
const SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled;

instance uniform float walk_phase = 0.0;
instance uniform float walk_strength = 0.0;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.15;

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
	float w = clamp(UV2.y, 0.0, 1.0) * walk_strength;
	if (w >= 0.0015 && part >= 0.5) {
	float sway = sin(walk_phase);
	float angle = 0.0;
	vec3 pivot = vec3(0.0);
	if (part < 1.5) {
		angle = LEG_AMPLITUDE * sway;
		pivot = HIP_ZPOS;
	} else if (part < 2.5) {
		angle = -LEG_AMPLITUDE * sway;
		pivot = HIP_ZNEG;
	} else if (part < 3.5) {
		angle = -ARM_AMPLITUDE * sway;
		pivot = SHOULDER_ZPOS;
	} else if (part < 4.5) {
		angle = ARM_AMPLITUDE * sway;
		pivot = SHOULDER_ZNEG;
	} else if (part < 5.5) {
		angle = LEG_AMPLITUDE * sway;
		pivot = HIP_ZPOS;
	} else {
		angle = -LEG_AMPLITUDE * sway;
		pivot = HIP_ZNEG;
	}
	float a = angle * w;
	VERTEX = pivot + rotate_z(VERTEX - pivot, a);
	NORMAL = rotate_z(NORMAL, a);
	}
}

void fragment() {
	// COLOR arrives linearised by the renderer (the same conversion
	// vertex_color_is_srgb performs for the standard material), so it is
	// used as albedo directly. Against vertex_material() at strength 0 the
	// render matches to within a few channel steps (see the pilot report).
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = specular_amount;
	METALLIC = 0.0;
}
"""


class State extends RefCounted:
	var phase := 0.0
	var strength := 0.0
	var anchor := Vector2.INF
	var anchor_msec := 0
	var sent_phase := INF
	var sent_strength := -1.0
	var sent_instance: MeshInstance3D = null


var _states := {}
## Diagnostic: instance-parameter writes performed (tests and measurement).
var param_writes := 0


## LOD swing factor: full at LOD 0, calmer at LOD 1, static at LOD 2 (whose
## template carries neither the attribute nor the walk material).
static func lod_factor(lod: int) -> float:
	if lod <= 0: return 1.0
	if lod == 1: return 0.65
	return 0.0


func state_count() -> int:
	return _states.size()


func has_state(id: int) -> bool:
	return _states.has(id)


func phase_of(id: int) -> float:
	var st: State = _states.get(id)
	return st.phase if st != null else 0.0


func strength_of(id: int) -> float:
	var st: State = _states.get(id)
	return st.strength if st != null else 0.0


func forget(id: int) -> void:
	_states.erase(id)


func clear() -> void:
	_states.clear()


## One sync step for one person pose. `hidden` (first-person layer 2) keeps
## the phase tracking but suppresses parameter writes. `now_msec` is the
## caller's clock so tests can drive deterministic time.
func update(pose, model: Node3D, now_msec: int, hidden := false) -> void:
	if model == null or not is_instance_valid(model):
		return
	var st: State = _states.get(pose.id)
	if st == null:
		st = State.new()
		_states[pose.id] = st
	var ground: Vector2 = pose.transform.origin
	# Only a figure walking on the ground animates: passengers, boats and
	# supported figures (deck, station, pier) keep the static pose, and a
	# carried or teleported figure never advances the phase. The distance is
	# only measured for those figures, so a standing crowd stays cheap.
	var ground_walk: bool = pose.kind == "person" and pose.moving and pose.owner_id == 0 \
		and pose.support_kind.is_empty()
	var dt := 0.0
	var dist := 0.0
	var speed := 0.0
	var teleported := false
	if st.anchor.is_finite():
		dt = clampf((now_msec - st.anchor_msec) / 1000.0, 0.0, 0.25)
		if ground_walk and dt > 0.0:
			var pose_scale := absf(pose.transform.get_scale().x)
			if not is_finite(pose_scale) or pose_scale <= 0.0:
				pose_scale = 1.0
			dist = ground.distance_to(st.anchor) * WorldScale.SCALE * pose_scale
			speed = dist / dt
			if dist > TELEPORT_DISTANCE or speed > TELEPORT_SPEED:
				teleported = true
				dist = 0.0
				speed = 0.0
	var can_walk: bool = ground_walk and not teleported
	if can_walk and dist > 0.0:
		# One full cycle (two steps) per 2 * STEP_LENGTH of ground travel.
		st.phase = fmod(st.phase + PI * dist / STEP_LENGTH, TAU)
	var target := clampf(speed / FULL_SPEED, 0.0, 1.0) if can_walk else 0.0
	if can_walk and dist <= 0.0:
		target = st.strength
	var rate := RAMP_UP if target > st.strength else RAMP_DOWN
	st.strength = move_toward(st.strength, target, rate * dt)
	st.anchor = ground
	st.anchor_msec = now_msec
	if hidden:
		return
	# Settled standing figure: nothing to send and no LOD lookup needed.
	if st.strength <= 0.0 and st.sent_strength == 0.0 and st.sent_instance != null \
			and absf(st.phase - st.sent_phase) <= SEND_EPSILON:
		return
	var lod: int = int(model.get_meta("lod_level", 0))
	var factor := lod_factor(lod)
	if factor <= 0.0:
		return
	var instance := _mesh_instance(model)
	if instance == null:
		return
	var send_strength := st.strength * factor
	var dirty: bool = st.sent_instance != instance \
		or absf(st.phase - st.sent_phase) > SEND_EPSILON \
		or absf(send_strength - st.sent_strength) > SEND_EPSILON
	if not dirty:
		return
	instance.set_instance_shader_parameter("walk_phase", st.phase)
	instance.set_instance_shader_parameter("walk_strength", send_strength)
	param_writes += 2
	st.sent_phase = st.phase
	st.sent_strength = send_strength
	st.sent_instance = instance


func _mesh_instance(model: Node3D) -> MeshInstance3D:
	if model.get_child_count() == 0:
		return null
	var child := model.get_child(0)
	return child if child is MeshInstance3D else null
