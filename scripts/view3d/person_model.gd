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

const Looks := preload("res://scripts/view3d/person_looks.gd")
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
var _profile: Dictionary = {}
var _skin := SKIN
var _skin_shade := SKIN_SHADE
var _hair := HAIR
var _accent := Color.WHITE


func build(owner, model: Node3D, color: Color, lod: int, christmas: bool, look := 0) -> void:
	_owner = owner
	view = owner.view
	_lod = lod
	_look = look
	# Look 0 is the approved C model: keep its original code path so every vertex stays
	# exactly where the golden test measured it.
	if look == 0:
		if lod == 2: _far(model, color, christmas)
		else: _near(model, color, christmas)
		return
	_profile = Looks.look(look)
	_skin = Looks.skin(_profile.skin)
	_skin_shade = _skin.darkened(0.07)
	_hair = Looks.hair(_profile.hair_color)
	_accent = Looks.accent(_profile.accent)
	if lod == 2: _far_look(model, color, christmas)
	else: _near_look(model, color, christmas)


## LOD 0 and 1. Painted shading: darker feet, waist and underarms, lighter shoulders; a
## clean patch of the exact clothes colour stays on the chest.
func _near(model: Node3D, color: Color, christmas: bool) -> void:
	var near := _lod == 0
	var trousers := color.darkened(0.34)
	var big: int = 16 if near else 8
	var limb: int = 10 if near else 5
	var small: int = 6 if near else 4
	var by_height := func(low: float, high: float, dark: float, bright: float) -> Callable:
		return func(p: Vector3, base: Color) -> Color: return _shade(base, lerpf(dark, bright, clampf((p.y - low) / (high - low), 0.0, 1.0)))
	for z in [-0.054, 0.054]:
		var shoe := [[0.0, 0.0, 0.0, true], [0.0, 0.047, 0.029, true], [0.011, 0.06, 0.037], [0.03, 0.064, 0.04, true], [0.05, 0.055, 0.035], [0.064, 0.034, 0.024], [0.07, 0.0, 0.0, true]]
		_lathe(model, _banded(_coarse(shoe), [[-1.0, BOOT.darkened(0.38)], [0.011, BOOT]] if near else [[-1.0, BOOT]]), 8 if near else 5, _at(Vector3(0.02, 0.0, z)),
			by_height.call(0.0, 0.07, 0.9, 1.14))
		_lathe(model, _plain([[0.05, 0.034, 0.034], [0.1, 0.036, 0.036], [0.14, 0.04, 0.04]], trousers), limb, _at(Vector3(0.0, 0.0, z)),
			by_height.call(0.05, 0.14, 0.84, 1.0))
	# The tunic narrows to the shoulders; band edges sit on rings, so the colours cost no
	# extra triangles.
	var tunic := [[0.122, 0.0, 0.0, true], [0.126, 0.05, 0.058], [0.138, 0.078, 0.09], [0.15, 0.088, 0.101, true], [0.153, 0.098, 0.112, true], [0.165, 0.099, 0.113],
		[0.199, 0.094, 0.108, true], [0.212, 0.092, 0.106, true], [0.24, 0.087, 0.1], [0.275, 0.079, 0.092, true], [0.3, 0.071, 0.084], [0.32, 0.061, 0.073, true],
		[0.335, 0.046, 0.056], [0.345, 0.0, 0.0, true]]
	var bands := [[-1.0, trousers], [0.15, TRIM], [0.165, color], [0.199, BELT], [0.212, color]] if near else [[-1.0, trousers], [0.15, color], [0.199, BELT], [0.212, color]]
	_lathe(model, _banded(_coarse(tunic), bands), big, Transform3D.IDENTITY, _tunic_paint(color))
	_lathe(model, _plain(_coarse([[0.316, 0.058, 0.07], [0.323, 0.068, 0.08], [0.333, 0.065, 0.077], [0.341, 0.05, 0.06]]), TRIM), big)
	# A short neck in the chin's shadow between the collar and the head.
	_lathe(model, _plain([[0.334, 0.036, 0.039], [HEAD.y - HEAD_RADIUS.y + 0.012, 0.036, 0.039]], _shade(SKIN, 0.9)), limb)
	# One arm a little further forward, so the figure does not look stiff.
	for z in [-0.085, 0.085]:
		var swing := 0.2 if z > 0.0 else 0.06
		var arm := Transform3D(Basis.from_euler(Vector3(-signf(z) * 0.42, 0.0, swing)), Vector3(0.0, 0.3, z))
		var sleeve := [[-0.16, 0.0, 0.0, true], [-0.152, 0.02, 0.02], [-0.138, 0.03, 0.03, true], [-0.122, 0.026, 0.026], [-0.11, 0.032, 0.033, true],
			[-0.097, 0.033, 0.034], [-0.045, 0.032, 0.033], [-0.005, 0.034, 0.035, true], [0.02, 0.027, 0.028], [0.032, 0.0, 0.0, true]]
		var cuff := [[-1.0, SKIN], [-0.122, TRIM], [-0.097, color]] if near else [[-1.0, SKIN], [-0.11, color]]
		_lathe(model, _banded(_coarse(sleeve), cuff), limb, arm, _arm_paint(color))
	# Head, ears and hair: a lighter crown and a darker chin.
	var head_paint := func(p: Vector3, base: Color) -> Color:
		return _shade(base, 0.965 + 0.06 * (p.y + 0.5) - 0.06 * smoothstep(-0.28, -0.48, p.y))
	_lathe(model, _plain(_ellipsoid(10 if near else 5, 0.0, 0.5, 0.5, 0.5), SKIN), big, _scaled(HEAD, HEAD_RADIUS * 2.0), head_paint)
	for z in [-0.117, 0.117]:
		_ball(model, Vector3(-0.004, HEAD.y - 0.005, z), Vector3(0.032, 0.048, 0.028), SKIN_SHADE, small, 4 if near else 2)
	_hair_shell(model, HEAD + Vector3(-0.002, 0.0, 0.0), HEAD_RADIUS, 20 if near else 8, 6 if near else 2, _hairline, _two_tone_hair)
	if not christmas:
		# A tuft on the crown, leaning back; the Christmas cap would hide it.
		var tuft := [[0.0, 0.022, 0.018], [0.024, 0.014, 0.012], [0.046, 0.0, 0.0]]
		_lathe(model, _plain(tuft, HAIR.lightened(0.1)), 6 if near else 4, Transform3D(Basis.from_euler(Vector3(0.25, 0.0, 0.95)), Vector3(-0.03, HEAD.y + 0.1, 0.012)))
		if near: _lathe(model, _plain(tuft, HAIR), 6, Transform3D(Basis.from_euler(Vector3(-0.35, 0.0, 1.15)).scaled_local(Vector3.ONE * 0.8), Vector3(-0.05, HEAD.y + 0.095, -0.018)))
	_face(model)
	if near: _clothes(model, color)
	if christmas: _christmas_cap(model, Vector3(-0.002, HEAD.y + 0.048, 0.0), Vector2(0.119, 0.127))


