extends RefCounted
## The person: a hand-painted wooden toy figure with a large head, a rounded tunic, short
## legs, round shoes and round arms held a little away from the body.
##
## Every part is a small procedural mesh with its own vertex colours and the shared
## `view.vertex_material()`, so `pack_meshes` keeps the colours and the person stays one
## mesh, one material and one draw call. Most parts are surfaces of revolution (`_lathe`):
## two equal neighbouring rings give a crisp colour edge (belt, hem, cuffs) for free. The
## paint is soft local shading in the vertex colours, flat painted eyes with a highlight,
## cheeks, two-tone hair, cream trims and golden painted buttons.
##
## Contract: feet on y = 0, facing +X, anchors shared by every LOD. Merged-mesh triangle
## budget, Christmas cap included: LOD 0 <= 2500, LOD 1 <= 500, LOD 2 <= 100. LOD 1 keeps
## the same rounded shapes with fewer segments; LOD 2 keeps shoes, body and a round head
## with hair.

const Looks := preload("res://scripts/person_looks.gd")
const Outfits := preload("res://scripts/person_outfits.gd")
const Rig := preload("res://scripts/view3d/person_rig.gd")
const SKIN := Color("efc695")
const SKIN_SHADE := Color("e4b583")
const HAIR := Color("7a4f33")
const EYE := Color("3a2c27")
const MOUTH := Color("a9524a")
const CHEEK := Color("ef9488")
const BOOT := Color("6b4a33")
const BELT := Color("5b3f2c")
const TRIM := Color("f4e8cc")
const GOLD := Color("dcae45")
const CAP_RED := Color("c8322b")
## Walk-cycle parts baked into UV2 by `ShapeSink` while the pilot switch is on
## (x = part, y = weight 0..1): 1/2 legs, 3/4 arms (by z sign), 5/6 the skirt
## or long-coat hem split by side so the cloth follows its own leg a little
## and the swinging legs do not pierce it. The hip and shoulder pivots are the
## same for every look (legs at z = +-0.054, arms at z = +-0.085 below) and are
## mirrored as constants in the walk shader (`person_walk.gd`).
const PART_NONE := Rig.PART_BODY
const PART_LEG_ZPOS := Rig.PART_LEG_ZPOS
const PART_LEG_ZNEG := Rig.PART_LEG_ZNEG
const PART_ARM_ZPOS := Rig.PART_ARM_ZPOS
const PART_ARM_ZNEG := Rig.PART_ARM_ZNEG
const PART_SKIRT_ZPOS := Rig.PART_SKIRT_ZPOS
const PART_SKIRT_ZNEG := Rig.PART_SKIRT_ZNEG
const HIP_Y := Rig.HIP_HEIGHT
const HIP_Z := Rig.HIP_Z
const SHOULDER_Y := Rig.SHOULDER_Y
const SHOULDER_Z := Rig.SHOULDER_Z


## A vertex-colour recipe relative to the clothes (main) colour:
## result = main * mul + add, per channel. Every paint operation in this file is
## affine in the main colour, so one recipe describes a whole colour variant.
## `role` is an explicit tag for the few paints that used to compare base colours
## (`base == color`, `base == trousers`); identity/role stays stable for any colour.
class Paint extends RefCounted:
	var mul := Color(0, 0, 0, 0)
	var add := Color(0, 0, 0, 0)
	var role := ""

	func _init(m := Color(0, 0, 0, 0), a := Color(0, 0, 0, 0), r := "") -> void:
		mul = m
		add = a
		role = r

	## The main clothes colour itself: the only role that keeps the exact chest patch.
	static func main() -> Paint:
		return Paint.new(Color(1, 1, 1, 1), Color(0, 0, 0, 0), "main")

	func darkened(amount: float) -> Paint:
		var keep := 1.0 - amount
		return Paint.new(Color(mul.r * keep, mul.g * keep, mul.b * keep, mul.a),
			Color(add.r * keep, add.g * keep, add.b * keep, add.a))

	func lightened(amount: float) -> Paint:
		var keep := 1.0 - amount
		return Paint.new(Color(mul.r * keep, mul.g * keep, mul.b * keep, mul.a),
			Color(add.r * keep + amount, add.g * keep + amount, add.b * keep + amount, add.a))

	## A blend with a fixed colour or with another recipe; the role is not inherited.
	func blended(other, weight: float) -> Paint:
		var other_mul: Color = other.mul if other is Paint else Color(0, 0, 0, 0)
		var other_add: Color = other.add if other is Paint else other
		return Paint.new(mul.lerp(other_mul, weight), add.lerp(other_add, weight))

	## The same name as Color.lerp, so the existing paint expressions stay unchanged.
	func lerp(other, weight: float) -> Paint:
		return blended(other, weight)

	func evaluate(main: Color) -> Color:
		return Color(main.r * mul.r + add.r, main.g * mul.g + add.g, main.b * mul.b + add.b, main.a * mul.a + add.a)


## Collects the merged geometry once per look x LOD x cap, with a per-vertex recipe
## instead of a concrete colour. `variant(main)` then only evaluates the recipes and
## creates its own ArrayMesh; positions, normals and indices are shared and copied.
class ShapeSink extends RefCounted:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	## Eight floats per vertex: mul RGB/A and add RGB/A.
	var recipe := PackedFloat32Array()
	## Walk attribute per vertex (part, weight), baked only while the pilot
	## switch is on; variants written without it stay byte-identical to the
	## production meshes. Part codes mirror `PersonModel.PART_*` (1/2 legs,
	## 3/4 arms, 5/6 skirt/coat hem by side).
	var walk := PackedVector2Array()
	var walk_enabled := false

	## The UV2 of one vertex from its final model-space position and the part
	## the builder tagged: legs fade towards the hip, arms away from the
	## shoulder, and the skirt/coat hem blends by height and side.
	func _walk_uv(part: int, p: Vector3) -> Vector2:
		match part:
			1, 2:
				return Vector2(part, lerpf(1.0, 0.2, clampf((p.y - 0.07) / 0.08, 0.0, 1.0)))
			3, 4:
				var pivot: Vector3 = Rig.SHOULDER_PIVOT_ZPOS if part == 3 else Rig.SHOULDER_PIVOT_ZNEG
				var d := p.distance_to(pivot)
				return Vector2(part, clampf((d - 0.015) / 0.055, 0.12, 1.0))
			5, 6:
				var side := 5.0 if p.z >= 0.0 else 6.0
				return Vector2(side, clampf((0.19 - p.y) / 0.085, 0.0, 1.0) * 0.45)
		return Vector2.ZERO

	func append(source_vertices: PackedVector3Array, source_normals: PackedVector3Array, colours: Array, source_indices: PackedInt32Array, xform: Transform3D, part := 0) -> void:
		var base := vertices.size()
		var normal_basis := xform.basis.inverse().transposed()
		for point in source_vertices:
			var final_pos := xform * point
			vertices.append(final_pos)
			if walk_enabled:
				walk.append(_walk_uv(part, final_pos))
		for normal in source_normals: normals.append((normal_basis * normal).normalized())
		for colour in colours:
			if colour is Paint:
				recipe.append(colour.mul.r)
				recipe.append(colour.mul.g)
				recipe.append(colour.mul.b)
				recipe.append(colour.mul.a)
				recipe.append(colour.add.r)
				recipe.append(colour.add.g)
				recipe.append(colour.add.b)
				recipe.append(colour.add.a)
			else:
				recipe.append(0.0)
				recipe.append(0.0)
				recipe.append(0.0)
				recipe.append(0.0)
				recipe.append(colour.r)
				recipe.append(colour.g)
				recipe.append(colour.b)
				recipe.append(colour.a)
		for index in source_indices: indices.append(base + index)

	## Parts with their own material (the Christmas cap) carry one fixed colour.
	func append_mesh(mesh: Mesh, colour: Color, xform: Transform3D) -> void:
		for surface in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(surface)
			var source_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var source_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			if source_normals == null or source_normals.size() != source_vertices.size():
				source_normals = PackedVector3Array()
				source_normals.resize(source_vertices.size())
				source_normals.fill(Vector3.UP)
			var source_indices = arrays[Mesh.ARRAY_INDEX]
			if source_indices == null or source_indices.is_empty():
				source_indices = PackedInt32Array()
				source_indices.resize(source_vertices.size())
				for i in source_vertices.size(): source_indices[i] = i
			var colours: Array = []
			colours.resize(source_vertices.size())
			colours.fill(colour)
			append(source_vertices, source_normals, colours, source_indices, xform)

	func triangles() -> int:
		return indices.size() / 3

	func bytes() -> int:
		return vertices.size() * 12 + normals.size() * 12 + indices.size() * 4 + recipe.size() * 4 + walk.size() * 8

	## One recoloured ArrayMesh; every variant owns its colour array. With
	## `with_walk` the mesh also carries the baked UV2 walk attribute (the
	## arrays are shared with the shape, never copied per variant).
	func variant(colour: Color, with_walk := false) -> ArrayMesh:
		var colours := PackedColorArray()
		colours.resize(vertices.size())
		for i in vertices.size():
			var at := i * 8
			colours[i] = Color(
				colour.r * recipe[at] + recipe[at + 4],
				colour.g * recipe[at + 1] + recipe[at + 5],
				colour.b * recipe[at + 2] + recipe[at + 6],
				colour.a * recipe[at + 3] + recipe[at + 7])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = indices
		if with_walk and walk.size() == vertices.size() and not walk.is_empty():
			arrays[Mesh.ARRAY_TEX_UV2] = walk
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

## The head sits on a short neck, so a passenger's eyes (0.451 m) clear a wagon side.
const HEAD := Vector3(0.0, 0.454, 0.0)
const HEAD_RADIUS := Vector3(0.11, 0.11, 0.118)
## Heights of the face features, measured from the head centre.
const EYE_Y := -0.003
const CHEEK_Y := -0.03
const BROW_Y := 0.029
const NOSE_Y := -0.022
const SMILE_Y := -0.042

var view
var _owner
var _lod := 0
var _look := 0
## The clothing state (`person_outfits.gd`): 0/1 are today's plain/Christmas-cap
## dresses, 2..5 the enabled seasonal pilot states.
var _dress := 0
var _outfit: Dictionary = {}
var _profile: Dictionary = {}
var _skin := SKIN
var _skin_shade := SKIN_SHADE
var _hair := HAIR
var _accent := Color.WHITE
## Walk pilot: the part the next `_commit` stamps into the shape sink, and
## whether this build bakes the attribute at all (off at LOD 2 and while the
## walk request is off, for a byte-identical legacy mesh).
var _walk_part := PART_NONE
var _walk_enabled := false


func build(owner, model, color: Color, lod: int, dress: int, look := 0) -> void:
	_owner = owner
	view = owner.view
	_lod = lod
	_look = look
	_dress = dress
	_outfit = _seasonal_outfit(look, dress)
	# Look 0 is the approved C model: keep its original code path so every vertex stays
	# exactly where the golden test measured it.
	if look == 0:
		if lod == 2: _far(model, color, dress)
		else: _near(model, color, dress)
		return
	_profile = Looks.look(look)
	_skin = Looks.skin(_profile.skin)
	_skin_shade = _skin.darkened(0.07)
	_hair = Looks.hair(_profile.hair_color)
	_accent = Looks.accent(_profile.accent)
	if lod == 2: _far_look(model, color, dress)
	else: _near_look(model, color, dress)


## Builds the shared shape for one look x LOD x dress and records the colour recipe
## per vertex. The concrete model (`build`) stays available as the reference path.
func build_shape(owner, lod: int, dress: int, look: int) -> ShapeSink:
	_owner = owner
	view = owner.view
	_lod = lod
	_look = look
	_dress = dress
	_outfit = _seasonal_outfit(look, dress)
	if look != 0:
		_profile = Looks.look(look)
		_skin = Looks.skin(_profile.skin)
		_skin_shade = _skin.darkened(0.07)
		_hair = Looks.hair(_profile.hair_color)
		_accent = Looks.accent(_profile.accent)
	_walk_enabled = _lod < 2 and _walk_option_on()
	var sink := ShapeSink.new()
	sink.walk_enabled = _walk_enabled
	var main := Paint.main()
	if look == 0:
		if lod == 2: _far(sink, main, dress)
		else: _near(sink, main, dress)
	elif lod == 2:
		_far_look(sink, main, dress)
	else:
		_near_look(sink, main, dress)
	return sink


## The pilot switch of the owning view, read at shape-build time only (the
## per-frame path never looks). Uses the view's effective switch, so on a
## device where the animation is blocked (VLACKY-5 fallback) the UV2 recipe
## is not baked either. Views without options (test doubles) are off.
func _walk_option_on() -> bool:
	var renderer = _owner.view if _owner != null and "view" in _owner else null
	if renderer == null:
		return false
	# Either walk mode needs the UV2 part codes: the shader deforms by them,
	# the rigid split buckets triangles by them (VI-A2, PowerVR-safe).
	if renderer.has_method("_walk_mode_effective"):
		return String(renderer.call("_walk_mode_effective")) != ""
	var opts = renderer.get("options")
	var raw = opts.get("person_walk_request") if opts != null else null
	return raw != null and String(raw) != "off" and String(raw) != ""


