extends RefCounted
## One opaque low-poly canopy for a distant grove (HLOD v2): the inner trees become a
## few separate little trees — broadleaf rounded and conifer pointed — all in one mesh,
## while the outer perimeter trees keep their own models. Each shape is built once as a
## unit template (a handful of variants with their own wobble) and placed with one native
## transform per tree, so a grove costs little CPU. Winding: the engine's front face is
## clockwise seen from outside; the vertex normals point away from the tree's own centre.

const BROAD_SIDES := 6
const BROAD_VARIANTS := 6
const CONIFER_VARIANTS := 4
## Conifer tiers as [start, end, width] in units of height and of the full radius.
const CONIFER_TIERS := [[0.15, 0.55, 1.0], [0.38, 0.78, 0.74], [0.62, 1.0, 0.5]]
static var _broad_templates: Array = []
static var _conifer_templates: Array = []


## `trees`: Array of {pos: Vector2, top: float, crown: float, radius: float,
## color: Color, conifer: bool}; `crown` is the height of a broadleaf crown, `top` the
## height of the tree's highest point. Returns null when there is nothing to draw.
static func build_trees(trees: Array, winter: bool) -> ArrayMesh:
	if trees.is_empty(): return null
	if _broad_templates.is_empty():
		for v in BROAD_VARIANTS: _broad_templates.append(_broadleaf_template(v))
		for v in CONIFER_VARIANTS: _conifer_templates.append(_conifer_template(v))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for tree in trees:
		var at: Vector2 = tree.pos
		var key := hash(Vector2i(roundi(at.x * 100.0), roundi(at.y * 100.0)))
		var turn := _fraction(key) * TAU
		var conifer: bool = tree.conifer
		var template: Dictionary = _conifer_templates[posmod(key, CONIFER_VARIANTS)] if conifer else _broad_templates[posmod(key, BROAD_VARIANTS)]
		var radius: float = tree.radius * (0.94 + _fraction(key * 7) * 0.12)
		var height: float = tree.top if conifer else tree.crown
		var floor_y: float = 0.0 if conifer else tree.top - tree.crown
		var rotation := Basis(Vector3.UP, turn)
		var placed := Transform3D(rotation * Basis.from_scale(Vector3(radius, height, radius)), Vector3(at.x, floor_y, at.y))
		var base := vertices.size()
		vertices.append_array(placed * template.vertices)
		normals.append_array(Transform3D(rotation, Vector3.ZERO) * template.normals)
		var colour: Color = tree.color
		var shades: PackedFloat32Array = template.shades
		var snow: PackedFloat32Array = template.snow
		for i in shades.size():
			var c := Color(colour.r * shades[i], colour.g * shades[i], colour.b * shades[i])
			if winter and snow[i] > 0.0: c = c.lerp(Color(0.93, 0.95, 0.96), snow[i])
			colors.append(c)
		for index in template.indices: indices.append(base + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Unit crown: height 0..1, radius about 1, a narrow foot, a wide middle, a small top,
## and an apex. Smooth normals follow the direction from the crown's heart.
static func _broadleaf_template(variant: int) -> Dictionary:
	var rings := [[0.0, 0.62], [0.46, 1.0], [0.84, 0.66]]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var shades := PackedFloat32Array()
	var snow := PackedFloat32Array()
	var indices := PackedInt32Array()
	var heart := Vector3(0, 0.5, 0)
	for r in rings.size():
		for k in BROAD_SIDES:
			var angle := TAU * float(k) / BROAD_SIDES + (0.22 if r == 1 else 0.0) + (_fraction(variant * 53 + r * 11 + k) - 0.5) * 0.35
			var wobble := 0.86 + _fraction(variant * 97 + r * 17 + k * 5) * 0.3
			var point := Vector3(cos(angle) * rings[r][1] * wobble, rings[r][0] + (_fraction(variant * 31 + r * 3 + k) - 0.5) * 0.06, sin(angle) * rings[r][1] * wobble)
			vertices.append(point)
			normals.append(_unit_normal(point, heart))
			shades.append([0.8, 0.92, 1.0][r])
			snow.append([0.0, 0.0, 0.55][r])
	var apex := vertices.size()
	vertices.append(Vector3((_fraction(variant * 13) - 0.5) * 0.25, 1.0, (_fraction(variant * 19) - 0.5) * 0.25))
	normals.append(Vector3.UP)
	shades.append(1.04)
	snow.append(0.9)
	var centre := vertices.size()
	vertices.append(Vector3(0, -0.02, 0))
	normals.append(Vector3.DOWN)
	shades.append(0.7)
	snow.append(0.0)
	for r in rings.size() - 1:
		for k in BROAD_SIDES:
			var n := (k + 1) % BROAD_SIDES
			var low := r * BROAD_SIDES
			var high := (r + 1) * BROAD_SIDES
			indices.append_array([low + k, low + n, high + k, high + k, low + n, high + n])
	var last := (rings.size() - 1) * BROAD_SIDES
	for k in BROAD_SIDES: indices.append_array([last + k, last + (k + 1) % BROAD_SIDES, apex])
	for k in BROAD_SIDES: indices.append_array([(k + 1) % BROAD_SIDES, k, centre])
	return {"vertices": vertices, "normals": normals, "shades": shades, "snow": snow, "indices": indices}


## Unit conifer: height 0..1, base radius 1. Three pointed tiers like the real tree's three
## cones, open below (nothing sees the underside from a distance).
static func _conifer_template(variant: int) -> Dictionary:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var shades := PackedFloat32Array()
	var snow := PackedFloat32Array()
	var indices := PackedInt32Array()
	for t in CONIFER_TIERS.size():
		var tier: Array = CONIFER_TIERS[t]
		var start := vertices.size()
		for k in BROAD_SIDES:
			var angle := TAU * float(k) / BROAD_SIDES + t * 0.4 + (_fraction(variant * 41 + t * 7 + k) - 0.5) * 0.3
			var reach: float = tier[2] * (0.88 + _fraction(variant * 71 + t * 13 + k * 3) * 0.24)
			vertices.append(Vector3(cos(angle) * reach, tier[0], sin(angle) * reach))
			normals.append(Vector3(cos(angle), 0.62, sin(angle)).normalized())
			shades.append(0.84 + 0.04 * t)
			snow.append(0.0)
		var peak := vertices.size()
		vertices.append(Vector3((_fraction(variant * 5 + t) - 0.5) * 0.08, tier[1], (_fraction(variant * 9 + t) - 0.5) * 0.08))
		normals.append(Vector3.UP)
		shades.append(1.0 + 0.03 * t)
		snow.append(0.0)
		for k in BROAD_SIDES: indices.append_array([start + k, start + (k + 1) % BROAD_SIDES, peak])
	return {"vertices": vertices, "normals": normals, "shades": shades, "snow": snow, "indices": indices}


## Direction from `heart` squeezed by the unit crown's proportions, with a little lift.
static func _unit_normal(point: Vector3, heart: Vector3) -> Vector3:
	var offset := point - heart
	var normal := Vector3(offset.x, offset.y * 1.6, offset.z)
	normal.y += 0.25
	return normal.normalized()


static func _fraction(seed: int) -> float:
	return float(posmod(seed * 1103515245 + 12345, 1048576)) / 1048576.0
