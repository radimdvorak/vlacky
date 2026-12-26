extends RefCounted
## Automatic traffic lights at road junctions (see work/traffic-lights.md).
##
## A junction's signals are saved independently of network indices: the
## junction position only. After every network rebuild they are matched to
## the nearest valid junction again, phase groups are recomputed from the
## arm geometry and the signal posts are placed along every arm. The live
## aspect state is driven by RoadTraffic; this module is pure geometry.
const MAX_TRAFFIC_LIGHTS := 128
## How far a rebuilt junction may lie from its saved position.
const MATCH := 24.0
## Where a signal post stands: along its arm from the junction centre, and
## beside the road centre line on the right of the approaching driver.
const ALONG := 32.0
const SIDE := 34.0
## A post closer than this to another arm's centre line slides out along its
## own arm, so it never stands on the neighbouring road.
const CLEAR_ROAD := 34.0
const MAX_SLIDE := 120.0
## Vehicle aspects shown to drivers.
const ASPECT_RED := 0
const ASPECT_RED_YELLOW := 1
const ASPECT_GREEN := 2
const ASPECT_YELLOW := 3
## Signal controller states of one junction.
const STATE_GREEN := 0
const STATE_YELLOW := 1
const STATE_ALL_RED := 2
const STATE_RED_YELLOW := 3
## Stage A timings in seconds, tuned to the road speeds.
const MIN_GREEN := 2.5
const MAX_GREEN := 4.5
const GAP_SWITCH := 0.4
const YELLOW_TIME := 1.0
const ALL_RED_MIN := 0.4
const RED_YELLOW_TIME := 0.7
## Stage D: an existing zebra within this distance along an arm of a
## signalized junction (zebras sit at least 74 px from junctions) gets
## pedestrian signals; the posts stand this far beside the road edge, and
## this is the roadway boundary between "already on the crossing" and
## "waiting at the curb".
const PED_SIGNAL_REACH := 150.0
const PED_SIDE := 33.0
const PED_ROAD_HALF := 28.0
## How long a pedestrian wait call keeps its demand alive; a waiting figure
## refreshes it every 0.15 s.
const PED_DEMAND_HOLD := 0.6
## All-red waits at most this long for a pedestrian to finish a zebra, so a
## halted figure can never lock the junction forever.
const ALL_RED_MAX_PED := 4.0
## All-red waits at most this long for a vehicle to clear the junction, so a
## stopped or stalled vehicle mid-turn can never freeze the controller.
## The stopped vehicle itself still blocks every path physically.
const ALL_RED_MAX := 5.0
## A vehicle this close to the stop line at this speed during the first half
## of yellow may still commit to entering the junction.
const YELLOW_COMMIT_DIST := 16.0
const YELLOW_COMMIT_SPEED := 35.0


## Outward directions of a junction's roads, indexed like its ports; measured
## like the junction test in the network and the arms in road traffic.
static func arms(network, node: int) -> PackedVector2Array:
	var axes := PackedVector2Array()
	var data: Dictionary = network.nodes[node]
	for port in data.ports:
		var edge: Dictionary = network.edges[port.edge]
		var at: float = edge.start if port.direction > 0 else edge.end
		var look: float = minf(48.0, edge.length * 0.5) * port.direction
		axes.append((network.curves[edge.road].sample_baked(at + look) - data.position).normalized())
	return axes


## Incoming lane of a port, the same key road traffic uses for its lanes.
static func lane_key(port: Dictionary) -> int:
	return port.edge * 2 + (1 if port.direction < 0 else 0)


