extends Node2D
## Native drawings baked only when the season changes; every detail shares one texture.
const SLOT := 80.0
const RASTER_SCALE := 2.0
const ChristmasArt := preload("res://scripts/christmas_art.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
var season := ""
var _palette: Array[Color] = []

static func source(slot: int) -> Rect2:
	var origin := Vector2(slot % 8, floori(slot / 8.0)) * SLOT
	var crop := Rect2(0, 0, 48, 48)
	if slot in range(32, 40) or slot == 45: crop = Rect2(16, 0, 48, 68)
	elif slot == 40: crop = Rect2(35, 27, 10, 15)
	elif slot == 41: crop = Rect2(34, 27, 12, 15)
	elif slot >= 42: crop = Rect2(32, 32, 16, 16)
	return Rect2((origin + crop.position) * RASTER_SCALE, crop.size * RASTER_SCALE)

func _draw() -> void:
	if Probe.detail_enabled:
		Probe.d_begin("draw:landscape_art.gd")
		_draw_body()
		Probe.d_end()
		return
	_draw_body()


func _draw_body() -> void:
	for slot in 46:
		draw_set_transform(Vector2(slot % 8, floori(slot / 8.0)) * SLOT)
		if slot < 32:
			var style := StyleBoxFlat.new()
			style.bg_color = _palette[2 if slot < 16 else 3]
			style.anti_aliasing = true
			for corner in 4: style.set_corner_radius(corner, 16 if (slot % 16) & (1 << corner) else 0)
			draw_style_box(style, Rect2(0, 0, 48, 48))
		elif slot < 36: _draw_tree(Vector2(40, 40), (slot - 32) / 3.0)
		elif slot < 39: _draw_conifer(Vector2(40, 40), (slot - 36) / 2.0)
		elif slot == 39: _draw_bush(Vector2(40, 40))
		elif slot == 40: _draw_wheat(Vector2(40, 40), 0.5)
		elif slot == 41:
			for x in [-4, 0, 4]: draw_line(Vector2(40, 40), Vector2(40 + x, 40 + (-11 if x == 0 else -9)), _palette[1], 2, true)
		elif slot == 44: draw_circle(Vector2(40, 40), 5, Color("f1f4ed"))
		elif slot == 45: ChristmasArt.spruce(self, Vector2(40, 58), 54.0, 45)
		else:
			var petal := Color.WHITE if slot == 42 else Color(1.0, 0.85, 0.9)
			for k in 5: draw_circle(Vector2(40, 40) + Vector2.from_angle(k * TAU / 5.0) * 4, 3, petal)
			draw_circle(Vector2(40, 40), 2.5, Color(1, 0.8, 0.2))

func _draw_tree(point: Vector2, variant: float) -> void:
	draw_tree(self, point, variant, _palette[4].lerp(_palette[5], variant), season)


static func draw_tree(canvas, point: Vector2, variant: float, leaf: Color, tree_season: String) -> void:
	canvas.draw_circle(point + Vector2(3, 7), 20, Color(0.22, 0.36, 0.17, 0.13))
	canvas.draw_line(point + Vector2(0, -10), point + Vector2(0, 7), Color("8b704d"), 5, true)
	canvas.draw_circle(point + Vector2(-8, -10), 15, leaf.darkened(0.08))
	canvas.draw_circle(point + Vector2(8, -10), 15, leaf)
	canvas.draw_circle(point + Vector2(0, -22), 16, leaf.lightened(0.08))
	canvas.draw_arc(point + Vector2(-1, -22), 10, PI * 1.1, PI * 1.65, 8, Color(0.8, 0.89, 0.6, 0.4), 2, true)
	if tree_season == "spring" and variant > 0.5:
		for offset in [Vector2(-8, -22), Vector2(10, -12), Vector2(2, -30)]: canvas.draw_circle(point + offset, 3.5, Color("f1c9cd"))
	elif tree_season == "autumn":
		for offset in [Vector2(-13, 9), Vector2(15, 6)]: canvas.draw_circle(point + offset, 3, leaf)
	elif tree_season == "winter":
		canvas.draw_line(point + Vector2(0, 6), point + Vector2(0, -24), Color("98a899"), 2, true)
		for side in [-1, 1]: canvas.draw_line(point + Vector2(0, -9), point + Vector2(side * 10, -20), Color("98a899"), 2, true)


func _draw_conifer(point: Vector2, variant: float) -> void:
	draw_circle(point + Vector2(3, 7), 20, Color(0.22, 0.36, 0.17, 0.13))
	draw_line(point + Vector2(0, -9), point + Vector2(0, 10), Color("8b704d"), 5, true)
	var leaf := Color("3f6d5a").lerp(Color("648b66"), variant)
	if season == "winter": leaf = leaf.lerp(Color("9fb8ab"), 0.6)
	for tier in [[-17, 7, 21], [-27, -3, 16], [-38, -15, 11]]:
		var tip := point + Vector2(0, tier[0])
		var left := point + Vector2(-tier[2], tier[1])
		var right := point + Vector2(tier[2], tier[1])
		var ink := leaf.lightened((7.0 - tier[1]) * 0.003)
		var outline := PackedVector2Array([tip, left, right, tip])
		draw_colored_polygon(outline, ink)
		draw_polyline(outline, ink, 1.0, true)
		if season == "winter":
			var cap := PackedVector2Array([tip, tip.lerp(left, 0.55), tip.lerp(right, 0.55), tip])
			draw_colored_polygon(cap, Color("eff2e9"))
			draw_polyline(cap, Color("eff2e9"), 1.0, true)


func _draw_bush(point: Vector2) -> void:
	draw_circle(point + Vector2(3, 8), 19, Color(0.22, 0.36, 0.17, 0.13))
	var leaf := _palette[4].lerp(_palette[5], 0.6)
	for crown in [Vector3(-10, 0, 12), Vector3(10, 0, 12), Vector3(0, -9, 14)]:
		draw_circle(point + Vector2(crown.x, crown.y), crown.z, leaf)
		leaf = leaf.lightened(0.05)
	if season == "spring":
		for offset in [Vector2(-10, -3), Vector2(10, 0), Vector2(0, -12)]: draw_circle(point + offset, 3, Color("f1c9cd"))
	elif season == "winter":
		for offset in [Vector2(-10, -4), Vector2(10, -4), Vector2(0, -13)]: draw_circle(point + offset, 8, Color("eff2e9"))


func _draw_wheat(point: Vector2, variant: float) -> void:
	var ink := _palette[6].lightened(variant * 0.08)
	if season == "winter":
		draw_line(point + Vector2(-3, 0), point + Vector2(3, 0), _palette[7], 2, true)
		return
	if season == "autumn":
		draw_line(point, point + Vector2(0, -4), ink, 1.4, true)
		return
	draw_line(point, point + Vector2(0, -9), ink, 1.4, true)
	for y in [-4, -7]:
		for side in [-1, 1]: draw_line(point + Vector2(0, y), point + Vector2(side * 3, y - 3), _palette[7], 2, true)


