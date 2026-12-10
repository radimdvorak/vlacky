extends Node2D
## Character Art IV-A: a composed contact sheet with labels. It draws already rendered
## PNGs from the temp folder into a grid; the capture tool saves the viewport as JPG.
## Cells are `{"path": String, "label": String}`; the label sits above its image.
var title := ""
var subtitle := ""
var columns := 6
var cell := Vector2(260, 215)
var margin := Vector2(22, 78)
var footer := 26
var size := Vector2i(1600, 800)
var background := Color("f4ead6")
var ink := Color("3a2c27")

var _cells: Array = []
var _textures: Array = []


func configure(heading: String, note: String, cells: Array, cols: int, cell_size: Vector2, sheet_size: Vector2i) -> void:
	title = heading
	subtitle = note
	_cells = cells
	columns = cols
	cell = cell_size
	size = sheet_size
	_textures = []
	for entry in _cells:
		var path: String = entry.get("path", "")
		var image := Image.load_from_file(path) if not path.is_empty() else null
		_textures.append(ImageTexture.create_from_image(image) if image != null else null)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(size)), background)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(margin.x, 38), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink)
	if not subtitle.is_empty():
		draw_string(font, Vector2(margin.x, 62), subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink.darkened(0.15))
	for i in _cells.size():
		var column := i % columns
		var row := i / columns
		var origin := margin + Vector2(column * cell.x, row * cell.y)
		var frame := Rect2(origin, cell - Vector2(10, 12))
		draw_rect(frame, Color("e6d8bd"))
		var label: String = _cells[i].get("label", "")
		draw_string(font, origin + Vector2(6, 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
		var texture: Texture2D = _textures[i]
		if texture == null: continue
		var image_size := Vector2(texture.get_width(), texture.get_height())
		var room := Vector2(frame.size.x - 8, frame.size.y - 28)
		var scale: float = minf(room.x / image_size.x, room.y / image_size.y)
		var shown := image_size * scale
		var at := origin + Vector2((frame.size.x - shown.x) * 0.5, 22 + (frame.size.y - 22 - shown.y) * 0.5)
		draw_texture_rect(texture, Rect2(at, shown), false)
