extends RefCounted
## Shared 2D drawing of thought-cloud bubbles above figures (used both on the 2D
## map and baked into the 3D billboard atlas). Supports single wishes ("garden",
## "house", "playground", "observatory", "boat", "car", "crate", "crate_gift"), transit rides with destination pennant
## ("bus1", "trip2", "boat0"), paired journeys ("bus1>garden", "car>bus1") and compact
## crowd variants ("...|c") that stack paired icons vertically.
const StationFlags := preload("res://scripts/station_flags.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")

## Triangles of one bubble per [wish_spec, fade, with_dots], recorded once without a
## transform. The picture reads only the spec (a kind string, never localized text),
## the fade and the static pennant colours: no time, season or language reaches it.
## Bounded like the figure cache; past the limit it starts again.
static var _bubble_triangles := {}
const BUBBLE_CACHE_LIMIT := 256

const CLOUD := Color("fff8e9")
const EDGE := Color("a38165")
const INK := Color("775944")
const SHADE := Color(0.32, 0.22, 0.12, 0.15)


## Draws the R2 thought cloud (or its compact vertical O3 variant when `wish_spec`
## ends with "|c") centred horizontally over `canvas` origin (0, 0), with two
## small thought dots rising directly above the head crown.
static func draw_bubble(canvas, wish_spec: String, fade := 1.0, with_dots := true) -> void:
	if wish_spec.is_empty(): return
	if canvas is BatchCanvas:
		# The bubble is pure polygons, circles and lines (no text, no textures), so
		# it records completely; replay it under the caller's transform instead of
		# tessellating the cloud outline and every icon on every redraw.
		canvas.append_recorded(bubble_triangles(wish_spec, fade, with_dots))
		return
	_paint_bubble(canvas, wish_spec, fade, with_dots)


## The recorded triangles of one bubble, without a transform; BatchCanvas callers
## replay them under their own transform.
static func bubble_triangles(wish_spec: String, fade := 1.0, with_dots := true) -> Array:
	var key := [wish_spec, fade, with_dots]
	var triangles = _bubble_triangles.get(key)
	if triangles == null:
		if _bubble_triangles.size() >= BUBBLE_CACHE_LIMIT: _bubble_triangles.clear()
		var recorder := BatchCanvas.new(null)
		_paint_bubble(recorder, wish_spec, fade, with_dots)
		triangles = recorder.recorded()
		_bubble_triangles[key] = triangles
	return triangles


