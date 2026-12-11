extends RefCounted
## Single source of truth for the animal walk rig (Character Art VI-C):
## part codes baked into UV2.x by `animal_model.gd` (weight in UV2.y),
## per-species pivots, axes, amplitudes, phase offsets and strides, and
## the one mapping from travelled distance to a part transform that the
## shader technique, the rigid-parts fallback and the tests all share.
## Pure data and math: no nodes, no materials, no simulation access.
##
## Model space is the `animal_model.gd` contract: feet on y = 0, facing
## +X. Codes 1-4 are the legs (front/back x z+ / z-; the sitting rabbit
## animates only its two front paws, codes 1/2), 5 is the head, 6/7 the
## ears, 8 the tail. Legs, head and ears pitch about the Z axis through
## their pivot; tails wag about the Y axis. One full gait cycle is two
## phase steps (`phase_steps = walk_distance / stride`); offsets are in
## steps (0.5 = quarter cycle). The shaped angle of a part is
## `amp * strength * cubic(cos((phase - offset) * PI))`, the same cubic
## shaping as `PersonWalk.swing_for`, so the ground-contact maths and
## the shader agree by construction.
##
## Ground contact: rotating a leg about its top pivot drives its lowest
## rim points below y = 0 by up to `r*|sin a| - h*(1 - cos a)` for the
## worst rim point (horizontal distance `r` from the pivot axis, depth
## `h` below it). `ground_lift` applies exactly that lift, fitted per
## species (`ground_r`/`ground_h` below) from the instantaneous largest
## leg angle: feet stay planted, the body never sinks through the
## support, and at rest the lift is zero. The fitted pairs come from a
## vertex-level probe over the real LOD 0/1 geometry (121 gait phases):
## rabbit and turtle never dip below their static base at all, cat by
## at most ~1.1 mm, so their `ground_r` is 0 (no lift, no float); dog
## dips ~0.7 mm and takes the small fitted lift below; deer keeps its
## fitted pair (never below 0, never floats more than ~0.6 mm). This
## is contact compensation tied to the legs (like
## `PersonWalk.body_drop`), not an independent body bob. The world's
## walk bob is separate: the view compensates it in 3D for the species
## in `bob_compensated` (cat, dog, turtle, deer) while they actually
## render the walk, and leaves the rabbit's own bounce untouched
## (its hind paws are static; the bob is its gait).

const KINDS := ["rabbit", "cat", "dog", "turtle", "deer"]

const PART_BODY := 0
const PART_LEG_FRONT_ZPOS := 1
const PART_LEG_FRONT_ZNEG := 2
const PART_LEG_BACK_ZPOS := 3
const PART_LEG_BACK_ZNEG := 4
const PART_HEAD := 5
const PART_EAR_ZPOS := 6
const PART_EAR_ZNEG := 7
const PART_TAIL := 8

const Z_AXIS := Vector3(0.0, 0.0, 1.0)
const Y_AXIS := Vector3(0.0, 1.0, 0.0)

static var _specs := {}


static func is_animal_kind(kind: String) -> bool:
	return kind in KINDS


## Whether the view compensates the DTO walking bob in 3D for this
## species while the walk actually renders (same `rendered_strength`
## weighting as the person walk correction). All species except the
## rabbit: its bounce is the gait itself (static hind paws, hopping
## front paws), so the original bob stays visible. The tap hop is
## never part of `walk_bob` and stays untouched for every species.
static func bob_compensated(kind: String) -> bool:
	return kind in ["cat", "dog", "turtle", "deer"]


