extends Node2D
## Isolated map illustration; not a new saved game-object type.
var entries: Array = []
var winter := false
var evening := true

func _draw() -> void:
	for entry in entries:
		var p: Vector2 = entry.position
		if evening:
			for ring in range(5, 0, -1): draw_circle(p + entry.outward * -16, ring * 10, Color(1.0, 0.77, 0.32, 0.025))
		draw_line(p, p + Vector2(0, -48), Color("677670"), 3, true)
		var head: Vector2 = p + Vector2(0, -48) - entry.outward * 12
		draw_line(p + Vector2(0, -48), head, Color("677670"), 3, true)
		draw_circle(head + Vector2(0, 3), 3.5, Color("ffe3a0") if evening else Color("bdc6bb"))
		draw_line(head - Vector2(6, 0), head + Vector2(6, 0), Color("edf1e9") if winter else Color("63716e"), 4, true)
