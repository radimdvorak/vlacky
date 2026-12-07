extends RefCounted
## Person model variants A (gentle evolution), B (fairy-tale figure) and C (hand-painted toy).
## Style O stays in `character_models.gd`. Every variant keeps the original feet on y = 0,
## the +X facing, the seat height and the one-merged-mesh contract. Style C paints soft local
## shading, colour transitions and face details into the vertex colours, so it needs no
## extra material, texture or draw call.
##
## Triangle budget per merged mesh: LOD 0 <= 2500, LOD 1 <= 500, LOD 2 <= 100 (cap included).
## At LOD 1 the small details become boxes and the hair keeps two rows; LOD 2 is the same
## five-box silhouette for every new style.

const SKIN := Color("efc695")
const SKIN_WARM := Color("e7b985")
const HAIR := Color("715443")
const EYE := Color("39494d")
const MOUTH := Color("b45f55")
const CHEEK := Color("e8a091")
const SHOE := Color("5d6264")
const BOOT := Color("6b4a33")
const BELT := Color("6b4a33")
const BUTTON := Color("4b3c33")
const BUCKLE := Color("c9a24a")

var view
var _owner
var _lod := 0
var _segments := 12
var _rings := 6


func build(owner, model: Node3D, style: int, color: Color, lod: int, christmas: bool) -> void:
	_owner = owner
	view = owner.view
	_lod = lod
	_segments = owner._segments
	_rings = owner._rings
	if style == 1: _person_a(model, color, lod, christmas)
	else: _person_b(model, color, lod, christmas, style == 3)


## Style A: the original proportions, a friendlier face, ears, a fitted haircut and clearer
## clothes (collar, belt, cuffs, separated trousers). It stays deliberately close to O.
func _person_a(model: Node3D, color: Color, lod: int, christmas: bool) -> void:
	if lod == 2:
		_low_person(model, color, color.darkened(0.30), false, Vector3(0.225, 0.21, 0.215), Vector3(0, 0.45, 0), christmas)
		return
	if lod == 1:
		_person_a_low(model, color, christmas)
		return
	var trousers: Color = color.darkened(0.30)
	var collar: Color = color.lightened(0.30)
	var head_center := Vector3(0, 0.45, 0)
	for z in [-0.065, 0.065]:
		view.box(model, Vector3(0.15, 0.02, 0.09), Vector3(0.025, 0.01, z), SHOE.darkened(0.25))
		_ball(model, Vector3(0.025, 0.05, z), Vector3(0.15, 0.085, 0.09), SHOE, false, Callable(), 6, 3)
		_cylinder(model, Vector3(0, 0.17, z), 0.053, 0.049, 0.19, trousers, 8)
	# Trousers and torso are separate volumes, divided by a belt.
	_ball(model, Vector3(0, 0.285, 0), Vector3(0.195, 0.12, 0.22), trousers, false, Callable(), 8, 4)
	_ball(model, Vector3(0, 0.345, 0), Vector3(0.21, 0.17, 0.235), color, false, Callable(), 10, 5)
	view.box(model, Vector3(0.205, 0.025, 0.235), Vector3(0, 0.30, 0), BELT)
	_cylinder(model, Vector3(0, 0.435, 0), 0.045, 0.045, 0.075, SKIN_WARM, 6)
	_collar(model, collar, 0.386, 0.096, 0.122, 0.102, 0.128)
	for z in [-0.14, 0.14]:
		_cylinder(model, Vector3(0, 0.345, z), 0.04, 0.036, 0.16, color, 8)
		_cylinder(model, Vector3(0, 0.273, z), 0.04, 0.04, 0.024, collar, 6)
		_ball(model, Vector3(0, 0.252, signf(z) * 0.145), Vector3(0.056, 0.063, 0.052), SKIN, false, Callable(), 6, 3)
	_ball(model, head_center, Vector3(0.225, 0.21, 0.215), SKIN)
	_face(model, head_center, true, false, 0.468)
	_hair(model, head_center, Vector3(0.119, 0.118, 0.112), HAIR, false, true)
	_button(model, Vector3(0.108, 0.392, 0), 0.015)
	_button(model, Vector3(0.108, 0.362, 0), 0.015)
	if christmas: _owner._cap(model, Vector3(-0.002, 0.515, 0), Vector2(0.129, 0.124), 6, 3)


