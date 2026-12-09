extends Node2D
## Ručně umístěná stanice. Místní osa x vede podél připojených kolejí.

const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const ChristmasArt := preload("res://scripts/christmas_art.gd")
const Flags := preload("res://scripts/station_flags.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const CARGO_SPOTS := [Vector2(-106, -66), Vector2(-125, -44), Vector2(-87, -44)]
const BOUNDS := Rect2(-150, -164, 300, 142)
const DOCK_RADIUS := 55.0
const BUILDING_CENTER := Vector2(0, -110)
const PLATFORM := Rect2(-145, -84, 290, 60)
const SMALL_PLATFORM := Rect2(-98, -74, 196, 50)

var attached_track: Node2D
var dock_offset := 0.0
var winter := false:
	set(value):
		winter = value
		queue_redraw()
var small := false:
	set(value):
		small = value
		queue_redraw()
var automatic_departure := false:
	set(value):
		automatic_departure = value
		queue_redraw()
## Vánoční mód: a warm string under the roof and a decorated spruce; `evening` lights them.
var christmas := false
var evening := false
## Little helpers: people and animals standing on the platform board an empty wagon of
## the waiting train, and passengers get off. Needs the automatic departure.
## Colour of the pennant on the roof (an index into the flag colours); -1 until the
## world gives the station one. The trip wishes of the figures name a station by it.
var flag := -1:
	set(value):
		flag = value
		queue_redraw()
var helpers := false:
	set(value):
		helpers = value
		queue_redraw()


func snap_to(track: Node2D, offset: float, flip: bool) -> void:
	attached_track = track
	dock_offset = offset
	var curve: Curve2D = track.curve
	global_transform = track.global_transform * curve.sample_baked_with_rotation(offset)
	if flip:
		rotation += PI
	z_index = 1


func stop_offset_for(train: Node2D) -> float:
	if not is_instance_valid(attached_track) or train.track != attached_track:
		return -1.0
	var curve: Curve2D = train.track.curve
	var local_dock: Vector2 = train.to_local(global_position)
	var closest := clampf(dock_offset, 0.0, curve.get_baked_length())
	if curve.sample_baked(closest).distance_to(local_dock) > DOCK_RADIUS:
		return -1.0
	var head: float = closest + train.car_span() * 0.5 * train.facing
	if train.track.closed:
		return fposmod(head, train.track.length())
	return clampf(head, train._min_head, train._max_head)


## The small badge by the clock that switches the helpers on and off; it is there
## only while the station sends trains off by itself.
func helper_badge() -> Vector2:
	return Vector2(78, -110) if small else Vector2(110, -112)


func helper_hit(world_pos: Vector2) -> bool:
	return automatic_departure and to_local(world_pos).distance_to(helper_badge()) < 26.0


## Where an alighting passenger can stand on the platform.
func helper_spots() -> Array:
	return [Vector2(64, -52), Vector2(30, -52)] if small else [Vector2(88, -52), Vector2(122, -52), Vector2(54, -52), Vector2(20, -52), Vector2(88, -72), Vector2(122, -72)]


func hit_test(world_pos: Vector2) -> bool:
	return bounds_rect().has_point(to_local(world_pos))


func platform_hit_test(world_pos: Vector2) -> bool:
	return platform_rect().has_point(to_local(world_pos))


func bounds_rect() -> Rect2:
	return Rect2(-104, -146, 208, 124) if small else BOUNDS


func platform_rect() -> Rect2:
	return SMALL_PLATFORM if small else PLATFORM


func building_center() -> Vector2:
	return Vector2(0, -101) if small else BUILDING_CENTER


func cargo_spots() -> Array:
	return [Vector2(-76, -52), Vector2(-36, -52)] if small else CARGO_SPOTS


func passenger_spots() -> Array:
	return [Vector2(64, -52)] if small else [Vector2(88, -52), Vector2(122, -52)]


func cargo_z_index(local_pos: Vector2) -> int:
	# Horní bedýnka překrývá spodní i po přenesení, Zpět nebo načtení.
	return 7 if not small and local_pos == CARGO_SPOTS[0] else 6


func top_parcel_for(item: Node2D) -> Node2D:
	if small or not item.character_kind.is_empty(): return item
	var spot: Vector2 = item.saved_position()
	if not CARGO_SPOTS.has(spot): return item
	var top := item
	for child in get_children():
		if not "character_kind" in child or not child.character_kind.is_empty(): continue
		if not child.is_visible_in_tree(): continue
		var other: Vector2 = child.saved_position()
		if CARGO_SPOTS.has(other) and other.y < top.saved_position().y:
			top = child
	return top


## Switches the Christmas picture on or off; `night` lights its lamps.
func set_christmas(on: bool, night: bool) -> void:
	if on == christmas and night == evening: return
	christmas = on
	evening = night
	queue_redraw()


func _draw() -> void:
	Probe.d_begin("draw:station.gd")
	# One draw call for the whole station picture.
	var canvas := BatchCanvas.new(self)
	draw_picture(canvas, small, automatic_departure, winter, helpers, flag, christmas, evening)
	canvas.finish()
	Probe.d_end()


static func draw_picture(canvas, small := false, automatic := false, winter := false, helpers := false, flag := -1, christmas := false, lit := false) -> void:
	if small:
		_box_on(canvas, Rect2(-98, -74, 196, 50), Color("d6c6a6"), 9)
		for x in range(-80, 90, 28): canvas.draw_line(Vector2(x, -69), Vector2(x, -30), Color("c5b393"), 1.5, true)
		canvas.draw_line(Vector2(-86, -29), Vector2(86, -29), Color("f6e6a9"), 4, true)
		for x in [-76, -36, 64]: canvas.draw_circle(Vector2(x, -52), 19, Color(0.55, 0.43, 0.27, 0.12))
		_box_on(canvas, Rect2(-43, -133, 90, 58), Color(0, 0, 0, 0.14), 8)
		_box_on(canvas, Rect2(-45, -138, 90, 54), Color("f0dab2"), 7)
		_box_on(canvas, Rect2(-52, -142, 104, 37), Color("c96948"), 7)
		canvas.draw_line(Vector2(-45, -123), Vector2(45, -123), Color("ad523c"), 2.5, true)
		if winter: _box_on(canvas, Rect2(-51, -143, 102, 29), Color("f0f3eb"), 7)
		_box_on(canvas, Rect2(24, -143, 12, 17), Color("85644f"), 3)
		if winter:
			_box_on(canvas, Rect2(23, -145, 14, 5), Color("e0e8e1"), 2)
			canvas.draw_line(Vector2(-88, -71), Vector2(-55, -71), Color("e0e8e1"), 5, true)
			canvas.draw_line(Vector2(55, -71), Vector2(88, -71), Color("e0e8e1"), 5, true)
		if christmas:
			ChristmasArt.garland(canvas, Vector2(-44, -104), Vector2(44, -104), 2.0, 6, lit)
			ChristmasArt.spruce(canvas, Vector2(76, -76), 46.0, 12, lit)
		for x in [-28, 16]: _box_on(canvas, Rect2(x, -101, 13, 12), Color("75b2bc"), 3)
		Flags.draw_pennant(canvas, Vector2(-44, -140), flag, 30.0)
		canvas.draw_circle(Vector2(0, -100), 10, Color("fff3d4"))
		canvas.draw_line(Vector2(0, -100), Vector2(0, -107), Color("66594b"), 1.7, true)
		canvas.draw_line(Vector2(0, -100), Vector2(5, -98), Color("66594b"), 1.7, true)
		if automatic:
			_draw_timer(canvas, Vector2(0, -171))
			_draw_helper_badge(canvas, Vector2(78, -110), helpers)
		return
	# Náklad na levé straně, cestující na pravé.
	_box_on(canvas, Rect2(-148, -80, 296, 62), Color(0, 0, 0, 0.12), 12)
	_box_on(canvas, Rect2(-145, -84, 290, 60), Color("d6c6a6"), 10)
	for x in range(-125, 140, 32):
		canvas.draw_line(Vector2(x, -79), Vector2(x, -33), Color("c5b393"), 1.5, true)
	canvas.draw_line(Vector2(-132, -30), Vector2(132, -30), Color("f6e6a9"), 4.0, true)
	for spot in [CARGO_SPOTS[1], CARGO_SPOTS[2], Vector2(88, -52), Vector2(122, -52)]:
		canvas.draw_circle(spot, 20.0, Color(0.55, 0.43, 0.27, 0.12))
	# Malá budova se střechou, komínem a hodinami, bez textového návodu.
	_box_on(canvas, Rect2(-66, -151, 138, 72), Color(0, 0, 0, 0.14), 10)
	_box_on(canvas, Rect2(-68, -156, 136, 64), Color("f0dab2"), 8)
	_box_on(canvas, Rect2(-76, -161, 152, 48), Color("c96948"), 8)
	canvas.draw_line(Vector2(-68, -137), Vector2(68, -137), Color("ad523c"), 3.0, true)
	if winter: _box_on(canvas, Rect2(-75, -162, 150, 38), Color("f0f3eb"), 8)
	if christmas:
		ChristmasArt.garland(canvas, Vector2(-70, -113), Vector2(-17, -113), 2.5, 6, lit)
		ChristmasArt.garland(canvas, Vector2(17, -113), Vector2(70, -113), 2.5, 6, lit)
		ChristmasArt.spruce(canvas, Vector2(-120, -86), 58.0, 21, lit)
	_box_on(canvas, Rect2(43, -161, 16, 20), Color("85644f"), 3)
	if winter:
		_box_on(canvas, Rect2(42, -164, 18, 6), Color("e0e8e1"), 2)
		canvas.draw_line(Vector2(-133, -81), Vector2(-81, -81), Color("e0e8e1"), 6, true)
		canvas.draw_line(Vector2(81, -81), Vector2(133, -81), Color("e0e8e1"), 6, true)
	Flags.draw_pennant(canvas, Vector2(-68, -158), flag, 34.0)
	_box_on(canvas, Rect2(-45, -111, 24, 15), Color("75b2bc"), 3)
	_box_on(canvas, Rect2(21, -111, 24, 15), Color("75b2bc"), 3)
	canvas.draw_circle(Vector2(0, -110), 13.0, Color("fff3d4"))
	canvas.draw_line(Vector2(0, -110), Vector2(0, -119), Color("66594b"), 2.0, true)
	canvas.draw_line(Vector2(0, -110), Vector2(6, -107), Color("66594b"), 2.0, true)
	if automatic:
		_draw_timer(canvas, Vector2(0, -191))
		_draw_helper_badge(canvas, Vector2(110, -112), helpers)


## A waving little figure on a plate: bright while the helpers work, dim while they rest.
static func _draw_helper_badge(canvas, center: Vector2, on: bool) -> void:
	var ink := Color("528b80") if on else Color(0.32, 0.55, 0.5, 0.5)
	canvas.draw_circle(center + Vector2(0, 2), 19.0, Color(0, 0, 0, 0.1))
	canvas.draw_circle(center, 18.0, Color("fff3d4") if on else Color(1.0, 0.95, 0.83, 0.7))
	canvas.draw_circle(center + Vector2(0, -7), 4.5, ink)
	canvas.draw_line(center + Vector2(0, -2), center + Vector2(0, 8), ink, 4.0, true)
	canvas.draw_line(center + Vector2(0, 8), center + Vector2(-4, 14), ink, 3.0, true)
	canvas.draw_line(center + Vector2(0, 8), center + Vector2(4, 14), ink, 3.0, true)
	canvas.draw_line(center + Vector2(0, 1), center + Vector2(-7, 5), ink, 3.0, true)
	canvas.draw_line(center + Vector2(0, 1), center + Vector2(7, -6), ink, 3.0, true)


static func _draw_timer(canvas, center: Vector2) -> void:
	canvas.draw_circle(center + Vector2(0, 2), 20.0, Color(0, 0, 0, 0.12))
	canvas.draw_circle(center, 19.0, Color("fff3d4"))
	canvas.draw_arc(center, 14.0, 0, TAU, 40, Color("528b80"), 2.5, true)
	canvas.draw_line(center, center + Vector2(0, -9), Color("528b80"), 2.5, true)
	canvas.draw_line(center, center + Vector2(7, 3), Color("528b80"), 2.5, true)
	canvas.draw_line(center + Vector2(-5, -23), center + Vector2(5, -23), Color("528b80"), 4.0, true)
	canvas.draw_line(center + Vector2(0, -23), center + Vector2(0, -18), Color("528b80"), 3.0, true)


static func _box_on(canvas, rect: Rect2, color: Color, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	canvas.draw_style_box(style, rect)
