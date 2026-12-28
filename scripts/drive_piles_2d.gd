extends Node2D
## The piles of Free Drive on the 2D map, above the terrain and the tyre tracks and below
## everything built. Every pile is one canvas item painted as one list of triangles, and
## only while it changes: grows, flies or fades by a visible step.
const Piles := preload("res://scripts/drive_piles.gd")
const Art := preload("res://scripts/drive_pile_art.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const STAGES := 24
const EDGE := 22

var piles: Piles
## Paintings so far (the checks read it).
var paints := 0
var _items: Array[Node2D] = []
var _shown := PackedInt32Array()  # The change and the step each item was painted at.
var _clock := -1.0
var _revision := 0


## One frame of the visible map; without a change a comparison or two.
func sync() -> void:
	if piles.revision == _revision and (piles.is_empty() or piles.clock == _clock): return
	_revision = piles.revision
	_clock = piles.clock
	if _items.is_empty():
		_shown.resize(Piles.MOST)
		for i in Piles.MOST:
			var item := Node2D.new()
			item.draw.connect(_paint.bind(item, i))
			add_child(item)
			_items.append(item)
	for i in Piles.MOST:
		var pile := piles.piles[i]
		_items[i].visible = pile.state != Piles.NONE
		if not _items[i].visible: continue
		var flying := pile.state == Piles.BURST and piles.age(pile) <= Art.flight(piles.season, pile.force) + 0.2
		var now := -1 if flying else pile.serial * (STAGES + 1) + ceili(piles.share(pile) * STAGES)
		if now != -1 and now == _shown[i]: continue
		_shown[i] = now
		_items[i].position = pile.at
		_items[i].queue_redraw()


func _paint(item: Node2D, index: int) -> void:
	var pile := piles.piles[index]
	if pile.state == Piles.NONE or not Art.LOOKS.has(piles.season): return
	paints += 1
	var look: Dictionary = Art.LOOKS[piles.season]
	var batch := BatchCanvas.new(item)
	var share := piles.share(pile)
	var burst := pile.state == Piles.BURST
	var whole := Art.heap(piles.age(pile), pile.force) if burst else share
	if whole > 0.02:
		var size := pile.radius * whole
		batch.draw_colored_polygon(_blob(pile, size * 1.12, Vector2(1.5, 3.0)), Color(0.16, 0.20, 0.30, 0.16))
		batch.draw_colored_polygon(_blob(pile, size, Vector2.ZERO), look.foot)
		batch.draw_colored_polygon(_blob(pile, size * 0.84, Vector2(-0.8, -1.8)), look.foot.lerp(look.body, 0.6))
		batch.draw_colored_polygon(_blob(pile, size * 0.56, Vector2(-1.4, -3.4)), look.body)
	var table := Art.pieces(piles.season)
	for i in table.size():
		var piece := table[i]
		var at := Vector2.ZERO
		var size: float = piece.size
		var angle := piece.yaw
		if burst:
			var done := Art.progress(piece, piles.season, pile.force, piles.age(pile))
			var place := Art.place(piece, piles.season, pile, done)
			at = Vector2(place.x, place.z - place.y * 0.35)
			size *= Art.kept(i, share) * (1.0 + place.y / 110.0)
			angle += piece.spin * (1.0 - done)
		else:
			if not Art.on_top(piece, piles.season): continue
			at = Vector2.from_angle(piece.angle + pile.turn) * piece.reach * pile.radius * 0.94 * share
			at.y -= Art.slope(piece.reach) * 4.0
			size *= share
		if size < 0.2: continue
		var color: Color = look.colors[piece.color]
		if piles.season == "winter":
			batch.draw_circle(at + Vector2(0.3, 0.7), size * 0.85, look.foot)
			batch.draw_circle(at, size * 0.78, color)
			continue
		var along := Vector2.from_angle(angle) * size
		var across := along.orthogonal() * (0.55 if piles.season == "autumn" else 0.15)
		batch.draw_colored_polygon(PackedVector2Array([at - along, at + across, at + along, at - across]), color)
	batch.finish()


## The outline of a heap: round, with a few soft lobes.
func _blob(pile: Piles.Pile, size: float, off: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in EDGE:
		var angle := TAU * i / EDGE
		points.append(off + Vector2.from_angle(angle + pile.turn) * size * Art.lobes(angle))
	return points
