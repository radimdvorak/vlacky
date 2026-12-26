extends "res://scripts/rail_feature.gd"
const Art := preload("res://scripts/bus_art.gd")
const SIDE := 34.0
const BOUNDS := Rect2(-38, -25, 80, 61)
const BLOCK := BOUNDS
const SEATS := [Vector2(-16, 21), Vector2(11, 21)]
var road := -1
var direction := 1


func _init() -> void: kind = "bus_stop"


func _ready() -> void:
	super._ready()
	set_process(false)


func place_near(point: Vector2) -> bool:
	var at: Dictionary = world._traffic.nearest(point, world._screen_radius(120))
	if at.is_empty():
		position = point
		road = -1
		return false
	position = at.position - Vector2.from_angle(at.rotation).orthogonal() * SIDE
	rotation = at.rotation
	road = at.road
	dock_offset = at.offset
	direction = at.direction
	var network = world._roads.network
	for node in network.nodes:
		# Even a two-port seam has a short curved vehicle manoeuvre. Keep the
		# platform beyond it, so a valid stop is never skipped during the turn.
		if node.position.distance_to(at.position) < (40 if node.ports.size() == 2 else 85): return false
	for block in world._traffic.blocks():
		if block.road == road:
			var offset: float = world._traffic.block_offset(dock_offset, block)
			if offset > block.start - 24 and offset < block.end + 24: return false
	if world._streams.footprint_wet(self, BOUNDS): return false
	for feature in world._features:
		if feature == world._feature_original: continue
		if feature.kind in ["bus_terminal", "playground", "warehouse"] and feature.overlaps(self, BOUNDS): return false
		if feature.kind == "bus_stop" and feature.road == road and feature.direction == direction and feature.position.distance_to(position) < 100: return false
		if feature.is_house() and feature.HouseArt.bounds(feature.kind).grow(35).has_point(feature.to_local(position)): return false
	return true


func rebind(_tracks: Array) -> void:
	var anchor := position + Vector2.from_angle(rotation).orthogonal() * SIDE
	var at: Dictionary = world._traffic.nearest(anchor, 6, self)
	road = at.get("road", -1)
	if road >= 0:
		dock_offset = at.offset
		direction = at.direction
	for item in get_children():
		if "character_kind" in item and not item.character_kind.is_empty(): item.rotation = -rotation
	queue_redraw()


func refresh() -> void: queue_redraw()


## Where a passenger getting off the bus can stand on the platform.
func helper_spots() -> Array:
	return [SEATS[0], SEATS[1], Vector2(-18, 3), Vector2(14, 3)]


func platform_hit_test(point: Vector2) -> bool:
	return near_platform(point, 0.0)


func near_platform(point: Vector2, margin: float) -> bool:
	return BOUNDS.grow(margin).has_point(to_local(point))


## The closest place on the platform, in the stop's own frame.
func clamp_to_platform(local: Vector2) -> Vector2:
	return local.clamp(BOUNDS.position + Vector2.ONE, BOUNDS.end - Vector2.ONE)


func _draw() -> void:
	var canvas := BatchCanvas.new(self)
	Art.draw_stop(canvas, world != null and world._season == "winter", road >= 0, flag)
	canvas.finish()
