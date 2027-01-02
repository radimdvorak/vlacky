extends Node2D
## Editable road ribbons. Graph, water spans and railway crossings are derived.
const Network := preload("res://scripts/road_network.gd")
const Geometry := preload("res://scripts/road_geometry.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const Art := preload("res://scripts/road_art.gd")
const ForestRoad := preload("res://scripts/forest_road.gd")
const Track := preload("res://scripts/track.gd")
const Feature := preload("res://scripts/rail_feature.gd")
const Streams := preload("res://scripts/streams.gd")
const ConnectionHint := preload("res://scripts/connection_hint.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const Signs := preload("res://scripts/road_signs.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
const SignArt := preload("res://scripts/road_sign_art.gd")
const TrafficLightArt := preload("res://scripts/traffic_light_art.gd")
const ControlPosts := preload("res://scripts/control_posts.gd")
const MAX_PATHS := 256
const MAX_POINTS := 4096
const MAX_TOTAL_POINTS := 32768
const MAX_LENGTH := 262144.0
const MIN_LENGTH := 40.0
const BLEND := 80.0
const CORRIDOR := 60.0
## Shortest stretch of an existing road that a stroke rides and reports for footpaths; shorter ones are a tap or a crossing.
const RIDE_MIN := 8.0
const JOIN := 64.0
## Nearest a new junction may lie to a bus terminal's mouth.
const TERMINAL_CLEAR := 85.0
## Stroke shaping: sample spacing, smoothing passes, the most the smoothed road may stray from the stroke, and when a stroke counts as straight.
const SHAPE_SPACING := 14.0
const SHAPE_PASSES := 12
const SHAPE_STRAY := 36.0
const STRAIGHT_TOLERANCE := 16.0
const STRAIGHT_MIN_LENGTH := 60.0
var _canvas  # BatchCanvas while _draw() records.
var world
var model := preload("res://scripts/world_state.gd").new()
var paths: Array:
	get: return model.road_paths
	set(value): model.road_paths = value
var forest: Array:
	get: return model.road_forest
	set(value):
		model.road_forest = value
		_forest_index = null
var _forest_index
var _forest_key: Array = []
var preview: Array = []
var preview_valid := true
var network := Network.new()
var _drawn_paths: Array = []
var _preview_bridge_cache: Dictionary = {}
## Drawing data of the committed roads (see RoadArt.Cache), built on the next drawing
## and dropped whenever the committed paths change; `_network_paths` are those paths.
var _art_cache = null
var _network_paths: Array = []
## Point count and length of the committed roads, kept for the limits in can_add and can_plan.
var _extent_paths: Array = []
var _extent_points := 0
var _extent_length := 0.0
var bridges: Array:
	get: return model.road_bridges
	set(value): model.road_bridges = value
## Where a road crosses a track (derived, never saved): {"roads": [{"road", "offset"}],
## "track", "track_offset", "position", "feature"}. The `feature` is the level
## crossing node: a hand-placed one or one kept in `world_state.road_crossings`.
var rail_crossings: Array = []
## Old name of `rail_crossings`, kept for tests and tools; the same array, not a copy.
var crossings: Array:
	get: return rail_crossings
	set(value): rail_crossings = value
var stream_ramp_conflicts: Array[Vector2] = []
var _crossing_nodes: Array[Node2D]:
	get: return model.road_crossings
	set(value): model.road_crossings = value
var _rail_signature: Array = []
var _rail_segments: Array = []
var _rail_buckets: Dictionary = {}
var _contact_signature: Array = []
var _contact_paths: Array = []
var _contact_rails: Array = []
var _contacts: Array = []
## Committed dead ends: position, road, at_start and outward direction.
var free_ends: Array = []
var ends_shown := false
var targeted_ends: Array = []
var join_marks: Array = []
## What stops the stroke being drawn: world-space polygons of buildings and objects, and single spots on rails or tunnels.
var blockers: Array = []
var blocker_spots: Array[Vector2] = []
var _blocker_token := 0
var _canonical_paths: Array = []
## Saved junction signs (see road_signs.gd) and their junctions in the current
## network: node -> {"index", "main", "keys", "stop"}. Rebuilt with the network.
var signs: Array:
	get: return model.road_signs
	set(value): model.road_signs = value
var sign_nodes: Dictionary = {}
## Junctions that can take a sign are lit while the sign tool is chosen.
var signs_shown := false
## The sign eraser places nothing, so every junction keeps its spot with it.
var sign_erasing := false
## Unsigned junctions on a bridge with no room for signs: no spot is drawn there.
var _sign_full: Dictionary = {}
## Why the last sign tap was refused: "" or "no_room".
var sign_rejection := ""
## Above zero while a network or bridge rebuild is under way: the post marks are
## then built once, after it.
var _marks_held := 0
## Saved junction traffic lights (see traffic_lights.gd) and their resolved
## junctions in the current network. Rebuilt with the network.
var traffic_lights: Array:
	get: return model.traffic_lights
	set(value): model.traffic_lights = value
var signal_nodes: Dictionary = {}
## Existing zebras linked to a signalized junction (see
## TrafficLights.attach_pedestrian_crossings): by crossing index and by
## junction node. Rebuilt with the crossings, never saved.
var ped_signal_by_crossing: Dictionary = {}
var ped_signal_by_node: Dictionary = {}
## Junctions that can take traffic lights are lit while the traffic light
## tool is chosen; the hovered junction (-1 when none) also previews its
## posts. Signals draw on their own overlay, so a colour change never
## redraws these road ribbons.
var traffic_lights_shown := false
var traffic_light_preview_node := -1
var traffic_light_preview_marks: Array = []
## False while the hovered junction on a bridge has no room for its posts.
var traffic_light_preview_room := true
var _signal_overlay: Node2D
var _rejection_at := Vector2.ZERO
var _rejection_elapsed := 0.0
var _rejection_duration := 0.75
var _rejection_active := false


func _ready() -> void:
	# In the world the state is shared; a detached node in a unit test keeps its own.
	if world != null: assert(model == world.world_state)
	# Signals draw above the roads and signs (-1) and below the cars (1), on
	# their own layer: aspect changes redraw only this overlay.
	_signal_overlay = Node2D.new()
	_signal_overlay.z_as_relative = false
	_signal_overlay.z_index = 0
	_signal_overlay.draw.connect(_draw_signals)
	add_child(_signal_overlay)
	set_process(false)


## Forest strokes as a lookup; rebuilt after every change of `forest`.
func forest_index():
	if _forest_index == null: _forest_index = ForestRoad.Index.new(model.road_forest_active)
	return _forest_index


## Whether a vehicle at this map point drives on a forest track.
func rough_at(point: Vector2) -> bool:
	return not forest.is_empty() and forest_index().rough_at(point)


func set_forest(value: Array) -> void:
	forest = value.duplicate()
	_forest_key = []
	_update_forest_active()
	queue_redraw()


## The strokes as they are drawn, ridden and built in 3D: without the planks of a
## bridge and without the asphalt of a junction a forest track runs into.
func _update_forest_active() -> void:
	if forest.is_empty():
		if not model.road_forest_active.is_empty():
			model.road_forest_active = []
			_forest_index = null
		_forest_key = []
		return
	# Copies: the arrays themselves are changed in place by later refreshes.
	var key := [forest.duplicate(true), bridges.duplicate(true), network.junctions.duplicate()]
	if key == _forest_key: return
	_forest_key = key
	var raw = ForestRoad.Index.new(forest)
	var cuts: Array = []
	for bridge in bridges:
		var curve: Curve2D = network.curves[bridge.road]
		var deck: PackedVector2Array = Art._piece(curve, Vector2(bridge.interval.x - 6.0, bridge.interval.y + 6.0))
		for polygon in Geometry2D.offset_polyline(deck, 34.0, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT): cuts.append(polygon)
	for junction in network.junctions:
		if raw.nearest(junction).is_empty() or not _asphalt_at(junction, raw): continue
		var disc := PackedVector2Array()
		for i in 20: disc.append(junction + Vector2.from_angle(TAU * i / 20.0) * ForestRoad.JUNCTION_CLEAR)
		cuts.append(disc)
	var strokes: Array = []
	for stroke in forest:
		var pieces: Array = [stroke]
		for cut in cuts:
			var box := Rect2(cut[0], Vector2.ZERO)
			for point in cut: box = box.expand(point)
			var next: Array = []
			for piece in pieces:
				var piece_box := Rect2(piece[0], Vector2.ZERO)
				for point in piece: piece_box = piece_box.expand(point)
				if not box.intersects(piece_box.grow(1.0), true):
					next.append(piece)
					continue
				for part in Geometry2D.clip_polyline_with_polygon(piece, cut):
					if part.size() >= 2 and Streams.length(part) >= 8.0: next.append(part)
			pieces = next
		strokes.append_array(pieces)
	model.road_forest_active = strokes
	_forest_index = null


## Whether a road through `point` has a plain asphalt side there (the crossing or the main road).
func _asphalt_at(point: Vector2, raw) -> bool:
	for curve in network.curves:
		var at := curve.get_closest_offset(point)
		if curve.sample_baked(at).distance_to(point) > 3.0: continue
		var length := curve.get_baked_length()
		for step in [-40.0, 40.0]:
			if not raw.rough_at(curve.sample_baked(clampf(at + step, 0.0, length))): return true
	return false


## Marks a freshly built road piece as a forest track.
func add_forest(points: PackedVector2Array) -> void:
	if points.size() < 2: return
	var next := forest.duplicate()
	next.append(points.duplicate())
	set_forest(next)


func replace(value: Array) -> void:
	paths = value.duplicate()
	refresh()


func prepare_network() -> void:
	var previous := paths.duplicate()
	if paths != _canonical_paths:
		var protected: Array[Vector2] = []
		for feature in world._features:
			if feature.kind == "bus_terminal": protected.append(feature.position)
		paths = Geometry.normalize(paths, protected)
		_canonical_paths = paths.duplicate()
	var drawn := paths.duplicate()
	if preview_valid:
		for piece in preview:
			if piece.size() >= 2: drawn.append(piece)
	_drawn_paths = drawn
	network.rebuild(drawn)
	var committed := paths.duplicate()
	if committed != _network_paths:
		_network_paths = committed
		_art_cache = null
	# A preview stroke only changes the junctions for a moment: its signs are
	# matched, but none is dropped until the road is really built or erased.
	_marks_held += 1
	resolve_signs(preview.is_empty() or not preview_valid)
	resolve_traffic_lights(preview.is_empty() or not preview_valid)
	_marks_held -= 1
	rebuild_control_marks()
	if previous != paths and world._traffic != null:
		world._traffic.remap_geometry(previous)
	_collect_free_ends()
	if world._traffic != null: world._traffic.dirty = true


## Matches the saved signs to the junctions of the network. `commit` drops the
## signs whose junction or main arm is gone and re-anchors the others, so small
## shifts of a rebuilt junction do not add up.
func resolve_signs(commit := true) -> void:
	if signs.is_empty() and sign_nodes.is_empty() and model.road_sign_marks.is_empty(): return
	var found := Signs.resolve(network, signs)
	sign_nodes = found.nodes
	if commit and found.records != signs: signs = found.records
	rebuild_control_marks()


## Where the posts stand, derived from the resolved junctions, the road and
## rail bridges and the water. Runs after those are rebuilt; drawing only reads
## the result.
func rebuild_control_marks() -> void:
	if _marks_held > 0: return
	if sign_nodes.is_empty() and signal_nodes.is_empty() and model.road_sign_marks.is_empty() and model.traffic_light_marks.is_empty():
		_recompute_sign_room()
		_recompute_preview_marks()
		return
	var context := ControlPosts.context(world)
	var laid := _lay_out(context, sign_nodes, signal_nodes, {"by_crossing": ped_signal_by_crossing})
	model.road_sign_marks = laid.signs
	model.traffic_light_marks = laid.signals
	_recompute_sign_room(context)
	_recompute_preview_marks(context)
	queue_redraw()
	refresh_signal_visuals()


## Which sign tool is in the hand, if any.
func set_sign_tool(shown: bool, erasing: bool) -> void:
	if shown == signs_shown and erasing == sign_erasing: return
	signs_shown = shown
	sign_erasing = erasing
	_recompute_sign_room()
	queue_redraw()


## Where the sign tool draws its spots.
func sign_spots() -> PackedVector2Array:
	var result := PackedVector2Array()
	for node in network.nodes.size():
		if network.nodes[node].ports.size() >= 3 and not _sign_full.has(node): result.append(network.nodes[node].position)
	return result


## The junctions whose first sign `apply_sign` would refuse with "no_room".
func _recompute_sign_room(context = null) -> void:
	_sign_full.clear()
	if not signs_shown or sign_erasing or bridges.is_empty(): return
	if context == null: context = ControlPosts.context(world)
	for node in network.nodes.size():
		if network.nodes[node].ports.size() < 3 or sign_nodes.has(node): continue
		if not ControlPosts.deck_junction(context, network, node): continue
		if not _proposal(node, false, context).room: _sign_full[node] = true


## The one placement pass for the signs and signals of the given junctions, in
## junction order, so the hover preview, the tap check and the committed marks
## agree. Pedestrian posts come last; they never slide.
func _lay_out(context, signs_at: Dictionary, signals_at: Dictionary, ped_links: Dictionary = {}) -> Dictionary:
	var sign_marks := Signs.marks(network, signs_at)
	var signal_marks := TrafficLights.marks(network, signals_at, ped_links)
	var posts: Array = sign_marks + signal_marks.filter(func(mark): return mark.kind != "pedestrian")
	posts.sort_custom(func(a, b): return a.node < b.node or (a.node == b.node and a.arm < b.arm))
	ControlPosts.place(context, network, posts + signal_marks.filter(func(mark): return mark.kind == "pedestrian"))
	return {"signs": sign_marks, "signals": signal_marks}


## What placing signals (or priority signs) at `node` would commit: its marks,
## and whether every post has room. Only a junction on a bridge deck can run out
## of it; saved controls are never dropped.
func _proposal(node: int, signals: bool, context = null) -> Dictionary:
	if context == null: context = ControlPosts.context(world)
	var signs_at := sign_nodes.duplicate()
	var signals_at := signal_nodes.duplicate()
	signs_at.erase(node)
	signals_at.erase(node)
	if signals: signals_at.merge(TrafficLights.resolve(network, [TrafficLights.record(network, node)]).nodes, true)
	else: signs_at[node] = {"main": Signs.pairs(Signs.arms(network, node))[0], "stop": false}
	var laid := _lay_out(context, signs_at, signals_at)
	var marks: Array = (laid.signals if signals else laid.signs).filter(func(mark): return mark.node == node)
	return {"marks": marks, "room": not ControlPosts.deck_junction(context, network, node) or marks.all(func(mark): return mark.clear)}


## Matches the saved traffic lights to the junctions of the network. `commit`
## drops the signals whose junction is gone or no longer valid and re-anchors
## the others, like resolve_signs.
## Commit flag of the signal resolve in flight: a preview stroke resolves
## with false, and the crossing rebuilds it triggers must not touch the
## live controllers either (see RoadTraffic.sync_signals).
var _signal_commit := true


func signal_commit() -> bool:
	return _signal_commit


func resolve_traffic_lights(commit := true) -> void:
	_signal_commit = commit
	if traffic_lights.is_empty() and signal_nodes.is_empty() and model.traffic_light_marks.is_empty(): return
	var found := TrafficLights.resolve(network, traffic_lights)
	signal_nodes = found.nodes
	if commit and found.records != traffic_lights: traffic_lights = found.records
	_marks_held += 1
	if world != null and world._traffic != null: world._traffic.sync_signals(commit)
	refresh_pedestrian_signals(commit)
	_marks_held -= 1
	rebuild_control_marks()
	refresh_signal_visuals()


## Re-links the existing zebras to the signalized junctions and rebuilds
## the marks (vehicle posts first, then the pedestrian posts). Costs one
## emptiness check while no junction carries signals; called after the
## signals resolve and after the footpath crossings rebuild, and never
## recurses back into either.
func refresh_pedestrian_signals(commit := true) -> void:
	if signal_nodes.is_empty() and ped_signal_by_crossing.is_empty(): return
	var ped_links := {"by_crossing": {}, "by_node": {}}
	if world != null and world._walkways != null:
		ped_links = TrafficLights.attach_pedestrian_crossings(network, signal_nodes, world._walkways.pedestrian_crossings.roads)
	ped_signal_by_crossing = ped_links.get("by_crossing", {})
	ped_signal_by_node = ped_links.get("by_node", {})
	rebuild_control_marks()
	if world != null and world._traffic != null: world._traffic.sync_signals(commit)
	refresh_signal_visuals()


## Redraws only the signal overlay. RoadTraffic calls this when the live
## aspects change: the road ribbons above are never redrawn for a colour.
func refresh_signal_visuals() -> void:
	if _signal_overlay != null: _signal_overlay.queue_redraw()


## Tracks the junction under the finger while the traffic light tool is
## chosen (-1 for none): a valid junction previews its posts, an unsupported
## one is remembered so its spot can glow warm red. Redraws only on change.
func set_traffic_light_preview(node: int) -> void:
	if node == traffic_light_preview_node: return
	traffic_light_preview_node = node
	_recompute_preview_marks()
	refresh_signal_visuals()


func _recompute_preview_marks(context = null) -> void:
	traffic_light_preview_marks = []
	traffic_light_preview_room = true
	var node := traffic_light_preview_node
	if node < 0 or node >= network.nodes.size(): return
	if signal_nodes.has(node): return
	if not TrafficLights.validate_junction(network, node).valid: return
	var proposal := _proposal(node, true, context)
	traffic_light_preview_room = proposal.room
	if proposal.room: traffic_light_preview_marks = proposal.marks


## A brief rejection pulse at `at`; `_process` runs only while it fades.
func show_traffic_light_rejection(at: Vector2, duration := 0.75) -> void:
	_rejection_at = at
	_rejection_elapsed = 0.0
	_rejection_duration = maxf(duration, 0.01)
	_rejection_active = true
	set_process(true)
	refresh_signal_visuals()


func _process(delta: float) -> void:
	if not _rejection_active:
		set_process(false)
		return
	_rejection_elapsed += delta
	if _rejection_elapsed >= _rejection_duration:
		_rejection_active = false
		set_process(false)
	refresh_signal_visuals()


## The signal overlay's picture: placed posts with their live aspects, the
## lit junctions and post preview while the tool is chosen, and a fading
## rejection pulse. Winter caps and the night halo follow the world state.
func _draw_signals() -> void:
	if _signal_overlay == null: return
	# Culled in 3D: nothing would show, ViewMode refreshes the overlay when the map returns.
	if get_viewport().canvas_cull_mask & _signal_overlay.visibility_layer == 0: return
	var winter: bool = world != null and world._season == "winter"
	var night := model.lights_on
	# Signals are pure polygons, circles and lines: batch them into one draw
	# call (in their original order) instead of one call per lens and post.
	var canvas := BatchCanvas.new(_signal_overlay)
	for mark in model.traffic_light_marks:
		var entry = model.traffic_light_aspects.get(mark.node)
		if String(mark.get("kind", "vehicle")) == "pedestrian":
			var ped_green := false
			if entry != null and entry.has("ped_green"): ped_green = bool(entry.ped_green.get(int(mark.get("crossing_index", -1)), false))
			TrafficLightArt.draw_pedestrian_signal(canvas, mark, ped_green, winter, night)
			continue
		var aspect := TrafficLights.ASPECT_RED
		if entry != null and mark.arm >= 0 and mark.arm < entry.aspects.size(): aspect = int(entry.aspects[mark.arm])
		TrafficLightArt.draw_signal(canvas, mark, aspect, winter, night)
	if traffic_lights_shown:
		var hovered_valid: bool = traffic_light_preview_node >= 0 and traffic_light_preview_node < network.nodes.size() and bool(TrafficLights.validate_junction(network, traffic_light_preview_node).valid) and traffic_light_preview_room
		for id in network.nodes.size():
			if (id != traffic_light_preview_node or traffic_light_preview_room) and TrafficLights.validate_junction(network, id).valid:
				TrafficLightArt.draw_spot(canvas, network.nodes[id].position, true, id == traffic_light_preview_node)
		if traffic_light_preview_node >= 0 and traffic_light_preview_node < network.nodes.size() and not hovered_valid:
			TrafficLightArt.draw_spot(canvas, network.nodes[traffic_light_preview_node].position, false, true)
		if hovered_valid and not traffic_light_preview_marks.is_empty():
			TrafficLightArt.draw_preview(canvas, traffic_light_preview_marks, true, winter)
	if _rejection_active:
		TrafficLightArt.draw_rejection(canvas, _rejection_at, 1.0 - _rejection_elapsed / _rejection_duration)
	canvas.finish()


## Taps of the traffic light tool at a junction node: places the signals, or
## erases them when `erase` is set. Returns {"changed", "reason"}; placing
## removes any priority signs of the junction (the two never coexist).
func apply_traffic_light(node: int, erase := false) -> Dictionary:
	if erase:
		var current = signal_nodes.get(node)
		if current == null: return {"changed": false, "reason": ""}
		var trimmed := traffic_lights.duplicate(true)
		trimmed.remove_at(current.index)
		traffic_lights = trimmed
		resolve_traffic_lights()
		if world != null and world._traffic != null: world._traffic.release_junction(node)
		queue_redraw()
		return {"changed": true, "reason": ""}
	var check := TrafficLights.validate_junction(network, node)
	if not check.valid: return {"changed": false, "reason": check.reason}
	if signal_nodes.has(node): return {"changed": false, "reason": "already_present"}
	if traffic_lights.size() >= TrafficLights.MAX_TRAFFIC_LIGHTS: return {"changed": false, "reason": "limit"}
	if not _proposal(node, true).room: return {"changed": false, "reason": "no_room"}
	var next := traffic_lights.duplicate(true)
	next.append(TrafficLights.record(network, node))
	traffic_lights = next
	if sign_nodes.has(node):
		var sign_next := signs.duplicate(true)
		sign_next.remove_at(sign_nodes[node].index)
		signs = sign_next
		resolve_signs()
	resolve_traffic_lights()
	# A car that reserved the junction under the old rules asks again.
	if world != null and world._traffic != null: world._traffic.release_junction(node)
	queue_redraw()
	return {"changed": true, "reason": ""}


## A tap of the sign tool at a junction node. Returns whether anything changed.
func apply_sign(node: int, kind: String) -> bool:
	sign_rejection = ""
	if node < 0 or node >= network.nodes.size() or network.nodes[node].ports.size() < 3: return false
	var next := signs.duplicate(true)
	var current = sign_nodes.get(node)
	# Validate before mutating anything: a rejected placement at the sign
	# limit must not erase the traffic lights of this junction either.
	if current == null and kind in ["main", "stop"] and next.size() >= Signs.MAX_SIGNS: return false
	if current == null and kind in ["main", "stop"] and not _proposal(node, false).room:
		sign_rejection = "no_room"
		return false
	# Priority signs and traffic lights never coexist at a junction: placing
	# (or erasing with the sign eraser) removes the signals there.
	var removed_signal := false
	if (kind in ["main", "stop", "erase"]) and signal_nodes.has(node):
		var signal_next := traffic_lights.duplicate(true)
		signal_next.remove_at(signal_nodes[node].index)
		traffic_lights = signal_next
		removed_signal = true
	var options := Signs.pairs(Signs.arms(network, node))
	match kind:
		"main":
			if current == null:
				next.append(Signs.record(network, node, options[0], false))
			else:
				var at := options.find(current.main) if options.has(current.main) else options.find([current.main[1], current.main[0]])
				next[current.index] = Signs.record(network, node, options[(at + 1) % options.size()], current.stop)
		"stop":
			if current == null:
				next.append(Signs.record(network, node, options[0], true))
			else: next[current.index].stop = not current.stop
		"erase":
			if current == null:
				if not removed_signal: return false
			else: next.remove_at(current.index)
	signs = next
	resolve_signs()
	if removed_signal: resolve_traffic_lights()
	# A car that reserved the junction under the old signs asks again.
	if world._traffic != null: world._traffic.release_junction(node)
	queue_redraw()
	return true


func refresh(rebuild_network := true, refresh_walkways := true, road_preview := false) -> void:
	if not road_preview: _preview_bridge_cache.clear()
	_marks_held += 1
	if rebuild_network: prepare_network()
	_rebuild_bridges(road_preview and rebuild_network)
	_rebuild_crossings()
	_update_forest_active()
	if world._traffic != null: world._traffic.rebuild_crossing_blocks()
	if road_preview: world._landscape.invalidate_road_preview()
	else: world._landscape.invalidate_clearance()
	# Zebra strips and board crossings depend on the road just as the water
	# depends on its banks; only the derived picture is rebuilt here. A preview
	# stroke is not worth a full crossing rebuild on every finger move.
	if refresh_walkways and world._walkways != null: world._walkways.refresh_crossings()
	_signal_commit = true
	# Water and rail bridges move posts even when the road network stays.
	_marks_held -= 1
	rebuild_control_marks()
	queue_redraw()


func _rebuild_bridges(road_preview: bool) -> void:
	bridges.clear()
	var can_cache := road_preview and _drawn_paths.size() == network.curves.size()
	var prev_roads: Array = _preview_bridge_cache.get("roads", [])
	var prev_intervals: Array = _preview_bridge_cache.get("intervals", [])
	# Lazy water index rebuild must run before reading index_serial so all curves sample one state.
	if can_cache: world._streams.ensure_index()
	var water_serial: int = world._streams.index_serial if can_cache else -1
	var cache_hit: bool = can_cache and int(_preview_bridge_cache.get("water", -1)) == water_serial
	var next_intervals: Array = []
	for road in network.curves.size():
		var intervals: Array = []
		if cache_hit and road < prev_roads.size() and _drawn_paths[road] == prev_roads[road]:
			intervals = prev_intervals[road]
		else:
			var curve := network.curves[road]
			var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
			intervals = world._streams.water_intervals(curve, Transform2D.IDENTITY, closed, Art.WIDTH * 0.5)
		if can_cache: next_intervals.append(intervals)
		for interval in intervals:
			bridges.append({"road": road, "interval": interval})
	if can_cache and world._streams.index_serial == water_serial:
		_preview_bridge_cache = {"water": water_serial, "roads": _drawn_paths.duplicate(), "intervals": next_intervals}
	else:
		_preview_bridge_cache.clear()


func set_preview(value: Array, valid := true) -> void:
	preview = value
	preview_valid = valid
	refresh(true, false, true)


## Evens out a finger stroke into a calm road: a nearly straight stroke becomes
## straight, any other is smoothed over a few tens of pixels but never strays
## far from where the finger went, so the road still goes where it was drawn.
func shape(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 2: return points
	var closed := points.size() > 3 and points[0].is_equal_approx(points[-1])
	var source := points.duplicate()
	if closed: source.resize(source.size() - 1)
	source = Track._resample(source, SHAPE_SPACING)
	if not closed and _nearly_straight(source):
		return Track._resample(PackedVector2Array([source[0], source[-1]]), SHAPE_SPACING)
	var result := Track._smooth(source, SHAPE_PASSES, closed)
	if result.size() == source.size():
		for i in result.size():
			var offset := result[i] - source[i]
			if offset.length() > SHAPE_STRAY: result[i] = source[i] + offset.normalized() * SHAPE_STRAY
		result = Track._smooth(result, 6, closed)
	if closed: result.append(result[0])
	return result


static func _nearly_straight(points: PackedVector2Array) -> bool:
	var chord := points[-1] - points[0]
	var length := chord.length()
	if points.size() < 3 or length < STRAIGHT_MIN_LENGTH: return false
	var direction := chord / length
	for point in points:
		if absf(direction.cross(point - points[0])) > STRAIGHT_TOLERANCE: return false
	# A scribble that doubles back stays a scribble even if it never strays far.
	var walked := 0.0
	for i in points.size() - 1: walked += points[i].distance_to(points[i + 1])
	return walked <= length * 1.12


func snap(point: Vector2, radius: float) -> Vector2:
	var at := network.snap(point, radius, paths.size())
	if network.near(at, 0.5, -1, paths.size()): return at
	var crossing := crossing_snap(point, radius)
	return crossing.get("position", point)


## The nearest committed road segment within `radius` of `point`: {"position", "distance", "road", "tangent"}, or
## empty when no committed road lies that close. Unlike `snap`, it names the road hit.
func snap_hit(point: Vector2, radius: float) -> Dictionary:
	var best := radius
	var result: Dictionary = {}
	for id in network.candidates(point - Vector2.ONE * radius, point + Vector2.ONE * radius):
		var segment: Dictionary = network.segments[id]
		if segment.road >= paths.size(): continue
		var at := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
		var distance := at.distance_to(point)
		if distance < best:
			best = distance
			result = {"position": at, "distance": distance, "road": segment.road, "tangent": (segment.b - segment.a).normalized()}
	return result


func _collect_free_ends() -> void:
	free_ends.clear()
	for node in network.nodes:
		var committed: Array = node.ports.filter(func(port): return network.edges[port.edge].road < paths.size())
		if committed.size() != 1: continue
		var road: int = network.edges[committed[0].edge].road
		var points: PackedVector2Array = paths[road]
		var at_start: bool = committed[0].direction > 0
		var end: Vector2 = points[0] if at_start else points[-1]
		if not end.is_equal_approx(node.position) or _terminal_at(end) != null: continue
		free_ends.append({"kind": "end", "position": end, "road": road, "at_start": at_start, "direction": _outward(points, at_start)})


static func _outward(points: PackedVector2Array, at_start: bool) -> Vector2:
	var count := points.size()
	var end := points[0] if at_start else points[-1]
	for i in range(1, count):
		var point := points[i] if at_start else points[count - 1 - i]
		if point.distance_to(end) >= 16 or i == count - 1: return (end - point).normalized()
	return Vector2.RIGHT


## Nearest dead end within radius; the end already used by the stroke is skipped.
func free_end(point: Vector2, radius: float, exclude: Dictionary = {}) -> Dictionary:
	var best := radius
	var result: Dictionary = {}
	var hit := _road_hit(point)
	for end in free_ends:
		if not exclude.is_empty() and end.road == exclude.road and end.at_start == exclude.at_start: continue
		var distance: float = point.distance_to(end.position)
		if not hit.is_empty() and hit.distance <= Art.WIDTH * 0.5 and end.road != hit.road and distance > hit.distance + 8: continue
		if distance <= best:
			best = distance
			result = end
	return result


## Splits a stroke into new pieces where it leaves existing roadway. A stroke
## along a road only rides it; crossing it keeps an X; touching it joins there.
## Only the new pieces; `plan_stroke` also reports the stretches that ride a road.
## `riding_allowed` is off without a footpath aid: the split then stays exactly as it was, and no stretch is ridden.
func plan(raw: PackedVector2Array, start_end: Dictionary, end_end: Dictionary, closed: bool, grid_aligned := false) -> Array:
	return plan_stroke(raw, start_end, end_end, closed, false, grid_aligned).pieces


## The same split as `plan`, from one walk: `pieces` are the new road pieces and `ridden` the stretches of committed roads that
## the stroke follows (see `_ridden_runs`), so their footpaths can be planned together.
func plan_stroke(raw: PackedVector2Array, start_end: Dictionary, end_end: Dictionary, closed: bool, riding_allowed := true, grid_aligned := false) -> Dictionary:
	if raw.size() < 2: return {"pieces": [], "ridden": []}
	var source := raw.duplicate()
	if closed: source[-1] = source[0]
	# A grid stroke is resampled segment by segment so every drawn vertex stays in `dense` verbatim: resampling
	# the whole walk by arc length can skip a vertex (a diagonal-to-cardinal corner at arc 169.71 is sampled at
	# 168) and shift the junction it should cut at.
	var dense := Track._resample(source, 8)
	if grid_aligned and source.size() >= 2:
		dense = PackedVector2Array()
		for k in source.size() - 1:
			for point in Track._resample(PackedVector2Array([source[k], source[k + 1]]), 8):
				if dense.is_empty() or not point.is_equal_approx(dense[-1]): dense.append(point)
	var last := dense.size() - 1
	var pinned := _pin_junctions(dense)
	var hits: Array = []
	var rides: Array = []
	var cut: Array[bool] = []
	for index in dense.size():
		var hit := _road_hit(dense[index])
		hits.append(hit)
		var heading := (dense[mini(last, index + 1)] - dense[maxi(0, index - 1)]).normalized()
		# Proximity alone is not riding: a transverse stroke must reach the
		# other side even when neighbouring dead ends fill the entire corridor.
		var ride: Dictionary = _ride_hit(dense[index], heading) if riding_allowed else {}
		var riding: bool = not ride.is_empty() if riding_allowed else (not hit.is_empty() and hit.distance <= CORRIDOR and absf(heading.dot(hit.tangent)) >= 0.866)
		# At an exact corner where the stroke turns onto or off a road, the central-difference heading bisects the
		# turn and rides nothing, which would shift the junction one sample along the road. When either one-sided
		# step rides the road this sample lies on, the corner itself is the junction. A straight crossing rides
		# on neither side, so it is unaffected.
		var corner := false
		if grid_aligned and ride.is_empty() and not hit.is_empty() and hit.distance <= 2.0:
			var steps: Array = []
			if index > 0: steps.append((dense[index] - dense[index - 1]).normalized())
			if index < last: steps.append((dense[index + 1] - dense[index]).normalized())
			for step_dir in steps:
				if step_dir.is_zero_approx(): continue
				# At a multi-road node the nearest hit and the ridden road can tie-break to different roads, so
				# no road identity is required: the step's own ride (or any aligned segment here) is enough.
				if riding_allowed:
					var stepped: Dictionary = _ride_hit(dense[index], step_dir)
					if stepped.is_empty() or stepped.distance > 2.0: continue
					ride = stepped
				elif not _segment_aligned_near(dense[index], step_dir, 2.0): continue
				corner = true
				break
		rides.append(ride)
		cut.append(riding or corner or pinned.has(index) or (index in [0, last] and not hit.is_empty() and hit.distance <= CORRIDOR))
	var result: Array = []
	var consumed: Array = []
	var joins: Array[Vector2] = []
	var i := 0
	while i <= last:
		if cut[i]:
			i += 1
			continue
		var j := i
		while j < last and not cut[j + 1]: j += 1
		var start: Dictionary = {}
		var end: Dictionary = {}
		# A short press or release inside a road joins where the finger was;
		# a longer ride along it branches where the stroke leaves.
		if i > 0:
			var press := 0 if cut.slice(0, i).all(func(value): return value) and Streams.length(dense.slice(0, i)) <= CORRIDOR * 2 and hits[0].position.distance_to(hits[i - 1].position) < JOIN else i - 1
			start = _attach(hits[press], start_end if press == 0 else {}, consumed, joins)
		if j < last:
			var release := last if cut.slice(j + 1).all(func(value): return value) and Streams.length(dense.slice(j + 1)) <= CORRIDOR * 2 and hits[last].position.distance_to(hits[j + 1].position) < JOIN else j + 1
			end = _attach(hits[release], end_end if release == last else {}, consumed, joins)
		var points := dense.slice(i, j + 1)
		while points.size() > 2 and not end.is_empty() and _in_terminal_zone(points[-1]): points.resize(points.size() - 1)
		while points.size() > 2 and not start.is_empty() and _in_terminal_zone(points[0]): points = points.slice(1)
		if not start.is_empty(): points.insert(0, start.position)
		if not end.is_empty(): points.append(end.position)
		# On the grid a stroke that leaves a dead end at a sharp angle (perpendicular, not a smooth continuation)
		# meets it at a crisp corner join: blending along the old outward direction would bulge past the end
		# and merging would hook the two roads into one bent road with no corner node.
		if grid_aligned:
			start = _sharp_end_join(start, points, true)
			end = _sharp_end_join(end, points, false)
		i = j + 1
		var length := Streams.length(points)
		if length < MIN_LENGTH and (start.is_empty() or end.is_empty() or start.position.distance_to(end.position) < 1): continue
		if not start.is_empty() and not end.is_empty() and start.position.is_equal_approx(end.position) and length < BLEND * 4: continue
		var shaped := shape(points)
		# Cyclic smoothing moves the loop seam. A seam attached to an existing
		# road is a graph anchor and must stay exactly on its centreline.
		if not start.is_empty(): shaped[0] = start.position
		if not end.is_empty(): shaped[-1] = end.position
		if start.get("kind") == "join": start.direction = _departure(shaped, start.tangent)
		if end.get("kind") == "join":
			var reversed := shaped.duplicate()
			reversed.reverse()
			end.direction = _departure(reversed, end.tangent)
		result.append({"points": blend_ends(shaped, start, end), "start": start, "end": end})
	# Two facing tips can be so close that their capture corridors cover the
	# whole gap. They still need a real graph connection, even below MIN_LENGTH.
	if result.is_empty() and not start_end.is_empty() and not end_end.is_empty() and Streams.length(source) < BLEND * 2:
		var outward_start: float = (source[1] - source[0]).normalized().dot(start_end.direction)
		var outward_end: float = (source[-2] - source[-1]).normalized().dot(end_end.direction)
		if start_end.position.distance_to(end_end.position) >= 1 and outward_start >= -0.25 and outward_end >= -0.25:
			var fallback_start: Dictionary = start_end.duplicate()
			var fallback_end: Dictionary = end_end.duplicate()
			if grid_aligned:
				fallback_start = _sharp_end_join(fallback_start, source, true)
				fallback_end = _sharp_end_join(fallback_end, source, false)
				if fallback_start.get("kind") == "join": fallback_start.direction = _leaving_direction(source, true)
				if fallback_end.get("kind") == "join": fallback_end.direction = _leaving_direction(source, false)
			result.append({"points": blend_ends(shape(source), fallback_start, fallback_end), "start": fallback_start, "end": fallback_end})
	return {"pieces": result, "ridden": _ridden_runs(dense, rides, pinned)}


## The unit direction a piece `points` leaves its first point by (`at_start`) or, reversed, its last point by:
## the first stretch of at least 16 units, else the whole piece. ZERO for a degenerate piece.
static func _leaving_direction(points: PackedVector2Array, at_start: bool) -> Vector2:
	if points.size() < 2: return Vector2.ZERO
	if at_start:
		for point in points:
			if point.distance_to(points[0]) >= 16.0: return (point - points[0]).normalized()
		return (points[-1] - points[0]).normalized()
	for k in range(points.size() - 1, -1, -1):
		if points[k].distance_to(points[-1]) >= 16.0: return (points[k] - points[-1]).normalized()
	return (points[0] - points[-1]).normalized()


## A dead-end anchor the piece leaves sharply (the outward direction and the way the piece leaves the anchor agree
## by less than cos 60°), as a plain join at the same point; any other anchor unchanged. A smooth continuation,
## straight or by a 45° diagonal, keeps its dead-end anchor and merges.
static func _sharp_end_join(anchor: Dictionary, points: PackedVector2Array, at_start: bool) -> Dictionary:
	if anchor.get("kind") != "end": return anchor
	var outward: Vector2 = anchor.get("direction", Vector2.ZERO)
	var leaving := _leaving_direction(points, at_start)
	if outward.is_zero_approx() or leaving.is_zero_approx() or outward.dot(leaving) >= 0.5: return anchor
	return {"kind": "join", "position": anchor.position, "tangent": outward}


## Whether any committed segment within `reach` of `point` runs along `direction` (|cos| >= 0.866).
func _segment_aligned_near(point: Vector2, direction: Vector2, reach: float) -> bool:
	for id in network.candidates(point - Vector2.ONE * reach, point + Vector2.ONE * reach):
		var segment: Dictionary = network.segments[id]
		if segment.road >= paths.size(): continue
		if Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b).distance_to(point) > reach: continue
		if absf(direction.dot((segment.b - segment.a).normalized())) >= 0.866: return true
	return false


## The committed road under `point` that a stroke with heading `heading` rides: the nearest segment within CORRIDOR whose
## direction agrees with the heading (|cos| >= 0.866). Empty when there is none. `dir` is +1 along the road, -1 against it;
## `arc` is the arc length along the road at the point.
func _ride_hit(point: Vector2, heading: Vector2) -> Dictionary:
	var best := CORRIDOR
	var result: Dictionary = {}
	for id in network.candidates(point - Vector2.ONE * best, point + Vector2.ONE * best):
		var segment: Dictionary = network.segments[id]
		if segment.road >= paths.size(): continue
		var tangent: Vector2 = (segment.b - segment.a).normalized()
		var agree := heading.dot(tangent)
		if absf(agree) < 0.866: continue
		var at := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
		# Past the end of the road the stroke runs on as new road: it does not ride the old one.
		if at.is_equal_approx(segment.b) and (point - at).dot(tangent) > 1.0: continue
		if at.is_equal_approx(segment.a) and (point - at).dot(-tangent) > 1.0: continue
		var distance := at.distance_to(point)
		if distance <= best:
			best = distance
			result = {"position": at, "distance": distance, "road": segment.road, "tangent": tangent, "dir": signf(agree), "arc": segment.start + segment.a.distance_to(at)}
	return result


## The stretches of the stroke that ride one committed road each: {"points", "road", "start_offset", "end_offset", "reverse"}.
## `points` are cut from the road's own centreline in the direction of the stroke, between the offsets (arc lengths along
## the road, wrapping on a closed loop). Where the stroke leaves a road at a junction, the stretch is taken on to the junction node.
func _ridden_runs(dense: PackedVector2Array, rides: Array, pinned: Dictionary) -> Array:
	var runs: Array = []
	var last := dense.size() - 1
	var first := 0
	while first <= last:
		if rides[first].is_empty():
			first += 1
			continue
		var road: int = rides[first].road
		var dir: float = rides[first].dir
		var loop := loop_length(road)
		var end := first
		# One run keeps one road and one direction along it; a projection that leaps across the road starts a new run.
		while end < last and not rides[end + 1].is_empty() and rides[end + 1].road == road and rides[end + 1].dir == dir and absf(_arc_step(rides[end].arc, rides[end + 1].arc, loop)) <= CORRIDOR * 1.5: end += 1
		var run := _ride_run(road, dense, rides, first, end, pinned)
		if not run.is_empty(): runs.append(run)
		first = end + 1
	return runs


## One stretch from sample `first` to `last_index`, all riding `road` in one direction; empty when it is shorter than RIDE_MIN.
## The stretch is one interval of the road's arc, read off once: its points and both offsets come from the same interval.
func _ride_run(road: int, dense: PackedVector2Array, rides: Array, first: int, last_index: int, pinned: Dictionary) -> Dictionary:
	var loop := loop_length(road)
	var dir: float = rides[first].dir
	var last := dense.size() - 1
	var length := 0.0
	for k in range(first, last_index):
		length += _arc_step(rides[k].arc, rides[k + 1].arc, loop) * dir
	var start := _wrap_arc(rides[first].arc, road)
	var junction_start := false
	var junction_end := false
	# Where the stroke leaves or joins another road at a junction, the stretch ends on the junction node and its footpath
	# is joined round the corner to the footpath of that road (`junction_start` / `junction_end`). Not where the finger
	# starts or stops on the road itself: a stroke that begins or ends short of a junction keeps its own end. Nor where it
	# turns back along the same road: the next riding sample is that road again, so the junction is not reached.
	if first > 0 and not _turns_back_on(road, dense, rides, first, -1):
		var start_arc := _junction_arc(road, dense, pinned, first - 1, first)
		if not is_nan(start_arc):
			var back := _arc_step(start_arc, rides[first].arc, loop) * dir
			if back >= 0.0 and back <= JOIN:
				junction_start = true
				start = _wrap_arc(start_arc, road)
				length += back
	if last_index < last and not _turns_back_on(road, dense, rides, last_index, 1):
		var end_arc := _junction_arc(road, dense, pinned, last_index, last_index + 1)
		if not is_nan(end_arc):
			var ahead := _arc_step(rides[last_index].arc, end_arc, loop) * dir
			if ahead >= 0.0 and ahead <= JOIN:
				junction_end = true
				length += ahead
	var finish: float
	if loop > 0.0:
		length = minf(length, loop)  # A loop is ridden at most once round.
		finish = _wrap_arc(start + dir * length, road)
	else:
		var road_length: float = network.road_lengths[road]
		finish = clampf(start + dir * length, 0.0, road_length)
		# Signed along the stroke: a stretch that walks back against its direction is short or empty, never turned round.
		length = (finish - start) * dir
	if length < RIDE_MIN: return {}
	# The span runs in the road's own direction from its lower end; a stretch against the road is turned round afterwards.
	var lower := start if dir > 0.0 else finish
	var points := _road_span(road, lower, length)
	if dir < 0.0: points.reverse()
	return {"points": points, "road": road, "start_offset": start, "end_offset": finish, "reverse": dir < 0.0, "junction_start": junction_start, "junction_end": junction_end}


## Whether the stroke rides `road` again just beyond sample `index` (`step` -1 looks back, +1 ahead): the nearest riding sample
## on the far side, skipping empty samples. Only a short empty gap (a finger's tip where the heading turns) may lie between; a
## new piece of at least MIN_LENGTH between them, or a riding sample on another road or none, is not a turn back on `road`.
func _turns_back_on(road: int, dense: PackedVector2Array, rides: Array, index: int, step: int) -> bool:
	var span := PackedVector2Array([dense[index]])
	var k := index + step
	while k >= 0 and k < dense.size() and rides[k].is_empty():
		span.append(dense[k])
		k += step
	if k < 0 or k >= dense.size() or rides[k].road != road: return false
	span.append(dense[k])
	return Streams.length(span) < MIN_LENGTH


## The arc of a junction node of `road` at sample `a` or `b`, or NAN when there is none. A sample pinned where the stroke
## crosses another road gives that node; otherwise a sample within JOIN of a junction node of `road` does, so a stroke that
## turns from one road onto another meets them at their node although neither line is crossed. Indices off the stroke are skipped.
func _junction_arc(road: int, dense: PackedVector2Array, pinned: Dictionary, a: int, b: int) -> float:
	for k in [a, b]:
		if k >= 0 and k < dense.size() and pinned.has(k): return _road_arc(road, pinned[k])
	for k in [a, b]:
		if k < 0 or k >= dense.size(): continue
		var node := _node_near(dense[k], JOIN, road)
		if not node.is_empty(): return _road_arc(road, node.position)
	return NAN


## The arc length along committed road `road` of the centreline point nearest to `point`, or NAN when it lies off the road.
func _road_arc(road: int, point: Vector2) -> float:
	var best := 2.0
	var result := NAN
	for id in network.road_segments[road]:
		var segment: Dictionary = network.segments[id]
		var at := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
		var distance := at.distance_to(point)
		if distance <= best:
			best = distance
			result = segment.start + segment.a.distance_to(at)
	return result


## The length of committed road `road` when it is a closed loop, 0 for an open road or a new piece.
func loop_length(road: int) -> float:
	if road < 0 or road >= paths.size() or road >= network.road_lengths.size(): return 0.0
	var points: PackedVector2Array = paths[road]
	if points.size() < 4 or not points[0].is_equal_approx(points[-1]): return 0.0
	return network.road_lengths[road]


## Arc length wrapped onto the road: round a loop, or clamped to an open road's ends.
func _wrap_arc(at: float, road: int) -> float:
	var loop := loop_length(road)
	if loop > 0.0: return fposmod(at, loop)
	return clampf(at, 0.0, network.road_lengths[road])


## The signed step from arc `from` to arc `to`; on a loop of length `loop`, the shorter way round.
static func _arc_step(from: float, to: float, loop: float) -> float:
	var step := to - from
	if loop > 0.0: step = fposmod(step + loop * 0.5, loop) - loop * 0.5
	return step


## The centreline of committed road `road` from arc `from` for `length` in the road's own direction, through the seam of a loop.
func _road_span(road: int, from: float, length: float) -> PackedVector2Array:
	var loop := loop_length(road)
	var unrolled: PackedVector2Array = paths[road].duplicate()
	if loop > 0.0: unrolled.append_array(paths[road].slice(1))
	var arcs := PackedFloat32Array()
	arcs.resize(unrolled.size())
	for i in range(1, unrolled.size()): arcs[i] = arcs[i - 1] + unrolled[i - 1].distance_to(unrolled[i])
	var start := fposmod(from, loop) if loop > 0.0 else clampf(from, 0.0, arcs[-1])
	var finish := start + length
	var out := PackedVector2Array([_point_at(unrolled, arcs, start)])
	for i in unrolled.size():
		if arcs[i] > start and arcs[i] < finish: out.append(unrolled[i])
	out.append(_point_at(unrolled, arcs, finish))
	return out


static func _point_at(points: PackedVector2Array, arcs: PackedFloat32Array, at: float) -> Vector2:
	for i in range(1, points.size()):
		if arcs[i] >= at:
			var span := arcs[i] - arcs[i - 1]
			var t := 0.0 if span <= 0.0 else (at - arcs[i - 1]) / span
			return points[i - 1].lerp(points[i], clampf(t, 0.0, 1.0))
	return points[-1]


func _pin_junctions(points: PackedVector2Array) -> Dictionary:
	var pinned: Dictionary = {}
	if points.size() < 3 or paths.is_empty(): return pinned
	for i in points.size() - 1:
		for id in network.candidates(points[i], points[i + 1]):
			var segment: Dictionary = network.segments[id]
			if segment.road >= paths.size(): continue
			if absf((points[i + 1] - points[i]).normalized().dot((segment.b - segment.a).normalized())) > 0.866: continue
			var at = Geometry2D.segment_intersects_segment(points[i], points[i + 1], segment.a, segment.b)
			if at == null: continue
			var node := _node_near(at, JOIN, segment.road)
			if node.is_empty(): continue
			var index := clampi(i if points[i].distance_to(at) < points[i + 1].distance_to(at) else i + 1, 1, points.size() - 2)
			if pinned.keys().any(func(other): return absi(other - index) <= 3 and pinned[other].is_equal_approx(node.position)): continue
			pinned[index] = node.position
	for index in pinned: points[index] = pinned[index]
	return pinned


func _road_hit(point: Vector2) -> Dictionary:
	return snap_hit(point, CORRIDOR + 16)


func _node_near(point: Vector2, radius: float, road := -1) -> Dictionary:
	var best := radius
	var result: Dictionary = {}
	for node in network.nodes:
		# Only committed junctions or seams; a preview merely splitting one road is not a node.
		var committed: Array = node.ports.filter(func(port): return network.edges[port.edge].road < paths.size())
		if road >= 0 and not committed.any(func(port): return network.edges[port.edge].road == road): continue
		if committed.size() < 2: continue
		if committed.size() == 2 and network.edges[committed[0].edge].road == network.edges[committed[1].edge].road: continue
		var distance: float = node.position.distance_to(point)
		if distance <= best:
			best = distance
			result = node
	return result


## The terminal whose mouth closes this road end; the road may only be joined before it.
func _terminal_at(end: Vector2):
	if world == null: return null
	for feature in world._features:
		if feature.kind == "bus_terminal" and feature.position.distance_to(end) < 2.0: return feature
	return null


## A junction right at a terminal would cut its approach, so the join slides back along the road to a clear distance.
func _clear_of_terminals(hit: Dictionary) -> Dictionary:
	if world == null or hit.road >= paths.size(): return hit
	for feature in world._features:
		if feature.kind != "bus_terminal" or feature.road != hit.road or hit.position.distance_to(feature.position) >= TERMINAL_CLEAR: continue
		var path: PackedVector2Array = paths[hit.road]
		var from_end: bool = path[-1].distance_to(feature.position) < 2.0
		var walked := 0.0
		for step in path.size() - 1:
			var a: Vector2 = path[path.size() - 1 - step] if from_end else path[step]
			var b: Vector2 = path[path.size() - 2 - step] if from_end else path[step + 1]
			var span := a.distance_to(b)
			if walked + span >= TERMINAL_CLEAR:
				var point := a.lerp(b, (TERMINAL_CLEAR - walked) / span)
				return {"position": point, "distance": 0.0, "road": hit.road, "tangent": (b - a).normalized()}
			walked += span
	return hit


## Stroke points lying on a terminal's apron are dropped beside the anchor that was moved clear of it.
func _in_terminal_zone(point: Vector2) -> bool:
	if world == null: return false
	for feature in world._features:
		if feature.kind == "bus_terminal" and blocking_rect(feature).has_point(feature.to_local(point)): return true
	return false


func _attach(hit_in: Dictionary, pressed_end: Dictionary, consumed: Array, joins: Array[Vector2]) -> Dictionary:
	var hit := _clear_of_terminals(hit_in)
	var at: Vector2 = hit.position
	var end := pressed_end
	if not end.is_empty() and consumed.has(end.position): end = {}
	if end.is_empty():
		var best := JOIN
		for candidate in free_ends:
			if candidate.road != hit.road: continue
			if consumed.has(candidate.position) or candidate.position.distance_to(at) > best: continue
			best = candidate.position.distance_to(at)
			end = candidate
	if not end.is_empty():
		consumed.append(end.position)
		return end.duplicate()
	var moved := false
	for join in joins:
		if join.distance_to(at) <= JOIN:
			at = join
			moved = true
			break
	if not moved:
		var node := _node_near(at, JOIN, hit.road)
		if not node.is_empty():
			at = node.position
			moved = true
	var tangent: Vector2 = hit.tangent
	if moved:
		var near := _road_hit(at)
		if not near.is_empty(): tangent = near.tangent
	joins.append(at)
	return {"kind": "join", "position": at, "tangent": tangent, "road": int(hit.get("road", -1))}


## Leaves a road at least at 45 degrees, otherwise in the drawn direction.
static func _departure(points: PackedVector2Array, tangent: Vector2) -> Vector2:
	var heading := (points[-1] - points[0]).normalized()
	for point in points:
		if point.distance_to(points[0]) >= BLEND:
			heading = (point - points[0]).normalized()
			break
	var normal := tangent.orthogonal()
	if normal.dot(heading) < 0: normal = -normal
	if heading.dot(normal) >= 0.707: return heading
	return (normal + tangent * signf(heading.dot(tangent))).normalized()


## Bends the stroke so a new piece leaves each anchor in its direction.
func blend_ends(points: PackedVector2Array, start: Dictionary, end: Dictionary) -> PackedVector2Array:
	if points.size() < 2: return points
	if not start.is_empty() and not end.is_empty() and Streams.length(points) < BLEND * 2:
		return _curve(points[0], start.direction, points[-1], -end.direction)
	var result := points
	if not start.is_empty(): result = _blend_start(result, start.direction)
	if not end.is_empty():
		result.reverse()
		result = _blend_start(result, end.direction)
		result.reverse()
	return result


static func _blend_start(points: PackedVector2Array, direction: Vector2) -> PackedVector2Array:
	var k := points.size() - 1
	for i in range(1, points.size()):
		if points[i].distance_to(points[0]) >= BLEND:
			k = i
			break
	var tangent := (points[mini(k + 1, points.size() - 1)] - points[k - 1]).normalized()
	if tangent.is_zero_approx(): tangent = (points[k] - points[0]).normalized()
	var result := _curve(points[0], direction, points[k], tangent)
	result.append_array(points.slice(k + 1))
	return result


static func _curve(a: Vector2, a_direction: Vector2, b: Vector2, b_direction: Vector2) -> PackedVector2Array:
	var reach := maxf(1, a.distance_to(b) * 0.45)
	var c1 := a + a_direction * reach
	var c2 := b - b_direction * reach
	var steps := maxi(2, ceili(a.distance_to(b) / 8))
	var result := PackedVector2Array()
	for i in steps + 1:
		var t := float(i) / steps
		var u := 1.0 - t
		result.append(a * u * u * u + c1 * 3 * u * u * t + c2 * 3 * u * t * t + b * t * t * t)
	return result


func _end_of(anchor: Dictionary) -> Vector2i:
	if anchor.get("kind") != "end": return Vector2i(-1, 0)
	for road in paths.size():
		var points: PackedVector2Array = paths[road]
		if points[0].is_equal_approx(points[-1]): continue
		if points[0].is_equal_approx(anchor.position): return Vector2i(road, 1)
		if points[-1].is_equal_approx(anchor.position): return Vector2i(road, 0)
	return Vector2i(-1, 0)


## The road a piece becomes once it continues the dead ends its start and end
## touch, and the stored roads it replaces. Shared by `commit` and `can_plan`.
func _join(piece: PackedVector2Array, start: Dictionary, end: Dictionary) -> Dictionary:
	var merged := piece.duplicate()
	var removed: Array[int] = []
	var flipped := false
	var from := _end_of(start)
	var to := _end_of(end)
	if from.x >= 0:
		var source: PackedVector2Array = paths[from.x].duplicate()
		if from.y == 1:
			source.reverse()
			flipped = true
		source.append_array(merged.slice(1))
		merged = source
		removed.append(from.x)
	if to.x >= 0:
		if to.x == from.x: merged[-1] = merged[0]
		else:
			var target: PackedVector2Array = paths[to.x].duplicate()
			if to.y == 0: target.reverse()
			merged.append_array(target.slice(1))
			removed.append(to.x)
	if flipped: merged.reverse()
	removed.sort()
	return {"points": merged, "removed": removed}


## Stores a new piece; continued dead ends merge into one road without a node.
func commit(piece: PackedVector2Array, start: Dictionary, end: Dictionary) -> void:
	var joined := _join(piece, start, end)
	var merged: PackedVector2Array = joined.points
	if merged.size() > MAX_POINTS:
		paths.append(piece)
		return
	var removed: Array[int] = joined.removed
	for i in range(removed.size() - 1, -1, -1): paths.remove_at(removed[i])
	paths.append(merged)


func crossing_snap(point: Vector2, radius: float) -> Dictionary:
	var best := radius
	var result: Dictionary = {}
	for feature in world._features:
		if feature.kind != "crossing" or (feature.road_connected and not feature.preview) or feature.crossing_suppressed or feature.attached_track == null: continue
		var axis: PackedVector2Array = feature.crossing_road_points()
		var at := Geometry2D.get_closest_point_to_segment(point, axis[0], axis[-1])
		if point.distance_to(at) <= best:
			best = point.distance_to(at)
			result = {"position": at, "feature": feature, "axis": axis}
	return result


func connect_crossings(points: PackedVector2Array, radius: float) -> PackedVector2Array:
	if points.size() < 2: return points
	var result := points.duplicate()
	var start := crossing_snap(result[0], radius)
	var end := crossing_snap(result[-1], radius)
	var start_exit_side := 0.0
	if not start.is_empty():
		var feature = start.feature
		var side := signf(feature.to_local(start.position).y)
		var along: float = (result[1] - result[0]).dot(feature.global_transform.y)
		if is_zero_approx(side): side = signf(along)
		result[0] = start.position
		var prefix := PackedVector2Array()
		if along * side >= 0:
			start_exit_side = side
			prefix.append(start.axis[0] if side > 0 else start.axis[-1])
			prefix.append(feature.global_position)
		else: prefix.append(start.axis[-1] if side > 0 else start.axis[0])
		prefix.append_array(result)
		result = prefix
	if not end.is_empty():
		var feature = end.feature
		var side := signf(feature.to_local(end.position).y)
		var along: float = (points[-1] - points[-2]).dot(feature.global_transform.y)
		if is_zero_approx(side): side = -signf(along)
		if not start.is_empty() and start.feature == feature and start_exit_side * side < 0:
			# A loop returning to the other approach includes the crossing only once.
			while result.size() > 3:
				var local: Vector2 = feature.to_local(result[-1])
				if absf(local.x) > radius or local.y * side >= 140: break
				result.resize(result.size() - 1)
			result.append(result[0])
		else:
			result[-1] = end.position
			if along * side <= 0:
				result.append(feature.global_position)
				result.append(end.axis[0] if side > 0 else end.axis[-1])
			else: result.append(end.axis[0] if side < 0 else end.axis[-1])
	var clean := PackedVector2Array()
	for point in result:
		if clean.is_empty() or clean[-1].distance_to(point) > 0.1: clean.append(point)
	return clean


func near_road(point: Vector2, margin := 0.0) -> bool:
	var reach := Art.SHOULDER * 0.5 + margin
	if network.near(point, reach): return true
	return not crossing_snap(point, reach).is_empty()


func footprint_blocked(node: Node2D, bounds: Rect2, indexed := false) -> bool:
	for feature in world._features:
		if feature.kind in ["bus_terminal", "playground", "garden", "observatory"] and feature != node and feature != node.get("host") and feature != world._feature_original and feature.overlaps(node, bounds): return true
	var area := bounds.grow(Art.WIDTH * 0.5 + 2)
	var corners := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y), area.position])
	if indexed:
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		for i in 4:
			var corner := node.to_global(corners[i])
			low = low.min(corner)
			high = high.max(corner)
		for id in network.candidates(low, high):
			if _segment_blocks_area(node, network.segments[id], area, corners): return true
		return false
	for segment in network.segments:
		if _segment_blocks_area(node, segment, area, corners): return true
	return false