## The outfit for this build, derived from the dress key alone: the legacy
## dresses 0/1 never wear one (so key 0 always holds the plain 0.34.0 geometry,
## whatever the switch state when it was built), and every seasonal dress
## (2..6, including the seasonal summer 6) dresses by request.
func _seasonal_outfit(look: int, dress: int) -> Dictionary:
	if dress < 2:
		return {}
	return Outfits.outfit(look, Outfits.dress_state(dress))


## The red Christmas cap: legacy dress 1 and the seasonal Christmas dress 5.
func _christmas_on() -> bool:
	return Outfits.is_christmas_dress(_dress)


func _layer() -> String:
	return String(_outfit.get("layer", "none"))


## A sweater, jacket or coat replaces the torso profile (and its details) instead
## of adding a shell on top, so the triangle budgets keep their headroom.
func _layer_covers() -> bool:
	return _layer() == "sweater" or _layer() == "jacket" or _layer() == "coat"


func _scarf_on() -> bool:
	return bool(_outfit.get("scarf", false))


func _knit_on() -> bool:
	return String(_outfit.get("headwear", "keep")) == "knit"


## LOD 0 and 1. Painted shading: darker feet, waist and underarms, lighter shoulders; a
## clean patch of the exact clothes colour stays on the chest.
func _near(model, color, dress: int) -> void:
	var near := _lod == 0
	var trousers = color.darkened(0.34)
	if trousers is Paint: trousers.role = "trousers"
	var big: int = 16 if near else 8
	var limb: int = 10 if near else 5
	var small: int = 6 if near else 4
	var by_height := func(low: float, high: float, dark: float, bright: float) -> Callable:
		return func(p: Vector3, base): return _shade(base, lerpf(dark, bright, clampf((p.y - low) / (high - low), 0.0, 1.0)))
	for z in [-0.054, 0.054]:
		var shoe := [[0.0, 0.0, 0.0, true], [0.0, 0.047, 0.029, true], [0.011, 0.06, 0.037], [0.03, 0.064, 0.04, true], [0.05, 0.055, 0.035], [0.064, 0.034, 0.024], [0.07, 0.0, 0.0, true]]
		_walk_part = PART_LEG_ZPOS if z > 0.0 else PART_LEG_ZNEG
		_lathe(model, _banded(_coarse(shoe), [[-1.0, BOOT.darkened(0.38)], [0.011, BOOT]] if near else [[-1.0, BOOT]]), 8 if near else 5, _at(Vector3(0.02, 0.0, z)),
			by_height.call(0.0, 0.07, 0.9, 1.14))
		_lathe(model, _banded([[0.05, 0.034, 0.034], [0.1, 0.036, 0.036], [0.14, 0.04, 0.04]], _leg_bands([[-1.0, trousers]], trousers)), limb, _at(Vector3(0.0, 0.0, z)),
			by_height.call(0.05, 0.14, 0.84, 1.0))
		_walk_part = PART_NONE
	# The tunic narrows to the shoulders; band edges sit on rings, so the colours cost no
	# extra triangles. A seasonal layer swaps this profile for its own (see _season_profile).
	var tunic := [[0.122, 0.0, 0.0, true], [0.126, 0.05, 0.058], [0.138, 0.078, 0.09], [0.15, 0.088, 0.101, true], [0.153, 0.098, 0.112, true], [0.165, 0.099, 0.113],
		[0.199, 0.094, 0.108, true], [0.212, 0.092, 0.106, true], [0.24, 0.087, 0.1], [0.275, 0.079, 0.092, true], [0.3, 0.071, 0.084], [0.32, 0.061, 0.073, true],
		[0.335, 0.046, 0.056], [0.345, 0.0, 0.0, true]]
	var bands := [[-1.0, trousers], [0.15, TRIM], [0.165, color], [0.199, BELT], [0.212, color]] if near else [[-1.0, trousers], [0.15, color], [0.199, BELT], [0.212, color]]
	if _layer_covers():
		tunic = _season_profile(_layer())
		bands = _season_bands(color)
	_walk_part = PART_SKIRT_ZPOS if _layer() == "coat" else PART_NONE
	_lathe(model, _banded(_coarse(tunic), bands), big, Transform3D.IDENTITY, _tunic_paint(color))
	_walk_part = PART_NONE
	_lathe(model, _plain(_coarse([[0.316, 0.058, 0.07], [0.323, 0.068, 0.08], [0.333, 0.065, 0.077], [0.341, 0.05, 0.06]]), _collar_colour(TRIM, near)), big)
	if near and _layer() == "jacket": _seasonal_placket(model)
	# A short neck in the chin's shadow between the collar and the head.
	_lathe(model, _plain([[0.334, 0.036, 0.039], [HEAD.y - HEAD_RADIUS.y + 0.012, 0.036, 0.039]], _shade(SKIN, 0.9)), limb)
	# One arm a little further forward, so the figure does not look stiff.
	for z in [-0.085, 0.085]:
		var swing := 0.2 if z > 0.0 else 0.06
		var arm := Transform3D(Basis.from_euler(Vector3(-signf(z) * 0.42, 0.0, swing)), Vector3(0.0, 0.3, z))
		var sleeve := [[-0.16, 0.0, 0.0, true], [-0.152, 0.02, 0.02], [-0.138, 0.03, 0.03, true], [-0.122, 0.026, 0.026], [-0.11, 0.032, 0.033, true],
			[-0.097, 0.033, 0.034], [-0.045, 0.032, 0.033], [-0.005, 0.034, 0.035, true], [0.02, 0.027, 0.028], [0.032, 0.0, 0.0, true]]
		var cuff := [[-1.0, SKIN], [-0.122, TRIM], [-0.097, color]] if near else [[-1.0, SKIN], [-0.11, color]]
		_walk_part = PART_ARM_ZPOS if z > 0.0 else PART_ARM_ZNEG
		_lathe(model, _banded(_coarse(sleeve), _seasonal_sleeve_bands(cuff, color, near)), limb, arm, _arm_paint(color))
		_walk_part = PART_NONE
	# Head, ears and hair: a lighter crown and a darker chin.
	var head_paint := func(p: Vector3, base: Color) -> Color:
		return _shade(base, 0.965 + 0.06 * (p.y + 0.5) - 0.06 * smoothstep(-0.28, -0.48, p.y))
	_lathe(model, _plain(_ellipsoid(10 if near else 5, 0.0, 0.5, 0.5, 0.5), SKIN), big, _scaled(HEAD, HEAD_RADIUS * 2.0), head_paint)
	for z in [-0.117, 0.117]:
		_ball(model, Vector3(-0.004, HEAD.y - 0.005, z), Vector3(0.032, 0.048, 0.028), SKIN_SHADE, small, 4 if near else 2)
	_hair_shell(model, HEAD + Vector3(-0.002, 0.0, 0.0), HEAD_RADIUS, 20 if near else 8, 6 if near else 2, _hairline, _two_tone_hair)
	if not _christmas_on() and not _knit_on():
		# A tuft on the crown, leaning back; a winter or Christmas cap would hide it.
		var tuft := [[0.0, 0.022, 0.018], [0.024, 0.014, 0.012], [0.046, 0.0, 0.0]]
		_lathe(model, _plain(tuft, HAIR.lightened(0.1)), 6 if near else 4, Transform3D(Basis.from_euler(Vector3(0.25, 0.0, 0.95)), Vector3(-0.03, HEAD.y + 0.1, 0.012)))
		if near: _lathe(model, _plain(tuft, HAIR), 6, Transform3D(Basis.from_euler(Vector3(-0.35, 0.0, 1.15)).scaled_local(Vector3.ONE * 0.8), Vector3(-0.05, HEAD.y + 0.095, -0.018)))
	_face(model)
	# A seasonal layer covers the jacket details, so they (and their triangles) stay out.
	if near and not _layer_covers(): _clothes(model, color)
	if near and _scarf_on(): _seasonal_scarf(model)
	if _knit_on(): _knit_cap(model, near)
	if _christmas_on(): _christmas_cap(model, Vector3(-0.002, HEAD.y + 0.048, 0.0), Vector2(0.119, 0.127))


# --- Catalogue looks (look > 0) ----------------------------------------------------------

## Torso profiles [y, rx, rz, kept at LOD 1] of the catalogue clothes. The jacket is the C
## tunic; the sweater is a little fuller with a ribbed hem; the dress has a fitted bodice, a
## marked waist and a flared skirt; the uniform jacket reaches lower over the trousers.
const TUNIC := [[0.122, 0.0, 0.0, true], [0.126, 0.05, 0.058], [0.138, 0.078, 0.09], [0.15, 0.088, 0.101, true], [0.153, 0.098, 0.112, true], [0.165, 0.099, 0.113],
	[0.199, 0.094, 0.108, true], [0.212, 0.092, 0.106, true], [0.24, 0.087, 0.1], [0.275, 0.079, 0.092, true], [0.3, 0.071, 0.084], [0.32, 0.061, 0.073, true],
	[0.335, 0.046, 0.056], [0.345, 0.0, 0.0, true]]
const SWEATER := [[0.122, 0.0, 0.0, true], [0.126, 0.052, 0.06], [0.135, 0.084, 0.096], [0.142, 0.097, 0.11, true], [0.156, 0.1, 0.114], [0.17, 0.098, 0.112, true],
	[0.2, 0.096, 0.11], [0.24, 0.089, 0.102, true], [0.275, 0.081, 0.094, true], [0.3, 0.073, 0.086], [0.32, 0.063, 0.075, true], [0.335, 0.048, 0.058],
	[0.345, 0.0, 0.0, true]]
const DRESS := [[0.112, 0.0, 0.0, true], [0.112, 0.124, 0.138, true], [0.121, 0.131, 0.146], [0.134, 0.128, 0.143], [0.165, 0.112, 0.126, true],
	[0.195, 0.092, 0.105], [0.212, 0.083, 0.096, true], [0.226, 0.085, 0.098, true], [0.25, 0.085, 0.098], [0.275, 0.079, 0.092, true], [0.3, 0.071, 0.084],
	[0.32, 0.061, 0.073, true], [0.335, 0.046, 0.056], [0.345, 0.0, 0.0, true]]
const UNIFORM := [[0.118, 0.0, 0.0, true], [0.121, 0.052, 0.06], [0.13, 0.083, 0.095], [0.138, 0.096, 0.109, true], [0.15, 0.1, 0.114, true], [0.165, 0.099, 0.113],
	[0.199, 0.094, 0.108, true], [0.212, 0.092, 0.106, true], [0.24, 0.087, 0.1], [0.275, 0.079, 0.092, true], [0.3, 0.071, 0.084], [0.32, 0.061, 0.073, true],
	[0.335, 0.046, 0.056], [0.345, 0.0, 0.0, true]]
## Seasonal torso profiles (Character Art V pilot): a sweater ending at the hips,
## a jacket a little lower and a long coat over the trousers. Radii sit about a
## centimetre proud of the tunic, rings marked `true` survive LOD 1.
const SEASON_SWEATER := [[0.132, 0.093, 0.107, true], [0.142, 0.1, 0.114, true], [0.17, 0.108, 0.123, true], [0.212, 0.104, 0.119, true],
	[0.24, 0.098, 0.112], [0.275, 0.09, 0.104, true], [0.3, 0.082, 0.096], [0.32, 0.07, 0.082, true], [0.335, 0.055, 0.067], [0.345, 0.0, 0.0, true]]
const SEASON_JACKET := [[0.138, 0.09, 0.103, true], [0.15, 0.099, 0.113, true], [0.165, 0.109, 0.124, true], [0.199, 0.104, 0.119, true],
	[0.212, 0.102, 0.117, true], [0.24, 0.097, 0.111], [0.275, 0.089, 0.103, true], [0.3, 0.081, 0.095], [0.32, 0.071, 0.085, true],
	[0.335, 0.056, 0.068], [0.345, 0.0, 0.0, true]]
const SEASON_COAT := [[0.098, 0.112, 0.128, true], [0.122, 0.108, 0.124, true], [0.15, 0.098, 0.112, true], [0.165, 0.109, 0.124],
	[0.199, 0.104, 0.119, true], [0.212, 0.102, 0.117, true], [0.24, 0.097, 0.111], [0.275, 0.089, 0.103, true], [0.3, 0.081, 0.095],
	[0.32, 0.071, 0.085, true], [0.335, 0.056, 0.068], [0.345, 0.0, 0.0, true]]
## The open-front vest shell over the base torso (front gap of about ±32 degrees,
## so the shirt or sweater chest with the exact clothes colour stays visible).
const SEASON_VEST := [[0.17, 0.108, 0.123, true], [0.199, 0.103, 0.118, true], [0.24, 0.096, 0.11], [0.275, 0.088, 0.102],
	[0.3, 0.08, 0.094], [0.322, 0.07, 0.084], [0.338, 0.055, 0.067, true]]
## The sleeve profile shared by every look (shoulder at 0.032, hand at -0.16).
const SLEEVE := [[-0.16, 0.0, 0.0, true], [-0.152, 0.02, 0.02], [-0.138, 0.03, 0.03, true], [-0.122, 0.026, 0.026], [-0.11, 0.032, 0.033, true],
	[-0.097, 0.033, 0.034], [-0.045, 0.032, 0.033], [-0.005, 0.034, 0.035, true], [0.02, 0.027, 0.028], [0.032, 0.0, 0.0, true]]
