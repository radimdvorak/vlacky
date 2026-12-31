# Shared Godot import helpers for tests/run.ps1 and tests/test-godot-import.ps1.
# PowerShell 5.1 compatible: no ternary, null-coalescing, && or ||.
$script:GodotEngineErrorPattern = '(?m)^[ \t]*(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.)).*$'
$script:GodotJobTypeState = 0

# A Win32 job object with JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE is assigned to every Godot
# process started by the runner/import helper. Closing the last handle (including when the
# runner itself is killed) terminates the whole process tree, even if the root has exited and
# left children behind. When Add-Type is unavailable the callers fall back to CIM/WMI
# enumeration and verified process handles only.
function Initialize-GodotJobType {
    if ($script:GodotJobTypeState -ne 0) { return ($script:GodotJobTypeState -eq 1) }
    if ('VlackyProcessJob' -as [type]) {
        $script:GodotJobTypeState = 1
        return $true
    }
    try {
        Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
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
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern IntPtr CreateToolhelp32Snapshot(uint dwFlags, uint th32ProcessID);
    [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
    static extern bool Process32First(IntPtr hSnapshot, ref PROCESSENTRY32 lppe);
    [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
    static extern bool Process32Next(IntPtr hSnapshot, ref PROCESSENTRY32 lppe);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, uint dwProcessId);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool GetProcessTimes(IntPtr hProcess, out long lpCreationTime, out long lpExitTime, out long lpKernelTime, out long lpUserTime);
    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
    struct PROCESSENTRY32 {
        public uint dwSize;
        public uint cntUsage;
        public uint th32ProcessID;
        public IntPtr th32DefaultHeapID;
        public uint th32ModuleID;
        public uint cntThreads;
        public uint th32ParentProcessID;
        public int pcPriClassBase;
        public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=260)]
        public string szExeFile;
    }
    public struct ProcessSnapshotEntry {
        public int Id;
        public int ParentId;
        public long CreationFileTime;
    }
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
    // Fast incremental parent-chain snapshot for descendants (Toolhelp32 + creation times).
    // The authoritative cleanup verification still uses CIM/WMI; this tracker only keeps known
    // descendant PIDs+creation times so a grandchild whose parent already exited is not lost.
    public static ProcessSnapshotEntry[] SnapshotProcesses() {
        IntPtr snap = CreateToolhelp32Snapshot(0x00000002, 0);
        if (snap == IntPtr.Zero || snap == new IntPtr(-1)) return new ProcessSnapshotEntry[0];
        List<ProcessSnapshotEntry> list = new List<ProcessSnapshotEntry>();
        PROCESSENTRY32 pe = new PROCESSENTRY32();
        pe.dwSize = (uint)Marshal.SizeOf(typeof(PROCESSENTRY32));
        try {
            if (Process32First(snap, ref pe)) {
                do {
                    long created = 0;
                    IntPtr h = OpenProcess(0x1000, false, pe.th32ProcessID);
                    if (h != IntPtr.Zero) {
                        long exitTime;
                        long kernelTime;
                        long userTime;
                        if (!GetProcessTimes(h, out created, out exitTime, out kernelTime, out userTime)) created = 0;
                        CloseHandle(h);
                    }
                    ProcessSnapshotEntry entry = new ProcessSnapshotEntry();
                    entry.Id = (int)pe.th32ProcessID;
                    entry.ParentId = (int)pe.th32ParentProcessID;
                    entry.CreationFileTime = created;
                    list.Add(entry);
                } while (Process32Next(snap, ref pe));
            }
        } finally {
            CloseHandle(snap);
        }
        return list.ToArray();
    }
}
'@ -ErrorAction Stop
        $script:GodotJobTypeState = 1
    } catch {
        $script:GodotJobTypeState = -1
        Write-Warning ("Process job objects are unavailable; using CIM/WMI process-tree cleanup: " + $_.Exception.Message)
    }
    return ($script:GodotJobTypeState -eq 1)
}

