extends SceneTree
## Actual PC rendering and traffic; writes only an explicitly supplied temp report.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	root.size = Vector2i(1280,720)
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	if output.is_empty():
		push_error("Pass --output=<temporary results.json>")
		quit(1)
		return
	var comparison = preload("res://experiments/view3d/comparison.gd").new()
	comparison.fixture = "regular"
	comparison.profile_label = "gameplay_forest"
	comparison.game_ui = true
	comparison.measure_seconds = 12
	root.add_child(comparison)
	var results: Dictionary = await comparison.run()
	if results.is_empty():
		quit(1)
		return
	var file := FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"\t"))
	file.close()
	print("FOREST_BENCHMARK_DONE ",output)
	quit()
