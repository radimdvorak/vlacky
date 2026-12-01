extends Node
## Copied only into a dedicated debug APK, never the ordinary game's export.
const Main := preload("res://scripts/main.gd")
var world
var message: Label
var confirm: ConfirmationDialog


func _ready() -> void:
	if not OS.has_feature("crash_probe"):
		get_tree().quit(1)
		return
	world = Main.new()
	world.persistence_enabled = false
	world.automatic_updates_enabled = false
	add_child(world)
	# This app has its own package and data; no real railway is loaded or saved.
	var reports = world._crash_reports
	reports.world = world
	reports.consent_path = "user://probe-consent.json"
	var config = JSON.parse_string(FileAccess.get_file_as_string(reports.CONFIG))
	if config is Dictionary: reports.dsn = str(config.get("dsn", ""))
	if Engine.has_singleton("SentrySDK"): reports.sdk = Engine.get_singleton("SentrySDK")
	reports.load_consent()
	reports.start()
	var layer := CanvasLayer.new()
	layer.layer = 25
	add_child(layer)
	var box := VBoxContainer.new()
	box.position = Vector2(24, 100)
	box.add_theme_constant_override("separation", 16)
	layer.add_child(box)
	message = Label.new()
	message.text = "Diagnostické sestavení — oddělené od hry.\nNejprve povolte hlášení chyb."
	box.add_child(message)
	_button(box, "Nastavení hlášení chyb", reports.show_settings)
	_button(box, "Odeslat testovací chybu", func():
		if not reports.active:
			message.text = "Odesílání není zapnuté nebo chybí konfigurace projektu."
			return
		reports.record("probe_message")
		var id: String = reports.sdk.capture_message("Vlacky crash probe: test message", 3)
		message.text = "Testovací událost: " + id + "\nDoručení zkontrolujte v Sentry."
	)
	confirm = ConfirmationDialog.new()
	confirm.title = "Úmyslný test pádu"
	confirm.dialog_text = "Tato diagnostická aplikace se úmyslně ukončí.\nPotom ji znovu otevřete a ověřte report v Sentry."
	confirm.ok_button_text = "Vyvolat pád"
	confirm.cancel_button_text = "Zrušit"
	confirm.confirmed.connect(func():
		reports.record("probe_native_crash")
		reports.sdk.bad_code.crash_with_null_dereference()
	)
	layer.add_child(confirm)
	_button(box, "Vyzkoušet nativní pád…", func():
		if reports.active: confirm.popup_centered()
		else: message.text = "Před testem pádu zapněte hlášení chyb."
	)


func _button(parent: Node, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(400, 60)
	button.pressed.connect(action)
	parent.add_child(button)
