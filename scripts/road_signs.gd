extends RefCounted
## Priority signs at road junctions (uzly se třemi a více rameny).
##
## A junction's signs are saved independently of network indices: the junction
## position, the outward directions of its two main arms and whether the other
## arms have STOP instead of "give way". After every network rebuild they are
## matched to the nearest junction again. Every arm that is not main is minor,
## so a junction cannot have only minor signs or a main road ending in it.
const MAX_SIGNS := 512
## How far a rebuilt junction may lie from its saved position.
const MATCH := 24.0
## How close (cosine) a rebuilt arm must point to its saved main direction.
const ARM_MATCH := 0.82
## Where a sign stands: along its arm from the junction centre, and beside the
## road centre line on the right of the approaching driver (beyond the shoulder).
const ALONG := 50.0
const SIDE := 40.0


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


## Pairs of arms a main road can take, the straightest first; the order of a
## second tap. Near-equal bends keep the order of the ports.
static func pairs(axes: PackedVector2Array) -> Array:
	var result: Array = []
	for i in axes.size():
		for j in range(i + 1, axes.size()):
			result.append([i, j, roundi(axes[i].dot(axes[j]) * 20.0)])
	result.sort_custom(func(a, b): return a[2] < b[2] or (a[2] == b[2] and (a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))))
	return result.map(func(pair): return [pair[0], pair[1]])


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


static func junctions(network) -> PackedVector2Array:
	var result := PackedVector2Array()
	for data in network.nodes:
		if data.ports.size() >= 3: result.append(data.position)
	return result


static func record(network, node: int, main: Array, stop: bool) -> Dictionary:
	var axes := arms(network, node)
	return {"at": network.nodes[node].position, "main": PackedVector2Array([axes[main[0]], axes[main[1]]]), "stop": stop}


## Matches saved signs to the junctions of the network.
## Returns {"nodes": {node: {"index", "main": [i, j], "keys": {lane: true}, "stop"}},
## "records": the signs that still fit, re-anchored to their junction}. Indices
## refer to "records". A sign whose junction or main arm is gone is left out.
##
## Every junction within MATCH is scored with its best pair of arms that both
## still point along the saved main road, and all signs are matched together,
## best fit first: a nearer new junction without such arms does not hide the
## old one, and when junctions merge the sign that fits better keeps its place.
static func resolve(network, records: Array) -> Dictionary:
	var nodes: Dictionary = {}
	var kept: Array = []
	if records.is_empty(): return {"nodes": nodes, "records": kept}
	# Junctions by MATCH-sized cell, so each sign looks only at its neighbours.
	var cells: Dictionary = {}
	for id in network.nodes.size():
		if network.nodes[id].ports.size() < 3: continue
		var cell := Vector2i((network.nodes[id].position / MATCH).floor())
		if not cells.has(cell): cells[cell] = []
		cells[cell].append(id)
	var arm_cache: Dictionary = {}
	var options: Array = []
	for r in records.size():
		var saved: Dictionary = records[r]
		var home := Vector2i((saved.at / MATCH).floor())
		for y in range(-1, 2):
			for x in range(-1, 2):
				for id in cells.get(home + Vector2i(x, y), []):
					var distance: float = network.nodes[id].position.distance_to(saved.at)
					if distance > MATCH: continue
					if not arm_cache.has(id): arm_cache[id] = arms(network, id)
					var pair := _best_pair(arm_cache[id], saved.main)
					if pair.is_empty(): continue
					# Arm fit (up to 2) outweighs a few units of distance.
					options.append({"record": r, "node": id, "main": pair.main, "score": pair.score - distance / MATCH * 0.5})
	options.sort_custom(func(a, b): return a.score > b.score or (a.score == b.score and (a.record < b.record or (a.record == b.record and a.node < b.node))))
	var chosen: Dictionary = {}
	for option in options:
		if chosen.has(option.record) or nodes.has(option.node): continue
		chosen[option.record] = option
		nodes[option.node] = true
	nodes.clear()
	for r in records.size():
		if not chosen.has(r): continue
		var option: Dictionary = chosen[r]
		var axes: PackedVector2Array = arm_cache[option.node]
		var ports: Array = network.nodes[option.node].ports
		var keys: Dictionary = {}
		for i in option.main: keys[lane_key(ports[i])] = true
		nodes[option.node] = {"index": kept.size(), "main": option.main, "keys": keys, "stop": bool(records[r].stop)}
		kept.append({"at": network.nodes[option.node].position, "main": PackedVector2Array([axes[option.main[0]], axes[option.main[1]]]), "stop": bool(records[r].stop)})
	return {"nodes": nodes, "records": kept}


## The pair of arms that best continues the saved main directions, both within
## ARM_MATCH, as {"main": [i, j] in the saved order, "score"}; {} when none fits.
static func _best_pair(axes: PackedVector2Array, main) -> Dictionary:
	var best: Dictionary = {}
	for i in axes.size():
		var first: float = axes[i].dot(main[0])
		if first < ARM_MATCH: continue
		for j in axes.size():
			if j == i: continue
			var second: float = axes[j].dot(main[1])
			if second < ARM_MATCH: continue
			if best.is_empty() or first + second > best.score: best = {"main": [i, j], "score": first + second}
	return best


## Where each sign of the resolved junctions stands: {"position", "facing" (out
## along its arm, towards the approaching driver), "kind": main/yield/stop, "junction"}
## and its anchor on the road, which control_posts.gd may move near bridges.
static func marks(network, nodes: Dictionary) -> Array:
	var result: Array = []
	var ids: Array = nodes.keys()
	ids.sort()
	for id in ids:
		var sign: Dictionary = nodes[id]
		var ports: Array = network.nodes[id].ports
		for i in ports.size():
			var port: Dictionary = ports[i]
			var edge: Dictionary = network.edges[port.edge]
			var along := minf(ALONG, edge.length * 0.45)
			var at: float = edge.start + along if port.direction > 0 else edge.end - along
			var frame: Transform2D = network.curves[edge.road].sample_baked_with_rotation(at)
			var outward: Vector2 = frame.x.normalized() * port.direction
			# The approaching driver heads against `outward`; its right side:
			var right := Vector2(outward.y, -outward.x)
			var kind := "main" if i in sign.main else ("stop" if sign.stop else "yield")
			result.append({"position": frame.origin + right * SIDE, "facing": outward, "kind": kind, "junction": network.nodes[id].position,
				"node": id, "arm": i, "edge": port.edge, "direction": port.direction, "road": edge.road, "offset": at, "along": along, "side": SIDE})
	return result
