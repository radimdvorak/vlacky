extends RefCounted
## Kontroly volitelného hlasu oblohy (Etapa IV-D): scripts/sky_voice.gd.
## Hlas je ve výchozím stavu vypnutý, takže bez explicitního zapnutí nesmí
## vzniknout přehrávač ani se načíst stream; zapnutí je živá property
## voice_enabled (vlastník ji synchronizuje z SkyState; přehrávač žádný
## ConfigFile nečte a testy nic nezapisují do user://). Nahrávky
## v data/voice/cs/ musí pokrýt dětský výběr, planety, Měsíc a 16 hvězd
## a manifest musí sedět se skutečnými soubory (SHA-256).

const SkyVoice := preload("res://scripts/sky_voice.gd")

const PLANETS := [
	"planet.mercury", "planet.venus", "planet.mars", "planet.jupiter",
	"planet.saturn",
]
const STARS := [
	"star.polaris", "star.sirius", "star.vega", "star.arcturus",
	"star.capella", "star.rigel", "star.betelgeuse", "star.procyon",
	"star.aldebaran", "star.altair", "star.deneb", "star.regulus",
	"star.spica", "star.antares", "star.castor", "star.pollux",
]
static func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}


static func _sha256(path: String) -> String:
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return ""
	ctx.update(FileAccess.get_file_as_bytes(path))
	return ctx.finish().hex_encode()


static func sky_voice(tree, check: Callable) -> void:
	_coverage(check)
	var voice = SkyVoice.new()
	tree.root.add_child(voice)
	# Synchronní načítání pro deterministické kontroly níže; asynchronní
	# cesta hry má vlastní kontrolu (_async_playback).
	voice.load_sync = true
	# Výchozí stav: vypnuto, žádné přehrání ani načtení streamu.
	check.call(voice.voice_enabled == false, "Sky voice is disabled by default")
	check.call(not voice.play("planet.jupiter"), "Default-disabled voice plays nothing")
	check.call(voice.player == null, "Default-disabled voice creates no player")
	check.call(voice._cache.is_empty() and voice._started == 0,
		"Default-disabled voice loads no stream")
	check.call(not voice.is_playing() and voice.playing_key() == "",
		"Default-disabled voice reports silence")
	# Chybějící nahrávka a neplatné klíče: tiché nic, bez přehrávače.
	check.call(voice.has_voice("planet.jupiter"), "Recorded voice key exists on disk")
	check.call(not voice.has_voice("planet.pluto"), "Missing voice key reports no recording")
	check.call(not voice.play("planet.pluto") and voice.player == null \
			and voice._cache.is_empty(),
		"Missing recording plays silently without loading")
	for bad in ["", "../moon", "Planet.Jupiter", "planet/jupiter"]:
		check.call(not voice.has_voice(bad) and not voice.play(bad),
			"Invalid voice key is refused: '%s'" % bad)
	_enabled_paths(tree, voice, check)
	_playback(tree, voice, check)
	await _async_playback(tree, check)
	_effective_language(tree, check)
	await _cleanup(tree, voice, check)


static func _enabled_paths(tree, voice, check: Callable) -> void:
	# Živá preference: vlastník (explorer) před play() zapíše property
	# z SkyState; přehrávač žádný soubor nečte (dříve ConfigFile při
	# každém play() — review P3).
	voice.voice_enabled = true
	check.call(voice.play("planet.jupiter"), "Property-enabled voice plays")
	check.call(voice.player != null and voice.player.stream is AudioStreamOggVorbis,
		"Property-enabled voice loads an Ogg stream")
	check.call(voice._cache.size() == 1, "First play loads exactly one stream")
	voice.stop()
	check.call(not voice.is_playing(), "Stop silences the voice")
	voice.voice_enabled = false
	var started: int = voice._started
	check.call(not voice.play("planet.jupiter") and voice._started == started,
		"Property-disabled voice plays nothing again")
	# Mapování deskriptor -> voice_key dle §3 iv-voice dokumentu.
	check.call(SkyVoice.voice_key_for({"kind": "constellation", "voice_key": "constellation.leo"}) == "constellation.leo",
		"Voice key for a constellation passes through")
	check.call(SkyVoice.voice_key_for({"kind": "asterism", "voice_key": "asterism.big_dipper"}) == "asterism.big_dipper",
		"Voice key for the Big Dipper asterism passes through")
	check.call(SkyVoice.voice_key_for({"kind": "planet", "name_key": "jupiter", "body_key": "jupiter"}) == "planet.jupiter",
		"Voice key for a planet is planet.<body>")
	check.call(SkyVoice.voice_key_for({"kind": "moon", "name_key": "moon"}) == "moon",
		"Voice key for the Moon is moon")
	check.call(SkyVoice.voice_key_for({"kind": "sun", "name_key": "sun"}) == "safety.sun",
		"Voice key for the Sun is the safety sentence")
	check.call(SkyVoice.voice_key_for({"kind": "star", "name_key": "hr2061"}) == "star.betelgeuse",
		"Voice key for Betelgeuse comes from the HR table")
	check.call(SkyVoice.voice_key_for({"kind": "star", "name_key": "hr9999"}) == "",
		"Unnamed star has no voice key")
	check.call(SkyVoice.voice_key_for({"kind": "comet", "name_key": "x"}) == "",
		"Unknown kind has no voice key")


