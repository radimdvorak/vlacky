[CmdletBinding()]
param([Parameter(Mandatory)][string]$Version)
& "$PSScriptRoot\export-templates.ps1" -Version $Version -Platform Android