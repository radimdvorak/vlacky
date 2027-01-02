extends RefCounted
## Now and then a figure walks to an observatory, looks up at it for a while and goes on.
## This only chooses who goes when and times the look; the way there is an ordinary walk of
## `figure_walks.gd`. Nothing is reserved or saved: a spot is taken while a figure stands on
## it or walks to it, and a visit ends as soon as anything else moves the figure or the tower.
## A figure saved in front of a tower loads as an ordinary figure standing there.
const Art := preload("res://scripts/observatory_art.gd")
## Just past the step's front edge (and the tower's bounds, so no walk to a spot leads
## through the tower), left and right of the step so that the door stays free.
const SPOT_X := 30.0
const SPOT_Y := Art.GROUND_CENTER.y + Art.STEP_FRONT_M * Art.PX_PER_M + 6.0
## Walk goal slots and their places in the tower's frame.
const SPOTS := {"look_left": Vector2(-SPOT_X, SPOT_Y), "look_right": Vector2(SPOT_X, SPOT_Y)}
## Mean simulated seconds between two visits; everything but these phases is rare.
const WAIT_DARK := 90.0
const WAIT_LIGHT := 360.0
const DARK_PHASES := ["evening", "night"]
## How long nobody having a way there puts the next try off.
const RETRY_WAIT := 5.0
const LOOK_MIN := 15.0
const LOOK_MAX := 30.0
## Another figure this near a spot holds it.
const TAKEN_REACH := 18.0
const SEED := 20270102

var walks
var _rng := RandomNumberGenerator.new()
## What is left until the next visit, as a share of the phase's mean wait, so that a new
## phase of the day counts at once; negative before the first observatory.
var _due := -1.0
## Figures looking up now.
var _visits: Array = []


func _init(owner_walks) -> void:
	walks = owner_walks
	_rng.seed = SEED


## Whether the figure is on its way to a tower or looking up at it.
func holds(item) -> bool:
	if item.walk_goal.get("slot", "") in SPOTS: return true
	for visit in _visits:
		if is_instance_valid(visit.item) and visit.item == item: return true
	return false


## A world or a history state was put back: nobody is looking up any more.
func forget_visits() -> void:
	_visits.clear()


## The walk goal of one spot of `tower`, or {} while another figure has it.
func spot(tower: Node2D, slot: String, item) -> Dictionary:
	var point := tower.to_global(SPOTS[slot])
	if walks._aside_min_distance(item, point) < TAKEN_REACH: return {}
	for other in walks.world._cargo:
		if other != item and other.walk_goal.get("node") == tower and other.walk_goal.get("slot") == slot: return {}
	return {"feature": tower.get_instance_id(), "slot": slot, "point": point, "free": true}


## Every half second of the walks: sends somebody when it is time.
func tick(elapsed: float) -> void:
	var world = walks.world
	var towers: Array = world._features.filter(func(feature) -> bool: return feature.kind == "observatory" and feature.visible and not feature.preview)
	if towers.is_empty():
		_due = -1.0
		return
	if _due < 0.0: _due = _rng.randf_range(0.6, 1.4)
	var wait := WAIT_DARK if world._day_phase in DARK_PHASES else WAIT_LIGHT
	_due -= elapsed / wait
	if _due > 0.0: return
	_due = _rng.randf_range(0.6, 1.4) if _send(towers) else RETRY_WAIT / wait


func _send(towers: Array) -> bool:
	var world = walks.world
	var people: Array = world._cargo.filter(_may_go.bind(towers))
	if people.is_empty(): return false
	# One figure a try: a route search is the costly part.
	var item = people[_rng.randi() % people.size()]
	var spots: Array = []
	for tower in towers:
		for slot in SPOTS:
			var free := spot(tower, slot, item)
			if not free.is_empty(): spots.append(free)
	spots.sort_custom(func(a, b) -> bool: return a.point.distance_squared_to(item.global_position) < b.point.distance_squared_to(item.global_position))
	for free in spots:
		var planned: Dictionary = walks._plan_route(item, free, item.global_position, walks.REACH_APPROACH, instance_from_id(free.feature), {})
		if planned.is_empty(): continue
		item.set_wish("")
		walks._set_off(item, planned.spot, planned.route)
		return true
	return false


## A figure standing on the ground with nothing under way, or one that has played long
## enough in a yard. Nobody already standing at a tower is shuffled to its other spot.
func _may_go(item, towers: Array) -> bool:
	var world = walks.world
	if not is_instance_valid(item) or item.character_kind.is_empty() or not item.visible or item.inside(): return false
	if item.is_moving() or item == world._dragged_cargo or item == world._lifts.waiting or holds(item): return false
	if not item.walk_goal.is_empty() or not item.journey_wish.is_empty() or is_instance_valid(item.trip_to): return false
	if item.get_parent() != world._cargo_layer:
		if not (world._in_yard(item) and item.play_time >= world.PLAY_WISH_SECONDS): return false
	for tower in towers:
		for slot in SPOTS:
			if tower.to_global(SPOTS[slot]).distance_to(item.global_position) < TAKEN_REACH: return false
	return true


## The walk has reached its spot: the look starts, unless somebody was put there meanwhile.
func arrive(item, goal: Dictionary) -> void:
	var tower = instance_from_id(goal.feature)
	if tower == null or walks._aside_min_distance(item, item.global_position) < TAKEN_REACH:
		walks.step_aside(item)
		return
	_visits.append({"item": item, "tower": tower, "transform": tower.global_transform,
		"stamp": item.movement_stamp(), "left": _rng.randf_range(LOOK_MIN, LOOK_MAX), "faced": false})
	item.set_wish("")


## Every frame while somebody looks up; the time of the look stands still in a pause.
func step(delta: float) -> void:
	if _visits.is_empty(): return
	var world = walks.world
	for visit in _visits.duplicate():
		if not _lasts(visit):
			_visits.erase(visit)
			continue
		var item = visit.item
		# Only once the arriving walk is over does the figure turn (the 3D view shows it).
		if not visit.faced and not item.is_moving():
			item.face(visit.tower.to_global(Art.GROUND_CENTER))
			visit.faced = true
		if world.simulation_paused: continue
		visit.left -= delta
		if visit.left <= 0.0: _visits.erase(visit)


func _lasts(visit: Dictionary) -> bool:
	if not is_instance_valid(visit.item) or not is_instance_valid(visit.tower): return false
	var world = walks.world
	var item = visit.item
	if item.movement_stamp() != visit.stamp or item == world._dragged_cargo or not item.visible: return false
	if item.get_parent() != world._cargo_layer: return false
	return walks._feature_live(visit.tower) and visit.tower.global_transform == visit.transform
