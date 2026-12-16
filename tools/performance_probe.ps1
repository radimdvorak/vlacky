[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT_CONSOLE,
    [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9._/-]*$')]
    [string]$BaselineRef,
    [switch]$Extended
)
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'tests\godot-import.ps1')
if (-not $Godot) {
    $Godot = (Get-Command godot, godot4 -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
}
if (-not $Godot) { throw 'Pass -Godot or set GODOT_CONSOLE.' }
$projectRoot = Split-Path -Parent $PSScriptRoot
$probeDirectory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-probe-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $probeDirectory
$arguments = @('--path', ('"{0}"' -f $projectRoot), '--audio-driver', 'Dummy', '--log-file', ('"{0}"' -f (Join-Path $probeDirectory 'engine.log')), '--script', 'res://tools/performance_probe.gd')
$probeArguments = @()
if ($BaselineRef) {
    $baselineSource = (& git -C $projectRoot show "${BaselineRef}:scripts/landscape.gd") -join "`n"
    if ($LASTEXITCODE -ne 0) { throw 'Cannot read baseline landscape.' }
    $baselineSource += "`n`nfunc invalidate_clearance() -> void:`n`tqueue_redraw()`n"
    $baselineFile = Join-Path $probeDirectory 'baseline_landscape.gd'
    [IO.File]::WriteAllText($baselineFile, $baselineSource, [Text.UTF8Encoding]::new($false))
    $probeArguments += ('"--landscape-script={0}"' -f $baselineFile)
}
if ($Extended) { $probeArguments += '--extended' }
if ($probeArguments.Count) { $arguments += @('--') + $probeArguments }
$stdout = Join-Path $probeDirectory 'stdout.log'
$stderr = Join-Path $probeDirectory 'stderr.log'
$tracked = Start-TrackedProcess @{ FilePath = $Godot; ArgumentList = $arguments; WorkingDirectory = $projectRoot; WindowStyle = 'Hidden'; RedirectStandardOutput = $stdout; RedirectStandardError = $stderr }
$probe = $tracked.Process
$finalStopped = $false
try {
    $deadline = [DateTime]::UtcNow.AddMinutes(3)
    while (-not $probe.HasExited) {
        Update-TrackedProcess $tracked
        if ($probe.WaitForExit(250)) { break }
        if ([DateTime]::UtcNow -ge $deadline) {
            $finalStopped = $true
            $stopOk = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000
            if (-not $stopOk) { Write-Warning ("Performance probe process tree (PID {0}) could not be confirmed stopped." -f $probe.Id) }
            throw 'Performance probe timed out.'
        }
    }
    $probe.WaitForExit()
    $probeExit = $probe.ExitCode
    $finalStopped = $true
    $stopOk = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000
    if (-not $stopOk) { Write-Warning ("Performance probe process tree (PID {0}) could not be confirmed stopped." -f $probe.Id) }
    Get-Content -Encoding UTF8 $stdout
    $errors = [IO.File]::ReadAllText($stderr)
    if ($probeExit -ne 0 -or $errors -match '(?m)^(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.))') {
        throw $errors
    }
    Write-Output ('Logs: ' + $probeDirectory)
} finally {
    if (-not $finalStopped) { $null = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000 }
    $probe.Dispose()
}
