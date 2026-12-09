extends "res://scripts/rail_feature.gd"
## A small engine shed at a dead end of a track. Local +x points along the track
## toward its end (the origin), so the shed lies at x in [-LENGTH, END_PAD].
## A lone locomotive drives in through an open door and stays inside; trains with
## wagons, or any train facing a closed door, wait in front of it.
const CarArt := preload("res://scripts/road_car_art.gd")
const ChristmasArt := preload("res://scripts/christmas_art.gd")
const LENGTH := 70.0
const END_PAD := 20.0
const HALF_WIDTH := 38.0
const BOUNDS := Rect2(-LENGTH - 10, -HALF_WIDTH - 4, LENGTH + END_PAD + 14, HALF_WIDTH * 2 + 8)
const BLOCK := BOUNDS
## A vehicle waits this far before the door line when it may not pass.
const FRONT_STOP := 34.0
## The rear vehicle is this deep when the whole train counts as inside.
const INSIDE := 22.0
## Vehicles deeper than this are not drawn (the roof covers the rest).
const HIDE_DEPTH := 20.0
## The rear vehicle is this far outside when a leaving train has fully left.
const EXIT_CLEAR := 6.0
const DOOR_HALF := 26.0
const MIN_TRACK := LENGTH + 90.0
var track: Node2D
## The last placement was refused because the track end climbs onto a bridge.
var on_ramp := false
var end_at_max := true
var door_offset := 0.0
var door_open := false
var _roof: Node2D
var _translucent := false
var _timer := 0.0
var _release_pending := false


func _init() -> void: kind = "depot"


func _ready() -> void:
	super._ready()
	z_index = 2
	_roof = Node2D.new()
	_roof.z_index = 11
	_roof.draw.connect(_draw_roof)
	add_child(_roof)
	barrier = 1.0 if door_open else 0.0
	set_process(true)


func _process(delta: float) -> void:
	if Probe.detail_enabled:
		Probe.d_begin("proc:depot.gd")
		_run_depot_process(delta)
		Probe.d_end()
		return
	_run_depot_process(delta)


func _run_depot_process(delta: float) -> void:
	if preview or world == null: return
	if not is_equal_approx(barrier, 1.0 if door_open else 0.0):
		barrier = move_toward(barrier, 1.0 if door_open else 0.0, delta * 1.6)
		Probe.q_count("depot.gd#Node2D")
		_roof.queue_redraw()
	if _release_pending and door_open and barrier >= 0.9:
		_release_pending = false
		_release_trains()
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.25
		var busy := _in_doorway()
		if busy != _translucent:
			_translucent = busy
			_roof.modulate.a = 0.5 if busy else 1.0


## Distance of a head offset past the door line, positive toward the inside.
func depth_of(offset: float) -> float:
	return (offset - door_offset) * (1.0 if end_at_max else -1.0)


func inward() -> float:
	return 1.0 if end_at_max else -1.0


func occupied() -> bool:
	if world == null: return false
	for train in world._trains:
		if train.garage == self: return true
	return false


func _in_doorway() -> bool:
	if Probe.detail_enabled:
		Probe.d_begin("depot.in_doorway")
		var res := _in_doorway_body()
		Probe.d_end()
		return res
	return _in_doorway_body()


func _in_doorway_body() -> bool:
	if track == null or world == null: return false
	for train in world._trains:
		if train.track != track: continue
		for at in train.car_locations():
			var depth := depth_of(at.offset)
			if depth > -FRONT_STOP and depth < HIDE_DEPTH: return true
	return false


## Head offset a train outside must not pass this frame, or -1 when free. A
## closed door, or another train inside, holds it before the door.
func gate_limit(train) -> float:
	if track == null or train.track != track or train.garage != null: return -1.0
	if not is_equal_approx(train._dir, inward()): return -1.0
	var front: float = train.front_offset()
	if depth_of(front) > -FRONT_STOP + 0.5: return -1.0
	if barrier >= 0.9 and not occupied(): return -1.0
	return door_offset - inward() * FRONT_STOP + (train._head - front)


## Tapping the shed sends a train inside on its way, otherwise toggles the door.
## A closing door never traps a vehicle in the doorway.
func tap() -> bool:
	if occupied():
		if door_open: _release_trains()
		else:
			door_open = true
			_release_pending = true
			_roof.queue_redraw()
		return true
	return toggle_door()


func toggle_door() -> bool:
	if door_open and _in_doorway(): return false
	door_open = not door_open
	_release_pending = door_open
	_roof.queue_redraw()
	return true


