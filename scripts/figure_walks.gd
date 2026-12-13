extends Node
## Figures with a wish walk there along the footpaths the child has drawn: from a
## house door to a playground or garden, from a bus stop or platform to the place
## they wish for, or home. The footpath must run close to where the figure stands and
## to the place; otherwise nothing happens and the child can still carry the figure.
const CHECK_EVERY := 0.5
const RETRY_AFTER := 3.0
## How long a figure keeps its wish before it sets off (so it never rushes away).
const PATIENCE := 3.0
## A trip to another station or stop waits longer, so that a train or a bus may come first.
const PATIENCE_TRIP := 8.0
const REACH_START := 48.0
const REACH_GOAL := 70.0
## A figure on a platform walks across it to the footpath, and a footpath that ends near the
## gate of a garden or a playground leads on across it: those reach further than a door.
const REACH_PLATFORM := 140.0
const REACH_GROUNDS := 240.0
## A footpath drawn into a yard may end this far from the place itself.
const REACH_GROUNDS_PLACE := 150.0
## Half the width of the gate gap in a yard's front fence, in the yard's frame.
const GATE_HALF := 30.0
const REACH_APPROACH := 240.0
const WALK_SPEED := 70.0
const Boat := preload("res://scripts/boat.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const WISHES := ["playground", "garden", "house", "boat"]
const Station := preload("res://scripts/station.gd")
var world
var _clock := 0.0
var _waiting: Dictionary = {}  # figure id -> seconds it has had its wish
var _walkers: Array = []
var _retry: Dictionary = {}
var _ready_to_walk: Array = []


func _process(delta: float) -> void:
	_clock += delta
	if world._walkways == null or world._walkways.paths.is_empty() or world.simulation_paused or _busy():
		_waiting.clear()
		_retry.clear()
		_ready_to_walk.clear()
		_clock = 0.0
		return
	if _clock >= CHECK_EVERY:
		var elapsed := _clock
		_clock = 0.0
		_walkers = _walkers.filter(func(item) -> bool: return is_instance_valid(item) and item.is_moving())
		var live: Dictionary = {}
		for item in world._cargo.duplicate():
			if not _can_start(item): continue
			var id: int = item.get_instance_id()
			live[id] = true
			_waiting[id] = _waiting.get(id, 0.0) + elapsed
			var patience := PATIENCE_TRIP if _is_trip(item) else PATIENCE
			_retry[id] = maxf(0.0, _retry.get(id, 0.0) - elapsed)
			if _waiting[id] >= patience and _retry[id] <= 0.0 and item not in _ready_to_walk:
				_ready_to_walk.append(item)
		for id in _waiting.keys():
			if not live.has(id):
				_waiting.erase(id)
				_retry.erase(id)
	# A crowd can become ready at once. Spread route searches across frames.
	while not _ready_to_walk.is_empty():
		var item = _ready_to_walk.pop_front()
		if not _can_start(item) or item not in world._cargo: continue
		var id: int = item.get_instance_id()
		if not _waiting.has(id) or _retry.get(id, 0.0) > 0.0: continue
		if start(item):
			_waiting.erase(id)
			_retry.erase(id)
		else:
			_retry[id] = RETRY_AFTER
		break


## Figures that are walking a route right now; the road traffic only yields to them.
func moving_figures() -> Array:
	return _walkers


func _busy() -> bool:
	return world.is_editing()


func _is_trip(item) -> bool:
	return (item.wish.begins_with("trip") and item.wish != "trip") or (item.wish.begins_with("bus") and item.wish != "bus")


func _can_start(item) -> bool:
	if not is_instance_valid(item) or item.character_kind.is_empty() or not item.visible or item.inside(): return false
	var wishes_place: bool = item.wish in WISHES or item.wish in ["trip", "bus"]
	var wishes_trip: bool = _is_trip(item) and is_instance_valid(item.trip_to)
	if not (wishes_place or wishes_trip) or item.is_moving() or item in _walkers or item == world._dragged_cargo: return false
	if not item.play_slot.is_empty() and item.wish != "house": return false
	var parent = item.get_parent()
	return parent != null and not "load_item" in parent and not parent is Boat


## The places the figure wishes for that a footpath leads to, nearest first.
func _goals(item) -> Array:
	if item.wish in ["trip", "bus"]:
		var hubs: Array = world.riding_stations() if item.wish == "trip" else world.riding_bus_stops()
		var spots: Array = []
		for hub in hubs:
			if hub == item.get_parent(): continue
			var place = world._helpers.free_spot(hub)
			if place != null: spots.append({"feature": hub.get_instance_id(), "slot": "platform", "point": hub.to_global(place), "dest": hub, "local": place, "free": true, "boarding": true})
		spots.sort_custom(func(a, b): return a.point.distance_to(item.global_position) < b.point.distance_to(item.global_position))
		return spots
	if _is_trip(item):
		# A trip to another station or stop: on foot to a free place of its platform.
		var dest = item.trip_to
		if not is_instance_valid(dest): return []
		var place = world._helpers.free_spot(dest)
		if place != null: return [{"feature": dest.get_instance_id(), "slot": "platform", "point": dest.to_global(place), "dest": dest, "local": place, "free": true}]
		return []
	return _goals_for_wish(item, item.wish)


func _goals_for_wish(item, wish_name: String, piers = null) -> Array:
	var spots: Array = []
	if wish_name == "boat":
		# A general boat wish: to the dry entry of a sailing pier, nearest first.
		for spot in world.play_spots(item, piers):
			if spot.slot == "pier_entry" and spot.free: spots.append(spot)
		spots.sort_custom(func(a, b): return a.point.distance_to(item.global_position) < b.point.distance_to(item.global_position))
		return spots
	var doors: Array = []
	for spot in world.play_spots(item, piers):
		if not spot.free: continue
		var feature = instance_from_id(spot.feature)
		if feature == null: continue
		if wish_name == "house":
			if spot.slot == "door": doors.append(spot)
		elif feature.kind == wish_name and spot.slot != "door":
			spots.append(spot)
	if wish_name == "house": return _doors(item, doors)
	spots.sort_custom(func(a, b): return a.point.distance_to(item.global_position) < b.point.distance_to(item.global_position))
	return spots


## The door the figure walks to: its own house first, otherwise the nearest free
## house, so that a figure without a home (an older world) still finds its way back.
func _doors(item, doors: Array) -> Array:
	if doors.is_empty(): return []
	for door in doors:
		if door.get("own", false): return [door]
	doors.sort_custom(func(a, b): return a.point.distance_to(item.global_position) < b.point.distance_to(item.global_position))
	return doors


## Sends the figure along a footpath to a place it wishes for; false when none leads there.
func start(item) -> bool:
	var original: String = item.wish
	if _start_wish(item): return true
	# Only ordinary destination wishes may be replaced; an explicitly chosen
	# numbered ride retains its destination.
	if original not in WISHES and original not in ["trip", "bus"]: return false
	# A figure that plays in a playground or a garden (or stands in one) keeps its wish
	# to go home: a free place in the same yard is not a substitute, it would only get
	# it up and back again. It waits until a footpath leads home.
	if not item.play_slot.is_empty() or world._in_yard(item): return false
	var places: Array[String] = []
	for kind in ["playground", "garden"]:
		if world._features.any(func(feature): return feature.kind == kind): places.append(kind)
	var piers: Array = world.sailing_piers()
	if not piers.is_empty(): places.append("boat")
	var options: Array[String] = world._open_places(item, places, piers)
	if not world.riding_stations().is_empty(): options.append("trip")
	if not world.riding_bus_stops().is_empty(): options.append("bus")
	if world._house_in_front_of(item) == null and world._home_is_free(item): options.append("house")
	var parent = item.get_parent()
	for wish in options:
		if wish == original: continue
		if item.arrived and ((wish == "boat" and _is_pier(parent)) or (wish == "trip" and parent is Station) or (wish == "bus" and world._is_bus_stop(parent))): continue
		item.wish = wish
		if _start_wish(item):
			item.queue_redraw()
			world._refresh_wish_crowding()
			return true
	item.wish = original
	return false


func _start_wish(item) -> bool:
	var approaches := {}
	# A figure on a pier first comes down its planks to the dry entry.
	var parent = item.get_parent()
	var from: Vector2 = parent.entry_point() if _is_pier(parent) else item.global_position
	for spot in _goals(item):
		var destination = instance_from_id(spot.feature)
		var via := _route_to_yard_place(item, spot, from, REACH_APPROACH, destination, approaches)
		if not via.is_empty():
			_set_off(item, via.spot, via.route)
			return true
		var route: PackedVector2Array = world._walkways.route(from, spot.get("approach", spot.point), REACH_APPROACH, _reach_goal(spot), _cached_approach.bind(item, approaches, destination))
		if route.is_empty(): continue
		if not _approach_clear(route[route.size() - 1], spot.get("approach", spot.point), item, destination): continue
		_set_off(item, spot, route)
		return true
	if _is_trip(item) or item.wish not in WISHES: return false
	var plan := plan_transit(item, item.wish)
	if plan.is_empty(): return false
	if plan.action == "ride":
		# A figure that has just arrived never rides straight back: the crossing or the
		# ride has ended, and only a journey still under way (set by _journey_wish_for,
		# which clears `arrived` itself) may board again.
		if item.arrived: return false
		item.journey_wish = item.wish
		item.arrived = false
		item.trip_to = plan.hub
		world._refresh_wishes()
		return true
	if plan.action == "walk_hub":
		var hub_spot := _hub_walk_spot(item, plan.hub, plan.get("next_hub"))
		if hub_spot.is_empty(): return false
		var hub_route: PackedVector2Array = world._walkways.route(from, hub_spot.get("approach", hub_spot.point), REACH_APPROACH, _reach_goal(hub_spot), _cached_approach.bind(item, approaches, plan.hub))
		if hub_route.is_empty(): return false
		if not _approach_clear(hub_route[hub_route.size() - 1], hub_spot.get("approach", hub_spot.point), item, plan.hub): return false
		item.journey_wish = item.wish
		_set_off(item, hub_spot, hub_route)
		return true
	return false


## Plans a multi-hop transit journey (train, bus, boat and footpath transfers) from
## `item`'s current location to any free spot matching `goal_wish`.
func plan_transit(item, goal_wish: String, piers = null) -> Dictionary:
	if world == null or world._walkways == null or world._walkways.paths.is_empty(): return {}
	if goal_wish not in WISHES: return {}
	var goal_spots := _goals_for_wish(item, goal_wish, piers)
	if goal_spots.is_empty(): return {}
	var hubs := _transit_hubs(piers)
	if hubs.size() < 2: return {}
	var hub_points: Array[Vector2] = []
	var hub_comps: Array = []
	for hub in hubs:
		var pt := _hub_point(hub)
		hub_points.append(pt)
		hub_comps.append(world._walkways.components_near(pt, _hub_reach(hub)))
	var target_indices: Dictionary = {}
	for spot in goal_spots:
		var spot_pt: Vector2 = spot.get("approach", spot.point)
		var spot_reach := _reach_goal(spot)
		var spot_comps: Array[int] = world._walkways.components_near(spot_pt, spot_reach)
		if spot_comps.is_empty(): continue
		for i in hubs.size():
			if target_indices.has(i): continue
			if _shares_component(hub_comps[i], spot_comps):
				if not world._walkways.route(hub_points[i], spot_pt, _hub_reach(hubs[i]), spot_reach).is_empty():
					target_indices[i] = true
	if target_indices.is_empty(): return {}
	var parent = item.get_parent()
	var parent_idx := hubs.find(parent)
	var start_indices: Array[int] = []
	if parent_idx >= 0:
		if target_indices.has(parent_idx): return {"action": "walk_goal"}
		start_indices.append(parent_idx)
	else:
		var from: Vector2 = parent.entry_point() if _is_pier(parent) else item.global_position
		var from_comps: Array[int] = world._walkways.components_near(from, REACH_APPROACH)
		if from_comps.is_empty(): return {}
		var approaches := {}
		for i in hubs.size():
			if not _shares_component(from_comps, hub_comps[i]): continue
			var hub_spot := _hub_walk_spot(item, hubs[i], null)
			if hub_spot.is_empty(): continue
			var route: PackedVector2Array = world._walkways.route(from, hub_spot.get("approach", hub_spot.point), REACH_APPROACH, _reach_goal(hub_spot), _cached_approach.bind(item, approaches, hubs[i]))
			if route.is_empty(): continue
			if not _approach_clear(route[route.size() - 1], hub_spot.get("approach", hub_spot.point), item, hubs[i]): continue
			start_indices.append(i)
	if start_indices.is_empty(): return {}
	# Breadth-first search over transit hubs (rides and same-island footpath transfers).
	var came: Dictionary = {}
	var mode_used: Dictionary = {}
	var depth: Dictionary = {}
	var queue: Array[int] = []
	for idx in start_indices:
		came[idx] = -1
		depth[idx] = 0
		queue.append(idx)
	var goal_idx := -1
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		if target_indices.has(cur):
			goal_idx = cur
			break
		if depth[cur] >= 8: continue
		var cur_hub = hubs[cur]
		for nxt in hubs.size():
			if came.has(nxt): continue
			var edge_mode := ""
			if _hubs_ride_connected(cur_hub, hubs[nxt]):
				edge_mode = "ride"
			elif _shares_component(hub_comps[cur], hub_comps[nxt]):
				edge_mode = "walk"
			if edge_mode.is_empty(): continue
			came[nxt] = cur
			mode_used[nxt] = edge_mode
			depth[nxt] = depth[cur] + 1
			queue.append(nxt)
	if goal_idx < 0: return {}
	var path: Array[int] = []
	var step_idx := goal_idx
	while step_idx >= 0:
		path.append(step_idx)
		step_idx = came[step_idx]
	path.reverse()
	if parent_idx >= 0:
		if path.size() < 2: return {"action": "walk_goal"}
		var next_idx: int = path[1]
		if mode_used.get(next_idx, "") == "ride":
			return {"action": "ride", "hub": hubs[next_idx]}
		return {"action": "walk_hub", "hub": hubs[next_idx], "next_hub": hubs[path[2]] if path.size() >= 3 else null}
	return {"action": "walk_hub", "hub": hubs[path[0]], "next_hub": hubs[path[1]] if path.size() >= 2 else null}


func _transit_hubs(piers = null) -> Array:
	var hubs: Array = []
	for station in world._all_stations():
		if not is_instance_valid(station) or station.flag < 0: continue
		if world._trains.any(func(train): return station in train._stations and train._stations.size() >= 2):
			hubs.append(station)
	var bus_stops: Array = world._features.filter(func(f): return is_instance_valid(f) and f.kind in FeatureKinds.BUS_STOPS and f.flag >= 0)
	for stop in bus_stops:
		if bus_stops.any(func(other): return other != stop and world._traffic.stops_connected(stop, other)):
			hubs.append(stop)
	for pier in (world.sailing_piers() if piers == null else piers):
		if is_instance_valid(pier) and pier not in hubs:
			hubs.append(pier)
	return hubs


func _hubs_ride_connected(a: Node2D, b: Node2D) -> bool:
	if a == b: return false
	if a is Station and b is Station:
		return world._trains.any(func(train): return a in train._stations and b in train._stations)
	if world._is_bus_stop(a) and world._is_bus_stop(b):
		return world._traffic.stops_connected(a, b)
	if _is_pier(a) and _is_pier(b):
		return world._season != "winter" and a.lake_index() == b.lake_index() and not world.pier_route(a, b).is_empty()
	return false


func _hub_point(hub: Node2D) -> Vector2:
	if _is_pier(hub): return hub.entry_point()
	var spots: Array = hub.helper_spots()
	return hub.to_global(spots[0]) if not spots.is_empty() else hub.global_position


func _hub_reach(hub: Node2D) -> float:
	return REACH_GOAL if _is_pier(hub) else REACH_PLATFORM


func _shares_component(a: Array, b: Array) -> bool:
	for c in a:
		if c in b: return true
	return false


func _hub_walk_spot(item, hub: Node2D, next_hub) -> Dictionary:
	if _is_pier(hub):
		if not world.sailing_piers().has(hub): return {}
		var waiting: Vector2 = hub.free_waiting_spot(item)
		if waiting == Vector2.INF: return {}
		return {"feature": hub.get_instance_id(), "slot": "pier_entry", "point": waiting, "approach": hub.entry_point(), "free": true, "transfer": true, "next_hop": next_hub}
	var place = world._helpers.free_spot(hub)
	if place == null: return {}
	return {"feature": hub.get_instance_id(), "slot": "platform", "point": hub.to_global(place), "dest": hub, "local": place, "free": true, "transfer": true, "next_hop": next_hub}


func _cached_approach(from: Vector2, to: Vector2, item, results: Dictionary, destination) -> bool:
	var key := [to, destination.get_instance_id() if is_instance_valid(destination) else 0]
	if not results.has(key): results[key] = _approach_clear(from, to, item, destination)
	return results[key]


func _is_pier(node) -> bool:
	return node != null and "kind" in node and node.kind == "pier"


func _reach_start(item) -> float:
	var parent = item.get_parent()
	# The deck of a pier is wood over water, not a platform to cross at will.
	if _is_pier(parent): return REACH_START
	return REACH_PLATFORM if parent != null and parent.has_method("platform_hit_test") else REACH_START


## Longer approaches cross open ground only. The short existing approach across a
## platform, garden or doorway keeps its usual access to the footpath. A walk to
## or from a pier always checks the approach for water, so nobody steps into the
## lake instead of using the dry entry.
func _approach_clear(from: Vector2, to: Vector2, item, destination = null) -> bool:
	var distance := from.distance_to(to)
	var parent = item.get_parent()
	# A garden or playground can be entered or left only through the gate in its
	# front fence, whether the yard is where the figure stands or where it goes.
	if _crosses_yard_fence(from, to, parent): return false
	if destination != parent and _crosses_yard_fence(from, to, destination): return false
	var over_pier: bool = _is_pier(parent) or _is_pier(destination)
	if distance <= 4.0: return true
	if not over_pier and distance <= _reach_start(item):
		return not _segment_wet(from, to)
	# A short link to or from a pier only has to stay out of the water; the other
	# obstacles keep their usual reach around a platform or a door.
	var short_pier_link := over_pier and distance <= _reach_start(item)
	var steps := ceili(distance / 8.0)
	var landscape = world._landscape
	for i in range(1, steps + 1):
		var point := from.lerp(to, float(i) / steps)
		if world._streams.near_water(point): return false
		if short_pier_link: continue
		if world._roads.near_road(point): return false
		if landscape.near_rail(point, world.Track.BED_HALF): return false
		for feature in world._features:
			if feature == parent: continue
			var bounds := Rect2()
			if feature.is_house(): bounds = feature.HouseArt.footprint(feature.kind)
			elif feature.kind in ["bus_stop", "bus_terminal", "parking", "fuel", "depot", "garden", "playground", "pier"]: bounds = feature.BOUNDS
			elif feature.kind == "rocks": bounds = feature.placement_footprint()
			if feature == destination and bounds.has_point(feature.to_local(to)): continue
			if bounds.has_area() and bounds.has_point(feature.to_local(point)): return false
		for station in world._all_stations():
			if station == parent: continue
			if station == destination and station.bounds_rect().has_point(station.to_local(to)): continue
			if station.bounds_rect().has_point(station.to_local(point)): return false
	return true


## Whether a short final step would touch water; the dry pier entry stays dry.
func _segment_wet(from: Vector2, to: Vector2) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / 8.0))
	for i in range(1, steps + 1):
		if world._streams.near_water(from.lerp(to, float(i) / steps)): return true
	return false


