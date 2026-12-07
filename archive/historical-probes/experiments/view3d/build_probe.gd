extends SceneTree
## Times 3D preparation on a larger fixture: first entry, re-entry without
## edits and a rebuild after an edit, with per-phase milliseconds.
const Experiment := preload("res://experiments/view3d/experiment.gd")

var fixture := "stress"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="): fixture = arg.trim_prefix("--fixture=")
	_run.call_deferred()


func _run() -> void:
	var experiment := Experiment.new()
	experiment.manual_simulation = true
	experiment.fixture_name = fixture
	root.add_child(experiment)
	for i in 120:
		await process_frame
		if experiment.ready_for_play: break
	if not experiment.ready_for_play:
		push_error("Experiment did not become ready")
		quit(1)
		return
	var view = experiment.view
	var entries: Array = []
	for label in ["first", "again", "again"]:
		var builds: int = view.geometry_builds
		var started := Time.get_ticks_usec()
		experiment.set_mode(1)
		var enter_ms := (Time.get_ticks_usec() - started) / 1000.0
		entries.append({"case": label, "enter_ms": enter_ms, "rebuilt": view.geometry_builds != builds, "phases": view.build_phases.duplicate() if view.geometry_builds != builds else {}})
		await process_frame
		experiment.set_mode(0)
		await process_frame
	# A notification alone (horn, history) must not rebuild; a real edit must.
	experiment.world.world_state.notify_edited()
	var builds: int = view.geometry_builds
	var started := Time.get_ticks_usec()
	experiment.set_mode(1)
	entries.append({"case": "notified_only", "enter_ms": (Time.get_ticks_usec() - started) / 1000.0, "rebuilt": view.geometry_builds != builds})
	experiment.set_mode(0)
	experiment.world.world_state.landscape_cells[Vector2i(60, 60)] = "forest"
	experiment.world.world_state.notify_edited()
	builds = view.geometry_builds
	started = Time.get_ticks_usec()
	experiment.set_mode(1)
	entries.append({"case": "after_edit", "enter_ms": (Time.get_ticks_usec() - started) / 1000.0, "rebuilt": view.geometry_builds != builds, "phases": view.build_phases.duplicate()})
	for entry in entries: print("BUILD_PROBE ", JSON.stringify(entry))
	for player in experiment.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	experiment.queue_free()
	await process_frame
	quit()
