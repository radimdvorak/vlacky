# Narrow Win32 adapter for the Python test runner (tools/vlacky_runner.py).
# PowerShell stays the default runner; this script only owns one Godot
# process tree per invocation using the verified helpers in
# tests/godot-import.ps1 (job object with KILL_ON_JOB_CLOSE, CIM/WMI
# descendant tracking, Stop-GodotProcessTree). Python launches it, polls
# a control file to request termination, and reads a result JSON file.
# ASCII only on purpose: Windows PowerShell 5.1 reads BOM-less scripts
# as ANSI, and this file needs no non-ASCII text.
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Suite', 'Import', 'ProcessScan', 'Script')]
    [string]$Mode,
    [string]$Godot = '',
    [string]$ProjectRoot = '',
    [string]$LogDirectory = '',
    [string]$SuiteName = '',
    [string]$ControlPath = '',
    [string]$ResultPath = '',
    [string]$SpecPath = '',
    [int]$TimeoutSeconds = 30,
    [switch]$Smoke
)

function Write-SupervisorResult([hashtable]$Data) {
    if (-not $ResultPath) { return }
    $json = ($Data | ConvertTo-Json -Depth 6)
    [IO.File]::WriteAllText($ResultPath, $json, [Text.UTF8Encoding]::new($false))
}

if ($Mode -eq 'ProcessScan') {
    $scanResult = [ordered]@{ Verified = $false; Reason = 'process scan unavailable'; Processes = @() }
    try {
        try {
            $processes = @(Get-CimInstance -ClassName Win32_Process -Property ProcessId, ParentProcessId, Name, CommandLine -ErrorAction Stop)
        } catch {
            $processes = @(Get-WmiObject -Class Win32_Process -Property ProcessId, ParentProcessId, Name, CommandLine -ErrorAction Stop)
        }
        $list = [Collections.Generic.List[object]]::new()
        foreach ($proc in $processes) {
            $list.Add([ordered]@{
                ProcessId = [int]$proc.ProcessId
                ParentProcessId = [int]$proc.ParentProcessId
                Name = [string]$proc.Name
                CommandLine = [string]$proc.CommandLine
            })
        }
        $scanResult.Verified = $true
        $scanResult.Reason = ''
        $scanResult.Processes = $list.ToArray()
    } catch {
        $scanResult.Reason = 'process scan unavailable: ' + $_.Exception.Message
    }
    Write-SupervisorResult $scanResult
    if ($scanResult.Verified) { exit 0 }
    exit 1
}

. (Join-Path $ProjectRoot 'tests\godot-import.ps1')

function ConvertTo-CommandLineArg([string]$Value) {
    if ($Value -eq '') { return '""' }
    if ($Value -notmatch '[\s"]') { return $Value }
    $escaped = $Value -replace '"', '\"'
    $escaped = $escaped -replace '(\\+)$', '$1$1'
    return '"' + $escaped + '"'
}

if ($Mode -eq 'Script') {
    # Stage C one-shot Godot command (simulations, probe, captures).
    # Python writes the whole argv as a JSON spec in the run directory;
    # this branch only owns the verified process tree: launch, stop on
    # the Python control file / spec timeout / an engine-error line in
    # stderr (the PowerShell simulations stop early the same way), then
    # report the verified outcome. The stop always goes through the
    # verified Stop-TrackedProcess sweep, never a bare PID kill.
    try {
        if (-not $SpecPath -or -not (Test-Path -LiteralPath $SpecPath)) {
            throw 'Script mode requires -SpecPath with an existing spec file.'
        }
        $spec = Get-Content -LiteralPath $SpecPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $quotedArgs = @()
        foreach ($arg in @($spec.ArgumentList)) {
            $quotedArgs += ConvertTo-CommandLineArg ([string]$arg)
        }
        $specTimeout = 0
        try { $specTimeout = [int]$spec.TimeoutSeconds } catch { $specTimeout = 0 }
        $tracked = Start-TrackedProcess @{ FilePath = [string]$spec.FilePath; ArgumentList = $quotedArgs; WorkingDirectory = [string]$spec.WorkingDirectory; NoNewWindow = $true; RedirectStandardOutput = [string]$spec.RedirectStandardOutput; RedirectStandardError = [string]$spec.RedirectStandardError }
        $ready = [ordered]@{ pid = $tracked.Process.Id; job_assigned = [bool]$tracked.JobAssigned }
        Write-Output ($ready | ConvertTo-Json -Compress)
        [Console]::Out.Flush()
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $forced = $false
        $forcedReason = ''
        while ($true) {
            Update-TrackedProcess $tracked
            if ($tracked.Process.HasExited) { break }
            if ($ControlPath -and (Test-Path -LiteralPath $ControlPath)) { $forced = $true; $forcedReason = 'control'; break }
            if ($specTimeout -gt 0 -and $watch.Elapsed.TotalSeconds -gt $specTimeout) { $forced = $true; $forcedReason = 'timeout'; break }
            try {
                $errText = ''
                if (Test-Path -LiteralPath ([string]$spec.RedirectStandardError)) {
                    $errText = [IO.File]::ReadAllText([string]$spec.RedirectStandardError)
                }
                if ((Get-GodotEngineErrorLines $errText).Count -gt 0) { $forced = $true; $forcedReason = 'engine-error'; break }
            } catch { }
            $null = $tracked.Process.WaitForExit(50)
        }
        $jobAssigned = [bool]$tracked.JobAssigned
        $treeStopped = Stop-TrackedProcess $tracked 5000
        $exitCode = $null
        try {
            if ($tracked.Process.HasExited) { $exitCode = $tracked.Process.ExitCode }
        } catch { }
        Write-SupervisorResult ([ordered]@{
            pid = $tracked.Process.Id
            job_assigned = $jobAssigned
            tree_stopped = [bool]$treeStopped
            forced = [bool]$forced
            forced_reason = $forcedReason
            exit_code = $exitCode
        })
        try { $tracked.Process.Dispose() } catch { }
        if ($forced) { exit 124 }
        if ($null -eq $exitCode) { exit 1 }
        exit $exitCode
    } catch {
        Write-SupervisorResult ([ordered]@{ tree_stopped = $false; forced = $true; forced_reason = 'supervisor-error'; exit_code = $null; error = $_.Exception.Message })
        exit 1
    }
}

