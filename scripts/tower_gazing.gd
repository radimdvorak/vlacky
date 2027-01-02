extends RefCounted
## Now and then a figure walks to an observatory, looks up at it for a while or goes in
## through its door for longer, and goes on.
## This only chooses who goes when and times the look. After dark the chosen figure just gets
## the wish "observatory" and walks there like to any other place, by train and bus too; the
## rare visits by day are walked without a bubble. Nothing is reserved or saved: a spot is
## taken while a figure stands on it or walks to it, and a visit ends as soon as anything
## else moves the figure or the tower. When the look is over the figure steps off the spot,
## so that it is free for the next one.
## A figure inside is stored like one in a house: a hidden child of the tower with the slot
## `Cargo.TOWER`. Its `play_time` (saved) times the stay, so it follows a moved or turned
## tower and comes out after a load or an Undo too. The tower is nobody's home.
const Art := preload("res://scripts/observatory_art.gd")
const Cargo := preload("res://scripts/cargo.gd")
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
## The walk goal slot at the door: the figure goes in.
const ENTER := "enter"
## How many figures fit inside; only a full tower with no free spot is not wished for.
const INSIDE_MAX := 6
## Simulated seconds a figure stays inside, different for each.
const STAY_MIN := 30.0
const STAY_MAX := 60.0
## Seconds between two figures coming out of one door.
const OUT_GAP := 2.0
## Where the figures inside a deleted tower are left, around the middle of its ground.
const LEFT_BEHIND := [Vector2(-28, -6), Vector2(0, -6), Vector2(28, -6), Vector2(-28, 22), Vector2(0, 22), Vector2(28, 22)]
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
## Where a figure coming out of the door heads first, from the door in the tower's frame:
## forward between the spots, clear of the wall. `AWAY` follows when that is taken.
const OUT := [Vector2(12, 76), Vector2(-12, 76), Vector2(0, 94), Vector2(30, 100), Vector2(-30, 100)]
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
## How often a figure leans to going in.
var inside_share := 0.5
## Per figure: whether it would rather go in than look from outside.
var _lean: Dictionary = {}
## Per figure inside: after how many seconds it comes out.
var _stay: Dictionary = {}
## While a wish pass or a planning session runs, who holds which place is listed once
## (`begin_pass`/`end_pass`); outside one it is read live.
var _pass_depth := 0
var _pass: Dictionary = {}
## Per tower: seconds until the next figure may come out.
var _door_busy: Dictionary = {}
## Per tower: how many times in a row the next figure found its way out taken.
var _held_back: Dictionary = {}
## The observatories, listed anew only when the world has changed; see `_towers`.
var _listed: Array = []
var _listed_key := Vector3i(-1, -1, -1)


func _init(owner_walks) -> void:
	walks = owner_walks
	_rng.seed = SEED


func begin_pass() -> void:
	_pass_depth += 1


func end_pass() -> void:
	_pass_depth -= 1
	if _pass_depth <= 0:
		_pass_depth = 0
		_pass = {}


## `heading`: figures walking to each [tower id, slot]; `staying`: [figure, point] of the
## figures that stay somewhere; `clear`: whether the ground of a place is free.
func _occupancy() -> Dictionary:
	if _pass_depth > 0 and not _pass.is_empty(): return _pass
	var heading_to := {}
	var staying: Array = []
	for item in walks.world._cargo:
		if not item.walk_goal.is_empty():
			var slot = item.walk_goal.get("slot")
			var node = item.walk_goal.get("node")
			if (slot in SPOTS or slot == ENTER) and is_instance_valid(node):
				var key := [node.get_instance_id(), slot]
				if not heading_to.has(key): heading_to[key] = []
				heading_to[key].append(item)
		elif not item.character_kind.is_empty() and item.visible:
			staying.append([item, walks._aside_target_global(item)])
	var listed := {"heading": heading_to, "staying": staying, "clear": {}}
	if _pass_depth > 0: _pass = listed
	return listed


## How many others than `item` walk to `slot` of `tower`.
func _heading_to(tower: Node2D, slot: String, item) -> int:
	var others: Array = _occupancy().heading.get([tower.get_instance_id(), slot], [])
	return others.size() - others.count(item)


## Whether the ground at a place is free.
func _clear(point: Vector2) -> bool:
	var known: Dictionary = _occupancy().clear
	if not known.has(point): known[point] = walks.ground_clear(point)
	return known[point]


