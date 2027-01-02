extends RefCounted
## Vesnička: two street plans. `ring` is a ring street with a main street through its green middle and a farm lane;
## `green` is a village green with a long lane wound around the fields beside it. Both have a railway loop with
## a station and a depot, and a forest track over the rails and back.
const Plan := preload("res://scripts/world_presets/plan.gd")


static func plan(seed_value: int, variant := 0) -> Plan:
	var p := Plan.new(seed_value, variant)
	if p.chance(0.5): _ring(p, seed_value)
	else: _green(p, seed_value)
	return p


static func _ring(p: Plan, seed_value: int) -> void:
	p.drawing = "ring"
	var rng := p.rng
	var west := rng.randf_range(-700, -640)
	var east := rng.randf_range(640, 700)
	var north := rng.randf_range(-510, -470)
	# The playground takes the wider half, the garden the other one.
	var green := -1.0 if p.chance(0.5) else 1.0
	var middle := -green * rng.randf_range(30, 110)
	# The farm lane either continues the main street over a crossroads, or leaves the ring farther to the side.
	var crossroads := p.chance(0.4)
	var left := middle if crossroads else rng.randf_range(-400, -340)
	var right := middle + rng.randf_range(420, 470) if crossroads else rng.randf_range(300, 360)
	var lane := rng.randf_range(300, 390)
	# The forest track comes back round the railway either from the east or, the long way, from the west.
	var round_west := p.chance(0.5)
	var home := east if not round_west else west
	var turn := signf(home)
	var ford := rng.randf_range(290, 350)
	var far := absf(home) + rng.randf_range(330, 470)
	var rail := north - rng.randf_range(255, 280)
	var top := rail - rng.randf_range(470, 540)
	p.streets = [p.road([Vector2(-430, north), Vector2(east, north), Vector2(east, 0), Vector2(west, 0), Vector2(west, north)], 110, true),
		p.road([Vector2(middle, north), Vector2(middle + rng.randf_range(-20, 20), north * 0.5), Vector2(middle, 0)], 200),
		p.road([Vector2(left, 0), Vector2(left, lane), Vector2(right, lane + rng.randf_range(-20, 30)), Vector2(right, 0)], 120)]
	var way_home: Array = [Vector2(turn * far, top + rng.randf_range(20, 120)), Vector2(turn * (far - 60), -760), Vector2(turn * (far + 40), north), Vector2(turn * (far - 40), -240), Vector2(home, -240)]
	p.tracks = [p.road([Vector2(ford, north), Vector2(ford, top + 170), Vector2(ford + 30 * turn, top), Vector2(turn * 640, top - 30)] + way_home, 150)]
	p.rails = [p.rail_loop(Rect2(-rng.randf_range(590, 680), rail - 310, 1240, 310), 150)]
	p.closed = [0]
	p.spurs = [{"rail": 0, "curve": p.siding(Vector2(90, rail - 310), Vector2(-400, rail - 155), 250)}]
	var halt := rng.randf_range(-210, -150)
	p.stations = [{"at": p.at(halt, rail + 110), "small": false}]
	p.place(p.roadside, "depot", [Vector2(-400, rail - 155)], true)
	var station_side := -turn * (absf(west if round_west == false else east) + 15)
	p.place(p.roadside, "fuel", [Vector2(station_side, -240), Vector2(station_side, -225), Vector2(station_side, -255)], true)
	p.place(p.roadside, "parking", [0, 12, -12].map(func(shift): return Vector2((middle + right) * 0.5 + shift, 40)))
	# From the platform to the street.
	var way := halt + 175 * p.platform_side
	p.walkways = [p.road([Vector2(way, north - 40), Vector2(way, rail + 50)])]
	p.place(p.plots, "playground", range(225, 350, 15).map(func(gap): return Vector2(middle + green * gap, -110)), true)
	p.place(p.plots, "garden", range(205, 290, 15).map(func(gap): return Vector2(middle - green * gap, -110)), true)
	p.place(p.plots, "farm", [Vector2((left + right) * 0.5 + rng.randf_range(-90, 90), lane + 84), Vector2((left + right) * 0.5, lane + 90)], true)
	var gap := rng.randf_range(125, 145)
	p.row(north + 84, west + 130, middle - 110, gap, [], ["cottage"] if p.chance(0.5) else Plan.HOUSES)
	p.row(north + 84, middle + 110, east - 130, gap)
	p.row(north - 84, west + 130, east - 130, 135, [way, halt - 90, halt, halt + 90, ford, middle])
	p.houses(Vector2(east - 130, -84), Vector2.ZERO, 1)
	p.houses(Vector2(west + 130, -84), Vector2.ZERO, 1)
	p.row(84, west + 130, left - 110, 140)
	if not crossroads: p.houses(Vector2(left + 115, 84), Vector2.ZERO, 1)
	p.houses(Vector2(right + 120, 84), Vector2.ZERO, 1)
	p.points(p.crossings, [Vector2(middle, -120), Vector2(middle, north + 110), Vector2(middle - 110, north), Vector2(middle + 110, north), Vector2(middle - 120, 0),
		Vector2(west + 170, 0), Vector2(right + 110, 0), Vector2(left, 120), Vector2(right, 120), Vector2((left + right) * 0.5 + 110, lane), Vector2(ford + 88, north), Vector2(home, -135), Vector2(home, -345)])
	p.lamps_between(north + 60, west + 130, middle - 110, gap)
	p.lamps_between(north + 60, middle + 110, east - 130, gap)
	p.points(p.lamps, [Vector2(west + 110, 60), Vector2(-160, 60), Vector2(-20, 60), Vector2(east - 120, 60), Vector2(60, north - 60), Vector2(-300, north - 60),
		Vector2(left - 60, 200), Vector2(right + 60, 200), Vector2((left + right) * 0.5, lane - 60), Vector2(-turn * 40 + home, -60)])
	p.points(p.signs, [Vector2(middle, 0), Vector2(ford, north)])
	p.trains = [p.at(480, rail)]
	p.vehicle("car", west + 150, north + 13)
	p.vehicle("car", 480, 13)
	p.vehicle("car", (left + right) * 0.5, lane)
	p.vehicle("car", turn * far, -500)
	p.vehicle("truck", -turn * 13 + home, -330)
	for spot in [["person", west + 140, north - 42], ["person", east - 200, -40], ["dog", east - 240, -40], ["person", middle + 40, -240], ["cat", -240, 42], ["person", (left + right) * 0.5, lane + 42],
			["rabbit", (left + right) * 0.5 + 80, lane + 50], ["person", 160, north + 42], ["deer", home + turn * 70, -340]]:
		p.person(spot[0], spot[1], spot[2])
	p.country(seed_value, [Rect2(west - 160, north - 240, east - west + 320, lane - north + 460), Rect2(-560, rail - 270, 1100, 240)], 1.0)
	p.grove((left + right) * 0.5 - 90, 200, 2, 1)
	p.grove((left + right) * 0.5 + 70, 210, 2, 1)
	if crossroads: p.grove(-420, 240, 3, 2)
	p.grove(-turn * 730, -640, 2, 2)
	p.grove(700, 60, 1, 4)
	p.field(-60, lane + 180, 6, 4)
	p.field(-460, lane + 170, 6, 4)
	# At the quiet corner outside the ring, beside its footpath and out of the street lamps' light (light pollution
	# does not suit an observatory). All spots are in that corner; with none of them free the next variant is built.
	p.place(p.plots, "observatory", [Vector2(west - 10, 90), Vector2(west, 95), Vector2(west - 15, 105), Vector2(west + 10, 90)])
	p.view = p.box(west - 60, rail - 20, east - west + 120, lane - rail + 60)


