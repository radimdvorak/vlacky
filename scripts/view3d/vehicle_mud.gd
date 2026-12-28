extends RefCounted
## Lays mud over the live models of the road vehicles in 3D. The materials are shared by
## every vehicle of the same size and amount; a clean vehicle has none and costs one
## comparison a frame.
const Art := preload("res://scripts/wash_art.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
const SHADER := preload("res://scripts/view3d/mud.gdshader")
## Made for the game, see assets/textures/README.md.
const BLOTS := preload("res://assets/textures/mud.png")
const STEPS := preload("res://scripts/road_car.gd").MUD_STEPS
## Middle of a front wheel that turns; it is a mesh of its own around it.
const WHEEL_HEIGHT := 0.13
## The phases with their own light on the mud; every other phase is day.
const PHASES := ["day", "evening", "night"]

var _materials: Dictionary = {}


## One frame of one vehicle. Doors and wheels come and go as children, so their number
## tells when to look again; the day phase tells when the light on the mud changes.
func sync(model: Node3D, pose, winter: bool, phase := "day") -> void:
	if phase not in Art.LIGHT: phase = "day"
	if pose.mud_step == 0 and not model.has_meta("mud"): return
	var state: int = (pose.mud_step * 1000 + model.get_child_count() * 2 + (1 if winter else 0)) * PHASES.size() + PHASES.find(phase)
	if model.get_meta("mud", 0) == state: return
	var step: int = pose.mud_step
	if step == 0: model.remove_meta("mud")
	else: model.set_meta("mud", state)
	var long: bool = pose.kind in RoadKind.LONG
	# Boxes of the models without LOD are in metres, the baked car is not.
	var size: float = model.get_child(0).scale.x
	var wheels: Array = model.get_meta("steer_wheels", [])
	var glass = model.get_meta("glass") if model.has_meta("glass") else null
	for part in model.get_children():
		if part is MeshInstance3D and part != glass:
			part.material_overlay = null if step == 0 else material(step, long, winter, size, part in wheels, phase)


func material(step: int, long: bool, winter: bool, size: float, wheel := false, phase := "day") -> ShaderMaterial:
	if phase not in Art.LIGHT: phase = "day"
	var key := [step, long, winter, size, wheel, phase]
	if not _materials.has(key):
		var made := ShaderMaterial.new()
		made.shader = SHADER
		made.set_shader_parameter("blots", BLOTS)
		made.set_shader_parameter("mud", float(step) / STEPS)
		# The shader is unshaded, so the day light of the foam is baked into the tone.
		made.set_shader_parameter("tone", Art.tone(winter) * Art.LIGHT.get(phase, Color.WHITE))
		made.set_shader_parameter("size", size)
		made.set_shader_parameter("lift", WHEEL_HEIGHT if wheel else 0.0)
		made.set_shader_parameter("tall", 0.8 if long else 0.36)
		_materials[key] = made
	return _materials[key]
