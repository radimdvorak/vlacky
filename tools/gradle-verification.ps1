# Regenerates gradle-verification-metadata.xml, used by the CI release build of the APK.
# Run after a change of the Godot or Sentry SDK version (or another Android dependency),
# on Windows with the Android build prerequisites; downloads everything again.
# Review the diff before committing: the new checksums are trusted from this download on.
[CmdletBinding()]
param([string]$Godot = $env:GODOT_CONSOLE, [string]$Jdk, [string]$Sdk)
$ErrorActionPreference = 'Stop'
$metadata = Join-Path $PSScriptRoot 'gradle-verification-metadata.xml'
$work = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-gradle-verification-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$previousHome = $env:GRADLE_USER_HOME
try {
    # An empty cache, so every artifact including POM and module files gets recorded.
    $env:GRADLE_USER_HOME = Join-Path $work 'gradle-home'
    & "$PSScriptRoot\android.ps1" -Release -Unsigned -WriteGradleVerification -Godot $Godot -Jdk $Jdk -Sdk $Sdk -Output (Join-Path $work 'unsigned.apk')
} finally { $env:GRADLE_USER_HOME = $previousHome }
Write-Output "Zapsáno: $metadata (dočasné soubory: $work)"
