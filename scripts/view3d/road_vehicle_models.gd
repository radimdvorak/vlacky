extends RefCounted
## Rounded wooden-toy builders for the long road vehicles (truck and bus).
## Bodies are painted beechwood toys: one side profile with cut-out wheel
## arches, extruded across the vehicle with an elliptical fillet, so nose,
## tail and roof are pillowy and shade without seams.
##
## All geometry goes through `_tri`, which orders every triangle to be
## front-facing (clockwise from outside, so its cross product points inward)
## against its outward normals. That matters here: the shared vertex material
## has CULL_DISABLED and Godot flips the normal of a back-facing triangle,
## which turns a wrongly wound face dark and gives it shadow acne.
##
## Only the player colour, its darkened(0.25) trim and fixed colours are
## used, so world_view._recoloured keeps one shared template per kind.
## Fixed anchors (model units, +X front): body X +-0.58, lamps to +-0.595,
## Z +-0.265 including mirrors, truck top 0.87 (winter snow 0.92), bus top
## 1.0, wheels radius 0.11 at X +-0.371, Y 0.13, Z +-0.23, truck deck 0.48
## with both crate footprints clear above it and rails at most 0.57, bus
## floor 0.38 with seats at X +-0.24 behind open window bays.
## The bus has a second body with an open doorway (`build_bus_open`) and two
## separate door leaves, used only while its doors move or stand open.
## Triangle ceilings per vehicle, snow included: 3000 / 900 / 250 at LOD 0-2.
## LOD 1 keeps the silhouette, arches and glass with flat trim; LOD 2 has its
## own few-point bodies (`_truck_far`, `_bus_far`).
const BED_HEIGHT := 0.48
const AXLE_X := 0.371
const AXLE_Y := 0.13
const WHEEL_Z := 0.23
const ARCH_RADIUS := 0.14
## Half width of the painted bodies; trim and hubcaps reach Z +-0.265.
const HALF := 0.245
## Inner face of the bus side walls.
const INNER := 0.215
## Front of the painted bodies; the tail is at -NOSE.
const NOSE := 0.565
const FLOOR := 0.38
const DARK := Color("333d3a")
const TYRE := Color("444d4b")
const CREAM := Color("eee7cb")
const FRAME := Color("3a4a52")
const GLASS := Color("88b6c4")
const WOOD := Color("ce9b68")
const GROOVE := Color("ad794d")
const LIGHT := Color("fff1c0")
const TAIL := Color("cf6153")
const SNOW := Color("f5fcff")
## Cosine of the sharpest turn that is still shaded as one smooth surface.
const CREASE := 0.62
## Body edges up to this deep are a single bevel.
const CRISP := 0.012
var view
var _lod := 0
## The driven vehicle: a body without its front wheels, which are separate models.
var steerable := false
## Triangles collected per colour until `_flush`: [vertices, normals].
var _batches: Dictionary = {}


func _init(renderer = null) -> void:
	view = renderer


func _season_winter() -> bool:
	return view != null and String(view.get("season")) == "winter"


# --- Mesh building blocks -------------------------------------------------

