extends CanvasLayer
## 2D evening/night light: a palette veil (scripts/day_palette_2d.gd) over
## the world canvas plus warm pools above it (lamps, house windows, train
## headlight, station light, car rear lights). The veil layer (15) sits above
## the world (0) and below every control (house controls 19, toolbar 20);
## building previews live on their own layer above the veil (see Main), so
## only the world itself is ever tinted. Palette inputs today come from
## world._day_phase with moon_light 0.5; II-C will feed real astronomy
## values through the same sample() call.
##
## Drawing order inside the layer: the veil rect (plain mix, or multiply
## via a CanvasItemMaterial for the moonlit variant — no shader), then the
## faint additive `lift` rect, then the warm glows in normal blending, so
## lamp pools and window halos shine over the tinted ground.
const Palette := preload("res://scripts/day_palette_2d.gd")
const CAR_REAR_LIGHTS: Array[Vector2] = [Vector2(-15, -5), Vector2(-15, 3)]
const BUS_REAR_LIGHTS: Array[Vector2] = [Vector2(-28.5, -8), Vector2(-28.5, 8)]

var world: Node2D
## Preview overrides for renders/tools (CLI --day-phase-preview=,
## --moon-light=, --day-palette-variant=, set in _ready; tools may set them
## directly too). Empty phase / moon < 0 follow the world / the default.
var preview_phase := ""
var preview_moon_light := -1.0
var preview_variant := Palette.DEFAULT_VARIANT
var _paint: Node2D
var _veil_mix: Node2D
var _veil_mul: Node2D
var _lift_paint: Node2D
var _params: Dictionary = {}
var _params_key: Array = []


static func rear_light_offsets(kind: String) -> Array[Vector2]:
	return BUS_REAR_LIGHTS if kind == "bus" else CAR_REAR_LIGHTS


func _ready() -> void:
	layer = 15
	preview_phase = Palette.cli_preview_phase()
	preview_moon_light = Palette.cli_preview_moon_light()
	preview_variant = Palette.cli_preview_variant()
	var mul_material := CanvasItemMaterial.new()
	mul_material.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	var add_material := CanvasItemMaterial.new()
	add_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_veil_mix = RectPaint.new()
	_veil_mix.source = "veil"
	_veil_mul = RectPaint.new()
	_veil_mul.source = "veil"
	_veil_mul.material = mul_material
	_lift_paint = RectPaint.new()
	_lift_paint.source = "lift"
	_lift_paint.material = add_material
	_paint = EveningPaint.new()
	for node in [_veil_mix, _veil_mul, _lift_paint, _paint]:
		node.world = world
		node.atmosphere = self
		node.visible = false
		add_child(node)


func _process(_delta: float) -> void:
	# 3D supplies its own light. Culling a canvas stops its rendering, but
	# queue_redraw would still run all the hidden lamp/occlusion work on CPU.
	var palette := params()
	var veil: Color = palette["veil"]
	var mode: String = palette["veil_mode"]
	visible = not world.in_3d() and (mode == "mul" or veil.a > 0.002)
	if visible:
		_veil_mix.visible = mode == "mix"
		_veil_mul.visible = mode == "mul"
		_lift_paint.visible = float(palette["lift"].a) > 0.002
		_paint.visible = float(palette["lights"]) > 0.001
		for node in [_veil_mix, _veil_mul, _lift_paint, _paint]:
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
	var moon_key := roundi(moon * 32.0)
	var key: Array = [phase, moon_key, lights_dimmer, blend, preview_variant, world.world_state.season, world.world_state.weather]
	if key != _params_key:
		_params_key = key
		_params = Palette.sample(blend, moon, lights_dimmer, world.world_state.season, world.world_state.weather, preview_variant)
	return _params


## One full-screen palette rect (`veil` or `lift`); the blend comes from
## the node's CanvasItemMaterial (plain, multiply or add).
class RectPaint extends Node2D:
	var world: Node2D
	var atmosphere  # The Atmosphere CanvasLayer (untyped: params() is its own).
	var source := "veil"


	func _draw() -> void:
		if world.in_3d(): return  # A redraw queued just before switching views.
		var color: Color = atmosphere.params()[source]
		if color.a > 0.002: draw_rect(get_viewport_rect(), color)


class EveningPaint extends Node2D:
	var world: Node2D
	var atmosphere  # The Atmosphere CanvasLayer (untyped: params() is its own).


	func _draw() -> void:
		if world.in_3d(): return  # A redraw queued just before switching views.
		var palette: Dictionary = atmosphere.params()
		var lights: float = palette["lights"]
		if lights <= 0.001: return
		var zoom: float = world.get_canvas_transform().get_scale().x
		var view := get_viewport_rect().grow(120.0 * zoom)
		var lamp_pool: Color = palette["lamp_pool"]
		var lamp_core: Color = palette["lamp_core"]
		var lamp_radius: float = palette["lamp_radius"]
		var window_glow: float = palette["window_glow"]
		var window_halo: Color = palette["window_halo"]
		# One pass over the features, as before: lamp pools and house window
		# halos (the halos lift the lit windows drawn under the veil).
		for feature in world._features:
			if feature.kind == "lamp":
				if feature.has_meta("hide_lamp_glow"): continue
				var light: Vector2 = feature.to_global(Vector2(18, 0))
				var point: Vector2 = world.get_canvas_transform() * light
				if not view.has_point(point): continue
				if world._features.any(func(other): return other != feature and (other.covers(light) or other.bridge_covers(light))): continue
				for i in range(6, 0, -1): draw_circle(point, i * 11.0 * zoom * lamp_radius, lamp_pool)
				draw_circle(point, 4.5 * zoom, lamp_core)
			elif window_glow > 0.01 and feature.is_house():
				var centre: Vector2 = world.get_canvas_transform() * feature.to_global(Vector2(0, -4))
				if not view.has_point(centre): continue
				draw_circle(centre, 30.0 * zoom, Color(window_halo, window_halo.a * window_glow * 0.10))
				draw_circle(centre, 19.0 * zoom, Color(window_halo, window_halo.a * window_glow * 0.16))
		for train in world._trains:
			var lamp: Vector2 = train.cars[0].to_global(Vector2(28, 0))
			var covered := false
			for feature in world._features:
				if feature.covers(lamp): covered = true
			if covered: continue
			var point: Vector2 = world.get_canvas_transform() * lamp
			draw_circle(point, 25, palette["train_glow"])
			draw_circle(point, 10, palette["train_core"])
		for station in world._all_stations():
			var point: Vector2 = world.get_canvas_transform() * station.to_global(Vector2(0, -95))
			draw_circle(point, 20, palette["station_glow"])
		var car_glow: Color = palette["car_glow"]
		var car_core: Color = palette["car_core"]
		for car in world._cars:
			if car.parked_lot != null: continue
			var braking: bool = car.braking()
			for offset in (BUS_REAR_LIGHTS if car.kind == "bus" else CAR_REAR_LIGHTS):
				var lamp: Vector2 = car.to_global(offset)
				if world._features.any(func(feature): return feature.covers(lamp) or feature.bridge_covers(lamp)): continue
				if world._streams.bridges.any(func(bridge): return bridge.bridge_covers(lamp)): continue
				var point: Vector2 = world.get_canvas_transform() * lamp
				draw_circle(point, 6 if braking else 4.5, Color(car_glow, car_glow.a * (Palette.LEGACY_CAR_BRAKE_ALPHA / Palette.LEGACY_CAR_GLOW_ALPHA) if braking else car_glow.a))
				draw_circle(point, 2, Color(1, 0.32 if braking else car_core.g, car_core.b, car_core.a))
