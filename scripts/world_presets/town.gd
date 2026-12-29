extends RefCounted
## Městečko: a grid of four blocks with traffic lights in the middle, a railway with a siding, a warehouse and two
## stations along its edge, a bus terminal, and a muddy forest ring around everything.
const Plan := preload("res://scripts/world_presets/plan.gd")
const W := 580.0
const H := 480.0


static func plan(seed_value: int, variant := 0) -> Plan:
	var p := Plan.new(seed_value, variant)
	var rng := p.rng
	var mx := rng.randf_range(-60, 60)
	var my := rng.randf_range(-30, 30)
	var terminal := rng.randf_range(210, 270)  # where the street to the bus terminal leaves the ring
	var out := rng.randf_range(1190, 1260)
	# The ring, the two streets that cross in the middle, and the short street to the terminal.
	p.streets = [p.road([Vector2(-330, -H), Vector2(W, -H), Vector2(W, H), Vector2(-W, H), Vector2(-W, -H)], 100, true),
		p.road([Vector2(mx, -H), Vector2(mx, H)]),
		p.road([Vector2(-W, my), Vector2(W, my)]),
		p.road([Vector2(W, terminal), Vector2(W + 170, terminal)])]
	# Out of the town over the railway, around the terminal and the southern meadows, and back from the west.
	p.tracks = [p.road([Vector2(W - 170, -H), Vector2(W - 170, -1060), Vector2(W, -1200), Vector2(out, -1080), Vector2(out + 40, -500), Vector2(out - 30, 100),
		Vector2(out + 20, 620), Vector2(700, 900), Vector2(150, 850), Vector2(-420, 930), Vector2(-960, 780), Vector2(-1000, 380), Vector2(-900, my - 210), Vector2(-W, my - 210)], 170)]
	p.rails = [p.rail_loop(Rect2(-860, -1020, 1610, 300), 145)]
	p.closed = [0]
	p.spurs = [{"rail": 0, "curve": p.siding(Vector2(-120, -1020), Vector2(-600, -880), 240)}]
	var halt := rng.randf_range(-60, 0)
	p.stations = [{"at": p.at(halt, -640), "small": false}, {"at": p.at(-420, -1110), "small": true}]
	p.place(p.roadside, "depot", [Vector2(-600, -880)], true)
	p.place(p.roadside, "warehouse", [235, 220, 250, 205, 265].map(func(gap): return Vector2(halt - gap * p.platform_side, -530)), true)
	p.place(p.roadside, "fuel", [Vector2(mx + 285, H + 15), Vector2(mx + 300, H + 15), Vector2(mx + 270, H + 15)], true)
	p.place(p.roadside, "parking", [Vector2(-W - 30, my + 235), Vector2(-W - 30, my + 220), Vector2(-W - 30, my + 250)], true)
	p.place(p.stops, "bus_terminal", [Vector2(W + 170, terminal)], true)
	p.place(p.stops, "bus_stop", [Vector2(-280, -H + 30), Vector2(-260, -H + 30), Vector2(-300, -H + 30)], true)
	p.place(p.stops, "bus_stop", [Vector2(-280, H - 30), Vector2(-260, H - 30), Vector2(-300, H - 30)], true)
	# From the street to the platform.
	var way := halt + 175 * p.platform_side
	p.walkways = [p.road([Vector2(way, -H - 40), Vector2(way, -690)]),
		p.road([Vector2(W + 40, terminal + 150), Vector2(W + 420, terminal + 150), Vector2(W + 420, terminal + 40)], 60)]
	# A park, a garden and rows of houses in the four blocks.
	p.place(p.plots, "playground", range(225, 330, 15).map(func(gap): return Vector2(mx - gap, my + 110)), true)
	p.place(p.plots, "garden", range(210, 300, 15).map(func(gap): return Vector2(mx + gap, my - 110)))
	p.houses(Vector2(mx - 110, my - 84), Vector2(-130, 0), 3)
	p.houses(Vector2(-440, -H + 84), Vector2(130, 0), 1, Plan.TOWN)
	p.houses(Vector2(mx - 110, -H + 84), Vector2(0, 0), 1, Plan.TOWN)
	p.houses(Vector2(mx + 110, -H + 84), Vector2(125, 0), 3, Plan.TOWN)
	p.houses(Vector2(mx + 110, my + 84), Vector2(125, 0), 3, Plan.TOWN)
	p.houses(Vector2(mx + 110, H - 84), Vector2(125, 0), 3)
	p.houses(Vector2(mx - 110, H - 84), Vector2(0, 0), 1)
	p.houses(Vector2(-430, H - 84), Vector2(0, 0), 1)
	p.houses(Vector2(-440, H + 84), Vector2(130, 0), 3)
	p.points(p.crossings, [Vector2(mx - 105, my), Vector2(mx + 105, my), Vector2(mx, my - 105), Vector2(mx, my + 105), Vector2(mx - 110, -H), Vector2(mx + 110, -H),
		Vector2(mx - 110, H), Vector2(mx + 110, H), Vector2(-W, my - 110), Vector2(-W, my + 110), Vector2(W, my - 110), Vector2(W, my + 100), Vector2(-430, my), Vector2(430, my), Vector2(W, terminal + 85)])
	for x in [mx - 175, mx - 305, 480]: p.points(p.lamps, [Vector2(x, my - 60)])
	for x in [mx + 172, mx + 297, -480]: p.points(p.lamps, [Vector2(x, my + 60)])
	for x in [mx + 172, mx + 297, -380, -180]: p.points(p.lamps, [Vector2(x, -H + 60), Vector2(x, H - 60)])
	p.points(p.lamps, [Vector2(W + 60, -200), Vector2(W + 60, -60), Vector2(-W - 60, 330)])
	p.points(p.lights, [Vector2(mx, my)])
	p.points(p.signs, [Vector2(mx, -H), Vector2(mx, H), Vector2(-W, my), Vector2(W, my)])
	p.trains = [p.at(500, -720), p.at(-700, -1020)]
	p.vehicle("bus", -480, -H + 13)
	p.vehicle("truck", 150, -H - 13)
	p.vehicle("car", -300, my + 13)
	p.vehicle("car", 300, my - 13)
	p.vehicle("car", mx + 13, 300)
	p.vehicle("car", W - 13, -250)
	p.vehicle("car", -200, H + 13)
	p.vehicle("truck", 300, 880)
	for spot in [["person", -400, my + 42], ["dog", -370, my + 42], ["person", mx + 42, 220], ["person", mx - 42, -220], ["person", 250, H - 42], ["cat", 380, my - 42],
			["person", -W + 42, -200], ["person", W - 42, 250], ["turtle", -350, H + 45], ["person", 200, -H + 42]]:
		p.person(spot[0], spot[1], spot[2])
	p.country(seed_value, [Rect2(-740, -720, 1480, 1340), Rect2(-840, -1000, 1580, 280), Rect2(560, 60, 620, 440)], 1.0)
	p.grove(mx - 420, my - 260, 3, 1)
	p.grove(mx + 440, my - 200, 1, 2)
	p.grove(mx + 160, my + 235, 6, 1)
	p.grove(-540, 180, 1, 2)
	p.grove(-660, -420, 1, 4)
	p.grove(680, -400, 1, 5)
	p.field(820, -300, 5, 6)
	p.field(-840, 90, 4, 5)
	p.view = p.box(-W - 100, -760, W * 2 + 200, H + 780)
	return p
