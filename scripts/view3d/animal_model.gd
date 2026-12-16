extends RefCounted
## Wooden toy animals for the 3D view.
##
## The rabbit sits on its haunches. The cat stands tall and the dog is shorter and rounder.
## Surfaces of revolution, ellipsoids and swept tubes are painted per vertex. The parts
## merge into one ArrayMesh with one opaque
## `view.vertex_material()`, so an animal is one mesh and one draw call.
##
## Contract: feet on y = 0, facing +X, the same anchor at every LOD. Merged-mesh triangle
## budget LOD 0 <= 2500, LOD 1 <= 500, LOD 2 <= 100. LOD 0 uses enough segments and smooth
## normals to stay round in a close-up; LOD 1 keeps the rounded silhouette; LOD 2 keeps the
## species marks (long or pointed or floppy ears, the tail) at a low segment count.
##
## VI-C: `build(..., with_walk)` additionally bakes one UV2 per vertex
## (part code in UV2.x, weight 1 on moving parts / 0 on the body, see
## `animal_rig.gd`), tagged at construction time by the part builders
## below. Only LOD 0/1 carry it and only while the animal walk request
## is on; the default build is exactly the legacy mesh (no UV2).

const PALETTES := {
	"rabbit": {"coat": "eee0c5", "paw": "faf1df", "muzzle": "faf1df", "inner": "e6b6ae",
		"eye": "4d423b", "nose": "bf8e88", "mouth": "a98078", "stripe": "d9c6a7",
		"pad": "e5d4bd", "ear": "eee0c5", "cheek": "efb7a2"},
	"cat": {"coat": "c89462", "paw": "ead0a1", "muzzle": "f1dfb9", "inner": "dfb0a8",
		"eye": "4d423b", "nose": "a36e67", "mouth": "80634c", "stripe": "b47a4e",
		"pad": "d8b483", "ear": "c89462", "cheek": "e09a86"},
	"dog": {"coat": "d4b184", "paw": "efd5aa", "muzzle": "f1dfbf", "inner": "c39a7a",
		"eye": "4d423b", "nose": "56483e", "mouth": "967059", "stripe": "b8946a",
		"pad": "d9bb88", "ear": "8e6b51", "cheek": "dda286"},
	"turtle": {"coat": "9cbf75", "paw": "b4d28c", "muzzle": "b4d28c", "inner": "c7d9a2",
		"eye": "4d423b", "nose": "5e7a4d", "mouth": "3f5f42", "stripe": "527b51",
		"pad": "b4d28c", "ear": "9cbf75", "cheek": "c9dda6"},
	"deer": {"coat": "ba8b61", "paw": "ead2ae", "muzzle": "ead2ae", "inner": "d9b0a1",
		"eye": "4d423b", "nose": "604b3e", "mouth": "8a6a56", "stripe": "f3ddbb",
		"pad": "e6c9a4", "ear": "ba8b61", "cheek": "d9a583"},
}
const BUDGETS := [2500, 500, 100]
const EYE_Z := 0.035

var view
var _kind := "rabbit"
var _lod := 0
var _coat := Color.WHITE
var _paw := Color.WHITE
var _muzzle := Color.WHITE
var _inner := Color.WHITE
var _eye := Color.BLACK
var _nose := Color.BLACK
var _mouth := Color.BLACK
var _stripe := Color.WHITE
var _pad := Color.WHITE
var _ear := Color.WHITE
var _cheek := Color.WHITE
var _sitting := false

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colours := PackedColorArray()
var _indices := PackedInt32Array()
## VI-C walk tagging (see the header): while `_walk_uv2` is on, every
## committed vertex also appends `Vector2(_tag_code, weight)`; builders
## set `_tag_code` for the geometry they emit and reset it to 0 (body).
var _walk_uv2 := false
var _uv2 := PackedVector2Array()
var _tag_code := 0

## Shared layout (metres) filled by `_layout` for the requested species.
var _body_center := Vector3.ZERO
var _body_size := Vector3.ONE
var _head_center := Vector3.ZERO
var _head_radius := Vector3.ONE
var _muzzle_center := Vector3.ZERO
var _muzzle_size := Vector3.ZERO
var _eye_at_local := Vector3.ZERO
var _eye_size := 0.0
var _leg_height := 0.09
var _leg_radius := 0.035
var _leg_front := 0.1
var _leg_back := -0.1
var _leg_z := 0.07
var _haunch_center := Vector3.ZERO
var _haunch_size := Vector3.ONE
var _foot_center := Vector3.ZERO
var _foot_size := Vector3.ONE
var _paw_center := Vector3.ZERO
var _paw_size := Vector3.ONE


## Builds the animal at `lod` 0..2 and returns its single MeshInstance.
## `with_walk` bakes the VI-C UV2 part attribute (LOD 0/1 only).
func build(renderer, kind: String, lod: int, with_walk := false) -> MeshInstance3D:
	view = renderer
	_kind = kind if kind in PALETTES else "rabbit"
	_lod = clampi(lod, 0, 2)
	_walk_uv2 = with_walk and _lod < 2
	_tag_code = 0
	_load_palette()
	_layout()
	_vertices = PackedVector3Array()
	_normals = PackedVector3Array()
	_colours = PackedColorArray()
	_uv2 = PackedVector2Array()
	_indices = PackedInt32Array()
	_body()
	_legs()
	_head()
	_ears()
	if _lod < 2: _face()
	_tail()
	var part := MeshInstance3D.new()
	part.mesh = _mesh()
	part.material_override = view.vertex_material()
	return part


## Head centre and radius per species, shared by `_layout` and `eye_positions`.
## Unknown kinds fall back to the rabbit, as in `build`.
static func _head_geometry(kind: String) -> Array:
	var species := kind if kind in PALETTES else "rabbit"
	match species:
		"rabbit":
			return [Vector3(0.09, 0.35, 0.0), Vector3(0.13, 0.13, 0.115)]
		"cat":
			return [Vector3(0.115, 0.33, 0.0), Vector3(0.12, 0.115, 0.105)]
		"turtle":
			return [Vector3(0.205, 0.12, 0.0), Vector3(0.075, 0.07, 0.07)]
		"deer":
			return [Vector3(0.215, 0.40, 0.0), Vector3(0.075, 0.07, 0.065)]
		_:
			return [Vector3(0.13, 0.285, 0.0), Vector3(0.135, 0.105, 0.12)]


