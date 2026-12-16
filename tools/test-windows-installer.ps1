[CmdletBinding()]
param([Parameter(Mandatory)][string]$SourceDirectory, [string]$Godot=$env:GODOT_CONSOLE)
. "$PSScriptRoot\android-common.ps1"
if (-not $Godot) {
    $machineConfig = Join-Path $env:LOCALAPPDATA 'Vlacky\android-tools.json'
    if (Test-Path -LiteralPath $machineConfig) { $Godot = (Get-Content -LiteralPath $machineConfig -Raw -Encoding UTF8 | ConvertFrom-Json).Godot }
}
if (-not $Godot) { $Godot = Get-Command godot, godot4 -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source }
if (-not $Godot) { throw 'Pro ověření aktualizace předejte -Godot nebo nastavte GODOT_CONSOLE.' }
$root = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-installer-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
$testId = [guid]::NewGuid()
$payload = Join-Path $root 'payload'
Copy-Item -LiteralPath $SourceDirectory -Destination $payload -Recurse
$installDir = Join-Path $root 'installed game'
$menuDir = Join-Path $root 'start menu'
$canaryDir = Join-Path $root 'user data'
New-Item -ItemType Directory -Path $installDir,$canaryDir | Out-Null
Write-Utf8 (Join-Path $installDir 'keep-user-file.txt') 'Keep me through upgrade and uninstall.'
$canary = Join-Path $canaryDir 'world.json'
Write-Utf8 $canary '{"installer_test":"saved world must survive"}'
$canaryHash = (Get-FileHash -LiteralPath $canary).Hash
$old = Join-Path $root 'old.msi'
$new = Join-Path $root 'new.msi'
& "$PSScriptRoot\windows-installer.ps1" -SourceDirectory $payload -Version '0.0.2' -Output $old -TestId $testId
Write-Utf8 (Join-Path $payload 'CTI-ME.txt') 'Changed content in the upgraded installer.'
& "$PSScriptRoot\windows-installer.ps1" -SourceDirectory $payload -Version '0.0.3' -Output $new -TestId $testId
$installer = New-Object -ComObject WindowsInstaller.Installer
function Read-MsiProperty([string]$Path,[string]$Name) {
    $db = $installer.OpenDatabase($Path,0)
    $view = $db.OpenView("SELECT ``Value`` FROM ``Property`` WHERE ``Property`` = '$Name'")
    $null = $view.Execute()
    $record = $view.Fetch()
    try { return $record.StringData(1) } finally {
        foreach ($com in @($record,$view,$db)) { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($com) }
    }
}
function Run-Msi([string]$Arguments,[string]$Name,[int]$Expected=0) {
    $log = Join-Path $root "$Name.log"
    $tracked = Start-TrackedProcess @{ FilePath = "$env:SystemRoot\System32\msiexec.exe"; ArgumentList = "$Arguments /qn /norestart REBOOT=ReallySuppress /L*v `"$log`""; WindowStyle = 'Hidden' }
    $process = $tracked.Process
    $finalStopped = $false
    try {
        $deadline = [DateTime]::UtcNow.AddSeconds(60)
        $exited = $false
        while ($true) {
            if ($process.HasExited) { $exited = $true; break }
            if ([DateTime]::UtcNow -ge $deadline) { break }
            Update-TrackedProcess $tracked
            if ($process.WaitForExit(250)) { $exited = $true; break }
        }
        if (-not $exited) {
            $finalStopped = $true
            $null = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000
            throw "Instalace překročila 60 s; log: $log"
        }
        $process.WaitForExit()
        $msiExit = $process.ExitCode
        $finalStopped = $true
        $stopOk = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000
        if (-not $stopOk) { Write-Warning ("msiexec process tree for $Name could not be confirmed stopped.") }
        if ($msiExit -ne $Expected) { throw "$Name skončilo kódem $msiExit, očekáváno $Expected. Log: $log" }
    } finally {
        if (-not $finalStopped) { $null = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000 }
        $process.Dispose()
    }
}
function Assert([bool]$Condition,[string]$Message) { if (-not $Condition) { throw $Message }; Write-Output "OK: $Message" }
function Get-ProductState([string]$Code) {
    return $installer.GetType().InvokeMember('ProductState',[Reflection.BindingFlags]::GetProperty,$null,$installer,@($Code.PSObject.BaseObject))
}
$oldCode = Read-MsiProperty $old 'ProductCode'
$newCode = Read-MsiProperty $new 'ProductCode'
$name = Read-MsiProperty $new 'ProductName'
if ($name -ne "VlackyInstallerTest-$testId") { throw 'Test odmítl produkční identitu.' }
try {
    Run-Msi "/i `"$old`" INSTALLDIR=`"$installDir`" MENUFOLDER=`"$menuDir`"" 'install'
    Assert ((Get-ProductState $oldCode) -eq 5) 'Instalace je registrovaná pro aktuálního uživatele.'
    Assert (Test-Path -LiteralPath (Join-Path $menuDir "$name.lnk")) 'Zástupce v nabídce Start vznikl.'
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut((Join-Path $menuDir "$name.lnk"))
    Assert ($shortcut.TargetPath -eq (Join-Path $installDir 'Vlacky.exe')) 'Zástupce spouští nainstalovanou hru.'
    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($shortcut)
    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell)
    $probeLog = Join-Path $root 'updater.log'
    $probeOutput = Join-Path $root 'updater-output.txt'
    $probeError = Join-Path $root 'updater-error.txt'
    $projectRoot = Split-Path -Parent $PSScriptRoot
    $probeArguments = "--headless --path `"$projectRoot`" --script res://tools/windows-updater-probe.gd -- `"$new`" `"$root`" `"$probeLog`""
    $probeTracked = Start-TrackedProcess @{ FilePath = $Godot; ArgumentList = $probeArguments; WindowStyle = 'Hidden'; RedirectStandardOutput = $probeOutput; RedirectStandardError = $probeError }
    $probe = $probeTracked.Process
    $probeStopped = $false
    try {
        $deadline = [DateTime]::UtcNow.AddSeconds(60)
        $exited = $false
        while ($true) {
            if ($probe.HasExited) { $exited = $true; break }
            if ([DateTime]::UtcNow -ge $deadline) { break }
            Update-TrackedProcess $probeTracked
            if ($probe.WaitForExit(250)) { $exited = $true; break }
        }
        if (-not $exited) {
            $probeStopped = $true
            $null = Stop-TrackedProcess $probeTracked -TimeoutMilliseconds 5000
            throw "Test aktualizace překročil 60 s; logy: $root"
        }
        $probe.WaitForExit()
        $probeExit = $probe.ExitCode
        $probeStopped = $true
        $stopOk = Stop-TrackedProcess $probeTracked -TimeoutMilliseconds 5000
        if (-not $stopOk) { Write-Warning ("Updater probe process tree (PID {0}) could not be confirmed stopped." -f $probe.Id) }
        if ($probeExit -ne 0) { throw "Aktualizace přes Godot selhala ($probeExit); logy: $root" }
    } finally {
        if (-not $probeStopped) { $null = Stop-TrackedProcess $probeTracked -TimeoutMilliseconds 5000 }
        $probe.Dispose()
    }
    Assert ($true) 'Stažené MSI z cesty s mezerami a diakritikou se nainstalovalo přímo přes aktualizátor hry.'
    Assert ((Get-ProductState $oldCode) -eq -1 -and (Get-ProductState $newCode) -eq 5) 'Aktualizace nahradila starý produkt jedinou novou instalací.'
    foreach ($file in (Get-ChildItem -LiteralPath $payload -Recurse -File)) {
        $relative = $file.FullName.Substring($payload.Length+1)
        Assert ((Get-FileHash -LiteralPath (Join-Path $installDir $relative)).Hash -eq (Get-FileHash -LiteralPath $file.FullName).Hash) "Nainstalovaný obsah odpovídá: $relative"
    }
    Run-Msi "/i `"$old`" INSTALLDIR=`"$installDir`" MENUFOLDER=`"$menuDir`"" 'downgrade' 1603
    Assert ((Get-ProductState $newCode) -eq 5) 'Pokus o starší verzi zachoval novější instalaci.'
    Run-Msi "/x $newCode" 'uninstall'
    Assert ((Get-ProductState $newCode) -eq -1) 'Odinstalace odstranila registraci produktu.'
    Assert (-not (Test-Path -LiteralPath (Join-Path $installDir 'Vlacky.exe'))) 'Odinstalace odstranila soubory hry.'
    Assert (-not (Test-Path -LiteralPath $menuDir)) 'Odinstalace odstranila zástupce i prázdnou složku nabídky Start.'
    Assert (Test-Path -LiteralPath (Join-Path $installDir 'keep-user-file.txt')) 'Odinstalace zachovala cizí uživatelský soubor.'
    Assert ((Get-FileHash -LiteralPath $canary).Hash -eq $canaryHash) 'Uložená data přežila instalaci, aktualizaci i odinstalaci beze změny.'
    Assert (-not (Test-Path -LiteralPath "HKCU:\Software\VlackyInstallerTest-$testId\Installer\Components")) 'Odinstalace odstranila značky komponent.'
} finally {
    # Only our unique test products may be removed; never the production game.
    foreach ($code in @($oldCode,$newCode)) {
        if ((Get-ProductState $code) -eq 5) { Run-Msi "/x $code" ('cleanup-'+$code.Trim('{}')) }
    }
    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($installer)
}
Write-Output "Windows installer smoke OK. Logy: $root"
