extends RefCounted
## Pure 2D day palette (Astronomical Sky II-D2D): keyframes for Morning/Day/
## Evening/Night, continuous blends between neighbours, moonlight modulation
## of the night veil and the effective lamp strength. No nodes, no world
## access: callers pass every input, so II-C can later feed real astronomy
## values (phase blend, moon_light, lights_on from DayLight) without a
## redesign. Atmosphere is the only consumer today.
##
## Day and Evening keyframes reproduce the 0.38.0 look exactly (veil colours
## and glow alphas below are the legacy values, pinned by tests). The night
## variants (subtle/storybook/vivid, mirroring the Etapa I sky style names,
## plus moonlit) differ only at Night; Morning is variant-independent except
## for moonlit, which also recolours the dawn.
##
## Two veil modes: "mix" is the classic translucent rect (all legacy and
## subtle/storybook/vivid frames); "mul" (moonlit night and dawn) is a
## multiplicative tint — the ground keeps its own values scaled toward blue
## (night) or warm gold (dawn) instead of being washed toward a flat colour,
## plus a faint additive `lift` rect so shadows never crush to black. The
## caller draws mul/lift/glow on separate blended nodes (see Atmosphere).
## Blends across the mode boundary stay continuous: both layers are always
## returned weighted (`veil_mix` with alpha carried by the mix phase
## weights, `veil_mul` lerped toward white identity by the mul weights), so
## no 50 % switch ever jumps the picture. `veil`/`veil_mode` remain as the
## dominant-mode view for single-phase callers.

const PHASES := ["morning", "day", "evening", "night"]
const VARIANTS := ["subtle", "storybook", "vivid", "moonlit"]
const DEFAULT_VARIANT := "moonlit"
const DEFAULT_MOON_LIGHT := 0.5
const CLOUDY_WEATHER := ["rain", "snow", "fog"]
## Hard readability ceiling for the night veil alpha in every variant and at
## both moon extremes: at least a third of the ground always stays visible.
const MAX_NIGHT_ALPHA := 0.68

# Legacy 0.38.0 values (scripts/atmosphere.gd before II-D2D).
const LEGACY_EVENING_VEIL := Color(0.08, 0.13, 0.25, 0.38)
const LEGACY_NIGHT_VEIL := Color(0.05, 0.10, 0.24, 0.52)
const LEGACY_LAMP_POOL := Color(1, 0.82, 0.48, 0.045)
const LEGACY_LAMP_CORE := Color(1, 0.94, 0.68, 0.9)
const LEGACY_TRAIN_GLOW := Color(1, 0.85, 0.4, 0.18)
const LEGACY_TRAIN_CORE := Color(1, 0.94, 0.65, 0.42)
const LEGACY_STATION_GLOW := Color(1, 0.8, 0.4, 0.16)
const LEGACY_CAR_GLOW_ALPHA := 0.16
const LEGACY_CAR_BRAKE_ALPHA := 0.26
const LEGACY_CAR_CORE := Color(1, 0.16, 0.14, 0.95)
const WINDOW_HALO := Color(1, 0.8, 0.45, 1)


## Single-phase blend (the only kind II-D2D feeds from WorldState today).
static func blend_for(phase: String) -> Dictionary:
	return {phase: 1.0} if phase in PHASES else {"day": 1.0}


## Blend between two neighbouring phases; t=0 is `from_phase`, t=1 `to_phase`.
static func blend_between(from_phase: String, to_phase: String, t: float) -> Dictionary:
	var blend := {}
	if from_phase in PHASES and t < 1.0:
		blend[from_phase] = clampf(1.0 - t, 0.0, 1.0)
	if to_phase in PHASES and t > 0.0:
		blend[to_phase] = clampf(t, 0.0, 1.0)
	return blend if not blend.is_empty() else {"day": 1.0}


## Clamp unknown/negative weights and renormalise to sum 1 (day on garbage).
static func normalize_blend(blend: Dictionary) -> Dictionary:
	var weights := {}
	var total := 0.0
	for phase in PHASES:
		var weight := clampf(float(blend.get(phase, 0.0)), 0.0, 1.0)
		if weight > 0.0:
			weights[phase] = weight
			total += weight
	if total <= 0.0:
		return {"day": 1.0}
	for phase in weights.keys():
		weights[phase] = weights[phase] / total
	return weights


## Keyframes for one variant. Night carries separate new/full-moon veils;
## every other phase is identical across variants.
static func keyframes(variant: String) -> Dictionary:
	var night := _night_keyframe(variant)
	return {
		"morning": _morning_keyframe(variant == "moonlit"),
		"day": _day_keyframe(),
		"evening": _evening_keyframe(),
		"night": night,
	}


