extends RefCounted
## Forest tracks: rough dirt stretches laid over roads, stored as the strokes the
## child drew apart from the road graph. This file draws them on the map and
## shakes vehicles in 3D; `forest_terrain.gd` holds the shared bump function.
const Index := preload("res://scripts/forest_terrain.gd")
const WIDTH := Index.WIDTH
const PACE := Index.PACE
## A forest track stops this far from the middle of an asphalt junction.
const JUNCTION_CLEAR := 28.0


## Lifts and tilts a vehicle frame (map pixels, forward and sideways unit vectors in 3D
## basis terms) so it rides the bumps under its four corners.
static func shake(index: Index, frame: Transform3D, scale: float, half_length := 14.0, half_width := 8.0) -> Transform3D:
	var at := Vector2(frame.origin.x, frame.origin.z) / scale
	var forward := Vector2(frame.basis.x.x, frame.basis.x.z).normalized()
	var side := Vector2(frame.basis.z.x, frame.basis.z.z).normalized()
	var front := index.bump(at + forward * half_length)
	var rear := index.bump(at - forward * half_length)
	var left := index.bump(at - side * half_width)
	var right := index.bump(at + side * half_width)
	if front + rear + left + right <= 0.0: return frame
	var pitch := atan2(front - rear, 2.0 * half_length * scale)
	var roll := -atan2(right - left, 2.0 * half_width * scale)
	var result := frame
	result.basis = frame.basis * Basis(Vector3.BACK, pitch) * Basis(Vector3.RIGHT, roll)
	result.origin.y += (front + rear + left + right) * 0.25
	return result


## Dirt, wheel ruts and stones for the map.
static func draw(canvas, strokes: Array, winter: bool) -> void:
	var Stroke := preload("res://scripts/stream_art.gd")
	var dirt := Color("e2ddd0") if winter else Color("a38a63")
	var rut := Color("c9c5b8") if winter else Color("84694a")
	for stroke in strokes:
		var points: PackedVector2Array = stroke
		if points.size() < 2: continue
		Stroke.ribbon(canvas, points, WIDTH, dirt)
		for side in [-1.0, 1.0]:
			canvas.draw_polyline(_shifted(points, side * 11.0), rut, 4.0, true)
		var along: PackedFloat32Array = Index.lengths(points)
		var stones := PackedVector2Array()
		var at := 18.0
		var index := 0
		while at < along[-1] - 10.0:
			while index < points.size() - 2 and along[index + 1] < at: index += 1
			var direction: Vector2 = (points[index + 1] - points[index]).normalized()
			var spot: Vector2 = points[index] + direction * (at - along[index])
			var shift := sin(at * 1.7) * 18.0
			stones.append(spot + direction.orthogonal() * shift)
			at += 26.0
		for spot in stones:
			canvas.draw_circle(spot, 3.0, Color("b9b4a6") if winter else Color("c0b49b"))
			canvas.draw_circle(spot + Vector2(1, 1), 1.6, Color("9a9588") if winter else Color("7d6a50"))


static func _shifted(points: PackedVector2Array, offset: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in points.size():
		var previous := points[maxi(i - 1, 0)]
		var next := points[mini(i + 1, points.size() - 1)]
		var direction := (next - previous).normalized()
		result.append(points[i] + direction.orthogonal() * offset)
	return result
