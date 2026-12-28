extends RefCounted
const RoadKind := preload("res://scripts/road_kind.gd")
const RoadCar := preload("res://scripts/road_car.gd")
## Free Drive: the child drives a road vehicle directly
## with calm bicycle kinematics, on and off the road. Owned by Main
## (`Main._free_drive`); the real RoadCar node keeps its id, color, seats and
## `WorldState.road_cars` membership the whole time. While active the car is
## detached (`road = -1`, `stopped = true`, `free_drive = true`, never saved),
## so saving and reloading simply keep it parked where the child left it and
## `WorldStore.VERSION` never changes. AI traffic ignores the car completely
## (see `RoadTraffic._detached`). Static clearance is derived from the world
## geometry and is shared with the Chase arm.
const Obstacles := preload("res://scripts/free_drive_obstacles.gd")
const Bridges := preload("res://scripts/free_drive_bridges.gd")
const Crossings := preload("res://scripts/free_drive_crossings.gd")
const Assist := preload("res://scripts/free_drive_assist.gd")
const Signals := preload("res://scripts/free_drive_signals.gd")
const DriveTracks := preload("res://scripts/drive_tracks.gd")
const DrivePiles := preload("res://scripts/drive_piles.gd")
const RoadArt := preload("res://scripts/road_art.gd")
const WorldState := preload("res://scripts/world_state.gd")
const Landscape := preload("res://scripts/landscape.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const MAX_FORWARD_SPEED := 110.0
const MAX_REVERSE_SPEED := 26.0
const MEADOW_SPEED_FACTOR := 0.80
const MIN_THROTTLE_SHARE := 0.22
const THROTTLE_CURVE := 1.35
const ROAD_EDGE_HYSTERESIS := 2.0
const SURFACE_BLEND_RATE := 2.4
const MAX_SUBSTEP := 1.5
## A longer frame moves the car only this much time.
const MAX_STEP := 0.12
const CONTACT_BISECTIONS := 5
## A step along an obstacle that covers less than this share of its way is a stop.
const MIN_SLIDE_SHARE := 0.2
const ACCEL := 72.0
const COAST_DECEL := 17.0
const THROTTLE_DECEL := COAST_DECEL * 1.4
const BRAKE_DECEL := 165.0
const STEER_DEAD_ZONE := 0.05
const STEER_CURVE := 1.25
## The inner lane of a drawn right-angled corner has a radius of 20 to 25 units.
const MIN_TURN_RADIUS := 25.0
const MAX_TURN_RADIUS := 56.0
const LONG_TURN := 1.35
## Automatic handback and obstacle recovery stay local. Only an explicit
## return command may take the vehicle all the way back across the layout.
const REJOIN_RADIUS := 120.0
const RECOVERY_RADIUS := 400.0
const RETURN_STEP := 80.0 # Clear a junction centre or a parked long vehicle.
## Speed at (or below) which a released brake arms the deliberate reverse.
const STOPPED_EPSILON := 0.5
## Service bays (bus stop, terminal, warehouse ramp): how near one starts to
## glow, and how far off its centre a child may still stop. X runs along the
## bay, Y across it.
const BAY_APPROACH := 160.0
const PLATFORM_REACH := Vector2(60.0, 34.0)
const PLATFORM_ANGLE := 0.95
## A bus stop also serves a bus that pulled up close from the other direction.
const PLATFORM_OPPOSITE_REACH := Vector2(48.0, 28.0)
const PLATFORM_OPPOSITE_ANGLE := 0.85
const WAREHOUSE_REACH := Vector2(64.0, 38.0)
const WAREHOUSE_ANGLE := 0.95
## A tap on Doors or Cargo also stops a vehicle that is still creeping.
const CREEP_SPEED := 18.0
## Gas held this long shuts the open doors; a brush of the pedal does not.
const GAS_CLOSE_SECONDS := 0.15
## A truck standing this long at a ramp starts its exchange by itself.
const CARGO_AUTO_SECONDS := 0.45
## ... once per arrival: the ramp counts as left beyond this distance.
const CARGO_LEAVE_DISTANCE := 80.0
## The terminal's bay in its own frame.
const TERMINAL_BAY := Vector2(210.0, 0.0)
## A rejoin lane this far above or below the car is another level.
const LEVEL_REACH := 0.3
## Driving feel (Stage E). The front wheels follow the steering at this rate (1/s).
const STEER_FOLLOW := 11.0
## The body on its springs: how far it squats, dives and leans, and how the springs answer.
const SQUAT := deg_to_rad(2.2)
const DIVE := deg_to_rad(3.2)
const LEAN := deg_to_rad(2.5)
const LEAN_LONG := deg_to_rad(3.8)
const SPRING := 10.0
const SPRING_DAMPING := 0.6
const HOP_SPRING := 24.0
const HOP_DAMPING := 0.3
const SPRING_STEP := 0.02
## Lift in 3D units: the soft waves of the meadow and the knock of a rail.
const BOB := 0.009
const HOP_KICK := 0.22
## ... and the soft rock of a pile run through at full speed.
const PILE_KICK := 0.14
const BOUNCE_LOW := -0.005
const BOUNCE_HIGH := 0.02
const ROADS := [&"asphalt", &"bridge", &"crossing"]
const WAVY := [&"meadow", &"field"]
const SNOWED_UNDER := [&"meadow", &"field", &"forest"]
## Grounds soft enough for the wheels to leave a mark, the same under snow.
const TRACKED := {&"meadow": DriveTracks.MEADOW, &"field": DriveTracks.FIELD}
## Rails this near are the ones to look at until the next look around.
const RAIL_WATCH := 80.0
const RAIL_LOOK_SECONDS := 0.25
## Slower than this the ground makes no sound and the rails do not knock.
const ROLLING := 4.0
## Toy scale of the speedometer: 32 map units are about 4 m.
const METERS_PER_MAP_UNIT := 4.0 / 32.0
const KMH_PER_MAP_UNIT := METERS_PER_MAP_UNIT * 3.6
## Speed only approaches a surface target asymptotically, so a full-speed car
## back from the meadow stays a hair below 49.5 and must still read 50.
const KMH_ROUNDING_SLACK := 0.01

var world: Node
var car: Node2D
var active := false
var bus := false
var long_body := false
var doors_open := false
var service_road := -1
## The stop, terminal or warehouse this vehicle is near, or null, and whether
## the vehicle already stands (or rolls) inside its stopping box. Live state for
## the HUD and the glowing bay on the ground; never saved.
var active_bay_feature: Node2D
var active_bay_ready := false
var _gas_while_doors_open := 0.0
var _close_when_boarded := false
## The doors were opened at a platform, which `car.waiting_stop` still has to be.
var _at_platform := false
## Truck at a ramp: how long it has stood, the ramp already served since
## arriving there, and the direction of the last exchange at it.
var _cargo_still := 0.0
var _warehouse_served_once: Node2D
var _cargo_last_action := ""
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
var obstacles := Obstacles.new()
var crossings := Crossings.new()
## The raised road deck carrying the driven car, or null. Never saved; the car
## stays unbound (`road = -1`) on it.
var support: Bridges.Support
var _obstacle_winter := false
var _obstacle_christmas := false
var _obstacle_styles := Vector2i(-1, -1)
var _on_asphalt := false
var _speed_factor := MEADOW_SPEED_FACTOR
## Acceleration of the last step as a share of full gas (-1..1), smoothed.
var accel_feel := 0.0
## The ground under the vehicle without the winter's snow, and the live springs.
var _ground: StringName = &"asphalt"
var _pitch_speed := 0.0
var _roll_speed := 0.0
var _hop := 0.0
var _hop_speed := 0.0
var _bob := 0.0
var _travelled := 0.0
var _felt_speed := 0.0
var _rails_near: Array = []
var _rails_left := 0.0
var _shown_step := 0
var _shown_blinker := 0
var signals := Signals.new()
## Tyre tracks and pressed paths, given by Main; null leaves none.
var tracks: DriveTracks
## What there is to run through, given by Main; null is nothing.
var piles: DrivePiles
## The optional Driving Assistant (a device preference, set by Main). While it is
## off, `assist` is never asked and driving is exactly the manual one.
var assist := Assist.new()
var assist_enabled := false:
	set(value):
		if value == assist_enabled: return
		assist_enabled = value
		assist.reset()
## `Assist.Cue`: what the HUD button of the assistant shows.
var cue_state: int:
	get: return assist.cue_state


## Detaches `for_car` cleanly for direct driving. The caller (Main) owns the
## previous session, the chase-camera switch and saving.
func start(for_car: Node2D) -> bool:
	if active or for_car == null or not is_instance_valid(for_car): return false
	if not for_car.transform.is_finite(): return false
	if for_car.kind not in RoadKind.ALL: return false
	car = for_car
	_show_doors(false)
	bus = car.kind == "bus"
	long_body = car.kind in RoadKind.LONG
	crossings.long_body = long_body
	service_road = car.road
	if long_body:
		world._helpers.cancel_vehicle_visit(car)
		car.waiting_stop = null
		car.last_stop = null
	_reset_service()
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
	for_car.way = {}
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
	assist.reset()
	ensure_obstacles(true)
	crossings.reset()
	# A car taken over on a bridge stays up on its deck.
	var deck := _deck_of(for_car)
	if int(saved_state.road) >= 0 and not obstacles.bridges.is_empty():
		deck = obstacles.bridges.support_at(for_car.position, obstacles.infrastructure.road_height(saved_state.road, saved_state.offset))
	elif deck == null and not obstacles.bridges.is_empty():
		# Left on the foot of a ramp, below what would stop it: it is on the ramp.
		var foot := obstacles.bridges.support_at(for_car.position)
		if foot != null and foot.height < Bridges.BANK: deck = foot
	_carry(for_car, deck)
	recover_car(for_car, false)
	support = _deck_of(for_car)
	_on_asphalt = false
	_reset_feel()
	_update_surface(INF)
	active = true
	_refresh_bay()
	for_car.refresh_visual()
	return true


## Ends the session: tries to rejoin a nearby free lane (any distance when
## `return_to_road`), otherwise leaves the car safely parked in the meadow.
func stop(return_to_road := false) -> bool:
	if not active: return false
	var driven := car
	active = false
	if tracks != null: tracks.lift()
	clear_inputs()
	drive_speed = 0.0
	_reverse_armed = false
	support = null
	crossings.reset()
	assist.reset()
	_reset_feel()
	if driven == null or not is_instance_valid(driven):
		_show_doors(false)
		_reset_service()
		car = null
		return true
	if bus: _close_doors()
	elif driven.kind == RoadKind.TRUCK: _leave_ramp()
	_reset_service()
	var spot := find_rejoin_pose(driven.position, INF if return_to_road else REJOIN_RADIUS, driven)
	driven.free_drive = false
	driven.free_braking = false
	driven.speed = 0.0
	if not spot.is_empty():
		_bind_spot(driven, spot)
	else:
		driven.stopped = true
		recover_car(driven)
	car = null
	driven.refresh_visual()
	return true


## Play on a meadow-parked vehicle asks for the nearest safe lane, even
## after reloading far from the layout. False when there is none.
func try_return_to_road(for_car: Node2D) -> bool:
	if for_car == null or not is_instance_valid(for_car) or for_car.kind not in RoadKind.ALL: return false
	if active and car == for_car:
		stop(true)
		return is_instance_valid(for_car) and for_car.road >= 0
	var spot := find_rejoin_pose(for_car.position, INF, for_car)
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
	for_car.support_road = -1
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
	if not active or not is_finite(delta) or delta <= 0.0: return
	if car == null or not is_instance_valid(car):
		active = false
		_show_doors(false)
		_reset_service()
		assist.reset()
		car = null
		_reset_feel()
		return
	if not car.transform.is_finite() or not is_finite(drive_speed): return
	if not is_finite(steer_input) or not is_finite(gas_throttle): return
	delta = minf(delta, MAX_STEP)
	var from := car.position
	_drive(delta)
	_step_feel(delta, car.position.distance_to(from))
	if tracks != null: tracks.drive(car.position, Vector2.from_angle(car.rotation), TRACKED.get(_ground, DriveTracks.NOWHERE), long_body)
	# Only a rock of the springs: a pile never changes how the vehicle drives.
	if piles != null: _hop_speed += PILE_KICK * piles.drive(car.position, car.rotation, drive_speed, long_body)
	refresh_service()
	if car.kind == RoadKind.TRUCK: _step_cargo(delta, car.position != from)


func _drive(delta: float) -> void:
	ensure_obstacles()
	crossings.update(delta, car.position, world._traffic if world != null else null)
	_update_surface(delta)
	if doors_open:
		var gated := not crossings.gates.is_empty() and not obstacles.pose_clear(car.position, car.rotation, support, crossings.gates, long_body)
		if not gated and not _gas_shuts_doors(delta):
			if assist_enabled: assist.rest()
			return
		_close_doors()
	if _escape(delta):
		if assist_enabled: assist.rest()
		return
	if assist_enabled: assist.update(self, delta)
	_step_speed(delta)
	var steer := curved_steer(steer_input)
	steer = clampf(steer + assist_steer(), -1.0, 1.0)
	if drive_speed != 0.0:
		var radius := turn_radius()
		var travel := drive_speed * delta
		var steps := maxi(1, ceili(absf(travel) / MAX_SUBSTEP))
		var turn := travel / radius * steer / steps
		for i in steps:
			if not _move_substep(travel / steps, turn):
				drive_speed = 0.0
				break
	car.speed = absf(drive_speed)
	var braking := brake_held or reverse_held
	if braking != car.free_braking:
		car.free_braking = braking
		car.refresh_visual()
	car.align_seats()


## What the assistant adds to the child's own steering right now; the HUD wheel
## turns with it.
func assist_steer() -> float:
	return assist.steer_nudge if assist_enabled and drive_speed > 0.0 else 0.0


## The turning radius at full steering: tighter when slow, wider for a long body.
func turn_radius() -> float:
	var share := clampf(absf(drive_speed) / MAX_FORWARD_SPEED, 0.0, 1.0)
	return lerpf(MIN_TURN_RADIUS, MAX_TURN_RADIUS, share) * (LONG_TURN if long_body else 1.0)


func _update_surface(delta: float) -> void:
	var edge := RoadArt.WIDTH * 0.5
	var threshold := edge + (ROAD_EDGE_HYSTERESIS if _on_asphalt else -ROAD_EDGE_HYSTERESIS)
	_on_asphalt = world != null and world._roads.network.near(car.position, threshold)
	_speed_factor = lerpf(_speed_factor, 1.0 if _on_asphalt else MEADOW_SPEED_FACTOR, 1.0 - exp(-delta * SURFACE_BLEND_RATE))
	_rails_left -= delta
	var before := _ground
	_ground = _ground_kind()
	car.surface_kind = &"snow" if _ground in SNOWED_UNDER and world != null and world._season == "winter" else _ground
	# The front wheels meet the first rail.
	if is_finite(delta) and _ground == &"crossing" and before != &"crossing" and absf(drive_speed) >= ROLLING: _hop_speed += HOP_KICK


## What the vehicle rolls on. A deck wins over everything below it, rails over the
## road they cross and a forest track over the asphalt it was laid on.
func _ground_kind() -> StringName:
	if support != null: return &"bridge"
	if _over_rails(): return &"crossing"
	if world == null: return &"meadow"
	if world._roads.rough_at(car.position): return &"forest"
	if _on_asphalt: return &"asphalt"
	return &"field" if world._landscape.cells.get(Vector2i((car.position / Landscape.CELL).floor())) == "field" else &"meadow"


## `on_rails` for every step: only the rails that were near a moment ago.
func _over_rails() -> bool:
	if _rails_left <= 0.0:
		_rails_left = RAIL_LOOK_SECONDS
		_rails_near.clear()
		for rail in obstacles.crossing_rails:
			if rail.bounds.grow(RAIL_WATCH).has_point(car.position): _rails_near.append(rail)
	for rail in _rails_near:
		if Obstacles.depth_in(rail, car.position, car.rotation, long_body) > 0.0: return true
	return false


func _reset_feel() -> void:
	accel_feel = 0.0
	_ground = &"asphalt"
	_pitch_speed = 0.0
	_roll_speed = 0.0
	_hop = 0.0
	_hop_speed = 0.0
	_bob = 0.0
	_travelled = 0.0
	_felt_speed = drive_speed
	_rails_near.clear()
	_rails_left = 0.0
	_shown_step = 0
	_shown_blinker = 0
	signals.reset()
	if is_instance_valid(car): car.clear_feel()


## Wheels, springs and blinker after the vehicle has moved. Nothing here changes
## how it drives; the views and the sound only read the result.
func _step_feel(delta: float, moved: float) -> void:
	if delta <= 0.0001: return # Nothing moves, and nothing may be divided by it.
	var steer := curved_steer(steer_input)
	steer = clampf(steer + assist_steer(), -1.0, 1.0)
	var angle: float = steer * RoadCar.MAX_STEER_VISUAL
	car.steer_visual = lerpf(car.steer_visual, angle, 1.0 - exp(-STEER_FOLLOW * delta))
	if absf(car.steer_visual - angle) < 0.0005: car.steer_visual = angle
	var push := (drive_speed - _felt_speed) / delta
	_felt_speed = drive_speed
	accel_feel = lerpf(accel_feel, clampf(push / ACCEL, -1.0, 1.0), 1.0 - exp(-8.0 * delta))
	var pitch := minf(push / ACCEL, 1.0) * SQUAT if push > 0.0 else maxf(push / BRAKE_DECEL, -1.0) * DIVE
	# Outwards on either side, also when backing round the same circle.
	var most := LEAN_LONG if long_body else LEAN
	var roll: float = clampf(absf(drive_speed) * car.steer_visual / (max_forward_speed() * RoadCar.MAX_STEER_VISUAL * 0.7), -1.0, 1.0) * most
	var spring := _spring(car.susp_pitch, _pitch_speed, pitch, SPRING, SPRING_DAMPING, delta)
	car.susp_pitch = clampf(spring.x, -DIVE, SQUAT)
	_pitch_speed = spring.y
	spring = _spring(car.susp_roll, _roll_speed, roll, SPRING, SPRING_DAMPING, delta)
	car.susp_roll = clampf(spring.x, -most, most)
	_roll_speed = spring.y
	spring = _spring(_hop, _hop_speed, 0.0, HOP_SPRING, HOP_DAMPING, delta)
	_hop = spring.x
	_hop_speed = spring.y
	# A forest track already shakes the vehicle by its real bumps (ForestRoad.shake).
	_travelled += moved
	var share := absf(drive_speed) / MAX_FORWARD_SPEED if _ground in WAVY else 0.0
	_bob = lerpf(_bob, share, 1.0 - exp(-6.0 * delta))
	if share == 0.0 and _bob < 0.001: _bob = 0.0
	var wave := 0.5 + 0.32 * sin(_travelled * 0.13) + 0.18 * sin(_travelled * 0.31 + 1.3)
	car.susp_bounce = clampf(_hop + _bob * wave * BOB, BOUNCE_LOW, BOUNCE_HIGH)
	car.signal_side = signals.update(self, delta)
	if car.steer_step() != _shown_step or car.blinker_lit() != _shown_blinker:
		_shown_step = car.steer_step()
		_shown_blinker = car.blinker_lit()
		car.refresh_visual()


## Whether the vehicle rolls on a road: asphalt, a bridge or a level crossing, but no
## forest track.
func on_road() -> bool:
	return _ground in ROADS and (_on_asphalt or support != null)


## A damped spring towards `target` in short steps, stable for the longest frame.
## Returns (value, velocity), and exactly the target once it has settled there.
static func _spring(value: float, velocity: float, target: float, stiffness: float, damping: float, delta: float) -> Vector2:
	var steps := maxi(1, ceili(delta / SPRING_STEP))
	var dt := delta / steps
	for i in steps:
		velocity += ((target - value) * stiffness - velocity * 2.0 * damping) * stiffness * dt
		value += velocity * dt
	return Vector2(target, 0.0) if absf(value - target) < 0.00005 and absf(velocity) < 0.001 else Vector2(value, velocity)


func _move_substep(distance: float, turn: float) -> bool:
	var start := car.position
	var angle := wrapf(car.rotation + turn, -PI, PI)
	var motion := Vector2.from_angle(angle) * distance
	if support == null:
		var ramp := _ramp_ahead(start + motion, angle, signf(distance))
		if ramp != null:
			support = ramp
			_move_to(start + motion, angle)
			return true
	var normal := _contact(start + motion, angle)
	if normal == Vector2.ZERO:
		_move_to(start + motion, angle)
		return true
	var start_hit := _contact(start, car.rotation)
	if start_hit != Vector2.ZERO:
		var depth := _penetration(start, car.rotation)
		if _penetration(start + motion, angle) < depth - 0.00001:
			_move_to(start + motion, angle)
			return true
		if turn != 0.0:
			var straight := Vector2.from_angle(car.rotation) * distance
			if _penetration(start + straight, car.rotation) < depth - 0.00001:
				_move_to(start + straight, car.rotation)
				return true
		return false
	# Keep turning when the whole rotated body fits. At a wall, try the old
	# heading so a steering input cannot pin a car that can back straight out.
	if turn != 0.0 and _contact(start, angle) != Vector2.ZERO:
		angle = car.rotation
		motion = Vector2.from_angle(angle) * distance
		normal = _contact(start + motion, angle)
		if normal == Vector2.ZERO:
			_move_to(start + motion, angle)
			return true
	var fraction := _clear_fraction(start, motion, angle)
	_move_to(start + motion * fraction, angle)
	var remaining := motion * (1.0 - fraction)
	# While carried, slide along the deck surface met at the clear fraction,
	# not the one the overshooting target pose names: where two deck edges
	# meet within one substep (the corner of two joined decks), the target
	# already belongs to the second edge while the car still slides along
	# the first. Off a deck the target normal stands as before.
	var probe := _contact(car.position + remaining * 0.03125, angle) if support != null else Vector2.ZERO
	if probe != Vector2.ZERO: normal = probe
	var slide := remaining - normal * minf(0.0, remaining.dot(normal))
	# The projected remainder can meet a second surface where two surfaces
	# (deck edges or obstacles, on or off a deck) form a corner: slide along
	# that surface too, a few times at most, instead of stopping at the
	# corner. Without this a car whose nose already grazes one side stalls
	# at the corner forever, because every rebuilt step meets the same
	# second surface.
	for attempt in 3:
		if slide.length_squared() < 0.000001:
			# A slide killed by a second surface is a pocket corner, not a
			# graze: the car stops there instead of creeping along the
			# bisector on rebuilt steps.
			if attempt > 0: return false
			return absf(motion.dot(normal)) < absf(distance) * 0.98
		var next: Vector2 = car.position + slide
		var hit := _contact(next, angle)
		if hit == Vector2.ZERO:
			_move_to(next, angle)
			return true
		slide -= hit * minf(0.0, slide.dot(hit))
	# The remainder still touches something, on a bent railing by a hair. Keep the
	# last clear fraction; only a vehicle that hardly got anywhere is stopped.
	_move_to(car.position + slide * _clear_fraction(car.position, slide, angle), angle)
	return car.position.distance_to(start) > absf(distance) * MIN_SLIDE_SHARE


func _contact(position: Vector2, angle: float) -> Vector2:
	return obstacles.contact(position, angle, support, crossings.gates, long_body)


func _penetration(position: Vector2, angle: float) -> float:
	return obstacles.penetration(position, angle, support, crossings.gates, long_body)


func _move_to(position: Vector2, angle: float) -> void:
	car.position = position
	car.rotation = angle
	if support == null: return
	var center := _center_of(position, angle)
	var spine := Vector2.from_angle(angle) * (Obstacles.BUS_HALF_SPINE if long_body else Obstacles.BODY_HALF_SPINE)
	obstacles.bridges.update(support, center)
	if obstacles.bridges.grounded(center - spine, center, center + spine, support): support = null
	_carry(car, support)


func _center_of(position: Vector2, angle: float) -> Vector2:
	if long_body: return position
	var heading := Vector2.from_angle(angle)
	return position + Vector2(-heading.y, heading.x) * Obstacles.BODY_SIDE_OFFSET


## The ramp the car drives up with this move to a clear pose, or null.
func _ramp_ahead(position: Vector2, angle: float, travel: float) -> Bridges.Support:
	if obstacles.bridges.is_empty(): return null
	var center := _center_of(position, angle)
	var motion := Vector2.from_angle(angle) * travel
	# Test the leading axle of a long vehicle before the long nose meets the bank. The
	# whole body must still fit, and the deck then follows the actual centre.
	var ahead := Obstacles.BUS_HALF_SPINE - Obstacles.BODY_HALF_SPINE if long_body else 0.0
	var previous := _center_of(car.position, car.rotation) + Vector2.from_angle(car.rotation) * travel * ahead
	var deck := obstacles.bridges.entry(previous, center + motion * ahead,
		center + motion * (Obstacles.BUS_HALF_SPINE if long_body else Obstacles.BODY_HALF_SPINE), motion,
		Bridges.DECK_HALF - (Obstacles.BUS_RADIUS if long_body else Obstacles.BODY_RADIUS))
	if deck == null or not obstacles.pose_clear(position, angle, deck, crossings.gates, long_body): return null
	return deck


## The deck under a car: the driven one's, or the one a parked car was left on.
func _deck_of(for_car: Node2D) -> Bridges.Support:
	if active and for_car == car: return support
	if not for_car.live_support() or obstacles.bridges.is_empty(): return null
	return obstacles.bridges.support_at(for_car.position,
		obstacles.infrastructure.road_height(for_car.support_road, for_car.support_offset), for_car.support_road)


## Verify a world-file hint against the rebuilt deck, not just the road id.
## The saved offset can refer to the body centre or the node origin.
func restore_deck(for_car: Node2D, road: int, offset: float) -> void:
	ensure_obstacles(true)
	if obstacles.bridges.is_empty() or offset < 0.0 or road < 0 or road >= obstacles.infrastructure.road_curves.size(): return
	if offset > obstacles.infrastructure.road_curves[road].get_baked_length(): return
	var deck := obstacles.bridges.support_at(for_car.position, -1.0, road)
	if deck == null or absf(deck.offset - offset) > 2.0: return
	if obstacles.pose_clear(for_car.position, for_car.rotation, deck, [], for_car.kind in RoadKind.LONG): _carry(for_car, deck)


## After a world edit under a parked car: road indexes may have moved, or the
## bridge it stands on is gone.
func settle_parked(for_car: Node2D) -> void:
	if not for_car.live_support() or obstacles.bridges.is_empty():
		for_car.support_road = -1
		return
	var deck := obstacles.bridges.support_at(for_car.position, -1.0, for_car.support_road)
	_carry(for_car, deck if deck != null else obstacles.bridges.support_at(for_car.position))


## Writes where the car rides, for the 3D view and for stopping on a deck.
func _carry(for_car: Node2D, deck: Bridges.Support) -> void:
	if deck == null:
		for_car.support_road = -1
		return
	for_car.support_road = deck.road
	for_car.support_offset = deck.offset
	for_car.support_at = for_car.position


## A gate closed around the car: it rolls calmly off the rails by itself.
## Returns false when the child drives: no gate around, already leaving faster,
## or nowhere to guide to.
func _escape(delta: float) -> bool:
	if crossings.gates.is_empty() and crossings.escaping == null: return false
	if not crossings.begin_escape(car.position, car.rotation, drive_speed): return false
	if Vector2.from_angle(car.rotation).dot(crossings.escape_direction()) * drive_speed > Crossings.ESCAPE_SPEED:
		return false
	var next := car.position + crossings.escape_velocity(car.position) * delta
	if _blocks_escape(next):
		crossings.turn_back()
		next = car.position + crossings.escape_velocity(car.position) * delta
		if _blocks_escape(next): return false
	drive_speed = 0.0
	var target := crossings.escape_direction().angle()
	if absf(angle_difference(car.rotation, target)) > PI * 0.5: target += PI
	var turned := wrapf(rotate_toward(car.rotation, target, Crossings.ESCAPE_TURN * delta), -PI, PI)
	if _contact(next, turned) != Vector2.ZERO: turned = car.rotation
	_move_to(next, turned)
	car.speed = Crossings.ESCAPE_SPEED
	if car.free_braking:
		car.free_braking = false
		car.refresh_visual()
	car.align_seats()
	return true


## Something solid, or another closed gate, stands in the way off.
func _blocks_escape(next: Vector2) -> bool:
	if crossings.leads_into_gate(car.position, next, car.rotation): return true
	if obstacles.contact(next, car.rotation, support, [], long_body) == Vector2.ZERO: return false
	return obstacles.penetration(next, car.rotation, support, [], long_body) >= obstacles.penetration(car.position, car.rotation, support, [], long_body)


func _clear_fraction(start: Vector2, motion: Vector2, angle: float) -> float:
	var low := 0.0
	var high := 1.0
	for i in CONTACT_BISECTIONS:
		var mid := (low + high) * 0.5
		if _contact(start + motion * mid, angle) == Vector2.ZERO: low = mid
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
	var openings := crossings.rebuild(world, MAX_FORWARD_SPEED * (Crossings.REFRESH + MAX_STEP))
	obstacles.build(geometry, world._streams.pond_banks(), styles.x, styles.y, world.world_state.read_crossings(), openings)
	# The rails kept from the last look around belong to the old grid.
	_rails_near.clear()
	_rails_left = 0.0
	signals.forget_places()
	if not active or car == null or not is_instance_valid(car) or support == null: return
	# The bridge may have changed or gone under the car.
	var deck := obstacles.bridges.support_at(car.position, support.height)
	support = deck if deck != null else obstacles.bridges.support_at(car.position)
	_carry(car, support)
	if support == null: recover_car(car, false)


func car_overlaps(for_car: Node2D) -> bool:
	var rails := [] if for_car.free_drive else obstacles.crossing_rails
	return obstacles.ready and not obstacles.pose_clear(for_car.position, for_car.rotation, _deck_of(for_car), rails, for_car.kind in RoadKind.LONG)


## Called on attachment or on a confirmed world change. Search once and
## preserve the heading. A road pose is also verified against traffic.
func recover_car(for_car: Node2D, allow_bind := true) -> void:
	if not car_overlaps(for_car): return
	var driven := active and for_car == car
	if driven and tracks != null: tracks.lift()
	var deck := _deck_of(for_car)
	# A car standing on a bridge (after loading, say) belongs on its deck, not in
	# the water below. The driven car only gets there by a ramp.
	if deck == null and not driven and not obstacles.bridges.is_empty():
		deck = obstacles.bridges.support_at(for_car.position)
		if deck != null and obstacles.pose_clear(for_car.position, for_car.rotation, deck, obstacles.crossing_rails, for_car.kind in RoadKind.LONG):
			_carry(for_car, deck)
			for_car.refresh_visual()
			return
		deck = null
	var origin := for_car.position
	if deck != null:
		var along := _nearby_clear(origin, for_car, 4, 32, 4, deck)
		if along.is_finite():
			for_car.position = along
			var there := obstacles.bridges.support_at(along, deck.height)
			if there != null: deck = there
			_carry(for_car, deck)
			if driven: support = deck
			for_car.refresh_visual()
			return
	if driven: support = null
	_carry(for_car, null)
	var clear := _nearby_clear(origin, for_car, 8, 160, 8)
	if not clear.is_finite():
		var road := find_rejoin_pose(origin, RECOVERY_RADIUS, for_car)
		if not road.is_empty():
			if allow_bind: _bind_spot(for_car, road)
			else:
				for_car.position = road.position
				for_car.rotation = road.rotation
				_carry(for_car, road.deck)
				if driven: support = road.deck
				for_car.align_seats()
			return
		# A large lake can contain no road and no shore in the nearby rings.
		clear = _nearby_clear(origin, for_car, 192, 12288, 32)
	if clear.is_finite(): for_car.position = clear
	for_car.align_seats()
	for_car.refresh_visual()


func _nearby_clear(origin: Vector2, for_car: Node2D, first: int, last: int, spacing: int,
		deck: Bridges.Support = null) -> Vector2:
	for distance in range(first, last + 1, spacing):
		for i in 16:
			var candidate := origin + Vector2.from_angle(TAU * i / 16.0) * distance
			if obstacles.pose_clear(candidate, for_car.rotation, deck, obstacles.crossing_rails, for_car.kind in RoadKind.LONG): return candidate
	return Vector2.INF


## Forgets everything about bays and exchanges of the previous session.
func _reset_service() -> void:
	_show_bay(null, false)
	_at_platform = false
	_gas_while_doors_open = 0.0
	_close_when_boarded = false
	_cargo_still = 0.0
	_warehouse_served_once = null
	_cargo_last_action = ""


## Where the vehicle should stand at a stop, terminal or warehouse: the centre
## of the lane beside it. A terminal's bay faces across the road end, opposite
## to the local STOP artwork.
static func bay_pose(feature: Node2D) -> Transform2D:
	if feature.kind == "bus_terminal": return Transform2D(feature.rotation - PI * 0.5, feature.to_global(TERMINAL_BAY))
	return Transform2D(feature.rotation, feature.to_global(Vector2(0, -feature.SIDE)))


## Whether this feature serves the driven vehicle's kind and can be reached.
func _serves(feature: Node2D) -> bool:
	if bus: return feature.kind in ["bus_stop", "bus_terminal"] and feature.road >= 0
	if car.kind != RoadKind.TRUCK or feature.kind != "warehouse": return false
	return feature.road >= 0 or world._roads.network.near(bay_pose(feature).origin, RoadArt.WIDTH * 0.5)


## How well the vehicle stands in the bay of `feature`: 0 is perfect, INF is
## outside its stopping box. Doors towards the platform always beat a bus that
## came from the other direction, so of two facing stops its own one wins.
func _bay_fit(feature: Node2D) -> float:
	var bay := bay_pose(feature)
	var error := (car.position - bay.origin).rotated(-bay.get_rotation()).abs()
	var turned := absf(angle_difference(bay.get_rotation(), car.rotation))
	if feature.kind == "warehouse":
		# The open bed is loaded equally well from either side.
		if error.x > WAREHOUSE_REACH.x or error.y > WAREHOUSE_REACH.y: return INF
		return error.length() if turned <= WAREHOUSE_ANGLE or turned >= PI - WAREHOUSE_ANGLE else INF
	if turned <= PLATFORM_ANGLE and error.x <= PLATFORM_REACH.x and error.y <= PLATFORM_REACH.y: return error.length()
	if feature.kind == "bus_stop" and turned >= PI - PLATFORM_OPPOSITE_ANGLE \
			and error.x <= PLATFORM_OPPOSITE_REACH.x and error.y <= PLATFORM_OPPOSITE_REACH.y: return 1000.0 + error.length()
	return INF


## The bay to show for the driven vehicle: `{feature, ready}`. A bay the vehicle
## stands in wins; otherwise the nearest one within `BAY_APPROACH`, with a small
## preference for the side of the road the bus is driving on.
func nearby_service_bay() -> Dictionary:
	var result := {"feature": null, "ready": false}
	if not active or not is_instance_valid(car) or not long_body or support != null: return result
	var best := INF
	var nearest := INF
	for feature in world._features:
		if not _serves(feature): continue
		var bay := bay_pose(feature)
		var distance := car.position.distance_to(bay.origin)
		if distance > BAY_APPROACH: continue
		var fit := _bay_fit(feature)
		if fit < best:
			best = fit
			result = {"feature": feature, "ready": true}
		if best < INF: continue
		if bus and absf(angle_difference(bay.get_rotation(), car.rotation)) > PI * 0.5: distance += 40.0
		if distance < nearest:
			nearest = distance
			result.feature = feature
	# Nobody boards or loads across the rails of a level crossing.
	if result.ready and on_rails(): result.ready = false
	return result


## Whether the driven vehicle stands over the rails of a level crossing.
func on_rails() -> bool:
	if not active or not is_instance_valid(car): return false
	return obstacles.crossing_rails.any(func(rail): return Obstacles.depth_in(rail, car.position, car.rotation, long_body) > 0.0)


## The bay and the stop being served, checked after every step and, because the
## child may move or remove either of them then, also while the game is paused.
func refresh_service() -> void:
	if not active or not is_instance_valid(car): return
	_refresh_bay()
	if _at_platform:
		var stop = car.waiting_stop
		if is_instance_valid(stop) and stop in world._features and _serves(stop) and _bay_fit(stop) < INF: return
		_at_platform = false
		world._helpers.cancel_vehicle_visit(car)
		car.waiting_stop = null
		service_road = -1
	elif car.kind == RoadKind.TRUCK and car.waiting_stop != null and not (active_bay_ready and car.waiting_stop == active_bay_feature):
		_leave_ramp()


## Published on a change only, including a bay that was moved.
func _refresh_bay() -> void:
	var bay := nearby_service_bay()
	var feature: Node2D = bay.feature
	var glow: WorldState.ServiceBay = world.world_state.read_service_bay()
	if feature == null:
		if glow == null and active_bay_feature == null: return
	elif glow != null and feature == active_bay_feature and glow.ready == bay.ready \
			and glow.transform == bay_pose(feature) and glow.road == _bay_road(feature) and (glow.road < 0 or glow.road_offset == feature.dock_offset): return
	_show_bay(feature, bay.ready)


## A terminal's bay lies beyond the end of its road, on level ground.
static func _bay_road(feature: Node2D) -> int:
	return -1 if feature.kind == "bus_terminal" else feature.road


## Remembers the bay and hands its glow to the views.
func _show_bay(feature: Node2D, ready: bool) -> void:
	active_bay_feature = feature
	active_bay_ready = ready
	if world == null: return
	var glow: WorldState.ServiceBay = null
	if feature != null:
		glow = WorldState.ServiceBay.new()
		glow.transform = bay_pose(feature)
		glow.road = _bay_road(feature)
		if glow.road >= 0: glow.road_offset = feature.dock_offset
		glow.ready = ready
	world.world_state.publish_service_bay(glow)


## Standing still; on an explicit tap also creeping slowly enough to stop at
## once. A car being guided off the rails is neither.
func can_serve(allow_creeping := false) -> bool:
	if not active or not is_instance_valid(car) or crossings.escaping != null: return false
	var limit := CREEP_SPEED if allow_creeping else STOPPED_EPSILON
	return absf(drive_speed) <= limit and car.speed <= limit


## The platform a bus serves here, or null.
func platform(allow_creeping := false) -> Node2D:
	if not bus or not can_serve(allow_creeping): return null
	return _bay_here()


## The warehouse a truck serves here, or null.
func warehouse(allow_creeping := false) -> Node2D:
	if not can_serve(allow_creeping) or car.kind != RoadKind.TRUCK: return null
	return _bay_here()


func _bay_here() -> Node2D:
	var bay := nearby_service_bay()
	return bay.feature if bay.ready else null


## The calm stop of a creeping vehicle before its doors or cargo.
func _snap_stop() -> void:
	drive_speed = 0.0
	car.speed = 0.0
	_reverse_armed = false


func toggle_doors() -> bool:
	if not active or not bus or not is_instance_valid(car): return false
	if doors_open:
		if world._helpers.bus_walking(car): return false
		_close_doors()
		return true
	if not can_serve(true) or gas_held: return false
	if not obstacles.pose_clear(car.position, car.rotation, support, obstacles.crossing_rails, true): return false
	_snap_stop()
	_show_doors(true)
	car.waiting_stop = platform()
	_at_platform = car.waiting_stop != null
	if _at_platform:
		service_road = car.waiting_stop.road
		car.last_stop = car.waiting_stop
		car.since_stop = 0.0
		world._refresh_wishes()
		world._helpers.arrive_bus(car, car.waiting_stop)
	return true


## Gas with the doors open means "drive on": they shut by themselves, after
## whoever is on the way has finished walking. Brake wins over Gas here too.
func _gas_shuts_doors(delta: float) -> bool:
	if not gas_held or brake_held or reverse_held:
		_gas_while_doors_open = 0.0
		_close_when_boarded = false
		return false
	_gas_while_doors_open += delta
	if _gas_while_doors_open < GAS_CLOSE_SECONDS: return false
	_close_when_boarded = world._helpers.bus_walking(car)
	return not _close_when_boarded


## The driver wants to leave as soon as the current walker is done, so nobody
## else should set off.
func leaving_platform(vehicle: Node2D) -> bool:
	return active and vehicle == car and _close_when_boarded


func _close_doors() -> void:
	if assist_enabled and _at_platform: assist.depart(car.waiting_stop)
	world._helpers.cancel_vehicle_visit(car)
	car.waiting_stop = null
	_at_platform = false
	_gas_while_doors_open = 0.0
	_close_when_boarded = false
	_show_doors(false)


## The door state and its copy on the car, which the views read.
func _show_doors(open: bool) -> void:
	doors_open = open
	if is_instance_valid(car): car.manual_doors_open = open


## Cargo button: starts an exchange at the ramp. After a finished one it goes the
## other way (load, then unload); a running one is left to finish. With nothing to
## move, a creeping truck just rolls on.
func trigger_truck_cargo() -> bool:
	var here := warehouse(true)
	if here == null or gas_held or reverse_held or world._helpers.vehicle_visit_active(car): return false
	if not _start_cargo(here, "unload" if _cargo_last_action == "load" else "load" if _cargo_last_action == "unload" else ""): return false
	_snap_stop()
	return true


func _start_cargo(ramp: Node2D, preferred: String) -> bool:
	var action: String = world._helpers.arrive_truck(car, ramp, preferred)
	# Nothing to move that way: the other direction may still make sense.
	if action.is_empty() and not preferred.is_empty(): action = world._helpers.arrive_truck(car, ramp)
	if action.is_empty(): return false
	car.waiting_stop = ramp
	car.last_stop = ramp
	car.since_stop = 0.0
	_warehouse_served_once = ramp
	_cargo_last_action = action
	return true


## The truck at a ramp after each step: moving ends the exchange, standing makes
## the ramp available and after a moment starts the exchange once per arrival.
func _step_cargo(delta: float, moved: bool) -> void:
	if _warehouse_served_once != null and (not is_instance_valid(_warehouse_served_once)
			or car.position.distance_to(bay_pose(_warehouse_served_once).origin) > CARGO_LEAVE_DISTANCE):
		_warehouse_served_once = null
		_cargo_last_action = ""
	var here := active_bay_feature if active_bay_ready and not moved and drive_speed == 0.0 and car.speed == 0.0 else null
	if here != car.waiting_stop: _leave_ramp()
	if here == null: return
	car.waiting_stop = here
	# Whoever moves the crates by hand does not want them moved back.
	if world._dragged_cargo != null: _warehouse_served_once = here
	if gas_held or brake_held or reverse_held or world._dragged_cargo != null:
		_cargo_still = 0.0
		return
	_cargo_still += delta
	if _cargo_still >= CARGO_AUTO_SECONDS and _warehouse_served_once != here and not world._helpers.vehicle_visit_active(car):
		if not _start_cargo(here, ""): _cargo_still = 0.0 # Nothing to move yet; look again later.


func _leave_ramp() -> void:
	_cargo_still = 0.0
	if car == null or not is_instance_valid(car) or car.waiting_stop == null: return
	if assist_enabled: assist.depart(car.waiting_stop)
	world._helpers.cancel_vehicle_visit(car)
	car.waiting_stop = null


## The speed the held Gas pedal asks for on this surface.
func gas_target() -> float:
	var target := MAX_FORWARD_SPEED * _speed_factor * throttle_share(gas_throttle)
	if car.kind == RoadKind.TRUCK: target *= RoadKind.TRUCK_SPEED / car.MAX_SPEED
	return target


## Longitudinal control. Brake wins over gas. Holding the brake from forward
## speed stops at exactly zero and stays there; only releasing the brake at a
## standstill arms the reverse, and pressing it again (without gas) reverses.
## The assistant's speed limit only ever takes speed away, never from the brake.
func _step_speed(delta: float) -> void:
	var braking := brake_held or reverse_held
	var limit := assist.speed_cap if assist_enabled else INF
	if gas_held and braking:
		_reverse_armed = false
		drive_speed = move_toward(drive_speed, 0.0, BRAKE_DECEL * delta)
	elif gas_held:
		_reverse_armed = false
		var target := minf(gas_target(), limit)
		var rate := ACCEL if drive_speed < target else assist.cap_decel if drive_speed > limit else THROTTLE_DECEL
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
		var before := drive_speed
		drive_speed = move_toward(before, 0.0, COAST_DECEL * delta)
		# The stronger of the two, not their sum.
		if before > limit: drive_speed = minf(drive_speed, move_toward(before, limit, assist.cap_decel * delta))
		if absf(drive_speed) <= STOPPED_EPSILON:
			drive_speed = 0.0
			_reverse_armed = true


## Bottom of Gas still creeps (never zero), top reaches full speed; the
## curve spreads the gentle crawl over the lower part of the pedal.
static func throttle_share(value: float) -> float:
	return lerpf(MIN_THROTTLE_SHARE, 1.0, pow(clampf(value, 0.0, 1.0), THROTTLE_CURVE))


## Central dead-zone plus the progressive curve: full lock still reaches 1. Just outside
## the dead zone the curve sets in from zero, within as much again.
static func curved_steer(value: float) -> float:
	var s := clampf(value, -1.0, 1.0)
	var beyond := absf(s) - STEER_DEAD_ZONE
	if beyond <= 0.0: return 0.0
	return signf(s) * pow(absf(s), STEER_CURVE) * minf(1.0, beyond / STEER_DEAD_ZONE)


static func speed_to_kmh(map_units_per_sec: float) -> float:
	return absf(map_units_per_sec) * KMH_PER_MAP_UNIT


## Whole km/h for the readout; standing still (and garbage) reads zero.
static func display_kmh(map_units_per_sec: float) -> int:
	if not is_finite(map_units_per_sec) or absf(map_units_per_sec) <= STOPPED_EPSILON: return 0
	return roundi(speed_to_kmh(map_units_per_sec) + KMH_ROUNDING_SLACK)


## Top forward speed of a vehicle kind on asphalt (see `_step_speed`).
static func max_forward_speed_for(kind: String) -> float:
	if kind == RoadKind.TRUCK: return MAX_FORWARD_SPEED * (RoadKind.TRUCK_SPEED / RoadCar.MAX_SPEED)
	return MAX_FORWARD_SPEED


func max_forward_speed() -> float:
	return max_forward_speed_for(car.kind if is_instance_valid(car) else "car")


## The actual speed (never the pedal) as a share of the vehicle's own top
## speed; the meadow does not rescale it.
func speedometer_ratio() -> float:
	if not is_finite(drive_speed) or absf(drive_speed) <= STOPPED_EPSILON: return 0.0
	return clampf(absf(drive_speed) / maxf(max_forward_speed(), 1.0), 0.0, 1.0)


func is_reversing() -> bool:
	return is_finite(drive_speed) and drive_speed < -STOPPED_EPSILON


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
		var nearest := clampf(curve.get_closest_offset(point), float(section.start), float(section.end))
		var offsets: Array[float] = [nearest]
		# Only on explicit Play, try either side of an occupied projection.
		# Keep the work per edge independent of its length and the trip out.
		if radius == INF:
			if nearest > section.start: offsets.append(maxf(section.start, nearest - RETURN_STEP))
			if nearest < section.end: offsets.append(minf(section.end, nearest + RETURN_STEP))
		for offset in offsets:
			for direction in [-1, 1]:
				var progress: float = offset - float(section.start) if direction > 0 else float(section.end) - offset
				var at: Dictionary = network.sample_lane(edge_id, direction, progress)
				if at.is_empty(): continue
				var gap: float = point.distance_to(at.position)
				if gap <= radius:
					candidates.append({"gap": gap, "road": int(section.road), "offset": offset, "direction": direction, "position": at.position, "rotation": float(at.direction.angle())})
	candidates.sort_custom(func(a, b): return float(a.gap) < float(b.gap))
	var from_deck := _deck_of(for_car)
	var from_height := from_deck.height if from_deck != null else 0.0
	for candidate in candidates:
		var pose: Vector2 = candidate.position
		var blocked := false
		for node in network.nodes:
			if node.ports.size() > 2 and node.position.distance_to(pose) < 48.0:
				blocked = true
				break
		if blocked: continue
		var deck: Bridges.Support = null
		if obstacles.ready and not obstacles.bridges.is_empty():
			deck = obstacles.bridges.support_at(pose, obstacles.infrastructure.road_height(candidate.road, candidate.offset))
		if absf((deck.height if deck != null else 0.0) - from_height) > LEVEL_REACH: continue
		if obstacles.ready and not obstacles.pose_clear(pose, candidate.rotation, deck, obstacles.crossing_rails, for_car.kind in RoadKind.LONG): continue
		candidate["deck"] = deck
		# Cars, merged crossing blocks (wrapped on closed roads) and trains on
		# the candidate road — `clear_pose` alone cannot see the last two
		# while this car still has no road.
		if traffic.candidate_pose_clear(for_car, int(candidate.road), float(candidate.offset), pose, float(candidate.rotation)): return candidate
	return {}
