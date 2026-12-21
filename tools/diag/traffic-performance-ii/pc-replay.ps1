# Traffic performance II, stage 2: deterministic PC replay of the traffic benchmark world.
# Runs traffic_ii_bench.tscn (replay segment) in a checkout and prints one JSON line per run:
# scenario, instr, initial/final state hash, 12 checkpoint hashes and traffic us/frame.
# Hashes must be identical between a base checkout and a candidate checkout; us/frame is the
# traffic-only timer around run_frame (noisy, compare interleaved runs).
param(
	[Parameter(Mandatory)][string]$Root,
	[string[]]$Scenario = @("stress_with_signals", "regular_with_signals"),
	[string]$Instr = "off",
	[int]$Frames = 3000,
	[int]$Every = 250,
	[string]$Tag = "run",
	[string]$Toggle = "",
	[double]$Delta = 0.0,
	[string]$Godot = $env:GODOT_CONSOLE,
	[string]$Out = (Join-Path $env:TEMP "vlacky-traffic-ii-s2")
)
$ErrorActionPreference = "Stop"
if (-not $Godot) { throw "set GODOT_CONSOLE or pass -Godot" }
foreach ($name in ($Scenario -join "," -split ",")) {
	$dir = Join-Path $Out "$Tag-$name-$Instr"
	New-Item -ItemType Directory -Force $dir | Out-Null
	Remove-Item (Join-Path $dir "vlacky-tl-result.json") -ErrorAction SilentlyContinue
	$request = [ordered]@{
		scenario = $name; guard = $false; seed = 4242; freeze = $true; window = @(2000, 1200); side = "pc"; run = $Tag; picture = $false
		segments = @([ordered]@{ kind = "replay"; instr = $Instr; frames = $Frames; every = $Every; seed = 5; view = "overview"; seconds = 1; probes = $false })
	}
	if ($Toggle) { $request.segments[0].toggle = $Toggle }
	if ($Delta -gt 0) { $request.segments[0].deltas = @($Delta) }
	$path = Join-Path $dir "request.json"
	[IO.File]::WriteAllText($path, ($request | ConvertTo-Json -Depth 6 -Compress), (New-Object Text.UTF8Encoding $false))
	Push-Location $Root
	try { & $Godot --path . res://experiments/view3d/traffic_ii_bench.tscn --resolution 2000x1200 -- "--request=$path" *> (Join-Path $dir "log.txt") }
	finally { Pop-Location }
	$resultFile = Join-Path $dir "vlacky-tl-result.json"
	if (-not (Test-Path $resultFile)) { throw "no result for $name ($dir)" }
	$segment = (Get-Content $resultFile -Raw | ConvertFrom-Json).segments[0]
	[ordered]@{
		tag = $Tag; scenario = $name; instr = $Instr; root = (Split-Path $Root -Leaf)
		initial = $segment.initial; hashes = ($segment.hashes -join ","); cars = $segment.cars; edges = $segment.edges; straight_edges = $segment.straight_edges; moving = $segment.cars_moving
		signal_changes = $segment.signal_changes; toggle_on = $segment.toggle_on_us_per_frame; toggle_off = $segment.toggle_off_us_per_frame; distance = $segment.car_distance; us_per_frame = $segment.traffic_us_per_frame
	} | ConvertTo-Json -Compress
}
