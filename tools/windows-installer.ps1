[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SourceDirectory,
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][string]$Output,
    # Separate identities let smoke tests exercise Windows Installer without touching the game.
    [guid]$TestId = [guid]::Empty
)
. "$PSScriptRoot\android-common.ps1"
$null = Get-ReleaseCode $Version
$parts = $Version.Split('.')
if ([int]$parts[0] -gt 255 -or [int]$parts[1] -gt 255) { throw 'MSI podporuje hlavní a vedlejší verzi nejvýše 255.' }
$source = (Resolve-Path -LiteralPath $SourceDirectory).Path
$Output = [IO.Path]::GetFullPath($Output)
if ($Output.StartsWith($source.TrimEnd('\') + '\',[StringComparison]::OrdinalIgnoreCase)) { throw 'MSI musí ležet mimo zdrojovou složku hry.' }
if (Test-Path -LiteralPath $Output) { throw "Výstup už existuje: $Output" }
foreach ($required in @('Vlacky.exe', 'Vlacky.pck', 'CTI-ME.txt', 'licenses\Godot.txt', 'licenses\Godot-third-party.txt', 'licenses\Tabler.txt')) {
    if (-not (Test-Path -LiteralPath (Join-Path $source $required) -PathType Leaf)) { throw "Chybí soubor hry: $required" }
}
$stage = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-msi-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Output) | Out-Null
$identity = if ($TestId -eq [guid]::Empty) { 'Vlacky' } else { "VlackyInstallerTest-$TestId" }
$productName = if ($TestId -eq [guid]::Empty) { 'Vláčky' } else { $identity }

function Get-StableGuid([string]$Name) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $bytes = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("cz.vlacky.windows/$identity/$Name")) } finally { $sha.Dispose() }
    $guidBytes = New-Object byte[] 16
    [Array]::Copy($bytes, $guidBytes, 16)
    # Namespaced SHA-256 IDs with UUID v8 variant; stable across builds.
    $guidBytes[7] = ($guidBytes[7] -band 15) -bor 128
    $guidBytes[8] = ($guidBytes[8] -band 63) -bor 128
    return ([guid]::new($guidBytes)).ToString('B').ToUpperInvariant()
}
function Invoke-Com($Object, [string]$Method, [object[]]$Arguments = @()) {
    for ($i = 0; $i -lt $Arguments.Count; $i++) { if ($null -ne $Arguments[$i]) { $Arguments[$i] = $Arguments[$i].PSObject.BaseObject } }
    return $Object.GetType().InvokeMember($Method, [Reflection.BindingFlags]::InvokeMethod, $null, $Object, $Arguments)
}
function Set-Com($Object, [string]$Property, [object[]]$Arguments) {
    for ($i = 0; $i -lt $Arguments.Count; $i++) { if ($null -ne $Arguments[$i]) { $Arguments[$i] = $Arguments[$i].PSObject.BaseObject } }
    $null = $Object.GetType().InvokeMember($Property, [Reflection.BindingFlags]::SetProperty, $null, $Object, $Arguments)
}
function Execute-Sql([string]$Sql, $Record = $null) {
    $view = Invoke-Com $database 'OpenView' @($Sql)
    try { $null = Invoke-Com $view 'Execute' @($Record) } finally { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($view) }
}
function Create-Table([string]$Name, [string]$Columns) { Execute-Sql "CREATE TABLE ``$Name`` ($Columns)" }
function Insert-Row([string]$Table, [string[]]$Columns, [object[]]$Values) {
    $record = Invoke-Com $installer 'CreateRecord' @($Values.Count)
    try {
        for ($i = 0; $i -lt $Values.Count; $i++) {
            if ($null -eq $Values[$i]) { continue }
            if ($Values[$i] -is [int]) { Set-Com $record 'IntegerData' @(($i + 1), $Values[$i]) }
            else { Set-Com $record 'StringData' @(($i + 1), [string]$Values[$i]) }
        }
        $columnSql = ($Columns | ForEach-Object { '`' + $_ + '`' }) -join ','
        Execute-Sql ("INSERT INTO ``$Table`` ($columnSql) VALUES (" + ((@('?') * $Values.Count) -join ',') + ')') $record
    } finally { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($record) }
}
function Insert-Stream([string]$Table, [string]$Name, [string]$Path) {
    $record = Invoke-Com $installer 'CreateRecord' @(2)
    try {
        Set-Com $record 'StringData' @(1, $Name)
        $null = Invoke-Com $record 'SetStream' @(2, $Path)
        Execute-Sql "INSERT INTO ``$Table`` (``Name``, ``Data``) VALUES (?, ?)" $record
    } finally { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($record) }
}

