extends SceneTree
## Tick cost of the railway signal evaluator in a large world: a big
## loop with 20 signals and 5 trains, measured over 300 ticks (30
## simulated seconds) of `RailSignals.step`. Trains are stepped too so
## routes and holds stay realistic. Prints average/max tick time.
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


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_world = await Support.fresh_world(self, null)
	var points: Array = []
	for i in 49:
		points.append(Vector2(900, 500) + Vector2(cos(TAU * float(i) / 48.0) * 850.0, sin(TAU * float(i) / 48.0) * 450.0))
	var loop := _direct_track(points, true)
	_world._refresh_station_stops()
	_world._roads.replace([PackedVector2Array([Vector2(1400, 100), Vector2(1400, 900)]), PackedVector2Array([Vector2(300, 200), Vector2(1500, 200)])])
	var placed := 0
	for i in 20:
		var offset: float = loop.length() * (float(i) + 0.5) / 20.0
		var centre: Vector2 = loop.curve.sample_baked(offset)
		var tangent: Vector2 = loop.curve.sample_baked_with_rotation(offset).x.normalized()
		tangent = tangent if i % 2 == 0 else -tangent
		if bool(_world._rail_signals.place(centre + Vector2(-tangent.y, tangent.x) * 44.0).changed): placed += 1
	var trains: Array = []
	for i in 5:
		var train := Main.Train.new()
		train.network = _world._network
		train.setup(loop, Color("c73e2e"), 2)
		_world._train_layer.add_child(train)
		_world._trains.append(train)
		train.set_process(false)
		train.park_at(loop.length() * (float(i) + 0.2) / 5.0)
		train._dir = 1.0 if i % 2 == 0 else -1.0
		train.set_stopped(false)
		trains.append(train)
	_world._rail_signals.evaluate_now()
	print("PERF signals=", placed, " resolved=", _world.world_state.rail_signal_marks.size(), " trains=", trains.size())
	var ticks := 300
	var total_us := 0
	var max_us := 0
	for tick_i in ticks:
		var start := Time.get_ticks_usec()
		for train in trains: train._process(0.1)
		_world._rail_signals.step(0.1)
		var took := Time.get_ticks_usec() - start
		total_us += took
		max_us = maxi(max_us, took)
	print("PERF ticks=", ticks, " avg_us=", total_us / ticks, " max_us=", max_us, " trains_held=", trains.count(true))
	await Support.dispose_world(self, _world)
	quit(0)