## The cream shirt under a waistcoat.
const SHIRT := Color("f2ebdc")
## Mouth paint per catalogue skin tone: the C mouth on light skin, deeper on darker skin, so
## the smile keeps its contrast on every tone.
const MOUTHS := [Color("a9524a"), Color("a9524a"), Color("8a372f"), Color("5a201c")]


## LOD 0 and 1 of a catalogue look. The body proportions are shared; the clothes style
## changes the torso silhouette and trims, and hair, skin and accessories come from the
## look's fixed tuple. The exact clothes colour always keeps a clean patch on the chest.
func _near_look(model, color, dress: int) -> void:
	var near := _lod == 0
	var clothes: int = _profile.clothes
	var trousers = color.darkened(0.34)
	if trousers is Paint: trousers.role = "trousers"
	var big: int = 16 if near else 8
	var limb: int = 10 if near else 5
	var small: int = 6 if near else 4
	var by_height := func(low: float, high: float, dark: float, bright: float) -> Callable:
		return func(p: Vector3, base): return _shade(base, lerpf(dark, bright, clampf((p.y - low) / (high - low), 0.0, 1.0)))
	var leg_colour = trousers
	if clothes == 2: leg_colour = color.darkened(0.12)
	elif clothes == 3: leg_colour = _outfit.get("tights", _skin)
	for z in [-0.054, 0.054]:
		var shoe := [[0.0, 0.0, 0.0, true], [0.0, 0.047, 0.029, true], [0.011, 0.06, 0.037], [0.03, 0.064, 0.04, true], [0.05, 0.055, 0.035], [0.064, 0.034, 0.024], [0.07, 0.0, 0.0, true]]
		_walk_part = PART_LEG_ZPOS if z > 0.0 else PART_LEG_ZNEG
		_lathe(model, _banded(_coarse(shoe), [[-1.0, BOOT.darkened(0.38)], [0.011, BOOT]] if near else [[-1.0, BOOT]]), 8 if near else 5, _at(Vector3(0.02, 0.0, z)),
			by_height.call(0.0, 0.07, 0.9, 1.14))
		# Overalls have rolled-up hems in a lighter shade of the same fabric.
		var leg_bands := [[-1.0, leg_colour.lerp(TRIM, 0.4)], [0.072, leg_colour]] if clothes == 2 and near else [[-1.0, leg_colour]]
		leg_bands = _leg_bands(leg_bands, leg_colour)
		_lathe(model, _banded(_coarse([[0.05, 0.034, 0.034], [0.1, 0.036, 0.036], [0.14, 0.04, 0.04]]), leg_bands), limb, _at(Vector3(0.0, 0.0, z)),
			by_height.call(0.05, 0.14, 0.86, 1.0))
		_walk_part = PART_NONE
	_torso_look(model, color, trousers, near, big)
	_lathe(model, _plain([[0.334, 0.036, 0.039], [HEAD.y - HEAD_RADIUS.y + 0.012, 0.036, 0.039]], _shade(_skin, 0.9)), limb)
	_sleeves_look(model, color, near, limb)
	var head_paint := func(p: Vector3, base: Color) -> Color:
		return _shade(base, 0.965 + 0.06 * (p.y + 0.5) - 0.06 * smoothstep(-0.28, -0.48, p.y))
	_lathe(model, _plain(_ellipsoid(10 if near else 5, 0.0, 0.5, 0.5, 0.5), _skin), big, _scaled(HEAD, HEAD_RADIUS * 2.0), head_paint)
	# Shoulder-length hair covers the ears.
	if _profile.hair != 3:
		for z in [-0.117, 0.117]:
			_ball(model, Vector3(-0.004, HEAD.y - 0.005, z), Vector3(0.032, 0.048, 0.028), _skin_shade, small, 4 if near else 2)
	_hair_shell(model, HEAD + Vector3(-0.002, 0.0, 0.0), HEAD_RADIUS, 20 if near else 8, 6 if near else 2, _hairline_look, _two_tone_look)
	_hair_extras(model, near)
	_face_look(model)
	# A covering seasonal layer replaces the garment details (coat buttons for the
	# railway uniform are drawn on the coat instead).
	if near and not _layer_covers():
		_garment_details(model, color)
	elif near and _profile.clothes == 5:
		_seasonal_uniform_buttons(model)
	if not _christmas_on():
		if _knit_on():
			_knit_cap(model, near)
		elif String(_outfit.get("headwear", "keep")) != "none":
			_headwear_look(model, near)
	_dressed_accessories(model, near, _christmas_on())
	if _christmas_on():
		_christmas_cap(model, Vector3(-0.002, HEAD.y + 0.048, 0.0), Vector2(0.119, 0.127))


## The torso of a catalogue look: its own silhouette per clothes style (jacket, sweater,
## overalls, dress, waistcoat, uniform) with collars, bib and straps that stay at LOD 1.
func _torso_look(model, color, trousers, near: bool, big: int) -> void:
	var clothes: int = _profile.clothes
	var profile: Array = TUNIC
	var bands: Array
	if _layer_covers():
		# The seasonal sweater/jacket/coat replaces the clothes torso and its collar.
		_walk_part = PART_SKIRT_ZPOS if _layer() == "coat" else PART_NONE
		_lathe(model, _banded(_coarse(_season_profile(_layer())), _season_bands(color)), big, Transform3D.IDENTITY, _tunic_paint(color))
		_walk_part = PART_NONE
		var collar = TRIM if bool(_outfit.get("trim", false)) else color.darkened(0.16)
		_lathe(model, _plain(_coarse([[0.316, 0.064, 0.076], [0.326, 0.072, 0.085], [0.338, 0.066, 0.078], [0.346, 0.052, 0.064]]), _collar_colour(collar, near)), big if near else 6)
		if near and _layer() == "jacket": _seasonal_placket(model)
		return
	match clothes:
		1:
			# Sweater: a ribbed hem and two cream stripes tinted by the clothes colour.
			profile = SWEATER
			var rib = color.darkened(0.16)
			var stripe = color.lerp(TRIM, 0.72)
			bands = [[-1.0, trousers], [0.142, rib], [0.17, color], [0.2, stripe], [0.212, color], [0.3, stripe], [0.312, color]] if near else [[-1.0, trousers], [0.142, rib], [0.17, color], [0.3, stripe], [0.32, color]]
		2:
			# Overalls over a striped T-shirt; band edges sit on existing rings where they can.
			bands = [[-1.0, color.darkened(0.12)], [0.212, TRIM], [0.24, _accent], [0.252, TRIM], [0.275, _accent], [0.287, TRIM], [0.3, _accent], [0.31, TRIM]] if near else [[-1.0, color.darkened(0.12)], [0.212, TRIM]]
		3:
			# Dress: a cream hem trim, the flared skirt and a sash at the waist, all on rings.
			profile = DRESS
			bands = [[-1.0, TRIM], [0.121, color], [0.212, _accent], [0.226, color]] if near else [[-1.0, color], [0.212, _accent], [0.226, color]]
		4:
			# Waistcoat in the clothes colour with a darker hem; the shirt shows at the neck.
			bands = [[-1.0, trousers], [0.15, color.darkened(0.22)], [0.165, color]]
		5:
			# Railway uniform: a longer jacket with a dark hem edge and a belt.
			profile = UNIFORM
			bands = [[-1.0, trousers], [0.138, color.darkened(0.22)], [0.15, color], [0.199, BELT], [0.212, color]] if near else [[-1.0, trousers], [0.138, color], [0.199, BELT], [0.212, color]]
		_:
			bands = [[-1.0, trousers], [0.15, TRIM], [0.165, color], [0.199, BELT], [0.212, color]] if near else [[-1.0, trousers], [0.15, color], [0.199, BELT], [0.212, color]]
	_walk_part = PART_SKIRT_ZPOS if clothes == 3 else PART_NONE
	_lathe(model, _banded(_coarse(profile), bands), big, Transform3D.IDENTITY, _tunic_paint(color))
	_walk_part = PART_NONE
	match clothes:
		1:
			# A rolled crew neck in the rib colour.
			_lathe(model, _plain(_coarse([[0.318, 0.062, 0.074, true], [0.326, 0.07, 0.082], [0.336, 0.066, 0.078, true], [0.344, 0.046, 0.055, true]]), color.darkened(0.16)), big)
		2:
			# The bib is the exact clothes colour; straps cross on the back.
			var bib := [[0.2, 0.097, 0.111], [0.24, 0.092, 0.106, true], [0.275, 0.084, 0.098], [0.304, 0.076, 0.089]]
			_lathe(model, _plain(_coarse(bib), color), 6 if near else 4, Transform3D.IDENTITY, _tunic_paint(color), -0.5, 1.0)
			for side in [-1.0, 1.0]: _strap(model, side, color.darkened(0.24), near)
		3:
			# A round cream collar; babička also wears an apron over the skirt.
			_lathe(model, _plain(_coarse([[0.317, 0.06, 0.072], [0.325, 0.074, 0.086, true], [0.334, 0.069, 0.081], [0.342, 0.05, 0.06, true]]), _collar_colour(TRIM, near)), big if near else 6)
			if Looks.has(_look, "apron"):
				var apron := [[0.128, 0.134, 0.149], [0.165, 0.115, 0.129], [0.21, 0.086, 0.099]]
				_lathe(model, _plain(_coarse(apron), Color("efe6d4")), 6 if near else 3, Transform3D.IDENTITY, _tunic_paint(color), -0.48, 0.96)
		4:
			_lathe(model, _plain(_coarse([[0.323, 0.068, 0.08], [0.333, 0.065, 0.077], [0.341, 0.05, 0.06]]), SHIRT), 10 if near else 6)
		5:
			# A stand-up collar in the dark uniform accent.
			_lathe(model, _plain(_coarse([[0.322, 0.06, 0.071, true], [0.33, 0.056, 0.066], [0.354, 0.045, 0.053, true]]), _accent), 10 if near else 6)
		_:
			_lathe(model, _plain(_coarse([[0.316, 0.058, 0.07], [0.323, 0.068, 0.08], [0.333, 0.065, 0.077], [0.341, 0.05, 0.06]]), TRIM), big)
	if _layer() == "vest":
		# An open-front shell in the outfit's contrasting muted colour over the
		# base torso (the clothes colour stays visible on sleeves and chest).
		var vest_colour: Color = _outfit.get("vest_color", color.darkened(0.22))
		_lathe(model, _banded(_coarse(SEASON_VEST), [[-1.0, vest_colour.darkened(0.18)], [0.199, vest_colour]]), 12 if near else 6, Transform3D.IDENTITY, _tunic_paint(color), 0.55, TAU - 1.1)


## Sleeves of the catalogue clothes: ribbed sweater cuffs, short T-shirt sleeves under the
## overalls, short dress sleeves with a cream edge, the cream shirt under a waistcoat and
## gold piping on the uniform.
func _sleeves_look(model, color, near: bool, limb: int) -> void:
	var sleeve_colour = color
	var cuff: Array
	match _profile.clothes:
		1: cuff = [[-1.0, _skin], [-0.126, color.darkened(0.16)], [-0.094, color]] if near else [[-1.0, _skin], [-0.11, color]]
		2:
			sleeve_colour = TRIM
			cuff = [[-1.0, _skin], [-0.052, TRIM]]
		3: cuff = [[-1.0, _skin], [-0.072, TRIM], [-0.062, color]] if near else [[-1.0, _skin], [-0.07, color]]
		4:
			sleeve_colour = SHIRT
			cuff = [[-1.0, _skin], [-0.122, SHIRT.darkened(0.07)], [-0.097, SHIRT]] if near else [[-1.0, _skin], [-0.11, SHIRT]]
		5: cuff = [[-1.0, _skin], [-0.122, GOLD], [-0.113, color]] if near else [[-1.0, _skin], [-0.11, color]]
		_: cuff = [[-1.0, _skin], [-0.122, TRIM], [-0.097, color]] if near else [[-1.0, _skin], [-0.11, color]]
	if _layer_covers(): sleeve_colour = color
	cuff = _seasonal_sleeve_bands(cuff, sleeve_colour, near)
	for z in [-0.085, 0.085]:
		var swing := 0.2 if z > 0.0 else 0.06
		var arm := Transform3D(Basis.from_euler(Vector3(-signf(z) * 0.42, 0.0, swing)), Vector3(0.0, 0.3, z))
		_walk_part = PART_ARM_ZPOS if z > 0.0 else PART_ARM_ZNEG
		_lathe(model, _banded(_coarse(SLEEVE), cuff), limb, arm, _arm_paint(sleeve_colour))
		_walk_part = PART_NONE


## LOD 0 details of the clothes: C jacket trims, overall pocket and buttons, waistcoat
## V-neck, tie and buttons, uniform buttons and epaulettes.
func _garment_details(model, color) -> void:
	match _profile.clothes:
		0: _clothes(model, color)
		2: _overall_details(model, color)
		4: _vest_details(model)
		5: _uniform_details(model)


## The torso profile of a covering seasonal layer.
func _season_profile(layer: String) -> Array:
	match layer:
		"coat":
			return SEASON_COAT
		"jacket":
			return SEASON_JACKET
	return SEASON_SWEATER


