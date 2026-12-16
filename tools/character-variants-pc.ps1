[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT_CONSOLE,
    # Character Art III A/B display modes (display only): C (reference) and D (production).
    # The removed diagnostic variants are reproducible from revision f460d25.
    [string[]]$Variants = @('C','D'),
    [ValidateSet('regular','stress')][string[]]$Fixtures = @('regular','stress'),
    [ValidateRange(1,10)][int]$Repeats = 3,
    # Continue an interrupted series: the alternating order follows the repeat number.
    [ValidateRange(1,10)][int]$FirstRepeat = 1,
    [ValidateSet('map','near','cab','driver','crowd','crowd_2d')][string[]]$PeopleViews = @(),
    # Benchmark A/B of the performance fixes: '' = production (all), 0, O1, O2, B1A, B1B, B1C, B1D, or a combination.
    [ValidatePattern('^$|^(?i)(0|NONE|(?:O1|O2|B1A|B1B|B1C|B1D)(?:\+(?:O1|O2|B1A|B1B|B1C|B1D))*)$')][string]$PerfFixes = '',
    # Without vsync the frame time is the real cost instead of the display's refresh.
    [switch]$Uncapped,
    [string]$Output
)
# Runs the people-only PC benchmark for every variant and world in an alternating
# order (forward, reversed, rotated) and writes one compact summary JSON: per run
# and view the frame statistics, CPU/GPU split, person buffers, LOD switches,
# cache and the first 3D preparation. Raw frames stay in each run's temp folder.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\perf-fixes.ps1"
. "$PSScriptRoot\pc-benchmark-common.ps1"
$projectRoot = Split-Path -Parent $PSScriptRoot
Assert-ProjectNotBusy $projectRoot
$seriesStartedAt = [DateTime]::UtcNow
$seriesSourceProvenance = Get-SourceProvenance -ProjectRoot $projectRoot
$root = Join-Path ([IO.Path]::GetTempPath()) 'vlacky-cha3-perf'
New-Item -ItemType Directory -Force -Path $root | Out-Null
if (-not $Output) { $Output = Join-Path $root ('pc-variants-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.json') }
if ($PerfFixes) { $PerfFixes = Get-CanonicalPerfFixes $PerfFixes }
$runs = @()
function Get-Stats($values) {
    $sorted = @($values | Where-Object { $_ -ne $null } | Sort-Object)
    if (-not $sorted.Count) { return $null }
    $sum = 0.0; foreach ($v in $sorted) { $sum += $v }
    return [ordered]@{ mean = [math]::Round($sum / $sorted.Count, 3); p50 = $sorted[[int][math]::Floor($sorted.Count / 2)]; p95 = $sorted[[math]::Ceiling($sorted.Count * 0.95) - 1]; p99 = $sorted[[math]::Ceiling($sorted.Count * 0.99) - 1]; max = $sorted[-1] }
}
for ($repeat = $FirstRepeat - 1; $repeat -lt $Repeats; $repeat++) {
    # Alternate the order so drift (heat, caches) does not favour one variant.
    $order = @($Variants)
    if ($repeat % 3 -eq 1) { [array]::Reverse($order) }
    elseif ($repeat % 3 -eq 2 -and $order.Count -gt 1) { $shift = [math]::Floor($order.Count / 2); $order = @($order[$shift..($order.Count - 1)]) + @($order[0..($shift - 1)]) }
    foreach ($fixture in $Fixtures) {
        foreach ($variant in $order) {
            $arguments = @{ Benchmark = $true; PeopleOnly = $true; Fixture = $fixture; CharacterVariant = $variant; TimeoutSeconds = 600 }
            if ($Godot) { $arguments.Godot = $Godot }
            if ($PeopleViews.Count) { $arguments.PeopleViews = $PeopleViews }
            if ($Uncapped) { $arguments.Uncapped = $true }
            if ($PerfFixes) { $arguments.PerfFixes = $PerfFixes }
            $text = (& "$PSScriptRoot\experiment-3d.ps1" @arguments 2>&1 | Out-String)
            # Paths may contain spaces: take the rest of the line.
            $match = [regex]::Match($text, 'Logy a případné snímky: (.+)')
            if (-not $match.Success) { throw "Run without a log folder ($variant $fixture)" }
            $directory = $match.Groups[1].Value.Trim()
            # The engine/PS wrapper may add ANSI colour codes; a raw path with an ESC
            # byte cannot be opened. Strip them like character-variants-android.ps1.
            $directory = ([regex]::Replace($directory, '\x1B\[[0-9;?]*[ -/]*[@-~]', '')).Trim()
            if (-not (Test-Path -LiteralPath $directory)) { throw "Run reported a missing log folder ($variant $fixture): $directory" }
            $report = Get-Content -LiteralPath (Join-Path $directory 'pc-frame-comparison.json') -Raw -Encoding UTF8 | ConvertFrom-Json
            # `reference` is an alias for C; the report always names the effective C/D mode.
            $expectedVariant = if ($variant -eq 'REFERENCE') { 'C' } else { $variant.ToUpperInvariant() }
            if ($report.character_variant -ne $expectedVariant) { throw "Variant mismatch: $($report.character_variant) vs $variant" }
            $prep = @{}
            foreach ($line in (Get-Content -LiteralPath (Join-Path $directory 'run.out') -Encoding UTF8 | Where-Object { $_ -match '^BENCH_3D_PREP \{' })) {
                $entry = ($line -replace '^BENCH_3D_PREP ', '') | ConvertFrom-Json
                $prep[$entry.mode] = $entry
            }
            $views = @()
            foreach ($result in $report.results) {
                $frames = @($result.samples | ForEach-Object { [double]$_.frame_ms })
                $median = (Get-Stats $frames).p50
                $diagnostic = $result.diagnostic
                $p = $prep[$result.mode]
                $views += [ordered]@{
                    mode = $result.mode; frames = $result.frames
                    frame_ms = Get-Stats $frames
                    long_frames = @($frames | Where-Object { $_ -gt 2 * $median }).Count
                    long_frames_over_100ms = @($frames | Where-Object { $_ -gt 100 }).Count
                    gpu_ms = if ($diagnostic) { [ordered]@{ mean = [math]::Round($diagnostic.viewport_gpu_ms.mean_ms, 3); p95 = $diagnostic.viewport_gpu_ms.p95_ms } } else { $null }
                    viewport_cpu_ms = if ($diagnostic) { [math]::Round($diagnostic.viewport_cpu_ms.mean_ms, 3) } else { $null }
                    main_update_ms = [math]::Round($result.mean_main_update_ms, 3); render_phase_ms = [math]::Round($result.mean_render_phase_ms, 3)
                    payloads_ms = if ($diagnostic -and $diagnostic.probe.'view.payloads') { $diagnostic.probe.'view.payloads' } else { $null }
                    draw_calls = [math]::Round($result.draw_calls_mean, 1); primitives = [math]::Round($result.primitives_mean)
                    people = $result.people_mesh.people; people_by_lod = $result.people_mesh.people_by_lod
                    unique_meshes = $result.people_mesh.unique_meshes; unique_by_lod = $result.people_mesh.unique_by_lod
                    unique_buffers = $result.people_mesh.unique_buffers; unique_bytes = $result.people_mesh.unique_bytes; instance_bytes = $result.people_mesh.instance_bytes
                    lod_changes = $result.people_mesh.lod_changes; steady_shape_builds = $diagnostic.shape_builds; steady_variant_builds = $diagnostic.variant_builds
                    shapes = $result.people_mesh.shapes; variants = $result.people_mesh.variants; cache_bytes = $result.people_mesh.cache_bytes
                    spawn_ms = $p.spawn_ms; spawn_worst_ms = $p.spawn_worst_ms; shape_ms = $p.shape_ms; variant_ms = $p.variant_ms
                    video_mem = $p.video_mem; static_mem = $p.static_mem
                }
            }
            $runProvenance = Read-StoredProvenance -Path (Join-Path $directory 'provenance.json')
            $runs += [ordered]@{ repeat = $repeat + 1; fixture = $fixture; variant = $variant.ToUpperInvariant(); log = $directory; provenance = $runProvenance; views = $views }
            Write-Output ("{0} {1} rep {2}: {3}" -f $variant, $fixture, ($repeat + 1), (($views | ForEach-Object { '{0} P95 {1}' -f $_.mode, $_.frame_ms.p95 }) -join ', '))
            $summaryConfig = [ordered]@{
                Script = 'tools/character-variants-pc.ps1'
                Variants = @($Variants)
                Fixtures = @($Fixtures)
                Repeats = $Repeats
                FirstRepeat = $FirstRepeat
                PeopleViews = @($PeopleViews)
                PerfFixes = (Get-CanonicalPerfFixes $PerfFixes)
                Uncapped = [bool]$Uncapped
            }
            $effectiveSeriesSource = Get-SourceProvenanceAfterRun -Start $seriesSourceProvenance -ProjectRoot $projectRoot
            $summaryProvenance = Get-PcBenchmarkProvenance -ProjectRoot $projectRoot -Godot $Godot -GodotVersion ([string](Get-ProvenanceField $runProvenance 'GodotVersion')) -StartedAt $seriesStartedAt -FinishedAt ([DateTime]::UtcNow) -Kind 'pc-3d-people-variants' -Configuration $summaryConfig -Device (Get-PcDeviceParameters -Report $report) -Source $effectiveSeriesSource
            $summary = [ordered]@{ uncapped = [bool]$Uncapped; perf_fixes = (Get-CanonicalPerfFixes $PerfFixes); device = $report.device; renderer = $report.renderer; driver = $report.driver; vsync = $report.vsync; measure_seconds = $report.measure_seconds; viewport = $report.viewport; provenance = $summaryProvenance; runs = $runs }
            $summary | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $Output -Encoding UTF8
        }
    }
}
Write-Output "Summary: $Output"
