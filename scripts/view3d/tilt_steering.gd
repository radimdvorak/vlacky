extends RefCounted
## Pure tilt-steering processor for Free Drive (Stage B): turns the
## device gravity/accelerometer vector into a normalized steer value.
## Deterministic and headless-testable through injected seams:
## `sensor_source` returns {gravity, accel, orientation} and
## `platform_supported` reports hardware support. Godot 4.7.2 on
## Android already rotates sensor vectors into screen coordinates
## (and negates them) before `Input.get_gravity()` sees them, so the
## screen-right component is simply `vec.x` on every device: held
## upright (0, -9.81, 0), flat face-up (0, 0, -9.81), tilted right
## gives g.x > 0. `screen_right_component` stays the single isolated
## hook for any future device quirk.

const TAU_SEC := 0.055
const DEAD_ZONE_RAD := 3.0 * PI / 180.0
## Full lock this far past the dead zone, at 19.5 degrees with the default sensitivity.
const FULL_LOCK_RAD := 16.5 * PI / 180.0
const NEUTRAL_LIMIT_RAD := 25.0 * PI / 180.0
const FLIP_GUARD_SECONDS := 0.25
const UNAVAILABLE_AFTER_SECONDS := 0.6
const MIN_VECTOR_SQUARED := 0.01
## A one-frame vector jump past this angle (or a direction dot below
## -0.25) is a physical 180-degree flip, not a hand tilt.
const FLIP_JUMP_RAD := 55.0 * PI / 180.0
## Post-dead-zone output starts here so FreeDrive.curved_steer (which
## itself dead-zones at 0.05) responds right outside our dead zone.
const STEER_FLOOR := 0.05
## The inverse of FreeDrive.STEER_CURVE: that curve is meant for the wheel, where it calms
## small turns; a hand tilts far less, so what steers the car grows evenly with the tilt.
const RESPONSE := 1.0 / 1.25

var sensor_source: Callable
var platform_supported: Callable
var sensitivity := 1.0:
	set(value):
		sensitivity = clampf(value, 0.6, 1.6) if is_finite(value) else 1.0

var _active := false
var _unavailable := false
var _runtime_failed := false
var _suspended := false
var _pending_recalibrate := true
var _has_filter := false
var _filtered_rad := 0.0
var _neutral_rad := 0.0
var _output := 0.0
var _valid_samples := 0
var _zero_elapsed := 0.0
## Seconds since the last valid sample (invalid steps accumulate,
## valid samples reset): the vector-flip check only trusts reversals
## seen within this window, so a reversal after a long sensor gap is
## treated as fresh motion, not a flip (orientation changes still
## count across gaps).
var _since_last_valid := 0.0
var _flip_guard := 0.0
var _last_orientation := -1
var _prev_gravity_vec := Vector3.ZERO
var _prev_raw_rad := 0.0
var _has_prev_sample := false


## The screen-right component of a Godot sensor vector. Godot 4.7.2
## already delivers screen coordinates, so this is vec.x for every
## orientation; do not negate for reverse landscape here.
static func screen_right_component(vec: Vector3, _orientation: int) -> float:
	return vec.x


## Lap-and-upright stable roll angle: asin stays smooth both held
## upright and resting nearly flat on a lap.
static func raw_angle_rad(vec: Vector3, orientation: int) -> float:
	var right := screen_right_component(vec, orientation)
	return asin(clampf(right / maxf(vec.length(), 0.001), -1.0, 1.0))


func is_supported() -> bool:
	if platform_supported.is_valid():
		return bool(platform_supported.call())
	if sensor_source.is_valid():
		return true
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


## False once sensors have died at runtime (persistent zero/invalid
## samples) until the next activation or an explicit reset, so the
## mode picker can stop offering a tilt that keeps falling back.
func is_tilt_selectable() -> bool:
	return is_supported() and not _runtime_failed


func reset_runtime_availability() -> void:
	_runtime_failed = false
	_unavailable = false
	_zero_elapsed = 0.0


func is_available() -> bool:
	return _active and not _unavailable and is_supported()


func is_unavailable() -> bool:
	return _unavailable


func is_suspended() -> bool:
	return _suspended


func is_active() -> bool:
	return _active


## Arms recalibration on the next valid sample without touching
## suspension (owned by the HUD's set_suspended): used by cancel_all
## so an interrupted hold never steers on a stale neutral.
func arm_recalibration() -> void:
	_pending_recalibrate = true


