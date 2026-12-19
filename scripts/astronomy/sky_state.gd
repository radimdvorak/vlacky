extends RefCounted
## Configuration and live state of the astronomical sky: mode, style,
## twinkle, place and time source. Time/place fields delegate to `time`
## (SkyTime); this class adds validation and command-line overrides.
## Device-preference persistence goes through the pure to_dict/from_dict
## pair below — the actual GraphicsSettings [sky] file IO is called by
## Main (and tests), keeping this astronomy layer free of any view3d
## dependency. Preferences are independent of saved worlds;
## WorldStore.VERSION is not involved. Pure RefCounted: no Node, no
## renderer, zero preloads outside scripts/astronomy/.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyTime := preload("res://scripts/astronomy/sky_time.gd")

const SKY_MODES := ["astronomical", "classic"]
const STYLE_PRESETS := ["subtle", "storybook", "vivid"]
## Moon disc size variants (II-B): A realistic apparent size, B a gentle
## storybook enlargement, C a bolder picturesque disc. Position and phase
## are identical in every variant; only apparent size/contrast change.
const MOON_STYLES := ["A", "B", "C"]
const DEFAULT_LATITUDE_DEG := 49.0
const DEFAULT_LONGITUDE_DEG := 16.0
const DEFAULT_UTC_OFFSET_MINUTES := 60

var time := SkyTime.new()
var sky_mode := "astronomical"
var style_preset := "storybook"
var twinkle_enabled := true
## Moon size variant "A"/"B"/"C" (see MOON_STYLES); "C" is the default
## (matches GraphicsSettings.sky_defaults since the 0.39.0 polish).
var moon_style := "C"
## Milky Way band and planet points (Etapa III): independent on/off
## device preferences, both on by default. `milky_way_style` is an
## explicit band variant override ("A"/"B"/"C") for comparison renders
## and CLI runs; "" means the band follows `style_preset` (see
## effective_milky_way_variant).
var milky_way_enabled := true
var planets_enabled := true
var milky_way_style := ""
## Observation-mode HUD (Etapa IV-C): the compass on by default, the
## small Czech name after a selection off by default (picture-only).
var compass := true
var names_enabled := false
## Celestial Atlas marker overlay preference ("off"|"symbols"|"names"),
## independent of constellations and parent `names_enabled`.
const MARKER_MODES := ["off", "symbols", "names"]
var celestial_markers_mode := "off"
## Spoken Czech object names (Etapa IV-D), default OFF: nothing is
## loaded or played until a parent switches it on (panel Obloha).
var voice_enabled := false
## Constellation lines/artwork (Etapa IV-A/B): device preferences, both
## OFF by default outside the observation mode (the layer and its
## catalog stay unloaded until the player -- or a CLI override --
## switches a mode on; the Sky Explorer stages its own defaults
## while active, see sky_explorer.gd). `constellation_selected` is
## runtime-only session state (the explorer stage owns the
## selection); it is deliberately not persisted in to_dict.
const CONSTELLATION_LINE_MODES := ["off", "all", "selected"]
const CONSTELLATION_ART_MODES := ["off", "selected", "all"]
const CONSTELLATION_SCOPES := ["kids", "full"]
var constellation_lines_mode := "off"
var constellation_art_mode := "off"
var constellation_style := "B"
var constellation_scope := "kids"
var constellation_selected := ""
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
## II-C: true = game hours run uniformly in civil time (real seasonal
## day length); false (default) = balanced distortion between the Sun
## events (see SkyTime). A device preference, never in a saved world.
var seasonal_day_length: bool:
	get: return time.seasonal_day_length
	set(value): time.seasonal_day_length = value
## Session-only whole-day shift of today's local date in the
## "real_date_game_time" source (the 3D Sky Date bar). Deliberately
## absent from to_dict/from_dict: the next launch starts on Today.
var date_offset_days: int:
	get: return time.date_offset_days
	set(value): time.date_offset_days = value


