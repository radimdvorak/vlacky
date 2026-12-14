extends RefCounted
## Pure continuous daylight model (Astronomical Sky II-C): Sun/Moon
## geometry in, light parameters out. No Node, no renderer, no preloads
## outside scripts/astronomy/ (none at all). Main samples it at most
## ~4x/s; the views quantize and apply the result.
##
## Manual Day and Evening keyframes reproduce the 0.38.0 look exactly
## (values from the old WorldView._sync_environment branches, pinned by
## tests). Manual Morning is the new rose-gold dawn; Manual Night is the
## 0.38.0 midnight blue modulated by the Moon: the reference point is a
## half moon high up (the old unmodulated look), full moon is silvery
## brighter, new moon darker, with a fixed playable minimum from the
## ambient/ground terms; a Moon below the horizon gives no direct light
## and no shadow. In automatic mode the keyframes blend continuously by
## Sun altitude and direction (see `sample`).

const PHASES := ["morning", "day", "evening", "night"]
const CLOUDY_WEATHER := ["rain", "snow", "fog"]
## Shadow-mask hysteresis band (degrees of Sun altitude): the high mask
## set stays until the Sun drops below 12, the low set stays until it
## climbs above 18 — at most two set switches per automatic day.
const SHADOW_LOW_ENTER_DEG := 12.0
const SHADOW_LOW_EXIT_DEG := 18.0
## Automatic lamps burn while the Sun is below about +1.5 degrees.
const LIGHTS_ON_ALT_DEG := 1.5


## Effective direct moonlight 0..1: horizon fade times the artistically
## compressed illuminated fraction (new moon up still contributes a
## quarter of full moon), greyed down under cloud. 0 below the horizon.
static func moonlight(moon_alt_deg: float, moon_illuminated: float, weather: String) -> float:
	if moon_alt_deg <= 0.0:
		return 0.0
	var eff := clampf(moon_alt_deg / 12.0, 0.0, 1.0) * (0.25 + 0.75 * clampf(moon_illuminated, 0.0, 1.0))
	if weather in CLOUDY_WEATHER:
		eff *= 0.35
	return clampf(eff, 0.0, 1.0)


## Automatic phase from Sun altitude and travel direction, with
## direction-dependent twilight thresholds (hysteresis): Day from +10,
## Morning on the rise from -6, Evening on the fall down to -12, Night
## below -12 (on the rise, night holds until -6). `previous` is kept
## only as a fallback for out-of-range input.
static func derive_phase(sun_alt_deg: float, sun_rising: bool, previous := "") -> String:
	if not is_finite(sun_alt_deg):
		return previous if previous in PHASES else "day"
	if sun_alt_deg >= 10.0:
		return "day"
	if sun_alt_deg <= -12.0:
		return "night"
	if sun_rising:
		return "morning" if sun_alt_deg >= -6.0 else "night"
	return "evening"


