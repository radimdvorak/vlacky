extends Node2D
const RoadKind := preload("res://scripts/road_kind.gd")
## Transient artwork only: never joins world arrays, history or saved cargo.
const TrainArt := preload("res://scripts/train_art.gd")
const CarArt := preload("res://scripts/road_car_art.gd")
const BusArt := preload("res://scripts/bus_art.gd")
const CharacterArt := preload("res://scripts/character_art.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const PersonLooks := preload("res://scripts/person_looks.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
const Icons := preload("res://scripts/ui/icons.gd")
var world: Node2D
var plan: Dictionary = {}
var kind := ""
var tint := Color.WHITE
var character := "person"
var _rejection := 0.0


func _ready() -> void:
	z_index = 110
	set_process(false)


func present(value: String, destination: Dictionary, color: Color, passenger := "person") -> void:
	kind = value
	plan = destination
	tint = color
	character = passenger
	modulate.a = 0.85
	_rejection = 0
	set_process(false)
	queue_redraw()


func reject() -> void:
	_rejection = 0.75
	set_process(true)
	queue_redraw()


func clear(force := false) -> void:
	if _rejection > 0 and not force: return
	plan = {}
	_rejection = 0
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	_rejection = maxf(0, _rejection - delta)
	if _rejection == 0: clear(true)
	else: queue_redraw()


func _draw() -> void:
	if plan.is_empty(): return
	var unit: float = world._screen_radius(1)
	var alpha := minf(1, _rejection / 0.2) if _rejection > 0 else 1.0
	var dark: bool = world._evening
	var pending_look := 0
	if character == "person" and world != null:
		pending_look = PersonLookAssign.display_look(PersonLooks.look_for_seed_v1(world.look_counter))
	var ink := (Color("c5e6a8") if dark else Color("538565")) if plan.valid else (Color("f4b28d") if dark else Color("c66c48"))
	for blocker in plan.get("blockers", []):
		draw_arc(blocker, 35 * unit, 0, TAU, 32, Color(ink, alpha * 0.8), 3 * unit, true)
	for pose in plan.poses:
		draw_set_transform(pose.position, pose.get("rotation", 0.0))
		var color := tint if plan.valid else tint.lerp(ink, 0.45)
		# Preserve authored colours of animals while tinting the entire preview.
		if kind == "train" and not plan.get("draw_art", true): pass
		elif kind == "train":
			if pose.get("loco", false): TrainArt.locomotive(self, Color(color, alpha))
			else: TrainArt.wagon(self, Color(color.lightened(0.35), alpha))
		elif kind == "car": CarArt.draw_car(self, color)
		elif kind == "bus": BusArt.draw_bus(self, color)
		elif kind == RoadKind.TRUCK: CarArt.draw_truck(self, color, world._season == "winter")
		elif kind == "boat": BoatArt.draw_hull(self, world._season == "winter")
		elif kind == "pond":
			if plan.has("pond_bank"):
				draw_set_transform(Vector2.ZERO)
				draw_colored_polygon(plan.pond_bank, Color(color, alpha * 0.55))
				draw_colored_polygon(plan.pond_water, Color(color, alpha * 0.8))
		else: CharacterArt.draw_character(self, character, color, world != null and world.christmas_active(), pending_look)
		draw_set_transform(Vector2.ZERO)
		var centre: Vector2 = pose.position
		if plan.get("markers", true): draw_arc(centre, (32 if kind == "train" else 24) * unit, 0, TAU, 32, Color(ink, alpha * 0.6), 2 * unit, true)
	var target: Vector2 = plan.poses[0].position
	var badge := target + Vector2(0, -54 * unit)
	draw_circle(badge, 19 * unit, Color(Color("303d3d") if dark else Color("fff6df"), alpha * 0.95))
	if plan.valid:
		draw_polyline(PackedVector2Array([badge + Vector2(-8, 0) * unit, badge + Vector2(-2, 6) * unit, badge + Vector2(9, -7) * unit]), Color(ink, alpha), 3 * unit, true)
	else:
		var icon := Icons.TRACK if kind == "train" else (Icons.ROAD if kind in RoadKind.ALL else (Icons.BOAT if kind == "boat" else (Icons.POND if kind == "pond" else Icons.WAGON)))
		Icons.draw_icon(self, icon, Rect2(badge - Vector2.ONE * 13 * unit, Vector2.ONE * 26 * unit), Color(ink, alpha))
		if plan.reason in ["occupied", "full", "short"]:
			draw_line(badge + Vector2(-13, 13) * unit, badge + Vector2(13, -13) * unit, Color(ink, alpha), 3 * unit, true)
		elif plan.reason.begins_with("limit"):
			var count := 3 if plan.reason == "limit_track" else 5
			for i in count: draw_circle(badge + Vector2((i - (count - 1) * 0.5) * 7, 24) * unit, 2.5 * unit, Color(ink, alpha))
