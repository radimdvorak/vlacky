extends RefCounted
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const Art2D := preload("res://scripts/observatory_art.gd")
## The observatory tower in 3D: a white round wall, stone base and a slit
## dome whose shutter and telescope are live nodes (never merged). Static
## parts pack into one mesh; the dome group, shutter, inner shell, telescope
## and porthole glass stay separate so `Scenery.sync_observatories` can move
## them without a rebuild. Geometry follows the approved prototype A.
const WALL := Color("eee6d3")
const STONE := Color("b3aa98")
const CORNICE := Color("d8c9a8")
const DOME := Color("6f93a3")
const DOOR := Color("80644f")
const CREAM := Color("f4ecd8")
const BRASS := Color("c99a4b")
const SNOW := Color("f0f3eb")
const WALL_R := Art2D.WALL_R_M
const WALL_H := 0.94
const DOME_R := 0.67
const DOME_Y := 1.03
const SLIT := 0.27
## The opening stops just short of the top (a row of `ROWS`): a slit running
## over to the back leaves a lit sliver beside the slid-away shutter.
const SLIT_TOP := 1.4
## Elevation of the winter snow line, the same across dome and shutter.
const SNOW_E := 0.62
## Elevation rows of the dome lathe; SNOW_E is a row, so the snow edge is clean.
const ROWS := [0.0, 0.16, 0.4, 0.62, 0.9, 1.15, 1.4, 1.65, 1.95, 2.3, 2.7, PI]
## Lathe meshes are identical for every observatory; build each variant once.
static var _lathe_cache: Dictionary = {}
static var _rails_cache: ArrayMesh
static var _glass_cache: ArrayMesh


