extends Node
## Volitelné namluvené české názvy oblohy (Etapa IV-D): krátké věty
## "To je <název>." z předem připravených OGG v `data/voice/<jazyk>/`.
## Hlas je jen doplněk; bez nahrávek a bez zapnutí se chová zcela tiše.
##
## Výchozí stav je vypnutý (`voice_enabled = false`): bez explicitního
## zapnutí přehrávač nic nepřehrává ani nenačítá (nevzniká ani
## AudioStreamPlayer). Zapnutí patří do rodičovského panelu Obloha
## (GraphicsSettings [sky] voice_enabled). Vlastník (Sky Explorer)
## synchronizuje property `voice_enabled` z živé SkyState preference
## před každým play(); tento soubor žádný ConfigFile nečte.
##
## Hlas jde přes sběrnici SFX (`AudioSettings.sfx_player()`), takže
## respektuje hlasitost efektů z audio.cfg stejné jako ostatní zvuky;
## při ztlumené sběrnici play() nic nenačte ani nepřehrává. Stream se
## načítá až při potřebě do malé LRU cache (max. 8); chybějící soubor je
## tiché nic bez chyb v logu. Nová věta okamžitě zastaví předchozí
## (jediný přehrávač, žádné hromadění), opakování téhož klíče do
## 150 ms se ignoruje (debounce proti rychlému ťukání).
##
## Načítání je asynchronní (IV-E výkon: synchronní načtení OGG stálo na
## PC 13–22 ms při každém novém výběru): nahrávka z cache hraje hned,
## jinak play() spustí `ResourceLoader.load_threaded_request` a věta
## zazní až po načtení. Čeká vždy nejvýš jeden požadavek; novější
## výběr (i stop()) zruší přání staršího, takže zastaralá nahrávka
## nikdy nezazní – dokončené načtení se jen uloží do cache. `_process`
## běží jen během čekání. Testy smějí načítat synchronně (`load_sync`).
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

## Deskriptor hvězdy (name_key "hr<HR>") -> klíč nahrávky pro 16
## pojmenovaných jasných hvězd (work/astronomical-sky-iv-voice.md §3;
## HR čísla ověřena proti HYG katalogu).
const STAR_VOICE_KEYS := {
	"hr424": "star.polaris",
	"hr2491": "star.sirius",
	"hr7001": "star.vega",
	"hr5340": "star.arcturus",
	"hr1708": "star.capella",
	"hr1713": "star.rigel",
	"hr2061": "star.betelgeuse",
	"hr2943": "star.procyon",
	"hr1457": "star.aldebaran",
	"hr7557": "star.altair",
	"hr7924": "star.deneb",
	"hr3982": "star.regulus",
	"hr5056": "star.spica",
	"hr6134": "star.antares",
	"hr2891": "star.castor",
	"hr2990": "star.pollux",
}

## Jazyk nahrávek; cesta je res://data/voice/<language>/<voice_key>.ogg.
var language := "cs"
## Výchozí vypnuto: hlas se zapíná jen explicitně (panel Obloha);
## vlastník sem před play() zapíše živou SkyState preferenci.
var voice_enabled := false
## Vzniká až při prvním skutečném přehrání; testy a diagnostika ho čtou.
var player: AudioStreamPlayer = null

var _cache: Dictionary = {}  # "jazyk/klíč" -> AudioStream
var _cache_order: Array = []  # LRU pořadí, poslední je nejnovější
var _playing_key := ""
var _last_key := ""
var _last_start_msec := 0
var _has_started := false
var _started := 0  # počet skutečně spuštěných vět (testy)
## Synchronní načítání (testy a nástroje); hra načítá na pozadí.
var load_sync := false
var _wanted_key := ""  # věta, která zazní po načtení ("" = žádná)
var _pending_key := ""  # klíč právě načítaný na pozadí (nejvýš jeden)
var _pending_path := ""
var _pending_language := ""  # jazyk z okamžiku požadavku (klíč cache)
var load_requests := 0  # počet spuštěných asynchronních načtení (testy)


