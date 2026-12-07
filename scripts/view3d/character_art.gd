extends RefCounted
## Person model variants A (gentle evolution of O), B (playful fairy-tale figure) and C
## (B as a hand-painted wooden toy). Style O stays in `character_models.gd`.
##
## Every part is a small procedural mesh with its own vertex colours and the shared
## `view.vertex_material()`, so `pack_meshes` keeps the colours and the person stays one
## mesh, one material and one draw call. Most parts are surfaces of revolution (`_lathe`):
## two equal neighbouring rings give a crisp colour edge (belt, hem, cuffs) for free.
## Style C repaints the same geometry: soft local shading, colour transitions, cheeks,
## flat painted eyes with a highlight, two-tone hair, trims and painted buttons.
##
## Contract shared with O: feet on y = 0, facing +X, about the same height and width,
## anchors unchanged. Merged-mesh triangle budget, Christmas cap included:
## LOD 0 <= 2500, LOD 1 <= 500, LOD 2 <= 100. LOD 1 keeps the same rounded shapes with
## fewer segments; LOD 2 keeps shoes, body and a round head with hair, like O's LOD 2.

const SKIN := Color("efc695")
const SKIN_SHADE := Color("e4b583")
const HAIR := Color("715443")
const HAIR_WARM := Color("7a4f33")
const EYE := Color("39494d")
const EYE_PAINT := Color("3a2c27")
const MOUTH := Color("a9524a")
const CHEEK := Color("ef9488")
const SHOE := Color("626d70")
const BOOT := Color("6b4a33")
const BELT := Color("5b3f2c")
const BUTTON := Color("4b3c33")
const BUCKLE := Color("c9a24a")
const TRIM := Color("f4e8cc")
const GOLD := Color("dcae45")
const CAP_RED := Color("c8322b")

## Style A keeps O's head; B and C have a slightly larger head on a smaller body.
const HEAD_A := Vector3(0.0, 0.43, 0.0)
const HEAD_A_RADIUS := Vector3(0.1175, 0.12, 0.1125)
const HEAD_B := Vector3(0.0, 0.44, 0.0)
const HEAD_B_RADIUS := Vector3(0.11, 0.11, 0.118)
## C lifts the same head a little on a short neck, so a passenger's eyes clear a wagon side
## about as far as O's (eyes at 0.451 m instead of B's 0.437 m; O has 0.455 m).
const HEAD_C := Vector3(0.0, 0.454, 0.0)

var view
var _owner
var _lod := 0


func build(owner, model: Node3D, style: int, color: Color, lod: int, christmas: bool) -> void:
	_owner = owner
	view = owner.view
	_lod = lod
	if style == 1:
		if lod == 2: _person_low(model, color, color.darkened(0.32), SHOE, HAIR, HEAD_A, HEAD_A_RADIUS, false, christmas)
		else: _person_a(model, color, christmas)
	else:
		var painted := style == 3
		if lod == 2: _person_low(model, color, color.darkened(0.34), BOOT, HAIR_WARM, HEAD_C if painted else HEAD_B, HEAD_B_RADIUS, painted, christmas)
		else: _person_b(model, color, christmas, painted)


# --- Style A -------------------------------------------------------------------------