static func build(view, feature, season: String, christmas := false, evening := false) -> Dictionary:
	var winter := season == "winter"
	var root := Node3D.new()
	view.static_root.add_child(root)
	# Like the houses, the body stands at its footprint centre: the root sits
	# where the tower axis meets the ground in the 2D drawing, so placement,
	# walking and driving all measure the same ground rect at any rotation.
	root.position = view.point(feature.transform * Art2D.GROUND_CENTER)
	root.rotation.y = -feature.transform.get_rotation()
	var ground_dark: Color = view.Palette.ground(season).darkened(0.25)
	_cylinder(root, 0.80, 0.03, Vector3(0, 0.015, 0), ground_dark, view)
	_cylinder(root, 0.70, 0.16, Vector3(0, 0.08, 0), STONE, view)
	_cylinder(root, WALL_R, WALL_H, Vector3(0, WALL_H * 0.5, 0), WALL, view)
	# The cornice cap sits above the wall cap: no two horizontal faces share a height.
	_cylinder(root, 0.69, 0.08, Vector3(0, 0.96, 0), CORNICE, view)
	# Door on the front (+Z) with its cream frame and the step.
	view.box(root, Vector3(0.34, 0.54, 0.05), Vector3(0, 0.39, 0.655), CREAM)
	var door: MeshInstance3D = view.box(root, Vector3(0.27, 0.5, 0.05), Vector3(0, 0.37, 0.675), DOOR)
	door.set_meta("detail_style", "wood")
	view.box(root, Vector3(0.46, 0.12, 0.24), Vector3(0, 0.06, Art2D.STEP_FRONT_M - 0.12), SNOW if winter else STONE)
	for angle in [0.85, -0.85]:
		var dir := Vector3(sin(angle), 0, cos(angle))
		_tube(view, root, dir * (WALL_R - 0.03) + Vector3(0, 0.56, 0), dir * (WALL_R + 0.02) + Vector3(0, 0.56, 0), 0.11, 0.11, CREAM)
	view.pack_meshes(root, view.textured_details)
	# Porthole glass as one fan mesh under its own material (lit warm at night).
	var glass := MeshInstance3D.new()
	# Live nodes stay out of the static merge after a rebuild (like depot leaves).
	glass.set_meta("animated", true)
	glass.mesh = _porthole_glass()
	glass.material_override = view.material(Color("86b8c1"))
	root.add_child(glass)
	# The brass door handle is a distance detail, never merged.
	var handle: MeshInstance3D = view.box(root, Vector3(0.035, 0.035, 0.035), Vector3(0.09, 0.37, 0.71), BRASS)
	handle.set_meta("unmerged", true)
	handle.set_meta("distance_detail", true)
	handle.visibility_range_end = view.detail_range
	# The live dome group: one merged static dome (ring, shell, snow cap and
	# rails never move separately), the inner shell, shutter and telescope.
	var dome := Node3D.new()
	dome.set_meta("animated", true)
	dome.position = Vector3(0, DOME_Y, 0)
	root.add_child(dome)
	var dome_static := Node3D.new()
	dome.add_child(dome_static)
	# The base ring spans the shell rim: the shell crosses its top cap well
	# inside the edge, so no surface grazes another along the silhouette.
	_cylinder(dome_static, DOME_R * 1.06, 0.12, Vector3(0, -0.01, 0), DOME.darkened(0.22), view)
	# Azimuths of a half-range are exactly the upper half-ball, so the shell
	# closes down to the rim at the back and nothing curves under the cornice.
	var shell_node := MeshInstance3D.new()
	shell_node.mesh = _lathe_mesh(DOME_R, true, false, -PI * 0.5, PI * 0.5)
	shell_node.material_override = view.material(DOME)
	dome_static.add_child(shell_node)
	if winter:
		var cap := MeshInstance3D.new()
		cap.mesh = _lathe_mesh(DOME_R * 1.02, true, true, -PI * 0.5, PI * 0.5, 0.0, 2.35)
		cap.material_override = view.material(SNOW)
		dome_static.add_child(cap)
	var rails := MeshInstance3D.new()
	rails.mesh = _rails_mesh()
	rails.material_override = view.material(SNOW if winter else DOME.lightened(0.28))
	dome_static.add_child(rails)
	view.pack_meshes(dome_static)
	# The inner shell has the slit cut too, so the telescope stands in front
	# of the glowing far wall instead of behind a flat panel; its vertex
	# gradient keeps the lower part darker (see `_lathe_mesh`).
	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = Color("7c6a58")
	inner_mat.vertex_color_use_as_albedo = true
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var inner := MeshInstance3D.new()
	# The whole far wall: a half-range of azimuths is the upper half-ball only,
	# so it reaches down to the rim at the back without teeth under the cornice.
	inner.mesh = _lathe_mesh(DOME_R * 0.955, true, false, -PI * 0.5, PI * 0.5, 0.0, PI, true)
	inner.material_override = inner_mat
	inner.visible = false
	dome.add_child(inner)
	var shutter := Node3D.new()
	dome.add_child(shutter)
	var shutter_mesh := MeshInstance3D.new()
	shutter_mesh.mesh = _lathe_mesh(DOME_R * 1.045, false, false, -SLIT, SLIT)
	shutter_mesh.material_override = view.material(DOME.lightened(0.12))
	shutter.add_child(shutter_mesh)
	if winter:
		# Snow on the shutter only above the same line as on the dome.
		var shutter_snow := MeshInstance3D.new()
		shutter_snow.mesh = _lathe_mesh(DOME_R * 1.055, false, false, -SLIT, SLIT, SNOW_E)
		shutter_snow.material_override = view.material(SNOW)
		shutter.add_child(shutter_snow)
	view.pack_meshes(shutter)
	var telescope := Node3D.new()
	telescope.position = Vector3(0, DOME_R * 0.16, 0)
	dome.add_child(telescope)
	_telescope(view, telescope)
	view.pack_meshes(telescope)
	telescope.visible = false
	if christmas:
		# A short garland over the door and the wreath itself, like the houses.
		var cord = ChristmasModels.garland(Vector3(-0.3, 0.7, 0.68), Vector3(0.3, 0.7, 0.68), 0.04, 5, null, evening)
		view.add_christmas_decor(ChristmasModels.wreath(Vector3(0, 0.72, 0.69), 0.1, cord), root.transform)
	return {"root": root, "dome": dome, "shutter": shutter, "telescope": telescope, "inner": inner, "glass": glass, "center2d": feature.transform * Art2D.GROUND_CENTER}