static func _paint_bubble(canvas, wish_spec: String, fade := 1.0, with_dots := true) -> void:
	if wish_spec.is_empty(): return
	var compact := wish_spec.ends_with("|c")
	var side := -1.0 if wish_spec.ends_with("|l") else (1.0 if wish_spec.ends_with("|r") else 0.0)
	var clean := wish_spec.left(wish_spec.length() - 2) if compact or side != 0.0 else wish_spec
	var parts := clean.split(">", false, 1)
	var main_wish: String = parts[0]
	var goal: String = parts[1] if parts.size() > 1 else ""
	var flag := pennant_flag(main_wish)
	var goal_flag := pennant_flag(goal)
	var paired := not goal.is_empty()
	var center: Vector2
	var radii: Vector2
	var relief := 0.045 if compact else 0.060
	if compact and paired:
		center = Vector2(0, -53.5)
		radii = Vector2(19.5, 34.5)
	elif compact and flag >= 0:
		center = Vector2(0, -38.0)
		radii = Vector2(24.5, 18.0)
	elif compact:
		center = Vector2(0, -37.5)
		radii = Vector2(18.5, 17.5)
	elif paired:
		center = Vector2(0, -44.5)
		radii = Vector2(45.5, 25.5)
	elif flag >= 0:
		center = Vector2(0, -39.0)
		radii = Vector2(29.5, 19.0)
	else:
		center = Vector2(0, -39.0)
		radii = Vector2(21.5, 19.0)
	center.x += side * 50.0
	var outline := PackedVector2Array()
	var lobes := 8 if paired else 6
	for i in 96:
		var theta := TAU * i / 96.0
		var normal := Vector2.from_angle(theta)
		var shoulder := Vector2(signf(normal.x) * pow(absf(normal.x), 0.81),
			signf(normal.y) * pow(absf(normal.y), 0.81))
		var scallop := 1.0 + relief * cos(lobes * theta)
		outline.append(center + shoulder * radii * scallop)
	_panel(canvas, outline, CLOUD, fade)
	if with_dots: draw_dots(canvas, side, fade)
	if paired and compact:
		_icon(canvas, main_wish, center + Vector2(-4.2, -16.0), 0.78, fade)
		if flag >= 0: _compact_pennant(canvas, center + Vector2(6.5, -11.0), flag, fade)
		_arrow(canvas, center + Vector2(0, 0.5), Vector2.DOWN, fade, 4.6)
		_icon(canvas, goal, center + Vector2(0 if goal_flag < 0 else -4.2, 19.5), 0.90 if goal_flag < 0 else 0.78, fade)
		if goal_flag >= 0: _compact_pennant(canvas, center + Vector2(6.5, 24.5), goal_flag, fade)
	elif paired and goal_flag >= 0:
		# A lift to a stop or a station ("car>bus1"): the pennant belongs to the goal.
		_icon(canvas, main_wish, center + Vector2(-27.0, 1.0), 0.94, fade)
		_arrow(canvas, center + Vector2(-5.8, 0.4), Vector2(1.0, -0.46).normalized(), fade, 5.0)
		_icon(canvas, goal, center + Vector2(12.5, -1.0), 0.94, fade)
		_pennant(canvas, center + Vector2(28.0, 7.0), goal_flag, fade)
	elif paired:
		_icon(canvas, main_wish, center + Vector2(-22.5, 2.0), 1.0, fade)
		if flag >= 0: _pennant(canvas, center + Vector2(-9.0, -1.0), flag, fade)
		_arrow(canvas, center + Vector2(4.9, 0.9), Vector2(1.0, -0.46).normalized(), fade)
		_icon(canvas, goal, center + Vector2(24.2, -2.0), 1.0, fade)
	elif flag >= 0:
		var scale_v := 0.94 if compact else 1.08
		_icon(canvas, main_wish, center + Vector2(-7.8 if compact else -8.5, 1.0), scale_v, fade)
		if compact:
			_compact_pennant(canvas, center + Vector2(6.2, 5.5), flag, fade)
		else:
			_pennant(canvas, center + Vector2(7.0, 6.0), flag, fade)
	else:
		_icon(canvas, main_wish, center, 0.96 if compact else 1.08, fade)


## Thought dots are shared by the map and the separate 3D billboard.
static func draw_dots(canvas, side: float, fade := 1.0) -> void:
	_thought_dot(canvas, Vector2(side * 32.0, -12.0), 3.25, fade)
	_thought_dot(canvas, Vector2(side * 16.0, -4.5), 1.9, fade)


## Index of the station flag a wish bubble carries, or -1 when it has none.
static func pennant_flag(kind: String) -> int:
	for prefix in ["bus", "trip", "boat"]:
		if kind.begins_with(prefix):
			var rest := kind.trim_prefix(prefix)
			if not rest.is_empty(): return int(rest)
	return -1


static func _c(color: Color, fade: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * fade)


static func _panel(canvas, points: PackedVector2Array, fill: Color, fade: float) -> void:
	var shadow := PackedVector2Array()
	for point in points:
		shadow.append(point + Vector2(0, 1.65))
	canvas.draw_colored_polygon(shadow, _c(SHADE, fade))
	canvas.draw_colored_polygon(points, _c(fill, fade))
	var outline := points.duplicate()
	if outline[0] != outline[-1]:
		outline.append(outline[0])
	canvas.draw_polyline(outline, _c(EDGE, fade), 1.15, true)


static func _thought_dot(canvas, at: Vector2, radius: float, fade: float) -> void:
	canvas.draw_circle(at + Vector2(0, 1.05), radius, _c(SHADE, fade), true, -1, true)
	canvas.draw_circle(at, radius, _c(EDGE, fade), true, -1, true)
	canvas.draw_circle(at, radius - 0.85, _c(CLOUD, fade), true, -1, true)


