extends RefCounted
## Shared visibility model checks (Etapa III-D): twilight emergence order
## (Venus in civil twilight, Jupiter next, Mars/Saturn deeper), Moon wash
## (Moon below the horizon has strictly no effect; a full Moon thins but
## never erases the sky), weather attenuation, manual vs automatic modes,
## horizon extinction, solar glare and lunar proximity in
## object_visibility, and continuity (no jumps) of every output.

const SkyVisibility := preload("res://scripts/astronomy/sky_visibility.gd")


static func run(check: Callable) -> void:
	_manual_mode_checks(check)
	_automatic_stage_checks(check)
	_automatic_emergence_checks(check)
	_moon_checks(check)
	_weather_checks(check)
	_continuity_checks(check)
	_object_visibility_checks(check)
	_style_and_fallback_checks(check)


static func _ev(sun_alt: float, moon_alt: float, illum: float, weather: String, phase: String, automatic: bool, style := "storybook") -> Dictionary:
	return SkyVisibility.evaluate(sun_alt, moon_alt, illum, weather, phase, automatic, style)


## Object visibility deep in the sky (alt 30 deg, far from Sun and Moon)
## through an automatic clear-sky environment at the given Sun altitude.
static func _chain(sun_alt: float, vmag: float, is_planet: bool) -> float:
	var env: Dictionary = _ev(sun_alt, -10.0, 0.0, "clear", "day", true)
	var key := "planet_visibility" if is_planet else "star_visibility"
	return SkyVisibility.object_visibility(vmag, 30.0, 40.0, 90.0, float(env[key]), is_planet, -10.0, 0.0)


static func _manual_mode_checks(check: Callable) -> void:
	var day: Dictionary = _ev(-20.0, 40.0, 1.0, "clear", "day", false)
	check.call(float(day["star_visibility"]) == 0.0 and float(day["planet_visibility"]) == 0.0
		and float(day["milky_way_visibility"]) == 0.0,
		"Manual day hides everything even under a dark Sun altitude")
	var night: Dictionary = _ev(10.0, -10.0, 0.0, "clear", "night", false)
	check.call(float(night["star_visibility"]) > 0.9, "Manual night clear new-moon stars fully visible (%.2f)" % float(night["star_visibility"]))
	check.call(float(night["star_mag_limit"]) > 6.0, "Manual night star limit deep (%.1f)" % float(night["star_mag_limit"]))
	check.call(float(night["planet_visibility"]) > 0.9, "Manual night planets fully visible (%.2f)" % float(night["planet_visibility"]))
	check.call(float(night["milky_way_visibility"]) > 0.9, "Manual night Milky Way fully visible (%.2f)" % float(night["milky_way_visibility"]))
	check.call(float(night["moon_wash"]) == 0.0, "Moon below horizon gives exactly zero wash")
	var evening: Dictionary = _ev(10.0, -10.0, 0.0, "clear", "evening", false)
	var morning: Dictionary = _ev(10.0, -10.0, 0.0, "clear", "morning", false)
	check.call(float(evening["milky_way_visibility"]) < 0.05, "Manual evening has no Milky Way (%.3f)" % float(evening["milky_way_visibility"]))
	check.call(float(evening["star_mag_limit"]) > 0.5 and float(evening["star_mag_limit"]) < 2.5,
		"Manual evening star limit fits bright stars only (%.1f)" % float(evening["star_mag_limit"]))
	# Etapa I/II visual contract (the star sphere's shipped look): the
	# manual evening is ~0.28 star visibility at a ~2.0 mag limit.
	check.call(absf(float(evening["star_visibility"]) - 0.28) < 0.04 and absf(float(evening["star_mag_limit"]) - 2.0) < 0.3,
		"Manual evening reproduces the Etapa I/II contract (vis %.2f, limit %.2f)" % [float(evening["star_visibility"]), float(evening["star_mag_limit"])])
	check.call(absf(float(evening["star_mag_limit"]) - float(morning["star_mag_limit"])) < 1e-9,
		"Manual morning twilight mirrors evening")
	var venus := SkyVisibility.object_visibility(-4.2, 25.0, 45.0, 90.0, float(evening["planet_visibility"]), true, -10.0, 0.0)
	check.call(venus > 0.15, "Venus visible in manual evening (%.2f)" % venus)
	var jupiter := SkyVisibility.object_visibility(-2.0, 25.0, 45.0, 90.0, float(evening["planet_visibility"]), true, -10.0, 0.0)
	check.call(jupiter > 0.15, "Jupiter visible in manual evening (%.2f)" % jupiter)
	var bright_star := SkyVisibility.object_visibility(0.5, 25.0, 45.0, 90.0, float(evening["star_visibility"]), false, -10.0, 0.0)
	check.call(bright_star > 0.02, "Bright stars visible in manual evening (%.2f)" % bright_star)
	var faint_star := SkyVisibility.object_visibility(5.5, 25.0, 45.0, 90.0, float(evening["star_visibility"]), false, -10.0, 0.0)
	check.call(faint_star < bright_star * 0.5, "Faint stars stay hidden in manual evening (%.3f vs %.3f)" % [faint_star, bright_star])


