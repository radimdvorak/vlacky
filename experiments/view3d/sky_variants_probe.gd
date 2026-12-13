extends SceneTree
## Practical comparison of the three starfield renderers for Etapa I on one
## world, one camera and one summer night (custom 2026-07-15 22:30 CEST):
##   A  catalog ArrayMesh + starfield.gdshader (the shipped renderer)
##   B  2048x1024 equirect texture dome generated in temp from the same BSC5
##   C  1024x512 texture dome + the bright-star mesh of A (Vmag <= 3.0)
## Measures on this PC: frame time (mean/P95 over a slow camera orbit),
## draw calls added over the sky-less baseline, and asset/VRAM estimates.
## Screenshots land in %TEMP%\vlacky-sky-variants\.
## Run (real renderer, not --headless):
##   godot --path <project> --resolution 1600x900 --script res://experiments/view3d/sky_variants_probe.gd

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")

var destination := ""
var world
var catalog
var jd := 0.0
var basis_cache := Basis.IDENTITY


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	destination = OS.get_environment("TEMP").path_join("vlacky-sky-variants")
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = Vector2i(1600, 900)
	_populate()
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	world._set_day_phase("night")
	var state = world.sky_state
	state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 120)
	state.sky_mode = "astronomical"
	world.set_view_mode(1)
	await _ready_3d()
	world.view_mode.view.model_lod_enabled = true
	world._toolbar.visible = false
	world.view_mode._controls.visible = false
	_frame_landscape(-0.5, 36.0, 0.42)
	catalog = StarCatalog.new()
	catalog.load_catalog()
	jd = state.resolve_jd_utc()
	basis_cache = SkyMath.j2000_to_world_basis(jd, 49.0, 16.0, true)
	var view = world.view_mode.view
	var sky_node = view.astronomical_sky
	sky_node.snap_to(world.world_state)
	await _frames(10)
	print("Baseline (astronomical sky hidden):")
	sky_node.visible = false
	await _frames(4)
	var baseline_calls := await _measure_draw_calls()
	print("  draws baseline=", baseline_calls)
	# Variant A: shipped catalog mesh + shader.
	print("Variant A (catalog ArrayMesh + shader):")
	sky_node.visible = true
	sky_node.snap_to(world.world_state)
	await _frames(6)
	var a_calls := await _measure_draw_calls()
	var a_times := await _measure_frame_times()
	var a_bytes := _mesh_bytes(sky_node.mesh_instance.mesh)
	await _shot("variant_a")
	print("SKYVAR A draws_added=%d mean_ms=%.2f p95_ms=%.2f mesh_kb=%d" % [a_calls - baseline_calls, _mean(a_times), _p95(a_times), a_bytes / 1024])
	# Variant B: generated equirect dome only.
	print("Variant B (2048x1024 texture dome):")
	sky_node.visible = false
	var dome_b := _make_dome(2048, 1024, 6.0)
	view.add_child(dome_b)
	await _frames(6)
	var b_calls := await _measure_draw_calls()
	var b_times := await _measure_frame_times()
	await _shot("variant_b")
	print("SKYVAR B draws_added=%d mean_ms=%.2f p95_ms=%.2f texture_mb=%.1f" % [b_calls - baseline_calls, _mean(b_times), _p95(b_times), 2048.0 * 1024.0 * 4.0 / 1048576.0])
	dome_b.queue_free()
	await _frames(4)
	# Variant C: coarse dome + bright-star mesh.
	print("Variant C (1024x512 dome + bright mesh):")
	var dome_c := _make_dome(1024, 512, 4.8)
	view.add_child(dome_c)
	var bright_mesh = sky_node._build_mesh(3.0)
	sky_node.mesh_instance.mesh = bright_mesh
	sky_node.visible = true
	sky_node.snap_to(world.world_state)
	await _frames(6)
	var c_calls := await _measure_draw_calls()
	var c_times := await _measure_frame_times()
	await _shot("variant_c")
	print("SKYVAR C draws_added=%d mean_ms=%.2f p95_ms=%.2f texture_mb=%.1f mesh_kb=%d" % [c_calls - baseline_calls, _mean(c_times), _p95(c_times), 1024.0 * 512.0 * 4.0 / 1048576.0, _mesh_bytes(bright_mesh) / 1024])
	dome_c.queue_free()
	sky_node.mesh_instance.mesh = sky_node._shader_mesh
	print("Variant screenshots written to ", destination)
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	quit()


## Same small settlement as the capture script (track, train, houses, lamp).
func _populate() -> void:
	world.record_object_history = false
	var track = Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(250, 640))
	curve.add_point(Vector2(1750, 640))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._place_train(Vector2(850, 640))
	for spec in [[Main.Toolbar.Action.COTTAGE, Vector2(520, 505)], [Main.Toolbar.Action.TOWNHOUSE, Vector2(900, 500)], [Main.Toolbar.Action.COTTAGE, Vector2(1250, 510)], [Main.Toolbar.Action.LAMP, Vector2(700, 590)], [Main.Toolbar.Action.LAMP, Vector2(1100, 590)]]:
		world._select_tool(spec[0])
		world._begin_feature(spec[1])
		world._finish_feature()
	world._select_tool(Main.Toolbar.Action.HAND)
	world.world_state.notify_edited()


