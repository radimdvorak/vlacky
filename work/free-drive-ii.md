# Free Drive II – Driving Experience (Concept and Technical Plan)

Status: **Proposal for approval** (analysis and planning only; no production code changes yet).  
Base revision: `origin/main` (`f99fbd39a458572b3eea34642645f8e38f1af8df`, 2026-12-25).  
Related architecture: [ARCHITECTURE.md](../ARCHITECTURE.md#free-drive), [PLAN.md](../PLAN.md#driving-road-vehicles), [AGENTS.md](../AGENTS.md), [work/ai-workflow.md](ai-workflow.md).

## 1. Goal and design philosophy

Free Drive I delivered direct road-vehicle driving for cars, buses, and flatbed trucks with calm bicycle kinematics, static obstacle clearance, bridges, level-crossing gates, and basic bus doors. **Free Drive II – Driving Experience** builds on that foundation in five independently playable and verifiable stages (**A–E**), focused primarily on a **preschool child playing on a touch tablet** (Galaxy Tab A7) as well as a phone (Moto G73) and desktop keyboard.

Non-negotiable design principles:
- **Calm, open-ended toy play (Pok Pok direction):** no scores, no failures, no timers, no mandatory tasks, and no prescribed cargo or passenger destinations. Building stays available alongside driving.
- **Discoverable without reading:** every new driving control and world cue uses clear pictograms, warm toy colors, and direct physical response.
- **Child always stays in control:** helpers and assistants gently cushion mistakes; they never fight the child's hand or forbid deliberate off-road exploration.
- **Zero world-format churn:** `WorldStore.VERSION` (`45`) remains unchanged across all five stages. Driving preferences (steering mode, tilt sensitivity, driving assistant toggle) are device preferences stored under a new `[free_drive]` section in `user://graphics.cfg` via `GraphicsSettings`, never in `world.json`.
- **Zero static 3D rebuilds from live driving state:** wheel steering angles, suspension roll/pitch, bus/truck bay highlights, manual door/cargo exchanges, and surface effects remain strictly transient and excluded from `WorldView.signature()`.
- **Strict mobile smoothness limits:** Galaxy Tab A7 whole-frame P95 ≤ **40 ms** (≥ 25 FPS) and Moto G73 whole-frame P95 ≤ **33.3 ms** (≥ 30 FPS) under real traffic, with zero per-frame HUD `_draw()` allocations.

---

## 2. Free Drive HUD Clarity and Ergonomic Budget

Adding steering modes, an assistant toggle, and truck warehouse actions must **not** clutter the screen or crowd the preschooler's thumbs. All five stages share one strict HUD layout budget implemented across `scripts/view3d/driving_hud.gd` and `scripts/view3d/view_mode.gd`.

### 2.1 Current layout baseline (`view_mode.gd:2350-2470`, `driving_hud.gd:197-260`)

- **Top-left:** Mode pill (`Bird` / `Cab` + fleet picker) + `Chase/Cab` toggle (+ `Look reset` only inside cab).
- **Top-right:** `Environment` button (+ `Sky Explorer` entry star underneath when sky allows).
- **Bottom-left:** Steering wheel (`wheel_rect`, Ø 148–212 × scale) with integrated Horn hub + `Exit` button (`exit_rect`, `[wheel ×]`).
- **Bottom-center:** Four non-interactive speed pips (`pips_rect`); Stage B replaces them with the digital speedometer (§2.2).
- **Bottom-right:** `Brake/Reverse` pedal (`brake_rect`), `Gas` pedal (`gas_rect`), and above `Brake`: `Door` button (`door_rect`, bus only).

### 2.2 Target Free Drive II HUD architecture

Split controls into **two spatially separated layers** so the child's driving thumbs never collide with mode/option buttons:

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ [Bird | Cab ▾] [Chase]  [Mode ▾] [Assist]                     [Environment] │  <- Top utility row
│                          └─(popover on tap: Wheel|Arrows|Tilt)     [★ Sky]  │     (away from thumbs)
│                                                                              │
│                                                                              │
│                        3D toy road & vehicle view                            │
│                                                                              │
│                                                                              │
│                                                           [Doors / Cargo]    │  <- At most 1 contextual
│  ┌──────────────┐                                         ┌─────┐  ┌──────┐  │     vehicle button
│  │  Steering    │  [Exit]                                 │Brake│  │ Gas  │  │
│  │ (Wheel/Horn  │                                         │ / ⬇ │  │  ▲   │  │
│  │  OR ◀ ▶+Horn │              [ 24 km/h ]                │     │  │  ▲   │  │
│  │  OR Tilt+Horn)              [▰▰▰▱▱▱]                   └─────┘  └──────┘  │
└──────────────────────────────────────────────────────────────────────────────┘
       Left thumb zone           Speedometer                 Right thumb zone
```

HUD budget rules:
- **Speedometer (display only):** one compact plate (about 136×42 × scale) replaces the speed pips: whole km/h over a horizontal speed bar, with a reverse arrow. It takes no touches, sits at the bottom centre and, where that would collide (narrow phones), moves to the free bottom gap or above the pedals/Door. Its spot is the same in all steering modes and for cars and buses, at least 8 × scale from every touch zone.
1. **Bottom-left (Steering thumb zone):** Shows **only** the active steering mode (`Wheel` with center Horn hub, **or** `◀ / ▶` dual pad + compact Horn button above/beside it, **or** compact Tilt level bar + Horn button). Never shows multiple steering schemes at once.
2. **Bottom-right (Pedal thumb zone):** `Brake/Reverse` + `Gas` + **at most one contextual vehicle action button** sharing the existing `door_rect` slot above `Brake`:
   - **Bus:** Doors button (gold highlight when inside a stop/terminal zone).
   - **Truck:** Cargo Load/Unload button (crate-and-ramp pictogram, gold highlight when inside a warehouse zone).
   - **Car:** Slot stays empty (cleanest screen).
3. **Top utility row (Setup / toggles — away from thumbs):** Adds **only two compact icon buttons** beside the existing `Chase/Cab` button in `ViewMode._resize()` (reserved in `row_avail` so narrow phones shrink cleanly without colliding with `_env_button`):
   - **Steering Mode selector button** (shows the icon of the current mode: wheel, arrows, or tilted tablet). Tapping opens a compact 3-icon popover right beneath it (1 tap selects and closes immediately; outside tap, `Escape`, pause, modal, or Free Drive exit closes it). Reuses the established `_env_panel` / `_cab_picker` touch-routing priority.
   - **Driving Assistant toggle button** (single pictogram: road with gentle guide halo / helper icon; lit sage/gold when ON, soft muted paper when OFF). One tap toggles immediately without a submenu.
4. **Zero extra buttons in Stage E:** Distinct vehicle horns reuse the existing Horn hub/button; turn blinkers and truck reverse chime trigger automatically from driving state; no manual wiper/blinker/headlight buttons are added to the HUD.
5. **Touch ergonomics & render cost:**
   - Primary thumb targets ≥ 56–64 logical px; top utility icons ≥ 48–52 logical px; minimum 16–20 logical px dead-space gap between distinct bottom controls so small fingers do not bridge two actions.
   - Preserve `DrivingHUD`'s static-paint invariant: `queue_redraw()` only on layout, theme, or discrete state transitions — never per frame while steering or tilting (use node `rotation`, `position`, and `scale` transforms for moving indicators).

---

## 3. Stage Roadmap and Dependencies

| Stage | Name | Primary files | Depends on | Shared simulation? (Delegation) | Playable milestone | A7/G73 perf risk |
|---|---|---|---|---|---|---|
| **A** | Touch Control Ergonomics | `driving_hud.gd`, `free_drive.gd` | Current `main` | Local to Free Drive HUD/session; **delegate** per default worker lineup | Noticeably easier steering, re-gripping, and slow creeping with existing wheel & pedals | Negligible (HUD transforms only) |
| **B** | Alternative Steering Modes | `driving_hud.gd`, `view_mode.gd`, `graphics_settings.gd`, `ui/icons.gd`, new `view3d/tilt_steering.gd` | Stage A (clean pointer & HUD spacing) | Preference & input routing across `ViewMode`; **delegate** | Switch live between Wheel, Arrows, and Tilt with remembered choice and safe fallback | Low (1 sensor read + EMA/frame) |
| **C** | Bus & Truck Interaction | `free_drive.gd`, `station_helpers.gd`, `road_car.gd`, `driving_hud.gd`, `world_view.gd`, `main.gd` | Stage A (slow creeping helps stop approach); independent of Stage B | **Yes** (`station_helpers.gd`, `road_car.gd`, `main.gd`) — **always delegate** | Reliable, forgiving bus boarding and manual truck crate loading/unloading with clear visual cues | Low (+1 transient live bay highlight mesh only in Free Drive) |
| **D** | Interactive Driving Assistant | new `free_drive_assist.gd`, `free_drive.gd`, `view_mode.gd`, `driving_hud.gd`, `graphics_settings.gd` | Stage A + B (top bar & `[free_drive]` prefs); benefits from Stage C stop/warehouse bay queries | **Yes** (reads `road_network.gd`, `road_traffic.gd` signals/vehicles, `free_drive_obstacles.gd`) — **always delegate** | Calm optional lane/curve/obstacle/signal/stop co-pilot that never fights the child | Low–Medium (must stay ≤ 0.3 ms on A7; cached edge + 3-point probe) |
| **E** | Driving Feedback & Vehicle Feel | `road_car.gd`, `road_car_art.gd`, `bus_art.gd`, `world_state.gd`, `world_view.gd`, `model_lod.gd`, `road_vehicle_models.gd`, `free_drive.gd`, new `free_drive_audio.gd` | Stage A (smooth throttle/steer); independent of B–D | **Yes** (`world_state.gd` DTOs, 3D LOD models, audio) — **always delegate** | Turning front wheels, reactive toy motor & surface audio, gentle suspension rock, surface puffs | **Medium** (+2 wheel draw calls & ≤ 1 puff MultiMesh on 1 driven vehicle; mandatory A7/G73 A/B) |

Recommended implementation order: **A → B → C → D → E** (each stage merged and verified on its own branch before starting the next, or C developed in parallel with B only if isolated worktrees avoid merge conflicts in `driving_hud.gd`).

---

## 4. Stage A – Touch Control Ergonomics

### 4.1 Findings from current implementation

Code audit of `scripts/view3d/driving_hud.gd` and `scripts/free_drive.gd` identified four concrete usability bottlenecks for preschoolers:
1. **Bottom-arc direction inversion (`driving_hud.gd:771-774`):** Rim dragging computes `atan2(_prev_vec.cross(cur), _prev_vec.dot(cur))` and blends horizontal motion (`relative.x / radius`) at only 35% and *only* when `cur.y < -radius * 0.15`. When a preschooler places a thumb on the middle or lower half of the wheel and slides right, the circular cross-product turns the wheel **left**.
2. **Immediate spring-back punishes re-gripping (`driving_hud.gd:416-423`):** On pointer release (`_wheel_pointer = -2`), `steer_value *= exp(-8.0 * delta)` drops 50% of steering lock in ~87 ms. When a small hand runs out of thumb travel in a sharp turn and lifts for 120–180 ms to re-grip, the wheel snaps back mid-turn.
3. **High minimum crawl speed (`free_drive.gd:19, 558`):** `MIN_THROTTLE_SHARE := 0.50` forces the car to accelerate to **55 map units/s** even when the child touches the very bottom of the gas pedal (`gas_throttle = 0.0`). Slow precision maneuvers (approaching a bus stop, warehouse ramp, or bridge entrance) are disproportionately hard.
4. **Tight inter-control gaps and horn wobble (`driving_hud.gd:209, 225, 738`):** `gap := 12.0 * _scale` between Brake and Gas (and between Wheel and Exit) is tight for imprecise touches, and the horn tap movement tolerance (`10.0 * _scale`) drops taps when a child's finger rolls slightly on the glass.

### 4.2 Scope

- Improve touch forgiveness, re-gripping, and horizontal-drag naturalness on the virtual steering wheel.
- Refine active hit zones, invisible hit-slop margins, and inter-control spacing (Wheel, Exit, Brake, Gas, Bus Doors).
- Enable finer low-speed throttle control on the lower part of the gas pedal while preserving all existing inertia, top speeds, braking, and two-step reverse behavior.
- No new steering modes (Stage B) and no new HUD buttons.

### 4.3 Technical approach

1. **Hybrid horizontal-friendly wheel steering (`driving_hud.gd:handle()`):**
   - Keep `FULL_LOCK_RAD := 1.2217` feel on the top rim, but upgrade steering transfer so horizontal thumb sweeps always match visual left/right intent:
     - On the **upper half** (`cur.y <= 0`), blend angular delta with horizontal drag (`relative.x / maxf(radius, 1.0)`) at higher weight (e.g. 55–65%) so both circular turning and sideways thumb sweeps feel natural.
     - On the **lower half** (`cur.y > 0`), when finger motion is predominantly horizontal (`absf(relative.x) >= absf(relative.y) * 1.2`), drive steering from `+relative.x / radius` instead of the inverted bottom-arc cross-product; keep circular turning only for deliberate vertical-arc rim following near the left/right edges (`absf(cur.x) > radius * 0.55`).
   - Keep the central hub suspension (`cur.length() < radius * 0.40`) to prevent 180° angle jumps when crossing the center, and increase horn tap wobble tolerance from `10.0 * _scale` to `16.0 * _scale` (keeping the 350 ms window) while widening horn tap zone slightly (`radius * 0.36`).
2. **Re-grip grace window (`driving_hud.gd:step()`):**
   - Add `_regrip_grace := 0.0` (armed to `REGRIP_HOLD_SECONDS := 0.16` when `_wheel_pointer` releases while `absf(steer_value) > 0.15`).
   - During the grace window (when no keyboard steer is held), decay `steer_value` very gently (`exp(-1.5 * delta)`) instead of snapping back immediately; once the grace window elapses, resume the existing `exp(-8.0 * delta)` self-centering.
   - Result: re-gripping mid-turn retains ~80% of lock, while letting go to drive straight still centers cleanly within ~0.45 s.
   - On `cancel_all()` or `clear_pointer()` (focus loss, pause, modal), zero `_regrip_grace` immediately so centering is never delayed after interruption.
3. **Touch zones and spacing (`driving_hud.gd:layout(), hit_test(), handle()`):**
   - Increase `gap` between Brake and Gas from `12.0 * _scale` to `16.0 * _scale`, and between Wheel and Exit to `18.0 * _scale` (shrinking `wheel` diameter slightly only on very narrow viewports so controls never overlap).
   - Add a **bottom-left corner capture apron** for the steering wheel (`point.x <= wheel_rect.end.x + 12 * _scale` and `point.y >= wheel_rect.position.y - 12 * _scale` outside `exit_rect`) in addition to the `1.35 * radius` halo, so a thumb landing near the bottom-left bezel still grabs the wheel instead of hitting dead screen space.
   - Add non-overlapping **touch hit-slop** (`~8 * _scale` outward, clamped at midpoints between adjacent controls) for Gas and Brake pedals so near-edge touches register reliably without stealing from the neighboring pedal.
   - Preserve strict per-pointer ownership (`_wheel_pointer`, `_gas_pointer`, `_brake_pointer`, `_exit_pointer`, `_door_pointer`): a second resting finger near the wheel halo never steals an active wheel drag.
4. **Finer low-speed throttle curve (`free_drive.gd:19, 558`, `driving_hud.gd:20, 397-410`):**
   - Lower `FreeDrive.MIN_THROTTLE_SHARE` from `0.50` to `0.22` (target crawl ≈ 24.2 map units/s on asphalt, ≈ 19.4 on meadow — matching `MAX_REVERSE_SPEED = 26.0`!).
   - Apply a smooth progressive curve in `FreeDrive._step_speed()`:
     ```gdscript
     var shaped := pow(clampf(gas_throttle, 0.0, 1.0), 1.35)
     var share := lerpf(MIN_THROTTLE_SHARE, 1.0, shaped)
     ```
     This expands the gentle crawl zone across the lower ~40% of the gas pedal while full top-of-pedal press (`gas_throttle = 1.0`) reaches exact `MAX_FORWARD_SPEED = 110.0`.
   - Keep **all** existing character constants unchanged: `MAX_FORWARD_SPEED = 110.0`, `MAX_REVERSE_SPEED = 26.0`, `ACCEL = 72.0`, `COAST_DECEL = 17.0`, `THROTTLE_DECEL = COAST_DECEL * 1.4`, `BRAKE_DECEL = 165.0`, `MEADOW_SPEED_FACTOR = 0.80`, `STOPPED_EPSILON = 0.5`, and `_reverse_armed` two-step reverse contract. Keyboard gas keeps `gas_throttle = 1.0`.
   - Adjust `GAS_FILL_MIN` in `driving_hud.gd` from `0.30` to `0.20` so the lowest crawl setting visually matches the calmer speed.

### 4.4 Dependencies

- Depends only on `main` (`f99fbd39`). No external subsystem dependencies.

### 4.5 Risks and mitigations

| Risk | Mitigation |
|---|---|
| Lowering `MIN_THROTTLE_SHARE` breaks existing tests in `play_roads_test.gd` (`_free_drive_throttle_and_inertia`) or `view_ui_test.gd` (`_free_drive_gas_slider_checks`) that assert exact 0.50 speed share. | Audit and update those specific threshold assertions in the same commit while keeping full-throttle, coast, brake, and two-step reverse assertions strictly intact. |
| Re-grip grace window feels "floaty" on straight roads if too long. | Cap grace at 0.16 s and activate only above `absf(steer_value) > 0.15`; tune on Galaxy Tab A7 during practical verification. |
| Horizontal-fallback rule feels jerky if crossing `cur.y == 0` mid-drag. | Smoothly blend the lower-half horizontal rule over a transition band (`cur.y` from `-0.15 * r` to `+0.25 * r`) instead of a hard `if` step. |

### 4.6 Acceptance criteria

- Dragging horizontally left→right across the upper, middle, or lower half of the wheel consistently steers **right** (never inverts sign).
- Releasing the wheel at `steer_value = 0.8` and re-grabbing within 120 ms preserves ≥ 65% of steering lock; leaving it released returns `steer_value` to `0.0` within 0.6 s.
- Holding the bottom of the gas pedal (`gas_throttle = 0.0`) stabilizes speed at 22–28 map units/s on asphalt; sliding to the top (`1.0`) reaches `110.0` map units/s; releasing coasts at `COAST_DECEL = 17.0`; two-step brake→stop→release→brake reverse is unchanged.
- No layout overlap on 2000×1200 (Tab A7), 2400×1080 (Moto G73), 1280×720, and narrow portrait/small windows; zero per-frame HUD `_draw()` calls during steady steering.

### 4.7 Verification

- **Automated tests:** Extend `_free_drive_checks` and `_free_drive_gas_slider_checks` in `tests/view_ui_test.gd` (horizontal lower-half drag, re-grip grace window, corner capture apron, hit-slop non-overlap, horn wobble tolerance) and `_free_drive_throttle_and_inertia` in `tests/play_roads_test.gd` (low-speed crawl target, preserved coast/brake/reverse). Run `tests/run.ps1 -Suite view_ui,play_roads`.
- **Practical device check (Tab A7 & Moto G73):** 5-minute manual drive with a preschooler (or one-handed thumb simulation) testing tight turns with re-gripping, slow creeping along a road, horn tapping, and verifying no accidental Exit taps.

---

## 5. Stage B – Alternative Steering Modes

### 5.1 Scope

Introduce three equal, live-switchable steering modes inside Free Drive:
1. **`wheel`** (default): ergonomic virtual steering wheel from Stage A.
2. **`arrows`**: Left (`◀`) and Right (`▶`) touch pads with smooth progressive steering ramp-in and slide-across support.
3. **`tilt`**: device tilt steering using accelerometer/gravity sensors with calibration, dead zone, sensitivity curve, low-pass filtering, orientation compensation, and automatic fallback to touch controls.

Stage B also replaces the four speed pips with a **compact digital speedometer** (whole km/h and a horizontal speed bar). Vehicle physics, top speeds and inertia do not change.

### 5.2 Technical approach

1. **Device preference persistence (`scripts/view3d/graphics_settings.gd`):**
   - Add `free_drive_defaults()`, `load_free_drive(path)`, and `save_free_drive(path, values)` under `[free_drive]` in `user://graphics.cfg` (atomic `.tmp` + rename, same pattern as `[sky]` and `[building_aids]`):
     - `steering_mode`: `"wheel"` | `"arrows"` | `"tilt"` (default `"wheel"`, sanitized on load).
     - `tilt_sensitivity`: `float` clamped `0.6..1.6` (default `1.0`; reserved for future tuning without a noisy slider in the child HUD).
   - `Main` loads `[free_drive]` alongside graphics settings (isolated path in tests, never touching `user://world.json`).
2. **Live mode switcher UI (`scripts/view3d/view_mode.gd`, `scripts/view3d/driving_hud.gd`, `scripts/ui/icons.gd`):**
   - Add three clear pictograms in `scripts/ui/icons.gd`: `STEER_WHEEL` (existing steering wheel icon), `STEER_ARROWS` (rounded `◀ ▶` pair), and `STEER_TILT` (small tablet icon with gentle curved tilt arrows).
   - Place ONE compact **Steering Mode button** in `ViewMode`'s top-left Free Drive row (after `_chase_button`).
   - Tapping it opens a compact 3-icon popover right beneath the button (like `_env_panel`), routed with high priority in `ViewMode._input()` (behind modals/pause/toolbar, ahead of `DrivingHUD` and camera).
   - If hardware tilt sensors are unavailable (e.g. desktop PC without accelerometer), show the Tilt icon subtly dimmed/disabled (or omitted on non-mobile platforms unless a test sensor provider is injected) so a player cannot pick a dead mode.
   - Selecting a mode updates `DrivingHUD.set_steering_mode(mode)`, persists via `Main.request_free_drive_steering_mode(mode)` → `GraphicsSettings`, and closes the popover immediately.
3. **Safe live-switching invariants (`driving_hud.gd`):**
   - On `set_steering_mode(new_mode)`:
     - Release **only** active steering pointers (`_wheel_pointer = -2`, `_arrow_pointer = -2`, `_horn_pointer = -2`, `_regrip_grace = 0.0`).
     - **Never** clear `_gas_pointer`, `_brake_pointer`, `_key_gas`, `_key_brake`, `_key_space`, `drive.drive_speed`, or `drive._reverse_armed` — switching modes mid-cruise must never trigger sudden acceleration, sudden braking, unintended reversing, or stuck pedals.
     - If switching into `"tilt"`, immediately run `tilt.calibrate_now()` from the current filtered gravity sample so the vehicle continues straight at the angle the child is currently holding the tablet.
     - On `cancel_all()`, `clear_pointer()`, pause, modal, or Free Drive exit, release all active arrow/horn/wheel pointers cleanly.
4. **Directional Arrows mode (`driving_hud.gd`):**
   - Occupies the exact bottom-left steering footprint (`wheel_rect` bounding region, widened slightly horizontally if space allows, keeping ≥ 18 × `_scale` gap from `exit_rect`):
     - Two large rounded tactile pads side by side: **Left (`◀`)** and **Right (`▶`)**, separated by a crisp visual groove (~10 × `_scale`), minimum 68×68 × `_scale` each.
     - **Single-pointer slide-through:** One pointer (`_arrow_pointer`) tracks the dual-arrow region; sliding a thumb directly from `◀` across the groove onto `▶` switches target direction smoothly without lifting the finger!
     - **Smooth progressive steering ramp:** `steer_value` ramps toward `-1.0` / `+1.0` with a soft ease-in rate (e.g., initial gentle rate `1.8/s` up to `|steer| = 0.35`, then `3.2/s` to `1.0`) so quick taps nudge the lane gently and holding makes a smooth full turn; releasing uses the same calm `exp(-8.0 * delta)` self-centering.
     - **Dedicated Horn button:** One compact round terracotta Horn button (matching the wheel hub look, 48×48 × `_scale`) placed cleanly above the left pad (away from `exit_rect`) so the child can still honk in Arrows mode.
     - Static-paint invariant: arrow pads only `queue_redraw()` when `pressed_side` (`-1` / `0` / `+1`), layout, or dark theme changes.
5. **Tilt Steering mode (`scripts/view3d/tilt_steering.gd`, pure `RefCounted`):**
   - **Injectable sensor seam** (`sensor_source: Callable` returning `{gravity: Vector3, accel: Vector3, orientation: int}` — defaults to `Input.get_gravity()`, `Input.get_accelerometer()`, `DisplayServer.screen_get_orientation()`). Enables 100% deterministic headless unit testing!
   - **Sensor availability & fallback:**
     - Prefer `gravity` when non-zero; fall back to `accelerometer` when `gravity.length_squared() < 0.01`.
     - Track `_valid_samples` and `_zero_elapsed`. If no valid non-zero vector arrives within `0.6 s` of entering Tilt mode (or on Desktop without injected sensors), emit `tilt_unavailable` → `DrivingHUD` smoothly falls back to `"wheel"` (or `"arrows"` if preferred) with `steer_value` decaying to `0.0` — never leaving the child stranded.
   - **Orientation compensation (`project.godot` uses `window/handheld/orientation=4`, `SENSOR_LANDSCAPE`):**
     - Map sensor axes to screen-right `g_right` using `DisplayServer.screen_get_orientation()`:
       - `SCREEN_LANDSCAPE`: screen-right aligns with `+gravity.x` (verify axis sign on real Android hardware during Stage B device test — Godot Android maps gravity to device natural portrait axes or rotated screen axes depending on Godot 4.x version; verify and lock with a 5-second on-device diagnostic log before finalizing!).
       - `SCREEN_REVERSE_LANDSCAPE`: flip lateral sign accordingly.
     - **Lap-and-upright angle projection:** Compute roll angle via `asin(clampf(g_right / maxf(g.length(), 0.001), -1.0, 1.0))`. Unlike `atan2(g_right, -g_down)`, `asin` remains stable and noise-free both when holding the tablet upright and when resting it nearly flat on a lap!
     - **180° orientation flip guard:** When orientation flips between `LANDSCAPE` and `REVERSE_LANDSCAPE`, hold output gently damped for `0.25 s` and re-baseline neutral offset so the car never violently snaps sideways.
   - **Calibration, dead zone, filtering, and sensitivity:**
     - **Calibration (`neutral_rad`):** Captured automatically on entering Tilt mode, resuming from pause/background, or tapping the tilt level bar (clamped to `±deg_to_rad(25.0)` so an extreme angle cannot break steering range).
     - **Low-pass filter:** Exponential moving average on the raw angle with time constant `TAU_SEC := 0.08` (`alpha = 1.0 - exp(-delta / TAU_SEC)`), suppressing hand tremor and couch vibration while staying responsive (~12 Hz).
     - **Dead zone:** `DEAD_ZONE_RAD := deg_to_rad(4.5)` around `neutral_rad` → `0.0` (prevents drift when a preschooler holds the tablet slightly crooked).
     - **Full lock:** `FULL_LOCK_RAD := deg_to_rad(26.0)` beyond the dead zone (scaled inversely by `tilt_sensitivity`), mapped smoothly to `-1.0..+1.0`.
     - **Avoid double dead-zone:** `FreeDrive.curved_steer()` already applies `STEER_DEAD_ZONE = 0.05` and `STEER_CURVE = 1.25`. For `"tilt"`, remap the post-dead-zone angle `[0..1]` onto `[STEER_DEAD_ZONE..1.0]` linearly (or let `FreeDrive` receive clean normalized input) so response starts immediately and smoothly right outside the 4.5° dead zone.
   - **Visual tilt indicator (`driving_hud.gd`):**
     - Replaces the wheel in the bottom-left zone with a compact, calm **wooden level bar / steering arc** (~150×48 × `_scale`) whose center puck shifts smoothly via `position.x` (zero per-frame `_draw()`) and a dedicated round **Horn button** beside/above it.
     - Tapping the tilt level bar re-calibrates neutral zero immediately with a gentle scale pop on the center puck.
     - Keyboard `A`/`D`/`Left`/`Right` continue to override steering cleanly on PC in all three modes.

6. **Digital speedometer (`scripts/free_drive.gd`, `scripts/view3d/driving_hud.gd`):**
   - **Scale:** 32 map units ≈ 4 m (`METERS_PER_MAP_UNIT = 0.125`, 1 u/s = 0.45 km/h). Car/bus top speed reads 50 km/h, truck 37 km/h; standing (≤ `STOPPED_EPSILON`) reads 0. A 0.01 km/h rounding slack keeps a top speed that is only approached asymptotically (back from the meadow) at 50.
   - **Source:** always the actual `drive_speed`, never the requested throttle, so coasting, braking, obstacle stops and a later Stage D speed cap show up by themselves.
   - **Per-vehicle normalization:** the bar is `|drive_speed| / max_forward_speed_for(kind)` (truck 82.5 u/s). The meadow factor does not rescale it: a car flat out on grass reads 40 km/h at 0.80.
   - **Fixed gradient:** green (0.00) → yellow (0.42) → orange (0.72, held to 0.80) → muted red (0.86–1.00); the speed only reveals more of this static bar, so red appears only near top speed.
   - **Reverse:** a small drawn arrow (no font glyph) beside a non-negative number.
   - **Cost:** plate, bar and arrow paint on layout/theme only; a speed change resizes the bar's clip and rewrites the text only for a new whole km/h. Zero per-frame HUD redraw.

### 5.3 Dependencies

- Builds on Stage A's HUD spacing and pointer ownership cleanup.

### 5.4 Risks and mitigations

| Risk | Mitigation |
|---|---|
| Godot 4.7.2 Android `Input.get_gravity()` axis convention differs across landscape vs reverse-landscape or Android OEMs (Samsung vs Motorola). | Isolate axis mapping in `TiltSteering.screen_right_component(vec, orientation)` and run an explicit on-device verification on **both** Galaxy Tab A7 (Android 12) and Moto G73 (Android 14) in both landscape orientations before sign-off. |
| Tablet rotates 180° accidentally when tilted steeply by a child. | `FULL_LOCK_RAD ≈ 26°` stays well below Android's ~60–70° auto-flip threshold, and the 180° flip guard damps any flip cleanly. |
| Mode popover steals a held gas touch or leaves steering stuck. | Popover touch claims only its own pointer index; switching clears only steering pointers and leaves pedal pointers untouched. Covered by automated stress tests. |

### 5.5 Acceptance criteria

- All three modes (`wheel`, `arrows`, `tilt`) can be switched back and forth live mid-drive without ending Free Drive, without resetting speed, without triggering unintended acceleration/braking/reversing, and without leaving any stuck pointer.
- Selected steering mode persists across Free Drive sessions and app restarts in `user://graphics.cfg` (`[free_drive]`), without changing `world.json` or `WorldStore.VERSION`.
- Arrows mode ramps smoothly from gentle nudge to full lock, supports single-finger slide from Left to Right, and provides a working Horn button.
- Tilt mode obeys dead zone (±4.5°), smooth filtering, neutral calibration, reverse-landscape parity, and automatically falls back cleanly to `"wheel"` when sensors are unavailable.
- Zero per-frame `_draw()` calls in `DrivingHUD` across all three modes.
- The speedometer reads the actual speed (0 / 25 / 50 km/h at 0 / 55 / 110 u/s, truck 37 at 82.5), normalizes per vehicle without rescaling on the meadow, reveals a fixed green→yellow→orange→muted-red bar, shows the reverse arrow, stays clear of every control and top-bar button on 360×640 to 2400×1080 in all modes and themes (bus Door included), and causes no HUD redraw while the speed changes.

### 5.6 Verification

- **Automated tests:**
  - `tests/view_ui_test.gd`: mode switcher popover routing/closing, live switch while holding Gas/Brake, Arrows ramp-in + slide-across + Horn, `TiltSteering` deterministic math checks (dead zone, clamping, EMA filtering, calibration clamping, landscape & reverse-landscape axis sign, NaN/zero sensor fallback to `"wheel"`), `GraphicsSettings` `[free_drive]` round-trip & corruption fallback (in temp dir).
  - `tests/play_roads_test.gd`: verify `FreeDrive` speed/reverse state stability across live mode switches.
  - Speedometer: conversion, per-vehicle normalization, meadow invariance, fixed gradient, reverse display, layout and zero-redraw checks in `tests/view_ui_test.gd`; scale/top-speed/ratio checks against real physics in `tests/play_roads_test.gd`.
  - Run `tests/run.ps1 -Suite view_ui,play_roads,world_store`.
- **Practical device check (Tab A7 & Moto G73):** Check that the speedometer is readable at arm's length and does not distract. Test all three modes in real play on both devices, including both landscape orientations (normal + flipped 180°), lap vs upright holding posture, tap-to-recalibrate, and live switching while driving.

---

## 6. Stage C – Bus & Truck Interaction

### 6.1 Root-cause analysis of current bus stop and truck gaps

Inspection of `free_drive.gd`, `station_helpers.gd`, `main.gd`, `road_traffic.gd`, and `road_car.gd` explains why manual bus passengers often fail to board today and why trucks lack warehouse interaction:

1. **Overly strict geometric stop box (`free_drive.gd:516-527`):**
   - `platform()` requires exact `drive_speed == 0.0 and car.speed == 0.0`, longitudinal error `|error.x| <= 32.0` (barely half a 58-unit bus length!), lateral error `|error.y| <= 16.0` (less than a road width), and heading error `<= 0.6 rad` (~34°). A preschooler stopping half a bus length early/late, slightly angled, or still creeping at 0.3 u/s gets no stop match.
2. **Rigid trip-wish gating (`station_helpers.gd:103, 268-281`; `main.gd:4110-4125`):**
   - `arrive_bus()` checks `_has_trip_business()` → `_trip_ready()`, which requires waiting figures to have a non-null `item.trip_to` pointing to *another* road-connected bus stop (`stops_connected`).
   - Consequently, passengers **never board** a manual bus when:
     - the child built only **one** bus stop in the world;
     - two stops sit on disconnected roads (even though a Free Drive bus can drive across the meadow between them!);
     - a figure on the platform recently arrived (`item.arrived == true`) or is standing slightly outside the shelter's `BOUNDS` (`bus_stop.gd:65`).
3. **High door-workflow friction (`free_drive.gd:246, 535`; `driving_hud.gd:433-441`):**
   - There is no in-world visual indicator of the stopping bay while approaching; the `DoorButton` gold border only turns on *after* reaching exact `0.0` speed.
   - Pressing Gas while doors are open is silently ignored (`free_drive.gd:246`), which looks like a frozen vehicle to a preschooler who forgot to close the doors first.
4. **Truck + warehouse blocked in Free Drive (`station_helpers.gd:519, 557`; `road_car.gd:142`):**
   - `FreeDrive` has no warehouse bay detection or action hook.
   - `StationHelpers._step_truck()` immediately terminates when `truck.stopped` is true (`if truck.stopped or truck.waiting_stop != warehouse: return false`), yet every Free Drive vehicle has `car.stopped = true` (`free_drive.gd:127`)!
   - `RoadCar.can_board()` returns `false` for Free Drive trucks (`road_car.gd:142`).

### 6.2 Scope

- Widen and improve manual bus arrival/stopping tolerance at `bus_stop` and `bus_terminal` with clear in-world and HUD visual cues.
- Simplify passenger boarding and alighting for manual buses while keeping automatic AI bus routing 100% compatible.
- Implement parallel manual flatbed-truck interaction with `warehouse` ramps (loading and unloading crates using the existing `StationHelpers.arrive_truck` slide mechanism and 3D `Cargo.slide_height_now()`).
- Keep all visit cancellations, Undo/Redo, autosaves, and AI traffic coexistence safe.

### 6.3 Technical approach

1. **Tolerant bus stop & terminal bay (`scripts/free_drive.gd:platform()`):**
   - Split geometry check into two queries:
     - `nearby_service_bay()` (approach radius ~160 map units) for live in-world cue display while moving.
     - `platform(allow_creeping := false)` for active boarding/stopping eligibility:
       - Longitudinal tolerance: `±60.0` map units (up from `±32.0`).
       - Lateral tolerance: `±34.0` map units (up from `±16.0`), preferring doors-side (`+Y` local) alignment.
       - Heading tolerance: `±0.95 rad` (~55°, up from `0.6 rad`) for `bus_stop` and `bus_terminal`. For `bus_stop`, if a child pulls up from the opposite direction closely alongside the shelter (`abs(angle_diff) > PI - 0.85` and within tighter `±48 × ±28`), still allow servicing (walking smoothly around to the door/seat) so the child is never confused by "wrong-way" silence.
       - Speed tolerance: when `allow_creeping` is true (on explicit Door tap), accept `absf(drive_speed) <= 18.0` and calmly snap `drive_speed = 0.0` before opening doors.
   - **Calm auto-close on Gas:** While `doors_open` is true and the child presses `gas_held`:
     - If no figure is currently mid-walk (`not world._helpers.bus_walking(car)`), automatically close the doors (`_close_doors()`) and let the bus roll forward naturally.
     - If a figure *is* mid-walk, mark `_close_when_boarded = true` and close + roll off automatically the moment the walker finishes boarding (typically < 1.2 s) — never stranding a walker and never feeling broken to the child.
     - Explicit `DoorButton` tap still toggles open/close directly as before.
2. **Simplified manual-bus passenger boarding (`scripts/station_helpers.gd`):**
   - Preserve AI bus behavior verbatim (`not train.free_drive`).
   - For a **manual bus (`train.free_drive == true`)**:
     - **Alighting:** Passengers aboard whose `trip_to == stop`, OR without a valid `trip_to` (joyriders) who did not board at this exact `stop` (`item.get_meta("boarded_stop", null) != stop`), alight calmly onto `free_spot(stop)`.
     - **Boarding:** First board any `_trip_ready` passenger (connected multi-stop world). If seats remain free, also allow standing figures on the platform (within `stop.platform_hit_test` or a modest +14 px margin around the shelter, not moving, not dragged, not in a `play_slot`, `helper_visit != visit.id`, and not just alighted) to board as calm manual passengers (`trip_to` kept if valid, otherwise `null` + transient `boarded_stop = stop`) even in a single-stop or disconnected-road world!
     - Keep `platform_position()` accurate during walks, call `world._request_save()` on each completed seat/platform transfer, and verify `_board()` completion distance (`< 56.0` to accommodate the wider bay).
3. **Flatbed truck & warehouse interaction (`free_drive.gd`, `station_helpers.gd`, `road_car.gd`, `main.gd`, `driving_hud.gd`):**
   - Add `FreeDrive.warehouse(allow_creeping := false) -> Node2D`:
     - Matches nearby `warehouse` features (bound `road >= 0`, or even road-adjacent if accessible) when `car.kind == RoadKind.TRUCK` and `support == null`.
     - Generous bay envelope relative to `warehouse.to_global(Vector2(0, -warehouse.SIDE))`: longitudinal `±64.0`, lateral `±38.0`, heading either direction along the ramp (`abs(angle_diff) <= 0.95` or `>= PI - 0.95` — open flatbed works equally well facing left or right!).
   - **Contextual Cargo button (`driving_hud.gd` + `main.gd:request_truck_cargo()`):**
     - Reuses the exact `door_rect` slot above `Brake` when `drive.car.kind == RoadKind.TRUCK` (never visible together with bus doors).
     - Icon: wooden crate with bi-directional ramp arrows (drawn statically on state change; gold border + gentle pulse when inside a warehouse bay with available crates or free ramp slots).
     - Tapping the Cargo button inside a warehouse bay (even while creeping ≤ 18 u/s → calm snap-stop to `0.0`) starts a manual truck visit via `StationHelpers.arrive_truck(car, wh, manual_action)`.
     - **Calm automatic start on full stop:** If the child drives into the warehouse bay and comes to a full stop (`drive_speed == 0.0`) for `0.45 s` without holding gas/brake (and hasn't already completed an exchange at this stop since arriving), automatically start the calm crate exchange — AND let the child tap the Cargo button again to reverse (load ↔ unload) or trigger manually at any time!
     - **Driving away cancels cleanly:** If the child presses Gas while a crate is mid-slide, cancel the slide cleanly via `cancel_bus_visit(car)` (renamed/shared as `cancel_vehicle_visit(car)` keeping alias) returning the mid-slide crate safely to its origin slot — zero lost crates and zero stuck holds!
   - **Extending `StationHelpers._step_truck()` and `arrive_truck()`:**
     - Accept `truck.free_drive` in `_step_truck()` (parallel to `_step()` for buses: while `truck.free_drive`, check `truck in world._cars and truck.waiting_stop == warehouse` instead of rejecting `truck.stopped`).
     - Protect active manual truck visits from being overwritten by an AI truck arriving at the same warehouse (mirroring `arrive_bus`'s `if is_instance_valid(visit.train) and visit.train.free_drive: return`).
     - Request autosave (`world._request_save()`) on each completed manual crate load/unload, and keep `platform_position()` returning the ramp origin until the crate lands on the truck bed (preserving save/Undo integrity).
     - Update `RoadCar.can_board()` so a stopped Free Drive truck at a warehouse also allows manual drag-drop of crates if the child taps/drags directly.
4. **Clear in-world & HUD visual feedback (2D & 3D, zero static rebuilds):**
   - Expose transient `FreeDrive.active_bay_feature` + `active_bay_ready: bool` (in range vs ready-to-serve) via lightweight `WorldState` live read (outside `signature()`).
   - **In 3D (`WorldView`):** One single reusable lightweight live `MeshInstance3D` ground pad (soft rounded frame/glow, `SHADOW_CASTING_SETTING_OFF`, `unshaded`, hidden whenever not in Free Drive or > 160 u from a matching stop/warehouse). Placed flat above the bay (`y = 0.03`), tinted warm amber when approaching and warm green-gold when inside the valid stopping box. **0 extra draw calls outside Free Drive; +1 draw call only when approaching a stop/warehouse in Free Drive; 0 rebuilds.**
   - **In 2D (`Main._draw()` overlay or feature overlay):** Matching subtle rounded bay highlight drawn only while Free Drive is active and approaching a matching stop/warehouse.
   - **HUD feedback (`DrivingHUD`):** Highlight the `DoorButton` / `CargoButton` gold rim as soon as the vehicle enters the valid bay (even while slowing down, not waiting for exact `0.0` speed) and play a gentle subtle pop/chime cue on completed boarding/crate transfer if appropriate.
   - **Four seasons check:** Verify bay highlight contrast against summer asphalt, autumn road, and bright winter snow in both 2D and 3D (plus evening/night dark appearance).

### 6.4 Dependencies

- Benefits from Stage A's low-speed crawl throttle (`MIN_THROTTLE_SHARE = 0.22`) for comfortable bay positioning.
- Independent of Stage B (works identically with Wheel, Arrows, or Tilt).

### 6.5 Risks and mitigations

| Risk | Mitigation |
|---|---|
| Relaxing bus boarding causes AI buses to pick up figures without destinations or break existing `play_roads` / `Story` simulations. | Gate all relaxed joyride boarding strictly on `train.free_drive == true`; AI path in `StationHelpers` remains bit-for-bit identical. |
| Mid-slide crate or mid-walk passenger gets lost or duplicated if the child drives off, exits Free Drive, or presses Undo. | Reuse `StationHelpers.reset_pending_visits()`, `platform_position()`, and synchronous `cancel_vehicle_visit()` on drive-off, takeover, handback, and Undo/Redo; verify with dedicated save + Undo parity tests. |
| Auto-closing doors on Gas surprises a child who accidentally brushes Gas while passengers are boarding. | Wait for `bus_walking(car)` to finish before closing doors, and require Gas to be held ≥ 0.15 s before triggering auto-close. |
| Auto-exchange on truck stop loops infinitely (load → unload → load). | Track `_warehouse_served_once` per bay visit (reset only after leaving the bay > 80 u); after automatic completion, further exchanges require an explicit Cargo button tap. |

### 6.6 Acceptance criteria

- Manual bus successfully detects and serves a `bus_stop` or `bus_terminal` across the widened envelope (`±60 × ±34`, `±55°`) and cleanly snaps to a stop from ≤ 18 u/s on Door tap.
- In a single-stop world or disconnected-road world, standing figures on a bus stop board a manual bus when doors open and alight when doors open at another stop.
- Pressing Gas with open doors smoothly closes doors (after active walkers finish) and drives off without trapping the bus.
- Manual flatbed truck stops at a warehouse, shows the glowing bay & Cargo button, smoothly slides crates between ramp and bed (both auto-on-stop and manual Cargo button), saves cleanly, cancels cleanly if driving off mid-slide, and never breaks AI trucks or train–warehouse transshipment.
- All existing `play_roads`, `play_traffic`, `Cargo`, and `Saving` tests remain green.

### 6.7 Verification

- **Automated tests:**
  - `tests/play_roads_test.gd`: extend `_drive_bus_doors` (wider envelope, creeping snap-stop, single-stop/disconnected joyride boarding, gas auto-close, walker wait) and `_drive_truck` (warehouse detection, auto-load/unload, manual Cargo toggle, drive-off mid-slide rollback, AI truck exclusion while manual visit active).
  - `tests/view_ui_test.gd`: extend `_free_drive_bus_controls` for contextual `CargoButton` visibility (truck only, never with bus doors) and approach highlight.
  - `tests/view_core_test.gd`: verify live 3D bay highlight causes 0 `geometry_builds` and is hidden outside Free Drive; 4-season render check of highlight readability (with `model_lod_enabled = true`).
  - `tests/world_store_test.gd`: save/reload + Undo/Redo mid-manual-truck-slide and mid-manual-bus-boarding parity.
  - Run `tests/run.ps1 -Profile Full` (touches shared `station_helpers.gd` and `road_car.gd`).
- **Practical device check (Tab A7 & Moto G73):** Drive a bus between two stops and a lone stop; drive a flatbed truck between a station-linked warehouse and another warehouse; verify visual readability in summer, winter, and evening.

---

## 7. Stage D – Interactive Driving Assistant

### 7.1 Distinction from "Choose the way"

`PLAN.md` (§Driving road vehicles #2) plans a separate feature, **Choose the way**, where an **AI-driven** vehicle stays bound to the road network and displays large junction arrows so the child can tap which exit the AI should take.

**Stage D (Interactive Driving Assistant)** is fundamentally different:
- The vehicle remains in **Free Drive** (unbound, directly driven by the child's Gas, Brake, and Steering).
- There are **no** tap-to-pick junction arrows and **no** autonomous driving without Gas.
- The assistant acts as a **gentle, overridable co-pilot** that helps a preschooler stay on roads, round curves smoothly, ease down for obstacles/signals/stops, and still veer freely into the meadow whenever they deliberately steer off-road.

### 7.2 Scope

- One-tap **Driving Assistant toggle** in the top Free Drive bar (saved under `[free_drive] assist_enabled`, default `false`).
- Pure helper module `scripts/free_drive_assist.gd` (`RefCounted`) invoked inside `FreeDrive.step()` when enabled.
- Five gentle, composable assist layers: road guidance, curve help, obstacle slowdown, bus stop / warehouse approach easing, and traffic-light / AI-traffic yielding.

### 7.3 Technical approach

1. **Authority & "Child Always Wins" blending contract (`scripts/free_drive_assist.gd`):**
   - **Never accelerates on its own:** Assist only outputs `(steer_nudge: float, speed_cap: float, cue_state: int)`. It never injects throttle when `gas_held` is false.
   - **Bounded steering authority:** `|steer_nudge| <= MAX_ASSIST_STEER` (`0.48` of full steering).
   - **Smooth child override:** Let `u = curved_steer(raw_steer_input)`.
     - If `u` opposes `steer_nudge` (opposite sign) or `absf(u) > 0.25`: attenuate `steer_nudge` by `1.0 - smoothstep(0.20, 0.55, absf(u))`. At ≥ 55% intentional steer input, the child has **100% steering authority**.
     - Combined steering is `clampf(u + steer_nudge * override_weight, -1.0, 1.0)`, rate-limited so the wheel/car never twitches.
   - **Deliberate off-road disengagement (hysteresis):**
     - Road guidance engages only while within `ENGAGE_BAND := RoadArt.WIDTH * 0.55` (~30 u) of a road centerline and heading within `40°` of road tangent.
     - It disengages smoothly once lateral error exceeds `DISENGAGE_BAND := RoadArt.WIDTH * 0.85` (~47 u) or heading diverges > `55°` (or the child holds strong outward steering for > 0.25 s).
     - Off-road, lane guidance outputs `0.0` (complete meadow freedom!), while the gentle static obstacle cushion remains active.
2. **Five assistant behaviors:**
   - **(1) Gentle road guidance & lane centering:**
     - Maintain a cached `hint_edge: int` / `hint_direction: int` updated incrementally each step (full nearby edge lookup only on session start, re-engagement, or edge exit — keeps per-frame cost O(1)).
     - Sample right-hand lane (`network.sample_lane(edge, direction, progress + look_ahead)`) with dynamic look-ahead `L = clampf(26.0 + 0.42 * absf(drive_speed), 26.0, 68.0)`.
     - Compute smooth pure-pursuit curvature → `lane_steer` with a small center dead-band (lateral error < 3 u and heading error < 3° → zero correction, eliminating weaving).
     - **Junction continuation (not "Choose the way"):** When approaching a node with `ports.size() > 2`, score outgoing edges by alignment with `car.rotation + raw_steer_input * 0.9` — holding straight smoothly follows the straightest exit, while tilting/turning slightly left or right naturally guides onto that branch!
   - **(2) Curve assistance:**
     - Sample tangent difference between `progress + 35` and `progress + 85` along the active/chosen continuation.
     - Feed gentle anticipatory steering into the bend and compute `curve_speed_cap = lerpf(MAX_FORWARD_SPEED, MAX_FORWARD_SPEED * 0.58, smoothstep(0.25, 1.15, bend_angle))` so tight bends stay comfortably controllable without skidding onto the grass.
   - **(3) Smooth obstacle slowdown:**
     - Probe 3 points along the vehicle's current predicted motion arc (`d = 26, 54, 84` map units scaled by speed share) against `FreeDriveObstacles.contact()` (including closed `crossings.gates` and bridge side rails/banks).
     - When an obstacle lies ahead along the arc, cap `speed_cap` smoothly proportional to clear distance (`0` near minimum buffer ~12 u), so the vehicle eases smoothly to a soft stop rather than slamming into trees/houses/gates. Steering clear of the obstacle restores `speed_cap` immediately.
   - **(4) Bus stop & warehouse approach easing:**
     - For a **bus** with a bound `bus_stop`/`bus_terminal` ahead along the active road (within `115 u`, matching side/heading, and `stop != _last_departed_stop`): gently ease `speed_cap` toward ~`42 u/s` and nudge lightly toward the bay lane edge so braking into the highlighted bay is effortless.
     - For a **truck** approaching a `warehouse` ahead (within `115 u`, `wh != _last_departed_wh`): same gentle approach speed ease (~`42 u/s`).
     - **Never traps the vehicle:** Once past the bay center (or after departing within 100 u cooldown, or when steering away), approach easing turns off cleanly.
   - **(5) Traffic lights, zebras & AI traffic interaction:**
     - **Traffic lights:** When on an edge approaching a signalized node (`world._roads.signal_nodes.has(node)`), query read-only `world._traffic.signal_aspect(node, arm)`. If `ASPECT_RED` (or `ASPECT_YELLOW` when still > 35 u from stop line) and distance to stop line is `10..95 u`, ease `speed_cap` smoothly to `0` right before the stop line; release smoothly on `ASPECT_GREEN`.
     - **Active pedestrian zebras:** If a walking figure is on/waiting at a zebra right ahead (`< 70 u`), apply the same gentle slowdown cushion.
     - **AI vehicles ahead:** Scan `world._cars` (skip self and detached cars; cheap loop over typically ≤ 25 vehicles) for any vehicle in a narrow forward cone (`distance < 95 u`, `|lateral| < 22 u`, heading within 60° or crossing intersection ahead). Ease `speed_cap` to match the leader's speed (or `0` behind a stopped car) so the child's vehicle naturally queues behind traffic instead of clipping through AI cars.
     - **Important architectural boundary:** AI traffic in `road_traffic.gd` continues to ignore the detached Free Drive vehicle (no risk of introducing AI road deadlocks or mutating patience rules). Only thin read-only query helpers are used.
3. **Calm HUD cue:**
   - Top-bar Assist toggle icon shows ON/OFF clearly. When Assist is actively cushioning (red light / obstacle / stop approach), show a subtle warm breathing highlight on the Assist icon ring (no flashing alarms, no text popups, no per-frame redraw — toggle a discrete `cue_state` enum `IDLE / LANE / YIELD`).

### 7.4 Dependencies

- Depends on Stage A (clean manual steering baseline) and Stage B (top utility bar slot & `[free_drive]` persistence in `GraphicsSettings`).
- Uses Stage C's stop/warehouse bay definitions if Stage C is already landed (gracefully handles bus stops alone if tested independently).

### 7.5 Risks and mitigations

| Risk | Mitigation |
|---|---|
| Lane-keeping fights the child when they try to turn off onto the meadow or into a driveway. | Enforce hard cap `MAX_ASSIST_STEER <= 0.48`, fast override fade (`0.20..0.55`), and lateral/heading disengagement hysteresis. Verify with automated "deliberate off-road escape" tests. |
| Weaving/oscillation on straight roads or jitter at 2-port road seams. | Use dynamic speed-scaled look-ahead (`≥ 26 u`), small center dead-band, and slew-rate limiter on `steer_nudge`. |
| Stopping at a red light feels like a "broken gas pedal" if the child doesn't notice the traffic light. | Keep Assist opt-in (default OFF) and show a gentle amber/green cue on the Assist icon when yielding to a signal; turning Assist OFF or steering slightly off-road immediately resumes full manual freedom. |
| Extra per-frame queries push A7 frame time over 40 ms. | Cache active edge index (`O(1)` continuation), cap obstacle probes to 3 points, and measure CPU time in PC + A7 benchmark (target ≤ 0.3 ms on A7). |

### 7.6 Acceptance criteria

- With Assist ON and Gas held (zero manual steer), a car follows a curved road loop cleanly without sliding off-road and trims speed in sharp hairpins.
- Applying deliberate manual steer (`steer_input >= 0.6`) cleanly leaves the road onto the meadow without resistance or snap-back.
- With Assist ON, the driven vehicle smoothly slows to a stop before a static obstacle, a closed railway gate, a stopped AI car ahead, or a red traffic light, and resumes smoothly once clear / green.
- With Assist OFF, driving physics are 100% identical to pre-Stage-D behavior (zero side effects).
- Assist toggles live mid-drive without ending Free Drive or dropping pedal inputs; preference persists in `[free_drive]`.

### 7.7 Verification

- **Automated tests:**
  - `tests/play_roads_test.gd`: new `_free_drive_assist_checks()` group covering: straight & curved road following, sharp bend speed trim, deliberate off-road exit & hysteresis, obstacle/gate slowdown, red→green traffic light stop & resume, AI vehicle forward yielding, bus stop/warehouse approach easing, zero effect when OFF, zero ghost acceleration without Gas.
  - `tests/view_ui_test.gd`: Assist top-bar toggle touch routing, state persistence in `GraphicsSettings`, no overlap with Steering Mode popover or Environment button.
  - Run `tests/run.ps1 -Profile Full`.
- **Practical device check (Tab A7 & Moto G73):** Drive on a busy village layout with curves, traffic lights, bridges, bus stops, and AI traffic; confirm Assist feels helpful rather than bossy, and run `experiment-3d-android.ps1 -KeepInstalled` benchmark verifying A7 P95 ≤ 40 ms and G73 P95 ≤ 33.3 ms.

---

## 8. Stage E – Driving Feedback & Vehicle Feel

### 8.1 Scope

Enhance the tactile, visual, and auditory joy of driving while strictly protecting Galaxy Tab A7 and Moto G73 frame budgets:
1. **Visual front wheel steering** (2D and 3D, LOD-aware).
2. **Speed- and acceleration-reactive calm toy engine sound** (distinct per car / bus / truck).
3. **Surface detection with audio & subtle visual response** (asphalt, forest dirt, meadow, field, bridge deck, railway crossing, winter snow).
4. **Gentle vehicle suspension & body feel** (acceleration squat, brake dive, turn roll, terrain micro-bob — without seasick camera motion).
5. **Calm zero-clutter interactive touches** (distinct friendly horns per vehicle type, automatic subtle turn blinkers reusing existing lamps, soft truck reverse chime).

### 8.2 Technical approach

#### 8.2.1 Live feel state (`road_car.gd` → `world_state.gd` `VehiclePose`)
Add lightweight transient fields on `RoadCar` (never saved in `world.json`, never in `HistoryState`, never in `WorldView.signature()`):
- `steer_visual: float` (smoothed front-wheel angle in radians, max ±0.44 rad / ~25°).
- `susp_pitch: float`, `susp_roll: float`, `susp_bounce: float` (small live suspension offsets, updated only while `free_drive` is true, zeroed smoothly on exit).
- `surface_kind: StringName` (`&"asphalt"`, `&"forest"`, `&"meadow"`, `&"field"`, `&"bridge"`, `&"crossing"`, `&"snow"`).
Mirror `steer_visual`, `susp_pitch`, `susp_roll`, `susp_bounce`, and `surface_kind` onto `WorldState.VehiclePose` (only non-default for the 1 actively driven vehicle; `WorldView._pose_keys` checks them so idle/AI vehicles keep the zero-cost skip path).

#### 8.2.2 Visual wheel steering (2D & 3D, strict draw-call budget)
- **2D (`road_car.gd`, `road_car_art.gd`, `bus_art.gd`):**
  - Keep `VehicleAtlas` caching completely untouched for all AI and parked vehicles.
  - For the **single actively driven vehicle only**, quantize `steer_visual` to ~3° steps (avoiding redundant redraws on micro-jitter) and draw the two front tyres rotated at their exact axle offsets (`x = +10` car, `+19` truck, `+20` bus) over/in place of the front wheels when `free_drive` is active.
- **3D (`model_lod.gd`, `road_vehicle_models.gd`, `actors.gd`, `world_view.gd`):**
  - **Reuse the exact proven `set_bus_doors()` lazy-swap pattern (`model_lod.gd:383-420`):**
    - All AI vehicles, parked vehicles, and LOD 2 vehicles stay **1 packed draw call** with zero wheel child nodes.
    - Only the **single actively driven Free Drive vehicle at LOD 0–1** lazily swaps its body mesh to a `"no_front_wheels"` template and attaches **2 lightweight front-wheel pivot `MeshInstance3D` nodes** (left & right, sharing 1 cached wheel mesh, `SHADOW_CASTING_SETTING_OFF` or matching body, `layers` matching cab visibility). On Free Drive end, restore the plain 1-mesh body and hide/detach the wheel pivots!
    - **Net world draw-call impact: +2 draw calls total while driving in 3D; 0 draw calls outside Free Drive.**
  - **Bus & Truck (`road_vehicle_models.gd`):** Procedural builder already constructs each wheel via `_wheel(parent, x, side)`. Add an optional `skip_front_wheels: bool` parameter and a `build_front_wheel(parent, lod)` builder (reusing the exact tyre cylinder + lathe shoulder + cream hubcap geometry, keeping winter roof snow intact in the body cache key `[kind + "_steer", color, lod, winter]`).
  - **Car (`assets/models/painted/car-lod0.res`, `car-lod1.res` + fallback `actors.gd`):**
    - Fallback non-LOD car (`actors.gd:39-42`) builds 4 cylinder wheels procedurally — trivial to separate.
    - **Pre-implementation check for baked LOD car:** Inspect `car-lod0.res` and `car-lod1.res` triangle/vertex bounds before coding Stage E. If front-wheel triangles sit cleanly inside the front wheel AABBs (no shared triangles bridging tyre and fender), split them deterministically at template cache time in `ModelLOD` (just like `person_rig.gd` splits rigid character limbs — zero asset-pipeline churn!). If triangles bridge fender and tyre, split the front wheels cleanly in the car model source and re-import with `Godot --headless --path . --import` (committing `.res`/`.import` metadata).
  - Rotate both front wheel pivots around local `Y` by `-steer_visual` (matching 3D heading sign `+X` front, `+Z` right → verify sign visually in 3D render!) and optionally spin around local `Z` by travel distance (`wheel_spin`).

#### 8.2.3 Calm engine sound & surface audio (`scripts/free_drive_audio.gd`)
- Owned by `Main` (or `FreeDrive` controller), active only while `free_drive.active` and `not simulation_paused` and app is in foreground.
- **Zero per-frame PCM synthesis (no `AudioStreamGenerator`):** Follow `Soundscape.make_bells()` (`soundscape.gd:556`) by synthesizing tiny seamless mono looping `AudioStreamWAV` buffers **once on first Free Drive entry** (22050 Hz, 16-bit, ~0.6–0.8 s loop, < 40 KB each, cached statically) — OR loading small curated `.wav` loops under `sounds/effects/`.
  - **Engine voice (1 `AudioStreamPlayer` on bus `&"SFX"`):** Warm, mellow filtered harmonics (friendly wooden-toy hum: light warm purr for **car**, deeper gentle hum for **bus**, slightly lower steady rumble for **truck**).
    - `pitch_scale` smoothly tracks `0.78 + 0.55 * speed_share + 0.14 * accel_norm` (EMA-smoothed to prevent clicks).
    - `volume_db` smoothly fades from near-silent idle (`-32 dB`, fading to muted after 2.5 s parked) up to calm cruise (`-16 dB`), always sitting softly beneath background music and SFX horns.
  - **Surface voice (1 `AudioStreamPlayer` on bus `&"SFX"`):** Quiet speed-scaled texture bed (barely audible soft tire roll on asphalt, gentle grass rustle on meadow/field, soft gravel crunch on forest track, hushed powdery crunch in winter snow). Silent when `abs(drive_speed) < 4.0`.
  - **Discrete calm one-shots (1 shared `AudioStreamPlayer` on `&"SFX"`):** Soft wooden bridge-plank thump when entering/exiting a bridge deck, and gentle double rail-clack (`ba-dum`) when crossing `crossing_rails`.
  - **Distinct horns & truck reverse chime:** Keep `car-horn.wav` for cars, synthesize/provide a warm deeper two-tone friendly toot for buses and a mellow cheerful low toot for trucks; add a quiet, slow, friendly reverse chime (~0.7 s interval, −20 dB) when a flatbed truck is reversing (`drive_speed < -2.0`).

#### 8.2.4 Surface detection & low-cost visual surface puffs
- **Surface detection (`FreeDrive._update_surface()`):**
  - Priority order (using already-existing spatial structures, zero new grids!):
    1. `support != null` → `&"bridge"`
    2. overlapping `obstacles.crossing_rails` → `&"crossing"`
    3. `world._roads.forest_index` (`ForestTerrain.Index.rough_at(car.position)`) → `&"forest"` (also apply gentle forest-track speed factor `~0.68` or preserve calm feel!)
    4. `_on_asphalt` → `&"asphalt"`
    5. Off-road landscape cell (`world._landscape.cells.get(cell, "meadow")`): `"field"` → `&"field"`, else `&"meadow"`; in `"winter"`, map off-road meadow/field/forest-track surface audio/visuals to `&"snow"`.
- **Visual surface puffs (`WorldView`):**
  - **NO heavy alpha particles or high-overdraw particle shaders** (Galaxy Tab A7 is fill-rate bound!).
  - Instead, allocate **one tiny pooled `MultiMeshInstance3D`** (max **8** tiny low-poly opaque icosahedron/octahedron puffs, `SHADOW_CASTING_SETTING_OFF`, shared vertex-colored matte material):
    - Completely hidden (`visible = false`, 0 draw calls) outside Free Drive, when stopped, or on dry asphalt/bridges!
    - When moving (`abs(drive_speed) > 22.0`) on **forest dirt**, **meadow/field**, or **winter snow**, spawn tiny soft shrinking puffs behind the rear tyres (warm tan dust on dirt, pale sage/dust on meadow, crisp white snow puffs in winter).
    - Update only the ≤ 8 instance transforms in GDScript (< 15 µs/frame, **+1 draw call max**, zero heap allocations).

#### 8.2.5 Gentle vehicle suspension & camera comfort
- **Spring-damper model (`FreeDrive`):**
  - Longitudinal acceleration `a_long = (drive_speed - prev_speed) / delta` drives target pitch (`squat` up to `+2.2°` on launch, `dive` down to `-3.2°` on hard brake).
  - Lateral centripetal proxy `drive_speed * steer_visual` drives target outward roll (up to `±2.5°` car, `±3.8°` bus/truck).
  - Surface micro-bob: subtle low-amplitude vertical wave on `&"meadow"` / `&"field"` (and small damped impulse on `&"crossing"` rail hit), compositing cleanly with `ForestRoad.shake()` on forest tracks and `Infrastructure.pose_frame()` on bridges.
- **3D application (`WorldView.sync()`):** Apply local pitch, roll, and vertical bounce to the driven vehicle's `Node3D` transform — **0 extra draw calls**.
- **Anti-seasickness camera invariant (`ViewMode._update_camera()`):** Anchor the Chase and Cab cameras to the **base `pose_frame(vehicle)`** (without suspension roll/bounce, or with ≤ 15% heavily damped pitch), so in Chase view the child clearly sees the toy car lean and bounce playfully while the camera horizon stays rock-steady and comfortable!

#### 8.2.6 Automatic calm turn blinkers (zero new HUD buttons)
- In `RoadCar.blinker_lit()` (`road_car.gd:336`): when `free_drive` is active, light the corresponding blinker (`-1` left / `+1` right) softly when `absf(steer_visual) >= 0.28` (or when Stage D Assist is signaling a junction turn) while moving forward. Reuses the already-built `Actors.road_lamps()` (3D) and `RoadCarArt.draw_blinker()` (2D) — **0 extra draw calls and 0 extra HUD buttons**.

### 8.3 Seasons and LOD checklist (per `AGENTS.md` & `docs/dev/release-and-hygiene.md`)

| Visual element | Winter | Spring | Summer | Autumn | 3D LOD 0 / 1 / 2 |
|---|---|---|---|---|---|
| 3D Steerable front wheels (Car / Bus / Truck) | Bus & truck retain winter roof snow on wheel-detached body; car matches seasonal lighting | Full palette | Full palette | Full palette | Active at LOD 0–1 (driven vehicle only); LOD 2 stays single-mesh 1 draw call |
| 2D Steerable front wheels | Matches seasonal 2D vehicle art (including winter snow on truck cab) | Same | Same | Same | N/A (2D) |
| Surface puffs (`MultiMeshInstance3D`) | Crisp white snow puffs on snow-covered ground/tracks | Soft meadow/dirt puffs | Soft meadow/dirt puffs | Warm autumn dirt/leaf-tinted puffs | Only rendered near the driven vehicle; hidden > LOD 1 / off asphalt |
| Stage C bay highlight | High-contrast warm gold/mint visible on snow | Visible on asphalt/grass | Visible | Visible | Live overlay, 0 rebuilds |

Verify all four seasons in both 2D and 3D with real renders (`view.model_lod_enabled = true`) before Stage E sign-off.

### 8.4 Dependencies

- Benefits from Stage A (smooth steering & throttle curves).
- Independent of Stages B–D (integrates cleanly with Stage D blinkers if present).

### 8.5 Risks and mitigations

| Risk | Mitigation |
|---|---|
| Baked `car-lod0/1.res` geometry shares vertices/triangles between tyres and body, preventing clean runtime splitting. | Mandatory pre-implementation geometry inspection of `car-lod0/1.res`. If runtime split is unclean, prepare a clean split in the car model source and commit `.res`/`.import` via `--import`. |
| Engine/surface looping audio clicks, drones irritatingly, or leaks after pause/background/exit. | Smooth EMA pitch/volume ramping, low calm target dB (`-16` to `-32 dB`), idle fade-out after 2.5 s stopped, and deterministic lifecycle tests for pause, minimize, exit, and zero SFX volume. |
| Suspension tilt makes Cab view uncomfortable or clips wheels into road/bridge deck. | Keep camera on un-bounced chassis frame; clamp roll ≤ 3.8°, pitch ≤ 3.2°, and bias pivot around axle height (`y = 0.13`) so tyres stay planted. |
| Combined Stage E draw calls (+2 front wheels +1 puff MultiMesh) nudge Galaxy Tab A7 or Moto G73 over P95 limits. | All extra visuals exist **exclusively** on the 1 driven vehicle (0 fleet impact); puffs are disabled on dry asphalt; mandatory paired A/B/B/A device benchmark on Tab A7 and Moto G73 before merge. |

### 8.6 Acceptance criteria

- Front wheels visibly turn left/right proportionally to steering in both 2D and 3D (car, bus, truck, LOD 0–1), revert cleanly to 1-mesh template on Free Drive exit, and stay single-mesh for all AI vehicles.
- Calm engine hum responds smoothly to speed and acceleration without clicks, mutes on pause/background/exit, and respects the SFX volume bus.
- All surfaces (`asphalt`, `forest`, `meadow`, `field`, `bridge`, `crossing`, `snow`) are detected accurately with matching subtle audio and (off-asphalt) pooled visual puffs.
- Vehicle visibly squats on acceleration, dives on braking, and leans gently in turns while the 3D camera stays steady and comfortable.
- 4-season 2D & 3D renders (`model_lod_enabled = true`) show no missing snow roofs, wheel gaps, or visual regressions.
- Galaxy Tab A7 P95 ≤ **40 ms** and Moto G73 P95 ≤ **33.3 ms** in active Free Drive + real traffic benchmarks.

### 8.7 Verification

- **Automated tests:**
  - `tests/view_core_test.gd` & `tests/view_models_test.gd`: 3D steerable wheel swap/restore on car, bus, truck (LOD 0/1/2 + winter snow roof preservation), draw-call count check (AI fleet unchanged), zero `geometry_builds` during driving/turning/surface change, pooled puff visibility/budget (≤ 8 instances, hidden on asphalt and outside Free Drive).
  - `tests/play_roads_test.gd`: surface classification (`bridge`, `crossing`, `forest`, `asphalt`, `meadow`, `field`, `snow`), suspension spring stability (bounded, returns to 0 at rest), automatic Free Drive blinker sign, audio controller lifecycle (start/pause/resume/stop/mute without errors in headless).
  - `tests/view_ui_test.gd`: camera horizon stability check under suspension pitch/roll.
  - Visual check: 4-season 2D + 3D renders (car, bus, truck turning wheels + winter snow puffs) with `model_lod_enabled = true` (non-headless render per `docs/dev/testing.md`), presented to user for look approval per `work/ai-workflow.md` §2 point 4.
  - Run `tests/run.ps1 -Profile Full`.

---

## 9. Governance, Delegation, and Verification Plan

### 9.1 Delegation and review workflow (per `AGENTS.md` & `work/ai-workflow.md`)

- **Lead:** Gemini 4 Neon Medium/High — owns stage scoping, HUD layout approval, base-revision verification (`git fetch` + `origin/main` SHA), worker briefs, diff & test verification, and concise Czech summaries to the user.
- **Worker:** Muse Ember 1.1 Max (in isolated `worktree: true`, one branch = one writer; brief begins with instruction to read `AGENTS.md` and required `work/ai-workflow.md` sections because Muse does not auto-load `AGENTS.md`).
- **Primary independent reviewer:** GPT-6.2 Sol Medium (`readOnly: true` thread with clean context, diff against `merge-base`, risks, and tests) for **every** production stage A–E. Confirmed serious findings are fixed by the worker and re-reviewed before handoff.
- **Mandatory delegation:** Stages C, D, and E touch shared simulation/state/models (`station_helpers.gd`, `road_car.gd`, `world_state.gd`, `road_traffic.gd` queries, `model_lod.gd`) and **must always be delegated**. Stages A and B also follow the default worker lineup.
- **User consent gates:**
  1. Approval of this concept plan before implementing Stage A.
  2. Visual approval by the user on HUD mockups/renders (Stage B popover/arrows/tilt bar, Stage C bay highlight, Stage E 4-season wheel & puff renders).
  3. Explicit user consent before any merge into `main`, version bump, tag, or release.

### 9.2 Automated regression test matrix

No new top-level test suites are created; all new checks extend existing thematic suites (`AGENTS.md` §Verification) and keep `persistence_enabled = false` (isolated temp paths for `GraphicsSettings` / `WorldStore` tests; `user://world.json` is never touched):

| Stage | Targeted run during development | Required pre-handoff run |
|---|---|---|
| **A** | `tests/run.ps1 -Suite view_ui,play_roads` | `tests/run.ps1 -Profile UI` + `-Suite play_roads` |
| **B** | `tests/run.ps1 -Suite view_ui,play_roads,world_store` | `tests/run.ps1 -Profile UI` + `-Suite play_roads,world_store` |
| **C** | `tests/run.ps1 -Suite play_roads,view_ui,view_core,world_store` | `tests/run.ps1 -Profile Full` |
| **D** | `tests/run.ps1 -Suite play_roads,view_ui` | `tests/run.ps1 -Profile Full` |
| **E** | `tests/run.ps1 -Suite view_models,view_core,view_ui,play_roads` | `tests/run.ps1 -Profile Full` + 4-season visual renders |

After adding any new `.gd` file (`tilt_steering.gd`, `free_drive_assist.gd`, `free_drive_audio.gd`) or audio/model asset, always run `Godot --headless --path . --import`, inspect `git status`, and commit generated `.uid` / `.import` files.

### 9.3 Practical verification and Android performance protocol

Every stage is independently playable and verified on both target Android devices before advancing:

- **Galaxy Tab A7** (main target tablet, Family Link): whole-frame **P95 ≤ 40 ms** (≥ 25 FPS).
- **Moto G73 5G** (phone, PowerVR BXM-8-256, over Tailscale using SDK `adb.exe`): whole-frame **P95 ≤ 33.3 ms** (≥ 30 FPS).

Measurement rules (per `AGENTS.md` & `docs/dev/android-perf.md`):
1. Always pass **`-KeepInstalled`** and **`-Device <id>`** to `tools/experiment-3d-android.ps1`; keep `cz.vlacky.hra.benchmark` installed and Family Link notifications enabled.
2. Measure **real-time whole frames** (never report fixed 1/60 s diagnostic steps as smoothness), report mean, P50, P95, P99, max, and outliers separately across time windows, and compare paired A/B against the previous revision (especially mandatory for **Stage D** and **Stage E**).
3. Explicitly drive vehicles and verify non-zero travel distance in every measured run. Extend the Free Drive Android benchmark scenario (tracking `PLAN.md` item 1 under Driving road vehicles) to include an **active Free Drive session** (car, bus, and loaded truck driving with HUD active, Assist ON for Stage D, and Stage E wheels/puffs/audio active) alongside AI traffic!
4. Preserve raw benchmark JSON + provenance into `work/benchmarks/` via `tools/preserve-measurement.ps1` and link in `work/INDEX.md`.

**Preschool playtest checklist (Tab A7 & Moto G73):**
- **Stage A:** Two-handed & clumsy-thumb steering across all wheel quadrants; mid-turn re-gripping; creeping slowly along a road; horn tapping; zero accidental exits.
- **Stage B:** Switching Wheel ↔ Arrows ↔ Tilt live mid-drive; playing Arrows with thumb slide; holding tablet upright vs on lap in Tilt; flipping tablet 180° landscape; tapping tilt bar to recalibrate; checking clutter-free screen on Moto G73 portrait/landscape safe areas.
- **Stage C:** Pulling a bus into a stop/terminal from casual angles; watching passengers board in both 1-stop and multi-stop worlds; pressing Gas with doors open; pulling a truck beside a warehouse to load & unload crates; driving off mid-slide.
- **Stage D:** Toggling Assist ON/OFF mid-drive; cruising curved village roads hands-light; deliberately steering onto the meadow (no fighting!); observing calm stops at red lights, behind AI cars, and smooth easing into bus stops/warehouses.
- **Stage E:** Watching front wheels turn in Chase view; listening to calm engine hum & surface transitions alongside music (check volume balance!); feeling gentle lean & squat without Cab seasickness; checking winter snow puffs and 4-season visuals.

### 9.4 Documentation updates per completed stage

- **`ARCHITECTURE.md`:** Update §Free Drive whenever a new module (`tilt_steering.gd`, `free_drive_assist.gd`, `free_drive_audio.gd`), `VehiclePose` field, or `StationHelpers` contract lands (in the same commit).
- **`docs/hrani.md` & `docs/how-to-play.md`:** Update player controls (new steering modes, bus/truck stops, Driving Assistant) in Czech and English in the same change.
- **`CHANGELOG.md`:** Record player-visible improvements under `## [Nevydáno]` in Czech from the player's perspective.
- **`PLAN.md`:** Remove completed stages from the Free Drive II checklist as they land in `main`.
