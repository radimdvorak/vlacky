extends RefCounted
## Procedural gallery models. Local +X is the bow or the seaward end of a pier.
const Flags := preload("res://scripts/station_flags.gd")
## Two seats on the stern bench, side by side across the beam. The bench top is at
## y 0.18; the figure's feet sink into the bench, so its body rests on the seat and
## it faces the bow (+X). Index 0 is the port side, as in Boat.SEAT_LOCALS.
const PASSENGER_SEATS := [Vector3(-0.43, 0.085, -0.135), Vector3(-0.43, 0.085, 0.135)]
const LENGTH := 1.58

# Port and starboard outlines use identical extrema at each LOD.
const OUTLINE := [
	Vector2(-0.73, -0.23), Vector2(-0.60, -0.32), Vector2(-0.28, -0.36),
	Vector2(0.10, -0.35), Vector2(0.36, -0.30), Vector2(0.61, -0.19),
	Vector2(0.78, -0.066), Vector2(0.85, 0), Vector2(0.78, 0.066),
	Vector2(0.61, 0.19), Vector2(0.36, 0.30), Vector2(0.10, 0.35),
	Vector2(-0.28, 0.36), Vector2(-0.60, 0.32), Vector2(-0.73, 0.23)
]
const HULL_POINTS := [
	[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14],
	[0, 2, 4, 6, 7, 8, 10, 12, 14],
	[0, 2, 4, 7, 10, 12, 14]
]
const WOOD := Color("886044")
const EDGE := Color("cda371")
const DECK := Color("bc8d5e")
const SNOW := Color("ebf1ed")
# Albedo of the deep layer in Scenery._water(). The wake receives the same light.
const WAKE_WATER := Color("5f9fb2")
const WAKE_FOAM := Color("c7e3e0")
var _models: Dictionary = {}
## Conservative 2D hull of every cached wake variant, in world units.
var _wake_hulls: Dictionary = {}
var _surface: SurfaceTool
var _material := StandardMaterial3D.new()
var _boards_material: StandardMaterial3D
var _wake_material := StandardMaterial3D.new()
var _paint_boards := false
var _wake_radius := 0.0


func _init() -> void:
	for material in [_material, _wake_material]:
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.95
		material.metallic_specular = 0.0
	_wake_material.roughness = 0.32
	_wake_material.metallic_specular = 0.6
	_boards_material = _material.duplicate()
	_boards_material.albedo_texture = _board_texture()
	_boards_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## The mast foot stands on the deck at this height; the rig folds about it.
const MAST_FOOT_Y := 0.13
## The rig's height factor when the mast is folded down under a low deck: the mast top
## then stays about 0.19 above the water (its top stays under the hull bow, StreamNetwork.BOAT_TOP).
const LOW_SCALE := 0.08


## The hull with its bench: it never folds.
func boat(lod: int, variant: int, winter := false) -> ArrayMesh:
	var key := ["boat", lod, variant, winter]
	if _models.has(key): return _models[key]
	_begin()
	_hull(lod, winter)
	_box(Vector3(-0.43, 0.153, 0), Vector3(0.19, 0.054, 0.51), EDGE if not winter else SNOW)
	if lod == 0:
		_box(Vector3(-0.54, 0.122, 0), Vector3(0.043, 0.032, 0.20), EDGE if not winter else SNOW)
		_box(Vector3(0.62, 0.206, 0), Vector3(0.13, 0.034, 0.09), EDGE if not winter else SNOW)
	return _finish(key, _boards_material if lod == 0 else _material)


## The mast and sail, one mesh that folds about the mast foot under low decks.
func rig(lod: int, variant: int) -> ArrayMesh:
	var key := ["rig", lod, variant]
	if _models.has(key): return _models[key]
	_begin()
	_mast(Vector3(0.15, MAST_FOOT_Y, 0), 0.76, 0.022 if lod < 2 else 0.027, 8 if lod == 0 else 4)
	_sail(lod, variant)
	return _finish(key, _material)


func plain_boat_material() -> StandardMaterial3D:
	return _material


func _board_texture() -> ImageTexture:
	var paint := Image.create(128, 64, false, Image.FORMAT_RGB8)
	paint.fill(Color.WHITE)
	for x in paint.get_width():
		var grain := sin(float(x) * 0.073) * 0.45 + sin(float(x) * 0.16) * 0.28
		for row in [15, 28]:
			var y := float(row) + grain
			for pixel in range(row - 1, row + 2):
				var shade := 1.0 - 0.24 * maxf(0.0, 1.0 - absf(pixel - y) / 1.3)
				paint.set_pixel(x, pixel, Color(shade, shade, shade))
	paint.generate_mipmaps()
	return ImageTexture.create_from_image(paint)


