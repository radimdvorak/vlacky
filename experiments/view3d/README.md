# 3D experiment for PC and tablet

A separate scene over the original simulation: 2D building, a spatial bird's-eye view, and a view from the locomotive, a car or a bus. It is started separately and has saving and update checks switched off. The same controller `scripts/view3d/view_mode.gd` drives the camera, gestures and renderer in the game and in the experiment; the experiment adds its own toolbar and, for measurement, prepares the geometry synchronously before warm-up.

Run this from the root of this branch:

```powershell
.\tools\experiment-3d.ps1
.\tools\experiment-3d.ps1 -WorldFile "$env:APPDATA\Godot\app_userdata\Vláčky\world.json"
```

The second command first copies the saved world to temp. The experiment works with the copy; changes made in it are not saved. The restored trains are set moving for the tour; it starts in daylight without weather. The default demo offers an oval, a siding, a train set, a small station, a forest, a field, a stream, a lake, three houses, a car, a bus, a level crossing, a bridge over a road and a drive-through tunnel.

Godot can be passed with `-Godot` or `GODOT_CONSOLE`; otherwise the local tool configuration or `PATH` is used. The main `main.tscn` and the project settings stay original. The experimental scene is `res://experiments/view3d/experiment.tscn`.

Controls:

- **1 / Escape:** 2D building with the original tools. **2:** 3D bird's-eye view. **3:** cab of the selected vehicle.
- In the bird's-eye view, dragging with the left button pans, the right button rotates around the vertical axis, and the mouse wheel zooms. Panning also works with WASD.
- **Space:** pause. **R:** reverse the selected train. **H:** whistle and, if needed, dispatch the train. **J:** start/stop the selected car or bus. **V:** switch the first switch, if the train is not blocking it.
- Select the vehicle in the top menu, or in the bird's-eye view tap the train, its attached wagon, the car or the bus directly. The cab follows the front of the locomotive even when reversing; returning to 2D restores the previous pan and zoom.
- In the cab you look around by dragging with a finger, or with the mouse while holding the left or right button. The view stays turned relative to the vehicle, including in bends; the **↶ Vpřed** (Forward) button at the bottom or the **F** key brings it back to forward. Switching the vehicle or the view resets the looking around.

The 3D display contains a meadow, forest and fields, streams and lakes, three kinds of houses, tracks, train sets, loose wagons, basic stations and roads with lanes. Trees and crops are grouped in blocks and give way near infrastructure. Fixed parts of vehicles and houses are merged by material; moving barriers stay separate. Cars, buses, crates, people and animals take their real position and transport from the same model. Railway and road bridges have derived approaches and railings; tracks, vehicles, cargo and the camera use a common height and slope. Tunnels have open portals and an interior. Barriers take the real state of the crossing. This is the first spatial display; more complex combinations of buildings still need verification. Nothing is built in 3D. The renderer reads the [shared WorldState](../../work/world-state.md) through typed records and identifiers and passes control commands to the simulation. Geometry is prepared when entering from 2D or after a signalled edit; during driving, vehicle positions are transferred. A viewport that is not displayed stops drawing; game objects remain logically visible.

Verification and comparison on PC:

```powershell
.\tools\experiment-3d.ps1 -Test       # izolované integrační scénáře
.\tools\experiment-3d.ps1 -Capture    # stejné scénáře se skutečným renderem a PNG
.\tools\experiment-3d.ps1 -Benchmark -Fixture regular # běžný provoz ve větším světě
# Srovnání rendererů: stejný obraz, stejný počet pixelů, jen jiný renderer.
.\tools\experiment-3d.ps1 -Benchmark -Fixture regular -RenderingMethod mobile -FixedFactor 1.0 -Uncapped
# 0, 1 a 6 zahrad ve 2D/3D; skutečné vykreslování a provoz, výstup pouze do temp:
godot --path . --script res://experiments/view3d/garden_benchmark.gd -- --output="$env:TEMP\vlacky-garden-results.json"
```

`-RenderingMethod` switches the renderer of one run (`gl_compatibility`, `mobile`, `forward_plus`). `-FixedFactor` pins the size of the 3D image so that both renderers draw the same number of pixels. `-Uncapped` turns off the display pacing, so the real cost of a frame shows instead of the refresh rate.

The JSON report states `"animal_model": "C"` for the current animal model. Default diagnostic measurements with animals before revision `cf6108e` used the original O models. For archived A/B measurements, the variant used is stated in the results. [Character Art IV](../../work/character-art-iv.md)

