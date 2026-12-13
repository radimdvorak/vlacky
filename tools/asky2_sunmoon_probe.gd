extends SceneTree
## Offline probe over the pure SunMoon model (scripts/astronomy/sun_moon.gd):
## verifies the capture instants of tools/asky2_final_capture.gd (Moon phase
## geometry vs altitude at 49 N, 16 E) and prints solstice/equinox day
## lengths for the final visual set. Headless, no renderer:
##   godot --headless --path <project> --script res://tools/asky2_sunmoon_probe.gd

const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")

const LAT := 49.0
const LON := 16.0


func _initialize() -> void:
	run.call_deferred()


func _civil(jd_utc: float, offset_minutes: int) -> String:
	var f := SkyMath.calendar_from_julian_date(jd_utc + float(offset_minutes) / 1440.0)
	return "%04d-%02d-%02d %02d:%02d" % [int(f["year"]), int(f["month"]), int(f["day"]), int(f["hour"]), int(f["minute"])]


func _state(label: String, jd: float) -> void:
	var sun = SunMoon.sun_state(jd, LAT, LON)
	var moon = SunMoon.moon_state(jd, LAT, LON)
	print("STATE %-28s jd=%.5f sun_alt=%6.1f sun_az=%6.1f moon_alt=%6.1f moon_az=%6.1f k=%.3f phase=%.3f waxing=%s elong=%.1f" % [
		label, jd, float(sun["alt_deg"]), float(sun["az_deg"]),
		float(moon["alt_deg"]), float(moon["az_deg"]), float(moon["k"]),
		float(moon["phase"]), str(moon["waxing"]), float(moon["elongation_deg"])])


func _jd(year: int, month: int, day: int, hour: int, minute: int, offset: int) -> float:
	return SkyMath.julian_date(year, month, day, hour, minute, 0, offset)


func run() -> void:
	# Existing II-B instants (tools/astronomical_sky_capture.gd _body_shots).
	_state("new_day_feb17_1015", _jd(2026, 2, 17, 10, 15, 60))
	_state("wax_crescent_jan21_1800", _jd(2026, 1, 21, 18, 0, 60))
	_state("first_quarter_mar25_1830", _jd(2026, 3, 25, 18, 30, 60))
	_state("full_feb01_1915", _jd(2026, 2, 1, 19, 15, 60))
	_state("last_quarter_mar11_0600", _jd(2026, 3, 11, 6, 0, 60))
	_state("wane_crescent_may14_0445", _jd(2026, 5, 14, 4, 45, 120))
	_state("full_feb01_2200", _jd(2026, 2, 1, 22, 0, 60))
	# Search 2026 for new moons still up at/just after local sunset: scan
	# the year in 2 h steps for elongation minima, then read the Moon
	# altitude at sunset+0/15/30 min of that civil day.
	var min_jd := _jd(2026, 1, 1, 0, 0, 60)
	var max_jd := _jd(2027, 1, 1, 0, 0, 60)
	var prev_elong := -1.0
	var t := min_jd
	var minima: Array[float] = []
	while t < max_jd:
		var elong: float = float(SunMoon.moon_state(t, LAT, LON)["elongation_deg"])
		if prev_elong > 0.0 and elong > prev_elong and prev_elong < 3.0:
			minima.append(t - 7200.0 / 86400.0)
		prev_elong = elong
		t += 7200.0 / 86400.0
	print("NEW-MOON MINIMA 2026: %d" % minima.size())
	for jd in minima:
		var fields := SkyMath.calendar_from_julian_date(jd + 60.0 / 1440.0)
		var events = SunMoon.sun_events(int(fields["year"]), int(fields["month"]), int(fields["day"]), LAT, LON, 60, true)
		var sunset = float(events.get("sunset_jd_utc", -1.0))
		if sunset < 0.0:
			continue
		for add_min in [0.0, 15.0, 30.0]:
			var at: float = sunset + float(add_min) / 1440.0
			var moon = SunMoon.moon_state(at, LAT, LON)
			var off := 120 if int(fields["month"]) >= 4 and int(fields["month"]) <= 10 else 60
			print("NEW try at sunset+%.0f civil=%s moon_alt=%.1f k=%.3f phase=%.3f" % [add_min, _civil(at, off), float(moon["alt_deg"]), float(moon["k"]), float(moon["phase"])])
	# Solstice/equinox day lengths and Sun geometry for the season group.
	for spec in [[2026, 6, 21, 120], [2026, 12, 21, 60], [2026, 3, 20, 60], [2026, 9, 22, 120]]:
		var events = SunMoon.sun_events(spec[0], spec[1], spec[2], LAT, LON, spec[3], true)
		print("EVENTS %04d-%02d-%02d keys=%s" % [spec[0], spec[1], spec[2], str(events.keys())])
		print("EVENTS %04d-%02d-%02d day_length_hours=%.3f sunrise=%s noon=%s sunset=%s" % [
			spec[0], spec[1], spec[2], float(events.get("day_length_hours", -1.0)),
			_civil(float(events.get("sunrise_jd_utc", 0.0)), spec[3]),
			_civil(float(events.get("solar_noon_jd_utc", 0.0)), spec[3]) if events.has("solar_noon_jd_utc") else "?",
			_civil(float(events.get("sunset_jd_utc", 0.0)), spec[3])])
		var noon_jd = events.get("transit_jd_utc", events.get("solar_noon_jd_utc", -1.0))
		if float(noon_jd) > 0.0:
			var noon = SunMoon.sun_state(float(noon_jd), LAT, LON)
			print("EVENTS %04d-%02d-%02d noon_alt=%.2f noon_az=%.1f" % [spec[0], spec[1], spec[2], float(noon["alt_deg"]), float(noon["az_deg"])])
		var sunset_jd = float(events.get("sunset_jd_utc", -1.0))
		if sunset_jd > 0.0:
			var at_sunset = SunMoon.sun_state(sunset_jd, LAT, LON)
			print("EVENTS %04d-%02d-%02d sunset_az=%.1f" % [spec[0], spec[1], spec[2], float(at_sunset["az_deg"])])
		if spec[2] == 21 and (spec[1] == 6 or spec[1] == 12):
			var season_name := "summer" if spec[1] == 6 else "winter"
			for hour in 24:
				var at_hour = SunMoon.sun_state(_jd(spec[0], spec[1], spec[2], hour, 0, spec[3]), LAT, LON)
				print("ARC %s %02d salt=%.2f saz=%.1f" % [season_name, hour, float(at_hour["alt_deg"]), float(at_hour["az_deg"])])
	quit()