## The per-species rig table (built once): stride in metres per phase
## step, parts {code: {pivot, axis, amp, offset}}, the legs whose angles
## drive the ground lift, the codes the rigid fallback animates (head
## and ears stay static there, like the person's arms), and the fitted
## ground-contact pair. Amplitudes are small toy motions on purpose.
static func spec(kind: String) -> Dictionary:
	if _specs.has(kind):
		return _specs[kind]
	var s := {}
	match kind:
		"rabbit":
			# Sitting: alternate front paws and a gentle ear sway. The
			# world hop/bob stays the only vertical motion.
			s = {
				"stride": 0.35,
				"parts": {
					PART_LEG_FRONT_ZPOS: {"pivot": Vector3(0.11, 0.11, 0.06), "axis": Z_AXIS, "amp": 0.07, "offset": 0.0},
					PART_LEG_FRONT_ZNEG: {"pivot": Vector3(0.11, 0.11, -0.06), "axis": Z_AXIS, "amp": 0.07, "offset": 1.0},
					PART_EAR_ZPOS: {"pivot": Vector3(0.07, 0.455, 0.05), "axis": Z_AXIS, "amp": 0.05, "offset": 0.5},
					PART_EAR_ZNEG: {"pivot": Vector3(0.07, 0.455, -0.05), "axis": Z_AXIS, "amp": 0.05, "offset": 1.5},
				},
				"leg_codes": [PART_LEG_FRONT_ZPOS, PART_LEG_FRONT_ZNEG],
				"rigid_codes": [PART_LEG_FRONT_ZPOS, PART_LEG_FRONT_ZNEG],
				# Probe-fitted: static hind paws pin the minimum at the
				# base for every phase, so no lift is needed (or wanted).
				"ground_h": 0.10, "ground_r": 0.0,
			}
		"cat":
			# Lateral sequence: front z+, back z+, front z-, back z-.
			s = {
				"stride": 0.32,
				"parts": {
					PART_LEG_FRONT_ZPOS: {"pivot": Vector3(0.068, 0.13, 0.048), "axis": Z_AXIS, "amp": 0.15, "offset": 0.0},
					PART_LEG_FRONT_ZNEG: {"pivot": Vector3(0.068, 0.13, -0.048), "axis": Z_AXIS, "amp": 0.15, "offset": 1.0},
					PART_LEG_BACK_ZPOS: {"pivot": Vector3(-0.068, 0.13, 0.048), "axis": Z_AXIS, "amp": 0.15, "offset": 0.5},
					PART_LEG_BACK_ZNEG: {"pivot": Vector3(-0.068, 0.13, -0.048), "axis": Z_AXIS, "amp": 0.15, "offset": 1.5},
					PART_TAIL: {"pivot": Vector3(-0.12, 0.19, 0.0), "axis": Y_AXIS, "amp": 0.14, "offset": 0.25},
				},
				"leg_codes": [PART_LEG_FRONT_ZPOS, PART_LEG_FRONT_ZNEG, PART_LEG_BACK_ZPOS, PART_LEG_BACK_ZNEG],
				"rigid_codes": [PART_LEG_FRONT_ZPOS, PART_LEG_FRONT_ZNEG, PART_LEG_BACK_ZPOS, PART_LEG_BACK_ZNEG, PART_TAIL],
				# Probe-fitted: worst dip ~1.1 mm without any lift, so
				# ground_r 0 keeps the cat planted without floating it.
				"ground_h": 0.10, "ground_r": 0.0,
			}
		"turtle":
			# Slow short diagonal steps under the unchanged shell, plus a
			# modest head pitch (shader only; rigid keeps the head still).
			s = {
				"stride": 0.55,
				"parts": {
					PART_LEG_FRONT_ZPOS: {"pivot": Vector3(0.15, 0.065, 0.11), "axis": Z_AXIS, "amp": 0.09, "offset": 0.0},
					PART_LEG_FRONT_ZNEG: {"pivot": Vector3(0.15, 0.065, -0.11), "axis": Z_AXIS, "amp": 0.09, "offset": 1.0},
					PART_LEG_BACK_ZPOS: {"pivot": Vector3(-0.15, 0.065, 0.11), "axis": Z_AXIS, "amp": 0.09, "offset": 1.0},
					PART_LEG_BACK_ZNEG: {"pivot": Vector3(-0.15, 0.065, -0.11), "axis": Z_AXIS, "amp": 0.09, "offset": 0.0},
					PART_HEAD: {"pivot": Vector3(0.16, 0.10, 0.0), "axis": Z_AXIS, "amp": 0.07, "offset": 0.5},
				},
				"leg_codes": [PART_LEG_FRONT_ZPOS, PART_LEG_FRONT_ZNEG, PART_LEG_BACK_ZPOS, PART_LEG_BACK_ZNEG],
				"rigid_codes": [PART_LEG_FRONT_ZPOS, PART_LEG_FRONT_ZNEG, PART_LEG_BACK_ZPOS, PART_LEG_BACK_ZNEG],
				# Probe-fitted: the shell-low legs never dip below the
				# static base, so no lift is needed (or wanted).
				"ground_h": 0.065, "ground_r": 0.0,
			}
		"deer":
			# Gentle diagonal steps, subtle head pitch and ear sway.
			s = {
				"stride": 0.42,
				"parts": {
					PART_LEG_FRONT_ZPOS: {"pivot": Vector3(0.08, 0.21, 0.055), "axis": Z_AXIS, "amp": 0.13, "offset": 0.0},
					PART_LEG_FRONT_ZNEG: {"pivot": Vector3(0.08, 0.21, -0.055), "axis": Z_AXIS, "amp": 0.13, "offset": 1.0},
					PART_LEG_BACK_ZPOS: {"pivot": Vector3(-0.08, 0.21, 0.055), "axis": Z_AXIS, "amp": 0.13, "offset": 1.0},
					PART_LEG_BACK_ZNEG: {"pivot": Vector3(-0.08, 0.21, -0.055), "axis": Z_AXIS, "amp": 0.13, "offset": 0.0},
					PART_HEAD: {"pivot": Vector3(0.17, 0.36, 0.0), "axis": Z_AXIS, "amp": 0.05, "offset": 0.5},
					PART_EAR_ZPOS: {"pivot": Vector3(0.20, 0.44, 0.04), "axis": Z_AXIS, "amp": 0.06, "offset": 0.0},
					PART_EAR_ZNEG: {"pivot": Vector3(0.20, 0.44, -0.04), "axis": Z_AXIS, "amp": 0.06, "offset": 1.0},
				},
				"leg_codes": [PART_LEG_FRONT_ZPOS, PART_LEG_FRONT_ZNEG, PART_LEG_BACK_ZPOS, PART_LEG_BACK_ZNEG],
				"rigid_codes": [PART_LEG_FRONT_ZPOS, PART_LEG_FRONT_ZNEG, PART_LEG_BACK_ZPOS, PART_LEG_BACK_ZNEG],
				"ground_h": 0.19, "ground_r": 0.028,
			}
		_:
			# Dog (default): diagonal pairs and a restrained tail wag.
			s = {
				"stride": 0.35,
				"parts": {
					PART_LEG_FRONT_ZPOS: {"pivot": Vector3(0.085, 0.095, 0.062), "axis": Z_AXIS, "amp": 0.16, "offset": 0.0},
					PART_LEG_FRONT_ZNEG: {"pivot": Vector3(0.085, 0.095, -0.062), "axis": Z_AXIS, "amp": 0.16, "offset": 1.0},
					PART_LEG_BACK_ZPOS: {"pivot": Vector3(-0.085, 0.095, 0.062), "axis": Z_AXIS, "amp": 0.16, "offset": 1.0},
					PART_LEG_BACK_ZNEG: {"pivot": Vector3(-0.085, 0.095, -0.062), "axis": Z_AXIS, "amp": 0.16, "offset": 0.0},
					PART_TAIL: {"pivot": Vector3(-0.13, 0.19, 0.0), "axis": Y_AXIS, "amp": 0.18, "offset": 0.5},
				},
				"leg_codes": [PART_LEG_FRONT_ZPOS, PART_LEG_FRONT_ZNEG, PART_LEG_BACK_ZPOS, PART_LEG_BACK_ZNEG],
				"rigid_codes": [PART_LEG_FRONT_ZPOS, PART_LEG_FRONT_ZNEG, PART_LEG_BACK_ZPOS, PART_LEG_BACK_ZNEG, PART_TAIL],
				# Probe-fitted: without lift the dog dips ~0.7 mm and
				# floats ~1.2 mm; this small lever cancels the dip
				# without lifting the whole dog off the ground.
				"ground_h": 0.06, "ground_r": 0.0095,
			}
	_specs[kind] = s
	return s


