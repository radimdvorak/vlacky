extends RefCounted
## Pure per-object state resolver for the Celestial Atlas (Package 1).
## Combines CelestialCatalog with existing ephemeris and visibility modules
## (SunMoon, Planets, StarCatalog, SkyMath, SkyVisibility); contains no
## astronomical formulas and no Node or view3d dependencies.

const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyVisibility := preload("res://scripts/astronomy/sky_visibility.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")

## Status strings (match work/celestial-atlas.md §3.2).
const STATUS_VISIBLE := "visible"
const STATUS_FAINT := "faint"
const STATUS_BELOW := "below"
const STATUS_TELESCOPE_ONLY := "telescope_only"
const STATUS_HOME := "home"

## Named visibility thresholds (0..1) separating "visible" from "faint".
## Sun: clear sky above the horizon is >= 0.55; snow (<=0.45), rain (<=0.30)
## and fog (<=0.05) read as "faint" with weather_faint = true. This is
## also the filtered-solar-view gate (SkyVisibility.SUN_VIEW_MIN):
## the Sun state's telescope_ok and the telescope's enter/end gate
## use the one shared SkyVisibility.sun_view_ok rule.
const SUN_VISIBLE_MIN := SkyVisibility.SUN_VIEW_MIN
## Moon: clear night ~1.0, clear daylight ~0.35 (daylight Moon allowed),
## snow night ~0.45, rain night ~0.30, fog <=0.05 and very thin crescent faint.
const MOON_VISIBLE_MIN := 0.25
## Moon illumination ramp bounds so a near-new Moon reads as faint.
const MOON_ILLUM_FADE_LO := 0.01
const MOON_ILLUM_FADE_HI := 0.08
## Naked-eye planet alpha threshold: must also pass PlanetLayer's draw gates
## (alpha > SkyVisibility.PLANET_ALPHA_EPSILON, horizon + Sun/Moon occlusion).
const PLANET_VISIBLE_ALPHA_MIN := 0.10
## Polaris (~mag 2.0): clear evening ~0.13, civil twilight -6 deg ~0.24,
## night ~0.62; sunset and heavy weather stay below and read as "faint".
const STAR_VISIBLE_MIN := 0.12
## Pleiades (brightest member Alcyone ~mag 2.87): needs a dark sky to read
## as a group (roughly past Sun alt -8.5 deg; clear night ~0.46).
const CLUSTER_VISIBLE_MIN := 0.18
const CLUSTER_MAG_LIMIT_MIN := 4.0

## Disc semidiameters and style scales mirroring AstronomicalSky (kept here
## so scripts/astronomy/ stays free of view3d preloads; tests pin parity).
const SUN_REAL_RADIUS_RAD := 0.00463
const MOON_REAL_RADIUS_RAD := 0.00454
const MOON_STYLE_SCALE := {"A": 1.0, "B": 2.0, "C": 4.375}
const STYLE_PLANET_SIZE := {"subtle": 0.78, "storybook": 1.0, "vivid": 1.18}

## Drawn body semidiameter in the ordinary sky (radians): the
## storybook size for a Moon style + size multiplier. The Sun
## and the Moon share this ONE radius - the drawn Sun is
## exactly as large as the drawn Moon at every altitude (user
## decision, so a pre-reader finds the Sun by day; no separate
## Sun factor, no horizon swell). Real visibility, the glare
## gates and the solar telescope keep using the true angular
## sizes (SUN_REAL_RADIUS_RAD / ephemeris diameters) instead.
static func drawn_body_radius_rad(style: String, size_multiplier: float) -> float:
	return MOON_REAL_RADIUS_RAD * float(MOON_STYLE_SCALE.get(style.to_upper(), 1.0)) * size_multiplier

## Telescope safety limits mirroring SkyTelescope (tests pin parity).
## The magnitude reach (limit + gain) is defined once in SkyVisibility
## (TELESCOPE_MAG_LIMIT / TELESCOPE_MAG_GAIN) and used directly below.
const TELESCOPE_SUN_BLOCK_DEG := 8.0
const TELESCOPE_SUN_BLOCK_ALT_DEG := -2.0


