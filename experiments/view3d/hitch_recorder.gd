extends RefCounted
## Records every frame of a measurement in a ring buffer of a few seconds and, when a frame is longer
## than the threshold, keeps the time around it (frames before and after), not only the frame itself.
## No log or picture per frame: nothing is written until the measurement ends. The ring and baseline
## arrays are preallocated, so a normal frame only allocates its small row array; a slow frame adds
## one stored copy (and the event window in the older profiles).
##
## E5 adds the per-frame CpuProbe split (view and traffic sub-probes), the substep counter and the
## traffic delta, object counts and the untracked remainder `update_ms - sum(top probes)`. Slow frames
## are also kept in one flat list, so the summary does not depend on the 40/30-frame event window.
const Probe := preload("res://scripts/cpu_probe.gd")
const RING := 600
const BEFORE := 40
const AFTER := 30
const MAX_EVENTS := 60
const MAX_SLOW := 2000
## Per-frame history for the baseline medians the summary compares a slow frame with.
const BASELINE_CAP := 6000
const COLUMNS := ["t", "frame_ms", "update_ms", "render_ms", "before_ms", "draw_wait_ms", "camera_ms", "lod_ms", "sync_ms", "traffic_ms", "train_ms", "lod_changes", "builds", "guard", "viewport_w", "distance", "speed", "prims", "draws", "mem_mb",
	"guard_delta", "view_environment_ms", "view_boats_ms", "view_payloads_ms", "view_gates_ms", "view_depots_ms", "view_playgrounds_ms", "view_gardens_ms", "view_switches_ms", "grid_build_ms", "advance_ms",
	"traffic_substeps", "traffic_delta_ms", "objects", "nodes", "objects_delta", "nodes_delta", "rest_ms", "prev_slow", "prev_substeps",
	"frame", "wall_ms", "viewport_cpu_ms", "viewport_gpu_ms"]
## The first five are the top-level systems; their sum is subtracted from the frame update. The rest
## are children of `view.sync` and `traffic.process` and are for attribution, never added to it.
const PROBES := ["controller.camera", "controller.model_lod", "view.sync", "traffic.process", "train.process",
	"view.environment", "view.boats", "view.payloads", "view.gates", "view.depots", "view.playgrounds", "view.gardens", "view.switches",
	"traffic.grid_build", "traffic.advance"]
const TOP_PROBES := 5
## Baseline values kept for every frame so the summary has a true median, not one from slow frames.
const BASELINE := ["frame_ms", "update_ms", "render_before_ms", "rest_ms", "traffic_delta_ms", "traffic_substeps", "objects", "nodes"]
## RoadTraffic.step() constants: the no-probe mode derives the substep count from the previous frame.
const FINE_STEP := 1.0 / 60.0
const SLOW_FRAME_STEP := 1.0 / 20.0
const MAX_FRAME_CATCH_UP := 4.0 / 60.0

var threshold := 100.0
var minor_threshold := 66.7
## False only for the `-HitchNoProbes` E5 run: no CpuProbe, substeps come from the previous frame.
var use_probes := true
## E5 gameplay runs use the flat `slow` list only; the event context stays for the older profiles.
var record_events := true
var minor: Array = []  # Rows of the frames between the two thresholds (no surrounding frames).
var slow: Array = []  # Every frame at or above `threshold` (flat, no context).
var _ring: Array[PackedFloat32Array] = []
var _head := 0
var _filled := 0
var _last_probe := PackedInt64Array()
var _probes := PackedFloat32Array()
var _baseline: Array[PackedFloat32Array] = []
var _baseline_count := 0
var _last_lod_changes := 0
var _last_builds := 0
var _last_guard := 0
var _last_objects := 0
var _last_nodes := 0
var _last_counter := 0
var _previous_slow := false
var _previous_substeps := 0
var _last_pose := PackedFloat32Array([0, 0, 0, 0])
var _mem := 0.0
var frames := 0
var frame_times := PackedFloat32Array()
var frame_ends := PackedFloat32Array()
var seconds_max := PackedFloat32Array()  # Longest frame of each second, for the time chart.
var events: Array = []
var dropped := 0
var _after_left := 0
var _event: Dictionary = {}
var self_cost_us := 0


