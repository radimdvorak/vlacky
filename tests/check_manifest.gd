extends RefCounted
## Volitelný manifest kontrol: zapíná se jen prostředím VLACKY_CHECK_MANIFEST=<adresář> (nebo <soubor>.json).
## Bez zapnutí jen jednou přečte prostředí a žádnou kontrolu ani výsledek nemění.
## Formát jednoho souboru sady je popsán v work/testing-productivity/README.md.

const Main := preload("res://scripts/main.gd")
const FORMAT := "vlacky-check-manifest-suite/1"
## Měření času se mezi běhy mění; tyto části labelu nahradíme zástupným znakem <num>.
## Ostatní čísla (souřadnice, počty, verze) zůstávají součástí stabilního identifikátoru.
const NORMALIZATION_RULES := [
	["median [-+]?[0-9]+(?:\\.[0-9]+)? us", "median <num> us"],
	["got [-+]?[0-9]+(?:\\.[0-9]+)? ms", "got <num> ms"],
	["wall [0-9]+ ms", "wall <num> ms"],
	["limit [0-9]+, wall", "limit <num>, wall"],
	["in [-+]?[0-9]+(?:\\.[0-9]+)? s real", "in <num> s real"],
	["bound [0-9]+, about", "bound <num>, about"],
	["evaluates [0-9]+ ephemeris samples", "evaluates <num> ephemeris samples"],
	["x100 clock runs [0-9]+ body updates", "x100 clock runs <num> body updates"],
	["in 60 steps \\(got [0-9]+\\)", "in 60 steps (got <num>)"],
	["rebuilds [0-9]+ times in 40 steps", "rebuilds <num> times in 40 steps"],
	["no new ephemeris \\(got [0-9]+\\)", "no new ephemeris (got <num>)"],
	["evaluates no ephemeris \\(got [0-9]+\\)", "evaluates no ephemeris (got <num>)"],
	["inside the real window \\(got [0-9]+\\)", "inside the real window (got <num>)"],
	["stays throttled \\(got [0-9]+\\)", "stays throttled (got <num>)"],
	["next pair \\(got [0-9]+\\)", "next pair (got <num>)"],
	["quickly \\([0-9]+ ms\\)", "quickly (<num> ms)"],
	["finishes \\([0-9]+ ms\\)", "finishes (<num> ms)"],
	["@Node2D@[0-9]+:<Node2D#[0-9]+>", "@Node2D:<Node2D>"],
	["in place \\([0-9]+ creates, [0-9]+ updates\\)", "in place (<num> creates, <num> updates)"],
	["\\(snapshot \\{.*\\}\\)", "(snapshot <state>)"],
	["advances with the travelled distance \\([0-9.]+ -> [0-9.]+\\)", "advances with the travelled distance (<num> -> <num>)"],
	["DTO bob \\(peak [0-9.]+ m\\)", "DTO bob (peak <num> m)"],
	["full strength \\(residual [0-9.]+ m\\)", "full strength (residual <num> m)"],
	["\\(max slots seen [0-9]+\\)", "(max slots seen <num>)"],
	["JD forward \\(count [0-9]+, step [0-9.]+ s\\)", "JD forward (count <num>, step <num> s)"],
	["no synchronous sun_events \\(sync count [0-9]+, warm-up [0-9]+\\)", "no synchronous sun_events (sync count <num>, warm-up <num>)"],
	["\\(@Button@[0-9]+\\)", "(@Button@<num>)"],
	["\\(\\[[0-9]+, [0-9]+, [0-9]+\\] -> \\[[0-9]+, [0-9]+, [0-9]+\\]\\)", "(<lods> -> <lods>)"],
	["box-style cache stays within its limit \\([0-9]+\\)", "box-style cache stays within its limit (<num>)"],
	["\\(id [0-9]+ -> [0-9]+\\)", "(id <num> -> <num>)"],
	["never the same piece twice in a row \\([0-9]+ of 100\\)", "never the same piece twice in a row (<num> of 100)"],
]

static var _normalizers: Array = []
static var _normalizers_ready := false

