[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT_CONSOLE,
    [ValidateSet('stress', 'regular')]
    [string[]]$Fixture = @('stress', 'regular'),
    [ValidateRange(60, 6000)]
    [int]$Steps = 600,
    # Frame length in 1/60 s units; 2 and 4 exercise the slow-frame road step.
    [ValidateRange(1, 4)]
    [int]$Frame = 1,
    # Directory of an earlier run; its traces are compared position by position.
    [string]$Baseline
)
$ErrorActionPreference = 'Stop'
if (-not $Godot) {
    $Godot = (Get-Command godot, godot4 -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
}
if (-not $Godot) { throw 'Pass -Godot or set GODOT_CONSOLE.' }
$projectRoot = Split-Path -Parent $PSScriptRoot
$outDirectory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-sim-probe-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $outDirectory
$failed = $false
foreach ($name in $Fixture) {
    $report = Join-Path $outDirectory "$name.json"
    # Fixed engine frames make stations, timers and tweens deterministic as well.
    $arguments = @('--headless', '--fixed-fps', '60', '--audio-driver', 'Dummy', '--path', ('"{0}"' -f $projectRoot), '--log-file', ('"{0}"' -f (Join-Path $outDirectory "$name.log")), '--script', 'res://tools/simulation_probe.gd', '--', "--fixture=$name", "--steps=$Steps", "--frame=$Frame", ('"--report={0}"' -f $report))
    if ($Baseline) { $arguments += ('"--baseline={0}"' -f (Join-Path $Baseline "$name.json")) }
    $stdout = Join-Path $outDirectory "$name.out"
    $stderr = Join-Path $outDirectory "$name.err"
    $probe = Start-Process -FilePath $Godot -ArgumentList $arguments -WorkingDirectory $projectRoot -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    $null = $probe.Handle
    if (-not $probe.WaitForExit(300000)) {
        Stop-Process -InputObject $probe -Force
        throw "Simulation probe $name timed out."
    }
    $probe.WaitForExit()
    $text = [IO.File]::ReadAllText($stdout) + "`n" + [IO.File]::ReadAllText($stderr)
    $line = [regex]::Match($text, '(?m)^SIM_PROBE (.+)$')
    if ($probe.ExitCode -ne 0 -or -not $line.Success -or $text -match '(?m)^SCRIPT ERROR:') {
        Write-Output $text
        $failed = $true
        continue
    }
    $summary = $line.Groups[1].Value | ConvertFrom-Json
    Write-Output ('{0}: {1:N2} ms/step (trains {2:N2}, features {3:N2}, traffic {4:N2}), p95 {5:N2}, max {6:N2}' -f $name, $summary.mean_step_ms, $summary.mean_train_ms, $summary.mean_features_ms, $summary.mean_traffic_ms, $summary.p95_step_ms, $summary.max_step_ms)
    Write-Output ('  per step: closest {0:N0}, walks {1:N0}, lookahead {2:N0}, junction scans {3:N0}' -f $summary.closest_offset_per_step, $summary.rail_walks_per_step, $summary.rail_lookahead_per_step, $summary.junction_scans_per_step)
    Write-Output ('  overlaps {0}, stuck {1}, car distance {2:N0}' -f $summary.overlap_steps, $summary.stuck_cars, $summary.car_distance)
    if ($null -ne $summary.max_deviation) { Write-Output ('  max deviation from baseline: {0:N3}' -f $summary.max_deviation) }
}
Write-Output "Reports: $outDirectory"
if ($failed) { exit 1 }
