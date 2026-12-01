extends RefCounted
## Optional CPU time probe for benchmarks. Off in normal play: every call then
## costs one flag test. When on, `begin`/`end` pairs aggregate in memory (no
## logging per call) and keep a stack, so a nested probe is subtracted from its
## parent: `exclusive` sums to the measured time without double counting, while
## `inclusive` is the whole call including everything nested inside it.
static var enabled := false
static var _inclusive: Dictionary = {}
static var _exclusive: Dictionary = {}
static var _calls: Dictionary = {}
static var _longest: Dictionary = {}
static var _counters: Dictionary = {}
static var _names: Array[String] = []
static var _starts := PackedInt64Array()
static var _nested := PackedInt64Array()


static func begin(name: String) -> void:
	if not enabled: return
	_names.append(name)
	_starts.append(Time.get_ticks_usec())
	_nested.append(0)


static func end() -> void:
	if not enabled or _names.is_empty(): return
	var last := _names.size() - 1
	var name: String = _names[last]
	var spent: int = Time.get_ticks_usec() - _starts[last]
	var inner: int = _nested[last]
	_names.resize(last)
	_starts.resize(last)
	_nested.resize(last)
	if last > 0: _nested[last - 1] += spent
	_inclusive[name] = _inclusive.get(name, 0) + spent
	_exclusive[name] = _exclusive.get(name, 0) + spent - inner
	_calls[name] = _calls.get(name, 0) + 1
	if spent > _longest.get(name, 0): _longest[name] = spent


## Microseconds a probe has taken so far, including what is nested in it (no allocation, so a
## recorder can read it every frame).
static func total_us(name: String) -> int:
	return _inclusive.get(name, 0)


## Counts an event (for example one road substep) without timing it.
static func count(name: String, amount := 1) -> void:
	if enabled: _counters[name] = _counters.get(name, 0) + amount


static func reset() -> void:
	_inclusive.clear()
	_exclusive.clear()
	_calls.clear()
	_longest.clear()
	_counters.clear()
	_names.clear()
	_starts.clear()
	_nested.clear()


## Milliseconds and call counts per probe, plus the counters.
static func snapshot() -> Dictionary:
	var probes: Dictionary = {}
	for name in _inclusive:
		probes[name] = {"inclusive_ms": _inclusive[name] / 1000.0, "exclusive_ms": _exclusive[name] / 1000.0, "calls": _calls[name], "longest_ms": _longest[name] / 1000.0}
	return {"probes": probes, "counters": _counters.duplicate()}
