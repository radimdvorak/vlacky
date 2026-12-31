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
    # Other addresses of the same device (adb devices -l). They are not
    # locked; a live lock on any of them refuses the acquire. Checked here
    # because only this side can judge a Windows PID, also for WSL.
    [string]$AliasSerial = '',
    [string]$TempRoot = ''
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\adb-lock-common.ps1"

function Assert-AliasesUnlocked {
    foreach ($alias in @($AliasSerial -split ',' | Where-Object { $_ })) {
        $path = Get-AdbLockPath -Serial $alias -TempRoot $TempRoot
        $record = Read-AdbLockRecord -Path $path
        if ($null -ne $record -and (Test-AdbLockOwnerAlive -ProcessId $record.ProcessId -StartTime $record.StartTime)) {
            throw "Device '$alias' (another connection of the same device) is locked for measurement by another process (PID $($record.ProcessId) started $($record.StartTime); lock $path)."
        }
    }
}

function Write-Answer($Payload) {
    # Pure ASCII, so the console code page cannot damage a path.
    $json = [regex]::Replace(($Payload | ConvertTo-Json -Compress -Depth 4), '[^\x20-\x7E]', { param($match) '\u{0:x4}' -f [int][char]$match.Value })
    Write-Output $json
    [Console]::Out.Flush()
}

$locks = @()
try {
    Assert-AliasesUnlocked
    foreach ($name in @($Serial -split ',' | Where-Object { $_ })) {
        $locks += Enter-AdbDeviceLock -Serial $name -TempRoot $TempRoot
    }
    # Once more under our own locks: an alias may have been locked meanwhile.
    Assert-AliasesUnlocked
    Write-Answer ([ordered]@{
        ok = $true
        locks = @($locks | ForEach-Object {
            [ordered]@{
                serial = $_.Serial
                path = $_.Path
                pid = $_.ProcessId
                start_time = $_.StartTime
                token = $_.Token
                reclaimed = $_.Reclaimed
            }
        })
    })
    while ($true) {
        $line = [Console]::In.ReadLine()
        if ($null -eq $line -or $line -eq 'release') { break }
    }
} catch {
    Write-Answer ([ordered]@{ ok = $false; error = $_.Exception.Message })
    exit 3
} finally {
    for ($index = $locks.Count - 1; $index -ge 0; $index--) {
        Exit-AdbDeviceLock $locks[$index]
    }
}
