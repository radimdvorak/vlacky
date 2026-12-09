extends "res://scripts/rail_feature.gd"
## A garden parking lot beside a road: three straight stalls, a hedge at the back
## and a tree and flowers at the sides. Local +y points toward the road.
const CarArt := preload("res://scripts/road_car_art.gd")
## Distance from the road centreline to the stall row (road half width 26 + 22).
const SIDE := 48.0
const LANE_OFFSET := 13.0
const BOUNDS := Rect2(-86, -38, 172, 62)
## Roads and streams keep this far from the lot; the host road lies just in front.
const BLOCK := Rect2(-86, -38, 172, 54)
## Hedge and crown colours (dark, light) per season, matching the 3D foliage.
const HEDGE := {"spring": [Color("62955a"), Color("86b673")], "summer": [Color("5f8f58"), Color("78a768")], "autumn": [Color("7d8b45"), Color("a0a559")], "winter": [Color("e7efe3"), Color("f8fbf5")]}
const CROWN := {"spring": [Color("e5aec4"), Color("f4cadb")], "summer": [Color("4f8352"), Color("6b9f62")], "autumn": [Color("c4873f"), Color("dda55b")], "winter": [Color("eef3ee"), Color("fafcf8")]}
const STALL_WIDTH := 38.0
const STALL_COUNT := 3
const STALL_RECT := Rect2(-19, -21, 38, 42)


func _init() -> void: kind = "parking"


func _ready() -> void:
	super._ready()
	z_index = 0  # Above the road ribbon, under cars (1).
	set_process(false)


static func stall_center(slot: int) -> Vector2:
	return Vector2((slot - 1) * STALL_WIDTH, 0)


## Pose a parked car gets: nose toward the hedge, whatever the lot's own turn.
func stall_pose(slot: int) -> Dictionary:
	return {"position": to_global(stall_center(slot)), "rotation": global_rotation - PI * 0.5}


func nearest_stall(point: Vector2, radius: float, ignored: Node2D = null) -> int:
	var local := to_local(point)
	var best := radius
	var result := -1
	for slot in STALL_COUNT:
		var gap := local.distance_to(stall_center(slot))
		if gap < best and car_in(slot, ignored) == null:
			best = gap
			result = slot
	return result


func car_in(slot: int, ignored: Node2D = null) -> Node2D:
	for car in world._cars:
		if car != ignored and car.parked_lot == self and car.parked_slot == slot: return car
	return null


func occupied() -> bool:
	for car in world._cars:
		if car.parked_lot == self and not car.auto_parked: return true
	return false


## Keeps parked cars on their stalls after the lot moved; `xform` previews a move.
func pose_cars(xform := Transform2D()) -> void:
	var moved := xform != Transform2D()
	for car in world._cars:
		if car.parked_lot != self: continue
		var at: Vector2 = stall_center(car.parked_slot)
		if moved:
			car.position = xform * at
			car.rotation = xform.get_rotation() - PI * 0.5
		else:
			var pose := stall_pose(car.parked_slot)
			car.position = pose.position
			car.rotation = pose.rotation
		car.refresh_visual()


