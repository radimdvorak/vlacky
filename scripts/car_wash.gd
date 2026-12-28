extends RefCounted
## Mud on the road vehicles and the foam at the filling station that takes it off. Owned by
## Main, stepped once a frame unless the game is paused. The vehicle the child drives gets
## dirty by the distance it covers off the road. Any dirty vehicle that stands under the
## roof of a station is washed, also one that drove there by itself, and rain washes a
## little off all of them. Only a look: nothing here touches how a vehicle drives.
## The mud itself (`RoadCar.mud`) is saved with the vehicle; foam and glint are not.
const RoadCar := preload("res://scripts/road_car.gd")
## Driving this far off the road (map units) makes a clean vehicle properly muddy: about
## a minute at the pace of a child on a meadow.
const FULL_DISTANCE := 4200.0
## A longer way in one step is a jump, not driving.
const JUMP := 40.0
const CLEAN_GROUNDS := [&"asphalt", &"bridge", &"crossing"]
## A wash of full mud and of a speck, once the foam is thick.
const WASH_SECONDS := 6.0
const SHORT_WASH_SECONDS := 2.5
const FOAM_UP_SECONDS := 1.2
const FOAM_DOWN_SECONDS := 1.8
const SHINE_SECONDS := 1.6
## Rain: how long it would take to wash everything off, and what it always leaves.
const RAIN_SECONDS := 240.0
const RAIN_LEAVES := 0.25
## Standing vehicles are looked for this often.
const LOOK_SECONDS := 0.25

class Wash:
	var car: Node2D
	var station: Node2D
	## Where it stands; a vehicle that moves on is no longer washed.
	var at := Vector2.ZERO
	var rate := 0.0
	var on := true
	## Washed to the end: the glint follows once the foam is gone.
	var clean := false

var world
## Foam on vehicles now, also while it only fades away.
var washes: Array[Wash] = []
var _driven: Node2D
var _driven_at := Vector2.ZERO
## The driven vehicle whose glint was only seen on its windscreen: it comes once more when
## the view returns behind it.
var _unseen: Node2D
var _look := 0.0
## Where the dirty vehicles were at the last look.
var _seen: Dictionary = {}


## One frame; `driven` is the vehicle the child drives, or null.
func step(delta: float, driven: Node2D) -> void:
	if delta <= 0.0: return
	_soil(driven)
	if _unseen != null:
		if _unseen != driven or driven.mud_step() > 0: _unseen = null
		elif world.chase_camera and world.in_3d():
			driven.shine = 1.0
			_unseen = null
	var rain: bool = world._weather == "rain"
	for car in world._cars:
		if rain and car.mud > RAIN_LEAVES: _set_mud(car, maxf(RAIN_LEAVES, car.mud - delta / RAIN_SECONDS))
		if car.shine > 0.0:
			car.shine = maxf(0.0, car.shine - delta / SHINE_SECONDS)
			car.wash_clock += delta
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_SECONDS
		_look_around()
	for i in range(washes.size() - 1, -1, -1):
		if not _step_wash(washes[i], delta): washes.remove_at(i)


## The filling station with this vehicle under its roof, or null. A vehicle on a bridge
## is above it.
func station_over(car: Node2D, margin := 0.0) -> Node2D:
	if car.support_road >= 0: return null
	for feature in world._features:
		if _roof_over(feature, car, margin): return feature
	return null


## A station that is being carried is nowhere until it is put down.
func _roof_over(feature: Node2D, car: Node2D, margin := 0.0) -> bool:
	return feature.kind == "fuel" and feature != world._feature_original and feature.roof_above(car.position, margin)


## A vehicle that drives by itself waits for this before it leaves the pump. A wash always
## ends within some ten seconds, or at once when it cannot go on.
func washing(car: Node2D) -> bool: return _wash_of(car) != null


## The next drive, even of the same vehicle, does not start with the glint of this one.
func end_drive() -> void: _unseen = null


func _soil(driven: Node2D) -> void:
	if driven != null and driven == _driven and driven.surface_kind not in CLEAN_GROUNDS:
		var moved := driven.position.distance_to(_driven_at)
		if moved > 0.0 and moved < JUMP: _set_mud(driven, minf(1.0, driven.mud + moved / FULL_DISTANCE))
	_driven = driven
	if driven != null: _driven_at = driven.position


func _set_mud(car: Node2D, amount: float) -> void:
	var before: int = car.mud_step()
	car.mud = amount
	if car.mud_step() != before: car.refresh_visual()


## Every dirty vehicle that has stood still since the last look under a roof gets foam.
func _look_around() -> void:
	var seen := {}
	for car in world._cars:
		if car.mud_step() == 0 or car == world._dragged_car: continue
		seen[car] = car.position
		if _seen.get(car, Vector2.INF) != car.position: continue
		var wash := _wash_of(car)
		if wash != null and wash.on: continue
		var station := station_over(car)
		if station == null: continue
		if wash == null:
			wash = Wash.new()
			wash.car = car
			washes.append(wash)
		wash.on = true
		wash.clean = false
		wash.station = station
		wash.at = car.position
		wash.rate = car.mud / lerpf(SHORT_WASH_SECONDS, WASH_SECONDS, car.mud)
	_seen = seen


func _wash_of(car: Node2D) -> Wash:
	for wash in washes:
		if wash.car == car: return wash
	return null


## False once the foam is gone.
func _step_wash(wash: Wash, delta: float) -> bool:
	if not is_instance_valid(wash.car): return false
	if wash.car not in world._cars:
		wash.car.foam = 0.0  # Undo may bring the vehicle back.
		return false
	var car := wash.car
	car.wash_clock += delta
	if wash.on and (car.position != wash.at or car == world._dragged_car or not is_instance_valid(wash.station) or wash.station not in world._features or not _roof_over(wash.station, car)):
		wash.on = false
		world._request_save()
	if wash.on:
		car.foam = minf(1.0, car.foam + delta / FOAM_UP_SECONDS)
		# The mud goes below the foam, never before there is some.
		_set_mud(car, maxf(0.0, car.mud - wash.rate * smoothstep(0.4, 1.0, car.foam) * delta))
		if car.mud <= 0.0:
			wash.on = false
			wash.clean = true
			world._request_save()
	else: car.foam = maxf(0.0, car.foam - delta / FOAM_DOWN_SECONDS)
	if wash.on or car.foam > 0.0: return true
	if wash.clean:
		car.shine = 1.0
		if car == _driven and world.in_3d() and not world.chase_camera: _unseen = car
	return false


## Another world, or an edit of this one: no foam stays anywhere.
func clear() -> void:
	for wash in washes:
		if is_instance_valid(wash.car): wash.car.foam = 0.0
	washes.clear()
	_seen.clear()
	_driven = null
	_unseen = null
