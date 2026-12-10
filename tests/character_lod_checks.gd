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


## A tiny canvas double for the 2D portrait: counts calls and keeps a colour/method
## signature, so a catalogue look can be compared with look 0 without a real renderer.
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
	view.christmas = true
	view.sync()
	var capped: Node3D = view.payloads[people[0].get_instance_id()]
	var capped_lod: int = capped.get_meta("lod_level")
	check.call(capped.get_meta("character_look") == 4 and capped.get_child(0).mesh == view.model_lod.mesh("person", people[0].person_color, capped_lod, 4).mesh and _has_colour(capped.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR], Color("c8322b")),
		"Switching Christmas through _sync_payloads keeps look 4 and adds the red cap")
	view.christmas = false
	view.sync()
	var uncapped: Node3D = view.payloads[people[0].get_instance_id()]
	check.call(uncapped.get_child(0).mesh == view.model_lod.mesh("person", people[0].person_color, uncapped.get_meta("lod_level"), 4).mesh, "Switching Christmas back restores look 4 without the cap")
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
	_seasonal_checks(view, check)
	_variant_checks(view, world, check)
	await _still_person_checks(view, world, people, check)
	_animal_model_checks(view, world, check)
	await _animal_seating_checks(tree, check)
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
	for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	await tree.create_timer(0.05).timeout
	world.queue_free()
	await tree.process_frame
	await tree.create_timer(0.1).timeout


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
	var oldest_mesh: Mesh = bounded.mesh("person", oldest_colour, 0, 3).mesh
	for i in range(1, 6):
		bounded.mesh("person", Color(0.1 + i * 0.05, 0.2, 0.3), 0, 3)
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
	# The pure table: states, the legacy dress mapping and determinism.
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
		and Outfits.outfit(0, Outfits.STATE_SUMMER).is_empty() and Outfits.outfit(2, Outfits.STATE_WINTER).is_empty()
		and Outfits.outfit(8, Outfits.STATE_CHRISTMAS).headwear == "santa" and Outfits.outfit(8, Outfits.STATE_WINTER).headwear == "keep",
		"outfit() is deterministic, empty in summer and outside the pilot, and swaps the railway cap at Christmas")
	var mutable: Dictionary = Outfits.outfit(0, Outfits.STATE_WINTER)
	mutable["layer"] = "broken"
	check.call(Outfits.outfit(0, Outfits.STATE_WINTER).layer == "coat", "outfit() returns a copy the caller cannot poison")
	# Production identity while off: legacy dresses build the same vertices as the
	# view cache filled by the earlier legacy checks, and 2D legacy wins over dress.
	var local := ModelLOD.new()
	local.configure(view)
	for look in Outfits.PILOT_LOOKS + [2, 17]:
		for dress in [0, 1]:
			for lod in 3:
				var fresh_mesh: Mesh = local.mesh("person", shirt, lod, look, dress).mesh
				var cached_mesh: Mesh = view.model_lod.mesh("person", shirt, lod, look, dress).mesh
				check.call(_same_points(fresh_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], cached_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
					and fresh_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] == cached_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR],
					"Disabled pilot look %d dress %d LOD %d is bit-identical to the production mesh" % [look, dress, lod])
	for look in Outfits.PILOT_LOOKS:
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
		and Outfits.dress_for("summer", true) == 0 and Outfits.state("winter", true) == Outfits.STATE_CHRISTMAS,
		"Enabled, dress_for() maps the seasons and ignores Christmas outside winter")
	for look in Outfits.PILOT_LOOKS:
		var summer_mesh: Mesh = view.model_lod.mesh("person", shirt, 0, look, 0).mesh
		for dress in [0, 2, 3, 4, 5]:
			var outfit: Dictionary = Outfits.outfit(look, Outfits.dress_state(dress)) if dress >= 2 else {}
			var knit_on := String(outfit.get("headwear", "keep")) == "knit"
			for lod in 3:
				var template: Dictionary = view.model_lod.mesh("person", shirt, lod, look, dress)
				var mesh: Mesh = template.mesh
				var arrays: Array = mesh.surface_get_arrays(0)
				var box: AABB = mesh.get_aabb()
				var label := "look %d dress %d LOD %d" % [look, dress, lod]
				check.call(_triangles(mesh) <= budgets[lod], "Seasonal %s stays within %d triangles (%d)" % [label, budgets[lod], _triangles(mesh)])
				check.call(mesh.get_surface_count() == 1 and template.material == view.vertex_material(), "Seasonal %s is one surface with the shared vertex material" % label)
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
				if lod == 0 and dress >= 2 and not (look == 8 and dress == 2):
					check.call(_different_from(mesh, summer_mesh), "Seasonal %s differs from the summer look" % label)
			if knit_on:
				var winter_mesh: Mesh = view.model_lod.mesh("person", shirt, 0, look, dress).mesh
				check.call(_has_colour_above(winter_mesh, outfit.knit_color, 0.47), "Look %d winter knitted cap paints above the forehead" % look)
				var christmas_mesh: Mesh = view.model_lod.mesh("person", shirt, 0, look, 5).mesh
				check.call(not _has_colour_above(christmas_mesh, outfit.knit_color, 0.47), "Look %d Christmas cap replaces the knitted cap (one cap)" % look)
	# The railway spring outfit is unchanged by design, at every LOD.
	for lod in 3:
		check.call(_same_points(view.model_lod.mesh("person", shirt, lod, 8, 2).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
			view.model_lod.mesh("person", shirt, lod, 8, 0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]),
			"Railway spring LOD %d keeps the summer uniform geometry" % lod)
	# Recolour parity of the seasonal states against the full concrete build.
	var builder := CharacterModels.new()
	var recolour := ModelLOD.new()
	recolour.configure(view)
	for look in Outfits.PILOT_LOOKS:
		for dress in [2, 3, 4, 5]:
			for colour in [shirt, Color("648fc0")]:
				for lod in 3:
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
	# The 2D seasonal portraits draw, differ from summer (railway spring aside)
	# and replay identically from the dressed cache.
	for look in Outfits.PILOT_LOOKS:
		var summer_canvas := CanvasCounter.new()
		CharacterArt.draw_character(summer_canvas, "person", shirt, false, look, 0)
		for dress in [2, 3, 4, 5]:
			var canvas := CanvasCounter.new()
			CharacterArt.draw_character(canvas, "person", shirt, false, look, dress)
			var same := canvas.signature == summer_canvas.signature
			# Railway spring is unchanged by design; its autumn differs only in the
			# tall boots, which the portrait crop does not show.
			var unchanged: bool = look == 8 and dress in [2, 3]
			check.call(canvas.calls > 0 and (same if unchanged else not same),
				"The 2D look %d dress %d draws%s" % [look, dress, " unchanged (railway spring/autumn boots)" if unchanged else " differently from summer"])
	for look in Outfits.PILOT_LOOKS:
		for cached in [false, true]:
			CharacterArt.cached_looks = cached
			var canvas := BatchCanvas.new(null)
			canvas.draw_set_transform(Vector2(10, 20), 0.3)
			CharacterArt.draw_character(canvas, "person", shirt, false, look, 4)
			if cached:
				var again := BatchCanvas.new(null)
				again.draw_set_transform(Vector2(10, 20), 0.3)
				CharacterArt.draw_character(again, "person", shirt, false, look, 4)
				check.call(again.recorded() == canvas.recorded(), "The cached 2D winter look %d replays its recorded triangles" % look)
	CharacterArt.cached_looks = true
	Outfits.enabled = false
	view.christmas = false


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
	var own: Node3D = view.payloads[subject_id]
	check.call(own.get_meta("character_look") == 4 and own.get_child(0).layers == 2,
		"A look 4 figure-eye hides its own head through the Christmas switch")
	PersonLookAssign.reference_only = true
	view.sync()
	for i in 40:
		if view.model_lod.person_shapes_ready(0, true): break
		await view.get_tree().process_frame
		view.sync()
	own = view.payloads[subject_id]
	check.call(own.get_meta("character_look") == 0 and own.get_child(0).layers == 2,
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
	view.sync()
	# The cap shape is prepared in small slices (with camera LOD); without camera LOD
	# the LOD 0 template is built on demand.
	for i in 20:
		if not view.model_lod_enabled or view.model_lod.person_shapes_ready(4, true): break
		await view.get_tree().process_frame
		view.sync()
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
