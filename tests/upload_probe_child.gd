extends SceneTree
## Child process of the probe profile check (advanced_play_test.gd, _upload_probe_profile). Its user:// is a
## throwaway folder that the parent filled with fake game upload files; the probe must read or send none of them.
const UploadProbe := preload("res://tools/upload_probe.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game_queue := "user://upload_queue"
	var game_bodies: Array = []
	for name in DirAccess.get_files_at(game_queue):
		game_bodies.append(FileAccess.get_file_as_string(game_queue.path_join(name)))
	var bodies: Array = []
	var probe := UploadProbe.new()
	probe.transport = func(url: String, headers: PackedStringArray, body: String, gate: Callable) -> Dictionary:
		if gate.call(func() -> Error: return OK) == ERR_UNAVAILABLE: return {"status": -2}
		bodies.append(body)
		return {"status": 201, "retry_after": 0}
	var results: Array = []
	probe.finished.connect(func(ok: bool) -> void: results.append(ok))
	root.add_child(probe)
	var frames := 0
	while results.is_empty() and frames < 1200:
		await process_frame
		frames += 1
	var sent_game_bodies := 0
	for body in bodies:
		if game_bodies.has(body): sent_game_bodies += 1
	var ok: bool = results == [true]
	# One structured line: paths may contain spaces, so the parent reads this as JSON, never as text fields.
	print("UPLOAD_PROBE_CHILD_JSON " + JSON.stringify({"ok": ok, "user_dir": OS.get_user_data_dir(), "game_files": game_bodies.size(), "sent": bodies.size(), "game_sent": sent_game_bodies}))
	quit(0 if ok else 1)
