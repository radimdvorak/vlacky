extends SceneTree
## Character Art IV-A: geometry measurement and real renderer captures of the wooden toy
## animals (rabbit, cat, dog, turtle, deer) in production O and the experimental styles A/B/C.
##
## Measure without rendering:
##   godot --headless --path . --script res://tools/character_art_iv_capture.gd -- --measure
## Capture (needs a real renderer and a window):
##   godot --path . --script res://tools/character_art_iv_capture.gd -- --out=%TEMP%\vlacky-character-art-iv\raw
## Raw PNGs go to `--out` (temp only); the composed JPG boards and scene shots go to
## `--repo=work/character-art-iv`. `--only=views,lods,group,scenes,2d,final` limits the run.
## `final` writes the seven IV-B review sheets: contact, lineup, game, vehicles, eyes, lod, 2d.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const State := preload("res://scripts/world_state.gd")
const AnimalModel := preload("res://scripts/view3d/animal_model.gd")
const CharacterArt := preload("res://scripts/character_art.gd")
const VIEW_SIZE := Vector2i(960, 720)
const KINDS := ["rabbit", "cat", "dog", "turtle", "deer"]
const KIND_NAMES := {"rabbit": "králíček", "cat": "kočička", "dog": "pejsek", "turtle": "želva", "deer": "srnka"}
const STYLES := [0, 1, 2, 3]
const STYLE_NAMES := {
	0: "O – produkce (králík s LOD, kočka a pes stará cesta)",
	1: "A – jednoduchá soustružená dřevěná hračka",
	2: "B – ručně malovaná dřevěná hračka",
	3: "C – malebnější pohádková hračka",
}
const VIEW_NAMES := {
	"front": "zepředu", "side": "z boku", "three-quarter": "tříčtvrtě",
	"back": "zezadu", "face": "detail obličeje", "game": "herní nadhled",
}
const BOARD_SCRIPT := preload("res://tools/character_art_iv_board.gd")
const BOARD_2D := preload("res://tools/character_art_iv_2d.gd")
const BoatModels := preload("res://scripts/view3d/boat_models.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")

