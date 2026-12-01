extends RefCounted
## Skládání orientovaných cest, místní Bézierovy spoje a mapování původních vzdáleností.

const TRIM := 48.0
const STEP := 4.0


static func compose(parts: Array, closed: bool) -> Dictionary:
	var path := PackedVector2Array()
	var ranges: Array = []
	var walked := 0.0
	for i in parts.size():
		var part: Dictionary = parts[i]
		var curve: Curve2D = part.track.curve
		var length := curve.get_baked_length()
		var cut := minf(TRIM, length * 0.25)
		var first := cut if i > 0 or closed else 0.0
		var last := length - cut if i < parts.size() - 1 or closed else length
		var begin := _sample(curve, first, part.reverse)
		if i > 0:
			var previous: Dictionary = ranges[-1]
			var bridge := _append_bridge(path, _tangent(previous.curve, previous.to, previous.reverse), begin, _tangent(curve, first, part.reverse))
			if bridge < 0.0:
				return {}
			walked += bridge
		else:
			path.append(begin)
		var new_from := walked
		var distance := first + STEP
		while distance < last:
			walked += _append(path, _sample(curve, distance, part.reverse))
			distance += STEP
		walked += _append(path, _sample(curve, last, part.reverse))
		ranges.append({"track": part.track, "curve": curve, "reverse": part.reverse,
			"source": part.get("source", true), "length": length, "from": first,
			"to": last, "new_from": new_from, "new_to": walked})
	if closed:
		var tail: Dictionary = ranges[-1]
		var head: Dictionary = ranges[0]
		var bridge := _append_bridge(path, _tangent(tail.curve, tail.to, tail.reverse), path[0], _tangent(head.curve, head.from, head.reverse))
		if bridge < 0.0:
			return {}
		walked += bridge
	var result := Curve2D.new()
	result.bake_interval = STEP
	for point in path:
		result.add_point(point)
	# Délka bake cache se může od součtu vzorků nepatrně lišit.
	var scale := result.get_baked_length() / walked if walked > 0.0 else 1.0
	for range_data in ranges:
		range_data.new_from *= scale
		range_data.new_to *= scale
	return {"curve": result, "maps": ranges}


static func forward(maps: Array, source: Node2D, offset: float, result: Curve2D) -> Dictionary:
	for map in maps:
		if not map.source or map.track != source:
			continue
		var oriented: float = map.length - offset if map.reverse else offset
		var fraction := clampf(inverse_lerp(map.from, map.to, oriented), 0.0, 1.0)
		var expected := lerpf(map.new_from, map.new_to, fraction)
		var window := TRIM * 3.0 if oriented < map.from or oriented > map.to else 12.0
		var point: Vector2 = map.curve.sample_baked(offset)
		return {"offset": closest_in_range(result, point, expected - window, expected + window), "reverse": map.reverse}
	return {}


static func backward(maps: Array, offset: float, result: Curve2D, preferred: Node2D = null) -> Dictionary:
	var choice: Dictionary = {}
	var nearest := INF
	for map in maps:
		if not map.source:
			continue
		if offset >= map.new_from and offset <= map.new_to:
			choice = map
			break
		var distance := absf(offset - clampf(offset, map.new_from, map.new_to))
		if map.track == preferred:
			# Na právě dokresleném kusu se vlak vrací na svůj původní úsek.
			distance = -1.0
		if distance < nearest:
			choice = map
			nearest = distance
	if choice.is_empty():
		return {}
	var fraction := inverse_lerp(choice.new_from, choice.new_to, offset)
	var oriented := clampf(lerpf(choice.from, choice.to, fraction), 0.0, choice.length)
	var expected: float = choice.length - oriented if choice.reverse else oriented
	var point := result.sample_baked(offset)
	var window := TRIM * 3.0 if fraction < 0.0 or fraction > 1.0 else 12.0
	return {"track": choice.track, "offset": closest_in_range(choice.curve, point, expected - window, expected + window), "reverse": choice.reverse}


static func closest_in_range(curve: Curve2D, point: Vector2, low: float, high: float) -> float:
	low = clampf(low, 0.0, curve.get_baked_length())
	high = clampf(high, low, curve.get_baked_length())
	var best := low
	var best_distance := INF
	var offset := low
	while offset < high:
		var next := minf(offset + STEP, high)
		var a := curve.sample_baked(offset)
		var b := curve.sample_baked(next)
		var segment := b - a
		var t := clampf((point - a).dot(segment) / segment.length_squared(), 0.0, 1.0) if segment.length_squared() > 0.00001 else 0.0
		var distance := point.distance_squared_to(a.lerp(b, t))
		if distance < best_distance:
			best_distance = distance
			best = lerpf(offset, next, t)
		offset = next
	return best


static func _sample(curve: Curve2D, offset: float, reverse: bool) -> Vector2:
	return curve.sample_baked(curve.get_baked_length() - offset if reverse else offset)


static func _tangent(curve: Curve2D, offset: float, reverse: bool) -> Vector2:
	var a := _sample(curve, maxf(0.0, offset - 2.0), reverse)
	var b := _sample(curve, minf(curve.get_baked_length(), offset + 2.0), reverse)
	return (b - a).normalized()


static func _append(path: PackedVector2Array, point: Vector2) -> float:
	var length := path[-1].distance_to(point)
	if length <= 0.001:
		return 0.0
	path.append(point)
	return length


static func _append_bridge(path: PackedVector2Array, tangent_a: Vector2, end: Vector2, tangent_b: Vector2) -> float:
	var start := path[-1]
	if start.distance_to(end) < 24.0 and tangent_a.dot(tangent_b) < -0.8:
		# Překreslení zpět přes stejnou kolej by vytvořilo nulový poloměr zatáčky.
		return -1.0
	var handle := minf(TRIM, start.distance_to(end) * 0.5)
	var a := start + tangent_a * handle
	var b := end - tangent_b * handle
	var steps := maxi(4, ceili((start.distance_to(a) + a.distance_to(b) + b.distance_to(end)) / STEP))
	var length := 0.0
	for i in range(1, steps + 1):
		length += _append(path, start.bezier_interpolate(a, b, end, float(i) / steps))
	return length
