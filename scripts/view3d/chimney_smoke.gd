extends RefCounted
## Pomalý bílý kouř z komínků obydlených domků ve 3D. Celý svět sdílí jeden MultiMeshInstance3D,
## každý obláček je sdílený měkký mráček (několik kuliček v jednom meshi). Pevných míst je SLOTS;
## volné místo má nulové měřítko, takže se za běhu nic nepřidává ani nemaže. Stav (stáří, čas do
## dalšího obláčku, natočení) je živý: nepatří do podpisu přestavby 3D a stojí mimo statický strom
## světa. Kouř se skryje v dálce jako drobnosti.
## Experimentální varianty A, B, C (`smoke_variants.gd`) kreslí billboardy se sdílenými procedurálními
## texturami v jiném MultiMeshi s pevným poolem `SmokeVariants.POOL`; `baseline` zůstává původní kouř.

const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const SmokeVariants := preload("res://scripts/smoke_variants.gd")
const SLOTS := 48
const LIFE := 3.2
## About 2–3 puffs are alive over one chimney at a time (LIFE / INTERVAL).
const INTERVAL := 1.2
## Drift of one puff in 3D units per second (up and a little to the side of the wind).
const RISE := Vector3(-0.05, 0.22, 0.0)
## Radius of the cloud at birth and at its widest, before it shrinks away at the end of life.
const RADIUS := Vector2(0.12, 0.22)
## Slow turn of each puff (radians per second), spread out by a random sign and speed per puff.
const SPIN_MAX := 0.5
## Where a free slot waits: a zero-size puff far below the ground (a value, not a constant).
var _hidden := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -1000, 0))

var node: MultiMeshInstance3D
var _parent: Node3D
var _multimesh: MultiMesh
var _ages := PackedFloat32Array()  # Seconds alive per slot, -1 for a free slot.
var _spins := PackedFloat32Array()  # Turn speed per slot (radians per second).
var _phases := PackedFloat32Array()  # Start angle and sway offset per slot.
var _bases: Array[Vector3] = []
var _timers: Dictionary = {}  # Chimney key -> seconds until its next puff.
var _range := 0.0  # Distance from the camera beyond which a puff is hidden (distance detail).
var _baseline_dirty := false
## Varianty: billboardy v jednom MultiMeshi se sdíleným atlasem; stav je pevný pool slotů.
var cloud_node: MultiMeshInstance3D
var _cloud_multimesh: MultiMesh
var _cloud_material: ShaderMaterial
var _clouds: Array = []  # POOL dictionaries, reused after each cloud's life ends.
var _cloud_timers: Dictionary = {}
var _loco_timers: Dictionary = {}
var _cloud_live := 0
var _clouds_dirty := false
var _in_range := 0
var _shown := SmokeVariants.current  # Varianta, pro kterou je pool naplněn.
var _evening := false
var _seen: Dictionary = {}
var _stale: Array = []

## Billboard shader for the variant clouds. Each instance carries its silhouette (cell), its turn, its
## alpha and its aspect in INSTANCE_CUSTOM (only in a plain colour range, so no float is out of range).
## The quad always faces the camera; `stretch` elongates it along the wind's direction in the billboard
## plane (variant C), and `tint` dims the unshaded clouds softly at dusk so they match evening roofs.
const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform vec2 grid = vec2(3.0, 2.0);
uniform vec3 wind = vec3(-0.9701, 0.0, -0.2425);
uniform float stretch = 0.0;
uniform vec3 tint = vec3(1.0, 1.0, 1.0);
varying float v_alpha;

void vertex() {
	float cell = floor(INSTANCE_CUSTOM.r * 8.0 + 0.5);
	float angle = INSTANCE_CUSTOM.g * 6.2831853;
	v_alpha = INSTANCE_CUSTOM.b;
	float aspect = max(0.2, INSTANCE_CUSTOM.a * 2.0);
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float radius = length(MODEL_MATRIX[0].xyz);
	vec3 right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 up = normalize(INV_VIEW_MATRIX[1].xyz);
	vec2 wind_2d = vec2(dot(wind, right), dot(wind, up));
	float wind_length = length(wind_2d);
	wind_2d = wind_length > 0.0001 ? wind_2d / wind_length : vec2(1.0, 0.0);
	vec2 across_2d = vec2(-wind_2d.y, wind_2d.x);
	vec2 q = vec2(VERTEX.x, VERTEX.y * aspect);
	q = vec2(cos(angle) * q.x - sin(angle) * q.y, sin(angle) * q.x + cos(angle) * q.y);
	q = wind_2d * (dot(q, wind_2d) * (1.0 + stretch)) + across_2d * (dot(q, across_2d) * (1.0 - 0.3 * stretch));
	vec3 world = centre + (right * q.x + up * q.y) * radius;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	vec2 cell_xy = vec2(mod(cell, grid.x), floor(cell / grid.x));
	UV = (cell_xy + UV) / grid;
}

