extends RefCounted
## Lowers the 3D picture's resolution when real frame times stay over budget and
## gives it back after a long calm stretch. It only decides; the view controller
## applies the scale. Frames are judged in windows, so a few hitches (shader
## compiles, a viewport resize) never trigger it.

## Fractions of the otherwise chosen resolution, one per level.
const SCALES := [1.0, 0.85, 0.7]
## After entering 3D, switching view or resizing the picture, frames are ignored.
const SETTLE_MSEC := 3000
const RESIZE_SETTLE_MSEC := 1500
## Frames per decision window (1.5 s at 60 FPS).
const WINDOW := 90
## More than this share of a window over budget lowers the resolution (the
## target is P95 within budget, which allows 5 %).
const OVER_SHARE := 0.05
## A projected-safe raise needs this long calm stretch. When unknown fixed CPU
## work makes that estimate too strict, a slower trial can test the real cost.
const CALM_MSEC := 15000
const PROBE_MSEC := 30000
const MAX_WAIT_MSEC := 120000
const CALM_LEVEL := 0.85
## Conservatively project the next step's pixel cost before giving it back.
const RAISE_HEADROOM := 0.95
const CALM_SHARE := 0.02
const OSCILLATION_MSEC := 20000
## One slow frame never counts as more than this many budgets.
const HITCH_CAP := 3.0

var budget_ms := 33.3
## Explicit FPS pacing is not GPU work. Preserve recovery at a frame cap too.
var frame_floor_ms := 0.0
var level := 0
var changes := 0
var _frames := PackedFloat32Array()
var _settled_at := 0
var _calm_since := -1
var _wait_msec := CALM_MSEC
var _last_raise := -1000000


func scale() -> float:
	return SCALES[level]


## Starts the settling period again (entering 3D or switching view).
func restart(now_msec: int) -> void:
	_frames.clear()
	_calm_since = -1
	_settled_at = now_msec + SETTLE_MSEC


## Ignores frames for a short while, e.g. after the picture was resized.
func defer(now_msec: int, msec := RESIZE_SETTLE_MSEC) -> void:
	_frames.clear()
	_settled_at = maxi(_settled_at, now_msec + msec)


## Adds one frame time; returns true when the level changed.
func feed(frame_ms: float, now_msec: int) -> bool:
	if now_msec < _settled_at: return false
	_frames.append(minf(frame_ms, budget_ms * HITCH_CAP))
	if _frames.size() < WINDOW: return false
	var over := 0
	var calm := 0
	var projected_calm := 0
	var calm_limit := budget_ms * CALM_LEVEL
	if level > 0:
		var pixel_ratio: float = pow(SCALES[level - 1] / SCALES[level], 2)
		calm_limit = minf(calm_limit, budget_ms * RAISE_HEADROOM / pixel_ratio)
		# At a cap the true work below the pacing floor cannot be inferred. A
		# cautious trial is allowed; a failed raise still backs off as usual.
		calm_limit = maxf(calm_limit, frame_floor_ms * 1.05)
	for frame in _frames:
		if frame > budget_ms: over += 1
		if frame > maxf(budget_ms * CALM_LEVEL, frame_floor_ms * 1.05): calm += 1
		if frame > calm_limit: projected_calm += 1
	_frames.clear()
	if float(over) / WINDOW > OVER_SHARE:
		_calm_since = -1
		if level >= SCALES.size() - 1: return false
		if now_msec - _last_raise < OSCILLATION_MSEC: _wait_msec = mini(_wait_msec * 2, MAX_WAIT_MSEC)
		level += 1
		changes += 1
		_settled_at = now_msec + RESIZE_SETTLE_MSEC
		return true
	if float(calm) / WINDOW > CALM_SHARE:
		_calm_since = -1
		return false
	if _calm_since < 0: _calm_since = now_msec
	var wait_msec := _wait_msec if float(projected_calm) / WINDOW <= CALM_SHARE else maxi(_wait_msec, PROBE_MSEC)
	if level > 0 and now_msec - _calm_since >= wait_msec:
		level -= 1
		changes += 1
		_last_raise = now_msec
		_calm_since = -1
		_settled_at = now_msec + RESIZE_SETTLE_MSEC
		return true
	return false
