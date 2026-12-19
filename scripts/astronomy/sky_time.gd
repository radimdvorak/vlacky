extends RefCounted
## Source of date/time and place for the astronomical sky. Pure RefCounted
## (no Node): the caller feeds it the game season state each frame and gets
## a UTC Julian Date back. All internal arithmetic is UTC; civil times use
## an explicit `utc_offset_minutes`.
##
## Time modes:
## - "game": the date comes from the
##   world `season` (mid-season; during `season_auto` the date flows
##   smoothly through the season window by `season_progress`), at the
##   local `night_hour`, plus elapsed simulated seconds. The UTC offset
##   follows the EU daylight-saving rule (CET +60, CEST +120) unless
##   `game_dst_eu` is off, in which case `utc_offset_minutes` applies.
## - "real": the device's current UTC instant. Civil formatting
##   follows the EU DST rule at the asked instant when the device
##   zone is central-European; other zones keep the current OS bias
##   (Godot 4.7 has no per-instant zone API — see `offset_at_jd`).
## - "custom": a fully deterministic civil date/time + offset (tests,
##   renders, variant comparisons). An explicit offset (see
##   `custom_offset_explicit`) applies verbatim everywhere;
##   without one the configured offset behaves like "real".
## - "real_date_game_time": today's real LOCAL calendar date at the
##   game `night_hour`, flowing with simulated seconds;
##   the night hour follows the EU rule like "game" on any device zone.
##   `date_offset_days` shifts that date for the session only (the
##   Planetarium Sky Date bar), never persisted. A fresh install
##   starts in "real" instead (the "Teď" button's mode, via the
##   GraphicsSettings defaults); this source's own default below
##   stays "real_date_game_time" so tests and no-persistence runs
##   remain deterministic and independent of the wall clock.
## ("classic" is not a time mode; it is the `sky_mode` that skips this
## source entirely and keeps the original evening sky.)

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")

const TIME_MODES := ["game", "real", "custom", "real_date_game_time"]
## Season start (month, day); each season runs until the next start.
const SEASON_START := {"spring": [3, 1], "summer": [6, 1], "autumn": [9, 1], "winter": [12, 1]}
const SEASON_ORDER := ["spring", "summer", "autumn", "winter"]

var time_mode := "real_date_game_time"
var latitude_deg := 49.0
var longitude_deg := 16.0
## Civil-time offset east of UTC in minutes (CET = 60). Used by "custom"
## and "real_date_game_time"; "game" uses the EU DST helper by default.
var utc_offset_minutes := 60
## True when the custom offset was given explicitly (SkyState
## `set_custom_datetime`, restored preferences): the entered civil
## time then applies verbatim in the whole custom regime — fixed
## offset for formatting and for civil-day windows. Without it
## (programmatic custom fields) the offset is just a configured
## value and the EU/system rule may apply like in "real".
var custom_offset_explicit := false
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
## Session-only whole-day shift of the local today date in
## "real_date_game_time" mode (the 3D Sky Date bar): the used civil
## date is today + this many days. Deliberately NOT persisted (no
## SkyState.to_dict / GraphicsSettings key), so the next launch
## starts cleanly on Today. Clamped to ±10 years; Main owns the
## cycle-floor reset and the Sun-events refresh around changes.
var date_offset_days := 0:
	set(value):
		date_offset_days = clampi(value, -3660, 3660)
## Live scrub preview (session only): whole-day shift added to the
## resolved JD while the Sky Date bar is dragged, so the sky itself
## (Sun, Moon phase, stars, planets) moves smoothly without a
## synchronous Sun-events recomputation per drag frame. Main sets
## it on a deferred `set_sky_date_offset` and clears it (with a
## full events refresh) when the scrub settles or cancels.
var live_preview_shift_days := 0.0
## Simulated seconds accumulated in game-based modes.
var game_elapsed_seconds := 0.0
var time_scale := 1.0
var time_paused := false
## Frozen JD while time_paused (held across ALL time modes, so a paused
## sky never drifts even in "real" mode across device midnight).
var _frozen_jd_utc := 0.0
var _frozen_valid := false
var _last_jd_utc := NAN
## Continuous season cycle: after a winter -> spring wrap under
## season_auto the spring window anchors one year later, so the flowing
## JD never jumps back a year at the turn of the cycle.
var _cycle_year := 0
var _last_season := ""
## --- II-C day clock (single source of truth for date/time) -------------
## Main drives this layer: it advances `clock_progress` (automatic mode)
## or `manual_elapsed_seconds` (manual mode, 1x inside the phase window),
## caches the Sun events of the current civil date and hands them over
## with `set_clock_events`. While `clock_mode` is not empty, `advance`
## no longer accumulates the legacy night-time elapsed seconds and
## `resolve_jd_utc` follows the day clock instead of `night_hour`.
## `clock_progress` 0 is solar midnight; the balanced mapping splits the
## game day at the fixed shares Night tail 9 % / Morning 12 % / Day 45 %
## (morning half 22.5 %) / Evening 13 % / Night head 21 % (Night 30 %
## total) between solar midnight, civil dawn, sunrise, solar noon,
## sunset, civil dusk and the next solar midnight.
const ANCHOR_PROGRESS := {"morning": 0.176, "day": 0.36, "evening": 0.716, "night": 0.943}
const BALANCED_BOUNDARIES := [0.0, 0.09, 0.21, 0.435, 0.66, 0.79, 1.0]
## True: game hours run uniformly in civil time (real seasonal day
## length). False (default): the balanced distortion above.
var seasonal_day_length := false
## "" = legacy Etapa I behaviour, "manual" = phase anchor + 1x flow to
## the window edge, "auto" = clock_progress through the day.
var clock_mode := ""
var clock_phase := "day"
var clock_progress := 0.0
var clock_events: Dictionary = {}
var clock_events_prev: Dictionary = {}
var clock_events_next: Dictionary = {}
var clock_events_key := ""
## Cached cycle boundaries for the stored events (built once in
## `set_clock_events`; the per-frame resolution used to rebuild them
## twice per call — sorting the neighbours' event lists each time).
## The scalar signature guards against direct `clock_events`
## assignment bypassing `set_clock_events`.
var _cached_boundaries: Array = []
var _cached_prev_boundaries: Array = []
var _bc_key := ""
var _bc_start_cur := NAN
var _bc_start_prev := NAN
var _bc_start_next := NAN
var _bc_transit_cur := NAN
## External simulation pause mirrored by Main: freezes the resolved JD
## exactly like `time_paused` (the automatic `real` source included, so
## a paused game never samples ahead into changing phases/lamps).
var clock_paused := false
## Injectable system-time source for tests (unix seconds); empty means
## the real Time.get_unix_time_from_system().
var real_now_provider: Callable = Callable()
## Injectable system-zone offset source for tests (unix seconds ->
## minutes east of UTC); empty means the OS bias right now. A historical
## or frozen instant in "real" mode resolves through this provider (or
## the frozen capture below), never through the live bias alone, so a
## pause spanning a DST change keeps the offset of the frozen instant.
var real_offset_provider: Callable = Callable()
## Injectable system-zone description for tests: Callable returning
## a Dictionary like `Time.get_time_zone_from_system()` (keys
## "bias" in minutes and "name"); empty means the real OS answer.
## Godot 4.7 exposes only the CURRENT bias/name — the getter takes
## no instant and `get_datetime_dict_from_unix_time` is UTC — so a
## central-European device zone is recognised from this pair and
## its DST answered with the EU rule at the asked instant.
var system_zone_provider: Callable = Callable()
var _frozen_offset_minutes := 0
var _last_real_offset_minutes := 0
var _last_real_offset_valid := false
## Signed whole-day shift of the used civil date below the seasonal
## base (session state; the saved world keeps only the fractional
## progress). Normally 0: the used date is
## `max(seasonal date now, cycle_floor)` (see `_used_civil_date`).
## The one nonzero case is Main shifting the date back a day when
## automatic mode starts from the pre-midnight Night anchor
## (`set_day_auto`), so the first automatic cycle is the previous
## civil date. At every day wrap the shift resets to 0 and
## `cycle_floor` takes over (review fix3 correction): the floor is
## the smallest date the current cycle may use, set at a wrap to
## `used at the end of the ending cycle + 1 day`. An outside write
## to this shift (test setups) drops the floor so the used date
## derives from the seasonal base again; source changes in Main use
## `reset_cycle_floor` instead of writing the shift.
var day_date_offset := 0:
	set(value):
		day_date_offset = value
		if not _offset_internal_write:
			_cycle_floor = []