static func _playback(tree, voice, check: Callable) -> void:
	voice.voice_enabled = true
	# Rychlé opakování téhož klíče: debounce, nejvýš jedna hrající stopa.
	var results: Array = []
	for i in 5:
		results.append(voice.play("planet.jupiter"))
	check.call(results == [true, false, false, false, false],
		"Rapid repeats of one key start only one playback")
	check.call(voice.get_child_count() == 1 and voice._started == 2,
		"One lazy player serves every sentence")
	check.call(voice.is_playing() and voice.playing_key() == "planet.jupiter",
		"Voice reports the playing key")
	var jupiter_stream = voice.player.stream
	# Jiný klíč hned zastaví předchozí větu na témže přehrávači.
	check.call(voice.play("moon") and voice.player.stream != jupiter_stream,
		"New sentence immediately replaces the previous one")
	check.call(voice.get_child_count() == 1 and voice.playing_key() == "moon",
		"Replacement keeps a single player and updates the key")
	voice.stop()
	check.call(voice.play("moon"), "Stop clears debounce so replay works at once")
	# Ztlumená sběrnice SFX (vypnuté efekty v audio.cfg): nic nehraje ani nenačítá.
	var sfx_index := AudioServer.get_bus_index(&"SFX")
	var saved_db := AudioServer.get_bus_volume_db(sfx_index)
	AudioServer.set_bus_volume_db(sfx_index, -80.0)
	var loaded_before: int = voice._cache.size()
	check.call(not voice.play("planet.mars") and not voice.is_playing(),
		"Muted SFX bus plays nothing")
	check.call(voice._cache.size() == loaded_before,
		"Muted SFX bus loads no stream")
	AudioServer.set_bus_volume_db(sfx_index, saved_db)
	check.call(voice.play("planet.mars"), "Restored SFX bus plays again")
	# LRU cache má strop 8 streamů.
	for key in ["planet.mercury", "planet.venus", "planet.jupiter",
			"planet.saturn", "moon", "star.vega", "star.rigel", "star.deneb"]:
		voice.stop()
		voice.play(key)
	check.call(voice._cache.size() == 8, "Voice cache is capped at eight streams")
	voice.voice_enabled = false
	check.call(not voice.play("planet.venus") and not voice.is_playing(),
		"Switching the voice preference off silences playback")


## Herní cesta (IV-E výkon): nahrávka se načítá na pozadí, čeká nejvýš
## jeden požadavek, novější výběr i stop() ruší starší větu a nahrávka
## z cache hraje hned.
static func _async_playback(tree, check: Callable) -> void:
	var voice = SkyVoice.new()
	tree.root.add_child(voice)
	voice.voice_enabled = true
	check.call(voice.play("planet.saturn") and not voice.is_playing()
			and voice.wanted_key() == "planet.saturn" and voice.load_requests == 1,
		"Async voice requests the recording and stays silent until it loads")
	voice.play("planet.venus")
	voice.play("moon")
	check.call(voice.load_requests == 1 and voice.wanted_key() == "moon",
		"Rapid re-picks keep one request in flight; the newest pick wins")
	voice.finish_pending()
	check.call(voice._started == 1 and voice.playing_key() == "moon" and voice.load_requests == 2
			and not voice._cache.has("cs/planet.venus"),
		"Only the newest pick is spoken; the stale recording never plays")
	voice.stop()
	check.call(voice.play("planet.saturn") and voice.is_playing() and voice._started == 2
			and voice.load_requests == 2,
		"A cached recording plays at once without a request")
	# Review P2 #3: A (cached) -> B (loading) -> A within the debounce:
	# the return to A plays A and cancels B (B never speaks late).
	voice.play("planet.jupiter")
	voice.play("planet.saturn")
	voice.finish_pending()
	check.call(voice._started == 3 and voice.playing_key() == "planet.saturn" and voice.wanted_key() == "",
		"Returning to the cached pick inside the debounce cancels the loading one")
	voice.stop()
	# Review P3: the recording is cached under the request's language.
	voice.play("planet.mercury")
	voice.language = "en"
	voice.finish_pending()
	voice.language = "cs"
	check.call(voice._cache.has("cs/planet.mercury") and not voice._cache.has("en/planet.mercury"),
		"A finished load is cached under the language it was requested in")
	voice.stop()
	voice.play("planet.mars")
	voice.stop()
	voice.finish_pending()
	check.call(voice._started == 3 and not voice.is_playing() and voice.wanted_key() == "",
		"Stop cancels the waiting sentence")
	voice.play("star.vega")
	for i in 240:
		if voice.is_playing():
			break
		await tree.process_frame
	check.call(voice.playing_key() == "star.vega" and not voice.is_processing(),
		"The sentence starts from the frame loop once loaded, then polling stops")
	voice.stop()
	tree.root.remove_child(voice)
	voice.free()