## Builds a context for an arbitrary instant and place. Positions are computed
## once through SunMoon / SkyMath; pass `planet_batch` (from
## `Planets.all_planets(..., true)`) to reuse an already sampled ephemeris
## batch rotated to this instant's sidereal basis.
static func context_at(jd_utc: float, lat_deg: float, lon_deg: float,
		weather: String, day_phase: String, automatic: bool, style_preset: String,
		catalog: StarCatalog = null, planet_batch: Array = [],
		moon_style := "C", moon_size_multiplier := 1.0,
		planets_enabled := true, include_outer_layer := false) -> Dictionary:
	var lat := clampf(lat_deg, -90.0, 90.0)
	var sun := SunMoon.sun_state(jd_utc, lat, lon_deg)
	var moon := SunMoon.moon_state(jd_utc, lat, lon_deg)
	var sun_dir: Vector3 = sun["dir"]
	var moon_dir: Vector3 = moon["dir"]
	var sun_alt_vis := float(sun["alt_apparent_deg"])
	var moon_alt_vis := float(moon["alt_apparent_deg"])
	var moon_k := float(moon["k"])
	var sky_vis := SkyVisibility.evaluate(sun_alt_vis, moon_alt_vis, moon_k,
		weather, day_phase, automatic, style_preset)
	var style_key := style_preset if style_preset in STYLE_PLANET_SIZE else "storybook"
	var moon_radius_rad := drawn_body_radius_rad(moon_style, moon_size_multiplier)
	var sun_radius_rad := moon_radius_rad
	var star_basis := SkyMath.j2000_to_world_basis(jd_utc, lat, lon_deg, true)
	return {
		"jd_utc": jd_utc,
		"lat_deg": lat,
		"lon_deg": lon_deg,
		"weather": weather,
		"day_phase": day_phase,
		"automatic": automatic,
		"style_preset": style_key,
		"sun_dir": sun_dir,
		"moon_dir": moon_dir,
		"sun_alt_deg": sun_alt_vis,
		"moon_alt_deg": moon_alt_vis,
		"moon_k": moon_k,
		"sun_radius_rad": sun_radius_rad,
		"moon_radius_rad": moon_radius_rad,
		"planet_size_scale": float(STYLE_PLANET_SIZE[style_key]),
		"planets_enabled": planets_enabled,
		"include_outer_layer": include_outer_layer,
		"sky_vis": sky_vis,
		"star_basis": star_basis,
		"catalog": catalog,
		"planet_batch": planet_batch,
		"astronomical": true,
	}


## Builds a context from an AstronomicalSky.atlas_context() snapshot so
## Sun/Moon directions, visibility evaluation and star basis are reused
## without recomputation.
static func context_live(snapshot: Dictionary, planet_batch: Array = []) -> Dictionary:
	var style_key := str(snapshot.get("style_preset", "storybook"))
	if style_key not in STYLE_PLANET_SIZE:
		style_key = "storybook"
	var sky_vis_raw = snapshot.get("sky_vis", {})
	var sky_vis: Dictionary = sky_vis_raw if sky_vis_raw is Dictionary else {}
	var sun_alt := float(snapshot.get("sun_alt_deg", -90.0))
	var moon_alt := float(snapshot.get("moon_alt_deg", -90.0))
	var moon_k := float(snapshot.get("moon_k", 0.0))
	var weather := str(snapshot.get("weather", "clear"))
	var day_phase := str(snapshot.get("day_phase", "day"))
	var automatic := bool(snapshot.get("automatic", false))
	if sky_vis.is_empty() and bool(snapshot.get("astronomical", true)):
		sky_vis = SkyVisibility.evaluate(sun_alt, moon_alt, moon_k, weather, day_phase, automatic, style_key)
	var jd := float(snapshot.get("jd_utc", NAN))
	var lat := clampf(float(snapshot.get("lat_deg", 49.0)), -90.0, 90.0)
	var lon := float(snapshot.get("lon_deg", 16.0))
	var has_basis := bool(snapshot.get("has_basis", false))
	var star_basis: Basis = snapshot.get("star_basis", Basis.IDENTITY)
	if not has_basis and is_finite(jd):
		star_basis = SkyMath.j2000_to_world_basis(jd, lat, lon, true)
	return {
		"jd_utc": jd,
		"lat_deg": lat,
		"lon_deg": lon,
		"weather": weather,
		"day_phase": day_phase,
		"automatic": automatic,
		"style_preset": style_key,
		"sun_dir": snapshot.get("sun_dir", Vector3.UP),
		"moon_dir": snapshot.get("moon_dir", Vector3.UP),
		"sun_alt_deg": sun_alt,
		"moon_alt_deg": moon_alt,
		"moon_k": moon_k,
		"body_brightness": float(snapshot.get("body_brightness", NAN)),
		"sun_radius_rad": float(snapshot.get("sun_radius_rad", MOON_REAL_RADIUS_RAD * float(MOON_STYLE_SCALE["C"]))),
		"moon_radius_rad": float(snapshot.get("moon_radius_rad", MOON_REAL_RADIUS_RAD * float(MOON_STYLE_SCALE["C"]))),
		"planet_size_scale": float(snapshot.get("planet_size_scale", float(STYLE_PLANET_SIZE[style_key]))),
		"planets_enabled": bool(snapshot.get("planets_enabled", true)),
		"include_outer_layer": bool(snapshot.get("include_outer_layer", false)),
		"sky_vis": sky_vis,
		"star_basis": star_basis,
		"catalog": snapshot.get("catalog", null),
		"planet_batch": planet_batch,
		"astronomical": bool(snapshot.get("astronomical", true)),
	}


