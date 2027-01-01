extends Node
## A release is trusted only after its RSA signature, identity and limits check.
const UpdatePanel := preload("res://scripts/updates/update_panel.gd")
const WindowsInstaller := preload("res://scripts/updates/windows_installer.gd")
const CONFIG_PATH := "res://updates/release.json"
const KEY_PATH := "res://updates/release_public.pem"
const MAX_APK := 512 * 1024 * 1024
const INTERVAL := 6 * 60 * 60
const FOCUS_INTERVAL := 60
signal available_changed(available: bool)
var world  # Node2D in play; tests/update_checks.gd assigns a Dictionary mock.
var native
var panel: CanvasLayer
var fetcher: Callable  # Tests substitute the transport; normal play uses HTTPRequest.
var open_release: Callable = OS.shell_open
var platform := OS.get_name()
var save_before_install: Callable
var close_after_install: Callable
var _windows: Node
var public_key := ""
var config: Dictionary
var newest: Dictionary = {}
var state := "idle"
var _http: HTTPRequest
var _body := PackedByteArray()
var _manual := false
var _last_check := -INTERVAL
var _automatic_timer: Timer
## The blocked-save reason the player confirmed installing despite, or ""
## when nothing is confirmed. Kept across the Android permission round
## trip for the same reason; _dismiss, a new download, a press that finds
## saving possible again, a failed installer launch and reopening a ready
## panel clear it, so any later install asks again.
var _blocked_confirmed_reason := ""


func _ready() -> void:
	config = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	if FileAccess.file_exists(KEY_PATH): public_key = FileAccess.get_file_as_string(KEY_PATH)
	if Engine.has_singleton("VlackyUpdates"):
		native = Engine.get_singleton("VlackyUpdates")
		native.update_event.connect(_native_event)
	_http = HTTPRequest.new()
	_http.timeout = 20
	_http.body_size_limit = 65536
	_http.max_redirects = 5
	_http.request_completed.connect(_response)
	add_child(_http)
	fetcher = _http.request
	save_before_install = world._save_world
	close_after_install = get_tree().quit
	_windows = WindowsInstaller.new()
	_windows.update_event.connect(_native_event)
	add_child(_windows)
	panel = UpdatePanel.new()
	add_child(panel)
	panel.accepted.connect(_accept)
	panel.dismissed.connect(_dismiss)
	# A stray Back must not throw away a running download; its Zrušit button (or Escape) does.
	panel.back_blocked = func() -> bool: return state == "download"
	panel.shown.connect(_on_panel_shown)
	_automatic_timer = Timer.new()
	_automatic_timer.one_shot = true
	_automatic_timer.timeout.connect(_automatic_check)
	add_child(_automatic_timer)
	if _supported() and world.persistence_enabled and world.automatic_updates_enabled: _automatic_timer.start(3)


## Any opening of the panel (toolbar, async ready/permission, accept)
## drops every tracked pointer in the world, wherever it was opened from.
func _on_panel_shown() -> void:
	if world is Node and world.has_method("_reset_pointer_state"): world.call("_reset_pointer_state", true)


func _supported() -> bool:
	return native != null or platform == "Windows"


func _automatic_check() -> void:
	if not world.automatic_updates_enabled: return
	# No per-frame polling, unsolicited panel or download. Busy/modal states
	# keep their current operation; retry later if a check was already due.
	if not panel.opened and state not in ["ready", "permission", "install"]: check(false)
	_automatic_timer.start(maxf(60, INTERVAL - (Time.get_ticks_msec() / 1000 - _last_check)))


func check(manual := true, minimum_interval := INTERVAL) -> void:
	if state in ["feed", "signature", "download", "cancelling", "install", "permission"]: return
	_manual = manual
	if manual:
		world._cancel_interaction()
		world._toolbar.close_menus()
	if not _supported():
		if manual: _panel_status("Vydání pro Android a Windows najdete na GitHub Releases.")
		return
	if not manual and Time.get_ticks_msec() / 1000 - _last_check < minimum_interval: return
	_last_check = Time.get_ticks_msec() / 1000
	if manual: _panel_status("Kontroluji novou verzi…")
	state = "feed"
	_body.clear()
	_request(_feed_url())


func _feed_url() -> String:
	return "https://github.com/%s/releases/latest/download/latest.json" % config.repository


func _request(url: String) -> void:
	if fetcher.call(url) != OK: _fail("Kontrola aktualizací se nezdařila. Hra může pokračovat bez připojení.")


