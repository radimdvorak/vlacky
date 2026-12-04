extends Node2D
## Obláčky páry z komína. Jednoduché kroužky, které rostou, stoupají a mizí.
## Vánoční mód: z komínku obydleného domku stoupá pomalejší a menší bílý obláček, jednou za
## chvíli; prázdné domky nekouří.

const LIFE := 1.6
const WIND := Vector2(-14.0, -22.0)
const CHIMNEY_LIFE := 3.4
const CHIMNEY_WIND := Vector2(-5.0, -9.0)
const CHIMNEY_INTERVAL := 1.75
const HouseArt := preload("res://scripts/house_art.gd")

var world
var _puffs: Array = []  # [{ "pos": Vector2, "age": float, "size": float, "life": float, "wind": Vector2 }]
var _chimney_timers: Dictionary = {}  # house instance id -> seconds until its next puff


func _ready() -> void:
	z_index = 10


func add_puff(pos: Vector2) -> void:
	# Pára vzniklá uvnitř tunelu se nesmí později vynořit z jeho svahu.
	if world != null:
		for feature in world._features:
			if feature.covers(pos): return
	_puffs.append({"pos": pos, "age": 0.0, "size": randf_range(7.0, 11.0), "life": LIFE, "wind": WIND, "alpha": 0.6})


## A slow, small white puff from a chimney (Christmas mode only, see `_chimneys`).
func add_chimney_puff(pos: Vector2) -> void:
	_puffs.append({"pos": pos, "age": 0.0, "size": randf_range(4.5, 6.5), "life": CHIMNEY_LIFE, "wind": CHIMNEY_WIND, "alpha": 0.9})


func _process(delta: float) -> void:
	if world != null and world.simulation_paused: return
	_chimneys(delta)
	if _puffs.is_empty():
		return
	for puff in _puffs:
		puff["age"] += delta
		puff["pos"] += puff["wind"] * delta
	_puffs = _puffs.filter(func(p): return p["age"] < p["life"])
	queue_redraw()


## Each occupied house with a chimney puffs on its own timer, about every 1.75 s.
func _chimneys(delta: float) -> void:
	if world == null or not world.christmas_active():
		_chimney_timers.clear()
		return
	var seen := {}
	for feature in world._features:
		if not is_instance_valid(feature) or not feature.is_house() or feature.resident() == null: continue
		var id: int = feature.get_instance_id()
		seen[id] = true
		var left: float = _chimney_timers.get(id, randf_range(0.0, CHIMNEY_INTERVAL))
		left -= delta
		if left <= 0.0:
			add_chimney_puff(feature.to_global(HouseArt.chimney_top(feature.kind)))
			left += CHIMNEY_INTERVAL * randf_range(0.9, 1.1)
		_chimney_timers[id] = left
	for id in _chimney_timers.keys():
		if not seen.has(id): _chimney_timers.erase(id)


func _draw() -> void:
	for puff in _puffs:
		var t: float = puff["age"] / puff["life"]
		var radius: float = puff["size"] * (1.0 + t * 1.8)
		draw_circle(puff["pos"], radius, Color(1, 1, 1, puff["alpha"] * (1.0 - t)))
