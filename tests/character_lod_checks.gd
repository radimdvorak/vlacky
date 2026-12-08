extends RefCounted
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Looks := preload("res://scripts/view3d/person_looks.gd")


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
	# The runtime look reaches the payload model and the template cache, without saving it.
	people[0].look = 4
	view.sync()
	var looked: Node3D = view.payloads[people[0].get_instance_id()]
	check.call(looked.get_child(0).mesh == view.model_lod.mesh("person", people[0].person_color, 2, 4).mesh, "A passenger's runtime look reaches its 3D model")
	check.call(people[0].look == 4 and Main.WorldStore.capture(world).cargo[0].get("look", 0) == 0, "The prototype look stays out of the save data")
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
	await _still_person_checks(view, world, people, check)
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
			var white := false
			for colour in colours:
				if colour.is_equal_approx(shirt): found = true
				if colour.is_equal_approx(Color("c8322b")): red = true
				if colour.is_equal_approx(Color.WHITE): white = true
			check.call(found, "Person LOD %d%s keeps the clothes colour in the vertex colours" % [lod, label])
			if cap: check.call(box.size.y > 0.68 and red and white, "Person LOD %d wears the Christmas cap in its merged vertex colours" % lod)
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
## outline, a bounded template cache and the deterministic look_for_seed assignment.
static func _look_checks(view, check: Callable) -> void:
	var shirt := Color("cf825b")
	var budgets := [2500, 500, 100]
	var before := _person_templates(view.model_lod)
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
				check.call(_chest_exact(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_COLOR], shirt, lod) > 0, "Look %d LOD %d%s keeps the exact clothes colour on the chest" % [look, lod, label])
				if not cap:
					check.call(box.size.y <= 0.585, "Look %d LOD %d stays below the car roof (%.3f m)" % [look, lod, box.size.y])
				else:
					check.call(box.size.y <= 0.72 and _has_colour(arrays[Mesh.ARRAY_COLOR], Color("c8322b")) and _has_colour(arrays[Mesh.ARRAY_COLOR], Color.WHITE), "Look %d LOD %d wears the red Christmas cap" % [look, lod])
		view.christmas = false
		# A backpack is a detail that may disappear at the far level, so its depth is allowed.
		var reach := 0.08 if Looks.has(look, "backpack") else 0.05
		for lod in [1, 2]:
			check.call(absf(boxes[lod].size.y - boxes[0].size.y) <= 0.03, "Look %d LOD %d keeps the LOD 0 height" % [look, lod])
			check.call(absf(boxes[lod].size.x - boxes[0].size.x) <= reach and boxes[lod].size.z >= boxes[0].size.z * 0.65, "Look %d LOD %d keeps the LOD 0 outline" % [look, lod])
	# The red cap replaces a cap, hat or railway cap (the accent colour disappears).
	for look in [1, 8, 12, 15, 17]:
		var accent: Color = Looks.accent(Looks.look(look).accent)
		var plain: Mesh = view.model_lod.mesh("person", shirt, 0, look).mesh
		check.call(_has_colour(plain.surface_get_arrays(0)[Mesh.ARRAY_COLOR], accent), "Look %d paints its headwear before Christmas" % look)
		view.christmas = true
		var capped: Mesh = view.model_lod.mesh("person", shirt, 0, look).mesh
		check.call(not _has_colour(capped.surface_get_arrays(0)[Mesh.ARRAY_COLOR], accent), "The Christmas cap replaces look %d's headwear" % look)
		view.christmas = false
	check.call(_person_templates(view.model_lod) == before + (Looks.count() - 1) * 6, "Every look adds exactly its three LODs with and without the cap")
	# The same look and colour share one mesh; another look does not reuse it.
	check.call(view.model_lod.mesh("person", shirt, 0, 2).mesh == view.model_lod.mesh("person", shirt, 0, 2).mesh and view.model_lod.mesh("person", shirt, 0, 2).mesh != view.model_lod.mesh("person", shirt, 0, 3).mesh, "People share a look's mesh and different looks keep different meshes")
	# A character builds all three levels up front; switching LOD writes no new geometry.
	var unique := Color("123456")
	var model: Node3D = view.model_lod.character("person", unique, 4)
	var built := _person_templates(view.model_lod)
	check.call(model.get_meta("character_look") == 4 and built == _person_templates(view.model_lod), "A character carries its look and prebuilds every LOD")
	for lod in 3:
		view.model_lod._set_mesh(model.get_child(0), "person", unique, lod, 4)
		check.call(model.get_child(0).mesh == view.model_lod.mesh("person", unique, lod, 4).mesh and _person_templates(view.model_lod) == built, "Switching look 4 to LOD %d reuses the built meshes" % lod)
	view.payload_root.remove_child(model)
	model.queue_free()
	# Deterministic weighted assignment; every look is reachable and the weights hold.
	var seen := {}
	for i in 2000:
		var value: int = Looks.look_for_seed(i)
		if i < 20: check.call(value >= 0 and value < Looks.count(), "look_for_seed(%d) stays inside the catalogue" % i)
		seen[value] = seen.get(value, 0) + 1
	var minimum := 2000
	var maximum := 0
	for look in Looks.count():
		minimum = mini(minimum, int(seen.get(look, 0)))
		maximum = maxi(maximum, int(seen.get(look, 0)))
	check.call(seen.size() == Looks.count(), "look_for_seed reaches every catalogue look")
	check.call(minimum > 0 and maximum <= minimum * 4, "look_for_seed keeps the weighted spread (min %d, max %d)" % [minimum, maximum])
	for seed in [0, 1, 2, -1, -77, 123456789]:
		check.call(Looks.look_for_seed(seed) == Looks.look_for_seed(seed), "look_for_seed is stable for seed %d" % seed)


static func _chest_exact(vertices: PackedVector3Array, colours: PackedColorArray, shirt: Color, lod: int) -> int:
	var count := 0
	var low := 0.19 if lod == 2 else 0.22
	var high := 0.4 if lod == 2 else 0.3
	for i in vertices.size():
		var point: Vector3 = vertices[i]
		if point.x > 0.04 and absf(point.z) < 0.03 and point.y >= low and point.y <= high and (colours[i] as Color).is_equal_approx(shirt): count += 1
	return count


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
## one mesh and one material, also with the Christmas cap; the rabbit keeps its own look.
static func _still_person_checks(view, world, people: Array, check: Callable) -> void:
	view.model_lod_enabled = false
	await view.rebuild(world.world_state)
	view.sync()
	var person: Node3D = view.payloads[people[0].get_instance_id()]
	var parts := person.find_children("*", "MeshInstance3D", true, false)
	var template: Dictionary = view.model_lod.mesh("person", people[0].person_color, 0)
	check.call(parts.size() == 1 and parts[0].mesh == template.mesh and parts[0].material_override == template.material and not person.has_meta("character_kind"),
		"Without camera LOD a person uses the shared LOD 0 person template")
	var rabbit: Node3D = view.payloads[people[1].get_instance_id()]
	check.call(not rabbit.has_meta("character_kind") and rabbit.get_child(0).mesh != view.model_lod.mesh("rabbit", Color.WHITE, 0).mesh, "Without camera LOD the rabbit keeps its own look")
	view.christmas = true
	view.sync()
	person = view.payloads[people[0].get_instance_id()]
	check.call(person.get_child(0).mesh == view.model_lod.mesh("person", people[0].person_color, 0).mesh and person.get_child(0).mesh.get_aabb().size.y > 0.68,
		"Without camera LOD a person wears the Christmas cap of its LOD 0 template")
	view.christmas = false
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