function New-GodotJob {
    if (-not (Initialize-GodotJobType)) { return [IntPtr]::Zero }
    try {
        $job = [VlackyProcessJob]::Create()
        if ($job -eq [IntPtr]::Zero) {
            Write-Warning 'Could not create a process job object; using CIM/WMI process-tree cleanup.'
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

# Small wrappers so launchers outside tests/run.ps1 can reuse the same process-tree cleanup.
# A job handle is bound to the launcher PowerShell process: never use Start-TrackedProcess for
# a detached interactive window that must outlive the script; call plain Start-Process there.
function Start-TrackedProcess {
    param([hashtable]$StartProcess)
    if ($null -eq $StartProcess -or $StartProcess.Count -eq 0) { throw 'Start-TrackedProcess requires Start-Process parameters.' }
    $options = @{}
    foreach ($key in $StartProcess.Keys) { $options[$key] = $StartProcess[$key] }
    $options['PassThru'] = $true
    $job = New-GodotJob
    try {
        $process = Start-Process @options
    } catch {
        Close-GodotJob $job
        throw
    }
    # Keep the handle: Windows PowerShell otherwise loses ExitCode on a fast exit.
    try { $null = $process.Handle } catch { }
    $assigned = Add-GodotProcessToJob $job $process
    if (-not $assigned) {
        Close-GodotJob $job
        $job = [IntPtr]::Zero
    }
    $startTime = $null
    try { $startTime = $process.StartTime } catch { $startTime = $null }
    $trackedEntries = @{}
    if ($null -ne $startTime) { $null = Update-GodotProcessTreeTracking $process.Id $startTime $trackedEntries }
    return [pscustomobject]@{
        Process = $process
        Job = $job
        JobAssigned = $assigned
        StartTime = $startTime
        Tracked = $trackedEntries
        LastTrackTick = [Environment]::TickCount
    }
}

function Update-TrackedProcess {
    param($Tracked)
    if ($null -eq $Tracked) { return }
    try {
        if (-not $Tracked.Process.HasExited -and $null -ne $Tracked.StartTime) {
            $nowTick = [Environment]::TickCount
            if (($nowTick - $Tracked.LastTrackTick) -ge 250) {
                $null = Update-GodotProcessTreeTracking $Tracked.Process.Id $Tracked.StartTime $Tracked.Tracked
                $Tracked.LastTrackTick = $nowTick
            }
        }
    } catch { }
}

# Stops the tracked tree (timeout, normal exit sweep, error or interruption finally) and closes
# the job handle. The caller reads ExitCode before disposing Process.
function Stop-TrackedProcess {
    param($Tracked, [int]$TimeoutMilliseconds = 5000)
    if ($null -eq $Tracked) { return $true }
    $process = $Tracked.Process
    $exitTime = $null
    try { if ($process.HasExited) { $exitTime = $process.ExitTime } } catch { $exitTime = $null }
    if ($null -ne $Tracked.StartTime) {
        $null = Update-GodotProcessTreeTracking $process.Id $Tracked.StartTime $Tracked.Tracked $exitTime
    }
    $jobHandle = if ($Tracked.JobAssigned) { $Tracked.Job } else { [IntPtr]::Zero }
    $stopped = Stop-GodotProcessTree -RootId $process.Id -TimeoutMilliseconds $TimeoutMilliseconds -RootStartTime $Tracked.StartTime -JobHandle $jobHandle -RootExitTime $exitTime -TrackedEntries $Tracked.Tracked
    if ($Tracked.JobAssigned) {
        Close-GodotJob $Tracked.Job
        $Tracked.Job = [IntPtr]::Zero
        $Tracked.JobAssigned = $false
    }
    return $stopped
}

function Get-GodotFastProcessSnapshot {
    if (-not (Initialize-GodotJobType)) {
        return [pscustomobject]@{ Verified = $false; Processes = @() }
    }
    try {
        $processes = [Collections.Generic.List[object]]::new()
        foreach ($item in [VlackyProcessJob]::SnapshotProcesses()) {
            $created = $null
            if ([long]$item.CreationFileTime -gt 0) {
                try { $created = [DateTime]::FromFileTime([long]$item.CreationFileTime) } catch { $created = $null }
            }
            $processes.Add([pscustomobject]@{ Id = [int]$item.Id; ParentId = [int]$item.ParentId; StartTime = $created })
        }
        return [pscustomobject]@{ Verified = $true; Processes = $processes.ToArray() }
    } catch {
        return [pscustomobject]@{ Verified = $false; Processes = @() }
    }
}

# Incremental descendant tracker: snapshot PIDs+creation times while the root is alive and keep
# historical entries so a grandchild whose parent exited is still found by Stop-GodotProcessTree.
# Returns $false when the fast snapshot is unavailable (the tracker is empty/unverified).
function Update-GodotProcessTreeTracking([int]$RootId, $RootStartTime, [hashtable]$TrackedEntries, $RootExitTime = $null) {
    if ($null -eq $TrackedEntries -or $null -eq $RootStartTime) { return $false }
    $snapshot = Get-GodotFastProcessSnapshot
    if (-not $snapshot.Verified) { return $false }
    $byId = @{}
    foreach ($proc in @($snapshot.Processes)) { $byId[$proc.Id] = $proc }
    $frontier = @{}
    $rootAlive = $byId.ContainsKey($RootId)
    if ($rootAlive) {
        $rootEntry = $byId[$RootId]
        if ($null -eq $rootEntry.StartTime -or [Math]::Abs(($rootEntry.StartTime - $RootStartTime).TotalSeconds) -gt 0.05) {
            # Snapshot without a usable root creation time is unverified, never an empty tree.
            return $false
        }
        $frontier[$RootId] = $rootEntry.StartTime
    } else {
        if ($null -eq $RootExitTime) { return $false }
        $frontier[$RootId] = $RootStartTime
    }
    foreach ($key in @($TrackedEntries.Keys)) {
        $entry = $TrackedEntries[$key]
        if ($null -eq $entry -or $null -eq $entry.StartTime) { continue }
        if (-not $byId.ContainsKey([int]$entry.Id)) {
            # The tracked parent is gone and its PID may already belong to another process.
            # Without a verified live parent lifetime no new descendant can be attributed to it.
            continue
        }
        # A tracked PID now owned by a different instance must not link unrelated children.
        $live = $byId[[int]$entry.Id]
        if ($null -eq $live.StartTime -or [Math]::Abs(($live.StartTime - $entry.StartTime).TotalSeconds) -gt 0.05) { continue }
        $frontier[[int]$entry.Id] = $entry.StartTime
    }
    $added = $true
    while ($added) {
        $added = $false
        foreach ($proc in @($snapshot.Processes)) {
            if ($proc.Id -eq $RootId) { continue }
            if ($TrackedEntries.ContainsKey([string]$proc.Id)) { continue }
            if (-not $frontier.ContainsKey($proc.ParentId)) { continue }
            if ($null -eq $proc.StartTime) { continue }
            $parentStart = $frontier[$proc.ParentId]
            if ($null -ne $parentStart -and $proc.StartTime -lt $parentStart) { continue }
            if ($proc.ParentId -eq $RootId -and -not $rootAlive -and $null -ne $RootExitTime -and $proc.StartTime -gt $RootExitTime.AddMilliseconds(50)) { continue }
            $TrackedEntries[[string]$proc.Id] = [pscustomobject]@{ Id = [int]$proc.Id; ParentId = [int]$proc.ParentId; StartTime = $proc.StartTime; Tracked = $true }
            $frontier[[int]$proc.Id] = $proc.StartTime
            $added = $true
        }
    }
    return $true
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
    $assetExts = @('.svg', '.png', '.jpg', '.ogg', '.wav', '.ttf', '.otf', '.glb', '.gltf')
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
# without readable dest_files is reported unless it explicitly uses Keep File
# (the exported source itself is required in that case).
function Get-MissingImportCache([string[]]$importPaths, [string]$root) {
    $missing = [Collections.Generic.List[string]]::new()
    foreach ($importPath in $importPaths) {
        $relativeImport = $importPath.Substring($root.Length + 1).Replace('\', '/')
        $importText = [IO.File]::ReadAllText($importPath)
        if ($importText -match '(?m)^importer="keep"\r?$') {
            if (-not [IO.File]::Exists($importPath.Substring(0, $importPath.Length - '.import'.Length))) {
                $missing.Add($relativeImport + ' (missing kept source)')
            }
            continue
        }
        $destList = [regex]::Match($importText, '(?ms)^dest_files=\[(.*?)\]')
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
        $importText = [IO.File]::ReadAllText($importPath)
        if ($importText -match '(?m)^importer="keep"\r?$') { continue }
        $destList = [regex]::Match($importText, '(?ms)^dest_files=\[(.*?)\]')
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

function Add-GodotTrackedEntries($entries, [hashtable]$TrackedEntries) {
    if ($null -eq $TrackedEntries) { return }
    foreach ($entry in @($TrackedEntries.Values)) {
        if ($null -eq $entry -or $null -eq $entry.StartTime) { continue }
        $key = [string]$entry.Id
        if (-not $entries.ContainsKey($key)) {
            $entries[$key] = [pscustomobject]@{ Id = [int]$entry.Id; ParentId = [int]$entry.ParentId; StartTime = $entry.StartTime; Tracked = $true }
        }
    }
}

# Authoritative CIM/WMI process-tree enumeration. Returns an explicit state:
#   verified   - the process list was read and Entries holds the tree (plus known tracked entries)
#   unverified - neither CIM nor WMI could be read (denied/unavailable); never treated as an empty tree
function Get-GodotProcessTreeEntries([int]$RootId, $RootStartTime = $null, $RootExitTime = $null, [hashtable]$TrackedEntries = $null) {
    $entries = @{}
    if ($null -eq $RootStartTime) {
        Add-GodotTrackedEntries $entries $TrackedEntries
        return [pscustomobject]@{ State = 'unverified'; Entries = @($entries.Values); Error = 'root creation time is unknown' }
    }
    $all = $null
    $enumError = ''
    try {
        $all = @(Get-CimInstance -ClassName Win32_Process -Property ProcessId, ParentProcessId, CreationDate -ErrorAction Stop)
    } catch {
        $enumError = $_.Exception.Message
        try {
            $all = @(Get-WmiObject -Class Win32_Process -Property ProcessId, ParentProcessId, CreationDate -ErrorAction Stop)
        } catch {
            $enumError = $enumError + ' / ' + $_.Exception.Message
            Add-GodotTrackedEntries $entries $TrackedEntries
            return [pscustomobject]@{ State = 'unverified'; Entries = @($entries.Values); Error = ('Win32_Process enumeration failed: ' + $enumError) }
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
        $byId[$pidVal] = [pscustomobject]@{ Id = $pidVal; ParentId = [int]$proc.ParentProcessId; StartTime = $created; Tracked = $false }
    }
    $rootAlive = $byId.ContainsKey($RootId)
    $frontier = @{}
    if ($rootAlive) {
        $rootEntry = $byId[$RootId]
        if ($null -eq $rootEntry.StartTime -or [Math]::Abs(($rootEntry.StartTime - $RootStartTime).TotalSeconds) -gt 0.05) {
            Write-Warning ("PID {0}: creation time from the process list is unknown or does not match; process tree is unverified." -f $RootId)
            Add-GodotTrackedEntries $entries $TrackedEntries
            return [pscustomobject]@{ State = 'unverified'; Entries = @($entries.Values); Error = 'root creation time from the process snapshot is missing or does not match' }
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
    Add-GodotTrackedEntries $entries $TrackedEntries
    return [pscustomobject]@{ State = 'verified'; Entries = @($entries.Values); Error = '' }
}

# Opens a non-zero native process handle for a still-present process. Get-Process objects do not
# cache the handle, and `.Handle` may return $null or IntPtr.Zero without throwing (for example
# for a protected process). A process that is gone is 'gone'; a still-present process whose handle
# cannot be opened is 'unopened' and must make cleanup unverified rather than silently skipped.
function Get-GodotOpenedProcess([int]$ProcessId) {
    $process = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
    if ($null -eq $process) {
        return [pscustomobject]@{ State = 'gone'; Process = $null; Handle = $null; Error = '' }
    }
    $handle = $null
    $handleError = ''
    try {
        $handle = $process.Handle
    } catch {
        $handleError = $_.Exception.Message
    }
    $validHandle = $false
    if ($null -ne $handle) {
        if ($handle -is [IntPtr]) {
            $validHandle = ($handle -ne [IntPtr]::Zero)
        } else {
            try { $validHandle = ([long]$handle -ne 0) } catch { $validHandle = $false }
        }
    }
    if ($validHandle) {
        return [pscustomobject]@{ State = 'opened'; Process = $process; Handle = $handle; Error = '' }
    }
    # An exited process can still be returned by Get-Process while its handle is closing; that is
    # gone, not an inaccessible live process.
    $exited = $false
    try { $exited = [bool]$process.HasExited } catch { $exited = $false }
    if ($exited) {
        try { $process.Dispose() } catch { }
        return [pscustomobject]@{ State = 'gone'; Process = $null; Handle = $null; Error = '' }
    }
    $recheck = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
    $stillPresent = $false
    if ($null -ne $recheck) {
        $recheckExited = $false
        try { $recheckExited = [bool]$recheck.HasExited } catch { $recheckExited = $false }
        $stillPresent = -not $recheckExited
        try { $recheck.Dispose() } catch { }
    }
    try { $process.Dispose() } catch { }
    if ($stillPresent) {
        $detail = if ($handleError) { ": $handleError" } else { '' }
        return [pscustomobject]@{ State = 'unopened'; Process = $null; Handle = $null; Error = "cannot open a non-zero process handle$detail" }
    }
    return [pscustomobject]@{ State = 'gone'; Process = $null; Handle = $null; Error = '' }
}

# Stops only the process tree that this runner created. The root creation time must be supplied and
# match the running process (or the recorded root when it already exited). A Win32 job handle
# (KILL_ON_JOB_CLOSE) covers the whole tree including orphans after a root exit; the CIM/WMI tree
# snapshot plus tracked descendants covers gap-spawned children and a dead intermediate parent.
# The verified root is stopped through its captured non-zero Process handle, never through a
# numeric PID lookup (Windows may reuse a PID after a job/root termination). Recorded PIDs are only
# killed after verifying their own creation time (unknown/mismatched current CIM entry -> warning
# and failure). A denied CIM/WMI enumeration, or a still-present process whose handle cannot be
# opened, is 'unverified', not success. An unopened root is never signalled by its PID, but the job
# and the independently verified descendants are still cleaned up. No Godot process is ever selected by name and taskkill is
# not invoked.
function Stop-GodotProcessTree([int]$RootId, [int]$TimeoutMilliseconds = 5000, $RootStartTime = $null, [IntPtr]$JobHandle = [IntPtr]::Zero, $RootExitTime = $null, [hashtable]$TrackedEntries = $null) {
    $rootOpen = Get-GodotOpenedProcess -ProcessId $RootId
    $rootUnopened = [string]$rootOpen.State -eq 'unopened'
    if ($rootUnopened) {
        Write-Warning ("Cannot open process handle for root PID {0} ({1}); process tree is unverified." -f $RootId, $rootOpen.Error)
    }
    $rootProcess = if ([string]$rootOpen.State -eq 'opened') { $rootOpen.Process } else { $null }
    $rootWasAlive = $null -ne $rootProcess
    if ($rootWasAlive) {
        if ($null -eq $RootStartTime) {
            Write-Warning ("Cannot stop process tree rooted at PID {0}: root creation time is unknown." -f $RootId)
            try { $rootProcess.Dispose() } catch { }
            return $false
        }
        if (-not (Test-SameProcessInstance $rootProcess $RootStartTime)) {
            Write-Warning ("Cannot stop process tree rooted at PID {0}: root creation time does not match the runner-owned process." -f $RootId)
            try { $rootProcess.Dispose() } catch { }
            return $false
        }
    } elseif ($null -eq $RootStartTime -and -not $rootUnopened) {
        if ($JobHandle -ne [IntPtr]::Zero) { Stop-GodotJob $JobHandle }
        return $true
    }
    # Snapshot while the verified root is still alive so the whole parent chain is captured.
    $snapshotExitTime = $RootExitTime
    if ($rootWasAlive -and $null -eq $snapshotExitTime) {
        try {
            if ($rootProcess.HasExited) { $snapshotExitTime = $rootProcess.ExitTime }
        } catch {
        }
    }
    $state = Get-GodotProcessTreeEntries $RootId $RootStartTime $snapshotExitTime $TrackedEntries
    $unverifiedEnumeration = ([string]$state.State -ne 'verified')
    if ($unverifiedEnumeration) {
        Write-Warning ("Cannot verify process tree rooted at PID {0}: {1}" -f $RootId, $state.Error)
    }
    $tracked = @{}
    foreach ($entry in @($state.Entries)) { $tracked[[string]$entry.Id] = $entry }
    if ($rootUnopened) {
        # Never signal the unverified root; only its descendants are swept and the result stays false.
        $tracked.Remove([string]$RootId)
        $unverifiedEnumeration = $true
    }
    if ($unverifiedEnumeration -and $rootWasAlive -and $null -ne $RootStartTime) {
        # Best-effort cleanup of the verified root; the tree still cannot be reported as stopped.
        $tracked[[string]$RootId] = [pscustomobject]@{ Id = $RootId; ParentId = 0; StartTime = $RootStartTime; Tracked = $false }
    }
    if ($JobHandle -ne [IntPtr]::Zero) { Stop-GodotJob $JobHandle }
    $effectiveRootExitTime = $RootExitTime
    if ($rootWasAlive) {
        # Stop through the verified Process object (handle). A PID lookup here could hit another
        # process after the job termination or a fast root exit.
        try {
            if (-not $rootProcess.HasExited) { Stop-Process -InputObject $rootProcess -Force -ErrorAction SilentlyContinue }
        } catch {
        }
        try { $null = $rootProcess.WaitForExit(1000) } catch {
        }
        try {
            if ($rootProcess.HasExited) { $effectiveRootExitTime = $rootProcess.ExitTime }
        } catch {
        }
        if ($null -eq $effectiveRootExitTime) { $effectiveRootExitTime = [DateTime]::UtcNow }
        $rootExited = $false
        try { $rootExited = $rootProcess.HasExited } catch { $rootExited = $false }
        if ($rootExited) { $tracked.Remove([string]$RootId) }
        # Rescan the parent chain after the root exit so a child spawned between the snapshot and
        # the termination is still attributed to the runner-owned root.
        $afterState = Get-GodotProcessTreeEntries $RootId $RootStartTime $effectiveRootExitTime $TrackedEntries
        if ([string]$afterState.State -ne 'verified') {
            $unverifiedEnumeration = $true
            Write-Warning ("Cannot verify process tree rooted at PID {0} after root termination: {1}" -f $RootId, $afterState.Error)
        } else {
            foreach ($entry in @($afterState.Entries)) {
                $key = [string]$entry.Id
                if (-not $tracked.ContainsKey($key) -or ($null -eq $tracked[$key].StartTime -and $null -ne $entry.StartTime)) { $tracked[$key] = $entry }
            }
        }
    }
    if ($null -ne $rootProcess) { try { $rootProcess.Dispose() } catch { } }
    $deadline = [DateTime]::UtcNow.AddMilliseconds($TimeoutMilliseconds)
    $warned = @{}
    while ($true) {
        $alive = [Collections.Generic.List[object]]::new()
        $unverified = 0
        foreach ($entry in $tracked.Values) {
            # Open a non-zero native handle before verifying identity/StartTime and stop via this
            # same Process object. Get-Process does not cache the handle, so without this a PID
            # reused between checks could be signalled instead of the runner-owned process.
            $opened = Get-GodotOpenedProcess -ProcessId $entry.Id
            if ([string]$opened.State -eq 'gone') { continue }
            if ([string]$opened.State -eq 'unopened') {
                $unverifiedEnumeration = $true
                if (-not $warned.ContainsKey($entry.Id)) {
                    $warned[$entry.Id] = $true
                    Write-Warning ("Cannot open process handle for PID {0} ({1}); process tree is unverified." -f $entry.Id, $opened.Error)
                }
                continue
            }
            $process = $opened.Process
            if ($null -eq $entry.StartTime) {
                try { $process.Dispose() } catch { }
                if ($entry.Tracked) { continue }
                $unverified++
                if (-not $warned.ContainsKey($entry.Id)) {
                    $warned[$entry.Id] = $true
                    Write-Warning ("Skipping PID {0}: process creation time is unknown." -f $entry.Id)
                }
                continue
            }
            if (-not (Test-SameProcessInstance $process $entry.StartTime)) {
                try { $process.Dispose() } catch { }
                # A historical tracked PID reused by another process is simply gone; an unverified
                # current CIM entry stays a safety failure (never kill it).
                if ($entry.Tracked) { continue }
                $unverified++
                if (-not $warned.ContainsKey($entry.Id)) {
                    $warned[$entry.Id] = $true
                    Write-Warning ("Skipping PID {0}: process creation time does not match the recorded child." -f $entry.Id)
                }
                continue
            }
            $alive.Add($process)
        }
        if ($alive.Count -eq 0 -and $unverified -eq 0) { return (-not $unverifiedEnumeration) }
        if ([DateTime]::UtcNow -ge $deadline) {
            foreach ($process in $alive) { try { $process.Dispose() } catch { } }
            return $false
        }
        foreach ($process in $alive) {
            Stop-Process -InputObject $process -Force -ErrorAction SilentlyContinue
            try { $process.Dispose() } catch { }
        }
        Start-Sleep -Milliseconds 100
    }
}

function Read-GodotLogTextState([string]$path) {
    # Strict read: Ok=$false when the stream still cannot be read after
    # retries. A readable empty stream is Ok=$true with empty Text;
    # conflating the two would let completion markers in one stream
    # mask errors hidden in an unreadable other stream.
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        try { return [pscustomobject]@{ Text = [IO.File]::ReadAllText($path); Ok = $true } } catch { Start-Sleep -Milliseconds 50 }
    }
    return [pscustomobject]@{ Text = ''; Ok = $false }
}

function Read-GodotLogText([string]$path) {
    return (Read-GodotLogTextState $path).Text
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
        [string[]]$EngineArguments,
        # Optional cooperative cancellation (used by the Python runner's
        # Windows supervisor): while the import runs, the appearance of
        # this file stops the import tree through the same verified
        # sweep as a timeout and marks the decision Cancelled. Default
        # empty: existing callers (tests/run.ps1) are unchanged.
        [string]$ControlPath = ''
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
    $trackedEntries = @{}
    $timedOut = $false
    $cancelled = $false
    $killed = $false
    $processTreeStopped = $true
    $exitCode = $null
    try {
        $importProcess = Start-Process -FilePath $Godot -ArgumentList $EngineArguments -WorkingDirectory $ProjectRoot -NoNewWindow -PassThru -RedirectStandardOutput $importOut -RedirectStandardError $importErr
        # Keep the handle: Windows PowerShell otherwise loses ExitCode on a fast exit.
        $null = $importProcess.Handle
        $importJobAssigned = Add-GodotProcessToJob $importJob $importProcess
        if (-not $importJobAssigned) {
            Write-Warning ("Could not assign Godot import PID {0} to a process job; falling back to best-effort parent-chain cleanup." -f $importProcess.Id)
            Close-GodotJob $importJob
            $importJob = [IntPtr]::Zero
        }
        try { $importStartTime = $importProcess.StartTime } catch { $importStartTime = $null }
        if ($null -ne $importStartTime) { $null = Update-GodotProcessTreeTracking $importProcess.Id $importStartTime $trackedEntries }
        $waitWatch = [Diagnostics.Stopwatch]::StartNew()
        $lastTrackTick = [Environment]::TickCount
        while ($true) {
            if ($importProcess.HasExited) { break }
            if ($ControlPath -and (Test-Path -LiteralPath $ControlPath)) {
                $cancelled = $true
                $timedOut = $true
                break
            }
            $remaining = ([double]$TimeoutSeconds * 1000.0) - $waitWatch.Elapsed.TotalMilliseconds
            if ($remaining -le 0) {
                $timedOut = $true
                break
            }
            $waitMs = [int][Math]::Min(250.0, $remaining)
            if ($waitMs -lt 1) { $waitMs = 1 }
            if ($importProcess.WaitForExit($waitMs)) { break }
            $nowTick = [Environment]::TickCount
            if (($nowTick - $lastTrackTick) -ge 150 -and $null -ne $importStartTime) {
                $null = Update-GodotProcessTreeTracking $importProcess.Id $importStartTime $trackedEntries
                $lastTrackTick = $nowTick
            }
        }
        if ($timedOut) {
            $killed = $true
            $processTreeStopped = $false
            $maxTreeKillAttempts = 3
            if ($null -ne $importStartTime) { $null = Update-GodotProcessTreeTracking $importProcess.Id $importStartTime $trackedEntries }
            $jobHandle = if ($importJobAssigned) { $importJob } else { [IntPtr]::Zero }
            for ($attempt = 1; $attempt -le $maxTreeKillAttempts; $attempt++) {
                if (Stop-GodotProcessTree -RootId $importProcess.Id -TimeoutMilliseconds 5000 -RootStartTime $importStartTime -JobHandle $jobHandle -TrackedEntries $trackedEntries) {
                    $processTreeStopped = $true
                    break
                }
                if ($attempt -lt $maxTreeKillAttempts -and $importProcess.HasExited) { break }
            }
            $null = $importProcess.WaitForExit(5000)
        } else {
            $importExitTime = $null
            try { $importExitTime = $importProcess.ExitTime } catch { $importExitTime = $null }
            if ($importJobAssigned) {
                # Closing the job kills job members; the sweep below still catches gap-spawned children.
                Close-GodotJob $importJob
                $importJob = [IntPtr]::Zero
                $importJobAssigned = $false
            }
            # Always sweep the parent chain even if a job was assigned (a child spawned before
            # assignment escapes the job). Enumeration failure is unverified and not success.
            $processTreeStopped = Stop-GodotProcessTree -RootId $importProcess.Id -TimeoutMilliseconds 5000 -RootStartTime $importStartTime -RootExitTime $importExitTime -TrackedEntries $trackedEntries
            if (-not $processTreeStopped) {
                Write-Warning ("Could not confirm cleanup of the Godot import process tree rooted at PID {0}." -f $importProcess.Id)
            }
        }
        if ($importProcess.HasExited) { $exitCode = $importProcess.ExitCode }
    } finally {
        if ($null -eq $importProcess) {
            if ($importJob -ne [IntPtr]::Zero) {
                Close-GodotJob $importJob
                $importJob = [IntPtr]::Zero
            }
        } else {
            $finallyExitTime = $null
            try { if ($importProcess.HasExited) { $finallyExitTime = $importProcess.ExitTime } } catch { $finallyExitTime = $null }
            if ($null -ne $importStartTime) { $null = Update-GodotProcessTreeTracking $importProcess.Id $importStartTime $trackedEntries $finallyExitTime }
            try {
                # Sweep the recorded parent chain even when the root already exited (gap children).
                $jobHandle = if ($importJobAssigned -and $importJob -ne [IntPtr]::Zero) { $importJob } else { [IntPtr]::Zero }
                $null = Stop-GodotProcessTree -RootId $importProcess.Id -TimeoutMilliseconds 5000 -RootStartTime $importStartTime -RootExitTime $finallyExitTime -JobHandle $jobHandle -TrackedEntries $trackedEntries
            } catch { }
            if ($importJob -ne [IntPtr]::Zero) {
                Close-GodotJob $importJob
                $importJob = [IntPtr]::Zero
                $importJobAssigned = $false
            }
            $importProcess.Dispose()
        }
    }
    $importOutState = Read-GodotLogTextState $importOut
    $importErrState = Read-GodotLogTextState $importErr
    $logReadOk = [bool]$importOutState.Ok -and [bool]$importErrState.Ok
    $importText = $importOutState.Text + "`n" + $importErrState.Text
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
    if (-not $logReadOk) {
        $decision.Accepted = $false
        $decision.Reason = 'log-unreadable'
    }
    $decision | Add-Member -NotePropertyName LogReadOk -NotePropertyValue $logReadOk
    $decision | Add-Member -NotePropertyName Cancelled -NotePropertyValue $cancelled
    $decision | Add-Member -NotePropertyName Killed -NotePropertyValue $killed
    $decision | Add-Member -NotePropertyName LogDirectory -NotePropertyValue $LogDirectory
    $decision | Add-Member -NotePropertyName Output -NotePropertyValue $importText
    $decision | Add-Member -NotePropertyName OutputPath -NotePropertyValue $importOut
    return $decision
}
