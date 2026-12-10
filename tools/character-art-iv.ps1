[CmdletBinding()]
param(
    # Engine executable; defaults to the console build in GODOT_CONSOLE or `godot` in PATH.
    [string]$Godot = $env:GODOT_CONSOLE,
    # Geometry audit only (headless, no window).
    [switch]$Measure,
    # Render the Main verification board or the current 2D reference portraits.
    [ValidateSet('verify','2d')][string]$Only = 'verify',
    # Output folder; by default each run uses a new %TEMP%\vlacky-character-art-iv-*.
    [string]$Out = ""
)
$ErrorActionPreference = 'Stop'
if (-not $Godot) { $Godot = 'godot' }
if (-not $Out) {
    $Out = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-character-art-iv-' + [guid]::NewGuid().ToString('N'))
}
$Out = (New-Item -ItemType Directory -Force -Path $Out).FullName
$projectRoot = Split-Path -Parent $PSScriptRoot
$script = if ($Measure -or $Only -eq '2d') {
    'res://tools/character_art_iv_capture.gd'
} else {
    'res://tools/character_art_iv_verify.gd'
}
$godotArgs = @('--path', $projectRoot, '--log-file', (Join-Path $Out 'engine.log'), '--script', $script, '--', "--out=$Out")
if ($Measure) {
    $godotArgs = @('--headless') + $godotArgs
    $godotArgs += '--measure'
} elseif ($Only -eq 'verify') {
    $godotArgs += "--repo=$Out"
}
& $Godot @godotArgs
if ($LASTEXITCODE -ne 0) { throw "Godot failed with exit code $LASTEXITCODE" }
Write-Host "Character Art IV output: $Out"