## The cheap silhouette of A: boxes and low spheres keep the height, clothes colours and cap.
func _person_a_low(model: Node3D, color: Color, christmas: bool) -> void:
	var trousers: Color = color.darkened(0.30)
	var collar: Color = color.lightened(0.30)
	for z in [-0.065, 0.065]:
		view.box(model, Vector3(0.15, 0.09, 0.09), Vector3(0.025, 0.045, z), SHOE)
		view.box(model, Vector3(0.095, 0.19, 0.095), Vector3(0, 0.17, z), trousers)
	view.box(model, Vector3(0.195, 0.12, 0.22), Vector3(0, 0.285, 0), trousers)
	view.box(model, Vector3(0.21, 0.17, 0.235), Vector3(0, 0.345, 0), color)
	view.box(model, Vector3(0.213, 0.025, 0.238), Vector3(0, 0.30, 0), BELT)
	_collar(model, collar, 0.382, 0.098, 0.124, 0.104, 0.13)
	for z in [-0.14, 0.14]:
		view.box(model, Vector3(0.076, 0.16, 0.076), Vector3(0, 0.345, z), color)
		view.box(model, Vector3(0.056, 0.063, 0.052), Vector3(0, 0.252, signf(z) * 0.145), SKIN)
	_ball(model, Vector3(0, 0.45, 0), Vector3(0.225, 0.21, 0.215), SKIN)
	_face(model, Vector3(0, 0.45, 0), false, false, 0.468)
	_hair(model, Vector3(0, 0.45, 0), Vector3(0.119, 0.118, 0.112), HAIR, false, true)
	if christmas: _owner._cap(model, Vector3(-0.002, 0.515, 0), Vector2(0.129, 0.124), 6, 3)


## Style B: a fuller fairy-tale silhouette with shaped boots, separate legs, arms with hands,
## a tapered torso, a natural asymmetric haircut and simple clothes details. Style C calls the
## same build with `painted = true` and adds hand-painted vertex shading and face colour.
func _person_b(model: Node3D, color: Color, lod: int, christmas: bool, painted: bool) -> void:
	if lod == 2:
		_low_person(model, color, color.darkened(0.34), painted, Vector3(0.23, 0.215, 0.22), Vector3(0, 0.46, 0), christmas)
		return
	if lod == 1:
		_person_b_low(model, color, christmas, painted)
		return
	var trousers: Color = color.darkened(0.34)
	var collar: Color = color.lightened(0.34)
	var head_center := Vector3(0, 0.46, 0)
	for z in [-0.066, 0.066]:
		# Boots: a dark sole, a rounded upper and a short shaft.
		view.box(model, Vector3(0.16, 0.022, 0.098), Vector3(0.025, 0.011, z), BOOT.darkened(0.28))
		_ball(model, Vector3(0.025, 0.052, z), Vector3(0.15, 0.082, 0.094), BOOT, painted,
			func(_v: Vector3, _n: Vector3) -> Color: return BOOT.lightened(0.04), 6, 3)
		_cylinder(model, Vector3(0, 0.088, z), 0.054, 0.052, 0.035, BOOT, 6, painted,
			func(v: Vector3, _n: Vector3) -> Color: return _shade(BOOT, 0.88 + 0.14 * (v.y + 0.5)))
		_cylinder(model, Vector3(0, 0.178, z), 0.054, 0.048, 0.175, trousers, 8, painted,
			func(v: Vector3, _n: Vector3) -> Color: return _shade(trousers, 0.84 + 0.19 * (v.y + 0.5)))
	_ball(model, Vector3(0, 0.258, 0), Vector3(0.195, 0.115, 0.218), trousers, painted,
		func(v: Vector3, _n: Vector3) -> Color: return _shade(trousers, 0.86 + 0.20 * (v.y + 0.5)), 8, 4)
	_torso(model, color, painted)
	# A leather belt with a small buckle.
	view.box(model, Vector3(0.196, 0.024, 0.222), Vector3(0, 0.298, 0), BELT)
	view.box(model, Vector3(0.012, 0.026, 0.032), Vector3(0.096, 0.298, 0), BUCKLE)
	_collar(model, collar, 0.382, 0.098, 0.124, 0.104, 0.13)
	# Shoulder caps make the arms read separately from the torso.
	for z in [-0.142, 0.142]:
		var arm_z: float = signf(z) * 0.142
		_ball(model, Vector3(0, 0.406, z), Vector3(0.075, 0.08, 0.075), color, painted,
			func(_v: Vector3, _n: Vector3) -> Color: return _shade(color, 1.05), 6, 3)
		_cylinder(model, Vector3(0, 0.345, arm_z), 0.04, 0.034, 0.13, color, 8, painted,
			func(v: Vector3, _n: Vector3) -> Color: return _shade(color, 0.84 + 0.21 * (v.y + 0.5)))
		_cylinder(model, Vector3(0, 0.278, arm_z), 0.041, 0.041, 0.022, collar, 6)
		_ball(model, Vector3(0, 0.247, signf(z) * 0.148), Vector3(0.058, 0.068, 0.054), SKIN, painted,
			func(_v: Vector3, _n: Vector3) -> Color: return _shade(SKIN, 0.97), 6, 3)
	_ball(model, head_center, Vector3(0.23, 0.215, 0.22), SKIN, painted,
		func(v: Vector3, _n: Vector3) -> Color: return _shade(SKIN, 0.985 + 0.03 * (v.y + 0.5)))
	_face(model, head_center, true, painted, 0.478)
	_hair(model, head_center, Vector3(0.123, 0.118, 0.116), HAIR, painted, false)
	_clothing_details(model, color, painted)
	if christmas: _owner._cap(model, Vector3(-0.002, 0.525, 0), Vector2(0.132, 0.127), 6, 3)


