extends SceneTree
## Which scripts spend the per-frame `_process` time of a populated world: every
## node that processes is called by hand with a fixed frame length and timed, the
## cost summed per script. Rough proportions of the main update on the PC; the
## absolute times differ from a tablet.
##   godot --headless --path . --script res://tools/process_cost_probe.gd -- --fixture=stress --frames=300
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")

var _world: Main


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var fixture := "stress"
	var frames := 300
	var delta := 0.033
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="): fixture = arg.trim_prefix("--fixture=")
		elif arg.begins_with("--frames="): frames = int(arg.trim_prefix("--frames="))
	_world = await Support.fresh_world(self, null)
	Fixtures.populate(_world, fixture)
	var nodes: Array = []
	_collect(_world, nodes)
	for node in nodes: node.set_process(false)
	for _warm in 30:
		for node in nodes:
			if is_instance_valid(node): node._process(delta)
	var total := {}
	var count := {}
	var all := 0.0
	for _frame in frames:
		for node in nodes:
			if not is_instance_valid(node) or not node.has_method("_process"): continue
			var started := Time.get_ticks_usec()
			node._process(delta)
			var spent := float(Time.get_ticks_usec() - started)
			var key: String = node.get_script().resource_path.get_file()
			total[key] = total.get(key, 0.0) + spent
			count[key] = count.get(key, 0) + 1
			all += spent
		await process_frame
	var keys: Array = total.keys()
	keys.sort_custom(func(a, b): return total[a] > total[b])
	print("PROCESS_TOTAL ms/frame %.2f over %d nodes" % [all / frames / 1000.0, nodes.size()])
	for key in keys: print("PROCESS %-28s %6.3f ms/frame  %5.1f calls/frame" % [key, total[key] / frames / 1000.0, float(count[key]) / frames])
	quit()


func _collect(node: Node, out: Array) -> void:
	if node.get_script() != null and node.is_processing() and node.has_method("_process"): out.append(node)
	for child in node.get_children(): _collect(child, out)
