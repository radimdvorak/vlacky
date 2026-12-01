extends RefCounted
## Gate geometry in the crossing's local frame: the railway runs along X.
const Track := preload("res://scripts/track.gd")
const WIDTH := 62.0


static func sine(direction: Vector2) -> float:
	return maxf(0.02, absf(direction.normalized().y))


static func approach(direction: Vector2) -> float:
	return Track.BED_HALF / sine(direction) + 24.0


static func arm(direction: Vector2) -> Vector2:
	# Span both road shoulders along the rails, including an oblique road.
	return Vector2(-1 if direction.y >= 0 else 1, 0) * WIDTH / sine(direction)


static func post(origin: Vector2, direction: Vector2, side: int) -> Vector2:
	return origin + direction.normalized() * side * approach(direction) - arm(direction) * side * 0.5
