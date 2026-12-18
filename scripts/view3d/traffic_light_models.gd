extends RefCounted
## Traffic lights in 3D: a chunky toy signal post facing the approaching
## driver, built like the junction signs (sign_models.gd) with two LOD levels
## in cell-chunked MultiMeshes. The lit lenses are three shared unshaded
## MultiMesh batches for the whole world (no dynamic light sources); their
## instances are rewritten only when the live aspects change.
const SCALE := 0.02
const TrafficLights := preload("res://scripts/traffic_lights.gd")
## Batches are split by square cells of this size (3D units), like the signs.
const CELL := 4.0
## LOD 0 is shown up to here, LOD 1 beyond it, nothing past SIGNAL_RANGE.
const LOD1_BEGIN := 22.0
const SIGNAL_RANGE := 56.0
## Housing: bottom, top, width and depth (3D units). The front face (+Z) sits
## at HOUSING_DEPTH * 0.5 and looks out along the arm at the driver.
const HOUSING_BOTTOM := 0.42
const HOUSING_TOP := 0.76
const HOUSING_WIDTH := 0.115
const HOUSING_DEPTH := 0.095
const FRONT_Z := HOUSING_DEPTH * 0.5
## Lens centres (red, yellow, green) and their radius.
const LENS_Y := [0.69, 0.59, 0.49]
const LENS_R := 0.036
## How far a visor sticks out past the housing front (LOD 0 only). Kept
## shallow so the proud glowing lens stays readable from a steep overview.
const VISOR_OUT := 0.025
const POST_COLOR := Color("676a68")
const COLLAR_COLOR := Color("565a57")
const HOUSING := Color("383b3e")
const BACK := Color("56595b")
const PANEL := Color("2e3033")
const SNOW := Color("f7f9f6")
## Unlit lens tints, the same family as the 2D signal drawing.
const UNLIT := [Color("63322d"), Color("6b5a26"), Color("2c4a34")]
## Lit lens colours (red, yellow, green), unshaded so they read at any time.
const LIT := [Color("ff3828"), Color("ffc620"), Color("2be860")]


## Builds the static posts of `marks` (traffic_lights.gd) under `parent` and
## the live lens rig. Returns the rig dictionary for `sync_lights`: shared
## per-colour MultiMeshes plus, per vehicle mark, its junction node, arm and
## precomputed lens transforms. Stage C knows only vehicle marks; pedestrian
## marks (Stage D) already build their static posts here and simply gain rig
## entries later.
static func build(parent: Node3D, marks: Array, winter: bool, material: Material, cache: Dictionary, lod_enabled: bool) -> Dictionary:
	var groups: Dictionary = {}
	for mark in marks:
		var key := Vector2i((mark.position * SCALE / CELL).floor())
		if not groups.has(key): groups[key] = []
		groups[key].append(mark)
	var cells: Array = groups.keys()
	cells.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	for cell in cells:
		var group: Array = groups[cell]
		for lod in ([0, 1] if lod_enabled else [0]):
			var mesh_key := "vehicle/%d/%s" % [lod, winter]
			if not cache.has(mesh_key): cache[mesh_key] = mesh(lod, winter)
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = cache[mesh_key]
			batch.instance_count = group.size()
			for i in group.size(): batch.set_instance_transform(i, frame(group[i]))
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = batch
			instance.material_override = material
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.visibility_range_begin = LOD1_BEGIN if lod == 1 else 0.0
			instance.visibility_range_end = SIGNAL_RANGE
			instance.set_meta("traffic_lights_lod", lod)
			parent.add_child(instance)
	if not cache.has("vehicle/lens"): cache["vehicle/lens"] = lens_mesh()
	var lens_mesh_shared: ArrayMesh = cache["vehicle/lens"]
	var meshes: Array = []
	var nodes: Array = []
	for color in 3:
		var mat_key := "lens/%d" % color
		if not cache.has(mat_key): cache[mat_key] = _lens_material(LIT[color])
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = lens_mesh_shared
		batch.instance_count = marks.size()
		batch.visible_instance_count = 0
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		instance.material_override = cache[mat_key]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.visibility_range_begin = 0.0
		instance.visibility_range_end = SIGNAL_RANGE
		instance.set_meta("traffic_lights_lens", color)
		parent.add_child(instance)
		meshes.append(batch)
		nodes.append(instance)
	var entries: Array = []
	for mark in marks:
		if String(mark.get("kind", "vehicle")) != "vehicle": continue
		var base := frame(mark)
		var xforms: Array = []
		for color in 3:
			# The lit dome stands a little proud of its unlit disc (scaled up
			# past it) so the active aspect still reads from a steep overview.
			xforms.append(base * Transform3D(Basis.IDENTITY.scaled(Vector3(1.18, 1.18, 1.3)), Vector3(0.0, LENS_Y[color], FRONT_Z)))
		entries.append({"node": int(mark.node), "arm": int(mark.arm), "xforms": xforms})
	return {"entries": entries, "meshes": meshes, "nodes": nodes}