static func _cylinder(parent: Node3D, radius: float, height: float, at: Vector3, color: Color, view) -> MeshInstance3D:
	var node: MeshInstance3D = view.cylinder(parent, radius, height, at, color)
	node.mesh.radial_segments = 36
	# No underside cap: its fan triangles peeked past the silhouette where
	# ring, cornice and wall meet, as dark jagged teeth.
	node.mesh.cap_bottom = false
	return node


## A point on the dome sphere: azimuth 0 faces +Z, elevation 0 is the rim.
static func _on_dome(radius: float, azimuth: float, elevation: float) -> Vector3:
	return Vector3(sin(azimuth), cos(azimuth) * sin(elevation), cos(azimuth) * cos(elevation)) * radius


## Lathe of the dome between two azimuths and the elevation window
## `e_min`..`e_max`. With `slit` the opening band (|azimuth| < SLIT,
## elevations 0.16..SLIT_TOP) is left out; with `snow` only the cap above the
## SNOW_E row is built, its edge one clean latitude. With `graded` each
## vertex carries a brightness rising with height (the inner shell).
static func _lathe_mesh(radius: float, slit: bool, snow: bool, a0 := -PI, a1 := PI, e_min := 0.0, e_max := PI, graded := false) -> ArrayMesh:
	var key := "%s|%s|%s|%s|%s|%s|%s|%s" % [radius, slit, snow, a0, a1, e_min, e_max, graded]
	if _lathe_cache.has(key): return _lathe_cache[key]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var azimuths: Array[float] = []
	for i in 37: azimuths.append(lerpf(a0, a1, float(i) / 36.0))
	if a0 < -SLIT and a1 > SLIT:
		# The slit edges get their own columns so the opening stays crisp.
		for edge in [-SLIT, SLIT]:
			if not azimuths.has(edge): azimuths.append(edge)
		azimuths.sort()
	for i in azimuths.size() - 1:
		for j in ROWS.size() - 1:
			var b0: float = ROWS[j]
			var b1: float = ROWS[j + 1]
			if b0 < e_min - 0.001 or b1 > e_max + 0.001: continue
			if snow and b0 < SNOW_E - 0.001: continue
			var amid := (azimuths[i] + azimuths[i + 1]) * 0.5
			if slit and absf(amid) < SLIT and b0 >= 0.16 - 0.001 and b1 <= SLIT_TOP + 0.001: continue
			var quad := [_on_dome(radius, azimuths[i], b0), _on_dome(radius, azimuths[i + 1], b0), _on_dome(radius, azimuths[i + 1], b1), _on_dome(radius, azimuths[i], b1)]
			for k in [0, 2, 1, 0, 3, 2]:
				surface.set_normal(quad[k].normalized())
				if graded:
					var shade := lerpf(0.32, 1.0, smoothstep(0.0, 0.85, quad[k].y / radius))
					surface.set_color(Color(shade, shade * 0.96, shade * 0.9))
				surface.add_vertex(quad[k])
	if graded: _inner_floor(surface, radius)
	var mesh := surface.commit()
	_lathe_cache[key] = mesh
	return mesh


