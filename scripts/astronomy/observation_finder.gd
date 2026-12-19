extends RefCounted
## Pure incremental search for the next good observation time of one
## Celestial Atlas object (Package 1, work/celestial-atlas.md §4.7).
##
## Searches the rest of the starting civil day, then up to 60 following
## civil days in 20-minute steps, assuming clear weather. A candidate must
## be "visible" under BOTH the real Sun altitude (automatic) and the pinned
## manual phase returned by DayLight.derive_phase() at that instant, and
## never in phase "day". Within the first day that has any acceptable
## candidate, the highest-scoring one wins (visibility first, then
## altitude, with a slight preference for evening over night/morning).
##
## Pure RefCounted: no Node, no view3d preloads, deterministic step bounds.

const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
const CelestialResolver := preload("res://scripts/astronomy/celestial_resolver.gd")
const DayLight := preload("res://scripts/astronomy/day_light.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyTime := preload("res://scripts/astronomy/sky_time.gd")
const SkyVisibility := preload("res://scripts/astronomy/sky_visibility.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")

const STEP_MINUTES := 20.0
const STEP_JD := STEP_MINUTES / 1440.0
const MAX_EXTRA_DAYS := 60
## Upper bound covers 61 civil days including a 25-hour EU DST transition day.
const MAX_EVALUATIONS := 61 * 76
const UNSEARCHABLE_IDS := ["earth", "sun"]

## Cheap Sun-altitude cutoffs (deg) before evaluating Moon/planets/resolver.
const SUN_DAY_ALT_DEG := 10.0
const SUN_TWILIGHT_SKIP_DEG := 2.0
const SUN_CLUSTER_SKIP_DEG := -7.0
## Scoring weights within the first acceptable civil day.
const SCORE_VIS_WEIGHT := 2.0
const SCORE_ALT_SCALE_DEG := 60.0
const SCORE_EVENING_BONUS := 0.12
const SCORE_NIGHT_BONUS := 0.04

var _id := ""
var _body_key := ""
var _lat_deg := 49.0
var _lon_deg := 16.0
var _style_preset := "storybook"
var _utc_offset_minutes := 60
var _use_eu_dst := true
var _moon_style := "C"
var _planets_enabled := true
var _astronomical := true
var _catalog: StarCatalog = null

var _cursor_jd := 0.0
var _day_end_jd := 0.0
var _day1_date: Array = []
var _day_offset := 0
var _evaluations := 0
var _done := true
var _result: Dictionary = {}
var _day_best_score := -1.0
var _day_best_result: Dictionary = {}
var _cancel_mutex := Mutex.new()
var _cancelled := false


## Starts a new incremental search. `civil_day_end_jd` is the UTC JD end of
## the starting civil day (NAN or <= from_jd derives it via
## SunMoon.civil_day_window_jd). `options` may carry `utc_offset_minutes`,
## `use_eu_dst`, `moon_style`, `planets_enabled` and `astronomical` (the
## real sky settings: a hidden planet, or anything in the classic sky,
## is never offered) and `catalog` (StarCatalog for Polaris).
func start(id: String, from_jd: float, civil_day_end_jd: float,
		lat_deg: float, lon_deg: float, style_preset := "storybook",
		options: Dictionary = {}) -> void:
	_id = id
	_body_key = id.trim_prefix("planet:") if id.begins_with("planet:") else ""
	_lat_deg = clampf(lat_deg, -90.0, 90.0)
	_lon_deg = lon_deg
	_style_preset = style_preset if style_preset in CelestialResolver.STYLE_PLANET_SIZE else "storybook"
	_utc_offset_minutes = int(options.get("utc_offset_minutes", 60))
	_use_eu_dst = bool(options.get("use_eu_dst", true))
	_moon_style = str(options.get("moon_style", "C"))
	_planets_enabled = bool(options.get("planets_enabled", true))
	_astronomical = bool(options.get("astronomical", true))
	var cat = options.get("catalog", null)
	_catalog = cat if cat is StarCatalog else null
	_day_offset = 0
	_evaluations = 0
	_result = {}
	_day_best_score = -1.0
	_day_best_result = {}
	_cancel_mutex.lock()
	_cancelled = false
	_cancel_mutex.unlock()
	_done = true
	if id in UNSEARCHABLE_IDS or CelestialCatalog.entry(id).is_empty():
		return
	if not (is_finite(from_jd) and is_finite(lat_deg) and is_finite(lon_deg)):
		return
	if id == "star:hr424" and (_catalog == null or not _catalog.loaded or _catalog.find_by_hr(CelestialCatalog.POLARIS_HR_ID) < 0):
		return
	var start_offset := _offset_at_jd(from_jd)
	var start_fields := SkyMath.calendar_from_julian_date(from_jd + float(start_offset) / 1440.0)
	var start_date := [int(start_fields["year"]), int(start_fields["month"]), int(start_fields["day"])]
	_cursor_jd = from_jd
	if is_finite(civil_day_end_jd) and civil_day_end_jd > from_jd:
		_day_end_jd = civil_day_end_jd
		var next_fields := SkyMath.calendar_from_julian_date(civil_day_end_jd + 1.0 / 1440.0 + float(_offset_at_jd(civil_day_end_jd + 1.0 / 1440.0)) / 1440.0)
		_day1_date = [int(next_fields["year"]), int(next_fields["month"]), int(next_fields["day"])]
	else:
		var win := SunMoon.civil_day_window_jd(int(start_date[0]), int(start_date[1]), int(start_date[2]),
			_offset_for_date(start_date), _use_eu_dst)
		_day_end_jd = float(win["end_jd_utc"])
		_day1_date = SkyTime.shifted_date(start_date, 1)
	_done = false


## Advances the search for up to `budget_usec` microseconds (always executes
## at least one step so progress is deterministic). Returns true when done.
func step(budget_usec := 2000) -> bool:
	if _done:
		return true
	var start_usec := Time.get_ticks_usec()
	while not _done:
		if is_cancelled():
			_done = true
			_result = {}
			return true
		if _evaluations >= MAX_EVALUATIONS:
			_finish_with_day_best_or_empty()
			return true
		if _cursor_jd >= _day_end_jd:
			if not _day_best_result.is_empty():
				_result = _day_best_result.duplicate()
				_done = true
				return true
			if not _advance_day():
				_done = true
				return true
			continue
		_evaluate_instant(_cursor_jd)
		_evaluations += 1
		_cursor_jd += STEP_JD
		if budget_usec > 0 and Time.get_ticks_usec() - start_usec >= budget_usec:
			break
	return _done


## Resulting candidate dictionary, or {} while running / when none found.
## Keys: jd, date_offset_days, phase ("evening"/"night"/"morning"), alt_deg, az_deg.
func result() -> Dictionary:
	return _result.duplicate()


func is_done() -> bool:
	return _done


func evaluations() -> int:
	return _evaluations


## Thread-safe cooperative cancellation (used when leaving the Planetarium
## or changing targets while a WorkerThreadPool search is running).
func cancel() -> void:
	_cancel_mutex.lock()
	_cancelled = true
	_cancel_mutex.unlock()


func is_cancelled() -> bool:
	_cancel_mutex.lock()
	var c := _cancelled
	_cancel_mutex.unlock()
	return c


func _offset_at_jd(jd_utc: float) -> int:
	if _use_eu_dst:
		return SkyTime.eu_dst_offset_minutes_at_jd(jd_utc)
	return _utc_offset_minutes


func _offset_for_date(date: Array) -> int:
	if _use_eu_dst:
		return SkyTime.eu_dst_offset_minutes(int(date[0]), int(date[1]), int(date[2]))
	return _utc_offset_minutes


func _advance_day() -> bool:
	_day_offset += 1
	if _day_offset > MAX_EXTRA_DAYS:
		return false
	var date := SkyTime.shifted_date(_day1_date, _day_offset - 1)
	var win := SunMoon.civil_day_window_jd(int(date[0]), int(date[1]), int(date[2]),
		_offset_for_date(date), _use_eu_dst)
	_cursor_jd = float(win["start_jd_utc"])
	_day_end_jd = float(win["end_jd_utc"])
	return true


func _finish_with_day_best_or_empty() -> void:
	if not _day_best_result.is_empty():
		_result = _day_best_result.duplicate()
	_done = true


## The one "good time" predicate, shared by the finder (acceptable
## candidate instant), the guide (never start a search for an object
## that is already good) and the atlas panel (no clock button then):
## visible to the naked eye, or -- for Uranus/Neptune -- where the
## telescope shows it (status telescope_only with telescope_ok under
## the shared rule).
static func acceptable_state(state: Dictionary) -> bool:
	var status := str(state.get("status", ""))
	return status == CelestialResolver.STATUS_VISIBLE \
		or (status == CelestialResolver.STATUS_TELESCOPE_ONLY and bool(state.get("telescope_ok", false)))


func _evaluate_instant(jd: float) -> void:
	if not _astronomical:
		# Classic sky / renderer off draws none of the atlas objects.
		return
	var sun := SunMoon.sun_state(jd, _lat_deg, _lon_deg)
	var sun_alt_geom := float(sun["alt_deg"])
	# Cheap skip before evaluating Moon/planets/resolver.
	if sun_alt_geom >= SUN_DAY_ALT_DEG:
		return
	if _body_key != "" and sun_alt_geom >= SUN_TWILIGHT_SKIP_DEG:
		return
	if _id == "star:hr424" and sun_alt_geom >= SUN_TWILIGHT_SKIP_DEG:
		return
	if _id == "cluster:m45" and sun_alt_geom >= SUN_CLUSTER_SKIP_DEG:
		return
	var sun_ahead := SunMoon.sun_state(jd + 240.0 / 86400.0, _lat_deg, _lon_deg)
	var sun_rising := float(sun_ahead["alt_deg"]) >= sun_alt_geom
	var phase := DayLight.derive_phase(sun_alt_geom, sun_rising)
	if phase == "day" or phase not in ["evening", "night", "morning"]:
		return
	var moon := SunMoon.moon_state(jd, _lat_deg, _lon_deg)
	var sun_alt_vis := float(sun["alt_apparent_deg"])
	var moon_alt_vis := float(moon["alt_apparent_deg"])
	var moon_k := float(moon["k"])
	var auto_sky_vis := SkyVisibility.evaluate(sun_alt_vis, moon_alt_vis, moon_k,
		"clear", phase, true, _style_preset)
	var manual_sky_vis := SkyVisibility.evaluate(sun_alt_vis, moon_alt_vis, moon_k,
		"clear", phase, false, _style_preset)
	var sun_swell := clampf(1.0 - smoothstep(0.0, 15.0, sun_alt_vis), 0.0, 1.0)
	var sun_radius_rad := CelestialResolver.SUN_REAL_RADIUS_RAD * (1.0 + 0.5 * sun_swell)
	var moon_scale := float(CelestialResolver.MOON_STYLE_SCALE.get(_moon_style.to_upper(), 1.0))
	var moon_radius_rad := CelestialResolver.MOON_REAL_RADIUS_RAD * moon_scale
	var star_basis := SkyMath.j2000_to_world_basis(jd, _lat_deg, _lon_deg, true)
	var planet_override := {}
	if _body_key != "":
		planet_override = Planets.planet_state(_body_key, jd, _lat_deg, _lon_deg, sun)
		if planet_override.is_empty() or float(planet_override["alt_deg"]) <= 0.0:
			return
	var auto_ctx := {
		"jd_utc": jd, "lat_deg": _lat_deg, "lon_deg": _lon_deg,
		"weather": "clear", "day_phase": phase, "automatic": true,
		"style_preset": _style_preset,
		"sun_dir": sun["dir"], "moon_dir": moon["dir"],
		"sun_alt_deg": sun_alt_vis, "moon_alt_deg": moon_alt_vis, "moon_k": moon_k,
		"sun_radius_rad": sun_radius_rad, "moon_radius_rad": moon_radius_rad,
		"planet_size_scale": float(CelestialResolver.STYLE_PLANET_SIZE[_style_preset]),
		"planets_enabled": _planets_enabled, "include_outer_layer": false,
		"sky_vis": auto_sky_vis, "star_basis": star_basis, "catalog": _catalog,
		"planet_batch": [], "astronomical": true,
	}
	var auto_state := CelestialResolver.resolve_one(_id, auto_ctx, planet_override)
	if not acceptable_state(auto_state):
		return
	var manual_ctx := auto_ctx.duplicate()
	manual_ctx["automatic"] = false
	manual_ctx["sky_vis"] = manual_sky_vis
	var manual_state := CelestialResolver.resolve_one(_id, manual_ctx, planet_override)
	if not acceptable_state(manual_state):
		return
	var vis_score := minf(float(auto_state["visibility"]), float(manual_state["visibility"]))
	var alt_score := clampf(float(auto_state["alt_deg"]) / SCORE_ALT_SCALE_DEG, 0.0, 1.0)
	var phase_bonus := SCORE_EVENING_BONUS if phase == "evening" else (SCORE_NIGHT_BONUS if phase == "night" else 0.0)
	var score := vis_score * SCORE_VIS_WEIGHT + alt_score + phase_bonus
	if score > _day_best_score:
		_day_best_score = score
		_day_best_result = {
			"jd": jd,
			"date_offset_days": _day_offset,
			"phase": phase,
			"alt_deg": float(auto_state["alt_deg"]),
			"az_deg": float(auto_state["az_deg"]),
		}
