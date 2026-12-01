extends SceneTree
## PC entry for experiments/view3d/surface_flicker.gd. Saves the pictures and the
## metrics, so the same runner the tablet uses can be checked without a device.
##   godot --path . --script res://tools/surface_flicker_runner.gd -- --out=C:/temp/flicker [--surface-world=...]
const SurfaceFlicker := preload("res://experiments/view3d/surface_flicker.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := ""
	var world := ""
	var demo_only := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out_dir = arg.trim_prefix("--out=")
		# Not --world: the experiment reads that argument itself and would replace the demo.
		if arg.begins_with("--surface-world="): world = arg.trim_prefix("--surface-world=")
		if arg == "--demo": demo_only = true
	var runner = SurfaceFlicker.new()
	runner.out_dir = out_dir
	runner.world_path = world
	runner.include_large = not world.is_empty() and not demo_only
	runner.include_demo = true
	root.add_child(runner)
	var report: Dictionary = await runner.run()
	var json := JSON.stringify(report, "\t")
	if not out_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(out_dir)
		var file := FileAccess.open(out_dir.path_join("surface-flicker.json"), FileAccess.WRITE)
		if file != null: file.store_string(json)
	print("SURFACE_REPORT ", JSON.stringify({"results": report.results.size(), "largest_water_distance": report.largest_water_distance, "factors": report.factors.size()}))
	quit(0)
