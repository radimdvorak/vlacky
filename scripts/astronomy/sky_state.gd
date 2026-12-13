extends RefCounted
## Configuration and live state of the astronomical sky: mode, style,
## twinkle, place and time source. Time/place fields delegate to `time`
## (SkyTime); this class adds validation, command-line overrides and
## device-preference persistence through GraphicsSettings section [sky]
## (atomic write, independent of saved worlds; WorldStore.VERSION is not
## involved). Pure RefCounted: no Node, no renderer.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyTime := preload("res://scripts/astronomy/sky_time.gd")
const GraphicsSettings := preload("res://scripts/view3d/graphics_settings.gd")

const SKY_MODES := ["astronomical", "classic"]
const STYLE_PRESETS := ["subtle", "storybook", "vivid"]
const DEFAULT_LATITUDE_DEG := 49.0
const DEFAULT_LONGITUDE_DEG := 16.0
const DEFAULT_UTC_OFFSET_MINUTES := 60

var time := SkyTime.new()
var sky_mode := "astronomical"
var style_preset := "storybook"
var twinkle_enabled := true
## Renderer request for the star sphere ("auto" default): forced by
## --sky-renderer= for tests and fallback verification; RenderOptions and
## the device capability decide the outcome of "auto".
var sky_renderer_request := "auto"
## Live 0 (day/classic) .. 1 (full night) blend, owned by the renderer.
var night_factor := 0.0

var time_mode: String:
	get: return time.time_mode
	set(value): time.time_mode = value
var latitude_deg: float:
	get: return time.latitude_deg
	set(value): time.latitude_deg = value
var longitude_deg: float:
	get: return time.longitude_deg
	set(value): time.longitude_deg = value
var utc_offset_minutes: int:
	get: return time.utc_offset_minutes
	set(value): time.utc_offset_minutes = value
var night_hour: float:
	get: return time.night_hour
	set(value): time.night_hour = value
var time_scale: float:
	get: return time.time_scale
	set(value): time.time_scale = value
var time_paused: bool:
	get: return time.time_paused
	set(value): time.time_paused = value
var custom_year: int:
	get: return time.custom_year
	set(value): time.custom_year = value
var custom_month: int:
	get: return time.custom_month
	set(value): time.custom_month = value
var custom_day: int:
	get: return time.custom_day
	set(value): time.custom_day = value
var custom_hour: int:
	get: return time.custom_hour
	set(value): time.custom_hour = value
var custom_minute: int:
	get: return time.custom_minute
	set(value): time.custom_minute = value
var custom_second: float:
	get: return time.custom_second
	set(value): time.custom_second = value


func is_astronomical() -> bool:
	return sky_mode == "astronomical"


func resolve_jd_utc(season := "summer", season_auto := false, season_progress := 0.0) -> float:
	return time.resolve_jd_utc(season, season_auto, season_progress)


func advance(delta: float, simulation_paused: bool) -> void:
	time.advance(delta, simulation_paused)


func set_custom_datetime(year: int, month: int, day: int, hour: int, minute: int, second: float, offset_minutes: int) -> void:
	time_mode = "custom"
	custom_year = year
	custom_month = month
	custom_day = day
	custom_hour = hour
	custom_minute = minute
	custom_second = second
	utc_offset_minutes = offset_minutes


func to_preferences() -> Dictionary:
	return {
		"sky_mode": sky_mode,
		"sky_time_mode": time_mode,
		"style_preset": style_preset,
		"twinkle_enabled": twinkle_enabled,
		"latitude_deg": latitude_deg,
		"longitude_deg": longitude_deg,
		"utc_offset_minutes": utc_offset_minutes,
		"night_hour": night_hour,
	}


func apply_preferences(values: Dictionary) -> void:
	if values.get("sky_mode", "") in SKY_MODES:
		sky_mode = values["sky_mode"]
	if values.get("sky_time_mode", "") in SkyTime.TIME_MODES:
		time_mode = values["sky_time_mode"]
	if values.get("style_preset", "") in STYLE_PRESETS:
		style_preset = values["style_preset"]
	if values.get("twinkle_enabled") is bool:
		twinkle_enabled = values["twinkle_enabled"]
	if values.get("latitude_deg") is float or values.get("latitude_deg") is int:
		latitude_deg = clampf(float(values["latitude_deg"]), -90.0, 90.0)
	if values.get("longitude_deg") is float or values.get("longitude_deg") is int:
		longitude_deg = fposmod(float(values["longitude_deg"]) + 180.0, 360.0) - 180.0
	if values.get("utc_offset_minutes") is int:
		utc_offset_minutes = clampi(values["utc_offset_minutes"], -720, 840)
	if values.get("night_hour") is float or values.get("night_hour") is int:
		night_hour = clampf(float(values["night_hour"]), 0.0, 24.0)


func save_preferences(path: String) -> Error:
	return GraphicsSettings.save_sky(path, to_preferences())


func load_preferences(path: String) -> void:
	apply_preferences(GraphicsSettings.load_sky(path))