# --- Catalogue looks (look > 0) ----------------------------------------------------------

## LOD 0 and 1 of a catalogue look. The body is shared; clothes style, hair, skin and
## accessories come from the look's fixed tuple. The exact clothes colour always keeps a
## clean patch on the chest (a bib for the overalls, the bodice for the dress).
func _near_look(model: Node3D, color: Color, christmas: bool) -> void:
	var near := _lod == 0
	var clothes: int = _profile.clothes
	var dress: bool = clothes == 3
	var trousers := color.darkened(0.34)
	var big: int = 16 if near else 8
	var limb: int = 10 if near else 5
	var small: int = 6 if near else 4
	var leg_colour := _skin if dress else trousers
	var by_height := func(low: float, high: float, dark: float, bright: float) -> Callable:
		return func(p: Vector3, base: Color) -> Color: return _shade(base, lerpf(dark, bright, clampf((p.y - low) / (high - low), 0.0, 1.0)))
	for z in [-0.054, 0.054]:
		var shoe := [[0.0, 0.0, 0.0, true], [0.0, 0.047, 0.029, true], [0.011, 0.06, 0.037], [0.03, 0.064, 0.04, true], [0.05, 0.055, 0.035], [0.064, 0.034, 0.024], [0.07, 0.0, 0.0, true]]
		_lathe(model, _banded(_coarse(shoe), [[-1.0, BOOT.darkened(0.38)], [0.011, BOOT]] if near else [[-1.0, BOOT]]), 8 if near else 5, _at(Vector3(0.02, 0.0, z)),
			by_height.call(0.0, 0.07, 0.9, 1.14))
		_lathe(model, _plain(_coarse([[0.05, 0.034, 0.034], [0.1, 0.036, 0.036], [0.14, 0.04, 0.04]]), leg_colour), limb, _at(Vector3(0.0, 0.0, z)),
			by_height.call(0.05, 0.14, 0.86, 1.0))
	var tunic := [[0.122, 0.0, 0.0, true], [0.126, 0.05, 0.058], [0.138, 0.078, 0.09], [0.15, 0.088, 0.101, true], [0.153, 0.098, 0.112, true], [0.165, 0.099, 0.113],
		[0.199, 0.094, 0.108, true], [0.212, 0.092, 0.106, true], [0.24, 0.087, 0.1], [0.275, 0.079, 0.092, true], [0.3, 0.071, 0.084], [0.32, 0.061, 0.073, true],
		[0.335, 0.046, 0.056], [0.345, 0.0, 0.0, true]]
	var bands: Array
	match clothes:
		1: bands = [[-1.0, trousers], [0.15, color.darkened(0.2)], [0.165, color], [0.174, color.lightened(0.2)], [0.188, color]] if near else [[-1.0, trousers], [0.15, color], [0.165, color]]
		2: bands = [[-1.0, trousers], [0.205, TRIM]]
		3: bands = [[-1.0, color.darkened(0.18)], [0.20, color]]
		4: bands = [[-1.0, trousers], [0.15, color]]
		_: bands = [[-1.0, trousers], [0.15, TRIM], [0.165, color], [0.199, BELT], [0.212, color]] if near else [[-1.0, trousers], [0.15, color], [0.199, BELT], [0.212, color]]
	_lathe(model, _banded(_coarse(tunic), bands), big, Transform3D.IDENTITY, _tunic_paint(color))
	if dress:
		var skirt := [[0.125, 0.108, 0.122, true], [0.145, 0.1, 0.114, true], [0.18, 0.09, 0.103], [0.21, 0.082, 0.094, true]] if near else [[0.125, 0.108, 0.122], [0.21, 0.082, 0.094]]
		var skirt_bands := [[-1.0, color.darkened(0.18)], [0.142, TRIM], [0.147, color.darkened(0.18)]] if near else [[-1.0, color.darkened(0.18)]]
		_lathe(model, _banded(_coarse(skirt), skirt_bands), big if near else 4, Transform3D.IDENTITY, _tunic_paint(color))
	if clothes == 4:
		# A darker waistcoat over the shirt; the open front keeps the exact clothes colour.
		var panel := [[0.165, 0.101, 0.115], [0.20, 0.096, 0.11], [0.24, 0.089, 0.103], [0.275, 0.081, 0.095], [0.30, 0.073, 0.087], [0.318, 0.063, 0.077]]
		var vest := color.darkened(0.3)
		for side in [1.0, -1.0]:
			_lathe(model, _plain(_coarse(panel), vest), 6 if near else 4, Transform3D.IDENTITY, Callable(), side * 0.28 if side > 0.0 else -1.13, 0.85)
	if clothes == 2:
		# Bib and straps: the bib is the exact clothes colour, the shirt underneath is cream.
		var bib := [[0.205, 0.096, 0.11], [0.24, 0.091, 0.105, true], [0.30, 0.081, 0.094]]
		_lathe(model, _plain(_coarse(bib), color), 6 if near else 4, Transform3D.IDENTITY, _tunic_paint(color), -0.48, 0.96)
		for z in [-0.045, 0.045]:
			_ball(model, Vector3(0.047, 0.315, z), Vector3(0.012, 0.075, 0.022), color.darkened(0.18), small, 2 if near else 1)
	if not (clothes == 4):
		_lathe(model, _plain(_coarse([[0.316, 0.058, 0.07], [0.323, 0.068, 0.08], [0.333, 0.065, 0.077], [0.341, 0.05, 0.06]]), TRIM if clothes != 1 else color.darkened(0.2)), big)
	else:
		_lathe(model, _plain(_coarse([[0.323, 0.068, 0.08], [0.333, 0.065, 0.077], [0.341, 0.05, 0.06]]), TRIM), 10 if near else 6)
	_lathe(model, _plain([[0.334, 0.036, 0.039], [HEAD.y - HEAD_RADIUS.y + 0.012, 0.036, 0.039]], _shade(_skin, 0.9)), limb)
	var sleeve_colour := color
	var cuff: Array
	match clothes:
		1: cuff = [[-1.0, _skin], [-0.122, color.darkened(0.2)], [-0.097, color]] if near else [[-1.0, _skin], [-0.11, color]]
		2: cuff = [[-1.0, _skin], [-0.122, color], [-0.097, TRIM]] if near else [[-1.0, _skin], [-0.11, TRIM]]
		3: cuff = [[-1.0, _skin], [-0.08, color]]
		4:
			sleeve_colour = color.lightened(0.35)
			cuff = [[-1.0, _skin], [-0.122, TRIM], [-0.097, sleeve_colour]] if near else [[-1.0, _skin], [-0.11, sleeve_colour]]
		_: cuff = [[-1.0, _skin], [-0.122, TRIM], [-0.097, color]] if near else [[-1.0, _skin], [-0.11, color]]
	for z in [-0.085, 0.085]:
		var swing := 0.2 if z > 0.0 else 0.06
		var arm := Transform3D(Basis.from_euler(Vector3(-signf(z) * 0.42, 0.0, swing)), Vector3(0.0, 0.3, z))
		var sleeve := [[-0.16, 0.0, 0.0, true], [-0.152, 0.02, 0.02], [-0.138, 0.03, 0.03, true], [-0.122, 0.026, 0.026], [-0.11, 0.032, 0.033, true],
			[-0.097, 0.033, 0.034], [-0.045, 0.032, 0.033], [-0.005, 0.034, 0.035, true], [0.02, 0.027, 0.028], [0.032, 0.0, 0.0, true]]
		_lathe(model, _banded(_coarse(sleeve), cuff), limb, arm, _arm_paint(sleeve_colour))
	var head_paint := func(p: Vector3, base: Color) -> Color:
		return _shade(base, 0.965 + 0.06 * (p.y + 0.5) - 0.06 * smoothstep(-0.28, -0.48, p.y))
	_lathe(model, _plain(_ellipsoid(10 if near else 5, 0.0, 0.5, 0.5, 0.5), _skin), big, _scaled(HEAD, HEAD_RADIUS * 2.0), head_paint)
	for z in [-0.117, 0.117]:
		_ball(model, Vector3(-0.004, HEAD.y - 0.005, z), Vector3(0.032, 0.048, 0.028), _skin_shade, small, 4 if near else 2)
	_hair_shell(model, HEAD + Vector3(-0.002, 0.0, 0.0), HEAD_RADIUS, 20 if near else 8, 6 if near else 2, _hairline_look, _two_tone_look)
	_hair_extras(model, near, christmas)
	_face_look(model)
	if near and clothes == 0: _clothes(model, color)
	if near and clothes == 2: _overall_details(model, color)
	if not christmas: _headwear_look(model, near)
	_dressed_accessories(model, near, christmas)
	if christmas: _christmas_cap(model, Vector3(-0.002, HEAD.y + 0.048, 0.0), Vector2(0.119, 0.127))