static func stride_for(kind: String) -> float:
	return float(spec(kind).stride)


static func phase_steps_for(kind: String, distance_m: float) -> float:
	return distance_m / stride_for(kind)


static func rigid_codes(kind: String) -> Array:
	return (spec(kind).rigid_codes as Array).duplicate()


static func pivot_for(kind: String, code: int) -> Vector3:
	var part: Dictionary = (spec(kind).parts as Dictionary).get(code, {})
	return part.get("pivot", Vector3.ZERO) if not part.is_empty() else Vector3.ZERO


## Cubic shaping of a phase cosine, identical to the `cubic` gait
## profile of `PersonWalk.swing_for` (and to the GLSL `shaped` below).
static func shape(u: float) -> float:
	return u * (1.5 - 0.5 * u * u)


## Rotation angle (radians about the part axis) at phase/strength.
static func limb_angle(kind: String, code: int, phase_steps: float, strength: float) -> float:
	var part: Dictionary = (spec(kind).parts as Dictionary).get(code, {})
	if part.is_empty():
		return 0.0
	var u := cos((phase_steps - float(part.offset)) * PI)
	return float(part.amp) * strength * shape(u)


## The transform rotating one part about its pivot by its gait angle:
## `p' = pivot + R * (p - pivot)` (the ground lift is separate).
static func limb_transform(kind: String, code: int, phase_steps: float, strength: float) -> Transform3D:
	var angle := limb_angle(kind, code, phase_steps, strength)
	if angle == 0.0:
		return Transform3D.IDENTITY
	var part: Dictionary = (spec(kind).parts as Dictionary).get(code, {})
	var pivot: Vector3 = part.get("pivot", Vector3.ZERO)
	var axis: Vector3 = part.get("axis", Z_AXIS)
	var basis := Basis(axis, angle)
	return Transform3D(basis, pivot - basis * pivot)


