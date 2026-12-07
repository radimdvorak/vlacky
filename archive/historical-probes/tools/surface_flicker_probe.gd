extends SceneTree
## Reproduces the flicker of water and field surfaces in the 3D overview and compares
## variants that isolate one cause at a time (depth precision, water gloss, layer heights,
## furrows and crop rows). Needs a window.
##   godot --path . --script res://tools/surface_flicker_probe.gd -- --out=C:/temp/flicker
##
## For every pose and distance it saves a picture and measures two numbers inside the
## surface's screen rectangle:
##   pair    - share of pixels that jump between two camera distances 0.35 apart; a flat
##             surface should barely change, z-fighting flips large patches.
##   speckle - share of pixels that differ from both horizontal neighbours in one frame;
##             a flat surface has almost none, z-fighting and aliased furrows have many.
const Experiment := preload("res://experiments/view3d/experiment.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")

var _out := ""
var _poses: PackedStringArray = ["lake", "field"]
var _distances: Array = [30.0, 55.0, 80.0, 100.0, 130.0, 150.0]
var _variants: PackedStringArray = ["base"]
var _repeat_check := true
var _seasons: PackedStringArray = []
## Diagnostics may pin the near plane; -1 keeps the game's own choice for the mode.
var _forced_near := -1.0


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String, view) -> Image:
	await create_timer(0.3).timeout
	for i in 2: await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = view.camera.get_viewport().get_texture().get_image()
	if not _out.is_empty(): image.save_png(_out.path_join(name + ".png"))
	return image


func _set_pose(experiment, at: Vector2, distance: float) -> void:
	experiment.controller._focus = Experiment.View.point(at)
	experiment.controller._distance = distance
	experiment.controller._yaw = 0.35
	experiment.controller._update_camera(0)
	if _forced_near > 0.0: experiment.view.camera.near = _forced_near


## Screen rectangle around a map area, a little wider than the area itself.
func _rect(view, centre: Vector2, radius: float) -> Rect2i:
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for i in 8:
		var angle := TAU * i / 8.0
		var point := centre + Vector2(cos(angle), sin(angle)) * radius
		var screen: Vector2 = view.camera.unproject_position(Experiment.View.point(point, 0.0))
		low = low.min(screen)
		high = high.max(screen)
	var area := Rect2i(Vector2i(low.floor()), Vector2i((high - low).ceil()))
	return area.intersection(Rect2i(Vector2i.ZERO, view.camera.get_viewport().size))


## Share of sampled pixels that changed between two frames inside `area`.
static func pair_difference(a: Image, b: Image, area: Rect2i, threshold := 10) -> float:
	var changed := 0
	var seen := 0
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x, area.end.x, 2):
			var one := a.get_pixel(x, y)
			var two := b.get_pixel(x, y)
			var delta: float = maxf(maxf(absf(one.r - two.r), absf(one.g - two.g)), absf(one.b - two.b)) * 255.0
			seen += 1
			if delta > threshold: changed += 1
	return float(changed) / maxf(1, seen)


## Share of sampled pixels that differ from both horizontal neighbours: flat paint is
## smooth, z-fighting and sub-pixel stripes are not.
static func speckle(image: Image, area: Rect2i, threshold := 10) -> float:
	var busy := 0
	var seen := 0
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x + 1, area.end.x - 1, 2):
			var centre := image.get_pixel(x, y)
			var left := image.get_pixel(x - 1, y)
			var right := image.get_pixel(x + 1, y)
			var dl: float = maxf(maxf(absf(centre.r - left.r), absf(centre.g - left.g)), absf(centre.b - left.b)) * 255.0
			var dr: float = maxf(maxf(absf(centre.r - right.r), absf(centre.g - right.g)), absf(centre.b - right.b)) * 255.0
			seen += 1
			if dl > threshold and dr > threshold: busy += 1
	return float(busy) / maxf(1, seen)


func _water_nodes(view) -> Array:
	var found: Array = []
	for node in view.static_root.find_children("*", "MeshInstance3D", true, false):
		var material: Material = node.material_override
		if material is StandardMaterial3D and is_equal_approx(material.roughness, 0.32):
			found.append(node)
	return found