## Whether the figure is on its way to a tower or looking up at it.
func holds(item) -> bool:
	return heading(item) or looking(item)


## Whether the figure walks to a spot or to the door of a tower.
func heading(item) -> bool:
	var slot = item.walk_goal.get("slot", "")
	return slot in SPOTS or slot == ENTER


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
	_lean.clear()
	_stay.clear()
	_door_busy.clear()
	_held_back.clear()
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
			# One saved on its way out is restored in the doorway: it steps off at once.
			if at.distance_to(front(tower)) < TAKEN_REACH or at.distance_to(tower.door_global()) < TAKEN_REACH:
				_look(item, tower)
				_visits.back().left = 0.0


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


## Whether some tower can take the figure, outside or inside.
func can_visit(item) -> bool:
	for tower in _towers():
		if not door(tower, item).is_empty(): return true
		for slot in SPOTS:
			if not spot(tower, slot, item).is_empty(): return true
	return false


## Where a visit of `item` may go, as walk goals: the free spots and the doors with room,
## the kind the figure leans to first, each nearest first.
func goals(item) -> Array:
	var doors: Array = []
	for tower in _towers():
		var goal := door(tower, item)
		if not goal.is_empty(): doors.append(goal)
	doors.sort_custom(func(a, b) -> bool: return a.point.distance_squared_to(item.global_position) < b.point.distance_squared_to(item.global_position))
	var spots := free_spots(item)
	return doors + spots if _lean.get(item.get_instance_id(), false) else spots + doors


## How many figures are inside `tower`.
func inside_count(tower: Node2D) -> int:
	var count := 0
	for child in tower.get_children():
		if "play_slot" in child and child.play_slot == Cargo.TOWER: count += 1
	return count


## The walk goal of the door of `tower`, or {} when it is full, those on their way counted,
## or the ground in front of the step is not free: nobody goes in who could not come out.
## A walk ends clear in front of the step, like one to a spot, so that it cannot link to
## the door through the wall; the last steps through the door are `_enter`.
func door(tower: Node2D, item) -> Dictionary:
	if inside_count(tower) + _heading_to(tower, ENTER, item) >= INSIDE_MAX: return {}
	if not _clear(front(tower)): return {}
	return {"feature": tower.get_instance_id(), "slot": ENTER, "point": front(tower), "free": true}


## The tower a figure carried to `at` is over or close to, or null.
func tower_under(at: Vector2) -> Node2D:
	var reach := minf(DROP_MAX, walks.world._screen_radius(DROP_SCREEN))
	for tower in _towers():
		if tower.house_hit(at) or _by_a_spot(at, [tower], reach): return tower
	return null


## The goal of a figure let go at `at`: on the tower or its door it goes in, beside it it
## takes a free spot, the nearest one first; either one when the other has no room; else {}.
func drop_goal(item, at: Vector2) -> Dictionary:
	var tower := tower_under(at)
	if tower == null: return {}
	var best := {}
	for slot in SPOTS:
		var free := spot(tower, slot, item)
		if not free.is_empty() and (best.is_empty() or at.distance_squared_to(free.point) < at.distance_squared_to(best.point)): best = free
	var entry := door(tower, item)
	if tower.house_hit(at): return entry if not entry.is_empty() else best
	return best if not best.is_empty() else entry


## The child has put the figure on a spot or on the tower (see `drop_goal`): it looks up
## or goes in, by day too.
func take_dropped(item, goal: Dictionary) -> void:
	var tower = instance_from_id(goal.feature)
	if goal.slot == ENTER: _enter(item, tower, true)
	else: _look(item, tower)


## While a figure is carried, a tower with room shows the ring a free door shows.
func update_hints(carried) -> void:
	begin_pass()
	for tower in _towers():
		var hint := 0
		if carried != null and not carried.character_kind.is_empty() and not drop_goal(carried, tower.door_global()).is_empty():
			hint = 2 if tower_under(carried.global_position) == tower else 1
		tower.set_door_hint(hint)
	end_pass()


## The walk goal of one spot of `tower`, or {} while another figure has it.
func spot(tower: Node2D, slot: String, item) -> Dictionary:
	var point := tower.to_global(SPOTS[slot])
	if not _clear(point) or _stayed_on(item, point) or _heading_to(tower, slot, item) > 0: return {}
	return {"feature": tower.get_instance_id(), "slot": slot, "point": point, "free": true}


