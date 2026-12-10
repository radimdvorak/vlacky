extends Node2D
## Character Art IV-B: the reference board of the current 2D portraits of all five species,
## enlarged with labels. Colours come from `scripts/character_art.gd`.
const CharacterArt := preload("res://scripts/character_art.gd")
const KINDS := ["rabbit", "cat", "dog", "turtle", "deer"]
const NAMES := ["králíček", "kočička", "pejsek", "želva", "srneček"]
const SIZE := Vector2i(1600, 520)


func _draw() -> void:
	var ink := Color("3a2c27")
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE)), Color("f4ead6"))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(24, 40), "Současné 2D portréty – barevná předloha", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink)
	for i in KINDS.size():
		var at := Vector2(170 + i * 315, 330)
		draw_set_transform(at, 0.0, Vector2(6.2, 6.2))
		CharacterArt.draw_character(self, KINDS[i], Color("cf825b"), false, 0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_string(font, Vector2(80 + i * 315, 470), NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, ink)
