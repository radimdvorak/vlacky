extends Node2D
## Character Art III: the 2D portrait of every catalogue look, same indices as the 3D
## contact sheet, then one look per skin tone enlarged (smile contrast) and a row of
## Christmas caps on the hairstyles. Used by tools/character_art_iii_capture.gd.
const CharacterArt := preload("res://scripts/character_art.gd")
const Looks := preload("res://scripts/view3d/person_looks.gd")
const TINT := Color("cf825b")
const SIZE := Vector2(960, 1000)
## One look for every skin tone: kluk (C skin), děvče, mladý muž, mladík.
const SKIN_LOOKS := [1, 2, 3, 11]
const CHRISTMAS_LOOKS := [2, 4, 5, 6, 8, 17]


func _draw() -> void:
	var ink := Color("3a2c27")
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color("f4ead6"))
	for look in Looks.count():
		var column := look % 6
		var row := look / 6
		draw_string(font, Vector2(column * 160 + 12, row * 180 + 22), "%d  %s" % [look, Looks.look(look).name], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
		_portrait(Vector2(column * 160 + 80, row * 180 + 112), 2.7, look, false)
	var top := 560.0
	draw_string(font, Vector2(12, top), "pleti a úsměv (zvětšeno)", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
	for i in SKIN_LOOKS.size():
		draw_rect(Rect2(i * 240 + 10, top + 8, 220, 230), Color("e6d8bd") if i % 2 == 0 else Color("cfe0c0"))
		_portrait(Vector2(i * 240 + 120, top + 160), 5.0, SKIN_LOOKS[i], false)
	top = 820.0
	draw_string(font, Vector2(12, top), "vánoční čepice", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
	for i in CHRISTMAS_LOOKS.size():
		_portrait(Vector2(i * 160 + 80, top + 100), 2.7, CHRISTMAS_LOOKS[i], true)


func _portrait(at: Vector2, scale: float, look: int, christmas: bool) -> void:
	draw_set_transform(at, 0.0, Vector2(scale, scale))
	CharacterArt.draw_character(self, "person", TINT, christmas, look)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