## The real centre of an eye in model space, for the first-person camera. Both eyes share
## y and x; the left and right eye differ only in z (see `eye_z`).
static func eye_positions(kind: String) -> Vector2:
	var species := kind if kind in PALETTES else "rabbit"
	var head := _head_geometry(species)
	var center: Vector3 = head[0]
	var radius: Vector3 = head[1]
	var eye := _surface_point(center, radius, center.y + 0.008, EYE_Z, 0.0)
	return Vector2(eye.x, eye.y)


## Both eyes are placed at z = +/- this value; `eye_positions` gives their shared x and y.
static func eye_z() -> float:
	return EYE_Z


func _load_palette() -> void:
	var palette: Dictionary = PALETTES[_kind]
	_coat = Color(palette.coat)
	_paw = Color(palette.paw)
	_muzzle = Color(palette.muzzle)
	_inner = Color(palette.inner)
	_eye = Color(palette.eye)
	_nose = Color(palette.nose)
	_mouth = Color(palette.mouth)
	_stripe = Color(palette.stripe)
	_pad = Color(palette.pad)
	_ear = Color(palette.ear)
	_cheek = Color(palette.cheek)


## Species proportions for all three LODs.
func _layout() -> void:
	_sitting = _kind == "rabbit"
	var head := _head_geometry(_kind)
	_head_center = head[0]
	_head_radius = head[1]
	if _kind == "rabbit":
		_muzzle_center = Vector3(_head_center.x + _head_radius.x * 0.72, _head_center.y - 0.02, 0.0)
		_muzzle_size = Vector3(0.07, 0.058, 0.08)
		_haunch_center = Vector3(0.03, 0.06, 0.15)
		_haunch_size = Vector3(0.21, 0.12, 0.10)
		_foot_center = Vector3(0.08, 0.022, 0.145)
		_foot_size = Vector3(0.12, 0.044, 0.065)
		_paw_center = Vector3(0.11, 0.05, 0.06)
		_paw_size = Vector3(0.055, 0.11, 0.055)
	elif _kind == "cat":
		_body_center = Vector3(0.0, 0.18, 0.0)
		_body_size = Vector3(0.28, 0.17, 0.17)
		_muzzle_center = Vector3(_head_center.x + _head_radius.x * 0.72, _head_center.y - 0.022, 0.0)
		_muzzle_size = Vector3(0.082, 0.066, 0.09)
		_leg_height = 0.13
		_leg_radius = 0.038
		_leg_front = 0.068
		_leg_back = -0.068
		_leg_z = 0.048
	elif _kind == "turtle":
		_body_center = Vector3(0.0, 0.075, 0.0)
		_body_size = Vector3(0.36, 0.15, 0.28)
		_muzzle_center = Vector3(_head_center.x + _head_radius.x * 0.70, _head_center.y - 0.015, 0.0)
		_muzzle_size = Vector3(0.045, 0.04, 0.05)
		_leg_height = 0.06
		_leg_radius = 0.032
		_leg_front = 0.15
		_leg_back = -0.15
		_leg_z = 0.11
	elif _kind == "deer":
		_body_center = Vector3(0.0, 0.25, 0.0)
		_body_size = Vector3(0.31, 0.17, 0.15)
		_muzzle_center = Vector3(_head_center.x + _head_radius.x * 0.78, _head_center.y - 0.012, 0.0)
		_muzzle_size = Vector3(0.065, 0.042, 0.052)
		_leg_height = 0.21
		_leg_radius = 0.018
		_leg_front = 0.08
		_leg_back = -0.08
		_leg_z = 0.055
	else:
		_body_center = Vector3(0.0, 0.15, 0.0)
		_body_size = Vector3(0.33, 0.20, 0.24)
		_muzzle_center = Vector3(_head_center.x + _head_radius.x * 0.72, _head_center.y - 0.025, 0.0)
		_muzzle_size = Vector3(0.096, 0.072, 0.108)
		_leg_height = 0.095
		_leg_radius = 0.052
		_leg_front = 0.085
		_leg_back = -0.085
		_leg_z = 0.062
	_eye_at_local = _surface_point(_head_center, _head_radius, _head_center.y + 0.008, EYE_Z, 0.0)
	_eye_size = 0.026
	if _kind == "turtle": _eye_size = 0.018
	elif _kind == "deer": _eye_size = 0.019


func _body() -> void:
	if _kind == "turtle":
		_turtle_shell()
		return
	if _kind == "deer":
		_deer_body()
		return
	if _sitting:
		_rabbit_body()
	else:
		_standing_body()


## A low turtle shell: one flattened ellipsoid with the 2D painted scutes - a dark rim,
## a hexagonal crown ring and six radial lines - painted into the vertex colours.
func _turtle_shell() -> void:
	var segments: int = [24, 18, 5][_lod]
	var divisions: int = [8, 4, 4][_lod]
	var shell := Color("80a967")
	var light := Color("9cbf75")
	var rim := Color("527b51")
	var paint := func(p: Vector3, base: Color) -> Color:
		var radius := Vector2(p.x, p.z).length() / 0.5
		if radius > 0.94: return rim
		if _lod == 2: return base
		var angle := atan2(p.z, p.x)
		if radius > 0.10 and absf(sin(angle * 3.0)) < 0.18: return rim
		if radius > 0.52 and radius < 0.90:
			var sector := posmod(int(floor((angle + PI / 6.0) / (PI / 3.0))), 6)
			return light if sector % 2 == 1 else shell
		return shell
	var profile := _plain(_ellipsoid(divisions, 0.0, 0.5, 0.5, 0.5), shell)
	if _lod < 2:
		# Seven painted scutes: one crown cell and six around it. The inserted rings
		# keep the seams visible even at the lower LOD 1 segment count.
		profile = _banded(profile, [[-1.0, shell], [0.24, rim], [0.26, shell], [0.42, rim], [0.44, shell]])
	_lathe(profile, segments, Transform3D(Basis.from_scale(_body_size), _body_center), paint)


