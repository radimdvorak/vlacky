extends RefCounted
const DrawBatch := preload("res://scripts/draw_batch.gd")
## One faceted shape shared by map art, menu icon and the three 3D LODs.
const BOUNDS := Rect2(-58, -58, 116, 90)
const FOOTPRINT := Rect2(-55, -26, 110, 58)
const GROUPS := [
	[[Vector2(-18, 3), Vector2(23, 16), 25.0], [Vector2(23, 10), Vector2(16, 13), 18.0], [Vector2(4, -12), Vector2(12, 10), 16.0]],
	[[Vector2(5, -2), Vector2(24, 19), 43.0], [Vector2(-29, 12), Vector2(16, 12), 19.0], [Vector2(32, 16), Vector2(11, 9), 12.0]],
	[[Vector2(-17, 0), Vector2(27, 18), 22.0], [Vector2(27, 11), Vector2(19, 13), 18.0], [Vector2(-36, 16), Vector2(10, 8), 11.0]]
]
static var _faces := {}
static var _meshes := {}

static func stones(variant: int) -> Array:
	var result: Array = []
	for entry in GROUPS[posmod(variant, GROUPS.size())]:
		result.append({"center": entry[0], "radius": entry[1], "height": entry[2]})
	return result

static func faces(lod: int) -> Array:
	if _faces.has(lod): return _faces[lod]
	var count: int = [8, 6, 4][clampi(lod, 0, 2)]
	var bottom: Array[Vector3] = []
	var upper: Array[Vector3] = []
	for i in count:
		var angle := TAU * i / count
		var radius := 0.9 + 0.1 * sin(angle * 3 + 0.7)
		bottom.append(Vector3(cos(angle) * radius, 0.02, sin(angle) * radius))
		upper.append(Vector3(cos(angle) * radius * 0.72 - 0.08, 0.62 + 0.08 * sin(angle * 2), sin(angle) * radius * 0.72))
	var result: Array = []
	var peak := Vector3(-0.2, 1.0, -0.08)
	for i in count:
		var next := (i + 1) % count
		result.append({"points": [bottom[i], upper[i], upper[next]], "snow": false})
		result.append({"points": [bottom[i], upper[next], bottom[next]], "snow": false})
		result.append({"points": [peak, upper[next], upper[i]], "snow": true})
	_faces[lod] = result
	return result

static func face_color(face: Dictionary, winter: bool) -> Color:
	if winter and face.snow: return Color("edf2eb")
	var points: Array = face.points
	var normal: Vector3 = (points[1] - points[0]).cross(points[2] - points[0]).normalized()
	var light := clampf(normal.dot(Vector3(-0.5, 0.8, 0.3).normalized()), -1, 1)
	return Color("a6a796").lightened(maxf(0, light) * 0.16).darkened(maxf(0, -light) * 0.12)

static func mesh(lod: int, winter: bool) -> ArrayMesh:
	var key := Vector2i(lod, int(winter))
	if _meshes.has(key): return _meshes[key]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in faces(lod):
		var points: Array = face.points
		var normal: Vector3 = (points[1] - points[0]).cross(points[2] - points[0]).normalized()
		for index in [2, 1, 0]:
			surface.set_normal(normal)
			surface.set_color(face_color(face, winter))
			surface.add_vertex(points[index])
	var result := surface.commit()
	_meshes[key] = result
	return result

static func project(point: Vector3) -> Vector2:
	return Vector2(point.x + point.z * 0.2, point.z * 0.7 - point.y * 0.85)

static func draw_stones(canvas, entries: Array, winter: bool) -> void:
	var batch := DrawBatch.new()
	var ordered := entries.duplicate()
	ordered.sort_custom(func(a, b): return a.center.y < b.center.y)
	for stone in ordered:
		var polygons: Array = []
		var size := Vector3(stone.radius.x, stone.height, stone.radius.y)
		for face in faces(0):
			var points: Array = face.points
			var normal: Vector3 = (points[1] - points[0]).cross(points[2] - points[0])
			if normal.dot(Vector3(0, 0.85, 1)) < 0: continue
			var polygon := PackedVector2Array()
			var depth := 0.0
			for point in points:
				polygon.append(stone.center + project(point * size))
				depth += point.z
			polygons.append({"polygon": polygon, "depth": depth, "color": face_color(face, winter)})
		polygons.sort_custom(func(a, b): return a.depth < b.depth)
		var shadow := PackedVector2Array()
		for i in 12:
			var angle := TAU * i / 12
			shadow.append(stone.center + Vector2(4 + cos(angle) * stone.radius.x, 5 + sin(angle) * stone.radius.y * 0.65))
		var shadow_colors := PackedColorArray()
		shadow_colors.resize(shadow.size())
		shadow_colors.fill(Color(0.22, 0.28, 0.2, 0.12))
		batch.polygon(shadow, shadow_colors)
		for face in polygons:
			batch.polygon(face.polygon, PackedColorArray([face.color, face.color, face.color]))
	batch.paint(canvas)