var _cycle_floor: Array = []
var _offset_internal_write := false
var manual_elapsed_seconds := 0.0
var _manual_anchor_jd := 0.0
var _manual_window_seconds := 0.0


static func is_leap_year(year: int) -> bool:
	return year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)


static func days_in_month(year: int, month: int) -> int:
	const DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if month == 2 and is_leap_year(year):
		return 29
	return DAYS[clampi(month, 1, 12) - 1]


## EU daylight saving for a civil date: CEST (+120) from the last Sunday of
## March to the last Sunday of October, CET (+60) otherwise. Date-only
## helper (status labels); the game-mode resolver evaluates the DST rule
## at the resulting UTC instant via eu_dst_offset_minutes_at_jd.
static func eu_dst_offset_minutes(year: int, month: int, day: int) -> int:
	if month > 3 and month < 10:
		return 120
	if month < 3 or month > 10:
		return 60
	var boundary_day := _last_sunday_of_month(year, month)
	if month == 3:
		return 120 if day >= boundary_day else 60
	return 120 if day < boundary_day else 60


## EU DST offset at a UTC instant: CEST from the last Sunday of March
## 01:00 UTC (inclusive) to the last Sunday of October 01:00 UTC
## (exclusive), CET outside that window.
static func eu_dst_offset_minutes_at_jd(jd_utc: float) -> int:
	var fields := SkyMath.calendar_from_julian_date(jd_utc)
	var year := int(fields["year"])
	var start := SkyMath.julian_date(year, 3, _last_sunday_of_month(year, 3), 1, 0, 0.0, 0)
	var end := SkyMath.julian_date(year, 10, _last_sunday_of_month(year, 10), 1, 0, 0.0, 0)
	return 120 if jd_utc >= start and jd_utc < end else 60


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
	# II-C: Main advances the day clock (manual elapsed / day progress);
	# the legacy night-time accumulation must not run beside it.
	if clock_mode != "":
		return
	if time_paused or simulation_paused:
		return
	if not is_finite(delta) or delta <= 0.0 or not is_finite(time_scale):
		return
	if time_mode == "game" or time_mode == "real_date_game_time":
		game_elapsed_seconds += delta * time_scale


## UTC Julian Date for the current state. `season_progress` is the fraction
## of the current season-auto interval already elapsed (0 = season start,
## 1 = next season); it only matters in "game" mode with an active cycle.
## While time_paused is set the result is frozen at the pause instant in
## every mode (game incl. season_auto flow, real, real_date_game_time).
func _is_frozen() -> bool:
	return time_paused or clock_paused


## Current system time in unix seconds (injectable for tests).
func now_unix() -> float:
	if real_now_provider.is_valid():
		var value: float = float(real_now_provider.call())
		if is_finite(value):
			return value
	return Time.get_unix_time_from_system()


## System zone description like `Time.get_time_zone_from_system()`
## ({"bias": minutes, "name": String}): the injectable provider when
## set (tests), otherwise the OS answer right now.
func _system_zone_dict() -> Dictionary:
	if system_zone_provider.is_valid():
		var value = system_zone_provider.call()
		if value is Dictionary:
			return value
	return Time.get_time_zone_from_system()


## System zone offset (minutes east of UTC) at a unix instant: the
## injectable per-instant provider when set (tests evaluate the EU
## rule at the instant itself), otherwise the current OS bias —
## the only answer the OS gives without a zone database, used for
## live instants only.
func _system_offset_minutes_at_unix(unix_sec: float) -> int:
	if real_offset_provider.is_valid():
		var value: float = float(real_offset_provider.call(unix_sec))
		if is_finite(value):
			return clampi(int(round(value)), -720, 840)
	var zone := _system_zone_dict()
	if zone.has("bias"):
		return clampi(int(zone["bias"]), -720, 840)
	return utc_offset_minutes


## Drops the cached frozen instant: the next resolve re-freezes at
## whatever the (possibly just re-dated) source now resolves to.
## Main calls this when a settled Sky Date change lands on a paused
## sky, so the frozen moment itself moves to the new date.
func drop_frozen() -> void:
	_frozen_valid = false
	_last_jd_utc = NAN


## Presentation JD: the authoritative JD plus the live Sky Date
## preview shift (whole days while the child drags/holds). The
## shift is added ONLY here, at presentation time.
func resolve_jd_utc(season := "summer", season_auto := false, season_progress := 0.0) -> float:
	var authoritative := resolve_authoritative_jd_utc(season, season_auto, season_progress)
	if is_finite(live_preview_shift_days) and live_preview_shift_days != 0.0:
		return authoritative + live_preview_shift_days
	return authoritative


