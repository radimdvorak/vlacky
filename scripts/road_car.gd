extends Node2D
const RoadKind := preload("res://scripts/road_kind.gd")
const AudioSettings := preload("res://scripts/audio_settings.gd")
## A small car; RoadTraffic owns movement, lane binding and collision checks.
const Art := preload("res://scripts/road_car_art.gd")
const BusArt := preload("res://scripts/bus_art.gd")
const Atlas := preload("res://scripts/vehicle_atlas.gd")
const WashArt := preload("res://scripts/wash_art.gd")
const DriveAudio := preload("res://scripts/free_drive_audio.gd")
const CAR_HORN := preload("res://sounds/effects/car-horn.wav")
## Vehicles whose 2D drawing was skipped while the 3D view culled the map;
## the view calls `redraw_after_cull` on them when the map is shown again.
const CULLED_DRAWS := "road_car_culled_draws"
const HALF_LENGTH := 16.0
const MAX_SPEED := 80.0
const ACCEL := 65.0
const BUS_HALF_LENGTH := 29.0
const STOP_SECONDS := 10.0
var world
var kind := "car"
var seats: Array[Node2D] = []
var dwell_remaining := 0.0
var waiting_stop: Node2D
var last_stop: Node2D
var since_stop := 0.0
var loading_holds := 0
var color := Color("2e86ab")
var road := -1
var offset := 0.0
var direction := 1
var stopped := false
var choice := 0
var edge := -1
var progress := 0.0
var speed := 0.0
## Chosen by the child for this vehicle (see Train.SPEED_STEPS).
var speed_scale := 1.0
var turn: Dictionary = {}
## Junction node the current turn runs through (-1 when not turning). Never
## saved: RoadTraffic sets it when the turn starts and adopt_network
## restores it from the turn's exit road after a reload.
var turn_node := -1
## Place in the traffic's car list during one step; the car search by road edge
## uses it to keep the same tie-break as a scan of the list.
var sim_slot := 0
## Where the traffic's search structures hold the car during one step: its lane (leader index) and
## its cell of the spacing grid. Written again at the start of every step.
var lead_key := -1
var grid_cell := Vector2i.MAX
## Overtaking (0 none, 1 pulling out, 2 alongside, 3 pulling back, 4 backing out).
## Never saved: a loaded car is back in its own lane.
var pass_phase := 0
var pass_leader: Node2D
var pass_clock := 0.0
## 1 in the car's own lane, -1 in the oncoming lane; between while changing lane.
var lane_mix := 1.0
## Extra heading while the car changes lane, so it does not slide sideways.
var lane_yaw := 0.0
var turn_curve: Curve2D
## Speed limits RoadTraffic worked out for the turn on `turn_paces_of` and for the plan with
## `plan_pace_of` as its points. Beside `plan`, not in it: plans are compared. Never saved.
var turn_paces := PackedFloat32Array()
var turn_paces_of: Curve2D
var plan_pace := INF
var plan_pace_of := PackedVector2Array()
var plan: Dictionary = {}
## The exit the child wishes for at the next junction with a choice: {} or {"node", "from",
## "exit"} (see RoadTraffic.way_ahead), plus "taken" once a turn there has begun. Never
## saved, not in Undo, not in the 3D rebuild signature.
var way: Dictionary = {}
var waiting := false
var wait_seconds := 0.0
## Patience rule (never saved): whether the car drives through other vehicles and
## their junction reservations until it is clear (never through a stopped or
## boarding one, or one the child's stop holds), and seconds waited or elapsed.
var impatient := false
var patience_wait := 0.0
## Where the car last got somewhere, the time since it was last looked at, whether
## its patience is on trial and whether the child's stop holds it (never saved,
## see RoadTraffic._weigh_patience).
var patience_from := Vector2.INF
var patience_clock := 0.0
var trying := false
var held := false
## Right of way at a junction (never saved): traffic time when the car, first in
## its lane, started giving way to a car from the right (-1 when it does not), and
## whether the car is held there by the junction rules.
var priority_since := -1.0
var junction_held := false
## Traffic time this car first stood ready as the side-road winner the main road
## lets go (never saved; -1 when it has not). Starts the main road's wait for it.
var won_since := -1.0
## Progress when the traffic began its current substep and that substep's number
## (never saved): drivers judged after this car moved still see where it was.
var step_from := 0.0
var step_lane := -1
var step_serial := -1
## Way the car will turn at the junction that holds it (never saved): -1 left,
## 1 right, 0 straight on or not held. Its blinker shows it while it waits. In Free
## Drive the side the child (or the assistant) is turning to.
var signal_side := 0
## STOP sign ahead (never saved): traffic time the car came to stand at the line
## (-1 while it has not), and whether it has stood there long enough.
var stop_since := -1.0
var stop_done := false
var crossing_retreat := false
## Parking lot and stall (0-2) this car stands on; set only by the player's drop.
var parked_lot: Node2D
var parked_slot := -1
## Parked by itself (and will drive off again), not put there by hand.
var auto_parked := false
## Free Drive (Stage 1, transient, never saved): the child drives this car
## directly off-road; AI traffic treats it as absent. `free_braking` drives
## the brake lights while `free_drive` holds.
var free_drive := false
var free_braking := false
## Doors the child opened in Free Drive (never saved, not in Undo). FreeDrive
## keeps it in step with its own `doors_open`.
var manual_doors_open := false
## How the vehicle the child drives feels (Free Drive only, written by FreeDrive;
## never saved, not in Undo, not in the 3D rebuild signature). Front wheel angle in
## radians, positive to the right; body pitch (positive: nose up), roll (positive:
## leaning left, so outwards in a right turn) and lift in 3D units; and the ground.
const MAX_STEER_VISUAL := 0.44
## The map redraws the turned wheels only in steps this large.
const STEER_STEP := PI / 60.0
var steer_visual := 0.0
var susp_pitch := 0.0
var susp_roll := 0.0
var susp_bounce := 0.0
var surface_kind: StringName = &"asphalt"
## Mud from driving off the road (car_wash.gd): 0 clean, 1 properly muddy. Only a look,
## saved with the vehicle and kept in Undo. The views show it in whole steps, so that they
## repaint and change materials rarely.
const MUD_STEPS := 10
var mud := 0.0
## A wash at the filling station (never saved): how much foam covers the vehicle, how much
## of the glint after it is left, and the clock that moves both.
var foam := 0.0
var shine := 0.0
var wash_clock := 0.0
## Road pose saved when Free Drive started (or left the car in the meadow);
## empty for a car that never free-drove. Never saved itself.
var last_road_state: Dictionary = {}
## The raised road deck Free Drive drives or left this unbound car on, for the
## 3D height. Only a live support can supply a deck hint to the world file.
var support_road := -1
var support_offset := 0.0
var support_at := Vector2.INF
var _visual: Array = []
var _horn := AudioSettings.sfx_player()
# The planned junction turn as a curve, rebuilt only when the plan changes.
var _plan_curve: Curve2D
var _plan_points := PackedVector2Array()


