extends Node2D
## Character Art V: the 2D portrait board of the six pilot looks in every outfit
## state, enlarged, with a game-scale copy of each figure in the cell corner.
## Colours and states come from `scripts/character_art.gd` and `person_outfits.gd`.
const CharacterArt := preload("res://scripts/character_art.gd")
const Looks := preload("res://scripts/person_looks.gd")
const Outfits := preload("res://scripts/person_outfits.gd")
const SIZE := Vector2i(1700, 3260)
const COLUMNS := [["jaro", 2], ["léto", 0], ["podzim", 3], ["zima", 4], ["Vánoce", 5]]
## The same per-look tints as the 3D boards and group scenes (Main.TRAIN_COLORS
## order; pilot looks by their pilot index, the rest by look index).
const TRAIN := [Color("e4572e"), Color("2e86ab"), Color("f2a441"), Color("3bb273"), Color("8e5ea2")]


static func tint_for(look: int) -> Color:
	var pilot_index := Outfits.PILOT_LOOKS.find(look)
	return TRAIN[(pilot_index if pilot_index >= 0 else look) % TRAIN.size()]


func _draw() -> void:
	var ink := Color("3a2c27")
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE)), Color("f4ead6"))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(24, 40), "Character Art V-B – 2D portréty všech 18 vzhledů podle období", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink)
	draw_string(font, Vector2(24, 64), "každá buňka: vlevo zvětšeně, v rohu v herním měřítku", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink.darkened(0.15))
	var cell := Vector2(330, 172)
	var origin0 := Vector2(70, 84)
	for c in COLUMNS.size():
		draw_string(font, origin0 + Vector2(c * cell.x + 120, 22), COLUMNS[c][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)
	for r in Looks.count():
		var look: int = r
		var row_at := origin0 + Vector2(0, 30 + r * cell.y)
		draw_string(font, row_at + Vector2(-62, 96), Looks.look(look).name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
		for c in COLUMNS.size():
			var dress: int = COLUMNS[c][1]
			var at := row_at + Vector2(c * cell.x + 120, 92)
			draw_rect(Rect2(at - Vector2(70, 92), Vector2(140, 160)), Color("e6d8bd"))
			draw_set_transform(at, 0.0, Vector2.ONE * 3.1)
			CharacterArt.draw_character(self, "person", tint_for(look), false, look, dress)
			draw_set_transform(at + Vector2(52, 52), 0.0, Vector2.ONE)
			CharacterArt.draw_character(self, "person", tint_for(look), false, look, dress)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
