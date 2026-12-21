extends RefCounted
## Shared pure visibility model for astronomical objects (Etapa III-D):
## twilight depth, Moon wash, weather and style preset in, star/planet/
## Milky Way visibility and magnitude limits out. No Node, no renderer,
## no preloads. This is the single visibility source of truth for the
## star sphere, the planets and the Milky Way (AstronomicalSky evaluates
## it once per sky update and feeds every layer from the one result;
## DayLight keeps governing landscape light, sky colours, windows,
## shadows and lamps). The planetarium stage (IV) consumes `evaluate`
## once per sky update and `object_visibility` per object.
##
## Twilight is modelled as a smooth limiting-magnitude curve over Sun
## altitude (civil -6 deg, nautical -12 deg, astronomical -18 deg are the
## reference stages, not switches): the faintest visible star deepens
## from about mag -1.5 at the horizon to 6.8 in full darkness, planets
## sit 3.2 mag deeper (Venus at mag -4 already shows against a civil-
## twilight sky while Mars and Saturn need a darker sky). A Moon above
## the horizon washes the limits back (full Moon high up: Milky Way at
## ~0.32x, bright stars still visible -- a full Moon never erases the
## whole sky); below the horizon the Moon has strictly no effect.
## Weather attenuates multiplicatively and deepens the limits' penalty:
## fog erases the Milky Way (and nearly all stars), rain and snow leave
## only bright breaks. Every output is continuous in Sun altitude, Moon
## altitude/illumination and the object angles: no step jumps.
##
## Manual mode (Etapa II phases): "night" is always full night darkness
## (Moon/weather still modulate), "evening"/"morning" sit at a fixed
## civil-twilight Sun altitude of -3.5 deg (Venus and Jupiter and the
## brightest stars visible, Milky Way absent), "day" hides everything.
## Automatic mode follows the real Sun altitude. Unknown weather reads
## as clear, unknown phase as day, unknown style as storybook.
##
## Etapa III deliberate shift (review 2): automatic mode does NOT reuse
## the Etapa II two-point linear curve (first stars at the manual
## evening's -3.5 deg / ~2.0 mag / ~0.28 straight to full night). It
## follows the real astronomical twilight stages instead: at sunset
## (0 deg) Venus is already emerging (planet visibility ~0.16, stars
## still 0), through civil twilight (-6 deg) the first bright stars
## appear (limit ~2.8 mag, star visibility ~0.39), by the end of
## nautical twilight (-12 deg) the constellations read clearly (limit
## ~5.5 mag, star visibility ~0.82, Milky Way just starting), and by
## astronomical nightfall (-18 deg) the sky is fully dark (limit
## ~6.6 mag, star visibility 1.0, Milky Way ~0.97). The manual phases
## keep the Etapa I/II contract above exactly (they pin the Sun at
## -3.5 deg / -25 deg / hidden, where the shallow curve points still
## reproduce evening ~0.28 at ~2.0 mag, night 1.0 and day 0.0); only
## the automatic curve between -6 deg and -18 deg sits deeper than
## the Etapa II linear interpolation would. STAR_LIMIT_POINTS below
## encodes exactly that: shallow points unchanged out to -6 deg, deep
## points pulled up so -12 deg lands at ~5.5 mag / ~0.82.