func _turtle_legs() -> void:
	if _lod == 2:
		# Two low, blunt skids instead of the old spiky flippers; they also keep
		# the 2D leg green readable at the far LOD.
		for z in [-_leg_z, _leg_z]:
			_box(Vector3(0.0, 0.02, z), Vector3(0.34, 0.04, 0.06), _coat)
		return
	var segments: int = [10, 6, 4][_lod]
	var rings: int = [4, 3, 2][_lod]
	for x in [-_leg_front, _leg_front]:
		for z in [-_leg_z, _leg_z]:
			_tag_code = _leg_tag(x, z)
			_ball(Vector3(x, 0.0325, z), Vector3(0.13, 0.065, 0.08), _coat, segments, rings)
			_tag_code = 0


func _turtle_head() -> void:
	var segments: int = [20, 10, 4][_lod]
	var divisions: int = [5, 4, 4][_lod]
	_lathe(_plain(_ellipsoid(divisions, 0.0, 0.5, 0.5, 0.5), _paw), segments,
		Transform3D(Basis.from_scale(_head_radius * 2.0), _head_center))
	if _lod < 2:
		_ball(_muzzle_center, _muzzle_size, _paw, [10, 6, 4][_lod], [3, 2, 2][_lod])


## A young deer: a slender warm body, a light chest, cream spots on the back, a long
## neck, large leaf ears and fine legs. No antlers.
func _deer_body() -> void:
	var segments: int = [28, 10, 5][_lod]
	var divisions: int = [9, 5, 3][_lod]
	_lathe(_plain(_ellipsoid(divisions, 0.0, 0.5, 0.5, 0.5), _coat), segments,
		Transform3D(Basis.from_scale(_body_size), _body_center), _deer_body_paint())
	# A short slender neck leaning forward and up from the chest into the head.
	_sweep([Vector3(0.09, 0.30, 0.0), Vector3(0.145, 0.345, 0.0), Vector3(0.185, 0.385, 0.0)],
		[0.055, 0.045, 0.038], [8, 5, 3][_lod], [_coat])
	if _lod == 0:
		_deer_spots()


func _deer_legs() -> void:
	if _lod == 2:
		for z in [-_leg_z, _leg_z]:
			_box(Vector3(0.0, 0.12, z), Vector3(0.16, 0.24, 0.05), _coat,
				true, Vector3(0.0, 0.0, -1.0 if z > 0.0 else 1.0))
		return
	var hoof := Color("795f4d")
	var segments: int = [6, 4, 3][_lod]
	var profile: Array
	if _lod == 0:
		profile = [[0.0, 0.026, 0.026, hoof], [0.014, 0.028, 0.028, hoof], [0.02, 0.019, 0.019, _coat],
			[0.075, 0.016, 0.016, _coat], [0.14, 0.018, 0.018, _coat], [0.19, 0.028, 0.028, _coat],
			[0.235, 0.036, 0.036, _coat]]
	else:
		profile = [[0.0, 0.025, 0.025, hoof], [0.014, 0.026, 0.026, hoof], [0.02, 0.018, 0.018, _coat],
			[0.11, 0.017, 0.017, _coat], [0.235, 0.034, 0.034, _coat]]
	for x in [-_leg_front, _leg_front]:
		for z in [-_leg_z, _leg_z]:
			_tag_code = _leg_tag(x, z)
			_lathe(profile, segments, _at(Vector3(x, 0.0, z)), _coat_paint())
			_tag_code = 0


## Cream fawn spots painted flush on the curved back; the flat discs take their
## position and normal from the body ellipsoid, so none floats off the coat.
func _deer_spots() -> void:
	var radius := _body_size * 0.5
	for spot in [Vector2(-0.09, 0.045), Vector2(-0.02, -0.045), Vector2(0.05, 0.04),
			Vector2(0.11, -0.03), Vector2(-0.05, 0.06)]:
		var dx: float = spot.x / radius.x
		var dz: float = spot.y / radius.z
		var lift := sqrt(maxf(0.0, 1.0 - dx * dx - dz * dz))
		var at: Vector3 = _body_center + Vector3(spot.x, radius.y * lift, spot.y)
		var normal := Vector3(dx / radius.x, lift / radius.y, dz / radius.z).normalized()
		_disc(at + normal * 0.003, normal, Vector3(0.021, 0.0015, 0.017), _stripe, 8)


func _deer_head() -> void:
	var segments: int = [36, 12, 4][_lod]
	var divisions: int = [11, 4, 3][_lod]
	_lathe(_plain(_ellipsoid(divisions, 0.0, 0.5, 0.5, 0.5), _coat), segments,
		Transform3D(Basis.from_scale(_head_radius * 2.0), _head_center), _coat_paint())
	if _lod < 2:
		_ball(_muzzle_center, _muzzle_size, _muzzle, [14, 8, 4][_lod], [4, 2, 2][_lod])


func _deer_ears() -> void:
	var sides: int = [10, 6, 3][_lod]
	var points := [Vector3(0.20, 0.44, 0.04), Vector3(0.19, 0.48, 0.07),
		Vector3(0.175, 0.52, 0.095), Vector3(0.16, 0.56, 0.115)]
	var widths := [0.024, 0.036, 0.024, 0.0]
	var depths := [0.01, 0.014, 0.01, 0.0]
	if _lod == 2:
		# Keep the long pointed leaf silhouette; only the middle bend is dropped.
		points = [points[0], points[2], points[3]]
		widths = [widths[0], widths[2], widths[3]]
		depths = [depths[0], depths[2], depths[3]]
	var inner := _paw.lerp(_inner, 0.3)
	for side in [-1.0, 1.0]:
		var mirrored: Array = []
		for point in points: mirrored.append(Vector3(point.x, point.y, side * point.z))
		_tag_code = 6 if side > 0.0 else 7
		_ear_sweep(mirrored, widths, depths, sides, inner)
		_tag_code = 0


