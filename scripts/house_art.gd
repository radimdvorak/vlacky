extends RefCounted
## Shared elevated view for buildings in the landscape and their picker.
const WorldScale := preload("res://scripts/world_scale.gd")
const ChristmasArt := preload("res://scripts/christmas_art.gd")
const KINDS := ["cottage", "townhouse", "farm"]
## Wall and roof colours per kind and variant; variant 0 is the original look. The
## variant follows the house's position, so the same house has the same colours in
## 2D and 3D and neighbours differ without anything being stored.
const PALETTES := {
	"cottage": [["f0d7ad", "bd7053"], ["ecd0b4", "a5604b"], ["e8e2c4", "7d8f9c"], ["f1dcae", "b88a52"]],
	"townhouse": [["d7dfcb", "6c8590"], ["e0d8c4", "8a6a5c"], ["d8dcc8", "6f8f78"], ["e3d6bd", "b0654f"]],
	"farm": [["d9c398", "95634e"], ["d6cdb0", "7d5a48"], ["dfcfa0", "9a7b4f"], ["cfd0b0", "6b7c70"]]
}


static func variant(origin: Vector2) -> int:
	return posmod(hash(Vector2i((origin / 8.0).round())), PALETTES["cottage"].size())


## Wall and roof of a kind's variant (`wall`, `roof`).
static func colors(kind: String, variant_index := 0) -> Dictionary:
	var pair: Array = PALETTES[kind][posmod(variant_index, PALETTES[kind].size())]
	return {"wall": Color(pair[0]), "roof": Color(pair[1])}


## Channel-wise change of a variant against the original look: how a differently
## lit rendering of the same house (3D) shifts its own base colours.
static func shift(kind: String, variant_index: int) -> Dictionary:
	var base := colors(kind, 0)
	var other := colors(kind, variant_index)
	return {"wall": Color(other.wall.r / base.wall.r, other.wall.g / base.wall.g, other.wall.b / base.wall.b), "roof": Color(other.roof.r / base.roof.r, other.roof.g / base.roof.g, other.roof.b / base.roof.b)}


static func bounds(kind: String) -> Rect2:
	match kind:
		"townhouse": return Rect2(-44, -83, 96, 117)
		"farm": return Rect2(-62, -61, 132, 95)
	return Rect2(-44, -61, 96, 95)


## The front door on the facade; residents come and go through it.
static func door(kind: String) -> Rect2:
	return Rect2(-12, -5, 24, 28) if kind == "farm" else Rect2(-6, 2, 13, 21)


## The top of the chimney in the house's frame; its smoke starts there.
static func chimney_top(kind: String) -> Vector2:
	var half := 46.0 if kind == "farm" else 29.0
	var top := -34.0 if kind == "townhouse" else -12.0
	return Vector2(half * 0.45 + 4.5, top - 37.0)


static func footprint(kind: String) -> Rect2:
	# Ground contact, separate from the roof and the height of the facade.
	var half := 46.0 if kind == "farm" else 29.0
	return Rect2(-half, -2, half * 2 + 12, 30)


## The 3D wall is centred on the physical ground contact. The 2D
## footprint above includes the drawn facade's side projection.
static func wall_footprint_3d(kind: String) -> Rect2:
	var width := (1.75 if kind == "farm" else 1.3) / WorldScale.SCALE
	return Rect2(-width * 0.5, (0.26 - 0.3) / WorldScale.SCALE, width, footprint(kind).size.y)


static func wall_height_3d(kind: String) -> float:
	return 2.05 if kind == "townhouse" else 1.2


