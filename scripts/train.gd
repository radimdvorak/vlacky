extends Node2D
const AudioSettings := preload("res://scripts/audio_settings.gd")
const TrainArt := preload("res://scripts/train_art.gd")
## Vláček na jedné trati: lokomotiva a 0–3 vagony s nákladem.
## Na otevřené trati dojede na konec a čeká na dítě; ťuknutí na lokomotivu volí směr.
## Na uzavřeném okruhu jezdí pořád dokola.

signal puff(pos: Vector2)
## Sent when a standing train starts moving again (not while it drives on).
signal departed

const CAR_SPACING := 64.0
const MAX_SPEED := 150.0
const ACCEL := 90.0
## Trains whose waiting bubble was skipped while the window culled the 2D world (3D);
## the view calls `redraw_after_cull` on them when the map is shown again.
const CULLED_INDICATORS := "train_culled_indicators"
## Speed levels a child picks for one vehicle; 1.0 is the original pace.
const SPEED_STEPS := [0.5, 0.75, 1.0, 1.5, 2.0]
const SPEED_NAMES := ["Velmi pomalu", "Pomalu", "Normálně", "Rychle", "Velmi rychle"]
const MAX_WAGONS := 3
const STATION_WAIT_SECONDS := 10.0
## Longest look ahead any crossing, bridge or road rule asks of a formation.
const ROUTE_REACH := 250.0
const RailNetwork := preload("res://scripts/rail_network.gd")
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const SmokeVariants := preload("res://scripts/smoke_variants.gd")

var track  # Track (bez typu, ať se skripty navzájem necyklí)
var color := Color.RED
var cars: Array[Node2D] = []
var stopped := false
var station_offset := -1.0
var station_offsets: Array[float] = []
var _last_station := -1.0
var network
var _route_choices: Dictionary = {}
var facing := 1.0
var editing := false

var _head := 0.0       # vzdálenost lokomotivy od začátku trati
var _dir := 1.0
var _speed := 0.0
var speed_scale := 1.0
## Drives on by itself: waits ten seconds at a station and at the end of the
## track, then goes on. A stop by hand stays until the child sends it off again.
var auto_drive := false
## Waiting at the end of the track for the automatic restart.
var _end_waiting := false
var _puff_timer := 0.0
## Throttle of the automatic switch query (the network query itself is
## the shared one the 3D arrows use; this train asks about 10x/s).
var _switch_clock := 0.0
var _length := 0.0
var _min_head := 0.0
var _max_head := 0.0
var _car_spacing := CAR_SPACING
var _station_armed := true
var _loading_holds := 0
var _stations: Array = []
var _waiting_station: Node2D
var _departure_remaining := -1.0
var _wait_indicator := Node2D.new()
## Engine shed the whole formation has driven into (cars inside are hidden), or null.
var garage: Node2D
var _horn := AudioSettings.sfx_player()
# Vehicle locations and the route ahead for one formation state and frame,
# shared by crossings, bridges, road traffic and views instead of re-walking.
var _locations: Array = []
var _locations_key: Array = []
var _route: Array = []
var _route_key: Array = []
var _held_before_road_crossings: Array = []
## Held by a railway signal (red aspect or the queue behind a held
## train): standing, but not the child's stop (`stopped` stays false,
## so the train starts again by itself when the limit clears). The
## signal uid is the evaluator's (rail_signals.gd); -1 when not held.
var signal_held := false
var _held_signal_uid := -1


func setup(t, c: Color, wagons_override := -1) -> void:
	track = t
	color = c
	_length = track.length()
	var wagons := clampi(int((_length - 120.0) / CAR_SPACING), 0, MAX_WAGONS)
	if track.closed:
		wagons = clampi(int((_length - CAR_SPACING * 1.5) / CAR_SPACING), 0, MAX_WAGONS)
	if wagons_override >= 0:
		wagons = clampi(wagons_override, 0, MAX_WAGONS)

	var loco := Car.new()
	loco.is_loco = true
	loco.color = color
	cars.append(loco)
	for i in wagons:
		var wagon := Car.new()
		wagon.color = color.lightened(0.35)
		cars.append(wagon)
	# lokomotiva vepředu, kreslí se nad vagony
	for i in range(cars.size() - 1, -1, -1):
		add_child(cars[i])

	_min_head = 0.0 if track.closed else (cars.size() - 1) * CAR_SPACING
	_max_head = _length
	_update_network_bounds()
	_head = _min_head
	_place_cars()

	z_index = 5