## The catalogue's hairline; style 0 is the current C fringe, the others change the
## silhouette (parting, tufts, long hair, pigtails, bun) rather than the skull.
func _hairline_look(a: float, segment: int) -> float:
	var style: int = _profile.hair
	if style == 0: return _hairline(a, segment)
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
			# Longer hair over the nape and the sides, still clear of the shoulders.
			end += 0.35 * smoothstep(-0.4, 1.0, cos(a)) + 0.18 * smoothstep(0.0, 0.8, absf(sin(a)))
		4:
			end += 0.18 * front + 0.1 * smoothstep(0.0, 0.7, absf(sin(a)))
		5:
			end += 0.06 * front
	return end


## Two-tone paint of the catalogue hair: darker roots, a lighter crown, a painted sheen.
func _two_tone_look(v: float, a: float) -> Color:
	var dark := _hair.darkened(0.24)
	if v > 1.0: return dark.darkened(0.1)
	var colour := _hair.lightened(0.16).lerp(dark, smoothstep(0.3, 1.0, v))
	var sheen := smoothstep(0.12, 0.3, v) * (1.0 - smoothstep(0.36, 0.52, v)) * smoothstep(-0.1, 0.7, cos(a))
	var shine := _hair.lightened(0.42).lerp(Color("d9b07a"), 0.2)
	return colour.lerp(shine, sheen * 0.8)


