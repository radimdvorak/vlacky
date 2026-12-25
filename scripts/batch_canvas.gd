extends RefCounted
## Records the usual CanvasItem draw_* calls of one object and paints them as
## a single coloured triangle list, so the object costs one draw call instead
## of one per circle, line or box. Antialiased edges keep a one-unit feather
## that fades to transparent, like Godot's own antialiasing. Calls it cannot
## express (text, textures, unusual style boxes) go to the real canvas in
## their original order.
const FEATHER := 1.0

var target: CanvasItem
var _xf := Transform2D.IDENTITY
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func _init(canvas: CanvasItem) -> void:
	target = canvas


## Paints everything recorded so far. Call once at the end of _draw().
func finish() -> void:
	if _indices.is_empty(): return
	# A target that collects triangles itself (test doubles, nested batches)
	# receives them directly, like `DrawBatch.paint`; canvas items take the
	# server array.
	if target.has_method("add_triangles"): target.add_triangles(_indices, _points, _colors)
	else: RenderingServer.canvas_item_add_triangle_array(target.get_canvas_item(), _indices, _points, _colors)
	_points = PackedVector2Array()
	_colors = PackedColorArray()
	_indices = PackedInt32Array()


func draw_set_transform(position: Vector2, rotation := 0.0, scale := Vector2.ONE) -> void:
	_xf = Transform2D(rotation, scale, 0.0, position)


func draw_set_transform_matrix(xform: Transform2D) -> void:
	_xf = xform


func add_triangles(indices: PackedInt32Array, points: PackedVector2Array, colors: PackedColorArray) -> void:
	var base := _points.size()
	for i in points.size(): _add(points[i], colors[i] if colors.size() > i else colors[-1])
	for index in indices: _indices.append(base + index)


## The triangles recorded so far (points in recording coordinates), for `append_recorded`.
func recorded() -> Array:
	return [_points, _colors, _indices]


## Appends triangles another BatchCanvas recorded without a transform, under this canvas's
## transform: the same vertices, colours and indices the original calls would have added.
func append_recorded(recorded: Array) -> void:
	var points: PackedVector2Array = recorded[0]
	var indices: PackedInt32Array = recorded[2]
	var base := _points.size()
	_points.append_array(points if _xf == Transform2D.IDENTITY else _xf * points)
	_colors.append_array(recorded[1])
	if base == 0:
		_indices.append_array(indices)
		return
	for index in indices: _indices.append(base + index)


func get_canvas_item() -> RID:
	return target.get_canvas_item()


# --- filled shapes -----------------------------------------------------------

func draw_colored_polygon(points: PackedVector2Array, color: Color, uvs := PackedVector2Array(), texture: Texture2D = null) -> void:
	if texture != null:
		_forward(func(): target.draw_colored_polygon(points, color, uvs, texture))
		return
	var colors := PackedColorArray()
	colors.resize(points.size())
	colors.fill(color)
	_polygon(points, colors)


func draw_polygon(points: PackedVector2Array, colors: PackedColorArray, uvs := PackedVector2Array(), texture: Texture2D = null) -> void:
	if texture != null:
		_forward(func(): target.draw_polygon(points, colors, uvs, texture))
		return
	if colors.size() == 1:
		var color := colors[0]
		colors = PackedColorArray()
		colors.resize(points.size())
		colors.fill(color)
	_polygon(points, colors)


func draw_circle(center: Vector2, radius: float, color: Color, filled := true, width := -1.0, antialiased := false) -> void:
	if not filled:
		draw_arc(center, radius, 0, TAU, _segments(radius) + 1, color, width, antialiased)
		return
	var count := _segments(radius)
	var ring := PackedVector2Array()
	for i in count: ring.append(center + Vector2.from_angle(TAU * i / count) * radius)
	var base := _add(center, color)
	for i in count: _add(ring[i], color)
	for i in count: _tri(base, base + 1 + i, base + 1 + (i + 1) % count)
	if antialiased: _feather_loop(ring, color, center)


func draw_rect(rect: Rect2, color: Color, filled := true, width := -1.0, antialiased := false) -> void:
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	if filled:
		var base := _points.size()
		for p in corners: _add(p, color)
		_tri(base, base + 1, base + 2)
		_tri(base, base + 2, base + 3)
		if antialiased: _feather_loop(corners, color, rect.get_center())
	else:
		corners.append(corners[0])
		draw_polyline(corners, color, width, antialiased)