## Bands of a covering seasonal layer: a hem band (light trim on a coat, a darker
## shade otherwise), the clothes colour with the belt band kept, exact chest paint.
func _season_bands(color) -> Array:
	# Hem edges sit on profile rings, so the band split costs no extra LOD 1 band.
	var hem_edge := 0.122 if _layer() == "coat" else (0.17 if _layer() == "sweater" else 0.165)
	var hem = TRIM if bool(_outfit.get("trim", false)) else color.darkened(0.16)
	return [[-1.0, hem], [hem_edge, color], [0.199, BELT], [0.212, color]]


## Tall boots repaint the lower leg (no extra triangles); otherwise the base bands.
func _leg_bands(base: Array, leg_colour) -> Array:
	if String(_outfit.get("boots", "low")) == "tall":
		return [[-1.0, BOOT], [0.105, leg_colour]]
	return base


## Sleeve bands of a seasonal outfit: a covering layer recolours the whole sleeve
## in the clothes colour (long to the wrist, or short above the forearm), with
## light cuff trim when asked; mittens repaint the hand band of any base sleeve.
func _seasonal_sleeve_bands(base: Array, main_colour, near: bool) -> Array:
	if _outfit.is_empty():
		return base
	var hand = _outfit.get("mitten_color", _skin) if bool(_outfit.get("mittens", false)) else _skin
	if _layer_covers():
		# At LOD 1 the wrist edge sits on an existing sleeve ring (-0.138) and the
		# cuff trim stripe stays out, so the bands add no triangles there.
		var wrist := -0.08
		if String(_outfit.get("sleeves", "long")) == "long":
			wrist = -0.145 if near else -0.138
		var bands := [[-1.0, hand], [wrist, main_colour]]
		if bool(_outfit.get("trim", false)) and wrist < -0.1:
			if near:
				bands = [[-1.0, hand], [wrist, main_colour], [-0.125, TRIM], [-0.105, main_colour]]
			else:
				# LOD 1: the cuff band sits between two existing sleeve rings, so
				# the light cuff still reads from the game overhead view.
				bands = [[-1.0, hand], [wrist, TRIM], [-0.11, main_colour]]
		return bands
	# Summer short sleeves (V-B): shorten a long base sleeve at the forearm band.
	# Dress sleeves are already short (their skin edge sits above -0.08), so they
	# keep their base bands untouched.
	if String(_outfit.get("sleeves", "long")) == "short" and base.size() >= 2 and float(base[1][0]) < -0.09:
		return [[-1.0, hand], [-0.08, main_colour]]
	if bool(_outfit.get("mittens", false)):
		var out: Array = base.duplicate()
		out[0] = [-1.0, hand]
		return out
	return base


## At LOD 1 the scarf is the recoloured collar band (no new geometry); at LOD 0 it
## is drawn by `_seasonal_scarf` and the collar keeps its own colour.
func _collar_colour(default_colour, near: bool):
	if _scarf_on() and not near:
		return _outfit.get("scarf_color", default_colour)
	return default_colour


## The seasonal scarf at LOD 0: a neck ring and a short tail down the front.
## It replaces a look's own scarf accessory, so the two never stack.
func _seasonal_scarf(model) -> void:
	var colour: Color = _outfit.get("scarf_color", _accent)
	_lathe(model, _plain([[0.332, 0.068, 0.076], [0.34, 0.081, 0.089], [0.356, 0.081, 0.089], [0.364, 0.068, 0.076]], colour), 10)
	_ball(model, Vector3(0.078, 0.288, 0.042), Vector3(0.032, 0.092, 0.046), colour, 5, 2)


## The seasonal knitted cap (a kulich): a tall rounded dome, a lighter folded
## brim band with painted ribs above the forehead and a pom-pom in the brim
## colour. LOD 1 keeps the brim as a band of the simpler dome plus a small pom;
## the top stays below the Christmas cap's tip at every LOD.
func _knit_cap(model, near: bool) -> void:
	var knit: Color = _outfit.get("knit_color", _accent)
	var brim: Color = _outfit.get("brim_color", knit.lightened(0.32))
	var pom_on := bool(_outfit.get("pom", false))
	if String(_outfit.get("knit_style", "pom")) == "beanie":
		# The second winter cap shape: a lower, closer dome with a wide dark
		# folded brim and no pom-pom.
		var beanie_brim: Color = knit.darkened(0.22)
		if near:
			var dome_b := [[HEAD.y + 0.042, 0.122, 0.129], [HEAD.y + 0.075, 0.124, 0.131], [HEAD.y + 0.105, 0.112, 0.118], [HEAD.y + 0.128, 0.07, 0.074], [HEAD.y + 0.135, 0.0, 0.0]]
			_lathe(model, _plain(dome_b, knit), 10)
			var rib_b := func(p: Vector3, base):
				return _shade(base, 0.88 + 0.12 * absf(sin(atan2(p.z, p.x) * 9.0)))
			_lathe(model, _plain([[HEAD.y + 0.03, 0.127, 0.134], [HEAD.y + 0.066, 0.129, 0.136], [HEAD.y + 0.078, 0.125, 0.132]], beanie_brim), 10, Transform3D.IDENTITY, rib_b)
		else:
			var dome_b := [[HEAD.y + 0.04, 0.122, 0.129], [HEAD.y + 0.08, 0.123, 0.13], [HEAD.y + 0.115, 0.1, 0.105], [HEAD.y + 0.135, 0.0, 0.0]]
			_lathe(model, _banded(dome_b, [[-1.0, beanie_brim], [HEAD.y + 0.08, knit]]), 6)
		return
	if near:
		var dome := [[HEAD.y + 0.05, 0.119, 0.126], [HEAD.y + 0.085, 0.123, 0.13], [HEAD.y + 0.12, 0.11, 0.116], [HEAD.y + 0.148, 0.08, 0.085], [HEAD.y + 0.166, 0.041, 0.044], [HEAD.y + 0.172, 0.0, 0.0]]
		_lathe(model, _plain(dome, knit), 10)
		var rib := func(p: Vector3, base):
			return _shade(base, 0.88 + 0.12 * absf(sin(atan2(p.z, p.x) * 9.0)))
		_lathe(model, _plain([[HEAD.y + 0.036, 0.124, 0.131], [HEAD.y + 0.066, 0.127, 0.134], [HEAD.y + 0.078, 0.123, 0.13]], brim), 10, Transform3D.IDENTITY, rib)
		if pom_on:
			_ball(model, Vector3(-0.004, HEAD.y + 0.178, 0.0), Vector3.ONE * 0.08, brim, 5, 2)
	else:
		var dome := [[HEAD.y + 0.04, 0.121, 0.128], [HEAD.y + 0.08, 0.122, 0.129], [HEAD.y + 0.125, 0.098, 0.104], [HEAD.y + 0.16, 0.0, 0.0]]
		_lathe(model, _banded(dome, [[-1.0, brim], [HEAD.y + 0.08, knit]]), 6)
		if pom_on:
			_ball(model, Vector3(-0.004, HEAD.y + 0.168, 0.0), Vector3.ONE * 0.062, brim, 4, 2)


## The light front placket of a seasonal jacket (LOD 0): a painted strip down
## the chest so the spring/winter jacket reads apart from the summer clothes.
func _seasonal_placket(model) -> void:
	var strip := [[0.168, 0.111, 0.125], [0.2, 0.106, 0.12], [0.24, 0.099, 0.113], [0.275, 0.091, 0.105], [0.3, 0.083, 0.097], [0.318, 0.074, 0.088]]
	_lathe(model, _plain(strip, TRIM), 2, Transform3D.IDENTITY, Callable(), -0.13, 0.26)


## Golden buttons down the front of the railway winter coat (the uniform details
## sit on the base torso, under the coat profile, so they are skipped there).
func _seasonal_uniform_buttons(model) -> void:
	for y in [0.31, 0.285, 0.26]:
		var button: Array = _torso_point(y, 0.0, 1.0, 0.0115)
		_disc(model, button[0], button[1], Vector3(0.012, 0.003, 0.012), GOLD, 6)


## A strap of the overalls from the bib corner over the shoulder, crossing on the back.
func _strap(model, side: float, colour, near: bool) -> void:
	var lift := 0.0035 if side > 0.0 else 0.0045
	var path: Array = [_torso_point(0.298, side * 0.043, 1.0, lift), _torso_point(0.318, side * 0.047, 1.0, lift)]
	path.append([Vector3(0.0, 0.3405, side * 0.049), Vector3(0.0, 1.0, side * 0.35)])
	if near:
		for row in [[0.318, 0.047], [0.29, 0.038], [0.25, 0.012], [0.212, -0.016]]: path.append(_torso_point(row[0], side * row[1], -1.0, lift))
	else:
		for row in [[0.31, 0.046], [0.212, -0.016]]: path.append(_torso_point(row[0], side * row[1], -1.0, lift))
	_ribbon(model, path, 0.0085, colour)


## A small bib pocket and two golden buttons on the overalls.
func _overall_details(model, color) -> void:
	var pocket: Array = _torso_point(0.258, 0.0, 1.0, 0.007)
	_ball(model, pocket[0], Vector3(0.006, 0.042, 0.04), color.darkened(0.12), 4, 2, _facing(pocket[1], PI * 0.25))
	var flap: Array = _torso_point(0.279, 0.0, 1.0, 0.0075)
	_ribbon(model, [[flap[0] + Vector3(0, 0, -0.016), flap[1]], [flap[0] + Vector3(0, 0, 0.016), flap[1]]], 0.003, color.lightened(0.25))
	for z in [-0.043, 0.043]:
		var button: Array = _torso_point(0.298, z, 1.0, 0.0075)
		_disc(model, button[0], button[1], Vector3(0.013, 0.003, 0.013), GOLD, 6)


## The waistcoat: a cream V-neck with a tie in the accent, three golden buttons and two
## welt pockets.
func _vest_details(model) -> void:
	var lift := 0.0018
	var v: Array = [_torso_point(0.257, 0.0, 1.0, lift), _torso_point(0.296, -0.019, 1.0, lift), _torso_point(0.296, 0.019, 1.0, lift),
		_torso_point(0.328, -0.04, 1.0, lift), _torso_point(0.328, 0.04, 1.0, lift), _torso_point(0.337, 0.0, 1.0, lift)]
	_patch(model, v, [[0, 2, 1], [1, 2, 5], [1, 5, 3], [2, 4, 5]], SHIRT)
	var tie: Array = []
	for y in [0.334, 0.31, 0.285, 0.264]: tie.append(_torso_point(y, 0.0, 1.0, 0.0034))
	_ribbon(model, tie, 0.0068, _accent)
	var knot: Array = _torso_point(0.333, 0.0, 1.0, 0.004)
	_ball(model, knot[0], Vector3(0.012, 0.014, 0.018), _accent.darkened(0.15), 6, 2, _facing(knot[1]))
	for y in [0.243, 0.222, 0.201]:
		var button: Array = _torso_point(y, 0.0, 1.0, 0.0012)
		_disc(model, button[0], button[1], Vector3(0.011, 0.003, 0.011), GOLD, 6)
	for side in [-1.0, 1.0]:
		var a: Array = _torso_point(0.212, side * 0.032, 1.0, 0.0012)
		var b: Array = _torso_point(0.214, side * 0.066, 1.0, 0.0012)
		_ribbon(model, [a, b], 0.0026, BELT)


## The railway uniform: two rows of golden buttons, a golden buckle and dark epaulettes.
func _uniform_details(model) -> void:
	for z in [-0.03, 0.03]:
		for y in [0.292, 0.264, 0.236]:
			var button: Array = _torso_point(y, z, 1.0, 0.0012)
			_disc(model, button[0], button[1], Vector3(0.012, 0.003, 0.012), GOLD, 6)
	var buckle: Array = _torso_point(0.2055, 0.0, 1.0, 0.002)
	_ball(model, buckle[0], Vector3(0.01, 0.019, 0.026), GOLD, 6, 2, _facing(buckle[1]))
	for z in [-0.064, 0.064]:
		_ball(model, Vector3(-0.004, 0.3335, z), Vector3(0.05, 0.01, 0.028), _accent, 6, 2, Basis.from_euler(Vector3(signf(z) * 0.55, 0.0, 0.0)))


## The catalogue's hairline; style 0 is the current C fringe, the others change the
## silhouette (parting, tufts, long hair, pigtails, bun, a balding crown) rather than the
## skull.
func _hairline_look(a: float, segment: int) -> float:
	var style: int = _profile.hair
	if style == 0 or style == 6: return _hairline(a, segment)
	var angle := absf(wrapf(a, -PI, PI))
	var end := _curve([[0.0, 0.98], [30.0, 1.08], [60.0, 1.45], [90.0, 1.62], [120.0, 1.95], [150.0, 2.15], [180.0, 2.2]], rad_to_deg(angle))
	var front := smoothstep(0.3, 1.0, cos(a))
	match style:
		1:
			# A side parting: one fringe sweeps low, the other stays short.
			end += 0.22 * front * smoothstep(-0.2, 0.7, sin(a))
			if sin(a) < -0.35: end -= 0.12 * front
		2:
			# Slightly messy: jagged tufts along the fringe.
			end += (0.2 if segment % 2 == 0 else 0.1) * front
		3:
			# Longer hair over the nape and the sides; the shoulder-length fall is a separate part.
			end += 0.35 * smoothstep(-0.4, 1.0, cos(a)) + 0.18 * smoothstep(0.0, 0.8, absf(sin(a)))
		4:
			end += 0.18 * front + 0.1 * smoothstep(0.0, 0.7, absf(sin(a)))
		5:
			end += 0.06 * front
	return end