func _init() -> void:
	for c in COLUMNS.size():
		var column := PackedFloat32Array()
		column.resize(RING)
		_ring.append(column)
	_last_probe.resize(PROBES.size())
	_probes.resize(PROBES.size())
	for b in BASELINE.size() + PROBES.size():
		var history := PackedFloat32Array()
		history.resize(BASELINE_CAP)
		_baseline.append(history)


func start(lod_changes: int, builds: int, guard := 0) -> void:
	_last_lod_changes = lod_changes
	_last_builds = builds
	_last_guard = guard
	_last_objects = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	_last_nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_last_counter = int(Probe._counters.get("traffic.substeps", 0))
	for i in PROBES.size(): _last_probe[i] = Probe.total_us(PROBES[i])
	_baseline_count = 0
	frames = 0
	frame_times.clear()
	frame_ends.clear()
	seconds_max.clear()
	events.clear()
	minor.clear()
	slow.clear()
	dropped = 0
	self_cost_us = 0
	_head = 0
	_filled = 0
	_after_left = 0
	_event = {}
	_previous_slow = false
	_previous_substeps = 0


## One finished frame. `focus` is the camera focus on the map plane (x, z), `distance` its distance
## and `yaw` its heading; the speed is the movement of those since the last frame. `traffic_delta_ms`
## is the frame delta the road traffic actually received.
func record(t: float, frame_ms: float, update_ms: float, render_ms: float, before_ms: float, lod_changes: int, builds: int, guard: int, viewport_w: int, focus: Vector3, distance: float, yaw: float, draw_wait_ms := 0.0, traffic_delta_ms := 0.0, frame_index := -1, wall_unix_ms := 0.0, viewport_cpu_ms := -1.0, viewport_gpu_ms := -1.0) -> void:
	var started := Time.get_ticks_usec()
	var slot := _head
	var column := 0
	var traffic_delta := traffic_delta_ms
	var substeps := 0
	if use_probes:
		# Probe time of this frame is what the totals gained since the last frame.
		for i in PROBES.size():
			var total := Probe.total_us(PROBES[i])
			_probes[i] = (total - _last_probe[i]) / 1000.0
			_last_probe[i] = total
		var substep_total := int(Probe._counters.get("traffic.substeps", 0))
		substeps = substep_total - _last_counter
		_last_counter = substep_total
	else:
		# The probe-free run keeps the real engine traffic delta (get_process_delta_time);
		# only the per-frame probe columns are unavailable.
		for i in PROBES.size(): _probes[i] = 0.0
		substeps = _derived_substeps(traffic_delta_ms)
		traffic_delta = traffic_delta_ms
	var objects := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var rest := 0.0
	if use_probes:
		rest = update_ms - (_probes[0] + _probes[1] + _probes[2] + _probes[3] + _probes[4])
		rest = maxf(0.0, rest)
	var moved := Vector2(focus.x - _last_pose[0], focus.z - _last_pose[1]).length() + absf(distance - _last_pose[2]) + absf(angle_difference(_last_pose[3], yaw)) * distance
	var speed := moved / maxf(frame_ms / 1000.0, 0.001) if frames > 0 else 0.0
	_last_pose[0] = focus.x
	_last_pose[1] = focus.z
	_last_pose[2] = distance
	_last_pose[3] = yaw
	if frames % 30 == 0: _mem = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var objects_delta := objects - _last_objects
	var nodes_delta := nodes - _last_nodes
	var guard_delta := guard - _last_guard
	var row := [t, frame_ms, update_ms, render_ms, before_ms, draw_wait_ms, _probes[0], _probes[1], _probes[2], _probes[3], _probes[4], lod_changes - _last_lod_changes, builds - _last_builds, guard, viewport_w, distance, speed, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), _mem,
		guard_delta, _probes[5], _probes[6], _probes[7], _probes[8], _probes[9], _probes[10], _probes[11], _probes[12], _probes[13], _probes[14],
		substeps, traffic_delta, objects, nodes, objects_delta, nodes_delta, rest, 1.0 if _previous_slow else 0.0, _previous_substeps,
		float(frame_index), wall_unix_ms, viewport_cpu_ms, viewport_gpu_ms]
	_last_lod_changes = lod_changes
	_last_builds = builds
	_last_guard = guard
	_last_objects = objects
	_last_nodes = nodes
	_previous_slow = frame_ms >= threshold
	_previous_substeps = substeps
	_store_baseline(frame_ms, update_ms, render_ms + before_ms, rest, traffic_delta, substeps, objects, nodes)
	for c in COLUMNS.size(): _ring[c][slot] = row[c]
	_head = (_head + 1) % RING
	_filled = mini(_filled + 1, RING)
	frames += 1
	frame_times.append(frame_ms)
	frame_ends.append(t)
	var second := int(t)
	while seconds_max.size() <= second: seconds_max.append(0.0)
	seconds_max[second] = maxf(seconds_max[second], frame_ms)
	if frame_ms >= minor_threshold and frame_ms < threshold and minor.size() < 700: minor.append(row.duplicate())
	if frame_ms >= threshold and slow.size() < MAX_SLOW: slow.append(row.duplicate())
	if record_events:
		if frame_ms >= threshold:
			if _after_left > 0: _after_left = AFTER
			elif events.size() < MAX_EVENTS: _begin_event(frame_ms)
			else: dropped += 1
		elif _after_left > 0:
			_after_left -= 1
			if _after_left == 0: _end_event()
		if _after_left > 0 and not _event.is_empty() and _event.rows.back()[0] != t: _event.rows.append(row)
	self_cost_us += Time.get_ticks_usec() - started


