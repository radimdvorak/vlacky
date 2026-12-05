extends RefCounted
## Varianty kouře z komínků (experiment `exp/chimney-smoke`). Jeden sdílený výběr `current` platí pro 2D
## (`smoke.gd`) i 3D (`view3d/chimney_smoke.gd`) a mění se za běhu bez přestavby světa. `baseline` je původní
## kouř beze změny. Varianty A, B a C kreslí stejné procedurální obláčky z jednoho atlasu (6 siluet v mřížce
## 3×2). Všechny náhodné parametry obláčku se losují jen při jeho vzniku (`spawn`), ne každý snímek.
## `all_seasons` ukazuje kouř z obydlených domků i mimo vánoční režim (jen pro srovnávací rendery a měření).

const NAMES := ["baseline", "A", "B", "C"]
## Pevný počet míst pro obláčky (2D i 3D: domky + lokomotivy). Volné místo se znovu použije po konci života obláčku.
const POOL := 144
const SILHOUETTES := 6
const COLUMNS := 3
const ROWS := 2
## Strana jedné buňky atlasu v pixelech.
const CELL := 96
## Plný vítr a stoupání ve 2D (px/s) a 3D (jednotky/s). Parametr `wind` je podíl z plného větru.
const WIND_2D := 20.0
const RISE_2D := 10.5
const WIND_3D := 0.36
const RISE_3D := 0.21
## Směr větru: vodorovně doleva (2D); ve 3D doleva a mírně dozadu, normalizováno.
const WIND_DIR_3D := Vector3(-0.9701, 0.0, -0.2425)
## Sekundární pohyb: jemné natáčení obláčku (rad/s) kolem horní polohy, aby horní světlo zůstalo nahoře.
const SPIN_MAX := 0.16
## Lokomotiva: jmenovitá rychlost pro plynulé bafání (px/s, shodné s Train.MAX_SPEED) a práh stání.
const LOCO_SPEED_REF := 150.0
const LOCO_IDLE_SPEED := 8.0
const LOCO_IDLE_INTERVAL := 2.7

## Parametry variant. `wind` je podíl plného větru, `irregular` podíl náhodné odchylky (intervaly vzniku,
## velikost, životnost, rychlost stoupání, natočení, otáčení, siluetu), `count` cílový počet současně
## viditelných obláčků na komín, `life` životnost v sekundách, `birth_2d` průměr při vzniku v px,
## `birth_3d` poloměr při vzniku ve 3D, `growth` konečná velikost vůči vzniku, `stretch` protažení podél větru.
const PARAMS := {
	"A": {"wind": 0.12, "irregular": 0.45, "count": 3.0, "life": 3.6, "birth_2d": Vector2(10.0, 13.0), "birth_3d": Vector2(0.15, 0.20), "growth": 1.6, "stretch": 0.0, "alpha": 0.88},
	"B": {"wind": 0.25, "irregular": 0.65, "count": 4.0, "life": 4.4, "birth_2d": Vector2(13.0, 17.0), "birth_3d": Vector2(0.20, 0.26), "growth": 2.5, "stretch": 0.0, "alpha": 0.88},
	"C": {"wind": 0.65, "irregular": 0.65, "count": 4.0, "life": 4.4, "birth_2d": Vector2(13.0, 17.0), "birth_3d": Vector2(0.20, 0.26), "growth": 2.5, "stretch": 0.62, "alpha": 0.88},
}

## Výběr a přepínač. Neplatný název se bere jako baseline a hlásí se chyba.
static var current := "B"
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
		"angle": randf_range(-0.42, 0.42) * irregular,
		"spin": randf_range(-SPIN_MAX, SPIN_MAX) * irregular,
		"sway": randf() * TAU,
		"sway_amp": randf_range(1.0, 2.0),
	}


## Interval vzniku obláčků u lokomotivy: při stání jemné zřídkavé bafnutí (~2,7 s),
## při jízdě se frekvence plynule zkracuje se skutečnou rychlostí (včetně 0,5× až 2×).
static func locomotive_interval(speed: float) -> float:
	if not is_variant(): return 0.0
	if speed <= LOCO_IDLE_SPEED: return LOCO_IDLE_INTERVAL
	var ratio := clampf(speed / LOCO_SPEED_REF, 0.14, 2.2)
	return clampf(0.36 / ratio, 0.18, LOCO_IDLE_INTERVAL)


static func locomotive_next_interval(speed: float) -> float:
	var p := params()
	if p.is_empty(): return 0.0
	return locomotive_interval(speed) * lerpf(1.0, randf_range(0.7, 1.3), p.irregular)


