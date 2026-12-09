extends Node2D
## Obláčky páry z komína. Jednoduché kroužky, které rostou, stoupají a mizí.
## Vánoční mód: z komínku obydleného domku stoupá pomalejší a menší obláček ze tří překrývajících
## se kroužků, jednou za chvíli; mírně vlní do strany a mizí plynule. Je lehce teplý šedobílý, aby
## se oddělil od bílého sněhu. Prázdné domky nekouří.
## Experimentální varianty A, B, C (`smoke_variants.gd`) kreslí z komínů měkké procedurální obláčky
## z pevného poolu; `baseline` zůstává původní kreslení.

const SmokeVariants := preload("res://scripts/smoke_variants.gd")
## 2D clouds whose drawing was skipped while the window culled the 2D world (3D);
## the view calls `redraw_after_cull` when the map is shown again.
const CULLED_DRAWS := "smoke_culled_draws"
## Benchmark A/B only (`perf_fixes`): production defaults are set by `reset()`.
## K1DRAW skips only the drawing while culled, K1UPD also freezes spawning,
## `_covered` and ageing, K1REBUILD also preheats the active sources on return.
static var skip_culled_draws := false
static var skip_culled_updates := false
static var rebuild_after_cull := false
## Cheap counters for the benchmark report (never used by the simulation).
static var drawn := 0
static var skipped_draws := 0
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

var world: Node2D
var _puffs: Array = []  # [{ "pos", "age", "size", "life", "wind", "alpha", "colour", "growth", "lobes", "sway", "sway_amp" }]
var _chimney_timers: Dictionary = {}  # house instance id -> seconds until its next puff
var _loco_timers: Dictionary = {}  # train instance id -> seconds until its next puff
var _seen: Dictionary = {}
var _stale: Array = []
## Obláčky variant: pevný pool slotů, každý slot se po konci života znovu použije. Parametry se
## losují jen při vzniku (`SmokeVariants.spawn` / `spawn_locomotive`).
var _clouds: Array = []
var _live_clouds := 0
var _shown := SmokeVariants.current  # varianta, pro kterou jsou obláčky naplněny
## Benchmark/activity counters of this smoke instance.
var born_total := 0
var born_chimneys := 0
var born_locomotives := 0
var covered_calls := 0
var redraw_requests := 0


func _init() -> void:
	for i in SmokeVariants.POOL: _clouds.append({"live": false})


func _ready() -> void:
	z_index = 10


## Removes all steam: train puffs and chimney clouds (reset, or a new world).
func clear() -> void:
	_puffs.clear()
	_clear_clouds()
	remove_from_group(CULLED_DRAWS)
	queue_redraw()
	redraw_requests += 1


func add_puff(pos: Vector2) -> void:
	# Pára vzniklá uvnitř tunelu se nesmí později vynořit z jeho svahu.
	if _covered(pos): return
	_puffs.append({"pos": pos, "age": 0.0, "size": randf_range(7.0, 11.0), "life": LIFE, "wind": WIND, "alpha": 0.6, "colour": Color.WHITE, "growth": TRAIN_GROWTH, "lobes": _lobes(TRAIN_LOBES, 0.0), "sway": 0.0, "sway_amp": 0.0})
	redraw_requests += 1


func _covered(pos: Vector2) -> bool:
	covered_calls += 1
	if world == null: return false
	for feature in world._features:
		if is_instance_valid(feature) and feature.covers(pos): return true
	return false


## True while the 3D view culls this node's 2D canvas. Outside that window the
## smoke behaves exactly as before, including tests that step `_process` directly.
func _culled() -> bool:
	return get_viewport().canvas_cull_mask & visibility_layer == 0


## One up-to-date redraw after the map returns; K1REBUILD also refreshes the
## clouds of the sources that are active now (no missed frames are replayed).
func redraw_after_cull() -> void:
	remove_from_group(CULLED_DRAWS)
	if rebuild_after_cull: _rebuild_after_cull()
	queue_redraw()
	redraw_requests += 1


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
	var variant_switched := false
	if SmokeVariants.current != _shown:
		variant_switched = _live_clouds > 0
		_clear_clouds()
		_chimney_timers.clear()  # The next variant starts its own irregular timers.
		_loco_timers.clear()
		_shown = SmokeVariants.current
	# In 3D the map is culled: skip the whole visual update so no clouds are
	# spawned or aged. The view calls `redraw_after_cull` when the 2D map returns.
	if skip_culled_updates and _culled():
		if not is_in_group(CULLED_DRAWS): add_to_group(CULLED_DRAWS)
		return
	_chimneys(delta)
	_locomotives(delta)
	var clouds_before := _live_clouds
	_advance_clouds(delta)
	if _puffs.is_empty():
		if variant_switched or clouds_before > 0 or _live_clouds > 0:
			queue_redraw()
			redraw_requests += 1
		return
	for puff in _puffs:
		puff["age"] += delta
		puff["pos"] += puff["wind"] * delta
	_puffs = _puffs.filter(func(p): return p["age"] < p["life"])
	queue_redraw()
	redraw_requests += 1