func _ready() -> void:
	# Indikace patří nad celý svět, včetně právě nesené bedny (z = 36).
	_wait_indicator.z_as_relative = false
	_wait_indicator.z_index = 100
	_wait_indicator.draw.connect(_draw_wait_indicator)
	add_child(_wait_indicator)
	_horn.stream = preload("res://sounds/horn.wav")
	_horn.volume_db = -4.0
	_horn.max_polyphony = 2
	add_child(_horn)
	# vozy "vyskočí" na koleje
	for car in cars:
		car.scale = Vector2.ZERO
		create_tween().tween_property(car, "scale", Vector2.ONE, 0.35) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func tap_direction_at(point: Vector2) -> float:
	var loco := cars[0]
	var distance := point.distance_squared_to(loco.global_position)
	for car in cars.slice(1):
		if point.distance_squared_to(car.global_position) < distance:
			return 0.0  # Ťuknutí na vagon dál pouze houká a rozjíždí v dosavadním směru.
	# Nepoužívat inverzi transformace: při vstupní animaci má vůz i nulovou velikost.
	var along := (point - loco.global_position).dot(Vector2.RIGHT.rotated(global_rotation + loco.rotation))
	return 0.0 if absf(along) < 0.001 else (facing if along > 0 else -facing)


func honk(direction := 0.0) -> void:
	if direction != 0.0 and direction != _dir:
		_dir = direction
		_speed = 0.0
	set_stopped(false)
	_horn.play()
	var loco := cars[0]
	var tween := create_tween()
	tween.tween_property(loco, "scale", Vector2(1.25, 1.25), 0.12)
	tween.tween_property(loco, "scale", Vector2.ONE, 0.25)
	for k in 4:
		puff.emit(loco.to_global(Vector2(14, 0)) + Vector2(randf_range(-6, 6), randf_range(-6, 6)))


func set_stopped(value: bool) -> void:
	var was_standing := stopped
	# The held-before list describes the previous position and direction;
	# park_at, restore_motion and rebind_track all funnel through here, so no
	# traffic step can read a stale gate state before the next train step.
	_held_before_road_crossings.clear()
	signal_held = false
	_held_signal_uid = -1
	_clear_station_wait()
	stopped = value
	if stopped:
		_speed = 0.0
	if was_standing and not value: departed.emit()
	if not cars.is_empty():
		cars[0].stopped = stopped or editing
		cars[0].queue_redraw()
	_wait_indicator.queue_redraw()


func configure_stations(stations: Array) -> void:
	_stations = stations
	if _waiting_station == null:
		return
	if not is_instance_valid(_waiting_station) or _waiting_station not in _stations:
		_clear_station_wait()
	elif absf(_waiting_station.stop_offset_for(self) - _head) > 0.1:
		_clear_station_wait()
	else:
		_sync_station_mode()


func _clear_station_wait() -> void:
	_waiting_station = null
	_end_waiting = false
	_departure_remaining = -1.0
	if not cars.is_empty():
		cars[0].timed_wait = false
		cars[0].queue_redraw()
	_wait_indicator.queue_redraw()


func _sync_station_mode() -> void:
	var timed: bool = _waiting_station.automatic_departure or auto_drive
	if cars[0].timed_wait == timed:
		return
	if timed:
		if _departure_remaining < 0.0:
			_departure_remaining = STATION_WAIT_SECONDS
	else:
		_departure_remaining = -1.0
	cars[0].timed_wait = _departure_remaining >= 0.0
	cars[0].queue_redraw()
	_wait_indicator.queue_redraw()


func _arrive_at_station() -> void:
	set_stopped(true)
	for station in _stations:
		if is_equal_approx(station.stop_offset_for(self), _head):
			_waiting_station = station
			_sync_station_mode()
			break
	# Helpers on the platform see the train in.
	if is_instance_valid(_waiting_station) and network != null:
		var helpers = network.world.get("_helpers")
		if helpers != null: helpers.arrive(self, _waiting_station)


