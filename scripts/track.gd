extends Node2D
## Jedna nakreslená trať. Během kreslení sbírá body, po dokončení
## je vyhladí a udělá z nich Curve2D, po které jezdí vláček.

const DrawBatch := preload("res://scripts/draw_batch.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const RAIL_GAP := 9.0          # vzdálenost kolejnice od osy
const BED_HALF := 19.0         # polovina šířky štěrkového lože
const SLEEPER_STEP := 20.0     # rozestup pražců
const SLEEPER_HALF := 15.0     # polovina délky pražce
const LOOP_SNAP := 70.0        # konec blíž než tohle k začátku = uzavřený okruh
const LOOP_MIN_LENGTH := 450.0

const BED_COLOR := Color(0.86, 0.81, 0.69)
const SLEEPER_COLOR := Color(0.62, 0.43, 0.27)
const RAIL_COLOR := Color(0.38, 0.35, 0.36)

var _canvas  # BatchCanvas while _draw() records.
var points := PackedVector2Array()
var curve: Curve2D = null
var closed := false
var preview_end := Vector2.ZERO
var has_preview_end := false
var shaped := PackedVector2Array()  # Náhled vytvarované odbočky během kreslení.
var sources: Array = []  # Runtime lineage for graph ports across join/erase undo.
var _baked_bounds := Rect2()
var _has_baked_bounds := false


func add_point(p: Vector2) -> void:
	points.append(p)
	queue_redraw()


func add_point_if_far(p: Vector2, min_dist: float) -> void:
	if points.is_empty() or points[points.size() - 1].distance_to(p) >= min_dist:
		add_point(p)


func raw_length() -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


func length() -> float:
	return curve.get_baked_length() if curve else raw_length()


## Vyhladí nakreslenou čáru, pozná uzavřený okruh a připraví křivku.
func finalize(allow_loop := true) -> void:
	closed = (allow_loop and points.size() > 8
			and points[0].distance_to(points[points.size() - 1]) < LOOP_SNAP
			and raw_length() > LOOP_MIN_LENGTH)
	# Stejná hustota i při rychlém tahu a řídkých událostech z dotykové obrazovky.
	var pts := _smooth(_resample(points, 14.0), 4, closed)
	var result := Curve2D.new()
	result.bake_interval = 4.0
	for p in pts:
		result.add_point(p)
	if closed:
		result.add_point(pts[0])
	use_curve(result, closed)


func use_curve(value: Curve2D, cyclic: bool) -> void:
	curve = value
	closed = cyclic
	has_preview_end = false
	shaped = PackedVector2Array()
	points = curve.get_baked_points()
	_has_baked_bounds = not points.is_empty()
	if _has_baked_bounds:
		var box := Rect2(points[0], Vector2.ZERO)
		for p in points: box = box.expand(p)
		_baked_bounds = box
	else:
		_baked_bounds = Rect2()
	queue_redraw()


func fade_out() -> void:
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.6)
	tween.tween_callback(queue_free)


## Začátek a konec cesty plynule srovná s danými tečnami (odbočka vychází
## z koleje souběžně a teprve pak se ohne). Nulová tečna konec nemění.
static func blend_ends(src: PackedVector2Array, start_tangent: Vector2, end_tangent: Vector2, reach: float) -> PackedVector2Array:
	var pts := src
	if start_tangent != Vector2.ZERO:
		pts = _blend_start(pts, start_tangent.normalized(), reach)
	if end_tangent != Vector2.ZERO:
		pts.reverse()
		pts = _blend_start(pts, -end_tangent.normalized(), reach)
		pts.reverse()
	return pts


static func _blend_start(src: PackedVector2Array, tangent: Vector2, reach: float) -> PackedVector2Array:
	if src.size() < 2:
		return src
	var total := 0.0
	for i in range(1, src.size()):
		total += src[i - 1].distance_to(src[i])
	var span := minf(reach, total * 0.45)
	if span < 8.0:
		return src
	# Bod napojení na nakreslený tah a jeho směr.
	var walked := 0.0
	var join := src.size() - 1
	for i in range(1, src.size()):
		walked += src[i - 1].distance_to(src[i])
		if walked >= span:
			join = i
			break
	var target := src[join]
	var ahead := src[mini(join + 2, src.size() - 1)]
	var behind := src[maxi(join - 2, 0)]
	var direction := (ahead - behind).normalized()
	if direction == Vector2.ZERO:
		direction = tangent
	var start := src[0]
	var reach_now := start.distance_to(target)
	var c1 := start + tangent * reach_now * 0.5
	var c2 := target - direction * reach_now * 0.4
	var out := PackedVector2Array()
	var steps := maxi(4, int(reach_now / 6.0))
	for s in steps:
		var t := float(s) / steps
		var u := 1.0 - t
		out.append(start * u * u * u + c1 * 3.0 * u * u * t + c2 * 3.0 * u * t * t + target * t * t * t)
	for i in range(join, src.size()):
		out.append(src[i])
	return out