var _out := ""
var _repo := "res://work/character-art-iv"
var _manifest := "res://work/benchmarks/character-art-iv-geometry-2026-12-10.json"
var _tag := ""
var _only: Array = []
var _viewport: SubViewport
var _view
var _world
var _stage: Node3D
var _stage_origin := Vector3.ZERO
var _group_ids: Array = []
var _cottage_ids: Array = []
var _garden_ids: Array = []
var _walk_ids: Array = []
var _cottage
var _garden
var _metrics: Dictionary = {}
var _captures: Array = []
var _stage_only := false
var _style_filter: Array = []
var _kind_filter: Array = []
var _view_filter: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
		if arg.begins_with("--repo="):
			_repo = arg.trim_prefix("--repo=")
			if not _repo.is_absolute_path(): _repo = "res://" + _repo
		if arg.begins_with("--manifest="):
			_manifest = arg.trim_prefix("--manifest=")
			if not _manifest.is_absolute_path(): _manifest = "res://" + _manifest
		if arg.begins_with("--tag="): _tag = arg.trim_prefix("--tag=") + "-"
		if arg.begins_with("--only="): _only = Array(arg.trim_prefix("--only=").split(","))
		if arg.begins_with("--styles="):
			for part in arg.trim_prefix("--styles=").split(","): _style_filter.append(int(part))
		if arg.begins_with("--kinds="): _kind_filter = Array(arg.trim_prefix("--kinds=").split(","))
		if arg.begins_with("--views="): _view_filter = Array(arg.trim_prefix("--views=").split(","))
	if "--measure" in OS.get_cmdline_user_args():
		var ok: bool = await _measure()
		quit(0 if ok else 1)
		return
	if _out.is_empty():
		push_error("Missing --out=<directory>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_repo))
	await _capture()
	quit()


## Merged-mesh triangles, surfaces, material and AABB of every style x kind x LOD, plus the
## exact eye centre. O is the production path: the LOD rabbit and the old payload cat and
## dog. Only the template build itself is timed (not the row audit); an over-budget row or a
## changed production rabbit returns a non-zero exit code.
func _measure() -> bool:
	var view = View.new()
	view.model_lod_enabled = true
	root.add_child(view)
	await process_frame
	view.model_lod.configure(view)
	var rows: Array = []
	var budgets := [2500, 500, 100]
	var failed := false
	for style in STYLES:
		view.set_animal_style(style)
		for kind in KINDS:
			var built: Array = []
			var started := Time.get_ticks_usec()
			if style != 0 or kind == "rabbit":
				for lod in 3:
					built.append(view.model_lod.mesh(kind if style != 0 else "rabbit", Color.WHITE, lod))
			var ms := (Time.get_ticks_usec() - started) / 1000.0
			if style == 0 and kind != "rabbit":
				var mesh := _old_payload(view, kind)
				var row := _row(style, kind, -1, mesh, view.vertex_material(), view)
				row["note"] = "production payload, no camera LOD"
				rows.append(row)
				print("MEASURE production payload kind=%s (not a template build)" % kind)
			else:
				for lod in built.size():
					rows.append(_row(style, kind, lod, built[lod].mesh, built[lod].material, view))
				print("BUILD style=%d kind=%s ms=%.3f" % [style, kind, ms])
		view.model_lod.release_world_cache()
	# Style 0 must still be the exact production rabbit and share one fixed coat.
	view.set_animal_style(0)
	var plain := []
	for lod in 3: plain.append(_triangles(view.model_lod.mesh("rabbit", Color.WHITE, lod).mesh))
	var shared: bool = view.model_lod.mesh("rabbit", Color.RED, 0).mesh == view.model_lod.mesh("rabbit", Color.BLUE, 0).mesh
	print("PRODUCTION rabbit_triangles=", plain, " expected=[2184, 560, 96]")
	print("PRODUCTION rabbit_shared=", shared)
	if plain != [2184, 560, 96] or not shared:
		failed = true
		push_error("MEASURE production rabbit changed: %s shared=%s" % [str(plain), str(shared)])
	for row in rows:
		if row.style == 0: continue
		var limit: int = budgets[int(row.lod)]
		if int(row.triangles) > limit:
			failed = true
			push_error("MEASURE style %d %s LOD %d is over budget: %d > %d" % [row.style, row.kind, row.lod, row.triangles, limit])
	_metrics["budgets"] = budgets
	_metrics["rows"] = rows
	_metrics["production_rabbit_triangles"] = plain
	_metrics["production_rabbit_shared"] = shared
	_metrics["engine"] = Engine.get_version_info().string
	if DisplayServer.get_name() != "headless": _metrics["renderer"] = str(RenderingServer.get_video_adapter_name())
	_write_manifest()
	view.queue_free()
	await process_frame
	return not failed


func _row(style: int, kind: String, lod: int, mesh: Mesh, material: Material, view) -> Dictionary:
	var arrays: Array = mesh.surface_get_arrays(0)
	var box: AABB = mesh.get_aabb()
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var eye := _eye_for(style, kind)
	var row := {
		"style": style, "kind": kind, "lod": lod,
		"triangles": _triangles(mesh), "surfaces": mesh.get_surface_count(),
		"material": material == view.vertex_material(),
		"vertices": arrays[Mesh.ARRAY_VERTEX].size(),
		"min_y": box.position.y, "max_y": box.position.y + box.size.y,
		"aabb_position": _vec(box.position), "aabb_size": _vec(box.size),
		"eye": [eye.x, eye.y], "eye_z": AnimalModel.eye_z() if style != 0 else (0.065 if kind == "rabbit" else 0.060),
		"has_coat": _has_colour(colours, _coat(kind)),
	}
	print("MEASURE style=%d kind=%s lod=%d tris=%d surfaces=%d material=%s min_y=%.4f max_y=%.4f aabb=(%.4f,%.4f,%.4f) size=(%.4f,%.4f,%.4f) eye=(%.4f,%.4f)" % [
		style, kind, lod, row.triangles, row.surfaces, row.material, row.min_y, row.max_y,
		box.position.x, box.position.y, box.position.z, box.size.x, box.size.y, box.size.z, eye.x, eye.y])
	return row


func _eye_for(style: int, kind: String) -> Vector2:
	if style != 0: return AnimalModel.eye_positions(kind, style)
	# The production models' painted eyes, from `character_models.gd` `_rabbit` and
	# `actors.gd` `payload` (the black 0.022 spheres on the head).
	if kind == "rabbit": return Vector2(0.274, 0.39)
	return Vector2(0.29, 0.38)


func _coat(kind: String) -> Color:
	return {"rabbit": Color("eee0c5"), "cat": Color("c89462"), "dog": Color("d4b184"), "turtle": Color("9cbf75"), "deer": Color("ba8b61")}[kind]


func _old_payload(view, kind: String) -> Mesh:
	var pose = State.PayloadPose.new()
	pose.kind = kind
	pose.color = Color.WHITE
	var model: Node3D = view.actors.payload(view, pose)
	view.pack_meshes(model)
	var part: MeshInstance3D = model.get_child(0)
	var mesh: Mesh = part.mesh
	view.payload_root.remove_child(model)
	model.queue_free()
	return mesh


func _capture() -> void:
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_evening(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	_build_scene()
	await _make_view()
	if _wants("views"): await _capture_views()
	if _wants("lineup"): await _capture_lineup()
	if _wants("lods"): await _capture_lods()
	if _wants("group"): await _capture_group()
	if _wants("in_game"): await _capture_in_game()
	if _wants("scenes"): await _capture_scenes()
	if _wants("seasons"): await _capture_seasons()
	if _wants("2d"): await _capture_2d()
	if _wants("boards"): await _capture_boards()
	if _wants("final"): await _capture_final()
	_metrics["captures"] = _captures.filter(func(path): return String(path).begins_with("res://"))
	_write_manifest()
	print("CAPTURE done: ", _captures.size(), " raw images in ", _out)
	_view.queue_free()
	_world.queue_free()
	_viewport.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.3).timeout


## A short walkway, a cottage and a garden, with the three animals and three people in each
## place. The world is paused, so the scene holds still for every capture.
func _build_scene() -> void:
	_world._walkways.replace([PackedVector2Array([Vector2(260, 780), Vector2(1040, 780)])])
	for row in [[Main.Toolbar.Action.COTTAGE, Vector2(540, 330)], [Main.Toolbar.Action.GARDEN, Vector2(930, 570)]]:
		var before: int = _world._features.size()
		_world._select_tool(row[0])
		_world._begin_feature(row[1])
		_world._finish_feature()
		_world._cancel_feature()
		Support.settle_animations(self)
		if _world._features.size() == before:
			push_error("Capture: the feature %s was not placed" % str(row[0]))
			continue
		if row[0] == Main.Toolbar.Action.COTTAGE: _cottage = _world._features[-1]
		else: _garden = _world._features[-1]
	_world._toolbar.close_menus()
	# People on the walkway, at the cottage and in the garden; the animals join them.
	var looks := [0, 4, 12]
	for i in 3:
		_add_person(Vector2(470 + i * 70, 780), looks[i], i + 3, _walk_ids)
		_add_person(Vector2(500 + i * 58, 430), looks[(i + 1) % 3], i + 8, _cottage_ids)
		_add_person(Vector2(870 + i * 54, 650), looks[(i + 2) % 3], i + 13, _garden_ids)
	for i in 3:
		_add_animal(KINDS[i], Vector2(560 + i * 62, 795), _walk_ids)
		_add_animal(KINDS[i], Vector2(600 + i * 56, 440), _cottage_ids)
		_add_animal(KINDS[i], Vector2(900 + i * 52, 665), _garden_ids)
	_world.visible = false


func _add_person(at: Vector2, look: int, colour_index: int, ids: Array) -> void:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = _world.TRAIN_COLORS[colour_index % _world.TRAIN_COLORS.size()]
	item.look = look
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.position = at
	ids.append(item.get_instance_id())


func _add_animal(kind: String, at: Vector2, ids: Array) -> void:
	var item := Main.Cargo.new()
	item.character_kind = kind
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.position = at
	ids.append(item.get_instance_id())


func _make_view() -> void:
	_viewport = SubViewport.new()
	_viewport.size = VIEW_SIZE
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await process_frame
	await _view.rebuild(_world.world_state)
	_stage_origin = _view.point(Vector2(1400, 1050))
	_stage = Node3D.new()
	_stage.position = _stage_origin
	_view.add_child(_stage)
	var board := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.9, 0.18, 1.3)
	board.mesh = box
	board.position = Vector3(0, -0.09, 0)
	board.material_override = _view.material(Color("c8ad83"))
	_stage.add_child(board)
	# A warm, shadowless studio fill for the product sheets, identical for O/A/B/C. The
	# world sun still gives the shadow; the fill keeps the pale rabbit from reading grey in
	# its own shadow. The scene shots use the real world light only.
	var fill := OmniLight3D.new()
	fill.light_color = Color("ffe9cf")
	fill.light_energy = 0.25
	fill.omni_range = 3.4
	fill.shadow_enabled = false
	fill.position = Vector3(0.75, 1.10, 0.75)
	_stage.add_child(fill)