func park_at(offset: float) -> void:
	_update_network_bounds()
	# With switches present a legal formation may straddle an inner switch
	# past the nominal single-track limit; the walk below pulls a tail that
	# overflows its route back instead of clamping the head to that limit.
	if track.closed:
		_head = fposmod(offset, _length)
	elif network != null and not network.world._switches.is_empty():
		_head = clampf(offset, 0, _length)
	else:
		_head = clampf(offset, _min_head, _max_head)
	if network != null and not network.world._switches.is_empty():
		var tail: Dictionary = network.walk(track, _head, -car_span() * facing, _route_choices)
		if tail.overflow > 0.001:
			_head = clampf(_head + tail.overflow * facing, 0, _length)
	_dir = -1.0 if not track.closed and is_equal_approx(_head, _max_head) else 1.0
	_station_armed = false
	set_stopped(true)
	_place_cars()


func set_station_offset(offset: float) -> void:
	station_offsets.clear()
	if not is_equal_approx(station_offset, offset):
		station_offset = offset
		# Stanice právě položená pod čekající vlak nesmí znovu zachytit jeho odjezd.
		_station_armed = not (is_stopped() and is_equal_approx(_head, offset))


func set_station_offsets(offsets: Array[float]) -> void:
	station_offsets = offsets
	if station_offset not in offsets:
		station_offset = offsets[0] if not offsets.is_empty() else -1.0
	if is_stopped():
		for offset in offsets:
			if absf(offset - _head) < 0.1:
				_last_station = offset
				_station_armed = false


func is_stopped() -> bool:
	return stopped or editing or _loading_holds > 0


func hold_for_edit(value: bool) -> void:
	editing = value
	cars[0].stopped = stopped or editing
	cars[0].queue_redraw()


func rebind_track(value: Node2D, offset: float, reversed: bool) -> void:
	track = value
	_length = track.length()
	_route_choices.clear()
	if reversed:
		facing = -facing
		_dir = -_dir
	# I nově vložená souprava přežije zpět na původní kratší úseky celá.
	_car_spacing = CAR_SPACING if track.closed else minf(CAR_SPACING, _length / maxi(1, cars.size() - 1))
	var span := car_span()
	_min_head = span if not track.closed and facing > 0.0 else 0.0
	_max_head = _length - span if not track.closed and facing < 0.0 else _length
	_update_network_bounds()
	_head = fposmod(offset, _length) if track.closed else clampf(offset, _min_head, _max_head)
	if not track.closed:
		if _dir > 0.0 and is_equal_approx(_head, _max_head):
			_dir = -1.0
		elif _dir < 0.0 and is_equal_approx(_head, _min_head):
			_dir = 1.0
	_station_armed = false
	set_stopped(true)
	_place_cars()


func car_span() -> float:
	return (cars.size() - 1) * _car_spacing


func capture_motion() -> Dictionary:
	return {"track": track, "head": _head, "length": _length, "low": _min_head, "high": _max_head,
		"facing": facing, "direction": _dir, "speed": _speed, "stopped": stopped,
		"choices": _route_choices.duplicate(true), "armed": _station_armed, "last": _last_station,
		"waiting": _waiting_station, "remaining": _departure_remaining, "garage": garage}


func restore_motion(state: Dictionary, parked := false) -> void:
	track = state.track
	garage = state.get("garage")
	_head = state.head
	_length = state.length
	_min_head = state.low
	_max_head = state.high
	facing = state.facing
	_dir = state.direction
	_route_choices = state.choices.duplicate(true)
	set_stopped(parked or state.stopped)
	_speed = 0.0 if parked else state.speed
	_station_armed = state.armed
	_last_station = state.last
	if not parked:
		_waiting_station = state.waiting
		_departure_remaining = state.remaining
		cars[0].timed_wait = _departure_remaining >= 0.0
		cars[0].queue_redraw()
	_place_cars()
	_wait_indicator.queue_redraw()


func restore_parked(offset: float, orientation: float, direction: float, spacing: float) -> void:
	facing = orientation
	_car_spacing = spacing
	_min_head = car_span() if not track.closed and facing > 0.0 else 0.0
	_max_head = _length - car_span() if not track.closed and facing < 0.0 else _length
	_update_network_bounds()
	park_at(offset)
	_dir = direction
	if not track.closed and _max_head > _min_head + 0.001:
		if is_equal_approx(_head, _max_head):
			_dir = -1.0
		elif is_equal_approx(_head, _min_head):
			_dir = 1.0


