# Shared per-device ADB benchmark lock. Offline-testable: no adb calls here.
# One lock file per device serial in %TEMP%\vlacky-adb-lock-<safe serial>.
# Stale locks are reclaimed after verifying the recorded PID and process start time.
$script:AdbLockTokenEnv = 'VLACKY_ADB_LOCK_TOKEN'

function Get-AdbLockPath {
    param([Parameter(Mandatory)][string]$Serial, [string]$TempRoot = '')
    if (-not $Serial) { throw 'ADB lock requires a non-empty device serial.' }
    if (-not $TempRoot) { $TempRoot = [IO.Path]::GetTempPath() }
    $safe = $Serial -replace '[^A-Za-z0-9_.-]', '_'
    if (-not $safe) { throw 'ADB lock serial has no usable filename characters.' }
    return (Join-Path ([IO.Path]::GetFullPath($TempRoot)) ("vlacky-adb-lock-$safe"))
}

function Get-AdbLockProcessStartTime {
    param([int]$ProcessId)
    if ($ProcessId -le 0) { return $null }
    try {
        $process = Get-Process -Id $ProcessId -ErrorAction Stop
        return $process.StartTime.ToUniversalTime().ToString('o', [Globalization.CultureInfo]::InvariantCulture)
    } catch {
        return $null
    }
}

function Test-AdbLockOwnerAlive {
    param([int]$ProcessId, [string]$StartTime)
    if ($ProcessId -le 0 -or -not $StartTime) { return $false }
    $actual = Get-AdbLockProcessStartTime $ProcessId
    if (-not $actual) { return $false }
    try {
        $expected = [DateTime]::Parse($StartTime, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)
        $got = [DateTime]::Parse($actual, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)
        return ([Math]::Abs(($got.ToUniversalTime() - $expected.ToUniversalTime()).TotalSeconds) -le 0.05)
    } catch {
        return $false
    }
}

function Read-AdbLockRecord {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try {
        $record = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) | ConvertFrom-Json
        if ($null -eq $record) { return $null }
        return [pscustomobject]@{
            Serial = [string]$record.serial
            ProcessId = [int]$record.pid
            StartTime = [string]$record.start_time
            Token = [string]$record.token
            CreatedAt = [string]$record.created_at
        }
    } catch {
        return $null
    }
}

function Get-AdbLockMutexName {
    param([Parameter(Mandatory)][string]$Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes(([IO.Path]::GetFullPath($Path)).ToLowerInvariant())
        $hash = ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLowerInvariant().Substring(0, 24)
    } finally {
        $sha.Dispose()
    }
    return "vlacky-adb-lock-$hash"
}

# Cross-process mutex serializes the read-check-takeover window of one lock file. A per-file
# mutex is enough: different devices never touch the same lock file and do not block each other.
function Enter-AdbLockMutex {
    param([Parameter(Mandatory)][string]$Path, [int]$TimeoutMilliseconds = 15000)
    $mutex = [Threading.Mutex]::new($false, (Get-AdbLockMutexName $Path))
    $owned = $false
    try {
        try {
            $owned = $mutex.WaitOne($TimeoutMilliseconds)
        } catch [Threading.AbandonedMutexException] {
            # The previous owner died inside the critical section; the mutex is now ours.
            $owned = $true
        }
        if (-not $owned) { throw "Timed out waiting for ADB lock coordination: $Path" }
        return $mutex
    } catch {
        try { $mutex.Dispose() } catch { }
        throw
    }
}

function Exit-AdbLockMutex {
    param($Mutex)
    if ($null -eq $Mutex) { return }
    try { $Mutex.ReleaseMutex() } catch { }
    try { $Mutex.Dispose() } catch { }
}

