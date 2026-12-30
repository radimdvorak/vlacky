extends "res://tests/view_suite_base.gd"
## Výkonové časové kontroly oddělené z Full/UI/Astronomy do profilu Performance.
## Limity jsou původní; běh má být na vhodném stroji bez souběžné zátěže (-Jobs 1).

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")
const JupiterMoons := preload("res://scripts/astronomy/jupiter_moons.gd")
const PlanetDisc := preload("res://scripts/astronomy/planet_disc.gd")
const State := preload("res://scripts/world_state.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const RailsideBlockers := preload("res://scripts/railside_blockers.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")


func _run() -> void:
	_start_suite("Performance timing")
	_world = await TestSupport.fresh_world(self, _world)
	_record_suite_fixture()

	# Přesunuto z tests/sun_moon_checks.gd (_timing_checks): rychlost páru Slunce+Měsíc a výpočtu událostí.
	_manifest.set_group("sun_moon_checks.run")
	var jd0 := SkyMath.julian_date(2026, 7, 15, 17, 0, 0.0, 0)
	var _warm_sun: Dictionary = SunMoon.sun_state(jd0, 49.0, 16.0)
	var _warm_moon: Dictionary = SunMoon.moon_state(jd0, 49.0, 16.0)
	var sink := 0.0
	var batch_us: Array[float] = []
	var batch_pairs := 200
	for batch in 15:
		var started := Time.get_ticks_usec()
		for i in batch_pairs:
			var jd := jd0 + float((batch * batch_pairs + i) % 97) * 0.01
			sink += float(SunMoon.sun_state(jd, 49.0, 16.0)["alt_deg"])
			sink += float(SunMoon.moon_state(jd, 49.0, 16.0)["alt_deg"])
		batch_us.append(float(Time.get_ticks_usec() - started) / float(batch_pairs))
	batch_us.sort()
	var median_us: float = batch_us[batch_us.size() / 2]
	var mean_us := 0.0
	for value in batch_us:
		mean_us += value
	mean_us /= float(batch_us.size())
	print("SunMoon timing: sun_state+moon_state median %.1f us, mean %.1f us over 15x200 pairs (sink %.1f)" % [median_us, mean_us, sink])
	_check(median_us < 250.0, "sun+moon state pair stays fast (median %.1f us, target < 50 us in release)" % median_us)
	var ev_started := Time.get_ticks_usec()
	var _ev_sun: Dictionary = SunMoon.sun_events(2026, 7, 15, 49.0, 16.0, 120, false)
	var _ev_moon: Dictionary = SunMoon.moon_events(2026, 7, 15, 49.0, 16.0, 120, false)
	var ev_ms := float(Time.get_ticks_usec() - ev_started) / 1000.0
	print("SunMoon timing: sun_events+moon_events one day %.2f ms" % ev_ms)
	_check(ev_ms < 120.0, "One civil day of sun+moon events stays under 120 ms (got %.2f ms)" % ev_ms)
	# Eclipse-best search (moved from tests/sun_moon_checks.gd): the
	# 2026-08-12 best-instant search with the totality-edge crescent
	# refinement must stay under 5 ms on the reference PC. Best of 9
	# after one warm-up call (the search itself is not cached across
	# places); a real regression (coarser steps removed) shows even
	# in the best rep.
	var _warm_eclipse: Dictionary = SunMoon.eclipse_2026_08_12_best(64.15, -21.94)
	var eclipse_best_ms := INF
	for i in 9:
		var eclipse_started := Time.get_ticks_usec()
		SunMoon.eclipse_2026_08_12_best(64.15, -21.94)
		eclipse_best_ms = minf(eclipse_best_ms, float(Time.get_ticks_usec() - eclipse_started) / 1000.0)
	print("SunMoon timing: eclipse best (Reykjavik) best %.2f ms over 9 calls" % eclipse_best_ms)
	_check(eclipse_best_ms < 5.0, "Eclipse search with the totality edge stays under 5 ms (best %.2f ms)" % eclipse_best_ms)

	# Přesunuto z tests/planet_checks.gd (_timing_checks a konce _telescope_checks).
	_manifest.set_group("planet_checks.run")
	var planets_jd0 := SkyMath.julian_date(2026, 7, 15, 20, 0, 0.0, 0)
	var _warm: Array = Planets.all_planets(planets_jd0, 49.0, 16.0)
	var planet_sink := 0.0
	var planet_batch_us: Array[float] = []
	var planet_batch_calls := 100
	for batch in 15:
		var planet_started := Time.get_ticks_usec()
		for i in planet_batch_calls:
			var jd := planets_jd0 + float((batch * planet_batch_calls + i) % 97) * 0.01
			var states: Array = Planets.all_planets(jd, 49.0, 16.0)
			planet_sink += float(states[1]["alt_deg"])
		planet_batch_us.append(float(Time.get_ticks_usec() - planet_started) / float(planet_batch_calls))
	planet_batch_us.sort()
	var planet_median_us: float = planet_batch_us[planet_batch_us.size() / 2]
	print("Planets timing: all 5 naked-eye planets median %.0f us per call (sink %.1f)" % [planet_median_us, planet_sink])
	_check(planet_median_us < 1000.0, "Five naked-eye planets compute in under 1 ms (median %.0f us, target < 500)" % planet_median_us)
	var telescope_jd := SkyMath.julian_date(2026, 7, 15, 20, 0, 0.0, 0)
	var _warm_moons: Dictionary = JupiterMoons.jupiter_moons(telescope_jd, 49.0, 16.0)
	var telescope_batch_us: Array[float] = []
	var telescope_sink := 0.0
	for batch in 7:
		var telescope_started := Time.get_ticks_usec()
		for i in 20:
			var res: Dictionary = JupiterMoons.jupiter_moons(telescope_jd + float(i) * 0.01, 49.0, 16.0)
			telescope_sink += float((res["moons"] as Array)[0]["separation_arcsec"])
			for key in PlanetDisc.DISC_BODIES:
				telescope_sink += float(PlanetDisc.disc_state(key, telescope_jd + float(i) * 0.01, 49.0, 16.0)["angular_diameter_deg"])
		telescope_batch_us.append(float(Time.get_ticks_usec() - telescope_started) / 20.0)
	telescope_batch_us.sort()
	var telescope_median_us: float = telescope_batch_us[telescope_batch_us.size() / 2]
	print("Telescope timing: moons + 5 discs median %.0f us per call (sink %.1f)" % [telescope_median_us, telescope_sink])
	_check(telescope_median_us < 5000.0, "Moons plus five discs compute in under 5 ms (median %.0f us)" % telescope_median_us)

	# Přesunuto z tests/view_test.gd (_run): rychlost triangulace a indexace dlouhých chodníků.
	_manifest.set_group("_run")
	await _prepare_fixture_s4()
	var view: ViewMode = _world.view_mode
	var multi_loop := State.Geometry.new()
	var dense_path := PackedVector2Array()
	for idx in 4:
		var cx := 200.0 + idx * 170.0
		for step in 150:
			var a := PI + (TAU + PI) * float(step) / 149.0
			dense_path.append(Vector2(cx + cos(a) * 80.0, 400.0 + sin(a) * 65.0))
	multi_loop.walkways = [dense_path]
	var multi_started := Time.get_ticks_msec()
	var _multi_pieces: Array = await view.view._walkway_polygons(multi_loop)
	var multi_ms := Time.get_ticks_msec() - multi_started
	# Funkční podmínky (triangulovatelnost, otevřené otvory, limit buněk) jsou ve view_cache.
	_check(multi_ms < 1000, "A dense multi-loop footpath splits all holes quickly (%d ms) into triangulable pieces" % multi_ms)
	var long_started := Time.get_ticks_msec()
	var scenery_probe = Scenery.new()
	scenery_probe._index(Vector2(1, 65), Vector2(100000000, 64), 26.0)
	var blockers_probe = RailsideBlockers.new(State.Geometry.new())
	blockers_probe._index(Vector2(1, 65), Vector2(100000000, 64), "walkway")
	_check(Time.get_ticks_msec() - long_started < 2000, "Long footpaths in 3D and railside indexes stop at their cell budget")
	await _finish()
