extends RefCounted
## Shared ground coordinates and heights; furniture uses the ordinary stop's scale.
const Toy := preload("res://scripts/playground_art.gd")
const LandscapeArt := preload("res://scripts/landscape_art.gd")
const FOOTPRINT := Rect2(-150, -116, 300, 232)
const BOUNDS := Rect2(-154, -145, 308, 266)
## The fence itself: two rails around a chamfered plot, from one gate post to
## the other. The opening between the posts is the entrance figures walk through.
const FENCE := [Vector2(-30, 104), Vector2(-113, 104), Vector2(-140, 77), Vector2(-140, -77), Vector2(-113, -104), Vector2(113, -104), Vector2(140, -77), Vector2(140, 77), Vector2(113, 104), Vector2(30, 104)]
const TREE_SITES := [Vector2(-89, -64), Vector2(78, -68)]
const TREE_HEIGHT := 1.2
const TREE_WIDTH := 0.68
const BEDS := [Vector2(-37, -5), Vector2(68, 48)]
const BENCH := Vector3(-105, 59, 20)
## Places a character can be put: two beds to water and the bench to sit on.
const SLOTS := {"bed_a": 0, "bed_b": 1, "bench": 4, "tree_a": 2, "tree_b": 3}
## The two beds in the order of `BEDS`.
const BED_SLOTS := ["bed_a", "bed_b"]
## Every slot that bears something to pick: the carrot beds, then the fruit trees. The
## garden keeps one growth value per entry, in this order.
const HARVEST_SLOTS := ["bed_a", "bed_b", "tree_a", "tree_b"]
const TREE_GROW_TIME := 210.0  # Seconds from the blossom to the ripe fruit.
const FRUIT_UNRIPE := Color("9bb86b")
const BED_SIZE := Vector2(88, 52)
const WATER_TIME := 5.0
const FOLIAGE := Toy.FOLIAGE
const WOOD := Color("b18a60")
const BLUE := Color("779eaa")
const SNOW := Color("edf1e8")
const CARROT := Color("d4762e")
## The carrot bed grows on its own; water only makes it faster.
const GROW_TIME := 150.0  # Seconds from the seed to the ripe carrot.
const WET_TIME := 60.0    # Seconds the watered soil stays wet.
const WET_BOOST := 3.0    # How much faster a wet bed grows.
const WATER_BOOST := 0.08 # Growth one watering adds at once.
## Growth at which the bed reaches the next stage, and the size of the plants there.
## The last stage is the ripe carrot, which shows only at full growth.
const STAGE_AT := [0.0, 0.2, 0.5, 0.85, 1.0]
const STAGE_SIZE := [0.2, 0.45, 0.75, 1.0, 1.0]

static func project(p: Vector3) -> Vector2: return Toy.project(p)


## Whether a slot is a bed or a tree: the places that are watered.
static func is_plot(slot: String) -> bool:
	return slot.begins_with("bed") or slot.begins_with("tree")


## What a harvest from this slot is: a carrot from a bed, an apple from a tree.
static func produce_of(slot: String) -> String:
	return "apple" if slot.begins_with("tree") else "carrot"


## Seconds a plot needs from the seed (or the blossom) to the ripe harvest.
static func grow_time(index: int) -> float:
	return GROW_TIME if index < BEDS.size() else TREE_GROW_TIME


## The ground point of a bed or a tree.
static func site_of(slot: String) -> Vector2:
	var index: int = SLOTS.get(slot, 0)
	return BEDS[index] if index < BEDS.size() else TREE_SITES[clampi(index - BEDS.size(), 0, TREE_SITES.size() - 1)]


## Where the fruit of a tree hangs, in the map (for a tap).
static func fruit_point(tree: int) -> Vector2:
	var site: Vector2 = TREE_SITES[clampi(tree, 0, TREE_SITES.size() - 1)]
	return project(Vector3(site.x, site.y + 15.0, 40.0))


## The stage a growing bed has reached: 0 seed, 1 sprout, 2 leaves, 3 full
## leaves, 4 the ripe carrot.
static func stage_of(growth: float) -> int:
	for i in range(STAGE_AT.size() - 1, -1, -1):
		if growth >= STAGE_AT[i]: return i
	return 0


## How big the plants of a growing bed are.
static func growth_scale(growth: float) -> float:
	return STAGE_SIZE[stage_of(growth)]


## Whether the bed carries a carrot that can be picked.
static func ripe(growth: float) -> bool:
	return growth >= 1.0


## The growth of one bed from the array the garden keeps.
static func bed_growth(growth, bed: int) -> float:
	if growth is Array and bed < growth.size(): return float(growth[bed])
	return 1.0


## Whether the soil of a bed is wet.
static func bed_wet(wet, bed: int) -> bool:
	return wet is Array and bed < wet.size() and float(wet[bed]) > 0.0


