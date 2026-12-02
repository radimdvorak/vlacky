[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [ValidateSet('Android', 'Windows')][string[]]$Platform = @('Android', 'Windows'),
    [ValidatePattern('\A[0-9a-fA-F]{128}\z')][string]$Sha512
)
$ErrorActionPreference = 'Stop'
$cache = Join-Path ([IO.Path]::GetTempPath()) 'vlacky-android-setup'
New-Item -ItemType Directory -Force -Path $cache | Out-Null
$name = "Godot_v$Version-stable_export_templates.tpz"
$archivePath = Join-Path $cache $name
if (-not (Test-Path -LiteralPath $archivePath)) {
    & gh release download "$Version-stable" --repo godotengine/godot-builds --pattern $name --dir $cache
    if ($LASTEXITCODE) { throw 'Stažení šablon selhalo.' }
}
if ($Sha512 -and (Get-FileHash -LiteralPath $archivePath -Algorithm SHA512).Hash -ne $Sha512) {
    throw "Exportní šablony: nesouhlasí SHA-512 ($archivePath)."
}
$required = @()
if ('Android' -in $Platform) { $required += @('android_source.zip', 'android_debug.apk', 'android_release.apk') }
if ('Windows' -in $Platform) { $required += @('windows_debug_x86_64.exe', 'windows_debug_x86_64_console.exe', 'windows_release_x86_64.exe', 'windows_release_x86_64_console.exe') }
$destination = Join-Path $env:APPDATA "Godot\export_templates\$Version.stable"
New-Item -ItemType Directory -Force -Path $destination | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($archivePath)
try {
    foreach ($file in $required) {
        $entry = $archive.GetEntry("templates/$file")
        if (-not $entry) { throw "V archivu chybí šablona $file." }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $destination $file), $true)
    }
} finally { $archive.Dispose() }
Write-Output "Exportní šablony ($($Platform -join ', ')): $destination"