## O's rounded toy, a little friendlier: the same egg body, round shoes, short round arms and
## head, plus ears, a fringe that covers the crown and the nape, a smile, a collar, a belt and
## darker trousers with short legs.
func _person_a(model: Node3D, color: Color, christmas: bool) -> void:
	var near := _lod == 0
	var trousers := color.darkened(0.32)
	var light := color.lightened(0.32)
	var big: int = 16 if near else 8
	var limb: int = 10 if near else 5
	var small: int = 8 if near else 4
	for z in [-0.065, 0.065]:
		var shoe := [[0.0, 0.0, 0.0, true], [0.0, 0.054, 0.031, true], [0.012, 0.064, 0.037], [0.038, 0.07, 0.04, true], [0.064, 0.061, 0.036], [0.085, 0.042, 0.026], [0.1, 0.0, 0.0, true]]
		_lathe(model, _banded(_coarse(shoe), [[-1.0, SHOE.darkened(0.22)], [0.012, SHOE]] if near else [[-1.0, SHOE]]), 8 if near else 5, _at(Vector3(0.02, 0.0, z)))
		_lathe(model, _plain([[0.07, 0.035, 0.035], [0.15, 0.04, 0.04]], trousers), limb, _at(Vector3(0.0, 0.0, z)))
	# The egg body of O with trousers, a belt and the shirt above it.
	_lathe(model, _banded(_ellipsoid(10 if near else 4, 0.25, 0.14, 0.1075, 0.12), [[-1.0, trousers], [0.203, BELT], [0.221, color]]), big)
	_lathe(model, _plain(_coarse([[0.33, 0.086, 0.097], [0.336, 0.092, 0.103], [0.346, 0.089, 0.1], [0.356, 0.078, 0.088]]), light), big)
	for z in [-0.128, 0.128]:
		var arm := Transform3D(Basis.from_euler(Vector3(-signf(z) * 0.09, 0.0, 0.04)), Vector3(0.0, 0.335, z))
		var sleeve := [[-0.205, 0.0, 0.0, true], [-0.196, 0.02, 0.02], [-0.18, 0.029, 0.029, true], [-0.165, 0.03, 0.03], [-0.155, 0.026, 0.026],
			[-0.15, 0.034, 0.036, true], [-0.136, 0.035, 0.037], [-0.07, 0.036, 0.038], [-0.02, 0.034, 0.036, true], [0.01, 0.026, 0.028], [0.025, 0.0, 0.0, true]]
		_lathe(model, _banded(_coarse(sleeve), [[-1.0, SKIN], [-0.155, light], [-0.136, color]] if near else [[-1.0, SKIN], [-0.15, color]]), limb, arm)
	_lathe(model, _plain(_ellipsoid(10 if near else 5, HEAD_A.y, HEAD_A_RADIUS.y, HEAD_A_RADIUS.x, HEAD_A_RADIUS.z), SKIN), big)
	for z in [-0.11, 0.11]:
		_ball(model, Vector3(-0.004, 0.425, z), Vector3(0.036, 0.05, 0.03), SKIN_SHADE, small, 4 if near else 2)
	_hair_shell(model, HEAD_A + Vector3(-0.002, 0.0, 0.0), HEAD_A_RADIUS, 20 if near else 8, 6 if near else 2, _hairline_a,
		func(v: float, _a: float) -> Color: return HAIR.darkened(0.14) if v > 1.0 else HAIR)
	# Face: round eyes with a highlight, O's nose and a small smile.
	for z in [-0.042, 0.042]:
		var eye: Array = _surface(HEAD_A, HEAD_A_RADIUS, 0.455, z, -0.004)
		_ball(model, eye[0], Vector3.ONE * 0.021, EYE, small, 4 if near else 2)
		if near: _ball(model, eye[0] + Vector3(0.0085, 0.005, 0.004), Vector3.ONE * 0.007, Color.WHITE, 4, 2)
	if near:
		_ball(model, _surface(HEAD_A, HEAD_A_RADIUS, 0.427, 0.0, -0.007)[0], Vector3(0.03, 0.034, 0.032), SKIN_SHADE, small, 4)
		_smile(model, HEAD_A, HEAD_A_RADIUS, 0.401, 0.026, 0.011, 0.0042, MOUTH)
		# Collar points under the chin and two shirt buttons.
		for z in [-0.022, 0.022]:
			var tip: Array = _surface(Vector3(0.0, 0.25, 0.0), Vector3(0.1075, 0.14, 0.12), 0.326, z, 0.001)
			_ball(model, tip[0], Vector3(0.008, 0.03, 0.034), light, 6, 3, _facing(tip[1], signf(z) * 0.5))
		for y in [0.29, 0.258]:
			var button: Array = _surface(Vector3(0.0, 0.25, 0.0), Vector3(0.1075, 0.14, 0.12), y, 0.0, 0.0)
			_ball(model, button[0], Vector3(0.008, 0.016, 0.016), BUTTON, 6, 3, _facing(button[1]))
	if christmas: _christmas_cap(model, Vector3(-0.002, 0.49, 0.0), Vector2(0.127, 0.123))