func output() -> float:
	return _output


func neutral_rad() -> float:
	return _neutral_rad


func filtered_rad() -> float:
	return _filtered_rad


func valid_sample_count() -> int:
	return _valid_samples


func zero_elapsed() -> float:
	return _zero_elapsed


## Enters (or re-enters) tilt mode: calibrates neutral from the current
## sample when one is already valid, otherwise arms calibration until
## the first valid sample arrives. Retries sensors cleanly, including
## clearing a previous runtime failure.
func activate() -> void:
	_active = true
	_suspended = false
	_unavailable = false
	_runtime_failed = false
	_zero_elapsed = 0.0
	_since_last_valid = 0.0
	_valid_samples = 0
	_flip_guard = 0.0
	_output = 0.0
	_last_orientation = -1
	_has_prev_sample = false
	_has_filter = false
	if not is_supported():
		_unavailable = true
		_pending_recalibrate = true
		return
	var sample := _read_sample()
	if bool(sample.valid):
		_valid_samples += 1
		_remember_valid(sample)
		_capture_from(raw_angle_rad(sample.vector, _last_orientation))
	else:
		_pending_recalibrate = true


func deactivate() -> void:
	_active = false
	_output = 0.0


## Pause/backgrounding: stop sampling entirely and zero the output.
## `resume()` re-arms recalibration so the posture held after the
## pause becomes the fresh neutral instead of steering on stale zero.
func suspend() -> void:
	_suspended = true
	_output = 0.0


func resume() -> void:
	if not _suspended:
		return
	_suspended = false
	_pending_recalibrate = true
	_output = 0.0


## Re-captures neutral zero from the current sample (tap on the tilt
## bar); without a valid sample, re-arms pending calibration.
func calibrate_now() -> void:
	if not _active:
		_active = true
	var sample := _read_sample()
	if bool(sample.valid):
		_valid_samples += 1
		_zero_elapsed = 0.0
		_since_last_valid = 0.0
		_remember_valid(sample)
		_capture_from(raw_angle_rad(sample.vector, _last_orientation))
		_output = 0.0
	else:
		_pending_recalibrate = true


func step(delta: float) -> float:
	if not _active or _suspended:
		return _output if is_finite(_output) else 0.0
	if _unavailable:
		return 0.0
	if not is_supported():
		_unavailable = true
		_output = 0.0
		return 0.0
	if delta <= 0.0:
		# No time passes: never overwrite an initialized filter with a
		# raw sample or advance any timer. Only first-initialize once.
		if not _has_filter:
			var init_sample := _read_sample()
			if bool(init_sample.valid):
				_remember_valid(init_sample)
				_capture_from(raw_angle_rad(init_sample.vector, _last_orientation))
				_output = _output_for(_filtered_rad - _neutral_rad)
		return _output if is_finite(_output) else 0.0
	var sample := _read_sample()
	var valid := bool(sample.valid)
	var orientation := int(sample.orientation)
	var raw := 0.0
	var flipped := false
	if valid:
		raw = raw_angle_rad(sample.vector, orientation)
		# Orientation changes count only between valid samples, so a
		# zero sample in between cannot hide the flip. On Android
		# SENSOR_LANDSCAPE the reported orientation may also stay
		# constant across a physical flip (Godot #114840), so a sudden
		# one-frame vector reversal triggers the same guard.
		if _has_prev_sample and _last_orientation != -1 and orientation != -1 and orientation != _last_orientation:
			flipped = true
		if _has_prev_sample and _since_last_valid + delta <= FLIP_GUARD_SECONDS:
			var dir: Vector3 = sample.vector.normalized()
			var prev_dir: Vector3 = _prev_gravity_vec.normalized()
			if dir.dot(prev_dir) < -0.25 or absf(raw - _prev_raw_rad) > FLIP_JUMP_RAD:
				flipped = true
			# Near-flat, a 180-degree screen-plane flip keeps gravity
			# mostly along -Z, so the 3D dot stays positive and the
			# raw jump stays under the threshold; the (x, y)
			# projection reversal is the reliable signature there.
			var prev_xy := Vector2(_prev_gravity_vec.x, _prev_gravity_vec.y)
			var cur_xy := Vector2(sample.vector.x, sample.vector.y)
			if prev_xy.length() >= 1.5 and cur_xy.length() >= 1.5 and prev_xy.normalized().dot(cur_xy.normalized()) < -0.70:
				flipped = true
	if flipped:
		_flip_guard = FLIP_GUARD_SECONDS
		_pending_recalibrate = true
	var guard_at_start := _flip_guard > 0.0
	var damp_delta := 0.0
	if guard_at_start:
		# Split the step at guard expiry and damp the old output
		# smoothly toward zero instead of snapping it in one frame.
		damp_delta = minf(delta, _flip_guard)
		_flip_guard -= damp_delta
		_output *= exp(-10.0 * damp_delta)
		if absf(_output) < 0.01:
			_output = 0.0
	var rest_delta := delta - damp_delta
	if valid:
		_valid_samples += 1
		_zero_elapsed = 0.0
		_remember_valid(sample)
		if _pending_recalibrate:
			# First valid sample after a flip or resume: drop stale
			# EMA history and baseline neutral on it cleanly. Zero
			# samples never reach here, so they cannot clear this.
			_capture_from(raw)
		elif _has_filter:
			var ema_delta := rest_delta if guard_at_start else delta
			if ema_delta > 0.0:
				var alpha := 1.0 - exp(-ema_delta / TAU_SEC)
				_filtered_rad += (raw - _filtered_rad) * alpha
		else:
			_capture_from(raw)
		# The expiry frame still processes its remainder: with the
		# guard spent mid-step, output settles from the recalibrated
		# neutral in this same frame instead of lingering a frame.
		if not guard_at_start or rest_delta > 0.0:
			_output = _output_for(_filtered_rad - _neutral_rad)
		_since_last_valid = 0.0
	else:
		_zero_elapsed += delta
		_since_last_valid += delta
		var decay_delta := rest_delta if guard_at_start else delta
		if decay_delta > 0.0:
			_output *= exp(-8.0 * decay_delta)
			if absf(_output) < 0.001:
				_output = 0.0
		if _zero_elapsed >= UNAVAILABLE_AFTER_SECONDS:
			_unavailable = true
			_runtime_failed = true
			_output = 0.0
	if not is_finite(_output):
		_output = 0.0
	return _output


