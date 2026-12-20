extends Node
## Separate probe app: seals one tiny test world and sends it the way the game does,
## then shows and logs the result. It never touches the real game's data: its uploader
## keeps the config, the queue and the legacy token in a folder of its own, outside both
## user profiles (installed and development), and that folder is removed after the run.
const WorldUploader := preload("res://scripts/world_uploader.gd")
const ProfileGuard := preload("res://tools/profile_guard.gd")
## Every folder the probe creates or removes has a name starting with this; nothing else is deleted.
const FOLDER_PREFIX := "vlacky-upload-probe"
## Emitted when the run ends; true only when the server accepted the test world.
signal finished(ok: bool)
## Tests replace the network; an empty callable keeps WorldUploader's HTTP transport.
var transport := Callable()
## Settings file to read instead of the bundled address; empty keeps the bundled one.
var settings_path := ""
## Private folder used by the last run; empty before the first run.
var run_folder := ""
var _label := Label.new()
## The uploader while it runs; null once the run has ended or it was freed.
var _uploader: WorldUploader


func _ready() -> void:
	_label.add_theme_font_size_override("font_size", 28)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size = get_viewport().get_visible_rect().size
	add_child(_label)
	run_folder = make_probe_folder()
	var uploader := build_isolated_uploader(run_folder)
	if uploader == null:
		remove_probe_folder(run_folder)
		_label.text = "Zkouška posílání: soukromou složku sondy nelze vytvořit"
		print("UPLOAD_PROBE result ok=false reason=no private folder")
		finished.emit(false)
		return
	uploader.device_id = "00000000000000fe"  # fixed hex id: probe worlds land in their own folder
	if not settings_path.is_empty(): uploader.settings_path = settings_path
	# Every request goes through this wrapper, which counts the ones the server accepted.
	var accepted: Array = []
	var inner: Callable = transport if transport.is_valid() else uploader.transport
	uploader.transport = func(url: String, headers: PackedStringArray, body: String, gate: Callable) -> Dictionary:
		var reply: Dictionary = inner.call(url, headers, body, gate)
		if int(reply.get("status", -1)) in [200, 201, 409]: accepted.append(true)
		return reply
	add_child(uploader)
	_uploader = uploader
	var enabled := uploader.set_enabled(true)
	var queued := uploader.submit({"tracks": [{"note": "testovací svět z telefonu", "platform": OS.get_name(), "model": OS.get_model_name()}]}, "probe")
	var failure := ""
	if not uploader.available(): failure = "not available"
	elif not enabled: failure = "not enabled"
	elif not queued: failure = "submit failed"
	_label.text = "Zkouška posílání: připraveno=%s zapnuto=%s ve frontě=%s" % [uploader.available(), enabled, queued]
	print("UPLOAD_PROBE start available=%s enabled=%s queued=%s" % [uploader.available(), enabled, queued])
	if failure.is_empty():
		for i in 600:
			await get_tree().create_timer(0.1).timeout
			if uploader._thread == null or not uploader._thread.is_alive(): break
	uploader.wait_idle()
	var left := uploader.queued_count()
	var error := uploader.last_error
	var ok := failure.is_empty() and left == 0 and error.is_empty() and not accepted.is_empty()
	var reason := failure if not failure.is_empty() else error
	_label.text = "Zkouška posílání: %s (fronta %d, chyba '%s')" % ["ÚSPĚCH" if ok else "SELHALO", left, reason]
	# Free the uploader before its folder goes, so nothing writes into the folder afterwards.
	remove_child(uploader)
	uploader.free()
	_uploader = null
	var cleaned := remove_probe_folder(run_folder)
	print("UPLOAD_PROBE result ok=%s accepted=%d left=%d reason=%s cleaned=%s" % [ok, accepted.size(), left, reason, cleaned])
	finished.emit(ok)


func _exit_tree() -> void:
	# The scene closed before the run ended: stop the sending thread, then remove the probe's own folder.
	if _uploader != null and is_instance_valid(_uploader):
		_uploader.set_enabled(false)
		_uploader.wait_idle()
	_uploader = null
	remove_probe_folder(run_folder)