## A: a fringe of short locks that falls a little more to one side (the parting), the hair
## covering the crown, the temples above the ears and the nape.
func _hairline_a(a: float, segment: int) -> float:
	var end := _curve([[0.0, 0.92], [30.0, 1.0], [60.0, 1.3], [90.0, 1.42], [120.0, 1.74], [150.0, 2.0], [180.0, 2.1]], rad_to_deg(absf(wrapf(a, -PI, PI))))
	var front := smoothstep(0.35, 1.0, cos(a))
	if segment % 2 == 1: end += 0.09 * front
	return end + 0.08 * front * smoothstep(0.0, 0.6, -sin(a))


# --- Styles B and C --------------------------------------------------------------------

## B: a playful fairy-tale figure. A larger head (about 40 % of the height), a rounded
## tunic that narrows to the shoulders, short separate legs, round shoes, round arms held a
## little away from the body, a side-swept fringe with a tuft, brows, bead eyes and a smile,
## a rounded collar, a pocket, buttons and a belt. C paints the same figure.
func _person_b(model: Node3D, color: Color, christmas: bool, painted: bool) -> void:
	var near := _lod == 0
	var trousers := color.darkened(0.34)
	var light := TRIM if painted else color.lightened(0.34)
	var big: int = 16 if near else 8
	var limb: int = 10 if near else 5
	var small: int = 6 if near else 4
	var head: Vector3 = HEAD_C if painted else HEAD_B
	var lift: float = head.y - HEAD_B.y
	# Painted shading: a soft gradient from darker feet and waist to lighter shoulders.
	var by_height := func(low: float, high: float, dark: float, bright: float) -> Callable:
		return func(p: Vector3, base: Color) -> Color: return _shade(base, lerpf(dark, bright, clampf((p.y - low) / (high - low), 0.0, 1.0)))
	for z in [-0.054, 0.054]:
		var sole := BOOT.darkened(0.38) if painted else BOOT.darkened(0.2)
		var shoe := [[0.0, 0.0, 0.0, true], [0.0, 0.047, 0.029, true], [0.011, 0.06, 0.037], [0.03, 0.064, 0.04, true], [0.05, 0.055, 0.035], [0.064, 0.034, 0.024], [0.07, 0.0, 0.0, true]]
		_lathe(model, _banded(_coarse(shoe), [[-1.0, sole], [0.011, BOOT]] if near else [[-1.0, BOOT]]), 8 if near else 5, _at(Vector3(0.02, 0.0, z)),
			by_height.call(0.0, 0.07, 0.9, 1.14) if painted else Callable())
		_lathe(model, _plain([[0.05, 0.034, 0.034], [0.1, 0.036, 0.036], [0.14, 0.04, 0.04]], trousers), limb, _at(Vector3(0.0, 0.0, z)),
			by_height.call(0.05, 0.14, 0.84, 1.0) if painted else Callable())
	# Band edges sit on rings, so the colours cost no extra triangles.
	var tunic := [[0.122, 0.0, 0.0, true], [0.126, 0.05, 0.058], [0.138, 0.078, 0.09], [0.15, 0.088, 0.101, true], [0.153, 0.098, 0.112, true], [0.165, 0.099, 0.113],
		[0.199, 0.094, 0.108, true], [0.212, 0.092, 0.106, true], [0.24, 0.087, 0.1], [0.275, 0.079, 0.092, true], [0.3, 0.071, 0.084], [0.32, 0.061, 0.073, true],
		[0.335, 0.046, 0.056], [0.345, 0.0, 0.0, true]]
	var bands := [[-1.0, trousers], [0.15, color], [0.199, BELT], [0.212, color]]
	if painted and near: bands = [[-1.0, trousers], [0.15, TRIM], [0.165, color], [0.199, BELT], [0.212, color]]
	_lathe(model, _banded(_coarse(tunic), bands), big, Transform3D.IDENTITY, _tunic_paint(color) if painted else Callable())
	_lathe(model, _plain(_coarse([[0.316, 0.058, 0.07], [0.323, 0.068, 0.08], [0.333, 0.065, 0.077], [0.341, 0.05, 0.06]]), light), big)
	if painted:
		# A short neck in the chin's shadow fills the gap the lifted head leaves above the collar.
		_lathe(model, _plain([[0.334, 0.036, 0.039], [head.y - HEAD_B_RADIUS.y + 0.012, 0.036, 0.039]], _shade(SKIN, 0.9)), limb)
	for z in [-0.085, 0.085]:
		var swing := 0.2 if z > 0.0 else 0.06
		var arm := Transform3D(Basis.from_euler(Vector3(-signf(z) * 0.42, 0.0, swing)), Vector3(0.0, 0.3, z))
		var sleeve := [[-0.16, 0.0, 0.0, true], [-0.152, 0.02, 0.02], [-0.138, 0.03, 0.03, true], [-0.122, 0.026, 0.026], [-0.11, 0.032, 0.033, true],
			[-0.097, 0.033, 0.034], [-0.045, 0.032, 0.033], [-0.005, 0.034, 0.035, true], [0.02, 0.027, 0.028], [0.032, 0.0, 0.0, true]]
		var cuff := [[-1.0, SKIN], [-0.122, light], [-0.097, color]] if near else [[-1.0, SKIN], [-0.11, color]]
		_lathe(model, _banded(_coarse(sleeve), cuff), limb, arm, _arm_paint(color) if painted else Callable())
	# Head, ears and hair.
	var head_paint := func(p: Vector3, base: Color) -> Color:
		return _shade(base, 0.965 + 0.06 * (p.y + 0.5) - 0.06 * smoothstep(-0.28, -0.48, p.y))
	_lathe(model, _plain(_ellipsoid(10 if near else 5, 0.0, 0.5, 0.5, 0.5), SKIN), big, _scaled(head, HEAD_B_RADIUS * 2.0), head_paint if painted else Callable())
	for z in [-0.117, 0.117]:
		_ball(model, Vector3(-0.004, 0.435 + lift, z), Vector3(0.032, 0.048, 0.028), SKIN_SHADE, small, 4 if near else 2)
	var hair_colour := func(v: float, _a: float) -> Color: return HAIR_WARM.darkened(0.14) if v > 1.0 else HAIR_WARM
	if painted: hair_colour = _two_tone_hair
	_hair_shell(model, head + Vector3(-0.002, 0.0, 0.0), HEAD_B_RADIUS, 20 if near else 8, 6 if near else 2, _hairline_b, hair_colour)
	if not christmas:
		# A tuft on the crown, leaning back; the Christmas cap would hide it.
		var tuft := [[0.0, 0.022, 0.018], [0.024, 0.014, 0.012], [0.046, 0.0, 0.0]]
		_lathe(model, _plain(tuft, HAIR_WARM.lightened(0.1) if painted else HAIR_WARM), 6 if near else 4, Transform3D(Basis.from_euler(Vector3(0.25, 0.0, 0.95)), Vector3(-0.03, 0.54 + lift, 0.012)))
		if near: _lathe(model, _plain(tuft, HAIR_WARM), 6, Transform3D(Basis.from_euler(Vector3(-0.35, 0.0, 1.15)).scaled_local(Vector3.ONE * 0.8), Vector3(-0.05, 0.535 + lift, -0.018)))
	_face_b(model, painted, head)
	if near: _clothes_b(model, color, light, painted)
	if christmas: _christmas_cap(model, Vector3(-0.002, 0.488 + lift, 0.0), Vector2(0.119, 0.127))


