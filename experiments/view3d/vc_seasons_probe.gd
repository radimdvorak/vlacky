extends Node
## V-C diagnostic (benchmark only): season-change preparation measured in the
## real game view on the stress fixture with traffic running. Prints short
## VCSEASON/VCACHE/VCDONE lines for logcat and quits. At the 0.34.0 base the
## dress argument is the legacy Christmas bool (see _dress_for) and the payload
## meta is character_christmas (see _payload_swapped).
const Comparison := preload("res://experiments/view3d/comparison.gd")
const GameplayFixture := preload("res://experiments/view3d/gameplay_fixture.gd")
const Main := preload("res://scripts/main.gd")
const Looks := preload("res://scripts/person_looks.gd")
const Outfits := preload("res://scripts/person_outfits.gd")
const OutfitsEnabled := true

var fixture_name := "stress"
var _vm = null
var _pilot_view = null
var _frames: Array = []  # [time_us, dt_ms, shapes_built]
var _last_t := 0


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var built := -1
	if _vm != null and _vm.model_lod != null:
		built = _vm.model_lod.shapes_built
	_frames.append([now, (now - _last_t) / 1000.0 if _last_t > 0 else 0.0, built])
	_last_t = now
	if _frames.size() > 200000:
		_frames.pop_front()


func _ready() -> void:
	_run.call_deferred()


func _dress_for(season: String, christmas: bool) -> Variant:
	if OutfitsEnabled:
		return Outfits.dress_for(season, christmas)
	return christmas


func _payload_swapped(vm, payload_id: int, look: int, target: Variant, start_mesh_id: int) -> bool:
	var node = vm.payloads.get(payload_id)
	if node == null:
		return false
	if OutfitsEnabled:
		if node.has_meta("character_dress"):
			return int(node.get_meta("character_dress")) == Outfits.normalize_dress(look, int(target))
	else:
		if node.has_meta("character_christmas"):
			return bool(node.get_meta("character_christmas")) == bool(target)
	var mesh_node = node.get_child(0) if node.get_child_count() > 0 else null
	return mesh_node != null and mesh_node.mesh != null and mesh_node.mesh.get_instance_id() != start_mesh_id


func _person_ids(vm) -> Dictionary:
	var result := {}
	for payload_id in vm._payload_looks:
		var payload_look = vm._payload_looks[payload_id]
		if payload_look.kind == "person":
			result[payload_id] = payload_look.look
	return result


func _mesh_id(vm, payload_id: int) -> int:
	var node = vm.payloads.get(payload_id)
	if node == null or node.get_child_count() == 0:
		return -1
	var mesh_node = node.get_child(0)
	return mesh_node.mesh.get_instance_id() if mesh_node.mesh != null else -1


func _wait_ready(vm, pilot_view, max_frames := 2400) -> bool:
	for i in max_frames:
		await get_tree().process_frame
		if not pilot_view.preparing and not vm.build_running:
			return true
	return false


func _settle_condition_met(vm, target: Variant, people: Dictionary, start_mesh: Dictionary, swapped: Dictionary) -> bool:
	if vm.build_running:
		return false
	if vm.model_lod.pending_person_shapes(vm.source.read_payloads(), target) > 0:
		return false
	return swapped.size() >= people.size()


func _run() -> void:
	var tree := get_tree()
	var comp = Comparison.new()
	comp.profile = ""
	comp.fixture = fixture_name
	comp.game_ui = true
	add_child(comp)
	var pilot = await comp.spawn({}, false)
	if pilot == null:
		print("VCFAILED spawn")
		tree.quit(1)
		return
	var world = pilot.world
	GameplayFixture.populate(world)
	_add_people(world)
	world._set_season("summer")
	world.set_calendar_month(1)
	world._set_christmas(false)
	pilot.set_mode(1)
	await _wait_ready(pilot.view, pilot.controller)
	var vm = pilot.view
	_vm = vm
	_pilot_view = pilot.controller
	if vm.model_lod == null or not vm.model_lod_enabled:
		print("VCFAILED model-lod-disabled")
		tree.quit(1)
		return
	await _await_settled(vm, _dress_for("summer", false))
	# S1: first cold season change in 3D (cache cleared), summer -> winter.
	vm.model_lod.release_world_cache()
	await _scenario(vm, world, "cold_winter", _dress_for("winter", false), func() -> void:
		world._set_season("winter")
		world.set_calendar_month(1)
		world._set_christmas(false))
	# S2: winter -> Christmas -> winter.
	await _scenario(vm, world, "christmas_on", _dress_for("winter", true), func() -> void:
		world.set_calendar_month(12)
		world._set_christmas(true))
	await _scenario(vm, world, "christmas_off", _dress_for("winter", false), func() -> void:
		world._set_christmas(false))
	# S3: rapid repeated changes, two frames each, ending in winter.
	await _rapid(vm, world)
	# S4: change the season on the 2D map, then enter 3D.
	await _scenario(vm, world, "map_then_3d", _dress_for("autumn", false), func() -> void:
		world._set_season("autumn")
		world.set_calendar_month(1)
		world._set_christmas(false), true)
	# Cache state after all repetitions.
	print("VCACHE ", JSON.stringify({"shapes": vm.model_lod.person_shape_count(), "variants": vm.model_lod.person_variant_count(), "bytes": vm.model_lod.person_cache_bytes(), "static": OS.get_static_memory_usage(), "video": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))}))
	print("VCDONE")
	await tree.process_frame
	await tree.process_frame
	tree.quit()


