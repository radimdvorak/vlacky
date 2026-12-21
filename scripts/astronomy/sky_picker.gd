extends RefCounted
## Touch picking over sky-object descriptors (Etapa IV-C): which object
## did a child's finger mean? Pure and node-free like the rest of
## scripts/astronomy/, so the whole ranking is testable headless with
## synthetic descriptors and no scene tree.
##
## Input (per tap): the world-space ray direction from the screen point
## (the explorer gets it from Camera3D.project_ray_normal), the
## descriptors of AstronomicalSky.visible_sky_objects(true, ...) and
## the vertical field of view with the screen height in pixels. Output:
## the chosen descriptor (a duplicate, input dictionaries are never
## mutated) or an empty dictionary when nothing was meant.
##
## Tolerance is angular: a finger covers roughly 48 px on a 1200 px
## tablet-height screen (the middle of the 40-56 px guidance), i.e.
## tolerance_deg = fov_deg * 48 / screen_height_px. At FOV 60 and 1200 px
## that is 2.4 degrees either side of the point. A visible disc counts
## with its radius (a descriptor may carry "angular_radius_deg" - the
## explorer fills it for the Moon and the Sun; a planet or star is a
## point). Descriptors below the observer's horizon are never
## candidates, and stars fainter than the magnitude limit (default
## 3.0, so the named bright stars stay reachable) never are either.
##
## Ranking is deterministic. Point groups beat area ones: Moon/planet
## first, then bright stars and the Sun, then constellations. Inside a
## group the nearer candidate wins, with a small brightness bonus
## (0.25 deg per magnitude, clamped) so an equally near bright object
## beats a faint one. Repeating a tap on the same spot cycles through
## the ranked candidates (`cycle` index, modulo the candidate count) -
## the explorer owns the tap history, this module only ranks.
##
## Constellations (Etapa IV-A, wired by the lead later) join as
## descriptors of kind "constellation" carrying a reference "dir" and
## their approximate "angular_radius_deg"; they rank below every point
## object and are candidates while the ray passes within
## radius + tolerance of the reference direction.
##
## Occlusion by terrain and buildings is NOT decided here: this module
## is pure geometry over descriptors. The explorer filters the ranked
## list through VehiclePick.occludes (mesh raycasts over the static
## scenery) before presenting the choice; see
## work/astronomical-sky-iv-explorer.md.

## Brightest stars a child's tap may reach by default (Vmag).
const DEFAULT_STAR_MAG_LIMIT := 3.0
## Finger width in pixels at a 1200 px screen height (see tolerance_deg).
const FINGER_PX_AT_1200 := 48.0
## Degrees of score bonus per magnitude of brightness (see header).
const MAG_BONUS_PER_MAG := 0.25
## Ranking groups, best first.
const GROUP_BODY := 0
const GROUP_POINT := 1
const GROUP_CONSTELLATION := 2

## Czech display names by descriptor name_key (the body's/exact key the
## descriptors carry: planet body keys, "sun"/"moon", star "hr<HR id>").
## Only consulted when the optional names preference is on; the default
## exploration is picture-only, no text. HR numbers are the Yale Bright
## Star Catalogue numbers the HYG catalog carries in its hr column.
const NAMES := {
	"sun": "Slunce",
	"moon": "Měsíc",
	"mercury": "Merkur",
	"venus": "Venuše",
	"mars": "Mars",
	"jupiter": "Jupiter",
	"saturn": "Saturn",
	"uranus": "Uran",
	"neptune": "Neptun",
	"earth": "Země",
	"m45": "Plejády",
	"hr424": "Polárka",
	"hr2491": "Sirius",
	"hr7001": "Vega",
	"hr5340": "Arktur",
	"hr1708": "Kapela",
	"hr1713": "Rigel",
	"hr2061": "Betelgeuze",
	"hr2943": "Prokyon",
	"hr1457": "Aldebaran",
	"hr7557": "Altair",
	"hr7924": "Deneb",
	"hr3982": "Regulus",
	"hr5056": "Spika",
	"hr6134": "Antares",
	"hr2891": "Kastor",
	"hr2990": "Pollux",
}


## Czech name for a descriptor name_key, "" when unknown (the common
## case for stars beyond the named sixteen).
static func display_name(name_key: String) -> String:
	return str(NAMES.get(name_key, ""))


## Angular tap tolerance in degrees: a 48 px finger on a screen of the
## given height, spread over the vertical field of view. Screen height
## is in the same pixels as the finger guidance (physical or logical -
## only the ratio matters).
static func tolerance_deg(fov_deg: float, screen_height_px: float) -> float:
	if screen_height_px <= 0.0 or fov_deg <= 0.0:
		return 0.0
	return fov_deg * FINGER_PX_AT_1200 / screen_height_px


## Angle between two directions in degrees; a zero vector never matches.
static func angular_distance_deg(a: Vector3, b: Vector3) -> float:
	if a.length_squared() <= 0.0 or b.length_squared() <= 0.0:
		return 180.0
	return rad_to_deg(a.normalized().angle_to(b.normalized()))


