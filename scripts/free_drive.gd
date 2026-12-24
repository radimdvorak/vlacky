extends RefCounted
## Free Drive: the child drives one ordinary car directly
## with calm bicycle kinematics, on and off the road. Owned by Main
## (`Main._free_drive`); the real RoadCar node keeps its id, color, seats and
## `WorldState.road_cars` membership the whole time. While active the car is
## detached (`road = -1`, `stopped = true`, `free_drive = true`, never saved),
## so saving and reloading simply keep it parked where the child left it and
## `WorldStore.VERSION` never changes. AI traffic ignores the car completely
## (see `RoadTraffic._detached`). Static clearance is derived from the world
## geometry and is shared with the Chase arm.
const Obstacles := preload("res://scripts/free_drive_obstacles.gd")
const RoadArt := preload("res://scripts/road_art.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const MAX_FORWARD_SPEED := 110.0
const MAX_REVERSE_SPEED := 26.0
const MEADOW_SPEED_FACTOR := 0.80
const MIN_THROTTLE_SHARE := 0.50
const ROAD_EDGE_HYSTERESIS := 2.0
const SURFACE_BLEND_RATE := 2.4
const MAX_SUBSTEP := 1.5
const CONTACT_BISECTIONS := 5
const ACCEL := 72.0
const COAST_DECEL := 17.0
const THROTTLE_DECEL := COAST_DECEL * 1.4
const BRAKE_DECEL := 165.0
const STEER_DEAD_ZONE := 0.05
const STEER_CURVE := 1.25
const MIN_TURN_RADIUS := 42.0
const MAX_TURN_RADIUS := 76.0
## Handback searches this far for a free lane; an explicit return asks wider.
const REJOIN_RADIUS := 120.0
const RETURN_RADIUS := 400.0
## Speed at (or below) which a released brake arms the deliberate reverse.
const STOPPED_EPSILON := 0.5

var world: Node
var car: Node2D
var active := false
## Inputs, written by the driving HUD / keyboard (-1..1, positive = right).
var steer_input := 0.0
var gas_held := false
## 0 at the bottom of the pedal, 1 at the top. Only used while held.
var gas_throttle := 1.0
## Any brake source (pedal, S/Down or Space).
var brake_held := false
## The deliberate-reverse source only (pedal, S/Down): reversing needs this
## plus `_reverse_armed`, so Space can never reverse.
var reverse_held := false
## Signed longitudinal speed in map units per second.
var drive_speed := 0.0
## Road pose before detaching: {road, offset, direction, position, rotation}.
var saved_state: Dictionary = {}
var _reverse_armed := false
var _bounds := Rect2()
var obstacles := Obstacles.new()
var _obstacle_winter := false
var _obstacle_christmas := false
var _obstacle_styles := Vector2i(-1, -1)
var _on_asphalt := false
var _speed_factor := MEADOW_SPEED_FACTOR


## Detaches `for_car` cleanly for direct driving. The caller (Main) owns the
## previous session, the chase-camera switch and saving.
func start(for_car: Node2D) -> bool:
	if active or for_car == null or not is_instance_valid(for_car): return false
	if str(for_car.kind) != "car": return false
	car = for_car
	saved_state = {"road": for_car.road, "offset": for_car.offset, "direction": for_car.direction, "position": for_car.position, "rotation": for_car.rotation}
	for_car.last_road_state = saved_state.duplicate()
	if world != null and world._traffic != null: world._traffic.forget_car(for_car)
	# A car taken over mid-park (driving in, staying, driving out, or leaving
	# a pump) must leave every CarParking plan before the stall fields clear,
	# or the parking driver would keep writing its pose and re-binding it.
	var taken_lot = for_car.parked_lot
	if world != null and world.get("_parking") != null: world._parking.detach_car(for_car)
	for_car.parked_lot = null
	for_car.parked_slot = -1
	for_car.auto_parked = false
	if taken_lot != null and is_instance_valid(taken_lot): taken_lot.refresh()
	for_car.turn = {}
	for_car.turn_node = -1
	for_car.turn_curve = null
	for_car.plan = {}
	for_car.waiting = false
	for_car.wait_seconds = 0.0
	for_car.junction_held = false
	for_car.signal_side = 0
	for_car.crossing_retreat = false
	for_car.dwell_remaining = 0.0
	for_car.waiting_stop = null
	for_car.pass_phase = 0
	for_car.pass_leader = null
	for_car.pass_clock = 0.0
	for_car.lane_mix = 1.0
	for_car.lane_yaw = 0.0
	for_car.impatient = false
	for_car.trying = false
	for_car.held = false
	for_car.priority_since = -1.0
	for_car.won_since = -1.0
	for_car.stop_since = -1.0
	for_car.stop_done = false
	for_car.road = -1
	for_car.edge = -1
	for_car.stopped = true
	for_car.speed = 0.0
	for_car.free_drive = true
	for_car.free_braking = false
	drive_speed = 0.0
	clear_inputs()
	_reverse_armed = false
	_refresh_bounds()
	ensure_obstacles(true)
	recover_car(for_car, false)
	_on_asphalt = false
	_update_surface(INF)
	active = true
	for_car.refresh_visual()
	return true


## Ends the session: tries to rejoin a nearby free lane (a wider search when
## `return_to_road`), otherwise leaves the car safely parked in the meadow.
func stop(return_to_road := false) -> bool:
	if not active: return false
	var driven := car
	active = false
	clear_inputs()
	drive_speed = 0.0
	_reverse_armed = false
	if driven == null or not is_instance_valid(driven):
		car = null
		return true
	var spot := find_rejoin_pose(driven.position, RETURN_RADIUS if return_to_road else REJOIN_RADIUS, driven)
	driven.free_drive = false
	driven.free_braking = false
	driven.speed = 0.0
	if not spot.is_empty():
		_bind_spot(driven, spot)
	else:
		driven.stopped = true
	car = null
	driven.refresh_visual()
	return true


## Puts a meadow-parked ordinary car back on the nearest free lane within
## `RETURN_RADIUS` and lets it drive on by itself. False when there is none.
func try_return_to_road(for_car: Node2D) -> bool:
	if for_car == null or not is_instance_valid(for_car) or str(for_car.kind) != "car": return false
	if active and car == for_car:
		stop(true)
		return is_instance_valid(for_car) and for_car.road >= 0
	var spot := find_rejoin_pose(for_car.position, RETURN_RADIUS, for_car)
	if spot.is_empty(): return false
	_bind_spot(for_car, spot)
	for_car.refresh_visual()
	return for_car.road >= 0


func _bind_spot(for_car: Node2D, spot: Dictionary) -> void:
	for_car.road = int(spot.road)
	for_car.offset = float(spot.offset)
	for_car.direction = int(spot.direction)
	for_car.free_drive = false
	for_car.free_braking = false
	if world != null and world._traffic != null: world._traffic.bind_car(for_car)
	if for_car.road >= 0:
		for_car.stopped = false
		for_car.pose()
		for_car.last_road_state = {}
	else:
		for_car.stopped = true


func clear_inputs() -> void:
	steer_input = 0.0
	gas_held = false
	gas_throttle = 1.0
	brake_held = false
	reverse_held = false


## One toy step. Steering sign, verified for the 2D map and the 3D chase/cab
## cameras alike: +X right, +Y down, `Vector2.from_angle(rotation)` forward,
## so a positive (clockwise) rotation is a RIGHT turn. Positive steer with
## positive speed therefore increases `rotation`; reversing with the wheel
## right decreases it (the rear swings right); at a standstill the car never
## spins in place.
func step(delta: float) -> void:
	if not active or delta <= 0.0: return
	if car == null or not is_instance_valid(car):
		active = false
		car = null
		return
	delta = minf(delta, 0.12)
	ensure_obstacles()
	_update_surface(delta)
	_step_speed(delta)
	var steer := curved_steer(steer_input)
	if drive_speed != 0.0:
		var share := clampf(absf(drive_speed) / MAX_FORWARD_SPEED, 0.0, 1.0)
		var radius := lerpf(MIN_TURN_RADIUS, MAX_TURN_RADIUS, share)
		var travel := drive_speed * delta
		var steps := maxi(1, ceili(absf(travel) / MAX_SUBSTEP))
		var turn := travel / radius * steer / steps
		for i in steps:
			if not _move_substep(travel / steps, turn):
				drive_speed = 0.0
				break
		_clamp_to_bounds(delta)
	car.speed = absf(drive_speed)
	var braking := brake_held or reverse_held
	if braking != car.free_braking:
		car.free_braking = braking
		car.refresh_visual()
	for seat in car.seats: seat.rotation = -car.rotation


func _update_surface(delta: float) -> void:
	var edge := RoadArt.WIDTH * 0.5
	var threshold := edge + (ROAD_EDGE_HYSTERESIS if _on_asphalt else -ROAD_EDGE_HYSTERESIS)
	_on_asphalt = world != null and world._roads.network.near(car.position, threshold)
	_speed_factor = lerpf(_speed_factor, 1.0 if _on_asphalt else MEADOW_SPEED_FACTOR, 1.0 - exp(-delta * SURFACE_BLEND_RATE))


func _move_substep(distance: float, turn: float) -> bool:
	var start := car.position
	var angle := wrapf(car.rotation + turn, -PI, PI)
	var motion := Vector2.from_angle(angle) * distance
	var normal := obstacles.contact(start + motion, angle)
	if normal == Vector2.ZERO:
		car.position = start + motion
		car.rotation = angle
		return true
	var start_hit := obstacles.contact(start, car.rotation)
	if start_hit != Vector2.ZERO:
		var depth := obstacles.penetration(start, car.rotation)
		if obstacles.penetration(start + motion, angle) < depth - 0.00001:
			car.position = start + motion
			car.rotation = angle
			return true
		if turn != 0.0:
			var straight := Vector2.from_angle(car.rotation) * distance
			if obstacles.penetration(start + straight, car.rotation) < depth - 0.00001:
				car.position = start + straight
				return true
		return false
	# Keep turning when the whole rotated body fits. At a wall, try the old
	# heading so a steering input cannot pin a car that can back straight out.
	if turn != 0.0 and not obstacles.pose_clear(start, angle):
		angle = car.rotation
		motion = Vector2.from_angle(angle) * distance
		normal = obstacles.contact(start + motion, angle)
		if normal == Vector2.ZERO:
			car.position = start + motion
			return true
	car.rotation = angle
	var fraction := _clear_fraction(start, motion, angle)
	car.position = start + motion * fraction
	var remaining := motion * (1.0 - fraction)
	var slide := remaining - normal * minf(0.0, remaining.dot(normal))
	if slide.length_squared() < 0.000001: return absf(motion.dot(normal)) < absf(distance) * 0.98
	var next: Vector2 = car.position + slide
	if obstacles.pose_clear(next, angle):
		car.position = next
		return true
	# The projected remainder met a second obstacle. Keep the last clear
	# fraction and stop, without alternating between the two surfaces.
	car.position += slide * _clear_fraction(car.position, slide, angle)
	return false


func _clear_fraction(start: Vector2, motion: Vector2, angle: float) -> float:
	var low := 0.0
	var high := 1.0
	for i in CONTACT_BISECTIONS:
		var mid := (low + high) * 0.5
		if obstacles.pose_clear(start + motion * mid, angle): low = mid
		else: high = mid
	return low


func invalidate_obstacles() -> void:
	obstacles.invalidate()


## Season changes affect standing snowmen and Christmas tree variants.
## Main calls this during environment application, outside the driving loop.
func sync_obstacle_environment(winter: bool, christmas: bool) -> void:
	if winter == _obstacle_winter and christmas == _obstacle_christmas: return
	_obstacle_winter = winter
	_obstacle_christmas = christmas
	invalidate_obstacles()


func ensure_obstacles(confirmed := false) -> void:
	if world == null: return
	var styles := Vector2i(RenderOptions.DEFAULT_LAKE_STYLE, RenderOptions.DEFAULT_TRUNK_STYLE)
	if world.view_mode != null:
		var options: RenderOptions = world.view_mode.render_options
		styles = Vector2i(options.lake_style, options.trunk_style)
	if obstacles.ready and styles == _obstacle_styles: return
	if not confirmed and world.is_editing(): return
	var geometry = world.world_state.read_geometry()
	_obstacle_winter = geometry.season == "winter"
	_obstacle_christmas = geometry.christmas
	_obstacle_styles = styles
	obstacles.build(geometry, world._streams.pond_banks(), styles.x, styles.y)


func car_overlaps(for_car: Node2D) -> bool:
	return obstacles.ready and not obstacles.pose_clear(for_car.position, for_car.rotation)


## Called on attachment or on a confirmed world change. Search once and
## preserve the heading. A road pose is also verified against traffic.
func recover_car(for_car: Node2D, allow_bind := true) -> void:
	if not car_overlaps(for_car): return
	var origin := for_car.position
	var clear := _nearby_clear(origin, for_car.rotation, 8, 160, 8)
	if not clear.is_finite():
		var road := find_rejoin_pose(origin, RETURN_RADIUS, for_car)
		if not road.is_empty():
			if allow_bind: _bind_spot(for_car, road)
			else:
				for_car.position = road.position
				for_car.rotation = road.rotation
				for seat in for_car.seats: seat.rotation = -for_car.rotation
			return
		# A large lake can contain no road and no shore in the nearby rings.
		clear = _nearby_clear(origin, for_car.rotation, 192, 12288, 32)
	if clear.is_finite(): for_car.position = clear
	for seat in for_car.seats: seat.rotation = -for_car.rotation
	for_car.refresh_visual()


func _nearby_clear(origin: Vector2, angle: float, first: int, last: int, spacing: int) -> Vector2:
	for distance in range(first, last + 1, spacing):
		for i in 16:
			var candidate := origin + Vector2.from_angle(TAU * i / 16.0) * distance
			if obstacles.pose_clear(candidate, angle): return candidate
	return Vector2.INF


## Longitudinal control. Brake wins over gas. Holding the brake from forward
## speed stops at exactly zero and stays there; only releasing the brake at a
## standstill arms the reverse, and pressing it again (without gas) reverses.
func _step_speed(delta: float) -> void:
	var braking := brake_held or reverse_held
	if gas_held and braking:
		_reverse_armed = false
		drive_speed = move_toward(drive_speed, 0.0, BRAKE_DECEL * delta)
	elif gas_held:
		_reverse_armed = false
		var share := lerpf(MIN_THROTTLE_SHARE, 1.0, clampf(gas_throttle, 0.0, 1.0))
		var target := MAX_FORWARD_SPEED * _speed_factor * share
		var rate := ACCEL if drive_speed < target else THROTTLE_DECEL
		drive_speed = move_toward(drive_speed, target, rate * delta)
	elif braking:
		if drive_speed < -STOPPED_EPSILON and reverse_held and _reverse_armed:
			# Already reversing on the deliberate pedal: keep going (the
			# moving-vehicle brake below would otherwise fight it at once).
			drive_speed = move_toward(drive_speed, -MAX_REVERSE_SPEED, ACCEL * delta)
		elif absf(drive_speed) > STOPPED_EPSILON:
			drive_speed = move_toward(drive_speed, 0.0, BRAKE_DECEL * delta)
		elif reverse_held and _reverse_armed:
			drive_speed = move_toward(drive_speed, -MAX_REVERSE_SPEED, ACCEL * delta)
		else:
			drive_speed = 0.0
	else:
		drive_speed = move_toward(drive_speed, 0.0, COAST_DECEL * delta)
		if absf(drive_speed) <= STOPPED_EPSILON:
			drive_speed = 0.0
			_reverse_armed = true


## Central dead-zone plus the progressive curve: full lock still reaches 1.
static func curved_steer(value: float) -> float:
	var s := clampf(value, -1.0, 1.0)
	if absf(s) <= STEER_DEAD_ZONE: return 0.0
	return signf(s) * pow(absf(s), STEER_CURVE)


## The soft play bounds, refreshed on start: the built scene grown generously,
## so the child can roam past the content but never off to infinity.
func _refresh_bounds() -> void:
	_bounds = Rect2()
	if world != null and world.has_method("_scene_bounds"):
		var scene: Rect2 = world._scene_bounds(false)
		if scene.size.x > 0.0 and scene.size.y > 0.0: _bounds = scene.grow(300.0)
	if _bounds.size.x <= 0.0:
		_bounds = Rect2(Vector2(-3000.0, -3000.0), Vector2(6000.0, 6000.0))


func _clamp_to_bounds(delta: float) -> void:
	if _bounds.size.x <= 0.0: return
	var soft := _bounds.grow(80.0)
	var clamped := Vector2(clampf(car.position.x, soft.position.x, soft.end.x), clampf(car.position.y, soft.position.y, soft.end.y))
	if clamped != car.position:
		if obstacles.pose_clear(clamped, car.rotation): car.position = clamped
		drive_speed *= exp(-3.0 * delta)
		if absf(drive_speed) < STOPPED_EPSILON: drive_speed = 0.0


## The nearest lane pose within `radius` that this car may take back: the
## candidate lanes of every nearby edge, best first, rejecting junction
## centres, rail crossings and occupied poses. Unlike `RoadTraffic.place()`
## this does not stop at the single nearest lane.
func find_rejoin_pose(point: Vector2, radius: float, for_car: Node2D) -> Dictionary:
	if world == null or world.get("_roads") == null or world.get("_traffic") == null: return {}
	ensure_obstacles()
	var network = world._roads.network
	if network == null or network.edges.is_empty(): return {}
	var traffic = world._traffic
	var candidates: Array = []
	for edge_id in network.edges.size():
		var section: Dictionary = network.edges[edge_id]
		var curve: Curve2D = network.curves[section.road]
		var offset := clampf(curve.get_closest_offset(point), float(section.start), float(section.end))
		for direction in [-1, 1]:
			var progress: float = offset - float(section.start) if direction > 0 else float(section.end) - offset
			var at: Dictionary = network.sample_lane(edge_id, direction, progress)
			if at.is_empty(): continue
			var gap: float = point.distance_to(at.position)
			if gap <= radius:
				candidates.append({"gap": gap, "road": int(section.road), "offset": offset, "direction": direction, "position": at.position, "rotation": float(at.direction.angle())})
	candidates.sort_custom(func(a, b): return float(a.gap) < float(b.gap))
	for candidate in candidates:
		var pose: Vector2 = candidate.position
		var blocked := false
		for node in network.nodes:
			if node.ports.size() > 2 and node.position.distance_to(pose) < 48.0:
				blocked = true
				break
		if blocked or (obstacles.ready and not obstacles.pose_clear(pose, candidate.rotation)): continue
		# Cars, merged crossing blocks (wrapped on closed roads) and trains on
		# the candidate road — `clear_pose` alone cannot see the last two
		# while this car still has no road.
		if traffic.candidate_pose_clear(for_car, int(candidate.road), float(candidate.offset), pose, float(candidate.rotation)): return candidate
	return {}