# Acquire the device lock atomically. Existing locks held by a live owner with matching start time
# fail with a clear message unless the lock token was inherited from the parent process (series
# wrapper calling one-shot benchmark scripts on the same device). Dead or reused-PID locks are
# stale and are replaced. The check/takeover and the final publish happen while holding a named
# cross-process mutex; the lock file is published with an exclusive rename (CreateNew semantics),
# so two simultaneous contenders cannot both acquire or overwrite each other's record.
# Returns a lock object for Exit-AdbDeviceLock; release in try/finally.
function Enter-AdbDeviceLock {
    param(
        [Parameter(Mandatory)][string]$Serial,
        [string]$TempRoot = '',
        [int]$ProcessId = $PID,
        [string]$ProcessStartTime = '',
        [string]$Token = '',
        [string]$InheritedToken = ''
    )
    $path = Get-AdbLockPath -Serial $Serial -TempRoot $TempRoot
    $directory = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    if (-not $ProcessStartTime) { $ProcessStartTime = Get-AdbLockProcessStartTime $ProcessId }
    if (-not $ProcessStartTime) { throw "Cannot read start time of lock owner PID $ProcessId; refusing to create lock $path." }
    if (-not $Token) { $Token = [guid]::NewGuid().ToString('N') }
    if (-not $InheritedToken -and $env:VLACKY_ADB_LOCK_TOKEN) { $InheritedToken = $env:VLACKY_ADB_LOCK_TOKEN }
    $mutex = Enter-AdbLockMutex -Path $path
    try {
        $reclaimed = $null
        if (Test-Path -LiteralPath $path) {
            $existing = Read-AdbLockRecord -Path $path
            if ($null -ne $existing -and $existing.ProcessId -gt 0 -and (Test-AdbLockOwnerAlive -ProcessId $existing.ProcessId -StartTime $existing.StartTime)) {
                if ($InheritedToken -and $existing.Token -and $existing.Token -eq $InheritedToken) {
                    return [pscustomobject]@{
                        Serial = $Serial
                        Path = $path
                        ProcessId = $existing.ProcessId
                        StartTime = $existing.StartTime
                        Token = $existing.Token
                        Reentrant = $true
                        Reclaimed = $false
                        Owner = $existing
                    }
                }
                $owner = "PID $($existing.ProcessId) started $($existing.StartTime)"
                throw "Device '$Serial' is locked for measurement by another process ($owner; lock $path). Wait for it to finish or choose another device."
            }
            $reclaimed = if ($null -eq $existing) { 'unreadable lock file' } else { "stale lock (PID $($existing.ProcessId) started $($existing.StartTime) is not alive with that start time)" }
            try {
                Remove-Item -LiteralPath $path -Force -ErrorAction Stop
            } catch {
                throw "Cannot reclaim stale ADB lock $path`: $($_.Exception.Message)"
            }
        }
        $record = [ordered]@{
            serial = $Serial
            pid = $ProcessId
            start_time = $ProcessStartTime
            token = $Token
            created_at = [DateTime]::UtcNow.ToString('o', [Globalization.CultureInfo]::InvariantCulture)
        }
        $temp = "$path.$Token.tmp"
        [IO.File]::WriteAllText($temp, ($record | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
        try {
            # File.Move refuses to overwrite: an unexpected existing file is never clobbered.
            [IO.File]::Move($temp, $path)
        } catch {
            throw "Cannot publish ADB lock $path`: $($_.Exception.Message)"
        } finally {
            if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
        }
        $env:VLACKY_ADB_LOCK_TOKEN = $Token
        return [pscustomobject]@{
            Serial = $Serial
            Path = $path
            ProcessId = $ProcessId
            StartTime = $ProcessStartTime
            Token = $Token
            Reentrant = $false
            Reclaimed = $reclaimed
            Owner = $null
        }
    } finally {
        Exit-AdbLockMutex $mutex
    }
}

function Exit-AdbDeviceLock {
    param($Lock)
    if ($null -eq $Lock -or $Lock.Reentrant) { return }
    if ($Lock.Path) {
        $mutex = $null
        try {
            $mutex = Enter-AdbLockMutex -Path $Lock.Path -TimeoutMilliseconds 5000
            if (Test-Path -LiteralPath $Lock.Path -PathType Leaf) {
                $existing = Read-AdbLockRecord -Path $Lock.Path
                if ($null -eq $existing -or $existing.Token -eq $Lock.Token) {
                    Remove-Item -LiteralPath $Lock.Path -Force -ErrorAction SilentlyContinue
                }
            }
        } catch {
            # Release must not throw from a finally block. If the mutex cannot be obtained, leave
            # the timestamped record for stale reclamation instead of racing a concurrent takeover.
        } finally {
            if ($null -ne $mutex) { Exit-AdbLockMutex $mutex }
        }
    }
    if ($env:VLACKY_ADB_LOCK_TOKEN -eq $Lock.Token) {
        Remove-Item Env:\VLACKY_ADB_LOCK_TOKEN -ErrorAction SilentlyContinue
    }
}
