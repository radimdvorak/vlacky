# Deterministic checks for the Godot import recovery gate. The fake engine writes a real cache,
# can hang with a real child process, and is stopped by the same tree logic as tests/run.ps1.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\godot-import.ps1"
$script:checks = 0
function Assert-Import([bool]$Condition, [string]$Message) {
    $script:checks++
    if (-not $Condition) { throw $Message }
}
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-import-unit-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot | Out-Null
$powershell = (Get-Command powershell.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$stubPath = Join-Path $tempRoot 'fake-godot.ps1'
$stub = @'
param([string]$Mode = 'normal', [string]$Root)
$ErrorActionPreference = 'Stop'
function Write-FakeLog([string]$text) {
    [Console]::Out.WriteLine($text)
    [Console]::Out.Flush()
}
$importFiles = @(Get-ChildItem -LiteralPath (Join-Path $Root 'assets') -Filter '*.import' -File | Sort-Object Name)
$dests = @()
foreach ($importFile in $importFiles) {
    $text = [IO.File]::ReadAllText($importFile.FullName)
    $match = [regex]::Match($text, '(?ms)^dest_files=\[(.*?)\]')
    if ($match.Success) {
        foreach ($dest in [regex]::Matches($match.Groups[1].Value, '"res://([^"]+)"')) {
            $dests += $dest.Groups[1].Value
        }
    }
}
$limit = $dests.Count
if ($Mode -eq 'incomplete' -and $limit -gt 1) { $limit = 1 }
for ($i = 0; $i -lt $limit; $i++) {
    $full = [IO.Path]::Combine($Root, $dests[$i].Replace('/', '\'))
    $dir = [IO.Path]::GetDirectoryName($full)
    if (-not [IO.Directory]::Exists($dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    [IO.File]::WriteAllText($full, 'fake imported content')
}
Write-FakeLog '[   0% ] first_scan_filesystem | Started Project initialization (5 steps)'
Write-FakeLog '[  83% ] first_scan_filesystem | Starting file scan...'
Write-FakeLog '[ DONE ] first_scan_filesystem'
Write-FakeLog '[   0% ] reimport | Started (Re)Importing Assets (2 steps)'
Write-FakeLog '[  98% ] reimport | Finalizing Asset Import...'
Write-FakeLog '[ DONE ] reimport'
if ($Mode -eq 'truncated') {
    Write-FakeLog '[   0% ] loading_editor_layout | Started Loading editor (5 steps)'
    exit 0
}
Write-FakeLog '[   0% ] loading_editor_layout | Started Loading editor (5 steps)'
Write-FakeLog '[  83% ] loading_editor_layout | Editor layout ready.'
Write-FakeLog '[ DONE ] loading_editor_layout'
if ($Mode -eq 'error') { Write-FakeLog 'ERROR: fake import failure' }
if ($Mode -eq 'hang') {
    $child = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList @('-NoProfile', '-Command', ("# $Root; Start-Sleep -Seconds 300")) -PassThru -WindowStyle Hidden
    [IO.File]::WriteAllText((Join-Path $Root 'child.pid'), [string]$child.Id)
    [Console]::Out.Flush()
    Start-Sleep -Seconds 300
}
'@
[IO.File]::WriteAllText($stubPath, $stub, [Text.UTF8Encoding]::new($false))
function New-ImportFixture([string]$Name, [int]$DestCount = 2) {
    $root = Join-Path $tempRoot $Name
    New-Item -ItemType Directory -Path (Join-Path $root 'assets') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $root '.godot\imported') -Force | Out-Null
    $imports = [Collections.Generic.List[string]]::new()
    $dests = [Collections.Generic.List[string]]::new()
    for ($i = 1; $i -le $DestCount; $i++) {
        $asset = "asset$i.svg"
        $relativeDest = ".godot/imported/asset$i.svg-abc.ctex"
        $dest = [IO.Path]::Combine($root, $relativeDest.Replace('/', '\'))
        [IO.File]::WriteAllText((Join-Path $root "assets\$asset"), '<svg/>')
        [IO.File]::WriteAllText((Join-Path $root "assets\$asset.import"), "dest_files=[`"res://$relativeDest`"]`n")
        $imports.Add((Join-Path $root "assets\$asset.import"))
        $dests.Add($dest)
    }
    return [pscustomobject]@{ Root = $root; ImportPaths = $imports.ToArray(); Dests = $dests.ToArray() }
}
function Invoke-FakeImport($Fixture, [string]$Mode, [int]$TimeoutSeconds = 10) {
    $logDirectory = Join-Path $tempRoot ('log-' + $Mode + '-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $logDirectory | Out-Null
    $engineArguments = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $stubPath),
        '-Mode', $Mode, '-Root', ('"{0}"' -f $Fixture.Root)
    )
    return Invoke-GodotImportCache -Godot $powershell -EngineArguments $engineArguments -ProjectRoot $Fixture.Root -ImportPaths $Fixture.ImportPaths -LogDirectory $logDirectory -TimeoutSeconds $TimeoutSeconds -StabilityDelayMilliseconds 100
}
$failed = $false
try {
    # 1. Fresh cache and a normal import.
    $fresh = New-ImportFixture 'fresh'
    $freshResult = Invoke-FakeImport $fresh 'normal'
    Assert-Import ($freshResult.Accepted -and $freshResult.Reason -eq 'completed' -and -not $freshResult.TimedOut) ('Normal fresh import was not accepted: ' + $freshResult.Reason)
    Assert-Import ($freshResult.Phase.Complete -and $freshResult.CacheStable -and $freshResult.ProcessTreeStopped) 'Normal import must confirm phases, cache stability and a stopped process tree.'
    Assert-Import (@($fresh.Dests | Where-Object { -not [IO.File]::Exists($_) }).Count -eq 0) 'Normal import must write every dest_files entry.'
    Write-Output 'PASS 1: fresh worktree, normal import'

    # 2. Complete import followed by a shutdown hang with a real child process.
    $hang = New-ImportFixture 'hang'
    $hangResult = Invoke-FakeImport $hang 'hang' -TimeoutSeconds 2
    Assert-Import ($hangResult.Accepted -and $hangResult.Reason -eq 'recovered-shutdown-hang') ('Shutdown hang after a complete import must be recovered, got: ' + $hangResult.Reason)
    Assert-Import ($hangResult.TimedOut -and $hangResult.Killed -and $hangResult.ProcessTreeStopped) 'Recovery must stop the runner-owned process tree.'
    $childPidPath = Join-Path $hang.Root 'child.pid'
    Assert-Import (Test-Path -LiteralPath $childPidPath) 'The hanging fake engine did not start its child process.'
    $childPid = [int](Get-Content -LiteralPath $childPidPath)
    Assert-Import ($null -eq (Get-Process -Id $childPid -ErrorAction SilentlyContinue)) 'The hanging child process survived the tree stop.'
    Write-Output 'PASS 2: complete import recovered from a real shutdown hang'

    # 2b. All dest_files entries exist, but the final phase was never completed.
    $truncated = New-ImportFixture 'truncated'
    $truncatedResult = Invoke-FakeImport $truncated 'truncated'
    Assert-Import (-not $truncatedResult.Accepted -and $truncatedResult.Reason -eq 'incomplete-output') ('Unfinished editor-layout phase must be rejected, got: ' + $truncatedResult.Reason)
    Assert-Import (@($truncated.Dests | Where-Object { -not [IO.File]::Exists($_) }).Count -eq 0) 'The truncated-output case must still have all dest_files entries, proving files alone are not enough.'
    Write-Output 'PASS 2b: unfinished import phase rejected with a complete cache'

    # 2c. Root process already exited before Stop-GodotProcessTree runs under ErrorActionPreference = Stop.
    $exited = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-Command', 'exit 0') -PassThru -WindowStyle Hidden
    $null = $exited.WaitForExit(5000)
    $exitedId = $exited.Id
    $exited.Dispose()
    $stoppedExited = Stop-GodotProcessTree -RootId $exitedId
    Assert-Import $stoppedExited 'Stop-GodotProcessTree must tolerate an already-exited PID without throwing under ErrorActionPreference = Stop.'
    Write-Output 'PASS 2c: already-exited PID does not abort process-tree stop'

    # 2d. Unknown or mismatched creation time must never kill a process; a verified time stops it.
    $owned = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-Command', 'Start-Sleep -Seconds 300') -PassThru -WindowStyle Hidden
    $ownedStart = $null
    try {
        $null = $owned.Handle
        Start-Sleep -Milliseconds 150
        $ownedStart = $owned.StartTime
        Assert-Import (-not (Test-SameProcessInstance $owned $null)) 'Missing expected start time must not count as the same process.'
        Assert-Import (Test-SameProcessInstance $owned $ownedStart) 'The actual process start time must identify the process.'
        Assert-Import (-not (Test-SameProcessInstance $owned $ownedStart.AddSeconds(-10))) 'A mismatched start time must not count as the same process.'
        $previousWarning = $WarningPreference
        $WarningPreference = 'SilentlyContinue'
        try {
            $unknownStopped = Stop-GodotProcessTree -RootId $owned.Id -TimeoutMilliseconds 500 -RootStartTime $null
            $mismatchStopped = Stop-GodotProcessTree -RootId $owned.Id -TimeoutMilliseconds 500 -RootStartTime $ownedStart.AddSeconds(-10)
        } finally {
            $WarningPreference = $previousWarning
        }
        Assert-Import (-not $unknownStopped) 'Unknown root start time must fail the tree stop instead of killing.'
        Assert-Import (-not $mismatchStopped) 'Mismatched root start time must fail the tree stop instead of killing.'
        Assert-Import ($null -ne (Get-Process -Id $owned.Id -ErrorAction SilentlyContinue)) 'A process with unverified start time must survive.'
        Assert-Import (Stop-GodotProcessTree -RootId $owned.Id -TimeoutMilliseconds 5000 -RootStartTime $ownedStart) 'A verified process tree must be stopped.'
        Assert-Import ($null -eq (Get-Process -Id $owned.Id -ErrorAction SilentlyContinue)) 'The verified process must be gone after the tree stop.'
    } finally {
        if ($null -ne $ownedStart -and -not $owned.HasExited) {
            $null = Stop-GodotProcessTree -RootId $owned.Id -TimeoutMilliseconds 5000 -RootStartTime $ownedStart
        }
        $owned.Dispose()
    }
    Write-Output 'PASS 2d: unverified creation time is never killed; verified tree is stopped'

    # 3. Incomplete cache: all phases and exit code look fine, one dest_files entry is missing.
    $incomplete = New-ImportFixture 'incomplete'
    $incompleteResult = Invoke-FakeImport $incomplete 'incomplete'
    Assert-Import (-not $incompleteResult.Accepted -and $incompleteResult.Reason -eq 'missing-cache') ('Incomplete cache must be rejected, got: ' + $incompleteResult.Reason)
    Assert-Import (@($incompleteResult.MissingCache).Count -gt 0) 'Incomplete cache must report the missing dest_files entry.'
    Write-Output 'PASS 3: incomplete import cache rejected'

    # 4. Import errors despite every dest_files entry existing.
    $errors = New-ImportFixture 'errors'
    $errorResult = Invoke-FakeImport $errors 'error'
    Assert-Import (-not $errorResult.Accepted -and $errorResult.Reason -eq 'import-errors') ('Import error lines must reject an otherwise complete cache, got: ' + $errorResult.Reason)
    Assert-Import (@($errors.Dests | Where-Object { -not [IO.File]::Exists($_) }).Count -eq 0) 'The error case must still have all dest_files entries, proving files alone are not enough.'
    Write-Output 'PASS 4: import error rejected even with a complete cache'

    # 5. Warm cache: the runner must not start another import.
    Assert-Import (-not (Test-GodotImportRequired $fresh.Root $fresh.ImportPaths)) 'A complete warm cache must not require another import.'
    Assert-Import (@(Get-MissingImportCache $fresh.ImportPaths $fresh.Root).Count -eq 0) 'A warm cache must have no missing dest_files entries.'
    Write-Output 'PASS 5: warm cache requires no further import'

    # 6. Missing .uid / .import metadata is reported before any engine work.
    $metadataRoot = Join-Path $tempRoot 'metadata'
    New-Item -ItemType Directory -Path (Join-Path $metadataRoot 'scripts') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $metadataRoot 'assets') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $metadataRoot 'scripts\main.gd'), 'extends Node')
    [IO.File]::WriteAllText((Join-Path $metadataRoot 'assets\pic.png'), 'png')
    $metadataScan = Get-GodotProjectScan $metadataRoot
    Assert-Import ($metadataScan.MissingMetadata -contains 'scripts/main.gd.uid' -and $metadataScan.MissingMetadata -contains 'assets/pic.png.import') 'Missing .uid / .import metadata was not reported.'
    Assert-Import (-not [IO.Directory]::Exists((Join-Path $metadataRoot '.godot\imported'))) 'Metadata validation must run before an import creates .godot/imported.'
    Write-Output 'PASS 6: missing .uid / .import metadata fails before import'

    Write-Output ('Import recovery checks passed: {0} assertions.' -f $script:checks)
} catch {
    $failed = $true
    Write-Output ('FAIL: ' + $_.Exception.Message)
} finally {
    # Stop only processes whose command line contains this test's unique temp root.
    Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($tempRoot) } | ForEach-Object {
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failed) { exit 1 }
exit 0
