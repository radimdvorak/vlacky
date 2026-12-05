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
var _multimesh: MultiMesh
var _ages := PackedFloat32Array()  # Seconds alive per slot, -1 for a free slot.
var _spins := PackedFloat32Array()  # Turn speed per slot (radians per second).
var _phases := PackedFloat32Array()  # Start angle and sway offset per slot.
var _bases: Array[Vector3] = []
var _timers: Dictionary = {}  # Chimney key -> seconds until its next puff.
var _range := 0.0  # Distance from the camera beyond which a puff is hidden (distance detail).
## Varianty: billboardy v jednom MultiMeshi se sdíleným atlasem; stav je pevný pool slotů.
var cloud_node: MultiMeshInstance3D
var _cloud_multimesh: MultiMesh
var _cloud_material: ShaderMaterial
var _clouds: Array = []  # POOL dictionaries, reused after each cloud's life ends.
var _cloud_timers: Dictionary = {}
var _cloud_live := 0
var _shown := "baseline"  # Varianta, pro kterou je pool naplněn.
var _evening := false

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
	_range = detail_range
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
	node.visible = false
	parent.add_child(node)
	_build_clouds(parent)


func _build_clouds(parent: Node3D) -> void:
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
	_cloud_material.set_shader_parameter("stretch", 0.0)
	_cloud_material.set_shader_parameter("tint", _evening_tint(_evening))
	cloud_node = MultiMeshInstance3D.new()
	cloud_node.multimesh = _cloud_multimesh
	cloud_node.material_override = _cloud_material
	cloud_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud_node.visible = false
	parent.add_child(cloud_node)
	_clouds.clear()
	for i in SmokeVariants.POOL: _clouds.append({"live": false})


## Advances every puff and starts new ones. `chimneys` lists the occupied houses as
## {key, at} (3D point of the chimney top); it is empty while the Christmas mode is off.
## Distance detail is per puff: the node sits at the world origin, so a node-wide visibility
## range would measure from there, not from the chimneys. `camera_at` is the camera position.
func update(delta: float, chimneys: Array, paused: bool, camera_at: Vector3) -> void:
	if SmokeVariants.current != _shown:
		_shown = SmokeVariants.current
		_ages.fill(-1.0)
		_clear_clouds()
		_cloud_material.set_shader_parameter("stretch", float(SmokeVariants.params().get("stretch", 0.0)))
	var variant := SmokeVariants.is_variant()
	node.visible = not variant and not chimneys.is_empty()
	cloud_node.visible = variant and not chimneys.is_empty()
	if chimneys.is_empty():
		_ages.fill(-1.0)  # No smoking house (mode off, or all empty): the puffs leave at once.
		_clear_clouds()
	if not paused:
		if variant:
			_advance_clouds(delta)
			_start_clouds(delta, chimneys)
		else:
			_advance(delta)
			_start(delta, chimneys)
	if variant: _write_clouds(camera_at)
	else: _write(camera_at)


func alive() -> int:
	if SmokeVariants.is_variant(): return _cloud_live
	var count := 0
	for age in _ages:
		if age >= 0.0: count += 1
	return count


func _advance(delta: float) -> void:
	for i in SLOTS:
		if _ages[i] < 0.0: continue
		_ages[i] += delta
		if _ages[i] >= LIFE: _ages[i] = -1.0


func _start(delta: float, chimneys: Array) -> void:
	var seen := {}
	for chimney in chimneys:
		var key: int = chimney.key
		seen[key] = true
		var left: float = _timers.get(key, randf() * INTERVAL) - delta
		if left <= 0.0:
			_spawn(chimney.at)
			left += INTERVAL * randf_range(0.9, 1.1)
		_timers[key] = left
	for key in _timers.keys():
		if not seen.has(key): _timers.erase(key)


func _spawn(at: Vector3) -> void:
	for i in SLOTS:
		if _ages[i] >= 0.0: continue
		_ages[i] = 0.0
		_bases[i] = at
		_spins[i] = randf_range(-SPIN_MAX, SPIN_MAX)
		_phases[i] = randf() * TAU
		return


func _write(camera_at: Vector3) -> void:
	for i in SLOTS:
		if _ages[i] < 0.0 or _bases[i].distance_to(camera_at) > _range:
			_multimesh.set_instance_transform(i, _hidden)
			continue
		var age: float = _ages[i]
		var t := age / LIFE
		# Widens as it rises, then shrinks smoothly to nothing over the last half of its life.
		var radius := lerpf(RADIUS.x, RADIUS.y, t) * (1.0 - smoothstep(0.5, 1.0, t))
		# Rises on the breeze, swaying a little from side to side, and turns slowly as it goes.
		var phase := _phases[i]
		var at := _bases[i] + RISE * age + Vector3(sin(age * 1.1 + phase) * 0.025, 0.0, cos(age * 0.8 + phase) * 0.02)
		var turn := Basis(Vector3.UP, phase + _spins[i] * age)
		_multimesh.set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * radius), at))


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
	var seen := {}
	for chimney in chimneys:
		var key: int = chimney.key
		seen[key] = true
		var left: float = _cloud_timers.get(key, randf() * SmokeVariants.interval()) - delta
		if left <= 0.0:
			_spawn_cloud(chimney.at)
			left += SmokeVariants.next_interval()
		_cloud_timers[key] = left
	for key in _cloud_timers.keys():
		if not seen.has(key): _cloud_timers.erase(key)


func _spawn_cloud(at: Vector3) -> void:
	for cloud in _clouds:
		if cloud["live"]: continue
		cloud.merge(SmokeVariants.spawn(), true)
		cloud.merge({"live": true, "age": 0.0, "base": at}, true)
		_cloud_live += 1
		return


func _write_clouds(camera_at: Vector3) -> void:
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
		var turn: float = fposmod(cloud["angle"] + cloud["spin"] * age, TAU) / TAU
		var aspect: float = clampf(float(cloud["aspect"]) * 0.5, 0.1, 1.0)
		_cloud_multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * radius), at))
		_cloud_multimesh.set_instance_custom_data(i, Color(float(cloud["cell"]) / 8.0, turn, alpha, aspect))


func set_evening(evening: bool) -> void:
	_evening = evening
	if _cloud_material != null:
		_cloud_material.set_shader_parameter("tint", _evening_tint(evening))


static func _evening_tint(evening: bool) -> Vector3:
	return Vector3(0.60, 0.63, 0.72) if evening else Vector3.ONE


func _clear_clouds() -> void:
	for cloud in _clouds: cloud["live"] = false
	_cloud_live = 0
	_cloud_timers.clear()