## Pose of a character at a slot. Beds: a slow walk along the front edge with a
## small step bounce (`progress` 0..1); the bench: seated.
static func slot_pose(slot: String, progress := 0.0) -> Vector3:
	if slot == "bench": return Vector3(BENCH.x, BENCH.y + 4.0, BENCH.z + 4.0)
	var site: Vector2 = site_of(slot)
	var tree: bool = SLOTS.get(slot, 0) >= BEDS.size()
	var t := clampf(progress, 0.0, 1.0)
	var bounce := absf(sin(t * 7.0 * PI)) * 1.8 if t > 0.0 and t < 1.0 else 0.0
	return Vector3(lerpf(site.x - 36.0, site.x + 36.0, smoothstep(0.0, 1.0, t)), site.y + (24.0 if tree else 38.0), bounce)

## Where the water pours: the middle of the bed in front of the walker.
static func watering_target(slot: String, pose: Vector3) -> Vector3:
	var site: Vector2 = site_of(slot)
	return Vector3(pose.x + 6.0, site.y + 4.0, 9.0)

static func outline() -> PackedVector2Array:
	return PackedVector2Array([Vector2(-140,-77),Vector2(-113,-104),Vector2(113,-104),Vector2(140,-77),Vector2(140,77),Vector2(113,104),Vector2(-113,104),Vector2(-140,77)])

static func part(parts: Array, at: Vector3, size: Vector3, color: Color, shape := "box", fine := false) -> Dictionary:
	var entry := {"at":at,"size":size,"color":color,"shape":shape,"fine":fine}
	parts.append(entry)
	return entry

## The plants of both beds. Every bed grows with its own stage.
static func plants(season: String, growth := [1.0, 1.0]) -> Array:
	var result: Array = []
	for bed in BEDS.size():
		var factor := growth_scale(bed_growth(growth, bed))
		for x in [-26, 0, 26]:
			for y in [-12, 12]:
				var height := 6.0 if season == "spring" else 12.0
				if season == "winter": height = 7.0
				height *= factor
				var width := (10.0 if bed == 0 else 20.0) * factor
				result.append({"at":Vector3(BEDS[bed].x+x,BEDS[bed].y+y,9+height*0.5),"size":Vector3(width,height,width),"bed":bed})
	return result

static func parts(season: String, growth := [1.0, 1.0], wet := [0.0, 0.0]) -> Array:
	var parts: Array = []
	var winter := season == "winter"
	var top := SNOW if winter else WOOD
	var fence := FENCE
	for i in fence.size() - 1:
		var a: Vector2 = fence[i]
		var b: Vector2 = fence[i+1]
		var count := ceili(a.distance_to(b)/48)
		for j in count:
			var p := a.lerp(b,float(j)/count)
			part(parts,Vector3(p.x,p.y,15),Vector3(5,5,30),WOOD)
			if winter: part(parts,Vector3(p.x,p.y,31),Vector3(6,6,2),SNOW)
		for z in [13,24]: parts.append({"a":Vector3(a.x,a.y,z),"b":Vector3(b.x,b.y,z),"color":top,"beam":true,"fine":false})
	part(parts,Vector3(30,104,15),Vector3(5,5,30),WOOD)
	for bed in BEDS.size():
		var site: Vector2 = BEDS[bed]
		part(parts,Vector3(site.x,site.y,4),Vector3(88,52,7),SNOW if winter else (Color("6b563f") if bed_wet(wet,bed) else Color("80684f")))
		for side in [-1,1]:
			part(parts,Vector3(site.x+side*46,site.y,5),Vector3(5,60,10),top)
			part(parts,Vector3(site.x,site.y+side*28,5),Vector3(88,5,10),top)
	# Same seat dimensions as the playground and bus stop.
	part(parts,BENCH,Vector3(43,8,4),top)
	part(parts,BENCH+Vector3(0,-5.5,11),Vector3(43,3,18),WOOD)
	for x in [-16,16]: part(parts,BENCH+Vector3(x,0,-8.5),Vector3(2.5,3,16),WOOD)
	for y in [38,60,82,103]: part(parts,Vector3(-15,y,1),Vector3(22,17,2),SNOW if winter else Color("c6bba4"),"disc")
	# Barrel with an inset visible water surface.
	part(parts,Vector3(113,-23,13),Vector3(21,21,26),BLUE,"disc")
	part(parts,Vector3(113,-23,26.5),Vector3(17,17,1),SNOW if winter else Color("577e89"),"disc")
	for z in [5,21]: part(parts,Vector3(113,-23,z),Vector3(22,22,2),Color("a2a596"),"disc",true)
	# Watering can: body, handle and angled spout remain one static model.
	part(parts,Vector3(17,86,9),Vector3(14,12,18),top if winter else BLUE,"disc")
	parts.append({"a":Vector3(11,86,9),"b":Vector3(0,84,17),"color":BLUE,"beam":true,"fine":false})
	for y in [79,93]: part(parts,Vector3(24,y,11),Vector3(3,3,12),BLUE)
	part(parts,Vector3(24,86,17),Vector3(3,16,3),BLUE)
	# Edible shapes are close-up details; foliage uses shared grove LOD in 3D.
	if not winter:
		for plant in plants(season, growth):
			if not ripe(bed_growth(growth,plant.bed)): continue
			var carrot := part(parts,plant.at-Vector3(0,0,3),Vector3(10,10,8),CARROT,"ball",true)
			carrot["produce"] = true
			carrot["bed"] = plant.bed
			carrot["sort_y"] = plant.at.y + 0.6  # The carrot lies in front of its plant.
			part(parts,plant.at+Vector3(0,-2,6),Vector3(8,5,5),FOLIAGE[season],"ball",true)
		# The fruit grows by itself like the beds: small and green first, ripe at last.
		for i in TREE_SITES.size():
			var grown := bed_growth(growth, BEDS.size() + i)
			if grown < 0.5: continue
			for offset in [Vector3(-11,13,37),Vector3(9,15,44),Vector3(2,18,34)]:
				var site: Vector2 = TREE_SITES[i]
				var color := Color("ead6cd") if season == "spring" else (Color("be6e51") if i == 0 else Color("c9b866"))
				var fruit: Dictionary
				if ripe(grown):
					fruit = part(parts,Vector3(site.x,site.y,0)+offset,Vector3(6,6,7),color,"ball",true)
					fruit["produce"] = true
					fruit["bed"] = BEDS.size() + i
				else:
					fruit = part(parts,Vector3(site.x,site.y,0)+offset,Vector3(4,4,5),FRUIT_UNRIPE,"ball",true)
					fruit["unripe"] = true  # Only the map shows it; the 3D model has just the ripe fruit.
				fruit["sort_y"] = site.y+1
	return parts