## Etapa III automatic twilight stages (review 2): the automatic curve
## deliberately follows the astronomical stages past the Etapa II
## linear points — Venus at sunset (0 deg), first bright stars through
## civil twilight (-6 deg), clear constellations by the end of nautical
## twilight (-12 deg: limit ~5.5 mag, star visibility ~0.82) and full
## night plus the Milky Way at astronomical nightfall (-18 deg). The
## manual phases keep the Etapa I/II contract in _manual_mode_checks.
static func _automatic_stage_checks(check: Callable) -> void:
	var at0: Dictionary = _ev(0.0, -10.0, 0.0, "clear", "day", true)
	check.call(float(at0["star_visibility"]) == 0.0 and float(at0["star_mag_limit"]) < -1.0,
		"Automatic sunset (0 deg): no stars yet (vis %.2f, limit %.1f)" % [float(at0["star_visibility"]), float(at0["star_mag_limit"])])
	check.call(float(at0["planet_visibility"]) > 0.10 and float(at0["milky_way_visibility"]) == 0.0,
		"Automatic sunset (0 deg): Venus emerging, no Milky Way (planet %.2f)" % float(at0["planet_visibility"]))
	var venus0 := _chain(0.0, -4.2, true)
	check.call(venus0 > 0.10, "Venus already visible at sunset (%.2f)" % venus0)
	var at6: Dictionary = _ev(-6.0, -10.0, 0.0, "clear", "day", true)
	check.call(float(at6["star_mag_limit"]) > 2.6 and float(at6["star_mag_limit"]) < 3.0
		and float(at6["star_visibility"]) > 0.34 and float(at6["star_visibility"]) < 0.44,
		"Automatic civil twilight end (-6 deg): first bright stars (limit %.2f, vis %.2f)" % [float(at6["star_mag_limit"]), float(at6["star_visibility"])])
	check.call(float(at6["milky_way_visibility"]) == 0.0, "No Milky Way yet at -6 deg")
	var bright6 := _chain(-6.0, 1.0, false)
	check.call(bright6 > 0.20, "Mag-1 stars read through civil twilight (%.2f)" % bright6)
	var at12: Dictionary = _ev(-12.0, -10.0, 0.0, "clear", "day", true)
	check.call(float(at12["star_mag_limit"]) > 5.2 and float(at12["star_mag_limit"]) < 5.8
		and float(at12["star_visibility"]) > 0.76 and float(at12["star_visibility"]) < 0.88,
		"Automatic nautical twilight end (-12 deg): constellations clear (limit %.2f, vis %.2f)" % [float(at12["star_mag_limit"]), float(at12["star_visibility"])])
	check.call(float(at12["milky_way_visibility"]) > 0.05 and float(at12["milky_way_visibility"]) < 0.25,
		"Milky Way just starting at -12 deg (%.2f)" % float(at12["milky_way_visibility"]))
	var at18: Dictionary = _ev(-18.0, -10.0, 0.0, "clear", "day", true)
	check.call(float(at18["star_visibility"]) > 0.95 and float(at18["star_mag_limit"]) > 6.3
		and float(at18["milky_way_visibility"]) > 0.90,
		"Automatic astronomical nightfall (-18 deg): full night and Milky Way (vis %.2f, limit %.1f, MW %.2f)" % [float(at18["star_visibility"]), float(at18["star_mag_limit"]), float(at18["milky_way_visibility"])])
	check.call(float(at0["star_visibility"]) < float(at6["star_visibility"])
		and float(at6["star_visibility"]) < float(at12["star_visibility"])
		and float(at12["star_visibility"]) < float(at18["star_visibility"]),
		"Automatic stages deepen monotonically 0 -> -6 -> -12 -> -18 deg")


