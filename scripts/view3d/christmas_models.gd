extends RefCounted
## Vánoční dekorace ve 3D: jehličnan, světelný řetěz, věneček a dárková mašle.
## Každý objekt je jedna sdílená síť s povrchy pro tělo a pro světla. Světla dostanou záři
## přes sdílené materiály (`set_evening`), takže se nic nepřestavuje při přechodu den–večer.
## Stavby drží sítě jako nesloučené uzly s metou `distance_detail`, aby se drobnosti skryly dál.

const SIDES := 8
const BULB_COLORS := [Color("f6c35b"), Color("e8664f"), Color("fff0b3")]
const TREE_COLOR := Color("2f6b4a")
const TRUNK_COLOR := Color("7a5a3f")
const BAUBLE_COLORS := [Color("d9534f"), Color("f2c14e"), Color("5b9bd5"), Color("f6f0e6"), Color("e07a5f")]
const RIBBON_COLOR := Color("c94a3e")
const GOLD := Color("f2c14e")
## The snowman is about 18 % smaller than its first model so it stays under the cottage door's height.
const SNOWMAN_SCALE := 0.82
const SNOWMAN_BASE_RADIUS := 0.2 * SNOWMAN_SCALE
const SNOWMAN_HEIGHT := 0.95 * SNOWMAN_SCALE
const TIERS := [[0.12, 0.42, 0.36], [0.34, 0.66, 0.27], [0.56, 0.92, 0.19]]  # base, apex, radius (fractions of the height)
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")

static var _materials := {}
static var _gift: ArrayMesh


## Solid colour; double-sided, so the small hand-built faces need no winding care.
static func solid(color: Color) -> StandardMaterial3D:
	var key := "solid:" + color.to_html()
	if not _materials.has(key):
		var made := StandardMaterial3D.new()
		made.albedo_color = color
		made.roughness = 0.75
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		if ShadowCompatibility.detect(): ShadowCompatibility.configure_opaque(made)
		_materials[key] = made
	return _materials[key]


## Warm light: bright in the evening, plain by day (one shared material per
## colour and time of day). `night_boost` (II-D3D) deepens the same warm
## emission at night only; evening keeps the legacy 1.6 exactly.
static func light(color: Color, evening := false, night_boost := false) -> StandardMaterial3D:
	var key := "light:%s:%s" % [color.to_html(), "night" if (evening and night_boost) else ("evening" if evening else "day")]
	if not _materials.has(key):
		var made := StandardMaterial3D.new()
		made.albedo_color = color
		made.roughness = 0.5
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		made.emission_enabled = true
		made.emission = color
		made.emission_energy_multiplier = (2.0 if night_boost else 1.6) if evening else 0.0
		if ShadowCompatibility.detect(): ShadowCompatibility.configure_opaque(made)
		_materials[key] = made
	return _materials[key]


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _cone(st: SurfaceTool, base: Vector3, radius: float, height: float) -> void:
	var apex := base + Vector3.UP * height
	for i in SIDES:
		var a := base + Vector3(cos(TAU * i / SIDES), 0, sin(TAU * i / SIDES)) * radius
		var b := base + Vector3(cos(TAU * (i + 1) / SIDES), 0, sin(TAU * (i + 1) / SIDES)) * radius
		_tri(st, a, b, apex)


static func _tube(st: SurfaceTool, bottom: Vector3, top: Vector3, radius: float) -> void:
	var flip := top.y < bottom.y
	for i in 4:
		var a0 := bottom + Vector3(cos(TAU * i / 4.0), 0, sin(TAU * i / 4.0)) * radius
		var a1 := bottom + Vector3(cos(TAU * (i + 1) / 4.0), 0, sin(TAU * (i + 1) / 4.0)) * radius
		var b0 := a0 + top - bottom
		var b1 := a1 + top - bottom
		if flip:
			_tri(st, a0, b1, a1)
			_tri(st, a0, b0, b1)
		else:
			_tri(st, a0, a1, b1)
			_tri(st, a0, b1, b0)


## A small octahedron: a bauble or a bulb.
static func _octa(st: SurfaceTool, centre: Vector3, radius: float) -> void:
	var px := centre + Vector3.RIGHT * radius
	var nx := centre - Vector3.RIGHT * radius
	var py := centre + Vector3.UP * radius
	var ny := centre - Vector3.UP * radius
	var pz := centre + Vector3.BACK * radius
	var nz := centre - Vector3.BACK * radius
	for face in [[px, pz, py], [px, ny, pz], [px, nz, ny], [px, py, nz], [nx, py, pz], [nx, pz, ny], [nx, ny, nz], [nx, nz, py]]:
		_tri(st, face[0], face[1], face[2])


