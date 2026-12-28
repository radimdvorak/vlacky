extends Node
## The sounds of the vehicle the child drives (Free Drive II, Stage E): a soft hum
## of the engine, the rustle of the ground under the wheels, and small one-shots
## (a bridge deck, rails, a reversing truck). Owned by Main, which calls `update`
## every frame; anything but a running drive in the foreground is silence.
## Stalks rustling in a field are the landscape's own sound, on the Ambient bus. Two
## switches of the Zvuk panel share the work: Zvuky jízdy is the vehicle (engine, ground,
## one-shots), Zvuky okolí the rustle. In a field the rustle takes the place of the
## grass; without it the vehicle keeps its grass, no louder than on a meadow.
## Every loop is synthesised once, off the main thread, when a kind of vehicle is
## first driven, and shared from then on. Nothing is computed per sample while driving.
const AudioSettings := preload("res://scripts/audio_settings.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
const RATE := 22050
const LOOP_SECONDS := 0.8
const LOOP_RMS := 0.16
const SILENT_DB := -60.0
const PITCH_IDLE := 0.78
const ENGINE_IDLE_DB := -32.0
const ENGINE_CRUISE_DB := -16.0
## A vehicle standing this long without gas goes quiet.
const PARKED_SECONDS := 2.5
const SURFACE_DB := {&"asphalt": -31.0, &"grass": -25.0, &"dirt": -23.0, &"snow": -25.0}
const SURFACE_VOICES := {&"asphalt": &"asphalt", &"bridge": &"asphalt", &"crossing": &"asphalt",
	&"meadow": &"grass", &"field": &"grass", &"forest": &"dirt", &"snow": &"snow"}
## Slower than this the ground is silent.
const ROLLING := 4.0
## The rustle of a field at full speed, and how long it and the grass take to change places.
const RUSTLE_DB := -29.0
const CROSSFADE_SECONDS := 0.8
const RUSTLE_SECONDS := 1.4
## A deck edge or a rail sounds at most this often.
const KNOCK_SECONDS := 0.5
## A pile of each season run through at full speed; a creep is this much quieter. A hit
## this soon after the last one is covered by the sound of that one.
const PILE_SOUNDS := {"autumn": &"leaves", "summer": &"hay", "winter": &"puff"}
const PILE_DB := {&"leaves": -19.0, &"hay": -20.0, &"puff": -17.0}
const PILE_CREEP_DB := -14.0
const PILE_GAP_SECONDS := 0.45
## The foam of a wash around the vehicle: quiet soap bubbles.
const BUBBLES_DB := -27.0
const BUBBLES_SECONDS := 2.0
const CHIME_SECONDS := 0.7
const REVERSING := -2.0
## Engine notes: whole cycles per loop, so that the loop has no seam, the strength of
## the harmonics, and the slow purr (cycles per loop, depth).
const ENGINES := {
	"car": {"cycles": 84, "harmonics": [1.0, 0.55, 0.26, 0.12, 0.05], "purr": 9, "depth": 0.16},
	"bus": {"cycles": 60, "harmonics": [1.0, 0.62, 0.38, 0.2, 0.1, 0.05], "purr": 6, "depth": 0.14},
	RoadKind.TRUCK: {"cycles": 50, "harmonics": [0.9, 0.7, 0.5, 0.3, 0.17, 0.09, 0.05], "purr": 7, "depth": 0.24},
}

## Finished sounds by name, shared by every world of this run.
static var _streams: Dictionary = {}

var engine := AudioSettings.sfx_player()
var surface := AudioSettings.sfx_player()
var one_shot := AudioSettings.sfx_player()
var rustle := AudioStreamPlayer.new()
## A pile run through: one voice, so that quick hits never add up.
var pile := AudioStreamPlayer.new()
var bubbles := AudioStreamPlayer.new()
## The last discrete sound and how many there were (the checks read them).
var last_shot: StringName = &""
var shots := 0
var _running := false
var _vehicle := 0
var _pitch := PITCH_IDLE
var _engine_db := SILENT_DB
var _surface_db := SILENT_DB
var _rustle_db := SILENT_DB
var _bubbles_db := SILENT_DB
## From the ground sound (0) over to the rustle (1).
var _field := 0.0
var _voice: StringName = &""
var _ground: StringName = &""
var _parked := 0.0
var _knock_wait := 0.0
var _chime_wait := 0.0
var _pile_wait := 0.0
var _pile_hits := 0
## The level of the last hit, before the volume of the game sounds.
var _pile_db := SILENT_DB
## The kind whose sounds were not asked for yet, and the worker making some.
var _unprepared := ""
var _task := -1
var _made: Dictionary = {}


func _ready() -> void:
	rustle.bus = &"Ambient"
	pile.bus = &"Ambient"
	bubbles.bus = &"Ambient"
	for player in [engine, surface, one_shot, rustle, pile, bubbles]: add_child(player)


func _exit_tree() -> void:
	silence()
	_collect(true)


## One frame. `audible` is false while the game is paused or in the background;
## `vehicle` and `ambient` are the switches Zvuky jízdy and Zvuky okolí.
func update(drive, delta: float, audible: bool, vehicle := true, ambient := true) -> void:
	_collect() # Also in silence: finished sounds wait for the next drive.
	if drive == null or not drive.active or not audible or not is_instance_valid(drive.car) or _muted():
		silence()
		if drive != null and drive.piles != null: _pile_hits = drive.piles.hits
		return
	_step_rustle(drive, delta, ambient)
	_step_piles(drive, delta, vehicle, ambient)
	_step_bubbles(drive, delta, ambient)
	if not vehicle:
		silence_vehicle()
		return
	var kind: String = drive.car.kind
	if not _running or _vehicle != drive.car.get_instance_id():
		silence_vehicle()
		_running = true
		_vehicle = drive.car.get_instance_id()
		_ground = drive.car.surface_kind
		_chime_wait = 0.0
		_unprepared = kind
	if not _unprepared.is_empty() and _task < 0:
		_prepare(_unprepared)
		_unprepared = ""
	_knock_wait = maxf(0.0, _knock_wait - delta)
	_step_engine(drive, kind, delta)
	_step_surface(drive, delta)
	_step_shots(drive, kind, delta)


## Everything quiet at once; the next `update` fades in again from silence.
func silence() -> void:
	silence_ambient()
	silence_vehicle()


func silence_ambient() -> void:
	if rustle.playing: rustle.stop()
	if pile.playing: pile.stop()
	if bubbles.playing: bubbles.stop()
	_rustle_db = SILENT_DB
	_bubbles_db = SILENT_DB
	_field = 0.0


func silence_vehicle() -> void:
	if not _running: return
	_running = false
	for player in [engine, surface, one_shot]: player.stop()
	_engine_db = SILENT_DB
	_surface_db = SILENT_DB
	_voice = &""
	_pitch = PITCH_IDLE
	_parked = 0.0


## Whether the vehicle itself is heard; the rustle has its own player.
func is_running() -> bool:
	return _running


func _muted() -> bool:
	var master := AudioServer.get_bus_index(&"Master")
	if master >= 0 and AudioServer.is_bus_mute(master): return true
	var bus := AudioServer.get_bus_index(&"SFX")
	return bus >= 0 and (AudioServer.is_bus_mute(bus) or AudioServer.get_bus_volume_db(bus) <= -79.0)


func _step_engine(drive, kind: String, delta: float) -> void:
	var share := clampf(absf(drive.drive_speed) / maxf(drive.max_forward_speed(), 0.001), 0.0, 1.0)
	_parked = 0.0 if share > 0.005 or drive.gas_held else _parked + delta
	_pitch = lerpf(_pitch, clampf(PITCH_IDLE + 0.55 * share + 0.14 * drive.accel_feel, 0.5, 1.8), 1.0 - exp(-6.0 * delta))
	var wanted := lerpf(ENGINE_IDLE_DB, ENGINE_CRUISE_DB, sqrt(share)) if _parked < PARKED_SECONDS else SILENT_DB
	_engine_db = _voice_level(engine, StringName("engine_" + kind), _engine_db, wanted, delta)
	engine.pitch_scale = maxf(0.1, _pitch)


func _step_surface(drive, delta: float) -> void:
	var speed := absf(drive.drive_speed)
	var wish: StringName = SURFACE_VOICES.get(drive.car.surface_kind, &"asphalt")
	# One player: the old ground fades out before the new one fades in.
	if wish != _voice and _surface_db <= SILENT_DB + 6.0:
		surface.stop()
		_surface_db = SILENT_DB
		_voice = wish
	var wanted := SILENT_DB
	if wish == _voice and speed >= ROLLING:
		var share := clampf(speed / maxf(drive.max_forward_speed(), 0.001), 0.0, 1.0)
		wanted = SURFACE_DB.get(_voice, -25.0) - 16.0 * (1.0 - sqrt(share))
		surface.pitch_scale = 0.85 + 0.3 * share
	_surface_db = _voice_level(surface, _voice, _surface_db, wanted, delta, 14.0, cos(_field * PI * 0.5))


## The stalks of a field: a soft bed that swells with the speed and changes places with
## the ground sound, evenly loud, once it is made. It has no slider of its own yet, so it
## follows Herní zvuky.
func _step_rustle(drive, delta: float, ambient: bool) -> void:
	var in_field: bool = ambient and drive.car.surface_kind == &"field"
	var made := _streams.has(&"rustle")
	if in_field and not made and _task < 0: _start_making([&"rustle"])
	_field = move_toward(_field, 1.0 if in_field and made else 0.0, delta / CROSSFADE_SECONDS)
	var wanted := SILENT_DB
	var speed := absf(drive.drive_speed)
	if speed >= ROLLING:
		var share := clampf(speed / maxf(drive.max_forward_speed(), 0.001), 0.0, 1.0)
		wanted = RUSTLE_DB - 18.0 * (1.0 - sqrt(share)) + _effects_db()
		rustle.pitch_scale = 0.9 + 0.2 * share
	_rustle_db = _voice_level(rustle, &"rustle", _rustle_db, wanted, delta, 5.0, sin(_field * PI * 0.5) if ambient else 0.0)


## The rustle of leaves or hay, or the muffled puff of snow, when a pile is hit. A hit
## while it was silent is not heard later.
func _step_piles(drive, delta: float, vehicle: bool, ambient: bool) -> void:
	if drive.piles == null: return
	_pile_wait = maxf(0.0, _pile_wait - delta)
	if pile.playing:
		if ambient: pile.volume_db = _pile_db + _effects_db()
		else: pile.stop()
	var sound: StringName = PILE_SOUNDS.get(drive.piles.season, &"")
	# Usually made with the engine; that one goes first.
	if ambient and _task < 0 and (_running or not vehicle) and sound != &"" and not _streams.has(sound): _start_making([sound])
	var hit: bool = drive.piles.hits != _pile_hits
	_pile_hits = drive.piles.hits
	if not hit or not ambient or _pile_wait > 0.0 or not _streams.has(sound): return
	_pile_wait = PILE_GAP_SECONDS
	pile.stream = _streams[sound]
	_pile_db = PILE_DB[sound] + PILE_CREEP_DB * (1.0 - sqrt(drive.piles.last_force))
	pile.volume_db = _pile_db + _effects_db()
	pile.play()


## Soap bubbles while the driven vehicle is covered with foam.
func _step_bubbles(drive, delta: float, ambient: bool) -> void:
	var foam: float = drive.car.foam if ambient else 0.0
	if foam > 0.0 and _task < 0 and not _streams.has(&"bubbles"): _start_making([&"bubbles"])
	_bubbles_db = _voice_level(bubbles, &"bubbles", _bubbles_db, BUBBLES_DB + _effects_db() if foam > 0.0 else SILENT_DB, delta, 5.0, foam)


static func _effects_db() -> float:
	var bus := AudioServer.get_bus_index(&"SFX")
	return minf(0.0, AudioServer.get_bus_volume_db(bus)) if bus >= 0 else 0.0


## Moves one looping voice towards its level, heard by the share `gain`; it plays only
## while it can be heard.
func _voice_level(player: AudioStreamPlayer, sound: StringName, level: float, wanted: float, delta: float, rate := 5.0, gain := 1.0) -> float:
	level = lerpf(level, wanted, 1.0 - exp(-rate * delta))
	if wanted <= SILENT_DB and (not player.playing or level < SILENT_DB + 3.0):
		if player.playing: player.stop()
		return SILENT_DB
	if not _streams.has(sound): return SILENT_DB # Still being made; it will fade in.
	if gain < 0.01:
		if player.playing: player.stop()
		return level
	if player.stream != _streams[sound]: player.stream = _streams[sound]
	player.volume_db = level + linear_to_db(gain)
	if not player.playing: player.play()
	return level


func _step_shots(drive, kind: String, delta: float) -> void:
	var ground: StringName = drive.car.surface_kind
	if ground != _ground:
		if absf(drive.drive_speed) >= ROLLING and _knock_wait <= 0.0:
			if ground == &"bridge" or _ground == &"bridge": _shoot(&"plank", -15.0)
			elif ground == &"crossing": _shoot(&"rails", -16.0)
		_ground = ground
	if kind != RoadKind.TRUCK or drive.drive_speed >= REVERSING:
		_chime_wait = 0.0
		return
	_chime_wait -= delta
	if _chime_wait <= 0.0:
		_chime_wait = CHIME_SECONDS
		if not one_shot.playing: _shoot(&"chime", -20.0)


func _shoot(sound: StringName, volume: float) -> void:
	if not _streams.has(sound): return
	if sound != &"chime": _knock_wait = KNOCK_SECONDS
	last_shot = sound
	shots += 1
	one_shot.stream = _streams[sound]
	one_shot.volume_db = volume
	one_shot.play()


# --- Making the sounds ----------------------------------------------------------

## Starts making what driving this kind needs and is not there yet.
func _prepare(kind: String) -> void:
	var missing: Array[StringName] = []
	var wanted: Array[StringName] = [StringName("engine_" + kind), &"asphalt", &"grass", &"dirt", &"snow", &"plank", &"rails", &"rustle", &"bubbles"]
	wanted.append_array(PILE_SOUNDS.values())
	if kind in RoadKind.LONG: wanted.append(StringName("horn_" + kind))
	if kind == RoadKind.TRUCK: wanted.append(&"chime")
	for sound in wanted:
		if not _streams.has(sound): missing.append(sound)
	if not missing.is_empty(): _start_making(missing)


func _start_making(missing: Array[StringName]) -> void:
	_made = {}
	_task = WorkerThreadPool.add_task(_synthesise.bind(missing, _made), false, "Free Drive sounds")


## Takes over what the worker has made; `wait` finishes it now.
func _collect(wait := false) -> void:
	if _task < 0 or (not wait and not WorkerThreadPool.is_task_completed(_task)): return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	for sound in _made:
		if not _streams.has(sound): _streams[sound] = _made[sound]
	_made = {}


static func _synthesise(sounds: Array[StringName], into: Dictionary) -> void:
	for sound in sounds:
		var stream := make(sound)
		if stream != null: into[sound] = stream


## The horn of a bus or truck, null for a car, which keeps its recorded one. Usually made together
## with the engine, at the latest when the horn is first pressed.
static func horn(kind: String) -> AudioStream:
	if kind not in RoadKind.LONG: return null
	var sound := StringName("horn_" + kind)
	if not _streams.has(sound): _streams[sound] = make(sound)
	return _streams[sound]


## The sound of this name, or null for an unknown one.
static func make(sound: StringName) -> AudioStreamWAV:
	match sound:
		&"asphalt": return _noise(1, 260.0, 60.0, 0.0, 0)
		&"grass": return _noise(2, 2600.0, 700.0, 0.35, 0)
		&"dirt": return _noise(3, 1300.0, 180.0, 0.2, 46)
		&"snow": return _noise(4, 1900.0, 420.0, 0.3, 24)
		&"rustle": return _noise(5, 3000.0, 900.0, 0.45, 30, RUSTLE_SECONDS)
		&"bubbles": return _fizz(9, BUBBLES_SECONDS)
		&"leaves": return _burst(6, 1.3, 2700.0, 650.0, 4.2, 70)
		&"hay": return _burst(7, 1.0, 1900.0, 420.0, 5.0, 44)
		&"puff": return _burst(8, 0.7, 420.0, 45.0, 8.0, 0)
		# A wooden knock, the double knock of a rail, a small bell.
		&"plank": return _strikes(0.34, [[0.0, 128.0, 17.0, 1.0], [0.0, 207.0, 26.0, 0.5], [0.0, 391.0, 48.0, 0.22]])
		&"rails": return _strikes(0.42, [[0.0, 168.0, 24.0, 0.8], [0.0, 412.0, 42.0, 0.3], [0.15, 146.0, 19.0, 1.0], [0.15, 372.0, 38.0, 0.34]])
		&"chime": return _strikes(0.42, [[0.0, 784.0, 11.0, 0.8], [0.0, 1568.0, 17.0, 0.18]])
		&"horn_bus": return _toot(0.62, [[0.0, 0.27, 262.0], [0.25, 0.62, 220.0]])
		&"horn_truck": return _toot(0.55, [[0.0, 0.17, 175.0], [0.22, 0.55, 175.0]])
	if not String(sound).begins_with("engine_"): return null
	return _engine(ENGINES.get(String(sound).trim_prefix("engine_"), ENGINES.car))


## A warm hum of a few whole harmonics under a slow purr.
static func _engine(note: Dictionary) -> AudioStreamWAV:
	var count := int(LOOP_SECONDS * RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var harmonics: Array = note.harmonics
	for i in count:
		var turn := TAU * i / count
		var value := 0.0
		for h in harmonics.size(): value += float(harmonics[h]) * sin(turn * note.cycles * (h + 1) + h * 0.7)
		samples[i] = value * (1.0 + note.depth * sin(turn * note.purr))
	return _stream(samples, 0.9, true)


## A loop of filtered noise between two corner frequencies, breathing slowly by
## `swell`, with `grains` soft crunches. The filters run round the loop twice, so
## its end meets its start.
static func _noise(random_seed: int, low_pass: float, high_pass: float, swell: float, grains: int, seconds := LOOP_SECONDS) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var random := RandomNumberGenerator.new()
	random.seed = random_seed
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count: samples[i] = random.randf_range(-1.0, 1.0) * (1.0 + swell * sin(TAU * 2.0 * i / count))
	for grain in grains:
		var at := random.randi_range(0, count - 1)
		var strength := random.randf_range(0.5, 1.5)
		for i in 260: samples[(at + i) % count] *= 1.0 + strength * (1.0 - i / 260.0)
	var smooth := 1.0 - exp(-TAU * low_pass / RATE)
	var slow := 1.0 - exp(-TAU * high_pass / RATE)
	var first := 0.0
	var second := 0.0
	var base := 0.0
	var result := PackedFloat32Array()
	result.resize(count)
	for lap in 2:
		for i in count:
			first += (samples[i] - first) * smooth
			second += (first - second) * smooth
			base += (second - base) * slow
			result[i] = second - base
	return _stream(result, 0.9, true)


## A loop of small soap bubbles: soft rising blips of many sizes, a few of them low.
static func _fizz(random_seed: int, seconds: float) -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = random_seed
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * RATE))
	for blip in 44:
		var at := random.randi_range(0, samples.size() - 1)
		var low := random.randf_range(280.0, 620.0) if blip % 4 == 0 else random.randf_range(700.0, 1500.0)
		var length := int(RATE * random.randf_range(0.03, 0.05) * (1.8 if blip % 4 == 0 else 1.0))
		var loud := random.randf_range(0.25, 1.0)
		var turn := 0.0
		for i in length:
			var share := float(i) / length
			turn += TAU * low * (1.0 + 0.6 * share) / RATE
			samples[(at + i) % samples.size()] += sin(turn) * loud * sin(PI * share) * (1.0 - share)
	return _stream(samples, 0.9, true)