func pier(flag: int, winter := false) -> ArrayMesh:
	var key := ["pier", flag, winter]
	if _models.has(key): return _models[key]
	_begin()
	# Nine planks share one deck and one material. Dark lines are gaps, not overlays.
	_box(Vector3(0.10, 0.100, 0), Vector3(2.28, 0.10, 0.89), WOOD)
	for plank in 9:
		var x := -1.00 + plank * 0.26
		var paint := DECK.lightened([0.03, 0.10, 0.06][plank % 3])
		if winter: paint = SNOW.lerp(paint, 0.26 if plank % 3 == 0 else 0.11)
		_box(Vector3(x, 0.155, 0), Vector3(0.248, 0.087, 1.04 - (plank % 3) * 0.012), paint)
	for x in [-0.74, 0.87]:
		for z in [-0.44, 0.44]:
			_box(Vector3(x, 0.055, z), Vector3(0.115, 0.46, 0.115), WOOD)
			_box(Vector3(x, 0.294, z), Vector3(0.138, 0.028, 0.138), SNOW if winter else EDGE)
	_box(Vector3(0.86, 0.56, 0.44), Vector3(0.045, 0.53, 0.045), WOOD)
	var flag_color := Flags.color(flag)
	var a := Vector3(0.86, 0.79, 0.44)
	var b := Vector3(0.87, 0.62, 0.44)
	var tip := Vector3(1.17, 0.707, 0.49)
	var fold := Vector3(0.995, 0.70, 0.47)
	_fabric(PackedVector3Array([a, tip, b]), fold, [flag_color.lightened(0.08), flag_color, flag_color.darkened(0.08)])
	return _finish(key, _material)


## A small pennant on the mast top in the colour of the pier the boat sails for.
## One cached mesh per colour, so the boat switches flags without rebuilding.
func service_flag(flag: int) -> ArrayMesh:
	var index := posmod(flag, Flags.COLORS.size())
	var key := ["service", index]
	if _models.has(key): return _models[key]
	_begin()
	var top := Vector3(0.15, 0.89, 0.0)
	var a := top + Vector3(0.0, 0.025, 0.0)
	var b := top + Vector3(0.0, -0.11, 0.0)
	var tip := top + Vector3(-0.2, -0.045, 0.0)
	var paint := Flags.color(index)
	_fabric(PackedVector3Array([a, tip, b]), (a + tip + b) / 3.0, [paint, paint, paint])
	return _finish(key, _material)


func wake(phase: int, turn_radius := 0.0) -> ArrayMesh:
	var key := ["wake", phase, turn_radius]
	if _models.has(key): return _models[key]
	_wake_radius = turn_radius
	_begin()
	# Endpoints and sides blend into the water in vertex colour, with an opaque core.
	_ripple([Vector2(-0.72, 0.14), Vector2(-0.89, 0.21), Vector2(-1.16, 0.32),
		Vector2(-1.47, 0.38), Vector2(-1.72, 0.47), Vector2(-1.92, 0.49)],
		[0.012, 0.047, 0.068, 0.060, 0.042, 0.015], [0.0, 0.54, 0.42, 0.28, 0.12, 0.0])
	_ripple([Vector2(-0.77, -0.15), Vector2(-0.95, -0.20), Vector2(-1.17, -0.25),
		Vector2(-1.38, -0.36), Vector2(-1.61, -0.43), Vector2(-1.81, -0.47)],
		[0.012, 0.052, 0.058, 0.072, 0.038, 0.012], [0.0, 0.49, 0.38, 0.30, 0.11, 0.0])
	var drift := float(phase) * 0.08
	_ripple([Vector2(-1.15 - drift, 0.08), Vector2(-1.38 - drift, 0.13),
		Vector2(-1.54 - drift, 0.16), Vector2(-1.73 - drift, 0.15)],
		[0.012, 0.047, 0.037, 0.009], [0.0, 0.29, 0.14, 0.0])
	_ripple([Vector2(-1.29 - drift, -0.070), Vector2(-1.55 - drift, -0.10),
		Vector2(-1.70 - drift, -0.13), Vector2(-1.93 - drift, -0.19)],
		[0.012, 0.039, 0.031, 0.010], [0.0, 0.24, 0.13, 0.0])
	var mesh := _finish(key, _wake_material)
	_wake_hulls[key] = _mesh_hull(mesh)
	return mesh


