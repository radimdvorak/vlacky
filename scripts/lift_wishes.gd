extends RefCounted
## Giving a figure a lift in Free Drive. While the child drives a passenger car, now and
## then one figure near a road waves and thinks of "car -> goal", with an amber circle on
## the road beside it. The car stops in the circle, the figure gets in, an arrow shows the
## way along the roads and the green circle by the goal lets it out again. Owned by Main
## (`Main._lifts`); nothing here is saved, in Undo or in the 3D rebuild signature. The
## views read `WorldState.lift_circle`, `lift_way` and `lift_passenger`.
##
## Every edit, Undo, Redo, load and reset ends Free Drive first, and `stop()` with it, so
## the figure waiting by the road is let go there. A passenger simply stays in its seat:
## whoever sits in a driven car is its passenger, also after loading or put there by hand.
const Cargo := preload("res://scripts/cargo.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const FreeDrive := preload("res://scripts/free_drive.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const WorldState := preload("res://scripts/world_state.gd")
const Art := preload("res://scripts/lift_art.gd")
const RoadWay := preload("res://scripts/road_way.gd")
const TowerGazing := preload("res://scripts/tower_gazing.gd")

## Seconds of driving before the first invitation, between two of them, and after a
## look around that found nobody.
const FIRST_SECONDS := 12.0
const QUIET_SECONDS := Vector2(60.0, 110.0)
const RETRY_SECONDS := 6.0
const WAVE_SECONDS := 4.5
## An invitation nobody took fades out: after this long, unless the car is near, or when
## the car has gone far away.
const INVITE_SECONDS := 75.0
const NEAR_CAR := 280.0
const FAR_CAR := 1700.0
## How far from the car the inviting figure stands, and how far from its circle.
const INVITE_DISTANCE := Vector2(200.0, 1200.0)
const PICKUP_REACH := 110.0
## How far on foot from the circle to the gate, door or platform of the goal.
const GOAL_REACH := 240.0
## A ride shorter than this along the roads is not worth it.
const MIN_RIDE := 450.0
## The middle of the car this near the middle of the circle is inside it.
const INSIDE := 50.0
const STAND_SECONDS := 0.35
## The edge of the road where a figure waits for the car's door or gets out.
const KERB := 36.0
## Free ground around the middle of a circle.
const JUNCTION_CLEAR := 90.0
const RAIL_CLEAR := 80.0
const ZEBRA_CLEAR := 75.0
const BAY_CLEAR := 115.0
const WATER_CLEAR := 38.0
const SPOT_STEP := 24.0
## The way: how often it is looked up, and how far ahead along the road the arrow looks.
const WAY_SECONDS := 0.1
const LOOK_TO := 170.0
const LOOK_TO_PER_SPEED := 0.6
## Farther from any road the arrow points straight at the goal; so it does near the circle.
const ROAD_REACH := 42.0
const STRAIGHT_REACH := 110.0
## The road driven on counts as this much nearer than one passing over or beside it.
const SAME_ROAD := 16.0
const WALK_SPEED := 70.0


## A place on the road to stop at.
class Circle extends RefCounted:
	var position := Vector2.ZERO
	var road := -1
	var offset := 0.0
	var kerb := Vector2.ZERO


var world
var rng := RandomNumberGenerator.new()
## The figure waiting by the road for the car (or walking to it), or null. The walks and
## the wishes leave it alone.
var waiting: Cargo
var pickup: Circle
var boarding := false
## The figure in the driven car that is being taken somewhere, or null.
var passenger: Cargo
var goal: Node2D
var goal_circle: Circle

var _running := false
var _spec := ""
var _home := Vector2.ZERO
var _quiet := FIRST_SECONDS
var _patience := 0.0
var _wave := 0.0
var _stood := 0.0
var _last_id := 0
## The look around in progress: figures still to try, and the goals still to try for one.
var _figures: Array = []
var _goals: Array = []
var _found: Circle
var _asked
## Goal by the instance id of the passenger, kept over the end of a drive.
var _wanted: Dictionary = {}
var _goal_clock := 0.0
## The shortest ways over the roads to the goal (or, while somebody is asking, from it).
var _way := RoadWay.new()
var _way_clock := 0.0
var _driven_road := -1


## One frame of driving; the pause simply does not call it.
func step(delta: float) -> void:
	var drive = world._free_drive
	if drive == null or not drive.active or not is_instance_valid(drive.car) or drive.car.kind != "car":
		stop()
		return
	if not _running:
		_running = true
		_quiet = maxf(_quiet, FIRST_SECONDS)
	_stood = _stood + delta if drive.can_serve() and drive.support == null and not drive.gas_held else 0.0
	_find_passenger(drive.car)
	if passenger != null:
		_release()
		_ride(drive, delta)
	elif waiting != null: _invite(drive, delta)
	else: _look_around(drive, delta)


## The drive ends: the waiting figure goes back to its own life at once, a passenger stays
## seated and keeps its goal for the next drive.
func stop() -> void:
	if not _running: return
	_running = false
	_release()
	_drop_passenger()
	_figures.clear()
	_goals.clear()
	_found = null
	for id in _wanted.keys():
		if instance_from_id(id) == null: _wanted.erase(id)


## What the waiting figure thinks of.
func wish() -> String:
	return _spec


## Where a figure is saved: one on its way to the car still belongs to its place.
func resting_place(item) -> Vector2:
	return _home if item == waiting else item.saved_position()


# --- Invitation -------------------------------------------------------------

## One small piece of the search in a frame, so that it never shows in the drive.
func _look_around(drive, delta: float) -> void:
	if _found != null:
		_try_goal()
		return
	_quiet -= delta
	if _quiet > 0.0: return
	if _figures.is_empty():
		_figures = _candidates(drive.car)
		if _figures.is_empty(): _quiet = RETRY_SECONDS
		return
	var item = _figures.pop_front()
	if _figures.is_empty(): _quiet = RETRY_SECONDS
	if not _can_ask(item): return
	var circle := circle_near(item, item.global_position, PICKUP_REACH)
	if circle == null: return
	_found = circle
	_asked = item
	_goals = _places(item, circle.position)
	_search(circle)


func _try_goal() -> void:
	var item = _asked
	if _goals.is_empty() or not _can_ask(item):
		_found = null
		return
	var place: Node2D = _goals.pop_front()
	if not _worth_a_ride(item, place): return
	_ask(item, _found, place)
	_found = null
	_goals.clear()
	_figures.clear()


## Whether the car can take `item` to `place` from where the distances were searched.
func _worth_a_ride(item, place) -> bool:
	if not is_instance_valid(place): return false
	# Day may have broken since the goals were listed.
	if _is_tower(place) and not world._walks.gazing.dark(): return false
	var circle := goal_circle_of(item, place)
	if circle == null: return false
	var ride := _way.distance_at(circle.road, circle.offset)
	return ride >= MIN_RIDE and is_finite(ride)


func _ask(item, circle: Circle, place: Node2D) -> void:
	waiting = item
	pickup = circle
	boarding = false
	_wanted[item.get_instance_id()] = place
	_spec = "car>" + _icon_of(place)
	_home = item.position
	_patience = INVITE_SECONDS
	_goal_clock = 1.0
	_wave = 0.0
	item.face(circle.position)
	# Its own bubble only: the pass over everybody runs in Main by itself soon after.
	item.set_wish(_spec, maxf(1.0, 1.0 / world._wish_zoom))
	_publish_circle(circle, false)


func _can_ask(item) -> bool:
	if not is_instance_valid(item) or item.character_kind.is_empty() or not item.visible or item.inside(): return false
	return item.get_parent() == world._cargo_layer and item != world._dragged_cargo and not item.is_moving() and item.walk_goal.is_empty() \
			and not world._walks.gazing.holds(item) # Looking up at the observatory.


## Figures standing near a road not too far away, the best ones first: rather ahead of the
## car than behind it, and rather somebody else than the last time.
func _candidates(car: Node2D) -> Array:
	if car.seats.all(func(seat): return seat.load_item != null): return []
	var network = world._roads.network
	var ahead := Vector2.from_angle(car.rotation)
	var found: Array = []
	for item in world._cargo:
		if not _can_ask(item): continue
		var away: Vector2 = item.global_position - car.position
		var distance := away.length()
		if distance < INVITE_DISTANCE.x or distance > INVITE_DISTANCE.y: continue
		if not network.near(item.global_position, PICKUP_REACH) or world._roads.near_road(item.global_position): continue
		var score := distance - 0.4 * away.dot(ahead) + rng.randf() * 200.0
		if item.get_instance_id() == _last_id: score += 5000.0
		found.append([score, item])
	found.sort_custom(func(a, b): return a[0] < b[0])
	return found.slice(0, 4).map(func(entry): return entry[1])


func _invite(drive, delta: float) -> void:
	var item = waiting
	var there: bool = _stood >= STAND_SECONDS and drive.car.position.distance_to(pickup.position) <= INSIDE
	if not is_instance_valid(item) or item not in world._cargo or item == world._dragged_cargo or not item.visible \
			or item.get_parent() != world._cargo_layer or not item.walk_goal.is_empty() or world._roads.network.serial != _way.serial \
			or (not boarding and item.saved_position().distance_to(_home) > 1.0):
		_release()
		return
	_goal_clock -= delta
	if _goal_clock <= 0.0 or (there and not item.is_moving()):
		_goal_clock = 1.0
		# Somebody else took the last place there: the wish is over.
		if _spot_of(item, _wanted[item.get_instance_id()]).is_empty():
			_release()
			return
	if boarding:
		# The car drove off meanwhile: back to its place, and it goes on waiting.
		if drive.car.speed > FreeDrive.STOPPED_EPSILON or not item.is_moving(): _walk_back(item)
		return
	if item.is_moving(): return
	if there:
		_board(drive.car, item)
		return
	_patience -= delta
	var distance: float = drive.car.position.distance_to(pickup.position)
	if distance > FAR_CAR or (_patience <= 0.0 and distance > NEAR_CAR):
		_release()
		return
	_wave -= delta
	if _wave <= 0.0:
		_wave = WAVE_SECONDS
		item.wave()


## A few calm steps to the car's door, then a small hop onto the free seat.
func _board(car: Node2D, item: Cargo) -> void:
	boarding = true
	var side := car.position + (item.global_position - car.position).normalized() * 22.0
	var target: Vector2 = world._cargo_layer.to_local(side)
	item.walk_to(target, clampf(item.position.distance_to(target) / WALK_SPEED, 0.3, 2.2), func() -> void:
		if is_instance_valid(item) and item == waiting: _sit(item))


func _sit(item: Cargo) -> void:
	if _spot_of(item, _wanted[item.get_instance_id()]).is_empty():
		_release()  # Taken in these few steps; it goes back.
		return
	boarding = false
	var drive = world._free_drive
	var seat = _free_seat(drive.car) if drive != null and drive.active and is_instance_valid(drive.car) else null
	if seat == null or drive.car.speed > FreeDrive.STOPPED_EPSILON:
		_walk_back(item)
		return
	waiting = null
	pickup = null
	seat.load_item = item
	item.place(seat, Vector2.ZERO)
	item.set_wish("")
	item.hop()
	_last_id = item.get_instance_id()
	_publish_circle(null, false)
	_find_passenger(drive.car)
	world._request_save()


## The front seat first.
func _free_seat(car: Node2D) -> Node2D:
	for i in range(car.seats.size() - 1, -1, -1):
		if car.seats[i].load_item == null: return car.seats[i]
	return null


func _walk_back(item: Cargo) -> void:
	boarding = false
	item.walk_to(_home, clampf(item.position.distance_to(_home) / WALK_SPEED, 0.3, 2.2))


## The invitation is over; the figure stands where it stood and lives on.
func _release() -> void:
	if waiting == null: return
	var item = waiting
	if is_instance_valid(item):
		_last_id = item.get_instance_id()
		_wanted.erase(_last_id)
		if item in world._cargo and item.get_parent() == world._cargo_layer and item != world._dragged_cargo and item.walk_goal.is_empty():
			if boarding: _walk_back(item)
			item.set_wish("")
	waiting = null
	pickup = null
	boarding = false
	_quiet = rng.randf_range(QUIET_SECONDS.x, QUIET_SECONDS.y)
	_publish_circle(null, false)


# --- The ride ---------------------------------------------------------------

## Whoever sits in the car: the one already being taken, or the next one.
func _find_passenger(car: Node2D) -> void:
	if passenger != null and is_instance_valid(passenger) and passenger.get_parent() in car.seats: return
	if passenger != null: _drop_passenger()
	for seat in car.seats:
		var item = seat.load_item
		if not is_instance_valid(item) or item.character_kind.is_empty() or not item.visible: continue
		if passenger == null or (_wanted.has(item.get_instance_id()) and not _wanted.has(passenger.get_instance_id())): passenger = item
	if passenger == null: return
	var kept = _wanted.get(passenger.get_instance_id())
	if is_instance_valid(kept): _go_to(kept)
	_goal_clock = 0.0 if goal == null else 1.0
	_publish_passenger()


func _drop_passenger() -> void:
	if passenger == null: return
	passenger = null
	_forget_goal()
	_goals.clear()
	_quiet = rng.randf_range(QUIET_SECONDS.x, QUIET_SECONDS.y)
	_publish_passenger()


func _forget_goal() -> void:
	goal = null
	goal_circle = null
	_driven_road = -1
	world.world_state.lift_way = null
	_publish_circle(null, false)


## The way to `place`, if there is one; the arrow is found along it.
func _go_to(place: Node2D) -> bool:
	var circle := goal_circle_of(passenger, place)
	if circle == null: return false
	goal = place
	goal_circle = circle
	_wanted[passenger.get_instance_id()] = place
	_search(circle)
	_way_clock = 0.0
	_publish_circle(circle, true)
	return true


func _ride(drive, delta: float) -> void:
	_goal_clock -= delta
	if goal != null:
		if _way.serial != world._roads.network.serial and not _go_to(goal): _lose_goal()
		elif _goal_clock <= 0.0:
			_goal_clock = 1.0
			# Somebody was quicker, or the place is gone: another goal, calmly.
			if not is_instance_valid(goal) or _spot_of(passenger, goal).is_empty(): _lose_goal()
			# The way on foot to an observatory can be closed too: another circle there, or another goal.
			elif _is_tower(goal) and _tower_goals(passenger, goal, goal_circle.kerb).is_empty(): _leave_circle()
		if goal == null: return
		if _stood >= STAND_SECONDS and drive.car.position.distance_to(goal_circle.position) <= INSIDE:
			_get_out_at_goal()
			return
		_way_clock -= delta
		if _way_clock <= 0.0:
			_way_clock = WAY_SECONDS
			_show_way(drive)
	else: _choose_goal(drive)


## Nobody can get out in the goal's circle any more: another circle there, or another goal,
## but never the same circle again.
func _leave_circle() -> void:
	var refused := goal_circle.position
	if not _go_to(goal) or goal_circle.position.is_equal_approx(refused): _lose_goal()


func _lose_goal() -> void:
	_wanted.erase(passenger.get_instance_id())
	_forget_goal()
	_goal_clock = 0.0
	_publish_passenger()


## A passenger without a goal (after loading, put in by hand, or its goal is gone): one
## place is tried in a frame, from where the car is.
func _choose_goal(drive) -> void:
	if not _goals.is_empty():
		var place: Node2D = _goals.pop_front()
		if _worth_a_ride(passenger, place) and _go_to(place):
			_goals.clear()
			_goal_clock = 1.0
			_publish_passenger()
		return
	if _goal_clock > 0.0: return
	_goal_clock = RETRY_SECONDS
	var here := _road_at(drive)
	if here == null: return
	_goals = _places(passenger, here.position)
	_search(here)


func _get_out_at_goal() -> void:
	var item := passenger
	var spot := _spot_of(item, goal)
	var kerb := goal_circle.kerb
	var route := PackedVector2Array([kerb])
	if not spot.is_empty() and _is_tower(goal):
		var choices := _tower_goals(item, goal, kerb)
		if choices.is_empty():
			_leave_circle()
			return
		# In or beside the step, as often as on a visit on foot.
		var inside: bool = rng.randf() < world._walks.gazing.inside_share
		var liked := choices.filter(func(choice): return (choice.slot == TowerGazing.ENTER) == inside)
		spot = choices[0] if liked.is_empty() else liked[0]
	if spot.is_empty():
		_lose_goal()
		return
	_leave_seat(item)
	world._walks._set_off(item, spot, route)
	item.hop()
	world._request_save()


func _leave_seat(item: Cargo) -> void:
	item.get_parent().load_item = null
	_wanted.erase(item.get_instance_id())
	_last_id = item.get_instance_id()
	_drop_passenger()


## The child's tap on the portrait: out at the nearest safe place. False when there is
## none, or the car still drives: the passenger stays seated.
func let_out() -> bool:
	var drive = world._free_drive
	if passenger == null or drive == null or not drive.can_serve(true) or drive.support != null or drive.on_rails(): return false
	var from: Vector2 = drive.car.position
	if world._roads.network.junctions.any(func(at): return at.distance_to(from) < JUNCTION_CLEAR * 0.6): return false
	var at: Vector2 = world._walks.spot_beside(passenger, from, drive.car.rotation)
	if not at.is_finite(): return false
	drive._snap_stop()
	var item := passenger
	_leave_seat(item)
	var layer: Node2D = world._cargo_layer
	item.place(layer, layer.to_local(item.global_position), false)
	item.walk_to(layer.to_local(at), clampf(from.distance_to(at) / WALK_SPEED, 0.4, 2.0), func() -> void:
		if is_instance_valid(item): item.hop(true), true)
	world._request_save()
	return true


# --- Goals and circles ------------------------------------------------------

## The places a figure can wish for with a free place there, those of its present wish first.
func _places(item, from: Vector2) -> Array:
	var all: Array = []
	for spot in world.play_spots(item, []):
		var feature = instance_from_id(spot.feature)
		if not spot.free or feature in all: continue
		# Its own house comes before a stranger's.
		if spot.slot == "door" and not spot.own and is_instance_valid(item.home): continue
		all.append(feature)
	all.append_array(world.riding_stations())
	all.append_array(world.riding_bus_stops())
	# After dark the observatories together are one goal among the others; the rest of them
	# are tried last, when the roads lead to nothing else.
	var towers := _open_towers(item) if world._walks.gazing.dark() else []
	if not towers.is_empty(): all.append(towers.pop_at(rng.randi() % towers.size()))
	var first: Array = []
	var rest: Array = []
	while not all.is_empty():
		var place: Node2D = all.pop_at(rng.randi() % all.size())
		if place.global_position.distance_to(from) < MIN_RIDE * 0.6: continue
		if not item.wish.is_empty() and _icon_of(place).begins_with(item.wish.rstrip("0123456789")): first.append(place)
		else: rest.append(place)
	return first + rest + towers.filter(func(tower): return tower.global_position.distance_to(from) >= MIN_RIDE * 0.6)


## The observatories with room for `item`, outside or inside.
func _open_towers(item) -> Array:
	var towers: Array = []
	for spot in _all_tower_goals(item):
		var tower = instance_from_id(spot.feature)
		if tower not in towers: towers.append(tower)
	return towers


## The free places at all observatories; who holds which place is listed once for them.
func _all_tower_goals(item) -> Array:
	var gazing = world._walks.gazing
	gazing.begin_pass()
	var found: Array = gazing.goals(item)
	gazing.end_pass()
	return found


static func _is_tower(place) -> bool:
	return "kind" in place and place.kind == TowerGazing.WISH


## The free places at `tower` with open ground from `kerb`, or all of them without one.
func _tower_goals(item, tower: Node2D, kerb := Vector2.INF) -> Array:
	var found: Array = _all_tower_goals(item).filter(func(spot): return spot.feature == tower.get_instance_id())
	if not kerb.is_finite() or found.is_empty(): return found
	# From the same point as the circle is chosen from (`goal_circle_of`), whose kerb lies
	# at most `KERB` beside it.
	if kerb.distance_to(_approach(tower)) > GOAL_REACH + KERB: return []
	var walks = world._walks
	walks._begin_session_for(item.get_instance_id())
	found = found.filter(func(spot): return walks.open_ground(kerb, spot.point, item, tower))
	walks._end_session_for(item.get_instance_id())
	return found


## The ground before the door of `tower`; the circle is looked for around it.
static func _approach(tower: Node2D) -> Vector2:
	return tower.to_global(Vector2(0, TowerGazing.SPOT_Y))


static func _is_stop(place) -> bool:
	return "kind" in place and place.kind in FeatureKinds.BUS_STOPS


static func _icon_of(place) -> String:
	if not "kind" in place: return "trip%d" % place.flag
	if _is_stop(place): return "bus%d" % place.flag
	return "house" if place.is_house() else String(place.kind)


## The free place for `item` at `place` as the walks know it, or {}.
func _spot_of(item, place) -> Dictionary:
	if not is_instance_valid(place) or place.is_queued_for_deletion(): return {}
	if not "kind" in place or _is_stop(place):
		if place not in world._features and place not in world._all_stations(): return {}
		var local = world._helpers.free_spot(place)
		if local == null: return {}
		return {"feature": place.get_instance_id(), "slot": "platform", "point": place.to_global(local), "dest": place, "local": local, "free": true, "boarding": true}
	if _is_tower(place):
		var free := _tower_goals(item, place)
		return {} if free.is_empty() else free[0]
	for spot in world.play_spots(item, []):
		if spot.free and spot.feature == place.get_instance_id(): return spot
	return {}


## The circle by the gate, door or platform of `place`, or null.
func goal_circle_of(item, place) -> Circle:
	if is_instance_valid(place) and _is_tower(place):
		if place.is_queued_for_deletion(): return null
		var points: Array = _tower_goals(item, place).map(func(free): return free.point)
		return null if points.is_empty() else circle_near(item, _approach(place), GOAL_REACH, place, points)
	var spot := _spot_of(item, place)
	if spot.is_empty(): return null
	return circle_near(item, spot.get("approach", spot.point), GOAL_REACH, place)


## The nearest good place for a circle on a road around `point`, from where a figure can
## walk between the two over open ground, or null. With `points` any of them will do.
func circle_near(item, point: Vector2, reach: float, destination: Node2D = null, points: Array = [point]) -> Circle:
	var network = world._roads.network
	var found: Array = []
	for id in network.candidates(point - Vector2.ONE * reach, point + Vector2.ONE * reach):
		var segment: Dictionary = network.segments[id]
		if segment.road >= world._roads.paths.size(): continue
		var way: Vector2 = (segment.b - segment.a) / segment.span
		var nearest := clampf((point - segment.a).dot(way), 0.0, segment.span)
		var from := nearest - floorf(minf(nearest, reach) / SPOT_STEP) * SPOT_STEP
		while from <= segment.span and from <= nearest + reach:
			var at: Vector2 = segment.a + way * from
			var distance := at.distance_to(point)
			if distance <= reach: found.append([distance, at, segment.road, segment.start + from, way])
			from += SPOT_STEP
	found.sort_custom(func(a, b): return a[0] < b[0])
	world._free_drive.ensure_obstacles()
	var junctions: Array = network.junctions.filter(func(at): return at.distance_to(point) < reach + JUNCTION_CLEAR)
	var walks = world._walks
	walks._begin_session_for(item.get_instance_id())
	var result: Circle = null
	for entry in found:
		var at: Vector2 = entry[1]
		if junctions.any(func(junction): return junction.distance_to(at) < JUNCTION_CLEAR): continue
		var side: Vector2 = entry[4].orthogonal()
		var kerb := at + side * (KERB if side.dot(point - at) >= 0.0 else -KERB)
		if world._roads.near_road(kerb) or not _circle_fits(at, entry[4]): continue
		if not (walks.open_ground(point, kerb, item) if destination == null else points.any(func(at_goal): return walks.open_ground(kerb, at_goal, item, destination))): continue
		result = Circle.new()
		result.position = at
		result.road = entry[2]
		result.offset = entry[3]
		result.kerb = kerb
		break
	walks._end_session_for(item.get_instance_id())
	return result


func _circle_fits(at: Vector2, way: Vector2) -> bool:
	if world._landscape.near_rail(at, RAIL_CLEAR) or world._streams.near_water(at, WATER_CLEAR): return false
	var bridges = world._free_drive.obstacles.bridges
	if not bridges.is_empty():
		for along in [-Art.RADIUS, 0.0, Art.RADIUS]:
			if bridges.support_at(at + way * along) != null: return false
	for crossing in world._walkways.pedestrian_crossings.roads:
		if crossing.point.distance_to(at) < ZEBRA_CLEAR: return false
	for feature in world._features:
		if feature.kind in ["bus_stop", "bus_terminal", "warehouse"] and FreeDrive.bay_pose(feature).origin.distance_to(at) < BAY_CLEAR: return false
	return true


# --- The way ----------------------------------------------------------------

func _search(circle: Circle) -> void:
	_way.search(world._roads.network, circle.road, circle.offset)


## The road under the car as a place, or null in the meadow. A car keeps to its road where
## another one passes over it.
func _road_at(drive) -> Circle:
	var network = world._roads.network
	var here := Circle.new()
	here.position = drive.car.position
	if drive.support != null:
		here.road = drive.support.road
		here.offset = drive.support.offset
	else:
		var best := ROAD_REACH
		for id in network.candidates(here.position - Vector2.ONE * ROAD_REACH, here.position + Vector2.ONE * ROAD_REACH):
			var segment: Dictionary = network.segments[id]
			var at := Geometry2D.get_closest_point_to_segment(here.position, segment.a, segment.b)
			var distance := at.distance_to(here.position)
			if distance > ROAD_REACH: continue
			if segment.road == _driven_road: distance -= SAME_ROAD
			if distance >= best: continue
			best = distance
			here.road = segment.road
			here.offset = segment.start + segment.a.distance_to(at)
	_driven_road = here.road
	return here if here.road >= 0 else null


func _show_way(drive) -> void:
	var shown: WorldState.LiftWay = world.world_state.lift_way
	if shown == null:
		shown = WorldState.LiftWay.new()
		world.world_state.lift_way = shown
	var car: Node2D = drive.car
	shown.distance = car.position.distance_to(goal_circle.position)
	var direction := goal_circle.position - car.position
	var here := _road_at(drive)
	if here != null and shown.distance > STRAIGHT_REACH:
		var ahead := _way.ahead(here.road, here.offset, Vector2.from_angle(car.rotation), LOOK_TO + drive.drive_speed * LOOK_TO_PER_SPEED)
		if ahead != Vector2.ZERO: direction = ahead
	if direction.length() > 1.0: shown.heading = direction.angle()


# --- For the views ----------------------------------------------------------

func _publish_circle(circle: Circle, at_goal: bool) -> void:
	var shown: WorldState.LiftCircle = null
	if circle != null:
		shown = WorldState.LiftCircle.new()
		shown.position = circle.position
		shown.road = circle.road
		shown.road_offset = circle.offset
		shown.goal = at_goal
	elif world.world_state.lift_circle == null: return
	world.world_state.publish_lift_circle(shown)


func _publish_passenger() -> void:
	var shown: WorldState.LiftPassenger = null
	if passenger != null:
		shown = WorldState.LiftPassenger.new()
		shown.id = passenger.get_instance_id()
		shown.kind = passenger.character_kind
		shown.color = passenger.person_color
		shown.look = passenger.display_look()
		shown.goal = _icon_of(goal) if goal != null else ""
	world.world_state.lift_passenger = shown
