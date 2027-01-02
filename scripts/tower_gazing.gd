extends RefCounted
## Now and then a figure walks to an observatory, looks up at it for a while and goes on.
## This only chooses who goes when and times the look. After dark the chosen figure just gets
## the wish "observatory" and walks there like to any other place, by train and bus too; the
## rare visits by day are walked without a bubble. Nothing is reserved or saved: a spot is
## taken while a figure stands on it or walks to it, and a visit ends as soon as anything
## else moves the figure or the tower. When the look is over the figure steps off the spot,
## so that it is free for the next one.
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
## The wish after dark (see `FigureWalks.WISHES`).
const WISH := "observatory"
## A figure let go this near a spot (screen pixels, at most `DROP_MAX`) or on the tower
## takes a free spot.
const DROP_SCREEN := 30.0
const DROP_MAX := 38.0
## Another figure this near a spot holds it.
const TAKEN_REACH := 18.0
## Where a figure that has looked enough may step to: away from its spot, in the tower's
## frame, `x` outwards from the door. Footpath nodes around are the further choices.
const AWAY := [Vector2(28, 24), Vector2(46, 2), Vector2(56, 40), Vector2(26, 60), Vector2(82, 16), Vector2(80, 66), Vector2(44, 90), Vector2(112, 40)]
const AWAY_NODES_REACH := 170.0
## Room kept to other figures and to the spots when stepping away.
const AWAY_CLEAR := 24.0
const AWAY_TRIES := 3
## Still boxed in after those tries, it goes on trying this seldom until there is a way.
const BLOCKED_WAIT := 15.0
## A figure this exactly on a spot in a restored world was looking up when it was saved.
const ON_SPOT := 0.5
const SEED := 20270102

var walks
var _rng := RandomNumberGenerator.new()
## What is left until the next visit, as a share of the phase's mean wait, so that a new
## phase of the day counts at once; negative before the first observatory.
var _due := -1.0
## Figures looking up now.
var _visits: Array = []
## The observatories, listed anew only when the world has changed; see `_towers`.
var _listed: Array = []
var _listed_key := Vector3i(-1, -1, -1)


func _init(owner_walks) -> void:
	walks = owner_walks
	_rng.seed = SEED


## Whether the figure is on its way to a tower or looking up at it.
func holds(item) -> bool:
	return item.walk_goal.get("slot", "") in SPOTS or looking(item)


func looking(item) -> bool:
	for visit in _visits:
		if is_instance_valid(visit.item) and visit.item == item: return true
	return false


## A world or a history state was put back: nobody is looking up any more.
func forget_visits() -> void:
	_visits.clear()


## A loaded or a new world starts the visits from the beginning, so that it replays alike.
func reset() -> void:
	_visits.clear()
	_due = -1.0
	_rng.seed = SEED
	_listed_key = Vector3i(-1, -1, -1)
	_listed = []
	walks._clock = 0.0


## After a world or a history state was put back: whoever stands exactly on a spot goes on
## looking up and then steps off it. Nothing of a visit is saved.
func resume_visits() -> void:
	var world = walks.world
	var towers := _towers()
	if towers.is_empty(): return
	for item in world._cargo:
		if item.character_kind.is_empty() or not item.visible or item.inside() or item.get_parent() != world._cargo_layer or not item.walk_goal.is_empty(): continue
		var at: Vector2 = world._cargo_layer.to_global(item.saved_position())
		for tower in towers:
			for slot in SPOTS:
				if tower.to_global(SPOTS[slot]).distance_to(at) < ON_SPOT: _take_spot(item, tower)


func _towers() -> Array:
	var world = walks.world
	var state = world.world_state
	var key := Vector3i(state.revision, state.generation, world._features.size())
	if key != _listed_key:
		_listed_key = key
		_listed = world._features.filter(func(feature) -> bool: return feature.kind == "observatory")
	if _listed.is_empty(): return _listed
	return _listed.filter(func(tower) -> bool: return is_instance_valid(tower) and tower.visible and not tower.preview)




func dark() -> bool:
	return walks.world._day_phase in DARK_PHASES


