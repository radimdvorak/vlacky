[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT_CONSOLE, [string]$Version, [string]$SentryDsn = $env:SENTRY_DSN,
    [switch]$InstallTemplates, [switch]$Check,
    [string]$OutputDirectory = (Join-Path ([IO.Path]::GetTempPath()) ('vlacky-windows-' + [guid]::NewGuid().ToString('N')))
)
. "$PSScriptRoot\android-common.ps1"
$projectRoot = Split-Path -Parent $PSScriptRoot
$Godot = Get-GodotConsolePreference $Godot
if (-not $Godot) {
    $machineConfig = Join-Path $env:LOCALAPPDATA 'Vlacky\android-tools.json'
    if (Test-Path -LiteralPath $machineConfig) { $Godot = (Get-Content -LiteralPath $machineConfig -Raw -Encoding UTF8 | ConvertFrom-Json).Godot }
}
if (-not $Godot) { $Godot = Get-Command godot, godot4 -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source }
if (-not $Godot) { throw 'Předejte -Godot nebo nastavte GODOT_CONSOLE.' }
$Godot = (Get-Command $Godot -ErrorAction Stop).Source
$engineVersion = ((& $Godot --version) -join '').Trim()
if ($LASTEXITCODE -or $engineVersion -notmatch '^(\d+\.\d+\.\d+)\.stable') { throw 'Export vyžaduje stabilní Godot x.y.z.' }
$templateVersion = $Matches[1]
if ($InstallTemplates) { & "$PSScriptRoot\export-templates.ps1" -Version $templateVersion -Platform Windows }
$templates = Join-Path $env:APPDATA "Godot\export_templates\$templateVersion.stable"
if (-not (Test-Path -LiteralPath (Join-Path $templates 'windows_release_x86_64.exe'))) { throw 'Chybí Windows šablony; spusťte tools/windows.ps1 -InstallTemplates -Check.' }
$null = Get-Command "$env:SystemRoot\System32\makecab.exe" -ErrorAction Stop
$msi = New-Object -ComObject WindowsInstaller.Installer
[void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($msi)
if ($Check) { Write-Output "Windows x64: Godot $templateVersion, šablony a nástroje MSI připravené."; return }
if (-not $Version) { $Version = (Get-Content -LiteralPath "$projectRoot\updates\release.json" -Raw -Encoding UTF8 | ConvertFrom-Json).version }
$code = Get-ReleaseCode $Version
$output = [IO.Path]::GetFullPath($OutputDirectory)
if (Test-Path -LiteralPath $output) { throw "Výstup už existuje: $output" }
New-Item -ItemType Directory -Path $output | Out-Null
$stage = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-windows-export-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
$files = @(& git -C $projectRoot ls-files) + @(& git -C $projectRoot ls-files --others --exclude-standard)
foreach ($relative in ($files | Select-Object -Unique)) {
    if ($relative -match '^(\.git/|tests/|tools/|work/|addons/|android/)' -or $relative -match '\.md$') { continue }
    $source = Join-Path $projectRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { continue }
    $destination = Join-Path $stage $relative
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
    Copy-Item -LiteralPath $source -Destination $destination
}
$projectPath = Join-Path $stage 'project.godot'
& "$PSScriptRoot\sentry-sdk.ps1" -Destination $stage -Dsn $SentryDsn
$project = [IO.File]::ReadAllText($projectPath).Replace('enabled=PackedStringArray("res://addons/android_updates/plugin.cfg")', 'enabled=PackedStringArray()')
Write-Utf8 $projectPath (($project -replace 'config/version="[^"]*"', "config/version=`"$Version`"") + $singleThreadImport)
$metadataPath = Join-Path $stage 'updates\release.json'
$metadata = Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8 | ConvertFrom-Json
$metadata.version = $Version
$metadata.version_code = $code
Write-Utf8 $metadataPath ($metadata | ConvertTo-Json)
$presetPath = Join-Path $stage 'export_presets.cfg'
$preset = [IO.File]::ReadAllText($presetPath)
$preset = $preset -replace 'application/file_version="[^"]*"', "application/file_version=`"$Version.0`""
$preset = $preset -replace 'application/product_version="[^"]*"', "application/product_version=`"$Version`""
Write-Utf8 $presetPath $preset
function Assert-GodotBuildLog([string]$Path) {
    $lines = Get-Content -LiteralPath $Path -Encoding UTF8
    $errors = @($lines -replace '\x1b\[[0-9;]*m', '' -match '^\s*(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.))')
    if ($errors.Count -gt 0) { throw ("Godot hlásí chyby v ${Path}:" + [Environment]::NewLine + ($errors -join [Environment]::NewLine)) }
}
$importLog = Join-Path $stage 'import.log'
Invoke-Checked $Godot @('--headless', '--path', $stage, '--editor', '--import', '--log-file', $importLog) -Step 'Windows import'
Assert-GodotBuildLog $importLog
$log = Join-Path $stage 'export.log'
$exe = Join-Path $output 'Vlacky.exe'
Invoke-Checked $Godot @('--headless', '--path', $stage, '--log-file', $log, '--export-release', 'Windows', $exe) -Step 'Windows export'
Assert-GodotBuildLog $log
if (-not (Test-Path -LiteralPath $exe) -or -not (Test-Path -LiteralPath (Join-Path $output 'Vlacky.pck'))) { throw "Export Windows není úplný. Log: $log" }
if ((Get-Item -LiteralPath $exe).VersionInfo.FileVersion -ne "$Version.0") { throw 'Windows EXE má nesprávnou verzi.' }
& "$PSScriptRoot\windows-smoke.ps1" -Godot $Godot -Executable $exe -Version $Version
$licenses = Join-Path $output 'licenses'
Copy-Item -LiteralPath "$projectRoot\assets\icons\tabler\LICENSE" -Destination (Join-Path $licenses 'Tabler.txt')
Copy-Item -LiteralPath "$stage\addons\sentry\LICENSE.md" -Destination (Join-Path $licenses 'Sentry.txt')
Write-Utf8 (Join-Path $output 'CTI-ME.txt') "Vláčky $Version pro Windows 10/11 (64 bitů).`n`nRozbalte celý ZIP a spusťte Vlacky.exe. Soubor Vlacky.pck musí zůstat vedle něj.`nPři aktualizaci nahraďte soubory hry; uložené kolejiště je odděleně v uživatelských datech Godotu.`nNové verze: https://github.com/radimdvorak/vlacky-releases/releases/latest`n`nHra používá Godot Engine a Tabler Icons; licenční texty jsou ve složce licenses.`n"
$zip = "$output.zip"
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::CreateFromDirectory($output, $zip)
Write-Output "Windows ZIP: $zip"
& "$PSScriptRoot\windows-installer.ps1" -SourceDirectory $output -Version $Version -Output "$output.msi"
Write-Output "Export a smoke logy: $stage"