static func _segment_blocks_area(node: Node2D, segment: Dictionary, area: Rect2, corners: PackedVector2Array) -> bool:
	var a: Vector2 = node.to_local(segment.a)
	var b: Vector2 = node.to_local(segment.b)
	if area.has_point(a) or area.has_point(b): return true
	for side in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[side], corners[side + 1]) != null: return true
	return false


static func overlaps(a: Vector2, b: Vector2, c: Vector2, d: Vector2, clearance := 2.0) -> bool:
	var span := a.distance_to(b)
	if span < 0.01 or c.distance_to(d) < 0.01: return false
	var along := (b - a) / span
	if absf(along.cross((d - c).normalized())) > 0.01: return false
	if absf(along.cross(c - a)) > clearance or absf(along.cross(d - a)) > clearance: return false
	var low := minf((c - a).dot(along), (d - a).dot(along))
	var high := maxf((c - a).dot(along), (d - a).dot(along))
	return minf(span, high) - maxf(0, low) > 2


static func shares_corridor(a: Vector2, b: Vector2, c: Vector2, d: Vector2, clearance: float) -> bool:
	var span := a.distance_to(b)
	if span < 0.01 or c.distance_to(d) < 0.01: return false
	var along := (b - a) / span
	if absf(along.dot((d - c).normalized())) < 0.866: return false
	var low := minf((c - a).dot(along), (d - a).dot(along))
	var high := maxf((c - a).dot(along), (d - a).dot(along))
	if minf(span, high) - maxf(0, low) <= 2: return false
	var mid := (a + b) * 0.5
	return Geometry2D.get_closest_point_to_segment(mid, c, d).distance_to(mid) < clearance


