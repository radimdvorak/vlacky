extends RefCounted
const Art := preload("res://scripts/garden_art.gd")
const Toy := preload("res://scripts/view3d/playground.gd")

static func build(view, feature, season: String, growth := [1.0, 1.0]) -> Dictionary:
	var root := Node3D.new()
	view.static_root.add_child(root)
	# The garden keeps its own mesh under its root instead of a shared one:
	# its plot and beds must never hide the carrots of its own beds.
	root.set_meta("unmerged", true)
	root.position = view.point(feature.transform.origin)
	root.rotation.y = -feature.transform.get_rotation()
	var details := Node3D.new()
	view.static_root.add_child(details)
	details.transform = root.transform
	# A flat ground patch, flush with the game's terrain; no floating pedestal.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := Art.outline()
	for i in edge.size():
		for point in [Vector2.ZERO,edge[i],edge[(i+1)%edge.size()]]: surface.add_vertex(Vector3(point.x,0.5,point.y)*view.SCALE)
	surface.generate_normals()
	var ground := MeshInstance3D.new()
	ground.mesh = surface.commit()
	ground.material_override = view.material(Color("e3eadf") if season == "winter" else Color("b9cd94"))
	root.add_child(ground)
	for part in Art.parts(season, growth):
		var parent := details if part.fine else root
		if part.get("produce", false) or part.get("unripe", false): continue  # The ripe harvest gets its own pickable mesh.
		if part.get("beam",false): Toy.beam(view,parent,part.a,part.b,4,4,part.color)
		elif part.shape == "disc":
			var node = view.cylinder(parent,part.size.x*view.SCALE*0.5,part.size.z*view.SCALE,Toy.vector(part.at,view.SCALE),part.color)
			node.scale.z = part.size.y/part.size.x
		elif part.shape == "ball":
			var mesh := MeshInstance3D.new()
			var ball := SphereMesh.new()
			ball.radius = 0.5
			ball.height = 1
			ball.radial_segments = 8
			ball.rings = 4
			mesh.mesh = ball
			mesh.material_override = view.material(part.color)
			parent.add_child(mesh)
			mesh.position = Toy.vector(part.at,view.SCALE)
			mesh.scale = Toy.vector(part.size,view.SCALE)
		else: view.box(parent,Toy.vector(part.size,view.SCALE),Toy.vector(part.at,view.SCALE),part.color)
	view.pack_meshes(root)
	root.set_meta("garden_static",feature.id)
	view.pack_meshes(details)
	for child in details.get_children():
		child.reparent(view.static_root)
		child.set_meta("unmerged",true)
		child.set_meta("distance_detail",true)
		child.visibility_range_end = view.detail_range
		child.visibility_range_end_margin = 3
	details.get_parent().remove_child(details)
	details.queue_free()
	# The ripe carrots: a small mesh of their own per bed, so the child can tap them.
	# They stand in the soil in front of their plant, so they stay visible.
	var carrots: Dictionary = {}
	for bed in Art.BEDS.size() + Art.TREE_SITES.size():
		var node := Node3D.new()
		root.add_child(node)
		if bed >= Art.BEDS.size():
			# The ripe fruit of a tree, in the colours of the map.
			var tree := bed - Art.BEDS.size()
			var site: Vector2 = Art.TREE_SITES[tree]
			for offset in [Vector3(-11,13,37),Vector3(9,15,44),Vector3(2,18,34)]:
				var color := Color("ead6cd") if season == "spring" else (Color("be6e51") if tree == 0 else Color("c9b866"))
				_ball(view,node,color,Vector3(site.x,site.y,0)+offset,Vector3(7,7,8))
		for plant in Art.plants(season, [1.0, 1.0]):
			if bed >= Art.BEDS.size() or plant.bed != bed: continue
			var at := Vector3(plant.at.x, plant.at.y + 10.0, 10.0)
			_ball(view,node,Art.CARROT,at,Vector3(12,12,10))
			_ball(view,node,Art.FOLIAGE[season],at+Vector3(0,0,7),Vector3(9,6,6))
		view.pack_meshes(node)
		node.visible = Art.ripe(Art.bed_growth(growth,bed)) and season != "winter"
		node.set_meta("garden_carrots",feature.id)
		for child in node.get_children():
			child.set_meta("unmerged",true)
			child.set_meta("distance_detail",true)
			child.visibility_range_end = view.detail_range
			child.visibility_range_end_margin = 3
		carrots[bed] = node
	return {"root": root, "carrots": carrots}


## A small sphere in the garden mesh.
static func _ball(view, parent: Node3D, color: Color, at: Vector3, size: Vector3) -> void:
	var mesh := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1
	ball.radial_segments = 8
	ball.rings = 4
	mesh.mesh = ball
	mesh.material_override = view.material(color)
	parent.add_child(mesh)
	mesh.position = Toy.vector(at,view.SCALE)
	mesh.scale = Toy.vector(size,view.SCALE)
