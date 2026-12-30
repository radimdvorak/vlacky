extends Node3D
## Shared lamps: batched bodies, cached static illumination, bounded live lights.
const POST_RADIUS := 0.045
const POST_HEIGHT := 1.48
const FOOT_RADIUS := 0.09
const FOOT_HEIGHT := 0.10
const HEAD_CENTER := Vector3(0.34, 1.45, 0)
const HEAD_SIZE := Vector3(0.25, 0.08, 0.22)
const WINTER_HEAD_CENTER := Vector3(0.34, 1.51, 0)
const WINTER_HEAD_SIZE := Vector3(0.27, 0.04, 0.24)

var view
var entries: Array = []
var light_limit := 0
var slots: Array = []
var desired: Array = []
var _next_selection := 0.0
var _head_material: StandardMaterial3D
var _halos: Node3D
var _heads: Node3D
var _lit := false
var _lit_night := false
var _pool_material: ShaderMaterial
var selection_changes := 0
var hybrid := false
var baked_only := false
var static_light
var lod_limit := 0
## Merged post bodies by season. The mesh is independent of the world, so a rebuild
## does not have to pack the same few primitives again.
static var _bodies: Dictionary = {}

func configure(renderer, poses: Array, limit: int) -> void:
	view = renderer
	entries = poses.duplicate(true)
	light_limit = limit
	for child in get_children(): child.free()
	slots.clear()
	desired.clear()
	selection_changes = 0
	_next_selection = 0
	var body_mesh: Mesh = _body_mesh()
	var body_material: Material = view.vertex_material()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.07
	head_mesh.height = 0.10
	head_mesh.radial_segments = 8
	head_mesh.rings = 3
	_head_material = StandardMaterial3D.new()
	_head_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_heads = Node3D.new()
	# Hybrid lighting never draws the ground glow: the baked field already covers it.
	# The empty node stays, so callers may still read `_halos.visible` in both modes.
	_halos = Node3D.new()
	add_child(_heads)
	add_child(_halos)
	var patch: QuadMesh
	var patch_material: ShaderMaterial
	if not hybrid:
		patch = QuadMesh.new()
		patch.size = Vector2.ONE * 2.7
		patch_material = ShaderMaterial.new()
		patch_material.shader = preload("res://scripts/view3d/lamp_pool.gdshader")
		_pool_material = patch_material
	var regions := {}
	for entry in entries:
		var inward: Vector2 = -entry.outward
		entry.pose = Transform3D(Basis(Vector3.UP, -inward.angle()), view.point(entry.position, entry.height))
		entry.head = entry.pose * Vector3(0.34, 1.38, 0)
		var key := Vector2i(floori(entry.head.x / 8), floori(entry.head.z / 8))
		if not regions.has(key): regions[key] = {"body": [], "heads": [], "pools": []}
		regions[key].body.append(entry.pose)
		regions[key].heads.append(Transform3D(Basis.IDENTITY, entry.head))
		regions[key].pools.append(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(entry.head.x, entry.height + 0.022, entry.head.z)))
	for region in regions.values():
		if view.has_method("yield_if_due"): await view.yield_if_due()
		_batch(self, body_mesh, body_material, region.body)
		_batch(_heads, head_mesh, _head_material, region.heads)
		if not hybrid: _batch(_halos, patch, patch_material, region.pools)
	if hybrid:
		static_light = preload("res://scripts/view3d/static_lamp_light.gd").new()
		add_child(static_light)
		await static_light.bake(view, entries)
	_update_lit(is_instance_valid(static_light))

## The body of a lamp post in the current season, built once. Colours live in the
## vertices; the current view still supplies the material (shadow compatibility).
func _body_mesh() -> Mesh:
	var winter: bool = view.source.season == "winter"
	var script: Script = view.get_script() as Script
	var key := "%d|%s" % [script.get_instance_id() if script != null else 0, winter]
	if not _bodies.has(key):
		var template := Node3D.new()
		add_child(template)
		view.cylinder(template, POST_RADIUS, POST_HEIGHT, Vector3.UP * (POST_HEIGHT * 0.5), Color("59686b"))
		view.cylinder(template, FOOT_RADIUS, FOOT_HEIGHT, Vector3.UP * (FOOT_HEIGHT * 0.5), Color("6f7c78"))
		var arm: Node3D = view.cylinder(template, 0.035, 0.34, Vector3(0.16, 1.46, 0), Color("59686b"))
		arm.rotation.z = PI * 0.5
		view.box(template, HEAD_SIZE, HEAD_CENTER, Color("63716e"))
		if winter: view.box(template, WINTER_HEAD_SIZE, WINTER_HEAD_CENTER, Color("eff2e9"))
		view.pack_meshes(template)
		var body: MeshInstance3D = template.get_child(0)
		_bodies[key] = body.mesh
		template.free()
	return _bodies[key]

