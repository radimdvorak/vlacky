extends RefCounted
## Sjednocení stopy gumy a přeživší úseky původní křivky, včetně okruhů.

const HALF_SPAN := 44.0
const MIN_PIECE := 24.0
const BODY_MARGIN := 32.0
const STEP := 4.0


static func select_span(curve: Curve2D, offset: float, closed: bool) -> Dictionary:
	var length := curve.get_baked_length()
	var low := offset - HALF_SPAN
	var high := offset + HALF_SPAN
	if closed:
		if length - (high - low) < MIN_PIECE:
			low = offset - length * 0.5
			high = low + length
	else:
		low = maxf(0.0, low)
		high = minf(length, high)
		if low < MIN_PIECE:
			low = 0.0
		if length - high < MIN_PIECE:
			high = length
	var result := plan_cuts(curve, [Vector2(low, high)], closed)
	result["low"] = low
	result["high"] = high
	result["points"] = sample_span(curve, low, high, closed)
	result["center"] = curve.sample_baked(offset)
	return result


static func plan_cuts(curve: Curve2D, ranges: Array, closed: bool) -> Dictionary:
	var length := curve.get_baked_length()
	if length <= 0.001 or ranges.is_empty():
		return {}
	var cuts: Array = []
	for range_data: Vector2 in ranges:
		var span := range_data.y - range_data.x
		if span <= 0.001:
			continue
		if closed:
			if span >= length - 0.001:
				cuts = [Vector2(0, length)]
				break
			var start := fposmod(range_data.x, length)
			cuts.append(Vector2(start, minf(start + span, length)))
			if start + span > length:
				cuts.append(Vector2(0, start + span - length))
		else:
			cuts.append(Vector2(clampf(range_data.x, 0, length), clampf(range_data.y, 0, length)))
	if cuts.is_empty():
		return {}
	cuts.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	var merged: Array = []
	for cut: Vector2 in cuts:
		if not merged.is_empty() and cut.x - merged[-1].y < MIN_PIECE:
			merged[-1] = Vector2(merged[-1].x, maxf(merged[-1].y, cut.y))
		else:
			merged.append(cut)
	if closed:
		# Kratičký zbytek přes původní spoj také patří do stopy gumy.
		if merged[0].x + length - merged[-1].y < MIN_PIECE:
			merged[0] = Vector2(0, merged[0].y)
			merged[-1] = Vector2(merged[-1].x, length)
	else:
		if merged[0].x < MIN_PIECE:
			merged[0] = Vector2(0, merged[0].y)
		if length - merged[-1].y < MIN_PIECE:
			merged[-1] = Vector2(merged[-1].x, length)
	var pieces: Array = []
	if closed:
		for i in merged.size():
			var start: float = merged[i].y
			var end: float = merged[(i + 1) % merged.size()].x + (length if i == merged.size() - 1 else 0.0)
			if end - start > 0.001:
				pieces.append({"start": fposmod(start, length), "length": end - start})
	else:
		var start := 0.0
		for cut: Vector2 in merged:
			if cut.x - start > 0.001:
				pieces.append({"start": start, "length": cut.x - start})
			start = cut.y
		if length - start > 0.001:
			pieces.append({"start": start, "length": length - start})
	var strokes: Array = []
	for cut: Vector2 in merged:
		strokes.append(sample_span(curve, cut.x, cut.y, closed))
	return {"cuts": merged, "pieces": pieces, "strokes": strokes}


static func is_protected(span: Dictionary, train: Node2D, closed: bool) -> bool:
	var tail: float = train._head - train.car_span() * train.facing
	var low: float = minf(train._head, tail) - BODY_MARGIN
	var high: float = maxf(train._head, tail) + BODY_MARGIN
	for lap in [-1, 0, 1] if closed else [0]:
		var shift: float = lap * train._length
		if span.low <= high + shift and span.high >= low + shift:
			return true
	return false


static func make_piece(curve: Curve2D, start: float, length: float, closed: bool) -> Dictionary:
	var result := Curve2D.new()
	result.bake_interval = STEP
	for point in sample_span(curve, start, start + length, closed):
		result.add_point(point)
	return {"curve": result, "source_curve": curve, "source_closed": closed,
		"start": start, "length": length}


static func to_piece(piece: Dictionary, source_offset: float) -> float:
	var delta: float = source_offset - piece.start
	if piece.source_closed:
		delta = fposmod(delta, piece.source_curve.get_baked_length())
	if delta < -0.001 or delta > piece.length + 0.001:
		return -1.0
	return clampf(delta / piece.length * piece.curve.get_baked_length(), 0.0, piece.curve.get_baked_length())


static func to_source(piece: Dictionary, offset: float) -> float:
	var result: float = piece.start + offset / piece.curve.get_baked_length() * piece.length
	return fposmod(result, piece.source_curve.get_baked_length()) if piece.source_closed else result


static func sample_span(curve: Curve2D, low: float, high: float, closed: bool) -> PackedVector2Array:
	var points := PackedVector2Array()
	var length := curve.get_baked_length()
	var offset := low
	points.append(curve.sample_baked(fposmod(offset, length) if closed else offset))
	while offset < high - 0.001:
		var next := minf(offset + STEP, high)
		if closed:
			var seam := (floorf(offset / length) + 1.0) * length
			if seam > offset + 0.001 and seam < next:
				next = seam
		points.append(curve.sample_baked(fposmod(next, length) if closed else next))
		offset = next
	return points