## Whether the straight walk from `from` to `to` crosses the fence of `yard`
## anywhere but the gate in its front (+y) edge. The yard boundary is its
## placement footprint and the gate sits in the middle of that edge, so the
## check reads the same in the yard's own frame at any rotation.
func _crosses_yard_fence(from: Vector2, to: Vector2, yard) -> bool:
	if yard == null or not is_instance_valid(yard): return false
	if not "kind" in yard or not yard.kind in ["garden", "playground"]: return false
	var rect: Rect2 = yard.placement_footprint()
	var a: Vector2 = yard.to_local(from)
	var b: Vector2 = yard.to_local(to)
	if rect.has_point(a) and rect.has_point(b): return false
	var steps := maxi(1, ceili(a.distance_to(b) / 8.0))
	var prev: Vector2 = a
	var prev_inside := rect.has_point(a)
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in range(1, steps + 1):
		var point: Vector2 = a.lerp(b, float(i) / steps)
		var inside := rect.has_point(point)
		if inside != prev_inside:
			for e in corners.size():
				var hit = Geometry2D.segment_intersects_segment(prev, point, corners[e], corners[(e + 1) % corners.size()])
				if hit == null: continue
				if absf(hit.y - rect.end.y) > 1.0 or absf(hit.x) > GATE_HALF: return true
		prev = point
		prev_inside = inside
	return false