## Evaluates every entry in CelestialCatalog for `ctx` and returns an Array
## of state dictionaries in catalog display order. Below-horizon objects are
## always included with status = "below".
static func resolve_all(ctx: Dictionary) -> Array:
	var prepared := _prepare_eval(ctx)
	var out: Array = []
	for item in CelestialCatalog.entries():
		out.append(_resolve_entry(str(item["id"]), prepared))
	return out


## Evaluates a single catalog object id for `ctx`; returns {} for unknown ids.
static func resolve_one(id: String, ctx: Dictionary, planet_state_override: Dictionary = {}) -> Dictionary:
	if CelestialCatalog.entry(id).is_empty():
		return {}
	var prepared := _prepare_eval(ctx, planet_state_override)
	return _resolve_entry(id, prepared)


## Telescope Sun safety gate mirroring SkyTelescope.sun_blocks_aim().
static func sun_blocks_aim(aim: Vector3, sun_dir: Vector3) -> bool:
	if sun_dir.length_squared() < 1.0e-6 or aim.length_squared() < 1.0e-6:
		return false
	var s := sun_dir.normalized()
	if s.y <= sin(deg_to_rad(TELESCOPE_SUN_BLOCK_ALT_DEG)):
		return false
	return rad_to_deg(aim.normalized().angle_to(s)) < TELESCOPE_SUN_BLOCK_DEG


