[CmdletBinding()]
param(
    [ValidateSet('Quick', 'Full', 'Navigation', 'Railway', 'Cargo', 'Saving', 'UI', 'Play', 'Simulation', 'Story')]
    [string]$Profile = 'Quick',
    [ValidateSet('world_input', 'building', 'loading', 'station_placement', 'track_connections', 'erasing', 'zoom', 'continuous_erasing', 'world_store', 'advanced_play', 'building_simulation', 'story_simulation', 'view')]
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
    # Start the long suites together so their real timers overlap other work.
    Quick = @('world_store', 'advanced_play', 'continuous_erasing', 'building', 'world_input')
    Full = @('zoom', 'advanced_play', 'world_store', 'track_connections', 'continuous_erasing', 'erasing', 'building', 'station_placement', 'loading', 'world_input', 'view')
    Navigation = @('world_input', 'zoom')
    Railway = @('track_connections', 'erasing', 'continuous_erasing')
    Cargo = @('loading', 'station_placement')
    Saving = @('world_store')
    UI = @('world_input', 'building', 'view')
    Play = @('advanced_play')
    # Exploratory runs may reveal new findings; they are intentionally separate from Full.
    Simulation = @('building_simulation')
    Story = @('story_simulation')
}
# Default limits about three times the measured duration (2026-11-28, 3 workers), so
# parallel load does not cause false timeouts. Update them when a suite grows a lot.
$defaultTimeout = 30
$suiteTimeouts = @{
    advanced_play = 180       # full run ~62 s
    'advanced_play:smoke' = 30
    world_store = 60          # ~14-16 s
    view = 60                 # ~16 s
    building_simulation = 180
    story_simulation = 180
}
function Get-SuiteTimeout([string]$name, [bool]$smoke) {
    if ($TimeoutSeconds -gt 0) { return $TimeoutSeconds }
    $key = if ($smoke) { "${name}:smoke" } else { $name }
    if ($suiteTimeouts.ContainsKey($key)) { return $suiteTimeouts[$key] }
    return $defaultTimeout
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
# Fast check for missing Godot metadata that would fail CI's `--import` cleanliness check.
$missingMetadata = [Collections.Generic.List[string]]::new()
$assetExts = @('.svg', '.png', '.ogg', '.wav', '.ttf', '.otf', '.glb', '.gltf')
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
$logDirectory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-tests-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $logDirectory | Out-Null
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
            $null = $running.Add([pscustomobject]@{ Name = $name; Smoke = $smoke; Timeout = (Get-SuiteTimeout $name $smoke); Process = $process; Watch = [Diagnostics.Stopwatch]::StartNew(); Out = $stdout; Err = $stderr })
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
            $scriptError = $text -match '(?m)^(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.))'
            $passed = -not $timedOut -and $task.Process.ExitCode -eq 0 -and $summary.Success -and [int]$summary.Groups[2].Value -eq 0 -and -not $scriptError
            $checks = if ($summary.Success) { [int]$summary.Groups[1].Value } else { 0 }
            $elapsed = $task.Watch.Elapsed.TotalSeconds
            $null = $results.Add([pscustomobject]@{ Name = $task.Name; Mode = $(if ($task.Smoke) { 'smoke' } else { 'full' }); Passed = $passed; Checks = $checks; Seconds = $elapsed; TimedOut = $timedOut; ExitCode = $task.Process.ExitCode; ScriptErrors = $scriptError })
            $label = $task.Name + $(if ($task.Smoke) { ' (smoke)' } else { '' })
            Write-Output ('[{0}] {1,-22} {2,3} checks {3,5:N2}s' -f $(if ($passed) { 'PASS' } else { 'FAIL' }), $label, $checks, $elapsed)
            if (-not $passed) {
                if ($timedOut) { Write-Output ('Timed out after {0} seconds. If the suite only grew slower, raise its limit in $suiteTimeouts or pass -TimeoutSeconds.' -f $task.Timeout) }
                Write-Output ('Exit code: {0}; script errors: {1}' -f $task.Process.ExitCode, $scriptError)
                Write-Output (($text -split "`n" | Select-Object -Last 60) -join "`n")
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