## Folder path in one form: forward slashes and no trailing separator.
static func normalize_folder(path: String) -> String:
	var clean := path.strip_edges().replace("\\", "/")
	while clean.length() > 1 and clean.ends_with("/"):
		clean = clean.left(clean.length() - 1)
	return clean


## A new private folder for one run, in the system temp folder; falls back to the cache folder.
## An existing folder is never reused. Empty when none can be made.
static func make_probe_folder() -> String:
	var temp := DirAccess.create_temp(FOLDER_PREFIX, true)
	if temp != null:
		var temp_folder := normalize_folder(temp.get_current_dir())
		if is_probe_folder(temp_folder) and DirAccess.dir_exists_absolute(temp_folder): return temp_folder
	var cache := normalize_folder(OS.get_cache_dir())
	for attempt in 8:
		var cache_folder := cache.path_join("%s-%d-%d-%d" % [FOLDER_PREFIX, OS.get_process_id(), Time.get_ticks_usec(), attempt])
		# Non-recursive creation fails for an existing folder, so a collision moves on to the next name.
		if is_probe_folder(cache_folder) and DirAccess.make_dir_absolute(cache_folder) == OK: return cache_folder
	return ""


## True only for a normalized absolute folder with no "." or ".." segments, outside the game's
## user profiles (installed and development) and res://, with no symlink or junction anywhere
## on its path, and whose own name starts with FOLDER_PREFIX.
static func is_probe_folder(folder: String) -> bool:
	var path := normalize_folder(folder)
	# is_absolute_path() also accepts user:// and res://, so the virtual roots are refused explicitly.
	if path.is_empty() or path.begins_with("user:") or path.begins_with("res:") or not path.is_absolute_path(): return false
	for segment in path.split("/"):
		if segment == "." or segment == "..": return false
	var lowered := path.to_lower()
	for root_path in ProfileGuard.profile_roots() + [ProjectSettings.globalize_path("res://")]:
		var root := normalize_folder(root_path).to_lower()
		if not root.is_empty() and (lowered == root or lowered.begins_with(root + "/")): return false
	return path.get_file().begins_with(FOLDER_PREFIX) and not has_link_in_path(path)


## True when a symlink or junction is any segment of the path: a parent folder that is a link would
## send the probe into someone else's folder, and a folder that is itself a link is not the probe's own.
## A segment whose parent cannot be opened does not exist, so it cannot be a link.
static func has_link_in_path(folder: String) -> bool:
	var segments := normalize_folder(folder).split("/", false)
	var current := "/"
	for index in segments.size():
		var segment: String = segments[index]
		if index == 0 and segment.ends_with(":"):
			current = segment + "/"  # a Windows drive root is never a link
			continue
		var parent := DirAccess.open(current)
		if parent != null and parent.is_link(segment): return true
		current = current.path_join(segment)
	return false


## An uploader whose config, queue and legacy token all live in folder. Returns null for any other folder.
## Call it before the uploader enters the tree: its _ready() reads the config and deletes the legacy token.
static func build_isolated_uploader(folder: String) -> WorldUploader:
	var path := normalize_folder(folder)
	if not is_probe_folder(path): return null
	var uploader := WorldUploader.new()
	uploader.config_path = path.path_join("upload.cfg")
	uploader.queue_directory = path.path_join("upload_queue")
	uploader.legacy_credentials_path = path.path_join("legacy_upload.json")
	uploader.use_environment = false
	return uploader


## Removes a probe folder with everything in it. Any other folder, or a folder that is itself a link, is left untouched.
static func remove_probe_folder(folder: String) -> bool:
	var path := normalize_folder(folder)
	if not is_probe_folder(path) or has_link_in_path(path): return false
	var parent := DirAccess.open(path.get_base_dir())
	if parent == null or parent.is_link(path.get_file()): return false
	_remove_tree(path)
	return not DirAccess.dir_exists_absolute(path)


## Links (symlinks and junctions) are removed as links only: their targets are never entered or deleted.
static func _remove_tree(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null: return
	for sub in dir.get_directories():
		var child := folder.path_join(sub)
		if dir.is_link(sub):
			DirAccess.remove_absolute(child)
		else:
			_remove_tree(child)
	for file in dir.get_files(): DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
