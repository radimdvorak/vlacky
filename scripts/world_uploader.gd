extends Node
## Optional parent-enabled upload of finished worlds to the author's upload server
## (server/upload-worker), which keeps them in a private repository. The game holds
## no token, only the server's public address. A world is queued on disk when it is
## about to be replaced; one background thread sends the queue and never touches the
## game. Nothing personal is sent: only the sealed world, the game version and a
## random device id.
const CONFIG_FILE := "user://upload.cfg"
const WorldCrypto := preload("res://scripts/world_crypto.gd")
## Public half of the key pair made by tools/world-key.ps1; worlds are never sent unsealed.
const PUBLIC_KEY_PATH := "res://diagnostics/worlds-public.pem"
## {"endpoint": "https://…/v1/worlds"}; an empty endpoint switches uploading off.
const BUNDLED_SETTINGS := "res://diagnostics/upload.json"
## Older builds kept a GitHub token here; it is deleted on start.
const LEGACY_CREDENTIALS := "user://upload.json"
const QUEUE_DIRECTORY := "user://upload_queue"
const MAX_QUEUED := 30
const RETRY_SECONDS := 300.0
## Longest wait a server may ask for with Retry-After.
const MAX_RETRY_AFTER_SECONDS := 3600.0
const REQUEST_SECONDS := 20.0
## Transport result when the parent switched uploading off before the request started.
const STATUS_CANCELLED := -2
## The server will never take these files (malformed or too large): drop them instead of retrying.
## 409 means the file is already stored, so it counts as sent.
const DROP_STATUSES := [400, 413]
signal state_changed
var enabled := false
var endpoint := ""
var device_id := ""
var last_error := ""
var app_version := str(ProjectSettings.get_setting("application/config/version", ""))
## Replaced in tests: Callable(url: String, headers: PackedStringArray, body: String, gate: Callable) -> Dictionary
## {"status": HTTP status, -1 offline or STATUS_CANCELLED, "retry_after": seconds from Retry-After or 0}.
## The transport connects first and then starts the request only through gate.call(start), where
## start: Callable() -> Error begins the POST; gate returns ERR_UNAVAILABLE when uploading was switched off.
var transport := Callable(self, "_send")
## Replaced in tests: Callable() -> String, the random part of a queue file name.
var name_suffix := Callable(self, "_random_suffix")
var config_path := CONFIG_FILE
## Development machines may point uploads elsewhere through VLACKY_UPLOAD_ENDPOINT; tests switch this off.
var use_environment := true
var settings_path := BUNDLED_SETTINGS
var legacy_credentials_path := LEGACY_CREDENTIALS
var queue_directory := QUEUE_DIRECTORY
var public_key: CryptoKey
var _last_hash := ""
var _thread: Thread
## Guards _active, _quit and _next_attempt_msec, which the sending thread reads and writes.
var _mutex := Mutex.new()
## Mirrors enabled for the sending thread: switching off stops before the next file.
var _active := false
var _quit := false
## Ticks before which no new sending starts (after a failure or a server's Retry-After); 0 = now.
var _next_attempt_msec := 0
var _clock := 0.0


func _ready() -> void:
	_load()
	set_process(true)


func _exit_tree() -> void:
	_mutex.lock()
	_quit = true
	_mutex.unlock()
	wait_idle()


## Joins the worker if one was started.
func wait_idle() -> void:
	if _thread == null: return
	_thread.wait_to_finish()
	_thread = null


func _process(delta: float) -> void:
	_clock += delta
	if enabled and _clock > 30.0: _start()


## True when the build names an upload server and ships the public key.
func available() -> bool:
	return not split_url(endpoint).is_empty() and public_key != null


func set_enabled(value: bool) -> bool:
	if value and not available(): return false
	enabled = value
	_set_active(value)
	_save()
	state_changed.emit()
	if enabled: _start()
	return true


## Queues a world about to be replaced. Empty or already sent worlds are skipped.
func submit(world: Dictionary, reason: String) -> bool:
	if not enabled or not available() or not _worth_sending(world): return false
	var sealed := WorldCrypto.seal(JSON.stringify({"app_version": app_version, "reason": reason,
		"saved_at": Time.get_datetime_string_from_system(true), "world": world}), public_key)
	if sealed.is_empty(): return false
	var payload := JSON.stringify(sealed)
	var content_digest := JSON.stringify(world).sha256_text()
	if content_digest == _last_hash: return false
	DirAccess.make_dir_recursive_absolute(queue_directory)
	var queued := _queued()
	while queued.size() >= MAX_QUEUED:
		DirAccess.remove_absolute("%s/%s" % [queue_directory, queued.pop_front()])
	var name := _free_name(reason)
	if name.is_empty(): return false
	var temporary := "%s/%s.tmp" % [queue_directory, name]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: return false
	file.store_string(payload)
	file.close()
	if DirAccess.rename_absolute(temporary, "%s/%s" % [queue_directory, name]) != OK: return false
	_last_hash = content_digest
	_save()
	_start()
	return true


