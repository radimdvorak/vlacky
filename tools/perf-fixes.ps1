# Shared canonical form of the benchmark performance-fix list.
# Production is the base list below (currently no VI-B2 smoke suppression);
# "0" and "NONE" mean no fixes. The K1* names are the VI-B2 smoke candidates.
function Get-CanonicalPerfFixes([string]$Text) {
    $production = @('O1', 'O2', 'B1A', 'B1B', 'B1C', 'B1D', 'B2B')
    $order = @($production + @('K1DRAW', 'K1UPD', 'K1REBUILD'))
    if (-not $Text) { return ($production -join '+') }
    $names = @($Text.ToUpperInvariant() -replace ',', '+' -split '\+' | Where-Object { $_ })
    if ($names.Count -eq 1 -and $names[0] -in @('0', 'NONE')) { return '0' }
    $known = @($names | Where-Object { $_ -in $order })
    if ($known.Count -ne $names.Count -or $known.Count -eq 0) { throw "Unknown performance-fix list '$Text' (use O1, O2, B1A, B1B, B1C, B1D, B2B, K1DRAW, K1UPD, K1REBUILD joined by '+', or 0)." }
    return (@($order | Where-Object { $_ -in $known }) -join '+')
}
