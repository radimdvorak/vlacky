extends Node
## Bounded per-world atlas. Original vectors also cover first-frame/new-colour misses.
const RoadKind := preload("res://scripts/road_kind.gd")
const RoadArt := preload("res://scripts/road_car_art.gd")
const BusArt := preload("res://scripts/bus_art.gd")
const TrainArt := preload("res://scripts/train_art.gd")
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

func paint(canvas: CanvasItem, kind: String, color: Color, braking := false, lights := false, winter := false) -> bool:
	# Per-primitive fading is not equivalent to fading a flattened picture.
	# Preserve the original compositing while carrying/fading an object.
	var parent: Node = canvas
	while parent != null:
		if parent is CanvasItem and (parent.modulate.a < 0.999 or (parent == canvas and parent.self_modulate.a < 0.999)):
			canvas.material = null
			return false
		parent = parent.get_parent()
	var key := [kind, color, braking, lights]
	if kind == RoadKind.TRUCK: key.append(winter)
	if not _slots.has(key):
		if _slots.size() >= MAX_PAGES * PAGE_SLOTS:
			canvas.material = null
			return false
		var page_index := _slots.size() / PAGE_SLOTS
		if page_index >= _pages.size(): _new_page()
		var page: Dictionary = _pages[page_index]
		_slots[key] = {"page": page_index, "slot": page.art.items.size()}
		page.art.add(key)
		page.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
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
	for page in _pages:
		page.ready = page.art.rendered
		if page.ready < page.art.items.size():
			page.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	for reference in _waiting.values():
		var canvas = reference.get_ref()
		if is_instance_valid(canvas): canvas.queue_redraw()
	_waiting.clear()

## One canvas item for each picture: it keeps its draw commands, so a new picture runs the
## drawing of that one only, while the viewport renders the whole page again.
class Sheet extends Node2D:
	var items: Array = []
	## Pictures from the first slot on that have been drawn.
	var rendered := 0
	func add(entry: Array) -> void:
		items.append(entry)
		add_child(picture())
	func picture() -> Picture:
		return Picture.new()

class Picture extends Node2D:
	func _draw() -> void:
		var sheet := get_parent() as Sheet
		var i := get_index()
		var entry: Array = sheet.items[i]
		draw_set_transform(Vector2(i % COLUMNS, i / COLUMNS) * CELL + CELL * 0.5)
		if entry[0] == "car": RoadArt.draw_car(self, entry[1], entry[2], entry[3], false)
		elif entry[0] == "bus": BusArt.draw_bus(self, entry[1], entry[2], entry[3])
		elif entry[0] == RoadKind.TRUCK: RoadArt.draw_truck(self, entry[1], entry[4], entry[2], entry[3])
		elif entry[0] == "loco": TrainArt.locomotive(self, entry[1])
		else: TrainArt.wagon(self, entry[1])
		sheet.rendered = maxi(sheet.rendered, i + 1)
