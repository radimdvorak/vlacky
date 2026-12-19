extends RefCounted
## Owns Celestial Atlas runtime state for SkyExplorer: target id, cached
## resolver states, lazy ephemeris planet batch, lazy thumbnail textures
## and marker fade/settle animations. Does zero work per frame when markers
## are off, the atlas is closed and no target is set.

const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
const CelestialResolver := preload("res://scripts/astronomy/celestial_resolver.gd")
const ObservationFinder := preload("res://scripts/astronomy/observation_finder.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyState := preload("res://scripts/astronomy/sky_state.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")

const ATLAS_TEX_DIR := "res://data/astronomy/atlas/"
const REFRESH_INTERVAL_MSEC := 200
const REFRESH_ONE_MAX_JD := 60.0 / 86400.0
const BATCH_INTERVAL_JD := 60.0 / 86400.0
const BATCH_MIN_INTERVAL_MSEC := 250
const BATCH_JUMP_JD := 3600.0 / 86400.0
const MARKER_FADE_SECONDS := 0.30
const SETTLE_SECONDS := 0.35

var target_id := ""
var states_list: Array = []
var states_by_id: Dictionary = {}
var previous_label_sides: Dictionary = {}
var marker_fade := 1.0
var settle_timer := 0.0
var last_drawn_markers: Array = []

## Cheap diagnostic/test counters.
var resolve_calls := 0
var planet_batch_samples := 0

var _planet_batch: Array = []
var _batch_jd := NAN
var _batch_lat := NAN
var _batch_lon := NAN
var _batch_msec := -1000000
var _last_refresh_msec := -1000000
var _last_refresh_jd := NAN
var _last_refresh_weather := ""
var _last_refresh_phase := ""
var _last_one_id := ""
var _last_one_msec := -1000000
var _last_one_jd := NAN
var _last_one_lat := NAN
var _last_one_lon := NAN
var _resolve_basis_inv := Basis.IDENTITY
var _resolve_has_basis := false
var _resolve_lat := NAN
var _resolve_lon := NAN
var _live_jd := NAN
var _live_lat := NAN
var _live_lon := NAN
var _live_delta_basis := Basis.IDENTITY
var _textures: Dictionary = {}
var _textures_loaded := false

## Bumped only when a visible badge state (status or weather_faint
## of any object) changes between refreshes, so the atlas shelf can
## redraw its badges without churning at the 5 Hz refresh rate.
var status_revision := 0
var _status_signature := ""
## Last real sky settings seen by refresh (hidden-object rules).
var _last_planets_enabled := true
var _last_astronomical := true

## Background ObservationFinder task state (Main._day_prefetch_task pattern).
var _finder: ObservationFinder = null
var _finder_task := 0
var _finder_generation := 0
var _finder_target_id := ""
var _finder_state := "idle" # "idle"|"searching"|"found"|"none"|"weather"
var _finder_result: Dictionary = {}
var _finder_holder: Dictionary = {}
## Input snapshot the running/finished search was started with, plus
## the last validated sky JD/wall time: a result (or a running
## search) is dropped as soon as these inputs no longer hold.
var _finder_inputs: Dictionary = {}
var _finder_last_jd := NAN
var _finder_last_msec := 0
## Generous upper bound for legitimate sky-time flow (the fastest
## automatic day in the game is 144x): anything moving faster, or
## backwards, between validations is a jump (Sky Date, scrub,
## custom datetime), not flow.
const FINDER_MAX_FLOW_RATE := 1000.0
const FINDER_FLOW_SLACK_SEC := 120.0


func markers_mode(sky_state) -> String:
	if sky_state == null:
		return "off"
	var m := str(sky_state.celestial_markers_mode)
	return m if m in SkyState.MARKER_MODES else "off"


func next_markers_mode(sky_state) -> String:
	var cur := markers_mode(sky_state)
	match cur:
		"off":
			return "symbols"
		"symbols":
			return "names"
		_:
			return "off"


func cycle_markers_mode(sky_state) -> String:
	if sky_state == null:
		return "off"
	var next := next_markers_mode(sky_state)
	sky_state.celestial_markers_mode = next
	previous_label_sides.clear()
	return next


func is_needed(sky_state, atlas_open: bool) -> bool:
	return markers_mode(sky_state) != "off" or atlas_open or not target_id.is_empty()


func set_target(id: String) -> void:
	var valid := not id.is_empty() and not CelestialCatalog.entry(id).is_empty()
	var next := id if valid else ""
	if next != target_id:
		target_id = next
		settle_timer = SETTLE_SECONDS if not target_id.is_empty() else 0.0
		cancel_finder()
		_last_refresh_msec = -1000000


func clear_target() -> void:
	if target_id.is_empty():
		cancel_finder()
		return
	target_id = ""
	settle_timer = 0.0
	cancel_finder()


func start_marker_fade_in() -> void:
	marker_fade = 0.0


func advance_animations(delta: float) -> void:
	if delta <= 0.0:
		return
	if marker_fade < 1.0:
		marker_fade = minf(1.0, marker_fade + delta / MARKER_FADE_SECONDS)
	if settle_timer > 0.0:
		settle_timer = maxf(0.0, settle_timer - delta)


func settle_progress() -> float:
	if settle_timer <= 0.0:
		return 1.0
	return clampf(1.0 - settle_timer / SETTLE_SECONDS, 0.0, 1.0)


func state_of(id: String) -> Dictionary:
	return states_by_id.get(id, {})


## Recomputes the visible-status signature (status + weather_faint
## per catalog object) and bumps status_revision only on a change.
func _update_status_revision() -> void:
	var sig := ""
	for entry in CelestialCatalog.entries():
		var oid := str(entry["id"])
		var st: Dictionary = states_by_id.get(oid, {})
		sig += "%s=%s:%d;" % [oid, str(st.get("status", "")), 1 if bool(st.get("weather_faint", false)) else 0]
	if sig != _status_signature:
		_status_signature = sig
		status_revision += 1


## Whether the real sky settings hide this object entirely (classic
## sky / renderer off hides everything the atlas shows; the planets
## toggle hides the planets): no good-time clock may be offered then.
func hidden_by_settings(id: String) -> bool:
	if id.is_empty() or id == "earth":
		return false
	if not _last_astronomical:
		return true
	return id.begins_with("planet:") and not _last_planets_enabled


## Last refreshed sky JD (for sitting "today" labels on results).
func now_jd() -> float:
	if is_finite(_live_jd):
		return _live_jd
	return _last_refresh_jd


## Refreshes cached states when needed. Between 200 ms steps the cached
## directions stay unchanged (earth rotation in 200 ms is ~0.0008 deg,
## sub-pixel even at minimum FOV). Planet ephemeris batches refresh at
## most once per 60 s of sky time and 250 ms real time, or on jumps.
func refresh(sky, atlas_open: bool, force := false) -> bool:
	if sky == null or sky.state == null:
		return false
	if not is_needed(sky.state, atlas_open):
		return false
	var snap: Dictionary = sky.atlas_context()
	var jd := float(snap.get("jd_utc", NAN))
	if not is_finite(jd):
		return false
	_last_planets_enabled = bool(snap.get("planets_enabled", true))
	_last_astronomical = bool(snap.get("astronomical", true))
	_drop_finder_if_stale_snap(snap)
	var now := Time.get_ticks_msec()
	var weather := str(snap.get("weather", "clear"))
	var phase := str(snap.get("day_phase", "day"))
	var jumped := not is_finite(_last_refresh_jd) or absf(jd - _last_refresh_jd) > BATCH_JUMP_JD \
		or weather != _last_refresh_weather or phase != _last_refresh_phase
	if not force and not jumped and not states_list.is_empty() and now - _last_refresh_msec < REFRESH_INTERVAL_MSEC:
		return false
	var lat := float(snap.get("lat_deg", 49.0))
	var lon := float(snap.get("lon_deg", 16.0))
	var batch_jump := _planet_batch.is_empty() or not is_finite(_batch_jd) \
		or jd < _batch_jd or absf(jd - _batch_jd) > BATCH_JUMP_JD \
		or absf(lat - _batch_lat) > 1.0e-9 or absf(lon - _batch_lon) > 1.0e-9
	var batch_stale := absf(jd - _batch_jd) >= BATCH_INTERVAL_JD
	var batch_due := now - _batch_msec >= BATCH_MIN_INTERVAL_MSEC
	if batch_jump or (batch_stale and batch_due):
		_planet_batch = Planets.all_planets(jd, lat, lon, true)
		planet_batch_samples += 1
		_batch_jd = jd
		_batch_lat = lat
		_batch_lon = lon
		_batch_msec = now
	var ctx := CelestialResolver.context_live(snap, _planet_batch)
	states_list = CelestialResolver.resolve_all(ctx)
	states_by_id.clear()
	for entry in states_list:
		var d: Dictionary = entry
		states_by_id[str(d["id"])] = d
	resolve_calls += 1
	_last_refresh_msec = now
	_last_refresh_jd = jd
	_last_refresh_weather = weather
	_last_refresh_phase = phase
	_resolve_lat = lat
	_resolve_lon = lon
	_resolve_basis_inv = SkyMath.celestial_to_world_basis(SkyMath.lst_rad(jd, lon), deg_to_rad(lat)).transposed()
	_resolve_has_basis = true
	_live_jd = jd
	_live_lat = lat
	_live_lon = lon
	_live_delta_basis = Basis.IDENTITY
	_update_status_revision()
	return true


## Throttled single-object resolve for telescope tracking (moon, Polaris,
## M45). Reuses live Sun/Moon/basis from AstronomicalSky and skips planet
## ephemeris completely. Runs at most every REFRESH_INTERVAL_MSEC wall ms
## or immediately when sky time moves >= REFRESH_ONE_MAX_JD (e.g. 144x auto
## day or a time jump) so moving bodies like the Moon never drift off aim
## and horizon setting still updates live.
func refresh_one(id: String, sky, force := false) -> bool:
	if id.is_empty() or sky == null or sky.state == null:
		return false
	if id not in ["moon", "star:hr424", "cluster:m45"]:
		return false
	var snap: Dictionary = sky.atlas_context()
	var jd := float(snap.get("jd_utc", NAN))
	if not is_finite(jd):
		return false
	_last_planets_enabled = bool(snap.get("planets_enabled", true))
	_last_astronomical = bool(snap.get("astronomical", true))
	_drop_finder_if_stale_snap(snap)
	var lat := float(snap.get("lat_deg", 49.0))
	var lon := float(snap.get("lon_deg", 16.0))
	var now := Time.get_ticks_msec()
	var same_id := id == _last_one_id
	var stale_sky := not is_finite(_last_one_jd) or absf(jd - _last_one_jd) >= REFRESH_ONE_MAX_JD \
		or absf(lat - _last_one_lat) > 1.0e-9 or absf(lon - _last_one_lon) > 1.0e-9
	var fresh_full := states_by_id.has(id) and is_finite(_last_refresh_jd) \
		and absf(jd - _last_refresh_jd) < REFRESH_ONE_MAX_JD \
		and absf(lat - _resolve_lat) <= 1.0e-9 and absf(lon - _resolve_lon) <= 1.0e-9 \
		and now - _last_refresh_msec < REFRESH_INTERVAL_MSEC
	if not force and ((same_id and not stale_sky and states_by_id.has(id) and now - _last_one_msec < REFRESH_INTERVAL_MSEC) or fresh_full):
		return false
	var ctx := CelestialResolver.context_live(snap, [])
	var st := CelestialResolver.resolve_one(id, ctx, {"body_key": "_skip_planets"})
	if st.is_empty():
		return false
	states_by_id[id] = st
	resolve_calls += 1
	_last_one_id = id
	_last_one_msec = now
	_last_one_jd = jd
	_last_one_lat = lat
	_last_one_lon = lon
	_last_refresh_jd = jd
	# Mark full 12-object list stale so leaving the telescope refreshes all objects.
	_last_refresh_msec = -1000000
	_resolve_lat = lat
	_resolve_lon = lon
	_resolve_basis_inv = SkyMath.celestial_to_world_basis(SkyMath.lst_rad(jd, lon), deg_to_rad(lat)).transposed()
	_resolve_has_basis = true
	_live_jd = jd
	_live_lat = lat
	_live_lon = lon
	_live_delta_basis = Basis.IDENTITY
	_update_status_revision()
	return true


## Updates the per-frame diurnal rotation delta from the last 5 Hz resolve
## basis to the live sky JD/lat/lon so markers, compass dots, glide, taps
## and the telescope hook move smoothly even at 144x automatic day speed.
func prepare_live_rotation(sky) -> void:
	if not _resolve_has_basis or sky == null or sky.state == null:
		return
	var snap: Dictionary = sky.atlas_context()
	var jd := float(snap.get("jd_utc", NAN))
	if not is_finite(jd):
		return
	var lat := float(snap.get("lat_deg", _resolve_lat))
	var lon := float(snap.get("lon_deg", _resolve_lon))
	if is_finite(_live_jd) and absf(jd - _live_jd) < 1.0e-10 \
			and absf(lat - _live_lat) < 1.0e-9 and absf(lon - _live_lon) < 1.0e-9:
		return
	_live_jd = jd
	_live_lat = lat
	_live_lon = lon
	if absf(jd - _last_refresh_jd) < 1.0e-10 \
			and absf(lat - _resolve_lat) < 1.0e-9 and absf(lon - _resolve_lon) < 1.0e-9:
		_live_delta_basis = Basis.IDENTITY
		return
	var live_basis := SkyMath.celestial_to_world_basis(SkyMath.lst_rad(jd, lon), deg_to_rad(lat))
	_live_delta_basis = live_basis * _resolve_basis_inv


## Live world direction for `id` rotated to the current frame's sidereal basis.
func live_dir(id: String) -> Vector3:
	var st: Dictionary = states_by_id.get(id, {})
	if st.is_empty():
		return Vector3.ZERO
	var d: Vector3 = st.get("dir", Vector3.ZERO)
	if d.length_squared() <= 0.0:
		return Vector3.ZERO
	if not _resolve_has_basis or _live_delta_basis == Basis.IDENTITY:
		return d.normalized()
	return (_live_delta_basis * d).normalized()


## Live (alt_deg, az_deg) for `id` rotated to the current frame's sidereal basis.
func live_alt_az(id: String) -> Vector2:
	var st: Dictionary = states_by_id.get(id, {})
	if st.is_empty():
		return Vector2(-90.0, 0.0)
	if not _resolve_has_basis or _live_delta_basis == Basis.IDENTITY:
		return Vector2(float(st.get("alt_deg", -90.0)), float(st.get("az_deg", 0.0)))
	var d: Vector3 = st.get("dir", Vector3.ZERO)
	if d.length_squared() <= 0.0:
		return Vector2(float(st.get("alt_deg", -90.0)), float(st.get("az_deg", 0.0)))
	var live_d := (_live_delta_basis * d).normalized()
	var aa := SkyMath.world_dir_to_alt_az(live_d)
	return Vector2(rad_to_deg(aa.x), rad_to_deg(aa.y))


## Lazy thumbnail loading (only when the atlas first opens).
func ensure_pictures() -> void:
	if _textures_loaded:
		return
	_textures_loaded = true
	for entry in CelestialCatalog.entries():
		var key := str(entry["picture"])
		var path := ATLAS_TEX_DIR + key + ".png"
		var tex := ResourceLoader.load(path, "Texture2D") as Texture2D
		if tex != null:
			_textures[key] = tex


func picture_for(id: String) -> Texture2D:
	if not _textures_loaded:
		return null
	var entry := CelestialCatalog.entry(id)
	if entry.is_empty():
		return null
	return _textures.get(str(entry["picture"]), null)


func release_pictures() -> void:
	_textures.clear()
	_textures_loaded = false


func textures_loaded() -> bool:
	return _textures_loaded


func reset_on_exit() -> void:
	cancel_finder()
	clear_target()
	release_pictures()
	previous_label_sides.clear()
	last_drawn_markers.clear()
	states_list.clear()
	states_by_id.clear()
	_planet_batch.clear()
	_batch_jd = NAN
	_last_refresh_jd = NAN
	_last_refresh_msec = -1000000
	_last_one_id = ""
	_last_one_msec = -1000000
	_last_one_jd = NAN
	_resolve_has_basis = false
	_resolve_basis_inv = Basis.IDENTITY
	_live_jd = NAN
	_live_delta_basis = Basis.IDENTITY
	_status_signature = ""
	_last_planets_enabled = true
	_last_astronomical = true
	marker_fade = 1.0


## --- Background Good Time search (WorkerThreadPool) ---

func finder_state() -> String:
	return _finder_state


func finder_result() -> Dictionary:
	return _finder_result.duplicate()


func finder_target_id() -> String:
	return _finder_target_id


func finder_active() -> bool:
	return _finder_task != 0


func start_finder(id: String, sky) -> void:
	cancel_finder()
	if sky == null or sky.state == null or id.is_empty():
		return
	var st := state_of(id)
	if str(st.get("status", "")) == CelestialResolver.STATUS_VISIBLE:
		_finder_state = "idle"
		return
	if bool(st.get("weather_faint", false)):
		_finder_state = "weather"
		return
	if id in ObservationFinder.UNSEARCHABLE_IDS:
		_finder_state = "none"
		return
	var snap: Dictionary = sky.atlas_context()
	var jd := float(snap.get("jd_utc", NAN))
	if not is_finite(jd):
		_finder_state = "none"
		return
	var planets_on := bool(snap.get("planets_enabled", true))
	var astro_on := bool(snap.get("astronomical", true))
	if not astro_on or (id.begins_with("planet:") and not planets_on):
		# The game would not draw this object at any time: never offer
		# a good time for it (the panel hides the clock button too).
		_finder_state = "none"
		return
	var lat := float(snap.get("lat_deg", 49.0))
	var lon := float(snap.get("lon_deg", 16.0))
	var style := str(snap.get("style_preset", "storybook"))
	var time = sky.state.time
	var use_eu: bool = time.clock_use_eu_dst()
	var off_min: int = time.offset_at_jd(jd)
	var fields := SkyMath_date_fields(jd, off_min)
	var win := SunMoon.civil_day_window_jd(int(fields[0]), int(fields[1]), int(fields[2]), off_min, use_eu)
	var catalog = snap.get("catalog", null)
	var moon_style := str(sky.state.moon_style)

	_finder_generation += 1
	var gen := _finder_generation
	var finder := ObservationFinder.new()
	finder.start(id, jd, float(win["end_jd_utc"]), lat, lon, style, {
		"utc_offset_minutes": off_min,
		"use_eu_dst": use_eu,
		"moon_style": moon_style,
		"planets_enabled": planets_on,
		"astronomical": astro_on,
		"catalog": catalog,
	})
	_finder = finder
	_finder_target_id = id
	_finder_result = {}
	_finder_state = "searching"
	_finder_inputs = {
		"target_id": id,
		"from_jd": jd,
		"lat_deg": lat,
		"lon_deg": lon,
		"style_preset": style,
		"moon_style": moon_style,
		"planets_enabled": planets_on,
		"astronomical": astro_on,
		"automatic": bool(snap.get("automatic", false)),
		"day_phase": str(snap.get("day_phase", "day")),
	}
	_finder_last_jd = jd
	_finder_last_msec = Time.get_ticks_msec()
	var holder := {"generation": gen, "result": {}, "done": false, "cancelled": false}
	_finder_holder = holder
	_finder_task = WorkerThreadPool.add_task(func() -> void:
		while not finder.is_done() and not finder.is_cancelled():
			if finder.step(4000):
				break
		holder["cancelled"] = finder.is_cancelled()
		holder["result"] = finder.result() if not finder.is_cancelled() else {}
		holder["done"] = true
	, false, "atlas_finder")


func pump_finder(sky = null) -> bool:
	if sky != null and drop_finder_if_stale(sky):
		return true
	if _finder_task == 0:
		return false
	if not WorkerThreadPool.is_task_completed(_finder_task):
		return false
	WorkerThreadPool.wait_for_task_completion(_finder_task)
	var holder := _finder_holder
	var gen := int(holder.get("generation", -1))
	_finder_task = 0
	_finder = null
	_finder_holder = {}
	if gen != _finder_generation or bool(holder.get("cancelled", false)):
		return false
	var res: Dictionary = holder.get("result", {})
	if res.is_empty():
		_finder_result = {}
		_finder_state = "none"
	else:
		if sky != null:
			var now_jd := float(sky.atlas_context().get("jd_utc", NAN))
			if is_finite(now_jd) and now_jd >= float(res.get("jd", INF)):
				# The offered moment already passed while searching:
				# never offer a result that leads backwards.
				_finder_result = {}
				_finder_state = "idle"
				_finder_inputs = {}
				_finder_last_jd = NAN
				_finder_last_msec = 0
				return true
		_finder_result = res.duplicate()
		_finder_state = "found"
	return true


func cancel_finder() -> void:
	_finder_generation += 1
	if _finder != null:
		_finder.cancel()
	if _finder_task != 0:
		WorkerThreadPool.wait_for_task_completion(_finder_task)
		_finder_task = 0
	_finder = null
	_finder_holder = {}
	_finder_result = {}
	_finder_target_id = ""
	_finder_state = "idle"
	_finder_inputs = {}
	_finder_last_jd = NAN
	_finder_last_msec = 0


## Drops (and cancels any running) finder search whose start inputs
## no longer hold against the live sky: place, style/moon/planets/
## astronomical/automatic settings, a manual phase change, a sky-time
## jump (Sky Date, scrub, custom datetime), or a found moment that
## has passed. Normal flow of time keeps the result. Returns true
## when something was dropped.
func drop_finder_if_stale(sky) -> bool:
	if sky == null or _finder_inputs.is_empty():
		return false
	return _drop_finder_if_stale_snap(sky.atlas_context())


func _drop_finder_if_stale_snap(snap: Dictionary) -> bool:
	if _finder_inputs.is_empty():
		return false
	var stale := false
	for key in ["lat_deg", "lon_deg", "style_preset", "moon_style", "planets_enabled", "astronomical", "automatic"]:
		if snap.get(key) != _finder_inputs.get(key):
			stale = true
			break
	# A manual phase is user-chosen, so changing it invalidates the
	# search; in automatic mode the phase simply flows with time.
	if not stale and not bool(_finder_inputs.get("automatic", true)) \
			and str(snap.get("day_phase", "")) != str(_finder_inputs.get("day_phase", "")):
		stale = true
	var jd := float(snap.get("jd_utc", NAN))
	if is_finite(jd) and is_finite(_finder_last_jd) and _finder_last_msec > 0:
		var elapsed_sec := maxf(0.0, float(Time.get_ticks_msec() - _finder_last_msec) / 1000.0)
		var delta_sec := (jd - _finder_last_jd) * 86400.0
		if delta_sec < -30.0 or delta_sec > elapsed_sec * FINDER_MAX_FLOW_RATE + FINDER_FLOW_SLACK_SEC:
			stale = true
	if not stale and _finder_state == "found" and not _finder_result.is_empty() and is_finite(jd):
		if jd >= float(_finder_result.get("jd", INF)):
			stale = true
	if stale:
		cancel_finder()
		return true
	if is_finite(jd):
		_finder_last_jd = jd
		_finder_last_msec = Time.get_ticks_msec()
	return false


static func SkyMath_date_fields(jd_utc: float, offset_minutes: int) -> Array:
	var f := SkyMath.calendar_from_julian_date(jd_utc + float(offset_minutes) / 1440.0)
	return [int(f["year"]), int(f["month"]), int(f["day"])]