## Pigtails, a low bun and long side locks stay below the Christmas cap, so the cap can
## replace only the crown headwear and still fit every hairstyle.
func _hair_extras(model: Node3D, near: bool, christmas: bool) -> void:
	var style: int = _profile.hair
	var hair_paint := func(p: Vector3, base: Color) -> Color:
		return _shade(base, lerpf(0.88, 1.08, clampf((p.y - 0.34) / 0.2, 0.0, 1.0)))
	match style:
		0:
			if not christmas:
				var tuft := [[0.0, 0.022, 0.018], [0.024, 0.014, 0.012], [0.046, 0.0, 0.0]]
				_lathe(model, _plain(tuft, _hair.lightened(0.1)), 6 if near else 4, Transform3D(Basis.from_euler(Vector3(0.25, 0.0, 0.95)), Vector3(-0.03, HEAD.y + 0.1, 0.012)), hair_paint)
				if near: _lathe(model, _plain(tuft, _hair), 6, Transform3D(Basis.from_euler(Vector3(-0.35, 0.0, 1.15)).scaled_local(Vector3.ONE * 0.8), Vector3(-0.05, HEAD.y + 0.095, -0.018)), hair_paint)
		1:
			if not christmas:
				var lock := [[0.0, 0.012, 0.01], [0.025, 0.009, 0.008], [0.052, 0.0, 0.0]]
				_lathe(model, _plain(lock, _hair.lightened(0.08)), 5 if near else 3, Transform3D(Basis.from_euler(Vector3(0.2, 0.0, 1.1)), Vector3(0.045, HEAD.y + 0.075, -0.055)), hair_paint)
		2:
			if not christmas:
				for z in [-0.035, 0.045]:
					var tuft := [[0.0, 0.018, 0.015], [0.022, 0.012, 0.01], [0.04, 0.0, 0.0]]
					_lathe(model, _plain(tuft, _hair.lightened(0.1 if z < 0.0 else 0.02)), 6 if near else 4, Transform3D(Basis.from_euler(Vector3(-0.3 * signf(z), 0.0, 0.8 + z)), Vector3(-0.02, HEAD.y + 0.088, z)), hair_paint)
		3:
			for z in [-1.0, 1.0]:
				var lock := [[0.0, 0.0, 0.0], [0.018, 0.016, 0.013], [0.075, 0.017, 0.014], [0.1, 0.0, 0.0]] if near else [[0.0, 0.0, 0.0], [0.06, 0.018, 0.015], [0.1, 0.0, 0.0]]
				_lathe(model, _plain(lock, _hair.darkened(0.08)), 6 if near else 2, Transform3D(Basis.from_euler(Vector3(-z * 0.22, 0.0, 0.0)), Vector3(-0.004, 0.345, z * 0.112)), hair_paint)
		4:
			for z in [-1.0, 1.0]:
				var tail := [[0.0, 0.0, 0.0], [0.012, 0.013, 0.013], [0.055, 0.025, 0.022], [0.09, 0.02, 0.018], [0.112, 0.0, 0.0]] if near else [[0.0, 0.0, 0.0], [0.055, 0.024, 0.021], [0.112, 0.0, 0.0]]
				_lathe(model, _plain(tail, _hair.darkened(0.05)), 6 if near else 3, Transform3D(Basis.from_euler(Vector3(-z * 0.38, 0.0, 0.0)), Vector3(-0.01, 0.345, z * 0.125)), hair_paint)
		5:
			_ball(model, Vector3(-0.09, HEAD.y + 0.025, 0.0), Vector3(0.075, 0.08, 0.075), _hair.darkened(0.06), 8 if near else 4, 3 if near else 2, Basis.IDENTITY, hair_paint)