static func _star(st: SurfaceTool, centre: Vector3, outer: float, inner: float) -> void:
	# A flat ten-point star in the plane of the tree's axis, facing +z.
	var points: Array[Vector3] = []
	for i in 10:
		var radius := outer if i % 2 == 0 else inner
		var angle := -PI * 0.5 + i * TAU / 10.0
		points.append(centre + Vector3(cos(angle) * radius, sin(angle) * radius, 0))
	for i in 10: _tri(st, centre, points[(i + 1) % 10], points[i])


## A decorated spruce on `base` (local origin), `height` metres tall. Its baubles are spread
## evenly round it and turned a little by `seed`; its star and baubles are the lit surface.
static func spruce(height: float, seed: int, evening := false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var foliage := SurfaceTool.new()
	foliage.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in TIERS: _cone(foliage, Vector3(0, tier[0] * height, 0), tier[2] * height, (tier[1] - tier[0]) * height)
	foliage.generate_normals()
	foliage.commit(mesh)
	mesh.surface_set_material(0, solid(TREE_COLOR))
	var trunk := SurfaceTool.new()
	trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(trunk, Vector3.ZERO, Vector3(0, 0.14 * height, 0), 0.035 * height)
	trunk.generate_normals()
	trunk.commit(mesh)
	mesh.surface_set_material(1, solid(TRUNK_COLOR))
	# One surface per colour of baubles; the star is gold. All of them glow in the evening.
	var groups: Array = []
	for colour in BAUBLE_COLORS.size() + 1:
		var group := SurfaceTool.new()
		group.begin(Mesh.PRIMITIVE_TRIANGLES)
		groups.append(group)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	# Twelve baubles, four per tier. Each one takes its own step of the whole turn (the tiers
	# interleave), so the baubles spread evenly round the tree and some always face the viewer;
	# `seed` only turns each one a little.
	for i in 12:
		var tier: Array = TIERS[i % 3]
		var fraction := 0.25 + 0.6 * rng.randf()
		var y: float = lerpf(tier[0], tier[1], fraction) * height
		# The cone's surface radius at this height; a 1.02 share puts the bauble just outside it.
		var radius: float = tier[2] * height * (1.0 - fraction) * 1.02
		var angle := TAU * (float(i / 3) + (i % 3) / 3.0) / 4.0 + rng.randf_range(-0.25, 0.25)
		_octa(groups[i % BAUBLE_COLORS.size()], Vector3(cos(angle) * radius, y, sin(angle) * radius), 0.045 * height)
	_star(groups[BAUBLE_COLORS.size()], Vector3(0, 0.98 * height, 0), 0.062 * height, 0.026 * height)
	for colour in groups.size():
		var group: SurfaceTool = groups[colour]
		group.generate_normals()
		group.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, light(BAUBLE_COLORS[colour] if colour < BAUBLE_COLORS.size() else GOLD, evening))
	return mesh


## A warm string from `a` to `b`, sagging by `sag`, with `bulbs` little lamps. Its cord is
## surface 0 and the bulbs follow in colour groups, so it joins an existing mesh when given.
static func garland(a: Vector3, b: Vector3, sag: float, bulbs: int, into: ArrayMesh = null, evening := false) -> ArrayMesh:
	var mesh := into if into != null else ArrayMesh.new()
	var path: Array[Vector3] = []
	for i in 17:
		var t := i / 16.0
		path.append(a.lerp(b, t) + Vector3(0, -sag * 4.0 * t * (1.0 - t), 0))
	var cord := SurfaceTool.new()
	cord.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var side := Vector3.UP * 0.006
		_tri(cord, path[i] - side, path[i + 1] - side, path[i + 1] + side)
		_tri(cord, path[i] - side, path[i + 1] + side, path[i] + side)
	cord.generate_normals()
	cord.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, solid(Color("3c4a40")))
	for colour_index in BULB_COLORS.size():
		var lamps := SurfaceTool.new()
		lamps.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in bulbs:
			if i % BULB_COLORS.size() != colour_index: continue
			var t := (i + 0.5) / bulbs
			var at := path[int(round(t * 16.0))]
			_octa(lamps, at + Vector3(0, -0.012, 0), 0.02)
		lamps.generate_normals()
		lamps.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, light(BULB_COLORS[colour_index], evening))
	return mesh


