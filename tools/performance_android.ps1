[CmdletBinding()]
param(
    [string]$Device, [string]$Godot = $env:GODOT_CONSOLE, [string]$Jdk, [string]$Sdk,
    # Reuse an already built probe APK for repeat measurements.
    [string]$Apk,
    [switch]$KeepInstalled,
    [ValidateRange(30, 300)][int]$TimeoutSeconds = 180,
    [ValidateRange(1, 100)][int]$ExpectedCases = 15
)
. "$PSScriptRoot\android-common.ps1"
$tools = Resolve-AndroidTools $Godot $Jdk $Sdk
$target = @(Get-AdbTarget $tools.Adb $Device)
function Read-ProbeAdb([string[]]$AdbArguments, [switch]$Optional) {
    $previousPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $captured = @(& $tools.Adb @target @AdbArguments 2>&1)
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previousPreference }
    if ($code -ne 0 -and -not $Optional) { throw "ADB measurement failed: $($captured -join ' ')" }
    return @($captured | ForEach-Object { "$_" })
}
$directory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-tablet-probe-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $directory | Out-Null
Write-Output "Měření a sestavení: $directory"
if (-not $Apk) {
    $Apk = Join-Path $directory 'performance.apk'
    & "$PSScriptRoot\android.ps1" -Release -PerformanceProbe -Godot $tools.Godot -Jdk $tools.Jdk -Sdk $tools.Sdk -Output $Apk *> (Join-Path $directory 'build.log')
}
$package = 'cz.vlacky.hra.benchmark'
$badging = & (Join-Path $tools.BuildTools 'aapt.exe') dump badging $Apk
if ($LASTEXITCODE -or -not ($badging -match "^package: name='$([regex]::Escape($package))' ")) { throw 'Měření přijímá pouze oddělené benchmark APK.' }
Invoke-Checked $tools.Adb ($target + @('install', '--no-incremental', '-r', $Apk))
Invoke-Checked $tools.Adb ($target + @('shell', 'am', 'force-stop', $package))
Invoke-Checked $tools.Adb ($target + @('shell', 'am', 'start', '-n', "$package/com.godot.game.GodotAppLauncher"))
$appProcessId = ''
for ($attempt = 0; $attempt -lt 20; $attempt++) {
    $appProcessId = ((Read-ProbeAdb @('shell', 'pidof', $package) -Optional | Where-Object { $_ -match '^\d+$' }) -join '').Trim()
    if ($appProcessId -match '^\d+$') { break }
    Start-Sleep -Milliseconds 250
}
if ($appProcessId -notmatch '^\d+$') { throw "Měřicí aplikace neběží. Logy: $directory" }
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
$seen = 0
try {
    do {
        $log = @(Read-ProbeAdb @('logcat', '-d', "--pid=$appProcessId", '-v', 'brief', '-s', 'godot:I'))
        $log | Set-Content -LiteralPath (Join-Path $directory 'godot.log') -Encoding UTF8
        $bench = @($log | Where-Object { $_ -match 'BENCH \{' })
        if ($bench.Count -gt $seen) { $bench | Select-Object -Skip $seen | Write-Output; $seen = $bench.Count }
        if ($log -match 'SCRIPT ERROR:|ERROR:') { throw "Měření ohlásilo chybu. Logy: $directory" }
        if ($log -match 'PROBE_DONE') { break }
        if ((Get-Date) -ge $deadline) { throw "Měření překročilo časový limit. Logy: $directory" }
        Start-Sleep -Seconds 2
    } while ($true)
    $results = @($bench | ForEach-Object { ($_ -replace '^.*?BENCH ', '') | ConvertFrom-Json })
    if ($results.Count -ne $ExpectedCases) { throw "Neúplné měření: $($results.Count)/$ExpectedCases případů. Logy: $directory" }
    $results | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $directory 'results.json') -Encoding UTF8
    @($log | Where-Object { $_ -match 'PROFILE \{' } | ForEach-Object { ($_ -replace '^.*?PROFILE ', '') | ConvertFrom-Json }) | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $directory 'profile.json') -Encoding UTF8
    Write-Output "Výsledky a logy: $directory"
    Write-Output "APK pro opakování: $Apk"
} finally {
    Read-ProbeAdb @('shell', 'am', 'force-stop', $package) -Optional | Out-Null
    if (-not $KeepInstalled) { Read-ProbeAdb @('uninstall', $package) -Optional | Out-Null }
}