static func _glow_set(pool: Color, core: Color, radius: float, window_glow: float, train_glow: Color, train_core: Color, station_glow: Color, car_lights: float) -> Dictionary:
	return {
		"lamp_pool": pool, "lamp_core": core, "lamp_radius": radius,
		"window_glow": window_glow, "window_halo": WINDOW_HALO,
		"train_glow": train_glow, "train_core": train_core,
		"station_glow": station_glow, "car_lights": car_lights,
	}


static func _day_keyframe() -> Dictionary:
	var frame := _glow_set(LEGACY_LAMP_POOL, LEGACY_LAMP_CORE, 1.0, 0.0, LEGACY_TRAIN_GLOW, LEGACY_TRAIN_CORE, LEGACY_STATION_GLOW, 1.0)
	frame["veil"] = Color(0, 0, 0, 0)
	frame["veil_mode"] = "mix"
	frame["lift"] = Color(0, 0, 0, 0)
	frame["lights"] = 0.0
	return frame


static func _evening_keyframe() -> Dictionary:
	var frame := _glow_set(LEGACY_LAMP_POOL, LEGACY_LAMP_CORE, 1.0, 0.0, LEGACY_TRAIN_GLOW, LEGACY_TRAIN_CORE, LEGACY_STATION_GLOW, 1.0)
	frame["veil"] = LEGACY_EVENING_VEIL
	frame["veil_mode"] = "mix"
	frame["lift"] = Color(0, 0, 0, 0)
	frame["lights"] = 1.0
	return frame


static func _morning_keyframe(moonlit := false) -> Dictionary:
	# Rose-gold dawn wash over the day art (not the reversed evening: pale
	# and warm, low alpha), cooler blue deepening comes from the art itself
	# looking pale under it. Lamps still burn at 55 % and fade out. The
	# moonlit dawn multiplies a warm gold tint instead and lifts with a
	# whisper of additive gold, so the art keeps its sparkle.
	var frame := _glow_set(Color(1, 0.82, 0.48, 0.09), LEGACY_LAMP_CORE, 1.0, 0.35, LEGACY_TRAIN_GLOW, LEGACY_TRAIN_CORE, LEGACY_STATION_GLOW, 1.0)
	if moonlit:
		frame["veil"] = Color(1.0, 0.82, 0.62, 1.0)
		frame["veil_mode"] = "mul"
		frame["lift"] = Color(1.0, 0.82, 0.52, 0.06)
	else:
		frame["veil"] = Color(0.52, 0.31, 0.26, 0.34)
		frame["veil_mode"] = "mix"
		frame["lift"] = Color(0, 0, 0, 0)
	frame["lights"] = 0.55
	return frame


static func _night_keyframe(variant: String) -> Dictionary:
	var frame: Dictionary
	match variant:
		"moonlit":
			# Multiplicative moonlight: the art is scaled toward blue, so
			# grass goes dark blue-green and contrast survives; a faint
			# additive lift (stronger at full moon) keeps new moon off black.
			frame = _glow_set(Color(1, 0.81, 0.46, 0.08), Color(1, 0.95, 0.70, 0.95), 1.25, 0.7, Color(1, 0.84, 0.39, 0.27), Color(1, 0.94, 0.65, 0.54), Color(1, 0.80, 0.40, 0.23), 1.4)
			frame["veil_new"] = Color(0.34, 0.42, 0.68, 1.0)
			frame["veil_full"] = Color(0.46, 0.55, 0.80, 1.0)
			frame["veil_mode"] = "mul"
			frame["lift_new"] = Color(0.10, 0.14, 0.24, 0.10)
			frame["lift_full"] = Color(0.14, 0.18, 0.30, 0.12)
		"subtle":
			frame = _glow_set(Color(1, 0.83, 0.50, 0.055), LEGACY_LAMP_CORE, 1.05, 0.35, LEGACY_TRAIN_GLOW, LEGACY_TRAIN_CORE, LEGACY_STATION_GLOW, 1.0)
			frame["veil_new"] = Color(0.05, 0.10, 0.29, 0.50)
			frame["veil_full"] = Color(0.11, 0.17, 0.37, 0.44)
		"vivid":
			frame = _glow_set(Color(1, 0.80, 0.44, 0.09), Color(1, 0.95, 0.70, 0.95), 1.32, 0.85, Color(1, 0.84, 0.38, 0.30), Color(1, 0.94, 0.65, 0.58), Color(1, 0.80, 0.40, 0.26), 1.5)
			frame["veil_new"] = Color(0.025, 0.06, 0.24, 0.66)
			frame["veil_full"] = Color(0.09, 0.15, 0.36, 0.58)
		_:  # storybook (default malebná varianta)
			frame = _glow_set(Color(1, 0.81, 0.46, 0.07), Color(1, 0.95, 0.70, 0.95), 1.18, 0.6, Color(1, 0.84, 0.39, 0.24), Color(1, 0.94, 0.65, 0.50), Color(1, 0.80, 0.40, 0.20), 1.25)
			frame["veil_new"] = Color(0.02, 0.06, 0.27, 0.60)
			frame["veil_full"] = Color(0.08, 0.14, 0.38, 0.52)
	if not frame.has("veil_mode"):
		frame["veil_mode"] = "mix"
		frame["lift_new"] = Color(0, 0, 0, 0)
		frame["lift_full"] = Color(0, 0, 0, 0)
	frame["lights"] = 1.0
	return frame