## A small wreath in the plane facing +z, centred on `centre`: a green ring and three berries.
static func wreath(centre: Vector3, radius: float, into: ArrayMesh = null) -> ArrayMesh:
	var mesh := into if into != null else ArrayMesh.new()
	var ring := SurfaceTool.new()
	ring.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var at := centre + Vector3(cos(TAU * i / 12.0), sin(TAU * i / 12.0), 0) * radius
		_octa(ring, at, radius * 0.3)
	ring.generate_normals()
	ring.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, solid(Color("3f7d4f")))
	var berries := SurfaceTool.new()
	berries.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3: _octa(berries, centre + Vector3(cos(0.6 + i * 0.7), sin(0.6 + i * 0.7), 0) * radius * 0.6, radius * 0.2)
	berries.generate_normals()
	berries.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, solid(RIBBON_COLOR))
	return mesh


## Shared ribbon and bow for a crate of `size`: a band each way over the lid and two loops.
static func gift() -> ArrayMesh:
	if _gift != null: return _gift
	# Crate local space (see actors.gd): a 0.43 × 0.4 × 0.4 box standing on y = 0.01, its lid at y = 0.41.
	var mesh := ArrayMesh.new()
	var band := SurfaceTool.new()
	band.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(band, Vector3(-0.216, 0.414, -0.02), Vector3(0.216, 0.414, -0.02), Vector3(0.216, 0.414, 0.02), Vector3(-0.216, 0.414, 0.02))
	_quad(band, Vector3(-0.02, 0.414, -0.203), Vector3(0.02, 0.414, -0.203), Vector3(0.02, 0.414, 0.203), Vector3(-0.02, 0.414, 0.203))
	# Vertical strips down the four sides, just outside the box, so the gift reads from every side.
	for side in [-1.0, 1.0]:
		if side > 0.0:
			_quad(band, Vector3(side * 0.217, 0.01, -0.02), Vector3(side * 0.217, 0.01, 0.02), Vector3(side * 0.217, 0.414, 0.02), Vector3(side * 0.217, 0.414, -0.02))
			_quad(band, Vector3(-0.02, 0.414, side * 0.203), Vector3(0.02, 0.414, side * 0.203), Vector3(0.02, 0.01, side * 0.203), Vector3(-0.02, 0.01, side * 0.203))
		else:
			_quad(band, Vector3(side * 0.217, 0.01, -0.02), Vector3(side * 0.217, 0.414, -0.02), Vector3(side * 0.217, 0.414, 0.02), Vector3(side * 0.217, 0.01, 0.02))
			_quad(band, Vector3(-0.02, 0.01, side * 0.203), Vector3(0.02, 0.01, side * 0.203), Vector3(0.02, 0.414, side * 0.203), Vector3(-0.02, 0.414, side * 0.203))
	_octa(band, Vector3(0, 0.43, 0), 0.05)
	for side in [-1.0, 1.0]: _octa(band, Vector3(side * 0.07, 0.47, 0.0), 0.045)
	band.generate_normals()
	band.commit(mesh)
	# The same gold as the 2D bow, so it stands out on the red paper.
	mesh.surface_set_material(0, solid(GOLD))
	_gift = mesh
	return mesh


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(st, a, b, c)
	_tri(st, a, c, d)


## Vertex-coloured surface: every snowman part keeps its own colour in one mesh.
static func painted() -> StandardMaterial3D:
	var key := "painted"
	if not _materials.has(key):
		var made := StandardMaterial3D.new()
		made.vertex_color_use_as_albedo = true
		made.roughness = 0.85
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		if ShadowCompatibility.detect(): ShadowCompatibility.configure_opaque(made)
		_materials[key] = made
	return _materials[key]


static var _snowman: ArrayMesh
static var _puff: ArrayMesh


## A snowman on its feet (local origin), about 0.9 m tall: two snow balls and a head, a red scarf
## with a little gold bell, coal eyes, a carrot nose and a dark top hat. One shared mesh, one draw
## call; the whole body leans round its feet when it is tapped.
static func snowman() -> ArrayMesh:
	if _snowman != null: return _snowman
	var snow := Color("f4f8fb")
	# Every position and size below is scaled by SNOWMAN_SCALE about the ground point.
	var k := SNOWMAN_SCALE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ball(st, Vector3(0, 0.2, 0) * k, 0.2 * k, snow)
	_ball(st, Vector3(0, 0.5, 0) * k, 0.15 * k, snow)
	_ball(st, Vector3(0, 0.72, 0) * k, 0.11 * k, snow)
	_prism(st, Vector3(0, 0.6, 0) * k, Vector3(0, 0.64, 0) * k, 0.125 * k, RIBBON_COLOR)
	_prism(st, Vector3(0.1, 0.56, 0.06) * k, Vector3(0.1, 0.5, 0.1) * k, 0.028 * k, GOLD)
	for side in [-1.0, 1.0]: _ball(st, Vector3(side * 0.04, 0.745, 0.095) * k, 0.018 * k, Color("3b4248"))
	_spike(st, Vector3(0, 0.73, 0.105) * k, Vector3(0, 0.725, 0.19) * k, 0.02 * k, Color("e8833a"))
	_prism(st, Vector3(0, 0.82, 0) * k, Vector3(0, 0.83, 0) * k, 0.15 * k, Color("2d3440"))
	_prism(st, Vector3(0, 0.83, 0) * k, Vector3.UP * SNOWMAN_HEIGHT, 0.085 * k, Color("2d3440"))
	st.generate_normals()
	_snowman = st.commit()
	_snowman.surface_set_material(0, painted())
	return _snowman


