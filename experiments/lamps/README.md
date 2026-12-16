# PC experiment with lamps

A comparison scene over the normal 2D simulation and the shared 3D renderer. Lamps are also in the normal game, in the Building menu; this helper scene does not save to the player's layout. All snapshots and logs belong to the system temp. Pass the engine as in the main README, through `GODOT_CONSOLE` or `-Godot`.

```powershell
.\tools\lamps-pc.ps1 -Mode Play -Godot $env:GODOT_CONSOLE
.\tools\lamps-pc.ps1 -Mode Benchmark -Fixture stress -Godot $env:GODOT_CONSOLE
.\tools\lamps-pc.ps1 -Mode Benchmark -Fixture regular -Godot $env:GODOT_CONSOLE
.\tools\lamps-pc.ps1 -Mode Capture -Godot $env:GODOT_CONSOLE
```

## Manual tour

In the bird's-eye view, turn on the toggle "Tažení lamp / kamera" (lamp dragging / camera) and drag along a road with the left button. The preview grows after every 120 units of route length; the start of the drag determines the side. Releasing creates a row, and Undo removes it in one step. The buttons 0/20/80 show the layout across the world, and "Záře" (glow) / +2 / +4 change the local lights. The game's top controls switch the cabs, the bird's-eye view and the environment. For the comfort of the manual trial, the FPS cap is 60; measurement turns it off.

Dragging so far stays on one selected road curve. The transition between the branches of a junction, the final collision, tools for a single lamp, Redo and saving are part of the future game integration. Elevated routes are left out of placement in this experiment; the surfaces of bridges and embankments are not finished. The presets contain lamps along roads and along tracks.

## Measurement

0 lamps and 20/80 lamps with economical glow, with two or four real lights. Always the same starting JSON and normal operation, 1.5 s of warm-up in pause and 4 s of driving; the second repetition reverses the order of the variants. Train cab, driver and close bird's-eye view, 42 cases in total for each world. VSync and the FPS cap are off, the resolution is fixed at 1280 × 720 with 2× MSAA, the FPS safeguard is off, evening without fog. The output checks the really covered distance and reports the number of active lights, not only their permitted limit. P95, average and maximum are whole frames; this is not an isolated GPU time.

The lamps share models and spatial batches and have no additional live shadows. The glow on the ground uses a small depth-tested additive surface; it does not light vehicles itself. Real spotlights are limited to 2 or 4 without shadows, have a limited range, and switch off and on when the selection changes. In the bird's-eye view the selection follows the point of interest on the ground; in the cab, the camera position. Switching to evening alone does not rebuild the models.

`Capture` compares a stopped identical world at different lighting levels and in all seasons, including the winter caps of the lamps and the map illustration. The map is only a preview of the look and is not the subject of this FPS measurement. Automatic restoration of lamps after any rebuild of the world, distance LOD of small details, shielding of light by walls, and masking of blotches on complex surfaces still have to be solved before integration.

A short technical check: `-Mode Smoke`. The calculation of the row is verified by `godot --headless --path . --script res://experiments/lamps/checks.gd`; real mouse dragging and one Undo are verified by the graphical `pc.gd -- --play-smoke --output=<temp>`.

[Result and limits of the PC measurement](../../work/lamps-pc.md).

## Precomputed light and LOD (PC and phone)

The `-Hybrid` switch selects the new comparison: no lamps, 80 lamps with the original decorative glow, four original live lights, precomputed surfaces, and the hybrid. The hybrid has precomputed lighting of the static road, ground and fixed models; live spotlights light only moving objects. Depending on height above the ground and with hysteresis, it chooses 4 / 2 / 0 spotlights. Switching day/evening changes the intensity without repeating the calculation. This is an approximate lighting without shadows from lamps and reflections, not LightmapGI. Trees in MultiMesh and transparent surfaces do not yet take the precomputed light. A change of the row recalculates the whole cache, not only the affected area.

```powershell
.\tools\lamps-pc.ps1 -Hybrid -Mode Benchmark -Fixture stress -Godot $env:GODOT_CONSOLE
.\tools\lamps-pc.ps1 -Hybrid -Mode Capture -Fixture stress -Godot $env:GODOT_CONSOLE
.\tools\experiment-3d-android.ps1 -Profile lamps -Fixture stress -Device '<adresa:port>' -KeepInstalled -TimeoutSeconds 600 -Godot $env:GODOT_CONSOLE
# Další běh stejného APK: přidej -Apk <předchozí.apk> -ReuseInstalled.
```

Five variants × four views (train, car, close and distant bird's-eye view) × two reversed orders = 40 cases. The PC measures 4 s, the phone 6 s of real operation after 1.5 s of warm-up. The cache calculation and the snapshots for visual comparison lie outside the intended measured interval. The phone uses the normal materials and the experiment's resolution with the FPS safeguard off; the real viewport and MSAA are in every record. The PC uses 1280 × 720 / 2× MSAA. During each frame, the visibility of the static layer is checked, and at the end the really covered distance of all groups and of the selected vehicle. The FPS count alone is not a check of correct appearance.

Targeted graphical check: `godot --path . --script res://experiments/lamps/pc.gd -- --hybrid-checks --output=<temp>`. It verifies the transitions 4/2/0, day/evening without new preparation, the masks of static and moving objects, preservation of the saved world, and the return of the original models after the experiment is switched off. Results: `work/lamps-hybrid.md`.

The real in-game look in all seasons is captured by the graphical `game_capture.gd -- --output=<temp>` (a separate entry point via `--script res://experiments/lamps/game_capture.gd`). It uses the normal menu and the shared saved objects, not the lighting preset.