## Each occupied house with a chimney puffs on its own timer, about every 1.75 s (baseline), or on
## the variant's own irregular timer. The smoke shows in the Christmas mode, or everywhere when
## `SmokeVariants.all_seasons` is set for the comparison renders.
func _chimneys(delta: float) -> void:
	if world == null or not _smoking():
		_chimney_timers.clear()
		return
	var variant := SmokeVariants.is_variant()
	_seen.clear()
	for feature in world._features:
		if not is_instance_valid(feature) or not feature.is_house() or feature.resident() == null: continue
		var id: int = feature.get_instance_id()
		_seen[id] = true
		var interval: float = SmokeVariants.interval() if variant else CHIMNEY_INTERVAL
		var left: float = (randf() * interval) if not _chimney_timers.has(id) else float(_chimney_timers[id])
		left -= delta
		if left <= 0.0:
			var at: Vector2 = feature.to_global(HouseArt.chimney_top(feature.kind))
			if variant:
				_add_cloud(at, SmokeVariants.spawn())
				left += SmokeVariants.next_interval()
			else:
				add_chimney_puff(at)
				left += CHIMNEY_INTERVAL * randf_range(0.9, 1.1)
		_chimney_timers[id] = left
	if _seen.size() < _chimney_timers.size():
		_prune_timers(_chimney_timers)


## Year-round locomotive steam for variants A/B/C: standing locomotives emit a gentle puff every
## ~2.7 s; moving locomotives scale puff frequency smoothly with actual speed (0.5x to 2x).
## No steam spawns while inside a depot or covered by a tunnel.
func _locomotives(delta: float) -> void:
	if world == null or not SmokeVariants.is_variant():
		_loco_timers.clear()
		return
	_seen.clear()
	for train in world._trains:
		if not is_instance_valid(train) or train.cars.is_empty() or train.garage != null or not train.cars[0].visible:
			continue
		var at: Vector2 = train.cars[0].to_global(Vector2(14, 0))
		if _covered(at): continue
		var id: int = train.get_instance_id()
		_seen[id] = true
		var interval: float = SmokeVariants.locomotive_interval(train._speed)
		var left: float = (randf() * interval) if not _loco_timers.has(id) else minf(float(_loco_timers[id]), interval)
		left -= delta
		if left <= 0.0:
			_add_cloud(at, SmokeVariants.spawn_locomotive(train._speed))
			left += SmokeVariants.locomotive_next_interval(train._speed)
		_loco_timers[id] = left
	if _seen.size() < _loco_timers.size():
		_prune_timers(_loco_timers)


func _prune_timers(timers: Dictionary) -> void:
	_stale.clear()
	for id in timers:
		if not _seen.has(id): _stale.append(id)
	for id in _stale:
		timers.erase(id)


func _smoking() -> bool:
	return world.christmas_active() or SmokeVariants.all_seasons


func _add_cloud(at: Vector2, spawned: Dictionary) -> void:
	if spawned.is_empty(): return
	for cloud in _clouds:
		if cloud["live"]: continue
		cloud.merge(spawned, true)
		cloud.merge({"live": true, "age": 0.0, "pos": at}, true)
		_live_clouds += 1
		_count_born(spawned)
		return


## Places one cloud of an active source with a random age and the matching drift,
## so the map does not restart from an empty sky after a 3D visit.
func _preheat_cloud(at: Vector2, spawned: Dictionary) -> void:
	if spawned.is_empty() or _live_clouds >= SmokeVariants.POOL: return
	var age := randf() * float(spawned["life"]) * 0.45
	var drift := Vector2(-SmokeVariants.WIND_2D * float(spawned["wind"]), -SmokeVariants.RISE_2D * float(spawned["rise"]))
	for cloud in _clouds:
		if cloud["live"]: continue
		cloud.merge(spawned, true)
		cloud.merge({"live": true, "age": age, "pos": at + drift * age}, true)
		_live_clouds += 1
		_count_born(spawned)
		return