## Friendly variations of the face: raised brows, a moustache or a short beard, always with
## the C expression. LOD 1 keeps only the eyes, as the production model does.
func _face_look(model: Node3D) -> void:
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
			func(p: Vector3, _base: Color) -> Color: return CHEEK.lerp(_skin, smoothstep(0.08, 0.5, Vector2(p.x, p.z).length())))
		var brow: Array = []
		var lift := 0.005 if _profile.face == 0 or (_profile.face == 1 and z > 0.0) else 0.009
		for t in [0.0, 0.5, 1.0]:
			var bz: float = signf(z) * lerpf(0.024, 0.056, t)
			brow.append(_surface(HEAD, HEAD_RADIUS, HEAD.y + BROW_Y + lift * sin(PI * t) - 0.003 * t, bz, 0.0025)[0])
		_tube(model, brow, 0.0032, 4, _hair.darkened(0.2))
	if not near: return
	var nose: Array = _surface(HEAD, HEAD_RADIUS, HEAD.y + NOSE_Y, 0.0, -0.006)
	var nose_paint := func(p: Vector3, base: Color) -> Color: return base.lerp(CHEEK, 0.35 * smoothstep(0.1, 0.5, p.x))
	_ball(model, nose[0], Vector3.ONE * 0.026, _skin_shade, 8, 4, Basis.IDENTITY, nose_paint)
	var rise := 0.016 if _profile.face == 1 else 0.013
	_smile(model, HEAD, HEAD_RADIUS, HEAD.y + SMILE_Y, 0.03 + (0.003 if _profile.face == 1 else 0.0), rise, 0.0038, MOUTH)
	if _profile.face == 2 or _profile.face == 3:
		for z in [-1.0, 1.0]:
			var points: Array = []
			for t in [0.0, 0.5, 1.0]:
				var mz: float = z * lerpf(0.006, 0.032, t)
				points.append(_surface(HEAD, HEAD_RADIUS, HEAD.y - 0.029 - 0.002 * t, mz, 0.003)[0])
			_tube(model, points, 0.0035, 4, _hair.darkened(0.16))
	if _profile.face == 3:
		var beard := [[HEAD.y - 0.102, 0.041, 0.044], [HEAD.y - 0.08, 0.075, 0.081], [HEAD.y - 0.05, 0.094, 0.101]]
		_lathe(model, _plain(beard, _hair.darkened(0.12)), 10, Transform3D.IDENTITY, Callable(), -1.0, 2.0)


## Crown headwear from the look's accent. The Christmas cap is built separately and
## replaces it, so no cap, hat or railway cap is ever stacked under the red cap.
func _headwear_look(model: Node3D, near: bool) -> void:
	var cap: bool = Looks.has(_look, "cap")
	var hat: bool = Looks.has(_look, "hat")
	var railway: bool = Looks.has(_look, "railway_cap")
	if not cap and not hat and not railway: return
	var segments: int = 10 if near else 6
	if cap or railway:
		var crown := [[HEAD.y + 0.085, 0.098, 0.104], [HEAD.y + 0.098, 0.095, 0.101], [HEAD.y + 0.112, 0.074, 0.079], [HEAD.y + 0.12, 0.0, 0.0]]
		_lathe(model, _plain(crown, _accent), segments)
		if railway:
			_lathe(model, _plain([[HEAD.y + 0.083, 0.1, 0.106], [HEAD.y + 0.092, 0.1, 0.106]], GOLD), segments)
		var brim := Transform3D(Basis.from_scale(Vector3(0.085, 0.008, 0.11)), Vector3(0.088, HEAD.y + 0.081, 0.0))
		_lathe(model, _plain(_ellipsoid(2, 0.0, 0.5, 0.5, 0.5), _accent.darkened(0.22)), 8 if near else 5, brim)
	else:
		# The brim sits at the hairline and the crown covers the top of the hair, so the hat
		# reads as a hat from below instead of a floating ring; the top stays under 0.585 m.
		_ball(model, Vector3(0.0, HEAD.y + 0.079, 0.0), Vector3(0.284, 0.008, 0.304), _accent.darkened(0.1), 8 if near else 5, 2)
		var crown := [[HEAD.y + 0.078, 0.096, 0.102], [HEAD.y + 0.092, 0.094, 0.1], [HEAD.y + 0.112, 0.075, 0.08], [HEAD.y + 0.122, 0.0, 0.0]] if near else [[HEAD.y + 0.078, 0.096, 0.102], [HEAD.y + 0.112, 0.075, 0.08], [HEAD.y + 0.122, 0.0, 0.0]]
		_lathe(model, _plain(crown, _accent), segments)