## A sitting rabbit: a pear-shaped rump/chest, two large rounded haunches, hind feet and
## small front paws. The head sits above the chest, so the silhouette is not a standing lamb.
func _rabbit_body() -> void:
	var segments: int = [28, 10, 5][_lod]
	var profile: Array
	if _lod == 2:
		profile = [[0.0, 0.0, 0.0, _coat], [0.06, 0.16, 0.15, _coat], [0.34, 0.0, 0.0, _coat]]
	elif _lod == 1:
		profile = [[0.0, 0.0, 0.0, _coat], [0.03, 0.12, 0.12, _coat], [0.10, 0.16, 0.15, _coat],
			[0.22, 0.13, 0.12, _coat], [0.32, 0.06, 0.06, _coat], [0.36, 0.0, 0.0, _coat]]
	else:
		profile = [[0.0, 0.0, 0.0, _coat], [0.02, 0.08, 0.09, _coat], [0.05, 0.12, 0.11, _coat],
			[0.09, 0.13, 0.12, _coat], [0.12, 0.13, 0.12, _coat], [0.15, 0.12, 0.11, _coat],
			[0.21, 0.09, 0.09, _coat], [0.27, 0.06, 0.06, _coat], [0.31, 0.03, 0.04, _coat], [0.34, 0.0, 0.0, _coat]]
	_lathe(profile, segments, Transform3D(Basis.from_euler(Vector3(0.0, 0.0, -0.38)), Vector3(-0.02, 0.02, 0.0)), _body_paint())
	if _lod == 2:
		# The far sitting rabbit keeps two low haunches, so the silhouette still reads as a
		# rabbit and the body really touches the ground.
		for z in [-1.0, 1.0]:
			_ball(Vector3(_haunch_center.x, _haunch_center.y, z * _haunch_center.z), _haunch_size, _coat, 4, 2)
		return
	var haunch_segments: int = [14, 8, 4][_lod]
	var haunch_rings: int = [5, 2, 2][_lod]
	for z in [-1.0, 1.0]:
		_ball(Vector3(_haunch_center.x, _haunch_center.y, z * _haunch_center.z), _haunch_size,
			_coat, haunch_segments, haunch_rings, Basis.IDENTITY, _coat_paint())
		_ball(Vector3(_foot_center.x, _foot_center.y, z * _foot_center.z), _foot_size,
			_paw, [8, 6, 4][_lod], [3, 2, 2][_lod], Basis.IDENTITY, _coat_paint())
	var paw_segments: int = [8, 6, 4][_lod]
	var paw_profile := [[0.0, 0.0, 0.0, _coat], [0.008, 0.02, 0.02, _paw],
		[_paw_size.y * 0.45, 0.026, 0.026, _coat], [_paw_size.y, 0.023, 0.023, _coat]]
	for z in [-1.0, 1.0]:
		_tag_code = 1 if z > 0.0 else 2
		_lathe(paw_profile, paw_segments, _at(Vector3(_paw_center.x, 0.0, z * _paw_center.z)),
			_coat_paint())
		if _lod == 0:
			_paw_pad(Vector3(_paw_center.x + 0.018, 0.015, z * _paw_center.z), 1.0)
		_tag_code = 0


## A standing cat or dog: one smooth body ellipsoid; the cat carries flush tabby bands on
## the back, the dog a broad warm barrel. The chest is painted lighter.
func _standing_body() -> void:
	var segments: int = [28, 10, 5][_lod]
	var divisions: int = [9, 4, 4][_lod]
	var rings := _plain(_ellipsoid(divisions, 0.0, 0.5, 0.5, 0.5), _coat)
	_lathe(rings, segments, Transform3D(Basis.from_scale(_body_size), _body_center), _body_paint())
	if _kind == "cat" and _lod == 0:
		_cat_back_stripes()


## Three crisp tabby stripes on the back only, a little above the coat; the chest stays
## clean and lighter, so the stripes read as painted fur instead of a belt.
func _cat_back_stripes() -> void:
	for at in [-0.10, 0.14, 0.36]:
		var offset: float = at * _body_size.y
		var edge: float = 2.0 * at
		var spread := sqrt(maxf(0.0, 1.0 - edge * edge))
		var rx: float = _body_size.x * 0.5 * spread + 0.0004
		var rz: float = _body_size.z * 0.5 * spread + 0.0004
		_lathe(_plain([[offset - 0.0016, rx, rz], [offset + 0.0016, rx, rz]], _stripe), 12,
			_at(_body_center), Callable(), PI * 0.55, PI * 0.9)


## VI-C walk part code of the leg at model (x, z): 1/2 front z+/z-,
## 3/4 back z+/z- (see `animal_rig.gd`).
func _leg_tag(x: float, z: float) -> int:
	if x > 0.0:
		return 1 if z > 0.0 else 2
	return 3 if z > 0.0 else 4


func _legs() -> void:
	if _kind == "turtle":
		_turtle_legs()
		return
	if _kind == "deer":
		_deer_legs()
		return
	if _sitting:
		return
	if _lod == 2:
		for z in [-_leg_z, _leg_z]:
			_box(Vector3(0.0, 0.06, z), Vector3(_body_size.x * 0.62, 0.12, 0.055), _coat,
				true, Vector3(0.0, 0.0, -1.0 if z > 0.0 else 1.0))
		return
	var segments: int = [10, 5, 3][_lod]
	var profile: Array
	if _lod == 0:
		profile = [[0.0, 0.0, 0.0, _coat], [0.004, _leg_radius * 0.42, _leg_radius * 0.42, _paw],
			[0.012, _leg_radius * 0.78, _leg_radius * 0.78, _coat],
			[0.025, _leg_radius * 0.9, _leg_radius * 0.9, _coat],
			[0.045, _leg_radius * 0.76, _leg_radius * 0.76, _coat],
			[0.072, _leg_radius * 0.62, _leg_radius * 0.62, _coat],
			[_leg_height, _leg_radius, _leg_radius, _coat]]
	else:
		profile = [[0.0, 0.0, 0.0, _coat], [0.012, _leg_radius * 0.85, _leg_radius * 0.85, _paw],
			[_leg_height * 0.48, _leg_radius * 0.7, _leg_radius * 0.7, _coat],
			[_leg_height, _leg_radius, _leg_radius, _coat]]
	for x in [_leg_front, _leg_back]:
		for z in [-_leg_z, _leg_z]:
			_tag_code = _leg_tag(x, z)
			_lathe(profile, segments, _at(Vector3(x, 0.0, z)), _coat_paint())
			if _lod == 0:
				_paw_pad(Vector3(x + _leg_radius * 0.72, 0.014, z), 1.0)
			_tag_code = 0


