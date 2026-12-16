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
    $OutDir = Join-Path $env:TEMP ("vlacky-asky2-final-" + (Get-Date -Format "yyyyMMdd-HHmmss") + "-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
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

# The 0.38.0-vs-II pair (modes capture here + old038 capture below)
# is only needed by a full run or the g3 group. A partial run of any
# other group — and -SkipOld in any run — must neither spend the
# pair captures nor let the images step require pair frames it
# never shot (review fix3 P2). The exact expected-input list built
# from this decision is handed to the generator below.
$needsPair = (-not $SkipOld) -and (-not $OnlyGroup -or $OnlyGroup -eq "g3")
$expectedByGroup = @{
    g1 = @("g1_moon_new.png", "g1_moon_wax_crescent.png", "g1_moon_first_quarter.png", "g1_moon_full.png", "g1_moon_last_quarter.png", "g1_moon_wane_crescent.png", "g1_full_style_a.png", "g1_full_style_b.png", "g1_full_style_c.png", "g1_wax_crescent_style_a.png", "g1_wax_crescent_style_b.png", "g1_wax_crescent_style_c.png")
    g2 = @("g2_phase_morning_3d.png", "g2_phase_day_3d.png", "g2_phase_evening_3d.png", "g2_phase_night_3d.png", "g2_phase_morning_2d.png", "g2_phase_day_2d.png", "g2_phase_evening_2d.png", "g2_phase_night_2d.png")
    g3 = @("g3_night_new_3d.png", "g3_night_full_3d.png", "g3_night_new_2d.png", "g3_night_full_2d.png", "g3_cab_village_full.png", "g3_cab_village_new.png", "g3_lake_glint_full.png", "g3_lake_frozen.png", "g3_winter_night_3d.png", "g3_winter_night_2d.png", "g3_night_fog_3d.png", "g3_night_rain_3d.png", "g3_night_snow_3d.png", "g3_night_fog_2d.png", "g3_night_rain_2d.png", "g3_night_snow_2d.png", "g3_shader_night_3d.png")
    g3f = @("g3_fallback_night_3d.png", "g3_fallback_moon_full.png")
    g4 = @("g4_summer_noon.png", "g4_summer_sunset.png", "g4_winter_noon.png", "g4_winter_sunset.png") + @(4..21 | ForEach-Object { "g4_path_summer_{0:D2}.png" -f $_ }) + @(7..17 | ForEach-Object { "g4_path_winter_{0:D2}.png" -f $_ })
    g5 = @(0..54 | ForEach-Object { "g5_frame_{0:D3}.png" -f $_ })
}
$modeNames = @("mode_day_3d.png", "mode_evening_3d.png", "mode_night_3d.png", "mode_day_2d.png", "mode_evening_2d.png", "mode_night_2d.png")
if ($OnlyGroup -and -not $expectedByGroup.ContainsKey($OnlyGroup)) {
    throw "Unknown -OnlyGroup '$OnlyGroup' (valid: $($expectedByGroup.Keys -join ', '))"
}
$checkGroups = if ($OnlyGroup) { @($OnlyGroup) } else { @("g1", "g2", "g3", "g3f", "g4", "g5") }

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
    if ($needsPair) {
        Invoke-Godot @("--path", $root, "--resolution", "1600x900", "--script", "res://tools/astronomical_sky_capture.gd", "--", "--output=$modesDir", "--only=modes") (Join-Path $logDir "capture-modes-ii.log") 600
    }
}

