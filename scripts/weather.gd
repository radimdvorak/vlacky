extends CanvasLayer
## Bounded weather decoration; 3D snow uses world positions, other effects a screen layer.
const SpatialSnow := preload("res://scripts/view3d/snow.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const KINDS := ["clear", "rain", "snow", "fog"]
## Weather that hides the sun: no hard shadows, a grey sky.
const CLOUDY_KINDS := ["rain", "snow", "fog"]
const RAIN_COUNT := 160
const SNOW_COUNT := 64
const FADE_SECONDS := 0.8
var world: Node2D
var kind := "clear"
var clock := 0.0
var weights := Vector3.ZERO
var _rain: MultiMeshInstance2D
var _snow: MultiMeshInstance2D
var _mist: Node2D
var _seeds := PackedVector3Array()
var _size := Vector2.ZERO
var spatial_view := false
var _spatial_snow: MultiMeshInstance3D


static func is_cloudy(weather_kind: String) -> bool:
	return weather_kind in CLOUDY_KINDS


func set_spatial_view(value: bool, above_layer := 16) -> void:
	spatial_view = value
	layer = above_layer if value else 14
	for child in get_children():
		if child is CanvasItem: child.visibility_layer = 2 if value else 1
	_size = Vector2.ZERO  # Refresh mist and particles even while paused.
	_snow.visible = weights.y > 0 and not value
	if is_instance_valid(_spatial_snow): _spatial_snow.visible = value and weights.y > 0


## Called after the 3D camera has its current frame, including when paused.
func sync_spatial_snow(camera: Camera3D, delta: float) -> void:
	if not spatial_view or weights.y <= 0: return
	if not is_instance_valid(_spatial_snow):
		_spatial_snow = SpatialSnow.new()
		_spatial_snow.configure(_snow.texture, _seeds, SNOW_COUNT)
		camera.get_parent().add_child(_spatial_snow)
	_spatial_snow.set_weight(weights.y)
	_spatial_snow.advance(camera.global_position, 0.0 if world.simulation_paused else delta)


func _ready() -> void:
	layer = 14  # Below evening light, above the world, below all controls.
	var rng := RandomNumberGenerator.new()
	rng.seed = 72041
	for i in RAIN_COUNT: _seeds.append(Vector3(rng.randf(), rng.randf(), rng.randf()))
	_rain = _particles(RAIN_COUNT, false)
	_snow = _particles(SNOW_COUNT, true)
	_mist = Mist.new()
	add_child(_mist)
	visible = false
	set_process(false)


func set_weather(value: String) -> void:
	if value not in KINDS or value == kind: return
	kind = value
	visible = true
	set_process(true)


func _process(delta: float) -> void:
	Probe.d_begin("proc:weather.gd")
	var target := Vector3(float(kind == "rain"), float(kind == "snow"), float(kind == "fog"))
	var before := weights
	for i in 3: weights[i] = move_toward(weights[i], target[i], maxf(0, delta) / FADE_SECONDS)
	var size := get_viewport().get_visible_rect().size
	var moving: bool = not world.simulation_paused
	if moving: clock += minf(maxf(0, delta), 0.1)
	if before != weights or size != _size or moving:
		if weights.x > 0: _move_particles(_rain, false, size)
		if weights.y > 0 and not spatial_view: _move_particles(_snow, true, size)
		_mist.weights = weights
		if spatial_view: _mist.weights.z = 0  # The 3D environment supplies depth fog.
		_mist.clock = clock
		Probe.q_count("weather.gd#Mist")
		_mist.queue_redraw()
	_size = size
	_rain.visible = weights.x > 0
	_snow.visible = weights.y > 0 and not spatial_view
	if is_instance_valid(_spatial_snow): _spatial_snow.set_weight(weights.y if spatial_view else 0.0)
	_rain.modulate.a = weights.x
	_snow.modulate.a = weights.y
	if weights == Vector3.ZERO and kind == "clear":
		visible = false
		set_process(false)
	Probe.d_end()


func _particles(count: int, snow: bool) -> MultiMeshInstance2D:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_2D
	instances.use_colors = true
	instances.mesh = mesh
	instances.instance_count = count
	var node := MultiMeshInstance2D.new()
	node.multimesh = instances
	node.texture = _texture(snow)
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(node)
	for i in count:
		instances.set_instance_color(i, Color(0.97, 0.99, 1, 0.55 + _seeds[i].z * 0.25) if snow else Color(0.77, 0.88, 0.96, 0.35 + _seeds[i].z * 0.2))
	return node


func _move_particles(node: MultiMeshInstance2D, snow: bool, size: Vector2) -> void:
	var unit := maxf(1, size.x / maxf(1, get_window().size.x))
	var margin := 32 * unit
	var area := size + Vector2.ONE * margin * 2
	# Explicit bounds avoid a per-frame native scan of the changed instances.
	node.multimesh.custom_aabb = AABB(Vector3(-margin, -margin, -1), Vector3(area.x, area.y, 2))
	for i in node.multimesh.instance_count:
		var seed := _seeds[i]
		var speed := (18 + seed.z * 16) if snow else (220 + seed.z * 100)
		var x := seed.x * area.x + clock * unit * (9 if snow else -60)
		if snow: x += sin(clock * 0.7 + seed.y * TAU) * 12 * unit
		var point := Vector2(fposmod(x, area.x), fposmod(seed.y * area.y + clock * speed * unit, area.y)) - Vector2.ONE * margin
		var scale := Vector2.ONE * (3 + seed.z * 3) * unit if snow else Vector2(1.4 * unit, (13 + seed.z * 10) * unit)
		node.multimesh.set_instance_transform_2d(i, Transform2D(0 if snow else 0.2, scale, 0, point))


static func _texture(snow: bool) -> ImageTexture:
	var size := Vector2i(16, 16) if snow else Vector2i(8, 32)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var p := (Vector2(x, y) + Vector2.ONE * 0.5) / Vector2(size) * 2 - Vector2.ONE
			var alpha := clampf((1 - p.length()) * 3, 0, 1) if snow else clampf((1 - absf(p.x)) * 2, 0, 1) * (1 - absf(p.y))
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	return ImageTexture.create_from_image(image)


class Mist extends Node2D:
	var weights := Vector3.ZERO
	var clock := 0.0
	var _texture: GradientTexture2D

	func _ready() -> void:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(0.90, 0.94, 0.94, 0.55))
		gradient.set_color(1, Color(0.90, 0.94, 0.94, 0))
		_texture = GradientTexture2D.new()
		_texture.gradient = gradient
		_texture.width = 64
		_texture.height = 64
		_texture.fill = GradientTexture2D.FILL_RADIAL
		_texture.fill_from = Vector2(0.5, 0.5)
		_texture.fill_to = Vector2(1, 0.5)

	func _draw() -> void:
		if Probe.detail_enabled:
			Probe.d_begin("draw:weather.gd#Mist")
			_draw_body()
			Probe.d_end()
			return
		_draw_body()


	func _draw_body() -> void:
		var rect := get_viewport_rect()
		if weights.x > 0: draw_rect(rect, Color(0.32, 0.45, 0.55, 0.07 * weights.x))
		if weights.z <= 0: return
		draw_rect(rect, Color(0.85, 0.90, 0.90, 0.07 * weights.z))
		for i in 2:
			var band := Vector2(rect.size.x * 1.8, rect.size.y * 0.72)
			var centre := Vector2(rect.size.x * (0.5 + sin(clock * 0.06 + i * PI) * 0.14), rect.size.y * (0.3 + i * 0.44))
			draw_texture_rect(_texture, Rect2(centre - band * 0.5, band), false, Color(1, 1, 1, weights.z * 0.65))
