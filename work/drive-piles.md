# Piles to drive through

2026-12-28, branch `feat/drive-piles`, base `1d0b52a0`. Code: `scripts/drive_piles.gd` (where and
when), `scripts/drive_pile_art.gd` (look and flight), `scripts/drive_piles_2d.gd`,
`scripts/view3d/drive_pile_batch.gd`. The contract is in
[ARCHITECTURE.md](../ARCHITECTURE.md#free-drive), data in
[benchmarks/drive-piles-a7-2026-12-28.json](benchmarks/drive-piles-a7-2026-12-28.json).

## Decisions

- Flying pieces are no simulation: position and turn follow from the start and the age of a
  piece, so 2D and 3D agree, a pause is free and nothing is allocated in a frame.
- Three MultiMeshes (heaps, soft shades, pieces) with the shared vertex material, no shader of
  their own: nothing new to compile at the first burst, and no rotation in a shader, which the
  PowerVR compiler does not survive. The Y column of a flat piece stays upright, so its normal
  points up and it never turns dark from below.
- The batches are drawn unseen for a few frames after a rebuild, ready for the first hit.
- No levels of detail and no cast shadow: at most five piles, 84 pieces each.
- Parked vehicles, crates and figures on a meadow are not avoided; a rare overlap is only a look.
- In 3D a pile more than 25 m away may grow in within the picture; it is small there and takes 3 s.
- A vehicle put back on the ground by a recovery bursts a pile it lands on like any other hit.

## Measurement on Galaxy Tab A7

`tools/experiment-3d-android.ps1 -Fixture regular -Profile drive_piles`, commit `28ea9674`,
provenance `verified`. A car really driven by `FreeDrive.step` across the meadow, chase camera,
real clock, traffic and trains moving, frame guard off. `piles` puts a pile in the way every
2.5 s, far more often than the game (6-18 s before a new one appears, and somewhere else).
20 s a case, order piles / none / none / piles; two values are the first and the second pass.

| Season | piles | mean ms | P95 ms | P99 ms | max ms | draws | triangles |
|---|---|---|---|---|---|---|---|
| autumn | on | 26.15 / 25.90 | 30.0 / 29.7 | 32.1 / 32.3 | 41.1 / 44.5 | 258 | 132947 |
| autumn | off | 25.10 / 25.03 | 29.5 / 29.5 | 33.3 / 33.4 | 67.5 / 39.3 | 254 | 127439 |
| winter | on | 26.31 / 26.14 | 30.4 / 30.1 | 34.2 / 35.9 | 43.5 / 38.1 | 261 | 149295 |
| winter | off | 25.66 / 25.69 | 30.0 / 29.1 | 34.9 / 34.1 | 124.5 / 38.4 | 259 | 126065 |

- Mean: +0.96 ms in autumn, +0.55 ms in winter; the two passes of one variant differ by at most
  0.25 ms. P95 grows by 0.4-0.7 ms, about as much as the passes differ in winter.
- CPU of the 3D batch, mean / P95 a frame: 1.7 / 3.5 ms in autumn (leaves fly 3 s, so with these
  hits some always do), 1.1 / 2.2 ms in winter. The model itself takes 0.04 ms.

Bursts, the longest of the four frames from the hit against the median of twelve on either side:

| Season | very first burst | later bursts | longest burst frame | most above the median |
|---|---|---|---|---|
| autumn | 23.3 ms, median 23.3 | 16 | 31.2 ms | 4.5 ms |
| winter | 25.3 ms, median 23.9 | 16 | 31.2 ms | 5.1 ms |

No burst is a hitch, the first one included. Single long frames came outside the bursts and also
without piles: 67.5 and 124.5 ms without, 121.9 ms in the 8 s of the first autumn burst, not at
the hit. Their cause was not looked for.

Not measured: Moto G73, the cab, a bus or a truck, a dense (`stress`) world, summer.

## Beside a wood or a field, in the colours of trees and crops (second round)

- Leaves lie directly beside a wood and hay directly beside a field: the pile is set a
  little beyond a meadow cell next to a cell of that kind, at most about 94 map units from
  that cell's middle by construction, and `open_meadow` (clearance 40) keeps it clear of
  the wood or field itself. Snow in winter needs neither. A pile already lying stays if
  its wood or field is erased later (`recheck()` still only asks `open_meadow`).
- The search keeps one try per 0.25 s. In autumn/summer a try draws up to 20 random points
  with the old ahead-biased distribution, sampled from 220 instead of 320 (a wood or field
  cell nearer than the nearest allowed pile can still be found; the finished pile keeps
  320–1500, checked in `_fill`), until one falls on a cell of the wanted kind. It then walks
  from it in a random cardinal direction through cells of that kind only (at most 12 cells)
  to a meadow cell directly beside them and sets the pile 24–44 beyond that cell's middle
  (plus up to 18 to the side); any other kind along the walk ends the sample, so no pile
  lands on the far side of a foreign strip. Cheap checks come first (distance in reach,
  spacing, out of sight); `open_meadow` runs at most once per try. No scan or copy of
  `cells`, no cache, no new state, and no nearest-cell distance check any more.
- Autumn colours now follow `TreeLayout.foliage`: body `9a7238`, foot `7c5a2a`, leaves
  `c58d4d`, `d4a843`, `e6c06a`, `b07f3e`, `8c8b45`, `d9b45f` (no saturated red or orange;
  the dark heap reads against the autumn ground `c4b872`). Summer hay follows the field
  ears: body `e2b952`, foot `b5933f`, straws `f3d67c`, `e2b952`, `f4dfa0`, `ecca69`,
  `b5933f` (`FieldCrops.LOOKS.summer` and the 2D wheat palette, as plain constants).

Search measured headless on generated worlds (seeds 731, 2026, 42; landscape, streams and
lakes applied to a fresh world; a stationary car facing east with the camera centred on it
as on the map, pile RNG seed 12345, 240 tries of 0.25 s = 60 s per run). Places per seed: a
meadow cell 48 from a forest cell and one 48 from a field cell (closest to the origin), the
meadow cell furthest from both kinds (387–432 from a forest cell, 410–953 from a field cell,
still in reach), the centre clearing, and a point beyond the generated patch. One try is one
`step(0.25)`; its time includes the pile loop of that step.

| Season | First pile at the four in-patch places (12 runs) | After 60 s | One try, mean | One try, worst |
|---|---|---|---|---|
| autumn | 1.00–2.75 s | 5 of 5 in every run | 5.3 µs | 355 µs |
| summer | 1.25–11.00 s | 5, except seed 2026 far place: 2 | 6.1 µs (17.2 µs there) | 67 µs |
| winter | 1.25–4.00 s | 5 of 5 in every run | 4.2 µs | 258 µs |

Beyond the patch, with no forest or field in reach: autumn and summer placed none in 60 s
in any seed (about 15 µs mean per try, all 20 samples missing), winter placed 5 with a first
pile at 1.25 s each time. Where a wood or a field is within reach a first pile usually lands
within about 10 s; the slow runs are one summer run at a near-field place (11.00 s, still 5
by 60 s) and a far place whose nearest field is 953 away, near the edge of the 1500 reach,
which placed 2 piles in 60 s.