## A queue file name no queued world uses yet; the random suffix keeps worlds queued in the same second apart.
func _free_name(reason: String) -> String:
	for attempt in 16:
		var name := "%010d-%s-%s.json" % [int(Time.get_unix_time_from_system()), reason.validate_filename(), name_suffix.call()]
		var path := "%s/%s" % [queue_directory, name]
		if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"): return name
	return ""


func _random_suffix() -> String:
	return Crypto.new().generate_random_bytes(3).hex_encode()


func queued_count() -> int:
	return _queued().size()


## Seconds until a new attempt may start (0 = now).
func seconds_until_retry() -> float:
	_mutex.lock()
	var wait := maxf(0.0, (_next_attempt_msec - Time.get_ticks_msec()) / 1000.0)
	_mutex.unlock()
	return wait


## Sends the whole queue on the calling thread; used by the worker and by tests.
## Offline, rate-limited or server errors keep the rest of the queue for a later retry.
## Switching uploading off stops before the next file; a request already under way may finish.
func drain() -> void:
	for name in _queued():
		if not _may_send():
			_defer(0.0)
			return
		var path := "%s/%s" % [queue_directory, name]
		var text := FileAccess.get_file_as_string(path)
		if text.is_empty():
			DirAccess.remove_absolute(path)
			continue
		var headers := PackedStringArray(["Content-Type: application/json", "User-Agent: Vlacky/" + app_version,
			"X-Vlacky-Version: " + app_version, "X-Vlacky-Device: " + device_id, "X-Vlacky-Name: " + name])
		var reply: Dictionary = transport.call(endpoint, headers, text, _gate)
		var status := int(reply.get("status", -1))
		if status == STATUS_CANCELLED:
			_defer(0.0)
			return
		if status == 200 or status == 201 or status == 409:
			DirAccess.remove_absolute(path)
			last_error = ""
		elif status in DROP_STATUSES:
			DirAccess.remove_absolute(path)
			last_error = "HTTP %d" % status
		else:
			last_error = "offline" if status < 0 else "HTTP %d" % status
			var asked := float(reply.get("retry_after", 0.0))
			_defer(minf(asked, MAX_RETRY_AFTER_SECONDS) if asked > 0.0 else RETRY_SECONDS)
			return
	# A file that could not be removed must not be resent every frame.
	_defer(0.0 if _queued().is_empty() else RETRY_SECONDS)


## Starts the request only while uploading is on. set_enabled(false) takes the same lock, so
## switching off either happens before the request starts (nothing is sent) or after it began.
func _gate(start: Callable) -> Error:
	_mutex.lock()
	var result: Error = start.call() if _active and not _quit else ERR_UNAVAILABLE
	_mutex.unlock()
	return result


## {tls, host, port, path} of an upload address, or {} when it is not usable.
## Plain http is accepted only for a server on this computer (wrangler dev).
static func split_url(url: String) -> Dictionary:
	var tls := url.begins_with("https://")
	if not tls and not url.begins_with("http://"): return {}
	var rest := url.substr(8 if tls else 7)
	var slash := rest.find("/")
	if slash <= 0: return {}
	var host := rest.substr(0, slash)
	var port := 443 if tls else 80
	if host.contains(":"):
		var port_text := host.get_slice(":", 1)
		if not port_text.is_valid_int(): return {}
		port = port_text.to_int()
		host = host.get_slice(":", 0)
	var path := rest.substr(slash)
	if not RegEx.create_from_string("^[A-Za-z0-9.-]+$").search(host) or path.contains(" ") or path.contains("<"): return {}
	if not tls and host != "localhost" and host != "127.0.0.1": return {}
	return {"tls": tls, "host": host, "port": port, "path": path}


## The only place that starts the sending thread. The wait is checked after joining a finished
## thread, so a Retry-After it wrote just before ending is always seen.
func _start() -> void:
	if _thread != null:
		if _thread.is_alive(): return
		wait_idle()
	if not _due() or _queued().is_empty(): return
	_thread = Thread.new()
	_thread.start(drain)