static func _prepare_eval(ctx: Dictionary, planet_state_override: Dictionary = {}) -> Dictionary:
	var jd := float(ctx.get("jd_utc", NAN))
	var lat := clampf(float(ctx.get("lat_deg", 49.0)), -90.0, 90.0)
	var lon := float(ctx.get("lon_deg", 16.0))
	var weather := str(ctx.get("weather", "clear"))
	var day_phase := str(ctx.get("day_phase", "day"))
	var automatic := bool(ctx.get("automatic", false))
	var style_key := str(ctx.get("style_preset", "storybook"))
	var sky_vis: Dictionary = ctx.get("sky_vis", {})
	var sun_dir: Vector3 = (ctx.get("sun_dir", Vector3.UP) as Vector3)
	var moon_dir: Vector3 = (ctx.get("moon_dir", Vector3.UP) as Vector3)
	var sun_unit := sun_dir.normalized() if sun_dir.length_squared() > 0.0 else Vector3.ZERO
	var moon_unit := moon_dir.normalized() if moon_dir.length_squared() > 0.0 else Vector3.ZERO
	var sun_alt_vis := float(ctx.get("sun_alt_deg", -90.0))
	var moon_alt_vis := float(ctx.get("moon_alt_deg", -90.0))
	var moon_k := float(ctx.get("moon_k", 0.0))
	var clear_vis := sky_vis
	if weather != "clear":
		clear_vis = SkyVisibility.evaluate(sun_alt_vis, moon_alt_vis, moon_k,
			"clear", day_phase, automatic, style_key)
	var cur_basis := SkyMath.celestial_to_world_basis(SkyMath.lst_rad(jd, lon), deg_to_rad(lat)) if is_finite(jd) else Basis.IDENTITY
	var planets_by_key := {}
	if not planet_state_override.is_empty():
		var override_key := str(planet_state_override.get("body_key", ""))
		if override_key != "":
			planets_by_key[override_key] = planet_state_override
	var raw_batch: Array = ctx.get("planet_batch", [])
	if raw_batch.is_empty() and planet_state_override.is_empty() and is_finite(jd):
		raw_batch = Planets.all_planets(jd, lat, lon, true)
	for entry in raw_batch:
		if entry is Dictionary:
			var key := str(entry.get("body_key", ""))
			if key != "" and not planets_by_key.has(key):
				planets_by_key[key] = entry
	return {
		"jd_utc": jd,
		"lat_deg": lat,
		"lon_deg": lon,
		"weather": weather,
		"day_phase": day_phase,
		"automatic": automatic,
		"style_preset": style_key,
		"sky_vis": sky_vis,
		"clear_vis": clear_vis,
		"sun_unit": sun_unit,
		"moon_unit": moon_unit,
		"sun_alt_vis": sun_alt_vis,
		"moon_alt_vis": moon_alt_vis,
		"moon_k": moon_k,
		"body_brightness": float(ctx.get("body_brightness", NAN)),
		"sun_radius_rad": float(ctx.get("sun_radius_rad", MOON_REAL_RADIUS_RAD * float(MOON_STYLE_SCALE["C"]))),
		"moon_radius_rad": float(ctx.get("moon_radius_rad", MOON_REAL_RADIUS_RAD * float(MOON_STYLE_SCALE["C"]))),
		"planet_size_scale": float(ctx.get("planet_size_scale", float(STYLE_PLANET_SIZE.get(style_key, 1.0)))),
		"planets_enabled": bool(ctx.get("planets_enabled", true)),
		"include_outer_layer": bool(ctx.get("include_outer_layer", false)),
		"star_basis": ctx.get("star_basis", Basis.IDENTITY) as Basis,
		"cur_basis": cur_basis,
		"catalog": ctx.get("catalog", null),
		"planets_by_key": planets_by_key,
		"astronomical": bool(ctx.get("astronomical", true)),
	}


static func _resolve_entry(id: String, p: Dictionary) -> Dictionary:
	if id == "earth":
		return _make_state(id, Vector3.ZERO, 0.0, 0.0, NAN, 0.0, 0.0, STATUS_HOME, false, false)
	if id == "sun":
		return _resolve_sun(p)
	if id == "moon":
		return _resolve_moon(p)
	if id == "star:hr424":
		return _resolve_polaris(p)
	if id == "cluster:m45":
		return _resolve_m45(p)
	if id.begins_with("planet:"):
		return _resolve_planet(id, id.trim_prefix("planet:"), p)
	return {}