func _capture_views() -> void:
	_world.visible = false
	_stage_only = true
	for style in (_style_filter if not _style_filter.is_empty() else STYLES):
		_view.set_animal_style(style)
		_view.sync()
		await _settle()
		_hide_payloads(true)
		for kind in (_kind_filter if not _kind_filter.is_empty() else KINDS):
			_stage_animal(kind, style)
			for view in (_view_filter if not _view_filter.is_empty() else VIEW_NAMES.keys()):
				await _shoot_view(kind, style, view)
		_stage_clear()


func _shoot_view(kind: String, style: int, view: String) -> void:
	match view:
		"front": await _shoot_stage("style%d-%s-front" % [style, kind], Vector3(1.15, 0.48, 0.0), Vector3(0.03, 0.38, 0), 38.0)
		"side": await _shoot_stage("style%d-%s-side" % [style, kind], Vector3(0.0, 0.48, 1.15), Vector3(0.03, 0.38, 0), 38.0)
		"three-quarter": await _shoot_stage("style%d-%s-three-quarter" % [style, kind], Vector3(1.0, 0.52, 0.68), Vector3(0.03, 0.38, 0), 38.0)
		"back": await _shoot_stage("style%d-%s-back" % [style, kind], Vector3(-1.15, 0.48, 0.0), Vector3(0.0, 0.38, 0), 38.0)
		"face": await _shoot_stage("style%d-%s-face" % [style, kind], Vector3(0.85, 0.40, 0.15), Vector3(0.18, 0.34, 0), 32.0)
		"game": await _shoot_stage("style%d-%s-game" % [style, kind], Vector3(1.15, 0.75, 1.45), Vector3(0, 0.18, 0), 46.0)


## The person C next to the rabbit, cat and dog in O/A/B/C: the same scale and light, so the
## workshop style and the real size can be compared in one image.
func _capture_lineup() -> void:
	_world.visible = false
	_stage_only = true
	for style in STYLES:
		_view.set_animal_style(style)
		_view.sync()
		await _settle()
		_hide_payloads(true)
		_stage_clear()
		_stage_person(Vector3(0.0, 0.09, -0.50)).rotation.y = -0.18
		_stage_piece("rabbit", style, Vector3(0.0, 0.09, -0.15)).rotation.y = 0.12
		_stage_piece("cat", style, Vector3(0.0, 0.09, 0.15)).rotation.y = 0.3
		_stage_piece("dog", style, Vector3(0.0, 0.09, 0.48)).rotation.y = -0.1
		await _shoot_stage("lineup-style%d" % style, Vector3(1.80, 0.85, 0.25), Vector3(0.0, 0.28, 0), 38.0)
		_stage_clear()


