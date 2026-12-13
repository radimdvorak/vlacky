<#
.SYNOPSIS
  Builds the whole Astronomical Sky II final visual set into one folder:
  SunMoon probe, the dense-village capture (tools/asky2_final_capture.gd),
  the legacy 0.38.0-vs-II pair (this branch --only=modes vs the unmodified
  capture at a514c18 in a temporary worktree), the optional day-cycle
  video (ffmpeg), Sun-path composites, contact sheets and index.html
  (tools/asky2_final_images.py). Nothing is written into the repository
  except Godot import metadata (.uid) from the capture runs.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\asky2_final_set.ps1
  powershell -ExecutionPolicy Bypass -File tools\asky2_final_set.ps1 -OutDir C:\Users\drad\AppData\Local\Temp\vlacky-asky2-final -SkipOld
#>
[CmdletBinding()]
param(
    [string]$OutDir = (Join-Path $env:TEMP "vlacky-asky2-final"),
    [string]$Godot = $env:GODOT_CONSOLE,
    [switch]$SkipCapture,
    [switch]$SkipOld,
    [switch]$SkipVideo,
    [string]$OnlyGroup = ""
)
$ErrorActionPreference = "Stop"
if (-not $Godot) { $Godot = "godot" }
$root = (git rev-parse --show-toplevel).Trim()
$rawDir = Join-Path $OutDir "raw"
$modesDir = Join-Path $OutDir "raw-modes-ii"
$oldRawDir = Join-Path $OutDir "raw-old038"
$logDir = Join-Path $OutDir "logy"
$videoDir = Join-Path $OutDir "video"
foreach ($d in @($rawDir, $modesDir, $oldRawDir, $logDir, $videoDir)) {
    New-Item -ItemType Directory -Force -Path $d | Out-Null
}
function Invoke-Godot([string[]]$GodotArgs, [string]$LogPath) {
    Write-Host "godot $($GodotArgs -join ' ')"
    # Godot writes its banner to stderr; under Stop that becomes a
    # terminating NativeCommandError, so native calls run under Continue.
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $Godot @GodotArgs 2>&1 | Tee-Object -FilePath $LogPath
    $exit = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    if ($exit -ne 0) { Write-Warning "Godot exit=$exit (see $LogPath)" }
}

# 1) SunMoon probe: phase instants + solstice day lengths (parsed later).
$probeLog = Join-Path $logDir "probe.txt"
Invoke-Godot @("--headless", "--path", $root, "--script", "res://tools/asky2_sunmoon_probe.gd") $probeLog

# 2) The dense-village set (G1-G5 in one world/camera scheme).
if (-not $SkipCapture) {
    $capArgs = @("--path", $root, "--resolution", "1600x900", "--script", "res://tools/asky2_final_capture.gd", "--", "--output=$rawDir")
    if ($OnlyGroup) { $capArgs += "--only=$OnlyGroup" }
    Invoke-Godot $capArgs (Join-Path $logDir "capture-goda.log")
    Invoke-Godot @("--path", $root, "--resolution", "1600x900", "--script", "res://tools/astronomical_sky_capture.gd", "--", "--output=$modesDir", "--only=modes") (Join-Path $logDir "capture-modes-ii.log")
}

# 3) Real 0.38.0 state: detached worktree at a514c18, its own unmodified
#    capture, same window/camera code; removed again at the end.
$oldWorktree = Join-Path $env:TEMP "vlacky-asky2-old038"
$createdWorktree = $false
if (-not $SkipOld) {
    if (-not (Test-Path (Join-Path $oldWorktree ".git"))) {
        git -C $root worktree add --detach $oldWorktree a514c18
        if ($LASTEXITCODE -ne 0) { throw "git worktree add a514c18 failed" }
        $createdWorktree = $true
    }
    Invoke-Godot @("--headless", "--path", $oldWorktree, "--import") (Join-Path $logDir "old038-import.log")
    Invoke-Godot @("--path", $oldWorktree, "--resolution", "1600x900", "--script", "res://tools/astronomical_sky_capture.gd", "--", "--output=$oldRawDir") (Join-Path $logDir "old038-capture.log")
}

# 4) Optional day-cycle video from the G5 sequence (ffmpeg if present).
$mp4 = Join-Path $videoDir "denni_cyklus_leto.mp4"
$gif = Join-Path $videoDir "denni_cyklus_leto.gif"
$ffmpeg = Get-Command ffmpeg -ErrorAction SilentlyContinue
$frame0 = Join-Path $rawDir "g5_frame_000.png"
if (-not $SkipVideo -and $ffmpeg -and (Test-Path $frame0)) {
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $ffmpeg.Source -y -framerate 10 -i (Join-Path $rawDir "g5_frame_%03d.png") -c:v libx264 -pix_fmt yuv420p -movflags +faststart $mp4 2>&1 | Tee-Object -FilePath (Join-Path $logDir "ffmpeg.log") | Out-Null
    & $ffmpeg.Source -y -i $mp4 -vf "scale=800:-1:flags=lanczos,fps=10" $gif 2>&1 | Out-Null
    $ErrorActionPreference = $prevPref
    Write-Host "video: $mp4"
} else {
    Write-Warning "video skipped (ffmpeg present: $([bool]$ffmpeg), G5 frames: $(Test-Path $frame0))"
    $mp4 = $null; $gif = $null
}

# 5) Composites, contact sheets, index.html.
$pyArgs = @(
    (Join-Path $root "tools\asky2_final_images.py"),
    "--raw", $rawDir, "--out", $OutDir,
    "--modes-ii", $modesDir, "--probe-log", $probeLog
)
if (-not $SkipOld) { $pyArgs += @("--old038", $oldRawDir) }
if ($mp4) { $pyArgs += @("--video", $mp4) }
if ($gif -and (Test-Path $gif)) { $pyArgs += @("--gif", $gif) }
python @pyArgs
if ($LASTEXITCODE -ne 0) { Write-Warning "images script exit=$LASTEXITCODE (missing files listed above)" }

# 6) Clean up the temporary 0.38.0 worktree created by this run.
if ($createdWorktree) {
    git -C $root worktree remove --force $oldWorktree
    git -C $root worktree prune
    Write-Host "removed temp worktree $oldWorktree"
}

# 7) Verification listing: the deliverable must really be on disk.
$files = Get-ChildItem -Recurse -File $OutDir
Write-Host "=== $OutDir : $($files.Count) files, $([math]::Round(($files | Measure-Object Length -Sum).Sum / 1MB, 1)) MB"
$files | Group-Object { $_.Directory.Name } | ForEach-Object { Write-Host "  $($_.Name): $($_.Count)" }
$index = Join-Path $OutDir "index.html"
if (Test-Path $index) { Write-Host "INDEX: $index" } else { throw "index.html missing in $OutDir" }