static func _resolve_sun(p: Dictionary) -> Dictionary:
	var dir: Vector3 = p["sun_unit"]
	if dir == Vector3.ZERO:
		return _make_state("sun", Vector3.ZERO, -90.0, 0.0, -26.74, 0.0, 0.0, STATUS_BELOW, false, false)
	var altaz := SkyMath.world_dir_to_alt_az(dir)
	var alt_deg := rad_to_deg(altaz.x)
	var az_deg := rad_to_deg(altaz.y)
	var radius_deg := rad_to_deg(float(p["sun_radius_rad"]))
	if alt_deg <= 0.0 and SkyVisibility.sun_disc_strength(alt_deg, str(p["weather"]), _sky_brightness_for_ctx(p)) <= SkyVisibility.DISC_HIDDEN_FADE:
		return _make_state("sun", dir, alt_deg, az_deg, -26.74, radius_deg, 0.0, STATUS_BELOW, false, false)
	var vis := _sun_visibility(alt_deg, str(p["weather"]))
	var status := STATUS_VISIBLE if vis >= SUN_VISIBLE_MIN else STATUS_FAINT
	var weather_faint := false
	if status == STATUS_FAINT and str(p["weather"]) != "clear":
		weather_faint = _sun_visibility(alt_deg, "clear") >= SUN_VISIBLE_MIN
	# The Sun is only ever shown through the solar filter path
	# (SkyTelescope solar mode); the unfiltered telescope keeps its
	# iris rule for every other path. telescope_ok therefore means
	# "the filtered solar view may be offered", never raw optics.
	# One shared rule with the telescope (SkyVisibility.sun_view_ok):
	# geometric altitude above the horizon AND the atlas disc
	# visibility at/above SUN_VISIBLE_MIN, so weather that hides
	# the disc (snow/rain/fog read faint) also disables the button
	# and an enabled button never opens into a refusal.
	var telescope_ok := bool(p["astronomical"]) and SkyVisibility.sun_view_ok(alt_deg, str(p["weather"]))
	return _make_state("sun", dir, alt_deg, az_deg, -26.74, radius_deg, vis, status, weather_faint, telescope_ok)


static func _sun_visibility(alt_deg: float, weather: String) -> float:
	var fade := SkyVisibility.sun_disc_fade(alt_deg)
	if fade <= SkyVisibility.DISC_HIDDEN_FADE:
		return 0.0
	var weather_key := weather if weather in SkyVisibility.WEATHER_ATTENUATION else "clear"
	var w := float(SkyVisibility.WEATHER_ATTENUATION[weather_key])
	var horizon_f := 0.55 + 0.45 * smoothstep(0.0, 4.0, maxf(alt_deg, 0.0))
	return clampf(fade * horizon_f * w, 0.0, 1.0)


static func _resolve_moon(p: Dictionary) -> Dictionary:
	var dir: Vector3 = p["moon_unit"]
	var moon_k := float(p["moon_k"])
	var vmag := -12.6 + 2.5 * log(1.0 / maxf(moon_k, 0.015)) / log(10.0)
	if dir == Vector3.ZERO:
		return _make_state("moon", Vector3.ZERO, -90.0, 0.0, vmag, 0.0, 0.0, STATUS_BELOW, false, false)
	var altaz := SkyMath.world_dir_to_alt_az(dir)
	var alt_deg := rad_to_deg(altaz.x)
	var az_deg := rad_to_deg(altaz.y)
	var radius_deg := rad_to_deg(float(p["moon_radius_rad"]))
	var sky_brightness := _sky_brightness_for_ctx(p)
	if alt_deg <= 0.0 and SkyVisibility.moon_disc_strength(alt_deg, str(p["weather"]), sky_brightness) <= SkyVisibility.DISC_HIDDEN_FADE:
		return _make_state("moon", dir, alt_deg, az_deg, vmag, radius_deg, 0.0, STATUS_BELOW, false, false)
	var vis := _moon_visibility(alt_deg, moon_k, sky_brightness, str(p["weather"]))
	var status := STATUS_VISIBLE if vis >= MOON_VISIBLE_MIN else STATUS_FAINT
	var weather_faint := false
	if status == STATUS_FAINT and str(p["weather"]) != "clear":
		weather_faint = _moon_visibility(alt_deg, moon_k, sky_brightness, "clear") >= MOON_VISIBLE_MIN
	var telescope_ok := alt_deg > 0.0 and bool(p["astronomical"]) and not sun_blocks_aim(dir, p["sun_unit"])
	return _make_state("moon", dir, alt_deg, az_deg, vmag, radius_deg, vis, status, weather_faint, telescope_ok)


static func _moon_visibility(alt_deg: float, moon_k: float, sky_brightness: float, weather: String) -> float:
	var alt_fade := SkyVisibility.moon_disc_fade(alt_deg)
	if alt_fade <= SkyVisibility.DISC_HIDDEN_FADE:
		return 0.0
	var weather_key := weather if weather in SkyVisibility.WEATHER_ATTENUATION else "clear"
	var w := float(SkyVisibility.WEATHER_ATTENUATION[weather_key])
	var day_factor := clampf(1.25 - sky_brightness * 0.9, 0.35, 1.0)
	var phase_f := smoothstep(MOON_ILLUM_FADE_LO, MOON_ILLUM_FADE_HI, moon_k)
	return clampf(alt_fade * day_factor * w * phase_f, 0.0, 1.0)