# 3) Real 0.38.0 state: detached worktree at a514c18, its own unmodified
#    capture, same window/camera code; removed again at the end.
$oldWorktree = Join-Path $env:TEMP ("vlacky-asky2-old038-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
$createdWorktree = $false
if ($needsPair) {
    if (-not (Test-Path (Join-Path $oldWorktree ".git"))) {
        git -C $root worktree add --detach $oldWorktree a514c18
        if ($LASTEXITCODE -ne 0) { throw "git worktree add a514c18 failed" }
        $createdWorktree = $true
    }
    Invoke-Godot @("--headless", "--path", $oldWorktree, "--import") (Join-Path $logDir "old038-import.log") 300
    Invoke-Godot @("--path", $oldWorktree, "--resolution", "1600x900", "--script", "res://tools/astronomical_sky_capture.gd", "--", "--output=$oldRawDir") (Join-Path $logDir "old038-capture.log") 900
}

# 4) Exact expected-input list + freshness gate (review P2/fix3):
#    this run's groups (and the pair, when needed) name every input
#    the generator may require; the list is handed to the generator
#    verbatim so a partial run verifies only what it actually shot.
$expectedInputs = @()
foreach ($group in $checkGroups) {
    foreach ($name in $expectedByGroup[$group]) { $expectedInputs += "raw:$name" }
}
if ($needsPair) {
    foreach ($mode in $modeNames) { $expectedInputs += "modes:$mode" }
    foreach ($mode in $modeNames) { $expectedInputs += "old038:$mode" }
}
$expectedListPath = Join-Path $logDir "expected-inputs.txt"
$expectedInputs | Set-Content $expectedListPath -Encoding UTF8
Assert-FreshFile $probeLog
if (-not $SkipCapture) {
    foreach ($group in $checkGroups) {
        foreach ($name in $expectedByGroup[$group]) { Assert-FreshFile (Join-Path $rawDir $name) }
    }
    if ($needsPair) {
        foreach ($mode in $modeNames) { Assert-FreshFile (Join-Path $modesDir $mode) }
    }
}
if ($needsPair) {
    # The old038 capture above ran in this run even under
    # -SkipCapture, so its frames must be fresh either way; the
    # raw/modes frames of a -SkipCapture rebuild are reused as-is
    # (existence is still verified in step 5).
    foreach ($mode in $modeNames) { Assert-FreshFile (Join-Path $oldRawDir $mode) }
}
Write-Host "freshness OK: all expected captures written after $runStart"

# 5) Generator verification BEFORE any derived output (review fix3
#    P2): the images script checks the exact list against the
#    SOURCE folders (never a previous run's images/ copies, which
#    could mask missing inputs) and exits nonzero on any missing or
#    stale input. Only after it passes do the ffmpeg video (step 6)
#    and the index build (step 7) run.
$runStartUnix = [DateTimeOffset]$runStart | ForEach-Object { $_.ToUniversalTime().ToUnixTimeSeconds() }
$pyBaseArgs = @(
    (Join-Path $root "tools\asky2_final_images.py"),
    "--raw", $rawDir, "--out", $OutDir,
    "--probe-log", $probeLog, "--expected-list", $expectedListPath
)
# The mtime gate applies to captures shot by this run; -SkipCapture
# rebuilds from an explicit directory as-is (still verified above).
if (-not $SkipCapture) { $pyBaseArgs += @("--require-newer-than", "$runStartUnix") }
if ($needsPair) { $pyBaseArgs += @("--modes-ii", $modesDir, "--old038", $oldRawDir) }
python @pyBaseArgs --verify-only
if ($LASTEXITCODE -ne 0) { throw "expected-input verification failed exit=$LASTEXITCODE (missing or stale files listed above); no video or index built" }

# 6) Optional day-cycle video from the G5 sequence (ffmpeg if
#    present) — only for a run whose expected list includes G5, and
#    only now that step 5 verified those frames.
$mp4 = $null; $gif = $null
$ffmpeg = Get-Command ffmpeg -ErrorAction SilentlyContinue
$frame0 = Join-Path $rawDir "g5_frame_000.png"
if (-not $SkipVideo -and ($checkGroups -contains "g5") -and $ffmpeg -and (Test-Path $frame0)) {
    $mp4 = Join-Path $videoDir "denni_cyklus_leto.mp4"
    $gif = Join-Path $videoDir "denni_cyklus_leto.gif"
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
} elseif (-not $SkipVideo -and ($checkGroups -contains "g5")) {
    Write-Warning "video skipped (ffmpeg present: $([bool]$ffmpeg), G5 frames: $(Test-Path $frame0))"
}

# 7) Composites, contact sheets, index.html. The generator verifies
#    the same exact expected list again before writing anything; a
#    failed images script (missing or stale inputs) fails the run.
$pyArgs = $pyBaseArgs
if ($mp4) { $pyArgs += @("--video", $mp4) }
if ($gif -and (Test-Path $gif)) { $pyArgs += @("--gif", $gif) }
python @pyArgs
if ($LASTEXITCODE -ne 0) { throw "images script failed exit=$LASTEXITCODE (missing or stale files listed above)" }

# 8) Clean up the temporary 0.38.0 worktree created by this run.
if ($createdWorktree) {
    git -C $root worktree remove --force $oldWorktree
    git -C $root worktree prune
    Write-Host "removed temp worktree $oldWorktree"
}

# 9) Verification listing: the deliverable must really be on disk.
$files = Get-ChildItem -Recurse -File $OutDir
Write-Host "=== $OutDir : $($files.Count) files, $([math]::Round(($files | Measure-Object Length -Sum).Sum / 1MB, 1)) MB"
$files | Group-Object { $_.Directory.Name } | ForEach-Object { Write-Host "  $($_.Name): $($_.Count)" }
$index = Join-Path $OutDir "index.html"
if (Test-Path $index) { Write-Host "INDEX: $index" } else { throw "index.html missing in $OutDir" }