## The free spots of all observatories for `item`, nearest first: walk goals shaped like
## those of `Main.play_spots`.
func free_spots(item) -> Array:
	var spots: Array = []
	for tower in _towers():
		for slot in SPOTS:
			var free := spot(tower, slot, item)
			if not free.is_empty(): spots.append(free)
	spots.sort_custom(func(a, b) -> bool: return a.point.distance_squared_to(item.global_position) < b.point.distance_squared_to(item.global_position))
	return spots


func has_free_spot(item) -> bool:
	for tower in _towers():
		for slot in SPOTS:
			if not spot(tower, slot, item).is_empty(): return true
	return false


## The tower a figure carried to `at` is over or close to, or null.
func tower_under(at: Vector2) -> Node2D:
	var reach := minf(DROP_MAX, walks.world._screen_radius(DROP_SCREEN))
	for tower in _towers():
		if tower.house_hit(at) or _by_a_spot(at, [tower], reach): return tower
	return null


## The free spot a figure let go at `at` takes, the nearest one first, or {}.
func drop_spot(item, at: Vector2) -> Dictionary:
	var tower := tower_under(at)
	if tower == null: return {}
	var best := {}
	for slot in SPOTS:
		var free := spot(tower, slot, item)
		if not free.is_empty() and (best.is_empty() or at.distance_squared_to(free.point) < at.distance_squared_to(best.point)): best = free
	return best


## The child has put the figure on a spot (see `drop_spot`): it looks up, by day too.
func take_dropped(item, goal: Dictionary) -> void:
	_look(item, instance_from_id(goal.feature))


## While a figure is carried, a tower with a free spot shows the ring a free door shows.
func update_hints(carried) -> void:
	for tower in _towers():
		var hint := 0
		if carried != null and not carried.character_kind.is_empty() and not drop_spot(carried, tower.door_global()).is_empty():
			hint = 2 if tower_under(carried.global_position) == tower else 1
		tower.set_door_hint(hint)


## The walk goal of one spot of `tower`, or {} while another figure has it.
func spot(tower: Node2D, slot: String, item) -> Dictionary:
	var point := tower.to_global(SPOTS[slot])
	if not walks.ground_clear(point): return {}
	if _stayed_on(item, point): return {}
	for other in walks.world._cargo:
		if other != item and other.walk_goal.get("node") == tower and other.walk_goal.get("slot") == slot: return {}
	return {"feature": tower.get_instance_id(), "slot": slot, "point": point, "free": true}


## Whether another figure stays at `point`. One only passing by on its own walk does not
## hold it; one heading for a spot is known by its walk goal.
func _stayed_on(item, point: Vector2) -> bool:
	for other in walks.world._cargo:
		if other == item or other.character_kind.is_empty() or not other.visible or not other.walk_goal.is_empty(): continue
		if walks._aside_target_global(other).distance_to(point) < TAKEN_REACH: return true
	return false


## Every half second of the walks: sends somebody when it is time.
func tick(elapsed: float) -> void:
	var world = walks.world
	var towers := _towers()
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
	var spots := free_spots(item)
	if spots.is_empty(): return false
	# One route search a try, so any free spot may be the one: an unreachable one does
	# not stand in the way of the others for good.
	var free: Dictionary = spots[_rng.randi() % spots.size()]
	var planned: Dictionary = walks._plan_route(item, free, item.global_position, walks.REACH_APPROACH, instance_from_id(free.feature), {})
	if not dark():
		if planned.is_empty(): return false
		item.set_wish("")
		walks._set_off(item, planned.spot, planned.route)
		return true
	# After dark the figure only wishes for it, when there is a way on foot or by train
	# and bus; the walks take it from there, after their usual patience.
	if planned.is_empty() and walks.plan_transit(item, WISH).is_empty(): return false
	item.set_wish(WISH, maxf(1.0, 1.0 / world._wish_zoom))
	walks.be_patient(item)
	return true


