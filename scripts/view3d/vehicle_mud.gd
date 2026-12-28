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

var _materials: Dictionary = {}


## One frame of one vehicle. Doors and wheels come and go as children, so their number
## tells when to look again.
func sync(model: Node3D, pose, winter: bool) -> void:
	if pose.mud_step == 0 and not model.has_meta("mud"): return
	var state: int = pose.mud_step * 1000 + model.get_child_count() * 2 + (1 if winter else 0)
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
			part.material_overlay = null if step == 0 else material(step, long, winter, size, part in wheels)


func material(step: int, long: bool, winter: bool, size: float, wheel := false) -> ShaderMaterial:
	var key := [step, long, winter, size, wheel]
	if not _materials.has(key):
		var made := ShaderMaterial.new()
		made.shader = SHADER
		made.set_shader_parameter("blots", BLOTS)
		made.set_shader_parameter("mud", float(step) / STEPS)
		made.set_shader_parameter("tone", Art.tone(winter))
		made.set_shader_parameter("size", size)
		made.set_shader_parameter("lift", WHEEL_HEIGHT if wheel else 0.0)
		made.set_shader_parameter("tall", 0.8 if long else 0.36)
		_materials[key] = made
	return _materials[key]
