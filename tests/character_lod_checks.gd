extends RefCounted
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const CharacterModels := preload("res://scripts/view3d/character_models.gd")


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
	_art_variant_checks(view, people, check)
	_payload_style_switch(view, people, check)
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
	for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	await tree.create_timer(0.05).timeout
	world.queue_free()
	await tree.process_frame
	await tree.create_timer(0.1).timeout


## A/B/C person art: triangle budgets, one merged surface and material, feet/anchors, size
## against O, LOD silhouette stability, clothes colour in vertex colours, template sharing,
## the Christmas cap and the untouched default O.
static func _art_variant_checks(view, people: Array, check: Callable) -> void:
	var budgets := [2500, 500, 100]
	var shirt := Color("cf825b")
	var reference: Array = []
	var original_mesh: Mesh = view.model_lod.mesh("person", shirt, 0).mesh
	check.call(RenderOptions.gameplay().character_style == RenderOptions.DEFAULT_CHARACTER_STYLE and RenderOptions.DEFAULT_CHARACTER_STYLE == 0, "The original person style O stays the game default")
	var signature_options := RenderOptions.gameplay()
	var signature_geometry = view.source.read_geometry()
	var signature_crossings: Array = view.source.read_crossings()
	var signature_before: Array = View.signature(signature_geometry, signature_crossings, signature_options)
	signature_options.character_style = 3
	check.call(View.signature(signature_geometry, signature_crossings, signature_options) != signature_before, "A person style change asks the view for a rebuild")
	for style in [0, 1, 2, 3]:
		view.options.character_style = style
		view.christmas = false
		var tiers: Array = []
		for lod in 3:
			var template: Dictionary = view.model_lod.mesh("person", shirt, lod)
			var mesh: Mesh = template.mesh
			var box: AABB = mesh.get_aabb()
			var colours: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			tiers.append([_triangles(mesh), box, colours])
			if style > 0:
				check.call(_triangles(mesh) <= budgets[lod], "Person style %d LOD %d stays within %d triangles (%d)" % [style, lod, budgets[lod], _triangles(mesh)])
			check.call(mesh.get_surface_count() == 1 and template.material == view.vertex_material(), "Person style %d LOD %d is one surface with the shared vertex material" % [style, lod])
			check.call(box.position.y >= -0.001 and box.position.y <= 0.001, "Person style %d LOD %d keeps its feet on y = 0" % [style, lod])
			var found := false
			for colour in colours:
				if colour.is_equal_approx(shirt): found = true; break
			check.call(found, "Person style %d LOD %d keeps the clothes colour in the vertex colours" % [style, lod])
		if style == 0:
			reference = tiers
		else:
			var ref_box: AABB = reference[0][1]
			check.call(absf(tiers[0][1].size.y - ref_box.size.y) <= 0.03, "Person style %d keeps about the original height" % style)
			check.call(absf(tiers[0][1].size.z - ref_box.size.z) <= 0.05 and absf(tiers[0][1].size.x - ref_box.size.x) <= 0.05, "Person style %d keeps about the original width and depth" % style)
			for lod in [1, 2]:
				check.call(absf(tiers[lod][1].size.y - tiers[0][1].size.y) <= 0.03, "Person style %d LOD %d keeps the silhouette height" % [style, lod])
			var near_box: AABB = tiers[0][1]
			var middle_box: AABB = tiers[1][1]
			var far_box: AABB = tiers[2][1]
			check.call(absf(middle_box.size.x - near_box.size.x) <= 0.03 and absf(middle_box.size.z - near_box.size.z) <= 0.03, "Person style %d LOD 1 keeps the LOD 0 outline" % style)
			check.call(far_box.size.z >= near_box.size.z * 0.65 and absf(far_box.size.x - near_box.size.x) <= 0.05, "Person style %d LOD 2 keeps about the LOD 0 width" % style)
			check.call(_has_head(view.model_lod.mesh("person", shirt, 2).mesh), "Person style %d LOD 2 keeps a round head with hair, not one column" % style)
			check.call(_sole_within_shoes(view.model_lod.mesh("person", shirt, 0).mesh), "Person style %d LOD 0 has rounded shoes without a plate under them" % style)
		check.call(view.model_lod.mesh("person", shirt, 0).mesh == view.model_lod.mesh("person", shirt, 0).mesh, "Person style %d shares one template per colour" % style)
		check.call(view.model_lod.mesh("person", shirt, 0).mesh != view.model_lod.mesh("person", Color("648fc0"), 0).mesh, "Person style %d builds a different template for another clothes colour" % style)
		if style > 0: check.call(tiers[0][0] != _triangles(original_mesh), "Person style %d keeps its own geometry next to O" % style)
	# Golden values of O measured on 1d22f8d, before the art variants existed (shirt cf825b):
	# [triangles, AABB position, AABB size, sum of all vertex positions] per cap and LOD.
	var golden := {
		false: [[1944, Vector3(-0.1159, 0.0, -0.1741), Vector3(0.2479, 0.5540, 0.3482), Vector3(37.7626, 463.2631, 2.0986)],
			[376, Vector3(-0.1159, 0.0, -0.1700), Vector3(0.2276, 0.5540, 0.3400), Vector3(1.6323, 105.4239, 0.9618)],
			[60, Vector3(-0.1, 0.0, -0.12), Vector3(0.2, 0.55, 0.24), Vector3(0.36, 19.24, 0.1949)]],
		true: [[2208, Vector3(-0.1290, 0.0, -0.1741), Vector3(0.2611, 0.6975, 0.3482), Vector3(23.0667, 696.2607, 2.2848)],
			[520, Vector3(-0.1290, 0.0, -0.1700), Vector3(0.2540, 0.6975, 0.3400), Vector3(-7.0917, 250.7141, 1.0926)],
			[60, Vector3(-0.1, 0.0, -0.12), Vector3(0.2, 0.55, 0.24), Vector3(0.36, 19.24, 0.1949)]],
	}
	view.options.character_style = 0
	for cap in [false, true]:
		view.christmas = cap
		for lod in 3:
			var expected: Array = golden[cap][lod]
			var mesh: Mesh = view.model_lod.mesh("person", shirt, lod).mesh
			var box: AABB = mesh.get_aabb()
			var total := Vector3.ZERO
			for point in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]: total += point
			check.call(_triangles(mesh) == expected[0] and box.position.distance_to(expected[1]) < 0.0002 and box.size.distance_to(expected[2]) < 0.0002 and total.distance_to(expected[3]) < 0.002,
				"Default person O LOD %d%s matches the golden mesh of 1d22f8d" % [lod, " with the Christmas cap" if cap else ""])
	view.christmas = false
	# Style 0 must be the original build, not a recoloured neighbour.
	var baseline: Node3D = CharacterModels.new().build(view, "person", shirt, 0, false)
	view.pack_meshes(baseline)
	var base_part: MeshInstance3D = baseline.get_child(0)
	check.call(baseline.get_child_count() == 1 and _triangles(base_part.mesh) == reference[0][0] and base_part.mesh.get_aabb().is_equal_approx(reference[0][1]), "The default style 0 still builds the original person unchanged")
	view.payload_root.remove_child(baseline)
	baseline.queue_free()
	# Every new style keeps the cap at every level and stays within its own budget.
	view.christmas = true
	for style in [1, 2, 3]:
		view.options.character_style = style
		for lod in 3:
			var template: Dictionary = view.model_lod.mesh("person", shirt, lod)
			var mesh: Mesh = template.mesh
			var colours: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var red := false
			var white := false
			for colour in colours:
				if colour.is_equal_approx(Color("c8322b")): red = true
				if colour.is_equal_approx(Color.WHITE): white = true
			check.call(_triangles(mesh) <= budgets[lod], "Person style %d Christmas LOD %d stays within %d triangles (%d)" % [style, lod, budgets[lod], _triangles(mesh)])
			check.call(mesh.get_aabb().size.y > 0.68 and red and white, "Person style %d LOD %d wears the Christmas cap in its merged vertex colours" % [style, lod])
	view.christmas = false
	# The real payload keeps its anchor and exact transform when a new style switches LOD.
	for style in [1, 2, 3]:
		view.options.character_style = style
		var model: Node3D = view.payloads[people[0].get_instance_id()]
		var original: Transform3D = model.transform
		for lod in 3:
			model.set_meta("lod_level", -1)
			view.camera.position = model.position + Vector3(0, 0.3, [2.0, 7.0, 30.0][lod])
			view.camera.look_at(model.position + Vector3(0, 0.3, 0))
			view.model_lod.update(720, true)
			var mesh: Mesh = model.get_child(0).mesh
			check.call(model.get_meta("lod_level") == lod and model.transform == original, "Person style %d LOD %d keeps the passenger's exact anchor" % [style, lod])
			check.call(model.get_child_count() == 1 and mesh.get_aabb().position.y >= -0.001, "Person style %d LOD %d uses one grounded merged mesh" % [style, lod])
	view.options.character_style = 0
	var final_model: Node3D = view.payloads[people[0].get_instance_id()]
	final_model.set_meta("lod_level", -1)
	view.model_lod.update(720, true)


