[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT_CONSOLE,
    [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9._/-]*$')]
    [string]$BaselineRef,
    [switch]$Extended
)
$ErrorActionPreference = 'Stop'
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
$probe = Start-Process -FilePath $Godot -ArgumentList $arguments -WorkingDirectory $projectRoot -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
$null = $probe.Handle
try {
    while (-not $probe.WaitForExit(1000)) {
        if ($probe.StartTime.AddMinutes(3) -lt (Get-Date)) {
            Stop-Process -InputObject $probe -Force
            throw 'Performance probe timed out.'
        }
    }
    $probe.WaitForExit()
    Get-Content -Encoding UTF8 $stdout
    $errors = [IO.File]::ReadAllText($stderr)
    if ($probe.ExitCode -ne 0 -or $errors -match '(?m)^(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.))') {
        throw $errors
    }
    Write-Output ('Logs: ' + $probeDirectory)
} finally {
    if (-not $probe.HasExited) { Stop-Process -InputObject $probe -Force }
    $probe.Dispose()
}