## A soft swell of filtered noise that dies away by `decay`, with `grains` crackles.
static func _burst(random_seed: int, seconds: float, low_pass: float, high_pass: float, decay: float, grains: int) -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = random_seed
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * RATE))
	for i in samples.size(): samples[i] = random.randf_range(-1.0, 1.0)
	for grain in grains:
		var at := random.randi_range(0, samples.size() - 1)
		var strength := random.randf_range(0.4, 1.6)
		for i in mini(320, samples.size() - at): samples[at + i] *= 1.0 + strength * (1.0 - i / 320.0)
	var smooth := 1.0 - exp(-TAU * low_pass / RATE)
	var slow := 1.0 - exp(-TAU * high_pass / RATE)
	var first := 0.0
	var second := 0.0
	var base := 0.0
	for i in samples.size():
		var time := float(i) / RATE
		first += (samples[i] - first) * smooth
		second += (first - second) * smooth
		base += (second - base) * slow
		samples[i] = (second - base) * smoothstep(0.0, 0.05, time) * exp(-time * decay) * minf(1.0, (seconds - time) * 12.0)
	return _stream(samples, 0.6, false)


## Struck wood or metal: each `[start, frequency, decay, strength]`.
static func _strikes(seconds: float, strikes: Array) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * RATE))
	for i in samples.size():
		var time := float(i) / RATE
		var value := 0.0
		for strike in strikes:
			var since: float = time - strike[0]
			if since >= 0.0: value += sin(TAU * strike[1] * since) * exp(-since * strike[2]) * minf(1.0, since * 250.0) * strike[3]
		samples[i] = value * minf(1.0, (seconds - time) * 40.0)
	return _stream(samples, 0.6, false)