func _ready() -> void:
	set_process(not _pending_key.is_empty())


## Zahraje větu pro voice_key: z cache hned, jinak po načtení na
## pozadí (true = věta hraje nebo zazní po načtení). Vrací false (tiše)
## při vypnutém hlasu, ztlumené sběrnici SFX, debounce opakování téhož
## klíče, téže čekající větě nebo chybějící nahrávce; v těchto
## případech nic nenačítá a nevytváří přehrávač (kromě stop() při
## vypnutém hlasu/ztišení, pokud něco hraje nebo čeká).
func play(voice_key: String) -> bool:
	if not _valid_key(voice_key):
		return false
	if not _effective_enabled() or _audio_muted():
		stop()
		return false
	var now := Time.get_ticks_msec()
	if _has_started and voice_key == _last_key \
			and now - _last_start_msec < DEBOUNCE_MSEC:
		return false
	if voice_key == _wanted_key:
		return false
	# Každý nový výběr ruší přání staršího (zastaralá věta nezazní).
	_wanted_key = ""
	var cache_key := language + "/" + voice_key
	if _cache.has(cache_key) or load_sync:
		var stream := _load(voice_key)
		if stream == null:
			return false
		_start(voice_key, stream)
		return true
	if not ResourceLoader.exists(_path(voice_key)):
		return false
	# Předchozí věta patří ke staršímu výběru: hned ztichne.
	if player != null and player.playing:
		player.stop()
	_playing_key = ""
	# Přerušená věta už neblokuje debounce: návrat k ní (A → B → A)
	# ji zahraje znovu a zruší čekání na B.
	_last_key = ""
	_has_started = false
	_wanted_key = voice_key
	if _pending_key.is_empty():
		_request(voice_key)
	return true


## Spustí načtený stream na jediném přehrávači (nahradí předchozí větu).
func _start(voice_key: String, stream: AudioStream) -> void:
	var now := Time.get_ticks_msec()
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


func _request(voice_key: String) -> void:
	var path := _path(voice_key)
	if ResourceLoader.load_threaded_request(path, STREAM_TYPE) != OK:
		_wanted_key = ""
		return
	_pending_key = voice_key
	_pending_path = path
	_pending_language = language
	load_requests += 1
	set_process(true)