## Whether another figure stays at `point`. One only passing by on its own walk does not
## hold it; one heading for a spot is known by its walk goal.
func _stayed_on(item, point: Vector2) -> bool:
	for stayer in _occupancy().staying:
		if stayer[0] != item and stayer[1].distance_to(point) < TAKEN_REACH: return true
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
	var lean := _rng.randf() < inside_share
	var choices := goals(item)
	if choices.is_empty(): return false
	_lean[item.get_instance_id()] = lean
	var spots := choices.filter(func(goal) -> bool: return goal.slot != ENTER)
	var doors := choices.filter(func(goal) -> bool: return goal.slot == ENTER)
	var pool := doors if not doors.is_empty() and (lean or spots.is_empty()) else spots
	# One route search a try, so any free place may be the one: an unreachable one does
	# not stand in the way of the others for good.
	var free: Dictionary = pool[_rng.randi() % pool.size()]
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
	if tower == null or not _is_tower(tower):
		item.journey_wish = ""
		walks.step_aside(item)
		return
	if goal.slot != ENTER: _take_spot(item, tower)
	elif not door(tower, item).is_empty(): _enter(item, tower, false)
	else:
		item.journey_wish = ""
		walks.step_aside(item)


func _is_tower(node) -> bool:
	return "kind" in node and node.kind == "observatory"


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
	_fulfil(item)


## The wish, and a journey to it, are fulfilled.
func _fulfil(item) -> void:
	item.journey_wish = ""
	item.trip_to = null
	item.set_wish("")


## The clear point in front of the step: every way in and out of the door leads over it,
## so that none goes through the wall.
func front(tower: Node2D) -> Vector2:
	return tower.to_global(Vector2(0, SPOT_Y))


## The figure walks from in front of the step to the door and disappears inside, as into a
## house; one that is elsewhere (let go on the tower, sent from 3D) is put there first.
## `by_child`: see the pause contract in Cargo.
func _enter(item, tower: Node2D, by_child: bool) -> void:
	var world = walks.world
	# Only a figure, and only into a tower: a house would take it for a second resident.
	if item.character_kind.is_empty() or not _is_tower(tower): return
	item.place(tower, tower.to_local(front(tower)), false)
	item.play_slot = Cargo.TOWER
	_stay.erase(item.get_instance_id())
	_fulfil(item)
	item.walk_to(tower.door_local(), 0.45, func() -> void:
		if is_instance_valid(item) and item.inside():
			item.hide()
			world.world_state.notify_edited(), by_child)


## Those who have stayed long enough come out, one after another. With the door blocked
## or somebody standing in it, they wait inside and try again; after `AWAY_TRIES` whoever
## stands idle in the doorway is asked to step aside, and after as many again they walk
## out past it, so that nobody is ever locked in.
func _let_out(delta: float) -> void:
	var world = walks.world
	if world.simulation_paused: return
	for tower in _towers():
		var id: int = tower.get_instance_id()
		var busy: float = _door_busy.get(id, 0.0) - delta
		_door_busy[id] = busy
		# The stay is timed here: `Main` counts no time for a hidden figure. While it still
		# walks in, visible, `Main` does.
		for item in tower.get_children():
			if "play_slot" in item and item.play_slot == Cargo.TOWER and not item.visible: item.play_time += delta
		if busy > 0.0: continue
		for item in tower.get_children():
			if not "play_slot" in item or item.play_slot != Cargo.TOWER or item.is_moving(): continue
			var key: int = item.get_instance_id()
			if not _stay.has(key): _stay[key] = _rng.randf_range(STAY_MIN, STAY_MAX)
			if item.play_time < _stay[key]: continue
			var held: int = _held_back.get(id, 0)
			if _come_out(item, tower, held >= 2 * AWAY_TRIES):
				_held_back.erase(id)
				_door_busy[id] = OUT_GAP
			else:
				_held_back[id] = held + 1
				if held + 1 >= AWAY_TRIES: _clear_doorway(tower)
				_door_busy[id] = RETRY_WAIT
			break


func _clear_doorway(tower: Node2D) -> void:
	var world = walks.world
	for other in world._cargo:
		if other.character_kind.is_empty() or not other.visible or other.get_parent() != world._cargo_layer: continue
		if other == world._dragged_cargo or other.is_moving() or not other.walk_goal.is_empty() or looking(other): continue
		if other.global_position.distance_to(tower.door_global()) < TAKEN_REACH or other.global_position.distance_to(front(tower)) < TAKEN_REACH:
			_leave(other, tower)


