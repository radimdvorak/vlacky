# Single long frames in Free Drive on Galaxy Tab A7

**2026-12-28**, branch `diag/free-drive-hitches` from `32e0bf15`. Diagnosis only: nothing in `scripts/` was changed. Data: [`benchmarks/free-drive-hitches-a7-2026-12-28.json`](benchmarks/free-drive-hitches-a7-2026-12-28.json).

## Conclusion

Most long frames are **the game drawing something for the first time**, not Free Drive, the piles, the sounds or the frame rate in general. Of the 10 frames of 50 ms or more in 16 minutes of measured driving:

| Cause | Frames | What happens |
|---|---:|---|
| Thought clouds | 5 | A new wish appears above a figure. The shared picture sheet of clouds (`WishSheet` in `scripts/view3d/world_view.gd`) is drawn again as a whole. The very first cloud also held up the rendering for about 52 ms in two of three runs: **108 ms** |
| 2D pictures of vehicles | 3 | A vehicle of some kind and colour brakes for the first time. The **hidden 2D map** asks for its picture with brake lights, and `scripts/vehicle_atlas.gd` draws the whole sheet of 15 to 20 vehicles again. Nobody sees it in 3D |
| Android | 2 | Google Play services collecting garbage while the system was short of memory |

- Computing or waiting: in all ten the update took 36 to 66 ms, and the trace shows the main thread computing in it (run 4 has no trace). Only the first cloud added a real wait, for storage. The game thread waited for a free CPU for 6.5 ms at most, in one of the Android frames.
- **Confidence:** high for the two sheets (named in the frame itself, repeated at the same second in independent runs, and back again when the sheet was emptied). High for the Android pair (seen in the scheduler trace). Medium for the storage wait: it is certainly one storage read, but which file is not known.
- The three frames of the original measurement (121.9, 67.5 and 124.5 ms) were **not** reproduced as such, and that file cannot tell. The causes found are large enough to explain them, and they also occur without piles, but this is an inference.

## Method

Profile `drive_hitches` (`experiments/view3d/drive_tracks_bench.gd`): the `regular` world, chase camera, a really driven car on one line, 40 s per case, autumn and snow, with and without piles. `hitch_recorder.gd` keeps every frame. Time `t` runs from the start of a case and includes 3 s of settling.

| Run | Commit | What | System trace |
|---|---|---|---|
| 1 | `a4fd0395` | two equal rounds, split into before / update / render | perfetto: scheduling, clocks, gfx |
| 2 | `80c42c2d` | also the parts of the update, and what was made for the first time; round 3 starts with an **empty vehicle sheet** | the same |
| 3 | `fc09e3a5` | `drive_sheets`: the vehicle sheet drawn again every second, driving and with all standing still | the same |
| 4 | `732d6eb1` | round 1 once more, with the clouds logged; stopped after that round | none, on purpose |

About 28 minutes of tablet time. The battery stayed at 23.5 to 28 °C, thermal status 0, the maximum clock was not lowered. Whole cases: mean 25.2 to 26.9 ms, P95 29 to 32 ms (limit 40 ms).

## Every frame of 50 ms or more

Times in ms. "Canvas" is the drawing of 2D items at the end of the update (normally 0.4). It was not split in run 1; there the cause comes from the same event in runs 2 and 4.

