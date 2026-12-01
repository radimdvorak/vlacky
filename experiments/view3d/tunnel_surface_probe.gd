extends SceneTree
## Isolated visual diagnosis; no persistence and no changes to the game scene.
## Outputs tunnel PNGs and normal/sweep diagnostics to the system temp folder.
const Experiment = preload("res://experiments/view3d/experiment.gd")
const State = preload("res://scripts/world_state.gd")
const View = preload("res://scripts/view3d/world_view.gd")
func _initialize(): run.call_deferred()
func shot(name):
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join(name + ".png"))
func run():
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1280,800)
	var experiment = Experiment.new()
	root.add_child(experiment)
	for i in 90:
		await process_frame
		if experiment.ready_for_play: break
	experiment._ui.hide()
	experiment.set_process(false)
	experiment.controller.set_process(false)
	experiment.world.set_simulation_paused(true)
	var view = experiment.view
	var features: Array = view.scenery.geometry.features.filter(func(f): return f.kind == "tunnel")
	var feature = features[0]
	var focus: Vector3 = View.point(feature.transform.origin,0.8)
	var tangent: Vector2 = feature.transform.x.normalized()
	var forward := Vector3(tangent.x,0,tangent.y)
	var across := Vector3(-tangent.y,0,tangent.x)
	view.camera.position=focus+forward*4+across*4+Vector3.UP*3
	view.camera.look_at(focus)
	await shot("vlacky-tunnel-current")
	view.camera.position=focus-forward*3.5-across*4+Vector3.UP*2.4
	view.camera.look_at(focus)
	await shot("vlacky-tunnel-grazing")
	view.sun.shadow_enabled=false
	view.refresh_sun()
	await shot("vlacky-tunnel-no-shadow")
	view.vertex_material().shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	await shot("vlacky-tunnel-unshaded")
	view.vertex_material().shading_mode=BaseMaterial3D.SHADING_MODE_PER_PIXEL
	view.sun.shadow_enabled=true
	view.refresh_sun()
	for child in view.static_root.get_children():
		view.static_root.remove_child(child)
		child.queue_free()
	view.vehicle_root.hide()
	view.payload_root.hide()
	view.infrastructure._tunnel(feature)
	var vertices: PackedVector3Array=view._surface_vertices
	var normals: PackedVector3Array=view._surface_normals
	var seen := {}
	var differing := 0
	var minimum_dot := 1.0
	for i in mini(vertices.size(), 1152):
		var key := vertices[i].snapped(Vector3.ONE*0.00001)
		if seen.has(key):
			var dot: float=seen[key].dot(normals[i])
			minimum_dot=minf(minimum_dot,dot)
			if dot < 0.99: differing+=1
		else: seen[key]=normals[i]
	print("TUNNEL_NORMALS ",JSON.stringify({"vertices":vertices.size(),"differing":differing,"min_dot":minimum_dot,"feature":str(feature.transform.origin),"half_length":feature.half_length}))
	view._flush_surfaces()
	view.box(view.static_root,Vector3(30,0.04,30),Vector3(focus.x,-0.04,focus.z),Color("bddb99"))
	await shot("vlacky-tunnel-isolated")
	for radius in [100.0, 45.0]:
		for child in view.static_root.get_children():
			view.static_root.remove_child(child)
			child.queue_free()
		var track = State.TrackData.new()
		track.id = 999
		track.curve = Curve2D.new()
		track.curve.bake_interval = 1.0
		for i in 3:
			var angle: float = i * PI / 2
			var point: Vector2 = Vector2(cos(angle), sin(angle)) * radius
			var tangent_at: Vector2 = Vector2(-sin(angle), cos(angle)) * radius * 0.55228475
			track.curve.add_point(point, -tangent_at if i > 0 else Vector2.ZERO, tangent_at if i < 2 else Vector2.ZERO)
		view.infrastructure.tracks = {999:track}
		view.infrastructure.rail_spans.clear()
		view.infrastructure.supports.clear()
		view.infrastructure.crossings.clear()
		var bent = State.FeatureData.new()
		bent.track_id = 999
		bent.offset = track.length() * 0.5
		bent.half_length = track.length() * 0.5
		var inverted := 0
		var measured := 0
		var steps := maxi(2, ceili(track.length() / 10))
		for step in steps:
			var a: Array = view.infrastructure._arch_profile(999, track.length()*step/steps)
			var b: Array = view.infrastructure._arch_profile(999, track.length()*(step+1)/steps)
			var frame: Transform2D = track.sample(track.length()*(step+0.5)/steps)
			var tangent_3d := Vector3(frame.x.x,0,frame.x.y).normalized()
			for ring in 13:
				measured += 1
				if (b[0][ring]-a[0][ring]).dot(tangent_3d) < -0.0001: inverted += 1
		print("TUNNEL_SWEEP ",JSON.stringify({"radius":radius,"backward_edges":inverted,"measured_edges":measured}))
		view.infrastructure._tunnel(bent)
		view._flush_surfaces()
		view.box(view.static_root,Vector3(20,0.04,20),Vector3(0,-0.04,0),Color("bddb99"))
		var center := View.point(Vector2(0,radius*0.55),0.7)
		view.camera.position=center+Vector3(4,6,5)
		view.camera.look_at(center)
		await shot("vlacky-tunnel-radius-%d" % int(radius))
		view.camera.position=center+Vector3(0,5,-5)
		view.camera.look_at(center)
		await shot("vlacky-tunnel-inside-%d" % int(radius))
	for player in experiment.world.find_children("*","AudioStreamPlayer",true,false): player.stop()
	experiment.queue_free()
	await process_frame
	await create_timer(0.1).timeout
	quit()