# Shared world state

Applies to `scripts/world_state.gd` and to the save format of `scripts/world_store.gd` (**`VERSION := 40`**). Overall map: [ARCHITECTURE.md](../ARCHITECTURE.md). Known deviations and the fix plan: [maintenance-audit.md](maintenance-audit.md) (sections 3–4).

## Permanent contract

- `Main.world_state` is one `WorldState` instance for one open railway layout. It is not a global singleton or a special model for 2D, 3D or the benchmark.
- **Ownership:** `WorldState` owns the collections (tracks, trains, stations, items, buildings, switches, road vehicles, boats, loose wagons), the content of roads, streams, lakes and landscape, the shared environment and the pause. Rendering caches and spatial indexes in nodes are derived and are not the source of truth.
- **Reading:** the 3D `WorldView` reads geometry and entities via DTOs (`RefCounted` without references to scene nodes; returned curves and collections are copies, and changing them must not change the game) and the environment state directly from `WorldState`; the UI/camera controller `view_mode.gd` additionally reads parts of `Main`.
- **Control:** views change the game only through coordinator commands, never by writing to the records (see below).
- **Notifications:** `notify_edited()` increments `revision` and emits `edited(revision)` after a completed edit, load, or Undo/Redo. A view may coalesce multiple notifications. Normal driving does not trigger notifications.
- **IDs:** records have IDs that are stable for the life of the entity, including across Undo/Redo. After loading, new IDs are created; JSON links between objects do not change. The display must defer old IDs when the scene is replaced or a load happens.
- **Camera and controls** belong to a specific view. Turning them off must not hide simulation entities or stop the shared simulation.
- **One instance** of `WorldState` remains when resetting or loading into an empty world, so that the signal connections are not broken.

## Read API (`scripts/world_state.gd`)

| Method | Result |
|---|---|
| `read_geometry()` | Copies of curves and transforms of tracks, roads, water, landscape, buildings, stations and switches. Call on entry or after an edit |
| `read_trains()`, `read_train(id)` | Train sets, driving state, direction and positions of each car, including the locomotive |
| `read_vehicles()` | Positions, rotations, colors and kinds of train cars, loose wagons, cars and buses; for road vehicles also the index and distance on the road, for trains the track ID and distance along it |
| `read_payloads()` | Positions and kinds of cargo and passengers, including the ID of the car or bus carrying them |
| `read_boats()` | Positions and state of boats |
| `read_crossings()` | Current state of the barriers at both manual and derived crossings |
| `read_heading_ahead(id, seconds)` | Heading of a road vehicle after the given driving time; `NAN` for rail vehicles and unknown IDs. Does not change the simulation |
| `read_switches()` | Position, selected branch and direction of switches |
| `scan_live_features()` | `FeatureScan` with barriers, depots, playgrounds and gardens in one pass |
| `read_depots()`, `read_chimneys()`, `read_locomotives()`, `read_playgrounds()`, `read_gardens()` | Selected items for the 3D view: depots, occupied houses (keys), locomotives with direction and speed, swings and carousels, garden growth |

The variants `read_trains_run()`, `read_vehicles_run()`, `read_payloads_run()` and `read_switches_run()` return the same data without the measurement probe `Probe` wrapper; `read_*()` wraps them.

## Control

The view changes the game via commands in `Main` (`scripts/main.gd`, facade `request_*`):

- `request_train_action(id, action)`: honk (`"honk"`) or reverse direction (`"reverse"`).
- `request_switch_toggle(id)`: toggles an available switch with a lock check and Undo/Redo (`Zpět/Znovu`) support.
- `request_road_vehicle_action(id, action)`: honk, dispatch and manual stop of a car or bus.
- An invalid ID, unknown action or an unfinished other gesture returns `false`. Pause is handled by `set_simulation_paused()`.

Storage: `WorldStore.restore(world, data)` loads the world via `Main` (`main.gd:613`). DTOs and derived caches (bridges, crossings, `rail_bridges`) are not written to JSON.

## Implementation status and known deviations

This section changes with the audit; the permanent contract above does not change without updating [ARCHITECTURE.md](../ARCHITECTURE.md).

- An earlier text of this file stated the JSON format version 22. The current one is **40**.
- `world_state.gd` (header “No renderer or JSON IO”) indirectly preloads the renderer: `world_state.gd` → `boat.gd` → `view3d/world_view.gd` because of the constant `View.SCALE` (audit A1, cycle).
- `WorldState` does not yet handle all reads: 46 files still read `world._*` directly from `Main` (audit A2).
- `roads`, `streams`, `walkways` and `landscape` are created by the default `WorldState.new()`, which `Main` overwrites in `_ready()` (`scripts/main.gd:433–448`). Consistency is guarded only by convention, not by code (audit A9).
- `tools/upload_probe.gd` has been fully isolated from `user://` and `res://` since Maintenance II-A (A12) (its own temporary folder for `upload.cfg`, `upload_queue` and `legacy_upload.json`).
