[CmdletBinding()]
param(
    [ValidateSet('Quick', 'Full', 'Navigation', 'Railway', 'Cargo', 'Saving', 'UI', 'Play', 'Simulation', 'Story')]
    [string]$Profile = 'Quick',
    [ValidateSet('world_input', 'building', 'loading', 'station_placement', 'track_connections', 'erasing', 'zoom', 'continuous_erasing', 'world_store', 'advanced_play', 'play_world', 'play_roads', 'play_traffic', 'building_simulation', 'story_simulation', 'view')]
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
$profiles = [ordered]@{
    # Longest suites start first, so the three workers finish close together. The play suites
    # are one play_* family split by theme; Quick keeps only advanced_play's smoke route.
    Quick = @('world_store', 'advanced_play', 'continuous_erasing', 'building', 'world_input')
    Full = @('play_traffic', 'play_roads', 'advanced_play', 'play_world', 'view', 'world_store', 'zoom', 'track_connections', 'continuous_erasing', 'erasing', 'building', 'station_placement', 'loading', 'world_input')
    Navigation = @('world_input', 'zoom')
    Railway = @('track_connections', 'erasing', 'continuous_erasing')
    Cargo = @('loading', 'station_placement')
    Saving = @('world_store')
    UI = @('world_input', 'building', 'view')
    Play = @('play_traffic', 'play_roads', 'advanced_play', 'play_world')
    # Exploratory runs may reveal new findings; they are intentionally separate from Full.
    Simulation = @('building_simulation')
    Story = @('story_simulation')
}
# Default limits about three times the measured duration (one worker, warm cache), so
# parallel load does not cause false timeouts. Update them when a suite grows a lot.
$defaultTimeout = 30
$suiteTimeouts = @{
    play_traffic = 120        # ~35 s
    play_roads = 120          # ~33 s
    advanced_play = 90        # ~23 s
    play_world = 90           # ~22 s
    'advanced_play:smoke' = 30
    world_store = 60          # ~14-16 s
    view = 60                 # ~16 s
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
function Test-Utf8Bom([string]$path) {
    $stream = [IO.File]::OpenRead($path)
    try {
        return ($stream.Length -ge 3) -and ($stream.ReadByte() -eq 0xEF) -and ($stream.ReadByte() -eq 0xBB) -and ($stream.ReadByte() -eq 0xBF)
    } finally {
        $stream.Dispose()
    }
}
# Godot console output: colour codes are stripped before any pattern runs, and error lines may be indented.
function Remove-AnsiCodes([string]$text) {
    return [regex]::Replace($text, '\x1b\[[0-9;]*m', '')
}
$engineErrorPattern = '(?m)^[ \t]*(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.)).*$'
# Returns the import-cache entries that are missing. dest_files may span several lines; an .import
# without a readable dest_files is reported too (not skipped), so it cannot hide an incomplete cache.
function Get-MissingImportCache([string[]]$importPaths, [string]$root) {
    $missing = [Collections.Generic.List[string]]::new()
    foreach ($importPath in $importPaths) {
        $relativeImport = $importPath.Substring($root.Length + 1).Replace('\', '/')
        $destList = [regex]::Match([IO.File]::ReadAllText($importPath), '(?ms)^dest_files=\[(.*?)\]')
        if (-not $destList.Success) { $missing.Add($relativeImport + ' (no readable dest_files)'); continue }
        foreach ($dest in [regex]::Matches($destList.Groups[1].Value, '"res://([^"]+)"')) {
            $relative = $dest.Groups[1].Value
            if (-not [IO.File]::Exists([IO.Path]::Combine($root, $relative.Replace('/', '\')))) { $missing.Add($relative) }
        }
    }
    return $missing.ToArray()
}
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
$missingMetadata = [Collections.Generic.List[string]]::new()
$bomFiles = [Collections.Generic.List[string]]::new()
$importFiles = [Collections.Generic.List[string]]::new()
$assetExts = @('.svg', '.png', '.ogg', '.wav', '.ttf', '.otf', '.glb', '.gltf')
$bomExts = @('.gd', '.md', '.json')
$scanDirs = [Collections.Generic.Queue[string]]::new()
$scanDirs.Enqueue($projectRoot)
while ($scanDirs.Count -gt 0) {
    $dir = $scanDirs.Dequeue()
    if ($dir -ne $projectRoot -and [IO.File]::Exists((Join-Path $dir '.gdignore'))) { continue }
    foreach ($file in [IO.Directory]::EnumerateFiles($dir)) {
        $ext = [IO.Path]::GetExtension($file).ToLowerInvariant()
        $meta = if ($ext -eq '.gd') { $file + '.uid' } elseif ($assetExts -contains $ext) { $file + '.import' } else { $null }
        if ($meta -and -not [IO.File]::Exists($meta)) {
            $missingMetadata.Add($meta.Substring($projectRoot.Length + 1).Replace('\', '/'))
        }
        if ($bomExts -contains $ext -and (Test-Utf8Bom $file)) {
            $bomFiles.Add($file.Substring($projectRoot.Length + 1).Replace('\', '/'))
        }
        if ($ext -eq '.import') { $importFiles.Add($file) }
    }
    foreach ($sub in [IO.Directory]::EnumerateDirectories($dir)) {
        if (-not [IO.Path]::GetFileName($sub).StartsWith('.')) { $scanDirs.Enqueue($sub) }
    }
}
if ($missingMetadata.Count -gt 0) {
    Write-Output ('Missing Godot import metadata ({0}):' -f $missingMetadata.Count)
    $missingMetadata | Sort-Object | ForEach-Object { Write-Output ('  ' + $_) }
    Write-Output 'Run Godot headless import and commit the generated files: --headless --path . --import'
    exit 1
}
if ($bomFiles.Count -gt 0) {
    Write-Output ('UTF-8 BOM found in Godot text sources ({0}); save them as UTF-8 without BOM:' -f $bomFiles.Count)
    $bomFiles | Sort-Object | ForEach-Object { Write-Output ('  ' + $_) }
    exit 1
}
$logDirectory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-tests-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $logDirectory | Out-Null
# A fresh worktree has no .godot/imported, and an old cache can miss files that a new .import
# points to. Run the import once when any dest_files entry is missing; a failed import stops here.
$missingCache = @(Get-MissingImportCache $importFiles $projectRoot)
if (-not [IO.Directory]::Exists((Join-Path $projectRoot '.godot\imported')) -or $missingCache.Count -gt 0) {
    Write-Output ('Godot import cache is incomplete ({0} missing); running --import once.' -f $missingCache.Count)
    $importOut = Join-Path $logDirectory 'import.out'
    $importErr = Join-Path $logDirectory 'import.err'
    $importProcess = Start-Process -FilePath $Godot -ArgumentList @('--headless', '--path', ('"{0}"' -f $projectRoot), '--import') -WorkingDirectory $projectRoot -NoNewWindow -PassThru -RedirectStandardOutput $importOut -RedirectStandardError $importErr
    $null = $importProcess.Handle
    if (-not $importProcess.WaitForExit(90000)) {
        Stop-Process -InputObject $importProcess -Force -ErrorAction SilentlyContinue
        $importProcess.Dispose()
        Write-Output 'Godot --import did not finish within 90 seconds and was stopped.'
        Write-Output ('Logs: ' + $logDirectory)
        exit 1
    }
    $importExitCode = $importProcess.ExitCode
    $importProcess.Dispose()
    $importText = Remove-AnsiCodes (([IO.File]::ReadAllText($importOut)) + "`n" + ([IO.File]::ReadAllText($importErr)))
    $importErrors = [regex]::Matches($importText, $engineErrorPattern)
    if ($importExitCode -ne 0 -or $importErrors.Count -gt 0) {
        Write-Output ('Godot --import failed (exit code {0}, {1} error lines):' -f $importExitCode, $importErrors.Count)
        $importErrors | Select-Object -First 40 | ForEach-Object { Write-Output ('  ' + $_.Value.TrimEnd()) }
        Write-Output 'Last 25 lines of the import output:'
        ($importText -split "`r?`n" | Select-Object -Last 25) | ForEach-Object { Write-Output ('  ' + $_) }
        Write-Output ('Logs: ' + $logDirectory)
        exit 1
    }
    $missingCache = @(Get-MissingImportCache $importFiles $projectRoot)
    if ($missingCache.Count -gt 0) {
        Write-Output ('Godot --import finished, but {0} import cache files are still missing, for example:' -f $missingCache.Count)
        $missingCache | Select-Object -First 10 | ForEach-Object { Write-Output ('  ' + $_) }
        Write-Output ('Logs: ' + $logDirectory)
        exit 1
    }
}
$selected = if ($Suite) { @($Suite | Select-Object -Unique) } else { @($profiles[$Profile]) }
$pending = [Collections.Generic.Queue[string]]::new()
foreach ($name in $selected) { $pending.Enqueue($name) }
$running = [Collections.ArrayList]::new()
$results = [Collections.ArrayList]::new()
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
            $process = Start-Process -FilePath $Godot -ArgumentList $arguments -WorkingDirectory $projectRoot -NoNewWindow -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
            # Keep the handle: Windows PowerShell otherwise loses ExitCode on a fast exit.
            $null = $process.Handle
            $null = $running.Add([pscustomobject]@{ Name = $name; Smoke = $smoke; Timeout = (Get-SuiteTimeout $name $smoke); Process = $process; Watch = [Diagnostics.Stopwatch]::StartNew(); Out = $stdout; Err = $stderr; Log = $engineLog })
        }
        foreach ($task in $running.ToArray()) {
            $task.Process.Refresh()
            $timedOut = -not $task.Process.HasExited -and $task.Watch.Elapsed.TotalSeconds -gt $task.Timeout
            if ($timedOut) { Stop-Process -InputObject $task.Process -Force }
            if (-not $task.Process.HasExited) { continue }
            $task.Process.WaitForExit()
            # After a forced stop, PowerShell may still be closing the redirected logs.
            # Preserve them for diagnostics instead of reading a temporarily locked file.
            $text = if ($timedOut) { '' } else { ([IO.File]::ReadAllText($task.Out)) + "`n" + ([IO.File]::ReadAllText($task.Err)) }
            $summary = [regex]::Match($text, '(?m)^.+: (\d+) checks, (\d+) failures\s*$')
            # The Windows sandbox may lack the root certificate store; all other errors fail.
            $scriptError = (Remove-AnsiCodes $text) -match $engineErrorPattern
            $passed = -not $timedOut -and $task.Process.ExitCode -eq 0 -and $summary.Success -and [int]$summary.Groups[2].Value -eq 0 -and -not $scriptError
            $checks = if ($summary.Success) { [int]$summary.Groups[1].Value } else { 0 }
            $elapsed = $task.Watch.Elapsed.TotalSeconds
            $null = $results.Add([pscustomobject]@{ Name = $task.Name; Mode = $(if ($task.Smoke) { 'smoke' } else { 'full' }); Passed = $passed; Checks = $checks; Seconds = $elapsed; TimedOut = $timedOut; ExitCode = $task.Process.ExitCode; ScriptErrors = $scriptError })
            $label = $task.Name + $(if ($task.Smoke) { ' (smoke)' } else { '' })
            Write-Output ('[{0}] {1,-22} {2,3} checks {3,5:N2}s' -f $(if ($passed) { 'PASS' } else { 'FAIL' }), $label, $checks, $elapsed)
            if (-not $passed) {
                if ($timedOut) { Write-Output ('Timed out after {0} seconds. If the suite only grew slower, raise its limit in $suiteTimeouts or pass -TimeoutSeconds.' -f $task.Timeout) }
                Write-Output ('Exit code: {0}; script errors: {1}; log: {2}' -f $task.Process.ExitCode, $scriptError, $task.Log)
                if (-not $timedOut) { Write-FailureSummary $label $text }
            }
            $running.Remove($task)
            $task.Process.Dispose()
        }
        if ($running.Count -gt 0) { Start-Sleep -Milliseconds 20 }
    }
} finally {
    # Stop only processes started by this invocation, including on interruption.
    foreach ($task in $running.ToArray()) {
        if (-not $task.Process.HasExited) { Stop-Process -InputObject $task.Process -Force -ErrorAction SilentlyContinue }
        $task.Process.Dispose()
    }
}
$failed = @($results | Where-Object { -not $_.Passed }).Count
$checkCount = ($results | Measure-Object -Property Checks -Sum).Sum
$report = [ordered]@{ Profile = $(if ($Suite) { 'selected' } else { $Profile }); Jobs = $Jobs; Seconds = $totalWatch.Elapsed.TotalSeconds; Checks = $checkCount; FailedSuites = $failed; Suites = @($results.ToArray()) }
$reportPath = Join-Path $logDirectory 'results.json'
[IO.File]::WriteAllText($reportPath, ($report | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
Write-Output ('Result: {0} checks, {1} failed suites, {2:N2}s total' -f $checkCount, $failed, $totalWatch.Elapsed.TotalSeconds)
Write-Output ('Report: ' + $reportPath)
if ($failed -gt 0) { Write-Output ('Logs: ' + $logDirectory); exit 1 }
exit 0
