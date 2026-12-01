extends SceneTree
## Only invoked with the isolated TestId MSI from test-windows-installer.ps1.
const Installer := preload("res://scripts/updates/windows_installer.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		quit(1)
		return
	var package_path := args[0]
	var directory := args[1]
	var log := args[2]
	var installer := Installer.new()
	root.add_child(installer)
	installer.cache_directory = directory.replace("\\", "/").path_join("update cache žluťoučký")
	installer.request = func(_url): return OK
	var source := FileAccess.open(package_path, FileAccess.READ)
	var size := source.get_length()
	source.close()
	installer.download({"url": "https://invalid.test/fixture.msi", "size": size, "sha256": FileAccess.get_sha256(package_path)}, "0.0.3")
	if DirAccess.copy_absolute(package_path, installer._partial) != OK:
		quit(1)
		return
	installer._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	var processes: Array[int] = []
	installer.launch = func(executable, arguments):
		var options := PackedStringArray(arguments)
		options.append_array(PackedStringArray(["/qn", "/L*v", log]))
		var pid := OS.create_process(executable, options)
		processes.append(pid)
		return pid
	if installer.install() != OK:
		quit(1)
		return
	# Closing the game must keep the verified package alive for the child process.
	var cached_path := installer.file_path
	installer.queue_free()
	await process_frame
	var deadline := Time.get_ticks_msec() + 55000
	while OS.is_process_running(processes[0]) and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	var code := OS.get_process_exit_code(processes[0])
	print("Windows updater child exit: ", code)
	if code == 0 and FileAccess.file_exists(cached_path):
		DirAccess.remove_absolute(cached_path)
		DirAccess.remove_absolute(cached_path.get_base_dir())
		DirAccess.remove_absolute(cached_path.get_base_dir().get_base_dir())
		quit(0)
	else:
		quit(1)