## The authoritative (unshifted) JD: what `_last_jd_utc` and
## `_frozen_jd_utc` cache, what day progress/phase derivation must
## use during a preview, and what a freeze captures — so pausing
## mid-drag can never freeze a shifted instant or apply the shift
## twice, and cancelling a preview while paused returns the exact
## pre-drag instant.
func resolve_authoritative_jd_utc(season := "summer", season_auto := false, season_progress := 0.0) -> float:
	if _is_frozen():
		if not _frozen_valid:
			# Freeze at the last unfrozen instant, not at whatever the
			# source has meanwhile moved to (a `real` source keeps
			# running behind the pause): the caller resolved moments
			# ago, so that instant is the pause point.
			_frozen_jd_utc = _last_jd_utc if is_finite(_last_jd_utc) else _resolve_jd_utc_unfrozen(season, season_auto, season_progress)
			# Capture the zone offset of the frozen instant with it: after
			# a DST change the live OS bias no longer describes the
			# paused moment (review P1, panel status while paused).
			if time_mode == "real":
				_frozen_offset_minutes = _last_real_offset_minutes if _last_real_offset_valid else _system_offset_minutes_at_unix(now_unix())
			_frozen_valid = true
		elif time_mode == "game":
			# Keep the season cycle tracking current even while frozen, so
			# unpausing after a winter -> spring wrap during the pause
			# never lands a year in the past.
			_track_season(season, season_auto)
		return _frozen_jd_utc
	_frozen_valid = false
	_last_jd_utc = _resolve_jd_utc_unfrozen(season, season_auto, season_progress)
	if time_mode == "real":
		_last_real_offset_minutes = _system_offset_minutes_at_unix(now_unix())
		_last_real_offset_valid = true
	return _last_jd_utc


func _resolve_jd_utc_unfrozen(season: String, season_auto: bool, season_progress: float) -> float:
	var result := 0.0
	if clock_mode == "manual" and _manual_anchor_jd > 0.0:
		result = _manual_anchor_jd + manual_elapsed_seconds / 86400.0
	elif clock_mode == "auto":
		match time_mode:
			"real":
				result = SkyMath.julian_date_from_unix(now_unix())
			"custom":
				result = _custom_jd()
			_:
				result = _auto_day_jd(season, season_auto, season_progress)
	else:
		match time_mode:
			"real":
				result = SkyMath.julian_date_from_unix(now_unix())
			"custom":
				result = _custom_jd()
			"real_date_game_time":
				# Legacy branch (no day clock): the LOCAL civil date
				# (today + the session date offset), at the game
				# night hour — never the UTC date dictionary, which
				# lags a day behind local time after midnight. On an
				# EU zone the wall-clock instant converts through
				# the EU civil rule, so a spring-transition
				# night_hour of 0.5 lands at 23:30 UTC the day
				# before (00:30 CET), not an hour off via the
				# date's post-transition offset.
				var date := _base_civil_date(season, season_auto, season_progress)
				var civil_jd := SkyMath.julian_date(int(date[0]), int(date[1]), int(date[2]), 0, 0, 0.0, 0) + night_hour / 24.0 + game_elapsed_seconds / 86400.0
				if clock_use_eu_dst():
					result = _eu_civil_to_jd(civil_jd)
				else:
					var base := SkyMath.julian_date(int(date[0]), int(date[1]), int(date[2]), 0, 0, 0.0, _offset_for_date(date))
					result = base + night_hour / 24.0 + game_elapsed_seconds / 86400.0
			_:
				result = _game_jd(season, season_auto, season_progress)
	# No preview shift here: the unfrozen resolver is authoritative
	# only; `resolve_jd_utc` adds the shift at presentation time.
	return result


## Season window as civil-calendar JD numbers (offset 0 spelling). A plain
## Dictionary of 64-bit floats: Vector2 would store 32-bit floats and round
## a JD near 2.46M to whole 6-hour steps, silently dropping the zone
## offset (a ~30 degree sphere error).
func _season_window_jd(season: String, year: int) -> Dictionary:
	var start: Array = SEASON_START.get(season, [6, 1])
	var index := SEASON_ORDER.find(season)
	var next_season: String = SEASON_ORDER[(index + 1) % SEASON_ORDER.size()] if index >= 0 else "summer"
	var next_start: Array = SEASON_START[next_season]
	var next_year := year + 1 if next_season == "spring" else year
	var jd_start := SkyMath.julian_date(year, int(start[0]), int(start[1]), 0, 0, 0.0, 0)
	var jd_end := SkyMath.julian_date(next_year, int(next_start[0]), int(next_start[1]), 0, 0, 0.0, 0)
	return {"start": jd_start, "end": jd_end}


## Civil time (local wall clock as JD numbers) of the game-mode night:
## season window fraction + night hour + elapsed simulated seconds.
## Season-cycle bookkeeping: a winter -> spring wrap under season_auto
## advances the anchor year so the flowing civil JD never jumps back.
func _track_season(season: String, season_auto: bool) -> void:
	if season_auto and _last_season == "winter" and season == "spring":
		_cycle_year += 1
	_last_season = season


func _game_civil_jd(season: String, season_auto: bool, season_progress: float) -> float:
	_track_season(season, season_auto)
	var fraction := clampf(season_progress, 0.0, 1.0) if season_auto else 0.5
	var window := _season_window_jd(season, anchor_year + _cycle_year)
	var civil_midnight: float = lerpf(float(window["start"]), float(window["end"]), fraction)
	return civil_midnight + night_hour / 24.0 + game_elapsed_seconds / 86400.0


func _game_jd(season: String, season_auto: bool, season_progress: float) -> float:
	var civil_jd := _game_civil_jd(season, season_auto, season_progress)
	if not game_dst_eu:
		return civil_jd - float(utc_offset_minutes) / 1440.0
	return _eu_civil_to_jd(civil_jd)


## UTC JD of a civil time under the EU DST rule, evaluated at the
## resulting instant: both candidate instants agree -> unambiguous,
## use that offset. Spring gap (civil 02:00-02:59 does not exist):
## map monotonically onto the transition instant itself (01:00 UTC,
## CEST +120), so the civil sequence 01:59 -> 02:30 -> 03:00 ->
## 03:30 never jumps back. Autumn fold (civil 02:00-02:59 occurs
## twice): deterministically pick standard time CET (+60).
static func _eu_civil_to_jd(civil_jd: float) -> float:
	var jd_cet := civil_jd - 60.0 / 1440.0
	var jd_cest := civil_jd - 120.0 / 1440.0
	var offset_cet := eu_dst_offset_minutes_at_jd(jd_cet)
	var offset_cest := eu_dst_offset_minutes_at_jd(jd_cest)
	if offset_cet == 120 and offset_cest == 60:
		var fields := SkyMath.calendar_from_julian_date(jd_cet)
		var year := int(fields["year"])
		return SkyMath.julian_date(year, 3, _last_sunday_of_month(year, 3), 1, 0, 0.0, 0)
	if offset_cest == 120 and offset_cet == 60:
		return jd_cet
	return civil_jd - float(offset_cet) / 1440.0


