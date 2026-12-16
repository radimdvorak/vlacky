# Preserve measurement result JSON/provenance into versioned work/ evidence, or mark a temp
# run folder explicitly disposable. This helper never deletes anything.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Source,
    [string]$Destination = '',
    [string]$RepositoryRoot = (Split-Path -Parent $PSScriptRoot),
    [switch]$MarkDisposable,
    [string]$Note = ''
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Source -PathType Container)) { throw "Source directory not found: $Source" }
$sourceFull = (Resolve-Path -LiteralPath $Source).Path.TrimEnd('\', '/')
if (-not $Destination -and -not $MarkDisposable) {
    throw 'Supply -Destination under work/ or -MarkDisposable (before deleting temp data).'
}
if ($Destination) {
    $workRoot = [IO.Path]::GetFullPath((Join-Path $RepositoryRoot 'work')).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    $destinationFull = [IO.Path]::GetFullPath($Destination)
    $destinationFull = $destinationFull.TrimEnd('\', '/')
    if (-not (($destinationFull + [IO.Path]::DirectorySeparatorChar).StartsWith($workRoot, [StringComparison]::OrdinalIgnoreCase))) {
        throw "Destination must be a versioned folder under $($workRoot) (got $destinationFull)."
    }
    if ($destinationFull.Equals($sourceFull, [StringComparison]::OrdinalIgnoreCase)) { throw 'Source and destination are the same folder.' }
    $files = @(Get-ChildItem -LiteralPath $sourceFull -File | Where-Object { $_.Extension -ieq '.json' })
    if ($files.Count -eq 0) { throw "No top-level .json result/provenance files found in $sourceFull." }
    New-Item -ItemType Directory -Path $destinationFull -Force | Out-Null
    $copied = 0
    $identical = 0
    foreach ($file in $files) {
        $target = Join-Path $destinationFull $file.Name
        if (Test-Path -LiteralPath $target -PathType Leaf) {
            $sourceHash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
            $targetHash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
            if ($sourceHash -ne $targetHash) { throw "Destination already has a different $($file.Name): $target" }
            $identical++
            continue
        }
        Copy-Item -LiteralPath $file.FullName -Destination $target
        $copied++
    }
    Write-Output ("Preserved {0} JSON file(s) ({1} already identical) from {2} to {3}" -f $copied, $identical, $sourceFull, $destinationFull)
}
if ($MarkDisposable) {
    $marker = Join-Path $sourceFull 'DISPOSABLE.txt'
    $timestamp = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
    $content = "Marked disposable at $timestamp by tools/preserve-measurement.ps1.`nNo data in this folder is needed for conclusions; result JSON/provenance needed for conclusions must be copied to work/ first.`n"
    if ($Note) { $content += "Note: $Note`n" }
    [IO.File]::WriteAllText($marker, $content, [Text.UTF8Encoding]::new($false))
    Write-Output ("Marked disposable: {0}" -f $marker)
}