## The 2D hull of the real drawn wake variant. The boat transforms and tests
## this envelope, so no mesh is rebuilt while sailing.
func wake_hull(phase: int, turn_radius := 0.0) -> PackedVector2Array:
	var key := ["wake", phase, turn_radius]
	if not _wake_hulls.has(key): wake(phase, turn_radius)
	return _wake_hulls.get(key, PackedVector2Array())


static func _mesh_hull(mesh: ArrayMesh) -> PackedVector2Array:
	if mesh == null or mesh.get_surface_count() == 0: return PackedVector2Array()
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var points := PackedVector2Array()
	for vertex in vertices: points.append(Vector2(vertex.x, vertex.z))
	if points.size() < 3: return PackedVector2Array()
	return Geometry2D.convex_hull(points)


func instance(mesh: ArrayMesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


func _hull(lod: int, winter: bool) -> void:
	var profiles: Array[Vector3] = [Vector3(0.74, -0.076, 0.0), Vector3(0.93, 0.026, 0.02),
		Vector3(1.0, 0.155, 0.13), Vector3(0.955, 0.195, 0.13), Vector3(0.83, 0.107, 0.08)]
	if lod == 2:
		profiles = [profiles[0], profiles[2], profiles[3], profiles[4]]
	var colors := [Color("793c30"), Color("af5842"), Color("b5674e"), EDGE]
	if lod == 2:
		colors.remove_at(1)
		colors[0] = Color("a04f3d")
	var rings: Array[PackedVector3Array] = []
	for profile in profiles:
		var points := PackedVector3Array()
		for index in HULL_POINTS[lod]:
			var point: Vector2 = OUTLINE[index]
			var rise := maxf(0.0, point.x - 0.35) * profile.z + maxf(0.0, -point.x - 0.54) * profile.z * 0.4
			points.append(Vector3(point.x * profile.x, profile.y + rise, point.y * profile.x))
		rings.append(points)
	for ring in rings.size() - 1:
		# Smooth across the curve of each band while keeping the carved bevels.
		_surface.set_smooth_group(ring)
		_paint_boards = lod == 0 and ring < rings.size() - 2
		var a := rings[ring]
		var b := rings[ring + 1]
		for i in a.size():
			var j := (i + 1) % a.size()
			var direction := Vector3(a[i].x + a[j].x, 0, (a[i].z + a[j].z) * 2.0)
			if ring == rings.size() - 2: direction = Vector3.UP - direction
			var c: Color = colors[ring].lerp(SNOW, 0.74) if winter and ring == rings.size() - 2 else colors[ring]
			_quad(a[i], a[j], b[j], b[i], direction, c)
	_paint_boards = false
	_surface.set_smooth_group(-1)
	var bottom := rings.front() as PackedVector3Array
	var floor_ring := rings.back() as PackedVector3Array
	for i in bottom.size():
		var j := (i + 1) % bottom.size()
		_triangle(Vector3(0, -0.076, 0), bottom[i], bottom[j], Vector3.DOWN, Color("793c30"))
		_triangle(Vector3(0, 0.107, 0), floor_ring[i], floor_ring[j], Vector3.UP, SNOW if winter else DECK)


func _sail(lod: int, variant: int) -> void:
	var a := Vector3(0.178, 0.845, 0.0)
	var b := Vector3(0.60, 0.337, 0.0)
	var c := Vector3(0.166, 0.318, 0.0)
	var edge := PackedVector3Array([a, b, c])
	var tints: Array[Color] = [Color("fff0ca"), Color("ead6ad"), Color("fff3d4")]
	if variant == 1:
		edge = PackedVector3Array([a + Vector3(0.007, -0.035, 0), Vector3(0.298, 0.795, 0),
			Vector3(0.635, 0.376, 0), Vector3(0.43, 0.332, 0), c])
		tints = [Color("f9ebc9"), Color("ecd9b0"), Color("c88767"), Color("e0b699"), Color("fbefcf")]
	elif lod < 2:
		edge = PackedVector3Array([a, Vector3(0.47, 0.555, 0), b, Vector3(0.38, 0.301, 0), c])
		tints = [Color("fff2ce"), Color("f8e9c5"), Color("e8d4aa"), Color("f0deb6"), Color("fff3d4")]
	if variant == 1 and lod == 2:
		edge = PackedVector3Array([edge[0], edge[1], edge[2], edge[4]])
		tints = [tints[0], tints[1], tints[2], tints[4]]
	_fabric(edge, Vector3(0.31, 0.50, 0.047 if lod < 2 else 0.023), tints)


func _fabric(edge: PackedVector3Array, fold: Vector3, tints: Array[Color]) -> void:
	# Two opaque sides and a thin edge seal. Turning the camera never drops one side.
	var depth := Vector3(0, 0, 0.003)
	for i in edge.size():
		var j := (i + 1) % edge.size()
		var color := tints[i]
		_triangle(edge[i] + depth, edge[j] + depth, fold + depth, Vector3.BACK, color)
		_triangle(edge[i] - depth, edge[j] - depth, fold - depth, Vector3.FORWARD, color.darkened(0.035))
		var along: Vector3 = edge[j] - edge[i]
		var outside := along.cross(Vector3.BACK)
		if outside.dot((edge[i] + edge[j]) * 0.5 - fold) < 0: outside = -outside
		_quad(edge[i] - depth, edge[j] - depth, edge[j] + depth, edge[i] + depth, outside, color)


func _mast(base: Vector3, height: float, radius: float, sides: int) -> void:
	var top := base + Vector3.UP * height
	for i in sides:
		var a := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var b := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		_quad(base + a * radius, base + b * radius, top + b * radius, top + a * radius, a + b, WOOD)
		_triangle(top, top + a * radius, top + b * radius, Vector3.UP, EDGE)


func _ripple(path: Array[Vector2], widths: Array[float], strengths: Array[float]) -> void:
	for i in path.size() - 1:
		var a := _wake_point(path[i])
		var b := _wake_point(path[i + 1])
		var ca := WAKE_WATER.lerp(WAKE_FOAM, strengths[i])
		var cb := WAKE_WATER.lerp(WAKE_FOAM, strengths[i + 1])
		for side in [-1.0, 1.0]:
			var edge_a := _wake_point(path[i] + Vector2(0.0, widths[i] * side))
			var edge_b := _wake_point(path[i + 1] + Vector2(0.0, widths[i + 1] * side))
			_triangle(a, b, edge_b, Vector3.UP, ca, cb, WAKE_WATER)
			_triangle(a, edge_b, edge_a, Vector3.UP, ca, WAKE_WATER, WAKE_WATER)


func _wake_point(point: Vector2) -> Vector3:
	if is_zero_approx(_wake_radius): return Vector3(point.x, 0.0, point.y)
	var angle := point.x / _wake_radius
	var radius := _wake_radius + point.y
	return Vector3(sin(angle) * radius, 0.0, cos(angle) * radius - _wake_radius)


func _box(center: Vector3, size: Vector3, paint: Color) -> void:
	for normal in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var side: Vector3 = Vector3.RIGHT if absf(normal.y) > 0.5 else Vector3.UP
		var other: Vector3 = normal.cross(side)
		var a: Vector3 = center + (normal - side - other) * size * 0.5
		var b: Vector3 = center + (normal + side - other) * size * 0.5
		var c: Vector3 = center + (normal + side + other) * size * 0.5
		var d: Vector3 = center + (normal - side + other) * size * 0.5
		_quad(a, b, c, d, normal, paint if normal.y > 0 else paint.darkened(0.10))


func _begin() -> void:
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_smooth_group(-1)


func _finish(key: Array, material: StandardMaterial3D) -> ArrayMesh:
	_surface.set_material(material)
	_surface.generate_normals()
	_surface.index()
	var mesh := _surface.commit()
	_models[key] = mesh
	return mesh


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, paint: Color) -> void:
	_triangle(a, b, c, outward, paint)
	_triangle(a, c, d, outward, paint)


func _triangle(a: Vector3, b: Vector3, c: Vector3, outward: Vector3, first: Color,
		second := Color.TRANSPARENT, third := Color.TRANSPARENT) -> void:
	if second.a == 0.0: second = first
	if third.a == 0.0: third = first
	var cross := (c - a).cross(b - a)
	assert(cross.length_squared() > 0.00000000001)
	# Godot front faces are clockwise.
	if cross.dot(outward) < 0.0:
		_vertex(a, first)
		_vertex(c, third)
		_vertex(b, second)
	else:
		_vertex(a, first)
		_vertex(b, second)
		_vertex(c, third)


func _vertex(point: Vector3, paint: Color) -> void:
	var uv := Vector2(0.5, 0.93)  # Keep the sail, deck and hardware clear of the paint.
	if _paint_boards:
		var rise := maxf(0.0, point.x - 0.35) * 0.11 + maxf(0.0, -point.x - 0.54) * 0.04
		uv = Vector2((point.x + 0.80) / 1.70, clampf((point.y + 0.076 - rise) * 2.65, 0.01, 0.70))
	_surface.set_uv(uv)
	_surface.set_color(paint)
	_surface.add_vertex(point)