## Live reflectors are only needed while lit. Creating them during a daytime rebuild
## costs a few milliseconds per light on the tablet and they would stay invisible.
func _ensure_slots() -> void:
	while slots.size() < light_limit:
		var light := SpotLight3D.new()
		light.light_color = Color("ffd597")
		light.light_energy = 0.0
		light.spot_range = 3.2
		light.spot_angle = 48
		light.spot_attenuation = 1.0
		light.shadow_enabled = false
		light.rotation.x = -PI * 0.5
		if hybrid: light.light_cull_mask = 3
		add_child(light)
		slots.append({"node": light, "index": -1, "fade": 0.0})
	while slots.size() > light_limit:
		var extra = slots.pop_back()
		extra.node.free()

func _batch(parent: Node3D, mesh: Mesh, material: Material, poses: Array) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = poses.size()
	for i in poses.size(): multi.set_instance_transform(i, poses[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)

## II-D3D night look (materials and existing lights only): at night the
## lamp heads burn warmer/brighter, the ground pools deepen and the
## existing bounded spots run hotter. Day and evening keep the legacy
## values exactly; the boost keys off the phase, ready for II-C morning.
static func head_color(night: bool) -> Color:
	return Color(1.30, 1.02, 0.62) if night else Color("ffe6a9")


static func pool_strength(night: bool) -> float:
	return 0.26 if night else 0.16


static func slot_energy(night: bool) -> float:
	return 0.85 if night else 0.65


## Phase of a view source that may be a WorldState or a plain stub
## Dictionary in tests (older stubs have no day_phase key at all).
static func phase_of(source) -> String:
	if source == null:
		return ""
	return str(source.get("day_phase"))


func _update_lit(static_done := false) -> void:
	_lit = view.source.evening
	_lit_night = phase_of(view.source) == "night"
	_head_material.albedo_color = head_color(_lit_night) if _lit else Color("b9c4bc")
	_halos.visible = _lit and not hybrid
	if _pool_material != null:
		_pool_material.set_shader_parameter("strength", pool_strength(_lit_night))
	if _lit: _ensure_slots()
	# bake() already applied the evening state to the static light; do not repeat it
	# during configure().
	if not static_done and is_instance_valid(static_light): static_light.set_lit(_lit, _lit_night)

func _process(delta: float) -> void:
	if view == null: return
	if _lit != view.source.evening or _lit_night != (phase_of(view.source) == "night"): _update_lit()
	_next_selection -= delta
	if _next_selection <= 0:
		_next_selection = 0.25
		var was_lit := lod_limit > 0
		lod_limit = light_limit
		if hybrid:
			# 4 in a vehicle, 2 close to the ground, 0 in a wide overview.
			var height: float = view.camera.global_position.y
			if baked_only: lod_limit = 0
			elif height > (10.0 if was_lit else 9.0): lod_limit = 0
			elif height > 3.0: lod_limit = mini(2, light_limit)
		var nearby: Array = []
		var focus: Vector3 = view.camera.global_position
		if focus.y > 4.0:
			var ground = Plane(Vector3.UP, 0).intersects_ray(focus, -view.camera.global_basis.z)
			if ground != null: focus = ground
		for i in entries.size():
			var distance: float = focus.distance_squared_to(entries[i].head)
			if distance < 100.0: nearby.append({"index": i, "distance": distance * (0.8 if i in desired else 1.0)})
		nearby.sort_custom(func(a, b): return a.distance < b.distance)
		desired = nearby.slice(0, lod_limit).map(func(entry): return entry.index) if _lit else []
	for slot in slots:
		var wanted: bool = slot.index in desired
		slot.fade = move_toward(slot.fade, 1.0 if wanted else 0.0, delta * 4)
		if not wanted and slot.fade <= 0:
			slot.index = -1
			for index in desired:
				if slots.any(func(other): return other.index == index): continue
				slot.index = index
				slot.node.position = entries[index].head
				selection_changes += 1
				break
		slot.node.light_energy = slot_energy(_lit_night) * slot.fade
		slot.node.visible = slot.fade > 0

func active_lights() -> int:
	return slots.filter(func(slot): return slot.node.visible and slot.node.light_energy > 0.01).size()