## Rewrites the lit lens instances from the live aspects. `aspects_by_node`
## maps a junction node to its published state (a Dictionary whose "aspects"
## array holds one aspect per arm, see RoadTraffic) or a bare aspect int for
## that junction's posts; a missing entry falls back to red. Runs only when
## the aspect revision moved, and allocates no containers.
static func sync_lights(rig: Dictionary, aspects_by_node: Dictionary) -> void:
	if rig.is_empty() or not rig.has("entries"): return
	var entries: Array = rig.entries
	var meshes: Array = rig.meshes
	var reds := 0
	var yellows := 0
	var greens := 0
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var aspect := TrafficLights.ASPECT_RED
		var published = aspects_by_node.get(entry.node)
		if published is Dictionary:
			var arms = published.get("aspects")
			if arms is PackedInt32Array and entry.arm >= 0 and entry.arm < arms.size(): aspect = arms[entry.arm]
		elif published is int:
			aspect = published
		var xforms: Array = entry.xforms
		match aspect:
			TrafficLights.ASPECT_RED_YELLOW:
				meshes[0].set_instance_transform(reds, xforms[0])
				reds += 1
				meshes[1].set_instance_transform(yellows, xforms[1])
				yellows += 1
			TrafficLights.ASPECT_GREEN:
				meshes[2].set_instance_transform(greens, xforms[2])
				greens += 1
			TrafficLights.ASPECT_YELLOW:
				meshes[1].set_instance_transform(yellows, xforms[1])
				yellows += 1
			_:
				meshes[0].set_instance_transform(reds, xforms[0])
				reds += 1
	meshes[0].visible_instance_count = reds
	meshes[1].visible_instance_count = yellows
	meshes[2].visible_instance_count = greens


## Stands at the mark; the housing front (+Z) looks out along the arm.
static func frame(mark: Dictionary) -> Transform3D:
	var facing := Vector3(mark.facing.x, 0.0, mark.facing.y).normalized()
	var side := Vector3.UP.cross(facing).normalized()
	return Transform3D(Basis(side, Vector3.UP, facing), Vector3(mark.position.x * SCALE, 0.0, mark.position.y * SCALE))