## B: the fringe sweeps down towards one side with a few longer locks; the hair covers the
## crown, the temples above the ears and the nape.
func _hairline_b(a: float, segment: int) -> float:
	var end := _curve([[0.0, 0.98], [30.0, 1.06], [60.0, 1.32], [90.0, 1.4], [120.0, 1.72], [150.0, 1.98], [180.0, 2.06]], rad_to_deg(absf(wrapf(a, -PI, PI))))
	var front := smoothstep(0.3, 1.0, cos(a))
	end += 0.22 * front * smoothstep(-0.2, 0.7, sin(a))
	if segment % 3 == 0: end += 0.05 * front
	return end


## C: darker roots and lower hair, a lighter crown and a painted sheen across the front.
func _two_tone_hair(v: float, a: float) -> Color:
	var dark := HAIR_WARM.darkened(0.24)
	if v > 1.0: return dark.darkened(0.1)
	var colour := HAIR_WARM.lightened(0.16).lerp(dark, smoothstep(0.3, 1.0, v))
	var sheen := smoothstep(0.12, 0.3, v) * (1.0 - smoothstep(0.36, 0.52, v)) * smoothstep(-0.1, 0.7, cos(a))
	return colour.lerp(Color("c99a62"), sheen * 0.85)


## B has bead eyes with a highlight, brows, a round nose and a smile. C paints flat oval eyes
## with a light highlight, pink cheeks and a thinner smile on the same face.
func _face_b(model: Node3D, painted: bool, head: Vector3) -> void:
	var near := _lod == 0
	var lift: float = head.y - HEAD_B.y
	for z in [-0.04, 0.04]:
		var eye: Array = _surface(head, HEAD_B_RADIUS, 0.437 + lift, z, 0.0)
		if not near:
			_ball(model, eye[0], Vector3(0.012, 0.026, 0.02), EYE_PAINT if painted else EYE, 4, 2)
			continue
		if painted:
			_disc(model, eye[0] + eye[1] * 0.0022, eye[1], Vector3(0.036, 0.004, 0.026), EYE_PAINT, 12)
			_disc(model, eye[0] + eye[1] * 0.0042 + Vector3(0.0, 0.008, 0.005), eye[1], Vector3(0.011, 0.003, 0.011), Color.WHITE, 8)
			var cheek: Array = _surface(head, HEAD_B_RADIUS, 0.41 + lift, signf(z) * 0.066, 0.0)
			_disc(model, cheek[0] + cheek[1] * 0.0012, cheek[1], Vector3(0.036, 0.003, 0.046), CHEEK, 12,
				func(p: Vector3, _base: Color) -> Color: return CHEEK.lerp(SKIN, smoothstep(0.08, 0.5, Vector2(p.x, p.z).length())))
		else:
			_ball(model, eye[0] - eye[1] * 0.002, Vector3(0.016, 0.032, 0.022), EYE, 8, 4, _facing(eye[1]))
			_ball(model, eye[0] + eye[1] * 0.0065 + Vector3(0.0, 0.007, 0.004), Vector3.ONE * 0.009, Color.WHITE, 4, 2)
		var brow: Array = []
		for t in [0.0, 0.5, 1.0]:
			var bz: float = signf(z) * lerpf(0.024, 0.056, t)
			brow.append(_surface(head, HEAD_B_RADIUS, 0.469 + lift + 0.005 * sin(PI * t) - 0.003 * t, bz, 0.0025)[0])
		_tube(model, brow, 0.0032 if painted else 0.0038, 4, HAIR_WARM.darkened(0.2))
	if not near: return
	var nose: Array = _surface(head, HEAD_B_RADIUS, 0.418 + lift, 0.0, -0.006)
	var nose_paint := func(p: Vector3, base: Color) -> Color: return base.lerp(CHEEK, 0.35 * smoothstep(0.1, 0.5, p.x))
	_ball(model, nose[0], Vector3.ONE * 0.026, SKIN_SHADE, 8, 4, Basis.IDENTITY, nose_paint if painted else Callable())
	_smile(model, head, HEAD_B_RADIUS, 0.398 + lift, 0.03, 0.013, 0.0038 if painted else 0.0048, MOUTH)


