extends RefCounted
## Every station has its own colour of pennant on the roof. A thought bubble that
## wishes for a trip shows the same pennant, so a child can find the station.
const COLORS := [Color("d9534f"), Color("3f8fd2"), Color("e0a82e"), Color("4fa36b"), Color("9b6bc4"), Color("e07fae")]


static func color(index: int) -> Color:
	return COLORS[posmod(index, COLORS.size())]


## A pole with a small flag standing on `base`.
static func draw_pennant(canvas, base: Vector2, index: int, height := 30.0, alpha := 1.0) -> void:
	if index < 0: return
	var pole := Color("66594b")
	pole.a *= alpha
	var flag: Color = color(index)
	flag.a *= alpha
	canvas.draw_line(base, base + Vector2(0, -height), pole, 2.2, true)
	canvas.draw_colored_polygon(PackedVector2Array([base + Vector2(1, -height), base + Vector2(17, -height + 6), base + Vector2(1, -height + 12)]), flag)
