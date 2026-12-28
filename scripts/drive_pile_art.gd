extends RefCounted
## How the piles of drive_piles.gd look, and how their pieces fly: one table of pieces a
## season, shared by the map and the 3D view. Every pile turns the same table its own way.
## A flight is a plain function of the age, so nothing is simulated: a piece rises quickly,
## sinks slowly along the way of the vehicle, and lies still from then on.
const PIECES := 84
## `fall` is the longest flight of the hardest hit, `lift` and `along` how high and how far
## along the drive it goes (map units), `spread` how far to the sides.
## `size` is half the length of a piece, in map units.
const LOOKS := {
	# Autumn leaves as fallen from TreeLayout.foliage (c58d4d, d4a843, 8c8b45): golden and
	# ochre on a darker brown heap, so they read against the autumn ground (c4b872).
	"autumn": {"fall": 3.0, "lift": 58.0, "along": 125.0, "spread": 46.0, "size": Vector2(2.3, 3.5), "height": 0.64,
		"body": Color("9a7238"), "foot": Color("7c5a2a"), "shade": Color(0.80, 0.70, 0.60),
		"colors": [Color("c58d4d"), Color("d4a843"), Color("e6c06a"), Color("b07f3e"), Color("8c8b45"), Color("d9b45f")]},
	# Summer hay in the colours of the summer field ears: FieldCrops.LOOKS.summer
	# (foot b5933f, side e2b952, tip f3d67c) and the 2D wheat (_palette b18c48 / f4dfa0).
	"summer": {"fall": 2.6, "lift": 50.0, "along": 115.0, "spread": 42.0, "size": Vector2(3.6, 5.6), "height": 0.66,
		"body": Color("e2b952"), "foot": Color("b5933f"), "shade": Color(0.74, 0.80, 0.62),
		"colors": [Color("f3d67c"), Color("e2b952"), Color("f4dfa0"), Color("ecca69"), Color("b5933f")]},
	"winter": {"fall": 1.9, "lift": 44.0, "along": 100.0, "spread": 44.0, "size": Vector2(1.5, 3.9), "height": 0.62,
		"body": Color("ffffff"), "foot": Color("b9cfe8"), "shade": Color(0.76, 0.84, 0.94),
		"colors": [Color("ffffff"), Color("f3f8fe"), Color("e4eef9")]},
}
## The share of all these at a creep.
const LEAST := 0.1

class Piece:
	## Where it lies on the whole pile: the angle and the share of the radius.
	var angle := 0.0
	var reach := 0.0
	## Its own share of the spread, of the way along, of the lift and of the time.
	var out := 1.0
	var along := 1.0
	var lift := 1.0
	var time := 1.0
	var size := 1.0
	var spin := 0.0
	var yaw := 0.0
	var color := 0

static var _tables: Dictionary = {}


static func pieces(season: String) -> Array[Piece]:
	if _tables.has(season): return _tables[season]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261228
	var look: Dictionary = LOOKS[season]
	var table: Array[Piece] = []
	for i in PIECES:
		var piece := Piece.new()
		# A golden spiral covers the pile evenly, without rows or gaps.
		piece.reach = sqrt((i + 0.5) / PIECES)
		piece.angle = i * 2.39996 + rng.randf_range(-0.3, 0.3)
		piece.out = rng.randf_range(0.15, 1.0)
		piece.along = rng.randf_range(0.05, 1.0)
		piece.lift = rng.randf_range(0.25, 1.0)
		piece.time = rng.randf_range(0.6, 1.0)
		piece.size = rng.randf_range(look.size.x, look.size.y)
		piece.spin = rng.randf_range(5.0, 11.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		piece.yaw = rng.randf() * TAU
		piece.color = rng.randi() % look.colors.size()
		table.append(piece)
	_tables[season] = table
	return table


## Whether a piece is seen on the whole pile. A drift is smooth, with lumps only on its
## top; the others are inside until it bursts.
static func on_top(piece: Piece, season: String) -> bool:
	return season != "winter" or piece.reach < 0.5


## The height of the whole pile at a share of its radius, as a share of its full height.
static func slope(reach: float) -> float:
	var side := cos(clampf(reach, 0.0, 1.0) * PI * 0.5)
	return side * (1.25 - 0.25 * side)


## The longest flight of a burst, after which nothing of it moves any more.
static func flight(season: String, force: float) -> float:
	return LOOKS[season].fall * lerpf(0.35, 1.0, force)


## How much of the heap itself still stands: it gives way fast when hit fast.
static func heap(age: float, force: float) -> float:
	return 1.0 - smoothstep(0.0, lerpf(1.1, 0.3, force), age)


## The share of its flight a piece has behind it, 0 to 1.
static func progress(piece: Piece, season: String, force: float, age: float) -> float:
	return clampf(age / (flight(season, force) * piece.time), 0.0, 1.0)


## Where a piece of a burst pile is, from the middle of the pile: x and z on the ground
## (map x and y), y above it.
static func place(piece: Piece, season: String, pile, done: float) -> Vector3:
	var look: Dictionary = LOOKS[season]
	var side := Vector2.from_angle(piece.angle + pile.turn)
	var from: Vector2 = side * piece.reach * pile.radius
	var power := lerpf(LEAST, 1.0, pile.force)
	var left := 1.0 - done
	var gone := 1.0 - left * left * sqrt(left)
	# It sways a little on its way down.
	var sway := sin(done * absf(piece.spin) + piece.yaw) * 4.0 * power * left * done
	var ground: Vector2 = from + (side * (piece.out * look.spread * power + sway) + pile.way * piece.along * look.along * power * power) * gone
	var height: float = slope(piece.reach) * look.height * pile.radius * left * left + sin(PI * pow(done, 0.65)) * piece.lift * look.lift * power
	return Vector3(ground.x, height, ground.y)


## Pieces go one after another while the rest fades: the size of this one at `share`.
static func kept(index: int, share: float) -> float:
	return clampf(share * 5.0 - 4.0 * float((index * 37) % PIECES) / PIECES, 0.0, 1.0)


## The outline of a heap round its middle: a few soft lobes instead of a circle.
static func lobes(angle: float) -> float:
	return 1.0 + 0.055 * sin(angle * 3.0 + 0.7) + 0.035 * sin(angle * 5.0 + 2.1)
