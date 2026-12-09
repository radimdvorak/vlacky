[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)][string[]]$Path,
    # 0 = use the threshold stored in the recorder JSON.
    [ValidateRange(0, 1000)][double]$Threshold = 0,
    [ValidateRange(1, 1000)][double]$MinorThreshold = 0,
    [ValidateRange(1, 20)][int]$Top = 3,
    # Optional steady-state subset: ignore slow rows before this time (same run, whole-window medians).
    [ValidateRange(0, 600)][double]$FromSeconds = 0,
    [string]$Out = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# E5 attribution of the slowest frames. The recorder writes one flat row per
# frame at or above its threshold, plus per-frame baseline medians. A row is
# classified by what grew over the baseline; H1/H1n describe the CPU update,
# H4 the render/wait part, H3 object or geometry builds, H2 a detected period,
# H5 an even shift with no dominant cause.
$TopProbes = @('controller.camera', 'controller.model_lod', 'view.sync', 'traffic.process', 'train.process')
$AllProbes = @($TopProbes) + @('view.environment', 'view.boats', 'view.payloads', 'view.gates', 'view.depots',
    'view.playgrounds', 'view.gardens', 'view.switches', 'traffic.grid_build', 'traffic.advance')
$Children = @{
    'view.sync' = @('view.environment', 'view.boats', 'view.payloads', 'view.gates', 'view.depots', 'view.playgrounds', 'view.gardens', 'view.switches')
    'traffic.process' = @('traffic.grid_build', 'traffic.advance')
}
$ProbeColumns = @{
    'controller.camera' = 'camera_ms'
    'controller.model_lod' = 'lod_ms'
    'view.sync' = 'sync_ms'
    'traffic.process' = 'traffic_ms'
    'train.process' = 'train_ms'
    'view.environment' = 'view_environment_ms'
    'view.boats' = 'view_boats_ms'
    'view.payloads' = 'view_payloads_ms'
    'view.gates' = 'view_gates_ms'
    'view.depots' = 'view_depots_ms'
    'view.playgrounds' = 'view_playgrounds_ms'
    'view.gardens' = 'view_gardens_ms'
    'view.switches' = 'view_switches_ms'
    'traffic.grid_build' = 'grid_build_ms'
    'traffic.advance' = 'advance_ms'
}

$script:Medians = $null

function Get-Field($Row, [string]$Name) {
    if (-not $Row.ContainsKey($Name)) { return 0.0 }
    return [double]$Row[$Name]
}

function Get-Median([string]$Name) {
    if ($null -eq $script:Medians) { return 0.0 }
    $property = $script:Medians.PSObject.Properties[$Name]
    if ($null -eq $property) { return 0.0 }
    return [double]$property.Value
}

function Get-BaseClass([string]$Class) {
    $parts = $Class -split ' ', 2
    return $parts[0]
}

function Get-Dominant($Row) {
    $bestLabel = ''
    $bestExcess = 0.0
    foreach ($probe in $TopProbes) {
        $excess = [Math]::Max(0.0, (Get-Field $Row $ProbeColumns[$probe]) - (Get-Median $probe))
        $label = $probe
        if ($Children.ContainsKey($probe)) {
            $childSum = 0.0
            $childBest = ''
            $childBestExcess = -1.0
            foreach ($child in $Children[$probe]) {
                $childExcess = [Math]::Max(0.0, (Get-Field $Row $ProbeColumns[$child]) - (Get-Median $child))
                $childSum += $childExcess
                if ($childExcess -gt $childBestExcess) { $childBestExcess = $childExcess; $childBest = $child }
            }
            if ($excess -gt 0.0 -and $childSum -ge 0.75 * $excess) { $label = "$probe > $childBest" }
            else { $label = "$probe (other)" }
        }
        if ($excess -gt $bestExcess) { $bestExcess = $excess; $bestLabel = $label }
    }
    return @{ label = $bestLabel; excess = $bestExcess }
}

