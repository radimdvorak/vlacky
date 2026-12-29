[CmdletBinding()]
param(
    [long[]]$Seeds = @(101, 2026, 731),
    [ValidateRange(2, 500)][int]$Steps = 30,
    # Town: rail, lake and people. RoadsStress: a road-only network with sharp merges, a hairpin and dense traffic.
    # Village: construction aids, a stream with footbridges, a station and a bus, changed while it lives.
    # Presets: the three finished worlds (village, town, waterside), every seed through all three kinds.
    [ValidateSet('Town', 'RoadsStress', 'Generated', 'Village', 'Presets')][string]$Profile = 'Town',
    # Presets only: pure watch of game-time seconds with no player actions (0 = the usual operations).
    [ValidateRange(0, 3600)][int]$WatchSeconds = 0,
    # Presets only: which finished worlds each seed goes through (default: all three).
    [string[]]$PresetKinds = @(),
    [string]$Replay,
    [switch]$SelfTest,
    [string]$Godot = $env:GODOT_CONSOLE,
    [ValidateRange(1, 1800)][int]$TimeoutSeconds = 180
)
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'tests\godot-import.ps1')
$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $Godot) {
    # A user variable set after this shell (or Relay) started is not inherited yet.
    $Godot = [Environment]::GetEnvironmentVariable('GODOT_CONSOLE', 'User')
}
if (-not $Godot) {
    $engineCommand = Get-Command godot, godot4 -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($engineCommand) { $Godot = $engineCommand.Source }
}
if (-not $Godot) { throw 'Set GODOT_CONSOLE or pass -Godot.' }
$Godot = (Get-Command $Godot -CommandType Application -ErrorAction Stop).Source
$directory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-play-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $directory | Out-Null
$arguments = @('--headless', '--path', ('"{0}"' -f $projectRoot), '--log-file', ('"{0}"' -f (Join-Path $directory 'engine.log')), '--audio-driver', 'Dummy', '--script', 'res://tests/play_simulation_test.gd')
$profileValue = switch ($Profile) { 'RoadsStress' { 'roads_stress' } 'Generated' { 'generated' } 'Village' { 'village' } 'Presets' { 'presets' } default { 'town' } }
if ($Replay) {
    $replayPath = (Resolve-Path -LiteralPath $Replay -ErrorAction Stop).Path
    # A replay names its own profile, so it plays back without -Profile; an explicit -Profile must match it.
    if (-not $PSBoundParameters.ContainsKey('Profile')) {
        $recorded = (Get-Content -LiteralPath $replayPath -Raw | ConvertFrom-Json).profile
        if ($recorded) { $profileValue = [string]$recorded }
    }
}
$arguments += @('--', ('--seeds=' + ($Seeds -join ',')), ('--steps=' + $Steps), ('--profile=' + $profileValue), ('"--output={0}"' -f $directory))
if ($Replay) {
    $arguments += ('"--replay={0}"' -f $replayPath)
}
if ($SelfTest) { $arguments += '--self-test' }
if ($WatchSeconds -gt 0) { $arguments += ('--watch-seconds=' + $WatchSeconds) }
if ($PresetKinds.Count -gt 0) { $arguments += ('--preset-kinds=' + ($PresetKinds -join ',')) }
if (Get-Command git -ErrorAction SilentlyContinue) {
    $revision = (& git -C $projectRoot rev-parse HEAD).Trim()
    $arguments += ('--revision=' + $revision)
    if (& git -C $projectRoot status --porcelain) { $arguments += '--dirty' }
}
$stdout = Join-Path $directory 'stdout.log'
$stderr = Join-Path $directory 'stderr.log'
Write-Output "Simulation output: $directory"
$tracked = Start-TrackedProcess @{ FilePath = $Godot; ArgumentList = $arguments; WorkingDirectory = $projectRoot; WindowStyle = 'Hidden'; RedirectStandardOutput = $stdout; RedirectStandardError = $stderr }
$process = $tracked.Process
$runInfo = [ordered]@{ ProcessId = $process.Id; Profile = $profileValue; Seeds = $Seeds; Steps = $Steps; WatchSeconds = $WatchSeconds; Replay = $Replay; SelfTest = [bool]$SelfTest }
[IO.File]::WriteAllText((Join-Path $directory 'run.json'), ($runInfo | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
$watch = [Diagnostics.Stopwatch]::StartNew()
$timedOut = $false
$simulationStopAttempted = $false
function Stop-Simulation {
    if ($script:simulationStopAttempted) { return }
    $script:simulationStopAttempted = $true
    $stopOk = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000
    if (-not $stopOk) { Write-Warning ("Simulation process tree (PID {0}) could not be confirmed stopped." -f $process.Id) }
}
try {
    while (-not $process.WaitForExit(200)) {
        Update-TrackedProcess $tracked
        $errors = Get-Content -LiteralPath $stderr -Raw -ErrorAction SilentlyContinue
        if ($errors -match '(?m)^(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.))') {
            Stop-Simulation
            break
        }
        if ($watch.Elapsed.TotalSeconds -gt $TimeoutSeconds) {
            $timedOut = $true
            Stop-Simulation
            break
        }
    }
    $process.WaitForExit()
    $exitCode = $process.ExitCode
} finally {
    Stop-Simulation
    $process.Dispose()
}
if ($timedOut) {
    Write-Output "Timed out. The last seed progress trace records the pending operation: $directory"
    exit 2
}
$text = [IO.File]::ReadAllText($stdout) + "`n" + [IO.File]::ReadAllText($stderr)
Write-Output $text
if ($text -match '(?m)^(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.))' -or $text -notmatch 'Play simulation: \d+ checks, \d+ failures') {
    Write-Output "Engine/harness error; logs and pending input are in $directory"
    exit 2
}
Write-Output "Report and replay files: $directory"
exit $exitCode
