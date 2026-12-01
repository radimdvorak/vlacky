extends Node
## Stream a signed-manifest MSI to disk; launch Windows Installer after saving.
signal update_event(event: String, message: String)
var cache_directory := OS.get_cache_dir().path_join("Vlacky/updates")
var request: Callable
var launch: Callable = OS.create_process
var file_path := ""
var _partial := ""
var _expected_size := 0
var _expected_hash := ""
var _downloading := false
var _launched := false
var _progress := -1
var _http := HTTPRequest.new()


func _ready() -> void:
	_http.use_threads = true
	_http.timeout = 300
	_http.max_redirects = 5
	_http.accept_gzip = false
	_http.request_completed.connect(_completed)
	add_child(_http)
	request = _http.request
	set_process(false)


func download(artifact: Dictionary, version: String) -> void:
	_cleanup()
	var directory := cache_directory.path_join(Crypto.new().generate_random_bytes(8).hex_encode())
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		update_event.emit("error", "Pro aktualizaci se nepodařilo připravit místo na disku.")
		return
	file_path = directory.path_join("Vlacky-%s-windows-x64.msi" % version)
	_partial = file_path + ".part"
	_expected_size = int(artifact.size)
	_expected_hash = artifact.sha256
	_http.download_file = _partial
	_http.body_size_limit = _expected_size
	_progress = -1
	_downloading = true
	set_process(true)
	if request.call(artifact.url) != OK: _error("Aktualizaci se nepodařilo stáhnout. Zkuste to znovu.")


func _process(_delta: float) -> void:
	var percent := clampi(int(_http.get_downloaded_bytes() * 100 / maxi(1, _expected_size)), 0, 100)
	if percent != _progress:
		_progress = percent
		update_event.emit("progress", str(percent))


func _completed(result: int, status: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if not _downloading: return
	_downloading = false
	set_process(false)
	if result != HTTPRequest.RESULT_SUCCESS or status != 200 or not _verified(_partial):
		_error("Stažený instalátor se nepodařilo ověřit. Zkuste stažení znovu.")
		return
	if DirAccess.rename_absolute(_partial, file_path) != OK:
		_error("Instalátor se nepodařilo uložit. Zkontrolujte volné místo.")
		return
	update_event.emit("ready", "Aktualizace je připravena. Instalace uloží kolejiště a zavře hru.")


func _verified(path: String) -> bool:
	if not FileAccess.file_exists(path): return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return false
	var size := file.get_length()
	file.close()
	return size == _expected_size and FileAccess.get_sha256(path) == _expected_hash


func install() -> Error:
	# Recheck a cached installer, including after "Later", before executing it.
	if not _verified(file_path):
		_error("Připravený instalátor se změnil nebo chybí. Stáhněte aktualizaci znovu.")
		return ERR_FILE_CORRUPT
	var executable := OS.get_environment("SystemRoot").path_join("System32/msiexec.exe")
	# Windows Installer rejects forward slashes in MSI paths (error 1619).
	# Godot quotes arguments with spaces; pass the native path without extra quotes.
	var native_path := file_path.replace("/", "\\")
	if launch.call(executable, PackedStringArray(["/i", native_path, "/norestart"])) <= 0:
		return ERR_CANT_FORK
	_launched = true
	return OK


func cancel_download() -> void:
	_http.cancel_request()
	_downloading = false
	set_process(false)
	_cleanup()
	update_event.emit("cancelled", "Stahování bylo zrušeno.")


func _error(message: String) -> void:
	_downloading = false
	set_process(false)
	_cleanup()
	update_event.emit("error", message)


func _cleanup() -> void:
	for path in [_partial, file_path]:
		if not path.is_empty() and FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	if not file_path.is_empty(): DirAccess.remove_absolute(file_path.get_base_dir())
	_partial = ""
	file_path = ""


func _exit_tree() -> void:
	_http.cancel_request()
	if not _launched: _cleanup()
