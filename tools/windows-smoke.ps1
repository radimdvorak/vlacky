[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Executable,
    [Parameter(Mandatory)][string]$Version
)
. "$PSScriptRoot\android-common.ps1"
$directory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-windows-smoke-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $directory | Out-Null
$executablePath = [IO.Path]::GetFullPath($Executable)
$pack = [IO.Path]::ChangeExtension($executablePath, '.pck')
$packageDirectory = Split-Path -Parent $executablePath
$licenseDirectory = Join-Path $packageDirectory 'licenses'
New-Item -ItemType Directory -Force -Path $licenseDirectory | Out-Null
# Bootstrap pack has its own application identity and disables persistence before
# instantiating the real exported scene. It never starts or loads the user's world.
$project = @'
config_version=5
[application]
config/name="VlackyExportCheck"
run/main_scene="res://smoke.tscn"
[display]
window/size/viewport_width=1280
window/size/viewport_height=720
[rendering]
renderer/rendering_method="gl_compatibility"
'@
Write-Utf8 (Join-Path $directory 'project.godot') $project
$scene = "[gd_scene load_steps=2 format=3]`n[ext_resource type=`"Script`" path=`"res://smoke.gd`" id=`"1`"]`n[node name=`"Smoke`" type=`"Node`"]`nscript = ExtResource(`"1`")`n"
Write-Utf8 (Join-Path $directory 'smoke.tscn') $scene
$script = @'
extends Node

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	if not ProjectSettings.load_resource_pack(__PACK__):
		push_error("Cannot load exported game pack")
		get_tree().quit(1)
		return
	var version = JSON.parse_string(FileAccess.get_file_as_string("res://updates/release.json"))
	if version.version != __VERSION__:
		push_error("Wrong exported version")
		get_tree().quit(1)
		return
	var world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	get_tree().root.add_child(world)
	for i in 4: await get_tree().process_frame
	world._select_tool(world.Toolbar.Action.TRACK)
	for step in [[true, Vector2(200, 400)], [false, Vector2(1050, 400)]]:
		if not step[0]:
			var motion := InputEventMouseMotion.new()
			motion.position = step[1]
			get_tree().root.push_input(motion, true)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = step[0]
		click.position = step[1]
		get_tree().root.push_input(click, true)
	world._place_train(Vector2(650, 400))
	if world._tracks.size() != 1 or world._trains.size() != 1 or world._tool != world.Toolbar.Action.HAND:
		push_error("Exported game input or train placement failed")
		get_tree().quit(1)
		return
	for tween in get_tree().get_processed_tweens(): tween.custom_step(1.0)
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(__SCREENSHOT__)
	var license_file := FileAccess.open(__LICENSE__, FileAccess.WRITE)
	license_file.store_string(Engine.get_license_text())
	license_file.close()
	license_file = FileAccess.open(__THIRDPARTY__, FileAccess.WRITE)
	for name in Engine.get_license_info():
		license_file.store_string(name + "\n" + Engine.get_license_info()[name] + "\n\n")
	license_file.close()
	print("WINDOWS_SMOKE_OK ", version.version)
	if world._soundscape != null: world._soundscape.set_process(false)
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	world.queue_free()
	for i in 2: await get_tree().process_frame
	await get_tree().create_timer(0.15).timeout
	get_tree().quit.call_deferred()
'@
$replacements = @{
    '__PACK__' = $pack; '__VERSION__' = $Version
    '__SCREENSHOT__' = (Join-Path $directory 'screenshot.png')
    '__LICENSE__' = (Join-Path $licenseDirectory 'Godot.txt')
    '__THIRDPARTY__' = (Join-Path $licenseDirectory 'Godot-third-party.txt')
}
foreach ($key in $replacements.Keys) { $script = $script.Replace($key, ($replacements[$key] | ConvertTo-Json -Compress)) }
Write-Utf8 (Join-Path $directory 'smoke.gd') ($script.Replace('\t', "`t"))
Copy-Item -LiteralPath (Join-Path (Split-Path -Parent $PSScriptRoot) 'export_presets.cfg') -Destination (Join-Path $directory 'export_presets.cfg')
$bootstrap = Join-Path $directory 'Smoke.pck'
Invoke-Checked $Godot @('--headless', '--path', $directory, '--editor', '--import', '--log-file', (Join-Path $directory 'import.log')) -Step 'Windows smoke import'
Invoke-Checked $Godot @('--headless', '--path', $directory, '--export-pack', 'Windows', $bootstrap, '--log-file', (Join-Path $directory 'pack.log')) -Step 'Windows smoke pack'
$log = Join-Path $directory 'game.log'
# Official release templates disable command-line path overrides. Run an exact
# copy of the EXE beside the bootstrap pack instead of using --main-pack.
$smokeExecutable = Join-Path $directory 'Smoke.exe'
Copy-Item -LiteralPath $executablePath -Destination $smokeExecutable
$tracked = Start-TrackedProcess @{ FilePath = $smokeExecutable; ArgumentList = @('--audio-driver', 'Dummy', '--log-file', ('"{0}"' -f $log)); WorkingDirectory = $directory; WindowStyle = 'Hidden'; RedirectStandardOutput = (Join-Path $directory 'stdout.log'); RedirectStandardError = (Join-Path $directory 'stderr.log') }
$process = $tracked.Process
$finalStopped = $false
try {
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    $exited = $false
    while ($true) {
        if ($process.HasExited) { $exited = $true; break }
        if ([DateTime]::UtcNow -ge $deadline) { break }
        Update-TrackedProcess $tracked
        if ($process.WaitForExit(250)) { $exited = $true; break }
    }
    if (-not $exited) {
        $finalStopped = $true
        $stopOk = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000
        if (-not $stopOk) { Write-Warning ("Windows smoke process tree (PID {0}) could not be confirmed stopped." -f $process.Id) }
        throw "Windows smoke překročil limit: $directory"
    }
    $process.WaitForExit()
    $smokeExit = $process.ExitCode
    $finalStopped = $true
    $stopOk = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000
    if (-not $stopOk) { Write-Warning ("Windows smoke process tree (PID {0}) could not be confirmed stopped." -f $process.Id) }
    $text = [IO.File]::ReadAllText((Join-Path $directory 'stdout.log')) + [IO.File]::ReadAllText((Join-Path $directory 'stderr.log'))
    if (Test-Path -LiteralPath $log) { $text += [IO.File]::ReadAllText($log) }
    if ($smokeExit -ne 0 -or $text -notmatch 'WINDOWS_SMOKE_OK' -or $text -match '(?m)^(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.))') {
        throw "Windows smoke selhal (kód $smokeExit): $directory`n$text"
    }
    Write-Output "Windows smoke prošel (render, vstup, vlak, verze $Version): $directory"
} finally {
    if (-not $finalStopped) { $null = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000 }
    $process.Dispose()
}