## Glasses, a scarf and a backpack. Glasses and the backpack's straps stay near-only;
## the scarf keeps its band at every LOD.
func _dressed_accessories(model: Node3D, near: bool, christmas: bool) -> void:
	if near and Looks.has(_look, "scarf"):
		# The scarf is a small accessory: LOD 1 and 2 may drop it, like glasses and stripes.
		_lathe(model, _plain([[0.335, 0.065, 0.073], [0.338, 0.077, 0.085], [0.355, 0.077, 0.085], [0.358, 0.065, 0.073]], _accent), 10)
		_ball(model, Vector3(0.055, 0.29, 0.055), Vector3(0.022, 0.085, 0.04), _accent, 6, 3)
	if Looks.has(_look, "backpack"):
		_ball(model, Vector3(-0.125, 0.265, 0.0), Vector3(0.075, 0.14, 0.12), _accent.darkened(0.12), 8 if near else 5, 3 if near else 2)
		if near:
			for z in [-0.065, 0.065]:
				_ball(model, Vector3(0.045, 0.3, z), Vector3(0.012, 0.13, 0.018), _accent.darkened(0.3), 5, 2)
	if not near: return
	if Looks.has(_look, "glasses"):
		var rim := Color("4a4038")
		for z in [-0.04, 0.04]:
			var eye: Array = _surface(HEAD, HEAD_RADIUS, HEAD.y + EYE_Y, z, 0.0)
			var axis := (eye[1] as Vector3).normalized()
			var basis := _axis_basis(axis)
			_lathe(model, _plain([[0.0, 0.022, 0.022], [0.004, 0.022, 0.022]], rim), 8, Transform3D(basis, eye[0] + axis * 0.004))
		_lathe(model, _plain([[-0.016, 0.003, 0.003], [0.016, 0.003, 0.003]], rim), 4, Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0)), Vector3(0.107, HEAD.y + EYE_Y, 0.0)))


## A small bib pocket and two golden buttons on the overalls.
func _overall_details(model: Node3D, color: Color) -> void:
	var pocket: Array = _surface(Vector3(0.0, 0.25, 0.0), Vector3(0.086, 0.12, 0.1), 0.262, 0.0, 0.004)
	_ball(model, pocket[0], Vector3(0.006, 0.03, 0.036), color.darkened(0.12), 8, 4, _facing(pocket[1]))
	for z in [-0.04, 0.04]:
		var button: Array = _surface(Vector3(0.0, 0.26, 0.0), Vector3(0.09, 0.13, 0.104), 0.297, z, 0.001)
		_disc(model, button[0] + (button[1] as Vector3) * 0.002, button[1], Vector3(0.012, 0.003, 0.012), GOLD, 6)


