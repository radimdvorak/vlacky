extends RefCounted
## Lokální předvolby zvuku v `user://audio.cfg`, odděleně od světa (vzor graphics.cfg).
## Zápis se slučuje s obsahem souboru a ukládá se atomicky (dočasný soubor + přejmenování).

const MusicCatalog := preload("res://scripts/music_catalog.gd")
const SECTION := "audio"
const DEFAULTS := {
	"music_enabled": true,
	"music_volume": 0.5,
	"music_last_volume": 0.5,
	"playlist_id": "auto",
	"sfx_volume": 1.0,
	"ambient_volume": 1.0,
}
## Hudební pole se přenesou ze starého `world.json` jen jednou, když `audio.cfg` ještě neexistuje.
const LEGACY_KEYS := ["music_enabled", "music_volume"]

var path := ""
var values: Dictionary = DEFAULTS.duplicate()
var dirty := false


## Načte soubor; chybějící nebo poškozený soubor znamená výchozí hodnoty. Vrací true, pokud soubor existoval a šel načíst.
func load_file(file: String) -> bool:
	path = file
	var config := ConfigFile.new()
	if config.load(file) != OK: return false
	for key in DEFAULTS:
		values[key] = _sanitize(key, config.get_value(SECTION, key, DEFAULTS[key]))
	dirty = false
	return true


func exists() -> bool:
	return not path.is_empty() and FileAccess.file_exists(path)


func set_value(key: String, value) -> void:
	if not DEFAULTS.has(key): return
	var clean = _sanitize(key, value)
	if values[key] == clean: return
	values[key] = clean
	dirty = true


## Jednorázový přenos hudebních polí z dřívějšího `world.json`; hodnoty `false` a `0` zůstávají.
func migrate(legacy: Dictionary) -> void:
	for key in LEGACY_KEYS:
		if legacy.has(key): set_value(key, legacy[key])
	if float(values.music_volume) > 0: set_value("music_last_volume", values.music_volume)
	dirty = true


## Uloží změněné hodnoty. Vrací chybu zápisu; při úspěchu je soubor nahrazen až po kompletním zápisu.
func flush() -> Error:
	if not dirty or path.is_empty(): return OK
	var config := ConfigFile.new()
	config.load(path)
	for key in DEFAULTS: config.set_value(SECTION, key, values[key])
	var temporary := path + ".tmp"
	var error := config.save(temporary)
	if error != OK: return error
	error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
		return error
	dirty = false
	return OK


## Herní efekty jdou na sběrnici SFX; jejich hlasitost se ovládá jen tam, relativní poměry zůstávají.
static func sfx_player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &"SFX"
	return player


## Hlasitost sběrnic SFX a Ambient; hudební sběrnici řídí Soundscape.
func apply_buses() -> void:
	_set_bus_volume(&"SFX", float(values.sfx_volume))
	_set_bus_volume(&"Ambient", float(values.ambient_volume))


static func _set_bus_volume(bus: StringName, value: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0: return
	AudioServer.set_bus_volume_db(index, -80.0 if value <= 0 else maxf(-80.0, linear_to_db(value)))


static func _sanitize(key: String, value):
	var fallback = DEFAULTS[key]
	if fallback is bool:
		return value if value is bool else fallback
	if key == "playlist_id":
		return value if value is String and MusicCatalog.has_playlist(value) else fallback
	if not (value is int or value is float) or not is_finite(float(value)): return fallback
	var number := clampf(float(value), 0.0, 1.0)
	if key == "music_last_volume" and number <= 0: return fallback
	return number
