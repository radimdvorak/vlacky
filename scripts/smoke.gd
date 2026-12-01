extends Node2D
## Obláčky páry z komína. Jednoduché kroužky, které rostou, stoupají a mizí.

const LIFE := 1.6
const WIND := Vector2(-14.0, -22.0)

var world
var _puffs: Array = []  # [{ "pos": Vector2, "age": float, "size": float }]


func _ready() -> void:
	z_index = 10


func add_puff(pos: Vector2) -> void:
	# Pára vzniklá uvnitř tunelu se nesmí později vynořit z jeho svahu.
	if world != null:
		for feature in world._features:
			if feature.covers(pos): return
	_puffs.append({"pos": pos, "age": 0.0, "size": randf_range(7.0, 11.0)})


func _process(delta: float) -> void:
	if world != null and world.simulation_paused: return
	if _puffs.is_empty():
		return
	for puff in _puffs:
		puff["age"] += delta
		puff["pos"] += WIND * delta
	_puffs = _puffs.filter(func(p): return p["age"] < LIFE)
	queue_redraw()


func _draw() -> void:
	for puff in _puffs:
		var t: float = puff["age"] / LIFE
		var radius: float = puff["size"] * (1.0 + t * 1.8)
		draw_circle(puff["pos"], radius, Color(1, 1, 1, 0.6 * (1.0 - t)))