func is_astronomical() -> bool:
	return sky_mode == "astronomical"


## Milky Way stylization variant in effect: the explicit `milky_way_style`
## override ("A"/"B"/"C", for comparison renders and CLI runs) wins;
## otherwise the star style preset drives the band (subtle -> A faint,
## storybook -> B, vivid -> C stronger).
func effective_milky_way_variant() -> String:
	if milky_way_style in MOON_STYLES:
		return milky_way_style
	match style_preset:
		"subtle":
			return "A"
		"vivid":
			return "C"
		_:
			return "B"


func resolve_jd_utc(season := "summer", season_auto := false, season_progress := 0.0) -> float:
	return time.resolve_jd_utc(season, season_auto, season_progress)


## The unshifted authoritative JD (no Sky Date preview shift):
## for day-progress/phase derivation and clock bookkeeping.
func resolve_authoritative_jd_utc(season := "summer", season_auto := false, season_progress := 0.0) -> float:
	return time.resolve_authoritative_jd_utc(season, season_auto, season_progress)


func advance(delta: float, simulation_paused: bool) -> void:
	time.advance(delta, simulation_paused)


## Sets the custom-regime offset as an explicit entered value —
## the common setter for the panel steppers, `set_custom_datetime`
## and CLI `--sky-tz=`: the whole custom regime then formats and
## builds civil windows with it verbatim.
func set_custom_offset(offset_minutes: int) -> void:
	utc_offset_minutes = clampi(offset_minutes, -720, 840)
	time.custom_offset_explicit = true


func set_custom_datetime(year: int, month: int, day: int, hour: int, minute: int, second: float, offset_minutes: int) -> void:
	time_mode = "custom"
	custom_year = year
	custom_month = month
	custom_day = day
	custom_hour = hour
	custom_minute = minute
	custom_second = second
	set_custom_offset(offset_minutes)


## Pure preference snapshot (Main persists it through
## GraphicsSettings.save_sky). Includes the custom-mode civil datetime so
## a chosen deterministic sky moment survives restarts.
func to_dict() -> Dictionary:
	return {
		"sky_mode": sky_mode,
		"sky_time_mode": time_mode,
		"style_preset": style_preset,
		"moon_style": moon_style,
		"milky_way_enabled": milky_way_enabled,
		"planets_enabled": planets_enabled,
		"compass": compass,
		"names_enabled": names_enabled,
		"celestial_markers_mode": celestial_markers_mode,
		"voice_enabled": voice_enabled,
		"milky_way_style": milky_way_style,
		"constellation_lines_mode": constellation_lines_mode,
		"constellation_art_mode": constellation_art_mode,
		"constellation_style": constellation_style,
		"constellation_scope": constellation_scope,
		"twinkle_enabled": twinkle_enabled,
		"latitude_deg": latitude_deg,
		"longitude_deg": longitude_deg,
		"utc_offset_minutes": utc_offset_minutes,
		"custom_offset_explicit": time.custom_offset_explicit,
		"night_hour": night_hour,
		"custom_year": custom_year,
		"custom_month": custom_month,
		"custom_day": custom_day,
		"custom_hour": custom_hour,
		"custom_minute": custom_minute,
		"custom_second": custom_second,
		"seasonal_day_length": seasonal_day_length,
	}


