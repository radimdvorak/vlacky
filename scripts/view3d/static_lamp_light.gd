extends Node
## Runtime approximation, not GI: a shared ground light field and vertex samples
## on walls. UV2 emission preserves the game's original opaque material/shadows.
const STATIC_LAYER := 16
const TEXEL := 0.125
## The same reach as contribution(): a vertex farther than this from every lamp head
## cannot receive baked light.
const LAMP_RANGE := 3.2
const REACH_SQUARED := LAMP_RANGE * LAMP_RANGE
## Precomputed cos(deg_to_rad(48)) and cos(deg_to_rad(38)): contribution() runs for
## every field texel and every baked vertex, so the trig must not repeat there.
const COS_OUTER := 0.6691306063588582
const COS_INNER := 0.788010753606722
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")
## Flat ground layers that cover the base plate and would otherwise cut the pool, and the
## field crops, whose normals all point up like those of the ground.
const GROUND_KINDS := ["groundtile", "fieldtile", "wash", "flatdisc", "crop"]
## One held baked field, reused while the lamps and the ground plate stay the same.
## A rebuild that only edits scenery must not rasterize the field or make a texture.
static var _field_cache: Dictionary = {}
var materials: Array[StandardMaterial3D] = []
## Duplicated StandardMaterial3D with the baked field, one per source material.
var ground_materials: Array[StandardMaterial3D] = []
var originals: Array = []
var ground_originals: Array = []
var layer_originals: Array = []
var field: ImageTexture
var bounds: Rect2
var lamps: Array = []
var cells := {}
## Integer cell bounds of the lamps, grown by one neighbour. A box whose footprint
## touches no cell in this range is farther than LAMP_RANGE from every lamp. Integer
## bounds avoid the float rounding of Rect2.grow().end rejecting a boundary box.
var near_min_cell := Vector2i.ZERO
var near_max_cell := Vector2i.ZERO
var image_height := 0
var size := Vector2i.ZERO
var pitch := TEXEL
var build_ms := 0.0
var vertices := 0
var _view
var _ground_materials := {}
var _mesh_materials := {}
## Cell -> every lamp head that can reach any point of that cell. A lamp is kept in
## its own cell and all eight neighbours, so one lookup replaces the 3x3 walk.
var _near_cells := {}

## Drops the held field, e.g. at a cold start or in a test that needs a fresh one.
static func clear_cache() -> void:
	_field_cache.clear()

