extends RefCounted
## Gate geometry in the crossing's local frame: the railway runs along X.
## Benchmark A/B and test counters for the 2D crossing drawing (B1C). Static state
## lives in this RefCounted script: static vars on the Node scripts kept their
## script graph alive at exit in the headless view suite.
static var skip_culled_draws := true
static var skipped_draws := 0       # RailFeature kind == "crossing"
static var drawn := 0
static var rail_skipped_draws := 0  # RailCrossings diamonds and buffer stops
static var rail_drawn := 0
const Track := preload("res://scripts/track.gd")
const WIDTH := 62.0


static func sine(direction: Vector2) -> float:
	return maxf(0.02, absf(direction.normalized().y))


## Along-track centre distance a standing train must keep from a crossing
## point before its nearest vehicle body clears the car corridor beside it:
## the body segment end (18 px toward the crossing from the vehicle centre)
## must stay at least train half 15 + car half 9 + lane offset 13 + margin 6
## from the nearest car lane line, which happens at sine(angle) per px along
## the track. At a right angle the plain 72.5 px window already covers it.
## Deliberately uncapped (sine floors at 0.02): at very flat angles a train
## may not fit this far from an earlier crossing, and then it simply cannot
## stand clear there - callers keep that gate shut instead (see
## train_crossing_limit), rather than pretending a capped window is clear.
static func train_clearance(direction: Vector2) -> float:
	return maxf(72.5, 18.0 + (15.0 + 9.0 + 13.0 + 6.0) / sine(direction))


static func approach(direction: Vector2) -> float:
	return Track.BED_HALF / sine(direction) + 24.0


static func arm(direction: Vector2) -> Vector2:
	# Span both road shoulders along the rails, including an oblique road.
	return Vector2(-1 if direction.y >= 0 else 1, 0) * WIDTH / sine(direction)


static func post(origin: Vector2, direction: Vector2, side: int) -> Vector2:
	return origin + direction.normalized() * side * approach(direction) - arm(direction) * side * 0.5
