extends RefCounted
## Source art shared by the runtime atlas and vector fallback.
## Benchmark A/B and test counters for the waiting-train bubble (B1D); static
## state lives in this RefCounted script, not on the Node script (see VI-B1).
static var skip_culled_wait_indicator := true
static var skipped_draws := 0
static var drawn := 0

static func box(canvas, rect: Rect2, color: Color, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	canvas.draw_style_box(style, rect)

static func locomotive(canvas, color: Color) -> void:
	box(canvas, Rect2(-29, -17, 58, 34), Color(0, 0, 0, 0.18), 9)
	box(canvas, Rect2(-27, -15, 54, 30), color, 8)
	box(canvas, Rect2(-6, -11, 30, 22), color.lightened(0.15), 11)
	box(canvas, Rect2(-27, -15, 20, 30), color.darkened(0.35), 6)
	canvas.draw_circle(Vector2(14, 0), 6, Color(0.2, 0.2, 0.22))
	canvas.draw_circle(Vector2(26, 0), 3.5, Color(1, 0.95, 0.6))

static func wagon(canvas, color: Color) -> void:
	box(canvas, Rect2(-27, -16, 54, 32), Color(0, 0, 0, 0.18), 7)
	box(canvas, Rect2(-25, -14, 50, 28), color, 6)
	box(canvas, Rect2(-21, -10, 42, 20), color.darkened(0.12), 3)
	for x in [-12, 0, 12]:
		canvas.draw_line(Vector2(x, -8), Vector2(x, 8), color.darkened(0.22), 1, true)
