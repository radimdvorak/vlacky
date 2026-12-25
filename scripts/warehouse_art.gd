extends RefCounted
## Warm wooden-toy drawing for the roadside warehouse with loading ramp.
## Local +X runs along the host road; the road lies toward -Y and the shed toward +Y.
const CarArt := preload("res://scripts/road_car_art.gd")
const ChristmasArt := preload("res://scripts/christmas_art.gd")

const RAMP_RECT := Rect2(-56, -28, 112, 26)
const SHED_RECT := Rect2(-52, -2, 104, 34)
const BOUNDS := Rect2(-60, -30, 120, 68)
const SLOTS := [Vector2(-41.0, -15.0), Vector2(-13.7, -15.0), Vector2(13.7, -15.0), Vector2(41.0, -15.0)]
const RAMP_HEIGHT_3D := 0.32
const CRATE_SCALE := 0.70

## Shared seasonal planter colours (matching ParkingLot / 3D foliage tones).
const PLANTER_FOLIAGE := {
	"spring": Color("86b673"),
	"summer": Color("5f8f58"),
	"autumn": Color("c4873f"),
	"winter": Color("eef3ee"),
}
const PLANTER_ACCENT := {
	"spring": Color("e5aec4"),
	"summer": Color("78a768"),
	"autumn": Color("dda55b"),
	"winter": Color("fafcf8"),
}


static func draw_warehouse(canvas, season := "summer", bound := true, evening := false, christmas := false, linked := false, helpers_on := false) -> void:
	var winter := season == "winter"
	var apron := Color("dce3d8") if winter else Color("cfc5ab")
	var wood_dark := Color("7d5939")
	var wood_mid := Color("a6794d")
	var wood_light := Color("c89d6b")
	var wall_color := Color("e2d3b5") if not winter else Color("ebe6d8")
	var roof_main := Color("eef2ea") if winter else Color("a95b45")
	var roof_shadow := Color("d6ddd2") if winter else Color("8f4a37")
	var canopy_color := Color("eef2ea") if winter else Color("b86d52")

	# Soft ground apron and cast shadow.
	CarArt.box(canvas, Rect2(-59, -29, 118, 65), apron, 7)
	CarArt.box(canvas, Rect2(-55, -24, 114, 58), Color(0, 0, 0, 0.14), 5)

	# Raised wooden loading ramp facing the road (-Y).
	CarArt.box(canvas, Rect2(RAMP_RECT.position.x, RAMP_RECT.position.y - 2, RAMP_RECT.size.x, RAMP_RECT.size.y + 4), wood_dark, 3)
	CarArt.box(canvas, RAMP_RECT, Color("dde2da") if winter else wood_light, 2)
	# Subtle plank lines along the ramp length.
	var plank_ink := Color("b8c2b7") if winter else Color("a37649")
	for y in [-23, -18, -13, -8]:
		canvas.draw_line(Vector2(-54, y), Vector2(54, y), plank_ink, 1.0, true)
	# Four subtle crate spot guides centered on SLOTS.
	var spot_ink := Color("9aa69a", 0.55) if winter else Color("8b613b", 0.45)
	for slot in SLOTS:
		var box_rect := Rect2(slot + Vector2(-11, -9.5), Vector2(22, 19))
		canvas.draw_rect(box_rect, spot_ink, false, 1.4)
	# Snowy front edge highlight in winter.
	if winter:
		canvas.draw_line(Vector2(-54, -27), Vector2(54, -27), Color("f8fbf6"), 2.5, true)

	# Shed body behind the ramp (+Y).
	CarArt.box(canvas, SHED_RECT, wall_color, 4)
	# Vertical timber siding lines on the front lip just above the ramp.
	for x in range(-44, 52, 12):
		canvas.draw_line(Vector2(x, -2), Vector2(x, 3), wood_dark.darkened(0.05), 1.0, true)

	# Double wooden cargo doors and small glowing window on the road-facing facade strip.
	CarArt.box(canvas, Rect2(-18, -3.5, 36, 5), wood_mid, 1)
	canvas.draw_line(Vector2(0, -3.5), Vector2(0, 1.5), wood_dark, 1.5, true)
	# Window glow visible along the front eave when evening falls.
	var win_rect := Rect2(26, -3.5, 14, 4.5)
	CarArt.box(canvas, win_rect, Color("f6d57f") if evening else Color("7baab2"), 1)
	if evening:
		canvas.draw_circle(Vector2(33, -2), 18, Color(1.0, 0.84, 0.44, 0.16))

	# Small roofed canopy over the back half of the ramp so crates stay readable from above.
	var canopy_rect := Rect2(-55, -14, 110, 14)
	for x in [-51, -27.3, 27.3, 51]:
		canvas.draw_circle(Vector2(x, -6), 2.5, wood_dark)
	var canopy_fill := canopy_color
	canopy_fill.a = 0.72
	CarArt.box(canvas, canopy_rect, canopy_fill, 3)

	# Pitched wooden roof of the main shed (ridge runs along X).
	var roof_rect := SHED_RECT.grow_individual(4, 3, 4, 4)
	var ridge_y := roof_rect.position.y + roof_rect.size.y * 0.48
	CarArt.box(canvas, roof_rect, roof_main, 4)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(roof_rect.position.x + 2, ridge_y),
		Vector2(roof_rect.end.x - 2, ridge_y),
		Vector2(roof_rect.end.x - 2, roof_rect.end.y - 2),
		Vector2(roof_rect.position.x + 2, roof_rect.end.y - 2),
	]), roof_shadow)
	# Ridge beam.
	canvas.draw_line(Vector2(roof_rect.position.x + 2, ridge_y), Vector2(roof_rect.end.x - 2, ridge_y), Color("d5dce0") if winter else wood_dark, 2.5, true)
	# Wooden roof plank lines (subtle on snow).
	var seam := Color("dbe2d9") if winter else roof_shadow.darkened(0.14)
	for x in range(-44, 52, 16):
		canvas.draw_line(Vector2(x, roof_rect.position.y + 3), Vector2(x, roof_rect.end.y - 3), seam, 1.0, true)

	# Small seasonal corner planters beside the shed ends (matches 3D exactly).
	var leaf: Color = PLANTER_FOLIAGE.get(season, PLANTER_FOLIAGE["summer"])
	var accent: Color = PLANTER_ACCENT.get(season, PLANTER_ACCENT["summer"])
	for sx in [-56.0, 56.0]:
		CarArt.box(canvas, Rect2(sx - 4.0, 22, 8, 8), wood_dark, 2)
		canvas.draw_circle(Vector2(sx, 26.0), 4.2, leaf)
		canvas.draw_circle(Vector2(sx - 1.2, 24.8), 2.0, accent)

	# Small road-side cargo sign post (muted grey when unbound), clear of crate slot 0.
	canvas.draw_line(Vector2(-55, -25), Vector2(-55, -21), wood_dark, 2.2, true)
	if linked:
		var ring_color := Color("528b80") if helpers_on else Color("d8b27c")
		canvas.draw_circle(Vector2(-55, -26.5), 6.8, ring_color)
	canvas.draw_circle(Vector2(-55, -26.5), 5.0, Color("b87a3d") if bound else Color("9e9d93"))
	CarArt.box(canvas, Rect2(-57.8, -28.8, 5.6, 4.6), Color("f2ce86") if bound else Color("d5d3ca"), 1)
	canvas.draw_line(Vector2(-57.0, -28.0), Vector2(-53.0, -25.0), Color("8c5d32") if bound else Color("8b8a82"), 1.0, true)

	# Christmas garland along the road-facing eave and a little wreath on the roof edge.
	if christmas:
		ChristmasArt.garland(canvas, Vector2(-46, -2), Vector2(46, -2), 2.5, 9, evening)
		ChristmasArt.wreath(canvas, Vector2(0, 8), 5.5, evening)