static func _pennant(canvas, base: Vector2, flag: int, fade: float) -> void:
	_tile(canvas, Rect2(-3.6, -1.8, 7.2, 2.75), _c(Color("d3b392"), fade), 2, Color.TRANSPARENT, base)
	_stroke(canvas, base, base + Vector2(0, -16.0), _c(INK, fade), 1.65)
	var cloth := _c(StationFlags.color(flag), fade)
	var triangle := PackedVector2Array([
		base + Vector2(0.6, -15.9), base + Vector2(11.0, -11.9), base + Vector2(0.6, -7.9),
	])
	canvas.draw_colored_polygon(triangle, cloth)
	triangle.append(triangle[0])
	canvas.draw_polyline(triangle, _c(StationFlags.color(flag).darkened(0.20), fade), 0.68, true)


static func _compact_pennant(canvas, base: Vector2, flag: int, fade: float) -> void:
	var top := base + Vector2(0, -13.0)
	var cloth := _c(StationFlags.color(flag), fade)
	_stroke(canvas, base, top, _c(INK, fade), 1.35)
	var points := PackedVector2Array([top + Vector2(0.5, 0.2), top + Vector2(7.4, 3.6), top + Vector2(0.5, 6.6)])
	canvas.draw_colored_polygon(points, cloth)
	points.append(points[0])
	canvas.draw_polyline(points, _c(StationFlags.color(flag).darkened(0.20), fade), 0.65, true)


static func _arrow(canvas, center: Vector2, axis: Vector2, fade: float, half_len := 5.8) -> void:
	var tip := center + axis * half_len
	var elbow := tip - axis * (half_len * 0.76)
	var across := axis.orthogonal() * (half_len * 0.69)
	var ink := _c(INK, fade)
	_stroke(canvas, center - axis * half_len, tip, ink, 2.0)
	_stroke(canvas, elbow + across, tip, ink, 2.0)
	_stroke(canvas, elbow - across, tip, ink, 2.0)


static func _stroke(canvas, from: Vector2, to: Vector2, color: Color, width: float) -> void:
	canvas.draw_line(from, to, color, width, true)
	canvas.draw_circle(from, width / 2.0, color, true, -1, true)
	canvas.draw_circle(to, width / 2.0, color, true, -1, true)


static func _icon(canvas, kind: String, at: Vector2, s: float, fade: float) -> void:
	if kind == "garden":
		_garden(canvas, at, s, fade)
	elif kind == "house":
		_house(canvas, at, s, fade)
	elif kind == "playground":
		_slide(canvas, at, s, fade)
	elif kind == "observatory":
		_observatory(canvas, at, s, fade)
	elif kind == "crate":
		_crate(canvas, at, s, fade)
	elif kind == "crate_gift":
		_crate_gift(canvas, at, s, fade)
	elif kind == "car":
		_car(canvas, at, s, fade)
	else:
		_vehicle(canvas, at, s, kind, fade)


static func _crate(canvas, at: Vector2, s: float, fade: float) -> void:
	var frame := _c(Color("9f6a3b"), fade)
	var plank := _c(Color("d6a468"), fade)
	var shade := _c(Color("b67f4a"), fade)
	# Warm wooden toy crate body with bevelled outer frame and cross-bracing.
	_icon_tile(canvas, at, s, Rect2(-9.2, -8.2, 18.4, 16.4), frame, 2)
	_icon_tile(canvas, at, s, Rect2(-7.0, -6.0, 14.0, 12.0), plank, 1)
	_stroke(canvas, at + Vector2(-7.0, -2.0) * s, at + Vector2(7.0, -2.0) * s, shade, 1.0 * s)
	_stroke(canvas, at + Vector2(-7.0, 2.0) * s, at + Vector2(7.0, 2.0) * s, shade, 1.0 * s)
	_stroke(canvas, at + Vector2(-6.5, 5.5) * s, at + Vector2(6.5, -5.5) * s, frame, 2.1 * s)
	_stroke(canvas, at + Vector2(-6.5, -5.5) * s, at + Vector2(6.5, 5.5) * s, frame, 1.3 * s)
	# Subtle highlight rim along the top plank.
	_stroke(canvas, at + Vector2(-7.4, -7.0) * s, at + Vector2(7.4, -7.0) * s, _c(Color("e8bf84"), fade), 1.0 * s)