func place_near(point: Vector2) -> bool:
	var at: Dictionary = world._traffic.nearest(point, world._screen_radius(120))
	if at.is_empty():
		position = point
		return false
	# The lot stands on whichever side of the road the finger is on.
	var heading := Vector2.from_angle(at.rotation)
	var across := Vector2(-heading.y, heading.x)  # Toward the lane side, like local +y.
	var centre: Vector2 = at.position - across * LANE_OFFSET
	var side := 1.0 if (point - centre).dot(across) >= 0.0 else -1.0
	position = centre + across * side * SIDE
	rotation = at.rotation + (PI if side > 0.0 else 0.0)
	var network = world._roads.network
	for node in network.nodes:
		if node.position.distance_to(centre) < 114: return false
	if world._streams.footprint_wet(self, BOUNDS): return false
	# The lot keeps clear of every road but the one it stands beside, like a road keeps clear of the lot.
	var zone := BLOCK.grow(28.0)
	for index in world._roads.paths.size():
		if index == at.road: continue
		var path: PackedVector2Array = world._roads.paths[index]
		for i in path.size() - 1:
			var steps := maxi(1, ceili(path[i].distance_to(path[i + 1]) / 12))
			for j in steps + 1:
				if zone.has_point(to_local(path[i].lerp(path[i + 1], float(j) / steps))): return false
	for feature in world._features:
		if feature == world._feature_original: continue
		if feature.kind in ["bus_terminal", "playground"] and feature.overlaps(self, BOUNDS): return false
		if feature.kind in ["bus_stop", "parking", "fuel"] and feature.position.distance_to(position) < 190: return false
		if feature.is_house() and feature.HouseArt.bounds(feature.kind).grow(40).has_point(feature.to_local(position)): return false
	return true


func refresh() -> void: queue_redraw()


func _draw() -> void:
	Probe.d_begin("draw:parking_lot.gd")
	var canvas := BatchCanvas.new(self)
	var winter: bool = world != null and world._season == "winter"
	var shoulder := Color("d7ded4") if winter else Color("c6bea4")
	var pavement := Color("aaaeb0") if winter else Color("a8a397")
	var line := Color("eee7d5")
	CarArt.box(canvas, Rect2(-64, -26, 128, 50), shoulder, 8)
	CarArt.box(canvas, Rect2(-58, -23, 116, 45), pavement, 6)
	for slot in STALL_COUNT + 1:
		var x := (slot - 1.5) * STALL_WIDTH
		canvas.draw_line(Vector2(x, -20), Vector2(x, 20), line, 2, true)
	canvas.draw_line(Vector2(-57, -20), Vector2(57, -20), line, 2, true)
	# The hedge is one continuous soft strip behind all stalls.
	var season: String = world._season if world != null else "summer"
	var green: Color = HEDGE[season][0]
	var light: Color = HEDGE[season][1]
	CarArt.box(canvas, Rect2(-70, -37, 140, 13), green, 6)
	for x in range(-62, 70, 14): canvas.draw_circle(Vector2(x, -33), 5.5, light)
	_tree(canvas, Vector2(-77, -10), season)
	_flowers(canvas, Vector2(75, -8), winter)
	canvas.finish()
	Probe.d_end()


## Small menu icon: three stalls under a hedge with one parked car.
static func draw_icon(canvas) -> void:
	CarArt.box(canvas, Rect2(-62, -46, 124, 92), Color("c6bea4"), 10)
	CarArt.box(canvas, Rect2(-54, -26, 108, 66), Color("a8a397"), 8)
	CarArt.box(canvas, Rect2(-62, -48, 124, 22), Color("5f8f58"), 9)
	for x in [-54, -18, 18, 54]: canvas.draw_line(Vector2(x, -22), Vector2(x, 38), Color("eee7d5"), 4, true)


func _tree(canvas, at: Vector2, season: String) -> void:
	canvas.draw_rect(Rect2(at + Vector2(-2, 0), Vector2(4, 9)), Color("7a5c3e"))
	canvas.draw_circle(at + Vector2(0, -2), 11, CROWN[season][0])
	canvas.draw_circle(at + Vector2(-3, -5), 6, CROWN[season][1])


func _flowers(canvas, at: Vector2, winter: bool) -> void:
	CarArt.box(canvas, Rect2(at + Vector2(-9, -16), Vector2(18, 34)), Color("eef2ec") if winter else Color("86ab6b"), 6)
	var colors := [Color("e7708a"), Color("f2c14e"), Color("fff6df"), Color("b58bd6")]
	for i in 6:
		canvas.draw_circle(at + Vector2(-4 + (i % 2) * 8, -10 + (i / 2) * 10), 2.8, colors[i % colors.size()])
