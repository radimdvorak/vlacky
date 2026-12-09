extends Node
## Bounded per-world atlas. Original vectors also cover first-frame/new-colour misses.
const RoadArt := preload("res://scripts/road_car_art.gd")
const BusArt := preload("res://scripts/bus_art.gd")
const TrainArt := preload("res://scripts/train_art.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const SCALE := 3.0
const CELL := Vector2(64, 40)
const COLUMNS := 8
const PAGE_SLOTS := 32
const MAX_PAGES := 4
var _pages: Array = []
var _slots: Dictionary = {}
var _waiting: Dictionary = {}
var _material := CanvasItemMaterial.new()

func _ready() -> void:
	_material.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	RenderingServer.frame_post_draw.connect(_finish_pages)

static func find(canvas: Node) -> Node:
	var node := canvas
	while node != null:
		if node.has_meta("vehicle_atlas"): return node.get_meta("vehicle_atlas")
		node = node.get_parent()
	return null

func paint(canvas: CanvasItem, kind: String, color: Color, braking := false, lights := false) -> bool:
	# Per-primitive fading is not equivalent to fading a flattened picture.
	# Preserve the original compositing while carrying/fading an object.
	var parent: Node = canvas
	while parent != null:
		if parent is CanvasItem and (parent.modulate.a < 0.999 or (parent == canvas and parent.self_modulate.a < 0.999)):
			canvas.material = null
			return false
		parent = parent.get_parent()
	var key := [kind, color, braking, lights]
	if not _slots.has(key):
		Probe.d_begin("vehicle_atlas.paint_miss")
		if _slots.size() >= MAX_PAGES * PAGE_SLOTS:
			canvas.material = null
			Probe.d_end()
			return false
		var page_index := _slots.size() / PAGE_SLOTS
		if page_index >= _pages.size(): _new_page()
		var page: Dictionary = _pages[page_index]
		var slot: int = page.art.items.size()
		page.art.items.append(key)
		_slots[key] = {"page": page_index, "slot": slot}
		Probe.q_count("vehicle_atlas.Sheet")
		page.art.queue_redraw()
		Probe.q_count("vehicle_atlas.update_once")
		page.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		Probe.d_end()
	var entry: Dictionary = _slots[key]
	var page: Dictionary = _pages[entry.page]
	if entry.slot >= page.ready:
		_waiting[canvas.get_instance_id()] = weakref(canvas)
		canvas.material = null
		return false
	canvas.material = _material
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var crop := Rect2(-18, -12, 38, 26) if kind == "car" else Rect2(-32, -20, 64, 40)
	var origin := Vector2(entry.slot % COLUMNS, entry.slot / COLUMNS) * CELL + CELL * 0.5
	canvas.draw_texture_rect_region(page.texture, crop, Rect2((origin + crop.position) * SCALE, crop.size * SCALE))
	return true

func _new_page() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(CELL * Vector2(COLUMNS, PAGE_SLOTS / COLUMNS) * SCALE)
	viewport.world_2d = World2D.new()
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var art := Sheet.new()
	art.scale = Vector2.ONE * SCALE
	viewport.add_child(art)
	_pages.append({"viewport": viewport, "art": art, "texture": viewport.get_texture(), "ready": 0})

func _finish_pages() -> void:
	Probe.d_begin("vehicle_atlas.finish_pages")
	for page in _pages:
		page.ready = page.art.rendered
		if page.ready < page.art.items.size():
			Probe.q_count("vehicle_atlas.Sheet")
			page.art.queue_redraw()
			Probe.q_count("vehicle_atlas.update_once")
			page.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	for reference in _waiting.values():
		var canvas = reference.get_ref()
		if is_instance_valid(canvas): canvas.queue_redraw()
	_waiting.clear()
	Probe.d_end()

class Sheet extends Node2D:
	var items: Array = []
	var rendered := 0
	func _draw() -> void:
		Probe.d_begin("draw:vehicle_atlas.Sheet")
		for i in items.size():
			var entry: Array = items[i]
			draw_set_transform(Vector2(i % COLUMNS, i / COLUMNS) * CELL + CELL * 0.5)
			if entry[0] == "car": RoadArt.draw_car(self, entry[1], entry[2], entry[3], false)
			elif entry[0] == "bus": BusArt.draw_bus(self, entry[1], entry[2], entry[3])
			elif entry[0] == "loco": TrainArt.locomotive(self, entry[1])
			else: TrainArt.wagon(self, entry[1])
		rendered = items.size()
		Probe.d_end()
