extends SceneTree
## Real game pictures of the ballast under the sleepers: SurfaceDetails.gravel_style 0 (the fine
## texture of before) and 1 (coarse, irregular stones with soft blotches), with the same
## cameras and light, in summer, autumn and winter. A bed seen from close up, from the usual
## near view, from above, at the sharpest bend, at a switch and beside a lamp. Needs a window.
##   godot --path . --script res://tools/gravel_capture.gd -- --world=<world.json> --out=C:/temp/gravel
## Optional: --railside-style=0, --seasons=summer,winter, --styles=0,1.
const Experiment := preload("res://experiments/view3d/experiment.gd")
const SurfaceDetails := preload("res://scripts/view3d/surface_details.gd")
const Railside := preload("res://scripts/railside.gd")

var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await create_timer(0.4).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


## Trains and cars would hide the bed in the ramp and bridge pictures.
func _hide_vehicles(view) -> void:
	for id in view.models.keys():
		if is_instance_valid(view.models[id]): view.models[id].visible = false
	for id in view.payloads.keys():
		if is_instance_valid(view.payloads[id]): view.payloads[id].visible = false


## The sharpest ground-level bend to either side, an S-curve, a switch, a bridge ramp and
## deck, a closed loop and the first lamp on a track. Each value is [position, yaw].
func _special_places(view, geometry) -> Dictionary:
	var places := {}
	var sharpest := 0.0
	var left := 0.0
	var right := 0.0
	var left_at := Vector2.ZERO
	var right_at := Vector2.ZERO
	var s_at := Vector2.ZERO
	var loop: Array = []
	var ramp: Array = []
	var bridge: Array = []
	for track in geometry.tracks:
		var length: float = track.length()
		if track.closed and loop.is_empty():
			for share in [0.18, 0.38, 0.58, 0.78]:
				var candidate: Vector2 = track.sample(length * share).origin
				if view.infrastructure.rail_height(track.id, length * share) < 0.01:
					loop = [candidate, track.sample(length * share).get_rotation() + 1.2]
					break
		var offset := 40.0
		var last_sign := 0
		var last_at := Vector2.ZERO
		while offset < length - 40.0:
			var before: Vector2 = track.sample(offset - 12.0).origin
			var here: Vector2 = track.sample(offset).origin
			var after: Vector2 = track.sample(offset + 12.0).origin
			var cross := (here - before).cross(after - here)
			var bend := absf((here - before).angle_to(after - here))
			var height: float = view.infrastructure.rail_height(track.id, offset)
			if height < 0.01:
				if cross > left:
					left = cross
					left_at = here
				if cross < right:
					right = cross
					right_at = here
				if bend > sharpest:
					sharpest = bend
					places["bend"] = [here, track.sample(offset).get_rotation() + 0.8]
				var sign := 0 if absf(cross) < 0.02 else (1 if cross > 0.0 else -1)
				if sign != 0:
					if s_at == Vector2.ZERO and last_sign != 0 and sign != last_sign and last_at.distance_to(here) < 90.0:
						s_at = (last_at + here) * 0.5
					last_sign = sign
					last_at = here
			else:
				if ramp.is_empty() and height >= 0.02 and height <= 0.12 and offset > 40.0:
					ramp = [here, -track.sample(offset).get_rotation()]
				if bridge.is_empty() and height >= 0.25:
					bridge = [here, -track.sample(offset).get_rotation()]
			offset += 12.0
	if left_at != Vector2.ZERO: places["left"] = [left_at, 0.8]
	if right_at != Vector2.ZERO: places["right"] = [right_at, 0.8]
	if s_at != Vector2.ZERO: places["s"] = [s_at, 0.8]
	if not loop.is_empty(): places["loop"] = loop
	if not ramp.is_empty(): places["ramp"] = ramp
	if not bridge.is_empty(): places["bridge"] = bridge
	if not geometry.switches.is_empty(): places["switch"] = [geometry.switches[0].position, 0.7]
	for feature in geometry.features:
		if feature.kind == "bridge" and bridge.is_empty():
			places["bridge"] = [feature.transform.origin, 0.8]
		if feature.kind == "lamp":
			# Look at the bed beside the lamp, not at the post alone: the texture repeat
			# bug only showed on a bed that a lamp material had been copied for.
			var lamp: Vector2 = feature.transform.origin
			var best := INF
			var nearest := lamp
			for track in geometry.tracks:
				var offset := 0.0
				while offset <= track.length():
					var point: Vector2 = track.sample(offset).origin
					var distance := point.distance_to(lamp)
					if distance < best:
						best = distance
						nearest = point
					offset += 24.0
			places["lamp"] = [nearest, 0.8]
			break
	return places