## A figure standing on the ground with nothing under way, or one that has played long
## enough in a yard. Nobody already standing at a tower is shuffled to its other spot.
func _may_go(item, towers: Array) -> bool:
	var world = walks.world
	if not is_instance_valid(item) or item.character_kind.is_empty() or not item.visible or item.inside(): return false
	if item.is_moving() or item == world._dragged_cargo or item == world._lifts.waiting or holds(item) or item.wish == WISH: return false
	if not item.walk_goal.is_empty() or not item.journey_wish.is_empty() or is_instance_valid(item.trip_to): return false
	if item.get_parent() != world._cargo_layer:
		if not (world._in_yard(item) and item.play_time >= world.PLAY_WISH_SECONDS): return false
	return not _by_a_spot(item.global_position, towers, TAKEN_REACH)


## The walk has reached its spot.
func arrive(item, goal: Dictionary) -> void:
	var tower = instance_from_id(goal.feature)
	if tower == null:
		walks.step_aside(item)
		return
	_take_spot(item, tower)


## A figure on a spot looks up, unless somebody stays there or the world was built over it:
## then it steps off, or waits there for a way out.
func _take_spot(item, tower: Node2D) -> void:
	if walks.ground_clear(item.global_position) and not _stayed_on(item, item.global_position):
		_look(item, tower)
	elif not _leave(item, tower):
		_look(item, tower)
		_visits.back().left = BLOCKED_WAIT
		_visits.back().tries = AWAY_TRIES


func _look(item, tower: Node2D) -> void:
	_visits.append({"item": item, "tower": tower, "transform": tower.global_transform,
		"stamp": item.movement_stamp(), "left": _rng.randf_range(LOOK_MIN, LOOK_MAX), "faced": false, "tries": 0})
	# The wish, and a journey to it, are fulfilled.
	item.journey_wish = ""
	item.trip_to = null
	item.set_wish("")


## A few steps to free ground off the spots; false when there is none to walk to straight.
func _leave(item, tower: Node2D) -> bool:
	# One planning session, so that the obstacles are listed once for all the choices.
	var id: int = item.get_instance_id()
	walks._begin_session_for(id)
	var left := _step_off(item, tower)
	walks._end_session_for(id)
	return left


func _step_off(item, tower: Node2D) -> bool:
	var world = walks.world
	var from: Vector2 = item.global_position
	var local := tower.to_local(from)
	var side := -1.0 if local.x < 0.0 else 1.0
	var points: Array = AWAY.map(func(away) -> Vector2: return tower.to_global(local + Vector2(away.x * side, away.y)))
	var nodes: Array = []
	for i in world._walkways._nodes_near_buckets(from, AWAY_NODES_REACH):
		nodes.append(world._walkways._nodes[i])
	nodes.sort_custom(func(a, b) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	points.append_array(nodes)
	var towers := _towers()
	for point in points:
		if _by_a_spot(point, towers, AWAY_CLEAR) or walks._aside_min_distance(item, point) < AWAY_CLEAR: continue
		if not walks.ground_clear(point) or not walks.open_ground(from, point, item): continue
		item.walk_to(item.get_parent().to_local(point), clampf(from.distance_to(point) / walks.WALK_SPEED, 0.3, 4.0))
		return true
	return false


func _by_a_spot(point: Vector2, towers: Array, reach: float) -> bool:
	for tower in towers:
		for slot in SPOTS:
			if tower.to_global(SPOTS[slot]).distance_to(point) < reach: return true
	return false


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
		if visit.left > 0.0: continue
		if _leave(item, visit.tower):
			_visits.erase(visit)
			continue
		# Boxed in: it stays and tries again, soon at first and then now and again.
		visit.tries += 1
		visit.left = RETRY_WAIT if visit.tries < AWAY_TRIES else BLOCKED_WAIT


func _lasts(visit: Dictionary) -> bool:
	if not is_instance_valid(visit.item) or not is_instance_valid(visit.tower): return false
	var world = walks.world
	var item = visit.item
	if item.movement_stamp() != visit.stamp or item == world._dragged_cargo or not item.visible: return false
	if item.get_parent() != world._cargo_layer: return false
	return walks._feature_live(visit.tower) and visit.tower.global_transform == visit.transform