func bake(view, entries: Array) -> void:
	_view = view
	# The experimental camera sync runs at priority 100 and may reset its mask
	# when a passenger changes owners. Apply our additional layer after it.
	process_priority = 110
	var start := Time.get_ticks_usec()
	lamps = entries
	if entries.is_empty(): return
	_mesh_materials.clear()
	_ground_materials.clear()
	_near_cells.clear()
	near_min_cell = Vector2i(1 << 30, 1 << 30)
	near_max_cell = -near_min_cell
	cells = {}
	for entry in entries:
		var p: Vector3 = entry.head
		var cell := Vector2i(floori(p.x / 3.2), floori(p.z / 3.2))
		cells[cell] = cells.get(cell, [])
		cells[cell].append(p)
		near_min_cell = Vector2i(mini(near_min_cell.x, cell.x), mini(near_min_cell.y, cell.y))
		near_max_cell = Vector2i(maxi(near_max_cell.x, cell.x), maxi(near_max_cell.y, cell.y))
	for cell in cells:
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var key: Vector2i = cell + Vector2i(dx, dz)
				if not _near_cells.has(key): _near_cells[key] = []
				_near_cells[key].append_array(cells[cell])
	near_min_cell -= Vector2i.ONE
	near_max_cell += Vector2i.ONE
	var heads := PackedVector3Array()
	for entry in entries: heads.append(entry.head)
	var plate: Rect2 = view._ground_plate
	var cached := _field_cache
	var hit: bool = not cached.is_empty() and cached.heads == heads and cached.plate == plate and cached.scale == view.SCALE
	if hit:
		# The same lamps over the same ground plate: reuse the whole field. Scenery
		# edits and rebuilds then skip the raster pass and the GPU texture upload.
		field = cached.field
		bounds = cached.bounds
		pitch = cached.pitch
		size = cached.size
		image_height = cached.image_height
	else:
		bounds = Rect2(Vector2(entries[0].head.x, entries[0].head.z), Vector2.ZERO)
		for entry in entries:
			var p: Vector3 = entry.head
			bounds = bounds.expand(Vector2(p.x, p.z))
		bounds = bounds.merge(Rect2(view._ground_plate.position * view.SCALE, view._ground_plate.size * view.SCALE))
		bounds = bounds.grow(3.3)
		pitch = maxf(TEXEL, maxf(bounds.size.x, bounds.size.y) / 768.0)
		size = Vector2i(ceili(bounds.size.x / pitch), ceili(bounds.size.y / pitch))
		image_height = size.y + 2
		# Sparse rasterization: lamps only touch their own small footprint, so the black
		# rest of the field is never written pixel by pixel. Keep the values of the
		# touched pixels and remember every pixel that was accumulated.
		var values := PackedFloat32Array()
		values.resize(size.x * size.y)
		var touched := PackedInt32Array()
		for entry in entries:
			await _rest()
			var p: Vector3 = entry.head
			var center := (Vector2(p.x, p.z) - bounds.position) / pitch
			var radius := ceili(1.9 / pitch)
			for y in range(maxi(0, floori(center.y - radius)), mini(size.y, ceili(center.y + radius))):
				for x in range(maxi(0, floori(center.x - radius)), mini(size.x, ceili(center.x + radius))):
					var at := bounds.position + Vector2(x + 0.5, y + 0.5) * pitch
					var index := y * size.x + x
					values[index] += contribution(Vector3(at.x, 0.06, at.y), Vector3.UP, p)
					touched.append(index)
		var bytes := PackedByteArray()
		bytes.resize(size.x * image_height * 3)
		for index in touched:
			var value := clampf(values[index], 0, 1)
			var shade := clampi(roundi(Color(value, value, value).linear_to_srgb().r * 255.0), 0, 255)
			var offset := index * 3
			bytes[offset] = shade
			bytes[offset + 1] = shade
			bytes[offset + 2] = shade
		# The bottom row of the ramp feeds the flat top faces; it is only size.x pixels.
		for x in size.x:
			var value := float(x) / maxf(size.x - 1, 1)
			var shade := clampi(roundi(Color(value, value, value).linear_to_srgb().r * 255.0), 0, 255)
			var offset := ((image_height - 1) * size.x + x) * 3
			bytes[offset] = shade
			bytes[offset + 1] = shade
			bytes[offset + 2] = shade
		field = ImageTexture.create_from_image(Image.create_from_data(size.x, image_height, false, Image.FORMAT_RGB8, bytes))
		_field_cache = {"heads": heads, "plate": plate, "scale": view.SCALE, "field": field,
			"bounds": bounds, "pitch": pitch, "size": size, "image_height": image_height}
	await _visit(view.static_root)
	view.camera.cull_mask |= STATIC_LAYER
	build_ms = (Time.get_ticks_usec() - start) / 1000.0
	set_lit(view.source.evening, str(view.source.get("day_phase")) == "night")

static func contribution(at: Vector3, normal: Vector3, light: Vector3) -> float:
	var rx := light.x - at.x
	var ry := light.y - at.y
	var rz := light.z - at.z
	var distance_squared := rx * rx + ry * ry + rz * rz
	if distance_squared < 0.000001 or distance_squared >= REACH_SQUARED: return 0.0
	var distance := sqrt(distance_squared)
	var direction := Vector3(rx, ry, rz) / distance
	var cone := smoothstep(COS_OUTER, COS_INNER, direction.y)
	var falloff := 1.0 - distance / LAMP_RANGE
	return cone * maxf(0, normal.dot(direction)) * falloff * falloff * 0.65

func sample_at(at: Vector3, normal: Vector3) -> float:
	var cell := Vector2i(floori(at.x / 3.2), floori(at.z / 3.2))
	# Every lamp that can reach this cell, gathered once per cell at bake time. The
	# contribution itself still rejects any lamp farther than LAMP_RANGE.
	var nearby = _near_cells.get(cell)
	if nearby == null: return 0.0
	var value := 0.0
	for light in nearby: value += contribution(at, normal, light)
	return clampf(value, 0, 1)

func _near_lamp(node: MeshInstance3D) -> bool:
	var box: AABB = node.global_transform * node.mesh.get_aabb()
	# A low, flat surface reads the ground field at y = 0.06, not the height of its own
	# vertices. A point under a lamp can therefore be lit even when its 3D distance is
	# larger; for such boxes the field's horizontal footprint is enough.
	return _near_box(box, box.position.y < 0.3, false)

## World XZ bounds of a ground batch. Its real local AABB comes from Scenery (washes
## and flat discs reach outside the cell block), with the engine's own bounds and the
## MultiMesh custom AABB as fallbacks for manually built MultiMeshes. The batch is
## near when any lamp head lies within LAMP_RANGE of that footprint.
func _near_lamp_ground(node: MultiMeshInstance3D) -> bool:
	var local: AABB = node.get_meta("ground_aabb", AABB())
	if local.size == Vector3.ZERO: local = node.get_aabb()
	if local.size == Vector3.ZERO and node.multimesh != null: local = node.multimesh.custom_aabb
	if local.size == Vector3.ZERO: return false
	return _near_box(node.global_transform * local, true, true)

