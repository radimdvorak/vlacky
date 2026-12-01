extends Node
## Separate probe app: seals one tiny test world and sends it the way the game does,
## then shows and logs the result. It never touches the real game's data.
const WorldUploader := preload("res://scripts/world_uploader.gd")
var _label := Label.new()


func _ready() -> void:
	_label.add_theme_font_size_override("font_size", 28)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size = get_viewport().get_visible_rect().size
	add_child(_label)
	var uploader := WorldUploader.new()
	uploader.use_environment = false
	add_child(uploader)
	uploader.device_id = "00000000000000fe"  # fixed hex id: probe worlds land in their own folder
	var enabled := uploader.set_enabled(true)
	var queued := uploader.submit({"tracks": [{"note": "testovací svět z telefonu", "platform": OS.get_name(), "model": OS.get_model_name()}]}, "probe")
	_label.text = "Zkouška posílání: připraveno=%s zapnuto=%s ve frontě=%s" % [uploader.available(), enabled, queued]
	print("UPLOAD_PROBE start available=%s enabled=%s queued=%s" % [uploader.available(), enabled, queued])
	for i in 600:
		await get_tree().create_timer(0.1).timeout
		if uploader._thread == null or not uploader._thread.is_alive(): break
	uploader.wait_idle()
	var ok := uploader.queued_count() == 0 and uploader.last_error.is_empty()
	var text := "Zkouška posílání: %s (fronta %d, chyba '%s')" % ["ÚSPĚCH" if ok else "SELHALO", uploader.queued_count(), uploader.last_error]
	_label.text = text
	print("UPLOAD_PROBE result ok=%s left=%d error=%s" % [ok, uploader.queued_count(), uploader.last_error])