func from_dict(values: Dictionary) -> void:
	if values.get("sky_mode", "") in SKY_MODES:
		sky_mode = values["sky_mode"]
	if values.get("sky_time_mode", "") in SkyTime.TIME_MODES:
		time_mode = values["sky_time_mode"]
	if values.get("style_preset", "") in STYLE_PRESETS:
		style_preset = values["style_preset"]
	if values.get("moon_style", "") in MOON_STYLES:
		moon_style = values["moon_style"]
	if values.get("twinkle_enabled") is bool:
		twinkle_enabled = values["twinkle_enabled"]
	if values.get("milky_way_enabled") is bool:
		milky_way_enabled = values["milky_way_enabled"]
	if values.get("planets_enabled") is bool:
		planets_enabled = values["planets_enabled"]
	if values.get("compass") is bool:
		compass = values["compass"]
	if values.get("names_enabled") is bool:
		names_enabled = values["names_enabled"]
	if values.get("celestial_markers_mode", "") in MARKER_MODES:
		celestial_markers_mode = values["celestial_markers_mode"]
	if values.get("voice_enabled") is bool:
		voice_enabled = values["voice_enabled"]
	# "" clears the override back to the style-preset mapping.
	if values.get("milky_way_style") is String:
		var milky_style_value := String(values["milky_way_style"]).to_upper()
		if milky_style_value in MOON_STYLES:
			milky_way_style = milky_style_value
		elif milky_style_value == "":
			milky_way_style = ""
	if values.get("constellation_lines_mode", "") in CONSTELLATION_LINE_MODES:
		constellation_lines_mode = values["constellation_lines_mode"]
	if values.get("constellation_art_mode", "") in CONSTELLATION_ART_MODES:
		constellation_art_mode = values["constellation_art_mode"]
	if values.get("constellation_style", "") in MOON_STYLES:
		constellation_style = values["constellation_style"]
	if values.get("constellation_scope", "") in CONSTELLATION_SCOPES:
		constellation_scope = values["constellation_scope"]
	if values.get("latitude_deg") is float or values.get("latitude_deg") is int:
		latitude_deg = clampf(float(values["latitude_deg"]), -90.0, 90.0)
	if values.get("longitude_deg") is float or values.get("longitude_deg") is int:
		longitude_deg = fposmod(float(values["longitude_deg"]) + 180.0, 360.0) - 180.0
	if values.get("utc_offset_minutes") is int:
		utc_offset_minutes = clampi(values["utc_offset_minutes"], -720, 840)
	# Explicitness comes from its own key (GraphicsSettings
	# derives it from real file presence for older saves); a
	# merely defaulted offset stays non-explicit.
	if values.get("custom_offset_explicit") is bool:
		time.custom_offset_explicit = values["custom_offset_explicit"]
	if values.get("night_hour") is float or values.get("night_hour") is int:
		night_hour = clampf(float(values["night_hour"]), 0.0, 24.0)
	if values.get("seasonal_day_length") is bool:
		seasonal_day_length = values["seasonal_day_length"]
	# Custom-mode civil datetime (validated as a real calendar moment).
	var year_value = values.get("custom_year")
	var month_value = values.get("custom_month")
	var day_value = values.get("custom_day")
	var hour_value = values.get("custom_hour")
	var minute_value = values.get("custom_minute")
	var second_value = values.get("custom_second")
	if year_value is int and month_value is int and day_value is int and hour_value is int and minute_value is int and (second_value is float or second_value is int):
		var y := year_value as int
		var mo := month_value as int
		var d := day_value as int
		var h := hour_value as int
		var mi := minute_value as int
		var s := float(second_value)
		if mo >= 1 and mo <= 12 and d >= 1 and d <= SkyTime.days_in_month(y, mo) and h >= 0 and h <= 23 and mi >= 0 and mi <= 59 and s >= 0.0 and s < 60.0:
			custom_year = y
			custom_month = mo
			custom_day = d
			custom_hour = h
			custom_minute = mi
			custom_second = s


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
## --sky-renderer=auto|shader|standard|off, --moon-style=A|B|C,
## --sky-milky-way=on|off|1|0|true|false, --sky-planets=on|off|1|0|true|false,
## --milky-way-style=A|B|C|auto, --sky-compass=on|off, --sky-names=on|off,
## --sky-voice=on|off,
## --sky-constellation-lines=off|all|selected,
## --sky-constellation-art=off|selected|all, --sky-constellation-style=A|B|C,
## --sky-constellation-scope=kids|full, --sky-constellation-select=<IAU id|none>,
## --seasonal-day-length=, --sky-seasonal-day-length=.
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
				set_custom_offset(value.to_int())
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
		elif argument.begins_with("--moon-style="):
			var value := argument.trim_prefix("--moon-style=").to_upper()
			if value in MOON_STYLES:
				moon_style = value
				applied = true
		elif argument.begins_with("--sky-milky-way="):
			var value := argument.trim_prefix("--sky-milky-way=").to_lower()
			if value in ["on", "1", "true"]:
				milky_way_enabled = true
				applied = true
			elif value in ["off", "0", "false"]:
				milky_way_enabled = false
				applied = true
		elif argument.begins_with("--sky-planets="):
			var value := argument.trim_prefix("--sky-planets=").to_lower()
			if value in ["on", "1", "true"]:
				planets_enabled = true
				applied = true
			elif value in ["off", "0", "false"]:
				planets_enabled = false
				applied = true
		elif argument.begins_with("--sky-compass="):
			var value := argument.trim_prefix("--sky-compass=").to_lower()
			if value in ["on", "1", "true"]:
				compass = true
				applied = true
			elif value in ["off", "0", "false"]:
				compass = false
				applied = true
		elif argument.begins_with("--sky-names="):
			var value := argument.trim_prefix("--sky-names=").to_lower()
			if value in ["on", "1", "true"]:
				names_enabled = true
				applied = true
			elif value in ["off", "0", "false"]:
				names_enabled = false
				applied = true
		elif argument.begins_with("--sky-voice="):
			var value := argument.trim_prefix("--sky-voice=").to_lower()
			if value in ["on", "1", "true"]:
				voice_enabled = true
				applied = true
			elif value in ["off", "0", "false"]:
				voice_enabled = false
				applied = true
		elif argument.begins_with("--milky-way-style="):
			var value := argument.trim_prefix("--milky-way-style=").to_upper()
			if value in MOON_STYLES:
				milky_way_style = value
				applied = true
			elif value == "AUTO":
				milky_way_style = ""
				applied = true
		elif argument.begins_with("--sky-constellation-lines="):
			var value := argument.trim_prefix("--sky-constellation-lines=")
			if value in CONSTELLATION_LINE_MODES:
				constellation_lines_mode = value
				applied = true
		elif argument.begins_with("--sky-constellation-art="):
			var value := argument.trim_prefix("--sky-constellation-art=")
			if value in CONSTELLATION_ART_MODES:
				constellation_art_mode = value
				applied = true
		elif argument.begins_with("--sky-constellation-style="):
			var value := argument.trim_prefix("--sky-constellation-style=").to_upper()
			if value in MOON_STYLES:
				constellation_style = value
				applied = true
		elif argument.begins_with("--sky-constellation-scope="):
			var value := argument.trim_prefix("--sky-constellation-scope=")
			if value in CONSTELLATION_SCOPES:
				constellation_scope = value
				applied = true
		elif argument.begins_with("--sky-constellation-select="):
			var value := argument.trim_prefix("--sky-constellation-select=").strip_edges()
			if value.to_lower() in ["none", "off", ""]:
				constellation_selected = ""
				applied = true
			elif value.length() <= 8:
				constellation_selected = value
				applied = true
		elif argument.begins_with("--sky-renderer="):
			var value := argument.trim_prefix("--sky-renderer=")
			if value in ["auto", "shader", "standard", "off"]:
				sky_renderer_request = value
				applied = true
		elif argument.begins_with("--seasonal-day-length=") or argument.begins_with("--sky-seasonal-day-length="):
			var value := argument.split("=", true, 1)[1].to_lower()
			if value in ["1", "true", "yes"]:
				seasonal_day_length = true
				applied = true
			elif value in ["0", "false", "no"]:
				seasonal_day_length = false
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
