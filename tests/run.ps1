[CmdletBinding()]
param(
    [ValidateSet('Quick', 'Full', 'Navigation', 'Railway', 'Cargo', 'Saving', 'UI', 'Play', 'Astronomy', 'Performance', 'Simulation', 'Story')]
    [string]$Profile = 'Quick',
    [ValidateSet('world_input', 'building', 'loading', 'station_placement', 'track_connections', 'erasing', 'zoom', 'continuous_erasing', 'world_store', 'advanced_play', 'play_world', 'play_roads', 'play_traffic', 'building_simulation', 'story_simulation', 'view_core', 'view_ui', 'astronomy', 'view_models', 'view_cache', 'perf_timing')]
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
$profiles = [ordered]@{
    # Longest suites start first, so the three workers finish close together. The play suites
    # are one play_* family split by theme; Quick keeps only advanced_play's smoke route.
    Quick = @('world_store', 'advanced_play', 'continuous_erasing', 'building', 'world_input')
    Full = @('play_traffic', 'play_roads', 'advanced_play', 'play_world', 'view_core', 'view_ui', 'astronomy', 'view_models', 'view_cache', 'world_store', 'zoom', 'track_connections', 'continuous_erasing', 'erasing', 'building', 'station_placement', 'loading', 'world_input')
    Navigation = @('world_input', 'zoom')
    Railway = @('track_connections', 'erasing', 'continuous_erasing')
    Cargo = @('loading', 'station_placement')
    Saving = @('world_store')
    UI = @('world_input', 'building', 'view_core', 'view_ui', 'astronomy', 'view_models', 'view_cache')
    Play = @('play_traffic', 'play_roads', 'advanced_play', 'play_world')
    Astronomy = @('astronomy')
    # Hardware/build-dependent performance timing checks stay outside Full, UI and Astronomy.
    Performance = @('perf_timing')
    # Exploratory runs may reveal new findings; they are intentionally separate from Full.
    Simulation = @('building_simulation')
    Story = @('story_simulation')
}
# Default limits about three times the measured duration (one worker, warm cache), so
# parallel load does not cause false timeouts. Update them when a suite grows a lot.
$defaultTimeout = 30
$suiteTimeouts = @{
    play_traffic = 300        # ~46 s alone; up to ~150 s in Full with 3 workers on a loaded PC
    play_roads = 300          # up to ~133 s in Full with 3 workers on a loaded PC
    advanced_play = 90        # ~23 s
    play_world = 90           # ~22 s
    'advanced_play:smoke' = 30
    world_store = 60          # ~14-16 s
    view_core = 180           # split of view: core 3D, sync, crossings and scene views
    view_ui = 180             # split of view: UI, touch input and cameras
    astronomy = 240           # split of view: pure astronomy, Planetarium and telescope
    view_models = 240         # split of view: character models and LOD (character_lod_checks is ~77 s alone)
    view_cache = 180          # split of view: cache, culling and bounded invariants
    perf_timing = 120         # hardware/build-dependent timing checks in the Performance profile
    building = 90             # ~25 s
    world_input = 60          # ~20 s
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
function Invoke-GitText([string[]]$arguments) {
    # Missing git or a non-repository directory must never fail the test run.
    try {
        $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $git) { return $null }
        $previousPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $output = & $git.Source @arguments 2>$null
            if ($LASTEXITCODE -ne 0) { return $null }
            return (($output | ForEach-Object { [string]$_ }) -join "`n")
        } finally {
            $ErrorActionPreference = $previousPreference
        }
    } catch {
        return $null
    }
}
function Get-ResultProvenance() {
    $commit = Invoke-GitText @('rev-parse', 'HEAD')
    if ($null -ne $commit) { $commit = $commit.Trim() }
    if ([string]::IsNullOrWhiteSpace($commit)) { $commit = $null }
    $status = Invoke-GitText @('status', '--porcelain')
    $diff = Invoke-GitText @('diff', 'HEAD')
    if ($null -eq $status -or $null -eq $diff) {
        return [pscustomobject]@{ Commit = $commit; Dirty = $null; DiffHash = $null }
    }
    $dirty = -not [string]::IsNullOrWhiteSpace($status)
    $diffHash = $null
    if ($dirty) {
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $bytes = [Text.Encoding]::UTF8.GetBytes($status + "`n--- diff HEAD ---`n" + $diff)
            $diffHash = ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLowerInvariant().Substring(0, 12)
        } finally {
            $sha.Dispose()
        }
    }
    return [pscustomobject]@{ Commit = $commit; Dirty = $dirty; DiffHash = $diffHash }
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
$provenance = Get-ResultProvenance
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
# Manifest recorder: profile membership is generated from $profiles above, never maintained by hand.
$profilesForManifest = [ordered]@{}
foreach ($entry in $profiles.GetEnumerator()) { $profilesForManifest[$entry.Key] = @($entry.Value) }
$env:VLACKY_CHECK_PROFILES = ($profilesForManifest | ConvertTo-Json -Depth 4 -Compress)
if ($null -ne $provenance.Commit) { $env:VLACKY_CHECK_COMMIT = $provenance.Commit } else { $env:VLACKY_CHECK_COMMIT = '' }
$freeWorkers = [Collections.Generic.List[int]]::new()
for ($worker = 1; $worker -le $Jobs; $worker++) { $freeWorkers.Add($worker) }
$launchOrder = 0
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
            $process = Start-Process -FilePath $Godot -ArgumentList $arguments -WorkingDirectory $projectRoot -NoNewWindow -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
            # Keep the handle: Windows PowerShell otherwise loses ExitCode on a fast exit.
            $null = $process.Handle
            $null = $running.Add([pscustomobject]@{ Name = $name; Smoke = $smoke; Timeout = (Get-SuiteTimeout $name $smoke); Process = $process; Watch = [Diagnostics.Stopwatch]::StartNew(); Out = $stdout; Err = $stderr; Log = $engineLog; Worker = $worker; Order = $launchOrder; StartOffset = $startOffset })
        }
        foreach ($task in $running.ToArray()) {
            $task.Process.Refresh()
            $timedOut = -not $task.Process.HasExited -and $task.Watch.Elapsed.TotalSeconds -gt $task.Timeout
            if ($timedOut) { $null = Stop-GodotProcessTree $task.Process.Id }
            if (-not $task.Process.HasExited) { continue }
            $task.Process.WaitForExit()
            # After a forced stop, PowerShell may still be closing the redirected logs.
            # Preserve them for diagnostics instead of reading a temporarily locked file.
            $text = if ($timedOut) { '' } else { ([IO.File]::ReadAllText($task.Out)) + "`n" + ([IO.File]::ReadAllText($task.Err)) }
            $summary = [regex]::Match($text, '(?m)^.+: (\d+) checks, (\d+) failures\s*$')
            # The Windows sandbox may lack the root certificate store; all other errors fail.
            $scriptError = @(Get-GodotEngineErrorLines $text).Count -gt 0
            $passed = -not $timedOut -and $task.Process.ExitCode -eq 0 -and $summary.Success -and [int]$summary.Groups[2].Value -eq 0 -and -not $scriptError
            $checks = if ($summary.Success) { [int]$summary.Groups[1].Value } else { 0 }
            $elapsed = $task.Watch.Elapsed.TotalSeconds
            $endOffset = [math]::Round($totalWatch.Elapsed.TotalSeconds, 3)
            $null = $results.Add([pscustomobject]@{ Name = $task.Name; Mode = $(if ($task.Smoke) { 'smoke' } else { 'full' }); Passed = $passed; Checks = $checks; Seconds = $elapsed; TimedOut = $timedOut; ExitCode = $task.Process.ExitCode; ScriptErrors = $scriptError; Timeout = $task.Timeout; StartOffsetSeconds = $task.StartOffset; EndOffsetSeconds = $endOffset; Worker = $task.Worker; Order = $task.Order })
            $label = $task.Name + $(if ($task.Smoke) { ' (smoke)' } else { '' })
            Write-Output ('[{0}] {1,-22} {2,3} checks {3,5:N2}s' -f $(if ($passed) { 'PASS' } else { 'FAIL' }), $label, $checks, $elapsed)
            if (-not $passed) {
                if ($timedOut) { Write-Output ('Timed out after {0} seconds. If the suite only grew slower, raise its limit in $suiteTimeouts or pass -TimeoutSeconds.' -f $task.Timeout) }
                Write-Output ('Exit code: {0}; script errors: {1}; log: {2}' -f $task.Process.ExitCode, $scriptError, $task.Log)
                if (-not $timedOut) { Write-FailureSummary $label $text }
            }
            $running.Remove($task)
            $freeWorkers.Add($task.Worker)
            $task.Process.Dispose()
        }
        if ($running.Count -gt 0) { Start-Sleep -Milliseconds 20 }
    }
} finally {
    # Stop only the process trees started by this invocation, including on interruption.
    foreach ($task in $running.ToArray()) {
        if (-not $task.Process.HasExited) { $null = Stop-GodotProcessTree $task.Process.Id }
        $task.Process.Dispose()
    }
}
$failed = @($results | Where-Object { -not $_.Passed }).Count
$checkCount = ($results | Measure-Object -Property Checks -Sum).Sum
$report = [ordered]@{ Profile = $(if ($Suite) { 'selected' } else { $Profile }); Jobs = $Jobs; Seconds = $totalWatch.Elapsed.TotalSeconds; Checks = $checkCount; FailedSuites = $failed; Commit = $provenance.Commit; Dirty = $provenance.Dirty; DiffHash = $provenance.DiffHash; StartedAt = $startedAt; GodotVersion = $godotVersion; TimeoutSeconds = $TimeoutSeconds; Suites = @($results.ToArray()) }
$reportPath = Join-Path $logDirectory 'results.json'
[IO.File]::WriteAllText($reportPath, ($report | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
Write-Output ('Result: {0} checks, {1} failed suites, {2:N2}s total' -f $checkCount, $failed, $totalWatch.Elapsed.TotalSeconds)
Write-Output ('Report: ' + $reportPath)
if ($failed -gt 0) { Write-Output ('Logs: ' + $logDirectory); exit 1 }
exit 0
