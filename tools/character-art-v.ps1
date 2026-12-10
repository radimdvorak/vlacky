[CmdletBinding()]
param(
    # Engine executable; defaults to the console build in GODOT_CONSOLE or `godot` in PATH.
    [string]$Godot = $env:GODOT_CONSOLE,
    # Geometry audit only (headless, no window): triangles, heights, build times.
    [switch]$Measure,
    # Output folder; by default each run uses a new %TEMP%\vlacky-character-art-v-*.
    [string]$Out = ""
)
$ErrorActionPreference = 'Stop'
if (-not $Godot) { $Godot = 'godot' }
if (-not $Out) {
    $Out = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-character-art-v-' + [guid]::NewGuid().ToString('N'))
}
$Out = (New-Item -ItemType Directory -Force -Path $Out).FullName
$projectRoot = Split-Path -Parent $PSScriptRoot
$godotArgs = @('--path', $projectRoot, '--log-file', (Join-Path $Out 'engine.log'), '--script', 'res://tools/character_art_v_capture.gd', '--', "--out=$Out")
if ($Measure) {
    $godotArgs = @('--headless') + $godotArgs
    $godotArgs += '--measure'
}
& $Godot @godotArgs
if ($LASTEXITCODE -ne 0) { throw "Godot failed with exit code $LASTEXITCODE" }
Write-Host "Character Art V output: $Out"