## Whether a junction can carry traffic lights, and why not when it cannot:
## "" when valid, else "not_junction", "too_many_arms" or "degenerate".
static func validate_junction(network, node: int) -> Dictionary:
	if node < 0 or node >= network.nodes.size(): return {"valid": false, "reason": "not_junction"}
	var ports: Array = network.nodes[node].ports
	if ports.size() < 3: return {"valid": false, "reason": "not_junction"}
	if ports.size() > 4: return {"valid": false, "reason": "too_many_arms"}
	var axes := arms(network, node)
	var has_open_pair := false
	for i in axes.size():
		for j in range(i + 1, axes.size()):
			var dot: float = axes[i].dot(axes[j])
			if dot >= 0.94: return {"valid": false, "reason": "degenerate"}
			if absf(dot) < 0.866: has_open_pair = true
	if not has_open_pair: return {"valid": false, "reason": "degenerate"}
	# Every arm must place its signal post clear of the neighbouring roads
	# within the slide limit (see _post_at); an acute fork whose post can
	# only stand on the next road makes the junction degenerate.
	for i in ports.size():
		if not _post_at(network, node, i).clear: return {"valid": false, "reason": "degenerate"}
	return {"valid": true, "reason": ""}


## The junction nearest to `point` within `radius`, or -1.
static func junction_at(network, point: Vector2, radius: float) -> int:
	var best := -1
	var nearest := radius
	for id in network.nodes.size():
		var data: Dictionary = network.nodes[id]
		if data.ports.size() < 3: continue
		var distance: float = data.position.distance_to(point)
		if distance <= nearest:
			nearest = distance
			best = id
	return best


## Positions of every junction that can carry traffic lights.
static func supported_junctions(network) -> PackedVector2Array:
	var result := PackedVector2Array()
	for id in network.nodes.size():
		if validate_junction(network, id).valid: result.append(network.nodes[id].position)
	return result


## Deterministic, orientation-independent phase groups of a junction's arms.
## Four arms: opposite pairs in cyclic order, kept together when reasonably
## opposite, straightest pair first. Three arms: the straightest pair runs
## together when it is straight enough, else every arm alone.
static func phase_groups(axes: PackedVector2Array) -> Array:
	if axes.size() == 4:
		var order: Array = [0, 1, 2, 3]
		order.sort_custom(func(a, b): return axes[a].angle() < axes[b].angle())
		var decorated: Array = []
		for pair in [[order[0], order[2]], [order[1], order[3]]]:
			var a: int = pair[0]
			var b: int = pair[1]
			if axes[a].dot(axes[b]) <= -0.15:
				var group: Array = [a, b]
				group.sort()
				decorated.append({"group": group, "pair": true, "dot": axes[a].dot(axes[b]), "angle": minf(axes[a].angle(), axes[b].angle())})
			else:
				for arm in pair:
					decorated.append({"group": [arm], "pair": false, "dot": 0.0, "angle": axes[arm].angle()})
		decorated.sort_custom(func(x, y): return x.angle < y.angle)
		var pairs: Array = []
		var singles: Array = []
		for entry in decorated:
			(pairs if entry.pair else singles).append(entry)
		if not pairs.is_empty():
			var best := 0
			for i in pairs.size():
				if pairs[i].dot < pairs[best].dot: best = i
			var straightest: Dictionary = pairs[best]
			pairs.remove_at(best)
			pairs.insert(0, straightest)
		return (pairs + singles).map(func(entry): return entry.group)
	if axes.size() == 3:
		var best := [0, 1]
		var best_dot := axes[0].dot(axes[1])
		for pair in [[0, 2], [1, 2]]:
			var dot: float = axes[pair[0]].dot(axes[pair[1]])
			if dot < best_dot:
				best_dot = dot
				best = pair
		if best_dot <= -0.35:
			var stem := [0, 1, 2]
			stem.erase(best[0])
			stem.erase(best[1])
			return [[best[0], best[1]], [stem[0]]]
		var order3: Array = [0, 1, 2]
		order3.sort_custom(func(a, b): return axes[a].angle() < axes[b].angle())
		return order3.map(func(arm): return [arm])
	var singles: Array = []
	for i in axes.size(): singles.append(i)
	singles.sort_custom(func(a, b): return axes[a].angle() < axes[b].angle())
	return singles.map(func(arm): return [arm])