## Sample the blended palette. `phase_blend` maps phase -> weight (see
## blend_for/blend_between); `moon_light` 0..1 (new..full, only bites at
## Night); `lights_on` is the caller's external lamp dimmer 0..1 (Atmosphere
## passes 1 today; II-C passes the sun-driven value). Returns the veil colour
## plus ready-to-draw glow colours with alphas already scaled by the
## effective lamp strength, `window_glow` 0..1, and `lights` the effective
## lamp strength itself (for the braking-dependent car rear alpha).
static func sample(phase_blend: Dictionary, moon_light: float, lights_on: float, season: String, weather: String, variant := DEFAULT_VARIANT) -> Dictionary:
	var weights := normalize_blend(phase_blend)
	var frames := keyframes(variant)
	var moon := clampf(moon_light, 0.0, 1.0)
	var cloudy := weather in CLOUDY_WEATHER
	var moon_eff := moon * (0.35 if cloudy else 1.0)
	var night_weight := float(weights.get("night", 0.0))
	var veil_mix := Color(0, 0, 0, 0)
	var veil_mul := Color(0, 0, 0, 0)
	var mix_weight := 0.0
	var mul_weight := 0.0
	var lift := Color(0, 0, 0, 0)
	var lights_factor := 0.0
	var lamp_pool := Color(0, 0, 0, 0)
	var lamp_core := Color(0, 0, 0, 0)
	var lamp_radius := 0.0
	var window_glow := 0.0
	var train_glow := Color(0, 0, 0, 0)
	var train_core := Color(0, 0, 0, 0)
	var station_glow := Color(0, 0, 0, 0)
	var car_lights := 0.0
	for phase in PHASES:
		var weight := float(weights.get(phase, 0.0))
		if weight <= 0.0:
			continue
		var frame: Dictionary = frames[phase]
		var frame_veil: Color = frame["veil_new"].lerp(frame["veil_full"], moon_eff) if phase == "night" else frame["veil"]
		var frame_lift: Color = frame["lift_new"].lerp(frame["lift_full"], moon_eff) if phase == "night" else frame["lift"]
		lift = _add_scaled(lift, frame_lift, weight)
		if frame["veil_mode"] == "mul":
			veil_mul = _add_scaled(veil_mul, frame_veil, weight)
			mul_weight += weight
		else:
			veil_mix = _add_scaled(veil_mix, frame_veil, weight)
			mix_weight += weight
		lights_factor += weight * float(frame["lights"])
		lamp_pool = _add_scaled(lamp_pool, frame["lamp_pool"], weight)
		lamp_core = _add_scaled(lamp_core, frame["lamp_core"], weight)
		lamp_radius += weight * float(frame["lamp_radius"])
		window_glow += weight * float(frame["window_glow"])
		train_glow = _add_scaled(train_glow, frame["train_glow"], weight)
		train_core = _add_scaled(train_core, frame["train_core"], weight)
		station_glow = _add_scaled(station_glow, frame["station_glow"], weight)
		car_lights += weight * float(frame["car_lights"])
	var lights := clampf(lights_on, 0.0, 1.0) * lights_factor
	# Both veil layers return weighted at once (review P1): the mix sum
	# keeps its alpha scaled by the mix weights, and the mul tint lerps
	# from white identity (mul_weight 0) to the full tint (mul_weight 1),
	# so every neighbouring blend composes to a neighbouring picture.
	var veil_mix_final := _season_and_weather(veil_mix, "mix", night_weight, season, cloudy)
	var veil_mul_final := Color(1, 1, 1, 1)
	if mul_weight > 0.0:
		var tint_avg := Color(veil_mul.r / mul_weight, veil_mul.g / mul_weight, veil_mul.b / mul_weight, 1.0)
		tint_avg = _season_and_weather(tint_avg, "mul", night_weight, season, cloudy)
		veil_mul_final = Color(1, 1, 1, 1).lerp(tint_avg, mul_weight)
	var veil_mode := "mul" if mul_weight >= mix_weight and mul_weight > 0.0 else "mix"
	var veil := veil_mul_final if veil_mode == "mul" else veil_mix_final
	return {
		"veil": veil,
		"veil_mode": veil_mode,
		"veil_mix": veil_mix_final,
		"veil_mul": veil_mul_final,
		"mix_weight": mix_weight,
		"mul_weight": mul_weight,
		"lift": lift,
		"lights": lights,
		"lamp_pool": Color(lamp_pool, lamp_pool.a * lights),
		"lamp_core": Color(lamp_core, lamp_core.a * lights),
		"lamp_radius": lamp_radius,
		"window_glow": clampf(window_glow, 0.0, 1.0) * lights,
		"window_halo": WINDOW_HALO,
		"train_glow": Color(train_glow, train_glow.a * lights),
		"train_core": Color(train_core, train_core.a * lights),
		"station_glow": Color(station_glow, station_glow.a * lights),
		"car_lights": car_lights,
		"car_glow": Color(1, 0.12, 0.06, LEGACY_CAR_GLOW_ALPHA * car_lights * lights),
		"car_core": Color(LEGACY_CAR_CORE, LEGACY_CAR_CORE.a * lights),
	}


