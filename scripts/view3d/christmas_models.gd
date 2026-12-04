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
const TIERS := [[0.12, 0.42, 0.36], [0.34, 0.66, 0.27], [0.56, 0.92, 0.19]]  # base, apex, radius (fractions of the height)

static var _materials := {}
static var _evening := false
static var _gift: ArrayMesh


## Solid colour; double-sided, so the small hand-built faces need no winding care.
static func solid(color: Color) -> StandardMaterial3D:
	var key := "solid:" + color.to_html()
	if not _materials.has(key):
		var made := StandardMaterial3D.new()
		made.albedo_color = color
		made.roughness = 0.75
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[key] = made
	return _materials[key]


## Warm light: bright in the evening, plain by day (one shared material per colour).
static func light(color: Color) -> StandardMaterial3D:
	var key := "light:" + color.to_html()
	if not _materials.has(key):
		var made := StandardMaterial3D.new()
		made.albedo_color = color
		made.roughness = 0.5
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		made.emission_enabled = true
		made.emission = color
		made.emission_energy_multiplier = 1.6 if _evening else 0.0
		_materials[key] = made
	return _materials[key]


## Switches every warm light at once; the lights of all decorations share the materials.
static func set_evening(evening: bool) -> void:
	if evening == _evening: return
	_evening = evening
	for key in _materials:
		if key.begins_with("light:"): _materials[key].emission_energy_multiplier = 1.6 if evening else 0.0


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
	for i in 4:
		var a0 := bottom + Vector3(cos(TAU * i / 4.0), 0, sin(TAU * i / 4.0)) * radius
		var a1 := bottom + Vector3(cos(TAU * (i + 1) / 4.0), 0, sin(TAU * (i + 1) / 4.0)) * radius
		var b0 := a0 + top - bottom
		var b1 := a1 + top - bottom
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
	for face in [[px, py, pz], [px, pz, ny], [px, ny, nz], [px, nz, py], [nx, pz, py], [nx, ny, pz], [nx, nz, ny], [nx, py, nz]]:
		_tri(st, face[0], face[1], face[2])


static func _star(st: SurfaceTool, centre: Vector3, outer: float, inner: float) -> void:
	# A flat ten-point star in the plane of the tree's axis, facing +z.
	var points: Array[Vector3] = []
	for i in 10:
		var radius := outer if i % 2 == 0 else inner
		var angle := -PI * 0.5 + i * TAU / 10.0
		points.append(centre + Vector3(cos(angle) * radius, sin(angle) * radius, 0))
	for i in 10: _tri(st, centre, points[i], points[(i + 1) % 10])


## A decorated spruce on `base` (local origin), `height` metres tall. Its baubles are spread
## evenly round it and turned a little by `seed`; its star and baubles are the lit surface.
static func spruce(height: float, seed: int) -> ArrayMesh:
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
		mesh.surface_set_material(mesh.get_surface_count() - 1, light(BAUBLE_COLORS[colour] if colour < BAUBLE_COLORS.size() else GOLD))
	return mesh


## A warm string from `a` to `b`, sagging by `sag`, with `bulbs` little lamps. Its cord is
## surface 0 and the bulbs follow in colour groups, so it joins an existing mesh when given.
static func garland(a: Vector3, b: Vector3, sag: float, bulbs: int, into: ArrayMesh = null) -> ArrayMesh:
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
		mesh.surface_set_material(mesh.get_surface_count() - 1, light(BULB_COLORS[colour_index]))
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
		_quad(band, Vector3(side * 0.217, 0.01, -0.02), Vector3(side * 0.217, 0.01, 0.02), Vector3(side * 0.217, 0.414, 0.02), Vector3(side * 0.217, 0.414, -0.02))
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