## The cheap silhouette of B: boxes and one low head, still with the collar, belt, ears and cap.
func _person_b_low(model: Node3D, color: Color, christmas: bool, painted: bool) -> void:
	var trousers: Color = color.darkened(0.34)
	var collar: Color = color.lightened(0.34)
	for z in [-0.066, 0.066]:
		view.box(model, Vector3(0.16, 0.075, 0.098), Vector3(0.025, 0.0375, z), BOOT)
		view.box(model, Vector3(0.10, 0.18, 0.10), Vector3(0, 0.18, z), trousers)
	_box(model, Vector3(0.195, 0.115, 0.218), Vector3(0, 0.258, 0), trousers, painted,
		func(v: Vector3, _n: Vector3) -> Color: return _shade(trousers, 0.87 + 0.18 * (v.y + 0.5)))
	_box(model, Vector3(0.212, 0.17, 0.234), Vector3(0, 0.355, 0), color, painted,
		func(v: Vector3, _n: Vector3) -> Color: return _shade(color, 0.86 + 0.19 * (v.y + 0.5)))
	view.box(model, Vector3(0.20, 0.024, 0.226), Vector3(0, 0.298, 0), BELT)
	_collar(model, collar, 0.382, 0.098, 0.124, 0.104, 0.13)
	for z in [-0.142, 0.142]:
		view.box(model, Vector3(0.076, 0.13, 0.076), Vector3(0, 0.345, signf(z) * 0.142), color)
		view.box(model, Vector3(0.058, 0.068, 0.054), Vector3(0, 0.247, signf(z) * 0.148), SKIN)
	_ball(model, Vector3(0, 0.46, 0), Vector3(0.23, 0.215, 0.22), SKIN)
	_face(model, Vector3(0, 0.46, 0), false, painted, 0.478)
	_hair(model, Vector3(0, 0.46, 0), Vector3(0.123, 0.118, 0.116), HAIR, painted, false)
	if christmas: _owner._cap(model, Vector3(-0.002, 0.525, 0), Vector2(0.132, 0.127), 6, 3)