func _stage_person(at: Vector3) -> Node3D:
	var template: Dictionary = _view.model_lod.mesh("person", Color("cf825b"), 0)
	var part := MeshInstance3D.new()
	part.mesh = template.mesh
	part.material_override = template.material
	part.position = at
	part.set_meta("look_model", true)
	_stage.add_child(part)
	return part


func _stage_piece(kind: String, style: int, at: Vector3) -> Node3D:
	if style == 0 and kind != "rabbit":
		var pose = State.PayloadPose.new()
		pose.kind = kind
		pose.color = Color.WHITE
		var model: Node3D = _view.actors.payload(_view, pose)
		_view.pack_meshes(model)
		model.get_parent().remove_child(model)
		_stage.add_child(model)
		model.position = at
		model.set_meta("look_model", true)
		return model
	var template: Dictionary = _view.model_lod.mesh(kind if style != 0 else "rabbit", Color.WHITE, 0)
	var part := MeshInstance3D.new()
	part.mesh = template.mesh
	part.material_override = template.material
	part.position = at
	part.set_meta("look_model", true)
	_stage.add_child(part)
	return part


func _capture_lods() -> void:
	_world.visible = false
	_stage_only = true
	for style in [1, 2, 3]:
		_view.set_animal_style(style)
		_view.sync()
		await _settle()
		_hide_payloads(true)
		for kind in KINDS:
			for child in _stage.get_children():
				if child.has_meta("lod_model"): child.queue_free()
			await process_frame
			for lod in 3:
				var template: Dictionary = _view.model_lod.mesh(kind, Color.WHITE, lod)
				var node := MeshInstance3D.new()
				node.mesh = template.mesh
				node.material_override = template.material
				node.position = Vector3(0, 0.09, 0.62 - lod * 0.62)
				node.set_meta("lod_model", true)
				_stage.add_child(node)
			await _shoot_stage("lod-style%d-%s" % [style, kind], Vector3(2.05, 0.72, 0.0), Vector3(0, 0.34, 0), 38.0)
			for child in _stage.get_children():
				if child.has_meta("lod_model"): child.queue_free()
			await process_frame


func _stage_animal(kind: String, style: int) -> void:
	_stage_clear()
	if style == 0 and kind != "rabbit":
		var pose = State.PayloadPose.new()
		pose.kind = kind
		pose.color = Color.WHITE
		var model: Node3D = _view.actors.payload(_view, pose)
		_view.pack_meshes(model)
		model.get_parent().remove_child(model)
		_stage.add_child(model)
		model.position = Vector3(0, 0.09, 0)
		model.set_meta("look_model", true)
		return
	var template: Dictionary = _view.model_lod.mesh(kind, Color.WHITE, 0) if style != 0 else _view.model_lod.mesh("rabbit", Color.WHITE, 0)
	var node := MeshInstance3D.new()
	node.mesh = template.mesh
	node.material_override = template.material
	node.position = Vector3(0, 0.09, 0)
	node.set_meta("look_model", true)
	_stage.add_child(node)


func _capture_group() -> void:
	_world.visible = true
	_stage_only = false
	for style in [2, 3]:
		_view.set_animal_style(style)
		_view.sync()
		await _settle()
		_hide_payloads(false)
		var at := _centre(_walk_ids, 0.25)
		await _shoot("group-style%d" % style, at + Vector3(2.4, 1.55, 3.7), at, 50.0)
	_world.visible = false


func _capture_in_game() -> void:
	_world.visible = true
	_stage_only = false
	var at := _centre(_walk_ids, 0.22)
	for style in STYLES:
		_view.set_animal_style(style)
		_view.sync()
		await _settle()
		_hide_payloads(false)
		await _shoot("in-game-style%d" % style, at + Vector3(2.1, 1.25, 3.2), at, 50.0)
	_view.set_animal_style(3)
	_view.sync()
	await _settle()
	_hide_payloads(false)


func _capture_scenes() -> void:
	_world.visible = true
	_stage_only = false
	_view.set_animal_style(3)
	# The 3D scan skips features hidden in the 2D tree: rebuild with the world visible,
	# so the cottage, the garden and the walkway are really in the scene.
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	_hide_payloads(false)
	var cottage := _centre(_cottage_ids, 0.25)
	var garden := _centre(_garden_ids, 0.2)
	var walk := _centre(_walk_ids, 0.2)
	var house_at: Vector3 = _view.point(_cottage.position)
	var garden_at: Vector3 = _view.point(_garden.position)
	await _shoot("cottage", _view.point(Vector2(780, 660)) + Vector3(0, 1.5, 0), house_at + Vector3(0, 0.55, 0), 50.0)
	await _shoot("garden", _view.point(Vector2(1000, 840)) + Vector3(0, 1.4, 0), garden_at + Vector3(0, 0.45, 0), 50.0)
	await _shoot("walkway", walk + Vector3(1.6, 0.8, 2.3), walk + Vector3(0, 0.08, 0), 50.0)
	_world.visible = false


## The same animals and people in all four seasons: the characters do not change, only the
## world palette; a real render of each season documents that the geometry stays put.
func _capture_seasons() -> void:
	_world.visible = true
	_stage_only = false
	_view.set_animal_style(3)
	var walk := _centre(_walk_ids, 0.2)
	var eye := walk + Vector3(1.7, 1.0, 2.6)
	for season in ["spring", "summer", "autumn", "winter"]:
		_world._set_season(season)
		await _view.rebuild(_world.world_state)
		_view.sync()
		await _settle()
		_hide_payloads(false)
		await _shoot("season-" + season, eye, walk, 52.0)
	_world._set_season("summer")
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	_hide_payloads(false)
	_world.visible = false


