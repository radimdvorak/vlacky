[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)][string[]]$Path,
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
$script:ProbeMode = $true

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

function Get-DerivedSteps([double]$DeltaMs) {
    if ($DeltaMs -le 0.0) { return 1 }
    $delta = $DeltaMs / 1000.0
    $maxStep = if ($delta -gt 1.5 / 60.0) { 1.0 / 20.0 } else { 1.0 / 60.0 }
    $capped = [Math]::Min($delta, 4.0 / 60.0)
    if ([Math]::Abs($maxStep - 1.0 / 60.0) -lt 1e-12) {
        return [Math]::Max(1, [int][Math]::Ceiling($capped * 60.0))
    }
    return [Math]::Max(1, [int][Math]::Ceiling($capped / $maxStep - 0.0001))
}

function Get-Percentile($Values, [double]$Fraction) {
    $sorted = @($Values | Sort-Object)
    if ($sorted.Count -eq 0) { return 0.0 }
    $index = [Math]::Min($sorted.Count - 1, [Math]::Max(0, [int][Math]::Ceiling($sorted.Count * $Fraction) - 1))
    return [double]$sorted[$index]
}

function Get-ChainStats($Rows, [double]$MinFrame) {
    $selected = @($Rows | Where-Object { (Get-Field $_ 'frame_ms') -gt $MinFrame } | Sort-Object { Get-Field $_ 't' })
    $chains = @()
    $current = @()
    $previousT = -999.0
    foreach ($row in $selected) {
        $t = Get-Field $row 't'
        $frame = Get-Field $row 'frame_ms'
        $continuous = $false
        if ($current.Count -gt 0) {
            # `t` is the end of the frame, so this frame started at t - frame_ms.
            $continuous = [Math]::Abs(($t - $frame / 1000.0) - $previousT) -lt 0.01
        }
        if ($continuous) {
            $current += ,$row
        } else {
            if ($current.Count -gt 0) { $chains += ,$current }
            $current = @($row)
        }
        $previousT = $t
    }
    if ($current.Count -gt 0) { $chains += ,$current }
    $lengths = @($chains | ForEach-Object { $_.Count } | Group-Object | Sort-Object { [int]$_.Name } | ForEach-Object { @{ length = [int]$_.Name; count = $_.Count } })
    $max = 0
    $sum = 0
    foreach ($chain in $chains) { $max = [Math]::Max($max, $chain.Count); $sum += $chain.Count }
    $mean = if ($chains.Count -gt 0) { [Math]::Round($sum / $chains.Count, 2) } else { 0.0 }
    return @{ count = $chains.Count; max = $max; mean = $mean; lengths = $lengths }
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
    if ($script:ProbeMode) {
        $dominant = Get-Dominant $Row
        $Row['_dominant'] = $dominant.label
        $Row['_dominant_excess'] = $dominant.excess
    } else {
        $Row['_dominant'] = ''
        $Row['_dominant_excess'] = 0.0
    }
    $Row['_update_excess'] = $updateExcess
    $Row['_render_excess'] = $renderExcess
    $Row['_rest_excess'] = $restExcess
    # H3: a geometry rebuild or a large object/node jump while update dominates.
    if (([Math]::Abs($builds) -gt 0 -or [Math]::Abs($objectDelta) -ge 100 -or [Math]::Abs($nodeDelta) -ge 100) -and $updateExcess -ge 0.5 * $frameExcess) {
        return 'H3'
    }
    if (-not $script:ProbeMode) {
        if ($renderExcess -ge 0.5 -and $renderExcess -ge $updateExcess) { return 'H4' }
        if ([Math]::Abs($guardDelta) -ge 1.0) { return 'H4' }
        if ($Period -gt 0.0 -and (Get-Field $Row 'prev_slow') -lt 0.5 -and $Row.ContainsKey('_gap')) {
            $gap = [double]$Row['_gap']
            if ([Math]::Abs($gap - $Period) -le 0.1 * $Period) { return 'H2' }
        }
        return 'H5'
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
    if ($null -eq $data.PSObject.Properties['medians']) {
        throw "Hitch JSON $File has no 'medians'; it is from an older recorder. Re-run the recorder with the current harness."
    }
    $columns = @($data.columns)
    $script:Medians = $data.medians
    $script:ProbeMode = $true
    if ($null -ne $data.PSObject.Properties['probe_mode']) { $script:ProbeMode = [bool]$data.probe_mode }
    $substepsSource = 'counter'
    if ($null -ne $data.PSObject.Properties['substeps_source']) { $substepsSource = [string]$data.substeps_source }
    $threshold = if ($null -ne $data.PSObject.Properties['threshold_ms']) { [double]$data.threshold_ms } else { 45.0 }
    $rows = [Collections.Generic.List[hashtable]]::new()
    foreach ($raw in @($data.slow)) {
        $row = @{}
        for ($i = 0; $i -lt $columns.Count; $i++) { $row[$columns[$i]] = [double]$raw[$i] }
        $rows.Add($row)
    }
    $allRows = $rows
    $substepCheck = $null
    if ($substepsSource -eq 'counter' -and $columns -contains 'traffic_delta_ms' -and $columns -contains 'traffic_substeps') {
        $checked = 0
        $matched = 0
        foreach ($row in $allRows) {
            $derived = Get-DerivedSteps (Get-Field $row 'traffic_delta_ms')
            $actual = [int](Get-Field $row 'traffic_substeps')
            $checked++
            if ($derived -eq $actual) { $matched++ }
        }
        $share = if ($checked -gt 0) { [Math]::Round(100.0 * $matched / $checked, 1) } else { 0.0 }
        $substepCheck = @{ checked = $checked; matched = $matched; share = $share }
    }
    $frameSummary = $null
    $frameTimes = @()
    $frameEnds = @()
    if ($null -ne $data.PSObject.Properties['frame_times']) { $frameTimes = @($data.frame_times) }
    if ($null -ne $data.PSObject.Properties['frame_ends']) { $frameEnds = @($data.frame_ends) }
    elseif ($null -ne $data.PSObject.Properties['frame_starts']) { $frameEnds = @($data.frame_starts) }
    if ($frameTimes.Count -gt 0 -and $frameTimes.Count -eq $frameEnds.Count) {
        $subset = @()
        for ($i = 0; $i -lt $frameTimes.Count; $i++) {
            if ([double]$frameEnds[$i] -ge $FromSeconds) { $subset += [double]$frameTimes[$i] }
        }
        if ($subset.Count -gt 0) {
            $sum = 0.0
            foreach ($v in $subset) { $sum += $v }
            $frameSummary = @{ frames = $subset.Count; p50_ms = [Math]::Round((Get-Percentile $subset 0.50), 2); p95_ms = [Math]::Round((Get-Percentile $subset 0.95), 2); p99_ms = [Math]::Round((Get-Percentile $subset 0.99), 2); max_ms = [Math]::Round(($subset | Measure-Object -Maximum).Maximum, 2); mean_ms = [Math]::Round($sum / $subset.Count, 2); from_seconds = $FromSeconds }
        }
    }
    if ($FromSeconds -gt 0.0) {
        $rows = @($rows | Where-Object { (Get-Field $_ 't') -ge $FromSeconds })
    }
    if ($rows.Count -eq 0) {
        # Keep the same shape even for a run with no slow frame.
        $rows = @()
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
    $chainsSlow = Get-ChainStats $rows 0.0
    $chains50 = Get-ChainStats $rows 50.0
    $over50 = @($rows | Where-Object { (Get-Field $_ 'frame_ms') -gt 50.0 }).Count
    return @{
        file = $File
        summary = $data.summary
        frame_summary = $frameSummary
        threshold_ms = $threshold
        from_seconds = $FromSeconds
        probe_mode = $script:ProbeMode
        substeps_source = $substepsSource
        substep_check = $substepCheck
        slow = $rows.Count
        over_50 = $over50
        chains_slow = $chainsSlow
        chains_50 = $chains50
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
    if ($result.from_seconds -gt 0.0) { Write-Output ('subset: slow rows and frame summary from {0:N1} s' -f $result.from_seconds) }
    if (-not $result.probe_mode) { Write-Output ('probe mode: off, substeps {0}' -f $result.substeps_source) }
    $summary = $result.summary
    Write-Output ('frames={0} P50={1:N2} P95={2:N2} P99={3:N2} max={4:N2} ms, recorder={5:N1} us/frame' -f `
        $summary.frames, $summary.p50_ms, $summary.p95_ms, $summary.p99_ms, $summary.max_ms, $summary.recorder_us_per_frame)
    if ($null -ne $result.frame_summary) {
        $fs = $result.frame_summary
        Write-Output ('window from {0:N1}s: frames={1} P50={2:N2} P95={3:N2} P99={4:N2} max={5:N2} mean={6:N2}' -f $fs.from_seconds, $fs.frames, $fs.p50_ms, $fs.p95_ms, $fs.p99_ms, $fs.max_ms, $fs.mean_ms)
    }
    if ($null -ne $result.substep_check) {
        Write-Output ('substep formula vs counter: {0}/{1} ({2:N1} %)' -f $result.substep_check.matched, $result.substep_check.checked, $result.substep_check.share)
    }
    Write-Output ('threshold={0:N1} ms, slow={1} ({2:N1} %), primary={3} (catch-up {6}), follow={4} (catch-up {5})' -f `
        $result.threshold_ms, $result.slow, (100.0 * $result.slow / [Math]::Max(1, $summary.frames)), $result.primary, $result.follow, $result.follow_catch_up, $result.primary_catch_up)
    Write-Output ('over 50 ms: {0}; chains slow: {1} (max {2}, mean {3}); chains >50 ms: {4} (max {5})' -f `
        $result.over_50, $result.chains_slow.count, $result.chains_slow.max, $result.chains_slow.mean, $result.chains_50.count, $result.chains_50.max)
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
            frame_summary = $entry.frame_summary
            threshold_ms = $entry.threshold_ms
            from_seconds = $entry.from_seconds
            probe_mode = $entry.probe_mode
            substeps_source = $entry.substeps_source
            substep_check = $entry.substep_check
            slow = $entry.slow
            over_50 = $entry.over_50
            chains_slow = $entry.chains_slow
            chains_50 = $entry.chains_50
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
                @{ t = (Get-Field $_ 't'); frame_ms = (Get-Field $_ 'frame_ms'); class = $_['_class']; dominant = $_['_dominant']; frame = (Get-Field $_ 'frame'); wall_ms = (Get-Field $_ 'wall_ms'); viewport_cpu_ms = (Get-Field $_ 'viewport_cpu_ms'); viewport_gpu_ms = (Get-Field $_ 'viewport_gpu_ms') }
            })
        }
    }
    $plain | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Out -Encoding UTF8
}
