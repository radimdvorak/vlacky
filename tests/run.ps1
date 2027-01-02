[CmdletBinding()]
param(
    [ValidateSet('Quick', 'Full', 'Navigation', 'Railway', 'Cargo', 'Saving', 'UI', 'Play', 'Astronomy', 'Performance', 'Simulation', 'Story')]
    [string]$Profile = 'Quick',
    [ValidateSet('world_input', 'building', 'loading', 'station_placement', 'track_connections', 'erasing', 'zoom', 'continuous_erasing', 'world_store', 'advanced_play', 'play_world', 'play_roads', 'play_free_drive', 'play_traffic', 'building_simulation', 'story_simulation', 'view_core', 'view_ui', 'astronomy', 'view_models', 'view_cache', 'perf_timing')]
    [string[]]$Suite,
    [string]$Godot = $env:GODOT_CONSOLE,
    [ValidateRange(1, 4)]
    [int]$Jobs = 3,
    # 0 = per-suite default from $suiteTimeouts; a positive value overrides all suites.
    [ValidateRange(0, 600)]
    [int]$TimeoutSeconds = 0,
    [switch]$List
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\godot-import.ps1"
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'tools\provenance-common.ps1')
$profiles = [ordered]@{
    # LPT (Longest Processing Time first): sady jsou v profilech sestupné podle naměřených
    # časů na tomto PC (Jobs 1 pro nové sady, průměr z Full@3/@4/UI@3 pro ostatní; fáze 3,
    # revize c752acfb a baseline 53a7f57d, měřeno 2026-12-15). Pořadí je statická údržbová
    # hodnota – po větší změně sad nebo časů je přeměř tools/measure-test-profiles.ps1.
    # Quick zůstává v původním pořadí, protože advanced_play v něm běží jako krátký smoke
    # a jeho profilová délka se samostatně neměřila. Play family = play_traffic, play_roads,
    # play_free_drive, advanced_play, play_world.
    Quick = @('world_store', 'advanced_play', 'continuous_erasing', 'building', 'world_input')
    Full = @('play_traffic', 'play_roads', 'play_free_drive', 'play_world', 'view_models', 'building', 'world_store', 'advanced_play', 'world_input', 'view_core', 'astronomy', 'view_ui', 'view_cache', 'zoom', 'erasing', 'track_connections', 'continuous_erasing', 'loading', 'station_placement')
    Navigation = @('world_input', 'zoom')
    Railway = @('erasing', 'track_connections', 'continuous_erasing')
    Cargo = @('loading', 'station_placement')
    Saving = @('world_store')
    UI = @('view_models', 'building', 'world_input', 'view_core', 'astronomy', 'view_ui', 'view_cache')
    Play = @('play_traffic', 'play_roads', 'play_free_drive', 'play_world', 'advanced_play')
    Astronomy = @('astronomy')
    # Hardware/build-dependent performance timing checks stay outside Full, UI and Astronomy.
    Performance = @('perf_timing')
    # Exploratory runs may reveal new findings; they are intentionally separate from Full.
    Simulation = @('building_simulation')
    Story = @('story_simulation')
}
# Default limits about three times the measured duration (one worker, warm cache), so
# parallel load does not cause false timeouts. Update them when a suite grows a lot.
# New/updated limits measured on the slow reference PC (debug engine, 2026-12-15):
# new suites Jobs 1: view_core 54.7 s, view_ui 41.3 s, astronomy 49.3 s, view_models 94.5 s,
# view_cache 26.9 s, perf_timing 19.8 s; baseline 53a7f57d Full/Play/UI: play_world 102-105 s,
# world_store 69-71 s, world_input 59-64 s (over the old 90/60/60 limits already before splitting).
$defaultTimeout = 30
$suiteTimeouts = @{
    play_traffic = 600        # measured 311.8 s alone on the slow PC (2026-12-22, jams4)
    play_roads = 600          # 300 -> 600: split from Free Drive in test/play-roads-time
    play_free_drive = 600     # split from play_roads (Free Drive scenarios)
    advanced_play = 150       # measured ~67 s in Full/Play @3-4; ~106 s alone with the railway signal checks (73 checks, long simulated waits)
    play_world = 450          # 300 -> 450: 205-262 s with the finished worlds
    'advanced_play:smoke' = 30
    world_store = 210         # 60 -> 210: baseline 69-71 s already over 60 s; ~3x measured
    view_core = 180           # Jobs 1 54.7 s -> ~3x (164 s)
    view_ui = 150             # Jobs 1 41.3 s -> ~3x (124 s)
    astronomy = 150           # Jobs 1 49.3 s -> ~3x (148 s)
    view_models = 300         # Jobs 1 94.5 s -> ~3x (284 s); character_lod_checks alone ~77 s
    view_cache = 90           # Jobs 1 26.9 s -> ~3x (81 s)
    perf_timing = 60          # Jobs 1 19.8 s -> ~3x in the Performance profile
    building = 150            # measured 81-84 s earlier, 98-101 s alone on 2026-12-29 (main and branch alike)
    world_input = 180         # 60 -> 180: baseline 59-64 s (over 60 s at @4); ~3x measured
    building_simulation = 180
    story_simulation = 180
}
function Get-SuiteTimeout([string]$name, [bool]$smoke) {
    if ($TimeoutSeconds -gt 0) { return $TimeoutSeconds }
    $key = if ($smoke) { "${name}:smoke" } else { $name }
    if ($suiteTimeouts.ContainsKey($key)) { return $suiteTimeouts[$key] }
    return $defaultTimeout
}
# Windows PowerShell 5.1 reads a BOM-less .ps1 with Czech text as ANSI, so tools/*.ps1 keep their
# UTF-8 BOM on purpose. Only Godot text sources (.gd, .md, .json) are required to be BOM-free.
function Write-FailureSummary([string]$name, [string]$text) {
    # Every captured error line (up to 40 unique), with its "at:" location when Godot prints one.
    # Deduplicated by the error line together with its location, so one message from two places stays twice.
    $lines = (Remove-AnsiCodes $text) -split "`r?`n"
    $shown = [Collections.Generic.List[string]]::new()
    $seen = @{}
    for ($i = 0; $i -lt $lines.Count -and $seen.Count -lt 40; $i++) {
        $line = $lines[$i]
        if ($line -notmatch '^[ \t]*(SCRIPT ERROR:|ERROR:)' -and $line -notmatch '\bFAIL\b') { continue }
        if ($line -match 'Failed to read the root certificate store\.') { continue }
        $location = ''
        if ($i + 1 -lt $lines.Count -and $lines[$i + 1] -match '^\s+at:') { $location = $lines[$i + 1].TrimEnd() }
        $key = $line.TrimEnd() + "`n" + $location
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        $shown.Add($line.TrimEnd())
        if ($location -ne '') { $shown.Add($location) }
    }
    Write-Output ('--- {0}: error lines ({1} unique, at most 40 shown) ---' -f $name, $seen.Count)
    if ($shown.Count -eq 0) { Write-Output '  (no ERROR or FAIL lines captured; see the log tail below)' }
    $shown | ForEach-Object { Write-Output ('  ' + $_) }
    Write-Output ('--- {0}: last 25 lines ---' -f $name)
    $lines | Select-Object -Last 25 | ForEach-Object { Write-Output ('  ' + $_) }
}
if ($List) {
    foreach ($entry in $profiles.GetEnumerator()) {
        Write-Output ('{0}: {1}{2}' -f $entry.Key, ($entry.Value -join ', '), $(if ($entry.Key -eq 'Quick') { ' (advanced_play: smoke)' } else { '' }))
    }
    return
}
if (-not $Godot) {
    # A user variable set after this shell (or Relay) started is not inherited yet.
    $Godot = [Environment]::GetEnvironmentVariable('GODOT_CONSOLE', 'User')
}
if (-not $Godot) {
    $engineCommand = Get-Command godot, godot4 -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($engineCommand) { $Godot = $engineCommand.Source }
}
if (-not $Godot) {
    throw ("Godot console not found. Set it permanently once:`n" +
        "  [Environment]::SetEnvironmentVariable('GODOT_CONSOLE', 'C:\path\Godot_console.exe', 'User')`n" +
        'or pass -Godot with the console executable path.')
}
$Godot = (Get-Command $Godot -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$projectRoot = Split-Path -Parent $PSScriptRoot
$provenanceStart = Get-SourceProvenance -ProjectRoot $projectRoot
$userWorldPath = Get-ProjectUserWorldPath -ProjectRoot $projectRoot
$userWorldStart = if ($userWorldPath) { Get-UserWorldState -Path $userWorldPath } else { $null }
$devUserWorldPath = Get-ProjectDevUserWorldPath -ProjectRoot $projectRoot
$devUserWorldStart = if ($devUserWorldPath) { Get-UserWorldState -Path $devUserWorldPath } else { $null }
$processConflicts = Get-ProjectProcessConflicts -ProjectRoot $projectRoot
if (-not $processConflicts.Verified) {
    Write-Output ('Preflight warning: ' + $processConflicts.Reason)
} elseif (@($processConflicts.Conflicts).Count -gt 0) {
    $listed = @($processConflicts.Conflicts | ForEach-Object { "PID $($_.ProcessId) $($_.Name)" }) -join ', '
    Write-Output ("Preflight warning: other Godot/test/tool process(es) reference this worktree: $listed")
}
# One walk over the project, before any engine work. Order matters: the .uid / .import check comes
# first, so the import below can never hide metadata that was not committed.
$scan = Get-GodotProjectScan $projectRoot
$missingMetadata = @($scan.MissingMetadata)
$bomFiles = @($scan.BomFiles)
$importFiles = @($scan.ImportFiles)
if ($missingMetadata.Count -gt 0) {
    Write-Output ('Missing Godot import metadata ({0}):' -f $missingMetadata.Count)
    $missingMetadata | ForEach-Object { Write-Output ('  ' + $_) }
    Write-Output 'Run Godot headless import and commit the generated files: --headless --path . --import'
    exit 1
}
if ($bomFiles.Count -gt 0) {
    Write-Output ('UTF-8 BOM found in Godot text sources ({0}); save them as UTF-8 without BOM:' -f $bomFiles.Count)
    $bomFiles | ForEach-Object { Write-Output ('  ' + $_) }
    exit 1
}
$logDirectory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-tests-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $logDirectory | Out-Null
# A fresh worktree has no .godot/imported, and an old cache can miss files that a new .import
# points to. Run the import once when any dest_files entry is missing. A completed import that only
# hangs in Godot's shutdown path is accepted after its own process tree is stopped; anything
# ambiguous stops here instead of retrying.
$importTimeoutSeconds = 90
if (Test-GodotImportRequired $projectRoot $importFiles) {
    $missingCache = @(Get-MissingImportCache $importFiles $projectRoot)
    Write-Output ('Godot import cache is incomplete ({0} missing); running --import once.' -f $missingCache.Count)
    $importResult = Invoke-GodotImportCache -Godot $Godot -ProjectRoot $projectRoot -ImportPaths $importFiles -LogDirectory $logDirectory -TimeoutSeconds $importTimeoutSeconds
    if (-not $importResult.Accepted) {
        switch ($importResult.Reason) {
            'import-errors' {
                if ($importResult.TimedOut) {
                    Write-Output ('Godot --import did not exit within {0} seconds; its own process tree was stopped.' -f $importTimeoutSeconds)
                }
                $exitLabel = if ($null -eq $importResult.ExitCode) { 'none' } else { [string]$importResult.ExitCode }
                Write-Output ('Godot --import failed ({0} error lines, exit code {1}).' -f $importResult.ErrorLines.Count, $exitLabel)
                $importResult.ErrorLines | Select-Object -First 40 | ForEach-Object { Write-Output ('  ' + $_) }
            }
            'missing-cache' {
                if ($importResult.TimedOut) {
                    Write-Output ('Godot --import did not finish within {0} seconds; its own process tree was stopped.' -f $importTimeoutSeconds)
                    Write-Output ('The import is incomplete: {0} cache files are still missing, for example:' -f $importResult.MissingCache.Count)
                } else {
                    Write-Output ('Godot --import finished, but {0} import cache files are still missing, for example:' -f $importResult.MissingCache.Count)
                }
                $importResult.MissingCache | Select-Object -First 10 | ForEach-Object { Write-Output ('  ' + $_) }
            }
            'process-tree-alive' {
                Write-Output 'Godot --import did not exit and its own process tree could not be stopped; refusing to use a cache that may still be changing.'
            }
            'unstable-cache' {
                Write-Output 'Godot --import cache changed after the import process ended; refusing to use an unstable cache.'
            }
            'incomplete-output' {
                if ($importResult.TimedOut) {
                    Write-Output ('Godot --import did not finish within {0} seconds; its own process tree was stopped.' -f $importTimeoutSeconds)
                }
                Write-Output 'Godot --import did not confirm completion of the import and editor-layout phases.'
                if (@($importResult.Phase.Unfinished).Count -gt 0) {
                    Write-Output ('  unfinished phases: ' + ($importResult.Phase.Unfinished -join ', '))
                }
                if (-not $importResult.Phase.LayoutDone) {
                    Write-Output '  loading_editor_layout was not completed.'
                }
            }
            'exit-code' {
                Write-Output ('Godot --import exited with code {0} after a complete-looking import; refusing to treat a crash or failed shutdown as success.' -f $importResult.ExitCode)
            }
            default {
                Write-Output ('Godot --import was rejected ({0}).' -f $importResult.Reason)
            }
        }
        Write-Output 'Last 25 lines of the import output:'
        ($importResult.Output -split "`r?`n" | Select-Object -Last 25) | ForEach-Object { Write-Output ('  ' + $_) }
        Write-Output ('Logs: ' + $logDirectory)
        exit 1
    }
    if ($importResult.TimedOut) {
        Write-Output ('Godot --import completed the cache but did not exit within {0} seconds; its own process tree was stopped and the completed import was accepted.' -f $importTimeoutSeconds)
    }
}
$selected = if ($Suite) { @($Suite | Select-Object -Unique) } else { @($profiles[$Profile]) }
$pending = [Collections.Generic.Queue[string]]::new()
foreach ($name in $selected) { $pending.Enqueue($name) }
$running = [Collections.ArrayList]::new()
$results = [Collections.ArrayList]::new()
$provenance = $provenanceStart
$godotVersion = $null
try {
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $versionLine = & $Godot --version 2>$null | Select-Object -First 1
        if ($null -ne $versionLine) { $godotVersion = ([string]$versionLine).Trim() }
    } finally {
        $ErrorActionPreference = $previousPreference
    }
} catch {
    $godotVersion = $null
}
$startedAt = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [Globalization.CultureInfo]::InvariantCulture)
$provenanceStatus = $provenance.Status
$provenanceReason = $provenance.Reason
if ($null -eq $godotVersion) {
    $provenanceStatus = 'unverified'
    $provenanceReason = if ($provenanceReason) { "$provenanceReason; Godot version unavailable" } else { 'Godot version unavailable' }
}
# Manifest recorder: profile membership is generated from $profiles above, never maintained by hand.
$profilesForManifest = [ordered]@{}
foreach ($entry in $profiles.GetEnumerator()) { $profilesForManifest[$entry.Key] = @($entry.Value) }
$env:VLACKY_CHECK_PROFILES = ($profilesForManifest | ConvertTo-Json -Depth 4 -Compress)
if ($null -ne $provenance.Commit) { $env:VLACKY_CHECK_COMMIT = $provenance.Commit } else { $env:VLACKY_CHECK_COMMIT = '' }
$manifestTarget = $env:VLACKY_CHECK_MANIFEST
if ($manifestTarget -and $manifestTarget.ToLowerInvariant().EndsWith('.json') -and $selected.Count -gt 1) {
    Write-Output ("VLACKY_CHECK_MANIFEST file path '{0}' is allowed for a single suite only; selected {1} suites. Use a directory instead." -f $manifestTarget, $selected.Count)
    exit 2
}
$freeWorkers = [Collections.Generic.List[int]]::new()
for ($worker = 1; $worker -le $Jobs; $worker++) { $freeWorkers.Add($worker) }
$launchOrder = 0
$maxTreeKillAttempts = 3
$totalWatch = [Diagnostics.Stopwatch]::StartNew()
Write-Output ('Running {0} suites ({1}, {2} workers)' -f $selected.Count, $(if ($Suite) { 'selected' } else { $Profile }), $Jobs)
try {
    while ($pending.Count -gt 0 -or $running.Count -gt 0) {
        while ($pending.Count -gt 0 -and $running.Count -lt $Jobs) {
            $name = $pending.Dequeue()
            $stdout = Join-Path $logDirectory ($name + '.out')
            $stderr = Join-Path $logDirectory ($name + '.err')
            $engineLog = Join-Path $logDirectory ($name + '.log')
            $arguments = @('--headless', '--path', ('"{0}"' -f $projectRoot), '--log-file', ('"{0}"' -f $engineLog), '--script', "res://tests/${name}_test.gd")
            $smoke = -not $Suite -and $Profile -eq 'Quick' -and $name -eq 'advanced_play'
            if ($smoke) { $arguments += @('--', '--smoke') }
            $env:VLACKY_CHECK_SUITE = $name
            $env:VLACKY_CHECK_MODE = $(if ($smoke) { 'smoke' } else { 'full' })
            $startOffset = [math]::Round($totalWatch.Elapsed.TotalSeconds, 3)
            $worker = $freeWorkers[0]
            $freeWorkers.RemoveAt(0)
            $launchOrder++
            $job = New-GodotJob
            $process = $null
            $jobAssigned = $false
            $trackedEntries = @{}
            try {
                $process = Start-Process -FilePath $Godot -ArgumentList $arguments -WorkingDirectory $projectRoot -NoNewWindow -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
                # Keep the handle: Windows PowerShell otherwise loses ExitCode on a fast exit.
                $null = $process.Handle
                $jobAssigned = Add-GodotProcessToJob $job $process
                if (-not $jobAssigned) {
                    Write-Output ("Warning: could not assign suite '{0}' (PID {1}) to a process job; using best-effort parent-chain cleanup." -f $name, $process.Id)
                    Close-GodotJob $job
                    $job = [IntPtr]::Zero
                }
            } catch {
                if ($null -ne $process) { $process.Dispose() }
                Close-GodotJob $job
                throw
            }
            $processStart = $null
            try { $processStart = $process.StartTime } catch { $processStart = $null }
            $initialTrackTick = [Environment]::TickCount
            if ($null -ne $processStart) { $null = Update-GodotProcessTreeTracking $process.Id $processStart $trackedEntries }
            $null = $running.Add([pscustomobject]@{ Name = $name; Smoke = $smoke; Timeout = (Get-SuiteTimeout $name $smoke); Process = $process; ProcessStartTime = $processStart; Job = $job; JobAssigned = $jobAssigned; Tracked = $trackedEntries; LastTrackTick = $initialTrackTick; Watch = [Diagnostics.Stopwatch]::StartNew(); Out = $stdout; Err = $stderr; Log = $engineLog; Worker = $worker; Order = $launchOrder; StartOffset = $startOffset; TimedOut = $false; TreeKillAttempts = 0; TreeStopped = $false; TreeStopFailed = $false })
        }
        foreach ($task in $running.ToArray()) {
            $task.Process.Refresh()
            if (-not $task.Process.HasExited -and $null -ne $task.ProcessStartTime) {
                $nowTick = [Environment]::TickCount
                if (($nowTick - $task.LastTrackTick) -ge 250) {
                    $null = Update-GodotProcessTreeTracking $task.Process.Id $task.ProcessStartTime $task.Tracked
                    $task.LastTrackTick = $nowTick
                }
            }
            if (-not $task.TimedOut -and -not $task.Process.HasExited -and $task.Watch.Elapsed.TotalSeconds -gt $task.Timeout) {
                $task.TimedOut = $true
            }
            if ($task.TimedOut -and -not $task.Process.HasExited -and -not $task.TreeStopped -and -not $task.TreeStopFailed) {
                $task.TreeKillAttempts++
                if ($null -ne $task.ProcessStartTime) { $null = Update-GodotProcessTreeTracking $task.Process.Id $task.ProcessStartTime $task.Tracked }
                $jobHandle = if ($task.JobAssigned) { $task.Job } else { [IntPtr]::Zero }
                $treeStopped = Stop-GodotProcessTree -RootId $task.Process.Id -TimeoutMilliseconds 5000 -RootStartTime $task.ProcessStartTime -JobHandle $jobHandle -TrackedEntries $task.Tracked
                if ($treeStopped) {
                    $task.TreeStopped = $true
                } elseif ($task.TreeKillAttempts -ge $maxTreeKillAttempts) {
                    $task.TreeStopFailed = $true
                    Write-Output ("Warning: failed to stop process tree of suite '{0}' after timeout ({1} attempts); marking suite failed." -f $task.Name, $task.TreeKillAttempts)
                }
            }
            if (-not $task.Process.HasExited -and -not $task.TreeStopFailed) { continue }
            $hasExited = $task.Process.HasExited
            if ($hasExited) { $task.Process.WaitForExit() }
            $exitCode = if ($hasExited) { $task.Process.ExitCode } else { $null }
            $exitTime = $null
            try { if ($hasExited) { $exitTime = $task.Process.ExitTime } } catch { $exitTime = $null }
            if ($null -ne $task.ProcessStartTime) { $null = Update-GodotProcessTreeTracking $task.Process.Id $task.ProcessStartTime $task.Tracked $exitTime }
            if ($task.JobAssigned) {
                # Closing the job kills any descendant that survived the root's exit.
                Close-GodotJob $task.Job
                $task.Job = [IntPtr]::Zero
                $task.JobAssigned = $false
            }
            # Always sweep the parent chain at cleanup, including after a successful job close:
            # a child spawned before job assignment escaped the job and must not survive.
            $cleanupOk = Stop-GodotProcessTree -RootId $task.Process.Id -TimeoutMilliseconds 5000 -RootStartTime $task.ProcessStartTime -RootExitTime $exitTime -TrackedEntries $task.Tracked
            if (-not $cleanupOk) { Write-Output ("Warning: failed to stop or verify process tree of suite '{0}' during cleanup." -f $task.Name) }
            $timedOut = [bool]$task.TimedOut
            # After a forced stop, PowerShell may still be closing the redirected logs.
            # Preserve them for diagnostics instead of reading a temporarily locked file.
            $text = if ($timedOut -or -not $hasExited) { '' } else { ([IO.File]::ReadAllText($task.Out)) + "`n" + ([IO.File]::ReadAllText($task.Err)) }
            $summary = [regex]::Match($text, '(?m)^.+: (\d+) checks, (\d+) failures\s*$')
            # The Windows sandbox may lack the root certificate store; all other errors fail.
            $scriptError = @(Get-GodotEngineErrorLines $text).Count -gt 0
            $passed = -not $timedOut -and $hasExited -and -not $task.TreeStopFailed -and $cleanupOk -and $exitCode -eq 0 -and $summary.Success -and [int]$summary.Groups[2].Value -eq 0 -and -not $scriptError
            $checks = if ($summary.Success) { [int]$summary.Groups[1].Value } else { 0 }
            $elapsed = $task.Watch.Elapsed.TotalSeconds
            $endOffset = [math]::Round($totalWatch.Elapsed.TotalSeconds, 3)
            $null = $results.Add([pscustomobject]@{ Name = $task.Name; Mode = $(if ($task.Smoke) { 'smoke' } else { 'full' }); Passed = $passed; Checks = $checks; Seconds = $elapsed; TimedOut = $timedOut; ExitCode = $exitCode; ScriptErrors = $scriptError; Timeout = $task.Timeout; StartOffsetSeconds = $task.StartOffset; EndOffsetSeconds = $endOffset; Worker = $task.Worker; Order = $task.Order })
            $label = $task.Name + $(if ($task.Smoke) { ' (smoke)' } else { '' })
            Write-Output ('[{0}] {1,-22} {2,3} checks {3,5:N2}s' -f $(if ($passed) { 'PASS' } else { 'FAIL' }), $label, $checks, $elapsed)
            if (-not $passed) {
                if ($timedOut) { Write-Output ('Timed out after {0} seconds. If the suite only grew slower, raise its limit in $suiteTimeouts or pass -TimeoutSeconds.' -f $task.Timeout) }
                if ($task.TreeStopFailed) { Write-Output 'Process tree termination failed after timeout; suite remains FAIL (timeout).' }
                Write-Output ('Exit code: {0}; script errors: {1}; log: {2}' -f $exitCode, $scriptError, $task.Log)
                if (-not $timedOut -and $hasExited) { Write-FailureSummary $label $text }
            }
            $running.Remove($task)
            $freeWorkers.Add($task.Worker)
            $task.Process.Dispose()
        }
        if ($running.Count -gt 0) { Start-Sleep -Milliseconds 20 }
    }
} finally {
    # Stop only the process trees started by this invocation, including on interruption. The root
    # may already have exited while a descendant survived, so always verify the recorded chain.
    foreach ($task in $running.ToArray()) {
        $jobHandle = if ($task.JobAssigned) { $task.Job } else { [IntPtr]::Zero }
        $exitTime = $null
        try { if ($task.Process.HasExited) { $exitTime = $task.Process.ExitTime } } catch { $exitTime = $null }
        if ($null -ne $task.ProcessStartTime) { $null = Update-GodotProcessTreeTracking $task.Process.Id $task.ProcessStartTime $task.Tracked $exitTime }
        $cleanupStopped = Stop-GodotProcessTree -RootId $task.Process.Id -TimeoutMilliseconds 5000 -RootStartTime $task.ProcessStartTime -JobHandle $jobHandle -RootExitTime $exitTime -TrackedEntries $task.Tracked
        if (-not $cleanupStopped) { Write-Output ("Warning: failed to stop or verify process tree of suite '{0}' during cleanup." -f $task.Name) }
        if ($task.JobAssigned) {
            Close-GodotJob $task.Job
            $task.Job = [IntPtr]::Zero
            $task.JobAssigned = $false
        }
        $task.Process.Dispose()
    }
}
$failed = @($results | Where-Object { -not $_.Passed }).Count
$checkCount = ($results | Measure-Object -Property Checks -Sum).Sum
$provenanceEnd = Get-SourceProvenanceAfterRun -Start $provenanceStart -ProjectRoot $projectRoot
$treeChanged = [bool]($provenanceEnd.Status -ne 'verified' -and [string]$provenanceEnd.Reason -match 'tree changed during run')
if ($treeChanged) {
    Write-Output ('Warning: ' + $provenanceEnd.Reason)
    $provenanceStatus = 'unverified'
    $provenanceReason = if ($provenanceReason) { "$provenanceReason; $($provenanceEnd.Reason)" } else { $provenanceEnd.Reason }
} elseif ($provenanceEnd.Status -ne 'verified' -and $provenanceStatus -eq 'verified') {
    $provenanceStatus = 'unverified'
    $provenanceReason = if ($provenanceReason) { "$provenanceReason; $($provenanceEnd.Reason)" } else { $provenanceEnd.Reason }
}
foreach ($userWorldGuard in @(
    [pscustomobject]@{ Label = 'real'; Path = $userWorldPath; Before = $userWorldStart }
    [pscustomobject]@{ Label = 'development'; Path = $devUserWorldPath; Before = $devUserWorldStart }
)) {
    if ($userWorldGuard.Path) {
        $userWorldEnd = Get-UserWorldState -Path $userWorldGuard.Path
        $userWorldComparison = Compare-UserWorldState -Before $userWorldGuard.Before -After $userWorldEnd
        if ($userWorldComparison.Changed) {
            Write-Output ('Warning: {0} user://world.json guard: {1}' -f $userWorldGuard.Label, $userWorldComparison.Detail)
            $provenanceStatus = 'unverified'
            $guardReason = ('{0} user://world.json changed during run ({1})' -f $userWorldGuard.Label, $userWorldComparison.Detail)
            $provenanceReason = if ($provenanceReason) { "$provenanceReason; $guardReason" } else { $guardReason }
        }
    } else {
        Write-Output ('Warning: {0} user://world.json guard unavailable (APPDATA or config/name missing)' -f $userWorldGuard.Label)
        $provenanceStatus = 'unverified'
        $guardReason = ('{0} user://world.json guard unavailable' -f $userWorldGuard.Label)
        $provenanceReason = if ($provenanceReason) { "$provenanceReason; $guardReason" } else { $guardReason }
    }
}
$report = [ordered]@{ Profile = $(if ($Suite) { 'selected' } else { $Profile }); Jobs = $Jobs; Seconds = $totalWatch.Elapsed.TotalSeconds; Checks = $checkCount; FailedSuites = $failed; Commit = $provenanceStart.Commit; Dirty = $provenanceStart.Dirty; DiffHash = $provenanceStart.DiffHash; TreeChangedDuringRun = $treeChanged; ProvenanceStatus = $provenanceStatus; ProvenanceReason = $provenanceReason; StartedAt = $startedAt; GodotVersion = $godotVersion; TimeoutSeconds = $TimeoutSeconds; Suites = @($results.ToArray()) }
$reportPath = Join-Path $logDirectory 'results.json'
[IO.File]::WriteAllText($reportPath, ($report | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
Write-Output ('Result: {0} checks, {1} failed suites, {2:N2}s total' -f $checkCount, $failed, $totalWatch.Elapsed.TotalSeconds)
Write-Output ('Report: ' + $reportPath)
if ($failed -gt 0) { Write-Output ('Logs: ' + $logDirectory); exit 1 }
exit 0