## Subtle warm plank-coloured ground dots between a placed warehouse and its
## linked station (drawn into the warehouse's own cached canvas batch).
static func draw_transship_dots(canvas, from_local: Vector2, to_local: Vector2, helpers_on := false) -> void:
	var delta := to_local - from_local
	var dist := delta.length()
	if dist < 105.0: return
	var dir := delta / dist
	var start := from_local + dir * 48.0
	var end := to_local - dir * 58.0
	var span := start.distance_to(end)
	if span < 12.0: return
	var count := clampi(int(round(span / 20.0)) + 1, 2, 10)
	var outer := Color("528b80", 0.42) if helpers_on else Color("b38b59", 0.34)
	var core := Color("fff3d4", 0.65) if helpers_on else Color("f2d9b1", 0.48)
	for i in count:
		var pt := start.lerp(end, float(i) / maxf(1.0, float(count - 1)))
		canvas.draw_circle(pt, 3.6, outer)
		canvas.draw_circle(pt, 1.8, core)


## Soft warm dotted/dashed connector line drawn in world space while dragging a
## warehouse near a station or a station near a warehouse.
static func draw_transship_preview(canvas: CanvasItem, from_world: Vector2, to_world: Vector2, unit: float, helpers_on := false) -> void:
	var delta := to_world - from_world
	var dist := delta.length()
	if dist < 4.0: return
	var dir := delta / dist
	var line_color := Color("528b80", 0.68) if helpers_on else Color("c89d6b", 0.68)
	var glow_color := Color("fff3d4", 0.55) if helpers_on else Color("f2d9b1", 0.45)
	var dash := 10.0 * unit
	var gap := 8.0 * unit
	var pos := 0.0
	while pos < dist:
		var seg_end := minf(dist, pos + dash)
		canvas.draw_line(from_world + dir * pos, from_world + dir * seg_end, glow_color, 5.5 * unit, true)
		canvas.draw_line(from_world + dir * pos, from_world + dir * seg_end, line_color, 3.0 * unit, true)
		pos += dash + gap
	for end_pt in [from_world, to_world]:
		canvas.draw_circle(end_pt, 8.0 * unit, glow_color)
		canvas.draw_arc(end_pt, 8.0 * unit, 0.0, TAU, 24, line_color, 2.5 * unit, true)