func _add_people(world) -> void:
	var station = world._station
	if station == null:
		for feature in world._features:
			if str(feature.get("kind")) == "station":
				station = feature
				break
	if station == null:
		return
	var history: bool = world.record_object_history
	world.record_object_history = false
	for look in Looks.count():
		var item := Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = world.TRAIN_COLORS[look % world.TRAIN_COLORS.size()]
		item.look = look
		world._cargo_layer.add_child(item)
		world._cargo.append(item)
		item.place(station, Vector2(-425 + look * 50, -48), false)
	world.record_object_history = history


func _await_settled(vm, target: Variant) -> void:
	for i in 3600:
		await get_tree().process_frame
		if not vm.build_running and vm.model_lod.pending_person_shapes(vm.source.read_payloads(), target) == 0:
			vm.sync()
			return


func _scenario(vm, _world, name: String, target: Variant, setup: Callable, map_first := false) -> void:
	var pilot_view = _pilot_view
	var people: Dictionary = _person_ids(vm)
	var start_mesh := {}
	for payload_id in people:
		start_mesh[payload_id] = _mesh_id(vm, payload_id)
	var t0 := Time.get_ticks_usec()
	var frame_start := _frames.size()
	if map_first:
		pilot_view.set_mode(0)
		for i in 12:
			await get_tree().process_frame
		setup.call()
		for i in 12:
			await get_tree().process_frame
		pilot_view.set_mode(1)
		await _wait_ready(vm, pilot_view)
	else:
		setup.call()
		await vm.rebuild(vm.source)
	var swapped := {}
	for i in 7200:
		vm.sync()
		await get_tree().process_frame
		for payload_id in people:
			if not swapped.has(payload_id) and _payload_swapped(vm, payload_id, people[payload_id], target, start_mesh.get(payload_id, -1)):
				swapped[payload_id] = (Time.get_ticks_usec() - t0) / 1000.0
		if _settle_condition_met(vm, target, people, start_mesh, swapped):
			break
	_report(name, t0, frame_start, people.size(), swapped)


func _rapid(vm, world) -> void:
	var people: Dictionary = _person_ids(vm)
	var start_mesh := {}
	for payload_id in people:
		start_mesh[payload_id] = _mesh_id(vm, payload_id)
	var t0 := Time.get_ticks_usec()
	var frame_start := _frames.size()
	for season in ["spring", "summer", "autumn"]:
		world._set_season(season)
		await vm.rebuild(vm.source)
		for i in 2:
			vm.sync()
			await get_tree().process_frame
	world.set_calendar_month(1)
	world._set_christmas(false)
	world._set_season("winter")
	await vm.rebuild(vm.source)
	var swapped := {}
	for i in 7200:
		vm.sync()
		await get_tree().process_frame
		for payload_id in people:
			if not swapped.has(payload_id) and _payload_swapped(vm, payload_id, people[payload_id], _dress_for("winter", false), start_mesh.get(payload_id, -1)):
				swapped[payload_id] = (Time.get_ticks_usec() - t0) / 1000.0
		if _settle_condition_met(vm, _dress_for("winter", false), people, start_mesh, swapped):
			break
	_report("rapid", t0, frame_start, people.size(), swapped)


func _report(name: String, t0: int, frame_start: int, people_count: int, swapped: Dictionary) -> void:
	var end_t := Time.get_ticks_usec()
	var max_ms := 0.0
	var over40 := 0
	var indiv_ms := 0.0
	var max_delta := 0
	var prev_built := -1
	for index in range(frame_start, _frames.size()):
		var entry: Array = _frames[index]
		var dt: float = entry[1]
		max_ms = maxf(max_ms, dt)
		if dt > 40.0:
			over40 += 1
		var built: int = entry[2]
		if prev_built >= 0 and built >= 0:
			var delta := built - prev_built
			max_delta = maxi(max_delta, delta)
			if delta == 1:
				indiv_ms = maxf(indiv_ms, dt)
		if built >= 0:
			prev_built = built
	var swap_max := 0.0
	for payload_id in swapped:
		swap_max = maxf(swap_max, swapped[payload_id])
	print("VCSEASON ", JSON.stringify({"sc": name, "ms": snappedf((end_t - t0) / 1000.0, 0.1), "frames": _frames.size() - frame_start, "max_ms": snappedf(max_ms, 0.1), "over40": over40, "people": people_count, "swapped": swapped.size(), "swap_max_ms": snappedf(swap_max, 0.1), "indiv_ms": snappedf(indiv_ms, 0.1), "batch_max": max_delta}))