## A junction or seam within a bus stop's manoeuvre would make buses skip it, the same distance the stop itself keeps from one.
func _crowds_stop(anchor: Dictionary) -> bool:
	var kind: String = anchor.get("kind", "")
	if kind != "join" and kind != "end": return false
	for feature in world._features:
		if feature.kind not in ["bus_stop", "warehouse"] or feature.road < 0: continue
		var lane: Vector2 = feature.position + Vector2.from_angle(feature.rotation).orthogonal() * feature.SIDE
		if anchor.position.distance_to(lane) < (85.0 if kind == "join" else 40.0): return true
	return false


## The point count and length of the committed roads, worked out again only when `paths` changed.
func _committed_extent() -> void:
	if paths == _extent_paths: return
	_extent_paths = paths.duplicate()
	_extent_points = 0
	_extent_length = 0.0
	for path in paths:
		_extent_points += path.size()
		_extent_length += Streams.length(path)


func can_plan(pieces: Array) -> bool:
	_committed_extent()
	var total := _extent_points
	var length := _extent_length
	var segments: Array = []
	var buckets: Dictionary = {}
	if paths.size() + pieces.size() > MAX_PATHS: return false
	for piece_index in pieces.size():
		var piece: Dictionary = pieces[piece_index]
		var points: PackedVector2Array = piece.points
		total += points.size()
		length += Streams.length(points)
		if total > MAX_TOTAL_POINTS or length > MAX_LENGTH or _crowds_stop(piece.get("start", {})) or _crowds_stop(piece.get("end", {})) or not can_add(points): return false
		# The road this piece makes with the dead ends it continues must not double back on itself.
		if Geometry.folds_back(_join(points, piece.get("start", {}), piece.get("end", {})).points): return false
		# New pieces in this same gesture are obstacles too. Build only their
		# small spatial index, without deriving the entire traffic graph again.
		for i in points.size() - 1:
			var ids: Dictionary = {}
			for cell in Network.cells(points[i], points[i + 1]):
				for id in buckets.get(cell, []): ids[id] = true
			for id in ids:
				var other: Vector2i = segments[id]
				var path: PackedVector2Array = pieces[other.x].points
				if shares_corridor(points[i], points[i + 1], path[other.y], path[other.y + 1], Art.SHOULDER): return false
		for i in points.size() - 1:
			var id := segments.size()
			segments.append(Vector2i(piece_index, i))
			for cell in Network.cells(points[i], points[i + 1]):
				if not buckets.has(cell): buckets[cell] = []
				buckets[cell].append(id)
	return true