func _capture_2d() -> void:
	var viewport := SubViewport.new()
	viewport.size = BOARD_2D.SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(BOARD_2D.new())
	await _frames(4)
	var path := _repo.path_join(_tag + "2d-portraits.jpg")
	_save_jpg(viewport.get_texture().get_image(), path)
	_captures.append(path)
	viewport.queue_free()
	await process_frame


## Composed contact sheets: one per style (species rows x views), the LOD comparison and
## the scene summary. The individual raw PNGs stay in the temp folder.
func _capture_boards() -> void:
	for style in STYLES:
		var cells: Array = []
		for kind in KINDS:
			for view in VIEW_NAMES:
				cells.append({"path": _out.path_join(_tag + "style%d-%s-%s.png" % [style, kind, view]),
					"label": "%s · %s" % [KIND_NAMES[kind], VIEW_NAMES[view]]})
		await _board("%s · %s" % [STYLE_NAMES[style], "srovnání pohledů"], "Společná kamera, měřítko a světlo; léto.",
			cells, 6, Vector2(260, 215), Vector2i(1604, 750), "contact-%s.jpg" % ["O", "A", "B", "C"][style])
	var lod_cells: Array = []
	for kind in KINDS:
		for style in [1, 2, 3]:
			lod_cells.append({"path": _out.path_join(_tag + "lod-style%d-%s.png" % [style, kind]),
				"label": "%s · varianta %s · LOD 0 / 1 / 2" % [KIND_NAMES[kind], ["", "A", "B", "C"][style]]})
	await _board("LOD 0 / 1 / 2 variant A, B a C", "Stejná poloha, měřítko a kontakt se zemí.",
		lod_cells, 3, Vector2(480, 320), Vector2i(1484, 1064), "lod-compare.jpg")
	var scene_cells: Array = [
		{"path": _out.path_join(_tag + "group-style3.png"), "label": "zvířátka s človíčky na chodníku"},
		{"path": _out.path_join(_tag + "cottage.png"), "label": "u domku"},
		{"path": _out.path_join(_tag + "garden.png"), "label": "v zahradě"},
		{"path": _out.path_join(_tag + "walkway.png"), "label": "na chodníku"},
	]
	await _board("Varianta C v zahradě, u domku a na chodníku", "Letní světlo, skutečný renderer.",
		scene_cells, 2, Vector2(570, 385), Vector2i(1190, 900), "scenes.jpg")
	var lineup_cells: Array = []
	for style in STYLES:
		lineup_cells.append({"path": _out.path_join(_tag + "lineup-style%d.png" % style),
			"label": "%s · človíček C a tři zvířátka" % ["O", "A", "B", "C"][style]})
	await _board("Človíček C vedle králíčka, kočičky a pejska", "Stejné měřítko, kamera a teplý studiový fill; herní světlo je v in-game.jpg.",
		lineup_cells, 2, Vector2(570, 385), Vector2i(1190, 900), "lineup.jpg")
	var in_game_cells: Array = []
	for style in STYLES:
		in_game_cells.append({"path": _out.path_join(_tag + "in-game-style%d.png" % style),
			"label": "%s · stejná scéna, skutečné herní světlo" % ["O", "A", "B", "C"][style]})
	await _board("Stejná scéna na chodníku ve skutečném herním světle", "O/A/B/C, stejná kamera a běžný herní nadhled; žádný studiový fill.",
		in_game_cells, 2, Vector2(570, 385), Vector2i(1190, 900), "in-game.jpg")
	var season_cells: Array = [
		{"path": _out.path_join(_tag + "season-spring.png"), "label": "jaro"},
		{"path": _out.path_join(_tag + "season-summer.png"), "label": "léto"},
		{"path": _out.path_join(_tag + "season-autumn.png"), "label": "podzim"},
		{"path": _out.path_join(_tag + "season-winter.png"), "label": "zima"},
	]
	await _board("Čtyři roční období – stejná zvířátka", "Geometrie ani barvy zvířátek se s obdobím nemění; mění se jen krajina.",
		season_cells, 2, Vector2(570, 385), Vector2i(1190, 900), "seasons.jpg")


func _board(title: String, subtitle: String, cells: Array, columns: int, cell: Vector2, size: Vector2i, file: String) -> void:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var board = BOARD_SCRIPT.new()
	board.configure(title, subtitle, cells, columns, cell, size)
	viewport.add_child(board)
	await _frames(3)
	var path := _repo.path_join(_tag + file)
	_save_jpg(viewport.get_texture().get_image(), path)
	_captures.append(path)
	viewport.queue_free()
	await process_frame


