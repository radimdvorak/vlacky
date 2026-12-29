extends RefCounted
## U vody: a stream between two halves of a village runs into a lake. A road bridge and a railway loop join the
## halves, a forest track makes the long way round, and a promenade leads to the piers and the sailboat.
const Plan := preload("res://scripts/world_presets/plan.gd")
const INNER := 230.0
const OUTER := 850.0


static func plan(seed_value: int, variant := 0) -> Plan:
	var p := Plan.new(seed_value, variant)
	var rng := p.rng
	var bridge := rng.randf_range(-260, -220)
	var top := rng.randf_range(-500, -470)
	var rail := rng.randf_range(-770, -745)
	var ford := rng.randf_range(-1330, -1270)  # where the forest track crosses the stream
	var out := rng.randf_range(1110, 1190)
	var gate := rng.randf_range(685, 715)  # where the forest track comes back over the railway
	p.streets = [p.road([Vector2(-420, top), Vector2(-INNER, top), Vector2(-INNER, 0), Vector2(-OUTER, 0), Vector2(-OUTER, top)], 110, true),
		p.road([Vector2(420, top), Vector2(OUTER, top), Vector2(OUTER, 0), Vector2(INNER, 0), Vector2(INNER, top)], 110, true),
		p.road([Vector2(-INNER, bridge), Vector2(INNER, bridge)])]
	p.tracks = [p.road([Vector2(-OUTER, bridge), Vector2(-out, bridge - 40), Vector2(-out - 40, -760), Vector2(-out + 40, ford + 60), Vector2(-520, ford - 60), Vector2(-250, ford), Vector2(250, ford),
		Vector2(gate, ford + 20), Vector2(gate, top)], 170)]
	p.rails = [p.rail_loop(Rect2(-990, rail - 270, 1980, 270), 130)]
	p.closed = [0]
	p.spurs = [{"rail": 0, "curve": p.siding(Vector2(-250, rail - 270), Vector2(-730, rail - 130), 240)}]
	var halt := rng.randf_range(-500, -450)
	var stop := rng.randf_range(478, 498)
	p.stations = [{"at": p.at(halt, rail + 100), "small": false}, {"at": p.at(stop, rail + 100), "small": true}]
	p.place(p.roadside, "depot", [Vector2(-730, rail - 130)], true)
	p.place(p.roadside, "fuel", [Vector2(600, 15), Vector2(610, 15), Vector2(590, 15)], true)
	p.place(p.roadside, "parking", [Vector2(-640, 15), Vector2(-620, 15), Vector2(-600, 15)])
	# The lake below the village, its shore and the stream that feeds and leaves it.
	var middle := Vector2(rng.randf_range(-40, 40), 620)
	var radii := Vector2(rng.randf_range(480, 600), rng.randf_range(290, 330))
	var phase := rng.randf() * TAU
	var shore := PackedVector2Array()
	for i in 48:
		var angle := TAU * i / 48.0
		shore.append((middle + Vector2.from_angle(angle) * radii * (1 + 0.04 * sin(angle * 3 + phase))) * p.flip)
	var stream := PackedVector2Array()
	var bend := func(y: float) -> float: return sin(y * 0.0031 + phase) * (22 if absf(y) < 1500 else 60)
	for y in range(-3000, 3001, 100): stream.append(Vector2(bend.call(y), y) * p.flip)
	# Paths to both platforms and the promenade over a footbridge to the piers.
	var walk := middle.y - radii.y - 95
	for way in [halt + 175 * p.platform_side, stop + 130 * p.platform_side]: p.walkways.append(p.road([Vector2(way, top - 40), Vector2(way, rail + 50)]))
	p.walkways.append_array([
		p.road([Vector2(-390, 40), Vector2(-390, walk), Vector2(390, walk), Vector2(390, 40)], 60)])
	for x in [-250, 250]:
		var bank := middle.y - radii.y * sqrt(1 - pow((x - middle.x) / radii.x, 2))
		p.walkways.append(p.road([Vector2(x, walk), Vector2(x, bank - 24)]))
		p.place(p.piers, "pier", [Vector2(x, bank), Vector2(x, bank + 10), Vector2(x, bank - 10)], true)
	p.points(p.pools, [Vector2(bend.call(top - 20), top - 20), Vector2(bend.call(20), 20)])
	p.place(p.plots, "playground", [0, 15, -15, 30, -30, 45, -45].map(func(shift): return Vector2(-540 + shift, -110)), true)
	p.place(p.plots, "garden", [0, 15, -15, 30, -30].map(func(shift): return Vector2(560 + shift, -110)))
	p.houses(Vector2(-710, top + 84), Vector2(130, 0), 3)
	p.houses(Vector2(370, top + 84), Vector2(125, 0), 3)
	p.houses(Vector2(-OUTER - 84, bridge + 125), Vector2(0, -250), 2)
	p.houses(Vector2(OUTER + 84, bridge + 130), Vector2(0, -130), 3)
	p.houses(Vector2(-490, 84), Vector2.ZERO, 1)
	p.points(p.crossings, [Vector2(-OUTER, bridge + 95), Vector2(-INNER, bridge + 110), Vector2(INNER, bridge - 105), Vector2(-440, 0), Vector2(440, 0), Vector2(-700, top), Vector2(-450, top), Vector2(500, top), Vector2(OUTER, bridge)])
	p.points(p.lamps, [Vector2(-INNER + 60, bridge + 65), Vector2(INNER - 60, bridge - 65), Vector2(-330, walk - 22), Vector2(-140, walk - 22), Vector2(140, walk - 22), Vector2(330, walk - 22),
		Vector2(-645, top + 60), Vector2(-515, top + 60), Vector2(432, top + 60), Vector2(557, top + 60), Vector2(682, top + 60), Vector2(-770, 60), Vector2(330, 60), Vector2(OUTER + 60, -60)])
	p.points(p.signs, [Vector2(-INNER, bridge), Vector2(INNER, bridge), Vector2(gate, top)])
	p.trains = [p.at(600, rail), p.at(-700, rail - 270)]
	p.vehicle("car", -600, top + 13)
	p.vehicle("car", -500, -13)
	p.vehicle("car", 700, 13)
	p.vehicle("car", 530, top - 13)
	p.vehicle("car", -out, -700)
	p.vehicle("truck", OUTER - 13, -300)
	p.boats = [p.at(middle.x, middle.y + 60)]
	for spot in [["person", -390, 120], ["dog", -390, 150], ["person", 390, 120], ["person", -INNER + 42, -80], ["person", 480, -42], ["cat", 640, top + 42], ["person", -760, -42], ["person", 60, walk], ["rabbit", 200, walk], ["turtle", 300, walk], ["person", -600, top - 42]]:
		p.person(spot[0], spot[1], spot[2])
	p.country(seed_value, [Rect2(-980, -720, 1960, 970), Rect2(-960, -1040, 1920, 320), Rect2(-660, 200, 1320, 90)], 1.0, {"lakes": [shore], "stream": stream})
	p.grove(-560, 130, 2, 1)
	p.grove(-120, -430, 1, 2)
	p.grove(130, -140, 1, 2)
	p.grove(-150, -60, 1, 2)
	p.grove(480, 130, 4, 2)
	p.grove(-830, 100, 3, 2)
	p.view = p.box(-880, -760, 1760, 1220)
	return p