## Applies one diagnostic variant; returns true when the world has to be built again.
func _apply(experiment, variant: String) -> bool:
	var view = experiment.view
	match variant:
		"near03": _forced_near = 0.3
		"near05": _forced_near = 0.5
		"near10": _forced_near = 1.0
		"near15": _forced_near = 1.5
		"near30": _forced_near = 3.0
		"near10_no_tile":
			_forced_near = 1.0
			_hide_kind(view, "fieldtile")
		"near10_flat":
			_forced_near = 1.0
			view.options.field_style = 0
			return true
		"fix":
			_forced_near = 1.0
			view.options.water_layer_heights = [-0.001, 0.015, 0.035]
			return true
		"old":
			_forced_near = 0.05
			view.options.water_layer_heights = [-0.001, 0.0005, 0.002]
			return true
		"gap10":
			_forced_near = 0.05
			view.options.water_layer_heights = [-0.001, 0.009, 0.019]
			return true
		"near05_old_gap":
			_forced_near = 0.5
			view.options.water_layer_heights = [-0.001, 0.0005, 0.002]
			return true
		"no_gloss":
			for node in _water_nodes(view):
				var material: StandardMaterial3D = node.material_override.duplicate()
				material.roughness = 1.0
				material.metallic_specular = 0.0
				node.material_override = material
		"no_water":
			for node in _water_nodes(view): _hide(node)
		"no_slab": _hide_kind(view, "slab")
		"no_fieldtile": _hide_kind(view, "fieldtile")
		"water20":
			view.options.water_layer_heights = [-0.001, 0.015, 0.035]
			return true
		"water40":
			view.options.water_layer_heights = [-0.001, 0.03, 0.07]
			return true
		"flat_field":
			view.options.field_style = 0
			return true
	return false


func _hide(node) -> void:
	node.visible = false
	node.set_meta("surface_probe_hidden", true)


func _hide_kind(view, kind: String) -> void:
	var meshes: Array = [view.scenery._mesh(kind)]
	for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if node.multimesh != null and node.multimesh.mesh in meshes: _hide(node)


