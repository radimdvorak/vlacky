extends RefCounted
## One retained canvas command for disjoint coloured shapes, in their original order.
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func polygon(points: PackedVector2Array, colors: PackedColorArray) -> void:
	var triangles := Geometry2D.triangulate_polygon(points)
	if triangles.is_empty(): return
	var base := _points.size()
	_points.append_array(points)
	_colors.append_array(colors)
	for index in triangles: _indices.append(base + index)


func circle(center: Vector2, radius: float, color: Color) -> void:
	# About one edge per 3 units keeps small posts round (under a quarter
	# unit of error) without the 32-gon vertex load on the tablet GPU.
	var segments := clampi(ceili(TAU * radius / 3.0), 8, 32)
	var base := _points.size()
	_points.append(center)
	_colors.append(color)
	for i in segments:
		_points.append(center + Vector2.from_angle(TAU * i / segments) * radius)
		_colors.append(color)
		_indices.append_array(PackedInt32Array([base, base + 1 + i, base + 1 + (i + 1) % segments]))


func paint(canvas) -> void:
	if _indices.is_empty(): return
	# A BatchCanvas folds these triangles into its own single draw call.
	if canvas.has_method("add_triangles"): canvas.add_triangles(_indices, _points, _colors)
	else: RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices, _points, _colors)


## Ramer-Douglas-Peucker: drops points closer than the tolerance to the kept polyline,
## so the drawn ribbon stays visually identical with far fewer vertices.
static func simplify(points: PackedVector2Array, tolerance := 0.25) -> PackedVector2Array:
	if points.size() < 3: return points
	var keep := PackedByteArray()
	keep.resize(points.size())
	keep[0] = 1
	keep[-1] = 1
	var stack: Array[Vector2i] = [Vector2i(0, points.size() - 1)]
	while not stack.is_empty():
		var span: Vector2i = stack.pop_back()
		var worst := -1.0
		var index := -1
		for i in range(span.x + 1, span.y):
			var distance := Geometry2D.get_closest_point_to_segment(points[i], points[span.x], points[span.y]).distance_squared_to(points[i])
			if distance > worst:
				worst = distance
				index = i
		if index >= 0 and worst > tolerance * tolerance:
			keep[index] = 1
			stack.append(Vector2i(span.x, index))
			stack.append(Vector2i(index, span.y))
	var result := PackedVector2Array()
	for i in points.size():
		if keep[i] == 1: result.append(points[i])
	return result