## A route straight to a yard place along a footpath drawn into the yard, or
## ending at its gate, when the short final walk off the footpath stays inside
## the fence. The returned spot carries no gate approach, so the figure walks
## the route and then straight to its place. Empty when no such route leads there;
## the caller then routes in through the gate instead.
func _route_to_yard_place(item, spot: Dictionary, from: Vector2, reach_from: float, destination, approaches: Dictionary) -> Dictionary:
	if not spot.has("approach") or destination == null or not is_instance_valid(destination): return {}
	if not "kind" in destination or not destination.kind in ["garden", "playground"]: return {}
	var direct: PackedVector2Array = world._walkways.route(from, spot.point, reach_from, REACH_GROUNDS_PLACE, _cached_approach.bind(item, approaches, destination))
	if direct.is_empty() or not _approach_clear(direct[direct.size() - 1], spot.point, item, destination): return {}
	var placed: Dictionary = spot.duplicate()
	placed.erase("approach")
	return {"route": direct, "spot": placed}


func _reach_goal(spot: Dictionary) -> float:
	if spot.slot == "platform": return REACH_PLATFORM
	# The path ends at the dry entry; the walk over the planks follows.
	if spot.slot == "pier_entry": return REACH_GOAL
	var feature = instance_from_id(spot.feature)
	return REACH_GROUNDS if feature != null and feature.kind in ["garden", "playground"] else REACH_GOAL