## The zone around a building or object that a road may not enter, in its own coordinates; no area when it has none.
static func blocking_rect(feature: Node2D) -> Rect2:
	if feature.kind == "lamp" or feature.kind == "snowman": return feature.FOOT.grow(Art.WIDTH * 0.5 + 2)
	if feature.kind in ["bus_stop", "warehouse"]:
		# The road the stop or warehouse stands beside is not in its way: only the building and its sides are.
		var margin := Art.WIDTH * 0.5 + 2
		var block: Rect2 = feature.BLOCK
		return Rect2(block.position.x - margin, block.position.y, block.size.x + margin * 2, block.size.y + margin)
	if feature.kind in ["parking", "fuel", "depot", "bus_terminal", "playground", "garden", "observatory"]: return feature.BLOCK.grow(Art.WIDTH * 0.5 + 2)
	if feature.is_house(): return feature.HouseArt.footprint(feature.kind).grow(Art.WIDTH * 0.5 + 2.01)
	return Rect2()


## Whether a point lies in a feature's no-road zone. The lane leading to a
## terminal's mouth is not part of it: a road may reach the end of the road
## the terminal belongs to, even when only a short stub of it is left.
static func _in_blocking_zone(feature: Node2D, point: Vector2, zone := Rect2()) -> bool:
	if not zone.has_area(): zone = blocking_rect(feature)
	var local := feature.to_local(point)
	if not zone.has_point(local): return false
	return not (feature.kind == "bus_terminal" and local.x < 3.0 and absf(local.y) <= Art.WIDTH)