static func _automatic_emergence_checks(check: Callable) -> void:
	var day: Dictionary = _ev(10.0, -10.0, 0.0, "clear", "day", true)
	check.call(float(day["star_visibility"]) == 0.0 and float(day["planet_visibility"]) == 0.0
		and float(day["milky_way_visibility"]) == 0.0, "Automatic day hides everything")
	var venus_early := _chain(-2.0, -4.2, true)
	check.call(venus_early > 0.15, "Venus emerges already at Sun -2 deg (%.2f)" % venus_early)
	var jupiter_early := _chain(-2.0, -2.0, true)
	check.call(venus_early > jupiter_early, "Venus beats Jupiter in early civil twilight (%.2f vs %.2f)" % [venus_early, jupiter_early])
	var jupiter_civil := _chain(-6.0, -2.0, true)
	check.call(jupiter_civil > jupiter_early + 0.08, "Jupiter strengthens through civil twilight (%.2f at -6 vs %.2f at -2)" % [jupiter_civil, jupiter_early])
	var mars_civil := _chain(-6.0, 1.5, true)
	var mars_nautical := _chain(-12.0, 1.5, true)
	check.call(mars_nautical > mars_civil + 0.03, "Mars emerges deeper, toward nautical twilight (%.2f at -12 vs %.2f at -6)" % [mars_nautical, mars_civil])
	var star_civil := _chain(-6.0, 1.0, false)
	var star_dark := _chain(-18.0, 1.0, false)
	check.call(star_dark > star_civil + 0.2, "Mag-1 stars need a darker sky than planets (%.2f at -18 vs %.2f at -6)" % [star_dark, star_civil])
	var astro: Dictionary = _ev(-20.0, -10.0, 0.0, "clear", "day", true)
	check.call(float(astro["star_mag_limit"]) > 6.0 and float(astro["milky_way_visibility"]) > 0.9,
		"Automatic astronomical night is fully dark (limit %.1f, Milky Way %.2f)" % [float(astro["star_mag_limit"]), float(astro["milky_way_visibility"])])