| Run, case | t (s) | Frame | Before | Update | of it canvas | Render | Main thread | Cause |
|---|---:|---:|---:|---:|---:|---:|---|---|
| 1 autumn piles 1 | 22.10 | 79.9 | 2.4 | 65.7 | – | 11.7 | computing | vehicle sheet: first braking red car |
| 1 snow piles 1 | 27.80 | 60.1 | 1.9 | 41.9 | – | 16.3 | computing, 5.4 storage | first cloud |
| 1 snow piles 1 | 30.27 | 50.6 | 5.4 | 36.1 | – | 9.0 | computing | further clouds |
| 2 snow piles 1 | 27.84 | 108.3 | 1.9 | 42.5 | 14.8 | 63.8 | computing, **52.3 storage** | first cloud |
| 2 snow piles 2 | 40.03 | 58.3 | 3.9 | 38.8 | 2.5 | 15.6 | computing slowly, on a small core | Android |
| 2 snow piles 2 | 40.09 | 54.8 | 5.5 | 37.8 | 0.4 | 11.5 | computing slowly, 6.5 waiting for a CPU | Android |
| 2 autumn nopiles 3 | 7.14 | 58.9 | 4.1 | 44.9 | 31.8 | 9.8 | computing | vehicle sheet: first braking red bus |
| 2 autumn nopiles 3 | 23.28 | 77.3 | 6.7 | 61.2 | 45.9 | 9.4 | computing | vehicle sheet: first braking red car |
| 4 snow piles 1 | 27.90 | 107.5 | 1.7 | 39.3 | 14.3 | 66.5 | no trace; same shape as run 2 | first cloud (`house`, `bus0`) |
| 4 snow piles 1 | 30.36 | 54.3 | 4.8 | 39.6 | 16.0 | 9.9 | no trace | further clouds |

Outside the measured part (discarded cases and settling):

| Run, case | t (s) | Frame | Main thread | Cause |
|---|---:|---:|---|---|
| 2 discarded 2 (snow) | 1.76 | 64.1 | computing, 42.3 in the 3D view | first open doors of a blue bus in winter: three models built at once (`bus_open_mesh`, `bus_door_leaf_mesh`) |
| 2 autumn piles 1 | 0.13 | 79.4 | **51.2 storage** | one storage read during the simulation; not repeated, trigger unknown |
| 4 discarded 1 | 0.67 | 50.1 | no trace | vehicle sheet: first braking violet car |
| 18 frames, runs 1 to 4 | ≈ 0.05 | 50–57 | computing | the benchmark: first recorded frame after 25 s simulated in advance |

Run 3 has three more (50.0, 50.4, 54.8): sheets drawn on purpose.

## How the hypotheses came out

- **a. Android: the smaller part.** Two frames. In both, the garbage collector of Play services ran for about 50 ms and `kswapd` for about 30 ms, and in the first the game thread was moved to a small core. In every other traced long frame it was running, with about 1 ms of waiting for a CPU at most, at 1.8 to 2.0 GHz. Tracing is not the cause: run 4 had none.
- **b. First use by the driver: only the first cloud**, as a storage read in the render phase, at the same place in all three runs (5.4 and 52.3 ms in the traces; run 4 has no trace, but its render part was as long as in run 2).
- **c. Work of the game: the main cause**, as above. There was no geometry build in any of these frames. In runs 2 and 4 the parts with traffic, LOD and the obstacle grid took close to their usual time, except in the Android frames.
- **d. Sounds: no.** No sound was being made in any of them.
- **e. The benchmark: only its first frame of a case**, which is not measured.
- Piles: hitting one never made a long frame. That most long frames fell into `piles` cases is the timing of the traffic; the same vehicle sheet did it without piles in round 3.

## The vehicle sheet

- Round 1 → round 2 → round 3 (sheet emptied): new pictures in recorded frames 4 → 0 → 6. The spikes came back with them, with the same car driving the same line.
- One redraw took 5 to 10 ms in 13 natural cases and 29 and 41 ms in two others. In run 1 the same picture cost some 40 ms, in run 2 it cost 8.6.
- 86 forced redraws took 6 to 19 ms, driving and standing alike. The extra time comes as single stalls of 2 to 6 ms inside a picture. **Why a few natural ones take 30 to 40 ms is not explained**; the thread was computing, not waiting. On the PC all redraws take about 2 ms.
- The first braking also adds the 3D brake lamps of that vehicle (10 nodes, about 2 to 4 ms).
- The code is old (the sheet is from 0.27.0) and applies to every 3D view, not only to Free Drive. Lights in the evening and snowy flatbeds are further pictures, so more of them come with the first evening and winter.

## What would fix it (as proposed; 2 and 3 are done, 1 was tried and dropped, see below)

