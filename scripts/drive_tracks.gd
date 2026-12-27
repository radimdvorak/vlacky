extends RefCounted
## What the driven vehicle leaves on the ground (Free Drive): two tyre tracks on
## snow and meadow, one flattened path in a field. A ring of samples in map units,
## owned by Main and fed by FreeDrive; the map (drive_tracks_2d.gd) and the 3D view
## (view3d/drive_track_ribbon.gd) draw what is in it. Purely transient: never saved,
## never in the history nor in the 3D rebuild signature.
##
## Samples are numbered by an ever growing serial, `first` to `next - 1`; the slot is
## the serial modulo CAPACITY. A sample that is `joined` is the end of a piece of the
## track that began at the sample before it. Without any sample nothing is done.
const FieldCrops := preload("res://scripts/view3d/field_crops.gd")
## A track stays this long, then fades this long, in seconds of play: as long as the
## crops of a 3D field lie and rise.
const HOLD_SECONDS := FieldCrops.HOLD_SECONDS
const RISE_SECONDS := FieldCrops.RISE_SECONDS
const LIFE := HOLD_SECONDS + RISE_SECONDS
## Enough for a whole life at full speed off the road; beyond it the oldest go first.
const CAPACITY := 2048
## A straight piece is this long, at most; the last one ends below the vehicle.
const SPACING := 12.0
const MIN_SPACING := 3.0
const TURN := deg_to_rad(10.0)
## A step longer than this was no drive but a rescue or a move.
const JUMP := 14.0
enum { NOWHERE, MEADOW, FIELD }
const _GROUND := 3
const _LINKED := 4
const _LONG := 8
const _GONE := 16
## Tyres off the middle of the vehicle, half a tyre with its soft edge, and half of the
## path pressed into a field; for the car and for the long vehicles.
const TYRE_REACH := [7.5, 10.5]
const TYRE_HALF := 2.4
const PATH_HALF := [9.5, 13.0]
## How far to the side of a place something may reach before the place counts as built over.
const _BUILT_OVER := -14.0
const _CHECKS_PER_STEP := 64

var world: Node
var first := 0
var next := 0
## Seconds of play; stands still in a pause. The pressed crops of the 3D view live by it too.
var clock := 0.0
## Grows when everything has gone at once, and when the middle of some track has.
var epoch := 0
var cuts := 0
var at := PackedVector2Array()
## To the right of the way the vehicle went, one unit long.
var across := PackedVector2Array()
var born := PackedFloat32Array()
var _flags := PackedByteArray()
var _terrain := PackedByteArray()
var _season := ""
var _generation := -1
## The next sample to compare with an edited world, or -1.
var _check := -1
var _cut := false
## The pen: down while on soft ground, `_open` once its line has a sample.
var _down := false
var _open := false
var _way := 0.0
var _pen_at := Vector2.ZERO
var _pen_heading := Vector2.RIGHT
var _pen_ground := NOWHERE
var _long := false


func is_empty() -> bool:
	return first == next


## Whether a piece of track leads from the sample before `serial` to it.
func joined(serial: int) -> bool:
	if serial <= first or serial >= next: return false
	var flags := _flags[serial % CAPACITY]
	return flags & _LINKED and not flags & _GONE and not _flags[(serial - 1) % CAPACITY] & _GONE


func ground(serial: int) -> int:
	return _flags[serial % CAPACITY] & _GROUND


## 0 for a car, 1 for a bus or truck: the index into TYRE_REACH and PATH_HALF.
func size(serial: int) -> int:
	return 1 if _flags[serial % CAPACITY] & _LONG else 0


## From 1 (fresh) down to 0 (gone).
func freshness(serial: int) -> float:
	return clampf(1.0 - (clock - born[serial % CAPACITY]) / LIFE, 0.0, 1.0)