static func _zone_polygon(node: Node2D, zone: Rect2) -> PackedVector2Array:
	var corners := PackedVector2Array([zone.position, Vector2(zone.end.x, zone.position.y), zone.end, Vector2(zone.position.x, zone.end.y)])
	var result := PackedVector2Array()
	for corner in corners: result.append(node.to_global(corner))
	return result


## The stations and features a stroke through `points` could reach, stations first, then features
## in their usual order. Each keeps the zone it blocks (in its own coordinates) and the world box
## that covers that zone, so the per-point tests run only where a stroke passes near them.
func _obstacles(points: PackedVector2Array) -> Array:
	var found: Array = []
	if points.is_empty(): return found
	var reach := Rect2(points[0], Vector2.ZERO)
	for point in points: reach = reach.expand(point)
	for station in world._all_stations():
		var area: Rect2 = station.bounds_rect().grow(Art.SHOULDER * 0.5)
		var box := _world_box(station, area)
		if box.intersects(reach, true): found.append({"node": station, "station": true, "zone": area, "tunnel": false, "box": box})
	for feature in world._features:
		var zone := blocking_rect(feature)
		var box := Rect2()
		var boxed := false
		if zone.has_area():
			box = _world_box(feature, zone)
			boxed = true
		var tunnel: bool = feature.kind == "tunnel"
		if tunnel:
			# The tunnel is near where its spine lies, measured in its own coordinates.
			var spine: PackedVector2Array = feature.spine()
			var local := Rect2(spine[0], Vector2.ZERO)
			for point in spine: local = local.expand(point)
			var spine_box := _world_box(feature, local.grow(Feature.HILL_HALF_WIDTH + Art.SHOULDER * 0.5 + 1.0))
			box = box.merge(spine_box) if boxed else spine_box
			boxed = true
		if boxed and box.intersects(reach, true): found.append({"node": feature, "station": false, "zone": zone, "tunnel": tunnel, "box": box})
	return found


