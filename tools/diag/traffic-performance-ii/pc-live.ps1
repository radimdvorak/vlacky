# Live PC run (2000x1200) of the stress_with_signals fixture, cab then overview, instrument in count mode
# (per-frame traffic microseconds), once per checkout. Prints one JSON line per segment:
# whole-frame mean/P95 and traffic ms/frame (mean/P95), vehicles moving.
param([Parameter(Mandatory)][string]$Root, [string]$Tag = "live", [int]$Seconds = 30, [string]$Instr = "count",
	[string]$Godot = $env:GODOT_CONSOLE, [string]$Out = (Join-Path $env:TEMP "vlacky-traffic-ii-s2"))
$ErrorActionPreference = "Stop"
$dir = Join-Path $Out "$Tag-live"
New-Item -ItemType Directory -Force $dir | Out-Null
Remove-Item (Join-Path $dir "vlacky-tl-result.json") -ErrorAction SilentlyContinue
$request = [ordered]@{
	scenario = "stress_with_signals"; guard = $false; window = @(2000, 1200); side = "pc"; run = $Tag; picture = $false
	segments = @(
		[ordered]@{ view = "cab"; seconds = $Seconds; probes = $false; series = $true; instr = $Instr },
		[ordered]@{ view = "overview"; seconds = $Seconds; probes = $false; series = $true; instr = $Instr })
}
$path = Join-Path $dir "request.json"
[IO.File]::WriteAllText($path, ($request | ConvertTo-Json -Depth 6 -Compress), (New-Object Text.UTF8Encoding $false))
Push-Location $Root
try { & $Godot --path . res://experiments/view3d/traffic_ii_bench.tscn --resolution 2000x1200 -- "--request=$path" *> (Join-Path $dir "log.txt") }
finally { Pop-Location }
$report = Get-Content (Join-Path $dir "vlacky-tl-result.json") -Raw | ConvertFrom-Json
foreach ($segment in $report.segments) {
	$us = @($segment.instrument.frames.us)
	$sorted = $us | Sort-Object
	$p95 = $sorted[[int][math]::Floor(0.95 * ($sorted.Count - 1))]
	[ordered]@{
		tag = $Tag; view = $segment.view; frames = $segment.frames; mean_ms = [math]::Round($segment.mean_ms, 2); p95_ms = [math]::Round($segment.p95_ms, 2)
		traffic_mean_ms = [math]::Round(($us | Measure-Object -Average).Average / 1000, 3); traffic_p95_ms = [math]::Round($p95 / 1000, 3)
		moving = $segment.vehicles_moving; vehicles = $segment.vehicles
	} | ConvertTo-Json -Compress
}
