extends RefCounted
## U vody: a river between two halves of a village runs into a lake. A road bridge and a railway loop join the
## halves, a forest track makes the long way round, and a promenade leads to the piers and the sailboat.
## The river is a stream with chains of pools: neighbours merge into wide water that narrows only under a bridge.
const Plan := preload("res://scripts/world_presets/plan.gd")
const INNER := 230.0
## Pools of a chain are this far apart, and this far from anything that crosses the water.
const POOL_STEP := 172.0
const POOL_CLEAR := 184.0
## A street bridge carries footpaths too.
const POOL_CLEAR_STREET := 228.0
const POOL_CLEAR_TRACK := 208.0


static func plan(seed_value: int, variant := 0) -> Plan:
	var p := Plan.new(seed_value, variant)
	var rng := p.rng
	var west := rng.randf_range(810, 880)
	var east := rng.randf_range(810, 880)
	# The playground in one half, the garden in the other.
	var play := -1.0 if p.chance(0.5) else 1.0
	# A lane with a farm below the eastern half.
	var lane := p.chance(0.5)
	p.drawing = "lane" if lane else "halves"
	var bridge := rng.randf_range(-260, -230)
	var top := rng.randf_range(-505, -480)
	var rail := bridge - POOL_CLEAR_STREET - POOL_STEP - POOL_CLEAR - rng.randf_range(0, 20)
	var north := rail - POOL_CLEAR * 2 - 4
	var ford := north - POOL_CLEAR - POOL_CLEAR_TRACK - rng.randf_range(4, 30)  # where the forest track crosses the river
	var walk := bridge + POOL_CLEAR_STREET + POOL_STEP + POOL_CLEAR + 6  # the promenade
	var out := rng.randf_range(1130, 1210)
	var gate := east - rng.randf_range(145, 165)  # where the forest track comes back over the railway
	p.streets = [p.road([Vector2(-420, top), Vector2(-INNER, top), Vector2(-INNER, 0), Vector2(-west, 0), Vector2(-west, top)], 110, true),
		p.road([Vector2(420, top), Vector2(east, top), Vector2(east, 0), Vector2(INNER, 0), Vector2(INNER, top)], 110, true),
		p.road([Vector2(-INNER, bridge), Vector2(INNER, bridge)])]
	if lane: p.streets.append(p.road([Vector2(520, 0), Vector2(520, 230), Vector2(east + 90, 250), Vector2(east + 90, bridge), Vector2(east, bridge)], 110))
	p.tracks = [p.road([Vector2(-west, bridge), Vector2(-out, bridge - 40), Vector2(-out - 40, -760), Vector2(-out + 40, ford + 60), Vector2(-520, ford - 60), Vector2(-250, ford), Vector2(250, ford),
		Vector2(gate, ford + 20), Vector2(gate, top)], 170)]
	p.rails = [p.rail_loop(Rect2(-990, north, 1980, rail - north), 150)]
	p.closed = [0]
	p.spurs = [{"rail": 0, "curve": p.siding(Vector2(-250, north), Vector2(-730, north + 170), 240)}]
	var halt := rng.randf_range(-500, -450)
	var stop := rng.randf_range(478, 498)
	p.stations = [{"at": p.at(halt, rail + 100), "small": false}, {"at": p.at(stop, rail + 100), "small": true}]
	p.place(p.roadside, "depot", [Vector2(-730, north + 170)], true)
	p.place(p.roadside, "fuel", [0, 10, -10].map(func(shift): return Vector2(-540 + shift, 15) if lane else Vector2(600 + shift, 15)), true)
	if not lane: p.place(p.roadside, "parking", [-640, -620, -600].map(func(x): return Vector2(x, 15)))
	# The lake below the village, its shore and the stream that feeds and leaves it.
	var radii := Vector2(rng.randf_range(480, 600), rng.randf_range(290, 330))
	var middle := Vector2(rng.randf_range(-40, 40), walk + 95 + radii.y)
	var phase := rng.randf() * TAU
	var shore := PackedVector2Array()
	for i in 48:
		var angle := TAU * i / 48.0
		shore.append((middle + Vector2.from_angle(angle) * radii * (1 + 0.04 * sin(angle * 3 + phase))) * p.flip)
	var stream := PackedVector2Array()
	var bend := func(y: float) -> float: return sin(y * 0.0031 + phase) * lerpf(22, 60, smoothstep(1500, 2400, absf(y)))
	for y in range(-3000, 3001, 100): stream.append(Vector2(bend.call(y), y) * p.flip)
	# Paths to both platforms and the promenade over a footbridge to the piers.
	for way in [halt + 175 * p.platform_side, stop + 130 * p.platform_side]: p.walkways.append(p.road([Vector2(way, top - 40), Vector2(way, rail + 50)]))
	p.walkways.append_array([
		p.road([Vector2(-390, 40), Vector2(-390, walk), Vector2(390, walk), Vector2(390, 40)], 60)])
	for x in [-250, 250]:
		var bank := middle.y - radii.y * sqrt(1 - pow((x - middle.x) / radii.x, 2))
		p.walkways.append(p.road([Vector2(x, walk), Vector2(x, bank - 24)]))
		p.place(p.piers, "pier", [Vector2(x, bank), Vector2(x, bank + 10), Vector2(x, bank - 10)], true)
	for y in [bridge + POOL_CLEAR_STREET, bridge + POOL_CLEAR_STREET + POOL_STEP, bridge - POOL_CLEAR_STREET, bridge - POOL_CLEAR_STREET - POOL_STEP, (rail + north) * 0.5, north - POOL_CLEAR,
			ford - POOL_CLEAR_TRACK, ford - POOL_CLEAR_TRACK - POOL_STEP, ford - POOL_CLEAR_TRACK - POOL_STEP * 2]: p.points(p.pools, [Vector2(bend.call(y), y)])
	p.place(p.plots, "playground", [0, 15, -15, 30, -30, 45, -45].map(func(shift): return Vector2(play * 540 + shift, -110)), true)
	p.place(p.plots, "garden", [0, 15, -15, 30, -30].map(func(shift): return Vector2(-play * 550 + shift, -110)), true)
	var gap := rng.randf_range(122, 136)
	p.row(top + 84, -west + 130, -INNER - 130, gap)
	p.row(top + 84, INNER + 130, east - 130, gap)
	p.houses(Vector2(-west - 84, bridge + 125), Vector2(0, -250), 2)
	if lane:
		p.place(p.plots, "farm", [0, 20, -20, 40].map(func(shift): return Vector2(690 + shift, 324)))
		p.houses(Vector2(east + 174, bridge + 130), Vector2(0, 130), 3)
		p.houses(Vector2(660, 156), Vector2(130, 0), 2)
	else: p.houses(Vector2(east + 84, bridge + 130), Vector2(0, -130), 3)
	p.houses(Vector2(-690 if lane else -490, 84), Vector2.ZERO, 1)
	p.points(p.crossings, [Vector2(-west, bridge + 95), Vector2(-INNER, bridge + 110), Vector2(INNER, bridge - 105), Vector2(-440, 0), Vector2(440, 0), Vector2(-700, top), Vector2(-450, top), Vector2(500, top), Vector2(east, bridge + 100), Vector2(650, 0), Vector2(east + 90, 60), Vector2(520, 110)])
	p.points(p.lamps, [Vector2(-INNER + 60, bridge + 65), Vector2(INNER - 60, bridge - 65), Vector2(-330, walk - 22), Vector2(-140, walk - 22), Vector2(140, walk - 22), Vector2(330, walk - 22),
		Vector2(-770, 60), Vector2(330, 60), Vector2(east + 60, -60)])
	p.lamps_between(top + 60, -west + 130, -INNER - 130, gap)
	p.lamps_between(top + 60, INNER + 130, east - 130, gap)
	p.points(p.signs, [Vector2(-INNER, bridge), Vector2(INNER, bridge), Vector2(gate, top)] + ([Vector2(520, 0), Vector2(east, bridge)] if lane else []))
	p.trains = [p.at(600, rail), p.at(-700, north)]
	p.vehicle("car", -600, top + 13)
	p.vehicle("car", -500, -13)
	p.vehicle("car", 700, 13)
	p.vehicle("car", 530, top - 13)
	p.vehicle("car", -out, -700)
	p.vehicle("truck", east - 13, -330)
	p.boats = [p.at(middle.x, middle.y + 60)]
	for spot in [["person", -390, 120], ["dog", -390, 150], ["person", 390, 120], ["person", -INNER + 42, -80], ["person", 480, -42], ["cat", 640, top + 42], ["person", -760, -42], ["person", 60, walk], ["rabbit", 200, walk], ["turtle", 300, walk], ["person", -600, top - 42]]:
		p.person(spot[0], spot[1], spot[2])
	p.country(seed_value, [Rect2(-980, rail + 30, 1960, 250 - rail), Rect2(-960, north + 20, 1920, rail - north), Rect2(-660, 200, 1320, walk - 180)] + ([Rect2(420, 200, 640, 230)] if lane else []), 1.0, {"lakes": [shore], "stream": stream})
	p.grove(-560, 130, 2, 1)
	p.grove(-120, -430, 1, 2)
	p.grove(130, -140, 1, 2)
	p.grove(-150, -60, 1, 2)
	p.grove(580 if lane else 480, 90 if lane else 130, 4, 1 if lane else 2)
	p.grove(-830, 100, 3, 2)
	p.view = p.box(-west - 40, rail - 20, west + east + (150 if lane else 80), walk + 230 - rail)
	return p
