extends RefCounted
## The circle on the road where a figure gets into the driven car (amber) or out of it by
## its goal (green), one shape for the map and for 3D in map units, and the toy arrow that
## shows the way in 3D. The dark rims keep the circle readable on asphalt as well as on
## snow, the same way as the bay of a bus (service_bay_art.gd).
const RADIUS := 62.0
const PICKUP := Color("ffb12e")
const GOAL := Color("7fce4e")
const RIM := Color("4a3820")
const SIDES := 48
const GLOW := 6.0
const RIM_WIDTH := 1.6
const BAND := 8.0

## The arrow seen from above in metres, pointing along X: head and tail.
const ARROW: Array[Vector2] = [Vector2(0.33, 0.0), Vector2(0.05, 0.24), Vector2(0.05, 0.10), Vector2(-0.31, 0.10), Vector2(-0.31, -0.10), Vector2(0.05, -0.10), Vector2(0.05, -0.24)]
const ARROW_ROUND := 0.035
const ARROW_THICK := 0.09
const ARROW_BEVEL := 0.022
const ARROW_SIDE := Color("e79b24")
const ARROW_EDGE := Color("f6b93b")
const ARROW_TOP := Color("fff1c9")
const ARROW_RIM := Color("8a5a1c")

static var _shapes: Dictionary = {}  # By goal.
static var _meshes: Dictionary = {}  # By goal and scale.
static var _arrow: ArrayMesh


## Triangles of the circle, `{points, colors, indices}`. Built once and shared: callers
## must not change the arrays.
static func shape(goal: bool) -> Dictionary:
	if _shapes.has(goal): return _shapes[goal]
	var tint := GOAL if goal else PICKUP
	var out := {"points": PackedVector2Array(), "colors": PackedColorArray()}
	var inner := RADIUS - RIM_WIDTH * 2.0 - BAND
	_ring(out, 0.0, inner, Color(tint, 0.20), Color(tint, 0.36))
	_ring(out, inner, inner + RIM_WIDTH, Color(RIM, 0.6), Color(RIM, 0.6))
	_ring(out, inner + RIM_WIDTH, inner + RIM_WIDTH + BAND, tint, tint)
	_ring(out, RADIUS - RIM_WIDTH, RADIUS, Color(RIM, 0.75), Color(RIM, 0.75))
	_ring(out, RADIUS, RADIUS + GLOW, Color(tint, 0.4), Color(tint, 0.0))
	out.indices = PackedInt32Array(range(out.points.size()))
	_shapes[goal] = out
	return out


static func _ring(out: Dictionary, from: float, to: float, inner: Color, outer: Color) -> void:
	for i in SIDES:
		var a := Vector2.from_angle(TAU * i / SIDES)
		var b := Vector2.from_angle(TAU * (i + 1) / SIDES)
		out.points.append_array([a * from, a * to, b * to])
		out.colors.append_array([inner, outer, outer])
		if from <= 0.0: continue
		out.points.append_array([a * from, b * to, b * from])
		out.colors.append_array([inner, outer, inner])


static func draw(canvas: CanvasItem, at: Vector2, goal: bool) -> void:
	var circle := shape(goal)
	var points: PackedVector2Array = Transform2D(0.0, at) * (circle.points as PackedVector2Array)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), circle.indices, points, circle.colors)


## The same circle lying flat in 3D, unlit, so that it glows in the evening and at night.
static func mesh(goal: bool, scale: float) -> ArrayMesh:
	var key := Vector2(1.0 if goal else 0.0, scale)
	if _meshes.has(key): return _meshes[key]
	var circle := shape(goal)
	var points := PackedVector3Array()
	for p in circle.points: points.append(Vector3(p.x * scale, 0.0, p.y * scale))
	var result := _surface(points, circle.colors)
	var material := _material()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = -1  # Vehicle shadows and other blends lie on top.
	result.surface_set_material(0, material)
	_meshes[key] = result
	return result


## The chunky arrow. It carries its own light in its colours (pale faces, darker
## sides), so it reads the same by day, at night and against snow, and casts nothing.
static func arrow() -> ArrayMesh:
	if _arrow != null: return _arrow
	var outline: PackedVector2Array = Geometry2D.offset_polygon(Geometry2D.offset_polygon(PackedVector2Array(ARROW), -ARROW_ROUND, Geometry2D.JOIN_ROUND)[0], ARROW_ROUND, Geometry2D.JOIN_ROUND)[0]
	var top: PackedVector2Array = Geometry2D.offset_polygon(PackedVector2Array(ARROW), -0.045, Geometry2D.JOIN_ROUND)[0]
	var half := ARROW_THICK * 0.5
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	# The same above and below: tipped down to the circle it shows its lower side.
	for side in [1.0, -1.0]:
		for layer in [[outline, half, ARROW_EDGE], [top, half + ARROW_BEVEL, ARROW_TOP]]:
			for index in Geometry2D.triangulate_polygon(layer[0]):
				points.append(Vector3(layer[0][index].x, layer[1] * side, layer[0][index].y))
				colors.append(layer[2])
		for wall in [[outline, 0.0, half, ARROW_SIDE if side > 0.0 else ARROW_RIM, ARROW_SIDE], [top, half, half + ARROW_BEVEL, ARROW_EDGE, ARROW_EDGE.lerp(ARROW_TOP, 0.5)]]:
			var line: PackedVector2Array = wall[0]
			for i in line.size():
				var a := line[i]
				var b := line[(i + 1) % line.size()]
				for corner in [[a, 0], [b, 0], [b, 1], [a, 0], [b, 1], [a, 1]]:
					points.append(Vector3(corner[0].x, wall[1 + corner[1]] * side, corner[0].y))
					colors.append(wall[3 + corner[1]])
	_arrow = _surface(points, colors)
	var material := _material()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_arrow.surface_set_material(0, material)
	return _arrow


static func _surface(points: PackedVector3Array, colors: PackedColorArray) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


static func _material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.disable_fog = true
	return material
