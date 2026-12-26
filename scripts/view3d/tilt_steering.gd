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

const TAU_SEC := 0.08
const DEAD_ZONE_RAD := 4.5 * PI / 180.0
const FULL_LOCK_RAD := 26.0 * PI / 180.0
const NEUTRAL_LIMIT_RAD := 25.0 * PI / 180.0
const FLIP_GUARD_SECONDS := 0.25
const UNAVAILABLE_AFTER_SECONDS := 0.6
const MIN_VECTOR_SQUARED := 0.01
## Post-dead-zone output starts here so FreeDrive.curved_steer (which
## itself dead-zones at 0.05) responds right outside our dead zone.
const STEER_FLOOR := 0.05

var sensor_source: Callable
var platform_supported: Callable
var sensitivity := 1.0:
	set(value):
		sensitivity = clampf(value, 0.6, 1.6)

var _active := false
var _unavailable := false
var _pending_calibration := true
var _filtered_rad := 0.0
var _neutral_rad := 0.0
var _output := 0.0
var _valid_samples := 0
var _zero_elapsed := 0.0
var _flip_guard := 0.0
var _last_orientation := -1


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


func is_available() -> bool:
	return _active and not _unavailable and is_supported()


func is_unavailable() -> bool:
	return _unavailable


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
## the first valid sample arrives.
func activate() -> void:
	_active = true
	_unavailable = false
	_zero_elapsed = 0.0
	_valid_samples = 0
	_flip_guard = 0.0
	_output = 0.0
	_last_orientation = -1
	if not is_supported():
		_unavailable = true
		_pending_calibration = true
		return
	var sample := _read_sample()
	_last_orientation = int(sample.orientation)
	if bool(sample.valid):
		_valid_samples += 1
		_capture_from(raw_angle_rad(sample.vector, _last_orientation))
	else:
		_pending_calibration = true


func deactivate() -> void:
	_active = false
	_output = 0.0


## Re-captures neutral zero from the current sample (tap on the tilt
## bar); without a valid sample, re-arms pending calibration.
func calibrate_now() -> void:
	if not _active:
		_active = true
	var sample := _read_sample()
	_last_orientation = int(sample.orientation)
	if bool(sample.valid):
		_valid_samples += 1
		_zero_elapsed = 0.0
		_capture_from(raw_angle_rad(sample.vector, _last_orientation))
		_output = 0.0
	else:
		_pending_calibration = true


func step(delta: float) -> float:
	if not _active:
		return _output
	if _unavailable:
		return 0.0
	if not is_supported():
		_unavailable = true
		_output = 0.0
		return 0.0
	var sample := _read_sample()
	var orientation := int(sample.orientation)
	var flipped := false
	if _last_orientation != -1 and orientation != -1 and orientation != _last_orientation:
		flipped = true
		_flip_guard = FLIP_GUARD_SECONDS
	if orientation != -1:
		_last_orientation = orientation
	if _flip_guard > 0.0 and delta > 0.0:
		_flip_guard = maxf(0.0, _flip_guard - delta)
	if bool(sample.valid):
		_valid_samples += 1
		_zero_elapsed = 0.0
		var raw := raw_angle_rad(sample.vector, orientation)
		if _pending_calibration or flipped:
			# First sample or a 180-degree orientation flip: baseline
			# neutral cleanly so steering never snaps sideways.
			_capture_from(raw)
		elif delta > 0.0:
			var alpha := 1.0 - exp(-delta / TAU_SEC)
			_filtered_rad += (raw - _filtered_rad) * alpha
		else:
			_filtered_rad = raw
		_output = _output_for(_filtered_rad - _neutral_rad)
		if _flip_guard > 0.0:
			_output *= 1.0 - 0.75 * (_flip_guard / FLIP_GUARD_SECONDS)
	else:
		if delta > 0.0:
			_zero_elapsed += delta
			_output *= exp(-8.0 * delta)
			if absf(_output) < 0.001:
				_output = 0.0
		if _zero_elapsed >= UNAVAILABLE_AFTER_SECONDS:
			_unavailable = true
			_output = 0.0
	return _output


func _capture_from(raw: float) -> void:
	_neutral_rad = clampf(raw, -NEUTRAL_LIMIT_RAD, NEUTRAL_LIMIT_RAD)
	_filtered_rad = raw
	_pending_calibration = false


func _output_for(relative: float) -> float:
	if absf(relative) <= DEAD_ZONE_RAD:
		return 0.0
	var full := FULL_LOCK_RAD / clampf(sensitivity, 0.6, 1.6)
	var mag := clampf((absf(relative) - DEAD_ZONE_RAD) / full, 0.0, 1.0)
	return signf(relative) * lerpf(STEER_FLOOR, 1.0, mag)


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