## A round friendly toot: `[from, to, frequency]`, each swelling in and out softly.
static func _toot(seconds: float, notes: Array) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * RATE))
	for i in samples.size():
		var time := float(i) / RATE
		var value := 0.0
		for note in notes:
			if time < note[0] or time > note[1]: continue
			var turn: float = TAU * note[2] * (time - note[0])
			var level := smoothstep(0.0, 0.03, time - note[0]) * smoothstep(0.0, 0.09, note[1] - time)
			value += level * (sin(turn) + 0.5 * sin(turn * 2.0) + 0.3 * sin(turn * 3.0) + 0.12 * sin(turn * 4.0) + 0.35 * sin(turn * 1.5))
		samples[i] = value
	return _stream(samples, 0.7, false)


static func _stream(samples: PackedFloat32Array, peak: float, loop: bool) -> AudioStreamWAV:
	var loudest := 0.0001
	var power := 0.0
	for value in samples:
		loudest = maxf(loudest, absf(value))
		power += value * value
	# Loops are matched by loudness, not by their sharpest grain.
	if loop: peak = minf(0.9, LOOP_RMS * loudest / maxf(sqrt(power / samples.size()), 0.0001))
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size(): data.encode_s16(i * 2, clampi(roundi(samples[i] / loudest * peak * 32767.0), -32768, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream
