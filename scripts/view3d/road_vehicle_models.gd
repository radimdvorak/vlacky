extends RefCounted
## Rounded wooden-toy builders for the long road vehicles (truck now, bus
## next). Bodies are painted beechwood toys: bevelled matte boxes, a cab
## extruded from its side profile with a bevelled perimeter, round
## headlights and dark wheel arches. Colours are only the player colour,
## its darkened(0.25) trim and fixed colours, so world_view._recoloured
## keeps one shared template per vehicle kind.
## Fixed anchors (model units, +X front): body X +-0.58, lamps to +-0.595,
## Z +-0.265 including mirrors, truck top 0.87 (winter snow 0.92), wheels
## radius 0.11 at X +-0.371, Y 0.13, Z +-0.23, deck top (BED_HEIGHT) 0.48
## with both crate footprints clear above it and rails at most 0.57.
const BED_HEIGHT := 0.48
var view


func _init(renderer = null) -> void:
	view = renderer


func _season_winter() -> bool:
	return view != null and String(view.get("season")) == "winter"


## A box with rounded edges and corners (the detail_models._box mapping,
## with a configurable radius and grid density). steps=1 is a chamfered
## box for the coarsest LOD.
func _rounded_box(parent: Node3D, centre: Vector3, size: Vector3, color: Color, radius: float, steps: int) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := size * 0.5
	radius = minf(radius, minf(size.x, minf(size.y, size.z)) * 0.45)
	var inner := half - Vector3.ONE * radius
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side in [-1, 1]:
			for row in steps:
				for column in steps:
					var points: Array[Vector3] = []
					for offset in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
						var point := Vector3.ZERO
						point[axis] = half[axis] * side
						point[u] = lerpf(-half[u], half[u], (column + offset.x) / steps)
						point[v] = lerpf(-half[v], half[v], (row + offset.y) / steps)
						points.append(point)
					for index in ([0, 2, 1, 0, 3, 2] if side > 0 else [0, 1, 2, 0, 2, 3]):
						var point: Vector3 = points[index]
						var closest := point.clamp(-inner, inner)
						var normal := (point - closest).normalized()
						surface.set_normal(normal)
						surface.add_vertex(closest + normal * radius)
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.position = centre
	node.material_override = view.material(color)
	parent.add_child(node)
	return node