func _set_off(item, spot: Dictionary, route: PackedVector2Array) -> void:
	var layer: Node2D = world._cargo_layer
	# Leaving a pier: down the planks to the dry entry, never straight over water.
	var parent = item.get_parent()
	var dry_start := Vector2.INF
	if _is_pier(parent): dry_start = parent.entry_point()
	if item.get_parent() != layer: item.place(layer, layer.to_local(item.global_position), false)
	_walkers.append(item)
	var node = spot.dest if spot.slot == "platform" else instance_from_id(spot.feature)
	item.walk_goal = {"node": node, "slot": "boarding" if spot.get("boarding", false) else spot.slot}
	var points: Array = Array(route)
	if dry_start.is_finite(): points.push_front(dry_start)
	# A pier goal ends at the dry entry; the walk over the planks follows there.
	# A yard goal ends at the gate; the figure walks in through it to its place.
	if spot.has("approach") and spot.slot != "pier_entry":
		points.append(spot.approach)
		points.append(spot.point)
	else:
		points.append(spot.get("approach", spot.point))
	_step(item, spot, points, 0)


func _step(item, spot: Dictionary, points: Array, index: int) -> void:
	if not is_instance_valid(item) or item.get_parent() != world._cargo_layer: return
	if index >= points.size():
		_arrive(item, spot)
		return
	var target: Vector2 = world._cargo_layer.to_local(points[index])
	# A train near a board crossing: wait calmly before it, never on the rails.
	if world._walkways != null and world._walkways.rail_wait(item.global_position, world._cargo_layer.to_global(target)):
		item.walk_to(item.position, 0.15, func() -> void: _step(item, spot, points, index))
		return
	var duration := maxf(item.position.distance_to(target) / WALK_SPEED, 0.05)
	item.walk_to(target, duration, func() -> void: _step(item, spot, points, index + 1))