## Shared friendly face: ears, nose, eyes with a highlight and a small smile.
func _face(model: Node3D, center: Vector3, detail: bool, painted: bool, eye_y: float) -> void:
	if detail:
		for z in [-0.1045, 0.1045]:
			_ball(model, Vector3(0, center.y + 0.005, z), Vector3(0.045, 0.055, 0.035), SKIN_WARM, painted, Callable(), 6, 3)
		_ball(model, Vector3(0.114, eye_y - 0.025, 0), Vector3(0.045, 0.038, 0.042), SKIN_WARM, painted, Callable(), 6, 3)
		for z in [-0.046, 0.046]:
			_ball(model, Vector3(0.104, eye_y, z), Vector3.ONE * 0.022, EYE, painted, Callable(), 4, 2)
			_ball(model, Vector3(0.112, eye_y + 0.007, z - 0.004), Vector3.ONE * 0.007, Color.WHITE, painted, Callable(), 4, 2)
	else:
		for z in [-0.1045, 0.1045]:
			view.box(model, Vector3(0.04, 0.05, 0.03), Vector3(0, center.y + 0.005, z), SKIN_WARM)
		view.box(model, Vector3(0.04, 0.035, 0.04), Vector3(0.112, eye_y - 0.025, 0), SKIN_WARM)
		for z in [-0.046, 0.046]:
			view.box(model, Vector3(0.014, 0.02, 0.024), Vector3(0.104, eye_y, z), EYE)
	# Three dots form a small smile; the middle one sits lower.
	for z in [-0.024, 0.0, 0.024]:
		var mouth_y: float = eye_y - 0.036 - (0.007 if is_zero_approx(z) else 0.0)
		if detail:
			_ball(model, Vector3(0.111, mouth_y, z), Vector3.ONE * 0.013, MOUTH, painted, Callable(), 4, 2)
		else:
			view.box(model, Vector3(0.012, 0.011, 0.016), Vector3(0.111, mouth_y, z), MOUTH)
	if painted and detail:
		for z in [-0.058, 0.058]:
			_ball(model, Vector3(0.102, 0.445, z), Vector3(0.045, 0.03, 0.038), CHEEK, true,
				func(_v: Vector3, n: Vector3) -> Color: return SKIN.lerp(CHEEK, smoothstep(0.25, 0.9, n.x)), 6, 3)


## A fitted asymmetric haircut: a shell over the skull, a small quiff and sideburns.
func _hair(model: Node3D, center: Vector3, radius: Vector3, color: Color, painted: bool, soft: bool) -> void:
	var rows := 4 if _lod == 0 else 2
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rows:
		for segment in _segments:
			for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var angle: float = TAU * (segment + corner.x) / _segments
				# Higher at the forehead, lower at the back; a gentle sideways asymmetry.
				var end := lerpf(1.27, 1.15, (cos(angle) + 1.0) * 0.5) + 0.055 * sin(angle * 1.3 + 0.4)
				var theta: float = end * (row + corner.y) / rows
				var normal := Vector3(cos(angle) * sin(theta), cos(theta), sin(angle) * sin(theta))
				var point := center + normal * radius
				if painted:
					var t := clampf((point.y - (center.y - radius.y)) / (2.0 * radius.y), 0.0, 1.0)
					surface.set_color(color.darkened(0.24).lerp(color.lightened(0.12), smoothstep(0.22, 0.95, t)))
				surface.add_vertex(point)
	_add_surface(model, surface, color, painted)
	var quiff_at := Vector3(0.042 if soft else 0.052, center.y + radius.y * 0.84, 0.018)
	if _lod == 0:
		_ball(model, quiff_at, Vector3(0.095, 0.032, 0.072), color, painted,
			func(_v: Vector3, _n: Vector3) -> Color: return color.lightened(0.06), 6, 3)
		for z in [-0.106, 0.106]:
			_ball(model, Vector3(0.0, center.y - 0.012, z), Vector3(0.032, 0.06, 0.022), color, painted,
				func(_v: Vector3, _n: Vector3) -> Color: return color.darkened(0.08), 6, 3)
	else:
		view.box(model, Vector3(0.095, 0.03, 0.072), quiff_at, color)


