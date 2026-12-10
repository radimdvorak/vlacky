[CmdletBinding()]
param(
    # Engine executable; defaults to the console build in GODOT_CONSOLE or `godot` in PATH.
    [string]$Godot = $env:GODOT_CONSOLE,
    # Geometry audit only (headless, no window).
    [switch]$Measure,
    # Capture stages: views,lods,group,scenes,2d,boards (empty = all).
    [string]$Only = "",
    # Raw PNG folder; defaults to %TEMP%\vlacky-character-art-iv\raw.
    [string]$Out = "",
    # Prefix for the file names, e.g. before- or after-.
    [string]$Tag = ""
)
# Character Art IV-A pilot: measures the animal geometry or renders the A/B/C contact
# sheets with the real renderer. Raw PNGs stay in %TEMP%; the repository gets JPGs in
# work/character-art-iv. Use `-Measure` without a window, the rest needs a real renderer.
$ErrorActionPreference = 'Stop'
if (-not $Godot) { $Godot = 'godot' }
$root = Join-Path ([IO.Path]::GetTempPath()) 'vlacky-character-art-iv'
if (-not $Out) { $Out = Join-Path $root 'raw' }
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$godotArgs = @('--path', '.', '--script', 'res://tools/character_art_iv_capture.gd', '--')
if ($Measure) {
    $godotArgs = @('--headless') + $godotArgs
    $godotArgs += '--measure'
} else {
    $godotArgs += "--out=$Out"
    if ($Only) { $godotArgs += "--only=$Only" }
    if ($Tag) { $godotArgs += "--tag=$Tag" }
}
& $Godot @godotArgs
if ($LASTEXITCODE -ne 0) { throw "Godot failed with exit code $LASTEXITCODE" }