## The obstacles whose box meets the stretch a-b.
static func _items_near(obstacles: Array, a: Vector2, b: Vector2) -> Array:
	var reach := Rect2(a, Vector2.ZERO).expand(b).grow(1.0)
	var found: Array = []
	for item in obstacles:
		if item.box.intersects(reach, true): found.append(item)
	return found


static func _world_box(node: Node2D, local: Rect2) -> Rect2:
	var corners := _zone_polygon(node, local)
	var box := Rect2(corners[0], Vector2.ZERO)
	for corner in corners: box = box.expand(corner)
	return box


## Everything that keeps the planned pieces from being built, so it can be shown.
func find_blockers(pieces: Array) -> Dictionary:
	var zones: Dictionary = {}
	var spots: Array[Vector2] = []
	var all_points := PackedVector2Array()
	for piece in pieces: all_points.append_array(piece.points)
	var obstacles := _obstacles(all_points)
	for piece in pieces:
		var points: PackedVector2Array = piece.points
		for anchor in [piece.get("start", {}), piece.get("end", {})]:
			if _crowds_stop(anchor): spots.append(anchor.position)
		for i in points.size() - 1:
			var near_items := _items_near(obstacles, points[i], points[i + 1])
			if near_items.is_empty(): continue
			var steps := maxi(1, ceili(points[i].distance_to(points[i + 1]) / 8))
			for step in steps + 1:
				var point := points[i].lerp(points[i + 1], float(step) / steps)
				for item in near_items:
					# A blocker already recorded keeps the same zone, so it need not be tested again.
					if zones.has(item.node): continue
					if item.station:
						if item.zone.has_point(item.node.to_local(point)): zones[item.node] = _zone_polygon(item.node, item.zone)
					elif item.zone.has_area() and _in_blocking_zone(item.node, point, item.zone): zones[item.node] = _zone_polygon(item.node, item.zone)
					elif item.tunnel and item.node._spine_distance(item.node.to_local(point)) < Feature.HILL_HALF_WIDTH + Art.SHOULDER * 0.5:
						if spots.is_empty() or spots[-1].distance_to(point) > 24: spots.append(point)
		for spot in rail_conflicts(points):
			if spots.is_empty() or spots[-1].distance_to(spot) > 24: spots.append(spot)
	return {"zones": zones.values(), "spots": spots}