static func _moon_checks(check: Callable) -> void:
	var down_full: Dictionary = _ev(-20.0, -10.0, 1.0, "clear", "day", true)
	var down_none: Dictionary = _ev(-20.0, -90.0, 0.0, "clear", "day", true)
	check.call(float(down_full["moon_wash"]) == 0.0, "Moon below horizon: wash is exactly 0")
	check.call(float(down_full["star_mag_limit"]) == float(down_none["star_mag_limit"])
		and float(down_full["planet_mag_limit"]) == float(down_none["planet_mag_limit"])
		and float(down_full["milky_way_visibility"]) == float(down_none["milky_way_visibility"]),
		"Moon below horizon has no effect at all (full vs absent identical)")
	var new_moon: Dictionary = _ev(-20.0, 40.0, 0.02, "clear", "day", true)
	var full_moon: Dictionary = _ev(-20.0, 40.0, 1.0, "clear", "day", true)
	check.call(float(full_moon["moon_wash"]) > 0.9, "Full Moon high up washes fully (%.2f)" % float(full_moon["moon_wash"]))
	check.call(float(full_moon["milky_way_visibility"]) >= 0.25 and float(full_moon["milky_way_visibility"]) <= 0.38,
		"Full Moon thins the Milky Way to 0.25-0.38x (%.2f)" % float(full_moon["milky_way_visibility"]))
	check.call(float(full_moon["milky_way_visibility"]) < float(new_moon["milky_way_visibility"]),
		"Full Moon dims the Milky Way against a new Moon (%.2f vs %.2f)" % [float(full_moon["milky_way_visibility"]), float(new_moon["milky_way_visibility"])])
	check.call(float(full_moon["star_visibility"]) > 0.35, "Full Moon never erases all stars (%.2f)" % float(full_moon["star_visibility"]))
	check.call(float(full_moon["star_visibility"]) < float(down_none["star_visibility"]),
		"Full Moon dims stars against a Moon-down night (%.2f vs %.2f)" % [float(full_moon["star_visibility"]), float(down_none["star_visibility"])])
	check.call(float(full_moon["star_mag_limit"]) < float(down_none["star_mag_limit"]) - 1.0,
		"Full Moon lifts the star limit by over a magnitude (%.1f vs %.1f)" % [float(full_moon["star_mag_limit"]), float(down_none["star_mag_limit"])])


static func _weather_checks(check: Callable) -> void:
	var clear: Dictionary = _ev(10.0, -10.0, 0.0, "clear", "night", false)
	var fog: Dictionary = _ev(10.0, -10.0, 0.0, "fog", "night", false)
	var rain: Dictionary = _ev(10.0, -10.0, 0.0, "rain", "night", false)
	var snow: Dictionary = _ev(10.0, -10.0, 0.0, "snow", "night", false)
	check.call(float(fog["milky_way_visibility"]) == 0.0, "Fog erases the Milky Way completely")
	check.call(float(fog["star_visibility"]) < 0.02, "Fog erases nearly all stars (%.3f)" % float(fog["star_visibility"]))
	check.call(float(rain["milky_way_visibility"]) <= 0.05 and float(rain["milky_way_visibility"]) > 0.0,
		"Rain leaves at most 0.05 Milky Way (%.3f)" % float(rain["milky_way_visibility"]))
	check.call(float(snow["milky_way_visibility"]) <= 0.15, "Snow leaves at most 0.15 Milky Way (%.3f)" % float(snow["milky_way_visibility"]))
	check.call(float(clear["milky_way_visibility"]) > float(snow["milky_way_visibility"]) + 0.3, "Clear sky beats snow ordering")
	check.call(float(rain["star_visibility"]) < float(clear["star_visibility"]) * 0.5, "Rain dims stars hard (%.2f vs %.2f)" % [float(rain["star_visibility"]), float(clear["star_visibility"])])
	check.call(float(fog["weather_attenuation"]) < float(rain["weather_attenuation"])
		and float(rain["weather_attenuation"]) < 1.0 and float(clear["weather_attenuation"]) == 1.0,
		"Weather attenuation ordering fog < rain < clear")
	check.call(float(fog["milky_way_weather_attenuation"]) == 0.0
		and float(rain["milky_way_weather_attenuation"]) <= 0.05
		and float(snow["milky_way_weather_attenuation"]) <= 0.15,
		"Milky Way weather attenuation matches the contract")


