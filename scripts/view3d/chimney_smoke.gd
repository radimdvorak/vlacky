extends RefCounted
## Pomalý bílý kouř z komínků obydlených domků ve 3D. Celý svět sdílí jeden MultiMeshInstance3D,
## každý obláček je sdílený měkký mráček (několik kuliček v jednom meshi). Pevných míst je SLOTS;
## volné místo má nulové měřítko, takže se za běhu nic nepřidává ani nemaže. Stav (stáří, čas do
## dalšího obláčku, natočení) je živý: nepatří do podpisu přestavby 3D a stojí mimo statický strom
## světa. Kouř se skryje v dálce jako drobnosti.

const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const SLOTS := 48
const LIFE := 3.2
## About 2–3 puffs are alive over one chimney at a time (LIFE / INTERVAL).
const INTERVAL := 1.2
## Drift of one puff in 3D units per second (up and a little to the side of the wind).
const RISE := Vector3(-0.05, 0.22, 0.0)
## Radius of the cloud at birth and at its widest, before it shrinks away at the end of life.
const RADIUS := Vector2(0.12, 0.22)
## Slow turn of each puff (radians per second), spread out by a random sign and speed per puff.
const SPIN_MAX := 0.5
## Where a free slot waits: a zero-size puff far below the ground (a value, not a constant).
var _hidden := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -1000, 0))

var node: MultiMeshInstance3D
var _multimesh: MultiMesh
var _ages := PackedFloat32Array()  # Seconds alive per slot, -1 for a free slot.
var _spins := PackedFloat32Array()  # Turn speed per slot (radians per second).
var _phases := PackedFloat32Array()  # Start angle and sway offset per slot.
var _bases: Array[Vector3] = []
var _timers: Dictionary = {}  # Chimney key -> seconds until its next puff.
var _range := 0.0  # Distance from the camera beyond which a puff is hidden (distance detail).


func build(parent: Node3D, detail_range: float) -> void:
	_range = detail_range
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.mesh = ChristmasModels.puff()
	_multimesh.instance_count = SLOTS
	_ages.resize(SLOTS)
	_ages.fill(-1.0)
	_spins.resize(SLOTS)
	_spins.fill(0.0)
	_phases.resize(SLOTS)
	_phases.fill(0.0)
	_bases.resize(SLOTS)
	_bases.fill(Vector3.ZERO)
	for i in SLOTS: _multimesh.set_instance_transform(i, _hidden)
	node = MultiMeshInstance3D.new()
	node.multimesh = _multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	parent.add_child(node)


## Advances every puff and starts new ones. `chimneys` lists the occupied houses as
## {key, at} (3D point of the chimney top); it is empty while the Christmas mode is off.
## Distance detail is per puff: the node sits at the world origin, so a node-wide visibility
## range would measure from there, not from the chimneys. `camera_at` is the camera position.
func update(delta: float, chimneys: Array, paused: bool, camera_at: Vector3) -> void:
	node.visible = not chimneys.is_empty()
	if chimneys.is_empty(): _ages.fill(-1.0)  # No smoking house (mode off, or all empty): the puffs leave at once.
	if not paused:
		_advance(delta)
		_start(delta, chimneys)
	_write(camera_at)


func alive() -> int:
	var count := 0
	for age in _ages:
		if age >= 0.0: count += 1
	return count


func _advance(delta: float) -> void:
	for i in SLOTS:
		if _ages[i] < 0.0: continue
		_ages[i] += delta
		if _ages[i] >= LIFE: _ages[i] = -1.0


func _start(delta: float, chimneys: Array) -> void:
	var seen := {}
	for chimney in chimneys:
		var key: int = chimney.key
		seen[key] = true
		var left: float = _timers.get(key, randf() * INTERVAL) - delta
		if left <= 0.0:
			_spawn(chimney.at)
			left += INTERVAL * randf_range(0.9, 1.1)
		_timers[key] = left
	for key in _timers.keys():
		if not seen.has(key): _timers.erase(key)


func _spawn(at: Vector3) -> void:
	for i in SLOTS:
		if _ages[i] >= 0.0: continue
		_ages[i] = 0.0
		_bases[i] = at
		_spins[i] = randf_range(-SPIN_MAX, SPIN_MAX)
		_phases[i] = randf() * TAU
		return


func _write(camera_at: Vector3) -> void:
	for i in SLOTS:
		if _ages[i] < 0.0 or _bases[i].distance_to(camera_at) > _range:
			_multimesh.set_instance_transform(i, _hidden)
			continue
		var age: float = _ages[i]
		var t := age / LIFE
		# Widens as it rises, then shrinks smoothly to nothing over the last half of its life.
		var radius := lerpf(RADIUS.x, RADIUS.y, t) * (1.0 - smoothstep(0.5, 1.0, t))
		# Rises on the breeze, swaying a little from side to side, and turns slowly as it goes.
		var phase := _phases[i]
		var at := _bases[i] + RISE * age + Vector3(sin(age * 1.1 + phase) * 0.025, 0.0, cos(age * 0.8 + phase) * 0.02)
		var turn := Basis(Vector3.UP, phase + _spins[i] * age)
		_multimesh.set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * radius), at))