## Parses one `--sky-datetime=YYYY-MM-DDTHH:MM:SS` value into civil fields,
## or an empty dictionary when the shape or ranges are invalid.
static func parse_sky_datetime(text: String) -> Dictionary:
	if text.length() != 19:
		return {}
	if text[4] != "-" or text[7] != "-" or text[10] != "T" or text[13] != ":" or text[16] != ":":
		return {}
	var year := text.substr(0, 4)
	var month := text.substr(5, 2)
	var day := text.substr(8, 2)
	var hour := text.substr(11, 2)
	var minute := text.substr(14, 2)
	var second := text.substr(17, 2)
	for part in [year, month, day, hour, minute, second]:
		if not part.is_valid_int():
			return {}
	var fields := {
		"year": year.to_int(), "month": month.to_int(), "day": day.to_int(),
		"hour": hour.to_int(), "minute": minute.to_int(), "second": float(second.to_int()),
	}
	if fields["month"] < 1 or fields["month"] > 12:
		return {}
	if fields["day"] < 1 or fields["day"] > SkyTime.days_in_month(fields["year"], fields["month"]):
		return {}
	if fields["hour"] > 23 or fields["minute"] > 59 or fields["second"] > 59.0:
		return {}
	return fields


## Applies `--sky-*=` command-line overrides. Unknown or invalid values are
## ignored (never fatal). Returns true when at least one override applied.
## Supported: --sky-mode=, --sky-time-mode=, --sky-datetime=, --sky-tz=,
## --sky-lat=, --sky-lon=, --sky-style=, --sky-twinkle=, --sky-time-scale=,
## --sky-renderer=auto|shader|standard|off.
func apply_cli_arguments(arguments: PackedStringArray) -> bool:
	var applied := false
	for argument in arguments:
		if argument.begins_with("--sky-mode="):
			var value := argument.trim_prefix("--sky-mode=")
			if value in SKY_MODES:
				sky_mode = value
				applied = true
		elif argument.begins_with("--sky-time-mode="):
			var value := argument.trim_prefix("--sky-time-mode=")
			if value in SkyTime.TIME_MODES:
				time_mode = value
				applied = true
		elif argument.begins_with("--sky-datetime="):
			var fields := parse_sky_datetime(argument.trim_prefix("--sky-datetime="))
			if not fields.is_empty():
				set_custom_datetime(fields["year"], fields["month"], fields["day"], fields["hour"], fields["minute"], fields["second"], utc_offset_minutes)
				applied = true
		elif argument.begins_with("--sky-tz="):
			var value := argument.trim_prefix("--sky-tz=")
			if value.is_valid_int():
				utc_offset_minutes = clampi(value.to_int(), -720, 840)
				applied = true
		elif argument.begins_with("--sky-lat="):
			var value := argument.trim_prefix("--sky-lat=")
			if value.is_valid_float():
				latitude_deg = clampf(value.to_float(), -90.0, 90.0)
				applied = true
		elif argument.begins_with("--sky-lon="):
			var value := argument.trim_prefix("--sky-lon=")
			if value.is_valid_float():
				longitude_deg = fposmod(value.to_float() + 180.0, 360.0) - 180.0
				applied = true
		elif argument.begins_with("--sky-style="):
			var value := argument.trim_prefix("--sky-style=")
			if value in STYLE_PRESETS:
				style_preset = value
				applied = true
		elif argument.begins_with("--sky-twinkle="):
			var value := argument.trim_prefix("--sky-twinkle=").to_lower()
			if value in ["1", "true", "yes"]:
				twinkle_enabled = true
				applied = true
			elif value in ["0", "false", "no"]:
				twinkle_enabled = false
				applied = true
		elif argument.begins_with("--sky-renderer="):
			var value := argument.trim_prefix("--sky-renderer=")
			if value in ["auto", "shader", "standard", "off"]:
				sky_renderer_request = value
				applied = true
		elif argument.begins_with("--sky-time-scale="):
			var value := argument.trim_prefix("--sky-time-scale=")
			if value.is_valid_float():
				var scale := value.to_float()
				if is_finite(scale) and scale >= 0.0:
					time_scale = scale
					applied = true
	return applied


## One-line human status for the experiment panel: local civil date/time,
## zone offset and the virtual place (default 49 deg N, 16 deg E).
func status_text(season := "summer", season_auto := false, season_progress := 0.0) -> String:
	var offset := time.effective_offset_minutes(season, season_auto, season_progress)
	var jd := resolve_jd_utc(season, season_auto, season_progress)
	var fields := SkyMath.calendar_from_julian_date(jd + float(offset) / 1440.0)
	var lat_text := "%.1f°S" % absf(latitude_deg) if latitude_deg < 0.0 else "%.1f°N" % latitude_deg
	var lon_text := "%.1f°W" % absf(longitude_deg) if longitude_deg < 0.0 else "%.1f°E" % longitude_deg
	var zone_sign := "+" if offset >= 0 else "-"
	return "%d. %d. %d %02d:%02d UTC%s%d · %s %s" % [
		int(fields["day"]), int(fields["month"]), int(fields["year"]),
		int(fields["hour"]), int(fields["minute"]), zone_sign, absi(offset) / 60,
		lat_text, lon_text]

