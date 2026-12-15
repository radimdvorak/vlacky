# Shared Godot import helpers for tests/run.ps1 and tests/test-godot-import.ps1.
# PowerShell 5.1 compatible: no ternary, null-coalescing, && or ||.
$script:GodotEngineErrorPattern = '(?m)^[ \t]*(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.)).*$'
$script:GodotJobTypeState = 0

# A Win32 job object with JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE is assigned to every Godot
# process started by the runner/import helper. Closing the last handle (including when the
# runner itself is killed) terminates the whole process tree, even if the root has exited and
# left children behind. When Add-Type is unavailable the callers fall back to taskkill/WMI.
function Initialize-GodotJobType {
    if ($script:GodotJobTypeState -ne 0) { return ($script:GodotJobTypeState -eq 1) }
    if ('VlackyProcessJob' -as [type]) {
        $script:GodotJobTypeState = 1
        return $true
    }
    try {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class VlackyProcessJob {
    [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
    static extern IntPtr CreateJobObject(IntPtr lpJobAttributes, string lpName);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool SetInformationJobObject(IntPtr hJob, int infoClass, IntPtr lpJobObjectInfo, uint cbJobObjectInfoLength);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool AssignProcessToJobObject(IntPtr hJob, IntPtr hProcess);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool TerminateJobObject(IntPtr hJob, uint uExitCode);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool CloseHandle(IntPtr hObject);
    [StructLayout(LayoutKind.Sequential)]
    struct JOBOBJECT_BASIC_LIMIT_INFORMATION {
        public long PerProcessUserTimeLimit;
        public long PerJobUserTimeLimit;
        public uint LimitFlags;
        public UIntPtr MinimumWorkingSetSize;
        public UIntPtr MaximumWorkingSetSize;
        public uint ActiveProcessLimit;
        public UIntPtr Affinity;
        public uint PriorityClass;
        public uint SchedulingClass;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct IO_COUNTERS {
        public ulong ReadOperationCount;
        public ulong WriteOperationCount;
        public ulong OtherOperationCount;
        public ulong ReadTransferCount;
        public ulong WriteTransferCount;
        public ulong OtherTransferCount;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION {
        public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
        public IO_COUNTERS IoInfo;
        public UIntPtr ProcessMemoryLimit;
        public UIntPtr JobMemoryLimit;
        public UIntPtr PeakProcessMemoryUsed;
        public UIntPtr PeakJobMemoryUsed;
    }
    const uint JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x2000;
    public static IntPtr Create() {
        IntPtr job = CreateJobObject(IntPtr.Zero, null);
        if (job == IntPtr.Zero) return job;
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION info = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
        info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
        int size = Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION));
        IntPtr ptr = Marshal.AllocHGlobal(size);
        try {
            Marshal.StructureToPtr(info, ptr, false);
            if (!SetInformationJobObject(job, 9, ptr, (uint)size)) {
                CloseHandle(job);
                return IntPtr.Zero;
            }
        } finally {
            Marshal.FreeHGlobal(ptr);
        }
        return job;
    }
    public static bool Assign(IntPtr job, IntPtr processHandle) {
        return AssignProcessToJobObject(job, processHandle);
    }
    public static bool Terminate(IntPtr job) {
        return TerminateJobObject(job, 1);
    }
    public static void Close(IntPtr job) {
        if (job != IntPtr.Zero) CloseHandle(job);
    }
}
'@ -ErrorAction Stop
        $script:GodotJobTypeState = 1
    } catch {
        $script:GodotJobTypeState = -1
        Write-Warning ("Process job objects are unavailable; using taskkill process-tree cleanup: " + $_.Exception.Message)
    }
    return ($script:GodotJobTypeState -eq 1)
}

function New-GodotJob {
    if (-not (Initialize-GodotJobType)) { return [IntPtr]::Zero }
    try {
        $job = [VlackyProcessJob]::Create()
        if ($job -eq [IntPtr]::Zero) {
            Write-Warning 'Could not create a process job object; using taskkill process-tree cleanup.'
            return [IntPtr]::Zero
        }
        return $job
    } catch {
        return [IntPtr]::Zero
    }
}

function Add-GodotProcessToJob([IntPtr]$Job, $Process) {
    if ($Job -eq [IntPtr]::Zero -or $null -eq $Process) { return $false }
    try {
        return [VlackyProcessJob]::Assign($Job, $Process.Handle)
    } catch {
        return $false
    }
}

function Stop-GodotJob([IntPtr]$Job) {
    if ($Job -eq [IntPtr]::Zero) { return }
    try { $null = [VlackyProcessJob]::Terminate($Job) } catch { }
}

# Closing the handle also kills any process still in the job (KILL_ON_JOB_CLOSE).
function Close-GodotJob([IntPtr]$Job) {
    if ($Job -eq [IntPtr]::Zero) { return }
    try { [VlackyProcessJob]::Close($Job) } catch { }
}

# Godot console output: colour codes are stripped before any pattern runs, and error lines may be indented.
function Remove-AnsiCodes([string]$text) {
    if ($null -eq $text) { return '' }
    return [regex]::Replace($text, '\x1b\[[0-9;]*m', '')
}

function Get-GodotEngineErrorLines([string]$text) {
    $clean = Remove-AnsiCodes $text
    return @([regex]::Matches($clean, $script:GodotEngineErrorPattern) | ForEach-Object { $_.Value.TrimEnd() })
}

function Test-Utf8Bom([string]$path) {
    $stream = [IO.File]::OpenRead($path)
    try {
        return ($stream.Length -ge 3) -and ($stream.ReadByte() -eq 0xEF) -and ($stream.ReadByte() -eq 0xBB) -and ($stream.ReadByte() -eq 0xBF)
    } finally {
        $stream.Dispose()
    }
}

# One walk over the project. Missing .uid / .import metadata must be reported before any engine
# work, so an import can never hide files that were not committed.
function Get-GodotProjectScan([string]$root) {
    $missingMetadata = [Collections.Generic.List[string]]::new()
    $bomFiles = [Collections.Generic.List[string]]::new()
    $importFiles = [Collections.Generic.List[string]]::new()
    $assetExts = @('.svg', '.png', '.ogg', '.wav', '.ttf', '.otf', '.glb', '.gltf')
    $bomExts = @('.gd', '.md', '.json')
    $scanDirs = [Collections.Generic.Queue[string]]::new()
    $scanDirs.Enqueue($root)
    while ($scanDirs.Count -gt 0) {
        $dir = $scanDirs.Dequeue()
        if ($dir -ne $root -and [IO.File]::Exists((Join-Path $dir '.gdignore'))) { continue }
        foreach ($file in [IO.Directory]::EnumerateFiles($dir)) {
            $ext = [IO.Path]::GetExtension($file).ToLowerInvariant()
            $meta = if ($ext -eq '.gd') { $file + '.uid' } elseif ($assetExts -contains $ext) { $file + '.import' } else { $null }
            if ($meta -and -not [IO.File]::Exists($meta)) {
                $missingMetadata.Add($meta.Substring($root.Length + 1).Replace('\', '/'))
            }
            if ($bomExts -contains $ext -and (Test-Utf8Bom $file)) {
                $bomFiles.Add($file.Substring($root.Length + 1).Replace('\', '/'))
            }
            if ($ext -eq '.import') { $importFiles.Add($file) }
        }
        foreach ($sub in [IO.Directory]::EnumerateDirectories($dir)) {
            if (-not [IO.Path]::GetFileName($sub).StartsWith('.')) { $scanDirs.Enqueue($sub) }
        }
    }
    $missingMetadata.Sort()
    $bomFiles.Sort()
    $importFiles.Sort()
    return [pscustomobject]@{
        MissingMetadata = $missingMetadata.ToArray()
        BomFiles = $bomFiles.ToArray()
        ImportFiles = $importFiles.ToArray()
    }
}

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

function Test-GodotImportRequired([string]$root, [string[]]$importPaths) {
    if (-not [IO.Directory]::Exists((Join-Path $root '.godot\imported'))) { return $true }
    return (@(Get-MissingImportCache $importPaths $root).Count -gt 0)
}

# Metadata-only fingerprint of every dest_files entry. Two equal samples after the process tree is
# gone prove that no writer is still changing the cache; hashing whole audio files would be slower
# without adding a meaningful guarantee (a normal write updates length or mtime).
function Get-ImportCacheFingerprint([string[]]$importPaths, [string]$root) {
    $parts = [Collections.Generic.List[string]]::new()
    foreach ($importPath in $importPaths) {
        $relativeImport = $importPath.Substring($root.Length + 1).Replace('\', '/')
        $destList = [regex]::Match([IO.File]::ReadAllText($importPath), '(?ms)^dest_files=\[(.*?)\]')
        if (-not $destList.Success) { $parts.Add($relativeImport + '|unreadable'); continue }
        foreach ($dest in [regex]::Matches($destList.Groups[1].Value, '"res://([^"]+)"')) {
            $relative = $dest.Groups[1].Value
            $full = [IO.Path]::Combine($root, $relative.Replace('/', '\'))
            if ([IO.File]::Exists($full)) {
                $info = [IO.FileInfo]::new($full)
                $parts.Add($relative + '|' + $info.Length + '|' + $info.LastWriteTimeUtc.Ticks)
            } else {
                $parts.Add($relative + '|missing')
            }
        }
    }
    $parts.Sort()
    return ($parts -join "`n")
}

# Godot's editor progress output uses "[ 42% ] phase | message" and "[ DONE ] phase". A phase is
# open after its "Started" line and closes only on its DONE line, so a repeated phase (reimport runs
# twice) and a hang in the middle of a phase are both detected.
function Get-GodotImportPhaseState([string]$text) {
    $clean = Remove-AnsiCodes $text
    $open = @{}
    $completed = @{}
    foreach ($line in ($clean -split "`r?`n")) {
        $done = [regex]::Match($line, '^\[\s*DONE\s*\]\s+([A-Za-z0-9_]+)\s*$')
        if ($done.Success) {
            $phase = $done.Groups[1].Value
            if ($open.ContainsKey($phase)) { $open.Remove($phase) }
            $completed[$phase] = $true
            continue
        }
        $progress = [regex]::Match($line, '^\[\s*\d+%\s*\]\s+([A-Za-z0-9_]+)\s*\|(.*)$')
        if ($progress.Success -and $progress.Groups[2].Value.Trim().StartsWith('Started')) {
            $open[$progress.Groups[1].Value] = $true
        }
    }
    $unfinished = @($open.Keys | Sort-Object)
    return [pscustomobject]@{
        Complete = ($completed.ContainsKey('loading_editor_layout') -and $unfinished.Count -eq 0)
        LayoutDone = $completed.ContainsKey('loading_editor_layout')
        ReimportDone = $completed.ContainsKey('reimport')
        FirstScanDone = $completed.ContainsKey('first_scan_filesystem')
        Unfinished = $unfinished
        Completed = @($completed.Keys | Sort-Object)
    }
}

# The single acceptance gate. A timeout is accepted only when every independent check agrees:
# completed import phases, no engine errors, a complete cache, a stopped process tree and a stable
# cache. Exit code zero is still required for an import that exited on its own; a nonzero exit is a
# real failure even when the files look complete.
function Get-GodotImportDecision {
    param(
        [AllowNull()][object]$ExitCode,
        [bool]$TimedOut,
        [string]$Output,
        [AllowNull()][string[]]$MissingCache,
        [bool]$CacheStable,
        [bool]$ProcessTreeStopped
    )
    $errors = @(Get-GodotEngineErrorLines $Output)
    $missing = @()
    if ($null -ne $MissingCache) { $missing = @($MissingCache) }
    $phase = Get-GodotImportPhaseState $Output
    if ($errors.Count -gt 0) {
        $reason = 'import-errors'
    } elseif ($missing.Count -gt 0) {
        $reason = 'missing-cache'
    } elseif (-not $ProcessTreeStopped) {
        $reason = 'process-tree-alive'
    } elseif (-not $CacheStable) {
        $reason = 'unstable-cache'
    } elseif (-not $phase.Complete) {
        $reason = 'incomplete-output'
    } elseif (-not $TimedOut -and ($null -eq $ExitCode -or [int]$ExitCode -ne 0)) {
        $reason = 'exit-code'
    } elseif ($TimedOut) {
        $reason = 'recovered-shutdown-hang'
    } else {
        $reason = 'completed'
    }
    return [pscustomobject]@{
        Accepted = ($reason -eq 'completed' -or $reason -eq 'recovered-shutdown-hang')
        Reason = $reason
        TimedOut = $TimedOut
        ExitCode = $ExitCode
        ErrorLines = $errors
        MissingCache = $missing
        CacheStable = $CacheStable
        ProcessTreeStopped = $ProcessTreeStopped
        Phase = $phase
    }
}

function Test-SameProcessInstance($Process, $ExpectedStartTime) {
    if ($null -eq $Process) { return $false }
    if ($null -eq $ExpectedStartTime) { return $false }
    try {
        $actual = $Process.StartTime
        # Creation time must prove identity; 50 ms tolerates WMI/Process conversion jitter only.
        return [Math]::Abs(($actual - $ExpectedStartTime).TotalSeconds) -le 0.05
    } catch {
        return $false
    }
}

function Get-GodotProcessTreeEntries([int]$RootId, $RootStartTime = $null, $RootExitTime = $null) {
    $entries = @{}
    if ($null -eq $RootStartTime) { return @() }
    $all = $null
    try {
        $all = @(Get-CimInstance -ClassName Win32_Process -Property ProcessId, ParentProcessId, CreationDate -ErrorAction Stop)
    } catch {
        try {
            $all = @(Get-WmiObject -Class Win32_Process -Property ProcessId, ParentProcessId, CreationDate -ErrorAction Stop)
        } catch {
            $rootProc = Get-Process -Id $RootId -ErrorAction SilentlyContinue
            if (-not (Test-SameProcessInstance $rootProc $RootStartTime)) { return @() }
            try {
                return @([pscustomobject]@{ Id = $RootId; ParentId = 0; StartTime = $rootProc.StartTime })
            } catch {
                return @()
            }
        }
    }
    $byId = @{}
    foreach ($proc in $all) {
        $pidVal = [int]$proc.ProcessId
        $created = $null
        if ($null -ne $proc.CreationDate) {
            if ($proc.CreationDate -is [DateTime]) { $created = $proc.CreationDate }
            else { try { $created = [Management.ManagementDateTimeConverter]::ToDateTime([string]$proc.CreationDate) } catch { $created = $null } }
        }
        $byId[$pidVal] = [pscustomobject]@{ Id = $pidVal; ParentId = [int]$proc.ParentProcessId; StartTime = $created }
    }
    $rootAlive = $byId.ContainsKey($RootId)
    $frontier = @{}
    if ($rootAlive) {
        $rootEntry = $byId[$RootId]
        if ($null -eq $rootEntry.StartTime -or [Math]::Abs(($rootEntry.StartTime - $RootStartTime).TotalSeconds) -gt 0.05) {
            Write-Warning ("PID {0}: creation time from the process list is unknown or does not match; fallback covers only the verified root." -f $RootId)
            return @([pscustomobject]@{ Id = $RootId; ParentId = 0; StartTime = $RootStartTime })
        }
        $entries[$RootId] = $rootEntry
        $frontier[$RootId] = $rootEntry.StartTime
    } else {
        # The root may have exited while children survived (e.g. a console wrapper exited before
        # its engine child). Windows keeps their ParentProcessId pointing at the dead PID, so walk
        # the parent chain from the recorded root identity and creation time.
        $frontier[$RootId] = $RootStartTime
    }
    $added = $true
    while ($added) {
        $added = $false
        foreach ($proc in $byId.Values) {
            if ($entries.ContainsKey($proc.Id) -or $proc.Id -eq $RootId) { continue }
            if (-not $frontier.ContainsKey($proc.ParentId)) { continue }
            $parentStart = $frontier[$proc.ParentId]
            # Ignore PID reuse where a process started before its recorded parent.
            if ($null -ne $parentStart -and $null -ne $proc.StartTime -and $proc.StartTime -lt $parentStart) { continue }
            # When the root is gone, a child created after its recorded exit can only come from
            # a reused PID (another process with the same PID), never from the runner-owned root.
            if (-not $rootAlive -and $proc.ParentId -eq $RootId -and $null -ne $RootExitTime -and $null -ne $proc.StartTime -and $proc.StartTime -gt $RootExitTime.AddMilliseconds(50)) { continue }
            $entries[$proc.Id] = $proc
            if ($null -ne $proc.StartTime) { $frontier[$proc.Id] = $proc.StartTime }
            $added = $true
        }
    }
    return @($entries.Values)
}

# Stops only the process tree that this runner created. The root creation time must be supplied and
# match the running process (or the recorded root when it already exited). taskkill /T covers
# children that PowerShell did not see; a Win32 job handle (KILL_ON_JOB_CLOSE) covers the whole
# tree including orphans after a root exit. Recorded PIDs are only killed after verifying their
# own creation time (unknown/mismatched time -> warning). No Godot process is ever selected by name.
function Stop-GodotProcessTree([int]$RootId, [int]$TimeoutMilliseconds = 5000, $RootStartTime = $null, [IntPtr]$JobHandle = [IntPtr]::Zero, $RootExitTime = $null) {
    $rootProcess = Get-Process -Id $RootId -ErrorAction SilentlyContinue
    $rootWasAlive = $null -ne $rootProcess
    if ($rootWasAlive) {
        if ($null -eq $RootStartTime) {
            Write-Warning ("Cannot stop process tree rooted at PID {0}: root creation time is unknown." -f $RootId)
            return $false
        }
        if (-not (Test-SameProcessInstance $rootProcess $RootStartTime)) {
            Write-Warning ("Cannot stop process tree rooted at PID {0}: root creation time does not match the runner-owned process." -f $RootId)
            return $false
        }
    } elseif ($null -eq $RootStartTime) {
        if ($JobHandle -ne [IntPtr]::Zero) { Stop-GodotJob $JobHandle }
        return $true
    }
    if ($JobHandle -ne [IntPtr]::Zero) { Stop-GodotJob $JobHandle }
    $tracked = @{}
    $initial = @(Get-GodotProcessTreeEntries $RootId $RootStartTime $RootExitTime)
    foreach ($entry in $initial) { $tracked[[string]$entry.Id] = $entry }
    $taskkill = Join-Path $env:SystemRoot 'System32\taskkill.exe'
    if ($rootWasAlive -and [IO.File]::Exists($taskkill)) {
        # taskkill writes to stderr when a process exits right before termination; under
        # ErrorActionPreference = 'Stop' in Windows PowerShell 5.1 that would abort recovery.
        $previousPreference = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            & $taskkill /T /F /PID $RootId 2>&1 | Out-Null
        } catch {
        } finally {
            $ErrorActionPreference = $previousPreference
        }
        # The root is gone now; rescan its parent chain so a child that outlived taskkill is not missed.
        foreach ($entry in @(Get-GodotProcessTreeEntries $RootId $RootStartTime $RootExitTime)) {
            $key = [string]$entry.Id
            if (-not $tracked.ContainsKey($key) -or $null -eq $tracked[$key].StartTime) { $tracked[$key] = $entry }
        }
    }
    $deadline = [DateTime]::UtcNow.AddMilliseconds($TimeoutMilliseconds)
    $warned = @{}
    while ($true) {
        $alive = [Collections.Generic.List[object]]::new()
        $unverified = 0
        foreach ($entry in $tracked.Values) {
            $process = Get-Process -Id $entry.Id -ErrorAction SilentlyContinue
            if ($null -eq $process) { continue }
            if ($null -eq $entry.StartTime) {
                $unverified++
                if (-not $warned.ContainsKey($entry.Id)) {
                    $warned[$entry.Id] = $true
                    Write-Warning ("Skipping PID {0}: process creation time is unknown." -f $entry.Id)
                }
                continue
            }
            if (-not (Test-SameProcessInstance $process $entry.StartTime)) {
                $unverified++
                if (-not $warned.ContainsKey($entry.Id)) {
                    $warned[$entry.Id] = $true
                    Write-Warning ("Skipping PID {0}: process creation time does not match the recorded child." -f $entry.Id)
                }
                continue
            }
            $alive.Add($process)
        }
        if ($alive.Count -eq 0 -and $unverified -eq 0) { return $true }
        if ([DateTime]::UtcNow -ge $deadline) { return $false }
        foreach ($process in $alive) { Stop-Process -InputObject $process -Force -ErrorAction SilentlyContinue }
        Start-Sleep -Milliseconds 100
    }
}

function Read-GodotLogText([string]$path) {
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        try { return [IO.File]::ReadAllText($path) } catch { Start-Sleep -Milliseconds 50 }
    }
    return ''
}

# Starts one import, waits for it, stops only its own tree on timeout, then applies the decision
# gate to the actual output and cache. There is deliberately no retry: an ambiguous result fails
# with diagnostics instead of looping.
function Invoke-GodotImportCache {
    param(
        [string]$Godot,
        [string]$ProjectRoot,
        [string[]]$ImportPaths,
        [string]$LogDirectory,
        [ValidateRange(1, 600)][int]$TimeoutSeconds = 90,
        [ValidateRange(0, 5000)][int]$StabilityDelayMilliseconds = 250,
        [string[]]$EngineArguments
    )
    $importOut = Join-Path $LogDirectory 'import.out'
    $importErr = Join-Path $LogDirectory 'import.err'
    if (-not $EngineArguments -or $EngineArguments.Count -eq 0) {
        $EngineArguments = @('--headless', '--path', ('"{0}"' -f $ProjectRoot), '--import', '--quit')
    }
    $importJob = New-GodotJob
    $importJobAssigned = $false
    $importProcess = $null
    $importStartTime = $null
    $timedOut = $false
    $killed = $false
    $processTreeStopped = $true
    $exitCode = $null
    try {
        $importProcess = Start-Process -FilePath $Godot -ArgumentList $EngineArguments -WorkingDirectory $ProjectRoot -NoNewWindow -PassThru -RedirectStandardOutput $importOut -RedirectStandardError $importErr
        # Keep the handle: Windows PowerShell otherwise loses ExitCode on a fast exit.
        $null = $importProcess.Handle
        $importJobAssigned = Add-GodotProcessToJob $importJob $importProcess
        if (-not $importJobAssigned) {
            Close-GodotJob $importJob
            $importJob = [IntPtr]::Zero
        }
        try { $importStartTime = $importProcess.StartTime } catch { $importStartTime = $null }
        $timedOut = -not $importProcess.WaitForExit($TimeoutSeconds * 1000)
        if ($timedOut) {
            $killed = $true
            $processTreeStopped = $false
            $maxTreeKillAttempts = 3
            $jobHandle = if ($importJobAssigned) { $importJob } else { [IntPtr]::Zero }
            for ($attempt = 1; $attempt -le $maxTreeKillAttempts; $attempt++) {
                if (Stop-GodotProcessTree -RootId $importProcess.Id -TimeoutMilliseconds 5000 -RootStartTime $importStartTime -JobHandle $jobHandle) {
                    $processTreeStopped = $true
                    break
                }
                if ($attempt -lt $maxTreeKillAttempts -and $importProcess.HasExited) { break }
            }
            $null = $importProcess.WaitForExit(5000)
        } elseif ($importJobAssigned) {
            # The root exited; closing the job kills any surviving descendants immediately.
            Close-GodotJob $importJob
            $importJob = [IntPtr]::Zero
            $importJobAssigned = $false
        } else {
            # No job: verify and clean the recorded parent chain even after the root exited.
            $importExitTime = $null
            try { $importExitTime = $importProcess.ExitTime } catch { $importExitTime = $null }
            $processTreeStopped = Stop-GodotProcessTree -RootId $importProcess.Id -TimeoutMilliseconds 5000 -RootStartTime $importStartTime -RootExitTime $importExitTime
        }
        if ($importProcess.HasExited) { $exitCode = $importProcess.ExitCode }
    } finally {
        if ($null -eq $importProcess) {
            if ($importJob -ne [IntPtr]::Zero) {
                Close-GodotJob $importJob
                $importJob = [IntPtr]::Zero
            }
        } else {
            try {
                if (-not $importProcess.HasExited) {
                    $jobHandle = if ($importJobAssigned -and $importJob -ne [IntPtr]::Zero) { $importJob } else { [IntPtr]::Zero }
                    $null = Stop-GodotProcessTree -RootId $importProcess.Id -TimeoutMilliseconds 5000 -RootStartTime $importStartTime -JobHandle $jobHandle
                }
            } catch { }
            if ($importJob -ne [IntPtr]::Zero) {
                Close-GodotJob $importJob
                $importJob = [IntPtr]::Zero
                $importJobAssigned = $false
            }
            $importProcess.Dispose()
        }
    }
    $importText = (Read-GodotLogText $importOut) + "`n" + (Read-GodotLogText $importErr)
    $missingCache = @(Get-MissingImportCache $ImportPaths $ProjectRoot)
    $cacheStable = $false
    if ($processTreeStopped -and $missingCache.Count -eq 0) {
        $before = Get-ImportCacheFingerprint $ImportPaths $ProjectRoot
        Start-Sleep -Milliseconds $StabilityDelayMilliseconds
        $after = Get-ImportCacheFingerprint $ImportPaths $ProjectRoot
        $missingAfter = @(Get-MissingImportCache $ImportPaths $ProjectRoot)
        $cacheStable = ($before -eq $after) -and ($missingAfter.Count -eq 0)
        if ($missingAfter.Count -gt 0) { $missingCache = $missingAfter }
    }
    $decision = Get-GodotImportDecision -ExitCode $exitCode -TimedOut $timedOut -Output $importText -MissingCache $missingCache -CacheStable $cacheStable -ProcessTreeStopped $processTreeStopped
    $decision | Add-Member -NotePropertyName Killed -NotePropertyValue $killed
    $decision | Add-Member -NotePropertyName LogDirectory -NotePropertyValue $LogDirectory
    $decision | Add-Member -NotePropertyName Output -NotePropertyValue $importText
    $decision | Add-Member -NotePropertyName OutputPath -NotePropertyValue $importOut
    return $decision
}