func _response(result: int, status: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
	if state not in ["feed", "signature"]: return
	if result != HTTPRequest.RESULT_SUCCESS or status != 200 or bytes.is_empty() or bytes.size() > 65536:
		_fail("Aktualizace zatím není dostupná. Zkuste to později.")
		return
	if state == "feed":
		_body = bytes
		state = "signature"
		_request(_feed_url() + ".sig")
		return
	var offered := verified_release(_body, bytes.get_string_from_utf8(), public_key, config)
	if offered.is_empty():
		_fail("Informace o aktualizaci se nepodařilo ověřit. Původní hra zůstává zachovaná.")
		return
	_body.clear()
	var installed: int = native.installed_code() if native != null else int(config.version_code)
	if offered.version_code <= installed:
		state = "idle"
		newest = {}
		available_changed.emit(false)
		if _manual: _panel_status("Máte aktuální verzi Vláčků (%s).", [native.installed_name() if native != null else config.version])
		return
	newest = offered
	state = "available"
	available_changed.emit(true)
	if _manual: _offer()


static func verified_release(body: PackedByteArray, signature: String, pem: String, expected: Dictionary) -> Dictionary:
	if body.is_empty() or body.size() > 65536 or signature.length() > 2048 or pem.is_empty(): return {}
	var key := CryptoKey.new()
	if key.load_from_string(pem, true) != OK: return {}
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(body)
	if not Crypto.new().verify(HashingContext.HASH_SHA256, hash.finish(), Marshalls.base64_to_raw(signature.strip_edges()), key): return {}
	var value = JSON.parse_string(body.get_string_from_utf8())
	if not value is Dictionary: return {}
	for field in ["version", "package", "url", "sha256", "notes"]:
		if not value.get(field) is String: return {}
	var version_re := RegEx.create_from_string("^[0-9]{1,3}\\.[0-9]{1,3}\\.[0-9]{1,3}$")
	if not version_re.search(value.version) or value.package != expected.package: return {}
	for field in ["version_code", "size"]:
		if not (value.get(field) is int or value.get(field) is float): return {}
		if not is_finite(value[field]) or value[field] != floor(value[field]) or value[field] <= 0: return {}
	if value.version_code > 2100000000 or value.size > MAX_APK or value.notes.length() > 2000: return {}
	if not RegEx.create_from_string("^[a-f0-9]{64}$").search(value.sha256): return {}
	var address := "https://github.com/%s/releases/download/v%s/Vlacky-%s.apk" % [expected.repository, value.version, value.version]
	if value.url != address: return {}
	# Old Android-only feeds remain readable; never execute an unsigned MSI.
	if value.has("windows"):
		if not value.windows is Dictionary: return {}
		var desktop: Dictionary = value.windows
		if not desktop.get("url") is String or not desktop.get("sha256") is String: return {}
		if not (desktop.get("size") is int or desktop.get("size") is float): return {}
		if not is_finite(desktop.size) or desktop.size != floor(desktop.size) or desktop.size <= 0 or desktop.size > MAX_APK: return {}
		if not RegEx.create_from_string("^[a-f0-9]{64}$").search(desktop.sha256): return {}
		if desktop.url != "https://github.com/%s/releases/download/v%s/Vlacky-%s-windows-x64.msi" % [expected.repository, value.version, value.version]: return {}
	# The English notes are an optional extra text: a broken one is dropped,
	# it must never cost anyone (Czech players included) the update itself.
	if value.has("notes_en") and (not value.notes_en is String or value.notes_en.length() > 2000): value.erase("notes_en")
	return value


## The world alone decides whether saving can never succeed in this run
## (unreadable stored world, or a newer format written while running);
## the updater never guesses that from a save error code. A dictionary
## mock world in tests has no such method and counts as not blocked.
func _save_blocked_reason() -> String:
	if world is Node and world.has_method("save_blocked_reason"):
		return str(world.call("save_blocked_reason"))
	return ""


## An autosave worker may still be writing; the install decision (and the
## installer itself) must only start once it has been joined.
func _finish_save_job() -> void:
	if world is Node and world.has_method("finish_save_job"):
		world.call("finish_save_job")


## True only while the panel shows the current offer (set by
## _offer, cleared by every other status via _panel_status): a
## live language switch rebuilds an open offer, never a status
## whose text merely starts alike (a native error message).
var _offer_shown := false


func _panel_status(message_key: String, args: Array = [], primary_key: String = "",
		close_key: String = "Zavřít", title_key: String = "Aktualizace Vláčků") -> void:
	_offer_shown = false
	panel.show_status_key(message_key, args, primary_key, close_key, title_key)


func _czech_effective() -> bool:
	return TranslationServer.get_locale().begins_with("cs")


## The start of the release notes for the effective language: Czech
## from "notes", every other language from the optional "notes_en".
func _offer_notes() -> String:
	if _czech_effective(): return newest.notes.left(140)
	var english: String = newest.get("notes_en", "").left(140)
	return "" if english.strip_edges().is_empty() else english


func _offer() -> void:
	_offer_shown = true
	var notes := _offer_notes()
	# Without English notes their line is left out whole, no blank line.
	var noted := _czech_effective() or not notes.is_empty()
	var tail: Array = [notes] if noted else []
	if native != null:
		panel.show_status_key("Nová verze %s · %.1f MB\n%s" if noted else "Nová verze %s · %.1f MB", [newest.version, newest.size / 1048576.0] + tail, "Stáhnout", "Později")
	elif not newest.has("windows"):
		panel.show_status_key("Nová verze %s\n%s\nInstalátor MSI najdete ve vydání na GitHubu." if noted else "Nová verze %s\nInstalátor MSI najdete ve vydání na GitHubu.", [newest.version] + tail, "Otevřít vydání", "Později")
	elif _save_blocked_reason() != "":
		panel.show_status_key("Nová verze %s · %.1f MB\n%s\nInstalátor zavře hru. Původní svět zůstává zachovaný." if noted else "Nová verze %s · %.1f MB\nInstalátor zavře hru. Původní svět zůstává zachovaný.", [newest.version, newest.windows.size / 1048576.0] + tail, "Stáhnout", "Později")
	else:
		panel.show_status_key("Nová verze %s · %.1f MB\n%s\nInstalátor uloží kolejiště a zavře hru." if noted else "Nová verze %s · %.1f MB\nInstalátor uloží kolejiště a zavře hru.", [newest.version, newest.windows.size / 1048576.0] + tail, "Stáhnout", "Později")


func _accept() -> void:
	if state == "available":
		if native == null and not newest.has("windows"):
			var url := "https://github.com/%s/releases/tag/v%s" % [config.repository, newest.version]
			if open_release.call(url) == OK: panel.hide_panel()
			else: _panel_status("Vydání se nepodařilo otevřít v prohlížeči.", [], "Zkusit znovu")
			return
		state = "download"
		_blocked_confirmed_reason = ""
		_panel_status("Stahuji verzi %s… 0 %%", [newest.version], "", "Zrušit")
		if native != null: native.download(newest.url, newest.version, int(newest.version_code), newest.sha256, int(newest.size))
		else: _windows.download(newest.windows, newest.version)
	elif state in ["ready", "permission"]:
		world._cancel_interaction()
		_finish_save_job()
		var blocked := _save_blocked_reason()
		if blocked != "":
			# Saving can never succeed in this run, so retrying to save
			# would dead-end the very update that may fix it. The stored
			# world stays untouched; ask once per reason, then install
			# without it. The confirmation survives only the Android
			# permission round trip (state "permission", same reason).
			if _blocked_confirmed_reason != blocked:
				_blocked_confirmed_reason = blocked
				_panel_status("Kolejiště teď nejde uložit. Původní svět zůstává zachovaný, ale nové změny se neuloží.\nInstalovat aktualizaci přesto?", [], "Instalovat", "Později")
				return
		else:
			# Saving works again (or never was blocked): a confirmation
			# from an earlier blocked press must not carry over.
			_blocked_confirmed_reason = ""
			var save_error: Error = save_before_install.call()
			if save_error != OK:
				# Only the known non-storage results are temporary; every
				# other failure came from writing the file itself.
				if save_error in [ERR_BUSY, ERR_UNAVAILABLE, ERR_INVALID_DATA, ERR_FILE_CORRUPT]:
					_panel_status("Kolejiště se nepodařilo uložit. Instalace zatím nepokračuje.", [], "Zkusit znovu")
				else:
					_panel_status("Kolejiště se nepodařilo uložit. Před instalací zkuste uvolnit místo a uložení zopakovat.", [], "Zkusit znovu")
				return
		if native == null:
			world.set_simulation_paused(true)
			if _windows.install() == OK:
				state = "install"
				close_after_install.call()
			else:
				_blocked_confirmed_reason = ""
				if state == "ready": _panel_status("Instalátor se nepodařilo spustit. Zkuste to znovu.", [], "Instalovat", "Později")
			return
		if not native.can_install():
			state = "permission"
			_panel_status("Povolte instalace pro Vláčky. Po návratu do hry klepněte na Instalovat.", [], "Instalovat")
			native.allow_installs()
			return
		state = "install"
		_panel_status("Původní svět zůstává zachovaný. Dokončete instalaci v dialogu Androidu." if blocked != "" else "Kolejiště je uložené. Dokončete instalaci v dialogu Androidu.")
		native.install()


func _native_event(event: String, message: String) -> void:
	# Godot calls plugin signals on its rendering thread; no UI from a worker.
	if event == "progress" and state == "download": _panel_status("Stahuji aktualizaci… %s %%", [message], "", "Zrušit")
	elif event == "ready" and state == "download":
		state = "ready"
		# A ready message may promise that installation saves the world
		# (the Windows installer does); never show that while blocked.
		var shown_key := "Aktualizace je připravena k instalaci. Kolejiště teď nejde uložit; původní svět zůstává zachovaný." if _save_blocked_reason() != "" else _native_message_key(message, "ready")
		_panel_status(shown_key, [], "Instalovat", "Později")
	elif event == "permission":
		state = "permission"
		_panel_status(_native_message_key(message, "permission"), [], "Instalovat")
	elif event in ["error", "cancelled"]:
		state = "available" if not newest.is_empty() else "idle"
		if panel.opened: _panel_status(_native_message_key(message, event), [], "Stáhnout" if state == "available" else "")


func _dismiss() -> void:
	_blocked_confirmed_reason = ""
	if state == "download":
		state = "cancelling"
		if native != null: native.cancel_download()
		else: _windows.cancel_download()
	if state in ["feed", "signature"]:
		_http.cancel_request()
		state = "available" if not newest.is_empty() else "idle"
		_body.clear()
	panel.hide_panel()


## Re-reads the open status panel in the current locale (Main
## calls this on a live language switch). The native message is a
## Czech source key: known plugin/installer sentences translate,
## anything else (a percent string, an unknown wording) passes
## through tr() unchanged. Event ids and state codes never change.
## An empty native message falls back to a fitting sentence for
## its own event (the ready text is only for "ready").
func _native_message_key(message: String, event: String) -> String:
	if not message.is_empty(): return message
	match event:
		"permission": return "Povolte instalace pro Vláčky a vraťte se do hry."
		"cancelled": return "Stahování bylo zrušeno."
		"error": return "Aktualizaci se nepodařilo stáhnout nebo ověřit. Zkuste to později."
	return "Aktualizace je připravena k instalaci."


func refresh_texts() -> void:
	# An open offer rebuilds whole (each language has its own
	# release notes, or none); every other status only re-reads
	# its text in the panel.
	if panel != null and panel.opened and state == "available" and not newest.is_empty() and _offer_shown:
		_offer()
	elif panel != null and panel.has_method("refresh_texts"):
		panel.call("refresh_texts")


func _fail(message_key: String) -> void:
	state = "available" if not newest.is_empty() else "idle"
	_body.clear()
	if _manual: _panel_status(message_key, [], "Stáhnout" if state == "available" else "")


func show_updates() -> void:
	world._cancel_interaction()
	world._toolbar.close_menus()
	if state == "available": _offer()
	elif state == "ready":
		# Reopening a ready panel is a fresh decision; an old blocked
		# confirmation must not silently carry into it. State
		# "permission" keeps its confirmation: returning from the
		# Android settings round trip must not warn a second time.
		_blocked_confirmed_reason = ""
		_panel_status("Aktualizace je připravena k instalaci.", [], "Instalovat", "Později")
	elif state == "permission": _panel_status("Aktualizace je připravena k instalaci.", [], "Instalovat", "Později")
	else: check(true)


func resumed() -> void:
	# A resume can arrive with both application and window focus notifications.
	# Refresh promptly, without duplicating requests or interrupting installation.
	if world.persistence_enabled and world.automatic_updates_enabled and _supported() and not panel.opened and state not in ["ready", "permission", "install"]: check(false, FOCUS_INTERVAL)


func _exit_tree() -> void:
	if native != null and state == "download": native.cancel_download()