func _derived_substeps(delta_ms: float) -> int:
	if delta_ms <= 0.0: return 1
	var delta := delta_ms / 1000.0
	var max_step := SLOW_FRAME_STEP if delta > 1.5 * FINE_STEP else FINE_STEP
	var capped := minf(delta, MAX_FRAME_CATCH_UP)
	if max_step == FINE_STEP: return maxi(1, ceili(capped * 60.0))
	return maxi(1, ceili(capped / max_step - 0.0001))


func _store_baseline(frame_ms: float, update_ms: float, render_before_ms: float, rest_ms: float, traffic_delta_ms: float, substeps: int, objects: int, nodes: int) -> void:
	if _baseline_count >= BASELINE_CAP: return
	_baseline[0][_baseline_count] = frame_ms
	_baseline[1][_baseline_count] = update_ms
	_baseline[2][_baseline_count] = render_before_ms
	_baseline[3][_baseline_count] = rest_ms
	_baseline[4][_baseline_count] = traffic_delta_ms
	_baseline[5][_baseline_count] = float(substeps)
	_baseline[6][_baseline_count] = float(objects)
	_baseline[7][_baseline_count] = float(nodes)
	for i in PROBES.size():
		_baseline[BASELINE.size() + i][_baseline_count] = _probes[i]
	_baseline_count += 1


func _begin_event(frame_ms: float) -> void:
	var rows: Array = []
	var first := (_head - mini(BEFORE, _filled) + RING) % RING
	for k in mini(BEFORE, _filled):
		var slot := (first + k) % RING
		var row: Array = []
		for c in COLUMNS.size(): row.append(snappedf(_ring[c][slot], 0.001))
		rows.append(row)
	_event = {"rows": rows, "peak_ms": frame_ms}
	_after_left = AFTER