func _init() -> void: add_child(_horn)


func _ready() -> void:
	z_index = 1  # Under railway bridges (2), above the road and ordinary rails.
	_horn.stream = CAR_HORN
	_horn.volume_db = -10
	_horn.pitch_scale = 0.97 + color.g * 0.06
	# A bus seats two passengers; a car two smaller ones, upright whatever its heading.
	var slots := [-12, 12] if kind == "bus" else [-7, 5]
	if kind == RoadKind.TRUCK: slots = RoadKind.BED_SLOTS
	for x in slots:
		var seat := Seat.new()
		seat.position = Vector2(x, 0)
		seat.scale = Vector2.ONE * (0.65 if kind == "bus" else 0.44 if kind == RoadKind.TRUCK else 0.42)
		add_child(seat)
		seats.append(seat)


func _process(_delta: float) -> void:
	align_seats()


func align_seats() -> void:
	# Crates turn with the bed. Passengers stay upright on the map.
	if kind == RoadKind.TRUCK: return
	# On a straight road they already are; setting a rotation again would still move the seat's node.
	var upright := -rotation
	for seat in seats:
		if seat.rotation != upright: seat.rotation = upright


func body_half_length() -> float:
	return BUS_HALF_LENGTH if kind in RoadKind.LONG else HALF_LENGTH


