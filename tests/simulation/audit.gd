extends RefCounted
## Structural and traversal contracts; no edit operations are performed here.
const Network := preload("res://scripts/road_network.gd")
const Walkways := preload("res://scripts/walkways.gd")
const Crossings := preload("res://scripts/walkway_crossings.gd")
const Snowman := preload("res://scripts/snowman.gd")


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
	var walkway: Array = _walkway_issues(world, compare_fresh)
	if walkway.any(func(issue): return issue.get("fatal", false)): return walkway
	issues.append_array(walkway)
	issues.append_array(_leftover_issues(world))
	issues.append_array(_snowman_issues(world))
	return issues


## Built snowmen and Sněhošlápek passengers keep their shape and season wherever the world is.
## A snowman stands only in winter; spring and autumn leave its puddle and summer only the hat and carrot.
static func _snowman_issues(world) -> Array:
	var issues: Array = []
	var winter: bool = world._season == "winter"
	for feature in world._features:
		if not is_instance_valid(feature) or feature.kind != "snowman": continue
		if not feature.position.is_finite() or not is_finite(feature.rotation):
			return [{"code": "snowman_geometry", "detail": "Snowman has a non-finite position or turn", "fatal": true}]
		if int(feature.variant) < 0 or int(feature.variant) >= Snowman.VARIANTS:
			issues.append({"code": "snowman_variant", "detail": "Snowman has an unknown look %s" % feature.variant})
		if feature.has_snowman() != winter:
			issues.append({"code": "snowman_season", "detail": "Snowman %s in %s" % ["stands" if feature.has_snowman() else "is melted", world._season]})
	for item in world._cargo:
		if not is_instance_valid(item) or item.get("character_kind") != "snowman": continue
		if not item.position.is_finite():
			return [{"code": "snowman_person_geometry", "detail": "Sněhošlápek has a non-finite position", "fatal": true}]
	return issues


## Footpaths, their derived crossings and their walk graph. Old saved worlds may overlap freely, so only finite
## geometry, references, index shape and the documented limits are contracts here. Nothing in the world is mutated.
static func _walkway_issues(world, compare_fresh: bool) -> Array:
	var walk = world._walkways
	if walk == null: return [{"code": "walkway_reference", "detail": "World has no footpath layer", "fatal": true}]
	var issues: Array = []
	var paths: Array = walk.paths
	if paths.size() > Walkways.MAX_PATHS:
		issues.append({"code": "walkway_limit", "detail": "%d footpaths exceed the limit of %d" % [paths.size(), Walkways.MAX_PATHS]})
	var total_points := 0
	var total_length := 0.0
	for path in paths:
		if not (path is PackedVector2Array or path is Array) or path.size() < 2:
			return [{"code": "walkway_geometry", "detail": "Footpath is not a polyline of at least two points", "fatal": true}]
		var points := PackedVector2Array()
		for point in path:
			if not point is Vector2 or not point.is_finite():
				return [{"code": "walkway_geometry", "detail": "Non-finite footpath point", "fatal": true}]
			points.append(point)
		total_points += points.size()
		total_length += Walkways.length(points)
		if points.size() > Walkways.MAX_POINTS:
			issues.append({"code": "walkway_limit", "detail": "A footpath has %d points; the limit is %d" % [points.size(), Walkways.MAX_POINTS]})
	if total_points > Walkways.MAX_TOTAL_POINTS:
		issues.append({"code": "walkway_limit", "detail": "%d footpath points exceed %d" % [total_points, Walkways.MAX_TOTAL_POINTS]})
	if total_length > Walkways.MAX_TOTAL_LENGTH:
		issues.append({"code": "walkway_limit", "detail": "Footpaths are %.0f units long; the limit is %.0f" % [total_length, Walkways.MAX_TOTAL_LENGTH]})
	var crossings: Dictionary = walk.crossings
	for key in ["roads", "rails", "bridges"]:
		if not crossings.has(key): return [{"code": "walkway_crossing", "detail": "Derived crossings miss the %s list" % key, "fatal": true}]
	for crossing in crossings.roads + crossings.rails:
		if not crossing.point is Vector2 or not crossing.point.is_finite():
			return [{"code": "walkway_crossing_geometry", "detail": "Footpath crossing has a non-finite point", "fatal": true}]
	var bridge_total := 0.0
	for bridge in crossings.bridges:
		for point in bridge.points:
			if not point is Vector2 or not point.is_finite():
				return [{"code": "walkway_crossing_geometry", "detail": "Footbridge sample is not finite", "fatal": true}]
		var reach: float = bridge.high - bridge.low
		bridge_total += reach
		if reach > Crossings.MAX_FOOTBRIDGE_LENGTH + 0.5:
			issues.append({"code": "walkway_limit", "detail": "A footbridge spans %.0f units; the limit is %.0f" % [reach, Crossings.MAX_FOOTBRIDGE_LENGTH]})
	if crossings.roads.size() > Crossings.MAX_ROAD_CROSSINGS or crossings.rails.size() > Crossings.MAX_RAIL_CROSSINGS or crossings.bridges.size() > Crossings.MAX_FOOTBRIDGES:
		issues.append({"code": "walkway_limit", "detail": "Crossings %s roads, %s rails, %s footbridges exceed their limits" % [crossings.roads.size(), crossings.rails.size(), crossings.bridges.size()]})
	if bridge_total > Crossings.MAX_FOOTBRIDGE_TOTAL_LENGTH + 0.5:
		issues.append({"code": "walkway_limit", "detail": "Footbridges total %.0f units; the limit is %.0f" % [bridge_total, Crossings.MAX_FOOTBRIDGE_TOTAL_LENGTH]})
	var nodes: PackedVector2Array = walk._nodes
	var links: Array = walk._links
	if links.size() != nodes.size():
		return [{"code": "walkway_graph", "detail": "Walk graph has %d link lists for %d nodes" % [links.size(), nodes.size()], "fatal": true}]
	if nodes.size() > Walkways.MAX_GRAPH_NODES:
		issues.append({"code": "walkway_limit", "detail": "Walk graph has %d nodes; the limit is %d" % [nodes.size(), Walkways.MAX_GRAPH_NODES]})
	for node in nodes:
		if not node.is_finite(): return [{"code": "walkway_graph_geometry", "detail": "Walk graph node is not finite", "fatal": true}]
	for a in links.size():
		for b in links[a]:
			if b < 0 or b >= nodes.size():
				return [{"code": "walkway_graph_reference", "detail": "Walk edge points outside the graph", "fatal": true}]
			if not a in links[b]:
				issues.append({"code": "walkway_graph_edge", "detail": "Walk edge is not reciprocal"})
	if walk._index_built:
		var segments: int = walk._segment_paths.size()
		if walk._segment_points.size() != segments * 2 or walk._segment_index.size() != segments or walk._segment_starts.size() != segments or walk._segment_spans.size() != segments or walk._segment_cells_list.size() != segments:
			issues.append({"code": "walkway_index", "detail": "Footpath segment index arrays disagree in size"})
		if walk._path_segments.size() != paths.size():
			issues.append({"code": "walkway_index", "detail": "Footpath index covers %d paths of %d" % [walk._path_segments.size(), paths.size()]})
	if compare_fresh:
		# A fresh graph and fresh crossings of the same paths, built on a detached node so the world stays untouched.
		var fresh = Walkways.new()
		fresh.world = world
		fresh.paths = paths.duplicate()
		fresh._build_index()
		fresh._build_graph()
		var rebuilt: Dictionary = Crossings.build(world, fresh.paths, Walkways.WIDTH)
		var same_graph: bool = fresh._nodes.size() == nodes.size() and fresh._links.size() == links.size()
		var same_crossings: bool = rebuilt.roads.size() == crossings.roads.size() and rebuilt.rails.size() == crossings.rails.size() and rebuilt.bridges.size() == crossings.bridges.size()
		if not same_graph or not same_crossings:
			issues.append({"code": "walkway_cache", "detail": "Footpath graph %s nodes / crossings %s roads, %s rails, %s footbridges; fresh: %s / %s, %s, %s" % [nodes.size(), crossings.roads.size(), crossings.rails.size(), crossings.bridges.size(), fresh._nodes.size(), rebuilt.roads.size(), rebuilt.rails.size(), rebuilt.bridges.size()]})
		fresh.free()
	return issues


