extends Node
## Hudba na pozadí: seznamy z katalogu, předpřipravená další stopa a equal-power přechod.
## Hlasitost hudby řídí sběrnice Music; přehrávače nesou jen přechod a stav pauzy.
const MusicCatalog := preload("res://scripts/music_catalog.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const DEFAULT_VOLUME := 0.5
const CROSSFADE_SECONDS := 2.4
## Další stopa se načítá na pozadí o tolik sekund dříve; dokud není hotová, hraje současná stopa dál.
const PRELOAD_SECONDS := 6.0
const SKIP_SECONDS := 0.2
const CLOCK_SECONDS := 30.0
const WINDOW_SECONDS := 0.25
const BUS := &"Music"
const STREAM_TYPE := "AudioStreamOggVorbis"

signal changed
var enabled := true
var volume := DEFAULT_VOLUME
var last_volume := DEFAULT_VOLUME
## `auto` nebo id seznamu z katalogu.
var playlist_id := "auto"
var player := AudioStreamPlayer.new()
var _standby := AudioStreamPlayer.new()
## Sleigh bells of the Christmas mode: a sound effect, so the music switch does not mute it.
var chimes := 0  # How many times the bells rang (the checks read it).
var _bells := AudioStreamPlayer.new()
var _season := ""
var _clock: Callable
var _window_probe: Callable
## Testy mohou vlákna nahradit falešným načítačem (request, status, get_resource pro cestu).
var _loader = null
var _active := ""
var _current := ""
## Poslední skutečně spuštěná stopa; výběr se od ní odvíjí až při startu, ne při přednačtení.
var _last := ""
var _cycle: Array = []
## Další stopa a její data: `_pending_stream` je null, dokud vlákno nedoběhne.
var _pending := ""
var _pending_stream: AudioStream
## Cesty, o které je požádáno a které ještě nebyly vyzvednuty; `load_threaded_get` uvolní token.
var _requests: Array = []
## Přehrávač a stream, na kterém už proběhl start: dál se jen odpauzuje, restart by skočil na začátek.
var _started: Dictionary = {}
var _broken: Array = []
var _unlocked := false
var _background := false
var _minimized := false
var _paused := false
## Přechod čeká na stopu, která se ještě nenačetla; začne, jakmile bude připravená.
var _wanted := false
var _queued := false
var _queued_id := ""
var _skipping := false
var _transition: Tween
var _fade: Tween
var _clock_left := CLOCK_SECONDS
var _window_left := 0.0
var _mix := 1.0:
	set(value):
		_mix = value
		_update_volume()
var _level := -60.0:
	set(value):
		_level = value
		_update_volume()


func _ready() -> void:
	player.bus = BUS
	_standby.bus = BUS
	add_child(player)
	add_child(_standby)
	if AudioServer.get_bus_index(&"SFX") >= 0: _bells.bus = &"SFX"
	_bells.volume_db = -14.0
	add_child(_bells)
	for voice in [player, _standby]: voice.finished.connect(_finished.bind(voice))
	_update_volume()
	_apply_bus()
	_refresh_playlist()


func _exit_tree() -> void:
	# Každý požadavek se vrátí loaderu, aby nezůstal token; načítání, které ještě běží, se dokončí.
	for path in _requests: _loader_get(path)
	_requests.clear()
	_drop_pending()


## Dynamic-date hook for tests; without it the local system date is used.
func set_clock(clock: Callable) -> void:
	_clock = clock
	_refresh_playlist()


func refresh_clock() -> void:
	_refresh_playlist()


## Tests set the window state explicitly; headless runs report a minimised window, so the real one is not used there.
func set_window_probe(probe: Callable) -> void:
	_window_probe = probe
	_check_window()


## Tests replace the threaded loader; `null` restores the engine loader.
func set_loader(loader) -> void:
	_loader = loader


## Herní sezóna: sezónní skladba začne hned po změně období (a ve hře se hraje častěji).
func set_season(value: String) -> void:
	if value == _season or not MusicCatalog.SEASONS.has(value): return
	_season = value
	_refresh_playlist()


func set_playlist(id: String) -> void:
	if id != "auto" and not MusicCatalog.has_playlist(id): return
	if id == playlist_id: return
	playlist_id = id
	_refresh_playlist()
	changed.emit()


## The list that plays now: a chosen one, or the one of the season (advent in December).
func resolved_playlist_id() -> String:
	return MusicCatalog.resolve_playlist(playlist_id, _season, _today())


func current_track_id() -> String:
	return _current


func current_title() -> String:
	return MusicCatalog.title_of(_current)


func set_volume(value: float) -> void:
	if not is_finite(value): return
	value = clampf(value, 0, 1)
	if is_equal_approx(volume, value): return
	volume = value
	if value > 0: last_volume = value
	_apply_bus()
	_sync()


## Music bus gain: the default 50 % is 0 dB, the reference level sits on the players.
static func bus_db(value: float) -> float:
	return -80.0 if value <= 0 else maxf(-80.0, linear_to_db(value / DEFAULT_VOLUME))


func unlock() -> void:
	if _unlocked: return
	_unlocked = true
	_sync()


func set_enabled(value: bool) -> void:
	if enabled == value: return
	enabled = value
	_sync()


func set_background(value: bool) -> void:
	if _background == value: return
	_background = value
	if not value: _refresh_playlist()
	_sync()


func set_paused(value: bool) -> void:
	if _paused == value: return
	_paused = value
	if not value: _refresh_playlist()
	_sync()


func audible() -> bool:
	return _can_play() and enabled and player.playing and not player.stream_paused


## Skipping: during a crossfade the current one finishes in a short fade and exactly one
## further piece follows; repeated taps in that window merge into that single step.
func next_track() -> void:
	_advance()


func mark_broken(id: String) -> void:
	_mark_broken(id)


func _process(delta: float) -> void:
	if Probe.detail_enabled:
		Probe.d_begin("proc:soundscape.gd")
		_run_process(delta)
		Probe.d_end()
		return
	_run_process(delta)


func _run_process(delta: float) -> void:
	_clock_left -= delta
	if _clock_left <= 0:
		_clock_left = CLOCK_SECONDS
		_refresh_playlist()
	_window_left -= delta
	if _window_left <= 0:
		_window_left = WINDOW_SECONDS
		_check_window()
	# Finished requests are handed back even while silent, so no loader token stays behind.
	_collect_requests()
	if _wanted: _try_start()
	if not _can_play() or not enabled or player.stream == null or is_instance_valid(_transition): return
	if not player.playing:
		# The piece ended while the next one was still loading; the next one follows as soon as it is ready.
		if not player.stream_paused: _advance()
		return
	var left := player.stream.get_length() - player.get_playback_position() - AudioServer.get_time_since_last_mix()
	if left <= PRELOAD_SECONDS: _stage_next()
	if left <= CROSSFADE_SECONDS: _advance()


func _finished(voice: AudioStreamPlayer) -> void:
	# If a long frame misses the crossfade window, still advance instead of looping.
	if voice == player and _can_play() and enabled and not is_instance_valid(_transition): _advance()


func _today() -> Dictionary:
	return _clock.call() if _clock.is_valid() else Time.get_date_dict_from_system()


func _can_play() -> bool:
	return _unlocked and volume > 0 and not _background and not _minimized and not _paused


## Re-evaluates the list (start, return, season change, midnight). The playing piece stays
## when it belongs to the new list; otherwise the crossfade moves to one of the new list.
func _refresh_playlist() -> void:
	var target := resolved_playlist_id()
	if target == _active and not _current.is_empty(): return
	_active = target
	_cycle.clear()
	# The wanted piece is dropped, but its request stays in `_requests` until the loader hands it back.
	_drop_pending()
	# A queued piece of the old list is no longer wanted; the next one comes from the new list.
	if not MusicCatalog.playlist_contains(_active, _queued_id): _queued_id = ""
	if _current.is_empty():
		_prime()
	elif not _unlocked:
		# Before the first touch nothing plays: the piece is swapped silently.
		_current = ""
		player.stream = null
		_prime()
	elif not MusicCatalog.playlist_contains(_active, _current):
		_advance(_season_piece(_active))
	changed.emit()


## Opening piece: the season's piece when the list has one, otherwise a shuffled one.
func _prime() -> void:
	var id := _season_piece(_active)
	for attempt in 4:
		if id.is_empty(): id = _choose_next()
		if id.is_empty(): return
		var stream := _load_stream(id)
		if stream != null:
			player.stream = stream
			_current = id
			_last = id
			return
		id = ""


func _season_piece(list_id: String) -> String:
	for boosted in MusicCatalog.playlist(list_id).get("boost", []):
		if _available(boosted): return boosted
	return ""


## Next piece: the shuffled cycle of the list without an immediate repeat of the last one played.
## A cycle holds every piece once, the season piece twice; advent holds 7 atmosphere and 3 carol picks.
func _choose_next() -> String:
	var ids := _playlist_tracks(_active)
	if ids.is_empty(): return ""
	if ids.size() == 1: return ids[0]
	_cycle = _cycle.filter(func(id): return _available(id))
	for attempt in 2:
		for index in _cycle.size():
			if _cycle[index] != _last:
				var id: String = _cycle.pop_at(index)
				return id
		_cycle.append_array(_build_cycle(_active))
	return ""


func _build_cycle(list_id: String) -> Array:
	var entry := MusicCatalog.playlist(list_id)
	var cycle: Array = []
	if entry.has("groups"):
		for group in entry.groups:
			var pool := _available_list(group.tracks)
			pool.shuffle()
			cycle.append_array(pool.slice(0, mini(int(group.per_cycle), pool.size())))
	else:
		cycle = _available_list(entry.get("tracks", []))
	for boosted in entry.get("boost", []):
		if _available(boosted): cycle.append(boosted)
	cycle.shuffle()
	for attempt in 16:
		if _no_repeat(cycle): break
		cycle.shuffle()
	return cycle


func _no_repeat(cycle: Array) -> bool:
	for index in range(1, cycle.size()):
		if cycle[index] == cycle[index - 1]: return false
	return true


func _playlist_tracks(list_id: String) -> Array:
	var entry := MusicCatalog.playlist(list_id)
	var ids: Array = []
	if entry.has("groups"):
		for group in entry.groups: ids.append_array(group.tracks)
	else:
		ids = entry.get("tracks", []).duplicate()
	return _available_list(ids)


func _available_list(ids: Array) -> Array:
	var result: Array = []
	for id in ids:
		if _available(id): result.append(id)
	return result


func _available(id: String) -> bool:
	return MusicCatalog.has_track(id) and not _broken.has(id) and ResourceLoader.exists(MusicCatalog.path_of(id))


func _mark_broken(id: String) -> void:
	if _broken.has(id): return
	_broken.append(id)
	push_warning("Skladbu se nepodařilo načíst: %s" % id)


## Synchronous load: only for the opening piece, when nothing is audible yet.
func _load_stream(id: String) -> AudioStream:
	var stream := ResourceLoader.load(MusicCatalog.path_of(id), STREAM_TYPE, ResourceLoader.CACHE_MODE_REUSE) as AudioStreamOggVorbis
	if stream == null:
		_mark_broken(id)
		return null
	stream.loop = false
	return stream


## Asks the loader for the wanted piece on a thread; a request already under way is not repeated.
## Returns false when the piece cannot be requested: it is then marked broken and dropped.
func _request_pending() -> bool:
	if _pending.is_empty() or _pending_stream != null: return true
	var path := MusicCatalog.path_of(_pending)
	if _requests.has(path): return true
	if _loader_request(path) == OK:
		_requests.append(path)
		return true
	_mark_broken(_pending)
	_drop_pending()
	return false


## Preload: the next piece is chosen and requested in a thread a few seconds before the crossfade.
func _stage_next() -> void:
	if _pending.is_empty(): _pending = _choose_next()
	if not _pending.is_empty(): _request_pending()


## Hands every finished request back to the loader, which releases its token. A failed wanted piece
## is marked broken; a request that was superseded (playlist change, drop) just ends here.
func _collect_requests() -> void:
	for path in _requests.duplicate():
		if _loader_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		var stream := _loader_get(path) as AudioStreamOggVorbis
		_requests.erase(path)
		if _pending.is_empty() or MusicCatalog.path_of(_pending) != path: continue
		if stream == null:
			_mark_broken(_pending)
			_drop_pending()
		else:
			stream.loop = false
			_pending_stream = stream


## Starts the wanted piece as soon as its data is in hand; until then the current piece keeps playing.
func _try_start() -> void:
	if not _wanted or _pending.is_empty() or _pending_stream == null: return
	var id := _pending
	var stream := _pending_stream
	_drop_pending()
	_start(id, stream)


func _advance(forced := "") -> void:
	if is_instance_valid(_transition):
		_queued = true
		if not forced.is_empty(): _queued_id = forced
		if not _skipping: _skip_transition()
		return
	if not forced.is_empty():
		_drop_pending()
		_pending = forced
	for attempt in 4:
		if _pending.is_empty(): _pending = _choose_next()
		if _pending.is_empty(): return
		_wanted = true
		if _request_pending(): break
	_try_start()


func _drop_pending() -> void:
	_pending = ""
	_pending_stream = null
	_wanted = false


func _start(id: String, stream: AudioStream) -> void:
	var outgoing := player
	player = _standby
	_standby = outgoing
	player.stream = stream
	_current = id
	_last = id
	_mix = 0.0
	_play_voice(player)
	_transition = create_tween()
	_transition.tween_property(self, "_mix", 1.0, CROSSFADE_SECONDS)
	_transition.tween_callback(_finish_transition)
	_sync()
	changed.emit()


## Starts a voice once per stream. Later calls only lift a pause, so a resumed piece continues where it stopped.
func _play_voice(voice: AudioStreamPlayer) -> void:
	if voice.stream == null: return
	if _started.get(voice) == voice.stream:
		voice.stream_paused = false
		return
	_started[voice] = voice.stream
	voice.play()


func _skip_transition() -> void:
	_skipping = true
	_transition.kill()
	_transition = create_tween()
	_transition.tween_property(self, "_mix", 1.0, SKIP_SECONDS)
	_transition.tween_callback(_finish_transition)
	_sync()


func _finish_transition() -> void:
	_standby.stop()
	_started.erase(_standby)
	_standby.stream = null
	_transition = null
	_skipping = false
	if _queued:
		var id := _queued_id
		_queued = false
		_queued_id = ""
		_advance(id)
	elif not player.playing and _can_play() and enabled:
		_advance()


func _update_volume() -> void:
	# Equal-power blend of the two players; the volume itself is on the Music bus.
	player.volume_db = maxf(-80.0, _level + linear_to_db(maxf(0.0001, sin(_mix * PI * 0.5))))
	_standby.volume_db = maxf(-80.0, _level + linear_to_db(maxf(0.0001, cos(_mix * PI * 0.5))))


func _apply_bus() -> void:
	var index := AudioServer.get_bus_index(BUS)
	if index >= 0: AudioServer.set_bus_volume_db(index, bus_db(volume))


## Windows keeps the music through Alt+Tab but pauses it when the window is minimised.
func _check_window() -> void:
	var minimized := _window_minimized()
	if minimized == _minimized: return
	_minimized = minimized
	if not minimized: _refresh_playlist()
	_sync()


func _window_minimized() -> bool:
	if _window_probe.is_valid(): return bool(_window_probe.call())
	return OS.get_name() == "Windows" and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED


func _sync() -> void:
	if is_instance_valid(_fade): _fade.kill()
	if not _can_play():
		player.stream_paused = true
		_standby.stream_paused = true
		if is_instance_valid(_transition): _transition.pause()
		changed.emit()
		return
	if enabled:
		# A piece that starts or resumes fades back in; a resume continues from the point where it paused.
		if player.stream != null and (player.stream_paused or not player.playing): _level = -60
		_play_voice(player)
		_standby.stream_paused = false
		if is_instance_valid(_transition): _transition.play()
		_fade = create_tween()
		_fade.tween_property(self, "_level", -18.0, 1.2)
	else:
		if is_instance_valid(_transition): _transition.pause()
		if player.playing and not player.stream_paused:
			var current := player
			var other := _standby
			_fade = create_tween()
			_fade.tween_property(self, "_level", -60.0, 0.25)
			_fade.tween_callback(func():
				current.stream_paused = true
				other.stream_paused = true)
		else:
			player.stream_paused = true
			_standby.stream_paused = true
	changed.emit()


# Loader seam: the engine's threaded loader unless a test has installed a fake one.

func _loader_request(path: String) -> int:
	if _loader != null: return _loader.request(path)
	return ResourceLoader.load_threaded_request(path, STREAM_TYPE, false, ResourceLoader.CACHE_MODE_REUSE)


func _loader_status(path: String) -> int:
	if _loader != null: return _loader.status(path)
	return ResourceLoader.load_threaded_get_status(path)


func _loader_get(path: String) -> Resource:
	if _loader != null: return _loader.get_resource(path)
	return ResourceLoader.load_threaded_get(path)


## Rings the sleigh bells once. `strength` (0–1) sets how loud they sound; a child's tap
## or the train's start uses a softer ring than switching the mode on.
func chime(strength := 1.0) -> void:
	chimes += 1
	if _bells.stream == null: _bells.stream = make_bells()  # Synthesised on the first ring only.
	_bells.volume_db = linear_to_db(clampf(strength, 0.05, 1.0)) - 14.0
	_bells.play()


const CHIME_SECONDS := 0.9
const CHIME_RATE := 22050


## The jingle, synthesised once: a few soft metallic tinkles, each with a quick attack and a
## fast decay, and a short shake of noise at the start. Nothing is loaded from disk.
static func make_bells() -> AudioStreamWAV:
	var count := int(CHIME_SECONDS * CHIME_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 11
	var tinkles := [[0.0, 2637.0], [0.09, 3136.0], [0.17, 2349.0], [0.26, 3520.0], [0.36, 2794.0]]
	for i in count:
		var t := float(i) / CHIME_RATE
		var sample := 0.0
		for tinkle in tinkles:
			var dt: float = t - tinkle[0]
			if dt < 0.0: continue
			var tone: float = tinkle[1]
			var envelope := exp(-dt * 11.0) * minf(1.0, dt * 500.0)
			sample += envelope * (sin(TAU * tone * dt) * 0.6 + sin(TAU * tone * 2.76 * dt) * 0.22 + sin(TAU * tone * 5.4 * dt) * 0.08)
		sample += noise.randf_range(-1.0, 1.0) * exp(-t * 16.0) * 0.12
		data.encode_s16(i * 2, clampi(roundi(sample * 0.2 * 32767.0), -32768, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = CHIME_RATE
	stream.stereo = false
	stream.data = data
	return stream