## One AABB test shared by meshes and ground. A node outside the XZ area of all lamps
## is rejected in O(1); inside it the existing 3.2 m cells narrow the lamps down to
## the few whose cell touches the box. The result is exactly the linear check.
func _near_box(box: AABB, low: bool, flat_only: bool) -> bool:
	var first := Vector2i(floori(box.position.x / 3.2), floori(box.position.z / 3.2))
	var last := Vector2i(floori(box.end.x / 3.2), floori(box.end.z / 3.2))
	if last.x < near_min_cell.x or first.x > near_max_cell.x \
			or last.y < near_min_cell.y or first.y > near_max_cell.y:
		return false
	var span := (last.x - first.x + 1) * (last.y - first.y + 1)
	if span > lamps.size():
		for entry in lamps:
			if _head_near_box(entry.head, box, low, flat_only): return true
		return false
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var found = _near_cells.get(Vector2i(x, z))
			if found == null: continue
			for head in found:
				if _head_near_box(head, box, low, flat_only): return true
	return false

static func _head_near_box(head: Vector3, box: AABB, low: bool, flat_only: bool) -> bool:
	if not flat_only:
		var closest := Vector3(
			clampf(head.x, box.position.x, box.end.x),
			clampf(head.y, box.position.y, box.end.y),
			clampf(head.z, box.position.z, box.end.z))
		if closest.distance_squared_to(head) < REACH_SQUARED: return true
	if low or flat_only:
		var flat := Vector2(
			clampf(head.x, box.position.x, box.end.x) - head.x,
			clampf(head.z, box.position.z, box.end.z) - head.z)
		if flat.length_squared() < REACH_SQUARED: return true
	return false

## One StandardMaterial3D per source ground material. The duplicate keeps every
## property of the source (diffuse, specular, culling, vertex colours, shadow
## compatibility) and adds the baked lamp field through world-space UV2 triplanar
## mapping, so PowerVR never compiles a custom shader for these MultiMeshes.
func _ground_material_for(source_material: StandardMaterial3D) -> StandardMaterial3D:
	var key := source_material.get_instance_id()
	if _ground_materials.has(key): return _ground_materials[key]
	var material: StandardMaterial3D = source_material.duplicate() as StandardMaterial3D
	if _view != null and _view.get("shadow_compatibility") == true:
		ShadowCompatibility.configure_opaque(material)
	material.emission_enabled = true
	material.emission = Color("ffd597")
	material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	material.emission_on_uv2 = true
	material.emission_texture = field
	material.emission_energy_multiplier = 0.0
	material.texture_repeat = false
	material.uv2_triplanar = true
	material.uv2_world_triplanar = true
	# 150 makes the tiny y scale of the ground tiles (0.002-0.008) underflow the
	# triplanar normal weights to zero in gl_compatibility, which renders black.
	# 10 still selects the top projection on the flat ground and stays finite.
	material.uv2_triplanar_sharpness = 10.0
	var sx := 1.0 / (pitch * float(size.x))
	var sz := 1.0 / (pitch * float(image_height))
	material.uv2_scale = Vector3(sx, 0.0, sz)
	material.uv2_offset = Vector3(-bounds.position.x * sx, 0.0, -bounds.position.y * sz)
	_ground_materials[key] = material
	ground_materials.append(material)
	return material

func _ground_source_material(node: MultiMeshInstance3D) -> StandardMaterial3D:
	if node.material_override is StandardMaterial3D: return node.material_override
	var mesh := node.multimesh.mesh
	if mesh == null or mesh.get_surface_count() == 0: return null
	var material := mesh.surface_get_material(0)
	if material is StandardMaterial3D: return material
	if mesh is PrimitiveMesh and mesh.material is StandardMaterial3D: return mesh.material
	return null

## One baked duplicate per source material. The duplicate depends only on the source
## material and the field, so several surfaces can share it; set_lit() still switches
## every one of them together.
func _mesh_material_for(source_material: StandardMaterial3D) -> StandardMaterial3D:
	var key := source_material.get_instance_id()
	if _mesh_materials.has(key): return _mesh_materials[key]
	var material: StandardMaterial3D = source_material.duplicate()
	material.emission_enabled = true
	material.emission = Color("ffd597")
	material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	material.emission_on_uv2 = true
	material.emission_texture = field
	# The emission field is read inside 0..1; a tiled surface texture (the gravel bed) must keep repeating.
	material.texture_repeat = source_material.get_meta("tiled", false)
	_mesh_materials[key] = material
	materials.append(material)
	return material