static func _crate_gift(canvas, at: Vector2, s: float, fade: float) -> void:
	var red := _c(Color("c2433d"), fade)
	var lid := _c(Color("d6554d"), fade)
	var gold := _c(Color("f1c368"), fade)
	var gold_edge := _c(Color("c99235"), fade)
	# Festive red gift box with golden ribbon and two-loop bow.
	_icon_tile(canvas, at, s, Rect2(-8.6, -4.4, 17.2, 12.8), red, 2)
	_icon_tile(canvas, at, s, Rect2(-9.6, -8.2, 19.2, 4.8), lid, 2)
	# Golden ribbon cross.
	_icon_tile(canvas, at, s, Rect2(-1.8, -8.2, 3.6, 16.6), gold, 1)
	_icon_tile(canvas, at, s, Rect2(-8.6, 0.8, 17.2, 3.0), gold, 1)
	_stroke(canvas, at + Vector2(-1.8, -8.2) * s, at + Vector2(-1.8, 8.2) * s, gold_edge, 0.7 * s)
	_stroke(canvas, at + Vector2(1.8, -8.2) * s, at + Vector2(1.8, 8.2) * s, gold_edge, 0.7 * s)
	# Bow loops on top of the lid.
	_stroke(canvas, at + Vector2(-0.5, -8.2) * s, at + Vector2(-5.4, -11.4) * s, gold, 2.5 * s)
	_stroke(canvas, at + Vector2(0.5, -8.2) * s, at + Vector2(5.4, -11.4) * s, gold, 2.5 * s)
	canvas.draw_circle(at + Vector2(0, -8.6) * s, 2.1 * s, gold, true, -1, true)
	canvas.draw_circle(at + Vector2(0, -8.6) * s, 0.9 * s, gold_edge, true, -1, true)


static func _garden(canvas, at: Vector2, s: float, fade: float) -> void:
	_stroke(canvas, at + Vector2(0, 9) * s, at, _c(Color("628449"), fade), 2.2 * s)
	_shape(canvas, at, s, [Vector2(0, 6), Vector2(8, 1), Vector2(6, 7), Vector2(1, 8)], _c(Color("78a35a"), fade))
	for i in 5:
		canvas.draw_circle(at + (Vector2(0, -4) + Vector2.from_angle(i * TAU / 5 - PI * 0.5) * 4.6) * s, 3.1 * s, _c(Color("c9617c"), fade), true, -1, true)
	canvas.draw_circle(at + Vector2(0, -4) * s, 2.5 * s, _c(Color("f8d17b"), fade), true, -1, true)


static func _house(canvas, at: Vector2, s: float, fade: float) -> void:
	_icon_tile(canvas, at, s, Rect2(-8.5, -2.5, 17, 11.8), _c(Color("e5b782"), fade), 1)
	_shape(canvas, at, s, [Vector2(-10.8, -2), Vector2(0, -11), Vector2(10.8, -2)], _c(Color("b76450"), fade))
	_icon_tile(canvas, at, s, Rect2(-2.8, 2, 5.6, 7.4), _c(Color("90654e"), fade), 1)
	_icon_tile(canvas, at, s, Rect2(3.8, 0.6, 3.4, 3.4), _c(Color("6e969e"), fade), 1)


