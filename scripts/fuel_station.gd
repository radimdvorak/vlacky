extends "res://scripts/rail_feature.gd"
## A small filling station beside a road: a bay with two pumps under a canopy and a
## little booth with a shop assistant. Local +x is the way the cars of the lane in front of
## it drive; the road lies toward -y, the booth and the hedge toward +y. Cars that pass
## now and then turn in, stop at a pump and drive on; the child can also carry a car to a pump.
const CarArt := preload("res://scripts/road_car_art.gd")
const ParkingLot := preload("res://scripts/parking_lot.gd")
const RoadNetwork := preload("res://scripts/road_network.gd")
## Distance from the centre of the lane in front to the row of pumps.
const SIDE := 35.0
const BOUNDS := Rect2(-96, -24, 232, 78)
## Roads and streams keep this far from the station; the lane in front lies just outside.
const BLOCK := Rect2(-96, -24, 232, 70)
## Two bays one behind the other: slot 0 is the far one (the first car drives there).
const STALL_COUNT := 2
const STALL_X := [22.0, -38.0]
const EXIT_DISTANCE := 100.0
## The roof as it really stands, in 3D and for what drives below it: up to the edge of the
## road, high enough for a bus and for the eye in its cab. It rests on two posts behind the
## pumps, because every place in front of them lies in the way of some car.
const CANOPY := Rect2(-70, -21, 116, 47)
const POSTS := [Vector2(-66, 22), Vector2(42, 22)]
## Its underside and the side of a post, in 3D units.
const ROOF_3D := 1.28
const POST_3D := 0.07
## A vehicle is under the roof with its middle here; a long one reaches out of it anyway.
const UNDER_ROOF := Rect2(-78, -21, 132, 47)
## The map draws a smaller slab, so that the bays stay readable.
const MAP_CANOPY := Rect2(-70, -6, 116, 32)
const BOOTH := Rect2(82, 18, 46, 28)
const CANOPY_HEIGHT := 18.0
const CANOPY_THICKNESS := 4.0
const CANOPY_ROAD_MARGIN := 5.0
const PUMP_HEIGHT := 17.0
const REACTION_TIME := 0.8
const BOOTH_HEIGHT := 20.0
const WALL := Color("e9dcc0")
const ROOF := Color("b8654f")
const POST := Color("b29870")
const TOP := Color("d6cdb4")
const HEDGE := ParkingLot.HEDGE
const CROWN := ParkingLot.CROWN
## How opaque the canopy is in the map (so that what stands under it can be seen).
const ROOF_ALPHA := 0.62
var _reacting_pump := -1
var _pump_progress := 1.0
var _pump_tween: Tween


func _init() -> void: kind = "fuel"


func _ready() -> void:
	super._ready()
	z_index = 0  # Above the road ribbon, under cars (1).
	set_process(false)


static func stall_center(slot: int) -> Vector2:
	return Vector2(STALL_X[slot], 0)


## A car in a bay stands with its nose along the lane, whatever the station's own turn.
func stall_pose(slot: int) -> Dictionary:
	return {"position": to_global(stall_center(slot)), "rotation": global_rotation}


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


## Whether something standing at `point` has the roof above it; `margin` widens the place.
func covers(point: Vector2, margin := 0.0) -> bool:
	return UNDER_ROOF.grow(margin).has_point(to_local(point))


## The lane in front: where cars turn in and where they join the road again.
func lane_heading() -> float: return global_rotation


func exit_point() -> Vector2: return to_global(Vector2(EXIT_DISTANCE, -SIDE))


func pose_cars(xform := Transform2D()) -> void:
	var moved := xform != Transform2D()
	for car in world._cars:
		if car.parked_lot != self: continue
		var at: Vector2 = stall_center(car.parked_slot)
		if moved:
			car.position = xform * at
			car.rotation = xform.get_rotation()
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
	# The station stands on the right-hand side of the lane nearest to the finger, so that
	# a car turns in without crossing the opposite lane.
	var heading := Vector2.from_angle(at.rotation)
	var across := Vector2(-heading.y, heading.x)
	position = at.position + across * SIDE
	rotation = at.rotation
	var network = world._roads.network
	for node in network.nodes:
		if node.position.distance_to(at.position) < 130: return false
	# A turning car must never use the forecourt to go around a crossing gate.
	for crossing in world._roads.rail_crossings:
		for port in crossing.roads:
			if port.road != at.road: continue
			var along: float = (port.offset - at.offset) * at.direction
			var reach: float = world._traffic.crossing_reach(crossing, port)
			if along >= -world._parking.FUEL_FAR - reach and along <= EXIT_DISTANCE + reach: return false
	var rail_clearance := BOUNDS.grow(Track.BED_HALF + 4.0)
	for track in world._tracks:
		for sample in track.curve.get_baked_points():
			if rail_clearance.has_point(to_local(track.to_global(sample))): return false
	if world._streams.footprint_wet(self, BOUNDS): return false
	# Keeps clear of every road but the one it stands beside.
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
		if feature.kind in ["bus_terminal", "playground", "warehouse"] and feature.overlaps(self, BOUNDS): return false
		if feature.kind in ["bus_stop", "parking", "fuel"] and feature.position.distance_to(position) < 210: return false
		if feature.is_house() and feature.HouseArt.bounds(feature.kind).grow(40).has_point(feature.to_local(position)): return false
	return true