## B and C clothes details at LOD 0: rounded collar points, a chest pocket, buttons and a
## belt buckle. C paints a cream placket and flat golden buttons instead of 3D buttons.
func _clothes_b(model: Node3D, color: Color, light: Color, painted: bool) -> void:
	var front := Vector3(0.0, 0.25, 0.0)
	var torso := Vector3(0.087, 0.12, 0.1)
	for z in [-0.026, 0.026]:
		var petal: Array = _surface(Vector3(0.0, 0.26, 0.0), Vector3(0.079, 0.075, 0.092), 0.313, z, 0.004)
		_ball(model, petal[0], Vector3(0.008, 0.036, 0.042), light, 8, 4, _facing(petal[1] + Vector3(0.0, 0.5, 0.0), signf(z) * 0.35))
	var pocket: Array = _surface(front, torso, 0.257, -0.046, 0.002)
	if painted:
		# C: only a shade darker than the clothes with a soft lighter rim and flap, so it never
		# reads as a dark blot from afar, on light and dark clothes alike.
		var rim := color.lightened(0.3)
		_ball(model, pocket[0], Vector3(0.006, 0.038, 0.034), _shade(color, 0.94), 8, 4, _facing(pocket[1]),
			func(p: Vector3, base: Color) -> Color:
				if p.y > 0.3: return base.lerp(rim, 0.6)
				return base.lerp(rim, 0.45 * smoothstep(0.3, 0.5, Vector2(p.y, p.z).length())))
	else:
		_ball(model, pocket[0], Vector3(0.006, 0.038, 0.034), color.darkened(0.16), 8, 4, _facing(pocket[1]))
	var buckle: Array = _surface(Vector3(0.0, 0.205, 0.0), Vector3(0.094, 0.2, 0.108), 0.205, 0.0, 0.001)
	_ball(model, buckle[0], Vector3(0.01, 0.019, 0.026), GOLD if painted else BUCKLE, 6, 3, _facing(buckle[1]))
	if painted:
		var strip := [[0.168, 0.099, 0.113], [0.2, 0.094, 0.108], [0.24, 0.087, 0.1], [0.275, 0.079, 0.092], [0.3, 0.071, 0.084], [0.318, 0.062, 0.074]]
		var lifted: Array = []
		for ring in strip: lifted.append([ring[0], ring[1] + 0.0018, ring[2] + 0.0018])
		_lathe(model, _plain(lifted, TRIM), 2, Transform3D.IDENTITY, Callable(), -0.13, 0.26)
	for y in [0.292, 0.268, 0.244]:
		var button: Array = _surface(front, Vector3(_tunic_rx(y), 0.2, 0.1), y, 0.0, 0.0)
		if painted: _disc(model, button[0] + button[1] * 0.003, button[1], Vector3(0.014, 0.003, 0.014), GOLD, 8)
		else: _ball(model, button[0], Vector3(0.01, 0.017, 0.017), BUTTON, 6, 3, _facing(button[1]))


