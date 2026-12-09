extends Node2D
## Plain crossings: where two paths cross without a junction, both keep their
## rails continuous across a shared diamond, so it never reads as a switch.
const Track := preload("res://scripts/track.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
## Diamond crossings and buffer stops whose 2D drawing was skipped while culled.
const CULLED_DRAWS := "rail_crossings_culled_draws"
const HALF := 30.0             # how far each path is redrawn from the crossing point
const SAMPLE := 12.0           # coarse sampling distance for intersection search
const JUNCTION_CLEARANCE := 70.0

var _canvas  # BatchCanvas while _draw() records.
var world
var marks: Array = []          # {"point": Vector2, "paths": [{"track", "offset"}, ...]}
var ends: Array = []           # Free open ends with buffer stops: {"track", "at_start", "position", "outward"}
var _signature := ""


func _process(_delta: float) -> void:
	var signature := _current_signature()
	if signature != _signature:
		_signature = signature
		refresh()


func _current_signature() -> String:
	var parts := PackedStringArray()
	for track in world._tracks:
		if track.curve == null: continue
		parts.append("%d:%.2f:%s:%s" % [track.get_instance_id(), track.curve.get_baked_length(), track.closed, track.is_visible_in_tree()])
	for junction in world._switches:
		parts.append("j%d:%s" % [junction.get_instance_id(), junction.position])
	return ",".join(parts)


func refresh() -> void:
	marks.clear()
	var tracks: Array = []
	for track in world._tracks:
		if track.curve != null and track.is_visible_in_tree() and track.curve.get_baked_length() > SAMPLE: tracks.append(track)
	var samples := {}
	for track in tracks: samples[track] = _sample(track)
	for i in tracks.size():
		for j in range(i, tracks.size()):
			_find(tracks[i], tracks[j], samples[tracks[i]], samples[tracks[j]])
	_find_ends(tracks)
	queue_redraw()

## One up-to-date redraw of the crossings layer after a skipped 3D frame.
func redraw_after_cull() -> void:
	remove_from_group(CULLED_DRAWS)
	queue_redraw()


func _find_ends(tracks: Array) -> void:
	ends.clear()
	for track in tracks:
		if track.closed: continue
		var length: float = track.curve.get_baked_length()
		for at_start in [true, false]:
			var offset := 0.0 if at_start else length
			var point: Vector2 = track.curve.sample_baked(offset)
			var joined := false
			for junction in world._switches:
				if junction.position.distance_to(point) < 12.0: joined = true
			if joined: continue
			var tangent: Vector2 = track.curve.sample_baked_with_rotation(offset).x
			ends.append({"track": track, "at_start": at_start, "position": point, "outward": -tangent if at_start else tangent})


func _sample(track) -> Array:
	var points: Array = []
	var length: float = track.curve.get_baked_length()
	var offset := 0.0
	while offset < length:
		points.append({"position": track.curve.sample_baked(offset), "offset": offset})
		offset += SAMPLE
	points.append({"position": track.curve.sample_baked(length), "offset": length})
	return points


func _find(a, b, sa: Array, sb: Array) -> void:
	for i in sa.size() - 1:
		for j in sb.size() - 1:
			# A path crossing itself needs some distance between the two passes.
			if a == b and j <= i + 4: continue
			var p1: Vector2 = sa[i].position
			var p2: Vector2 = sa[i + 1].position
			var q1: Vector2 = sb[j].position
			var q2: Vector2 = sb[j + 1].position
			if maxf(p1.x, p2.x) < minf(q1.x, q2.x) or maxf(q1.x, q2.x) < minf(p1.x, p2.x): continue
			if maxf(p1.y, p2.y) < minf(q1.y, q2.y) or maxf(q1.y, q2.y) < minf(p1.y, p2.y): continue
			var hit = Geometry2D.segment_intersects_segment(p1, p2, q1, q2)
			if hit == null: continue
			_add(hit, a, sa[i].offset + p1.distance_to(hit), b, sb[j].offset + q1.distance_to(hit))


func _add(point: Vector2, a, offset_a: float, b, offset_b: float) -> void:
	for junction in world._switches:
		if junction.position.distance_to(point) < JUNCTION_CLEARANCE: return
	for mark in marks:
		if mark.point.distance_to(point) < HALF: return
	# Nearly parallel overlaps are not a crossing a child would recognise.
	var da: Vector2 = a.curve.sample_baked_with_rotation(offset_a).x
	var db: Vector2 = b.curve.sample_baked_with_rotation(offset_b).x
	if absf(da.cross(db)) < 0.25: return
	marks.append({"point": point, "paths": [{"track": a, "offset": offset_a}, {"track": b, "offset": offset_b}]})


func _path(track, offset: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var length: float = track.curve.get_baked_length()
	var step := -HALF
	while step <= HALF:
		var at := offset + step
		if track.closed: at = fposmod(at, length)
		if at >= 0.0 and at <= length: points.append(to_local(track.to_global(track.curve.sample_baked(at))))
		step += 4.0
	return points


func _draw() -> void:
	# All crossing diamonds and buffer stops in one draw call.
	if CrossingGeometry.skip_culled_draws and get_viewport().canvas_cull_mask & visibility_layer == 0:
		CrossingGeometry.rail_skipped_draws += 1
		add_to_group(CULLED_DRAWS)
		return
	CrossingGeometry.rail_drawn += 1
	_canvas = BatchCanvas.new(self)
	_draw_into()
	_canvas.finish()
	_canvas = null


func _draw_into() -> void:
	# The later path's ballast hides the earlier rails; redrawing all rails of
	# both paths lets the four rails visibly pass through each other.
	for mark in marks:
		for path in mark.paths: _draw_rails(_path(path.track, path.offset))
	for end in ends: _draw_buffer(to_local(end.position), end.outward)


## Small red-and-white buffer stop: the path ends here, but it can be extended.
func _draw_buffer(point: Vector2, outward: Vector2) -> void:
	var across := outward.orthogonal()
	var beam := point - outward * 3.0
	var half := Track.RAIL_GAP + 6.0
	for side in [-1.0, 1.0]:
		_canvas.draw_line(beam + across * Track.RAIL_GAP * side, beam - outward * 9.0 + across * Track.RAIL_GAP * side, Track.RAIL_COLOR, 3.0, true)
	_canvas.draw_line(beam - across * half + Vector2(1.5, 2.5), beam + across * half + Vector2(1.5, 2.5), Color(0, 0, 0, 0.14), 7.0, true)
	_canvas.draw_line(beam - across * half, beam + across * half, Color("f4ecda"), 7.0, true)
	for stripe in [-1.0, 0.0, 1.0]:
		var middle: Vector2 = beam + across * stripe * half * 0.66
		_canvas.draw_line(middle - across * half * 0.17, middle + across * half * 0.17, Color("cf5b43"), 7.0, true)


func _draw_rails(path: PackedVector2Array) -> void:
	if path.size() < 2: return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in path.size():
		var direction := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		left.append(path[i] + direction.orthogonal() * Track.RAIL_GAP)
		right.append(path[i] - direction.orthogonal() * Track.RAIL_GAP)
	_canvas.draw_polyline(left, Track.RAIL_COLOR, 3.0, true)
	_canvas.draw_polyline(right, Track.RAIL_COLOR, 3.0, true)
