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
    [string]$OutDir = "",
    [string]$Godot = $env:GODOT_CONSOLE,
    [switch]$SkipCapture,
    [switch]$SkipOld,
    [switch]$SkipVideo,
    [string]$OnlyGroup = ""
)
$ErrorActionPreference = "Stop"
# Every run gets its own timestamped output directory by default, so a
# failed or partial run can never pass yesterday's files off as fresh
# (review P2). An explicit -OutDir is respected as given.
if (-not $PSBoundParameters.ContainsKey('OutDir') -or [string]::IsNullOrWhiteSpace($OutDir)) {
    $OutDir = Join-Path $env:TEMP ("vlacky-asky2-final-" + (Get-Date -Format "yyyyMMdd-HHmmss"))
}
$runStart = Get-Date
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
function Invoke-Godot([string[]]$GodotArgs, [string]$LogPath, [int]$TimeoutSec = 900) {
    Write-Host "godot $($GodotArgs -join ' ')"
    # Every Godot run carries a timeout and is killed when it overruns,
    # so a hung capture fails the set instead of hanging it. A nonzero
    # exit throws: a failed capture must never reach the index (P2).
    $argLine = ($GodotArgs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
    # Diagnostics.Process, not Start-Process: on this PowerShell its
    # ExitCode stays empty after exit, which would mask every failure.
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $Godot
    $psi.Arguments = $argLine
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoNewWindow = $true
    $proc = New-Object Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
    $stderrTask = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
        $proc.Kill()
        $proc.WaitForExit()
        (@($stdoutTask.Result, $stderrTask.Result) | Set-Content $LogPath -Encoding UTF8)
        throw "Godot timed out after ${TimeoutSec}s (log $LogPath): $($GodotArgs -join ' ')"
    }
    $proc.WaitForExit()
    $exit = $proc.ExitCode
    (@($stdoutTask.Result, $stderrTask.Result) | Set-Content $LogPath -Encoding UTF8)
    if ($exit -ne 0) { throw "Godot exit=$exit (see $LogPath): $($GodotArgs -join ' ')" }
}
function Assert-FreshFile([string]$Path) {
    if (-not (Test-Path $Path)) { throw "Missing expected capture file: $Path (in $OutDir)" }
    $written = (Get-Item $Path).LastWriteTime
    if ($written -lt $runStart) { throw "Stale capture file, older than this run's start ($runStart): $Path (written $written)" }
}

# 1) SunMoon probe: phase instants + solstice day lengths (parsed later).
$probeLog = Join-Path $logDir "probe.txt"
Invoke-Godot @("--headless", "--path", $root, "--script", "res://tools/asky2_sunmoon_probe.gd") $probeLog 180

# 2) The dense-village set (G1-G5 plus the g3f fallback twins in one
#    world/camera scheme; the fallback twins shoot in their own fresh
#    standard-first scene inside the same capture run).
if (-not $SkipCapture) {
    $capArgs = @("--path", $root, "--resolution", "1600x900", "--script", "res://tools/asky2_final_capture.gd", "--", "--output=$rawDir")
    if ($OnlyGroup) { $capArgs += "--only=$OnlyGroup" }
    Invoke-Godot $capArgs (Join-Path $logDir "capture-goda.log") 1500
    Invoke-Godot @("--path", $root, "--resolution", "1600x900", "--script", "res://tools/astronomical_sky_capture.gd", "--", "--output=$modesDir", "--only=modes") (Join-Path $logDir "capture-modes-ii.log") 600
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
    Invoke-Godot @("--headless", "--path", $oldWorktree, "--import") (Join-Path $logDir "old038-import.log") 300
    Invoke-Godot @("--path", $oldWorktree, "--resolution", "1600x900", "--script", "res://tools/astronomical_sky_capture.gd", "--", "--output=$oldRawDir") (Join-Path $logDir "old038-capture.log") 900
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
    $ffExit = $LASTEXITCODE
    if ($ffExit -eq 0) {
        & $ffmpeg.Source -y -i $mp4 -vf "scale=800:-1:flags=lanczos,fps=10" $gif 2>&1 | Out-Null
        $ffExit = $LASTEXITCODE
    }
    $ErrorActionPreference = $prevPref
    if ($ffExit -ne 0) { throw "ffmpeg failed exit=$ffExit (see $(Join-Path $logDir 'ffmpeg.log'))" }
    Write-Host "video: $mp4"
} else {
    Write-Warning "video skipped (ffmpeg present: $([bool]$ffmpeg), G5 frames: $(Test-Path $frame0))"
    $mp4 = $null; $gif = $null
}

