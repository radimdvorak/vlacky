# Preserve measurement result JSON/provenance into versioned work/ evidence, or mark a temp
# run folder explicitly disposable. This helper never deletes anything.
# The repository is public: paths into a user profile and device serials ("serial" fields) are
# replaced in the copy, a file without them is copied byte by byte. The source is never changed.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Source,
    [string]$Destination = '',
    [string]$RepositoryRoot = (Split-Path -Parent $PSScriptRoot),
    [switch]$MarkDisposable,
    [string]$Note = ''
)
$ErrorActionPreference = 'Stop'

# The text without private values, or $null when there is nothing to replace.
function Get-RedactedText([string]$Path) {
    $text = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
    $clean = $text -replace '(?i)[a-z]:(\\{1,2}|/)Users(\\{1,2}|/)[^\\/"]+', '%USERPROFILE%'
    foreach ($match in [regex]::Matches($text, '(?i)"serial"\s*:\s*"([^"]+)"')) {
        $clean = $clean.Replace('"' + $match.Groups[1].Value + '"', '"redacted"')
    }
    if ($clean -cne $text) { return $clean }
    return $null
}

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
        $clean = Get-RedactedText $file.FullName
        if (Test-Path -LiteralPath $target -PathType Leaf) {
            $same = if ($null -ne $clean) { [IO.File]::ReadAllText($target, [Text.Encoding]::UTF8) -ceq $clean }
                else { (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash }
            if (-not $same) { throw "Destination already has a different $($file.Name): $target" }
            $identical++
            continue
        }
        if ($null -ne $clean) { [IO.File]::WriteAllText($target, $clean, [Text.UTF8Encoding]::new($false)) }
        else { Copy-Item -LiteralPath $file.FullName -Destination $target }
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
