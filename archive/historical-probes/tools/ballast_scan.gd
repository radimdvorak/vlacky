extends SceneTree
## Prints the track shapes of a world so that ballast captures can pick sharp left and
## right bends, an S-curve, a switch, a bridge ramp and a closed loop.
##   godot --headless --path . --script res://tools/ballast_scan.gd -- --world=<world.json>
const Experiment := preload("res://experiments/view3d/experiment.gd")


func _initialize() -> void:
	_run.call_deferred()


func _bend(track, offset: float) -> float:
	var before: Vector2 = track.sample(offset - 12.0).origin
	var here: Vector2 = track.sample(offset).origin
	var after: Vector2 = track.sample(offset + 12.0).origin
	return (here - before).cross(after - here)


func _run() -> void:
	var experiment := Experiment.new()
	root.add_child(experiment)
	for i in 240:
		await process_frame
		if experiment.ready_for_play: break
	var view = experiment.view
	var geometry = view.scenery.geometry
	print("tracks=%d switches=%d" % [geometry.tracks.size(), geometry.switches.size()])
	for track in geometry.tracks:
		print("TRACK id=%d length=%.1f closed=%s" % [track.id, track.length(), str(track.closed)])
		var best_left := 0.0
		var best_right := 0.0
		var left_at := Vector2.ZERO
		var right_at := Vector2.ZERO
		var flips: Array = []
		var last_sign := 0
		var last_at := Vector2.ZERO
		var offset := 40.0
		while offset < track.length() - 40.0:
			var bend := _bend(track, offset)
			if bend > best_left:
				best_left = bend
				left_at = track.sample(offset).origin
			if bend < best_right:
				best_right = bend
				right_at = track.sample(offset).origin
			var sign := 0 if absf(bend) < 0.02 else (1 if bend > 0.0 else -1)
			if sign != 0:
				if last_sign != 0 and sign != last_sign and last_at.distance_to(track.sample(offset).origin) < 300.0:
					flips.append(track.sample(offset).origin)
				last_sign = sign
				last_at = track.sample(offset).origin
			offset += 12.0
		print("  left=%.4f at %s right=%.4f at %s flips=%d %s" % [best_left, left_at, best_right, right_at, flips.size(), flips.slice(0, 5)])
		var ramp := -1.0
		offset = 0.0
		while offset < track.length():
			var h: float = view.infrastructure.rail_height(track.id, offset)
			if h > 0.06:
				ramp = offset
				break
			offset += 6.0
		if ramp >= 0.0:
			print("  raised at %.1f height=%.3f" % [ramp, view.infrastructure.rail_height(track.id, ramp)])
	for switch in geometry.switches:
		print("SWITCH id=%s at %s" % [switch.id, switch.position])
	for feature in geometry.features:
		if feature.kind in ["bridge", "lamp"]:
			print("FEATURE %s at %s track=%s" % [feature.kind, feature.transform.origin, feature.get("track_id")])
	quit()