## Character Art IV-B review sheets: the final C style in five species, the person lineup,
## two real game scenes, seated animals, the five eye cameras, the LOD ladder and the 2D
## reference. Every board is a JPG in `work/character-art-iv`; raw PNGs stay in temp.
func _capture_final() -> void:
	_world.visible = false
	_stage_only = true
	_view.set_animal_style(3)
	_view.sync()
	await _settle()
	_hide_payloads(true)
	var views := ["front", "side", "three-quarter", "back"]
	for kind in KINDS:
		_stage_animal(kind, 3)
		for view in views:
			await _shoot_view(kind, 3, view)
	_stage_clear()
	await process_frame
	var contact_cells: Array = []
	for kind in KINDS:
		for view in views:
			contact_cells.append({"path": _out.path_join(_tag + "style3-%s-%s.png" % [kind, view]),
				"label": "%s · %s" % [KIND_NAMES[kind], VIEW_NAMES[view]]})
	await _board("Finální varianta C – pět druhů", "Společná kamera, měřítko a studiový fill; léto.",
		contact_cells, 4, Vector2(300, 235), Vector2i(1240, 1330), "final-contact.jpg")

	_stage_clear()
	await process_frame
	_stage_person(Vector3(0.0, 0.09, -0.62)).rotation.y = -0.18
	var lineup_spots := [-0.46, -0.28, -0.10, 0.10, 0.32]
	var lineup_x := [-0.10, 0.0, 0.0, -0.05, 0.20]
	for i in KINDS.size():
		_stage_piece(KINDS[i], 3, Vector3(lineup_x[i], 0.09, lineup_spots[i])).rotation.y = [0.2, 0.12, 0.3, -0.1, 0.0][i]
	await _shoot_stage("final-lineup", Vector3(1.92, 0.86, 0.08), Vector3(0.0, 0.30, 0.0), 38.0)
	_save_repo_current("final-lineup.jpg")
	_stage_clear()
	await process_frame

	var lod_cells: Array = []
	for kind in KINDS:
		for lod in 3:
			_stage_clear()
			await process_frame
			var template: Dictionary = _view.model_lod.mesh(kind, Color.WHITE, lod)
			var node := MeshInstance3D.new()
			node.mesh = template.mesh
			node.material_override = template.material
			node.position = Vector3(0.0, 0.09, 0.0)
			node.set_meta("lod_model", true)
			_stage.add_child(node)
			await _shoot_stage("final-lod-%s-%d" % [kind, lod], Vector3(1.05, 0.52, 0.58), Vector3(0.0, 0.30, 0.0), 38.0)
			lod_cells.append({"path": _out.path_join(_tag + "final-lod-%s-%d.png" % [kind, lod]),
				"label": "%s · LOD %d" % [KIND_NAMES[kind], lod]})
	_stage_clear()
	await process_frame
	await _board("LOD 0 / 1 / 2 finální varianty C", "Stejná poloha, měřítko a kontakt se zemí; pět druhů.",
		lod_cells, 3, Vector2(380, 300), Vector2i(1180, 1620), "final-lod.jpg")

	# The five eye cameras from the real ground figures, with their own model hidden.
	_world.visible = true
	_stage_only = false
	_hide_payloads(false)
	var eye_items: Array = []
	for i in KINDS.size():
		var item := Main.Cargo.new()
		item.character_kind = KINDS[i]
		_world._cargo_layer.add_child(item)
		_world._cargo.append(item)
		item.position = Vector2(300, 520 + i * 115)
		eye_items.append(item)
	_view.sync()
	await _settle()
	var eye_cells: Array = []
	var follow_cells: Array = []
	for item in eye_items:
		var id: int = item.get_instance_id()
		var kind: String = item.character_kind
		var pose = _view.pose_for(id)
		var frame: Transform3D = _view.figure_frame(pose)
		var facing: Vector3 = frame.basis.x
		facing.y = 0.0
		facing = facing.normalized()
		var eye: Vector3 = _view.figure_eye_position(pose, frame, ViewMode.FIGURE_EYE_HEIGHT[kind])
		_view.set_cab_subject(id)
		await _place_camera(eye, eye + facing, 55.0)
		await _settle()
		await _save_png("final-eye-%s" % kind)
		eye_cells.append({"path": _out.path_join(_tag + "final-eye-%s.png" % kind),
			"label": "%s · z očí" % KIND_NAMES[kind]})
		# The same figure from behind, so the follow view exists for every species.
		_view.set_cab_subject(0)
		await _place_camera(frame.origin - facing * 1.4 + Vector3.UP * 0.9,
			frame.origin + Vector3.UP * 0.32 + facing * 0.55, 50.0)
		await _settle()
		await _save_png("final-follow-%s" % kind)
		follow_cells.append({"path": _out.path_join(_tag + "final-follow-%s.png" % kind),
			"label": "%s · zezadu" % KIND_NAMES[kind]})
	_view.set_cab_subject(0)
	for item in eye_items:
		_world._cargo.erase(item)
		item.queue_free()
	_view.sync()
	await _settle()
	eye_cells.append_array(follow_cells)
	await _board("Pohled z očí a zezadu – pět druhů", "První řada z očí, druhá zezadu; vlastní model je v pohledu z očí skrytý.",
		eye_cells, 5, Vector2(300, 260), Vector2i(1560, 640), "final-eyes.jpg")

	# All five species on the real shared vehicles, from a raised camera.
	_world.visible = false
	_stage_only = true
	_hide_payloads(true)
	var vehicle_specs := [
		{"kind": "wagon", "animals": ["rabbit"], "offsets": [Vector3(0.0, 0.63, 0.0)], "scale": 1.0,
			"color": Color("c9755f"), "label": "králíček v otevřeném vagonu",
			"eye": Vector3(1.7, 2.0, 1.55), "aim": Vector3(0.0, 0.42, 0.0), "turn": -0.4, "fov": 45.0},
		{"kind": "wagon", "animals": ["deer"], "offsets": [Vector3(0.0, 0.63, 0.0)], "scale": 1.0,
			"color": Color("6f97c9"), "label": "srnka v otevřeném vagonu",
			"eye": Vector3(1.7, 2.0, 1.55), "aim": Vector3(0.0, 0.42, 0.0), "turn": -0.4, "fov": 45.0},
		{"kind": "bus", "animals": ["cat", "dog"], "offsets": [Vector3(-0.24, 0.38, 0.0), Vector3(0.24, 0.38, 0.0)],
			"scale": 0.65, "color": Color("e0b04c"), "label": "kočička a pejsek v autobuse",
			"eye": Vector3(0.10, 0.62, 1.8), "aim": Vector3(0.0, 0.40, 0.0), "turn": 0.0, "fov": 45.0, "ghost": true},
		{"kind": "boat", "animals": ["turtle"], "offsets": [BoatModels.passenger_seat(0, true)], "scale": Main.Boat.SEAT_FIGURE_SCALE,
			"color": Color("886044"), "label": "želva v loďce",
			"eye": Vector3(-1.35, 1.35, -1.0), "aim": Vector3(-0.2, 0.25, -0.08), "turn": -0.35, "fov": 40.0},
		{"kind": "boat", "animals": ["rabbit", "rabbit"], "offsets": [BoatModels.passenger_seat(0, true), BoatModels.passenger_seat(1, true)],
			"scale": Main.Boat.SEAT_FIGURE_SCALE, "color": Color("886044"), "label": "dva králíčci v loďce",
			"eye": Vector3(-1.6, 1.65, 1.25), "aim": Vector3(-0.15, 0.25, 0.0), "turn": -0.35, "fov": 42.0},
		{"kind": "car", "animals": ["cat", "rabbit"],
			"offsets": [Vector3(-0.098, 0.105, 0), Vector3(0.07, 0.105, 0)],
			"scales": [0.42 * View.CAR_PASSENGER_SCALE, 0.42 * View.CAR_WOODEN_RABBIT_SCALE],
			"color": Color("8aac71"), "label": "kočička a králíček v autě",
			"eye": Vector3(0.1, 0.57, 1.25), "aim": Vector3(0.0, 0.24, 0.0), "turn": 0.0, "fov": 38.0, "ghost": true},
	]
	var vehicle_cells: Array = []
	for i in vehicle_specs.size():
		var spec: Dictionary = vehicle_specs[i]
		_stage_clear()
		await process_frame
		var vehicle: Node3D
		if spec.kind == "boat":
			vehicle = _view._boat_model()
			_view.boat_root.remove_child(vehicle)
			var hull: MeshInstance3D = vehicle.get_meta("hull")
			hull.mesh = _view._boat_mesh(0, false)
			hull.material_override = _view.vertex_material()
			var rig: MeshInstance3D = vehicle.get_meta("rig")
			rig.mesh = _view._boat_rig_mesh(0)
			rig.material_override = _view.vertex_material()
			var water := MeshInstance3D.new()
			var water_box := BoxMesh.new()
			water_box.size = Vector3(1.9, 0.02, 1.3)
			water.mesh = water_box
			water.material_override = _view.material(Color("5f9fb2"))
			water.position = Vector3(0.0, 0.08, 0.0)
			water.set_meta("look_model", true)
			_stage.add_child(water)
		else:
			vehicle = _view.model_lod.vehicle(spec.kind, spec.color)
			_view.vehicle_root.remove_child(vehicle)
			if vehicle.has_meta("glass"): vehicle.get_meta("glass").visible = true
			# The review sheet uses the close LOD 0 body, as the game does near the camera.
			var body: MeshInstance3D = vehicle.get_child(0)
			var high: Dictionary = _view.model_lod.mesh(spec.kind, spec.color, 0)
			body.mesh = high.mesh
			body.material_override = high.material
			if spec.get("ghost", false):
				# A cutaway body for the bus: the animals inside stay fully visible.
				var ghost: StandardMaterial3D = high.material.duplicate()
				ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				ghost.albedo_color = Color(1.0, 1.0, 1.0, 0.24)
				body.material_override = ghost
		_stage.add_child(vehicle)
		vehicle.position = Vector3(0.0, 0.09, 0.0)
		vehicle.rotation.y = spec.turn
		vehicle.set_meta("look_model", true)
		for j in spec.animals.size():
			var template: Dictionary = _view.model_lod.mesh(spec.animals[j], Color.WHITE, 0)
			var animal := MeshInstance3D.new()
			animal.mesh = template.mesh
			animal.material_override = template.material
			animal.position = vehicle.transform * spec.offsets[j]
			animal.rotation.y = spec.turn
			var seat_scale: float = spec.scales[j] if spec.has("scales") else spec.scale
			animal.scale = Vector3.ONE * seat_scale
			animal.set_meta("look_model", true)
			_stage.add_child(animal)
		await _shoot_stage("final-vehicle-%d" % i, spec.eye, spec.aim, spec.fov)
		vehicle_cells.append({"path": _out.path_join(_tag + "final-vehicle-%d.png" % i), "label": spec.label})
	_stage_clear()
	await process_frame
	await _board("Zvířátka na sedadlech", "Průhledné karoserie odhalují usazení v autě a autobusu. Dva králíčci v loďce sedí vedle sebe.",
		vehicle_cells, 2, Vector2(570, 385), Vector2i(1190, 1300), "final-vehicles.jpg")

	# Real game light: summer in the garden, winter by the cottage.
	_world.visible = true
	_stage_only = false
	_world._set_season("summer")
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	_hide_payloads(false)
	var garden := _centre(_garden_ids, 0.2)
	await _shoot("final-game-summer", _view.point(Vector2(1080, 900)) + Vector3(0, 3.0, 0),
		garden + Vector3(0, 0.10, 0), 50.0)
	_world._set_season("winter")
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	_hide_payloads(false)
	var cottage_group := _centre(_cottage_ids, 0.2)
	await _shoot("final-game-winter", _view.point(Vector2(760, 600)) + Vector3(0, 3.0, 0),
		cottage_group + Vector3(0, 0.10, 0), 50.0)
	_world._set_season("summer")
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	_hide_payloads(false)
	var game_cells: Array = [
		{"path": _out.path_join(_tag + "final-game-summer.png"), "label": "léto · zahrada"},
		{"path": _out.path_join(_tag + "final-game-winter.png"), "label": "zima · u domku"},
	]
	await _board("Finální varianta C ve hře", "Skutečné herní světlo, bez studiového fillu.",
		game_cells, 2, Vector2(570, 385), Vector2i(1190, 520), "final-game.jpg")

	var viewport := SubViewport.new()
	viewport.size = BOARD_2D.SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(BOARD_2D.new())
	await _frames(4)
	var image := viewport.get_texture().get_image()
	_save_jpg(image, _repo.path_join(_tag + "final-2d.jpg"))
	_save_jpg(image, _repo.path_join(_tag + "2d-portraits.jpg"))
	_captures.append(_repo.path_join(_tag + "final-2d.jpg"))
	viewport.queue_free()
	await process_frame


