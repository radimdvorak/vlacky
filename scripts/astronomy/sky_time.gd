extends RefCounted
## Source of date/time and place for the astronomical sky. Pure RefCounted
## (no Node): the caller feeds it the game season state each frame and gets
## a UTC Julian Date back. All internal arithmetic is UTC; civil times use
## an explicit `utc_offset_minutes`.
##
## Time modes:
## - "game" (default for the astronomical sky): the date comes from the
##   world `season` (mid-season; during `season_auto` the date flows
##   smoothly through the season window by `season_progress`), at the
##   local `night_hour`, plus elapsed simulated seconds. The UTC offset
##   follows the EU daylight-saving rule (CET +60, CEST +120) unless
##   `game_dst_eu` is off, in which case `utc_offset_minutes` applies.
## - "real": the device's current UTC instant.
## - "custom": a fully deterministic civil date/time + offset (tests,
##   renders, variant comparisons).
## - "real_date_game_time": today's real calendar date at the game
##   `night_hour`, flowing with simulated seconds.
## ("classic" is not a time mode; it is the `sky_mode` that skips this
## source entirely and keeps the original evening sky.)

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")

const TIME_MODES := ["game", "real", "custom", "real_date_game_time"]
## Season start (month, day); each season runs until the next start.
const SEASON_START := {"spring": [3, 1], "summer": [6, 1], "autumn": [9, 1], "winter": [12, 1]}
const SEASON_ORDER := ["spring", "summer", "autumn", "winter"]

var time_mode := "game"
var latitude_deg := 49.0
var longitude_deg := 16.0
## Civil-time offset east of UTC in minutes (CET = 60). Used by "custom"
## and "real_date_game_time"; "game" uses the EU DST helper by default.
var utc_offset_minutes := 60
## Local night hour (0..24, fractional allowed) the game modes start from.
var night_hour := 22.0
## Anchor year for the date-only "game" mode (season carries no year).
var anchor_year := 2026
var game_dst_eu := true
var custom_year := 2026
var custom_month := 7
var custom_day := 15
var custom_hour := 22
var custom_minute := 30
var custom_second := 0.0
## Simulated seconds accumulated in game-based modes.
var game_elapsed_seconds := 0.0
var time_scale := 1.0
var time_paused := false


static func is_leap_year(year: int) -> bool:
	return year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)


static func days_in_month(year: int, month: int) -> int:
	const DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if month == 2 and is_leap_year(year):
		return 29
	return DAYS[clampi(month, 1, 12) - 1]


## EU daylight saving for a civil date: CEST (+120) from the last Sunday of
## March to the last Sunday of October, CET (+60) otherwise. The switch
## happens at 01:00 UTC; a night-hour sky date is unaffected by the exact
## hour, so the date alone decides here.
static func eu_dst_offset_minutes(year: int, month: int, day: int) -> int:
	if month > 3 and month < 10:
		return 120
	if month < 3 or month > 10:
		return 60
	var boundary_day := _last_sunday_of_month(year, month)
	if month == 3:
		return 120 if day >= boundary_day else 60
	return 120 if day < boundary_day else 60


static func _last_sunday_of_month(year: int, month: int) -> int:
	var last_day := days_in_month(year, month)
	var jd_noon := SkyMath.julian_date(year, month, last_day, 12, 0, 0.0, 0)
	# Weekday of the JD day number: remainder 6 is Sunday (JD 2451545, a
	# Saturday noon, leaves remainder 5).
	var weekday := int(fposmod(floor(jd_noon + 0.5), 7.0))
	var since_sunday := (weekday - 6 + 7) % 7
	return last_day - since_sunday


## Advances game-based night time. A paused simulation (or paused sky
## time) does not move the sky; non-finite or negative deltas are ignored.
func advance(delta: float, simulation_paused: bool) -> void:
	if time_paused or simulation_paused:
		return
	if not is_finite(delta) or delta <= 0.0 or not is_finite(time_scale):
		return
	if time_mode == "game" or time_mode == "real_date_game_time":
		game_elapsed_seconds += delta * time_scale


## UTC Julian Date for the current state. `season_progress` is the fraction
## of the current season-auto interval already elapsed (0 = season start,
## 1 = next season); it only matters in "game" mode with an active cycle.
func resolve_jd_utc(season := "summer", season_auto := false, season_progress := 0.0) -> float:
	match time_mode:
		"real":
			return SkyMath.julian_date_from_unix(Time.get_unix_time_from_system())
		"custom":
			return SkyMath.julian_date(custom_year, custom_month, custom_day, custom_hour, custom_minute, custom_second, utc_offset_minutes)
		"real_date_game_time":
			var today := Time.get_datetime_dict_from_system()
			var base := SkyMath.julian_date(int(today["year"]), int(today["month"]), int(today["day"]), 0, 0, 0.0, utc_offset_minutes)
			return base + night_hour / 24.0 + game_elapsed_seconds / 86400.0
		_:
			return _game_jd(season, season_auto, season_progress)


func _season_window_jd(season: String, year: int, offset_minutes: int) -> Vector2:
	var start: Array = SEASON_START.get(season, [6, 1])
	var index := SEASON_ORDER.find(season)
	var next_season: String = SEASON_ORDER[(index + 1) % SEASON_ORDER.size()] if index >= 0 else "summer"
	var next_start: Array = SEASON_START[next_season]
	var next_year := year + 1 if next_season == "spring" else year
	var jd_start := SkyMath.julian_date(year, int(start[0]), int(start[1]), 0, 0, 0.0, offset_minutes)
	var jd_end := SkyMath.julian_date(next_year, int(next_start[0]), int(next_start[1]), 0, 0, 0.0, offset_minutes)
	return Vector2(jd_start, jd_end)


func _game_jd(season: String, season_auto: bool, season_progress: float) -> float:
	var offset_minutes := utc_offset_minutes
	var window := _season_window_jd(season, anchor_year, 0)
	var fraction := clampf(season_progress, 0.0, 1.0) if season_auto else 0.5
	var naive_midnight := window.x + fraction * (window.y - window.x)
	if game_dst_eu:
		var fields := SkyMath.calendar_from_julian_date(naive_midnight)
		offset_minutes = eu_dst_offset_minutes(int(fields["year"]), int(fields["month"]), int(fields["day"]))
		window = _season_window_jd(season, anchor_year, offset_minutes)
		naive_midnight = window.x + fraction * (window.y - window.x)
	return naive_midnight + night_hour / 24.0 + game_elapsed_seconds / 86400.0


## Effective civil offset (minutes) for a game-mode date, honouring the
## EU DST helper; used for status labels and custom-mode conversions.
func effective_offset_minutes(season := "summer", season_auto := false, season_progress := 0.0) -> int:
	if time_mode == "game" and game_dst_eu:
		var jd := resolve_jd_utc(season, season_auto, season_progress)
		var fields := SkyMath.calendar_from_julian_date(jd + float(utc_offset_minutes) / 1440.0)
		return eu_dst_offset_minutes(int(fields["year"]), int(fields["month"]), int(fields["day"]))
	return utc_offset_minutes
