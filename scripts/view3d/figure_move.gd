extends Node3D
## Moving a figure in the 3D view without dragging: the first tap picks it (a ring
## under it), golden rings show the free swing, slide, bench and bed places, the house doors and
## the places at an observatory, and
## a tap near one sends the figure there.

const RING_COLOR := Color("e8b64a")
const PICK_COLOR := Color("fff1c7")
const RADIUS := 0.3
## Tap distance to a place, as a share of the picture height.
const REACH := 0.075

var mode  # view_mode: world, view, viewport
var selected := 0
var _spots: Array = []
var _hints: Array[MeshInstance3D] = []
var _pick_ring: MeshInstance3D
var _materials: Dictionary = {}


func _init(owner_mode) -> void:
	mode = owner_mode
	set_process(false)


func _ring(color: Color, scale := 1.0) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.outer_radius = RADIUS * scale
	torus.inner_radius = RADIUS * scale * 0.78
	torus.rings = 20
	torus.ring_segments = 4
	ring.mesh = torus
	ring.scale = Vector3(1, 0.1, 1)
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		material.no_depth_test = true
		material.render_priority = 10
		_materials[color] = material
	ring.material_override = _materials[color]
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	return ring


## Picks (or, tapped again, releases) a figure and shows where it may go.
func select(id: int) -> void:
	if id == selected:
		clear()
		return
	clear()
	var item = _item(id)
	if item == null: return
	selected = id
	_spots = mode.world.play_spots(item).filter(func(spot): return spot.free)
	_spots.append_array(mode.world.observatory_goals(item))
	for spot in _spots:
		# The door of the figure's own house is marked with a bigger ring.
		var ring := _ring(RING_COLOR, 1.4 if spot.get("own", false) else 1.0)
		ring.position = mode.view.point(spot.point, spot.get("height", 0.0) + 0.05)
		_hints.append(ring)
	_pick_ring = _ring(PICK_COLOR, 0.8)
	set_process(true)
	_follow()


func clear() -> void:
	selected = 0
	_spots.clear()
	for ring in _hints: ring.queue_free()
	_hints.clear()
	if _pick_ring != null: _pick_ring.queue_free()
	_pick_ring = null
	set_process(false)


func _item(id: int):
	for item in mode.world._cargo:
		if is_instance_valid(item) and item.get_instance_id() == id: return item
	return null


## Tap at `screen` (picture pixels): sends the picked figure to the place near it.
func send_to(screen: Vector2) -> bool:
	if selected == 0: return false
	var best: Dictionary = {}
	var nearest: float = mode.viewport.size.y * REACH
	for spot in _spots:
		var at: Vector2 = mode.view.camera.unproject_position(mode.view.point(spot.point, spot.get("height", 0.0) + 0.05))
		var distance := at.distance_to(screen)
		if distance < nearest:
			nearest = distance
			best = spot
	if best.is_empty(): return false
	var id := selected
	clear()
	return mode.world.request_figure_move(id, best.feature, best.slot, true)


func _process(_delta: float) -> void:
	if selected == 0 or _item(selected) == null or not mode.view.payloads.has(selected): clear()
	else: _follow()


func _follow() -> void:
	var model: Node3D = mode.view.payloads.get(selected)
	if model == null or _pick_ring == null: return
	_pick_ring.position = Vector3(model.position.x, model.position.y + 0.02, model.position.z)
