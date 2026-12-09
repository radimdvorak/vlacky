extends RefCounted
## Cheap evidence that a VI-B1 scenario really lived during the measured window.
##
## The state fields are read only when the measured window opens and closes.
## Quantities that need a whole window (barrier changes, countdown time, watering)
## are sampled at 10 Hz from a plain timer-like tick; the sampler measures its own
## cost so the report can show it stayed negligible. Nothing is measured per frame.

const PerfFixes := preload("res://experiments/view3d/perf_fixes.gd")
const PlaygroundArt := preload("res://scripts/playground_art.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const TrainArt := preload("res://scripts/train_art.gd")
const Railside := preload("res://scripts/railside.gd")
const Smoke := preload("res://scripts/smoke.gd")
const SmokeVariants := preload("res://scripts/smoke_variants.gd")

## A swing must visibly oscillate: the amplitude of one push is about 0.5 rad and
## a still swing would accumulate zero motion.
const SWING_MOTION_PER_PLAYGROUND := 1.0
## One slide takes 2.8 s, so a working slide passes half of the run.
const SLIDE_PROGRESS := 0.5
## A sailing boat moves 22 map units per second; a queued boat may stand still.
const BOAT_MOVED := 5.0
const BOAT_TOTAL := 20.0
const BOATS_MOVED := 3
const CROSSING_CHANGES := 2
const CROSSING_CLOSED_SECONDS := 0.2
const WAITING_SECONDS := 1.0
const LAMPS := 6
## S5: at least this many inhabited houses with a chimney must produce smoke.
const S5_HOUSES := 6
## S5: the locomotives must really move during the measured window.
const S5_TRAIN_DISTANCE := 20.0

var scenario := ""
var world
var view
var sample_interval := 0.1

var begin_values: Dictionary = {}
var end_values: Dictionary = {}
var draw_start: Dictionary = {}
var samples := 0
var sample_ms := 0.0
var swing_motion := 0.0
var carousel_motion := 0.0
var slide_progress := 0.0
var playground_active_samples := 0
var boat_distances: Array[float] = []
var boat_sailing_samples := 0
var crossing_changes := 0
var crossing_closed_seconds := 0.0
var waiting_seconds := 0.0
var waiting_segments := 0
var watered_beds: Dictionary = {}
var train_distance := 0.0

var _clock := 0.0
var _next := 0.0
var _last_sample := 0.0
var _previous: Dictionary = {}


func attach(world_node, view_node) -> void:
	world = world_node
	view = view_node


## Opens the measured window: a start snapshot and the previous values the
## sampler compares against.
func begin() -> void:
	_clock = 0.0
	_next = 0.0
	_last_sample = 0.0
	samples = 0
	sample_ms = 0.0
	swing_motion = 0.0
	carousel_motion = 0.0
	slide_progress = 0.0
	playground_active_samples = 0
	boat_sailing_samples = 0
	crossing_changes = 0
	crossing_closed_seconds = 0.0
	waiting_seconds = 0.0
	waiting_segments = 0
	watered_beds.clear()
	train_distance = 0.0
	boat_distances.clear()
	for boat in _boats():
		boat_distances.append(0.0)
	_previous.clear()
	_seed()
	draw_start = _draw_counters()
	begin_values = _snapshot()


## Called once per measured frame; does real work only every `sample_interval`.
func tick(delta: float) -> void:
	if world == null: return
	_clock += delta
	if _clock < _next: return
	var step := _clock - _last_sample
	_next = _clock + sample_interval
	_last_sample = _clock
	var started := Time.get_ticks_usec()
	_collect(step)
	sample_ms += (Time.get_ticks_usec() - started) / 1000.0
	samples += 1


## Closes the measured window and decides whether every expected activity ran.
func finish() -> Dictionary:
	end_values = _snapshot()
	var total_boat := 0.0
	var boats_moved := 0
	for distance in boat_distances:
		total_boat += distance
		if distance >= BOAT_MOVED: boats_moved += 1
	var counters := {
		"swing_motion": snappedf(swing_motion, 0.01),
		"carousel_motion": snappedf(carousel_motion, 0.01),
		"slide_progress": snappedf(slide_progress, 0.01),
		"playground_active_samples": playground_active_samples,
		"boat_distance": snappedf(total_boat, 0.1),
		"boat_distances": boat_distances.map(func(distance): return snappedf(distance, 0.1)),
		"boats_moved": boats_moved,
		"boat_sailing_samples": boat_sailing_samples,
		"crossing_changes": crossing_changes,
		"crossing_closed_seconds": snappedf(crossing_closed_seconds, 0.01),
		"waiting_seconds": snappedf(waiting_seconds, 0.01),
		"waiting_segments": waiting_segments,
		"watered_beds": watered_beds.size(),
		"train_distance": snappedf(train_distance, 0.1),
		"smoke_born": int(end_values.get("smoke_born_total", 0)) - int(begin_values.get("smoke_born_total", 0)),
		"smoke_born_chimneys": int(end_values.get("smoke_born_chimneys", 0)) - int(begin_values.get("smoke_born_chimneys", 0)),
		"smoke_born_locomotives": int(end_values.get("smoke_born_locomotives", 0)) - int(begin_values.get("smoke_born_locomotives", 0)),
		"smoke_covered": int(end_values.get("smoke_covered_calls", 0)) - int(begin_values.get("smoke_covered_calls", 0)),
		"smoke_redraws": int(end_values.get("smoke_redraws", 0)) - int(begin_values.get("smoke_redraws", 0)),
		"samples": samples,
		"sample_ms": snappedf(sample_ms, 0.001),
		"draw_counters": _draw_delta(draw_start, _draw_counters()),
	}
	var problems: Array = _problems(counters)
	return {"scenario": scenario, "perf_fixes": PerfFixes.label(), "ok": problems.is_empty(), "problems": problems,
		"start": begin_values, "end": end_values, "counters": counters}


func _seed() -> void:
	for park in _playgrounds():
		var id: int = park.get_instance_id()
		_previous["swing:%d" % id] = park.swing_angle
		_previous["carousel:%d" % id] = park.carousel_angle
		for child in park.get_children():
			if "play_slot" in child and child.play_slot == "slide":
				slide_progress = maxf(slide_progress, child.play_progress)
	for index in _boats().size():
		_previous["boat:%d" % index] = _boats()[index].position
	for feature in _crossings():
		_previous["crossing:%d" % feature.get_instance_id()] = feature.barrier > 0.5
	for train in _trains():
		_previous["train:%d" % train.get_instance_id()] = _remaining(train)
	if scenario == "S5":
		for index in _trains().size():
			var train = _trains()[index]
			if not train.cars.is_empty():
				_previous["trainpos:%d" % index] = train.cars[0].global_position


func _collect(step: float) -> void:
	var parks := _playgrounds()
	if parks.any(func(park): return park.is_processing()): playground_active_samples += 1
	for park in parks:
		var id: int = park.get_instance_id()
		var swing_key := "swing:%d" % id
		if _previous.has(swing_key):
			swing_motion += absf(park.swing_angle - float(_previous[swing_key]))
		_previous[swing_key] = park.swing_angle
		var carousel_key := "carousel:%d" % id
		if _previous.has(carousel_key):
			carousel_motion += absf(angle_difference(park.carousel_angle, float(_previous[carousel_key])))
		_previous[carousel_key] = park.carousel_angle
		for child in park.get_children():
			if "play_slot" in child and child.play_slot == "slide":
				slide_progress = maxf(slide_progress, child.play_progress)
	for garden in _gardens():
		for bed in garden.wet.size():
			if garden.wet[bed] > 0.0:
				watered_beds["%d:%d" % [garden.get_instance_id(), bed]] = true
	for index in _boats().size():
		var boat = _boats()[index]
		var key := "boat:%d" % index
		if _previous.has(key):
			boat_distances[index] += boat.position.distance_to(Vector2(_previous[key]))
			if boat.sailing(): boat_sailing_samples += 1
		_previous[key] = boat.position
	for feature in _crossings():
		var key := "crossing:%d" % feature.get_instance_id()
		var closed: bool = feature.barrier > 0.5
		if _previous.has(key) and closed != bool(_previous[key]):
			crossing_changes += 1
		if closed: crossing_closed_seconds += step
		_previous[key] = closed
	for train in _trains():
		var key := "train:%d" % train.get_instance_id()
		var remaining := _remaining(train)
		if _previous.has(key):
			var before := float(_previous[key])
			if before >= 0.0 and remaining >= 0.0 and remaining < before:
				waiting_seconds += before - remaining
			if before < 0.0 and remaining >= 0.0:
				waiting_segments += 1
		_previous[key] = remaining
	if scenario == "S5":
		for index in _trains().size():
			var train = _trains()[index]
			if train.cars.is_empty(): continue
			var key := "trainpos:%d" % index
			var at: Vector2 = train.cars[0].global_position
			if _previous.has(key):
				train_distance += at.distance_to(Vector2(_previous[key]))
			_previous[key] = at


func _snapshot() -> Dictionary:
	var parks := _playgrounds()
	var gardens := _gardens()
	var lamps := _features("lamp")
	var crossings := _crossings()
	var wet_beds := 0
	var growth: Array = []
	var waterers := 0
	for garden in gardens:
		var pairs := []
		for bed in garden.wet.size():
			if garden.wet[bed] > 0.0: wet_beds += 1
			pairs.append(snappedf(garden.growth[bed], 0.01))
		growth.append(pairs)
		waterers += garden.get_children().filter(func(item): return "play_slot" in item and not item.play_slot.is_empty()).size()
	var closed := crossings.filter(func(feature): return feature.barrier > 0.5).size()
	var trains := _trains()
	var inhabited_houses: int = world._features.filter(func(feature): return is_instance_valid(feature) and feature.is_house() and feature.resident() != null).size()
	var smoke = world._smoke
	return {
		"playgrounds": parks.size(),
		"playgrounds_active": parks.filter(func(park): return park.is_processing()).size(),
		"swing_angles": parks.map(func(park): return snappedf(park.swing_angle, 0.001)),
		"carousel_angles": parks.map(func(park): return snappedf(park.carousel_angle, 0.001)),
		"gardens": gardens.size(),
		"garden_wet_beds": wet_beds,
		"garden_growth": growth,
		"garden_waterers": waterers,
		"boats": _boats().size(),
		"boats_sailing": _boats().filter(func(boat): return boat.sailing()).size(),
		"trains": trains.size(),
		"trains_waiting": trains.filter(func(train): return is_instance_valid(train._waiting_station)).size(),
		"wait_remaining": trains.map(func(train): return snappedf(train._departure_remaining, 0.01)),
		"crossings": crossings.size(),
		"crossings_closed": closed,
		"lamps": lamps.size(),
		"lamps_lit": lamps.size() if world._evening else 0,
		"lamp_lights_3d": view.lamp_lighting.active_lights() if view != null and is_instance_valid(view.lamp_lighting) else -1,
		"evening": world._evening,
		"inhabited_houses": inhabited_houses,
		"christmas": world.christmas_active(),
		"season": world._season,
		"in_3d": world.in_3d(),
		"smoke_variant": SmokeVariants.current,
		"smoke_all_seasons": SmokeVariants.all_seasons,
		"smoke_live": smoke._live_clouds if smoke != null else -1,
		"smoke_born_total": smoke.born_total if smoke != null else -1,
		"smoke_born_chimneys": smoke.born_chimneys if smoke != null else -1,
		"smoke_born_locomotives": smoke.born_locomotives if smoke != null else -1,
		"smoke_covered_calls": smoke.covered_calls if smoke != null else -1,
		"smoke_redraws": smoke.redraw_requests if smoke != null else -1,
	}


func _problems(counters: Dictionary) -> Array:
	var problems: Array = []
	var parks: int = int(end_values.get("playgrounds", 0))
	var boats: int = int(end_values.get("boats", 0))
	if scenario in ["S1", "S2", "S4"]:
		if parks < 1: problems.append("no playground")
		elif int(begin_values.get("playgrounds_active", 0)) < parks:
			problems.append("only %d of %d playgrounds started active" % [int(begin_values.playgrounds_active), parks])
		elif counters.playground_active_samples == 0:
			problems.append("playgrounds were never processing")
		elif swing_motion < SWING_MOTION_PER_PLAYGROUND * parks:
			problems.append("swings did not move: %.2f rad over %d playgrounds" % [swing_motion, parks])
		elif slide_progress < SLIDE_PROGRESS:
			problems.append("no child slid down: progress %.2f" % slide_progress)
	if scenario in ["S3", "S4"]:
		if boats < 4: problems.append("only %d boats" % boats)
		elif counters.boat_distance < BOAT_TOTAL:
			problems.append("boats sailed only %.1f units" % counters.boat_distance)
		elif counters.boats_moved < BOATS_MOVED:
			problems.append("only %d boats sailed" % counters.boats_moved)
		elif counters.boat_sailing_samples == 0:
			problems.append("no boat was sailing")
	if scenario == "S4":
		if counters.watered_beds < 1: problems.append("no garden bed was watered")
		if counters.crossing_changes < CROSSING_CHANGES:
			problems.append("crossing barrier changed %d times" % counters.crossing_changes)
		if counters.crossing_closed_seconds < CROSSING_CLOSED_SECONDS:
			problems.append("crossing was closed %.2f s" % counters.crossing_closed_seconds)
		if counters.waiting_seconds < WAITING_SECONDS:
			problems.append("departure countdown ran %.2f s" % counters.waiting_seconds)
		if int(end_values.get("lamps", 0)) < LAMPS:
			problems.append("only %d lamps" % int(end_values.get("lamps", 0)))
		if int(end_values.get("lamps_lit", 0)) < LAMPS:
			problems.append("lamps were not lit (evening)")
	if scenario == "S5":
		if int(end_values.get("inhabited_houses", 0)) < S5_HOUSES:
			problems.append("only %d inhabited houses with a chimney" % int(end_values.get("inhabited_houses", 0)))
		if counters.train_distance < S5_TRAIN_DISTANCE:
			problems.append("locomotives moved only %.1f units" % counters.train_distance)
		var updates_skipped: bool = bool(end_values.get("in_3d", false)) and Smoke.skip_culled_updates
		var expects_chimneys: bool = bool(end_values.get("christmas", false)) or SmokeVariants.all_seasons
		if updates_skipped:
			# K1UPD/K1REBUILD: no cloud may be born while the 2D map is culled.
			if int(counters.smoke_born) != 0:
				problems.append("smoke updates ran in 3D: %d clouds were born" % int(counters.smoke_born))
		else:
			if expects_chimneys and int(counters.smoke_born_chimneys) < 1:
				problems.append("no chimney cloud was born")
			if int(counters.smoke_born_locomotives) < 1:
				problems.append("no locomotive steam cloud was born")
			if int(end_values.get("smoke_live", 0)) < 1:
				problems.append("no live smoke cloud at the end")
			if int(counters.smoke_covered) < 1:
				problems.append("the covered test never ran")
	return problems


func _features(kind: String) -> Array:
	return world.world_state.features.filter(func(feature): return is_instance_valid(feature) and feature.kind == kind)


func _playgrounds() -> Array:
	return _features("playground")


func _gardens() -> Array:
	return _features("garden")


func _crossings() -> Array:
	var all: Array = world.world_state.features + world.world_state.road_crossings
	return all.filter(func(feature): return is_instance_valid(feature) and feature.kind == "crossing" and not feature.crossing_suppressed)


func _boats() -> Array:
	return world._boats


func _trains() -> Array:
	return world._trains


## Seconds left of an automatic station departure, or -1 when the train is not
## waiting at a station with a countdown.
func _remaining(train) -> float:
	if not is_instance_valid(train._waiting_station): return -1.0
	return train._departure_remaining


## The VI-B1 skip/draw counters, read only when the measured window opens and
## closes. They are additive output for the benchmark report, never per-frame work.
func _draw_counters() -> Dictionary:
	return {
		"playground": {"drawn": PlaygroundArt.drawn, "skipped": PlaygroundArt.skipped_draws},
		"boat": {"drawn": BoatArt.drawn, "skipped": BoatArt.skipped_draws},
		"crossing": {"drawn": CrossingGeometry.drawn, "skipped": CrossingGeometry.skipped_draws},
		"train_indicator": {"drawn": TrainArt.drawn, "skipped": TrainArt.skipped_draws},
		"landscape": {"drawn": Railside.drawn, "skipped": Railside.skipped_draws},
		"landscape_prepare": {"drawn": Railside.prepared_passes, "skipped": Railside.skipped_preparations},
		"smoke": {"drawn": Smoke.drawn, "skipped": Smoke.skipped_draws},
	}


func _draw_delta(before: Dictionary, after: Dictionary) -> Dictionary:
	var result := {}
	for kind in after:
		var first: Dictionary = before.get(kind, {})
		var last: Dictionary = after[kind]
		result[kind] = {
			"drawn": int(last.get("drawn", 0)) - int(first.get("drawn", 0)),
			"skipped": int(last.get("skipped", 0)) - int(first.get("skipped", 0)),
		}
	return result