static func _observatory(canvas, at: Vector2, s: float, fade: float) -> void:
	var wall := _c(Color("eee6d3"), fade)
	var wall_shade := _c(Color("d6ccb7"), fade)
	var wall_edge := _c(Color("b3aa98"), fade)
	var stone := _c(Color("b3aa98"), fade)
	var cornice := _c(Color("c9b896"), fade)
	var dome := _c(Color("6f93a3"), fade)
	var dome_shade := _c(Color("5c7d8c"), fade)
	var slit := _c(Color("2e3d47"), fade)
	var door := _c(Color("80644f"), fade)
	var cream := _c(Color("f4ecd8"), fade)
	var brass := _c(Color("c99a4b"), fade)
	var glass := _c(Color("86b8c1"), fade)
	# Round white tower body with subtle right-side shading and contour so it reads on the cream cloud.
	_icon_tile(canvas, at, s, Rect2(-7.0, -2.0, 14.0, 9.6), wall, 2)
	_shape(canvas, at, s, [Vector2(2.2, -1.6), Vector2(6.8, -1.6), Vector2(6.8, 6.2), Vector2(2.2, 6.2)], wall_shade)
	_stroke(canvas, at + Vector2(-6.7, -1.5) * s, at + Vector2(-6.7, 6.2) * s, wall_edge, 0.9 * s)
	_stroke(canvas, at + Vector2(6.7, -1.5) * s, at + Vector2(6.7, 6.2) * s, wall_edge, 0.9 * s)
	# Stone base band.
	_icon_tile(canvas, at, s, Rect2(-7.4, 5.8, 14.8, 3.6), stone, 1)
	# Dome hemisphere (blue-grey, darker on the right side).
	var dome_pts: Array = []
	var dome_shade_pts: Array = []
	var dome_c := Vector2(0.0, -1.8)
	var rx := 8.0
	var ry := 7.6
	for i in 19:
		var a := lerpf(PI, TAU, float(i) / 18.0)
		dome_pts.append(dome_c + Vector2(cos(a) * rx, sin(a) * ry))
	_shape(canvas, at, s, dome_pts, dome)
	for i in 8:
		var a := lerpf(-0.95, 0.0, float(i) / 7.0)
		dome_shade_pts.append(dome_c + Vector2(cos(a) * rx, sin(a) * ry))
	dome_shade_pts.append(dome_c + Vector2(2.4, 0.0))
	dome_shade_pts.append(dome_c + Vector2(0.8, -ry * 0.85))
	_shape(canvas, at, s, dome_shade_pts, dome_shade)
	# Open dome slit (slightly off-centre so the silhouette is unmistakable).
	_shape(canvas, at, s, [
		Vector2(-1.4, -1.8), Vector2(1.4, -1.8),
		Vector2(1.0, -6.2), Vector2(0.2, -9.2),
		Vector2(-0.8, -9.0), Vector2(-1.5, -5.8),
	], slit)
	# Small protruding telescope with dark edge and brass tip.
	var scope_from := at + Vector2(-0.2, -5.6) * s
	var scope_to := at + Vector2(5.0, -10.8) * s
	_stroke(canvas, scope_from, scope_to, slit, 3.0 * s)
	_stroke(canvas, scope_from, scope_to, cream, 1.5 * s)
	canvas.draw_circle(scope_to, 1.35 * s, brass, true, -1, true)
	# Cornice ring under the dome.
	_icon_tile(canvas, at, s, Rect2(-8.6, -2.9, 17.2, 2.3), cornice, 1)
	# Arched wooden door and two tiny porthole windows.
	_icon_tile(canvas, at, s, Rect2(-2.0, 3.0, 4.0, 6.4), door, 1)
	for px in [-3.9, 3.9]:
		canvas.draw_circle(at + Vector2(px, 1.1) * s, 1.6 * s, wall_edge, true, -1, true)
		canvas.draw_circle(at + Vector2(px, 1.1) * s, 1.2 * s, glass, true, -1, true)


static func _slide(canvas, at: Vector2, s: float, fade: float) -> void:
	var wood := _c(Color("87674f"), fade)
	for x in [-8, -4]:
		_stroke(canvas, at + Vector2(x, -3) * s, at + Vector2(x, 8) * s, wood, 1.5 * s)
	_stroke(canvas, at + Vector2(-8, 1) * s, at + Vector2(-4, 1) * s, wood, 1.2 * s)
	_stroke(canvas, at + Vector2(-8, 4.5) * s, at + Vector2(-4, 4.5) * s, wood, 1.2 * s)
	_shape(canvas, at, s, [Vector2(-10, -3), Vector2(-6, -8.5), Vector2(-2, -3)], _c(Color("568795"), fade))
	var slide := PackedVector2Array([at + Vector2(-4, -2) * s, at + Vector2(1, 0) * s, at + Vector2(6, 6) * s, at + Vector2(10, 7) * s])
	canvas.draw_polyline(slide, _c(Color("a96843"), fade), 4.5 * s, true)
	canvas.draw_polyline(slide, _c(Color("f1c368"), fade), 2.45 * s, true)


