extends SceneTree
## Checks that the resolution variants of the gpu_cost benchmark really render at
## 100 %, 75 % and 50 % of the base picture size, also when a fixed picture
## factor is given (the Android `-PictureFactor`). Needs a window.
##   godot --path . --script res://tools/gpu_cost_check.gd
const Comparison := preload("res://experiments/view3d/comparison.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for fixed in [0.0, 1.0, 0.6]:
		var comparison := Comparison.new()
		comparison.profile = "tablet"
		comparison.profile_label = "gpu_cost"
		comparison.camera_cases = true
		comparison.render_cost_cases = true
		comparison.gpu_cost_cases = true
		comparison.gpu_cost_variants = ["base", "res_75", "res_50"]
		comparison.game_ui = true
		comparison.measure_seconds = 1.0
		comparison.fixed_render_factor = fixed
		root.add_child(comparison)
		var report: Dictionary = await comparison.run()
		var window := Vector2(root.get_visible_rect().size)
		# Base factor: the fixed one, else the benchmark default (1.0 on a PC).
		var factor: float = fixed if fixed > 0.0 else 1.0
		var sizes := {}
		for result in report.get("results", []):
			var variant: String = result.mode.trim_prefix("rc_").trim_suffix("_1").trim_suffix("_2")
			var size := Vector2i(result.viewport_3d[0], result.viewport_3d[1])
			var multiplier: float = {"base": 1.0, "res_75": 0.75, "res_50": 0.5}[variant]
			var expected := Vector2i(maxi(2, roundi(window.x * factor * multiplier)), maxi(2, roundi(window.y * factor * multiplier)))
			sizes[variant] = size
			var ok: bool = size == expected and (fixed == 0.0 or result.msaa == Viewport.MSAA_DISABLED)
			print("GPU_VARIANT fixed=%s %s viewport=%s expected=%s msaa=%s %s" % [fixed, result.mode, size, expected, result.msaa, "ok" if ok else "FAIL"])
			if not ok: failures += 1
		if sizes.size() != 3: failures += 1
		comparison.queue_free()
		await process_frame
	print("GPU_VARIANT_CHECK failures=%d" % failures)
	quit(1 if failures > 0 else 0)