## The tunic's front radius at a height (for buttons and the placket).
func _tunic_rx(y: float) -> float:
	return _curve([[0.168, 0.099], [0.2, 0.094], [0.24, 0.087], [0.275, 0.079], [0.3, 0.071], [0.32, 0.061]], y) + 0.001


## C: darker at the waist and under the arms, lighter over the shoulders; a clean patch of
## the exact clothes colour stays on the chest.
func _tunic_paint(color: Color) -> Callable:
	return func(p: Vector3, base: Color) -> Color:
		if base == color and p.x > 0.0 and absf(p.z) < 0.03 and p.y > 0.23 and p.y < 0.29: return base
		var factor := lerpf(0.86, 1.07, clampf((p.y - 0.15) / 0.19, 0.0, 1.0))
		var side := absf(p.z) / maxf(0.0001, Vector2(p.x, p.z).length())
		factor -= 0.09 * smoothstep(0.6, 0.95, side) * smoothstep(0.17, 0.22, p.y) * (1.0 - smoothstep(0.26, 0.31, p.y))
		if base == TRIM or base == BELT: factor = lerpf(1.0, factor, 0.5)
		return _shade(base, factor)


## C: sleeves lighter at the shoulder and darker towards the cuff; warm hands.
func _arm_paint(color: Color) -> Callable:
	return func(p: Vector3, base: Color) -> Color:
		if base == color: return _shade(base, lerpf(0.86, 1.06, clampf((p.y + 0.1) / 0.13, 0.0, 1.0)))
		if base == SKIN: return _shade(base, lerpf(0.95, 1.0, clampf((p.y + 0.16) / 0.05, 0.0, 1.0)))
		return base