# 5) Freshness gate (review P2): every expected capture of this run
#    must exist and be newer than the run start, so stale files from an
#    earlier run can never be indexed as this run's renders.
Assert-FreshFile $probeLog
$expectedByGroup = @{
    g1 = @("g1_moon_new.png", "g1_moon_wax_crescent.png", "g1_moon_first_quarter.png", "g1_moon_full.png", "g1_moon_last_quarter.png", "g1_moon_wane_crescent.png", "g1_full_style_a.png", "g1_full_style_b.png", "g1_full_style_c.png", "g1_wax_crescent_style_a.png", "g1_wax_crescent_style_b.png", "g1_wax_crescent_style_c.png")
    g2 = @("g2_phase_morning_3d.png", "g2_phase_day_3d.png", "g2_phase_evening_3d.png", "g2_phase_night_3d.png", "g2_phase_morning_2d.png", "g2_phase_day_2d.png", "g2_phase_evening_2d.png", "g2_phase_night_2d.png")
    g3 = @("g3_night_new_3d.png", "g3_night_full_3d.png", "g3_night_new_2d.png", "g3_night_full_2d.png", "g3_cab_village_full.png", "g3_cab_village_new.png", "g3_lake_glint_full.png", "g3_lake_frozen.png", "g3_winter_night_3d.png", "g3_winter_night_2d.png", "g3_night_fog_3d.png", "g3_night_rain_3d.png", "g3_night_snow_3d.png", "g3_night_fog_2d.png", "g3_night_rain_2d.png", "g3_night_snow_2d.png", "g3_shader_night_3d.png")
    g3f = @("g3_fallback_night_3d.png", "g3_fallback_moon_full.png")
    g4 = @("g4_summer_noon.png", "g4_summer_sunset.png", "g4_winter_noon.png", "g4_winter_sunset.png") + @(4..21 | ForEach-Object { "g4_path_summer_{0:D2}.png" -f $_ }) + @(7..17 | ForEach-Object { "g4_path_winter_{0:D2}.png" -f $_ })
    g5 = @(0..54 | ForEach-Object { "g5_frame_{0:D3}.png" -f $_ })
}
$checkGroups = if ($OnlyGroup) { @($OnlyGroup) } else { @("g1", "g2", "g3", "g3f", "g4", "g5") }
if (-not $SkipCapture) {
    foreach ($group in $checkGroups) {
        foreach ($name in $expectedByGroup[$group]) { Assert-FreshFile (Join-Path $rawDir $name) }
    }
    foreach ($mode in @("mode_day_3d.png", "mode_evening_3d.png", "mode_night_3d.png", "mode_day_2d.png", "mode_evening_2d.png", "mode_night_2d.png")) {
        Assert-FreshFile (Join-Path $modesDir $mode)
    }
}
if (-not $SkipOld) {
    foreach ($mode in @("mode_day_3d.png", "mode_evening_3d.png", "mode_night_3d.png", "mode_day_2d.png", "mode_evening_2d.png", "mode_night_2d.png")) {
        Assert-FreshFile (Join-Path $oldRawDir $mode)
    }
}
Write-Host "freshness OK: all expected captures written after $runStart"

# 6) Composites, contact sheets, index.html. A failed images script
#    (missing or stale inputs) fails the whole run.
$runStartUnix = [DateTimeOffset]$runStart | ForEach-Object { $_.ToUniversalTime().ToUnixTimeSeconds() }
$pyArgs = @(
    (Join-Path $root "tools\asky2_final_images.py"),
    "--raw", $rawDir, "--out", $OutDir,
    "--modes-ii", $modesDir, "--probe-log", $probeLog
)
# The mtime gate applies to captures shot by this run; -SkipCapture
# rebuilds the index from an explicit directory as-is.
if (-not $SkipCapture) { $pyArgs += @("--require-newer-than", "$runStartUnix") }
if (-not $SkipOld) { $pyArgs += @("--old038", $oldRawDir) }
if ($mp4) { $pyArgs += @("--video", $mp4) }
if ($gif -and (Test-Path $gif)) { $pyArgs += @("--gif", $gif) }
python @pyArgs
if ($LASTEXITCODE -ne 0) { throw "images script failed exit=$LASTEXITCODE (missing or stale files listed above)" }

# 7) Clean up the temporary 0.38.0 worktree created by this run.
if ($createdWorktree) {
    git -C $root worktree remove --force $oldWorktree
    git -C $root worktree prune
    Write-Host "removed temp worktree $oldWorktree"
}

# 8) Verification listing: the deliverable must really be on disk.
$files = Get-ChildItem -Recurse -File $OutDir
Write-Host "=== $OutDir : $($files.Count) files, $([math]::Round(($files | Measure-Object Length -Sum).Sum / 1MB, 1)) MB"
$files | Group-Object { $_.Directory.Name } | ForEach-Object { Write-Host "  $($_.Name): $($_.Count)" }
$index = Join-Path $OutDir "index.html"
if (Test-Path $index) { Write-Host "INDEX: $index" } else { throw "index.html missing in $OutDir" }

