[CmdletBinding()]
param(
    [string]$Device,
    [string]$Godot = $env:GODOT_CONSOLE, [string]$Jdk, [string]$Sdk,
    # Reuse an already built walk-probe APK for repeat measurements.
    [string]$Apk,
    [switch]$KeepInstalled,
    [ValidateRange(60, 1200)][int]$TimeoutSeconds = 600
)
# Character Art VI-A walk benchmark on Android: 90 walking figures, A/B/B/A
# over the walk switch, churn + orbit + close-up segments. Requires an
# explicit device and -KeepInstalled (the benchmark package stays installed
# and is only updated in place); run only when the lead supplies -Device.
if (-not $Device) { throw 'Chůzový benchmark vyžaduje -Device <id zařízení>.' }
if (-not $KeepInstalled) { throw 'Chůzový benchmark vyžaduje -KeepInstalled.' }
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\android-common.ps1"
$tools = Resolve-AndroidTools $Godot $Jdk $Sdk
$target = @(Get-AdbTarget $tools.Adb $Device)
function Read-WalkAdb([string[]]$AdbArguments, [switch]$Optional) {
    $previousPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $captured = @(& $tools.Adb @target @AdbArguments 2>&1)
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previousPreference }
    if ($code -ne 0 -and -not $Optional) { throw "ADB měření chůze selhalo: $($captured -join ' ')" }
    return @($captured | ForEach-Object { "$_" })
}
$directory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-walk-probe-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $directory | Out-Null
Write-Output "Měření chůze a sestavení: $directory"
if (-not $Apk) {
    $Apk = Join-Path $directory 'walk.apk'
    & "$PSScriptRoot\android.ps1" -Release -WalkProbe -Godot $tools.Godot -Jdk $tools.Jdk -Sdk $tools.Sdk -Output $Apk *> (Join-Path $directory 'build.log')
}
$package = 'cz.vlacky.hra.benchmark'
$badging = & (Join-Path $tools.BuildTools 'aapt.exe') dump badging $Apk
if ($LASTEXITCODE -or -not ($badging -match "^package: name='$([regex]::Escape($package))' ")) { throw 'Měření chůze přijímá pouze oddělené benchmark APK.' }
Invoke-Checked $tools.Adb ($target + @('install', '--no-incremental', '-r', $Apk))
Invoke-Checked $tools.Adb ($target + @('shell', 'am', 'force-stop', $package))
Invoke-Checked $tools.Adb ($target + @('shell', 'am', 'start', '-n', "$package/com.godot.game.GodotAppLauncher"))
$appProcessId = ''
for ($attempt = 0; $attempt -lt 20; $attempt++) {
    $appProcessId = ((Read-WalkAdb @('shell', 'pidof', $package) -Optional | Where-Object { $_ -match '^\d+$' }) -join '').Trim()
    if ($appProcessId -match '^\d+$') { break }
    Start-Sleep -Milliseconds 250
}
if ($appProcessId -notmatch '^\d+$') { throw "Měřicí aplikace neběží. Logy: $directory" }
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
$seen = 0
$closeupDone = $false
try {
    do {
        $log = @(Read-WalkAdb @('logcat', '-d', "--pid=$appProcessId", '-v', 'brief', '-s', 'godot:I'))
        $log | Set-Content -LiteralPath (Join-Path $directory 'godot.log') -Encoding UTF8
        $bench = @($log | Where-Object { $_ -match 'WALKBENCH \{' })
        if ($bench.Count -gt $seen) { $bench | Select-Object -Skip $seen | Write-Output; $seen = $bench.Count }
        if (-not $closeupDone -and ($log -match 'WALKPROBE_CLOSEUP')) {
            $remote = '/data/local/tmp/vlacky-walk-closeup.png'
            Read-WalkAdb @('shell', 'screencap', '-p', $remote) -Optional | Out-Null
            Read-WalkAdb @('pull', $remote, (Join-Path $directory 'closeup.png')) -Optional | Out-Null
            Read-WalkAdb @('shell', 'rm', $remote) -Optional | Out-Null
            $closeupDone = $true
            Write-Output "Close-up snímek: $(Join-Path $directory 'closeup.png')"
        }
        if ($log -match 'SCRIPT ERROR:') { throw "Měření chůze ohlásilo chybu skriptu. Logy: $directory" }
        if ($log -match 'WALKPROBE_DONE') { break }
        if ((Get-Date) -ge $deadline) { throw "Měření chůze překročilo časový limit. Logy: $directory" }
        Start-Sleep -Seconds 2
    } while ($true)
    $results = @($bench | ForEach-Object { ($_ -replace '^.*?WALKBENCH ', '') | ConvertFrom-Json })
    if ($results.Count -eq 0) { throw "Měření chůze nevrátilo žádné segmenty. Logy: $directory" }
    $allocErrors = @($log | Where-Object { $_ -match 'Too many instances|instance uniform|global_shader_parameters_instance_allocate' }).Count
    $results | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $directory 'results.json') -Encoding UTF8
    Write-Output "Výsledky a logy: $directory (segmentů $($results.Count), chyb alokace instance uniformů: $allocErrors)"
    $results | Format-Table label, walk_on, ms_p50, ms_p95, ms_p99, view_sync_ms_p50, model_lod_update_ms_p50, main_update_ms_p50, slots_max, holders_per_sec, restores_per_sec, destroyed_per_sec, travelled_m, walkers_rendered, walkers_animated_max -AutoSize | Out-String | Write-Output
    # A run with instance-uniform allocation errors, or with no figure
    # animated in an enabled segment, proves nothing — fail loudly instead
    # of reporting the numbers as a successful measurement.
    if ($allocErrors -gt 0) { throw "Měření chůze hlásí $allocErrors chyb alokace instance uniformů. Logy: $directory" }
    $deadSegments = @($results | Where-Object { $_.walk_on -eq $true -and ($_.slots_max -eq 0 -or $_.walkers_animated_max -eq 0) })
    if ($deadSegments.Count -gt 0) { throw "Zapnuté segmenty bez jediné animované postavičky: $($deadSegments.label -join ', '). Logy: $directory" }
} finally {
    Invoke-Checked $tools.Adb ($target + @('shell', 'am', 'force-stop', $package)) -ErrorAction SilentlyContinue
}
