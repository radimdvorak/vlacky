extends RefCounted
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const Art2D := preload("res://scripts/observatory_art.gd")
## The observatory tower in 3D: a white round wall, stone base and a slit dome.
## The body merges into the static world. The dome turns live under its own
## pivot: closed it is one mesh (a coarser one beyond `FAR`), and only an open
## dome shows its separate parts (shell, sliding shutter, inner wall and
## telescope), so `Scenery.sync_observatories` moves everything without a
## rebuild. Coarse inner hulls cast the shadows for all of them.
## Geometry follows the approved prototype A.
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
## Coarse rows for the far dome and the shadow hull (both are closed, so no row at SLIT_TOP).
const COARSE_ROWS := [0.0, SNOW_E, 1.1, 1.57, 2.04, 2.52, PI]
## Azimuth columns over the half-ball, near and coarse.
const COLUMNS := 24
const COARSE_COLUMNS := 8
## From this distance the closed dome is the coarse mesh: its facets leave the round outline by under a pixel.
const FAR := 32.0
## Lathe meshes are identical for every observatory; build each variant once.
static var _lathe_cache: Dictionary = {}
static var _rails_cache: ArrayMesh
static var _glass_cache: ArrayMesh
## Packed dome parts by name and season, shared by every observatory and rebuild.
static var _packed_cache: Dictionary = {}
## Prototype occupancy sign caches (one mesh per count/part, shared across towers).
static var _occ_door_disc_cache: ArrayMesh
static var _occ_door_spill_cache: ArrayMesh
static var _occ_dome_band_cache: ArrayMesh
static var _occ_pips_cache: Dictionary = {}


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
	# The cornice hides the wall's top and the dome ring hides the cornice's.
	_cylinder(root, WALL_R, WALL_H, Vector3(0, WALL_H * 0.5, 0), WALL, view).mesh.cap_top = false
	_cylinder(root, 0.69, 0.08, Vector3(0, 0.96, 0), CORNICE, view).mesh.cap_top = false
	# Door on the front (+Z) with its cream frame and the step.
	view.box(root, Vector3(0.34, 0.54, 0.05), Vector3(0, 0.39, 0.655), CREAM)
	var door: MeshInstance3D = view.box(root, Vector3(0.27, 0.5, 0.05), Vector3(0, 0.37, 0.675), DOOR)
	door.set_meta("detail_style", "wood")
	view.box(root, Vector3(0.46, 0.12, 0.24), Vector3(0, 0.06, Art2D.STEP_FRONT_M - 0.12), SNOW if winter else STONE)
	view.pack_meshes(root, view.textured_details)
	for part in root.get_children(): part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_hulls(root, view)
	# The porthole frames and the brass door handle only show from close by.
	var detail: MeshInstance3D = view._add_detail_node(_packed("details", view, _details), root.transform)
	detail.material_override = view.vertex_material()
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Porthole glass as one fan mesh under its own material (lit warm at night).
	# Live nodes stay out of the static merge after a rebuild (like depot leaves).
	var glass := _live(root, _porthole_glass(), view.material(Color("86b8c1")))
	glass.set_meta("animated", true)
	var dome := Node3D.new()
	dome.set_meta("animated", true)
	dome.position = Vector3(0, DOME_Y, 0)
	root.add_child(dome)
	var material: Material = view.vertex_material()
	# Closed, the whole dome is one mesh.
	var closed := Node3D.new()
	dome.add_child(closed)
	var near := _live(closed, _packed("closed", view, _closed_parts, winter), material)
	if view.model_lod_enabled:
		near.visibility_range_end = FAR
		var far := _live(closed, _packed("far", view, _far_parts, winter), material)
		far.visibility_range_begin = FAR
		# Ranges are measured from the centre of the bounds: sharing them, exactly one of the two shows at any distance.
		var bounds := near.mesh.get_aabb().merge(far.mesh.get_aabb())
		near.custom_aabb = bounds
		far.custom_aabb = bounds
	# Up close the ring and the shutter draw their own fine shadow lines.
	var fine := _live(closed, _packed("fine_shadow", view, _fine_shadow_parts), material)
	fine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	fine.visibility_range_end = view.DETAIL_RANGE
	# Open, the shutter slides off the slit and the inside shows.
	var open := Node3D.new()
	open.visible = false
	dome.add_child(open)
	var shell := _live(open, _packed("shell", view, _shell_parts, winter), material)
	# The inner shell has the slit cut too, so the telescope stands in front
	# of the glowing far wall instead of behind a flat panel; its vertex
	# gradient keeps the lower part darker (see `_lathe_mesh`).
	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = Color("7c6a58")
	inner_mat.vertex_color_use_as_albedo = true
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The whole far wall: a half-range of azimuths is the upper half-ball only,
	# so it reaches down to the rim at the back without teeth under the cornice.
	var inner := _live(open, _lathe_mesh(DOME_R * 0.955, true, false, -PI * 0.5, PI * 0.5, 0.0, PI, true), inner_mat)
	var shutter := _live(open, _packed("shutter", view, _shutter_parts, winter), material)
	var telescope := _live(open, _packed("telescope", view, _telescope), material)
	telescope.position = Vector3(0, DOME_R * 0.16, 0)
	# An open tower is rare and looked at: the slid shutter and the telescope reaching out show in its shadow.
	for part in [shell, shutter, telescope]: part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if christmas:
		# A short garland over the door and the wreath itself, like the houses.
		var cord = ChristmasModels.garland(Vector3(-0.3, 0.7, 0.68), Vector3(0.3, 0.7, 0.68), 0.04, 5, null, evening)
		view.add_christmas_decor(ChristmasModels.wreath(Vector3(0, 0.72, 0.69), 0.1, cord), root.transform)
	# Prototype live occupancy signs (only the active `Art2D.occupancy_variant` shows).
	var occ_door_win := _live(root, _occ_door_disc(), null)
	occ_door_win.set_meta("animated", true)
	occ_door_win.visible = false
	var occ_door_spill := _live(root, _occ_door_spill(), null)
	occ_door_spill.set_meta("animated", true)
	occ_door_spill.visible = false
	var occ_dome_band := _live(root, _occ_dome_band(), null)
	occ_dome_band.set_meta("animated", true)
	occ_dome_band.visible = false
	var occ_pips := _live(root, pips_mesh(0), null)
	occ_pips.set_meta("animated", true)
	occ_pips.visible = false
	return {"root": root, "dome": dome, "closed": closed, "open": open, "shell": shell, "shutter": shutter, "inner": inner, "glass": glass, "center2d": feature.transform * Art2D.GROUND_CENTER, "occ_door_win": occ_door_win, "occ_door_spill": occ_door_spill, "occ_dome_band": occ_dome_band, "occ_pips": occ_pips}