## Vertical ground-contact lift (metres, >= 0) for the whole model at
## this phase/strength, from the largest current leg angle.
static func ground_lift(kind: String, phase_steps: float, strength: float) -> float:
	var s := spec(kind)
	var a_max := 0.0
	for code in (s.leg_codes as Array):
		a_max = maxf(a_max, absf(limb_angle(kind, int(code), phase_steps, strength)))
	if a_max <= 0.0:
		return 0.0
	return maxf(0.0, float(s.ground_r) * absf(sin(a_max)) - float(s.ground_h) * (1.0 - cos(a_max)))


## GLSL float literal (always with a decimal point).
static func _f(v: float) -> String:
	var text := str(v)
	if not text.contains(".") and not text.contains("e") and not text.contains("n"):
		text += ".0"
	return text


static func _vec3(v: Vector3) -> String:
	return "vec3(%s,%s,%s)" % [_f(v.x), _f(v.y), _f(v.z)]


## The shared animal walk shader for one species. Fragment mirrors the
## person walk shader (vertex-colour albedo, roughness 0.95, specular
## baked per material variant by the view through `%SPECULAR%` /
## `%SPECULAR_MODE%` / `%ALPHA_LINE%`); the vertex side is generated
## from the spec table above: one angle variable per part code (absent
## codes get amplitude 0 and an identity rotation), the ground lift
## from the leg angles, and `deform_mix` selecting the branch or the
## mix formulation. Both formulations compute the same per-part
## pivot rotations and the same lift, so a vertex at weight 1 lands
## identically in either branch, exactly like the rigid fallback.
static func shader_code(kind: String, deform_mix: bool) -> String:
	var s := spec(kind)
	var parts: Dictionary = s.parts
	var angles := ""
	var a_terms: Array = []
	for code in range(1, 9):
		var part: Dictionary = parts.get(code, {})
		var amp := float(part.get("amp", 0.0))
		var offset := float(part.get("offset", 0.0))
		angles += "\tfloat ang%d = %s * shaped(cos((animal_phase - %s) * PI_C)) * animal_strength;\n" % [code, _f(amp), _f(offset)]
		if int(code) in s.leg_codes:
			a_terms.append("abs(ang%d)" % code)
	var a_max: String = a_terms[0]
	for term in a_terms.slice(1):
		a_max = "max(%s, %s)" % [a_max, term]
	var lift := "\tfloat lift = max(0.0, GROUND_R * abs(sin(%s)) - GROUND_H * (1.0 - cos(%s)));\n" % [a_max, a_max]
	var deform := ""
	if deform_mix:
		var rs := ""
		var ns := ""
		for code in range(1, 9):
			var part: Dictionary = parts.get(code, {})
			var pivot: Vector3 = part.get("pivot", Vector3.ZERO)
			var rot := "rotate_y" if (part.get("axis", Z_AXIS) as Vector3) == Y_AXIS else "rotate_z"
			rs += "\tvec3 r%d = %s + %s(VERTEX - %s, ang%d);\n" % [code, _vec3(pivot), rot, _vec3(pivot), code]
			ns += "\tvec3 n%d = %s(NORMAL, ang%d);\n" % [code, rot, code]
		deform = angles + lift + rs + ns
		deform += "\tVERTEX = mix(VERTEX, %s, w);\n" % _mix_sum("r")
		deform += "\tNORMAL = normalize(mix(NORMAL, %s, w));\n" % _mix_sum("n")
		deform += "\tVERTEX.y += lift;\n"
	else:
		deform = angles + lift
		deform += "\tif (w >= 0.0015 && part >= 0.5) {\n"
		deform += "\t\tfloat angle = 0.0;\n\t\tvec3 pivot = vec3(0.0);\n\t\tfloat use_y = 0.0;\n"
		for code in range(1, 9):
			var part: Dictionary = parts.get(code, {})
			var pivot: Vector3 = part.get("pivot", Vector3.ZERO)
			var cond := ""
			if code == 1:
				cond = "if (part < 1.5)"
			elif code == 8:
				cond = "else"
			else:
				cond = "else if (part < %s)" % _f(float(code) + 0.5)
			deform += "\t\t%s { angle = ang%d; pivot = %s; use_y = %s; }\n" % [cond, code, _vec3(pivot), _f(1.0 if (part.get("axis", Z_AXIS) as Vector3) == Y_AXIS else 0.0)]
		deform += "\t\tfloat a = angle * w;\n"
		deform += "\t\tVERTEX = pivot + (use_y > 0.5 ? rotate_y(VERTEX - pivot, a) : rotate_z(VERTEX - pivot, a));\n"
		deform += "\t\tNORMAL = use_y > 0.5 ? rotate_y(NORMAL, a) : rotate_z(NORMAL, a);\n"
		deform += "\t}\n"
		deform += "\tVERTEX.y += lift;\n"
	var code_text := SHADER_CODE.replace("%DEFORM%", deform)
	code_text = code_text.replace("%GROUND_H%", _f(float(s.ground_h))).replace("%GROUND_R%", _f(float(s.ground_r)))
	return code_text


static func _mix_sum(prefix: String) -> String:
	var terms: Array = []
	for code in range(1, 9):
		if code == 1:
			terms.append("%s%d * (1.0 - step(1.5, part))" % [prefix, code])
		elif code == 8:
			terms.append("%s%d * step(7.5, part)" % [prefix, code])
		else:
			terms.append("%s%d * (step(%s, part) * (1.0 - step(%s, part)))" % [prefix, code, _f(float(code) - 0.5), _f(float(code) + 0.5)])
	return " + ".join(terms)


const SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled%SPECULAR_MODE%;

instance uniform float animal_phase = 0.0;
instance uniform float animal_strength = 0.0;

const float PI_C = 3.141592653589793;
const float GROUND_H = %GROUND_H%;
const float GROUND_R = %GROUND_R%;

float shaped(float u) {
	return u * (1.5 - 0.5 * u * u);
}

vec3 rotate_z(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x * c - p.y * s, p.x * s + p.y * c, p.z);
}

vec3 rotate_y(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c);
}

void vertex() {
	float part = UV2.x;
	float w = clamp(UV2.y, 0.0, 1.0);
%DEFORM%}

void fragment() {
	%ALPHA_LINE%ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = %SPECULAR%;
	METALLIC = 0.0;
}
"""
