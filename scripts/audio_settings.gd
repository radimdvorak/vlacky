extends RefCounted
## Lokální předvolby zvuku v `user://audio.cfg`, odděleně od světa (vzor graphics.cfg).
## Zápis se slučuje s obsahem souboru. Nový obsah se nejdřív zapíše do `audio.cfg.tmp` a přečte zpět;
## platný hlavní soubor se přesune do `audio.cfg.bak` a teprve pak se na jeho místo přejmenuje nový.
## Při čtení se bere hlavní soubor, a když chybí nebo je poškozený, dočasný nebo zálohovaný.

const MusicCatalog := preload("res://scripts/music_catalog.gd")
const SECTION := "audio"
const DEFAULTS := {
	"music_enabled": true,
	"music_volume": 0.5,
	"music_last_volume": 0.5,
	"playlist_id": "auto",
	"sfx_volume": 1.0,
	"ambient_volume": 1.0,
	"drive_sounds_enabled": true,
	"ambient_sounds_enabled": true,
}
## Hudební pole se přenesou ze starého `world.json` jen jednou, když `audio.cfg` ještě neexistuje.
const LEGACY_KEYS := ["music_enabled", "music_volume"]

var path := ""
var values: Dictionary = DEFAULTS.duplicate()
var dirty := false


## Načte soubor; chybějící nebo poškozený soubor znamená výchozí hodnoty. Vrací true, pokud se některý
## z kandidátů (hlavní, dočasný, záložní) podařilo načíst.
func load_file(file: String) -> bool:
	path = file
	var config := _newest_valid()
	if config == null: return false
	for key in DEFAULTS:
		values[key] = _sanitize(key, config.get_value(SECTION, key, DEFAULTS[key]))
	dirty = false
	return true


## Existuje některý soubor nastavení, i jen záložní nebo dočasný (po přerušeném zápisu).
func exists() -> bool:
	if path.is_empty(): return false
	for candidate in _candidates():
		if FileAccess.file_exists(candidate): return true
	return false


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


## Uloží změněné hodnoty. Vrací chybu zápisu; při chybě zůstává dříve platný soubor na místě.
func flush() -> Error:
	if not dirty or path.is_empty(): return OK
	var config := _newest_valid()
	if config == null: config = ConfigFile.new()
	for key in DEFAULTS: config.set_value(SECTION, key, values[key])
	var text := config.encode_to_text()
	var temporary := path + ".tmp"
	var backup := path + ".bak"
	var error := _write_text(temporary, text)
	if error != OK: return error
	# Ověření čtením: dočasný soubor musí obsahovat přesně to, co se má uložit.
	if FileAccess.get_file_as_string(temporary) != text:
		DirAccess.remove_absolute(temporary)
		return ERR_FILE_CORRUPT
	# Zálohu pořizujeme jen z platného hlavního souboru; poškozený se nepřepisuje do zálohy.
	# Když se záloha nepodaří, zůstává hlavní soubor a nový obsah jde dál přes ověřený dočasný soubor.
	if _readable(path): DirAccess.rename_absolute(path, backup)
	error = DirAccess.rename_absolute(temporary, path)
	if error != OK: return error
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


func _candidates() -> Array:
	return [path, path + ".tmp", path + ".bak"]


## Prvního kandidáta, který jde přečíst jako ConfigFile; hlavní soubor má přednost.
func _newest_valid() -> ConfigFile:
	for candidate in _candidates():
		var config := _read(candidate)
		if config != null: return config
	return null


static func _read(file: String) -> ConfigFile:
	if not FileAccess.file_exists(file): return null
	# An empty file is what a crash leaves behind after truncating the old settings: it is damaged, not blank.
	if FileAccess.get_file_as_string(file).strip_edges().is_empty(): return null
	var config := ConfigFile.new()
	return config if config.load(file) == OK else null


static func _readable(file: String) -> bool:
	return _read(file) != null


## Zápis přes FileAccess, aby se dala ověřit každá chyba (ConfigFile.save chyby zápisu nevrací).
static func _write_text(file: String, text: String) -> Error:
	var handle := FileAccess.open(file, FileAccess.WRITE)
	if handle == null: return FileAccess.get_open_error()
	handle.store_string(text)
	handle.flush()
	var error := handle.get_error()
	handle.close()
	return error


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