## A live part; its shadow comes from the hulls.
static func _live(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


## The parts `fill` builds, packed into one vertex-coloured mesh once per season look.
static func _packed(part: String, view, fill: Callable, winter := false) -> Mesh:
	var key := [part, winter]
	if not _packed_cache.has(key):
		var holder := Node3D.new()
		fill.call(holder, view, winter)
		view.pack_meshes(holder)
		_packed_cache[key] = (holder.get_child(0) as MeshInstance3D).mesh
		holder.free()
	return _packed_cache[key]


static func _part(parent: Node3D, mesh: Mesh, color: Color, view) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = view.material(color)
	parent.add_child(node)


## Shell, base ring, snow cap and rails: everything of the dome but the shutter.
static func _shell_parts(parent: Node3D, view, winter: bool) -> void:
	# The base ring spans the shell rim: the shell crosses its top cap well
	# inside the edge, so no surface grazes another along the silhouette.
	_cylinder(parent, DOME_R * 1.06, 0.12, Vector3(0, -0.01, 0), DOME.darkened(0.22), view)
	# Azimuths of a half-range are exactly the upper half-ball, so the shell
	# closes down to the rim at the back and nothing curves under the cornice.
	_part(parent, _lathe_mesh(DOME_R, true, false, -PI * 0.5, PI * 0.5), DOME, view)
	if winter: _part(parent, _lathe_mesh(DOME_R * 1.02, true, true, -PI * 0.5, PI * 0.5, 0.0, 2.35), SNOW, view)
	_part(parent, _rails_mesh(), SNOW if winter else DOME.lightened(0.28), view)


static func _shutter_parts(parent: Node3D, view, winter: bool) -> void:
	_part(parent, _lathe_mesh(DOME_R * 1.045, false, false, -SLIT, SLIT, 0.0, PI, false, 6), DOME.lightened(0.12), view)
	# Snow on the shutter only above the same line as on the dome.
	if winter: _part(parent, _lathe_mesh(DOME_R * 1.055, false, false, -SLIT, SLIT, SNOW_E, PI, false, 6), SNOW, view)


static func _closed_parts(parent: Node3D, view, winter: bool) -> void:
	_shell_parts(parent, view, winter)
	_shutter_parts(parent, view, winter)


static func _fine_shadow_parts(parent: Node3D, view, _winter: bool) -> void:
	# The ring and the cornice under it (the pivot stands at DOME_Y).
	_cylinder(parent, 0.70, 0.155, Vector3(0, 1.0025 - DOME_Y, 0), DOME, view).mesh.cap_top = false
	_shutter_parts(parent, view, false)


## The closed dome seen from afar: a coarse ball with the shutter stripe.
static func _far_parts(parent: Node3D, view, winter: bool) -> void:
	_cylinder(parent, DOME_R * 1.06, 0.12, Vector3(0, -0.01, 0), DOME.darkened(0.22), view).mesh.radial_segments = 18
	_part(parent, _lathe_mesh(DOME_R, false, false, -PI * 0.5, PI * 0.5, 0.0, PI, false, COARSE_COLUMNS, COARSE_ROWS), DOME, view)
	_part(parent, _lathe_mesh(DOME_R * 1.045, false, false, -SLIT, SLIT, 0.0, PI, false, 2, COARSE_ROWS), DOME.lightened(0.12), view)
	if winter:
		_part(parent, _lathe_mesh(DOME_R * 1.02, false, true, -PI * 0.5, PI * 0.5, 0.0, 2.35, false, COARSE_COLUMNS, COARSE_ROWS), SNOW, view)
		_part(parent, _lathe_mesh(DOME_R * 1.055, false, false, -SLIT, SLIT, SNOW_E, PI, false, 2, COARSE_ROWS), SNOW, view)


static func _details(parent: Node3D, view, _winter: bool) -> void:
	for angle in [0.85, -0.85]:
		var dir := Vector3(sin(angle), 0, cos(angle))
		_tube(view, parent, dir * (WALL_R - 0.03) + Vector3(0, 0.56, 0), dir * (WALL_R + 0.02) + Vector3(0, 0.56, 0), 0.11, 0.11, CREAM).mesh.cap_bottom = false
	view.box(parent, Vector3(0.035, 0.035, 0.035), Vector3(0.09, 0.37, 0.71), BRASS)


## Shadow-only hulls just inside the visible surfaces: a few coarse faces that
## merge over all towers, instead of every visible part again in each shadow
## split. A turned or open dome keeps the same round shadow. Painted ground
## shadows take the body from its own mesh, so only the dome needs one there.
static func _shadow_hulls(root: Node3D, view) -> void:
	var hulls: Array[MeshInstance3D] = []
	if not view.painted_shadows:
		hulls.append(_cylinder(root, WALL_R - 0.01, WALL_H, Vector3(0, WALL_H * 0.5, 0), WALL, view))
		hulls.append(view.box(root, Vector3(0.34, 0.54, 0.05), Vector3(0, 0.39, 0.655), CREAM))
		hulls.append(view.box(root, Vector3(0.44, 0.11, 0.3), Vector3(0, 0.055, Art2D.STEP_FRONT_M - 0.16), STONE))
	hulls.append(_cylinder(root, DOME_R * 1.06 - 0.01, 0.14, Vector3(0, 1.01, 0), DOME, view))
	for hull in hulls:
		if hull.mesh is CylinderMesh:
			hull.mesh.radial_segments = 14
			hull.mesh.cap_top = false
	var ball := MeshInstance3D.new()
	ball.mesh = _lathe_mesh(DOME_R * 0.985, false, false, -PI * 0.5, PI * 0.5, 0.0, PI, false, COARSE_COLUMNS, COARSE_ROWS)
	ball.material_override = view.material(DOME)
	ball.position.y = DOME_Y
	root.add_child(ball)
	hulls.append(ball)
	for hull in hulls: hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


static func _cylinder(parent: Node3D, radius: float, height: float, at: Vector3, color: Color, view) -> MeshInstance3D:
	var node: MeshInstance3D = view.cylinder(parent, radius, height, at, color)
	node.mesh.radial_segments = 36
	# A straight wall needs no height bands (the default is four extra ones).
	node.mesh.rings = 0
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
static func _lathe_mesh(radius: float, slit: bool, snow: bool, a0 := -PI, a1 := PI, e_min := 0.0, e_max := PI, graded := false, columns := COLUMNS, rows: Array = ROWS) -> ArrayMesh:
	var key := [radius, slit, snow, a0, a1, e_min, e_max, graded, columns, rows.size()]
	if _lathe_cache.has(key): return _lathe_cache[key]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var azimuths: Array[float] = []
	for i in columns + 1: azimuths.append(lerpf(a0, a1, float(i) / float(columns)))
	if slit:
		# The slit edges get their own columns so the opening stays crisp.
		for edge in [-SLIT, SLIT]:
			if not azimuths.has(edge): azimuths.append(edge)
		azimuths.sort()
	for i in azimuths.size() - 1:
		for j in rows.size() - 1:
			var b0: float = rows[j]
			var b1: float = rows[j + 1]
			if b0 < e_min - 0.001 or b1 > e_max + 0.001: continue
			if snow and b0 < SNOW_E - 0.001: continue
			var amid := (azimuths[i] + azimuths[i + 1]) * 0.5
			if slit and absf(amid) < SLIT and b0 >= 0.16 - 0.001 and b1 <= SLIT_TOP + 0.001: continue
			var quad := [_on_dome(radius, azimuths[i], b0), _on_dome(radius, azimuths[i + 1], b0), _on_dome(radius, azimuths[i + 1], b1), _on_dome(radius, azimuths[i], b1)]
			# At the two side poles one half of the quad has no area.
			var corners: Array[int] = []
			if not quad[1].is_equal_approx(quad[2]): corners.append_array([0, 2, 1])
			if not quad[0].is_equal_approx(quad[3]): corners.append_array([0, 3, 2])
			for k in corners:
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


static func _tube(view, parent: Node3D, a: Vector3, b: Vector3, r0: float, r1: float, color: Color) -> MeshInstance3D:
	var node: MeshInstance3D = view.cylinder(parent, r0, a.distance_to(b), (a + b) * 0.5, color)
	node.mesh.top_radius = r1
	node.mesh.radial_segments = 18
	node.mesh.rings = 0
	node.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
	return node


## The telescope tube with its brass rings, pointing up through the slit.
static func _telescope(parent: Node3D, view, _winter: bool) -> void:
	var length := DOME_R * 1.72
	var radius := DOME_R * 0.15
	var elevation := 0.85
	var dir := Vector3(0, sin(elevation), cos(elevation))
	_tube(view, parent, -dir * length * 0.35, dir * length * 0.65, radius * 0.82, radius, CREAM)
	_tube(view, parent, dir * length * 0.60, dir * length * 0.72, radius * 1.18, radius * 1.18, BRASS)
	_tube(view, parent, dir * length * 0.18, dir * length * 0.23, radius * 1.1, radius * 1.1, BRASS)
	_tube(view, parent, dir * length * 0.715, dir * length * 0.725, radius * 0.95, radius * 0.95, Color("35546b"))
	_tube(view, parent, -dir * length * 0.48, -dir * length * 0.33, radius * 0.4, radius * 0.5, BRASS)


## Prototype occupancy sign: round door window disc (18 tris, 1 draw).
static func _occ_door_disc() -> ArrayMesh:
	if _occ_door_disc_cache != null: return _occ_door_disc_cache
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(0.0, 0.48, 0.706)
	var steps := 18
	var r := 0.092
	for i in steps:
		var a0 := float(i) / float(steps) * TAU
		var a1 := float(i + 1) / float(steps) * TAU
		var p0 := center + Vector3(cos(a0) * r, sin(a0) * r, 0.0)
		var p1 := center + Vector3(cos(a1) * r, sin(a1) * r, 0.0)
		for pair in [[center, Vector2(0.5, 0.5)], [p0, Vector2(0.5 + cos(a0) * 0.5, 0.5 - sin(a0) * 0.5)], [p1, Vector2(0.5 + cos(a1) * 0.5, 0.5 - sin(a1) * 0.5)]]:
			surface.set_normal(Vector3.BACK)
			surface.set_uv(pair[1])
			surface.add_vertex(pair[0])
	_occ_door_disc_cache = surface.commit()
	return _occ_door_disc_cache


## Prototype occupancy sign: soft warm light spill quad on the step (2 tris, 1 draw).
static func _occ_door_spill() -> ArrayMesh:
	if _occ_door_spill_cache != null: return _occ_door_spill_cache
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.125
	var z0 := 0.695
	var z1 := 0.91
	var hx := 0.21
	var q := [
		[Vector3(-hx, y, z0), Vector2(0.0, 0.0)],
		[Vector3(hx, y, z0), Vector2(1.0, 0.0)],
		[Vector3(hx, y, z1), Vector2(1.0, 1.0)],
		[Vector3(-hx, y, z1), Vector2(0.0, 1.0)],
	]
	for k in [0, 2, 1, 0, 3, 2]:
		surface.set_normal(Vector3.UP)
		surface.set_uv(q[k][1])
		surface.add_vertex(q[k][0])
	_occ_door_spill_cache = surface.commit()
	return _occ_door_spill_cache


## Prototype occupancy sign: 360-degree band tucked under the dome cornice (48 tris, 1 draw).
static func _occ_dome_band() -> ArrayMesh:
	if _occ_dome_band_cache != null: return _occ_dome_band_cache
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.698
	var y0 := 0.885
	var y1 := 0.955
	var segs := 24
	for i in segs:
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var n0 := Vector3(sin(a0), 0.0, cos(a0))
		var n1 := Vector3(sin(a1), 0.0, cos(a1))
		var p00 := n0 * r + Vector3(0.0, y0, 0.0)
		var p10 := n1 * r + Vector3(0.0, y0, 0.0)
		var p11 := n1 * r + Vector3(0.0, y1, 0.0)
		var p01 := n0 * r + Vector3(0.0, y1, 0.0)
		for v in [[p00, n0], [p11, n1], [p10, n1], [p00, n0], [p01, n0], [p11, n1]]:
			surface.set_normal(v[1])
			surface.add_vertex(v[0])
	_occ_dome_band_cache = surface.commit()
	return _occ_dome_band_cache


## Prototype occupancy sign: 6 tiny round pips along the dome base ring (120 tris, 1 draw).
static func pips_mesh(lit_count: int) -> ArrayMesh:
	var n := clampi(lit_count, 0, Art2D.PIP_ANGLES.size())
	if _occ_pips_cache.has(n): return _occ_pips_cache[n]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 10
	var r_outer := 0.722
	var y := 0.985
	for i in Art2D.PIP_ANGLES.size():
		var a: float = Art2D.PIP_ANGLES[i]
		var dir := Vector3(sin(a), 0.0, cos(a))
		var side := dir.cross(Vector3.UP).normalized()
		var up := Vector3.UP
		var is_lit := i < n
		var rim_col := CREAM if is_lit else CORNICE.darkened(0.28)
		var fill_col := Art2D.OCCUPANCY_WARM if is_lit else Art2D.OCCUPANCY_UNLIT
		var c_rim := dir * (r_outer - 0.002) + Vector3(0.0, y, 0.0)
		var c_fill := dir * (r_outer + 0.002) + Vector3(0.0, y, 0.0)
		for s in steps:
			var t0 := float(s) / float(steps) * TAU
			var t1 := float(s + 1) / float(steps) * TAU
			var o0 := (side * cos(t0) + up * sin(t0)) * 0.056
			var o1 := (side * cos(t1) + up * sin(t1)) * 0.056
			for v in [c_rim, c_rim + o0, c_rim + o1]:
				surface.set_normal(dir)
				surface.set_color(rim_col)
				surface.add_vertex(v)
			var f0 := (side * cos(t0) + up * sin(t0)) * 0.040
			var f1 := (side * cos(t1) + up * sin(t1)) * 0.040
			for v in [c_fill, c_fill + f0, c_fill + f1]:
				surface.set_normal(dir)
				surface.set_color(fill_col)
				surface.add_vertex(v)
	var mesh := surface.commit()
	_occ_pips_cache[n] = mesh
	return mesh