## Tapered torso with rounded shoulders. Style C paints the shirt darker at the waist and
## under the arms and lighter over the shoulders; a small chest band keeps the exact dye.
func _torso(model: Node3D, color: Color, painted: bool) -> void:
	var bands := [
		[0.264, 0.086, 0.098],
		[0.305, 0.094, 0.108],
		[0.355, 0.106, 0.121],
		[0.405, 0.112, 0.126],
		[0.438, 0.083, 0.100],
	]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in bands.size() - 1:
		_owner._frustum(surface, Vector3(0, bands[i][0], 0), Vector2(bands[i][1], bands[i][2]), Vector3(0, bands[i + 1][0], 0), Vector2(bands[i + 1][1], bands[i + 1][2]))
	# A fan closes the shoulders; the hips hide the open bottom.
	for i in _segments:
		var a0 := TAU * i / _segments
		var a1 := TAU * (i + 1) / _segments
		_owner._outward(surface, Vector3(0, 0.441, 0), Vector3(cos(a0) * 0.083, 0.438, sin(a0) * 0.100), Vector3(cos(a1) * 0.083, 0.438, sin(a1) * 0.100), Vector3(0, 0.2, 0))
	surface.generate_normals()
	var mesh: ArrayMesh = surface.commit()
	if painted:
		_paint_surface(model, mesh, func(point: Vector3, _normal: Vector3) -> Color:
			var t := clampf((point.y - 0.264) / 0.174, 0.0, 1.0)
			var side := clampf(absf(point.z) / 0.126, 0.0, 1.0)
			var shade := 0.84 + 0.22 * t - 0.09 * side
			# Keep a clean band of the true clothes colour across the chest.
			if t > 0.40 and t < 0.64 and absf(point.z) < 0.055: shade = 1.0
			return _shade(color, shade))
	else:
		_add_mesh(model, mesh, color)


## Collar: a soft ring on the shoulders plus two folded front tips and a darker edge line.
func _collar(model: Node3D, color: Color, y: float, rx0: float, rz0: float, rx1: float, rz1: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_owner._frustum(surface, Vector3(0, y, 0), Vector2(rx0, rz0), Vector3(0, y + 0.026, 0), Vector2(rx1, rz1))
	_add_surface(model, surface, color, false)
	if _lod == 0:
		for z in [-0.036, 0.036]:
			var flap := _box(model, Vector3(0.009, 0.046, 0.042), Vector3(0.108, y - 0.012, z), color)
			flap.rotation.x = -signf(z) * 0.34
		var line := SurfaceTool.new()
		line.begin(Mesh.PRIMITIVE_TRIANGLES)
		_owner._frustum(line, Vector3(0, y + 0.024, 0), Vector2(rx1, rz1), Vector3(0, y + 0.029, 0), Vector2(rx1 * 0.99, rz1 * 0.99))
		_add_surface(model, line, color.darkened(0.24), false)


## Chest pocket and buttons: simple clothes details for B and C. C uses painted buttons
## rather than little cylinders at LOD 0 and keeps the shading at the coarser levels.
func _clothing_details(model: Node3D, color: Color, painted: bool) -> void:
	var pocket_color := color.darkened(0.16)
	view.box(model, Vector3(0.009, 0.052, 0.05), Vector3(0.107, 0.353, 0.055), pocket_color)
	view.box(model, Vector3(0.011, 0.013, 0.054), Vector3(0.109, 0.379, 0.055), pocket_color.lightened(0.10))
	for y in [0.404, 0.376, 0.348]:
		if painted:
			view.box(model, Vector3(0.011, 0.022, 0.022), Vector3(0.106, y, 0.0), Color("f1e5cd"))
		else:
			_button(model, Vector3(0.108, y, 0.0), 0.015)


## The cheapest silhouette: feet, trousers, shirt, head and hair. Christmas adds a small
## red cap, so the cap also survives the coarsest level of A-C. Style C paints the boxes.
func _low_person(model: Node3D, color: Color, trousers: Color, painted: bool, head_size: Vector3, head_center: Vector3, christmas: bool) -> void:
	view.box(model, Vector3(0.15, 0.09, 0.19), Vector3(0.025, 0.045, 0), SHOE)
	_box(model, Vector3(0.18, 0.22, 0.22), Vector3(0, 0.18, 0), trousers, painted,
		func(v: Vector3, _n: Vector3) -> Color: return _shade(trousers, 0.86 + 0.18 * (v.y + 0.5)))
	# The shirt stays a flat dye at LOD 2: the clothes colour must survive exactly.
	view.box(model, Vector3(0.20, 0.16, 0.235), Vector3(0, 0.36, 0), color)
	view.box(model, Vector3(head_size.x, head_size.y, head_size.z), Vector3(head_center.x, head_center.y, head_center.z), SKIN)
	view.box(model, Vector3(head_size.x + 0.004, 0.022, head_size.z + 0.002), Vector3(head_center.x, head_center.y + head_size.y * 0.5 + 0.002, head_center.z), HAIR)
	if christmas:
		view.box(model, Vector3(head_size.x + 0.01, 0.024, head_size.z + 0.01), Vector3(head_center.x, head_center.y + head_size.y * 0.5 + 0.035, head_center.z), Color.WHITE)
		view.box(model, Vector3(0.14, 0.07, 0.16), Vector3(head_center.x - 0.012, head_center.y + head_size.y * 0.5 + 0.082, head_center.z), Color("c8322b"))
		view.box(model, Vector3(0.06, 0.06, 0.06), Vector3(head_center.x - 0.05, head_center.y + head_size.y * 0.5 + 0.125, head_center.z), Color.WHITE)


func _shade(color: Color, factor: float) -> Color:
	return color.lightened(factor - 1.0) if factor > 1.0 else color.darkened(1.0 - factor)


func _ball(parent: Node3D, at: Vector3, size: Vector3, color: Color, painted := false, shade: Callable = Callable(), segments := 0, rings := 0) -> MeshInstance3D:
	if not painted:
		return _part(parent, _sphere_mesh(segments, rings), at, size, color)
	return _painted(parent, _sphere_mesh(segments, rings), at, size, shade if shade.is_valid() else func(_v: Vector3, _n: Vector3) -> Color: return color)


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color, painted := false, shade: Callable = Callable()) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	if not painted:
		return _part(parent, mesh, at, Vector3.ONE, color)
	return _painted(parent, mesh, at, Vector3.ONE, shade if shade.is_valid() else func(_v: Vector3, _n: Vector3) -> Color: return color)


