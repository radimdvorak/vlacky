extends SceneTree
## Tick cost of the railway signal evaluator alone: `step(0.1)` over
## 300 ticks in a large world (a big loop, roads, signals and trains
## parked in place), for the setups 16 signals / 5 trains,
## 5 signals / 5 trains and 5 signals / 3 trains. Prints median and
## P95 of one step in microseconds. Run headless:
## godot --headless --path . --script res://tools/train_signals_perf.gd
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
var _world


func _initialize() -> void:
	_run.call_deferred()


func _direct_track(points: Array, closed: bool) -> Main.Track:
	var track := Main.Track.new()
	_world._track_layer.add_child(track)
	var packed := PackedVector2Array()
	for point in points: packed.append(point)
	track.points = packed
	track.finalize(closed)
	_world._tracks.append(track)
	return track


func _setup(signal_count: int, train_count: int) -> void:
	_world = await Support.fresh_world(self, null)
	var points: Array = []
	for i in 49:
		points.append(Vector2(900, 500) + Vector2(cos(TAU * float(i) / 48.0) * 850.0, sin(TAU * float(i) / 48.0) * 450.0))
	var loop := _direct_track(points, true)
	_world._refresh_station_stops()
	_world._roads.replace([PackedVector2Array([Vector2(1400, 100), Vector2(1400, 900)]), PackedVector2Array([Vector2(300, 200), Vector2(1500, 200)])])
	var placed := 0
	for i in signal_count:
		var offset: float = loop.length() * (float(i) + 0.5) / float(signal_count)
		var centre: Vector2 = loop.curve.sample_baked(offset)
		var tangent: Vector2 = loop.curve.sample_baked_with_rotation(offset).x.normalized()
		tangent = tangent if i % 2 == 0 else -tangent
		if bool(_world._rail_signals.place(centre + Vector2(-tangent.y, tangent.x) * 44.0).changed): placed += 1
	for i in train_count:
		var train := Main.Train.new()
		train.network = _world._network
		train.setup(loop, Color("c73e2e"), 2)
		_world._train_layer.add_child(train)
		_world._trains.append(train)
		train.set_process(false)
		train.park_at(loop.length() * (float(i) + 0.2) / float(train_count))
		train._dir = 1.0 if i % 2 == 0 else -1.0
		train.set_stopped(false)
	_world._rail_signals.evaluate_now()
	print("PERF signals=", placed, " resolved=", _world.world_state.rail_signal_marks.size(), " trains=", train_count)


func _measure(label: String) -> void:
	for i in 30: _world._rail_signals.step(0.1)
	var samples: Array = []
	for tick_i in 300:
		var start := Time.get_ticks_usec()
		_world._rail_signals.step(0.1)
		samples.append(Time.get_ticks_usec() - start)
	samples.sort()
	var median: int = samples[samples.size() / 2]
	var p95: int = samples[int(samples.size() * 0.95)]
	print("PERF ", label, " median_us=", median, " p95_us=", p95, " max_us=", samples[-1])


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await _setup(20, 5)
	_measure("signals=16ish trains=5")
	await Support.dispose_world(self, _world)
	await _setup(5, 5)
	_measure("signals=5 trains=5")
	await Support.dispose_world(self, _world)
	await _setup(5, 3)
	_measure("signals=5 trains=3")
	await Support.dispose_world(self, _world)
	quit(0)