## UTC JD of the custom civil datetime. With an explicit offset
## the entered time applies verbatim. Without one (implicit
## custom: fresh-install defaults stepped only via the source
## switch, programmatic fields) a central-European configured
## CET/CEST offset converts with the SAME EU rule the panel
## formats with (`clock_use_eu_dst`), so the entered hour shows
## as entered — never converted fixed +01:00 and displayed +02:00.
func _custom_jd() -> float:
	var civil := SkyMath.julian_date(custom_year, custom_month, custom_day, custom_hour, custom_minute, custom_second, 0)
	if clock_use_eu_dst():
		return _eu_civil_to_jd(civil)
	return civil - float(utc_offset_minutes) / 1440.0


## Effective civil offset (minutes) at the resolved instant, for
## status labels. Derived from the RESOLVED instant itself, so
## while paused it comes from the same frozen JD the panel shows
## (never from the live, still-flowing civil clock); every source
## goes through `offset_at_jd`, so the status and the panel agree.
func effective_offset_minutes(season := "summer", season_auto := false, season_progress := 0.0) -> int:
	return offset_at_jd(resolve_jd_utc(season, season_auto, season_progress))


# --- II-C day clock -------------------------------------------------------
# Main owns the advance (`day_progress`, manual elapsed) and the Sun
# events cache (~13 ms per civil date); this class owns every mapping
# between progress, civil date and UTC JD. SunMoon preloads SkyTime, so
# events arrive as data, never through a call back into SunMoon.

func clock_active() -> bool:
	return clock_mode in ["manual", "auto"]


func set_clock_progress(value: float) -> void:
	clock_progress = fposmod(value, 1.0) if is_finite(value) else 0.0


## Advances the automatic clock by a progress delta (Main computes
## delta / (day_auto_minutes * 60) and passes the current season state
## so a wrap can apply the rollover rule). A wrap ALWAYS moves the
## cycle date forward — by the max rule in `_roll_day_date`, never by
## blindly stacking whole days on the seasonal base (the former
## cumulative offset drifted across season transitions under
## `season_auto`). Returns the wrap count; Main publishes the new
## date's events in the same step when it is non-zero.
func add_clock_progress(delta: float, season := "summer", season_auto := false, season_progress := 0.0) -> int:
	if not is_finite(delta) or delta == 0.0:
		return 0
	var total := clock_progress + delta
	var wraps := floori(total)
	clock_progress = total - float(wraps)
	if wraps > 0:
		_roll_day_date(wraps, season, season_auto, season_progress)
	elif wraps < 0:
		_offset_internal_write = true
		day_date_offset += wraps
		_offset_internal_write = false
		_cycle_floor = []
	if wraps != 0:
		_manual_anchor_jd = 0.0
	return wraps


static func _date_noon_jd(date: Array) -> float:
	return SkyMath.julian_date(int(date[0]), int(date[1]), int(date[2]), 12, 0, 0.0, 0)


static func _date_from_noon_jd(jd: float) -> Array:
	var fields := SkyMath.calendar_from_julian_date(jd)
	return [int(fields["year"]), int(fields["month"]), int(fields["day"])]


## Rollover rule (review fix3 correction), applied once per wrap
## inside `add_clock_progress` so progress and the cycle floor change
## in the same step: the floor becomes `used at the end of the ending
## cycle + 1 day`, where `used` is `_used_civil_date` evaluated at
## the wrap moment, before the overflow — the SAME function that
## answers between wraps, so a seasonal date that advanced during
## the ending cycle is honoured instead of rewound to the date the
## previous wrap assigned (the former pin rule sent the sky back
## almost two days at the second wrap under a running
## `season_auto`). The new cycle then uses
## `max(seasonal date now, cycle_floor)`: deviation from the seasonal
## date is at most the one day the floor adds (zero once the seasonal
## date overtakes it), nothing accumulates across wraps or season
## transitions, and the JD stays monotonic — a mid-cycle seasonal
## crossing only ever pushes `used` forward.
func _roll_day_date(wraps: int, season: String, season_auto: bool, season_progress: float) -> void:
	for i in wraps:
		var used_end_jd := _date_noon_jd(_used_civil_date(season, season_auto, season_progress))
		_cycle_floor = _date_from_noon_jd(used_end_jd + 1.0)
		_offset_internal_write = true
		day_date_offset = 0
		_offset_internal_write = false


## Stores the Sun events of the current civil date plus its neighbours
## (prev/next default empty for bare callers; the balanced boundaries
## then fall back to the uniform mapping). Main caches all three.
func set_clock_events(key: String, events: Dictionary, events_prev: Dictionary = {}, events_next: Dictionary = {}) -> void:
	clock_events_key = key
	clock_events = events
	clock_events_prev = events_prev
	clock_events_next = events_next
	# Build the cycle boundaries once with the events; steady frames
	# then resolve against the cache instead of rebuilding (and
	# re-sorting) the neighbours' event lists per call.
	_cached_boundaries = cycle_boundaries(clock_events_prev, clock_events, clock_events_next)
	_cached_prev_boundaries = _compute_prev_boundaries()
	_capture_boundaries_signature()
	if clock_mode == "manual":
		_recompute_manual_anchor()


func _capture_boundaries_signature() -> void:
	_bc_key = clock_events_key
	_bc_start_cur = _dict_jd(clock_events, "day_start_jd_utc")
	_bc_start_prev = _dict_jd(clock_events_prev, "day_start_jd_utc")
	_bc_start_next = _dict_jd(clock_events_next, "day_start_jd_utc")
	_bc_transit_cur = _dict_jd(clock_events, "transit_jd_utc")


static func _sig_eq(a: float, b: float) -> bool:
	return a == b or (is_nan(a) and is_nan(b))


func _boundaries_cache_valid() -> bool:
	return _bc_key == clock_events_key \
		and _sig_eq(_bc_start_cur, _dict_jd(clock_events, "day_start_jd_utc")) \
		and _sig_eq(_bc_start_prev, _dict_jd(clock_events_prev, "day_start_jd_utc")) \
		and _sig_eq(_bc_start_next, _dict_jd(clock_events_next, "day_start_jd_utc")) \
		and _sig_eq(_bc_transit_cur, _dict_jd(clock_events, "transit_jd_utc"))


func set_manual_phase(phase: String, keep_elapsed := false) -> void:
	clock_phase = phase
	if not keep_elapsed:
		manual_elapsed_seconds = 0.0
	_recompute_manual_anchor()


## Re-anchors manual elapsed so the resolved instant stays at
## `jd_utc` (automatic -> manual switch without a time jump):
## elapsed = jd - anchor, deliberately UNclamped — the derived
## phase at the instant can sit before its anchor (Night starts
## before midnight-90min) or past the manual window end (the
## deep Night runs hours past midnight+2h in winter), and the
## switch must preserve the instant anyway. The preserved value
## survives recomputes with the same anchor (`_recompute_manual_anchor`
## only clamps when the anchor itself changes); `advance_manual_clock`
## then holds it frozen beyond the window instead of snapping back.
func set_manual_elapsed_for_jd(jd_utc: float) -> void:
	if _manual_anchor_jd <= 0.0 or not is_finite(jd_utc):
		return
	manual_elapsed_seconds = (jd_utc - _manual_anchor_jd) * 86400.0


