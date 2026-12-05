extends Node2D
## Obláčky páry z komína. Jednoduché kroužky, které rostou, stoupají a mizí.
## Vánoční mód: z komínku obydleného domku stoupá pomalejší a menší obláček ze tří překrývajících
## se kroužků, jednou za chvíli; mírně vlní do strany a mizí plynule. Je lehce teplý šedobílý, aby
## se oddělil od bílého sněhu. Prázdné domky nekouří.

const LIFE := 1.6
const WIND := Vector2(-14.0, -22.0)
const CHIMNEY_LIFE := 3.4
const CHIMNEY_WIND := Vector2(-5.0, -9.0)
const CHIMNEY_INTERVAL := 1.75
## Warm grey-white: it stands apart from the white snow on the roofs and the ground.
const CHIMNEY_COLOR := Color(0.84, 0.82, 0.8)
## Radius at birth (small, right above the chimney) and how much it grows over its life.
const CHIMNEY_SIZE := Vector2(3.2, 4.2)
const CHIMNEY_GROWTH := 1.2
## Three overlapping circles, each as (offset from the middle in radii, relative size).
const CHIMNEY_LOBES := [[Vector2(0.0, 0.0), 1.0], [Vector2(0.8, -0.3), 0.78], [Vector2(-0.7, -0.2), 0.72]]
const TRAIN_LOBES := [[Vector2.ZERO, 1.0]]
const TRAIN_GROWTH := 1.8
const HouseArt := preload("res://scripts/house_art.gd")

var world
var _puffs: Array = []  # [{ "pos", "age", "size", "life", "wind", "alpha", "colour", "growth", "lobes", "sway", "sway_amp" }]
var _chimney_timers: Dictionary = {}  # house instance id -> seconds until its next puff


func _ready() -> void:
	z_index = 10


func add_puff(pos: Vector2) -> void:
	# Pára vzniklá uvnitř tunelu se nesmí později vynořit z jeho svahu.
	if world != null:
		for feature in world._features:
			if feature.covers(pos): return
	_puffs.append({"pos": pos, "age": 0.0, "size": randf_range(7.0, 11.0), "life": LIFE, "wind": WIND, "alpha": 0.6, "colour": Color.WHITE, "growth": TRAIN_GROWTH, "lobes": _lobes(TRAIN_LOBES, 0.0), "sway": 0.0, "sway_amp": 0.0})


## A slow, small cloud from a chimney (Christmas mode only, see `_chimneys`): three circles turned a
## little at random, and a soft sideways wobble that grows as it rises.
func add_chimney_puff(pos: Vector2) -> void:
	_puffs.append({"pos": pos, "age": 0.0, "size": randf_range(CHIMNEY_SIZE.x, CHIMNEY_SIZE.y), "life": CHIMNEY_LIFE, "wind": CHIMNEY_WIND, "alpha": 0.9, "colour": CHIMNEY_COLOR, "growth": CHIMNEY_GROWTH, "lobes": _lobes(CHIMNEY_LOBES, randf_range(-0.5, 0.5)), "sway": randf() * TAU, "sway_amp": randf_range(2.0, 3.0)})


## The lobes of one cloud: the template turned by `tilt` radians.
func _lobes(template: Array, tilt: float) -> Array:
	var lobes := []
	for lobe in template:
		lobes.append({"offset": (lobe[0] as Vector2).rotated(tilt), "scale": lobe[1]})
	return lobes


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
		var grow: float = puff["size"] * (1.0 + t * puff.get("growth", TRAIN_GROWTH))
		var colour: Color = puff.get("colour", Color.WHITE)
		# The cloud holds its colour for a while, then fades smoothly to nothing at the end of its life.
		colour.a = puff["alpha"] * (1.0 - smoothstep(0.35, 1.0, t))
		var sway := Vector2(sin(puff["age"] * 2.1 + puff.get("sway", 0.0)) * puff.get("sway_amp", 0.0) * t, 0.0)
		var centre: Vector2 = puff["pos"] + sway
		for lobe in puff.get("lobes", [{"offset": Vector2.ZERO, "scale": 1.0}]):
			draw_circle(centre + lobe["offset"] * grow, grow * lobe["scale"], colour)
