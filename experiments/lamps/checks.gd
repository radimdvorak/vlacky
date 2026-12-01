extends SceneTree
const Layout := preload("res://experiments/lamps/layout.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	var curve := Curve2D.new()
	curve.add_point(Vector2.ZERO)
	curve.add_point(Vector2(600, 0))
	var forward := Layout.row(curve, 30, 600, 1)
	_check(forward.size() == 5 and forward[0].offset == 30 and forward[-1].offset == 510, "Regular intervals along the road")
	_check(Layout.row(curve, 100, 100, 1).size() == 1, "Tap-sized stroke previews one lamp")
	var back := Layout.row(curve, 550, 0, 1)
	_check(back[0].offset == 550 and back[1].offset == 430, "Reverse stroke stays anchored at its start")
	_check(Layout.row(curve, 550, 100, 1)[0].position == back[0].position, "Extending the stroke never shifts the first lamp")
	var opposite := Layout.row(curve, 30, 600, -1)
	_check(forward[0].position.distance_to(opposite[0].position) == 72, "Side selection keeps both rows off the road")
	var bend := Curve2D.new()
	for i in 33: bend.add_point(Vector2.from_angle(PI * i / 32) * 150)
	var row := Layout.row(bend, 20, bend.get_baked_length() - 20, 1)
	_check(row.size() == 4 and is_equal_approx(row[2].offset - row[1].offset, Layout.SPACING), "Bend intervals use arc length instead of a chord")
	_check(row[0].outward.is_normalized() and row[-1].outward.is_normalized(), "Bend normals preserve the lateral offset")
	_check(Layout.choose(forward, 0).is_empty() and Layout.choose(forward, 3).size() == 3, "Fixture variants keep the requested counts")
	print("Lamp layout: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