## A real style switch in the game's payload sync: the person gets a new model with the new
## style's mesh, while the rabbit and the snowman keep their models and meshes.
static func _payload_style_switch(view, people: Array, check: Callable) -> void:
	var person_id: int = people[0].get_instance_id()
	var focus: Vector3 = view.payloads[person_id].position
	view.camera.position = focus + Vector3(0, 0.3, 2.0)
	view.camera.look_at(focus + Vector3(0, 0.3, 0))
	view.options.character_style = 0
	view.sync()
	view.model_lod.update(720, true)
	var before := {}
	for item in people:
		var node: Node3D = view.payloads[item.get_instance_id()]
		before[item.get_instance_id()] = [node, node.get_child(0).mesh]
	view.options.character_style = 2
	view.sync()
	view.model_lod.update(720, true)
	var person: Node3D = view.payloads[person_id]
	var mesh: Mesh = person.get_child(0).mesh
	var expected: Mesh = view.model_lod.mesh("person", people[0].person_color, person.get_meta("lod_level")).mesh
	check.call(mesh != before[person_id][1] and mesh == expected, "A character style switch gives the person payload the new style's mesh")
	var kept := true
	for item in people.slice(1):
		var node: Node3D = view.payloads[item.get_instance_id()]
		kept = kept and node == before[item.get_instance_id()][0] and node.get_child(0).mesh == before[item.get_instance_id()][1]
	check.call(kept, "A character style switch leaves the rabbit and the snowman untouched")
	view.options.character_style = 0
	view.sync()
	view.model_lod.update(720, true)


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
