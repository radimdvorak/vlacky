extends RefCounted
const Updater := preload("res://scripts/updates/updater.gd")
const Support := preload("res://tests/test_support.gd")
const Store := preload("res://scripts/world_store.gd")


class FakeAndroid extends RefCounted:
	var downloads := 0
	var installs := 0
	var permissions := 0
	var cancels := 0
	var allowed := false
	func installed_code() -> int: return 1000
	func installed_name() -> String: return "0.1.0"
	func can_install() -> bool: return allowed
	func allow_installs() -> void: permissions += 1
	func download(_url, _name, _code, _hash, _size) -> void: downloads += 1
	func install() -> void: installs += 1
	func cancel_download() -> void: cancels += 1


class BlockedWorld extends Node:
	func save_blocked_reason() -> String: return "unreadable"


## Release notes per language: the optional "notes_en" in the signed
## feed, and all offer variants under a live language switch.
static func _notes_language_checks(tree: SceneTree, world, updater, offered: Dictionary, key: CryptoKey, pem: String, check: Callable) -> void:
	var english := offered.duplicate()
	english.notes_en = "New landscape and fixes."
	var bytes := JSON.stringify(english).to_utf8_buffer()
	check.call(Updater.verified_release(bytes, _sign(bytes, key), pem, updater.config).get("notes_en") == english.notes_en, "Signed feed keeps its English notes")
	english.notes_en = "x".repeat(2000)
	bytes = JSON.stringify(english).to_utf8_buffer()
	check.call(Updater.verified_release(bytes, _sign(bytes, key), pem, updater.config).get("notes_en") == english.notes_en, "English notes of exactly 2000 characters are kept")
	for broken in [null, 5, true, ["x"], {"x": "y"}, "x".repeat(2001)]:
		english.notes_en = broken
		bytes = JSON.stringify(english).to_utf8_buffer()
		var accepted := Updater.verified_release(bytes, _sign(bytes, key), pem, updater.config)
		check.call(accepted.get("notes") == offered.notes and not accepted.has("notes_en"), "Broken English notes are ignored and never block the update (%s)" % str(broken).left(12))
	var previous: Dictionary = updater.newest
	var previous_native = updater.native
	var previous_world = updater.world
	var blocked := BlockedWorld.new()
	var windows := {"size": 2097152}
	# Each variant: label, native build, MSI in the feed, blocked saving,
	# Czech head and tail, English head and tail around the notes line.
	for variant in [
		["Android", true, false, false, "Nová verze 0.2.0 · 11.8 MB", "", "New version 0.2.0 · 11.8 MB", ""],
		["Windows", false, true, false, "Nová verze 0.2.0 · 2.0 MB", "\nInstalátor uloží kolejiště a zavře hru.", "New version 0.2.0 · 2.0 MB", "\nThe installer will save the layout and close the game."],
		["Blocked Windows", false, true, true, "Nová verze 0.2.0 · 2.0 MB", "\nInstalátor zavře hru. Původní svět zůstává zachovaný.", "New version 0.2.0 · 2.0 MB", "\nThe installer will close the game. Your original world is kept."],
		["GitHub page", false, false, false, "Nová verze 0.2.0", "\nInstalátor MSI najdete ve vydání na GitHubu.", "New version 0.2.0", "\nYou can find the MSI installer in the GitHub release."],
	]:
		updater.native = previous_native if variant[1] else null
		updater.world = blocked if variant[3] else previous_world
		for notes in ["New landscape and fixes.", "e".repeat(150), "", " \n ", null]:
			var feed := offered.duplicate()
			feed.notes = "č".repeat(150)
			if variant[2]: feed.windows = windows
			if notes != null: feed.notes_en = notes
			updater.newest = feed
			var czech: String = variant[4] + "\n" + "č".repeat(140) + variant[5]
			var shown := str(notes).left(140) if notes != null and not str(notes).strip_edges().is_empty() else ""
			var expected: String = variant[6] + ("" if shown.is_empty() else "\n" + shown) + variant[7]
			var label := "%s offer, English notes '%s'" % [variant[0], str(notes).left(8).c_escape()]
			updater._offer()
			check.call(updater.panel._message.text == czech, "%s: Czech shows the Czech notes (got %s)" % [label, updater.panel._message.text])
			for language in ["en", "cs", "en", "cs"]:
				world.set_language(language)
				await tree.process_frame
				check.call(updater.panel._message.text == (czech if language == "cs" else expected), "%s: live switch to %s (got %s)" % [label, language, updater.panel._message.text])
			updater._dismiss()
	updater.world = previous_world
	updater.native = previous_native
	updater.newest = previous
	blocked.free()