## At the place: the figure takes it exactly as if it had been carried there.
func _arrive(item, spot: Dictionary) -> void:
	if not is_instance_valid(item): return
	_walkers.erase(item)
	item.walk_goal = {}
	if spot.slot == "pier_entry":
		var pier: Node2D = instance_from_id(spot.feature)
		if pier == null or not _is_pier(pier) or pier not in world._features:
			_step_aside(item)
			return
		if not world.sailing_piers().has(pier):
			_step_aside(item)
			return
		var waiting: Vector2 = pier.free_waiting_spot(item)
		if waiting == Vector2.INF:
			_step_aside(item)
			return
		# The planks are a calm walk without an undo step, like a platform.
		item.place(pier, pier.to_local(pier.entry_point()), false)
		item.arrived = false
		var is_transfer: bool = spot.get("transfer", false) or (not item.journey_wish.is_empty() and item.journey_wish != "boat")
		if is_transfer:
			var next_hop = spot.get("next_hop")
			item.trip_to = next_hop if is_instance_valid(next_hop) and _is_pier(next_hop) else null
		else:
			item.journey_wish = ""
			item.trip_to = null
		item.set_wish("")
		var duration := clampf(pier.entry_point().distance_to(waiting) / WALK_SPEED, 0.2, 1.4)
		item.walk_to(pier.to_local(waiting), duration)
		if is_transfer: world._refresh_wishes()
		return
	if spot.slot == "platform":
		var dest = spot.dest
		if not is_instance_valid(dest): return
		var free = world._helpers.free_spot(dest)
		if free == null: return
		item.place(dest, free, false)
		if spot.get("transfer", false) or not item.journey_wish.is_empty():
			var next_hop = spot.get("next_hop")
			item.trip_to = next_hop if is_instance_valid(next_hop) else null
			item.arrived = false
			item.hop()
			world._refresh_wishes()
			return
		item.trip_to = null
		item.arrived = not spot.get("boarding", false)
		item.hop()
		if not item.arrived: world._refresh_wishes()
		return
	if world.request_figure_move(item.get_instance_id(), spot.feature, spot.slot): return
	# Somebody was quicker and the place is taken: try the other free places of the
	# same playground or garden, and otherwise step aside.
	if spot.slot != "door":
		for other in _goals(item):
			if other.feature != spot.feature or other.slot == spot.slot: continue
			if world.request_figure_move(item.get_instance_id(), other.feature, other.slot): return
	_step_aside(item)