static func _vehicle(canvas, at: Vector2, s: float, kind: String, fade: float) -> void:
	if kind.begins_with("bus"):
		_icon_tile(canvas, at, s, Rect2(-11, -8, 22, 15), _c(Color("965c44"), fade), 4)
		_icon_tile(canvas, at, s, Rect2(-10, -7, 20, 11), _c(Color("cd925e"), fade), 3)
		for x in [-8.1, -2.4, 3.3]:
			_icon_tile(canvas, at, s, Rect2(x, -5.2, 4.9, 5.8), _c(Color("fff0d4"), fade), 1)
		_wheel(canvas, at + Vector2(-6, 6.2) * s, 2.8 * s, fade)
		_wheel(canvas, at + Vector2(6.5, 6.2) * s, 2.8 * s, fade)
	elif kind.begins_with("trip"):
		_icon_tile(canvas, at, s, Rect2(-10, 3, 21, 3.5), _c(Color("785e4d"), fade), 1)
		_icon_tile(canvas, at, s, Rect2(-9.5, -9, 9.5, 13), _c(Color("bf795d"), fade), 2)
		_icon_tile(canvas, at, s, Rect2(-11, -10, 12, 2.7), _c(Color("895b48"), fade), 1)
		_icon_tile(canvas, at, s, Rect2(-7.4, -6.6, 5, 5), _c(Color("fff0d4"), fade), 1)
		_icon_tile(canvas, at, s, Rect2(-0.7, -4, 10.9, 8), _c(Color("af694e"), fade), 3)
		_icon_tile(canvas, at, s, Rect2(5.4, -8.2, 3, 5.6), _c(Color("895b48"), fade), 1)
		_wheel(canvas, at + Vector2(-5, 5.4) * s, 3.5 * s, fade)
		_wheel(canvas, at + Vector2(5.8, 6) * s, 2.65 * s, fade)
	else:
		_shape(canvas, at, s, [Vector2(-11.4, 4), Vector2(11.4, 4), Vector2(6, 9), Vector2(-6.5, 9)], _c(Color("955a43"), fade))
		_stroke(canvas, at + Vector2(-2, 4.8) * s, at + Vector2(-2, -9.5) * s, _c(INK, fade), 1.4 * s)
		_shape(canvas, at, s, [Vector2(-0.7, -9), Vector2(8.4, 2.3), Vector2(-0.7, 2.3)], _c(Color("d39c69"), fade))
		_shape(canvas, at, s, [Vector2(-3.5, -4.9), Vector2(-3.5, 2.3), Vector2(-9.5, 2.3)], _c(Color("e9c387"), fade))


static func _car(canvas, at: Vector2, s: float, fade: float) -> void:
	var paint := _c(Color("d66b4e"), fade)
	_shape(canvas, at, s, [Vector2(-7.5, -1.5), Vector2(-4.2, -9), Vector2(4, -9), Vector2(8.2, -1.5)], paint)
	_icon_tile(canvas, at, s, Rect2(-12, -2, 24, 8), paint, 3)
	_shape(canvas, at, s, [Vector2(-5, -2), Vector2(-3, -7), Vector2(-0.6, -7), Vector2(-0.6, -2)], _c(Color("fff0d4"), fade))
	_shape(canvas, at, s, [Vector2(0.8, -2), Vector2(0.8, -7), Vector2(3, -7), Vector2(5.8, -2)], _c(Color("fff0d4"), fade))
	_wheel(canvas, at + Vector2(-6.5, 6) * s, 3.2 * s, fade)
	_wheel(canvas, at + Vector2(6.5, 6) * s, 3.2 * s, fade)


static func _wheel(canvas, at: Vector2, radius: float, fade: float) -> void:
	canvas.draw_circle(at, radius, _c(Color("59463d"), fade), true, -1, true)
	canvas.draw_circle(at, radius * 0.43, _c(Color("d8b994"), fade), true, -1, true)


static func _tile(canvas, rect: Rect2, fill: Color, radius: int, edge := Color.TRANSPARENT, offset := Vector2.ZERO) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.corner_detail = 12
	style.anti_aliasing = true
	if edge.a > 0:
		style.set_border_width_all(1)
		style.border_color = edge
	canvas.draw_style_box(style, Rect2(rect.position + offset, rect.size))


static func _icon_tile(canvas, at: Vector2, s: float, rect: Rect2, fill: Color, radius: int) -> void:
	_tile(canvas, Rect2(at + rect.position * s, rect.size * s), fill, radius)


static func _shape(canvas, at: Vector2, s: float, points: Array, fill: Color) -> void:
	var scaled := PackedVector2Array()
	for point: Vector2 in points:
		scaled.append(at + point * s)
	canvas.draw_colored_polygon(scaled, fill)