static func _green(p: Plan, seed_value: int) -> void:
	p.drawing = "green"
	var rng := p.rng
	var west := rng.randf_range(-760, -710)
	var north := rng.randf_range(-510, -475)
	var bend := rng.randf_range(-250, -230)  # where the lane leaves the green
	var east := rng.randf_range(800, 880)
	var south := rng.randf_range(290, 350)
	var back := rng.randf_range(-430, -390)  # where the lane comes back to the green
	var ford := east - rng.randf_range(150, 180)
	var leave := rng.randf_range(-390, -340)
	var rail := bend - rng.randf_range(345, 370)
	var top := rail - rng.randf_range(490, 540)
	# The street round the green, and the lane that winds round the fields.
	p.streets = [p.road([Vector2(-500, 0), Vector2(west, 0), Vector2(west, north), Vector2(-100, north), Vector2(-100, 0)], 110, true),
		p.road([Vector2(-100, bend), Vector2(east, bend)] + ([Vector2(east, 20), Vector2(east + 70, south * 0.6)] if p.chance(0.5) else []) + [Vector2(east, south), Vector2(back, south)] + [Vector2(back, 0)], 120)]
	# A short cut between the two arms of the lane.
	var cut := rng.randf_range(335, 365)
	p.streets.append(p.road([Vector2(cut, bend), Vector2(cut + rng.randf_range(-30, 30), 40), Vector2(cut, south)], 200))
	p.tracks = [p.road([Vector2(leave, north), Vector2(leave - 20, top + 150), Vector2(-140, top), Vector2(ford - 260, top - 50), Vector2(ford, top + 20), Vector2(ford, bend)], 160)]
	p.rails = [p.rail_loop(Rect2(-60, rail - 310, 1300, 310), 150)]
	p.closed = [0]
	p.spurs = [{"rail": 0, "curve": p.siding(Vector2(ford + 90, rail - 310), Vector2(ford + 400, rail - 155), 180)}]
	var halt := rng.randf_range(210, 280)
	p.stations = [{"at": p.at(halt, rail + 110), "small": false}]
	p.place(p.roadside, "depot", [Vector2(ford + 400, rail - 155)], true)
	p.place(p.roadside, "fuel", [Vector2(west - 15, -240), Vector2(west - 15, -225), Vector2(west - 15, -255)], true)
	p.place(p.roadside, "parking", [0, 15, -15].map(func(shift): return Vector2(-60 + shift, south + 40)))
	var way := halt + 175 * p.platform_side
	p.walkways = [p.road([Vector2(way, bend - 40), Vector2(way, rail + 50)])]
	p.place(p.plots, "playground", [0, 15, -15, 30, -30, 45, -45].map(func(shift): return Vector2((west - 100) * 0.5 + shift, -110)), true)
	p.place(p.plots, "garden", [0, 8, -8, 16, -16, 24, -24].map(func(shift): return Vector2((cut - 100) * 0.5 + shift, bend + 110)), true)
	p.place(p.plots, "farm", [Vector2(rng.randf_range(420, 560), south + 84), Vector2(480, south + 90)], true)
	var gap := rng.randf_range(125, 145)
	p.row(north + 84, west + 120, -220, gap, [], ["cottage"] if p.chance(0.5) else Plan.HOUSES)
	p.row(north - 84, west + 120, -220, 130, [leave])
	p.row(84, west + 120, -220, 130, [back])
	p.row(bend + 84, cut + 110, east - 130, 135)
	p.row(south - 84, back + 120, cut - 110, 145)
	p.row(south - 84, cut + 110, east - 140, 145)
	p.points(p.crossings, [Vector2(leave - 100, north), Vector2(leave + 95, north), Vector2(-100, bend + 105), Vector2(back - 95, 0), Vector2(back + 95, 0), Vector2(20, bend), Vector2(cut - 95, bend), Vector2(cut + 110, bend),
		Vector2(ford + 78, bend), Vector2(back, 130), Vector2(80, south), Vector2(cut + 100, south), Vector2(cut, 80), Vector2(east, bend + 130), Vector2(west, -120)])
	p.lamps_between(north + 60, west + 120, -220, gap)
	p.lamps_between(bend + 60, cut + 110, east - 130, 135)
	p.lamps_between(south - 60, back + 120, cut - 110, 145)
	p.lamps_between(south - 60, cut + 110, east - 140, 145)
	p.points(p.lamps, [Vector2(west + 180, 60), Vector2(-40, -60), Vector2(back - 60, 180)])
	p.points(p.signs, [Vector2(-100, bend), Vector2(back, 0), Vector2(ford, bend)])
	p.trains = [p.at(900, rail)]
	p.vehicle("car", west + 150, north + 13)
	p.vehicle("car", 60, bend + 13)
	p.vehicle("car", 0, south - 13)
	p.vehicle("car", 0, top - 20)
	p.vehicle("truck", 480, south + 13)
	for spot in [["person", west + 130, north - 42], ["person", west + 180, -42], ["dog", west + 220, -42], ["person", -58, -120], ["cat", back + 150, south - 42], ["person", 480, bend + 42],
			["person", 150, south + 42], ["rabbit", 190, south + 50], ["person", cut + 42, 60], ["deer", east + 48, -60]]:
		p.person(spot[0], spot[1], spot[2])
	p.country(seed_value, [Rect2(west - 160, north - 200, 900, south - north + 400), Rect2(-200, rail - 20, east + 340, south - rail + 240), Rect2(0, rail - 270, 1180, 240)], 1.0)
	p.grove(-60, 60, 3, 2)
	p.grove(cut + 220, 40, 4, 1)
	p.grove(west - 90, 40, 1, 3)
	p.grove(-250, north - 190, 2, 2)
	p.field(-250, south + 170, 7, 4)
	p.field(120, south + 170, 5, 4)
	p.field(west + 40, 230, 5, 4)
	# On the quiet meadow north of the lane, beside the footpath of the green's street and out of the street lamps'
	# light (light pollution does not suit an observatory). The last spot is farther along the meadow, still short of
	# the lamps of the lane; with none of them free the next variant is built.
	p.place(p.plots, "observatory", [Vector2(17, -165), Vector2(17, -185), Vector2(20, -140), Vector2(25, -115),
		Vector2(330, -115)].map(func(shift): return Vector2(0, bend) + shift))
	p.view = p.box(west - 40, rail - 20, east - west + 100, south - rail + 60)
