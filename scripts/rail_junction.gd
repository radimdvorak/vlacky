extends Node2D
const AudioSettings := preload("res://scripts/audio_settings.gd")
## Explicit graph vertex. Ports point outwards along an edge at a baked offset.
## Port 0 is the shared stem, port 1 the straight route and port 2 the branch.
const Track := preload("res://scripts/track.gd")
const RailNetwork := preload("res://scripts/rail_network.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const ROUTE_REACH := 110.0     # how far the chosen route is redrawn along each port
const BLADE_GAP := 34.0        # interrupted rails of the route that is not selected
const ROUTE_BLOCKED := Color("d9673f")
## The chosen route on the 2D map: a solid gold band (fill plus a darker edge
## on both sides) under the dark rails, widened when zoomed out so it stays
## about 11 screen px wide (edge about 1.5 px), never over 1.5x the ballast.
const BAND_FILL := Color("ffcf33")
const BAND_EDGE := Color("94620d")
const BAND_WIDTH := 26.0
const BAND_EDGE_WIDTH := 3.0
const BAND_MIN_SCREEN := 11.0
const BAND_EDGE_MIN_SCREEN := 1.5

var ports: Array = []
var selected := 1:
	set(value):
		selected = value
		RailNetwork.revision += 1
var active := true:
	set(value):
		active = value
		RailNetwork.revision += 1
var blocked := 0.0
## Live, unsaved alternation memory (never in the world file): the route
## the last train that entered from the stem took (0 = unknown yet), and
## whether the child set the switch by hand since that passage.
var last_taken := 0
var by_hand := false
## 0 = straight shown, 1 = branch shown; follows `selected` so blades visibly slide.
var shown := -1.0
var _route_canvas  # BatchCanvas while the route overlay draws.
var _overlay: Node2D
## Last drawn band size (fill width, edge width) in world units; Main syncs
## it from the camera zoom, and the overlay redraws only when it changes.
var _band_size := Vector2(BAND_WIDTH, BAND_EDGE_WIDTH)
var _click := AudioSettings.sfx_player()


func _ready() -> void:
	# The route overlay lies on the rails beneath passing trains.
	_overlay = Node2D.new()
	_overlay.z_index = -10
	_overlay.draw.connect(_draw_route)
	add_child(_overlay)
	# Geometry edits already invalidate the junction through network.refresh().
	# Its cached route must follow those explicit redraws as well as animation.
	draw.connect(_overlay.queue_redraw)
	_click.stream = preload("res://sounds/pop.wav")
	_click.volume_db = -14
	_click.pitch_scale = 0.6
	add_child(_click)
	if shown < 0: shown = _target()


func is_switch() -> bool:
	return ports.size() > 2


## A manual flip (2D tap, switch command): the child's setting wins over
## the automatic alternation until the next passage from the stem.
func toggle() -> void:
	by_hand = true
	_flip()


## The automatic alternation flip: the same click and sliding rails as a
## tap, but it is not the child's setting, so `by_hand` stays untouched.
func flip_auto() -> void:
	_flip()


func _flip() -> void:
	selected = 2 if selected == 1 and is_switch() else 1
	_click.play()
	queue_redraw()


## The child's choice of one route (the 3D arrows). Sets `by_hand` even
## when the switch already points that way; returns true only when the
## route really changed (click, and the caller makes an Undo step).
func choose_route(route: int) -> bool:
	by_hand = true
	if route == selected or route not in [1, 2]: return false
	selected = route
	_click.play()
	queue_redraw()
	return true


func _target() -> float:
	return 1.0 if selected > 1 else 0.0


func _process(delta: float) -> void:
	var was_blocked := blocked > 0
	var previous := shown
	if blocked > 0:
		blocked = maxf(0, blocked - delta)
	if shown < 0: shown = _target()
	shown = move_toward(shown, _target(), delta * 5.0)
	if was_blocked or not is_equal_approx(previous, shown): queue_redraw()


## Band size for a camera zoom: the base 26+3, widened when zoomed out so
## the fill stays about 11 screen px and the edge about 1.5 px, capped at
## 1.5x the ballast width. Quantized to whole units, so a zoom gesture
## redraws only when the drawn size really changes.
func _band_size_for(zoom: float) -> Vector2:
	var z := maxf(zoom, 0.05)
	var edge := clampf(maxf(BAND_EDGE_WIDTH, BAND_EDGE_MIN_SCREEN / z), BAND_EDGE_WIDTH, 15.0)
	var fill := clampf(maxf(BAND_WIDTH, BAND_MIN_SCREEN / z), BAND_WIDTH, Track.BED_HALF * 3.0 - edge * 2.0)
	return Vector2(roundf(fill), roundf(edge))


## Syncs the band size from the current zoom (called by Main, never in 3D);
## queues one redraw only when the size actually changed.
func set_band_zoom(zoom: float) -> bool:
	var size := _band_size_for(zoom)
	if size.is_equal_approx(_band_size): return false
	_band_size = size
	if _overlay != null: _overlay.queue_redraw()
	return true


## The fork itself flips the switch; callers skip it when a train stands there.
func area_hit(point: Vector2, radius: float, along_route := false) -> bool:
	if not is_switch() or not active: return false
	var local := to_local(point)
	if local.length() <= radius * 2.0: return true
	return along_route and _near_route(local, radius)


## The tap also counts along the whole gold route and the rail it would switch to.
func _near_route(local: Vector2, radius: float) -> bool:
	for index in ports.size():
		var path := _route(ports[index], ROUTE_REACH * (0.5 if index == 0 else 1.0))
		for i in path.size() - 1:
			var closest := Geometry2D.get_closest_point_to_segment(local, path[i], path[i + 1])
			if closest.distance_to(local) <= radius: return true
	return false


func _route(port: Dictionary, reach: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var track = port.get("track")
	if track == null or not is_instance_valid(track) or not track.is_visible_in_tree(): return points
	var length: float = track.curve.get_baked_length()
	var steps := int(reach / 6.0)
	for i in steps + 1:
		var offset: float = port.offset + port.direction * reach * i / steps
		if track.closed: offset = fposmod(offset, length)
		elif offset < 0.0 or offset > length: break
		points.append(to_local(track.to_global(track.curve.sample_baked(offset))))
	return points


func _draw_route() -> void:
	# The whole switch (bed, sleepers, rails, frog) in one draw call.
	_route_canvas = BatchCanvas.new(_overlay)
	_draw_route_into()
	_route_canvas.finish()
	_route_canvas = null


func _draw_route_into() -> void:
	if not is_switch() or not active: return
	var stem := _route(ports[0], ROUTE_REACH * 0.5)
	var routes := [_route(ports[1], ROUTE_REACH), _route(ports[2], ROUTE_REACH)]
	if stem.size() < 2 or routes[0].size() < 2 or routes[1].size() < 2: return
	# The fork is one piece: shared ballast and long sleepers under both routes
	# until they separate, with a frog where the inner rails cross.
	var fork_end := _fork_end(routes[0], routes[1])
	var clear_end := maxf(BLADE_GAP + 10.0, fork_end)
	_route_canvas.draw_polyline(_head(stem, BLADE_GAP + 10.0), Track.BED_COLOR, Track.BED_HALF * 2.0, true)
	for path in routes: _route_canvas.draw_polyline(_head(path, clear_end), Track.BED_COLOR, Track.BED_HALF * 2.0, true)
	var sleepers := PackedVector2Array()
	sleepers.append_array(_sleepers(stem, Track.SLEEPER_STEP * 0.5, BLADE_GAP + 10.0))
	sleepers.append_array(_fork_sleepers(routes[0], routes[1], fork_end))
	for path in routes: sleepers.append_array(_sleepers(path, fork_end + Track.SLEEPER_STEP * 0.5, clear_end))
	if not sleepers.is_empty(): _route_canvas.draw_multiline(sleepers, Track.SLEEPER_COLOR, 6.0)
	var weights := [1.0 - shown, shown]
	# The gold band under the rails: the stem always, each exit crossfading
	# with `shown` like the 3D gold rails. The route not chosen is drawn
	# first, so the chosen band paints over it at the fork.
	var order := [0, 1] if shown >= 0.5 else [1, 0]
	_draw_band(stem, 1.0)
	for index in order: _draw_band(routes[index], weights[index])
	# Dark rails on top of the band; the route not chosen keeps its gap at
	# the points, closing as it becomes active.
	for index in order:
		var path: PackedVector2Array = routes[index]
		var gap: float = BLADE_GAP * (1.0 - weights[index])
		_draw_rails(_tail(path, gap))
	_draw_rails(stem)
	_draw_frog(routes[0], routes[1])


## Distance from the fork at which the two routes have their own ballast.
func _fork_end(straight: PackedVector2Array, branch: PackedVector2Array) -> float:
	var distance := 0.0
	while distance < ROUTE_REACH - 10.0:
		var a := _along(straight, distance)
		var b := _along(branch, distance)
		if a.is_empty() or b.is_empty(): break
		if a.position.distance_to(b.position) > Track.BED_HALF * 2.0: break
		distance += 4.0
	return distance


func _fork_sleepers(straight: PackedVector2Array, branch: PackedVector2Array, until: float) -> PackedVector2Array:
	var lines := PackedVector2Array()
	var distance := Track.SLEEPER_STEP * 0.5
	while distance < until:
		var a := _along(straight, distance)
		var b := _along(branch, distance)
		if a.is_empty() or b.is_empty(): break
		# Long timbers lie square to the straight route and reach under both.
		var across: Vector2 = a.direction.orthogonal()
		if across.dot(_branch_side(a, b)) < 0: across = -across
		var reach: float = maxf(0.0, (b.position - a.position).dot(across))
		lines.append(a.position - across * Track.SLEEPER_HALF)
		lines.append(a.position + across * (reach + Track.SLEEPER_HALF))
		distance += Track.SLEEPER_STEP
	return lines


func _branch_side(a: Dictionary, b: Dictionary) -> Vector2:
	var apart: Vector2 = b.position - a.position
	if apart.length() > 2.0: return apart.normalized()
	var across: Vector2 = a.direction.orthogonal()
	var later := _along(_route(ports[2], ROUTE_REACH), ROUTE_REACH * 0.8)
	if not later.is_empty() and across.dot(later.position) < 0: across = -across
	return across


## Steel frog where the inner rail of each route crosses the other.
func _draw_frog(straight: PackedVector2Array, branch: PackedVector2Array) -> void:
	var distance := 0.0
	while distance < ROUTE_REACH:
		var a := _along(straight, distance)
		var b := _along(branch, distance)
		if a.is_empty() or b.is_empty(): return
		if a.position.distance_to(b.position) >= Track.RAIL_GAP * 2.0: break
		distance += 2.0
	if distance >= ROUTE_REACH or distance < 4.0: return
	var a := _along(straight, distance)
	var b := _along(branch, distance)
	var point: Vector2 = (a.position + b.position) * 0.5
	var forward: Vector2 = (a.direction + b.direction).normalized()
	var side: Vector2 = forward.orthogonal()
	# The nose points back towards the blades; the V opens where the routes part.
	var plate := PackedVector2Array([point - forward * 8.0, point + forward * 11.0 + side * 5.5, point + forward * 11.0 - side * 5.5])
	_route_canvas.draw_colored_polygon(plate, Color("a59c8c"))
	var nose := PackedVector2Array([point - forward * 3.0, point + forward * 8.0 + side * 3.0, point + forward * 8.0 - side * 3.0])
	_route_canvas.draw_colored_polygon(nose, Track.RAIL_COLOR)


func _sleepers(path: PackedVector2Array, from: float, until: float) -> PackedVector2Array:
	var lines := PackedVector2Array()
	var distance := from
	while distance < until:
		var at := _along(path, distance)
		if at.is_empty(): break
		var across: Vector2 = at.direction.orthogonal()
		lines.append(at.position - across * Track.SLEEPER_HALF)
		lines.append(at.position + across * Track.SLEEPER_HALF)
		distance += Track.SLEEPER_STEP
	return lines


## One gold band along a route: dark edge underneath, bright fill on top,
## extended through the fork so stem and exit meet without a wedge. A blocked
## switch tints the fill towards the blocked colour, flashing as before.
func _draw_band(path: PackedVector2Array, alpha: float) -> void:
	if path.size() < 2 or alpha <= 0.01: return
	var tint := (0.5 + 0.5 * sin(blocked * 18.0)) if blocked > 0 else 0.0
	var fill := BAND_FILL.lerp(ROUTE_BLOCKED, tint)
	fill.a = alpha
	var edge := BAND_EDGE
	edge.a = alpha
	var width := _band_size.x
	var total := width + _band_size.y * 2.0
	# Extend the strip a little past the fork along its first tangent, so
	# stem and exit overlap through the points with no wedge between them.
	var direction := path[1] - path[0]
	if direction.length_squared() > 0.0001:
		var extended := PackedVector2Array([path[0] - direction.normalized() * total * 0.5])
		extended.append_array(path)
		path = extended
	_route_canvas.draw_polyline(path, edge, total, true)
	_route_canvas.draw_polyline(path, fill, width, true)


## The dark rails of a route, drawn over the gold band.
func _draw_rails(path: PackedVector2Array) -> void:
	if path.size() < 2: return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in path.size():
		var direction := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		left.append(path[i] + direction.orthogonal() * Track.RAIL_GAP)
		right.append(path[i] - direction.orthogonal() * Track.RAIL_GAP)
	for rail in [left, right]:
		_route_canvas.draw_polyline(rail, Track.RAIL_COLOR, 3.5, true)


## Part of a path up to `distance` from its start.
func _head(path: PackedVector2Array, distance: float) -> PackedVector2Array:
	var result := PackedVector2Array([path[0]])
	var walked := 0.0
	for i in path.size() - 1:
		var segment := path[i].distance_to(path[i + 1])
		if walked + segment >= distance:
			result.append(path[i].lerp(path[i + 1], (distance - walked) / maxf(segment, 0.001)))
			return result
		walked += segment
		result.append(path[i + 1])
	return result


## Part of a path beyond `distance` from its start.
func _tail(path: PackedVector2Array, distance: float) -> PackedVector2Array:
	if distance <= 0.01: return path
	var result := PackedVector2Array()
	var walked := 0.0
	for i in path.size() - 1:
		var segment := path[i].distance_to(path[i + 1])
		if result.is_empty() and walked + segment >= distance:
			result.append(path[i].lerp(path[i + 1], (distance - walked) / maxf(segment, 0.001)))
		if not result.is_empty(): result.append(path[i + 1])
		walked += segment
	return result


func _along(path: PackedVector2Array, distance: float) -> Dictionary:
	var walked := 0.0
	for i in path.size() - 1:
		var segment := path[i].distance_to(path[i + 1])
		if walked + segment >= distance and segment > 0.001:
			return {"position": path[i].lerp(path[i + 1], (distance - walked) / segment), "direction": (path[i + 1] - path[i]) / segment}
		walked += segment
	return {}