var _enabled := false
var _suite := ""
var _mode := "full"
var _commit = null
var _profiles: Dictionary = {}
var _group := ""
var _labels: Array = []
var _label_index: Dictionary = {}
var _raw_labels: Array = []
var _raw_index: Dictionary = {}
var _groups: Array = []
var _group_index: Dictionary = {}
var _checks: Array = []
var _fixtures: Array = []
var _suite_fixture_recorded := false
var _written := false


func _init() -> void:
	var target := OS.get_environment("VLACKY_CHECK_MANIFEST")
	if target.is_empty():
		return
	_enabled = true
	_suite = OS.get_environment("VLACKY_CHECK_SUITE")
	if _suite.is_empty():
		_suite = _derive_suite()
	_group = _suite
	var mode_value := OS.get_environment("VLACKY_CHECK_MODE")
	if not mode_value.is_empty():
		_mode = mode_value
	var commit_value := OS.get_environment("VLACKY_CHECK_COMMIT")
	if not commit_value.is_empty():
		_commit = commit_value
	var profiles_raw := OS.get_environment("VLACKY_CHECK_PROFILES")
	if not profiles_raw.is_empty():
		var parsed = JSON.parse_string(profiles_raw)
		if parsed is Dictionary:
			var keys: Array = parsed.keys()
			keys.sort()
			for key in keys:
				_profiles[String(key)] = parsed[key]


func enabled() -> bool:
	return _enabled


func suite() -> String:
	return _suite


static func _derive_suite() -> String:
	var args := OS.get_cmdline_args()
	for index in args.size():
		if args[index] == "--script" and index + 1 < args.size():
			var base := String(args[index + 1]).get_file().get_basename()
			if base.ends_with("_test"):
				return base.trim_suffix("_test")
			return base
	return "unknown"


static func _ensure_normalizers() -> void:
	if _normalizers_ready:
		return
	_normalizers_ready = true
	for rule in NORMALIZATION_RULES:
		var regex := RegEx.new()
		if regex.compile(rule[0]) == OK:
			_normalizers.append([regex, rule[1]])


static func normalize_label(raw: String) -> String:
	_ensure_normalizers()
	var normalized := raw
	for entry in _normalizers:
		normalized = (entry[0] as RegEx).sub(normalized, entry[1], true)
	return normalized


## Deterministický podpis sdílené fixtury: statická část světa (hash) + nastavení světa,
## pohledu a kamery + počty entit. Živé hodnoty, které se mění každým snímkem simulace
## (pozice vlaků/aut/kamery v pohybu, day_progress, season_auto_remaining, fáze houpačky
## a kolotoče), jsou vědomě vynechané, aby byl podpis mezi běhy stejný.
static func fixture_signature(world) -> Dictionary:
	if world == null or not is_instance_valid(world):
		return {"world": "none"}
	var snapshot: Dictionary = Main.WorldStore.capture(world)
	var static_world := {}
	for key in ["version", "tracks", "stations", "switches", "landscape", "streams", "lakes", "pools", "generated_ground", "roads", "forest_roads", "road_signs", "walkways", "loose_wagons"]:
		static_world[key] = snapshot.get(key, null)
	var features: Array = []
	for record in snapshot.get("features", []):
		var copy: Dictionary = (record as Dictionary).duplicate(true)
		# Houpačka a kolotoč se v čase natáčí a záhon roste (animace simulace), do statického podpisu nepatří.
		copy.erase("swing")
		copy.erase("carousel")
		copy.erase("growth")
		features.append(copy)
	static_world["features"] = features
	var world_hash := JSON.stringify(static_world, "", true).sha256_text()
	var trains: Array = []
	for train in world._trains:
		trains.append({"track": world._tracks.find(train.track), "wagons": train.cars.size() - 1})
	var car_kinds: Array = []
	for car in world._cars:
		car_kinds.append(String(car.kind))
	var view_info = null
	var view_mode = world.view_mode
	if view_mode != null:
		view_info = {"mode": int(view_mode.mode), "preparing": bool(view_mode.preparing), "in_3d": bool(world.in_3d())}
	var counts := {
		"tracks": world._tracks.size(),
		"trains": world._trains.size(),
		"cars": world._cars.size(),
		"cargo": world._cargo.size(),
		"boats": world._boats.size(),
		"features": world._features.size(),
		"stations": world._stations.size(),
		"switches": world._switches.size(),
		"loose_wagons": world._loose_wagons.size(),
	}
	return {
		"world": world_hash,
		"day_phase": String(world._day_phase),
		"season": String(world._season),
		"season_auto": bool(world._season_auto),
		"weather": String(world._weather),
		"christmas": bool(world._christmas),
		"appearance": String(world._appearance.mode),
		"tool": int(world._tool),
		"paused": bool(world.simulation_paused),
		"shadows": bool(world.shadows_3d),
		"performance_info": bool(world.performance_info),
		"chase_camera": bool(world.chase_camera),
		"battery_saver": bool(world.battery_saver),
		"grid": bool(world._toolbar.grid_enabled),
		"magnet": bool(world._toolbar.magnet_enabled),
		"camera": [snappedf(world._camera.position.x, 0.001), snappedf(world._camera.position.y, 0.001), snappedf(world._camera.zoom.x, 0.001)],
		"view": view_info,
		"counts": counts,
		"trains": trains,
		"cars": car_kinds,
	}