static func draw_house(canvas, kind: String, ground: Color, winter := false, lit := false, variant_index := 0, christmas := false) -> void:
	if ground.a > 0: _box(canvas, bounds(kind).grow(6), ground.darkened(0.04), 20)
	_box(canvas, Rect2(-9, 20, 18, 14), Color("c4b59a"), 3)
	var wide := kind == "farm"
	var tall := kind == "townhouse"
	var half := 46.0 if wide else 29.0
	var top := -34.0 if tall else -12.0
	var tones := colors(kind, variant_index)
	var wall: Color = tones.wall
	var roof: Color = tones.roof
	# The visible side and roof share the same receding direction.
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-half + 5, 26), Vector2(half + 6, 28), Vector2(half + 18, 7), Vector2(half + 18, top - 19), Vector2(-half + 5, top + 5)]), Color(0, 0, 0, 0.13))
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(half, top), Vector2(half + 12, top - 21), Vector2(half + 12, 1), Vector2(half, 22)]), wall.darkened(0.15))
	_box(canvas, Rect2(-half, top, half * 2, 22 - top), wall, 3)
	canvas.draw_line(Vector2(-half, 22), Vector2(half, 22), wall.darkened(0.12), 4, true)
	var near_roof := PackedVector2Array([Vector2(-half - 6, top + 1), Vector2(half + 6, top + 1), Vector2(half + 13, top - 23), Vector2(-half + 1, top - 23)])
	var far_roof := PackedVector2Array([near_roof[3], near_roof[2], Vector2(half + 17, top - 39), Vector2(-half + 9, top - 39)])
	canvas.draw_colored_polygon(far_roof, roof.darkened(0.12))
	canvas.draw_colored_polygon(near_roof, roof)
	canvas.draw_line(near_roof[0], near_roof[1], roof.darkened(0.2), 3, true)
	canvas.draw_line(near_roof[3], near_roof[2], roof.lightened(0.15), 3, true)
	if christmas: ChristmasArt.garland(canvas, Vector2(-half + 2, top + 3), Vector2(half + 2, top + 3), 2.0, 7, lit)
	if winter:
		canvas.draw_colored_polygon(far_roof, Color("e0e8e1"))
		canvas.draw_colored_polygon(PackedVector2Array([near_roof[0] + Vector2(2, -4), near_roof[1] + Vector2(-1, -4), near_roof[2], near_roof[3]]), Color("f0f3eb"))
	var chimney := Vector2(half * 0.45, top - 37)
	_box(canvas, Rect2(chimney, Vector2(9, 19)), roof.darkened(0.24), 2)
	canvas.draw_line(chimney + Vector2(0, 1), chimney + Vector2(9, 1), Color("dbccae") if winter else roof.darkened(0.36), 3, true)
	if wide:
		_box(canvas, Rect2(-12, -5, 24, 28), Color("997049"), 3)
		canvas.draw_line(Vector2(-10, 19), Vector2(10, -1), Color("c9aa7b"), 2, true)
		canvas.draw_line(Vector2(-10, -1), Vector2(10, 19), Color("c9aa7b"), 2, true)
	else:
		_box(canvas, Rect2(-6, 2, 13, 21), Color("8e7355"), 3)
		canvas.draw_circle(Vector2(3, 13), 1.3, Color("ddc397"))
	var windows := [Vector2(-30, 0), Vector2(30, 0)] if wide else [Vector2(-19, -1), Vector2(18, -1)]
	if tall: windows.append_array([Vector2(-19, -22), Vector2(18, -22)])
	for point in windows:
		if lit: canvas.draw_circle(point, 13, Color(1, 0.82, 0.42, 0.12))
		_box(canvas, Rect2(point - Vector2(5, 5), Vector2(10, 10)), Color("f2ce7c") if lit else Color("83b2b9"), 2)
		canvas.draw_line(point + Vector2(0, -4), point + Vector2(0, 4), wall.lightened(0.12), 1.3, true)
		canvas.draw_line(point + Vector2(-4, 0), point + Vector2(4, 0), wall.lightened(0.12), 1.3, true)
	if christmas:
		# A small wreath on the wall just above the door, clear of the door and the windows.
		var door_rect := door(kind)
		ChristmasArt.wreath(canvas, Vector2(door_rect.get_center().x, door_rect.position.y - 8.0), 4.5, lit)
	if kind == "cottage":
		for x in [-19, 18]:
			_box(canvas, Rect2(x - 7, 7, 14, 5), Color("95684f"), 2)
			for dx in [-4, 0, 4]: canvas.draw_circle(Vector2(x + dx, 6), 2.3, Color("dfaaa4") if not winter else Color("e5ece2"))
	if wide:
		for x in [-53, 57]:
			canvas.draw_line(Vector2(x, 14), Vector2(x, 28), Color("b29870"), 3, true)
			canvas.draw_line(Vector2(x, 18), Vector2(x + signf(x) * 7, 18), Color("b29870"), 2, true)


static func _box(canvas, rect: Rect2, color: Color, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	canvas.draw_style_box(style, rect)