func _count_born(spawned: Dictionary) -> void:
	born_total += 1
	if spawned.has("loco"):
		born_locomotives += 1
	else:
		born_chimneys += 1


## K1REBUILD: clear the pool and preheat one or two clouds at the sources that
## are active now. Moving locomotives join naturally; no missed frame is replayed.
func _rebuild_after_cull() -> void:
	_clear_clouds()
	_puffs.clear()
	_chimney_timers.clear()
	_loco_timers.clear()
	if world != null:
		if _smoking():
			for feature in world._features:
				if not is_instance_valid(feature) or not feature.is_house() or feature.resident() == null: continue
				var at: Vector2 = feature.to_global(HouseArt.chimney_top(feature.kind))
				_preheat_cloud(at, SmokeVariants.spawn())
				_preheat_cloud(at, SmokeVariants.spawn())
		for train in world._trains:
			if not is_instance_valid(train) or train.cars.is_empty() or train.garage != null or not train.cars[0].visible: continue
			if train._speed > SmokeVariants.LOCO_IDLE_SPEED: continue
			var at: Vector2 = train.cars[0].to_global(Vector2(14, 0))
			if _covered(at): continue
			_preheat_cloud(at, SmokeVariants.spawn_locomotive(0.0))


func _advance_clouds(delta: float) -> void:
	if _live_clouds == 0: return
	for cloud in _clouds:
		if not cloud["live"]: continue
		cloud["age"] += delta
		if cloud["age"] >= cloud["life"]:
			cloud["live"] = false
			_live_clouds -= 1
			continue
		# Drift on the wind to the left and rise; the wind is a share of the full strength.
		cloud["pos"] += Vector2(-SmokeVariants.WIND_2D * cloud["wind"], -SmokeVariants.RISE_2D * cloud["rise"]) * delta


func _clear_clouds() -> void:
	for cloud in _clouds: cloud["live"] = false
	_live_clouds = 0


func _draw() -> void:
	if skip_culled_draws and _culled():
		if not is_in_group(CULLED_DRAWS): add_to_group(CULLED_DRAWS)
		skipped_draws += 1
		return
	drawn += 1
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
	if _live_clouds > 0: _draw_clouds()


## The variant clouds: one textured soft silhouette each, turned, stretched along the wind when the
## variant asks for it (C), and faded in and out smoothly.
func _draw_clouds() -> void:
	var atlas := SmokeVariants.atlas()
	var along := Vector2(-1.0, 0.0)  # The wind blows to the left; stretch runs along this axis.
	var stretch := float(SmokeVariants.params().get("stretch", 0.0))
	for cloud in _clouds:
		if not cloud["live"]: continue
		var t: float = cloud["age"] / cloud["life"]
		var size: float = cloud["birth_2d"] * SmokeVariants.growth_at(cloud["growth"], t)
		var colour := Color(1.0, 1.0, 1.0, cloud["alpha"] * SmokeVariants.fade_at(t))
		var sway: float = sin(cloud["age"] * 2.1 + cloud["sway"]) * cloud["sway_amp"] * t
		var centre: Vector2 = cloud["pos"] + Vector2(sway, 0.0)
		var turn: float = cloud["angle"] + cloud["spin"] * cloud["age"]
		# Explicit axes (Transform2D.rotated would turn the origin as well): the turned unit axes,
		# stretched along the wind by `stretch` (C), and the vertical axis scaled by the cloud's aspect.
		var x_axis: Vector2 = Vector2.RIGHT.rotated(turn)
		var y_axis: Vector2 = Vector2.DOWN.rotated(turn) * float(cloud["aspect"])
		var across := Vector2(-along.y, along.x)
		x_axis += along * (along.dot(x_axis) * stretch) - across * (across.dot(x_axis) * 0.25 * stretch)
		y_axis += along * (along.dot(y_axis) * stretch) - across * (across.dot(y_axis) * 0.25 * stretch)
		draw_set_transform_matrix(Transform2D(x_axis, y_axis, centre))
		draw_texture_rect_region(atlas, Rect2(-size * 0.5, -size * 0.5, size, size), SmokeVariants.cell_rect(cloud["cell"]), colour)
	draw_set_transform_matrix(Transform2D.IDENTITY)
