extends RefCounted
## Railway signals in 3D: the same semaphore as the 2D map
## (rail_signal_art.gd) — a striped mast in cell-chunked MultiMeshes
## with two LOD levels like the traffic lights, plus one live arm and
## lamp per signal under an animated root that the static merge
## skips. The arm eases over 0.4 s and the lamp follows the aspect;
## both are live values and stay out of the rebuild signature. The
## lamp is unshaded (it glows at night without a real light source).
const SCALE := 0.02
const RailSignals := preload("res://scripts/rail_signals.gd")
const RailSignalArt := preload("res://scripts/rail_signal_art.gd")
const CELL := 4.0
const MODEL_PAD := 0.25
const LOD1_BEGIN := 22.0
const SIGNAL_RANGE := 56.0
## Mast height to the pivot (46 map units, like the 2D post).
const PIVOT_Y := 0.92
const POST_Z := -0.02
const ARM_LEN := 0.66
const LAMP_R := 0.048
const RED := Color("c73e2e")
const RED_DARK := Color("9e2f23")
const WHITE := Color("f5efe2")
const STEEL := Color("6e6a61")
const COLLAR := Color("565a57")
const INK := Color("4a4640")
const SNOW := Color("f7f9f6")
const LIT_RED := Color("ff3b30")
const LIT_GREEN := Color("2fd158")


## Builds the masts of `marks` (rail_signals.gd resolved marks) under
## `parent` and the live arm/lamp rig. Marks carry the post position,
## the valid heading, and the anchor track id/offset for the height.
static func build(parent: Node3D, marks: Array, winter: bool, material: Material, cache: Dictionary, lod_enabled: bool, infrastructure = null) -> Dictionary:
	if marks.is_empty(): return {}
	var root := Node3D.new()
	root.set_meta("animated", true)
	root.set_meta("rail_signal", true)
	parent.add_child(root)
	var frames: Dictionary = {}
	var heights: Dictionary = {}
	for mark in marks:
		var height := 0.0
		if infrastructure != null and int(mark.get("track_id", 0)) != 0:
			height = infrastructure.rail_height(int(mark.track_id), float(mark.offset))
		var cell := Vector2i((mark.position * SCALE / CELL).floor())
		frames[mark] = frame(mark, height)
		var range_y: Vector2 = heights.get(cell, Vector2(0.0, 1.0))
		range_y.y = maxf(range_y.y, height + PIVOT_Y + 0.3)
		heights[cell] = range_y
	var by_cell: Dictionary = {}
	for mark in marks:
		var key := Vector2i((mark.position * SCALE / CELL).floor())
		if not by_cell.has(key): by_cell[key] = []
		by_cell[key].append(mark)
	var cells: Array = by_cell.keys()
	cells.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	for cell in cells:
		var group: Array = by_cell[cell]
		for lod in ([0, 1] if lod_enabled else [0]):
			var mesh_key := "rail_signal/mast/%d/%s" % [lod, winter]
			if not cache.has(mesh_key): cache[mesh_key] = mast_mesh(lod, winter)
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = cache[mesh_key]
			batch.instance_count = group.size()
			for i in group.size(): batch.set_instance_transform(i, frames[group[i]])
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = batch
			instance.material_override = material
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.visibility_range_begin = LOD1_BEGIN if lod == 1 else 0.0
			instance.visibility_range_end = LOD1_BEGIN if lod == 0 and lod_enabled else SIGNAL_RANGE
			instance.custom_aabb = _cell_aabb(cell, heights[cell])
			instance.set_meta("rail_signal_lod", lod)
			root.add_child(instance)
	if not cache.has("rail_signal/arm"): cache["rail_signal/arm"] = arm_mesh(false)
	if not cache.has("rail_signal/arm_winter"): cache["rail_signal/arm_winter"] = arm_mesh(true)
	if not cache.has("rail_signal/lamp"): cache["rail_signal/lamp"] = _lamp_mesh()
	var lamp_red := _lamp_material(LIT_RED)
	var lamp_green := _lamp_material(LIT_GREEN)
	var entries: Array = []
	for mark in marks:
		var base: Transform3D = frames[mark]
		var pivot := Node3D.new()
		pivot.position = base.origin + Vector3(0, PIVOT_Y, 0)
		pivot.basis = base.basis
		root.add_child(pivot)
		var arm := MeshInstance3D.new()
		arm.mesh = cache["rail_signal/arm_winter"] if winter else cache["rail_signal/arm"]
		arm.material_override = material
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm.visibility_range_end = SIGNAL_RANGE
		pivot.add_child(arm)
		var lamp := MeshInstance3D.new()
		lamp.mesh = cache["rail_signal/lamp"]
		lamp.position = Vector3(0, 0, 0.045)
		lamp.material_override = lamp_red
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.visibility_range_end = SIGNAL_RANGE
		pivot.add_child(lamp)
		entries.append({"index": int(mark.index), "uid": int(mark.uid), "pivot": pivot, "arm": arm, "lamp": lamp})
	return {"root": root, "entries": entries, "lamp_mats": [lamp_red, lamp_green]}