static func _add_scaled(base: Color, add: Color, weight: float) -> Color:
	return Color(
		base.r + add.r * weight,
		base.g + add.g * weight,
		base.b + add.b * weight,
		base.a + add.a * weight)


## Winter snow at night must stay blue, neither day-bright nor grey: a touch
## more veil alpha and blue, scaled by the night weight so Evening keeps its
## exact legacy veil in every season. Cloudy weather hides the moon and
## greys the veil slightly (and lifts it, so fog/rain stay readable). The
## multiplicative veil instead deepens slightly in winter and greys under
## cloud (its alpha is always 1; the tint itself carries the strength).
static func _season_and_weather(veil: Color, veil_mode: String, night_weight: float, season: String, cloudy: bool) -> Color:
	if veil.a <= 0.0 or night_weight <= 0.0:
		return veil
	if veil_mode == "mul":
		var tint := veil
		if season == "winter":
			var deepen := 1.0 - 0.10 * night_weight
			tint = Color(tint.r * deepen, tint.g * deepen, minf(tint.b * (1.0 + 0.02 * night_weight), 1.0), 1.0)
		if cloudy:
			var lum := tint.get_luminance()
			var mix := 0.12 * night_weight
			tint = Color(lerpf(tint.r, lum, mix), lerpf(tint.g, lum, mix), lerpf(tint.b, lum, mix), 1.0)
		return tint
	var alpha := veil.a
	var blue := veil.b
	if season == "winter":
		alpha = minf(alpha * (1.0 + 0.05 * night_weight), MAX_NIGHT_ALPHA)
		blue = minf(blue * (1.0 + 0.08 * night_weight), 1.0)
	if cloudy:
		alpha *= 1.0 - 0.10 * night_weight
		var grey := veil.get_luminance()
		var mix := 0.15 * night_weight
		return Color(lerpf(veil.r, grey, mix), lerpf(veil.g, grey, mix), lerpf(blue, grey, mix), alpha)
	return Color(veil.r, veil.g, blue, alpha)


# --- CLI preview overrides (render/tool use only; never saved) -------------
# `--day-phase-preview=morning|day|evening|night`, `--moon-light=0..1`,
# `--day-palette-variant=subtle|storybook|vivid|moonlit`.

static func cli_preview_phase() -> String:
	return preview_phase_from_args(OS.get_cmdline_user_args())


static func cli_preview_moon_light() -> float:
	return preview_moon_light_from_args(OS.get_cmdline_user_args())


static func cli_preview_variant() -> String:
	return preview_variant_from_args(OS.get_cmdline_user_args())


static func preview_phase_from_args(args: PackedStringArray) -> String:
	for arg in args:
		if arg.begins_with("--day-phase-preview="):
			var phase := arg.trim_prefix("--day-phase-preview=")
			return phase if phase in PHASES else ""
	return ""


## -1 when the override is absent (callers fall back to DEFAULT_MOON_LIGHT).
static func preview_moon_light_from_args(args: PackedStringArray) -> float:
	for arg in args:
		if arg.begins_with("--moon-light="):
			var text := arg.trim_prefix("--moon-light=")
			return clampf(text.to_float(), 0.0, 1.0) if text.is_valid_float() else -1.0
	return -1.0


static func preview_variant_from_args(args: PackedStringArray) -> String:
	for arg in args:
		if arg.begins_with("--day-palette-variant="):
			var variant := arg.trim_prefix("--day-palette-variant=")
			return variant if variant in VARIANTS else DEFAULT_VARIANT
	return DEFAULT_VARIANT