## A soft white cloud for the chimney smoke: four overlapping low-poly balls of uneven size in one
## mesh (about 0.85 across at radius 1, scaled per puff). Its material is light and soft, not shaded hard.
const PUFF_BLOBS := [[Vector3(0, 0, 0), 0.5], [Vector3(0.34, 0.06, 0.14), 0.36], [Vector3(-0.3, 0.08, -0.12), 0.34], [Vector3(0.06, 0.24, -0.22), 0.3]]

static func puff() -> ArrayMesh:
	if _puff != null: return _puff
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blob in PUFF_BLOBS: _ball(st, blob[0], blob[1], Color.WHITE)
	st.generate_normals()
	_puff = st.commit()
	_puff.surface_set_material(0, soft_white())
	return _puff


## Light and matt: rough, with almost no specular and a faint glow so the cloud stays soft in the evening.
static func soft_white() -> StandardMaterial3D:
	var key := "soft_white"
	if not _materials.has(key):
		var made := StandardMaterial3D.new()
		made.albedo_color = Color("f4f7fb")
		made.roughness = 1.0
		made.metallic_specular = 0.0
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		made.emission_enabled = true
		made.emission = Color("ffffff")
		made.emission_energy_multiplier = 0.35
		if ShadowCompatibility.detect(): ShadowCompatibility.configure_opaque(made)
		_materials[key] = made
	return _materials[key]


## A sphere of low poly (8 sides, 4 rings) in one colour.
static func _ball(st: SurfaceTool, centre: Vector3, radius: float, color: Color) -> void:
	for r in 4:
		var theta0 := PI * r / 4.0
		var theta1 := PI * (r + 1) / 4.0
		for i in SIDES:
			var phi0 := TAU * i / SIDES
			var phi1 := TAU * (i + 1) / SIDES
			var a := centre + _on_sphere(radius, theta0, phi0)
			var b := centre + _on_sphere(radius, theta1, phi0)
			var c := centre + _on_sphere(radius, theta1, phi1)
			var d := centre + _on_sphere(radius, theta0, phi1)
			for v in [a, b, c, a, c, d]:
				st.set_color(color)
				st.add_vertex(v)


static func _on_sphere(radius: float, theta: float, phi: float) -> Vector3:
	return Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi)) * radius


## A short closed prism (a ring of SIDES sides with a flat top and bottom) in one colour.
## Wound outward for an upward prism; a downward or slanted axis (the snowman bell)
## flips every face, so reverse all triangles when the signed volume is negative.
static func _prism(st: SurfaceTool, bottom: Vector3, top: Vector3, radius: float, color: Color) -> void:
	var tris: Array = []
	for i in SIDES:
		var a0 := bottom + Vector3(cos(TAU * i / SIDES), 0, sin(TAU * i / SIDES)) * radius
		var a1 := bottom + Vector3(cos(TAU * (i + 1) / SIDES), 0, sin(TAU * (i + 1) / SIDES)) * radius
		var b0 := a0 + top - bottom
		var b1 := a1 + top - bottom
		tris.append([a0, a1, b1])
		tris.append([a0, b1, b0])
		tris.append([bottom, a1, a0])
		tris.append([top, b0, b1])
	var volume := 0.0
	for tri in tris:
		volume += tri[0].dot(tri[2].cross(tri[1]))
	var flip := volume < 0.0
	for tri in tris:
		var order: Array = [tri[0], tri[2], tri[1]] if flip else tri
		for v in order:
			st.set_color(color)
			st.add_vertex(v)


## A small pointed cone (the carrot nose): a base ring of SIDES sides to one tip.
static func _spike(st: SurfaceTool, base: Vector3, tip: Vector3, radius: float, color: Color) -> void:
	for i in SIDES:
		var a := base + Vector3(cos(TAU * i / SIDES), 0, sin(TAU * i / SIDES)) * radius
		var b := base + Vector3(cos(TAU * (i + 1) / SIDES), 0, sin(TAU * (i + 1) / SIDES)) * radius
		for v in [a, b, tip]:
			st.set_color(color)
			st.add_vertex(v)