if ($Mode -eq 'Import') {
    try {
        $scan = Get-GodotProjectScan $ProjectRoot
        $decision = Invoke-GodotImportCache -Godot $Godot -ProjectRoot $ProjectRoot -ImportPaths @($scan.ImportFiles) -LogDirectory $LogDirectory -TimeoutSeconds $TimeoutSeconds -ControlPath $ControlPath
        $outputLines = @(([string]$decision.Output) -split "`r?`n")
        $wasCancelled = $false
        try { $wasCancelled = [bool]$decision.Cancelled } catch { }
        $payload = [ordered]@{
            Accepted = ([bool]$decision.Accepted -and -not $wasCancelled)
            Cancelled = $wasCancelled
            Reason = $(if ($wasCancelled) { 'cancelled' } else { [string]$decision.Reason })
            TimedOut = [bool]$decision.TimedOut
            LogReadOk = $(try { [bool]$decision.LogReadOk } catch { $true })
            ExitCode = $decision.ExitCode
            ErrorLines = @($decision.ErrorLines)
            MissingCache = @($decision.MissingCache)
            CacheStable = [bool]$decision.CacheStable
            ProcessTreeStopped = [bool]$decision.ProcessTreeStopped
            Phase = [ordered]@{
                Complete = [bool]$decision.Phase.Complete
                LayoutDone = [bool]$decision.Phase.LayoutDone
                ReimportDone = [bool]$decision.Phase.ReimportDone
                FirstScanDone = [bool]$decision.Phase.FirstScanDone
                Unfinished = @($decision.Phase.Unfinished)
                Completed = @($decision.Phase.Completed)
            }
            OutputTail = @($outputLines | Select-Object -Last 25)
            LogDirectory = [string]$LogDirectory
        }
        Write-SupervisorResult $payload
        if ($payload.Accepted) { exit 0 }
        exit 1
    } catch {
        Write-SupervisorResult ([ordered]@{ Accepted = $false; Reason = 'supervisor-error'; Error = $_.Exception.Message })
        exit 1
    }
}

# Suite mode: run one Godot suite to completion or until the Python
# runner creates the control file (timeout/interruption) or our own
# timeout cap expires. The stop always goes through the verified
# Stop-TrackedProcess sweep, never a bare PID kill.
try {
    $engineLog = Join-Path $LogDirectory ($SuiteName + '.log')
    $suiteOut = Join-Path $LogDirectory ($SuiteName + '.out')
    $suiteErr = Join-Path $LogDirectory ($SuiteName + '.err')
    $arguments = @('--headless', '--path', ('"{0}"' -f $ProjectRoot), '--log-file', ('"{0}"' -f $engineLog), '--script', "res://tests/${SuiteName}_test.gd")
    if ($Smoke) { $arguments += @('--', '--smoke') }
    $tracked = Start-TrackedProcess @{ FilePath = $Godot; ArgumentList = $arguments; WorkingDirectory = $ProjectRoot; NoNewWindow = $true; RedirectStandardOutput = $suiteOut; RedirectStandardError = $suiteErr }
    $ready = [ordered]@{ pid = $tracked.Process.Id; job_assigned = [bool]$tracked.JobAssigned }
    Write-Output ($ready | ConvertTo-Json -Compress)
    [Console]::Out.Flush()
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $forced = $false
    $forcedReason = ''
    while ($true) {
        Update-TrackedProcess $tracked
        if ($tracked.Process.HasExited) { break }
        if ($ControlPath -and (Test-Path -LiteralPath $ControlPath)) { $forced = $true; $forcedReason = 'control'; break }
        if ($watch.Elapsed.TotalSeconds -gt $TimeoutSeconds) { $forced = $true; $forcedReason = 'timeout'; break }
        $null = $tracked.Process.WaitForExit(50)
    }
    $jobAssigned = [bool]$tracked.JobAssigned
    $treeStopped = Stop-TrackedProcess $tracked 5000
    $exitCode = $null
    try {
        if ($tracked.Process.HasExited) { $exitCode = $tracked.Process.ExitCode }
    } catch { }
    Write-SupervisorResult ([ordered]@{
        pid = $tracked.Process.Id
        job_assigned = $jobAssigned
        tree_stopped = [bool]$treeStopped
        forced = [bool]$forced
        forced_reason = $forcedReason
        exit_code = $exitCode
    })
    try { $tracked.Process.Dispose() } catch { }
    if ($forced) { exit 124 }
    if ($null -eq $exitCode) { exit 1 }
    exit $exitCode
} catch {
    Write-SupervisorResult ([ordered]@{ tree_stopped = $false; forced = $true; forced_reason = 'supervisor-error'; exit_code = $null; error = $_.Exception.Message })
    exit 1
}
