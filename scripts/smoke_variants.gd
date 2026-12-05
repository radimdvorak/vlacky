extends RefCounted
## Varianty kouře z komínků (experiment `exp/chimney-smoke`). Jeden sdílený výběr `current` platí pro 2D
## (`smoke.gd`) i 3D (`view3d/chimney_smoke.gd`) a mění se za běhu bez přestavby světa. `baseline` je původní
## kouř beze změny. Varianty A, B a C kreslí stejné procedurální obláčky z jednoho atlasu (6 siluet v mřížce
## 3×2). Všechny náhodné parametry obláčku se losují jen při jeho vzniku (`spawn`), ne každý snímek.
## `all_seasons` ukazuje kouř z obydlených domků i mimo vánoční režim (jen pro srovnávací rendery a měření).

const NAMES := ["baseline", "A", "B", "C"]
## Pevný počet míst pro obláčky (2D i 3D). Volné místo se znovu použije po konci života obláčku.
const POOL := 96
const SILHOUETTES := 6
const COLUMNS := 3
const ROWS := 2
## Strana jedné buňky atlasu v pixelech.
const CELL := 96
## Plný vítr a stoupání ve 2D (px/s) a 3D (jednotky/s). Parametr `wind` je podíl z plného větru.
const WIND_2D := 18.0
const RISE_2D := 8.0
const WIND_3D := 0.3
const RISE_3D := 0.17
## Směr větru: vodorovně doleva (2D); ve 3D doleva a mírně dozadu, normalizováno.
const WIND_DIR_3D := Vector3(-0.9701, 0.0, -0.2425)
## Sekundární pohyb: pomalé natáčení obláčku (rad/s, největší odchylka) a kolébání do stran (px / jednotky).
const SPIN_MAX := 0.25

## Parametry variant. `wind` je podíl plného větru, `irregular` podíl náhodné odchylky (intervaly vzniku,
## velikost, životnost, rychlost stoupání, natočení, otáčení, siluetu), `count` cílový počet současně
## viditelných obláčků na komín, `life` životnost v sekundách, `birth_2d` průměr při vzniku v px,
## `birth_3d` poloměr při vzniku ve 3D, `growth` konečná velikost vůči vzniku, `stretch` protažení podél větru.
const PARAMS := {
	"A": {"wind": 0.12, "irregular": 0.4, "count": 3.0, "life": 3.6, "birth_2d": Vector2(5.0, 6.5), "birth_3d": Vector2(0.05, 0.06), "growth": 1.6, "stretch": 0.0, "alpha": 0.85},
	"B": {"wind": 0.25, "irregular": 0.65, "count": 4.0, "life": 4.4, "birth_2d": Vector2(7.5, 9.5), "birth_3d": Vector2(0.07, 0.085), "growth": 2.5, "stretch": 0.0, "alpha": 0.85},
	"C": {"wind": 0.65, "irregular": 0.65, "count": 4.0, "life": 4.4, "birth_2d": Vector2(7.5, 9.5), "birth_3d": Vector2(0.07, 0.085), "growth": 2.5, "stretch": 0.45, "alpha": 0.85},
}

## Výběr a přepínač. Neplatný název se bere jako baseline a hlásí se chyba.
static var current := "baseline"
static var all_seasons := false

static var _atlas: ImageTexture


static func set_current(name: String) -> void:
	if not name in NAMES:
		push_error("Unknown smoke variant: %s" % name)
		current = "baseline"
		return
	current = name


static func is_variant() -> bool:
	return current != "baseline"


## Parametry aktuální varianty (prázdné pro baseline).
static func params() -> Dictionary:
	return PARAMS.get(current, {})


## Průměrný rozestup vzniku obláčků u jednoho komínu (životnost / cílový počet).
static func interval() -> float:
	var p := params()
	return p.life / p.count if not p.is_empty() else 0.0


## Další interval vzniku u komínu: rozptýlený podle `irregular`, aby obláčky nevznikaly v pravidelném rytmu.
static func next_interval() -> float:
	var p := params()
	return interval() * lerpf(1.0, randf_range(0.35, 1.65), p.irregular) if not p.is_empty() else 0.0


