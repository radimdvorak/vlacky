[CmdletBinding()]
param(
    [long[]]$Seeds = @(731, 2026, 42),
    [ValidateRange(2, 1000)][int]$Steps = 60,
    [string]$Replay,
    [switch]$Render,
    [switch]$SelfTest,
    [switch]$ProfileRoads,
    [string]$Godot = $env:GODOT_CONSOLE,
    [ValidateRange(1, 600)][int]$TimeoutSeconds = 120
)
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'tests\godot-import.ps1')
$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $Godot) {
    $engineCommand = Get-Command godot, godot4 -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($engineCommand) { $Godot = $engineCommand.Source }
}
if (-not $Godot) { throw 'Set GODOT_CONSOLE or pass -Godot.' }
$Godot = (Get-Command $Godot -CommandType Application -ErrorAction Stop).Source
$directory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-building-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $directory | Out-Null
$entryScript = if ($ProfileRoads) { 'res://tests/simulation/profiled_building.gd' } else { 'res://tests/building_simulation_test.gd' }
$arguments = @('--path', ('"{0}"' -f $projectRoot), '--log-file', ('"{0}"' -f (Join-Path $directory 'engine.log')), '--audio-driver', 'Dummy', '--script', $entryScript)
if (-not $Render) { $arguments = @('--headless') + $arguments }
$arguments += @('--', ('--seeds=' + ($Seeds -join ',')), ('--steps=' + $Steps), ('"--output={0}"' -f $directory))
if ($Replay) {
    $replayPath = (Resolve-Path -LiteralPath $Replay -ErrorAction Stop).Path
    $arguments += ('"--replay={0}"' -f $replayPath)
}
if ($SelfTest) { $arguments += '--self-test' }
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
$runInfo = [ordered]@{ ProcessId = $process.Id; Seeds = $Seeds; Steps = $Steps; Replay = $Replay; Render = [bool]$Render; SelfTest = [bool]$SelfTest; ProfileRoads = [bool]$ProfileRoads }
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
if ($text -match '(?m)^(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.))' -or $text -notmatch 'Building simulation: \d+ checks, \d+ failures') {
    Write-Output "Engine/harness error; logs and pending input are in $directory"
    exit 2
}
Write-Output "Report and replay files: $directory"
exit $exitCode