## The static post of one LOD level. LOD 0 adds the stepped base collar, the
## recessed unlit discs and the hooded visors; winter adds the snow cap (and
## a dusting on the visors) in both levels.
static func mesh(lod: int, winter: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Post: a slim square column from the ground to the housing bottom.
	_box(surface, Vector3(0, HOUSING_BOTTOM * 0.5, -0.018), Vector3(0.030, HOUSING_BOTTOM, 0.030), POST_COLOR)
	if lod == 0:
		_box(surface, Vector3(0, 0.022, -0.018), Vector3(0.085, 0.044, 0.085), COLLAR_COLOR)
		_box(surface, Vector3(0, 0.062, -0.018), Vector3(0.058, 0.040, 0.058), COLLAR_COLOR)
	var housing_h := HOUSING_TOP - HOUSING_BOTTOM
	var housing_y := HOUSING_BOTTOM + housing_h * 0.5
	_box(surface, Vector3(0, housing_y, 0), Vector3(HOUSING_WIDTH, housing_h, HOUSING_DEPTH), HOUSING)
	_box(surface, Vector3(0, housing_y, -FRONT_Z - 0.0045), Vector3(HOUSING_WIDTH - 0.015, housing_h - 0.02, 0.009), BACK)
	if lod == 0:
		# A darker front panel the unlit discs sit recessed in.
		_box(surface, Vector3(0, housing_y, FRONT_Z + 0.001), Vector3(0.095, 0.30, 0.004), PANEL)
		for color in 3:
			_disc(surface, Vector3(0, LENS_Y[color], FRONT_Z + 0.0035), LENS_R, UNLIT[color])
			_visor(surface, LENS_Y[color], SNOW if winter else Color(0, 0, 0, 0), winter)
	if winter:
		_box(surface, Vector3(0, HOUSING_TOP + 0.016, 0), Vector3(HOUSING_WIDTH + 0.023, 0.032, HOUSING_DEPTH + 0.023), SNOW)
	surface.generate_normals()
	return surface.commit()


## A shallow hood over one lens: a tilted top slab and two cheeks, sticking
## VISOR_OUT past the housing front. In winter it carries a snow dusting.
static func _visor(surface: SurfaceTool, lens_y: float, snow: Color, winter: bool) -> void:
	var tilt := Basis(Vector3.RIGHT, 0.35)
	var depth := VISOR_OUT + FRONT_Z + 0.012
	var center := Vector3(0, lens_y + 0.047, FRONT_Z - 0.012 + depth * 0.5)
	_rbox(surface, center, Vector3(0.092, 0.007, depth), tilt, HOUSING)
	for side in [-1.0, 1.0]:
		_rbox(surface, center + tilt * Vector3(side * 0.043, -0.021, 0), Vector3(0.006, 0.042, depth - 0.006), tilt, HOUSING)
	if winter:
		var up := tilt * Vector3.UP
		_rbox(surface, center + up * 0.006, Vector3(0.088, 0.005, depth - 0.012), tilt, snow)


## A flat 8-sided disc in the housing front plane, facing +Z.
static func _disc(surface: SurfaceTool, center: Vector3, radius: float, color: Color) -> void:
	for i in 8:
		var a := TAU * float(i) / 8.0
		var b := TAU * float(i + 1) / 8.0
		_quad(surface, [center, center + Vector3(cos(a) * radius, sin(a) * radius, 0), center + Vector3(cos(b) * radius, sin(b) * radius, 0)], color)


## The shared lit lens: a slightly convex 8-sided dome proud of the housing
## front, so the active light glows from eye level and from above alike.
static func lens_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_r := LENS_R + 0.0015
	var mid_r := LENS_R * 0.9
	for i in 8:
		var a := TAU * float(i) / 8.0
		var b := TAU * float(i + 1) / 8.0
		var base_a := Vector3(cos(a) * base_r, sin(a) * base_r, 0.002)
		var base_b := Vector3(cos(b) * base_r, sin(b) * base_r, 0.002)
		var mid_a := Vector3(cos(a) * mid_r, sin(a) * mid_r, 0.015)
		var mid_b := Vector3(cos(b) * mid_r, sin(b) * mid_r, 0.015)
		_quad(surface, [base_a, mid_a, mid_b, base_b], Color.WHITE)
		_quad(surface, [mid_a, Vector3(0, 0, 0.027), mid_b], Color.WHITE)
	surface.generate_normals()
	return surface.commit()


static func _lens_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


static func _quad(surface: SurfaceTool, corners: Array, color: Color) -> void:
	var order := [0, 1, 2] if corners.size() == 3 else [0, 1, 2, 0, 2, 3]
	for index in order:
		surface.set_color(color)
		surface.add_vertex(corners[index])


static func _box(surface: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	_rbox(surface, center, size, Basis.IDENTITY, color)


static func _rbox(surface: SurfaceTool, center: Vector3, size: Vector3, basis: Basis, color: Color) -> void:
	var h := size * 0.5
	var c := func(x: int, y: int, z: int) -> Vector3: return center + basis * Vector3(h.x * x, h.y * y, h.z * z)
	var faces := [
		[c.call(-1, -1, 1), c.call(1, -1, 1), c.call(1, 1, 1), c.call(-1, 1, 1)],
		[c.call(1, -1, -1), c.call(-1, -1, -1), c.call(-1, 1, -1), c.call(1, 1, -1)],
		[c.call(1, -1, 1), c.call(1, 1, 1), c.call(1, 1, -1), c.call(1, -1, -1)],
		[c.call(-1, -1, -1), c.call(-1, 1, -1), c.call(-1, 1, 1), c.call(-1, -1, 1)],
		[c.call(-1, 1, 1), c.call(1, 1, 1), c.call(1, 1, -1), c.call(-1, 1, -1)],
	]
	for face in faces: _quad(surface, face, color)
