# Road preview diagnostics

[Measurement results on Galaxy Tab A7](../../work/building-aids.md#rozpad-silničního-náhledu-na-galaxy-tab-a7)

## Scenarios

The probe uses the synthetic `stress` world with 32 moving cars and 5 trains, normal timing and zoom 0.8. In a 1280 × 768 viewport it repeats a horizontal drag with a gentle wave and a cancel. During free frames it verifies that the cars and trains really keep moving.

- `road_off` and `road_grid` lead the same touch around the existing network with road bridges. Movement near the network occasionally offers an invalid proposal. In the `valid_blockers` profile it is the time of highlighting the obstacle.
- `open_road_off` and `open_road_grid` move the camera outside the network and repeat the touch in open countryside. The `can_add_features` profile measures the check of objects along the new section.
- `ab_hide_roads_*` and `ab_skip_preview_*` are control runs without drawing roads or without restoring the derived preview data. `ab_pure_idle_stress` measures the running scene alone.

The time in `roads_art_railings` measures the preparation of the railings on the CPU. The probe divides frames into touch-down, movement, cancel and free operation. The exact GPU time is not measured by this probe.

## Detailed phase measurement

`profiler.patch` is an archive of temporary instrumentation for the game code at `1993779`. Apply it in a temporary checkout of this commit. The export runs in the separate app `cz.vlacky.hra.benchmark` with saving turned off.

```powershell
# Spusť z kořene repozitáře obsahujícího tento návod.
$patch = (Resolve-Path tools/road_preview_diagnostics/profiler.patch).Path
$probeTree = Join-Path ([IO.Path]::GetTempPath()) "vlacky-road-profile-$([guid]::NewGuid().ToString('N'))"
git worktree add --detach $probeTree 1993779
git -C $probeTree apply --check $patch
git -C $probeTree apply $patch
# Zadej sériové číslo cílového zařízení podle adb devices -l.
& (Join-Path $probeTree 'tools/performance_android.ps1') -Device '<serial>' -KeepInstalled -TimeoutSeconds 300
```

The launch script prints the output directory in the system temp. It contains `results.json`, `profile.json`, `godot.log` and the exported `performance.apk`. The same APK can be measured again with the parameter `-Apk <path to performance.apk>`. For the phase breakdown, use `python tools/road_preview_diagnostics/analyze.py <output directory>`.

<a id="srovnání-herních-revizí"></a>

## Comparison of game revisions

The driver `tools/building_aids_benchmark.gd` sends the same touch to both revisions at normal timing. It replaces the input scene only in temporary export checkouts. It counts valid and invalid previews, verifies that the gesture neither starts nor ends on the toolbar, and checks the driving of the cars and trains. `drag_input_ms_p95` and `drag_frame_ms_p95` include only the finger movements.

```powershell
# Spusť z kořene experimentu a zadej sériové číslo podle adb devices -l.
$device = '<serial>'
$driver = (Resolve-Path tools/building_aids_benchmark.gd).Path
$runner = (Resolve-Path tools/performance_android.ps1).Path
$experiment = git rev-parse HEAD
$runs = @(
    @{ Revision = '135bcead'; Cases = 9 }
    @{ Revision = $experiment; Cases = 21 }
)
foreach ($run in $runs) {
    $tree = Join-Path ([IO.Path]::GetTempPath()) "vlacky-road-compare-$([guid]::NewGuid().ToString('N'))"
    git worktree add --detach $tree $run.Revision
    if ($LASTEXITCODE -ne 0) { throw 'Nelze připravit měřenou revizi.' }
    Copy-Item -LiteralPath $driver -Destination (Join-Path $tree 'tools/performance_scene.gd') -ErrorAction Stop
    Copy-Item -LiteralPath $runner -Destination (Join-Path $tree 'tools/performance_android.ps1') -ErrorAction Stop
    & (Join-Path $tree 'tools/performance_android.ps1') -Device $device -KeepInstalled -TimeoutSeconds 300 -ExpectedCases $run.Cases
}
```

The original `main` performs three free drags at the network, a free drag outside the network and a free placement of a house. The experiment additionally measures a road drag with the Grid in both scenes, and the placement of a house with the Magnet and with both aids. Compare the same scenarios. For the Grid, also watch the number of invalid previews, because alignment can change which obstacles the drag meets.

For the results, save the full SHA of the measured revision (`git -C $tree rev-parse HEAD`), the SHA-256 of the driver source file, and the SHA-256 of the exported `performance.apk` (`Get-FileHash -Algorithm SHA256`). When repeating via `-Apk`, use the identity of the original export.
