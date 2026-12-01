<#
Rozšifruje odeslané světy. Použití (soukromý klíč z tools\world-key.ps1 nebo z Bitwardenu):
  .\tools\decrypt-worlds.ps1 -Source C:\cesta\vlacky-svety\worlds -Output C:\cesta\rozsifrovane
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Output,
    [string]$Key = (Join-Path $env:LOCALAPPDATA 'Vlacky\world-key\worlds-private.pem'),
    [string]$Godot = $env:GODOT_CONSOLE
)
$ErrorActionPreference = 'Stop'
if (-not $Godot) { $Godot = (Get-Command godot, godot4 -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source }
$projectRoot = Split-Path -Parent $PSScriptRoot
& $Godot --headless --path $projectRoot --script res://tools/decrypt-worlds.gd -- (Resolve-Path $Key) (Resolve-Path $Source) ([IO.Path]::GetFullPath($Output))
exit $LASTEXITCODE