## Reverses the direction of travel; a standing train keeps waiting for its start.
func turn_around() -> void:
	_clear_station_wait()
	signal_held = false
	_held_signal_uid = -1
	_held_before_road_crossings.clear()
	_speed = 0.0
	_dir = -_dir
	_station_armed = true
	_wait_indicator.queue_redraw()


func hold_for_loading() -> void:
	_loading_holds += 1
	_speed = 0.0


func release_loading() -> void:
	_loading_holds = maxi(0, _loading_holds - 1)


func empty_wagon_at(pos: Vector2, radius: float) -> Node2D:
	if not is_stopped():
		return null
	var nearest: Node2D = null
	var best := radius
	for i in range(1, cars.size()):
		var car := cars[i]
		var distance := car.global_position.distance_to(pos)
		if car.load_item == null and distance <= best:
			nearest = car
			best = distance
	return nearest


func hit_test(pos: Vector2, radius: float) -> bool:
	for car in cars:
		if car.visible and car.global_position.distance_to(pos) < radius:
			return true
	return false


func fade_out() -> void:
	set_process(false)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.6)
	tween.tween_callback(queue_free)


func _process(delta: float) -> void:
	Probe.begin("train.process")
	_run_process(delta)
	Probe.end()


func _run_process(delta: float) -> void:
	if network != null and network.world.simulation_paused: return
	if editing or _loading_holds > 0:
		return
	if stopped:
		if is_instance_valid(_waiting_station): _sync_station_mode()
		if _departure_remaining >= 0.0 and (is_instance_valid(_waiting_station) or _end_waiting):
			_maybe_flip_switch(delta)
			_departure_remaining = maxf(0.0, _departure_remaining - delta)
			_wait_indicator.queue_redraw()
			if _departure_remaining <= 0.0:
				set_stopped(false)
		return
	if signal_held:
		# Held at a signal: stand until the evaluator's limit clears
		# (or its stop point moves ahead of us, e.g. the queued leader
		# drove off), then drive on by itself in this same frame.
		var held_signals = network.world.get("_rail_signals") if network != null else null
		var held_decision: Dictionary = held_signals.limit_for(self) if held_signals != null else {}
		if held_decision.is_empty() or held_signals.live_distance(self, held_decision) > 2.0:
			signal_held = false
			_held_signal_uid = -1
		else:
			_speed = 0.0
			return
	_speed = move_toward(_speed, MAX_SPEED * speed_scale, ACCEL * delta)
	# Before the crossing limit, so this frame's movement and limit
	# already follow the route the flip chose.
	_maybe_flip_switch(delta)
	if network != null and network.world._traffic != null:
		var limit: float = network.world._traffic.train_crossing_limit(self, _held_before_road_crossings)
		if limit >= 0: _speed = minf(_speed, limit / maxf(delta, 0.0001))
	# A railway signal limit of the same kind (rail_signals.gd): brake
	# smoothly to the stop point like before a station. The decision
	# is cached at ~10x/s by the evaluator; the distance to the stop
	# point is recomputed live so the arrival never overshoots.
	if network != null and (garage == null or leaving_shed()):
		var signals = network.world.get("_rail_signals")
		if signals != null:
			var decision: Dictionary = signals.limit_for(self)
			if not decision.is_empty():
				var stop_distance: float = signals.live_distance(self, decision)
				if stop_distance >= 0.0:
					_speed = minf(_speed, sqrt(2.0 * ACCEL * stop_distance) + 8.0)
					if _speed * delta >= stop_distance:
						_arrive_at_signal_stop(decision, stop_distance)
						return
	if garage != null and (not is_instance_valid(garage) or garage not in network.world._depots):
		garage = null
		_place_cars()
	_check_garage_entry()
	if garage != null:
		_drive_garage(delta)
		return
	var gate := _gate_ahead()
	if not gate.is_empty():
		_speed = minf(_speed, sqrt(2.0 * ACCEL * gate.distance) + 8.0)
		if _speed * delta >= gate.distance:
			# A closed shed door, or wagons that cannot go in, hold the train here.
			network.enter_switches(self, gate.distance)
			_head = gate.offset
			_speed = 0.0
			set_stopped(true)
			_place_cars()
			return
	var station_distance := _distance_to_station()
	if station_distance >= 0.0:
		_speed = minf(_speed, sqrt(2.0 * ACCEL * station_distance) + 8.0)
	if station_distance >= 0.0 and _speed * delta >= station_distance:
		var stop := station_offset
		if network == null or network.reach_stop(self, stop, station_distance):
			_head = stop
			station_offset = stop
			_last_station = stop
			_station_armed = false
			_arrive_at_station()
	elif network != null and not network.world._switches.is_empty():
		network.move_head(self, _dir * _speed * delta)
	elif track.closed:
		_head = fposmod(_head + _dir * _speed * delta, _length)
	else:
		# brzdění před koncem trati: v = sqrt(2·a·s)
		var end := _max_head if _dir > 0.0 else _min_head
		var remaining := absf(end - _head)
		_speed = minf(_speed, sqrt(2.0 * ACCEL * remaining) + 8.0)
		_head += _dir * _speed * delta
		if (_dir > 0.0 and _head >= end) or (_dir < 0.0 and _head <= end):
			_head = end
			arrive_at_end()
	_place_cars()

	# pára z komína, víc když jede rychle (u variant A/B/C ji kreslí sdílený pool ve smoke.gd i 3D)
	if not SmokeVariants.is_variant() and _speed > 30.0:
		_puff_timer -= delta * _speed / MAX_SPEED
		if _puff_timer <= 0.0:
			_puff_timer = 0.28
			puff.emit(cars[0].to_global(Vector2(14, 0)))