func draw_style_box(style: StyleBox, rect: Rect2) -> void:
	var flat := style as StyleBoxFlat
	if flat == null or flat.draw_center == false or _has_border(flat) or flat.shadow_size > 0 or flat.skew != Vector2.ZERO:
		_forward(func(): target.draw_style_box(style, rect))
		return
	rect = rect.grow_individual(flat.expand_margin_left, flat.expand_margin_top, flat.expand_margin_right, flat.expand_margin_bottom)
	var outline := _rounded(rect, flat)
	var base := _add(rect.get_center(), flat.bg_color)
	for p in outline: _add(p, flat.bg_color)
	for i in outline.size(): _tri(base, base + 1 + i, base + 1 + (i + 1) % outline.size())
	if flat.anti_aliasing: _feather_loop(outline, flat.bg_color, rect.get_center(), flat.anti_aliasing_size)


# --- strokes -----------------------------------------------------------------

func draw_line(from: Vector2, to: Vector2, color: Color, width := -1.0, antialiased := false) -> void:
	_strip(PackedVector2Array([from, to]), PackedColorArray([color, color]), width, antialiased)


func draw_multiline(points: PackedVector2Array, color: Color, width := -1.0, antialiased := false) -> void:
	for i in range(0, points.size() - 1, 2): draw_line(points[i], points[i + 1], color, width, antialiased)


func draw_multiline_colors(points: PackedVector2Array, colors: PackedColorArray, width := -1.0, antialiased := false) -> void:
	for i in range(0, points.size() - 1, 2):
		var color: Color = colors[i / 2] if colors.size() > i / 2 else colors[-1]
		draw_line(points[i], points[i + 1], color, width, antialiased)


func draw_polyline(points: PackedVector2Array, color: Color, width := -1.0, antialiased := false) -> void:
	var colors := PackedColorArray()
	colors.resize(points.size())
	colors.fill(color)
	_strip(points, colors, width, antialiased)


func draw_polyline_colors(points: PackedVector2Array, colors: PackedColorArray, width := -1.0, antialiased := false) -> void:
	if colors.size() != points.size():
		var color: Color = colors[0] if not colors.is_empty() else Color.WHITE
		colors = PackedColorArray()
		colors.resize(points.size())
		colors.fill(color)
	_strip(points, colors, width, antialiased)


func draw_arc(center: Vector2, radius: float, start_angle: float, end_angle: float, point_count: int, color: Color, width := -1.0, antialiased := false) -> void:
	var points := PackedVector2Array()
	for i in point_count: points.append(center + Vector2.from_angle(lerpf(start_angle, end_angle, float(i) / maxi(1, point_count - 1))) * radius)
	draw_polyline(points, color, width, antialiased)


# --- passthrough for calls without a triangle form ---------------------------

func draw_string(font: Font, pos: Vector2, text: String, alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, font_size := 16, modulate := Color.WHITE) -> void:
	_forward(func(): target.draw_string(font, pos, text, alignment, width, font_size, modulate))


func draw_texture_rect(texture: Texture2D, rect: Rect2, tile: bool, modulate := Color.WHITE, transpose := false) -> void:
	_forward(func(): target.draw_texture_rect(texture, rect, tile, modulate, transpose))


func draw_texture_rect_region(texture: Texture2D, rect: Rect2, src_rect: Rect2, modulate := Color.WHITE, transpose := false, clip_uv := true) -> void:
	_forward(func(): target.draw_texture_rect_region(texture, rect, src_rect, modulate, transpose, clip_uv))


func _forward(call: Callable) -> void:
	# Keep painter's order: flush, draw natively under the same transform.
	finish()
	target.draw_set_transform_matrix(_xf)
	call.call()
	target.draw_set_transform_matrix(Transform2D.IDENTITY)


# --- tessellation ------------------------------------------------------------

func _add(point: Vector2, color: Color) -> int:
	_points.append(_xf * point)
	_colors.append(color)
	return _points.size() - 1


func _tri(a: int, b: int, c: int) -> void:
	_indices.append(a)
	_indices.append(b)
	_indices.append(c)


func _segments(radius: float) -> int:
	# Edge deviation stays below a quarter unit, like the native circle.
	return clampi(ceili(PI / acos(clampf(1.0 - 0.25 / maxf(radius, 0.25), -1.0, 1.0))), 8, 64)