## The shared Christmas cap of O, fitted to the head. LOD 1 uses six segments, so the cap
## stays inside the LOD 1 budget; O's own cap is untouched.
func _christmas_cap(model: Node3D, band: Vector3, radius: Vector2) -> void:
	var segments: int = _owner._segments
	if _lod == 1: _owner._segments = 6
	_owner._cap(model, band, radius, 6 if _lod == 0 else 4, 3 if _lod == 0 else 2)
	_owner._segments = segments


# --- LOD 2 -----------------------------------------------------------------------------

## The cheapest level, like O's LOD 2: a shoe block, a body of revolution (trousers and shirt)
## and a round head with hair, at the same height and about the same width as LOD 0, so the
## silhouette does not jump. Christmas adds a small leaning cap with a pom-pom. C keeps a
## light shading.
func _person_low(model: Node3D, color: Color, trousers: Color, shoe: Color, hair: Color, head: Vector3, radius: Vector3, painted: bool, christmas: bool) -> void:
	view.box(model, Vector3(0.14, 0.08, 0.2), Vector3(0.02, 0.04, 0.0), shoe)
	var top := head.y - radius.y * 0.55
	var waist := 0.205
	var paint := func(p: Vector3, base: Color) -> Color: return _shade(base, 0.88) if base == trousers and p.y < 0.15 else base
	_lathe(model, [[0.07, 0.0, 0.0, trousers], [0.11, 0.092, 0.118, trousers], [waist, 0.1, 0.135, trousers], [waist, 0.1, 0.135, color], [top, 0.085, 0.135, color], [top + 0.03, 0.0, 0.0, color]],
		6, Transform3D.IDENTITY, paint if painted else Callable())
	# Flattened poles keep the low head round instead of a pointed hexagonal cone.
	var rx := radius.x
	var rz := radius.z
	_lathe(model, [[head.y - radius.y * 0.92, 0.0, 0.0, SKIN], [head.y - radius.y * 0.4, rx * 0.95, rz * 0.95, SKIN], [head.y + radius.y * 0.38, rx * 0.97, rz * 0.97, SKIN],
		[head.y + radius.y * 0.38, rx * 0.97, rz * 0.97, hair], [head.y + radius.y * 1.0, 0.0, 0.0, hair]], 6)
	if christmas:
		var band := head + Vector3(-0.004, radius.y * 0.5, 0.0)
		var r: float = maxf(radius.x, radius.z) * 1.02
		var cap := Transform3D(Basis.from_euler(Vector3(0.0, 0.0, 0.45)), band)
		_lathe(model, [[0.0, r, r, Color.WHITE], [0.03, r, r, Color.WHITE], [0.03, r, r, CAP_RED], [0.18, 0.0, 0.0, CAP_RED]], 5, cap)
		_lathe(model, _plain(_ellipsoid(2, 0.0, 0.5, 0.5, 0.5), Color.WHITE), 4, _scaled(cap * Vector3(0.0, 0.18, 0.0), Vector3.ONE * 0.08))


# --- Shared builders --------------------------------------------------------------------

## A surface of revolution about the local Y axis. `rings` lists [y, rx, rz, colour] from the
## bottom up; a ring with rx = rz = 0 is a pole. Two equal neighbouring rings add no triangles
## but split the colours with a crisp edge. `paint(point, colour) -> Color` repaints every
## vertex (style C). `arc` < TAU builds an open strip from `start` (the painted placket).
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