func refresh() -> void: queue_redraw()


static func pump_base(slot: int) -> Vector2:
	return Vector2(STALL_X[slot], 15)


func pump_at(point: Vector2) -> int:
	var local := to_local(point)
	for slot in STALL_COUNT:
		var base := pump_base(slot)
		var closest := Geometry2D.get_closest_point_to_segment(local, base, base + _up(PUMP_HEIGHT))
		if local.distance_to(closest) <= 8.0: return slot
	return -1


func react_at_pump(slot: int) -> void:
	if _pump_tween != null: _pump_tween.kill()
	_reacting_pump = slot
	_update_pump_reaction(0.0)
	_pump_tween = create_tween()
	_pump_tween.tween_method(_update_pump_reaction, 0.0, 1.0, REACTION_TIME)


func _update_pump_reaction(progress: float) -> void:
	_pump_progress = progress
	if progress >= 1.0: _reacting_pump = -1
	queue_redraw()


func _draw() -> void:
	var canvas := BatchCanvas.new(self)
	var winter: bool = world != null and world._season == "winter"
	var evening: bool = world != null and world._evening
	var season: String = world._season if world != null else "summer"
	var shoulder := Color("d7ded4") if winter else Color("c6bea4")
	var pavement := Color("aaaeb0") if winter else Color("a8a397")
	CarArt.box(canvas, Rect2(-92, -20, 224, 50), shoulder, 8)
	CarArt.box(canvas, Rect2(-86, -17, 176, 44), pavement, 6)
	# The hedge behind the pumps and a tree beside the booth.
	var green: Color = HEDGE[season][0]
	var light: Color = HEDGE[season][1]
	CarArt.box(canvas, Rect2(-90, 36, 166, 13), green, 6)
	for x in range(-82, 76, 14): canvas.draw_circle(Vector2(x, 40), 5.5, light)
	_tree(canvas, Vector2(-100 + 4, 40), season)
	var snow := Color("f0f3eb")
	_prism(canvas, BOOTH, BOOTH_HEIGHT, snow if winter else WALL, snow if winter else ROOF, evening)
	for slot in STALL_COUNT: _pump(canvas, slot, winter)
	for slot in STALL_COUNT: _hose(canvas, slot)
	_canopy(canvas, winter, evening)
	canvas.finish()


## World "up" in the local frame, so that heights lean the same way whatever the station's turn.
func _up(height: float) -> Vector2:
	return Vector2(0, -height).rotated(-global_rotation)


func _tree(canvas, at: Vector2, season: String) -> void:
	canvas.draw_rect(Rect2(at + Vector2(-2, 0), Vector2(4, 9)), Color("7a5c3e"))
	canvas.draw_circle(at + Vector2(0, -2), 11, CROWN[season][0])
	canvas.draw_circle(at + Vector2(-3, -5), 6, CROWN[season][1])


func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


