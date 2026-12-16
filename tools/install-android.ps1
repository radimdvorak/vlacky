[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Apk,
    [string]$Device, [string]$Sdk, [string]$Godot=$env:GODOT_CONSOLE,
    # Explicit one-time migration: back up and validate the old debug world before reinstalling.
    [switch]$MigrateDebug
)
. "$PSScriptRoot\android-common.ps1"
$apkPath = (Resolve-Path -LiteralPath $Apk -ErrorAction Stop).Path
$sdkHome = @($Sdk, $env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk") | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'platform-tools\adb.exe')) } | Select-Object -First 1
# SDK adb only: another adb from PATH restarts the server and drops wireless devices.
if (-not $sdkHome) { throw 'Android SDK adb not found (pass -Sdk or set ANDROID_HOME/ANDROID_SDK_ROOT; PATH adb is never used).' }
$adb = Join-Path $sdkHome 'platform-tools\adb.exe'
$buildTools = if ($sdkHome -and (Test-Path -LiteralPath (Join-Path $sdkHome 'build-tools'))) {
    Get-ChildItem -LiteralPath (Join-Path $sdkHome 'build-tools') -Directory | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
}
if ($buildTools) {
    $badging = & (Join-Path $buildTools.FullName 'aapt.exe') dump badging $apkPath
    if ($LASTEXITCODE -or -not ($badging -match "^package: name='cz\.vlacky\.hra' ")) { throw 'APK není platná aplikace Vláčky; instalace se neprovede.' }
} elseif ($MigrateDebug) { throw 'Migrace vyžaduje Android SDK build-tools pro ověření identity APK před odinstalací.' }
$target = @(Get-AdbTarget $adb $Device)
$serial = $target[1]
if ($serial -notmatch '^[a-zA-Z0-9_.:-]+$') { throw 'Neplatný identifikátor zařízení.' }
$adbLock = Enter-AdbDeviceLock -Serial $serial
try {
$oldPreference = $ErrorActionPreference
try {
    $ErrorActionPreference = 'Continue'
    $result = & $adb @target install -r $apkPath 2>&1
    $installed = $LASTEXITCODE -eq 0
} finally { $ErrorActionPreference = $oldPreference }
if (-not $installed -and -not $MigrateDebug) {
    Write-Output $result
    throw 'Instalace selhala; nic se neodinstalovalo. Při přechodu z debug podpisu použijte výslovně -MigrateDebug -Godot C:\cesta\Godot_console.exe.'
}
if (-not $installed) {
    if (($result -join "`n") -notmatch 'INSTALL_FAILED_UPDATE_INCOMPATIBLE') { throw "Instalace selhala z jiného důvodu; migrace se neprovede: $result" }
    if (-not $Godot) { throw 'Migrace vyžaduje -Godot pro úplné ověření zálohy kolejiště.' }
    $backupDirectory = Join-Path $env:LOCALAPPDATA ('Vlacky\backups\' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8))
    New-Item -ItemType Directory -Force -Path $backupDirectory | Out-Null
    $backupPath = Join-Path $backupDirectory 'world.json'
    # Stop the old process before the copy: no autosave may race the backup.
    Invoke-Checked $adb ($target + @('shell','am','force-stop',$AndroidPackage))
    $found = $false
    foreach ($source in @('files/world.json', 'files/world.json.bak')) {
        $start = New-Object Diagnostics.ProcessStartInfo
        $start.FileName = $adb
        $start.Arguments = "-s $serial exec-out run-as $AndroidPackage cat $source"
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $process = [Diagnostics.Process]::Start($start)
        $file = [IO.File]::Create($backupPath)
        try { $process.StandardOutput.BaseStream.CopyTo($file) } finally { $file.Dispose() }
        $errorText = $process.StandardError.ReadToEnd()
        $process.WaitForExit()
        if ($process.ExitCode -ne 0 -or (Get-Item -LiteralPath $backupPath).Length -eq 0) { continue }
        & $Godot --headless --path (Split-Path -Parent $PSScriptRoot) --script res://tools/validate-world.gd -- $backupPath
        if ($LASTEXITCODE -eq 0) { $found = $true; break }
    }
    if (-not $found) { throw 'Nepodařilo se vytvořit platnou zálohu ladicí aplikace. Původní aplikace se neodinstalovala.' }
    Write-Output "Ověřená záloha kolejiště: $backupPath"
    # Only this explicit switch permits uninstall, and only after a validated durable backup.
    Invoke-Checked $adb ($target + @('uninstall',$AndroidPackage))
    try {
        Invoke-Checked $adb ($target + @('install',$apkPath))
        $external = "/sdcard/Android/data/$AndroidPackage/files"
        Invoke-Checked $adb ($target + @('shell','mkdir','-p',$external))
        Invoke-Checked $adb ($target + @('push',$backupPath,"$external/vlacky-import.json"))
    } catch { throw "Migrace nebyla dokončena. Záloha zůstává v $backupPath. $($_.Exception.Message)" }
}
Invoke-Checked $adb ($target + @('shell','monkey','-p',$AndroidPackage,'-c','android.intent.category.LAUNCHER','1'))
Write-Output 'Nainstalováno a spuštěno. Běžná aktualizace zachovává data aplikace.'
} finally {
    Exit-AdbDeviceLock $adbLock
}