## Shows the obstacles; with a duration they fade out by themselves.
func show_blockers(found: Dictionary, seconds := 0.0) -> void:
	blockers = found.zones
	blocker_spots.assign(found.spots)
	_blocker_token += 1
	var token := _blocker_token
	if seconds > 0.0 and has_blockers():
		get_tree().create_timer(seconds).timeout.connect(func():
			if token == _blocker_token: clear_blockers())
	queue_redraw()


func has_blockers() -> bool:
	return not blockers.is_empty() or not blocker_spots.is_empty()


func clear_blockers() -> void:
	if not has_blockers(): return
	blockers = []
	blocker_spots = []
	_blocker_token += 1
	queue_redraw()


func can_add(points: PackedVector2Array) -> bool:
	_committed_extent()
	var total := points.size() + _extent_points
	var length := Streams.length(points) + _extent_length
	if paths.size() >= MAX_PATHS or points.size() > MAX_POINTS or total > MAX_TOTAL_POINTS or length > MAX_LENGTH: return false
	var joins: Dictionary = {}
	if points.size() >= 2:
		for side in 2:
			var point := points[0] if side == 0 else points[-1]
			for id in network.candidates(point, point):
				var segment: Dictionary = network.segments[id]
				if segment.road >= paths.size() or Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b).distance_to(point) > 1: continue
				if not joins.has(segment.road): joins[segment.road] = [false, false]
				joins[segment.road][side] = true
	var leaves_corridor := false
	for point in points:
		if not network.near(point, Art.SHOULDER, -1, paths.size()):
			leaves_corridor = true
			break
	var self_buckets: Dictionary = {}
	var offsets: Array[float] = [0.0]
	for i in points.size() - 1: offsets.append(offsets[-1] + points[i].distance_to(points[i + 1]))
	var closed := points.size() > 2 and points[0].is_equal_approx(points[-1])
	if closed and offsets[-1] < PI * Art.SHOULDER: return false
	var obstacles := _obstacles(points)
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		for id in network.candidates(a, b):
			var segment: Dictionary = network.segments[id]
			# Preview is derived, not a committed obstacle to its own next frame.
			if segment.road < paths.size() and overlaps(a, b, segment.a, segment.b, Art.WIDTH): return false
			if segment.road < paths.size() and shares_corridor(a, b, segment.a, segment.b, Art.SHOULDER):
				var along := (offsets[i] + offsets[i + 1]) * 0.5
				var ends: Array = joins.get(segment.road, [false, false])
				if not leaves_corridor or not ((ends[0] and along <= BLEND * 1.5) or (ends[1] and offsets[-1] - along <= BLEND * 1.5)): return false
		var own_candidates: Dictionary = {}
		var cells := Network.cells(a, b)
		for cell in cells:
			for j in self_buckets.get(cell, []): own_candidates[j] = true
		for j in own_candidates:
			if overlaps(a, b, points[j], points[j + 1], Art.WIDTH): return false
			var separation: float = offsets[i] - offsets[j + 1]
			if closed: separation = minf(separation, offsets[-1] - separation)
			if separation > Art.SHOULDER and shares_corridor(a, b, points[j], points[j + 1], Art.SHOULDER): return false
			var crossing = Geometry2D.segment_intersects_segment(a, b, points[j], points[j + 1])
			if crossing != null:
				var loop: float = offsets[i] + a.distance_to(crossing) - offsets[j] - points[j].distance_to(crossing)
				if closed: loop = minf(loop, offsets[-1] - loop)
				if loop > 1 and loop < PI * Art.SHOULDER: return false
		for cell in cells:
			if not self_buckets.has(cell): self_buckets[cell] = []
			self_buckets[cell].append(i)
		var near_items := _items_near(obstacles, a, b)
		# Without an obstacle box on this stretch, none of its points can be blocked.
		if near_items.is_empty(): continue
		var steps := maxi(1, ceili(a.distance_to(b) / 8))
		for step in steps + 1:
			var point := a.lerp(b, float(step) / steps)
			for item in near_items:
				if item.station:
					if item.zone.has_point(item.node.to_local(point)): return false
				else:
					if item.zone.has_area() and _in_blocking_zone(item.node, point, item.zone): return false
					if item.tunnel and item.node._spine_distance(item.node.to_local(point)) < Feature.HILL_HALF_WIDTH + Art.SHOULDER * 0.5: return false
	return not conflicts_rail(points)


func conflicts_rail(points: PackedVector2Array) -> bool:
	return not rail_conflicts(points, true).is_empty()


## Where the road would lie on a railway bed; the first spot only when asked.
func rail_conflicts(points: PackedVector2Array, first_only := false) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	_ensure_rails()
	for i in points.size() - 1:
		var ids: Dictionary = {}
		for cell in Network.cells(points[i], points[i + 1]):
			for id in _rail_buckets.get(cell, []): ids[id] = true
		for id in ids:
			var rail: Dictionary = _rail_segments[id]
			if overlaps(points[i], points[i + 1], rail.a, rail.b, Track.BED_HALF + Art.SHOULDER * 0.5):
				spots.append((points[i] + points[i + 1]) * 0.5)
				if first_only: return spots
	return spots


func rail_overlaps(points: PackedVector2Array) -> bool:
	for feature in world._features:
		if feature.kind not in ["bus_terminal", "playground", "lamp", "garden", "snowman", "observatory"]: continue
		for i in points.size() - 1:
			if feature.blocks_segment(points[i], points[i + 1], 20): return true
	for i in points.size() - 1:
		for id in network.candidates(points[i], points[i + 1]):
			var road: Dictionary = network.segments[id]
			if overlaps(points[i], points[i + 1], road.a, road.b, Track.BED_HALF + Art.SHOULDER * 0.5): return true
	return false


func configure_bridge_rails(surfaces: Dictionary) -> void:
	_ensure_rails()
	BridgeProfile.use_rails(surfaces, _rail_segments, _rail_buckets)


func rail_segments() -> Array:
	_ensure_rails()
	return _rail_segments


func rail_buckets() -> Dictionary:
	_ensure_rails()
	return _rail_buckets


func rail_index() -> Dictionary:
	_ensure_rails()
	return {"segments": _rail_segments, "buckets": _rail_buckets}


static func rail_ids_at_index(index: Dictionary, point: Vector2) -> Array:
	var buckets = index.get("buckets")
	return buckets.get(Vector2i((point / Network.CELL).floor()), []) if buckets is Dictionary else []


func rail_segment_ids_at(point: Vector2) -> Array:
	return rail_ids_at_index(rail_index(), point)


func _ensure_rails() -> void:
	var signature: Array = []
	for track in world._tracks: signature.append([track, track.curve.get_baked_points(), track.global_transform])
	if signature == _rail_signature: return
	_rail_signature = signature
	_rail_segments.clear()
	_rail_buckets.clear()
	for track in world._tracks:
		var rail: PackedVector2Array = track.curve.get_baked_points()
		var offset := 0.0
		for i in rail.size() - 1:
			var a: Vector2 = track.to_global(rail[i])
			var b: Vector2 = track.to_global(rail[i + 1])
			var id := _rail_segments.size()
			_rail_segments.append({"a": a, "b": b, "track": track, "track_id": track.get_instance_id(), "offset": offset})
			offset += a.distance_to(b)
			for cell in Network.cells(a, b):
				if not _rail_buckets.has(cell): _rail_buckets[cell] = []
				_rail_buckets[cell].append(id)


func erase(from: Vector2, to: Vector2, radius: float) -> void:
	# A bus halfway round the loop still owns the road it must return to.
	for feature in world._features:
		if feature.kind == "bus_terminal" and feature.occupied() and feature.road >= 0:
			var path: PackedVector2Array = paths[feature.road]
			for i in path.size() - 1:
				if Geometry2D.segment_intersects_segment(from, to, path[i], path[i + 1]) != null: return
				for p in [path[i], path[i + 1], Geometry2D.get_closest_point_to_segment(from, path[i], path[i + 1]), Geometry2D.get_closest_point_to_segment(to, path[i], path[i + 1])]:
					if Geometry2D.get_closest_point_to_segment(p, from, to).distance_to(p) < radius: return
	var cut := PackedVector2Array()
	if from.distance_to(to) < 0.01:
		for i in 32: cut.append(from + Vector2.from_angle(TAU * i / 32.0) * radius)
	else: cut = Geometry2D.offset_polyline(PackedVector2Array([from, to]), radius, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)[0]
	var result: Array = []
	var total := 0
	for points in paths:
		for piece in Geometry2D.clip_polyline_with_polygon(points, cut):
			if piece.size() < 2 or Streams.length(piece) < 8: continue
			if piece.size() > MAX_POINTS: return
			total += piece.size()
			result.append(piece)
	if result.size() <= MAX_PATHS and total <= MAX_TOTAL_POINTS:
		replace(result)
		if not forest.is_empty():
			var kept: Array = []
			for points in forest:
				for piece in Geometry2D.clip_polyline_with_polygon(points, cut):
					if piece.size() >= 2 and Streams.length(piece) >= 8: kept.append(piece)
			set_forest(kept)


func _rebuild_crossings() -> void:
	for feature in world._features:
		if feature.kind == "crossing":
			feature.road_connected = false
			feature.crossing_suppressed = false
			feature.road_origin = Vector2.ZERO
			feature.preview = false
			feature.refresh()
	rail_crossings.clear()
	stream_ramp_conflicts.clear()
	var used := 0
	# Water changes whether an intersection is a crossing or a bridge, but
	# do not move the intersection. Reuse geometry while rechecking that rule.
	for contact in _crossing_contacts():
		used = _register_crossing(contact.track, contact.rail_at, contact.road, contact.road_at, contact.position, contact.tangent, used)
	# A rail ending just inside the road still touches its paved footprint.
	# Reuse that manual crossing instead of painting its old stub over the lanes.
	for feature in world._features:
		if feature.kind != "crossing" or feature.road_connected or feature.crossing_suppressed or feature.attached_track == null: continue
		var best := Art.WIDTH * 0.5 + 8
		var nearest: Dictionary = {}
		for id in network.candidates(feature.position, feature.position):
			var segment: Dictionary = network.segments[id]
			if absf((segment.b - segment.a).normalized().dot(feature.global_transform.x)) > 0.866: continue
			var at := Geometry2D.get_closest_point_to_segment(feature.position, segment.a, segment.b)
			if at.distance_to(feature.position) <= best:
				best = at.distance_to(feature.position)
				nearest = {"segment": segment, "position": at}
		if nearest.is_empty(): continue
		var segment: Dictionary = nearest.segment
		used = _register_crossing(feature.attached_track, feature.dock_offset, segment.road, segment.start + segment.a.distance_to(nearest.position), nearest.position, segment.b - segment.a, used, feature)
	while _crossing_nodes.size() > used: _crossing_nodes.pop_back().queue_free()