func _remember_valid(sample: Dictionary) -> void:
	var orientation := int(sample.orientation)
	if orientation != -1:
		_last_orientation = orientation
	_prev_gravity_vec = sample.vector
	_prev_raw_rad = raw_angle_rad(sample.vector, orientation)
	_has_prev_sample = true


func _capture_from(raw: float) -> void:
	_neutral_rad = clampf(raw, -NEUTRAL_LIMIT_RAD, NEUTRAL_LIMIT_RAD)
	_filtered_rad = raw
	_has_filter = true
	_pending_recalibrate = false


func _output_for(relative: float) -> float:
	var dead := DEAD_ZONE_RAD + 0.0001
	if absf(relative) <= dead:
		return 0.0
	var sens := clampf(sensitivity, 0.6, 1.6) if is_finite(sensitivity) else 1.0
	var full := FULL_LOCK_RAD / sens
	var mag := clampf((absf(relative) - dead) / full, 0.0, 1.0)
	var value := signf(relative) * lerpf(STEER_FLOOR, 1.0, pow(mag, RESPONSE))
	return value if is_finite(value) else 0.0


static func _finite(vec: Vector3) -> bool:
	return is_finite(vec.x) and is_finite(vec.y) and is_finite(vec.z)


func _read_sample() -> Dictionary:
	var gravity := Vector3.ZERO
	var accel := Vector3.ZERO
	var orientation := -1
	if sensor_source.is_valid():
		var data = sensor_source.call()
		if data is Dictionary:
			if data.get("gravity") is Vector3:
				gravity = data.gravity
			if data.get("accel") is Vector3:
				accel = data.accel
			orientation = int(data.get("orientation", -1))
	else:
		gravity = Input.get_gravity()
		accel = Input.get_accelerometer()
		orientation = DisplayServer.screen_get_orientation()
	var vec := Vector3.ZERO
	var valid := false
	if _finite(gravity) and gravity.length_squared() >= MIN_VECTOR_SQUARED:
		vec = gravity
		valid = true
	elif _finite(accel) and accel.length_squared() >= MIN_VECTOR_SQUARED:
		vec = accel
		valid = true
	return {"vector": vec, "valid": valid, "orientation": orientation}
