# Performance measurement on tablet and phone

The rules for agents (`-KeepInstalled`, `-Device`, P95 limits) are in [AGENTS.md](../../AGENTS.md#measuring-on-tablet-and-phone-family-link). This file covers the procedure.

## Devices and limits

| Device | Role | P95 limit for the whole frame | Smoothness |
|---|---|---|---|
| Galaxy Tab A7 | Main target (tablet, Family Link) | ≤ 40 ms | ≥ 25 FPS |
| Moto G73 5G | Phone, PowerVR BXM-8-256, measured over Tailscale | ≤ 33.3 ms | ≥ 30 FPS |
| PC | Counterpart via `tools/experiment-3d.ps1` | ≤ 33.3 ms | ≥ 30 FPS |

## Scripts

| Script | Purpose | Parameters |
|---|---|---|
| `tools/performance_android.ps1` | Android measurement via the probe APK | `-Device`, `-KeepInstalled`; `-Apk <apk>` skips the build; `-TimeoutSeconds` (30–300, default 180); `-ExpectedCases` (1–100, default 15) |
| `tools/experiment-3d-android.ps1` | 3D experiment on Android, shares the benchmark package | `-Device`, `-KeepInstalled` (required; otherwise the script ends with an error); `-Fixture demo \| regular \| stress`; `-Profile` (default `tablet`); `-Apk <previous.apk> -ReuseInstalled` repeats the run without building after verifying the SHA-256 of the installed APK (see “APK identity” below); `-Apk` is then required |
| `tools/experiment-3d.ps1` | 3D experiment on PC | `-Fixture`, `-Benchmark`, `-CpuCost`, `-FixedStep` (diagnostics only), `-TimeoutSeconds` (30–900, default 180) |

`-ReuseInstalled` exists only in the 3D experiment; `performance_android.ps1` and `character-walk-android.ps1` repeat the run via `-Apk` (the package is updated by `adb install -r`, user data stays).

Walking figures are measured with the probe `experiments/view3d/walk_benchmark.gd` via `tools/character-walk-android.ps1` (`-Device`, `-KeepInstalled`, `-Apk` for an already built APK, `-WalkMode` bakes the probe variant, `-WalkLimit 0|8|16|32` bakes the default animation limit for segments without their own limit). Realistic limit measurement: `-WalkMode a7l` (24 walkers, overhead + chase scenes, static/shader32/shader16/static segments of 25 s each; results and the section “Limit animovaných a realistické měření A7” in [work/character-art-vi.md](../../work/character-art-vi.md)). Rhythm isolator for `_refresh_wishes` (0.4 s): `-WalkMode a7wish` — exact scene scale 8 (5+3, `joint_static`), A/B/B/A at 25 s each (5 s warmup), B leaves out the wishes body via the derived benchmark Main (`experiments/view3d/wish_probe_main.gd`); the per-frame lines `vlacky-a7wish-*.jsonl` are pulled to the results by the wrapper, without screenshots.

To compare two functional revisions, use `-WalkMode a7wish_live`. In the same scene it refreshes the wishes in both 25 s segments and also measures the longest `_refresh_wishes` call. It runs without detailed CPU probes and without continuous frame writing. The procedure and the verification of the conditions are in [Maintenance VII-B](../../work/maintenance-vii-b.md).

### Quick A7 probe: `hitch_gameplay` (regular, Maintenance VII-A)

The profile runs in real time on the generated `regular` fixture (without `-WorldFile`) in the active 3D view `near` (fixed camera) or `cab` (view from a moving train). `-HitchNoProbes` measures smoothness with the recorder and with `CpuProbe` and the viewport timers switched off. A run with probes is used for attribution (probe overhead on PC +2.4 ms in `main_update`, see [work/maintenance-vi-e5-results.md](../../work/maintenance-vi-e5-results.md)). `frame` is the index including warmup, `wall_ms` is the Unix time in ms, `t` is the end of the frame relative to the start of the window, and `frame_ms` is the interval between the ends of two frames. The times `viewport_cpu_ms` and `viewport_gpu_ms` are provided by `RenderingServer.viewport_get_measured_render_time_*`. The value −1 indicates an unavailable or disabled measurement.

```powershell
# clean baseline, one view (fast), no screenshots
tools/experiment-3d-android.ps1 -Fixture regular -Profile hitch_gameplay -Device <id> -KeepInstalled -NoScreenshots `
  -FrameGuard off -MeasureSeconds 60 -HitchThreshold 45 -HitchViews near -HitchNoProbes -HitchWalkLimit 0
# attribution with probes: same command without -HitchNoProbes
# repeat without building: add -Apk <view3d.apk from the first run> -ReuseInstalled
tools/hitch-summary.ps1 -Path <hitch-near.json> -Out <summary.json>
```

Single-factor switches: `-FrameGuard off` (fixed size), `-HitchViewportScale 0.25–1.0` (physical size of the 3D viewport via the render factor, a multiple of the original resolution without the game's overview share; 1 = game setting, on A7 in overview at 80%; `-RenderScale` is disabled for hitch, `scaling_3d_scale` does not physically change the viewport in Compatibility), `-HitchShadows off|on` (in the overview view on weak GPUs the sun stays off under the landscape rule; verify in cab), `-HitchTrafficOff` (traffic stands still, the harness then does not require a distance driven), `-HitchWalkLimit 0|8|16|32` (shared limit of people and animal animation; 0 = no walking animation; the production default is “off”). Results and `hitch-*.json` end up in `%TEMP%\vlacky-tablet-3d-*`; the benchmark package stays installed.

### A lift in Free Drive: `drive_lift` (regular)

The same drive of about 35 s over two junctions among the live traffic, nine times. The first ride (`cold`) has the lift with everything used for the first time; it is a case of its own and does not belong to the averages. Then come four rides with the lift and four without it, with the same stops, in the order A/B/B/A/A/B/B/A. Together with the installation and the preparation about 7 to 9 minutes.

This is a comparison under live traffic, not the exact cost of the lift alone: the other vehicles and the figures are not in the same places in every ride. For the lift itself read its own step (`lift_us`, `parts_us.lift`).

```powershell
tools/experiment-3d-android.ps1 -Fixture regular -Profile drive_lift -Device <id> -KeepInstalled -NoScreenshots
```

`BENCH_3D` has the P95 of the whole frame and the distances driven, `BENCH_FIELD` (in the results as `field`) only a few short numbers, because one entry of the Android log ends at 1,024 bytes. The details of every ride are in its file `drive_lift-hitch-NN_<case>.json` in the result folder (`hitch_files` in the results); the wrapper fails when one is missing:

- `parts` (`cruise`, `invited`, `pickup`, `ride`, `goal`, `after`): frames, P95, the longest frame, frames of 50 ms and more, the longest step of `lift_wishes.gd` in ms.
- `moments` (`search`, `invitation`, `boarding`, `seated`, `junction_1`, `junction_2`, `out`, `home`): the longest of the 10 frames after it, the median and the longest of the 20 frames before and 20 after those, the longest step of the lift. Without the lift they are the same places and times.
- `slow`: the frames of 50 ms and more (at most 200) with their part, the last moment before them (`after`) and what ran in them: `before_ms` (from the end of the last drawing to the first node: system, input), `update_ms` (the nodes; `split` and `parts_us` divide it), `draw_ms` (drawing, including the wait for the driver and the screen), new pictures, nodes and builds.
- `frames`, `frame_parts`, `lift_us`: every frame of the ride.

### The wash at the filling station: `drive_wash` (regular)

The same drive of about 20 s nine times: to the station, a stop of 10 s under its roof, and away. The first ride (`cold`, in the cab) does not belong to the averages: it starts with all cars clean, sets `mud = 1.0` on all cars about 30 frames after settling ends while the view is still behind the car (measuring the first mud overlay as `moments.mud`), and then shows the foam for the first time (`moments.foam`). Then come eight rides in the order A/B/B/A, first in the cab and then from behind: `wash` with every vehicle fully muddy and the foam, `clean` with the same stops and no mud. The view behind the vehicle keeps the camera outside, which the game itself does only when the child chooses it. Together with the installation and the preparation about 5 minutes.

```powershell
tools/experiment-3d-android.ps1 -Fixture regular -Profile drive_wash -Device <id> -KeepInstalled -NoScreenshots
```

`BENCH_3D` and `BENCH_FIELD` are as in `drive_lift`; `wash_ms`, `foam_ms` and `mud_ms` are the mean, the P95 and the longest step of `car_wash.gd`, `wash_foam.gd` and `vehicle_mud.gd`. For the `cold` case, `BENCH_FIELD` also reports `first_mud_ms` and `first_foam_ms` (the longest frame of each moment). The files `drive_wash-hitch-NN_<case>.json` have the `parts` (`cruise`, `stand`, `after`), the `moments` (`mud` in `cold`, `roof`, `foam`, `glint`, `away`) and the `slow` frames. The cost of the foam itself is the difference between `wash` and `clean` in the part `stand`.

### The finished worlds: `village`, `town`, `waterside` fixtures

The three menu worlds are benchmark fixtures of their own names, built by the game's own
`WorldPresets.build` with seed 1 (`experiments/view3d/fixtures.gd`); trains are started and cars sent
off as in the larger fixture, so every view runs live traffic. Three profiles measure them, all in
one APK:

- `gameplay` (the present profile, on a preset fixture): the 2D map, the whole settlement from
  above (`overview`), a near view of its middle, the train cab and the car cab, 18 s each. The
  gameplay extras of the generated fixtures (parking lots, depot) are skipped on preset fixtures;
  the case set above replaces them. The P95 limit is 40 ms on the Tab A7. Every case reports
  `car_distance_world` and `train_distance_world` in `BENCH_3D` and the run fails when either is
  under 1, so a world whose traffic stood still cannot pass silently.
- `drive_preset`: a car driven by hand from behind the car through the settlement for about 60 s
  along a fixed route of about 10,000 px over the road lanes through several junctions
  (`experiments/view3d/drive_tracks_bench.gd`, `_preset_route`), under live traffic; one case per
  kind. `BENCH_3D` carries the driven distance and the traffic and train distances, `BENCH_FIELD`
  the route points and junctions, and the case's hitch file the frames and slow frames.
- `preset_build`: the creation time on the device. For seeds 1 to 3 of the fixture's kind it logs
  `BENCH_PRESET_BUILD` and `BENCH_3D` lines with `build_ms` (the milliseconds of
  `WorldPresets.build` on an empty world, the menu's reset path), `frame_max_ms` (the longest frame
  around the build), the variant and the refused-part count.
- `train_signals`: the cost of the railway signals on the `stress` fixture (5 trains, 32 cars,
  live traffic, normal processing; `experiments/view3d/train_signals_bench.gd`). Per view
  (`map` 2D over a switch, `near` 3D at a signal, `cab`) the order in one process is off, on, on,
  off: 5 signals placed and erased through the real place path, 3 s settle, then 20 s measured.
  Every case reports the frame average/P95/max and frames over 40 ms, the driven train distance
  (a run whose trains did not move fails), the signal count, the sampled held-train frames and the
  evaluator's own step/tick median and P95 from a timed harness subclass. Timeout 600 s.

Build once (the first run builds the benchmark APK), then repeat with `-Apk` and `-ReuseInstalled`:

```powershell
# 1) build the APK and measure the first world (~5 min including the build)
tools/experiment-3d-android.ps1 -Fixture village -Profile gameplay -Device <id> -KeepInstalled -NoScreenshots
# 2) the rest on the same APK, per kind (village, town, waterside): about 3 min gameplay,
#    3 min drive_preset and 1 min preset_build each
tools/experiment-3d-android.ps1 -Fixture <kind> -Profile gameplay -Device <id> -KeepInstalled -NoScreenshots -Apk <view3d.apk from step 1> -ReuseInstalled
tools/experiment-3d-android.ps1 -Fixture <kind> -Profile drive_preset -Device <id> -KeepInstalled -NoScreenshots -Apk <view3d.apk from step 1> -ReuseInstalled
tools/experiment-3d-android.ps1 -Fixture <kind> -Profile preset_build -Device <id> -KeepInstalled -NoScreenshots -Apk <view3d.apk from step 1> -ReuseInstalled
```

All three worlds together take at most about 15 minutes on the device (about 21 minutes with the
one-time build). On the PC the same profiles run in a real window:
`tools/experiment-3d.ps1 -Fixture town -Gameplay -Benchmark` for the gameplay views, and
`godot --path . --script res://experiments/view3d/benchmark.gd -- --fixture=town --preset-build` or
`-- --fixture=town --drive-preset` for the other two (no `--headless`).

## Family Link and the package

- Keep the benchmark `cz.vlacky.hra.benchmark` installed and update it over the existing installation. Repeated fresh installs may trigger Family Link notifications.
- Do not uninstall it without an explicit instruction from the user.
- Keep Family Link notifications enabled. That suppressing them during an update does not trigger a notification is verified only after confirmation on the tablet.
- The existing behavior of `tools/performance_android.ps1` is unchanged: without `-KeepInstalled`, the benchmark package `cz.vlacky.hra.benchmark` is uninstalled after the run (unlike the other measurement scripts, where `-KeepInstalled` is required). Agents always pass `-KeepInstalled` as set out in [AGENTS.md](../../AGENTS.md#measuring-on-tablet-and-phone-family-link).

### APK identity (`-ReuseInstalled`) and provenance (VIII-E)

- `-ReuseInstalled` verifies the identity of the installed APK against the supplied `-Apk`: `adb shell pm path cz.vlacky.hra.benchmark` gives the path to `base.apk`, whose SHA-256 is read via `adb shell sha256sum`; when that fails, the script pulls `base.apk` via `adb pull` into `%TEMP%\vlacky-*` and computes the hash locally (without root; both paths were verified on a Galaxy Tab A7 with Android 12). The pure function `Get-ApkReuseDecision` (`tools/android-common.ps1`) decides: a matching SHA-256 = safe repetition without installation; a different or not installed package = safe installation of the supplied APK in place (`adb install --no-incremental -r`, user data stays) and a new hash check; ambiguous identity (`pm path` failure, unavailable hash) or a split APK = rejection with an error, and the measurement does not continue. `versionCode`/`versionName` are diagnostics only, never proof. The script neither uninstalls nor deletes data (`pm clear` is not used), `-KeepInstalled` remains required, and with multiple devices `-Device` is required.
- Benchmark results carry a `provenance` object (format `vlacky-benchmark-provenance/1`): `Status` (`verified`/`unverified`), `Reason`, `Commit`, `Dirty`, `DiffHash`, `StartedAt`, `FinishedAt`, `GodotVersion`, `Launcher` (provenance of the launching checkout and the Godot version of the launcher), `Configuration`, `Device` (model, Android, ABI, GLES/GPU/renderer, viewport) and `Apk` (SHA-256, package, versionName, versionCode, reuse/install progress and `Build`). The Android scripts (`experiment-3d-android.ps1`, `performance_android.ps1`, `character-walk-android.ps1`) insert `provenance` into every `results.json` entry, `character-variants-android.ps1` into the summary (plus `apk_build`). PC scripts: `experiment-3d.ps1` writes `provenance.json` next to `pc-frame-comparison.json`, `character-variants-pc.ps1` inserts `provenance` into the summary.
- An APK built by `tools/android.ps1` gets, next to it, a build-record sidecar `<apk>.build.json` (`vlacky-apk-build-record/1`) with `ApkSha256`, the source revision/dirty state, and the Godot version from the time of the build. `Get-ApkBuildProvenance` accepts it only if the SHA-256 matches the measured APK; `New-ApkIdentity` then carries `Build` with the source revision and the APK's Godot version. A missing, unreadable, unverified or mismatched sidecar means `Apk.Build.Status = unverified` with a reason, `null` source data for the APK, and overall provenance `unverified`; the APK's source revision/Godot version are never taken from the launcher. The launcher (e.g. revision B launching a prebuilt APK from revision A) stays separately in `Launcher`/`Commit`/`GodotVersion`. This applies to all `-Apk` and `-ReuseInstalled` paths (`experiment-3d-android.ps1`, `performance_android.ps1`, `character-walk-android.ps1`, `character-variants-android.ps1`).
- Older results without `provenance`/`provenance.json` are readable via `Read-StoredProvenance` (`tools/provenance-common.ps1`) as `Status: unknown` with a reason, never `verified`; missing data (git unavailable, a locked or unreadable file during `DiffHash`, a missing Godot/APK/device or APK build sidecar) is `unverified` with a non-empty `Reason`. Tests: `tools/test-benchmark-tools.ps1`.
- The shared Python build (`python tools/vlacky.py build --platform android`, Stage D1 in [linux-wsl.md](linux-wsl.md)) writes the same `<apk>.build.json` sidecar schema, so `-ReuseInstalled` provenance works unchanged for Python-built APKs; it never invokes `adb`.
- The shared Python device commands (Stage D2, same document) hold the same lock through `tools/adb-lock-holder.ps1` — Windows and WSL Python both use that holder, which dot-sources this file, so Python and PowerShell runs exclude each other; Python additionally locks the hardware serial when the device is addressed by `ip:port` (PowerShell locks only the address). The holder also refuses when another address of the same device (`adb devices -l`) has a live lock. PowerShell has no such check: do not start a PowerShell measurement over a second address of a device that Python is measuring. `--adb-server windows` lets WSL measure a device connected to Windows, USB included ([recipe](linux-wsl.md#a-usb-device-from-wsl)). Their `results.json` writes the same `vlacky-benchmark-provenance/1` object (including the `-ReuseInstalled` decision of `Get-ApkReuseDecision`) as the PowerShell benchmarks, and the app is force-stopped under the lock also on failure/interruption; a stop or release that could not be confirmed gives a non-zero exit. Both `install` and `benchmark` refuse on a signing-certificate mismatch before installing and never uninstall.

## Moto G73 over Tailscale

- Connect via `adb connect <ip>:<port>`. The wireless debugging port changes after every power-on and after a restart; verify it via `adb devices` before measuring.
- Connect only via the SDK `adb.exe` (`%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`) that the scripts use. Another adb version, for example from PATH, terminates their server when started and drops all wireless connections.
- The phone must be unlocked, awake, and preferably on a charger. Otherwise it goes to sleep and the measurement fails with “launcher did not start”.
- With multiple connected devices, always pass `-Device <serial number or address:port>`, so that a measurement never starts on a different device.
- The repository is public: in committed results name the device by its model, never by its serial number, and leave out paths into a user profile. `tools/preserve-measurement.ps1` replaces both in the copied JSON; check hand-written notes yourself.
- Scripts never call `adb kill-server` or any other `adb` from PATH (`install-android.ps1` also requires the SDK adb); another version would drop the running wireless connections of another measurement.
- Two measurements must not run on one device at the same time: `tools/adb-lock-common.ps1` holds the lock `%TEMP%\vlacky-adb-lock-<serial>` (a serial number with `:` has `_` in the file name instead) with the PID, creation time and token. A live holder rejects a second measurement, with the PID in the error; a dead PID or a mismatched creation time is recognized as stale and the lock is taken over. Acquiring and taking over a stale lock is atomic: a persistent guard file `<lock>.guard`, held exclusively via `FileShare.None`, protects the check and write across Windows sessions, and the lock file is published without overwriting; two real concurrent processes are verified by `tools/test-preflight-tools.ps1`. The lock is acquired and released in `finally` by `performance_android.ps1`, `experiment-3d-android.ps1`, `character-walk-android.ps1`, `character-variants-android.ps1` (it holds the whole series and passes the token to child processes), and `install-android.ps1`.

## Measurement timing

- **Real operation** uses the game's normal processing; the P95 of the whole frame is computed from it.
- **A fixed step of 1/60 s** per rendered frame is diagnostics only. Do not report its FPS as the smoothness of normal play.
- **Distribution over time:** spread longer measurements (especially A7) across time segments; compare frames above the limit and the previous version (A/B), not just the summary P95.
- After the frame loads, explicitly set the tested vehicles moving and verify the distance actually driven. A stationary car measures nothing.
- Report the average and isolated long frames separately. P95 is not a guarantee for every frame.

## Preparing a frame at device resolution (PC first)

If an agent needs a snapshot, video or other output from the device at its resolution, first tune the scenario, camera and procedure on PC in a window of the same resolution (`--resolution`; Moto G73 2400×1080, Galaxy Tab A7 2000×1200), and only then transfer the finished procedure to the device, so that the develop → build → test cycle is faster. If the window does not fit the screen, the same aspect ratio is enough. Graphics-dependent rules do not switch on automatically on PC; force them with a parameter (e.g. fixed parts). A PC preview does not replace verification on the device (GPU, shaders, performance, touch) and is marked as such in the result.

## Who measures and where results go

- A worker agent performs the measurement and writes the results, per [work/ai-workflow.md](../../work/ai-workflow.md) §1.
- Measured numbers are never adjusted by estimate. Results belong in `work/benchmarks/` (existing files show the format), and a link to them goes into [work/INDEX.md](../../work/INDEX.md).
- In the handover, explicitly list any unverified device or world as a gap.