static func draw_part(canvas, p: Dictionary) -> void:
	if p.get("beam",false): canvas.draw_line(project(p.a),project(p.b),p.color,4,true)
	elif p.shape in ["disc","ball"]:
		var center := project(p.at)
		var radius: float = p.size.x*0.5
		if p.shape == "disc":
			var top := project(p.at+Vector3(0,0,p.size.z*0.5))
			var bottom := project(p.at-Vector3(0,0,p.size.z*0.5))
			canvas.draw_colored_polygon(PackedVector2Array([top+Vector2(-radius,0),top+Vector2(radius,0),bottom+Vector2(radius,0),bottom+Vector2(-radius,0)]),p.color.darkened(0.12))
			var points := PackedVector2Array()
			for i in 20: points.append(top+Vector2(cos(i*TAU/20)*radius,sin(i*TAU/20)*p.size.y*0.5))
			canvas.draw_colored_polygon(points,p.color)
		else: canvas.draw_circle(center,radius,p.color)
	else: Toy.draw_box(canvas,p.at,p.size,p.color)

static func draw(canvas, season: String, growth := [1.0, 1.0], wet := [0.0, 0.0]) -> void:
	canvas.draw_colored_polygon(outline(),Color("e3eadf") if season == "winter" else Color("b9cd94"))
	var shapes := parts(season, growth, wet)
	var upright: Array = []
	for p in shapes:
		if not p.get("beam",false) and p.at.z <= 5: draw_part(canvas,p)
		else: upright.append(p)
	shapes = upright
	for plant in plants(season, growth):
		shapes.append({"at":plant.at,"size":plant.size,"color":SNOW if season == "winter" else FOLIAGE[season],"shape":"ball","fine":false})
	for site in TREE_SITES:
		shapes.append({"at":Vector3(site.x,site.y,0),"tree":true})
	shapes.sort_custom(func(a,b): return a.get("sort_y",a.get("at",a.get("a",Vector3.ZERO)).y) < b.get("sort_y",b.get("at",b.get("a",Vector3.ZERO)).y))
	for p in shapes:
		if p.get("tree",false):
			LandscapeArt.draw_tree(canvas,Vector2(p.at.x,p.at.y),0.3,FOLIAGE[season],season)
			if season == "winter": canvas.draw_circle(Vector2(p.at.x,p.at.y-26),10,SNOW)
		else: draw_part(canvas,p)

static func draw_icon(canvas) -> void:
	Toy.draw_box(canvas,Vector3(0,10,3),Vector3(65,38,6),WOOD)
	for x in [-18,0,18]:
		canvas.draw_circle(Vector2(x,1),7,Color("ce9455"))
		canvas.draw_line(Vector2(x,0),Vector2(x+4,-15),FOLIAGE.summer,5,true)
