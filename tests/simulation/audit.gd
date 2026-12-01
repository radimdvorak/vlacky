extends RefCounted
## Structural and traversal contracts; no edit operations are performed here.
const Network := preload("res://scripts/road_network.gd")


static func inspect(world, compare_fresh := false) -> Array:
	var issues: Array = []
	for track in world._tracks:
		if not is_instance_valid(track) or track.curve == null:
			return [{"code": "rail_reference", "detail": "Committed track has no live curve", "fatal": true}]
		for point in track.curve.get_baked_points():
			if not point.is_finite(): return [{"code": "rail_geometry", "detail": "Non-finite rail point", "fatal": true}]
		if track.length() <= 0: issues.append({"code": "rail_length", "detail": "Committed rail has no length"})
		if track.closed and track.curve.sample_baked(0).distance_to(track.curve.sample_baked(track.length())) > 0.1:
			issues.append({"code": "rail_seam", "detail": "Closed rail has an open seam"})
	for junction in world._switches:
		if not junction.active: continue
		for port in junction.ports:
			if not is_instance_valid(port.track) or port.track not in world._tracks:
				return [{"code": "switch_reference", "detail": "Active switch points outside the world", "fatal": true}]
			if port.offset < -0.1 or port.offset > port.track.length() + 0.1 or port.direction not in [-1.0, 1.0]:
				return [{"code": "switch_port", "detail": "Invalid switch offset or direction", "fatal": true}]
			if port.track.curve.sample_baked(port.offset).distance_to(junction.position) > 5:
				issues.append({"code": "switch_gap", "detail": "Switch is detached from its rail"})
			var start: float = clampf(port.offset + port.direction, 0, port.track.length())
			var walked: Dictionary = world._network.walk(port.track, start, -port.direction * 2, {}, true)
			if not walked.position.is_finite() or walked.track not in world._tracks:
				issues.append({"code": "rail_traversal", "detail": "Walking through switch leaves the live network"})
	var network = world._roads.network
	for path in world._roads.paths:
		for point in path:
			if not point.is_finite(): return [{"code": "road_geometry", "detail": "Non-finite road point", "fatal": true}]
	for i in network.edges.size():
		var edge: Dictionary = network.edges[i]
		if edge.road < 0 or edge.road >= network.curves.size() or edge.from < 0 or edge.from >= network.nodes.size() or edge.to < 0 or edge.to >= network.nodes.size():
			return [{"code": "road_reference", "detail": "Road edge points outside the graph", "fatal": true}]
		if edge.length <= 0 or absf(edge.end - edge.start - edge.length) > 0.01:
			issues.append({"code": "road_length", "detail": "Invalid road edge interval"})
		for direction in [1, -1]:
			var node: Dictionary = network.nodes[edge.from if direction > 0 else edge.to]
			if node.ports.filter(func(port): return port.edge == i and port.direction == direction).size() != 1:
				issues.append({"code": "road_port", "detail": "Edge does not have exactly one reciprocal lane port"})
			var at: Dictionary = network.sample_lane(i, direction, edge.length * 0.5)
			if not at.position.is_finite() or not at.direction.is_finite():
				issues.append({"code": "road_traversal", "detail": "Lane traversal returns non-finite pose"})
		for end in [false, true]:
			var point: Vector2 = network.curves[edge.road].sample_baked(edge.end if end else edge.start)
			if point.distance_to(network.nodes[edge.to if end else edge.from].position) > 1.1:
				issues.append({"code": "road_gap", "detail": "Road edge is detached from its junction"})
	for node in network.nodes:
		for port in node.ports:
			if port.edge < 0 or port.edge >= network.edges.size() or port.direction not in [-1, 1]:
				return [{"code": "road_port_reference", "detail": "Node has an invalid outgoing port", "fatal": true}]
	if compare_fresh:
		var fresh := Network.new()
		fresh.rebuild(world._roads.paths)
		var same: bool = network.nodes.size() == fresh.nodes.size() and network.edges.size() == fresh.edges.size()
		for edge in network.edges:
			same = same and fresh.edges.any(func(other): return edge.road == other.road and absf(edge.start - other.start) < 1.01 and absf(edge.end - other.end) < 1.01)
		if not same: issues.append({"code": "road_cache", "detail": "Edited graph: %s nodes / %s edges; fresh: %s nodes / %s edges" % [network.nodes.size(), network.edges.size(), fresh.nodes.size(), fresh.edges.size()]})
	if world._active_index != -1 or world._drawing != null or world._road_drawing or not world._roads.preview.is_empty():
		issues.append({"code": "unfinished_input", "detail": "Gesture left active input or road preview behind"})
	return issues