A close-up in a large world: `--scene-breakdown` prints an estimate of triangles and draw calls of the main pass by kind of geometry; `--close-tune` compares the default LOD with the candidates `hlod42`, `hlod36` and `thin28` (15 s each for `close` and `cab`, with the real safeguard). On PC, `--capture=<folder>` adds snapshots of the `close` view:

```powershell
godot --path . --audio-driver Dummy --script res://experiments/view3d/benchmark.gd -- --world=<svet.json> --scene-breakdown --report=<temp>\breakdown.json
godot --path . --audio-driver Dummy --script res://experiments/view3d/benchmark.gd -- --world=<svet.json> --close-tune --capture=<temp>\close-tune --report=<temp>\close-tune.json
```

On Android the same profile runs with `-Profile close_tune` and `-WorldFile`; the button is in the menu next to the large-world profiles.

Tests, world copies, snapshots and measurements are created in the system temp; the script prints their path. `-Silent` turns off sound during manual play, `-Wait` waits until the window is closed. [Current result of the PC experiment](../../work/3d-pc-experiment.md). Normal play uses the same controller and renderer; the separate scene serves development and measurement.

On a connected Android:

[Human and rabbit with three LODs](../../work/3d-character-lod.md) have a separate static comparison: `& $env:GODOT_CONSOLE --path . --log-file "$env:TEMP\vlacky-characters.log" --script res://experiments/view3d/character_capture.gd -- "--capture=$env:TEMP\vlacky-characters"`. The same station and train with identical cameras for three forced levels in all seasons. It produces 24 3D snapshots, four maps and `characters.json`. In the game, the levels switch according to the size of the model on screen.

```powershell
.\tools\experiment-3d-android.ps1 -KeepInstalled
.\tools\experiment-3d-android.ps1 -KeepInstalled -Fixture regular -Profile tablet -Play
.\tools\experiment-3d-android.ps1 -KeepInstalled -PlayOnly # jen interaktivní prohlídka
.\tools\experiment-3d-android.ps1 -KeepInstalled -Fixture stress -Profile environment # počasí, večer a kabina s herní lištou
.\tools\experiment-3d-android.ps1 -KeepInstalled -Fixture stress -Profile camera # oddělený posun, zoom, otáčení a referenční materiály
.\tools\experiment-3d-android.ps1 -KeepInstalled -Fixture stress -Profile prepare # rozpis přípravy 3D krajiny po fázích
.\tools\experiment-3d-android.ps1 -KeepInstalled -Fixture regular -Profile details # původní vzhled / vzdálené drobnosti / textury ve stejném APK
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture regular -Profile gameplay -TimeoutSeconds 600 # parkoviště, depo a cestující
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture stress -Profile gameplay_hitch -TimeoutSeconds 600 # opakování depa, sklo a LOD
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture regular -Profile gameplay_rocks -TimeoutSeconds 600 # stejná krajina se skálami a bez nich
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture regular -Profile gameplay_playground -TimeoutSeconds 300 # bez hřiště, s jedním a se šesti
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture regular -Profile gameplay_garden -TimeoutSeconds 300 # bez zahrady, s jednou a se šesti
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture regular -Profile gameplay_christmas -TimeoutSeconds 900 # zima bez vánočního módu a s ním, den i večer, nadhled, kabina a řidič
# Opakování bez sestavení/instalace: doplň -Apk <předchozí.apk> -ReuseInstalled
# Delší ověření (30 s na pohled): -Profile tablet -LongRun
# Rozpis CPU při pevném kroku: -Profile tablet -FixedStep
# Druhý renderer v izolované sestavení: -RenderingMethod mobile -PictureFactor 1.25
```

`-RenderingMethod` and `-PictureFactor` apply only at build time; `-Apk` and `-ReuseInstalled` run without building. A pinned factor keeps the size of the 3D image the same in both builds; the `gameplay` profile keeps the device's own size and its resolution safeguard.

The script uses the existing separate app **Vláčky – měření** (`cz.vlacky.hra.benchmark`; the app name is a Czech UI string), updates it over the existing installation and leaves it installed. It does not change the normal game or its layout. The benchmark's sound is off in its own process; the device volume and the normal game settings stay original. General Family Link notices are not changed.

The summary of one view goes into the log as `BENCH_3D`, and the worst frame separately as `BENCH_3D_WORST`: Android shortens a single message to 1024 bytes, so the summary has to fit into one record.

