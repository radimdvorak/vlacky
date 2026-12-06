extends RefCounted
## Stavitelný sněhulák ve 3D: tři sdílené sítě podle ročního období. Stojící sněhulák je sdílený model
## z `ChristmasModels.snowman()`; na jaře a na podzimu je to loužička s spadlým kloboukem a mrkví, v létě
## zůstanou jen klobouk a mrkev na trávě. Každá síť je jedna mesh s barvami vrcholů, žádné samostatné uzly.

const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const SIDES := 8
const WATER := Color("9dbfcc")
const WATER_LIGHT := Color("e4f1f5")
const HAT := Color("2d3440")
const RIBBON := Color("c94a3e")
const CARROT := Color("e8833a")
const LEAF := Color("5f8f4e")

static var _melt: ArrayMesh
static var _remains: ArrayMesh


## The standing snowman in winter: the shared Christmas model, so both kinds draw one mesh.
static func standing() -> ArrayMesh:
	return ChristmasModels.snowman()


## Spring and autumn: the puddle with the fallen hat and carrot.
static func melt() -> ArrayMesh:
	if _melt != null: return _melt
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fan(st, Vector3(0, 0.002, 0), Vector3.RIGHT, Vector3.BACK, Vector2(0.26, 0.2), WATER)
	_fan(st, Vector3(-0.07, 0.004, 0.02), Vector3.RIGHT, Vector3.BACK, Vector2(0.1, 0.06), WATER_LIGHT)
	_remains_into(st)
	return _finish(st, true)


## Summer: the hat and carrot alone on the grass, so the place of the snowman stays visible.
static func remains() -> ArrayMesh:
	if _remains != null: return _remains
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_remains_into(st)
	return _finish(st, false)


static func _finish(st: SurfaceTool, is_melt: bool) -> ArrayMesh:
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, ChristmasModels.painted())
	if is_melt: _melt = mesh
	else: _remains = mesh
	return mesh


## The hat lies on its side (crown along x, brim standing in the yz plane), a carrot with two leaves beside it.
static func _remains_into(st: SurfaceTool) -> void:
	# The brim lies in the yz plane at the foot of the crown; the crown rises along x from it.
	var brim := Vector3(0.02, 0.07, 0.04)
	_fan(st, brim, Vector3.BACK, Vector3.UP, Vector2(0.07, 0.07), HAT)
	_tube(st, brim, brim + Vector3(0.09, 0, 0), 0.035, HAT)
	_tube(st, brim, brim + Vector3(0.012, 0, 0), 0.0365, RIBBON)
	var base := Vector3(-0.08, 0.018, 0.14)
	_cone(st, base, base + Vector3(-0.16, 0.0, 0.03), 0.032, CARROT)
	_cone(st, base + Vector3(-0.15, 0.0, 0.025), base + Vector3(-0.23, 0.05, 0.02), 0.014, LEAF)
	_cone(st, base + Vector3(-0.15, 0.0, 0.025), base + Vector3(-0.22, -0.03, 0.04), 0.014, LEAF)


## A flat ellipse on the plane of `u` and `v` (unit vectors), with `radius.x` along u and `radius.y` along v.
static func _fan(st: SurfaceTool, centre: Vector3, u: Vector3, v: Vector3, radius: Vector2, color: Color) -> void:
	var previous := centre + u * radius.x
	for i in range(1, SIDES * 2 + 1):
		var angle := i * TAU / (SIDES * 2)
		var point := centre + u * cos(angle) * radius.x + v * sin(angle) * radius.y
		_tri(st, centre, previous, point, color)
		previous = point


static func _tube(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP).normalized()
	if u.length() < 0.5: u = axis.cross(Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var previous_a := a + u * radius
	var previous_b := b + u * radius
	for i in range(1, SIDES + 1):
		var angle := i * TAU / SIDES
		var offset := (u * cos(angle) + v * sin(angle)) * radius
		var point_a := a + offset
		var point_b := b + offset
		_quad(st, previous_a, previous_b, point_b, point_a, color)
		_tri(st, a, previous_a, point_a, color)
		_tri(st, b, point_b, previous_b, color)
		previous_a = point_a
		previous_b = point_b


static func _cone(st: SurfaceTool, base: Vector3, tip: Vector3, radius: float, color: Color) -> void:
	var axis := (tip - base).normalized()
	var u := axis.cross(Vector3.UP).normalized()
	if u.length() < 0.5: u = axis.cross(Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var previous := base + u * radius
	for i in range(1, SIDES + 1):
		var angle := i * TAU / SIDES
		var point := base + (u * cos(angle) + v * sin(angle)) * radius
		_tri(st, previous, point, tip, color)
		_tri(st, base, point, previous, color)
		previous = point


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(st, a, b, c, color)
	_tri(st, a, c, d, color)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