## Ranking group of a descriptor kind, -1 for kinds that never pick.
## Asterisms (kind "asterism", e.g. the Big Dipper / Velký vůz over
## Ursa Major) deliberately never pick on their own (review P2 #9):
## a tap in their area selects the containing constellation (UMa)
## through its own radius instead, so the child is never told a
## part-name where the whole figure belongs.
static func group_of(kind: String) -> int:
	match kind:
		"moon", "planet":
			return GROUP_BODY
		"star", "sun":
			return GROUP_POINT
		"constellation":
			return GROUP_CONSTELLATION
		"asterism":
			return -1
		_:
			return -1


## Effective angular radius of a descriptor: its own
## "angular_radius_deg" (or the shorter "radius_deg") when positive,
## else 0 (a point).
static func angular_radius_of(descriptor: Dictionary) -> float:
	var radius := float(descriptor.get("angular_radius_deg", descriptor.get("radius_deg", 0.0)))
	return radius if radius > 0.0 else 0.0


## All candidates for a ray, best first. Each entry wraps the original
## descriptor (not copied) with "distance_deg" (centre angle),
## "effective_deg" (past the disc radius), "score" and "group" - enough
## for tests, diagnostics and the explorer's occlusion filter.
static func ranked_candidates(dir: Vector3, descriptors: Array, tolerance: float, max_star_mag := DEFAULT_STAR_MAG_LIMIT) -> Array:
	var out: Array = []
	if dir.length_squared() <= 0.0 or tolerance < 0.0:
		return out
	var unit := dir.normalized()
	for entry in descriptors:
		if not entry is Dictionary:
			continue
		var descriptor: Dictionary = entry
		var candidate := _candidate(unit, descriptor, tolerance, max_star_mag)
		if not candidate.is_empty():
			out.append(candidate)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["group"]) != int(b["group"]):
			return int(a["group"]) < int(b["group"])
		if not is_equal_approx(float(a["score"]), float(b["score"])):
			return float(a["score"]) < float(b["score"])
		if not is_equal_approx(float(a["distance_deg"]), float(b["distance_deg"])):
			return float(a["distance_deg"]) < float(b["distance_deg"])
		return str(a["descriptor"].get("id", "")) < str(b["descriptor"].get("id", "")))
	return out


## The candidate at `cycle` in the ranking (modulo the count), or {}
## when the tap meant empty sky. Inputs are never mutated; the result
## is a duplicate of the winning descriptor.
static func pick(dir: Vector3, descriptors: Array, fov_deg: float, screen_height_px: float, cycle := 0, max_star_mag := DEFAULT_STAR_MAG_LIMIT) -> Dictionary:
	return pick_with_tolerance(dir, descriptors, tolerance_deg(fov_deg, screen_height_px), cycle, max_star_mag)


## Same, with an explicit angular tolerance in degrees.
static func pick_with_tolerance(dir: Vector3, descriptors: Array, tolerance: float, cycle := 0, max_star_mag := DEFAULT_STAR_MAG_LIMIT) -> Dictionary:
	var ranked := ranked_candidates(dir, descriptors, tolerance, max_star_mag)
	if ranked.is_empty():
		return {}
	var chosen: Dictionary = ranked[posmod(cycle, ranked.size())]
	return (chosen["descriptor"] as Dictionary).duplicate()


static func _candidate(unit: Vector3, descriptor: Dictionary, tolerance: float, max_star_mag: float) -> Dictionary:
	var kind := str(descriptor.get("kind", ""))
	var group := group_of(kind)
	if group < 0:
		return {}
	if descriptor.has("visible") and not bool(descriptor["visible"]):
		return {}
	# A near-new Moon covered by the drawn Sun disc is not drawn
	# and must not win a tap over the Sun (review P2-2; the flag
	# comes from AstronomicalSky's shared cover decision).
	if bool(descriptor.get("covered_by_sun", false)):
		return {}
	var dir_value = descriptor.get("dir", Vector3.ZERO)
	if not dir_value is Vector3:
		return {}
	var target: Vector3 = dir_value
	if target.length_squared() <= 0.0:
		return {}
	target = target.normalized()
	# Below the observer's horizon nothing is reachable, by altitude
	# when the descriptor carries one (the Sun/Moon/stars do) or by the
	# direction itself.
	if descriptor.has("alt_deg"):
		if float(descriptor["alt_deg"]) <= 0.0:
			return {}
	elif target.y <= 0.0:
		return {}
	var vmag := float(descriptor.get("vmag", 0.0))
	var has_vmag := descriptor.has("vmag")
	if kind == "star" and has_vmag and vmag > max_star_mag:
		return {}
	var radius := angular_radius_of(descriptor)
	if kind == "constellation" and radius <= 0.0:
		return {}
	var distance := angular_distance_deg(unit, target)
	var effective := maxf(0.0, distance - radius)
	if effective > tolerance:
		return {}
	var score := effective
	if kind == "constellation":
		score += 0.5
	elif has_vmag:
		score += MAG_BONUS_PER_MAG * clampf(vmag, -4.0, 3.0)
	return {
		"descriptor": descriptor,
		"distance_deg": distance,
		"effective_deg": effective,
		"score": score,
		"group": group,
	}