## The saved record of a junction's signals: its position only.
static func record(network, node: int) -> Dictionary:
	return {"at": network.nodes[node].position}


## Matches saved signals to the valid junctions of the network, nearest
## first, one signal per junction. Returns {"nodes": {node: {"index",
## "position", "groups", "arm_group", "keys", "lane_to_arm",
## "lane_to_group"}}, "records": the signals that still fit, re-anchored}.
## `index` refers to "records". Signals whose junction is gone or no longer
## valid are left out.
static func resolve(network, records: Array) -> Dictionary:
	var nodes: Dictionary = {}
	var kept: Array = []
	if records.is_empty(): return {"nodes": nodes, "records": kept}
	var valid_ids: Array = []
	for id in network.nodes.size():
		if validate_junction(network, id).valid: valid_ids.append(id)
	var options: Array = []
	for r in records.size():
		var saved: Dictionary = records[r]
		if not saved.has("at"): continue
		var at: Vector2 = saved.at
		for id in valid_ids:
			var distance: float = network.nodes[id].position.distance_to(at)
			if distance <= MATCH: options.append({"record": r, "node": id, "distance": distance})
	options.sort_custom(func(a, b): return a.distance < b.distance or (a.distance == b.distance and (a.record < b.record or (a.record == b.record and a.node < b.node))))
	var chosen: Dictionary = {}
	var taken: Dictionary = {}
	for option in options:
		if chosen.has(option.record) or taken.has(option.node): continue
		chosen[option.record] = option.node
		taken[option.node] = true
	for r in records.size():
		if not chosen.has(r): continue
		var id: int = chosen[r]
		var info := _junction_info(network, id)
		info["index"] = kept.size()
		nodes[id] = info
		kept.append({"at": network.nodes[id].position})
	return {"nodes": nodes, "records": kept}


## The resolved layout of one signalized junction.
static func _junction_info(network, node: int) -> Dictionary:
	var ports: Array = network.nodes[node].ports
	var axes := arms(network, node)
	var groups := phase_groups(axes)
	var arm_group := PackedInt32Array()
	arm_group.resize(ports.size())
	for g in groups.size():
		for arm in groups[g]: arm_group[arm] = g
	var keys := PackedInt32Array()
	var lane_to_arm: Dictionary = {}
	var lane_to_group: Dictionary = {}
	for i in ports.size():
		var key := lane_key(ports[i])
		keys.append(key)
		lane_to_arm[key] = i
		lane_to_group[key] = arm_group[i]
	return {"position": network.nodes[node].position, "axes": axes, "groups": groups, "arm_group": arm_group, "keys": keys, "lane_to_arm": lane_to_arm, "lane_to_group": lane_to_group}