## Parametry nového obláčku pro lokomotivu. Stojící lokomotiva bafne zřídka menší a průhlednější
## obláček, jedoucí vytváří živější sled páry přímo nad komínkem.
static func spawn_locomotive(speed: float) -> Dictionary:
	var p := params()
	if p.is_empty(): return {}
	var irregular: float = p.irregular
	var standing := speed <= LOCO_IDLE_SPEED
	var ratio := clampf(speed / LOCO_SPEED_REF, 0.0, 2.0)
	var base_life := 2.6 if standing else lerpf(2.5, 2.1, clampf(ratio * 0.5, 0.0, 1.0))
	var life: float = base_life * lerpf(1.0, randf_range(0.85, 1.15), irregular)
	return {
		"life": life,
		"wind": p.wind * (0.75 if standing else 0.9) * lerpf(1.0, randf_range(0.7, 1.3), irregular),
		"rise": (0.75 if standing else lerpf(1.05, 1.4, clampf(ratio * 0.5, 0.0, 1.0))) * lerpf(1.0, randf_range(0.7, 1.3), irregular),
		"birth_2d": randf_range(8.5, 11.0) if standing else randf_range(11.0, 14.5),
		"birth_3d": randf_range(0.11, 0.15) if standing else randf_range(0.15, 0.20),
		"growth": 1.75 if standing else lerpf(1.85, 2.35, clampf(ratio, 0.0, 1.0)),
		"alpha": 0.56 if standing else 0.78,
		"aspect": lerpf(1.0, randf_range(0.84, 1.1), irregular),
		"cell": randi() % SILHOUETTES,
		"angle": randf_range(-0.42, 0.42) * irregular,
		"spin": randf_range(-SPIN_MAX, SPIN_MAX) * irregular,
		"sway": randf() * TAU,
		"sway_amp": randf_range(0.8, 1.6),
		"loco": true,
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


## One silhouette: a rich central core plus 4-6 unevenly arranged lobes merged via soft metaball field
## summation and smoothstep edges, covering ~75-82% of the cell with a clean transparent border so
## neighbouring atlas cells never bleed. Top-lit warm white fades softly to a warm grey-white underside.
static func _paint_cell(image: Image, cell: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001 + cell * 131
	var lobes: Array[Vector3] = [
		Vector3(0.5 + rng.randf_range(-0.04, 0.04), 0.52 + rng.randf_range(-0.03, 0.03), rng.randf_range(0.27, 0.31))
	]
	var lobe_count := 4 + (cell % 3)  # 4, 5, 6 lobes across the 6 silhouettes.
	var base_angle := rng.randf() * TAU
	for i in lobe_count:
		var angle := base_angle + (TAU * float(i) / float(lobe_count)) + rng.randf_range(-0.32, 0.32)
		var dist := rng.randf_range(0.16, 0.25)
		var radius := rng.randf_range(0.18, 0.26)
		# Keep lobes slightly fuller on top/sides and slightly lower/wider at the base.
		var lx := clampf(0.5 + cos(angle) * dist, 0.22, 0.78)
		var ly := clampf(0.50 + sin(angle) * dist * 0.88, 0.23, 0.73)
		radius = minf(radius, minf(minf(lx - 0.04, 0.96 - lx), minf(ly - 0.04, 0.96 - ly)))
		lobes.append(Vector3(lx, ly, radius))
	var density := PackedFloat32Array()
	density.resize(CELL * CELL)
	for y in CELL:
		var v := (y + 0.5) / CELL
		for x in CELL:
			var u := (x + 0.5) / CELL
			var field := 0.0
			for lobe in lobes:
				var d := Vector2(u - lobe.x, v - lobe.y).length() / lobe.z
				if d < 1.0:
					var k := 1.0 - d * d
					field += k * k
			# Softly flatten the underside and fade cleanly to 0 before the cell border.
			if v > 0.68:
				field *= clampf(1.0 - (v - 0.68) / 0.20, 0.0, 1.0)
			var border := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			field *= smoothstep(0.03, 0.10, border)
			density[y * CELL + x] = field
	# Warm grey-white underside, lighter warm white top edge: readable on snow, grass and evening sky.
	var warm_base := Color(0.66, 0.64, 0.61)
	var warm_top := Color(0.95, 0.945, 0.925)
	var left := (cell % COLUMNS) * CELL
	var top := (cell / COLUMNS) * CELL
	for y in CELL:
		var v := (y + 0.5) / CELL
		for x in CELL:
			var value: float = density[y * CELL + x]
			var alpha := smoothstep(0.03, 0.42, value)
			if alpha <= 0.0:
				image.set_pixel(left + x, top + y, Color(1, 1, 1, 0))
				continue
			var above: float = density[maxi(y - 3, 0) * CELL + x]
			var below: float = density[mini(y + 3, CELL - 1) * CELL + x]
			var slope_light := (below - above) * 0.65
			var vertical_light := (0.52 - v) * 0.75
			var light := clampf(0.56 + slope_light + vertical_light, 0.0, 1.0)
			var colour := warm_base.lerp(warm_top, light)
			image.set_pixel(left + x, top + y, Color(colour.r, colour.g, colour.b, alpha))