## Two-tone paint of the catalogue hair: darker roots, a lighter crown, a painted sheen. The
## balding style paints the crown as shiny skin and keeps grey hair around the sides.
func _two_tone_look(v: float, a: float) -> Color:
	var dark := _hair.darkened(0.24)
	if v > 1.0: return dark.darkened(0.1)
	if _profile.hair == 6:
		var bald := lerpf(1.15, 0.72, 0.5 - 0.5 * cos(a)) / _hairline(a, 1)
		if v < bald - 0.12: return _skin.lightened(0.07)
		if v < bald + 0.05: return _skin.lerp(_hair, 0.35)
	var colour := _hair.lightened(0.16).lerp(dark, smoothstep(0.3, 1.0, v))
	var sheen := smoothstep(0.12, 0.3, v) * (1.0 - smoothstep(0.36, 0.52, v)) * smoothstep(-0.1, 0.7, cos(a))
	var shine := _hair.lightened(0.42).lerp(Color("d9b07a"), 0.2)
	return colour.lerp(shine, sheen * 0.8)


## Hair parts beyond the shell: tufts, shoulder-length hair, pigtails and a bun. They stay
## clear of the Christmas cap's band, so the cap fits every hairstyle; the bun moves to the
## nape under the cap.
func _hair_extras(model, near: bool) -> void:
	var style: int = _profile.hair
	var christmas := _christmas_on() or _knit_on()
	var covered := christmas or Looks.has(_look, "cap") or Looks.has(_look, "hat") or Looks.has(_look, "railway_cap")
	var hair_paint := func(p: Vector3, base: Color) -> Color:
		return _shade(base, lerpf(0.86, 1.08, clampf((p.y - 0.34) / 0.2, 0.0, 1.0)))
	match style:
		0:
			if not covered:
				var tuft := [[0.0, 0.022, 0.018], [0.024, 0.014, 0.012], [0.046, 0.0, 0.0]]
				_lathe(model, _plain(tuft, _hair.lightened(0.1)), 6 if near else 4, Transform3D(Basis.from_euler(Vector3(0.25, 0.0, 0.95)), Vector3(-0.03, HEAD.y + 0.1, 0.012)), hair_paint)
				if near: _lathe(model, _plain(tuft, _hair), 6, Transform3D(Basis.from_euler(Vector3(-0.35, 0.0, 1.15)).scaled_local(Vector3.ONE * 0.8), Vector3(-0.05, HEAD.y + 0.095, -0.018)), hair_paint)
		1:
			if not covered:
				var lock := [[0.0, 0.012, 0.01], [0.025, 0.009, 0.008], [0.052, 0.0, 0.0]]
				_lathe(model, _plain(lock, _hair.lightened(0.08)), 5 if near else 3, Transform3D(Basis.from_euler(Vector3(0.2, 0.0, 1.1)), Vector3(0.045, HEAD.y + 0.075, -0.055)), hair_paint)
		2:
			if not covered:
				for z in [-0.035, 0.045]:
					var tuft := [[0.0, 0.018, 0.015], [0.022, 0.012, 0.01], [0.04, 0.0, 0.0]]
					_lathe(model, _plain(tuft, _hair.lightened(0.1 if z < 0.0 else 0.02)), 6 if near else 4, Transform3D(Basis.from_euler(Vector3(-0.3 * signf(z), 0.0, 0.8 + z)), Vector3(-0.02, HEAD.y + 0.088, z)), hair_paint)
		3:
			# Hair falls straight from the widest part of the head onto the shoulders: beside
			# the neck from the front, over the upper back from behind.
			var fall := [[0.302, 0.0, 0.0, true], [0.305, 0.042, 0.072], [0.33, 0.058, 0.106], [0.362, 0.065, 0.123, true], [0.41, 0.074, 0.127], [0.452, 0.077, 0.121, true], [0.492, 0.062, 0.094], [0.522, 0.0, 0.0, true]]
			# Painted like the lower shell, so the two parts meet without a colour step.
			var fall_paint := func(p: Vector3, base: Color) -> Color: return _shade(base, lerpf(0.84, 1.0, clampf((p.y - 0.32) / 0.13, 0.0, 1.0)))
			_lathe(model, _plain(_coarse(fall), _two_tone_look(0.72, PI)), 12 if near else 6, _at(Vector3(-0.046, 0.0, 0.0)), fall_paint)
		4:
			# Pigtails tied above the ears with an accent band, springing out and down.
			for z in [-1.0, 1.0]:
				var root := Vector3(-0.03, HEAD.y + 0.026, z * 0.108)
				var basis := _axis_basis(Vector3(0.0, -0.74, z * 0.67))
				var tail := [[0.0, 0.0, 0.0], [0.008, 0.019, 0.017], [0.036, 0.031, 0.027], [0.072, 0.029, 0.025], [0.1, 0.017, 0.015], [0.118, 0.0, 0.0]] if near else [[0.0, 0.0, 0.0], [0.05, 0.031, 0.027], [0.118, 0.0, 0.0]]
				_lathe(model, _plain(tail, _hair.darkened(0.04)), 8 if near else 5, Transform3D(basis, root + basis.y * 0.006), hair_paint)
				if near: _lathe(model, _plain([[0.0, 0.017, 0.016], [0.006, 0.021, 0.019], [0.014, 0.017, 0.016]], _accent), 6, Transform3D(basis, root))
		5:
			# A round bun on the back of the head with a hair tie; under the Christmas cap it
			# sits lower on the nape and peeks out below the brim.
			var axis := Vector3(-0.9, 0.44, 0.0).normalized() if not christmas else Vector3(-1.0, -0.05, 0.0).normalized()
			var base := HEAD + Vector3(-0.096, 0.051, 0.0) if not christmas else HEAD + Vector3(-0.112, 0.0, 0.0)
			var bun := [[-0.012, 0.03, 0.03], [0.0, 0.036, 0.036], [0.012, 0.046, 0.044], [0.032, 0.049, 0.047], [0.05, 0.038, 0.036], [0.062, 0.0, 0.0]] if near else [[-0.012, 0.03, 0.03], [0.008, 0.044, 0.042], [0.036, 0.046, 0.044], [0.062, 0.0, 0.0]]
			_lathe(model, _banded(bun, [[-1.0, _accent], [0.004, _hair.darkened(0.04)]] if near else [[-1.0, _hair.darkened(0.04)]]), 10 if near else 5, Transform3D(_axis_basis(axis), base), hair_paint)


## Friendly variations of the face: raised brows, a moustache or a short beard, always with
## the C expression. The mouth deepens on darker skin so the smile keeps its contrast. LOD 1
## keeps only the eyes, as the production model does.
func _face_look(model) -> void:
	var near := _lod == 0
	var cheek_colour := CHEEK.lerp(_skin, 0.25 * clampi(_profile.skin - 1, 0, 2))
	for z in [-0.04, 0.04]:
		var eye: Array = _surface(HEAD, HEAD_RADIUS, HEAD.y + EYE_Y, z, 0.0)
		if not near:
			_ball(model, eye[0], Vector3(0.012, 0.026, 0.02), EYE, 4, 2)
			continue
		_disc(model, eye[0] + eye[1] * 0.0022, eye[1], Vector3(0.036, 0.004, 0.026), EYE, 12)
		_disc(model, eye[0] + eye[1] * 0.0042 + Vector3(0.0, 0.008, 0.005), eye[1], Vector3(0.011, 0.003, 0.011), Color.WHITE, 8)
		var cheek: Array = _surface(HEAD, HEAD_RADIUS, HEAD.y + CHEEK_Y, signf(z) * 0.066, 0.0)
		_disc(model, cheek[0] + cheek[1] * 0.0012, cheek[1], Vector3(0.036, 0.003, 0.046), cheek_colour, 10,
			func(p: Vector3, _base: Color) -> Color: return cheek_colour.lerp(_skin, smoothstep(0.08, 0.5, Vector2(p.x, p.z).length())))
		var brow: Array = []
		var lift := 0.005 if _profile.face == 0 or (_profile.face == 1 and z > 0.0) else 0.009
		for t in [0.0, 0.5, 1.0]:
			var bz: float = signf(z) * lerpf(0.024, 0.056, t)
			brow.append(_surface(HEAD, HEAD_RADIUS, HEAD.y + BROW_Y + lift * sin(PI * t) - 0.003 * t, bz, 0.0025)[0])
		_tube(model, brow, 0.0036 if _profile.hair_color == 4 else 0.0032, 4, _hair.darkened(0.2))
	if not near: return
	var nose: Array = _surface(HEAD, HEAD_RADIUS, HEAD.y + NOSE_Y, 0.0, -0.006)
	var nose_paint := func(p: Vector3, base: Color) -> Color: return base.lerp(cheek_colour, 0.35 * smoothstep(0.1, 0.5, p.x))
	_ball(model, nose[0], Vector3.ONE * 0.026, _skin_shade, 8, 4, Basis.IDENTITY, nose_paint)
	var rise := 0.016 if _profile.face == 1 else 0.014
	_smile(model, HEAD, HEAD_RADIUS, HEAD.y + SMILE_Y, 0.031 + (0.003 if _profile.face == 1 else 0.0), rise, 0.0044, MOUTHS[clampi(_profile.skin, 0, MOUTHS.size() - 1)])
	if _profile.face == 2 or _profile.face == 3:
		# A full moustache curling up at the ends, in the hair colour.
		var tint := _hair.darkened(0.08) if _profile.hair_color == 4 else _hair.darkened(0.16)
		for z in [-1.0, 1.0]:
			var points: Array = []
			for t in [0.0, 0.35, 0.7, 1.0]:
				var mz: float = z * lerpf(0.004, 0.04, t)
				points.append(_surface(HEAD, HEAD_RADIUS, HEAD.y - 0.03 - 0.004 * sin(PI * t) + 0.006 * t * t, mz, 0.004)[0])
			_tube(model, points, 0.0058, 4, tint)
	if _profile.face == 3:
		# A short rounded beard on the chin and the jaw, below the smile.
		var chin: Array = _surface(HEAD, HEAD_RADIUS, HEAD.y - 0.078, 0.0, -0.012)
		var beard_paint := func(p: Vector3, base: Color) -> Color: return _shade(base, lerpf(0.9, 1.08, clampf(p.y + 0.5, 0.0, 1.0)))
		_ball(model, chin[0], Vector3(0.062, 0.062, 0.15), _hair.lightened(0.08), 10, 4, Basis.from_euler(Vector3(0.0, 0.0, -0.55)), beard_paint)


## Crown headwear from the look's accent. The Christmas cap is built separately and
## replaces it, so no cap, hat or railway cap is ever stacked under the red cap.
func _headwear_look(model, near: bool) -> void:
	var cap: bool = Looks.has(_look, "cap")
	var hat: bool = Looks.has(_look, "hat")
	var railway: bool = Looks.has(_look, "railway_cap")
	var segments: int = 10 if near else 6
	if cap:
		var crown := [[HEAD.y + 0.085, 0.098, 0.104], [HEAD.y + 0.098, 0.095, 0.101], [HEAD.y + 0.112, 0.074, 0.079], [HEAD.y + 0.12, 0.0, 0.0]]
		_lathe(model, _plain(crown, _accent), segments)
		var brim := Transform3D(Basis.from_scale(Vector3(0.095, 0.008, 0.11)), Vector3(0.094, HEAD.y + 0.081, 0.0))
		_lathe(model, _plain(_ellipsoid(2, 0.0, 0.5, 0.5, 0.5), _accent.darkened(0.22)), 8 if near else 5, brim)
	elif railway:
		# A conductor's cap: a dark band, a flat top wider than the band, a black visor and a
		# golden badge. The top stays at 0.578 m, under the car roof.
		var crown := [[HEAD.y + 0.072, 0.101, 0.107], [HEAD.y + 0.093, 0.103, 0.109], [HEAD.y + 0.113, 0.113, 0.119], [HEAD.y + 0.121, 0.11, 0.116], [HEAD.y + 0.124, 0.0, 0.0]]
		if near:
			_lathe(model, _banded(crown, [[-1.0, _accent.darkened(0.45)], [HEAD.y + 0.093, _accent]]), segments)
			_lathe(model, _plain([[HEAD.y + 0.091, 0.1036, 0.1096], [HEAD.y + 0.0955, 0.1038, 0.1098]], GOLD), segments)
		else:
			_lathe(model, _banded([crown[0], crown[2], crown[4]], [[-1.0, _accent.darkened(0.45)], [HEAD.y + 0.093, _accent]]), segments)
		var visor := Transform3D(Basis.from_euler(Vector3(0.0, 0.0, -0.22)) * Basis.from_scale(Vector3(0.1, 0.009, 0.15)), Vector3(0.086, HEAD.y + 0.071, 0.0))
		_lathe(model, _plain(_ellipsoid(2, 0.0, 0.5, 0.5, 0.5), Color("2a2624")), 8 if near else 5, visor)
		if near:
			var badge: Array = _surface(Vector3(0.0, HEAD.y + 0.104, 0.0), Vector3(0.108, 0.04, 0.114), HEAD.y + 0.104, 0.0, 0.001)
			_disc(model, badge[0], badge[1], Vector3(0.016, 0.004, 0.02), GOLD, 6)
	elif hat:
		# The brim sits at the hairline and the crown covers the top of the hair, so the hat
		# reads as a hat from below instead of a floating ring; the top stays under 0.585 m.
		_ball(model, Vector3(0.0, HEAD.y + 0.079, 0.0), Vector3(0.284, 0.008, 0.304), _accent.darkened(0.1), 8 if near else 5, 2)
		var crown := [[HEAD.y + 0.078, 0.096, 0.102], [HEAD.y + 0.092, 0.094, 0.1], [HEAD.y + 0.112, 0.075, 0.08], [HEAD.y + 0.122, 0.0, 0.0]] if near else [[HEAD.y + 0.078, 0.096, 0.102], [HEAD.y + 0.112, 0.075, 0.08], [HEAD.y + 0.122, 0.0, 0.0]]
		_lathe(model, _banded(crown, [[-1.0, _accent.darkened(0.4)], [HEAD.y + 0.09, _accent]]) if near else _plain(crown, _accent), segments)


