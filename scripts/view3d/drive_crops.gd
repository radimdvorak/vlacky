extends RefCounted
## Lays the crops of the 3D fields (field_crops.gd) down along the tracks of
## drive_tracks.gd and under the driven vehicle, from its nose on. The crops live by the
## clock of the tracks. Samples are taken over in passes, the newest first: after a
## rebuild all living ones, after a stay on the map those driven there, otherwise the
## one or two that are new.
const Tracks := preload("res://scripts/drive_tracks.gd")
const State := preload("res://scripts/world_state.gd")
## From the middle of the vehicle to its nose and a little beyond.
const NOSE := [19.0, 31.0]
## The vehicle presses again after this way, or this long when it only stands.
const STRIDE := 4.0
const STAND_SECONDS := 60.0
const JUMP := 40.0
## Samples looked at, and pressed, in one frame.
const LOOK := 256
const PRESSES := 24

var _tracks: Tracks
var _builds := -1
var _epoch := 0
var _clock := 0.0
## The crops know the samples before `_done`; this pass goes from `_top` down, now at `_cursor`.
var _done := 0
var _top := 0
var _cursor := 0
var _vehicle := 0
var _at := Vector2.INF
var _nose := Vector2.ZERO
var _pressed := 0.0


func sync(crops, tracks: Tracks, driven: State.VehiclePose) -> void:
	if tracks != _tracks:
		_tracks = tracks
		_clock = tracks.clock
		_builds = -1
	crops.step(tracks.clock - _clock)
	_clock = tracks.clock
	if crops.builds != _builds or tracks.epoch != _epoch:
		if tracks.epoch != _epoch: crops.clear() # Another world or season.
		_builds = crops.builds
		_epoch = tracks.epoch
		_done = 0
		_top = tracks.next
		_cursor = _top
		_vehicle = 0
	if driven != null: _press_under(crops, driven)
	else: _vehicle = 0
	_press_samples(crops)


func _press_under(crops, pose: State.VehiclePose) -> void:
	if pose.surface_kind == &"bridge":
		_vehicle = 0
		return
	var here := pose.transform.origin
	var moved := here - _at
	var known := pose.id == _vehicle and moved.length_squared() < JUMP * JUMP
	if known and moved.length_squared() < STRIDE * STRIDE and _clock - _pressed < STAND_SECONDS: return
	var heading := pose.transform.x.normalized()
	if known and moved.dot(heading) < 0.0: heading = -heading
	var size := 0 if pose.kind == "car" else 1
	var nose: Vector2 = here + heading * NOSE[size]
	# At first, and after turning back, all that lies below the vehicle.
	var from: Vector2 = _nose if known and (nose - _nose).dot(heading) > 0.0 and nose.distance_squared_to(_nose) < JUMP * JUMP else here - heading * NOSE[size]
	_vehicle = pose.id
	_at = here
	_nose = nose
	_pressed = _clock
	crops.press(from, nose, Tracks.PATH_HALF[size])


func _press_samples(crops) -> void:
	if _cursor <= maxi(_done, _tracks.first):
		_done = _top
		_top = _tracks.next
		_cursor = _top
	var pressed := 0
	for i in LOOK:
		if _cursor <= maxi(_done, _tracks.first) or pressed == PRESSES: return
		_cursor -= 1
		if _tracks.ground(_cursor) != Tracks.FIELD or not _tracks.joined(_cursor): continue
		var slot := _cursor % Tracks.CAPACITY
		var from: Vector2 = _tracks.at[(_cursor - 1) % Tracks.CAPACITY]
		var to: Vector2 = _tracks.at[slot]
		# Samples are the middle of the vehicle: where a line begins or ends lay the whole of it.
		var size := _tracks.size(_cursor)
		var beyond: Vector2 = (to - from).normalized() * NOSE[size]
		if not _tracks.joined(_cursor - 1): from -= beyond
		if not _tracks.joined(_cursor + 1): to += beyond
		crops.press(from, to, Tracks.PATH_HALF[size], _clock - _tracks.born[slot])
		pressed += 1