func can_board() -> bool:
	if kind == RoadKind.TRUCK:
		# In Free Drive only while it stands at a warehouse ramp.
		if free_drive: return _served_by_driver()
		return (stopped or world.simulation_paused or speed == 0.0) and not world._traffic.on_crossing(self)
	if free_drive: return kind == "bus" and _served_by_driver()
	return (turn.is_empty() or turn.get("terminal", false)) and (world.simulation_paused or stopped or dwell_remaining > 0 or speed < 0.01) and not world._traffic.on_crossing(self)


## Standing at a stop or ramp in Free Drive, off the rails. The driven vehicle has
## no road, so `RoadTraffic.on_crossing` cannot see it.
func _served_by_driver() -> bool:
	return is_instance_valid(waiting_stop) and speed == 0.0 and not world._free_drive.on_rails()


func empty_seat_at(point: Vector2, radius: float, crate := false) -> Node2D:
	if crate != (kind == RoadKind.TRUCK) or not can_board(): return null
	var result: Node2D
	for seat in seats:
		var distance := point.distance_to(seat.global_position)
		if seat.load_item == null and distance <= radius:
			radius = distance
			result = seat
	return result


func hold_for_loading() -> void:
	loading_holds += 1


func release_loading() -> void:
	loading_holds = maxi(0, loading_holds - 1)


func live_support() -> bool:
	return road < 0 and support_road >= 0 and position.distance_squared_to(support_at) < 1.0


func honk() -> void:
	if _horn.playing: return
	if kind != "car" and _horn.stream == CAR_HORN:
		var own: AudioStream = DriveAudio.horn(kind)
		if own != null:
			_horn.stream = own
			_horn.volume_db = -11
	_horn.play()


func capture_motion() -> Dictionary:
	return {"kind": kind, "road": road, "offset": offset, "direction": direction, "stopped": stopped, "choice": choice,
		"position": position, "rotation": rotation, "color": color, "turn": turn.duplicate(true), "speed_scale": speed_scale,
		"support_road": support_road, "support_offset": support_offset, "support_at": support_at, "mud": mud}


func restore_motion(state: Dictionary) -> void:
	kind = state.get("kind", "car")
	dwell_remaining = 0
	waiting_stop = null
	last_stop = null
	loading_holds = 0
	road = state.road
	offset = state.offset
	direction = state.direction
	speed_scale = clampf(float(state.get("speed_scale", 1.0)), 0.5, 2.0)
	stopped = state.stopped
	choice = state.choice
	position = state.position
	rotation = state.rotation
	color = state.color
	turn = state.turn.duplicate(true)
	turn_node = -1
	turn_curve = curve_from(turn.points) if not turn.is_empty() else null
	plan = {}
	way = {}
	pass_phase = 0
	pass_leader = null
	lane_mix = 1.0
	lane_yaw = 0.0
	speed = 0
	waiting = false
	wait_seconds = 0
	impatient = false
	patience_wait = 0.0
	patience_from = Vector2.INF
	patience_clock = 0.0
	trying = false
	held = false
	priority_since = -1.0
	won_since = -1.0
	junction_held = false
	signal_side = 0
	stop_since = -1.0
	stop_done = false
	crossing_retreat = false
	free_drive = false
	free_braking = false
	manual_doors_open = false
	clear_feel()
	last_road_state = {}
	support_road = state.get("support_road", -1)
	support_offset = state.get("support_offset", 0.0)
	support_at = state.get("support_at", Vector2.INF)
	mud = clampf(float(state.get("mud", 0.0)), 0.0, 1.0)
	foam = 0.0
	shine = 0.0
	_visual = []
	refresh_visual()