func _tri(color: Color, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	var cross := (b - a).cross(c - a)
	if cross.length_squared() < 1e-14: return
	if not _batches.has(color): _batches[color] = [PackedVector3Array(), PackedVector3Array()]
	var batch: Array = _batches[color]
	var inward := cross.dot(na + nb + nc) < 0.0
	batch[0].append_array([a, b, c] if inward else [a, c, b])
	batch[1].append_array([na, nb, nc] if inward else [na, nc, nb])


func _quad(color: Color, points: Array, normals: Array) -> void:
	_tri(color, points[0], points[1], points[2], normals[0], normals[1], normals[2])
	_tri(color, points[0], points[2], points[3], normals[0], normals[2], normals[3])


## One MeshInstance3D per colour; `pack_meshes` merges them with the wheels.
func _flush(parent: Node3D) -> void:
	for color in _batches:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var batch: Array = _batches[color]
		for i in batch[0].size():
			surface.set_normal(batch[1][i])
			surface.add_vertex(batch[0][i])
		surface.index()
		var node := MeshInstance3D.new()
		node.mesh = surface.commit()
		node.material_override = view.material(color)
		parent.add_child(node)
	_batches.clear()


## A box with one bevel. Normals stay flat on the faces and turn only over the
## bevel, which reads as a rounded edge for 44 triangles. Slivers and the far
## levels skip the bevel (12 triangles).
func _soft_box(centre: Vector3, size: Vector3, bevel: float, color: Color) -> void:
	var half := size * 0.5
	if _lod > 0: bevel = 0.0
	bevel = minf(bevel, minf(half.x, minf(half.y, half.z)) * 0.9)
	var inner := half - Vector3.ONE * bevel
	# The corner of the face along `axis` in the octant `signs`.
	var at := func(axis: int, signs: Vector3) -> Vector3:
		var point := inner * signs
		point[axis] = half[axis] * signs[axis]
		return centre + point
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = side
			var face: Array = []
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var signs := Vector3.ZERO
				signs[axis] = side
				signs[u] = corner.x
				signs[v] = corner.y
				face.append(at.call(axis, signs))
			_quad(color, face, [normal, normal, normal, normal])
			if bevel <= 0.0: continue
			# The four bevels along `v`, between the faces of `axis` and `u`.
			for other in [-1.0, 1.0]:
				var turned := Vector3.ZERO
				turned[u] = other
				var low := normal + turned
				var high := low
				low[v] = -1.0
				high[v] = 1.0
				_quad(color, [at.call(axis, low), at.call(axis, high), at.call(u, high), at.call(u, low)], [normal, normal, turned, turned])
	if bevel <= 0.0: return
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var signs := Vector3(x, y, z)
				_tri(color, at.call(0, signs), at.call(1, signs), at.call(2, signs), Vector3(x, 0, 0), Vector3(0, y, 0), Vector3(0, 0, z))


## A turned (lathe) shape around `axis`: `profile` lists (radius, height) from
## the outer edge to the middle, facing along +axis.
func _lathe(centre: Vector3, axis: Vector3, profile: Array, segments: int, color: Color) -> void:
	# Starts at the top like a CylinderMesh laid on its side, so a turned tyre
	# shoulder meets its tyre vertex to vertex. The axis is horizontal.
	var u := Vector3.UP
	var v := axis.cross(u)
	var slopes: Array[Vector2] = []
	for i in profile.size() - 1:
		var step: Vector2 = profile[i + 1] - profile[i]
		slopes.append(Vector2(step.y, -step.x).normalized())
	for i in slopes.size():
		var start := slopes[i]
		var end := slopes[i]
		if i > 0 and slopes[i].dot(slopes[i - 1]) > CREASE: start = (slopes[i] + slopes[i - 1]).normalized()
		if i + 1 < slopes.size() and slopes[i].dot(slopes[i + 1]) > CREASE: end = (slopes[i] + slopes[i + 1]).normalized()
		if profile[i + 1].x < 0.0001: end = Vector2(0, 1)
		for s in segments:
			var points: Array = []
			var normals: Array = []
			for corner in [[s, 0], [s + 1, 0], [s + 1, 1], [s, 1]]:
				var angle: float = TAU * corner[0] / segments
				var radial := u * cos(angle) + v * sin(angle)
				var ring: Vector2 = profile[i + corner[1]]
				var slope: Vector2 = start if corner[1] == 0 else end
				points.append(centre + radial * ring.x + axis * ring.y)
				normals.append((radial * slope.x + axis * slope.y).normalized())
			_quad(color, points, normals)


## A skin over parallel rows of points (all the same length), smooth except at
## sharp turns. `up` is an outward direction at the middle of row `up_row`.
func _skin(rows: Array, closed: bool, color: Color, up_row: int, up: Vector3) -> void:
	var count: int = rows[0].size()
	var last := count if closed else count - 1
	var along := func(row: int, i: int, segment: int) -> Vector3:
		var line: PackedVector3Array = rows[row]
		var own := (line[(segment + 1) % count] - line[segment]).normalized()
		var other := segment - 1 if i == segment else segment + 1
		if closed: other = posmod(other, count)
		elif other < 0 or other >= last: return own
		var next := (line[(other + 1) % count] - line[other]).normalized()
		return (own + next).normalized() if own.dot(next) > CREASE else own
	var across := func(row: int, i: int, band: int) -> Vector3:
		var own: Vector3 = (rows[band + 1][i] - rows[band][i]).normalized()
		var other := band - 1 if row == band else band + 1
		if other < 0 or other >= rows.size() - 1: return own
		var next: Vector3 = (rows[other + 1][i] - rows[other][i]).normalized()
		return (own + next).normalized() if own.dot(next) > CREASE else own
	var middle := last / 2
	var up_band := mini(up_row, rows.size() - 2)
	var way := 1.0 if along.call(up_row, middle, middle).cross(across.call(up_row, middle, up_band)).dot(up) > 0.0 else -1.0
	for band in rows.size() - 1:
		for segment in last:
			var next := (segment + 1) % count
			var points: Array = []
			var normals: Array = []
			for corner in [[band, segment, segment], [band, next, segment + 1], [band + 1, next, segment + 1], [band + 1, segment, segment]]:
				points.append(rows[corner[0]][corner[1]])
				normals.append(way * along.call(corner[0], corner[2], segment).cross(across.call(corner[0], corner[1], band)).normalized())
			_quad(color, points, normals)


# --- Profiles -------------------------------------------------------------

## Rounds a polygon: every entry is [x, y, reach, ...], where `reach` is how far
## along both edges the corner is cut. Further values are copied to its points;
## a body's inset and depth blend towards those of a neighbouring sharp point.
func _rounded(corners: Array, quality: int) -> Array:
	var result: Array = []
	for i in corners.size():
		var entry: Array = corners[i]
		var at := Vector2(entry[0], entry[1])
		if entry[2] <= 0.0:
			result.append([at] + entry.slice(3))
			continue
		var before: Array = corners[i - 1]
		var after: Array = corners[(i + 1) % corners.size()]
		var start: Vector2 = at.move_toward(Vector2(before[0], before[1]), entry[2])
		var end: Vector2 = at.move_toward(Vector2(after[0], after[1]), entry[2])
		# A true arc: its even radius leaves the most room for the inset.
		var turn := (at - start).angle_to(end - at)
		var centre := start + (at - start).orthogonal() * (-1.0 / tan(turn * 0.5))
		var steps := maxi(1, ceili(absf(turn) / (PI * 0.5) * quality - 0.01))
		if entry[2] > 0.08: steps = quality  # A wide shallow crown would show its few facets.
		for step in steps + 1:
			var t := float(step) / steps
			var point: Array = [centre + (start - centre).rotated(turn * t)] + entry.slice(3)
			for value in ([1, 2] if point.size() > 2 else []):
				var first: float = before[value + 2] if before[2] <= 0.0 else entry[value + 2]
				var second: float = after[value + 2] if after[2] <= 0.0 else entry[value + 2]
				point[value] = lerpf(lerpf(first, entry[value + 2], t), lerpf(entry[value + 2], second, t), t)
			result.append(point)
	return result


func _outline(corners: Array, reach: float, quality: int) -> PackedVector2Array:
	var entries: Array = []
	for corner in corners: entries.append([corner[0], corner[1], corner[2] if corner.size() > 2 else reach])
	var result := PackedVector2Array()
	for point in _rounded(entries, quality): result.append(point[0])
	return result


func _rect(x0: float, x1: float, y0: float, y1: float, reach: float, quality: int) -> PackedVector2Array:
	return _outline([[x0, y0], [x1, y0], [x1, y1], [x0, y1]], reach, quality)


## Moves a counter-clockwise outline outward (or inward for a negative reach).
func _offset(polygon: PackedVector2Array, reach: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in polygon.size():
		result.append(polygon[i] + _miter(polygon, i) * reach)
	return result


func _edge_normal(polygon: PackedVector2Array, i: int) -> Vector2:
	var edge := polygon[(i + 1) % polygon.size()] - polygon[posmod(i, polygon.size())]
	return Vector2(edge.y, -edge.x).normalized()


func _miter(polygon: PackedVector2Array, i: int) -> Vector2:
	var before := _edge_normal(polygon, i - 1)
	var sum := (before + _edge_normal(polygon, i)).normalized()
	return sum / maxf(0.5, sum.dot(before))


## Fills an outline with holes. The outline is cut into strips through the
## middle of every hole, so each strip is a plain (concave) polygon that
## Geometry2D.triangulate_polygon handles; never a fan.
func _fill(outline: PackedVector2Array, holes: Array) -> PackedVector2Array:
	var pieces: Array = [outline]
	if not holes.is_empty():
		pieces = []
		var cuts := [-9.0]
		for hole in holes:
			var box := Rect2(hole[0], Vector2.ZERO)
			for point in hole: box = box.expand(point)
			cuts.append(box.get_center().x)
		cuts.append(9.0)
		cuts.sort()
		for i in cuts.size() - 1:
			var strip := PackedVector2Array([Vector2(cuts[i], -9), Vector2(cuts[i + 1], -9), Vector2(cuts[i + 1], 9), Vector2(cuts[i], 9)])
			var parts: Array = Geometry2D.intersect_polygons(outline, strip)
			for hole in holes:
				var rest: Array = []
				for part in parts: rest.append_array(Geometry2D.clip_polygons(part, hole))
				parts = rest
			pieces.append_array(parts)
	var result := PackedVector2Array()
	for piece in pieces:
		var indices := Geometry2D.triangulate_polygon(piece)
		if indices.is_empty(): push_error("A road vehicle outline crosses itself.")
		for index in indices: result.append(piece[index])
	return result


## Flat faces from `_fill` on the plane origin + u, v with a constant normal.
func _plate(triangles: PackedVector2Array, origin: Vector3, u: Vector3, v: Vector3, normal: Vector3, color: Color) -> void:
	for i in range(0, triangles.size(), 3):
		_tri(color, origin + u * triangles[i].x + v * triangles[i].y, origin + u * triangles[i + 1].x + v * triangles[i + 1].y, origin + u * triangles[i + 2].x + v * triangles[i + 2].y, normal, normal, normal)


## Extrudes a counter-clockwise XY profile to Z +-half. Every profile point is
## [position, inset, depth, colour]: over the last `depth` of the width the
## outline draws in by `inset` (less than the radius of a rounded corner, or
## the side would cross itself) along a quarter ellipse, so one body can have a
## domed roof, a rounded nose and crisp wheel arches. The colour is that of the
## band to the next point. `holes` lists the openings of the street side (-Z)
## and of the platform side (+Z).
func _body(profile: Array, half: float, steps: int, side_color: Color, holes: Array = [[], []]) -> void:
	var count := profile.size()
	var outline := PackedVector2Array()
	for point in profile: outline.append(point[0])
	var inset := PackedVector2Array()
	for i in count: inset.append(outline[i] - _miter(outline, i) * profile[i][1])
	var layers: Array = []
	for i in steps + 1: layers.append([-1.0, PI * 0.5 * (steps - i) / steps])
	for i in steps + 1: layers.append([1.0, PI * 0.5 * i / steps])
	var place := func(layer: Array, i: int) -> Vector3:
		var flat := outline[i].lerp(inset[i], 1.0 - cos(layer[1]))
		return Vector3(flat.x, flat.y, layer[0] * (half - profile[i][2] * (1.0 - sin(layer[1]))))
	var facing := func(layer: Array, i: int, edge: int) -> Vector3:
		var own := _edge_normal(outline, edge)
		var other := _edge_normal(outline, edge - 1 if i == edge else edge + 1)
		if own.dot(other) > CREASE: own = (own + other).normalized()
		var entry: Array = profile[i % count]
		var out := own * cos(layer[1]) * maxf(entry[2], 0.001)
		return Vector3(out.x, out.y, layer[0] * sin(layer[1]) * maxf(entry[1], 0.001)).normalized()
	# Crisp edges (wheel arches, the deck) get one bevel step instead of all.
	var crisp := [layers[0], layers[steps], layers[steps + 1], layers[-1]]
	for i in count:
		var next := (i + 1) % count
		var used: Array = crisp if maxf(profile[i][2], profile[next][2]) <= CRISP else layers
		for band in used.size() - 1:
			var a: Array = used[band]
			var b: Array = used[band + 1]
			_quad(profile[i][3], [place.call(a, i), place.call(a, next), place.call(b, next), place.call(b, i)],
				[facing.call(a, i, i), facing.call(a, i + 1, i), facing.call(b, i + 1, i), facing.call(b, i, i)])
	for side in 2:
		var z := side * 2.0 - 1.0
		_plate(_fill(inset, holes[side]), Vector3(0, 0, z * half), Vector3.RIGHT, Vector3.UP, Vector3(0, 0, z), side_color)


## An outline on the side `z` as seen from outside (its X axis runs forward on
## the platform side +Z and backward on the street side).
func _facing_side(polygon: PackedVector2Array, z: float) -> PackedVector2Array:
	if z > 0.0: return polygon
	var result := PackedVector2Array()
	for i in polygon.size(): result.append(polygon[polygon.size() - 1 - i] * Vector2(-1, 1))
	return result


## Rows of an outline at given [outline offset, height above the plane].
func _rings(polygon: PackedVector2Array, steps: Array, origin: Vector3, u: Vector3, v: Vector3) -> Array:
	var normal := u.cross(v)
	var rows: Array = []
	for step in steps:
		var row := PackedVector3Array()
		for point in _offset(polygon, step[0]): row.append(origin + u * point.x + v * point.y + normal * step[1])
		rows.append(row)
	return rows


## Inset glass (or a grille plate): a raised rounded lip around a sunk pane.
func _panel(polygon: PackedVector2Array, origin: Vector3, u: Vector3, v: Vector3, frame: Color, pane: Color, lip := 0.011, height := 0.007) -> void:
	var normal := u.cross(v)
	if _lod > 0:
		_plate(_fill(_offset(polygon, lip * 0.7), []), origin + normal * 0.003, u, v, normal, frame)
		_plate(_fill(polygon, []), origin + normal * 0.006, u, v, normal, pane)
		return
	var steps := [[lip, -0.003], [lip * 0.35, height], [-0.002, 0.0025]]
	_skin(_rings(polygon, steps, origin, u, v), true, frame, 1, normal)
	_plate(_fill(_offset(polygon, -0.002), []), origin + normal * 0.0025, u, v, normal, pane)


## A flat painted rectangle just above a surface, for the reduced levels.
func _mark(x0: float, x1: float, y0: float, y1: float, origin: Vector3, u: Vector3, v: Vector3, color: Color) -> void:
	var normal := u.cross(v)
	var points: Array = []
	for corner in [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]: points.append(origin + u * corner.x + v * corner.y + normal * 0.004)
	_quad(color, points, [normal, normal, normal, normal])


# --- Shared vehicle parts -------------------------------------------------

func _quality(values: Array) -> int:
	return values[_lod]


## One wheel. The tyre stays a CylinderMesh child at Y 0.13 before packing, so
## the bridge-height checks still find the axles; a turned shoulder and a domed
## cream hubcap finish its outer face inside Z +-0.265.
func _wheel(parent: Node3D, x: float, side: float, closed := false) -> void:
	var segments := _quality([14, 10, 6])
	var tyre: MeshInstance3D = view.cylinder(parent, 0.11, 0.046, Vector3(x, AXLE_Y, side * WHEEL_Z), TYRE)
	tyre.mesh.radial_segments = segments
	tyre.mesh.rings = 0
	# The turned shoulder covers the outer end and the body hides the inner one.
	tyre.mesh.cap_top = _lod == 2 and side > 0.0 or closed and side < 0.0
	tyre.mesh.cap_bottom = _lod == 2 and side < 0.0 or closed and side > 0.0
	tyre.rotation.x = PI * 0.5
	var centre := Vector3(x, AXLE_Y, 0.0)
	var axis := Vector3(0, 0, side)
	if _lod == 2:
		_mark(-0.045, 0.045, -0.045, 0.045, centre + axis * 0.253, Vector3(side, 0, 0), Vector3.UP, CREAM)
		return
	var shoulder := [Vector2(0.11, 0.253), Vector2(0.100, 0.2595), Vector2(0.056, 0.2595)]
	var hub := [Vector2(0.058, 0.258), Vector2(0.050, 0.2625), Vector2(0.0, 0.2645)]
	if _lod == 1:
		shoulder.remove_at(1)
		hub.remove_at(1)
	_lathe(centre, axis, shoulder, segments, TYRE)
	_lathe(centre, axis, hub, _quality([10, 8, 0]), CREAM)


## The right front wheel about its own middle, for steering; half a turn makes it
## the left one. Turned out of its arch it also shows its inner face.
func build_front_wheel(parent: Node3D, lod: int) -> void:
	_lod = clampi(lod, 0, 1)
	_wheel(parent, 0.0, 1.0, true)
	_flush(parent)
	for part in parent.get_children(): part.position -= Vector3(0, AXLE_Y, WHEEL_Z)


## Body profile entries of the underside with both wheel arches, from the rear
## to the front. The arch bands are the dark wheel wells.
func _underside(y: float, color: Color) -> Array:
	var result: Array = []
	var steps := _quality([9, 5, 0])
	var edge := 0.01 if _lod == 0 else 0.0
	for x in [-AXLE_X, AXLE_X]:
		var first := asin((y - AXLE_Y) / ARCH_RADIUS)
		for i in steps + 1:
			var angle := lerpf(PI - first, first, float(i) / steps)
			result.append([x + cos(angle) * ARCH_RADIUS, AXLE_Y + sin(angle) * ARCH_RADIUS, 0.0, edge, edge, DARK if i < steps else color])
	return result


## The raised mudguard lip around a wheel arch.
func _mudguard(x: float, side: float, color: Color) -> void:
	var steps := _quality([9, 5, 0])
	var rows: Array = []
	var section := [[0.168, HALF - 0.003], [0.163, 0.2545], [0.143, 0.2545], [0.138, HALF - 0.008]]
	if _lod == 1: section = [[0.166, HALF], [0.140, 0.2545]]
	for step in section:
		var row := PackedVector3Array()
		for i in steps + 1:
			var angle := lerpf(PI + 0.06, -0.06, float(i) / steps)
			row.append(Vector3(x + cos(angle) * step[0], AXLE_Y + sin(angle) * step[0], side * step[1]))
		rows.append(row)
	_skin(rows, false, color, 0, Vector3(0, 0, side))


func _running_gear(parent: Node3D, trim: Color) -> void:
	_soft_box(Vector3(0, 0.185, 0), Vector3(1.02, 0.20, 0.38), 0.0, DARK)
	for x in [-AXLE_X, AXLE_X]:
		for side in [-1.0, 1.0]:
			if x < 0.0 or not steerable: _wheel(parent, x, side)
			_mudguard(x, side, trim)


## A band along the plan outline of the body: `path` holds [position (x, z),
## outward direction, scale], `section` [reach outward, height].
func _band(path: Array, y: float, section: Array, color: Color) -> void:
	var rows: Array = []
	for step in section:
		var row := PackedVector3Array()
		for point in path:
			var flat: Vector2 = point[0] + point[1] * (step[0] * point[2] - 0.003)
			row.append(Vector3(flat.x, y + step[1] * lerpf(0.55, 1.0, point[2]), flat.y))
		rows.append(row)
	var middle: Array = path[(path.size() - 1) / 2]
	_skin(rows, false, color, section.size() / 2, Vector3(middle[1].x, 0, middle[1].y))


## Quarter turns of the plan outline round the body corner towards (sx, sz).
func _plan_corner(nose: float, radius: float, sx: float, sz: float, steps: int, from_side: bool) -> Array:
	var result: Array = []
	for i in steps + 1:
		var angle := PI * 0.5 * i / steps
		if from_side: angle = PI * 0.5 - angle
		var out := Vector2(cos(angle) * sx, sin(angle) * sz)
		result.append([Vector2(sx * (nose - radius), sz * (HALF - radius)) + out * radius, out, 1.0])
	return result


## A cream bumper hugging the nose (+1) or tail (-1) and both corners, thinning
## out where it meets the wheel arch.
func _bumper(nose: float, radius: float, sx: float) -> void:
	var steps := _quality([5, 2, 0])
	var path := _plan_corner(nose, radius, sx, 1.0, steps, true) + _plan_corner(nose, radius, sx, -1.0, steps, false)
	path[0][2] = 0.0
	path[-1][2] = 0.0
	var section: Array = []
	var parts := _quality([3, 2, 0])
	for i in parts + 1:
		var angle := lerpf(-PI * 0.5, PI * 0.5, float(i) / parts)
		section.append([cos(angle) * 0.017, sin(angle) * 0.031])
	_band(path, 0.198, section, CREAM)


func _lamps(nose: float) -> void:
	for z in [-0.17, 0.17]:
		if _lod == 1:
			_lathe(Vector3(nose, 0.37, z), Vector3.RIGHT, [Vector2(0.047, -0.008), Vector2(0.040, 0.012)], 8, FRAME)
			_lathe(Vector3(nose, 0.37, z), Vector3.RIGHT, [Vector2(0.040, 0.012), Vector2(0.0, 0.022)], 8, LIGHT)
		else:
			_lathe(Vector3(nose, 0.37, z), Vector3.RIGHT, [Vector2(0.047, -0.012), Vector2(0.047, 0.008), Vector2(0.036, 0.013)], 10, FRAME)
			_lathe(Vector3(nose, 0.37, z), Vector3.RIGHT, [Vector2(0.037, 0.008), Vector2(0.026, 0.018), Vector2(0.0, 0.023)], 10, LIGHT)
		if _lod == 1: _mark(z - 0.036, z + 0.036, 0.325, 0.395, Vector3(-nose - 0.012, 0, 0), Vector3.BACK, Vector3.UP, TAIL)
		else: _soft_box(Vector3(-nose - 0.006, 0.36, z), Vector3(0.03, 0.07, 0.075), 0.01, TAIL)


## Wheels, grille, lamps and bumpers of the far level as flat marks.
func _far_gear(parent: Node3D) -> void:
	_mark(-0.090, 0.090, 0.325, 0.400, Vector3(NOSE, 0, 0), Vector3(0, 0, -1), Vector3.UP, DARK)
	for x in [-AXLE_X, AXLE_X]:
		for side in [-1.0, 1.0]: _wheel(parent, x, side)
	for end in [-1.0, 1.0]:
		var origin := Vector3(end * NOSE, 0, 0)
		var u := Vector3(0, 0, -end)
		_mark(-0.205, 0.205, 0.168, 0.228, origin, u, Vector3.UP, CREAM)
		for z in [-0.17, 0.17]: _mark(z - 0.036, z + 0.036, 0.330, 0.405, origin, u, Vector3.UP, LIGHT if end > 0.0 else TAIL)


## Dark radiator with light slats on the nose.
func _grille(nose: float, y: float, size: Vector2) -> void:
	var plate := _rect(-size.x, size.x, y - size.y, y + size.y, minf(0.025, size.y * 0.8), _quality([3, 1, 1]))
	_panel(plate, Vector3(nose, 0, 0), Vector3(0, 0, -1), Vector3.UP, FRAME, DARK, 0.008, 0.007)
	if _lod == 0:
		for step in [-0.45, 0.0, 0.45]:
			_soft_box(Vector3(nose + 0.004, y + step * size.y, 0), Vector3(0.009, size.y * 0.2, size.x * 1.75), 0.0, Color("c2d5ce"))


# --- Truck ----------------------------------------------------------------

## The flatbed truck: a short tall cab and a low body carved from one block,
## with an open planked deck. Both live crate slots (X -0.38 and -0.04, base
## Y 0.48) stay clear: nothing rises above the bed inside their footprints.
func build_truck(parent: Node3D, color: Color, lod: int) -> void:
	_lod = lod
	if lod == 2:
		_truck_far(parent, color)
		return
	var trim := color.darkened(0.25)
	var corner := _quality([3, 2, 0])
	# [x, y, corner reach, inset, depth, colour], counter-clockwise from the
	# rear bottom. The windscreen is the straight run from (NOSE, 0.555) on.
	var profile: Array = [[-NOSE, 0.145, 0.0, 0.03, 0.045, color], [0.025 - NOSE, 0.12, 0.0, 0.015, 0.03, color]]
	profile.append_array(_underside(0.12, color))
	profile.append_array([
		[NOSE - 0.025, 0.12, 0.0, 0.015, 0.03, color],
		[NOSE, 0.145, 0.0, 0.03, 0.05, color],
		[NOSE, 0.215, 0.0, 0.05, 0.05, color],
		[NOSE, 0.555, 0.035, 0.05, 0.05, color],
		[0.490, 0.780, 0.0, 0.05, 0.05, color],
		[0.468, 0.846, 0.055, 0.050, 0.15, color],
		[0.320, 0.878, 0.081, 0.050, 0.17, color],
		[0.165, 0.848, 0.055, 0.050, 0.15, color],
		[0.165, 0.775, 0.0, 0.04, 0.04, color],
		[0.165, 0.445, 0.0, 0.012, 0.012, color],
		[0.015 - NOSE, 0.445, 0.0, 0.012, 0.03, color],
		[-NOSE, 0.40, 0.0, 0.045, 0.045, color],
		[-NOSE, 0.215, 0.0, 0.045, 0.045, color]])
	_body(_rounded(profile, corner), HALF, _quality([4, 1, 0]), color)
	_running_gear(parent, trim)
	_truck_deck(color, trim)
	# Glass: raked windscreen, side windows and a rear window over the headboard.
	var round_glass := _quality([3, 2, 0])
	var foot := Vector3(NOSE, 0.555, 0)
	var slope := (Vector3(0.490, 0.780, 0) - foot).normalized()
	_panel(_rect(-0.178, 0.178, 0.045, 0.232, 0.04, round_glass), foot, Vector3(0, 0, -1), slope, FRAME, GLASS)
	var window := _outline([[0.222, 0.592], [0.470, 0.592], [0.418, 0.768], [0.222, 0.768]], 0.035, round_glass)
	for side in [-1.0, 1.0]:
		_panel(_facing_side(window, side), Vector3(0, 0, side * HALF), Vector3(side, 0, 0), Vector3.UP, FRAME, GLASS)
		if _lod == 0:
			_soft_box(Vector3(0.262, 0.545, side * 0.248), Vector3(0.05, 0.014, 0.012), 0.0, CREAM)
			_soft_box(Vector3(0.500, 0.672, side * 0.2520), Vector3(0.026, 0.066, 0.025), 0.009, trim)
	_panel(_rect(-0.145, 0.145, 0.640, 0.765, 0.03, 2), Vector3(0.165, 0, 0), Vector3(0, 0, 1), Vector3.UP, FRAME, GLASS)
	_grille(NOSE, 0.375, Vector2(0.095, 0.048))
	_lamps(NOSE)
	for direction in [-1.0, 1.0]: _bumper(NOSE, 0.05 if direction > 0.0 else 0.045, direction)
	if _season_winter():
		var snow := [
			[0.195, 0.800, 0.0, 0.005, 0.02, SNOW], [0.462, 0.800, 0.0, 0.005, 0.02, SNOW],
			[0.452, 0.880, 0.035, 0.03, 0.10, SNOW], [0.320, 0.922, 0.081, 0.030, 0.16, SNOW], [0.185, 0.884, 0.035, 0.03, 0.10, SNOW]]
		_body(_rounded(snow, _quality([2, 1, 0])), 0.205, _quality([2, 1, 0]), SNOW)
	_flush(parent)


## Planks at BED_HEIGHT, low boarded sides with stakes, tailgate and headboard.
func _truck_deck(color: Color, trim: Color) -> void:
	const REAR := -0.562
	const FRONT := 0.160
	var middle := (REAR + FRONT) * 0.5
	var length := FRONT - REAR
	_soft_box(Vector3(middle, 0.456, 0), Vector3(length - 0.006, 0.036, 0.468), 0.0, GROOVE)
	if _lod == 1:
		_soft_box(Vector3(middle, BED_HEIGHT - 0.01, 0), Vector3(length - 0.03, 0.02, 0.42), 0.0, WOOD)
	else:
		for i in 4:
			_soft_box(Vector3(middle, BED_HEIGHT - 0.01, (i - 1.5) * 0.106), Vector3(length - 0.03, 0.02, 0.0995), 0.0, WOOD)
	var boards := [[0.502, 0.0445], [0.5465, 0.0445]] if _lod == 0 else [[0.525, 0.086]]
	for board in boards:
		for side in [-1.0, 1.0]: _soft_box(Vector3(middle, board[0], side * 0.2265), Vector3(length - 0.02, board[1], 0.020), 0.007, WOOD)
		_soft_box(Vector3(REAR + 0.012, board[0], 0), Vector3(0.020, board[1], 0.43), 0.007, WOOD)
	if _lod == 0:
		for side in [-1.0, 1.0]:
			for x in [REAR + 0.016, -0.210, 0.135]:
				_soft_box(Vector3(x, 0.508, side * 0.2415), Vector3(0.030, 0.122, 0.018), 0.006, color)
	# Headboard between the front crate (ends X 0.111) and the cab.
	_soft_box(Vector3(0.140, 0.540, 0), Vector3(0.022, 0.118, 0.43), 0.0, WOOD)
	_soft_box(Vector3(0.140, 0.607, 0), Vector3(0.028, 0.024, 0.462), 0.009, trim)


## The truck at a few dozen pixels: cab, roof and the wooden deck between low
## boards. The deck is the top of the body itself, painted as wood.
func _truck_far(parent: Node3D, color: Color) -> void:
	_body([
		[[-NOSE, 0.12], 0.03, 0.045, color], [[NOSE, 0.12], 0.03, 0.05, color], [[NOSE, 0.555], 0.045, 0.05, color],
		[[0.480, 0.815], 0.045, 0.10, color], [[0.420, 0.860], 0.045, 0.15, color], [[0.225, 0.862], 0.045, 0.15, color],
		[[0.167, 0.805], 0.040, 0.06, color], [[0.165, BED_HEIGHT], 0.012, 0.012, WOOD], [[-NOSE, BED_HEIGHT], 0.030, 0.045, color]].map(_at), HALF, 1, color)
	_far_gear(parent)
	for side in [-1.0, 1.0]: _soft_box(Vector3(-0.200, 0.512, side * 0.2265), Vector3(0.720, 0.112, 0.034), 0.0, WOOD)
	_soft_box(Vector3(-0.550, 0.512, 0), Vector3(0.022, 0.112, 0.43), 0.0, WOOD)
	var slope := Vector3(-0.085, 0.260, 0).normalized()
	_mark(-0.176, 0.176, 0.042, 0.232, Vector3(NOSE, 0.555, 0), Vector3(0, 0, -1), slope, GLASS)
	_mark(-0.145, 0.145, 0.590, 0.765, Vector3(0.165, 0, 0), Vector3(0, 0, 1), Vector3.UP, GLASS)
	for side in [-1.0, 1.0]:
		var x := [0.224, 0.442] if side > 0.0 else [-0.442, -0.224]
		_mark(x[0], x[1], 0.594, 0.766, Vector3(0, 0, side * HALF), Vector3(side, 0, 0), Vector3.UP, GLASS)
	if _season_winter():
		_body([[[0.195, 0.810], 0.0, 0.02, SNOW], [[0.462, 0.810], 0.0, 0.02, SNOW], [[0.430, 0.908], 0.03, 0.12, SNOW], [[0.215, 0.908], 0.03, 0.12, SNOW]].map(_at), 0.205, 1, SNOW)
	_flush(parent)


## A written-out body point [[x, y], inset, depth, colour] with its position.
func _at(entry: Array) -> Array:
	return [Vector2(entry[0][0], entry[0][1])] + entry.slice(1)


# --- Bus ------------------------------------------------------------------

## The bus: one long loaf with a domed cream roof and two open window bays per
## side, in front of the seats (X +-0.24, floor Y 0.38). On the platform side
## the full-height door takes the place between them. The bays have no panes
## (one surface, one draw call), so the passengers stay visible.
func build_bus(parent: Node3D, color: Color, lod: int) -> void:
	_lod = lod
	if lod == 2: _bus_far(parent, color)
	else: _bus_near(parent, color, false)


## The same bus with a real doorway on the platform side instead of the closed
## door; the leaves are separate models. Only LOD 0 and 1.
func build_bus_open(parent: Node3D, color: Color, lod: int) -> void:
	_lod = clampi(lod, 0, 1)
	_bus_near(parent, color, true)


func _bus_near(parent: Node3D, color: Color, open: bool) -> void:
	var trim := color.darkened(0.25)
	var corner := _quality([3, 2, 0])
	# Riders are up to 0.58 tall on the 0.38 floor, so the roof stays above
	# 0.96 over both seats (a lower dome would let their hair through).
	var profile: Array = [[-NOSE, 0.145, 0.0, 0.03, 0.06, color], [0.025 - NOSE, 0.12, 0.0, 0.015, 0.03, color]]
	profile.append_array(_underside(0.12, color))
	profile.append_array([
		[NOSE - 0.025, 0.12, 0.0, 0.015, 0.03, color],
		[NOSE, 0.145, 0.0, 0.03, 0.06, color],
		[NOSE, 0.215, 0.0, 0.06, 0.06, color],
		[NOSE, 0.520, 0.045, 0.06, 0.06, color],
		[0.527, 0.890, 0.0, 0.05, 0.06, CREAM],
		[0.520, 0.953, 0.055, 0.055, 0.16, CREAM],
		[0.0, 0.987, 0.40, 0.055, 0.17, CREAM],
		[-0.545, 0.953, 0.055, 0.055, 0.16, CREAM],
		[-0.5515, 0.890, 0.0, 0.05, 0.06, color],
		[-NOSE, 0.520, 0.045, 0.06, 0.06, color],
		[-NOSE, 0.215, 0.0, 0.06, 0.06, color]])
	var bays := _bus_bays()
	var holes: Array = []
	for side in bays:
		var row: Array = []
		for bay in side: row.append(_offset(bay, 0.004) if _lod == 0 else bay)
		holes.append(row)
	if open: holes[1].append(_offset(_doorway(), JAMB_BEVEL))
	_body(_rounded(profile, corner), HALF, _quality([4, 1, 0]), color, holes)
	_running_gear(parent, trim)
	_bus_cabin(bays, open)
	var round_glass := _quality([3, 1, 0])
	var foot := Vector3(NOSE, 0.520, 0)
	var slope := (Vector3(0.527, 0.890, 0) - foot).normalized()
	_panel(_rect(-0.176, 0.176, 0.055, 0.335, 0.05, round_glass), foot, Vector3(0, 0, -1), slope, FRAME, GLASS)
	foot.x = -NOSE
	slope = (Vector3(-0.5515, 0.890, 0) - foot).normalized()
	_panel(_rect(-0.160, 0.160, 0.075, 0.315, 0.05, round_glass), foot, Vector3(0, 0, 1), slope, FRAME, GLASS)
	_grille(NOSE, 0.355, Vector2(0.085, 0.036))
	_lamps(NOSE)
	for direction in [-1.0, 1.0]: _bumper(NOSE, 0.06, direction)
	# Cream waist stripe round the whole body, open where the door is.
	const DOOR := 0.094
	var turns := _quality([3, 1, 0])
	var path: Array = [[Vector2(DOOR, HALF), Vector2(0, 1), 1.0]]
	path.append_array(_plan_corner(NOSE, 0.06, 1.0, 1.0, turns, true))
	path.append_array(_plan_corner(NOSE, 0.06, 1.0, -1.0, turns, false))
	path.append_array(_plan_corner(NOSE, 0.06, -1.0, -1.0, turns, true))
	path.append_array(_plan_corner(NOSE, 0.06, -1.0, 1.0, turns, false))
	path.append([Vector2(-DOOR, HALF), Vector2(0, 1), 1.0])
	_band(path, 0.440, [[0.0, -0.016], [0.008, -0.011], [0.008, 0.011], [0.0, 0.016]] if _lod == 0 else [[0.008, -0.014], [0.008, 0.014]], CREAM)
	if open: _bus_entry(trim)
	else: _bus_door(color, trim)
	if _season_winter():
		# The snow lies over the hatch; its top stays under the 1.0 envelope.
		var snow := [
			[-0.520, 0.915, 0.0, 0.005, 0.012, SNOW], [0.497, 0.915, 0.0, 0.005, 0.012, SNOW],
			[0.487, 0.975, 0.030, 0.028, 0.10, SNOW], [0.0, 1.010, 0.30, 0.028, 0.14, SNOW], [-0.510, 0.975, 0.030, 0.028, 0.10, SNOW]]
		_body(_rounded(snow, _quality([2, 1, 0])), 0.215, _quality([2, 1, 0]), SNOW)
	elif _lod == 0:
		_soft_box(Vector3(0, 0.966, 0), Vector3(0.170, 0.014, 0.170), 0.0, trim)
		_soft_box(Vector3(0, 0.968, 0), Vector3(0.140, 0.022, 0.140), 0.009, CREAM)
	_flush(parent)


## Window openings [street side, platform side], each a rear and a front bay.
## They end just past the riders' faces on the door side.
func _bus_bays() -> Array:
	var result: Array = []
	for inner in [0.045, 0.100]:
		var side: Array = []
		for x in [[-0.435, -inner], [inner, 0.435]]:
			side.append(_rect(x[0], x[1], 0.488, 0.866, 0.055 if _lod < 2 else 0.0, _quality([3, 1, 1])))
		result.append(side)
	return result


## The bus at a few dozen pixels: the shell itself is the open cabin.
func _bus_far(parent: Node3D, color: Color) -> void:
	var profile := [
		[[-NOSE, 0.12], 0.03, 0.05, color], [[NOSE, 0.12], 0.03, 0.05, color], [[NOSE, 0.520], 0.05, 0.06, color],
		[[0.527, 0.890], 0.045, 0.06, CREAM], [[0.470, 0.955], 0.05, 0.15, CREAM], [[0.0, 0.972], 0.055, 0.17, CREAM], [[-0.495, 0.955], 0.05, 0.15, CREAM],
		[[-0.5515, 0.890], 0.045, 0.06, color], [[-NOSE, 0.520], 0.05, 0.06, color]]
	if _season_winter(): profile.remove_at(5)  # The crown is under the snow.
	_body(profile.map(_at), HALF, 1, color, _bus_bays())
	_far_gear(parent)
	_mark(-0.50, 0.48, -0.235, 0.235, Vector3(0, FLOOR - 0.005, 0), Vector3.RIGHT, Vector3.FORWARD, WOOD)
	for end in [-1.0, 1.0]:
		var foot := Vector3(end * NOSE, 0.520, 0)
		var slope := (Vector3(0.527 if end > 0.0 else -0.5515, 0.890, 0) - foot).normalized()
		_mark(-0.170, 0.170, 0.060, 0.330, foot, Vector3(0, 0, -end), slope, GLASS)
		# The inside of the end walls, seen through the bays.
		var wall := Vector3(0.472 if end > 0.0 else -0.492, 0, 0)
		_mark(-0.23, 0.23, FLOOR, 0.88, wall, Vector3(0, 0, end), Vector3.UP, CREAM)
		_mark(-0.15, 0.15, 0.57, 0.84, wall + Vector3(-end * 0.006, 0, 0), Vector3(0, 0, end), Vector3.UP, GLASS)
		_mark(-0.190, 0.190, 0.425, 0.455, Vector3(end * NOSE, 0, 0), Vector3(0, 0, -end), Vector3.UP, CREAM)
	_mark(-0.515, 0.515, 0.425, 0.455, Vector3(0, 0, -HALF), Vector3.LEFT, Vector3.UP, CREAM)
	var platform := Vector3(0, 0, HALF)
	for x in [[-0.515, -0.086], [0.086, 0.515]]: _mark(x[0], x[1], 0.425, 0.455, platform, Vector3.RIGHT, Vector3.UP, CREAM)
	_mark(-0.060, 0.060, 0.505, 0.845, platform, Vector3.RIGHT, Vector3.UP, GLASS)
	if _season_winter():
		_body([[[-0.520, 0.915], 0.0, 0.02, SNOW], [[0.497, 0.915], 0.0, 0.02, SNOW], [[0.455, 0.992], 0.028, 0.12, SNOW], [[-0.478, 0.992], 0.028, 0.12, SNOW]].map(_at), 0.215, 1, SNOW)
	_flush(parent)


## Bevelled window frames that run through the wall, and the inside of the cabin.
func _bus_cabin(bays: Array, open: bool) -> void:
	const REAR := -0.492
	const FRONT := 0.472
	const CEILING := 0.890
	var room := PackedVector2Array([Vector2(REAR, FLOOR), Vector2(FRONT, FLOOR), Vector2(FRONT, CEILING), Vector2(REAR, CEILING)])
	for index in 2:
		var side := index * 2.0 - 1.0
		var origin := Vector3(0, 0, side * HALF)
		var door: bool = open and side > 0.0
		if _lod == 0: _plate(_fill(room, bays[index] + ([_doorway()] if door else [])), Vector3(0, 0, side * INNER), Vector3.RIGHT, Vector3.UP, Vector3(0, 0, -side), CREAM)
		else:
			# The parts of the inner wall that show: below the sills and between the bays.
			var inner: float = bays[index][1][0].x
			var u := Vector3(-side, 0, 0)
			var wall := Vector3(0, 0, side * INNER)
			var ends := [minf(-side * REAR, -side * FRONT), maxf(-side * REAR, -side * FRONT)]
			if door:
				# The same parts, on both sides of the doorway and above it.
				_mark(ends[0], -DOORWAY.x, FLOOR, 0.488, wall, u, Vector3.UP, CREAM)
				_mark(DOORWAY.x, ends[1], FLOOR, 0.488, wall, u, Vector3.UP, CREAM)
				_mark(-inner, -DOORWAY.x, 0.488, CEILING, wall, u, Vector3.UP, CREAM)
				_mark(DOORWAY.x, inner, 0.488, CEILING, wall, u, Vector3.UP, CREAM)
				_mark(-DOORWAY.x, DOORWAY.x, DOORWAY.z, CEILING, wall, u, Vector3.UP, CREAM)
			else:
				_mark(ends[0], ends[1], FLOOR, 0.488, wall, u, Vector3.UP, CREAM)
				_mark(-inner, inner, 0.488, CEILING, wall, u, Vector3.UP, CREAM)
		for bay in bays[index]:
			var steps := [[0.012, -0.003], [0.008, 0.007], [0.0, 0.006], [0.0, INNER - HALF]] if _lod == 0 else [[0.010, 0.003], [0.0, 0.003], [0.0, INNER - HALF]]
			var shape := _facing_side(bay, side)
			var rows := _rings(shape, steps, origin, Vector3(side, 0, 0), Vector3.UP)
			# Inside the opening the skin faces the middle of the bay.
			var last := rows.size() - 1
			var middle: Vector3 = rows[last][shape.size() / 2]
			var centre := Vector3((bay[0].x + bay[bay.size() / 2].x) * 0.5, 0.677, middle.z)
			_skin(rows, true, CREAM, last, centre - middle)
	var centre_x := (FRONT + REAR) * 0.5
	_plate(_fill(_rect(REAR, FRONT, -INNER, INNER, 0.0, 1), []), Vector3(0, FLOOR - 0.001, 0), Vector3.RIGHT, Vector3.BACK, Vector3.UP, WOOD)
	_plate(_fill(_rect(REAR, FRONT, -INNER, INNER, 0.0, 1), []), Vector3(0, CEILING, 0), Vector3.RIGHT, Vector3.BACK, Vector3.DOWN, CREAM)
	for x in [REAR, FRONT]:
		var inward := Vector3(signf(centre_x - x), 0, 0)
		_plate(_fill(_rect(-INNER, INNER, FLOOR, CEILING, 0.0, 1), []), Vector3(x, 0, 0), Vector3.BACK, Vector3.UP, inward, CREAM)
		if _lod == 1: _mark(-0.15, 0.15, 0.57, 0.84, Vector3(x, 0, 0), Vector3(0, 0, -inward.x), Vector3.UP, GLASS)
		else:
			_plate(_fill(_rect(-0.15, 0.15, 0.57, 0.84, 0.04, 1), []), Vector3(x, 0, 0) + inward * 0.002, Vector3.BACK, Vector3.UP, inward, GLASS)


## The static double door on the platform side: from the step up to the window
## header between the bays, two leaves with a dark-framed pane each.
func _bus_door(color: Color, trim: Color) -> void:
	var origin := Vector3(0, 0, HALF)
	var leaves := _outline([[-0.076, 0.150, 0.014], [0.076, 0.150, 0.014], [0.076, 0.866, 0.040], [-0.076, 0.866, 0.040]], 0.0, _quality([2, 1, 0]))
	_panel(leaves, origin, Vector3.RIGHT, Vector3.UP, trim, color, 0.010, 0.006)
	var pane_origin := origin + Vector3(0, 0, 0.0025 if _lod == 0 else 0.006)
	for x in [-0.040, 0.040]:
		_panel(_rect(x - 0.023, x + 0.023, 0.508, 0.838, 0.014 if _lod == 0 else 0.0, 1), pane_origin, Vector3.RIGHT, Vector3.UP, FRAME, GLASS, 0.007, 0.005)
	if _lod == 1:
		_mark(-0.004, 0.004, 0.153, 0.863, pane_origin, Vector3.RIGHT, Vector3.UP, trim)
		_mark(-0.100, 0.100, 0.116, 0.138, origin + Vector3(0, 0, 0.012), Vector3.RIGHT, Vector3.UP, CREAM)
		return
	_soft_box(Vector3(0, 0.508, 0.2475), Vector3(0.007, 0.710, 0.007), 0.0, trim)
	for x in [-0.018, 0.018]: _soft_box(Vector3(x, 0.400, 0.250), Vector3(0.010, 0.060, 0.012), 0.0, CREAM)
	_soft_box(Vector3(0, 0.127, 0.246), Vector3(0.184, 0.022, 0.034), 0.008, CREAM)


# --- Open bus doors -------------------------------------------------------

## The doorway: half width, bottom and top. The leaves overlap its edge by about
## a centimetre, so the swap from the closed bus shows no seam and a leaf
## standing just off the wall does not let the light through at its side.
const DOORWAY := Vector3(0.0745, 0.153, 0.866)
const JAMB_BEVEL := 0.003
## A leaf reaches this far behind the wall face (its front is the closed door).
const LEAF_BACK := 0.006


func _doorway() -> PackedVector2Array:
	var foot := 0.014 if _lod == 0 else 0.0
	return _outline([[-DOORWAY.x, DOORWAY.y, foot], [DOORWAY.x, DOORWAY.y, foot], [DOORWAY.x, DOORWAY.z, 0.040], [-DOORWAY.x, DOORWAY.z, 0.040]], 0.0, _quality([2, 1, 0]))


## The doorway through the wall and the stepwell under the cabin floor: painted
## jambs, a dark riser and a wooden step below the edge of the floor.
func _bus_entry(trim: Color) -> void:
	var origin := Vector3(0, 0, HALF)
	var shape := _doorway()
	var steps := [[JAMB_BEVEL, 0.0], [0.0, -0.004], [0.0, INNER - HALF]] if _lod == 0 else [[JAMB_BEVEL, 0.0], [0.0, INNER - HALF]]
	var rows := _rings(shape, steps, origin, Vector3.RIGHT, Vector3.UP)
	# The skin faces the middle of the doorway, like the window frames.
	var last := rows.size() - 1
	var middle: Vector3 = rows[last][shape.size() / 2]
	_skin(rows, true, trim, last, Vector3(0, (DOORWAY.y + DOORWAY.z) * 0.5, middle.z) - middle)
	_plate(_fill(_rect(-DOORWAY.x, DOORWAY.x, DOORWAY.y, FLOOR - 0.001, 0.0, 1), []), Vector3(0, 0, INNER), Vector3.RIGHT, Vector3.UP, Vector3.BACK, DARK)
	if _lod == 1:
		_mark(-DOORWAY.x, DOORWAY.x, 0.254, 0.270, Vector3(0, 0, INNER), Vector3.RIGHT, Vector3.UP, WOOD)
		_mark(-0.100, 0.100, 0.116, 0.138, origin + Vector3(0, 0, 0.012), Vector3.RIGHT, Vector3.UP, CREAM)
		return
	for y in [0.262, FLOOR - 0.009]: _soft_box(Vector3(0, y, INNER + 0.009), Vector3(DOORWAY.x * 2.0, 0.016, 0.018), 0.0, WOOD)
	_soft_box(Vector3(0, 0.127, 0.246), Vector3(0.184, 0.022, 0.034), 0.008, CREAM)


## One door leaf (`leaf_side` -1 rear, +1 front), closed when it stands at the
## bus origin. Its front repeats that half of `_bus_door`; it is a thin solid
## slab with a plain inner face, so a leaf slid outward has no hollow back.
func build_bus_door_leaf(parent: Node3D, color: Color, lod: int, leaf_side: float) -> void:
	_lod = clampi(lod, 0, 1)
	var trim := color.darkened(0.25)
	var origin := Vector3(0, 0, HALF)
	var side := signf(leaf_side)
	# The edge at the middle stays at X 0 in every ring: there the leaves meet.
	var corners := [[side * 0.0015, 0.150, 0.0], [side * 0.076, 0.150, 0.014], [side * 0.076, 0.866, 0.040], [side * 0.0015, 0.866, 0.0]]
	if side < 0.0: corners.reverse()
	var shape := _outline(corners, 0.0, _quality([2, 1, 0]))
	var steps := [[0.0078, -LEAF_BACK], [0.0078, 0.0], [0.0035, 0.006], [-0.002, 0.0025]] if _lod == 0 else [[0.007, -LEAF_BACK], [0.007, 0.003]]
	var rows := _rings(shape, steps, origin, Vector3.RIGHT, Vector3.UP)
	for row in rows:
		for i in row.size(): row[i].x = side * maxf(0.0, side * row[i].x)
	_skin(rows, true, trim, 0, Vector3(shape[shape.size() / 2].x - side * 0.038, shape[shape.size() / 2].y - 0.508, 0))
	var pane_origin := origin + Vector3(0, 0, 0.0025 if _lod == 0 else 0.006)
	if _lod == 1: _leaf_face(rows[1], Vector3.BACK, trim)
	_plate(_fill(_offset(shape, -0.002 if _lod == 0 else 0.0), []), pane_origin, Vector3.RIGHT, Vector3.UP, Vector3.BACK, color)
	var middle := side * 0.040
	_panel(_rect(middle - 0.023, middle + 0.023, 0.508, 0.838, 0.014 if _lod == 0 else 0.0, 1), pane_origin, Vector3.RIGHT, Vector3.UP, FRAME, GLASS, 0.007, 0.005)
	if _lod == 1: _mark(minf(0.0, side * 0.004), maxf(0.0, side * 0.004), 0.153, 0.863, pane_origin, Vector3.RIGHT, Vector3.UP, trim)
	else: _soft_box(Vector3(side * 0.018, 0.400, 0.250), Vector3(0.010, 0.060, 0.012), 0.0, CREAM)
	_leaf_face(rows[0], Vector3.FORWARD, CREAM)
	_plate(_fill(_rect(middle - 0.023, middle + 0.023, 0.508, 0.838, 0.0, 1), []), origin - Vector3(0, 0, LEAF_BACK + 0.0015), Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, GLASS)
	_flush(parent)


## Closes a ring of the leaf with a flat face towards `normal`.
func _leaf_face(row: PackedVector3Array, normal: Vector3, color: Color) -> void:
	var flat := PackedVector2Array()
	for point in row: flat.append(Vector2(point.x, point.y))
	_plate(_fill(flat, []), Vector3(0, 0, row[0].z), Vector3.RIGHT, Vector3.UP, normal, color)
