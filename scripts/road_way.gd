extends RefCounted
## The shortest ways over the road network to one place on it. A single search gives the
## distance from every node; the way from anywhere is then read from that table, so a car
## that leaves the way needs no new search. Only a new place or a changed network does.

## `ahead` looks from here on along the road, and no farther than this past a junction.
const LOOK_FROM := 30.0
const PAST_JUNCTION := 90.0
## What turning round costs, as a distance.
const TURN_BACK_COST := 300.0

var network
## The network the table was made for.
var serial := -1
## Searches so far (the checks read it).
var searches := 0

var _edge := -1
var _offset := 0.0
var _distances := PackedFloat32Array()
var _road_edges: Array[PackedInt32Array] = []
var _edges_serial := -1


func search(over, road: int, offset: float) -> void:
	network = over
	serial = network.serial
	searches += 1
	_edge = _edge_at(road, offset)
	_offset = offset
	_distances.resize(network.nodes.size())
	_distances.fill(INF)
	if _edge < 0: return
	var edge: Dictionary = network.edges[_edge]
	# Entries are (-distance, node), sorted, so the nearest one is taken from the end.
	var open: Array[Vector2] = []
	for start in [[edge.from, offset - edge.start], [edge.to, edge.end - offset]]:
		_distances[start[0]] = minf(_distances[start[0]], start[1])
		open.append(Vector2(-start[1], start[0]))
	open.sort()
	while not open.is_empty():
		var next: Vector2 = open.pop_back()
		var node := int(next.y)
		if -next.x > _distances[node] + 0.01: continue
		for port in network.nodes[node].ports:
			var along: Dictionary = network.edges[port.edge]
			var other: int = along.to if port.direction > 0 else along.from
			var distance: float = _distances[node] + along.length
			if distance >= _distances[other]: continue
			_distances[other] = distance
			var entry := Vector2(-distance, other)
			open.insert(open.bsearch(entry), entry)


## How far it is along the roads from `offset` of `road`, or INF.
func distance_at(road: int, offset: float) -> float:
	var id := _edge_at(road, offset)
	return INF if id < 0 else minf(_onwards(id, 1, offset), _onwards(id, -1, offset))


## The direction the way takes ahead of a car on `road` that faces `heading`, or ZERO
## without one. It turns well before a junction, because it looks a little past it.
func ahead(road: int, offset: float, heading: Vector2, reach: float) -> Vector2:
	var id := _edge_at(road, offset)
	if id < 0: return Vector2.ZERO
	var curve: Curve2D = network.curves[road]
	var forwards := curve.sample_baked_with_rotation(offset).x.dot(heading) >= 0.0
	var there := _onwards(id, 1, offset) + (0.0 if forwards else TURN_BACK_COST)
	var back := _onwards(id, -1, offset) + (TURN_BACK_COST if forwards else 0.0)
	if minf(there, back) == INF: return Vector2.ZERO
	var way := 1 if there <= back else -1
	var from := curve.sample_baked(offset)
	var looked := false
	var travelled := 0.0
	while true:
		var edge: Dictionary = network.edges[id]
		curve = network.curves[edge.road]
		var arrives := id == _edge and (_offset - offset) * way >= 0.0
		var span := absf((_offset if arrives else edge.end if way > 0 else edge.start) - offset)
		if not looked and travelled + span >= LOOK_FROM:
			looked = true
			from = curve.sample_baked(offset + way * (LOOK_FROM - travelled))
		if arrives or travelled + span >= reach: return curve.sample_baked(offset + way * minf(span, reach - travelled)) - from
		travelled += span
		var node: int = edge.to if way > 0 else edge.from
		if network.nodes[node].ports.size() > 2: reach = minf(reach, travelled + PAST_JUNCTION)
		var best := INF
		var next := {}
		for port in network.outgoing(node, id):
			var exit: Dictionary = network.edges[port.edge]
			var cost := _onwards(port.edge, port.direction, exit.start if port.direction > 0 else exit.end)
			if cost >= best: continue
			best = cost
			next = port
		if next.is_empty(): return network.nodes[node].position - from
		id = next.edge
		way = next.direction
		offset = network.edges[id].start if way > 0 else network.edges[id].end
	return Vector2.ZERO


## How far it is when leaving `offset` of an edge in `direction`.
func _onwards(id: int, direction: int, offset: float) -> float:
	if id == _edge and (_offset - offset) * direction >= 0.0: return absf(_offset - offset)
	var edge: Dictionary = network.edges[id]
	return edge.end - offset + _distances[edge.to] if direction > 0 else offset - edge.start + _distances[edge.from]


## The edge of `road` at `offset`, or -1. The edges of a road follow one another.
func _edge_at(road: int, offset: float) -> int:
	if _edges_serial != network.serial:
		_edges_serial = network.serial
		_road_edges.clear()
		for i in network.curves.size(): _road_edges.append(PackedInt32Array())
		for id in network.edges.size(): _road_edges[network.edges[id].road].append(id)
	if road < 0 or road >= _road_edges.size(): return -1
	for id in _road_edges[road]:
		if offset <= network.edges[id].end + 0.01: return id
	return -1