## Star limiting magnitude vs Sun altitude: Vector2(sun_alt_deg, limit).
## The shallow points are tuned to the Etapa I/II visual contract the
## star sphere shipped with: at the manual-twilight altitude (-3.5 deg)
## the storybook limit lands at ~2.0 mag, and the star-visibility
## exponent below maps that to ~0.28 (the first-bright-stars evening).
## The deep points were pulled up for Etapa III automatic mode (see
## the header): -9 deg -> 4.2, -12 deg -> 5.5 (star visibility ~0.82,
## constellations already clear at the end of nautical twilight),
## -15 deg -> 6.1, keeping the full 6.6-6.8 night-sky limit at and
## past astronomical nightfall (-18 deg). Manual phases never sample
## the deep points (they pin -3.5 deg / -25 deg), so their contract is
## untouched.
const STAR_LIMIT_POINTS: Array[Vector2] = [
	Vector2(2.0, -3.0), Vector2(0.0, -1.5), Vector2(-2.0, 0.6),
	Vector2(-4.0, 2.3), Vector2(-6.0, 2.8), Vector2(-9.0, 4.2),
	Vector2(-12.0, 5.5), Vector2(-15.0, 6.1), Vector2(-18.0, 6.6),
	Vector2(-30.0, 6.8),
]
## Star visibility-from-limit exponent (the planet curve keeps 1.6):
## 1.4 puts the ~2.0 mag evening limit at the 0.28 Etapa I/II evening
## star visibility and still saturates to 1 in full darkness.
const STAR_VIS_EXPONENT := 1.4
const PLANET_VIS_EXPONENT := 1.6
## Planets are visible this much fainter than the star limit (Venus/Jupiter
## punch through twilight that hides every star).
const PLANET_LIMIT_BONUS := 3.2
## Manual-mode fixed Sun altitudes (degrees).
const MANUAL_TWILIGHT_ALT_DEG := -3.5
const MANUAL_NIGHT_ALT_DEG := -25.0
## Sentinel limiting magnitude when everything is hidden (manual day):
## brighter than this nothing in the sky (Venus -4.7) is visible.
const HIDDEN_LIMIT := -30.0
const WEATHER_ATTENUATION := {"clear": 1.0, "rain": 0.30, "snow": 0.45, "fog": 0.05}
const MILKY_WEATHER_ATTENUATION := {"clear": 1.0, "rain": 0.04, "snow": 0.12, "fog": 0.0}
const WEATHER_STAR_PENALTY := {"clear": 0.0, "rain": 2.5, "snow": 1.8, "fog": 7.0}
const WEATHER_PLANET_PENALTY := {"clear": 0.0, "rain": 2.0, "snow": 1.4, "fog": 6.0}
const STYLE_LIMIT_OFFSET := {"subtle": -0.35, "storybook": 0.0, "vivid": 0.35}
const STYLE_MILKY_FACTOR := {"subtle": 0.85, "storybook": 1.0, "vivid": 1.12}
## Visibility-from-limit mapping ranges (star limit / planet limit).
const STAR_VIS_LO := -1.0
const STAR_VIS_HI := 6.5
const PLANET_VIS_LO := -2.0
const PLANET_VIS_HI := 9.7
## Full-Moon ceiling: the Milky Way keeps this share at wash = 1.
const MILKY_FULL_WASH_SHARE := 0.32
## Shared planet-layer draw gates (single source of truth for PlanetLayer
## and CelestialResolver so the resolver never marks an undrawn planet visible).
const PLANET_ALPHA_EPSILON := 0.01
const PLANET_LAYER_MIN_ENV := 0.003
## Maximal between-rebuild sidereal drift in radians (0.30 deg).
const PLANET_MAX_DRIFT_RAD := 0.0052359878


