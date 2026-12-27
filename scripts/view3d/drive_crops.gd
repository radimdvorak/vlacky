extends RefCounted
## Lays the crops of the 3D fields (field_crops.gd) down under the driven vehicle, from
## its nose on, and lays them down again along the living tracks of drive_tracks.gd
## whenever the crops have forgotten them: after a rebuild, or after a stay on the map,
## where their time stands still while the tracks grow older.
const Tracks := preload("res://scripts/drive_tracks.gd")
const State := preload("res://scripts/world_state.gd")
## From the middle of the vehicle to its nose and a little beyond.
const NOSE := [19.0, 31.0]
## The vehicle presses again after this way, or this long when it only stands.
const STRIDE := 4.0
const STAND_SECONDS := 60.0
const JUMP := 40.0
## Old samples looked at, and pressed, in one frame.
const LOOK := 256
const PRESSES := 24
## The tracks went on for so long without this view that the crops lag behind.
const LAG := 0.5

var _tracks: Tracks
var _builds := -1
var _epoch := 0
var _cuts := 0
var _clock := 0.0
## Old samples from here down to the first one still wait for the crops.
var _backlog := 0
var _vehicle := 0
var _at := Vector2.INF
var _nose := Vector2.ZERO
var _pressed := 0.0


func sync(crops, tracks: Tracks, driven: State.VehiclePose) -> void:
	if tracks != _tracks or crops.builds != _builds or tracks.epoch != _epoch or tracks.cuts != _cuts or tracks.clock - _clock > LAG:
		if crops.builds == _builds: crops.clear()
		_tracks = tracks
		_builds = crops.builds
		_epoch = tracks.epoch
		_cuts = tracks.cuts
		_backlog = tracks.next
		_at = Vector2.INF
	_clock = tracks.clock
	if driven != null: _press_under(crops, driven)
	else: _vehicle = 0
	if _backlog > tracks.first: _press_backlog(crops)


func _press_under(crops, pose: State.VehiclePose) -> void:
	if pose.surface_kind == &"bridge":
		_vehicle = 0
		return
	var here := pose.transform.origin
	var moved := here - _at
	var known := pose.id == _vehicle and _at.is_finite() and moved.length_squared() < JUMP * JUMP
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


func _press_backlog(crops) -> void:
	var pressed := 0
	for i in LOOK:
		_backlog -= 1
		if _backlog <= _tracks.first:
			_backlog = 0
			return
		if _tracks.ground(_backlog) != Tracks.FIELD or not _tracks.joined(_backlog): continue
		var slot := _backlog % Tracks.CAPACITY
		crops.press(_tracks.at[(_backlog - 1) % Tracks.CAPACITY], _tracks.at[slot], Tracks.PATH_HALF[_tracks.size(_backlog)], _clock - _tracks.born[slot])
		pressed += 1
		if pressed == PRESSES: return