func _queued() -> Array:
	var result: Array = []
	var directory := DirAccess.open(queue_directory)
	if directory == null: return result
	for name in directory.get_files():
		if name.ends_with(".json"): result.append(name)
	result.sort()
	return result


static func _worth_sending(world: Dictionary) -> bool:
	for key in ["tracks", "roads", "features", "stations", "streams", "trains", "cars"]:
		if world.get(key) is Array and not world[key].is_empty(): return true
	return false


func _load() -> void:
	var config := ConfigFile.new()
	if config.load(config_path) == OK:
		enabled = config.get_value("upload", "enabled", false) == true
		device_id = str(config.get_value("upload", "device", ""))
		_last_hash = str(config.get_value("upload", "last_hash", ""))
	if device_id.length() != 16:
		var crypto := Crypto.new()
		device_id = crypto.generate_random_bytes(8).hex_encode()
		_save()
	if FileAccess.file_exists(legacy_credentials_path): DirAccess.remove_absolute(legacy_credentials_path)
	if public_key == null and FileAccess.file_exists(PUBLIC_KEY_PATH):
		var key := CryptoKey.new()
		if key.load_from_string(FileAccess.get_file_as_string(PUBLIC_KEY_PATH), true) == OK: public_key = key
	endpoint = ""
	var settings = JSON.parse_string(FileAccess.get_file_as_string(settings_path)) if FileAccess.file_exists(settings_path) else null
	if settings is Dictionary: endpoint = str(settings.get("endpoint", "")).strip_edges()
	if use_environment and not OS.get_environment("VLACKY_UPLOAD_ENDPOINT").strip_edges().is_empty():
		endpoint = OS.get_environment("VLACKY_UPLOAD_ENDPOINT").strip_edges()
	if not available(): enabled = false
	_set_active(enabled)


func _set_active(value: bool) -> void:
	_mutex.lock()
	_active = value
	_mutex.unlock()


func _quitting() -> bool:
	_mutex.lock()
	var quitting := _quit
	_mutex.unlock()
	return quitting


func _may_send() -> bool:
	_mutex.lock()
	var allowed := _active and not _quit
	_mutex.unlock()
	return allowed


func _due() -> bool:
	_mutex.lock()
	var due := Time.get_ticks_msec() >= _next_attempt_msec
	_mutex.unlock()
	return due


func _defer(seconds: float) -> void:
	_mutex.lock()
	_next_attempt_msec = Time.get_ticks_msec() + int(seconds * 1000.0)
	_mutex.unlock()


func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("upload", "enabled", enabled)
	config.set_value("upload", "device", device_id)
	config.set_value("upload", "last_hash", _last_hash)
	config.save(config_path)


func _send(url: String, headers: PackedStringArray, body: String, gate: Callable) -> Dictionary:
	var target := split_url(url)
	if target.is_empty(): return {"status": -1}
	var client := HTTPClient.new()
	if client.connect_to_host(target.host, target.port, TLSOptions.client() if target.tls else null) != OK: return {"status": -1}
	var deadline := Time.get_ticks_msec() + int(REQUEST_SECONDS * 1000)
	while client.get_status() in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
		client.poll()
		if _quitting() or Time.get_ticks_msec() > deadline: return {"status": -1}
		OS.delay_msec(20)
	if client.get_status() != HTTPClient.STATUS_CONNECTED: return {"status": -1}
	var started: Error = gate.call(func() -> Error: return client.request(HTTPClient.METHOD_POST, target.path, headers, body))
	if started == ERR_UNAVAILABLE: return {"status": STATUS_CANCELLED}
	if started != OK: return {"status": -1}
	while client.get_status() == HTTPClient.STATUS_REQUESTING:
		client.poll()
		if _quitting() or Time.get_ticks_msec() > deadline + 40000: return {"status": -1}
		OS.delay_msec(20)
	if not client.has_response(): return {"status": -1}
	var code := client.get_response_code()
	var retry_after := 0.0
	var response_headers := client.get_response_headers_as_dictionary()
	for header in response_headers:
		if str(header).to_lower() == "retry-after" and str(response_headers[header]).strip_edges().is_valid_int():
			retry_after = float(str(response_headers[header]).strip_edges().to_int())
	while client.get_status() == HTTPClient.STATUS_BODY:
		client.poll()
		client.read_response_body_chunk()
		if _quitting() or Time.get_ticks_msec() > deadline + 60000: break
	return {"status": code, "retry_after": retry_after}
