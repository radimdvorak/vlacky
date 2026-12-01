extends SceneTree
## Real-renderer 2D draw-call breakdown of the larger fixture: hides one
## layer at a time and reports how many calls and how much CPU time it adds.
const Fixture := preload("res://tools/simulation_fixture.gd")

var fixture := "stress"
var capture := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="): fixture = arg.trim_prefix("--fixture=")
		elif arg.begins_with("--capture="): capture = arg.trim_prefix("--capture=")
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	world.record_object_history = false
	root.add_child(world)
	await process_frame
	await process_frame
	Fixture.populate(world, fixture)
	world.set_simulation_paused(true)
	# Whole fixture in view; the camera anchors at its top-left corner.
	var fit := minf(root.size.x / 2600.0, root.size.y / 1830.0)
	world._camera.zoom = Vector2.ONE * fit
	world._camera.position = Vector2(1248, 864) - Vector2(root.size) / fit * 0.5
	world._camera.force_update_scroll()
	for i in 30: await process_frame
	if capture != "":
		# Close-up of a curve, a road bridge over a stream and a level crossing.
		world._camera.position = Vector2(1100, 330)
		world._camera.zoom = Vector2.ONE * 1.6
		world._camera.force_update_scroll()
		for i in 10: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
		for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
		quit()
		return
	var base := await _measure()
	print("DRAW_PROBE ", JSON.stringify({"layer": "all", "calls": base.calls, "items": base.items, "cpu_ms": base.cpu}))
	var layers: Dictionary = {}
	for child in world.get_children():
		if child is CanvasItem and child.visible: layers["%s#%s" % [child.get_script().resource_path.get_file() if child.get_script() else child.get_class(), child.get_index()]] = child
	for feature in world._features: layers["features:" + feature.kind] = null
	for child in world.get_children():
		if child is CanvasLayer: layers["layer:%s#%s" % [child.get_script().resource_path.get_file() if child.get_script() else child.get_class(), child.get_index()]] = child
	layers["static:landscape+streams+roads+tracks"] = [world._landscape, world._streams, world._roads] + world._tracks
	for name in layers:
		var hidden: Array = []
		if name.begins_with("features:"):
			var kind: String = name.trim_prefix("features:")
			for feature in world._features:
				if feature.kind == kind and feature.visible: hidden.append(feature)
		elif layers[name] is Array: hidden.append_array(layers[name])
		else: hidden.append(layers[name])
		for node in hidden: node.visible = false
		var without := await _measure()
		for node in hidden: node.visible = true
		var saved: float = base.calls - without.calls
		if absf(saved) >= 5: print("DRAW_PROBE ", JSON.stringify({"layer": name, "nodes": hidden.size(), "calls": saved, "items": base.items - without.items, "cpu_ms": snappedf(base.cpu - without.cpu, 0.01)}))
	for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	quit()


func _measure() -> Dictionary:
	for i in 5: await process_frame
	var calls := 0.0
	var items := 0.0
	var cpu := 0.0
	for i in 20:
		await RenderingServer.frame_post_draw
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		items += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		cpu += RenderingServer.get_frame_setup_time_cpu()
	return {"calls": calls / 20, "items": items / 20, "cpu": cpu / 20}