## Nearest depot door limit ahead, as {offset, distance}; empty when there is none.
## Offsets of the leading and trailing vehicle in the direction of travel.
## Puts the stopped formation inside the shed, ready to drive out again.
func enter_garage(depot: Node2D) -> void:
	garage = depot
	_speed = 0.0
	_dir = -depot.inward()
	var rear: float = depot.door_offset + depot.inward() * depot.INSIDE
	# The car that trails when driving in sits at the rear depth.
	_head = rear + car_span() * facing if is_equal_approx(facing, depot.inward()) else rear
	set_stopped(true)
	_place_cars()


func front_offset() -> float:
	return _head if is_equal_approx(_dir, facing) else _head - car_span() * facing


func rear_offset() -> float:
	return _head - car_span() * facing if is_equal_approx(_dir, facing) else _head


## A leaving train whose leading vehicle is already outside the
## shed door: from here a signal ahead governs it like any other
## train (the evaluator reads the same state for its subjects).
func leaving_shed() -> bool:
	if garage == null or not is_instance_valid(garage): return false
	if is_equal_approx(_dir, garage.inward()): return false
	var locations: Array = car_locations()
	if locations.is_empty(): return false
	var front: Dictionary = locations[0 if _dir == facing else locations.size() - 1]
	return garage.depth_of(float(front.offset)) < 0.0


func _check_garage_entry() -> void:
	if garage != null or network == null: return
	for depot in network.world._depots:
		if depot.track == track and depot.depth_of(front_offset()) >= 0.0:
			garage = depot
			return


## Slides the whole formation into the shed (or out of it), past the track end
## when needed: cars beyond the door are hidden, so nothing shows the overrun.
func _drive_garage(delta: float) -> void:
	var inward: float = garage.inward()
	var moving_in := is_equal_approx(_dir, inward)
	var remaining := INF
	if moving_in:
		remaining = garage.INSIDE - garage.depth_of(rear_offset())
		if remaining <= 0.0:
			_speed = 0.0
			_dir = -inward
			set_stopped(true)
			_place_cars()
			return
	else:
		if garage.depth_of(rear_offset()) < -garage.EXIT_CLEAR:
			garage = null
			_update_network_bounds()
			_place_cars()
			return
		if garage.barrier < 0.9:
			remaining = garage.depth_of(front_offset()) - garage.FRONT_STOP
			if remaining <= 0.0:
				_speed = 0.0
				set_stopped(true)
				_place_cars()
				return
	if remaining < INF: _speed = minf(_speed, sqrt(2.0 * ACCEL * maxf(remaining, 0.0)) + 8.0)
	_head += _dir * minf(_speed * delta, maxf(remaining, 0.0) if remaining < INF else INF)
	_place_cars()


## Throttled automatic switch flip (see RailNetwork.auto_flip_for):
## only a self-driving train, running or in its automatic timed wait,
## asks the network about 10x/s instead of scanning every frame.
func _maybe_flip_switch(delta: float) -> void:
	_switch_clock -= delta
	if _switch_clock > 0.0: return
	_switch_clock = 0.1
	if network != null and auto_drive:
		network.auto_flip_for(self)


