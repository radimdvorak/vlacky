extends RefCounted
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Looks := preload("res://scripts/person_looks.gd")
const CharacterArt := preload("res://scripts/character_art.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const PersonModel := preload("res://scripts/view3d/person_model.gd")
const CharacterModels := preload("res://scripts/view3d/character_models.gd")
const ModelLOD := preload("res://scripts/view3d/model_lod.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const Outfits := preload("res://scripts/person_outfits.gd")
const AnimalModel := preload("res://scripts/view3d/animal_model.gd")
const WalkwayCrossings := preload("res://scripts/walkway_crossings.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const PersonWalk := preload("res://scripts/view3d/person_walk.gd")
const AnimalRig := preload("res://scripts/view3d/animal_rig.gd")
const AnimalWalk := preload("res://scripts/view3d/animal_walk.gd")
const WorldState := preload("res://scripts/world_state.gd")
const WishArt := preload("res://scripts/wish_art.gd")

## Budget for a preparation that must finish in one call: the budget is real time, and 100 ms
## can run out on a busy machine.
const WHOLE_PASS_US := 60_000_000


## A tiny canvas double for the 2D portrait: counts calls and keeps a colour/method
## signature, so a catalogue look can be compared with look 0 without a real renderer.
## Minimal payload pose for cache scenario checks: preparation reads only
## `kind` and `look`.
class FakePose:
	var kind := "person"
	var look := 0


class CanvasCounter extends RefCounted:
	var calls := 0
	var signature := ""

	func draw_circle(_center, _radius, colour) -> void:
		calls += 1
		signature += "c" + colour.to_html()

	func draw_arc(_center, _radius, _start, _end, _points, colour, _width, _antialiased) -> void:
		calls += 1
		signature += "a" + colour.to_html()

	func draw_line(_from, _to, colour, _width, _antialiased) -> void:
		calls += 1
		signature += "l" + colour.to_html()

	func draw_polyline(_points, colour, _width, _antialiased) -> void:
		calls += 1
		signature += "p" + colour.to_html()

	func draw_colored_polygon(_points, colour) -> void:
		calls += 1
		signature += "g" + colour.to_html()

	func draw_style_box(style, _rect) -> void:
		calls += 1
		signature += "s" + style.bg_color.to_html()

	func draw_rect(_rect, colour, _filled := true, _width := -1.0, _antialiased := false) -> void:
		calls += 1
		signature += "r" + colour.to_html()


static func run(tree: SceneTree, check: Callable) -> void:
	# Production default (V-C cleanup): seasonal clothing ships switched on;
	# the switch stays only so the 0.34.0 fingerprint checks below can still
	# build the legacy geometry on demand.
	check.call(Outfits.enabled, "Seasonal clothing is enabled by default in production")
	var world = await Support.fresh_world(tree, null)
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(100, 400))
	curve.add_point(Vector2(1100, 400))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._place_train(Vector2(800, 400))
	Support.settle_animations(tree)
	world._trains[0].set_stopped(true)
	world._select_tool(Main.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(440, 400))
	world._finish_station_placement()
	var people: Array = []
	for kind in ["person", "rabbit", "snowman"]:
		var item := Main.Cargo.new()
		item.character_kind = kind
		item.person_color = Color("cf825b")
		world._cargo_layer.add_child(item)
		item.position = Vector2(440 + people.size() * 70, 300)
		world._cargo.append(item)
		people.append(item)
	var view := View.new()
	view.model_lod_enabled = true
	world.add_child(view)
	await view.rebuild(world.world_state)
	var saved := JSON.stringify(Main.WorldStore.capture(world))
	for item in people:
		var model: Node3D = view.payloads[item.get_instance_id()]
		var original := model.transform
		var sizes: Array = []
		for lod in 3:
			view.camera.position = model.position + Vector3(0, 0.3, [2.0, 7.0, 30.0][lod])
			view.camera.look_at(model.position + Vector3(0, 0.3, 0))
			view.model_lod.update(720, true)
			check.call(model.get_meta("lod_level") == lod and model.transform == original, "%s LOD %d keeps the passenger's exact anchor" % [item.character_kind, lod])
			var mesh: Mesh = model.get_child(0).mesh
			sizes.append(_triangles(mesh))
			check.call(model.get_child_count() == 1 and mesh.get_aabb().position.y >= -0.001, "%s LOD %d uses one merged mesh with feet on the same ground" % [item.character_kind, lod])
			if item.character_kind == "snowman" and lod == 0: check.call(mesh.get_aabb().size.y >= 0.58 and mesh.get_aabb().size.y <= 0.65, "Snowman stands as tall as a person, cap included")
		check.call(sizes[0] > sizes[1] and sizes[1] > sizes[2], item.character_kind + " has successively cheaper geometry")
	check.call(JSON.stringify(Main.WorldStore.capture(world)) == saved, "Camera LOD never changes the saved passengers or railway")
	_person_checks(view, check)
	_look_checks(view, check)
	await _walk_checks(view, world, people, tree, check)
	_2d_checks(check)
	# The runtime look reaches the payload model through _head and its character_look meta.
	people[0].look = -5
	check.call(people[0].look == 0, "Cargo.look normalizes a negative index to look 0")
	people[0].look = Looks.count() + 10
	check.call(people[0].look == 0, "Cargo.look normalizes an out-of-range index to look 0")
	people[0].look = 4
	view.sync()
	var looked: Node3D = view.payloads[people[0].get_instance_id()]
	view.camera.position = looked.position + Vector3(0, 0.3, 2.0)
	view.camera.look_at(looked.position + Vector3(0, 0.3, 0))
	view.model_lod.update(720, true)
	check.call(looked.get_meta("character_look") == 4 and looked.get_meta("lod_level") == 0 and looked.get_child(0).mesh == view.model_lod.mesh("person", people[0].person_color, 0, 4).mesh,
		"The runtime look 4 reaches the 3D model and its LOD 0 mesh")
	view.camera.position = looked.position + Vector3(0, 0.3, 30.0)
	view.camera.look_at(looked.position + Vector3(0, 0.3, 0))
	view.model_lod.update(720, true)
	check.call(looked.get_meta("character_look") == 4 and looked.get_meta("lod_level") == 2 and looked.get_child(0).mesh == view.model_lod.mesh("person", people[0].person_color, 2, 4).mesh,
		"The real _head switch reuses look 4 at LOD 2")
	var cargo_index: int = world._cargo.find(people[0])
	var saved_records: Array = Main.WorldStore.capture(world).cargo
	check.call(people[0].look == 4 and cargo_index >= 0 and int(saved_records[cargo_index].get("look", -1)) == 4, "The person's look is stored in its specific save record")
	# Switching Christmas through _sync_payloads rebuilds the same look with the red cap.
	# The dress swap is sliced by time budgets, so one sync need not be enough
	# (on a slow runner it is not): sync in a bounded loop until the cap shows.
	view.christmas = true
	var capped: Node3D
	var christmas_swapped := false
	for i in 60:
		view.sync()
		capped = view.payloads[people[0].get_instance_id()]
		if _has_colour(capped.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR], Color("c8322b")):
			christmas_swapped = true
			break
	check.call(christmas_swapped, "Switching Christmas through _sync_payloads swaps within 60 syncs")
	var capped_lod: int = capped.get_meta("lod_level")
	check.call(capped.get_meta("character_look") == 4 and capped.get_child(0).mesh == view.model_lod.mesh("person", people[0].person_color, capped_lod, 4).mesh and _has_colour(capped.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR], Color("c8322b")),
		"Switching Christmas through _sync_payloads keeps look 4 and adds the red cap")
	view.christmas = false
	var uncapped: Node3D
	var christmas_restored := false
	for i in 60:
		view.sync()
		uncapped = view.payloads[people[0].get_instance_id()]
		if not _has_colour(uncapped.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR], Color("c8322b")):
			christmas_restored = true
			break
	check.call(christmas_restored, "Switching Christmas back swaps within 60 syncs")
	check.call(uncapped.get_child(0).mesh == view.model_lod.mesh("person", people[0].person_color, uncapped.get_meta("lod_level"), 4).mesh, "Switching Christmas back restores look 4 without the cap")
	# Progress guarantee (review follow-up): with a zero swap budget the first
	# pending swap of every sync must still go through, so each sync dresses
	# at least one more person and everyone is dressed within people + reserve
	# syncs. Shapes are prepared up front so only the swap budget is exercised.
	var saved_swap_budget: int = view.dress_swap_budget_usec
	# Settle everyone back into the plain dress first, so the count below
	# starts from zero swapped (the loop above only waits for people[0]).
	var plain_dress: int = Outfits.dress_for(view.season, false)
	for i in 60:
		var all_plain := true
		for payload_look in view._payload_looks.values():
			if payload_look.kind == "person" and payload_look.dress != plain_dress:
				all_plain = false
				break
		if all_plain: break
		view.sync()
	view.dress_swap_budget_usec = 0
	view.christmas = true
	var progress_dress: int = Outfits.dress_for(view.season, true)
	view.model_lod.prepare_person_shapes(view.source.read_payloads(), progress_dress, WHOLE_PASS_US)
	var progress_total := 0
	var progress_swapped := 0
	for payload_look in view._payload_looks.values():
		if payload_look.kind != "person": continue
		progress_total += 1
		if payload_look.dress == progress_dress: progress_swapped += 1
	var progress_initial := progress_swapped
	var progress_ok := true
	var progress_syncs := 0
	for i in progress_total + 5:
		view.sync()
		progress_syncs += 1
		var now_swapped := 0
		for payload_look in view._payload_looks.values():
			if payload_look.kind == "person" and payload_look.dress == progress_dress: now_swapped += 1
		if now_swapped <= progress_swapped and now_swapped < progress_total:
			progress_ok = false
			break
		progress_swapped = now_swapped
		if now_swapped >= progress_total: break
	view.dress_swap_budget_usec = saved_swap_budget
	check.call(progress_initial == 0 and progress_total > 1 and progress_ok and progress_swapped >= progress_total and progress_syncs <= progress_total + 5,
		"With a zero swap budget every sync dresses at least one more person (%d people in %d syncs)" % [progress_total, progress_syncs])
	view.christmas = false
	for i in 60:
		view.sync()
		uncapped = view.payloads[people[0].get_instance_id()]
		if not _has_colour(uncapped.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR], Color("c8322b")):
			break
	check.call(not _has_colour(uncapped.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR], Color("c8322b")),
		"The zero-budget cleanup removes the Christmas cap within 60 syncs")
	people[0].look = 0
	view.sync()
	var orange := view.model_lod.mesh("person", Color("cf825b"), 0)
	check.call(orange.mesh == view.model_lod.mesh("person", Color("cf825b"), 0).mesh and orange.mesh != view.model_lod.mesh("person", Color("648fc0"), 0).mesh, "People share meshes by colour and preserve distinct clothes")
	check.call(view.model_lod.mesh("rabbit", Color.RED, 0).mesh == view.model_lod.mesh("rabbit", Color.BLUE, 0).mesh, "Rabbits share their fixed coat across passenger colours")
	check.call(view.model_lod.mesh("snowman", Color.RED, 0).mesh == view.model_lod.mesh("snowman", Color.BLUE, 0).mesh, "Snowmen share one fixed palette across passenger colours")
	var person = people[0]
	var model: Node3D = view.payloads[person.get_instance_id()]
	person.place(world._station, Vector2(88, -52), false)
	view.sync()
	check.call(is_equal_approx(model.position.y, 0.14), "A station passenger stands on the platform instead of sinking into it")
	var wagon = world._trains[0].cars[1]
	person.place(wagon, Vector2.ZERO, false)
	wagon.load_item = person
	view.sync()
	var owner: Node3D = view.models[wagon.get_instance_id()]
	check.call(view.payloads[person.get_instance_id()] == model and model.position.distance_to(owner.transform * Vector3(0, View._seat_height("wagon"), 0)) < 0.001, "Loading preserves the passenger model and places its feet on the wagon floor")
	view.set_cab_subject(wagon.get_instance_id())
	view.camera.position = model.position + Vector3(0, 0.3, 2)
	view.camera.look_at(model.position + Vector3(0, 0.3, 0))
	view.model_lod.update(720, true)
	check.call(model.get_child(0).layers == 2, "A passenger hidden from its own cab stays hidden when its LOD changes")
	view.set_cab_subject(0)
	world._roads.replace([PackedVector2Array([Vector2(100, 600), Vector2(1100, 600)])])
	world._select_tool(Main.Toolbar.Action.CAR)
	world._place_car(Vector2(400, 613))
	Support.settle_animations(tree)
	var car = world._cars[0]
	car.stopped = true
	wagon.load_item = null
	person.place(car.seats[0], Vector2.ZERO, false)
	car.seats[0].load_item = person
	view.sync()
	owner = view.models[car.get_instance_id()]
	for distance in [1.0, 60.0]:
		view.camera.position = owner.position + Vector3(0, 0.3, distance)
		view.camera.look_at(owner.position + Vector3(0, 0.3, 0))
		view.model_lod.update(720, true)
		view.sync()
		check.call(model.visible == owner.get_meta("glass").visible and model.visible == (distance < 2), "Car passenger visibility still follows the vehicle's glass at distance %.0f" % distance)
	var camera := view.camera
	for row in [[64.0, 0], [75.0, 1], [27.0, 2]]:
		camera.position = Vector3(0, 0, 720.0 / (2 * row[0] * tan(deg_to_rad(camera.fov) * 0.5)))
		camera.look_at(Vector3.ZERO)
		check.call(view.model_lod.level(camera, 720, Vector3.ZERO, 1.0, row[1], 70.0, 25.0) == row[1], "Character LOD stays stable near its threshold (%.0f px)" % row[0])
	await _reference_checks(view, world, people, check)
	await _cache_checks(view, world, check)
	_fingerprint_checks(view, check)
	_cold_switch_checks(view, check)
	await _seasonal_checks(view, check)
	_cache_retention_checks(view, check)
	_cache_scenario_checks(view, check)
	await _season_switch_checks(view, check)
	await _inactive_season_checks(view, check)
	await _inactive_return_walk_checks(view, world, tree, check)
	await _steady_sync_checks(view, check)
	_variant_checks(view, world, check)
	await _still_person_checks(view, world, people, check)
	_animal_model_checks(view, world, check)
	await _animal_walk_checks(view, world, tree, check)
	await _animal_seating_checks(tree, check)
	await _vi_integration_checks(tree, check)
	# Reset drops the old payload nodes and cache; Undo rebuilds them from the restored
	# world without keeping a stale ArrayMesh from before the reset.
	var old_person_model = view.payloads.get(people[0].get_instance_id())
	var releases: int = view.model_lod.world_cache_releases
	var before_reset_animals: int = view.model_lod.animal_templates.size()
	world._reset_world()
	await view.ensure_built(world.world_state, true)
	view.sync()
	await view.get_tree().process_frame
	check.call(view.model_lod.world_cache_releases == releases + 1,
		"Reset releases the 3D person cache")
	check.call(before_reset_animals == View.ANIMAL_KINDS.size() * 3 and view.model_lod.animal_templates.is_empty(),
		"Reset drops the shared templates of all five animal species")
	check.call(old_person_model == null or not is_instance_valid(old_person_model),
		"Reset frees the old payload nodes instead of keeping their meshes (valid %s)" % str(is_instance_valid(old_person_model)))
	world._undo_last_track()
	await view.ensure_built(world.world_state, true)
	view.sync()
	check.call(not world._cargo.is_empty() and view.model_lod.person_shape_count() > 0,
		"Undo after reset rebuilds the people without a stale cache")
	# Loading a world through WorldStore.restore is a new generation too: the
	# view drops the previous character nodes and rebuilds them for the new world.
	var restored_from := Main.WorldStore.capture(world)
	var before_restore: Array = view.payloads.values().filter(func(node): return node.has_meta("character_kind"))
	var generation_before: int = world.world_state.generation
	Main.WorldStore.restore(world, restored_from)
	check.call(world.world_state.generation == generation_before + 1,
		"WorldStore.restore increments the world generation (%d -> %d)" % [generation_before, world.world_state.generation])
	await view.ensure_built(world.world_state, true)
	view.sync()
	await view.get_tree().process_frame
	var stale := before_restore.filter(func(node): return is_instance_valid(node))
	var current: Array = view.payloads.values()
	check.call(not before_restore.is_empty() and stale.is_empty() and before_restore.all(func(node): return not current.has(node))
		and current.any(func(node): return is_instance_valid(node) and node.has_meta("character_kind")),
		"After a restored generation the old character nodes are gone and new ones are built (old %d, stale %d)" % [before_restore.size(), stale.size()])
	await Support.dispose_world(tree, world, 0.1)


## The person model: triangle budgets, one merged surface and material, feet, height,
## LOD silhouette stability, clothes colour in vertex colours, template sharing, the
## Christmas cap at every level and golden values that pin the exact mesh.
static func _person_checks(view, check: Callable) -> void:
	var budgets := [2500, 500, 100]
	var shirt := Color("cf825b")
	for cap in [false, true]:
		view.christmas = cap
		var label := " with the Christmas cap" if cap else ""
		var tiers: Array = []
		for lod in 3:
			var template: Dictionary = view.model_lod.mesh("person", shirt, lod)
			var mesh: Mesh = template.mesh
			var box: AABB = mesh.get_aabb()
			var colours: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			tiers.append(box)
			check.call(_triangles(mesh) <= budgets[lod], "Person LOD %d%s stays within %d triangles (%d)" % [lod, label, budgets[lod], _triangles(mesh)])
			check.call(mesh.get_surface_count() == 1 and template.material == view.vertex_material(), "Person LOD %d%s is one surface with the shared vertex material" % [lod, label])
			check.call(box.position.y >= -0.001 and box.position.y <= 0.001, "Person LOD %d%s keeps its feet on y = 0" % [lod, label])
			var found := false
			var red := false
			for colour in colours:
				if colour.is_equal_approx(shirt): found = true
				if colour.is_equal_approx(Color("c8322b")): red = true
			check.call(found, "Person LOD %d%s keeps the clothes colour in the vertex colours" % [lod, label])
			if cap: check.call(box.size.y > 0.68 and red, "Person LOD %d wears the Christmas cap in its merged vertex colours" % lod)
		if cap: continue
		check.call(tiers[0].size.y >= 0.55 and tiers[0].size.y <= 0.585, "The person stays about 0.55-0.58 m tall (%.3f)" % tiers[0].size.y)
		for lod in [1, 2]:
			check.call(absf(tiers[lod].size.y - tiers[0].size.y) <= 0.03, "Person LOD %d keeps the silhouette height" % lod)
		check.call(absf(tiers[1].size.x - tiers[0].size.x) <= 0.03 and absf(tiers[1].size.z - tiers[0].size.z) <= 0.03, "Person LOD 1 keeps the LOD 0 outline")
		check.call(tiers[2].size.z >= tiers[0].size.z * 0.65 and absf(tiers[2].size.x - tiers[0].size.x) <= 0.05, "Person LOD 2 keeps about the LOD 0 width")
		check.call(_has_head(view.model_lod.mesh("person", shirt, 2).mesh), "Person LOD 2 keeps a round head with hair, not one column")
		check.call(_sole_within_shoes(view.model_lod.mesh("person", shirt, 0).mesh), "Person LOD 0 has rounded shoes without a plate under them")
	view.christmas = false
	check.call(view.model_lod.mesh("person", shirt, 0).mesh != view.model_lod.mesh("person", Color("648fc0"), 0).mesh, "Another clothes colour builds its own person template")
	# Golden values of the person (shirt cf825b), measured on the C model that replaced the
	# original O: [triangles, AABB position, AABB size, sum of all vertex positions].
	# After an intended change of the model, print the new values (triangles, AABB and the sum
	# of `ARRAY_VERTEX` of `view.model_lod.mesh("person", Color("cf825b"), lod)` with and
	# without `view.christmas`), check the change with a render and replace all six rows here.
	var golden := {
		false: [[2224, Vector3(-0.1154, 0.0, -0.1674), Vector3(0.2303, 0.5799, 0.3344), Vector3(27.6207, 425.2443, -1.1964)],
			[410, Vector3(-0.1046, 0.0, -0.1670), Vector3(0.2141, 0.5799, 0.3324), Vector3(1.6504, 84.6736, 0.1257)],
			[72, Vector3(-0.1067, 0.0, -0.1169), Vector3(0.2134, 0.5640, 0.2338), Vector3(0.48, 16.2609, 0.0)]],
		true: [[2332, Vector3(-0.1210, 0.0, -0.1674), Vector3(0.2380, 0.7095, 0.3344), Vector3(19.0880, 602.4214, -1.0185)],
			[470, Vector3(-0.1210, 0.0, -0.1670), Vector3(0.2380, 0.7095, 0.3324), Vector3(-3.0721, 177.1154, 0.0733)],
			[95, Vector3(-0.1223, 0.0, -0.1169), Vector3(0.2290, 0.7111, 0.2338), Vector3(-0.2865, 28.8636, 0.0)]],
	}
	for cap in [false, true]:
		view.christmas = cap
		for lod in 3:
			var expected: Array = golden[cap][lod]
			var mesh: Mesh = view.model_lod.mesh("person", shirt, lod).mesh
			var box: AABB = mesh.get_aabb()
			var total := Vector3.ZERO
			for point in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]: total += point
			check.call(_triangles(mesh) == expected[0] and box.position.distance_to(expected[1]) < 0.0002 and box.size.distance_to(expected[2]) < 0.0002 and total.distance_to(expected[3]) < 0.002,
				"Person LOD %d%s matches its golden mesh" % [lod, " with the Christmas cap" if cap else ""])
	view.christmas = false


## The catalogue: every look in every LOD with and without the Christmas cap, one merged
## surface, the exact clothes colour on the chest, feet on the ground, stable height and
## outline, a bounded template cache and the deterministic look_for_seed_v1 assignment.
static func _look_checks(view, check: Callable) -> void:
	var shirt := Color("cf825b")
	var budgets := [2500, 500, 100]
	check.call(Looks.NAMES.size() == Looks.LOOKS.size() and Looks.WEIGHTS.size() == Looks.LOOKS.size(), "Catalogue names, looks and weights have the same size")
	check.call(Looks.SEED_V1_LOOKS.size() == 18 and Looks.SEED_V1_WEIGHTS.size() == Looks.SEED_V1_LOOKS.size(), "The frozen v1 seed table keeps its 18 looks")
	for look in Looks.count():
		var boxes: Array = []
		for cap in [false, true]:
			view.christmas = cap
			var label := " with the Christmas cap" if cap else ""
			for lod in 3:
				var template: Dictionary = view.model_lod.mesh("person", shirt, lod, look)
				var mesh: Mesh = template.mesh
				var box: AABB = mesh.get_aabb()
				var arrays: Array = mesh.surface_get_arrays(0)
				if not cap: boxes.append(box)
				check.call(_triangles(mesh) <= budgets[lod], "Look %d LOD %d%s stays within %d triangles" % [look, lod, label, budgets[lod]])
				check.call(mesh.get_surface_count() == 1 and template.material == view.vertex_material(), "Look %d LOD %d%s is one surface with the shared vertex material" % [look, lod, label])
				check.call(box.position.y >= -0.001 and box.position.y <= 0.001, "Look %d LOD %d%s keeps its feet on y = 0" % [look, lod, label])
				var chest := _chest_exact(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_COLOR], shirt, lod)
				var minimum_chest := 1 if lod == 1 else 2
				check.call(chest >= minimum_chest, "Look %d LOD %d%s keeps the exact clothes colour on the chest (%d vertices)" % [look, lod, label, chest])
				if not cap:
					check.call(box.size.y <= 0.580, "Look %d LOD %d stays within 0.580 m below the car roof (%.3f m)" % [look, lod, box.size.y])
				else:
					check.call(box.size.y <= 0.72 and _has_colour(arrays[Mesh.ARRAY_COLOR], Color("c8322b")), "Look %d LOD %d wears the red Christmas cap" % [look, lod])
		view.christmas = false
		# A backpack is a detail that may disappear at the far level, so its depth is allowed.
		var reach := 0.08 if Looks.has(look, "backpack") else 0.05
		for lod in [1, 2]:
			check.call(absf(boxes[lod].size.y - boxes[0].size.y) <= 0.03, "Look %d LOD %d keeps the LOD 0 height" % [look, lod])
			check.call(absf(boxes[lod].size.x - boxes[0].size.x) <= reach and boxes[lod].size.z >= boxes[0].size.z * 0.65, "Look %d LOD %d keeps the LOD 0 outline" % [look, lod])
	# The red cap replaces a cap, hat or railway cap (the accent colour leaves the head; the
	# same accent may stay on a collar, sash or tie lower down).
	for look in [1, 8, 12, 15, 17]:
		var accent: Color = Looks.accent(Looks.look(look).accent)
		var plain: Mesh = view.model_lod.mesh("person", shirt, 0, look).mesh
		check.call(_has_colour_above(plain, accent, 0.47), "Look %d paints its headwear before Christmas" % look)
		view.christmas = true
		var capped: Mesh = view.model_lod.mesh("person", shirt, 0, look).mesh
		check.call(not _has_colour_above(capped, accent, 0.47), "The Christmas cap replaces look %d's headwear" % look)
		view.christmas = false
	_style_checks(view, shirt, check)
	# The same look and colour share one mesh; another look does not reuse it.
	check.call(view.model_lod.mesh("person", shirt, 0, 2).mesh == view.model_lod.mesh("person", shirt, 0, 2).mesh and view.model_lod.mesh("person", shirt, 0, 2).mesh != view.model_lod.mesh("person", shirt, 0, 3).mesh, "People share a look's mesh and different looks keep different meshes")
	# A concrete call adds exactly one template; repeating it or using an invalid look adds none.
	var unique := Color("234567")
	var before_character := _person_templates(view.model_lod)
	var model: Node3D = view.model_lod.character("person", unique, 4)
	var after_character := _person_templates(view.model_lod)
	check.call(after_character == before_character + 3 and model.get_meta("character_look") == 4, "A character prebuilds exactly its three LOD templates and carries its look")
	var lod1_template: Dictionary = view.model_lod.mesh("person", unique, 1, 4)
	var repeat_before := _person_templates(view.model_lod)
	var repeated: Dictionary = view.model_lod.mesh("person", unique, 1, 4)
	check.call(_person_templates(view.model_lod) == repeat_before and repeated.mesh == lod1_template.mesh, "A cached look+LOD call adds no template and returns the built mesh")
	var invalid_colour := Color("345678")
	var invalid_before := _person_templates(view.model_lod)
	var invalid_low: Dictionary = view.model_lod.mesh("person", invalid_colour, 0, -7)
	var after_invalid := _person_templates(view.model_lod)
	var valid_zero: Dictionary = view.model_lod.mesh("person", invalid_colour, 0, 0)
	check.call(after_invalid == invalid_before + 1 and invalid_low.mesh == valid_zero.mesh and _person_templates(view.model_lod) == after_invalid, "A negative look normalizes to look 0 without a duplicate template")
	var high_look: Dictionary = view.model_lod.mesh("person", invalid_colour, 0, Looks.count() + 50)
	check.call(high_look.mesh == valid_zero.mesh and _person_templates(view.model_lod) == after_invalid, "An out-of-range look normalizes to look 0 without a duplicate template")
	check.call(Looks.normalize(-1) == 0 and Looks.normalize(Looks.count()) == 0 and Looks.normalize(3) == 3, "PersonLooks.normalize maps invalid indices to look 0")
	view.payload_root.remove_child(model)
	model.queue_free()
	# Deterministic weighted assignment; every look is reachable and the weights hold.
	var seen := {}
	for i in 2000:
		var value: int = Looks.look_for_seed_v1(i)
		if i < 20: check.call(value >= 0 and value < Looks.count(), "look_for_seed_v1(%d) stays inside the catalogue" % i)
		seen[value] = seen.get(value, 0) + 1
	var minimum := 2000
	var maximum := 0
	for look in Looks.count():
		minimum = mini(minimum, int(seen.get(look, 0)))
		maximum = maxi(maximum, int(seen.get(look, 0)))
	check.call(seen.size() == Looks.count(), "look_for_seed_v1 reaches every catalogue look")
	check.call(minimum > 0 and maximum <= minimum * 4, "look_for_seed_v1 keeps the weighted spread (min %d, max %d)" % [minimum, maximum])
	# Frozen vectors of the v1 map: appending catalogue looks must not change these.
	var fixed := {0: 13, 1: 0, 2: 13, 3: 13, 4: 10, 5: 0, 42: 12, 77: 16, 123456789: 4, -1: 7, -77: 15}
	for seed in fixed:
		check.call(Looks.look_for_seed_v1(seed) == fixed[seed], "look_for_seed_v1(%d) returns the frozen look %d" % [seed, fixed[seed]])


## The shape cache: one shape per look x LOD x cap, cheap variants per colour, an
## LRU bound for arbitrary colours, release on a new world, and parity of every
## recoloured mesh with the original full build.
static func _cache_checks(view, world, check: Callable) -> void:
	# This section compares the legacy cap dresses (0/1) only; with the switch
	# on, the default dress would be the seasonal summer/shape dresses instead.
	var saved_enabled_cache := Outfits.enabled
	Outfits.enabled = false
	var builder := CharacterModels.new()
	var colours: Array = Main.TRAIN_COLORS.duplicate()
	colours.append(Color("17a3c9"))
	var look0_worst := 0.0
	for look in Looks.count():
		var worst := 0.0
		var geometry_ok := true
		var first_problem := ""
		for colour in colours:
			for lod in 3:
				for cap in [false, true]:
					view.christmas = cap
					var fast: Mesh = view.model_lod.mesh("person", colour, lod, look).mesh
					var model: Node3D = builder.build(view, "person", colour, lod, cap, look)
					view.pack_meshes(model)
					var reference: Mesh = (model.get_child(0) as MeshInstance3D).mesh
					var a: Array = fast.surface_get_arrays(0)
					var b: Array = reference.surface_get_arrays(0)
					var normal_difference := _points_difference(a[Mesh.ARRAY_NORMAL], b[Mesh.ARRAY_NORMAL])
					if not _same_points(a[Mesh.ARRAY_VERTEX], b[Mesh.ARRAY_VERTEX]) or normal_difference > 1.0 / 255.0 + 0.000001 or a[Mesh.ARRAY_INDEX] != b[Mesh.ARRAY_INDEX]:
						geometry_ok = false
						if first_problem == "":
							var which := ""
							if not _same_points(a[Mesh.ARRAY_VERTEX], b[Mesh.ARRAY_VERTEX]): which += "vertices "
							if normal_difference > 1.0 / 255.0 + 0.000001: which += "normals "
							if a[Mesh.ARRAY_INDEX] != b[Mesh.ARRAY_INDEX]: which += "indices "
							first_problem = "%s differ for colour %s LOD %d cap %s" % [which, colour.to_html(), lod, str(cap)]
					var ca: PackedColorArray = a[Mesh.ARRAY_COLOR]
					var cb: PackedColorArray = b[Mesh.ARRAY_COLOR]
					for i in ca.size():
						var difference: float = maxf(maxf(absf(ca[i].r - cb[i].r), absf(ca[i].g - cb[i].g)), maxf(absf(ca[i].b - cb[i].b), absf(ca[i].a - cb[i].a)))
						if difference > worst:
							worst = difference
							if first_problem == "": first_problem = "colour %s LOD %d cap %s vertex %d" % [colour.to_html(), lod, str(cap), i]
					view.payload_root.remove_child(model)
					model.queue_free()
		if look == 0: look0_worst = worst
		check.call(geometry_ok and worst <= 1.0 / 255.0 + 0.000001, "Look %d recolour matches the full build (max %.6f)%s" % [look, worst, "" if first_problem == "" else ", " + first_problem])
	check.call(look0_worst == 0.0, "Look 0 stays bit-identical in every palette and test colour (max %.6f)" % look0_worst)
	view.christmas = false
	Outfits.enabled = saved_enabled_cache

	# One shape per look x LOD x cap; each new colour is only a variant.
	var local := ModelLOD.new()
	local.configure(view)
	local.person_variant_limit = 100
	for colour in [shirt_for_tests(), Color("648fc0")]:
		for lod in 3: local.mesh("person", colour, lod, 2)
	check.call(local.person_shape_count() == 3 and local.person_variant_count() == 6 and _person_templates(local) == 6, "Two colours of one look share three shapes and keep six variants")
	view.christmas = true
	for colour in [shirt_for_tests(), Color("648fc0")]:
		for lod in 3: local.mesh("person", colour, lod, 2)
	check.call(local.person_shape_count() == 6 and local.person_variant_count() == 12 and _person_templates(local) == 12, "The Christmas cap adds three shapes and six variants, not new shapes per colour")
	view.christmas = false

	# A different colour never mutates another variant's shared geometry.
	var first: Mesh = local.mesh("person", shirt_for_tests(), 0, 2).mesh
	var first_colours: PackedColorArray = first.surface_get_arrays(0)[Mesh.ARRAY_COLOR].duplicate()
	var second: Mesh = local.mesh("person", Color("8e5ea2"), 0, 2).mesh
	var first_after: PackedColorArray = first.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	check.call(first != second and first_after == first_colours, "Building another colour variant leaves the first mesh's colour array unchanged")

	# The person key colour is quantised without strings but to the same value.
	var key_same := true
	for colour in [Color(0.1, 0.2, 0.3), Color("cf825b"), Color(0.499, 0.501, 0.0039, 0.5), Color(1.2, -0.1, 0.5), Color(0.0, 1.0, 0.25, 0.0)]:
		if ModelLOD._person_key_colour(colour) != Color.html(colour.to_html()): key_same = false
	check.call(key_same, "The quantised person key colour equals the former html round trip")

	# The LRU bound caps arbitrary colours from old or imported worlds.
	var bounded := ModelLOD.new()
	bounded.configure(view)
	bounded.person_variant_limit = 4
	var oldest_colour := Color(0.1, 0.2, 0.3)
	var oldest_mesh: Mesh = bounded.mesh("person", oldest_colour, 0, 3, 0).mesh
	for i in range(1, 6):
		bounded.mesh("person", Color(0.1 + i * 0.05, 0.2, 0.3), 0, 3, 0)
	check.call(bounded.person_variant_count() == 4 and bounded.cache_evictions == 2 and bounded.person_shape_count() == 1, "The person variant cache keeps its LRU bound (variants %d, evictions %d, shapes %d, limit %d)" % [bounded.person_variant_count(), bounded.cache_evictions, bounded.person_shape_count(), bounded.person_variant_limit])
	var oldest_key := ["person", Color.html(oldest_colour.to_html()), 0, 0, 0.0, 3]
	var newest_key := ["person", Color.html(Color(0.1 + 5 * 0.05, 0.2, 0.3).to_html()), 0, 0, 0.0, 3]
	check.call(not bounded.templates.has(oldest_key) and bounded.templates.has(newest_key),
		"The LRU order keeps the newest colour and drops the oldest")
	check.call(oldest_mesh != null and oldest_mesh.get_surface_count() == 1,
		"A live mesh reference stays valid after its cache entry is evicted")
	var rebuilt: Mesh = bounded.mesh("person", oldest_colour, 0, 3).mesh
	check.call(rebuilt != null and rebuilt != oldest_mesh, "An evicted colour is built again as a new variant")
	bounded.release_world_cache()
	check.call(bounded.person_shape_count() == 0 and bounded.person_variant_count() == 0 and _person_templates(bounded) == 0, "Release drops person shapes, variants and templates")
	var none := ModelLOD.new()
	none.configure(view)
	none.person_variant_limit = 0
	var transient: Dictionary = none.mesh("person", shirt_for_tests(), 0, 4)
	check.call(transient.mesh != null and none.person_variant_count() == 0, "A zero variant limit still returns a usable mesh without caching it")

	# A reset/generate increments the shared generation and releases the view cache.
	var releases: int = view.model_lod.world_cache_releases
	check.call(not view.needs_build(world.world_state), "A built world with the same generation needs no rebuild")
	world.world_state.generation += 1
	check.call(view.needs_build(world.world_state), "A new world generation requires a rebuild even with identical static content")
	await view.rebuild(world.world_state)
	check.call(view.model_lod.world_cache_releases == releases + 1, "A new world generation releases the person model cache")
	view.sync()

	# A fresh cache builds Christmas shapes in small slices; the node remembers the
	# cap state so a later LOD switch cannot pull a missing cap shape synchronously.
	var cold := ModelLOD.new()
	cold.configure(view)
	view.christmas = true
	var poses: Array = view.source.read_payloads()
	var pending_before := cold.pending_person_shapes(poses, true)
	var shapes_before := cold.person_shape_count()
	cold.prepare_person_shapes(poses, true, 1)
	var pending_after := cold.pending_person_shapes(poses, true)
	check.call(cold.person_shape_count() > shapes_before or pending_before == 0, "A sliced Christmas pass makes progress without building everything at once (shapes %d -> %d, pending %d -> %d, people %d)" % [shapes_before, cold.person_shape_count(), pending_before, pending_after, poses.filter(func(pose): return pose.kind == "person").size()])
	for i in 200:
		if cold.pending_person_shapes(poses, true) == 0: break
		cold.prepare_person_shapes(poses, true, 100000)
	check.call(cold.pending_person_shapes(poses, true) == 0, "The sliced Christmas pass eventually prepares every used look")
	var capped: Node3D = cold.character("person", shirt_for_tests(), 4)
	check.call(capped.get_meta("character_christmas") == true and _has_colour(capped.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR], Color("c8322b")),
		"A newly built character records its Christmas cap state")
	view.christmas = false
	cold.set_character_lod(capped, 0)
	check.call(capped.get_child(0).mesh.get_aabb().size.y > 0.68,
		"A known LOD switch uses the node's stored cap state, not the current view flag")
	# The real _head path must pass the stored cap state too, not the live view flag.
	view.payloads[987654321] = capped
	capped.global_position = view.camera.global_position + view.camera.global_basis * Vector3(0, 0, -2)
	capped.set_meta("lod_level", 2)
	cold._head(720.0)
	check.call(capped.get_meta("lod_level") == 0 and capped.get_child(0).mesh.get_aabb().size.y > 0.68,
		"_head switches LOD with the node's cap state while the view flag is off")
	view.payloads.erase(987654321)
	cold.release_world_cache()
	check.call(cold.person_shape_count() == 0 and cold.pending_person_shapes(poses, true) > 0,
		"A world change resets shape readiness together with the cache")
	# The append-only catalogue may grow past 21 looks: readiness is one byte per
	# look, so a high index neither overflows nor marks a neighbour ready.
	var wide := ModelLOD.new()
	wide.configure(view)
	for lod in 3: wide._mark_shape(40, lod, false)
	wide._mark_shape(41, 0, false)
	check.call(wide._shape_ready(40, false) and not wide._shape_ready(41, false) and not wide._shape_ready(39, false)
		and not wide._shape_ready(40, true) and not wide._shape_ready(0, false),
		"Shape readiness stays per look and per cap beyond 21 looks")
	view.payload_root.remove_child(capped)
	capped.queue_free()
	view.christmas = false


## Character Art V pilot: the seasonal outfit table, its dress mapping, bit-identical
## production while the pilot switch is off, and every pilot look in every state
## within the triangle budgets (one surface, feet on the ground, exact chest
## colour, recolour parity with the full build, one cap at Christmas).
static func _seasonal_checks(view, check: Callable) -> void:
	var shirt := Color("cf825b")
	var budgets := [2500, 500, 100]
	# The pure table first with the production switch off (the 0.34.0 identity),
	# then on (the shipped seasonal clothing).
	Outfits.enabled = false
	check.call(Outfits.STATES == ["spring", "summer", "autumn", "winter", "christmas"], "The outfit states are spring, summer, autumn, winter, christmas")
	check.call(Outfits.PILOT_LOOKS == [0, 1, 6, 7, 8, 10], "The pilot looks are C, kluk, babiÄŤka, turista, ĹľelezniÄŤĂˇĹ™ and holÄŤiÄŤka")
	check.call(Outfits.state("winter", true) == Outfits.STATE_CHRISTMAS and Outfits.state("summer", true) == Outfits.STATE_SUMMER
		and Outfits.state("spring", false) == Outfits.STATE_SUMMER and not Outfits.enabled,
		"With the pilot off, state() is summer except Christmas in winter")
	var legacy_ok := true
	for season in ["spring", "summer", "autumn", "winter"]:
		for christmas_flag in [false, true]:
			if Outfits.dress_for(season, christmas_flag) != (1 if christmas_flag else 0):
				legacy_ok = false
	check.call(legacy_ok, "With the pilot off, dress_for() returns today's cap flag as a number for every season")
	check.call(Outfits.outfit(0, Outfits.STATE_WINTER) == Outfits.outfit(0, Outfits.STATE_WINTER)
		and Outfits.outfit(0, Outfits.STATE_SUMMER).is_empty() and Outfits.outfit(17, Outfits.STATE_SUMMER).is_empty()
		and Outfits.has_outfit(2, Outfits.STATE_WINTER) and not Outfits.has_outfit(2, Outfits.STATE_SUMMER)
		and Outfits.normalize_dress(2, 121) == 0 and Outfits.normalize_dress(8, Outfits.DRESS_SPRING) == 0
		and Outfits.outfit(8, Outfits.STATE_CHRISTMAS).headwear == "santa" and Outfits.outfit(8, Outfits.STATE_WINTER).headwear == "keep",
		"outfit() is deterministic, empty where unchanged, swaps the railway cap at Christmas, and dress keys normalize")
	var mutable: Dictionary = Outfits.outfit(0, Outfits.STATE_WINTER)
	mutable["layer"] = "broken"
	check.call(Outfits.outfit(0, Outfits.STATE_WINTER).layer == "coat", "outfit() returns a copy the caller cannot poison")
	# Production identity while off: legacy dresses build the same vertices as the
	# view cache filled by the earlier legacy checks, and 2D legacy wins over dress.
	var local := ModelLOD.new()
	local.configure(view)
	for look in Looks.count():
		for dress in [0, 1]:
			for lod in 3:
				var fresh_mesh: Mesh = local.mesh("person", shirt, lod, look, dress).mesh
				var cached_mesh: Mesh = view.model_lod.mesh("person", shirt, lod, look, dress).mesh
				check.call(_same_points(fresh_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], cached_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
					and fresh_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] == cached_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR],
					"Disabled pilot look %d dress %d LOD %d is bit-identical to the production mesh" % [look, dress, lod])
	for look in Looks.count():
		for christmas_flag in [false, true]:
			var legacy_canvas := CanvasCounter.new()
			CharacterArt.draw_character(legacy_canvas, "person", shirt, christmas_flag, look)
			var explicit_canvas := CanvasCounter.new()
			CharacterArt.draw_character(explicit_canvas, "person", shirt, christmas_flag, look, 1 if christmas_flag else 0)
			check.call(legacy_canvas.signature == explicit_canvas.signature and legacy_canvas.calls == explicit_canvas.calls,
				"The disabled 2D look %d christmas=%s matches its explicit legacy dress" % [look, str(christmas_flag)])
	# Enabled: the seasonal dress mapping and shapes.
	Outfits.enabled = true
	check.call(Outfits.dress_for("spring", false) == 2 and Outfits.dress_for("autumn", false) == 3
		and Outfits.dress_for("winter", false) == 4 and Outfits.dress_for("winter", true) == 5
		and Outfits.dress_for("summer", false) == Outfits.DRESS_SEASONAL_SUMMER
		and Outfits.normalize_dress(3, Outfits.DRESS_SEASONAL_SUMMER) == Outfits.DRESS_SEASONAL_SUMMER
		and Outfits.normalize_dress(0, Outfits.DRESS_SEASONAL_SUMMER) == 0
		and Outfits.dress_for("summer", true) == 1 and Outfits.state("winter", true) == Outfits.STATE_CHRISTMAS,
		"Enabled, dress_for() maps the seasons; Christmas outside winter stays the legacy cap dress")
	# The differ-baseline is the legacy summer mesh from a cache warmed with
	# the switch off, so it never depends on what earlier checks built.
	var baseline_cache := ModelLOD.new()
	baseline_cache.configure(view)
	for look in Looks.count():
		Outfits.enabled = false
		var summer_mesh: Mesh = baseline_cache.mesh("person", shirt, 0, look, 0).mesh
		Outfits.enabled = true
		for dress in [0, 2, 3, 4, 5, 6]:
			var outfit: Dictionary = Outfits.outfit(look, Outfits.dress_state(dress)) if dress >= 2 else {}
			var knit_on := String(outfit.get("headwear", "keep")) == "knit"
			for lod in 3:
				var template: Dictionary = view.model_lod.mesh("person", shirt, lod, look, dress)
				var mesh: Mesh = template.mesh
				var arrays: Array = mesh.surface_get_arrays(0)
				var box: AABB = mesh.get_aabb()
				var label := "look %d dress %d LOD %d" % [look, dress, lod]
				check.call(_triangles(mesh) <= budgets[lod], "Seasonal %s stays within %d triangles (%d)" % [label, budgets[lod], _triangles(mesh)])
				check.call(mesh.get_surface_count() == 1 and template.material == view.vertex_material()
					and template.material is BaseMaterial3D and template.material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "Seasonal %s is one surface with the shared opaque vertex material" % label)
				check.call(box.position.y >= -0.001 and box.position.y <= 0.001, "Seasonal %s keeps its feet on y = 0" % label)
				var chest := _chest_exact(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_COLOR], shirt, lod)
				var minimum_chest := 1 if lod > 0 or (bool(outfit.get("trim", false)) and dress == 2) else 2
				if lod == 2 and String(outfit.get("layer", "")) in ["jacket", "sweater"] and bool(outfit.get("trim", false)):
					minimum_chest = 1
				check.call(chest >= minimum_chest, "Seasonal %s keeps the exact clothes colour on the chest (%d)" % [label, chest])
				if knit_on and lod == 0:
					# The taller kulich with its pom-pom tops at about 0.67 m,
					# still under the Christmas cap tip (0.71 m).
					check.call(box.size.y <= 0.68, "Seasonal %s knitted cap stays under the Christmas cap height (%.3f)" % [label, box.size.y])
				elif dress == 5:
					check.call(box.size.y <= 0.72 and _has_colour(arrays[Mesh.ARRAY_COLOR], Color("c8322b")), "Seasonal %s wears the red Christmas cap" % label)
				elif dress < 2 or not knit_on:
					check.call(box.size.y <= 0.586, "Seasonal %s stays within the seat height without a winter cap (%.3f)" % [label, box.size.y])
				if lod == 0 and bool(outfit.get("scarf", false)):
					check.call(_has_colour(arrays[Mesh.ARRAY_COLOR], outfit.scarf_color), "Seasonal %s paints its scarf" % label)
				if lod == 0 and bool(outfit.get("mittens", false)):
					check.call(_has_colour(arrays[Mesh.ARRAY_COLOR], outfit.mitten_color), "Seasonal %s paints its mittens" % label)
				if lod == 0 and String(outfit.get("boots", "low")) == "tall":
					check.call(_has_boot_leg(mesh), "Seasonal %s paints tall boots on the leg" % label)
				if lod == 0 and dress >= 2:
					# A dress that normalizes to summer, or an outfit with no visual
					# effect (e.g. a spring entry repeating the summer clothes),
					# must stay identical to the summer mesh; everything else differs.
					var nd: int = Outfits.normalize_dress(look, dress)
					var expect_different: bool = nd != 0 and _outfit_visible(outfit, Looks.look(look).clothes, false)
					if dress == Outfits.DRESS_SEASONAL_SUMMER:
						# Seasonal summer differs only where the base sleeves are
						# long (overalls/dresses already end short: no-op there).
						expect_different = nd == dress and Looks.look(look).clothes != 2 and Looks.look(look).clothes != 3
					check.call(_different_from(mesh, summer_mesh) == expect_different, "Seasonal %s %s from the summer look" % [label, "differs" if expect_different else "matches"])
			if knit_on:
				# Above 0.56 m only the kulich dome itself lives; lower down the
				# accent colour can legitimately appear (pigtail ties, collar).
				var winter_mesh: Mesh = view.model_lod.mesh("person", shirt, 0, look, dress).mesh
				check.call(_has_colour_above(winter_mesh, outfit.knit_color, 0.56), "Look %d winter knitted cap paints above the forehead" % look)
				var christmas_mesh: Mesh = view.model_lod.mesh("person", shirt, 0, look, 5).mesh
				check.call(not _has_colour_above(christmas_mesh, outfit.knit_color, 0.56), "Look %d Christmas cap replaces the knitted cap (one cap)" % look)
	# The railway spring outfit is unchanged by design, at every LOD.
	for lod in 3:
		check.call(_same_points(view.model_lod.mesh("person", shirt, lod, 8, 2).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
			view.model_lod.mesh("person", shirt, lod, 8, 0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]),
			"Railway spring LOD %d keeps the summer uniform geometry" % lod)
	# Recolour parity of the seasonal states against the full concrete build.
	# Black joins at LOD 2: darkened black equals black, so any colour-equality
	# shortcut in the far builder would diverge between the two build flavours.
	var builder := CharacterModels.new()
	var recolour := ModelLOD.new()
	recolour.configure(view)
	for look in Looks.count():
		for dress in [2, 3, 4, 5, 6]:
			for colour in [shirt, Color("648fc0"), Color(0, 0, 0)]:
				for lod in 3:
					if colour == Color(0, 0, 0) and lod != 2: continue
					var fast: Mesh = recolour.mesh("person", colour, lod, look, dress).mesh
					var model: Node3D = builder.build(view, "person", colour, lod, dress, look)
					view.pack_meshes(model)
					var reference: Mesh = (model.get_child(0) as MeshInstance3D).mesh
					var a: Array = fast.surface_get_arrays(0)
					var b: Array = reference.surface_get_arrays(0)
					var worst := 0.0
					var ca: PackedColorArray = a[Mesh.ARRAY_COLOR]
					var cb: PackedColorArray = b[Mesh.ARRAY_COLOR]
					if ca.size() == cb.size():
						for i in ca.size():
							worst = maxf(worst, maxf(maxf(absf(ca[i].r - cb[i].r), absf(ca[i].g - cb[i].g)), maxf(absf(ca[i].b - cb[i].b), absf(ca[i].a - cb[i].a))))
					check.call(_same_points(a[Mesh.ARRAY_VERTEX], b[Mesh.ARRAY_VERTEX]) and a[Mesh.ARRAY_INDEX] == b[Mesh.ARRAY_INDEX]
						and _points_difference(a[Mesh.ARRAY_NORMAL], b[Mesh.ARRAY_NORMAL]) <= 1.0 / 255.0 + 0.000001 and worst <= 1.0 / 255.0 + 0.000001,
						"Seasonal look %d dress %d LOD %d recolour matches the full build" % [look, dress, lod])
					view.payload_root.remove_child(model)
					model.queue_free()
	# The 2D seasonal portraits draw, differ from summer where the outfit has a
	# visible effect, and replay identically from the dressed cache.
	for look in Looks.count():
		var summer_canvas := CanvasCounter.new()
		CharacterArt.draw_character(summer_canvas, "person", shirt, false, look, 0)
		for dress in [2, 3, 4, 5]:
			var canvas := CanvasCounter.new()
			CharacterArt.draw_character(canvas, "person", shirt, false, look, dress)
			var same := canvas.signature == summer_canvas.signature
			var outfit_2d: Dictionary = Outfits.outfit(look, Outfits.dress_state(dress))
			var unchanged: bool = Outfits.normalize_dress(look, dress) == 0 or not _outfit_visible(outfit_2d, Looks.look(look).clothes, true)
			check.call(canvas.calls > 0 and (same if unchanged else not same),
				"The 2D look %d dress %d draws%s" % [look, dress, " unchanged (no visible outfit effect)" if unchanged else " differently from summer"])
	# Messy hair (style 2) must not poke out of the seasonal Santa dome sides:
	# the three tuft polygons disappear at dress 5, while the legacy dress 1
	# keeps them (its pixels are fingerprinted against 0.34.0).
	for look in [7, 11]:
		var hair_html := Looks.hair(Looks.look(look).hair_color).to_html()
		var legacy := CanvasCounter.new()
		CharacterArt.draw_character(legacy, "person", shirt, false, look, 1)
		var seasonal := CanvasCounter.new()
		CharacterArt.draw_character(seasonal, "person", shirt, false, look, 5)
		var legacy_tufts := legacy.signature.split("g" + hair_html).size() - 1
		var seasonal_tufts := seasonal.signature.split("g" + hair_html).size() - 1
		check.call(legacy_tufts == 3 and seasonal_tufts == legacy_tufts - 3,
			"The 2D look %d messy tufts stay out of the seasonal Santa cap (legacy %d, seasonal %d)" % [look, legacy_tufts, seasonal_tufts])
	for look in Looks.count():
		# Cached replay must equal a direct uncached drawing (not another cache hit).
		CharacterArt.cached_looks = false
		var direct := BatchCanvas.new(null)
		direct.draw_set_transform(Vector2(10, 20), 0.3)
		CharacterArt.draw_character(direct, "person", shirt, false, look, 4)
		CharacterArt.cached_looks = true
		var first := BatchCanvas.new(null)
		first.draw_set_transform(Vector2(10, 20), 0.3)
		CharacterArt.draw_character(first, "person", shirt, false, look, 4)
		var again := BatchCanvas.new(null)
		again.draw_set_transform(Vector2(10, 20), 0.3)
		CharacterArt.draw_character(again, "person", shirt, false, look, 4)
		check.call(first.recorded() == direct.recorded() and again.recorded() == direct.recorded(),
			"The cached 2D winter look %d matches the direct drawing" % look)
	CharacterArt.cached_looks = true
	Outfits.enabled = true
	view.christmas = false


## Whether an outfit changes anything visible: a covering layer, a scarf,
## mittens, a changed headwear or tights always do; tall boots count in 3D
## always and in 2D only where the portrait shows legs (dress looks).
static func _outfit_visible(outfit: Dictionary, clothes: int, two_d: bool) -> bool:
	if outfit.is_empty():
		return false
	if String(outfit.get("layer", "none")) != "none":
		return true
	if bool(outfit.get("scarf", false)) or bool(outfit.get("mittens", false)):
		return true
	if String(outfit.get("headwear", "keep")) != "keep":
		return true
	if outfit.has("tights"):
		return true
	return String(outfit.get("boots", "low")) == "tall" and (not two_d or clothes == 3)


## Cache retention in production: only the current and the previous dress keep
## their shapes and variants; older dresses are released when the dress moves
## on. A partially prepared abandoned dress never counts as ready, returning
## to it completes it, and a world reset clears the seasonal shapes too.
static func _cache_retention_checks(view, check: Callable) -> void:
	Outfits.enabled = true
	var cache := ModelLOD.new()
	cache.configure(view)
	var poses: Array = view.source.read_payloads()
	var first_person: Object = null
	for pose in poses:
		if pose.kind == "person":
			first_person = pose
			break
	check.call(first_person != null, "The retention check finds a person pose")
	if first_person == null:
		return
	var look: int = Looks.normalize(first_person.look)
	cache.prepare_person_shapes(poses, 4, WHOLE_PASS_US)
	check.call(cache.person_shapes_ready(look, 4), "Winter shapes prepare for look %d" % look)
	# A variant of the winter dress exists now; it must survive one dress change
	# (it is the previous dress then) and go at the next.
	cache.mesh("person", Color("cf825b"), 0, look, 4)
	cache.prepare_person_shapes(poses, 3, WHOLE_PASS_US)
	check.call(cache.person_shapes_ready(look, 4) and cache.person_shapes_ready(look, 3), "The previous dress stays retained after one change")
	cache.prepare_person_shapes(poses, 2, WHOLE_PASS_US)
	var kept_winter_shape := false
	var kept_winter_variant := false
	for key in cache.shapes.keys():
		if key[0] == look and key[2] == Outfits.normalize_dress(look, 4):
			kept_winter_shape = true
	for key in cache.templates.keys():
		if key is Array and key.size() == 6 and key[0] == "person" and key[5] == look and key[3] == Outfits.normalize_dress(look, 4):
			kept_winter_variant = true
	check.call(not kept_winter_shape and not kept_winter_variant, "Shapes and variants of a dress two steps back are released")
	check.call(cache.person_shapes_ready(look, 3) and cache.person_shapes_ready(look, 2), "Current and previous dresses stay ready")
	# Rapid changes: a sliced winter preparation abandoned for autumn must not
	# read as ready, and returning to winter completes it.
	var rapid := ModelLOD.new()
	rapid.configure(view)
	rapid.prepare_person_shapes(poses, 4, 1)
	rapid.prepare_person_shapes(poses, 3, WHOLE_PASS_US)
	check.call(not rapid.person_shapes_ready(look, 4), "An abandoned partial preparation does not count as ready")
	rapid.prepare_person_shapes(poses, 4, WHOLE_PASS_US)
	check.call(rapid.person_shapes_ready(look, 4), "Returning to a dress completes its preparation")
	rapid.release_world_cache()
	check.call(rapid.person_shape_count() == 0 and rapid.pending_person_shapes(poses, 4) > 0, "A world reset clears the seasonal shapes too")
	# A colour change reuses the dressed shape: same vertices, recoloured.
	var first: Mesh = cache.mesh("person", Color("cf825b"), 0, look, 3).mesh
	var second: Mesh = cache.mesh("person", Color("648fc0"), 0, look, 3).mesh
	var fa: Array = first.surface_get_arrays(0)
	var sa: Array = second.surface_get_arrays(0)
	check.call(_same_points(fa[Mesh.ARRAY_VERTEX], sa[Mesh.ARRAY_VERTEX]) and fa[Mesh.ARRAY_COLOR] != sa[Mesh.ARRAY_COLOR],
		"A colour change recolours the dressed shape without rebuilding it")


## Explicit cache scenarios (Character Art V-B): (a) a cold season change
## prepares every look from an empty cache, (c) toggling Christmas during an
## ongoing preparation abandons the stale request (d) and completes when
## switched back on, (b) rapid spring-summer-autumn-winter changes end with
## everyone in winter and the shape cache bounded to the current plus the
## previous dress (e), and (g) a colour change after the switch recolours the
## dressed shape. Scenarios (e) variant LRU and (f) world reset live in
## `_cache_checks` and `_cache_retention_checks`.
static func _cache_scenario_checks(view, check: Callable) -> void:
	Outfits.enabled = true
	var poses: Array = []
	for look in Looks.count():
		var pose := FakePose.new()
		pose.look = look
		poses.append(pose)
	# (a) Cold season change: an empty cache needs every look, then finishes.
	var cold := ModelLOD.new()
	cold.configure(view)
	check.call(cold.pending_person_shapes(poses, 4) == Looks.count(), "A cold cache needs every look in winter")
	for i in 400:
		if cold.pending_person_shapes(poses, 4) == 0:
			break
		cold.prepare_person_shapes(poses, 4)
	var all_ready := true
	for look in Looks.count():
		all_ready = all_ready and cold.person_shapes_ready(look, 4)
	check.call(all_ready, "A cold winter preparation finishes for all 18 looks")
	# (c)+(d) Christmas off and on again during a sliced preparation.
	var toggle := ModelLOD.new()
	toggle.configure(view)
	toggle.prepare_person_shapes(poses, 5, 1)
	check.call(toggle.pending_person_shapes(poses, 5) > 0, "A sliced Christmas preparation is still pending after one tiny batch")
	toggle.prepare_person_shapes(poses, 4, 1)
	check.call(toggle.pending_person_shapes(poses, 5) > 0 and not toggle.person_shapes_ready(1, 5), "Switching Christmas off mid-preparation abandons the stale Christmas request")
	for i in 400:
		if toggle.pending_person_shapes(poses, 5) == 0:
			break
		toggle.prepare_person_shapes(poses, 5)
	check.call(toggle.pending_person_shapes(poses, 5) == 0, "Switching Christmas back on completes its preparation")
	# (b) Rapid repeated changes in consecutive batches: spring, summer,
	# autumn, winter – each abandoned after a single shape.
	var rapid := ModelLOD.new()
	rapid.configure(view)
	for dress in [2, 0, 3, 4]:
		rapid.prepare_person_shapes(poses, dress, 1)
	for i in 400:
		if rapid.pending_person_shapes(poses, 4) == 0:
			break
		rapid.prepare_person_shapes(poses, 4)
	var winter_ready := true
	for look in Looks.count():
		winter_ready = winter_ready and rapid.person_shapes_ready(look, 4)
	check.call(winter_ready, "After spring-summer-autumn-winter in consecutive batches everyone is dressed for winter")
	check.call(not rapid.person_shapes_ready(0, 2) and not rapid.person_shapes_ready(0, 0), "Abandoned spring and summer preparations do not count as ready")
	var bounded := rapid.person_shape_count() <= 2 * Looks.count() * 3
	for key in rapid.shapes.keys():
		if key[2] != Outfits.normalize_dress(key[0], 4) and key[2] != Outfits.normalize_dress(key[0], 3):
			bounded = false
	check.call(bounded, "After rapid changes the shape cache holds at most the current and previous dress (%d shapes)" % rapid.person_shape_count())
	# (g) A colour change after the season switch recolours the winter shape.
	var shapes_before := rapid.person_shape_count()
	var first: Mesh = rapid.mesh("person", Color("cf825b"), 0, 1, 4).mesh
	var second: Mesh = rapid.mesh("person", Color("648fc0"), 0, 1, 4).mesh
	var fa: Array = first.surface_get_arrays(0)
	var sa: Array = second.surface_get_arrays(0)
	check.call(_same_points(fa[Mesh.ARRAY_VERTEX], sa[Mesh.ARRAY_VERTEX]) and fa[Mesh.ARRAY_COLOR] != sa[Mesh.ARRAY_COLOR] and rapid.person_shape_count() == shapes_before,
		"A colour change after the season switch recolours the winter shape without rebuilding it")
	# A pruned dress must lose its readiness bits with its shapes: returning to
	# it prepares sliced again instead of trusting a stale mask and building
	# synchronously in character(). Covers a fully prepared dress (winter,
	# pruned by two changes) and a partially prepared one (Christmas).
	var mask_cache := ModelLOD.new()
	mask_cache.configure(view)
	for i in 400:
		if mask_cache.pending_person_shapes(poses, 4) == 0:
			break
		mask_cache.prepare_person_shapes(poses, 4)
	mask_cache.prepare_person_shapes(poses, 3, WHOLE_PASS_US)
	mask_cache.prepare_person_shapes(poses, 2, WHOLE_PASS_US)
	var winter_bits := 0
	var winter_mask: PackedByteArray = mask_cache._ready_masks[4]
	for look in Looks.count():
		if look < winter_mask.size():
			winter_bits |= winter_mask[look]
	var winter_shapes := 0
	for key in mask_cache.shapes.keys():
		if key[2] == 4:
			winter_shapes += 1
	check.call(winter_bits == 0 and winter_shapes == 0 and not mask_cache.person_shapes_ready(0, 4),
		"Pruning winter drops its shapes and its readiness bits together")
	mask_cache.prepare_person_shapes(poses, 4, 1)
	var rebuilt_winter := 0
	for key in mask_cache.shapes.keys():
		if key[2] == 4:
			rebuilt_winter += 1
	check.call(rebuilt_winter == 1 and mask_cache.pending_person_shapes(poses, 4) > 0,
		"Returning to a pruned dress prepares sliced (one shape in a tiny batch), not synchronously")
	var partial := ModelLOD.new()
	partial.configure(view)
	partial.prepare_person_shapes(poses, 5, 1)
	partial.prepare_person_shapes(poses, 4, WHOLE_PASS_US)
	partial.prepare_person_shapes(poses, 3, WHOLE_PASS_US)
	var partial_mask: PackedByteArray = partial._ready_masks[5]
	var partial_bits: int = partial_mask[0] if partial_mask.size() > 0 else 0
	check.call(partial_bits == 0 and not partial.person_shapes_ready(0, 5),
		"Pruning a partially prepared Christmas drops its partial readiness bits")
	# The seasonal summer geometry must not depend on the order the switch was
	# used: on one cache instance, off-then-on and on-then-off both give the
	# legacy mesh while off and the dressed mesh while on.
	for look in [3, 9, 15]:
		var order_cache := ModelLOD.new()
		order_cache.configure(view)
		Outfits.enabled = false
		var legacy_first: Array = order_cache.mesh("person", Color("cf825b"), 0, look, 0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		Outfits.enabled = true
		var dressed: Array = order_cache.mesh("person", Color("cf825b"), 0, look, Outfits.DRESS_SEASONAL_SUMMER).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		Outfits.enabled = false
		var legacy_again: Array = order_cache.mesh("person", Color("cf825b"), 0, look, 0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var reverse_cache := ModelLOD.new()
		reverse_cache.configure(view)
		Outfits.enabled = true
		var dressed_first: Array = reverse_cache.mesh("person", Color("cf825b"), 0, look, Outfits.DRESS_SEASONAL_SUMMER).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		# Key 0 must hold the plain geometry even when built with the switch
		# on: geometry derives from the dress alone, never from the switch.
		var plain_enabled: Array = reverse_cache.mesh("person", Color("cf825b"), 0, look, 0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		Outfits.enabled = false
		var legacy_after: Array = reverse_cache.mesh("person", Color("cf825b"), 0, look, 0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		Outfits.enabled = true
		# Look 9's overalls already have short base sleeves, so its dressed
		# summer geometry legitimately equals the legacy one; the other two
		# looks must differ. Order independence is the point for all three.
		var differs := not _same_points(legacy_first, dressed)
		check.call(_same_points(legacy_first, legacy_again) and _same_points(legacy_first, legacy_after)
			and _same_points(plain_enabled, legacy_first)
			and _same_points(dressed, dressed_first) and differs == (look != 9),
			"Look %d summer geometry follows the switch in both use orders on one cache" % look)
	# A dress a live figure still displays survives pruning (complete LOD set,
	# readiness bits intact) so an LOD change on that figure cannot force a
	# synchronous build; once it swaps away, the next change prunes it.
	var shown_cache := ModelLOD.new()
	shown_cache.configure(view)
	for i in 400:
		if shown_cache.pending_person_shapes(poses, 4) == 0:
			break
		shown_cache.prepare_person_shapes(poses, 4)
	shown_cache.set_displayed_dresses({0: 4, 1: 4})
	shown_cache.prepare_person_shapes(poses, 5, WHOLE_PASS_US)
	shown_cache.prepare_person_shapes(poses, 3, WHOLE_PASS_US)
	var shown_winter := {0: 0, 1: 0, 2: 0}
	for key in shown_cache.shapes.keys():
		if key[2] == 4 and shown_winter.has(key[0]):
			shown_winter[key[0]] += 1
	var shown_mask: PackedByteArray = shown_cache._ready_masks[4]
	var shown_bits: int = shown_mask[0] if shown_mask.size() > 0 else 0
	var pruned_bits: int = shown_mask[2] if shown_mask.size() > 2 else 0
	check.call(shown_winter[0] == 3 and shown_winter[1] == 3 and shown_winter[2] == 0 and shown_bits == 7 and pruned_bits == 0,
		"Retention keeps the full set of a still-displayed dress and prunes the rest")
	var built_before := shown_cache.shapes_built
	shown_cache.mesh("person", Color("cf825b"), 1, 0, 4)
	check.call(shown_cache.shapes_built == built_before, "An LOD change on a still-displayed dress builds no shape synchronously")
	shown_cache.set_displayed_dresses({})
	shown_cache.prepare_person_shapes(poses, 2, WHOLE_PASS_US)
	var left_winter := 0
	for key in shown_cache.shapes.keys():
		if key[2] == 4:
			left_winter += 1
	check.call(left_winter == 0, "Once displayed figures swap away, their old dress is pruned")


## A real season switch through the public player path: the season and
## Christmas change through Main's setters while the 2D map is shown (the 2D
## figures redraw by themselves), then returning to 3D through ViewMode keeps
## the old dress visible until the sliced preparation finishes and puts EVERY
## tracked person into the new dress. A rapid Christmas off/on during the
## preparation settles on the Christmas dress with the right mesh and colour.
static func _season_switch_checks(view, check: Callable) -> void:
	Outfits.enabled = true
	var world = view.source
	var main = view.get_parent()
	check.call(main != null and main.has_method("set_view_mode") and main.has_method("_set_christmas"), "The season integration test drives the real Main view-mode path")
	if main == null or not main.has_method("set_view_mode"):
		return
	var tree: SceneTree = view.get_tree()
	# Production wiring: season/Christmas setters push history, which notifies
	# the edited signal the 3D view rebuilds from. Test worlds disable history,
	# so enable it here (and restore it below) instead of calling rebuilds.
	main.record_object_history = true
	# Two extra people (looks 1 and 10) next to the harness person, so the
	# switch is verified on every tracked payload, not just one.
	var extras: Array = []
	for look in [1, 10]:
		var item := Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = Color("cf825b")
		item.look = look
		main._cargo_layer.add_child(item)
		main._cargo.append(item)
		item.place(main._station, Vector2(-210 + extras.size() * 60, -48), false)
		extras.append(item)
	main._set_season("summer")
	main.set_calendar_month(1)
	main._set_christmas(false)
	main.set_view_mode(1)
	while main.view_mode != null and main.view_mode.preparing:
		await tree.process_frame
	var vm_view = main.view_mode.view
	check.call(vm_view != null and vm_view.model_lod_enabled, "ViewMode builds the 3D view with model LOD for the season switch")
	if vm_view == null:
		main.set_view_mode(0)
		return
	await _await_dress_prepared(vm_view, Outfits.dress_for("summer", false), tree, check)
	var tracked := {}
	for id in vm_view._payload_looks:
		var payload_look = vm_view._payload_looks[id]
		if payload_look.kind == "person":
			tracked[id] = payload_look.look
	check.call(tracked.size() >= 3, "The season switch tracks every person payload (%d people)" % tracked.size())
	# Back to the map; change the season through Main only. The 2D figures
	# must redraw in the new dress without any manual queue_redraw.
	main.set_view_mode(0)
	for i in 3:
		await tree.process_frame
	main._set_season("winter")
	main.set_calendar_month(1)
	main._set_christmas(false)
	for i in 6:
		await tree.process_frame
	check.call(extras[0]._drawn_dress == Outfits.dress_for("winter", false), "The 2D figure redraws in the winter dress after the map season change")
	# Return to 3D: the warm rebuild must not sync-build the new dress; the
	# old dress stays visible while preparation is sliced.
	main.set_view_mode(1)
	while main.view_mode != null and main.view_mode.preparing:
		await tree.process_frame
	var poses: Array = vm_view.source.read_payloads()
	var pending_at_entry: int = vm_view.model_lod.pending_person_shapes(poses, 4)
	var still_old := 0
	for id in tracked:
		if vm_view.payloads.has(id) and int(vm_view.payloads[id].get_meta("character_dress", -1)) != Outfits.normalize_dress(tracked[id], 4):
			still_old += 1
	check.call(pending_at_entry > 0 and still_old > 0, "Returning to 3D keeps the old dress while winter prepares sliced (pending %d, still old %d)" % [pending_at_entry, still_old])
	await _await_dress_prepared(vm_view, 4, tree, check)
	var winter_meshes := {}
	for id in tracked:
		if vm_view.payloads.has(id):
			winter_meshes[id] = vm_view.payloads[id].get_child(0).mesh
	var stale := _stale_people(vm_view, tracked, 4)
	check.call(tracked.size() > 0 and stale == 0, "Every tracked person wears the winter dress in 3D (stale %d)" % stale)
	# Rapid Christmas off/on while the preparation is still running: drive it
	# through Main setters and let the running ViewMode react per frame.
	main.set_calendar_month(12)
	main._set_christmas(true)
	await tree.process_frame
	# The toggle-off below must happen while the Christmas preparation is
	# genuinely under way: at least one Christmas shape built, more pending.
	var christmas_shapes := 0
	var christmas_pending := 0
	for i in 120:
		vm_view.sync()
		await tree.process_frame
		christmas_shapes = 0
		for key in vm_view.model_lod.shapes.keys():
			if key[2] == 5:
				christmas_shapes += 1
		christmas_pending = vm_view.model_lod.pending_person_shapes(vm_view.source.read_payloads(), 5)
		if christmas_shapes > 0 and christmas_pending > 0:
			break
	check.call(christmas_shapes > 0 and christmas_pending > 0, "Christmas preparation is genuinely under way before toggling off (%d shapes built, %d looks pending)" % [christmas_shapes, christmas_pending])
	main._set_christmas(false)
	await tree.process_frame
	main._set_christmas(true)
	while main.view_mode != null and main.view_mode.preparing:
		await tree.process_frame
	await _await_dress_prepared(vm_view, 5, tree, check)
	stale = _stale_people(vm_view, tracked, 5)
	var mesh_and_colour_ok := stale == 0
	var toggle_detail := "stale=%d" % stale
	for id in tracked:
		if not vm_view.payloads.has(id):
			mesh_and_colour_ok = false
			toggle_detail += " missing=%s" % id
			continue
		var mesh: Mesh = vm_view.payloads[id].get_child(0).mesh
		var own_look = vm_view._payload_looks.get(id)
		var own_colour: Color = own_look.color if own_look != null else Color("cf825b")
		if mesh == winter_meshes.get(id) or not _has_colour(mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR], own_colour):
			mesh_and_colour_ok = false
			toggle_detail += " id=%s same_mesh=%s look=%s colour=%s meta=%s;" % [id, mesh == winter_meshes.get(id), tracked[id], own_colour.to_html(), vm_view.payloads[id].get_meta("character_dress", -1)]
	check.call(mesh_and_colour_ok, "After a rapid Christmas toggle everyone wears the Christmas dress with the new mesh and the exact clothes colour (%s)" % toggle_detail)
	# Restore summer and the map, and remove the extra people.
	main._set_christmas(false)
	main.set_calendar_month(1)
	main._set_season("summer")
	main.set_view_mode(0)
	for i in 3:
		await tree.process_frame
	for item in extras:
		main._cargo.erase(item)
		item.queue_free()
	main.record_object_history = false
	view.sync()


static func _await_dress_prepared(vm_view, dress: int, tree: SceneTree, check: Callable) -> void:
	var poses: Array = vm_view.source.read_payloads()
	# Sync drives the dirty-flag rebuild (which slices over frames) and the
	# sliced shape preparation; the swap lands in a sync after both finish.
	for i in 900:
		vm_view.sync()
		await tree.process_frame
		if not vm_view.build_running and vm_view.model_lod.pending_person_shapes(poses, dress) == 0:
			break
	# Prepared is not swapped: the budgeted node swaps may need further syncs
	# (a fixed pair is not enough on a slow runner). Wait, bounded, until the
	# view reports the dress as settled.
	for i in 60:
		vm_view.sync()
		await tree.process_frame
		if vm_view._dress_settled == dress:
			break
	check.call(vm_view._dress_settled == dress, "Dress %d settles within the bounded syncs" % dress)


static func _stale_people(vm_view, tracked: Dictionary, dress: int) -> int:
	var stale := 0
	for id in tracked:
		if not vm_view.payloads.has(id) or int(vm_view.payloads[id].get_meta("character_dress", -1)) != Outfits.normalize_dress(tracked[id], dress):
			stale += 1
	return stale

## Scenario (h): the season changes while the 3D view is inactive (the 2D map
## is shown, so ViewMode does not sync the 3D view at all). On returning to 3D
## through ViewMode the view adopts the new dress, preparation finishes, and
## no person payload stays in the old dress.
static func _inactive_season_checks(view, check: Callable) -> void:
	Outfits.enabled = true
	var main = view.get_parent()
	check.call(main != null and main.has_method("set_view_mode"), "The inactive-view scenario drives the real Main view-mode path")
	if main == null or not main.has_method("set_view_mode"):
		return
	var tree: SceneTree = view.get_tree()
	main._set_season("summer")
	main.set_calendar_month(1)
	main._set_christmas(false)
	main.set_view_mode(1)
	while main.view_mode != null and main.view_mode.preparing:
		await tree.process_frame
	var vm_view = main.view_mode.view
	if vm_view == null:
		main.set_view_mode(0)
		return
	await _await_dress_prepared(vm_view, Outfits.dress_for("summer", false), tree, check)
	var tracked := {}
	for id in vm_view._payload_looks:
		var payload_look = vm_view._payload_looks[id]
		if payload_look.kind == "person":
			tracked[id] = payload_look.look
	main.set_view_mode(0)
	for i in 3:
		await tree.process_frame
	main._set_season("winter")
	main.set_calendar_month(1)
	main._set_christmas(false)
	for i in 3:
		await tree.process_frame
	# Inactive: ViewMode does not sync the 3D view in MAP mode, so it must
	# still report (and show) the summer dress.
	check.call(vm_view.person_dress == Outfits.dress_for("summer", false), "While the 3D view is inactive it still reports the summer dress")
	main.set_view_mode(1)
	while main.view_mode != null and main.view_mode.preparing:
		await tree.process_frame
	await _await_dress_prepared(vm_view, 4, tree, check)
	var stale := _stale_people(vm_view, tracked, 4)
	check.call(tracked.size() > 0 and stale == 0, "After returning to 3D nobody stays in the old dress (people %d, stale %d)" % [tracked.size(), stale])
	main.set_view_mode(0)
	main._set_season("summer")
	for i in 3:
		await tree.process_frame
	view.sync()

## Scenario (i): technique and limit change while the 3D view is inactive
## (2D map). On return, the preparation path runs a LOD pass BEFORE the
## first sync; the LOD hook must not attach the new technique to the
## stale holders (that would spawn shader instances past the lowered
## limit before the mode-change rebuild). Driven through the real
## Main.set_view_mode return path; only frame awaits drive the view
## (no manual syncs that would mask the ordering).
static func _inactive_return_walk_checks(view, world, tree: SceneTree, check: Callable) -> void:
	var main = view.get_parent()
	check.call(main != null and main.has_method("set_view_mode"), "The inactive-return scenario drives the real Main view-mode path")
	if main == null or not main.has_method("set_view_mode"):
		return
	main.set_view_mode(1)
	while main.view_mode != null and main.view_mode.preparing:
		await tree.process_frame
	var vm_view = main.view_mode.view
	if vm_view == null:
		main.set_view_mode(0)
		return
	var season_saved: String = vm_view.season
	vm_view.options.person_walk_request = "rigid"
	vm_view.options.animal_walk_request = "off"
	vm_view.options.person_walk_max_animated = 32
	vm_view.sync()
	vm_view.sync()
	var center2d := Vector2(1700, 500)
	var walkers: Array = []
	for i in 12:
		var at := center2d + Vector2(-80.0 + float(i) * 15.0, -30.0 + float(i % 3) * 25.0)
		var walker := _vi_person(world, shirt_color(i + 2), i % 18, at)
		walker.walk_to(at + Vector2(2000, 0), 2000.0 / 70.0)
		walkers.append(walker)
	var helper = vm_view._walk_helper()
	# Chase camera on the first walker (hidden as the cab subject; the
	# other eleven walk beside it and stay near LOD 0/1).
	main.view_mode.set_mode(2, walkers[0].get_instance_id())
	var rigid_holders := 0
	var deadline := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		vm_view.model_lod.update(720.0, true)
		vm_view.sync()
		rigid_holders = 0
		for walker2 in walkers:
			var wnode: Node3D = vm_view.payloads.get(walker2.get_instance_id())
			if wnode != null and _rigid_pivots_of(wnode).size() == 2:
				rigid_holders += 1
		if rigid_holders >= 10:
			break
	check.call(rigid_holders >= 10, "Inactive-return fixture: %d rigid holders before going to the map" % rigid_holders)
	# Into the map; change technique rigid->shader and limit 32->8 there,
	# plus a season change so the return takes the preparation path
	# (LOD pass inside _prepare, before the first _process sync).
	main.set_view_mode(0)
	for i in 2:
		await tree.process_frame
	main._set_season("winter" if season_saved != "winter" else "summer")
	main.set_calendar_month(1)
	main._set_christmas(false)
	vm_view.options.person_walk_request = "shader"
	vm_view.options.person_walk_max_animated = 8
	# Stale LOD 2 models on return: the preparation LOD pass switches
	# them back near LOD 0/1, which is what arms the pass-finished hook
	# before the first sync (the bug's exact ordering).
	for walker_leaf in walkers:
		var leaf_node: Node3D = vm_view.payloads.get(walker_leaf.get_instance_id())
		if leaf_node != null:
			vm_view.model_lod.set_character_lod(leaf_node, 2)
	for i in 2:
		await tree.process_frame
	var applies_before: int = helper.material_applies
	var physical_before_return: int = helper.physical_shader_instances()
	main.view_mode.set_mode(2, walkers[0].get_instance_id())
	# The return's LOD pass before the first sync (the preparation
	# path's ordering), driven synchronously here so no _process sync
	# can recreate the models first and mask the hook's behaviour.
	vm_view.model_lod.update(720.0, true)
	var applies_at_return: int = helper.material_applies - applies_before
	var lod_restored := 0
	for walker_lod in walkers:
		var lod_node: Node3D = vm_view.payloads.get(walker_lod.get_instance_id())
		if lod_node != null and int(lod_node.get_meta("lod_level", 2)) < 2:
			lod_restored += 1
	check.call(helper.physical_shader_instances() == physical_before_return and lod_restored >= 8,
		"LOD pass before the first sync on map return created no shader instances (%d -> %d) after real LOD switches (%d walkers back below LOD 2)" % [physical_before_return, helper.physical_shader_instances(), lod_restored])
	while main.view_mode != null and main.view_mode.preparing:
		await tree.process_frame
	var settled := false
	var stable := 0
	deadline = Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		if helper.slot_count() <= 8 and helper.physical_shader_instances() <= 8:
			stable += 1
			if stable >= 3:
				settled = true
				break
		else:
			stable = 0
	var applies_delta: int = helper.material_applies - applies_before
	var shader_present := false
	for walker3 in walkers:
		var snode: Node3D = vm_view.payloads.get(walker3.get_instance_id())
		if snode != null and snode.get_child_count() > 0 \
				and (snode.get_child(0) as MeshInstance3D).material_override is ShaderMaterial:
			shader_present = true
			break
	check.call(settled and shader_present and helper.physical_shader_instances() <= 8 \
		and applies_at_return <= 8 and applies_delta <= 16,
		"Return from the map after rigid->shader and limit 32->8 in the map: no shader instances past the new limit (holders %d, physical %d, applies at return %d, total %d)" % [helper.slot_count(), helper.physical_shader_instances(), applies_at_return, applies_delta])
	# Limit-only decrease in the map (same technique): no new physical
	# instance may appear above the pre-return count on the way back.
	vm_view.options.person_walk_max_animated = 32
	deadline = Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		if helper.physical_shader_instances() >= 10:
			break
	var phys_before: int = helper.physical_shader_instances()
	main.set_view_mode(0)
	for i in 2:
		await tree.process_frame
	vm_view.options.person_walk_max_animated = 8
	main.view_mode.set_mode(2, walkers[0].get_instance_id())
	while main.view_mode != null and main.view_mode.preparing:
		await tree.process_frame
	var max_physical_return := 0
	settled = false
	stable = 0
	deadline = Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		max_physical_return = maxi(max_physical_return, helper.physical_shader_instances())
		if helper.slot_count() <= 8 and helper.physical_shader_instances() <= 8:
			stable += 1
			if stable >= 3:
				settled = true
				break
		else:
			stable = 0
	check.call(phys_before >= 10 and settled and max_physical_return <= phys_before,
		"Limit-only decrease 32->8 in the map creates no new shader instance on return (physical before %d, max during return %d)" % [phys_before, max_physical_return])
	main.set_view_mode(0)
	for walker4 in walkers:
		world._cargo.erase(walker4)
		walker4.queue_free()
	vm_view.options.person_walk_request = "off"
	vm_view.options.person_walk_max_animated = 32
	main._set_season(season_saved)
	for i in 3:
		await tree.process_frame
	view.sync()


## Steady state must be free of the displayed-dress scan: once every payload
## wears the current dress, syncs neither iterate the payload looks for
## lagging figures nor report displayed dresses to the cache. Verified with a
## counting cache in summer and again after a winter change settles.
static func _steady_sync_checks(view, check: Callable) -> void:
	Outfits.enabled = true
	var world = view.source
	var main = view.get_parent()
	var tree: SceneTree = view.get_tree()
	var saved = view.model_lod
	var counting := CountingLOD.new()
	counting.configure(view)
	view.model_lod = counting
	# Settle the fresh cache in the current (summer) dress.
	for i in 900:
		view.sync()
		await tree.process_frame
		if view._dress_settled == view.person_dress and counting.pending_person_shapes(view.source.read_payloads(), view.person_dress) == 0:
			break
	var summer_dress: int = view.person_dress
	counting.displayed_reports = 0
	for i in 10:
		view.sync()
		await tree.process_frame
	check.call(counting.displayed_reports == 0 and view._dress_settled == summer_dress,
		"Steady summer syncs report no displayed dresses and keep the settled dress (reports %d)" % counting.displayed_reports)
	# A real dress change goes through the scan while settling...
	if main != null and main.has_method("_set_season"):
		main._set_season("winter")
	else:
		world.season = "winter"
	await view.rebuild(world)
	for i in 900:
		view.sync()
		await tree.process_frame
		if view._dress_settled == 4 and counting.pending_person_shapes(view.source.read_payloads(), 4) == 0:
			break
	counting.displayed_reports = 0
	for i in 10:
		view.sync()
		await tree.process_frame
	check.call(counting.displayed_reports == 0 and view._dress_settled == 4,
		"Steady winter syncs report no displayed dresses either (reports %d)" % counting.displayed_reports)
	# Restore summer and the production cache.
	if main != null and main.has_method("_set_season"):
		main._set_season("summer")
	else:
		world.season = "summer"
	view.model_lod = saved
	await view.rebuild(world)
	for i in 900:
		view.sync()
		await tree.process_frame
		if view._dress_settled == view.person_dress and saved.pending_person_shapes(view.source.read_payloads(), view.person_dress) == 0:
			break
	view.sync()


static func _different_from(a: Mesh, b: Mesh) -> bool:
	var aa: Array = a.surface_get_arrays(0)
	var bb: Array = b.surface_get_arrays(0)
	return aa[Mesh.ARRAY_VERTEX] != bb[Mesh.ARRAY_VERTEX] or aa[Mesh.ARRAY_COLOR] != bb[Mesh.ARRAY_COLOR]


## Tall boots repaint the leg in the boot brown, shaded by the leg's height
## paint, so the check looks for that brown (not the shoe's sole shade) in the
## band above the shoe.
static func _has_boot_leg(mesh: Mesh) -> bool:
	var arrays: Array = mesh.surface_get_arrays(0)
	var boot := Color("6b4a33").darkened(0.08)
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var point: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		if point.y < 0.075 or point.y > 0.105:
			continue
		var colour: Color = arrays[Mesh.ARRAY_COLOR][i]
		if maxf(maxf(absf(colour.r - boot.r), absf(colour.g - boot.g)), absf(colour.b - boot.b)) <= 0.05:
			return true
	return false


## Reference fingerprints from commit 0ba83e3 (0.34.0, before the seasonal pilot):
## SHA-256 of the vertex/normal/index/colour bytes of the person variant for every
## look x LOD x cap x colour, and of the recorded 2D triangles per look x cap x
## colour. Colours: 0 = cf825b, 1 = 5a3d99 (outside every palette). Generated by a
## throwaway probe on that revision; the production identity test below compares
## the current disabled-pilot output against these constants, not against another
## current generator. Exception: the cap-1 LOD 0/1 hashes were regenerated after
## the Stage 1 outward-winding fix flipped the Christmas cap triangles and their
## generated normals outward; every other key still matches 0ba83e3. These are the
## Windows constants; the exact Linux x86_64 3D reference is _FINGERPRINT_3D_LINUX
## below (2D fingerprints are unchanged across platforms).
# __FINGERPRINT_BEGIN__
const _FINGERPRINT_3D := {
	"0,0,0,0": "ef235b919908eea5d2cf95abe14b8729284994153e7a7b35210073e7e2daee6e",
	"0,0,0,1": "9fec7c1e8d17cce76afa654d9e30a5ef96f0ee71efe9247cf3a0c9c9f62e2430",
	"0,0,1,0": "906a8335dd490f5889da699b7034aa2fc6ad9624168cdb5ea7a395d4bca80727",
	"0,0,1,1": "3f24d30d68461fe45993469e6e0df0dd26b0fad1ff0e45de4684ac9062cd90fa",
	"0,1,0,0": "721a092f44b7ac8d3df7ed212fc817952c989536b471fd9d2bc311babbca1ad0",
	"0,1,0,1": "0483f0f4e445d0300ec2e8ca47d479308489196e17f20e47ed6fdb1f03c6e6d6",
	"0,1,1,0": "edd949625593c11a8a00f9b03a14ef582de6c7e0d8b1ad2dc5f9019b751aa88f",
	"0,1,1,1": "0a887806a47b1149b6d130581c17f0cf9fc3bbc7ed7abe5598b3bb6b7c1e90c7",
	"0,2,0,0": "a838c60f5b6a2cbfded0021052c05047e726bb1b6a0978db363a7d07d3767827",
	"0,2,0,1": "1f4a8c62c758ac8d9f771d190efb39d3eb3772d67cb0d9ff0137be2d6b15a240",
	"0,2,1,0": "4dbd08f0234f68d3af3ef27d6f960972ecb3d30e43c19d83a40a1253a626d2e6",
	"0,2,1,1": "35f30f492db8a086f7310958d0a9a8eecb7093e74dac93744813a6ada20743fe",
	"1,0,0,0": "ec076efedb36b2e6faee57959002680980aa360d9e0c52a79eb413e49702dd60",
	"1,0,0,1": "ceb32e58027045eeb553009f349fe9cc72d46973068eb8ac19fe423c7b8b64f9",
	"1,0,1,0": "65df4e79c6801d58cb2e74bc12cf22558cdf62211545f98153ccd39416f3a829",
	"1,0,1,1": "9a6942d118173b51b57321d71dce1929946086db60e5f4830c6b68d9fb44387f",
	"1,1,0,0": "e49be4f92099568f92724a94b31fcc1c489899f4af6500801df2ed34a585be2e",
	"1,1,0,1": "a12c034981774eb3088e1334e978cfd1bb72ca615b5388b0f17bcdaca236f94c",
	"1,1,1,0": "78511a3d45a8b3250e426c4ee29eaf08ebff95777a46c71037cc19e17a14075a",
	"1,1,1,1": "082e65986d308e8ea995762bceaeda9752a1acdcccdbac203ba91def1a640e78",
	"1,2,0,0": "12ad0b36f305ac2b5f10c0b03eaa17d1674932f85ca4ce9e71b9fe2b2f57a33e",
	"1,2,0,1": "1631f0de12be1679e7b5e6468daa4226838b4aeabd44b21639a58af966d18608",
	"1,2,1,0": "bb85ceace61138aae394baa071fec0fbf33f108d8dbd48bf13965f8c7b83567b",
	"1,2,1,1": "62b6e72c685a13c092220374ee76f4338a073847d84756432dadfcfe2352254d",
	"2,0,0,0": "cd1eadeb982f7dc350d4b50e7591b789b645c0b7ba66ab2b17b567cc80d6d2f6",
	"2,0,0,1": "bba367c72a209f18f22da007182263e7aa99eba69e3f3fb253bf4151b4f9f4ef",
	"2,0,1,0": "6e8bcbaa230d36d24b5c66065fcde5d1218151fe3ac7043d85e18c4791d18e76",
	"2,0,1,1": "fe1ae0df04f5d875c27b8269b793f9c7c13663ed6ea7b8a2deb4253a89a5b5db",
	"2,1,0,0": "ca713e44478c43be122c690c3e6108f3db9f44356c0ea9dcfc5336689912c323",
	"2,1,0,1": "b6a7b457d3aeafdb296acda4069587ee84a83709ac8babce556eb220f592a714",
	"2,1,1,0": "e07fb71aa4ee1855e07b493d69ca23e6d1386d3f2305316e0de0daeaebfb7202",
	"2,1,1,1": "b257174042f066905451a2bb6f8c9b0534281c06112ad6ac9341ab7cd183171c",
	"2,2,0,0": "5a62f28f7a94cf859fe4f95b70da4d25577ef8061090780c49e7471244b2da7b",
	"2,2,0,1": "ae7f29d209f5d45c58588f18699412d332dc791b347213368d3900d005e7494a",
	"2,2,1,0": "8cbb5fd538fe3fab3ca518bfe10f01528e2adf3c8ae246122900568288dd1241",
	"2,2,1,1": "316b2430618e74eb243d80f10ddb76eeaf8306a13d60eb6d2a7256c6723ed3fe",
	"3,0,0,0": "fca2e8265c5f436d7e6c8e8b4ae7866f0953103c44c2ac59bcd906e3059bad33",
	"3,0,0,1": "b12fa33d2f183b67a2f8b5160e86d1268bf3bb5aa57acf1da8004b697142e657",
	"3,0,1,0": "0c0cd62196bd4f057936b1dde0d37a0869abad3b66abb42698b02a37cb94e8b6",
	"3,0,1,1": "0ca971cc80ee046b438887ac365157f5c51cc7b40730eff535f5c30c132df8a4",
	"3,1,0,0": "2b02ce323c5afee4bd2cfda0021a013e2b0ccf5594f1e6e0bc41ef9431b9d6a1",
	"3,1,0,1": "a264d3d8fed952fbd73820284197a2bd08fb500cf48a0b6be7ad9a01f08b0381",
	"3,1,1,0": "406b2a3a13377d7a72f33338a9ae2747a6c501833c5eeb5359d7991f130372c6",
	"3,1,1,1": "1df477cc659b612e4619ad66b5f77d1bff31549e4d3c33911df375d411bcf775",
	"3,2,0,0": "124fade72e6950b4502aef3e939039b4f5645ff0c09d320f7f652a91b92b8ef1",
	"3,2,0,1": "25943207068c3e6344dd70c46e57c3d31a23584369214b43ff1ffd166fe17fd9",
	"3,2,1,0": "96ad474409ce85cb2b559f1986c871980eb080a90c66bc4eb4f2b6ded010f866",
	"3,2,1,1": "eb193bbcfd1970cdfa2e4f83f0de613d780f19a15e23f4bee7bf02509d012693",
	"4,0,0,0": "0a903ae2c6aed6564e03a3eb302a44788f0499f7d7c29a3ad7e327a093c3fd8d",
	"4,0,0,1": "fa45dea7ec229b20eb4fe9ba927abad310ec73f7ff167075e076798b60b77763",
	"4,0,1,0": "9cf1cfbe44a42c3b9c72d5869dbfda617c40a05e863ab4222651c8e991460120",
	"4,0,1,1": "1ae72d16133817e8286d9b0d2ab0254c55b49464e68ebcde2af240367631dad3",
	"4,1,0,0": "78e1aafbd00934b846835cf4ec5c1d3415ac3b09efc531230526d946c7fbd6c6",
	"4,1,0,1": "17da10cf9266032a7e4a61eea1193ffc8e57c9df5bf928c8baa1a736449116c3",
	"4,1,1,0": "d7e6f5d977b161dca32d5715ac300cee0f04e2c9eef773790824bd6ce888d39a",
	"4,1,1,1": "8b18f92ebcf9a5b7aff1c18a23f79e593c457347dbc982587f8ce6d87e3dfe9b",
	"4,2,0,0": "c34f03ce6fcaa8310d9dab3e62efbdef39c68fcf86a908c2fb16ad8fdb1cda8d",
	"4,2,0,1": "957dbcf4480e73970dcb8a1b14a913a043476c5f78a7261e7af713e1eeb72a0f",
	"4,2,1,0": "f2950ca3c2bf70c550468720e1e2aeaf2170019a6c704b0e319b396593f327a3",
	"4,2,1,1": "238f9df9ed32e4cb28104a7bed81459c09cad59344e68e0bed2c71af71dc791a",
	"5,0,0,0": "5d4d66353c2373cc708a97ab755788efeaf3f3cada2a487399d9a42803cdb357",
	"5,0,0,1": "2203e2c8b1a695f84ce498530334f405ef5e2f3c9a0b0f063f1f27c1ff2155e5",
	"5,0,1,0": "ac159c1f0acbb0ba5011c103a1ba654760310d6092ae1320218b22b70223ce9f",
	"5,0,1,1": "6cd0d699866a99a1f240896f81b8e0f5077ddbd2afdebe443fea3b5229ae0dfa",
	"5,1,0,0": "1e8dac24e9d3f8db09395bc716831b909db14c74b072a576d0a315fb9f015e29",
	"5,1,0,1": "27c142847ecd869108adfb1a4d46d13fad12ebf895206543b54a8edbbb312dfc",
	"5,1,1,0": "a9113b9847f7b5b9d110706e6c0044e059cc25d7e67a48c6d6b5f635127d3c2b",
	"5,1,1,1": "b35d35cfba8df1f74da7501370d56f09c1493cf90165a70aa3a8c2e0d49e51a4",
	"5,2,0,0": "da3354f048082a2276b109513363d50b235baecf898e61b5723144724e052dec",
	"5,2,0,1": "9be0c5cb233ba642a08011bbe4d157180f3d8ec2606386aa7f9cfa6c4441b8ec",
	"5,2,1,0": "7fbfe0c20f2c855a54532bf01855711f792aca6fa50b55c3a57660565dd120d7",
	"5,2,1,1": "f9ef3606b9318cdca3109940d98bbee2130438fcf6716badb892a990cb5ea598",
	"6,0,0,0": "dd34dbfb9e701c05e6ed137d2d697b41eb83a8a91f72aaee6d5a563f7be083f5",
	"6,0,0,1": "57fb7b5f76c16fb5f63f5ab537bbb48b74759548d6a02cc889a312608ddbb5a1",
	"6,0,1,0": "8fd86dd02f5e400f2ae8d301afefea3e8da6cb59aceaae555a47a7dc6433a3dc",
	"6,0,1,1": "86ee4356ffd8ec5ee98c84102b98bb0bc613f5c9953ef03c9602815ade487088",
	"6,1,0,0": "bdaac6ca6f27e9cb5c3e8d0216604b0abec7cad5e8fb9e95880afabd3e596150",
	"6,1,0,1": "2b0c005deac1875341bcda4d9e7344d12a511ed75a237587a48b0d7b7ca21118",
	"6,1,1,0": "e5fdce9f7a2f0a163aece008cb9b7a17753c253c0d4ab131d153c79530dcb0e2",
	"6,1,1,1": "e1787e738bfd8f2059ac06689f70221d8e03af77fe1487ffdeec33d9b6bc9e71",
	"6,2,0,0": "8b90f002aa44f68c7a49f224a6e2c601e664ed1b0a859770d4cc4ebefd70f40f",
	"6,2,0,1": "41a2ed11640998f66313b9d4254a94ccbb39f42ccb537be7c4a02a59116dee95",
	"6,2,1,0": "621f82502733177944c379c08ab671247f96c3b0e99ce3b73d4518db519b91f8",
	"6,2,1,1": "a64ffb6ba0cb4377aca98f7d5d1b16a2a9eb3870ea6d92cc91369af3f2990358",
	"7,0,0,0": "757fa6da803d5230486bbec79a5dcdf6e2a269aa6de05d909783027f89cd7a80",
	"7,0,0,1": "f300d461a39a398665ad4cb1cee00e56dcd98f17582f7f28bf3ca1379cb5d6a7",
	"7,0,1,0": "d399fa4c1c958ca0065ab3f48b73f9025aa71474b1576d8f7fc3d450c8bc31b4",
	"7,0,1,1": "bad7f128f5ac1b2c29bb3bc339fc72bd641258660ae8e299cc3b1ecf87a44db2",
	"7,1,0,0": "6f30aa69953b1713448a2829e4db8bcb9650824a076f32e4ac1156a4bfd183de",
	"7,1,0,1": "22db0e362662fe1879a07b41e17120b490ba5c1a99de6cb464a91631a115ed9e",
	"7,1,1,0": "d1aaca8139aad56db2b87722695e05b98457a0e54d7e50b4debf85c4dd532fd9",
	"7,1,1,1": "05c15300f41218381e5591ab13b306b45af90b18735b3400375e4dccddfe0bd0",
	"7,2,0,0": "0a5e5d50efec40a36e8c9adfc6787feac01f4ee868e0904db54405769dc37180",
	"7,2,0,1": "6c7bd0194c9b33ef06bb25a916bdfe0e174fc5a1043c1ffd0306a95a31f5d913",
	"7,2,1,0": "2b6e31d15577be144392cdd0872a5002acef363fbe4b48dabb009a95539a6ed0",
	"7,2,1,1": "4defc5d4316106b35aa7051fcad52dd5c91eca9f68f998a107d11c5316ba18e0",
	"8,0,0,0": "c7673450b09407698f0a2dddb7ae0f46cdd6cec8eca1a2a8c8c5a66b6c50c291",
	"8,0,0,1": "18a6d218c4b7cb9205df10f544f296e55286518d51418cf9a39dd3d3907813f6",
	"8,0,1,0": "db997bc216e5b329485f95e0395313c3a408975225b5b18131357ed97acf7552",
	"8,0,1,1": "99505ed1991bd45d82e752d5104e456c270ee353bc8b97846b0d0058b8219e90",
	"8,1,0,0": "50def12aa4d18adfb82e5c713ac0d68b9e53a9b347b18636d46b3973405136ad",
	"8,1,0,1": "75eb7fc0924f5c2dd207f371f9295ca8afa2f9f86437898500c1b1ba0bc007cf",
	"8,1,1,0": "50cb697191b8150f6ddf97cc68d8c6c391b0a01e2dd4b57a264cb4a57a302af9",
	"8,1,1,1": "f1af878b62557cef276235188efd3ec7ca0eb4793624766b4c5f2718d7f6d953",
	"8,2,0,0": "26eeea5ef050815573b0c94888c75006a895752405b42f7cd76f9d3da7a285a7",
	"8,2,0,1": "e73b189792575ef766e51ac2ebcd4550bad7551fc5e84e66786692a5a14f0b06",
	"8,2,1,0": "96ad474409ce85cb2b559f1986c871980eb080a90c66bc4eb4f2b6ded010f866",
	"8,2,1,1": "eb193bbcfd1970cdfa2e4f83f0de613d780f19a15e23f4bee7bf02509d012693",
	"9,0,0,0": "5b45ac9038e0ca3e723a24a51d902791dc5c240f54140f7eabc0f66120ded611",
	"9,0,0,1": "492f8f0afee1fc377f15a463af45a67306a37ec471e7445b6c71d3dbcca2f00a",
	"9,0,1,0": "44bf21168440bfc3d3ecf1b5667ac4bab4a2ed4626cb43507527faa12d94639f",
	"9,0,1,1": "3968e8147681f6d2812a5f3f9acb3aeaa102ce88073e6738cf791418dfe2c203",
	"9,1,0,0": "f33f4d8c5b3e7755de3e4aee0f51cb9c678d1754efe42265b4e377cae97e8591",
	"9,1,0,1": "0277c39926077ab5dc1d190b0752f15fac7e6c0293e4430585443f45a7a83523",
	"9,1,1,0": "b666acc4d9e8d0a58bf96e789ab4bc33ffabee8f2cec346612d4378fa13e3b8b",
	"9,1,1,1": "694fb2b928162a97a20d50976635f1aa1e063c8b0f49d00788772d15997a91d7",
	"9,2,0,0": "911889940db169de8da53667058dabe20f7c76a11f7adabcad91a80f6b0e93e9",
	"9,2,0,1": "fe9ab1c2ac226643245dc04deae3e426b3dcf9790ffdeb5ff18309eab5be3f80",
	"9,2,1,0": "0801c555530745d64e456f0c13fbe930a093fde205bb112f8feb79a719b7e371",
	"9,2,1,1": "9cc4aa9da3fbfc65f3293c914f6ada652394faf7170e180c8808743737eaf831",
	"10,0,0,0": "e6bb8fe66f40cc34699f3a7d1d45fe5240c4d639849afc2d136235a0eb5d56e9",
	"10,0,0,1": "e96832853c2a20d6775dede9147aee8d119894c9038f9a7994989bbed92fc7c3",
	"10,0,1,0": "feff11f3c55032f61d550dd3818de4ad5c28a2afa74a5feab6839e294e867d94",
	"10,0,1,1": "2dcd55e0bcc2f654c1a8c2408b8eb9e96f0a5c79dbc83748aa1367dd80214cc7",
	"10,1,0,0": "a6021005cbc4f983ce73f79bdc463a5cfcb0563dacc18d1ba19994433c054bc0",
	"10,1,0,1": "7108c9579ac18a1aafefea926b7c9907e4546559f29a40898573c403cdd0d4f4",
	"10,1,1,0": "477cd343f78129d1b6d4b2cf238e49b4afca4b62734a30749e16219a92484b1b",
	"10,1,1,1": "5475be65a500087c6b8975e214e1f71ff38c5f83e4dc643d9b8c0da336aab728",
	"10,2,0,0": "35d52e24c1ccdbb97dcf9b88c890e6f546ef08408ee08c90732da457d9be668f",
	"10,2,0,1": "14064439c03716929144347faa18b89a374b3f2e5d179d14da7764aac12d0b7a",
	"10,2,1,0": "36cad8d980a72d9bb0d69f6c3d89198817d74647402b11e8ad0042e145ef9567",
	"10,2,1,1": "6c23945197252a0271905b1651593c98fd791891216d0baa508eccaf5fe900e9",
	"11,0,0,0": "f831ef61bdccc47b33439c243e9b67e901d75345ba532b24b2c82fe623718293",
	"11,0,0,1": "ed908d6c750b9bb5c33997a6c4d5e8713b7502b6154f784730f755c13956c6b1",
	"11,0,1,0": "73734daa137d0f1b21305b2a4b5fef2a6563a58d9da8e380a534d29c340c8437",
	"11,0,1,1": "46cceffb79f00568d53c98bd501b6198d4e3aca5a65e2cb1d1460113945594ff",
	"11,1,0,0": "8f74f1ba7c1315ab431a09725ed916124aad560d203d850a2775a9c0586b8cfd",
	"11,1,0,1": "f9a4aa300fd14567fb700b5acacf34d1027f02086a93735a595a18b8eaf8fe2c",
	"11,1,1,0": "6fa9d133af14c9158ed56220253aac0bbb24d111a852bebb90bab293b685b666",
	"11,1,1,1": "64685a09b4b4c19974c9f792e8bcd2b4806b8e03a5c35466ecb35ca1634dbd7f",
	"11,2,0,0": "d27f45ae5ca537779ee439cd2a06efc4826186a3000bbabb223ed278964a0c45",
	"11,2,0,1": "8acee142946cef6fbb953e687628216007fc9a4a446a45a6f6aec590605f1fe7",
	"11,2,1,0": "c3e07558ff9e80bea03ae0a34b730a01857a0712954a43d5665b32f5d1677022",
	"11,2,1,1": "04341fd896cec7fd7981a22748c68385e3f0a3a9ee60e1603a37b6093c7c9f50",
	"12,0,0,0": "ea109adc8eda25223fef9e4b27c127e5dab3008ae34d1140336450dd115abdad",
	"12,0,0,1": "7e6cd6d9f8daa6e427dff1d20735fcd12c2dae8821fc454d54239ec9373055d9",
	"12,0,1,0": "42dc8596d581360bd8aebef5209c7c6d4b1a750bcc2993beae9f86564db97833",
	"12,0,1,1": "d22c82561428ebae0c7b9da1bcafdb889e134ee92a6fb570776efd2e88981251",
	"12,1,0,0": "bb150509156a1d87314faa6a2fb66b093f71e28afc1f05eae01e6a16fca29c7f",
	"12,1,0,1": "86edaa3a532d152f843f8a50b9c4ba8defcb9834dbfb903ece62ae6cbdddab07",
	"12,1,1,0": "034a64d4ed15c0bc1ca4c337b1482ee9f7df9c38790963f828de48c56ede8682",
	"12,1,1,1": "c53e62f9474021b1e897f68f20817b3393d28724b4affafe177f2bf69355498f",
	"12,2,0,0": "1326231fb34f40808ad304c80597e1e686a3eb159676b78384006a2ed0bfca8d",
	"12,2,0,1": "31d5931aedd24b4094446e58b0ecba82e41d1d49093bff869260f4175cb9c9dd",
	"12,2,1,0": "3d8a1a2d6dd3af8e483b4b062c5ec937392f9a86351b71097cb5028bbaadb1e9",
	"12,2,1,1": "3b68fd122d7b675bd0a338a61991f48e6c8dfb14d9a242c75f516bb670f08b82",
	"13,0,0,0": "d3f5509f01335f98e33117766ed7d7d54e50bf2ef389aeffea7a1f9f6df5e754",
	"13,0,0,1": "c13e9cd59ae0a323f4f52343eee6448507202fd9a3b7bd0e52617f2a59de7ee4",
	"13,0,1,0": "ee5330d233afdd0ec87839f08f3ec154cab79b7d4d95cdb7ae9742268eeacd9a",
	"13,0,1,1": "5e6a7fa72d64b1f3fe8cb417d6b6b4ae74c44edbc981dd3624b1bdeb263a2b16",
	"13,1,0,0": "af06ae689093321f9f03c56bf0e9eb059459ec51ae7eaeaa5e7e74558839d440",
	"13,1,0,1": "55dfd5f0a572ac73c2906b0000a25fa19f45ac66e41d699c563e411e3f5689e6",
	"13,1,1,0": "9d197778d7311cdce1156cc1bf945b3da3413b71aa26d1e496f5cee2aa859818",
	"13,1,1,1": "c205bc33dffcd539153de3b53664510bada69f7fdf1bef64b9c5292df900b5c6",
	"13,2,0,0": "c69a6d28165c8eadc33ac3ac90f9f880906beefc06245e8297eb4e4a2d419b61",
	"13,2,0,1": "2f8f708c42d8f5b5cbdd8626af55a4a9bae421781c362af85ff38b605c30443a",
	"13,2,1,0": "c9f3906dbc78b1a4f0a39fc2d68f641078230401846fee0923749bfc6a0c4400",
	"13,2,1,1": "bb8f71eeb7d023610be044f109346b3803e73863272ae7c96bb39e8fcd51e488",
	"14,0,0,0": "645ac9305ded1be1c9be143059274403e5f00cf6e55e54d5d94b2b6da5e8f5e9",
	"14,0,0,1": "2c40db18965ff7c1f716755e0f167f90108e6fc49f53e82103f89e68730d18e2",
	"14,0,1,0": "fab22779fe0aade923612f47a0ef29688618800068d925129421aee70e1ccaea",
	"14,0,1,1": "9e51a3976eff2619573d3f6ff9e40c3c424152cb6ce23d8ed38fd6083c8c39ee",
	"14,1,0,0": "7dc1c2f7aec993f883e9a35fe40d99e0f14f8701b8eedbce9ca90df430d12f01",
	"14,1,0,1": "208319442a5d8326d37fd2b632b999730b67b5da66dac5ffc4cdcb6603328b5a",
	"14,1,1,0": "06e67037b899ad35d934f53a8504b4c5f7624260d52a68649286ba14c95ab730",
	"14,1,1,1": "735de820a301b86981f4fafdf6753759c876d2666baeab2f4cfd3b49bfda7367",
	"14,2,0,0": "7f0c3ff2cb53677adc3db76287b1844438cf596f4684156fb0ac32f3d42c3129",
	"14,2,0,1": "8c8711d4513f3d75f727c3ec79a1623348365445d3e5c44f0569c8e4544b6e6a",
	"14,2,1,0": "ec1b20a14d5e7bdbe1347aada6a609e6136d1e63f9bfd010689f25be269a7d4b",
	"14,2,1,1": "05e58d069e0e16ca54252900d65e2d2391f387b18894319917e033dc8285ff05",
	"15,0,0,0": "9a701b74bedf7f8a37b92fec415f47b935c07690158944b84c1635240c978b98",
	"15,0,0,1": "d52a192f948bd5f72b9652e522226ca255d4fdce501e2e359d38aa4db7b67b65",
	"15,0,1,0": "07969e1d0bf0243f44d9130673366d7be41d030e85fa1dc67b3775927fe8b5ae",
	"15,0,1,1": "22f5fe9e57dfa86ed4364c4bab8f0761254b831eac08599fd5650248e2e8c1a7",
	"15,1,0,0": "0cb83292d9a915b5cd0e3154f620efff2443f6aff6ff02c028a6105fd14017d4",
	"15,1,0,1": "31a10c0bb87106a4e5f48b6795f78df257908c6086ac0236f479b953333e3103",
	"15,1,1,0": "ecb0952fea221af9ff9ccdb350446262cf4bde9dd3ce8a7ee6a165c1f1013b4b",
	"15,1,1,1": "338cbd9c986c6eeafc8bb6b4cc41dda394d22d6d383dc373d21e64771f96403e",
	"15,2,0,0": "f2061c7fbb3dcc3125d13a2669788c7738f4778612406de84c3d9405ac0f84bf",
	"15,2,0,1": "6d870f6ae4b1e747e53521797f382a8f67868477c013661d9ebd83c948dbb48e",
	"15,2,1,0": "8c09887a1e4c42d823366824f38d0563d295843d3fbcd995939209f5ec91f60e",
	"15,2,1,1": "c1f579c407aa3bbe76ac6461afd57c5a28b9fbb1e315c8d6cfcc7cba8332cae3",
	"16,0,0,0": "cd64fec4b50467b0d1555984df7db7701c7827f96ccd196bb7f5af51cf4bc27a",
	"16,0,0,1": "c35cff3878aad1f80c734b75ec1df32c83f099caf5611f751b632e3b823f621e",
	"16,0,1,0": "f47378086c77950999009c2c303b9927653aec605607fd52ce9b6e88e75f49cc",
	"16,0,1,1": "b75464794346b7083a55ad397ebabaf52a71d8e210ee7525aaf47cc755b6ab88",
	"16,1,0,0": "c8128b09ffddfd9cc6d674cce4567dac5425ecd4afe98148291ce2e0b8ee40ee",
	"16,1,0,1": "075ad64028a241905d8790b8c5c6849d9a31e5e75bfe8061378b9385e0268466",
	"16,1,1,0": "b1fceb5b4b397bea28178827f45e15a3609f80cab0bcb2f4e126e9d411c815c1",
	"16,1,1,1": "f66cc11eac6849fafa69d875e2190e4d846e21f110e0806150a59a9682e9b655",
	"16,2,0,0": "baac541409108f3916096b1bfc6ebbfc700096382fce1de092484ccea384aabd",
	"16,2,0,1": "7bc583fba33256d1bf8850687a7f32be2cdff4a4e9d1fb0e5a3718039278fa1e",
	"16,2,1,0": "77e6da162f059b1d9bd9b3010fd99ebdbefca4c1a4478334c3715f2198e8fb55",
	"16,2,1,1": "dda6d6f9ddc4b603a6e5f0673b31cd9a2fe6726d2583f35600eda0fe02484ff5",
	"17,0,0,0": "a369efe813814cc656071100154ba5c038c10872397c0d856af25be1ab193bd0",
	"17,0,0,1": "3e3afa0e532dd99255653a14bdeeebcbe8bbf8f0c8a28d66ada363dba7226d4b",
	"17,0,1,0": "a88a5a519b0e349c8955da2cab419cdb820a75e04a1565d41cc584b4e3265fa8",
	"17,0,1,1": "3f0259168256ead2fbae621eb80a1184c7b6f9bbb1c17615336f74f85d2c1dc8",
	"17,1,0,0": "e2583b5aa45bb42a7da6e6de11caa79f1c0cf964f6c3fd2a7f6c9f5f88113fb7",
	"17,1,0,1": "c9bae28307f896841084108ed51dea1ccc80494c0ca8a7e54bfe0ca719a0607a",
	"17,1,1,0": "9d9e1960a4e0b1ae57a2ae3c3cd48df8d57b2449e60d4db3eb96dac3969ab2ad",
	"17,1,1,1": "e01bc012b75cbc44f64bdb38f254cd958a287ad8d9dd6ce0e601557a058b8f02",
	"17,2,0,0": "473234be02307ea1e137cbb6b02f61df9360e2abbdcd9e86528a9f542a4b36b8",
	"17,2,0,1": "3d96e65a71957005cfb55b7c50f783a41d9bc12b9e6ee0e845ffdb57df802ee9",
	"17,2,1,0": "3128a3a14a391a227b805047bcfdeab07f80d1a4dd6b683765a83eec44d5dcc7",
	"17,2,1,1": "21fac614ea2ca1eb757ca6bd0b16067bb21cb6b4851e2f85f4ffc4dc60ba0f07",
}
const _FINGERPRINT_2D := {
	"0,0,0": "559a3ac180878c5568a473838d192713e1daff7eab93e35c40439549fe1195fe",
	"0,0,1": "2170a8e026a450315004fd0aa5b2d9c5a6ac1a75009c0feb5b1a7d4b4ddccf8b",
	"0,1,0": "1ccb7d9dc36b684ffed50f7a7f082a8e4be50c4b5489337e6d8598ccb1255115",
	"0,1,1": "d1fc322981f25c64c6eca6db613141de25ed31ed2d582d8d4675adf0bd95d3b8",
	"1,0,0": "4626332fb46d588b75cc82ab5277570ede3b1ecdce0fa8126a5e0b78d4b023c1",
	"1,0,1": "71e31dfa01bbb999e95bde1bf9613ce7f0829c26f1d2dd7daeb4947a700dbed2",
	"1,1,0": "7e65035882225599ff205498a3489d9fa929588d2a253e06a1c62a0cfc4a6112",
	"1,1,1": "c4131ca4149e94ad08aa398af85578da887db7e08975cdb12a9f6321e74fae2e",
	"2,0,0": "f696fa29643e294bf75dbcb76b997c1b5adcbbf93fff1f4034a41b19052d0780",
	"2,0,1": "229c683525a8db2487017f6cd4d19a0ab9c4579bc855a50e44a25b22578b9f44",
	"2,1,0": "6dd53135be8885cbc7f6d9548ce7b151ba053f01ff75ea1a80af3c4ea84ceb8a",
	"2,1,1": "feb68d133808db88f9560f7a77463941073a34b73d8e828784cab332f7cd10af",
	"3,0,0": "8d74e495f0419577cdaaac0035f7f338fc8300939a28c00645cde50cefe29c40",
	"3,0,1": "83392eb84cd65f5efe1a0cef23d0800848907d0c33cb5eb1c37efc8015375b99",
	"3,1,0": "8ca9a043a387bfc66a8cbe7135f77128ed68b23047f4804900d8f612ed9ee13f",
	"3,1,1": "f73352ac3d0b2dba1dec7abd299fc1115aa56ed5d70477f5ec2c6ec171a5a5b2",
	"4,0,0": "2cc3ba2f88b70855e026bf496d5a6c0af112f430ed9b33d0e6eeb51628694556",
	"4,0,1": "12563e017726fbb0fea7c30208ce47524377aa66f44e1b94b8bb806a11577707",
	"4,1,0": "eb999166de1f34abbb3682b4697a660f9f95c328725e9b419e16583125963d57",
	"4,1,1": "bd352f8af1c13ba2edad2702c5d5e4ba5de418c4a446ac5183d0c9a96d6555b4",
	"5,0,0": "74a0a86fd271d0d5a6f6834cbc4d604c30033e2e38c20b6784aec2a52aed90c4",
	"5,0,1": "253c83951a83f167c5eff03b0868e4e25d96869255a520dd9bc34a59f498545e",
	"5,1,0": "7470b6aa872c2deecc08f2c270deb742694706cae0448026a6059dbfc397b03b",
	"5,1,1": "fb09f79984918c83d3f21c49aec84f5ba4d4736063e44416c2a571a00090cceb",
	"6,0,0": "754810058f7288f12a230fa9b6fd8f12c2591e177eb82b89ae9f17550c31ca84",
	"6,0,1": "ec987ff5f65805dbcafac36e0fc75b949e4a12268269eeabf1a8edcde8180dbc",
	"6,1,0": "7223e657b8026b9083ce978314eaed4e8740e316fafaba4a5dd77615c550722d",
	"6,1,1": "db73021194edeb426c24148ddce4c3edd838dc46a748977a21ce5b4405b7e025",
	"7,0,0": "cdc96741047860642f2bd03a08ca8977bee87e9bad919a0c902d93208fde53ef",
	"7,0,1": "a167257fd6786d948f18a631193f6d226db333515618e89a91b4c5bafcab7612",
	"7,1,0": "75e08c0f9c4b3c01c690362717eb079243b5e972f2c6399903ce1ebf85da844d",
	"7,1,1": "1ee599e9dc00ef9345b54cb3b1ca2fe0d2c584939718aecc11d2c9136b976022",
	"8,0,0": "a86b5e3ec163a00b1904faabf351f9d599eaabb397098e7bcb09e161241e9a81",
	"8,0,1": "db8abbcdf8214fb12645e84d963ac7158f69ffe553a91c95a2f7c8e2b9494b0b",
	"8,1,0": "346034229434ad5d072889ecbcf71a7cce5a63c1a19abc07a9e29ebdf1b8c74d",
	"8,1,1": "ee1d79be940135c564a801eaee1099bcfcc80cb4aafef64e1a27c91f8a2857e4",
	"9,0,0": "8583923da67bcc84f516145e4c030e4407d231da3ba47001e14ee03154110a57",
	"9,0,1": "480e2630661d1fd52107f83f9bc9f57089e071fcfd2794f4a806c327df7f9f84",
	"9,1,0": "bd89596e227b39d305080c343ae924dea5167de4640d133757010192d3e03d12",
	"9,1,1": "cef098672cd1f98ec22a299139545d43f261ced7dadc770bc59b125635749829",
	"10,0,0": "9f08b4b98fab9d658fe3282104580adb0e8b0dea49e2b982b465f5f8ae68d545",
	"10,0,1": "2765b8fde5f040869cb632dde182ae9c611fc940e71dc553f24527b3ed779ceb",
	"10,1,0": "39e330d1d56ce9e6baebe286d738a73f50d12612bc59c068db43981c23b4853b",
	"10,1,1": "776aa182606b173d13bfa92e82689fca80f3bda5eff6926b4c79f02ef02e19dd",
	"11,0,0": "e6825bad6417ab7b655692c2d41fcc8576632af4388737b2e3e636c50a7cec19",
	"11,0,1": "b0622694ad88dee9e84e37fc774440dfcd3b6044d34321fa6b4c002f63aa0c08",
	"11,1,0": "d9a89a8a4ff1a93fe7a3671deeb38274b79c5de237c92e1c860867599bef6600",
	"11,1,1": "45e662bd9b3bbfc3adc6f403f1bbc006bd7bb4dace11427720ca64c55fe007fa",
	"12,0,0": "5f2bafe32b0daa60cb79182af412340d327f0d78d3842665de9eeda823230dc8",
	"12,0,1": "12c4135f74a7c5963393e87cf97ef97f699e22798bfda25f3775ccaf873e3052",
	"12,1,0": "67f40c558e31bd1bf409154e9a413f9a1e83f51e4b3a71074b35e59c641ab38d",
	"12,1,1": "b31388a7bd1fa717d0169de67f06774a986536d2ffe4e12fdea23f57dd2fdbc5",
	"13,0,0": "cf8987d0b45922eaf3aff492293c1d2ded7728e9d80a0da899bfa391daecfa21",
	"13,0,1": "a9657007ad1c2d9cc8b934089444d0b5f5cb563f5753952462296f475da86c49",
	"13,1,0": "bc4d946ca40ebfb8fb5e6b0520b2be24830ba8ece34c0678bfd942e7989bf816",
	"13,1,1": "ddfcb0272e31f0decd76943d8d4ae06a882aebb69b25e71494ee1f511e10e0b5",
	"14,0,0": "fd2a9a16ddeab39cb80581f28869e177d3a5b0d9431e06d75219062c19dfe621",
	"14,0,1": "c3ec58723b2e076a2a6802e40184b52277fd970d8d56b3bee61c0a6373b2ab90",
	"14,1,0": "a61d6d361f594fa2c4674bb1d38475e36e85f30199548708713f2a7fa3da9daf",
	"14,1,1": "2ad3ecdf6d90f48edbead8e75ab92dc2ee903ffb43026a76dd43639260dcd2e6",
	"15,0,0": "05633ed20f118445300358f7a05201e00e77aea1d407eed905ca026e21c3dbf3",
	"15,0,1": "d2005a3659264a9ed4df451b053c2329b4886edf4a9bf82f49e8985d4ff62ab8",
	"15,1,0": "1639d0f7c42da506d2cb420391ff69043617d61a9d8b8a4ec950c38375e43c12",
	"15,1,1": "17befda994bcc626e0107e1e2d8a5a93b197364e373de2890368e58930e19e1a",
	"16,0,0": "f357ee2a75bd90b653ffcc52726a865e1b413afb18f089dae38643c8f3cf10f5",
	"16,0,1": "3abc88130429c35a382bd43a812bb039f4b6697ce8f6cb4a878fcaba589870a7",
	"16,1,0": "0bf85961c0b4fa477b497907d135cc5361da345015548b2ce6af13371436bdc6",
	"16,1,1": "404b5441c2b32da8efcab9e92e4cf8a9a82db2031ae19561bfac9c5207ff2726",
	"17,0,0": "43ccdc7cbabed19d4398bd578c50fab50b61297e96890f364cff61f599ceb6f7",
	"17,0,1": "928c869d223623afa1b42e0ba79c7feea973a736b29510f7d2355c4798aaeb3c",
	"17,1,0": "0204ac568a6a764db4ab6779a6f142b36950cd4b1e36d3424165f0ee4756c166",
	"17,1,1": "cee71add5815b75552ae0a98c88ed7d598b32f670f8b3bde96f6c0f41b8221ce",
}
# __FINGERPRINT_END__


## Linux x86_64 reference fingerprints (exact, no tolerance): _hash_mesh values
## printed by a throwaway probe in _fingerprint_checks at revision 60af2695
## (the outward-winding correction; its Windows constants were still the
## original 0ba83e3 ones) on native Linux Godot 4.7.2.stable, one
## "PROBE look,lod,cap,ci <hash>" line per look x LOD x cap x colour. All 216
## hashes differ from the Windows reference in _FINGERPRINT_3D -- the generated
## mesh bytes are platform-specific -- while the 2D fingerprints are
## unchanged, and the same 216 values reproduced byte-for-byte at a0c8553c.
## To regenerate: check out 60af2695, print the key and _hash_mesh(mesh) for
## every look/lod/cap/colour in _fingerprint_checks under Linux x86_64.
const _FINGERPRINT_3D_LINUX := {
	"0,0,0,0": "cf9565f1554b91b68b29dd56f12dc5ed19588dc1a6fd8fb3067888634da01a46",
	"0,0,0,1": "bdf771c3eec40f2449c31908f2218f7de2a2913858dbd83f9a2fc1b2b90d8ce0",
	"0,0,1,0": "b18186a3be34203947b8fdf958a4761bcf9138904d0b73131b67bfc241265617",
	"0,0,1,1": "fd3d89bda8f7b134924cde33cbb1166416a1d9e7133464e52e230d9a13f63576",
	"0,1,0,0": "6a3bd5fe063c5f25ce7b8802892dc0a3fee463b616b3471f57f1c5bb72c15e56",
	"0,1,0,1": "19563a2ac73ec40d16af2f7d09944e23f00e19d21d3ac09b363dceaa5dabc1d8",
	"0,1,1,0": "1d2d21c02125373c067274c9faeb69146782c7a391599b055339a8a20e76467b",
	"0,1,1,1": "43e667eaedd85a494413cfe92d65adc176bdc1bafae463bf81f9e3c80cf3c8b3",
	"0,2,0,0": "63261b5ce9ffec675a630fc3efebe5d14e49065d943d245bd89b4ddf076f8407",
	"0,2,0,1": "2af883c4d09e97259c512baac1f5b46099517721409daf5c15a0ec8004765803",
	"0,2,1,0": "c85fbf5bcadc5e0441a7fb262840f4d8d53c7e9f2a9250de00b59a4ce7ee9e51",
	"0,2,1,1": "69bb1d9c2e7b75b6117b0cb1171859d0cc8e4edf44fce991907d8fa9978e6229",
	"1,0,0,0": "15ac9966a153a474b7132faf5340dfe843bf9b2a4c4bb06f5618ff5f3bc20288",
	"1,0,0,1": "70e413aec1a303af14f5ed88a58abce0477ccdd51f6f566b8ef5e01ca560fe20",
	"1,0,1,0": "60da7121819a235038da2e2f1eb9f4941945c07a6819a4693490456c5e2a0dfb",
	"1,0,1,1": "51bad192143d4b5780718c03943bcf13ae9b11198eb6acccca480a6098dde26c",
	"1,1,0,0": "5985352f441ef87b78b1dda9d8775df658bfa80d9fa42f51f137ca4cf3871d99",
	"1,1,0,1": "c7595535fcfb275ec2a5153f70ced8ac719833d1029fca6dda7e20bb6d1e5665",
	"1,1,1,0": "e912e108e3b9e782c415ea9b212860db7825845b984bf2f244304436840973fc",
	"1,1,1,1": "3deccc5af414729501eae6c8322478c1fe748b4cc7223209e09c16dd23d6cd23",
	"1,2,0,0": "5a6f57bcc165695819795b535ac56284f8ee56a4cad457c18312857b16f5e06a",
	"1,2,0,1": "c4f466dc71931e4508f3d5caaf3d8c91f917628185551bfa61fb7c7688157799",
	"1,2,1,0": "1b1d4bc25e8943c187df3df1217de4e4231f067e66a342d998305c34bcad5564",
	"1,2,1,1": "6dd9624deb112c019a051b2eb7e349ef55122a1b80bc7f1b7c62439b0728274f",
	"2,0,0,0": "f4c5ba1627a342f9ebf404f5348cae8635180998787fea84114e06c859c41f1b",
	"2,0,0,1": "edfa79244e4355e97401dd2f2aad077c5b4377641e481bfca037afc88bdf40cd",
	"2,0,1,0": "d49efbc0ed3803e14fe1ab16eb23fde2434f0d1654c844776daebfa989df387c",
	"2,0,1,1": "2fa96ccd010d32ed36eb6b15bdaa50cb5b50aff8905910eb9703c90541c138dd",
	"2,1,0,0": "05673377ce85f55b6fd5b1264e26b454737ea36dc0362ef56527d7b2441a044a",
	"2,1,0,1": "82a3684126089828f563099b62965ed1ddd676efc60a78a15707f69fb5f5e28f",
	"2,1,1,0": "6b7ace35572909b4e60ccd768f49063c1ae02f106adce8b8f5035e1639e8a0d3",
	"2,1,1,1": "2490f0b086ed9decb9838a406ed6740cc78ada4976cb92a095642c3741967a1b",
	"2,2,0,0": "086abcb7d57649ad7e36f55aa552cd871a0cacbb6fe63383b61cd27238c729d1",
	"2,2,0,1": "ecca185a0ae6ed9df93d0a1366b2868be5654a909f3ea4df2801115032f14ba9",
	"2,2,1,0": "e5625418cdeab8c1ad8de1d0c1dec5fa89f64342d343b19b09c092534a441fdc",
	"2,2,1,1": "f1df0f395e13b1d9b68e98c128f59bd7e5179f7db46aa7a7fdd66d5a120bc7fd",
	"3,0,0,0": "f00f0698d9697058241397e91676e6bbd6f20465d6a1b77ac52cbbf6c76afefe",
	"3,0,0,1": "b4c76f8089cdccd07ebfd5962c3851c65f3142d8f725a80fdb32265b44bdb04b",
	"3,0,1,0": "c9bb58063f829d3f48e7236ac82a21a0cb87776f915ef18881a759e8b7f825fc",
	"3,0,1,1": "95f501265ba24ebcedc0e1974d6e289a6cce6792ac16aa3e42ef1422fa6bbaab",
	"3,1,0,0": "360e1a2b8c23f9272717936f26d9b1c10aca34eda1cffc959e91080d24942ef3",
	"3,1,0,1": "2687be280df99ab7a0298f7be0ae0a6bd3c55501abd08e7b6a0281f405846001",
	"3,1,1,0": "964295c54c136d6538bc5e42d61e5552591877ae5132d82c41ac73c6c7f481c8",
	"3,1,1,1": "007b1fdef5e32015b6b5c8b9696f27a6920b2891d1df6ed2d00dadaa7bfd75f3",
	"3,2,0,0": "21cc9d222a9eead97828e5fede1f1b76de6c95dcef6826984c56b1375d8bd9e4",
	"3,2,0,1": "8cc26ebaedf62bbdadd4763b6849ec0cd49ca75f1bb675de37188d9c7037b1b5",
	"3,2,1,0": "13898c19f14e7b4af5ff9536dd4e2c837f3077cc9c40da1472cb19dd089f84f3",
	"3,2,1,1": "b97ad64ceef51dd7edb0b065ac60e73cc6033d4504b0eb78c1094483e7f6a6d7",
	"4,0,0,0": "548aa4ff0d905acee37bb5cd680680243cd54dc1d14c4a55e6ac45300056c2bf",
	"4,0,0,1": "46e692c3b20a9ffe9f7c303ef75eb1d21d6ed1447bf86675971b6c82f482c8ad",
	"4,0,1,0": "cd5d0d2d4b52dc3b0c12379e9b13861c989efb8917e74d1cc8b4f3ddc37b0d03",
	"4,0,1,1": "ea775588818b20be61bc3d4e3d08b2f92bd7b8c64d4fe86fb806e47eea5c40dc",
	"4,1,0,0": "37775f3b47689ec4dba98d579160fee74d92b00edea14eec6c18ddd75ddebd90",
	"4,1,0,1": "689d9f73b0fe69465bfcbab278a697636612e81048d12480ff33b8a559e4449e",
	"4,1,1,0": "eabc4b1526e04101dac27af1b2a11326b3510244bbff495428432f0dd0a0a7db",
	"4,1,1,1": "a41198d19f63dc49157bee67060787419d83b25db61569b1898dc74e1f27eb16",
	"4,2,0,0": "53be1bbc00e9d3eaa2493805a836885ca5975be6e668ad0a1eeb4725c856b51d",
	"4,2,0,1": "beb7e9ecd145b8b1e6ffa245931537a1f598826ae40e094250d0a9a8aeaaef38",
	"4,2,1,0": "d11372d62f6c678923fe54419e182de665d338c58d039c70b5e5817cc4d60f57",
	"4,2,1,1": "ebb1de4b5f1a8718483d8e5642a2a60dd19ff3947ac513667235ef6f53ac57ba",
	"5,0,0,0": "49ee1345bfd25e8030e55d426d9ddc2aaf5b3b65c3e58658a9722766392015ac",
	"5,0,0,1": "375b88ad60869242ea6ad494bebb09f99bfebb4a806c471e8b81772a8140d1ff",
	"5,0,1,0": "767d9cd1c5d780a1866242914b79f7606d34024dd2752dce84327c3723f0f7e7",
	"5,0,1,1": "3b56a131bff22e74e67a48b7778bdc4d7338cf64b291f15169ed8b47a238dc7f",
	"5,1,0,0": "613272d29b77de110b8bc28f556c3e7169d8b4522756510ef11aa318a9a5ce26",
	"5,1,0,1": "ba1aa87a81c8b979dc26f4ad3ce79dd4519a641e83e9621de7734fa4f500efce",
	"5,1,1,0": "49c9a6cb5dcb7658b3c9b95b24662713da1edd1d960acec5e4bcedce5bf7270b",
	"5,1,1,1": "cae4f6496c5936ad6f3e70403398c4d97dfd985afa10e3fecfdc35cb65ea2423",
	"5,2,0,0": "865c4d4af7f85c078367e6e701541dd2c02a097e06f17d2f6eaf2028424b979b",
	"5,2,0,1": "cb374c2d6d6643fd7ffe685de4fadd29cd62fbae05e23bf2ed9a33c524f8f78e",
	"5,2,1,0": "8a3747733abdd4e1b312f39daca022bd876cb4d33345dd112a59a40550b47db5",
	"5,2,1,1": "8e7c82a3d6116232445362d0ea554b56c0bfe30fca5dd454e8c4f7abc1550b27",
	"6,0,0,0": "f5323d8e5a55320cfe9ebd3a6fe228360b542ca3ac5209a6535b5930c4e3dd0a",
	"6,0,0,1": "a96686f6c09668a2c8a1265d9bf58fe1045395329e13fdaa0710ff687cada121",
	"6,0,1,0": "0b33291b1199bbb3e9c0af7009794b7ca4cf71f1f2d51e33c742adbeb7d7524b",
	"6,0,1,1": "d80468e771bc4b0ad734cffd5142970fd2396b83f2c89bbae09f0cec34f36c69",
	"6,1,0,0": "d668436073d02e034f2a97e2934792383ce42b17ad7ac0d6c769ba16c9857966",
	"6,1,0,1": "4a56137b33f30a6473e9884991f2e128b60ef7cf0b28b36fddecbe1e7955cd49",
	"6,1,1,0": "479c2ea9bfea36239b4ede025821409cd693fa3731b2306b4cea0df5f19a45b8",
	"6,1,1,1": "757c2c2b92796d626053b5287da3954a2bea241157c2282467443f4d145f5781",
	"6,2,0,0": "c01c4f75cf5d2c353f3c11faabefa9cdec39d433396ab63f5b37c81d9e5673cb",
	"6,2,0,1": "7f0a68e9e583935b6359e40ac7a2a8d0802cec215edd8935bead40cbe56c8354",
	"6,2,1,0": "1343d821cbd5acb0858f8acdd1055c67f2edc4103a1dc323d6526418cb9453ca",
	"6,2,1,1": "fff9c2d273ba1c4a21ce5420306a19b61b7d0ede5de962ad7e59ac61372acb8e",
	"7,0,0,0": "350a6da3cdf68c5e941bb2f21c104fc71b90339f6fe2b79045a31a040ce466fb",
	"7,0,0,1": "98110b96f8a7c0df520efb1d639385c25aaa8e27f5f5449a622d7d939eb4a458",
	"7,0,1,0": "5281eda9c905cf88d47791b8892b8fb4519387b275d5d6fff648123e5e3beeca",
	"7,0,1,1": "9eff14af866f24bed183fdf6aa2a4b9df6cef29fef23c7b134e703344ec1c7c4",
	"7,1,0,0": "83c95527b926ce0267d80e146849f4e677cdd00db791304d92a83633cef03d27",
	"7,1,0,1": "e9e7f7e6d86297d746135a9d7df24ef98bfee81cdad6b36174abbf11bb35a8ea",
	"7,1,1,0": "27a934bff41e9ef8bc70d23eb7be31e260d229dee06d6e19469f663774f56600",
	"7,1,1,1": "642937a08ebf11505ad83d5756a7836bd7e2d6aa4ca2a3746803ab492a83eee3",
	"7,2,0,0": "44b575a76e505ed8e558506a1759dabd8b22f8354ff239e450af07cfe46f2c59",
	"7,2,0,1": "620ba7ac775d069200d59eef9222c258d7d1b1a9adf529bb616d0d4ee555295d",
	"7,2,1,0": "b40670eb6db883dc99f72d083e46ba60aa8c58030080774808cea3c98b3404c3",
	"7,2,1,1": "7e831049794cf58de788cc0dd6f72fbd68758882ebdb16e968f5255cf132d657",
	"8,0,0,0": "05188b4a78e34693e1f6ac8c058833c7b107ff17433e35d29159b97fd556e1b6",
	"8,0,0,1": "9ec6d102aaf06b80194f836772b73ec0ea5c793d57d8da5fb09b1f33ddcb7dd8",
	"8,0,1,0": "db85f290aed383c6175b6dfa41ed3e664f399c50f4e7a30ae8e3de42583edf86",
	"8,0,1,1": "6177b698770c75cb68b3039e2978fb838a8d448da737606759d9f67fc537189e",
	"8,1,0,0": "d3cc1a5a768d114c0cfafd8c4b6a68a4e945fe7b0d3ff31047e3364c3f3317dc",
	"8,1,0,1": "26f79940f908a50a28777e0adaa14b8cb83f274589bebca15ec19d72c30a5edd",
	"8,1,1,0": "85f6348fd01a5dbe6cb1e188695349c0599b812ed942499ca1ddea9bb53c2fbb",
	"8,1,1,1": "fa91f57a0f89e71435d8244a801c13602cf280a1748a6199f105ba12dc8bc089",
	"8,2,0,0": "d4c90f907ca4c7aede9013242f5644a01e57e0ba8bcd0c6f7abe10e639c75078",
	"8,2,0,1": "5a2d5aad8c734e10c01c154db0a63873deb79a99a2a8a29deeee75c59104d5d3",
	"8,2,1,0": "13898c19f14e7b4af5ff9536dd4e2c837f3077cc9c40da1472cb19dd089f84f3",
	"8,2,1,1": "b97ad64ceef51dd7edb0b065ac60e73cc6033d4504b0eb78c1094483e7f6a6d7",
	"9,0,0,0": "b39ea54c276d76c213bccf68764699e13d3d366260f4ee54c07c71c6931f0960",
	"9,0,0,1": "1ddb4d7e93661846a266462d239437557872b2344eb1ca19f49b97d482a526f5",
	"9,0,1,0": "7b098e00ffd873e76620b42ba32406530fde448b0a022719bc40067a43db24fc",
	"9,0,1,1": "862c41f7617ae9e58bf8b515f1911b1f73aaf003d2a10aa9fa5d46a5fe9294ce",
	"9,1,0,0": "55d104cba598bcdf01ca9ce51b2c1c21a5327fbad172ee4b055128464a58b117",
	"9,1,0,1": "dda7f93687f2228e122f196effba01d771eddd5b72a82c9f74511c3502ef7c15",
	"9,1,1,0": "adb7e822b0f59677e410b2885c1ddd86b1cb3b7c82411b96c7bed30be5e617ba",
	"9,1,1,1": "2196274bbee27deb5c4da98d2241f8dc4210d927b0ee00e7bd84cf207ac6f535",
	"9,2,0,0": "3c3403a3f3c622a82ca97e2929b322a04fa3077e0626b58334c93b625b5c5dcf",
	"9,2,0,1": "ce8d5f521e043bfb584b757a098a567f5cb50f301886cf9c1f9403bcd83c6f6f",
	"9,2,1,0": "250cbf04c6ade2d14b9ccfc1edcca40a4ff2ad18b46e5ee996c054276e40cd3f",
	"9,2,1,1": "167e45bcbff228cd88d3316d5a295e2232a7b72f76325bac1eae87bcff7ed966",
	"10,0,0,0": "d642dd07b7dffc0ef2f28fc9622ff705f1802ee78ce69d234033944e743cc62e",
	"10,0,0,1": "6beebbffd5362327a10b3438ab04d8921d624550a8fae8df5a760de9e05c8f79",
	"10,0,1,0": "83f186cdf695069bb16655bf6c64fb456330ad0fd05f89d6abca9348f56ec5fe",
	"10,0,1,1": "1f6633381cb2f73777a586f2b3a8e49ec3424c7e5c0dcd2c4f1343671834f6df",
	"10,1,0,0": "7c426b7d09bf9cf78788df98a457f28735e739233289aa3018eaf5982d0a1efe",
	"10,1,0,1": "e9a3e13451e9e99209f4988932a0389fe19d3e0154d9dbb6a6b714f044c7fbaa",
	"10,1,1,0": "7accbc90cef5b8792decf71a5dc91ba3e23e4b9ddc4fb2b2d3d5bdba6274dd4e",
	"10,1,1,1": "af57064713966da9a065c24dcaeaedce43b25637a7b3e0adfb2219129383cceb",
	"10,2,0,0": "46f3647a83aa635be456de5493f6f099c3290777a92900e2dc2a1830288c27c0",
	"10,2,0,1": "7e94f6f366c478712bb3fdb012b153e7b7a17f6e1573ea955656c8f165595e9b",
	"10,2,1,0": "7ee458386d7ffcc95395022b09708659bec8489772d29589b7fb721634b95dd9",
	"10,2,1,1": "c85beaef04fc295d5395a58e41fe000b9b45830cc7801479fc0720bddce84701",
	"11,0,0,0": "d80663dc2043cc0b9263da061240ba626ac9fe3a70a0bda762bca95b8fc962b8",
	"11,0,0,1": "6822cbf3af1efcc1054bfc17361eace9d25672b73da2a01009afc73b1d32003a",
	"11,0,1,0": "946c42190b2d854c7a1e702ee034f4fab3ea8726bc9aeb95f6e46e70a290a077",
	"11,0,1,1": "a1c327146e8263de818d70f64761e787ad04f0db2efd87c118afc634141607fc",
	"11,1,0,0": "46e038e1caef19c8f5ee457d2b1ebc66a0c8f34736b8cc246b96cb88da523be5",
	"11,1,0,1": "554f351675dac847b95e0a7970afc9e75a0b9b874bfc8d6402d706bb2e4a9f42",
	"11,1,1,0": "8d1404984c236089e1e106c3492f57eb055d492eac9181b64de8e4f0f3040145",
	"11,1,1,1": "aa33c1be883f46aeb9cf4c249059987c93129b5ca9a479e1abf81aad94a86fdd",
	"11,2,0,0": "bfb2b32d65d0ecde031404f5bede2bf3aa8d08ca281a8a899a0dceadc526077e",
	"11,2,0,1": "f7f587882c503db40b49b5b985fe33f41c9e781732b59d59e12eb507c39ae659",
	"11,2,1,0": "57347b755e6b50fb393a6f7171802fa5a400865445ed236cc7f5c526c9e9c2c3",
	"11,2,1,1": "902af14830692eadcce1a4feb12fe4ba2b4d9fb66f062fb19c95e303b571770a",
	"12,0,0,0": "075cbc64184e82593175c3be3997a1873701b6480ea1b9fdd464b6d5afc15b6d",
	"12,0,0,1": "276d8dcc60e37b8f3bc067df384c485cb9f4a43e4eb12914d2ae53e1b8b9cf9d",
	"12,0,1,0": "f53b9c85fb97252dbf8019b46128d82c497b088211642e9ac8e91389013548ce",
	"12,0,1,1": "ee07a0aef3c5ff9886220b3e6e993c6e23a6ff74d12cda8fc83bc0f0d2ec166c",
	"12,1,0,0": "6804893d31603d385f3fb33e77d9b726bce4aada62aeb426b4f47429797bc3c7",
	"12,1,0,1": "0003545b0ef76f60d4c304f65a2819c088b8bc8513253d64fe0867ce53d9d128",
	"12,1,1,0": "920bb328bbea2ecde3fe8d3698a1070bcec7fbecaac0583d1325e85e75c6c53a",
	"12,1,1,1": "7fd8cc39badd9c4034bc91dd67d469a26e76f1a23ed31ca9bfe75e7fa182740a",
	"12,2,0,0": "a5612ab5150a12cefb7c229c41c64d2590253673090e50200d5e880c4dfd42c2",
	"12,2,0,1": "6e13694acd602a3f39152a4e1697b90e0fd6145fad91cde30af0548fc77ff3fe",
	"12,2,1,0": "6d3c8d22e38f23e67bdf74b4762810801ab1613dbab9190d82afef1b8080df25",
	"12,2,1,1": "ba2aa6d9d6d7bcd7ead2500d2bfbf8198f2fddda8e9d61e11b8d8b8c28dfec97",
	"13,0,0,0": "bf010690acbe902eb8bfea5212bf19332db3396b75c8054bf72a7be6cca5ce4d",
	"13,0,0,1": "b7c25964a60eb441537c4d52b61e6ccdf2e1cc070720e54f0d5e65553d88f2eb",
	"13,0,1,0": "cf5e9bd49fde2a6a481633e692a1b710766e1fd83aee0956aa94c517380ba1ca",
	"13,0,1,1": "5de9845e58d745e52ef7d81005f86382c2a1e3153951ed96a499053d6329b7a3",
	"13,1,0,0": "4e2498bedc8149db06eaf8173ab330f06561ab227432f346cb8fe40a43e203f7",
	"13,1,0,1": "9fdb126b75812383be6106c34b9d9f1a5e17e9127dc2e41ebdcc9e45c20dd666",
	"13,1,1,0": "634becc70887faa3cbd1cc75b1d2dc69d634fe99b5ce48ace626359e52e1ebaa",
	"13,1,1,1": "d134b999c66a529ca61275cf7e6e48a2ab2a65da05962a2dc8ba6402ae4eccee",
	"13,2,0,0": "d67937c910b807b37d50947e30b7bbeac6503e3ca8d6b5862a6dce564cde3e64",
	"13,2,0,1": "39e6b7a88e9a816d2d1f84e88f1def0a8eb3e7c78119273f3806d801f8f98962",
	"13,2,1,0": "c6d52715ffb8b957ae217da14405b9c8fd3007c27672f93f50b941353a09a9a9",
	"13,2,1,1": "5867221da4a9b2c2aae9a96d416108749a315030c27cdcdb70df47049091de72",
	"14,0,0,0": "0c5959f1944ee895e8ff92b1182b6a51f9da7c80d17f878b0203b136b8ddf540",
	"14,0,0,1": "b1b548b271fb1743875b00ad2e74ebcfe3b32423ecfcbae600b797a0e1202dab",
	"14,0,1,0": "9a0213ee1e3c960034b2793b2c538df33c6b34d82430fb7266e3f7156fa7294a",
	"14,0,1,1": "febc5fea8ff49d1d392a6cdf51a8e2393541ac4f9f67ddae0eb4565ad5354946",
	"14,1,0,0": "79572d0d5d918ce43a399074fdbd17f133942b989c141943afe3f343ae573b95",
	"14,1,0,1": "1fd6db336041fd7970d46489d595362772501349abe33bd7a5e52b0488ce9687",
	"14,1,1,0": "a60fe9ecfd3ca85cf32e6369df78d3e31a30b90d29be0c7dd08b2e9120bd24af",
	"14,1,1,1": "c97146adac2dccbb35cc54e2ba405bc10500859ddabdcf11b2cbbd0d81b1d4e4",
	"14,2,0,0": "7cadf41169099063200c3916190a7a450f3b3d897087d802716fb0bb9175481b",
	"14,2,0,1": "4ed644079119c956cd84ea3db2fec95e64ad1544406b94c3fd20cfc95d862fa9",
	"14,2,1,0": "76561f18d8bea4ee2413e83640ba89c68f46220844272732049d6bd4aa2550c0",
	"14,2,1,1": "10c5177d638345f5dc1a16eb033cf12b96f7016a7f1f28db374d97ccfe1f056d",
	"15,0,0,0": "4cd67c7ecfb13d7ef479522c7f02ecdba5ac73dbd32da455ab07b00f00b1f16f",
	"15,0,0,1": "4c5df26618f36755326f5d36112825a5d3e1aa38c2c487c7605aab12d96382b0",
	"15,0,1,0": "88f5bcacd3e1c95857e78d125604d31ff1d106bd1623b9695c258308223acaa6",
	"15,0,1,1": "ff483680229d6852450d625a789f50458582fc96fb6613b5c7cfa67d6790567c",
	"15,1,0,0": "f72f7665fc4fa0e5cb6f755c3301fd7da10e8aadda4f940d7845387205c41e47",
	"15,1,0,1": "e01e28a3f2bf1aa332f1f65d02168e5a2d6808adc0661271de0f46fc9605e058",
	"15,1,1,0": "222aa874ef4e3d0169ff0beb2d2d3be0dcf61524f18a658dcfca26a9b7b0547b",
	"15,1,1,1": "05648af316c675cd072a52d131dcc3db297bef87cbab55cb08e2d4446d035512",
	"15,2,0,0": "4104fc2bfb73aaa7f4c6fc9c60aa11a7ac3aabfc9c20cc351fc09350d5fa9856",
	"15,2,0,1": "f1cf63a118e43945d5fee790c9206f6ec6e9e524db852ff5abaa72f39ef8977a",
	"15,2,1,0": "b16e577d1da6156d928f6620931bfea0b3f9d7cffc666ad2bf6137b4d0e63ad8",
	"15,2,1,1": "d3c58cb43801257f16f6c442ae42e7104abc8c986bb553f2329d5b2a4c896104",
	"16,0,0,0": "cfb06ddf67a3fc16e53c88d0376db5e546dec90bb2fc36867b03d1c5633e307e",
	"16,0,0,1": "c4a57c061eba5e6e86709d2820fed9e7e88bf9749f2a5df358d9f62f4dfdd6ef",
	"16,0,1,0": "9e8ed4cc01543fbda00acb4d13cc3c25118b13ceab247d85d687c48e46f3c54d",
	"16,0,1,1": "308a83ae96fdce1ba96684b32f6486a6f5b398d607f6e1d95086dc0d2ddb65ef",
	"16,1,0,0": "35bcc11db2c04864e860ff77328a2f9b1951517f0d45e46b3e2b3075cb57c74c",
	"16,1,0,1": "bfa3a8f68e03b533f2deed9f8311710ddc7045cdb51aaaca9282342d271317ea",
	"16,1,1,0": "e2d3e53e8decd2d0d319308e24e69524ffec0deeb34d2674344ac45051804cb8",
	"16,1,1,1": "b01b9c0d354911b6ab8ecc530189d21e25734ce6fc800600e830510c403ee6b2",
	"16,2,0,0": "5daaaac4cf4d68892a056f9dbcbf23f422a1caee6b4345a61053be3ba72b8b7f",
	"16,2,0,1": "ae4c6c6df2094c257321ce71785297d1d10c526c34b93b5409bcbffd8f438931",
	"16,2,1,0": "660c899b61f26326061b429b9615a0781498f74edf0a22ed1f5d804f7b1b0ad5",
	"16,2,1,1": "8c896cbddffef13932941fe60316a24add12aedfda797c9438e17f5d41485825",
	"17,0,0,0": "619d97dbeb0ce950403768bc9663f84b10a75509b03e72409076e371dbbc52bb",
	"17,0,0,1": "acd7885cf5c70f180bc7d7d61af90c862e8a9c2591be286ce7bd477adf57df33",
	"17,0,1,0": "6e876222fb8690cb09cba91c2415b772d28fdd238eecd2edc573fcf442defff8",
	"17,0,1,1": "ea17c2ce408b373270c5e955c638aaf24a05df4405282b87cd7df661f128f3c7",
	"17,1,0,0": "b991895284ba1bdd3b93f660f41cae452375166a7ff2565753d047a66675ac52",
	"17,1,0,1": "9934cfbc6b5eca7847de14e62dbeff441223cdcf2302c1c01242200a8c0482dd",
	"17,1,1,0": "d9f885b363287636077cce5fc4a1a333805b33184452222a6f32c24080f0afff",
	"17,1,1,1": "7b13fb9407f1a69508ac0cd2e990462c6ff637c361b4ba911f9c241f339ba0b8",
	"17,2,0,0": "c746ca80cd3a61d762420fa1c37fafe9e5eeeb95ba2a3455b44cb3ba1b2181f7",
	"17,2,0,1": "dcdb543e9018a7ea86385c40cd899a4beaf4396dcf801bb51a44e0d06643eb9e",
	"17,2,1,0": "d67dcad4a7d387e0e37e2035a9b7f41d4bab347801dffd4515ecbfc9b7f92447",
	"17,2,1,1": "7037a40fa88056ee54b83d3b272a90ee593d8a2ff97ce074bf2316051e54dfb2",
}


static func _hash_bytes(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


static func _hash_mesh(mesh: Mesh) -> String:
	var arrays: Array = mesh.surface_get_arrays(0)
	var bytes := PackedByteArray()
	bytes.append_array(arrays[Mesh.ARRAY_VERTEX].to_byte_array())
	bytes.append_array(arrays[Mesh.ARRAY_NORMAL].to_byte_array())
	bytes.append_array(arrays[Mesh.ARRAY_INDEX].to_byte_array())
	bytes.append_array(arrays[Mesh.ARRAY_COLOR].to_byte_array())
	return _hash_bytes(bytes)


static func _hash_recorded(recorded: Array) -> String:
	var bytes := PackedByteArray()
	bytes.append_array(recorded[0].to_byte_array())
	bytes.append_array(recorded[1].to_byte_array())
	bytes.append_array(recorded[2].to_byte_array())
	return _hash_bytes(bytes)


static func _fingerprint_checks(view, check: Callable) -> void:
	# The reference is the pre-seasonal production: pilot switch off for this section.
	Outfits.enabled = false
	var local := ModelLOD.new()
	local.configure(view)
	var colours := [Color("cf825b"), Color("5a3d99")]
	# The exact 3D mesh bytes are platform-specific; only Linux x86_64 has a
	# verified exact reference (other Linux architectures fall back to the
	# Windows reference and will mismatch there by design).
	var reference_3d: Dictionary = _FINGERPRINT_3D_LINUX if OS.get_name() == "Linux" and (Engine.get_architecture_name() == "x86_64" or OS.has_feature("x86_64")) else _FINGERPRINT_3D
	for look in Looks.count():
		for lod in 3:
			for cap in [0, 1]:
				for ci in colours.size():
					var mesh: Mesh = local.mesh("person", colours[ci], lod, look, cap).mesh
					var key := "%d,%d,%d,%d" % [look, lod, cap, ci]
					check.call(reference_3d.has(key) and _hash_mesh(mesh) == reference_3d[key],
						"Production look %d LOD %d cap %d colour %d matches the 0ba83e3 fingerprint" % [look, lod, cap, ci])
	CharacterArt.cached_looks = false
	for look in Looks.count():
		for cap in [0, 1]:
			for ci in colours.size():
				var canvas := BatchCanvas.new(null)
				canvas.draw_set_transform(Vector2(10, 20), 0.3)
				CharacterArt.draw_character(canvas, "person", colours[ci], cap == 1, look, cap)
				var key := "%d,%d,%d" % [look, cap, ci]
				check.call(_FINGERPRINT_2D.has(key) and _hash_recorded(canvas.recorded()) == _FINGERPRINT_2D[key],
					"The 2D look %d cap %d colour %d matches the 0ba83e3 fingerprint" % [look, cap, ci])
	CharacterArt.cached_looks = true
	Outfits.enabled = true


## A ModelLOD whose preparation builds at most one shape per call, so the cold
## Christmas switch below crosses the intermediate readiness states deterministically.
class OneShapeLOD extends ModelLOD:
	func prepare_person_shapes(poses: Array, dress: int, budget_us := 2500) -> void:
		super(poses, dress, 1)


## Counts displayed-dress reports, so the steady-state check can prove that a
## settled view reports nothing (and therefore scans nothing) per sync.
class CountingLOD extends ModelLOD:
	var displayed_reports := 0

	func set_displayed_dresses(by_look: Dictionary) -> void:
		displayed_reports += 1
		super(by_look)


## Cold Christmas switch in the real view: with a fresh shape cache the payload
## keeps its plain mesh while the Christmas shapes of its look are missing
## (after the first and the second prepared LOD alike) and swaps it only once
## all three LOD shapes are ready.
static func _cold_switch_checks(view, check: Callable) -> void:
	var saved = view.model_lod
	var sliced := OneShapeLOD.new()
	sliced.configure(view)
	view.model_lod = sliced
	view.christmas = false
	view.sync()
	var poses: Array = view.source.read_payloads()
	var target_id := -1
	var target_look := 0
	for pose in poses:
		if pose.kind == "person" and view.payloads.has(pose.id):
			target_id = pose.id
			target_look = Looks.normalize(pose.look)
			break
	check.call(target_id >= 0, "The cold-switch check finds a person payload")
	if target_id < 0:
		view.model_lod = saved
		return
	var before: Mesh = (view.payloads[target_id].get_child(0) as MeshInstance3D).mesh
	view.christmas = true
	var saw_intermediate := false
	var swapped := false
	for i in 40:
		view.sync()
		var mask: PackedByteArray = sliced._ready_masks[1]
		var bits: int = mask[target_look] if target_look < mask.size() else 0
		var now: Mesh = (view.payloads[target_id].get_child(0) as MeshInstance3D).mesh
		if bits != 7:
			if bits != 0:
				saw_intermediate = true
			check.call(now == before, "Cold Christmas switch keeps the plain mesh while %d of 3 LOD shapes are ready" % _count_bits(bits))
		else:
			# All shapes ready does not mean this sync already swapped (the
			# swap itself is budgeted): keep syncing until the mesh changes.
			swapped = now != before
			if swapped:
				break
	check.call(saw_intermediate and swapped, "Cold Christmas switch swaps the mesh only after all three LOD shapes are ready")
	view.model_lod = saved
	view.christmas = false
	view.sync()


static func _count_bits(value: int) -> int:
	var n := 0
	var rest := value
	while rest != 0:
		n += rest & 1
		rest >>= 1
	return n


## Character Art III A/B display switch: presentation only, never saved. Only the C
## reference and production D remain; the removed diagnostics are rejected.
static func _variant_checks(view, world, check: Callable) -> void:
	var saved_before := JSON.stringify(Main.WorldStore.capture(world))
	check.call(PersonLookAssign.variant() == "D" and not PersonLookAssign.reference_only, "Production draws variant D")
	check.call(not PersonLookAssign.set_variant("X") and not PersonLookAssign.set_variant("E4") and not PersonLookAssign.set_variant("EP")
		and not PersonLookAssign.set_variant("F") and not PersonLookAssign.set_variant("G") and not PersonLookAssign.set_variant("GA")
		and not PersonLookAssign.set_variant("L12") and not PersonLookAssign.set_variant("D0") and PersonLookAssign.variant() == "D",
		"Removed diagnostic variants are rejected and keep production D")
	check.call(PersonLookAssign.set_variant("C") and PersonLookAssign.display_look(7) == 0 and PersonLookAssign.variant() == "C",
		"C shows every person as look 0")
	check.call(PersonLookAssign.set_variant("reference") and PersonLookAssign.variant() == "C", "The reference alias selects C")
	PersonLookAssign.reset_variant()
	check.call(PersonLookAssign.variant() == "D" and PersonLookAssign.display_look(7) == 7, "Reset returns to production D and the saved look")
	check.call(PersonLookAssign.apply_cli(PackedStringArray(["--character-reference"])) and PersonLookAssign.variant() == "C"
		and PersonLookAssign.reference_only, "--character-reference stays an alias of variant C")
	PersonLookAssign.reset_variant()
	check.call(not PersonLookAssign.apply_cli(PackedStringArray(["--character-variant=Q"])), "An unknown CLI variant fails the run")
	var serial := PersonLookAssign.variant_serial
	check.call(not PersonLookAssign.apply_cli(PackedStringArray(["--character-reference", "--character-variant=G", "--character-variant=Q"]))
		and PersonLookAssign.variant() == "D" and PersonLookAssign.variant_serial == serial, "A removed CLI variant is rejected before any argument is applied")
	check.call(PersonLookAssign.apply_cli(PackedStringArray(["--character-variant=C"])) and PersonLookAssign.variant() == "C"
		and PersonLookAssign.display_look(5) == 0, "The CLI accepts the C reference")
	PersonLookAssign.reset_variant()
	var PerfFixes = load("res://experiments/view3d/perf_fixes.gd")
	var production_label: String = PerfFixes.label()
	check.call(PerfFixes.apply("0") and PerfFixes.label() == "0" and PerfFixes.apply("") and PerfFixes.label() == production_label
		and not PerfFixes.apply("O3") and PerfFixes.apply("o2") and PerfFixes.label() == "O2", "Empty perf fixes mean production, 0 none, unknown names fail")
	check.call(PerfFixes.apply("B1A") and PerfFixes.label() == "B1A"
		and PerfFixes.apply("B1A+B1B+B1C+B1D") and PerfFixes.label() == "B1A+B1B+B1C+B1D", "The VI-B1 fixes can be measured alone and combined")
	PerfFixes.reset()
	# The game never reads the switch: only the benchmark and the experiment call apply_cli.
	var callers: Array = []
	var scanned := 0
	var directories := ["res://scripts"]
	while not directories.is_empty():
		var directory: String = directories.pop_back()
		for sub in DirAccess.get_directories_at(directory): directories.append(directory.path_join(sub))
		for file in DirAccess.get_files_at(directory):
			if not file.ends_with(".gd") or file == "person_look_assign.gd": continue
			scanned += 1
			var text := FileAccess.get_file_as_string(directory.path_join(file))
			if "apply_cli(" in text or "set_variant(" in text or "reference_only =" in text: callers.append(directory.path_join(file))
	check.call(callers.is_empty() and scanned > 50, "No game script in scripts/ or its subfolders can switch the character variant (%d scanned) %s" % [scanned, str(callers)])
	# A C -> D switch on one cache must drop the look 0 templates and prepare the real look.
	var colour := shirt_for_tests()
	var switching := ModelLOD.new()
	switching.configure(view)
	PersonLookAssign.set_variant("C")
	var reference_pose := [{"kind": "person", "look": PersonLookAssign.display_look(5)}]
	for i in 20:
		if switching.pending_person_shapes(reference_pose, false) == 0: break
		switching.prepare_person_shapes(reference_pose, false, 100000)
	var c_zero: Mesh = switching.mesh("person", colour, 0, 0).mesh
	check.call(switching.person_shapes_ready(0, false) and c_zero.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == view.model_lod.mesh("person", colour, 0, 0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
		"C draws the same look 0 mesh as production D")
	PersonLookAssign.reset_variant()
	var catalogue_pose := [{"kind": "person", "look": 5}]
	for i in 20:
		if switching.pending_person_shapes(catalogue_pose, false) == 0: break
		switching.prepare_person_shapes(catalogue_pose, false, 100000)
	var d_five: Mesh = switching.mesh("person", colour, 0, 5).mesh
	check.call(switching.person_shapes_ready(5, false) and not switching.person_shapes_ready(0, false) and d_five != c_zero
		and d_five.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] != c_zero.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
		"After C -> D one cache prepares the real look 5 instead of the reference shape")
	check.call(JSON.stringify(Main.WorldStore.capture(world)) == saved_before and PersonLookAssign.variant() == "D", "No variant changes the saved world or the stored looks")


## The fixed animal models share one template per species and LOD.
static func _animal_model_checks(view, world, check: Callable) -> void:
	var animals: Array = []
	for kind in View.ANIMAL_KINDS:
		var item := Main.Cargo.new()
		item.character_kind = kind
		world._cargo_layer.add_child(item)
		item.position = Vector2(700 + animals.size() * 60, 330)
		world._cargo.append(item)
		animals.append(item)
	var budgets := AnimalModel.BUDGETS
	for kind in View.ANIMAL_KINDS:
		var boxes: Array = []
		for lod in 3:
			var template: Dictionary = view.model_lod.mesh(kind, Color("cf825b"), lod)
			var mesh: Mesh = template.mesh
			var box: AABB = mesh.get_aabb()
			var arrays: Array = mesh.surface_get_arrays(0)
			boxes.append(box)
			check.call(_triangles(mesh) <= budgets[lod], "Animal %s LOD %d stays within %d triangles (%d)" % [kind, lod, budgets[lod], _triangles(mesh)])
			check.call(mesh.get_surface_count() == 1 and template.material == view.vertex_material(), "Animal %s LOD %d is one surface with the shared vertex material" % [kind, lod])
			check.call(box.position.y >= -0.001 and box.position.y <= 0.001, "Animal %s LOD %d keeps its feet on y = 0" % [kind, lod])
			check.call(_has_colour(arrays[Mesh.ARRAY_COLOR], _animal_coat(kind)), "Animal %s LOD %d carries the 2D coat colour" % [kind, lod])
		check.call(boxes[0].size.y > 0.0 and boxes[0].size.y <= 0.69, "Animal %s fits the figure height limit (%.3f m)" % [kind, boxes[0].size.y])
		for lod in [1, 2]:
			check.call(absf(boxes[lod].size.y - boxes[0].size.y) <= 0.03, "Animal %s LOD %d keeps the LOD 0 height" % [kind, lod])
			check.call(absf(boxes[lod].size.x - boxes[0].size.x) <= 0.09 and absf(boxes[lod].size.z - boxes[0].size.z) <= 0.06, "Animal %s LOD %d keeps the LOD 0 outline" % [kind, lod])
		var tiers := [_triangles(view.model_lod.mesh(kind, Color("cf825b"), 0).mesh), _triangles(view.model_lod.mesh(kind, Color("cf825b"), 1).mesh), _triangles(view.model_lod.mesh(kind, Color("cf825b"), 2).mesh)]
		check.call(tiers[0] > tiers[1] and tiers[1] > tiers[2], "Animal %s has successively cheaper LODs (%s)" % [kind, str(tiers)])
		check.call(view.model_lod.mesh(kind, Color.RED, 0).mesh == view.model_lod.mesh(kind, Color.BLUE, 0).mesh, "Animal %s ignores the passenger colour in its cache key" % [kind])
		var eye := AnimalModel.eye_positions(kind)
		check.call(eye.x > 0.12 and eye.y > 0.10 and eye.y < 0.50, "Animal %s reports a real eye centre (%.3f, %.3f)" % [kind, eye.x, eye.y])
		var eye_arrays: Array = view.model_lod.mesh(kind, Color("cf825b"), 0).mesh.surface_get_arrays(0)
		var eye_vertices: PackedVector3Array = eye_arrays[Mesh.ARRAY_VERTEX]
		var eye_colours: PackedColorArray = eye_arrays[Mesh.ARRAY_COLOR]
		var eye_sum := Vector3.ZERO
		var eye_count := 0
		for i in eye_vertices.size():
			if eye_vertices[i].z > 0.0 and eye_colours[i].is_equal_approx(Color("4d423b")):
				eye_sum += eye_vertices[i]
				eye_count += 1
		var eye_centre: Vector3 = eye_sum / maxi(1, eye_count)
		check.call(eye_count > 0 and absf(eye_centre.x - eye.x) <= 0.02 and absf(eye_centre.y - eye.y) <= 0.02 and absf(eye_centre.z - AnimalModel.eye_z()) <= 0.02,
			"Animal %s eye centre matches the eye disc geometry (%.3f, %.3f, %.3f)" % [kind, eye_centre.x, eye_centre.y, eye_centre.z])

	view.sync()
	for item in animals:
		var id: int = item.get_instance_id()
		var kind: String = item.character_kind
		var model: Node3D = view.payloads[id]
		var anchor := model.transform
		check.call(model.get_meta("character_kind", "") == kind and model.get_child_count() == 1
			and absf(anchor.origin.y) < 0.001, "%s uses the LOD model with its feet on the ground" % kind)
		view.camera.position = model.position + Vector3(0, 0.3, 1)
		view.camera.look_at(model.position + Vector3(0, 0.2, 0))
		view.model_lod.update(720, true)
		check.call(model.get_meta("lod_level", -1) == 0, "The camera selects LOD 0 near the %s" % kind)
		view.set_cab_subject(id)
		for lod in 3:
			view.model_lod.set_character_lod(model, lod)
			var part: MeshInstance3D = model.get_child(0)
			check.call(part.mesh == view.model_lod.mesh(kind, Color.WHITE, lod).mesh and part.layers == 2
				and model.transform == anchor, "%s shares LOD %d without moving or showing its hidden mesh" % [kind, lod])
		view.set_cab_subject(0)
	var animal: Main.Cargo = animals[0]
	var animal_id := animal.get_instance_id()
	var original: Node3D = view.payloads[animal_id]
	var near_mesh: Mesh = view.model_lod.mesh(animal.character_kind, Color.WHITE, 0).mesh
	var middle_mesh: Mesh = view.model_lod.mesh(animal.character_kind, Color.WHITE, 1).mesh
	view.model_lod.set_character_lod(original, 1)
	# Cargo colour changes replace the node while both use the same animal templates.
	animal.person_color = Color.RED
	view.sync()
	var replacement: Node3D = view.payloads[animal_id]
	var replacement_part: MeshInstance3D = replacement.get_child(0)
	var kept_level: bool = replacement != original and replacement.get_meta("lod_level", -1) == 1 and replacement_part.mesh == middle_mesh
	var templates: Dictionary = view.model_lod.animal_templates
	view.model_lod.animal_templates = {}
	view.camera.position = replacement.position + Vector3(0, 0.3, 1)
	view.camera.look_at(replacement.position + Vector3(0, 0.2, 0))
	view.model_lod._head(720.0)
	var reused_level: bool = replacement.get_meta("lod_level", -1) == 0 and replacement_part.mesh == near_mesh and view.model_lod.animal_templates.is_empty()
	view.model_lod.animal_templates = templates
	check.call(kept_level and reused_level, "Animal replacement keeps LOD 1 (%s) and _head reuses LOD 0 with an empty animal cache (%s)" % [kept_level, reused_level])
	var rabbit_width: float = view.model_lod.mesh("rabbit", Color.WHITE, 0).mesh.get_aabb().size.z
	check.call(rabbit_width >= 0.37 and rabbit_width <= 0.41,
		"The sitting rabbit stays about 0.39 m wide for the vehicle seats (%.3f m)" % rabbit_width)
	view.model_lod_enabled = false
	view.sync()
	for item in animals:
		var kind: String = item.character_kind
		var model: Node3D = view.payloads[item.get_instance_id()]
		var part: MeshInstance3D = model.get_child(0)
		var template: Dictionary = view.model_lod.mesh(kind, Color.WHITE, 0)
		check.call(not model.has_meta("lod_level") and part.mesh == template.mesh
			and part.material_override == template.material and absf(model.position.y) < 0.001,
			"Without camera LOD %s uses the shared LOD 0 model on the ground" % kind)
		world._cargo.erase(item)
		item.queue_free()
	view.model_lod_enabled = true
	view.sync()


## VI-C animal walk: default off with the exact legacy templates; on,
## LOD 0/1 gain the UV2 part attribute (LOD 2 stays plain) and the rig
## mapping keeps every vertex at or above the ground through the gait.
static func _animal_walk_checks(view, world, tree, check: Callable) -> void:
	check.call(RenderOptions.gameplay().animal_walk_request == "auto"
		and RenderOptions.diagnostic(RenderOptions.PROFILE_LEGACY_TABLET).animal_walk_request == "off"
		and RenderOptions.diagnostic(RenderOptions.PROFILE_ORIGINAL).animal_walk_request == "off"
		and RenderOptions.diagnostic(RenderOptions.PROFILE_NO_MSAA).animal_walk_request == "off",
		"The animal walk request defaults to auto in the game profile and off in diagnostic profiles")
	# The legacy-template checks below opt back into the off path explicitly.
	view.options.animal_walk_request = "off"
	check.call(AnimalRig.pivot_for("dog", AnimalRig.PART_LEG_FRONT_ZPOS) == Vector3(0.085, 0.095, 0.062)
		and absf(AnimalRig.limb_angle("dog", 1, 0.0, 1.0) - 0.16) < 0.0001
		and absf(AnimalRig.limb_angle("dog", 4, 0.0, 1.0) - 0.16) < 0.0001
		and absf(AnimalRig.limb_angle("dog", 2, 0.0, 1.0) + 0.16) < 0.0001
		and absf(AnimalRig.limb_angle("dog", 3, 0.0, 1.0) + 0.16) < 0.0001,
		"Dog diagonal leg pairs share one swing sign against the other pair")
	check.call(absf(AnimalRig.limb_angle("cat", 1, 0.0, 1.0) - 0.15) < 0.0001
		and absf(AnimalRig.limb_angle("cat", 3, 0.5, 1.0) - 0.15) < 0.0001
		and absf(AnimalRig.limb_angle("cat", 2, 1.0, 1.0) - 0.15) < 0.0001
		and absf(AnimalRig.limb_angle("cat", 4, 1.5, 1.0) - 0.15) < 0.0001,
		"Cat legs run the lateral sequence front, back, front, back")
	var zero_ok := true
	for kind in AnimalRig.KINDS:
		if AnimalRig.ground_lift(kind, 0.3, 0.0) != 0.0 \
				or AnimalRig.limb_transform(kind, 1, 0.3, 0.0) != Transform3D.IDENTITY:
			zero_ok = false
	check.call(zero_ok, "At zero strength every animal part rests and the ground lift is zero")
	check.call(not AnimalRig.bob_compensated("rabbit")
		and AnimalRig.bob_compensated("cat") and AnimalRig.bob_compensated("dog")
		and AnimalRig.bob_compensated("turtle") and AnimalRig.bob_compensated("deer"),
		"Only the rabbit keeps its walking bob uncompensated in 3D")
	var walk_lod := ModelLOD.new()
	walk_lod.configure(view)
	var expected_parts := {
		"rabbit": [1, 2, 6, 7], "cat": [1, 2, 3, 4, 8], "dog": [1, 2, 3, 4, 8],
		"turtle": [1, 2, 3, 4, 5], "deer": [1, 2, 3, 4, 5, 6, 7]}
	var off_tris := {}
	for kind in AnimalRig.KINDS:
		var off_entry: Dictionary = walk_lod.mesh(kind, Color.WHITE, 0)
		var off_arrays: Array = off_entry.mesh.surface_get_arrays(0)
		off_tris[kind] = (off_arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		check.call(off_entry.material == view.vertex_material() and off_arrays[Mesh.ARRAY_TEX_UV2] == null,
			"With the animal walk switch off the %s template is the plain legacy mesh" % kind)
	view.options.animal_walk_request = "shader"
	var helper := PersonWalk.new()
	for kind in AnimalRig.KINDS:
		for lod in [0, 1]:
			var on_entry: Dictionary = walk_lod.mesh(kind, Color.WHITE, lod)
			var on_arrays: Array = on_entry.mesh.surface_get_arrays(0)
			var on_uv2: PackedVector2Array = on_arrays[Mesh.ARRAY_TEX_UV2]
			var on_tris: int = (on_arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			check.call(on_entry.material == view.vertex_material()
				and on_uv2.size() == (on_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(),
				"%s LOD %d gains one UV2 per vertex and keeps the plain template material" % [kind, lod])
			if lod == 0:
				check.call(on_tris == int(off_tris[kind]),
					"The walk attribute changes no triangle count of the %s" % kind)
				var codes := {}
				for uv in on_uv2:
					codes[int(round(uv.x))] = true
				var parts_ok := true
				for code in (expected_parts[kind] as Array):
					if not codes.has(int(code)):
						parts_ok = false
				check.call(parts_ok, "The %s bakes its moving part codes into UV2 (%s)" % [kind, str(expected_parts[kind])])
				# Ground contact + real motion, sampled over the gait from
				# the same rig mapping the shader and rigid parts use.
				# Each phase minimum is compared with the static base
				# (lowest unposed vertex): no penetration and no float
				# beyond the probe-fitted band, on the real geometry.
				var min_y := INF
				var max_disp := 0.0
				var verts: PackedVector3Array = on_arrays[Mesh.ARRAY_VERTEX]
				var base_y := INF
				for v_point in verts:
					base_y = minf(base_y, v_point.y)
				var phase_min_low := INF
				var phase_min_high := -INF
				for step in 41:
					var phase := float(step) * 0.05
					var lift: float = AnimalRig.ground_lift(kind, phase, 1.0)
					var phase_min := INF
					for vi in verts.size():
						var code := int(round(on_uv2[vi].x))
						var p: Vector3 = verts[vi]
						if code > 0:
							p = AnimalRig.limb_transform(kind, code, phase, 1.0) * p
						p.y += lift
						phase_min = minf(phase_min, p.y)
						min_y = minf(min_y, p.y)
						max_disp = maxf(max_disp, p.distance_to(verts[vi]))
					phase_min_low = minf(phase_min_low, phase_min)
					phase_min_high = maxf(phase_min_high, phase_min)
				check.call(min_y >= -0.001,
					"The %s gait never penetrates the ground (min %.4f m at full strength)" % [kind, min_y])
				check.call(phase_min_low >= base_y - 0.001 and phase_min_high <= base_y + 0.0025,
					"The %s gait stays planted against its static base (phase minima %.4f..%.4f m around %.4f m)" % [kind, phase_min_low, phase_min_high, base_y])
				if kind in ["rabbit", "turtle"]:
					check.call(phase_min_high <= base_y + 0.0005 and phase_min_low >= base_y - 0.0005,
						"The %s needs no ground lift at all (phase minima %.4f..%.4f m)" % [kind, phase_min_low, phase_min_high])
				check.call(max_disp > 0.004,
					"The %s gait visibly moves its parts (max %.4f m)" % [kind, max_disp])
				# Rigid split: lossless, body plus exactly the rigid codes.
				var split: Dictionary = AnimalWalk.split_animal_mesh(on_entry.mesh, AnimalRig.rigid_codes(kind))
				var split_tris := 0
				for key in split:
					split_tris += (split[key].surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				var split_ok: bool = split.has("body") and split_tris == on_tris
				for code in AnimalRig.rigid_codes(kind):
					if not split.has(int(code)):
						split_ok = false
				check.call(split_ok, "The %s rigid split keeps body plus its rigid parts with no triangle lost" % kind)
				var parts_a: Dictionary = helper.animal_parts_for(on_entry.mesh, kind)
				var parts_b: Dictionary = helper.animal_parts_for(on_entry.mesh, kind)
				check.call(parts_a.get("body") == parts_b.get("body") and helper.animal_cache_count() >= 1,
					"The %s rigid submeshes are built once and shared" % kind)
				check.call(helper.release_rigid_source(on_entry.mesh) and not helper.release_rigid_source(on_entry.mesh),
					"Releasing the %s rigid entry drops it exactly once" % kind)
		var lod2_entry: Dictionary = walk_lod.mesh(kind, Color.WHITE, 2)
		check.call(lod2_entry.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] == null,
			"%s LOD 2 has no walk attribute and stays static" % kind)
	# Shader source parity: both deform formulations carry the same rig
	# constants, ground pair and proven fragment path.
	var dog_branch: String = AnimalRig.shader_code("dog", false)
	var dog_mix: String = AnimalRig.shader_code("dog", true)
	var dog_pivot_glsl: String = View._glsl_vec3(AnimalRig.pivot_for("dog", 1))
	var tail_pivot_glsl: String = View._glsl_vec3(AnimalRig.pivot_for("dog", 8))
	check.call(dog_branch.contains("animal_phase") and dog_branch.contains(dog_pivot_glsl)
		and dog_branch.contains(tail_pivot_glsl) and dog_branch.contains("GROUND_R = 0.0095")
		and dog_branch.contains("rotate_y") and dog_branch.contains("ALBEDO = COLOR.rgb")
		and not dog_branch.contains("%DEFORM%") and dog_branch.contains("%SPECULAR%"),
		"The animal branch shader carries rig pivots, ground pair and fragment path")
	check.call(dog_mix.contains("VERTEX = mix(VERTEX") and dog_mix.contains(dog_pivot_glsl)
		and dog_mix.contains("GROUND_R = 0.0095"),
		"The animal mix shader carries the same rig constants as the branch")
	var compat_before: bool = view.shadow_compatibility
	var animal_cache_before: int = (view.get("_animal_walk_materials") as Dictionary).size()
	view.shadow_compatibility = true
	check.call(view.animal_walk_material("dog") == null
		and (view.get("_animal_walk_materials") as Dictionary).size() == animal_cache_before,
		"The animal walk material factory creates nothing on a workaround device")
	var pv_animal: ShaderMaterial = view.animal_walk_material("dog", true)
	check.call(pv_animal.shader.code.contains("ALPHA_SCISSOR_THRESHOLD = 0.0;")
		and pv_animal.shader.code.contains("VERTEX = mix(VERTEX"),
		"The forced PowerVR animal variant carries the alpha-scissor selection and mix deform")
	view.shadow_compatibility = compat_before
	var plain_animal: ShaderMaterial = view.animal_walk_material("dog")
	check.call(plain_animal.shader.code.contains(dog_pivot_glsl)
		and not plain_animal.shader.code.contains("%SPECULAR%")
		and not plain_animal.shader.code.contains("ALPHA_SCISSOR_THRESHOLD"),
		"The plain animal walk shader carries the substituted rig pivot")
	# Multi-holder rigid cache: two same-template dogs share one split;
	# stopping one must not drop the shared entry while the other still
	# draws from it, and re-acquiring its slot reuses the same build.
	var cache_helper := PersonWalk.new()
	var cache_plain: Material = view.vertex_material()
	var dog_model_a: Node3D = walk_lod.character("dog", Color.WHITE)
	var dog_model_b: Node3D = walk_lod.character("dog", Color.WHITE)
	walk_lod.set_character_lod(dog_model_a, 0)
	walk_lod.set_character_lod(dog_model_b, 0)
	var dog_pose_a := WorldState.PayloadPose.new()
	dog_pose_a.id = 990001
	dog_pose_a.kind = "dog"
	dog_pose_a.walking = true
	var dog_pose_b := WorldState.PayloadPose.new()
	dog_pose_b.id = 990002
	dog_pose_b.kind = "dog"
	dog_pose_b.walking = true
	dog_pose_b.walk_distance = 0.35
	cache_helper.update(dog_pose_a, dog_model_a, 0.5, true, null, cache_plain, false, PersonWalk.TECHNIQUE_RIGID)
	cache_helper.update(dog_pose_b, dog_model_b, 0.5, true, null, cache_plain, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(cache_helper.is_holder(990001) and cache_helper.is_holder(990002)
		and cache_helper.animal_rigid_builds == 1 and cache_helper.animal_cache_count() == 1,
		"Two rigid dogs share one derived split (builds %d, cache %d)" % [cache_helper.animal_rigid_builds, cache_helper.animal_cache_count()])
	dog_pose_a.walking = false
	for i in 6:
		cache_helper.update(dog_pose_a, dog_model_a, 0.1, true, null, cache_plain, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(not cache_helper.is_holder(990001) and cache_helper.is_holder(990002)
		and _animal_pivots_of(dog_model_b).size() == 5
		and cache_helper.animal_rigid_builds == 1 and cache_helper.animal_cache_count() == 1,
		"Stopping one of two same-template dogs keeps the shared split for the other")
	dog_pose_a.walking = true
	dog_pose_a.walk_distance = 0.35
	cache_helper.update(dog_pose_a, dog_model_a, 0.5, true, null, cache_plain, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(cache_helper.is_holder(990001) and _animal_pivots_of(dog_model_a).size() == 5
		and cache_helper.animal_rigid_builds == 1 and cache_helper.animal_cache_count() == 1,
		"Re-acquiring a rigid slot after stopping reuses the shared split without a rebuild")
	dog_pose_a.walking = false
	dog_pose_b.walking = false
	for i in 6:
		cache_helper.update(dog_pose_a, dog_model_a, 0.1, true, null, cache_plain, false, PersonWalk.TECHNIQUE_RIGID)
		cache_helper.update(dog_pose_b, dog_model_b, 0.1, true, null, cache_plain, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(not cache_helper.has_state(990001) and not cache_helper.has_state(990002)
		and cache_helper.animal_cache_count() == 1,
		"The shared animal split stays cached when its last holder detaches (no re-split on the next walk)")
	dog_pose_a.walking = true
	dog_pose_a.walk_distance = 0.35
	cache_helper.update(dog_pose_a, dog_model_a, 0.5, true, null, cache_plain, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(cache_helper.is_holder(990001) and cache_helper.animal_rigid_builds == 1
		and cache_helper.animal_cache_count() == 1,
		"Re-acquiring after the last detach reuses the cached split without a rebuild (builds %d)" % cache_helper.animal_rigid_builds)
	dog_pose_a.walking = false
	for i in 6:
		cache_helper.update(dog_pose_a, dog_model_a, 0.1, true, null, cache_plain, false, PersonWalk.TECHNIQUE_RIGID)
	dog_model_a.get_parent().remove_child(dog_model_a)
	dog_model_a.free()
	dog_model_b.get_parent().remove_child(dog_model_b)
	dog_model_b.free()
	view.options.animal_walk_request = "off"
	var toggled_off: Dictionary = walk_lod.mesh("dog", Color.WHITE, 0)
	check.call(toggled_off.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] == null,
		"Switching the animal walk off rebuilds the plain template")
	await _animal_walk_live_checks(view, world, tree, check)
	await _animal_toggle_checks(view, world, tree, check)


static func _animal_pivots_of(model: Node3D) -> Array:
	var pivots: Array = []
	if model == null:
		return pivots
	for child in model.get_children():
		if child.has_meta("animal_part"):
			pivots.append(child)
	return pivots


## Live-view VI-C integration over real cargo walks (the simulation's
## own `walk_to` tweens feed `PayloadPose.walk_distance`): shader
## holder + advancing phase, LOD 2 static fallback, rigid pivots posed
## by the rig mapping, the still (no-LOD) path, and the joint cap of
## 32 shared with persons. Ends with both requests off, the legacy
## templates rebuilt for every species, and its items removed.
static func _animal_walk_live_checks(view, world, tree, check: Callable) -> void:
	view.options.person_walk_request = "off"
	var dog := Main.Cargo.new()
	dog.character_kind = "dog"
	world._cargo_layer.add_child(dog)
	dog.position = Vector2(1600, 330)
	world._cargo.append(dog)
	var rabbit := Main.Cargo.new()
	rabbit.character_kind = "rabbit"
	world._cargo_layer.add_child(rabbit)
	rabbit.position = Vector2(1760, 330)
	world._cargo.append(rabbit)
	view.sync()
	view.sync()
	var dog_id: int = dog.get_instance_id()
	var rabbit_id: int = rabbit.get_instance_id()
	var before_node: Node3D = view.payloads.get(dog_id)
	view.options.animal_walk_request = "shader"
	view.sync()
	view.sync()
	var after_node: Node3D = view.payloads.get(dog_id)
	check.call(after_node != null and after_node != before_node,
		"Toggling the animal walk switch on recreates the animal model")
	var helper = view._walk_helper()
	var model: Node3D = view.payloads[dog_id]
	view.camera.global_position = model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	dog.walk_to(dog.position + Vector2(600, 0), 600.0 / 70.0)
	var shader_ok := false
	var dto_ok := false
	var phase_a := -1.0
	var phase_b := -1.0
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline and phase_b < 0.0:
		await tree.process_frame
		view.sync()
		var pose = view.get("_live_payload_poses").get(dog_id)
		if pose != null and pose.walking and pose.walk_distance > 0.01:
			dto_ok = true
		var part: MeshInstance3D = _payload_part(view, dog_id)
		if part != null and part.material_override == view.animal_walk_material("dog"):
			shader_ok = true
			var ph = part.get_instance_shader_parameter("animal_phase")
			if ph != null:
				if phase_a < 0.0:
					phase_a = float(ph)
				elif absf(float(ph) - phase_a) > 0.05:
					phase_b = float(ph)
	check.call(shader_ok and helper.is_holder(dog_id),
		"A walking dog carries the animal walk material in the live view")
	check.call(dto_ok, "The live dog pose carries the real walked distance from the simulation DTO")
	check.call(phase_b > phase_a,
		"The animal shader phase advances with the travelled distance (%.2f -> %.2f)" % [phase_a, phase_b])
	# Bob compensation at full strength (the dog is still walking): the
	# DTO bob is really there, yet the rendered dog stays planted
	# instead of flying with every paw off the ground at bob peaks.
	var dog_bob_max := 0.0
	var dog_resid_max := 0.0
	var dog_full_samples := 0
	deadline = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline and (dog_bob_max <= 0.03 or dog_full_samples < 3):
		await tree.process_frame
		view.sync()
		var bpose = view.get("_live_payload_poses").get(dog_id)
		if bpose != null and bpose.walking and helper.is_holder(dog_id) and helper.strength_of(dog_id) > 0.9:
			dog_bob_max = maxf(dog_bob_max, bpose.walk_bob)
			var bmodel: Node3D = view.payloads.get(dog_id)
			if bmodel != null:
				dog_resid_max = maxf(dog_resid_max, bmodel.global_position.y - bpose.height)
				dog_full_samples += 1
	check.call(dog_full_samples >= 3 and dog_bob_max > 0.03 and dog_resid_max <= 0.006,
		"The walking dog's DTO bob (peak %.3f m) is compensated in 3D at full strength (residual %.4f m)" % [dog_bob_max, dog_resid_max])
	# LOD 2 mid-walk: plain material restored, slot released.
	model = view.payloads[dog_id]
	view.camera.global_position = model.global_position + Vector3(0.0, 1.0, 40.0)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	view.sync()
	var lod2_part: MeshInstance3D = _payload_part(view, dog_id)
	check.call(int(model.get_meta("lod_level", 0)) == 2
		and lod2_part != null and lod2_part.material_override == view.vertex_material()
		and not helper.is_holder(dog_id),
		"At LOD 2 mid-walk the dog returns to the plain static model")
	# Back close: the holder is re-assigned.
	view.camera.global_position = model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	deadline = Time.get_ticks_msec() + 5000
	var reholder_ok := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		if helper.is_holder(dog_id):
			reholder_ok = true
			break
	check.call(reholder_ok, "Back below LOD 2 the dog holds an animal walk slot again")
	# Stop: strength decays to the exact plain static model.
	dog.place(world._cargo_layer, dog.position, false)
	deadline = Time.get_ticks_msec() + 6000
	var settled_ok := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var spart: MeshInstance3D = _payload_part(view, dog_id)
		if spart != null and spart.material_override == view.vertex_material() \
				and not helper.has_state(dog_id) and _animal_pivots_of(view.payloads.get(dog_id)).is_empty():
			settled_ok = true
			break
	check.call(settled_ok, "After stopping, the dog settles back to the plain single mesh")
	# Rabbit pilot in the live view (shader): holder while walking.
	var rmodel: Node3D = view.payloads[rabbit_id]
	view.camera.global_position = rmodel.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(rmodel.global_position + Vector3(0.0, 0.3, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	rabbit.walk_to(rabbit.position + Vector2(400, 0), 400.0 / 70.0)
	deadline = Time.get_ticks_msec() + 6000
	var rabbit_ok := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var rpart: MeshInstance3D = _payload_part(view, rabbit_id)
		if rpart != null and rpart.material_override == view.animal_walk_material("rabbit") \
				and helper.is_holder(rabbit_id):
			rabbit_ok = true
			break
	check.call(rabbit_ok, "A walking rabbit carries the animal walk material in the live view")
	# The rabbit keeps its original bounce: at full strength its DTO
	# bob is present and visible in 3D, uncompensated.
	var rabbit_bob_max := 0.0
	var rabbit_resid_max := 0.0
	var rabbit_samples := 0
	deadline = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline and rabbit_resid_max <= 0.025:
		await tree.process_frame
		view.sync()
		var rpose = view.get("_live_payload_poses").get(rabbit_id)
		if rpose != null and rpose.walking and helper.is_holder(rabbit_id) and helper.strength_of(rabbit_id) > 0.9:
			rabbit_bob_max = maxf(rabbit_bob_max, rpose.walk_bob)
			var rmodel_now: Node3D = view.payloads.get(rabbit_id)
			if rmodel_now != null:
				rabbit_resid_max = maxf(rabbit_resid_max, rmodel_now.global_position.y - rpose.height)
				rabbit_samples += 1
	check.call(rabbit_samples > 0 and rabbit_bob_max > 0.02 and rabbit_resid_max > 0.02,
		"The rabbit keeps its original bob in 3D at full strength (bob %.3f m, lift %.3f m)" % [rabbit_bob_max, rabbit_resid_max])
	rabbit.place(world._cargo_layer, rabbit.position, false)
	deadline = Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline and helper.has_state(rabbit_id):
		await tree.process_frame
		view.sync()
	# Rigid live: five pivots (four legs + tail), posed by the rig.
	view.options.animal_walk_request = "rigid"
	view.sync()
	view.sync()
	model = view.payloads[dog_id]
	view.camera.global_position = model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	dog.walk_to(dog.position + Vector2(600, 0), 600.0 / 70.0)
	deadline = Time.get_ticks_msec() + 8000
	var rigid_ok := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		model = view.payloads.get(dog_id)
		if model != null and _animal_pivots_of(model).size() == 5 and helper.is_holder(dog_id):
			rigid_ok = true
			break
	check.call(rigid_ok, "A walking dog in rigid mode gets leg and tail pivots (five parts)")
	var template_mesh: Mesh = view.model_lod.mesh("dog", Color.WHITE, int(model.get_meta("lod_level", 0))).mesh
	var body_part: MeshInstance3D = _payload_part(view, dog_id)
	check.call(body_part != null and body_part.mesh != template_mesh
		and body_part.material_override == view.vertex_material(),
		"In rigid mode the dog body is the split submesh on the plain material")
	# Pivot pose parity with the rig mapping at the live phase (wait for
	# the strength ramp so the comparison runs at a posed swing).
	deadline = Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < deadline and helper.strength_of(dog_id) <= 0.5:
		await tree.process_frame
		view.sync()
	var parity_ok := false
	var live_pose = view.get("_live_payload_poses").get(dog_id)
	var leg_pivot: Node3D = null
	for pivot in _animal_pivots_of(model):
		if int(pivot.get_meta("animal_part", 0)) == 1:
			leg_pivot = pivot
	if live_pose != null and leg_pivot != null and helper.strength_of(dog_id) > 0.3:
		var phase_now: float = AnimalRig.phase_steps_for("dog", live_pose.walk_distance)
		var strength_now: float = helper.strength_of(dog_id)
		var lift_now: float = AnimalRig.ground_lift("dog", phase_now, strength_now)
		var foot := Vector3(0.085, 0.0, 0.062)
		var pivot_pos: Vector3 = AnimalRig.pivot_for("dog", 1)
		var expected_p: Vector3 = AnimalRig.limb_transform("dog", 1, phase_now, strength_now) * foot + Vector3(0.0, lift_now, 0.0)
		var rigged_p: Vector3 = leg_pivot.transform * (foot - pivot_pos)
		parity_ok = rigged_p.distance_to(expected_p) < 0.0015
	check.call(parity_ok, "The rigid front-leg pivot matches the rig transform at the live phase")
	dog.place(world._cargo_layer, dog.position, false)
	deadline = Time.get_ticks_msec() + 6000
	var rigid_settled := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		model = view.payloads.get(dog_id)
		var rpart2: MeshInstance3D = _payload_part(view, dog_id)
		if model != null and _animal_pivots_of(model).is_empty() and rpart2 != null \
				and rpart2.mesh == view.model_lod.mesh("dog", Color.WHITE, int(model.get_meta("lod_level", 0))).mesh \
				and not helper.has_state(dog_id):
			rigid_settled = true
			break
	check.call(rigid_settled, "After stopping, the rigid dog is back to its single template mesh")
	# Still path (camera LOD off): LOD 0 template, no lod_level meta.
	view.options.animal_walk_request = "shader"
	view.model_lod_enabled = false
	view.sync()
	view.sync()
	dog.walk_to(dog.position + Vector2(400, 0), 400.0 / 70.0)
	deadline = Time.get_ticks_msec() + 6000
	var still_ok := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var stpart: MeshInstance3D = _payload_part(view, dog_id)
		if stpart != null and stpart.material_override == view.animal_walk_material("dog") \
				and helper.is_holder(dog_id):
			still_ok = true
			break
	check.call(still_ok, "On the still (no camera LOD) path a walking dog animates too")
	dog.place(world._cargo_layer, dog.position, false)
	view.model_lod_enabled = true
	view.sync()
	view.sync()
	# Joint cap: persons and dogs together never exceed the one limit.
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	view.sync()
	view.sync()
	var joint_items: Array = []
	var center := Vector2(2300, 330)
	for i in 20:
		var jp := Main.Cargo.new()
		jp.character_kind = "person"
		jp.person_color = shirt_color(i + 1)
		jp.look = i % 18
		world._cargo_layer.add_child(jp)
		world._cargo.append(jp)
		var jat: Vector2 = center + Vector2(-30 + i * 3, (i % 2) * 12)
		jp.place(world._cargo_layer, jat, false)
		jp.walk_to(jat + Vector2(500, 0), 500.0 / 70.0)
		joint_items.append(jp)
	for i in 20:
		var jd := Main.Cargo.new()
		jd.character_kind = "dog"
		world._cargo_layer.add_child(jd)
		world._cargo.append(jd)
		var jdat: Vector2 = center + Vector2(-30 + i * 3, 40 + (i % 2) * 12)
		jd.place(world._cargo_layer, jdat, false)
		jd.walk_to(jdat + Vector2(500, 0), 500.0 / 70.0)
		joint_items.append(jd)
	var center3d := Vector3(center.x * 0.02, 0.0, center.y * 0.02)
	view.camera.global_position = center3d + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(center3d + Vector3(0.0, 0.2, 0.0), Vector3.UP)
	# Fresh models start at LOD 2: sync them in first, then the camera
	# LOD pass assigns the near levels before slots are counted.
	for i in 4:
		await tree.process_frame
		view.sync()
	view.model_lod.update(720.0, true)
	view.sync()
	for i in 4:
		await tree.process_frame
		view.sync()
	var joint_shader_count := 0
	for item in joint_items:
		var jnode: Node3D = view.payloads.get(item.get_instance_id())
		if jnode != null and jnode.get_child_count() > 0 \
				and (jnode.get_child(0) as MeshInstance3D).material_override is ShaderMaterial:
			joint_shader_count += 1
	check.call(helper.slot_count() == view._walk_animated_limit() and joint_shader_count == view._walk_animated_limit(),
		"Persons and dogs together share the one cap of %d animated figures (%d slots, %d shader instances)" % [view._walk_animated_limit(), helper.slot_count(), joint_shader_count])
	for item in joint_items:
		world._cargo.erase(item)
		item.queue_free()
	# Mixed techniques under the same ceiling: shader persons plus rigid
	# dogs still share the one cap, with holders of both techniques live
	# at once (the per-family technique choice must not double-book).
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "rigid"
	view.sync()
	view.sync()
	var mixed_items: Array = []
	for i in 18:
		var mp := Main.Cargo.new()
		mp.character_kind = "person"
		mp.person_color = shirt_color(i + 21)
		mp.look = i % 18
		world._cargo_layer.add_child(mp)
		world._cargo.append(mp)
		var mpat: Vector2 = center + Vector2(-30 + i * 3, (i % 2) * 12)
		mp.place(world._cargo_layer, mpat, false)
		mp.walk_to(mpat + Vector2(500, 0), 500.0 / 70.0)
		mixed_items.append(mp)
	for i in 18:
		var md := Main.Cargo.new()
		md.character_kind = "dog"
		world._cargo_layer.add_child(md)
		world._cargo.append(md)
		var mdat: Vector2 = center + Vector2(-30 + i * 3, 40 + (i % 2) * 12)
		md.place(world._cargo_layer, mdat, false)
		md.walk_to(mdat + Vector2(500, 0), 500.0 / 70.0)
		mixed_items.append(md)
	for i in 4:
		await tree.process_frame
		view.sync()
	view.model_lod.update(720.0, true)
	view.sync()
	for i in 4:
		await tree.process_frame
		view.sync()
	var mixed_rigid := 0
	var mixed_shader := 0
	for item in mixed_items:
		var mnode: Node3D = view.payloads.get(item.get_instance_id())
		if mnode == null or not helper.is_holder(item.get_instance_id()):
			continue
		if _animal_pivots_of(mnode).size() > 0:
			mixed_rigid += 1
		elif mnode.get_child_count() > 0 and (mnode.get_child(0) as MeshInstance3D).material_override is ShaderMaterial:
			mixed_shader += 1
	check.call(helper.slot_count() == view._walk_animated_limit() and mixed_rigid > 0 and mixed_shader > 0,
		"Shader persons and rigid dogs share the one cap (%d slots, %d rigid, %d shader holders)" % [helper.slot_count(), mixed_rigid, mixed_shader])
	for item in mixed_items:
		world._cargo.erase(item)
		item.queue_free()
	# Restore: both switches off, legacy templates rebuilt everywhere.
	view.options.person_walk_request = "off"
	view.options.animal_walk_request = "off"
	view.sync()
	view.sync()
	for kind in AnimalRig.KINDS:
		for lod in 3:
			view.model_lod.mesh(kind, Color.WHITE, lod)
	var off_dog: Dictionary = view.model_lod.mesh("dog", Color.WHITE, 0)
	var off_dog_part: MeshInstance3D = _payload_part(view, dog_id)
	check.call(off_dog.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] == null
		and off_dog_part != null and off_dog_part.material_override == view.vertex_material()
		and _animal_pivots_of(view.payloads.get(dog_id)).is_empty(),
		"With both switches off the dog is the plain legacy mesh again")
	for item in [dog, rabbit]:
		world._cargo.erase(item)
		item.queue_free()
	view.sync()


## Toggle isolation (VI-C follow-up): flipping one family's walk
## request recreates only that family — the other family's model node,
## slot and ramped strength survive untouched, in both directions, and
## the recreated family re-enters at its captured LOD level instead of
## LOD 2. Ends with both requests off and its items removed.
static func _animal_toggle_checks(view, world, tree, check: Callable) -> void:
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	var person_item := Main.Cargo.new()
	person_item.character_kind = "person"
	person_item.person_color = Color("cf825b")
	person_item.look = 0
	world._cargo_layer.add_child(person_item)
	world._cargo.append(person_item)
	person_item.place(world._cargo_layer, Vector2(1900, 330), false)
	var dog_item := Main.Cargo.new()
	dog_item.character_kind = "dog"
	world._cargo_layer.add_child(dog_item)
	world._cargo.append(dog_item)
	dog_item.place(world._cargo_layer, Vector2(1960, 330), false)
	view.sync()
	view.sync()
	var helper = view._walk_helper()
	var person_id: int = person_item.get_instance_id()
	var dog_id: int = dog_item.get_instance_id()
	var mid3d := Vector3(1930 * 0.02, 0.0, 330 * 0.02)
	view.camera.global_position = mid3d + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(mid3d + Vector3(0.0, 0.2, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	person_item.walk_to(person_item.position + Vector2(600, 0), 600.0 / 70.0)
	dog_item.walk_to(dog_item.position + Vector2(600, 0), 600.0 / 70.0)
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline \
			and not (helper.is_holder(person_id) and helper.is_holder(dog_id) \
			and helper.strength_of(person_id) > 0.9 and helper.strength_of(dog_id) > 0.9):
		await tree.process_frame
		view.sync()
	var person_node: Node3D = view.payloads.get(person_id)
	var dog_node: Node3D = view.payloads.get(dog_id)
	check.call(person_node != null and dog_node != null
		and helper.is_holder(person_id) and helper.is_holder(dog_id)
		and helper.strength_of(person_id) > 0.9 and helper.strength_of(dog_id) > 0.9,
		"Toggle fixture: walking person and dog both hold slots at full strength")
	if person_node == null or dog_node == null:
		person_item.queue_free()
		dog_item.queue_free()
		return
	var dog_level_before: int = int(dog_node.get_meta("lod_level", -1))
	# Animal switch only (shader -> rigid): the person model, slot and
	# strength must survive; the dog is recreated at its captured LOD.
	view.options.animal_walk_request = "rigid"
	view.sync()
	check.call(view.payloads.get(person_id) == person_node
		and helper.is_holder(person_id) and helper.strength_of(person_id) > 0.9,
		"Switching only the animal walk keeps the person model, slot and strength")
	var dog_new_node: Node3D = view.payloads.get(dog_id)
	check.call(dog_new_node != null and dog_new_node != dog_node
		and int(dog_new_node.get_meta("lod_level", -1)) == dog_level_before,
		"Switching the animal walk recreates the dog at its captured LOD level (%d)" % dog_level_before)
	deadline = Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline \
			and not (helper.is_holder(dog_id) and _animal_pivots_of(view.payloads.get(dog_id)).size() == 5):
		await tree.process_frame
		view.sync()
	check.call(view.payloads.get(person_id) == person_node and helper.is_holder(person_id)
		and helper.is_holder(dog_id) and _animal_pivots_of(view.payloads.get(dog_id)).size() == 5,
		"After the animal switch the rigid dog walks while the person holder is untouched")
	# Let the re-acquired dog finish its strength ramp before the
	# person switch, so the preserved-strength assertion below reads
	# a settled value rather than the ramp.
	deadline = Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < deadline and helper.strength_of(dog_id) <= 0.9:
		await tree.process_frame
		view.sync()
	check.call(helper.strength_of(dog_id) > 0.9,
		"Toggle fixture: the rigid dog reaches full strength before the person switch")
	# Person switch only (shader -> off): the dog model, slot and
	# strength must survive; the person releases.
	dog_node = view.payloads.get(dog_id)
	view.options.person_walk_request = "off"
	view.sync()
	check.call(view.payloads.get(dog_id) == dog_node
		and helper.is_holder(dog_id) and helper.strength_of(dog_id) > 0.9
		and not helper.is_holder(person_id),
		"Switching only the person walk keeps the dog model, slot and strength")
	var dog_ground_position := dog_item.position
	check.call(is_instance_valid(world._station), "The toggle fixture includes a station platform")
	if is_instance_valid(world._station):
		dog_item.place(world._station, Vector2(0, -70), false)
		view.sync()
		var supported: Node3D = view.payloads.get(dog_id)
		check.call(supported != null and absf(supported.position.y - 0.14) < 0.001
			and not helper.is_holder(dog_id) and _animal_pivots_of(supported).is_empty(),
			"Placing a walking dog on the station platform releases its rigid parts in the same sync")
	dog_item.place(world._cargo_layer, dog_ground_position, false)
	deadline = Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < deadline and helper.has_state(dog_id):
		await tree.process_frame
		view.sync()
	view.options.animal_walk_request = "off"
	view.sync()
	view.sync()
	for item in [person_item, dog_item]:
		world._cargo.erase(item)
		item.queue_free()
	view.sync()
	# Leave the shared animal templates built for every species and
	# level, exactly as the live-walk restore above leaves them (the
	# reset section below counts them before dropping the cache).
	for kind in AnimalRig.KINDS:
		for lod in 3:
			view.model_lod.mesh(kind, Color.WHITE, lod)


static func _animal_seating_checks(tree: SceneTree, check: Callable) -> void:
	var world = await Support.fresh_world(tree, null)
	world._roads.replace([PackedVector2Array([Vector2(100, 600), Vector2(1100, 600)])])
	world._select_tool(Main.Toolbar.Action.CAR)
	world._place_car(Vector2(400, 613))
	world._select_tool(Main.Toolbar.Action.BUS)
	world._place_car(Vector2(620, 613))
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(100, 400))
	curve.add_point(Vector2(1100, 400))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._place_train(Vector2(800, 400))
	world._streams.replace([PackedVector2Array([Vector2(240, 200), Vector2(240, 355)])])
	world._streams.lakes.append(PackedVector2Array([
		Vector2(360, 730), Vector2(760, 730), Vector2(760, 1050), Vector2(360, 1050)]))
	world._streams.refresh()
	world._place_boat(Vector2(560, 880))
	world._walkways.replace([
		PackedVector2Array([Vector2(140, 300), Vector2(340, 300)]),
		PackedVector2Array([Vector2(440, 350), Vector2(440, 500)]),
	])
	world._select_tool(Main.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(580, 400))
	world._finish_station_placement()
	var pier := Main.Pier.new()
	pier.world = world
	pier.position = Vector2(360, 880)
	world.add_child(pier)
	world._features.append(pier)
	Support.settle_animations(tree)
	check.call(world._cars.size() == 2 and world._trains.size() == 1 and world._boats.size() == 1,
		"The seating fixture has a car, bus, train and sailboat")
	if world._cars.size() != 2 or world._trains.is_empty() or world._boats.is_empty():
		world.queue_free()
		return
	var boat = world._boats[0]
	var vehicles: Array = world._cars + [world._trains[0], boat]
	var view := View.new()
	view.model_lod_enabled = true
	world.add_child(view)
	await view.rebuild(world.world_state)
	for kind in View.ANIMAL_KINDS:
		var pairs := {}
		for vehicle in vehicles:
			var riders: Array = []
			for i in 2:
				var rider := Main.Cargo.new()
				rider.character_kind = kind
				world._cargo_layer.add_child(rider)
				world._cargo.append(rider)
				if vehicle == boat:
					rider.place(boat, Main.Boat.SEAT_LOCALS[i], false)
					boat.seat_item(rider, i)
				else:
					var seat = vehicle.cars[i + 1] if vehicle is Main.Train else vehicle.seats[i]
					if is_instance_valid(seat.load_item):
						world._cargo.erase(seat.load_item)
						seat.load_item.free()
					rider.place(seat, Vector2.ZERO, false)
					seat.load_item = rider
				riders.append(rider)
			pairs[vehicle] = riders
		view.sync()
		for vehicle in pairs:
			var vehicle_kind: String = "wagon" if vehicle is Main.Train else ("boat" if vehicle == boat else vehicle.kind)
			var basis_model: Node3D = view._boats[boat.get_instance_id()].get_meta("pivot") if vehicle == boat else view.models[(vehicle.cars[1] if vehicle is Main.Train else vehicle).get_instance_id()]
			var to_vehicle: Transform3D = basis_model.global_transform.affine_inverse()
			var riders: Array = pairs[vehicle]
			check.call(basis_model.basis.get_scale().is_equal_approx(Vector3.ONE),
				"The %s transform does not scale its passengers" % vehicle_kind)
			for lod in 3:
				var boxes: Array[AABB] = []
				for rider in riders:
					var model: Node3D = view.payloads[rider.get_instance_id()]
					view.model_lod.set_character_lod(model, lod)
					var part: MeshInstance3D = model.get_child(0)
					boxes.append((to_vehicle * part.global_transform) * part.get_aabb())
				check.call(not boxes[0].intersects(boxes[1]),
					"Two occupied %s seats clear each other's transformed %s AABBs at LOD %d" % [vehicle_kind, kind, lod])
				if vehicle_kind in ["car", "bus"]:
					var roof := 0.317 if vehicle_kind == "car" else 0.9
					check.call(boxes[0].end.y < roof and boxes[1].end.y < roof,
						"Both %s fit below the %s roof at LOD %d" % [kind, vehicle_kind, lod])
				if vehicle_kind == "boat":
					check.call(absf(boxes[0].position.y - 0.18) < 0.001 and absf(boxes[1].position.y - 0.18) < 0.001,
						"Both scaled %s stand on the boat bench at LOD %d" % [kind, lod])
		for vehicle in pairs:
			for i in 2:
				var rider = pairs[vehicle][i]
				if vehicle == boat:
					boat.unseat(rider)
				else:
					var seat = vehicle.cars[i + 1] if vehicle is Main.Train else vehicle.seats[i]
					if seat.load_item == rider: seat.load_item = null
				world._cargo.erase(rider)
				rider.queue_free()
		view.sync()
	_animal_support_checks(view, world, pier, check)
	world.queue_free()


static func _animal_support_checks(view, world, pier, check: Callable) -> void:
	var bridge := Vector2(240, 300)
	var bridge_height := WalkwayCrossings.footbridge_height(world._walkways.crossings.bridges, bridge)
	var boards := Vector2(440, 400)
	var board_height := WalkwayCrossings.rail_deck_height(world._walkways.crossings.rails, boards)
	check.call(bridge_height > 0.04 and board_height > 0.04 and is_instance_valid(world._station),
		"The support fixture builds a footbridge, rail boards and a station platform")
	if bridge_height < 0.0 or board_height < 0.0 or not is_instance_valid(world._station): return
	var figures: Array = []
	for row in [
		["ground", world._cargo_layer, Vector2(300, 240), 0.0],
		["footbridge", world._cargo_layer, bridge, bridge_height],
		["rail boards", world._cargo_layer, boards, board_height],
		["pier", pier, Vector2.ZERO, 0.198],
		["platform", world._station, Vector2(0, -70), 0.14],
	]:
		for kind in View.ANIMAL_KINDS.keys() + ["person", "snowman"]:
			var figure := Main.Cargo.new()
			figure.character_kind = kind
			row[1].add_child(figure)
			figure.place(row[1], row[2], false)
			world._cargo.append(figure)
			var height: float = row[3]
			if row[0] == "ground" and kind not in View.ANIMAL_KINDS: height = 0.04
			figures.append([figure, height, row[0]])
	view.sync()
	for row in figures:
		var id: int = row[0].get_instance_id()
		var pose = view.pose_for(id)
		var expected: float = row[1]
		var feet: float = view.payloads[id].position.y
		var frame: Transform3D = view.figure_frame(pose)
		check.call(is_equal_approx(feet, expected) and is_equal_approx(frame.origin.y, expected),
			"%s model and camera share the %.3f m %s support (feet %.3f, frame %.3f)" %
			[row[0].character_kind, expected, row[2], feet, frame.origin.y])


## VI integration (persons + animals together): the one shared limit,
## joint nearest selection with decay on decrease, per-family technique
## switches preserving the other family's instances/phase, one LOD
## preservation map for the 0<->nonzero crossing, the one shared rigid
## cache (limit 64, pinning, deferred release, family independence),
## the physical shader-instance ledger, PowerVR fallback for both
## families, boarding/seating, bridge and pier supports, the inactive
## view, cab hiding, and save/reset/undo/redo with animation live.
## Runs on its own fixture world and view; ends with both requests off.
static func _vi_poll(view, tree, cond: Callable, timeout_ms: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		view.sync()
		if cond.call():
			return true
		await tree.process_frame
	view.sync()
	return cond.call()


static func _vi_frame(view, at: Vector2) -> void:
	var center3d := Vector3(at.x * 0.02, 0.0, at.y * 0.02)
	view.camera.global_position = center3d + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(center3d + Vector3(0.0, 0.2, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)


static func _vi_person(world, color: Color, look: int, at: Vector2) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = color
	item.look = look
	world._cargo_layer.add_child(item)
	world._cargo.append(item)
	item.place(world._cargo_layer, at, false)
	return item


static func _vi_animal(world, kind: String, at: Vector2) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = kind
	world._cargo_layer.add_child(item)
	world._cargo.append(item)
	item.place(world._cargo_layer, at, false)
	return item


static func _vi_remove(view, world, items: Array) -> void:
	for item in items:
		world._cargo.erase(item)
		item.queue_free()
	view.sync()
	view.sync()


static func _vi_shader_holders(view, helper) -> int:
	var count := 0
	if helper == null:
		return 0
	for hid in helper.holder_ids():
		var hmodel: Node3D = view.payloads.get(hid)
		if hmodel != null and hmodel.get_child_count() > 0 \
				and (hmodel.get_child(0) as MeshInstance3D).material_override is ShaderMaterial:
			count += 1
	return count


static func _vi_integration_checks(tree: SceneTree, check: Callable) -> void:
	var world = await Support.fresh_world(tree, null)
	world._roads.replace([PackedVector2Array([Vector2(100, 600), Vector2(1100, 600)])])
	world._select_tool(Main.Toolbar.Action.CAR)
	world._place_car(Vector2(400, 613))
	world._select_tool(Main.Toolbar.Action.BUS)
	world._place_car(Vector2(620, 613))
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(100, 400))
	curve.add_point(Vector2(1100, 400))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._place_train(Vector2(800, 400))
	world._streams.replace([PackedVector2Array([Vector2(240, 200), Vector2(240, 355)])])
	world._streams.lakes.append(PackedVector2Array([
		Vector2(360, 730), Vector2(760, 730), Vector2(760, 1050), Vector2(360, 1050)]))
	world._streams.refresh()
	world._place_boat(Vector2(560, 880))
	world._walkways.replace([
		PackedVector2Array([Vector2(140, 300), Vector2(340, 300)]),
		PackedVector2Array([Vector2(440, 350), Vector2(440, 500)]),
	])
	world._select_tool(Main.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(580, 400))
	world._finish_station_placement()
	var pier := Main.Pier.new()
	pier.world = world
	pier.position = Vector2(360, 880)
	world.add_child(pier)
	world._features.append(pier)
	world._select_tool(Main.Toolbar.Action.PLAYGROUND)
	world._begin_feature(Vector2(1250, 180))
	world._finish_feature()
	world._clear_press()
	Support.settle_animations(tree)
	check.call(world._cars.size() >= 1 and is_instance_valid(world._station)
		and world._features.any(func(feature): return feature.kind == "playground"),
		"VI integration fixture has a car, a station, a pier and a playground")
	if world._cars.is_empty():
		world.queue_free()
		return
	var view := View.new()
	view.model_lod_enabled = true
	world.add_child(view)
	await view.rebuild(world.world_state)
	# --- Unit: one shared rigid cache, pinning, deferred release. ---
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	view.options.person_walk_max_animated = 32
	var unit_lod := ModelLOD.new()
	unit_lod.configure(view)
	var p_entry: Dictionary = unit_lod.mesh("person", Color("cf825b"), 0, 0)
	var a_entry: Dictionary = unit_lod.mesh("dog", Color.WHITE, 0)
	var unit := PersonWalk.new()
	var unit_plain := StandardMaterial3D.new()
	unit.rigid_parts_for(p_entry.mesh)
	var bytes_person: int = unit.rigid_cache_bytes()
	unit.animal_parts_for(a_entry.mesh, "dog")
	var bytes_both: int = unit.rigid_cache_bytes()
	var unit_b := PersonWalk.new()
	unit_b.animal_parts_for(a_entry.mesh, "dog")
	check.call(unit.rigid_cache_count() == 2 and unit.animal_cache_count() == 1 \
		and bytes_both > bytes_person and bytes_both == bytes_person + unit_b.rigid_cache_bytes(),
		"The one cache holds person and animal entries together and rigid_cache_bytes counts both shapes exactly once (%d = %d + %d)" % [bytes_both, bytes_person, unit_b.rigid_cache_bytes()])
	var up_model := _walk_model(0)
	(up_model.get_child(0) as MeshInstance3D).mesh = p_entry.mesh
	var ud_model := _walk_model(0)
	(ud_model.get_child(0) as MeshInstance3D).mesh = a_entry.mesh
	unit.update(_walk_pose(880001, true, 0.0), up_model, 0.5, true, null, unit_plain, false, PersonWalk.TECHNIQUE_RIGID)
	var ud_pose := _walk_pose(880002, true, 0.0)
	ud_pose.kind = "dog"
	unit.update(ud_pose, ud_model, 0.5, true, null, unit_plain, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(unit.is_holder(880001) and unit.is_holder(880002)
		and not unit.release_rigid_source(p_entry.mesh) and not unit.release_rigid_source(a_entry.mesh)
		and unit.rigid_cached_sources().has(p_entry.mesh) and unit.rigid_cached_sources().has(a_entry.mesh),
		"Live person and animal holders pin their cache entries against explicit release")
	var ud_stop := _walk_pose(880002, false, 0.0)
	ud_stop.kind = "dog"
	for i in 12:
		unit.update(_walk_pose(880001, false, 0.0), up_model, 0.05, true, null, unit_plain, false, PersonWalk.TECHNIQUE_RIGID)
		unit.update(ud_stop, ud_model, 0.05, true, null, unit_plain, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(not unit.rigid_cached_sources().has(p_entry.mesh) and not unit.rigid_cached_sources().has(a_entry.mesh),
		"Deferred releases complete on the last detach of each family (person and animal)")
	unit.rigid_parts_for(p_entry.mesh)
	unit.animal_parts_for(a_entry.mesh, "dog")
	unit.clear_person_rigid_cache()
	check.call(not unit.rigid_cached_sources().has(p_entry.mesh) and unit.rigid_cached_sources().has(a_entry.mesh)
		and unit.animal_cache_count() == 1 and unit.rigid_cache_count() == 1,
		"Clearing the person cache drops only person entries; the animal entry survives")
	up_model.free()
	ud_model.free()
	# --- Unit: FIFO bound across families, no stale hit after eviction. ---
	var flood := PersonWalk.new()
	var flood_sources: Array = []
	for i in 40:
		var fsrc: Mesh = _rigid_test_mesh(true)
		flood_sources.append(fsrc)
		flood.rigid_parts_for(fsrc)
	for kind in AnimalRig.KINDS:
		flood.animal_parts_for(unit_lod.mesh(kind, Color.WHITE, 0).mesh, kind)
	for i in 40:
		var fsrc2: Mesh = _rigid_test_mesh(true)
		flood_sources.append(fsrc2)
		flood.rigid_parts_for(fsrc2)
	var evicted_src: Mesh = flood_sources[0]
	var flood_builds0: int = flood.rigid_mesh_builds
	var rebuilt: Dictionary = flood.rigid_parts_for(evicted_src)
	check.call(flood.rigid_cache_count() <= PersonWalk.RIGID_CACHE_LIMIT \
		and not rebuilt.is_empty() and flood.rigid_mesh_builds == flood_builds0 + 1,
		"The shared cache stays within %d across both families and an evicted source rebuilds exactly once (no stale ready state)" % PersonWalk.RIGID_CACHE_LIMIT)
	flood.clear()
	check.call(flood.rigid_cache_count() == 0 and flood.rigid_cache_bytes() == 0,
		"Clearing the shared cache drops every entry and its byte account")
	# --- Unit: physical shader-instance ledger across both families. ---
	var led := PersonWalk.new()
	var led_mat := ShaderMaterial.new()
	var led_ok := true
	var led_seen := 0
	for i in 24:
		var lmodel := _walk_model(0)
		var lpart: MeshInstance3D = lmodel.get_child(0)
		lpart.mesh = p_entry.mesh if i % 2 == 0 else a_entry.mesh
		var lpose := _walk_pose(881000 + i, true, 0.0)
		if i % 2 == 1:
			lpose.kind = "dog"
		led.update(lpose, lmodel, 0.5, true, led_mat, unit_plain, false, PersonWalk.TECHNIQUE_SHADER)
		led_seen += 1
		if not led.is_holder(lpose.id) or led.physical_shader_instances() != 1:
			led_ok = false
		var lpose_stop := _walk_pose(881000 + i, false, 0.0)
		lpose_stop.kind = lpose.kind
		for j in 12:
			led.update(lpose_stop, lmodel, 0.05, true, led_mat, unit_plain, false, PersonWalk.TECHNIQUE_SHADER)
		if led.has_state(lpose.id) or led.physical_shader_instances() != 0:
			led_ok = false
		lmodel.free()
	check.call(led_ok and led_seen == 24,
		"Ledger: every shader holder (person or animal) accounts exactly one living physical instance while held, and settling frees it (%d churn cycles)" % led_seen)
	# Production never calls physical_shader_instances(): models freed
	# outright (no settle swap, no destroy path) must not grow the
	# ledger without bound — registration amortizes the sweep.
	var led_abrupt_seen := 0
	for i in 150:
		var amodel := _walk_model(0)
		var apart: MeshInstance3D = amodel.get_child(0)
		apart.mesh = p_entry.mesh if i % 2 == 0 else a_entry.mesh
		var apose := _walk_pose(882000 + i, true, 0.0)
		if i % 2 == 1:
			apose.kind = "dog"
		led.update(apose, amodel, 0.5, true, led_mat, unit_plain, false, PersonWalk.TECHNIQUE_SHADER)
		led_abrupt_seen += 1
		amodel.free()
	check.call(led_abrupt_seen == 150 \
		and (led.get("_physical_shader_ids") as Dictionary).size() <= 2 * PersonWalk.MAX_ANIMATED_LIMIT,
		"Ledger stays bounded (%d entries after %d abrupt model frees, no production pruning call)" % [(led.get("_physical_shader_ids") as Dictionary).size(), led_abrupt_seen])
	check.call(led.physical_shader_instances() == 0,
		"After the abrupt frees no physical shader instance is alive")
	# --- Unit: limit 0 disables both families (technique and UV2). ---
	view.options.person_walk_max_animated = 0
	check.call(view._walk_technique() == PersonWalk.TECHNIQUE_NONE \
		and view._animal_walk_technique() == PersonWalk.TECHNIQUE_NONE,
		"At limit 0 both _walk_technique and _animal_walk_technique return NONE")
	var zero_lod := ModelLOD.new()
	zero_lod.configure(view)
	var zp: Dictionary = zero_lod.mesh("person", Color("cf825b"), 0, 0)
	var za: Dictionary = zero_lod.mesh("dog", Color.WHITE, 0)
	check.call(zp.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] == null \
		and za.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] == null,
		"At limit 0 neither family bakes its UV2 walk attribute")
	view.options.person_walk_max_animated = 32
	var zp2: Dictionary = zero_lod.mesh("person", Color("cf825b"), 0, 0)
	var za2: Dictionary = zero_lod.mesh("dog", Color.WHITE, 0)
	check.call(zp2.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] != null \
		and za2.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] != null,
		"Raising the limit from 0 rebuilds both templates with UV2")
	# --- Live: mixed crowd under the one limit, decrease with decay. ---
	var crowd_center := Vector2(1700, 500)
	var crowd: Array = []
	var crowd_persons: Array = []
	var crowd_dogs: Array = []
	for i in 10:
		var ring := 0.0 if i < 4 else 55.0
		var at := crowd_center + Vector2(-100.0 + float(i) * 20.0 + ring, -35.0 + ring * 0.4)
		var cp := _vi_person(world, shirt_color(i + 3), i % 18, at)
		cp.walk_to(at + Vector2(600, 0), 600.0 / 70.0)
		crowd.append(cp)
		crowd_persons.append(cp)
	for i in 10:
		var ring2 := 0.0 if i < 4 else 55.0
		var at2 := crowd_center + Vector2(-100.0 + float(i) * 20.0 + ring2, 45.0 + ring2 * 0.4)
		var cd := _vi_animal(world, "dog", at2)
		cd.walk_to(at2 + Vector2(600, 0), 600.0 / 70.0)
		crowd.append(cd)
		crowd_dogs.append(cd)
	view.sync()
	view.sync()
	_vi_frame(view, crowd_center)
	var helper = view._walk_helper()
	var saw_all := false
	var crowd_deadline := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < crowd_deadline:
		view.sync()
		var full := true
		for c in crowd:
			if not helper.is_holder(c.get_instance_id()):
				full = false
		if full:
			saw_all = true
			break
		await tree.process_frame
	var persons_holders := 0
	var dogs_holders := 0
	for cp2 in crowd_persons:
		if helper.is_holder(cp2.get_instance_id()):
			persons_holders += 1
	for cd2 in crowd_dogs:
		if helper.is_holder(cd2.get_instance_id()):
			dogs_holders += 1
	check.call(saw_all and persons_holders == 10 and dogs_holders == 10 \
		and helper.slot_count() == 20 and helper.physical_shader_instances() == 20 \
		and _vi_shader_holders(view, helper) == 20,
		"Mixed crowd of 10 persons and 10 dogs all hold shader slots under the one limit, physical instances included (%d persons, %d dogs, %d slots, %d physical)" % [persons_holders, dogs_holders, helper.slot_count(), helper.physical_shader_instances()])
	var holders_before: Dictionary = {}
	for hid0 in helper.holder_ids():
		holders_before[hid0] = true
	view.options.person_walk_max_animated = 8
	var max_slots_seen := 0
	var settled8 := false
	var stable8 := 0
	var decrease_deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < decrease_deadline:
		await tree.process_frame
		view.sync()
		max_slots_seen = maxi(max_slots_seen, helper.slot_count())
		if helper.slot_count() == 8 and helper.physical_shader_instances() == 8:
			stable8 += 1
			if stable8 >= 3:
				settled8 = true
				break
		else:
			stable8 = 0
	var subset_ok := true
	var kept8 := 0
	for hid1 in helper.holder_ids():
		kept8 += 1
		if not holders_before.has(hid1):
			subset_ok = false
	check.call(settled8 and max_slots_seen <= 20 and kept8 == 8 and subset_ok,
		"Live decrease 32->8 on the mixed crowd: decaying holders keep their slots until release, nobody new is assigned above the limit, and the settled eight are a subset of the previous holders (max slots seen %d)" % max_slots_seen)
	view.options.person_walk_max_animated = 16
	var raised16 := await _vi_poll(view, tree, func() -> bool: return helper.slot_count() == 16, 9000)
	check.call(raised16 and helper.physical_shader_instances() == 16,
		"Live raise 8->16 on the mixed crowd settles at sixteen holders and sixteen physical instances (%d slots)" % helper.slot_count())
	_vi_remove(view, world, crowd)
	for i in 3:
		await tree.process_frame
		view.sync()
	check.call(helper.slot_count() == 0 and helper.physical_shader_instances() == 0,
		"Removing the whole mixed crowd frees every slot and every physical shader instance")
	view.options.person_walk_max_animated = 32
	# --- Live: decaying shader holder keeps params + LOD restore (P3 regression). ---
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "off"
	view.options.person_walk_max_animated = 32
	view.sync()
	view.sync()
	var dec_persons: Array = []
	for i in 12:
		var dec_at := Vector2(1900, 900) + Vector2(-85.0 + float(i) * 15.0, -25.0 + float(i % 3) * 22.0)
		var dec_p := _vi_person(world, shirt_color(23 + i), 10 + i, dec_at)
		dec_persons.append(dec_p)
	view.sync()
	view.sync()
	_vi_frame(view, Vector2(1900, 900))
	for i in 12:
		var dec_item: Main.Cargo = dec_persons[i]
		dec_item.walk_to(dec_item.position + Vector2(900, 0), 900.0 / 35.0)
	var dec_ready := false
	var dec_deadline := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < dec_deadline:
		view.sync()
		dec_ready = true
		for dec_i in dec_persons:
			if not helper.is_holder(dec_i.get_instance_id()) or helper.strength_of(dec_i.get_instance_id()) <= 0.9:
				dec_ready = false
		if dec_ready:
			break
		await tree.process_frame
	check.call(dec_ready, "Decay fixture: twelve shader holders at full strength before the limit cut")
	view.options.person_walk_max_animated = 8
	view.sync()
	var dec_id := -1
	for dec_j in dec_persons:
		if helper.is_decaying(dec_j.get_instance_id()):
			dec_id = dec_j.get_instance_id()
			break
	var dec_node: Node3D = view.payloads.get(dec_id) if dec_id >= 0 else null
	var dec_part: MeshInstance3D = dec_node.get_child(0) if dec_node != null and dec_node.get_child_count() > 0 else null
	var dec_swing0_v = dec_part.get_instance_shader_parameter("walk_swing") if dec_part != null else null
	var dec_prev_swing := float(dec_swing0_v) if dec_swing0_v != null else 0.0
	var dec_lod_now := int(dec_node.get_meta("lod_level", 0)) if dec_node != null else 2
	if dec_node != null and dec_lod_now < 2:
		view.model_lod.set_character_lod(dec_node, 1 - dec_lod_now)
	view.sync()
	var dec_node2: Node3D = view.payloads.get(dec_id) if dec_id >= 0 else null
	var dec_part2: MeshInstance3D = dec_node2.get_child(0) if dec_node2 != null and dec_node2.get_child_count() > 0 else null
	var dec_restored: bool = dec_part2 != null and dec_part2 == dec_part \
		and dec_part2.material_override is ShaderMaterial
	var dec_swing_changed := false
	var dec_samples := 0
	for i in 14:
		await tree.process_frame
		view.sync()
		if dec_id < 0 or not helper.is_holder(dec_id):
			break
		var sample_node: Node3D = view.payloads.get(dec_id)
		if sample_node == null or sample_node.get_child_count() == 0:
			break
		var sample_v = (sample_node.get_child(0) as MeshInstance3D).get_instance_shader_parameter("walk_swing")
		dec_samples += 1
		if sample_v != null and not is_equal_approx(float(sample_v), dec_prev_swing):
			dec_swing_changed = true
		if sample_v != null:
			dec_prev_swing = float(sample_v)
	check.call(dec_id >= 0 and dec_ready and dec_restored and dec_swing_changed and dec_samples >= 3,
		"Decaying holder after the limit cut: LOD swap restores the walk material on the same instance and its swing parameter keeps changing during the fade (samples %d)" % dec_samples)
	view.options.person_walk_max_animated = 32
	_vi_remove(view, world, dec_persons)
	for i in 2:
		await tree.process_frame
		view.sync()
	# --- Live (P3): non-candidate walkers create no walk materials. ---
	# LOD 2 walkers only ever take the release/decay updates, which
	# never dereference the walk material — the refresh must not even
	# resolve (and thereby create) the factory caches for them.
	(view.get("_person_walk_materials") as Dictionary).clear()
	(view.get("_animal_walk_materials") as Dictionary).clear()
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	view.sync()
	view.sync()
	var nc_person := _vi_person(world, shirt_color(21), 9, Vector2(1900, 700))
	var nc_dog := _vi_animal(world, "turtle", Vector2(1960, 730))
	var nc_cat := _vi_animal(world, "cat", Vector2(1990, 700))
	nc_person.walk_to(nc_person.position + Vector2(900, 0), 900.0 / 35.0)
	nc_dog.walk_to(nc_dog.position + Vector2(900, 0), 900.0 / 35.0)
	nc_cat.walk_to(nc_cat.position + Vector2(900, 0), 900.0 / 35.0)
	view.sync()
	view.sync()
	for nc_item in [nc_person, nc_dog, nc_cat]:
		var nc_node: Node3D = view.payloads.get(nc_item.get_instance_id())
		if nc_node != null:
			view.model_lod.set_character_lod(nc_node, 2)
	for i in 12:
		await tree.process_frame
		view.sync()
	check.call((view.get("_person_walk_materials") as Dictionary).is_empty() \
		and (view.get("_animal_walk_materials") as Dictionary).is_empty() \
		and helper.slot_count() == 0,
		"Refresh passes over LOD 2 non-candidates create no person or animal walk materials")
	_vi_remove(view, world, [nc_person, nc_dog, nc_cat])
	for i in 2:
		await tree.process_frame
		view.sync()
	# --- Live: technique switch of one family preserves the other. ---
	var tg_center := Vector2(1900, 330)
	var tg_person := _vi_person(world, Color("cf825b"), 0, tg_center)
	var tg_dog := _vi_animal(world, "dog", tg_center + Vector2(70, 20))
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	view.sync()
	view.sync()
	_vi_frame(view, tg_center + Vector2(35, 10))
	tg_person.walk_to(tg_person.position + Vector2(900, 0), 900.0 / 35.0)
	tg_dog.walk_to(tg_dog.position + Vector2(900, 0), 900.0 / 35.0)
	var tg_id: int = tg_person.get_instance_id()
	var td_id: int = tg_dog.get_instance_id()
	var tg_ready := false
	var tg_deadline := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < tg_deadline:
		view.sync()
		if helper.is_holder(tg_id) and helper.is_holder(td_id) \
				and helper.strength_of(tg_id) > 0.9 and helper.strength_of(td_id) > 0.9:
			tg_ready = true
			break
		await tree.process_frame
	var tg_person_node: Node3D = view.payloads.get(tg_id)
	var tg_person_part: MeshInstance3D = tg_person_node.get_child(0) if tg_person_node != null and tg_person_node.get_child_count() > 0 else null
	check.call(tg_ready and tg_person_node != null and tg_person_part != null,
		"VI toggle fixture: walking person and dog both hold slots at full strength")
	# Animal shader -> rigid: person node, mesh instance and ramp survive.
	view.options.animal_walk_request = "rigid"
	view.sync()
	var tg_person_kept: bool = view.payloads.get(tg_id) == tg_person_node \
		and tg_person_node != null and tg_person_node.get_child_count() > 0 \
		and tg_person_node.get_child(0) == tg_person_part \
		and helper.is_holder(tg_id) and helper.strength_of(tg_id) > 0.9
	var tg_dog_pivots_ready := false
	tg_deadline = Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < tg_deadline:
		view.sync()
		var dn: Node3D = view.payloads.get(td_id)
		if dn != null and _animal_pivots_of(dn).size() == 5 \
				and view.payloads.get(tg_id) == tg_person_node \
				and tg_person_node.get_child(0) == tg_person_part \
				and helper.is_holder(tg_id) and helper.strength_of(tg_id) > 0.9 \
				and helper.strength_of(td_id) > 0.9:
			tg_dog_pivots_ready = true
			break
		await tree.process_frame
	var tg_dog_node: Node3D = view.payloads.get(td_id)
	var tg_dog_pivots: Array = _animal_pivots_of(tg_dog_node)
	check.call(tg_person_kept and tg_dog_pivots_ready and tg_dog_pivots.size() == 5,
		"Switching only the animal technique keeps the person model, mesh instance, slot and strength while the rigid dog walks")
	# Person shader -> rigid: dog node and its pivot instances survive.
	view.options.person_walk_request = "rigid"
	view.sync()
	var tg_dog_kept: bool = view.payloads.get(td_id) == tg_dog_node \
		and _animal_pivots_of(view.payloads.get(td_id)) == tg_dog_pivots \
		and helper.is_holder(td_id) and helper.strength_of(td_id) > 0.9
	var tg_person_rigid := false
	tg_deadline = Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < tg_deadline:
		view.sync()
		var pn: Node3D = view.payloads.get(tg_id)
		if pn != null and _rigid_pivots_of(pn).size() == 2 \
				and view.payloads.get(td_id) == tg_dog_node \
				and _animal_pivots_of(view.payloads.get(td_id)) == tg_dog_pivots \
				and helper.is_holder(td_id) and helper.strength_of(td_id) > 0.9:
			tg_person_rigid = true
			break
		await tree.process_frame
	check.call(tg_dog_kept and tg_person_rigid,
		"Switching only the person technique keeps the dog model, its pivot instances, slot and strength")
	# Back to shader for both: the other family still does not restart.
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	view.sync()
	var tg_back := false
	tg_deadline = Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < tg_deadline:
		view.sync()
		var pn2: Node3D = view.payloads.get(tg_id)
		var dn2: Node3D = view.payloads.get(td_id)
		if pn2 != null and dn2 != null and helper.is_holder(tg_id) and helper.is_holder(td_id) \
				and pn2.get_child_count() > 0 \
				and (pn2.get_child(0) as MeshInstance3D).material_override is ShaderMaterial:
			tg_back = true
			break
		await tree.process_frame
	check.call(tg_back and helper.physical_shader_instances() == _vi_shader_holders(view, helper),
		"Switching both back to shader re-acquires cleanly and the ledger matches the shader holders exactly (%d physical)" % helper.physical_shader_instances())
	# --- Live: limit 0 crossing recreates both families at kept LOD. ---
	var tg_person_node2: Node3D = view.payloads.get(tg_id)
	var tg_dog_node2: Node3D = view.payloads.get(td_id)
	if tg_person_node2 != null:
		view.model_lod.set_character_lod(tg_person_node2, 1)
	if tg_dog_node2 != null:
		view.model_lod.set_character_lod(tg_dog_node2, 1)
	view.sync()
	var lod_keep := -1
	var lod_pa: Node3D = view.payloads.get(tg_id)
	if lod_pa != null:
		lod_keep = int(lod_pa.get_meta("lod_level", -1))
	var lod_dog_before := -1
	var lod_da: Node3D = view.payloads.get(td_id)
	if lod_da != null:
		lod_dog_before = int(lod_da.get_meta("lod_level", -1))
	view.options.person_walk_max_animated = 0
	view.sync()
	await tree.process_frame
	view.sync()
	var lod_p2: Node3D = view.payloads.get(tg_id)
	var lod_d2: Node3D = view.payloads.get(td_id)
	check.call(lod_keep == 1 and lod_dog_before == 1 \
		and lod_p2 != null and lod_p2 != tg_person_node2 and int(lod_p2.get_meta("lod_level", -1)) == 1 \
		and lod_d2 != null and lod_d2 != tg_dog_node2 and int(lod_d2.get_meta("lod_level", -1)) == 1 \
		and not helper.is_holder(tg_id) and not helper.is_holder(td_id) \
		and helper.physical_shader_instances() == 0,
		"Limit 0 crossing recreates person and dog in the same pass, each keeping its LOD level, with no holders or physical instances left")
	view.options.person_walk_max_animated = 32
	var lod_back := await _vi_poll(view, tree, func() -> bool:
		return helper.is_holder(tg_id) and helper.is_holder(td_id), 9000)
	check.call(lod_back, "Raising the limit from 0 re-acquires slots for both families")
	# --- Live: seasonal dress change while both walk. ---
	var season_before: String = view.season
	var tg_dog_node3: Node3D = view.payloads.get(td_id)
	view.season = "summer" if season_before == "winter" else "winter"
	var season_deadline := Time.get_ticks_msec() + 12000
	var season_swapped := false
	var season_dog_kept := true
	while Time.get_ticks_msec() < season_deadline:
		await tree.process_frame
		view.sync()
		if view.payloads.get(td_id) != tg_dog_node3:
			season_dog_kept = false
		var smod: Node3D = view.payloads.get(tg_id)
		if smod != null and smod != tg_person_node \
				and int(smod.get_meta("character_dress", -1)) == (0 if season_before == "winter" else 4) \
				and helper.is_holder(tg_id):
			season_swapped = true
			break
	check.call(season_swapped and season_dog_kept and helper.is_holder(td_id),
		"Seasonal dress change while walking swaps the person dress and re-acquires its slot without touching the walking dog")
	view.season = season_before
	# --- Live: cab (first person) hiding releases only its subject. ---
	view.set_cab_subject(tg_id)
	view.sync()
	check.call(not helper.is_holder(tg_id) and helper.is_holder(td_id),
		"Hiding the person in first person releases its slot at once while the dog keeps walking animated")
	view.set_cab_subject(0)
	var cab_back := await _vi_poll(view, tree, func() -> bool: return helper.is_holder(tg_id), 6000)
	check.call(cab_back, "Clearing the cab subject re-acquires the person's slot")
	_vi_remove(view, world, [tg_person, tg_dog])
	for i in 2:
		await tree.process_frame
		view.sync()
	# --- Live: boarding, seating, riding and alighting (both techniques). ---
	var bd_person := _vi_person(world, shirt_color(9), 2, Vector2(250, 613))
	var bd_dog := _vi_animal(world, "dog", Vector2(320, 640))
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	view.options.person_walk_max_animated = 32
	view.sync()
	view.sync()
	_vi_frame(view, Vector2(350, 620))
	bd_person.walk_to(Vector2(900, 613), 650.0 / 35.0)
	bd_dog.walk_to(bd_dog.position + Vector2(650, 0), 650.0 / 35.0)
	var bd_pid: int = bd_person.get_instance_id()
	var bd_did: int = bd_dog.get_instance_id()
	var bd_ready := false
	var bd_deadline := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < bd_deadline:
		view.sync()
		if helper.is_holder(bd_pid) and helper.is_holder(bd_did):
			bd_ready = true
			break
		await tree.process_frame
	var car = world._cars[0]
	check.call(bd_ready and car.seats.size() >= 2,
		"Boarding fixture: walking person and dog hold shader slots beside the car")
	# Park the car for the seat-height comparison: a moving car's
	# per-frame placement would reset the frame every sync and hide
	# any settle leftover.
	world.request_road_vehicle_action(car.get_instance_id(), "toggle_stop")
	check.call(car.stopped, "Boarding fixture: the car is stopped for the seat-height comparison")
	var bd_seat = car.seats[1]
	bd_dog.place(bd_seat, Vector2.ZERO, false)
	bd_seat.load_item = bd_dog
	view.sync()
	check.call(not helper.is_holder(bd_did),
		"Seating a walking shader dog in the car releases its slot in the same sync")
	bd_seat.load_item = null
	bd_dog.place(world._cargo_layer, Vector2(320, 640), false)
	# Control passenger: seated from the start and never walks, so its
	# frame height is the pure seat height the walking passenger must
	# settle back to exactly (P2-2: no leftover ground correction).
	var bd_control := _vi_person(world, shirt_color(19), 8, Vector2(280, 640))
	var bd_control_seat = car.seats[0]
	bd_control.place(bd_control_seat, Vector2.ZERO, false)
	bd_control_seat.load_item = bd_control
	view.sync()
	for tech_name in ["shader", "rigid"]:
		view.options.person_walk_request = tech_name
		view.sync()
		if tech_name == "rigid":
			var rigid_on := false
			bd_deadline = Time.get_ticks_msec() + 9000
			while Time.get_ticks_msec() < bd_deadline:
				view.sync()
				var pn3: Node3D = view.payloads.get(bd_pid)
				if pn3 != null and _rigid_pivots_of(pn3).size() == 2 and helper.is_holder(bd_pid):
					rigid_on = true
					break
				await tree.process_frame
			check.call(rigid_on, "Boarding fixture: the person walks on rigid parts after the technique switch")
		else:
			var shader_on := await _vi_poll(view, tree, func() -> bool:
				return helper.is_holder(bd_pid), 9000)
			check.call(shader_on, "Boarding fixture: the person walks on the shader after alighting the dog")
		# Seat only at full strength: the stored ground correction the
		# bug leaves behind scales with the rendered strength.
		var full_strength := await _vi_poll(view, tree, func() -> bool:
			return helper.strength_of(bd_pid) > 0.9, 6000)
		check.call(full_strength, "Boarding fixture: the person walks at full strength before seating (%s)" % tech_name)
		var bd_seat0 = car.seats[1]
		bd_person.place(bd_seat0, Vector2.ZERO, false)
		bd_seat0.load_item = bd_person
		view.sync()
		var seated_pose = view.pose_for(bd_pid)
		var seated_released := await _vi_poll(view, tree, func() -> bool:
			return not helper.is_holder(bd_pid), 6000)
		var seated_node: Node3D = view.payloads.get(bd_pid)
		check.call(seated_released and seated_node != null and seated_pose != null \
			and seated_pose.owner_id == car.get_instance_id() and not seated_pose.walking \
			and _rigid_pivots_of(seated_node).is_empty(),
			"The walking person (%s) releases its slot after sitting in the car and rides without walk parts" % tech_name)
		var control_node: Node3D = view.payloads.get(bd_control.get_instance_id())
		check.call(control_node != null and seated_node != null \
			and absf(seated_node.transform.origin.y - control_node.transform.origin.y) < 0.005,
			"After the settle decay (%s) the formerly walking passenger sits at exactly the control passenger's seat height (delta %.4f m)" % [tech_name, absf(seated_node.transform.origin.y - control_node.transform.origin.y) if control_node != null and seated_node != null else -1.0])
		bd_seat0.load_item = null
		bd_person.place(world._cargo_layer, Vector2(250, 613), false)
		bd_person.walk_to(Vector2(900, 613), 650.0 / 35.0)
		var alighted := await _vi_poll(view, tree, func() -> bool:
			return helper.is_holder(bd_pid), 9000)
		check.call(alighted, "After alighting from the car the person (%s) walks and holds a slot again" % tech_name)
	bd_control_seat.load_item = null
	_vi_remove(view, world, [bd_person, bd_dog, bd_control])
	# --- Live: footbridge deck and pier supports while walking. ---
	var bridge_h := WalkwayCrossings.footbridge_height(world._walkways.crossings.bridges, Vector2(240, 300))
	var br_person := _vi_person(world, shirt_color(7), 1, Vector2(150, 300))
	var br_dog := _vi_animal(world, "cat", Vector2(132, 300))
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	view.sync()
	view.sync()
	_vi_frame(view, Vector2(240, 300))
	br_person.walk_to(Vector2(330, 300), 180.0 / 35.0)
	br_dog.walk_to(Vector2(330, 300), 198.0 / 35.0)
	var br_pid: int = br_person.get_instance_id()
	var br_did: int = br_dog.get_instance_id()
	var saw_deck := false
	var deck_height_ok := false
	var dog_released_on_deck := false
	var dog_holder_after_deck := false
	var br_deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < br_deadline:
		await tree.process_frame
		view.sync()
		var ppose = view.pose_for(br_pid)
		var dpose = view.pose_for(br_did)
		if ppose != null and ppose.support_kind == "deck":
			saw_deck = true
			var want_h := WalkwayCrossings.footbridge_height(world._walkways.crossings.bridges, br_person.position)
			if is_equal_approx(ppose.height, want_h):
				deck_height_ok = true
		if dpose != null and dpose.support_kind == "deck" and not helper.is_holder(br_did):
			dog_released_on_deck = true
		if saw_deck and dpose != null and dpose.support_kind.is_empty() and helper.is_holder(br_did):
			dog_holder_after_deck = true
		if br_person.position.x >= 328.0:
			break
	check.call(bridge_h > 0.04 and saw_deck and deck_height_ok and dog_released_on_deck and dog_holder_after_deck,
		"Walking over the footbridge: the deck height reaches the person DTO, the cat releases on the deck and walks again after it (deck %s, height %s, released %s, after %s)" % [str(saw_deck), str(deck_height_ok), str(dog_released_on_deck), str(dog_holder_after_deck)])
	br_dog.walk_to(Vector2(900, 318), 570.0 / 35.0)
	br_person.walk_to(Vector2(900, 300), 570.0 / 35.0)
	var pier_ready := await _vi_poll(view, tree, func() -> bool:
		return helper.is_holder(br_pid) and helper.is_holder(br_did), 9000)
	check.call(pier_ready, "VI pier fixture: both figures walk again after the bridge before the pier placement")
	_vi_frame(view, Vector2(360, 880))
	view.sync()
	br_dog.place(pier, Vector2.ZERO, false)
	view.sync()
	var pier_pose = view.pose_for(br_did)
	check.call(not helper.is_holder(br_did) and pier_pose != null and pier_pose.support_kind == "pier" \
		and is_equal_approx(pier_pose.height, 0.198),
		"Placing the walking cat on the pier releases its slot in the same sync at pier height")
	br_person.place(pier, Vector2.ZERO, false)
	view.sync()
	var pier_released := await _vi_poll(view, tree, func() -> bool:
		return not helper.is_holder(br_pid), 6000)
	var pier_ppose = view.pose_for(br_pid)
	check.call(pier_released and pier_ppose != null and pier_ppose.support_kind == "pier",
		"Placing the walking person on the pier releases its slot as it settles")
	_vi_remove(view, world, [br_person, br_dog])
	# --- Live: playground support while walking (person tower, dog bench). ---
	var pg_parks: Array = world._features.filter(func(feature): return feature.kind == "playground")
	var park: Node2D = pg_parks[0] if not pg_parks.is_empty() else null
	if park != null:
		var pg_person := _vi_person(world, shirt_color(17), 6, park.position + Vector2(-95, 55))
		var pg_dog := _vi_animal(world, "cat", park.position + Vector2(-70, 85))
		view.options.person_walk_request = "shader"
		view.options.animal_walk_request = "shader"
		view.options.person_walk_max_animated = 32
		view.sync()
		view.sync()
		_vi_frame(view, park.position)
		pg_person.walk_to(pg_person.position + Vector2(500, 0), 500.0 / 35.0)
		pg_dog.walk_to(pg_dog.position + Vector2(500, 0), 500.0 / 35.0)
		var pg_pid: int = pg_person.get_instance_id()
		var pg_did: int = pg_dog.get_instance_id()
		var pg_ready := await _vi_poll(view, tree, func() -> bool:
			return helper.is_holder(pg_pid) and helper.is_holder(pg_did), 9000)
		check.call(pg_ready, "VI playground fixture: walking person and cat hold shader slots beside the playground")
		park.attach(pg_person, "tower")
		park.attach(pg_dog, "bench")
		view.sync()
		var pg_pose_p = view.pose_for(pg_pid)
		var pg_pose_d = view.pose_for(pg_did)
		var pg_origin_ok: bool = pg_pose_p != null \
			and pg_pose_p.transform.origin.distance_to(park.to_global(Vector2(55, 0))) < 0.01
		check.call(pg_pose_p != null and pg_pose_d != null \
			and is_equal_approx(pg_pose_p.height, 0.6) and is_equal_approx(pg_pose_d.height, 0.48) \
			and not pg_pose_p.walking and not pg_pose_d.walking and pg_origin_ok \
			and pg_person.get_parent() == park and pg_person.play_slot == "tower" \
			and pg_dog.get_parent() == park and pg_dog.play_slot == "bench",
			"Attaching the walking figures to the playground slots reaches the DTO: tower height 0.6 m and bench height 0.48 m at the slot origins, both no longer walking")
		var pg_released := await _vi_poll(view, tree, func() -> bool:
			return not helper.is_holder(pg_pid) and not helper.is_holder(pg_did), 6000)
		var pg_pose_p2 = view.pose_for(pg_pid)
		var pg_pose_d2 = view.pose_for(pg_did)
		check.call(pg_released and pg_pose_p2 != null and pg_pose_d2 != null \
			and is_equal_approx(pg_pose_p2.height, 0.6) and is_equal_approx(pg_pose_d2.height, 0.48),
			"While supported by the playground both figures release their walk slots and keep the slot heights")
		pg_person.place(world._cargo_layer, park.position + Vector2(-95, 125), false)
		pg_dog.place(world._cargo_layer, park.position + Vector2(-70, 150), false)
		pg_person.walk_to(pg_person.position + Vector2(600, 0), 600.0 / 35.0)
		pg_dog.walk_to(pg_dog.position + Vector2(600, 0), 600.0 / 35.0)
		var pg_resumed := await _vi_poll(view, tree, func() -> bool:
			return helper.is_holder(pg_pid) and helper.is_holder(pg_did), 9000)
		check.call(pg_resumed and pg_person.play_slot.is_empty() and pg_dog.play_slot.is_empty(),
			"After leaving the playground both figures walk on the ground and hold shader slots again")
		_vi_remove(view, world, [pg_person, pg_dog])
	else:
		check.call(false, "VI playground fixture: the playground feature exists")
	# --- Live: inactive view applies pending changes only on return. ---
	var in_person := _vi_person(world, shirt_color(11), 4, Vector2(1700, 800))
	var in_dog := _vi_animal(world, "turtle", Vector2(1770, 820))
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	view.options.person_walk_max_animated = 32
	view.sync()
	view.sync()
	_vi_frame(view, Vector2(1735, 810))
	in_person.walk_to(in_person.position + Vector2(900, 0), 900.0 / 35.0)
	in_dog.walk_to(in_dog.position + Vector2(900, 0), 900.0 / 35.0)
	var in_pid: int = in_person.get_instance_id()
	var in_did: int = in_dog.get_instance_id()
	var in_ready := false
	var in_deadline := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < in_deadline:
		view.sync()
		if helper.is_holder(in_pid) and helper.is_holder(in_did):
			in_ready = true
			break
		await tree.process_frame
	var in_slots_before: int = helper.slot_count()
	var in_physical_before: int = helper.physical_shader_instances()
	var in_part: MeshInstance3D = _payload_part(view, in_pid)
	view.options.person_walk_max_animated = 8
	view.options.person_walk_request = "rigid"
	view.options.animal_walk_request = "rigid"
	for i in 5:
		await tree.process_frame
	check.call(in_ready and in_slots_before >= 2 and helper.slot_count() == in_slots_before \
		and helper.physical_shader_instances() == in_physical_before \
		and in_part != null and in_part.material_override is ShaderMaterial,
		"While the 3D view is inactive (no syncs) the pending limit and technique changes apply nothing: holders and physical instances stay as they were (%d slots, %d physical)" % [in_slots_before, in_physical_before])
	var in_applied := false
	in_deadline = Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < in_deadline:
		view.sync()
		var pn4: Node3D = view.payloads.get(in_pid)
		var dn4: Node3D = view.payloads.get(in_did)
		if pn4 != null and dn4 != null and _rigid_pivots_of(pn4).size() == 2 \
				and _animal_pivots_of(dn4).size() == 4 and helper.slot_count() <= 8:
			in_applied = true
			break
		await tree.process_frame
	for i in 3:
		await tree.process_frame
		view.sync()
	check.call(in_applied and helper.physical_shader_instances() == 0,
		"On return the inactive view applies the pending rigid techniques under the new limit and the old shader instances are gone")
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	view.options.person_walk_max_animated = 32
	_vi_remove(view, world, [in_person, in_dog])
	# --- Live: PowerVR gate for both families (VLACKY-5). ---
	var pv_person := _vi_person(world, shirt_color(13), 5, Vector2(1500, 300))
	var pv_dog := _vi_animal(world, "dog", Vector2(1570, 320))
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	view.sync()
	view.sync()
	_vi_frame(view, Vector2(1535, 310))
	var pv_persons_before: int = (view.get("_person_walk_materials") as Dictionary).size()
	var pv_animals_before: int = (view.get("_animal_walk_materials") as Dictionary).size()
	var compat_before: bool = view.shadow_compatibility
	view.shadow_compatibility = true
	check.call(view.person_walk_material() == null and view.animal_walk_material("dog") == null \
		and (view.get("_person_walk_materials") as Dictionary).size() == pv_persons_before \
		and (view.get("_animal_walk_materials") as Dictionary).size() == pv_animals_before \
		and view._walk_technique() == PersonWalk.TECHNIQUE_RIGID \
		and view._animal_walk_technique() == PersonWalk.TECHNIQUE_RIGID,
		"PowerVR: neither factory creates a walk ShaderMaterial and both families fall back to rigid parts")
	pv_person.walk_to(pv_person.position + Vector2(900, 0), 900.0 / 35.0)
	pv_dog.walk_to(pv_dog.position + Vector2(900, 0), 900.0 / 35.0)
	var pv_pid: int = pv_person.get_instance_id()
	var pv_did: int = pv_dog.get_instance_id()
	var pv_rigid := false
	var pv_deadline := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < pv_deadline:
		view.sync()
		var ppn: Node3D = view.payloads.get(pv_pid)
		var pdn: Node3D = view.payloads.get(pv_did)
		if ppn != null and pdn != null and _rigid_pivots_of(ppn).size() == 2 \
				and _animal_pivots_of(pdn).size() == 5 \
				and not ((ppn.get_child(0) as MeshInstance3D).material_override is ShaderMaterial) \
				and not ((pdn.get_child(0) as MeshInstance3D).material_override is ShaderMaterial):
			pv_rigid = true
			break
		await tree.process_frame
	check.call(pv_rigid, "PowerVR: both walking figures draw with rigid parts and no shader material on the device")
	view.shadow_compatibility = compat_before
	view.options.person_walk_request = "off"
	view.options.animal_walk_request = "off"
	view.sync()
	view.sync()
	_vi_remove(view, world, [pv_person, pv_dog])
	# --- Live: saved state identical with animation on or off; reset/undo/redo. ---
	var sv_person := _vi_person(world, shirt_color(15), 3, Vector2(1000, 950))
	var sv_dog := _vi_animal(world, "rabbit", Vector2(1070, 950))
	view.options.person_walk_request = "off"
	view.options.animal_walk_request = "off"
	view.sync()
	view.sync()
	var saved_off := JSON.stringify(Main.WorldStore.capture(world))
	view.options.person_walk_request = "shader"
	view.options.animal_walk_request = "shader"
	# No frames between the captures: the fixture vehicles drive on
	# their own in _process, which must not leak into this comparison —
	# only view syncs (the animation's whole reach) may not change it.
	view.sync()
	view.sync()
	var saved_on := JSON.stringify(Main.WorldStore.capture(world))
	check.call(saved_on == saved_off,
		"The saved world is byte-identical with the walk animation on and off")
	_vi_frame(view, Vector2(1035, 950))
	sv_person.walk_to(sv_person.position + Vector2(900, 0), 900.0 / 35.0)
	sv_dog.walk_to(sv_dog.position + Vector2(900, 0), 900.0 / 35.0)
	var sv_pid: int = sv_person.get_instance_id()
	var sv_did: int = sv_dog.get_instance_id()
	var sv_ready := false
	var sv_deadline := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < sv_deadline:
		view.sync()
		if helper.is_holder(sv_pid) and helper.is_holder(sv_did):
			sv_ready = true
			break
		await tree.process_frame
	world.record_object_history = true
	world._reset_world()
	await view.ensure_built(world.world_state, true)
	view.sync()
	await tree.process_frame
	view.sync()
	check.call(sv_ready and helper.slot_count() == 0 and helper.physical_shader_instances() == 0,
		"World reset with live holders destroys every walk instance and clears every slot")
	world._undo_last_track()
	await view.ensure_built(world.world_state, true)
	view.sync()
	var undo_persons := 0
	var undo_animals := 0
	for c in world._cargo:
		if c.character_kind == "person":
			undo_persons += 1
		elif c.character_kind == "rabbit":
			undo_animals += 1
	check.call(undo_persons >= 1 and undo_animals >= 1,
		"Undo after the reset brings the person and the rabbit back (%d persons, %d rabbits)" % [undo_persons, undo_animals])
	# A first redo press only cancels any interaction; the second applies.
	world._redo_last_action()
	world._redo_last_action()
	await view.ensure_built(world.world_state, true)
	view.sync()
	var redo_persons := 0
	var redo_animals := 0
	for c2 in world._cargo:
		if c2.character_kind == "person":
			redo_persons += 1
		elif c2.character_kind == "rabbit":
			redo_animals += 1
	check.call(redo_persons == 0 and redo_animals == 0 and helper.slot_count() == 0,
		"Redo returns to the reset world with no figures, slots or physical instances left")
	view.options.person_walk_request = "off"
	view.options.animal_walk_request = "off"
	view.options.person_walk_max_animated = 32
	view.sync()
	view.sync()
	world.queue_free()
	await tree.process_frame


static func _animal_coat(kind: String) -> Color:
	return {"rabbit": Color("eee0c5"), "cat": Color("c89462"), "dog": Color("d4b184"),
		"turtle": Color("9cbf75"), "deer": Color("ba8b61")}[kind]


static func shirt_for_tests() -> Color:
	return Color("cf825b")


static func _same_points(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if a.size() != b.size(): return false
	for i in a.size():
		if a[i] != b[i]: return false
	return true


static func _points_difference(a: PackedVector3Array, b: PackedVector3Array) -> float:
	if a.size() != b.size(): return INF
	var worst := 0.0
	for i in a.size():
		worst = maxf(worst, maxf(absf(a[i].x - b[i].x), maxf(absf(a[i].y - b[i].y), absf(a[i].z - b[i].z))))
	return worst


## The reference switch is presentation-only and reaches every person, including
## passengers in a vehicle: all drawn looks become 0 and the stored look survives.
static func _reference_checks(view, world, people: Array, check: Callable) -> void:
	var before := PersonLookAssign.reference_only
	people[0].look = 4
	view.sync()
	var model: Node3D = view.payloads[people[0].get_instance_id()]
	check.call(model.has_meta("character_look") and model.get_meta("character_look") == 4, "The stored look 4 reaches the 3D passenger before the reference switch")
	# A style swap (here the reference switch) keeps the visible LOD instead of
	# dropping to LOD 2 until the next 250 ms scan.
	view.model_lod.set_character_lod(model, 0)
	PersonLookAssign.reference_only = true
	view.sync()
	var switched: Node3D = view.payloads[people[0].get_instance_id()]
	check.call(switched.get_meta("lod_level") == 0 and switched.get_meta("character_look") == 0,
		"A style swap keeps the previous LOD level")
	var unique := {}
	var all_zero := true
	var persons := 0
	for id in view.payloads:
		var payload: Node3D = view.payloads[id]
		if not payload.has_meta("character_kind") or payload.get_meta("character_kind") != "person": continue
		persons += 1
		var shown: int = payload.get_meta("character_look")
		unique[shown] = true
		if shown != 0: all_zero = false
	check.call(persons > 0 and all_zero and unique.size() == 1, "Reference mode shows every person as look 0 (%d people, %d unique looks)" % [persons, unique.size()])
	PersonLookAssign.reference_only = false
	view.sync()
	check.call(view.payloads[people[0].get_instance_id()].get_meta("character_look") == 4, "Leaving reference mode restores the stored look 4")
	# Figure-eye view with look 4 keeps its hidden own head through Christmas and the
	# reference switch; the layers must not reset when the character mesh is replaced.
	var subject_id: int = people[0].get_instance_id()
	view.set_cab_subject(subject_id)
	PersonLookAssign.reference_only = false
	view.christmas = true
	for i in 40:
		view.sync()
		if view.model_lod.person_shapes_ready(4, true) and view.model_lod.person_shapes_ready(0, true): break
		await view.get_tree().process_frame
	# Ready shapes are not a swapped mesh: wait until the cap meta flips, so
	# the checks below cannot pass on the old plain model.
	for i in 60:
		if view.payloads[subject_id].get_meta("character_christmas", false): break
		view.sync()
	var own: Node3D = view.payloads[subject_id]
	check.call(own.get_meta("character_look") == 4 and own.get_meta("character_christmas") == true and own.get_child(0).layers == 2,
		"A look 4 figure-eye hides its own head through the Christmas switch")
	PersonLookAssign.reference_only = true
	view.sync()
	for i in 40:
		if view.model_lod.person_shapes_ready(0, true): break
		await view.get_tree().process_frame
		view.sync()
	# Ready shapes still need a budgeted swap sync before the look meta flips.
	for i in 60:
		own = view.payloads[subject_id]
		if own.get_meta("character_look") == 0 and own.get_meta("character_christmas", false): break
		view.sync()
	own = view.payloads[subject_id]
	check.call(own.get_meta("character_look") == 0 and own.get_meta("character_christmas") == true and own.get_child(0).layers == 2,
		"The same figure-eye keeps layers 2 in reference mode")
	PersonLookAssign.reference_only = before
	view.christmas = false
	view.set_cab_subject(0)
	view.sync()
	people[0].look = 0
	view.sync()


## Hair and clothes styles keep their shape at every LOD: the bun sticks out behind the

## head, pigtails widen the head, long hair reaches the shoulders and a dress hem is wider
## than look 0's trousers. Overalls keep their straps and the railway uniform its buttons.
static func _style_checks(view, shirt: Color, check: Callable) -> void:
	for lod in 3:
		var base: Mesh = view.model_lod.mesh("person", shirt, lod, 0).mesh
		var back := _extent(base, 0, -1.0, 0.47, 0.6)
		var side := _extent(base, 2, 1.0, 0.38, 0.52)
		var nape := _extent(base, 0, -1.0, 0.31, 0.37)
		var hem := _extent(base, 2, 1.0, 0.09, 0.14)
		for look in Looks.count():
			var profile: Dictionary = Looks.look(look)
			var mesh: Mesh = view.model_lod.mesh("person", shirt, lod, look).mesh
			if profile.hair == 5:
				var bun := _extent(mesh, 0, -1.0, 0.47, 0.6)
				check.call(bun >= back + 0.02, "Look %d LOD %d keeps the bun behind the head (%.3f vs %.3f)" % [look, lod, bun, back])
			if profile.hair == 4:
				var left := _extent(mesh, 2, 1.0, 0.38, 0.52)
				var right := _extent(mesh, 2, -1.0, 0.38, 0.52)
				check.call(minf(left, right) >= side + 0.03, "Look %d LOD %d keeps both pigtails (%.3f / %.3f vs %.3f)" % [look, lod, left, right, side])
			if profile.hair == 3:
				var fall := _extent(mesh, 0, -1.0, 0.31, 0.37)
				check.call(fall >= nape + 0.015, "Look %d LOD %d keeps long hair down to the shoulders (%.3f vs %.3f)" % [look, lod, fall, nape])
			if profile.clothes == 3:
				var skirt := _extent(mesh, 2, 1.0, 0.09, 0.14)
				check.call(skirt >= hem + 0.02, "Look %d LOD %d keeps the wide dress hem (%.3f vs %.3f)" % [look, lod, skirt, hem])
			if lod == 0 and profile.clothes == 2:
				var strap := shirt.darkened(0.24)
				var found := false
				for colour in mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
					# Vertex colours are stored with 8 bits per channel.
					if absf(colour.r - strap.r) < 0.004 and absf(colour.g - strap.g) < 0.004 and absf(colour.b - strap.b) < 0.004: found = true
				check.call(found, "Look %d keeps the overall straps" % look)
			if lod == 0 and profile.clothes == 5:
				var arrays: Array = mesh.surface_get_arrays(0)
				var buttons := 0
				for i in arrays[Mesh.ARRAY_VERTEX].size():
					var point: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
					if point.x > 0.05 and point.y > 0.15 and point.y < 0.3 and (arrays[Mesh.ARRAY_COLOR][i] as Color).is_equal_approx(PersonModel.GOLD): buttons += 1
				check.call(buttons >= 6, "Look %d keeps the uniform's gold buttons (%d vertices)" % [look, buttons])


## The farthest vertex along `axis` (times `direction`) between two heights.
static func _extent(mesh: Mesh, axis: int, direction: float, low: float, high: float) -> float:
	var best := -INF
	for point in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if point.y >= low and point.y <= high: best = maxf(best, point[axis] * direction)
	return best


static func _has_colour_above(mesh: Mesh, wanted: Color, height: float) -> bool:
	var arrays: Array = mesh.surface_get_arrays(0)
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		if arrays[Mesh.ARRAY_VERTEX][i].y > height and (arrays[Mesh.ARRAY_COLOR][i] as Color).is_equal_approx(wanted): return true
	return false


## Counts exact clothes-colour vertices in the front chest band. LOD 1 has a single coarse
## ring on some looks, so it accepts one vertex; LOD 0 and LOD 2 require at least two.
static func _chest_exact(vertices: PackedVector3Array, colours: PackedColorArray, shirt: Color, lod: int) -> int:
	var count := 0
	var low := 0.19 if lod == 2 else 0.22
	var high := 0.4 if lod == 2 else 0.3
	for i in vertices.size():
		var point: Vector3 = vertices[i]
		if point.x > 0.04 and absf(point.z) < 0.03 and point.y >= low and point.y <= high and (colours[i] as Color).is_equal_approx(shirt): count += 1
	return count


## Character Art VI-A pilot (default off, repair round 1): with the switch
## off the person templates are exactly the production ones (plain material,
## no UV2). On, LOD 0/1 meshes carry UV2 but templates still use the plain
## vertex material — the walk material (and its instance-uniform slot) lands
## on an instance only while it walks or settles, capped simultaneously and
## over the instance lifetime. The gait phase/strength come from the pose
## DTO (`walking`/`walk_phase`), never from distance heuristics or the clock.
## One vertex rotated about its part pivot around Z (the shader and rigid
## maths share exactly this via `Rig.limb_transform`).
static func _vi_b_rotated(p: Vector3, code: int, angle: float) -> Vector3:
	var pivot: Vector3 = PersonWalk.Rig.pivot_for(code)
	var rel := p - pivot
	var c := cos(angle)
	var s := sin(angle)
	return pivot + Vector3(rel.x * c - rel.y * s, rel.x * s + rel.y * c, rel.z)


## Lowest point of the reference shader deformation over one template
## mesh at one swing value: every part rotates by angle*weight, then the
## shared whole-body drop. This CPU recomputation mirrors the GLSL
## formulas; it does NOT prove the GLSL sign conventions, the pivot-shift
## uniforms or the material wiring — those are covered by the uniform /
## pivot checks above and by the rendered boards.
static func _vi_b_min_y(verts: PackedVector3Array, uv2s: PackedVector2Array, swing: float) -> float:
	var drop: float = PersonWalk.body_drop(swing)
	var best := INF
	for i in verts.size():
		var code := int(round(uv2s[i].x))
		var w := clampf(uv2s[i].y, 0.0, 1.0)
		var p := verts[i]
		if code != 0 and swing != 0.0 and w > 0.0015:
			p = _vi_b_rotated(p, code, PersonWalk.Rig.limb_angle(code, swing) * w)
		best = minf(best, p.y - drop)
	return best


## Lowest point of the production rigid pose, computed from the actual
## split submeshes (`PersonWalk.split_rigid_mesh`: whole triangles by
## majority part code) under the actual pivot transforms
## (`RigidTechnique.apply`: pivot transform from `Rig.limb_transform`
## with the drop on its origin, leg instance offset by -pivot, body
## instance origin.y = drop). A misassigned triangle or a flipped pivot
## sign therefore fails ground contact here even if every source vertex
## carries the right code — the per-vertex recomputation it replaces
## could not see either.
static func _vi_b_rigid_min_y(parts: Dictionary, swing: float) -> float:
	var drop_y: float = -PersonWalk.body_drop(swing)
	var best := INF
	var body_mesh: Mesh = parts.get("body")
	if body_mesh != null:
		var body_verts: PackedVector3Array = body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v in body_verts:
			best = minf(best, v.y + drop_y)
	for key in ["leg_pos", "leg_neg"]:
		var code: int = PersonWalk.Rig.PART_LEG_ZPOS if key == "leg_pos" else PersonWalk.Rig.PART_LEG_ZNEG
		var leg_mesh: Mesh = parts.get(key)
		if leg_mesh == null:
			continue
		var pivot_pos: Vector3 = PersonWalk.Rig.pivot_for(code)
		var limb: Transform3D = PersonWalk.Rig.limb_transform(code, swing)
		var pivot_tf := Transform3D(limb.basis, pivot_pos + Vector3(0.0, drop_y, 0.0))
		var leg_verts: PackedVector3Array = leg_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v in leg_verts:
			best = minf(best, (pivot_tf * (v - pivot_pos)).y)
	return best


## VI-B matrix: all looks x normalized dresses x LODs over real templates.
static func _vi_b_matrix_checks(walk_lod, check: Callable) -> void:
	var shirt := Color("cf825b")
	var budgets := [2500, 500, 100]
	var swings := [-1.0, -0.5, 0.0, 0.5, 1.0]
	var matrix_ok := true
	var contact_ok := true
	var parity_ok := true
	var parity_done := 0
	var parity_expected := 0
	var colour_ok := true
	var worst := ""
	for look in Looks.count():
		var dress_seen := {}
		for d in [0, 1, 2, 3, 4, 5, 6]:
			dress_seen[Outfits.normalize_dress(look, d)] = true
		var dress_list: Array = dress_seen.keys()
		dress_list.sort()
		for dress in dress_list:
			for lod in 3:
				var entry: Dictionary = walk_lod.mesh("person", shirt, lod, look, dress)
				var mesh: Mesh = entry.mesh
				var arrays: Array = mesh.surface_get_arrays(0)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var tris: int = idx.size() / 3
				var uv2_var = arrays[Mesh.ARRAY_TEX_UV2]
				if tris > budgets[lod]:
					matrix_ok = false
					worst += " budget look=%d dress=%d lod=%d tris=%d;" % [look, dress, lod, tris]
				if lod == 2:
					if uv2_var != null:
						matrix_ok = false
						worst += " lod2-uv2 look=%d dress=%d;" % [look, dress]
					continue
				if uv2_var == null:
					matrix_ok = false
					worst += " no-uv2 look=%d dress=%d lod=%d;" % [look, dress, lod]
					continue
				var uv2s: PackedVector2Array = uv2_var
				if uv2s.size() != verts.size():
					matrix_ok = false
					worst += " uv2-size look=%d dress=%d lod=%d;" % [look, dress, lod]
					continue
				var counts := {}
				var clean := true
				for i in verts.size():
					var code := int(round(uv2s[i].x))
					var p := verts[i]
					counts[code] = int(counts.get(code, 0)) + 1
					if code < 0 or code > 6:
						clean = false
					elif code == 0 and p.y < 0.085:
						clean = false
					elif code == 1 and p.z < 0.0:
						clean = false
					elif code == 2 and p.z > 0.0:
						clean = false
					elif code == 3 and p.z < 0.0:
						clean = false
					elif code == 4 and p.z > 0.0:
						clean = false
					elif code == 5 and p.z < 0.0:
						clean = false
					elif code == 6 and p.z > 0.0:
						clean = false
					elif code != 0 and p.y > 0.40:
						clean = false
				for needed in [1, 2, 3, 4]:
					if not counts.has(needed):
						clean = false
				if not clean:
					matrix_ok = false
					worst += " membership look=%d dress=%d lod=%d counts=%s;" % [look, dress, lod, str(counts)]
				var parts: Dictionary = PersonWalk.split_rigid_mesh(mesh)
				var split_tris := 0
				for key in ["body", "leg_pos", "leg_neg"]:
					var sub: Mesh = parts.get(key)
					if sub != null:
						split_tris += (sub.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				if parts.is_empty() or split_tris != tris:
					matrix_ok = false
					worst += " split look=%d dress=%d lod=%d %d!=%d;" % [look, dress, lod, split_tris, tris]
				var neutral_min := INF
				for p in verts:
					neutral_min = minf(neutral_min, p.y)
				for swing in swings:
					var min_shader := _vi_b_min_y(verts, uv2s, swing)
					var min_rigid := _vi_b_rigid_min_y(parts, swing)
					if min_shader < neutral_min - 0.0015 or min_rigid < neutral_min - 0.0015 \
							or absf(min_shader - neutral_min) > 0.004 \
							or absf(min_rigid - neutral_min) > 0.004:
						contact_ok = false
						worst += " contact look=%d dress=%d lod=%d swing=%s;" % [look, dress, lod, str(swing)]
						break
				# Shader x rigid parity at full-weight leg vertices (feet),
				# every LOD 0/1 template of every dress: the same source
				# swing must land on the same position. Comparisons are
				# counted against the full-weight leg vertices actually
				# present, so stripped tags cannot pass vacuously.
				for swing in [-1.0, 1.0]:
					for i in verts.size():
						var code2 := int(round(uv2s[i].x))
						if (code2 != 1 and code2 != 2) or uv2s[i].y < 0.999:
							continue
						parity_expected += 1
						var full2: float = PersonWalk.Rig.limb_angle(code2, swing)
						var ps := _vi_b_rotated(verts[i], code2, full2 * clampf(uv2s[i].y, 0.0, 1.0))
						var pr := _vi_b_rotated(verts[i], code2, full2)
						parity_done += 1
						if ps.distance_to(pr) > 0.0001:
							parity_ok = false
							worst += " parity look=%d dress=%d lod=%d swing=%s;" % [look, dress, lod, str(swing)]
							break
		# Colour variants of the plain shape: same positions/UV2, lossless split.
		var base_entry: Dictionary = walk_lod.mesh("person", shirt, 0, look, 0)
		var base_arrays: Array = base_entry.mesh.surface_get_arrays(0)
		for colour in Main.TRAIN_COLORS:
			var variant_entry: Dictionary = walk_lod.mesh("person", colour, 0, look, 0)
			var var_arrays: Array = variant_entry.mesh.surface_get_arrays(0)
			var var_parts: Dictionary = PersonWalk.split_rigid_mesh(variant_entry.mesh)
			var var_split := 0
			for key2 in ["body", "leg_pos", "leg_neg"]:
				var vsub: Mesh = var_parts.get(key2)
				if vsub != null:
					var_split += (vsub.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			if var_arrays[Mesh.ARRAY_VERTEX] != base_arrays[Mesh.ARRAY_VERTEX] \
					or var_arrays[Mesh.ARRAY_TEX_UV2] != base_arrays[Mesh.ARRAY_TEX_UV2] \
					or var_split != (base_arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3:
				colour_ok = false
				worst += " colour look=%d colour=%s;" % [look, colour.to_html()]
		# Winter/Christmas colour variants at LOD 1 share the shape too.
		for dress in [4, 5]:
			if not dress_seen.has(dress):
				continue
			var base1_entry: Dictionary = walk_lod.mesh("person", shirt, 1, look, dress)
			var base1_arrays: Array = base1_entry.mesh.surface_get_arrays(0)
			for colour in Main.TRAIN_COLORS:
				var variant1_entry: Dictionary = walk_lod.mesh("person", colour, 1, look, dress)
				var var1_arrays: Array = variant1_entry.mesh.surface_get_arrays(0)
				var var1_parts: Dictionary = PersonWalk.split_rigid_mesh(variant1_entry.mesh)
				var var1_split := 0
				for key3 in ["body", "leg_pos", "leg_neg"]:
					var vsub1: Mesh = var1_parts.get(key3)
					if vsub1 != null:
						var1_split += (vsub1.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				if var1_arrays[Mesh.ARRAY_VERTEX] != base1_arrays[Mesh.ARRAY_VERTEX] \
						or var1_arrays[Mesh.ARRAY_TEX_UV2] != base1_arrays[Mesh.ARRAY_TEX_UV2] \
						or var1_split != (base1_arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3:
					colour_ok = false
					worst += " colour-lod1 look=%d dress=%d colour=%s;" % [look, dress, colour.to_html()]
	check.call(matrix_ok, "VI-B: every look x dress x LOD template stays in budget with clean part membership/sides and a lossless rigid split%s" % ("" if worst.is_empty() else " (first failures:" + worst + ")"))
	check.call(contact_ok, "VI-B: ground contact holds for every look x dress x LOD in both techniques at sampled swings (extremes, quarters, passing)%s" % ("" if worst.is_empty() else " (see matrix failures)"))
	check.call(parity_ok and parity_done == parity_expected and parity_done > 0, "VI-B: shader and rigid poses agree at every full-weight leg vertex for the same swing (comparisons=%d, expected=%d)%s" % [parity_done, parity_expected, "" if worst.is_empty() else " (see matrix failures)"])
	check.call(colour_ok, "VI-B: every TRAIN_COLORS variant (plain LOD 0, winter/Christmas LOD 1) shares the shape positions/UV2 and splits losslessly%s" % ("" if worst.is_empty() else " (see matrix failures)"))
	print("VI_B_MATRIX ok=%s contact=%s parity=%s colour=%s parity_done=%d parity_expected=%d worst=%s" % [str(matrix_ok), str(contact_ok), str(parity_ok), str(colour_ok), parity_done, parity_expected, worst])


## VI-B cache churn over real template meshes: cycling well over the
## derived-cache limit through looks x dresses x LODs x colours (genuine
## season/technique-style variant turnover) keeps the rigid cache bounded,
## shares parts per source, and always restores the single source mesh.
static func _vi_b_cache_churn_checks(walk_lod, check: Callable) -> void:
	var helper = PersonWalk.new()
	var plain_mat := StandardMaterial3D.new()
	var colours: Array = [Color("cf825b"), Main.TRAIN_COLORS[1]]
	var sources: Array = []
	var seen := {}
	for look in Looks.count():
		var dress_seen := {}
		for d in [0, 1, 2, 3, 4, 5, 6]:
			dress_seen[Outfits.normalize_dress(look, d)] = true
		var dress_list: Array = dress_seen.keys()
		dress_list.sort()
		for dress in dress_list:
			for lod in [0, 1]:
				for colour in colours:
					var entry: Dictionary = walk_lod.mesh("person", colour, lod, look, dress)
					var m: Mesh = entry.mesh
					if not seen.has(m):
						seen[m] = true
						sources.append(m)
		if sources.size() >= 100:
			break
	var churn_ok := sources.size() > PersonWalk.RIGID_CACHE_LIMIT
	var fid := 500
	for src in sources:
		var model := _walk_model(0)
		var part: MeshInstance3D = model.get_child(0)
		part.mesh = src
		part.material_override = plain_mat
		helper.update(_walk_pose(fid, true, 0.0), model, 0.5, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
		var attached: bool = _rigid_pivots_of(model).size() == 2 and helper.is_holder(fid)
		for j in 12:
			helper.update(_walk_pose(fid, false, 0.0), model, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
		if not attached or _rigid_pivots_of(model).size() != 0 or part.mesh != src or helper.has_state(fid):
			churn_ok = false
		model.free()
		fid += 1
	var bounded: bool = helper.rigid_cache_count() <= PersonWalk.RIGID_CACHE_LIMIT
	# A retained source returns the identical parts object with no rebuild;
	# an evicted one rebuilds exactly once and is then shared again.
	var retained: Mesh = sources[sources.size() - 1]
	var builds0: int = helper.rigid_mesh_builds
	var parts_a: Dictionary = helper.rigid_parts_for(retained)
	var builds1: int = helper.rigid_mesh_builds
	var parts_b: Dictionary = helper.rigid_parts_for(retained)
	var shared_ok: bool = not parts_b.is_empty() and parts_b.get("body") == parts_a.get("body") \
		and helper.rigid_mesh_builds == builds1 and builds1 == builds0
	var count_before_release: int = helper.rigid_cache_count()
	var released: bool = helper.release_rigid_source(retained)
	var release_ok: bool = released and helper.rigid_cache_count() == count_before_release - 1
	helper.clear()
	check.call(churn_ok and bounded and shared_ok and release_ok and helper.rigid_cache_count() == 0,
		"VI-B: cycling %d real variant meshes keeps the rigid cache bounded (<=%d), shares parts per source and restores every settled figure to its single mesh" % [
			sources.size(), PersonWalk.RIGID_CACHE_LIMIT])
	print("VI_B_CACHE churn_sources=%d builds=%d retained_shared=%s released=%s" % [
		sources.size(), helper.rigid_mesh_builds, str(shared_ok), str(release_ok)])


static func _walk_checks(view, world, people, tree, check: Callable) -> void:
	var shirt := Color("cf825b")
	check.call(RenderOptions.gameplay().person_walk_request == "auto"
		and RenderOptions.gameplay().animal_walk_request == "auto"
		and RenderOptions.diagnostic(RenderOptions.PROFILE_LEGACY_TABLET).person_walk_request == "off"
		and RenderOptions.diagnostic(RenderOptions.PROFILE_LEGACY_TABLET).animal_walk_request == "off"
		and RenderOptions.diagnostic(RenderOptions.PROFILE_ORIGINAL).person_walk_request == "off"
		and RenderOptions.diagnostic(RenderOptions.PROFILE_BALANCED).animal_walk_request == "off",
		"Game defaults walk on with auto for both families; diagnostic profiles keep it off")
	# This suite's view is fresh from the default game profile here (the
	# checks before _walk_checks never touch the walk requests).
	check.call(view.options.person_walk_request == "auto"
		and view.options.animal_walk_request == "auto",
		"A fresh game view defaults both walk requests to auto")
	# The legacy-path checks below opt back into off explicitly.
	view.options.person_walk_request = "off"
	view.options.animal_walk_request = "off"
	view.sync()
	check.call(RenderOptions.gameplay("Android", "Adreno (TM) 610").person_walk_max_animated == 16
		and RenderOptions.gameplay("Android", "Adreno 610").person_walk_max_animated == 16
		and RenderOptions.gameplay("Android", "PowerVR B-Series BXM-8-256").person_walk_max_animated == 32
		and RenderOptions.gameplay("Android", "Adreno (TM) 620").person_walk_max_animated == 32
		and RenderOptions.gameplay("Windows", "Adreno (TM) 610").person_walk_max_animated == 32
		and RenderOptions.gameplay("Windows", "NVIDIA GeForce RTX 4060").person_walk_max_animated == 32,
		"The gameplay profile walk limit defaults to 16 on Galaxy Tab A7 and 32 elsewhere")
	var explicit_opts = RenderOptions.gameplay("Android", "Adreno (TM) 610")
	explicit_opts.person_walk_max_animated = 8
	explicit_opts.person_walk_request = "rigid"
	explicit_opts.animal_walk_request = "off"
	check.call(explicit_opts.person_walk_max_animated == 8
		and explicit_opts.person_walk_request == "rigid"
		and explicit_opts.animal_walk_request == "off",
		"Explicit limit and technique assignments override the gameplay device defaults")
	check.call(PersonWalk.pick_technique("off", true) == PersonWalk.TECHNIQUE_NONE
		and PersonWalk.pick_technique("rigid", true) == PersonWalk.TECHNIQUE_RIGID
		and PersonWalk.pick_technique("shader", true) == PersonWalk.TECHNIQUE_RIGID
		and PersonWalk.pick_technique("auto", true) == PersonWalk.TECHNIQUE_RIGID
		and PersonWalk.pick_technique("shader", false) == PersonWalk.TECHNIQUE_SHADER
		and PersonWalk.pick_technique("auto", false) == PersonWalk.TECHNIQUE_SHADER
		and PersonWalk.pick_technique("rigid", false) == PersonWalk.TECHNIQUE_RIGID
		and PersonWalk.pick_technique("nonsense", false) == PersonWalk.TECHNIQUE_NONE,
		"pick_technique maps request and capability: shader/auto fall back to rigid on PowerVR, off stays static")
	var rig := PersonWalk.Rig
	check.call(rig.pivot_for(rig.PART_LEG_ZPOS) == Vector3(0.0, 0.145, 0.054)
		and rig.pivot_for(rig.PART_LEG_ZNEG) == Vector3(0.0, 0.145, -0.054)
		and rig.pivot_for(rig.PART_ARM_ZPOS) == Vector3(0.0, 0.30, 0.085)
		and rig.pivot_for(rig.PART_ARM_ZNEG) == Vector3(0.0, 0.30, -0.085)
		and absf(rig.limb_angle(rig.PART_LEG_ZPOS, 1.0) - 0.52) < 0.0001
		and absf(rig.limb_angle(rig.PART_LEG_ZNEG, 1.0) + 0.52) < 0.0001
		and absf(rig.limb_angle(rig.PART_ARM_ZPOS, 1.0) + 0.36) < 0.0001
		and absf(rig.limb_angle(rig.PART_SKIRT_ZPOS, 1.0) - 0.52) < 0.0001,
		"The rig single source carries the hip/shoulder pivots and swing angles of the shader")
	# Off state: the production template, untouched.
	var off_entry: Dictionary = view.model_lod.mesh("person", shirt, 0, 0)
	var off_arrays: Array = off_entry.mesh.surface_get_arrays(0)
	check.call(off_entry.material == view.vertex_material() and off_arrays[Mesh.ARRAY_TEX_UV2] == null,
		"With the walk switch off the person template is the plain vertex material without UV2")
	# On state: a dedicated ModelLOD over the same view, flag restored after.
	# The mesh gains UV2; the template material stays the plain vertex one.
	var walk_lod := ModelLOD.new()
	walk_lod.configure(view)
	view.options.person_walk_request = "shader"
	var on_entry: Dictionary = walk_lod.mesh("person", shirt, 0, 0)
	var on_arrays: Array = on_entry.mesh.surface_get_arrays(0)
	var on_uv2: PackedVector2Array = on_arrays[Mesh.ARRAY_TEX_UV2]
	check.call(on_entry.material == view.vertex_material() and on_uv2.size() == off_arrays[Mesh.ARRAY_VERTEX].size(),
		"With the walk switch on the LOD 0 template keeps the plain material but gains one UV2 per vertex")
	check.call(off_arrays[Mesh.ARRAY_VERTEX].size() == on_arrays[Mesh.ARRAY_VERTEX].size()
		and off_arrays[Mesh.ARRAY_INDEX].size() == on_arrays[Mesh.ARRAY_INDEX].size(),
		"The walk attribute changes neither vertex nor triangle counts")
	var parts := {}
	var foot_weight_ok := false
	var head_clean := true
	for i in on_uv2.size():
		var uv := on_uv2[i]
		parts[int(round(uv.x))] = true
		var p: Vector3 = on_arrays[Mesh.ARRAY_VERTEX][i]
		if p.y < 0.06 and (int(round(uv.x)) == 1 or int(round(uv.x)) == 2) and uv.y > 0.95:
			foot_weight_ok = true
		if p.y > 0.40 and int(round(uv.x)) != 0:
			head_clean = false
	check.call(parts.has(1) and parts.has(2) and parts.has(3) and parts.has(4) and not parts.has(5),
		"Look 0 bakes both legs and both arms into UV2 and no skirt part on the tunic")
	check.call(foot_weight_ok and head_clean, "Feet carry full leg weight and the head carries no walk part")
	# LOD 1 mesh also carries the attribute; LOD 2 stays plain without it.
	var lod1_entry: Dictionary = walk_lod.mesh("person", shirt, 1, 0)
	check.call(lod1_entry.material == view.vertex_material()
		and lod1_entry.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] != null,
		"LOD 1 carries the walk attribute with the plain template material")
	var lod2_entry: Dictionary = walk_lod.mesh("person", shirt, 2, 0)
	check.call(lod2_entry.material == view.vertex_material()
		and lod2_entry.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] == null,
		"LOD 2 has no walk attribute and keeps the plain vertex material")
	# The dress look gives the skirt hem its own smaller side-split weights.
	var dress_entry: Dictionary = walk_lod.mesh("person", shirt, 0, 2)
	var dress_arrays: Array = dress_entry.mesh.surface_get_arrays(0)
	var dress_uv2: PackedVector2Array = dress_arrays[Mesh.ARRAY_TEX_UV2]
	var skirt_ok := false
	for i in dress_uv2.size():
		var uv := dress_uv2[i]
		var p: Vector3 = dress_arrays[Mesh.ARRAY_VERTEX][i]
		if (int(round(uv.x)) == 5 or int(round(uv.x)) == 6) and p.y < 0.16 and uv.y > 0.1 and uv.y <= 0.45:
			skirt_ok = true
	check.call(skirt_ok, "The dress look bakes a smaller side-split skirt weight at the hem")
	# Shape cache: the walk arrays are the only growth, and the diagnostic
	# byte count includes UV2 in variants as well as shapes.
	var off_shape = _shape_of(view.model_lod, 0, 0)
	var on_shape = _shape_of(walk_lod, 0, 0)
	check.call(off_shape != null and on_shape != null and off_shape.walk.is_empty()
		and on_shape.walk.size() == on_shape.vertices.size()
		and on_shape.bytes() == off_shape.bytes() + on_shape.walk.size() * 8,
		"The cached shape grows only by the UV2 walk array (8 bytes per vertex)")
	check.call(ModelLOD.mesh_bytes(on_entry.mesh) == ModelLOD.mesh_bytes(off_entry.mesh) + on_uv2.size() * 8,
		"person_cache_bytes accounting includes the UV2 walk array in variants")
	# VI-B matrix over the real templates (replaces the VI-A2 pilot-only
	# split checks): every look x normalized dress x LOD splits losslessly,
	# stays in budget, keeps part membership/sides clean, keeps ground
	# contact in both techniques at sampled swings, and agrees between
	# shader and rigid poses at full-weight leg vertices. Colour variants
	# of one shape share positions and UV2 exactly.
	_vi_b_matrix_checks(walk_lod, check)
	_vi_b_cache_churn_checks(walk_lod, check)
	# Rigid mode bakes the same UV2 template (the split reads it), still
	# with the plain template material.
	view.options.person_walk_request = "rigid"
	var rigid_entry: Dictionary = walk_lod.mesh("person", shirt, 0, 0)
	check.call(rigid_entry.material == view.vertex_material()
		and rigid_entry.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] != null
		and view._walk_mode_effective() == "rigid",
		"Rigid mode bakes UV2 like the shader mode")
	view.options.person_walk_request = "off"
	var toggled_entry: Dictionary = walk_lod.mesh("person", shirt, 0, 0)
	check.call(toggled_entry.material == view.vertex_material()
		and toggled_entry.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] == null,
		"Switching the walk pilot off rebuilds the plain template")
	_walk_helper_checks(check)
	_rigid_helper_checks(check)
	await _walk_integration_checks(view, world, people, tree, check)
	await _rigid_integration_checks(view, world, people, tree, check)


static func _shape_of(lod_cache, look: int, lod: int):
	for key in lod_cache.shapes.keys():
		if key[0] == look and key[1] == lod:
			return lod_cache.shapes[key]
	return null


static func _walk_pose(id: int, walking: bool, phase: float) -> WorldState.PayloadPose:
	var pose := WorldState.PayloadPose.new()
	pose.id = id
	pose.kind = "person"
	pose.transform = Transform2D(0.0, Vector2.ZERO)
	pose.walking = walking
	pose.walk_phase = phase
	# The helper derives its swing from the travelled distance at the 3D
	# stride; keep the fixture's distance consistent with its phase.
	pose.walk_distance = phase * PersonWalk.STRIDE_3D
	return pose


static func _walk_model(lod: int) -> Node3D:
	var model := Node3D.new()
	var part := MeshInstance3D.new()
	model.add_child(part)
	model.set_meta("lod_level", lod)
	return model


## The live payload mesh part, or null while the sim briefly has no pose for
## the figure (payload pending a rebuild between syncs).
static func _payload_part(view, pid: int) -> MeshInstance3D:
	var node: Node3D = view.payloads.get(pid)
	if node == null or node.get_child_count() == 0:
		return null
	return node.get_child(0) as MeshInstance3D


static func _walk_helper_checks(check: Callable) -> void:
	var helper = PersonWalk.new()
	var walk_mat := ShaderMaterial.new()
	var plain_mat := StandardMaterial3D.new()
	var model := _walk_model(0)
	var part: MeshInstance3D = model.get_child(0)
	# The swing follows the DTO phase: extremes at phase 0/1, legs passing
	# (swing 0) at 0.5/1.5 where the body bob peaks.
	check.call(absf(PersonWalk.swing_for(0.0, 0.8) - 0.8) < 0.0001
		and absf(PersonWalk.swing_for(0.5, 0.8)) < 0.0001
		and absf(PersonWalk.swing_for(1.0, 0.8) + 0.8) < 0.0001
		and absf(PersonWalk.swing_for(1.5, 0.8)) < 0.0001,
		"The swing is extreme at phase 0/1 and zero while the legs pass at 0.5/1.5")
	check.call(PersonWalk.WALK_HOP_HEIGHT == Main.Cargo.WALK_HOP_HEIGHT
		and PersonWalk.body_drop(0.0) == 0.0
		and PersonWalk.body_drop(1.0) < 0.0 and PersonWalk.body_drop(1.0) > -0.02,
		"The walk hop constant mirrors cargo and the toe-off body shift vanishes at neutral swing")
	# Standing with no state: nothing is created, applied or written.
	helper.update(_walk_pose(1, false, 0.3), model, 0.05, true, walk_mat, plain_mat)
	check.call(helper.state_count() == 0 and helper.slot_count() == 0 and helper.param_writes == 0
		and part.material_override == null,
		"A standing figure creates no helper state, slot or parameter write")
	# Walking: material lands, swing follows DTO phase and ramped strength.
	helper.update(_walk_pose(1, true, 0.0), model, 0.05, true, walk_mat, plain_mat)
	helper.update(_walk_pose(1, true, 0.25), model, 0.05, true, walk_mat, plain_mat)
	helper.update(_walk_pose(1, true, 0.25), model, 0.2, true, walk_mat, plain_mat)
	var strength1: float = helper.strength_of(1)
	check.call(part.material_override == walk_mat and helper.slot_count() == 1
		and absf(float(part.get_instance_shader_parameter("walk_swing")) - PersonWalk.swing_for(0.25, strength1, "cubic")) < 0.001,
		"Walking applies the walk material and sends the DTO-phase swing (default cubic profile)")
	# At the passing phases (0.5/1.5) the swing is zero however much wall
	# time passes with the DTO phase held there; strength still saturates.
	for i in 8:
		helper.update(_walk_pose(1, true, 0.5), model, 0.05, true, walk_mat, plain_mat)
	var swing_late = part.get_instance_shader_parameter("walk_swing")
	helper.update(_walk_pose(1, true, 1.5), model, 0.05, true, walk_mat, plain_mat)
	var swing_other = part.get_instance_shader_parameter("walk_swing")
	check.call(absf(float(swing_late)) < 0.001 and absf(float(swing_other)) < 0.001
		and helper.strength_of(1) > 0.95,
		"At the passing phases the swing stays zero however much time passes")
	# Stopping: the ramp-down writes approach zero, then at exact zero the
	# mesh instance is replaced by a fresh plain one (its 16-slot uniform
	# block is freed by destroying it), with layers and child index kept.
	var pose_now := _walk_pose(1, true, 0.1)
	helper.update(pose_now, model, 0.05, true, walk_mat, plain_mat)
	part.layers = 3 | (1 << 19)
	# A wish-bubble-like sibling behind the mesh: the settle swap must put
	# the fresh mesh back at index 0, not at the end (regression: add_child
	# alone landed behind the bubble and get_child(0) found the sprite).
	var bubble := Sprite3D.new()
	model.add_child(bubble)
	var writes_before_stop: int = helper.param_writes
	for i in 12:
		helper.update(_walk_pose(1, false, 0.1), model, 0.05, true, walk_mat, plain_mat)
	var settled_part: MeshInstance3D = model.get_child(0)
	var settled_swing = settled_part.get_instance_shader_parameter("walk_swing")
	check.call(settled_part != part and not is_instance_valid(part)
		and settled_part.material_override == plain_mat
		and (settled_swing == null or float(settled_swing) == 0.0)
		and settled_part.layers == (3 | (1 << 19))
		and model.get_child_count() == 2 and model.get_child(0) == settled_part and model.get_child(1) == bubble
		and helper.param_writes > writes_before_stop
		and not helper.has_state(1) and helper.slot_count() == 0,
		"Settling swaps in a fresh plain instance (layers kept, old destroyed) and releases the slot")
	helper.forget(1)
	check.call(helper.slot_count() == 0, "Forgetting a settled figure stays slot-free")
	# LOD 2 and hidden-over-cap verdicts never apply the material.
	var far_model := _walk_model(2)
	helper.update(_walk_pose(2, true, 0.0), far_model, 0.1, true, walk_mat, plain_mat)
	var far_part: MeshInstance3D = far_model.get_child(0)
	check.call(far_part.material_override == null and helper.has_state(2),
		"At LOD 2 the figure walks without the walk material")
	far_model.set_meta("lod_level", 0)
	helper.update(_walk_pose(2, true, 0.0), far_model, 0.0, true, walk_mat, plain_mat)
	check.call(far_part.material_override == walk_mat,
		"Back below LOD 2 the walk material lands at once with the DTO swing")
	var hidden_model := _walk_model(0)
	helper.update(_walk_pose(3, true, 0.0), hidden_model, 0.1, false, walk_mat, plain_mat)
	var hidden_part: MeshInstance3D = hidden_model.get_child(0)
	check.call(hidden_part.material_override == null and helper.strength_of(3) > 0.0,
		"Over-cap or hidden figures ramp strength but take no walk material")
	# Eviction decay and the diagnostics split (D1): a loser verdict on a
	# holder fades its strength while keeping the material and the slot,
	# then swaps plain at exact zero. A LOD template overwrite in between
	# counts as a restore on the same instance, not a new holder, and the
	# rendered strength follows the material really on the instance.
	var ev_model := _walk_model(0)
	var ev_part: MeshInstance3D = ev_model.get_child(0)
	var ev_slots0: int = helper.slot_count()
	helper.update(_walk_pose(4, true, 0.0), ev_model, 0.5, true, walk_mat, plain_mat)
	var holders0: int = helper.new_holders
	var restores0: int = helper.material_restores
	var destroyed0: int = helper.destroyed_instances
	ev_part.material_override = plain_mat
	var rendered_plain: float = helper.rendered_strength(4, ev_model)
	helper.update(_walk_pose(4, true, 0.25), ev_model, 0.05, true, walk_mat, plain_mat)
	var rendered_walk: float = helper.rendered_strength(4, ev_model)
	helper.update(_walk_pose(4, true, 0.25), ev_model, 0.05, false, walk_mat, plain_mat)
	var ev_strength: float = helper.strength_of(4)
	var ev_still: bool = ev_part.material_override == walk_mat and helper.is_holder(4) and helper.is_decaying(4)
	for i in 10:
		helper.update(_walk_pose(4, true, 0.25), ev_model, 0.05, false, walk_mat, plain_mat)
	var ev_fresh: MeshInstance3D = ev_model.get_child(0)
	# The fade erased the state at zero; walking loser updates recreate a
	# tracking state, so settle it with standing updates before checking.
	# (Float residue can leave the strength a hair above zero for one
	# extra update; eight steps always reach the exact settle.)
	for i in 8:
		helper.update(_walk_pose(4, false, 0.25), ev_model, 0.05, false, walk_mat, plain_mat)
	check.call(rendered_plain == 0.0 and rendered_walk > 0.0
		and helper.new_holders == holders0 and helper.material_restores == restores0 + 1
		and ev_still and ev_strength < rendered_walk
		and ev_fresh != ev_part and not is_instance_valid(ev_part)
		and ev_fresh.material_override == plain_mat
		and helper.destroyed_instances == destroyed0 + 1 and helper.slot_releases == helper.destroyed_instances
		and not helper.has_state(4) and helper.slot_count() == ev_slots0,
		"An evicted holder decays on its material, template overwrites count as restores, and the fade frees the slot")
	ev_model.free()
	# No lifetime cap: far more distinct figures than could ever hold
	# slots at once walk one after another; each settle swaps in a fresh
	# instance and returns the holder count to zero (the RenderingServer
	# error side of this is covered by the windowed probe).
	var sequence_models: Array = []
	var sequence_ok := true
	var holders_before: int = helper.slot_count()
	for i in 80:
		var m := _walk_model(0)
		sequence_models.append(m)
		var first_part: MeshInstance3D = m.get_child(0)
		helper.update(_walk_pose(100 + i, true, 0.0), m, 0.5, true, walk_mat, plain_mat)
		var walked_part: MeshInstance3D = m.get_child(0)
		var was_walk: bool = walked_part.material_override == walk_mat
		helper.update(_walk_pose(100 + i, false, 0.0), m, 0.5, true, walk_mat, plain_mat)
		var swapped_part: MeshInstance3D = m.get_child(0)
		if walked_part != first_part or not was_walk \
				or swapped_part == first_part or is_instance_valid(first_part) \
				or swapped_part.material_override != plain_mat \
				or helper.has_state(100 + i) or helper.slot_count() != holders_before:
			sequence_ok = false
			break
	check.call(sequence_ok,
		"80 distinct figures walk and settle one after another, each freeing its slot by instance swap")
	# Cleanup of every node this helper test created.
	helper.clear()
	check.call(helper.state_count() == 0 and helper.slot_count() == 0,
		"Clearing removes all walk state and holders")
	model.free()
	far_model.free()
	hidden_model.free()
	for m in sequence_models:
		m.free()


## Live-WorldView scenario: toggle-on recreation, walk/stop material
## lifecycle, LOD drop and re-apply at assignment, hop and place-settle
## exclusion, the simultaneous cap with nearest-wins, removal slot release,
## the fixed-LOD still path, and the generation reset. Restores the view to
## the default off state for the checks that follow in `run()`.
## Synthetic five-triangle source for the rigid split: pure body, pure
## legs, a majority-leg triangle (1,1,0) and a mixed triangle (1,2,0).
## Expected buckets: body 2 (pure + mixed), leg z+ 2, leg z- 1.
static func _rigid_test_mesh(with_uv2 := true) -> ArrayMesh:
	var verts := PackedVector3Array([
		Vector3(-0.05, 0.30, 0.0), Vector3(0.05, 0.30, 0.0), Vector3(0.0, 0.20, 0.0),
		Vector3(0.02, 0.16, 0.02), Vector3(-0.02, 0.16, -0.02), Vector3(0.0, 0.12, 0.0),
		Vector3(0.0, 0.14, 0.054), Vector3(0.03, 0.05, 0.054), Vector3(-0.01, 0.0, 0.054),
		Vector3(0.01, 0.12, 0.054), Vector3(0.04, 0.03, 0.054), Vector3(0.0, 0.10, 0.01),
		Vector3(0.0, 0.14, -0.054), Vector3(0.03, 0.05, -0.054), Vector3(-0.01, 0.0, -0.054)])
	var codes := [0, 0, 0, 1, 2, 0, 1, 1, 1, 1, 1, 0, 2, 2, 2]
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in verts.size():
		uvs.append(Vector2(codes[i], 1.0))
		norms.append(Vector3.UP)
		cols.append(Color.WHITE)
		idx.append(i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	if with_uv2:
		arrays[Mesh.ARRAY_TEX_UV2] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _tri_count_of(mesh: Mesh) -> int:
	if mesh == null:
		return -1
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3


## Rigid leg pivot nodes directly under a model, in child order.
static func _rigid_pivots_of(model: Node3D) -> Array:
	var pivots: Array = []
	for child in model.get_children():
		if child.has_meta("rigid_leg"):
			pivots.append(child)
	return pivots


## VI-A2 unit checks over the rigid application path: shared strength and
## slot logic, split buckets, pivot transforms (same maths as the shader),
## submesh sharing and reuse, LOD overwrite recovery, settle back to one
## mesh, and the no-UV2 static fallback.
static func _rigid_helper_checks(check: Callable) -> void:
	var helper = PersonWalk.new()
	var plain_mat := StandardMaterial3D.new()
	var src := _rigid_test_mesh(true)
	var split: Dictionary = PersonWalk.split_rigid_mesh(src)
	check.call(not split.is_empty()
		and _tri_count_of(split.get("body")) == 2
		and _tri_count_of(split.get("leg_pos")) == 2
		and _tri_count_of(split.get("leg_neg")) == 1,
		"The rigid split buckets triangles by majority leg code (mixed goes to the body)")
	var model := _walk_model(0)
	var part: MeshInstance3D = model.get_child(0)
	part.mesh = src
	part.material_override = plain_mat
	var bubble := Sprite3D.new()
	model.add_child(bubble)
	# Walking rigid at phase 0: full swing once the ramp saturates.
	helper.update(_walk_pose(21, true, 0.0), model, 0.5, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	var pivots := _rigid_pivots_of(model)
	var leg_pos: MeshInstance3D = pivots[0].get_child(0) if pivots.size() == 2 else null
	var leg_neg: MeshInstance3D = pivots[1].get_child(0) if pivots.size() == 2 else null
	check.call(pivots.size() == 2 and model.get_child(0) == part and model.get_child(1) == bubble
		and _tri_count_of(part.mesh) == 2
		and leg_pos != null and _tri_count_of(leg_pos.mesh) == 2
		and leg_neg != null and _tri_count_of(leg_neg.mesh) == 1
		and part.material_override == plain_mat
		and helper.is_holder(21) and helper.rendered_strength(21, model) > 0.9,
		"Rigid walking splits the figure into body (child 0) plus two leg pivots behind the bubble")
	check.call(leg_pos != null and absf(pivots[0].rotation.z - PersonWalk.LEG_AMPLITUDE) < 0.001
		and absf(pivots[1].rotation.z + PersonWalk.LEG_AMPLITUDE) < 0.001
		and absf(part.position.y + PersonWalk.body_drop(1.0)) < 0.0001
		and absf(pivots[0].position.y - PersonWalk.HIP_HEIGHT + PersonWalk.body_drop(1.0)) < 0.0001,
		"Rigid pivots counter-rotate about the hips and the body takes the shader drop")
	# Sharing: a second figure with the same source mesh reuses the exact
	# submesh objects; neither builds new meshes over later frames.
	var model2 := _walk_model(0)
	var part2: MeshInstance3D = model2.get_child(0)
	part2.mesh = src
	part2.material_override = plain_mat
	helper.update(_walk_pose(22, true, 0.0), model2, 0.5, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	var pivots2 := _rigid_pivots_of(model2)
	var builds0: int = helper.rigid_mesh_builds
	var leg_pos2: Mesh = (pivots2[0].get_child(0) as MeshInstance3D).mesh if pivots2.size() == 2 else null
	var body2: Mesh = part2.mesh
	# Both leg meshes (and the body) captured BEFORE the pose changes below,
	# so the identity check after the swing compares against pre-pose objects.
	var leg_pos_before: Mesh = leg_pos.mesh if leg_pos != null else null
	var leg_neg_before: Mesh = leg_neg.mesh if leg_neg != null else null
	var body_before: Mesh = part.mesh
	for i in 6:
		helper.update(_walk_pose(21, true, 0.25), model, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
		helper.update(_walk_pose(22, true, 0.25), model2, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(leg_pos != null and leg_pos2 == leg_pos.mesh and body2 == part.mesh
		and helper.rigid_mesh_builds == builds0 and helper.rigid_cache_count() == 1
		and helper.rigid_writes > 0,
		"Two instances share the same submesh objects and no mesh is rebuilt between frames")
	# Identity through a pose change: the same pivot nodes and leg mesh
	# objects carry the new swing (phase 0 -> 0.25), only rotations move.
	var pivots_now := _rigid_pivots_of(model)
	var swing_quarter: float = PersonWalk.LEG_AMPLITUDE * PersonWalk.swing_for(0.25, 1.0, "cubic")
	check.call(pivots_now.size() == 2 and pivots_now[0] == pivots[0] and pivots_now[1] == pivots[1]
		and (pivots_now[0].get_child(0) as MeshInstance3D).mesh == leg_pos_before
		and (pivots_now[1].get_child(0) as MeshInstance3D).mesh == leg_neg_before
		and part.mesh == body_before
		and absf(pivots_now[0].rotation.z - swing_quarter) < 0.001
		and absf(pivots_now[1].rotation.z + swing_quarter) < 0.001,
		"Both leg identities survive a pose change; only the pivot rotations move")
	# A LOD template swap overwrites the body mesh under the pivots: the
	# rendered strength drops to zero until the next update re-splits.
	part.mesh = src
	var overwritten: float = helper.rendered_strength(21, model)
	var restores0: int = helper.material_restores
	helper.update(_walk_pose(21, true, 0.25), model, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(overwritten == 0.0 and _rigid_pivots_of(model).size() == 2
		and helper.rendered_strength(21, model) > 0.0
		and helper.material_restores == restores0 + 1 and helper.rigid_mesh_builds == builds0,
		"A template overwrite un-renders the rigid pose and the next update re-applies from cache")
	# Settle: pivots go, the single source mesh and plain material return
	# on the very same instance (no swap needed without uniform slots).
	for i in 12:
		helper.update(_walk_pose(21, false, 0.25), model, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(model.get_child_count() == 2 and model.get_child(0) == part
		and model.get_child(1) == bubble and part.mesh == src
		and part.material_override == plain_mat and absf(part.position.y) < 0.0001
		and not helper.has_state(21),
		"Settling restores one mesh on the same instance and removes the pivots")
	# LOD 2: no parts while far, parts back below LOD 2 (strength tracked).
	var far_model := _walk_model(2)
	var far_part: MeshInstance3D = far_model.get_child(0)
	far_part.mesh = src
	helper.update(_walk_pose(23, true, 0.0), far_model, 0.5, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	var far_plain: bool = far_model.get_child_count() == 1 and not helper.is_holder(23)
	far_model.set_meta("lod_level", 0)
	helper.update(_walk_pose(23, true, 0.0), far_model, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(far_plain and _rigid_pivots_of(far_model).size() == 2 and helper.is_holder(23),
		"At LOD 2 the rigid figure stays one plain mesh; parts return below LOD 2")
	# No UV2 attribute: the mesh cannot split, the figure stays static.
	var plain_model := _walk_model(0)
	var plain_part: MeshInstance3D = plain_model.get_child(0)
	plain_part.mesh = _rigid_test_mesh(false)
	helper.update(_walk_pose(24, true, 0.0), plain_model, 0.5, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(_rigid_pivots_of(plain_model).is_empty() and not helper.is_holder(24)
		and plain_part.mesh != null,
		"Without UV2 the rigid path leaves the figure on its single static mesh")
	# Teardown destroy on the shader path frees the instance directly:
	# no replacement plain instance is allocated for the dying model.
	var destroy_model := _walk_model(0)
	var destroy_part: MeshInstance3D = destroy_model.get_child(0)
	destroy_part.mesh = src
	helper.update(_walk_pose(26, true, 0.0), destroy_model, 0.5, true, ShaderMaterial.new(), plain_mat)
	var destroyed0: int = helper.destroyed_instances
	helper.destroy_held_instance(26, destroy_model)
	check.call(not is_instance_valid(destroy_part) and destroy_model.get_child_count() == 0
		and helper.destroyed_instances == destroyed0 + 1 and not helper.is_holder(26),
		"Shader teardown destroys the walk instance directly without allocating a replacement")
	destroy_model.free()
	# Cache eviction must never strand the live holder (model2, id 22):
	# flood the bounded derived cache with >64 sequentially used sources
	# while model2 keeps walking on the original one.
	for i in 72:
		var flood_model := _walk_model(0)
		var flood_part: MeshInstance3D = flood_model.get_child(0)
		flood_part.mesh = _rigid_test_mesh(true)
		var fid := 100 + i
		helper.update(_walk_pose(fid, true, 0.0), flood_model, 0.5, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
		for j in 12:
			helper.update(_walk_pose(fid, false, 0.0), flood_model, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
		flood_model.free()
	helper.update(_walk_pose(22, true, 0.5), model2, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	var pivots_after_flood := _rigid_pivots_of(model2)
	check.call(helper.rigid_cached_sources().has(src)
		and helper.rigid_cache_count() <= PersonWalk.RIGID_CACHE_LIMIT + 1
		and pivots_after_flood.size() == 2
		and (pivots_after_flood[0].get_child(0) as MeshInstance3D).mesh == leg_pos2
		and part2.mesh == body2 and helper.rendered_strength(22, model2) > 0.0,
		"Fifty-plus other sources cannot evict the live holder's parts out from under it")
	check.call(not helper.release_rigid_source(src),
		"A source a live figure draws from stays pinned against explicit release")
	for i in 12:
		helper.update(_walk_pose(22, false, 0.5), model2, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(model2.get_child_count() == 1 and part2.mesh == src and not helper.has_state(22),
		"After the flood the holder still settles back to its single original mesh")
	for i in 12:
		helper.update(_walk_pose(23, false, 0.0), far_model, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	check.call(not helper.rigid_cached_sources().has(src),
		"After the last of two holders detaches, the deferred release completes on its own (no manual call)")
	# Mode switch on a live holder: shader first, then rigid replaces it.
	var switch_model := _walk_model(0)
	var switch_part: MeshInstance3D = switch_model.get_child(0)
	switch_part.mesh = src
	var walk_mat := ShaderMaterial.new()
	helper.update(_walk_pose(25, true, 0.0), switch_model, 0.5, true, walk_mat, plain_mat)
	var was_shader: bool = switch_part.material_override == walk_mat
	helper.update(_walk_pose(25, true, 0.0), switch_model, 0.05, true, null, plain_mat, false, PersonWalk.TECHNIQUE_RIGID)
	var switch_now: MeshInstance3D = switch_model.get_child(0)
	check.call(was_shader and switch_now.material_override == plain_mat
		and _rigid_pivots_of(switch_model).size() == 2
		and helper.rendered_strength(25, switch_model) > 0.0,
		"Switching a live holder from shader to rigid replaces the application")
	helper.clear()
	check.call(helper.rigid_cache_count() == 0 and helper.state_count() == 0,
		"Clearing drops rigid state and the submesh cache")
	model.free()
	model2.free()
	far_model.free()
	plain_model.free()
	switch_model.free()


## Lowest deformed mesh point in world Y, replicating the walk vertex
## shader (part rotation about the pivots plus the whole-body drop) over
## the real mesh arrays and the instance's actual global transform.
static func _contact_min_y(part: MeshInstance3D, arrays: Array, swing: float) -> float:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var xf := part.global_transform
	var drop: float = PersonWalk.body_drop(swing)
	var best := INF
	for i in verts.size():
		var v: Vector3 = verts[i]
		var part_id := uv2s[i].x
		var w := clampf(uv2s[i].y, 0.0, 1.0)
		if w >= 0.0015 and part_id >= 0.5 and swing != 0.0:
			var angle := 0.0
			var pivot := Vector3.ZERO
			if part_id < 1.5:
				angle = PersonWalk.LEG_AMPLITUDE * swing
				pivot = Vector3(0.0, PersonWalk.HIP_HEIGHT, 0.054)
			elif part_id < 2.5:
				angle = -PersonWalk.LEG_AMPLITUDE * swing
				pivot = Vector3(0.0, PersonWalk.HIP_HEIGHT, -0.054)
			elif part_id < 3.5:
				angle = -0.36 * swing
				pivot = Vector3(0.0, 0.30, 0.085)
			elif part_id < 4.5:
				angle = 0.36 * swing
				pivot = Vector3(0.0, 0.30, -0.085)
			elif part_id < 5.5:
				angle = PersonWalk.LEG_AMPLITUDE * swing
				pivot = Vector3(0.0, PersonWalk.HIP_HEIGHT, 0.054)
			else:
				angle = -PersonWalk.LEG_AMPLITUDE * swing
				pivot = Vector3(0.0, PersonWalk.HIP_HEIGHT, -0.054)
			var a := angle * w
			var rel := v - pivot
			var c := cos(a)
			var s := sin(a)
			v = pivot + Vector3(rel.x * c - rel.y * s, rel.x * s + rel.y * c, rel.z)
		v.y -= drop
		best = minf(best, (xf * v).y)
	return best


## Live payload figures of `items` currently carrying the walk material.
static func _count_walk_materials(view, items: Array) -> int:
	var count := 0
	for item in items:
		var enode: Node3D = view.payloads.get(item.get_instance_id())
		if enode != null and (enode.get_child(0) as MeshInstance3D).material_override == view.person_walk_material():
			count += 1
	return count


static func _walk_integration_checks(view, world, people, tree, check: Callable) -> void:
	var person: Main.Cargo = people[0]
	var pid: int = person.get_instance_id()
	# Runtime toggle ON recreates the live person model (like a style change).
	var before_node: Node3D = view.payloads.get(pid)
	view.options.person_walk_request = "shader"
	view.sync()
	view.sync()
	var after_node: Node3D = view.payloads.get(pid)
	check.call(after_node != null and after_node != before_node,
		"Toggling the walk switch on at runtime recreates the person model")
	# The factory enforces the device gate itself (VLACKY-5): with an empty
	# cache and the workaround flag forced on, a plain call creates nothing
	# at all. The PowerVR variant (alpha-scissor selection + mix deform,
	# the same flag `vertex_material()` checks) is reachable only through
	# the explicit force parameter used by desktop capture tooling.
	var compat_before: bool = view.shadow_compatibility
	view.get("_person_walk_materials").clear()
	view.shadow_compatibility = true
	var blocked_walk = view.person_walk_material()
	check.call(blocked_walk == null and view.get("_person_walk_materials").is_empty(),
		"The walk material factory creates nothing on a workaround device")
	var powervr_walk: ShaderMaterial = view.person_walk_material(true)
	var powervr_code: String = powervr_walk.shader.code
	view.shadow_compatibility = compat_before
	var plain_walk: ShaderMaterial = view.person_walk_material()
	check.call(powervr_code.contains("ALPHA = 1.0;") and powervr_code.contains("ALPHA_SCISSOR_THRESHOLD = 0.0;")
		and powervr_code.contains("float leg = leg_angle * w;")
		and not powervr_code.contains("%DEFORM%")
		and not plain_walk.shader.code.contains("ALPHA_SCISSOR_THRESHOLD"),
		"The forced PowerVR walk variant carries the alpha-scissor selection and mix deform")
	check.call(plain_walk.shader.code.contains("FOOT_TOE_LEVER = 0.067")
		and not plain_walk.shader.code.contains("%TOE_X%")
		and not plain_walk.shader.code.contains("%LEG_AMP%")
		and not plain_walk.shader.code.contains("%HIP_H%")
		and not plain_walk.shader.code.contains("%ARM_AMP%")
		and not plain_walk.shader.code.contains("%HIP_PIVOT_ZPOS%")
		and not plain_walk.shader.code.contains("%SHOULDER_PIVOT_ZNEG%")
		and plain_walk.shader.code.contains(View._glsl_vec3(PersonWalk.Rig.HIP_PIVOT_ZPOS))
		and plain_walk.shader.code.contains(View._glsl_vec3(PersonWalk.Rig.SHOULDER_PIVOT_ZNEG))
		and plain_walk.shader.code.contains("ARM_AMPLITUDE = 0.36"),
		"The walk shader carries the substituted rig pivot and ground-contact constants")
	# Device safety gate (VLACKY-5): with the shadow-workaround flag forced
	# on and no device-verified walk shader variant, a shader request
	# falls back to the rigid parts technique (no shader is created).
	view.shadow_compatibility = true
	view.options.person_walk_request = "shader"
	var fb_cache_size: int = view.get("_person_walk_materials").size()
	view.sync()
	view.sync()
	var fb_part: MeshInstance3D = _payload_part(view, pid)
	check.call(view._walk_technique() == PersonWalk.TECHNIQUE_RIGID
		and view._walk_mode_effective() == "rigid"
		and fb_part != null and fb_part.material_override == view.vertex_material(),
		"On a PowerVR-workaround device without a verified variant a shader request falls back to rigid parts")
	check.call(view.get("_person_walk_materials").size() == fb_cache_size,
		"On a workaround device the fallback does not even create a further walk shader material")
	view.shadow_compatibility = compat_before
	# Restoring flips the effective switch back on, which recreates the
	# person models (fresh ones start at LOD 2 until a LOD pass assigns
	# them, as the game's per-frame pass does); settle that here so the
	# camera-close section below sees the LOD 0 it positions for.
	view.sync()
	view.model_lod.update(720.0, true)
	view.sync()
	# Camera close so the figure sits in LOD 0/1 for the whole scenario.
	var model: Node3D = view.payloads[pid]
	view.camera.global_position = model.global_position + Vector3(0.0, 0.6, 2.4)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	# Standing ground clearance is exactly the surface lift (model lowest
	# point sits on its origin); the animated path must not change it.
	var stand_clearance := -1.0
	var stand_part: MeshInstance3D = _payload_part(view, pid)
	var stand_pose = view.get("_live_payload_poses").get(pid)
	if stand_part != null and stand_pose != null:
		var stand_arrays: Array = stand_part.mesh.surface_get_arrays(0)
		if stand_arrays[Mesh.ARRAY_TEX_UV2] != null:
			stand_clearance = _contact_min_y(stand_part, stand_arrays, 0.0) - stand_pose.height
	check.call(absf(stand_clearance - 0.04) <= 0.006,
		"Standing clearance is the unchanged ground lift")
	# Walk: the walk material lands on the instance while walking.
	var target0: Vector2 = person.position + Vector2(260, 0)
	person.walk_to(target0, person.position.distance_to(target0) / 70.0)
	var walked := false
	var deadline := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var inst: MeshInstance3D = _payload_part(view, pid)
		if inst != null and inst.material_override == view.person_walk_material():
			walked = true
			break
	check.call(walked, "A walking figure carries the walk material in the live view")
	# Ground contact through the gait at full strength: the lowest foot
	# point touches at stride extremes and at the passing point, and the
	# ramps never penetrate the surface.
	var contact_part: MeshInstance3D = _payload_part(view, pid)
	var contact_arrays: Array = contact_part.mesh.surface_get_arrays(0) if contact_part != null else []
	var extreme_max := -1.0
	var passing_max := -1.0
	var contact_min := 1.0
	var extreme_n := 0
	var passing_n := 0
	deadline = Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline and (extreme_n < 3 or passing_n < 3):
		await tree.process_frame
		view.sync()
		var cpart: MeshInstance3D = _payload_part(view, pid)
		var cpose = view.get("_live_payload_poses").get(pid)
		if cpart == null or cpose == null or contact_arrays.is_empty():
			continue
		var swing_v = cpart.get_instance_shader_parameter("walk_swing")
		var swing_f: float = float(swing_v) if swing_v != null else 0.0
		var strength_now: float = view._walk_helper().strength_of(pid)
		var clearance: float = _contact_min_y(cpart, contact_arrays, swing_f) - cpose.height
		if strength_now > 0.5:
			contact_min = minf(contact_min, clearance)
		if strength_now > 0.9 and absf(swing_f) > 0.9:
			extreme_max = maxf(extreme_max, clearance)
			extreme_n += 1
		elif strength_now > 0.9 and absf(swing_f) < 0.15:
			passing_max = maxf(passing_max, clearance)
			passing_n += 1
	check.call(extreme_n > 0 and passing_n > 0 and extreme_max <= 0.012 and passing_max <= 0.012 and contact_min >= -0.006,
		"At full walk strength a foot touches at extremes and passing without penetrating")
	# LOD drop mid-walk: assignment-time hook drops and re-applies materials
	# (dropping swaps in a fresh plain instance, so always re-fetch child 0).
	model = view.payloads[pid]
	view.camera.global_position = model.global_position + Vector3(0.0, 1.0, 40.0)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	var lod2_part: MeshInstance3D = model.get_child(0)
	check.call(int(model.get_meta("lod_level", 0)) == 2 and lod2_part.material_override == view.vertex_material(),
		"At LOD 2 mid-walk the plain material is restored at assignment")
	# Same-frame height (D2): the very frame of the LOD 1->2 switch already
	# stands at the full ground lift with the plain material - the height
	# correction is reconciled in the same pass that drops the material,
	# not one sync later.
	var lod2_now: MeshInstance3D = _payload_part(view, pid)
	var lod2_pose_now = view.get("_live_payload_poses").get(pid)
	var lod2_clear_now := -1.0
	if lod2_now != null and lod2_pose_now != null and not contact_arrays.is_empty():
		lod2_clear_now = _contact_min_y(lod2_now, contact_arrays, 0.0) - lod2_pose_now.height
	check.call(lod2_clear_now >= 0.034 and lod2_clear_now <= 0.09,
		"At the LOD 1-2 switch frame itself the height is already restored with the plain material")
	# Height regression (D1): at LOD 2 the plain static model must stand
	# at the full ground lift through the whole gait — never sunk by a
	# compensation for walk material it no longer carries (that left it
	# up to 4 cm low whenever the bob bottomed out), never penetrating.
	var lod2_min := INF
	var lod2_max := -1.0
	for i in 30:
		await tree.process_frame
		view.sync()
		var lpart: MeshInstance3D = _payload_part(view, pid)
		var lpose = view.get("_live_payload_poses").get(pid)
		if lpart == null or lpose == null or contact_arrays.is_empty() or int(model.get_meta("lod_level", 0)) != 2:
			continue
		var clearance2: float = _contact_min_y(lpart, contact_arrays, 0.0) - lpose.height
		lod2_min = minf(lod2_min, clearance2)
		lod2_max = maxf(lod2_max, clearance2)
	check.call(lod2_min >= 0.034 and lod2_max <= 0.09,
		"At LOD 2 mid-walk the static model stands at the full ground lift without penetrating")
	view.camera.global_position = model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	var lod0_part: MeshInstance3D = model.get_child(0)
	check.call(int(model.get_meta("lod_level", 0)) < 2 and lod0_part.material_override == view.person_walk_material(),
		"Back below LOD 2 the walk material is re-applied at assignment with the current DTO swing")
	# LOD 0 -> 1 -> 0 round trip: the template swap must not strand the
	# helper's material flag on the plain material.
	view.camera.global_position = model.global_position + Vector3(0.0, 0.8, 10.0)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	var lod1_ok: bool = int(model.get_meta("lod_level", 0)) == 1 \
		and (model.get_child(0) as MeshInstance3D).material_override == view.person_walk_material()
	view.camera.global_position = model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	check.call(lod1_ok and int(model.get_meta("lod_level", 0)) == 0
		and (model.get_child(0) as MeshInstance3D).material_override == view.person_walk_material(),
		"A LOD 0-1-0 round trip keeps the walk material across template swaps")
	# A tap hop in the middle of the walk pauses the gait (decay), then resumes.
	person.hop()
	var hopped_plain := false
	deadline = Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var inst2: MeshInstance3D = _payload_part(view, pid)
		if inst2 != null and inst2.material_override == view.vertex_material() and person.is_moving():
			hopped_plain = true
			break
	check.call(hopped_plain, "During a tap hop mid-walk the limbs settle to the plain material while the walk continues")
	var resumed := false
	deadline = Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var inst3: MeshInstance3D = _payload_part(view, pid)
		if inst3 != null and inst3.material_override == view.person_walk_material():
			resumed = true
			break
	check.call(resumed, "After the hop the walk animation resumes")
	# place() settle (dosednutí) over a nonzero move is not walking: while
	# the settle tween still moves the figure, the DTO must already say
	# walking == false; afterwards the limbs settle to the plain material.
	var place_target: Vector2 = person.position + Vector2(90, 40)
	person.place(world._cargo_layer, place_target, true)
	var placed_plain := false
	var settle_not_walking := false
	deadline = Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var live_poses: Dictionary = view.get("_live_payload_poses")
		var live_pose = live_poses.get(pid)
		if person.is_moving() and person.position.distance_squared_to(place_target) > 1.0 and live_pose != null and not live_pose.walking:
			settle_not_walking = true
		var inst4: MeshInstance3D = _payload_part(view, pid)
		if inst4 != null and inst4.material_override == view.vertex_material():
			placed_plain = true
			break
	check.call(settle_not_walking and placed_plain,
		"During a nonzero place() settle the DTO already says not walking, then the limbs settle plain")
	# Natural stop: exact zero swing, plain material, state erased. The wander
	# AI is off so it cannot start a new walk during the settle.
	world._walks.set_process(false)
	# Zero-length walk_to (the rail-wait hold) never reads as walking, also
	# while its hold tween is running.
	person.walk_to(person.position, 0.6)
	var zero_walk_ok := true
	for i in 12:
		await tree.process_frame
		view.sync()
		var zero_pose = view.get("_live_payload_poses").get(pid)
		if zero_pose != null and zero_pose.walking:
			zero_walk_ok = false
			break
	check.call(zero_walk_ok, "A zero-length walk_to held in place never reads as walking")
	var target1: Vector2 = person.position + Vector2(120, 0)
	person.walk_to(target1, person.position.distance_to(target1) / 70.0)
	deadline = Time.get_ticks_msec() + 8000
	while person.is_moving() and Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
	var settled := false
	deadline = Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var inst5: MeshInstance3D = _payload_part(view, pid)
		if inst5 != null and inst5.material_override == view.vertex_material():
			settled = true
			break
	var helper = view._walk_helper()
	var settled_part: MeshInstance3D = view.payloads[pid].get_child(0)
	# Swapped-in plain instance: no shader parameter was ever sent to it, so
	# it reads back null (neutral) rather than an explicit 0.0.
	var settled_swing = settled_part.get_instance_shader_parameter("walk_swing")
	check.call(settled and (settled_swing == null or float(settled_swing) == 0.0)
		and not helper.has_state(pid),
		"After stopping the plain instance is back at neutral swing and the state is erased")
	# Exact standing height once the pose stopped changing (D1): the last
	# lowered frame was placed before the settling refresh reached zero,
	# so further syncs with an unchanged pose must restore the frame to
	# the full ground lift instead of leaving the last nonzero offset.
	for i in 6:
		await tree.process_frame
		view.sync()
	var stop_pose = view.get("_live_payload_poses").get(pid)
	var stop_off := -1.0
	if stop_pose != null and view.payloads.get(pid) != null:
		stop_off = view.payloads[pid].global_position.y - stop_pose.height
	check.call(stop_pose != null and absf(stop_pose.hop) <= 0.001 and absf(stop_off - 0.04) <= 0.0025,
		"Stopping with an unchanged pose restores the exact standing height")
	world._walks.set_process(true)
	# Simultaneous cap: 40 extra walkers, nearest win, farthest stay plain.
	var extras: Array = []
	var centre: Vector2 = person.position
	view.camera.global_position = model.global_position + Vector3(0.0, 3.0, 4.0)
	view.camera.look_at(model.global_position, Vector3.UP)
	for i in 40:
		var extra := Main.Cargo.new()
		extra.character_kind = "person"
		extra.person_color = shirt_color(i)
		extra.look = i % 18
		world._cargo_layer.add_child(extra)
		world._cargo.append(extra)
		var at := centre + Vector2(-180 + (i % 10) * 36, -60 + (i / 10) * 28)
		extra.place(world._cargo_layer, at, false)
		extra.walk_to(at + Vector2(400, 0), 400.0 / 70.0)
		extras.append(extra)
	for i in 6:
		await tree.process_frame
		view.sync()
	# The cap must hold immediately after a LOD change, before any sync:
	# park far (everybody drops to LOD 2, releasing all slots), then close
	# (everybody returns to LOD 0/1 through assignment hooks alone).
	view.camera.global_position = model.global_position + Vector3(0.0, 1.0, 40.0)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	var far_lod_holders: int = helper.slot_count()
	view.camera.global_position = model.global_position + Vector3(0.0, 3.0, 4.0)
	view.camera.look_at(model.global_position, Vector3.UP)
	view.model_lod.update(720.0, true)
	var immediate_holders: int = helper.slot_count()
	check.call(far_lod_holders == 0 and immediate_holders <= PersonWalk.MAX_ANIMATED_LIMIT,
		"The animation cap holds immediately after LOD changes, before any sync")
	# Exact accounting for the count below: stand the main figure down and
	# stop the wander AI, so the extras are the only candidates.
	person.place(world._cargo_layer, person.position, false)
	world._walks.set_process(false)
	for i in 8:
		await tree.process_frame
		view.sync()
	view.model_lod.update(720.0, true)
	view.sync()
	var animated_count := 0
	var nearest_extra: Main.Cargo = null
	var nearest_d := INF
	var farthest_extra: Main.Cargo = null
	var farthest_d := -1.0
	for extra in extras:
		var enode: Node3D = view.payloads.get(extra.get_instance_id())
		if enode == null:
			continue
		var d := enode.global_position.distance_squared_to(view.camera.global_position)
		if d < nearest_d:
			nearest_d = d
			nearest_extra = extra
		if d > farthest_d:
			farthest_d = d
			farthest_extra = extra
		if (enode.get_child(0) as MeshInstance3D).material_override == view.person_walk_material():
			animated_count += 1
	var nearest_part: MeshInstance3D = view.payloads[nearest_extra.get_instance_id()].get_child(0)
	var farthest_part: MeshInstance3D = view.payloads[farthest_extra.get_instance_id()].get_child(0)
	check.call(animated_count == mini(PersonWalk.MAX_ANIMATED_LIMIT, extras.size())
		and helper.slot_count() == mini(PersonWalk.MAX_ANIMATED_LIMIT, extras.size())
		and nearest_part.material_override == view.person_walk_material()
		and farthest_part.material_override == view.vertex_material(),
		"The simultaneous animation cap animates exactly the nearest walkers up to the maximum")
	world._walks.set_process(true)
	# Removing an animated figure releases its payload and its walk slot.
	var slots_before: int = helper.slot_count()
	var removed_id: int = nearest_extra.get_instance_id()
	world._cargo.erase(nearest_extra)
	nearest_extra.queue_free()
	extras.erase(nearest_extra)
	for i in 4:
		await tree.process_frame
		view.sync()
	check.call(not view.payloads.has(removed_id) and not helper.has_state(removed_id)
		and helper.slot_count() <= slots_before,
		"Removing a figure erases its payload, walk state and slot")
	for extra in extras:
		world._cargo.erase(extra)
		extra.queue_free()
	extras.clear()
	for i in 4:
		await tree.process_frame
		view.sync()
	# Sequential distinct walkers: each new figure animates, and settling
	# replaces its mesh instance (identity changes, plain material back,
	# slot freed) — no lifetime denial after many different figures.
	view.camera.global_position = model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	var sequential_ok := true
	var sequential_extras: Array = []
	for s in 4:
		var seq := Main.Cargo.new()
		seq.character_kind = "person"
		seq.person_color = shirt_color(s + 1)
		seq.look = (s * 5) % 18
		world._cargo_layer.add_child(seq)
		world._cargo.append(seq)
		sequential_extras.append(seq)
		var sat: Vector2 = person.position + Vector2(-40 + s * 12, 30 + s * 4)
		seq.place(world._cargo_layer, sat, false)
		for i in 3:
			await tree.process_frame
			view.sync()
		view.model_lod.update(720.0, true)
		var seq_id: int = seq.get_instance_id()
		var seq_start: MeshInstance3D = (view.payloads.get(seq_id) as Node3D).get_child(0)
		seq.walk_to(sat + Vector2(150, 0), 150.0 / 70.0)
		var seq_walked := false
		deadline = Time.get_ticks_msec() + 5000
		while Time.get_ticks_msec() < deadline:
			await tree.process_frame
			view.sync()
			var sp: MeshInstance3D = _payload_part(view, seq_id)
			if sp != null and sp.material_override == view.person_walk_material():
				seq_start = sp
				seq_walked = true
				break
		seq.place(world._cargo_layer, seq.position, true)
		var seq_settled := false
		deadline = Time.get_ticks_msec() + 5000
		while Time.get_ticks_msec() < deadline:
			await tree.process_frame
			view.sync()
			var sp2: MeshInstance3D = _payload_part(view, seq_id)
			if sp2 != null and sp2.material_override == view.vertex_material() and sp2 != seq_start:
				seq_settled = true
				break
		if not seq_walked or not seq_settled or is_instance_valid(seq_start):
			sequential_ok = false
			break
	check.call(sequential_ok,
		"Sequential distinct walkers each animate and settle onto a fresh plain instance")
	for seq in sequential_extras:
		world._cargo.erase(seq)
		seq.queue_free()
	sequential_extras.clear()
	for i in 4:
		await tree.process_frame
		view.sync()
	# Wish-bubble regression: a settling swap must keep the mesh at child
	# index 0 with the bubble sprite behind it, so a later LOD assignment
	# re-meshes the mesh instance (not the sprite) and both survive.
	# The wish is injected directly into this fixture world, so freeze the
	# world's own _process (which recomputes wishes every 0.4 s) while the
	# manual fixture is alive; otherwise the empty test world clears the
	# wish right after the settle tween ends and the payload is rebuilt
	# without its bubble (intermittent get_child(1) out of bounds below).
	world.set_process(false)
	var bubble_extra := Main.Cargo.new()
	bubble_extra.character_kind = "person"
	bubble_extra.person_color = shirt_color(2)
	bubble_extra.look = 3
	bubble_extra.wish = "playground"
	world._cargo_layer.add_child(bubble_extra)
	world._cargo.append(bubble_extra)
	var bubble_at: Vector2 = person.position + Vector2(-30, 18)
	bubble_extra.place(world._cargo_layer, bubble_at, false)
	view.camera.global_position = model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	for i in 3:
		await tree.process_frame
		view.sync()
	view.model_lod.update(720.0, true)
	var bubble_id: int = bubble_extra.get_instance_id()
	var bubble_model: Node3D = view.payloads.get(bubble_id)
	var bubble_before: bool = bubble_model != null and bubble_model.get_child_count() >= 2 \
		and bubble_model.get_child(0) is MeshInstance3D and bubble_model.get_child(1) is Sprite3D
	bubble_extra.walk_to(bubble_at + Vector2(150, 0), 150.0 / 70.0)
	var bubble_walked := false
	deadline = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var bp: MeshInstance3D = _payload_part(view, bubble_id)
		if bp != null and bp.material_override == view.person_walk_material():
			bubble_walked = true
			break
	bubble_extra.place(world._cargo_layer, bubble_extra.position, true)
	var bubble_settled := false
	deadline = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var bp2: MeshInstance3D = _payload_part(view, bubble_id)
		if bp2 != null and bp2.material_override == view.vertex_material():
			bubble_settled = true
			break
	bubble_model = view.payloads.get(bubble_id)
	var bubble_after_swap: bool = bubble_model != null and bubble_model.get_child_count() >= 2 \
		and bubble_model.get_child(0) is MeshInstance3D and bubble_model.get_child(1) is Sprite3D
	# LOD round trip on the swapped figure: mesh assignment must land on
	# the mesh instance and leave the bubble untouched.
	view.camera.global_position = bubble_model.global_position + Vector3(0.0, 1.0, 40.0)
	view.camera.look_at(bubble_model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	var bubble_far_ok: bool = bubble_model.get_child(0) is MeshInstance3D \
		and (bubble_model.get_child(0) as MeshInstance3D).mesh != null and bubble_model.get_child(1) is Sprite3D
	view.camera.global_position = bubble_model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(bubble_model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	view.sync()
	var bubble_back_ok: bool = bubble_model.get_child(0) is MeshInstance3D \
		and (bubble_model.get_child(0) as MeshInstance3D).mesh != null and bubble_model.get_child(1) is Sprite3D
	check.call(bubble_before and bubble_walked and bubble_settled and bubble_after_swap and bubble_far_ok and bubble_back_ok,
		"A wish-bubble figure keeps its mesh at index 0 and its bubble across the settle swap and LOD changes")
	world._cargo.erase(bubble_extra)
	bubble_extra.queue_free()
	world.set_process(true)
	for i in 4:
		await tree.process_frame
		view.sync()
	# Candidate replacement at a full cap: a holder leaves and a new walker
	# arrives, three times; the holder count must stay exactly at the cap
	# (stale winner flags from a larger candidate set would hand out a
	# 33rd slot). Extras are appended nearest-first so the winner flags
	# are [1 x32, 0, 0]: removing the nearest holder shifts every index,
	# and a surviving flag byte would land on a far non-holder while the
	# fill seats the fresh (nearest) walker at the end. Wander AI off and
	# main figure standing: only these extras are candidates.
	person.place(world._cargo_layer, person.position, false)
	world._walks.set_process(false)
	for i in 10:
		await tree.process_frame
		view.sync()
	view.camera.global_position = model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	var churn_extras: Array = []
	for i in 34:
		var churn := Main.Cargo.new()
		churn.character_kind = "person"
		churn.person_color = shirt_color(i + 2)
		churn.look = i % 18
		world._cargo_layer.add_child(churn)
		world._cargo.append(churn)
		var cat: Vector2 = person.position + Vector2(20 + i * 3, 0)
		churn.place(world._cargo_layer, cat, false)
		churn.walk_to(cat + Vector2(500, 0), 500.0 / 70.0)
		churn_extras.append(churn)
	for i in 4:
		await tree.process_frame
		view.sync()
	view.model_lod.update(720.0, true)
	view.sync()
	var churn_ok: bool = helper.slot_count() == PersonWalk.MAX_ANIMATED_LIMIT
	for cycle in 3:
		var victim: Main.Cargo = null
		var victim_d := INF
		for extra2 in churn_extras:
			var enode2: Node3D = view.payloads.get(extra2.get_instance_id())
			if enode2 == null:
				continue
			if (enode2.get_child(0) as MeshInstance3D).material_override == view.person_walk_material():
				var d2 := enode2.global_position.distance_squared_to(view.camera.global_position)
				if d2 < victim_d:
					victim_d = d2
					victim = extra2
		if victim == null:
			churn_ok = false
			break
		world._cargo.erase(victim)
		victim.queue_free()
		churn_extras.erase(victim)
		var fresh := Main.Cargo.new()
		fresh.character_kind = "person"
		fresh.person_color = shirt_color(cycle + 5)
		fresh.look = (cycle * 7) % 18
		world._cargo_layer.add_child(fresh)
		world._cargo.append(fresh)
		var fat: Vector2 = person.position + Vector2(24, 6)
		fresh.place(world._cargo_layer, fat, false)
		fresh.walk_to(fat + Vector2(500, 0), 500.0 / 70.0)
		churn_extras.append(fresh)
		# Assert right after this first sync: a later selection would trim
		# an over-assignment back to the cap and hide a stale-flag leak.
		view.sync()
		if helper.slot_count() != PersonWalk.MAX_ANIMATED_LIMIT or _count_walk_materials(view, churn_extras) != PersonWalk.MAX_ANIMATED_LIMIT:
			churn_ok = false
			break
		for i in 3:
			await tree.process_frame
			view.sync()
			view.model_lod.update(720.0, true)
		view.sync()
		if helper.slot_count() != PersonWalk.MAX_ANIMATED_LIMIT or _count_walk_materials(view, churn_extras) != PersonWalk.MAX_ANIMATED_LIMIT:
			churn_ok = false
			break
	check.call(churn_ok, "Replacing holders at a full cap keeps exactly the maximum animated")
	# Deferred destruction must not double-book slots: remove every current
	# holder and add as many fresh walkers in the same sync; counting every
	# mesh instance still in the tree (queued-for-free models included)
	# right after that single sync must stay within the cap.
	var old_holders: Array = []
	for extra2 in churn_extras:
		var enode4: Node3D = view.payloads.get(extra2.get_instance_id())
		if enode4 != null and (enode4.get_child(0) as MeshInstance3D).material_override == view.person_walk_material():
			old_holders.append(extra2)
	for extra2 in old_holders:
		world._cargo.erase(extra2)
		extra2.queue_free()
		churn_extras.erase(extra2)
	for i in old_holders.size():
		var repl := Main.Cargo.new()
		repl.character_kind = "person"
		repl.person_color = shirt_color(i + 3)
		repl.look = i % 18
		world._cargo_layer.add_child(repl)
		world._cargo.append(repl)
		var rat: Vector2 = person.position + Vector2(-150 + (i % 10) * 33, -70 + (i / 10) * 48)
		repl.place(world._cargo_layer, rat, false)
		repl.walk_to(rat + Vector2(500, 0), 500.0 / 70.0)
		churn_extras.append(repl)
	view.sync()
	var in_tree_walk := 0
	for inst in view.payload_root.find_children("*", "MeshInstance3D", true, false):
		if (inst as MeshInstance3D).material_override == view.person_walk_material():
			in_tree_walk += 1
	check.call(in_tree_walk <= PersonWalk.MAX_ANIMATED_LIMIT and helper.slot_count() <= PersonWalk.MAX_ANIMATED_LIMIT,
		"Removing all holders and adding replacements in one sync never exceeds the cap, queued frees included")
	for i in 3:
		await tree.process_frame
		view.sync()
	for extra2 in churn_extras:
		world._cargo.erase(extra2)
		extra2.queue_free()
	churn_extras.clear()
	for i in 4:
		await tree.process_frame
		view.sync()
	# Eviction with decay and minimum hold (D1): a fresh challenger nearest
	# the camera must not displace holders younger than the minimum hold;
	# once they age past it, the farthest holder fades out still occupying
	# its slot (never more than the cap anywhere), and the challenger only
	# animates after the fade released the slot. The sim is still paused
	# here; only these extras walk.
	person.place(world._cargo_layer, person.position, false)
	view.camera.global_position = model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	var ev_extras: Array = []
	for i in 33:
		var evx := Main.Cargo.new()
		evx.character_kind = "person"
		evx.person_color = shirt_color(i + 4)
		evx.look = i % 18
		world._cargo_layer.add_child(evx)
		world._cargo.append(evx)
		var eat: Vector2 = person.position + Vector2(20 + i * 3, 0)
		evx.place(world._cargo_layer, eat, false)
		evx.walk_to(eat + Vector2(500, 0), 500.0 / 70.0)
		ev_extras.append(evx)
	for i in 4:
		await tree.process_frame
		view.sync()
	view.model_lod.update(720.0, true)
	view.sync()
	var ev_challenger := Main.Cargo.new()
	ev_challenger.character_kind = "person"
	ev_challenger.person_color = shirt_color(2)
	ev_challenger.look = 5
	world._cargo_layer.add_child(ev_challenger)
	world._cargo.append(ev_challenger)
	var chat: Vector2 = person.position + Vector2(-40, 40)
	var chat_end: Vector2 = person.position + Vector2(40, 40)
	ev_challenger.place(world._cargo_layer, chat, false)
	ev_challenger.walk_to(chat_end, chat.distance_to(chat_end) / 70.0)
	for i in 3:
		await tree.process_frame
		view.sync()
	# A freshly created figure starts at LOD 2 until the next LOD pass
	# (in the game that pass runs every frame); run it once here so the
	# challenger is a real candidate, then freeze levels for the scenario.
	view.model_lod.update(720.0, true)
	view.sync()
	var ch_part: MeshInstance3D = _payload_part(view, ev_challenger.get_instance_id())
	var ev_blocked: bool = helper.slot_count() == PersonWalk.MAX_ANIMATED_LIMIT \
		and _count_walk_materials(view, ev_extras) == PersonWalk.MAX_ANIMATED_LIMIT \
		and ch_part != null and ch_part.material_override == view.vertex_material()
	# Age the holders past the minimum hold (real sync time). Relaunch the
	# challenger before sync whenever its leg finishes so it is always
	# walking near the camera anchor instead of drifting east or letting a
	# 33rd walker take a freed seat. `walk_dt` is clamped to 0.1 s per sync,
	# so reaching MIN_HOLD_SECONDS needs at least 10 syncs; keep a generous
	# wall-clock bound for slow frames under parallel CPU load.
	deadline = Time.get_ticks_msec() + 15000
	var aged := false
	while Time.get_ticks_msec() < deadline and not aged:
		await tree.process_frame
		if not ev_challenger.is_walking_route():
			ev_challenger.place(world._cargo_layer, chat, false)
			ev_challenger.walk_to(chat_end, chat.distance_to(chat_end) / 70.0)
		view.sync()
		var holders_now := 0
		var all_aged := true
		for extra2 in ev_extras:
			if helper.is_holder(extra2.get_instance_id()):
				holders_now += 1
				if helper.hold_time_of(extra2.get_instance_id()) < PersonWalk.MIN_HOLD_SECONDS:
					all_aged = false
		aged = all_aged and holders_now == PersonWalk.MAX_ANIMATED_LIMIT
	# Farthest current holder (the eviction target) by camera distance.
	var ev_victim: Main.Cargo = null
	var ev_victim_d := -1.0
	for extra2 in ev_extras:
		var enode5: Node3D = view.payloads.get(extra2.get_instance_id())
		if enode5 != null and helper.is_holder(extra2.get_instance_id()):
			var d5 := enode5.global_position.distance_squared_to(view.camera.global_position)
			if d5 > ev_victim_d:
				ev_victim_d = d5
				ev_victim = extra2
	if not ev_challenger.is_walking_route():
		ev_challenger.place(world._cargo_layer, chat, false)
		ev_challenger.walk_to(chat_end, chat.distance_to(chat_end) / 70.0)
	view.sync()
	var ev_victim_part: MeshInstance3D = _payload_part(view, ev_victim.get_instance_id()) if ev_victim != null else null
	var ch_part2: MeshInstance3D = _payload_part(view, ev_challenger.get_instance_id())
	var ev_started: bool = ev_victim != null and helper.is_decaying(ev_victim.get_instance_id()) \
		and helper.slot_count() == PersonWalk.MAX_ANIMATED_LIMIT \
		and ev_victim_part != null and ev_victim_part.material_override == view.person_walk_material() \
		and ch_part2 != null and ch_part2.material_override == view.vertex_material()
	var ev_max_decaying := 0
	var ev_cascade := false
	var ev_spare_stole := false
	for extra2 in ev_extras:
		var eid0: int = extra2.get_instance_id()
		if helper.is_decaying(eid0):
			ev_max_decaying += 1
			if extra2 != ev_victim:
				ev_cascade = true
	if helper.is_holder(ev_extras[32].get_instance_id()):
		ev_spare_stole = true
	var ev_released := false
	deadline = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		if not ev_challenger.is_walking_route():
			ev_challenger.place(world._cargo_layer, chat, false)
			ev_challenger.walk_to(chat_end, chat.distance_to(chat_end) / 70.0)
		view.sync()
		var dec_now := 0
		for extra2 in ev_extras:
			var eid1: int = extra2.get_instance_id()
			if helper.is_decaying(eid1):
				dec_now += 1
				if extra2 != ev_victim:
					ev_cascade = true
		ev_max_decaying = maxi(ev_max_decaying, dec_now)
		if helper.is_holder(ev_extras[32].get_instance_id()):
			ev_spare_stole = true
		if helper.slot_count() > PersonWalk.MAX_ANIMATED_LIMIT:
			break
		var ch_now: MeshInstance3D = _payload_part(view, ev_challenger.get_instance_id())
		if ch_now != null and ch_now.material_override == view.person_walk_material():
			ev_released = true
			break
	var ev_victim_after: MeshInstance3D = _payload_part(view, ev_victim.get_instance_id()) if ev_victim != null else null
	var ev_slots_final: int = helper.slot_count()
	var ev_victim_plain_after: bool = ev_victim_after != null and ev_victim_after.material_override == view.vertex_material()
	var ev_ok: bool = ev_blocked and aged and ev_started and ev_released \
		and ev_slots_final == PersonWalk.MAX_ANIMATED_LIMIT and ev_victim_plain_after
	var ev_label := "A fresh challenger cannot evict young holders; the aged farthest holder decays first and only then hands over its slot"
	if not ev_ok:
		ev_label += " (blocked=%s, aged=%s, started=%s, released=%s, slots=%d, victim_plain=%s)" % [
			ev_blocked, aged, ev_started, ev_released, ev_slots_final, ev_victim_plain_after
		]
	check.call(ev_ok, ev_label)
	var ev_single_ok: bool = not ev_cascade and ev_max_decaying == 1 and not ev_spare_stole
	var ev_single_label := "A single closer challenger evicts at most one aged holder without cascading during decay"
	if not ev_single_ok:
		ev_single_label += " (cascade=%s, max_decaying=%d, spare_stole=%s)" % [
			ev_cascade, ev_max_decaying, ev_spare_stole
		]
	check.call(ev_single_ok, ev_single_label)
	for extra2 in ev_extras:
		world._cargo.erase(extra2)
		extra2.queue_free()
	ev_extras.clear()
	world._cargo.erase(ev_challenger)
	ev_challenger.queue_free()
	for i in 4:
		await tree.process_frame
		view.sync()
	# Standing non-holder with lingering state must neither trigger an
	# eviction nor steal the pending mark reserved for a walking challenger.
	var lg_extras: Array = []
	for i in 33:
		var lgx := Main.Cargo.new()
		lgx.character_kind = "person"
		lgx.person_color = shirt_color(i + 4)
		lgx.look = i % 18
		world._cargo_layer.add_child(lgx)
		world._cargo.append(lgx)
		var lgat: Vector2 = person.position + Vector2(20 + i * 3, 0)
		lgx.place(world._cargo_layer, lgat, false)
		lgx.walk_to(lgat + Vector2(500, 0), 500.0 / 70.0)
		lg_extras.append(lgx)
	for i in 4:
		await tree.process_frame
		view.sync()
	view.model_lod.update(720.0, true)
	view.sync()
	var lg_linger := Main.Cargo.new()
	lg_linger.character_kind = "person"
	lg_linger.person_color = shirt_color(1)
	lg_linger.look = 4
	world._cargo_layer.add_child(lg_linger)
	world._cargo.append(lg_linger)
	var lg_linger_at: Vector2 = person.position + Vector2(-20, 50)
	var lg_linger_end: Vector2 = person.position + Vector2(20, 50)
	lg_linger.place(world._cargo_layer, lg_linger_at, false)
	lg_linger.walk_to(lg_linger_end, lg_linger_at.distance_to(lg_linger_end) / 70.0)
	var lg_challenger := Main.Cargo.new()
	lg_challenger.character_kind = "person"
	lg_challenger.person_color = shirt_color(2)
	lg_challenger.look = 5
	world._cargo_layer.add_child(lg_challenger)
	world._cargo.append(lg_challenger)
	lg_challenger.place(world._cargo_layer, chat, false)
	for i in 3:
		await tree.process_frame
		view.sync()
	view.model_lod.update(720.0, true)
	view.sync()
	deadline = Time.get_ticks_msec() + 15000
	var lg_aged := false
	while Time.get_ticks_msec() < deadline and not lg_aged:
		await tree.process_frame
		if not lg_linger.is_walking_route():
			lg_linger.place(world._cargo_layer, lg_linger_at, false)
			lg_linger.walk_to(lg_linger_end, lg_linger_at.distance_to(lg_linger_end) / 70.0)
		view.sync()
		var lg_holders_now := 0
		var lg_all_aged := true
		for extra2 in lg_extras:
			if helper.is_holder(extra2.get_instance_id()):
				lg_holders_now += 1
				if helper.hold_time_of(extra2.get_instance_id()) < PersonWalk.MIN_HOLD_SECONDS:
					lg_all_aged = false
		lg_aged = lg_all_aged and lg_holders_now == PersonWalk.MAX_ANIMATED_LIMIT
	var lg_victim: Main.Cargo = null
	var lg_victim_d := -1.0
	for extra2 in lg_extras:
		var lnode: Node3D = view.payloads.get(extra2.get_instance_id())
		if lnode != null and helper.is_holder(extra2.get_instance_id()):
			var ld := lnode.global_position.distance_squared_to(view.camera.global_position)
			if ld > lg_victim_d:
				lg_victim_d = ld
				lg_victim = extra2
	# Stop the closer non-holder while its tracked strength is still > 0.
	lg_linger.place(world._cargo_layer, lg_linger_at, false)
	view.sync()
	var lg_linger_id: int = lg_linger.get_instance_id()
	var lg_victim_id: int = lg_victim.get_instance_id() if lg_victim != null else 0
	var lg_linger_armed: bool = helper.has_state(lg_linger_id) and not helper.is_holder(lg_linger_id) \
		and helper.strength_of(lg_linger_id) > 0.0 and not lg_linger.is_walking_route()
	var lg_no_standing_evict: bool = lg_victim != null and not helper.is_decaying(lg_victim_id)
	# Now start the farther walking challenger: the closer standing
	# non-holder must not steal the pending mark during decay.
	lg_challenger.walk_to(chat_end, chat.distance_to(chat_end) / 70.0)
	view.sync()
	var lg_started: bool = lg_victim != null and helper.is_decaying(lg_victim_id)
	var lg_saw_linger_during_decay: bool = helper.has_state(lg_linger_id)
	var lg_cascade := false
	var lg_max_decaying := 1 if lg_started else 0
	deadline = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline and lg_victim != null and helper.is_decaying(lg_victim_id):
		await tree.process_frame
		if not lg_challenger.is_walking_route():
			lg_challenger.place(world._cargo_layer, chat, false)
			lg_challenger.walk_to(chat_end, chat.distance_to(chat_end) / 70.0)
		view.sync()
		if helper.has_state(lg_linger_id) and helper.is_decaying(lg_victim_id):
			lg_saw_linger_during_decay = true
		var lg_dec_now := 0
		for extra2 in lg_extras:
			var leid: int = extra2.get_instance_id()
			if helper.is_decaying(leid):
				lg_dec_now += 1
				if extra2 != lg_victim:
					lg_cascade = true
		lg_max_decaying = maxi(lg_max_decaying, lg_dec_now)
	var lg_ok: bool = lg_aged and lg_linger_armed and lg_no_standing_evict \
		and lg_started and lg_saw_linger_during_decay and not lg_cascade and lg_max_decaying == 1
	var lg_label := "A closer standing non-holder with lingering state cannot trigger eviction or steal the pending mark"
	if not lg_ok:
		lg_label += " (aged=%s, armed=%s, no_standing_evict=%s, started=%s, saw_linger=%s, cascade=%s, max_decaying=%d)" % [
			lg_aged, lg_linger_armed, lg_no_standing_evict, lg_started, lg_saw_linger_during_decay, lg_cascade, lg_max_decaying
		]
	check.call(lg_ok, lg_label)
	for extra2 in lg_extras:
		world._cargo.erase(extra2)
		extra2.queue_free()
	lg_extras.clear()
	world._cargo.erase(lg_linger)
	lg_linger.queue_free()
	world._cargo.erase(lg_challenger)
	lg_challenger.queue_free()
	for i in 4:
		await tree.process_frame
		view.sync()
	# Fill-loop regression: a closer figure that stops shortly before the
	# decaying victim releases its seat still has lingering state on the
	# release frame; the freed seat must go to the walking challenger, not
	# the standing figure, with no second eviction.
	var fl_extras: Array = []
	for i in 33:
		var flx := Main.Cargo.new()
		flx.character_kind = "person"
		flx.person_color = shirt_color(i + 4)
		flx.look = i % 18
		world._cargo_layer.add_child(flx)
		world._cargo.append(flx)
		var flat: Vector2 = person.position + Vector2(20 + i * 3, 0)
		flx.place(world._cargo_layer, flat, false)
		flx.walk_to(flat + Vector2(500, 0), 500.0 / 70.0)
		fl_extras.append(flx)
	for i in 4:
		await tree.process_frame
		view.sync()
	view.model_lod.update(720.0, true)
	view.sync()
	var fl_linger := Main.Cargo.new()
	fl_linger.character_kind = "person"
	fl_linger.person_color = shirt_color(1)
	fl_linger.look = 4
	world._cargo_layer.add_child(fl_linger)
	world._cargo.append(fl_linger)
	fl_linger.place(world._cargo_layer, lg_linger_at, false)
	var fl_challenger := Main.Cargo.new()
	fl_challenger.character_kind = "person"
	fl_challenger.person_color = shirt_color(2)
	fl_challenger.look = 5
	world._cargo_layer.add_child(fl_challenger)
	world._cargo.append(fl_challenger)
	fl_challenger.place(world._cargo_layer, chat, false)
	for i in 3:
		await tree.process_frame
		view.sync()
	view.model_lod.update(720.0, true)
	view.sync()
	deadline = Time.get_ticks_msec() + 15000
	var fl_aged := false
	while Time.get_ticks_msec() < deadline and not fl_aged:
		await tree.process_frame
		view.sync()
		var fl_holders_now := 0
		var fl_all_aged := true
		for extra2 in fl_extras:
			if helper.is_holder(extra2.get_instance_id()):
				fl_holders_now += 1
				if helper.hold_time_of(extra2.get_instance_id()) < PersonWalk.MIN_HOLD_SECONDS:
					fl_all_aged = false
		fl_aged = fl_all_aged and fl_holders_now == PersonWalk.MAX_ANIMATED_LIMIT
	var fl_victim: Main.Cargo = null
	var fl_victim_d := -1.0
	for extra2 in fl_extras:
		var fnode: Node3D = view.payloads.get(extra2.get_instance_id())
		if fnode != null and helper.is_holder(extra2.get_instance_id()):
			var fd := fnode.global_position.distance_squared_to(view.camera.global_position)
			if fd > fl_victim_d:
				fl_victim_d = fd
				fl_victim = extra2
	var fl_victim_id: int = fl_victim.get_instance_id() if fl_victim != null else 0
	var fl_linger_id: int = fl_linger.get_instance_id()
	var fl_challenger_id: int = fl_challenger.get_instance_id()
	# Let the closer figure start walking alone so it triggers the single
	# eviction, then stop it halfway through the victim's decay and start
	# the farther walking challenger on the same frame.
	fl_linger.walk_to(lg_linger_end, lg_linger_at.distance_to(lg_linger_end) / 70.0)
	view.sync()
	var fl_started: bool = fl_victim != null and helper.is_decaying(fl_victim_id)
	var fl_swapped := false
	var fl_linger_still_on_release := false
	var fl_cascade := false
	var fl_max_decaying := 1 if fl_started else 0
	deadline = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline and fl_victim != null and helper.is_decaying(fl_victim_id):
		await tree.process_frame
		if not fl_swapped and helper.strength_of(fl_linger_id) > helper.strength_of(fl_victim_id) + 0.1:
			fl_linger.place(world._cargo_layer, lg_linger_at, false)
			fl_challenger.walk_to(chat_end, chat.distance_to(chat_end) / 70.0)
			fl_swapped = true
		elif not fl_swapped and not fl_linger.is_walking_route():
			fl_linger.place(world._cargo_layer, lg_linger_at, false)
			fl_linger.walk_to(lg_linger_end, lg_linger_at.distance_to(lg_linger_end) / 70.0)
		elif fl_swapped and not fl_challenger.is_walking_route():
			fl_challenger.place(world._cargo_layer, chat, false)
			fl_challenger.walk_to(chat_end, chat.distance_to(chat_end) / 70.0)
		view.sync()
		if not helper.is_decaying(fl_victim_id):
			fl_linger_still_on_release = helper.has_state(fl_linger_id) and not fl_linger.is_walking_route()
		var fl_dec_now := 0
		for extra2 in fl_extras:
			var feid: int = extra2.get_instance_id()
			if helper.is_decaying(feid):
				fl_dec_now += 1
				if extra2 != fl_victim:
					fl_cascade = true
		fl_max_decaying = maxi(fl_max_decaying, fl_dec_now)
	var fl_ch_won: bool = helper.is_holder(fl_challenger_id) and not helper.is_holder(fl_linger_id)
	var fl_slots: int = helper.slot_count()
	var fl_ok: bool = fl_aged and fl_started and fl_swapped and fl_linger_still_on_release \
		and fl_ch_won and not fl_cascade and fl_max_decaying == 1 and fl_slots == PersonWalk.MAX_ANIMATED_LIMIT
	var fl_label := "On release a closer standing figure with lingering state does not take the freed seat from the walking challenger"
	if not fl_ok:
		fl_label += " (aged=%s, started=%s, swapped=%s, linger_on_release=%s, ch_won=%s, cascade=%s, max_decaying=%d, slots=%d)" % [
			fl_aged, fl_started, fl_swapped, fl_linger_still_on_release, fl_ch_won, fl_cascade, fl_max_decaying, fl_slots
		]
	check.call(fl_ok, fl_label)
	for extra2 in fl_extras:
		world._cargo.erase(extra2)
		extra2.queue_free()
	fl_extras.clear()
	world._cargo.erase(fl_linger)
	fl_linger.queue_free()
	world._cargo.erase(fl_challenger)
	fl_challenger.queue_free()
	for i in 4:
		await tree.process_frame
		view.sync()
	# One camera jump across the LOD boundary at 90 walkers must run the
	# slot selection exactly once for the whole pass, not once per figure.
	var batch_extras: Array = []
	for i in 90:
		var bextra := Main.Cargo.new()
		bextra.character_kind = "person"
		bextra.person_color = shirt_color(i + 1)
		bextra.look = i % 18
		world._cargo_layer.add_child(bextra)
		world._cargo.append(bextra)
		var bat: Vector2 = person.position + Vector2(-260 + (i % 10) * 55, -120 + (i / 10) * 30)
		bextra.place(world._cargo_layer, bat, false)
		bextra.walk_to(bat + Vector2(600, 0), 600.0 / 70.0)
		batch_extras.append(bextra)
	view.camera.global_position = model.global_position + Vector3(0.0, 1.0, 40.0)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	for i in 3:
		await tree.process_frame
		view.sync()
		view.model_lod.update(720.0, true)
	view.model_lod.sliced = false
	var refreshes_before: int = view.walk_refreshes
	view.camera.global_position = model.global_position + Vector3(0.0, 0.5, 2.4)
	view.camera.look_at(model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	check.call(view.walk_refreshes - refreshes_before == 1 and helper.slot_count() <= PersonWalk.MAX_ANIMATED_LIMIT,
		"A camera jump across the LOD boundary runs one slot selection for the whole pass")
	view.model_lod.sliced = true
	for extra2 in batch_extras:
		world._cargo.erase(extra2)
		extra2.queue_free()
	batch_extras.clear()
	world._walks.set_process(true)
	for i in 4:
		await tree.process_frame
		view.sync()
	# A figure that changes position unseen, far outside the camera view,
	# must show at its new pose in a near LOD after one camera jump to it.
	var unseen := Main.Cargo.new()
	unseen.character_kind = "person"
	unseen.person_color = shirt_color(3)
	unseen.look = 2
	world._cargo_layer.add_child(unseen)
	world._cargo.append(unseen)
	var unseen_at: Vector2 = person.position + Vector2(2200, 900)
	unseen.place(world._cargo_layer, unseen_at, false)
	unseen.walk_to(unseen_at + Vector2(400, 0), 400.0 / 70.0)
	var saved_camera: Transform3D = view.camera.global_transform
	var unseen_deadline := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < unseen_deadline and unseen.position.distance_to(unseen_at) < 60.0:
		await tree.process_frame
		view.sync()
	var unseen_model: Node3D = view.payloads.get(unseen.get_instance_id())
	view.model_lod.update(720.0, true)
	var unseen_far_lod: int = int(unseen_model.get_meta("lod_level", -1)) if unseen_model != null else -1
	var unseen_moved: bool = unseen_model != null and unseen.position.distance_to(unseen_at) > 60.0
	if unseen_model != null:
		view.camera.global_position = unseen_model.global_position + Vector3(0.0, 0.6, 2.2)
		view.camera.look_at(unseen_model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
		view.model_lod.update(720.0, true)
		view.sync()
	var unseen_pose = view.get("_live_payload_poses").get(unseen.get_instance_id())
	var unseen_ok := false
	if unseen_model != null and unseen_pose != null:
		var frame: Transform3D = view.figure_frame(unseen_pose)
		var flat := Vector2(unseen_model.global_position.x - frame.origin.x, unseen_model.global_position.z - frame.origin.z)
		unseen_ok = flat.length() < 0.03 and absf(unseen_model.global_position.y - frame.origin.y) < 0.12
	check.call(unseen_moved and unseen_far_lod == 2 and unseen_model != null
		and int(unseen_model.get_meta("lod_level", -1)) <= 1 and unseen_ok and unseen_model.visible,
		"A figure changed unseen far away shows at its new pose near after a camera jump (far LOD %d)" % unseen_far_lod)
	# First animation pose after the return: still walking, the figure takes
	# a slot within a few syncs and renders at its tracked strength.
	var unseen_holder := false
	var unseen_deadline2 := Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < unseen_deadline2 and not unseen_holder:
		await tree.process_frame
		view.sync()
		unseen_holder = helper.is_holder(unseen.get_instance_id())
	var unseen_rendered: float = helper.rendered_strength(unseen.get_instance_id(), unseen_model) if unseen_model != null else 0.0
	check.call(unseen_holder and unseen_rendered > 0.0 and is_equal_approx(unseen_rendered, helper.strength_of(unseen.get_instance_id())),
		"The returned figure holds a walk slot at its tracked strength (rendered %.3f)" % unseen_rendered)
	world._cargo.erase(unseen)
	unseen.queue_free()
	view.camera.global_transform = saved_camera
	for i in 3:
		await tree.process_frame
		view.sync()
	# Fixed-LOD still path (model_lod off) still animates walkers.
	view.model_lod_enabled = false
	view.sync()
	var target2: Vector2 = person.position + Vector2(150, 0)
	person.walk_to(target2, person.position.distance_to(target2) / 70.0)
	var still_walked := false
	deadline = Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var inst6: MeshInstance3D = _payload_part(view, pid)
		if inst6 != null and inst6.material_override == view.person_walk_material():
			still_walked = true
			break
	check.call(still_walked, "With model LOD off the still template still takes the walk material while walking")
	view.model_lod_enabled = true
	view.options.person_walk_request = "off"
	view.sync()
	view.sync()
	var restored_part: MeshInstance3D = view.payloads[pid].get_child(0)
	helper = view.get("_person_walk")
	check.call(restored_part.material_override == view.vertex_material()
		and (helper == null or helper.slot_count() == 0),
		"Toggling off at runtime recreates plain models and clears all walk slots")
	# Generation reset: prove the animation was really running first, then
	# that the rebuild destroys that very instance and clears the helper.
	view.options.person_walk_request = "shader"
	view.sync()
	var reset_model: Node3D = view.payloads[pid]
	view.camera.global_position = reset_model.global_position + Vector3(0.0, 0.5, 2.2)
	view.camera.look_at(reset_model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	var target3: Vector2 = person.position + Vector2(150, 0)
	person.walk_to(target3, person.position.distance_to(target3) / 70.0)
	deadline = Time.get_ticks_msec() + 6000
	var reset_walked := false
	var pre_reset_part: MeshInstance3D = null
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var inst7: MeshInstance3D = _payload_part(view, pid)
		if inst7 != null and inst7.material_override == view.person_walk_material():
			reset_walked = true
			pre_reset_part = inst7
			break
	world.world_state.generation += 1
	await view.rebuild(world.world_state)
	view.sync()
	for i in 3:
		await tree.process_frame
	helper = view.get("_person_walk")
	# reset_walked is only set together with capturing the live walking
	# instance, so validity alone proves that instance was destroyed.
	check.call(reset_walked and not is_instance_valid(pre_reset_part)
		and (helper == null or helper.slot_count() == 0),
		"A world generation reset stops the running animation, destroys its instance and clears the helper")
	# Configurable animated limit: normalization onto 0/8/16/32, the
	# default, a live decrease to 8 (excess holders fade out through
	# the existing eviction), limit 0 equivalent to off (no slots, no
	# walk materials, technique NONE), and raising back to 32.
	view.options.person_walk_request = "shader"
	view.options.person_walk_max_animated = 32
	var limit_norm_ok: bool = PersonWalk.normalize_animated_limit(-5) == 0 \
		and PersonWalk.normalize_animated_limit(0) == 0 \
		and PersonWalk.normalize_animated_limit(7) == 0 \
		and PersonWalk.normalize_animated_limit(8) == 8 \
		and PersonWalk.normalize_animated_limit(15) == 8 \
		and PersonWalk.normalize_animated_limit(16) == 16 \
		and PersonWalk.normalize_animated_limit(31) == 16 \
		and PersonWalk.normalize_animated_limit(32) == 32 \
		and PersonWalk.normalize_animated_limit(1000) == 32 \
		and RenderOptions.gameplay().person_walk_max_animated == 32 \
		and PersonWalk.MAX_ANIMATED_LIMIT == 32
	var limit_crowd: Array = []
	for i in 40:
		var lim_extra := Main.Cargo.new()
		lim_extra.character_kind = "person"
		lim_extra.person_color = shirt_color(i)
		lim_extra.look = i % 18
		if i == 0:
			lim_extra.wish = "bread"
		world._cargo_layer.add_child(lim_extra)
		world._cargo.append(lim_extra)
		var lim_at: Vector2 = person.position + Vector2(-160 + (i % 8) * 40, -60 + (i / 8) * 30)
		lim_extra.place(world._cargo_layer, lim_at, false)
		lim_extra.walk_to(lim_at + Vector2(6000, 0), 6000.0 / 70.0)
		limit_crowd.append(lim_extra)
	view.sync()
	# The generation reset above left the camera at the overview
	# distance (the crowd would sit in LOD 2); frame the crowd again.
	var lim_centroid: Node3D = view.payloads.get(limit_crowd[20].get_instance_id())
	if lim_centroid != null:
		view.camera.global_position = lim_centroid.global_position + Vector3(0.0, 0.5, 2.2)
		view.camera.look_at(lim_centroid.global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	deadline = Time.get_ticks_msec() + 8000
	var limit32_ok := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		helper = view.get("_person_walk")
		if helper != null and helper.slot_count() == 32:
			limit32_ok = true
			break
	var lim_holders32: Array = []
	if helper != null:
		for lim_c in limit_crowd:
			if helper.is_holder(lim_c.get_instance_id()):
				lim_holders32.append(lim_c.get_instance_id())
		if helper.is_holder(person.get_instance_id()):
			lim_holders32.append(person.get_instance_id())
	# 32 -> 8: the retained eight must stay holders through the whole
	# fade (no pass may evict a retained holder and re-add it later).
	view.options.person_walk_max_animated = 8
	var lim_always: Dictionary = {}
	for lim_id0 in lim_holders32:
		lim_always[lim_id0] = true
	deadline = Time.get_ticks_msec() + 10000
	var limit8_ok := false
	var lim_stable := 0
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		helper = view.get("_person_walk")
		if helper == null:
			break
		for lim_id1 in lim_always.keys():
			if not helper.is_holder(int(lim_id1)):
				lim_always[lim_id1] = false
		if helper.slot_count() == 8 and _count_walk_materials(view, limit_crowd) <= 8:
			lim_stable += 1
			if lim_stable >= 3:
				limit8_ok = true
				break
		else:
			lim_stable = 0
	var lim_retained8: Array = []
	if helper != null:
		for lim_c2 in limit_crowd:
			if helper.is_holder(lim_c2.get_instance_id()):
				lim_retained8.append(lim_c2.get_instance_id())
		if helper.is_holder(person.get_instance_id()):
			lim_retained8.append(person.get_instance_id())
	var limit_retained_ok: bool = limit8_ok and lim_retained8.size() == 8
	for lim_rid in lim_retained8:
		if not bool(lim_always.get(lim_rid, false)):
			limit_retained_ok = false
	# 8 -> 16: the same eight stay holders, eight more join; 16 is a
	# real effective cap here (33+ eligible walkers), settling at 16.
	view.options.person_walk_max_animated = 16
	deadline = Time.get_ticks_msec() + 8000
	var limit16_ok := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var lim_track16: Node3D = view.payloads.get(limit_crowd[20].get_instance_id())
		if lim_track16 != null:
			view.camera.global_position = lim_track16.global_position + Vector3(0.0, 0.5, 2.2)
			view.camera.look_at(lim_track16.global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP)
			view.model_lod.update(720.0, true)
		helper = view.get("_person_walk")
		if helper != null and helper.slot_count() == 16:
			limit16_ok = true
			break
	if limit16_ok and helper != null:
		for lim_rid2 in lim_retained8:
			if not helper.is_holder(int(lim_rid2)):
				limit16_ok = false
	# Zero crossing, shader: no slots or walk materials, and the
	# recreated near figure keeps its LOD level from the first sync.
	var lim_pm_pre: Node3D = view.payloads.get(person.get_instance_id())
	var lim_lod_before := -1
	if lim_pm_pre != null:
		lim_lod_before = int(lim_pm_pre.get_meta("lod_level", -1))
	view.options.person_walk_max_animated = 0
	deadline = Time.get_ticks_msec() + 6000
	var limit0_shader_ok := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		helper = view.get("_person_walk")
		var lim_pm: Node3D = view.payloads.get(person.get_instance_id())
		if view._walk_mode_effective() == "" \
				and (helper == null or helper.slot_count() == 0) \
				and _count_walk_materials(view, limit_crowd) == 0 \
				and lim_pm != null and lim_pm.get_child(0) is MeshInstance3D \
				and int(lim_pm.get_meta("lod_level", -1)) == lim_lod_before:
			limit0_shader_ok = true
			break
	# Zero crossing, rigid parts: pivots gone, body stays child 0, the
	# wish bubble survives the recreate, LOD level preserved.
	view.options.person_walk_request = "rigid"
	view.options.person_walk_max_animated = 32
	deadline = Time.get_ticks_msec() + 8000
	var limit_rigid_on := false
	var lim_pilot: Main.Cargo = limit_crowd[0]
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var lim_track_r: Node3D = view.payloads.get(lim_pilot.get_instance_id())
		if lim_track_r != null:
			view.camera.global_position = lim_track_r.global_position + Vector3(0.0, 0.5, 2.2)
			view.camera.look_at(lim_track_r.global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP)
			view.model_lod.update(720.0, true)
		var lim_pilot_model: Node3D = view.payloads.get(lim_pilot.get_instance_id())
		if lim_pilot_model != null and _rigid_pivots_of(lim_pilot_model).size() == 2:
			limit_rigid_on = true
			break
	var lim_pilot_lod_before := -1
	var lim_pilot_model2: Node3D = view.payloads.get(lim_pilot.get_instance_id())
	if lim_pilot_model2 != null:
		lim_pilot_lod_before = int(lim_pilot_model2.get_meta("lod_level", -1))
	view.options.person_walk_max_animated = 0
	deadline = Time.get_ticks_msec() + 6000
	var limit0_rigid_ok := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		helper = view.get("_person_walk")
		var lim_pm2: Node3D = view.payloads.get(lim_pilot.get_instance_id())
		if lim_pm2 == null:
			continue
		var lim_bubble_ok := false
		for lim_child in lim_pm2.get_children():
			if lim_child is Sprite3D:
				lim_bubble_ok = true
		if view._walk_mode_effective() == "" \
				and (helper == null or helper.slot_count() == 0) \
				and _count_walk_materials(view, limit_crowd) == 0 \
				and _rigid_pivots_of(lim_pm2).is_empty() \
				and lim_pm2.get_child(0) is MeshInstance3D and lim_bubble_ok \
				and int(lim_pm2.get_meta("lod_level", -1)) == lim_pilot_lod_before:
			limit0_rigid_ok = true
			break
	view.options.person_walk_request = "shader"
	view.options.person_walk_max_animated = 32
	for lim_extra2 in limit_crowd:
		world._cargo.erase(lim_extra2)
		lim_extra2.queue_free()
	view.sync()
	view.sync()
	print("LIMITPROBE norm=%s cap32=%s holders32=%d retained=%s limit16=%s zero_shader=%s rigid_on=%s zero_rigid=%s" % [
		limit_norm_ok, limit32_ok, lim_holders32.size(), limit_retained_ok,
		limit16_ok, limit0_shader_ok, limit_rigid_on, limit0_rigid_ok])
	check.call(limit_norm_ok and limit32_ok and lim_holders32.size() >= 32 \
			and limit_retained_ok and limit16_ok \
			and limit0_shader_ok and limit_rigid_on and limit0_rigid_ok,
		"The configurable animated limit normalizes 0/8/16/32 (hard ceiling 32), saturates at 32 with 33+ walkers, a live decrease to 8 keeps the nearest holders continuously (no retained holder is evicted during the fade), raising to 16 keeps them and settles at the real cap 16, and the zero crossing in both techniques leaves no slots, materials or pivots while preserving body order, the wish bubble and the LOD level")
	view.options.person_walk_request = "off"
	view.sync()
	view.sync()


## One live cargo person for the rigid integration scenario.
static func _rigid_person(world, look: int, color: Color, at: Vector2, walk_to: Vector2) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = color
	item.look = look
	world._cargo_layer.add_child(item)
	world._cargo.append(item)
	item.place(world._cargo_layer, at, false)
	item.walk_to(walk_to, at.distance_to(walk_to) / 70.0)
	return item


## Lowest point of a rigid figure in world Y over body+leg submeshes,
## through the nodes' real global transforms (pivots included).
static func _rigid_min_y(model: Node3D) -> float:
	var best := INF
	var parts: Array = []
	var body := model.get_child(0) as MeshInstance3D
	if body != null:
		parts.append(body)
	for pivot in _rigid_pivots_of(model):
		var leg := pivot.get_child(0) as MeshInstance3D
		if leg != null:
			parts.append(leg)
	for inst in parts:
		var verts: PackedVector3Array = inst.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var xf: Transform3D = inst.global_transform
		for v in verts:
			best = minf(best, (xf * v).y)
	return best


## VI-A2 live-view scenario: PowerVR gate scope, submesh sharing, pilot
## restriction, ground contact through the gait, first-person hiding, LOD
## 2 drop and return, settle back to one mesh, and runtime mode switches.
## Restores the view to the default off state.
static func _rigid_integration_checks(view, world, people, tree, check: Callable) -> void:
	var compat_before: bool = view.shadow_compatibility
	# PowerVR scope: with the workaround flag forced on, the rigid
	# technique is effective and bakes UV2 while the shader factory stays
	# blocked and creates nothing.
	view.options.person_walk_request = "rigid"
	view.get("_person_walk_materials").clear()
	view.shadow_compatibility = true
	var mats_before: int = view.get("_person_walk_materials").size()
	check.call(view._walk_technique() == PersonWalk.TECHNIQUE_RIGID
		and PersonWalk.pick_technique("shader", true) == PersonWalk.TECHNIQUE_RIGID
		and view._walk_mode_effective() == "rigid" and view.model_lod._walk_on()
		and view.person_walk_material() == null
		and view.get("_person_walk_materials").size() == mats_before,
		"Rigid mode is effective on a PowerVR-workaround device while the shader stays blocked and uncreated")
	view.sync()
	view.sync()
	var shirt := Color("cf825b")
	var w1: Main.Cargo = _rigid_person(world, 0, shirt, Vector2(500, 340), Vector2(3500, 340))
	var w2: Main.Cargo = _rigid_person(world, 0, shirt, Vector2(500, 380), Vector2(3500, 380))
	var skirt: Main.Cargo = _rigid_person(world, 2, Color("648fc0"), Vector2(500, 420), Vector2(3500, 420))
	var other: Main.Cargo = _rigid_person(world, 1, shirt, Vector2(500, 460), Vector2(3500, 460))
	view.sync()
	await tree.process_frame
	view.sync()
	var mid: Node3D = view.payloads.get(w1.get_instance_id())
	if mid != null:
		var mid2: Node3D = view.payloads.get(w2.get_instance_id())
		var centre: Vector3 = mid.global_position
		if mid2 != null:
			centre = (centre + mid2.global_position) * 0.5
		view.camera.global_position = centre + Vector3(0.0, 0.7, 1.7)
		view.camera.look_at(centre + Vector3(0.0, 0.2, 0.0), Vector3.UP)
		view.model_lod.update(720.0, true)
		view.sync()
	# The forced workaround flag proved its point; the rest of the
	# scenario runs with the device flag as found.
	view.shadow_compatibility = compat_before
	var deadline := Time.get_ticks_msec() + 9000
	var pivots_ready := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var m1: Node3D = view.payloads.get(w1.get_instance_id())
		var m2: Node3D = view.payloads.get(w2.get_instance_id())
		var mskirt: Node3D = view.payloads.get(skirt.get_instance_id())
		if m1 != null and m2 != null and mskirt != null \
				and _rigid_pivots_of(m1).size() == 2 and _rigid_pivots_of(m2).size() == 2 \
				and _rigid_pivots_of(mskirt).size() == 2:
			pivots_ready = true
			break
	check.call(pivots_ready, "C and the skirt look walk on rigid parts in the live view")
	var helper = view._walk_helper()
	var model1: Node3D = view.payloads.get(w1.get_instance_id())
	var model2: Node3D = view.payloads.get(w2.get_instance_id())
	var shared_ok := false
	var builds_after := -1
	if model1 != null and model2 != null and _rigid_pivots_of(model1).size() == 2 and _rigid_pivots_of(model2).size() == 2:
		var body1: Mesh = (model1.get_child(0) as MeshInstance3D).mesh
		var body2: Mesh = (model2.get_child(0) as MeshInstance3D).mesh
		var leg1: Mesh = (_rigid_pivots_of(model1)[0].get_child(0) as MeshInstance3D).mesh
		var leg2: Mesh = (_rigid_pivots_of(model2)[0].get_child(0) as MeshInstance3D).mesh
		shared_ok = body1 == body2 and leg1 == leg2 and leg1 != body1
		builds_after = helper.rigid_mesh_builds if helper != null else -1
		for i in 20:
			await tree.process_frame
			view.sync()
	check.call(shared_ok and helper != null and helper.rigid_mesh_builds == builds_after
		and helper.rigid_cache_bytes() > 0,
		"Same-variant rigid figures share submesh objects and build no new meshes between frames")
	# VI-B: the pilot gate is gone — a formerly non-pilot look (kluk,
	# look 1) now walks on rigid parts in the live view too. (It starts
	# behind the shared camera, which puts it at LOD 2; move the camera
	# to it first, as the removal section below does for its walker.)
	var other_model0: Node3D = view.payloads.get(other.get_instance_id())
	if other_model0 != null:
		view.camera.global_position = other_model0.global_position + Vector3(0.0, 0.6, 2.2)
		view.camera.look_at(other_model0.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
		view.model_lod.update(720.0, true)
		view.sync()
	deadline = Time.get_ticks_msec() + 6000
	var other_ready := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var om: Node3D = view.payloads.get(other.get_instance_id())
		if om != null and _rigid_pivots_of(om).size() == 2:
			other_ready = true
			break
	var model_other: Node3D = view.payloads.get(other.get_instance_id())
	check.call(other_ready and model_other != null and model_other.get_child_count() == 3
		and (model_other.get_child(0) as MeshInstance3D).material_override == view.vertex_material(),
		"A formerly non-pilot look (look 1) walks on rigid parts in the live view (VI-B gate removed)")
	# still_character stamps the same normalized look/dress metadata as
	# character() (diagnostics; rigid eligibility is mesh-decided now).
	var still_nonpilot: Node3D = view.model_lod.still_character("person", shirt, 1)
	var still_pilot: Node3D = view.model_lod.still_character("person", shirt, 0)
	var still_dress: int = Outfits.normalize_dress(1, Outfits.dress_for(view.season, view.christmas))
	check.call(still_nonpilot != null and int(still_nonpilot.get_meta("character_look", -1)) == 1
		and int(still_nonpilot.get_meta("character_dress", -1)) == still_dress
		and still_pilot != null and int(still_pilot.get_meta("character_look", -1)) == 0,
		"still_character carries the normalized look/dress metadata")
	if still_nonpilot != null: still_nonpilot.free()
	if still_pilot != null: still_pilot.free()
	# Ground contact through the gait, sampled over the real submeshes
	# and node transforms at extremes and at the passing point.
	var extreme_max := -1.0
	var passing_max := -1.0
	var contact_min := 1.0
	var extreme_n := 0
	var passing_n := 0
	deadline = Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < deadline and (extreme_n < 2 or passing_n < 2):
		await tree.process_frame
		view.sync()
		var cmodel: Node3D = view.payloads.get(w1.get_instance_id())
		var cpose = view.get("_live_payload_poses").get(w1.get_instance_id())
		if cmodel == null or cpose == null or _rigid_pivots_of(cmodel).size() != 2:
			continue
		var strength_now: float = helper.strength_of(w1.get_instance_id()) if helper != null else 0.0
		if strength_now <= 0.9:
			continue
		var rot: float = absf((_rigid_pivots_of(cmodel)[0] as Node3D).rotation.z)
		var clearance: float = _rigid_min_y(cmodel) - cpose.height
		contact_min = minf(contact_min, clearance)
		if rot > 0.45:
			extreme_max = maxf(extreme_max, clearance)
			extreme_n += 1
		elif rot < 0.05:
			passing_max = maxf(passing_max, clearance)
			passing_n += 1
	check.call(extreme_n > 0 and passing_n > 0 and extreme_max <= 0.012 and passing_max <= 0.012 and contact_min >= -0.006,
		"Rigid feet touch at extremes and passing without penetrating")
	# First-person hiding releases the parts; clearing the subject brings
	# them back while the figure keeps walking.
	view.set_cab_subject(w2.get_instance_id())
	deadline = Time.get_ticks_msec() + 4000
	var hidden_plain := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var hmodel: Node3D = view.payloads.get(w2.get_instance_id())
		if hmodel != null and _rigid_pivots_of(hmodel).is_empty() and hmodel.get_child_count() == 1:
			hidden_plain = true
			break
	view.set_cab_subject(0)
	deadline = Time.get_ticks_msec() + 4000
	var back_parts := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var bmodel: Node3D = view.payloads.get(w2.get_instance_id())
		if bmodel != null and _rigid_pivots_of(bmodel).size() == 2:
			back_parts = true
			break
	check.call(hidden_plain and back_parts,
		"First-person hiding drops the rigid parts to one mesh and clearing it restores them")
	# LOD 2 mid-walk: one plain mesh; close again and the parts return.
	model1 = view.payloads.get(w1.get_instance_id())
	if model1 != null:
		view.camera.global_position = model1.global_position + Vector3(0.0, 1.0, 40.0)
		view.camera.look_at(model1.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	view.sync()
	model1 = view.payloads.get(w1.get_instance_id())
	var lod2_plain: bool = model1 != null and int(model1.get_meta("lod_level", 0)) == 2 \
		and _rigid_pivots_of(model1).is_empty() and model1.get_child_count() == 1 \
		and (model1.get_child(0) as MeshInstance3D).material_override == view.vertex_material() \
		and (helper == null or helper.rendered_strength(w1.get_instance_id(), model1) == 0.0)
	check.call(lod2_plain, "At LOD 2 a rigid walker is one plain mesh with no rendered walk strength")
	if model1 != null:
		view.camera.global_position = model1.global_position + Vector3(0.0, 0.6, 2.2)
		view.camera.look_at(model1.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	deadline = Time.get_ticks_msec() + 6000
	var lod0_parts := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var lmodel: Node3D = view.payloads.get(w1.get_instance_id())
		if lmodel != null and _rigid_pivots_of(lmodel).size() == 2:
			lod0_parts = true
			break
	check.call(lod0_parts, "Back below LOD 2 the rigid parts return while walking")
	# Live LOD 0 -> 1 -> 0 on the same walker: parts follow the template
	# level (different body mesh at LOD 1, the original object back at 0).
	model1 = view.payloads.get(w1.get_instance_id())
	var lod0_body: Mesh = (model1.get_child(0) as MeshInstance3D).mesh if model1 != null else null
	# Deferred release across the LOD swap: request the lod0 source's
	# release while two walkers draw from it (refused + pending), swap w1
	# to LOD 1 (its detach must not complete it — w2 still holds lod0).
	var w1_state0 = helper.get("_states").get(w1.get_instance_id()) if helper != null else null
	var lod0_src: Mesh = w1_state0.rigid_source_mesh if w1_state0 != null else null
	var pending_refused: bool = lod0_src != null and helper != null and not helper.release_rigid_source(lod0_src)
	view.model_lod.set_character_lod(model1, 1)
	deadline = Time.get_ticks_msec() + 6000
	var lod1_parts := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var m1_lod: Node3D = view.payloads.get(w1.get_instance_id())
		if m1_lod != null and int(m1_lod.get_meta("lod_level", 0)) == 1 \
				and _rigid_pivots_of(m1_lod).size() == 2 \
				and (m1_lod.get_child(0) as MeshInstance3D).mesh != lod0_body \
				and helper != null and helper.rendered_strength(w1.get_instance_id(), m1_lod) > 0.0:
			lod1_parts = true
			break
	check.call(lod1_parts, "At LOD 1 the walker keeps rigid parts split from the LOD 1 template")
	check.call(pending_refused and helper != null and lod0_src != null and helper.rigid_cached_sources().has(lod0_src),
		"The deferred lod0 release stays pending while the second walker still draws from it")
	view.model_lod.set_character_lod(model1, 0)
	deadline = Time.get_ticks_msec() + 6000
	var lod0_again := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var m0_lod: Node3D = view.payloads.get(w1.get_instance_id())
		if m0_lod != null and int(m0_lod.get_meta("lod_level", 0)) == 0 \
				and _rigid_pivots_of(m0_lod).size() == 2 \
				and (m0_lod.get_child(0) as MeshInstance3D).mesh == lod0_body:
			lod0_again = true
			break
	check.call(lod0_again, "Back at LOD 0 the original body submesh object returns")
	# Tap hop on an active rigid holder. cargo.is_walking_route() is
	# false during a hop, so the walk strength decays and the pivots are
	# released mid-hop and re-attached after landing. The model's lift
	# above the surface is ground_lift + pose.hop - walk_corr, with
	# walk_corr = (ground_lift + pose.walk_bob) * rendered strength, so
	# at the hop peak (strength decayed) the lift must match that
	# expected contribution with the ground lift measured independently
	# on the same figure once standing still.
	var hop_base_max := 0.0
	var hop_holder_seen := false
	deadline = Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var bpose = view.get("_live_payload_poses").get(w2.get_instance_id())
		var bmodel: Node3D = view.payloads.get(w2.get_instance_id())
		if bpose != null and bmodel != null:
			hop_base_max = maxf(hop_base_max, bpose.hop - bpose.walk_bob)
			if _rigid_pivots_of(bmodel).size() == 2 \
					and helper != null and helper.strength_of(w2.get_instance_id()) > 0.9:
				hop_holder_seen = true
	var hop_started: bool = w2.hop()
	deadline = Time.get_ticks_msec() + 4000
	var hop_pivots_back := false
	var hop_peak_pure := 0.0
	var hop_peak_lift := 0.0
	var hop_peak_hop := 0.0
	var hop_peak_bob := 0.0
	var hop_peak_rendered := 1.0
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var hmodel2: Node3D = view.payloads.get(w2.get_instance_id())
		var hpose = view.get("_live_payload_poses").get(w2.get_instance_id())
		if hmodel2 == null or hpose == null or helper == null:
			continue
		var rendered: float = helper.rendered_strength(w2.get_instance_id(), hmodel2)
		var pure_hop: float = hpose.hop - hpose.walk_bob
		if pure_hop > 0.12 and rendered < 0.1 and pure_hop > hop_peak_pure:
			hop_peak_pure = pure_hop
			hop_peak_lift = hmodel2.global_position.y - hpose.height
			hop_peak_hop = hpose.hop
			hop_peak_bob = hpose.walk_bob
			hop_peak_rendered = rendered
		if hop_peak_pure > hop_base_max + 0.05 and w2.hop_left <= 0.0 \
				and _rigid_pivots_of(hmodel2).size() == 2 \
				and helper.strength_of(w2.get_instance_id()) > 0.9:
			hop_pivots_back = true
			break
	# Standing still, the same figure's lift above the surface is exactly
	# its ground lift (no hop, no walk correction).
	w2.place(world._cargo_layer, w2.position, false)
	deadline = Time.get_ticks_msec() + 5000
	var hop_ground_lift := -1.0
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var smodel2: Node3D = view.payloads.get(w2.get_instance_id())
		var spose = view.get("_live_payload_poses").get(w2.get_instance_id())
		if smodel2 != null and spose != null and w2.hop_left <= 0.0 \
				and _rigid_pivots_of(smodel2).is_empty() \
				and spose.hop <= 0.001 and spose.walk_bob <= 0.001:
			hop_ground_lift = smodel2.global_position.y - spose.height
			break
	var hop_expected: float = hop_ground_lift * (1.0 - hop_peak_rendered) \
		- hop_peak_bob * hop_peak_rendered + hop_peak_hop
	# Walk on again: the sections below (holder removal, mode switch)
	# expect this figure still walking with its pivots attached.
	w2.walk_to(Vector2(w2.position.x + 2500.0, w2.position.y), 2500.0 / 70.0)
	deadline = Time.get_ticks_msec() + 6000
	var hop_walking_again := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var rmodel: Node3D = view.payloads.get(w2.get_instance_id())
		if rmodel != null and _rigid_pivots_of(rmodel).size() == 2 \
				and helper != null and helper.strength_of(w2.get_instance_id()) > 0.9:
			hop_walking_again = true
			break
	check.call(hop_started and hop_holder_seen and hop_pivots_back \
			and hop_peak_pure > hop_base_max + 0.05 and hop_ground_lift >= 0.0 \
			and absf(hop_peak_lift - hop_expected) < 0.012 and hop_walking_again,
		"A tap hop lifts a rigid holder by the expected hop amount and the pivots return after landing")
	# VI-A3 gait experiment: the shaped profiles keep amplitude and the
	# body_drop range (ground contact by construction) and steepen the
	# passing slope; live, the cubic swing must reach the applied state
	# and a 3 degree torso sway must pitch the rigid body mesh about
	# the hip pivot only while enabled (default profile is cubic,
	# user-approved; sway default stays 0).
	var gait_amp_ok := true
	var gait_slope := {}
	for prof in ["baseline", "flat", "cubic"]:
		if absf(absf(PersonWalk.swing_for(0.0, 1.0, prof)) - 1.0) > 0.000001:
			gait_amp_ok = false
		var dd := 0.001
		gait_slope[prof] = absf(PersonWalk.swing_for(0.5 - dd, 1.0, prof) \
			- PersonWalk.swing_for(0.5 + dd, 1.0, prof)) / (2.0 * dd)
	var gait_drop_range := {}
	for prof in ["baseline", "flat", "cubic"]:
		var lo := 1e9
		var hi := -1e9
		for i in 200:
			var v: float = PersonWalk.body_drop(PersonWalk.swing_for(float(i) / 100.0, 1.0, prof))
			lo = minf(lo, v)
			hi = maxf(hi, v)
		gait_drop_range[prof] = hi - lo
	var gait_default_ok: bool = RenderOptions.gameplay().person_gait_profile == "cubic" \
		and RenderOptions.gameplay().person_torso_sway_deg == 0.0 \
		and PersonWalk.new().gait_profile == "cubic"
	var gait_unit_ok: bool = gait_default_ok and gait_amp_ok \
		and absf(float(gait_slope["baseline"]) - PI) < 0.01 \
		and absf(float(gait_slope["flat"]) - 1.5 * PI) < 0.02 \
		and absf(float(gait_slope["cubic"]) - 1.5 * PI) < 0.02 \
		and absf(float(gait_drop_range["flat"]) - float(gait_drop_range["baseline"])) < 0.0015 \
		and absf(float(gait_drop_range["cubic"]) - float(gait_drop_range["baseline"])) < 0.0015
	var w4: Main.Cargo = _rigid_person(world, 0, shirt, Vector2(500, 500), Vector2(3500, 500))
	w4.walk_to(Vector2(30000, 500), 29500.0 / 210.0)
	view.sync()
	var gm0: Node3D = view.payloads.get(w4.get_instance_id())
	if gm0 != null:
		view.camera.global_position = gm0.global_position + Vector3(0.0, 0.6, 2.2)
		view.camera.look_at(gm0.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	# Switch the gait switches through an options copy (the copy must
	# carry the walk request and feed the helper like the original).
	var gait_opts = view.options.copy()
	gait_opts.person_gait_profile = "cubic"
	gait_opts.person_torso_sway_deg = 3.0
	view.options = gait_opts
	deadline = Time.get_ticks_msec() + 8000
	var gait_live_ok := false
	var gait_rigid_ok := false
	var gait_body_ok := false
	var torso_max_deg := 0.0
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var gmodel: Node3D = view.payloads.get(w4.get_instance_id())
		var gpose = view.get("_live_payload_poses").get(w4.get_instance_id())
		if gmodel == null or gpose == null or helper == null \
				or _rigid_pivots_of(gmodel).size() != 2:
			continue
		var body_inst: MeshInstance3D = gmodel.get_child(0)
		torso_max_deg = maxf(torso_max_deg, absf(rad_to_deg(body_inst.transform.basis.get_euler().z)))
		var strength_now: float = helper.strength_of(w4.get_instance_id())
		var expect_cubic: float = PersonWalk.swing_for_distance(gpose.walk_distance, strength_now, "cubic")
		var expect_base: float = PersonWalk.swing_for_distance(gpose.walk_distance, strength_now, "baseline")
		if absf(expect_cubic - expect_base) > 0.08:
			var states: Dictionary = helper.get("_states")
			var gst = states.get(w4.get_instance_id())
			if gst != null and absf(float(gst.sent_swing) - expect_cubic) < 0.01:
				gait_live_ok = true
				# The rigid pivot must pose exactly limb_transform of
				# the same cubic swing value (shader/rigid parity).
				var gpivots: Array = _rigid_pivots_of(gmodel)
				var gpv: Node3D = gpivots[0]
				var gside := int(gpv.get_meta("rigid_leg", 1))
				var gcode: int = PersonWalk.Rig.PART_LEG_ZPOS if gside > 0 else PersonWalk.Rig.PART_LEG_ZNEG
				var gexpect_t: Transform3D = PersonWalk.Rig.limb_transform(gcode, expect_cubic)
				if absf(gpv.transform.basis.get_euler().x - gexpect_t.basis.get_euler().x) < 0.02:
					gait_rigid_ok = true
				# The whole body transform (origin X/Y included) must
				# match base + sway rotation about the hip + body_drop.
				if gst.rigid_body_base_valid:
					var gbase: Transform3D = gst.rigid_body_base
					var gdrop: float = -PersonWalk.body_drop(expect_cubic)
					var grot := Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(3.0) * expect_cubic)
					var ghip := Vector3(0.0, PersonWalk.HIP_HEIGHT, 0.0)
					var gorigin: Vector3 = gbase.basis * (ghip + Vector3(0.0, gdrop, 0.0) - grot * ghip)
					gorigin.x += gbase.origin.x
					gorigin.z += gbase.origin.z
					var gexpect_body := Transform3D(gbase.basis * grot, gorigin)
					if body_inst.transform.origin.distance_to(gexpect_body.origin) < 0.0005 \
							and absf(body_inst.transform.basis.get_euler().z - gexpect_body.basis.get_euler().z) < 0.002:
						gait_body_ok = true
		if gait_live_ok and torso_max_deg > 2.2:
			break
	view.options.person_torso_sway_deg = 0.0
	view.options.person_gait_profile = "cubic"
	deadline = Time.get_ticks_msec() + 4000
	var sway_off_ok := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var gmodel2: Node3D = view.payloads.get(w4.get_instance_id())
		if gmodel2 != null and _rigid_pivots_of(gmodel2).size() == 2:
			var body2: MeshInstance3D = gmodel2.get_child(0)
			if absf(rad_to_deg(body2.transform.basis.get_euler().z)) < 0.2:
				sway_off_ok = true
				break
	# Deterministic full-transform checks at a fixed nonzero phase:
	# pose the helper directly at phase 0.25 with sway on, repeat LOD
	# 0<->1 swaps on the same node (the single-sway transform must not
	# accumulate), then drop to LOD 2 (release must restore the whole
	# pre-attach body transform, origin X included).
	view.options.person_torso_sway_deg = 3.0
	var gait_fixed_ok := true
	var gait_release_ok := false
	var gf_base := Transform3D()
	var gf_base_saved := false
	for gf_lod in [1, 0, 1, 0]:
		var gf_model: Node3D = view.payloads.get(w4.get_instance_id())
		if gf_model != null:
			view.model_lod.set_character_lod(gf_model, gf_lod)
		deadline = Time.get_ticks_msec() + 4000
		var gf_ready := false
		while Time.get_ticks_msec() < deadline:
			await tree.process_frame
			view.sync()
			gf_model = view.payloads.get(w4.get_instance_id())
			if gf_model != null and _rigid_pivots_of(gf_model).size() == 2:
				gf_ready = true
				break
		if not gf_ready or helper == null:
			gait_fixed_ok = false
			break
		var gf_states: Dictionary = helper.get("_states")
		var gf_st = gf_states.get(w4.get_instance_id())
		if gf_st == null or not gf_st.rigid_body_base_valid:
			gait_fixed_ok = false
			break
		gf_base = gf_st.rigid_body_base
		gf_base_saved = true
		helper.update(_walk_pose(w4.get_instance_id(), true, 0.25), gf_model, 0.05, true, null, view.vertex_material(), false, PersonWalk.TECHNIQUE_RIGID)
		var gf_swing: float = PersonWalk.swing_for(0.25, helper.strength_of(w4.get_instance_id()), "cubic")
		var gf_rot := Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(3.0) * gf_swing)
		var gf_hip := Vector3(0.0, PersonWalk.HIP_HEIGHT, 0.0)
		var gf_drop: float = -PersonWalk.body_drop(gf_swing)
		var gf_origin: Vector3 = gf_base.basis * (gf_hip + Vector3(0.0, gf_drop, 0.0) - gf_rot * gf_hip)
		gf_origin.x += gf_base.origin.x
		gf_origin.z += gf_base.origin.z
		var gf_body: MeshInstance3D = gf_model.get_child(0)
		if gf_body.transform.origin.distance_to(gf_origin) > 0.0005 \
				or absf(gf_body.transform.basis.get_euler().z - (gf_base.basis * gf_rot).get_euler().z) > 0.002:
			gait_fixed_ok = false
			break
	if gait_fixed_ok and gf_base_saved and helper != null:
		var gf_model2: Node3D = view.payloads.get(w4.get_instance_id())
		if gf_model2 != null:
			view.camera.global_position = gf_model2.global_position + Vector3(0.0, 25.0, 45.0)
			view.camera.look_at(gf_model2.global_position, Vector3.UP)
			view.model_lod.update(720.0, true)
		deadline = Time.get_ticks_msec() + 5000
		while Time.get_ticks_msec() < deadline:
			await tree.process_frame
			view.sync()
			view.model_lod.update(720.0, true)
			var gf_model3: Node3D = view.payloads.get(w4.get_instance_id())
			if gf_model3 != null and _rigid_pivots_of(gf_model3).is_empty():
				var gf_body2: MeshInstance3D = gf_model3.get_child(0)
				if gf_body2.transform.origin.distance_to(gf_base.origin) < 0.0005 \
						and absf(gf_body2.transform.basis.get_euler().z - gf_base.basis.get_euler().z) < 0.002:
					gait_release_ok = true
				break
	view.options.person_torso_sway_deg = 0.0
	# Shader parity of the same swing value is covered above by the
	# DTO-phase uniform check ("Walking applies the walk material and
	# sends the DTO-phase swing (default cubic profile)"): both
	# techniques consume the one swing PersonWalk computes per pose,
	# here proven equal to swing_for_distance(..., "cubic") live and
	# posed into the rigid pivot by limb_transform of that value.
	world._cargo.erase(w4)
	w4.queue_free()
	view.sync()
	view.sync()
	print("GAITPROBE unit=%s default=%s slopes=%s drop_ranges=%s live=%s rigid=%s body=%s fixed=%s release=%s torso_max_deg=%.2f sway_off=%s" % [
		gait_unit_ok, gait_default_ok, gait_slope, gait_drop_range, gait_live_ok, gait_rigid_ok, gait_body_ok, gait_fixed_ok, gait_release_ok, torso_max_deg, sway_off_ok])
	check.call(gait_unit_ok and gait_live_ok and gait_rigid_ok and gait_body_ok and gait_fixed_ok and gait_release_ok \
			and torso_max_deg > 2.2 and torso_max_deg < 4.0 and sway_off_ok,
		"VI-A3 gait defaults to cubic with no sway, profiles keep amplitude and body_drop range with a steeper passing slope, the cubic swing reaches the applied state live and poses the rigid pivot by limb_transform of the same value, the full sway body transform holds at a fixed phase across repeated LOD 0<->1 swaps without accumulating and is restored whole on LOD 2 release, and a 3 degree torso sway pitches the rigid body about the hip only while enabled")
	# VI-B: a season change while rigid-walking rebuilds the figure in the
	# new dress, the old model (and its pivots) goes away, slots stay within
	# the single shared cap, and every holder really carries its two pivots.
	# A fresh backpack walker (look 9) drives this: the gait section above
	# leaves the long-running w1 without a payload for stretches.
	var season_before := String(view.season)
	var w5: Main.Cargo = _rigid_person(world, 9, shirt, Vector2(500, 540), Vector2(3500, 540))
	view.sync()
	await tree.process_frame
	view.sync()
	var w5_model0: Node3D = view.payloads.get(w5.get_instance_id())
	if w5_model0 != null:
		view.camera.global_position = w5_model0.global_position + Vector3(0.0, 0.6, 2.2)
		view.camera.look_at(w5_model0.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
		view.model_lod.update(720.0, true)
		view.sync()
	deadline = Time.get_ticks_msec() + 6000
	var season_old_model: Node3D = null
	var season_captured := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var pre: Node3D = view.payloads.get(w5.get_instance_id())
		if pre != null and _rigid_pivots_of(pre).size() == 2 \
				and int(pre.get_meta("character_dress", -1)) != 4:
			season_old_model = pre
			season_captured = true
			break
	view.season = "winter"
	deadline = Time.get_ticks_msec() + 9000
	var season_swapped := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var smod: Node3D = view.payloads.get(w5.get_instance_id())
		if smod != null and smod != season_old_model \
				and int(smod.get_meta("character_dress", -1)) == 4 \
				and _rigid_pivots_of(smod).size() == 2:
			season_swapped = true
			break
	# The swap frees the old model at frame end and other holders reattach
	# on later syncs (sliced dress swaps): poll until the dust settles.
	deadline = Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var settled: bool = season_old_model == null or not is_instance_valid(season_old_model)
		if settled and helper != null:
			for hid2 in helper.holder_ids():
				var hmodel2: Node3D = view.payloads.get(hid2)
				if hmodel2 == null or _rigid_pivots_of(hmodel2).size() != 2:
					settled = false
					break
		if settled:
			break
	var holders_sound: bool = helper != null and helper.slot_count() <= view._walk_animated_limit()
	if holders_sound and helper != null:
		for hid in helper.holder_ids():
			var hmodel: Node3D = view.payloads.get(hid)
			if hmodel == null or _rigid_pivots_of(hmodel).size() != 2:
				holders_sound = false
				break
	# A freed model compares equal to null in GDScript, so the capture is
	# tracked by flag: captured before the swap, invalid after it is the
	# assertion (the variable itself reads null once freed).
	check.call(season_swapped and season_captured and not is_instance_valid(season_old_model)
		and holders_sound,
		"Season change while rigid-walking swaps the dress, frees the old pivots/model and keeps every holder sound")
	view.season = season_before
	deadline = Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var rmod: Node3D = view.payloads.get(w5.get_instance_id())
		if rmod != null and int(rmod.get_meta("character_dress", -1)) != 4 \
				and _rigid_pivots_of(rmod).size() == 2:
			break
	world._cargo.erase(w5)
	w5.queue_free()
	view.sync()
	view.sync()
	# Removing an active holder releases its slot cleanly.
	var w3: Main.Cargo = _rigid_person(world, 0, shirt, Vector2(500, 500), Vector2(3500, 500))
	view.sync()
	var m3_start: Node3D = view.payloads.get(w3.get_instance_id())
	if m3_start != null:
		view.camera.global_position = m3_start.global_position + Vector3(0.0, 0.6, 2.2)
		view.camera.look_at(m3_start.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	deadline = Time.get_ticks_msec() + 6000
	var w3_ready := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var m3: Node3D = view.payloads.get(w3.get_instance_id())
		if m3 != null and _rigid_pivots_of(m3).size() == 2:
			w3_ready = true
			break
	var slots_before_removal: int = helper.slot_count() if helper != null else -1
	var w3_id: int = w3.get_instance_id()
	world._cargo.erase(w3)
	w3.queue_free()
	await tree.process_frame
	view.sync()
	view.sync()
	check.call(w3_ready and slots_before_removal >= 0 and helper != null \
		and not helper.is_holder(w3_id) and helper.slot_count() == slots_before_removal - 1 \
		and view.payloads.get(w3_id) == null,
		"Removing an active rigid holder frees its slot and its payload")
	# Stop: the figure settles back to exactly one template mesh.
	w1.place(world._cargo_layer, w1.position, false)
	deadline = Time.get_ticks_msec() + 5000
	var settled_single := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var smodel: Node3D = view.payloads.get(w1.get_instance_id())
		if smodel == null:
			continue
		var shelp = view.get("_person_walk")
		if _rigid_pivots_of(smodel).is_empty() and smodel.get_child_count() == 1 \
				and (shelp == null or not shelp.has_state(w1.get_instance_id())):
			var template: Dictionary = view.model_lod.mesh("person", shirt, int(smodel.get_meta("lod_level", 0)), 0)
			settled_single = (smodel.get_child(0) as MeshInstance3D).mesh == template.mesh \
				and (smodel.get_child(0) as MeshInstance3D).material_override == view.vertex_material()
			break
	check.call(settled_single, "After stopping, a rigid figure is back to its single template mesh and plain material")
	# Runtime mode switch rigid -> shader -> off recreates the models each
	# time and never leaves pivots or slots behind.
	var rigid_model: Node3D = view.payloads.get(w2.get_instance_id())
	view.options.person_walk_request = "off"
	view.options.person_walk_request = "shader"
	view.sync()
	view.sync()
	var shader_model: Node3D = view.payloads.get(w2.get_instance_id())
	var switched_shader: bool = shader_model != null and shader_model != rigid_model \
		and _rigid_pivots_of(shader_model).is_empty()
	# After the switch the still-walking figure must really be drawn by
	# the walk shader (material on the instance), not merely recreated
	# on a plain static mesh. (Camera back to the walker first: the
	# removal section left it far away, which keeps the figure at LOD 2.)
	var shader_cam_model: Node3D = view.payloads.get(w2.get_instance_id())
	if shader_cam_model != null:
		view.camera.global_position = shader_cam_model.global_position + Vector3(0.0, 0.6, 2.2)
		view.camera.look_at(shader_cam_model.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	view.model_lod.update(720.0, true)
	deadline = Time.get_ticks_msec() + 6000
	var shader_rendered := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var sm: Node3D = view.payloads.get(w2.get_instance_id())
		if sm == null or sm.get_child_count() == 0:
			continue
		var spart: MeshInstance3D = sm.get_child(0)
		if spart.material_override is ShaderMaterial and _rigid_pivots_of(sm).is_empty() \
				and view._walk_helper().rendered_strength(w2.get_instance_id(), sm) > 0.0:
			shader_rendered = true
			break
	check.call(shader_rendered, "After switching to shader the walker is drawn by the walk shader material")
	# VI-B: the formerly non-pilot look follows the same live switch.
	deadline = Time.get_ticks_msec() + 6000
	var other_shader := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var oshader: Node3D = view.payloads.get(other.get_instance_id())
		if oshader != null and oshader.get_child_count() > 0 \
				and (oshader.get_child(0) as MeshInstance3D).material_override is ShaderMaterial \
				and _rigid_pivots_of(oshader).is_empty():
			other_shader = true
			break
	check.call(other_shader, "After switching to shader a formerly non-pilot look is drawn by the walk shader with no rigid pivots left")
	check.call(lod0_src == null or helper == null or not helper.rigid_cached_sources().has(lod0_src),
		"The deferred lod0 release completed once the last holder left it")
	view.options.person_walk_request = "off"
	view.sync()
	view.sync()
	var off_model: Node3D = view.payloads.get(w2.get_instance_id())
	var off_helper = view.get("_person_walk")
	check.call(switched_shader and off_model != null and off_model != shader_model
		and _rigid_pivots_of(off_model).is_empty()
		and (off_model.get_child(0) as MeshInstance3D).material_override == view.vertex_material()
		and (off_helper == null or off_helper.slot_count() == 0),
		"Runtime switches rigid to shader to off recreate plain models with no parts or slots left")
	# VI-B live transitions for a formerly non-pilot look (uniform, look 8):
	# first-person hiding and LOD 0 -> 2 -> 0 while rigid-walking.
	view.options.person_walk_request = "rigid"
	view.sync()
	view.sync()
	var w6: Main.Cargo = _rigid_person(world, 8, shirt, Vector2(500, 580), Vector2(3500, 580))
	view.sync()
	await tree.process_frame
	view.sync()
	var w6_model0: Node3D = view.payloads.get(w6.get_instance_id())
	if w6_model0 != null:
		view.camera.global_position = w6_model0.global_position + Vector3(0.0, 0.6, 2.2)
		view.camera.look_at(w6_model0.global_position + Vector3(0.0, 0.25, 0.0), Vector3.UP)
		view.model_lod.update(720.0, true)
		view.sync()
	deadline = Time.get_ticks_msec() + 6000
	var w6_ready := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var wm: Node3D = view.payloads.get(w6.get_instance_id())
		if wm != null and _rigid_pivots_of(wm).size() == 2:
			w6_ready = true
			break
	view.set_cab_subject(w6.get_instance_id())
	deadline = Time.get_ticks_msec() + 4000
	var w6_hidden := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var hm: Node3D = view.payloads.get(w6.get_instance_id())
		if hm != null and _rigid_pivots_of(hm).is_empty() and hm.get_child_count() == 1:
			w6_hidden = true
			break
	view.set_cab_subject(0)
	deadline = Time.get_ticks_msec() + 4000
	var w6_back := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var bm: Node3D = view.payloads.get(w6.get_instance_id())
		if bm != null and _rigid_pivots_of(bm).size() == 2:
			w6_back = true
			break
	var w6_model: Node3D = view.payloads.get(w6.get_instance_id())
	if w6_model != null:
		view.model_lod.set_character_lod(w6_model, 2)
	deadline = Time.get_ticks_msec() + 4000
	var w6_lod2 := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var lm: Node3D = view.payloads.get(w6.get_instance_id())
		if lm != null and int(lm.get_meta("lod_level", 0)) == 2 and _rigid_pivots_of(lm).is_empty():
			w6_lod2 = true
			break
	w6_model = view.payloads.get(w6.get_instance_id())
	if w6_model != null:
		view.model_lod.set_character_lod(w6_model, 0)
	deadline = Time.get_ticks_msec() + 4000
	var w6_lod0 := false
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		view.sync()
		var lm0: Node3D = view.payloads.get(w6.get_instance_id())
		if lm0 != null and _rigid_pivots_of(lm0).size() == 2:
			w6_lod0 = true
			break
	check.call(w6_ready and w6_hidden and w6_back and w6_lod2 and w6_lod0,
		"Uniform look (8) rigid-walks live: first-person hiding drops and restores the parts, LOD 2 is one plain mesh and LOD 0 brings the parts back")
	world._cargo.erase(w6)
	w6.queue_free()
	view.sync()
	view.options.person_walk_request = "off"
	view.sync()
	view.sync()
	for item in [w1, w2, skirt, other]:
		world._cargo.erase(item)
		item.queue_free()
	view.sync()
	view.options.person_walk_request = "off"
	view.options.person_walk_request = "off"
	view.shadow_compatibility = compat_before


static func shirt_color(i: int) -> Color:
	return [Color("cf825b"), Color("648fc0"), Color("7a5c8f"), Color("d8a441"), Color("3f6f8a")][i % 5]




## The 2D portrait must survive every catalogue look, draw something for each, keep look 0
## byte-identical and normalize invalid indices the same way as the 3D path.
static func _2d_checks(check: Callable) -> void:
	var tint := Color("cf825b")
	var zero := CanvasCounter.new()
	CharacterArt.draw_character(zero, "person", tint, false, 0)
	check.call(zero.calls > 0, "The 2D look 0 draws")
	for look in range(1, Looks.count()):
		var canvas := CanvasCounter.new()
		CharacterArt.draw_character(canvas, "person", tint, false, look)
		check.call(canvas.calls > 0, "The 2D look %d draws" % look)
		check.call(canvas.signature != zero.signature, "The 2D look %d differs from look 0" % look)
	var low := CanvasCounter.new()
	CharacterArt.draw_character(low, "person", tint, false, -3)
	check.call(low.signature == zero.signature and low.calls == zero.calls, "The 2D negative look falls back to look 0")
	var high := CanvasCounter.new()
	CharacterArt.draw_character(high, "person", tint, false, Looks.count() + 20)
	check.call(high.signature == zero.signature and high.calls == zero.calls, "The 2D out-of-range look falls back to look 0")
	# Imported worlds may use any clothes colour: the shared rounded styles stay bounded.
	var styled := CanvasCounter.new()
	for i in CharacterArt.BOX_STYLE_LIMIT + 40:
		CharacterArt.draw_character(styled, "person", Color8(i % 256, (i * 7) % 256, (i * 13) % 256), false, 0)
	var stored := 0
	for by_colour in CharacterArt._box_styles.values(): stored += by_colour.size()
	check.call(stored <= CharacterArt.BOX_STYLE_LIMIT and CharacterArt._box_style_count == stored,
		"The 2D box-style cache stays within its limit (%d)" % stored)
	_2d_cache_checks(check)
	_2d_picture_cache_checks(check)


## A world figure replays the recorded triangles of its catalogue look: under a moved and
## turned figure, after earlier shapes and with the Christmas cap it must add exactly the
## vertices, colours and indices the drawing calls add, and the cache stays bounded.
static func _2d_cache_checks(check: Callable) -> void:
	var tint := Color("cf825b")
	var xf := Transform2D(0.31, Vector2(37.5, -12.25))
	var same := 0
	var cases := 0
	for christmas in [false, true]:
		for look in range(1, Looks.count()):
			for prefix in [false, true]:
				var arrays := []
				for cached in [false, true]:
					CharacterArt.cached_looks = cached
					var canvas := BatchCanvas.new(null)
					if prefix: canvas.draw_circle(Vector2(5, 5), 3, Color.RED, true, -1.0, true)
					canvas.draw_set_transform(xf.origin, xf.get_rotation())
					CharacterArt.draw_character(canvas, "person", tint, christmas, look)
					# Twice: the second draw of the cached path replays the stored triangles.
					if cached:
						canvas = BatchCanvas.new(null)
						if prefix: canvas.draw_circle(Vector2(5, 5), 3, Color.RED, true, -1.0, true)
						canvas.draw_set_transform(xf.origin, xf.get_rotation())
						CharacterArt.draw_character(canvas, "person", tint, christmas, look)
					arrays.append(canvas.recorded())
				cases += 1
				if arrays[0][0] == arrays[1][0] and arrays[0][1] == arrays[1][1] and arrays[0][2] == arrays[1][2]: same += 1
	CharacterArt.cached_looks = true
	check.call(same == cases, "The cached 2D catalogue looks add the same triangles as drawing them (%d/%d)" % [same, cases])
	# A second clothes colour of the same look is its own entry: equal to its own drawing,
	# different from the first colour.
	var other := Color("648fc0")
	var first_cached := _look_arrays(tint, 7, true, xf)
	var other_cached := _look_arrays(other, 7, true, xf)
	var other_drawn := _look_arrays(other, 7, false, xf)
	check.call(other_cached == other_drawn and other_cached[1] != first_cached[1] and other_cached[0] == first_cached[0],
		"A second colour of one look is cached separately and matches its own drawing")
	var first_again := _look_arrays(tint, 7, true, xf)
	check.call(first_again == first_cached and first_again != other_cached, "After another colour is cached, the first colour keeps its own drawing")
	# Rounding noise below 8 bits shares the entry instead of filling the cache.
	var entries := CharacterArt._look_triangles.size()
	_look_arrays(Color(other.r + 0.0004, other.g, other.b), 7, true, xf)
	check.call(CharacterArt._look_triangles.size() == entries, "A colour differing only below 8 bits reuses the cached look")
	# The cache is bounded: the entry past the limit clears it and only the new
	# drawing remains, so no stale colour or look can be replayed.
	var counter := 0x400000
	while CharacterArt._look_triangles.size() < CharacterArt.LOOK_CACHE_LIMIT:
		CharacterArt.draw_character(BatchCanvas.new(null), "person", Color8(counter & 255, (counter >> 8) & 255, (counter >> 16) & 255), false, 1)
		counter += 1
	var at_limit := CharacterArt._look_triangles.size()
	CharacterArt.draw_character(BatchCanvas.new(null), "person", Color8(counter & 255, (counter >> 8) & 255, (counter >> 16) & 255), false, 1)
	check.call(at_limit == CharacterArt.LOOK_CACHE_LIMIT and CharacterArt._look_triangles.size() == 1,
		"The 2D look cache is invalidated as a whole at its limit and keeps only the new entry (%d -> %d)" % [at_limit, CharacterArt._look_triangles.size()])
	# After the cache started again, a look is recorded anew and still matches its drawing.
	var refilled := 0
	for look in range(1, Looks.count()):
		for colour in [tint, other]:
			if _look_arrays(colour, look, true, xf) == _look_arrays(colour, look, false, xf): refilled += 1
	check.call(refilled == (Looks.count() - 1) * 2, "Past the limit the cached looks still match their drawing (%d/%d)" % [refilled, (Looks.count() - 1) * 2])


## Every figure kind and every wish bubble replays its recorded triangles exactly:
## under a moved and turned transform, the cached drawing (drawn twice, so the second
## draw is a replay) adds the same vertices, colours and indices as drawing the
## picture directly. Recording into a null-target canvas also proves the pictures use
## only recorded calls, which the cache relies on.
static func _2d_picture_cache_checks(check: Callable) -> void:
	var xf := Transform2D(0.31, Vector2(37.5, -12.25))
	var enabled_before := Outfits.enabled
	Outfits.enabled = true
	var dresses: Array = [-1, 0, 1, 2, 3, 4, 5, 6]
	for kind in ["person", "cat", "dog", "turtle", "deer", "rabbit", "snowman"]:
		var looks: Array = [0, 1, 7, 17] if kind == "person" else [0]
		var tints: Array = [Color("cf825b"), Color("648fc0")] if kind == "person" else [Color("648fc0")]
		var same := 0
		var cases := 0
		for look in looks:
			for dress in dresses:
				for christmas in [false, true]:
					for tint in tints:
						var direct := _picture_arrays(kind, tint, christmas, look, dress, xf, false)
						var first := _picture_arrays(kind, tint, christmas, look, dress, xf, true)
						var again := _picture_arrays(kind, tint, christmas, look, dress, xf, true)
						cases += 1
						if first == direct and again == direct: same += 1
		check.call(same == cases, "The cached 2D %s adds the same triangles as drawing it (%d/%d)" % [kind, same, cases])
	var specs: Array = ["garden", "house", "playground", "observatory", "boat", "car", "crate", "crate_gift", "bus1", "trip2", "boat0", "bus1>garden", "bus1>observatory", "trip2>observatory", "boat0>observatory", "car>bus1", "car>observatory", "observatory|c", "car>observatory|c", "trip2>observatory|c", "garden|c", "bus1>garden|c", "house|l", "house|r", "observatory|l", "observatory|r", "trip2>playground|l"]
	var same_bubbles := 0
	var bubble_cases := 0
	for spec in specs:
		for fade in [1.0, 0.65]:
			for with_dots in [true, false]:
				var direct_b := _bubble_arrays(spec, fade, with_dots, xf, false)
				var cached_b := _bubble_arrays(spec, fade, with_dots, xf, true)
				var again_b := _bubble_arrays(spec, fade, with_dots, xf, true)
				bubble_cases += 1
				if cached_b == direct_b and again_b == direct_b: same_bubbles += 1
	check.call(same_bubbles == bubble_cases, "The cached wish bubbles add the same triangles as drawing them (%d/%d)" % [same_bubbles, bubble_cases])
	var observatory_tris := WishArt.bubble_triangles("observatory", 1.0, true)
	var fallback_tris := WishArt.bubble_triangles("__unknown_wish__", 1.0, true)
	var house_tris := WishArt.bubble_triangles("house", 1.0, true)
	check.call(observatory_tris != fallback_tris and observatory_tris != house_tris,
		"The observatory wish bubble differs from the fallback icon and from house")
	# The bubble cache is bounded: the entry past the limit clears it and only the new
	# drawing remains.
	var counter := 0
	while WishArt._bubble_triangles.size() < WishArt.BUBBLE_CACHE_LIMIT:
		WishArt.bubble_triangles("x%d" % counter, 1.0, true)
		counter += 1
	var at_limit := WishArt._bubble_triangles.size()
	WishArt.bubble_triangles("x%d" % counter, 1.0, true)
	check.call(at_limit == WishArt.BUBBLE_CACHE_LIMIT and WishArt._bubble_triangles.size() == 1,
		"The wish bubble cache is invalidated as a whole at its limit and keeps only the new entry (%d -> %d)" % [at_limit, WishArt._bubble_triangles.size()])
	Outfits.enabled = enabled_before


## The triangles one portrait adds, from the cache or drawn directly (cached_looks off).
static func _picture_arrays(kind: String, tint: Color, christmas: bool, look: int, dress: int, xf: Transform2D, cached: bool) -> Array:
	CharacterArt.cached_looks = cached
	var canvas := BatchCanvas.new(null)
	canvas.draw_set_transform(xf.origin, xf.get_rotation())
	CharacterArt.draw_character(canvas, kind, tint, christmas, look, dress)
	CharacterArt.cached_looks = true
	return canvas.recorded()


## The triangles one wish bubble adds, from the cache or drawn directly.
static func _bubble_arrays(spec: String, fade: float, with_dots: bool, xf: Transform2D, cached: bool) -> Array:
	var canvas := BatchCanvas.new(null)
	canvas.draw_set_transform_matrix(xf)
	if cached:
		WishArt.draw_bubble(canvas, spec, fade, with_dots)
	else:
		WishArt._paint_bubble(canvas, spec, fade, with_dots)
	return canvas.recorded()


## The triangles a world figure adds for one look, from the cache or drawn directly.
static func _look_arrays(tint: Color, look: int, cached: bool, xf: Transform2D) -> Array:
	CharacterArt.cached_looks = cached
	var canvas := BatchCanvas.new(null)
	canvas.draw_set_transform(xf.origin, xf.get_rotation())
	CharacterArt.draw_character(canvas, "person", tint, false, look)
	CharacterArt.cached_looks = true
	return canvas.recorded()


static func _has_colour(colours: PackedColorArray, wanted: Color) -> bool:
	for colour in colours:
		if colour.is_equal_approx(wanted): return true
	return false


static func _person_templates(model_lod) -> int:
	var count := 0
	for key in model_lod.templates:
		if key is Array and key.size() > 0 and key[0] == "person": count += 1
	return count


## Without camera LOD a person is the same model: the shared LOD 0 template of its colour,
## one mesh and one material, also with the Christmas cap.
static func _still_person_checks(view, world, people: Array, check: Callable) -> void:
	view.model_lod_enabled = false
	people[0].look = 4
	await view.rebuild(world.world_state)
	view.sync()
	var person: Node3D = view.payloads[people[0].get_instance_id()]
	var parts := person.find_children("*", "MeshInstance3D", true, false)
	var template: Dictionary = view.model_lod.mesh("person", people[0].person_color, 0)
	var looked_template: Dictionary = view.model_lod.mesh("person", people[0].person_color, 0, 4)
	check.call(parts.size() == 1 and parts[0].mesh == looked_template.mesh and parts[0].material_override == looked_template.material and not person.has_meta("character_kind"),
		"Without camera LOD a person uses the shared LOD 0 template of look 4")
	check.call(looked_template.mesh != template.mesh, "Without camera LOD look 4 does not fall back to look 0")
	var direct: Node3D = view.model_lod.still_character("person", people[0].person_color, 4)
	check.call(direct.get_child(0).mesh == looked_template.mesh, "The fixed LOD model builds the requested look 4 template")
	view.payload_root.remove_child(direct)
	direct.queue_free()
	view.christmas = true
	# The cap shape is prepared in small slices (with camera LOD); without camera LOD
	# the LOD 0 template is built on demand. The budgeted swap may still need
	# more than one sync on a slow runner: sync bounded until the cap shows.
	var cap_swapped := false
	for i in 60:
		view.sync()
		person = view.payloads[people[0].get_instance_id()]
		if person.get_child(0).mesh.get_aabb().size.y > 0.68:
			cap_swapped = true
			break
	check.call(cap_swapped, "Without camera LOD the Christmas swap lands within 60 syncs")
	person = view.payloads[people[0].get_instance_id()]
	check.call(person.get_child(0).mesh == view.model_lod.mesh("person", people[0].person_color, 0, 4).mesh and person.get_child(0).mesh.get_aabb().size.y > 0.68,
		"Without camera LOD look 4 wears the Christmas cap of its LOD 0 template")
	view.christmas = false
	people[0].look = 0
	view.model_lod_enabled = true
	await view.rebuild(world.world_state)
	view.sync()


## A head at the top of a coarse person: skin and hair vertices above the shoulders that
## span most of the head's width, rather than a single box column.
static func _has_head(mesh: Mesh) -> bool:
	var arrays := mesh.surface_get_arrays(0)
	var skin := Color("efc695")
	var low := INF
	var high := -INF
	var hair := false
	var head_rings := {}
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var point: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		if point.y < 0.36: continue
		var colour: Color = arrays[Mesh.ARRAY_COLOR][i]
		if colour.is_equal_approx(skin):
			low = minf(low, point.z)
			high = maxf(high, point.z)
			head_rings[snappedf(point.y, 0.001)] = true
		elif point.y > 0.48 and colour.r < 0.6 and colour.b < 0.4: hair = true
	return high - low >= 0.18 and head_rings.size() >= 2 and hair


## The lowest vertices (the soles) lie inside the outline of the shoes a little higher up.
static func _sole_within_shoes(mesh: Mesh) -> bool:
	var sole := 0.0
	var shoe := 0.0
	for point in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if point.y < 0.002: sole = maxf(sole, Vector2(point.x - 0.02, point.z).length())
		elif point.y > 0.02 and point.y < 0.05: shoe = maxf(shoe, Vector2(point.x - 0.02, point.z).length())
	return sole > 0.0 and sole <= shoe


static func _triangles(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var indices = arrays[Mesh.ARRAY_INDEX]
		count += (indices.size() if indices != null and not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return count
