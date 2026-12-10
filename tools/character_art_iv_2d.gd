extends Node2D
## Character Art IV-A: the reference board of the current 2D portraits of the rabbit, cat
## and dog, enlarged with labels. Colours come from `scripts/character_art.gd`.
const CharacterArt := preload("res://scripts/character_art.gd")
const KINDS := ["rabbit", "cat", "dog"]
const NAMES := ["králíček", "kočička", "pejsek"]
const SIZE := Vector2i(1200, 520)


func _draw() -> void:
	var ink := Color("3a2c27")
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE)), Color("f4ead6"))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(24, 40), "Současné 2D portréty – barevná předloha", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink)
	for i in KINDS.size():
		var at := Vector2(200 + i * 400, 330)
		draw_set_transform(at, 0.0, Vector2(6.2, 6.2))
		CharacterArt.draw_character(self, KINDS[i], Color("cf825b"), false, 0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_string(font, Vector2(120 + i * 400, 470), NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, ink)