## One step of play. Another world or season takes the tracks away; `delta` is 0 in a
## pause, in which edits still count.
func step(delta: float, season: String, generation: int, editing := false) -> void:
	if season != _season or generation != _generation:
		_season = season
		_generation = generation
		clear()
	clock += delta
	if first == next: return
	while first < next and clock - born[first % CAPACITY] >= LIFE: first += 1
	if _check >= 0 and not editing: _compare()


func clear() -> void:
	lift()
	if first == next: return
	first = next
	epoch += 1
	_check = -1


## The ground was built on or painted: what lies under something new, or on ground that has changed, goes.
func recheck() -> void:
	if first < next: _check = first


## The vehicle after one step of the drive, on `kind` of ground (NOWHERE leaves nothing).
func drive(position: Vector2, heading: Vector2, kind: int, long_body: bool) -> void:
	if kind == NOWHERE:
		if _down: lift()
		return
	var moved := position - _pen_at
	var distance := moved.length()
	if not _down or distance > JUMP or long_body != _long:
		lift()
		_down = true
		_long = long_body
		_pen(position, heading, kind)
		return
	if distance < 0.001: return
	var along := moved.dot(heading)
	var way := signf(along) if absf(along) > distance * 0.3 or _way == 0.0 else _way
	if way != _way and _open:
		# Backing up starts a new line, or its ribbon would fold over itself.
		_finish()
		_open = false
	elif kind != _pen_ground: _finish()
	_way = way
	if not _open:
		_add(false)
		_open = true
	_pen(position, heading, kind)
	var last := (next - 1) % CAPACITY
	var length := at[last].distance_to(position)
	if length >= SPACING or (length >= MIN_SPACING and absf(across[last].angle_to(_side())) >= TURN): _add(true)


## Ends the line where the vehicle is: it left the soft ground, jumped or was left.
func lift() -> void:
	_finish()
	_down = false
	_open = false
	_way = 0.0


func _pen(position: Vector2, heading: Vector2, kind: int) -> void:
	_pen_at = position
	_pen_heading = heading
	_pen_ground = kind


func _side() -> Vector2:
	return Vector2(-_pen_heading.y, _pen_heading.x) * (1.0 if _way >= 0.0 else -1.0)


func _finish() -> void:
	if _open and at[(next - 1) % CAPACITY].distance_to(_pen_at) > 0.5: _add(true)


func _add(linked: bool) -> void:
	if at.is_empty():
		at.resize(CAPACITY)
		across.resize(CAPACITY)
		born.resize(CAPACITY)
		_flags.resize(CAPACITY)
		_terrain.resize(CAPACITY)
	if next - first == CAPACITY: first += 1
	var slot := next % CAPACITY
	at[slot] = _pen_at
	across[slot] = _side()
	born[slot] = clock
	_terrain[slot] = _terrain_at(_pen_at)
	_flags[slot] = _pen_ground | (_LINKED if linked else 0) | (_LONG if _long else 0) | (0 if _free(_pen_at) else _GONE)
	next += 1


func _compare() -> void:
	var serial := maxi(_check, first)
	var end := mini(serial + _CHECKS_PER_STEP, next)
	while serial < end:
		var slot := serial % CAPACITY
		if not _flags[slot] & _GONE and (_terrain[slot] != _terrain_at(at[slot]) or not _free(at[slot])):
			_flags[slot] |= _GONE
			_cut = true
		serial += 1
	_check = serial if serial < next else -1
	if _check >= 0 or not _cut: return
	_cut = false
	cuts += 1


func _terrain_at(point: Vector2) -> int:
	if world == null: return 0
	match world._landscape.cells.get(Vector2i((point / world._landscape.CELL).floor()), "meadow"):
		"field": return 1
		"forest": return 2
	return 0


## Clear of water, roads, footpaths, rails, buildings and paved yards.
func _free(point: Vector2) -> bool:
	if world == null: return true
	return world._landscape.decoration_clear(point, _BUILT_OVER) and not world._streams.pond_banks().any(func(pool): return Geometry2D.is_point_in_polygon(point, pool.bank))
