extends Control
## Foam on the windscreen while the vehicle is washed and seen from its cab: thick at the
## edges, clear in the middle, a few bubbles; at the end a small glint. Lies over the 3D picture and under every
## control; hidden, and free, at any other time.
const Art := preload("res://scripts/wash_art.gd")
const CLUMPS := 96
const BUBBLES := 9
## The stars of the glint, as shares of the screen: away from the controls.
const STARS := [Vector2(0.30, 0.34), Vector2(0.72, 0.42), Vector2(0.44, 0.60)]

var _foam := 0.0
var _shine := 0.0
var _clock := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


## `pose` is the vehicle whose cab is looked from, or null; `phase` the part of the day.
func sync(pose, phase := "day") -> void:
	var foam: float = pose.foam if pose != null else 0.0
	var shine: float = pose.shine if pose != null else 0.0
	if foam <= 0.0 and shine <= 0.0:
		if visible: hide()
		return
	show()
	self_modulate = Art.LIGHT.get(phase, Color.WHITE)
	if foam == _foam and shine == _shine and pose.wash_clock == _clock: return
	_foam = foam
	_shine = shine
	_clock = pose.wash_clock
	queue_redraw()


func _draw() -> void:
	var unit := minf(size.x, size.y)
	if _shine > 0.0:
		for i in STARS.size(): _stamp(Art.STAR, STARS[i] * size, unit * 0.06 * Art.star_size(i, _shine), Color.WHITE)
	if _foam <= 0.0: return
	for i in CLUMPS:
		# Running down slowly, each at its own pace, and back in at the top.
		var along := Art.spread(i, 2)
		var down := fposmod(Art.spread(i, 3) + _clock * lerpf(0.012, 0.035, Art.spread(i, 4)), 1.0)
		var at := Vector2(along, down * 1.16 - 0.08)
		var out := ((at - Vector2(0.5, 0.52)) / Vector2(0.44, 0.47)).length()
		var there := smoothstep(0.90, 0.98, out + (Art.spread(i, 5) - 0.5) * 0.14) * smoothstep(Art.spread(i, 1) * 0.6, Art.spread(i, 1) * 0.6 + 0.4, _foam)
		if there <= 0.02: continue
		_stamp(Art.CLUMP, at * size, unit * lerpf(0.09, 0.17, Art.spread(i, 6)) * there, Color(1, 1, 1, 0.94))
	for i in BUBBLES:
		var age := fposmod(_clock / 5.0 + Art.spread(i, 7), 1.0)
		var at := Vector2(0.16 + 0.68 * Art.spread(i, 8) + 0.01 * sin(_clock * 1.3 + i), 0.85 - 0.7 * age)
		_stamp(Art.BUBBLE, at * size, unit * lerpf(0.018, 0.045, Art.spread(i, 9)) * _foam * sin(PI * age), Art.TINTS[i % 4])


func _stamp(cell: Rect2, at: Vector2, radius: float, color: Color) -> void:
	draw_texture_rect_region(Art.SHEET, Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), cell, color)