func _box(parent: Node3D, centre: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	return view.box(parent, size, centre, color)


func _cylinder(parent: Node3D, centre: Vector3, radius: float, height: float, segments: int, color: Color, rotation: Vector3) -> MeshInstance3D:
	var node: MeshInstance3D = view.cylinder(parent, radius, height, centre, color)
	node.mesh.radial_segments = segments
	node.rotation = rotation
	return node


func _signed_area(profile: PackedVector2Array) -> float:
	var area := 0.0
	for i in profile.size():
		var a := profile[i]
		var b := profile[(i + 1) % profile.size()]
		area += a.x * b.y - b.x * a.y
	return area * 0.5


## Extrudes a (possibly concave) XY side profile along Z. Caps are
## triangulated with Geometry2D.triangulate_polygon (never a fan); with a
## bevel, the outer layers shrink toward the profile interior so the
## perimeter catches a soft wooden highlight. Wall normals are smoothed
## along the profile, cap normals stay flat.
func _extrude(parent: Node3D, profile: PackedVector2Array, width: float, bevel: float, color: Color, z_centre := 0.0) -> MeshInstance3D:
	var full := profile.duplicate()
	if _signed_area(full) < 0.0:
		full.reverse()
	var inset := full.duplicate()
	if bevel > 0.0001:
		for i in full.size():
			var a := full[(i + full.size() - 1) % full.size()]
			var b := full[i]
			var c := full[(i + 1) % full.size()]
			var n_prev := Vector2(b.y - a.y, a.x - b.x).normalized()
			var n_next := Vector2(c.y - b.y, b.x - c.x).normalized()
			var miter := (n_prev + n_next)
			if miter.length() < 0.001:
				miter = n_prev
			else:
				miter = miter.normalized()
			var reach := bevel / maxf(0.35, miter.dot(n_prev))
			inset[i] = b - miter * reach
	var half := width * 0.5
	var layers: Array = []
	if bevel > 0.0001:
		layers = [[-half, inset], [-half + bevel, full], [half - bevel, full], [half, inset]]
	else:
		layers = [[-half, full], [half, full]]
	var vertices: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var wall: Array[bool] = []
	for layer in layers.size() - 1:
		var z0: float = layers[layer][0]
		var p0: PackedVector2Array = layers[layer][1]
		var z1: float = layers[layer + 1][0]
		var p1: PackedVector2Array = layers[layer + 1][1]
		for i in p0.size():
			var j := (i + 1) % p0.size()
			var quad := [Vector3(p0[i].x, p0[i].y, z0), Vector3(p0[j].x, p0[j].y, z0), Vector3(p1[j].x, p1[j].y, z1), Vector3(p1[i].x, p1[i].y, z1)]
			var normal: Vector3 = (quad[1] - quad[0]).cross(quad[3] - quad[0]).normalized()
			for index in [0, 1, 2, 0, 2, 3]:
				vertices.append(quad[index])
				normals.append(normal)
				wall.append(true)
	for cap in [0, layers.size() - 1]:
		var z: float = layers[cap][0]
		var cap_profile: PackedVector2Array = layers[cap][1]
		var indices := Geometry2D.triangulate_polygon(cap_profile)
		for t in indices.size() / 3:
			var tri := [Vector3(cap_profile[indices[t * 3]].x, cap_profile[indices[t * 3]].y, z), Vector3(cap_profile[indices[t * 3 + 1]].x, cap_profile[indices[t * 3 + 1]].y, z), Vector3(cap_profile[indices[t * 3 + 2]].x, cap_profile[indices[t * 3 + 2]].y, z)]
			if cap == 0:
				var swap: Vector3 = tri[1]
				tri[1] = tri[2]
				tri[2] = swap
			var normal: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			for point in tri:
				vertices.append(point)
				normals.append(normal)
				wall.append(false)
	# Smooth the wall normals along the profile (shared positions), caps stay flat.
	var groups := {}
	for i in vertices.size():
		if not wall[i]:
			continue
		var key := Vector3i(roundi(vertices[i].x * 4096.0), roundi(vertices[i].y * 4096.0), roundi(vertices[i].z * 4096.0))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(i)
	for key in groups:
		var sum := Vector3.ZERO
		for i in groups[key]:
			sum += normals[i]
		if sum.length() < 0.001:
			continue
		var smoothed := sum.normalized()
		for i in groups[key]:
			normals[i] = smoothed
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in vertices.size():
		surface.set_normal(normals[i])
		surface.add_vertex(vertices[i])
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.position = Vector3(0.0, 0.0, z_centre)
	node.material_override = view.material(color)
	parent.add_child(node)
	return node


## A plain cylinder along local Y (side quads plus cap fans, 4 tris per
## segment). CylinderMesh costs 12 tris per segment, so trim discs that no
## check needs to find as CylinderMesh (hubcaps, headlights) use this.
func _custom_cylinder(parent: Node3D, centre: Vector3, radius: float, height: float, segments: int, color: Color, rotation: Vector3) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_h := height * 0.5
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var b0 := Vector3(d0.x * radius, -half_h, d0.z * radius)
		var b1 := Vector3(d1.x * radius, -half_h, d1.z * radius)
		var t0 := Vector3(d0.x * radius, half_h, d0.z * radius)
		var t1 := Vector3(d1.x * radius, half_h, d1.z * radius)
		for vert in [[b0, d0], [t0, d0], [t1, d1], [b0, d0], [t1, d1], [b1, d1]]:
			surface.set_normal(vert[1])
			surface.add_vertex(vert[0])
		var top_c := Vector3(0, half_h, 0)
		var bot_c := Vector3(0, -half_h, 0)
		for vert in [[top_c, Vector3.UP], [t1, Vector3.UP], [t0, Vector3.UP], [bot_c, Vector3.DOWN], [b0, Vector3.DOWN], [b1, Vector3.DOWN]]:
			surface.set_normal(vert[1])
			surface.add_vertex(vert[0])
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.position = centre
	node.rotation = rotation
	node.material_override = view.material(color)
	parent.add_child(node)
	return node


## One wheel: a smooth dark tyre cylinder (kept as a CylinderMesh child at
## Y 0.13 before packing, so bridge-height checks still find the axles)
## with a cream hubcap disc proud of its outer face (still inside Z +-0.265).
func _wheel(parent: Node3D, centre: Vector3, lod: int) -> void:
	var segments: int = [14, 10, 8][lod]
	_cylinder(parent, centre, 0.11, 0.062, segments, Color("444d4b"), Vector3(PI * 0.5, 0, 0))
	if lod < 2:
		var hub_segments: int = [12, 10, 8][lod]
		_custom_cylinder(parent, centre, 0.055, 0.070, hub_segments, Color("ede6cc"), Vector3(PI * 0.5, 0, 0))


## The dark half-round arch plate behind a wheel on the body side.
func _arch(parent: Node3D, axle_x: float, z_centre: float, lod: int) -> void:
	var profile := PackedVector2Array()
	var steps: int = [8, 6, 5][lod]
	for i in steps + 1:
		var angle := PI * float(i) / float(steps)
		profile.append(Vector2(axle_x + 0.165 * cos(angle), 0.13 + 0.165 * sin(angle)))
	_extrude(parent, profile, 0.025, 0.0, Color("333d3a"), z_centre)


## The flatbed truck: a short tall rounded cab with a visible step down to
## a low planked open deck. Both live crate slots (X -0.38 and -0.04, base
## Y 0.48) stay clear: nothing rises above the bed inside their footprints.
func build_truck(parent: Node3D, color: Color, lod: int) -> void:
	var trim := color.darkened(0.25)
	var main_steps: int = [3, 2, 1][lod]
	var small_steps: int = [2, 2, 1][lod]
	var segments: int = [12, 10, 8][lod]
	# Chassis shadow mass and the long rounded lower body.
	_rounded_box(parent, Vector3(0, 0.15, 0), Vector3(1.02, 0.11, 0.42), trim, 0.03, small_steps)
	_rounded_box(parent, Vector3(0, 0.295, 0), Vector3(1.16, 0.33, 0.49), color, 0.045, main_steps)
	for x in [-0.371, 0.371]:
		for z in [-0.23, 0.23]:
			_wheel(parent, Vector3(x, 0.13, z), lod)
		for side in [-1, 1]:
			_arch(parent, x, side * 0.2425, lod)
	# Planked deck at BED_HEIGHT, low drop sides with stakes, tailgate.
	_rounded_box(parent, Vector3(-0.20, BED_HEIGHT - 0.0175, 0), Vector3(0.72, 0.035, 0.46), Color("ce9b68"), 0.012, small_steps)
	if lod == 0:
		for z in [-0.115, 0.0, 0.115]:
			_box(parent, Vector3(-0.20, BED_HEIGHT + 0.0005, z), Vector3(0.68, 0.003, 0.012), Color("ad794d"))
	for side in [-1, 1]:
		_rounded_box(parent, Vector3(-0.20, 0.5225, side * 0.231), Vector3(0.74, 0.085, 0.028), trim, 0.012, small_steps)
		if lod == 0:
			for x in [-0.53, -0.20, 0.13]:
				_rounded_box(parent, Vector3(x, 0.50, side * 0.231), Vector3(0.04, 0.13, 0.04), color, 0.012, 1)
	_rounded_box(parent, Vector3(-0.56, 0.5125, 0), Vector3(0.04, 0.115, 0.46), color, 0.015, small_steps)
	if lod == 0:
		_box(parent, Vector3(-0.582, 0.5125, 0), Vector3(0.006, 0.07, 0.38), Color("ce9b68"))
	# Headboard behind the cab, clear of the front crate (ends X +0.111).
	_rounded_box(parent, Vector3(0.145, 0.55, 0), Vector3(0.03, 0.14, 0.46), trim, 0.012, small_steps)
	_rounded_box(parent, Vector3(0.145, 0.62, 0), Vector3(0.04, 0.03, 0.47), color, 0.012, 1)
	# The cab: raked windscreen profile extruded across, domed roof cap.
	var cab := PackedVector2Array([
		Vector2(0.170, 0.440), Vector2(0.575, 0.440), Vector2(0.575, 0.575),
		Vector2(0.465, 0.775), Vector2(0.435, 0.812), Vector2(0.360, 0.838),
		Vector2(0.270, 0.845), Vector2(0.205, 0.830), Vector2(0.170, 0.785)])
	_extrude(parent, cab, 0.47, 0.028, color)
	_rounded_box(parent, Vector3(0.325, 0.833, 0), Vector3(0.34, 0.074, 0.46), color, 0.03, main_steps)
	if _season_winter():
		_rounded_box(parent, Vector3(0.325, 0.885, 0), Vector3(0.33, 0.054, 0.44), Color("f5fcff"), 0.024, small_steps)
	# Glass: dark-framed opaque windscreen on the rake, side windows, rear window.
	var glass_color := Color("88b6c4")
	var frame_color := Color("3a4a52")
	var rake := atan2(0.11, 0.20)
	var wind_frame := _box(parent, Vector3(0.523, 0.677, 0), Vector3(0.010, 0.205, 0.405), frame_color)
	wind_frame.rotation.z = rake
	var wind_glass := _box(parent, Vector3(0.526, 0.678, 0), Vector3(0.012, 0.185, 0.375), glass_color)
	wind_glass.rotation.z = rake
	for side in [-1, 1]:
		if lod < 2:
			_box(parent, Vector3(0.325, 0.685, side * 0.2365), Vector3(0.24, 0.185, 0.009), frame_color)
		_box(parent, Vector3(0.325, 0.685, side * 0.2405), Vector3(0.215, 0.16, 0.008), glass_color)
		if lod == 0:
			_box(parent, Vector3(0.475, 0.745, side * 0.227), Vector3(0.016, 0.016, 0.045), frame_color)
			_rounded_box(parent, Vector3(0.475, 0.73, side * 0.25), Vector3(0.035, 0.11, 0.03), Color("3c4a4f"), 0.012, 1)
		if lod < 2:
			_rounded_box(parent, Vector3(0.36, 0.305, side * 0.24), Vector3(0.24, 0.028, 0.05), trim, 0.01, 1)
	if lod < 2:
		_box(parent, Vector3(0.1665, 0.71, 0), Vector3(0.009, 0.165, 0.32), frame_color)
	_box(parent, Vector3(0.1625, 0.71, 0), Vector3(0.007, 0.145, 0.29), glass_color)
	# Front grille with slats, round headlights, painted tail lamps.
	_rounded_box(parent, Vector3(0.5775, 0.40, 0), Vector3(0.025, 0.105, 0.24), Color("475c63"), 0.01, 1)
	if lod == 0:
		for y in [0.385, 0.42]:
			_box(parent, Vector3(0.591, y, 0), Vector3(0.006, 0.016, 0.19), Color("c2d5ce"))
	if lod < 2:
		for z in [-0.17, 0.17]:
			_custom_cylinder(parent, Vector3(0.580, 0.37, z), 0.047, 0.012, segments, Color("3c4a4f"), Vector3(0, 0, PI * 0.5))
			_custom_cylinder(parent, Vector3(0.585, 0.37, z), 0.038, 0.014, segments, Color("fff1c0"), Vector3(0, 0, PI * 0.5))
			_rounded_box(parent, Vector3(-0.586, 0.36, z), Vector3(0.018, 0.07, 0.09), Color("cf6153"), 0.006, 1)
	# Wrap-around bumpers and rear mudflaps behind the rear wheels.
	for direction in [1, -1]:
		_rounded_box(parent, Vector3(direction * 0.575, 0.24, 0), Vector3(0.035, 0.055, 0.50), Color("d9d5bd"), 0.016, small_steps)
		for side in [-1, 1]:
			_box(parent, Vector3(direction * 0.525, 0.24, side * 0.2525), Vector3(0.13, 0.05, 0.025), Color("d9d5bd"))
	if lod == 0:
		for side in [-1, 1]:
			_rounded_box(parent, Vector3(-0.512, 0.095, side * 0.2275), Vector3(0.024, 0.11, 0.07), trim, 0.008, 1)