## Vyhlazení průměrem sousedů. U okruhu se sousedé berou dokola,
## takže v místě napojení nevznikne zlom.
static func _smooth(src: PackedVector2Array, passes: int, cyclic: bool) -> PackedVector2Array:
	var pts := src
	var n := pts.size()
	if n < 3:
		return pts
	for _pass in passes:
		var out := PackedVector2Array()
		out.resize(n)
		for i in n:
			if not cyclic and (i == 0 or i == n - 1):
				out[i] = pts[i]
				continue
			var prev := pts[(i - 1 + n) % n]
			var next := pts[(i + 1) % n]
			out[i] = (prev + pts[i] * 2.0 + next) * 0.25
		pts = out
	return pts


static func _resample(src: PackedVector2Array, step: float) -> PackedVector2Array:
	if src.size() < 2:
		return src
	var out := PackedVector2Array([src[0]])
	var walked := 0.0
	var next := step
	for i in range(1, src.size()):
		var length := src[i - 1].distance_to(src[i])
		if length < 0.001:
			continue
		while next < walked + length:
			out.append(src[i - 1].lerp(src[i], (next - walked) / length))
			next += step
		walked += length
	if out[-1].distance_to(src[-1]) > 0.001:
		out.append(src[-1])
	return out


func _normal_at(i: int, path: PackedVector2Array) -> Vector2:
	var n := path.size() - 1
	var a := path[(i - 1 + n) % n] if closed else path[maxi(i - 1, 0)]
	var b := path[(i + 1) % n] if closed else path[mini(i + 1, path.size() - 1)]
	var d := b - a
	if d.length_squared() < 0.0001:
		return Vector2.UP
	d = d.normalized()
	return Vector2(-d.y, d.x)


func _draw() -> void:
	Probe.d_begin("draw:track.gd")
	# Bed, sleepers and rails in one draw call.
	_canvas = BatchCanvas.new(self)
	_draw_into()
	_canvas.finish()
	_canvas = null
	Probe.d_end()


func _draw_into() -> void:
	var path := points if shaped.is_empty() else shaped
	if has_preview_end and shaped.is_empty():
		path = points.duplicate()
		if path.size() > 1:
			path[-1] = preview_end
		else:
			path.append(preview_end)
	if path.size() == 1:
		_canvas.draw_circle(path[0], BED_HALF, BED_COLOR)
		return
	if path.size() < 2:
		return

	# Smooth, densely resampled shapes; the drawn lines keep only points that
	# change the outline by more than a quarter unit.
	var outline := DrawBatch.simplify(path)

	# štěrkové lože
	_canvas.draw_polyline(outline, BED_COLOR, BED_HALF * 2.0, true)
	for p in [path[0], path[path.size() - 1]]:
		_canvas.draw_circle(p, BED_HALF, BED_COLOR)

	# pražce
	var sleepers := PackedVector2Array()
	var next_sleeper := SLEEPER_STEP * 0.5
	var walked := 0.0
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var seg := a.distance_to(b)
		if seg < 0.001:
			continue
		var dir := (b - a) / seg
		var n := Vector2(-dir.y, dir.x)
		while next_sleeper <= walked + seg:
			var p := a + dir * (next_sleeper - walked)
			sleepers.append(p - n * SLEEPER_HALF)
			sleepers.append(p + n * SLEEPER_HALF)
			next_sleeper += SLEEPER_STEP
		walked += seg
	if not sleepers.is_empty(): _canvas.draw_multiline(sleepers, SLEEPER_COLOR, 6.0)

	# kolejnice
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in path.size():
		var n := _normal_at(i, path)
		left.append(path[i] + n * RAIL_GAP)
		right.append(path[i] - n * RAIL_GAP)
	_canvas.draw_polyline(DrawBatch.simplify(left), RAIL_COLOR, 3.0, true)
	_canvas.draw_polyline(DrawBatch.simplify(right), RAIL_COLOR, 3.0, true)