## Glasses, a scarf and a backpack. Glasses and the backpack's straps stay near-only;
## the backpack keeps its shape at every LOD.
func _dressed_accessories(model, near: bool, christmas: bool) -> void:
	if near and _scarf_on():
		# The seasonal scarf replaces the look's own scarf accessory.
		_seasonal_scarf(model)
	if near and Looks.has(_look, "scarf") and not _scarf_on():
		# The scarf is a small accessory: LOD 1 and 2 may drop it, like glasses and stripes.
		_lathe(model, _plain([[0.335, 0.065, 0.073], [0.338, 0.077, 0.085], [0.355, 0.077, 0.085], [0.358, 0.065, 0.073]], _accent), 10)
		_ball(model, Vector3(0.055, 0.29, 0.055), Vector3(0.022, 0.085, 0.04), _accent, 6, 3)
	if Looks.has(_look, "backpack"):
		_ball(model, Vector3(-0.125, 0.265, 0.0), Vector3(0.075, 0.14, 0.12), _accent.darkened(0.12), 8 if near else 5, 3 if near else 2)
		if near:
			for side in [-1.0, 1.0]:
				var path: Array = [_torso_point(0.215, side * 0.062, 1.0, 0.004), _torso_point(0.27, side * 0.058, 1.0, 0.004), _torso_point(0.318, side * 0.055, 1.0, 0.004)]
				path.append([Vector3(0.0, 0.338, side * 0.055), Vector3(0.0, 1.0, side * 0.4)])
				path.append(_torso_point(0.318, side * 0.055, -1.0, 0.004))
				_ribbon(model, path, 0.008, _accent.darkened(0.3))
	if not near: return
	if Looks.has(_look, "glasses"):
		var rim := Color("3b322c")
		for z in [-0.041, 0.041]:
			var eye: Array = _surface(HEAD, HEAD_RADIUS, HEAD.y + EYE_Y, z, 0.0)
			var axis := (eye[1] as Vector3).normalized()
			var basis := _axis_basis(axis)
			_lathe(model, _plain([[0.0, 0.0235, 0.0235], [0.0055, 0.0235, 0.0235]], rim), 10, Transform3D(basis, eye[0] + axis * 0.004))
		_lathe(model, _plain([[-0.016, 0.0035, 0.0035], [0.016, 0.0035, 0.0035]], rim), 4, Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0)), Vector3(0.108, HEAD.y + EYE_Y + 0.002, 0.0)))


## LOD 2 dressing of a body ring list: tall boots and a jacket/sweater trim band
## repaint existing rings; the scarf is one inserted ring band below the neck
## (twelve triangles at six segments), skipped where the outfit says so.
func _season_far_body(body: Array, color, top: float) -> Array:
	if _outfit.is_empty():
		return body
	if String(_outfit.get("boots", "low")) == "tall":
		body[0][3] = BOOT
		if _layer() != "coat":
			body[1][3] = BOOT
	if bool(_outfit.get("trim", false)) and (_layer() == "jacket" or _layer() == "sweater"):
		# The waist colour ring is marked structurally: it is the second ring of
		# the duplicated waist pair. Comparing colours instead breaks for black
		# clothes (darkened black still equals black, in one build flavour only).
		for i in range(1, body.size()):
			if is_equal_approx(float(body[i][0]), 0.205) and is_equal_approx(float(body[i - 1][0]), 0.205):
				body[i][3] = TRIM
	if _scarf_on() and bool(_outfit.get("lod2_scarf", true)):
		var scarf_colour: Color = _outfit.get("scarf_color", _accent)
		var radii: Array = [body[body.size() - 2][1], body[body.size() - 2][2]]
		body[body.size() - 2][3] = scarf_colour
		body[body.size() - 1][3] = scarf_colour
		body.insert(body.size() - 2, [top - 0.045, radii[0], radii[1], color])
	return body


## LOD 2: one cheap body, a round head with the hair colour and only the strongest
## silhouette marks of the look (flared skirt, bib, pigtails, bun, long hair, headwear).
func _far_look(model, color, dress: int) -> void:
	var clothes: int = _profile.clothes
	var trousers = color.darkened(0.34)
	_box(model, Vector3(0.14, 0.08, 0.2), Vector3(0.02, 0.04, 0.0), BOOT)
	var top := HEAD.y - HEAD_RADIUS.y * 0.55
	var waist := 0.205
	var body: Array
	if _layer() == "coat":
		var leg = _outfit.get("tights", _skin) if clothes == 3 else trousers
		if clothes == 3:
			# The dress body has no duplicated waist ring; the coat keeps that
			# count so LOD 2 stays inside its budget with the scarf band.
			body = [[0.07, 0.0, 0.0, leg], [0.11, 0.102, 0.13, color], [waist, 0.1, 0.135, color], [top, 0.085, 0.135, color], [top + 0.03, 0.0, 0.0, color]]
		else:
			body = [[0.07, 0.0, 0.0, leg], [0.11, 0.102, 0.13, color], [waist, 0.1, 0.135, color], [waist, 0.1, 0.135, color], [top, 0.085, 0.135, color], [top + 0.03, 0.0, 0.0, color]]
	else:
		match clothes:
			2:
				var overall = color.darkened(0.12)
				body = [[0.07, 0.0, 0.0, overall], [0.11, 0.092, 0.118, overall], [waist, 0.1, 0.135, overall], [waist, 0.1, 0.135, TRIM], [top, 0.085, 0.135, TRIM], [top + 0.03, 0.0, 0.0, TRIM]]
			3:
				body = [[0.07, 0.0, 0.0, _skin], [0.112, 0.128, 0.143, color], [waist, 0.084, 0.097, color], [top, 0.085, 0.13, color], [top + 0.03, 0.0, 0.0, color]]
			_:
				body = [[0.07, 0.0, 0.0, trousers], [0.11, 0.092, 0.118, trousers], [waist, 0.1, 0.135, trousers], [waist, 0.1, 0.135, color], [top, 0.085, 0.135, color], [top + 0.03, 0.0, 0.0, color]]
	body = _season_far_body(body, color, top)
	if trousers is Paint: trousers.role = "trousers"
	var paint := func(p: Vector3, base):
		if base is Paint: return _shade(base, 0.88) if base.role == "trousers" and p.y < 0.15 else base
		return _shade(base, 0.88) if not (trousers is Paint) and base == trousers and p.y < 0.15 else base
	_lathe(model, body, 6, Transform3D.IDENTITY, paint)
	if clothes == 2:
		_lathe(model, [[waist, 0.102, 0.137, color], [top - 0.01, 0.087, 0.137, color]], 2, Transform3D.IDENTITY, Callable(), -0.45, 0.9)
	var rx := HEAD_RADIUS.x
	var rz := HEAD_RADIUS.z
	var ry := HEAD_RADIUS.y
	var knit_colour: Color = _outfit.get("knit_color", _accent)
	var hair_top = knit_colour if _knit_on() else _hair
	var crown = hair_top if _knit_on() else (_skin.lightened(0.07) if _profile.hair == 6 else _hair)
	_lathe(model, [[HEAD.y - ry * 0.92, 0.0, 0.0, _skin], [HEAD.y - ry * 0.4, rx * 0.95, rz * 0.95, _skin], [HEAD.y + ry * 0.38, rx * 0.97, rz * 0.97, _skin],
		[HEAD.y + ry * 0.38, rx * 0.97, rz * 0.97, hair_top], [HEAD.y + ry * 1.0, 0.0, 0.0, crown]], 6)
	match _profile.hair:
		3:
			_ball(model, Vector3(-0.07, 0.41, 0.0), Vector3(0.12, 0.16, 0.25), _hair.darkened(0.1), 4, 2)
		4:
			for z in [-1.0, 1.0]:
				var basis := _axis_basis(Vector3(0.0, -0.74, z * 0.67))
				_ball(model, Vector3(-0.03, HEAD.y + 0.026, z * 0.108) + basis.y * 0.065, Vector3(0.05, 0.12, 0.05), _hair.darkened(0.04), 3, 2, basis)
		5:
			# Seasonal Christmas at LOD 2 drops the bun ball: the scarf band takes
			# its triangle budget (the nape bun of the legacy path stays there).
			if not (_christmas_on() and _dress >= 2):
				var at := HEAD + (Vector3(-0.124, 0.064, 0.0) if not (_christmas_on() or _knit_on()) else Vector3(-0.142, 0.0, 0.0))
				_ball(model, at, Vector3(0.094, 0.09, 0.09), _hair.darkened(0.04), 4, 2)
	if _christmas_on():
		var band := HEAD + Vector3(-0.004, ry * 0.5, 0.0)
		var r: float = maxf(rx, rz) * 1.02
		var cap := Transform3D(Basis.from_euler(Vector3(0.0, 0.0, 0.45)), band)
		_lathe(model, [[0.0, r, r, Color.WHITE], [0.03, r, r, Color.WHITE], [0.03, r, r, CAP_RED], [0.18, 0.0, 0.0, CAP_RED]], 5, cap)
		# A catalogue look drops the pom-pom at LOD 2, keeping the red cap and its white band.
	elif _knit_on():
		pass  # The knitted cap is the recoloured hair top above; no geometry.
	elif Looks.has(_look, "hat"):
		_ball(model, Vector3(0.0, HEAD.y + 0.079, 0.0), Vector3(0.28, 0.008, 0.3), _accent.darkened(0.1), 4, 2)
		_lathe(model, _plain([[HEAD.y + 0.078, 0.096, 0.102], [HEAD.y + 0.112, 0.075, 0.08], [HEAD.y + 0.122, 0.0, 0.0]], _accent), 4)
	elif Looks.has(_look, "railway_cap"):
		_lathe(model, _plain([[HEAD.y + 0.072, 0.101, 0.107], [HEAD.y + 0.113, 0.113, 0.119], [HEAD.y + 0.124, 0.0, 0.0]], _accent), 4)
		# With a seasonal scarf band at LOD 2 the visor ball gives way (budget).
		if not (_dress >= 2 and _scarf_on()):
			_ball(model, Vector3(0.086, HEAD.y + 0.071, 0.0), Vector3(0.1, 0.009, 0.15), Color("2a2624"), 4, 2)
	elif Looks.has(_look, "cap"):
		_lathe(model, _plain([[HEAD.y + 0.085, 0.1, 0.106], [HEAD.y + 0.115, 0.074, 0.079], [HEAD.y + 0.121, 0.0, 0.0]], _accent), 4)
		# With a seasonal scarf band at LOD 2 the cap brim gives way (budget).
		if not (_dress >= 2 and _scarf_on()):
			_lathe(model, _plain([[HEAD.y + 0.081, 0.125, 0.135], [HEAD.y + 0.086, 0.125, 0.135]], _accent.darkened(0.22)), 4)


## A point on the catalogue torso (the C tunic) at height `y` and side `z`, on the front
## (`side` 1) or the back (-1), lifted along its normal; returns [point, normal].
func _torso_point(y: float, z: float, side: float, lift: float) -> Array:
	var rx := _torso_radius(y, 1)
	var rz := _torso_radius(y, 2)
	var u := clampf(z / rz, -1.0, 1.0)
	var x := side * rx * sqrt(maxf(0.0, 1.0 - u * u))
	var h := 0.002
	var drx := (_torso_radius(y + h, 1) - _torso_radius(y - h, 1)) / (2.0 * h)
	var drz := (_torso_radius(y + h, 2) - _torso_radius(y - h, 2)) / (2.0 * h)
	var normal := Vector3(x / (rx * rx), -(x * x * drx) / (rx * rx * rx) - (z * z * drz) / (rz * rz * rz), z / (rz * rz)).normalized()
	return [Vector3(x, y, z) + normal * lift, normal]


func _torso_radius(y: float, axis: int) -> float:
	var table: Array = []
	for ring in TUNIC:
		if ring[0] >= 0.15: table.append([ring[0], ring[axis]])
	return maxf(0.001, _curve(table, y))