func reset_manual_clock() -> void:
	manual_elapsed_seconds = 0.0
	_recompute_manual_anchor()


## Advances manual time 1x, stopping at the phase window edge.
## An elapsed preserved beyond the window (automatic -> manual
## switch in the deep Night) stands still instead of snapping
## back to the window edge — the instant is never rewritten.
func advance_manual_clock(seconds: float, simulation_paused: bool) -> void:
	if clock_mode != "manual" or _is_frozen() or simulation_paused:
		return
	if not is_finite(seconds) or seconds <= 0.0:
		return
	if manual_elapsed_seconds <= _manual_window_seconds:
		manual_elapsed_seconds = minf(manual_elapsed_seconds + seconds, _manual_window_seconds)


func manual_anchor_jd() -> float:
	return _manual_anchor_jd


func manual_window_seconds() -> float:
	return _manual_window_seconds


## The DEVICE's local offset at an instant, strictly from the
## device timezone: the EU DST rule evaluated at the instant on a
## central-European system zone, an injectable provider in tests,
## otherwise the current system bias. Never the sky's configured
## `utc_offset_minutes` — a Los Angeles device with the default
## +60 sky offset still gets its real local date.
func _device_local_offset_minutes(unix_sec: float, jd_utc: float) -> int:
	if _is_eu_central_zone(_system_zone_dict()):
		if real_offset_provider.is_valid():
			var value: float = float(real_offset_provider.call(unix_sec))
			if is_finite(value):
				return clampi(int(round(value)), -720, 840)
		return eu_dst_offset_minutes_at_jd(jd_utc)
	return _system_offset_minutes_at_unix(unix_sec)


## Today's LOCAL civil date [year, month, day] at `now_unix()`:
## the UTC instant shifted by the device's local offset in force
## at that instant (`_device_local_offset_minutes` — none of its
## branches call back into the civil-date helpers, so this cannot
## recurse). (The UTC dictionary from
## `get_datetime_dict_from_unix_time` is a day behind local time
## between local midnight and the offset.)
func local_today_date() -> Array:
	var unix_sec := now_unix()
	var jd := SkyMath.julian_date_from_unix(unix_sec)
	var offset := _device_local_offset_minutes(unix_sec, jd)
	var fields := SkyMath.calendar_from_julian_date(jd + float(offset) / 1440.0)
	return [int(fields["year"]), int(fields["month"]), int(fields["day"])]


## The device's LOCAL civil clock time [hour, minute] at `now_unix()`
## (same device-zone rule as `local_today_date`) — the live analog
## clock hands of the "Teď" button.
func local_now_hms() -> Array:
	var unix_sec := now_unix()
	var jd := SkyMath.julian_date_from_unix(unix_sec)
	var offset := _device_local_offset_minutes(unix_sec, jd)
	var fields := SkyMath.calendar_from_julian_date(jd + float(offset) / 1440.0)
	return [int(fields.get("hour", 0)), int(fields.get("minute", 0))]


## Meteorological season for a calendar month: Dec/Jan/Feb winter,
## Mar/Apr/May spring, Jun/Jul/Aug summer, Sep/Oct/Nov autumn.
static func season_for_month(month: int) -> String:
	match clampi(month, 1, 12):
		12, 1, 2:
			return "winter"
		3, 4, 5:
			return "spring"
		6, 7, 8:
			return "summer"
		_:
			return "autumn"


## The season of today's real LOCAL calendar date.
func real_local_season() -> String:
	return season_for_month(int(local_today_date()[1]))


static func shifted_date(date: Array, days: int) -> Array:
	return _date_from_noon_jd(_date_noon_jd(date) + float(days))


## Source civil date [year, month, day] without any day-clock
## rollover offset: the season window fraction (or its mid-season
## date), today (real sources) or the custom date. The hybrid
## source shifts today by the session `date_offset_days`; the
## day-clock floor/rollover in `_used_civil_date` still applies on
## top, so manual phases and the automatic cycle keep working on
## the shifted date.
func _base_civil_date(season: String, season_auto: bool, season_progress: float) -> Array:
	match time_mode:
		"custom":
			return [custom_year, custom_month, custom_day]
		"real":
			return local_today_date()
		"real_date_game_time":
			var today := local_today_date()
			if date_offset_days == 0:
				return today
			return shifted_date(today, date_offset_days)
		_:
			_track_season(season, season_auto)
			var fraction := clampf(season_progress, 0.0, 1.0) if season_auto else 0.5
			var window := _season_window_jd(season, anchor_year + _cycle_year)
			var instant: float = lerpf(float(window["start"]), float(window["end"]), fraction)
			var fields := SkyMath.calendar_from_julian_date(instant)
			return [int(fields["year"]), int(fields["month"]), int(fields["day"])]


## The single civil-date authority for the day clock (review fix3
## correction): `used = max(seasonal base date now + signed shift,
## cycle_floor)`. The seasonal base is continuous under
## `season_auto`, including across a season transition, where the
## next window starts exactly at the previous window's end; the
## floor only holds the date one day past a still date, and the
## signed shift is the pre-midnight Night-anchor case in Main.
## `_roll_day_date` evaluates this same function at a wrap, so the
## date between wraps and the date a wrap carries forward can never
## disagree.
func _used_civil_date(season: String, season_auto: bool, season_progress: float) -> Array:
	var base := _base_civil_date(season, season_auto, season_progress)
	# The floor (and the signed shift) govern ONLY the game clock
	# sources — the seasonal calendar and the hybrid real date. Real/custom sources answer their own
	# date verbatim: a floor left over from a winter game session
	# must never pull a custom summer date back to winter events
	# (review fix3 point 1). Main also resets the floor at every
	# time-mode/custom-date change, so returning to the game source
	# starts clean.
	# The hybrid "real_date_game_time" keeps the game clock flowing
	# over a still real date, so it needs the floor like "game".
	if time_mode == "real" or time_mode == "custom":
		return base
	var used_jd := _date_noon_jd(base) + float(day_date_offset)
	if not _cycle_floor.is_empty():
		used_jd = maxf(used_jd, _date_noon_jd(_cycle_floor))
	return _date_from_noon_jd(used_jd)


## Civil date [year, month, day] the day clock currently sits on.
func clock_civil_date(season := "summer", season_auto := false, season_progress := 0.0) -> Array:
	return _used_civil_date(season, season_auto, season_progress)