func _crossing_contacts() -> Array:
	var signature: Array = []
	for curve in network.curves: signature.append(curve.get_baked_points())
	var rails: Array = []
	for track in world._tracks: rails.append([track, track.curve.get_baked_points(), track.global_transform])
	if [signature, rails] == _contact_signature: return _contacts
	_contact_signature = [signature, rails]
	# A growing preview invalidates its own intersections, not every committed
	# road. Index-based reuse is allowed only for identical geometry and rails.
	var unchanged: Array[bool] = []
	for road in signature.size(): unchanged.append(rails == _contact_rails and road < _contact_paths.size() and signature[road] == _contact_paths[road])
	_contact_paths = signature.duplicate()
	_contact_rails = rails
	_contacts = _contacts.filter(func(contact): return contact.road < unchanged.size() and unchanged[contact.road])
	_ensure_rails()
	# Query the rail index from the fewer, coarser road segments rather than
	# querying the road index from every tiny baked rail segment.
	for segment in network.segments:
		if unchanged[segment.road]: continue
		for id in Network.query_buckets(_rail_buckets, segment.a, segment.b):
			var rail: Dictionary = _rail_segments[id]
			var at = Geometry2D.segment_intersects_segment(rail.a, rail.b, segment.a, segment.b)
			if at == null: continue
			_contacts.append({"track": rail.track, "rail_at": rail.offset + rail.a.distance_to(at), "road": segment.road, "road_at": segment.start + segment.a.distance_to(at), "position": at, "tangent": segment.b - segment.a})
	_contacts.sort_custom(func(a, b):
		if a.track != b.track: return world._tracks.find(a.track) < world._tracks.find(b.track)
		if a.rail_at != b.rail_at: return a.rail_at < b.rail_at
		return a.road < b.road)
	return _contacts


## A new level crossing may not cut the long, gentle ramp of a deck over a
## stream, nor lie on that deck: neither the rail deck and ramp on this track nor
## the road deck and ramp on this road. (Only crossings close to the water are
## turned into bridges; the deck itself reaches a little further.)
func _record_stream_ramp_conflict(track: Node2D, rail_at: float, road: int, road_at: float, at: Vector2, tangent: Vector2) -> void:
	for bridge in world._streams.bridges:
		if bridge.attached_track != track: continue
		var distance := absf(float(bridge.dock_offset) - rail_at)
		if track.closed: distance = minf(distance, track.length() - distance)
		if distance >= bridge.half_length + BridgeProfile.STREAM_RAIL_LEVEL_CLEAR: continue
		if not _rail_span_over_stream(track, float(bridge.dock_offset), float(bridge.half_length)): continue
		stream_ramp_conflicts.append(at)
		return
	if road < 0 or road >= network.curves.size(): return
	var curve: Curve2D = network.curves[road]
	var length := curve.get_baked_length()
	var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
	var rail_axis: Vector2 = track.global_transform.basis_xform(track.curve.sample_baked_with_rotation(rail_at).x).normalized()
	# The same angle-corrected rail footprint the 3D road keeps level.
	var level_half := 34.0 / maxf(0.15, absf(tangent.normalized().cross(rail_axis)))
	for bridge in bridges:
		if int(bridge.road) != road: continue
		var interval: Vector2 = bridge.interval
		var center := (interval.x + interval.y) * 0.5
		var half := (interval.y - interval.x) * 0.5
		var distance := absf(center - road_at)
		if closed: distance = minf(distance, length - distance)
		var room := distance - half - level_half
		if room >= BridgeProfile.STREAM_ROAD_LEVEL_CLEAR: continue
		if not _road_span_over_stream(curve, interval): continue
		stream_ramp_conflicts.append(at)
		return


## Whether a rail deck crosses only a stream along its whole span (the same
## reach as `BridgeProfile.rail_survey`): a lake keeps its own taller profile.
func _rail_span_over_stream(track: Node2D, center: float, half: float) -> bool:
	var length: float = track.length()
	var over_stream := false
	var steps := maxi(1, ceili(half * 2.0 / BridgeProfile.SAMPLE_STEP))
	for i in steps + 1:
		var offset := center - half + half * 2.0 * i / steps
		offset = fposmod(offset, length) if track.closed else clampf(offset, 0.0, length)
		var point: Vector2 = track.to_global(track.curve.sample_baked(offset))
		if world._streams.near_lake(point, BridgeProfile.DECK_HALF - 6.0): return false
		over_stream = over_stream or world._streams.near_stream(point, BridgeProfile.DECK_HALF)
	return over_stream


func _road_span_over_stream(curve: Curve2D, interval: Vector2) -> bool:
	var length := curve.get_baked_length()
	var over_stream := false
	var steps := maxi(1, ceili((interval.y - interval.x) / BridgeProfile.SAMPLE_STEP))
	for i in steps + 1:
		var point := curve.sample_baked(clampf(lerpf(interval.x, interval.y, float(i) / steps), 0.0, length))
		if world._streams.near_lake(point, BridgeProfile.ROAD_HALF - 6.0): return false
		over_stream = over_stream or world._streams.near_stream(point, BridgeProfile.ROAD_STREAM_REACH - BridgeProfile.STREAM_HALF)
	return over_stream


func _register_crossing(track: Node2D, rail_at: float, road: int, road_at: float, at: Vector2, tangent: Vector2, used: int, manual: Node2D = null) -> int:
	var same := rail_crossings.filter(func(crossing): return crossing.track == track and crossing.position.distance_to(at) < 4)
	if not same.is_empty():
		if not same[0].roads.any(func(port): return port.road == road and absf(port.offset - road_at) < 4):
			same[0].roads.append({"road": road, "offset": road_at})
			# A second road joining this crossing has its own stream deck to keep clear.
			if road < paths.size(): _record_stream_ramp_conflict(track, rail_at, road, road_at, at, tangent)
		var direction := tangent.normalized().rotated(-same[0].feature.global_rotation)
		if not same[0].feature.road_directions.any(func(axis): return absf(axis.dot(direction)) > 0.999): same[0].feature.road_directions.append(direction)
		return used
	var elevated: bool = world._streams.near_water(at, Track.BED_HALF + 18)
	for feature in world._features:
		if feature.kind != "bridge" or feature.attached_track != track: continue
		var distance := absf(feature.dock_offset - rail_at)
		if track.closed: distance = minf(distance, track.length() - distance)
		if distance < feature.half_length: elevated = true
	if elevated:
		_suppress_manual_crossing(track, rail_at)
		return used
	if road < paths.size(): _record_stream_ramp_conflict(track, rail_at, road, road_at, at, tangent)
	var crossing: Node2D = manual
	var best := Art.WIDTH * 0.5 + 8
	if crossing == null:
		for feature in world._features:
			if feature.kind != "crossing" or feature.attached_track != track or feature.road_connected: continue
			var distance := absf(feature.dock_offset - rail_at)
			if track.closed: distance = minf(distance, track.length() - distance)
			if distance <= best:
				best = distance
				crossing = feature
	if crossing == null:
		if used == _crossing_nodes.size():
			crossing = Feature.new()
			crossing.kind = "crossing"
			crossing.world = world
			crossing.automatic_crossing = true
			world.add_child(crossing)
			_crossing_nodes.append(crossing)
		crossing = _crossing_nodes[used]
		used += 1
		crossing.attached_track = track
		crossing.dock_offset = rail_at
		crossing.transform = track.global_transform * track.curve.sample_baked_with_rotation(rail_at)
	crossing.road_connected = true
	crossing.road_track_offset = rail_at
	crossing.road_origin = crossing.to_local(at)
	crossing.road_direction = tangent.normalized().rotated(-crossing.global_rotation)
	crossing.road_directions.assign([crossing.road_direction])
	crossing.preview = not preview.is_empty() or not world._streams.preview.is_empty()
	crossing.refresh()
	rail_crossings.append({"roads": [{"road": road, "offset": road_at}], "track": track, "track_offset": rail_at, "position": at, "feature": crossing})
	return used


func _suppress_manual_crossing(track: Node2D, offset: float) -> void:
	for feature in world._features:
		if feature.kind == "crossing" and feature.attached_track == track and absf(feature.dock_offset - offset) < 34:
			feature.crossing_suppressed = true
			feature.refresh()


## The drawing data of the committed roads for the network as it was last built.
func road_art_cache():
	if _art_cache == null: _art_cache = Art.build_cache(network, _network_paths.size(), _committed_junctions())
	return _art_cache


## Junctions of the committed roads alone: a preview stroke may add more to the network.
func _committed_junctions() -> Array:
	if network.curves.size() == _network_paths.size(): return network.junctions.duplicate()
	var committed := Network.new()
	committed.rebuild(_network_paths)
	return committed.junctions.duplicate()


func _draw() -> void:
	# Road surfaces, bridges and markings in one draw call.
	_canvas = BatchCanvas.new(self)
	_draw_into()
	_canvas.finish()
	_canvas = null


func _draw_into() -> void:
	Art.draw_roads(_canvas, network, bridges, world._season == "winter", road_art_cache())
	if not model.road_forest_active.is_empty(): ForestRoad.draw(_canvas, model.road_forest_active, world._season == "winter")
	if signs_shown:
		for at in sign_spots(): SignArt.draw_spot(_canvas, at)
	for mark in model.road_sign_marks: SignArt.draw_mark(_canvas, mark, world._season == "winter")
	if not preview_valid:
		for piece in preview:
			if piece.size() >= 2: Art.Stroke.ribbon(_canvas, piece, Art.WIDTH, Color(0.85, 0.35, 0.25, 0.65))
	_canvas.finish()
	for polygon in blockers:
		draw_colored_polygon(polygon, Color(0.9, 0.3, 0.22, 0.32))
		draw_polyline(polygon + PackedVector2Array([polygon[0]]), Color(0.9, 0.3, 0.22, 0.9), 4.0, true)
	for spot in blocker_spots:
		draw_circle(spot, 22.0, Color(0.9, 0.3, 0.22, 0.4))
		draw_arc(spot, 22.0, 0, TAU, 32, Color(0.9, 0.3, 0.22, 0.9), 4.0, true)
	if not ends_shown: return
	var drawing: bool = world._road_drawing
	for end in free_ends:
		var targeted := targeted_ends.any(func(other): return other.road == end.road and other.at_start == end.at_start)
		var radius := 25.0 if targeted else 20.0
		draw_arc(end.position, radius, 0, TAU, 40, Color("fffaf0", 1.0 if targeted or drawing else 0.85), 6.0 if targeted else 4.0, true)
		draw_circle(end.position, 9.0 if targeted else 6.0, Color("ffd76a"))
	for mark in join_marks:
		var best := 2.0
		var receiver: Curve2D
		var offset := 0.0
		for road in mini(paths.size(), network.curves.size()):
			var curve := network.curves[road]
			var at := curve.get_closest_offset(mark)
			var distance := curve.sample_baked(at).distance_to(mark)
			if distance <= best:
				receiver = curve
				offset = at
				best = distance
		if receiver != null: ConnectionHint.draw(self, receiver, offset, world._screen_radius(1), world._evening, Transform2D.IDENTITY, preview_valid)
		draw_arc(mark, 25.0, 0, TAU, 40, Color("fffaf0"), 6.0, true)
		draw_circle(mark, 9.0, Color("ffd76a"))