## A flat strip lying on a surface (straps, ties, pocket welts): `path` lists [point,
## normal] pairs; the strip is `half_width` to either side and faces along the normals.
func _ribbon(parent, path: Array, half_width: float, colour) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := []
	var indices := PackedInt32Array()
	var count := path.size()
	for i in count:
		var point: Vector3 = path[i][0]
		var normal: Vector3 = (path[i][1] as Vector3).normalized()
		var tangent: Vector3 = (path[mini(i + 1, count - 1)][0] - path[maxi(i - 1, 0)][0]).normalized()
		var side := normal.cross(tangent).normalized() * half_width
		for offset in [-side, side]:
			vertices.append(point + offset)
			normals.append(normal)
			colors.append(colour)
	for i in count - 1:
		var a := i * 2
		_triangle(indices, vertices, normals, a, a + 1, a + 3)
		_triangle(indices, vertices, normals, a, a + 3, a + 2)
	_commit(parent, vertices, normals, colors, indices, Transform3D.IDENTITY)


## A small flat patch from [point, normal] pairs and index triples (the waistcoat V-neck).
func _patch(parent, points: Array, triangles: Array, colour) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := []
	var indices := PackedInt32Array()
	for row in points:
		vertices.append(row[0])
		normals.append((row[1] as Vector3).normalized())
		colors.append(colour)
	for t in triangles: _triangle(indices, vertices, normals, t[0], t[1], t[2])
	_commit(parent, vertices, normals, colors, indices, Transform3D.IDENTITY)


## A basis whose local Y follows `normal` (used for the round glasses rims).
func _axis_basis(normal: Vector3) -> Basis:
	var y := normal.normalized()
	var x := Vector3.UP.cross(y)
	if x.length_squared() < 0.000001: x = Vector3.RIGHT
	x = x.normalized()
	return Basis(x, y, x.cross(y))


## The fringe sweeps down towards one side with a few longer locks; the hair covers the
## crown, the temples above the ears and the nape.
func _hairline(a: float, segment: int) -> float:
	var end := _curve([[0.0, 0.98], [30.0, 1.06], [60.0, 1.32], [90.0, 1.4], [120.0, 1.72], [150.0, 1.98], [180.0, 2.06]], rad_to_deg(absf(wrapf(a, -PI, PI))))
	var front := smoothstep(0.3, 1.0, cos(a))
	end += 0.22 * front * smoothstep(-0.2, 0.7, sin(a))
	if segment % 3 == 0: end += 0.05 * front
	return end


## Darker roots and lower hair, a lighter crown and a painted sheen across the front.
func _two_tone_hair(v: float, a: float) -> Color:
	var dark := HAIR.darkened(0.24)
	if v > 1.0: return dark.darkened(0.1)
	var colour := HAIR.lightened(0.16).lerp(dark, smoothstep(0.3, 1.0, v))
	var sheen := smoothstep(0.12, 0.3, v) * (1.0 - smoothstep(0.36, 0.52, v)) * smoothstep(-0.1, 0.7, cos(a))
	return colour.lerp(Color("c99a62"), sheen * 0.85)


## Flat oval painted eyes with a light highlight, pink cheeks, brows, a round nose and a thin
## smile. LOD 1 keeps only small eyes.
func _face(model) -> void:
	var near := _lod == 0
	for z in [-0.04, 0.04]:
		var eye: Array = _surface(HEAD, HEAD_RADIUS, HEAD.y + EYE_Y, z, 0.0)
		if not near:
			_ball(model, eye[0], Vector3(0.012, 0.026, 0.02), EYE, 4, 2)
			continue
		_disc(model, eye[0] + eye[1] * 0.0022, eye[1], Vector3(0.036, 0.004, 0.026), EYE, 12)
		_disc(model, eye[0] + eye[1] * 0.0042 + Vector3(0.0, 0.008, 0.005), eye[1], Vector3(0.011, 0.003, 0.011), Color.WHITE, 8)
		var cheek: Array = _surface(HEAD, HEAD_RADIUS, HEAD.y + CHEEK_Y, signf(z) * 0.066, 0.0)
		_disc(model, cheek[0] + cheek[1] * 0.0012, cheek[1], Vector3(0.036, 0.003, 0.046), CHEEK, 12,
			func(p: Vector3, _base: Color) -> Color: return CHEEK.lerp(SKIN, smoothstep(0.08, 0.5, Vector2(p.x, p.z).length())))
		var brow: Array = []
		for t in [0.0, 0.5, 1.0]:
			var bz: float = signf(z) * lerpf(0.024, 0.056, t)
			brow.append(_surface(HEAD, HEAD_RADIUS, HEAD.y + BROW_Y + 0.005 * sin(PI * t) - 0.003 * t, bz, 0.0025)[0])
		_tube(model, brow, 0.0032, 4, HAIR.darkened(0.2))
	if not near: return
	var nose: Array = _surface(HEAD, HEAD_RADIUS, HEAD.y + NOSE_Y, 0.0, -0.006)
	var nose_paint := func(p: Vector3, base: Color) -> Color: return base.lerp(CHEEK, 0.35 * smoothstep(0.1, 0.5, p.x))
	_ball(model, nose[0], Vector3.ONE * 0.026, SKIN_SHADE, 8, 4, Basis.IDENTITY, nose_paint)
	_smile(model, HEAD, HEAD_RADIUS, HEAD.y + SMILE_Y, 0.03, 0.013, 0.0038, MOUTH)


## LOD 0 clothes details: rounded cream collar points, a soft chest pocket, a cream placket,
## golden painted buttons and a golden belt buckle.
func _clothes(model, color) -> void:
	var front := Vector3(0.0, 0.25, 0.0)
	var torso := Vector3(0.087, 0.12, 0.1)
	for z in [-0.026, 0.026]:
		var petal: Array = _surface(Vector3(0.0, 0.26, 0.0), Vector3(0.079, 0.075, 0.092), 0.313, z, 0.004)
		_ball(model, petal[0], Vector3(0.008, 0.036, 0.042), TRIM, 8, 4, _facing(petal[1] + Vector3(0.0, 0.5, 0.0), signf(z) * 0.35))
	# The pocket is only a shade darker than the clothes with a soft lighter rim and flap, so
	# it never reads as a dark blot from afar, on light and dark clothes alike.
	var pocket: Array = _surface(front, torso, 0.257, -0.046, 0.002)
	var rim = color.lightened(0.3)
	_ball(model, pocket[0], Vector3(0.006, 0.038, 0.034), _shade(color, 0.94), 8, 4, _facing(pocket[1]),
		func(p: Vector3, base):
			if base is Paint:
				return base.blended(rim, 0.6 if p.y > 0.3 else 0.45 * smoothstep(0.3, 0.5, Vector2(p.y, p.z).length()))
			if p.y > 0.3: return base.lerp(rim, 0.6)
			return base.lerp(rim, 0.45 * smoothstep(0.3, 0.5, Vector2(p.y, p.z).length())))
	var buckle: Array = _surface(Vector3(0.0, 0.205, 0.0), Vector3(0.094, 0.2, 0.108), 0.205, 0.0, 0.001)
	_ball(model, buckle[0], Vector3(0.01, 0.019, 0.026), GOLD, 6, 3, _facing(buckle[1]))
	var strip := [[0.168, 0.099, 0.113], [0.2, 0.094, 0.108], [0.24, 0.087, 0.1], [0.275, 0.079, 0.092], [0.3, 0.071, 0.084], [0.318, 0.062, 0.074]]
	var lifted: Array = []
	for ring in strip: lifted.append([ring[0], ring[1] + 0.0018, ring[2] + 0.0018])
	_lathe(model, _plain(lifted, TRIM), 2, Transform3D.IDENTITY, Callable(), -0.13, 0.26)
	for y in [0.292, 0.268, 0.244]:
		var button: Array = _surface(front, Vector3(_tunic_rx(y), 0.2, 0.1), y, 0.0, 0.0)
		_disc(model, button[0] + button[1] * 0.003, button[1], Vector3(0.014, 0.003, 0.014), GOLD, 8)


## The tunic's front radius at a height (for buttons and the placket).
func _tunic_rx(y: float) -> float:
	return _curve([[0.168, 0.099], [0.2, 0.094], [0.24, 0.087], [0.275, 0.079], [0.3, 0.071], [0.32, 0.061]], y) + 0.001


## Darker at the waist and under the arms, lighter over the shoulders; a clean patch of the
## exact clothes colour stays on the chest.
func _tunic_paint(color) -> Callable:
	return func(p: Vector3, base):
		var exact := false
		if base is Paint:
			exact = base.role == "main"
		elif color is Color:
			exact = base == color
		if exact and p.x > 0.0 and absf(p.z) < 0.03 and p.y > 0.23 and p.y < 0.29: return base
		var factor := lerpf(0.86, 1.07, clampf((p.y - 0.15) / 0.19, 0.0, 1.0))
		var side := absf(p.z) / maxf(0.0001, Vector2(p.x, p.z).length())
		factor -= 0.09 * smoothstep(0.6, 0.95, side) * smoothstep(0.17, 0.22, p.y) * (1.0 - smoothstep(0.26, 0.31, p.y))
		if not (base is Paint) and (base == TRIM or base == BELT): factor = lerpf(1.0, factor, 0.5)
		return _shade(base, factor)


## Sleeves lighter at the shoulder and darker towards the cuff; warm hands.
func _arm_paint(color) -> Callable:
	return func(p: Vector3, base):
		var main := false
		if base is Paint:
			main = base.role == "main"
		elif color is Color:
			main = base == color
		if main: return _shade(base, lerpf(0.86, 1.06, clampf((p.y + 0.1) / 0.13, 0.0, 1.0)))
		if not (base is Paint) and base == SKIN: return _shade(base, lerpf(0.95, 1.0, clampf((p.y + 0.16) / 0.05, 0.0, 1.0)))
		return base


## The shared Christmas cap (`character_models.gd`), fitted to the head. Look 0 keeps the
## exact C cap with six segments at LOD 1.
func _christmas_cap(model, band: Vector3, radius: Vector2) -> void:
	var segments: int = _owner._segments
	# Catalogue looks use four segments at LOD 1, so the cap still fits a bun or pigtails
	# inside the 500-triangle budget.
	if _lod == 1: _owner._segments = 6 if _look == 0 else 4
	_owner._cap(model, band, radius, 6 if _lod == 0 else 4, 3 if _lod == 0 else 2)
	_owner._segments = segments


## LOD 2, the cheapest level: a shoe block, a body of revolution (trousers and shirt) and a
## round head with hair, at the same height and about the same width as LOD 0, so the
## silhouette does not jump. Christmas adds a small leaning cap with a pom-pom.
func _far(model, color, dress: int) -> void:
	var trousers = color.darkened(0.34)
	_box(model, Vector3(0.14, 0.08, 0.2), Vector3(0.02, 0.04, 0.0), BOOT)
	var top := HEAD.y - HEAD_RADIUS.y * 0.55
	var waist := 0.205
	if trousers is Paint: trousers.role = "trousers"
	var paint := func(p: Vector3, base):
		if base is Paint: return _shade(base, 0.88) if base.role == "trousers" and p.y < 0.15 else base
		return _shade(base, 0.88) if not (trousers is Paint) and base == trousers and p.y < 0.15 else base
	var body := [[0.07, 0.0, 0.0, trousers], [0.11, 0.092, 0.118, trousers], [waist, 0.1, 0.135, trousers], [waist, 0.1, 0.135, color], [top, 0.085, 0.135, color], [top + 0.03, 0.0, 0.0, color]]
	if _layer() == "coat":
		body = [[0.07, 0.0, 0.0, trousers], [0.11, 0.102, 0.13, color], [waist, 0.1, 0.135, color], [waist, 0.1, 0.135, color], [top, 0.085, 0.135, color], [top + 0.03, 0.0, 0.0, color]]
	_lathe(model, _season_far_body(body, color, top), 6, Transform3D.IDENTITY, paint)
	# Flattened poles keep the low head round instead of a pointed hexagonal cone.
	var rx := HEAD_RADIUS.x
	var rz := HEAD_RADIUS.z
	var ry := HEAD_RADIUS.y
	var hair_top = _outfit.get("knit_color", HAIR) if _knit_on() else HAIR
	_lathe(model, [[HEAD.y - ry * 0.92, 0.0, 0.0, SKIN], [HEAD.y - ry * 0.4, rx * 0.95, rz * 0.95, SKIN], [HEAD.y + ry * 0.38, rx * 0.97, rz * 0.97, SKIN],
		[HEAD.y + ry * 0.38, rx * 0.97, rz * 0.97, hair_top], [HEAD.y + ry * 1.0, 0.0, 0.0, hair_top]], 6)
	if _christmas_on():
		var band := HEAD + Vector3(-0.004, ry * 0.5, 0.0)
		var r: float = maxf(rx, rz) * 1.02
		var cap := Transform3D(Basis.from_euler(Vector3(0.0, 0.0, 0.45)), band)
		_lathe(model, [[0.0, r, r, Color.WHITE], [0.03, r, r, Color.WHITE], [0.03, r, r, CAP_RED], [0.18, 0.0, 0.0, CAP_RED]], 5, cap)
		# The seasonal Christmas dress drops the pom-pom at LOD 2 for the scarf band.
		if _dress < 2:
			_lathe(model, _plain(_ellipsoid(2, 0.0, 0.5, 0.5, 0.5), Color.WHITE), 4, _scaled(cap * Vector3(0.0, 0.18, 0.0), Vector3.ONE * 0.08))