## Náhodné parametry jednoho nového obláčku. Volá se jen při vzniku. Vrací hodnoty normované
## (podíly větru a stoupání, úhly a velikosti), které si každý prostor převede na své jednotky.
static func spawn() -> Dictionary:
	var p := params()
	if p.is_empty(): return {}  # Baseline draws its own puffs; nothing to spawn.
	var irregular: float = p.irregular
	var life: float = p.life * lerpf(1.0, randf_range(0.85, 1.15), irregular)
	return {
		"life": life,
		"wind": p.wind * lerpf(1.0, randf_range(0.6, 1.4), irregular),
		"rise": lerpf(1.0, randf_range(0.6, 1.4), irregular),
		"birth_2d": randf_range(p.birth_2d.x, p.birth_2d.y),
		"birth_3d": randf_range(p.birth_3d.x, p.birth_3d.y),
		"growth": lerpf(1.0, p.growth, randf_range(0.9, 1.0)),
		"alpha": p.alpha,
		"aspect": lerpf(1.0, randf_range(0.82, 1.12), irregular),
		"cell": randi() % SILHOUETTES,
		"angle": randf() * TAU,
		"spin": randf_range(-SPIN_MAX, SPIN_MAX) * irregular,
		"sway": randf() * TAU,
		"sway_amp": randf_range(1.0, 2.0),
	}


## Velikost obláčku v čase `t` (0 až 1 během života): plynule roste z vzniku na `growth` krát.
static func growth_at(growth: float, t: float) -> float:
	return 1.0 + (growth - 1.0) * smoothstep(0.0, 1.0, t)


## Průhlednost v čase `t`: plynulý vznik, plné zobrazení a plynulé rozplývání do konce života.
static func fade_at(t: float) -> float:
	return smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.4, 1.0, t))


## Obdélník buňky `cell` v atlasu (pixely).
static func cell_rect(cell: int) -> Rect2:
	return Rect2((cell % COLUMNS) * CELL, (cell / COLUMNS) * CELL, CELL, CELL)


## Sdílený atlas měkkých siluet, vytvořený jednou při prvním použití (deterministicky, bez souborů).
static func atlas() -> ImageTexture:
	if _atlas == null:
		_atlas = ImageTexture.create_from_image(_paint())
	return _atlas


static func _paint() -> Image:
	var image := Image.create_empty(COLUMNS * CELL, ROWS * CELL, false, Image.FORMAT_RGBA8)
	for cell in SILHOUETTES:
		_paint_cell(image, cell)
	return image


## One silhouette: a few overlapping, unevenly sized lobes with a flattened underside. The density
## is computed once per pixel; the shading uses its neighbours, so the top edge catches the light and
## the underside stays a little warmer grey. The edge is soft (alpha ramps up over the density).
static func _paint_cell(image: Image, cell: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001 + cell * 131
	var lobes: Array[Vector3] = [Vector3(0.5, 0.56, rng.randf_range(0.19, 0.22))]
	for i in 4 + rng.randi() % 3:
		lobes.append(Vector3(rng.randf_range(0.3, 0.7), rng.randf_range(0.36, 0.6), rng.randf_range(0.11, 0.18)))
	var density := PackedFloat32Array()
	density.resize(CELL * CELL)
	for y in CELL:
		var v := (y + 0.5) / CELL
		for x in CELL:
			var u := (x + 0.5) / CELL
			var value := 0.0
			for lobe in lobes:
				value = maxf(value, clampf(1.0 - Vector2(u, v).distance_to(Vector2(lobe.x, lobe.y)) / lobe.z, 0.0, 1.0))
			if v > 0.66: value *= clampf(1.0 - (v - 0.66) / 0.14, 0.0, 1.0)
			density[y * CELL + x] = value
	# Warm grey underside, lighter top edge: readable on white snow, on grass and in the evening.
	var warm_base := Color(0.62, 0.6, 0.58)
	var warm_top := Color(0.93, 0.925, 0.91)
	var left := (cell % COLUMNS) * CELL
	var top := (cell / COLUMNS) * CELL
	for y in CELL:
		for x in CELL:
			var value: float = density[y * CELL + x]
			var alpha := smoothstep(0.02, 0.5, value)
			if alpha <= 0.0:
				image.set_pixel(left + x, top + y, Color(1, 1, 1, 0))
				continue
			var above: float = density[maxi(y - 2, 0) * CELL + x]
			var below: float = density[mini(y + 2, CELL - 1) * CELL + x]
			var light := clampf(0.5 + (below - above) * 1.6, 0.0, 1.0)
			var colour := warm_base.lerp(warm_top, light)
			image.set_pixel(left + x, top + y, Color(colour.r, colour.g, colour.b, alpha))
