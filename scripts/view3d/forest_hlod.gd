extends RefCounted
## One opaque low-poly canopy for a distant grove: its trees are grouped into small
## clumps and each clump becomes an irregular rounded crown. All clumps of a grove are
## one mesh, so a far view draws one surface per grove instead of every overlapping
## tree crown and conifer cone.
##
## Clumps follow where trees actually stand, so the forest perimeter and the gaps
## between groves stay. Height, radius and colour vary per clump and per vertex, and
## each grove gets one of three height/colour variants; nothing repeats on a grid.

## Cluster size in world units. Small enough to keep the outline and holes, large enough
## that several overlapping trees share one crown.
const CLUSTER := 2.6
const SIDES := 7
const HEIGHT_VARIANTS := [0.94, 1.0, 1.07]
const COLOUR_VARIANTS := [Color(1.0, 1.0, 1.0), Color(0.97, 1.02, 0.96), Color(1.03, 0.99, 0.95)]


## `trees` is an Array of {pos: Vector2, top: float, radius: float, color: Color}.
## Returns null when there is nothing to draw.
static func build(trees: Array, variant: int, winter: bool) -> ArrayMesh:
	if trees.is_empty(): return null
	var clumps := {}
	for tree in trees:
		var at: Vector2 = tree.pos
		var key := Vector2i(floori(at.x / CLUSTER), floori(at.y / CLUSTER))
		if not clumps.has(key): clumps[key] = []
		clumps[key].append(tree)
	var height_scale: float = HEIGHT_VARIANTS[posmod(variant, HEIGHT_VARIANTS.size())]
	var colour_tint: Color = COLOUR_VARIANTS[posmod(variant, COLOUR_VARIANTS.size())]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for key in clumps:
		var group: Array = clumps[key]
		var centre := Vector2.ZERO
		var top := 0.0
		var colour := Color(0, 0, 0)
		for tree in group:
			centre += tree.pos
			top = maxf(top, float(tree.top))
			colour += tree.color
		centre /= group.size()
		colour /= group.size()
		var radius := 0.55
		for tree in group:
			radius = maxf(radius, centre.distance_to(tree.pos) + float(tree.radius) * 0.9)
		radius = clampf(radius, 0.7, CLUSTER * 0.82)
		var salt := posmod(hash(key) + variant * 977, 1009)
		var reach := 0.92 + _fraction(salt) * 0.16
		top *= height_scale * reach
		# Keep one tree's own hue, so spring blossom and autumn leaves still vary
		# between clumps instead of averaging into one dull green.
		colour = colour.lerp(group[posmod(salt, group.size())].color, 0.7)
		var shift := (_fraction(salt * 3) - 0.5) * 0.03
		colour = Color.from_hsv(wrapf(colour.h + shift, 0, 1), clampf(colour.s * (0.96 + _fraction(salt * 5) * 0.18), 0, 1), clampf(colour.v * (0.95 + _fraction(salt * 7) * 0.12), 0, 1))
		if winter: colour = colour.lerp(Color.WHITE, 0.2)
		colour = Color(
			clampf(colour.r * colour_tint.r, 0, 1),
			clampf(colour.g * colour_tint.g, 0, 1),
			clampf(colour.b * colour_tint.b, 0, 1))
		_crown(st, centre, top, radius, colour, salt, winter)
	return st.commit()


