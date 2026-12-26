extends RefCounted
## The glowing bay on the ground in front of a stop, terminal or warehouse while
## the child drives a bus or truck to it. One shape for the map and for 3D, in
## map units around the bay's centre, X along the lane: a dashed amber frame
## while approaching, a full green-gold one once the vehicle is inside. The dark
## rims keep it readable on asphalt as well as on snow. In 3D the driven bus or
## truck hides the lane right ahead of it, so an approached bay also has a
## downward arrow above it, high enough to show over the roof.
## Longer than a bus (58 × 26), so both ends stay visible around a parked one.
const HALF := Vector2(46.0, 16.5)
const CORNER := 11.0
const APPROACH := Color("ffa928")
const READY := Color("b5dc3c")
const RIM := Color("4a3820")
const CORNER_STEPS := 6
const SIDE_STEPS := [15, 5]  # Pieces along the long and the short sides.
const GLOW := 5.0
const RIM_WIDTH := 1.5
const BAND := 4.5

## The arrow in the lane's cross-section: across the lane and up, in map units.
const ARROW: Array[Vector2] = [Vector2(0, 40), Vector2(15, 56), Vector2(6.5, 56), Vector2(6.5, 72), Vector2(-6.5, 72), Vector2(-6.5, 56), Vector2(-15, 56)]
const ARROW_RIM := 2.4

static var _shapes: Dictionary = {}  # By ready.
static var _meshes: Dictionary = {}  # By ready and scale.


## Triangles of the frame: `{points, colors, indices}`, three entries per triangle.
## Built once per state and shared: callers must not change the arrays.
static func shape(ready: bool) -> Dictionary:
	if _shapes.has(ready): return _shapes[ready]
	var tint := READY if ready else APPROACH
	var out := {"points": PackedVector2Array(), "colors": PackedColorArray()}
	var inner := RIM_WIDTH * 2.0 + BAND
	var middle := _outline(inner)
	for i in middle.size():
		_triangle(out, Vector2.ZERO, middle[i], middle[(i + 1) % middle.size()], Color(tint, 0.12), Color(tint, 0.34 if ready else 0.22))
	_strip(out, -GLOW, 0.0, Color(tint, 0.0), Color(tint, 0.4), true)
	_strip(out, 0.0, RIM_WIDTH, Color(RIM, 0.85), Color(RIM, 0.85), ready)
	_strip(out, RIM_WIDTH, RIM_WIDTH + BAND, tint, tint, ready)
	_strip(out, RIM_WIDTH + BAND, inner, Color(RIM, 0.7), Color(RIM, 0.7), ready)
	out.indices = PackedInt32Array(range(out.points.size()))
	_shapes[ready] = out
	return out


static func draw(canvas: CanvasItem, bay: Transform2D, ready: bool) -> void:
	var frame := shape(ready)
	var points: PackedVector2Array = bay * (frame.points as PackedVector2Array)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), frame.indices, points, frame.colors)


## The same frame lying flat in 3D, with the arrow above an approached bay.
## Built once per state and `scale` (metres per map unit).
static func mesh(ready: bool, scale: float) -> ArrayMesh:
	var key := Vector2(1.0 if ready else 0.0, scale)
	if _meshes.has(key): return _meshes[key]
	var frame := shape(ready)
	var points := PackedVector3Array()
	for p in frame.points: points.append(Vector3(p.x * scale, 0.0, p.y * scale))
	var colors: PackedColorArray = frame.colors.duplicate()
	if not ready:
		var arrow := PackedVector2Array(ARROW)
		# The rim first: one unlit, unsorted surface paints in this order.
		for layer in [[Geometry2D.offset_polygon(arrow, ARROW_RIM, Geometry2D.JOIN_ROUND)[0], RIM], [arrow, APPROACH]]:
			var outline: PackedVector2Array = layer[0]
			for index in Geometry2D.triangulate_polygon(outline):
				points.append(Vector3(0.0, outline[index].y, outline[index].x) * scale)
				colors.append(layer[1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = -1  # Vehicle shadows and other blends lie on top.
	result.surface_set_material(0, material)
	_meshes[key] = result
	return result


## The rounded rectangle `inset` units inside the outer edge. Every inset has
## the same number of points, so two of them join into a strip.
static func _outline(inset: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var radius := maxf(0.5, CORNER - inset)
	var corner := HALF - Vector2.ONE * (inset + radius)
	for i in 4:
		var sign := Vector2(1 if i in [0, 3] else -1, 1 if i < 2 else -1)
		var next := Vector2(1 if i in [2, 3] else -1, 1 if i in [0, 3] else -1)
		for step in CORNER_STEPS: points.append(corner * sign + Vector2.from_angle(PI * 0.5 * (i + float(step) / CORNER_STEPS)) * radius)
		var from := corner * sign + Vector2.from_angle(PI * 0.5 * (i + 1)) * radius
		var to := corner * next + Vector2.from_angle(PI * 0.5 * (i + 1)) * radius
		var pieces: int = SIDE_STEPS[i % 2]
		for step in pieces: points.append(from.lerp(to, float(step) / pieces))
	return points


static func _strip(out: Dictionary, from: float, to: float, outer: Color, inner: Color, solid: bool) -> void:
	var a := _outline(from)
	var b := _outline(to)
	var side := 0
	for i in a.size():
		# Dashes: every third piece of the straight sides stays open.
		var at := i
		for corner in 4:
			var span: int = CORNER_STEPS + SIDE_STEPS[corner % 2]
			if at < span: break
			at -= span
		side = at - CORNER_STEPS
		if not solid and side >= 0 and side % 5 in [1, 2, 3]: continue
		var n := (i + 1) % a.size()
		_triangle(out, a[i], a[n], b[n], outer, outer, inner)
		_triangle(out, a[i], b[n], b[i], outer, inner, inner)


static func _triangle(out: Dictionary, a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc := Color(0, 0, 0, -1)) -> void:
	for p in [a, b, c]: out.points.append(p)
	for color in [ca, cb, cb if cc.a < 0.0 else cc]: out.colors.append(color)