static func curve_from(points: PackedVector2Array) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 1
	for i in range(0, points.size(), 3):
		curve.add_point(points[i], points[i - 1] - points[i] if i > 0 else Vector2.ZERO, points[i + 1] - points[i] if i + 1 < points.size() else Vector2.ZERO)
	return curve


func pose() -> void:
	if road < 0: return
	if not turn.is_empty():
		var at := turn_curve.sample_baked_with_rotation(turn.distance)
		position = at.origin
		rotation = at.get_rotation()
	else:
		var network = world._roads.network
		if edge < 0 or edge >= network.edges.size() or (direction != 1 and direction != -1): return
		var frame: Transform2D = network.lane_frame(edge, direction, progress)
		position = frame.origin
		rotation = frame.x.angle()
		if lane_mix != 1.0:
			position -= Vector2(-frame.x.y, frame.x.x) * network.LANE_OFFSET * (1.0 - lane_mix)
			rotation += lane_yaw
		var segment: Dictionary = network.edges[edge]
		road = segment.road
		offset = segment.start + progress if direction > 0 else segment.end - progress
	align_seats()


## Heading (radians) the car will have `distance` units further along its
## path: along its lane, then through the turn it has planned at the next
## junction. Read-only; lets a camera swing into a bend before the car does.
func heading_ahead(distance: float) -> float:
	if road < 0 or distance <= 0.0: return global_rotation
	if not turn.is_empty():
		var length := turn_curve.get_baked_length()
		return _heading_in(turn_curve, minf(turn.distance + distance, length))
	var network = world._roads.network
	if edge < 0 or edge >= network.edges.size(): return global_rotation
	var lane_end: float = network.edges[edge].length
	if plan.is_empty() or plan.points.is_empty():
		return _lane_heading(network, progress + distance, lane_end)
	# The turn starts where the plan's first point lies on this lane.
	var to_turn := position.distance_to(plan.points[0])
	if distance <= to_turn: return _lane_heading(network, progress + distance, lane_end)
	if plan.points != _plan_points:
		_plan_points = plan.points
		_plan_curve = curve_from(plan.points)
	return _heading_in(_plan_curve, minf(distance - to_turn, _plan_curve.get_baked_length()))


func _lane_heading(network, at: float, lane_end: float) -> float:
	var lane: Dictionary = network.sample_lane(edge, direction, minf(at, lane_end))
	return lane.direction.angle() + _parent_turn() if not lane.is_empty() else global_rotation


func _heading_in(curve: Curve2D, at: float) -> float:
	# Curves and lanes lie in the parent's space, like `position`.
	return curve.sample_baked_with_rotation(at).get_rotation() + _parent_turn()


func _parent_turn() -> float:
	return global_rotation - rotation


## Blinker period (seconds of road time) and the share of it the lamp is lit.
const BLINK_PERIOD := 0.8
const BLINK_ON := 0.55


## Brake lights: standing still or held at a junction to give way. In Free
## Drive the pedal the child holds decides instead.
func braking() -> bool:
	if free_drive: return free_braking
	return (stopped or waiting or dwell_remaining > 0 or junction_held) and parked_lot == null


## Whether the bus doors stand open for the views: at a stop or while a figure
## boards; in Free Drive the child's door button decides.
func doors_open() -> bool:
	if kind != "bus": return false
	if free_drive: return manual_doors_open
	return dwell_remaining > 0.0 or loading_holds > 0


## Side whose blinker is lit at this moment (-1 left, 1 right, 0 none). Blinks
## only while the car is held at a junction and will turn there; in Free Drive
## where a driver would signal (see `free_drive_signals.gd`).
func blinker_lit() -> int:
	if signal_side == 0: return 0
	if not free_drive and (not junction_held or parked_lot != null or stopped): return 0
	return signal_side if fposmod(world._traffic.sim_time(), BLINK_PERIOD) < BLINK_PERIOD * BLINK_ON else 0