static func _ramp(value: float, from: float, to: float) -> float:
	var t := clampf((value - from) / (to - from), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Continuous phase weights for the automatic cycle. Near the day's
## culmination the rising/setting branches cross-fade into each other
## (50/50 at the culmination altitude itself), so the light curve
## stays continuous even when the Sun culminates below the horizon or
## under the day threshold (polar twilight), where the two branches
## alone would jump between morning and evening colors at the flip.
static func auto_blend(sun_alt_deg: float, sun_rising: bool, culmination_alt_deg := NAN) -> Dictionary:
	if not is_finite(sun_alt_deg):
		return {"day": 1.0}
	var branch := _branch_blend(sun_alt_deg, sun_rising)
	if is_finite(culmination_alt_deg):
		var near := clampf(1.0 - (culmination_alt_deg - sun_alt_deg) / 4.0, 0.0, 1.0)
		if near > 0.0:
			var other := _branch_blend(sun_alt_deg, not sun_rising)
			var mixed: Dictionary = {}
			for phase in PHASES:
				mixed[phase] = (1.0 - 0.5 * near) * float(branch.get(phase, 0.0)) + 0.5 * near * float(other.get(phase, 0.0))
			return mixed
	return branch


static func _branch_blend(sun_alt_deg: float, sun_rising: bool) -> Dictionary:
	if sun_rising:
		if sun_alt_deg <= -18.0:
			return {"night": 1.0}
		if sun_alt_deg < -6.0:
			var t := _ramp(sun_alt_deg, -18.0, -6.0)
			return {"night": 1.0 - t, "morning": t}
		if sun_alt_deg < 8.0:
			var t := _ramp(sun_alt_deg, -6.0, 8.0)
			return {"morning": 1.0 - t, "day": t}
		return {"day": 1.0}
	if sun_alt_deg >= 8.0:
		return {"day": 1.0}
	if sun_alt_deg > 0.0:
		var t := _ramp(sun_alt_deg, 8.0, 0.0)
		return {"day": 1.0 - t, "evening": t}
	if sun_alt_deg > -12.0:
		var t := _ramp(sun_alt_deg, 0.0, -12.0)
		return {"evening": 1.0 - t, "night": t}
	return {"night": 1.0}


## One artistic keyframe. Day/Evening are the exact 0.38.0 branches
## (cloudy Day is its own legacy branch; Evening ignores soft/cloudy
## except the shadow strength). Night carries the Moon modulation.
static func keyframe(phase: String, weather: String, soft_daylight: bool, moon_alt_deg: float, moon_illuminated: float) -> Dictionary:
	var cloudy := weather in CLOUDY_WEATHER
	var eff := moonlight(moon_alt_deg, moon_illuminated, weather)
	match phase:
		"morning":
			if cloudy:
				return _frame(Color("c9cdd6"), 0.50, Color("f2cdb4"), 0.16, Color("93a3ba"), Color("dcbfae"),
					Color(0.80, 0.76, 0.74), Color(0.95, 0.95, 0.97), true, 0.13, 0.28, true, 0.25)
			return _frame(Color("c4bcd6"), 0.38, Color("ffbe8f"), 0.30, Color("7e97c6"), Color("f0b294"),
				Color(0.84, 0.71, 0.65), Color(1.24, 1.04, 0.94), true, 0.25, 0.28, true, 0.25)
		"evening":
			return _frame(Color("b6bfd7"), 0.32, Color("efbb94"), 0.28, Color("46598c"), Color("c99f9d"),
				Color(0.59, 0.48, 0.47), Color(0.80, 0.70, 0.59), true, 0.13 if cloudy else 0.25, 0.28, true, 0.5)
		"night":
			# Polish floor: the quadratic keeps the full-Moon end at the
			# old 1.33 (0.45 + 0.88) while lifting the dim end — a clear
			# new Moon (eff 0.25) gains ~19 % ambient/sun/shadow over
			# the old law and a Moon-down night (eff 0) stays within
			# +20 % of the old 0.45 floor, so distant tracks stay
			# readable without washing out the new/full difference.
			var k := 0.54 + 1.12 * eff - 0.33 * eff * eff
			var top := Color("182438") if cloudy else Color("0c1830")
			var horizon := Color("28364c") if cloudy else Color("1e3150")
			var bright := 0.70 + 0.50 * eff
			var frame := _frame(Color("7b95c4"), 0.21 * k, Color("9bb4dc"), 0.11 * k if moon_alt_deg > 0.0 else 0.0,
				_rgb_scaled(top, 0.78 + 0.35 * eff), _rgb_scaled(horizon, 0.78 + 0.35 * eff),
				_rgb_scaled(Color(0.13, 0.18, 0.30), bright), _rgb_scaled(Color(0.16, 0.22, 0.36), bright),
				true, 0.0, clampf(1.0 - 0.25 * eff, 0.0, 1.0), true, 1.0)
			frame["shadow_strength"] = (0.25 * k if moon_alt_deg > 0.0 else 0.0) * (0.52 if cloudy else 1.0)
			frame["moon_light"] = eff
			return frame
		_:
			if cloudy:
				return _frame(Color("d3d9de"), 0.58, Color("e8eef4"), 0.12, Color("9eaab6"), Color("cdd6dc"),
					Color(0.88, 0.93, 0.95), Color(0.97, 1.02, 1.05), false, 0.13, 0.0, false, 0.0)
			if soft_daylight:
				return _frame(Color("c5d0df"), 0.49, Color("fff0db"), 0.27, Color("86b6e4"), Color("dcebf0"),
					Color(1.10, 1.14, 1.09), Color(1.69, 1.85, 1.43), false, 0.3, 0.0, false, 0.0)
			return _frame(Color("b9c9e6"), 0.41, Color("ffeccc"), 0.36, Color("86b6e4"), Color("dcebf0"),
				Color(1.15, 1.18, 1.08), Color(1.77, 1.92, 1.41), false, 0.3, 0.0, false, 0.0)


static func _frame(ambient_color: Color, ambient_energy: float, sun_color: Color, sun_energy: float,
		sky_top: Color, sky_horizon: Color, ground_lit: Color, ground_far_lit: Color,
		shadow_low: bool, shadow_strength: float, star_visibility: float, lights_on: bool, twilight_factor: float) -> Dictionary:
	return {
		"ambient_color": ambient_color, "ambient_energy": ambient_energy,
		"sun_color": sun_color, "sun_energy": sun_energy,
		"sky_top": sky_top, "sky_horizon": sky_horizon,
		"ground_lit": ground_lit, "ground_far_lit": ground_far_lit,
		"shadow_low": shadow_low, "shadow_strength": shadow_strength,
		"star_visibility": star_visibility, "lights_on": lights_on,
		"twilight_factor": twilight_factor, "moon_light": 0.0,
	}


## Full sample: manual mode returns the phase keyframe verbatim (plus
## moon_light and the single-phase blend); automatic mode blends the
## keyframes by Sun altitude/direction. `shadow_low_prev` feeds the
## mask-set hysteresis (ignored in manual mode). `sun_az_deg` is part
## of the II-C input contract but unused for now: the key-light
## direction stays in the two S1 shadow steps (see ground_shadows).
static func sample(sun_alt_deg: float, sun_rising: bool, moon_alt_deg: float, moon_illuminated: float,
		automatic: bool, manual_phase: String, weather: String, soft_daylight: bool, shadow_low_prev := false, _sun_az_deg := 0.0,
		culmination_alt_deg := NAN, time_jump := false) -> Dictionary:
	var eff := moonlight(moon_alt_deg, moon_illuminated, weather)
	if not automatic:
		var phase := manual_phase if manual_phase in PHASES else "day"
		var frame := keyframe(phase, weather, soft_daylight, moon_alt_deg, moon_illuminated)
		frame["phase"] = phase
		frame["phase_blend"] = {phase: 1.0}
		frame["moon_light"] = eff
		frame["time_jump"] = time_jump
		frame["window_warmth"] = 1.0 if bool(frame["lights_on"]) else 0.0
		return frame
	var blend := auto_blend(sun_alt_deg, sun_rising, culmination_alt_deg)
	var frames := {}
	for phase in PHASES:
		frames[phase] = keyframe(phase, weather, soft_daylight, moon_alt_deg, moon_illuminated)
	var result := _frame(Color(0, 0, 0), 0.0, Color(0, 0, 0), 0.0, Color(0, 0, 0), Color(0, 0, 0),
		Color(0, 0, 0), Color(0, 0, 0), false, 0.0, 0.0, false, 0.0)
	for key in ["ambient_color", "sun_color", "sky_top", "sky_horizon", "ground_lit", "ground_far_lit"]:
		# Alpha starts at 0: the weights sum to 1, so an opaque Color()
		# start would leave the blended alpha at 2.
		var blended := Color(0, 0, 0, 0)
		for phase in PHASES:
			blended += _scaled(frames[phase][key], float(blend.get(phase, 0.0)))
		result[key] = blended
	for key in ["ambient_energy", "sun_energy", "shadow_strength", "star_visibility", "twilight_factor"]:
		var value := 0.0
		for phase in PHASES:
			value += float(frames[phase][key]) * float(blend.get(phase, 0.0))
		result[key] = value
	result["phase_blend"] = blend
	result["moon_light"] = eff
	result["time_jump"] = time_jump
	result["lights_on"] = is_finite(sun_alt_deg) and sun_alt_deg < LIGHTS_ON_ALT_DEG
	# Warm-window intensity for the 3D window glow (II-B wires the
	# material): follows the lamp threshold continuously — fully warm
	# in twilight/night, fading out as the Sun climbs past +1.5 deg in
	# automatic Morning, so windows never stay amber after lamps off.
	result["window_warmth"] = _ramp(sun_alt_deg, LIGHTS_ON_ALT_DEG, LIGHTS_ON_ALT_DEG - 4.0) if is_finite(sun_alt_deg) else 0.0
	if is_finite(sun_alt_deg):
		result["shadow_low"] = sun_alt_deg < SHADOW_LOW_EXIT_DEG if shadow_low_prev else sun_alt_deg < SHADOW_LOW_ENTER_DEG
	var dominant := "day"
	var best := -1.0
	for phase in PHASES:
		if float(blend.get(phase, 0.0)) > best:
			best = float(blend.get(phase, 0.0))
			dominant = phase
	result["phase"] = dominant
	return result


## Scales only the RGB channels (`Color * float` would scale alpha too
## and leave the night colors slightly non-opaque).
static func _rgb_scaled(color: Color, factor: float) -> Color:
	return Color(color.r * factor, color.g * factor, color.b * factor, color.a)


static func _scaled(color: Color, weight: float) -> Color:
	return Color(color.r * weight, color.g * weight, color.b * weight, color.a * weight)


## Quantized equality of two samples (the same steps WorldView applies
## with: colors 1/64, energies/strengths/star/twilight 0.01, moonlight
## 1/32, blend weights 1/64). Main bumps `WorldState.day_light_revision`
## only when this reports a change, so an unchanged revision guarantees
## an unchanged quantized view key at the same phase and weather.
static func sample_changed(previous: Dictionary, current: Dictionary) -> bool:
	if previous.is_empty() or current.is_empty():
		return previous.is_empty() != current.is_empty()
	if str(current.get("phase", "")) != str(previous.get("phase", "")):
		return true
	for key in ["sky_top", "sky_horizon", "ground_lit", "ground_far_lit", "ambient_color", "sun_color"]:
		if _color_quantized_changed(previous.get(key, Color(0, 0, 0)), current.get(key, Color(0, 0, 0))):
			return true
	for key in ["ambient_energy", "sun_energy", "shadow_strength", "star_visibility", "twilight_factor"]:
		if roundi(float(current.get(key, 0.0)) * 100.0) != roundi(float(previous.get(key, 0.0)) * 100.0):
			return true
	if roundi(float(current.get("moon_light", 0.0)) * 32.0) != roundi(float(previous.get("moon_light", 0.0)) * 32.0):
		return true
	if roundi(float(current.get("window_warmth", 0.0)) * 32.0) != roundi(float(previous.get("window_warmth", 0.0)) * 32.0):
		return true
	if bool(current.get("shadow_low", false)) != bool(previous.get("shadow_low", false)):
		return true
	if bool(current.get("lights_on", false)) != bool(previous.get("lights_on", false)):
		return true
	var current_blend: Dictionary = current.get("phase_blend", {})
	var previous_blend: Dictionary = previous.get("phase_blend", {})
	for phase in PHASES:
		if roundi(float(current_blend.get(phase, 0.0)) * 64.0) != roundi(float(previous_blend.get(phase, 0.0)) * 64.0):
			return true
	return false


static func _color_quantized_changed(a: Color, b: Color) -> bool:
	return roundi(a.r * 64.0) != roundi(b.r * 64.0) or roundi(a.g * 64.0) != roundi(b.g * 64.0) or roundi(a.b * 64.0) != roundi(b.b * 64.0)