func _lifted(points: PackedVector2Array, height: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points: result.append(point + _up(height))
	return result


## A box with a roof seen from the front: the walls that face the viewer are drawn, then the roof.
func _prism(canvas, rect: Rect2, height: float, wall: Color, roof: Color, lit: bool) -> void:
	var base := _corners(rect)
	var top := _lifted(base, height)
	canvas.draw_colored_polygon(_lifted(base, 0.0), Color(0, 0, 0, 0.13))
	for i in 4:
		var a := base[i]
		var b := base[(i + 1) % 4]
		var normal := (b - a).orthogonal().normalized()
		# The corners run clockwise on screen, so the orthogonal points outwards.
		var outward := normal
		var facing := outward.rotated(global_rotation).y
		if facing <= 0.05: continue
		var quad := PackedVector2Array([a, b, top[(i + 1) % 4], top[i]])
		canvas.draw_colored_polygon(quad, wall.darkened(0.12 if absf(outward.rotated(global_rotation).x) > 0.5 else 0.0))
	_booth_details(canvas, rect, height, lit)
	# A gable roof: the ridge runs along the long side, the slope that faces the viewer is lighter.
	var ridge_height := height + 8.0
	var long_x := rect.size.x >= rect.size.y
	var eave := 5.0
	var inner := rect.grow(eave)
	var a := Vector2(inner.position.x, inner.position.y)
	var b := Vector2(inner.end.x, inner.position.y)
	var c := Vector2(inner.end.x, inner.end.y)
	var d := Vector2(inner.position.x, inner.end.y)
	var mid_a: Vector2 = (a + d) * 0.5 if long_x else (a + b) * 0.5
	var mid_b: Vector2 = (b + c) * 0.5 if long_x else (d + c) * 0.5
	var slope_one := PackedVector2Array([a, b, mid_b, mid_a]) if long_x else PackedVector2Array([a, d, mid_b, mid_a])
	var slope_two := PackedVector2Array([mid_a, mid_b, c, d]) if long_x else PackedVector2Array([mid_a, mid_b, c, b])
	var one := _roof_slope(slope_one, height, ridge_height, long_x, true)
	var two := _roof_slope(slope_two, height, ridge_height, long_x, false)
	var one_near: bool = (to_global(slope_one[0]) + to_global(slope_one[1])).y > (to_global(slope_two[2]) + to_global(slope_two[3])).y
	var first := two if one_near else one
	var second := one if one_near else two
	canvas.draw_colored_polygon(first, roof.darkened(0.12))
	canvas.draw_colored_polygon(second, roof.lightened(0.05))
	canvas.draw_line(first[2], first[3], roof.darkened(0.25), 2, true)
	canvas.draw_line(second[0], second[1], roof.darkened(0.25), 2, true)


func _roof_slope(points: PackedVector2Array, eave: float, ridge: float, long_x: bool, first: bool) -> PackedVector2Array:
	var result := PackedVector2Array()
	# Two points on the ridge (indices 2, 3 of the first slope; 0, 1 of the second), the others on the eave.
	for i in 4:
		var on_ridge := (i >= 2) if first else (i <= 1)
		result.append(points[i] + _up(ridge if on_ridge else eave))
	return result


## The door, the little window with the shop assistant and the lit pane at evening, on the
## wall of the booth that faces the viewer most (whatever the turn of the station).
func _booth_details(canvas, rect: Rect2, _height: float, lit: bool) -> void:
	var base := _corners(rect)
	var best := -1
	var best_facing := 0.05
	for i in 4:
		var outward := (base[(i + 1) % 4] - base[i]).orthogonal().normalized()
		var facing := outward.rotated(global_rotation).y
		if facing > best_facing:
			best_facing = facing
			best = i
	if best < 0: return
	var a := base[best]
	var b := base[(best + 1) % 4]
	var along := (b - a).normalized()
	var length := a.distance_to(b)
	# The door a little off the corner, the window in the middle of the rest.
	var door_at := a + along * length * 0.12
	var door := PackedVector2Array([door_at, door_at + along * 9.0, door_at + along * 9.0 + _up(14), door_at + _up(14)])
	canvas.draw_colored_polygon(door, Color("997049"))
	var pane_at := a + along * length * 0.5 + _up(7)
	var pane := PackedVector2Array([pane_at, pane_at + along * 16.0, pane_at + along * 16.0 + _up(9), pane_at + _up(9)])
	canvas.draw_colored_polygon(pane, Color("f2ce7c") if lit else Color("83b2b9"))
	# The shop assistant behind the glass.
	var middle := pane_at + along * 8.0
	canvas.draw_line(middle + _up(1), middle + _up(5), Color("c0624f"), 4, true)
	canvas.draw_circle(middle + _up(7.5), 2.2, Color("e8b996"))
	if _reacting_pump >= 0:
		var shoulder := middle + along * 2.0 + _up(4.0)
		var hand := shoulder + along * (4.0 + sin(_pump_progress * TAU * 2.0) * 1.5) + _up(4.0)
		canvas.draw_line(shoulder, hand, Color("c0624f"), 2.0, true)
		canvas.draw_circle(hand, 1.3, Color("e8b996"))
	if lit: canvas.draw_circle(middle + _up(4), 15, Color(1, 0.82, 0.42, 0.12))


func _pump(canvas, slot: int, winter: bool) -> void:
	var at := pump_base(slot)
	var rect := Rect2(at + Vector2(-4, -3), Vector2(8, 6))
	var base := _corners(rect)
	var top := _lifted(base, PUMP_HEIGHT)
	canvas.draw_colored_polygon(_lifted(base, 0.0), Color(0, 0, 0, 0.16))
	for i in 4:
		var a := base[i]
		var b := base[(i + 1) % 4]
		var outward := (b - a).orthogonal().normalized()
		if outward.rotated(global_rotation).y <= 0.05: continue
		canvas.draw_colored_polygon(PackedVector2Array([a, b, top[(i + 1) % 4], top[i]]), Color("c9d0c8"))
	canvas.draw_colored_polygon(top, Color("f0f3eb") if winter else Color("dfe4dc"))
	var screen := at + _up(12.5)
	canvas.draw_rect(Rect2(screen + Vector2(-2.5, -1.5), Vector2(5, 3)), Color("48676d"))
	canvas.draw_rect(Rect2(at + _up(7.5) + Vector2(-2.5, -1), Vector2(5, 2)), Color("c0624f") if slot == 0 else Color("7fa06a"))


## The hose reaches the car that stands in the bay; otherwise it hangs by the pump.
func _hose(canvas, slot: int) -> void:
	var at := pump_base(slot) + _up(11.0)
	var car = car_in(slot) if world != null else null
	var end: Vector2 = at + Vector2(7, 3) + _up(-6.0)
	# Only a car that already stands in the bay is filled; one still driving in is not.
	if car != null and car.global_position.distance_to(to_global(stall_center(slot))) < 6.0: end = to_local(car.global_position) + Vector2(0, 4)
	var start := at + Vector2(4, 0)
	if slot == _reacting_pump:
		var lift := absf(sin(_pump_progress * TAU)) * (1.0 - _pump_progress) * 9.0
		var bend := start.lerp(end, 0.5) + _up(lift)
		canvas.draw_polyline(PackedVector2Array([start, bend, end]), Color("4e5351"), 1.8, true)
	else:
		canvas.draw_line(start, end, Color("4e5351"), 1.8, true)


func map_canopy() -> Rect2:
	# In map projection the lift can move the slab toward the road. Trim
	# that edge and leave a little room for the shoulder to bend beside it.
	var shoulder := RoadArt.SHOULDER * 0.5 - RoadNetwork.LANE_OFFSET - SIDE
	var lift := _up(CANOPY_HEIGHT + CANOPY_THICKNESS).y
	var edge := maxf(MAP_CANOPY.position.y, shoulder + CANOPY_ROAD_MARGIN - lift)
	return Rect2(MAP_CANOPY.position.x, edge, MAP_CANOPY.size.x, MAP_CANOPY.end.y - edge)


func _canopy(canvas, winter: bool, evening: bool) -> void:
	var base := _corners(map_canopy())
	# The two posts behind the pumps, the roof slab and its edge on top.
	canvas.draw_colored_polygon(PackedVector2Array([base[0] + Vector2(8, 8), base[1] + Vector2(8, 8), base[2] + Vector2(8, 8), base[3] + Vector2(8, 8)]), Color(0, 0, 0, 0.12))
	for post in POSTS: canvas.draw_line(post, post + _up(CANOPY_HEIGHT), POST, 3, true)
	var top := _lifted(base, CANOPY_HEIGHT + CANOPY_THICKNESS)
	var low := _lifted(base, CANOPY_HEIGHT)
	for i in 4:
		var a := base[i]
		var b := base[(i + 1) % 4]
		var outward := (b - a).orthogonal().normalized()
		if outward.rotated(global_rotation).y <= 0.05: continue
		canvas.draw_colored_polygon(PackedVector2Array([low[i], low[(i + 1) % 4], top[(i + 1) % 4], top[i]]), Color("c0624f"))
	# Seen through: the pumps and the car under the roof stay readable.
	var slab := Color("f0f3eb") if winter else TOP
	slab.a = ROOF_ALPHA
	canvas.draw_colored_polygon(top, slab)
	if evening: canvas.draw_circle((MAP_CANOPY.position + MAP_CANOPY.size * 0.5) + _up(CANOPY_HEIGHT * 0.2), 46, Color(1, 0.82, 0.42, 0.12))


## Small menu icon: a canopy over two pumps and a booth.
static func draw_icon(canvas) -> void:
	CarArt.box(canvas, Rect2(-62, -34, 124, 88), Color("c6bea4"), 10)
	CarArt.box(canvas, Rect2(-54, -26, 108, 72), Color("a8a397"), 8)
	CarArt.box(canvas, Rect2(-52, -42, 78, 26), Color("c0624f"), 6)
	CarArt.box(canvas, Rect2(-52, -48, 78, 22), Color("d6cdb4"), 6)
	for x in [-34, 8]: canvas.draw_rect(Rect2(x, -18, 10, 30), Color("dfe4dc"))
	CarArt.box(canvas, Rect2(30, 6, 28, 34), Color("e9dcc0"), 4)
	CarArt.box(canvas, Rect2(26, -6, 36, 16), Color("b8654f"), 4)