func _gate_ahead() -> Dictionary:
	if network == null or network.world._depots.is_empty(): return {}
	var result := {}
	for depot in network.world._depots:
		var limit: float = depot.gate_limit(self)
		if limit < 0.0: continue
		var ahead := (limit - _head) * _dir
		if ahead >= -0.01 and (result.is_empty() or ahead < result.distance): result = {"offset": limit, "distance": maxf(0.0, ahead)}
	return result


func arrive_at_end() -> void:
	_speed = 0.0
	_dir = -_dir
	set_stopped(true)
	# An automatic train rests a little and turns back by itself.
	if auto_drive and not cars.is_empty():
		_end_waiting = true
		_departure_remaining = STATION_WAIT_SECONDS
		cars[0].timed_wait = true
		cars[0].queue_redraw()
		_wait_indicator.queue_redraw()


## Switches driving by itself on or off. Switching on sends a standing train off
## with a toot; switching off leaves it where it is and ends any automatic wait.
func set_auto_drive(value: bool) -> void:
	if value == auto_drive: return
	auto_drive = value
	if not cars.is_empty():
		cars[0].auto_mark = value
		cars[0].queue_redraw()
	if value:
		if is_stopped() and _loading_holds == 0 and not editing and garage == null: honk()
		return
	if _end_waiting:
		_end_waiting = false
		_departure_remaining = -1.0
	if is_instance_valid(_waiting_station): _sync_station_mode()
	elif not cars.is_empty():
		cars[0].timed_wait = false
		cars[0].queue_redraw()
	_wait_indicator.queue_redraw()


## The last bit to a signal stop point `distance` ahead of the leading
## vehicle: snap there (through switches like a station stop) and
## wait as held — not `stopped`, so the train starts by itself.
func _arrive_at_signal_stop(decision: Dictionary, distance: float) -> void:
	if garage != null:
		# Leaving a shed at the track end: the locomotive may still be
		# past the end inside the shed, where neither the end clamp nor
		# move_head is the shed's movement — step like _drive_garage.
		_head += _dir * distance
	elif network != null and not network.world._switches.is_empty():
		network.move_head(self, _dir * distance)
		if stopped: return  # The tail ran out of route on the way.
	elif track.closed:
		_head = fposmod(_head + _dir * distance, _length)
	else:
		_head = clampf(_head + _dir * distance, _min_head, _max_head)
	signal_held = true
	_held_signal_uid = int(decision.get("signal_uid", -1))
	_speed = 0.0
	_place_cars()


func _distance_to_station() -> float:
	if not station_offsets.is_empty():
		return _distance_to_next_station()
	if station_offset < 0.0:
		return -1.0
	var distance := absf(_head - station_offset)
	if track.closed:
		distance = minf(distance, _length - distance)
	var travel := _length if track.closed else _max_head - _min_head
	if distance > minf(48.0, travel * 0.25):
		_station_armed = true
	if not _station_armed:
		return -1.0
	if track.closed:
		return fposmod((station_offset - _head) * _dir, _length)
	var ahead := (station_offset - _head) * _dir
	return ahead if ahead >= 0.0 else -1.0


func _distance_to_next_station() -> float:
	if not _station_armed and _last_station < 0:
		for offset in station_offsets:
			if absf(offset - _head) < 0.1:
				_last_station = offset
	var distance_from_last := absf(_head - _last_station)
	if track.closed:
		distance_from_last = minf(distance_from_last, _length - distance_from_last)
	if distance_from_last > 48.0:
		_station_armed = true
	var nearest := INF
	for offset in station_offsets:
		if not _station_armed and (is_equal_approx(offset, _last_station) or (_last_station < 0 and absf(offset - _head) < 0.1)):
			continue
		var ahead := (offset - _head) * _dir
		if track.closed:
			ahead = fposmod(ahead, _length)
		if ahead >= -0.001 and ahead < nearest:
			nearest = maxf(0.0, ahead)
			station_offset = offset
	return nearest if nearest < INF else -1.0


## Track, offset and travel direction of every vehicle; shared, read-only data.
func car_locations() -> Array:
	var key := _state_key()
	if key != _locations_key: _locate_cars(key)
	return _locations