func _save_repo_current(file: String) -> void:
	var path := _repo.path_join(_tag + file)
	_save_jpg(_viewport.get_texture().get_image(), path)
	_captures.append(path)


func _stage_clear() -> void:
	for child in _stage.get_children():
		if child.has_meta("look_model") or child.has_meta("lod_model"): child.queue_free()


func _hide_payloads(hidden: bool) -> void:
	# The stage models live under `_stage`, not under `payload_root`, so hiding the root
	# removes every cargo figure and animal from the product shots in one step.
	_view.payload_root.visible = not hidden


func _centre(ids: Array, height: float) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for id in ids:
		if _view.payloads.has(id):
			sum += (_view.payloads[id] as Node3D).global_position
			count += 1
	return sum / maxi(1, count) + Vector3(0, height, 0)


func _shoot_stage(name: String, offset: Vector3, aim_offset := Vector3(0, 0.34, 0), fov := 38.0) -> void:
	await _shoot(name, _stage_origin + offset, _stage_origin + aim_offset, fov)


func _shoot(name: String, eye: Vector3, aim: Vector3, fov := 50.0) -> void:
	await _place_camera(eye, aim, fov)
	await _settle()
	if _stage_only: _hide_payloads(true)
	await _save_png(name)


func _place_camera(eye: Vector3, aim: Vector3, fov := 50.0) -> void:
	_view.camera.global_position = eye
	_view.camera.look_at(aim, Vector3.UP)
	_view.camera.fov = fov
	_view.camera.make_current()
	await process_frame