## Conscious reset of the cycle floor to the CURRENT seasonal base
## date (review fix3 point 2): Main calls this at every change of
## the season-date source — `season_auto` on/off, manual season
## pick, undo/redo, world load/reset — with the NEW source state as
## arguments. The used date may jump at a reset (e.g. turning
## `season_auto` off returns the date to mid-season); what it must
## never do is keep a floor from the old source and land weeks
## ahead of the new seasonal date at the next wrap.
func reset_cycle_floor(season := "summer", season_auto := false, season_progress := 0.0) -> void:
	_cycle_floor = _base_civil_date(season, season_auto, season_progress)
	_offset_internal_write = true
	day_date_offset = 0
	_offset_internal_write = false


## History-only cycle-floor snapshot/restore (undo state never rides
## in world files): the getter returns a copy of the [year, month,
## day] floor (empty when unset); the setter takes such an array plus
## the signed rollover shift (default 0, like `reset_cycle_floor`)
## and installs both without clearing the floor.
func get_cycle_floor() -> Array:
	return _cycle_floor.duplicate()


func set_cycle_floor(value: Array, signed_offset := 0) -> void:
	_cycle_floor = value.duplicate()
	_offset_internal_write = true
	day_date_offset = signed_offset
	_offset_internal_write = false


## Rolls the cycle date one day past the currently used date (the
## floor becomes `used + 1 day`, the signed shift clears). Used
## when the resolved instant sits in the previous cycle's tail
## (e.g. the Night anchor 90 minutes before solar midnight while
## the clock date still labels the ending cycle): the coming
## cycle's events must become current so the manual anchor lands
## on the coming night instead of the previous one.
func roll_cycle_date_forward(season := "summer", season_auto := false, season_progress := 0.0) -> void:
	var used := _used_civil_date(season, season_auto, season_progress)
	_cycle_floor = _date_from_noon_jd(_date_noon_jd(used) + 1.0)
	_offset_internal_write = true
	day_date_offset = 0
	_offset_internal_write = false


## Whether civil-day windows (SunMoon events, cache keys) follow
## the EU DST rule — the same zone decision as panel formatting in
## `offset_at_jd`, so transition days are 23/25 h in the game,
## real and hybrid sources on a central-European zone alike. A
## custom source with an explicit offset always uses fixed-offset
## windows.
func clock_use_eu_dst() -> bool:
	return _panel_dst_uses_eu_rule()


## Tag of the civil-window rule in force for the current source,
## part of every events cache key: the same date+offset can mean
## a 23/25 h EU window or a fixed 24 h window (explicit custom
## +02:00 vs central-European real on 2026-03-29 both key +120),
## and the cache/prefetch must never serve one for the other.
## "eu" = EU DST rule windows, "sys" = system-zone offset now
## (real source without the EU rule), "fix" = configured offset.
func window_rule_tag() -> String:
	if clock_use_eu_dst():
		return "eu"
	if time_mode == "real":
		return "sys"
	return "fix"


## Civil offset (minutes) of the day-clock date, for SunMoon events.
func clock_offset_minutes(season := "summer", season_auto := false, season_progress := 0.0) -> int:
	if clock_use_eu_dst():
		return _offset_for_date(clock_civil_date(season, season_auto, season_progress))
	if time_mode == "real":
		return _system_offset_minutes_at_unix(now_unix())
	return utc_offset_minutes


func _offset_for_date(date: Array) -> int:
	if clock_use_eu_dst():
		return eu_dst_offset_minutes(int(date[0]), int(date[1]), int(date[2]))
	if time_mode == "real":
		return _system_offset_minutes_at_unix(now_unix())
	return utc_offset_minutes


## Cache key for one civil date's Sun events at the current
## place/zone, including the window rule tag (see `window_rule_tag`).
func clock_date_key(season := "summer", season_auto := false, season_progress := 0.0) -> String:
	var date := clock_civil_date(season, season_auto, season_progress)
	return "%d-%02d-%02d|%d|%s" % [int(date[0]), int(date[1]), int(date[2]), clock_offset_minutes(season, season_auto, season_progress), window_rule_tag()]


func _civil_window_jd_at(year: int, month: int, day: int, offset_minutes: int, use_eu_dst: bool) -> Dictionary:
	var start_offset := eu_dst_offset_minutes(year, month, day) if use_eu_dst else offset_minutes
	var start := SkyMath.julian_date(year, month, day, 0, 0, 0.0, start_offset)
	var next := SkyMath.calendar_from_julian_date(SkyMath.julian_date(year, month, day, 12, 0, 0.0, 0) + 1.0)
	var ny := int(next["year"])
	var nm := int(next["month"])
	var nd := int(next["day"])
	var end_offset := eu_dst_offset_minutes(ny, nm, nd) if use_eu_dst else offset_minutes
	var end := SkyMath.julian_date(ny, nm, nd, 0, 0, 0.0, end_offset)
	return {"start_jd_utc": start, "end_jd_utc": end}


func _event_jd(key: String) -> float:
	var value = clock_events.get(key)
	return float(value) if (value is float or value is int) and is_finite(float(value)) else NAN


static func _dict_jd(dict: Dictionary, key: String) -> float:
	var value = dict.get(key)
	return float(value) if (value is float or value is int) and is_finite(float(value)) else NAN


static func _all_event_jds(dicts: Array, key: String) -> Array:
	var out: Array = []
	for dict in dicts:
		var list: Array = dict.get(key, [])
		for value in list:
			if (value is float or value is int) and is_finite(float(value)):
				out.append(float(value))
	out.sort()
	return out


static func _last_le(values: Array, limit: float) -> float:
	var found := NAN
	for value in values:
		if float(value) <= limit:
			found = float(value)
	return found


static func _first_ge(values: Array, limit: float) -> float:
	for value in values:
		if float(value) >= limit:
			return float(value)
	return NAN


## Ascending cycle boundaries around one solar noon, built from the
## neighbouring dates' event lists (never from the summary fields,
## whose "first event of the day" pairing can sit in the wrong half of
## a DST/polar day and run the mapping backwards): [solar midnight
## before noon, civil dawn, sunrise, transit, sunset, civil dusk,
## solar midnight after noon]. The midnights are the midpoints of the
## surrounding sunset/sunrise pair (the lower culmination). Empty when
## any event is missing (polar) or the result is not ascending.
static func cycle_boundaries(before: Dictionary, center: Dictionary, after: Dictionary) -> Array:
	var transit := _dict_jd(center, "transit_jd_utc")
	if not is_finite(transit):
		return []
	var dicts := [before, center, after]
	var rises := _all_event_jds(dicts, "rises_jd_utc")
	var sets := _all_event_jds(dicts, "sets_jd_utc")
	var sunrise_before := _last_le(rises, transit)
	var sunrise_after := _first_ge(rises, transit)
	var sunset_before := _last_le(sets, transit)
	var sunset_after := _first_ge(sets, transit)
	var dawn := _dict_jd(center, "civil_dawn_jd_utc")
	var dusk := _dict_jd(center, "civil_dusk_jd_utc")
	if not (is_finite(sunrise_before) and is_finite(sunrise_after) and is_finite(sunset_before)
			and is_finite(sunset_after) and is_finite(dawn) and is_finite(dusk)):
		return []
	if dawn > transit or dusk < transit:
		return []
	var out := [(sunset_before + sunrise_before) * 0.5, dawn, sunrise_before, transit,
		sunset_after, dusk, (sunset_after + sunrise_after) * 0.5]
	for i in out.size() - 1:
		if not float(out[i]) < float(out[i + 1]):
			return []
	return out


