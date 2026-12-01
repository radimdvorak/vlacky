extends RefCounted
## Static warm grey ribbons, two lanes and narrow timber bridges.
const Stroke := preload("res://scripts/stream_art.gd")
const DrawBatch := preload("res://scripts/draw_batch.gd")
const WIDTH := 52.0
const SHOULDER := 60.0


static func draw_strip(canvas, points: PackedVector2Array, winter: bool) -> void:
	Stroke.ribbon(canvas, points, SHOULDER, Color("d7ded4") if winter else Color("c6bea4"))
	Stroke.ribbon(canvas, points, WIDTH, Color("aaaeb0") if winter else Color("a8a397"))
	var curve := Curve2D.new()
	for point in points: curve.add_point(point)
	var at := 24.0
	while at + 20 < curve.get_baked_length() - 12:
		canvas.draw_polyline(_piece(curve, Vector2(at, at + 20)), Color("eee7d5"), 2, true)
		at += 48


static func _piece(curve: Curve2D, interval: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := maxi(1, ceili((interval.y - interval.x) / 8))
	var length := curve.get_baked_length()
	for i in steps + 1:
		var offset := lerpf(interval.x, interval.y, float(i) / steps)
		points.append(curve.sample_baked(fposmod(offset, length) if offset > length else offset))
	return points


static func draw_roads(canvas, network, bridges: Array, winter: bool) -> void:
	var shoulder := Color("d7ded4") if winter else Color("c6bea4")
	var pavement := Color("aaaeb0") if winter else Color("a8a397")
	# Straight stretches need few vertices; dense baked points multiplied the
	# antialiased ribbon geometry the tablet GPU draws every frame.
	var outlines: Array = network.curves.map(func(curve): return DrawBatch.simplify(curve.get_baked_points()))
	for points in outlines: Stroke.ribbon(canvas, points, SHOULDER, shoulder)
	for bridge in bridges:
		var curve: Curve2D = network.curves[bridge.road]
		Stroke.ribbon(canvas, _piece(curve, bridge.interval), 72, Color("ad8f65"))
		var length := curve.get_baked_length()
		var at: float = bridge.interval.x
		var planks := PackedVector2Array()
		while at <= bridge.interval.y:
			var sample := curve.sample_baked_with_rotation(fposmod(at, length) if at > length else at)
			planks.append_array(PackedVector2Array([sample.origin - sample.y * 34, sample.origin + sample.y * 34]))
			at += 16
		if not planks.is_empty(): canvas.draw_multiline(planks, Color("d6bd8d"), 3, true)
	for points in outlines: Stroke.ribbon(canvas, points, WIDTH, pavement)
	var junctions: Array = network.junctions
	var markings := PackedVector2Array()
	for road in network.curves.size():
		var curve: Curve2D = network.curves[road]
		var length: float = curve.get_baked_length()
		var start := 24.0
		while start + 20 < length - 12:
			var a: Vector2 = curve.sample_baked(start)
			var b: Vector2 = curve.sample_baked(start + 20)
			var covered := false
			for id in network.candidates(a, b):
				var segment: Dictionary = network.segments[id]
				if segment.road >= road or absf((b - a).normalized().dot((segment.b - segment.a).normalized())) < 0.866: continue
				if Geometry2D.get_closest_point_to_segment((a + b) * 0.5, segment.a, segment.b).distance_to((a + b) * 0.5) < WIDTH * 0.5:
					covered = true
					break
			if not covered and not junctions.any(func(point): return Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point) < 42):
				markings.append(a)
				markings.append(b)
			start += 48
	if not markings.is_empty(): canvas.draw_multiline(markings, Color("eee7d5"), 2, true)
	for bridge in bridges:
		var curve: Curve2D = network.curves[bridge.road]
		var length := curve.get_baked_length()
		var sides := [PackedVector2Array(), PackedVector2Array()]
		var steps := maxi(1, ceili((bridge.interval.y - bridge.interval.x) / 8))
		for i in steps + 1:
			var at := lerpf(bridge.interval.x, bridge.interval.y, float(i) / steps)
			var sample := curve.sample_baked_with_rotation(fposmod(at, length) if at > length else at)
			var taper := smoothstep(0, 18, minf(at - bridge.interval.x, bridge.interval.y - at))
			for side in 2: sides[side].append(sample.origin + sample.y * (-1 if side == 0 else 1) * lerpf(29, 35, taper))
		for points in sides:
			var railing := PackedVector2Array()
			for i in points.size() - 1:
				var mid: Vector2 = (points[i] + points[i + 1]) * 0.5
				if junctions.any(func(point): return point.distance_to(mid) < 42) or network.near(mid, WIDTH * 0.5 + 3, bridge.road): continue
				railing.append(points[i])
				railing.append(points[i + 1])
			if not railing.is_empty(): canvas.draw_multiline(railing, Color("cbb080"), 4, true)
			var posts := DrawBatch.new()
			for i in range(2, points.size() - 2, 3):
				if junctions.any(func(point): return point.distance_to(points[i]) < 42) or network.near(points[i], WIDTH * 0.5 + 3, bridge.road): continue
				posts.circle(points[i], 3.5, Color("927b5b"))
				posts.circle(points[i] - Vector2.ONE, 2, Color("ead5a7"))
			posts.paint(canvas)

