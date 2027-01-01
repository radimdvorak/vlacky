[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Version, [string]$NotesFile, [string]$NotesFileEn,
    [switch]$Publish, [switch]$Install,
    [string]$Godot=$env:GODOT_CONSOLE, [string]$Jdk, [string]$Sdk, [string]$Device,
    [string]$OutputDirectory=(Join-Path ([IO.Path]::GetTempPath()) ('vlacky-releases-' + [guid]::NewGuid().ToString('N')))
)
# Compatible Android-only entry point; release.ps1 publishes both platforms.
& "$PSScriptRoot\release.ps1" @PSBoundParameters -AndroidOnly