static func _continuity_checks(check: Callable) -> void:
	var prev: Dictionary = _ev(2.0, -10.0, 0.0, "clear", "day", true)
	var max_star_step := 0.0
	var max_planet_step := 0.0
	var max_milky_step := 0.0
	var max_limit_step := 0.0
	var sun_alt := 1.75
	while sun_alt >= -20.0:
		var cur: Dictionary = _ev(sun_alt, -10.0, 0.0, "clear", "day", true)
		max_star_step = maxf(max_star_step, absf(float(cur["star_visibility"]) - float(prev["star_visibility"])))
		max_planet_step = maxf(max_planet_step, absf(float(cur["planet_visibility"]) - float(prev["planet_visibility"])))
		max_milky_step = maxf(max_milky_step, absf(float(cur["milky_way_visibility"]) - float(prev["milky_way_visibility"])))
		max_limit_step = maxf(max_limit_step, absf(float(cur["star_mag_limit"]) - float(prev["star_mag_limit"])))
		prev = cur
		sun_alt -= 0.25
	check.call(max_star_step < 0.08, "Star visibility has no jumps over the night (max step %.3f per 0.25 deg)" % max_star_step)
	check.call(max_planet_step < 0.08, "Planet visibility has no jumps over the night (max step %.3f)" % max_planet_step)
	check.call(max_milky_step < 0.08, "Milky Way visibility has no jumps (max step %.3f)" % max_milky_step)
	check.call(max_limit_step < 0.45, "Star limit deepens smoothly (max step %.2f mag)" % max_limit_step)
	# Moonrise sweep at full illumination: wash grows without jumps and
	# reaches 0 exactly at the horizon from below.
	var prev_wash := 0.0
	var max_wash_step := 0.0
	var monotonic := true
	var alt := -5.0
	while alt <= 40.0:
		var env: Dictionary = _ev(-20.0, alt, 1.0, "clear", "day", true)
		var wash := float(env["moon_wash"])
		monotonic = monotonic and wash >= prev_wash - 1e-12
		max_wash_step = maxf(max_wash_step, absf(wash - prev_wash))
		prev_wash = wash
		alt += 1.0
	check.call(monotonic, "Moon wash grows monotonically through moonrise")
	check.call(max_wash_step < 0.1, "Moon wash has no jumps (max step %.3f per degree)" % max_wash_step)


static func _object_visibility_checks(check: Callable) -> void:
	check.call(SkyVisibility.object_visibility(-4.0, -1.0, 40.0, 90.0, 1.0, true) == 0.0, "Object below the horizon is invisible")
	check.call(SkyVisibility.object_visibility(-4.0, 0.0, 40.0, 90.0, 1.0, true) == 0.0, "Object on the horizon is invisible")
	check.call(SkyVisibility.object_visibility(-4.0, 30.0, 40.0, 90.0, 0.0, true) == 0.0, "Zero environment hides every object")
	var low := SkyVisibility.object_visibility(-2.0, 2.0, 40.0, 90.0, 1.0, true)
	var mid := SkyVisibility.object_visibility(-2.0, 5.0, 40.0, 90.0, 1.0, true)
	var high := SkyVisibility.object_visibility(-2.0, 40.0, 90.0, 90.0, 1.0, true)
	check.call(low < mid and mid < high, "Horizon extinction fades low objects (%0.2f < %.2f < %.2f)" % [low, mid, high])
	check.call(low > 0.0, "A bright planet just above the horizon still glimmers (%.3f)" % low)
	var glared := SkyVisibility.object_visibility(-4.0, 40.0, 0.4, 90.0, 1.0, true)
	var near_sun := SkyVisibility.object_visibility(-4.0, 40.0, 3.0, 90.0, 1.0, true)
	var far_sun := SkyVisibility.object_visibility(-4.0, 40.0, 20.0, 90.0, 1.0, true)
	check.call(glared < 0.05, "Behind the solar disc is invisible (%.3f)" % glared)
	check.call(near_sun < far_sun, "Solar glare suppresses small elongations (%.2f vs %.2f)" % [near_sun, far_sun])
	check.call(far_sun > 0.9, "Far from the Sun a bright planet is fully visible (%.2f)" % far_sun)
	var near_moon := SkyVisibility.object_visibility(0.0, 40.0, 90.0, 3.0, 1.0, false, 40.0, 1.0)
	var far_moon := SkyVisibility.object_visibility(0.0, 40.0, 90.0, 60.0, 1.0, false, 40.0, 1.0)
	check.call(near_moon < far_moon * 0.8, "A bright Moon dims its neighbourhood (%.2f vs %.2f)" % [near_moon, far_moon])
	var moon_down_near := SkyVisibility.object_visibility(0.0, 40.0, 90.0, 3.0, 1.0, false, -5.0, 1.0)
	var moon_absent := SkyVisibility.object_visibility(0.0, 40.0, 90.0, 3.0, 1.0, false, -90.0, 0.0)
	check.call(moon_down_near == moon_absent, "Moon below the horizon exerts no proximity dimming")
	var v_venus := SkyVisibility.object_visibility(-4.2, 30.0, 40.0, 90.0, 1.0, true)
	var v_jupiter := SkyVisibility.object_visibility(-2.0, 30.0, 40.0, 90.0, 1.0, true)
	var v_mars := SkyVisibility.object_visibility(1.5, 30.0, 40.0, 90.0, 1.0, true)
	check.call(v_venus > v_jupiter and v_jupiter > v_mars, "Brightness order Venus > Jupiter > Mars (%.2f > %.2f > %.2f)" % [v_venus, v_jupiter, v_mars])
	# Smoothness in altitude and separation (no jumps at the horizon or
	# at the glare boundary).
	var prev_alt := 0.0
	var max_alt_step := 0.0
	var alt := 0.0
	while alt <= 20.0:
		var v := SkyVisibility.object_visibility(-2.0, alt, 40.0, 90.0, 1.0, true)
		max_alt_step = maxf(max_alt_step, absf(v - prev_alt))
		prev_alt = v
		alt += 0.25
	check.call(max_alt_step < 0.15, "Altitude ramp is smooth from the horizon (max step %.3f)" % max_alt_step)