func _cylinder(parent: Node3D, at: Vector3, top: float, bottom: float, height: float, color: Color, segments := 0, painted := false, shade: Callable = Callable()) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments if segments > 0 else _segments
	mesh.rings = 1
	if not painted:
		return _part(parent, mesh, at, Vector3.ONE, color)
	return _painted(parent, mesh, at, Vector3.ONE, shade if shade.is_valid() else func(_v: Vector3, _n: Vector3) -> Color: return color)


func _button(parent: Node3D, at: Vector3, radius: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.008
	mesh.radial_segments = 6
	mesh.rings = 1
	_part(parent, mesh, at, Vector3.ONE, BUTTON)


func _sphere_mesh(segments := 0, rings := 0) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = segments if segments > 0 else _segments
	mesh.rings = rings if rings > 0 else _rings
	return mesh


func _part(parent: Node3D, mesh: Mesh, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.scale = size
	part.material_override = view.material(color, true)
	parent.add_child(part)
	return part


## Copies a primitive mesh and gives every vertex its painted colour.
func _painted(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, size: Vector3, shade: Callable) -> MeshInstance3D:
	var arrays: Array = mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	for i in vertices.size():
		colors[i] = shade.call(vertices[i], normals[i] if i < normals.size() else Vector3.UP)
	arrays[Mesh.ARRAY_COLOR] = colors
	var painted := ArrayMesh.new()
	painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var part := MeshInstance3D.new()
	part.mesh = painted
	part.position = at
	part.scale = size
	part.material_override = view.vertex_material()
	parent.add_child(part)
	return part


func _paint_surface(parent: Node3D, mesh: ArrayMesh, shade: Callable) -> void:
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	for i in vertices.size():
		colors[i] = shade.call(vertices[i], normals[i] if i < normals.size() else Vector3.UP)
	arrays[Mesh.ARRAY_COLOR] = colors
	var painted := ArrayMesh.new()
	painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var part := MeshInstance3D.new()
	part.mesh = painted
	part.material_override = view.vertex_material()
	parent.add_child(part)


func _add_mesh(parent: Node3D, mesh: Mesh, color: Color) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = view.material(color)
	parent.add_child(part)


func _add_surface(parent: Node3D, surface: SurfaceTool, color: Color, painted: bool) -> void:
	surface.generate_normals()
	var mesh: ArrayMesh = surface.commit()
	if painted:
		_paint_surface_from_vertex_colors(parent, mesh)
	else:
		_add_mesh(parent, mesh, color)


## A SurfaceTool mesh that already carries per-vertex colours (the hair shell).
func _paint_surface_from_vertex_colors(parent: Node3D, mesh: ArrayMesh) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = view.vertex_material()
	parent.add_child(part)