## Equirect dome (inside-out sphere) textured with stars splatted from the
## same catalog: Variant B (full) or the coarse background of Variant C.
## The dome node carries the same sidereal Basis as the star mesh; sphere
## UV orientation matches RA/Dec to first order (comparison-grade, the
## shipped renderer is the catalog mesh itself).
func _make_dome(width: int, height: int, max_mag: float) -> MeshInstance3D:
	var image := Image.create(width, height, true, Image.FORMAT_RGBA8)
	var top := Color("0a1428")
	var horizon := Color("1e3150")
	var bottom := Color("101c30")
	for y in height:
		var t := float(y) / float(height - 1)
		var row_color: Color = top.lerp(horizon, clampf(t * 2.0, 0.0, 1.0)) if t < 0.5 else horizon.lerp(bottom, clampf((t - 0.5) * 2.0, 0.0, 1.0))
		for x in width:
			image.set_pixel(x, y, row_color)
	var count: int = catalog.count_below(max_mag)
	for i in count:
		var dir: Vector3 = catalog.vectors[i]
		var ra: float = fposmod(atan2(dir.y, dir.x), TAU)
		var dec: float = asin(clampf(dir.z, -1.0, 1.0))
		var px := int(ra / TAU * float(width)) % width
		var py := clampi(int((0.5 - dec / PI) * float(height)), 0, height - 1)
		var vmag: float = catalog.magnitudes[i]
		var brightness: float = clampf(pow(10.0, -0.4 * (vmag - 2.0)), 0.3, 2.6)
		var star_color := SkyMath.bv_to_color(float(catalog.bv_values[i])) * brightness
		var splat := 1 if vmag > 1.5 else 2
		for dy in range(-splat, splat + 1):
			for dx in range(-splat, splat + 1):
				var xx := (px + dx + width) % width
				var yy := clampi(py + dy, 0, height - 1)
				var current: Color = image.get_pixel(xx, yy)
				image.set_pixel(xx, yy, Color(
					clampf(current.r + star_color.r * 0.5, 0.0, 1.0),
					clampf(current.g + star_color.g * 0.5, 0.0, 1.0),
					clampf(current.b + star_color.b * 0.5, 0.0, 1.0)))
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.cull_mode = BaseMaterial3D.CULL_FRONT
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	var dome := MeshInstance3D.new()
	dome.mesh = sphere
	dome.material_override = material
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.ignore_occlusion_culling = true
	dome.extra_cull_margin = 16384.0
	_update_dome_transform(dome)
	return dome


func _update_dome_transform(dome: MeshInstance3D) -> void:
	var cam: Camera3D = world.view_mode.view.camera
	dome.transform = Transform3D(basis_cache.scaled(Vector3.ONE * cam.far * 0.9), cam.global_position)


func _mesh_bytes(mesh: Mesh) -> int:
	if mesh == null or mesh.get_surface_count() == 0:
		return 0
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: int = arrays[Mesh.ARRAY_VERTEX].size()
	var cols: int = arrays[Mesh.ARRAY_COLOR].size()
	var uvs: int = arrays[Mesh.ARRAY_TEX_UV].size()
	var idx: int = arrays[Mesh.ARRAY_INDEX].size()
	return verts * 12 + cols * 4 + uvs * 8 + idx * 4


func _measure_draw_calls() -> int:
	var total := 0
	for i in 5:
		await _frames(2)
		total += int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	return total / 5


## Frame times over a slow orbit (the same motion for every variant).
func _measure_frame_times() -> Array:
	var times: Array = []
	var mode = world.view_mode
	var start_yaw: float = mode._yaw
	var last := Time.get_ticks_usec()
	for i in 120:
		mode._yaw = start_yaw + float(i) * 0.004
		mode._update_camera(0.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
	mode._yaw = start_yaw
	mode._update_camera(0.0)
	return times


func _mean(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sum := 0.0
	for value in values:
		sum += float(value)
	return sum / float(values.size())


func _p95(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted_values := values.duplicate()
	sorted_values.sort()
	return float(sorted_values[int(0.95 * float(sorted_values.size() - 1))])


func _frame_landscape(yaw: float, distance: float, lift: float) -> void:
	var mode = world.view_mode
	mode._yaw = yaw
	mode.landscape_lift = lift
	mode._focus = mode.View.point(Vector2(1050, 620), 1.2)
	mode._distance = distance
	mode._update_camera(0.0)


func _ready_3d() -> void:
	for i in 300:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing:
			return
	push_error("3D view did not finish preparing")


func _shot(name: String) -> void:
	var image := root.get_texture().get_image()
	var error := image.save_png(destination.path_join(name + ".png"))
	print("%s %s" % [name, "OK" if error == OK else "ERROR %d" % error])


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
