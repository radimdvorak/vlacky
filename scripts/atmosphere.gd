extends CanvasLayer
const ObservatoryArt := preload("res://scripts/observatory_art.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
## 2D evening/night light: a palette veil (scripts/day_palette_2d.gd) over
## the world canvas plus warm pools above it (lamps, house windows, train
## headlight, station light, car rear lights). The veil layer (15) sits above
## the world (0) and below every control (house controls 19, toolbar 20);
## building previews live on their own layer above the veil (see Main), so
## only the world itself is ever tinted. Palette inputs today come from
## world._day_phase with moon_light 0.5; II-C will feed real astronomy
## values through the same sample() call.
##
## Drawing order inside the layer: the veil rect (plain mix drawn by the
## glow node itself, or multiply via a CanvasItemMaterial for the moonlit
## variant — no shader), then the faint additive `lift` rect, then the warm
## glows in normal blending, so lamp pools and window halos shine over the
## tinted ground.
##
## Tablet budget (Galaxy Tab A7 ABBA showed +25 draw calls from the first
## palette): house window halos are textured quads from one shared radial
## texture (one batch for all houses, not two circles per house), lamps and
## halos draw in separate passes so equal-material commands stay
## consecutive, and the palette dictionary is unpacked once per change into
## typed fields the paint nodes read directly (no per-draw dict lookups).
const Palette := preload("res://scripts/day_palette_2d.gd")
const CAR_REAR_LIGHTS: Array[Vector2] = [Vector2(-15, -5), Vector2(-15, 3)]
const BUS_REAR_LIGHTS: Array[Vector2] = [Vector2(-28.5, -8), Vector2(-28.5, 8)]

var world: Node2D
## Preview overrides for renders/tools (CLI --day-phase-preview=,
## --moon-light=, --day-palette-variant=, set in _ready; tools may set them
## directly too). Empty phase / moon < 0 follow the world / the default.
var preview_phase := ""
var preview_blend: Dictionary = {}
var preview_moon_light := -1.0
var preview_variant := Palette.DEFAULT_VARIANT
var _paint: Node2D
var _veil_mul: Node2D
var _lift_paint: Node2D
var _params: Dictionary = {}
var _params_key: Array = []
## Scalar cache of the palette inputs (review P2: the hidden 3D path
## used to assign a fresh `[]` key every frame, and the visible path
## built a fresh key array per frame): `_params_key_ok` drops to false
## while hidden so the first 2D frame recomputes exactly once, with
## no per-frame allocation on either path. `_params_key` is kept in
## sync on recomputes for any reader of the packed key.
var _params_key_ok := false
var _pk_phase := ""
var _pk_moon_key := -999999
var _pk_lights_dimmer := -1.0
var _pk_blend: Dictionary = {}
var _pk_variant := ""
var _pk_season := ""
var _pk_weather := ""
var _halo_texture: Texture2D
# Typed unpack of _params, refreshed only when the palette inputs change;
# the paint nodes read these instead of the dictionary every draw.
var veil_color := Color(0, 0, 0, 0)
var veil_mode := "mix"
var veil_mix_color := Color(0, 0, 0, 0)
var mul_tint_color := Color(1, 1, 1, 1)
var mul_weight := 0.0
var lift_color := Color(0, 0, 0, 0)
var lights_strength := 0.0
var lamp_pool_color := Color(0, 0, 0, 0)
var lamp_core_color := Color(0, 0, 0, 0)
var lamp_radius_mul := 1.0
var window_glow_strength := 0.0
var window_halo_color := Color(1, 0.8, 0.45, 1)
var train_glow_color := Color(0, 0, 0, 0)
var train_core_color := Color(0, 0, 0, 0)
var station_glow_color := Color(0, 0, 0, 0)
var car_glow_color := Color(0, 0, 0, 0)
var car_core_color := Color(0, 0, 0, 0)


static func rear_light_offsets(kind: String) -> Array[Vector2]:
	return BUS_REAR_LIGHTS if kind in RoadKind.LONG else CAR_REAR_LIGHTS


func _ready() -> void:
	layer = 15
	preview_phase = Palette.cli_preview_phase()
	preview_moon_light = Palette.cli_preview_moon_light()
	preview_variant = Palette.cli_preview_variant()
	var mul_material := CanvasItemMaterial.new()
	mul_material.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	var add_material := CanvasItemMaterial.new()
	add_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_halo_texture = _make_halo_texture()
	_veil_mul = RectPaint.new()
	_veil_mul.source = "mul"
	_veil_mul.material = mul_material
	_lift_paint = RectPaint.new()
	_lift_paint.source = "lift"
	_lift_paint.material = add_material
	_paint = EveningPaint.new()
	for node in [_veil_mul, _lift_paint, _paint]:
		node.world = world
		node.atmosphere = self
		node.visible = false
		add_child(node)


## Shared radial halo sprite: two alpha steps matching the former pair of
## halo circles (inner composite ≈ 0.26·g − 0.016·g² baked as 0.244 at full
## strength, outer ≈ 0.10·g of the same 0.244 modulate), one quad per house.
static func _make_halo_texture() -> Texture2D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var offset := (Vector2(x, y) + Vector2.ONE * 0.5 - Vector2.ONE * 32.0) / 32.0
			var distance := offset.length()
			var alpha := 1.0 if distance <= 0.633 else (0.41 if distance <= 1.0 else 0.0)
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	return ImageTexture.create_from_image(image)


func _process(_delta: float) -> void:
	# 3D supplies its own light. Culling a canvas stops its rendering, but
	# queue_redraw would still run all the hidden lamp/occlusion work on CPU.
	# While 3D is up the 2D palette is not even sampled (review P2): the
	# cache key is dropped so the first 2D frame after the switch below
	# recomputes exactly once.
	if world.in_3d():
		visible = false
		_params_key_ok = false
		return
	params()
	visible = mul_weight > 0.001 or veil_mix_color.a > 0.002
	if visible:
		_veil_mul.visible = mul_weight > 0.001
		_lift_paint.visible = lift_color.a > 0.002
		_paint.visible = veil_mix_color.a > 0.002 or lights_strength > 0.001
		for node in [_veil_mul, _lift_paint, _paint]:
			if node.visible: node.queue_redraw()


## Live palette for the current world state (tool/preview overrides win over
## the saved phase; nothing here is ever written back to the world). Cached
## by its inputs, so the per-frame redraw adds no palette recomputation.
## II-C: without preview overrides the DayLight sample feeds the blend,
## moonlight and lamp state (automatic Morning with the Sun up has its
## lamps off); the single-phase legacy path serves bare test worlds.
func params() -> Dictionary:
	var sample: Dictionary = {}
	if "day_light_sample" in world.world_state:
		var value = world.world_state.get("day_light_sample")
		if value is Dictionary:
			sample = value
	var has_sample := not sample.is_empty() and preview_phase.is_empty() and preview_moon_light < 0.0
	var phase: String = preview_phase if preview_phase in Palette.PHASES else world._day_phase
	var moon: float = preview_moon_light if preview_moon_light >= 0.0 else (float(sample.get("moon_light", Palette.DEFAULT_MOON_LIGHT)) if has_sample else Palette.DEFAULT_MOON_LIGHT)
	var lights_dimmer := 1.0
	if has_sample and sample.has("lights_on"):
		lights_dimmer = 1.0 if bool(sample["lights_on"]) else 0.0
	var blend: Dictionary = sample.get("phase_blend", {}) if has_sample and sample.get("phase_blend") is Dictionary else Palette.blend_for(phase)
	if not preview_blend.is_empty():
		blend = preview_blend
	var moon_key := roundi(moon * 32.0)
	# Scalar input comparison (no fresh key array per frame); a changed
	# blend dictionary still compares by content, as the packed key did.
	if not _params_key_ok or phase != _pk_phase or moon_key != _pk_moon_key \
			or lights_dimmer != _pk_lights_dimmer or blend != _pk_blend \
			or preview_variant != _pk_variant or world.world_state.season != _pk_season \
			or world.world_state.weather != _pk_weather:
		_params_key_ok = true
		_pk_phase = phase
		_pk_moon_key = moon_key
		_pk_lights_dimmer = lights_dimmer
		_pk_blend = blend
		_pk_variant = preview_variant
		_pk_season = world.world_state.season
		_pk_weather = world.world_state.weather
		_params_key = [phase, moon_key, lights_dimmer, blend, preview_variant, world.world_state.season, world.world_state.weather]
		_params = Palette.sample(blend, moon, lights_dimmer, world.world_state.season, world.world_state.weather, preview_variant)
		_unpack_params()
	return _params


## Copy the sampled dictionary into typed fields (once per palette change,
## not per draw): the paint nodes only read these.
func _unpack_params() -> void:
	veil_color = _params["veil"]
	veil_mode = _params["veil_mode"]
	veil_mix_color = _params["veil_mix"]
	mul_tint_color = _params["veil_mul"]
	mul_weight = _params["mul_weight"]
	lift_color = _params["lift"]
	lights_strength = _params["lights"]
	lamp_pool_color = _params["lamp_pool"]
	lamp_core_color = _params["lamp_core"]
	lamp_radius_mul = _params["lamp_radius"]
	window_glow_strength = _params["window_glow"]
	window_halo_color = _params["window_halo"]
	train_glow_color = _params["train_glow"]
	train_core_color = _params["train_core"]
	station_glow_color = _params["station_glow"]
	car_glow_color = _params["car_glow"]
	car_core_color = _params["car_core"]


## One full-screen palette rect (`veil` or `lift`); the blend comes from
## the node's CanvasItemMaterial (plain, multiply or add).
class RectPaint extends Node2D:
	var world: Node2D
	var atmosphere  # The Atmosphere CanvasLayer (untyped: params() is its own).
	var source := "veil"


	func _draw() -> void:
		if world.in_3d(): return  # A redraw queued just before switching views.
		var color: Color = atmosphere.lift_color if source == "lift" else atmosphere.mul_tint_color
		if color.a > 0.002: draw_rect(get_viewport_rect(), color)


class EveningPaint extends Node2D:
	var world: Node2D
	var atmosphere  # The Atmosphere CanvasLayer (untyped: params() is its own).


	func draw_observatory_glows(canvas, view: Rect2, zoom: float, window_glow: float) -> void:
		var dragged = world._feature_preview
		var orig = world._feature_original if is_instance_valid(dragged) and dragged.kind == "observatory" else null
		for feature in world._features:
			if feature.kind != "observatory" or feature == orig or not feature.is_occupied(): continue
			var xform: Transform2D = world.get_canvas_transform() * feature.global_transform
			if not view.has_point(xform * ObservatoryArt.DOOR_WINDOW_POS): continue
			ObservatoryArt.draw_door_window_glow(canvas, xform, zoom, window_glow * feature.modulate.a)
		if orig != null and dragged.is_occupied():
			var dxform: Transform2D = world.get_canvas_transform() * dragged.global_transform
			if view.has_point(dxform * ObservatoryArt.DOOR_WINDOW_POS):
				ObservatoryArt.draw_door_window_glow(canvas, dxform, zoom, window_glow * dragged.modulate.a)


	func _draw() -> void:
		if world.in_3d(): return  # A redraw queued just before switching views.
		# The mix veil rides in this node (legacy single-item path, one
		# batch) weighted by the mix phase share; the multiply tint and
		# additive lift live on their own blended nodes below it, so
		# cross-mode blends stay continuous (review P1).
		if atmosphere.veil_mix_color.a > 0.002:
			draw_rect(get_viewport_rect(), atmosphere.veil_mix_color)
		if atmosphere.lights_strength <= 0.001: return
		var zoom: float = world.get_canvas_transform().get_scale().x
		var view := get_viewport_rect().grow(120.0 * zoom)
		# Lamp pools first (untextured circles, one batch), house halos
		# after (one shared texture, one batch): grouping equal commands
		# keeps the Compatibility renderer from flushing per house.
		for feature in world._features:
			if feature.kind != "lamp" or feature.has_meta("hide_lamp_glow"): continue
			var light: Vector2 = feature.to_global(Vector2(18, 0))
			var point: Vector2 = world.get_canvas_transform() * light
			if not view.has_point(point): continue
			if world._features.any(func(other): return other != feature and (other.covers(light) or other.bridge_covers(light))): continue
			for i in range(6, 0, -1): draw_circle(point, i * 11.0 * zoom * atmosphere.lamp_radius_mul, atmosphere.lamp_pool_color)
			draw_circle(point, 4.5 * zoom, atmosphere.lamp_core_color)
		var window_glow: float = atmosphere.window_glow_strength
		if window_glow > 0.01:
			var halo: Color = atmosphere.window_halo_color
			var tint := Color(halo, halo.a * window_glow * 0.244)
			var halo_size := Vector2.ONE * 60.0 * zoom
			for feature in world._features:
				# The observatory's portholes and door glow like a house's.
				var tower: bool = feature.kind == "observatory"
				if not feature.is_house() and not tower: continue
				var centre: Vector2 = world.get_canvas_transform() * feature.to_global(Vector2(0, -14) if tower else Vector2(0, -4))
				if not view.has_point(centre): continue
				draw_texture_rect(atmosphere._halo_texture, Rect2(centre - halo_size * 0.5, halo_size), false, tint)
			# Occupied observatories shine a crisp lit door window and silhouette above the night veil.
			draw_observatory_glows(self, view, zoom, window_glow)
		for train in world._trains:
			var lamp: Vector2 = train.cars[0].to_global(Vector2(28, 0))
			var covered := false
			for feature in world._features:
				if feature.covers(lamp): covered = true
			if covered: continue
			var point: Vector2 = world.get_canvas_transform() * lamp
			draw_circle(point, 25, atmosphere.train_glow_color)
			draw_circle(point, 10, atmosphere.train_core_color)
		for station in world._all_stations():
			var point: Vector2 = world.get_canvas_transform() * station.to_global(Vector2(0, -95))
			draw_circle(point, 20, atmosphere.station_glow_color)
		var car_glow: Color = atmosphere.car_glow_color
		var car_core: Color = atmosphere.car_core_color
		for car in world._cars:
			if car.parked_lot != null: continue
			var braking: bool = car.braking()
			for offset in (BUS_REAR_LIGHTS if car.kind in RoadKind.LONG else CAR_REAR_LIGHTS):
				var lamp: Vector2 = car.to_global(offset)
				if world._features.any(func(feature): return feature.covers(lamp) or feature.bridge_covers(lamp)): continue
				if world._streams.bridges.any(func(bridge): return bridge.bridge_covers(lamp)): continue
				var point: Vector2 = world.get_canvas_transform() * lamp
				draw_circle(point, 6 if braking else 4.5, Color(car_glow, car_glow.a * (Palette.LEGACY_CAR_BRAKE_ALPHA / Palette.LEGACY_CAR_GLOW_ALPHA) if braking else car_glow.a))
				draw_circle(point, 2, Color(1, 0.32 if braking else car_core.g, car_core.b, car_core.a))
