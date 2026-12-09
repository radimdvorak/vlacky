extends "res://scripts/rail_feature.gd"
## A snowman the child builds on the meadow, like a lamp. It stands in winter, melts into a puddle with
## its fallen hat and carrot in spring and autumn, and in summer only the hat and carrot stay on the grass.
const LampRoutes := preload("res://scripts/lamp.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
## The footprint for placement and the drawn art, in the feature's own frame (the feet at the origin).
const FOOT := Rect2(-8, -8, 16, 16)
const BOUNDS := Rect2(-12, -40, 24, 48)
const MAX_COUNT := 128
## Snowmen are not spaced out by a row like lamps; two may not stand closer than this.
const SPACING := 24.0
## Only one look exists so far; the number is saved so that later looks keep the choice.
const VARIANTS := 1
var variant := 0
## The magnet's lock and marker while the snowman is placed beside a road, track or footpath.
var aid_lock: Dictionary = {}
var aid_marker: Dictionary = {}


func _init() -> void:
	kind = "snowman"
	creates_water = false


func _ready() -> void:
	super._ready()
	z_index = 6
	set_process(false)


func can_rotate() -> bool: return true
func art_bounds() -> Rect2: return BOUNDS
func placement_footprint() -> Rect2: return FOOT
func rebind(_tracks: Array) -> void: pass


func house_hit(point: Vector2) -> bool:
	# The drawing is small; the invisible touch target stays comfortable.
	var margin: float = maxf(8, world._screen_radius(14)) if world != null else 14.0
	return BOUNDS.grow(margin).has_point(to_local(point))


## Whether a snowman stands here now: only in winter, whatever the Christmas mode says.
func standing() -> bool:
	return world != null and world._season == "winter"


func has_snowman() -> bool:
	return standing()


## The snowman's feet are the origin of this feature.
func snowman_local() -> Vector2:
	return Vector2.ZERO


func snowman_hit(point: Vector2) -> bool:
	return standing() and house_hit(point)


func blocks_segment(a: Vector2, b: Vector2, margin: float) -> bool:
	return position.distance_to(Geometry2D.get_closest_point_to_segment(position, a, b)) < margin + 6


## Puts the snowman where it was pointed. With the magnet it lies beside the nearest road, track or
## footpath (like a lamp, but one tap at a time); with the grid it snaps to the grid. Returns whether it fits.
func place_near(point: Vector2, magnet := false, lock := {}, grid = false) -> bool:
	position = point
	aid_lock = {}
	aid_marker = {}
	var route: Dictionary = LampRoutes.snap_route(world, point, true, lock) if magnet else {}
	if not route.is_empty():
		var outward: Vector2 = route.normal * route.side
		position = route.origin + outward * route.margin
		rotation = (-outward).angle()
		aid_lock = {"kind": route.kind, "id": route.id, "side": route.side}
		aid_marker = LampRoutes.marker_for(route.kind, route.origin, route.tangent, outward, position)
	elif int(grid) > 0:
		position = world._grid_point(point)
	return can_place()


func can_place() -> bool:
	if world._feature_original == null and self not in world._features and world._features.filter(func(f): return f.kind == "snowman").size() >= MAX_COUNT: return false
	if world._streams.near_water(position, 7) or world._roads.footprint_blocked(self, FOOT): return false
	if world._walkways.footprint_blocked(self, FOOT): return false
	for track in world._tracks:
		var at: float = track.curve.get_closest_offset(track.to_local(position))
		if track.to_global(track.curve.sample_baked(at)).distance_to(position) < Track.BED_HALF + 9: return false
	for station in world._all_stations():
		if station.bounds_rect().grow(8).has_point(station.to_local(position)): return false
	for other in world._features:
		if other == self or other == world._feature_original or not other.is_visible_in_tree(): continue
		if other.kind == "lamp" or other.kind == "snowman":
			if other.position.distance_to(position) < SPACING: return false
		elif other.kind in FeatureKinds.ROAD_BUILDINGS:
			if other.BLOCK.grow(10).has_point(other.to_local(position)): return false
		elif other.kind == "tunnel" and other._spine_distance(other.to_local(position)) < 85: return false
		elif other.kind == "bridge" and other.bridge_covers(position): return false
		elif other.kind == "crossing" and other.position.distance_to(position) < 55: return false
		elif other.is_house() or other.kind in ["rocks", "playground", "garden"]:
			if other.placement_footprint().grow(8).has_point(other.to_local(position)): return false
	return true


## The 2D melt: a puddle with the fallen hat and carrot. Spring and autumn show it.
static func draw_melt(canvas) -> void:
	_oval(canvas, Vector2(1, 1.5), Vector2(15, 5.5), Color(0, 0, 0, 0.08))
	_oval(canvas, Vector2.ZERO, Vector2(14, 5), Color("9dbfcc", 0.85))
	_oval(canvas, Vector2(-4, -1), Vector2(6, 1.8), Color("e4f1f5", 0.7))
	draw_remains(canvas)


## The hat lying on its side with a carrot beside it. Summer leaves only these on the grass.
static func draw_remains(canvas) -> void:
	var hat := Color("2d3440")
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-5, 4), Vector2(-3, -1), Vector2(7, -1), Vector2(9, 4)]), hat)
	_oval(canvas, Vector2(8, 4), Vector2(9, 2.2), hat)
	canvas.draw_line(Vector2(-3, 1), Vector2(7, 1), Color("c94a3e"), 1.6, true)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-10, 10), Vector2(-22, 13), Vector2(-9, 12.5)]), Color("e8833a"))
	canvas.draw_line(Vector2(-22, 13), Vector2(-27, 10), Color("5f8f4e"), 1.6, true)


## The melted leftovers are drawn a little larger than their real size, so a child sees the hat and carrot.
const MELT_SCALE := 1.35


func _draw() -> void:
	Probe.d_begin("draw:snowman.gd")
	var canvas := BatchCanvas.new(self)
	var season: String = world._season if world != null else "summer"
	if season == "winter":
		SnowmanArt.snowman(canvas, Vector2.ZERO, snow_sway, snow_hop)
	else:
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * MELT_SCALE)
		if season == "summer": draw_remains(canvas)
		else: draw_melt(canvas)
	canvas.finish()
	Probe.d_end()


static func _oval(canvas, center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 20: points.append(center + Vector2.from_angle(i * TAU / 20) * radius)
	canvas.draw_colored_polygon(points, color)
