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