function Get-Class($Row, [double]$Period) {
    $frame = Get-Field $Row 'frame_ms'
    $update = Get-Field $Row 'update_ms'
    $render = (Get-Field $Row 'render_ms') + (Get-Field $Row 'before_ms')
    $rest = Get-Field $Row 'rest_ms'
    $frameExcess = [Math]::Max(0.01, $frame - (Get-Median 'frame_ms'))
    $updateExcess = [Math]::Max(0.0, $update - (Get-Median 'update_ms'))
    $renderExcess = [Math]::Max(0.0, $render - (Get-Median 'render_before_ms'))
    $restExcess = [Math]::Max(0.0, $rest - (Get-Median 'rest_ms'))
    $guardDelta = Get-Field $Row 'guard_delta'
    $builds = Get-Field $Row 'builds'
    $objectDelta = Get-Field $Row 'objects_delta'
    $nodeDelta = Get-Field $Row 'nodes_delta'
    $dominant = Get-Dominant $Row
    $Row['_dominant'] = $dominant.label
    $Row['_dominant_excess'] = $dominant.excess
    $Row['_update_excess'] = $updateExcess
    $Row['_render_excess'] = $renderExcess
    $Row['_rest_excess'] = $restExcess
    # H3: a geometry rebuild or a large object/node jump while update dominates.
    if (([Math]::Abs($builds) -gt 0 -or [Math]::Abs($objectDelta) -ge 100 -or [Math]::Abs($nodeDelta) -ge 100) -and $updateExcess -ge 0.5 * $frameExcess) {
        return 'H3'
    }
    if ($updateExcess -ge $renderExcess) {
        if ($dominant.excess -ge 0.5 -and $dominant.excess -ge 0.6 * [Math]::Max($updateExcess, 0.01)) { return 'H1 ' + $dominant.label }
        if ($restExcess -ge 0.5 -and $restExcess -ge 0.6 * [Math]::Max($updateExcess, 0.01)) { return 'H1n' }
        if ([Math]::Abs($guardDelta) -ge 1.0) { return 'H4' }
    } elseif ($renderExcess -ge 0.5) {
        return 'H4'
    }
    if ($Period -gt 0.0 -and (Get-Field $Row 'prev_slow') -lt 0.5 -and $Row.ContainsKey('_gap')) {
        $gap = [double]$Row['_gap']
        if ([Math]::Abs($gap - $Period) -le 0.1 * $Period) { return 'H2' }
    }
    return 'H5'
}

