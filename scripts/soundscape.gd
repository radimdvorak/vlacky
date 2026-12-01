extends Node
## Quiet original background music. Preference is independent of scene history.
const TRACKS := ["little-journey", "sunny-branch", "platform-waltz", "picnic-express", "evening-lights", "snow-bells", "blossom-morning", "golden-leaves"]
const TITLES := ["Malá cesta", "Slunečná odbočka", "Nástupištní valčík", "Výletní expres", "Večerní světla", "Sněhové zvonky", "Jarní ráno", "Zlaté listí"]
## The piece of each season: it starts as soon as the season begins and comes more often.
const SEASON_TRACKS := {"summer": 1, "autumn": 7, "winter": 5, "spring": 6}
const DEFAULT_VOLUME := 0.5
const CROSSFADE_SECONDS := 2.4
signal changed
var enabled := true
var volume := DEFAULT_VOLUME
var last_volume := DEFAULT_VOLUME
var player := AudioStreamPlayer.new()
var _standby := AudioStreamPlayer.new()
var _track_index := 0
var _season := ""
var _bag: Array[int] = []
var _remaining := 0.0
var _unlocked := false
var _background := false
var _paused := false
var _fade: Tween
var _transition: Tween
var _level := -60.0:
	set(value):
		_level = value
		_update_volume()
var _mix := 1.0:
	set(value):
		_mix = value
		_update_volume()


func _ready() -> void:
	_track_index = randi_range(0, TRACKS.size() - 1)
	player.stream = _music(_track_index)
	add_child(player)
	add_child(_standby)
	for voice in [player, _standby]: voice.finished.connect(_finished.bind(voice))
	_update_volume()
	_schedule()


func _music(index: int) -> AudioStreamWAV:
	# Load only the current/incoming recordings, not the whole playlist.
	var music: AudioStreamWAV = load("res://sounds/music/%s.wav" % TRACKS[index]).duplicate()
	music.loop_mode = AudioStreamWAV.LOOP_DISABLED
	music.loop_begin = 0
	music.loop_end = roundi(music.get_length() * music.mix_rate)
	return music


func _process(delta: float) -> void:
	if not audible(): return
	_remaining -= delta
	if _remaining <= 0 and not is_instance_valid(_transition): _next_track()


func _schedule() -> void:
	_remaining = maxf(0.1, player.stream.get_length() - CROSSFADE_SECONDS)


func audible() -> bool:
	return _unlocked and enabled and volume > 0 and not _background and not _paused and player.playing and not player.stream_paused


func next_track() -> void:
	_next_track()


func _finished(voice: AudioStreamPlayer) -> void:
	# If a long frame misses the crossfade window, still advance instead of looping.
	if voice == player and _unlocked and enabled and volume > 0 and not _background and not _paused: _next_track()


## The season changes: the piece of the new season takes over; the first time (before
## any music plays) it simply becomes the opening piece.
func set_season(value: String) -> void:
	if value == _season or not SEASON_TRACKS.has(value): return
	var first := _season.is_empty()
	_season = value
	var wanted: int = SEASON_TRACKS[value]
	if wanted == _track_index: return
	if first and not player.playing:
		_track_index = wanted
		player.stream = _music(wanted)
		_schedule()
	elif not first:
		_next_track(wanted)


## The next piece: the given one, or the next of the shuffled bag. The piece of the
## current season sits in the bag twice, so it comes more often.
func _next_track(forced := -1) -> void:
	if is_instance_valid(_transition): _transition.kill()
	_transition = null
	_standby.stop()
	_standby.stream = null
	if forced >= 0:
		_track_index = forced
		_bag.erase(forced)
	else:
		# The same piece never plays twice in a row, even with the extra copy of the
		# season's piece: what is left in the bag may be only that piece.
		if _bag.is_empty() or _bag.all(func(index: int) -> bool: return index == _track_index):
			_bag.clear()
			for index in TRACKS.size():
				if index != _track_index: _bag.append(index)
			if SEASON_TRACKS.has(_season) and SEASON_TRACKS[_season] != _track_index: _bag.append(SEASON_TRACKS[_season])
			_bag.shuffle()
		var pick := _bag.size() - 1
		while _bag[pick] == _track_index: pick -= 1
		_track_index = _bag.pop_at(pick)
	var previous := player
	player = _standby
	_standby = previous
	player.stream = _music(_track_index)
	_mix = 0
	player.play()
	if not enabled:
		player.stream_paused = true
		_standby.stream_paused = true
	_transition = create_tween()
	_transition.tween_property(self, "_mix", 1.0, CROSSFADE_SECONDS)
	_transition.tween_callback(func():
		_standby.stop()
		_standby.stream = null
		_transition = null)
	_schedule()
	_sync()


func _update_volume() -> void:
	# Equal-power blend; the separate master fade also affects both tracks.
	var gain := linear_to_db(maxf(0.0001, volume / DEFAULT_VOLUME))
	player.volume_db = maxf(-80, _level + gain + linear_to_db(maxf(0.0001, sin(_mix * PI * 0.5))))
	_standby.volume_db = maxf(-80, _level + gain + linear_to_db(maxf(0.0001, cos(_mix * PI * 0.5))))


func set_volume(value: float) -> void:
	if not is_finite(value): return
	value = clampf(value, 0, 1)
	if is_equal_approx(volume, value): return
	volume = value
	if value > 0: last_volume = value
	_update_volume()
	_sync()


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
	_sync()


func set_paused(value: bool) -> void:
	if _paused == value: return
	_paused = value
	_sync()


func _sync() -> void:
	if is_instance_valid(_fade): _fade.kill()
	if not _unlocked or _background or _paused or volume <= 0:
		player.stream_paused = true
		_standby.stream_paused = true
		if is_instance_valid(_transition): _transition.pause()
		changed.emit()
		return
	if enabled:
		if not player.playing:
			_level = -60
			player.play()
		player.stream_paused = false
		_standby.stream_paused = false
		if is_instance_valid(_transition): _transition.play()
		_fade = create_tween()
		_fade.tween_property(self, "_level", -18.0, 1.2)
	else:
		if is_instance_valid(_transition): _transition.pause()
		if player.playing and not player.stream_paused:
			_fade = create_tween()
			_fade.tween_property(self, "_level", -60.0, 0.25)
			_fade.tween_callback(func():
				player.stream_paused = true
				_standby.stream_paused = true)
		else:
			player.stream_paused = true
			_standby.stream_paused = true
	changed.emit()
