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
    $alivePath = Join-Path $Root 'child.alive'
    $childScript = Join-Path $Root 'hang-child.ps1'
    $childSource = "param([string]`$AlivePath)`n`$i = 0`nwhile (`$true) {`n    `$i++`n    [IO.File]::WriteAllText(`$AlivePath, ([string]`$PID) + ':' + [string]`$i)`n    Start-Sleep -Milliseconds 100`n}`n"
    [IO.File]::WriteAllText($childScript, $childSource)
    $child = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $childScript, '-AlivePath', $alivePath) -PassThru -WindowStyle Hidden
    $deadline = [DateTime]::UtcNow.AddSeconds(10)
    while ((-not [IO.File]::Exists($alivePath)) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 50 }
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
    # 4 s leaves room for a cold child PowerShell (measured ~0.9 s on a loaded PC)
    # to write its heartbeat several times before the tree is stopped.
    $hangResult = Invoke-FakeImport $hang 'hang' -TimeoutSeconds 4
    Assert-Import ($hangResult.Accepted -and $hangResult.Reason -eq 'recovered-shutdown-hang') ('Shutdown hang after a complete import must be recovered, got: ' + $hangResult.Reason)
    Assert-Import ($hangResult.TimedOut -and $hangResult.Killed -and $hangResult.ProcessTreeStopped) 'Recovery must stop the runner-owned process tree.'
    $childPidPath = Join-Path $hang.Root 'child.pid'
    $childAlivePath = Join-Path $hang.Root 'child.alive'
    Assert-Import (Test-Path -LiteralPath $childPidPath) 'The hanging fake engine did not start its child process.'
    $childPid = [int](Get-Content -LiteralPath $childPidPath)
    Assert-Import (Test-Path -LiteralPath $childAlivePath) 'The hanging child did not write its alive heartbeat before the kill.'
    $aliveParts = ((Get-Content -Raw -LiteralPath $childAlivePath).Trim() -split ':')
    $alivePid = if ($aliveParts.Count -ge 2) { [int]$aliveParts[0] } else { -1 }
    $aliveHeartbeats = if ($aliveParts.Count -ge 2) { [int]$aliveParts[1] } else { 0 }
    Assert-Import ($alivePid -eq $childPid -and $aliveHeartbeats -ge 5) ("The hanging child was not alive before the kill (pid={0}, heartbeats={1})." -f $alivePid, $aliveHeartbeats)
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

    # 2e. Negative scenario: the root exits while a child and grandchild are still running.
    # The kill helper must find and stop the surviving parent chain after the root is gone.
    $orphanDir = Join-Path $tempRoot 'orphan'
    New-Item -ItemType Directory -Path $orphanDir | Out-Null
    $leafScript = Join-Path $orphanDir 'leaf.ps1'
    [IO.File]::WriteAllText($leafScript, @'
param([string]$PidFile)
[IO.File]::WriteAllText($PidFile, [string]$PID)
Start-Sleep -Seconds 300
'@, [Text.UTF8Encoding]::new($false))
    $childScript = Join-Path $orphanDir 'child.ps1'
    [IO.File]::WriteAllText($childScript, @'
param([string]$LeafScript, [string]$PidFile)
[IO.File]::WriteAllText($PidFile, [string]$PID)
$grand = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $LeafScript, '-PidFile', ($PidFile + '.grand')) -PassThru -WindowStyle Hidden
while (-not [IO.File]::Exists($PidFile + '.grand')) { Start-Sleep -Milliseconds 50 }
Start-Sleep -Seconds 300
'@, [Text.UTF8Encoding]::new($false))
    $rootScript = Join-Path $orphanDir 'root.ps1'
    [IO.File]::WriteAllText($rootScript, @'
param([string]$ChildScript, [string]$LeafScript, [string]$PidFile)
$child = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ChildScript, '-LeafScript', $LeafScript, '-PidFile', $PidFile) -PassThru -WindowStyle Hidden
while (-not [IO.File]::Exists($PidFile)) { Start-Sleep -Milliseconds 50 }
exit 0
'@, [Text.UTF8Encoding]::new($false))
    $chainPid = Join-Path $orphanDir 'child.pid'
    $orphanRoot = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $rootScript, '-ChildScript', $childScript, '-LeafScript', $leafScript, '-PidFile', $chainPid) -PassThru -WindowStyle Hidden
    $null = $orphanRoot.Handle
    $orphanStart = $null
    try { $orphanStart = $orphanRoot.StartTime } catch { $orphanStart = $null }
    $orphanRootId = $orphanRoot.Id
    $orphanExit = $orphanRoot.WaitForExit(10000)
    $orphanExitTime = $null
    try { $orphanExitTime = $orphanRoot.ExitTime } catch { $orphanExitTime = $null }
    $orphanRoot.Dispose()
    Assert-Import ($orphanExit -and $null -ne $orphanStart) 'The orphan-test root did not start and exit as expected.'
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(10)
    while ((-not [IO.File]::Exists($chainPid) -or -not [IO.File]::Exists($chainPid + '.grand')) -and [DateTime]::UtcNow -lt $waitDeadline) { Start-Sleep -Milliseconds 50 }
    Assert-Import ([IO.File]::Exists($chainPid) -and [IO.File]::Exists($chainPid + '.grand')) 'The orphan-test tree did not write its child/leaf PID files.'
    $chainChildId = [int](Get-Content -LiteralPath $chainPid)
    $chainLeafId = [int](Get-Content -LiteralPath ($chainPid + '.grand'))
    Assert-Import ($null -ne (Get-Process -Id $chainChildId -ErrorAction SilentlyContinue) -and $null -ne (Get-Process -Id $chainLeafId -ErrorAction SilentlyContinue)) 'The orphaned child/leaf processes must be alive before the kill.'
    $orphanStopped = Stop-GodotProcessTree -RootId $orphanRootId -TimeoutMilliseconds 5000 -RootStartTime $orphanStart -RootExitTime $orphanExitTime
    Assert-Import $orphanStopped 'Stopping an orphaned process tree after the root exited must succeed.'
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(5)
    while ($null -ne (Get-Process -Id $chainChildId -ErrorAction SilentlyContinue) -or $null -ne (Get-Process -Id $chainLeafId -ErrorAction SilentlyContinue)) {
        if ([DateTime]::UtcNow -ge $waitDeadline) { break }
        Start-Sleep -Milliseconds 50
    }
    Assert-Import ($null -eq (Get-Process -Id $chainChildId -ErrorAction SilentlyContinue) -and $null -eq (Get-Process -Id $chainLeafId -ErrorAction SilentlyContinue)) 'A descendant survived the root-exited tree stop.'
    Write-Output 'PASS 2e: orphaned child and grandchild are stopped after the root exited'

    # 2f. Negative scenario: closing a Win32 job object kills the whole live process tree.
    $job = New-GodotJob
    Assert-Import ($job -ne [IntPtr]::Zero) 'A Win32 process job object could not be created.'
    $jobLeafScript = Join-Path $orphanDir 'job-leaf.ps1'
    [IO.File]::WriteAllText($jobLeafScript, @'
param([string]$PidFile)
[IO.File]::WriteAllText($PidFile, [string]$PID)
Start-Sleep -Seconds 300
'@, [Text.UTF8Encoding]::new($false))
    $jobRootScript = Join-Path $orphanDir 'job-root.ps1'
    [IO.File]::WriteAllText($jobRootScript, @'
param([string]$LeafScript, [string]$PidFile)
$child = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $LeafScript, '-PidFile', $PidFile) -PassThru -WindowStyle Hidden
while (-not [IO.File]::Exists($PidFile)) { Start-Sleep -Milliseconds 50 }
Start-Sleep -Seconds 300
'@, [Text.UTF8Encoding]::new($false))
    $jobPid = Join-Path $orphanDir 'job.pid'
    $jobRoot = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $jobRootScript, '-LeafScript', $jobLeafScript, '-PidFile', $jobPid) -PassThru -WindowStyle Hidden
    $null = $jobRoot.Handle
    $jobRootId = $jobRoot.Id
    $jobAssigned = Add-GodotProcessToJob $job $jobRoot
    Assert-Import $jobAssigned 'The process root could not be assigned to its job object.'
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(10)
    while (-not [IO.File]::Exists($jobPid) -and [DateTime]::UtcNow -lt $waitDeadline) { Start-Sleep -Milliseconds 50 }
    Assert-Import ([IO.File]::Exists($jobPid)) 'The job-test child did not write its PID file.'
    $jobChildId = [int](Get-Content -LiteralPath $jobPid)
    Assert-Import ($null -ne (Get-Process -Id $jobRootId -ErrorAction SilentlyContinue) -and $null -ne (Get-Process -Id $jobChildId -ErrorAction SilentlyContinue)) 'The job-test root and child must be alive before closing the job.'
    Close-GodotJob $job
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(5)
    while ($null -ne (Get-Process -Id $jobRootId -ErrorAction SilentlyContinue) -or $null -ne (Get-Process -Id $jobChildId -ErrorAction SilentlyContinue)) {
        if ([DateTime]::UtcNow -ge $waitDeadline) { break }
        Start-Sleep -Milliseconds 50
    }
    $jobRoot.Dispose()
    Assert-Import ($null -eq (Get-Process -Id $jobRootId -ErrorAction SilentlyContinue) -and $null -eq (Get-Process -Id $jobChildId -ErrorAction SilentlyContinue)) 'A process survived closing its job object.'
    Write-Output 'PASS 2f: closing the process job kills the root and its child'

    # 2g. Denied CIM/WMI enumeration must return an explicit unverified state and never be
    # reported as cleanup success (an empty tree is not the same as an unreadable process list).
    $denied = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-Command', 'Start-Sleep -Seconds 300') -PassThru -WindowStyle Hidden
    $null = $denied.Handle
    Start-Sleep -Milliseconds 150
    $deniedStart = $denied.StartTime
    function Get-CimInstance {
        [CmdletBinding()]
        param([string]$ClassName, $Property, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
        throw 'Access denied (simulated CIM failure)'
    }
    function Get-WmiObject {
        [CmdletBinding()]
        param([string]$Class, $Property, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
        throw 'Access denied (simulated WMI failure)'
    }
    $previousWarning = $WarningPreference
    $WarningPreference = 'SilentlyContinue'
    try {
        $deniedState = Get-GodotProcessTreeEntries $denied.Id $deniedStart
        $deniedStopped = Stop-GodotProcessTree -RootId $denied.Id -TimeoutMilliseconds 500 -RootStartTime $deniedStart
    } finally {
        $WarningPreference = $previousWarning
        Remove-Item -Path 'Function:\Get-CimInstance' -ErrorAction SilentlyContinue
        Remove-Item -Path 'Function:\Get-WmiObject' -ErrorAction SilentlyContinue
    }
    Assert-Import ($deniedState.State -eq 'unverified' -and @($deniedState.Entries).Count -eq 0) ('Denied enumeration must return explicit unverified state, got: ' + [string]$deniedState.State)
    Assert-Import (-not $deniedStopped) 'Denied enumeration must not report cleanup success.'
    if ($null -ne (Get-Process -Id $denied.Id -ErrorAction SilentlyContinue)) { Stop-Process -Id $denied.Id -Force -ErrorAction SilentlyContinue }
    $denied.Dispose()
    Write-Output 'PASS 2g: denied enumeration is explicit unverified, not cleanup success'

    # 2h. Incremental tracking finds a grandchild whose parent exited while the root stayed alive.
    $trackDir = Join-Path $tempRoot 'track'
    New-Item -ItemType Directory -Path $trackDir | Out-Null
    $trackLeafScript = Join-Path $trackDir 'leaf.ps1'
    [IO.File]::WriteAllText($trackLeafScript, @'
param([string]$PidFile)
[IO.File]::WriteAllText($PidFile, [string]$PID)
Start-Sleep -Seconds 300
'@, [Text.UTF8Encoding]::new($false))
    $trackChildScript = Join-Path $trackDir 'child.ps1'
    [IO.File]::WriteAllText($trackChildScript, @'
param([string]$LeafScript, [string]$PidFile)
[IO.File]::WriteAllText($PidFile, [string]$PID)
$grand = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $LeafScript, '-PidFile', ($PidFile + '.grand')) -PassThru -WindowStyle Hidden
while (-not [IO.File]::Exists($PidFile + '.grand')) { Start-Sleep -Milliseconds 50 }
while (-not [IO.File]::Exists($PidFile + '.release')) { Start-Sleep -Milliseconds 50 }
'@, [Text.UTF8Encoding]::new($false))
    $trackRootScript = Join-Path $trackDir 'root.ps1'
    [IO.File]::WriteAllText($trackRootScript, @'
param([string]$ChildScript, [string]$LeafScript, [string]$PidFile)
$child = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ChildScript, '-LeafScript', $LeafScript, '-PidFile', $PidFile) -PassThru -WindowStyle Hidden
while (-not [IO.File]::Exists($PidFile) -or -not [IO.File]::Exists($PidFile + '.grand')) { Start-Sleep -Milliseconds 50 }
Start-Sleep -Seconds 300
'@, [Text.UTF8Encoding]::new($false))
    $trackPid = Join-Path $trackDir 'child.pid'
    $trackRoot = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $trackRootScript, '-ChildScript', $trackChildScript, '-LeafScript', $trackLeafScript, '-PidFile', $trackPid) -PassThru -WindowStyle Hidden
    $null = $trackRoot.Handle
    $trackRootStart = $trackRoot.StartTime
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(10)
    while ((-not [IO.File]::Exists($trackPid) -or -not [IO.File]::Exists($trackPid + '.grand')) -and [DateTime]::UtcNow -lt $waitDeadline) { Start-Sleep -Milliseconds 50 }
    Assert-Import ([IO.File]::Exists($trackPid) -and [IO.File]::Exists($trackPid + '.grand')) 'The tracking-test tree did not start.'
    $trackChildId = [int](Get-Content -LiteralPath $trackPid)
    $trackLeafId = [int](Get-Content -LiteralPath ($trackPid + '.grand'))
    $trackedEntries = @{}
    $trackUpdated = Update-GodotProcessTreeTracking $trackRoot.Id $trackRootStart $trackedEntries
    Assert-Import ($trackUpdated -and $trackedEntries.ContainsKey([string]$trackChildId) -and $trackedEntries.ContainsKey([string]$trackLeafId)) 'Incremental tracking did not record the child and grandchild.'
    [IO.File]::WriteAllText($trackPid + '.release', 'go')
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(5)
    while ($null -ne (Get-Process -Id $trackChildId -ErrorAction SilentlyContinue) -and [DateTime]::UtcNow -lt $waitDeadline) { Start-Sleep -Milliseconds 50 }
    Assert-Import ($null -eq (Get-Process -Id $trackChildId -ErrorAction SilentlyContinue) -and $null -ne (Get-Process -Id $trackLeafId -ErrorAction SilentlyContinue)) 'The tracked child must exit while the grandchild survives.'
    $trackRootId = $trackRoot.Id
    $trackStopped = Stop-GodotProcessTree -RootId $trackRootId -TimeoutMilliseconds 5000 -RootStartTime $trackRootStart -TrackedEntries $trackedEntries
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(5)
    while ($null -ne (Get-Process -Id $trackRootId -ErrorAction SilentlyContinue) -or $null -ne (Get-Process -Id $trackLeafId -ErrorAction SilentlyContinue)) {
        if ([DateTime]::UtcNow -ge $waitDeadline) { break }
        Start-Sleep -Milliseconds 50
    }
    $trackRoot.Dispose()
    Assert-Import $trackStopped 'Stopping the tree with a dead intermediate parent must succeed.'
    Assert-Import ($null -eq (Get-Process -Id $trackRootId -ErrorAction SilentlyContinue) -and $null -eq (Get-Process -Id $trackLeafId -ErrorAction SilentlyContinue)) 'A tracked grandchild survived the tree stop.'
    Write-Output 'PASS 2h: incremental tracking stops a grandchild after its parent exited'

    # 2i. A child spawned before job assignment escapes the job; the tracked parent-chain sweep
    # must still stop it after the job is closed (P2-1 cleanup).
    $gapJob = New-GodotJob
    Assert-Import ($gapJob -ne [IntPtr]::Zero) 'A Win32 process job object could not be created for the gap test.'
    $gapPid = Join-Path $orphanDir 'gap.pid'
    $gapRoot = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $jobRootScript, '-LeafScript', $jobLeafScript, '-PidFile', $gapPid) -PassThru -WindowStyle Hidden
    $null = $gapRoot.Handle
    $gapRootStart = $gapRoot.StartTime
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(10)
    while (-not [IO.File]::Exists($gapPid) -and [DateTime]::UtcNow -lt $waitDeadline) { Start-Sleep -Milliseconds 50 }
    Assert-Import ([IO.File]::Exists($gapPid)) 'The gap-test child did not start before job assignment.'
    $gapChildId = [int](Get-Content -LiteralPath $gapPid)
    $gapJobAssigned = Add-GodotProcessToJob $gapJob $gapRoot
    Assert-Import $gapJobAssigned 'The gap-test root could not be assigned to its job object.'
    $gapTracked = @{}
    $null = Update-GodotProcessTreeTracking $gapRoot.Id $gapRootStart $gapTracked
    Assert-Import ($gapTracked.ContainsKey([string]$gapChildId)) 'The gap-test child spawned before assignment was not tracked.'
    Close-GodotJob $gapJob
    $null = $gapRoot.WaitForExit(5000)
    $gapExitTime = $null
    try { $gapExitTime = $gapRoot.ExitTime } catch { $gapExitTime = $null }
    $gapRootId = $gapRoot.Id
    $gapRoot.Dispose()
    Assert-Import ($null -eq (Get-Process -Id $gapRootId -ErrorAction SilentlyContinue)) 'Closing the job must kill the job root.'
    Assert-Import ($null -ne (Get-Process -Id $gapChildId -ErrorAction SilentlyContinue)) 'The pre-assignment child must have escaped the job (test fixture sanity).'
    $gapStopped = Stop-GodotProcessTree -RootId $gapRootId -TimeoutMilliseconds 5000 -RootStartTime $gapRootStart -RootExitTime $gapExitTime -TrackedEntries $gapTracked
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(5)
    while ($null -ne (Get-Process -Id $gapChildId -ErrorAction SilentlyContinue) -and [DateTime]::UtcNow -lt $waitDeadline) { Start-Sleep -Milliseconds 50 }
    Assert-Import $gapStopped 'The parent-chain sweep with tracked entries must succeed after the job closed.'
    Assert-Import ($null -eq (Get-Process -Id $gapChildId -ErrorAction SilentlyContinue)) 'The gap-spawned child survived the parent-chain cleanup sweep.'
    Write-Output 'PASS 2i: gap-spawned child is stopped by the post-job cleanup sweep'

    # 2j. A snapshot with a missing root creation time must be explicit 'unverified', not a
    # verified fallback that skipped walking the descendants.
    $noStart = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-Command', 'Start-Sleep -Seconds 300') -PassThru -WindowStyle Hidden
    $null = $noStart.Handle
    Start-Sleep -Milliseconds 150
    $noStartStart = $noStart.StartTime
    $script:mockCimNoStart = @([pscustomobject]@{ ProcessId = $noStart.Id; ParentProcessId = 0; CreationDate = $null })
    function Get-CimInstance {
        [CmdletBinding()]
        param([string]$ClassName, $Property, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
        return $script:mockCimNoStart
    }
    try {
        $missingRootState = Get-GodotProcessTreeEntries $noStart.Id $noStartStart
    } finally {
        Remove-Item -Path 'Function:\Get-CimInstance' -ErrorAction SilentlyContinue
        Remove-Variable -Name mockCimNoStart -Scope Script -ErrorAction SilentlyContinue
    }
    Assert-Import ($missingRootState.State -eq 'unverified') ('A snapshot without root creation time must be unverified, got: ' + [string]$missingRootState.State)
    if ($null -ne (Get-Process -Id $noStart.Id -ErrorAction SilentlyContinue)) { Stop-Process -Id $noStart.Id -Force -ErrorAction SilentlyContinue }
    $noStart.Dispose()
    Write-Output 'PASS 2j: missing root creation time is unverified'

    # 2k. Negative PID-reuse case: a tracked parent's PID was reused by an unrelated parent that
    # also exited; its surviving child must not be adopted by the tracker.
    $reuseParentScript = Join-Path $trackDir 'reuse-parent.ps1'
    [IO.File]::WriteAllText($reuseParentScript, @'
param([string]$LeafScript, [string]$PidFile, [string]$ReleaseFile)
$child = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $LeafScript, '-PidFile', $PidFile) -PassThru -WindowStyle Hidden
while (-not [IO.File]::Exists($PidFile)) { Start-Sleep -Milliseconds 50 }
while (-not [IO.File]::Exists($ReleaseFile)) { Start-Sleep -Milliseconds 50 }
exit 0
'@, [Text.UTF8Encoding]::new($false))
    $reuseRootScript = Join-Path $trackDir 'reuse-root.ps1'
    [IO.File]::WriteAllText($reuseRootScript, "Start-Sleep -Seconds 300`n", [Text.UTF8Encoding]::new($false))
    $reuseLeafPid = Join-Path $trackDir 'reuse-child.pid'
    $reuseRelease = Join-Path $trackDir 'reuse.release'
    $reuseRoot = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $reuseRootScript) -PassThru -WindowStyle Hidden
    $null = $reuseRoot.Handle
    $reuseRootStart = $reuseRoot.StartTime
    $reuseParent = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $reuseParentScript, '-LeafScript', $trackLeafScript, '-PidFile', $reuseLeafPid, '-ReleaseFile', $reuseRelease) -PassThru -WindowStyle Hidden
    $null = $reuseParent.Handle
    $reuseParentId = $reuseParent.Id
    $reuseParentStart = $reuseParent.StartTime
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(10)
    while (-not [IO.File]::Exists($reuseLeafPid) -and [DateTime]::UtcNow -lt $waitDeadline) { Start-Sleep -Milliseconds 50 }
    Assert-Import ([IO.File]::Exists($reuseLeafPid)) 'The PID-reuse test child did not start.'
    $reuseChildId = [int](Get-Content -LiteralPath $reuseLeafPid)
    # Positive control: a live verified parent with matching identity adopts its child.
    $trackedLive = @{}
    $trackedLive[[string]$reuseParentId] = [pscustomobject]@{ Id = $reuseParentId; ParentId = 0; StartTime = $reuseParentStart; Tracked = $true }
    $liveTrackedOk = Update-GodotProcessTreeTracking $reuseRoot.Id $reuseRootStart $trackedLive
    Assert-Import ($liveTrackedOk -and $trackedLive.ContainsKey([string]$reuseChildId)) 'A verified live tracked parent must adopt its child.'
    # The tracked record now has an older creation time (simulating a previous owner of this PID)
    # and the unrelated replacement parent exits, leaving its own child with that ParentProcessId.
    [IO.File]::WriteAllText($reuseRelease, 'exit')
    $waitDeadline = [DateTime]::UtcNow.AddSeconds(5)
    while ($null -ne (Get-Process -Id $reuseParentId -ErrorAction SilentlyContinue) -and [DateTime]::UtcNow -lt $waitDeadline) { Start-Sleep -Milliseconds 50 }
    Assert-Import ($null -eq (Get-Process -Id $reuseParentId -ErrorAction SilentlyContinue)) 'The replacement parent must exit for the PID-reuse fixture.'
    Assert-Import ($null -ne (Get-Process -Id $reuseChildId -ErrorAction SilentlyContinue)) 'The unrelated child must stay alive for the PID-reuse fixture.'
    $trackedReuse = @{}
    $trackedReuse[[string]$reuseParentId] = [pscustomobject]@{ Id = $reuseParentId; ParentId = 0; StartTime = $reuseParentStart.AddSeconds(-20); Tracked = $true }
    $reuseTrackedOk = Update-GodotProcessTreeTracking $reuseRoot.Id $reuseRootStart $trackedReuse
    $reuseAdopted = $trackedReuse.ContainsKey([string]$reuseChildId)
    if ($null -ne (Get-Process -Id $reuseRoot.Id -ErrorAction SilentlyContinue)) { Stop-Process -Id $reuseRoot.Id -Force -ErrorAction SilentlyContinue }
    if ($null -ne (Get-Process -Id $reuseChildId -ErrorAction SilentlyContinue)) { Stop-Process -Id $reuseChildId -Force -ErrorAction SilentlyContinue }
    $reuseParent.Dispose()
    $reuseRoot.Dispose()
    Assert-Import (-not $reuseAdopted) 'Tracker adopted a child of a reused PID whose replacement parent exited.'
    Write-Output 'PASS 2k: reused tracked PID does not adopt an unrelated child'

    # 2l. A live job handle stops the runner-owned tree through the job and verified handles; an
    # unrelated bystander process must survive.
    $stopJob = New-GodotJob
    Assert-Import ($stopJob -ne [IntPtr]::Zero) 'A Win32 process job object could not be created for the stop test.'
    $stopPid = Join-Path $orphanDir 'stop.pid'
    $stopRoot = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $jobRootScript, '-LeafScript', $jobLeafScript, '-PidFile', $stopPid) -PassThru -WindowStyle Hidden
    $null = $stopRoot.Handle
    $stopRootStart = $stopRoot.StartTime
    Assert-Import (Add-GodotProcessToJob $stopJob $stopRoot) 'The stop-test root could not be assigned to its job object.'
    $bystander = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile', '-Command', 'Start-Sleep -Seconds 300') -PassThru -WindowStyle Hidden
    $null = $bystander.Handle
    try {
        $waitDeadline = [DateTime]::UtcNow.AddSeconds(10)
        while (-not [IO.File]::Exists($stopPid) -and [DateTime]::UtcNow -lt $waitDeadline) { Start-Sleep -Milliseconds 50 }
        Assert-Import ([IO.File]::Exists($stopPid)) 'The stop-test child did not start.'
        $stopChildId = [int](Get-Content -LiteralPath $stopPid)
        $stopRootId = $stopRoot.Id
        $stopStopped = Stop-GodotProcessTree -RootId $stopRootId -TimeoutMilliseconds 5000 -RootStartTime $stopRootStart -JobHandle $stopJob
        $waitDeadline = [DateTime]::UtcNow.AddSeconds(5)
        while ($null -ne (Get-Process -Id $stopRootId -ErrorAction SilentlyContinue) -or $null -ne (Get-Process -Id $stopChildId -ErrorAction SilentlyContinue)) {
            if ([DateTime]::UtcNow -ge $waitDeadline) { break }
            Start-Sleep -Milliseconds 50
        }
        Assert-Import $stopStopped 'Stopping a live job tree through the job handle must succeed.'
        Assert-Import ($null -eq (Get-Process -Id $stopRootId -ErrorAction SilentlyContinue) -and $null -eq (Get-Process -Id $stopChildId -ErrorAction SilentlyContinue)) 'The live job root or child survived Stop-GodotProcessTree.'
        Assert-Import ($null -ne (Get-Process -Id $bystander.Id -ErrorAction SilentlyContinue)) 'An unrelated bystander process must survive Stop-GodotProcessTree.'
    } finally {
        if ($null -ne (Get-Process -Id $bystander.Id -ErrorAction SilentlyContinue)) { Stop-Process -Id $bystander.Id -Force -ErrorAction SilentlyContinue }
        $bystander.Dispose()
        $stopRoot.Dispose()
        Close-GodotJob $stopJob
    }
    Write-Output 'PASS 2l: live job tree stopped via job/verified handles without touching a bystander'

    # 2m. Static guard: process-tree cleanup must never invoke taskkill on a numeric PID (a PID can
    # be reused after job termination or a fast root exit).
    $importToolPath = Join-Path $PSScriptRoot 'godot-import.ps1'
    $importTokens = $null
    $importParseErrors = $null
    $importAst = [System.Management.Automation.Language.Parser]::ParseFile($importToolPath, [ref]$importTokens, [ref]$importParseErrors)
    $taskkillCommands = @($importAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.Extent.Text -match '(?i)taskkill' }, $true))
    Assert-Import ($taskkillCommands.Count -eq 0 -and @($importParseErrors).Count -eq 0) 'godot-import.ps1 must not invoke taskkill on a numeric PID.'
    Write-Output 'PASS 2m: no taskkill numeric PID invocation in process-tree cleanup'

    # 2n. Regression: Get-Process objects do not cache the native handle. Stop-GodotProcessTree
    # must open/retain $process.Handle before identity/StartTime verification and stop through
    # that same Process object (a reused PID must not be signalled instead).
    $script:fakeProcessStart = [DateTime]::UtcNow.AddMinutes(-2)
    $script:fakeRootStart = $script:fakeProcessStart.AddSeconds(-5)
    $script:fakeEvents = [Collections.Generic.List[string]]::new()
    $script:fakeStopped = $false
    $script:fakeProcess = [pscustomobject]@{ Id = 424242; HasExited = $false }
    Add-Member -InputObject $script:fakeProcess -MemberType ScriptProperty -Name Handle -Value { $script:fakeEvents.Add('handle'); return [IntPtr]1 }
    Add-Member -InputObject $script:fakeProcess -MemberType ScriptProperty -Name StartTime -Value { $script:fakeEvents.Add('starttime'); return $script:fakeProcessStart }
    function Get-Process {
        [CmdletBinding()]
        param([int]$Id, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
        if ($Id -eq 424242 -and -not $script:fakeStopped) { return $script:fakeProcess }
        return $null
    }
    function Get-CimInstance {
        [CmdletBinding()]
        param([string]$ClassName, $Property, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
        return @([pscustomobject]@{ ProcessId = 424242; ParentProcessId = 987654; CreationDate = $script:fakeProcessStart })
    }
    function Stop-Process {
        [CmdletBinding()]
        param($InputObject, [switch]$Force, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
        $script:fakeEvents.Add('stop')
        if ($null -ne $InputObject -and $InputObject.Id -eq 424242) { $script:fakeStopped = $true }
    }
    $fakeStoppedResult = $false
    $events = @()
    try {
        $fakeStoppedResult = Stop-GodotProcessTree -RootId 987654 -TimeoutMilliseconds 2000 -RootStartTime $script:fakeRootStart
    } finally {
        Remove-Item -Path 'Function:\Get-Process' -ErrorAction SilentlyContinue
        Remove-Item -Path 'Function:\Get-CimInstance' -ErrorAction SilentlyContinue
        Remove-Item -Path 'Function:\Stop-Process' -ErrorAction SilentlyContinue
        $events = @($script:fakeEvents.ToArray())
    }
    $handleIndex = [Array]::IndexOf($events, 'handle')
    $startIndex = [Array]::IndexOf($events, 'starttime')
    $stopIndex = [Array]::IndexOf($events, 'stop')
    Remove-Variable -Name fakeProcessStart, fakeRootStart, fakeEvents, fakeStopped, fakeProcess -Scope Script -ErrorAction SilentlyContinue
    Assert-Import ($fakeStoppedResult) 'Stop-GodotProcessTree must stop the verified child through the mocked handle path.'
    Assert-Import ($handleIndex -ge 0 -and $startIndex -gt $handleIndex -and $stopIndex -gt $startIndex) ("Process handle must be opened before identity/StartTime verification and stop; events: " + ($events -join ','))
    Write-Output 'PASS 2n: process handle retained before identity verification and stop'

    # 2o. Negative: .Handle can return $null or IntPtr.Zero without throwing (protected process).
    # A still-present process whose handle cannot be opened must make cleanup unverified (false)
    # and must not reach StartTime verification or Stop-Process.
    foreach ($badHandle in @($null, [IntPtr]::Zero)) {
        $script:fakeProcessStart = [DateTime]::UtcNow.AddMinutes(-2)
        $script:fakeRootStart = $script:fakeProcessStart.AddSeconds(-5)
        $script:fakeEvents = [Collections.Generic.List[string]]::new()
        $script:fakeHandleReturn = $badHandle
        $script:fakeProcess = [pscustomobject]@{ Id = 424243; HasExited = $false }
        Add-Member -InputObject $script:fakeProcess -MemberType ScriptProperty -Name Handle -Value { $script:fakeEvents.Add('handle'); return $script:fakeHandleReturn }
        Add-Member -InputObject $script:fakeProcess -MemberType ScriptProperty -Name StartTime -Value { $script:fakeEvents.Add('starttime'); return $script:fakeProcessStart }
        function Get-Process {
            [CmdletBinding()]
            param([int]$Id, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
            if ($Id -eq 424243) { return $script:fakeProcess }
            return $null
        }
        function Get-CimInstance {
            [CmdletBinding()]
            param([string]$ClassName, $Property, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
            return @([pscustomobject]@{ ProcessId = 424243; ParentProcessId = 987654; CreationDate = $script:fakeProcessStart })
        }
        function Stop-Process {
            [CmdletBinding()]
            param($InputObject, [switch]$Force, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
            $script:fakeEvents.Add('stop')
        }
        $rootResult = $true
        $childResult = $true
        $events = @()
        $previousWarning = $WarningPreference
        $WarningPreference = 'SilentlyContinue'
        try {
            $rootResult = Stop-GodotProcessTree -RootId 424243 -TimeoutMilliseconds 2000 -RootStartTime $script:fakeProcessStart
            $childResult = Stop-GodotProcessTree -RootId 987654 -TimeoutMilliseconds 2000 -RootStartTime $script:fakeRootStart
        } finally {
            $WarningPreference = $previousWarning
            Remove-Item -Path 'Function:\Get-Process' -ErrorAction SilentlyContinue
            Remove-Item -Path 'Function:\Get-CimInstance' -ErrorAction SilentlyContinue
            Remove-Item -Path 'Function:\Stop-Process' -ErrorAction SilentlyContinue
            $events = @($script:fakeEvents.ToArray())
        }
        $handleCount = @($events | Where-Object { $_ -eq 'handle' }).Count
        $startCount = @($events | Where-Object { $_ -eq 'starttime' }).Count
        $stopCount = @($events | Where-Object { $_ -eq 'stop' }).Count
        Remove-Variable -Name fakeProcessStart, fakeRootStart, fakeEvents, fakeHandleReturn, fakeProcess -Scope Script -ErrorAction SilentlyContinue
        Assert-Import (-not $rootResult -and -not $childResult) 'A still-present process without a non-zero handle must leave cleanup unverified (false), not cleaned up.'
        Assert-Import ($handleCount -ge 2 -and $startCount -eq 0 -and $stopCount -eq 0) ("Null/zero handle must short-circuit before StartTime and Stop-Process; events: " + ($events -join ','))
    }
    Write-Output 'PASS 2o: null/zero process handle makes cleanup unverified and never reaches stop'

    # 2p. Regression: a live root without a usable handle must not skip the job termination or the
    # cleanup of independently verified descendants; the result stays unverified and the root is
    # never signalled. The child scope drops the mocks and keeps the real Stop-GodotJob.
    $gapResult = & {
        $rootStart = [DateTime]::UtcNow.AddMinutes(-2)
        $events = [Collections.Generic.List[string]]::new()
        $fakes = @{}
        foreach ($id in 424244, 424245, 424246) {
            $handle = if ($id -eq 424244) { [IntPtr]::Zero } else { [IntPtr]1 }
            $fakes[$id] = [pscustomobject]@{ Id = $id; HasExited = $false; Handle = $handle; StartTime = $rootStart.AddSeconds($id - 424244) }
        }
        function Get-Process {
            [CmdletBinding()]
            param([int]$Id)
            return $fakes[$Id]
        }
        function Get-CimInstance {
            [CmdletBinding()]
            param([string]$ClassName, $Property)
            return @(
                [pscustomobject]@{ ProcessId = 424244; ParentProcessId = 0; CreationDate = $rootStart },
                [pscustomobject]@{ ProcessId = 424245; ParentProcessId = 424244; CreationDate = $fakes[424245].StartTime }
            )
        }
        function Stop-Process {
            [CmdletBinding()]
            param($InputObject, [switch]$Force)
            $events.Add('stop:' + $InputObject.Id)
            $fakes.Remove([int]$InputObject.Id)
        }
        function Stop-GodotJob([IntPtr]$Job) { $events.Add('job') }
        # 424246 is a tracked descendant whose parent is already gone.
        $known = @{ '424246' = [pscustomobject]@{ Id = 424246; ParentId = 1; StartTime = $fakes[424246].StartTime; Tracked = $true } }
        $WarningPreference = 'SilentlyContinue'
        $stopped = Stop-GodotProcessTree -RootId 424244 -TimeoutMilliseconds 2000 -RootStartTime $rootStart -JobHandle ([IntPtr]1) -TrackedEntries $known
        return [pscustomobject]@{ Stopped = $stopped; Events = (@($events | Sort-Object) -join ',') }
    }
    Assert-Import (-not $gapResult.Stopped) 'An unopened root must keep the tree stop unverified (false).'
    Assert-Import ($gapResult.Events -eq 'job,stop:424245,stop:424246') ('An unopened root must still terminate the job and stop only verified descendants; events: ' + $gapResult.Events)
    Write-Output 'PASS 2p: unopened root still cleans up the job and verified descendants'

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

    $keptSource = Join-Path $fresh.Root 'assets/raw.png'
    $keptImport = $keptSource + '.import'
    [IO.File]::WriteAllLines($keptImport, @('[remap]', 'importer="keep"'))
    Assert-Import (@(Get-MissingImportCache @($keptImport) $fresh.Root).Count -eq 1) 'Keep File still requires its original source.'
    [IO.File]::WriteAllText($keptSource, 'raw image')
    Assert-Import (@(Get-MissingImportCache @($keptImport) $fresh.Root).Count -eq 0) 'Keep File does not create an import-cache entry.'

    # 6. Missing .uid / .import metadata is reported before any engine work.
    $metadataRoot = Join-Path $tempRoot 'metadata'
    New-Item -ItemType Directory -Path (Join-Path $metadataRoot 'scripts') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $metadataRoot 'assets') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $metadataRoot 'scripts\main.gd'), 'extends Node')
    [IO.File]::WriteAllText((Join-Path $metadataRoot 'assets\pic.png'), 'png')
    [IO.File]::WriteAllText((Join-Path $metadataRoot 'assets/photo.jpg'), 'jpg')
    $metadataScan = Get-GodotProjectScan $metadataRoot
    Assert-Import ($metadataScan.MissingMetadata -contains 'scripts/main.gd.uid' -and $metadataScan.MissingMetadata -contains 'assets/pic.png.import') 'Missing .uid / .import metadata was not reported.'
    Assert-Import ($metadataScan.MissingMetadata -contains 'assets/photo.jpg.import') 'Missing JPG import metadata was not reported.'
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