## Čekání na načtení (jen během něj): hotová nahrávka jde do cache
## a zazní jen tehdy, když je pořád tou žádanou větou; jiná žádaná věta
## se pak načte jako další (nejvýš jeden požadavek najednou).
func _process(_delta: float) -> void:
	if _pending_key.is_empty():
		set_process(false)
		return
	if ResourceLoader.load_threaded_get_status(_pending_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_collect_pending()


## Dokončí čekající načtení (blokuje jen, dokud ještě běží: testy,
## nástroje a odchod ze stromu) a provede totéž co _process.
func finish_pending() -> void:
	while not _pending_key.is_empty():
		_collect_pending()


func _collect_pending() -> void:
	var key := _pending_key
	var path := _pending_path
	var request_language := _pending_language
	_pending_key = ""
	_pending_path = ""
	_pending_language = ""
	var stream: AudioStreamOggVorbis = null
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		stream = ResourceLoader.load_threaded_get(path) as AudioStreamOggVorbis
	if stream != null:
		stream.loop = false
		_remember(request_language + "/" + key, stream)
	if _wanted_key.is_empty():
		set_process(false)
		return
	if not _effective_enabled() or _audio_muted():
		_wanted_key = ""
		set_process(false)
		return
	var wanted := _wanted_key
	var cache_key := language + "/" + wanted
	if _cache.has(cache_key):
		_wanted_key = ""
		_start(wanted, _cache[cache_key])
		set_process(false)
	elif wanted == key:
		# Nahrávka se nenačetla: tiché nic.
		_wanted_key = ""
		set_process(false)
	else:
		_request(wanted)


## Klíč věty, která čeká na načtení ("" = žádná).
func wanted_key() -> String:
	return _wanted_key


func _exit_tree() -> void:
	# Požadavek na pozadí je nutné vyzvednout, jinak ho loader drží.
	_wanted_key = ""
	finish_pending()


## Zastaví přehrávanou větu, zruší čekající větu (načítání na pozadí
## doběhne jen do cache) a zruší debounce, takže lze hned hrát znovu.
func stop() -> void:
	if player != null and player.playing:
		player.stop()
	_wanted_key = ""
	_playing_key = ""
	_last_key = ""
	_last_start_msec = 0
	_has_started = false


## True, když pro klíč existuje nahrávací soubor (bez načtení streamu).
## In a non-Czech effective language the recordings stay silent (they
## are Czech sentences), so nothing exists to play there either.
func has_voice(voice_key: String) -> bool:
	return _czech_effective() and _valid_key(voice_key) and ResourceLoader.exists(_path(voice_key))


## True, právě když přehrávač skutečně hraje.
func is_playing() -> bool:
	return player != null and player.playing


## Právě hraný voice_key, jinak prázdný řetězec.
func playing_key() -> String:
	return _playing_key


## Mapování deskriptoru výběru na voice_key nahrávky dle §3
## work/astronomical-sky-iv-voice.md: souhvězdí/asterismus přímo
## (voice_key deskriptoru), planeta "planet."+name_key, Měsíc "moon",
## Slunce jen varovná věta "safety.sun" (nikdy se neříká jeho jméno
## jako cíl), pojmenované hvězdy tabulkou STAR_VOICE_KEYS.
## Neznámé druhy a hvězdy mimo tabulku vrací "" (tiché nic).
static func voice_key_for(descriptor: Dictionary) -> String:
	match str(descriptor.get("kind", "")):
		"constellation", "asterism":
			var key := str(descriptor.get("voice_key", ""))
			if key.is_empty():
				key = str(descriptor.get("name_key", ""))
			return key
		"planet":
			var name_key := str(descriptor.get("name_key", descriptor.get("body_key", "")))
			return "planet." + name_key if not name_key.is_empty() else ""
		"moon":
			return "moon"
		"sun":
			return "safety.sun"
		"star":
			return str(STAR_VOICE_KEYS.get(str(descriptor.get("name_key", "")), ""))
		_:
			return ""


func _on_finished() -> void:
	_playing_key = ""


func _path(voice_key: String) -> String:
	return "res://data/voice/%s/%s.ogg" % [language, voice_key]


func _enabled() -> bool:
	# Live preference only: the owner syncs voice_enabled from
	# SkyState before play(); no file is read per play.
	return voice_enabled


## The effective language is Czech (the resolved locale, so "auto" on
## an English device counts as English, never the stored choice).
## The recordings are Czech sentences and stay silent otherwise; the
## saved preference itself is never touched, so switching back to
## Czech restores the voice exactly as it was.
func _czech_effective() -> bool:
	return TranslationServer.get_locale().begins_with("cs")


func _effective_enabled() -> bool:
	return _enabled() and _czech_effective()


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
	if _pending_key == voice_key:
		# Synchronní cesta převezme rozběhnuté načtení téhož souboru.
		var wanted := _wanted_key
		_wanted_key = ""
		finish_pending()
		_wanted_key = wanted
		if _cache.has(cache_key):
			return _cache[cache_key]
	var stream := ResourceLoader.load(
		_path(voice_key), STREAM_TYPE, ResourceLoader.CACHE_MODE_REUSE
	) as AudioStreamOggVorbis
	if stream == null:
		return null
	stream.loop = false
	_remember(cache_key, stream)
	return stream


func _remember(cache_key: String, stream: AudioStream) -> void:
	if _cache.has(cache_key):
		_cache_order.erase(cache_key)
	_cache[cache_key] = stream
	_cache_order.append(cache_key)
	while _cache_order.size() > CACHE_MAX:
		_cache.erase(_cache_order.pop_front())
