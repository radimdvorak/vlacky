extends RefCounted
const Reports := preload("res://scripts/diagnostics/crash_reports.gd")


class FakeSDK extends RefCounted:
	var initialized := 0
	var closed := 0
	var active := false
	var options := {"godot_logger": {"limits": {}}}
	var contexts: Dictionary = {}
	func init(configure: Callable) -> void:
		initialized += 1
		configure.call(options)
		active = true
	func is_enabled() -> bool: return active
	func close() -> void:
		closed += 1
		active = false
	func remove_user() -> void: pass
	func set_tag(_name, _value) -> void: pass
	func set_context(key, value) -> void: contexts[key] = value


static func run(tree: SceneTree, world, check: Callable) -> void:
	var reports = world._crash_reports
	var directory := OS.get_temp_dir().path_join("vlacky-crash-check-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(directory)
	reports.consent_path = directory.path_join("consent.json")
	var fake := FakeSDK.new()
	reports.sdk = fake
	reports.dsn = "https://public@o123.ingest.de.sentry.io/42"
	reports.start()
	check.call(not reports.enabled and not reports.active and fake.initialized == 0, "Crash collection never initializes without explicit consent")
	check.call(reports.set_enabled(true) and reports.active and fake.initialized == 1, "Consent is saved before enabling crash collection")
	check.call(not fake.options.attach_log and not fake.options.attach_screenshot and not fake.options.attach_scene_tree and not fake.options.send_default_pii and not fake.options.godot_logger.include_variables, "Reports exclude logs, screenshots, scene trees, PII and local variables")
	check.call(fake.options.traces_sample_rate == 0 and fake.options.godot_logger.log_mask == 0 and fake.options.godot_logger.breadcrumb_mask == 0, "General logging and performance tracing are disabled")
	for i in 40: reports.record("tool", {"id": i})
	check.call(reports.actions.size() == Reports.MAX_ACTIONS and reports.actions[0].details.id == 16, "Recent actions have a fixed memory bound")
	var context: Dictionary = fake.contexts.railway
	check.call(context.has("memory_static_bytes") and context.has("zoom_2d") and not context.has("world") and not context.has("cargo"), "Context contains technical counters, not a saved railway")
	check.call(context.has("shadow_compatibility") and context.shadow_compatibility == false, "Reports identify whether the compatible shadow path is active")
	world.set_shadows_3d(false)
	check.call(not fake.contexts.railway.shadows_3d and reports.actions[-1].action == "shadows_3d", "Reports immediately include the selected shadow setting")
	world.set_shadows_3d(true)
	check.call(reports.set_enabled(false) and fake.closed == 1 and not reports.active and reports.actions.is_empty(), "Revoking consent stops the SDK and clears action context")
	check.call(reports._before_send(fake) == null, "Events are rejected after consent is revoked")
	reports.load_consent()
	check.call(not reports.enabled, "Revoked consent survives restart")
	reports.enabled = true
	reports.dsn = ""
	reports.start()
	check.call(fake.initialized == 1, "Missing destination never starts the SDK even with saved consent")
	reports.consent_path = directory.path_join("missing/consent.json")
	check.call(not reports.set_enabled(true) and not reports.active, "Failed consent write cannot start collection")
	for dsn in ["http://public@host/42", "https://secret:token@host/42", "https://public@host/42?token=secret"]:
		check.call(not Reports.valid_dsn(dsn), "Invalid or credential-bearing DSN is rejected")
	world._toolbar.activate(world.Toolbar.Action.WORLD)
	world._toolbar.activate(world.Toolbar.Action.DIAGNOSTICS)
	check.call(reports.panel.opened and reports.panel._title.text == "Hlášení chyb", "Game menu opens the diagnostics consent panel")
	reports.panel.hide_panel()
	reports.enabled = false
	reports.sdk = null
	var transient := Reports.new()
	transient.world = world
	world.add_child(transient)
	transient.sdk = fake
	transient.dsn = "https://public@o123.ingest.de.sentry.io/42"
	transient.consent_path = directory.path_join("lifecycle-consent.json")
	transient.set_enabled(true)
	transient.queue_free()
	await tree.process_frame
	check.call(not fake.is_enabled() and fake.closed == 2, "Freeing the reporting node shuts down SDK callbacks before the node disappears")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("lifecycle-consent.json")))
	check.call(saved.enabled, "Closing the game preserves the user's reporting consent")
	# Linux clean-environment gate: a direct launch must never initialize.
	var gated := Reports.new()
	gated.world = world
	world.add_child(gated)
	gated.sdk = fake
	gated.dsn = "https://public@o123.ingest.de.sentry.io/42"
	gated.consent_path = directory.path_join("gated-consent.json")
	gated.clean_env_required = true
	gated.env_hook_enabled = true
	gated.env_hook_marker = ""
	gated.env_hook_names = ["HOME", "PATH", "DISPLAY", "GH_TOKEN"]
	check.call(gated.set_enabled(true) and not gated.active and fake.initialized == 2, "Unmarked dirty environment never initializes crash collection on Linux")
	gated.env_hook_marker = "1"
	check.call(not gated._environment_ready(), "Marker alone is not enough when unlisted variables are present")
	gated.env_hook_names = ["HOME", "PATH", "DISPLAY"]
	gated.env_hook_marker = ""
	check.call(not gated._environment_ready(), "Clean names without the launcher marker never initialize on Linux")
	gated.enabled = false
	gated.show_settings()
	check.call("./Vlacky.sh" in gated.panel._message.text and not gated.panel._primary.visible, "Settings explain the ./Vlacky.sh launch and hide enabling from a direct launch")
	gated.enabled = true
	gated.show_settings()
	check.call(gated.panel._primary.visible and gated.panel._primary.text == "Vypnout", "Settings still offer revoking stored consent from a direct launch")
	gated.env_hook_names = ["HOME", "PATH", "DISPLAY", "VLACKY_CLEAN_ENV"]
	gated.env_hook_marker = "1"
	gated.start()
	check.call(gated.active and fake.initialized == 3, "Marked clean environment initializes crash collection on Linux")
	check.call(gated.set_enabled(false) and not gated.active, "Revoking consent stops the gated reporting node")
	gated.queue_free()
	await tree.process_frame
	DirAccess.remove_absolute(directory.path_join("gated-consent.json"))
	DirAccess.remove_absolute(directory.path_join("lifecycle-consent.json"))
	DirAccess.remove_absolute(directory.path_join("consent.json"))
	DirAccess.remove_absolute(directory)
	await tree.process_frame