func _settle() -> void:
	var height := float(_viewport.size.y)
	_view.model_lod.update(height, true)
	var guard := 0
	while _view.model_lod._cursor != 0 and guard < 500:
		_view.model_lod.update(height)
		guard += 1
	_view.sync()
	await process_frame


func _save_png(name: String) -> void:
	await _frame()
	var path := _out.path_join(_tag + name + ".png")
	_viewport.get_texture().get_image().save_png(path)
	_captures.append(path)


func _save_jpg(image: Image, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	image.save_jpg(path, 0.84)


func _frames(count := 1) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _wants(stage: String) -> bool:
	return _only.is_empty() or _only.has(stage)


func _triangles(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var indices = arrays[Mesh.ARRAY_INDEX]
		count += (indices.size() if indices != null and not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return count


func _has_colour(colours: PackedColorArray, wanted: Color) -> bool:
	for colour in colours:
		if colour.is_equal_approx(wanted): return true
	return false


func _vec(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _write_manifest() -> void:
	if _manifest.is_empty(): return
	var absolute := _manifest
	if not absolute.is_absolute_path(): absolute = ProjectSettings.globalize_path("res://").path_join(_manifest)
	DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	var existing: Dictionary = {}
	if FileAccess.file_exists(absolute):
		var file := FileAccess.open(absolute, FileAccess.READ)
		if file != null:
			var parsed = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary: existing = parsed
	for key in _metrics: existing[key] = _metrics[key]
	existing["study"] = "character-art-iv-b"
	existing["date"] = "2026-12-10"
	existing["engine"] = Engine.get_version_info().string
	if DisplayServer.get_name() != "headless":
		existing["renderer"] = "Compatibility (OpenGL), " + str(RenderingServer.get_video_adapter_name())
	var file := FileAccess.open(absolute, FileAccess.WRITE)
	file.store_string(JSON.stringify(existing, "\t"))
	file.close()
	print("MANIFEST ", absolute)
