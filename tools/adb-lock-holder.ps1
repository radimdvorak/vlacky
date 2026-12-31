# Lock holder process for the Python device commands (Stage D2).
# Dot-sources adb-lock-common.ps1 and acquires the per-device ADB locks in
# tools/adb-lock-common.ps1, so exactly one lock protocol exists and the
# unchanged PowerShell scripts honour locks held for Python runs (and the
# other way round). The holder process is the recorded lock owner: it
# reports the outcome as one JSON line on stdout, then holds the locks
# until its stdin closes (or a "release" line arrives) and releases them
# in finally. If the Python parent dies, its pipe closes and the locks
# are released; if the holder itself dies, the lock records go stale and
# the next contender reclaims them after verifying PID + start time.
[CmdletBinding()]
param(
    # Comma-separated serials in the order to lock. One string parameter
    # (not [string[]]) so native argv binding from Python/WSL cannot
    # mis-split it; device serials never contain commas.
    [Parameter(Mandatory)][string]$Serial,
    [string]$TempRoot = ''
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\adb-lock-common.ps1"
$locks = @()
try {
    foreach ($serial in @($Serial -split ',' | Where-Object { $_ })) {
        if ($TempRoot) {
            $locks += Enter-AdbDeviceLock -Serial $serial -TempRoot $TempRoot
        } else {
            $locks += Enter-AdbDeviceLock -Serial $serial
        }
    }
    $payload = [ordered]@{
        ok = $true
        locks = @($locks | ForEach-Object {
            [ordered]@{
                serial = $_.Serial
                path = $_.Path
                pid = $_.ProcessId
                start_time = $_.StartTime
                token = $_.Token
                reentrant = [bool]$_.Reentrant
                reclaimed = $_.Reclaimed
            }
        })
    }
    Write-Output ($payload | ConvertTo-Json -Compress -Depth 4)
    [Console]::Out.Flush()
    while ($true) {
        $line = [Console]::In.ReadLine()
        if ($null -eq $line -or $line -eq 'release') { break }
    }
} catch {
    Write-Output ([ordered]@{ ok = $false; error = $_.Exception.Message } | ConvertTo-Json -Compress)
    [Console]::Out.Flush()
    exit 3
} finally {
    for ($index = $locks.Count - 1; $index -ge 0; $index--) {
        Exit-AdbDeviceLock $locks[$index]
    }
}
