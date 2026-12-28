extends RefCounted
## Mud, foam and bubbles of the road vehicles, shared by the 2D map and the 3D views: one
## small picture (a clump of foam, a soap bubble and a star; origin in assets/textures/README.md) and where things sit on a vehicle. Nothing here is random at run time.
const RoadKind := preload("res://scripts/road_kind.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const SHEET := preload("res://assets/textures/wash.png")
const CLUMP := Rect2(0, 0, 128, 128)
const BUBBLE := Rect2(128, 0, 64, 64)
const STAR := Rect2(192, 0, 64, 64)
const TINTS := [Color("bfe9ff"), Color("ffd3ec"), Color("d6ffe0"), Color("e4dcff")]
## Mud, and the grey slush it is in winter.
const MUD := Color("7d5a38")
const SLUSH := Color("a3a7a6")
## Foam is not lit in 3D; it dims with the day, still the lightest thing around.
const LIGHT := {"day": Color.WHITE, "evening": Color(0.82, 0.83, 0.88), "night": Color(0.55, 0.60, 0.72)}
## Seconds a bubble rises.
const RISE_SECONDS := 2.6
## The vehicle on the map: the body without its edge, front at +X.
const BODY := {"car": Rect2(-14, -8, 28, 15), "bus": Rect2(-27, -11, 54, 23), RoadKind.TRUCK: Rect2(-27, -11, 54, 22)}

static var _mud: Dictionary = {}
static var _shares := PackedFloat32Array()


## The same share between 0 and 1 for the same number, spread evenly.
static func spread(i: int, salt := 0) -> float:
	if _shares.is_empty():
		var random := RandomNumberGenerator.new()
		random.seed = 11
		for n in 1021: _shares.append(random.randf())
	return _shares[(i * 13 + salt * 97) % _shares.size()]


static func tone(winter: bool) -> Color:
	return SLUSH if winter else MUD


## Mud on the map, over the painted vehicle: along the lower side and the wheels first,
## then up the ends, a few splashes on the bonnet last. Opaque, because it lies over the
## premultiplied picture of the atlas; triangles made once for each look.
static func draw_mud(canvas: CanvasItem, kind: String, step: int, winter: bool) -> void:
	var key := [kind, step, winter]
	if not _mud.has(key):
		var made := BatchCanvas.new(canvas)
		_paint_mud(made, BODY.get(kind, BODY.car), step / 10.0, tone(winter))
		_mud[key] = made.recorded()
	var batch := BatchCanvas.new(canvas)
	batch.append_recorded(_mud[key])
	batch.finish()


static func _paint_mud(batch: BatchCanvas, body: Rect2, amount: float, color: Color) -> void:
	var long := body.size.x > 40.0
	var size := 1.25 if long else 1.0
	var count := 34 if long else 24
	for i in count:
		# Each splash has its own moment to come, and grows a little after that.
		var share := clampf(amount * 1.35 - spread(i, 1) * 0.95, 0.0, 0.4) * 2.5
		if share <= 0.0: continue
		var along := (i + spread(i, 2)) / count
		var at := Vector2(body.position.x + body.size.x * along, 0.0)
		var place := i % 6
		if place < 3: at.y = body.end.y - spread(i, 3) * 2.4  # The side the child sees.
		elif place == 3: at.y = body.position.y + spread(i, 3) * 1.6
		elif place == 4: at = Vector2(body.position.x + spread(i, 4) * 3.0, body.position.y + body.size.y * spread(i, 3))
		else: at.y = body.end.y - 3.0 - spread(i, 3) * 3.0
		batch.draw_circle(at, (0.8 + spread(i, 5) * 1.7) * size * sqrt(share), color.darkened(0.14 * spread(i, 6)))
	for x in ([-19.0, 19.0] if long else [-10.0, 10.0]):
		for side in 3: batch.draw_circle(Vector2(x + (side - 1) * 2.6 * size, body.end.y - 0.4), (1.0 + 1.3 * amount) * size, color)


## Foam, bubbles and the glint of one vehicle on the map, around the origin in the
## directions of the map; `turn` is the heading of the vehicle.
static func draw_foam(canvas: CanvasItem, kind: String, turn: float, foam: float, shine: float, clock: float) -> void:
	var body: Rect2 = BODY.get(kind, BODY.car)
	var long := body.size.x > 40.0
	if foam > 0.0:
		var count := 40 if long else 26
		for i in count:
			var there := smoothstep(spread(i, 1) * 0.6, spread(i, 1) * 0.6 + 0.4, foam)
			if there <= 0.0: continue
			var at := Vector2(body.position.x + body.size.x * spread(i, 2), body.position.y + body.size.y * spread(i, 3)).rotated(turn)
			_stamp(canvas, CLUMP, at, lerpf(4.5, 7.5, spread(i, 4)) * there * (1.0 + 0.07 * sin(clock * 2.4 + i * 1.7)), Color.WHITE)
		for i in (12 if long else 8):
			var age := fposmod(clock / RISE_SECONDS + spread(i, 5), 1.0)
			var from := Vector2(body.size.x * (spread(i, 6) - 0.5), 0).rotated(turn)
			var at := from + Vector2(sin(clock * 1.6 + i) * 2.0, -4.0 - age * 24.0)
			_stamp(canvas, BUBBLE, at, lerpf(2.0, 4.2, spread(i, 7)) * foam * sin(PI * minf(1.0, age * 1.15 + 0.08)), TINTS[i % 4])
	if shine > 0.0:
		for i in 4:
			var glint := star_size(i, shine)
			if glint > 0.0: _stamp(canvas, STAR, Vector2(body.size.x * (0.22 * i - 0.33), body.size.y * (0.25 - 0.5 * (i % 2))).rotated(turn), 8.0 * glint, Color.WHITE)


## The stars of the glint light up one after the other.
static func star_size(i: int, shine: float) -> float:
	return sin(PI * clampf((1.0 - shine - i * 0.13) / 0.45, 0.0, 1.0))


static func _stamp(canvas: CanvasItem, cell: Rect2, at: Vector2, radius: float, color: Color) -> void:
	canvas.draw_texture_rect_region(SHEET, Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), cell, color)
