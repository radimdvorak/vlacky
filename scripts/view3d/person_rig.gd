extends RefCounted
## Single source of truth for the person limb rig (Character Art VI-A2
## architectural frame): part codes baked into UV2.x, hip/shoulder pivots
## in model metres, swing amplitudes, and the one `limb_transform` every
## rendering technique derives its limb motion from. The walk shader
## substitutes these constants into its `%…%` placeholders (its GLSL is a
## copy of `limb_transform` + `PersonWalk.body_drop`), the rigid-parts
## technique splits meshes and poses pivots by them, and a future
## Skeleton3D technique can map part code -> bone index and UV2.y (the
## baked weight) -> bone weight on the same codes. `person_model.gd`
## aliases its `PART_*`/`HIP_*` names to these constants; nothing else may
## redefine them.
##
## Model space contract (unchanged): feet on y = 0, facing +X, legs at
## z = +-HIP_Z, shoulders at z = +-SHOULDER_Z. Swing rotates a part about
## the Z axis through its pivot: positive swing swings the z+ leg forward
## (+X) and the z- leg back, arms opposite (counter-swing).

## Part codes baked into UV2.x by `ShapeSink` (weight in UV2.y).
const PART_BODY := 0
const PART_LEG_ZPOS := 1
const PART_LEG_ZNEG := 2
const PART_ARM_ZPOS := 3
const PART_ARM_ZNEG := 4
const PART_SKIRT_ZPOS := 5
const PART_SKIRT_ZNEG := 6

## Pivot heights and side offsets in model metres.
const HIP_HEIGHT := 0.145
const HIP_Z := 0.054
const SHOULDER_Y := 0.30
const SHOULDER_Z := 0.085
const HIP_PIVOT_ZPOS := Vector3(0.0, HIP_HEIGHT, HIP_Z)
const HIP_PIVOT_ZNEG := Vector3(0.0, HIP_HEIGHT, -HIP_Z)
const SHOULDER_PIVOT_ZPOS := Vector3(0.0, SHOULDER_Y, SHOULDER_Z)
const SHOULDER_PIVOT_ZNEG := Vector3(0.0, SHOULDER_Y, -SHOULDER_Z)

## Swing amplitudes (radians at swing 1): legs full, arms counter-swing a
## little less, skirt/coat halves follow their leg (their UV2 weight
## scales the effect in the shader; rigid parts keep cloth static).
const LEG_AMPLITUDE := 0.52
const ARM_AMPLITUDE := 0.36


## The pivot a part rotates about (body parts: the origin, unused).
static func pivot_for(part: int) -> Vector3:
	match part:
		PART_LEG_ZPOS, PART_SKIRT_ZPOS:
			return HIP_PIVOT_ZPOS
		PART_LEG_ZNEG, PART_SKIRT_ZNEG:
			return HIP_PIVOT_ZNEG
		PART_ARM_ZPOS:
			return SHOULDER_PIVOT_ZPOS
		PART_ARM_ZNEG:
			return SHOULDER_PIVOT_ZNEG
	return Vector3.ZERO


## Rotation angle (radians about +Z) of one part at a given swing
## (swing = strength * cos(phase * PI), see `PersonWalk`).
static func limb_angle(part: int, swing: float) -> float:
	match part:
		PART_LEG_ZPOS, PART_SKIRT_ZPOS:
			return LEG_AMPLITUDE * swing
		PART_LEG_ZNEG, PART_SKIRT_ZNEG:
			return -LEG_AMPLITUDE * swing
		PART_ARM_ZPOS:
			return -ARM_AMPLITUDE * swing
		PART_ARM_ZNEG:
			return ARM_AMPLITUDE * swing
	return 0.0


## The transform rotating one part about its pivot by its swing angle:
## `p' = pivot + R * (p - pivot)`. The whole-body ground-contact shift is
## separate (`PersonWalk.body_drop`); rigid parts add it to the node,
## bone poses apply it to the root, the shader adds it to every vertex.
static func limb_transform(part: int, swing: float) -> Transform3D:
	var pivot := pivot_for(part)
	var angle := limb_angle(part, swing)
	if angle == 0.0:
		return Transform3D.IDENTITY
	var basis := Basis(Vector3(0.0, 0.0, 1.0), angle)
	return Transform3D(basis, pivot - basis * pivot)