## Links each existing zebra crossing to at most one signalized junction:
## the nearest port arm whose edge carries the crossing within
## minf(PED_SIGNAL_REACH, edge.length * 0.48) of the junction, tie-broken
## by node then arm. Never creates a crossing. Returns {"by_crossing":
## {crossing_index: {"node", "arm", "group", "crossing", "crossing_index",
## "edge", "dist_from_node"}}, "by_node": {node: [link, ...]}}; a link's
## "crossing" is the zebra dictionary itself and "edge" its edge id.
static func attach_pedestrian_crossings(network, signal_nodes: Dictionary, road_crossings: Array) -> Dictionary:
	var by_crossing: Dictionary = {}
	var by_node: Dictionary = {}
	if network == null or signal_nodes.is_empty() or road_crossings.is_empty(): return {"by_crossing": by_crossing, "by_node": by_node}
	var node_ids: Array = signal_nodes.keys()
	node_ids.sort()
	for crossing_index in road_crossings.size():
		var crossing: Dictionary = road_crossings[crossing_index]
		if not crossing.has("road") or not crossing.has("offset"): continue
		var candidates: Array = []
		for node in node_ids:
			var info: Dictionary = signal_nodes[node]
			var ports: Array = network.nodes[node].ports
			for arm in ports.size():
				var port: Dictionary = ports[arm]
				var edge: Dictionary = network.edges[port.edge]
				if int(edge.road) != int(crossing.road): continue
				var offset := float(crossing.offset)
				if offset < float(edge.start) - 0.01 or offset > float(edge.end) + 0.01: continue
				var dist := offset - float(edge.start) if int(port.direction) > 0 else float(edge.end) - offset
				if dist < 0.0 or dist > minf(PED_SIGNAL_REACH, float(edge.length) * 0.48): continue
				var group := -1
				var arm_group = info.get("arm_group")
				if arm_group != null and arm < arm_group.size(): group = int(arm_group[arm])
				candidates.append({"node": int(node), "arm": arm, "group": group, "crossing": crossing, "crossing_index": crossing_index, "edge": int(port.edge), "dist_from_node": dist})
		if candidates.is_empty(): continue
		candidates.sort_custom(func(a, b): return a.dist_from_node < b.dist_from_node or (a.dist_from_node == b.dist_from_node and (a.node < b.node or (a.node == b.node and a.arm < b.arm))))
		var link: Dictionary = candidates[0]
		by_crossing[crossing_index] = link
		if not by_node.has(link.node): by_node[link.node] = []
		by_node[link.node].append(link)
	for node in by_node.keys():
		by_node[node].sort_custom(func(a, b): return a.arm < b.arm or (a.arm == b.arm and a.crossing_index < b.crossing_index))
	return {"by_crossing": by_crossing, "by_node": by_node}


## Where each signal post stands: {"id", "node", "arm", "group", "kind":
## "vehicle", "position", "facing" (out along its arm, towards the
## approaching driver), "junction"}. A post that would stand on the
## neighbouring road slides out along its own arm, in small steps. Linked
## pedestrian crossings (see attach_pedestrian_crossings) follow the
## vehicle marks: two "pedestrian" posts per crossing, one on each curb,
## shifted to the zebra's side edge so none stands in the footpath, each
## facing across the road at the pedestrians waiting for it.
static func marks(network, signal_nodes: Dictionary, ped_links: Dictionary = {}) -> Array:
	var result: Array = []
	var ids: Array = signal_nodes.keys()
	ids.sort()
	for id in ids:
		var info: Dictionary = signal_nodes[id]
		var ports: Array = network.nodes[id].ports
		for i in ports.size():
			var placed := _post_at(network, id, i)
			var frame: Transform2D = placed.frame
			var outward: Vector2 = frame.x.normalized() * ports[i].direction
			var edge: Dictionary = network.edges[ports[i].edge]
			var at: float = edge.start + placed.along if ports[i].direction > 0 else edge.end - placed.along
			result.append({"id": result.size(), "node": id, "arm": i, "group": info.arm_group[i], "kind": "vehicle", "position": placed.position, "facing": outward, "junction": network.nodes[id].position,
				"edge": ports[i].edge, "direction": ports[i].direction, "road": edge.road, "offset": at, "along": placed.along, "side": SIDE})
	var by_crossing: Dictionary = ped_links.get("by_crossing", {}) if not ped_links.is_empty() else {}
	if not by_crossing.is_empty():
		var ordered: Array = []
		for crossing_index in by_crossing.keys():
			var link: Dictionary = by_crossing[crossing_index]
			ordered.append({"crossing_index": int(crossing_index), "node": int(link.get("node", -1)), "arm": int(link.get("arm", -1)), "link": link})
		ordered.sort_custom(func(a, b): return a.node < b.node or (a.node == b.node and (a.arm < b.arm or (a.arm == b.arm and a.crossing_index < b.crossing_index))))
		for entry in ordered:
			var link: Dictionary = entry.link
			var crossing = link.get("crossing")
			if not (crossing is Dictionary) or not crossing.has("point"): continue
			var axis: Vector2 = crossing.get("axis", Vector2.RIGHT)
			if axis.length_squared() < 0.000001: continue
			axis = axis.normalized()
			var across := axis.orthogonal()
			var sign_offset := float(crossing.get("stop_half", crossing.get("half", 10.0))) + 4.0
			# Each post stands beside its own road point, which may be higher or
			# lower than the zebra's.
			var road := int(crossing.get("road", -1))
			var offset := float(crossing.get("offset", 0.0)) + sign_offset
			var beside: Vector2 = crossing.point + axis * sign_offset
			# The road frame at the final offset, so the post, its height and
			# its facing agree on a bend, across a loop seam and at an open end.
			if road >= 0 and road < network.curves.size():
				var curve: Curve2D = network.curves[road]
				var length := curve.get_baked_length()
				var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
				offset = fposmod(offset, length) if closed else clampf(offset, 0.0, length)
				var frame := curve.sample_baked_with_rotation(offset)
				beside = frame.origin
				across = frame.x.normalized().orthogonal()
			for side_sign in [1.0, -1.0]:
				var pos: Vector2 = beside + across * PED_SIDE * side_sign
				result.append({"id": result.size(), "node": entry.node, "arm": entry.arm, "group": int(link.get("group", -1)), "crossing_index": entry.crossing_index, "kind": "pedestrian", "position": pos, "facing": -across * side_sign, "junction": network.nodes[entry.node].position,
					"road": road, "offset": offset, "side": PED_SIDE})
	return result