func _release_trains() -> void:
	for train in world._trains:
		if not train.is_stopped(): continue
		if train.garage == self:
			train.set_stopped(false)
		elif train.track == track and train.garage == null and is_equal_approx(train._dir, inward()) and absf(train._head - (door_offset - inward() * FRONT_STOP + (train._head - train.front_offset()))) < 1.0:
			train.set_stopped(false)


func hit_test(point: Vector2) -> bool:
	return BOUNDS.has_point(to_local(point))


## Snaps to the free dead end of a straight, clear track nearest to the point.
func place_near(point: Vector2) -> bool:
	on_ramp = false
	var best := {}
	var reach: float = world._screen_radius(110)
	for candidate in world._tracks:
		if candidate.closed or candidate.curve == null or not candidate.visible: continue
		var length: float = candidate.length()
		for at_max in [false, true]:
			var offset: float = length if at_max else 0.0
			var spot: Vector2 = candidate.curve.sample_baked(offset)
			var gap := spot.distance_to(point)
			if gap < reach:
				reach = gap
				best = {"track": candidate, "max": at_max, "offset": offset, "spot": spot, "length": length}
	if best.is_empty():
		position = point
		return false
	var tangent: Vector2 = best.track.curve.sample_baked_with_rotation(best.offset).x.normalized()
	position = best.spot
	rotation = (tangent if best.max else -tangent).angle()
	return _fits(best)


func _fits(end: Dictionary) -> bool:
	var candidate: Node2D = end.track
	var length: float = end.length
	if length < MIN_TRACK: return false
	var inward_sign := 1.0 if end.max else -1.0
	var door: float = length - LENGTH if end.max else LENGTH
	var low := minf(door, end.offset)
	var high := maxf(door, end.offset)
	var straight := Vector2.from_angle(rotation)
	for step in 13:
		var along: float = end.offset - inward_sign * LENGTH * step / 12.0
		var sample: Vector2 = candidate.curve.sample_baked(along)
		var lateral: float = absf((sample - position).dot(straight.orthogonal()))
		if lateral > 5.0: return false
	for junction in world._switches:
		for port in junction.ports:
			if port.track == candidate and port.offset > low - 40.0 and port.offset < high + 40.0: return false
	for station in world._all_stations():
		if station.attached_track == candidate and station.dock_offset > low - 60.0 and station.dock_offset < high + 60.0: return false
	if world.in_stream_ramp(candidate, low, high):
		on_ramp = true
		return false
	for feature in world._features:
		if feature == world._feature_original or feature == self: continue
		if feature.kind == "depot" and feature.position.distance_to(position) < LENGTH: return false
		if feature.kind in ["crossing", "bridge", "tunnel"] and feature.attached_track == candidate and feature.dock_offset > low - 80.0 - feature.half_length and feature.dock_offset < high + 80.0 + feature.half_length: return false
		if feature.is_house() and feature.HouseArt.bounds(feature.kind).grow(30).intersects(Rect2(feature.to_local(position) - Vector2(60, 60), Vector2(120, 120))): return false
	for train in world._trains:
		for at in train.car_locations():
			if at.track == candidate and at.offset > low - 40.0 and at.offset < high + 40.0: return false
	if world._streams.footprint_wet(self, BOUNDS): return false
	if world._roads.footprint_blocked(self, BOUNDS): return false
	var original = world._feature_original
	if original != null and original.kind == "depot" and original.occupied() and original.position.distance_to(position) > 1.0: return false
	return true


func rebind(_tracks: Array) -> void:
	track = null
	for candidate in world._tracks:
		if candidate.closed or candidate.curve == null or not candidate.visible: continue
		var length: float = candidate.length()
		for at_max in [false, true]:
			var offset: float = length if at_max else 0.0
			if candidate.curve.sample_baked(offset).distance_to(position) > 4.0: continue
			track = candidate
			end_at_max = at_max
			door_offset = length - LENGTH if at_max else LENGTH
	queue_redraw()
	if _roof != null: _roof.queue_redraw()


