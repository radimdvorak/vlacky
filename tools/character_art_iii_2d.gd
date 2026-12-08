extends Node2D
## Character Art III: the 2D portrait of every catalogue look, same indices as the 3D
## contact sheet. Used by tools/character_art_iii_capture.gd.
const CharacterArt := preload("res://scripts/character_art.gd")
const Looks := preload("res://scripts/view3d/person_looks.gd")
const TINT := Color("cf825b")


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(960, 540)), Color("f4ead6"))
	for look in Looks.count():
		var column := look % 6
		var row := look / 6
		draw_string(ThemeDB.fallback_font, Vector2(column * 160 + 12, row * 180 + 22), "%d  %s" % [look, Looks.look(look).name], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("3a2c27"))
		draw_set_transform(Vector2(column * 160 + 80, row * 180 + 112), 0.0, Vector2(2.7, 2.7))
		CharacterArt.draw_character(self, "person", TINT, false, look)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