func _current_boundaries() -> Array:
	if _boundaries_cache_valid():
		return _cached_boundaries
	return cycle_boundaries(clock_events_prev, clock_events, clock_events_next)


## Tail of the previous cycle (for instants before the current
## midnight, e.g. the manual Night anchor 90 min ahead of it): only
## the dusk -> midnight segment is needed there, and it builds from
## the previous date's dusk plus the sunset/sunrise pair around its
## noon — indices 0..4 stay NAN and the inverse skips those segments.
func _prev_boundaries() -> Array:
	if _boundaries_cache_valid():
		return _cached_prev_boundaries
	return _compute_prev_boundaries()


func _compute_prev_boundaries() -> Array:
	if clock_events_prev.is_empty() or clock_events.is_empty():
		return []
	var transit := _dict_jd(clock_events_prev, "transit_jd_utc")
	var dusk := _dict_jd(clock_events_prev, "civil_dusk_jd_utc")
	if not (is_finite(transit) and is_finite(dusk)):
		return []
	var sets := _all_event_jds([clock_events_prev, clock_events], "sets_jd_utc")
	var rises := _all_event_jds([clock_events_prev, clock_events], "rises_jd_utc")
	var sunset_after := _first_ge(sets, transit)
	var sunrise_after := _first_ge(rises, transit)
	if not (is_finite(sunset_after) and is_finite(sunrise_after)):
		return []
	var midnight_after := (sunset_after + sunrise_after) * 0.5
	if not dusk < midnight_after:
		return []
	return [NAN, NAN, NAN, NAN, NAN, dusk, midnight_after]


## Solar midnight opening the current cycle (uniform mapping origin),
## falling back to the summary field when lists are unavailable.
func _cycle_midnight_jd() -> float:
	var bounds := _current_boundaries()
	if not bounds.is_empty():
		return float(bounds[0])
	return _event_jd("solar_midnight_jd_utc")


## Civil-day window [start, end] UTC JD of the current clock date.
## Built only by the uniform-mapping fallbacks in `_auto_day_jd`
## that actually interpolate inside it (review fix3 P2): the cached
## boundaries of the stored events answer every steady frame, and
## materialising the date/window there cost calendar conversions
## per resolution for nothing.
func _clock_civil_window(season: String, season_auto: bool, season_progress: float) -> Dictionary:
	var date := clock_civil_date(season, season_auto, season_progress)
	var offset := _offset_for_date(date)
	return _civil_window_jd_at(int(date[0]), int(date[1]), int(date[2]), offset, clock_use_eu_dst())


func _auto_day_jd(season: String, season_auto: bool, season_progress: float) -> float:
	# Season-cycle tracking only (a string compare): the winter ->
	# spring cycle year must advance even on frames the cached
	# boundaries answer without materialising the civil date/window.
	_track_season(season, season_auto)
	# One boundaries fetch per resolution (cached with the events):
	# the cycle midnight is bounds[0], never a second rebuild.
	var bounds := _current_boundaries()
	var midnight := float(bounds[0]) if not bounds.is_empty() else _event_jd("solar_midnight_jd_utc")
	if seasonal_day_length:
		if is_finite(midnight):
			return midnight + clock_progress
		var window := _clock_civil_window(season, season_auto, season_progress)
		return lerpf(float(window["start_jd_utc"]), float(window["end_jd_utc"]), clock_progress)
	if bounds.is_empty():
		if is_finite(midnight):
			return midnight + clock_progress
		var fallback_window := _clock_civil_window(season, season_auto, season_progress)
		return lerpf(float(fallback_window["start_jd_utc"]), float(fallback_window["end_jd_utc"]), clock_progress)
	for i in BALANCED_BOUNDARIES.size() - 1:
		var p0: float = BALANCED_BOUNDARIES[i]
		var p1: float = BALANCED_BOUNDARIES[i + 1]
		if clock_progress <= p1 or i == BALANCED_BOUNDARIES.size() - 2:
			var t := clampf((clock_progress - p0) / maxf(p1 - p0, 0.0) if p1 > p0 else 0.0, 0.0, 1.0)
			return lerpf(float(bounds[i]), float(bounds[i + 1]), t)
	return float(bounds[0])


## Inverse of the automatic mapping for the stored events (mode switches
## without a time jump, and progress derivation in real/custom sources).
## The cycle containing the instant is located first, so an anchor
## before the current cycle's midnight maps into the previous cycle
## (progress near 1) instead of clipping to 0 and jumping ~90 minutes.
func progress_for_jd(jd_utc: float) -> float:
	if not is_finite(jd_utc):
		return clock_progress
	if seasonal_day_length or clock_events.is_empty():
		var m := _cycle_midnight_jd()
		return fposmod(jd_utc - m, 1.0) if is_finite(m) else clock_progress
	var bounds := _current_boundaries()
	if bounds.is_empty():
		var m2 := _cycle_midnight_jd()
		return fposmod(jd_utc - m2, 1.0) if is_finite(m2) else clock_progress
	var cycle := bounds
	if jd_utc < float(bounds[0]):
		var prev := _prev_boundaries()
		if not prev.is_empty():
			cycle = prev
	elif jd_utc >= float(bounds[bounds.size() - 1]):
		var span: float = float(bounds[bounds.size() - 1]) - float(bounds[0])
		cycle = []
		for value in bounds:
			cycle.append(float(value) + span)
	for i in cycle.size() - 1:
		var j0: float = cycle[i]
		var j1: float = cycle[i + 1]
		if not (is_finite(j0) and is_finite(j1)):
			continue
		if jd_utc <= j1 or i == cycle.size() - 2:
			var t := clampf((jd_utc - j0) / maxf(j1 - j0, 0.000001), 0.0, 1.0)
			return lerpf(float(BALANCED_BOUNDARIES[i]), float(BALANCED_BOUNDARIES[i + 1]), t)
	return 0.0


