extends RefCounted
## Coordinates are (ground x, ground y, height), shared by both renderers and play.
## Benchmark A/B and test counters live here, in a plain RefCounted script: static
## state on the inherited Node script (Playground -> PlotFeature -> RailFeature)
## kept the script graph alive at exit in the headless view suite.
static var skip_culled_draws := true
static var skipped_draws := 0
static var drawn := 0
## Recorded static-prefix triangles per [season, christmas, lit]: the ground,
## trees and fixed toys are rebuilt and triangulated only once per visual
## state, then replayed under the draw's transform. The swing and carousel
## seat stay live. At most 4 seasons x 2 x 2 keys can exist; the cache clears
## if it ever grows past the limit.
static var _static_prefixes := {}
const STATIC_PREFIX_LIMIT := 16
const LandscapeArt := preload("res://scripts/landscape_art.gd")
const ChristmasArt := preload("res://scripts/christmas_art.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const FOOTPRINT := Rect2(-170, -100, 360, 225)
const BOUNDS := Rect2(-178, -132, 376, 262)
## The perimeter figures must enter by: the footprint's sides and back, with the
## gate opening in the front line at the entrance (BuildingAids.PLAYGROUND_GATE_Y).
const FENCE := [Vector2(-30, 115), Vector2(-170, 115), Vector2(-170, -100), Vector2(190, -100), Vector2(190, 115), Vector2(30, 115)]
const TREE_SITES := [Vector2(-128, -65), Vector2(146, -70)]
const FOLIAGE := {"spring": Color("80ae65"), "summer": Color("57835c"), "autumn": Color("c58d4d"), "winter": Color("aabcb0")}
const SLOTS := {"tower": Vector3(55, 0, 30), "bridge": Vector3(0, -14, 30), "slide": Vector3(-55, 1, 30), "swing": Vector3(138, 28, 20), "bench": Vector3(-132, 98, 24),
	"carousel": Vector3(20, 46, 16)}
## A small carousel: a pole with a round platform and one seat that turns with
## it. One seat only: the yard has no room for more without overlapping children.
const CAROUSEL := Vector2(2, 46)
const CAROUSEL_RADIUS := 24.0
const CAROUSEL_SEAT_RADIUS := 18.0
const CAROUSEL_SEAT := Vector3(13, 9, 7)
const CAROUSEL_SEAT_COLOR := Color("bd7053")
const CAROUSEL_POLE := 50.0
const CAROUSEL_SLOT := "carousel"
## Fixed places for lamps: beside each tree and by the bench (ground x, y).
const LAMP_SOCKETS := [Vector2(-96, -72), Vector2(112, -78), Vector2(-96, 92)]
const SWING_PIVOT := Vector3(138, 28, 74)
const SWING_LENGTH := 54.0
const SWING_SEAT := Vector3(28, 10, 4)
const SWING_ROPES := [-11.0, 11.0]
const SLIDE_WIDTH := 28.0
# A planted ordinary broadleaf: the same range as forest trees, independent of tint.
const TREE_HEIGHT := 1.2
const TREE_WIDTH := 0.68
const WOOD := Color("ab8056")
const BLUE := Color("779eaa")

static func project(p: Vector3) -> Vector2: return Vector2(p.x, p.y - p.z * 0.65)

static func slide(t: float) -> Vector3:
	var u := clampf(t, 0, 1)
	return Vector3(-55, lerpf(1, 80, u), lerpf(30, 0, smoothstep(0, 1, u)))

static func swing(angle: float) -> Vector3:
	return SWING_PIVOT + Vector3(0, sin(angle) * SWING_LENGTH, -cos(angle) * SWING_LENGTH)


## The place of the carousel seat; it turns with the carousel.
static func carousel_seat(angle: float) -> Vector3:
	return Vector3(CAROUSEL.x + cos(angle) * CAROUSEL_SEAT_RADIUS, CAROUSEL.y + sin(angle) * CAROUSEL_SEAT_RADIUS, 16.0)
static func box(parts: Array, at: Vector3, size: Vector3, color: Color, fine := false) -> void:
	parts.append({"at": at, "size": size, "color": color, "fine": fine})


## A round part on the ground: the platform of the carousel.
static func disc(parts: Array, at: Vector3, diameter: float, height: float, color: Color) -> void:
	parts.append({"at": at, "size": Vector3(diameter, diameter, height), "color": color, "disc": true, "fine": false})

static func parts(season: String) -> Array:
	var result: Array = []
	var winter := season == "winter"
	var snow := Color("edf1e8")
	box(result, Vector3(10, 7.5, 1), Vector3(340, 200, 2), Color("e3eadf") if winter else Color("b9cd94"))
	box(result, Vector3(-55, 48, 2), Vector3(46, 94, 3), Color("e0e7dc") if winter else Color("dfd1ad"))
	box(result, Vector3(138, 43, 2), Vector3(74, 112, 3), Color("e0e7dc") if winter else Color("dfd1ad"))
	for x in [-55, 55]:
		box(result, Vector3(x, -22, 27), Vector3(42, 46, 6), snow if winter else WOOD.lightened(0.13))
		for dx in [-18, 18]:
			for y in [-42, -2]: box(result, Vector3(x + dx, y, 40), Vector3(4, 4, 80), WOOD)
		box(result, Vector3(x, -44, 53), Vector3(42, 3, 4), snow if winter else WOOD)
		for dx in [-19, 19]: box(result, Vector3(x + dx, -22, 53), Vector3(3, 42, 4), snow if winter else WOOD)
		# Roof is a broad, low pyramid; the front opening stays clear of portraits.
		result.append({"at": Vector3(x, -22, 80), "size": Vector3(54, 54, 14), "color": snow if winter else BLUE, "roof": true, "fine": false})
	box(result, Vector3(0, -24, 27), Vector3(70, 22, 6), snow if winter else WOOD.lightened(0.13))
	for y in [-37, -11]:
		box(result, Vector3(0, y, 54), Vector3(72, 3, 4), snow if winter else WOOD)
		for x in [-24, 0, 24]: box(result, Vector3(x, y, 42), Vector3(3, 3, 24), WOOD, true)
	for i in 5:
		box(result, Vector3(55, 6 + i * 9, 27 - i * 6), Vector3(32, 10, 6), snow if winter else WOOD.lightened(0.1))
	for side in [-1, 1]:
		for y in [8, 48]: box(result, Vector3(138 + side * 25, y, 38), Vector3(4, 4, 76), WOOD)
	box(result, Vector3(138, 28, 76), Vector3(61, 5, 5), snow if winter else WOOD)
	# The slide follows exactly the same sampled curve as its passenger.
	for i in 14:
		var a := slide(float(i) / 14)
		var b := slide(float(i + 1) / 14)
		result.append({"a": a, "b": b, "width": SLIDE_WIDTH, "color": BLUE, "slide": true, "fine": false})
	# Bench by the entrance.
	# Seat matches the stop: .86 x .16 x .08 at height .4 in 3D.
	box(result, Vector3(-132, 94, 20), Vector3(43, 8, 4), snow if winter else WOOD)
	box(result, Vector3(-132, 88.5, 31), Vector3(43, 3, 18), WOOD)
	for x in [-148, -116]: box(result, Vector3(x, 94, 11.5), Vector3(2.5, 3, 16), WOOD)
	# The carousel keeps its pole and platform; the seats turn with it.
	disc(result, Vector3(CAROUSEL.x, CAROUSEL.y, 12), CAROUSEL_RADIUS * 2.0, 4, snow if winter else Color("c98a5e"))
	box(result, Vector3(CAROUSEL.x, CAROUSEL.y, CAROUSEL_POLE * 0.5), Vector3(6, 6, CAROUSEL_POLE), snow if winter else WOOD)
	disc(result, Vector3(CAROUSEL.x, CAROUSEL.y, CAROUSEL_POLE + 3), 26.0, 4, snow if winter else BLUE)
	box(result, Vector3(CAROUSEL.x, CAROUSEL.y, CAROUSEL_POLE + 7), Vector3(8, 8, 6), snow if winter else Color("e6d8af"))
	return result

static func draw_box(canvas, at: Vector3, size: Vector3, color: Color) -> void:
	var x := size.x * 0.5
	var y := size.y * 0.5
	var h := size.z * 0.5
	var a := project(at + Vector3(-x, -y, h))
	var b := project(at + Vector3(x, -y, h))
	var c := project(at + Vector3(x, y, h))
	var d := project(at + Vector3(-x, y, h))
	canvas.draw_colored_polygon(PackedVector2Array([d, c, project(at + Vector3(x, y, -h)), project(at + Vector3(-x, y, -h))]), color.darkened(0.16))
	canvas.draw_colored_polygon(PackedVector2Array([a, b, c, d]), color)


## A round part: the platform of the carousel.
static func draw_disc(canvas, at: Vector3, radius: float, color: Color) -> void:
	var center := project(at)
	var points := PackedVector2Array()
	for i in 18: points.append(center + Vector2.from_angle(i * TAU / 18) * radius)
	canvas.draw_colored_polygon(points, color.darkened(0.16))
	var top := PackedVector2Array()
	for i in 18: top.append(project(at + Vector3(0, 0, 2)) + Vector2.from_angle(i * TAU / 18) * radius)
	canvas.draw_colored_polygon(top, color)


## The seat of the carousel, drawn where it stands now.
static func draw_carousel(canvas, angle: float) -> void:
	var seat := carousel_seat(angle)
	draw_box(canvas, seat - Vector3(0, 0, 6), CAROUSEL_SEAT, CAROUSEL_SEAT_COLOR)

static func draw(canvas, season: String, angle: float, carousel := 0.0, christmas := false, lit := false) -> void:
	if canvas is BatchCanvas:
		var key := [season, christmas, lit]
		var prefix: Array = _static_prefixes.get(key, [])
		if prefix.is_empty():
			if _static_prefixes.size() >= STATIC_PREFIX_LIMIT: _static_prefixes.clear()
			# The prefix uses only recorded calls (polygons, lines, circles):
			# a forwarded call would paint once here and then be missing from
			# the replay, so keep it that way (tests draw into a null target).
			var recorder := BatchCanvas.new(canvas.target)
			draw_static_prefix(recorder, season, christmas, lit)
			prefix = recorder.recorded()
			_static_prefixes[key] = prefix
		canvas.append_recorded(prefix)
	else:
		draw_static_prefix(canvas, season, christmas, lit)
	var seat := swing(angle)
	for x in SWING_ROPES: canvas.draw_line(project(SWING_PIVOT + Vector3(x, 0, 0)), project(seat + Vector3(x, 0, 0)), Color("e6d8af"), 2, true)
	draw_box(canvas, seat, SWING_SEAT, Color("bd7053"))
	draw_carousel(canvas, carousel)


## Everything fixed for one visual state: ground, trees and the fixed toys in
## their sorted order. The swing seat and carousel seat are drawn by `draw`.
static func draw_static_prefix(canvas, season: String, christmas := false, lit := false) -> void:
	var all_parts := parts(season)
	var shapes := all_parts.duplicate()
	shapes.sort_custom(func(a, b): return a.get("at", a.get("a", Vector3.ZERO)).y < b.get("at", b.get("a", Vector3.ZERO)).y)
	# Ground before upright toys.
	for part in all_parts.slice(0, 3): draw_box(canvas, part.at, part.size, part.color)
	for i in TREE_SITES.size():
		var p: Vector2 = TREE_SITES[i]
		if christmas:
			# At Christmas the two yard trees are decorated spruces.
			ChristmasArt.spruce(canvas, p + Vector2(0, 8), 58.0, 40 + i, lit)
			continue
		LandscapeArt.draw_tree(canvas, p, 0.3, FOLIAGE[season], season)
		if season == "winter": canvas.draw_circle(p + Vector2(0, -26), 10, Color("edf1e8"))
	for part in shapes:
		if part.get("at", Vector3(0, 0, 100)).z <= 2: continue
		if part.get("slide", false):
			var a := project(part.a)
			var b := project(part.b)
			var half: float = part.width * 0.5
			canvas.draw_colored_polygon(PackedVector2Array([a + Vector2(-half, 0), a + Vector2(half, 0), b + Vector2(half, 0), b + Vector2(-half, 0)]), part.color)
			for side in [-1, 1]: canvas.draw_line(a + Vector2(side * half, 0), b + Vector2(side * half, 0), BLUE.lightened(0.2), 3, true)
		elif part.get("roof", false):
			var a: Vector3 = part.at
			var s: Vector3 = part.size
			var tip := project(a + Vector3(0, 0, s.z))
			var corners := [project(a + Vector3(-s.x / 2, -s.y / 2, 0)), project(a + Vector3(s.x / 2, -s.y / 2, 0)), project(a + Vector3(s.x / 2, s.y / 2, 0)), project(a + Vector3(-s.x / 2, s.y / 2, 0))]
			for i in 4: canvas.draw_colored_polygon(PackedVector2Array([corners[i], corners[(i + 1) % 4], tip]), part.color.darkened(0.08 * i))
		elif part.get("disc", false):
			draw_disc(canvas, part.at, part.size.x * 0.5, part.color)
		else: draw_box(canvas, part.at, part.size, part.color)

static func draw_icon(canvas) -> void:
	draw_box(canvas, Vector3(0, 3, 25), Vector3(36, 32, 5), WOOD)
	for x in [-16, 16]: draw_box(canvas, Vector3(x, 3, 33), Vector3(4, 5, 62), WOOD)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-24, -35), Vector2(24, -35), Vector2(0, -52)]), BLUE)
	canvas.draw_polyline(PackedVector2Array([Vector2(0, -11), Vector2(11, 11), Vector2(14, 27), Vector2(30, 31)]), BLUE, 15, true)