func _end_event() -> void:
	var peak := 0.0
	for row in _event.rows: peak = maxf(peak, row[1])
	_event.peak_ms = peak
	events.append(_event)
	_event = {}


func _median(values: PackedFloat32Array, count: int) -> float:
	if count <= 0: return 0.0
	var sorted := values.slice(0, count)
	sorted.sort()
	return sorted[count / 2]


## Everything the recorder holds, ready to be written once the measurement is over.
func result() -> Dictionary:
	if not _event.is_empty(): _end_event()
	var sorted := frame_times.duplicate()
	sorted.sort()
	var count := sorted.size()
	var over := func(limit: float) -> int:
		var n := 0
		for x in frame_times:
			if x > limit: n += 1
		return n
	var summary := {"frames": count, "mean_ms": 0.0, "p50_ms": 0.0, "p95_ms": 0.0, "p99_ms": 0.0, "max_ms": 0.0, "over_66": over.call(66.7), "over_100": over.call(100.0), "over_150": over.call(150.0), "over_200": over.call(200.0), "slow_frames": slow.size(), "dropped_events": dropped, "recorder_us_per_frame": snappedf(float(self_cost_us) / maxf(1.0, frames), 0.1)}
	if count > 0:
		var total := 0.0
		for x in sorted: total += x
		summary.mean_ms = snappedf(total / count, 0.01)
		summary.p50_ms = snappedf(sorted[count / 2], 0.01)
		summary.p95_ms = snappedf(sorted[ceili(count * 0.95) - 1], 0.01)
		summary.p99_ms = snappedf(sorted[ceili(count * 0.99) - 1], 0.01)
		summary.max_ms = snappedf(sorted[-1], 0.01)
	var seconds: Array = []
	for x in seconds_max: seconds.append(snappedf(x, 0.1))
	var medians := {}
	for i in BASELINE.size(): medians[BASELINE[i]] = snappedf(_median(_baseline[i], _baseline_count), 0.001)
	for i in PROBES.size(): medians[PROBES[i]] = snappedf(_median(_baseline[BASELINE.size() + i], _baseline_count), 0.001)
	var minor_rows: Array = []
	for row in minor:
		var rounded: Array = []
		for v in row: rounded.append(snappedf(v, 0.001))
		minor_rows.append(rounded)
	var slow_rows: Array = []
	for row in slow:
		var rounded: Array = []
		for v in row: rounded.append(snappedf(v, 0.001))
		slow_rows.append(rounded)
	var all_times: Array = []
	for x in frame_times: all_times.append(snappedf(x, 0.001))
	var all_ends: Array = []
	for x in frame_ends: all_ends.append(snappedf(x, 0.001))
	return {"columns": COLUMNS, "summary": summary, "seconds_max": seconds, "events": events, "minor": minor_rows, "slow": slow_rows, "medians": medians, "threshold_ms": threshold, "minor_threshold_ms": minor_threshold, "baseline_frames": _baseline_count, "probe_mode": use_probes, "substeps_source": "counter" if use_probes else "derived", "frame_times": all_times, "frame_ends": all_ends}


## The camera path of a scenario at `t` seconds. `p` holds the wide and close focus and distance. Returns
## true when the camera is meant to be moving.
static func drive(experiment, scenario: String, p: Dictionary, t: float) -> bool:
	var controller = experiment.controller
	match scenario:
		"zoom_slow", "zoom_fast":
			var period := 24.0 if scenario == "zoom_slow" else 6.0
			var amount := 0.5 - 0.5 * cos(TAU * t / period)
			experiment._focus = p.close_focus3
			experiment._distance = lerpf(p.close_distance, p.wide_distance, amount)
			return true
		"pan_orbit":
			var angle := TAU * t / 20.0
			experiment._focus = p.close_focus3 + Vector3(cos(angle) * 14.0, 0, sin(angle) * 9.0)
			experiment._distance = 22.0
			controller._yaw = angle
			return true
	return false
