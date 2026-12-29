extends RefCounted
## Městečko: two street plans. `cross` is a grid of four blocks with traffic lights in the middle; `blocks` is
## a longer town of five blocks with the traffic lights to one side. Both have a railway along the edge with
## a depot, two stations and a siding behind the warehouse, a bus terminal, and a muddy forest ring around everything.
const Plan := preload("res://scripts/world_presets/plan.gd")
## Between the axis of a street and the axis of the siding behind a warehouse that stands at that street.
const SIDING_BEHIND_STREET := 128.0


static func plan(seed_value: int, variant := 0) -> Plan:
	var p := Plan.new(seed_value, variant)
	# The warehouse stands between the street and its siding only on the side where nobody walks to the platform.
	p.turn_platform_right()
	if p.chance(0.5): _cross(p, seed_value)
	else: _blocks(p, seed_value)
	return p


## The loop, the depot, both stations and the warehouse with its siding above the street `north`.
static func _railway(p: Plan, north: float, halt: float, left: float, width: float) -> void:
	var rail := north - 240
	p.rails = [p.rail_loop(Rect2(left, rail - 300, width, 300), 145)]
	p.closed = [0]
	p.spurs = [{"rail": 0, "curve": p.siding(Vector2(left + 740, rail - 300), Vector2(left + 260, rail - 160), 240)},
		{"rail": 0, "curve": p.siding(Vector2(halt - 600, rail), Vector2(halt - 195, north - SIDING_BEHIND_STREET), 240)}]
	p.stations = [{"at": p.at(halt, north - 160), "small": false}, {"at": p.at(left + 440, rail - 390), "small": true}]
	p.place(p.roadside, "depot", [Vector2(left + 260, rail - 160)], true)
	p.place(p.roadside, "warehouse", [235, 230, 240, 225, 245].map(func(gap): return Vector2(halt - gap, north - 50)), true)
	p.walkways = [p.road([Vector2(halt + 175, north - 40), Vector2(halt + 175, rail + 30)])]
	p.trains = [p.at(halt + 60, rail), p.at(left + 160, rail - 300)]