## The goal of a walking figure as saved data (indices instead of nodes); {} when it is not walking.
func goal_record(item) -> Dictionary:
	var node = item.walk_goal.get("node")
	if not is_instance_valid(node): return {}
	var feature: int = world._features.find(node)
	# The station list is typed, so searching it for a house or playground logs an engine error.
	var station: int = world._all_stations().find(node) if node is Station else -1
	if feature < 0 and station < 0: return {}
	return {"walk_feature": feature, "walk_station": station, "walk_slot": item.walk_goal.slot}


## Puts a saved goal back on the figure; it only goes on walking after `resume_all`.
func restore_goal(item, record: Dictionary) -> void:
	item.walk_goal = {}
	var slot = record.get("walk_slot", "")
	if not slot is String or slot.is_empty(): return
	var feature := int(record.get("walk_feature", -1))
	var station := int(record.get("walk_station", -1))
	var node = null
	if feature >= 0 and feature < world._features.size(): node = world._features[feature]
	elif station >= 0 and station < world._all_stations().size(): node = world._all_stations()[station]
	if node != null: item.walk_goal = {"node": node, "slot": slot}


## After a world or a history state was put back: figures that were walking set off again
## from where they stood, towards the same place.
func resume_all() -> void:
	_walkers.clear()
	_waiting.clear()
	_retry.clear()
	_ready_to_walk.clear()
	for item in world._cargo:
		if item.walk_goal.is_empty(): continue
		var goal: Dictionary = item.walk_goal
		item.walk_goal = {}
		if not is_instance_valid(item) or item.get_parent() != world._cargo_layer or not is_instance_valid(goal.node): continue
		var spot := _spot_of(item, goal)
		if spot.is_empty(): continue
		if world._walkways != null:
			var via := _route_to_yard_place(item, spot, item.global_position, REACH_APPROACH, goal.node, {})
			if not via.is_empty():
				_set_off(item, via.spot, via.route)
				continue
		var route: PackedVector2Array = world._walkways.route(item.global_position, spot.get("approach", spot.point), REACH_APPROACH, _reach_goal(spot), _approach_clear.bind(item, goal.node)) if world._walkways != null else PackedVector2Array()
		if route.is_empty(): continue
		if not _approach_clear(route[route.size() - 1], spot.get("approach", spot.point), item, goal.node): continue
		_set_off(item, spot, route)


