extends RefCounted
const Erasing := preload("res://scripts/track_erasing.gd")


static func compose(source: Curve2D, stroke: Curve2D, start: float, finish: float, closed: bool) -> Dictionary:
	var length := source.get_baked_length()
	var low := minf(start, finish)
	var high := maxf(start, finish)
	var reverse := finish < start
	var seam := closed and high - low > length * 0.5
	var replacement := stroke.get_baked_points()
	if reverse != seam:
		replacement.reverse()
	var points := PackedVector2Array()
	if seam:
		points = Erasing.sample_span(source, low, high, false)
		points.append_array(replacement)
		points.append(points[0])
	else:
		points = Erasing.sample_span(source, 0, low, false)
		points.append_array(replacement)
		points.append_array(Erasing.sample_span(source, high, length, false))
	var curve := Curve2D.new()
	curve.bake_interval = 4.0
	for point in points:
		if curve.point_count == 0 or point.distance_to(curve.get_point_position(curve.point_count - 1)) > 0.01:
			curve.add_point(point)
	return {"curve": curve, "low": high if seam else low, "high": low + length if seam else high}