static func _smooth01(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func _ramp(value: float, from: float, to: float) -> float:
	return _smooth01((value - from) / (to - from))


## Smoothstep interpolation over (altitude, limit) control points given
## in descending altitude order; clamped to the end values outside.
static func _limit_from_sun_alt(sun_alt_deg: float, points: Array) -> float:
	if sun_alt_deg >= points[0].x:
		return points[0].y
	for i in points.size() - 1:
		var high: Vector2 = points[i]
		var low: Vector2 = points[i + 1]
		if sun_alt_deg >= low.x:
			var t := _smooth01((sun_alt_deg - high.x) / (low.x - high.x))
			return lerpf(high.y, low.y, t)
	return points[points.size() - 1].y


static func _vis_from_limit(limit: float, lo: float, hi: float, exponent := PLANET_VIS_EXPONENT) -> float:
	var t := clampf((limit - lo) / (hi - lo), 0.0, 1.0)
	return pow(t, exponent)


## Moon wash 0..1: strictly 0 at or below the horizon; above it the
## altitude fade (full by 15 deg) times the artistically compressed
## illumination (new moon up still contributes a quarter, as in
## DayLight.moonlight). Weather is applied separately by the caller.
static func moon_wash(moon_alt_deg: float, moon_illuminated: float) -> float:
	if moon_alt_deg <= 0.0:
		return 0.0
	return clampf(moon_alt_deg / 15.0, 0.0, 1.0) * (0.25 + 0.75 * clampf(moon_illuminated, 0.0, 1.0))


## Sky visibility at one instant. Returns: star_visibility, star_mag_limit,
## planet_visibility, planet_mag_limit, milky_way_visibility, moon_wash,
## weather_attenuation (stars/planets multiplier), milky_way_weather_attenuation.
static func evaluate(sun_alt_deg: float, moon_alt_deg: float, moon_illuminated: float,
		weather: String, day_phase: String, automatic: bool, style_preset: String) -> Dictionary:
	var weather_key := weather if weather in WEATHER_ATTENUATION else "clear"
	var style_key := style_preset if style_preset in STYLE_LIMIT_OFFSET else "storybook"
	var wash := moon_wash(moon_alt_deg, moon_illuminated)
	var sun_alt_eff := 10.0
	var hidden := false
	if automatic:
		sun_alt_eff = sun_alt_deg if is_finite(sun_alt_deg) else 10.0
	else:
		match day_phase:
			"night":
				sun_alt_eff = MANUAL_NIGHT_ALT_DEG
			"evening", "morning":
				sun_alt_eff = MANUAL_TWILIGHT_ALT_DEG
			_:
				hidden = true
				sun_alt_eff = 10.0
	var style_offset := float(STYLE_LIMIT_OFFSET[style_key])
	var star_limit_raw := _limit_from_sun_alt(sun_alt_eff, STAR_LIMIT_POINTS) + style_offset
	var star_limit := star_limit_raw - wash * 2.2 - float(WEATHER_STAR_PENALTY[weather_key])
	var planet_limit := star_limit_raw + PLANET_LIMIT_BONUS - wash * 1.1 \
		- float(WEATHER_PLANET_PENALTY[weather_key])
	var weather_att := float(WEATHER_ATTENUATION[weather_key])
	var milky_weather_att := float(MILKY_WEATHER_ATTENUATION[weather_key])
	var star_vis := _vis_from_limit(star_limit, STAR_VIS_LO, STAR_VIS_HI, STAR_VIS_EXPONENT) * weather_att
	var planet_vis := _vis_from_limit(planet_limit, PLANET_VIS_LO, PLANET_VIS_HI, PLANET_VIS_EXPONENT) * weather_att
	# Daylight gate: no object survives a Sun above +2 deg; the gate
	# releases smoothly to 1 at the horizon (Venus pops at sunset).
	var daylight_gate := _ramp(sun_alt_eff, 2.0, 0.0)
	star_vis *= daylight_gate
	planet_vis *= daylight_gate
	# Milky Way needs a late-nautical to astronomical sky, is thinned by
	# the Moon (floor share at full wash) and erased by bad weather.
	var milky_base := _ramp(sun_alt_eff, -10.0, -19.0)
	var milky := clampf(milky_base * (1.0 - (1.0 - MILKY_FULL_WASH_SHARE) * wash)
		* milky_weather_att * float(STYLE_MILKY_FACTOR[style_key]), 0.0, 1.0)
	if hidden:
		star_vis = 0.0
		planet_vis = 0.0
		milky = 0.0
		star_limit = HIDDEN_LIMIT
		planet_limit = HIDDEN_LIMIT
	return {
		"star_visibility": clampf(star_vis, 0.0, 1.0),
		"star_mag_limit": star_limit,
		"planet_visibility": clampf(planet_vis, 0.0, 1.0),
		"planet_mag_limit": planet_limit,
		"milky_way_visibility": milky,
		"moon_wash": wash,
		"weather_attenuation": weather_att,
		"milky_way_weather_attenuation": milky_weather_att,
	}


## Per-object visibility 0..1: the environment visibility from `evaluate`
## (star_visibility or planet_visibility) modulated by smooth local terms.
## - Altitude: 0 at/below the horizon (true geometric altitude), then a
##   continuous extinction ramp that saturates by 10 deg.
## - Magnitude: a smooth ramp from brilliant (Venus/Sirius ~1) to the
##   naked-eye floor (~0.05), so bright planets emerge in twilight while
##   mag-6 stars need full darkness.
## - Solar glare: ~0 inside 0.6 deg of the Sun (behind the disc), ramping
##   back to 1 by 5 deg of elongation.
## - Lunar proximity: down to 1 - 0.55*illumination at the Moon itself
##   (only with the Moon above the horizon), recovering to 1 by 25 deg.
## `moon_sep_deg` is the object-Moon angular separation; with no Moon
## altitude given (default -90) the proximity term is 1.
static func object_visibility(vmag: float, alt_deg: float, sun_sep_deg: float,
		moon_sep_deg: float, env_vis: float, is_planet: bool,
		moon_alt_deg := -90.0, moon_illuminated := 0.0) -> float:
	if alt_deg <= 0.0 or env_vis <= 0.0:
		return 0.0
	var env := clampf(env_vis, 0.0, 1.0)
	var mag_f := _magnitude_factor(vmag, is_planet)
	var horizon_f := pow(_smooth01(alt_deg / 10.0), 0.65)
	var glare_f := 0.02 + 0.98 * _smooth01((sun_sep_deg - 0.6) / 4.4)
	var moon_f := 1.0
	if moon_alt_deg > 0.0 and moon_illuminated > 0.0:
		var fade := clampf(moon_alt_deg / 15.0, 0.0, 1.0)
		var prox := _smooth01(moon_sep_deg / 25.0)
		moon_f = 1.0 - 0.55 * clampf(moon_illuminated, 0.0, 1.0) * fade * (1.0 - prox)
	return clampf(env * mag_f * horizon_f * glare_f * moon_f, 0.0, 1.0)


static func _magnitude_factor(vmag: float, is_planet: bool) -> float:
	if is_planet:
		var t := _smooth01((vmag + 5.0) / 12.0)
		return 1.0 - 0.95 * t
	var t := _smooth01((vmag + 1.5) / 8.0)
	return 1.0 - 0.95 * t


## Angular radius of a planet quad in radians (shared with PlanetLayer and
## planets.gdshader): Venus/Jupiter cap at 0.014, fainter planets stay near
## bright-star sizes, floored at 0.0032.
static func planet_size_rad(vmag: float, size_scale: float) -> float:
	return clampf(0.0078 * pow(10.0, -0.09 * (vmag - 1.0)), 0.0032, 0.014) * size_scale


## Smooth magnitude-limit fade (the star shader's curve): 1 well inside
## the limit, 0 past it.
static func mag_limit_fade(vmag: float, mag_limit: float) -> float:
	return 1.0 - smoothstep(mag_limit - 0.25, mag_limit + 0.45, vmag)


## Disc-at-horizon fades shared by AstronomicalSky (the renderer, which
## draws the Sun/Moon discs with exactly these curves) and
## CelestialResolver (the atlas status): a disc reads "below" in the
## atlas only once its fade has sunk to DISC_HIDDEN_FADE, the same
## strength gate the renderer uses to hide the disc instance.
const DISC_HIDDEN_FADE := 0.015


## Sun disc strength vs centre altitude: fully drawn from -0.2 deg,
## gone at -2.0 deg (the renderer's sun_fade curve, unchanged).
static func sun_disc_fade(alt_deg: float) -> float:
	return smoothstep(-2.0, -0.2, alt_deg)


## Moon disc strength vs centre altitude: fully drawn from 6.0 deg,
## gone at -1.5 deg (the renderer's moon_fade curve, unchanged; the
## resolver's moon visibility uses the same curve).
static func moon_disc_fade(alt_deg: float) -> float:
	return smoothstep(-1.5, 6.0, alt_deg)


## Body-disc weather attenuation as the renderer applies it (its own
## table, gentler than WEATHER_ATTENUATION for rain/snow).
const BODY_WEATHER_ATTENUATION := {"clear": 1.0, "rain": 0.12, "snow": 0.25, "fog": 0.05}


static func body_weather_attenuation(weather: String) -> float:
	return float(BODY_WEATHER_ATTENUATION.get(weather, 1.0))


## Drawn disc strength shared by AstronomicalSky._place_bodies (the
## renderer, which hides the disc instance at strength <=
## DISC_HIDDEN_FADE) and CelestialResolver (the atlas calls a disc
## "below" only when altitude <= 0 and this strength is hidden).
## These are the renderer's exact old formulas, moved verbatim.
static func moon_disc_strength(alt_deg: float, weather: String, sky_brightness: float) -> float:
	var weather_factor := clampf(0.10 + 0.90 * body_weather_attenuation(weather), 0.0, 1.0)
	return moon_disc_fade(alt_deg) * weather_factor * clampf(1.25 - sky_brightness * 0.9, 0.35, 1.0)


static func sun_disc_strength(alt_deg: float, weather: String, sky_brightness: float) -> float:
	return sun_core_strength(alt_deg, weather) * clampf(1.05 - sky_brightness * 0.35, 0.6, 1.0)


## The Sun disc CORE strength: horizon fade x weather factor,
## WITHOUT the daylight brightness dimming above. The drawn
## core is opaque in clear daylight (a pre-reader must find
## the golden disc against the blue sky; blending the sky
## through it turned the colour lemon-green); the glow and
## the resolver's hidden-disc rule keep the softer
## sun_disc_strength. Weather still attenuates the core
## (fog/rain hide it) and the horizon fade still applies.
static func sun_core_strength(alt_deg: float, weather: String) -> float:
	var weather_factor := clampf(0.10 + 0.90 * body_weather_attenuation(weather), 0.0, 1.0)
	return sun_disc_fade(alt_deg) * weather_factor


## The one shared rule for offering the filtered solar view:
## CelestialResolver uses it for the Sun state's `telescope_ok`
## (the atlas button) and SkyTelescope._solar_sun_visible uses it
## for its enter/end gate, so an enabled button can never open
## into a refusal and a visible view ends when the weather hides
## the disc. The strength here is the atlas visibility curve
## (fade x horizon ramp x WEATHER_ATTENUATION, the resolver's
## _sun_visibility), so the rule reads "the disc the atlas calls
## visible": clear sky at any altitude above the horizon; snow,
## rain and fog hide it. SUN_VIEW_MIN is the resolver's
## SUN_VISIBLE_MIN, kept equal there by reference-or-test.
const SUN_VIEW_MIN := 0.50


static func sun_view_ok(alt_deg: float, weather: String) -> bool:
	if alt_deg <= 0.0:
		return false
	var fade := sun_disc_fade(alt_deg)
	if fade <= DISC_HIDDEN_FADE:
		return false
	var weather_key := weather if weather in WEATHER_ATTENUATION else "clear"
	var w := float(WEATHER_ATTENUATION[weather_key])
	var horizon_f := 0.55 + 0.45 * smoothstep(0.0, 4.0, maxf(alt_deg, 0.0))
	return fade * horizon_f * w >= SUN_VIEW_MIN


## Telescope magnitude reach: the one limit the resolver and the
## telescope both use (capped at TELESCOPE_MAG_LIMIT, naked-eye limit
## + TELESCOPE_MAG_GAIN, live sky/weather/moonlight inside the limit
## value itself).
const TELESCOPE_MAG_LIMIT := 8.0
const TELESCOPE_MAG_GAIN := 2.0
## The telescope-only planets (never in the naked-eye planet layer):
## the one shared list for the resolver rule and the telescope.
const OUTER_PLANET_BODIES := ["uranus", "neptune"]
## Physical Moon occultation semidiameter (mean real radius, rad):
## the one radius the outer-planet rule uses in every caller. The
## decorative style radii (Storybook Moon drawn up to ~1.14 deg) must
## not occult a planet the real Moon would not cover.
const MOON_OCCULTATION_RADIUS_RAD := 0.00454


## The one visibility rule for Uranus/Neptune in the telescope,
## shared by CelestialResolver (status telescope_only) and the
## telescope's _visible_bodies. The pair is never drawn in the
## naked-eye sky; the telescope shows it only in astronomical mode
## with planets on, above the horizon (the same gate other planets
## get: altitude past the size+drift gate, environment visibility
## above the layer minimum, clear of the Moon), away from the Sun
## cone, and inside the telescope magnitude limit.
static func outer_planet_telescope_shown(alt_deg: float, vmag: float, moon_sep_deg: float,
		star_mag_limit: float, planet_visibility: float,
		astronomical: bool, planets_enabled: bool, sun_blocked: bool,
		size_scale := 1.0) -> bool:
	if not astronomical or not planets_enabled or sun_blocked:
		return false
	if alt_deg <= 0.0:
		return false
	var gate_rad := asin(clampf(sqrt(2.0) * planet_size_rad(vmag, size_scale), 0.0, 1.0)) + PLANET_MAX_DRIFT_RAD
	if deg_to_rad(alt_deg) <= gate_rad:
		return false
	if planet_visibility <= PLANET_LAYER_MIN_ENV:
		return false
	if moon_sep_deg < rad_to_deg(MOON_OCCULTATION_RADIUS_RAD):
		return false
	return vmag <= minf(TELESCOPE_MAG_LIMIT, star_mag_limit + TELESCOPE_MAG_GAIN)


## Per-object planet alpha shared by PlanetLayer and CelestialResolver:
## SkyVisibility.object_visibility (environment twilight/weather, magnitude
## factor, horizon extinction, solar glare, lunar proximity) times the
## smooth magnitude-limit fade. The planet shader mirrors this term for term.
static func object_alpha(vmag: float, alt_deg_value: float, sun_sep_deg: float,
		moon_sep_deg: float, env_vis: float, mag_limit: float,
		moon_alt_deg_value: float, moon_k_value: float) -> float:
	var base := object_visibility(vmag, alt_deg_value, sun_sep_deg,
		moon_sep_deg, env_vis, true, moon_alt_deg_value, moon_k_value)
	return clampf(base * mag_limit_fade(vmag, mag_limit), 0.0, 1.0)