## A lake, another water edit or an erased footpath changed the walk graph under active routes. Every
## walker gets a fresh route; one that would have to step into water stops where it stands instead of finishing
## the old route. A walker starts its new route only from a footpath within REACH_START (not from a farther one across
## the grass), so an erased gap is not stepped over; without such a footpath it stops.
func reroute_all() -> void:
	if _walkers.is_empty(): return
	var active := _walkers.duplicate()
	_walkers.clear()
	for item in active:
		if not is_instance_valid(item) or item.walk_goal.is_empty(): continue
		var goal: Dictionary = item.walk_goal
		item.walk_goal = {}
		var spot := _spot_of(item, goal)
		if spot.is_empty() or world._walkways == null:
			_halt(item)
			continue
		var via := _route_to_yard_place(item, spot, item.global_position, REACH_START, goal.node, {})
		if not via.is_empty():
			_set_off(item, via.spot, via.route)
			continue
		var route: PackedVector2Array = world._walkways.route(item.global_position, spot.get("approach", spot.point), REACH_START, _reach_goal(spot), _approach_clear.bind(item, goal.node))
		if route.is_empty() or not _approach_clear(route[route.size() - 1], spot.get("approach", spot.point), item, goal.node):
			_halt(item)
			continue
		_set_off(item, spot, route)


