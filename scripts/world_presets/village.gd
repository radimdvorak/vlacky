extends RefCounted
## Vesnička: a ring street with a main street through the green middle, a lane with a farm, a railway loop with
## a station behind the village and a forest track over the rails and back.
const Plan := preload("res://scripts/world_presets/plan.gd")


static func plan(seed_value: int, variant := 0) -> Plan:
	var p := Plan.new(seed_value, variant)
	var rng := p.rng
	var middle := rng.randf_range(-100, -20)
	# The farm lane either continues the main street over a crossroads, or leaves the ring farther to the side.
	var crossroads := p.chance(0.4)
	var left := middle if crossroads else -360.0
	var right := 400.0 if crossroads else 330.0
	var lane := rng.randf_range(310, 380)
	var far := rng.randf_range(960, 1100)
	var top := rng.randf_range(-1290, -1210)
	# Ring street, the street between the green squares and the farm lane.
	p.streets = [p.road([Vector2(-430, -480), Vector2(640, -480), Vector2(640, 0), Vector2(-640, 0), Vector2(-640, -480)], 110, true),
		p.road([Vector2(middle, -480), Vector2(middle + rng.randf_range(-20, 20), -240), Vector2(middle, 0)], 200),
		p.road([Vector2(left, 0), Vector2(left, lane), Vector2(right, lane + rng.randf_range(-20, 30)), Vector2(right, 0)], 120)]
	# The forest track leaves over both sides of the railway and comes back from the meadows.
	p.tracks = [p.road([Vector2(320, -480), Vector2(320, -1080), Vector2(350, top), Vector2(660, top - 30), Vector2(far, top + rng.randf_range(20, 120)),
		Vector2(far - 60, -760), Vector2(far + 40, -480), Vector2(far - 40, -240), Vector2(640, -240)], 150)]
	p.rails = [p.rail_loop(Rect2(-600, -1050, 1180, 310), 150)]
	p.closed = [0]
	p.spurs = [{"rail": 0, "curve": p.siding(Vector2(90, -1050), Vector2(-400, -895), 250)}]
	var halt := rng.randf_range(-210, -150)
	p.stations = [{"at": p.at(halt, -630), "small": false}]
	p.place(p.roadside, "depot", [Vector2(-400, -895)], true)
	p.place(p.roadside, "fuel", [Vector2(-655, -240), Vector2(-655, -225), Vector2(-655, -255)], true)
	p.place(p.roadside, "parking", [0, 12, -12].map(func(shift): return Vector2((middle + right) * 0.5 + shift, 40)))
	# From the platform to the street.
	var way := halt + 175 * p.platform_side
	p.walkways = [p.road([Vector2(way, -520), Vector2(way, -690)])]
	p.place(p.plots, "playground", range(225, 340, 15).map(func(gap): return Vector2(middle - gap, -110)), true)
	p.place(p.plots, "garden", [Vector2(middle + 230, -110), Vector2(middle + 250, -110), Vector2(middle + 270, -110)], true)
	p.place(p.plots, "farm", [Vector2((left + right) * 0.5 + rng.randf_range(-90, 90), lane + 84), Vector2((left + right) * 0.5, lane + 90)], true)
	p.houses(Vector2(-500, -396), Vector2(135, 0), 3, ["cottage"])
	p.houses(Vector2(150, -396), Vector2(140, 0), 3)
	p.houses(Vector2(-520, -564), Vector2(130, 0), 1)
	p.houses(Vector2(160, -564), Vector2(0, 0), 1)
	p.houses(Vector2(440, -564), Vector2(120, 0), 1)
	p.houses(Vector2(middle + 440, -84), Vector2(130, 0), 1 if middle > -60 else 2)
	p.houses(Vector2(-245, 84), Vector2(-150, 0), 2 if crossroads else 1)
	p.houses(Vector2(right + 130, 84), Vector2.ZERO, 1)
	p.points(p.crossings, [Vector2(middle, -110), Vector2(middle, -370), Vector2(middle - 110, -480), Vector2(middle + 110, -480), Vector2(middle - 120, 0),
		Vector2(-470, 0), Vector2(440, 0), Vector2(left, 120), Vector2(right, 120), Vector2((left + right) * 0.5 + 120, lane), Vector2(200, -480), Vector2(408, -480), Vector2(640, -340)])
	p.points(p.lamps, [Vector2(-530, 60), Vector2(-160, 60), Vector2(-20, 60), Vector2(520, 60), Vector2(-430, -420), Vector2(-297, -420), Vector2(220, -420),
		Vector2(360, -420), Vector2(60, -540), Vector2(-300, -540), Vector2(left - 60, 200), Vector2(right + 60, 200), Vector2((left + right) * 0.5, lane - 60)])
	p.points(p.signs, [Vector2(middle, 0), Vector2(320, -480)])
	p.trains = [p.at(500, -740)]
	p.vehicle("car", -500, -467)
	p.vehicle("car", 480, 13)
	p.vehicle("car", 200, lane)
	p.vehicle("car", far, -500)
	p.vehicle("truck", 627, -350)
	for spot in [["person", -500, -510], ["person", 420, -40], ["dog", 380, -40], ["person", middle + 40, -260], ["cat", -240, 42], ["person", (left + right) * 0.5, lane + 40], ["rabbit", 230, lane + 55], ["person", 150, -440], ["deer", 715, -330]]:
		p.person(spot[0], spot[1], spot[2])
	p.country(seed_value, [Rect2(-800, -720, 1640, 1290), Rect2(-560, -1010, 1100, 240)], 1.0)
	p.grove((left + right) * 0.5 - 90, 200, 2, 1)
	p.grove((left + right) * 0.5 + 70, 210, 2, 1)
	if crossroads: p.grove(-420, 240, 3, 2)
	p.grove(-700, -640, 2, 2)
	p.grove(700, 60, 1, 4)
	p.field(-60, lane + 180, 6, 4)
	p.field(-460, lane + 170, 6, 4)
	p.view = p.box(-700, -760, 1400, 1160)
	return p