## `insist`: walk out even past somebody in the doorway.
func _come_out(item, tower: Node2D, insist: bool) -> bool:
	var world = walks.world
	var door: Vector2 = tower.door_global()
	var from: Vector2 = front(tower)
	if not walks.ground_clear(from): return false
	if not insist and (walks._aside_min_distance(item, door) < TAKEN_REACH or walks._aside_min_distance(item, from) < TAKEN_REACH): return false
	var id: int = item.get_instance_id()
	walks._begin_session_for(id)
	var point := _away_point(item, tower, from)
	walks._end_session_for(id)
	if point == Vector2.INF: return false
	_stay.erase(id)
	item.play_slot = ""
	item.show()
	var layer: Node2D = world._cargo_layer
	item.place(layer, layer.to_local(door), false)
	item.walk_to(layer.to_local(from), door.distance_to(from) / walks.WALK_SPEED, func() -> void:
		if is_instance_valid(item) and item.get_parent() == layer: _walk_to(item, point))
	world.world_state.notify_edited()
	return true


## Deleting a tower leaves those inside standing on its ground.
func leave_behind(tower: Node2D) -> void:
	var world = walks.world
	var spot_i := 0
	for item in tower.get_children():
		if not "play_slot" in item or item.play_slot != Cargo.TOWER: continue
		var at := tower.to_global(Art.GROUND_CENTER + LEFT_BEHIND[spot_i % LEFT_BEHIND.size()])
		spot_i += 1
		_stay.erase(item.get_instance_id())
		item.play_slot = ""
		item.show()
		item.place(world._cargo_layer, world._cargo_layer.to_local(at), false)


## A few steps to free ground off the spots; false when there is none to walk to straight.
func _leave(item, tower: Node2D) -> bool:
	# One planning session, so that the obstacles are listed once for all the choices.
	var id: int = item.get_instance_id()
	walks._begin_session_for(id)
	var left := _step_off(item, tower)
	walks._end_session_for(id)
	return left


func _step_off(item, tower: Node2D) -> bool:
	var point := _away_point(item, tower, item.global_position)
	if point == Vector2.INF: return false
	_walk_to(item, point)
	return true


func _walk_to(item, point: Vector2) -> void:
	item.walk_to(item.get_parent().to_local(point), clampf(item.global_position.distance_to(point) / walks.WALK_SPEED, 0.3, 4.0))


## Whether the straight way leads through the body of a tower; one starting inside its
## bounds (a figure in the doorway) may only leave forward. The walks' own check leaves
## out the building a figure is still a child of.
func _through_a_tower(from: Vector2, to: Vector2, towers: Array) -> bool:
	for tower in towers:
		var a: Vector2 = tower.to_local(from)
		var b: Vector2 = tower.to_local(to)
		if Art.BOUNDS.has_point(a):
			if b.y < Art.BOUNDS.end.y: return true
		elif walks._segment_hits_rect(a, b, Art.BOUNDS): return true
	return false


## Free ground off the spots that `from` leads to straight, or `Vector2.INF`.
func _away_point(item, tower: Node2D, from: Vector2) -> Vector2:
	var world = walks.world
	var local := tower.to_local(from)
	var side := -1.0 if local.x < 0.0 else 1.0
	var points: Array = AWAY.map(func(away) -> Vector2: return tower.to_global(local + Vector2(away.x * side, away.y)))
	if from == front(tower):
		points = OUT.map(func(away) -> Vector2: return tower.to_global(tower.door_local() + away)) + points
	var nodes: Array = []
	for i in world._walkways._nodes_near_buckets(from, AWAY_NODES_REACH):
		nodes.append(world._walkways._nodes[i])
	nodes.sort_custom(func(a, b) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	points.append_array(nodes)
	var towers := _towers()
	for point in points:
		if _by_a_spot(point, towers, AWAY_CLEAR) or walks._aside_min_distance(item, point) < AWAY_CLEAR or _through_a_tower(from, point, towers): continue
		if not walks.ground_clear(point) or not walks.open_ground(from, point, item): continue
		return point
	return Vector2.INF


func _by_a_spot(point: Vector2, towers: Array, reach: float) -> bool:
	for tower in towers:
		for slot in SPOTS:
			if tower.to_global(SPOTS[slot]).distance_to(point) < reach: return true
	return false


## Every frame while somebody looks up; the time of the look stands still in a pause.
func step(delta: float) -> void:
	_let_out(delta)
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
