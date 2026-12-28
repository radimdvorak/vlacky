extends Control
## Who rides along in the driven car: a round picture by the speedometer with a small cloud
## of where it wants to go, because from behind nobody sees into the car. Painted once per
## change: a control repaints itself when it is scaled or turned, so its little moves are
## made by this one and the picture is a child of it.
const State := preload("res://scripts/world_state.gd")
const CharacterArt := preload("res://scripts/character_art.gd")
const WishArt := preload("res://scripts/wish_art.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const RADIUS := 34.0
## Room for the cloud above and left of the picture.
const CLOUD_ROOM := Vector2(19.0, 25.0)
const CLOUD_SCALE := 1.1

var _picture := Node2D.new()
var dark := false:
	set(value):
		dark = value
		_picture.queue_redraw()
var ui_scale := 1.0:
	set(value):
		ui_scale = value
		_picture.queue_redraw()
var shown: State.LiftPassenger
var dress := 0
var christmas := false
## Times the picture was painted (the checks read it).
var paints := 0
var _tween: Tween


func _init() -> void:
	_picture.visibility_layer = 2
	_picture.draw.connect(_paint)
	add_child(_picture)


func show_passenger(passenger: State.LiftPassenger, wears: int, at_christmas: bool) -> void:
	if passenger == shown and wears == dress and at_christmas == christmas: return
	var arrived := passenger != null and (shown == null or shown.id != passenger.id)
	shown = passenger
	dress = wears
	christmas = at_christmas
	visible = shown != null
	if arrived: _play([["scale", Vector2.ONE * 0.6, 0.0], ["scale", Vector2.ONE * 1.06, 0.16], ["scale", Vector2.ONE, 0.12]])
	_picture.queue_redraw()


## "Not here": the passenger shakes its head a little and stays.
func answer() -> void:
	_play([["rotation", 0.14, 0.09], ["rotation", -0.14, 0.14], ["rotation", 0.09, 0.13], ["rotation", 0.0, 0.12]])


func _play(moves: Array) -> void:
	if _tween != null: _tween.kill()
	scale = Vector2.ONE
	rotation = 0.0
	if not is_inside_tree(): return
	_tween = create_tween().set_trans(Tween.TRANS_SINE)
	for move in moves:
		if move[2] <= 0.0: set(move[0], move[1])
		else: _tween.tween_property(self, move[0], move[1], move[2])


func _paint() -> void:
	if shown == null: return
	paints += 1
	var s := ui_scale
	var middle := size * 0.5
	var canvas := BatchCanvas.new(_picture)
	canvas.draw_circle(middle + Vector2(0, 2.5) * s, RADIUS * s, Color(0.1, 0.16, 0.12, 0.22), true, -1.0, true)
	canvas.draw_circle(middle, RADIUS * s, Color("6f8a62") if dark else Color("8fa07c"), true, -1.0, true)
	canvas.draw_circle(middle, (RADIUS - 3.5) * s, Color("e4dcc2") if dark else Color("fff6df"), true, -1.0, true)
	canvas.draw_set_transform(middle + Vector2(0, 2) * s, 0.0, Vector2.ONE * 1.12 * s)
	CharacterArt.draw_character(canvas, shown.kind, shown.color, christmas, shown.look, dress)
	if not shown.goal.is_empty():
		canvas.draw_set_transform(middle + Vector2(-20.0, 5.0) * s, 0.0, Vector2.ONE * CLOUD_SCALE * s)
		WishArt.draw_bubble(canvas, shown.goal, 1.0, false)
	canvas.finish()
