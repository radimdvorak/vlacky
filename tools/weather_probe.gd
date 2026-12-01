extends SceneTree
## Repeatable desktop weather probe; isolated world and temp-only output.
const Main = preload("res://scripts/main.gd")
var world
var results := []
func _initialize(): run.call_deferred()
func run():
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	world.automatic_updates_enabled = false
	root.add_child(world)
	await process_frame
	await process_frame
	world._set_appearance("light")
	world._traffic.set_process(false)
	world._roads.replace([PackedVector2Array([Vector2(100, 390), Vector2(1150, 390)])])
	var curve := Curve2D.new()
	curve.add_point(Vector2(100, 270))
	curve.add_point(Vector2(1150, 270))
	var track := Main.Track.new()
	world._track_layer.add_child(track)
	track.use_curve(curve, false)
	world._tracks.append(track)
	world._refresh_station_stops()
	world._place_train(Vector2(540, 270))
	world._trains[0].set_process(false)
	for y in range(1, 5):
		for x in range(1, 6): world._landscape.cells[Vector2i(x, y)] = "forest"
	world._landscape.invalidate_clearance()
	var fx = world._weather_effects
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for kind in Main.Weather.KINDS:
		world._set_weather(kind)
		fx._process(0.8)
		fx.set_process(false)
		var timings := []
		var calls := []
		var cpu := []
		var gpu := []
		for i in 160:
			var start := Time.get_ticks_usec()
			if kind != "clear": fx._process(1.0 / 60)
			var elapsed := (Time.get_ticks_usec() - start) / 1000.0
			await RenderingServer.frame_post_draw
			if i >= 40:
				timings.append(elapsed)
				calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		results.append({"kind": kind, "samples": timings.size(), "update_ms_mean": mean(timings), "update_ms_max": timings.max(), "draw_calls_mean": mean(calls), "viewport_cpu_ms_mean": mean(cpu), "viewport_gpu_ms_mean": mean(gpu)})
		if kind != "clear": root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("vlacky-weather-" + kind + ".png"))
	world._set_evening(true)
	world._set_weather("rain")
	fx._process(0.8)
	fx.set_process(false)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("vlacky-weather-night.png"))
	world._set_evening(false)
	world._set_weather("fog")
	fx._process(0.8)
	fx.set_process(false)
	world._toolbar.activate(Main.Toolbar.Action.ENVIRONMENT)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("vlacky-weather-menu.png"))
	root.size = Vector2i(320, 360)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("vlacky-weather-narrow.png"))
	var file := FileAccess.open(OS.get_environment("TEMP").path_join("vlacky-weather-performance.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(results, "  "))
	file.close()
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.1).timeout
	world.free()
	quit()
func mean(values: Array) -> float:
	var sum := 0.0
	for value in values: sum += value
	return sum / values.size()