## A closed, rounded clump: a narrow dark foot at the ground, two wider rings and a
## jagged top. The sides and the top carry their own normals, so the light gives the
## surface its shape instead of a flat dark block.
static func _crown(st: SurfaceTool, centre: Vector2, top: float, radius: float, colour: Color, salt: int, winter: bool) -> void:
	var rings := [[0.04, 0.58], [0.32, 0.92], [0.72, 1.0], [0.94, 0.52]]
	var bottom := colour.darkened(0.45 if not winter else 0.28)
	var middle := colour
	var high := colour.lightened(0.08 if not winter else 0.12)
	if winter:
		bottom = colour.darkened(0.25)
		middle = colour.lerp(Color.WHITE, 0.25)
		high = colour.lerp(Color.WHITE, 0.85)
	var ring_points: Array = []
	for r in rings.size():
		var y: float = top * rings[r][0]
		var ring_radius: float = radius * rings[r][1]
		var points: Array = []
		for k in SIDES:
			var angle: float = TAU * float(k) / SIDES + (0.17 if r % 2 == 1 else 0.0) + (salt % 17) * 0.001
			var wobble := 0.9 + _fraction(salt * 31 + r * 7 + k) * 0.22
			points.append(Vector3(centre.x + cos(angle) * ring_radius * wobble, y, centre.y + sin(angle) * ring_radius * wobble))
		ring_points.append(points)
	# The engine's front face winds clockwise seen from outside. Every vertex carries the
	# direction away from the crown's own centre (local, whatever the clump's position),
	# so the light shapes the crown like a rounded body.
	var heart := Vector3(centre.x, top * 0.5, centre.y)
	for r in rings.size() - 1:
		var low: Array = ring_points[r]
		var high_ring: Array = ring_points[r + 1]
		var low_colour := bottom.lerp(middle, float(r) / 2.5)
		var high_colour := middle.lerp(high, float(r) / 2.0)
		for k in SIDES:
			var n := (k + 1) % SIDES
			var base: Vector3 = low[k]
			var next: Vector3 = low[n]
			var up: Vector3 = high_ring[k]
			var up_next: Vector3 = high_ring[n]
			_vertex(st, base, _round_normal(base, heart, top, radius), low_colour)
			_vertex(st, next, _round_normal(next, heart, top, radius), low_colour)
			_vertex(st, up, _round_normal(up, heart, top, radius), high_colour)
			_vertex(st, up, _round_normal(up, heart, top, radius), high_colour)
			_vertex(st, next, _round_normal(next, heart, top, radius), low_colour)
			_vertex(st, up_next, _round_normal(up_next, heart, top, radius), high_colour)
	# A small jagged cap, slightly above the top ring.
	var apex := Vector3(centre.x + (_fraction(salt * 13) - 0.5) * radius * 0.3, top, centre.y + (_fraction(salt * 19) - 0.5) * radius * 0.3)
	var last: Array = ring_points[-1]
	for k in SIDES:
		var n := (k + 1) % SIDES
		_vertex(st, last[k], _round_normal(last[k], heart, top, radius), high)
		_vertex(st, last[n], _round_normal(last[n], heart, top, radius), high)
		_vertex(st, apex, Vector3.UP, high)


## Outward direction from the crown's own centre: the offset of the point from `heart`,
## squeezed by the crown's proportions, with a small lift so the light stays soft.
static func _round_normal(point: Vector3, heart: Vector3, top: float, radius: float) -> Vector3:
	var offset := point - heart
	var normal := Vector3(offset.x / maxf(radius, 0.0001), offset.y / maxf(top * 0.55, 0.0001) * 0.8, offset.z / maxf(radius, 0.0001))
	normal.y += 0.25
	if normal.length_squared() < 0.000001: return Vector3.UP
	return normal.normalized()


# --- Small low-poly trees (style 1) -------------------------------------------------
# The inner trees of a far grove become a few separate little trees, broadleaf rounded
# and conifer pointed, all in one mesh. Each shape is built once as a unit template (a
# handful of variants with their own wobble) and placed with one native transform per
# tree, so a grove costs little CPU. Winding: the engine's front face is clockwise seen
# from outside; the vertex normals point away from the tree's own centre.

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


static func _vertex(st: SurfaceTool, point: Vector3, normal: Vector3, colour: Color) -> void:
	st.set_normal(normal)
	st.set_color(colour)
	st.add_vertex(point)