func _visit(node: Node) -> void:
	if node.has_meta("animated"): return
	await _rest()
	if not _stays(node): return
	if node is VisualInstance3D:
		layer_originals.append({"node": node, "layers": node.layers})
		node.layers = STATIC_LAYER
	# The base plate, meadow washes and forest/field tiles lie a few millimetres above
	# each other; a MultiMesh cannot be baked through UV2, so the near ones read the
	# world-position field through world-space UV2 triplanar emission. Far ground keeps
	# its shared material untouched.
	if node is MultiMeshInstance3D and node.multimesh != null:
		var kind: String = node.get_meta("scenery_kind", "")
		if kind in GROUND_KINDS and _near_lamp_ground(node):
			var source_material := _ground_source_material(node)
			if source_material != null:
				ground_originals.append({"node": node, "material": node.material_override})
				node.material_override = _ground_material_for(source_material)
	# The static layer is cheap; baking UV2 and duplicating materials is not. The AABB
	# check skips almost every far region and far canopy; a forest canopy that really is
	# beside a lamp is baked like any other static mesh, so the light stays truthful.
	if node is MeshInstance3D and node.mesh != null and _near_lamp(node):
		var mesh := ArrayMesh.new()
		var changed := false
		var transform: Transform3D = node.global_transform
		var normal_basis: Basis = transform.basis.inverse().transposed()
		var field_size := Vector2(size.x, image_height)
		var field_span := size.x - 1
		var flat_uv_y := (image_height - 0.5) / image_height
		for surface in node.mesh.get_surface_count():
			var source_material = node.get_active_material(surface)
			if not source_material is StandardMaterial3D or source_material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED: return
			if not ShadowCompatibility.is_opaque(source_material): return
			var arrays: Array = node.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_NORMAL] == null: return
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uv := PackedVector2Array()
			uv.resize(points.size())
			points = transform * points
			normals = Transform3D(normal_basis, Vector3.ZERO) * normals
			for i in points.size():
				if i & 1023 == 1023:
					await _rest()
					if not _stays(node): return
				var p := points[i]
				var n := normals[i].normalized()
				if n.y > 0.95 and p.y < 0.3:
					var pixel := (Vector2(p.x, p.z) - bounds.position) / pitch
					uv[i] = pixel / field_size
				else:
					var value := sample_at(p, n)
					uv[i] = Vector2((value * field_span + 0.5) / size.x, flat_uv_y)
			arrays[Mesh.ARRAY_TEX_UV2] = uv
			var primitive: int = node.mesh.surface_get_primitive_type(surface) if node.mesh is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
			mesh.add_surface_from_arrays(primitive, arrays)
			mesh.surface_set_material(surface, _mesh_material_for(source_material))
			vertices += points.size()
			changed = true
		if changed:
			originals.append({"node": node, "mesh": node.mesh, "material": node.material_override, "layers": node.layers})
			node.mesh = mesh
			node.material_override = null
			node.layers = STATIC_LAYER
	for child in node.get_children():
		if _stays(child): await _visit(child)


## False for a node put away while the bake waited for a frame, or about to be. Untyped,
## because a freed node cannot be passed as a Node.
static func _stays(node) -> bool:
	return is_instance_valid(node) and not node.is_queued_for_deletion()


## Hands the thread back during a build in slices; the views of tests may not know it.
func _rest() -> void:
	if _view != null and _view.has_method("yield_if_due"): await _view.yield_if_due()

## II-D3D: the baked lamp field burns a step brighter at night; evening
## and day keep the legacy 1.0 (the night key is the phase, so a future
## morning phase can take its own level later).
static func lit_energy(night: bool) -> float:
	return 1.3 if night else 1.0


func set_lit(enabled: bool, night := false) -> void:
	var energy := lit_energy(night) if enabled else 0.0
	for material in materials: material.emission_energy_multiplier = energy
	for material in ground_materials: material.emission_energy_multiplier = energy

func _process(_delta: float) -> void:
	if is_instance_valid(_view): _view.camera.cull_mask |= STATIC_LAYER

func _exit_tree() -> void:
	if is_instance_valid(_view) and is_instance_valid(_view.camera): _view.camera.cull_mask &= ~STATIC_LAYER
	for item in originals:
		if is_instance_valid(item.node):
			item.node.mesh = item.mesh
			item.node.material_override = item.material
	for item in ground_originals:
		if is_instance_valid(item.node): item.node.material_override = item.material
	for item in layer_originals:
		if is_instance_valid(item.node): item.node.layers = item.layers