static func _sky_brightness_for_ctx(p: Dictionary) -> float:
	# Live snapshots carry the renderer's own body brightness (the
	# value AstronomicalSky draws the discs with); hypothetical
	# instants (finder) have none and keep the estimate below.
	var live := float(p.get("body_brightness", NAN))
	if is_finite(live):
		return clampf(live, 0.0, 1.0)
	if bool(p["automatic"]):
		return smoothstep(-12.0, 8.0, float(p["sun_alt_vis"]))
	match str(p["day_phase"]):
		"night":
			return 0.0
		"evening":
			return 0.5
		"morning":
			return 0.75
		_:
			return 1.0


static func _resolve_planet(id: String, body_key: String, p: Dictionary) -> Dictionary:
	var planets_by_key: Dictionary = p["planets_by_key"]
	var raw: Dictionary = planets_by_key.get(body_key, {})
	if raw.is_empty():
		return _make_state(id, Vector3.ZERO, -90.0, 0.0, NAN, 0.0, 0.0, STATUS_BELOW, false, false)
	var cur_basis: Basis = p["cur_basis"]
	var dir_now: Vector3 = (cur_basis * (raw["eq_dir_date"] as Vector3)).normalized()
	var altaz := SkyMath.world_dir_to_alt_az(dir_now)
	var alt_deg := rad_to_deg(altaz.x)
	var az_deg := rad_to_deg(altaz.y)
	var vmag := float(raw["vmag"])
	if alt_deg <= 0.0:
		return _make_state(id, dir_now, alt_deg, az_deg, vmag, 0.0, 0.0, STATUS_BELOW, false, false)
	var sun_unit: Vector3 = p["sun_unit"]
	var moon_unit: Vector3 = p["moon_unit"]
	var sun_sep := rad_to_deg(dir_now.angle_to(sun_unit)) if sun_unit != Vector3.ZERO else 180.0
	var moon_sep := rad_to_deg(dir_now.angle_to(moon_unit)) if moon_unit != Vector3.ZERO else 180.0
	# Uranus and Neptune are never drawn in the naked-eye sky; the
	# telescope shows them under the one shared rule (SkyVisibility),
	# read as telescope_only with telescope_ok.
	if body_key in SkyVisibility.OUTER_PLANET_BODIES:
		var env_vis_o := float(p["sky_vis"].get("planet_visibility", 0.0))
		var alpha_o := SkyVisibility.object_alpha(vmag, alt_deg, sun_sep, moon_sep,
			env_vis_o, float(p["sky_vis"].get("planet_mag_limit", -30.0)),
			float(p["moon_alt_vis"]), float(p["moon_k"]))
		if _outer_shown(p, dir_now, alt_deg, vmag, p["sky_vis"]):
			return _make_state(id, dir_now, alt_deg, az_deg, vmag, 0.0, alpha_o, STATUS_TELESCOPE_ONLY, false, true)
		var weather_faint_o := str(p["weather"]) != "clear" and _outer_shown(p, dir_now, alt_deg, vmag, p["clear_vis"])
		return _make_state(id, dir_now, alt_deg, az_deg, vmag, 0.0, alpha_o, STATUS_FAINT, weather_faint_o, false)
	var eval_cur := _eval_planet_layer(vmag, alt_deg, sun_sep, moon_sep, p["sky_vis"], p)
	var drawn := bool(eval_cur["drawn"])
	var alpha := float(eval_cur["alpha"])
	var status := STATUS_VISIBLE if (drawn and alpha >= PLANET_VISIBLE_ALPHA_MIN) else STATUS_FAINT
	var weather_faint := false
	if status == STATUS_FAINT and str(p["weather"]) != "clear":
		var eval_clear := _eval_planet_layer(vmag, alt_deg, sun_sep, moon_sep, p["clear_vis"], p)
		weather_faint = bool(eval_clear["drawn"]) and float(eval_clear["alpha"]) >= PLANET_VISIBLE_ALPHA_MIN
	var telescope_ok := drawn and not sun_blocks_aim(dir_now, sun_unit)
	return _make_state(id, dir_now, alt_deg, az_deg, vmag, 0.0, alpha, status, weather_faint, telescope_ok)