static func run(tree: SceneTree, world, check: Callable) -> void:
	var updater = world._updater
	var key := Crypto.new().generate_rsa(2048)
	var pem := key.save_to_string(true)
	var offered := {"version": "0.2.0", "version_code": 2000, "package": "cz.vlacky.hra", "url": "https://github.com/radimdvorak/vlacky-releases/releases/download/v0.2.0/Vlacky-0.2.0.apk", "size": 12345678, "sha256": "a".repeat(64), "notes": "Nová krajina a opravy."}
	var body := JSON.stringify(offered).to_utf8_buffer()
	var signed := _sign(body, key)
	var verified := Updater.verified_release(body, signed, pem, updater.config)
	check.call(not verified.is_empty() and verified.url == offered.url and verified.version_code == offered.version_code and verified.sha256 == offered.sha256, "Signed Android feed accepts exact trusted release")
	check.call(Updater.verified_release((JSON.stringify(offered) + " ").to_utf8_buffer(), signed, pem, updater.config).is_empty(), "Modified feed fails its cryptographic signature")
	check.call(Updater.verified_release(body, signed, "", updater.config).is_empty(), "Missing verification key never accepts update")
	for change in [{"url": "http://github.com/file.apk"}, {"url": "https://example.com/file.apk"}, {"package": "other.app"}, {"version_code": 1.5}, {"size": Updater.MAX_APK + 1}, {"sha256": "bad"}, {"notes": "x".repeat(2001)}]:
		var malformed := offered.duplicate()
		malformed.merge(change, true)
		var bytes := JSON.stringify(malformed).to_utf8_buffer()
		check.call(Updater.verified_release(bytes, _sign(bytes, key), pem, updater.config).is_empty(), "Signed but malformed update identity, URL or limits are rejected")
	var native := FakeAndroid.new()
	updater.native = native
	updater.public_key = pem
	var requested: Array = []
	updater.fetcher = func(url): requested.append(url); return OK
	var original = world.HistoryState.capture(world)
	await Support.select_tool(tree, world, world.Toolbar.Action.UPDATE, true)
	check.call(updater.state == "feed" and updater.panel.opened and requested.size() == 1, "Native touch opens update check from world menu")
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), body)
	check.call(updater.state == "signature" and requested[-1].ends_with("latest.json.sig"), "Feed signature is fetched before offering APK")
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), signed.to_utf8_buffer())
	check.call(updater.state == "available" and world._toolbar._reset.update_available and native.downloads == 0, "New release shows badge and waits for download consent")
	original = world.HistoryState.capture(world)
	# The modal must swallow actual world input, including touch with emulation off.
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.pressed = pressed
		touch.position = Vector2(20, 180)
		tree.root.push_input(touch, true)
	check.call(world.HistoryState.capture(world) == original and world._drawing == null, "Update modal prevents touch from modifying world behind it")
	_touch_button(tree, updater.panel._primary)
	check.call(native.downloads == 1 and updater.state == "download", "Touch download starts one native transfer")
	updater._native_event("ready", "Připraveno")
	_touch_button(tree, updater.panel._primary)
	check.call(native.installs == 0 and native.permissions == 0 and updater.state == "ready", "Failed save blocks installer and permission settings")
	check.call(updater.panel._message.text == "Kolejiště se nepodařilo uložit. Instalace zatím nepokračuje.", "Unavailable save blocks Android installer without disk-space advice")
	updater.save_before_install = func(): return OK
	_touch_button(tree, updater.panel._primary)
	check.call(native.permissions == 1 and native.installs == 0 and updater.state == "permission", "Saved world requests Android install permission before installation")
	native.allowed = true
	_touch_button(tree, updater.panel._primary)
	check.call(native.installs == 1 and updater.state == "install", "Allowed installer is invoked after successful world save")
	check.call(updater.panel._message.text == "Kolejiště je uložené. Dokončete instalaci v dialogu Androidu.", "Successful save keeps the saved-world Android text")
	updater._native_event("cancelled", "Zrušeno")
	check.call(updater.state == "available", "Cancelled system install permits retry without losing game")
	updater._dismiss()
	updater.check(false)
	check.call(requested.size() == 2 and not updater.panel.opened, "Foreground checks are rate limited and do not interrupt play")
	updater.check(true)
	updater._dismiss()
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), body)
	check.call(not updater.panel.opened and updater.state == "available", "Late response after dismiss cannot reopen update modal")
	root_resize(tree, Vector2i(320, 360))
	await tree.process_frame
	await tree.process_frame
	updater.show_updates()
	check.call(Rect2(Vector2.ZERO, tree.root.get_visible_rect().size).encloses(updater.panel._panel.get_global_rect()) and updater.panel._primary.size.y >= 44, "Update panel fits narrow screen with full-size touch targets")
	updater._dismiss()
	world._toolbar.activate(world.Toolbar.Action.WORLD)
	await tree.process_frame
	check.call(Rect2(Vector2.ZERO, tree.root.get_visible_rect().size).encloses(world._toolbar._group_panels[world.Toolbar.Action.WORLD].get_global_rect()), "Three-option world menu fits narrow viewport")
	world._toolbar.close_menus()
	root_resize(tree, Vector2i(960, 600))
	updater.state = "download"
	updater.panel.show_status("Stahování")
	updater._dismiss()
	check.call(native.cancels == 1 and not updater.panel.opened, "Cancelling download stops native transfer and returns to play")
	updater._native_event("ready", "Pozdní dokončení")
	check.call(not updater.panel.opened and updater.state == "cancelling", "Late native completion cannot reopen cancelled download")
	updater._native_event("cancelled", "Zrušeno")
	check.call(updater.state == "available", "Finished native cancellation permits a new download")
	var requests_before := requested.size()
	updater._last_check = Time.get_ticks_msec() / 1000 - Updater.INTERVAL - 1
	updater._offer()
	updater._automatic_check()
	check.call(requested.size() == requests_before and updater.panel.opened and updater.state == "available", "Scheduled check cannot replace an open update offer")
	updater._dismiss()
	updater._automatic_timer.start(0.02)
	await tree.create_timer(0.06).timeout
	check.call(requested.size() == requests_before + 1 and updater.state == "feed" and not updater.panel.opened, "Real timer rechecks releases during uninterrupted play without opening a modal")
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), body)
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), signed.to_utf8_buffer())
	check.call(updater.state == "available" and world._toolbar._reset.update_available and not updater.panel.opened and native.downloads == 1, "Periodic signed update only lights the menu badge and never starts another download")
	requests_before = requested.size()
	updater._automatic_check()
	check.call(requested.size() == requests_before and updater._automatic_timer.time_left > Updater.INTERVAL - 10, "Repeated timer checks respect the six-hour network interval")
	updater._last_check -= Updater.INTERVAL
	updater._automatic_check()
	updater._response(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
	check.call(updater.state == "available" and world._toolbar._reset.update_available and not updater.panel.opened, "An offline periodic check quietly preserves a previously verified update badge")
	# Substitute only eligibility flags; never enable persistence on the test world.
	updater.world = {"persistence_enabled": true, "automatic_updates_enabled": true}
	updater._last_check = Time.get_ticks_msec() / 1000 - Updater.FOCUS_INTERVAL - 1
	requests_before = requested.size()
	updater.resumed()
	check.call(requested.size() == requests_before + 1 and updater.state == "feed" and not updater.panel.opened, "Returning to the app refreshes releases before the six-hour interval without opening a panel")
	updater.resumed()
	check.call(requested.size() == requests_before + 1, "Duplicate focus events cannot start concurrent update checks")
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), body)
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), signed.to_utf8_buffer())
	requests_before = requested.size()
	updater.resumed()
	check.call(requested.size() == requests_before and world._toolbar._reset.update_available and not updater.panel.opened, "Rapid focus changes respect the minute cooldown and retain the verified badge")
	updater._last_check -= Updater.FOCUS_INTERVAL + 1
	updater.world.automatic_updates_enabled = false
	updater.resumed()
	check.call(requested.size() == requests_before, "Returning to the app respects disabled automatic updates")
	updater.world.automatic_updates_enabled = true
	updater._offer()
	updater.resumed()
	check.call(requested.size() == requests_before and updater.panel.opened, "Focus changes never replace an open update offer")
	updater._dismiss()
	updater.resumed()
	updater._response(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
	check.call(requested.size() == requests_before + 1 and updater.state == "available" and not updater.panel.opened, "A later return retries quietly and preserves an existing update when offline")
	updater.world = world
	updater._automatic_timer.stop()
	await _notes_language_checks(tree, world, updater, offered, key, pem, check)
	# A feed without English notes: the Czech ones stay out of the
	# English offer, in both directions of a live switch, no blank line.
	updater._offer()
	check.call(updater.panel.opened and updater.panel._message.text.contains("Nová krajina a opravy."), "Czech offer shows the release notes")
	world.set_language("en")
	await tree.process_frame
	check.call(updater.panel._message.text == "New version 0.2.0 · 11.8 MB", "English offer omits the Czech release notes (got %s)" % updater.panel._message.text)
	world.set_language("cs")
	await tree.process_frame
	check.call(updater.panel._message.text.contains("Nová krajina a opravy."), "Switching back restores the Czech release notes in the open offer")
	world.set_language("en")
	await tree.process_frame
	check.call(updater.panel._message.text == "New version 0.2.0 · 11.8 MB", "Switching to English again omits the notes again")
	world.set_language("cs")
	await tree.process_frame
	updater._dismiss()
	# Review P3-2: a native error whose text starts like an offer
	# survives a language switch (the flag, not the prefix, decides).
	updater._offer()
	updater._native_event("error", "Nová verze je tu (chyba stahování).")
	check.call(updater.panel.opened and updater.panel._message.text == "Nová verze je tu (chyba stahování).", "Native error text shows as-is")
	world.set_language("en")
	await tree.process_frame
	check.call(updater.panel._message.text == "Nová verze je tu (chyba stahování).", "A Nová-verze native error survives the switch (not rebuilt as the offer, got %s)" % updater.panel._message.text)
	world.set_language("cs")
	await tree.process_frame
	updater._dismiss()
	var old := offered.duplicate()
	old.version = "0.1.0"
	old.version_code = 1000
	old.url = "https://github.com/radimdvorak/vlacky-releases/releases/download/v0.1.0/Vlacky-0.1.0.apk"
	var old_body := JSON.stringify(old).to_utf8_buffer()
	updater.state = "feed"
	updater._manual = true
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), old_body)
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _sign(old_body, key).to_utf8_buffer())
	check.call(updater.state == "idle" and updater.newest.is_empty() and not world._toolbar._reset.update_available, "Installed or older release is never offered as an update")
	updater.state = "feed"
	updater._response(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
	check.call(updater.state == "idle" and world.HistoryState.capture(world).tracks.size() == original.tracks.size(), "Offline update check remains recoverable and leaves railway intact")
	updater._dismiss()
	updater.state = "idle"
	updater.native = null
	updater.platform = "Linux"
	check.call(not updater._supported(), "Linux has no supported automatic update path")
	requests_before = requested.size()
	updater._last_check -= Updater.INTERVAL
	updater.resumed()
	updater.check(false)
	updater.show_updates()
	check.call(requested.size() == requests_before and updater.state == "idle", "Linux never requests the Android or Windows update feed")
	check.call(updater.panel.opened and not updater.panel._primary.visible and not world._toolbar._reset.update_available, "Linux gives release information without offering an installer")
	updater._dismiss()
	updater.platform = "Windows"
	# The simulated desktop must stay older than its offer across project releases.
	var installed_config: Dictionary = updater.config
	updater.config = updater.config.duplicate()
	updater.config.version = "0.2.0"
	updater.config.version_code = 2000
	var desktop := offered.duplicate()
	desktop.version = "0.3.0"
	desktop.version_code = 3000
	desktop.url = "https://github.com/radimdvorak/vlacky-releases/releases/download/v0.3.0/Vlacky-0.3.0.apk"
	var desktop_body := JSON.stringify(desktop).to_utf8_buffer()
	updater._last_check -= Updater.INTERVAL
	updater._automatic_check()
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), desktop_body)
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _sign(desktop_body, key).to_utf8_buffer())
	check.call(updater.state == "available" and not updater.panel.opened and world._toolbar._reset.update_available, "Windows checks the signed common release and lights the hamburger badge")
	var opened: Array = []
	updater.open_release = func(url): opened.append(url); return OK
	updater.show_updates()
	check.call(opened.is_empty() and updater.panel._primary.text == "Otevřít vydání", "Windows offer waits for consent before opening its download page")
	_touch_button(tree, updater.panel._primary)
	check.call(opened == ["https://github.com/radimdvorak/vlacky-releases/releases/tag/v0.3.0"] and not updater.panel.opened, "Windows opens exactly the verified version's GitHub release after a touch")
	var payload := "Test MSI payload".to_utf8_buffer()
	desktop.windows = {"url": "https://github.com/radimdvorak/vlacky-releases/releases/download/v0.3.0/Vlacky-0.3.0-windows-x64.msi", "size": payload.size(), "sha256": "Test MSI payload".sha256_text()}
	for change in [{"url": "https://example.com/installer.msi"}, {"url": desktop.windows.url.replace("0.3.0-windows", "0.2.0-windows")}, {"size": 1.5}, {"size": 0}, {"size": Updater.MAX_APK + 1}, {"sha256": "bad"}]:
		var malformed := desktop.duplicate(true)
		malformed.windows.merge(change, true)
		var bytes := JSON.stringify(malformed).to_utf8_buffer()
		check.call(Updater.verified_release(bytes, _sign(bytes, key), pem, updater.config).is_empty(), "Signed MSI metadata rejects invalid identity, size or hash")
	# Installed Android/Windows builds ignore the extra linux_tar entry of newer feeds.
	var with_linux := desktop.duplicate(true)
	with_linux.linux_tar = {"url": "https://github.com/radimdvorak/vlacky-releases/releases/download/v0.3.0/Vlacky-0.3.0-linux-x86_64.tar.gz", "size": 12345678, "sha256": "b".repeat(64)}
	var linux_bytes := JSON.stringify(with_linux).to_utf8_buffer()
	check.call(not Updater.verified_release(linux_bytes, _sign(linux_bytes, key), pem, updater.config).is_empty(), "Signed feed with linux_tar is accepted; older builds ignore the extra key")
	# A longest-notes feed with linux_tar stays far below the 65536-byte wire limit.
	var longest := with_linux.duplicate(true)
	longest.notes = "ž".repeat(2000)
	longest.notes_en = "x".repeat(2000)
	var longest_bytes := JSON.stringify(longest).to_utf8_buffer()
	check.call(longest_bytes.size() < 65536 and not Updater.verified_release(longest_bytes, _sign(longest_bytes, key), pem, updater.config).is_empty(), "Longest-notes feed with linux_tar stays under the 65536-byte limit")
	desktop_body = JSON.stringify(desktop).to_utf8_buffer()
	updater.state = "feed"
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), desktop_body)
	updater._response(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _sign(desktop_body, key).to_utf8_buffer())
	var windows = updater._windows
	windows.cache_directory = OS.get_temp_dir().replace("\\", "/").path_join("vlacky update žluťoučký-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var downloads: Array = []
	windows.request = func(url): downloads.append(url); return OK
	var launches: Array = []
	var exits: Array = []
	windows.launch = func(executable, arguments): launches.append([executable, arguments]); return -1
	updater.close_after_install = func(): exits.append(true)
	updater.show_updates()
	check.call(updater.panel._primary.text == "Stáhnout" and downloads.is_empty(), "Verified Windows MSI is offered without downloading before consent")
	_touch_button(tree, updater.panel._primary)
	check.call(updater.state == "download" and downloads == [desktop.windows.url], "Windows downloads the exact MSI from the signed manifest")
	_write(windows._partial, payload)
	windows._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	check.call(updater.state == "ready" and FileAccess.file_exists(windows.file_path) and updater.panel._primary.text == "Instalovat", "Only matching MSI size and hash enable installation")
	updater._dismiss()
	updater.show_updates()
	updater.save_before_install = func(): return ERR_CANT_CREATE
	_touch_button(tree, updater.panel._primary)
	check.call(updater.state == "ready" and launches.is_empty() and exits.is_empty(), "Failed world save blocks Windows Installer and game exit")
	check.call(updater.panel._message.text == "Kolejiště se nepodařilo uložit. Před instalací zkuste uvolnit místo a uložení zopakovat.", "Real write failure keeps the disk-space advice")
	for temporary in [ERR_BUSY, ERR_INVALID_DATA, ERR_UNAVAILABLE, ERR_FILE_CORRUPT]:
		updater.save_before_install = func(): return temporary
		_touch_button(tree, updater.panel._primary)
		check.call(updater.state == "ready" and launches.is_empty() and exits.is_empty() and updater.panel._message.text == "Kolejiště se nepodařilo uložit. Instalace zatím nepokračuje.", "Temporary save failure blocks without disk-space advice")
	updater.save_before_install = func(): return OK
	_touch_button(tree, updater.panel._primary)
	check.call(updater.state == "ready" and launches.size() == 1 and exits.is_empty() and world.simulation_paused, "Installer launch failure keeps saved game open and permits retry")
	_write(windows.file_path, "corrupt".to_utf8_buffer())
	_touch_button(tree, updater.panel._primary)
	check.call(updater.state == "available" and launches.size() == 1 and exits.is_empty(), "Tampering with cached MSI prevents execution and offers a fresh download")
	_touch_button(tree, updater.panel._primary)
	var cancelled_path: String = windows._partial
	_write(cancelled_path, payload)
	updater._dismiss()
	windows._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	check.call(updater.state == "available" and not updater.panel.opened and not FileAccess.file_exists(cancelled_path), "Windows cancellation deletes partial MSI and ignores late completion")
	updater.show_updates()
	_touch_button(tree, updater.panel._primary)
	_write(windows._partial, "wrong bytes".to_utf8_buffer())
	windows._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	check.call(updater.state == "available" and windows.file_path.is_empty(), "Corrupt or truncated MSI is removed without enabling installation")
	_touch_button(tree, updater.panel._primary)
	_write(windows._partial, "Test MSI payloae".to_utf8_buffer())
	windows._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	check.call(updater.state == "available" and windows.file_path.is_empty(), "Equal-size MSI corruption is rejected by SHA-256")
	_touch_button(tree, updater.panel._primary)
	_write(windows._partial, payload)
	windows._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	windows.launch = func(executable, arguments): launches.append([executable, arguments]); return 123
	# The installer builds its executable path from SystemRoot; the mock runs
	# on every platform, so the fixture provides the Windows value it needs.
	var system_root := OS.get_environment("SystemRoot")
	OS.set_environment("SystemRoot", "C:/Windows")
	_touch_button(tree, updater.panel._primary)
	var args: PackedStringArray = launches[-1][1]
	check.call(updater.state == "install" and exits.size() == 1 and launches[-1][0].replace("\\", "/").ends_with("/System32/msiexec.exe")
		and args == PackedStringArray(["/i", windows.file_path.replace("/", "\\"), "/norestart"]), "Saved game passes Windows Installer a native path with spaces and Unicode, then closes to release game files")
	OS.set_environment("SystemRoot", system_root)
	windows._launched = false  # This fixture never launched a real installer.
	windows._cleanup()
	await _windows_http(tree, windows, check, payload)
	DirAccess.remove_absolute(windows.cache_directory)
	await _blocked_save_checks(tree, check, payload)
	updater._dismiss()
	updater._automatic_timer.stop()
	world._toolbar.set_update_available(false)
	updater.config = installed_config


static func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


static func _windows_http(tree: SceneTree, windows, check: Callable, payload: PackedByteArray) -> void:
	# Exercise real streaming and HTTP size limits using only a local fixture.
	var server := TCPServer.new()
	var listening := server.listen(0, "127.0.0.1")
	check.call(listening == OK, "Windows download fixture can listen on loopback")
	if listening != OK: return
	windows.request = windows._http.request
	var events: Array = []
	windows.update_event.connect(func(event, _message): events.append(event))
	for oversized in [false, true]:
		events.clear()
		var artifact := {"url": "http://127.0.0.1:%d/fixture.msi" % server.get_local_port(), "size": payload.size(), "sha256": "Test MSI payload".sha256_text()}
		windows.download(artifact, "0.3.0")
		var deadline := Time.get_ticks_msec() + 4000
		var peer: StreamPeerTCP
		var request_text := ""
		var sent := false
		while Time.get_ticks_msec() < deadline and windows._downloading:
			if peer == null and server.is_connection_available(): peer = server.take_connection()
			if peer != null:
				peer.poll()
				if peer.get_available_bytes() > 0: request_text += peer.get_utf8_string(peer.get_available_bytes())
				if not sent and request_text.contains("\r\n\r\n"):
					var response := payload + payload if oversized else payload
					peer.put_data(("HTTP/1.1 200 OK\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % response.size()).to_utf8_buffer() + response)
					sent = true
			await tree.process_frame
		if peer != null: peer.disconnect_from_host()
		if oversized:
			check.call("error" in events and windows.file_path.is_empty(), "Real HTTP rejects a response larger than signed MSI size and deletes partial bytes")
		else:
			check.call("ready" in events and FileAccess.get_file_as_bytes(windows.file_path) == payload, "Real HTTP streams exact verified MSI bytes to disk before signalling ready")
		if windows._downloading: windows.cancel_download()
		windows._cleanup()
	server.stop()


static func root_resize(tree: SceneTree, size: Vector2i) -> void:
	tree.root.size = size


static func _sign(bytes: PackedByteArray, key: CryptoKey) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return Marshalls.raw_to_base64(Crypto.new().sign(HashingContext.HASH_SHA256, hash.finish(), key))


static func _touch_button(tree: SceneTree, button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.pressed = pressed
		event.position = button.get_global_rect().get_center()
		tree.root.push_input(event, true)


## A real persistence world whose save_path is a temporary file, mirroring
## the saving-suite fixture; the real user:// world is never touched.
static func _blocked_world(tree: SceneTree, path: String):
	tree.root.size = Vector2i(1280, 720)
	var blocked = load("res://main.tscn").instantiate()
	# Pin the Czech source language like fresh_world: the asserts
	# below compare Czech panel texts, and "auto" would resolve to
	# the CI machine's locale (and leak it into later checks).
	blocked.language_choice = "cs"
	blocked.save_path = path
	blocked.audio_settings_path = path.get_base_dir().path_join("audio.cfg")
	blocked.graphics_settings_path = path.get_base_dir().path_join("graphics.cfg")
	blocked.language_settings_path = path.get_base_dir().path_join("language.cfg")
	blocked.android_import_source = ""
	# Never touch the real user:// upload state or start update checks.
	blocked.uploader_enabled = false
	blocked.automatic_updates_enabled = false
	tree.root.add_child(blocked)
	await tree.process_frame
	await tree.process_frame
	return blocked


static func _remove_tree(path: String) -> void:
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	for name in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(name))
	DirAccess.remove_absolute(path)


## Saving is permanently impossible (newer format, or corrupt without a
## usable backup): the first Instalovat press only warns, a second press
## installs exactly once, and both world files stay byte-identical.
static func _blocked_save_checks(tree: SceneTree, check: Callable, payload: PackedByteArray) -> void:
	var directory := OS.get_temp_dir().replace("\\", "/").path_join("vlacky-update-blocked-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(directory)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(payload)
	var artifact := {"url": "https://github.com/radimdvorak/vlacky-releases/releases/download/v0.3.0/Vlacky-0.3.0-windows-x64.msi", "size": payload.size(), "sha256": hash.finish().hex_encode()}
	var warning := "Kolejiště teď nejde uložit. Původní svět zůstává zachovaný, ale nové změny se neuloží.\nInstalovat aktualizaci přesto?"
	var ready_text := "Aktualizace je připravena k instalaci. Kolejiště teď nejde uložit; původní svět zůstává zachovaný."
	# Newer format than this build understands, with a newer backup too.
	var newer_dir := directory.path_join("newer")
	DirAccess.make_dir_absolute(newer_dir)
	var newer_path := newer_dir.path_join("world.json")
	var newer_bytes := ("{\"version\":%d,\"marker\":\"newer\"}" % (Store.VERSION + 1)).to_utf8_buffer()
	var newer_backup := ("{\"version\":%d,\"marker\":\"backup\"}" % (Store.VERSION + 1)).to_utf8_buffer()
	_write(newer_path, newer_bytes)
	_write(newer_path + ".bak", newer_backup)
	var blocked_world = await _blocked_world(tree, newer_path)
	check.call(blocked_world._save_blocked and blocked_world.has_method("save_blocked_reason") and blocked_world.save_blocked_reason() == "unreadable", "Newer-format world loads blocked and reports unreadable saving")
	var updater2 = blocked_world._updater
	updater2.native = null
	updater2.platform = "Windows"
	updater2.newest = {"version": "0.3.0", "size": 12345678, "notes": "Novinky.", "windows": artifact}
	var windows2 = updater2._windows
	windows2.cache_directory = newer_dir.path_join("updates")
	var launches2: Array = []
	var exits2: Array = []
	windows2.launch = func(executable, arguments): launches2.append([executable, arguments]); return 123
	updater2.close_after_install = func(): exits2.append(true)
	windows2.request = func(_url): return OK
	updater2.state = "available"
	updater2.show_updates()
	check.call(updater2.panel._message.text.contains("Původní svět zůstává zachovaný") and not updater2.panel._message.text.contains("uloží kolejiště"), "Blocked Windows offer never promises to save the world")
	_touch_button(tree, updater2.panel._primary)
	_write(windows2._partial, payload)
	windows2._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	check.call(updater2.state == "ready" and updater2.panel._message.text == ready_text, "Blocked Windows ready text drops the save promise")
	_touch_button(tree, updater2.panel._primary)
	check.call(updater2.state == "ready" and launches2.is_empty() and exits2.is_empty() and updater2.panel._message.text == warning and updater2.panel._primary.text == "Instalovat", "First blocked Instalovat only warns and launches nothing")
	_touch_button(tree, updater2.panel._primary)
	check.call(updater2.state == "install" and launches2.size() == 1 and exits2.size() == 1, "Second blocked Instalovat launches installer once and closes")
	check.call(FileAccess.get_file_as_bytes(newer_path) == newer_bytes and FileAccess.get_file_as_bytes(newer_path + ".bak") == newer_backup, "Blocked install leaves newer world and backup byte-identical")
	windows2._launched = false
	windows2._cleanup()
	updater2._automatic_timer.stop()
	await Support.dispose_world(tree, blocked_world, 0.05)
	# Corrupt without a usable backup; dismissing the warning resets it.
	var corrupt_dir := directory.path_join("corrupt")
	DirAccess.make_dir_absolute(corrupt_dir)
	var corrupt_path := corrupt_dir.path_join("world.json")
	var corrupt_bytes := "invalid".to_utf8_buffer()
	var corrupt_backup := "also invalid".to_utf8_buffer()
	_write(corrupt_path, corrupt_bytes)
	_write(corrupt_path + ".bak", corrupt_backup)
	blocked_world = await _blocked_world(tree, corrupt_path)
	check.call(blocked_world._save_blocked and blocked_world.has_method("save_blocked_reason") and blocked_world.save_blocked_reason() == "unreadable", "Corrupt world without backup loads blocked and reports unreadable saving")
	var updater3 = blocked_world._updater
	updater3.native = null
	updater3.platform = "Windows"
	updater3.newest = {"version": "0.3.0", "size": 12345678, "notes": "Novinky.", "windows": artifact}
	var windows3 = updater3._windows
	windows3.cache_directory = corrupt_dir.path_join("updates")
	var launches3: Array = []
	var exits3: Array = []
	var launch3_control := [123]
	windows3.launch = func(executable, arguments): launches3.append([executable, arguments]); return launch3_control[0]
	updater3.close_after_install = func(): exits3.append(true)
	windows3.request = func(_url): return OK
	updater3.state = "available"
	updater3.show_updates()
	_touch_button(tree, updater3.panel._primary)
	_write(windows3._partial, payload)
	windows3._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	_touch_button(tree, updater3.panel._primary)
	check.call(updater3.state == "ready" and launches3.is_empty() and exits3.is_empty() and updater3.panel._message.text == warning, "Corrupt world first Instalovat only warns")
	_touch_button(tree, updater3.panel._close)
	check.call(not updater3.panel.opened and launches3.is_empty(), "Později dismisses the blocked warning without installing")
	updater3.show_updates()
	_touch_button(tree, updater3.panel._primary)
	check.call(updater3.state == "ready" and launches3.is_empty() and exits3.is_empty() and updater3.panel._message.text == warning, "Dismissal resets the blocked confirmation")
	launch3_control[0] = -1
	_touch_button(tree, updater3.panel._primary)
	check.call(updater3.state == "ready" and launches3.size() == 1 and exits3.is_empty() and updater3.panel._message.text == "Instalátor se nepodařilo spustit. Zkuste to znovu.", "Failed installer launch keeps the game open for retry")
	_touch_button(tree, updater3.panel._primary)
	check.call(updater3.state == "ready" and launches3.size() == 1 and exits3.is_empty() and updater3.panel._message.text == warning, "Failed launch clears the blocked confirmation so the next press warns again")
	launch3_control[0] = 123
	_touch_button(tree, updater3.panel._primary)
	check.call(updater3.state == "install" and launches3.size() == 2 and exits3.size() == 1, "Confirmed corrupt world installs after the failed launch retry")
	check.call(FileAccess.get_file_as_bytes(corrupt_path) == corrupt_bytes and FileAccess.get_file_as_bytes(corrupt_path + ".bak") == corrupt_backup, "Blocked corrupt install leaves both files byte-identical")
	windows3._launched = false
	windows3._cleanup()
	updater3._automatic_timer.stop()
	await Support.dispose_world(tree, blocked_world, 0.05)
	# Android through the native mock: one warning, permission round trip,
	# then install without a second warning or a false saved claim.
	var android_dir := directory.path_join("android")
	DirAccess.make_dir_absolute(android_dir)
	var android_path := android_dir.path_join("world.json")
	var android_bytes := "invalid android".to_utf8_buffer()
	var android_backup := "invalid android backup".to_utf8_buffer()
	_write(android_path, android_bytes)
	_write(android_path + ".bak", android_backup)
	blocked_world = await _blocked_world(tree, android_path)
	var updater4 = blocked_world._updater
	var fake := FakeAndroid.new()
	updater4.native = fake
	updater4.platform = "Android"
	updater4.newest = {"version": "0.3.0", "version_code": 3000, "url": "https://github.com/radimdvorak/vlacky-releases/releases/download/v0.3.0/Vlacky-0.3.0.apk", "size": 12345678, "sha256": "a".repeat(64), "notes": "Novinky."}
	updater4.state = "download"
	updater4._native_event("ready", "Aktualizace je připravena k instalaci.")
	check.call(updater4.state == "ready" and updater4.panel._message.text == ready_text, "Blocked Android ready text says the world cannot be saved")
	_touch_button(tree, updater4.panel._primary)
	check.call(updater4.state == "ready" and fake.installs == 0 and fake.permissions == 0 and updater4.panel._message.text == warning, "Blocked Android first Instalovat only warns")
	_touch_button(tree, updater4.panel._primary)
	check.call(updater4.state == "permission" and fake.permissions == 1 and fake.installs == 0 and updater4.panel._message.text == "Povolte instalace pro Vláčky. Po návratu do hry klepněte na Instalovat.", "Confirmed blocked Android asks for install permission once")
	fake.allowed = true
	_touch_button(tree, updater4.panel._primary)
	check.call(updater4.state == "install" and fake.installs == 1 and fake.permissions == 1 and updater4.panel._message.text == "Původní svět zůstává zachovaný. Dokončete instalaci v dialogu Androidu.", "Blocked Android installs after permission without a second warning")
	check.call(FileAccess.get_file_as_bytes(android_path) == android_bytes and FileAccess.get_file_as_bytes(android_path + ".bak") == android_backup, "Blocked Android install leaves both files byte-identical")
	updater4._automatic_timer.stop()
	await Support.dispose_world(tree, blocked_world, 0.05)
	# The world becomes newer during play (written by a newer copy while
	# this one runs); recovering the valid file clears the confirmation.
	var midplay_dir := directory.path_join("midplay")
	DirAccess.make_dir_absolute(midplay_dir)
	var midplay_path := midplay_dir.path_join("world.json")
	blocked_world = await _blocked_world(tree, midplay_path)
	check.call(not blocked_world._save_blocked and blocked_world._save_world() == OK, "Mid-play world starts unblocked and saves")
	blocked_world._pan_world(Vector2(10, 5))
	check.call(blocked_world._save_world() == OK and FileAccess.file_exists(midplay_path + ".bak"), "Mid-play world has a backup before the newer format appears")
	var valid_bytes := FileAccess.get_file_as_bytes(midplay_path)
	var updater5 = blocked_world._updater
	updater5.native = null
	updater5.platform = "Windows"
	updater5.newest = {"version": "0.3.0", "size": 12345678, "notes": "Novinky.", "windows": artifact}
	var windows5 = updater5._windows
	windows5.cache_directory = midplay_dir.path_join("updates")
	var launches5: Array = []
	var exits5: Array = []
	var launch5_control := [123]
	windows5.launch = func(executable, arguments): launches5.append([executable, arguments]); return launch5_control[0]
	updater5.close_after_install = func(): exits5.append(true)
	windows5.request = func(_url): return OK
	updater5.state = "available"
	updater5.show_updates()
	_touch_button(tree, updater5.panel._primary)
	_write(windows5._partial, payload)
	windows5._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	check.call(updater5.state == "ready", "Mid-play update reaches ready before the file changes")
	var future_bytes := ("{\"version\":%d,\"marker\":\"midplay\"}" % (Store.VERSION + 1)).to_utf8_buffer()
	_write(midplay_path, future_bytes)
	check.call(blocked_world.has_method("save_blocked_reason") and blocked_world.save_blocked_reason() == "newer_format", "World turned newer during play reports newer_format")
	_touch_button(tree, updater5.panel._primary)
	check.call(updater5.state == "ready" and launches5.is_empty() and exits5.is_empty() and updater5.panel._message.text == warning, "Mid-play newer format first Instalovat only warns")
	_write(midplay_path, valid_bytes)
	launch5_control[0] = -1
	_touch_button(tree, updater5.panel._primary)
	check.call(updater5.state == "ready" and launches5.size() == 1 and exits5.is_empty(), "Recovered valid world proceeds to install without warning")
	_write(midplay_path, future_bytes)
	var midplay_backup := FileAccess.get_file_as_bytes(midplay_path + ".bak")
	_touch_button(tree, updater5.panel._primary)
	check.call(updater5.state == "ready" and launches5.size() == 1 and exits5.is_empty() and updater5.panel._message.text == warning, "Recovery to unblocked cleared the blocked confirmation")
	launch5_control[0] = 123
	_touch_button(tree, updater5.panel._primary)
	check.call(updater5.state == "install" and launches5.size() == 2 and exits5.size() == 1, "Mid-play newer format installs once after re-confirming")
	check.call(FileAccess.get_file_as_bytes(midplay_path) == future_bytes and FileAccess.get_file_as_bytes(midplay_path + ".bak") == midplay_backup, "Mid-play blocked install leaves newer primary and backup byte-identical")
	windows5._launched = false
	windows5._cleanup()
	updater5._automatic_timer.stop()
	await Support.dispose_world(tree, blocked_world, 0.05)
	# A real write failure (target directory does not exist) keeps the
	# disk-space advice and blocks the installer.
	var writefail_dir := directory.path_join("writefail")
	DirAccess.make_dir_absolute(writefail_dir)
	var writefail_path := writefail_dir.path_join("world.json")
	blocked_world = await _blocked_world(tree, writefail_path)
	var updater6 = blocked_world._updater
	updater6.native = null
	updater6.platform = "Windows"
	updater6.newest = {"version": "0.3.0", "size": 12345678, "notes": "Novinky.", "windows": artifact}
	var launches6: Array = []
	updater6._windows.launch = func(executable, arguments): launches6.append([executable, arguments]); return 123
	updater6.close_after_install = func(): launches6.append("closed")
	blocked_world.save_path = writefail_dir.path_join("missing/world.json")
	updater6.state = "download"
	updater6._native_event("ready", "Aktualizace je připravena. Instalace uloží kolejiště a zavře hru.")
	_touch_button(tree, updater6.panel._primary)
	check.call(updater6.state == "ready" and launches6.is_empty() and updater6.panel._message.text == "Kolejiště se nepodařilo uložit. Před instalací zkuste uvolnit místo a uložení zopakovat.", "Real write failure blocks with the disk-space advice")
	updater6._automatic_timer.stop()
	await Support.dispose_world(tree, blocked_world, 0.05)
	_remove_tree(directory)