## Distance from the leading vehicle along the selected route, or -1.
func distance_ahead_to(rail_network, target, target_offset: float, budget: float, dir := 0.0) -> float:
	var locations := car_locations()
	var front: Dictionary = locations[0 if _dir == facing else cars.size() - 1]
	if budget > ROUTE_REACH:
		return rail_network.distance_ahead(front.track, front.offset, front.direction, target, target_offset, budget, dir)
	if _route_key != _locations_key:
		_route_key = _locations_key
		_route = rail_network.route_ahead(front.track, front.offset, front.direction, ROUTE_REACH)
	return rail_network.distance_on_route(_route, target, target_offset, budget, dir)


func approaches_road_crossing(feature: Node2D, target: Node2D, offset: float) -> bool:
	if feature in _held_before_road_crossings: return false
	# A train held at a signal stands before the crossing like a train
	# at a stop: the gates open for the wait and close again, in time,
	# when it departs (the usual approach look-ahead takes over).
	if signal_held: return false
	# The gate window is capped at 150 px at flat crossing angles (see the
	# occupancy window in rail_feature.gd); the approach look-ahead follows
	# it there, otherwise the 200 px demand would eat the whole open arc of
	# a short loop and the barrier could never finish opening. Clearances
	# up to 150 px keep the usual 200 px look-ahead.
	var budget := 200.0
	var clearance := 72.5
	for direction in feature.get("road_directions"):
		clearance = maxf(clearance, CrossingGeometry.train_clearance(direction))
	if clearance > 150.0: budget = 150.0
	return distance_ahead_to(network, target, offset, budget) >= 0.0


func _state_key() -> Array:
	# Restored route memory, switch changes, graph refreshes and a new frame
	# invalidate shared locations; in-place route learning also moves the head.
	return [track, _head, facing, _dir, _car_spacing, cars.size(), garage, _route_choices, RailNetwork.revision, Engine.get_process_frames()]


func _locate_cars(key: Array) -> void:
	_locations_key = key
	_route_key = []
	_locations = []
	var walked: bool = network != null and not network.world._switches.is_empty() and garage == null
	for i in cars.size():
		if walked:
			var at: Dictionary = network.walk(track, _head, -i * _car_spacing * facing, _route_choices)
			at.walk_direction = at.direction
			at.direction = _dir if i == 0 else -at.direction * _dir / facing
			_locations.append(at)
			continue
		var offset := _head - i * _car_spacing * facing
		if track.closed: offset = fposmod(offset, _length)
		_locations.append({"track": track, "offset": offset, "direction": _dir})


func _place_cars() -> void:
	# Restores and edits may change route memory without moving the head.
	_locate_cars(_state_key())
	for i in cars.size():
		var at: Dictionary = _locations[i]
		if at.has("position"):
			cars[i].position = at.position
			var orientation: float = facing if i == 0 else -float(at.walk_direction)
			cars[i].rotation = at.track.curve.sample_baked_with_rotation(at.offset).get_rotation() + (PI if orientation < 0 else 0.0)
			continue
		var xf: Transform2D = track.curve.sample_baked_with_rotation(at.offset)
		cars[i].position = xf.origin
		cars[i].rotation = xf.get_rotation() + (PI if facing < 0.0 else 0.0)
	_show_cars_outside_shed()


## Cars deep inside an engine shed are not drawn; its roof hides the doorway part.
func _show_cars_outside_shed() -> void:
	var inside: Node2D = garage
	for i in cars.size():
		var hidden := false
		if inside != null:
			var at: Dictionary = _locations[i]
			hidden = inside.depth_of(at.offset) > inside.HIDE_DEPTH
		if cars[i].visible == hidden:
			cars[i].visible = not hidden


func _update_network_bounds() -> void:
	if network != null and not network.world._switches.is_empty():
		var bounds: Vector2 = network.limits(self)
		_min_head = bounds.x
		_max_head = bounds.y


## One up-to-date redraw of the waiting bubble skipped in 3D.
func redraw_after_cull() -> void:
	remove_from_group(CULLED_INDICATORS)
	_wait_indicator.queue_redraw()


