extends RefCounted
## Exactly one detached snapshot writer; no scene nodes or UI cross the thread.
const Store := preload("res://scripts/world_store.gd")
var _thread: Thread


func active() -> bool:
	return _thread != null


func start(path: String, snapshot: Dictionary, previous: String, landscape: Dictionary) -> Error:
	if active(): return ERR_BUSY
	_thread = Thread.new()
	var error := _thread.start(_write_snapshot.bind(path, snapshot, previous, landscape), Thread.PRIORITY_LOW)
	if error != OK: _thread = null
	return error


static func _write_snapshot(path: String, snapshot: Dictionary, previous: String, landscape: Dictionary) -> Dictionary:
	# Copying the sparse dictionary is cheap on the main thread; expanding its
	# thousands of cells into the on-disk array format belongs to this worker.
	for cell in landscape: snapshot.landscape.append([cell.x, cell.y, landscape[cell]])
	return Store.save_snapshot(path, snapshot, previous)


func finish(wait := false) -> Dictionary:
	if _thread == null or (not wait and _thread.is_alive()): return {}
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
	return result