## The shared outer-planet telescope rule (SkyVisibility) fed from
## one prepared context snapshot; the telescope feeds the same
## function from its live sky state.
static func _outer_shown(p: Dictionary, dir_now: Vector3, alt_deg: float, vmag: float,
		sky_vis: Dictionary) -> bool:
	var moon_unit_o: Vector3 = p["moon_unit"]
	var moon_sep_o := rad_to_deg(dir_now.angle_to(moon_unit_o)) if moon_unit_o != Vector3.ZERO else 180.0
	return SkyVisibility.outer_planet_telescope_shown(alt_deg, vmag, moon_sep_o,
		float(sky_vis.get("star_mag_limit", -30.0)),
		float(sky_vis.get("planet_visibility", 0.0)),
		bool(p["astronomical"]), bool(p["planets_enabled"]),
		sun_blocks_aim(dir_now, p["sun_unit"]), float(p["planet_size_scale"]))


static func _eval_planet_layer(vmag: float, alt_deg: float, sun_sep: float, moon_sep: float,
		sky_vis: Dictionary, p: Dictionary) -> Dictionary:
	if not bool(p["astronomical"]) or not bool(p["planets_enabled"]):
		return {"drawn": false, "alpha": 0.0}
	var env_vis := float(sky_vis.get("planet_visibility", 0.0))
	var mag_limit := float(sky_vis.get("planet_mag_limit", -30.0))
	if env_vis <= SkyVisibility.PLANET_LAYER_MIN_ENV or mag_limit <= -20.0:
		return {"drawn": false, "alpha": 0.0}
	var gate_rad := asin(clampf(sqrt(2.0) * SkyVisibility.planet_size_rad(vmag, float(p["planet_size_scale"])), 0.0, 1.0)) + SkyVisibility.PLANET_MAX_DRIFT_RAD
	var moon_gate_deg := rad_to_deg(float(p["moon_radius_rad"]))
	# Glare gate on the TRUE Sun size: the drawn Sun disc is
	# storybook-large (the Moon's size), but planet visibility
	# must not change with the drawing.
	var sun_gate_deg := maxf(rad_to_deg(SUN_REAL_RADIUS_RAD * 1.5), 3.0)
	if alt_deg <= rad_to_deg(gate_rad) or moon_sep < moon_gate_deg or sun_sep < sun_gate_deg:
		return {"drawn": false, "alpha": 0.0}
	var alpha := SkyVisibility.object_alpha(vmag, alt_deg, sun_sep, moon_sep,
		env_vis, mag_limit, float(p["moon_alt_vis"]), float(p["moon_k"]))
	return {"drawn": alpha > SkyVisibility.PLANET_ALPHA_EPSILON, "alpha": alpha}


static func _resolve_polaris(p: Dictionary) -> Dictionary:
	var catalog: StarCatalog = p["catalog"]
	if catalog == null or not catalog.loaded:
		return _make_state("star:hr424", Vector3.ZERO, -90.0, 0.0, NAN, 0.0, 0.0, STATUS_BELOW, false, false)
	var idx := catalog.find_by_hr(CelestialCatalog.POLARIS_HR_ID)
	if idx < 0:
		return _make_state("star:hr424", Vector3.ZERO, -90.0, 0.0, NAN, 0.0, 0.0, STATUS_BELOW, false, false)
	var vec_j2000: Vector3 = catalog.vectors[idx]
	var vmag := float(catalog.magnitudes[idx])
	var star_basis: Basis = p["star_basis"]
	var dir: Vector3 = (star_basis * vec_j2000).normalized()
	return _resolve_star_like("star:hr424", dir, vmag, 0.0, STAR_VISIBLE_MIN, -30.0, p)