func _run() -> void:
	var railside_style := Railside.style
	var seasons: Array = ["summer", "autumn", "winter"]
	var styles: Array = [0, 1]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
		elif arg.begins_with("--railside-style="): railside_style = int(arg.trim_prefix("--railside-style="))
		elif arg.begins_with("--seasons="): seasons = Array(arg.trim_prefix("--seasons=").split(","))
		elif arg.begins_with("--styles="): styles = Array(arg.trim_prefix("--styles=").split(",")).map(func(value): return int(value))
	Railside.style = railside_style
	DirAccess.make_dir_recursive_absolute(_out)
	var experiment := Experiment.new()
	root.add_child(experiment)
	for i in 240:
		await process_frame
		if experiment.ready_for_play: break
	var world = experiment.world
	var view = experiment.view
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	world.set_simulation_paused(true)
	view.painted_shadows = true
	view.model_lod_enabled = true
	# The textured bed is what a tablet draws (distance details); the desktop default is not.
	view.distance_details = true
	view.textured_details = true
	_hide_vehicles(view)
	var geometry = view.scenery.geometry
	var longest = null
	for track in geometry.tracks:
		if longest == null or track.length() > longest.length(): longest = track
	var at: Transform2D = longest.sample(longest.length() * 0.3)
	var special := _special_places(view, geometry)
	var views := [["high", at.origin, 14.0, 0.5], ["near", at.origin, 5.0, 0.9], ["close", at.origin, 2.6, 1.6], ["low", at.origin, 1.8, 2.4]]
	var distances := {"bend": 2.2, "left": 2.0, "right": 2.0, "s": 2.6, "switch": 2.2, "ramp": 2.4, "bridge": 2.8, "loop": 3.2, "lamp": 2.2}
	for name in special:
		views.append([name, special[name][0], distances.get(name, 2.4), special[name][1]])
	for style in styles:
		SurfaceDetails.gravel_style = style
		for season in seasons:
			world._set_season(season)
			await process_frame
			await process_frame
			view.rebuild(world.world_state)
			while view.build_running: await process_frame
			await create_timer(0.8).timeout
			_hide_vehicles(view)
			var textures := {}
			for node in view.static_root.find_children("*", "MeshInstance3D", true, false):
				var found = node.get_active_material(0) if node.mesh != null and node.mesh.get_surface_count() > 0 else null
				if found is StandardMaterial3D and found.albedo_texture != null:
					var path: String = found.albedo_texture.resource_path
					textures[path] = textures.get(path, 0) + 1
					if path.contains("ballast"):
						var arrays: Array = node.mesh.surface_get_arrays(0)
						var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
						var lo := Vector2(INF, INF)
						var hi := Vector2(-INF, -INF)
						for uv in uvs:
							lo = lo.min(uv)
							hi = hi.max(uv)
						print("BED uv ", lo, " .. ", hi, " vertices ", uvs.size(), " aabb ", node.mesh.get_aabb(), " filter ", found.texture_filter, " repeat ", found.texture_repeat, " albedo ", found.albedo_color)
			print("GRAVEL style=%d season=%s textures=%s places=%s" % [style, season, textures, special.keys()])
			experiment.set_mode(1)
			for v in views:
				experiment.controller._focus = Experiment.View.point(v[1])
				experiment.controller._distance = v[2]
				experiment.controller._yaw = v[3]
				experiment.controller._update_camera(0)
				view.model_lod.update(root.get_visible_rect().size.y, true)
				print("GRAVEL_SHOT style=%d season=%s view=%s" % [style, season, v[0]])
				await _shot("g%d_%s_%s" % [style, season, v[0]])
	quit()