## The AABB of one spatial cell batch (see traffic_light_models.gd).
static func _cell_aabb(cell: Vector2i, range_y: Vector2) -> AABB:
	return AABB(Vector3(cell.x * CELL - MODEL_PAD, range_y.x, cell.y * CELL - MODEL_PAD), Vector3(CELL + MODEL_PAD * 2.0, range_y.y - range_y.x, CELL + MODEL_PAD * 2.0))


## Stands at the post; the front (+Z) faces the approaching driver
## (against the valid heading), so the arm reaches local -X, towards
## the track on the driver's left.
static func frame(mark: Dictionary, height := 0.0) -> Transform3D:
	var heading: Vector2 = mark.get("heading", Vector2.RIGHT).normalized()
	var toward := -heading
	var facing := Vector3(toward.x, 0.0, toward.y)
	var side := Vector3.UP.cross(facing).normalized()
	return Transform3D(Basis(side, Vector3.UP, facing), Vector3(mark.position.x * SCALE, height, mark.position.y * SCALE))


## Every frame while signals exist (at most MAX_SIGNALS arms): eases
## each arm to its aspect and swaps the lamp colour. `aspects` maps a
## uid to its live entry (see rail_signals.gd); `now` is sim time.
static func sync_signals(rig: Dictionary, aspects: Dictionary, now: float) -> void:
	if rig.is_empty(): return
	var mats: Array = rig.get("lamp_mats", [])
	for entry in rig.get("entries", []):
		var live: Dictionary = aspects.get(int(entry.uid), {"green": false, "from_green": false, "changed_at": -10.0})
		var t := RailSignalArt.arm_t(live, now)
		var pivot: Node3D = entry.pivot
		if pivot != null and is_instance_valid(pivot):
			# The arm reaches local -X; a negative Z roll raises its tip.
			pivot.rotation.z = -t * PI * 0.25
		var lamp: MeshInstance3D = entry.lamp
		if lamp != null and is_instance_valid(lamp) and mats.size() == 2:
			lamp.material_override = mats[1] if t >= 0.5 else mats[0]


