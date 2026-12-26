extends RefCounted
## Junction signs in 3D: a post with a plate facing the approaching driver. One
## shared mesh per kind and season, drawn by one MultiMesh per kind and hidden
## beyond SIGN_RANGE like the other small roadside details.
const SCALE := 0.02
const SignArt := preload("res://scripts/road_sign_art.gd")
const PostMounts := preload("res://scripts/view3d/post_mounts.gd")
## Behind the plate, where the post stands (local Z), and how much a post on a
## deck is lifted so the plate clears the guard rail.
const POST_Z := -DEPTH
const DECK_RISE := 0.06
## Plate centre above the ground, plate radius, plate and post thickness.
const HEIGHT := 0.4
const RADIUS := 0.085
## STOP is a little larger, like the real sign, to fit its word.
const STOP_RADIUS := RADIUS * 1.15
const DEPTH := 0.012
const POST := 0.014
## Hidden from this camera distance (3D units); a plate is then a few pixels.
const SIGN_RANGE := 42.0
const WHITE := Color("fbf8ef")
const INK := Color("4a4640")
const BACK := Color("9a9b95")
const SNOW := Color("f7f9f6")


## Batches are split by square cells of this size (3D units): the visibility
## range is measured to a batch's centre, so a sign is at most CELL * 0.71 off.
const CELL := 4.0


