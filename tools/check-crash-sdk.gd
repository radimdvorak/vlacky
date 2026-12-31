extends SceneTree
## Real SDK API check without initializing its transport or touching user data.
const Support := preload("res://tests/test_support.gd")
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Engine.has_singleton("SentrySDK"):
		print("CRASH_SDK_CHECK: SDK missing; run tools/sentry-sdk.ps1 -Destination . (Linux: bash tools/sentry-sdk.sh .) then import the project.")
		quit(1)
		return
	var world = await Support.fresh_world(self, null)
	var reports = world._crash_reports
	reports.sdk = Engine.get_singleton("SentrySDK")
	reports.dsn = "https://public@127.0.0.1:9/42"
	var options = ClassDB.instantiate("SentryOptions")
	if ProjectSettings.get_setting("sentry/options/attach_log", true): _failures += 1
	reports._configure(options)
	if options.dsn != reports.dsn or options.attach_log or options.send_default_pii: _failures += 1
	if options.godot_logger.include_variables or options.godot_logger.event_mask != 13: _failures += 1
	if reports.sdk.is_enabled(): _failures += 1
	world.queue_free()
	await process_frame
	print("CRASH_SDK_CHECK: ", _failures, " failures (native API loaded; transport not initialized)")
	quit(1 if _failures else 0)