# --- Shared builders --------------------------------------------------------------------

## A surface of revolution about the local Y axis. `rings` lists [y, rx, rz, colour] from the
## bottom up; a ring with rx = rz = 0 is a pole. Two equal neighbouring rings add no triangles
## but split the colours with a crisp edge. `paint(point, colour) -> Color` repaints every
## vertex (the paint). `arc` < TAU builds an open strip from `start` (the painted placket).
func _lathe(parent, rings: Array, segments: int, xform := Transform3D.IDENTITY, paint := Callable(), start := 0.0, arc := TAU) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := []
	var indices := PackedInt32Array()
	var closed := arc >= TAU - 0.0001
	var columns := segments if closed else segments + 1
	var count := rings.size()
	var first: Array = []
	for i in count:
		var ring: Array = rings[i]
		var below := i - 1
		while below >= 0 and _same(rings[below], ring): below -= 1
		var above := i + 1
		while above < count and _same(rings[above], ring): above += 1
		var lower: Array = rings[below] if below >= 0 else ring
		var upper: Array = rings[above] if above < count else ring
		var dy: float = upper[0] - lower[0]
		var drx: float = upper[1] - lower[1]
		var drz: float = upper[2] - lower[2]
		first.append(vertices.size())
		var pole: bool = ring[1] <= 0.0 and ring[2] <= 0.0
		for s in (1 if pole else columns):
			var a := start + arc * s / segments
			var point := Vector3(ring[1] * cos(a), ring[0], ring[2] * sin(a))
			var normal: Vector3
			if pole:
				normal = Vector3.DOWN if below < 0 else Vector3.UP
			else:
				normal = Vector3(drx * cos(a), dy, drz * sin(a)).cross(Vector3(-ring[1] * sin(a), 0.0, ring[2] * cos(a)))
				normal = normal.normalized() if normal.length_squared() > 1e-14 else Vector3(cos(a), 0.0, sin(a))
			vertices.append(point)
			normals.append(normal)
			colors.append(paint.call(point, ring[3]) if paint.is_valid() else ring[3])
	for i in count - 1:
		if _same(rings[i], rings[i + 1]): continue
		var lower_pole: bool = rings[i][1] <= 0.0 and rings[i][2] <= 0.0
		var upper_pole: bool = rings[i + 1][1] <= 0.0 and rings[i + 1][2] <= 0.0
		if lower_pole and upper_pole: continue
		for s in segments:
			var t := (s + 1) % columns
			var l0: int = first[i] + (0 if lower_pole else s)
			var l1: int = first[i] + (0 if lower_pole else t)
			var u0: int = first[i + 1] + (0 if upper_pole else s)
			var u1: int = first[i + 1] + (0 if upper_pole else t)
			_triangle(indices, vertices, normals, l0, l1, u1)
			_triangle(indices, vertices, normals, l0, u1, u0)
	_commit(parent, vertices, normals, colors, indices, xform)


## A hair shell over the skull. `hairline(angle, segment)` gives the angle from the crown where
## the hair ends; the crown is fuller and a last row tucks the edge onto the scalp, so the
## hair has a soft visible thickness. `colour(v, angle)` paints it (v = 0 crown, 1 hairline,
## above 1 the tucked edge).
func _hair_shell(parent, center: Vector3, radius: Vector3, segments: int, rows: int, hairline: Callable, colour: Callable) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := []
	var indices := PackedInt32Array()
	for s in segments:
		var a := TAU * s / segments
		var end: float = hairline.call(a, s)
		for k in rows + 2:
			var theta := end * k / rows if k <= rows else end + 0.03
			var lift := lerpf(1.075, 1.035, float(k) / rows) if k <= rows else 0.99
			var direction := Vector3(sin(theta) * cos(a), cos(theta), sin(theta) * sin(a))
			vertices.append(center + direction * radius * lift)
			normals.append((direction / radius).normalized())
			colors.append(colour.call(float(k) / rows if k <= rows else 1.5, a))
	var stride := rows + 2
	for s in segments:
		var t := (s + 1) % segments
		for k in rows + 1:
			_triangle(indices, vertices, normals, s * stride + k, t * stride + k, t * stride + k + 1)
			_triangle(indices, vertices, normals, s * stride + k, t * stride + k + 1, s * stride + k + 1)
	_commit(parent, vertices, normals, colors, indices, Transform3D.IDENTITY)


## A thin rounded stroke along `points` (brows), closed by a pole at each end.
func _tube(parent, points: Array, radius: float, sides: int, color) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := []
	var indices := PackedInt32Array()
	var count := points.size()
	var start_tangent: Vector3 = (points[1] - points[0]).normalized()
	var end_tangent: Vector3 = (points[count - 1] - points[count - 2]).normalized()
	vertices.append(points[0] - start_tangent * radius * 0.8)
	normals.append(-start_tangent)
	for i in count:
		var tangent: Vector3 = (points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := tangent.cross(Vector3.RIGHT).normalized()
		var up := side.cross(tangent).normalized()
		for s in sides:
			var a := TAU * s / sides
			var normal := side * cos(a) + up * sin(a)
			vertices.append(points[i] + normal * radius)
			normals.append(normal)
	vertices.append(points[count - 1] + end_tangent * radius * 0.8)
	normals.append(end_tangent)
	for i in vertices.size(): colors.append(color)
	var last := vertices.size() - 1
	for s in sides:
		var t := (s + 1) % sides
		_triangle(indices, vertices, normals, 0, 1 + t, 1 + s)
		for i in count - 1:
			_triangle(indices, vertices, normals, 1 + i * sides + s, 1 + i * sides + t, 1 + (i + 1) * sides + t)
			_triangle(indices, vertices, normals, 1 + i * sides + s, 1 + (i + 1) * sides + t, 1 + (i + 1) * sides + s)
		_triangle(indices, vertices, normals, last, 1 + (count - 1) * sides + s, 1 + (count - 1) * sides + t)
	_commit(parent, vertices, normals, colors, indices, Transform3D.IDENTITY)


## A small smile curving up at the corners, lying on the head surface.
func _smile(parent, head: Vector3, radius: Vector3, y: float, half_width: float, rise: float, thickness: float, color) -> void:
	var points: Array = []
	for i in 6:
		var t := lerpf(-1.0, 1.0, i / 5.0)
		points.append(_surface(head, radius, y + rise * t * t, half_width * t, thickness * 0.4)[0])
	_tube(parent, points, thickness, 4, color)


## A small ellipsoid of `size` (full extents along the basis axes), from `_lathe`.
func _ball(parent, at: Vector3, size: Vector3, color, segments: int, rings: int, basis := Basis.IDENTITY, paint := Callable()) -> void:
	_lathe(parent, _plain(_ellipsoid(rings, 0.0, 0.5, 0.5, 0.5), color), segments, Transform3D(Basis(basis.x * size.x, basis.y * size.y, basis.z * size.z), at), paint)


## A flat painted dot lying on a surface: a lens whose axis follows `normal`, so its outline
## is a smooth polygon of `segments`. `size` is (height, thickness, width).
func _disc(parent, at: Vector3, normal: Vector3, size: Vector3, color, segments: int, paint := Callable()) -> void:
	var y := normal.normalized()
	var x := Vector3.UP - y * Vector3.UP.dot(y)
	x = x.normalized() if x.length_squared() > 0.000001 else Vector3.RIGHT
	var z := x.cross(y)
	_lathe(parent, _plain(_ellipsoid(2, 0.0, 0.5, 0.5, 0.5), color), segments, Transform3D(Basis(x * size.x, y * size.y, z * size.z), at), paint)


## A fixed-colour box: a MeshInstance in the concrete model, a recipe part in a shape.
func _box(parent, size: Vector3, at: Vector3, color: Color) -> void:
	if parent is ShapeSink:
		var mesh := BoxMesh.new()
		mesh.size = size
		parent.append_mesh(mesh, color, Transform3D(Basis.IDENTITY, at))
	else:
		view.box(parent, size, at, color)


func _commit(parent, vertices: PackedVector3Array, normals: PackedVector3Array, colors: Array, indices: PackedInt32Array, xform: Transform3D) -> void:
	if indices.is_empty(): return
	if parent is ShapeSink:
		parent.append(vertices, normals, colors, indices, xform, _walk_part)
		return
	var packed := PackedColorArray()
	packed.resize(colors.size())
	for i in colors.size(): packed[i] = colors[i]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = packed
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.transform = xform
	part.material_override = view.vertex_material()
	parent.add_child(part)


## Appends one triangle wound clockwise as seen from outside (Godot's front face), so the
## given outward normals light it; degenerate triangles at the poles are skipped.
func _triangle(indices: PackedInt32Array, vertices: PackedVector3Array, normals: PackedVector3Array, a: int, b: int, c: int) -> void:
	var cross := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
	if cross.length_squared() < 1e-18: return
	if cross.dot(normals[a] + normals[b] + normals[c]) > 0.0:
		var swap := b
		b = c
		c = swap
	indices.append(a)
	indices.append(b)
	indices.append(c)


# --- Profiles ---------------------------------------------------------------------------

## Rings [y, rx, rz] of an ellipsoid with `divisions` latitude bands, poles included.
func _ellipsoid(divisions: int, cy: float, ry: float, rx: float, rz: float) -> Array:
	var rings: Array = []
	for k in divisions + 1:
		var theta := PI * k / divisions
		var s := 0.0 if k == 0 or k == divisions else sin(theta)
		rings.append([cy - ry * cos(theta), rx * s, rz * s])
	return rings


## LOD 1 keeps the first and last ring and the rings marked `true` of a profile.
func _coarse(profile: Array) -> Array:
	if _lod == 0: return profile
	var kept: Array = []
	for i in profile.size():
		var ring: Array = profile[i]
		if i == 0 or i == profile.size() - 1 or (ring.size() > 3 and ring[3] == true): kept.append(ring)
	return kept


func _plain(profile: Array, color) -> Array:
	return _banded(profile, [[-1.0, color]])


## Colours a profile by height: `bands` lists [from_y, colour] upwards. Each band edge gets a
## doubled ring at the interpolated radius, so the surface keeps its shape and the colours
## meet in a crisp line.
func _banded(profile: Array, bands: Array) -> Array:
	var out: Array = []
	for i in profile.size():
		var ring: Array = profile[i]
		if i > 0:
			var previous: Array = profile[i - 1]
			for b in range(1, bands.size()):
				var edge: float = bands[b][0]
				if edge > previous[0] + 0.00001 and edge < ring[0] - 0.00001:
					var t: float = (edge - previous[0]) / (ring[0] - previous[0])
					var rx := lerpf(previous[1], ring[1], t)
					var rz := lerpf(previous[2], ring[2], t)
					out.append([edge, rx, rz, bands[b - 1][1]])
					out.append([edge, rx, rz, bands[b][1]])
		var split := false
		for b in range(1, bands.size()):
			if absf(ring[0] - bands[b][0]) <= 0.00001:
				out.append([ring[0], ring[1], ring[2], bands[b - 1][1]])
				out.append([ring[0], ring[1], ring[2], bands[b][1]])
				split = true
		if not split:
			var colour = bands[0][1]
			for band in bands:
				if ring[0] >= band[0]: colour = band[1]
			out.append([ring[0], ring[1], ring[2], colour])
	return out


func _same(a: Array, b: Array) -> bool:
	return absf(a[0] - b[0]) < 0.000001 and absf(a[1] - b[1]) < 0.000001 and absf(a[2] - b[2]) < 0.000001


## Piecewise linear lookup in [[x, y], ...] sorted by x.
func _curve(table: Array, x: float) -> float:
	if x <= table[0][0]: return table[0][1]
	for i in range(1, table.size()):
		if x <= table[i][0]:
			return lerpf(table[i - 1][1], table[i][1], (x - table[i - 1][0]) / (table[i][0] - table[i - 1][0]))
	return table[table.size() - 1][1]


## The point at height `y` and side `z` on the front of an ellipsoid, and its normal.
func _surface(center: Vector3, radius: Vector3, y: float, z: float, lift: float) -> Array:
	var dy := (y - center.y) / radius.y
	var dz := z / radius.z
	var nx := sqrt(maxf(0.0, 1.0 - dy * dy - dz * dz))
	var normal := Vector3(nx / radius.x, dy / radius.y, dz / radius.z).normalized()
	return [center + Vector3(nx * radius.x, y - center.y, z) + normal * lift, normal]


## A basis whose X axis follows `normal` (a flat detail lies on the surface), optionally
## rolled about that normal.
func _facing(normal: Vector3, roll := 0.0) -> Basis:
	var x := normal.normalized()
	var z := x.cross(Vector3.UP)
	z = z.normalized() if z.length_squared() > 0.000001 else Vector3.BACK
	var y := z.cross(x)
	var basis := Basis(x, y, z)
	return basis.rotated(x, roll) if roll != 0.0 else basis


func _at(position: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, position)


func _scaled(xform, size: Vector3) -> Transform3D:
	if xform is Vector3: return Transform3D(Basis.from_scale(size), xform)
	return Transform3D((xform as Transform3D).basis * Basis.from_scale(size), (xform as Transform3D).origin)


func _shade(color, factor: float):
	if is_equal_approx(factor, 1.0): return color
	return color.lightened(factor - 1.0) if factor > 1.0 else color.darkened(1.0 - factor)