static func _cross(p: Plan, seed_value: int) -> void:
	p.drawing = "cross"
	var rng := p.rng
	var w := rng.randf_range(570, 640)
	var h := rng.randf_range(465, 510)
	var mx := rng.randf_range(-60, 60)
	var my := rng.randf_range(-25, 25)
	# The playground and the garden take opposite blocks.
	var park := 1.0 if p.chance(0.5) else -1.0
	# The street to the bus terminal leaves the ring below or above the middle.
	var down := 1.0 if p.chance(0.5) else -1.0
	var terminal := my + down * rng.randf_range(220, 250)
	var out := rng.randf_range(1190, 1260) + w - 580
	var joint := w - 170
	p.streets = [p.road([Vector2(-330, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h), Vector2(-w, -h)], 100, true),
		p.road([Vector2(mx, -h), Vector2(mx, h)]),
		p.road([Vector2(-w, my), Vector2(w, my)]),
		p.road([Vector2(w, terminal), Vector2(w + 170, terminal)])]
	# Out of the town over the railway, around the terminal and the southern meadows, and back from the west.
	var back := my - 210 if p.chance(0.5) else my + 210
	p.tracks = [p.road([Vector2(joint, -h), Vector2(joint, -h - 580), Vector2(joint + 170, -h - 720), Vector2(out, -h - 600), Vector2(out + 40, -500), Vector2(out - 30, 100),
		Vector2(out + 20, 620), Vector2(700, h + 420), Vector2(150, h + 370), Vector2(-420, h + 450), Vector2(-960, h + 300), Vector2(-1040, 380 if back < my else 520), Vector2(-940, back), Vector2(-w, back)], 170)]
	var halt := rng.randf_range(-60, 0)
	_railway(p, -h, halt, -860, 1610 + w - 580)
	p.place(p.roadside, "fuel", [Vector2(mx + 285, h + 15), Vector2(mx + 300, h + 15), Vector2(mx + 270, h + 15)], true)
	var yard := my - (back - my) * 235.0 / 210.0
	p.place(p.roadside, "parking", [Vector2(-w - 30, yard), Vector2(-w - 30, yard - 15), Vector2(-w - 30, yard + 15)], true)
	p.place(p.stops, "bus_terminal", [Vector2(w + 170, terminal)], true)
	for side in [-1, 1]: p.place(p.stops, "bus_stop", [-280, -260, -300].map(func(x): return Vector2(x, side * (h - 30))), true)
	p.walkways.append(p.road([Vector2(w + 40, terminal + 150 * down), Vector2(w + 420, terminal + 150 * down), Vector2(w + 420, terminal + 40 * down)], 60))
	p.place(p.plots, "playground", range(225, 330, 15).map(func(gap): return Vector2(mx - park * gap, my + 110)), true)
	p.place(p.plots, "garden", range(210, 300, 15).map(func(gap): return Vector2(mx + park * gap, my - 110)), true)
	var gap := rng.randf_range(122, 138)
	p.row(my - 84 * park, -w + 130, mx - 110, gap)
	p.row(my + 84 * park, mx + 110, w - 130, gap, [], Plan.TOWN)
	p.row(-h + 84, -w + 140, mx - 110, gap, [-280], Plan.TOWN)
	p.row(-h + 84, mx + 110, w - 130, gap, [], Plan.TOWN)
	p.row(h - 84, mx + 110, w - 130, gap)
	p.row(h - 84, -w + 140, mx - 110, gap, [-280])
	p.row(h + 84, -w + 140, mx - 160, gap)
	p.row(-h - 84, halt + 255, joint - 90, gap)
	p.points(p.crossings, [Vector2(mx - 105, my), Vector2(mx + 105, my), Vector2(mx, my - 105), Vector2(mx, my + 105), Vector2(mx - 110, -h), Vector2(mx + 110, -h),
		Vector2(mx - 110, h), Vector2(mx + 110, h), Vector2(-w, my - 110), Vector2(-w, my + 110), Vector2(w, my - 110), Vector2(w, my + 110), Vector2(-430, my), Vector2(430, my), Vector2(w, terminal + 85 * down)])
	p.lamps_between(my - 60 * park, -w + 130, mx - 110, gap)
	p.lamps_between(my + 60 * park, mx + 110, w - 130, gap)
	p.lamps_between(-h + 60, mx + 110, w - 130, gap)
	p.lamps_between(h - 60, mx + 110, w - 130, gap)
	for y in [-h + 60, h - 60]: p.points(p.lamps, [Vector2(-380, y), Vector2(-180, y)])
	p.points(p.lamps, [Vector2(w + 60, my - down * 200), Vector2(w + 60, my - down * 60), Vector2(-w - 60, yard + 95)])
	p.points(p.lights, [Vector2(mx, my)])
	p.points(p.signs, [Vector2(mx, -h), Vector2(mx, h), Vector2(-w, my), Vector2(w, my)])
	p.vehicle("bus", -150, -h + 13)  # just before its stop
	p.vehicle("truck", 150, -h - 13)
	p.vehicle("car", -300, my + 13)
	p.vehicle("car", 300, my - 13)
	p.vehicle("car", mx + 13, 300)
	p.vehicle("car", w - 13, my - down * 300)
	p.vehicle("car", -200, h + 13)
	p.vehicle("truck", 300, h + 390)
	for spot in [["person", -400, my + 42], ["dog", -370, my + 42], ["person", mx + 42, 220], ["person", mx - 42, -220], ["person", 250, h - 42], ["cat", 380, my - 42],
			["person", -w + 42, -200], ["person", w - 42, 250], ["turtle", -350, h + 45], ["person", 200, -h + 42]]:
		p.person(spot[0], spot[1], spot[2])
	p.country(seed_value, [Rect2(-w - 160, -h - 240, w * 2 + 320, h * 2 + 380), Rect2(-840, -h - 520, w + 1000, 280), Rect2(w - 20, terminal - 200, 620, 400)], 1.0)
	p.grove(mx - 420, my - 235 * park, 3, 1)
	p.grove(mx + 160, my + 235 * park, 6, 1)
	p.grove(-w + 40, 180 * park, 1, 2)
	p.grove(-w - 80, -420, 1, 4)
	p.field(w + 240, -300 * down, 5, 5)
	p.field(-840, back - 200 if back < my else back + 90, 4, 4)
	p.view = p.box(-w - 100, -h - 280, w * 2 + 200, h * 2 + 300)