func _paw_pad(at: Vector3, scale: float) -> void:
	_disc(at, Vector3.RIGHT, Vector3(0.022, 0.0025, 0.026) * scale, _pad, 7)


func _head() -> void:
	if _kind == "turtle":
		_tag_code = 5
		_turtle_head()
		_tag_code = 0
		return
	if _kind == "deer":
		_tag_code = 5
		_deer_head()
		_tag_code = 0
		return
	var segments: int = [36, 12, 4][_lod]
	var divisions: int = [11, 4, 4][_lod]
	_lathe(_plain(_ellipsoid(divisions, 0.0, 0.5, 0.5, 0.5), _coat), segments,
		Transform3D(Basis.from_scale(_head_radius * 2.0), _head_center), _coat_paint())
	if _lod < 2:
		_ball(_muzzle_center, _muzzle_size, _muzzle, [14, 8, 4][_lod], [3, 2, 2][_lod])


func _ears() -> void:
	match _kind:
		"rabbit": _rabbit_ears()
		"cat": _cat_ears()
		"deer": _deer_ears()
		"turtle": return
		_: _dog_ears()


## Curved, splayed rabbit ears with pink inner faces and tapered tips.
func _rabbit_ears() -> void:
	if _lod == 2:
		var profile := [[-0.02, 0.0, 0.0, _coat], [0.09, 0.05, 0.035, _coat], [0.17, 0.0, 0.0, _coat]]
		for side in [-1.0, 1.0]:
			var basis := Basis.from_euler(Vector3(side * 0.2, 0.0, 0.08))
			var root := Vector3(_head_center.x - 0.015, _head_center.y + _head_radius.y * 0.8, side * 0.05)
			_lathe(profile, 4, Transform3D(basis, root))
		return
	var points := [Vector3(0.07, 0.455, 0.05), Vector3(0.066, 0.50, 0.062), Vector3(0.056, 0.55, 0.073),
		Vector3(0.043, 0.59, 0.082), Vector3(0.033, 0.615, 0.088), Vector3(0.030, 0.626, 0.09)]
	var widths := [0.035, 0.052, 0.055, 0.044, 0.022, 0.0]
	var depths := [0.016, 0.03, 0.036, 0.032, 0.02, 0.0]
	for side in [-1.0, 1.0]:
		var mirrored: Array = []
		for point in points: mirrored.append(Vector3(point.x, point.y, side * point.z))
		_tag_code = 6 if side > 0.0 else 7
		_ear_sweep(mirrored, widths, depths, 10 if _lod == 0 else 4)
		_tag_code = 0


func _cat_ears() -> void:
	if _lod == 2:
		for side in [-1.0, 1.0]:
			var profile := [[-0.006, 0.05, 0.028, _coat], [0.04, 0.028, 0.016, _coat], [0.09, 0.0, 0.0, _coat]]
			_lathe(profile, 2, Transform3D(Basis.from_euler(Vector3(side * 0.18, 0.0, 0.05)),
				Vector3(_head_center.x - 0.005, _head_center.y + _head_radius.y * 0.82, side * _head_radius.z * 0.56)))
		return
	var segments: int = [10, 6, 2][_lod]
	var height := 0.10
	var profile := [[-0.008, 0.055, 0.032, _coat], [height * 0.14, 0.047, 0.027, _coat],
		[height * 0.52, 0.03, 0.017, _coat], [height, 0.0, 0.0, _coat]]
	for side in [-1.0, 1.0]:
		var basis := Basis.from_euler(Vector3(side * 0.18, 0.0, 0.05))
		var root := Vector3(_head_center.x - 0.005, _head_center.y + _head_radius.y * 0.82, side * _head_radius.z * 0.56)
		_lathe(profile, segments, Transform3D(basis, root), _ear_paint(height))


func _dog_ears() -> void:
	var segments: int = [10, 6, 4][_lod]
	var rings: int = [5, 4, 2][_lod]
	var length: float = 0.145
	var width: float = 0.08
	var depth: float = 0.06
	var centre_y: float = _head_center.y + 0.035
	var centre_z: float = _head_radius.z * 0.84
	var centre_x: float = _head_center.x + 0.028
	for side in [-1.0, 1.0]:
		# The ear hangs from the crown down beside the cheek: the top is close to the head,
		# the bottom leans outward to the muzzle level, and the whole flap sits slightly
		# forward of the head centre so it reads from the front, not behind the cheek.
		var basis := Basis.from_euler(Vector3(-side * 0.30, 0.0, 0.02))
		_ball(Vector3(centre_x, centre_y, side * centre_z), Vector3(depth, length, width), _ear,
			segments, rings, basis, _coat_paint())


func _face() -> void:
	# The turtle and deer heads move with the walk (VI-C): every face
	# mark sits on the head, so it carries the head part code.
	if _kind in ["turtle", "deer"]:
		_tag_code = 5
	# Painted eyes with a highlight.
	for side in [-1.0, 1.0]:
		var normal := _surface_normal(_head_center, _head_radius, _eye_at_local.y, side * EYE_Z)
		var at := Vector3(_eye_at_local.x, _eye_at_local.y, side * EYE_Z) + normal * 0.0035
		var size := Vector3(_eye_size, 0.0026, _eye_size * 0.84)
		_disc(at, normal, size, _eye, 12 if _lod == 0 else 7)
		if _lod == 0:
			_disc(at + normal * 0.0024 + Vector3(0.0, _eye_size * 0.30, side * _eye_size * 0.16), normal,
				Vector3(_eye_size * 0.30, 0.0018, _eye_size * 0.30), Color.WHITE, 6)
	# A small nose on the muzzle and a smile; the muzzle is painted lighter in `_head`.
	var nose_at := _surface_point(_muzzle_center, _muzzle_size * 0.5, _muzzle_center.y + 0.005, 0.0, 0.002)
	_ball(nose_at, Vector3.ONE * (0.03 if _kind == "dog" else 0.019), _nose, 7, 2)
	if _lod == 0: _smile()
	if _lod == 0:
		var cheek_colour := _cheek.lerp(_coat, 0.5)
		var cheek_size := 0.02
		for side in [-1.0, 1.0]:
			var cheek_y: float = _head_center.y - 0.018
			var cheek_z: float = side * 0.058
			var cheek_normal := _surface_normal(_head_center, _head_radius, cheek_y, cheek_z)
			var cheek_at := _surface_point(_head_center, _head_radius, cheek_y, cheek_z, 0.001)
			_disc(cheek_at, cheek_normal, Vector3(cheek_size, 0.002, cheek_size * 1.35), cheek_colour, 8)
	if _kind == "cat": _whiskers()
	if _kind == "cat" and _lod == 0: _forehead_m()
	if _kind == "dog" and _lod == 0: _brows()
	_tag_code = 0