function Read-Hitch([string]$File) {
    $data = Get-Content -LiteralPath $File -Raw -Encoding UTF8 | ConvertFrom-Json
    $columns = @($data.columns)
    $script:Medians = $data.medians
    $threshold = if ($Threshold -gt 0.0) { $Threshold } elseif ($null -ne $data.threshold_ms) { [double]$data.threshold_ms } else { 45.0 }
    $rows = [Collections.Generic.List[hashtable]]::new()
    foreach ($raw in @($data.slow)) {
        $row = @{}
        for ($i = 0; $i -lt $columns.Count; $i++) { $row[$columns[$i]] = [double]$raw[$i] }
        $rows.Add($row)
    }
    if ($FromSeconds -gt 0.0) {
        $rows = @($rows | Where-Object { (Get-Field $_ 't') -ge $FromSeconds })
    }
    if ($rows.Count -eq 0) {
        return @{ file = $File; summary = $data.summary; threshold_ms = $threshold; slow = 0; rows = @(); note = 'no slow frames' }
    }
    # Period of the primary slow frames (the first of a run), not of every slow row.
    $primary = @($rows | Where-Object { (Get-Field $_ 'prev_slow') -lt 0.5 } | Sort-Object { Get-Field $_ 't' })
    for ($i = 1; $i -lt $primary.Count; $i++) {
        $primary[$i]['_gap'] = (Get-Field $primary[$i] 't') - (Get-Field $primary[$i - 1] 't')
    }
    $gaps = @()
    for ($i = 1; $i -lt $primary.Count; $i++) { $gaps += [double]$primary[$i]['_gap'] }
    $bins = @{}
    foreach ($gap in $gaps) {
        if ($gap -lt 0.01 -or $gap -gt 2.0) { continue }
        $bin = [Math]::Round($gap / 0.005) * 0.005
        if ($bins.ContainsKey($bin)) { $bins[$bin] = [int]$bins[$bin] + 1 } else { $bins[$bin] = 1 }
    }
    $period = 0.0
    $periodShare = 0.0
    $periodBins = @()
    if ($bins.Count -gt 0 -and $gaps.Count -ge 4) {
        $orderedBins = @($bins.GetEnumerator() | Sort-Object Value -Descending)
        $periodBins = @($orderedBins | Select-Object -First 5 | ForEach-Object { @{ seconds = [double]$_.Key; count = [int]$_.Value; share = [double]$_.Value / $gaps.Count } })
        $best = $orderedBins[0]
        $periodShare = [double]$best.Value / $gaps.Count
        if ($periodShare -ge 0.5) { $period = [double]$best.Key }
    }
    $classCounts = [ordered]@{ H1 = 0; H1n = 0; H2 = 0; H3 = 0; H4 = 0; H5 = 0 }
    $primaryCounts = [ordered]@{ H1 = 0; H1n = 0; H2 = 0; H3 = 0; H4 = 0; H5 = 0 }
    $followCounts = [ordered]@{ H1 = 0; H1n = 0; H2 = 0; H3 = 0; H4 = 0; H5 = 0 }
    $primaryTotal = 0
    $followTotal = 0
    $primaryCatchUp = 0
    $followCatchUp = 0
    $medianSubsteps = Get-Median 'traffic_substeps'
    $medianTrafficDelta = Get-Median 'traffic_delta_ms'
    $dominantCounts = @{}
    $primaryDominantCounts = @{}
    $followDominantCounts = @{}
    foreach ($row in $rows) {
        $class = Get-Class $row $period
        $row['_class'] = $class
        $base = Get-BaseClass $class
        $classCounts[$base] = [int]$classCounts[$base] + 1
        if ($base -eq 'H1') {
            $label = $row['_dominant']
            if ($dominantCounts.ContainsKey($label)) { $dominantCounts[$label] = [int]$dominantCounts[$label] + 1 } else { $dominantCounts[$label] = 1 }
        }
        $isPrimary = (Get-Field $row 'prev_slow') -lt 0.5
        $substeps = Get-Field $row 'traffic_substeps'
        $delta = Get-Field $row 'traffic_delta_ms'
        $catchUp = $substeps -gt [Math]::Max(1.0, $medianSubsteps) -or ($delta - $medianTrafficDelta) -ge 5.0
        if ($catchUp) {
            $row['_catch_up'] = $true
            if ($isPrimary) { $primaryCatchUp++ } else { $followCatchUp++ }
        }
        if ($base -eq 'H1') {
            $group = if ($isPrimary) { $primaryDominantCounts } else { $followDominantCounts }
            $label = $row['_dominant']
            if ($group.ContainsKey($label)) { $group[$label] = [int]$group[$label] + 1 } else { $group[$label] = 1 }
        }
        if ($isPrimary) {
            $primaryTotal++
            $primaryCounts[$base] = [int]$primaryCounts[$base] + 1
        } else {
            $followTotal++
            $followCounts[$base] = [int]$followCounts[$base] + 1
        }
    }
    return @{
        file = $File
        summary = $data.summary
        threshold_ms = $threshold
        from_seconds = $FromSeconds
        slow = $rows.Count
        primary = $primaryTotal
        follow = $followTotal
        primary_catch_up = $primaryCatchUp
        follow_catch_up = $followCatchUp
        classes = $classCounts
        primary_classes = $primaryCounts
        follow_classes = $followCounts
        period_s = $period
        period_share = $periodShare
        period_gaps = $gaps.Count
        period_bins = $periodBins
        dominant_counts = $dominantCounts
        primary_dominant_counts = $primaryDominantCounts
        follow_dominant_counts = $followDominantCounts
        median_substeps = $medianSubsteps
        median_traffic_delta_ms = $medianTrafficDelta
        medians = $data.medians
        rows = $rows
    }
}