## LOD 2: one cheap body, a round head with the hair colour and only the strongest
## silhouette marks of the look (skirt, pigtails, bun, long hair, headwear).
func _far_look(model: Node3D, color: Color, christmas: bool) -> void:
	var clothes: int = _profile.clothes
	var trousers := color.darkened(0.34)
	view.box(model, Vector3(0.14, 0.08, 0.2), Vector3(0.02, 0.04, 0.0), BOOT)
	var top := HEAD.y - HEAD_RADIUS.y * 0.55
	var waist := 0.205
	var lower := color.darkened(0.18) if clothes == 3 else trousers
	var body := [[0.07, 0.0, 0.0, lower], [0.11, 0.092 if clothes != 3 else 0.108, 0.118 if clothes != 3 else 0.122, lower], [waist, 0.1 if clothes != 3 else 0.082, 0.135 if clothes != 3 else 0.094, lower], [waist, 0.1 if clothes != 3 else 0.082, 0.135 if clothes != 3 else 0.094, color], [top, 0.085, 0.135, color], [top + 0.03, 0.0, 0.0, color]]
	if clothes == 2:
		body[0][3] = trousers
		body[1][3] = trousers
		body[2][3] = trousers
		body[3][3] = TRIM
		body[4][3] = TRIM
		body[5][3] = TRIM
	var paint := func(p: Vector3, base: Color) -> Color: return _shade(base, 0.88) if base == trousers and p.y < 0.15 else base
	_lathe(model, body, 6, Transform3D.IDENTITY, paint)
	if clothes == 2:
		_lathe(model, [[waist, 0.102, 0.137, color], [top - 0.01, 0.087, 0.137, color]], 2, Transform3D.IDENTITY, Callable(), -0.45, 0.9)
	if clothes == 4:
		_lathe(model, [[0.17, 0.101, 0.136, color.darkened(0.3)], [0.29, 0.086, 0.136, color.darkened(0.3)]], 4, Transform3D.IDENTITY, Callable(), 1.4, 3.4)
	var rx := HEAD_RADIUS.x
	var rz := HEAD_RADIUS.z
	var ry := HEAD_RADIUS.y
	_lathe(model, [[HEAD.y - ry * 0.92, 0.0, 0.0, _skin], [HEAD.y - ry * 0.4, rx * 0.95, rz * 0.95, _skin], [HEAD.y + ry * 0.38, rx * 0.97, rz * 0.97, _skin],
		[HEAD.y + ry * 0.38, rx * 0.97, rz * 0.97, _hair], [HEAD.y + ry * 1.0, 0.0, 0.0, _hair]], 6)
	match _profile.hair:
		3:
			_ball(model, Vector3(-0.075, HEAD.y + 0.005, 0.0), Vector3(0.08, 0.16, 0.14), _hair.darkened(0.06), 4, 2)
		4:
			for z in [-1.0, 1.0]:
				_ball(model, Vector3(-0.005, 0.405, z * 0.13), Vector3(0.045, 0.1, 0.045), _hair.darkened(0.05), 3, 2)
		5:
			_ball(model, Vector3(-0.09, HEAD.y + 0.02, 0.0), Vector3(0.075, 0.08, 0.075), _hair.darkened(0.06), 4, 2)
	if christmas:
		var band := HEAD + Vector3(-0.004, ry * 0.5, 0.0)
		var r: float = maxf(rx, rz) * 1.02
		var cap := Transform3D(Basis.from_euler(Vector3(0.0, 0.0, 0.45)), band)
		_lathe(model, [[0.0, r, r, Color.WHITE], [0.03, r, r, Color.WHITE], [0.03, r, r, CAP_RED], [0.18, 0.0, 0.0, CAP_RED]], 5, cap)
		# A catalogue look drops the pom-pom at LOD 2, keeping the red cap and its white band.
	elif Looks.has(_look, "cap") or Looks.has(_look, "railway_cap") or Looks.has(_look, "hat"):
		if Looks.has(_look, "hat"):
			_ball(model, Vector3(0.0, HEAD.y + 0.079, 0.0), Vector3(0.28, 0.008, 0.3), _accent.darkened(0.1), 4, 2)
			_lathe(model, _plain([[HEAD.y + 0.078, 0.096, 0.102], [HEAD.y + 0.112, 0.075, 0.08], [HEAD.y + 0.122, 0.0, 0.0]], _accent), 4)
		else:
			_lathe(model, _plain([[HEAD.y + 0.085, 0.1, 0.106], [HEAD.y + 0.115, 0.074, 0.079], [HEAD.y + 0.121, 0.0, 0.0]], _accent), 4)
			_lathe(model, _plain([[HEAD.y + 0.081, 0.125, 0.135], [HEAD.y + 0.086, 0.125, 0.135]], _accent.darkened(0.22)), 4)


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
func _face(model: Node3D) -> void:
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
func _clothes(model: Node3D, color: Color) -> void:
	var front := Vector3(0.0, 0.25, 0.0)
	var torso := Vector3(0.087, 0.12, 0.1)
	for z in [-0.026, 0.026]:
		var petal: Array = _surface(Vector3(0.0, 0.26, 0.0), Vector3(0.079, 0.075, 0.092), 0.313, z, 0.004)
		_ball(model, petal[0], Vector3(0.008, 0.036, 0.042), TRIM, 8, 4, _facing(petal[1] + Vector3(0.0, 0.5, 0.0), signf(z) * 0.35))
	# The pocket is only a shade darker than the clothes with a soft lighter rim and flap, so
	# it never reads as a dark blot from afar, on light and dark clothes alike.
	var pocket: Array = _surface(front, torso, 0.257, -0.046, 0.002)
	var rim := color.lightened(0.3)
	_ball(model, pocket[0], Vector3(0.006, 0.038, 0.034), _shade(color, 0.94), 8, 4, _facing(pocket[1]),
		func(p: Vector3, base: Color) -> Color:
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
func _tunic_paint(color: Color) -> Callable:
	return func(p: Vector3, base: Color) -> Color:
		if base == color and p.x > 0.0 and absf(p.z) < 0.03 and p.y > 0.23 and p.y < 0.29: return base
		var factor := lerpf(0.86, 1.07, clampf((p.y - 0.15) / 0.19, 0.0, 1.0))
		var side := absf(p.z) / maxf(0.0001, Vector2(p.x, p.z).length())
		factor -= 0.09 * smoothstep(0.6, 0.95, side) * smoothstep(0.17, 0.22, p.y) * (1.0 - smoothstep(0.26, 0.31, p.y))
		if base == TRIM or base == BELT: factor = lerpf(1.0, factor, 0.5)
		return _shade(base, factor)


## Sleeves lighter at the shoulder and darker towards the cuff; warm hands.
func _arm_paint(color: Color) -> Callable:
	return func(p: Vector3, base: Color) -> Color:
		if base == color: return _shade(base, lerpf(0.86, 1.06, clampf((p.y + 0.1) / 0.13, 0.0, 1.0)))
		if base == SKIN: return _shade(base, lerpf(0.95, 1.0, clampf((p.y + 0.16) / 0.05, 0.0, 1.0)))
		return base


## The shared Christmas cap (`character_models.gd`), fitted to the head. LOD 1 builds it with
## six segments, so the cap stays inside the LOD 1 budget.
func _christmas_cap(model: Node3D, band: Vector3, radius: Vector2) -> void:
	var segments: int = _owner._segments
	# Look 0 keeps the exact C cap. Catalogue looks use five segments at LOD 1, so the cap
	# still fits a bun or pigtails inside the 500-triangle budget.
	if _lod == 1: _owner._segments = 6 if _look == 0 else 4
	_owner._cap(model, band, radius, 6 if _lod == 0 else 4, 3 if _lod == 0 else 2)
	_owner._segments = segments


## LOD 2, the cheapest level: a shoe block, a body of revolution (trousers and shirt) and a
## round head with hair, at the same height and about the same width as LOD 0, so the
## silhouette does not jump. Christmas adds a small leaning cap with a pom-pom.
func _far(model: Node3D, color: Color, christmas: bool) -> void:
	var trousers := color.darkened(0.34)
	view.box(model, Vector3(0.14, 0.08, 0.2), Vector3(0.02, 0.04, 0.0), BOOT)
	var top := HEAD.y - HEAD_RADIUS.y * 0.55
	var waist := 0.205
	var paint := func(p: Vector3, base: Color) -> Color: return _shade(base, 0.88) if base == trousers and p.y < 0.15 else base
	_lathe(model, [[0.07, 0.0, 0.0, trousers], [0.11, 0.092, 0.118, trousers], [waist, 0.1, 0.135, trousers], [waist, 0.1, 0.135, color], [top, 0.085, 0.135, color], [top + 0.03, 0.0, 0.0, color]],
		6, Transform3D.IDENTITY, paint)
	# Flattened poles keep the low head round instead of a pointed hexagonal cone.
	var rx := HEAD_RADIUS.x
	var rz := HEAD_RADIUS.z
	var ry := HEAD_RADIUS.y
	_lathe(model, [[HEAD.y - ry * 0.92, 0.0, 0.0, SKIN], [HEAD.y - ry * 0.4, rx * 0.95, rz * 0.95, SKIN], [HEAD.y + ry * 0.38, rx * 0.97, rz * 0.97, SKIN],
		[HEAD.y + ry * 0.38, rx * 0.97, rz * 0.97, HAIR], [HEAD.y + ry * 1.0, 0.0, 0.0, HAIR]], 6)
	if christmas:
		var band := HEAD + Vector3(-0.004, ry * 0.5, 0.0)
		var r: float = maxf(rx, rz) * 1.02
		var cap := Transform3D(Basis.from_euler(Vector3(0.0, 0.0, 0.45)), band)
		_lathe(model, [[0.0, r, r, Color.WHITE], [0.03, r, r, Color.WHITE], [0.03, r, r, CAP_RED], [0.18, 0.0, 0.0, CAP_RED]], 5, cap)
		_lathe(model, _plain(_ellipsoid(2, 0.0, 0.5, 0.5, 0.5), Color.WHITE), 4, _scaled(cap * Vector3(0.0, 0.18, 0.0), Vector3.ONE * 0.08))


# --- Shared builders --------------------------------------------------------------------

## A surface of revolution about the local Y axis. `rings` lists [y, rx, rz, colour] from the
## bottom up; a ring with rx = rz = 0 is a pole. Two equal neighbouring rings add no triangles
## but split the colours with a crisp edge. `paint(point, colour) -> Color` repaints every
## vertex (the paint). `arc` < TAU builds an open strip from `start` (the painted placket).
func _lathe(parent: Node3D, rings: Array, segments: int, xform := Transform3D.IDENTITY, paint := Callable(), start := 0.0, arc := TAU) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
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
func _hair_shell(parent: Node3D, center: Vector3, radius: Vector3, segments: int, rows: int, hairline: Callable, colour: Callable) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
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
func _tube(parent: Node3D, points: Array, radius: float, sides: int, color: Color) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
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
func _smile(parent: Node3D, head: Vector3, radius: Vector3, y: float, half_width: float, rise: float, thickness: float, color: Color) -> void:
	var points: Array = []
	for i in 6:
		var t := lerpf(-1.0, 1.0, i / 5.0)
		points.append(_surface(head, radius, y + rise * t * t, half_width * t, thickness * 0.4)[0])
	_tube(parent, points, thickness, 4, color)


## A small ellipsoid of `size` (full extents along the basis axes), from `_lathe`.
func _ball(parent: Node3D, at: Vector3, size: Vector3, color: Color, segments: int, rings: int, basis := Basis.IDENTITY, paint := Callable()) -> void:
	_lathe(parent, _plain(_ellipsoid(rings, 0.0, 0.5, 0.5, 0.5), color), segments, Transform3D(Basis(basis.x * size.x, basis.y * size.y, basis.z * size.z), at), paint)


## A flat painted dot lying on a surface: a lens whose axis follows `normal`, so its outline
## is a smooth polygon of `segments`. `size` is (height, thickness, width).
func _disc(parent: Node3D, at: Vector3, normal: Vector3, size: Vector3, color: Color, segments: int, paint := Callable()) -> void:
	var y := normal.normalized()
	var x := Vector3.UP - y * Vector3.UP.dot(y)
	x = x.normalized() if x.length_squared() > 0.000001 else Vector3.RIGHT
	var z := x.cross(y)
	_lathe(parent, _plain(_ellipsoid(2, 0.0, 0.5, 0.5, 0.5), color), segments, Transform3D(Basis(x * size.x, y * size.y, z * size.z), at), paint)


func _commit(parent: Node3D, vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array, xform: Transform3D) -> void:
	if indices.is_empty(): return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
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


func _plain(profile: Array, color: Color) -> Array:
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
			var colour: Color = bands[0][1]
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


func _shade(color: Color, factor: float) -> Color:
	if is_equal_approx(factor, 1.0): return color
	return color.lightened(factor - 1.0) if factor > 1.0 else color.darkened(1.0 - factor)