func _restore(view, variant: String) -> void:
	_forced_near = -1.0
	view.camera.near = 0.5
	view.options.water_layer_heights = RenderOptions.DEFAULT_WATER_LAYER_HEIGHTS.duplicate()
	view.options.field_style = RenderOptions.DEFAULT_FIELD_STYLE
	for node in view.static_root.find_children("*", "MeshInstance3D", true, false):
		var material: Material = node.material_override
		if material is StandardMaterial3D and is_equal_approx(material.metallic_specular, 0.0) and is_equal_approx(material.roughness, 1.0):
			node.material_override = view.water_material(material.albedo_color)
	for root_node in [view.static_root]:
		for node in root_node.find_children("*", "Node3D", true, false):
			if node.get_meta("surface_probe_hidden", false):
				node.visible = true
				node.remove_meta("surface_probe_hidden")

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
		if arg.begins_with("--poses="): _poses = arg.trim_prefix("--poses=").split(",")
		if arg.begins_with("--distances="): _distances = Array(arg.trim_prefix("--distances=").split(",")).map(func(v): return float(v))
		if arg.begins_with("--variants="): _variants = arg.trim_prefix("--variants=").split(",")
		if arg.begins_with("--seasons="): _seasons = arg.trim_prefix("--seasons=").split(",")
	if not _out.is_empty(): DirAccess.make_dir_recursive_absolute(_out)
	var experiment := Experiment.new()
	# Production look: model LOD and the shared foliage on, like the game on a tablet.
	experiment.render_profile = ""
	root.add_child(experiment)
	for i in 240:
		await process_frame
		if experiment.ready_for_play: break
	var world = experiment.world
	var view = experiment.view
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	world.set_simulation_paused(true)
	# The probe sets the camera and the near plane itself; the experiment's own process
	# would call _update_camera every frame and overwrite a diagnostic near plane.
	# A fixed picture size, so two variants compare the same pixels.
	experiment.controller.render_factor = 1.0
	experiment.set_process(false)
	experiment.set_mode(1)
	view.model_lod_enabled = true
	view.model_lod.update(root.get_visible_rect().size.y, true)
	var state = world.world_state
	var lake_at: Vector2 = Vector2(626, 683)
	var field_at := Vector2(840, 456)
	if not state.lakes.is_empty():
		var sum := Vector2.ZERO
		for point in state.lakes[0]: sum += point
		lake_at = sum / state.lakes[0].size()
	var field_cells: Array = state.landscape_cells.keys().filter(func(cell): return state.landscape_cells[cell] == "field")
	if not field_cells.is_empty():
		var sum := Vector2.ZERO
		for cell in field_cells: sum += Vector2(cell) * 48.0 + Vector2.ONE * 24.0
		field_at = sum / field_cells.size()
	# An isolated big lake and a dense field block, away from the demo houses and tracks:
	# the demo's own field lies under a farm and its lake under a road bridge, which
	# would hide the flicker behind other edges. In-memory only, nothing is saved.
	if state.lakes.size() < 2:
		var shore := PackedVector2Array()
		for i in 24:
			var angle := TAU * i / 24.0
			shore.append(Vector2(1000, 800) + Vector2(cos(angle) * 190, sin(angle) * 115))
		state.lakes.append(shore)
		for x in range(2, 18):
			for y in range(28, 36): state.landscape_cells[Vector2i(x, y)] = "field"
		world._streams.refresh()
		state.notify_edited()
		await process_frame
		await view.rebuild(world.world_state)
		while view.build_running: await process_frame
		await process_frame
		view.model_lod_enabled = true
		view.model_lod.update(root.get_visible_rect().size.y, true)
		lake_at = Vector2(1000, 800)
		field_at = Vector2(480, 1536)
	print("PROBE renderer=%s/%s adapter=%s viewport=%s lake=%s field=%s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name(), view.camera.get_viewport().size, lake_at, field_at])
	var centres := {"lake": lake_at, "field": field_at}
	var radii := {"lake": 150.0, "field": 200.0}
	var globals: Array = ["water20", "water40", "flat_field", "near10_flat", "fix", "old", "gap10", "near05_old_gap"]
	var built_with_globals := false
	for variant in _variants:
		# Make every variant start from the same world: global variants rebuild, and the
		# first local variant after them rebuilds back to the production settings.
		var is_global := variant in globals
		if is_global or built_with_globals:
			_restore(view, variant)
			_apply(experiment, variant)
			view.scenery._chunk_cache.clear()
			await view.rebuild(world.world_state)
			while view.build_running: await process_frame
			await process_frame
			view.model_lod_enabled = true
			view.model_lod.update(root.get_visible_rect().size.y, true)
			built_with_globals = is_global
		else:
			_apply(experiment, variant)
		for pose in _poses:
			var at: Vector2 = centres[pose]
			for distance in _distances:
				_set_pose(experiment, at, distance)
				var one: Image = await _shot("%s_%s_%d_%s" % [variant, pose, roundi(distance), "a"], view)
				var area := _rect(view, at, radii[pose])
				var pair := 0.0
				_set_pose(experiment, at, distance + 0.35)
				var two: Image = await _shot("%s_%s_%d_%s" % [variant, pose, roundi(distance), "b"], view)
				pair = pair_difference(one, two, area)
				_set_pose(experiment, at, distance)
				var crop: Image = one.get_region(area)
				if not _out.is_empty() and area.size.x > 4:
					crop.resize(area.size.x * 4, area.size.y * 4, Image.INTERPOLATE_NEAREST)
					crop.save_png(_out.path_join("%s_%s_%d_crop.png" % [variant, pose, roundi(distance)]))
				var busy := speckle(one, area)
				print("FLICKER %s %s %d rect=%s pair=%.3f speckle=%.3f near=%.2f" % [variant, pose, roundi(distance), area, pair, busy, view.camera.near])
				if _repeat_check and pose == "lake" and is_equal_approx(distance, 100.0):
					var again: Image = await _shot("%s_%s_%d_%s" % [variant, pose, roundi(distance), "repeat"], view)
					print("FLICKER %s repeat same pose diff=%.6f" % [variant, pair_difference(one, again, area, 0)])
		_restore(view, variant)
	# All four seasons with the shipped layers: the height of a flat layer must not change the look.
	if not _seasons.is_empty():
		_restore(view, "")
		await view.rebuild(world.world_state)
		while view.build_running: await process_frame
		for season in _seasons:
			world._set_season(season)
			await process_frame
			await process_frame
			while view.build_running: await process_frame
			await view.rebuild(world.world_state)
			while view.build_running: await process_frame
			for distance in [12.0, 24.0, 48.0]:
				_set_pose(experiment, centres["lake"], distance)
				await _shot("season_%s_lake_%d" % [season, roundi(distance)], view)
	# Does a larger near plane cut anything in the close landscape view? At distance 6
	# the camera looks at the focus from above and nothing is close to the eye. A change
	# beyond the moving figures would mean clipping; z-fighting is not expected this close.
	for pose in _poses:
		var at: Vector2 = centres[pose]
		_set_pose(experiment, at, 6.0)
		view.camera.near = 0.05
		var reference: Image = await _shot("clip_%s_near005" % pose, view)
		for near in [1.0, 1.5, 3.0]:
			view.camera.near = near
			var candidate: Image = await _shot("clip_%s_near%s" % [pose, str(near).replace(".", "")], view)
			print("CLIP %s near=%.2f diff=%.6f" % [pose, near, pair_difference(reference, candidate, Rect2i(Vector2i.ZERO, reference.get_size()), 0)])
		view.camera.near = 0.05
	print("SURFACE FLICKER COMPLETE")
	quit(0)