func set_group(group_name: String) -> void:
	if _enabled:
		_group = group_name


func record(ok: bool, raw_label: String) -> void:
	if not _enabled:
		return
	var normalized := normalize_label(raw_label)
	var label_id := int(_label_index.get(normalized, -1))
	if label_id < 0:
		label_id = _labels.size()
		_label_index[normalized] = label_id
		_labels.append(normalized)
	var raw_id := -1
	if raw_label != normalized:
		raw_id = int(_raw_index.get(raw_label, -1))
		if raw_id < 0:
			raw_id = _raw_labels.size()
			_raw_index[raw_label] = raw_id
			_raw_labels.append(raw_label)
	var group_id := int(_group_index.get(_group, -1))
	if group_id < 0:
		group_id = _groups.size()
		_group_index[_group] = group_id
		_groups.append(_group)
	_checks.append([group_id, label_id, 0 if ok else 1, raw_id])


func record_suite_fixture(world) -> void:
	if not _enabled or _suite_fixture_recorded:
		return
	fixture("suite-start", fixture_signature(world))


func fixture(stage: String, signature: Dictionary) -> void:
	if not _enabled:
		return
	if stage == "suite-start":
		if _suite_fixture_recorded:
			return
		_suite_fixture_recorded = true
	var entry := {"stage": stage, "group": _suite if stage == "suite-start" else _group}
	for key in signature:
		entry[key] = signature[key]
	_fixtures.append(entry)


func finish() -> void:
	if not _enabled or _written:
		return
	_written = true
	var target := OS.get_environment("VLACKY_CHECK_MANIFEST")
	var path := target
	if target.to_lower().ends_with(".json"):
		if FileAccess.file_exists(target):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(target))
			if not (parsed is Dictionary) or String(parsed.get("suite", "")) != _suite:
				push_error("VLACKY_CHECK_MANIFEST file path '%s' already belongs to another suite or is not a suite manifest; use a directory for multiple suites." % target)
				return
	else:
		DirAccess.make_dir_recursive_absolute(target)
		path = target.path_join(_suite + ".json")
	var passed := 0
	for check in _checks:
		if int(check[2]) == 0:
			passed += 1
	var payload := {
		"format": FORMAT,
		"suite": _suite,
		"mode": _mode,
		"commit": _commit,
		"profiles": _profiles,
		"groups": _groups,
		"labels": _labels,
		"rawLabels": _raw_labels,
		"checks": _checks,
		"fixtures": _fixtures,
		"count": _checks.size(),
		"passed": passed,
		"failed": _checks.size() - passed,
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write check manifest: " + path)
		return
	file.store_string(JSON.stringify(payload))
	file.close()
