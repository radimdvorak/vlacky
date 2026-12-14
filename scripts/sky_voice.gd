extends Node
## Volitelné namluvené české názvy oblohy (Etapa IV-D): krátké věty
## "To je <název>." z předem připravených OGG v `data/voice/<jazyk>/`.
## Hlas je jen doplněk; bez nahrávek a bez zapnutí se chová zcela tiše.
##
## Výchozí stav je vypnutý (`voice_enabled = false`): bez explicitního
## zapnutí přehrávač nic nepřehrává ani nenačítá (nevzniká ani
## AudioStreamPlayer). Zapnutí patří do rodičovského panelu Obloha
## (GraphicsSettings [sky] voice_enabled). Vlastník uzel zapne buď přímo
## property `voice_enabled`, nebo nastaví `settings_path` na graphics.cfg;
## platný klíč [sky] voice_enabled se pak při každém play() čte jen pro
## čtení a má přednost (klíč v sky_defaults doplní vedoucí s panelem).
##
## Hlas jde přes sběrnici SFX (`AudioSettings.sfx_player()`), takže
## respektuje hlasitost efektů z audio.cfg stejné jako ostatní zvuky;
## při ztlumené sběrnici play() nic nenačte ani nepřehrává. Stream se
## načítá až při potřebě do malé LRU cache (max. 8); chybějící soubor je
## tiché nic bez chyb v logu. Nová věta okamžitě zastaví předchozí
## (jediný přehrávač, žádné hromadění), opakování téhož klíče do
## 150 ms se ignoruje (debounce proti rychlému ťukání).
##
## Napojení (vedoucí, při výběru objektu): souhvězdí a asterismus berou
## `voice_key` přímo z deskriptoru; planety `"planet." + name_key`
## (name_key je body_key, např. "jupiter"), Měsíc klíč "moon", Slunce
## `safety.sun`; hvězdy mají name_key "hr<HR>" a mapují se tabulkou
## HR -> `star.*` v work/astronomical-sky-iv-voice.md.

const AudioSettings := preload("res://scripts/audio_settings.gd")
const BUS := &"SFX"
const STREAM_TYPE := "AudioStreamOggVorbis"
const DEBOUNCE_MSEC := 150
const CACHE_MAX := 8
const _KEY_CHARS := "abcdefghijklmnopqrstuvwxyz0123456789_."

## Jazyk nahrávek; cesta je res://data/voice/<language>/<voice_key>.ogg.
var language := "cs"
## Výchozí vypnuto: hlas se zapíná jen explicitně (panel Obloha).
var voice_enabled := false
## Volitelná cesta ke graphics.cfg; platný [sky] voice_enabled má přednost.
var settings_path := ""
## Vzniká až při prvním skutečném přehrání; testy a diagnostika ho čtou.
var player: AudioStreamPlayer = null

var _cache: Dictionary = {}  # "jazyk/klíč" -> AudioStream
var _cache_order: Array = []  # LRU pořadí, poslední je nejnovější
var _playing_key := ""
var _last_key := ""
var _last_start_msec := 0
var _has_started := false
var _started := 0  # počet skutečně spuštěných vět (testy)


## Zahraje větu pro voice_key. Vrací false (tiše) při vypnutém hlasu,
## ztlumené sběrnici SFX, debounce opakování téhož klíče nebo chybějící
## nahrávce; v těchto případech nic nenačítá a nevytváří přehrávač
## (kromě stop() při vypnutém hlasu/ztišení, pokud něco hraje).
func play(voice_key: String) -> bool:
	if not _valid_key(voice_key):
		return false
	if not _enabled() or _audio_muted():
		stop()
		return false
	var now := Time.get_ticks_msec()
	if _has_started and voice_key == _last_key \
			and now - _last_start_msec < DEBOUNCE_MSEC:
		return false
	var stream := _load(voice_key)
	if stream == null:
		return false
	if player == null:
		player = AudioSettings.sfx_player()
		player.finished.connect(_on_finished)
		add_child(player)
	player.stream = stream
	player.stop()
	player.play(0.0)
	_playing_key = voice_key
	_last_key = voice_key
	_last_start_msec = now
	_has_started = true
	_started += 1
	return true


## Zastaví přehrávanou větu a zruší debounce, takže lze hned hrát znovu.
func stop() -> void:
	if player != null and player.playing:
		player.stop()
	_playing_key = ""
	_last_key = ""
	_last_start_msec = 0
	_has_started = false


## True, když pro klíč existuje nahrávací soubor (bez načtení streamu).
func has_voice(voice_key: String) -> bool:
	return _valid_key(voice_key) and ResourceLoader.exists(_path(voice_key))


## True, právě když přehrávač skutečně hraje.
func is_playing() -> bool:
	return player != null and player.playing


## Právě hraný voice_key, jinak prázdný řetězec.
func playing_key() -> String:
	return _playing_key


func _on_finished() -> void:
	_playing_key = ""


func _path(voice_key: String) -> String:
	return "res://data/voice/%s/%s.ogg" % [language, voice_key]


func _enabled() -> bool:
	if settings_path != "":
		var config := ConfigFile.new()
		if config.load(settings_path) == OK \
				and config.has_section_key("sky", "voice_enabled"):
			var value = config.get_value("sky", "voice_enabled")
			if value is bool:
				return value
	return voice_enabled


func _audio_muted() -> bool:
	var index := AudioServer.get_bus_index(BUS)
	if index < 0:
		return false
	return AudioServer.is_bus_mute(index) \
		or AudioServer.get_bus_volume_db(index) <= -79.0


func _valid_key(voice_key: String) -> bool:
	if voice_key.is_empty() or voice_key.contains(".."):
		return false
	for ch in voice_key:
		if not _KEY_CHARS.contains(ch):
			return false
	return true


func _load(voice_key: String) -> AudioStream:
	var cache_key := language + "/" + voice_key
	if _cache.has(cache_key):
		_cache_order.erase(cache_key)
		_cache_order.append(cache_key)
		return _cache[cache_key]
	if not ResourceLoader.exists(_path(voice_key)):
		return null
	var stream := ResourceLoader.load(
		_path(voice_key), STREAM_TYPE, ResourceLoader.CACHE_MODE_REUSE
	) as AudioStreamOggVorbis
	if stream == null:
		return null
	stream.loop = false
	_cache[cache_key] = stream
	_cache_order.append(cache_key)
	while _cache_order.size() > CACHE_MAX:
		_cache.erase(_cache_order.pop_front())
	return stream
