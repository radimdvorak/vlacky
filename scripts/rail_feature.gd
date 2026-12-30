extends Node2D
const AudioSettings := preload("res://scripts/audio_settings.gd")
## Small open-ended scenery toys; all positions are part of the editable world.
const RailNetwork := preload("res://scripts/rail_network.gd")
const Track := preload("res://scripts/track.gd")
const HouseArt := preload("res://scripts/house_art.gd")
const StreamArt := preload("res://scripts/stream_art.gd")
const RoadArt := preload("res://scripts/road_art.gd")
const DrawBatch := preload("res://scripts/draw_batch.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const Christmas := preload("res://scripts/christmas.gd")
const SnowmanArt := preload("res://scripts/christmas_art.gd")
## Crossings whose 2D drawing was skipped while the window culled the 2D world (3D);
## the view calls `redraw_after_cull` on them when the map is shown again.
const CULLED_CROSSINGS := "rail_crossing_culled_draws"
var automatic_bridge := false
var stream_managed := false
var draw_legacy_water := true
var creates_water := true  # Compatibility for bridges saved before separate waterways.
var automatic_crossing := false
var road_connected := false
var road_direction := Vector2.DOWN
var road_origin := Vector2.ZERO
var road_track_offset := 0.0
var _branch_revision := -1
var _branches: Array[Dictionary] = []
var road_directions: Array[Vector2] = []
var crossing_suppressed := false
var world
var kind := "animal"
## Pennant colour of a bus stop (an index into the station flag colours), -1 until given.
var flag := -1:
	set(value):
		flag = value
		queue_redraw()
var attached_track: Node2D
var dock_offset := 0.0
## Half length along the track; both tunnel and bridge drawings follow its curve.
var half_length := 80.0
const TUNNEL_MIN_HALF := 50.0
const TUNNEL_MAX_HALF := 600.0
const HILL_HALF_WIDTH := 70.0
var preview := false
## A lamp standing in a socket of a playground: the host it follows and the socket number.
var host: Node2D
var socket := -1
var approaching := false
var reaction := 0.0
var barrier := 0.0
var _clock := 0.0
var _sound_clock := 0.0
var _canvas  # BatchCanvas while _draw() records crossing, bridge and tunnel art.
var _sound: AudioStreamPlayer
var _floor: Node2D


func _ready() -> void:
	# Placement probes are freed before they enter the tree; only a feature that really
	# lives in the world needs a player, so it is created here and owned as a child.
	_sound = AudioSettings.sfx_player()
	_sound.stream = preload("res://sounds/horn.wav") if kind == "tunnel" else preload("res://sounds/pop.wav")
	_sound.volume_db = -19
	_sound.pitch_scale = 0.75 if kind == "tunnel" else (1.7 if kind == "animal" else 0.8)
	add_child(_sound)
	# The hill hides wagons, payloads and older steam drifting over its footprint.
	z_index = 11 if kind == "tunnel" else 2
	if is_house():
		z_index = 3  # Facades/roofs cover the railway surface below them.
		set_process(false)
	if kind == "tunnel":
		# Entrance darkness belongs below the train; the hill and stone rim above it.
		_floor = Node2D.new()
		_floor.z_index = -8
		_floor.draw.connect(_draw_tunnel_floor.bind(_floor))
		add_child(_floor)
	elif kind == "bridge" and not automatic_bridge:
		_floor = Node2D.new()
		_floor.z_as_relative = false
		_floor.z_index = -2
		_floor.draw.connect(_draw_bridge_water.bind(_floor))
		add_child(_floor)
	elif kind == "crossing" and not automatic_crossing:
		_floor = Node2D.new()
		_floor.z_as_relative = false
		_floor.z_index = -1
		_floor.draw.connect(_draw_crossing_road.bind(_floor))
		add_child(_floor)


func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	if stream_managed or crossing_suppressed: return
	if preview:
		refresh()
		return
	if world != null and world.simulation_paused: return
	# Houses look the same every frame; season and evening changes redraw
	# them explicitly. Re-running their art per frame only cost CPU.
	if is_house(): return
	_clock += delta
	var was_reacting := reaction > 0
	reaction = maxf(0, reaction - delta)
	if kind == "tunnel":
		# Only crossings and bridges need train occupancy. A tunnel's echo is
		# driven by the horn, so walking every formation here does no useful work.
		if was_reacting: queue_redraw()
		return
	var was_approaching := approaching
	var was_barrier := barrier
	approaching = false
	var moving := false
	for train in world._trains:
		if attached_track == null or kind == "animal": continue
		# Occupancy window by train state, on either side of the crossing:
		# a stopped train (parked by the child, waiting at a station or in a
		# shed, held for editing/loading) keeps the plain 72 px window, so a
		# crossing beside it stays open as before. A train that is moving or
		# held by road traffic (speed limited to a standstill, but not
		# stopped) uses the angle-derived clearance, capped at 150 px for the
		# gate: below about 19 degrees a visual body overlap beside a held
		# train is accepted instead of a closed arc longer than a short loop
		# (which would never reopen). held_before keeps the uncapped
		# clearance: a train standing clear by it leaves this gate open, and
		# a train that cannot stand clear still approaches it (incoming)
		# while within 200 px, so gate and train limit agree.
		var occupied_window := 90.0
		if kind == "crossing":
			occupied_window = 72.0
			# A train held at a signal keeps the angle-aware window
			# (its body still reaches into an oblique road): the
			# approach demand is what opens the gates during the wait
			# (Train.approaches_road_crossing), and signal placement
			# refuses places this close to a shallow crossing instead.
			if not train.is_stopped():
				for direction in road_directions:
					occupied_window = maxf(occupied_window, minf(CrossingGeometry.train_clearance(direction) - 0.5, 150.0))
		var occupied := train_occupies(train, occupied_window)
		var incoming: bool = kind == "crossing" and not train.is_stopped() and train_incoming(train)
		approaching = approaching or occupied or incoming
		moving = moving or (occupied and not train.is_stopped())
	barrier = move_toward(barrier, 1.0 if approaching else 0.0, delta * 2.5)
	if kind == "bridge" and approaching and moving:
		_sound_clock -= delta
		if _sound_clock <= 0:
			_sound_clock = 0.28
			_sound.play()
	# A crossing changes only while its light blinks or its arms move.
	if kind == "crossing":
		if approaching or was_approaching or barrier != was_barrier: queue_redraw()
	elif kind != "bridge": refresh()


## A hand-placed gate may be offset from the road that later connected to it.
## Use the same rail contact as RoadTraffic for both the gate and its branches.
func _rail_contact() -> float:
	return road_track_offset if road_connected else dock_offset


## A switch can start a branch inside the road without itself crossing the
## centreline. Only real ports on this pass count, never nearby loose ends.
## The gate, traffic and Free Drive cuts all read the same list. Road edits
## refresh the feature, while switch edits advance the rail network revision.
func crossing_branches() -> Array[Dictionary]:
	if _branch_revision == RailNetwork.revision: return _branches
	_branch_revision = RailNetwork.revision
	_branches.clear()
	if kind != "crossing" or world._switches.is_empty(): return _branches
	var center := global_transform * road_origin
	var directions: Array = road_directions if not road_directions.is_empty() else [road_direction]
	for junction in world._switches:
		if not junction.active: continue
		var gap := INF
		for port in junction.ports:
			if port.track != attached_track: continue
			var distance := absf(port.offset - _rail_contact())
			if attached_track.closed: distance = minf(distance, attached_track.length() - distance)
			gap = minf(gap, distance)
		if gap == INF: continue
		for local: Vector2 in directions:
			var side := local.rotated(global_rotation).normalized().orthogonal()
			if absf((junction.global_position - center).dot(side)) > RoadArt.WIDTH * 0.5: continue
			if gap > RoadArt.WIDTH * 0.5 / CrossingGeometry.sine(local) + 1.0: continue
			for port in junction.ports:
				if port.track == attached_track or not is_instance_valid(port.track) or port.track.closed: continue
				if minf(port.offset, port.track.length() - port.offset) > 0.1: continue
				# Cut at the endpoint, but query the route just inside the branch.
				_branches.append({"track": port.track, "offset": port.offset, "local": local,
					"track_offset": clampf(port.offset + port.direction, 0.0, port.track.length())})
	return _branches


func train_occupies(train: Node2D, window: float) -> bool:
	return occupied_at(train.car_locations(), window)


## The same for wagons at `locations` (Train.car_locations), so one list serves several crossings.
func occupied_at(locations: Array, window: float) -> bool:
	var branches := crossing_branches()
	for at in locations:
		if at.track == attached_track:
			var distance := absf(at.offset - _rail_contact())
			if attached_track.closed: distance = minf(distance, attached_track.length() - distance)
			if distance < window: return true
		else:
			for branch in branches:
				if at.track == branch.track and absf(at.offset - branch.track_offset) < window: return true
	return false


func train_incoming(train: Node2D) -> bool:
	if train.approaches_road_crossing(self, attached_track, _rail_contact()): return true
	for branch in crossing_branches():
		if train.approaches_road_crossing(self, branch.track, branch.track_offset): return true
	return false


func refresh() -> void:
	_branch_revision = -1
	queue_redraw()
	if _floor != null: _floor.queue_redraw()

## One up-to-date redraw of a crossing whose drawing was skipped in 3D.
func redraw_after_cull() -> void:
	remove_from_group(CULLED_CROSSINGS)
	queue_redraw()


func is_house() -> bool:
	return kind in HouseArt.KINDS

func can_rotate() -> bool: return is_house()
func art_bounds() -> Rect2: return HouseArt.bounds(kind)
func placement_footprint() -> Rect2: return HouseArt.footprint(kind)


func house_hit(point: Vector2) -> bool:
	return is_house() and HouseArt.bounds(kind).has_point(to_local(point))


## The spot a resident stops at after stepping out, in the house's frame.
const EXIT := Vector2(0, 62)
## 0: nothing; 1: a carried character may go in; 2: it hovers over the house.
var door_hint := 0


## The character waiting indoors, or null. A house holds one.
func resident() -> Node2D:
	for item in get_children():
		if "play_slot" in item and item.play_slot == "home": return item
	return null


## Foot of the front door, where residents walk in and appear.
func door_local() -> Vector2:
	var door := HouseArt.door(kind)
	return Vector2(door.get_center().x, door.end.y - 2.0)


func door_global() -> Vector2: return to_global(door_local())
func exit_global() -> Vector2: return to_global(EXIT)


## The carried character walks the last steps to the door and disappears inside.
## `by_child`: see the pause contract in Cargo.
func enter(item, by_child := false) -> void:
	item.place(self, to_local(item.global_position), false)
	item.play_slot = "home"
	item.home = self
	item.walk_to(door_local(), 0.45, func() -> void:
		if is_instance_valid(item) and item.inside():
			item.hide()
			if world != null: world.world_state.notify_edited(), by_child)
	set_door_hint(0)
	queue_redraw()


## The resident steps out of the door and stops in front of the house; only the
## child lets one out, so the steps finish even during pause.
func release_resident(walk := true) -> bool:
	var item = resident()
	if item == null: return false
	var layer: Node2D = world._cargo_layer
	item.play_slot = ""
	item.show()
	item.place(layer, layer.to_local(door_global()), false)
	if walk: item.walk_to(layer.to_local(exit_global()), 0.9, Callable(), true)
	else: item.position = layer.to_local(exit_global())
	queue_redraw()
	return true


## Deleting a house leaves its resident standing on the meadow.
func release_passengers() -> void:
	var item = resident()
	release_resident(false)
	# Every figure that calls this house its home loses it now.
	if world != null:
		for other in world._cargo:
			if other != item and other.home == self: other.home = null
	if item != null: item.home = null


func set_door_hint(value: int) -> void:
	if door_hint == value: return
	door_hint = value
	queue_redraw()


func _car_location(train, index: int) -> Dictionary:
	return train.car_locations()[index]


func barrier_arm(side: int, direction := Vector2.ZERO) -> Vector2:
	# Project a raised arm into screen-up, independent of the track's rotation.
	var angle := (1.0 - barrier) * PI * 0.5
	var axis := road_direction if direction == Vector2.ZERO else direction
	return CrossingGeometry.arm(axis) * side * cos(angle) + Vector2.UP.rotated(-global_rotation) * 90 * sin(angle)


func crossing_post(side: int, direction := Vector2.ZERO) -> Vector2:
	var axis := road_direction if direction == Vector2.ZERO else direction
	return CrossingGeometry.post(road_origin, axis, side)


func crossing_road_points() -> PackedVector2Array:
	return PackedVector2Array([to_global(Vector2(0, -140)), global_position, to_global(Vector2(0, 140))])


func _draw_crossing_road(floor: Node2D) -> void:
	var canvas := BatchCanvas.new(floor)
	_draw_crossing_road_into(canvas, floor)
	canvas.finish()


func _draw_crossing_road_into(canvas, floor: Node2D) -> void:
	if road_connected or crossing_suppressed: return
	RoadArt.draw_strip(canvas, PackedVector2Array([Vector2(0, -140), Vector2.ZERO, Vector2(0, 140)]), world._season == "winter")

func _draw_barriers(direction := Vector2.ZERO) -> void:
	for side in [-1, 1]:
		var post := crossing_post(side, direction)
		var arm := barrier_arm(side, direction)
		_canvas.draw_line(post, post + arm, Color("f7ecda"), 8, true)
		for i in range(0, 5, 2): _canvas.draw_line(post + arm * i / 5.0, post + arm * (i + 1) / 5.0, Color("c46b4c"), 8, true)
		_canvas.draw_circle(post, 10, Color("7e705a"))
		_canvas.draw_circle(post + Vector2(0, -15), 6, Color("e46d4e") if approaching and sin(_clock * 8) > 0 else Color("ad9a70"))


func covers(point: Vector2) -> bool:
	if kind != "tunnel" or preview or not is_visible_in_tree(): return false
	var local := to_local(point)
	var points := spine()
	# The hill is cut flat at both portals; anything in front of a mouth stays outside.
	if (local - points[0]).dot(points[0] - points[1]) > 0 or (local - points[-1]).dot(points[-1] - points[-2]) > 0: return false
	return _spine_distance(local) <= HILL_HALF_WIDTH * 0.85


func bridge_covers(point: Vector2) -> bool:
	if kind != "bridge" or stream_managed or not is_instance_valid(attached_track): return false
	if global_position.distance_squared_to(point) > pow(half_length + 64, 2): return false
	var at: float = attached_track.curve.get_closest_offset(attached_track.to_local(point))
	var distance := absf(at - dock_offset)
	if attached_track.closed: distance = minf(distance, attached_track.length() - distance)
	return distance <= half_length and attached_track.to_global(attached_track.curve.sample_baked(at)).distance_to(point) <= 35


## Local centreline of the tunnel between its two mouths.
func spine() -> PackedVector2Array:
	var points := PackedVector2Array()
	var track = attached_track
	if track == null or not is_instance_valid(track) or track.curve.get_baked_length() < 1.0:
		for i in 9: points.append(Vector2(lerpf(-half_length, half_length, i / 8.0), 0))
		return points
	var length: float = track.curve.get_baked_length()
	var steps := maxi(4, ceili(half_length * 2.0 / 10.0))
	for i in steps + 1:
		var offset := dock_offset + lerpf(-half_length, half_length, float(i) / steps)
		offset = fposmod(offset, length) if track.closed else clampf(offset, 0.0, length)
		var point := to_local(track.to_global(track.curve.sample_baked(offset)))
		if points.is_empty() or point.distance_to(points[-1]) > 0.5: points.append(point)
	if points.size() < 2: points.append(points[0] + Vector2.RIGHT)
	return points


## Mouth position and outward direction for side -1 (start) or 1 (end), in global space.
func mouth(side: int) -> Dictionary:
	var points := spine()
	var at: Vector2 = points[-1] if side > 0 else points[0]
	var inner: Vector2 = points[-2] if side > 0 else points[1]
	return {"position": to_global(at), "direction": (to_global(at) - to_global(inner)).normalized()}


func _spine_distance(local: Vector2) -> float:
	var points := spine()
	var best := INF
	for i in points.size() - 1:
		best = minf(best, local.distance_to(Geometry2D.get_closest_point_to_segment(local, points[i], points[i + 1])))
	return best


func react_to_horn(point: Vector2) -> void:
	if preview or not is_visible_in_tree(): return
	if kind == "animal" and position.distance_to(point) < 350:
		reaction = 1.4
		_sound.play()
	elif kind == "tunnel" and _spine_distance(to_local(point)) < 180:
		var echo := create_tween()
		echo.tween_interval(0.25)
		echo.tween_callback(func():
			if is_visible_in_tree():
				reaction = 0.7
				_sound.play())


func rebind(tracks: Array) -> void:
	if is_house(): return
	if kind == "animal": return
	if attached_track != null and attached_track in tracks:
		dock_offset = attached_track.curve.get_closest_offset(position)
		if attached_track.curve.sample_baked(dock_offset).distance_to(position) <= 4: return
	var previous = attached_track
	attached_track = null
	for track in tracks:
		if previous != null and track != previous and previous not in track.sources: continue
		var offset: float = track.curve.get_closest_offset(position)
		if track.curve.sample_baked(offset).distance_to(position) < 4:
			attached_track = track
			dock_offset = offset
			break


## Live state of the Christmas snowman beside this feature: a tap leans it and lifts its hat.
## Not saved; it only moves while the tween runs.
var snow_sway := 0.0:
	set(value):
		snow_sway = value
		queue_redraw()
var snow_hop := 0.0:
	set(value):
		snow_hop = value
		queue_redraw()


## The snowman's feet in this feature's frame, or Vector2.INF when the kind has none.
func snowman_local() -> Vector2:
	return Christmas.snowman_spot(kind)


## Whether the snowman stands here and shows now (Christmas mode on in winter).
func has_snowman() -> bool:
	return world != null and world.christmas_active() and snowman_local() != Vector2.INF


## A tap on the snowman's feet, in world coordinates.
func snowman_hit(point: Vector2) -> bool:
	return has_snowman() and to_local(point).distance_to(snowman_local()) <= Christmas.SNOWMAN_TAP_RADIUS


func draw_snowman(canvas) -> void:
	if has_snowman(): SnowmanArt.snowman(canvas, snowman_local(), snow_sway, snow_hop)


## Leans the snowman once and lifts its hat; the sway fades out by the end.
func wobble_snowman() -> void:
	var tween := create_tween()
	tween.tween_method(_wobble_at, 0.0, 1.0, 1.1)


func _wobble_at(t: float) -> void:
	snow_sway = sin(t * TAU * 2.0) * (1.0 - t) * 0.13
	snow_hop = 7.0 * sin(clampf(t * 2.0, 0.0, 1.0) * PI) * (1.0 - t)


## An open doorway with the resident's head when someone is home, and a soft ring
## around the door while a character is carried that could go in.
func _draw_door_cues() -> void:
	var door := HouseArt.door(kind)
	var who = resident()
	if who != null:
		draw_rect(door.grow(-0.5), Color("4a3b2e"))
		var tint: Color = who.person_color if who.character_kind == "person" else Color("e8d3b0")
		var center := door.get_center()
		draw_circle(center + Vector2(0, -door.size.y * 0.12), minf(4.6, door.size.x * 0.3), tint.lightened(0.18))
		draw_rect(Rect2(center.x - door.size.x * 0.32, center.y + door.size.y * 0.06, door.size.x * 0.64, door.size.y * 0.44), tint)
	if door_hint > 0:
		var strong := door_hint > 1
		var at := door.get_center()
		draw_circle(at, 25.0 if strong else 21.0, Color(1, 0.94, 0.7, 0.34 if strong else 0.18))
		draw_arc(at, 25.0 if strong else 21.0, 0.0, TAU, 32, Color("c48a32", 1.0 if strong else 0.6), 3.0 if strong else 2.0, true)


func _draw() -> void:
	if crossing_suppressed: return
	if kind == "crossing":
		# In 3D the arms and lights keep moving (RoadTraffic and WorldView read
		# them) but the window culls their 2D drawing: skip it until the map returns.
		if CrossingGeometry.skip_culled_draws and get_viewport().canvas_cull_mask & visibility_layer == 0:
			CrossingGeometry.skipped_draws += 1
			add_to_group(CULLED_CROSSINGS)
			return
		CrossingGeometry.drawn += 1
	if is_house():
		# Let the actual terrain show through, including painted surface boundaries.
		var canvas := BatchCanvas.new(self)
		HouseArt.draw_house(canvas, kind, Color.TRANSPARENT, world._season == "winter", world._evening, HouseArt.variant(position), world.christmas_active())
		draw_snowman(canvas)
		canvas.finish()
		_draw_door_cues()
		return
	_canvas = BatchCanvas.new(self)
	match kind:
		"animal":
			var hop := -absf(sin(reaction * TAU * 2)) * 18 if reaction > 0 else sin(_clock * 1.5) * 1.5
			draw_circle(Vector2(3, 13), 16, Color(0, 0, 0, 0.12))
			draw_set_transform(Vector2(0, hop))
			draw_circle(Vector2(0, 2), 17, Color("eee0bd"))
			draw_line(Vector2(-8, -7), Vector2(-12, -30), Color("eee0bd"), 10, true)
			draw_line(Vector2(8, -7), Vector2(12, -30), Color("eee0bd"), 10, true)
			for x in [-7, 7]: draw_circle(Vector2(x, -2), 2.2, Color("665647"))
			draw_circle(Vector2(0, 5), 3, Color("ce958a"))
		"crossing":
			if road_connected:
				for direction in road_directions: _draw_barriers(direction)
			else: _draw_barriers()
		"bridge":
			if not stream_managed: _draw_bridge()
		"tunnel":
			_draw_tunnel()
	# Crossing arms, bridges and tunnels: one draw call per feature.
	_canvas.finish()
	_canvas = null


func _bridge_sample(offset: float) -> Transform2D:
	if not is_instance_valid(attached_track) or attached_track.length() < 1.0:
		return Transform2D(0, Vector2(offset - dock_offset, 0))
	var length: float = attached_track.length()
	offset = fposmod(offset, length) if attached_track.closed else clampf(offset, 0, length)
	return global_transform.affine_inverse() * attached_track.global_transform * attached_track.curve.sample_baked_with_rotation(offset)


func bridge_water_points() -> PackedVector2Array:
	var river := PackedVector2Array()
	for i in 33:
		var y := lerpf(-155, 155, i / 32.0)
		river.append(Vector2(sin(y * 0.018) * 8, y))
	return river


func _draw_bridge_water(floor: Node2D) -> void:
	var canvas := BatchCanvas.new(floor)
	_draw_bridge_water_into(canvas, floor)
	canvas.finish()


func _draw_bridge_water_into(canvas, floor: Node2D) -> void:
	if automatic_bridge or not creates_water or not draw_legacy_water: return
	var winter: bool = world._season == "winter"
	var river := bridge_water_points()
	StreamArt.bank(canvas, river, winter)
	StreamArt.water(canvas, river, winter)
	for side in [-1, 1]:
		for i in 3:
			var y: float = side * (60.0 + i * 30.0)
			canvas.draw_polyline(PackedVector2Array([Vector2(-6, y - 7), Vector2(-3, y), Vector2(-4, y + 7)]), Color("bbd5d7"), 2, true)

func _draw_bridge() -> void:
	var start := dock_offset - half_length
	var end := dock_offset + half_length
	var cyclic: bool = is_instance_valid(attached_track) and attached_track.closed
	if is_instance_valid(attached_track) and not cyclic:
		start = maxf(0, start)
		end = minf(attached_track.length(), end)
	var span := end - start
	if span < 1.0: return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var rail_left := PackedVector2Array()
	var rail_right := PackedVector2Array()
	var colors := PackedColorArray()
	var winter: bool = world._season == "winter"
	var deck_colors := PackedColorArray()
	var steps := maxi(4, ceili(span / 5.0))
	var ramp := minf(32, span * 0.4)
	for i in steps + 1:
		var distance := span * i / steps
		var at := _bridge_sample(start + distance)
		var normal := at.y.normalized()
		var blend := smoothstep(0, ramp, minf(distance, span - distance))
		var width := lerpf(Track.BED_HALF, 34, blend)
		left.append(at.origin + normal * width)
		right.append(at.origin - normal * width)
		rail_left.append(at.origin + normal * Track.RAIL_GAP)
		rail_right.append(at.origin - normal * Track.RAIL_GAP)
		colors.append(Color(0.91, 0.94, 0.89, blend) if winter else Color(0.87, 0.78, 0.58, blend))
		deck_colors.append(Track.BED_COLOR.lerp(Color("ad8f65"), blend))
	# Short strips stay drawable even on a tight bend or across the loop seam.
	var deck := DrawBatch.new()
	for i in steps:
		deck.polygon(PackedVector2Array([left[i], left[i + 1], right[i + 1], right[i]]), PackedColorArray([deck_colors[i], deck_colors[i + 1], deck_colors[i + 1], deck_colors[i]]))
	deck.paint(_canvas)
	var planks := PackedVector2Array()
	var plank_colors := PackedColorArray()
	for i in range(1, ceili(span / 16.0)):
		var distance := i * 16.0
		var at := _bridge_sample(start + distance)
		var blend := smoothstep(0, ramp, minf(distance, span - distance))
		var normal := at.y.normalized()
		var width := lerpf(Track.BED_HALF, 32, blend)
		planks.append_array(PackedVector2Array([at.origin - normal * width, at.origin + normal * width]))
		plank_colors.append(Color(0.84, 0.74, 0.55, blend))
	if not planks.is_empty(): _canvas.draw_multiline_colors(planks, plank_colors, 3, true)
	# Match the existing sleepers' phase, gauge, color and tangent at both joins.
	var length: float = attached_track.length() if is_instance_valid(attached_track) else maxf(end, 1)
	var first_lap := floori(start / length) if cyclic else 0
	var last_lap := floori(end / length) if cyclic else 0
	var sleepers := PackedVector2Array()
	for lap in range(first_lap, last_lap + 1):
		var low := maxf(0, start - lap * length) if cyclic else start
		var high := minf(length, end - lap * length) if cyclic else end
		var sleeper := ceilf((low - Track.SLEEPER_STEP * 0.5) / Track.SLEEPER_STEP) * Track.SLEEPER_STEP + Track.SLEEPER_STEP * 0.5
		while sleeper <= high:
			var at := _bridge_sample(sleeper)
			var normal := at.y.normalized()
			sleepers.append_array(PackedVector2Array([at.origin - normal * Track.SLEEPER_HALF, at.origin + normal * Track.SLEEPER_HALF]))
			sleeper += Track.SLEEPER_STEP
	if not sleepers.is_empty(): _canvas.draw_multiline(sleepers, Track.SLEEPER_COLOR, 6)
	_canvas.draw_polyline(rail_left, Track.RAIL_COLOR, 3, true)
	_canvas.draw_polyline(rail_right, Track.RAIL_COLOR, 3, true)
	# Railings fan out from the ballast edge and follow the same curve as the rails.
	_canvas.draw_polyline_colors(left, colors, 5, true)
	_canvas.draw_polyline_colors(right, colors, 5, true)
	var posts := DrawBatch.new()
	for i in range(1, ceili(span / 24.0)):
		var distance := i * 24.0
		var at := _bridge_sample(start + distance)
		var blend := smoothstep(0, ramp, minf(distance, span - distance))
		var normal := at.y.normalized()
		var width := lerpf(Track.BED_HALF, 34, blend)
		for side in [-1, 1]:
			var post: Vector2 = at.origin + normal * width * side
			posts.circle(post, 4, Color(0.69, 0.55, 0.37, blend))
			posts.circle(post + Vector2(-1, -1), 2.5, Color(0.94, 0.96, 0.92, blend) if winter else Color(0.94, 0.85, 0.66, blend))
	posts.paint(_canvas)


func _draw_tunnel() -> void:
	var points := spine()
	var span := 0.0
	for i in points.size() - 1: span += points[i].distance_to(points[i + 1])
	# Grassy hill: contour layers become narrower and shorter towards the ridge.
	# The base meets the portals narrow; upper layers are rounded lenses along the ridge.
	var palette: Array[Color] = world.Appearance.palette(world._season)
	var layers := [[0.0, HILL_HALF_WIDTH, palette[2]], [14.0, 52.0, palette[2].darkened(0.05)], [30.0, 36.0, palette[2].darkened(0.1)], [46.0, 20.0, palette[2].lightened(0.02)]]
	# A soft lower-right shadow lifts the hill out of the meadow.
	var shadow := PackedVector2Array()
	for point in points: shadow.append(point + Vector2(4, 6).rotated(-global_rotation))
	_draw_ribbon(shadow, HILL_HALF_WIDTH, true, Color(0.28, 0.4, 0.2, 0.18))
	for layer in layers:
		var inset: float = minf(layer[0], span * 0.5 - 8.0)
		_draw_ribbon(_trim(points, inset), layer[1], layer[0] == 0.0, layer[2])
	# Bushes and grass tufts sit on the slopes so the hill reads as landscape, not a cap.
	var count := maxi(2, int(span / 55.0))
	var grass := PackedVector2Array()
	for i in count:
		var t := (i + 0.5) / count
		var at: Dictionary = _along(points, t * span)
		var normal: Vector2 = at.direction.orthogonal()
		var side := 1.0 if i % 2 == 0 else -1.0
		var bush: Vector2 = at.position + normal * side * (30.0 + 10.0 * ((i * 7) % 3))
		_canvas.draw_circle(bush + Vector2(3, 4), 11, Color(0.2, 0.3, 0.15, 0.18))
		_canvas.draw_circle(bush, 11, palette[4])
		_canvas.draw_circle(bush + Vector2(-3, -3), 6, palette[5])
		var tuft: Vector2 = at.position - normal * side * 18.0
		for lean in [-1, 1]:
			grass.append(tuft)
			grass.append(tuft + Vector2(lean * 4, -7))
	if not grass.is_empty(): _canvas.draw_multiline(grass, palette[1], 2, true)
	for side in [-1, 1]:
		var at: Vector2 = points[-1] if side > 0 else points[0]
		var inner: Vector2 = points[-2] if side > 0 else points[1]
		var out := (at - inner).normalized()
		var across := out.orthogonal()
		# Wing walls flank the cutting in front of the portal, beside the train.
		for bank in [-1, 1]:
			var wall := PackedVector2Array([at + across * bank * 30, at + across * bank * 30 + out * 22 + across * bank * 10, at + across * bank * 36 + out * 22 + across * bank * 10, at + across * bank * 36])
			_canvas.draw_colored_polygon(wall, Color("b8ad91"))
		# Stone headwall across the line; trains disappear beneath it.
		var seams := PackedVector2Array()
		for i in 7:
			var a := at + across * lerpf(-36, 36, i / 7.0)
			var b := at + across * lerpf(-36, 36, (i + 1) / 7.0)
			var stone := PackedVector2Array([a, b, b - out * 11, a - out * 11])
			_canvas.draw_colored_polygon(stone, Color("d4c8a8") if i % 2 == 0 else Color("c4b896"))
			seams.append(a)
			seams.append(a - out * 11)
		_canvas.draw_multiline(seams, Color("a2977c"), 1, true)
		_canvas.draw_line(at + across * 36, at - across * 36, Color("f0f3eb") if world._season == "winter" else Color("e4dabd"), 4 if world._season == "winter" else 2, true)
		if reaction > 0:
			_canvas.draw_arc(at, 30 + reaction * 18, out.angle() - PI * 0.5, out.angle() + PI * 0.5, 24, Color(0.95, 0.87, 0.65, reaction * 0.5), 2, true)


func _draw_ribbon(points: PackedVector2Array, width: float, base: bool, color: Color) -> void:
	var distances: Array[float] = [0.0]
	for i in points.size() - 1: distances.append(distances[-1] + points[i].distance_to(points[i + 1]))
	var span: float = maxf(distances[-1], 1.0)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in points.size():
		var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var d: float = distances[i]
		var w: float
		if base: w = lerpf(44.0, width, smoothstep(0.0, 55.0, minf(d, span - d))) + 2.0 * sin(d * 0.045)
		else: w = width * sqrt(maxf(sin(PI * d / span), 0.0))
		left.append(points[i] + tangent.orthogonal() * w)
		right.append(points[i] - tangent.orthogonal() * w)
	right.reverse()
	var outline := left + right
	if not Geometry2D.triangulate_polygon(outline).is_empty():
		_canvas.draw_colored_polygon(outline, color)
		return
	# Very tight curves can fold the outline; a clipped offset stays drawable.
	for polygon in Geometry2D.offset_polyline(points, width * (0.75 if base else 0.6), Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT if base else Geometry2D.END_ROUND):
		_canvas.draw_colored_polygon(polygon, color)


func _trim(points: PackedVector2Array, inset: float) -> PackedVector2Array:
	if inset <= 0: return points
	var span := 0.0
	for i in points.size() - 1: span += points[i].distance_to(points[i + 1])
	var result := PackedVector2Array()
	var steps := maxi(2, points.size())
	for i in steps + 1: result.append(_along(points, lerpf(inset, span - inset, float(i) / steps)).position)
	return result


func _along(points: PackedVector2Array, distance: float) -> Dictionary:
	for i in points.size() - 1:
		var segment := points[i].distance_to(points[i + 1])
		if distance <= segment or i == points.size() - 2:
			var direction := (points[i + 1] - points[i]).normalized()
			return {"position": points[i] + direction * clampf(distance, 0.0, segment), "direction": direction}
		distance -= segment
	return {"position": points[0], "direction": Vector2.RIGHT}


func _ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	draw_colored_polygon(_ellipse_points(center, radius), color)


func _ellipse_points(center: Vector2, radius: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 40: points.append(center + Vector2.from_angle(i * TAU / 40) * radius)
	return points


func _draw_tunnel_floor(floor: Node2D) -> void:
	var canvas := BatchCanvas.new(floor)
	_draw_tunnel_floor_into(canvas, floor)
	canvas.finish()


func _draw_tunnel_floor_into(canvas, floor: Node2D) -> void:
	# Shadowed cutting in front of each portal, drawn beneath the passing wagons.
	var points := spine()
	for side in [-1, 1]:
		var at: Vector2 = points[-1] if side > 0 else points[0]
		var inner: Vector2 = points[-2] if side > 0 else points[1]
		var out := (at - inner).normalized()
		var across := out.orthogonal()
		for step in 4:
			var depth := 4.0 + step * 6.0
			var shade := PackedVector2Array([at + across * 30, at - across * 30, at - across * 30 + out * depth, at + across * 30 + out * depth])
			canvas.draw_colored_polygon(shade, Color(0.1, 0.16, 0.12, 0.16))