$installer = New-Object -ComObject WindowsInstaller.Installer
$database = $null
$summary = $null
try {
    $database = Invoke-Com $installer 'OpenDatabase' @($Output, 3)
    # Set the database's string-pool codepage before inserting Czech text.
    [IO.File]::WriteAllText((Join-Path $stage 'codepage.idt'), "`r`n`r`n1250`t_ForceCodepage`r`n", [Text.Encoding]::ASCII)
    $null = Invoke-Com $database 'Import' @($stage, 'codepage.idt')
    Create-Table 'Property' '`Property` CHAR(72) NOT NULL, `Value` CHAR(0) LOCALIZABLE PRIMARY KEY `Property`'
    $properties = [ordered]@{
        ProductCode = (Get-StableGuid "product/$Version"); UpgradeCode = (Get-StableGuid 'upgrade')
        ProductName = $productName; ProductVersion = $Version; ProductLanguage = '1029'; Manufacturer = 'Vláčky'
        ARPCOMMENTS = 'Klidná dětská železniční krajina.'; ARPURLINFOABOUT = 'https://github.com/radimdvorak/vlacky-releases'
        ARPURLUPDATEINFO = 'https://github.com/radimdvorak/vlacky-releases/releases/latest'
        ARPPRODUCTICON = 'GameIcon'; ARPNOMODIFY = '1'; MSIFASTINSTALL = '1'
        SecureCustomProperties = 'OLDPRODUCTS;NEWERPRODUCTS;INSTALLDIR;MENUFOLDER'; REBOOT = 'ReallySuppress'; DefaultUIFont = 'UIFont'
    }
    foreach ($p in $properties.GetEnumerator()) { Insert-Row 'Property' @('Property','Value') @($p.Key,$p.Value) }
    Create-Table 'Directory' '`Directory` CHAR(72) NOT NULL, `Directory_Parent` CHAR(72), `DefaultDir` CHAR(255) NOT NULL LOCALIZABLE PRIMARY KEY `Directory`'
    foreach ($row in @(
        @('TARGETDIR',$null,'SourceDir'), @('LocalAppDataFolder','TARGETDIR','.'), @('ProgramsDir','LocalAppDataFolder','Programs'),
        @('INSTALLDIR','ProgramsDir',$identity), @('LICENSEDIR','INSTALLDIR','licenses'),
        @('ProgramMenuFolder','TARGETDIR','.'), @('MENUFOLDER','ProgramMenuFolder',$productName)
    )) { Insert-Row 'Directory' @('Directory','Directory_Parent','DefaultDir') $row }
    Create-Table 'Component' '`Component` CHAR(72) NOT NULL, `ComponentId` CHAR(38), `Directory_` CHAR(72) NOT NULL, `Attributes` SHORT NOT NULL, `Condition` CHAR(255), `KeyPath` CHAR(72) PRIMARY KEY `Component`'
    Create-Table 'Feature' '`Feature` CHAR(38) NOT NULL, `Feature_Parent` CHAR(38), `Title` CHAR(64) LOCALIZABLE, `Description` CHAR(255) LOCALIZABLE, `Display` SHORT, `Level` SHORT NOT NULL, `Directory_` CHAR(72), `Attributes` SHORT NOT NULL PRIMARY KEY `Feature`'
    Insert-Row 'Feature' @('Feature','Title','Level','Directory_','Attributes') @('Game',$productName,1,'INSTALLDIR',0)
    Create-Table 'FeatureComponents' '`Feature_` CHAR(38) NOT NULL, `Component_` CHAR(72) NOT NULL PRIMARY KEY `Feature_`, `Component_`'
    Create-Table 'File' '`File` CHAR(72) NOT NULL, `Component_` CHAR(72) NOT NULL, `FileName` CHAR(255) NOT NULL LOCALIZABLE, `FileSize` LONG NOT NULL, `Version` CHAR(72), `Language` CHAR(20), `Attributes` SHORT, `Sequence` LONG NOT NULL PRIMARY KEY `File`'
    Create-Table 'Registry' '`Registry` CHAR(72) NOT NULL, `Root` SHORT NOT NULL, `Key` CHAR(255) NOT NULL LOCALIZABLE, `Name` CHAR(255) LOCALIZABLE, `Value` CHAR(0) LOCALIZABLE, `Component_` CHAR(72) NOT NULL PRIMARY KEY `Registry`'
    Create-Table 'RemoveFile' '`FileKey` CHAR(72) NOT NULL, `Component_` CHAR(72) NOT NULL, `FileName` CHAR(255) LOCALIZABLE, `DirProperty` CHAR(72) NOT NULL, `InstallMode` SHORT NOT NULL PRIMARY KEY `FileKey`'
    $ddf = [Collections.Generic.List[string]]::new()
    foreach ($line in @('.OPTION EXPLICIT','.Set Cabinet=on','.Set Compress=on','.Set CompressionType=MSZIP','.Set CabinetNameTemplate=payload.cab',".Set DiskDirectoryTemplate=`"$stage`"", ".Set InfFileName=`"$stage\setup.inf`"", ".Set RptFileName=`"$stage\setup.rpt`"",'.Set MaxDiskSize=0')) { $ddf.Add($line) }
    $payload = @(Get-ChildItem -LiteralPath $source -File -Recurse | Sort-Object FullName)
    $sequence = 0
    foreach ($file in $payload) {
        $relative = $file.FullName.Substring($source.Length + 1).Replace('\','/')
        if ($relative -match '/' -and $relative -notmatch '^licenses/[^/]+$') { throw "Nepodporovaná složka v balíčku: $relative" }
        $sequence++
        $key = "File$sequence"
        $component = "Component$sequence"
        $directory = if ($relative.StartsWith('licenses/')) { 'LICENSEDIR' } else { 'INSTALLDIR' }
        Insert-Row 'Component' @('Component','ComponentId','Directory_','Attributes','KeyPath') @($component,(Get-StableGuid "component/$relative"),$directory,260,"Registry$sequence")
        Insert-Row 'Registry' @('Registry','Root','Key','Name','Value','Component_') @("Registry$sequence",1,"Software\$identity\Installer\Components",$relative,'[ProductCode]',$component)
        Insert-Row 'FeatureComponents' @('Feature_','Component_') @('Game',$component)
        if ($sequence -eq 1 -or $relative -eq 'licenses/Godot.txt') {
            Insert-Row 'RemoveFile' @('FileKey','Component_','DirProperty','InstallMode') @("RemoveDir$sequence",$component,$directory,2)
        }
        $fileVersion = if ($file.Extension -eq '.exe') { $file.VersionInfo.FileVersion } else { $null }
        Insert-Row 'File' @('File','Component_','FileName','FileSize','Version','Attributes','Sequence') @($key,$component,$file.Name,[int]$file.Length,$fileVersion,16384,$sequence)
        $ddf.Add(('"{0}" {1}' -f $file.FullName,$key))
    }
    # Shortcut is a separate user-profile component with an HKCU key path.
    Insert-Row 'Component' @('Component','ComponentId','Directory_','Attributes','KeyPath') @('MenuComponent',(Get-StableGuid 'component/menu'),'MENUFOLDER',260,'MenuRegistry')
    Insert-Row 'Registry' @('Registry','Root','Key','Name','Value','Component_') @('MenuRegistry',1,"Software\$identity\Installer\Components",'menu','[ProductCode]','MenuComponent')
    Insert-Row 'Registry' @('Registry','Root','Key','Name','Value','Component_') @('InstallDirectory',1,"Software\$identity\Installer",'InstallDirectory','[INSTALLDIR]','MenuComponent')
    Insert-Row 'Registry' @('Registry','Root','Key','Name','Value','Component_') @('MenuDirectory',1,"Software\$identity\Installer",'MenuDirectory','[MENUFOLDER]','MenuComponent')
    Insert-Row 'FeatureComponents' @('Feature_','Component_') @('Game','MenuComponent')
    Insert-Row 'RemoveFile' @('FileKey','Component_','DirProperty','InstallMode') @('RemoveMenu','MenuComponent','MENUFOLDER',2)
    Create-Table 'Shortcut' '`Shortcut` CHAR(72) NOT NULL, `Directory_` CHAR(72) NOT NULL, `Name` CHAR(128) NOT NULL LOCALIZABLE, `Component_` CHAR(72) NOT NULL, `Target` CHAR(72) NOT NULL, `Arguments` CHAR(255), `Description` CHAR(255) LOCALIZABLE, `Hotkey` SHORT, `Icon_` CHAR(72), `IconIndex` SHORT, `ShowCmd` SHORT, `WkDir` CHAR(72) PRIMARY KEY `Shortcut`'
    Insert-Row 'Shortcut' @('Shortcut','Directory_','Name','Component_','Target','Description','Icon_','IconIndex','ShowCmd','WkDir') @('GameShortcut','MENUFOLDER',$productName,'MenuComponent','[INSTALLDIR]Vlacky.exe','Vláčky','GameIcon',0,1,'INSTALLDIR')
    Create-Table 'Icon' '`Name` CHAR(72) NOT NULL, `Data` OBJECT NOT NULL PRIMARY KEY `Name`'
    # Extract a small ICO instead of embedding the entire engine as an icon stream.
    Add-Type -AssemblyName System.Drawing
    $icon = [Drawing.Icon]::ExtractAssociatedIcon((Join-Path $source 'Vlacky.exe'))
    $iconPath = Join-Path $stage 'game.ico'
    $iconStream = [IO.File]::Create($iconPath)
    try { $icon.Save($iconStream) } finally { $iconStream.Dispose(); $icon.Dispose() }
    Insert-Stream 'Icon' 'GameIcon' $iconPath
    [IO.File]::WriteAllLines((Join-Path $stage 'payload.ddf'), $ddf, [Text.Encoding]::Default)
    $cabLog = Join-Path $stage 'makecab.log'
    & "$env:SystemRoot\System32\makecab.exe" /F (Join-Path $stage 'payload.ddf') > $cabLog
    if ($LASTEXITCODE) { throw "Sestavení CAB selhalo: $cabLog" }
    Create-Table 'Media' '`DiskId` SHORT NOT NULL, `LastSequence` LONG NOT NULL, `DiskPrompt` CHAR(64) LOCALIZABLE, `Cabinet` CHAR(255), `VolumeLabel` CHAR(32), `Source` CHAR(72) PRIMARY KEY `DiskId`'
    Insert-Row 'Media' @('DiskId','LastSequence','Cabinet') @(1,$sequence,'#payload.cab')
    Insert-Stream '_Streams' 'payload.cab' (Join-Path $stage 'payload.cab')
    Create-Table 'Upgrade' '`UpgradeCode` CHAR(38) NOT NULL, `VersionMin` CHAR(20), `VersionMax` CHAR(20), `Language` CHAR(255), `Attributes` LONG NOT NULL, `Remove` CHAR(255), `ActionProperty` CHAR(72) NOT NULL PRIMARY KEY `UpgradeCode`, `VersionMin`, `VersionMax`, `Language`, `Attributes`'
    Insert-Row 'Upgrade' @('UpgradeCode','VersionMax','Attributes','ActionProperty') @($properties.UpgradeCode,$Version,1,'OLDPRODUCTS')
    Insert-Row 'Upgrade' @('UpgradeCode','VersionMin','Attributes','ActionProperty') @($properties.UpgradeCode,$Version,2,'NEWERPRODUCTS')
    Create-Table 'LaunchCondition' '`Condition` CHAR(255) NOT NULL, `Description` CHAR(255) NOT NULL LOCALIZABLE PRIMARY KEY `Condition`'
    Insert-Row 'LaunchCondition' @('Condition','Description') @('Installed OR NOT NEWERPRODUCTS','Novější Vláčky už jsou nainstalované. Starší verzi nelze instalovat.')
    Create-Table 'AppSearch' '`Property` CHAR(72) NOT NULL, `Signature_` CHAR(72) NOT NULL PRIMARY KEY `Property`, `Signature_`'
    Create-Table 'Signature' '`Signature` CHAR(72) NOT NULL, `FileName` CHAR(255) NOT NULL, `MinVersion` CHAR(20), `MaxVersion` CHAR(20), `MinSize` LONG, `MaxSize` LONG, `MinDate` LONG, `MaxDate` LONG, `Languages` CHAR(255) PRIMARY KEY `Signature`'
    Create-Table 'RegLocator' '`Signature_` CHAR(72) NOT NULL, `Root` SHORT NOT NULL, `Key` CHAR(255) NOT NULL, `Name` CHAR(255), `Type` SHORT PRIMARY KEY `Signature_`'
    Insert-Row 'RegLocator' @('Signature_','Root','Key','Name','Type') @('WindowsBuild',2,'SOFTWARE\Microsoft\Windows NT\CurrentVersion','CurrentBuildNumber',18)
    Insert-Row 'AppSearch' @('Property','Signature_') @('WINDOWSBUILD','WindowsBuild')
    Insert-Row 'RegLocator' @('Signature_','Root','Key','Name','Type') @('InstallDirectory',1,"Software\$identity\Installer",'InstallDirectory',18)
    Insert-Row 'RegLocator' @('Signature_','Root','Key','Name','Type') @('MenuDirectory',1,"Software\$identity\Installer",'MenuDirectory',18)
    Insert-Row 'AppSearch' @('Property','Signature_') @('PREVIOUSINSTALLDIR','InstallDirectory')
    Insert-Row 'AppSearch' @('Property','Signature_') @('PREVIOUSMENUFOLDER','MenuDirectory')
    Insert-Row 'LaunchCondition' @('Condition','Description') @('Installed OR (VersionNT64 AND 10240 <= WINDOWSBUILD)','Vláčky vyžadují Windows 10 nebo 11 (64 bitů).')
    Create-Table 'CustomAction' '`Action` CHAR(72) NOT NULL, `Type` SHORT NOT NULL, `Source` CHAR(72), `Target` CHAR(0) PRIMARY KEY `Action`'
    Insert-Row 'CustomAction' @('Action','Type','Source','Target') @('SetInstallLocation',51,'ARPINSTALLLOCATION','[INSTALLDIR]')
    Insert-Row 'CustomAction' @('Action','Type','Source','Target') @('RestoreInstallDir',51,'INSTALLDIR','[PREVIOUSINSTALLDIR]')
    Insert-Row 'CustomAction' @('Action','Type','Source','Target') @('RestoreMenuDir',51,'MENUFOLDER','[PREVIOUSMENUFOLDER]')
    Create-Table 'InstallExecuteSequence' '`Action` CHAR(72) NOT NULL, `Condition` CHAR(255), `Sequence` SHORT PRIMARY KEY `Action`'
    foreach ($row in @(
        @('FindRelatedProducts',$null,25),@('AppSearch',$null,50),@('RestoreInstallDir','PREVIOUSINSTALLDIR AND NOT INSTALLDIR',60),@('RestoreMenuDir','PREVIOUSMENUFOLDER AND NOT MENUFOLDER',70),@('LaunchConditions',$null,100),@('ValidateProductID',$null,700),
        @('CostInitialize',$null,800),@('FileCost',$null,900),@('CostFinalize',$null,1000),@('MigrateFeatureStates',$null,1200),
        @('InstallValidate',$null,1400),@('InstallInitialize',$null,1500),@('RemoveExistingProducts',$null,1510),
        @('ProcessComponents',$null,1600),@('UnpublishFeatures',$null,1800),@('RemoveShortcuts',$null,3200),
        @('RemoveFiles',$null,3500),@('InstallFiles',$null,4000),@('CreateShortcuts',$null,4500),
        @('RemoveRegistryValues',$null,2600),@('WriteRegistryValues',$null,5000),@('RegisterUser',$null,6000),
        @('SetInstallLocation',$null,6050),@('RegisterProduct',$null,6100),@('PublishFeatures',$null,6300),@('PublishProduct',$null,6400),@('InstallFinalize',$null,6600)
    )) { Insert-Row 'InstallExecuteSequence' @('Action','Condition','Sequence') $row }
    # Native welcome screen; silent/basic installations use the same execute sequence.
    Create-Table 'Dialog' '`Dialog` CHAR(72) NOT NULL, `HCentering` SHORT NOT NULL, `VCentering` SHORT NOT NULL, `Width` SHORT NOT NULL, `Height` SHORT NOT NULL, `Attributes` LONG, `Title` CHAR(128) LOCALIZABLE, `Control_First` CHAR(50), `Control_Default` CHAR(50), `Control_Cancel` CHAR(50) PRIMARY KEY `Dialog`'
    Insert-Row 'Dialog' @('Dialog','HCentering','VCentering','Width','Height','Attributes','Title','Control_First','Control_Default','Control_Cancel') @('Welcome',50,50,340,170,3,'[ProductName] [ProductVersion]','Install','Install','Cancel')
    Create-Table 'Control' '`Dialog_` CHAR(72) NOT NULL, `Control` CHAR(50) NOT NULL, `Type` CHAR(20) NOT NULL, `X` SHORT NOT NULL, `Y` SHORT NOT NULL, `Width` SHORT NOT NULL, `Height` SHORT NOT NULL, `Attributes` LONG, `Property` CHAR(72), `Text` CHAR(0) LOCALIZABLE, `Control_Next` CHAR(50), `Help` CHAR(50) LOCALIZABLE PRIMARY KEY `Dialog_`, `Control`'
    Create-Table 'TextStyle' '`TextStyle` CHAR(72) NOT NULL, `FaceName` CHAR(32) NOT NULL, `Size` SHORT NOT NULL, `Color` LONG, `StyleBits` SHORT PRIMARY KEY `TextStyle`'
    Insert-Row 'TextStyle' @('TextStyle','FaceName','Size') @('UIFont','Segoe UI',10)
    foreach ($row in @(
        @('Welcome','Info','Text',18,18,304,100,3,$null,'Nainstaluje Vláčky [ProductVersion] pro aktuálního uživatele. Zástupce najdete v nabídce Start. Nová verze nahradí starší instalaci. Uložené kolejiště zůstane zachováno.',$null),
        @('Welcome','Install','PushButton',154,133,78,22,3,$null,'Instalovat','Cancel'),
        @('Welcome','Cancel','PushButton',242,133,78,22,3,$null,'Zrušit','Install')
    )) { Insert-Row 'Control' @('Dialog_','Control','Type','X','Y','Width','Height','Attributes','Property','Text','Control_Next') $row }
    Create-Table 'ControlEvent' '`Dialog_` CHAR(72) NOT NULL, `Control_` CHAR(50) NOT NULL, `Event` CHAR(50) NOT NULL, `Argument` CHAR(255) NOT NULL, `Condition` CHAR(255) NOT NULL, `Ordering` SHORT PRIMARY KEY `Dialog_`, `Control_`, `Event`, `Argument`, `Condition`'
    Insert-Row 'ControlEvent' @('Dialog_','Control_','Event','Argument','Condition','Ordering') @('Welcome','Install','EndDialog','Return','1',1)
    Insert-Row 'ControlEvent' @('Dialog_','Control_','Event','Argument','Condition','Ordering') @('Welcome','Cancel','EndDialog','Exit','1',1)
    Insert-Row 'Dialog' @('Dialog','HCentering','VCentering','Width','Height','Attributes','Title','Control_First','Control_Default','Control_Cancel') @('Finished',50,50,340,140,3,'[ProductName]','Close','Close','Close')
    Insert-Row 'Control' @('Dialog_','Control','Type','X','Y','Width','Height','Attributes','Text') @('Finished','Info','Text',18,18,304,60,3,'Hotovo. Nainstalované Vláčky najdete v nabídce Start. Uložené kolejiště zůstává v uživatelských datech.')
    Insert-Row 'Control' @('Dialog_','Control','Type','X','Y','Width','Height','Attributes','Text','Control_Next') @('Finished','Close','PushButton',242,103,78,22,3,'Zavřít','Close')
    Insert-Row 'ControlEvent' @('Dialog_','Control_','Event','Argument','Condition','Ordering') @('Finished','Close','EndDialog','Return','1',1)
    Create-Table 'InstallUISequence' '`Action` CHAR(72) NOT NULL, `Condition` CHAR(255), `Sequence` SHORT PRIMARY KEY `Action`'
    foreach ($row in @(@('FindRelatedProducts',$null,25),@('AppSearch',$null,50),@('RestoreInstallDir','PREVIOUSINSTALLDIR AND NOT INSTALLDIR',60),@('RestoreMenuDir','PREVIOUSMENUFOLDER AND NOT MENUFOLDER',70),@('LaunchConditions',$null,100),@('CostInitialize',$null,800),@('FileCost',$null,900),@('CostFinalize',$null,1000),@('Welcome','NOT Installed',1230),@('ExecuteAction',$null,1300),@('Finished','NOT REMOVE',-1))) {
        Insert-Row 'InstallUISequence' @('Action','Condition','Sequence') $row
    }
    $summary = $database.GetType().InvokeMember('SummaryInformation',[Reflection.BindingFlags]::GetProperty,$null,$database,@(20))
    foreach ($p in @(@(1,1250),@(2,'Installation Database'),@(3,$productName),@(4,'Vláčky'),@(7,'x64;1029'),@(9,([guid]::NewGuid().ToString('B').ToUpperInvariant())),@(14,500),@(15,10),@(18,'Vlacky Windows installer builder'))) {
        Set-Com $summary 'Property' $p
    }
    $null = Invoke-Com $summary 'Persist'
    $null = Invoke-Com $database 'Commit'
} catch {
    throw "Sestavení MSI selhalo ($stage): $_`n$($_.ScriptStackTrace)"
} finally {
    foreach ($com in @($summary,$database,$installer)) { if ($null -ne $com) { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($com) } }
}
Write-Output "Windows MSI: $Output"
Write-Output "MSI logy: $stage"
