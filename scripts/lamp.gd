extends "res://scripts/rail_feature.gd"
const MAX_COUNT := 256
const SPACING := 120.0
const FOOT := Rect2(-5, -5, 10, 10)
const BOUNDS := Rect2(-7, -8, 33, 16)

func _init() -> void:
	kind = "lamp"
	creates_water = false
func _ready() -> void:
	super._ready()
	z_index = 6
	set_process(false)

func can_rotate() -> bool: return true
func art_bounds() -> Rect2: return BOUNDS
func placement_footprint() -> Rect2: return FOOT
func house_hit(point: Vector2) -> bool:
	# The map glyph is small; its invisible touch target stays comfortable.
	var margin: float = maxf(8, world._screen_radius(14)) if world != null else 14.0
	return BOUNDS.grow(margin).has_point(to_local(point))
func rebind(_tracks: Array) -> void: pass

static func nearest_route(owner, point: Vector2, reach := 70.0) -> Dictionary:
	var result := {}
	for curve in owner._roads.network.curves:
		if curve.point_count < 2: continue
		var at: float = curve.get_closest_offset(point)
		var distance: float = curve.sample_baked(at).distance_to(point)
		if distance < reach:
			reach = distance
			result = {"curve": curve, "offset": at, "margin": 40.0}
	for track in owner._tracks:
		var curve: Curve2D = track.curve
		if track.global_transform != Transform2D.IDENTITY:
			curve = Curve2D.new()
			for p in track.curve.get_baked_points(): curve.add_point(track.to_global(p))
		if curve.point_count < 2: continue
		var at := curve.get_closest_offset(point)
		var distance := curve.sample_baked(at).distance_to(point)
		if distance < reach:
			reach = distance
			result = {"curve": curve, "offset": at, "margin": 42.0}
	return result

## A free socket of a playground near the point (or an occupied one, `free` false).
static func socket_near(owner, point: Vector2, ignore: Array) -> Dictionary:
	var reach: float = maxf(30.0, owner._screen_radius(26.0))
	var result := {}
	for yard in owner._features:
		if yard.kind != "playground" or not yard.is_visible_in_tree() or yard in ignore: continue
		for i in yard.Art.LAMP_SOCKETS.size():
			var at: Transform2D = yard.socket_transform(i)
			var distance := at.origin.distance_to(point)
			if distance >= reach: continue
			reach = distance
			var taken := false
			for other in owner._features:
				if other.kind == "lamp" and other.host == yard and other.socket == i and other not in ignore: taken = true
			result = {"host": yard, "socket": i, "position": at.origin, "rotation": at.get_rotation(), "free": not taken}
	return result

func place_near(point: Vector2) -> bool:
	position = point
	host = null
	socket = -1
	# Next to a playground a lamp stands in its socket instead, and moves with it.
	var hit := socket_near(world, point, [self, world._feature_original])
	if not hit.is_empty():
		position = hit.position
		rotation = hit.rotation
		if not hit.free: return false
		host = hit.host
		socket = hit.socket
		return can_place()
	var route := nearest_route(world, point)
	if not route.is_empty():
		var at: Transform2D = route.curve.sample_baked_with_rotation(route.offset)
		var normal := Vector2(-at.x.y, at.x.x)
		var side := -1.0 if normal.dot(point - at.origin) < -2.0 else 1.0
		position = at.origin + normal * side * route.margin
		rotation = (-normal * side).angle()
	return can_place()

func can_place() -> bool:
	if world._feature_original == null and self not in world._features and world._features.filter(func(f): return f.kind == "lamp").size() >= MAX_COUNT: return false
	if world._streams.near_water(position, 7) or world._roads.footprint_blocked(self, FOOT): return false
	for track in world._tracks:
		var at: float = track.curve.get_closest_offset(track.to_local(position))
		if track.to_global(track.curve.sample_baked(at)).distance_to(position) < Track.BED_HALF + 9: return false
	for station in world._all_stations():
		if station.bounds_rect().grow(8).has_point(station.to_local(position)): return false
	for other in world._features:
		if other == self or other == world._feature_original or not other.is_visible_in_tree(): continue
		if other.kind == "lamp":
			if other.position.distance_to(position) < 30: return false
		elif other.can_rotate():
			if other != host and other.placement_footprint().grow(8).has_point(other.to_local(position)): return false
		elif other.kind in ["parking", "fuel", "depot", "bus_stop", "bus_terminal"]:
			if other.BLOCK.grow(10).has_point(other.to_local(position)): return false
		elif other.kind == "tunnel" and other._spine_distance(other.to_local(position)) < 85: return false
		elif other.kind == "bridge" and other.bridge_covers(position): return false
		elif other.kind == "crossing" and other.position.distance_to(position) < 55: return false
	return true

func blocks_segment(a: Vector2, b: Vector2, margin: float) -> bool:
	return position.distance_to(Geometry2D.get_closest_point_to_segment(position, a, b)) < margin + 6

static func draw_picture(canvas, winter := false, lit := true, angle := 0.0) -> void:
	var top := Vector2(-7, -50)
	var head := top + Vector2.from_angle(angle) * 25
	canvas.draw_circle(Vector2(2, 3), 9, Color(0, 0, 0, 0.12))
	canvas.draw_circle(Vector2.ZERO, 5, Color("6f7c78"))
	canvas.draw_line(Vector2.ZERO, top, Color("59686b"), 5, true)
	canvas.draw_line(top, head, Color("59686b"), 4, true)
	canvas.draw_circle(head + Vector2(0, 3), 6, Color("ffe6a9") if lit else Color("b9c4bc"))
	canvas.draw_style_box(_shade(Color("63716e")), Rect2(head - Vector2(11, 5), Vector2(23, 7)))
	if winter: canvas.draw_line(head + Vector2(-11, -6), head + Vector2(12, -6), Color("eff2e9"), 4, true)

static func _shade(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(3)
	return box

func _draw() -> void:
	var canvas := BatchCanvas.new(self)
	var winter: bool = world != null and world._season == "winter"
	var lit: bool = world != null and world._evening
	# Overhead map symbol: a small base, short arm and the top of the shade.
	# Its orientation follows the real arm, without a tall projected pole.
	canvas.draw_circle(Vector2(1, 2), 5, Color(0, 0, 0, 0.08))
	canvas.draw_circle(Vector2.ZERO, 3.5, Color("79867d"))
	canvas.draw_line(Vector2.ZERO, Vector2(17, 0), Color("687772"), 2.8, true)
	canvas.draw_style_box(_shade(Color("dfe8df") if winter else Color("72817a")), Rect2(11, -4, 14, 8))
	canvas.draw_line(Vector2(15, 3), Vector2(22, 3), Color("f5d79b") if lit else Color("a5b1a8"), 1.5, true)
	canvas.finish()