func _smile() -> void:
	var half := 0.018
	var points := []
	for i in 5:
		var t := lerpf(-1.0, 1.0, i / 4.0)
		points.append(_surface_point(_muzzle_center, _muzzle_size * 0.5, _muzzle_center.y - 0.015 + 0.004 * t * t, half * t, 0.0015))
	_tube(points, 0.002, 4, _mouth)


func _whiskers() -> void:
	if _lod != 0: return
	for side in [-1.0, 1.0]:
		for row in [-1.0, 0.0, 1.0]:
			var at := Vector3(_muzzle_center.x + _muzzle_size.x * 0.3, _muzzle_center.y + 0.004 + row * 0.01, side * _muzzle_size.z * 0.4)
			_ball(at, Vector3.ONE * 0.0068, _mouth, 4, 2)


## A painted tabby M on the forehead: three strokes, the outer two rolled into a V.
func _forehead_m() -> void:
	for row in [[-0.03, -0.45], [-0.012, -0.15], [0.012, 0.15], [0.03, 0.45]]:
		var z: float = row[0]
		var normal := _surface_normal(_head_center, _head_radius, _eye_at_local.y + 0.055, z)
		var at := _surface_point(_head_center, _head_radius, _eye_at_local.y + 0.055, z, 0.0015)
		_disc(at, normal, Vector3(0.036, 0.0018, 0.011), _stripe, 5, Callable(), row[1])


func _brows() -> void:
	for side in [-1.0, 1.0]:
		var normal := _surface_normal(_head_center, _head_radius, _eye_at_local.y + 0.036, side * 0.038)
		_disc(Vector3(_eye_at_local.x - 0.004, _eye_at_local.y + 0.036, side * 0.038) + normal * 0.001,
			normal, Vector3(0.02, 0.0018, 0.008), _ear.darkened(0.08), 5)


func _tail() -> void:
	match _kind:
		"rabbit":
			var size := 0.135
			# A round tail mostly buried in the rump: only a small cap protrudes, so it reads
			# as a tail from behind and never as a ball floating behind the side silhouette.
			_ball(Vector3(-0.06, 0.12, 0.0), Vector3.ONE * size,
				Color("fffdf7"),
				[16, 4, 4][_lod], [5, 2, 2][_lod])
		"turtle":
			_ball(Vector3(-0.205, 0.065, 0.0), Vector3(0.06, 0.045, 0.05), _paw, 6, 2)
		"deer":
			_ball(Vector3(-0.18, 0.26, 0.0), Vector3(0.06, 0.065, 0.05), _paw,
				[8, 6, 3][_lod], [3, 2, 2][_lod])
		"cat":
			var points := [Vector3(-0.12, 0.19, 0.0), Vector3(-0.17, 0.23, 0.02), Vector3(-0.22, 0.28, 0.05),
				Vector3(-0.25, 0.34, 0.07), Vector3(-0.24, 0.39, 0.05), Vector3(-0.19, 0.43, 0.02)]
			var radii := [0.036, 0.034, 0.03, 0.025, 0.018, 0.01]
			if _lod == 2:
				points = [points[0], points[2], points[4], points[5]]
				radii = [radii[0], radii[2], radii[4], 0.008]
			var colours := [_coat, _stripe, _coat, _stripe, _coat, _coat]
			if _lod == 2: colours = [_coat, _coat, _coat, _coat]
			_tag_code = 8
			_sweep(points, radii, [12, 6, 2][_lod], colours)
			if _lod < 2: _ball(points[points.size() - 1], Vector3.ONE * (0.022 if _lod == 0 else 0.016), _stripe, 6 if _lod == 0 else 4, 2)
			_tag_code = 0
		_:
			var points := [Vector3(-0.13, 0.19, 0.0), Vector3(-0.16, 0.22, 0.0), Vector3(-0.18, 0.25, 0.0),
				Vector3(-0.18, 0.29, 0.0), Vector3(-0.16, 0.32, 0.0), Vector3(-0.14, 0.33, 0.0)]
			var radii := [0.045, 0.042, 0.036, 0.028, 0.019, 0.01]
			if _lod == 2:
				points = [points[0], points[2], points[5]]
				radii = [radii[0], radii[2], 0.008]
			_tag_code = 8
			_sweep(points, radii, [10, 6, 2][_lod], [_coat])
			if _lod < 2: _ball(points[points.size() - 1], Vector3.ONE * (0.028 if _lod == 0 else 0.02), _coat, 6 if _lod == 0 else 4, 2)
			_tag_code = 0


# --- Painting ---------------------------------------------------------------------------

## Soft neutral shading of the coat; a clean patch of the exact coat colour stays in the
## middle band so the 2D palette always reads in the vertex data. The warmth comes from the
## palette and the scene lighting.
func _coat_paint() -> Callable:
	return func(p: Vector3, base: Color) -> Color:
		if base.is_equal_approx(_coat) and absf(p.y) < 0.16: return base
		var factor := 0.95 + 0.08 * clampf((p.y + 1.0) * 0.5, 0.0, 1.0)
		return _warm(base, factor)