static func _blocks(p: Plan, seed_value: int) -> void:
	p.drawing = "blocks"
	var rng := p.rng
	var w := rng.randf_range(740, 790)
	var h := rng.randf_range(465, 500)
	var mx := rng.randf_range(-280, -255)  # the long street with the traffic lights
	var tx := rng.randf_range(255, 285)  # the short street
	var my := rng.randf_range(-25, 25)
	# The short street leads down or up from the street in the middle.
	var short := 1.0 if p.chance(0.5) else -1.0
	var terminal := rng.randf_range(-510, -480)
	var out := rng.randf_range(1350, 1420)
	var joint := w - 170
	p.streets = [p.road([Vector2(-480, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h), Vector2(-w, -h)], 100, true),
		p.road([Vector2(mx, -h), Vector2(mx, h)]),
		p.road([Vector2(-w, my), Vector2(w, my)]),
		p.road([Vector2(tx, my), Vector2(tx, short * h)]),
		p.road([Vector2(terminal, h), Vector2(terminal, h + 170)])]
	# The forest track always goes the long way round the town; which side it comes back on is seeded.
	var back := my - 210 if p.chance(0.5) else my + 210
	p.tracks = [p.road([Vector2(joint, -h), Vector2(joint, -h - 580), Vector2(joint + 170, -h - 720), Vector2(out, -h - 600), Vector2(out + 40, -500), Vector2(out - 30, 100), Vector2(out + 20, 620),
		Vector2(700, h + 420), Vector2(150, h + 480), Vector2(-420, h + 640), Vector2(-1060, h + 480), Vector2(-1190, 380 if back < my else 520), Vector2(-1090, back), Vector2(-w, back)], 170)]
	var halt := rng.randf_range(100, 130)
	_railway(p, -h, halt, -720, 1660)
	p.place(p.roadside, "fuel", [0, 15, -15].map(func(shift): return Vector2((tx + w) * 0.5 - 10 + shift, h + 15)), true)
	# The parking stands on the west side opposite the forest track's way back, clear of its lane.
	var park := -1.0 if back > my else 1.0
	p.place(p.roadside, "parking", [235, 220, 250].map(func(y): return Vector2(-w - 30, my + park * y)), true)
	p.place(p.stops, "bus_terminal", [Vector2(terminal, h + 170)], true)
	p.place(p.stops, "bus_stop", [0, 20, -20].map(func(shift): return Vector2(-500 + shift, -h + 30)), true)
	p.place(p.stops, "bus_stop", [0, 20, -20].map(func(shift): return Vector2(shift, h - 30)), true)
	p.walkways.append(p.road([Vector2(terminal + 150, h + 40), Vector2(terminal + 150, h + 420), Vector2(terminal + 40, h + 420)], 60))
	# The park lies between the two streets, the garden in the block beside or above it.
	p.place(p.plots, "playground", [0, 10, -10, 20, -20].map(func(shift): return Vector2((mx + tx) * 0.5 + shift, my + 110 * short)), true)
	p.place(p.plots, "garden", [0, 15, -15, 30, -30].map(func(shift): return Vector2((mx - w) * 0.5 + shift, my - 110 * short)), true)
	var gap := rng.randf_range(122, 138)
	p.row(my + 84 * short, -w + 130, mx - 110, gap)
	p.row(my + 84 * short, tx + 110, w - 130, gap, [], Plan.TOWN)
	p.row(my - 84 * short, mx + 110, w - 130, gap, [tx], Plan.TOWN)
	p.row(-h + 84, -w + 140, mx - 110, gap, [-500], Plan.TOWN)
	p.row(-h + 84, mx + 110, w - 130, gap, [tx], Plan.TOWN)
	p.row(h - 84, -w + 140, mx - 110, gap)
	p.row(h - 84, mx + 110, w - 130, gap, [0, tx])
	p.row(h + 84, mx + 60, tx - 60, gap)
	p.row(-h - 84, halt + 255, joint - 90, gap)
	p.points(p.crossings, [Vector2(mx - 105, my), Vector2(mx + 105, my), Vector2(mx, my - 105), Vector2(mx, my + 105), Vector2(mx - 110, -h), Vector2(mx + 110, -h), Vector2(mx - 110, h), Vector2(mx + 110, h),
		Vector2(tx - 105, my), Vector2(tx + 105, my), Vector2(tx, my + 105 * short), Vector2(tx - 105, short * h), Vector2(tx + 105, short * h), Vector2(-w, my - 110), Vector2(-w, my + 110), Vector2(w, my - 110), Vector2(w, my + 110),
		Vector2(terminal + 85, h), Vector2(terminal - 85, h), Vector2(joint - 88, -h)])
	p.lamps_between(my + 60 * short, -w + 130, mx - 110, gap)
	p.lamps_between(my + 60 * short, tx + 110, w - 130, gap)
	p.lamps_between(my - 60 * short, mx + 110, w - 130, gap, [tx])
	p.lamps_between(-h + 60, mx + 110, w - 130, gap, [tx])
	p.lamps_between(h - 60, mx + 110, w - 130, gap, [0, tx])
	p.points(p.lamps, [Vector2(terminal + 60, h + 90), Vector2(-w - 60, my + 330), Vector2(w + 60, my + 200), Vector2(w + 60, my - 200)])
	p.points(p.lights, [Vector2(mx, my)])
	p.points(p.signs, [Vector2(tx, my), Vector2(tx, short * h), Vector2(mx, -h), Vector2(mx, h), Vector2(-w, my)])
	p.vehicle("bus", -370, -h + 13)  # just before its stop
	p.vehicle("truck", 180, -h - 13)
	p.vehicle("car", -500, my + 13)
	p.vehicle("car", 480, my - 13)
	p.vehicle("car", mx + 13, 300)
	p.vehicle("car", w - 13, -250)
	p.vehicle("car", 100, h + 13)
	p.vehicle("truck", (joint + 170 + out) * 0.5, -h - 660)
	for spot in [["person", -620, my + 42], ["dog", -590, my + 42], ["person", mx + 42, 220], ["person", mx - 42, -220], ["person", 400, h - 42], ["cat", 480, my - 42],
			["person", -w + 42, -200], ["person", w - 42, 250], ["turtle", -80, h + 45], ["person", 160, -h + 42]]:
		p.person(spot[0], spot[1], spot[2])
	p.country(seed_value, [Rect2(-w - 160, -h - 240, w * 2 + 320, h * 2 + 380), Rect2(-700, -h - 520, w + 1000, 280), Rect2(terminal - 200, h - 20, 420, 560)], 1.0)
	p.grove(-w + 90, my + 235 * short, 5, 1)
	p.grove(tx + 90, my + 235 * short, 5, 1)
	p.grove(mx + 120, my - 235 * short, 7, 1)
	p.grove(-w - 80, -420, 1, 3)
	p.field(w + 170, 120, 5, 6)
	p.field(60, h + 190, 7, 3)
	p.view = p.box(-w - 80, -h - 280, w * 2 + 160, h * 2 + 340)