## Previews and gesture state must be gone once a gesture ends or is cancelled.
static func _leftover_issues(world) -> Array:
	var leftovers: Array = []
	if world._active_index != -1 or world._drawing != null or world._road_drawing or not world._roads.preview.is_empty():
		leftovers.append({"code": "unfinished_input", "detail": "Gesture left active input or road preview behind"})
	if world._walking_draw or not world._walkways.preview.is_empty() or not world._walkways.preview_paths.is_empty():
		leftovers.append({"code": "unfinished_walkway", "detail": "Footpath gesture left its preview behind"})
	if world._feature_preview != null:
		leftovers.append({"code": "unfinished_feature", "detail": "Placement or carry left a feature preview behind"})
	if world._station_preview != null:
		leftovers.append({"code": "unfinished_station", "detail": "Station placement left its preview behind"})
	if world._lamp_stroke != null:
		leftovers.append({"code": "unfinished_lamp", "detail": "Lamp row left its stroke behind"})
	if not world._aid_entrance_walkway.is_empty():
		leftovers.append({"code": "unfinished_entrance", "detail": "Entrance footpath preview survived its gesture"})
	if world is Object and world.has_method("input_state_snapshot"):
		var snap: Dictionary = world.call("input_state_snapshot")
		var vm: Dictionary = snap.get("view_mode", {})
		var stuck: bool = snap.get("active_index", -1) != -1 or not (snap.get("touches", {}) as Dictionary).is_empty() or bool(snap.get("touch_panning", false)) or int(snap.get("mouse_pan_buttons", 0)) != 0 or not (snap.get("resume_pointers", []) as Array).is_empty()
		if not vm.is_empty():
			stuck = stuck or not (vm.get("touches", {}) as Dictionary).is_empty() or int(vm.get("drag_mouse", 0)) != 0 or int(vm.get("cab_pointer", -2)) != -2 or int(vm.get("hud_pointer", -2)) != -2
		if stuck:
			leftovers.append({"code": "stuck_input", "detail": "Input snapshot shows a stuck pointer: %s" % str(snap)})
	return leftovers