## Central-European zone (the CET/CEST pair following the EU DST
## rule), recognised from the system zone description: a reported
## name decides alone ("Central Europe Standard Time" on Windows,
## "Europe/Prague"/"CET"/"CEST" elsewhere — a +60 bias under any
## other name, e.g. West Africa, has no DST); only a missing name
## falls back to the +60/+120 bias pair.
static func _is_eu_central_zone(info: Dictionary) -> bool:
	var zone_name := str(info.get("name", "")).strip_edges().to_lower()
	if zone_name != "":
		return zone_name.contains("central europe") or zone_name.contains("europe/prague") \
			or zone_name.contains("mitteleurop") or zone_name in ["cet", "cest"]
	var bias_value = info.get("bias")
	if bias_value is int or bias_value is float:
		return int(bias_value) in [60, 120]
	return false


## Whether civil formatting (and day windows) follow the EU DST
## rule at the asked instant: the game source with `game_dst_eu`,
## the hybrid source likewise while its configured offset is the
## CET/CEST pair (it runs on the game clock, so the device zone
## only picks today's date), the real source (and the hybrid one
## with any other offset) on a central-European system zone,
## and the custom source without an explicit offset when its
## configured offset is the CET/CEST pair on such a zone. A custom
## source WITH an explicit offset never follows the rule — the
## entered civil time applies verbatim (fixed offset everywhere).
func _panel_dst_uses_eu_rule() -> bool:
	match time_mode:
		"game":
			return game_dst_eu
		"real_date_game_time":
			return (game_dst_eu and utc_offset_minutes in [60, 120]) or _is_eu_central_zone(_system_zone_dict())
		"real":
			return _is_eu_central_zone(_system_zone_dict())
		"custom":
			return not custom_offset_explicit and utc_offset_minutes in [60, 120] and _is_eu_central_zone(_system_zone_dict())
	return false


## Civil offset (minutes) in force at a UTC instant — EU DST evaluated
## at the instant itself; the panel status derives its displayed date
## and offset from the resolved (possibly frozen) JD through this, and
## formats every displayed event with the offset of ITS OWN instant
## (a sunrise after the spring transition keeps CEST even when the
## displayed hour is still CET, in every time source).
##
## Limitation for non-central-European system zones: Godot 4.7
## exposes only the CURRENT bias (`Time.get_time_zone_from_system()`
## takes no instant; on 4.7.2 `get_datetime_dict_from_unix_time` is
## UTC), so an event across a DST transition in such a zone cannot
## be answered — the "real" source keeps the current bias (the
## frozen capture while paused) and the custom source (like a hybrid
## one configured off the CET/CEST pair) its configured offset. Central-European zones are recognised by
## `_is_eu_central_zone` and answered with the EU rule everywhere.
## An injectable per-instant provider (tests) outranks the zone
## detection in the real, hybrid and non-explicit custom sources;
## a custom source with an explicit offset always answers with
## that fixed offset (the entered civil time applies verbatim).
func offset_at_jd(jd_utc: float) -> int:
	if time_mode == "custom" and custom_offset_explicit:
		return utc_offset_minutes
	if time_mode != "game" and real_offset_provider.is_valid():
		return _system_offset_minutes_at_unix((jd_utc - SkyMath.UNIX_EPOCH_JD) * 86400.0)
	if clock_use_eu_dst():
		return eu_dst_offset_minutes_at_jd(jd_utc)
	if time_mode == "real":
		if _is_frozen() and _frozen_valid:
			return _frozen_offset_minutes
		return _system_offset_minutes_at_unix(now_unix())
	return utc_offset_minutes


## Civil offset (minutes) that "real_date_game_time" applies at `jd_utc`
## (mirrors `_panel_dst_uses_eu_rule` / `offset_at_jd` for that mode
## without mutating `time_mode`).
func hybrid_offset_minutes_at_jd(jd_utc: float) -> int:
	if real_offset_provider.is_valid():
		return _system_offset_minutes_at_unix((jd_utc - SkyMath.UNIX_EPOCH_JD) * 86400.0)
	if (game_dst_eu and utc_offset_minutes in [60, 120]) or _is_eu_central_zone(_system_zone_dict()):
		return eu_dst_offset_minutes_at_jd(jd_utc)
	return utc_offset_minutes


func anchor_progress(phase: String) -> float:
	return float(ANCHOR_PROGRESS.get(phase, ANCHOR_PROGRESS["day"]))


## Manual phase anchors of the contract, as UTC JD arithmetic on the
## stored events: Morning = sunrise - 10 min, Day = solar noon - 2 h,
## Evening = sunset + 15 min, Night = solar midnight - 1.5 h. Where the
## ascending cycle boundaries are available they supply the events
## (summary fields can pair the wrong rise/set on DST/polar days);
## polar substitutes use transit/midnight (the visual keyframe stays
## artistic).
func _recompute_manual_anchor() -> void:
	var previous_anchor := _manual_anchor_jd
	_manual_anchor_jd = 0.0
	_manual_window_seconds = 0.0
	if clock_events.is_empty():
		return
	var bounds := _current_boundaries()
	var midnight := float(bounds[0]) if not bounds.is_empty() else _event_jd("solar_midnight_jd_utc")
	var sunrise := float(bounds[2]) if not bounds.is_empty() else _event_jd("sunrise_jd_utc")
	var sunset := float(bounds[4]) if not bounds.is_empty() else _event_jd("sunset_jd_utc")
	var transit := float(bounds[3]) if not bounds.is_empty() else _event_jd("transit_jd_utc")
	var dusk := float(bounds[5]) if not bounds.is_empty() else _event_jd("civil_dusk_jd_utc")
	if not is_finite(midnight) and not is_finite(transit):
		return
	var minute := 1.0 / 1440.0
	var anchor := 0.0
	var end := 0.0
	match clock_phase:
		"morning":
			anchor = (sunrise if is_finite(sunrise) else midnight) - 10.0 * minute
			end = anchor + 60.0 * minute
			if is_finite(transit):
				end = minf(end, transit - 30.0 * minute)
		"day":
			anchor = transit - 120.0 * minute if is_finite(transit) else midnight + 10.0 * 60.0 * minute
			end = sunset - 30.0 * minute if is_finite(sunset) else anchor + 240.0 * minute
		"evening":
			anchor = sunset + 15.0 * minute if is_finite(sunset) else transit + 120.0 * minute
			end = anchor + 90.0 * minute
			if is_finite(dusk):
				end = minf(end, dusk)
		_:
			anchor = midnight - 90.0 * minute if is_finite(midnight) else transit + 600.0 * minute
			end = anchor + 210.0 * minute
	if end <= anchor + 10.0 * minute:
		end = anchor + 60.0 * minute
	_manual_anchor_jd = anchor
	_manual_window_seconds = maxf((end - anchor) * 86400.0, 0.0)
	# Clamp only when the anchor itself moved (new date/season):
	# an elapsed preserved beyond the window for the SAME anchor
	# (automatic -> manual in the deep Night) must survive the
	# per-sample recompute in Main's manual refresh.
	if anchor != previous_anchor:
		manual_elapsed_seconds = minf(manual_elapsed_seconds, _manual_window_seconds)