## Back to a plain vehicle: wheels straight, body level, no blinker.
func clear_feel() -> void:
	steer_visual = 0.0
	susp_pitch = 0.0
	susp_roll = 0.0
	susp_bounce = 0.0
	surface_kind = &"asphalt"
	signal_side = 0


## The front wheel angle as the map draws it, in whole steps.
func steer_step() -> int:
	return roundi(steer_visual / STEER_STEP) if free_drive else 0


## The mud as the views draw it: 0 clean to MUD_STEPS.
func mud_step() -> int:
	return roundi(mud * MUD_STEPS)


func refresh_visual() -> void:
	# Rotation belongs to the signature only for a car standing by itself:
	# a free-driving car is always `stopped`, and including its turning
	# heading would queue a 2D redraw every frame of the drive.
	var mud_now := mud_step() if mud > 0.0 else 0
	var state := [kind, color, stopped, waiting, dwell_remaining, world._evening, rotation if stopped and not free_drive else 0.0, parked_lot != null, junction_held, blinker_lit() if signal_side != 0 else 0, free_braking if free_drive else false, steer_step() if free_drive else 0, mud_now, mud_now > 0 and world._season == "winter"]
	if state != _visual:
		_visual = state
		if not _skip_culled_drawing(): queue_redraw()


## In 3D the vehicle keeps driving but the window culls the map: its 2D picture would only
## redraw the shared vehicle sheet off screen. Queues the vehicle for the return.
func _skip_culled_drawing() -> bool:
	if not is_inside_tree() or get_viewport().canvas_cull_mask & visibility_layer != 0: return false
	add_to_group(CULLED_DRAWS)
	return true


## One up-to-date redraw of a vehicle whose drawing was skipped in 3D.
func redraw_after_cull() -> void:
	remove_from_group(CULLED_DRAWS)
	queue_redraw()


func _draw() -> void:
	# Also for the redraws asked outside `refresh_visual` (season, evening, drag).
	if _skip_culled_drawing():
		Art.skipped_draws += 1
		return
	Art.drawn += 1
	var atlas := Atlas.find(self)
	var lights: bool = world._evening and parked_lot == null  # Parked cars switch off.
	var brake := braking()
	var winter: bool = kind == RoadKind.TRUCK and world._season == "winter"
	# Only the driven vehicle ever turns its wheels, so the atlas keeps no such pictures.
	var steer := steer_step() * STEER_STEP
	var cached: bool = steer == 0.0 and atlas != null and atlas.paint(self, kind, color, brake, lights, winter)
	if not cached:
		material = null  # The atlas leaves its own premultiplied one here.
		if kind == RoadKind.TRUCK: Art.draw_truck(self, color, winter, brake, lights, steer)
		elif kind == "bus": BusArt.draw_bus(self, color, brake, lights, steer)
		else: Art.draw_car(self, color, brake, lights, false, steer)
	if mud_step() > 0: WashArt.draw_mud(self, kind, mud_step(), world._season == "winter")
	var blinker := blinker_lit()
	if blinker != 0: Art.draw_blinker(self, blinker, kind in RoadKind.LONG, cached)
	if lights:
		draw_set_transform(Vector2(12, 0) if kind in RoadKind.LONG else Vector2.ZERO)
		Art.draw_beams(self, cached)
		draw_set_transform(Vector2.ZERO)
	if dwell_remaining > 0:
		draw_set_transform(Vector2.ZERO, -rotation)
		draw_circle(Vector2(0, -30), 10, Color("fff6df"))
		draw_arc(Vector2(0, -30), 7, -PI * 0.5, -PI * 0.5 + maxf(0.01, TAU * dwell_remaining / STOP_SECONDS), 24, Color("6b9970"), 4, true)
	if stopped and parked_lot == null:
		draw_set_transform(Vector2.ZERO, -rotation)
		draw_circle(Vector2(0, -22), 7, Color("fff6df"))
		for x in [-2, 2]: draw_line(Vector2(x, -25), Vector2(x, -19), Color("61715b"), 2, true)


class Seat extends Node2D:
	var load_item: Node2D
