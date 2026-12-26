extends "res://scripts/rail_feature.gd"
const Art := preload("res://scripts/bus_terminal_art.gd")
const BOUNDS := Art.BOUNDS
const BLOCK := BOUNDS
# Upright portraits need clearance from the lane and from one another at any rotation.
const SEATS := [Vector2(258, -28), Vector2(258, 28)]
const LEGACY_SEATS := [Vector2(225, -16), Vector2(225, 11)]
## The platform in the frame of the STOP artwork.
const PLATFORM := Rect2(-38, -25, 80, 61)
var road := -1
var direction := 1


func _init() -> void: kind = "bus_terminal"


func _ready() -> void:
	super._ready()
	z_index = 0
	set_process(false)


func occupied() -> bool:
	for car in world._cars:
		if car.turn.get("terminal", false) and car.turn.road == road and car.turn.direction == -direction: return true
	return false


func place_near(point: Vector2) -> bool:
	var best: float = world._screen_radius(140)
	var found := false
	var network = world._roads.network
	for node in network.nodes:
		if node.ports.size() != 1: continue
		var gap: float = node.position.distance_to(point)
		if gap > best: continue
		var port: Dictionary = node.ports[0]
		var edge: Dictionary = network.edges[port.edge]
		if edge.length < 90: continue
		road = edge.road
		direction = -port.direction
		dock_offset = edge.end if direction > 0 else edge.start
		position = node.position
		rotation = network.curves[road].sample_baked_with_rotation(dock_offset).get_rotation() + (PI if direction < 0 else 0)
		best = gap
		found = true
	if not found:
		position = point
		road = -1
		return false
	if world._feature_original != null and world._feature_original.kind == kind and world._feature_original.occupied(): return false
	if world._streams.footprint_wet(self, BOUNDS): return false
	for track in world._tracks:
		for p in track.curve.get_baked_points():
			if BOUNDS.grow(26).has_point(to_local(track.to_global(p))): return false
	for index in world._roads.paths.size():
		var path: PackedVector2Array = world._roads.paths[index]
		for i in path.size() - 1:
			var steps := maxi(1, ceili(path[i].distance_to(path[i + 1]) / 16))
			for j in steps + 1:
				var p := to_local(path[i].lerp(path[i + 1], float(j) / steps))
				# Only the road it ends on may reach the stand's mouth; any other road is an obstacle.
				if (index != road or p.x > 3) and BOUNDS.grow(28).has_point(p): return false
	for feature in world._features:
		if feature == world._feature_original: continue
		var bounds: Rect2 = feature.art_bounds() if feature.can_rotate() else (feature.BOUNDS if feature.kind in ["parking", "depot", "bus_stop", "bus_terminal", "warehouse", "playground"] else Rect2(-45, -45, 90, 90))
		if overlaps(feature, bounds.grow(18)): return false
	for station in world._all_stations():
		if overlaps(station, station.bounds_rect().grow(18)): return false
	return true


func overlaps(node: Node2D, bounds: Rect2) -> bool:
	var other := PackedVector2Array()
	for corner in [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]: other.append(to_local(node.to_global(corner)))
	var own := PackedVector2Array([BOUNDS.position, Vector2(BOUNDS.end.x, BOUNDS.position.y), BOUNDS.end, Vector2(BOUNDS.position.x, BOUNDS.end.y)])
	return not Geometry2D.intersect_polygons(own, other).is_empty()


func blocks_segment(a: Vector2, b: Vector2, margin: float) -> bool:
	a = to_local(a)
	b = to_local(b)
	var box := BOUNDS.grow(margin)
	if box.has_point(a) or box.has_point(b): return true
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[i], corners[(i + 1) % 4]) != null: return true
	return false


func rebind(_tracks: Array) -> void:
	road = -1
	var network = world._roads.network
	for node in network.nodes:
		if node.ports.size() != 1 or node.position.distance_to(position) > 2: continue
		var port: Dictionary = node.ports[0]
		var edge: Dictionary = network.edges[port.edge]
		var incoming: int = -port.direction
		var offset: float = edge.end if incoming > 0 else edge.start
		var heading: Vector2 = network.curves[edge.road].sample_baked_with_rotation(offset).x * incoming
		if heading.dot(Vector2.from_angle(rotation)) < 0.95: continue
		road = edge.road
		direction = incoming
		dock_offset = offset
	for item in get_children():
		if "character_kind" in item and not item.character_kind.is_empty():
			# Repair the original default berths in saves/history, preserving hand placement.
			for i in LEGACY_SEATS.size():
				if item.position.is_equal_approx(LEGACY_SEATS[i]): item.place(self, SEATS[i], false)
			item.rotation = -rotation
	queue_redraw()


func manoeuvre(start: Vector2, end: Vector2) -> Dictionary:
	var local := Art.route(to_local(start), to_local(end))
	var points := PackedVector2Array()
	for p in local: points.append(to_global(p))
	var half := Art.Car.curve_from(points.slice(0, 7)).get_baked_length()
	return {"points": points, "terminal": true, "stop_at": half, "served": false}


func platform_hit_test(point: Vector2) -> bool:
	return near_platform(point, 0.0)


func near_platform(point: Vector2, margin: float) -> bool:
	return PLATFORM.grow(margin).has_point(Art.STOP.affine_inverse() * to_local(point))


## The closest place on the platform, in the terminal's own frame.
func clamp_to_platform(local: Vector2) -> Vector2:
	return Art.STOP * (Art.STOP.affine_inverse() * local).clamp(PLATFORM.position + Vector2.ONE, PLATFORM.end - Vector2.ONE)


func refresh() -> void: queue_redraw()


## Where a passenger getting off the bus can stand on the platform.
func helper_spots() -> Array:
	return [SEATS[0], SEATS[1], Vector2(243, -18), Vector2(243, 14)]


func _draw() -> void:
	var canvas := BatchCanvas.new(self)
	Art.draw(canvas, world._season if world != null else "summer", flag, world != null and world.christmas_active(), world != null and world._evening)
	canvas.finish()
