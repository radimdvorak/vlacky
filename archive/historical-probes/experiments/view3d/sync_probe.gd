extends SceneTree
## Times the per-frame 3D vehicle sync in the stress world with moving traffic.
const Experiment := preload("res://experiments/view3d/experiment.gd")
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var experiment := Experiment.new()
	experiment.manual_simulation = true
	experiment.fixture_name = "stress"
	root.add_child(experiment)
	for i in 120:
		await process_frame
		if experiment.ready_for_play: break
	experiment.set_mode(1)
	var view = experiment.view
	var state = experiment.state
	var t := {"read_vehicles": 0, "read_payloads": 0, "read_switches": 0, "sync": 0}
	var world = experiment.world
	for i in 200:
		for train in world._trains: train._process(1.0 / 60)
		world._traffic.step(1.0 / 60)
		var a := Time.get_ticks_usec()
		state.read_vehicles()
		var b := Time.get_ticks_usec()
		state.read_payloads()
		var c := Time.get_ticks_usec()
		state.read_switches()
		var d := Time.get_ticks_usec()
		view.sync()
		var e := Time.get_ticks_usec()
		t.read_vehicles += b - a
		t.read_payloads += c - b
		t.read_switches += d - c
		t.sync += e - d
	for k in t: print("SYNC %s %.3f ms" % [k, t[k] / 200000.0])
	print("SYNC payloads=", state.read_payloads().size(), " vehicles=", state.read_vehicles().size())
	quit()
