[CmdletBinding()]
param(
    [ValidateSet('Smoke', 'Benchmark', 'Capture', 'Play')][string]$Mode = 'Benchmark',
    [ValidateSet('regular', 'stress')][string]$Fixture = 'stress',
    [string]$Godot = $env:GODOT_CONSOLE,
    [string]$Output,
    [switch]$Hybrid,
    [double]$Seconds = 4
)
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'tests\godot-import.ps1')
if ($Hybrid -and $Mode -eq 'Play') { throw '-Hybrid is currently available for Benchmark, Capture and Smoke.' }
if (-not $Godot) { $Godot = (Get-Command godot, godot4 -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
if (-not $Godot) { throw 'Pass -Godot or set GODOT_CONSOLE.' }
if (-not $Output) { $Output = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-lamps-' + [guid]::NewGuid().ToString('N')) }
New-Item -ItemType Directory -Path $Output -Force | Out-Null
$project = Split-Path -Parent $PSScriptRoot
$stdout = Join-Path $Output 'stdout.log'
$stderr = Join-Path $Output 'stderr.log'
$arguments = @('--path', ('"{0}"' -f $project), '--log-file', ('"{0}"' -f (Join-Path $Output 'engine.log')), '--script', 'res://experiments/lamps/pc.gd', '--', "--fixture=$Fixture", "--seconds=$Seconds", ('"--output={0}"' -f $Output))
if ($Hybrid) { $arguments += '--hybrid' }
if ($Mode -eq 'Smoke') { $arguments += @('--smoke', '--seconds=0.25', '--warmup=0.15') }
if ($Mode -eq 'Capture') { $arguments += '--capture' }
if ($Mode -eq 'Play') { $arguments += '--play' }
$style = if ($Mode -eq 'Play') { 'Normal' } else { 'Hidden' }
Write-Output "Lamp experiment: $Output"
if ($Mode -eq 'Play') {
    # The interactive window must outlive this launcher, so it cannot use the launcher-bound job.
    $process = Start-Process -FilePath $Godot -ArgumentList $arguments -WorkingDirectory $project -WindowStyle $style -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    $null = $process.Handle
    return
}
$tracked = Start-TrackedProcess @{ FilePath = $Godot; ArgumentList = $arguments; WorkingDirectory = $project; WindowStyle = $style; RedirectStandardOutput = $stdout; RedirectStandardError = $stderr }
$process = $tracked.Process
$finalStopped = $false
$watch = [Diagnostics.Stopwatch]::StartNew()
$lines = 0
function Read-LampLog([string]$Path) {
    try {
        $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $reader = [IO.StreamReader]::new($stream)
        try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
    } catch [IO.IOException] { return '' }
}
try {
    while (-not $process.HasExited) {
        Start-Sleep -Milliseconds 200
        Update-TrackedProcess $tracked
        $process.Refresh()
        $errors = Read-LampLog $stderr
        if ($errors -match 'SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.)') { throw $errors }
        $content = @((Read-LampLog $stdout) -split "\r?\n" | Where-Object { $_ -ne '' })
        if ($content.Count -gt $lines) { $content | Select-Object -Skip $lines | Write-Output; $lines = $content.Count }
        if ($watch.Elapsed.TotalSeconds -gt 600) { throw 'Lamp experiment timed out.' }
    }
    $process.WaitForExit()
    $lampExit = $process.ExitCode
    $finalStopped = $true
    $stopOk = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000
    if (-not $stopOk) { Write-Warning ("Lamp process tree (PID {0}) could not be confirmed stopped." -f $process.Id) }
    $errors = [IO.File]::ReadAllText($stderr)
    if ($lampExit -ne 0 -or $errors -match 'SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.)') { throw "Lamp experiment failed: $errors" }
    if (-not (Test-Path -LiteralPath (Join-Path $Output 'results.json'))) { throw 'Missing lamp results.' }
    Write-Output "Lamp experiment finished: $(Join-Path $Output 'results.json')"
} finally {
    if (-not $finalStopped) { $null = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000 }
    $process.Dispose()
}