function Format-Row($Row) {
    $update = Get-Field $Row 'update_ms'
    $render = Get-Field $Row 'render_ms'
    $before = Get-Field $Row 'before_ms'
    $rest = Get-Field $Row 'rest_ms'
    $dominant = if ($Row.ContainsKey('_dominant')) { $Row['_dominant'] } else { '' }
    $substeps = Get-Field $Row 'traffic_substeps'
    $delta = Get-Field $Row 'traffic_delta_ms'
    $objects = Get-Field $Row 'objects_delta'
    $nodes = Get-Field $Row 'nodes_delta'
    $guard = Get-Field $Row 'guard_delta'
    $catch = if ($Row.ContainsKey('_catch_up')) { ' catch-up' } else { '' }
    return ('t={0:N2}s frame={1:N1} update={2:N1} render={3:N1} before={4:N1} rest={5:N1} class={6}{7} dominant={8} substeps={9} traffic_delta={10:N1} objects{11:+0;-0;0} nodes{12:+0;-0;0} guard{13:+0;-0;0}' -f `
        (Get-Field $Row 't'), (Get-Field $Row 'frame_ms'), $update, $render, $before, $rest, $Row['_class'], $catch, $dominant, [int]$substeps, $delta, [int]$objects, [int]$nodes, [int]$guard)
}

$summaries = @()
foreach ($file in $Path) {
    $result = Read-Hitch $file
    $summaries += $result
    Write-Output ('=== {0} ===' -f [IO.Path]::GetFileName($file))
    if ($result.from_seconds -gt 0.0) { Write-Output ('subset: slow rows from {0:N1} s' -f $result.from_seconds) }
    $summary = $result.summary
    Write-Output ('frames={0} P50={1:N2} P95={2:N2} P99={3:N2} max={4:N2} ms, recorder={5:N1} us/frame' -f `
        $summary.frames, $summary.p50_ms, $summary.p95_ms, $summary.p99_ms, $summary.max_ms, $summary.recorder_us_per_frame)
    Write-Output ('threshold={0:N1} ms, slow={1} ({2:N1} %), primary={3} (catch-up {6}), follow={4} (catch-up {5})' -f `
        $result.threshold_ms, $result.slow, (100.0 * $result.slow / [Math]::Max(1, $summary.frames)), $result.primary, $result.follow, $result.follow_catch_up, $result.primary_catch_up)
    if ($null -ne $result.period_s -and $result.period_s -gt 0.0) {
        Write-Output ('period: {0:N3} s in {1:N0} % of {2} primary gaps' -f $result.period_s, (100.0 * $result.period_share), $result.period_gaps)
    } else {
        Write-Output ('period: none (top gap bin {0:N0} % of {1} primary gaps)' -f (100.0 * $result.period_share), $result.period_gaps)
    }
    if ($result.period_bins.Count) {
        Write-Output ('gap bins: ' + (($result.period_bins | ForEach-Object { '{0:N3}s={1}({2:N0}%)' -f $_.seconds, $_.count, (100.0 * $_.share) }) -join ', '))
    }
    Write-Output 'class        primary  follow  total'
    foreach ($name in @('H1', 'H1n', 'H2', 'H3', 'H4', 'H5')) {
        Write-Output ('{0,-12} {1,7} {2,7} {3,6}' -f $name, $result.primary_classes[$name], $result.follow_classes[$name], $result.classes[$name])
    }
    if ($result.dominant_counts.Count) {
        Write-Output ('H1 dominants: ' + (($result.dominant_counts.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { '{0}={1}' -f $_.Key, $_.Value }) -join ', '))
    }
    if ($result.primary_dominant_counts.Count) {
        Write-Output ('H1 primary: ' + (($result.primary_dominant_counts.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { '{0}={1}' -f $_.Key, $_.Value }) -join ', '))
    }
    if ($result.follow_dominant_counts.Count) {
        Write-Output ('H1 follow: ' + (($result.follow_dominant_counts.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { '{0}={1}' -f $_.Key, $_.Value }) -join ', '))
    }
    $worst = @($result.rows | Sort-Object { Get-Field $_ 'frame_ms' } -Descending | Select-Object -First $Top)
    for ($i = 0; $i -lt $worst.Count; $i++) {
        Write-Output ('worst {0}: {1}' -f ($i + 1), (Format-Row $worst[$i]))
        $detail = @()
        foreach ($probe in $AllProbes) {
            $excess = [Math]::Max(0.0, (Get-Field $worst[$i] $ProbeColumns[$probe]) - (Get-Median $probe))
            if ($excess -ge 0.5) { $detail += ('{0} +{1:N1}' -f $probe, $excess) }
        }
        if ($detail.Count) { Write-Output ('  probes over median: ' + ($detail -join ', ')) }
    }
    Write-Output ''
}

if ($Out) {
    $plain = @()
    foreach ($entry in $summaries) {
        $plain += @{
            file = $entry.file
            summary = $entry.summary
            threshold_ms = $entry.threshold_ms
            from_seconds = $entry.from_seconds
            slow = $entry.slow
            primary = $entry.primary
            follow = $entry.follow
            primary_catch_up = $entry.primary_catch_up
            follow_catch_up = $entry.follow_catch_up
            classes = $entry.classes
            primary_classes = $entry.primary_classes
            follow_classes = $entry.follow_classes
            primary_dominant_counts = $entry.primary_dominant_counts
            follow_dominant_counts = $entry.follow_dominant_counts
            period_s = $entry.period_s
            period_share = $entry.period_share
            period_gaps = $entry.period_gaps
            median_substeps = $entry.median_substeps
            median_traffic_delta_ms = $entry.median_traffic_delta_ms
            medians = $entry.medians
            worst = @($entry.rows | Sort-Object { Get-Field $_ 'frame_ms' } -Descending | Select-Object -First $Top | ForEach-Object {
                @{ t = (Get-Field $_ 't'); frame_ms = (Get-Field $_ 'frame_ms'); class = $_['_class']; dominant = $_['_dominant'] }
            })
        }
    }
    $plain | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Out -Encoding UTF8
}
