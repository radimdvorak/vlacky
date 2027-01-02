extends Node
## Figures with a wish walk there along the footpaths the child has drawn: from a
## house door to a playground or garden, from a bus stop or platform to the place
## they wish for, or home. The footpath must run close to where the figure stands and
## to the place; otherwise nothing happens and the child can still carry the figure.
const CHECK_EVERY := 0.5
const RETRY_AFTER := 3.0
## Repeated failures on an unchanged world back off exponentially to this.
const RETRY_MAX := 24.0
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
## No fence point of a garden or playground lies farther than this from its centre.
const YARD_REACH := 240.0
const REACH_APPROACH := 240.0
## Stepping off a road or rail the figure stands on: at most this far from
## where it stands may still count as leaving it (the road half-width plus a
## diagonal tolerance; the rail bed half plus a margin), so neither the whole
## road width nor a lengthwise walk along it passes as an exit.
const START_EXIT_ROAD := 42.0
const START_EXIT_RAIL := 27.0
const WALK_SPEED := 70.0
const Boat := preload("res://scripts/boat.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const WISHES := ["playground", "garden", "house", "boat", "observatory"]
const Station := preload("res://scripts/station.gd")
const TowerGazing := preload("res://scripts/tower_gazing.gd")
var world
var _clock := 0.0
var _waiting: Dictionary = {}  # figure id -> seconds it has had its wish
var _walkers: Array = []
var _retry: Dictionary = {}
var _ready_to_walk: Array = []
## Per-figure failure backoff: how often in a row `start()` failed, and the
## world/shape fingerprint captured at that failure (see `_fingerprint`).
var _fail_count: Dictionary = {}
var _fail_fp: Dictionary = {}
## Shared planning caches for one `start()` (approaches, gate routes,
## transit hubs, component lookups); empty outside a session.
var _session: Dictionary = {}
## What the yard fences do to the footpath graph, kept between searches; see `_fences`.
var _fence_state := {"key": [], "blocked": {}, "areas": PackedInt32Array()}
var _session_yards_token: Dictionary = {}
var _session_stack: Array = []
## Visits of the observatory (see tower_gazing.gd).
var gazing := TowerGazing.new(self)


func _process(delta: float) -> void:
	gazing.step(delta)
	_clock += delta
	if world._walkways == null or world._walkways.paths.is_empty() or world.simulation_paused or _busy():
		_waiting.clear()
		_retry.clear()
		_fail_count.clear()
		_fail_fp.clear()
		_ready_to_walk.clear()
		_clock = 0.0
		return
	if _clock >= CHECK_EVERY:
		var elapsed := _clock
		_clock = 0.0
		_walkers = _walkers.filter(func(item) -> bool: return is_instance_valid(item) and item.is_moving())
		gazing.tick(elapsed)
		var live: Dictionary = {}
		var world_fp: Dictionary = {}
		for item in world._cargo.duplicate():
			if not _can_start(item): continue
			var id: int = item.get_instance_id()
			live[id] = true
			_waiting[id] = _waiting.get(id, 0.0) + elapsed
			# A failed figure retries at once when anything its route depends
			# on changed; on an unchanged world the backoff below carries it.
			if _fail_fp.has(id):
				if world_fp.is_empty(): world_fp = _world_fingerprint()
				if _fingerprint(item, world_fp) != _fail_fp[id]:
					_retry[id] = 0.0
					_fail_count[id] = 0
			var patience := PATIENCE_TRIP if _is_trip(item) else PATIENCE
			_retry[id] = maxf(0.0, _retry.get(id, 0.0) - elapsed)
			if _waiting[id] >= patience and _retry[id] <= 0.0 and item not in _ready_to_walk:
				_ready_to_walk.append(item)
		for id in _waiting.keys():
			if not live.has(id):
				_waiting.erase(id)
				_retry.erase(id)
				_fail_count.erase(id)
				_fail_fp.erase(id)
	# A crowd can become ready at once. Spread route searches across frames.
	while not _ready_to_walk.is_empty():
		var item = _ready_to_walk.pop_front()
		if not _can_start(item) or item not in world._cargo: continue
		var id: int = item.get_instance_id()
		if not _waiting.has(id) or _retry.get(id, 0.0) > 0.0: continue
		if start(item):
			_waiting.erase(id)
			_retry.erase(id)
			_fail_count.erase(id)
			_fail_fp.erase(id)
		else:
			var failures := int(_fail_count.get(id, 0)) + 1
			_fail_count[id] = failures
			_retry[id] = minf(RETRY_AFTER * pow(2.0, float(failures - 1)), RETRY_MAX)
			_fail_fp[id] = _fingerprint(item)
		break


## Shared world-level snapshot for retry fingerprints, built once per 0.5 s
## tick only when at least one failed figure exists. Captures world edits,
## the walkway graph version, the season, B2/I3-safe bus connectivity, and
## availability-only state (never raw occupant IDs) so ordinary boarding or
## alighting on a partially-occupied platform or unrelated place never wakes
## backed-off figures, while a full place/platform freeing a spot does.
func _world_fingerprint() -> Dictionary:
	var ws = world.world_state if "world_state" in world else null
	var season: String = String(world._season) if "_season" in world else ""
	var bus_sig: Array = []
	if world._cars != null:
		for car in world._cars:
			if car.kind == "bus":
				var service := -1
				if car.free_drive and world._free_drive != null: service = int(world._free_drive.service_road)
				bus_sig.append([car.get_instance_id(), service])
	var yards: Array = []
	var piers: Array = []
	var houses: Array = []
	var hubs: Dictionary = {}
	var boats_active: bool = world._boats != null and not world._boats.is_empty() and season != "winter"
	for feature in world._features:
		if not is_instance_valid(feature) or feature.preview: continue
		var fid: int = feature.get_instance_id()
		if feature.kind in ["playground", "garden"]:
			var taken: Dictionary = {}
			for child in feature.get_children():
				if "play_slot" in child and child.visible and not child.play_slot.is_empty():
					taken[child.play_slot] = true
			var mask := 0
			var bit := 1
			for slot in feature.Art.SLOTS:
				if not taken.has(slot): mask |= bit
				bit <<= 1
			yards.append([fid, mask])
		elif feature.kind == "pier":
			if boats_active:
				piers.append([fid, feature.free_waiting_spot() != Vector2.INF])
		elif feature.is_house():
			houses.append([fid, feature.resident() == null])
		elif feature.kind in FeatureKinds.BUS_STOPS and feature.flag >= 0:
			hubs[fid] = world._helpers.free_spot(feature) != null
	for station in world._all_stations():
		if not is_instance_valid(station) or station.flag < 0: continue
		hubs[station.get_instance_id()] = world._helpers.free_spot(station) != null
	return {
		"world": [int(ws.revision) if ws != null else 0, int(ws.generation) if ws != null else 0,
			world._walkways.graph_version if world._walkways != null else 0, season],
		"buses": bus_sig,
		"yards": yards,
		"piers": piers,
		"houses": houses,
		"hubs": hubs,
	}


## Everything a failed route search depended on: the shared world snapshot
## (reused across all backed-off figures on the same tick), the figure's own
## wish/shape/home/position, and only the availability slice relevant to it.
## Any change ends the backoff at once; without one, the figure rests until
## it expires.
func _fingerprint(item, world_fp = null) -> Array:
	var fp: Dictionary = world_fp if world_fp is Dictionary else _world_fingerprint()
	var parent = item.get_parent()
	var trip_id: int = item.trip_to.get_instance_id() if is_instance_valid(item.trip_to) else 0
	var home_id: int = item.home.get_instance_id() if is_instance_valid(item.home) else 0
	var avail
	if _is_trip(item):
		avail = bool(fp["hubs"].get(trip_id, false))
	else:
		avail = [fp["yards"], fp["piers"], fp["houses"], fp["hubs"]]
	return [fp["world"], item.wish, item.journey_wish, item.arrived, item.play_slot,
		parent.get_instance_id() if parent != null else 0, trip_id, home_id,
		item.global_position, avail, fp["buses"]]


## A new wish gets the usual patience before the figure sets off, so that it is seen.
func be_patient(item) -> void:
	var id: int = item.get_instance_id()
	_waiting.erase(id)
	_retry.erase(id)
	_ready_to_walk.erase(item)


## Figures that are walking a route right now; the road traffic only yields to them.
func moving_figures() -> Array:
	return _walkers


func _busy() -> bool:
	return world.is_editing()


func _is_trip(item) -> bool:
	return (item.wish.begins_with("trip") and item.wish != "trip") or (item.wish.begins_with("bus") and item.wish != "bus")


func _can_start(item) -> bool:
	if item == world._lifts.waiting: return false # It waits for the driven car (see lift_wishes.gd).
	if not is_instance_valid(item) or item.character_kind.is_empty() or not item.visible or item.inside(): return false
	var wishes_place: bool = item.wish in WISHES or item.wish in ["trip", "bus"]
	var wishes_trip: bool = _is_trip(item) and is_instance_valid(item.trip_to)
	if not (wishes_place or wishes_trip) or item.is_moving() or item in _walkers or item == world._dragged_cargo: return false
	if not item.play_slot.is_empty() and item.wish not in ["house", TowerGazing.WISH]: return false
	var parent = item.get_parent()
	return parent != null and not "load_item" in parent and not parent is Boat


## The places the figure wishes for that a footpath leads to, nearest first.
func _goals(item) -> Array:
	if item.wish in ["trip", "bus"]:
		var hubs: Array = _session_riding_stations() if item.wish == "trip" else _session_riding_bus_stops()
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
	# The observatory's spots and door are no places of `play_spots`: 3D rings and lifts leave them be.
	if wish_name == TowerGazing.WISH: return gazing.goals(item)
	var all_spots: Array = _session_play_spots(item, piers)
	var spots: Array = []
	if wish_name == "boat":
		# A general boat wish: to the dry entry of a sailing pier, nearest first.
		for spot in all_spots:
			if spot.slot == "pier_entry" and spot.free: spots.append(spot)
		spots.sort_custom(func(a, b): return a.point.distance_to(item.global_position) < b.point.distance_to(item.global_position))
		return spots
	var doors: Array = []
	for spot in all_spots:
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


## Opens one planning session for one figure: the yard list and the shared
## caches (approach verdicts, gate routes, transit hubs, component
## lookups, obstacle lists) are built once and reused by every
## wish this `start()` tries, fallbacks included. Sessions are per figure
## (approach verdicts depend on the figure's parent and start reach): a
## nested planning call for another figure — `_refresh_wishes()` inside one
## figure's `start()` plans journeys for the others — pushes a fresh
## session and restores this one afterwards.
func _begin_session_for(item_id: int) -> void:
	gazing.begin_pass()
	_session_stack.append([_session, _session_yards_token])
	_session = {
		"item_id": item_id,
		"approaches": {},
		"gate_routes": {},
		"hub_data": {},
		"comps": {},
		"areas_near": {},
		"obstacles": null,
		"station_bounds": null,
		"crossing_axes": null,
		"yard_direct_miss": {},
		"fence_reach": {},
		"dest_bounds": {},
		"dest_near_start": {},
		"play_spots": null,
		"riding_stations": null,
		"riding_bus_stops": null,
		"sailing_piers": null,
		"target_memo": {},
	}
	_session_yards_token = _begin_yards()


func _end_session_for(_item_id: int) -> void:
	gazing.end_pass()
	_end_yards(_session_yards_token)
	if _session_stack.is_empty():
		_session = {}
		_session_yards_token = {}
		return
	var saved: Array = _session_stack.pop_back()
	_session = saved[0]
	_session_yards_token = saved[1]


## The footpath graph as the yard fences leave it: `blocked` holds the keys of the edges
## that cross a fence outside its gate, `areas` an area id per node (nodes share one when
## a way without a blocked edge joins them). The same for every figure, so it is kept until
## the graph or a yard changes: the key holds all it is made from.
func _fences() -> Dictionary:
	var ww = world._walkways
	var key := [ww.get_instance_id(), ww.graph_version]
	for yard in _yards(): key.append_array([yard.get_instance_id(), yard.kind, yard.global_transform])
	if _fence_state.key == key: return _fence_state
	var blocked := {}
	for yard in _yards():
		# Both ends of an edge that meets the fence (or a gate post) lie within its length of it.
		var near_fence: Rect2 = _fence_data(yard).bbox.grow(4.0 + ww._longest_link)
		var to_yard: Transform2D = yard.global_transform.affine_inverse()
		for a in ww._nodes_near_buckets(yard.global_position, YARD_REACH + ww._longest_link + 1.0):
			if not near_fence.has_point(to_yard * ww._nodes[a]): continue
			for b: int in ww._links[a]:
				if a < b and crosses_yard_fence(ww._nodes[a], ww._nodes[b], yard): blocked[ww.edge_key(a, b)] = true
	# Every piece a blocked edge cuts a component into holds an end of such an edge.
	var areas: PackedInt32Array = ww._components.duplicate()
	var first_new: int = ww._nodes.size()
	var area := first_new
	for edge: int in blocked:
		for end: int in [edge >> 20, edge & 0xFFFFF]:
			if areas[end] >= first_new: continue
			areas[end] = area
			var pending: Array[int] = [end]
			while not pending.is_empty():
				var node: int = pending.pop_back()
				for next: int in ww._links[node]:
					if areas[next] == area or blocked.has(ww.edge_key(node, next)): continue
					areas[next] = area
					pending.append(next)
			area += 1
	_fence_state = {"key": key, "blocked": blocked, "areas": areas}
	return _fence_state


func _session_sailing_piers() -> Array:
	if _session.is_empty(): return world.sailing_piers()
	if _session["sailing_piers"] == null: _session["sailing_piers"] = world.sailing_piers()
	return _session["sailing_piers"]


func _session_riding_stations() -> Array:
	if _session.is_empty(): return world.riding_stations()
	if _session["riding_stations"] == null: _session["riding_stations"] = world.riding_stations()
	return _session["riding_stations"]


func _session_riding_bus_stops() -> Array:
	if _session.is_empty(): return world.riding_bus_stops()
	if _session["riding_bus_stops"] == null: _session["riding_bus_stops"] = world.riding_bus_stops()
	return _session["riding_bus_stops"]


func _session_play_spots(item, piers = null) -> Array:
	if piers != null or _session.is_empty() or int(_session.get("item_id", 0)) != item.get_instance_id():
		return world.play_spots(item, piers)
	if _session["play_spots"] == null:
		_session["play_spots"] = world.play_spots(item, _session_sailing_piers())
	return _session["play_spots"]


## Sends the figure along a footpath to a place it wishes for; false when none leads there.
func start(item) -> bool:
	var item_id: int = item.get_instance_id()
	if not _session.is_empty() and int(_session.get("item_id", 0)) == item_id: return _start_inner(item)
	_begin_session_for(item_id)
	var ok := _start_inner(item)
	_end_session_for(item_id)
	return ok


func _start_inner(item) -> bool:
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
	var piers: Array = _session_sailing_piers()
	if not piers.is_empty(): places.append("boat")
	var options: Array[String] = world._open_places(item, places, piers)
	if not _session_riding_stations().is_empty(): options.append("trip")
	if not _session_riding_bus_stops().is_empty(): options.append("bus")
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
	# Approach verdicts and gate routes are shared over the whole `start()`
	# (see `_begin_session_for`); outside a session they stay per-attempt.
	var approaches: Dictionary = _session.get("approaches", {})
	# A figure on a pier first comes down its planks to the dry entry.
	var parent = item.get_parent()
	var from: Vector2 = parent.entry_point() if _is_pier(parent) else item.global_position
	var gate_routes: Dictionary = _session.get("gate_routes", {})
	for spot in _goals(item):
		var destination = instance_from_id(spot.feature)
		var planned := _plan_route(item, spot, from, REACH_APPROACH, destination, approaches, gate_routes)
		if planned.is_empty(): continue
		_set_off(item, planned.spot, planned.route)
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
		var hub_plan := _plan_route(item, hub_spot, from, REACH_APPROACH, plan.hub, approaches, gate_routes)
		if hub_plan.is_empty(): return false
		item.journey_wish = item.wish
		_set_off(item, hub_plan.spot, hub_plan.route)
		return true
	return false


## Plans a multi-hop transit journey (train, bus, boat and footpath transfers) from
## `item`'s current location to any free spot matching `goal_wish`.
func plan_transit(item, goal_wish: String, piers = null) -> Dictionary:
	var item_id: int = item.get_instance_id()
	if not _session.is_empty() and int(_session.get("item_id", 0)) == item_id: return _plan_transit_inner(item, goal_wish, piers)
	_begin_session_for(item_id)
	var planned := _plan_transit_inner(item, goal_wish, piers)
	_end_session_for(item_id)
	return planned


func _plan_transit_inner(item, goal_wish: String, piers = null) -> Dictionary:
	if world == null or world._walkways == null or world._walkways.paths.is_empty(): return {}
	if goal_wish not in WISHES: return {}
	var goal_spots := _goals_for_wish(item, goal_wish, piers)
	if goal_spots.is_empty(): return {}
	# A figure away from every hub needs a footpath near it first; decide
	# that before building the hub list and querying hub components.
	var parent = item.get_parent()
	var parent_is_hub: bool = (parent is Station and parent.flag >= 0) or (world._is_bus_stop(parent) and parent.flag >= 0) or _is_pier(parent)
	var from_comps: Array[int] = []
	if not parent_is_hub:
		var from0: Vector2 = parent.entry_point() if _is_pier(parent) else item.global_position
		from_comps = _components_cached(from0, REACH_APPROACH)
		if from_comps.is_empty(): return {}
	# Hubs, their points and components are the same for every wish of one
	# `start()`; only an explicit pier list (a caller-passed subset) bypasses
	# the cache, because it may name different piers.
	var hubs: Array
	var hub_points: Array[Vector2] = []
	var hub_comps: Array = []
	var hub_data: Dictionary = _session.get("hub_data", {})
	if piers == null and hub_data.has("hubs"):
		hubs = hub_data["hubs"]
		hub_points = hub_data["points"]
		hub_comps = hub_data["comps"]
	else:
		hubs = _transit_hubs(piers)
		for hub in hubs:
			var pt := _hub_point(hub)
			hub_points.append(pt)
			hub_comps.append(_components_cached(pt, _hub_reach(hub)))
		if piers == null and not _session.is_empty():
			_session["hub_data"] = {"hubs": hubs, "points": hub_points, "comps": hub_comps}
	if hubs.size() < 2: return {}
	# The reachable set (candidate starts plus ride/footpath transfers, a
	# superset of the verified starts below) bounds which hubs the target
	# search must price.
	var approaches: Dictionary = _session.get("approaches", {})
	var parent_idx := hubs.find(parent)
	if parent_idx < 0 and from_comps.is_empty():
		var from0: Vector2 = parent.entry_point() if _is_pier(parent) else item.global_position
		from_comps = _components_cached(from0, REACH_APPROACH)
		if from_comps.is_empty(): return {}
	var ride_blocked_start: bool = item.arrived and item.journey_wish.is_empty() and parent_idx >= 0
	var start_from: Vector2 = parent.entry_point() if _is_pier(parent) else item.global_position
	var reachable: Dictionary = {}
	var reach_queue: Array[int] = []
	if parent_idx >= 0:
		reachable[parent_idx] = true
		reach_queue.append(parent_idx)
	else:
		for i in hubs.size():
			if _shares_component(from_comps, hub_comps[i]):
				reachable[i] = true
				reach_queue.append(i)
	while not reach_queue.is_empty():
		var cur0: int = reach_queue.pop_front()
		var ride_blocked0: bool = ride_blocked_start and cur0 == parent_idx
		for nxt0 in hubs.size():
			if reachable.has(nxt0): continue
			if not ride_blocked0 and _hubs_ride_connected(hubs[cur0], hubs[nxt0]):
				reachable[nxt0] = true
				reach_queue.append(nxt0)
				continue
			if _shares_component(hub_comps[cur0], hub_comps[nxt0]):
				# Do not drop a hub just because its platform is temporarily
				# full (`_hub_walk_spot` empty): `_journey_wish_for` relies on
				# `walk_hub` to keep the journey goal until a spot frees up.
				# Active journeys skip the start-walk pre-filter entirely so
				# mid-walk positions after alighting never lose their wish.
				if cur0 == parent_idx and item.journey_wish.is_empty():
					if not _fence_reach_has_node_near(start_from, REACH_APPROACH, hub_points[nxt0], _hub_reach(hubs[nxt0]), item, approaches, hubs[nxt0]):
						continue
				reachable[nxt0] = true
				reach_queue.append(nxt0)
	var target_indices: Dictionary = {}
	var target_memo: Dictionary = _session.get("target_memo", {}) if piers == null else {}
	for spot in goal_spots:
		if target_indices.size() == reachable.size(): break
		var spot_pt: Vector2 = spot.get("approach", spot.point)
		var spot_reach := _reach_goal(spot)
		var spot_comps: Array[int] = _components_cached(spot_pt, spot_reach)
		if spot_comps.is_empty(): continue
		for i in hubs.size():
			if target_indices.has(i) or not reachable.has(i): continue
			if _shares_component(hub_comps[i], spot_comps):
				# Spots of one yard share its gate: whether an area leads to
				# it is only asked once per session.
				for area in _areas_near(hub_points[i], _hub_reach(hubs[i])):
					var key := [area, spot_pt, spot_reach, spot.get("feature", 0)]
					if not target_memo.has(key): target_memo[key] = _area_leads_to(area, spot_pt, spot_reach, item, approaches, instance_from_id(spot.feature))
					if target_memo[key]:
						target_indices[i] = true
						break
	if target_indices.is_empty(): return {}
	var start_indices: Array[int] = []
	if parent_idx >= 0:
		if target_indices.has(parent_idx): return {"action": "walk_goal"}
		start_indices.append(parent_idx)
	else:
		var from: Vector2 = parent.entry_point() if _is_pier(parent) else item.global_position
		for i in hubs.size():
			if not _shares_component(from_comps, hub_comps[i]): continue
			var hub_spot := _hub_walk_spot(item, hubs[i], null)
			if hub_spot.is_empty(): continue
			var route: PackedVector2Array = world._walkways.route(from, hub_spot.get("approach", hub_spot.point), REACH_APPROACH, _reach_goal(hub_spot), _cached_approach.bind(item, approaches, hubs[i]), Callable(self, "_goal_link_clear").bind(hub_spot.get("approach", hub_spot.point), item, approaches, hubs[i]), _fences())
			if route.is_empty(): continue
			if not _approach_clear(route[route.size() - 1], hub_spot.get("approach", hub_spot.point), item, hubs[i], false, true): continue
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
			# A figure that has just arrived at its hub never rides straight
			# back (`_start_wish` rejects a "ride" step): do not spend the
			# search on ride edges out of its own hub. Footpath transfers out
			# of it, and rides after a first walk, stay available.
			var ride_blocked: bool = item.arrived and item.journey_wish.is_empty() and parent_idx >= 0 and depth[cur] == 0
			if _hubs_ride_connected(cur_hub, hubs[nxt]) and not ride_blocked:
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
	for pier in (_session_sailing_piers() if piers == null else piers):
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
		if not _session_sailing_piers().has(hub): return {}
		var waiting: Vector2 = hub.free_waiting_spot(item)
		if waiting == Vector2.INF: return {}
		return {"feature": hub.get_instance_id(), "slot": "pier_entry", "point": waiting, "approach": hub.entry_point(), "free": true, "transfer": true, "next_hop": next_hub}
	var place = world._helpers.free_spot(hub)
	if place == null: return {}
	return {"feature": hub.get_instance_id(), "slot": "platform", "point": hub.to_global(place), "dest": hub, "local": place, "free": true, "transfer": true, "next_hop": next_hub}


## Session-cached `components_near`: one `start()` asks for the same points
## (the figure's start, a yard gate) for every spot it tries.
func _components_cached(point: Vector2, reach: float) -> Array:
	if _session.is_empty(): return world._walkways.components_near(point, reach)
	var cache: Dictionary = _session["comps"]
	var key := [point, reach]
	if not cache.has(key): cache[key] = world._walkways.components_near(point, reach)
	return cache[key]


## Session-cached fence areas (see `_fences`) with a node within `reach` of `point`.
func _areas_near(point: Vector2, reach: float) -> Array:
	var cache: Dictionary = _session.get("areas_near", {})
	var key := [point, reach]
	if cache.has(key): return cache[key]
	var ww = world._walkways
	var areas: PackedInt32Array = _fences().areas
	var found: Dictionary = {}
	for i in ww._nodes_near_buckets(point, reach):
		if not found.has(areas[i]) and point.distance_squared_to(ww._nodes[i]) <= reach * reach: found[areas[i]] = true
	cache[key] = found.keys()
	return cache[key]


## Whether some node of the fence area `area` within `reach` of `target` has a clear last link to it.
func _area_leads_to(area: int, target: Vector2, reach: float, item, approaches: Dictionary, destination) -> bool:
	var ww = world._walkways
	var areas: PackedInt32Array = _fences().areas
	var nodes: Array = []
	for i in ww._nodes_near_buckets(target, reach):
		var gap: float = target.distance_squared_to(ww._nodes[i])
		if areas[i] == area and gap <= reach * reach: nodes.append([gap, i])
	nodes.sort()
	for entry in nodes:
		if _goal_link_clear(ww._nodes[entry[1]], target, item, approaches, destination): return true
	return false


func _dest_bounds(destination) -> Rect2:
	if destination == null or not is_instance_valid(destination): return Rect2()
	var bounds := Rect2()
	if destination is Station:
		bounds = destination.bounds_rect()
	elif "is_house" in destination and destination.is_house():
		bounds = destination.HouseArt.footprint(destination.kind)
	elif "kind" in destination and destination.kind in ["bus_stop", "bus_terminal", "warehouse", "parking", "fuel", "depot", "garden", "playground", "observatory", "pier"]:
		bounds = destination.BOUNDS
	elif "kind" in destination and destination.kind == "rocks":
		bounds = destination.placement_footprint()
	return bounds


func _dest_world_bounds(destination) -> Rect2:
	if destination == null or not is_instance_valid(destination): return Rect2()
	var did: int = destination.get_instance_id()
	var cache: Dictionary = _session.get("dest_bounds", {})
	if cache.has(did): return cache[did]
	var bounds := _dest_bounds(destination)
	var world_bounds := Rect2()
	if bounds.has_area():
		var xf: Transform2D = destination.global_transform
		var c0: Vector2 = xf * bounds.position
		world_bounds = Rect2(c0, Vector2.ZERO)
		world_bounds = world_bounds.expand(xf * Vector2(bounds.end.x, bounds.position.y))
		world_bounds = world_bounds.expand(xf * bounds.end)
		world_bounds = world_bounds.expand(xf * Vector2(bounds.position.x, bounds.end.y))
		world_bounds = world_bounds.grow(0.5)
	if not _session.is_empty(): cache[did] = world_bounds
	return world_bounds


func _point_in_dest(point: Vector2, destination) -> bool:
	if destination == null or not is_instance_valid(destination): return false
	var world_bounds := _dest_world_bounds(destination)
	if not world_bounds.has_area() or not world_bounds.has_point(point): return false
	return _dest_bounds(destination).has_point(destination.to_local(point))


func _cached_approach(from: Vector2, to: Vector2, item, results: Dictionary, destination, goal_link := false) -> bool:
	var dest_id := 0
	if destination != null and is_instance_valid(destination):
		if goal_link or _is_pier(destination) or _point_in_dest(to, destination):
			dest_id = destination.get_instance_id()
	var key := [from, to, dest_id, goal_link]
	if not results.has(key): results[key] = _approach_clear(from, to, item, destination if dest_id != 0 else null, false, goal_link)
	return results[key]


func _is_pier(node) -> bool:
	return node != null and "kind" in node and node.kind == "pier"


func _reach_start(item) -> float:
	var parent = item.get_parent()
	# The deck of a pier is wood over water, not a platform to cross at will.
	if _is_pier(parent): return REACH_START
	return REACH_PLATFORM if parent != null and parent.has_method("platform_hit_test") else REACH_START


## One obstacle for `_approach_clear`: the node, its footprint, its global
## transform, the footprint's world-space axis-aligned bounds, and its
## inverse transform (computed lazily by `_entry_inv` — most obstacles are
## never near a sample and never need it).
static func _obstacle_entry(node: Node2D, bounds: Rect2) -> Array:
	var xf: Transform2D = node.global_transform
	var corners := [xf * bounds.position, xf * Vector2(bounds.end.x, bounds.position.y), xf * bounds.end, xf * Vector2(bounds.position.x, bounds.end.y)]
	var world_bounds := Rect2(corners[0], Vector2.ZERO)
	for corner in corners: world_bounds = world_bounds.expand(corner)
	# Grow past the half-open rectangle edges: a footprint corner exactly on
	# the box edge must not let a sample on that edge skip the local test.
	return [node, bounds, xf, world_bounds.grow(0.5), null]


static func _entry_inv(entry: Array) -> Transform2D:
	if entry[4] == null: entry[4] = (entry[2] as Transform2D).affine_inverse()
	return entry[4]


## Every feature footprint in the world, built once per planning session
## (the figure-specific exclusions — its parent, its start yard — are
## applied in `_approach_clear` itself, so the list is shareable).
func _build_obstacles() -> Array:
	var obstacles: Array = []
	for feature in world._features:
		if not is_instance_valid(feature): continue
		var bounds := Rect2()
		if feature.is_house(): bounds = feature.HouseArt.footprint(feature.kind)
		elif feature.kind in ["bus_stop", "bus_terminal", "warehouse", "parking", "fuel", "depot", "garden", "playground", "pier"]: bounds = feature.BOUNDS
		elif feature.kind == "observatory": bounds = feature.placement_footprint()
		elif feature.kind == "rocks": bounds = feature.placement_footprint()
		if bounds.has_area(): obstacles.append(_obstacle_entry(feature, bounds))
	return obstacles


func _build_station_bounds() -> Array:
	var bounds_list: Array = []
	for station in world._all_stations():
		bounds_list.append(_obstacle_entry(station, station.bounds_rect()))
	return bounds_list


func _session_obstacles() -> Array:
	if _session.is_empty(): return _build_obstacles()
	if _session["obstacles"] == null: _session["obstacles"] = _build_obstacles()
	return _session["obstacles"]


func _session_station_bounds() -> Array:
	if _session.is_empty(): return _build_station_bounds()
	if _session["station_bounds"] == null: _session["station_bounds"] = _build_station_bounds()
	return _session["station_bounds"]


func _session_crossing_axes() -> Array:
	if _session.is_empty(): return _crossing_axes()
	if _session["crossing_axes"] == null: _session["crossing_axes"] = _crossing_axes()
	return _session["crossing_axes"]


## Longer approaches cross open ground only. The short existing approach across a
## platform, garden or doorway keeps its usual access to the footpath. A walk to
## or from a pier always checks the approach for water, so nobody steps into the
## lake instead of using the dry entry.
func _approach_clear(from: Vector2, to: Vector2, item, destination = null, full := false, goal_link := false) -> bool:
	var distance := from.distance_to(to)
	var parent = item.get_parent()
	# The last link to a spot in front of an observatory is on open ground, not through a
	# door: however short, it is checked against roads, rails and buildings.
	if goal_link and destination != null and "kind" in destination and destination.kind == "observatory": full = true
	# A garden or playground can be entered or left only through the gate in its
	# front fence, whether the yard is where the figure stands or where it goes.
	for yard in _yards():
		if Geometry2D.get_closest_point_to_segment(yard.global_position, from, to).distance_squared_to(yard.global_position) > YARD_REACH * YARD_REACH: continue
		if _crosses_yard_fence(from, to, yard): return false
	var over_pier: bool = _is_pier(parent) or _is_pier(destination)
	if distance <= 4.0: return true
	# A full check (a step-aside) samples every obstacle along the way instead
	# of taking the short link's usual shortcut past roads, rails and buildings.
	# A goal link (footpath node to the place) never takes the platform reach
	# just because the figure started on a platform: leaving home reaches
	# 240 px, so returning must check the same ground past the short 48 px.
	var short_reach := REACH_START if goal_link else _reach_start(item)
	if not full and not over_pier and distance <= short_reach:
		return not _segment_wet(from, to)
	# A short link to or from a pier only has to stay out of the water; the other
	# obstacles keep their usual reach around a platform or a door.
	var short_pier_link := over_pier and not full and distance <= short_reach
	var steps := ceili(distance / 8.0)
	var landscape = world._landscape
	# A full check may leave the footprint the figure starts in (a figure at a
	# house door stands inside its footprint): samples are allowed while it
	# is still coming out of that one footprint, but re-entering it, and every
	# other obstacle, still counts.
	# Obstacle footprints and station bounds do not change along this walk:
	# resolve them once per planning session instead of per call (the lists
	# keep the membership and order of the scans they replace; the parent
	# and start-yard exclusions below are per figure). Each entry also
	# carries the inverse transform and the world-space bounds of the
	# footprint: the axis-aligned box is a conservative broad phase, so a
	# sample outside it cannot be inside the (possibly rotated) footprint
	# and skips the local-frame test entirely.
	var obstacles: Array = _session_obstacles()
	var station_bounds: Array = _session_station_bounds()
	# The yard it stands in is judged by its position too: after a reroute it already
	# stands in the cargo layer, still inside the yard it has to leave.
	var start_yard = _yard_at(from)
	var start_bounds_feature = null
	if full:
		for entry in obstacles:
			var start_feature = entry[0]
			if start_feature == parent or start_feature == start_yard or not is_instance_valid(start_feature): continue
			if entry[1].has_point(start_feature.to_local(from)):
				start_bounds_feature = start_feature
				break
	var exited_start := false
	# A figure dropped on a road or rail may step off it onto a nearby footpath:
	# samples are allowed while it is still leaving the road or rail it starts
	# in, up to START_EXIT_ROAD/RAIL from where it stands (never across the
	# whole width or lengthwise along it), and once a sample is clear,
	# re-entering any road or rail is refused. The target must not itself be
	# on a road or rail, and goal links and step-asides (full) keep the strict
	# check.
	var may_leave_start := false
	var start_on_road := false
	var start_on_rail := false
	var road_reach: float = world._roads.Art.SHOULDER * 0.5
	var crossing_axes := _session_crossing_axes()
	if not full and not goal_link and not over_pier:
		start_on_road = _road_hit(from, road_reach, crossing_axes)
		start_on_rail = landscape.near_rail(from, world.Track.BED_HALF)
		if (start_on_road or start_on_rail) and not _road_hit(to, road_reach, crossing_axes) and not landscape.near_rail(to, world.Track.BED_HALF):
			may_leave_start = true
	var exited_start_road := false
	var exited_start_rail := false
	# Broad phases over the whole walk, computed once: a layer with nothing
	# near the walk's rectangle cannot answer true at any sample, so its
	# per-sample query is skipped. Each check is a conservative superset of
	# the per-sample result (see the index methods), never a substitute.
	var link_rect := Rect2(from, to - from).abs()
	var check_water: bool = world._streams.water_near_rect(link_rect)
	var check_rail: bool = landscape.rail_near_segment(from, to, float(world.Track.BED_HALF))
	var road_reach_sq := road_reach * road_reach
	var active_road_segs: Array = []
	var road_network = world._roads.network
	for id in road_network.candidates(from, to):
		var seg: Dictionary = road_network.segments[id]
		var sa: Vector2 = seg.a
		var sb: Vector2 = seg.b
		if _segments_within(from, to, sa, sb, road_reach): active_road_segs.append([sa, sb])
	for axis in crossing_axes:
		if _segments_within(from, to, axis[0], axis[1], road_reach): active_road_segs.append(axis)
	var check_road: bool = not active_road_segs.is_empty()
	var active_obstacles: Array = []
	var active_station_bounds: Array = []
	if not short_pier_link:
		for entry in obstacles:
			if not (entry[3] as Rect2).intersects(link_rect, true): continue
			var feature = entry[0]
			if feature == parent or feature == start_yard: continue
			if feature == destination and entry[3].has_point(to) and entry[1].has_point(_entry_inv(entry) * to): continue
			active_obstacles.append(entry)
		for entry in station_bounds:
			if not (entry[3] as Rect2).intersects(link_rect, true): continue
			var station = entry[0]
			if station == parent: continue
			if station == destination and entry[3].has_point(to) and entry[1].has_point(_entry_inv(entry) * to): continue
			active_station_bounds.append(entry)
	# Nothing near the walk can refuse it: no need to sample it.
	if not check_water and (short_pier_link or not (check_road or check_rail) and active_obstacles.is_empty() and active_station_bounds.is_empty()): return true
	for i in range(1, steps + 1):
		var point := from.lerp(to, float(i) / steps)
		if check_water and world._streams.near_water(point): return false
		if short_pier_link: continue
		var travelled := distance * float(i) / steps
		if check_road and _road_segs_hit(point, road_reach_sq, active_road_segs):
			if not (may_leave_start and start_on_road and not exited_start_road): return false
			if travelled > START_EXIT_ROAD: return false
		elif start_on_road:
			exited_start_road = true
		if check_rail and landscape.near_rail(point, world.Track.BED_HALF):
			if not (may_leave_start and start_on_rail and not exited_start_rail): return false
			if travelled > START_EXIT_RAIL: return false
		elif start_on_rail:
			exited_start_rail = true
		for entry in active_obstacles:
			var feature = entry[0]
			if entry[3].has_point(point) and entry[1].has_point(_entry_inv(entry) * point):
				if feature == start_bounds_feature and not exited_start: continue
				return false
			if feature == start_bounds_feature: exited_start = true
		for entry in active_station_bounds:
			if entry[3].has_point(point) and entry[1].has_point(_entry_inv(entry) * point): return false
	return true


## Whether segments `a`-`b` and `c`-`d` come within `reach` of each other (with a
## little to spare): where they do not, no sample on the first can touch the second.
static func _segments_within(a: Vector2, b: Vector2, c: Vector2, d: Vector2, reach: float) -> bool:
	if not Rect2(c, d - c).abs().grow(reach).intersects(Rect2(a, b - a).abs(), true): return false
	var ends := Geometry2D.get_closest_points_between_segments(a, b, c, d)
	return ends[0].distance_to(ends[1]) <= reach + 0.5


## Whether `point` lies within squared distance `reach_sq` of any pre-filtered
## road or crossing segment.
static func _road_segs_hit(point: Vector2, reach_sq: float, segs: Array) -> bool:
	for seg in segs:
		if Geometry2D.get_closest_point_to_segment(point, seg[0], seg[1]).distance_squared_to(point) <= reach_sq: return true
	return false


## Road axes of the crossing features `Roads.crossing_snap` considers for a
## point (the same filter), resolved once per walk instead of per sample.
func _crossing_axes() -> Array:
	var axes: Array = []
	for feature in world._features:
		if feature.kind != "crossing" or (feature.road_connected and not feature.preview) or feature.crossing_suppressed or feature.attached_track == null: continue
		var axis: PackedVector2Array = feature.crossing_road_points()
		if not axis.is_empty(): axes.append([axis[0], axis[-1]])
	return axes


## `Roads.near_road(point)` at margin 0, with the crossing axes resolved
## once per walk: network segments near the point, or a crossing axis
## within reach of it — the same two halves `near_road` combines.
func _road_hit(point: Vector2, reach: float, crossing_axes: Array) -> bool:
	if world._roads.network.near(point, reach): return true
	var reach_sq := reach * reach
	for axis in crossing_axes:
		if Geometry2D.get_closest_point_to_segment(point, axis[0], axis[1]).distance_squared_to(point) <= reach_sq: return true
	return false


## Whether a figure may stand at `point`: not in water, on a road or a rail bed, nor inside
## a building or a station.
func ground_clear(point: Vector2) -> bool:
	if world._streams.near_water(point) or world._landscape.near_rail(point, world.Track.BED_HALF): return false
	if _road_hit(point, world._roads.Art.SHOULDER * 0.5, _session_crossing_axes()): return false
	for entry in _session_obstacles() + _session_station_bounds():
		if entry[3].has_point(point) and entry[1].has_point(_entry_inv(entry) * point): return false
	return true


## Whether a short final step would touch water; the dry pier entry stays dry.
func _segment_wet(from: Vector2, to: Vector2) -> bool:
	if not world._streams.water_near_rect(Rect2(from, to - from).abs()): return false
	var steps := maxi(1, ceili(from.distance_to(to) / 8.0))
	for i in range(1, steps + 1):
		if world._streams.near_water(from.lerp(to, float(i) / steps)): return true
	return false


## Fence geometry per yard kind, built once: the fence points are class
## constants, so their packed form, bounds and per-segment bounds are the
## same for every yard of a kind.
static var _fence_cache: Dictionary = {}


static func _fence_data(yard) -> Dictionary:
	var fence: Array = _yard_fence(yard)
	if fence.is_empty(): return {}
	var key := String(yard.kind)
	if _fence_cache.has(key): return _fence_cache[key]
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for point in fence:
		low = low.min(point)
		high = high.max(point)
	var segs: Array = []
	for i in fence.size() - 1:
		var a: Vector2 = fence[i]
		var b: Vector2 = fence[i + 1]
		segs.append([a, b, Rect2(a, b - a).abs()])
	var data := {"packed": PackedVector2Array(fence), "bbox": Rect2(low, high - low), "segs": segs}
	_fence_cache[key] = data
	return data


## The fence polyline of a garden or playground in its own frame, from one gate
## post around the yard to the other; empty for anything else.
static func _yard_fence(yard) -> Array:
	if yard == null or not is_instance_valid(yard): return []
	if not "kind" in yard or not yard.kind in ["garden", "playground"]: return []
	return yard.Art.FENCE


## The yards of the world, prepared once per planning attempt (see `_begin_yards`).
## The ready flag separates a prepared empty list (a world without yards) from
## no preparation at all, so an empty world is not rescanned on every check.
var _yards_now: Array = []
var _yards_ready := false
## Nesting depth of `_begin_yards`: a session (or an outer planning attempt)
## prepares the list once and inner attempts join it instead of rescanning.
var _yards_depth := 0


func _yards() -> Array:
	if _yards_ready: return _yards_now
	var result: Array = []
	for feature in world._features:
		if is_instance_valid(feature) and "kind" in feature and feature.kind in ["garden", "playground"]: result.append(feature)
	return result


func _begin_yards() -> Dictionary:
	if _yards_depth > 0:
		_yards_depth += 1
		return {"nested": true}
	_yards_depth = 1
	var previous := {"list": _yards_now, "ready": _yards_ready}
	_yards_now = []
	_yards_ready = true
	for feature in world._features:
		if is_instance_valid(feature) and "kind" in feature and feature.kind in ["garden", "playground"]: _yards_now.append(feature)
	return previous


func _end_yards(previous: Dictionary) -> void:
	if previous.get("nested", false):
		_yards_depth = maxi(0, _yards_depth - 1)
		return
	_yards_depth = 0
	_yards_now = previous.list
	_yards_ready = previous.ready


## The yard whose fenced plot contains `point`, judged by position alone (a
## figure halted mid-walk stands in the cargo layer, still inside its yard).
func _yard_at(point: Vector2):
	for feature in _yards():
		if point.distance_squared_to(feature.global_position) > YARD_REACH * YARD_REACH: continue
		var data := _fence_data(feature)
		if data.is_empty(): continue
		if Geometry2D.is_point_in_polygon(feature.to_local(point), data.packed): return feature
	return null


## The gate of a yard in world space: the middle of the opening between its fence posts.
func _yard_gate(yard) -> Vector2:
	var fence: Array = _yard_fence(yard)
	if fence.is_empty(): return yard.global_position
	return yard.to_global((fence[0] + fence[fence.size() - 1]) * 0.5)


## Whether segments `a`-`b` and `c`-`d` meet, including a collinear overlap
## along the fence (which `segment_intersects_segment` reports as no hit).
static func _segments_cross(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	if Geometry2D.segment_intersects_segment(a, b, c, d) != null: return true
	var axis := d - c
	var span := axis.length_squared()
	if span < 0.000001: return false
	var length := sqrt(span)
	if absf(axis.cross(a - c)) / length > 0.01 or absf(axis.cross(b - c)) / length > 0.01: return false
	var t0 := (a - c).dot(axis) / span
	var t1 := (b - c).dot(axis) / span
	return minf(1.0, maxf(t0, t1)) - maxf(0.0, minf(t0, t1)) > 0.001


## Whether the straight walk from `from` to `to` crosses the fence of `yard`
## anywhere but through the gate opening in its front edge. Exact segment
## intersections against the fence pieces, in the yard's own frame.
static func crosses_yard_fence(from: Vector2, to: Vector2, yard) -> bool:
	var data := _fence_data(yard)
	if data.is_empty(): return false
	if Geometry2D.get_closest_point_to_segment(yard.global_position, from, to).distance_squared_to(yard.global_position) > YARD_REACH * YARD_REACH: return false
	var a: Vector2 = yard.to_local(from)
	var b: Vector2 = yard.to_local(to)
	# The grow covers the garden gate posts, which stand proud of the fence line.
	var query := Rect2(a, b - a).abs().grow(3.0)
	if not (data.bbox as Rect2).intersects(query): return false
	for seg in data.segs:
		if not (seg[2] as Rect2).intersects(query): continue
		if _segments_cross(a, b, seg[0], seg[1]): return true
	# The garden gate posts stand 5 wide on the fence line at x = Â±30: the walk
	# only passes through the clear opening between their inner faces.
	if yard.kind == "garden":
		for post in [Rect2(27.5, 101.5, 5, 5), Rect2(-32.5, 101.5, 5, 5)]:
			if _segment_hits_rect(a, b, post): return true
	return false


## Whether segment `a`-`b` enters `rect` (touching its border counts).
static func _segment_hits_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	if rect.has_point(a) or rect.has_point(b): return true
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for e in corners.size():
		if _segments_cross(a, b, corners[e], corners[(e + 1) % corners.size()]): return true
	return false


## Instance spelling of `crosses_yard_fence`, kept for the walk checks below.
func _crosses_yard_fence(from: Vector2, to: Vector2, yard) -> bool:
	return crosses_yard_fence(from, to, yard)


## Whether any segment of `points` (world space) crosses the fence of `yard`
## outside its gate opening. Shared by drawing, placement and generated paths.
static func path_crosses_yard_fence(points: PackedVector2Array, yard) -> bool:
	if points.size() < 2 or _yard_fence(yard).is_empty(): return false
	for i in points.size() - 1:
		if crosses_yard_fence(points[i], points[i + 1], yard): return true
	return false


## Whether any segment of `points` crosses any garden or playground fence
## outside its gate opening.
func path_crosses_any_yard_fence(points: PackedVector2Array) -> bool:
	if points.size() < 2: return false
	for yard in _yards():
		if path_crosses_yard_fence(points, yard): return true
	return false


## Whether the last link from a goal node at `node` to `target` is fully clear
## (water, road, rail, fences and buildings), shared over one planning attempt.
func _goal_link_clear(node: Vector2, target: Vector2, item, approaches: Dictionary, destination) -> bool:
	return _cached_approach(node, target, item, approaches, destination, true)


## The graph route to `spot`'s approach (or place), with every edge and the
## final link kept clear of yard fences. Identical searches within one planning
## attempt (the spots of one yard share its gate) are served from `cache`.
func _normal_route(item, spot: Dictionary, from: Vector2, reach_from: float, destination, approaches: Dictionary, cache: Dictionary) -> Dictionary:
	var target: Vector2 = spot.get("approach", spot.point)
	var key := [destination.get_instance_id() if is_instance_valid(destination) else 0, target, from]
	if cache.has(key):
		var hit: PackedVector2Array = cache[key]
		return {"route": hit, "spot": spot} if not hit.is_empty() else {}
	# Exact pre-check: a route needs a start node and a goal node sharing a
	# component, and at least one fence-reachable node near the target;
	# without one the search below cannot succeed, so skip it entirely.
	if not _shares_component(_components_cached(from, reach_from), _components_cached(target, _reach_goal(spot))):
		cache[key] = PackedVector2Array()
		return {}
	if not _fence_reach_has_node_near(from, reach_from, target, _reach_goal(spot), item, approaches, destination):
		cache[key] = PackedVector2Array()
		return {}
	var route: PackedVector2Array = world._walkways.route(from, target, reach_from, _reach_goal(spot), _cached_approach.bind(item, approaches, destination), Callable(self, "_goal_link_clear").bind(target, item, approaches, destination), _fences())
	if route.is_empty() or not _approach_clear(route[route.size() - 1], target, item, destination, false, true):
		cache[key] = PackedVector2Array()
		return {}
	cache[key] = route
	return {"route": route, "spot": spot}


## The route to `spot` from `from`, or {} when none leads there. A figure
## already inside the destination yard walks straight to its place. Otherwise a
## footpath drawn into the yard (or ending at its gate) leads straight there
## when the final walk off it stays inside the fence; failing that, the figure
## enters through the gate. A figure leaving a yard whose direct link out would
## cross the fence goes via the gate instead. The returned spot loses its
## approach point on a straight yard route.
func _plan_route(item, spot: Dictionary, from: Vector2, reach_from: float, destination, approaches: Dictionary, cache := {}) -> Dictionary:
	var previous_yards := _begin_yards()
	var planned := _plan_route_inner(item, spot, from, reach_from, destination, approaches, cache)
	_end_yards(previous_yards)
	return planned


## Session-cached set of the fence areas (see `_fences`) a figure at `from` can
## step into: those with a node within `reach_from` that passes `_cached_approach`.
## Uses the shared `[from, reach_from]` key when no start node sits inside
## `destination`, or a destination-scoped key when one does (so every slot of a
## yard near the figure reuses the same answer).
func _reachable_areas(from: Vector2, reach_from: float, item, approaches: Dictionary, destination):
	if _session.is_empty(): return null
	if _is_pier(item.get_parent()) or _is_pier(destination): return null
	var ww = world._walkways
	var reach_sq := reach_from * reach_from
	var fence_cache: Dictionary = _session["fence_reach"]
	var hit_dest := false
	var dest_id := 0
	if destination != null and is_instance_valid(destination):
		dest_id = destination.get_instance_id()
		var dkey := [dest_id, from, reach_from]
		var near_cache: Dictionary = _session["dest_near_start"]
		if near_cache.has(dkey):
			hit_dest = near_cache[dkey]
		else:
			var dwb := _dest_world_bounds(destination)
			var start_rect := Rect2(from - Vector2.ONE * reach_from, Vector2.ONE * (reach_from * 2.0))
			if dwb.has_area() and dwb.intersects(start_rect):
				for i in ww._nodes_near_buckets(from, reach_from):
					var node_pt: Vector2 = ww._nodes[i]
					if from.distance_squared_to(node_pt) <= reach_sq and _point_in_dest(node_pt, destination):
						hit_dest = true
						break
			near_cache[dkey] = hit_dest
	var reach_key: Array = [from, reach_from, dest_id] if hit_dest else [from, reach_from]
	if fence_cache.has(reach_key): return fence_cache[reach_key]
	var reached: Dictionary = {}
	var areas: PackedInt32Array = _fences().areas
	var app_dest = destination if hit_dest else null
	# Nearest first: the likeliest to be clear, and the ones `route()` asks for.
	var starts: Array = []
	for i in ww._nodes_near_buckets(from, reach_from):
		var gap: float = from.distance_squared_to(ww._nodes[i])
		if gap <= reach_sq: starts.append([gap, i])
	starts.sort()
	for entry in starts:
		var area: int = areas[entry[1]]
		if reached.has(area): continue
		if _cached_approach(from, ww._nodes[entry[1]], item, approaches, app_dest): reached[area] = true
	fence_cache[reach_key] = reached
	return reached


## Necessary condition for `Walkways.route()` from `(from, reach_from)` to
## `(target, reach_to)` past the yard fences. Returns `true`
## conservatively whenever the session cache does not apply.
func _fence_reach_has_node_near(from: Vector2, reach_from: float, target: Vector2, reach_to: float, item, approaches: Dictionary, destination) -> bool:
	var reached = _reachable_areas(from, reach_from, item, approaches, destination)
	if reached == null: return true
	if reached.is_empty(): return false
	var ww = world._walkways
	var areas: PackedInt32Array = _fences().areas
	var reach_sq := reach_to * reach_to
	for i in ww._nodes_near_buckets(target, reach_to):
		if reached.has(areas[i]) and target.distance_squared_to(ww._nodes[i]) <= reach_sq: return true
	return false


## Session-cached necessary condition for a direct route into `dest_yard`:
## first rejects yards whose component does not meet the start's components,
## then rejects yards with no fence-reachable walkway node near the yard's
## world bounds. Any slot of the yard can succeed only if some node reachable
## from `from` (within `reach_from`, past the yard fences) lies
## within `REACH_GROUNDS_PLACE` of the yard's bounds.
func _yard_direct_impossible(dest_yard, from: Vector2, reach_from: float, item, approaches: Dictionary) -> bool:
	if _session.is_empty(): return false
	var cache: Dictionary = _session["yard_direct_miss"]
	var key := [dest_yard.get_instance_id(), from, reach_from]
	if cache.has(key): return cache[key]
	var world_bounds := _dest_world_bounds(dest_yard)
	var radius := 0.0
	for corner in [world_bounds.position, Vector2(world_bounds.end.x, world_bounds.position.y), world_bounds.end, Vector2(world_bounds.position.x, world_bounds.end.y)]:
		radius = maxf(radius, corner.distance_to(dest_yard.global_position))
	if not _shares_component(_components_cached(from, reach_from), _components_cached(dest_yard.global_position, REACH_GROUNDS_PLACE + radius)):
		cache[key] = true
		return true
	var reached = _reachable_areas(from, reach_from, item, approaches, dest_yard)
	if reached == null:
		cache[key] = false
		return false
	var padded := world_bounds.grow(REACH_GROUNDS_PLACE)
	var impossible := true
	var ww = world._walkways
	var areas: PackedInt32Array = _fences().areas
	for i in ww._nodes_near_buckets(padded.get_center(), maxf(padded.size.x, padded.size.y) * 0.5 + 1.0):
		if reached.has(areas[i]) and padded.has_point(ww._nodes[i]):
			impossible = false
			break
	cache[key] = impossible
	return impossible


func _plan_route_inner(item, spot: Dictionary, from: Vector2, reach_from: float, destination, approaches: Dictionary, cache: Dictionary) -> Dictionary:
	if world._walkways == null: return {}
	var start_yard = _yard_at(from)
	var dest_yard = destination if is_instance_valid(destination) and "kind" in destination and destination.kind in ["garden", "playground"] else null
	if start_yard != null and start_yard == dest_yard and spot.has("approach") and _approach_clear(from, spot.point, item, destination):
		var placed: Dictionary = spot.duplicate()
		placed.erase("approach")
		return {"route": PackedVector2Array(), "spot": placed}
	var checker := _cached_approach.bind(item, approaches, destination)
	var direct := {}
	if dest_yard != null and spot.has("approach"):
		var direct_route := PackedVector2Array()
		if not _yard_direct_impossible(dest_yard, from, reach_from, item, approaches) and _shares_component(_components_cached(from, reach_from), _components_cached(spot.point, REACH_GROUNDS_PLACE)) and _fence_reach_has_node_near(from, reach_from, spot.point, REACH_GROUNDS_PLACE, item, approaches, destination):
			direct_route = world._walkways.route(from, spot.point, reach_from, REACH_GROUNDS_PLACE, checker, Callable(self, "_goal_link_clear").bind(spot.point, item, approaches, destination), _fences())
		if not direct_route.is_empty() and _approach_clear(direct_route[direct_route.size() - 1], spot.point, item, destination, false, true):
			var straight: Dictionary = spot.duplicate()
			straight.erase("approach")
			direct = {"route": direct_route, "spot": straight}
	if not direct.is_empty():
		# Standing on a footpath already, a route that first jumps a gap to
		# another path is only a fallback: this path's own way in through the
		# gate (below) comes first.
		var starts_near: bool = direct.route.is_empty() or from.distance_to(direct.route[0]) <= REACH_START
		if starts_near or world._walkways.nearest_node(from, REACH_START) < 0:
			return direct
	var normal := _normal_route(item, spot, from, reach_from, destination, approaches, cache)
	if not normal.is_empty(): return normal
	if not direct.is_empty(): return direct
	if start_yard != null and dest_yard != start_yard:
		var gate := _yard_gate(start_yard)
		if _approach_clear(from, gate, item, destination):
			var outward := _normal_route(item, spot, gate, REACH_APPROACH, destination, {}, cache)
			if not outward.is_empty():
				var combined := PackedVector2Array([gate])
				combined.append_array(outward.route)
				return {"route": combined, "spot": spot}
	return {}


func _reach_goal(spot: Dictionary) -> float:
	if spot.slot == "platform": return REACH_PLATFORM
	# The path ends at the dry entry; the walk over the planks follows.
	if spot.slot == "pier_entry": return REACH_GOAL
	# Leaving a house reaches 240 px to the footpath, so returning to its door
	# reaches just as far; the goal link still checks every obstacle between.
	if spot.slot in ["door", TowerGazing.ENTER] or spot.slot in TowerGazing.SPOTS: return REACH_APPROACH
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
	# The destination vanished under the walk (removed feature): stop where the
	# figure stands instead of following stale points to a cancelled place.
	var goal_node = item.walk_goal.get("node")
	if goal_node != null and not _feature_live(goal_node):
		_walkers.erase(item)
		_halt(item)
		return
	if index >= points.size():
		_arrive(item, spot)
		return
	var target: Vector2 = world._cargo_layer.to_local(points[index])
	# Something may have been built across the open ground before an observatory's spot
	# since the way was planned: look once more before setting foot on it. A blocked
	# visit ends here and the figure goes on like any other.
	if index == points.size() - 1 and (spot.get("slot", "") in TowerGazing.SPOTS or spot.get("slot", "") == TowerGazing.ENTER) and not spot.has("checked"):
		spot["checked"] = true
		if not ground_clear(points[index]) or not _approach_clear(item.global_position, points[index], item, goal_node, false, true):
			_walkers.erase(item)
			_halt(item)
			return
	# A train near a board crossing: wait calmly before it, never on the rails.
	if world._walkways != null and world._walkways.rail_wait(item.global_position, world._cargo_layer.to_global(target)):
		item.walk_to(item.position, 0.15, func() -> void: _step(item, spot, points, index))
		return
	# A long approach step towards a linked zebra stops at the curb first,
	# so the permission below is always checked right at the curb — never
	# authorized from far away before the light has a chance to turn red.
	if world._walkways != null:
		var curb_stop: Vector2 = world._walkways.pedestrian_curb_stop(item.global_position, world._cargo_layer.to_global(target))
		if curb_stop.is_finite():
			var stop_local: Vector2 = world._cargo_layer.to_local(curb_stop)
			var stop_duration := maxf(item.position.distance_to(stop_local) / WALK_SPEED, 0.05)
			item.walk_to(stop_local, stop_duration, func() -> void: _step(item, spot, points, index))
			return
	# A pedestrian signal showing red at a signalized zebra: wait calmly at
	# the curb (the wait refreshes its demand every 0.15 s), never on the road.
	if world._walkways != null and world._walkways.pedestrian_signal_wait(item.global_position, world._cargo_layer.to_global(target)):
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
			step_aside(item)
			return
		if not world.sailing_piers().has(pier):
			step_aside(item)
			return
		var waiting: Vector2 = pier.free_waiting_spot(item)
		if waiting == Vector2.INF:
			step_aside(item)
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
		if not _feature_live(dest):
			_halt(item)
			return
		var free = world._helpers.free_spot(dest)
		if free == null:
			# The last place went on the way: the journey is over, as with a cancelled walk.
			_halt(item)
			return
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
	if spot.slot in TowerGazing.SPOTS or spot.slot == TowerGazing.ENTER:
		gazing.arrive(item, spot)
		return
	if world.request_figure_move(item.get_instance_id(), spot.feature, spot.slot): return
	# Somebody was quicker and the place is taken: try the other free places of the
	# same playground or garden, and otherwise step aside.
	if spot.slot != "door":
		for other in _goals(item):
			if other.feature != spot.feature or other.slot == spot.slot: continue
			if world.request_figure_move(item.get_instance_id(), other.feature, other.slot): return
	step_aside(item)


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
	# The observatory's goals only make sense for a figure at a tower (a damaged save).
	if node != null and (slot in TowerGazing.SPOTS or slot == TowerGazing.ENTER) and (item.character_kind.is_empty() or not ("kind" in node and node.kind == "observatory")): node = null
	if node != null: item.walk_goal = {"node": node, "slot": slot}
	else: item.journey_wish = ""


## After a world or a history state was put back: figures that were walking set off again
## from where they stood, towards the same place.
func resume_all() -> void:
	_walkers.clear()
	_waiting.clear()
	_retry.clear()
	_fail_count.clear()
	_fail_fp.clear()
	_ready_to_walk.clear()
	gazing.forget_visits()
	gazing.resume_visits()
	for item in world._cargo:
		if item.walk_goal.is_empty(): continue
		var goal: Dictionary = item.walk_goal
		item.walk_goal = {}
		if not is_instance_valid(item) or item.get_parent() != world._cargo_layer or not is_instance_valid(goal.node): continue
		var spot := _spot_of(item, goal)
		var planned := _plan_route(item, spot, item.global_position, REACH_APPROACH, goal.node, {}) if not spot.is_empty() and world._walkways != null else {}
		if planned.is_empty():
			# The journey this walk belonged to is over.
			item.journey_wish = ""
			continue
		_set_off(item, planned.spot, planned.route)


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
		var planned := _plan_route(item, spot, item.global_position, REACH_START, goal.node, {})
		if planned.is_empty():
			_halt(item)
			continue
		_set_off(item, planned.spot, planned.route)


## A feature was moved, turned or removed under active walks (the child carried
## it, turned it by the handle or dropped it in the trash). Every active walker
## gets a fresh route from where it stands: the change may move its destination,
## may move the yard it is leaving, or may put a moved fence across its remaining
## way. When its place no longer exists it stops cleanly where it is. Walkers
## are few and this is a rare user action, so all of them are replanned.
func reroute_feature(feature) -> void:
	if _walkers.is_empty() or feature == null: return
	for item in _walkers.duplicate():
		if not is_instance_valid(item) or item.walk_goal.is_empty(): continue
		var goal: Dictionary = item.walk_goal
		item.walk_goal = {}
		_walkers.erase(item)
		var spot := _spot_of(item, goal)
		var planned := _plan_route(item, spot, item.global_position, REACH_APPROACH, goal.node, {}) if not spot.is_empty() else {}
		if planned.is_empty():
			_halt(item)
			continue
		_set_off(item, planned.spot, planned.route)


func _halt(item) -> void:
	if not is_instance_valid(item): return
	if item.get_parent() != world._cargo_layer:
		item.place(world._cargo_layer, world._cargo_layer.to_local(item.global_position), false)
	else:
		item.place(world._cargo_layer, item.position, false)
	item.walk_goal = {}
	# A cancelled walk ends the journey it was the last leg of.
	item.journey_wish = ""


## Whether `node` still belongs to the living world: valid, visible and still
## listed as a feature or a station. A deleted station or bus stop is hidden and
## unlisted, so no walk may still arrive at it.
func _feature_live(node) -> bool:
	if node == null or not is_instance_valid(node) or not node.visible: return false
	if node in world._features: return true
	if node is Station and node in world._stations: return true
	return world._station == node


## The place the goal names, if it still exists and is free.
func _spot_of(item, goal: Dictionary) -> Dictionary:
	var node = goal.node
	if not _feature_live(node): return {}
	if goal.slot in ["platform", "boarding"]:
		var place = world._helpers.free_spot(node)
		if place == null: return {}
		return {"feature": node.get_instance_id(), "slot": "platform", "point": node.to_global(place), "dest": node, "local": place, "free": true, "boarding": goal.slot == "boarding"}
	if goal.slot in TowerGazing.SPOTS: return gazing.spot(node, goal.slot, item)
	if goal.slot == TowerGazing.ENTER: return gazing.door(node, item)
	for spot in world.play_spots(item):
		if spot.feature == node.get_instance_id() and spot.slot == goal.slot and spot.free: return spot
	return {}


## Moves a figure that stands inside another one to the nearest free spot beside it.
## Stateless: a spot counts as taken when another figure stands there now or
## is already walking to it, compared in world coordinates (a figure on the
## tower of the same yard counts too, whatever its parent is). The spot must
## be one the figure can walk away from again (not inside a footprint, a
## station or the water), and the step itself is checked in full (fences,
## water, roads, rails, buildings). When every spot is taken the figure
## steps to the least crowded walkable one instead of waiting in a state;
## its next wish then carries it on. No pause or carried-figure guard here:
## a step begun while paused is held by `Cargo.sync_pause()` until play, and
## lifting this figure cancels its walk before any arrival fires. Returns
## whether the figure set off.
func step_aside(item) -> bool:
	if not is_instance_valid(item) or item.get_parent() == null: return false
	var parent = item.get_parent()
	var best := Vector2.INF
	var best_score := -1.0
	for ring in range(1, 6):
		for k in 8:
			var candidate: Vector2 = item.position + Vector2.from_angle(k * TAU / 8.0) * 22.0 * ring
			if _aside_spot_clear(item, parent, candidate, true):
				item.walk_to(candidate, 0.4)
				return true
			if _aside_spot_clear(item, parent, candidate, false):
				var score := _aside_min_distance(item, parent.to_global(candidate))
				if score > best_score:
					best = candidate
					best_score = score
	# The fallback must still clear the overlap detector's distance: stepping
	# onto somebody at 0 px would only trade one overlap for another.
	if best.is_finite() and best_score >= 10.0:
		item.walk_to(best, 0.4)
		return true
	return false


## Backward-compatible alias for step_aside (older callers and tests).
func _step_aside(item) -> bool:
	return step_aside(item)


## Whether a figure can walk straight from `from` to `to` (world coordinates) without
## stepping onto a road, a rail, into water, through a fence or a building other than
## `destination`.
func open_ground(from: Vector2, to: Vector2, item, destination = null) -> bool:
	return _approach_clear(from, to, item, destination, true)


## The nearest clear place beside a car standing at `from`, off the road, for a figure
## getting out of it, or INF. The first steps may cross the road the car stands on.
func spot_beside(item, from: Vector2, heading: float) -> Vector2:
	var layer: Node2D = world._cargo_layer
	for distance in [40.0, 56.0, 72.0, 90.0, 110.0]:
		for turn in [PI * 0.5, -PI * 0.5, PI * 0.7, -PI * 0.7, PI * 0.3, -PI * 0.3]:
			var at: Vector2 = from + Vector2.from_angle(heading + turn) * distance
			if world._roads.near_road(at, 4.0) : continue
			var edge := from
			while world._roads.near_road(edge): edge = edge.move_toward(at, 4.0)
			if _segment_wet(from, edge) or world._landscape.near_rail(from.lerp(edge, 0.5), world.Track.BED_HALF + from.distance_to(edge) * 0.5): continue
			if _aside_spot_clear(item, layer, layer.to_local(at), true, edge): return at
	return Vector2.INF


## Whether `candidate` (in the parent's frame) is usable for a step-aside of
## `item`: nobody stands or is heading there (world coordinates, both the
## current place and the walk target of every other figure), the spot is not
## inside a footprint, a station or the water, and the step itself stays
## clear under a full approach check. With `check_figures` false the figure
## proximity is skipped (the least crowded fallback). The step starts where the figure
## stands, or at `from` (world coordinates).
func _aside_spot_clear(item, parent, candidate: Vector2, check_figures := true, from = null) -> bool:
	var at: Vector2 = parent.to_global(candidate)
	if check_figures and _aside_min_distance(item, at) < 18.0: return false
	if world._streams != null and world._streams.near_water(at): return false
	if from == null: from = item.global_position
	var start_yard = _yard_at(from)
	var candidate_yard = _yard_at(at)
	for feature in world._features:
		if feature == parent or feature == start_yard or feature == candidate_yard or not is_instance_valid(feature): continue
		var bounds := Rect2()
		if feature.is_house(): bounds = feature.HouseArt.footprint(feature.kind)
		elif feature.kind in ["bus_stop", "bus_terminal", "warehouse", "parking", "fuel", "depot", "garden", "playground", "pier"]: bounds = feature.BOUNDS
		elif feature.kind == "observatory": bounds = feature.placement_footprint()
		elif feature.kind == "rocks": bounds = feature.placement_footprint()
		if bounds.has_area() and bounds.has_point(feature.to_local(at)): return false
	for station in world._all_stations():
		if station == parent: continue
		if station.bounds_rect().has_point(station.to_local(at)): return false
	var destination = parent if parent is Node2D and "kind" in parent else null
	return _approach_clear(from, at, item, destination, true)


## The distance from `at` (world coordinates) to the nearest other visible
## figure, counting both where it stands now and where it is walking to.
func _aside_min_distance(item, at: Vector2) -> float:
	var best := INF
	for other in world._cargo:
		if other == item or other.character_kind.is_empty() or not other.visible or not other.is_inside_tree(): continue
		best = minf(best, other.global_position.distance_to(at))
		best = minf(best, _aside_target_global(other).distance_to(at))
	return best


## Where `other` will stand when its current walk ends, in world coordinates.
func _aside_target_global(other) -> Vector2:
	var parent = other.get_parent()
	return parent.to_global(other.saved_position()) if parent != null else other.global_position