## The standing body's paint: cat stripes stay on the back and sides, cat chest and dog
## chest blend to the lighter muzzle colour, and the coat keeps its neutral shadow.
func _body_paint() -> Callable:
	return func(p: Vector3, base: Color) -> Color:
		var colour := base
		if _kind == "cat":
			if base.is_equal_approx(_stripe) and p.x > -0.08: colour = _coat
			if colour.is_equal_approx(_coat) and p.x > 0.30 and p.y > -0.2: colour = colour.lerp(_muzzle, 0.55)
		elif _kind == "dog":
			if colour.is_equal_approx(_coat) and p.x > 0.38 and p.y > -0.22: colour = colour.lerp(_muzzle, 0.35)
		elif _sitting:
			if colour.is_equal_approx(_coat) and p.x > 0.25 and p.y > -0.2 and p.y < 0.45:
				colour = colour.lerp(_muzzle, 0.45)
		if colour.is_equal_approx(_coat) and absf(p.y) < 0.16: return colour
		var factor := 0.95 + 0.08 * clampf((p.y + 1.0) * 0.5, 0.0, 1.0)
		return _warm(colour, factor)


## The deer body: a light chest, otherwise the neutral coat shading; the cream spots are
## separate flattened paint dots on the back.
func _deer_body_paint() -> Callable:
	return func(p: Vector3, base: Color) -> Color:
		var colour := base
		if colour.is_equal_approx(_coat) and p.x > 0.30 and p.y < 0.10:
			colour = colour.lerp(_muzzle, 0.45)
		if colour.is_equal_approx(_coat) and absf(p.y) < 0.16: return colour
		var factor := 0.95 + 0.08 * clampf((p.y + 1.0) * 0.5, 0.0, 1.0)
		return _warm(colour, factor)


## The inside of a lathe ear is painted on the front-facing vertices; hand-painted, not a
## second thin part.
func _ear_paint(tip: float) -> Callable:
	return func(p: Vector3, colour: Color) -> Color:
		var t := clampf((p.y + 0.01) / maxf(0.001, tip), 0.0, 1.0)
		if p.x > 0.008 and t > 0.14 and t < 0.82: return _inner
		return _warm(colour, 0.95 + 0.07 * t) if colour.is_equal_approx(_coat) else colour


func _warm(colour: Color, factor: float) -> Color:
	# Keep shading neutral so the colours match the 2D palette.
	return colour.lightened(factor - 1.0) if factor > 1.0 else colour.darkened(1.0 - factor)


# --- Shared builders --------------------------------------------------------------------

## A surface of revolution about the local Y axis; rings are [y, rx, rz, colour]. A pole
## has rx = rz = 0. Equal neighbouring rings split colours crisply without adding triangles.
func _lathe(rings: Array, segments: int, xform := Transform3D.IDENTITY, paint := Callable(), start := 0.0, arc := TAU) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := []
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
			colours.append(paint.call(point, ring[3]) if paint.is_valid() else ring[3])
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
	_commit(vertices, normals, colours, indices, xform)


## A curved rabbit ear: an elliptical swept blade, wide across the front and thin in depth.
## The inner face is painted on the front vertices; a caller may pass a lighter inner colour.
func _ear_sweep(points: Array, widths: Array, depths: Array, sides: int, inner := Color(0, 0, 0, 0)) -> void:
	var inner_colour: Color = _inner if inner.a <= 0.0 else inner
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := []
	var indices := PackedInt32Array()
	var count := points.size()
	for i in count:
		var tangent: Vector3 = (points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := tangent.cross(Vector3.RIGHT)
		side = side.normalized() if side.length_squared() > 1e-8 else Vector3.BACK
		var up := side.cross(tangent).normalized()
		for s in sides:
			var a := TAU * s / sides
			var width: float = maxf(widths[i], 0.0001)
			var depth: float = maxf(depths[i], 0.0001)
			var normal := (side * cos(a) / width + up * sin(a) / depth).normalized()
			vertices.append(points[i] + side * cos(a) * widths[i] + up * sin(a) * depths[i])
			normals.append(normal)
			colours.append(inner_colour if sin(a) > -0.2 and i > 0 and i < count - 1 else _coat)
	var first_tangent: Vector3 = (points[1] - points[0]).normalized()
	var last_tangent: Vector3 = (points[count - 1] - points[count - 2]).normalized()
	var start_pole := vertices.size()
	vertices.append(points[0] - first_tangent * depths[0] * 0.8)
	normals.append(-first_tangent)
	colours.append(_coat)
	var end_pole := vertices.size()
	vertices.append(points[count - 1] + last_tangent * 0.002)
	normals.append(last_tangent)
	colours.append(_coat)
	for s in sides:
		var t := (s + 1) % sides
		_triangle(indices, vertices, normals, start_pole, t, s)
		for i in count - 1:
			_triangle(indices, vertices, normals, i * sides + s, i * sides + t, (i + 1) * sides + t)
			_triangle(indices, vertices, normals, i * sides + s, (i + 1) * sides + t, (i + 1) * sides + s)
		_triangle(indices, vertices, normals, end_pole, (count - 1) * sides + s, (count - 1) * sides + t)
	_commit(vertices, normals, colours, indices, Transform3D.IDENTITY)


## A short swept tube along `points` with a radius per point; the cat and dog tails.
func _sweep(points: Array, radii: Array, sides: int, colours: Array) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var painted := []
	var indices := PackedInt32Array()
	var count := points.size()
	for i in count:
		var tangent: Vector3 = (points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]).normalized()
		var reference := Vector3.UP if absf(tangent.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		var side := tangent.cross(reference).normalized()
		var up := side.cross(tangent).normalized()
		for s in sides:
			var a := TAU * s / sides
			var normal := side * cos(a) + up * sin(a)
			vertices.append(points[i] + normal * radii[i])
			normals.append(normal)
			painted.append(colours[clampi(i, 0, colours.size() - 1)])
	var first_tangent: Vector3 = (points[1] - points[0]).normalized()
	var last_tangent: Vector3 = (points[count - 1] - points[count - 2]).normalized()
	var start_pole := vertices.size()
	vertices.append(points[0] - first_tangent * radii[0] * 0.85)
	normals.append(-first_tangent)
	painted.append(colours[0])
	var end_pole := vertices.size()
	vertices.append(points[count - 1] + last_tangent * radii[count - 1] * 0.85)
	normals.append(last_tangent)
	painted.append(colours[clampi(count - 1, 0, colours.size() - 1)])
	for s in sides:
		var t := (s + 1) % sides
		_triangle(indices, vertices, normals, start_pole, t, s)
		for i in count - 1:
			_triangle(indices, vertices, normals, i * sides + s, i * sides + t, (i + 1) * sides + t)
			_triangle(indices, vertices, normals, i * sides + s, (i + 1) * sides + t, (i + 1) * sides + s)
		_triangle(indices, vertices, normals, end_pole, (count - 1) * sides + s, (count - 1) * sides + t)
	_commit(vertices, normals, painted, indices, Transform3D.IDENTITY)


func _ball(at: Vector3, size: Vector3, colour, segments: int, rings: int, basis := Basis.IDENTITY, paint := Callable()) -> void:
	_lathe(_plain(_ellipsoid(clampi(rings, 2, 6), 0.0, 0.5, 0.5, 0.5), colour), maxi(3, segments),
		Transform3D(Basis(basis.x * size.x, basis.y * size.y, basis.z * size.z), at), paint)


## A plain cuboid with flat faces and blunt ends, for far-LOD legs. Twelve triangles
## and no poles, so a leg really meets the ground instead of tapering to a spike.
func _box(at: Vector3, size: Vector3, colour, open_top := false, skip_side := Vector3.ZERO) -> void:
	var half := size * 0.5
	var faces := [
		[Vector3.RIGHT, [Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(1, -1, 1)]],
		[Vector3.LEFT, [Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)]],
		[Vector3.UP, [Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]],
		[Vector3.DOWN, [Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, -1, -1)]],
		[Vector3.BACK, [Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, -1, 1)]],
		[Vector3.FORWARD, [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1)]],
	]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := []
	var indices := PackedInt32Array()
	for face in faces:
		var normal: Vector3 = face[0]
		if open_top and normal == Vector3.UP: continue
		if skip_side != Vector3.ZERO and normal.is_equal_approx(skip_side): continue
		var start := vertices.size()
		for corner in face[1]:
			vertices.append(at + (corner as Vector3) * half)
			normals.append(normal)
			colours.append(colour)
		_triangle(indices, vertices, normals, start, start + 1, start + 2)
		_triangle(indices, vertices, normals, start, start + 2, start + 3)
	_commit(vertices, normals, colours, indices, Transform3D.IDENTITY)


