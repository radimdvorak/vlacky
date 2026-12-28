# Choose the Way I – picking the exit of a vehicle that drives itself

Status: implemented and reviewed on `feature/choose-the-way`; the fan layout was chosen by the user on 2026-12-27; measured on Galaxy Tab A7 and Moto G73; open: trying it with the child. Base: `origin/main` `d9d61856` (Maintenance IX already merged).
The breathing intention, the later appearance and the gap between junctions (approved by the user) were added on top of `bd854b18`; they are reviewed, but not yet tried with the child or measured on devices (section 8).
Related: [PLAN.md](../PLAN.md#driving-road-vehicles), [ARCHITECTURE.md](../ARCHITECTURE.md), [Free Drive II](free-drive-ii.md).

## 1. What and why

While the child follows an AI car, bus or truck in 3D (cab or chase), large arrows appear before a junction.
The arrow of the exit the vehicle means to take gently breathes. A tap picks the exit; the vehicle still steers, brakes
and gives way by itself. Without a tap it drives exactly as before. No points, no timer, no countdown, no "wrong"
answer, no new mode and no new setting.

Not in scope: route planning, more than one junction ahead, trains, boats, the 2D map, saving the choice.

## 2. Traffic rules

One transient wish per vehicle, `RoadCar.way`: `{}` or `{"node", "from", "exit"}`.

- `from` is the incoming lane key at that junction (`edge * 2 + (1 if direction > 0 else 0)`).
- `exit` is the key `_plan` already stores in `plan.exit` (`port.edge * 2 + (1 if port.direction < 0 else 0)`).
- Never saved, not in Undo, not in the 3D rebuild signature. `WorldStore.VERSION` stays 45.

Three places decide or predict an exit today and must agree on the wish, through one shared helper:

| Place | Today | With a wish for this node and lane |
|---|---|---|
| `_plan` without `exit_index`/`forced_port` | seeded draw from `car.choice` | the wished port |
| `_exit_arm` before a plan exists (priority, left turns, blinker) | the same draw | the wished port |
| `_free_exit` (retries every second of standing) | first clear exit | only the wished port, **except** when the vehicle stands on a level crossing: then any exit, as today |

Everything else is untouched: lights, signs, STOP, right of way, reservations, gates, `_turn_blocked`,
`_maneuver_clear` and the patience rule all run on the resulting plan. A blocked wished exit therefore means waiting.
`car.choice` still advances at every turn, so the draw sequence of a vehicle without a wish is bit-identical.

**Which junction.** The next node offering at least two exits by `_exit_ports` (so no dead-end stubs too short for the
body). Nodes with a single exit are passed through, up to the look-ahead. Look-ahead is about 4 s (`WAY_SECONDS`) at
the vehicle's own cruising speed, so a fast vehicle is asked earlier. During a turn the finished junction stays reported as locked for the
first half, then the next one may appear, so short links between junctions still give notice.

**Changing the mind.** Allowed until the turn starts or the vehicle can no longer stop before the line
(`speed² / (2 · ACCEL) > distance`; a vehicle standing in place can always still change). When the exit of the junction
right ahead really changes, the vehicle gives back what was granted for the old one: its plan, the junction reservation
if it holds it itself (never another vehicle's), a side-road winner's protection and a patience trial. Right of way,
lights and every gate are then judged again for the new turn. The time it has already given way or stood at a STOP stays.

**Intention.** The exit the vehicle leaves by as things stand: at the junction right ahead what `_exit_arm` answers (the
plan made for this node, else the wish, else the seeded draw); at a junction behind nodes with a single way on, the wish,
else the draw `_plan` will make there. `car.choice` moves on at the start of every turn, single-exit nodes included, so the
forecast advances it once per node still to be passed (`_next_choice`) and draws over `_exit_ports` in its own order
(`_drawn_port`, shared with `_plan` and `_exit_arm`). Reading the offer changes one thing only: `way_ahead` drops a wish
whose exit is no longer on offer at its junction.

A waiting vehicle may already be committed (by `_free_exit`) into a stub that is not on offer, at a node with a single
way on before the junction. `way_ahead` then answers `{}`; the wish is kept, since `_way_still_ahead` still sees that
junction as the next one.

**When the wish ends:** the turn at its node finished (or a crossing forced another exit); the network was adopted again
(edge and node ids are renumbered); the vehicle turned round, was picked up, parked, restored by Undo or taken over by
Free Drive. `bind_car` drops any wish whose junction is no longer the one ahead.

**Cost.** Vehicles without a wish pay one `is_empty()` test where an exit is drawn. `way_ahead` runs for the followed
vehicle only, and its geometry is memoised by lane and `network.serial` (and forgotten when a bus terminal is removed).

## 3. Contract between traffic and view

`RoadTraffic`:

- `way_ahead(car) -> Dictionary`: `{}` when there is nothing to offer, otherwise
  `{"node": int, "from": int, "distance": float, "seconds": float, "locked": bool, "chosen": int, "intended": int,
  "exits": [{"exit": int, "angle": float}, …]}`.
  `seconds` is `distance` at the vehicle's own cruising pace. `chosen` is an exit key or -1. `intended` is the offered exit
  the vehicle will leave by (section 2), or -1 if it cannot be told (for example a plan into a short stub that is not
  offered). `angle` is radians from the direction of travel, negative left, positive right, 0 straight
  on. `exits` run from left to right and always have two or more entries.
- `choose_way(car, node, from, exit) -> bool`: false (and no change) unless the node, the approach `from` and the exit
  are on offer and not locked. `from` keeps an arrow of one approach from choosing on another approach of the same node.
  Repeating the wish the vehicle holds, before its turn, answers true and changes nothing: an exit it has meanwhile
  planned to get off the rails stays planned.

`Main` facade for views: `vehicle_way(vehicle_id) -> Dictionary` and
`request_vehicle_way(vehicle_id, node, from, exit) -> bool`.
Both answer empty/false for anything but a live AI road vehicle (not in Free Drive, not parked, on a road).

## 4. View

A new self-contained `scripts/view3d/way_arrows.gd` (`Control`), owned and laid out by `view_mode.gd`.

- Shown only in `ViewMode.CAB` on a road vehicle, not in Free Drive (with or without the assistant), Planetarium,
  preparation, pause, or under an open picker/popover.
- One arrow per exit, its head pointing at the real angle, ordered left to right; nearly equal angles are spread
  apart just enough to tell them. Touch targets at least 88 logical units on a tablet.
- Gentle fade and scale in and out (about 0.3 s). The chosen arrow warms to gold and grows slightly, the others step
  back but stay tappable until locked. A tap on the chosen arrow keeps it.
- While nothing is chosen and the offer is open, the intended arrow breathes: a warm orange glow around its plate swells
  and fades along a cosine, period 1.6 s (two blinker periods), between 0.2 and 0.8 opacity. It is a ring around the
  plate, unlike the gold fill of a choice. A tap ends it. A changed intention crossfades it (about 0.3 s). Once the offer
  is locked with nothing chosen it stays steady (0.65) and that plate does not step back.
- After the arrows of a junction, those of the next one wait until nothing has shown for about 0.8 s (after the 0.3 s
  fade-out), so that they read as a new offer. The wait ends once the junction is `seconds` <= 2.5 away. No wait when
  following starts, after a change of vehicle or view, a pause, a picker or `hide_now`, a successful U-turn by hand, or
  when the same junction and approach returns. A cab/chase switch keeps arrows on offer and ends a pending gap. Nothing
  is hittable during it.
- The timing and glow constants are together at the top of `way_arrows.gd`.
- Press on an arrow is claimed by its pointer, so the camera never turns under it; outside the arrows nothing is claimed.
- Redraw only when the offer, choice or theme changes. Breathing changes only the opacity and scale of a `Node2D` halo
  behind the plate, so nothing is drawn again (setting `scale` on a `Control` queues a redraw, as the 0.3 s fade of the
  plates does).

The fan layout (one gentle arc under the toolbar) was chosen by the user on 2026-12-27; it is the only layout in the code.

## 5. Stages

1. Traffic wish, contract, facade, regression tests (Claude Sonnet High).
2. Arrows, layout, input, view tests, captures (Muse Ember Max).
3. Independent review (Codex Sol Medium), fixes.
4. Docs, `Full`, PC measurement, Galaxy Tab A7 and Moto G73 as available.

## 6. Verification

- T, four-way, skewed and five-arm junctions; bus and truck; pass-through joints; short links.
- Change of mind before the line, refusal after it, stale node or exit refused.
- Red light with a wish; a wished exit blocked by a vehicle and then released; the vehicle never takes another exit.
- Level crossing before and behind the junction; escape from the rails overrides the wish.
- Dense junction grid with wishes: no overlap, no lasting standstill beyond the no-wish baseline.
- Road edit, removed vehicle, Undo, turn round, Free Drive takeover and handback.
- No wish: identical traces of a dense seeded world on the base revision and on the branch.
- View: visibility matrix, input claims, switching cab and chase, no arrow over other controls on the supported screens.

## 7. Results (2026-12-27)

- `Full` on `eed0e527`: 21,941 checks in 18 suites, 0 failures.
- No wish: identical trace hash on `d9d61856` and on the branch (24 vehicles, 6 simulated minutes, 1,321 turns).
- Dense grid with random wishes: 366 wishes, all honoured, no overlap, longest standstill 11.9 s (10.0 s without wishes).
- Frame cost: about 0.1-0.2 ms in the cab, less than the drift of the PC itself; a query costs about 7 us
  ([data](benchmarks/choose-the-way-pc-2026-12-27.json)).
- Devices, arrows on vs off inside one run (12 vehicles, 5 s blocks, two runs each, all blocks pooled):

  | Device, view | Mean on / off | Worst block P95 on / off | Limit |
  |---|---|---|---|
  | Moto G73, cab | 17.07 / 17.11 ms | 21.23 / 22.64 ms | 33.3 ms |
  | Moto G73, chase | 17.24 / 17.15 ms | 20.27 / 19.76 ms | 33.3 ms |
  | Galaxy Tab A7, cab | 17.17 / 17.05 ms | 19.47 / 18.66 ms | 40 ms |
  | Galaxy Tab A7, chase | 19.31 / 19.30 ms | 22.13 / 21.98 ms | 40 ms |

  The sign of the difference changes between runs (at most 0.4 ms either way). Arrows were shown for a part of some "on"
  blocks only (between junctions). Rare single frames over 40 ms appear in the cab with and without arrows. The frame guard
  never stepped in, and no A/B against `d9d61856` was made on the devices. Data: [G73](benchmarks/choose-the-way-g73-2026-12-27.json),
  [Tab A7](benchmarks/choose-the-way-a7-2026-12-27.json).
- Review found one serious mistake in this design: a changed exit kept the junction reservation granted for the old one
  (section 2, "Changing the mind"). Fixed with tests.

Accepted limits: a turn already planned into a short stub is still driven when its bus terminal is deleted (as without a
wish); nine or more exits on a very low window may overlap.

## 8. Results of the intention, look-ahead and gap change (2026-12-27, PC only)

- No wish: identical trace hash on `bd854b18` and on the change, with and without `way_ahead` polled for a followed
  vehicle (24 vehicles, 5 simulated minutes, 1,151 turns).
- The forecast matches the exit taken in all runs (3- and 4-arm junctions, right ahead and behind two joints, car, bus
  and truck); it fails when the choice state is not advanced for the joints.
- Cost on the PC (headless, mean per call): `way_ahead` 6-16 us before, 22-32 us after (10 queries a second);
  `way_arrows._process` 0.3-0.4 us idle before, 2.4-3.0 us while an arrow breathes.
- Independent review: approve with fixes (committed stub plan, theme after an empty poll, the gap across a cab/chase
  switch and a U-turn, wording); all fixed with tests.
- Not done: Android devices, trying it with the child.
- A road edit renumbers the junctions, so the first arrows after it may wait out the gap once.

## 9. Trains at switches (2026-12-28)

The same arrows now also serve a followed train at a railway switch, under the same
offer contract (`node`, `from`, `distance`, `seconds`, `locked`, `chosen`, `intended`,
`exits`):

- `RailNetwork.switch_ahead()` is the one shared query (also used by the automatic
  alternation below): the next real switch entered from the stem, measured from the
  leading vehicle, passing plain joints and switches entered from a branch, with a
  look-ahead of `max(300, 4 s · MAX_SPEED · speed_scale)`.
- `RailNetwork.train_way()` maps it onto the contract: `from` is the entry port (0, the
  stem), `exits` are the switch ports 1/2 sorted left to right by angle, taken where the
  routes have visibly parted (the tangents at the junction are nearly equal). No offer
  while another train is nearer to that stem; `locked` once the network would refuse.
  `intended` is the route the switch shows right now (no prediction of a later
  automatic flip; the glow moves when the switch moves); `chosen` is the selected route
  when the child set it by hand since the last stem passage, else -1.
- `RailNetwork.choose_train_way()` validates against a fresh offer. A real change sets
  `selected` + `by_hand`, clicks, and commits the manual-toggle Undo frame through
  `Main.request_vehicle_way()`; confirming the shown route only notes `by_hand` (no Undo
  step, no save). Road vehicles are unchanged.
- The switch setting is also visible in 3D as gold rails (`WorldView._switch_routes`):
  live meshes outside the rebuild signature, crossfaded by the junction blade position.

The automatic alternation itself (a self-driving train flips the switch to the other
route than the last stem passage took, the child's own setting winning for the next
passage) is a train behaviour, not an arrow feature; see `ARCHITECTURE.md`
("Train switches"). Trains covered here: every followed train, also without
`auto_drive`; turning the train round by the cab button refreshes the offer.

Round-2 corrections: one passage event (the leading vehicle entering from the stem)
decides the whole formation, wagons first included, replacing stale remembered choices;
Undo restores a switch route only for an explicit manual-toggle frame and never for a
switch locked right now (an automatic flip during or after an unrelated edit survives
Undo); on short stems the flip is allowed close to the switch unless the proposed route
meets a road crossing within the gates' look-ahead; `intended` reports the actual
`selected`, with no prediction.