## Menu icon: a red-roofed shed seen from above with its door at the left.
static func draw_icon(canvas) -> void:
	CarArt.box(canvas, Rect2(-70, -46, 140, 92), Color("c6bea4"), 10)
	canvas.draw_rect(Rect2(-60, -38, 124, 76), Color("b8664d"))
	canvas.draw_rect(Rect2(-60, 0, 124, 38), Color("9d5440"))
	canvas.draw_line(Vector2(-54, 0), Vector2(58, 0), Color("d28a66"), 7, true)
	canvas.draw_rect(Rect2(-72, -26, 18, 52), Color("2f2e2a"))
	canvas.draw_rect(Rect2(-72, -26, 18, 14), Color("6d8791"))
	canvas.draw_rect(Rect2(-72, 12, 18, 14), Color("6d8791"))
	canvas.draw_circle(Vector2(-63, -34), 6, Color("6fae6d"))


func refresh() -> void:
	Probe.q_count("depot.gd")
	queue_redraw()
	if _roof != null:
		Probe.q_count("depot.gd#Node2D")
		_roof.queue_redraw()


func _draw() -> void:
	Probe.d_begin("draw:depot.gd")
	var canvas := BatchCanvas.new(self)
	var winter: bool = world != null and world._season == "winter"
	CarArt.box(canvas, Rect2(-LENGTH - 14, -HALF_WIDTH - 5, LENGTH + END_PAD + 18, HALF_WIDTH * 2 + 10), Color("d7ded4") if winter else Color("c6bea4"), 8)
	canvas.draw_rect(Rect2(-LENGTH, -HALF_WIDTH, LENGTH + END_PAD, HALF_WIDTH * 2), Color("4b4943"))
	canvas.finish()
	Probe.d_end()


func _draw_roof() -> void:
	Probe.d_begin("draw:depot.gd#Node2D")
	var canvas := BatchCanvas.new(_roof)
	var winter: bool = world != null and world._season == "winter"
	var roof := Color("eef2ec") if winter else Color("b8664d")
	var shade := Color("d9e1dc") if winter else Color("9d5440")
	var ridge := Color("fafcf8") if winter else Color("d28a66")
	var body := Rect2(-LENGTH + 8, -HALF_WIDTH, LENGTH + END_PAD - 8, HALF_WIDTH * 2)
	canvas.draw_rect(Rect2(body.position, Vector2(body.size.x, HALF_WIDTH)), roof)
	canvas.draw_rect(Rect2(body.position + Vector2(0, HALF_WIDTH), Vector2(body.size.x, HALF_WIDTH)), shade)
	canvas.draw_line(Vector2(body.position.x + 4, 0), Vector2(body.end.x - 4, 0), ridge, 5, true)
	for x in range(-LENGTH + 24, END_PAD - 4, 26):
		canvas.draw_line(Vector2(x, -HALF_WIDTH + 3), Vector2(x, -4), ridge.darkened(0.08), 1.5, true)
		canvas.draw_line(Vector2(x, 4), Vector2(x, HALF_WIDTH - 3), shade.darkened(0.1), 1.5, true)
	if world != null and world.christmas_active():
		ChristmasArt.garland(canvas, Vector2(body.position.x + 8, -HALF_WIDTH + 6), Vector2(body.end.x - 8, -HALF_WIDTH + 6), 3.0, 10, world._evening)
	# Front wall with the two sliding door leaves.
	var wall := Color("e8f0ec") if winter else Color("d8c6a3")
	CarArt.box(canvas, Rect2(-LENGTH - 4, -HALF_WIDTH, 14, HALF_WIDTH * 2), wall, 3)
	canvas.draw_rect(Rect2(-LENGTH - 4, -DOOR_HALF, 12, DOOR_HALF * 2), Color("2f2e2a"))
	var leaf: float = DOOR_HALF * (1.0 - barrier)
	var door_color := Color("6d8791")
	canvas.draw_rect(Rect2(-LENGTH - 4, -DOOR_HALF, 12, leaf), door_color)
	canvas.draw_rect(Rect2(-LENGTH - 4, DOOR_HALF - leaf, 12, leaf), door_color)
	if leaf > 2.0:
		canvas.draw_line(Vector2(-LENGTH + 2, -DOOR_HALF), Vector2(-LENGTH + 2, -DOOR_HALF + leaf), door_color.darkened(0.25), 1.5, true)
		canvas.draw_line(Vector2(-LENGTH + 2, DOOR_HALF - leaf), Vector2(-LENGTH + 2, DOOR_HALF), door_color.darkened(0.25), 1.5, true)
	# A lamp over the door: green when it stands open, amber when closed.
	canvas.draw_circle(Vector2(-LENGTH + 3, -HALF_WIDTH + 7), 4.5, Color("6fae6d") if door_open else Color("e0a53f"))
	canvas.finish()
	Probe.d_end()
