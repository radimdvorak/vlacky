[CmdletBinding()]
param([Parameter(Mandatory)][hashtable]$Tools, [Parameter(Mandatory)][string]$Destination)
. "$PSScriptRoot\android-common.ps1"
$cache = Join-Path ([IO.Path]::GetTempPath()) 'vlacky-android-setup'
New-Item -ItemType Directory -Force -Path $cache | Out-Null
$aarName = "godot-lib.$($Tools.Version).stable.template_release.aar"
$aar = Join-Path $cache $aarName
if (-not (Test-Path -LiteralPath $aar)) {
    Invoke-Checked 'gh' @('release','download',"$($Tools.Version)-stable",'--repo','godotengine/godot-builds','--pattern',$aarName,'--dir',$cache)
}
$work = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-plugin-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path "$work\classes", "$work\aar" | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($aar)
try { [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry('classes.jar'), "$work\godot.jar") }
finally { $archive.Dispose() }
$sources = @(Get-ChildItem -LiteralPath "$PSScriptRoot\android-plugin" -Filter '*.java' | Select-Object -ExpandProperty FullName)
Invoke-Checked (Join-Path $Tools.Jdk 'bin\javac.exe') (@('-encoding','UTF-8','-source','8','-target','8','-classpath',"$($Tools.Platform)\android.jar;$work\godot.jar",'-d',"$work\classes") + $sources)
Invoke-Checked (Join-Path $Tools.Jdk 'bin\jar.exe') @('cf',"$work\aar\classes.jar",'-C',"$work\classes",'.')
Copy-Item -LiteralPath "$PSScriptRoot\android-plugin\AndroidManifest.xml" -Destination "$work\aar\AndroidManifest.xml"
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Destination) | Out-Null
[IO.Compression.ZipFile]::CreateFromDirectory("$work\aar", $Destination)
Write-Output 'Android aktualizační plugin sestaven.'
