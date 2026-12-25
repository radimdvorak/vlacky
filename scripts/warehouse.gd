extends "res://scripts/rail_feature.gd"
## Roadside timber warehouse with a raised loading ramp where flatbed trucks
## stop and calmly exchange crates. Local +X runs with the host lane; the road
## lies toward -Y and the shed toward +Y.
const Art := preload("res://scripts/warehouse_art.gd")
const SIDE := 48.0
const RAMP_RECT := Art.RAMP_RECT
const SHED_RECT := Art.SHED_RECT
const BOUNDS := Art.BOUNDS
const BLOCK := BOUNDS
const SLOTS := Art.SLOTS
const RAMP_HEIGHT_3D := Art.RAMP_HEIGHT_3D
const CRATE_SCALE := Art.CRATE_SCALE
var road := -1
var direction := 1


func _init() -> void: kind = "warehouse"


func _ready() -> void:
	super._ready()
	z_index = 0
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
		if node.position.distance_to(at.position) < (40 if node.ports.size() == 2 else 85): return false
	for block in world._traffic.blocks():
		if block.road == road:
			var offset: float = world._traffic.block_offset(dock_offset, block)
			if offset > block.start - 24 and offset < block.end + 24: return false
	if world._streams.footprint_wet(self, BOUNDS): return false
	# Keep clear of railway tracks and stations.
	var rail_clearance := BOUNDS.grow(Track.BED_HALF + 4.0)
	for track in world._tracks:
		for sample in track.curve.get_baked_points():
			if rail_clearance.has_point(to_local(track.to_global(sample))): return false
	for station in world._all_stations():
		if overlaps(station, station.bounds_rect().grow(18.0)): return false
	# Keep clear of every road except the host lane in front.
	var zone := BLOCK.grow(26.0)
	for index in world._roads.paths.size():
		if index == road: continue
		var path: PackedVector2Array = world._roads.paths[index]
		for i in path.size() - 1:
			var steps := maxi(1, ceili(path[i].distance_to(path[i + 1]) / 12))
			for j in steps + 1:
				if zone.has_point(to_local(path[i].lerp(path[i + 1], float(j) / steps))): return false
	for feature in world._features:
		if feature == world._feature_original: continue
		if feature.kind in ["bus_terminal", "playground", "garden"] and feature.overlaps(self, BOUNDS): return false
		if feature.kind == "warehouse" and feature.road == road and feature.direction == direction and feature.position.distance_to(position) < 150: return false
		if feature.kind in ["warehouse", "bus_stop", "parking", "fuel", "depot"] and overlaps(feature, feature.BOUNDS): return false
		if feature.is_house() and feature.HouseArt.bounds(feature.kind).grow(35).has_point(feature.to_local(position)): return false
	return true


func overlaps(node: Node2D, bounds: Rect2) -> bool:
	var other := PackedVector2Array()
	for corner in [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]:
		other.append(to_local(node.to_global(corner)))
	var own := PackedVector2Array([BOUNDS.position, Vector2(BOUNDS.end.x, BOUNDS.position.y), BOUNDS.end, Vector2(BOUNDS.position.x, BOUNDS.end.y)])
	return not Geometry2D.intersect_polygons(own, other).is_empty()


func rebind(_tracks: Array) -> void:
	var anchor := position + Vector2.from_angle(rotation).orthogonal() * SIDE
	var at: Dictionary = world._traffic.nearest(anchor, 6, self)
	road = at.get("road", -1)
	if road >= 0:
		dock_offset = at.offset
		direction = at.direction
	queue_redraw()


func refresh() -> void: queue_redraw()


func platform_hit_test(point: Vector2) -> bool:
	return RAMP_RECT.grow(6.0).has_point(to_local(point))


func crate_spots() -> Array:
	return SLOTS.duplicate()


func nearest_free_slot(global_point: Vector2):
	var taken: Array[Vector2] = []
	for child in get_children():
		if "character_kind" in child and child.character_kind.is_empty() and child.visible:
			var pos: Vector2 = world._helpers.platform_position(child) if world != null and world._helpers != null else child.saved_position()
			taken.append(pos)
	var local := to_local(global_point)
	var best = null
	var best_dist := INF
	for slot in SLOTS:
		if not taken.all(func(other: Vector2) -> bool: return other.distance_to(slot) >= 14.0): continue
		var d: float = local.distance_to(slot)
		if d < best_dist:
			best_dist = d
			best = slot
	return best


func _draw() -> void:
	var canvas := BatchCanvas.new(self)
	var season: String = world._season if world != null else "summer"
	var evening: bool = world != null and world._evening
	var christmas: bool = world != null and world.christmas_active()
	Art.draw_warehouse(canvas, season, road >= 0, evening, christmas)
	canvas.finish()