static func _style_and_fallback_checks(check: Callable) -> void:
	var subtle: Dictionary = _ev(10.0, -10.0, 0.0, "clear", "night", false, "subtle")
	var story: Dictionary = _ev(10.0, -10.0, 0.0, "clear", "night", false, "storybook")
	var vivid: Dictionary = _ev(10.0, -10.0, 0.0, "clear", "night", false, "vivid")
	check.call(float(vivid["star_mag_limit"]) > float(story["star_mag_limit"])
		and float(story["star_mag_limit"]) > float(subtle["star_mag_limit"]),
		"Style presets deepen the limit vivid > storybook > subtle (%.1f > %.1f > %.1f)" % [float(vivid["star_mag_limit"]), float(story["star_mag_limit"]), float(subtle["star_mag_limit"])])
	check.call(float(vivid["milky_way_visibility"]) >= float(story["milky_way_visibility"]), "Vivid lifts the Milky Way at least as much")
	var unknown_weather: Dictionary = _ev(10.0, -10.0, 0.0, "storm", "night", false)
	check.call(float(unknown_weather["star_visibility"]) == float(story["star_visibility"]), "Unknown weather falls back to clear")
	var unknown_phase: Dictionary = _ev(-20.0, -10.0, 0.0, "clear", "dusk", false)
	check.call(float(unknown_phase["star_visibility"]) == 0.0 and float(unknown_phase["milky_way_visibility"]) == 0.0,
		"Unknown manual phase falls back to hidden day")
	var unknown_style: Dictionary = _ev(10.0, -10.0, 0.0, "clear", "night", false, "neon")
	check.call(float(unknown_style["star_mag_limit"]) == float(story["star_mag_limit"]), "Unknown style falls back to storybook")
	for key in ["star_visibility", "star_mag_limit", "planet_visibility", "planet_mag_limit",
			"milky_way_visibility", "moon_wash", "weather_attenuation", "milky_way_weather_attenuation"]:
		check.call(story.has(key), "evaluate returns '%s'" % key)