## Adds the signs of `marks` (road_signs.gd) under `parent`: one MultiMesh per
## kind and cell, sharing one mesh per kind and season. The meshes are cached;
## the few small batches are made again with the static scene.
## With `infrastructure` the posts follow the road height onto bridges and
## ramps; without it they stand on the flat ground.
static func build(parent: Node3D, marks: Array, winter: bool, material: Material, cache: Dictionary, infrastructure = null) -> Array[MultiMeshInstance3D]:
	var groups: Dictionary = {}
	for mark in marks:
		var key := [mark.kind, Vector2i((mark.position * SCALE / CELL).floor())]
		if not groups.has(key): groups[key] = []
		groups[key].append(mark)
	var result: Array[MultiMeshInstance3D] = []
	var keys: Array = groups.keys()
	keys.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and (a[1].x < b[1].x or (a[1].x == b[1].x and a[1].y < b[1].y))))
	for key in keys:
		var kind: String = key[0]
		var mesh_key := "%s/%s" % [kind, winter]
		if not cache.has(mesh_key): cache[mesh_key] = mesh(kind, winter)
		var group: Array = groups[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = cache[mesh_key]
		batch.instance_count = group.size()
		for i in group.size():
			var anchor := PostMounts.anchor(group[i], infrastructure)
			var rise := DECK_RISE if anchor.mount == PostMounts.DECK else 0.0
			batch.set_instance_transform(i, frame(group[i], anchor.y + rise))
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.visibility_range_end = SIGN_RANGE
		instance.set_meta("road_signs", kind)
		parent.add_child(instance)
		result.append(instance)
	var supports: Dictionary = {}
	for mark in marks:
		var anchor := PostMounts.anchor(mark, infrastructure)
		if anchor.mount == PostMounts.GROUND: continue
		var cell := Vector2i((mark.position * SCALE / CELL).floor())
		PostMounts.add(supports, cell, mark, frame(mark, anchor.y), anchor.mount, POST_Z, DECK_RISE)
	for instance in PostMounts.build(parent, supports, material, cache, SIGN_RANGE):
		instance.set_meta("road_sign_supports", instance.get_meta("post_support"))
		result.append(instance)
	return result


## Stands at the mark; the plate's front (+Z) looks out along the arm.
static func frame(mark: Dictionary, height := 0.0) -> Transform3D:
	var facing := Vector3(mark.facing.x, 0.0, mark.facing.y).normalized()
	var side := Vector3.UP.cross(facing).normalized()
	return Transform3D(Basis(side, Vector3.UP, facing), Vector3(mark.position.x * SCALE, height, mark.position.y * SCALE))


static func mesh(kind: String, winter: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Post: a slim square column up to the plate.
	_box(surface, Vector3(0, HEIGHT * 0.5, -DEPTH), Vector3(POST, HEIGHT, POST), Color("7b7667"))
	var center := Vector3(0, HEIGHT, 0)
	match kind:
		"main":
			_plate(surface, center, _shape(RADIUS * 1.12, 4, 0.0), [[_shape(RADIUS * 1.12, 4, 0.0), WHITE], [_shape(RADIUS * 0.7, 4, 0.0), Color("f2c230")]])
		"yield":
			var lifted := center + Vector3(0, RADIUS * 0.12, 0)
			_plate(surface, lifted, _shape(RADIUS * 1.15, 3, PI), [[_shape(RADIUS * 1.15, 3, PI), Color("d2473a")], [_shape(RADIUS * 0.64, 3, PI), WHITE]])
		"stop":
			_plate(surface, center, _shape(STOP_RADIUS, 8, PI / 8.0), [[_shape(STOP_RADIUS, 8, PI / 8.0), WHITE], [_shape(STOP_RADIUS * 0.86, 8, PI / 8.0), Color("cf3b31")]])
			# The word in thin white strokes just in front of the red face.
			var front := DEPTH * 0.5 + 0.0015 * 3
			for line in SignArt.stop_word(STOP_RADIUS):
				for i in line.size() - 1:
					_stroke(surface, center + Vector3(0, 0, front), Vector2(line[i].x, -line[i].y), Vector2(line[i + 1].x, -line[i + 1].y), STOP_RADIUS * 0.085, WHITE)
	if winter:
		# A cap of snow on the top edge of the plate and on the post.
		var top := RADIUS * (1.12 if kind == "main" else (0.98 * 1.15 if kind == "stop" else 0.7))
		var width := RADIUS * (0.7 if kind == "main" else (0.85 if kind == "stop" else 2.0))
		_box(surface, Vector3(0, HEIGHT + top + 0.008 + (RADIUS * 0.12 if kind == "yield" else 0.0), 0), Vector3(width, 0.018, DEPTH * 2.6), SNOW)
	surface.generate_normals()
	return surface.commit()


## Regular polygon in the plate plane (x right, y up), first corner at the top.
static func _shape(radius: float, sides: int, start: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in sides:
		var angle := start + PI * 0.5 - TAU * i / sides
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	return points


## A flat band of `width` from a to b in the plate plane (with round-ish joints
## from slight overlap).
static func _stroke(surface: SurfaceTool, center: Vector3, a: Vector2, b: Vector2, width: float, color: Color) -> void:
	var along := (b - a).normalized() * width * 0.5
	var side := Vector2(-along.y, along.x)
	var corners := [a - along - side, b + along - side, b + along + side, a - along + side]
	_quad(surface, corners.map(func(point): return center + Vector3(point.x, point.y, 0)), color)


## A thin plate: dark rim and grey back, then the coloured layers on the front.
static func _plate(surface: SurfaceTool, center: Vector3, outline: PackedVector2Array, layers: Array) -> void:
	var rim := PackedVector2Array()
	for point in outline: rim.append(point * 1.0 + point.normalized() * 0.006)
	_flat(surface, center + Vector3(0, 0, DEPTH * 0.5), rim, INK, 1)
	_flat(surface, center - Vector3(0, 0, DEPTH * 0.5), rim, BACK, -1)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var quad := [center + Vector3(a.x, a.y, DEPTH * 0.5), center + Vector3(b.x, b.y, DEPTH * 0.5), center + Vector3(b.x, b.y, -DEPTH * 0.5), center + Vector3(a.x, a.y, -DEPTH * 0.5)]
		_quad(surface, quad, BACK)
	for i in layers.size(): _flat(surface, center + Vector3(0, 0, DEPTH * 0.5 + 0.0015 * (i + 1)), layers[i][0], layers[i][1], 1)


static func _flat(surface: SurfaceTool, center: Vector3, points: PackedVector2Array, color: Color, side: int) -> void:
	var middle := Vector2.ZERO
	for point in points: middle += point / points.size()
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var corners := [center + Vector3(middle.x, middle.y, 0), center + Vector3(a.x, a.y, 0), center + Vector3(b.x, b.y, 0)]
		if side < 0: corners = [corners[0], corners[2], corners[1]]
		for corner in corners:
			surface.set_color(color)
			surface.add_vertex(corner)


static func _quad(surface: SurfaceTool, corners: Array, color: Color) -> void:
	for index in [0, 1, 2, 0, 2, 3]:
		surface.set_color(color)
		surface.add_vertex(corners[index])


static func _box(surface: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var c := func(x: int, y: int, z: int) -> Vector3: return center + Vector3(h.x * x, h.y * y, h.z * z)
	var faces := [
		[c.call(-1, -1, 1), c.call(1, -1, 1), c.call(1, 1, 1), c.call(-1, 1, 1)],
		[c.call(1, -1, -1), c.call(-1, -1, -1), c.call(-1, 1, -1), c.call(1, 1, -1)],
		[c.call(1, -1, 1), c.call(1, -1, -1), c.call(1, 1, -1), c.call(1, 1, 1)],
		[c.call(-1, -1, -1), c.call(-1, -1, 1), c.call(-1, 1, 1), c.call(-1, 1, -1)],
		[c.call(-1, 1, 1), c.call(1, 1, 1), c.call(1, 1, -1), c.call(-1, 1, -1)],
	]
	for face in faces: _quad(surface, face, color)