## The floor just above the base ring: from a child's camera it is most of
## what shows through the slit. Warm toward the far side, darker in front.
static func _inner_floor(surface: SurfaceTool, radius: float) -> void:
	var steps := 24
	for i in steps:
		var a0 := float(i) / float(steps) * TAU
		var a1 := float(i + 1) / float(steps) * TAU
		for at: Vector3 in [Vector3.ZERO, Vector3(sin(a1), 0, cos(a1)) * radius, Vector3(sin(a0), 0, cos(a0)) * radius]:
			var shade := lerpf(0.62, 0.22, smoothstep(-0.8, 0.8, at.z / radius))
			surface.set_normal(Vector3.UP)
			surface.set_color(Color(shade, shade * 0.96, shade * 0.9))
			surface.add_vertex(at + Vector3.UP * 0.065)


## The two rails flanking the slit, as thin strips on the dome surface.
static func _rails_mesh() -> ArrayMesh:
	if _rails_cache != null: return _rails_cache
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var steps := 12
		for i in steps:
			var b0 := lerpf(0.12, 1.97, float(i) / float(steps))
			var b1 := lerpf(0.12, 1.97, float(i + 1) / float(steps))
			var a_in: float = side * SLIT - 0.035
			var a_out: float = side * SLIT + 0.035
			var quad := [_on_dome(DOME_R * 1.012, a_in, b0), _on_dome(DOME_R * 1.012, a_out, b0), _on_dome(DOME_R * 1.012, a_out, b1), _on_dome(DOME_R * 1.012, a_in, b1)]
			for k in [0, 2, 1, 0, 3, 2]:
				surface.set_normal(quad[k].normalized())
				surface.add_vertex(quad[k])
	_rails_cache = surface.commit()
	return _rails_cache


## Both porthole glass discs in one fan mesh, facing outward, with disc
## UVs so the warm material's gentle gradient can shade them like house panes.
static func _porthole_glass() -> ArrayMesh:
	if _glass_cache != null: return _glass_cache
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for angle in [0.85, -0.85]:
		var dir := Vector3(sin(angle), 0, cos(angle))
		var center := dir * (WALL_R + 0.025) + Vector3(0, 0.56, 0)
		var side: Vector3 = dir.cross(Vector3.UP).normalized()
		var up := Vector3.UP
		var steps := 18
		for i in steps:
			var a0 := float(i) / float(steps) * TAU
			var a1 := float(i + 1) / float(steps) * TAU
			var rim0 := center + (side * cos(a0) + up * sin(a0)) * 0.085
			var rim1 := center + (side * cos(a1) + up * sin(a1)) * 0.085
			for pair in [[center, Vector2(0.5, 0.5)], [rim0, Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5)], [rim1, Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5)]]:
				surface.set_normal(dir)
				surface.set_uv(pair[1])
				surface.add_vertex(pair[0])
	_glass_cache = surface.commit()
	return _glass_cache


static func _tube(view, parent: Node3D, a: Vector3, b: Vector3, r0: float, r1: float, color: Color) -> void:
	var node: MeshInstance3D = view.cylinder(parent, r0, a.distance_to(b), (a + b) * 0.5, color)
	node.mesh.top_radius = r1
	node.mesh.radial_segments = 18
	node.quaternion = Quaternion(Vector3.UP, (b - a).normalized())


## The telescope tube with its brass rings, pointing up through the slit.
static func _telescope(view, parent: Node3D) -> void:
	var length := DOME_R * 1.72
	var radius := DOME_R * 0.15
	var elevation := 0.85
	var dir := Vector3(0, sin(elevation), cos(elevation))
	_tube(view, parent, -dir * length * 0.35, dir * length * 0.65, radius * 0.82, radius, CREAM)
	_tube(view, parent, dir * length * 0.60, dir * length * 0.72, radius * 1.18, radius * 1.18, BRASS)
	_tube(view, parent, dir * length * 0.18, dir * length * 0.23, radius * 1.1, radius * 1.1, BRASS)
	_tube(view, parent, dir * length * 0.715, dir * length * 0.725, radius * 0.95, radius * 0.95, Color("35546b"))
	_tube(view, parent, -dir * length * 0.48, -dir * length * 0.33, radius * 0.4, radius * 0.5, BRASS)