static func _resolve_m45(p: Dictionary) -> Dictionary:
	var vec_j2000 := SkyMath.j2000_unit_vector(
		deg_to_rad(CelestialCatalog.M45_RA_J2000_DEG),
		deg_to_rad(CelestialCatalog.M45_DEC_J2000_DEG))
	var star_basis: Basis = p["star_basis"]
	var dir: Vector3 = (star_basis * vec_j2000).normalized()
	return _resolve_star_like("cluster:m45", dir, CelestialCatalog.M45_BRIGHTEST_VMAG,
		CelestialCatalog.M45_ANGULAR_RADIUS_DEG, CLUSTER_VISIBLE_MIN, CLUSTER_MAG_LIMIT_MIN, p)


static func _resolve_star_like(id: String, dir: Vector3, vmag: float, angular_radius_deg: float,
		vis_min: float, mag_limit_min: float, p: Dictionary) -> Dictionary:
	var altaz := SkyMath.world_dir_to_alt_az(dir)
	var alt_deg := rad_to_deg(altaz.x)
	var az_deg := rad_to_deg(altaz.y)
	if alt_deg <= 0.0:
		return _make_state(id, dir, alt_deg, az_deg, vmag, angular_radius_deg, 0.0, STATUS_BELOW, false, false)
	var sun_unit: Vector3 = p["sun_unit"]
	var moon_unit: Vector3 = p["moon_unit"]
	var sun_sep := rad_to_deg(dir.angle_to(sun_unit)) if sun_unit != Vector3.ZERO else 180.0
	var moon_sep := rad_to_deg(dir.angle_to(moon_unit)) if moon_unit != Vector3.ZERO else 180.0
	var alpha := _star_alpha(vmag, alt_deg, sun_sep, moon_sep, p["sky_vis"], p)
	var star_limit := float((p["sky_vis"] as Dictionary).get("star_mag_limit", -30.0))
	var status := STATUS_VISIBLE if (bool(p["astronomical"]) and star_limit >= mag_limit_min and alpha >= vis_min) else STATUS_FAINT
	var weather_faint := false
	if status == STATUS_FAINT and str(p["weather"]) != "clear":
		var clear_limit := float((p["clear_vis"] as Dictionary).get("star_mag_limit", -30.0))
		var clear_alpha := _star_alpha(vmag, alt_deg, sun_sep, moon_sep, p["clear_vis"], p)
		weather_faint = bool(p["astronomical"]) and clear_limit >= mag_limit_min and clear_alpha >= vis_min
	var telescope_limit := minf(SkyVisibility.TELESCOPE_MAG_LIMIT, star_limit + SkyVisibility.TELESCOPE_MAG_GAIN)
	var telescope_ok := bool(p["astronomical"]) and telescope_limit >= vmag and not sun_blocks_aim(dir, sun_unit)
	return _make_state(id, dir, alt_deg, az_deg, vmag, angular_radius_deg, alpha, status, weather_faint, telescope_ok)


static func _star_alpha(vmag: float, alt_deg: float, sun_sep: float, moon_sep: float,
		sky_vis: Dictionary, p: Dictionary) -> float:
	if not bool(p["astronomical"]):
		return 0.0
	var env_vis := float(sky_vis.get("star_visibility", 0.0))
	var mag_limit := float(sky_vis.get("star_mag_limit", -30.0))
	if env_vis <= 0.0 or mag_limit <= -20.0:
		return 0.0
	var base := SkyVisibility.object_visibility(vmag, alt_deg, sun_sep, moon_sep,
		env_vis, false, float(p["moon_alt_vis"]), float(p["moon_k"]))
	return clampf(base * SkyVisibility.mag_limit_fade(vmag, mag_limit), 0.0, 1.0)


static func _make_state(id: String, dir: Vector3, alt_deg: float, az_deg: float,
		vmag: float, angular_radius_deg: float, visibility: float, status: String,
		weather_faint: bool, telescope_ok: bool) -> Dictionary:
	return {
		"id": id,
		"dir": dir,
		"alt_deg": alt_deg,
		"az_deg": az_deg,
		"vmag": vmag,
		"angular_radius_deg": angular_radius_deg,
		"visibility": clampf(visibility, 0.0, 1.0),
		"status": status,
		"weather_faint": weather_faint,
		"telescope_ok": telescope_ok,
	}
