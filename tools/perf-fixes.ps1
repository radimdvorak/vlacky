# Shared canonical form of the benchmark performance-fix list.
# Production is every fix on, in this order; "0" and "NONE" mean no fixes.
function Get-CanonicalPerfFixes([string]$Text) {
    $order = @('O1', 'O2', 'B1A', 'B1B', 'B1C', 'B1D', 'B2B')
    if (-not $Text) { return ($order -join '+') }
    $names = @($Text.ToUpperInvariant() -replace ',', '+' -split '\+' | Where-Object { $_ })
    if ($names.Count -eq 1 -and $names[0] -in @('0', 'NONE')) { return '0' }
    $known = @($names | Where-Object { $_ -in $order })
    if ($known.Count -ne $names.Count -or $known.Count -eq 0) { throw "Unknown performance-fix list '$Text' (use O1, O2, B1A, B1B, B1C, B1D, B2B joined by '+', or 0)." }
    return (@($order | Where-Object { $_ -in $known }) -join '+')
}