## The striped mast of one LOD level: white/red bands up the post,
## a stepped base collar and the pivot housing at the top (LOD 0
## adds the collar, the recessed lamp disc and the housing detail);
## winter adds snow on the housing and collar.
static func mast_mesh(lod: int, winter: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if lod == 0:
		_box(surface, Vector3(0, 0.022, POST_Z), Vector3(0.085, 0.044, 0.085), COLLAR)
		_box(surface, Vector3(0, 0.062, POST_Z), Vector3(0.058, 0.040, 0.058), STEEL)
	var bands := 6
	var band_h := PIVOT_Y / float(bands)
	for i in bands:
		var color := WHITE if i % 2 == 0 else RED
		_box(surface, Vector3(0, band_h * (float(i) + 0.5), POST_Z), Vector3(0.042, band_h + 0.004, 0.042), color)
	# Pivot housing the arm turns in, and its dark front disc behind
	# the live lamp sphere (LOD 0 only).
	_box(surface, Vector3(0, PIVOT_Y, 0), Vector3(0.11, 0.13, 0.09), INK)
	if lod == 0:
		_disc(surface, Vector3(0, PIVOT_Y, 0.046), LAMP_R * 0.8, Color("3a332c"))
		_box(surface, Vector3(0.075, PIVOT_Y, 0), Vector3(0.04, 0.10, 0.05), STEEL)
	if winter:
		_box(surface, Vector3(0, PIVOT_Y + 0.09, 0), Vector3(0.18, 0.06, 0.16), SNOW)
		_box(surface, Vector3(0, PIVOT_Y - 0.16, POST_Z), Vector3(0.07, 0.05, 0.07), SNOW)
		if lod == 0:
			_box(surface, Vector3(0, 0.095, POST_Z), Vector3(0.085, 0.03, 0.085), SNOW)
	surface.generate_normals()
	return surface.commit()


## The semaphore arm in pivot space: the blade reaches local -X
## (towards the track) with one white stripe near its tip and a
## counterweight behind the pivot; winter adds snow along its top.
static func arm_mesh(winter: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(surface, Vector3(-ARM_LEN * 0.5, 0, 0), Vector3(ARM_LEN, 0.105, 0.032), RED)
	_box(surface, Vector3(-ARM_LEN * 0.5, 0, 0), Vector3(ARM_LEN, 0.115, 0.02), RED_DARK)
	_box(surface, Vector3(-ARM_LEN * 0.72, 0, 0), Vector3(ARM_LEN * 0.24, 0.112, 0.038), WHITE)
	_box(surface, Vector3(0.085, 0, 0), Vector3(0.09, 0.085, 0.04), INK)
	if winter:
		_box(surface, Vector3(-ARM_LEN * 0.5, 0.078, 0), Vector3(ARM_LEN * 0.98, 0.05, 0.052), SNOW)
	surface.generate_normals()
	return surface.commit()


static func _lamp_mesh() -> ArrayMesh:
	var mesh := SphereMesh.new()
	mesh.radius = LAMP_R
	mesh.height = LAMP_R * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.get_mesh_arrays())
	return result


static func _lamp_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


static func _disc(surface: SurfaceTool, center: Vector3, radius: float, color: Color) -> void:
	for i in 8:
		var a := TAU * float(i) / 8.0
		var b := TAU * float(i + 1) / 8.0
		_quad(surface, [center, center + Vector3(cos(b) * radius, sin(b) * radius, 0), center + Vector3(cos(a) * radius, sin(a) * radius, 0)], color)


static func _quad(surface: SurfaceTool, corners: Array, color: Color) -> void:
	var order := [0, 1, 2] if corners.size() == 3 else [0, 1, 2, 0, 2, 3]
	for index in order:
		surface.set_color(color)
		surface.add_vertex(corners[index])


static func _box(surface: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var c := func(x: int, y: int, z: int) -> Vector3: return center + Vector3(h.x * x, h.y * y, h.z * z)
	var faces := [
		[c.call(-1, -1, 1), c.call(-1, 1, 1), c.call(1, 1, 1), c.call(1, -1, 1)],
		[c.call(1, -1, 1), c.call(1, 1, 1), c.call(1, 1, -1), c.call(1, -1, -1)],
		[c.call(1, 1, -1), c.call(1, 1, 1), c.call(-1, 1, -1), c.call(-1, -1, -1)],
		[c.call(-1, 1, -1), c.call(-1, 1, 1), c.call(-1, -1, 1), c.call(-1, -1, -1)],
		[c.call(-1, -1, -1), c.call(-1, 1, -1), c.call(1, 1, -1), c.call(1, -1, -1)],
		[c.call(-1, 1, 1), c.call(-1, -1, 1), c.call(1, -1, -1), c.call(1, 1, -1)],
	]
	for face in faces: _quad(surface, face, color)