void fragment() {
	vec4 texel = texture(atlas, UV);
	ALBEDO = texel.rgb * tint;
	ALPHA = texel.a * v_alpha;
}
"""


func build(parent: Node3D, detail_range: float) -> void:
	_parent = parent
	_range = detail_range


func _ensure_baseline() -> void:
	if _multimesh != null or _parent == null: return
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.mesh = ChristmasModels.puff()
	_multimesh.instance_count = SLOTS
	_ages.resize(SLOTS)
	_ages.fill(-1.0)
	_spins.resize(SLOTS)
	_spins.fill(0.0)
	_phases.resize(SLOTS)
	_phases.fill(0.0)
	_bases.resize(SLOTS)
	_bases.fill(Vector3.ZERO)
	for i in SLOTS: _multimesh.set_instance_transform(i, _hidden)
	node = MultiMeshInstance3D.new()
	node.multimesh = _multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 2.0
	node.custom_aabb = AABB(Vector3(-300, -20, -300), Vector3(600, 120, 600))
	node.visible = false
	_parent.add_child(node)


func _ensure_clouds() -> void:
	if _cloud_multimesh != null or _parent == null: return
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)  # The shader scales it by the instance radius.
	_cloud_multimesh = MultiMesh.new()
	_cloud_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_cloud_multimesh.use_custom_data = true
	_cloud_multimesh.mesh = quad
	_cloud_multimesh.instance_count = SmokeVariants.POOL
	for i in SmokeVariants.POOL:
		_cloud_multimesh.set_instance_transform(i, _hidden)
		_cloud_multimesh.set_instance_custom_data(i, Color(0, 0, 0, 0))
	var shader := Shader.new()
	shader.code = CLOUD_SHADER
	_cloud_material = ShaderMaterial.new()
	_cloud_material.shader = shader
	_cloud_material.set_shader_parameter("atlas", SmokeVariants.atlas())
	_cloud_material.set_shader_parameter("wind", SmokeVariants.WIND_DIR_3D)
	_cloud_material.set_shader_parameter("stretch", float(SmokeVariants.params().get("stretch", 0.0)))
	_cloud_material.set_shader_parameter("tint", _evening_tint(_evening))
	cloud_node = MultiMeshInstance3D.new()
	cloud_node.multimesh = _cloud_multimesh
	cloud_node.material_override = _cloud_material
	cloud_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Explicit world-covering AABB + margin prevents stretched/turned billboards near screen edges from culling early.
	cloud_node.extra_cull_margin = 2.0
	cloud_node.custom_aabb = AABB(Vector3(-300, -20, -300), Vector3(600, 120, 600))
	cloud_node.visible = false
	_parent.add_child(cloud_node)
	_clouds.clear()
	for i in SmokeVariants.POOL: _clouds.append({"live": false})


## Advances every puff and starts new ones. `chimneys` lists the occupied houses as
## {key, at} (3D point of the chimney top); `locomotives` lists active locomotives as
## {key, at, speed} (year-round for variants).
## Distance detail is per puff: the node sits at the world origin, so a node-wide visibility
## range would measure from there, not from the chimneys. `camera_at` is the camera position.
func update(delta: float, chimneys: Array, paused: bool, camera_at: Vector3, locomotives := []) -> void:
	if SmokeVariants.current != _shown:
		_shown = SmokeVariants.current
		if not _ages.is_empty(): _ages.fill(-1.0)
		_timers.clear()
		_clear_clouds()
		if _cloud_material != null:
			_cloud_material.set_shader_parameter("stretch", float(SmokeVariants.params().get("stretch", 0.0)))
	var variant := SmokeVariants.is_variant()
	var active_sources := (not chimneys.is_empty()) or (variant and not locomotives.is_empty())
	if not active_sources and alive() == 0:
		if node != null: node.visible = false
		if cloud_node != null: cloud_node.visible = false
		_in_range = 0
		if not variant and not _baseline_dirty: return
		if variant and not _clouds_dirty: return
	if variant: _ensure_clouds()
	else: _ensure_baseline()
	if node != null: node.visible = not variant and not chimneys.is_empty()
	if cloud_node != null: cloud_node.visible = variant and active_sources
	if chimneys.is_empty():
		if not _ages.is_empty(): _ages.fill(-1.0)  # No smoking house (mode off, or all empty): house puffs leave at once.
		_timers.clear()
		_clear_house_clouds()
	if variant and locomotives.is_empty():
		_clear_loco_clouds()
	if not paused:
		if variant:
			_advance_clouds(delta)
			if delta > 0.0:
				if not chimneys.is_empty(): _start_clouds(delta, chimneys)
				if not locomotives.is_empty(): _start_locomotives(delta, locomotives)
		else:
			_advance(delta)
			if delta > 0.0 and not chimneys.is_empty(): _start(delta, chimneys)
	if variant: _write_clouds(camera_at)
	else: _write(camera_at)


func alive() -> int:
	if SmokeVariants.is_variant(): return _cloud_live
	var count := 0
	for age in _ages:
		if age >= 0.0: count += 1
	return count


func in_range() -> int:
	return _in_range


func _advance(delta: float) -> void:
	for i in _ages.size():
		if _ages[i] < 0.0: continue
		_ages[i] += delta
		if _ages[i] >= LIFE: _ages[i] = -1.0


func _start(delta: float, chimneys: Array) -> void:
	_seen.clear()
	for chimney in chimneys:
		var key: int = chimney.key
		_seen[key] = true
		var left: float = (randf() * INTERVAL) if not _timers.has(key) else float(_timers[key])
		left -= delta
		if left <= 0.0:
			_spawn(chimney.at)
			left += INTERVAL * randf_range(0.9, 1.1)
		_timers[key] = left
	if _seen.size() < _timers.size():
		_prune_timers(_timers)


func _spawn(at: Vector3) -> void:
	for i in SLOTS:
		if _ages[i] >= 0.0: continue
		_ages[i] = 0.0
		_bases[i] = at
		_spins[i] = randf_range(-SPIN_MAX, SPIN_MAX)
		_phases[i] = randf() * TAU
		return


func _write(camera_at: Vector3) -> void:
	var has_alive := alive() > 0
	if not has_alive and not _baseline_dirty:
		_in_range = 0
		return
	var drawn := 0
	for i in SLOTS:
		if _ages[i] < 0.0 or _bases[i].distance_to(camera_at) > _range:
			_multimesh.set_instance_transform(i, _hidden)
			continue
		drawn += 1
		var age: float = _ages[i]
		var t := age / LIFE
		# Widens as it rises, then shrinks smoothly to nothing over the last half of its life.
		var radius := lerpf(RADIUS.x, RADIUS.y, t) * (1.0 - smoothstep(0.5, 1.0, t))
		# Rises on the breeze, swaying a little from side to side, and turns slowly as it goes.
		var phase := _phases[i]
		var at := _bases[i] + RISE * age + Vector3(sin(age * 1.1 + phase) * 0.025, 0.0, cos(age * 0.8 + phase) * 0.02)
		var turn := Basis(Vector3.UP, phase + _spins[i] * age)
		_multimesh.set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * radius), at))
	_in_range = drawn
	_baseline_dirty = has_alive


## Variant clouds: the same timing as the baseline, but each interval and each cloud's parameters are
## drawn from `SmokeVariants` (irregular, only at birth) and the pool is fixed.
func _advance_clouds(delta: float) -> void:
	if _cloud_live == 0: return
	for cloud in _clouds:
		if not cloud["live"]: continue
		cloud["age"] += delta
		if cloud["age"] >= cloud["life"]:
			cloud["live"] = false
			_cloud_live -= 1


func _start_clouds(delta: float, chimneys: Array) -> void:
	var interval := SmokeVariants.interval()
	_seen.clear()
	for chimney in chimneys:
		var key: int = chimney.key
		_seen[key] = true
		var left: float = (randf() * interval) if not _cloud_timers.has(key) else float(_cloud_timers[key])
		left -= delta
		if left <= 0.0:
			_spawn_cloud(chimney.at, SmokeVariants.spawn())
			left += SmokeVariants.next_interval()
		_cloud_timers[key] = left
	if _seen.size() < _cloud_timers.size():
		_prune_timers(_cloud_timers)


func _start_locomotives(delta: float, locomotives: Array) -> void:
	_seen.clear()
	for loco in locomotives:
		var key: int = loco.key
		var speed: float = loco.speed
		_seen[key] = true
		var interval := SmokeVariants.locomotive_interval(speed)
		var left: float = (randf() * interval) if not _loco_timers.has(key) else minf(float(_loco_timers[key]), interval)
		left -= delta
		if left <= 0.0:
			_spawn_cloud(loco.at, SmokeVariants.spawn_locomotive(speed))
			left += SmokeVariants.locomotive_next_interval(speed)
		_loco_timers[key] = left
	if _seen.size() < _loco_timers.size():
		_prune_timers(_loco_timers)


func _prune_timers(timers: Dictionary) -> void:
	_stale.clear()
	for key in timers:
		if not _seen.has(key): _stale.append(key)
	for key in _stale:
		timers.erase(key)


func _spawn_cloud(at: Vector3, spawned := SmokeVariants.spawn()) -> void:
	if spawned.is_empty(): return
	for cloud in _clouds:
		if cloud["live"]: continue
		cloud.merge(spawned, true)
		cloud.merge({"live": true, "age": 0.0, "base": at}, true)
		_cloud_live += 1
		return


func _write_clouds(camera_at: Vector3) -> void:
	if _cloud_live == 0:
		_in_range = 0
		if not _clouds_dirty: return
		for i in SmokeVariants.POOL:
			_cloud_multimesh.set_instance_transform(i, _hidden)
		_clouds_dirty = false
		return
	var drawn := 0
	for i in SmokeVariants.POOL:
		var cloud: Dictionary = _clouds[i]
		if not cloud["live"] or cloud["base"].distance_to(camera_at) > _range:
			_cloud_multimesh.set_instance_transform(i, _hidden)
			continue
		var age: float = cloud["age"]
		var t: float = age / cloud["life"]
		var radius: float = cloud["birth_3d"] * SmokeVariants.growth_at(cloud["growth"], t)
		var alpha: float = cloud["alpha"] * SmokeVariants.fade_at(t)
		# Rises on the breeze (a share of the full wind), with a small sway and a slow turn.
		var at: Vector3 = cloud["base"] + SmokeVariants.WIND_DIR_3D * SmokeVariants.WIND_3D * cloud["wind"] * age + Vector3(0.0, SmokeVariants.RISE_3D * cloud["rise"] * age, 0.0)
		at += Vector3(sin(age * 1.1 + cloud["sway"]) * 0.015, 0.0, cos(age * 0.8 + cloud["sway"]) * 0.012)
		if cloud.get("loco", false):
			# Keep the train cab forward sightline clear: fade out puffs within ~1.45 m of the camera.
			alpha *= smoothstep(0.65, 1.45, at.distance_to(camera_at))
		if alpha <= 0.005:
			_cloud_multimesh.set_instance_transform(i, _hidden)
			continue
		drawn += 1
		var turn: float = fposmod(cloud["angle"] + cloud["spin"] * age, TAU) / TAU
		var aspect: float = clampf(float(cloud["aspect"]) * 0.5, 0.1, 1.0)
		_cloud_multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * radius), at))
		_cloud_multimesh.set_instance_custom_data(i, Color(float(cloud["cell"]) / 8.0, turn, alpha, aspect))
	_in_range = drawn
	_clouds_dirty = true


func set_evening(evening: bool) -> void:
	set_day_phase("evening" if evening else "day")


## Day / Evening / Night smoke tint: night smoke is a darker blue-grey.
func set_day_phase(phase: String) -> void:
	_evening = phase != "day"
	if _cloud_material != null:
		_cloud_material.set_shader_parameter("tint", _phase_tint(phase))


static func _phase_tint(phase: String) -> Vector3:
	if phase == "night": return Vector3(0.36, 0.42, 0.56)
	return Vector3(0.60, 0.63, 0.72) if phase == "evening" else Vector3.ONE


static func _evening_tint(evening: bool) -> Vector3:
	return _phase_tint("evening" if evening else "day")


func _clear_clouds() -> void:
	for cloud in _clouds: cloud["live"] = false
	_cloud_live = 0
	_cloud_timers.clear()
	_loco_timers.clear()


func _clear_house_clouds() -> void:
	_cloud_timers.clear()
	if _cloud_live == 0: return
	for cloud in _clouds:
		if cloud["live"] and not cloud.get("loco", false):
			cloud["live"] = false
			_cloud_live -= 1


func _clear_loco_clouds() -> void:
	_loco_timers.clear()
	if _cloud_live == 0: return
	for cloud in _clouds:
		if cloud["live"] and cloud.get("loco", false):
			cloud["live"] = false
			_cloud_live -= 1