func _polygon(points: PackedVector2Array, colors: PackedColorArray) -> void:
	if points.size() < 3: return
	var triangles := Geometry2D.triangulate_polygon(points)
	if triangles.is_empty(): return
	var base := _points.size()
	for i in points.size(): _add(points[i], colors[i])
	for index in triangles: _indices.append(base + index)


func _strip(points: PackedVector2Array, colors: PackedColorArray, width: float, antialiased: bool) -> void:
	if points.size() < 2: return
	# Native thin lines (width < 0) are a hairline; one unit matches them at 100 %.
	var half := (width if width > 0 else 1.0) * 0.5
	# The fade straddles the edge, so the stroke keeps its requested width.
	var core := maxf(half * 0.25, half - FEATHER * 0.5) if antialiased else half
	var closed := points.size() > 2 and points[0].is_equal_approx(points[-1])
	var normals := PackedVector2Array()
	var count := points.size()
	for i in count:
		var before := points[i] - points[i - 1] if i > 0 else (points[i] - points[-2] if closed else Vector2.ZERO)
		var after := points[i + 1] - points[i] if i < count - 1 else (points[1] - points[0] if closed else Vector2.ZERO)
		if before.length_squared() < 1e-8: before = after
		if after.length_squared() < 1e-8: after = before
		var a := before.normalized().orthogonal()
		var b := after.normalized().orthogonal()
		var normal := (a + b).normalized() if (a + b).length_squared() > 1e-6 else a
		# Mitre: keep the stroke width through bends, limited at sharp corners.
		normals.append(normal / maxf(0.35, normal.dot(a)) if a != Vector2.ZERO else normal)
	var base := _points.size()
	for i in count:
		_add(points[i] + normals[i] * core, colors[i])
		_add(points[i] - normals[i] * core, colors[i])
	for i in count - 1:
		var k := base + i * 2
		_tri(k, k + 1, k + 3)
		_tri(k, k + 3, k + 2)
	if not antialiased: return
	for side in [1.0, -1.0]:
		var edge := _points.size()
		for i in count:
			var clear := colors[i]
			clear.a = 0.0
			_add(points[i] + normals[i] * side * core, colors[i])
			_add(points[i] + normals[i] * side * (half + FEATHER * 0.5), clear)
		for i in count - 1:
			var k := edge + i * 2
			_tri(k, k + 1, k + 3)
			_tri(k, k + 3, k + 2)


func _feather_loop(outline: PackedVector2Array, color: Color, center: Vector2, size := FEATHER) -> void:
	# A fading band outside a filled convex outline.
	var clear := color
	clear.a = 0.0
	var count := outline.size()
	var base := _points.size()
	for i in count:
		var previous := outline[(i - 1 + count) % count]
		var next := outline[(i + 1) % count]
		var normal := ((outline[i] - previous).normalized().orthogonal() + (next - outline[i]).normalized().orthogonal()).normalized()
		if normal.dot(outline[i] - center) < 0: normal = -normal
		_add(outline[i], color)
		_add(outline[i] + normal * size, clear)
	for i in count:
		var k := base + i * 2
		var n := base + ((i + 1) % count) * 2
		_tri(k, k + 1, n + 1)
		_tri(k, n + 1, n)


func _has_border(style: StyleBoxFlat) -> bool:
	return style.border_width_left > 0 or style.border_width_top > 0 or style.border_width_right > 0 or style.border_width_bottom > 0


func _rounded(rect: Rect2, style: StyleBoxFlat) -> PackedVector2Array:
	var radii := [style.corner_radius_top_left, style.corner_radius_top_right, style.corner_radius_bottom_right, style.corner_radius_bottom_left]
	var limit := minf(rect.size.x, rect.size.y) * 0.5
	var starts := [PI, PI * 1.5, 0.0, PI * 0.5]
	var detail := maxi(1, style.corner_detail)
	var outline := PackedVector2Array()
	for corner in 4:
		var radius := minf(float(radii[corner]), limit)
		var pivot := Vector2(rect.position.x + radius if corner in [0, 3] else rect.end.x - radius, rect.position.y + radius if corner in [0, 1] else rect.end.y - radius)
		if radius <= 0.0:
			outline.append(Vector2(rect.position.x if corner in [0, 3] else rect.end.x, rect.position.y if corner in [0, 1] else rect.end.y))
			continue
		for step in detail + 1:
			outline.append(pivot + Vector2.from_angle(starts[corner] + PI * 0.5 * step / detail) * radius)
	return outline