| | Change | Expected effect on A7 | Risk | Worth it |
|---|---|---|---|---|
| 1 | Vehicles and train cars skip their 2D drawing while the map is hidden in 3D, as playgrounds, boats and crossings already do (`skip_culled_draws`, `redraw_after_cull`) | Removes the vehicle sheet from 3D: 5 to 41 ms less in those frames | Low. All vehicles are drawn once on the way back to the map, which moves one redraw there | **Yes, first** |
| 2 | Clouds: draw only the new cloud into the sheet instead of all of them | Roughly 10 ms less for each new cloud | Medium: the sheet must not be cleared, so its old pictures need a check after a lost graphics context | Yes |
| 3 | Show one cloud out of sight while 3D is being prepared | Moves the first-use wait (up to 52 ms) under the preparation notice | Low to medium; to be confirmed by measuring, because the file read is not known | Yes, with 2 |
| 4 | Prepare the open bus doors in advance, or one model per frame | About 35 ms less, once per bus colour, LOD and winter/other | Low; a little more memory | Optional |
| 5 | Android's own work | none | – | No |

With 2 and 3 the rest should stay mostly under 50 ms (not measured on the tablet); a frame caused by Android will still come now and then.

## Done: fixes 2 and 3; fix 1 tried and dropped (branch `fix/first-draw-hitches`)

| | What was done | Differs from the proposal |
|---|---|---|
| 2 | Each picture of a sheet is its own canvas item, on the vehicle sheet and on the cloud sheet, so adding one runs the drawing of that one only. The viewport still renders the whole page | The sheet is still cleared, so nothing depends on the old content of the texture |
| 3 | `WorldView._warm_wish_cloud` draws one cloud with its dots under the preparation notice, too small to be seen; it takes no slot, is drawn once per view and ends with the preparation, on the return to the map and with a replaced world | – |

PC only (RTX 4060, Compatibility renderer, medians):

| Adding one picture to a sheet of | 1 | 10 | 20 |
|---|---:|---:|---:|
| Vehicles, script before → after (ms) | 0.38 → 0.28 | 2.15 → 0.16 | 3.47 → 0.22 |
| Vehicles, whole frame before → after | 1.10 → 0.82 | 3.22 → 1.04 | 5.02 → 1.47 |
| Clouds, script before → after | 0.73 → 0.34 | 5.01 → 0.52 | 8.63 → 0.46 |
| Clouds, whole frame before → after | 1.35 → 0.89 | 6.80 → 1.95 | 11.37 → 2.70 |

- Pictures: 58 vehicle pictures (day, braking, lights, winter; two pages) and 48 clouds rendered with the old and the new sheets differ by **0/255**.
- The first cloud, starting with an empty shader cache: without the advance cloud the first real one creates one new file, `shader_cache/SceneShaderGLES3/<hash>/<hash>.cache` (the 3D shader of the cloud sprite), and its frame takes 22.4 ms; with it, no new file and 8.4 ms. That this file is what the tablet reads is an inference.
- Not measured on a device. Fix 4 (bus doors) was not done.

**Fix 1, vehicles skipping their 2D drawing in 3D, was built (`83d4d2c8`) and removed again.** With fix 2 a new picture is already cheap, and the skip moved work into the frame that returns to the map. First frame of the return on the PC, `stress` world (32 cars, 5 trains), without → with the skip: plain 16.7 → 17.0 ms; evening began in 3D, lit pictures already made 27.5 → 28.5 ms; **the same, lit pictures not made yet 28.6 → 41.4 ms**. It also added a state to every vehicle. So the hidden map still draws vehicles in 3D and asks the sheet for new pictures.

## Not verified

- The original three frames, and what exactly is read from storage.
- The rare slow redraw of 30 to 40 ms.
- The time of the cloud sheet alone: it is the whole canvas part of the frame, in which nothing else was drawn anew.
- Moto G73, other worlds, the cab and the evening. A world with more colours has a larger sheet (up to 32 pictures on a page).
- The fixes on a tablet: 0.54.1 was released with PC measurements only, by the decision of the user (2026-12-28). A later check: `drive_hitches` before and after.

## Tools

- `tools/experiment-3d-android.ps1 -Fixture regular -Profile drive_hitches -FrameGuard off -Device <id> -KeepInstalled` (11 minutes), `drive_sheets` (2.5 minutes).
- `tools/provenance-common.ps1`: the launcher ended with 255 because `Select-Object -First 1` stopped Godot before it finished `--version`. Confirmed (−1 before, 0 after) and fixed.
