extends RefCounted
## Where the forest tracks are: constants, the bump function shared by the map's
## 3D road mesh and the vehicles, and a spatial lookup over the strokes.
const WIDTH := 52.0
## Share of the normal pace a vehicle keeps on a forest track.
const PACE := 0.45
## Largest bump in 3D units; vehicles tilt with it.
const AMPLITUDE := 0.06
const CELL := 64.0
## The bumps fade over this distance (map pixels) at both ends of a stroke.
const TAPER := 30.0


## Bump height (3D units, never negative) at a map point: the same wave pattern for the
## road mesh and the vehicles, so a wheel always stands on what is drawn.
static func height(p: Vector2) -> float:
	var a := sin(p.x * 0.085 + sin(p.y * 0.05) * 2.2)
	var b := sin(p.y * 0.11 - p.x * 0.04 + 1.3)
	var c := sin((p.x + p.y) * 0.19)
	return AMPLITUDE * (0.5 + 0.28 * a + 0.15 * b + 0.07 * c)


## Polyline length covered up to each vertex.
static func lengths(points: PackedVector2Array) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var total := 0.0
	for i in points.size():
		if i > 0: total += points[i].distance_to(points[i - 1])
		result.append(total)
	return result


## Spatial lookup over all forest strokes (one instance per set of strokes).
var _segments: Array = []  # {a, b, start, total}
var _cells: Dictionary = {}

func _init(strokes: Array = []) -> void:
	for points in strokes:
		if points.size() < 2: continue
		var along: PackedFloat32Array = lengths(points)
		for i in points.size() - 1:
			var id := _segments.size()
			_segments.append({"a": points[i], "b": points[i + 1], "start": along[i], "total": along[-1]})
			var low := Vector2(minf(points[i].x, points[i + 1].x), minf(points[i].y, points[i + 1].y)) - Vector2.ONE * WIDTH
			var high := Vector2(maxf(points[i].x, points[i + 1].x), maxf(points[i].y, points[i + 1].y)) + Vector2.ONE * WIDTH
			for x in range(floori(low.x / CELL), floori(high.x / CELL) + 1):
				for y in range(floori(low.y / CELL), floori(high.y / CELL) + 1):
					var key := Vector2i(x, y)
					if not _cells.has(key): _cells[key] = []
					_cells[key].append(id)

func is_empty() -> bool:
	return _segments.is_empty()

## {"distance": px to the nearest stroke, "taper": 0..1 for bumps} or {} when far.
func nearest(p: Vector2) -> Dictionary:
	var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	var best := WIDTH
	var taper := 0.0
	var found := false
	for id in _cells.get(key, []):
		var segment: Dictionary = _segments[id]
		var closest := Geometry2D.get_closest_point_to_segment(p, segment.a, segment.b)
		var distance := p.distance_to(closest)
		if distance >= best: continue
		best = distance
		found = true
		var at: float = segment.start + segment.a.distance_to(closest)
		taper = smoothstep(0.0, TAPER, minf(at, segment.total - at))
	return {"distance": best, "taper": taper} if found else {}

## Whether a vehicle at `p` is on a forest track.
func rough_at(p: Vector2) -> bool:
	var hit := nearest(p)
	return not hit.is_empty() and hit.distance <= WIDTH * 0.5

## Bump height with the stroke ends flattened and the verge sloping off.
func bump(p: Vector2) -> float:
	var hit := nearest(p)
	if hit.is_empty(): return 0.0
	return height(p) * hit.taper * (1.0 - smoothstep(WIDTH * 0.5 - 6.0, WIDTH * 0.5 + 2.0, hit.distance))