func _draw_wait_indicator() -> void:
	if not stopped or not is_instance_valid(_waiting_station) or cars.is_empty():
		return
	# In 3D the countdown keeps running; only the 2D bubble is culled. Skip the
	# pie polygon and circles and redraw once when the map is shown again.
	if TrainArt.skip_culled_wait_indicator and get_viewport().canvas_cull_mask & _wait_indicator.visibility_layer == 0:
		TrainArt.skipped_draws += 1
		add_to_group(CULLED_INDICATORS)
		return
	TrainArt.drawn += 1
	# Indikace zůstává nad lokomotivou a čitelná také v zatáčkách a při couvání.
	var center: Vector2 = cars[0].position + Vector2(0, -53)
	var ink := Color("528b80")
	if _departure_remaining >= 0.0:
		_wait_indicator.draw_circle(center + Vector2(0, 2), 19.0, Color(0, 0, 0, 0.12))
		_wait_indicator.draw_circle(center, 18.0, Color("fff3d4"))
		var sweep := TAU * clampf(_departure_remaining / STATION_WAIT_SECONDS, 0.0, 1.0)
		if sweep > 0.001:
			var pie := PackedVector2Array([center])
			for i in 49:
				pie.append(center + Vector2.from_angle(-PI * 0.5 + sweep * i / 48.0) * 14.0)
			_wait_indicator.draw_colored_polygon(pie, ink)
		_wait_indicator.draw_arc(center, 18.0, 0, TAU, 48, ink, 1.5, true)
	else:
		var cream := Color("fff3d4")
		_wait_indicator.draw_circle(center + Vector2(-18, 5), 11.0, cream)
		_wait_indicator.draw_circle(center + Vector2(-7, -3), 15.0, cream)
		_wait_indicator.draw_circle(center + Vector2(10, -3), 16.0, cream)
		_wait_indicator.draw_circle(center + Vector2(23, 5), 10.0, cream)
		_wait_indicator.draw_circle(center + Vector2(-9, 24), 4.0, cream)
		_wait_indicator.draw_circle(center + Vector2(-13, 32), 2.5, cream)
		# Písmena kreslíme tahy, bez závislosti na fontu.
		for i in 3:
			var start := center + Vector2(-20 + i * 15, 2 - i * 4)
			var size := 8.0 + i * 2.0
			_wait_indicator.draw_polyline(PackedVector2Array([start, start + Vector2(size, 0), start + Vector2(0, size), start + Vector2(size, size)]), ink, 2.0, true)


## Jeden vůz při pohledu shora. Osa +x míří po směru jízdy.
class Car extends Node2D:
	const Art := preload("res://scripts/train_art.gd")
	const Atlas := preload("res://scripts/vehicle_atlas.gd")
	var is_loco := false
	var color := Color.RED
	var load_item: Node2D = null
	var stopped := false
	var timed_wait := false
	## The engine drives by itself: a small green loop shows it.
	var auto_mark := false
	var loose_track: Node2D
	var loose_offset := 0.0
	## An empty wagon standing by swings a little when a train comes by.
	const SWAY_TIME := 1.8
	var sway_left := 0.0

	func wave() -> bool:
		if is_loco or load_item != null or sway_left > 0.0 or not is_visible_in_tree(): return false
		sway_left = SWAY_TIME
		set_process(true)
		queue_redraw()
		return true

	func _process(delta: float) -> void:
		sway_left = maxf(0.0, sway_left - delta)
		queue_redraw()
		if sway_left <= 0.0: set_process(false)

	func _draw() -> void:
		if sway_left > 0.0: draw_set_transform(Vector2.ZERO, 0.05 * sin(sway_left * TAU * 1.1) * minf(1.0, sway_left))
		var atlas := Atlas.find(self)
		var cached: bool = atlas != null and atlas.paint(self, "loco" if is_loco else "wagon", color)
		if is_loco:
			if not cached: Art.locomotive(self, color)
			if stopped and not timed_wait:
				draw_circle(Vector2(-14, -23), 11, Color("fff3d4"))
				draw_line(Vector2(-17, -28), Vector2(-17, -18), color.darkened(0.35), 3)
				draw_line(Vector2(-11, -28), Vector2(-11, -18), color.darkened(0.35), 3)
			if auto_mark:
				# A little green loop with an arrowhead: this engine drives by itself.
				var at := Vector2(10, -27)
				draw_circle(at, 9.5, Color("fff3d4"))
				draw_arc(at, 6.0, -0.6, TAU - 1.2, 16, Color("4f8f56"), 2.5, true)
				draw_colored_polygon(PackedVector2Array([at + Vector2(6.8, -3.4), at + Vector2(1.6, -3.0), at + Vector2(5.0, 1.6)]), Color("4f8f56"))
		else:
			if not cached: Art.wagon(self, color)
