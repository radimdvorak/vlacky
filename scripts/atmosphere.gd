extends CanvasLayer
const CAR_REAR_LIGHTS: Array[Vector2] = [Vector2(-15, -5), Vector2(-15, 3)]
const Probe := preload("res://scripts/cpu_probe.gd")
const BUS_REAR_LIGHTS: Array[Vector2] = [Vector2(-28.5, -8), Vector2(-28.5, 8)]

var world: Node2D
var _paint: Node2D


static func rear_light_offsets(kind: String) -> Array[Vector2]:
	return BUS_REAR_LIGHTS if kind == "bus" else CAR_REAR_LIGHTS


func _ready() -> void:
	layer = 15
	_paint = EveningPaint.new()
	_paint.world = world
	add_child(_paint)


func _process(_delta: float) -> void:
	Probe.d_begin("proc:atmosphere.gd")
	# 3D supplies its own light. Culling a canvas stops its rendering, but
	# queue_redraw would still run all the hidden lamp/occlusion work on CPU.
	visible = not world.in_3d() and world._evening
	if visible:
		Probe.q_count("atmosphere.gd#EveningPaint")
		_paint.queue_redraw()
	Probe.d_end()


class EveningPaint extends Node2D:
	var world: Node2D


	func _draw() -> void:
		if Probe.detail_enabled:
			Probe.d_begin("draw:atmosphere.gd#EveningPaint")
			_draw_body()
			Probe.d_end()
			return
		_draw_body()


	func _draw_body() -> void:
		if world.in_3d(): return  # A redraw queued just before switching views.
		draw_rect(get_viewport_rect(), Color(0.08, 0.13, 0.25, 0.38))
		# Street lamps glow above the evening tint, so the pool stays warm and visible.
		var zoom: float = world.get_canvas_transform().get_scale().x
		var view := get_viewport_rect().grow(120.0 * zoom)
		for feature in world._features:
			if feature.kind != "lamp" or feature.has_meta("hide_lamp_glow"): continue
			var light: Vector2 = feature.to_global(Vector2(18, 0))
			var point: Vector2 = world.get_canvas_transform() * light
			if not view.has_point(point): continue
			if world._features.any(func(other): return other != feature and (other.covers(light) or other.bridge_covers(light))): continue
			for i in range(6, 0, -1): draw_circle(point, i * 11.0 * zoom, Color(1, 0.82, 0.48, 0.045))
			draw_circle(point, 4.5 * zoom, Color(1, 0.94, 0.68, 0.9))
		for train in world._trains:
			var lamp: Vector2 = train.cars[0].to_global(Vector2(28, 0))
			var covered := false
			for feature in world._features:
				if feature.covers(lamp): covered = true
			if covered: continue
			var point: Vector2 = world.get_canvas_transform() * lamp
			draw_circle(point, 25, Color(1, 0.85, 0.4, 0.18))
			draw_circle(point, 10, Color(1, 0.94, 0.65, 0.42))
		for station in world._all_stations():
			var point: Vector2 = world.get_canvas_transform() * station.to_global(Vector2(0, -95))
			draw_circle(point, 20, Color(1, 0.8, 0.4, 0.16))
		for car in world._cars:
			if car.parked_lot != null: continue
			var braking: bool = car.braking()
			for offset in (BUS_REAR_LIGHTS if car.kind == "bus" else CAR_REAR_LIGHTS):
				var lamp: Vector2 = car.to_global(offset)
				if world._features.any(func(feature): return feature.covers(lamp) or feature.bridge_covers(lamp)): continue
				if world._streams.bridges.any(func(bridge): return bridge.bridge_covers(lamp)): continue
				var point: Vector2 = world.get_canvas_transform() * lamp
				draw_circle(point, 6 if braking else 4.5, Color(1, 0.12, 0.06, 0.26 if braking else 0.16))
				draw_circle(point, 2, Color(1, 0.32 if braking else 0.16, 0.14, 0.95))