func _halt(item) -> void:
	if not is_instance_valid(item): return
	if item.get_parent() != world._cargo_layer:
		item.place(world._cargo_layer, world._cargo_layer.to_local(item.global_position), false)
	else:
		item.place(world._cargo_layer, item.position, false)
	item.walk_goal = {}


## The place the goal names, if it still exists and is free.
func _spot_of(item, goal: Dictionary) -> Dictionary:
	var node = goal.node
	if goal.slot in ["platform", "boarding"]:
		var place = world._helpers.free_spot(node)
		if place == null: return {}
		return {"feature": node.get_instance_id(), "slot": "platform", "point": node.to_global(place), "dest": node, "local": place, "free": true, "boarding": goal.slot == "boarding"}
	for spot in world.play_spots(item):
		if spot.feature == node.get_instance_id() and spot.slot == goal.slot and spot.free: return spot
	return {}


## Moves a figure that stands inside another one to the nearest free spot beside it.
func _step_aside(item) -> void:
	if not is_instance_valid(item) or item.get_parent() == null: return
	for ring in range(1, 6):
		for k in 8:
			var candidate: Vector2 = item.position + Vector2.from_angle(k * TAU / 8.0) * 22.0 * ring
			var free := true
			for other in world._cargo:
				if other == item or other.character_kind.is_empty() or not other.visible or other.get_parent() != item.get_parent(): continue
				if other.position.distance_to(candidate) < 18.0: free = false
			if not free: continue
			item.walk_to(candidate, 0.4)
			return