The `camera` profile measures eleven scenarios with the normal game toolbar: five separate movements or views, three reference variants of the original materials and three diagnostic variants (no shadows, half-size viewport, pause). The diagnostic FPS is not a setting of the normal game. The profile takes about eight seconds per case, without `-LongRun` or `-FixedStep`. [Current results](../../work/3d-camera-performance.md).

The `prepare` profile records the first build of the 3D view of a new world, four repeated builds and a second new world (the first frames of the map and the 3D view separately), with a breakdown by the phases of `WorldView.build_phases`. [Current results](../../work/3d-preparation.md).

The `gameplay` profile adds to the `regular` or `stress` world two car parks, two parked cars, occupied seats in passenger cars and a depot with a train on a separate track. It uses the normal game rendering with LOD and the resolution safeguard switched on. Each view measures 18 seconds of really moving traffic and the driver in fog for 45 seconds; screenshots are taken only outside the measured interval. It is not a comparison of the cost of individual features. This profile does not accept `-FixedStep` or `-LongRun`.

The `models` profile compares the current models with the proposed design car, wagon and broadleaf tree at a fixed LOD 0, without textures and with textures. Eighteen cases use really moving traffic, a fixed base GPU resolution (BXM factor 1.25, A7 factor 1.0) and the safeguard switched off; the variants are repeated in reverse order. After selected cases it takes a real snapshot of the display outside the measured interval. Call: `-Profile models -Fixture regular -Device <address:port> -KeepInstalled -TimeoutSeconds 600`; for the stress world, reuse the same APK with `-Apk <view3d.apk> -ReuseInstalled`. [Method and limits of the design experiment](../../work/3d-model-textures-phone.md).

The `model_lod` profile adds a fourth variant that switches among three LODs (24 cases); `model_lod_tune` measures only the current models and this variant (12 cases). Cars and wagons share three prepared meshes; broadleaf trees are reassigned into spatial MultiMesh batches once every 250 ms. It is a development experiment outside the game, including its limits of appearance and cost. [Rules, tuning and A7 results](../../work/3d-model-lod-tablet.md).

The `details` profile alternates three variants in the bird's-eye view, the train cab, a car, zoom and a combined movement: the original look, only the limit on distant tufts and flowers, and both with textures. Each of the fifteen cases restores the same world, warms up during a pause and measures eight seconds of really moving traffic with the normal game toolbar. Diagnostics allow forcing the trial even on an unverified GPU; the normal game switches it on on Android only for the verified PowerVR BXM-8-256. The A7 tablet awaits separate verification. [Procedure](../../work/3d-detail-plan.md).

On the tablet, one finger pans the bird's-eye view, and two fingers zoom and pan. In the cab, one finger turns the view sideways and up and down; another finger does not disturb it. The buttons at the top switch 2D / bird's-eye view / cab, and the menu selects the vehicle. In 2D the original touch rules of the game are kept. The tour from the benchmark menu uses the `tablet` profile: resolution 1280 × 768 on the tested tablet, simpler shadows and MSAA off; the PC stays at the original quality. Shadows have a shorter range and may be less sharp close up. The comparison profiles `original`, `no_msaa`, `no_shadows` and `balanced` remain for measurement; the last one reduces only the 3D viewport to half in both dimensions, while the UI stays sharp.

[Current results on the tablet](../../work/3d-tablet-experiment.md). The automatic measurement uses the same code as on the PC and, for each view, a new world from the same snapshot; it does not work with the child's real saved world.

The world size is set by `-Fixture demo|regular|stress`, or by the buttons **Malý** / **Větší** / **Zátěžový** (small / larger / stress) in the tablet launcher. Both larger worlds have an area of 2496 × 1728, eight track moves, four switches, connected roads, forests, fields and four villages. `regular` contains three trains, eight cars and two buses; `stress` contains five trains, thirty cars and two buses. They use the same landscape and the real game JSON format.

The default benchmark warms up the image during a pause and then measures eight seconds of normal operation per view. Larger worlds also add camera pan and zoom in 2D and 3D. The summary contains sample counts, P95, maximum, CPU update, rendering phase, preparation time and the distances actually covered. A new world is restored from the same snapshot before each case.

`-FixedStep` is diagnostic: trains, level crossings and cars move by 1/60 s per frame, and the identical course of traffic across cameras is checked. Its FPS does not express the speed of normal play at low performance. Older measurements also did not restore car driving after loading, so they cannot be compared directly with current results.
