extends "res://scripts/rail_feature.gd"
const BuildingAids := preload("res://scripts/building_aids.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const Walkways := preload("res://scripts/walkways.gd")
const MAX_COUNT := 256
const SPACING := 120.0
const FOOT := Rect2(-5, -5, 10, 10)
const BOUNDS := Rect2(-7, -8, 33, 16)
## Lamp origin distance from the centre line of each kind of route.
const ROAD_MARGIN := 40.0
const TRACK_MARGIN := 42.0
const WALKWAY_MARGIN := Walkways.WIDTH * 0.5 + 10.0
const REACH := 70.0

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

## The closest road, track or footpath within `reach`. `offset` is measured along the route
## and `margin` is the lamp's distance from its centre line. With `only` set, just that route
## (its `kind` and `id`) is considered.
static func nearest_route(owner, point: Vector2, reach := REACH, only := {}) -> Dictionary:
	var result := {}
	for index in owner._roads.network.curves.size():
		if _other_route(only, "road", index): continue
		var curve: Curve2D = owner._roads.network.curves[index]
		if curve.point_count < 2: continue
		var at: float = curve.get_closest_offset(point)
		var distance: float = curve.sample_baked(at).distance_to(point)
		if distance < reach:
			reach = distance
			result = {"kind": "road", "id": index, "curve": curve, "offset": at, "margin": ROAD_MARGIN}
	for index in owner._tracks.size():
		if _other_route(only, "track", index): continue
		var track = owner._tracks[index]
		var curve: Curve2D = track.curve
		if track.global_transform != Transform2D.IDENTITY:
			curve = Curve2D.new()
			for p in track.curve.get_baked_points(): curve.add_point(track.to_global(p))
		if curve.point_count < 2: continue
		var at := curve.get_closest_offset(point)
		var distance := curve.sample_baked(at).distance_to(point)
		if distance < reach:
			reach = distance
			result = {"kind": "track", "id": index, "curve": curve, "offset": at, "margin": TRACK_MARGIN}
	var footpath := _nearest_walkway(owner, point, reach, only)
	if not footpath.is_empty(): result = footpath
	return result


static func _other_route(only: Dictionary, kind: String, id: int) -> bool:
	return not only.is_empty() and (only.kind != kind or only.id != id)


static func _nearest_walkway(owner, point: Vector2, reach: float, only: Dictionary) -> Dictionary:
	var walkways = owner._walkways
	var result := {}
	for id in walkways.candidates(point - Vector2.ONE * reach, point + Vector2.ONE * reach):
		var path_id: int = walkways._segment_paths[id]
		if _other_route(only, "walkway", path_id): continue
		var a: Vector2 = walkways._segment_points[id * 2]
		var b: Vector2 = walkways._segment_points[id * 2 + 1]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		var distance := closest.distance_to(point)
		if distance >= reach: continue
		reach = distance
		result = {"kind": "walkway", "id": path_id, "offset": walkways._segment_starts[id] + a.distance_to(closest), "margin": WALKWAY_MARGIN}
	return result


## Transform on the centre line of `route` at `offset` (clamped to its ends): origin on the line, x along it.
static func route_at(owner, route: Dictionary, offset: float) -> Transform2D:
	if route.kind != "walkway": return route.curve.sample_baked_with_rotation(offset)
	var walkways = owner._walkways
	var ids: PackedInt32Array = walkways._path_segments[route.id]
	if ids.is_empty(): return Transform2D.IDENTITY
	# The first segment that ends at or after `offset`; segment ends rise along the path.
	var low := 0
	var high := ids.size() - 1
	while low < high:
		var middle := (low + high) >> 1
		var id: int = ids[middle]
		if offset <= walkways._segment_starts[id] + walkways._segment_spans[id]: high = middle
		else: low = middle + 1
	var picked: int = ids[low]
	var a: Vector2 = walkways._segment_points[picked * 2]
	var b: Vector2 = walkways._segment_points[picked * 2 + 1]
	var t := clampf((offset - walkways._segment_starts[picked]) / maxf(walkways._segment_spans[picked], 0.001), 0.0, 1.0)
	return Transform2D((b - a).angle(), a.lerp(b, t))


static func route_length(owner, route: Dictionary) -> float:
	if route.kind == "walkway": return owner._walkways.path_length(route.id)
	return route.curve.get_baked_length()


## Offset along `route` of the point nearest to `point`.
static func route_closest(owner, route: Dictionary, point: Vector2) -> float:
	if route.kind != "walkway": return route.curve.get_closest_offset(point)
	var walkways = owner._walkways
	var best := 0.0
	var best_distance := INF
	for id in walkways._path_segments[route.id]:
		var a: Vector2 = walkways._segment_points[id * 2]
		var b: Vector2 = walkways._segment_points[id * 2 + 1]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		var distance := closest.distance_squared_to(point)
		if distance < best_distance:
			best_distance = distance
			best = walkways._segment_starts[id] + a.distance_to(closest)
	return best


## Half the visible width of a route: where the lamp's marker touches its edge.
static func surface_half(kind: String) -> float:
	if kind == "walkway": return Walkways.WIDTH * 0.5
	if kind == "track": return Track.BED_HALF
	return RoadArt.WIDTH * 0.5


## The route for a lamp at `point`. With the magnet a free route needs ACQUIRE_REACH, while the route
## kept by `lock` holds on to RELEASE_REACH for as long as the finger stays on its side. Adds the origin,
## normal, tangent, `side` and `locked` to the route.
static func snap_route(owner, point: Vector2, magnet := false, lock := {}) -> Dictionary:
	var route := {}
	if magnet and not lock.is_empty():
		route = nearest_route(owner, point, BuildingAids.RELEASE_REACH, lock)
		if not route.is_empty() and _side_of(owner, route, point) * float(lock.side) < -BuildingAids.SIDE_HYSTERESIS:
			route = {}
	var held := not route.is_empty()
	if not held:
		route = nearest_route(owner, point, BuildingAids.ACQUIRE_REACH if magnet else REACH)
	if route.is_empty(): return route
	var at := route_at(owner, route, route.offset)
	var normal := Vector2(-at.x.y, at.x.x)
	var signed_dist := normal.dot(point - at.origin)
	route.locked = held
	route.side = float(lock.side) if held else (-1.0 if signed_dist < -2.0 else 1.0)
	route.origin = at.origin
	route.normal = normal
	route.tangent = at.x
	return route


## Signed distance of `point` from the centre line of `route`; its sign tells the side.
static func _side_of(owner, route: Dictionary, point: Vector2) -> float:
	var at := route_at(owner, route, route.offset)
	return Vector2(-at.x.y, at.x.x).dot(point - at.origin)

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

## Lamp state after the last `place_near` with the magnet: the lock to keep, and the marker to show.
var aid_lock: Dictionary = {}
var aid_marker: Dictionary = {}

## Places the lamp in a socket, beside a road, track or footpath, or where it was pointed.
## With the magnet the snap keeps the lock side and fills `aid_lock` and `aid_marker`.
## A free spot goes to the world grid node with the grid on (`grid` is a bool, or the grid mode 0/1/2: the lamp's turn then
## snaps to quarter or eighth turns); a socket always wins.
func place_near(point: Vector2, magnet := false, lock := {}, grid = false) -> bool:
	position = point
	host = null
	socket = -1
	aid_lock = {}
	aid_marker = {}
	# Next to a playground a lamp stands in its socket instead, and moves with it.
	var hit := socket_near(world, point, [self, world._feature_original])
	if not hit.is_empty():
		position = hit.position
		rotation = hit.rotation
		if not hit.free: return false
		host = hit.host
		socket = hit.socket
		return can_place()
	var route := snap_route(world, point, magnet, lock)
	if not route.is_empty():
		var outward: Vector2 = route.normal * route.side
		position = route.origin + outward * route.margin
		rotation = (-outward).angle()
		if magnet:
			aid_lock = {"kind": route.kind, "id": route.id, "side": route.side}
			aid_marker = marker_for(route.kind, route.origin, route.tangent, outward, position)
	elif int(grid) > 0:
		position = world._grid_point(point)
		rotation = BuildingAids.snap_rotation(rotation, grid)
	return can_place()

## The soft snap marker at the edge of a route, pointing towards a lamp standing at `door`.
static func marker_for(kind: String, origin: Vector2, tangent: Vector2, outward: Vector2, door: Vector2) -> Dictionary:
	return {"anchor": origin, "edge": origin + outward * surface_half(kind), "door": door, "tangent": tangent, "outward": outward, "kind": kind}

func can_place() -> bool:
	if world._feature_original == null and self not in world._features and world._features.filter(func(f): return f.kind == "lamp").size() >= MAX_COUNT: return false
	# A lamp in a playground socket keeps its place even beside a footpath leading to the yard.
	if world._streams.near_water(position, 7) or world._roads.footprint_blocked(self, FOOT): return false
	if host == null and world._walkways.footprint_blocked(self, FOOT): return false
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
		elif other.kind in FeatureKinds.ROAD_BUILDINGS:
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
	Probe.d_begin("draw:lamp.gd")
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
	Probe.d_end()