static func _coverage(check: Callable) -> void:
	var catalog := _read_json("res://data/astronomy/constellations.json")
	var kids := _read_json("res://data/astronomy/constellations_kids.json")
	var expected: Array = []
	var by_id := {}
	for entry in catalog.get("constellations", []) + catalog.get("asterisms", []):
		by_id[str(entry.get("id", ""))] = entry
		expected.append(str(entry.get("voice_key", "")))
	check.call(expected.size() == 89 and not expected.has(""),
		"Catalog provides 88 constellations plus the Big Dipper voice key")
	for kid in kids.get("kids", []):
		var entry: Dictionary = by_id.get(str(kid), {})
		check.call(expected.has(str(entry.get("voice_key", ""))),
			"Kids sky voices cover %s" % str(kid))
	expected.append_array(PLANETS)
	expected.append("moon")
	expected.append_array(STARS)
	expected.append("safety.sun")
	var probe = SkyVoice.new()
	for key in expected:
		check.call(probe.has_voice(key), "Voice recording exists for %s" % key)
	probe.free()
	var manifest := _read_json("res://data/voice/cs/VOICE_MANIFEST.json")
	var records: Array = manifest.get("sentences", [])
	check.call(records.size() == expected.size(),
		"Voice manifest lists every expected recording")
	var model: Dictionary = manifest.get("model", {})
	check.call(str(model.get("dataset_license", "")).begins_with("CC0")
			and str(model.get("base_model", "")).contains("hifi_tts_92"),
		"Voice manifest documents the clean training chain")
	for record in records:
		var path := "res://data/voice/cs/" + str(record.get("file", ""))
		check.call(FileAccess.file_exists(path)
				and FileAccess.get_file_as_bytes(path).size() == int(record.get("bytes", -1))
				and _sha256(path) == str(record.get("sha256", "")),
			"Voice file matches manifest: %s" % str(record.get("file", "")))
		check.call(int(record.get("sample_rate", 0)) == 22050
				and int(record.get("channels", 0)) == 1
				and float(record.get("duration_s", 0.0)) > 0.3,
			"Voice file is mono 22.05 kHz speech: %s" % str(record.get("file", "")))


## Step 2 part B: the Czech recordings stay silent unless the
## effective language is Czech (decided by the resolved locale,
## "auto" on an English device counts as English), a switch during
## loading silences the wanted sentence for good, and the saved
## preference itself is never touched.
static func _effective_language(tree, check: Callable) -> void:
	var saved_locale := TranslationServer.get_locale()
	var voice = SkyVoice.new()
	tree.root.add_child(voice)
	voice.load_sync = true
	voice.voice_enabled = true
	TranslationServer.set_locale("en")
	check.call(not voice.play("planet.jupiter"), "English effective language: the voice plays nothing")
	check.call(voice.player == null and voice._cache.is_empty() and voice._started == 0, "English effective language: nothing is loaded, created or started")
	check.call(not voice.has_voice("planet.jupiter"), "English effective language: no recording is offered")
	check.call(voice.voice_enabled, "The voice preference itself is untouched by the language")
	TranslationServer.set_locale("cs")
	voice.load_sync = false
	var waiting: bool = voice.play("moon")
	check.call(waiting and str(voice.wanted_key()) == "moon", "Czech effective language: a sentence starts loading")
	TranslationServer.set_locale("en")
	voice.finish_pending()
	check.call(voice._started == 0 and not voice.is_playing() and str(voice.wanted_key()) == "", "Switching language during loading silences the sentence for good")
	TranslationServer.set_locale("cs")
	check.call(voice.play("moon"), "Switching back to Czech plays again with the preference kept")
	voice.stop()
	voice.finish_pending()
	TranslationServer.set_locale(saved_locale)
	tree.root.remove_child(voice)
	voice.free()


static func _cleanup(tree, voice, check: Callable) -> void:
	voice.stop()
	if voice.player != null:
		voice.player.stream = null
	await tree.create_timer(0.15).timeout
	tree.root.remove_child(voice)
	voice.free()
	check.call(true, "Sky voice checks cleaned up")