## Where the signal post of arm `i` stands: at ALONG from the junction, slid
## out along its own arm (bounded by MAX_SLIDE and half the edge) until clear
## of every neighbouring road. Returns {"position", "frame", "along",
## "limit", "clear"}; "clear" is false when no spot within the limit is clear.
static func _post_at(network, node: int, i: int) -> Dictionary:
	var port: Dictionary = network.nodes[node].ports[i]
	var edge: Dictionary = network.edges[port.edge]
	var limit := minf(MAX_SLIDE, edge.length * 0.48)
	var along := minf(ALONG, limit)
	var frame := _post_frame(network, port, along)
	var position := _post_position(frame, port.direction)
	while along < limit and _near_other_arm(network, node, i, position):
		along = minf(limit, along + 4.0)
		frame = _post_frame(network, port, along)
		position = _post_position(frame, port.direction)
	return {"position": position, "frame": frame, "along": along, "limit": limit, "clear": not _near_other_arm(network, node, i, position)}


## The road frame `along` px from the junction along one of its arms.
static func _post_frame(network, port: Dictionary, along: float) -> Transform2D:
	var edge: Dictionary = network.edges[port.edge]
	var at: float = edge.start + along if port.direction > 0 else edge.end - along
	return network.curves[edge.road].sample_baked_with_rotation(at)


## A post position for a road frame: on the right of the approaching driver.
static func _post_position(frame: Transform2D, direction: int) -> Vector2:
	var outward: Vector2 = frame.x.normalized() * direction
	var right := Vector2(outward.y, -outward.x)
	return frame.origin + right * SIDE


## Whether `point` comes within CLEAR_ROAD of the centre line of any arm of
## the junction but its own.
static func _near_other_arm(network, node: int, own: int, point: Vector2) -> bool:
	var ports: Array = network.nodes[node].ports
	for j in ports.size():
		if j == own: continue
		var port: Dictionary = ports[j]
		var edge: Dictionary = network.edges[port.edge]
		var curve: Curve2D = network.curves[edge.road]
		var reach := minf(128.0, edge.length * 0.5)
		var s := 0.0
		while s <= reach:
			var at: float = edge.start + s if port.direction > 0 else edge.end - s
			if curve.sample_baked(at).distance_to(point) < CLEAR_ROAD: return true
			s += 4.0
	return false
