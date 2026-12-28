# Offline tests for E5 preflight/provenance, ADB device locks, user:// snapshot guard,
# measurement preservation helper and the shared tracked-process launcher wrapper.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\provenance-common.ps1"
. "$PSScriptRoot\adb-lock-common.ps1"
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'tests\godot-import.ps1')
$script:checks = 0
$script:failed = $false
function Assert-E5([bool]$Condition, [string]$Message) {
    $script:checks++
    if (-not $Condition) { throw $Message }
}
function Resolve-TestDotSourcePath([string]$ExpressionText, [string]$ScriptPath) {
    $scriptDir = Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath))
    $text = $ExpressionText.Trim()
    while ($text.StartsWith('(') -and $text.EndsWith(')')) { $text = $text.Substring(1, $text.Length - 2).Trim() }
    $joinMatch = [regex]::Match($text, "^Join-Path\s+\(Split-Path\s+-Parent\s+\`$PSScriptRoot\)\s+['""]([^'""]+)['""]$", [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if ($joinMatch.Success) {
        $relative = $joinMatch.Groups[1].Value -replace '/', '\'
        return [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $scriptDir) $relative))
    }
    $rootMatch = [regex]::Match($text, "^['""]\`$PSScriptRoot[\\/]([^'""]+)['""]$", [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if ($rootMatch.Success) {
        $relative = $rootMatch.Groups[1].Value -replace '/', '\'
        return [IO.Path]::GetFullPath((Join-Path $scriptDir $relative))
    }
    return $null
}
function Get-ScriptFunctionsAndCalls([string]$ScriptPath) {
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tokens, [ref]$errors)
    $functions = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name } | Select-Object -Unique)
    $dotSources = [Collections.Generic.List[string]]::new()
    $dotCommands = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.InvocationOperator -eq [System.Management.Automation.Language.TokenKind]::Dot }, $true)
    foreach ($command in $dotCommands) {
        if (@($command.CommandElements).Count -lt 1) { continue }
        $resolved = Resolve-TestDotSourcePath ([string]$command.CommandElements[0].Extent.Text) $ScriptPath
        if ($resolved) { $dotSources.Add($resolved) }
    }
    $calls = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Select-Object -Unique)
    return [pscustomobject]@{
        Functions = $functions
        DotSources = @($dotSources.ToArray() | Select-Object -Unique)
        Calls = $calls
    }
}
function Get-ScriptClosureFunctions([string]$ScriptPath) {
    $available = @{}
    $visited = @{}
    $pending = [Collections.Generic.List[string]]::new()
    $pending.Add([IO.Path]::GetFullPath($ScriptPath))
    while ($pending.Count -gt 0) {
        $current = $pending[$pending.Count - 1]
        $pending.RemoveAt($pending.Count - 1)
        if ($visited.ContainsKey($current)) { continue }
        $visited[$current] = $true
        if (-not [IO.File]::Exists($current)) { continue }
        $info = Get-ScriptFunctionsAndCalls $current
        foreach ($functionName in $info.Functions) { $available[$functionName] = $true }
        foreach ($dotSource in $info.DotSources) {
            if (-not $visited.ContainsKey($dotSource)) { $pending.Add($dotSource) }
        }
    }
    return $available
}
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-e5-tools-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot | Out-Null
$previousLockToken = $env:VLACKY_ADB_LOCK_TOKEN
$trackedCleanup = [Collections.Generic.List[object]]::new()
try {
    # --- Provenance tree-change comparison (pure + real git fixture) ---
    $cleanA = [pscustomobject]@{ Commit = ('a' * 40); Dirty = $false; DiffHash = $null; Status = 'verified'; Reason = $null }
    $cleanB = [pscustomobject]@{ Commit = ('a' * 40); Dirty = $false; DiffHash = $null; Status = 'verified'; Reason = $null }
    $dirtyA = [pscustomobject]@{ Commit = ('a' * 40); Dirty = $true; DiffHash = '111111111111'; Status = 'verified'; Reason = $null }
    $dirtyB = [pscustomobject]@{ Commit = ('a' * 40); Dirty = $true; DiffHash = '222222222222'; Status = 'verified'; Reason = $null }
    $otherCommit = [pscustomobject]@{ Commit = ('b' * 40); Dirty = $false; DiffHash = $null; Status = 'verified'; Reason = $null }
    $unverified = [pscustomobject]@{ Commit = ('a' * 40); Dirty = $null; DiffHash = $null; Status = 'unverified'; Reason = 'git unavailable' }
    $cmp = Compare-SourceProvenance -Start $cleanA -End $cleanB
    Assert-E5 ($cmp.Same -and -not $cmp.Reason) 'Unchanged clean provenance must compare equal.'
    $cmp = Compare-SourceProvenance -Start $dirtyA -End $dirtyA
    Assert-E5 ($cmp.Same) 'Unchanged dirty provenance with the same DiffHash must compare equal.'
    $cmp = Compare-SourceProvenance -Start $dirtyA -End $dirtyB
    Assert-E5 (-not $cmp.Same -and $cmp.Reason -match 'tree changed during run' -and $cmp.Reason -match '111111111111' -and $cmp.Reason -match '222222222222') 'Changed DiffHash must produce a clear tree changed during run reason.'
    $cmp = Compare-SourceProvenance -Start $cleanA -End $otherCommit
    Assert-E5 (-not $cmp.Same -and $cmp.Reason -match 'tree changed during run') 'Changed HEAD must be reported as tree changed during run.'
    $cmp = Compare-SourceProvenance -Start $unverified -End $cleanA
    Assert-E5 (-not $cmp.Same -and $cmp.Reason -match 'start provenance unverified' -and $cmp.Reason -match 'git unavailable') 'Unverified start provenance must never compare equal.'
    $cmp = Compare-SourceProvenance -Start $cleanA -End $unverified
    Assert-E5 (-not $cmp.Same -and $cmp.Reason -match 'end provenance unverified') 'Unverified end provenance must never compare equal.'

    # --- Process conflict matcher (fixture processes; no real process needed) ---
    $project = Join-Path $tempRoot 'project path'
    $slashProject = $project -replace '\\', '/'
    $processes = @(
        @{ ProcessId = 100; ParentProcessId = 1; Name = 'Godot_v4.7.2-stable_win64_console.exe'; CommandLine = "--headless --path `"$project`" --script res://tests/loading_test.gd" }
        @{ ProcessId = 101; ParentProcessId = 1; Name = 'powershell.exe'; CommandLine = "powershell.exe -File `"$slashProject/tests/run.ps1`" -Profile Full" }
        @{ ProcessId = 102; ParentProcessId = 1; Name = 'powershell.exe'; CommandLine = 'powershell.exe -NoProfile -Command Start-Sleep' }
        @{ ProcessId = 103; ParentProcessId = 1; Name = 'Godot_v4.7.2-stable_win64.exe'; CommandLine = '--path C:\other\worktree --script res://tests/loading_test.gd' }
        @{ ProcessId = 104; ParentProcessId = 1; Name = 'Code.exe'; CommandLine = "code `"$project`"" }
        @{ ProcessId = 105; ParentProcessId = 1; Name = 'powershell.exe'; CommandLine = "powershell.exe -File `"$project/tools/experiment-3d.ps1`" -Benchmark" }
        @{ ProcessId = 200; ParentProcessId = 201; Name = 'powershell.exe'; CommandLine = 'current runner' }
        @{ ProcessId = 201; ParentProcessId = 1; Name = 'powershell.exe'; CommandLine = "powershell.exe -File `"$slashProject/tools/preflight.ps1`" ancestor shell" }
    )
    $conflicts = @(Find-ProjectProcessConflicts -ProjectRoot $project -Processes $processes -CurrentProcessId 200)
    $conflictIds = @($conflicts | ForEach-Object { $_.ProcessId } | Sort-Object)
    Assert-E5 (($conflictIds -join ',') -eq '100,101,105') ("Conflict matcher must find Godot, tests/run.ps1 and tool script using this repo path (got $($conflictIds -join ',')).")
    $conflicts = @(Find-ProjectProcessConflicts -ProjectRoot $project -Processes $processes -CurrentProcessId 201 -ExcludeIds @(100))
    $conflictIds = @($conflicts | ForEach-Object { $_.ProcessId } | Sort-Object)
    Assert-E5 (($conflictIds -join ',') -eq '101,105') 'ExcludeIds must remove explicitly excluded processes.'
    $scan = Get-ProjectProcessConflicts -ProjectRoot $project -Processes $processes -CurrentProcessId 200
    Assert-E5 ($scan.Verified -and @($scan.Conflicts).Count -eq 3) 'Process scan wrapper must report a verified snapshot and conflicts.'

    # --- Preflight CLI against a real local git repository + bare origin ---
    $git = (Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $gitEnv = @('-c', 'user.email=e5@example.invalid', '-c', 'user.name=E5 Test', '-c', 'commit.gpgsign=false')
    function Invoke-Git([string[]]$Arguments) {
        $previous = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            $output = & $git @Arguments 2>&1
            $code = $LASTEXITCODE
        } finally { $ErrorActionPreference = $previous }
        if ($code -ne 0) { throw "git $($Arguments -join ' ') failed: $($output -join ' ')" }
        return @($output | ForEach-Object { [string]$_ })
    }
    $bare = Join-Path $tempRoot 'remote.git'
    $seed = Join-Path $tempRoot 'seed'
    $local = Join-Path $tempRoot 'local'
    $noRemote = Join-Path $tempRoot 'noremote'
    $null = Invoke-Git @('init', '--bare', '--quiet', $bare)
    $null = Invoke-Git @('-C', $bare, 'symbolic-ref', 'HEAD', 'refs/heads/main')
    $null = Invoke-Git @('clone', '--quiet', $bare, $seed)
    [IO.File]::WriteAllText((Join-Path $seed 'file.txt'), "one`n", [Text.UTF8Encoding]::new($false))
    $null = Invoke-Git (@('-C', $seed) + $gitEnv + @('add', 'file.txt'))
    $null = Invoke-Git (@('-C', $seed) + $gitEnv + @('commit', '--quiet', '-m', 'first'))
    $null = Invoke-Git @('-C', $seed, 'push', '--quiet', 'origin', 'main')
    $firstSha = ([string](@(Invoke-Git @('-C', $seed, 'rev-parse', 'HEAD')) | Select-Object -First 1)).Trim()
    $null = Invoke-Git @('clone', '--quiet', $bare, $local)
    [IO.File]::WriteAllText((Join-Path $seed 'file.txt'), "two`n", [Text.UTF8Encoding]::new($false))
    $null = Invoke-Git (@('-C', $seed) + $gitEnv + @('commit', '--quiet', '-am', 'second'))
    $null = Invoke-Git @('-C', $seed, 'push', '--quiet', 'origin', 'main')
    $secondSha = ([string](@(Invoke-Git @('-C', $seed, 'rev-parse', 'HEAD')) | Select-Object -First 1)).Trim()
    $null = Invoke-Git @('init', '--quiet', $noRemote)
    [IO.File]::WriteAllText((Join-Path $noRemote 'file.txt'), "one`n", [Text.UTF8Encoding]::new($false))
    $null = Invoke-Git (@('-C', $noRemote) + $gitEnv + @('add', 'file.txt'))
    $null = Invoke-Git (@('-C', $noRemote) + $gitEnv + @('commit', '--quiet', '-m', 'first'))

    $preflight = Join-Path $PSScriptRoot 'preflight.ps1'
    function Invoke-Preflight([hashtable]$Parameters) {
        $lines = @(& $preflight @Parameters 2>&1 | ForEach-Object { "$_" })
        return [pscustomobject]@{ Code = $LASTEXITCODE; Text = ($lines -join "`n") }
    }
    $result = Invoke-Preflight @{ ProjectRoot = $local; ExpectedCommit = $firstSha; ExpectedOriginMain = $secondSha }
    Assert-E5 ($result.Code -eq 0 -and $result.Text -match "\[PASS\] head: head matches $firstSha" -and $result.Text -match "\[PASS\] origin-main: origin/main matches $secondSha" -and $result.Text -match '\[PASS\] worktree: clean') ("Preflight must fetch and pass matching HEAD/origin/main: $($result.Text)")
    $result = Invoke-Preflight @{ ProjectRoot = $local; ExpectedCommit = $firstSha; ExpectedOriginMain = $firstSha }
    Assert-E5 ($result.Code -eq 1 -and $result.Text -match '\[FAIL\] origin-main: origin/main mismatch') 'Preflight must fail when expected origin/main differs from fetched origin/main.'
    $result = Invoke-Preflight @{ ProjectRoot = $local; ExpectedCommit = ('0' * 40); NoFetch = $true }
    Assert-E5 ($result.Code -eq 1 -and $result.Text -match '\[FAIL\] head: head mismatch') 'Preflight must fail on expected HEAD mismatch.'
    $dirtyFile = Join-Path $local 'dirty.txt'
    [IO.File]::WriteAllText($dirtyFile, 'dirty', [Text.Encoding]::ASCII)
    try {
        $result = Invoke-Preflight @{ ProjectRoot = $local; NoFetch = $true }
        Assert-E5 ($result.Code -eq 0 -and $result.Text -match '\[WARN\] worktree: dirty tree') 'Preflight must warn about a dirty tree without failing.'
    } finally { Remove-Item -LiteralPath $dirtyFile -Force -ErrorAction SilentlyContinue }
    $result = Invoke-Preflight @{ ProjectRoot = $noRemote; ExpectedOriginMain = $firstSha }
    Assert-E5 ($result.Code -eq 1 -and $result.Text -match '\[FAIL\] origin-main: fetch failed') 'Preflight must fail clearly when origin fetch fails and an expected origin/main was supplied.'

    $startProvenance = Get-SourceProvenance -ProjectRoot $local
    Assert-E5 ($startProvenance.Status -eq 'verified' -and -not $startProvenance.Dirty) 'Clean git fixture must start verified.'
    $afterClean = Get-SourceProvenanceAfterRun -Start $startProvenance -ProjectRoot $local
    Assert-E5 ($afterClean.Status -eq 'verified') 'Clean unchanged git fixture must remain verified.'
    [IO.File]::WriteAllText($dirtyFile, 'changed during run', [Text.Encoding]::ASCII)
    try {
        $afterDirty = Get-SourceProvenanceAfterRun -Start $startProvenance -ProjectRoot $local
        Assert-E5 ($afterDirty.Status -eq 'unverified' -and $afterDirty.Reason -match 'tree changed during run' -and $afterDirty.Reason -match 'dirty True') 'A file created during a run must turn provenance unverified with tree changed during run.'
    } finally { Remove-Item -LiteralPath $dirtyFile -Force -ErrorAction SilentlyContinue }

    # --- Static load-closure check for lock/provenance helpers (P1-a) ---
    $sharedTargets = @{}
    foreach ($sharedFile in @('adb-lock-common.ps1', 'provenance-common.ps1')) {
        $sharedPath = Join-Path $PSScriptRoot $sharedFile
        $sharedInfo = Get-ScriptFunctionsAndCalls $sharedPath
        foreach ($functionName in $sharedInfo.Functions) { $sharedTargets[$functionName] = $sharedFile }
    }
    $closureViolations = @()
    foreach ($toolScript in @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.ps1' -File)) {
        $toolInfo = Get-ScriptFunctionsAndCalls $toolScript.FullName
        $available = Get-ScriptClosureFunctions $toolScript.FullName
        $calledTargets = @($toolInfo.Calls | Where-Object { $sharedTargets.ContainsKey($_) } | Select-Object -Unique)
        foreach ($called in $calledTargets) {
            if (-not $available.ContainsKey($called)) {
                $closureViolations += "$($toolScript.Name) calls $called ($($sharedTargets[$called])) without loading it via dot-source closure"
            }
        }
    }
    Assert-E5 ($closureViolations.Count -eq 0) ("Standalone tools must load lock/provenance helpers they call: " + ($closureViolations -join '; '))
    $syntheticDir = Join-Path $tempRoot 'synthetic-tools'
    New-Item -ItemType Directory -Path $syntheticDir | Out-Null
    $syntheticMissing = Join-Path $syntheticDir 'missing-lock-helper.ps1'
    [IO.File]::WriteAllText($syntheticMissing, "Enter-AdbDeviceLock -Serial 'x'`n", [Text.UTF8Encoding]::new($false))
    $syntheticInfo = Get-ScriptFunctionsAndCalls $syntheticMissing
    $syntheticAvailable = Get-ScriptClosureFunctions $syntheticMissing
    $syntheticCalls = @($syntheticInfo.Calls | Where-Object { $sharedTargets.ContainsKey($_) } | Select-Object -Unique)
    $syntheticViolations = @($syntheticCalls | Where-Object { -not $syntheticAvailable.ContainsKey($_) })
    Assert-E5 ($syntheticViolations -contains 'Enter-AdbDeviceLock') 'Static load-closure checker must flag a script calling a lock helper without loading it.'

    # --- ADB device lock logic ---
    $lockRoot = Join-Path $tempRoot 'temp-locks'
    New-Item -ItemType Directory -Path $lockRoot | Out-Null
    $lock = Enter-AdbDeviceLock -Serial 'emulator-5554' -TempRoot $lockRoot
    Assert-E5 ((Test-Path -LiteralPath (Join-Path $lockRoot 'vlacky-adb-lock-emulator-5554')) -and -not $lock.Reentrant -and $env:VLACKY_ADB_LOCK_TOKEN -eq $lock.Token) 'Enter-AdbDeviceLock must create the per-serial lock file and expose the token.'
    $reentrant = Enter-AdbDeviceLock -Serial 'emulator-5554' -TempRoot $lockRoot -InheritedToken $lock.Token
    Assert-E5 ($reentrant.Reentrant -and $reentrant.Token -eq $lock.Token) 'A child process with the inherited token must re-enter the same device lock.'
    Exit-AdbDeviceLock $reentrant
    Assert-E5 (Test-Path -LiteralPath $lock.Path) 'Releasing a re-entrant lock must leave the owner lock in place.'
    Exit-AdbDeviceLock $lock
    Assert-E5 (-not (Test-Path -LiteralPath $lock.Path) -and -not $env:VLACKY_ADB_LOCK_TOKEN) 'Owner release must remove the lock file and token env variable.'
    # Release on error path.
    try {
        $held = Enter-AdbDeviceLock -Serial 'serial-error' -TempRoot $lockRoot
        throw 'simulated measurement failure'
    } catch {
        Assert-E5 ($_.Exception.Message -eq 'simulated measurement failure') 'The simulated error must propagate.'
    } finally {
        Exit-AdbDeviceLock $held
    }
    Assert-E5 (-not (Test-Path -LiteralPath $held.Path)) 'A lock acquired in try/finally must be released when the action throws.'
    # Held by a live unrelated process.
    $sleeper = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-Command', 'Start-Sleep -Seconds 30') -WindowStyle Hidden -PassThru
    $null = $sleeper.Handle
    try {
        $sleeperStart = $sleeper.StartTime.ToUniversalTime().ToString('o', [Globalization.CultureInfo]::InvariantCulture)
        $heldPath = Get-AdbLockPath -Serial 'busy-device' -TempRoot $lockRoot
        [IO.File]::WriteAllText($heldPath, ([ordered]@{ serial = 'busy-device'; pid = $sleeper.Id; start_time = $sleeperStart; token = 'other-owner'; created_at = '2026-01-01T00:00:00Z' } | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
        $rejected = $false
        try { $null = Enter-AdbDeviceLock -Serial 'busy-device' -TempRoot $lockRoot } catch { $rejected = $_.Exception.Message -match 'locked for measurement' -and $_.Exception.Message -match "PID $($sleeper.Id)" }
        Assert-E5 ($rejected -and (Test-Path -LiteralPath $heldPath)) 'A live held lock must reject a second measurement with PID and device in the message.'
        # Stale by start-time mismatch (same live PID, wrong start time) must be reclaimed.
        [IO.File]::WriteAllText($heldPath, ([ordered]@{ serial = 'busy-device'; pid = $sleeper.Id; start_time = $sleeper.StartTime.ToUniversalTime().AddSeconds(-30).ToString('o', [Globalization.CultureInfo]::InvariantCulture); token = 'old-owner'; created_at = '2026-01-01T00:00:00Z' } | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
        $reclaimedLock = Enter-AdbDeviceLock -Serial 'busy-device' -TempRoot $lockRoot
        Assert-E5 ($reclaimedLock.Reclaimed -match 'stale lock' -and -not $reclaimedLock.Reentrant) 'A lock with a mismatched start time for a live PID must be treated as stale.'
        Exit-AdbDeviceLock $reclaimedLock
    } finally {
        if ($null -ne $sleeper -and -not $sleeper.HasExited) { Stop-Process -Id $sleeper.Id -Force -ErrorAction SilentlyContinue }
    }
    # Stale by dead PID.
    $deadPath = Get-AdbLockPath -Serial 'dead-device' -TempRoot $lockRoot
    [IO.File]::WriteAllText($deadPath, ([ordered]@{ serial = 'dead-device'; pid = 999999; start_time = '2026-01-01T00:00:00.0000000Z'; token = 'dead'; created_at = '2026-01-01T00:00:00Z' } | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
    $deadLock = Enter-AdbDeviceLock -Serial 'dead-device' -TempRoot $lockRoot
    Assert-E5 ($deadLock.Reclaimed -match 'stale lock' -and -not $deadLock.Reentrant) 'A lock whose PID is dead must be treated as stale and reclaimed.'
    Exit-AdbDeviceLock $deadLock
    $colonPath = Get-AdbLockPath -Serial '192.168.1.5:5555' -TempRoot $lockRoot
    Assert-E5 ((Split-Path -Leaf $colonPath) -eq 'vlacky-adb-lock-192.168.1.5_5555') 'Lock filename must sanitize invalid Windows filename characters in the serial.'
    # Cross-session coordination: an exclusively held guard file handle (FileShare.None) blocks
    # acquire/takeover without creating the lock record; releasing it allows acquisition.
    $guardSerial = 'guard-blocked'
    $guardLockPath = Get-AdbLockPath -Serial $guardSerial -TempRoot $lockRoot
    $guardFilePath = Get-AdbLockGuardPath $guardLockPath
    $heldGuard = [IO.File]::Open($guardFilePath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try {
        $guardRejected = $false
        try { $null = Enter-AdbDeviceLock -Serial $guardSerial -TempRoot $lockRoot -CoordinationTimeoutMilliseconds 200 } catch { $guardRejected = $_.Exception.Message -match 'Timed out waiting for ADB lock coordination' }
        Assert-E5 ($guardRejected -and -not (Test-Path -LiteralPath $guardLockPath)) 'An exclusive guard handle held outside this process must block lock acquisition without publishing a record.'
    } finally { $heldGuard.Dispose() }
    $guardAfter = Enter-AdbDeviceLock -Serial $guardSerial -TempRoot $lockRoot -CoordinationTimeoutMilliseconds 1000
    Assert-E5 (-not $guardAfter.Reentrant) 'Releasing the exclusive guard handle must allow lock acquisition.'
    Exit-AdbDeviceLock $guardAfter
    # Two real concurrent processes: explicit ready/result/release signalling (no fixed sleeps).
    $contenderScript = Join-Path $tempRoot 'lock-contender.ps1'
    $contenderLines = @(
        'param([string]$LockModule, [string]$Serial, [string]$TempRoot, [string]$Ready, [string]$Gate, [string]$Result, [string]$Release, [string]$Done)',
        '. $LockModule',
        'Remove-Item Env:\VLACKY_ADB_LOCK_TOKEN -ErrorAction SilentlyContinue',
        'function Write-AtomicFile([string]$Path, [string]$Text) {',
        '    $temp = "$Path.$PID.tmp"',
        '    [IO.File]::WriteAllText($temp, $Text, [Text.UTF8Encoding]::new($false))',
        '    [IO.File]::Move($temp, $Path)',
        '}',
        'Write-AtomicFile $Ready "ready"',
        'while (-not (Test-Path -LiteralPath $Gate)) { Start-Sleep -Milliseconds 10 }',
        'try {',
        '    $lock = Enter-AdbDeviceLock -Serial $Serial -TempRoot $TempRoot',
        '    Write-AtomicFile $Result ("OK|" + $lock.Token + "|" + [string]$lock.Reclaimed)',
        '    while (-not (Test-Path -LiteralPath $Release)) { Start-Sleep -Milliseconds 10 }',
        '    Exit-AdbDeviceLock $lock',
        '} catch {',
        '    Write-AtomicFile $Result ("LOCKED|" + $_.Exception.Message)',
        '} finally {',
        '    Write-AtomicFile $Done "done"',
        '}'
    )
    [IO.File]::WriteAllText($contenderScript, ($contenderLines -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
    function Wait-ForFiles([string[]]$Paths, [DateTime]$Deadline, [string]$What) {
        while ([DateTime]::UtcNow -lt $Deadline) {
            $missing = @($Paths | Where-Object { -not (Test-Path -LiteralPath $_) })
            if ($missing.Count -eq 0) { return }
            Start-Sleep -Milliseconds 20
        }
        throw "Timed out waiting for $What."
    }
    function Write-AtomicMarker([string]$Path, [string]$Text) {
        $temp = "$Path.$PID.tmp"
        [IO.File]::WriteAllText($temp, $Text, [Text.Encoding]::ASCII)
        [IO.File]::Move($temp, $Path)
    }
    function Invoke-TwoLockContenders([string]$SerialName, [string]$Tag) {
        $gate = Join-Path $tempRoot "lock-gate-$Tag"
        $release = Join-Path $tempRoot "lock-release-$Tag"
        $readyFiles = @((Join-Path $tempRoot "lock-ready-$Tag-1"), (Join-Path $tempRoot "lock-ready-$Tag-2"))
        $results = @((Join-Path $tempRoot "lock-result-$Tag-1"), (Join-Path $tempRoot "lock-result-$Tag-2"))
        $doneFiles = @((Join-Path $tempRoot "lock-done-$Tag-1"), (Join-Path $tempRoot "lock-done-$Tag-2"))
        $processes = @()
        try {
            for ($index = 0; $index -lt 2; $index++) {
                $processArguments = @(
                    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $contenderScript),
                    '-LockModule', ('"{0}"' -f (Join-Path $PSScriptRoot 'adb-lock-common.ps1')),
                    '-Serial', ('"{0}"' -f $SerialName),
                    '-TempRoot', ('"{0}"' -f $lockRoot),
                    '-Ready', ('"{0}"' -f $readyFiles[$index]),
                    '-Gate', ('"{0}"' -f $gate),
                    '-Result', ('"{0}"' -f $results[$index]),
                    '-Release', ('"{0}"' -f $release),
                    '-Done', ('"{0}"' -f $doneFiles[$index])
                )
                $processes += Start-Process -FilePath 'powershell.exe' -ArgumentList $processArguments -WindowStyle Hidden -PassThru
            }
            Wait-ForFiles $readyFiles ([DateTime]::UtcNow.AddSeconds(15)) "contenders ready ($Tag)"
            Write-AtomicMarker $gate 'go'
            Wait-ForFiles $results ([DateTime]::UtcNow.AddSeconds(15)) "contender results ($Tag)"
            $outcomes = @($results | ForEach-Object { [IO.File]::ReadAllText($_, [Text.Encoding]::UTF8) })
            $lockPath = Get-AdbLockPath -Serial $SerialName -TempRoot $lockRoot
            if (-not (Test-Path -LiteralPath $lockPath -PathType Leaf)) { throw "Winning contender did not hold the lock record while release was pending ($Tag)." }
            Write-AtomicMarker $release 'release'
            Wait-ForFiles $doneFiles ([DateTime]::UtcNow.AddSeconds(15)) "contender completion ($Tag)"
            $deadline = [DateTime]::UtcNow.AddSeconds(15)
            while ([DateTime]::UtcNow -lt $deadline) {
                $allExited = $true
                foreach ($process in $processes) { if (-not $process.HasExited) { $allExited = $false } }
                if ($allExited) { break }
                Start-Sleep -Milliseconds 20
            }
            foreach ($process in $processes) {
                if (-not $process.HasExited) { throw "A lock contender did not exit after release ($Tag)." }
            }
            return $outcomes
        } finally {
            foreach ($process in $processes) {
                try { if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue } } catch { }
                try { $process.Dispose() } catch { }
            }
        }
    }
    $freshOutcomes = @(Invoke-TwoLockContenders 'concurrent-fresh' 'fresh')
    $freshOk = @($freshOutcomes | Where-Object { $_ -like 'OK|*' }).Count
    $freshLocked = @($freshOutcomes | Where-Object { $_ -like 'LOCKED|*locked for measurement*' }).Count
    Assert-E5 ($freshOk -eq 1 -and $freshLocked -eq 1) ("Exactly one of two simultaneous contenders must acquire a fresh ADB lock; outcomes: " + ($freshOutcomes -join ' || '))
    Assert-E5 (-not (Test-Path -LiteralPath (Get-AdbLockPath -Serial 'concurrent-fresh' -TempRoot $lockRoot))) 'The winning contender must remove the lock file on release.'
    $staleContendPath = Get-AdbLockPath -Serial 'concurrent-stale' -TempRoot $lockRoot
    [IO.File]::WriteAllText($staleContendPath, ([ordered]@{ serial = 'concurrent-stale'; pid = 999999; start_time = '2026-01-01T00:00:00.0000000Z'; token = 'stale-contender'; created_at = '2026-01-01T00:00:00Z' } | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
    $staleOutcomes = @(Invoke-TwoLockContenders 'concurrent-stale' 'stale')
    $staleOk = @($staleOutcomes | Where-Object { $_ -like 'OK|*|stale lock*' }).Count
    $staleLocked = @($staleOutcomes | Where-Object { $_ -like 'LOCKED|*locked for measurement*' }).Count
    Assert-E5 ($staleOk -eq 1 -and $staleLocked -eq 1) ("Exactly one of two simultaneous contenders must reclaim a stale ADB lock; outcomes: " + ($staleOutcomes -join ' || '))
    Assert-E5 (-not (Test-Path -LiteralPath $staleContendPath)) 'Stale takeover winner must remove the lock file on release.'

    # --- user:// world snapshot guard ---
    $worldPath = Join-Path $tempRoot 'user-world.json'
    $beforeAbsent = Get-UserWorldState -Path $worldPath
    $cmp = Compare-UserWorldState -Before $beforeAbsent -After (Get-UserWorldState -Path $worldPath)
    Assert-E5 (-not $cmp.Changed -and $cmp.Detail -match 'absent') 'Absent world.json before and after must be unchanged.'
    [IO.File]::WriteAllText($worldPath, '{"version":43,"name":"before"}', [Text.UTF8Encoding]::new($false))
    $before = Get-UserWorldState -Path $worldPath
    $cmp = Compare-UserWorldState -Before $before -After (Get-UserWorldState -Path $worldPath)
    Assert-E5 ($before.Exists -and $before.Sha256 -match '^[0-9a-f]{64}$' -and -not $cmp.Changed) 'Unmodified world.json must hash and compare unchanged.'
    [IO.File]::WriteAllText($worldPath, '{"version":43,"name":"after"}', [Text.UTF8Encoding]::new($false))
    $cmp = Compare-UserWorldState -Before $before -After (Get-UserWorldState -Path $worldPath)
    Assert-E5 ($cmp.Changed -and $cmp.Detail -match 'content changed') 'Modified world.json must be detected as changed.'
    Remove-Item -LiteralPath $worldPath -Force
    $cmp = Compare-UserWorldState -Before $before -After (Get-UserWorldState -Path $worldPath)
    Assert-E5 ($cmp.Changed -and $cmp.Detail -match 'existence changed') 'Deleted world.json must be detected as changed.'
    $fakeProject = Join-Path $tempRoot 'uservworld-project'
    New-Item -ItemType Directory -Path $fakeProject | Out-Null
    [IO.File]::WriteAllText((Join-Path $fakeProject 'project.godot'), "config_version=5`n[application]`nconfig/name=`"E5Fixture`"`n", [Text.UTF8Encoding]::new($true))
    $resolvedWorld = Get-ProjectUserWorldPath -ProjectRoot $fakeProject
    Assert-E5 ($resolvedWorld -and (Split-Path -Leaf $resolvedWorld) -eq 'world.json' -and $resolvedWorld -match 'Godot[\\/]app_userdata[\\/]E5Fixture[\\/]world\.json$') 'Project user:// world path must resolve from config/name.'

    # --- development user:// separation (.editor override in project.godot) ---
    $devFixtureProject = Join-Path $tempRoot 'devworld-project'
    New-Item -ItemType Directory -Path $devFixtureProject | Out-Null
    [IO.File]::WriteAllText((Join-Path $devFixtureProject 'project.godot'), "config_version=5`n[application]`nconfig/name=`"E5Fixture`"`nconfig/use_custom_user_dir=false`nconfig/custom_user_dir_name=`"E5Fixture`"`nconfig/use_custom_user_dir.editor=true`nconfig/custom_user_dir_name.editor=`"E5Fixture-dev`"`n", [Text.UTF8Encoding]::new($true))
    Assert-E5 (-not (Get-ProjectDevUserWorldPath -ProjectRoot $fakeProject)) 'A project without the .editor override must have no development user world path.'
    $resolvedDevWorld = Get-ProjectDevUserWorldPath -ProjectRoot $devFixtureProject
    Assert-E5 ($resolvedDevWorld -and (Split-Path -Leaf $resolvedDevWorld) -eq 'world.json' -and $resolvedDevWorld -match 'E5Fixture-dev[\\/]world\.json$' -and $resolvedDevWorld -notmatch 'app_userdata') 'Development user world path must sit directly under %APPDATA% in the .editor custom dir.'
    Assert-E5 ((Get-ProjectUserWorldPath -ProjectRoot $devFixtureProject) -match 'Godot[\\/]app_userdata[\\/]E5Fixture[\\/]world\.json$') 'Release user world path must stay the config/name default even when a .editor override exists.'
    $repoProjectRoot = Split-Path -Parent $PSScriptRoot
    $repoProjectText = [IO.File]::ReadAllText((Join-Path $repoProjectRoot 'project.godot'), [Text.Encoding]::UTF8)
    Assert-E5 ($repoProjectText -match '(?m)^config/use_custom_user_dir=false') 'Release default must stay use_custom_user_dir=false (today''s path without any development marker).'
    Assert-E5 ($repoProjectText -notmatch '(?m)^config/use_custom_user_dir=true') 'Base config/use_custom_user_dir must never be true; development opts in via .editor only.'
    Assert-E5 ($repoProjectText -match '(?m)^config/use_custom_user_dir\.editor=true') 'Development override config/use_custom_user_dir.editor=true is required.'
    Assert-E5 ($repoProjectText.Contains('config/custom_user_dir_name.editor="Vláčky-dev"')) 'Development custom user dir name must be Vláčky-dev.'
    $repoReleaseWorld = Get-ProjectUserWorldPath -ProjectRoot $repoProjectRoot
    Assert-E5 ($repoReleaseWorld -and $repoReleaseWorld -match 'Godot[\\/]app_userdata[\\/]Vláčky[\\/]world\.json$') 'Installed game world path must remain %APPDATA%\Godot\app_userdata\Vláčky\world.json.'
    $repoDevWorld = Get-ProjectDevUserWorldPath -ProjectRoot $repoProjectRoot
    Assert-E5 ($repoDevWorld -and $repoDevWorld -match '[\\/]Vláčky-dev[\\/]world\.json$' -and $repoDevWorld -ne $repoReleaseWorld) 'Development world path must be the separate Vláčky-dev dir.'

    # --- measurement preservation helper ---
    $preserve = Join-Path $PSScriptRoot 'preserve-measurement.ps1'
    $repoFixture = Join-Path $tempRoot 'repo-fixture'
    $sourceDir = Join-Path $tempRoot 'run-source'
    New-Item -ItemType Directory -Path (Join-Path $repoFixture 'work') -Force | Out-Null
    New-Item -ItemType Directory -Path $sourceDir -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $sourceDir 'results.json'), '{"Checks":123}', [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $sourceDir 'provenance.json'), '{"Status":"verified"}', [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $sourceDir 'huge.log'), 'log', [Text.Encoding]::ASCII)
    $destination = Join-Path $repoFixture 'work\e5-results'
    $null = & $preserve -Source $sourceDir -Destination $destination -RepositoryRoot $repoFixture
    Assert-E5 ((Test-Path -LiteralPath (Join-Path $destination 'results.json')) -and (Test-Path -LiteralPath (Join-Path $destination 'provenance.json')) -and -not (Test-Path -LiteralPath (Join-Path $destination 'huge.log'))) 'Preserve helper must copy top-level result JSON/provenance only into work/.'
    Assert-E5 ((Get-FileHash -LiteralPath (Join-Path $destination 'results.json')).Hash -eq (Get-FileHash -LiteralPath (Join-Path $sourceDir 'results.json')).Hash) 'Preserved results.json must be byte-identical.'
    $duplicateError = ''
    try { $null = & $preserve -Source $sourceDir -Destination $destination -RepositoryRoot $repoFixture } catch { $duplicateError = $_.Exception.Message }
    Assert-E5 (-not $duplicateError) 'Re-preserving identical files into work/ must be idempotent.'
    [IO.File]::WriteAllText((Join-Path $sourceDir 'results.json'), '{"Checks":124}', [Text.UTF8Encoding]::new($false))
    $conflictError = ''
    try { $null = & $preserve -Source $sourceDir -Destination $destination -RepositoryRoot $repoFixture } catch { $conflictError = $_.Exception.Message }
    Assert-E5 ($conflictError -match 'different results\.json') 'Preserving changed results over an existing work/ copy must refuse a silent overwrite.'
    $privateDir = Join-Path $tempRoot 'run-private'
    New-Item -ItemType Directory -Path $privateDir -Force | Out-Null
    $privateText = '{"serial":  "ABC123","device":"ABC123","apk":"C:\\Users\\someone\\AppData\\A.apk","log":"D:/Users/some one/x.log","note":"Users"}'
    [IO.File]::WriteAllText((Join-Path $privateDir 'identity.json'), $privateText, [Text.UTF8Encoding]::new($false))
    $privateDestination = Join-Path $repoFixture 'work\e5-private'
    foreach ($pass in 1..2) { $null = & $preserve -Source $privateDir -Destination $privateDestination -RepositoryRoot $repoFixture }
    $preserved = [IO.File]::ReadAllText((Join-Path $privateDestination 'identity.json'))
    Assert-E5 ($preserved -ceq '{"serial":  "redacted","device":"redacted","apk":"%USERPROFILE%\\AppData\\A.apk","log":"%USERPROFILE%/x.log","note":"Users"}') "Preserved JSON must not contain user paths or device serials: $preserved"
    Assert-E5 ([IO.File]::ReadAllText((Join-Path $privateDir 'identity.json')) -ceq $privateText) 'Preserve helper must not change the source.'
    $outsideError = ''
    try { $null = & $preserve -Source $sourceDir -Destination (Join-Path $tempRoot 'outside') -RepositoryRoot $repoFixture } catch { $outsideError = $_.Exception.Message }
    Assert-E5 ($outsideError -match 'versioned folder under') 'Preserve helper must refuse a destination outside work/.'
    $null = & $preserve -Source $sourceDir -RepositoryRoot $repoFixture -MarkDisposable -Note 'unit test'
    Assert-E5 ((Test-Path -LiteralPath (Join-Path $sourceDir 'DISPOSABLE.txt')) -and ((Get-Content -LiteralPath (Join-Path $sourceDir 'DISPOSABLE.txt') -Raw) -match 'unit test')) 'MarkDisposable must write an explicit DISPOSABLE.txt note.'
    Assert-E5 (Test-Path -LiteralPath (Join-Path $sourceDir 'huge.log')) 'Preserve helper must never delete source files.'

    # --- shared tracked-process wrapper kills a child process tree ---
    $trackDir = Join-Path $tempRoot 'track'
    New-Item -ItemType Directory -Path $trackDir | Out-Null
    $childScript = Join-Path $trackDir 'child.ps1'
    $rootScript = Join-Path $trackDir 'root.ps1'
    [IO.File]::WriteAllText($childScript, "param([string]`$PidFile)`nSet-Content -LiteralPath `$PidFile -Value `$PID`nStart-Sleep -Seconds 300`n", [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText($rootScript, "param([string]`$ChildPidFile)`n`$child = Start-Process -FilePath powershell.exe -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File','`"$childScript`"',`$ChildPidFile) -PassThru -WindowStyle Hidden`n`$null = `$child.Handle`nSet-Content -LiteralPath `$ChildPidFile -Value `$child.Id`nStart-Sleep -Seconds 300`n", [Text.UTF8Encoding]::new($false))
    $childPidFile = Join-Path $trackDir 'child.pid'
    $tracked = Start-TrackedProcess @{ FilePath = 'powershell.exe'; ArgumentList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$rootScript`"", "`"$childPidFile`""); WindowStyle = 'Hidden' }
    $trackedCleanup.Add($tracked)
    $deadline = [DateTime]::UtcNow.AddSeconds(15)
    while (-not (Test-Path -LiteralPath $childPidFile) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 100 }
    Assert-E5 (Test-Path -LiteralPath $childPidFile) 'Tracked process fixture did not spawn its child.'
    $trackedChildId = [int](Get-Content -LiteralPath $childPidFile)
    $rootPid = $tracked.Process.Id
    Assert-E5 ((Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000)) 'Stop-TrackedProcess must stop the tracked root and child tree.'
    Start-Sleep -Milliseconds 300
    Assert-E5 ($null -eq (Get-Process -Id $rootPid -ErrorAction SilentlyContinue) -and $null -eq (Get-Process -Id $trackedChildId -ErrorAction SilentlyContinue)) 'Stop-TrackedProcess left the root or child process alive.'
    $tracked.Process.Dispose()
    $null = $trackedCleanup.Remove($tracked)

    Write-Output "Preflight/concurrency tools: $script:checks checks passed."
} catch {
    $script:failed = $true
    Write-Output ('FAIL: ' + $_.Exception.Message)
} finally {
    foreach ($item in $trackedCleanup) {
        try { if ($null -ne $item.Process -and -not $item.Process.HasExited) { $null = Stop-TrackedProcess $item -TimeoutMilliseconds 5000 } } catch { }
        try { $item.Process.Dispose() } catch { }
    }
    if ($null -eq $previousLockToken) { Remove-Item Env:\VLACKY_ADB_LOCK_TOKEN -ErrorAction SilentlyContinue } else { $env:VLACKY_ADB_LOCK_TOKEN = $previousLockToken }
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:failed) { exit 1 }
$global:LASTEXITCODE = 0
exit 0