## A flat painted dot lying on a surface; `size` is (in-plane height, thickness, width).
## `roll` turns the flat shape around its normal (the tabby M strokes).
func _disc(at: Vector3, normal: Vector3, size: Vector3, colour, segments: int, paint := Callable(), roll := 0.0) -> void:
	var y := normal.normalized()
	var x := Vector3.UP - y * Vector3.UP.dot(y)
	x = x.normalized() if x.length_squared() > 0.000001 else Vector3.RIGHT
	if roll != 0.0: x = Basis(y, roll) * x
	var z := x.cross(y)
	_lathe(_plain(_ellipsoid(2, 0.0, 0.5, 0.5, 0.5), colour), maxi(3, segments),
		Transform3D(Basis(x * size.x, y * size.y, z * size.z), at), paint)


func _tube(points: Array, radius: float, sides: int, colour) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := []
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
	for i in vertices.size(): colours.append(colour)
	var last := vertices.size() - 1
	for s in sides:
		var t := (s + 1) % sides
		_triangle(indices, vertices, normals, 0, 1 + t, 1 + s)
		for i in count - 1:
			_triangle(indices, vertices, normals, 1 + i * sides + s, 1 + i * sides + t, 1 + (i + 1) * sides + t)
			_triangle(indices, vertices, normals, 1 + i * sides + s, 1 + (i + 1) * sides + t, 1 + (i + 1) * sides + s)
		_triangle(indices, vertices, normals, last, 1 + (count - 1) * sides + s, 1 + (count - 1) * sides + t)
	_commit(vertices, normals, colours, indices, Transform3D.IDENTITY)


func _mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colours
	# The walk attribute ships only when it is complete; any mismatch
	# falls back to the exact legacy mesh (static safe fallback).
	if _walk_uv2 and _uv2.size() == _vertices.size():
		arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _commit(vertices: PackedVector3Array, normals: PackedVector3Array, colours: Array, indices: PackedInt32Array, xform: Transform3D) -> void:
	if indices.is_empty(): return
	var base := _vertices.size()
	var normal_basis := xform.basis.inverse().transposed()
	for point in vertices: _vertices.append(xform * point)
	for normal in normals: _normals.append((normal_basis * normal).normalized())
	for colour in colours: _colours.append(colour)
	if _walk_uv2:
		var tag := Vector2(float(_tag_code), 1.0 if _tag_code > 0 else 0.0)
		for point in vertices: _uv2.append(tag)
	for index in indices: _indices.append(base + index)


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

func _ellipsoid(divisions: int, cy: float, ry: float, rx: float, rz: float) -> Array:
	var rings: Array = []
	for k in divisions + 1:
		var theta := PI * k / divisions
		var s := 0.0 if k == 0 or k == divisions else sin(theta)
		rings.append([cy - ry * cos(theta), rx * s, rz * s])
	return rings


func _plain(profile: Array, colour) -> Array:
	var out: Array = []
	for ring in profile: out.append([ring[0], ring[1], ring[2], colour])
	return out


## Colours a profile by height: `bands` lists [from_y, colour] upwards. Each band edge
## gets a doubled ring at the interpolated radius, so the surface keeps its shape and the
## colours meet in a crisp line without extra paint geometry.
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


static func _surface_point(center: Vector3, radius: Vector3, y: float, z: float, lift: float) -> Vector3:
	var dy := (y - center.y) / radius.y
	var dz := z / radius.z
	var nx := sqrt(maxf(0.0, 1.0 - dy * dy - dz * dz))
	var normal := Vector3(nx / radius.x, dy / radius.y, dz / radius.z).normalized()
	return center + Vector3(nx * radius.x, y - center.y, z) + normal * lift


func _surface_normal(center: Vector3, radius: Vector3, y: float, z: float) -> Vector3:
	var dy := (y - center.y) / radius.y
	var dz := z / radius.z
	var nx := sqrt(maxf(0.0, 1.0 - dy * dy - dz * dz))
	return Vector3(nx / radius.x, dy / radius.y, dz / radius.z).normalized()


func _at(position: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, position)
